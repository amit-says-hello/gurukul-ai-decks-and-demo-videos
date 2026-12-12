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

public class MfMp4KbWriter : IDisposable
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

    public MfMp4KbWriter(string outputPath, int width, int height, int fps, uint bitrate = 850000)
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

public class KbStepSpec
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

public static class KbPitchVideoBuilder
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
            using (Pen pRing = new Pen(Color.FromArgb(alpha, 129, 140, 248), 3f))
            {
                g.DrawEllipse(pRing, p.X - r1, p.Y - r1, r1 * 2, r1 * 2);
            }
            using (SolidBrush bCore = new SolidBrush(Color.FromArgb(alpha / 2, 165, 180, 252)))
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
            using (SolidBrush fillBrush = new SolidBrush(Color.FromArgb(255, 99, 102, 241)))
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

        using (Pen glowPen = new Pen(Color.FromArgb(120, 99, 102, 241), 7f))
        {
            glowPen.StartCap = LineCap.Round;
            glowPen.EndCap = LineCap.Round;
            g.DrawLine(glowPen, startPt, targetPt);
        }

        using (Pen mainPen = new Pen(Color.FromArgb(255, 165, 180, 252), 3f))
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

        using (LinearGradientBrush topGrad = new LinearGradientBrush(new Rectangle(0, 0, 1920, 8), Color.FromArgb(99, 102, 241), Color.FromArgb(139, 92, 246), 0f))
        {
            g.FillRectangle(topGrad, 0, 0, 1920, 8);
        }

        using (Font fPill = new Font("Segoe UI", 11f, FontStyle.Bold))
        using (Font fHero = new Font("Segoe UI", 30.5f, FontStyle.Bold))
        using (Font fLead = new Font("Segoe UI", 14.5f, FontStyle.Regular))
        using (Font fCardTitle = new Font("Segoe UI", 16f, FontStyle.Bold))
        using (Font fCardBody = new Font("Segoe UI", 12.2f, FontStyle.Regular))
        using (SolidBrush bWhite = new SolidBrush(Color.White))
        using (SolidBrush bIndigo = new SolidBrush(Color.FromArgb(165, 180, 252)))
        using (SolidBrush bSlate = new SolidBrush(Color.FromArgb(203, 213, 225)))
        {
            Rectangle pillRect = new Rectangle(96, 64, 560, 36);
            using (GraphicsPath pp = RoundedRect(pillRect, 18))
            using (SolidBrush pb = new SolidBrush(Color.FromArgb(45, 99, 102, 241)))
            using (Pen pPen = new Pen(Color.FromArgb(145, 129, 140, 248), 1.5f))
            {
                g.FillPath(pb, pp);
                g.DrawPath(pPen, pp);
            }

            if (slideType == 1)
            {
                g.DrawString("GURUKUL.AI  •  INSTITUTIONAL FACULTY KB RAG INVESTOR BRIEFING", fPill, bIndigo, 116, 72);
                g.DrawString("Institutional Faculty Question Bank & Syllabus KB RAG Portal", fHero, bWhite, 92, 116);
                g.DrawString("AI-Assisted Question & Syllabus Ingestion, Zero-Leakage Answers, Hybrid Qdrant RAG Search & Admin Telemetry (http://127.0.0.1/kb/)", fLead, bSlate, 96, 182);

                string[,] cards = new string[4, 3]
                {
                    {
                        "1. Dual-Mode LangGraph AI Ingestion",
                        "Local Ollama (qwen2.5:3b) + Cloud Gemini (gemini-3.6-flash)",
                        "• Ingest PDF/DOCX/TXT Question Banks & Hierarchical Syllabi with SSE streaming\n• Syllabus-grounded AI Question Generator queries Qdrant Top-200 chunks (T=0.2)\n• Two-tier deduplication (in-batch + Qdrant vector similarity) blocks duplicates\n• Interactive editors with Base64 diagrams, formulas & QR code scanner"
                    },
                    {
                        "2. Zero-Leakage Answers & Mini CMS",
                        "Isolated Answer Store + Full Editorial Lifecycle",
                        "• Isolated cms_question_bank_answers store prevents student workbench leaks\n• AI Answer & Step-by-Step Solution generator with Local/Cloud fallback\n• Mini CMS state machine: DRAFT ➔ PREVIEW ➔ ASSIGN/REVIEW ➔ PUBLISH/REJECT\n• Role-gated publishing across FACULTY, FACULTY-LEAD & ADMIN roles"
                    },
                    {
                        "3. Advanced Hybrid RAG & Reranking",
                        "Qdrant Dense + Sparse BM25 + RRF + Cross-Encoder",
                        "• STEM Query Rewriter normalizes formulas (H2SO4, V=IR, Ohm's law) at 0ms\n• Single-call Qdrant Hybrid Prefetch (bge-small-en-v1.5 + BM25 IDF) + RRF\n• Local Cross-Encoder Reranker (ms-marco-MiniLM-L-6-v2) + Metadata-Only fast path\n• Live token quota enforcement & async LLM metering via BizOps (:8086)"
                    },
                    {
                        "4. B2B Faculty Monetization & Admin Telemetry",
                        "Two-Section Live Demonstration (Zero-CRUD)",
                        "• Section 1 (Faculty — amitsriv99@gmail.com): Upload QB/Syllabus, Answers,\n  Hybrid Search, Mini CMS & Faculty Plans & Tiers (Pro ₹6,999 / Pro Max ₹12,999)\n• Section 2 (Admin — admin@gmail.com): Hybrid Re-index/Drop DB Maintenance\n  & Gurukul Admin Dashboard (CMS Audit, Search Metrics & LLM Prompt Inspector)"
                    }
                };

                for (int i = 0; i < 4; i++)
                {
                    int col = i % 2;
                    int row = i / 2;
                    Rectangle cRect = new Rectangle(96 + col * 880, 246 + row * 310, 840, 280);
                    using (GraphicsPath cp = RoundedRect(cRect, 18))
                    using (SolidBrush cb = new SolidBrush(Color.FromArgb(218, 17, 25, 44)))
                    using (Pen cPen = new Pen(Color.FromArgb(115, 129, 140, 248), 1.5f))
                    {
                        g.FillPath(cb, cp);
                        g.DrawPath(cPen, cp);
                    }
                    g.DrawString(cards[i, 0], fCardTitle, bWhite, cRect.Left + 28, cRect.Top + 24);
                    g.DrawString(cards[i, 1], fPill, bIndigo, cRect.Left + 28, cRect.Top + 58);
                    g.DrawString(cards[i, 2], fCardBody, bSlate, new RectangleF(cRect.Left + 28, cRect.Top + 92, cRect.Width - 56, 175));
                }
            }
            else if (slideType == 2)
            {
                g.DrawString("TWO-SECTION WALKTHROUGH AGENDA  •  FACULTY WORKSPACE & ADMIN TELEMETRY", fPill, bIndigo, 116, 72);
                g.DrawString("Section 1: Faculty Member   vs.   Section 2: Admin Governance", fHero, bWhite, 92, 116);
                g.DrawString("Full-view (1920x1080) live portal walkthrough — strictly non-destructive (Zero-CRUD)", fLead, bSlate, 96, 182);

                string[,] modules = new string[7, 2]
                {
                    { "SECTION 1 (0:15 – 1:35)  •  Faculty Member Journey (amitsriv99@gmail.com)", "Upload Question Bank & Syllabus, Isolated Answers & Solutions, Hybrid RAG Search, Mini CMS & Faculty Plans & Tiers" },
                    { "AI Ingestion & Zero-Leakage Answers (Upload QB, Upload Syllabus, Answers)", "Dynamic Config Props dropdowns (:8085), Local/Cloud AI modes, and isolated cms_question_bank_answers coverage cards" },
                    { "Advanced Hybrid RAG Search (Question Banks & Syllabus Guides)", "Live read-only queries ('Ohm's law' & 'electricity') returning ranked Qdrant Hybrid + Cross-Encoder matches" },
                    { "Mini CMS & Faculty Plans & Tiers (BizOps Integration :8086)", "Workflow lifecycle filters (All / Drafts / In Preview / Published) + Faculty Pro (₹6,999) & Pro Max (₹12,999) modal" },
                    { "SECTION 2 (1:35 – 2:54)  •  Admin User Journey (admin@gmail.com)", "Admin-only header switcher, Hybrid Re-index & Selective Drop Database Modal (cancelled), and Gurukul Admin Dashboard" },
                    { "Gurukul Admin Dashboard — Overview, CMS Audit & Search Metrics", "Global Date Window ('All Time'), 111 CMS Audit Events, 34 Semantic Searches, 75.3% Recall Proxy & Latency telemetry" },
                    { "Gurukul Admin Dashboard — LLM Queries & Prompt/Response Inspector", "Token consumption, latency, temperature (T=0.2/0.4) across Gemini & Ollama with full Prompt & JSON Response modal" }
                };

                for (int i = 0; i < 7; i++)
                {
                    Rectangle mRect = new Rectangle(96, 238 + i * 90, 1728, 76);
                    using (GraphicsPath mp = RoundedRect(mRect, 14))
                    using (SolidBrush mb = new SolidBrush(Color.FromArgb(218, 17, 25, 44)))
                    using (Pen mPen = new Pen(Color.FromArgb(95, 129, 140, 248), 1.2f))
                    {
                        g.FillPath(mb, mp);
                        g.DrawPath(mPen, mp);
                    }
                    g.DrawString(modules[i, 0], fCardTitle, bIndigo, mRect.Left + 26, mRect.Top + 14);
                    g.DrawString(modules[i, 1], fCardBody, bWhite, mRect.Left + 26, mRect.Top + 44);
                }
            }
            else
            {
                g.DrawString("GURUKUL.AI INSTITUTIONAL FACULTY KB RAG PORTAL  •  SUMMARY", fPill, bIndigo, 116, 72);
                g.DrawString("Built for Institutional Authoring, High-Precision STEM RAG & B2B Scale", fHero, bWhite, 92, 116);
                g.DrawString("Unifying AI curriculum ingestion, zero-leakage assessment publishing, hybrid Qdrant search, and full LLM observability.", fLead, bSlate, 96, 182);

                string[,] takeaways = new string[4, 2]
                {
                    { "10x Faster Institutional Question Bank & Syllabus Authoring", "LangGraph dual-mode AI (Local Ollama + Cloud Gemini) extracts & generates syllabus-grounded questions with two-tier deduplication." },
                    { "Zero-Leakage Answer Governance & Editorial CMS", "Answer keys & step-by-step solutions are stored in an isolated collection and governed through Draft ➔ Preview ➔ Review ➔ Publish." },
                    { "Production-Grade Hybrid STEM RAG & B2B Monetization", "Qdrant Dense + Sparse BM25 + RRF + Cross-Encoder reranking paired with live Faculty Pro / Pro Max token quota metering." },
                    { "Full-Stack Admin Observability & Vector Maintenance", "Admins get targeted Hybrid Re-index/Drop tools plus end-to-end CMS Audit, Search Quality, and LLM Prompt/Response inspection." }
                };

                for (int i = 0; i < 4; i++)
                {
                    Rectangle tRect = new Rectangle(96, 255 + i * 145, 1728, 122);
                    using (GraphicsPath tp = RoundedRect(tRect, 16))
                    using (SolidBrush tb = new SolidBrush(Color.FromArgb(222, 17, 25, 44)))
                    using (Pen tPen = new Pen(Color.FromArgb(125, 129, 140, 248), 1.5f))
                    {
                        g.FillPath(tb, tp);
                        g.DrawPath(tPen, tp);
                    }
                    g.DrawString(takeaways[i, 0], fCardTitle, bIndigo, tRect.Left + 30, tRect.Top + 22);
                    g.DrawString(takeaways[i, 1], fLead, bWhite, tRect.Left + 30, tRect.Top + 62);
                }
            }
        }
    }

    private static void RenderAnnotatedFrame(
        Graphics g,
        Image baseImg,
        KbStepSpec step,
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

            if (!string.IsNullOrEmpty(step.SectionBadge))
            {
                Rectangle secRect = new Rectangle(18, 14, 325, 34);
                using (GraphicsPath sp = RoundedRect(secRect, 10))
                using (LinearGradientBrush sb = new LinearGradientBrush(secRect, Color.FromArgb(240, 15, 23, 42), Color.FromArgb(240, 30, 41, 59), 0f))
                using (Pen sPen = new Pen(Color.FromArgb(220, 129, 140, 248), 1.8f))
                {
                    g.FillPath(sb, sp);
                    g.DrawPath(sPen, sp);
                }
                using (Font fSec = new Font("Segoe UI", 9.5f, FontStyle.Bold))
                using (SolidBrush bIndigo = new SolidBrush(Color.FromArgb(165, 180, 252)))
                {
                    g.DrawString(step.SectionBadge, fSec, bIndigo, 30, 22);
                }
            }

            if (step.HighlightRect.Width > 0 && step.HighlightRect.Height > 0)
            {
                Rectangle hr = step.HighlightRect;
                using (GraphicsPath hp = RoundedRect(hr, 12))
                {
                    using (Pen outerGlow = new Pen(Color.FromArgb(100, 99, 102, 241), 9f))
                    {
                        g.DrawPath(outerGlow, hp);
                    }
                    using (Pen innerBorder = new Pen(Color.FromArgb(255, 165, 180, 252), 3f))
                    {
                        g.DrawPath(innerBorder, hp);
                    }
                }

                if (!string.IsNullOrEmpty(step.StepBadge))
                {
                    int bx = Math.Max(12, hr.Left);
                    int by = Math.Max(56, hr.Top - 30);
                    Rectangle badgeRect = new Rectangle(bx, by, 190, 26);
                    using (GraphicsPath bp = RoundedRect(badgeRect, 8))
                    using (LinearGradientBrush bb = new LinearGradientBrush(badgeRect, Color.FromArgb(99, 102, 241), Color.FromArgb(124, 58, 237), 0f))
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
            using (Pen cPen = new Pen(Color.FromArgb(230, 129, 140, 248), 2.2f))
            {
                g.FillPath(cb, cp);
                g.DrawPath(cPen, cp);
            }

            using (Font fAccess = new Font("Segoe UI", 9.5f, FontStyle.Bold))
            using (Font fTitle = new Font("Segoe UI", 13.5f, FontStyle.Bold))
            using (Font fBullet = new Font("Segoe UI", 10.6f, FontStyle.Regular))
            using (SolidBrush bIndigo = new SolidBrush(Color.FromArgb(165, 180, 252)))
            using (SolidBrush bWhite = new SolidBrush(Color.White))
            using (SolidBrush bSlate = new SolidBrush(Color.FromArgb(226, 232, 240)))
            {
                Rectangle accessPill = new Rectangle(calloutRect.X + 18, calloutRect.Y + 14, calloutRect.Width - 36, 26);
                using (GraphicsPath ap = RoundedRect(accessPill, 8))
                using (SolidBrush ab = new SolidBrush(Color.FromArgb(45, 99, 102, 241)))
                {
                    g.FillPath(ab, ap);
                }
                g.DrawString("HOW TO ACCESS: " + step.HowToAccess, fAccess, bIndigo, calloutRect.X + 26, calloutRect.Y + 19);

                g.DrawString(step.CalloutTitle, fTitle, bWhite, calloutRect.X + 18, calloutRect.Y + 48);

                int curY = calloutRect.Y + 78;
                if (step.Bullets != null)
                {
                    foreach (string b in step.Bullets)
                    {
                        g.DrawString("•  " + b, fBullet, bSlate, new RectangleF(calloutRect.X + 18, curY, calloutRect.Width - 34, 48));
                        curY += (b.Length > 60 ? 38 : 27);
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
        using (Pen topLine = new Pen(Color.FromArgb(145, 129, 140, 248), 1.5f))
        {
            g.DrawLine(topLine, 0, 988, 1920, 988);
        }

        int curSec = globalFrameIndex / 10;
        int totSec = totalFrames / 10;
        string timeStr = string.Format("{0:00}:{1:00} / {2:00}:{3:00}", curSec / 60, curSec % 60, totSec / 60, totSec % 60);

        using (Font fChap = new Font("Segoe UI", 10f, FontStyle.Bold))
        using (Font fSub = new Font("Segoe UI", 12.6f, FontStyle.Regular))
        using (SolidBrush bIndigo = new SolidBrush(Color.FromArgb(165, 180, 252)))
        using (SolidBrush bWhite = new SolidBrush(Color.White))
        using (SolidBrush bEmerald = new SolidBrush(Color.FromArgb(52, 211, 153)))
        {
            g.DrawString(step.ChapterTitle.ToUpperInvariant() + "   •   " + timeStr, fChap, bIndigo, 36, 998);
            string modeLabel = string.IsNullOrEmpty(step.SectionBadge)
                ? "● ZERO-CRUD MODE: READ-ONLY KB RAG PORTAL WALKTHROUGH"
                : "● ZERO-CRUD MODE  •  " + step.SectionBadge;
            g.DrawString(modeLabel, fChap, bEmerald, 1300, 998);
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
            using (LinearGradientBrush fgProg = new LinearGradientBrush(new Rectangle(0, 1074, Math.Max(10, progW), 6), Color.FromArgb(99, 102, 241), Color.FromArgb(139, 92, 246), 0f))
            {
                g.FillRectangle(fgProg, 0, 1074, progW, 6);
            }
        }
    }

    public static void BuildVideo(string screenshotsDir, string outputMp4Path)
    {
        List<KbStepSpec> steps = new List<KbStepSpec>
        {
            // 1. 0:00 - 0:08 (80 frames)
            new KbStepSpec {
                ImageFile = "kb_02_faculty_upload_qb.png",
                DurationFrames = 80,
                SlideType = 1,
                ChapterTitle = "Opening Summary (1/2) • Institutional Faculty Question Bank KB RAG Portal",
                SubtitleText = "Welcome to the Gurukul.AI Institutional Faculty Question Bank KB RAG Portal (http://127.0.0.1/kb/) — our AI-powered curriculum authoring, Hybrid Qdrant RAG search, and governance hub."
            },
            // 2. 0:08 - 0:15 (70 frames)
            new KbStepSpec {
                ImageFile = "kb_15_admin_dashboard_overview.png",
                DurationFrames = 70,
                SlideType = 2,
                ChapterTitle = "Opening Summary (2/2) • Two-Section Walkthrough (Faculty & Admin)",
                SubtitleText = "In the next 3 minutes, Section 1 tours the Faculty Member workspace including Faculty Plans & Tiers, and Section 2 showcases Admin DB Maintenance & the Gurukul Admin Dashboard."
            },
            // 3. 0:15 - 0:22 (70 frames)
            new KbStepSpec {
                ImageFile = "kb_01_faculty_login.png",
                DurationFrames = 70,
                SlideType = 0,
                SectionBadge = "SECTION 1 • FACULTY MEMBER",
                ChapterTitle = "Section 1 • Faculty Sign-In (amitsriv99@gmail.com)",
                StepBadge = "STEP 1 • FACULTY LOGIN",
                HowToAccess = "Launch http://127.0.0.1/kb/ ➔ Click 'Sign In'",
                CalloutTitle = "Role-Gated Institutional Faculty Access",
                Bullets = new string[] {
                    "Authenticates faculty credentials (amitsriv99@gmail.com) via IAM (:8082)",
                    "Unlocks AI ingestion, isolated Answers & Solutions, Hybrid Search & Mini CMS",
                    "Click 'Sign In' to enter the Faculty Knowledge Base Workspace"
                },
                SubtitleText = "We begin Section 1 by signing in as Faculty member amitsriv99@gmail.com to explore the complete institutional authoring and RAG search workflow.",
                HighlightRect = new Rectangle(720, 260, 480, 440),
                CursorStart = new Point(420, 320),
                CursorEnd = new Point(960, 620),
                CalloutPos = new Point(1235, 290),
                CalloutSize = new Size(640, 215),
                ClickRipple = true
            },
            // 4. 0:22 - 0:31 (90 frames)
            new KbStepSpec {
                ImageFile = "kb_02_faculty_upload_qb.png",
                DurationFrames = 90,
                SlideType = 0,
                SectionBadge = "SECTION 1 • FACULTY MEMBER",
                ChapterTitle = "Section 1 • Upload Question Bank & Dynamic Metadata Dropdowns",
                StepBadge = "STEP 2 • QB INGESTION",
                HowToAccess = "Workspace ➔ Upload Tab ➔ Question Bank Sub-Tab",
                CalloutTitle = "6-Tier Metadata & Dual-Mode AI Extraction",
                Bullets = new string[] {
                    "Dynamic dropdowns (Board, Year, Round, Set, Class, Subject) via Config Props (:8085)",
                    "Choose Standard Local AI (Ollama qwen2.5:3b) or Advanced Cloud AI (Gemini)",
                    "Duplicate metadata guardrails & SSE progress tracking prevent silent overwrites"
                },
                SubtitleText = "On the Upload Question Bank panel, faculty select dynamic Exam Board, Year, Round, Set, Class, and Subject metadata alongside Local or Cloud AI extraction modes.",
                HighlightRect = new Rectangle(340, 245, 1240, 560),
                CursorStart = new Point(960, 620),
                CursorEnd = new Point(520, 465),
                CalloutPos = new Point(1220, 740),
                CalloutSize = new Size(660, 215),
                ClickRipple = true
            },
            // 5. 0:31 - 0:39 (80 frames)
            new KbStepSpec {
                ImageFile = "kb_03_faculty_upload_syllabus.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 1 • FACULTY MEMBER",
                ChapterTitle = "Section 1 • Upload Syllabus Curriculum Guide",
                StepBadge = "STEP 3 • SYLLABUS GUIDE",
                HowToAccess = "Upload Tab ➔ Click 'Syllabus Guide' Sub-Tab",
                CalloutTitle = "Hierarchical Curriculum Vectorization",
                Bullets = new string[] {
                    "Optional Unit (+ Marks) ➔ Chapter ➔ Topic ➔ Sub-Topic hierarchy filters",
                    "Leave optional nodes blank to ingest an entire board syllabus PDF in one shot",
                    "Vectorized syllabus chunks ground AI question generation at low temperature (0.2)"
                },
                SubtitleText = "Switching to the Syllabus Guide sub-tab enables hierarchical curriculum ingestion—powering syllabus-aligned AI question generation and student rubric evaluation.",
                HighlightRect = new Rectangle(340, 245, 1240, 540),
                CursorStart = new Point(520, 465),
                CursorEnd = new Point(740, 275),
                CalloutPos = new Point(1220, 740),
                CalloutSize = new Size(660, 215),
                ClickRipple = true
            },
            // 6. 0:39 - 0:47 (80 frames)
            new KbStepSpec {
                ImageFile = "kb_04_faculty_answers_solutions.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 1 • FACULTY MEMBER",
                ChapterTitle = "Section 1 • Upload Answers & Solutions (Zero-Leakage Store)",
                StepBadge = "STEP 4 • ZERO-LEAKAGE",
                HowToAccess = "Workspace Tabs ➔ Click 'Upload Answers & Solutions'",
                CalloutTitle = "Isolated Answer Keys & Step-by-Step Solutions",
                Bullets = new string[] {
                    "Stored in isolated cms_question_bank_answers — zero leakage to student workbenches",
                    "Search PUBLISHED Question Banks with live coverage bars (e.g., 5/5 Questions 100%)",
                    "Supports AI-generated step-by-step solutions & Base64 diagrams (Zero-CRUD view)"
                },
                SubtitleText = "The Upload Answers & Solutions panel isolates answer keys from student endpoints, showing published Question Bank cards with live answer coverage progress bars.",
                HighlightRect = new Rectangle(340, 235, 1240, 620),
                CursorStart = new Point(740, 275),
                CursorEnd = new Point(920, 195),
                CalloutPos = new Point(25, 720),
                CalloutSize = new Size(650, 220),
                ClickRipple = true
            },
            // 7. 0:47 - 0:56 (90 frames)
            new KbStepSpec {
                ImageFile = "kb_05_faculty_search_qb.png",
                DurationFrames = 90,
                SlideType = 0,
                SectionBadge = "SECTION 1 • FACULTY MEMBER",
                ChapterTitle = "Section 1 • Advanced Hybrid RAG Search (Question Banks)",
                StepBadge = "STEP 5 • HYBRID RAG",
                HowToAccess = "Workspace Tabs ➔ Semantic Search ➔ Question Banks",
                CalloutTitle = "Dense + Sparse BM25 + RRF + Cross-Encoder",
                Bullets = new string[] {
                    "Read-only query 'Ohm's law' retrieves ranked matches with CorrelationId tracking",
                    "Combines STEM Query Rewriter, Qdrant Hybrid Prefetch (RRF) & Cross-Encoder reranking",
                    "Displays full metadata badges (Board, Year, Set, Class, Subject, Marks, PUBLISHED)"
                },
                SubtitleText = "In Semantic Search for Question Banks, querying 'Ohm's law' runs our multi-stage Qdrant Hybrid RAG and Cross-Encoder pipeline, returning ranked STEM matches.",
                HighlightRect = new Rectangle(340, 340, 1240, 560),
                CursorStart = new Point(920, 195),
                CursorEnd = new Point(620, 195),
                CalloutPos = new Point(1220, 735),
                CalloutSize = new Size(660, 220),
                ClickRipple = true
            },
            // 8. 0:56 - 1:04 (80 frames)
            new KbStepSpec {
                ImageFile = "kb_06_faculty_search_syllabus.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 1 • FACULTY MEMBER",
                ChapterTitle = "Section 1 • Advanced Hybrid RAG Search (Syllabus Guides)",
                StepBadge = "STEP 6 • SYLLABUS RAG",
                HowToAccess = "Semantic Search ➔ Click 'Syllabus Guides' Sub-Tab",
                CalloutTitle = "Curriculum Chunk Retrieval & Relevance Scores",
                Bullets = new string[] {
                    "Read-only query 'electricity' returns scored CBSE Class 10 Science syllabus chunks",
                    "Shows normalized Cross-Encoder scores (0.5251, 0.4915), Unit Marks & Keywords",
                    "Also supports zero-embedding fast Metadata-Only search via Qdrant scroll()"
                },
                SubtitleText = "Switching to Syllabus Guides search retrieves ranked curriculum chunks for 'electricity', complete with Unit Marks, Chapter, Topic, Summary & Depth, and Keywords.",
                HighlightRect = new Rectangle(340, 340, 1240, 560),
                CursorStart = new Point(620, 195),
                CursorEnd = new Point(760, 270),
                CalloutPos = new Point(1220, 735),
                CalloutSize = new Size(660, 220),
                ClickRipple = true
            },
            // 9. 1:04 - 1:11 (70 frames)
            new KbStepSpec {
                ImageFile = "kb_07_faculty_cms_all.png",
                DurationFrames = 70,
                SlideType = 0,
                SectionBadge = "SECTION 1 • FACULTY MEMBER",
                ChapterTitle = "Section 1 • Ingestion Workflow Management (Mini CMS)",
                StepBadge = "STEP 7 • MINI CMS",
                HowToAccess = "Workspace Tabs ➔ Click 'Ingestion Workflow Management'",
                CalloutTitle = "Full Editorial Governance State Machine",
                Bullets = new string[] {
                    "Governs Question Banks, Syllabus Guides & Answers through Draft ➔ Preview ➔ Publish",
                    "Filter pills: All Workflows, Drafts, In Preview, Published + Ingestion Type selector",
                    "Role-gated review & approval workflow prevents unverified content reaching students"
                },
                SubtitleText = "The Ingestion Workflow Management Mini CMS tracks every Question Bank, Syllabus Guide, and Answer Key through Draft, Preview, Review, and Published states.",
                HighlightRect = new Rectangle(340, 235, 1240, 560),
                CursorStart = new Point(760, 270),
                CursorEnd = new Point(1220, 195),
                CalloutPos = new Point(1220, 735),
                CalloutSize = new Size(660, 215),
                ClickRipple = true
            },
            // 10. 1:11 - 1:18 (70 frames)
            new KbStepSpec {
                ImageFile = "kb_08_faculty_cms_published.png",
                DurationFrames = 70,
                SlideType = 0,
                SectionBadge = "SECTION 1 • FACULTY MEMBER",
                ChapterTitle = "Section 1 • Mini CMS: Filtering Published Workflows",
                StepBadge = "STEP 8 • PUBLISHED TAB",
                HowToAccess = "Mini CMS ➔ Click 'Published' Filter Pill",
                CalloutTitle = "Audited Production Knowledge Base Assets",
                Bullets = new string[] {
                    "Isolates live PUBLISHED workflows (CBSE Class 10 Science, Maths Standard & Basic)",
                    "Provides read-only 'View Published' inspection while protecting live Qdrant vectors",
                    "Next, let's click 'Faculty Plans & Tiers' in the top header"
                },
                SubtitleText = "Filtering to Published displays live production syllabus guides and question banks synced to Qdrant. Next, let's tour the 'Faculty Plans & Tiers' panel in the header.",
                HighlightRect = new Rectangle(340, 315, 1240, 420),
                CursorStart = new Point(1220, 195),
                CursorEnd = new Point(1170, 32),
                CalloutPos = new Point(1220, 735),
                CalloutSize = new Size(660, 215),
                ClickRipple = true
            },
            // 11. 1:18 - 1:27 (90 frames)
            new KbStepSpec {
                ImageFile = "kb_09_faculty_plans_top.png",
                DurationFrames = 90,
                SlideType = 0,
                SectionBadge = "SECTION 1 • FACULTY MEMBER",
                ChapterTitle = "Section 1 • Faculty Plans & Tiers (B2B BizOps Integration)",
                StepBadge = "STEP 9 • FACULTY PLANS",
                HowToAccess = "Top Header ➔ Click Purple 'Faculty Plans & Tiers' Button",
                CalloutTitle = "Live Subscription Status & Tier Comparison",
                Bullets = new string[] {
                    "Fetched live from gurukul-ai-bizops-service (:8086) with active quota telemetry",
                    "Shows Active 'Faculty Pro Max Plan' (500,000 daily tokens, valid through 11/24/2026)",
                    "Side-by-side comparison: Standard (₹0), Faculty Pro (₹6,999) & Pro Max (₹12,999)"
                },
                SubtitleText = "Opening 'Faculty Plans & Tiers' displays the faculty member's active Faculty Pro Max subscription, daily token ceiling, and side-by-side institutional pricing tiers.",
                HighlightRect = new Rectangle(395, 110, 1130, 820),
                CursorStart = new Point(1170, 32),
                CursorEnd = new Point(960, 440),
                CalloutPos = new Point(18, 250),
                CalloutSize = new Size(365, 290),
                ClickRipple = false
            },
            // 12. 1:27 - 1:35 (80 frames)
            new KbStepSpec {
                ImageFile = "kb_10_faculty_plans_bottom.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 1 • FACULTY MEMBER",
                ChapterTitle = "Section 1 • Faculty Plans & Tiers: Quotas & Zero-CRUD Close",
                StepBadge = "STEP 10 • QUOTA & CTAs",
                HowToAccess = "Faculty Plans Modal ➔ Scroll Feature Matrix ➔ Close Modal",
                CalloutTitle = "Self-Service Upgrade & Renewal Workflows",
                Bullets = new string[] {
                    "Compares Daily/Weekly token caps & Local vs. Cloud AI inference entitlements",
                    "One-click Trial, Upgrade & Renew CTAs route directly to the BizOps Approval Queue",
                    "Closed cleanly without submitting a request (Zero-CRUD) before signing out"
                },
                SubtitleText = "Scrolling the Faculty Plans modal reveals full feature checklists and self-service upgrade or renewal CTAs linked to BizOps. We close the modal without submitting and sign out.",
                HighlightRect = new Rectangle(395, 110, 1130, 820),
                CursorStart = new Point(960, 440),
                CursorEnd = new Point(1490, 138),
                CalloutPos = new Point(18, 560),
                CalloutSize = new Size(365, 290),
                ClickRipple = true
            },
            // 13. 1:35 - 1:42 (70 frames)
            new KbStepSpec {
                ImageFile = "kb_11_admin_login.png",
                DurationFrames = 70,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN GOVERNANCE",
                ChapterTitle = "Section 2 • Admin Sign-In (admin@gmail.com)",
                StepBadge = "STEP 11 • ADMIN LOGIN",
                HowToAccess = "Sign Out ➔ Click 'Sign In' ➔ Enter admin@gmail.com",
                CalloutTitle = "Transitioning to Admin Governance & Telemetry",
                Bullets = new string[] {
                    "Section 2 signs in as admin@gmail.com to demonstrate Admin-only capabilities",
                    "Unlocks Qdrant Hybrid Re-index, Selective Drop DB & Gurukul Admin Dashboard",
                    "Click 'Sign In' to enter the elevated Admin Workspace"
                },
                SubtitleText = "Entering Section 2, we sign in as Admin user admin@gmail.com to showcase database maintenance controls and the dedicated Gurukul Admin Dashboard.",
                HighlightRect = new Rectangle(720, 260, 480, 440),
                CursorStart = new Point(1490, 138),
                CursorEnd = new Point(960, 620),
                CalloutPos = new Point(1235, 290),
                CalloutSize = new Size(640, 215),
                ClickRipple = true
            },
            // 14. 1:42 - 1:49 (70 frames)
            new KbStepSpec {
                ImageFile = "kb_12_admin_workspace_header.png",
                DurationFrames = 70,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN GOVERNANCE",
                ChapterTitle = "Section 2 • Admin-Only Header Switcher & Workspace",
                StepBadge = "STEP 12 • ADMIN SWITCHER",
                HowToAccess = "Top Header ➔ 'Workspace Dashboard' & 'Admin Dashboard' Buttons",
                CalloutTitle = "Role-Gated Dual Dashboard Navigation",
                Bullets = new string[] {
                    "Header automatically reveals 'Workspace Dashboard' & red 'Admin Dashboard' buttons",
                    "Strictly restricted to SUPER-ADMIN, ADMIN, SYS-ADMIN & BIZ-OPS (403 for others)",
                    "Provides 1-click toggling between authoring workspace & analytics telemetry"
                },
                SubtitleText = "Logged in as Admin, the sticky header unlocks dedicated Workspace Dashboard and Admin Dashboard navigation buttons—hidden from standard faculty accounts.",
                HighlightRect = new Rectangle(790, 8, 420, 50),
                CursorStart = new Point(960, 620),
                CursorEnd = new Point(1080, 32),
                CalloutPos = new Point(1220, 110),
                CalloutSize = new Size(660, 215),
                ClickRipple = false
            },
            // 15. 1:49 - 1:57 (80 frames)
            new KbStepSpec {
                ImageFile = "kb_13_admin_db_maintenance.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN GOVERNANCE",
                ChapterTitle = "Section 2 • Admin Database Maintenance (Re-index & Drop)",
                StepBadge = "STEP 13 • VECTOR MAINT",
                HowToAccess = "Admin Workspace ➔ Database Maintenance Action Bar",
                CalloutTitle = "Targeted Qdrant Hybrid Re-Index & Purge Controls",
                Bullets = new string[] {
                    "Re-index Question Bank or Syllabus rebuilds Qdrant Hybrid vectors from PUBLISHED DB",
                    "Drop Question Bank & Drop Syllabus enable surgical version replacement",
                    "Let's click 'Drop Question Bank Database' to inspect the filter modal (Zero-CRUD)"
                },
                SubtitleText = "Admins also gain Database Maintenance controls to rebuild Qdrant Hybrid indexes from published workflows or selectively purge outdated versions.",
                HighlightRect = new Rectangle(340, 740, 1240, 195),
                CursorStart = new Point(1080, 32),
                CursorEnd = new Point(1120, 845),
                CalloutPos = new Point(1220, 480),
                CalloutSize = new Size(660, 215),
                ClickRipple = true
            },
            // 16. 1:57 - 2:06 (90 frames)
            new KbStepSpec {
                ImageFile = "kb_14_admin_drop_modal.png",
                DurationFrames = 90,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN GOVERNANCE",
                ChapterTitle = "Section 2 • Selective Drop Database Modal (Zero-CRUD Cancel)",
                StepBadge = "STEP 14 • DROP MODAL",
                HowToAccess = "Click 'Drop Question Bank Database' ➔ Inspect Grid ➔ Click 'Cancel'",
                CalloutTitle = "6-Field Fine-Grained Metadata Deletion Guardrail",
                Bullets = new string[] {
                    "Filter deletions by Exam/Board, Year, Round, Set, Class & Subject — or Bulk Wipe",
                    "Explicit safety warning prevents accidental collection-wide data loss",
                    "Following Zero-CRUD policy, we click 'Cancel' to exit cleanly without deleting"
                },
                SubtitleText = "The Drop Question Bank Database modal offers a 6-field selective metadata deletion grid with explicit bulk-wipe warnings. We click 'Cancel' to close without modifying data.",
                HighlightRect = new Rectangle(580, 190, 760, 680),
                CursorStart = new Point(1120, 845),
                CursorEnd = new Point(1120, 825),
                CalloutPos = new Point(18, 280),
                CalloutSize = new Size(540, 240),
                ClickRipple = true
            },
            // 17. 2:06 - 2:14 (80 frames)
            new KbStepSpec {
                ImageFile = "kb_15_admin_dashboard_overview.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN GOVERNANCE",
                ChapterTitle = "Section 2 • Gurukul Admin Dashboard (Executive Overview)",
                StepBadge = "STEP 15 • ADMIN OVERVIEW",
                HowToAccess = "Top Header ➔ Click Red 'Admin Dashboard' Button",
                CalloutTitle = "Real-Time Operational & AI Telemetry Hub",
                Bullets = new string[] {
                    "Global Date Window: Last 7 Days, Last 30 Days (default), Last 90 Days, All Time & Custom",
                    "4 Executive KPIs: CMS Audit Events, Semantic Searches, Search Quality & LLM Tokens",
                    "Breakdowns of CMS Actions, Search Modes & LLM Model usage (Gemini + Ollama)"
                },
                SubtitleText = "Switching to the Gurukul Admin Dashboard reveals the Executive Overview with global date range filters and live KPIs across CMS, Hybrid Search, and LLM usage.",
                HighlightRect = new Rectangle(340, 175, 1240, 720),
                CursorStart = new Point(1120, 825),
                CursorEnd = new Point(1080, 32),
                CalloutPos = new Point(18, 620),
                CalloutSize = new Size(640, 220),
                ClickRipple = true
            },
            // 18. 2:14 - 2:22 (80 frames)
            new KbStepSpec {
                ImageFile = "kb_16_admin_dashboard_alltime.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN GOVERNANCE",
                ChapterTitle = "Section 2 • Admin Dashboard: 'All Time' Historical Analytics",
                StepBadge = "STEP 16 • ALL TIME VIEW",
                HowToAccess = "Global Date Window ➔ Click 'All Time' Preset Button",
                CalloutTitle = "Full Historical Platform Volume & Quality",
                Bullets = new string[] {
                    "Selecting 'All Time' aggregates 111 CMS Audit Events & 34 Semantic Searches",
                    "Tracks 75.3% Recall Proxy, 57 CREATE_DRAFT, 13 ASSIGN_LEAD & 10 PUBLISH_LEAD",
                    "Monitors multi-model distribution across qwen2.5:3b & gemini-3.6-flash"
                },
                SubtitleText = "Clicking 'All Time' expands the telemetry window across 111 CMS audit events, 34 semantic searches with a 75.3% recall proxy, and multi-model LLM invocations.",
                HighlightRect = new Rectangle(340, 245, 1240, 620),
                CursorStart = new Point(1080, 32),
                CursorEnd = new Point(740, 210),
                CalloutPos = new Point(1220, 735),
                CalloutSize = new Size(660, 220),
                ClickRipple = true
            },
            // 19. 2:22 - 2:30 (80 frames)
            new KbStepSpec {
                ImageFile = "kb_17_admin_cms_audit_logs.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN GOVERNANCE",
                ChapterTitle = "Section 2 • Admin Dashboard: CMS Audit Logs",
                StepBadge = "STEP 17 • CMS AUDIT",
                HowToAccess = "Admin Dashboard Sub-Tabs ➔ Click 'CMS Audit Logs'",
                CalloutTitle = "Immutable Editorial Compliance Trail",
                Bullets = new string[] {
                    "Streams paginated records (111 events) from cms_workflow_audit_logs",
                    "Filter by search query, Action type (CREATE, ASSIGN, PUBLISH, REJECT) & Role",
                    "Captures exact Timestamp, Actor & Role badge, Workflow UUID & Reviewer Notes"
                },
                SubtitleText = "The CMS Audit Logs tab provides an immutable compliance ledger of all 111 workflow state transitions, filterable by action type, role, and workflow UUID.",
                HighlightRect = new Rectangle(340, 270, 1240, 620),
                CursorStart = new Point(740, 210),
                CursorEnd = new Point(620, 290),
                CalloutPos = new Point(1220, 735),
                CalloutSize = new Size(660, 215),
                ClickRipple = true
            },
            // 20. 2:30 - 2:38 (80 frames)
            new KbStepSpec {
                ImageFile = "kb_18_admin_search_metrics.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN GOVERNANCE",
                ChapterTitle = "Section 2 • Admin Dashboard: Semantic Search Metrics",
                StepBadge = "STEP 18 • RAG METRICS",
                HowToAccess = "Admin Dashboard Sub-Tabs ➔ Click 'Semantic Search Metrics'",
                CalloutTitle = "Search Latency, Recall Proxy & Rerank Quality",
                Bullets = new string[] {
                    "KPIs: 34 Searches, 7.684s Avg Latency, 30.2% Relevance, 75.3% Recall, 11.8% Zero-Result",
                    "Unified view across question_bank_search_logs & syllabus_guide_search_logs",
                    "Captures our live 'Ohm's law' & 'electricity' queries in real time"
                },
                SubtitleText = "Semantic Search Metrics tracks RAG quality across both Question Bank and Syllabus queries—measuring latency, relevance score, recall proxy, and zero-result rates.",
                HighlightRect = new Rectangle(340, 270, 1240, 620),
                CursorStart = new Point(620, 290),
                CursorEnd = new Point(820, 290),
                CalloutPos = new Point(1220, 735),
                CalloutSize = new Size(660, 215),
                ClickRipple = true
            },
            // 21. 2:38 - 2:46 (80 frames)
            new KbStepSpec {
                ImageFile = "kb_19_admin_llm_telemetry.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN GOVERNANCE",
                ChapterTitle = "Section 2 • Admin Dashboard: LLM Queries & Telemetry",
                StepBadge = "STEP 19 • LLM TELEMETRY",
                HowToAccess = "Admin Dashboard Sub-Tabs ➔ Click 'LLM Queries & Telemetry'",
                CalloutTitle = "Per-Call Token, Temperature & Latency Observability",
                Bullets = new string[] {
                    "KPIs: 7 LLM Queries, 100.0% Success Rate, 8.305s Avg Latency, 11,640 Total Tokens",
                    "Logs Provider, Model (gemini-3.6-flash / qwen2.5:3b), Temperature (T=0.2) & Tokens",
                    "Click 'View' on the first row to open the full Prompt & Response Inspector"
                },
                SubtitleText = "LLM Queries & Telemetry monitors every AI extraction and generation call—tracking 100% success rate, token consumption, latency, and dynamic temperature settings.",
                HighlightRect = new Rectangle(340, 270, 1240, 620),
                CursorStart = new Point(820, 290),
                CursorEnd = new Point(1495, 595),
                CalloutPos = new Point(25, 735),
                CalloutSize = new Size(660, 215),
                ClickRipple = true
            },
            // 22. 2:46 - 2:54 (80 frames)
            new KbStepSpec {
                ImageFile = "kb_20_admin_llm_inspector_modal.png",
                DurationFrames = 80,
                SlideType = 0,
                SectionBadge = "SECTION 2 • ADMIN GOVERNANCE",
                ChapterTitle = "Section 2 • LLM Prompt & Response Inspector Modal",
                StepBadge = "STEP 20 • PROMPT AUDIT",
                HowToAccess = "LLM Telemetry Row ➔ Click 'View' ➔ Inspect & Close Modal",
                CalloutTitle = "Verbatim System Prompt & Structured JSON Audit",
                Bullets = new string[] {
                    "Inspects GENERATE_QUESTIONS_AI_PROMPT (gemini-3.6-flash, T=0.2, 6,430 tokens)",
                    "Displays full syllabus-grounded system prompt, guardrails & structured JSON output",
                    "Delivers complete AI explainability and quality assurance for institutional leaders"
                },
                SubtitleText = "The Prompt & Response Inspector reveals the exact syllabus-grounded system prompt, temperature parameters, and structured JSON output for complete AI explainability.",
                HighlightRect = new Rectangle(460, 120, 1000, 820),
                CursorStart = new Point(1495, 595),
                CursorEnd = new Point(1420, 160),
                CalloutPos = new Point(18, 270),
                CalloutSize = new Size(425, 285),
                ClickRipple = true
            },
            // 23. 2:54 - 3:00 (60 frames)
            new KbStepSpec {
                ImageFile = "kb_05_faculty_search_qb.png",
                DurationFrames = 60,
                SlideType = 3,
                ChapterTitle = "Closing Summary • Gurukul.AI Institutional Faculty KB RAG Portal",
                SubtitleText = "Thank you for watching. Gurukul.AI empowers institutional faculty with AI-assisted authoring, zero-leakage assessment publishing, Hybrid STEM RAG, and full Admin telemetry."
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

        using (MfMp4KbWriter writer = new MfMp4KbWriter(outputMp4Path, 1920, 1080, 10, 850000))
        using (Bitmap canvas = new Bitmap(1920, 1080, PixelFormat.Format32bppRgb))
        using (Graphics g = Graphics.FromImage(canvas))
        {
            int globalFrame = 0;
            for (int idx = 0; idx < steps.Count; idx++)
            {
                KbStepSpec step = steps[idx];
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

$screenshotsDir = "C:\Users\amits\.gemini\antigravity\brain\777fc256-e807-41eb-ac08-befa3a89fdc3\scratch\kb_screenshots"
$artifactVideo  = "C:\Users\amits\.gemini\antigravity\brain\777fc256-e807-41eb-ac08-befa3a89fdc3\Gurukul_AI_KB_RAG_Investor_Pitch_Video.mp4"

Write-Host "Building 3-minute (180s) 1080p compressed H.264 MP4 video for KB RAG Portal..."
[KbPitchVideoBuilder]::BuildVideo($screenshotsDir, $artifactVideo)

Get-Item $artifactVideo | ForEach-Object { "$($_.FullName) -> $([math]::Round($_.Length / 1MB, 2)) MB ($($_.Length) bytes)" }
