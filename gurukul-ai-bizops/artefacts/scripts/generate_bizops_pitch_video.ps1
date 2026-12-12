$ErrorActionPreference = "Stop"

$csharpCode = @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.Runtime.InteropServices;

public class MfMp4Writer : IDisposable
{
    private const uint MF_VERSION = 0x00020070;
    private const uint MFSTARTUP_NOSOCKET = 0x1;

    private static readonly Guid MF_MT_MAJOR_TYPE = new Guid("48eba18e-f8c9-4687-bf11-0a74c9f96a8f");
    private static readonly Guid MF_MT_SUBTYPE = new Guid("f7e34c9a-42e8-4714-b74b-cb29d72c35e5");
    private static readonly Guid MF_MT_AVG_BITRATE = new Guid("20332624-fb0d-4d9e-bd0d-cbf6786c102e");
    private static readonly Guid MF_MT_INTERLACE_MODE = new Guid("e2724bb8-e676-4806-b4b2-a8d6efb44ccd");
    private static readonly Guid MF_MT_FRAME_SIZE = new Guid("1652c33d-d6b2-4012-b834-72030849a37d");
    private static readonly Guid MF_MT_FRAME_RATE = new Guid("c459a2e8-3d2c-4e44-b132-fee5156c7bb0");
    private static readonly Guid MF_MT_PIXEL_ASPECT_RATIO = new Guid("c6376a1e-8d0a-4027-be45-6d9a0ad39bb6");

    private static readonly Guid MFMediaType_Video = new Guid("73646976-0000-0010-8000-00aa00389b71");
    private static readonly Guid MFVideoFormat_H264 = new Guid("34363248-0000-0010-8000-00aa00389b71");
    private static readonly Guid MFVideoFormat_RGB32 = new Guid("00000016-0000-0010-8000-00aa00389b71");

    [DllImport("mfplat.dll", ExactSpelling = true)]
    private static extern int MFStartup(uint Version, uint dwFlags);

    [DllImport("mfplat.dll", ExactSpelling = true)]
    private static extern int MFShutdown();

    [DllImport("mfplat.dll", ExactSpelling = true)]
    private static extern int MFCreateMediaType(out IntPtr ppMFType);

    [DllImport("mfplat.dll", ExactSpelling = true)]
    private static extern int MFCreateMemoryBuffer(uint cbMaxLength, out IntPtr ppBuffer);

    [DllImport("mfplat.dll", ExactSpelling = true)]
    private static extern int MFCreateSample(out IntPtr ppIMFSample);

    [DllImport("mfreadwrite.dll", ExactSpelling = true, CharSet = CharSet.Unicode)]
    private static extern int MFCreateSinkWriterFromURL(string pwszOutputURL, IntPtr pByteStream, IntPtr pAttributes, out IntPtr ppSinkWriter);

    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int SetUINT32Delegate(IntPtr pThis, ref Guid guidKey, uint unValue);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int SetUINT64Delegate(IntPtr pThis, ref Guid guidKey, ulong unValue);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int SetGUIDDelegate(IntPtr pThis, ref Guid guidKey, ref Guid guidValue);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int AddStreamDelegate(IntPtr pThis, IntPtr pTargetMediaType, out uint pdwStreamIndex);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int SetInputMediaTypeDelegate(IntPtr pThis, uint dwStreamIndex, IntPtr pInputMediaType, IntPtr pEncodingParameters);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int BeginWritingDelegate(IntPtr pThis);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int WriteSampleDelegate(IntPtr pThis, uint dwStreamIndex, IntPtr pSample);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int FinalizeDelegate(IntPtr pThis);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int BufferLockDelegate(IntPtr pThis, out IntPtr ppbBuffer, out uint pcbMaxLength, out uint pcbCurrentLength);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int BufferUnlockDelegate(IntPtr pThis);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int BufferSetCurrentLengthDelegate(IntPtr pThis, uint cbCurrentLength);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int SampleSetTimeDelegate(IntPtr pThis, long hnsSampleTime);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int SampleSetDurationDelegate(IntPtr pThis, long hnsSampleDuration);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int SampleAddBufferDelegate(IntPtr pThis, IntPtr pBuffer);

    private static T GetMethod<T>(IntPtr comObj, int slot) where T : class
    {
        IntPtr vtable = Marshal.ReadIntPtr(comObj);
        IntPtr funcPtr = Marshal.ReadIntPtr(vtable, slot * IntPtr.Size);
        return Marshal.GetDelegateForFunctionPointer(funcPtr, typeof(T)) as T;
    }

    private static void CheckHr(int hr, string msg)
    {
        if (hr < 0) throw new Exception(msg + " HR=0x" + hr.ToString("X8"));
    }

    private IntPtr _sinkWriter = IntPtr.Zero;
    private uint _streamIndex = 0;
    private int _width;
    private int _height;
    private int _fps;
    private long _frameDurationHns;
    private long _currentTimeHns = 0;
    private byte[] _rowBuf;

    public MfMp4Writer(string outputPath, int width, int height, int fps, uint bitrate = 2400000)
    {
        _width = width;
        _height = height;
        _fps = fps;
        _frameDurationHns = 10000000L / fps;
        _rowBuf = new byte[_width * 4];

        if (File.Exists(outputPath)) File.Delete(outputPath);

        CheckHr(MFStartup(MF_VERSION, MFSTARTUP_NOSOCKET), "MFStartup");
        CheckHr(MFCreateSinkWriterFromURL(outputPath, IntPtr.Zero, IntPtr.Zero, out _sinkWriter), "MFCreateSinkWriterFromURL");

        IntPtr mediaTypeOut = IntPtr.Zero;
        CheckHr(MFCreateMediaType(out mediaTypeOut), "MFCreateMediaType Out");
        var setGuidOut = GetMethod<SetGUIDDelegate>(mediaTypeOut, 24);
        var setU32Out = GetMethod<SetUINT32Delegate>(mediaTypeOut, 21);
        var setU64Out = GetMethod<SetUINT64Delegate>(mediaTypeOut, 22);

        Guid majorVideo = MFMediaType_Video;
        Guid subH264 = MFVideoFormat_H264;
        Guid kMajor = MF_MT_MAJOR_TYPE;
        Guid kSub = MF_MT_SUBTYPE;
        Guid kBitrate = MF_MT_AVG_BITRATE;
        Guid kInterlace = MF_MT_INTERLACE_MODE;
        Guid kFrameSize = MF_MT_FRAME_SIZE;
        Guid kFrameRate = MF_MT_FRAME_RATE;
        Guid kPar = MF_MT_PIXEL_ASPECT_RATIO;

        CheckHr(setGuidOut(mediaTypeOut, ref kMajor, ref majorVideo), "Set Major Out");
        CheckHr(setGuidOut(mediaTypeOut, ref kSub, ref subH264), "Set Sub Out");
        CheckHr(setU32Out(mediaTypeOut, ref kBitrate, bitrate), "Set Bitrate");
        CheckHr(setU32Out(mediaTypeOut, ref kInterlace, 2), "Set Interlace");
        ulong frameSizePacked = ((ulong)(uint)width << 32) | (uint)height;
        CheckHr(setU64Out(mediaTypeOut, ref kFrameSize, frameSizePacked), "Set FrameSize Out");
        ulong frameRatePacked = ((ulong)(uint)fps << 32) | 1U;
        CheckHr(setU64Out(mediaTypeOut, ref kFrameRate, frameRatePacked), "Set FrameRate Out");
        ulong parPacked = (1UL << 32) | 1U;
        CheckHr(setU64Out(mediaTypeOut, ref kPar, parPacked), "Set PAR Out");

        var addStream = GetMethod<AddStreamDelegate>(_sinkWriter, 3);
        CheckHr(addStream(_sinkWriter, mediaTypeOut, out _streamIndex), "AddStream");
        Marshal.Release(mediaTypeOut);

        IntPtr mediaTypeIn = IntPtr.Zero;
        CheckHr(MFCreateMediaType(out mediaTypeIn), "MFCreateMediaType In");
        var setGuidIn = GetMethod<SetGUIDDelegate>(mediaTypeIn, 24);
        var setU32In = GetMethod<SetUINT32Delegate>(mediaTypeIn, 21);
        var setU64In = GetMethod<SetUINT64Delegate>(mediaTypeIn, 22);

        Guid subRgb32 = MFVideoFormat_RGB32;
        CheckHr(setGuidIn(mediaTypeIn, ref kMajor, ref majorVideo), "Set Major In");
        CheckHr(setGuidIn(mediaTypeIn, ref kSub, ref subRgb32), "Set Sub In");
        CheckHr(setU32In(mediaTypeIn, ref kInterlace, 2), "Set Interlace In");
        CheckHr(setU64In(mediaTypeIn, ref kFrameSize, frameSizePacked), "Set FrameSize In");
        CheckHr(setU64In(mediaTypeIn, ref kFrameRate, frameRatePacked), "Set FrameRate In");
        CheckHr(setU64In(mediaTypeIn, ref kPar, parPacked), "Set PAR In");

        var setInputMediaType = GetMethod<SetInputMediaTypeDelegate>(_sinkWriter, 4);
        CheckHr(setInputMediaType(_sinkWriter, _streamIndex, mediaTypeIn, IntPtr.Zero), "SetInputMediaType");
        Marshal.Release(mediaTypeIn);

        var beginWriting = GetMethod<BeginWritingDelegate>(_sinkWriter, 5);
        CheckHr(beginWriting(_sinkWriter), "BeginWriting");
    }

