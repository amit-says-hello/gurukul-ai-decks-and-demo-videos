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

public class MfMp4AdminWriter : IDisposable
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

    public MfMp4AdminWriter(string outputPath, int width, int height, int fps, uint bitrate = 850000)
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

public class AdminStepSpec
{
    public string ImageFile;
    public int DurationFrames;
    public string SectionBadge;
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
    public int SlideType; // 0 = screenshot step, 1 = opening summary 1, 2 = opening summary 2, 3 = closing summary
}

public static class AdminPitchVideoBuilder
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
            int alpha = (int)((1f - rippleProgress) * 215);
            using (Pen pRing = new Pen(Color.FromArgb(alpha, 244, 63, 94), 3f))
            {
                g.DrawEllipse(pRing, p.X - r1, p.Y - r1, r1 * 2, r1 * 2);
            }
            using (SolidBrush bCore = new SolidBrush(Color.FromArgb(alpha / 2, 251, 113, 133)))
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
            using (SolidBrush fillBrush = new SolidBrush(Color.FromArgb(255, 244, 63, 94)))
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

        using (Pen glowPen = new Pen(Color.FromArgb(115, 244, 63, 94), 7f))
        {
            glowPen.StartCap = LineCap.Round;
            glowPen.EndCap = LineCap.Round;
            g.DrawLine(glowPen, startPt, targetPt);
        }

        using (Pen mainPen = new Pen(Color.FromArgb(255, 251, 113, 133), 3f))
        {
            AdjustableArrowCap arrowCap = new AdjustableArrowCap(6f, 6f, true);
            mainPen.CustomEndCap = arrowCap;
            mainPen.StartCap = LineCap.Round;
            g.DrawLine(mainPen, startPt, targetPt);
        }
    }

    private static void DrawSummarySlide(Graphics g, int slideType, Image bgImage)
    {
        g.Clear(Color.FromArgb(10, 15, 29));
        if (bgImage != null)
        {
            g.DrawImage(bgImage, new Rectangle(0, 0, 1920, 1080));
            using (SolidBrush darkOverlay = new SolidBrush(Color.FromArgb(234, 9, 14, 28)))
            {
                g.FillRectangle(darkOverlay, 0, 0, 1920, 1080);
            }
        }

        using (LinearGradientBrush topGrad = new LinearGradientBrush(new Rectangle(0, 0, 1920, 8), Color.FromArgb(244, 63, 94), Color.FromArgb(225, 29, 72), 0f))
        {
            g.FillRectangle(topGrad, 0, 0, 1920, 8);
        }

        using (Font fPill = new Font("Segoe UI", 11f, FontStyle.Bold))
        using (Font fHero = new Font("Segoe UI", 31f, FontStyle.Bold))
        using (Font fLead = new Font("Segoe UI", 14.5f, FontStyle.Regular))
        using (Font fCardTitle = new Font("Segoe UI", 16f, FontStyle.Bold))
        using (Font fCardBody = new Font("Segoe UI", 12.5f, FontStyle.Regular))
        using (SolidBrush bWhite = new SolidBrush(Color.White))
        using (SolidBrush bRose = new SolidBrush(Color.FromArgb(251, 113, 133)))
        using (SolidBrush bSlate = new SolidBrush(Color.FromArgb(203, 213, 225)))
        {
            Rectangle pillRect = new Rectangle(96, 64, 520, 36);
            using (GraphicsPath pp = RoundedRect(pillRect, 18))
            using (SolidBrush pb = new SolidBrush(Color.FromArgb(45, 244, 63, 94)))
            using (Pen pPen = new Pen(Color.FromArgb(145, 244, 63, 94), 1.5f))
            {
                g.FillPath(pb, pp);
                g.DrawPath(pPen, pp);
            }

            if (slideType == 1)
            {
                g.DrawString("GURUKUL.AI  •  EXECUTIVE INVESTOR & PRE-SALES BRIEFING", fPill, bRose, 116, 72);
                g.DrawString("Gurukul.AI Admin Control Center & Multi-Service Governance", fHero, bWhite, 92, 116);
                g.DrawString("Unified Identity, Hierarchical RBAC, Extended User Profile Lifecycle & Dynamic Configuration Management (http://127.0.0.1/admin/)", fLead, bSlate, 96, 182);

                string[,] cards = new string[4, 3]
                {
                    {
                        "1. User IAM & RBAC Service (:8082)",
                        "gurukul-ai-user-iam-and-rbac-mgmt-service",
                        "• Enforces Single SUPER-ADMIN guardrail across the entire platform\n• Atomic 3-step Admin Signup for ADMIN, SYS-ADMIN & BIZ-OPS officers\n• Role transitions synced to Profile DB via Domain-Driven Design (DDD)\n• Force Logout revokes active sessions & invalidates JWT tokens"
                    },
                    {
                        "2. User Profile Mgmt Service (:8083)",
                        "gurukul-ai-user-profile-mgmt-service",
                        "• Extended user profiles: addresses, alt contacts, preferences & buddies\n• Dedicated Base64 Avatar API with automatic IAM (:8082) fallback\n• Instant KYC verification flag (isKYCDone) & Active status toggles\n• Dedicated profile_audit_logs collection for compliance tracking"
                    },
                    {
                        "3. Config Props Mgmt Service (:8085)",
                        "gurukul-ai-config-props-mgmt-service",
                        "• Centralizes UI dropdowns & system lookups by Group, Component or Domain\n• Zero-downtime management of education levels, roles, boards & AI modes\n• 6-Hour HTTP Cache-Control (21,600s) + MD5 ETag (304 Not Modified)\n• Full JSON diff Audit Trail across CREATE, UPDATE & SETTINGS_UPDATE"
                    },
                    {
                        "4. Defense-in-Depth Role Hierarchy",
                        "Two-Section Live Demonstration (Zero-CRUD)",
                        "• Section 1 (SUPER-ADMIN — super.admin@gmail.com): Exclusive Admin Signup, unrestricted Role Change & full profile edit access\n• Section 2 (ADMIN / SYS-ADMIN — admin@gmail.com): Operational user management, SUPER-ADMIN edit protection guardrail, Audit & Configs"
                    }
                };

                for (int i = 0; i < 4; i++)
                {
                    int col = i % 2;
                    int row = i / 2;
                    Rectangle cRect = new Rectangle(96 + col * 880, 246 + row * 310, 840, 280);
                    using (GraphicsPath cp = RoundedRect(cRect, 18))
                    using (SolidBrush cb = new SolidBrush(Color.FromArgb(218, 17, 25, 44)))
                    using (Pen cPen = new Pen(Color.FromArgb(115, 244, 63, 94), 1.5f))
                    {
                        g.FillPath(cb, cp);
                        g.DrawPath(cPen, cp);
                    }
                    g.DrawString(cards[i, 0], fCardTitle, bWhite, cRect.Left + 28, cRect.Top + 24);
                    g.DrawString(cards[i, 1], fPill, bRose, cRect.Left + 28, cRect.Top + 58);
                    g.DrawString(cards[i, 2], fCardBody, bSlate, new RectangleF(cRect.Left + 28, cRect.Top + 92, cRect.Width - 56, 175));
                }
            }
            else if (slideType == 2)
            {
                g.DrawString("TWO-SECTION WALKTHROUGH AGENDA  •  HIERARCHICAL RBAC IN ACTION", fPill, bRose, 116, 72);
                g.DrawString("Section 1: SUPER-ADMIN   vs.   Section 2: ADMIN / SYS-ADMIN", fHero, bWhite, 92, 116);
                g.DrawString("Full-view (1920x1080) live walkthrough across both administrative tiers — strictly non-destructive (Zero-CRUD)", fLead, bSlate, 96, 182);

                string[,] modules = new string[7, 2]
                {
                    { "SECTION 1 (0:15 – 1:16)  •  SUPER-ADMIN Role Journey (super.admin@gmail.com)", "Exclusive 'Admin Signup' officer provisioning, unrestricted 'Role Change Console', 'Force Logout' & full 'User Profiles' edit access" },
                    { "SECTION 2 (1:16 – 2:54)  •  ADMIN / SYS-ADMIN Role Journey (admin@gmail.com)", "'Admin Signup' hidden from sidebar by RBAC; operational profile support, audit compliance, RBAC privileges & dynamic configs" },
                    { "Other User Profile Updates (/fetch-profile, /update-kyc, /update-active)", "Targeted profile lookup by email, KYC verification flag management, and instant account suspension/reactivation" },
                    { "SUPER-ADMIN Protection Guardrail in User Profiles (/user-profiles)", "When logged in as ADMIN, inspecting a SUPER-ADMIN account locks all edit controls with an explicit security alert banner" },
                    { "Unified System Audit Logs (/system-logs)", "Switch seamlessly between IAM Logs (:8082) and Profile Logs (:8083) with User ID search filtering and pagination" },
                    { "Granular Role Privileges Matrix (/role-privileges)", "Two-column console mapping Default (Read/Write/Update/Delete) & custom category permissions to target roles" },
                    { "Dynamic Config Properties (/config-properties)", "Property Groups accordion, + New Group modal (Cancel), JSON Audit Trail & 6-Hour HTTP Cache-Control + ETag settings" }
                };

                for (int i = 0; i < 7; i++)
                {
                    Rectangle mRect = new Rectangle(96, 238 + i * 90, 1728, 76);
                    using (GraphicsPath mp = RoundedRect(mRect, 14))
                    using (SolidBrush mb = new SolidBrush(Color.FromArgb(218, 17, 25, 44)))
                    using (Pen mPen = new Pen(Color.FromArgb(95, 244, 63, 94), 1.2f))
                    {
                        g.FillPath(mb, mp);
                        g.DrawPath(mPen, mp);
                    }
                    g.DrawString(modules[i, 0], fCardTitle, bRose, mRect.Left + 26, mRect.Top + 14);
                    g.DrawString(modules[i, 1], fCardBody, bWhite, mRect.Left + 26, mRect.Top + 44);
                }
            }
            else
            {
                g.DrawString("GURUKUL.AI ADMIN CONTROL CENTER  •  EXECUTIVE SUMMARY", fPill, bRose, 116, 72);
                g.DrawString("Enterprise-Grade Identity, Zero-Trust RBAC & Dynamic Governance", fHero, bWhite, 92, 116);
                g.DrawString("Architected across 3 specialized microservices (:8082 IAM, :8083 Profile, :8085 Config Props) for security and scale.", fLead, bSlate, 96, 182);

                string[,] takeaways = new string[4, 2]
                {
                    { "Strict Role Hierarchy (SUPER-ADMIN vs. ADMIN / SYS-ADMIN)", "Only SUPER-ADMIN can provision new officers via Admin Signup or modify elevated accounts; ADMIN users are blocked from editing SUPER-ADMIN profiles." },
                    { "Cross-Service Domain Synchronization & Session Containment", "Role updates synchronize atomically across IAM (:8082) and User Profile (:8083) databases, while Force Logout immediately revokes active JWT sessions." },
                    { "Zero-Downtime Metadata & High-Efficiency HTTP Caching", "Config Properties (:8085) governs all UI dropdowns dynamically with 6-hour Cache-Control TTL and MD5 ETag (304 Not Modified) validation." },
                    { "End-to-End Compliance Across Three Independent Audit Trails", "Every authentication event, role change, profile/KYC update, and config mutation is recorded across IAM, Profile, and Config audit logs." }
                };

                for (int i = 0; i < 4; i++)
                {
                    Rectangle tRect = new Rectangle(96, 255 + i * 145, 1728, 122);
                    using (GraphicsPath tp = RoundedRect(tRect, 16))
                    using (SolidBrush tb = new SolidBrush(Color.FromArgb(222, 17, 25, 44)))
                    using (Pen tPen = new Pen(Color.FromArgb(125, 244, 63, 94), 1.5f))
                    {
                        g.FillPath(tb, tp);
                        g.DrawPath(tPen, tp);
                    }
                    g.DrawString(takeaways[i, 0], fCardTitle, bRose, tRect.Left + 30, tRect.Top + 22);
                    g.DrawString(takeaways[i, 1], fLead, bWhite, tRect.Left + 30, tRect.Top + 62);
                }
            }
        }
    }

    private static void RenderAnnotatedFrame(
        Graphics g,
        Image baseImg,
        AdminStepSpec step,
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

            // Top-left Section Pill Banner so viewer always knows whether we are in Section 1 (SUPER-ADMIN) or Section 2 (ADMIN / SYS-ADMIN)
            if (!string.IsNullOrEmpty(step.SectionBadge))
            {
                Rectangle secRect = new Rectangle(18, 14, 310, 34);
                using (GraphicsPath sp = RoundedRect(secRect, 10))
                using (LinearGradientBrush sb = new LinearGradientBrush(secRect, Color.FromArgb(240, 15, 23, 42), Color.FromArgb(240, 30, 41, 59), 0f))
                using (Pen sPen = new Pen(Color.FromArgb(220, 244, 63, 94), 1.8f))
                {
                    g.FillPath(sb, sp);
                    g.DrawPath(sPen, sp);
                }
                using (Font fSec = new Font("Segoe UI", 9.5f, FontStyle.Bold))
                using (SolidBrush bRose = new SolidBrush(Color.FromArgb(251, 113, 133)))
                {
                    g.DrawString(step.SectionBadge, fSec, bRose, 30, 22);
                }
            }

            // Highlight Box around target UI area
            if (step.HighlightRect.Width > 0 && step.HighlightRect.Height > 0)
            {
                Rectangle hr = step.HighlightRect;
                using (GraphicsPath hp = RoundedRect(hr, 12))
                {
                    using (Pen outerGlow = new Pen(Color.FromArgb(100, 244, 63, 94), 9f))
                    {
                        g.DrawPath(outerGlow, hp);
                    }
                    using (Pen innerBorder = new Pen(Color.FromArgb(255, 251, 113, 133), 3f))
                    {
                        g.DrawPath(innerBorder, hp);
                    }
                }

                if (!string.IsNullOrEmpty(step.StepBadge))
                {
                    int bx = Math.Max(12, hr.Left);
                    int by = Math.Max(56, hr.Top - 30);
                    Rectangle badgeRect = new Rectangle(bx, by, 175, 26);
                    using (GraphicsPath bp = RoundedRect(badgeRect, 8))
                    using (LinearGradientBrush bb = new LinearGradientBrush(badgeRect, Color.FromArgb(244, 63, 94), Color.FromArgb(225, 29, 72), 0f))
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
            using (SolidBrush sb = new SolidBrush(Color.FromArgb(145, 0, 0, 0)))
            {
                g.FillPath(sb, sp);
            }

            using (GraphicsPath cp = RoundedRect(calloutRect, 16))
            using (SolidBrush cb = new SolidBrush(Color.FromArgb(245, 15, 23, 42)))
            using (Pen cPen = new Pen(Color.FromArgb(230, 244, 63, 94), 2.2f))
            {
                g.FillPath(cb, cp);
                g.DrawPath(cPen, cp);
            }

            using (Font fAccess = new Font("Segoe UI", 9.5f, FontStyle.Bold))
            using (Font fTitle = new Font("Segoe UI", 13.5f, FontStyle.Bold))
            using (Font fBullet = new Font("Segoe UI", 10.8f, FontStyle.Regular))
            using (SolidBrush bRose = new SolidBrush(Color.FromArgb(251, 113, 133)))
            using (SolidBrush bWhite = new SolidBrush(Color.White))
            using (SolidBrush bSlate = new SolidBrush(Color.FromArgb(226, 232, 240)))
            {
                Rectangle accessPill = new Rectangle(calloutRect.X + 18, calloutRect.Y + 14, calloutRect.Width - 36, 26);
                using (GraphicsPath ap = RoundedRect(accessPill, 8))
                using (SolidBrush ab = new SolidBrush(Color.FromArgb(45, 244, 63, 94)))
                {
                    g.FillPath(ab, ap);
                }
                g.DrawString("HOW TO ACCESS: " + step.HowToAccess, fAccess, bRose, calloutRect.X + 26, calloutRect.Y + 19);

                g.DrawString(step.CalloutTitle, fTitle, bWhite, calloutRect.X + 18, calloutRect.Y + 48);

                int curY = calloutRect.Y + 78;
                if (step.Bullets != null)
                {
                    foreach (string b in step.Bullets)
                    {
                        g.DrawString("•  " + b, fBullet, bSlate, new RectangleF(calloutRect.X + 18, curY, calloutRect.Width - 34, 48));
                        curY += (b.Length > 62 ? 40 : 28);
                    }
                }
            }

            DrawCursor(g, cursorPos, rippleProgress);
        }

        // Bottom Subtitle & Investor Pitch Narration Bar (y = 988..1080)
        Rectangle subBar = new Rectangle(0, 988, 1920, 92);
        using (SolidBrush sb = new SolidBrush(Color.FromArgb(240, 9, 13, 26)))
        {
            g.FillRectangle(sb, subBar);
        }
        using (Pen topLine = new Pen(Color.FromArgb(145, 244, 63, 94), 1.5f))
        {
            g.DrawLine(topLine, 0, 988, 1920, 988);
        }

        int curSec = globalFrameIndex / 10;
        int totSec = totalFrames / 10;
        string timeStr = string.Format("{0:00}:{1:00} / {2:00}:{3:00}", curSec / 60, curSec % 60, totSec / 60, totSec % 60);

        using (Font fChap = new Font("Segoe UI", 10f, FontStyle.Bold))
        using (Font fSub = new Font("Segoe UI", 12.8f, FontStyle.Regular))
        using (SolidBrush bRose = new SolidBrush(Color.FromArgb(251, 113, 133)))
        using (SolidBrush bWhite = new SolidBrush(Color.White))
        using (SolidBrush bEmerald = new SolidBrush(Color.FromArgb(52, 211, 153)))
        {
            g.DrawString(step.ChapterTitle.ToUpperInvariant() + "   •   " + timeStr, fChap, bRose, 36, 998);
            string modeLabel = string.IsNullOrEmpty(step.SectionBadge)
                ? "● ZERO-CRUD MODE: READ-ONLY ADMIN PORTAL WALKTHROUGH"
                : "● ZERO-CRUD MODE  •  " + step.SectionBadge;
            g.DrawString(modeLabel, fChap, bEmerald, 1320, 998);
            g.DrawString(step.SubtitleText, fSub, bWhite, new RectangleF(36, 1022, 1848, 48));
        }

        float pct = (float)globalFrameIndex / (float)totalFrames;
        int progW = (int)(1920 * pct);
        using (SolidBrush bgProg = new SolidBrush(Color.FromArgb(255, 30, 41, 59)))
        {
            g.FillRectangle(bgProg, 0, 1074, 1920, 6);
        }
        if (progW > 0)
        {
            using (LinearGradientBrush fgProg = new LinearGradientBrush(new Rectangle(0, 1074, Math.Max(10, progW), 6), Color.FromArgb(244, 63, 94), Color.FromArgb(225, 29, 72), 0f))
            {
                g.FillRectangle(fgProg, 0, 1074, progW, 6);
            }
        }
    }

    public static void BuildVideo(string screenshotsDir, string outputMp4Path)
    {
        List<AdminStepSpec> steps = new List<AdminStepSpec>
        {
            // 1. 0:00 - 0:07.5 (75 frames)
            new AdminStepSpec {
                ImageFile = "admin_02_superadmin_my_profile.png",
                DurationFrames = 75,
                SlideType = 1,
                ChapterTitle = "Opening Summary (1/2) • Admin Control Center & 3 Microservice Backends",
                SubtitleText = "Welcome to the Gurukul.AI Admin Control Center (http://127.0.0.1/admin/), powered by our IAM & RBAC (:8082), User Profile (:8083), and Config Properties (:8085) microservices."
            },
            // 2. 0:07.5 - 0:15 (75 frames)
            new AdminStepSpec {
                ImageFile = "admin_02_superadmin_my_profile.png",
                DurationFrames = 75,
                SlideType = 2,
                ChapterTitle = "Opening Summary (2/2) • Two-Section Role Demonstration (SUPER-ADMIN vs. ADMIN)",
                SubtitleText = "This 3-minute walkthrough is divided into two sections: Section 1 demonstrates supreme governance as SUPER-ADMIN, and Section 2 demonstrates operational governance as ADMIN / SYS-ADMIN."
            },
            // 3. 0:15 - 0:23 (80 frames)
            new AdminStepSpec {
                ImageFile = "admin_01_superadmin_login.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 1 • SUPER-ADMIN ROLE",
                ChapterTitle = "Section 1 • SUPER-ADMIN Authentication (super.admin@gmail.com)",
                StepBadge = "STEP 1 • SUPER-ADMIN LOGIN",
                HowToAccess = "Launch http://127.0.0.1/admin/ ➔ Enter super.admin@gmail.com",
                CalloutTitle = "Supreme Ecosystem Authority Sign-In",
                Bullets = new string[] {
                    "Authenticates against gurukul-ai-user-iam-and-rbac-mgmt-service (:8082)",
                    "Backend enforces strictly ONE SUPER-ADMIN account across the entire ecosystem",
                    "Click 'Sign In to Admin Console' to initialize the SUPER-ADMIN session"
                },
                SubtitleText = "We begin Section 1 by signing into the Admin Control Center with the supreme administrator credentials super.admin@gmail.com.",
                HighlightRect = new Rectangle(750, 245, 420, 190),
                CursorStart = new Point(420, 320),
                CursorEnd = new Point(960, 403),
                CalloutPos = new Point(1205, 220),
                CalloutSize = new Size(665, 220),
                ClickRipple = true
            },
            // 4. 0:23 - 0:31 (80 frames)
            new AdminStepSpec {
                ImageFile = "admin_02_superadmin_my_profile.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 1 • SUPER-ADMIN ROLE",
                ChapterTitle = "Section 1 • Administrative Access ➔ My Profile & Header Controls",
                StepBadge = "STEP 2 • SUPER-ADMIN VIEW",
                HowToAccess = "Left Sidebar (Administrative Access) ➔ My Profile (Default View)",
                CalloutTitle = "SUPER-ADMIN Header Badge & Cascading Profile",
                Bullets = new string[] {
                    "Top header displays 'Amit SuperMan • SUPER-ADMIN' badge & Dark/Light toggle",
                    "Notice 'Admin Signup' is visible in the left sidebar exclusively for SUPER-ADMIN",
                    "Cascading avatar resolution fetches from Profile (:8083) with IAM (:8082) fallback"
                },
                SubtitleText = "Upon login, My Profile loads with the SUPER-ADMIN badge in the header and 'Admin Signup' unlocked in the left navigation bar.",
                HighlightRect = new Rectangle(683, 198, 869, 363),
                CursorStart = new Point(960, 403),
                CursorEnd = new Point(1395, 36),
                CalloutPos = new Point(40, 600),
                CalloutSize = new Size(620, 225),
                ClickRipple = false
            },
            // 5. 0:31 - 0:42 (110 frames)
            new AdminStepSpec {
                ImageFile = "admin_03_superadmin_signup.png",
                DurationFrames = 110,
                SlideType = 0,
                SectionBadge = "SECTION 1 • SUPER-ADMIN ROLE",
                ChapterTitle = "Section 1 • Exclusive Module: Admin Signup (/admin-signup)",
                StepBadge = "STEP 3 • EXCLUSIVE MODULE",
                HowToAccess = "Left Sidebar ➔ Click 'Admin Signup' (SUPER-ADMIN Only)",
                CalloutTitle = "Atomic 3-Step Officer Provisioning",
                Bullets = new string[] {
                    "Exclusively accessible to SUPER-ADMIN to onboard ADMIN, SYS-ADMIN & BIZ-OPS",
                    "Executes atomic 3-step flow: IAM Register ➔ IAM Role Assignment ➔ Profile Init",
                    "Inspected in Zero-CRUD mode without clicking 'Provision Admin Account'"
                },
                SubtitleText = "Clicking 'Admin Signup' opens the officer provisioning console—exclusively visible to SUPER-ADMIN—to onboard new ADMIN, SYS-ADMIN, and BIZ-OPS personnel.",
                HighlightRect = new Rectangle(683, 198, 869, 319),
                CursorStart = new Point(1395, 36),
                CursorEnd = new Point(489, 183),
                CalloutPos = new Point(683, 555),
                CalloutSize = new Size(869, 220),
                ClickRipple = true
            },
            // 6. 0:42 - 0:52 (100 frames)
            new AdminStepSpec {
                ImageFile = "admin_04_superadmin_role_change.png",
                DurationFrames = 100,
                SlideType = 0,
                SectionBadge = "SECTION 1 • SUPER-ADMIN ROLE",
                ChapterTitle = "Section 1 • User Identity & Roles ➔ Role Change Console",
                StepBadge = "STEP 4 • ROLE AUTHORITY",
                HowToAccess = "Left Sidebar (User Identity & Roles) ➔ Click 'Role Change Console'",
                CalloutTitle = "Cross-Service DDD Role Promotion & Revocation",
                Bullets = new string[] {
                    "SUPER-ADMIN can assign or revoke elevated ADMIN, SYS-ADMIN & BIZ-OPS roles",
                    "Synchronizes role transitions across IAM (:8082) and User Profile (:8083) via DDD",
                    "Enforces self-role modification prevention so admins cannot demote themselves"
                },
                SubtitleText = "In the Role Change Console, SUPER-ADMIN holds unrestricted authority to promote or revoke ADMIN, SYS-ADMIN, and BIZ-OPS roles with automatic cross-service sync.",
                HighlightRect = new Rectangle(683, 198, 869, 114),
                CursorStart = new Point(489, 183),
                CursorEnd = new Point(1338, 234),
                CalloutPos = new Point(683, 360),
                CalloutSize = new Size(869, 220),
                ClickRipple = true
            },
            // 7. 0:52 - 1:00 (80 frames)
            new AdminStepSpec {
                ImageFile = "admin_05_superadmin_force_logout.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 1 • SUPER-ADMIN ROLE",
                ChapterTitle = "Section 1 • User Identity & Roles ➔ Force Logout Panel",
                StepBadge = "STEP 5 • SESSION REVOKE",
                HowToAccess = "Left Sidebar (User Identity & Roles) ➔ Click 'Force Logout Panel'",
                CalloutTitle = "Instant Session & JWT Token Revocation",
                Bullets = new string[] {
                    "Immediately terminates active sessions in user_sessions (:8082)",
                    "Purges active Bearer JWT tokens in user_auth_tokens for compromised accounts",
                    "Inspected in read-only mode without revoking active user sessions (Zero-CRUD)"
                },
                SubtitleText = "The Force Logout Panel enables immediate security containment by revoking a target user's active sessions and JWT bearer tokens across all portals.",
                HighlightRect = new Rectangle(683, 274, 869, 52),
                CursorStart = new Point(1338, 234),
                CursorEnd = new Point(489, 297),
                CalloutPos = new Point(683, 375),
                CalloutSize = new Size(869, 220),
                ClickRipple = true
            },
            // 8. 1:00 - 1:07 (70 frames)
            new AdminStepSpec {
                ImageFile = "admin_06_superadmin_user_profiles.png",
                DurationFrames = 70,
                SlideType = 0,
                SectionBadge = "SECTION 1 • SUPER-ADMIN ROLE",
                ChapterTitle = "Section 1 • Ecosystem Administration ➔ User Profiles Explorer",
                StepBadge = "STEP 6 • GLOBAL REGISTRY",
                HowToAccess = "Left Sidebar ➔ Click 'User Profiles' ➔ Click 'Inspect Detail'",
                CalloutTitle = "Unrestricted Directory & KYC / Status Controls",
                Bullets = new string[] {
                    "Searchable registry of all platform accounts across IAM & Profile services",
                    "As SUPER-ADMIN, KYC and Active status controls are unlocked on every account",
                    "Click 'Inspect Detail' at (1489, 316) to open the deep user inspection modal"
                },
                SubtitleText = "Under Ecosystem Administration, User Profiles lists every account in the ecosystem. Let's click 'Inspect Detail' to see SUPER-ADMIN's unrestricted edit capabilities.",
                HighlightRect = new Rectangle(683, 251, 869, 541),
                CursorStart = new Point(489, 297),
                CursorEnd = new Point(1489, 316),
                CalloutPos = new Point(25, 620),
                CalloutSize = new Size(630, 225),
                ClickRipple = true
            },
            // 9. 1:07 - 1:16 (90 frames)
            new AdminStepSpec {
                ImageFile = "admin_07_superadmin_inspect_modal.png",
                DurationFrames = 90,
                SlideType = 0,
                SectionBadge = "SECTION 1 • SUPER-ADMIN ROLE",
                ChapterTitle = "Section 1 • Unrestricted User Inspection Modal (Zero-CRUD Close)",
                StepBadge = "STEP 7 • FULL EDIT ACCESS",
                HowToAccess = "Inspect Detail Modal ➔ Inspect Editable Form ➔ Click 'X' Close",
                CalloutTitle = "Complete Profile, Address & Social Graph View",
                Bullets = new string[] {
                    "SUPER-ADMIN has full 'Edit Base Profile Info' & 'Save Profile Edits' access",
                    "Displays Contact/Alternate Addresses, Academic Preferences, Buddies & Blacklists",
                    "Click 'X' at (1310, 223) to close without mutating data, then click Sign Out"
                },
                SubtitleText = "The Inspect Detail modal grants SUPER-ADMIN full edit access to base profile fields alongside extended addresses, academic preferences, and social connections. We close the modal and sign out.",
                HighlightRect = new Rectangle(576, 189, 768, 702),
                CursorStart = new Point(1489, 316),
                CursorEnd = new Point(1310, 223),
                CalloutPos = new Point(18, 250),
                CalloutSize = new Size(540, 240),
                ClickRipple = true
            },
            // 10. 1:16 - 1:24 (80 frames)
            new AdminStepSpec {
                ImageFile = "admin_08_admin_login.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN / SYS-ADMIN",
                ChapterTitle = "Section 2 • ADMIN / SYS-ADMIN Sign-In (admin@gmail.com)",
                StepBadge = "STEP 8 • ADMIN SIGN-IN",
                HowToAccess = "Click 'Sign Out' ➔ Sign In as admin@gmail.com (Hell0Mag$)",
                CalloutTitle = "Transitioning to Operational ADMIN / SYS-ADMIN Role",
                Bullets = new string[] {
                    "Section 2 demonstrates day-to-day governance as admin@gmail.com",
                    "Validates hierarchical role boundaries enforced by both React UI & REST APIs",
                    "Click 'Sign In to Admin Console' at (960, 403) to enter the ADMIN workspace"
                },
                SubtitleText = "Now entering Section 2, we sign in as admin@gmail.com to demonstrate the normal ADMIN and SYS-ADMIN operational workflows and security guardrails.",
                HighlightRect = new Rectangle(750, 245, 420, 190),
                CursorStart = new Point(1310, 223),
                CursorEnd = new Point(960, 403),
                CalloutPos = new Point(1205, 220),
                CalloutSize = new Size(665, 220),
                ClickRipple = true
            },
            // 11. 1:24 - 1:33 (90 frames)
            new AdminStepSpec {
                ImageFile = "admin_09_admin_my_profile_sidebar.png",
                DurationFrames = 90,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN / SYS-ADMIN",
                ChapterTitle = "Section 2 • Role-Gated Sidebar ('Admin Signup' Automatically Hidden)",
                StepBadge = "STEP 9 • SIDEBAR RBAC",
                HowToAccess = "Logged in as admin@gmail.com ➔ Inspect 'ADMINISTRATIVE ACCESS'",
                CalloutTitle = "Automatic UI & API Privilege Enforcement",
                Bullets = new string[] {
                    "Header badge confirms 'Amit Admin • ADMIN' role identity",
                    "Under ADMINISTRATIVE ACCESS, 'Admin Signup' is completely hidden for ADMIN",
                    "Operational tools for Profile Updates, Audit Logs, Privileges & Configs remain active"
                },
                SubtitleText = "Logged in as ADMIN, notice that 'Admin Signup' is automatically hidden from the Administrative Access sidebar section, preventing unauthorized officer creation.",
                HighlightRect = new Rectangle(338, 100, 302, 70),
                CursorStart = new Point(960, 403),
                CursorEnd = new Point(489, 141),
                CalloutPos = new Point(683, 600),
                CalloutSize = new Size(869, 215),
                ClickRipple = false
            },
            // 12. 1:33 - 1:41 (80 frames)
            new AdminStepSpec {
                ImageFile = "admin_10_admin_fetch_profile.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN / SYS-ADMIN",
                ChapterTitle = "Section 2 • Other User Profile Updates ➔ Fetch User Profile",
                StepBadge = "STEP 10 • FETCH PROFILE",
                HowToAccess = "Left Sidebar ➔ Click 'Fetch User Profile' ➔ Search by Email",
                CalloutTitle = "Targeted User Profile Lookup & Support Console",
                Bullets = new string[] {
                    "Fetches extended profile record from gurukul-ai-user-profile-mgmt-service (:8083)",
                    "Displays KYC badge, Active status, and editable contact/address fields",
                    "Inspected in read-only mode without clicking 'Save Profile Details' (Zero-CRUD)"
                },
                SubtitleText = "Under 'Other User Profile Updates', 'Fetch User Profile' lets support admins look up any user by email to inspect their verification status and contact details.",
                HighlightRect = new Rectangle(683, 255, 869, 427),
                CursorStart = new Point(489, 141),
                CursorEnd = new Point(1496, 214),
                CalloutPos = new Point(20, 620),
                CalloutSize = new Size(635, 225),
                ClickRipple = true
            },
            // 13. 1:41 - 1:47 (60 frames)
            new AdminStepSpec {
                ImageFile = "admin_11_admin_update_kyc.png",
                DurationFrames = 60,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN / SYS-ADMIN",
                ChapterTitle = "Section 2 • Other User Profile Updates ➔ Update KYC Flag",
                StepBadge = "STEP 11 • KYC WORKFLOW",
                HowToAccess = "Left Sidebar (Other User Profile Updates) ➔ Click 'Update KYC Flag'",
                CalloutTitle = "Dedicated Identity Verification Toggle",
                Bullets = new string[] {
                    "Retrieves current isKYCDone state for any target user email via Profile API (:8083)",
                    "Allows compliance officers to grant or revoke KYC verification status",
                    "Every KYC state change is recorded in profile_audit_logs"
                },
                SubtitleText = "Clicking 'Update KYC Flag' provides a dedicated workflow for compliance officers to retrieve and toggle a user's KYC verification status.",
                HighlightRect = new Rectangle(344, 349, 290, 38),
                CursorStart = new Point(1496, 214),
                CursorEnd = new Point(489, 368),
                CalloutPos = new Point(683, 290),
                CalloutSize = new Size(869, 215),
                ClickRipple = true
            },
            // 14. 1:47 - 1:53 (60 frames)
            new AdminStepSpec {
                ImageFile = "admin_12_admin_update_active.png",
                DurationFrames = 60,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN / SYS-ADMIN",
                ChapterTitle = "Section 2 • Other User Profile Updates ➔ Update Active Status",
                StepBadge = "STEP 12 • ACTIVE STATUS",
                HowToAccess = "Left Sidebar (Other User Profile Updates) ➔ Click 'Update Active Status'",
                CalloutTitle = "Account Suspension & Reactivation Control",
                Bullets = new string[] {
                    "Toggles isActive flag on user profiles to suspend or restore portal access",
                    "Prevents deactivated accounts from authenticating across Gurukul.AI apps",
                    "Inspected without modifying user state (Zero-CRUD compliance)"
                },
                SubtitleText = "Similarly, 'Update Active Status' enables rapid account suspension or reactivation while logging the operator's action in the profile audit trail.",
                HighlightRect = new Rectangle(344, 391, 290, 38),
                CursorStart = new Point(489, 368),
                CursorEnd = new Point(489, 410),
                CalloutPos = new Point(683, 290),
                CalloutSize = new Size(869, 215),
                ClickRipple = true
            },
            // 15. 1:53 - 2:04 (110 frames)
            new AdminStepSpec {
                ImageFile = "admin_13_admin_superadmin_guardrail.png",
                DurationFrames = 110,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN / SYS-ADMIN",
                ChapterTitle = "Section 2 • User Profiles: SUPER-ADMIN Protection Guardrail",
                StepBadge = "STEP 13 • RBAC GUARDRAIL",
                HowToAccess = "User Profiles ➔ Click 'Inspect Detail' on super.admin@gmail.com",
                CalloutTitle = "Privilege-Escalation Guardrail on SUPER-ADMIN",
                Bullets = new string[] {
                    "When logged in as ADMIN, KYC & Active toggles on SUPER-ADMIN rows are locked",
                    "Inspect Detail displays red alert: 'Editing options are disabled for SUPER-ADMIN'",
                    "Prevents lower-tier administrators from tampering with supreme admin accounts"
                },
                SubtitleText = "When an ADMIN inspects the SUPER-ADMIN account in User Profiles, a built-in security guardrail disables all editing controls and displays an explicit protection banner.",
                HighlightRect = new Rectangle(601, 423, 719, 53),
                CursorStart = new Point(489, 410),
                CursorEnd = new Point(960, 449),
                CalloutPos = new Point(18, 280),
                CalloutSize = new Size(540, 240),
                ClickRipple = false
            },
            // 16. 2:04 - 2:10.5 (65 frames)
            new AdminStepSpec {
                ImageFile = "admin_14_admin_audit_iam_logs.png",
                DurationFrames = 65,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN / SYS-ADMIN",
                ChapterTitle = "Section 2 • System Audit Logs ➔ IAM Audit Trail (:8082)",
                StepBadge = "STEP 14 • IAM AUDIT LOGS",
                HowToAccess = "Left Sidebar ➔ Click 'System Audit Logs' ➔ 'IAM LOGS' Tab",
                CalloutTitle = "Centralized Authentication & Role Audit Trail",
                Bullets = new string[] {
                    "Streams immutable events from iam_audit_logs in IAM & RBAC Service (:8082)",
                    "Tracks user logins, token refreshes, role changes & forced logouts",
                    "Supports instant User ID search filtering and paginated inspection"
                },
                SubtitleText = "Opening 'System Audit Logs' provides a unified compliance console. The active 'IAM LOGS' tab streams authentication, token, and role-change events from port 8082.",
                HighlightRect = new Rectangle(1328, 132, 180, 38),
                CursorStart = new Point(960, 449),
                CursorEnd = new Point(1370, 151),
                CalloutPos = new Point(20, 620),
                CalloutSize = new Size(635, 225),
                ClickRipple = true
            },
            // 17. 2:10.5 - 2:17 (65 frames)
            new AdminStepSpec {
                ImageFile = "admin_15_admin_audit_profile_logs.png",
                DurationFrames = 65,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN / SYS-ADMIN",
                ChapterTitle = "Section 2 • System Audit Logs ➔ Profile Audit Trail (:8083)",
                StepBadge = "STEP 15 • PROFILE LOGS",
                HowToAccess = "System Audit Logs ➔ Click 'PROFILE LOGS' Tab Pill",
                CalloutTitle = "Extended Profile & KYC Modification History",
                Bullets = new string[] {
                    "Click 'PROFILE LOGS' at (1462, 151) to query User Profile Service (:8083)",
                    "Records profile creation, contact updates, KYC toggles & status changes",
                    "Captures exact timestamp, target user email, action type & operator details"
                },
                SubtitleText = "Switching to the 'PROFILE LOGS' tab queries the User Profile microservice on port 8083, surfacing every profile initialization, edit, and KYC verification record.",
                HighlightRect = new Rectangle(683, 251, 869, 221),
                CursorStart = new Point(1370, 151),
                CursorEnd = new Point(1462, 151),
                CalloutPos = new Point(683, 520),
                CalloutSize = new Size(869, 215),
                ClickRipple = true
            },
            // 18. 2:17 - 2:27 (100 frames)
            new AdminStepSpec {
                ImageFile = "admin_16_admin_role_privileges.png",
                DurationFrames = 100,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN / SYS-ADMIN",
                ChapterTitle = "Section 2 • Privileges Configuration ➔ Role Privileges Console",
                StepBadge = "STEP 16 • RBAC MATRIX",
                HowToAccess = "Left Sidebar (Privileges Configuration) ➔ Click 'Role Privileges'",
                CalloutTitle = "Two-Column Role & Category Permission Matrix",
                Bullets = new string[] {
                    "Left Panel: Map Default (Read, Write, Update, Delete) & custom privileges to roles",
                    "Right Panel: Create new privilege categories or append comma-separated permissions",
                    "Backed by role_privileges in IAM (:8082) • Inspected without saving (Zero-CRUD)"
                },
                SubtitleText = "Under Privileges Configuration, the two-column Role Privileges console maps fine-grained permissions to each role on the left and manages privilege categories on the right.",
                HighlightRect = new Rectangle(683, 105, 893, 475),
                CursorStart = new Point(1462, 151),
                CursorEnd = new Point(882, 234),
                CalloutPos = new Point(683, 620),
                CalloutSize = new Size(893, 220),
                ClickRipple = true
            },
            // 19. 2:27 - 2:35 (80 frames)
            new AdminStepSpec {
                ImageFile = "admin_17_admin_config_groups.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN / SYS-ADMIN",
                ChapterTitle = "Section 2 • System Configurations ➔ Config Properties Groups",
                StepBadge = "STEP 17 • CONFIG GROUPS",
                HowToAccess = "Left Sidebar ➔ Click 'Config Properties' ➔ Expand Group Accordion",
                CalloutTitle = "Centralized Dynamic UI Metadata (:8085)",
                Bullets = new string[] {
                    "Manages 10+ dynamic lookup groups across profile, rag, chat, iam & common domains",
                    "Expanding 'Country Dialing Codes' reveals ordered key/label lookup items",
                    "Click '+ New Config Group' at (1472, 285) to inspect the group creation modal"
                },
                SubtitleText = "In 'Config Properties', administrators govern all dynamic UI dropdowns across the platform. Expanding a property group reveals its lookup items table.",
                HighlightRect = new Rectangle(650, 335, 918, 426),
                CursorStart = new Point(882, 234),
                CursorEnd = new Point(1472, 285),
                CalloutPos = new Point(18, 590),
                CalloutSize = new Size(615, 225),
                ClickRipple = true
            },
            // 20. 2:35 - 2:42 (70 frames)
            new AdminStepSpec {
                ImageFile = "admin_18_admin_new_group_modal.png",
                DurationFrames = 70,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN / SYS-ADMIN",
                ChapterTitle = "Section 2 • Create Configuration Property Group Modal (Cancel)",
                StepBadge = "STEP 18 • ZERO-CRUD CANCEL",
                HowToAccess = "Click '+ New Config Group' ➔ Inspect Form ➔ Click 'Cancel'",
                CalloutTitle = "Component & Domain-Scoped Metadata Creation",
                Bullets = new string[] {
                    "Define unique Group Key, Display Name, Domain, and Target UI Components",
                    "Supports inline lookup item definition with sort order and default flags",
                    "Click 'Cancel' at (1017, 730) to exit cleanly without DB mutation (Zero-CRUD)"
                },
                SubtitleText = "The Create Configuration Property Group modal configures the group key, domain, target UI components, and lookup items. Following our Zero-CRUD rule, we click Cancel.",
                HighlightRect = new Rectangle(664, 308, 576, 464),
                CursorStart = new Point(1472, 285),
                CursorEnd = new Point(1017, 730),
                CalloutPos = new Point(25, 340),
                CalloutSize = new Size(615, 230),
                ClickRipple = true
            },
            // 21. 2:42 - 2:48 (60 frames)
            new AdminStepSpec {
                ImageFile = "admin_19_admin_config_audit_trail.png",
                DurationFrames = 60,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN / SYS-ADMIN",
                ChapterTitle = "Section 2 • Config Properties ➔ Audit Trail & JSON Diff Payload",
                StepBadge = "STEP 19 • CONFIG AUDIT",
                HowToAccess = "Config Properties ➔ Click 'Audit Trail' Tab ➔ Click 'View Payload'",
                CalloutTitle = "Full JSON Snapshot & Mutation Traceability",
                Bullets = new string[] {
                    "Filters config changes by Group Key and Operation (CREATE, UPDATE, DELETE, SEED)",
                    "Clicking 'View Payload' at (1503, 364) expands the full before/after JSON snapshot",
                    "Ensures 100% traceability for every dynamic metadata update on port 8085"
                },
                SubtitleText = "Switching to the 'Audit Trail' tab in Config Properties lets admins filter by operation type and click 'View Payload' to inspect the exact JSON diff.",
                HighlightRect = new Rectangle(680, 420, 859, 405),
                CursorStart = new Point(1017, 730),
                CursorEnd = new Point(1503, 364),
                CalloutPos = new Point(20, 580),
                CalloutSize = new Size(635, 225),
                ClickRipple = true
            },
            // 22. 2:48 - 2:54 (60 frames)
            new AdminStepSpec {
                ImageFile = "admin_20_admin_config_cache_ttl.png",
                DurationFrames = 60,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN / SYS-ADMIN",
                ChapterTitle = "Section 2 • Config Properties ➔ Cache TTL & ETag Settings",
                StepBadge = "STEP 20 • HTTP CACHE & ETAG",
                HowToAccess = "Config Properties ➔ Click 'Cache TTL Settings' Tab Pill",
                CalloutTitle = "6-Hour HTTP Cache-Control & RFC 7232 ETag",
                Bullets = new string[] {
                    "Active Global TTL: 21,600 seconds (6 hours) via HTTP Cache-Control headers",
                    "MD5 ETag validation returns lightweight HTTP 304 Not Modified responses",
                    "Eliminates redundant payload transfers across all Gurukul.AI web portals"
                },
                SubtitleText = "Finally, the 'Cache TTL Settings' tab governs the global 6-hour HTTP Cache-Control TTL and MD5 ETag validation, delivering zero-latency metadata lookups across portals.",
                HighlightRect = new Rectangle(660, 225, 900, 365),
                CursorStart = new Point(1503, 364),
                CursorEnd = new Point(1487, 166),
                CalloutPos = new Point(660, 625),
                CalloutSize = new Size(900, 215),
                ClickRipple = true
            },
            // 23. 2:54 - 3:00 (60 frames)
            new AdminStepSpec {
                ImageFile = "admin_02_superadmin_my_profile.png",
                DurationFrames = 60,
                SlideType = 3,
                ChapterTitle = "Closing Summary • Gurukul.AI Admin Control Center",
                SubtitleText = "Thank you for watching. The Gurukul.AI Admin Control Center delivers defense-in-depth RBAC, multi-service auditability, and dynamic metadata governance at enterprise scale."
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

        using (MfMp4AdminWriter writer = new MfMp4AdminWriter(outputMp4Path, 1920, 1080, 10, 850000))
        using (Bitmap canvas = new Bitmap(1920, 1080, PixelFormat.Format32bppRgb))
        using (Graphics g = Graphics.FromImage(canvas))
        {
            int globalFrame = 0;
            for (int idx = 0; idx < steps.Count; idx++)
            {
                AdminStepSpec step = steps[idx];
                Image baseImg = (!string.IsNullOrEmpty(step.ImageFile) && imgCache.ContainsKey(step.ImageFile))
                    ? imgCache[step.ImageFile]
                    : null;

                if (step.SlideType > 0)
                {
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

                    for (int f = 0; f < rippleFrames; f++)
                    {
                        float rp = (float)(f + 1) / (float)rippleFrames;
                        RenderAnnotatedFrame(g, baseImg, step, step.CursorEnd, rp, globalFrame, totalFrames);
                        writer.WriteFrame(canvas, 1);
                        globalFrame += 1;
                    }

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

$screenshotsDir = "C:\Users\amits\.gemini\antigravity\brain\777fc256-e807-41eb-ac08-befa3a89fdc3\scratch\admin_screenshots"
$artifactVideo  = "C:\Users\amits\.gemini\antigravity\brain\777fc256-e807-41eb-ac08-befa3a89fdc3\Gurukul_AI_Admin_Investor_Pitch_Video.mp4"
$adminWsVideo   = "c:\Users\amits\Workspace\Gurukul.AI\gurukul-ai-admin-web-portal-ui\Gurukul_AI_Admin_Investor_Pitch_Video.mp4"

Write-Host "Building 3-minute (180s) 1080p compressed H.264 MP4 video for Admin Portal..."
[AdminPitchVideoBuilder]::BuildVideo($screenshotsDir, $artifactVideo)

Copy-Item -Path $artifactVideo -Destination $adminWsVideo -Force
Get-Item $artifactVideo, $adminWsVideo | ForEach-Object { "$($_.FullName) -> $([math]::Round($_.Length / 1MB, 2)) MB ($($_.Length) bytes)" }