    public void WriteFrame(Bitmap bmp, int repeatFrames = 1)
    {
        uint cbWidth = (uint)(_width * 4);
        uint cbBuffer = cbWidth * (uint)_height;

        IntPtr pBuffer = IntPtr.Zero;
        CheckHr(MFCreateMemoryBuffer(cbBuffer, out pBuffer), "MFCreateMemoryBuffer");

        var bufLock = GetMethod<BufferLockDelegate>(pBuffer, 3);
        var bufUnlock = GetMethod<BufferUnlockDelegate>(pBuffer, 4);
        var bufSetLen = GetMethod<BufferSetCurrentLengthDelegate>(pBuffer, 6);

        IntPtr pData = IntPtr.Zero;
        uint maxLen = 0, curLen = 0;
        CheckHr(bufLock(pBuffer, out pData, out maxLen, out curLen), "Buffer Lock");

        BitmapData bd = bmp.LockBits(new Rectangle(0, 0, _width, _height), ImageLockMode.ReadOnly, PixelFormat.Format32bppRgb);
        try
        {
            for (int y = 0; y < _height; y++)
            {
                IntPtr srcRow = IntPtr.Add(bd.Scan0, y * bd.Stride);
                IntPtr dstRow = IntPtr.Add(pData, (_height - 1 - y) * (int)cbWidth);
                Marshal.Copy(srcRow, _rowBuf, 0, _rowBuf.Length);
                Marshal.Copy(_rowBuf, 0, dstRow, _rowBuf.Length);
            }
        }
        finally
        {
            bmp.UnlockBits(bd);
        }

        CheckHr(bufUnlock(pBuffer), "Buffer Unlock");
        CheckHr(bufSetLen(pBuffer, cbBuffer), "Buffer SetCurrentLength");

        var writeSample = GetMethod<WriteSampleDelegate>(_sinkWriter, 6);

        for (int i = 0; i < repeatFrames; i++)
        {
            IntPtr pSample = IntPtr.Zero;
            CheckHr(MFCreateSample(out pSample), "MFCreateSample");
            var addBuf = GetMethod<SampleAddBufferDelegate>(pSample, 42);
            var setTime = GetMethod<SampleSetTimeDelegate>(pSample, 36);
            var setDur = GetMethod<SampleSetDurationDelegate>(pSample, 38);

            CheckHr(addBuf(pSample, pBuffer), "Sample AddBuffer");
            CheckHr(setTime(pSample, _currentTimeHns), "Sample SetSampleTime");
            CheckHr(setDur(pSample, _frameDurationHns), "Sample SetSampleDuration");

            CheckHr(writeSample(_sinkWriter, _streamIndex, pSample), "WriteSample");
            Marshal.Release(pSample);

            _currentTimeHns += _frameDurationHns;
        }

        Marshal.Release(pBuffer);
    }

    public void Dispose()
    {
        if (_sinkWriter != IntPtr.Zero)
        {
            var finalize = GetMethod<FinalizeDelegate>(_sinkWriter, 11);
            finalize(_sinkWriter);
            Marshal.Release(_sinkWriter);
            _sinkWriter = IntPtr.Zero;
        }
        MFShutdown();
    }
}

public class StepSpec
{
    public string ImageFile;
    public int DurationFrames;
    public string ChapterTitle;
    public string StepBadge;
    public string CalloutTitle;
    public string HowToAccess;
    public string[] Bullets;
    public string SubtitleText;
    public Rectangle HighlightRect;
    public Point CursorStart;
    public Point CursorEnd;
    public Point CalloutPos;
    public Size CalloutSize;
    public bool ClickRipple;
    public bool DrawSimulatedReviewModal;
    public int SlideType; // 0 = screenshot step, 1 = opening summary 1, 2 = opening summary 2, 3 = closing summary
}

public static class PitchVideoBuilder
{
    private static GraphicsPath RoundedRect(Rectangle bounds, int radius)
    {
        int d = radius * 2;
        GraphicsPath path = new GraphicsPath();
        if (radius <= 0)
        {
            path.AddRectangle(bounds);
            return path;
        }
        path.AddArc(bounds.Left, bounds.Top, d, d, 180, 90);
        path.AddArc(bounds.Right - d, bounds.Top, d, d, 270, 90);
        path.AddArc(bounds.Right - d, bounds.Bottom - d, d, d, 0, 90);
        path.AddArc(bounds.Left, bounds.Bottom - d, d, d, 90, 90);
        path.CloseFigure();
        return path;
    }

    private static void DrawCursor(Graphics g, Point p, float rippleProgress)
    {
        if (rippleProgress > 0f && rippleProgress <= 1f)
        {
            int r1 = (int)(12 + rippleProgress * 36);
            int alpha = (int)((1f - rippleProgress) * 210);
            using (Pen pRing = new Pen(Color.FromArgb(alpha, 245, 158, 11), 3f))
            {
                g.DrawEllipse(pRing, p.X - r1, p.Y - r1, r1 * 2, r1 * 2);
            }
            using (SolidBrush bCore = new SolidBrush(Color.FromArgb(alpha / 2, 251, 191, 36)))
            {
                g.FillEllipse(bCore, p.X - 10, p.Y - 10, 20, 20);
            }
        }

        Point[] arrow = new Point[]
        {
            new Point(p.X, p.Y),
            new Point(p.X, p.Y + 26),
            new Point(p.X + 7, p.Y + 20),
            new Point(p.X + 13, p.Y + 31),
            new Point(p.X + 18, p.Y + 28),
            new Point(p.X + 12, p.Y + 17),
            new Point(p.X + 20, p.Y + 17)
        };

        using (GraphicsPath gp = new GraphicsPath())
        {
            gp.AddPolygon(arrow);
            using (Pen shadowPen = new Pen(Color.FromArgb(180, 0, 0, 0), 5f))
            {
                shadowPen.LineJoin = LineJoin.Round;
                g.DrawPath(shadowPen, gp);
            }
            using (SolidBrush fillBrush = new SolidBrush(Color.FromArgb(255, 245, 158, 11)))
            {
                g.FillPath(fillBrush, gp);
            }
            using (Pen borderPen = new Pen(Color.White, 2f))
            {
                borderPen.LineJoin = LineJoin.Round;
                g.DrawPath(borderPen, gp);
            }
        }
    }

    private static void DrawPointerLine(Graphics g, Rectangle calloutRect, Point targetPt)
    {
        Point startPt = new Point(
            calloutRect.Left + calloutRect.Width / 2,
            calloutRect.Top + calloutRect.Height / 2
        );

        // Pick closest edge point of calloutRect
        int cx = Math.Max(calloutRect.Left + 20, Math.Min(calloutRect.Right - 20, targetPt.X));
        int cy = Math.Max(calloutRect.Top + 20, Math.Min(calloutRect.Bottom - 20, targetPt.Y));

        int dl = Math.Abs(targetPt.X - calloutRect.Left);
        int dr = Math.Abs(targetPt.X - calloutRect.Right);
        int dt = Math.Abs(targetPt.Y - calloutRect.Top);
        int db = Math.Abs(targetPt.Y - calloutRect.Bottom);
        int minD = Math.Min(Math.Min(dl, dr), Math.Min(dt, db));

        if (minD == dl) startPt = new Point(calloutRect.Left, cy);
        else if (minD == dr) startPt = new Point(calloutRect.Right, cy);
        else if (minD == dt) startPt = new Point(cx, calloutRect.Top);
        else startPt = new Point(cx, calloutRect.Bottom);

        double dist = Math.Sqrt(Math.Pow(targetPt.X - startPt.X, 2) + Math.Pow(targetPt.Y - startPt.Y, 2));
        if (dist < 25) return;

        using (Pen glowPen = new Pen(Color.FromArgb(110, 245, 158, 11), 7f))
        {
            glowPen.StartCap = LineCap.Round;
            glowPen.EndCap = LineCap.Round;
            g.DrawLine(glowPen, startPt, targetPt);
        }

        using (Pen mainPen = new Pen(Color.FromArgb(255, 251, 191, 36), 3f))
        {
            AdjustableArrowCap arrowCap = new AdjustableArrowCap(6f, 6f, true);
            mainPen.CustomEndCap = arrowCap;
            mainPen.StartCap = LineCap.Round;
            g.DrawLine(mainPen, startPt, targetPt);
        }
    }

    private static void DrawSimulatedApproveModal(Graphics g)
    {
        using (SolidBrush backdrop = new SolidBrush(Color.FromArgb(175, 2, 6, 23)))
        {
            g.FillRectangle(backdrop, 0, 0, 1920, 1080);
        }

        Rectangle modalRect = new Rectangle(660, 230, 600, 490);
        using (GraphicsPath mp = RoundedRect(modalRect, 20))
        {
            using (SolidBrush bg = new SolidBrush(Color.FromArgb(255, 15, 23, 42)))
            {
                g.FillPath(bg, mp);
            }
            using (Pen bPen = new Pen(Color.FromArgb(200, 245, 158, 11), 2f))
            {
                g.DrawPath(bPen, mp);
            }
        }

        using (Font fTitle = new Font("Segoe UI", 15f, FontStyle.Bold))
        using (Font fSub = new Font("Segoe UI", 10f, FontStyle.Regular))
        using (Font fBold = new Font("Segoe UI", 10.5f, FontStyle.Bold))
        using (Brush bWhite = new SolidBrush(Color.White))
        using (Brush bMuted = new SolidBrush(Color.FromArgb(148, 163, 184)))
        using (Brush bAmber = new SolidBrush(Color.FromArgb(251, 191, 36)))
        {
            Rectangle iconBox = new Rectangle(690, 256, 44, 44);
            using (GraphicsPath ip = RoundedRect(iconBox, 12))
            using (SolidBrush ib = new SolidBrush(Color.FromArgb(45, 245, 158, 11)))
            {
                g.FillPath(ib, ip);
            }
            g.DrawString("✓", new Font("Segoe UI", 18f, FontStyle.Bold), bAmber, 699, 259);
            g.DrawString("Approve Subscription Request", fTitle, bWhite, 748, 254);
            g.DrawString("student.applicant@gurukul.ai • Request ID: req-89f2c1a4", fSub, bMuted, 748, 282);

            using (Pen divPen = new Pen(Color.FromArgb(40, 255, 255, 255), 1f))
            {
                g.DrawLine(divPen, 685, 316, 1235, 316);
            }

            Rectangle infoBox = new Rectangle(690, 334, 540, 118);
            using (GraphicsPath infP = RoundedRect(infoBox, 14))
            using (SolidBrush infB = new SolidBrush(Color.FromArgb(255, 30, 41, 59)))
            {
                g.FillPath(infB, infP);
                using (Pen infPen = new Pen(Color.FromArgb(60, 245, 158, 11), 1f))
                {
                    g.DrawPath(infPen, infP);
                }
            }

            g.DrawString("Target Plan:", fSub, bMuted, 710, 348);
            g.DrawString("Student Pro Max (₹599 / 3 mos)", fBold, bWhite, 995, 348);

            g.DrawString("Automatic Role Upgrade:", fBold, bAmber, 710, 382);
            g.DrawString("USER  ➔  STUDENT (IAM + Profile Sync)", fBold, bAmber, 945, 382);

            g.DrawString("Post-Approval Workflow:", fSub, bMuted, 710, 414);
            g.DrawString("Invalidates JWT Session & Sends HTML Approval Email", fSub, bWhite, 895, 414);

            g.DrawString("Reviewer Notes (Optional — Dispatched in Email Notification)", fBold, bWhite, 690, 470);
            Rectangle notesBox = new Rectangle(690, 496, 540, 92);
            using (GraphicsPath np = RoundedRect(notesBox, 12))
            using (SolidBrush nb = new SolidBrush(Color.FromArgb(255, 22, 32, 50)))
            {
                g.FillPath(nb, np);
                using (Pen nPen = new Pen(Color.FromArgb(80, 148, 163, 184), 1f))
                {
                    g.DrawPath(nPen, np);
                }
            }
            g.DrawString("Approved for Student Pro Max tier. Welcome email & role promotion triggered...", fSub, bMuted, 706, 512);

            // Cancel & Confirm buttons
            Rectangle cancelBtn = new Rectangle(960, 648, 105, 40);
            using (GraphicsPath cp = RoundedRect(cancelBtn, 10))
            using (SolidBrush cb = new SolidBrush(Color.FromArgb(255, 51, 65, 85)))
            {
                g.FillPath(cb, cp);
            }
            g.DrawString("Cancel", fBold, bWhite, 988, 658);

            Rectangle confirmBtn = new Rectangle(1080, 648, 150, 40);
            using (GraphicsPath cfp = RoundedRect(confirmBtn, 10))
            using (LinearGradientBrush cfb = new LinearGradientBrush(confirmBtn, Color.FromArgb(245, 158, 11), Color.FromArgb(234, 88, 12), 0f))
            {
                g.FillPath(cfb, cfp);
            }
            g.DrawString("Confirm APPROVED", fBold, bWhite, 1094, 658);
        }
    }

    private static void DrawSummarySlide(Graphics g, int slideType, Image bgImage)
    {
        g.Clear(Color.FromArgb(10, 15, 29));
        if (bgImage != null)
        {
            g.DrawImage(bgImage, new Rectangle(0, 0, 1920, 1080));
            using (SolidBrush darkOverlay = new SolidBrush(Color.FromArgb(232, 9, 14, 28)))
            {
                g.FillRectangle(darkOverlay, 0, 0, 1920, 1080);
            }
        }

        // Top accent glow bar
        using (LinearGradientBrush topGrad = new LinearGradientBrush(new Rectangle(0, 0, 1920, 8), Color.FromArgb(245, 158, 11), Color.FromArgb(234, 88, 12), 0f))
        {
            g.FillRectangle(topGrad, 0, 0, 1920, 8);
        }

        using (Font fPill = new Font("Segoe UI", 11f, FontStyle.Bold))
        using (Font fHero = new Font("Segoe UI", 32f, FontStyle.Bold))
        using (Font fLead = new Font("Segoe UI", 15f, FontStyle.Regular))
        using (Font fCardTitle = new Font("Segoe UI", 16f, FontStyle.Bold))
        using (Font fCardBody = new Font("Segoe UI", 12.5f, FontStyle.Regular))
        using (SolidBrush bWhite = new SolidBrush(Color.White))
        using (SolidBrush bAmber = new SolidBrush(Color.FromArgb(251, 191, 36)))
        using (SolidBrush bSlate = new SolidBrush(Color.FromArgb(203, 213, 225)))
        {
            Rectangle pillRect = new Rectangle(96, 66, 480, 36);
            using (GraphicsPath pp = RoundedRect(pillRect, 18))
            using (SolidBrush pb = new SolidBrush(Color.FromArgb(45, 245, 158, 11)))
            using (Pen pPen = new Pen(Color.FromArgb(140, 245, 158, 11), 1.5f))
            {
                g.FillPath(pb, pp);
                g.DrawPath(pPen, pp);
            }

            if (slideType == 1)
            {
                g.DrawString("GURUKUL.AI  •  EXECUTIVE INVESTOR & PRE-SALES BRIEFING", fPill, bAmber, 116, 74);
                g.DrawString("Gurukul.AI BizOps & Subscription Governance Portal", fHero, bWhite, 92, 118);
                g.DrawString("Centralized Monetization Engine, Multi-Provider LLM Token Metering, Automated Role Lifecycle & Cost Guardrails", fLead, bSlate, 96, 184);

                string[,] cards = new string[4, 3]
                {
                    {
                        "1. Multi-Tier B2C & B2B Monetization",
                        "5 Configurable Platform Plans in INR (₹)",
                        "• Standard Default (₹0), Student Pro (₹299), Student Pro Max (₹599)\n• Institutional Faculty Pro (₹999) & Faculty Pro Max (₹1,999)\n• Hybrid Offline Local (Ollama) + High-Speed Cloud AI inference modes\n• Granular daily/weekly token quotas & sub-feature gating"
                    },
                    {
                        "2. Automated Subscription & IAM Lifecycle",
                        "Zero-Touch Role Promotion & 12 HTML Emails",
                        "• Manages Trial, Purchase, Upgrade & Trial Extension queues\n• Enforces strictly One Active Plan per User across portals\n• Auto-promotes USER ➔ STUDENT or FACULTY across IAM & Profile APIs\n• Invalidates stale JWT sessions & sends 12 MongoDB HTML emails"
                    },
                    {
                        "3. Real-Time LLM Metering & Cost Caps",
                        "Unit-Economics Visibility & Runaway Spend Protection",
                        "• Tracks prompt, completion & total tokens + latency across providers\n• Attributes spend across OpenAI, Google Gemini, Anthropic & Llama\n• Enforces Global Daily Spend Ceiling ($500) & max prompt token caps\n• Automated fallback routing & peak-hour dynamic token throttling"
                    },
                    {
                        "4. Growth Promotions & Immutable Audit",
                        "Customer Acquisition & Enterprise Governance",
                        "• Launch % or fixed discount campaigns (DIWALI50, SCHOLAR2026)\n• Real-time redemption progress bars & validity window enforcement\n• Immutable BizOps Audit Trail recording actor, role & JSON payloads\n• Role-gated to BIZ-OPS, ADMIN, SYS-ADMIN & SUPER-ADMIN"
                    }
                };

                for (int i = 0; i < 4; i++)
                {
                    int col = i % 2;
                    int row = i / 2;
                    Rectangle cRect = new Rectangle(96 + col * 880, 248 + row * 310, 840, 280);
                    using (GraphicsPath cp = RoundedRect(cRect, 18))
                    using (SolidBrush cb = new SolidBrush(Color.FromArgb(215, 17, 25, 44)))
                    using (Pen cPen = new Pen(Color.FromArgb(110, 245, 158, 11), 1.5f))
                    {
                        g.FillPath(cb, cp);
                        g.DrawPath(cPen, cp);
                    }
                    g.DrawString(cards[i, 0], fCardTitle, bWhite, cRect.Left + 28, cRect.Top + 24);
                    g.DrawString(cards[i, 1], fPill, bAmber, cRect.Left + 28, cRect.Top + 58);
                    g.DrawString(cards[i, 2], fCardBody, bSlate, new RectangleF(cRect.Left + 28, cRect.Top + 92, cRect.Width - 56, 175));
                }
            }
            else if (slideType == 2)
            {
                g.DrawString("PORTAL ARCHITECTURE & INTERACTIVE WALKTHROUGH AGENDA", fPill, bAmber, 116, 74);
                g.DrawString("7 Governance Modules  •  End-to-End BIZ-OPS User Journey", fHero, bWhite, 92, 118);
                g.DrawString("Full-view live portal walkthrough logged in as bizops@gmail.com (BIZ-OPS Role) — strictly non-destructive (Zero-CRUD)", fLead, bSlate, 96, 184);

                string[,] modules = new string[7, 2]
                {
                    { "01  Overview & Executive Analytics (/overview)", "Real-time LLM spend, monthly run-rate, metered tokens, provider distribution & operational health" },
                    { "02  Tier & Plan Management (/plan-management)", "5 subscription tiers (Default, Student, Faculty), INR pricing, token caps & Configure Plan modal" },
                    { "03  Subscription Requests Queue (/requests)", "Trial/Purchase/Upgrade/Extension review modal, auto USER ➔ STUDENT/FACULTY upgrade & email dispatch" },
                    { "04  LLM Usages & Metering (/llm-usage)", "Per-invocation prompt/completion tokens, latency (ms), USD/INR cost & microservice caller filters" },
                    { "05  Cost Caps & Quota Policies (/quotas)", "Global daily spend ceiling ($500), max prompt token guardrails, model fallback & peak throttling" },
                    { "06  Promotions & Coupon Campaigns (/promotions)", "Discount code campaigns, redemption progress tracking & New Promotion Campaign modal" },
                    { "07  BizOps Governance Audit Trail (/audit-logs)", "Searchable immutable administrative audit logs with expandable JSON event payload inspector" }
                };

                for (int i = 0; i < 7; i++)
                {
                    Rectangle mRect = new Rectangle(96, 240 + i * 90, 1728, 76);
                    using (GraphicsPath mp = RoundedRect(mRect, 14))
                    using (SolidBrush mb = new SolidBrush(Color.FromArgb(215, 17, 25, 44)))
                    using (Pen mPen = new Pen(Color.FromArgb(90, 245, 158, 11), 1.2f))
                    {
                        g.FillPath(mb, mp);
                        g.DrawPath(mPen, mp);
                    }
                    g.DrawString(modules[i, 0], fCardTitle, bAmber, mRect.Left + 26, mRect.Top + 14);
                    g.DrawString(modules[i, 1], fCardBody, bWhite, mRect.Left + 26, mRect.Top + 44);
                }
            }
            else
            {
                g.DrawString("GURUKUL.AI BIZOPS & SUBSCRIPTION GOVERNANCE  •  SUMMARY", fPill, bAmber, 116, 74);
                g.DrawString("Built for Predictable AI Margins & Scalable EdTech Growth", fHero, bWhite, 92, 118);
                g.DrawString("Complete operational command over student & faculty monetization, multi-model AI costs, and enterprise compliance.", fLead, bSlate, 96, 184);

                string[,] takeaways = new string[4, 2]
                {
                    { "Unified Revenue & Tier Control", "Instant configuration of Student & Faculty subscription plans, INR pricing, trial periods, and hybrid Local/Cloud AI modes." },
                    { "Zero-Touch IAM & Email Automation", "Approving a plan request automatically upgrades USER roles to STUDENT or FACULTY, forces JWT re-auth, and sends branded HTML emails." },
                    { "Hard AI Cost Guardrails", "Real-time token metering across OpenAI, Gemini, Anthropic & Llama paired with daily spend caps, fallback routing, and dynamic throttling." },
                    { "100% Auditability & Ecosystem Links", "Every administrative action is logged with full JSON payloads alongside one-click navigation across Admin, Profile, Chat & KB portals." }
                };

                for (int i = 0; i < 4; i++)
                {
                    Rectangle tRect = new Rectangle(96, 255 + i * 145, 1728, 122);
                    using (GraphicsPath tp = RoundedRect(tRect, 16))
                    using (SolidBrush tb = new SolidBrush(Color.FromArgb(220, 17, 25, 44)))
                    using (Pen tPen = new Pen(Color.FromArgb(120, 245, 158, 11), 1.5f))
                    {
                        g.FillPath(tb, tp);
                        g.DrawPath(tPen, tp);
                    }
                    g.DrawString(takeaways[i, 0], fCardTitle, bAmber, tRect.Left + 30, tRect.Top + 22);
                    g.DrawString(takeaways[i, 1], fLead, bWhite, tRect.Left + 30, tRect.Top + 62);
                }
            }
        }
    }

    private static void RenderAnnotatedFrame(
        Graphics g,
        Image baseImg,
        StepSpec step,
        Point cursorPos,
        float rippleProgress,
        int globalFrameIndex,
        int totalFrames)
    {
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
        g.InterpolationMode = InterpolationMode.HighQualityBicubic;

        if (step.SlideType > 0)
        {
            DrawSummarySlide(g, step.SlideType, baseImg);
        }
        else
        {
            g.DrawImage(baseImg, new Rectangle(0, 0, 1920, 1080));

            if (step.DrawSimulatedReviewModal)
            {
                DrawSimulatedApproveModal(g);
            }

            // Highlight Box around target UI area
            if (step.HighlightRect.Width > 0 && step.HighlightRect.Height > 0)
            {
                Rectangle hr = step.HighlightRect;
                using (GraphicsPath hp = RoundedRect(hr, 12))
                {
                    using (Pen outerGlow = new Pen(Color.FromArgb(95, 245, 158, 11), 9f))
                    {
                        g.DrawPath(outerGlow, hp);
                    }
                    using (Pen innerBorder = new Pen(Color.FromArgb(255, 251, 191, 36), 3f))
                    {
                        g.DrawPath(innerBorder, hp);
                    }
                }

                // Step Badge on top-left of highlight box
                if (!string.IsNullOrEmpty(step.StepBadge))
                {
                    int bx = Math.Max(12, hr.Left);
                    int by = Math.Max(68, hr.Top - 30);
                    Rectangle badgeRect = new Rectangle(bx, by, 145, 26);
                    using (GraphicsPath bp = RoundedRect(badgeRect, 8))
                    using (LinearGradientBrush bb = new LinearGradientBrush(badgeRect, Color.FromArgb(245, 158, 11), Color.FromArgb(234, 88, 12), 0f))
                    {
                        g.FillPath(bb, bp);
                    }
                    using (Font fBadge = new Font("Segoe UI", 9.5f, FontStyle.Bold))
                    using (SolidBrush bWhite = new SolidBrush(Color.White))
                    {
                        g.DrawString(step.StepBadge, fBadge, bWhite, bx + 10, by + 4);
                    }
                }
            }

            // Callout Annotation Box + Pointer Line to CursorEnd
            Rectangle calloutRect = new Rectangle(step.CalloutPos.X, step.CalloutPos.Y, step.CalloutSize.Width, step.CalloutSize.Height);
            DrawPointerLine(g, calloutRect, step.CursorEnd);

            Rectangle shadowRect = new Rectangle(calloutRect.X + 6, calloutRect.Y + 8, calloutRect.Width, calloutRect.Height);
            using (GraphicsPath sp = RoundedRect(shadowRect, 16))
            using (SolidBrush sb = new SolidBrush(Color.FromArgb(140, 0, 0, 0)))
            {
                g.FillPath(sb, sp);
            }

            using (GraphicsPath cp = RoundedRect(calloutRect, 16))
            using (SolidBrush cb = new SolidBrush(Color.FromArgb(244, 15, 23, 42)))
            using (Pen cPen = new Pen(Color.FromArgb(230, 245, 158, 11), 2.2f))
            {
                g.FillPath(cb, cp);
                g.DrawPath(cPen, cp);
            }

            using (Font fAccess = new Font("Segoe UI", 9.5f, FontStyle.Bold))
            using (Font fTitle = new Font("Segoe UI", 14f, FontStyle.Bold))
            using (Font fBullet = new Font("Segoe UI", 11f, FontStyle.Regular))
            using (SolidBrush bAmber = new SolidBrush(Color.FromArgb(251, 191, 36)))
            using (SolidBrush bWhite = new SolidBrush(Color.White))
            using (SolidBrush bSlate = new SolidBrush(Color.FromArgb(226, 232, 240)))
            {
                Rectangle accessPill = new Rectangle(calloutRect.X + 18, calloutRect.Y + 14, calloutRect.Width - 36, 26);
                using (GraphicsPath ap = RoundedRect(accessPill, 8))
                using (SolidBrush ab = new SolidBrush(Color.FromArgb(45, 245, 158, 11)))
                {
                    g.FillPath(ab, ap);
                }
                g.DrawString("HOW TO ACCESS: " + step.HowToAccess, fAccess, bAmber, calloutRect.X + 28, calloutRect.Y + 19);

                g.DrawString(step.CalloutTitle, fTitle, bWhite, calloutRect.X + 18, calloutRect.Y + 48);

                int curY = calloutRect.Y + 80;
                if (step.Bullets != null)
                {
                    foreach (string b in step.Bullets)
                    {
                        g.DrawString("•  " + b, fBullet, bSlate, new RectangleF(calloutRect.X + 18, curY, calloutRect.Width - 34, 48));
                        curY += (b.Length > 68 ? 40 : 28);
                    }
                }
            }

            // Animated Cursor & Click Ripple
            DrawCursor(g, cursorPos, rippleProgress);
        }

        // Bottom Subtitle & Investor Pitch Narration Bar (y = 988..1080)
        Rectangle subBar = new Rectangle(0, 988, 1920, 92);
        using (SolidBrush sb = new SolidBrush(Color.FromArgb(238, 9, 13, 26)))
        {
            g.FillRectangle(sb, subBar);
        }
        using (Pen topLine = new Pen(Color.FromArgb(140, 245, 158, 11), 1.5f))
        {
            g.DrawLine(topLine, 0, 988, 1920, 988);
        }

        int curSec = globalFrameIndex / 10;
        int totSec = totalFrames / 10;
        string timeStr = string.Format("{0:00}:{1:00} / {2:00}:{3:00}", curSec / 60, curSec % 60, totSec / 60, totSec % 60);

        using (Font fChap = new Font("Segoe UI", 10f, FontStyle.Bold))
        using (Font fSub = new Font("Segoe UI", 13f, FontStyle.Regular))
        using (SolidBrush bAmber = new SolidBrush(Color.FromArgb(251, 191, 36)))
        using (SolidBrush bWhite = new SolidBrush(Color.White))
        using (SolidBrush bEmerald = new SolidBrush(Color.FromArgb(52, 211, 153)))
        {
            g.DrawString(step.ChapterTitle.ToUpperInvariant() + "   •   " + timeStr, fChap, bAmber, 36, 998);
            g.DrawString("● ZERO-CRUD MODE: READ-ONLY PORTAL WALKTHROUGH (bizops@gmail.com)", fChap, bEmerald, 1410, 998);
            g.DrawString(step.SubtitleText, fSub, bWhite, new RectangleF(36, 1022, 1848, 48));
        }

        // Progress bar at bottom 5px
        float pct = (float)globalFrameIndex / (float)totalFrames;
        int progW = (int)(1920 * pct);
        using (SolidBrush bgProg = new SolidBrush(Color.FromArgb(255, 30, 41, 59)))
        {
            g.FillRectangle(bgProg, 0, 1074, 1920, 6);
        }
        if (progW > 0)
        {
            using (LinearGradientBrush fgProg = new LinearGradientBrush(new Rectangle(0, 1074, Math.Max(10, progW), 6), Color.FromArgb(245, 158, 11), Color.FromArgb(234, 88, 12), 0f))
            {
                g.FillRectangle(fgProg, 0, 1074, progW, 6);
            }
        }
    }

    public static void BuildVideo(string screenshotsDir, string outputMp4Path)
    {
        List<StepSpec> steps = new List<StepSpec>
        {
            // 0:00 - 0:09 (90 frames)
            new StepSpec {
                ImageFile = "03_overview_dashboard.png",
                DurationFrames = 90,
                SlideType = 1,
                ChapterTitle = "Opening Summary (1/2) • Executive Pitch Overview",
                SubtitleText = "Welcome to the Gurukul.AI BizOps & Subscription Governance Web Portal — our centralized command center for multi-tier monetization, AI token metering, and cost governance."
            },
            // 0:09 - 0:18 (90 frames)
            new StepSpec {
                ImageFile = "03_overview_dashboard.png",
                DurationFrames = 90,
                SlideType = 2,
                ChapterTitle = "Opening Summary (2/2) • 7 Core Governance Modules",
                SubtitleText = "In the next 3 minutes, we will flow through all 7 left-navigation modules as BIZ-OPS user bizops@gmail.com, inspecting every interactive form in read-only Zero-CRUD mode."
            },
            // 0:18 - 0:25 (70 frames)
            new StepSpec {
                ImageFile = "01_signin_initial.png",
                DurationFrames = 70,
                SlideType = 0,
                ChapterTitle = "Scene 1 • Role-Based Portal Authentication",
                StepBadge = "STEP 1 • RBAC GUARD",
                HowToAccess = "Launch http://127.0.0.1/bizops/ ➔ AuthModal Guard",
                CalloutTitle = "Role-Gated BizOps Portal Sign-In",
                Bullets = new string[] {
                    "Strictly restricts console access to BIZ-OPS, ADMIN, SYS-ADMIN & SUPER-ADMIN",
                    "Authenticates via gurukul-ai-user-iam-and-rbac-mgmt-service (Port 8082)",
                    "Enter authorized email (bizops@gmail.com) in the Username / Email input"
                },
                SubtitleText = "When accessing the BizOps portal, an authentication guard enforces Role-Based Access Control. Let's enter the BIZ-OPS officer email bizops@gmail.com.",
                HighlightRect = new Rectangle(736, 195, 448, 550),
                CursorStart = new Point(400, 300),
                CursorEnd = new Point(960, 511),
                CalloutPos = new Point(1225, 250),
                CalloutSize = new Size(640, 215),
                ClickRipple = true
            },
            // 0:25 - 0:34 (90 frames)
            new StepSpec {
                ImageFile = "02_signin_filled.png",
                DurationFrames = 90,
                SlideType = 0,
                ChapterTitle = "Scene 1 • Signing In as BIZ-OPS Officer",
                StepBadge = "STEP 2 • SIGN IN CTA",
                HowToAccess = "Enter Password (Hell0Mag$) ➔ Click 'Sign In to BizOps'",
                CalloutTitle = "Base64 & JWT Bearer Token Handshake",
                Bullets = new string[] {
                    "Credentials filled: bizops@gmail.com + masked password",
                    "Encodes password to Base64 and validates role claims against IAM service",
                    "Click 'Sign In to BizOps' to establish an authenticated BIZ-OPS session"
                },
                SubtitleText = "With bizops@gmail.com and password entered, we click 'Sign In to BizOps' to verify our BIZ-OPS role and load live platform telemetry.",
                HighlightRect = new Rectangle(762, 480, 396, 195),
                CursorStart = new Point(960, 511),
                CursorEnd = new Point(960, 645),
                CalloutPos = new Point(1225, 430),
                CalloutSize = new Size(640, 215),
                ClickRipple = true
            },
            // 0:34 - 0:42 (80 frames)
            new StepSpec {
                ImageFile = "03_overview_dashboard.png",
                DurationFrames = 80,
                SlideType = 0,
                ChapterTitle = "Scene 2 • Overview & Executive Analytics (/overview)",
                StepBadge = "STEP 3 • HEADER & CTAs",
                HowToAccess = "Left Nav ➔ Overview & Analytics (Default Landing View)",
                CalloutTitle = "Branded Sticky Header & Quick Launchers",
                Bullets = new string[] {
                    "Top-right header verifies active officer ('Amit Srivastava • BIZ-OPS' badge)",
                    "Welcome Banner provides 1-click CTAs: '+ Create Promotion' & 'View Usage Telemetry'",
                    "Manual Refresh button syncs live metrics across all 5 backend endpoints"
                },
                SubtitleText = "Upon login, we land on the Overview & Analytics dashboard. The sticky header confirms our active BIZ-OPS role alongside quick-action launchers.",
                HighlightRect = new Rectangle(276, 86, 1612, 108),
                CursorStart = new Point(960, 645),
                CursorEnd = new Point(1565, 140),
                CalloutPos = new Point(1180, 225),
                CalloutSize = new Size(670, 215),
                ClickRipple = false
            },
            // 0:42 - 0:50 (80 frames)
            new StepSpec {
                ImageFile = "03_overview_dashboard.png",
                DurationFrames = 80,
                SlideType = 0,
                ChapterTitle = "Scene 2 • Executive KPIs & Provider Spend Attribution",
                StepBadge = "STEP 4 • UNIT ECONOMICS",
                HowToAccess = "Overview & Analytics ➔ KPI Cards & Provider Breakdown",
                CalloutTitle = "Real-Time Margin & Multi-Model Telemetry",
                Bullets = new string[] {
                    "4 Executive KPIs: $142.85 Total Spend ($428.50/mo run-rate), 3.45M Tokens, 38 Subs",
                    "LLM Provider Distribution: OpenAI (57%), Gemini (28%), Anthropic (12%), Llama (3%)",
                    "Operational Health monitors Daily Cost Guardrail ($100/$500) & 99.9% LLM uptime"
                },
                SubtitleText = "Four real-time KPI cards track total LLM spend, monthly run-rate, metered tokens, and active subscriptions, paired with per-provider spend attribution.",
                HighlightRect = new Rectangle(276, 206, 1612, 465),
                CursorStart = new Point(1565, 140),
                CursorEnd = new Point(820, 480),
                CalloutPos = new Point(1170, 690),
                CalloutSize = new Size(690, 215),
                ClickRipple = false
            },
            // 0:50 - 0:58 (80 frames)
            new StepSpec {
                ImageFile = "04_overview_theme_toggle.png",
                DurationFrames = 80,
                SlideType = 0,
                ChapterTitle = "Scene 2 • Dark / Light Theme Ergonomics",
                StepBadge = "STEP 5 • THEME TOGGLE",
                HowToAccess = "Top-Right Header ➔ Click Sun / Moon Theme Toggle Button",
                CalloutTitle = "Instant Light & Dark Mode Adaptability",
                Bullets = new string[] {
                    "Click the theme switcher at (1721, 32) to toggle between Dark and Light modes",
                    "Consistent warm amber/orange visual identity across all 7 BizOps modules",
                    "Persists operator preference in localStorage across portal sessions"
                },
                SubtitleText = "Clicking the theme toggle button in the top-right header switches the entire console between Dark Mode and high-contrast Light Mode.",
                HighlightRect = new Rectangle(1695, 8, 52, 50),
                CursorStart = new Point(820, 480),
                CursorEnd = new Point(1721, 32),
                CalloutPos = new Point(1160, 95),
                CalloutSize = new Size(670, 210),
                ClickRipple = true
            },
            // 0:58 - 1:06 (80 frames)
            new StepSpec {
                ImageFile = "05_plan_management_top.png",
                DurationFrames = 80,
                SlideType = 0,
                ChapterTitle = "Scene 3 • Tier & Plan Management (/plan-management)",
                StepBadge = "STEP 6 • STUDENT TIERS",
                HowToAccess = "Left Sidebar ➔ Click 'Tier & Plan Management'",
                CalloutTitle = "5 Core Platform Tiers: Default & Student Plans",
                Bullets = new string[] {
                    "Standard Plan (DEFAULT, ₹0): 6-mo trial, Offline Local AI, gates deep diagnostics",
                    "Student Pro (₹299): Dual Standard Local + Accelerated Cloud AI for Exam Prep",
                    "Student Pro Max (₹599, PRO MAX): Unrestricted 'Analyze Distribution' & 'Analyze Me!'"
                },
                SubtitleText = "Selecting 'Tier & Plan Management' in the left sidebar reveals our 5 subscription tiers, starting with Standard, Student Pro, and Student Pro Max.",
                HighlightRect = new Rectangle(12, 138, 232, 46),
                CursorStart = new Point(1721, 32),
                CursorEnd = new Point(128, 161),
                CalloutPos = new Point(310, 710),
                CalloutSize = new Size(730, 215),
                ClickRipple = true
            },
            // 1:06 - 1:14 (80 frames)
            new StepSpec {
                ImageFile = "06_plan_management_bottom.png",
                DurationFrames = 80,
                SlideType = 0,
                ChapterTitle = "Scene 3 • Institutional Faculty Plans & Token Quotas",
                StepBadge = "STEP 7 • FACULTY TIERS",
                HowToAccess = "Tier & Plan Management ➔ Scroll to Faculty Pro & Faculty Pro Max",
                CalloutTitle = "B2B Institutional Tiers for Question Bank KB RAG",
                Bullets = new string[] {
                    "Faculty Pro (₹999) & Faculty Pro Max (₹1,999) power Question Bank KB RAG portal",
                    "Displays Daily & Weekly Token Quota Limits and supported AI inference modes",
                    "Click 'Configure Plan' on Student Pro Max to inspect the configuration form"
                },
                SubtitleText = "Scrolling down shows our institutional Faculty Pro and Faculty Pro Max tiers for the Question Bank RAG portal. Let's click 'Configure Plan' on Student Pro Max.",
                HighlightRect = new Rectangle(1384, 514, 370, 48),
                CursorStart = new Point(128, 161),
                CursorEnd = new Point(1569, 538),
                CalloutPos = new Point(1140, 210),
                CalloutSize = new Size(710, 215),
                ClickRipple = true
            },
            // 1:14 - 1:24 (100 frames)
            new StepSpec {
                ImageFile = "07_plan_configure_modal.png",
                DurationFrames = 100,
                SlideType = 0,
                ChapterTitle = "Scene 3 • Interactive Plan Configuration Modal",
                StepBadge = "STEP 8 • PLAN FORM",
                HowToAccess = "Plan Card ➔ Click 'Configure Plan' CTA Button",
                CalloutTitle = "Granular Pricing, Quota & AI Mode Controls",
                Bullets = new string[] {
                    "Edit Price in INR (₹599), Trial Period, and Billing Cycle duration",
                    "Set Daily Token Limit (150,000) and Weekly Token Limit (750,000) ceilings",
                    "Configure custom Plan Icon and toggle Standard Local vs. Advanced Cloud AI modes"
                },
                SubtitleText = "The Configure Plan modal gives BIZ-OPS officers full control over INR pricing, trial duration, daily and weekly token caps, and supported AI inference modes.",
                HighlightRect = new Rectangle(595, 195, 730, 650),
                CursorStart = new Point(1569, 538),
                CursorEnd = new Point(960, 520),
                CalloutPos = new Point(25, 250),
                CalloutSize = new Size(545, 240),
                ClickRipple = false
            },
            // 1:24 - 1:32 (80 frames)
            new StepSpec {
                ImageFile = "07_plan_configure_modal.png",
                DurationFrames = 80,
                SlideType = 0,
                ChapterTitle = "Scene 3 • Closing Plan Modal Without Saving (Zero-CRUD)",
                StepBadge = "STEP 9 • CANCEL EDIT",
                HowToAccess = "Configure Plan Modal ➔ Click 'Cancel' Button",
                CalloutTitle = "Non-Destructive Form Exit (Zero-CRUD Policy)",
                Bullets = new string[] {
                    "Per our Zero-CRUD demo policy, we do NOT click 'Save Plan Tier' or 'Deactivate'",
                    "Clicking 'Cancel' at (1082, 811) discards the modal cleanly without DB mutation",
                    "When saved in production, changes propagate immediately to consumer portals"
                },
                SubtitleText = "Following our strict Zero-CRUD policy, we do not save or toggle plan status. Instead, we click 'Cancel' to exit the form cleanly.",
                HighlightRect = new Rectangle(1040, 788, 84, 45),
                CursorStart = new Point(960, 520),
                CursorEnd = new Point(1082, 811),
                CalloutPos = new Point(25, 550),
                CalloutSize = new Size(545, 235),
                ClickRipple = true
            },
            // 1:32 - 1:39 (70 frames)
            new StepSpec {
                ImageFile = "08a_requests_pending.png",
                DurationFrames = 70,
                SlideType = 0,
                ChapterTitle = "Scene 4 • Subscription Requests Queue (/requests)",
                StepBadge = "STEP 10 • REQUESTS NAV",
                HowToAccess = "Left Sidebar ➔ Click 'Subscription Requests'",
                CalloutTitle = "Subscription Lifecycle & Approval Queue",
                Bullets = new string[] {
                    "Central queue for Trial, Purchase, Upgrade & Trial Extension user requests",
                    "Status filter pills: PENDING, APPROVED, REJECTED, and ALL with instant search",
                    "Enforces the One Active Plan per User rule across the platform"
                },
                SubtitleText = "Next, we click 'Subscription Requests' in the left navigation to manage incoming user requests for plan trials, purchases, upgrades, and extensions.",
                HighlightRect = new Rectangle(12, 178, 232, 46),
                CursorStart = new Point(1082, 811),
                CursorEnd = new Point(128, 201),
                CalloutPos = new Point(320, 480),
                CalloutSize = new Size(680, 215),
                ClickRipple = true
            },
            // 1:39 - 1:46 (70 frames)
            new StepSpec {
                ImageFile = "08b_requests_all.png",
                DurationFrames = 70,
                SlideType = 0,
                ChapterTitle = "Scene 4 • Filtering Historical & Approved Requests",
                StepBadge = "STEP 11 • FILTER TABS",
                HowToAccess = "Subscription Requests ➔ Click 'ALL' / 'APPROVED' Filter Tab",
                CalloutTitle = "Complete Auditability of User Plan Requests",
                Bullets = new string[] {
                    "Displays requester email, target tier, INR price, request type & timestamps",
                    "Shows reviewer attribution, review date, role transition & custom remarks",
                    "Let's inspect the Approve / Reject decision modal workflow"
                },
                SubtitleText = "Switching to the 'ALL' and 'APPROVED' filter tabs displays processed requests with applicant details, plan pricing, reviewer attribution, and role transition badges.",
                HighlightRect = new Rectangle(295, 216, 360, 42),
                CursorStart = new Point(128, 201),
                CursorEnd = new Point(619, 237),
                CalloutPos = new Point(1160, 190),
                CalloutSize = new Size(700, 215),
                ClickRipple = true
            },
            // 1:46 - 1:54 (80 frames)
            new StepSpec {
                ImageFile = "08b_requests_all.png",
                DurationFrames = 80,
                SlideType = 0,
                DrawSimulatedReviewModal = true,
                ChapterTitle = "Scene 4 • Review Modal, Auto Role Promotion & Email Dispatch",
                StepBadge = "STEP 12 • REVIEW MODAL",
                HowToAccess = "Pending Request Row ➔ Click 'Approve' or 'Reject' ➔ Click 'Cancel'",
                CalloutTitle = "Automated USER ➔ STUDENT / FACULTY Promotion",
                Bullets = new string[] {
                    "Approving a request auto-upgrades USER role to STUDENT or FACULTY via IAM/Profile",
                    "Terminates active user session to force JWT re-login with elevated role claims",
                    "Dispatches responsive HTML emails (12 MongoDB templates) • Click 'Cancel' (No CRUD)"
                },
                SubtitleText = "Opening the Review Modal shows how approval automatically promotes a USER to STUDENT or FACULTY, refreshes their JWT session, and sends an HTML email. We click Cancel.",
                HighlightRect = new Rectangle(660, 230, 600, 490),
                CursorStart = new Point(619, 237),
                CursorEnd = new Point(1012, 668),
                CalloutPos = new Point(25, 260),
                CalloutSize = new Size(610, 240),
                ClickRipple = true
            },
            // 1:54 - 2:00 (60 frames)
            new StepSpec {
                ImageFile = "11b_requests_rejected_tab.png",
                DurationFrames = 60,
                SlideType = 0,
                ChapterTitle = "Scene 4 • Inspecting Rejected Requests & Reviewer Notes",
                StepBadge = "STEP 13 • REJECTED TAB",
                HowToAccess = "Subscription Requests ➔ Click 'REJECTED' Filter Tab",
                CalloutTitle = "Transparent Rejection Feedback & Upgrade Offers",
                Bullets = new string[] {
                    "Filter by 'REJECTED' at (547, 237) to inspect declined trial/upgrade requests",
                    "Captures BIZ-OPS reviewer feedback notes sent directly to the user's email",
                    "Trial extension rejection emails automatically include GURUKUL2026 (25% off) coupon"
                },
                SubtitleText = "Clicking the 'REJECTED' tab shows declined requests along with reviewer remarks that are automatically emailed to the applicant.",
                HighlightRect = new Rectangle(500, 218, 95, 38),
                CursorStart = new Point(1012, 668),
                CursorEnd = new Point(547, 237),
                CalloutPos = new Point(1140, 190),
                CalloutSize = new Size(710, 215),
                ClickRipple = true
            },
            // 2:00 - 2:09 (90 frames)
            new StepSpec {
                ImageFile = "12_llm_usage_all.png",
                DurationFrames = 90,
                SlideType = 0,
                ChapterTitle = "Scene 5 • LLM Usages & Model Metering (/llm-usage)",
                StepBadge = "STEP 14 • LLM METERING",
                HowToAccess = "Left Sidebar ➔ Click 'LLM Usages & Metering'",
                CalloutTitle = "Granular Per-Invocation Token & Cost Telemetry",
                Bullets = new string[] {
                    "3 Summary Cards: Total Filtered Spend ($0.0566), Tokens (9,780) & Avg Latency (1185 ms)",
                    "Logs Timestamp, Caller Microservice, AI Provider, Model, User ID, Prompt/Completion Tokens",
                    "Tracks invocations from exam-prep-chat-service & question-bank-kb-rag-service"
                },
                SubtitleText = "Navigating to 'LLM Usages & Metering' provides granular observability into every AI model call, including prompt and completion tokens, latency, and exact cost.",
                HighlightRect = new Rectangle(12, 218, 232, 46),
                CursorStart = new Point(547, 237),
                CursorEnd = new Point(128, 241),
                CalloutPos = new Point(1140, 680),
                CalloutSize = new Size(720, 220),
                ClickRipple = true
            },
            // 2:09 - 2:18 (90 frames)
            new StepSpec {
                ImageFile = "13_llm_usage_filtered.png",
                DurationFrames = 90,
                SlideType = 0,
                ChapterTitle = "Scene 5 • Multi-Dimensional Provider & Service Filtering",
                StepBadge = "STEP 15 • FILTER LOGS",
                HowToAccess = "LLM Usages & Metering ➔ Search Box & Provider / Caller Dropdowns",
                CalloutTitle = "Drill-Down Cost Attribution by Provider & Service",
                Bullets = new string[] {
                    "Select 'OpenAI' in the Provider dropdown at (1654, 343) to isolate GPT-4o / Mini calls",
                    "Summary cards dynamically recalculate ($0.0369 spend, 4,650 tokens, 1273 ms latency)",
                    "Supports instant search by User ID, Model name, or calling microservice"
                },
                SubtitleText = "Using the multi-dimensional filter bar, BIZ-OPS officers can isolate specific AI providers like OpenAI or filter by calling microservice in real time.",
                HighlightRect = new Rectangle(1585, 320, 292, 45),
                CursorStart = new Point(128, 241),
                CursorEnd = new Point(1654, 343),
                CalloutPos = new Point(1140, 660),
                CalloutSize = new Size(720, 220),
                ClickRipple = true
            },
            // 2:18 - 2:25 (70 frames)
            new StepSpec {
                ImageFile = "14_cost_caps_quotas.png",
                DurationFrames = 70,
                SlideType = 0,
                ChapterTitle = "Scene 6 • Cost Caps & Quota Policies (/quotas)",
                StepBadge = "STEP 16 • COST CAPS",
                HowToAccess = "Left Sidebar (Governance & Audit) ➔ Click 'Cost Caps & Quotas'",
                CalloutTitle = "Hard Spend Ceilings & Payload Safeguards",
                Bullets = new string[] {
                    "Global Daily Spend Ceiling ($500 USD) pauses non-essential AI calls if breached",
                    "Max Allowed Prompt Tokens per Call (16,000) prevents runaway payload spikes",
                    "Backend /check-limit/{user_id} endpoint enforces daily/weekly user quotas"
                },
                SubtitleText = "Under Governance & Audit, 'Cost Caps & Quotas' protects platform margins with a Global Daily Spend Ceiling and maximum prompt token limits per call.",
                HighlightRect = new Rectangle(12, 300, 232, 46),
                CursorStart = new Point(1654, 343),
                CursorEnd = new Point(128, 324),
                CalloutPos = new Point(1080, 220),
                CalloutSize = new Size(760, 220),
                ClickRipple = true
            },
            // 2:25 - 2:32 (70 frames)
            new StepSpec {
                ImageFile = "14_cost_caps_quotas.png",
                DurationFrames = 70,
                SlideType = 0,
                ChapterTitle = "Scene 6 • Automated Fallback Routing & Peak Throttling",
                StepBadge = "STEP 17 • RESILIENCY",
                HowToAccess = "Cost Caps & Quotas ➔ Fallback Model Select & Throttling Toggle",
                CalloutTitle = "Rate-Limit Failover & Peak Exam Hour Throttling",
                Bullets = new string[] {
                    "Automated Fallback Model Routing transparently fails over on HTTP 429 rate limits",
                    "Dynamic Token Throttling protects capacity for paying subscribers during peak hours",
                    "Inspected in read-only mode without clicking 'Save Policies' (Zero-CRUD)"
                },
                SubtitleText = "Automated fallback routing transparently shifts traffic to cost-effective models during provider rate-limits, while dynamic throttling protects peak exam capacity.",
                HighlightRect = new Rectangle(295, 250, 745, 385),
                CursorStart = new Point(128, 324),
                CursorEnd = new Point(473, 484),
                CalloutPos = new Point(1080, 470),
                CalloutSize = new Size(760, 220),
                ClickRipple = false
            },
            // 2:32 - 2:39 (70 frames)
            new StepSpec {
                ImageFile = "15_promotions_grid.png",
                DurationFrames = 70,
                SlideType = 0,
                ChapterTitle = "Scene 7 • Promotions & Coupon Campaigns (/promotions)",
                StepBadge = "STEP 18 • PROMOTIONS",
                HowToAccess = "Left Sidebar ➔ Click 'Promotions & Coupons' ➔ Click '+ New Promotion Code'",
                CalloutTitle = "Growth Marketing & Coupon Redemption Tracking",
                Bullets = new string[] {
                    "Active promo campaigns: DIWALI50 (50% OFF), SCHOLAR2026 (25% OFF), WELCOME100",
                    "Visual progress bars track redemptions vs. max quota with 1-click copy-to-clipboard",
                    "Click '+ New Promotion Code' at (1780, 141) to open the campaign creation form"
                },
                SubtitleText = "In 'Promotions & Coupons', BIZ-OPS teams manage seasonal discount codes and track live redemptions. Let's click '+ New Promotion Code' to inspect the form.",
                HighlightRect = new Rectangle(1684, 118, 190, 45),
                CursorStart = new Point(473, 484),
                CursorEnd = new Point(1780, 141),
                CalloutPos = new Point(1120, 480),
                CalloutSize = new Size(740, 220),
                ClickRipple = true
            },
            // 2:39 - 2:46 (70 frames)
            new StepSpec {
                ImageFile = "16_promotion_create_modal.png",
                DurationFrames = 70,
                SlideType = 0,
                ChapterTitle = "Scene 7 • Create Promotion Campaign Modal (Zero-CRUD Cancel)",
                StepBadge = "STEP 19 • PROMO MODAL",
                HowToAccess = "Create Promotion Modal ➔ Inspect Fields ➔ Click 'Cancel'",
                CalloutTitle = "Configurable Discount %, Quota & Validity Dates",
                Bullets = new string[] {
                    "Define custom uppercase Promo Code, Discount %, and Max Redemptions ceiling",
                    "Enforce strict campaign start and expiration dates (Valid From / Valid Until)",
                    "Click 'Cancel' at (968, 684) to close without creating a record (Zero-CRUD)"
                },
                SubtitleText = "The Create Promotion Campaign modal configures the voucher code, discount percentage, max redemptions, and validity window. We click 'Cancel' to exit without saving.",
                HighlightRect = new Rectangle(710, 310, 500, 405),
                CursorStart = new Point(1780, 141),
                CursorEnd = new Point(968, 684),
                CalloutPos = new Point(50, 340),
                CalloutSize = new Size(620, 230),
                ClickRipple = true
            },
            // 2:46 - 2:51 (50 frames)
            new StepSpec {
                ImageFile = "17_audit_logs_list.png",
                DurationFrames = 50,
                SlideType = 0,
                ChapterTitle = "Scene 8 • BizOps Governance Audit Trail (/audit-logs)",
                StepBadge = "STEP 20 • AUDIT TRAIL",
                HowToAccess = "Left Sidebar ➔ Click 'BizOps Audit Trail'",
                CalloutTitle = "Immutable Administrative Compliance Log",
                Bullets = new string[] {
                    "Records every plan edit, status toggle, promo launch & request approval/rejection",
                    "Captures Actor User ID, Role badge (BIZ-OPS / ADMIN), Target Entity & Timestamp",
                    "Click the expand chevron (⌄) at (1853, 317) to inspect the raw JSON event payload"
                },
                SubtitleText = "Next, we open 'BizOps Audit Trail', which records an immutable log of every administrative action. Let's click the expand chevron on the first audit event.",
                HighlightRect = new Rectangle(1833, 297, 40, 40),
                CursorStart = new Point(968, 684),
                CursorEnd = new Point(1853, 317),
                CalloutPos = new Point(1100, 520),
                CalloutSize = new Size(740, 220),
                ClickRipple = true
            },
            // 2:51 - 2:56 (50 frames)
            new StepSpec {
                ImageFile = "18_audit_logs_expanded.png",
                DurationFrames = 50,
                SlideType = 0,
                ChapterTitle = "Scene 8 • JSON Payload Inspector & Cross-Portal Ecosystem Links",
                StepBadge = "STEP 21 • JSON & LINKS",
                HowToAccess = "Expanded Audit Log JSON + Left Sidebar 'PLATFORM LINKS'",
                CalloutTitle = "Full JSON Payload & Unified Sibling Portal Links",
                Bullets = new string[] {
                    "Expanded Event Payload Details reveals exact JSON parameters & reviewer notes",
                    "Left Sidebar 'PLATFORM LINKS' provides 1-click navigation to sibling portals:",
                    "Admin Portal (/admin/), User Profile (/profile/), Exam Prep Chat (/chat/) & KB RAG (/kb/)"
                },
                SubtitleText = "Expanding the event reveals the immutable JSON payload details, while the sidebar's Platform Links connect directly to the Admin, Profile, Chat, and KB RAG portals.",
                HighlightRect = new Rectangle(10, 442, 236, 172),
                CursorStart = new Point(1853, 317),
                CursorEnd = new Point(128, 521),
                CalloutPos = new Point(1100, 620),
                CalloutSize = new Size(750, 230),
                ClickRipple = false
            },
            // 2:56 - 3:00 (40 frames)
            new StepSpec {
                ImageFile = "03_overview_dashboard.png",
                DurationFrames = 40,
                SlideType = 3,
                ChapterTitle = "Closing Summary • Gurukul.AI BizOps & Subscription Governance",
                SubtitleText = "Thank you for watching. Gurukul.AI BizOps delivers the unit-economics visibility, automated subscription lifecycle, and AI cost governance built for scale."
            }
        };

        int totalFrames = 0;
        foreach (var s in steps) totalFrames += s.DurationFrames;

        Dictionary<string, Image> imgCache = new Dictionary<string, Image>();
        foreach (var s in steps)
        {
            if (!string.IsNullOrEmpty(s.ImageFile) && !imgCache.ContainsKey(s.ImageFile))
            {
                string p = Path.Combine(screenshotsDir, s.ImageFile);
                imgCache[s.ImageFile] = Image.FromFile(p);
            }
        }

        using (MfMp4Writer writer = new MfMp4Writer(outputMp4Path, 1920, 1080, 10, 850000))
        using (Bitmap canvas = new Bitmap(1920, 1080, PixelFormat.Format32bppRgb))
        using (Graphics g = Graphics.FromImage(canvas))
        {
            int globalFrame = 0;
            for (int idx = 0; idx < steps.Count; idx++)
            {
                StepSpec step = steps[idx];
                Image baseImg = (!string.IsNullOrEmpty(step.ImageFile) && imgCache.ContainsKey(step.ImageFile))
                    ? imgCache[step.ImageFile]
                    : null;

                if (step.SlideType > 0)
                {
                    // Render summary slide in 10-frame (1s) chunks so timer/progress updates smoothly
                    int remaining = step.DurationFrames;
                    while (remaining > 0)
                    {
                        int chunk = Math.Min(10, remaining);
                        RenderAnnotatedFrame(g, baseImg, step, Point.Empty, 0f, globalFrame, totalFrames);
                        writer.WriteFrame(canvas, chunk);
                        globalFrame += chunk;
                        remaining -= chunk;
                    }
                }
                else
                {
                    int moveFrames = Math.Min(12, step.DurationFrames / 3);
                    int rippleFrames = step.ClickRipple ? 6 : 0;
                    int holdFrames = step.DurationFrames - moveFrames - rippleFrames;

                    // 1. Animated cursor movement (1 frame each)
                    for (int f = 0; f < moveFrames; f++)
                    {
                        float t = (float)(f + 1) / (float)moveFrames;
                        float ease = 1f - (float)Math.Pow(1f - t, 3);
                        int cx = (int)(step.CursorStart.X + (step.CursorEnd.X - step.CursorStart.X) * ease);
                        int cy = (int)(step.CursorStart.Y + (step.CursorEnd.Y - step.CursorStart.Y) * ease);
                        RenderAnnotatedFrame(g, baseImg, step, new Point(cx, cy), 0f, globalFrame, totalFrames);
                        writer.WriteFrame(canvas, 1);
                        globalFrame += 1;
                    }

                    // 2. Click ripple animation
                    for (int f = 0; f < rippleFrames; f++)
                    {
                        float rp = (float)(f + 1) / (float)rippleFrames;
                        RenderAnnotatedFrame(g, baseImg, step, step.CursorEnd, rp, globalFrame, totalFrames);
                        writer.WriteFrame(canvas, 1);
                        globalFrame += 1;
                    }

                    // 3. Hold with 10-frame (1s) clock/progress updates
                    int remHold = holdFrames;
                    while (remHold > 0)
                    {
                        int chunk = Math.Min(10, remHold);
                        RenderAnnotatedFrame(g, baseImg, step, step.CursorEnd, 0f, globalFrame, totalFrames);
                        writer.WriteFrame(canvas, chunk);
                        globalFrame += chunk;
                        remHold -= chunk;
                    }
                }
            }
        }

        foreach (var kv in imgCache)
        {
            kv.Value.Dispose();
        }
    }
}
"@

Add-Type -TypeDefinition $csharpCode -ReferencedAssemblies System.Drawing

$screenshotsDir = "C:\Users\amits\.gemini\antigravity\brain\777fc256-e807-41eb-ac08-befa3a89fdc3\scratch\screenshots"
$artifactVideo  = "C:\Users\amits\.gemini\antigravity\brain\777fc256-e807-41eb-ac08-befa3a89fdc3\Gurukul_AI_BizOps_Investor_Pitch_Video.mp4"
$workspaceVideo = "c:\Users\amits\Workspace\Gurukul.AI\gurukul-ai-bizops-web-portal-ui\Gurukul_AI_BizOps_Investor_Pitch_Video.mp4"
$adminWsVideo   = "c:\Users\amits\Workspace\Gurukul.AI\gurukul-ai-admin-web-portal-ui\Gurukul_AI_BizOps_Investor_Pitch_Video.mp4"

Write-Host "Building 3-minute (180s) 1080p compressed H.264 MP4 video..."
[PitchVideoBuilder]::BuildVideo($screenshotsDir, $artifactVideo)

Copy-Item -Path $artifactVideo -Destination $adminWsVideo -Force
Get-Item $artifactVideo, $adminWsVideo | ForEach-Object { "$($_.FullName) -> $([math]::Round($_.Length / 1MB, 2)) MB ($($_.Length) bytes)" }
