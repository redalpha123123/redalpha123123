// Leonida Patrol installer / launcher: one self-contained, custom-drawn window.
// The mod files and the logo are embedded. Finds the VISE folder, installs or
// removes the mod, sets the vise.ini values it needs and starts the game runner.
// Silent use: LeonidaPatrolInstaller.exe -Target "D:\Game" [-Uninstall]
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;

static class Theme
{
    public static readonly Color Bg = Color.FromArgb(12, 14, 26);
    public static readonly Color Panel = Color.FromArgb(20, 22, 38);
    public static readonly Color Border = Color.FromArgb(42, 46, 76);
    public static readonly Color Text = Color.FromArgb(236, 238, 248);
    public static readonly Color Muted = Color.FromArgb(146, 152, 184);
    public static readonly Color Blue = Color.FromArgb(70, 120, 255);
    public static readonly Color Pink = Color.FromArgb(255, 58, 158);
    public static readonly Color Red = Color.FromArgb(240, 70, 84);
    public static readonly Color Green = Color.FromArgb(61, 214, 140);

    public static GraphicsPath Round(RectangleF r, float rad)
    {
        float d = rad * 2;
        var p = new GraphicsPath();
        p.AddArc(r.X, r.Y, d, d, 180, 90);
        p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure();
        return p;
    }

    // App icon: dark neon tile with an italic "LP" (L white, P pink) and a pink underline.
    public static Bitmap TileBitmap(int size)
    {
        var bmp = new Bitmap(size, size, System.Drawing.Imaging.PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            var r = new RectangleF(size * 0.03f, size * 0.03f, size * 0.94f, size * 0.94f);
            using (var p = Round(r, size * 0.2f))
            {
                using (var b = new LinearGradientBrush(r, Color.FromArgb(20, 30, 84), Color.FromArgb(84, 18, 92), 60f)) g.FillPath(b, p);
                using (var pen = new Pen(Color.FromArgb(200, Pink), Math.Max(1f, size * 0.035f))) g.DrawPath(pen, p);
            }
            Bitmap emblem = null;
            try { using (var rs = Assembly.GetExecutingAssembly().GetManifestResourceStream("icon.png")) if (rs != null) emblem = new Bitmap(rs); } catch { }
            if (emblem != null)
            {
                // the star of the logo, cut out by the build script
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                using (var p = Round(r, size * 0.2f))
                {
                    g.SetClip(p);
                    g.DrawImage(emblem, r);
                    g.ResetClip();
                    using (var pen = new Pen(Color.FromArgb(200, Pink), Math.Max(1f, size * 0.035f))) g.DrawPath(pen, p);
                }
                emblem.Dispose();
                return bmp;
            }
            using (var f = new Font("Segoe UI Black", size * 0.46f, FontStyle.Italic, GraphicsUnit.Pixel))
            {
                var sf = StringFormat.GenericTypographic;
                float wl = g.MeasureString("L", f, 9999, sf).Width, wp = g.MeasureString("P", f, 9999, sf).Width;
                float x = (size - (wl + wp)) / 2f - size * 0.01f, y = size * 0.16f;
                using (var b = new SolidBrush(Color.FromArgb(240, 244, 255))) g.DrawString("L", f, b, x, y, sf);
                using (var b = new SolidBrush(Pink)) g.DrawString("P", f, b, x + wl - size * 0.02f, y, sf);
            }
            using (var pen = new Pen(Pink, Math.Max(1.2f, size * 0.045f)) { StartCap = LineCap.Round, EndCap = LineCap.Round })
                g.DrawLine(pen, size * 0.2f, size * 0.8f, size * 0.8f, size * 0.74f);
        }
        return bmp;
    }

    public static void MakeIcon(string path)
    {
        int[] sizes = { 16, 32, 48, 64, 128, 256 };
        var pngs = new List<byte[]>();
        foreach (int s in sizes)
            using (var bmp = TileBitmap(s))
            using (var ms = new MemoryStream()) { bmp.Save(ms, System.Drawing.Imaging.ImageFormat.Png); pngs.Add(ms.ToArray()); }
        using (var fs = File.Create(path))
        using (var w = new BinaryWriter(fs))
        {
            w.Write((short)0); w.Write((short)1); w.Write((short)sizes.Length);
            int offset = 6 + 16 * sizes.Length;
            for (int i = 0; i < sizes.Length; i++)
            {
                byte b = (byte)(sizes[i] == 256 ? 0 : sizes[i]);
                w.Write(b); w.Write(b);
                w.Write((byte)0); w.Write((byte)0); w.Write((short)1); w.Write((short)32);
                w.Write(pngs[i].Length); w.Write(offset);
                offset += pngs[i].Length;
            }
            foreach (var bytes in pngs) w.Write(bytes);
        }
    }
}

// Custom-drawn button with hover / pressed / disabled / keyboard-focus states.
class PBtn : Control
{
    public enum K { Primary, Secondary, Accent, Minimize, Close }
    public K Kind = K.Secondary;
    bool hot, down;

    public PBtn()
    {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer
            | ControlStyles.Selectable | ControlStyles.SupportsTransparentBackColor | ControlStyles.StandardClick, true);
        BackColor = Color.Transparent;
        Cursor = Cursors.Hand;
        TabStop = true;
    }
    protected override void OnMouseEnter(EventArgs e) { hot = true; Invalidate(); base.OnMouseEnter(e); }
    protected override void OnMouseLeave(EventArgs e) { hot = false; down = false; Invalidate(); base.OnMouseLeave(e); }
    protected override void OnMouseDown(MouseEventArgs e) { if (e.Button == MouseButtons.Left) { down = true; Focus(); Invalidate(); } base.OnMouseDown(e); }
    protected override void OnMouseUp(MouseEventArgs e) { down = false; Invalidate(); base.OnMouseUp(e); }
    protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
    protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
    protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
    protected override bool IsInputKey(Keys k) { return k == Keys.Enter || k == Keys.Space || base.IsInputKey(k); }
    protected override void OnKeyDown(KeyEventArgs e)
    {
        if (e.KeyCode == Keys.Enter || e.KeyCode == Keys.Space) { OnClick(EventArgs.Empty); e.Handled = true; }
        base.OnKeyDown(e);
    }

    protected override void OnPaint(PaintEventArgs pe)
    {
        var g = pe.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
        var r = new RectangleF(1, 1, Width - 3, Height - 3);
        bool chrome = Kind == K.Minimize || Kind == K.Close;
        float rad = chrome ? 8 : 11;
        using (var path = Theme.Round(r, rad))
        {
            Color textCol = Theme.Text;
            if (!Enabled)
            {
                using (var b = new SolidBrush(Color.FromArgb(28, 30, 48))) g.FillPath(b, path);
                using (var p = new Pen(Color.FromArgb(44, 48, 74))) g.DrawPath(p, path);
                textCol = Color.FromArgb(104, 110, 140);
            }
            else if (Kind == K.Primary)
            {
                Color top = down ? Color.FromArgb(190, 30, 120) : hot ? Color.FromArgb(255, 96, 184) : Color.FromArgb(255, 58, 158);
                Color bot = down ? Color.FromArgb(110, 24, 120) : hot ? Color.FromArgb(150, 50, 220) : Color.FromArgb(120, 50, 230);
                if (hot && !down)
                    for (int i = 4; i >= 1; i--)
                        using (var gp = Theme.Round(new RectangleF(r.X - i * 1.5f, r.Y - i * 1.5f, r.Width + i * 3, r.Height + i * 3), rad + i))
                        using (var gb = new SolidBrush(Color.FromArgb(16, 255, 70, 170))) g.FillPath(gb, gp);
                using (var b = new LinearGradientBrush(new RectangleF(0, 0, Width, Height), top, bot, 0f)) g.FillPath(b, path);
                using (var p = new Pen(Color.FromArgb(90, 255, 255, 255))) g.DrawPath(p, path);
            }
            else if (Kind == K.Accent)
            {
                int a = down ? 70 : hot ? 52 : 26;
                using (var b = new SolidBrush(Color.FromArgb(a, Theme.Blue))) g.FillPath(b, path);
                using (var p = new Pen(Theme.Blue, 1.5f)) g.DrawPath(p, path);
                textCol = Color.FromArgb(150, 185, 255);
            }
            else if (Kind == K.Close)
            {
                if (hot) using (var b = new SolidBrush(down ? Color.FromArgb(180, 50, 60) : Theme.Red)) g.FillPath(b, path);
            }
            else if (Kind == K.Minimize)
            {
                if (hot) using (var b = new SolidBrush(Color.FromArgb(down ? 60 : 40, 255, 255, 255))) g.FillPath(b, path);
            }
            else
            {
                using (var b = new SolidBrush(down ? Color.FromArgb(34, 38, 62) : hot ? Color.FromArgb(40, 44, 72) : Color.FromArgb(26, 29, 48))) g.FillPath(b, path);
                using (var p = new Pen(hot ? Color.FromArgb(100, 108, 160) : Theme.Border)) g.DrawPath(p, path);
            }
            if (Focused && Enabled && ShowFocusCues)
                using (var fp = new Pen(Color.FromArgb(200, 255, 255, 255), 1.5f) { DashStyle = DashStyle.Dot })
                using (var fpath = Theme.Round(new RectangleF(r.X + 3, r.Y + 3, r.Width - 6, r.Height - 6), rad - 2)) g.DrawPath(fp, fpath);

            if (chrome)
            {
                using (var pen = new Pen(Color.FromArgb(hot ? 255 : 190, 236, 238, 248), 1.6f))
                {
                    float cx = Width / 2f, cy = Height / 2f;
                    if (Kind == K.Close) { g.DrawLine(pen, cx - 5, cy - 5, cx + 5, cy + 5); g.DrawLine(pen, cx - 5, cy + 5, cx + 5, cy - 5); }
                    else g.DrawLine(pen, cx - 5, cy + 3, cx + 5, cy + 3);
                }
            }
            else
            {
                var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
                using (var b = new SolidBrush(textCol)) g.DrawString(Text, Font, b, new RectangleF(0, down ? 1 : 0, Width, Height), sf);
            }
        }
    }
}

class Chip : Control
{
    public Color Tone = Theme.Muted;
    public Chip()
    {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.SupportsTransparentBackColor, true);
        BackColor = Color.Transparent;
    }
    protected override void OnPaint(PaintEventArgs pe)
    {
        var g = pe.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
        var r = new RectangleF(0.5f, 0.5f, Width - 2, Height - 2);
        using (var p = Theme.Round(r, Height / 2f - 1))
        {
            using (var b = new SolidBrush(Color.FromArgb(34, Tone))) g.FillPath(b, p);
            using (var pen = new Pen(Color.FromArgb(110, Tone))) g.DrawPath(pen, p);
        }
        using (var b = new SolidBrush(Tone)) g.FillEllipse(b, 11, Height / 2f - 4, 8, 8);
        using (var b = new SolidBrush(Tone)) g.DrawString(Text, Font, b, 26, (Height - Font.Height) / 2f);
    }
}

class PBar : Control
{
    float val;
    public float Value { get { return val; } set { val = Math.Max(0, Math.Min(1, value)); Invalidate(); } }
    public PBar()
    {
        SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.SupportsTransparentBackColor, true);
        BackColor = Color.Transparent;
    }
    protected override void OnPaint(PaintEventArgs pe)
    {
        var g = pe.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        var r = new RectangleF(0, 0, Width - 1, Height - 1);
        using (var p = Theme.Round(r, Height / 2f)) using (var b = new SolidBrush(Color.FromArgb(28, 30, 50))) g.FillPath(b, p);
        if (val > 0.001f)
        {
            var f = new RectangleF(0, 0, Math.Max(Height, (Width - 1) * val), Height - 1);
            using (var p = Theme.Round(f, Height / 2f))
            using (var b = new LinearGradientBrush(new RectangleF(0, 0, Math.Max(2, Width), Height), Theme.Blue, Theme.Pink, 0f)) g.FillPath(b, p);
        }
    }
}

static class Program
{
    [STAThread]
    static void Main(string[] args)
    {
        string target = null, icon = null; bool un = false;
        for (int i = 0; i < args.Length; i++)
        {
            if (args[i].Equals("-Target", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length) target = args[++i];
            else if (args[i].Equals("-Uninstall", StringComparison.OrdinalIgnoreCase)) un = true;
            else if (args[i].Equals("--make-icon", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length) icon = args[++i];
        }
        if (icon != null) { Theme.MakeIcon(icon); return; }
        if (target != null)
        {
            var f = new MainForm();
            Environment.Exit(f.RunSilent(target, un));
        }
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new MainForm());
    }
}

class MainForm : Form
{
    const string Version = "@VERSION@";
    const int HeroH = 170;
    [DllImport("user32.dll")] static extern bool ReleaseCapture();
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, int w, int l);
    [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] static extern int SetWindowTheme(IntPtr h, string app, string list);

    ComboBox folders = new ComboBox();
    PBtn btnSearch = new PBtn(), btnBrowse = new PBtn(), btnInstall = new PBtn(), btnRemove = new PBtn(),
        btnStart = new PBtn(), btnMin = new PBtn(), btnClose = new PBtn();
    Chip chip = new Chip();
    PBar bar = new PBar();
    TextBox log = new TextBox();
    System.Windows.Forms.Timer anim = new System.Windows.Forms.Timer();
    Stopwatch clock = Stopwatch.StartNew();
    Font fSub, fLabel, fBtn, fBtnBig, fPill;
    Image logo;

    public MainForm()
    {
        Text = "Leonida Patrol";
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(708, 480);
        BackColor = Theme.Bg;
        ForeColor = Theme.Text;
        DoubleBuffered = true;
        Font = new Font("Segoe UI", 9f);
        try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }
        try
        {
            using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("logo.jpg")) logo = new Bitmap(s);
        }
        catch { }
        using (var rp = Theme.Round(new RectangleF(0, 0, Width, Height), 16)) Region = new Region(rp);

        fSub = new Font("Segoe UI", 9f);
        fLabel = new Font("Segoe UI Semibold", 8.5f);
        fBtn = new Font("Segoe UI Semibold", 9.5f);
        fBtnBig = new Font("Segoe UI Semibold", 12f);
        fPill = new Font("Segoe UI Semibold", 9f);

        btnMin.Kind = PBtn.K.Minimize; btnMin.SetBounds(Width - 84, 12, 34, 28);
        btnClose.Kind = PBtn.K.Close; btnClose.SetBounds(Width - 46, 12, 34, 28);

        var lbl = new Label { Text = "VISE FOLDER", Font = fLabel, ForeColor = Theme.Muted, AutoSize = true, Left = 34, Top = 186, BackColor = Color.Transparent };
        var holder = new Panel { Left = 32, Top = 208, Width = 468, Height = 38, BackColor = Theme.Panel };
        holder.Paint += (s, e) =>
        {
            e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            using (var p = Theme.Round(new RectangleF(0, 0, holder.Width - 1, holder.Height - 1), 9)) using (var pen = new Pen(Theme.Border)) e.Graphics.DrawPath(pen, p);
        };
        folders.FlatStyle = FlatStyle.Flat; folders.DropDownStyle = ComboBoxStyle.DropDown;
        folders.BackColor = Theme.Panel; folders.ForeColor = Theme.Text; folders.Font = new Font("Segoe UI", 10f);
        folders.SetBounds(10, 6, 448, 26);
        holder.Controls.Add(folders);

        btnBrowse.Text = "Browse"; btnBrowse.Font = fBtn; btnBrowse.SetBounds(512, 208, 84, 38);
        btnSearch.Text = "Search"; btnSearch.Font = fBtn; btnSearch.SetBounds(604, 208, 72, 38);

        chip.Font = fPill; chip.SetBounds(32, 258, 220, 26);
        bar.SetBounds(32, 298, 644, 6);

        btnInstall.Kind = PBtn.K.Primary; btnInstall.Text = "INSTALL"; btnInstall.Font = fBtnBig; btnInstall.SetBounds(32, 316, 290, 54);
        btnRemove.Text = "REMOVE"; btnRemove.Font = fBtn; btnRemove.SetBounds(334, 316, 140, 54);
        btnStart.Kind = PBtn.K.Accent; btnStart.Text = "START GAME"; btnStart.Font = fBtnBig; btnStart.SetBounds(486, 316, 190, 54);

        var logBox = new Panel { Left = 32, Top = 384, Width = 644, Height = 78, BackColor = Color.FromArgb(9, 10, 20) };
        logBox.Paint += (s, e) =>
        {
            e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            using (var p = Theme.Round(new RectangleF(0, 0, logBox.Width - 1, logBox.Height - 1), 9)) using (var pen = new Pen(Theme.Border)) e.Graphics.DrawPath(pen, p);
        };
        log.Multiline = true; log.ReadOnly = true; log.ScrollBars = ScrollBars.Vertical; log.BorderStyle = BorderStyle.None;
        log.BackColor = Color.FromArgb(9, 10, 20); log.ForeColor = Color.FromArgb(178, 184, 214); log.Font = new Font("Consolas", 9f);
        log.SetBounds(10, 8, 624, 62);
        log.HandleCreated += (s, e) => { try { SetWindowTheme(log.Handle, "DarkMode_Explorer", null); } catch { } };
        logBox.Controls.Add(log);

        Controls.AddRange(new Control[] { btnMin, btnClose, lbl, holder, btnBrowse, btnSearch, chip, bar, btnInstall, btnRemove, btnStart, logBox });

        btnClose.Click += (s, e) => Close();
        btnMin.Click += (s, e) => WindowState = FormWindowState.Minimized;
        btnSearch.Click += (s, e) => StartSearch();
        btnBrowse.Click += (s, e) => Browse();
        btnInstall.Click += (s, e) => Install();
        btnRemove.Click += (s, e) => Remove();
        btnStart.Click += (s, e) => StartGame();
        folders.TextChanged += (s, e) => UpdateState();

        anim.Interval = 33;
        anim.Tick += (s, e) => Invalidate(new Rectangle(0, 0, Width, HeroH));
        Shown += (s, e) => { anim.Start(); Say("Looking for VISE on your drives ..."); StartSearch(); };
        UpdateState();
    }

    protected override void OnMouseDown(MouseEventArgs e)
    {
        if (e.Button == MouseButtons.Left && e.Y < HeroH) { ReleaseCapture(); SendMessage(Handle, 0xA1, 2, 0); }
        base.OnMouseDown(e);
    }

    protected override void OnPaint(PaintEventArgs pe)
    {
        base.OnPaint(pe);
        var g = pe.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.InterpolationMode = InterpolationMode.HighQualityBicubic;
        g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
        var hero = new Rectangle(0, 0, Width, HeroH);
        g.SetClip(hero);
        if (logo != null)
        {
            // cover-crop the wide banner into the hero strip, centred
            float want = (float)Width / HeroH;
            float sh = logo.Width / want, sy = Math.Max(0, (logo.Height - sh) / 2f - logo.Height * 0.045f);
            g.DrawImage(logo, hero, new Rectangle(0, (int)sy, logo.Width, (int)sh), GraphicsUnit.Pixel);
        }
        else using (var b = new LinearGradientBrush(hero, Color.FromArgb(30, 24, 80), Theme.Bg, 90f)) g.FillRectangle(b, hero);

        // police-light pulse over the banner
        double s = Math.Sin(clock.Elapsed.TotalSeconds * 4.4);
        float red = (float)Math.Pow(Math.Max(0, s), 0.8), blue = (float)Math.Pow(Math.Max(0, -s), 0.8);
        Action<float, Color, float> glow = (cx, col, a) =>
        {
            if (a < 0.01f) return;
            using (var gp = new GraphicsPath())
            {
                gp.AddEllipse(cx - 260, -150, 520, 300);
                using (var pb = new PathGradientBrush(gp))
                {
                    pb.CenterColor = Color.FromArgb((int)(a * 70), col);
                    pb.SurroundColors = new[] { Color.FromArgb(0, col) };
                    g.FillPath(pb, gp);
                }
            }
        };
        glow(30, Theme.Red, red);
        glow(Width - 30, Theme.Blue, blue);
        using (var b = new SolidBrush(Color.FromArgb(50 + (int)(205 * red), 255, 60, 80))) g.FillRectangle(b, 0, 0, Width / 2, 3);
        using (var b = new SolidBrush(Color.FromArgb(50 + (int)(205 * blue), 80, 140, 255))) g.FillRectangle(b, Width / 2, 0, Width - Width / 2, 3);

        // fade the banner into the window
        var fade = new Rectangle(0, HeroH - 46, Width, 46);
        using (var b = new LinearGradientBrush(fade, Color.FromArgb(0, Theme.Bg), Theme.Bg, 90f)) g.FillRectangle(b, fade);
        using (var b = new SolidBrush(Theme.Muted)) g.DrawString("Police career mod for GTA VI  -  powered by VISE", fSub, b, 30, HeroH - 26);
        string ver = "v" + Version;
        var sz = g.MeasureString(ver, fPill);
        var pill = new RectangleF(Width - sz.Width - 22 - 30, HeroH - 34, sz.Width + 22, 24);
        using (var p = Theme.Round(pill, 12))
        {
            using (var b = new SolidBrush(Color.FromArgb(40, Theme.Pink))) g.FillPath(b, p);
            using (var pen = new Pen(Color.FromArgb(140, Theme.Pink))) g.DrawPath(pen, p);
        }
        using (var b = new SolidBrush(Color.FromArgb(255, 150, 205))) g.DrawString(ver, fPill, b, pill.X + 11, pill.Y + 3);
        g.ResetClip();
        using (var p = Theme.Round(new RectangleF(0.5f, 0.5f, Width - 2, Height - 2), 16)) using (var pen = new Pen(Theme.Border)) g.DrawPath(pen, p);
    }

    public int RunSilent(string target, bool uninstall)
    {
        folders.Text = target;
        if (!IsVise(Target)) return 1;
        if (uninstall) Remove(); else Install();
        return log.Text.Contains("failed") ? 1 : 0;
    }

    void Say(string t) { log.AppendText(t + "\r\n"); }
    string Target { get { return folders.Text.Trim().Trim('"'); } }

    static bool IsVise(string d)
    {
        try { return d.Length > 0 && Directory.Exists(d) && (File.Exists(Path.Combine(d, "vise_core.dll")) || File.Exists(Path.Combine(d, "vise.ini"))); }
        catch { return false; }
    }

    void SetChip(string text, Color tone) { chip.Text = text; chip.Tone = tone; chip.Invalidate(); }

    void UpdateState()
    {
        if (searching) return;
        bool ok = IsVise(Target);
        bool installed = ok && File.Exists(Path.Combine(Target, "scripts", "leonida_patrol.luau"));
        btnInstall.Enabled = btnRemove.Enabled = ok;
        btnStart.Enabled = ok && File.Exists(Path.Combine(Target, "launch.ps1"));
        if (Target.Length == 0) SetChip("PICK YOUR VISE FOLDER", Theme.Muted);
        else if (!ok) SetChip("VISE NOT FOUND HERE", Theme.Red);
        else if (installed) SetChip("MOD INSTALLED", Theme.Green);
        else SetChip("READY TO INSTALL", Theme.Pink);
        btnInstall.Text = installed ? "UPDATE" : "INSTALL";
        btnInstall.Invalidate();
    }

    // ---- search ----------------------------------------------------------------
    bool searching;
    void StartSearch()
    {
        if (searching) return;
        searching = true;
        btnSearch.Enabled = false;
        SetChip("SEARCHING ...", Theme.Blue);
        var t = new Thread(() =>
        {
            var found = new List<string>();
            foreach (var drv in DriveInfo.GetDrives())
            {
                try
                {
                    if (drv.DriveType != DriveType.Fixed || !drv.IsReady) continue;
                    Walk(drv.RootDirectory.FullName, 0, found);
                }
                catch { }
            }
            found.RemoveAll(d => File.Exists(Path.Combine(d, "Install-VISE.cmd")) || d.ToLowerInvariant().Contains("backup"));
            found.Sort((a, b) => File.Exists(Path.Combine(b, "vise.log")).CompareTo(File.Exists(Path.Combine(a, "vise.log"))));
            try
            {
                BeginInvoke((Action)(() =>
                {
                    searching = false;
                    btnSearch.Enabled = true;
                    folders.Items.Clear();
                    foreach (var f in found) folders.Items.Add(f);
                    if (found.Count > 0 && Target.Length == 0) folders.Text = found[0];
                    Say(found.Count == 0 ? "No VISE install found. Use Browse." : "Found " + found.Count + " VISE folder(s).");
                    UpdateState();
                }));
            }
            catch { }
        });
        t.IsBackground = true;
        t.Start();
    }

    static void Walk(string dir, int depth, List<string> found)
    {
        if (File.Exists(Path.Combine(dir, "vise_core.dll"))) { found.Add(dir.TrimEnd('\\')); return; }
        if (depth >= 4) return;
        string[] subs;
        try { subs = Directory.GetDirectories(dir); } catch { return; }
        foreach (var s in subs)
        {
            string n = Path.GetFileName(s);
            if (n.Equals("Windows", StringComparison.OrdinalIgnoreCase) || n.StartsWith("$") || n.Equals("ProgramData", StringComparison.OrdinalIgnoreCase)
                || n.Equals("node_modules", StringComparison.OrdinalIgnoreCase) || n.Equals(".git", StringComparison.OrdinalIgnoreCase)) continue;
            Walk(s, depth + 1, found);
        }
    }

    void Browse()
    {
        using (var dlg = new FolderBrowserDialog())
        {
            dlg.Description = "Pick the folder that holds vise_core.dll and vise.ini";
            if (dlg.ShowDialog(this) == DialogResult.OK) folders.Text = dlg.SelectedPath;
        }
    }

    // ---- install / remove ---------------------------------------------------------
    static void DeleteModFiles(string scripts)
    {
        string f = Path.Combine(scripts, "leonida_patrol.luau");
        if (File.Exists(f)) File.Delete(f);
        string d = Path.Combine(scripts, "leonida_patrol");
        if (Directory.Exists(d)) Directory.Delete(d, true);
        string lib = Path.Combine(scripts, "lib");
        if (Directory.Exists(lib))
            foreach (var l in Directory.GetFiles(lib, "leonida_patrol_*.luau")) File.Delete(l);
    }

    // The game keeps a loaded plugin locked: it can be renamed but not overwritten, so the old one moves to
    // plugins\.disabled and the new one loads at the next game start. Returns true when the file changed.
    static bool SetPlugin(string target, bool install)
    {
        string dir = Path.Combine(target, "plugins"), file = Path.Combine(dir, "leonida_native.asi");
        byte[] fresh = null;
        if (install)
            using (var res = Assembly.GetExecutingAssembly().GetManifestResourceStream("leonida_native.asi"))
            using (var ms = new MemoryStream()) { res.CopyTo(ms); fresh = ms.ToArray(); }
        if (File.Exists(file))
        {
            if (install && File.ReadAllBytes(file).SequenceEqual(fresh)) return false;
            string old = Path.Combine(dir, ".disabled");
            Directory.CreateDirectory(old);
            string bak = Path.Combine(old, "leonida_native.asi.bak");
            if (File.Exists(bak))
            {
                try { File.Delete(bak); }
                catch (Exception) { bak = Path.Combine(old, "leonida_native." + DateTime.Now.Ticks + ".asi.bak"); }
            }
            File.Move(file, bak);
        }
        if (!install) return true;
        Directory.CreateDirectory(dir);
        File.WriteAllBytes(file, fresh);
        return true;
    }

    void Install()
    {
        try
        {
            bar.Value = 0.02f;
            string target = Path.GetFullPath(Target), scripts = Path.Combine(target, "scripts");
            Directory.CreateDirectory(scripts);
            if (!File.Exists(Path.Combine(scripts, "lib", "ui_kit.luau")))
                Say("Warning: scripts\\lib\\ui_kit.luau is missing. The mod needs VISE 0.4.0 or newer.");
            DeleteModFiles(scripts); // also clears modules of older versions
            int count = 0;
            using (var res = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
            using (var zip = new ZipArchive(res, ZipArchiveMode.Read))
            {
                string root = Path.GetFullPath(scripts) + Path.DirectorySeparatorChar;
                int total = zip.Entries.Count;
                foreach (var e in zip.Entries)
                {
                    if (e.FullName.EndsWith("/")) continue;
                    string dest = Path.GetFullPath(Path.Combine(scripts, e.FullName.Replace('/', '\\')));
                    if (!dest.StartsWith(root, StringComparison.OrdinalIgnoreCase)) continue;
                    Directory.CreateDirectory(Path.GetDirectoryName(dest));
                    e.ExtractToFile(dest, true);
                    count++;
                    if (count % 6 == 0) { bar.Value = 0.05f + 0.85f * count / Math.Max(1, total); bar.Update(); }
                }
            }
            Say("Installed " + count + " files in " + scripts);
            if (SetPlugin(target, true))
                Say("Plugin leonida_native installed. Restart the game if it is running.");
            SetIni(Path.Combine(target, "vise.ini"));
            bar.Value = 1f;
            Say("Done. Start the game (or keep it running: the script reloads itself).");
            Say("Look for 'leonida_patrol: loaded' in " + Path.Combine(target, "vise.log"));
        }
        catch (Exception ex) { bar.Value = 0; Say("Install failed: " + ex.Message); }
        UpdateState();
    }

    void Remove()
    {
        try
        {
            string scripts = Path.Combine(Path.GetFullPath(Target), "scripts");
            DeleteModFiles(scripts);
            SetPlugin(Path.GetFullPath(Target), false);
            bar.Value = 0;
            Say("Leonida Patrol removed. Your saved data in scripts\\.data is kept.");
        }
        catch (Exception ex) { Say("Remove failed: " + ex.Message); }
        UpdateState();
    }

    // sets enable_overlay = true and raises max_source_bytes to at least 262144 in [vise]
    void SetIni(string ini)
    {
        var lines = new List<string>();
        if (File.Exists(ini))
        {
            lines.AddRange(File.ReadAllLines(ini));
            string bak = ini + ".leonida-backup";
            if (!File.Exists(bak)) File.Copy(ini, bak);
        }
        int head = lines.FindIndex(l => l.Trim().Equals("[vise]", StringComparison.OrdinalIgnoreCase));
        if (head < 0) { lines.Insert(0, "[vise]"); head = 0; }
        var changed = new List<string>();
        Action<string, string, bool> set = (key, want, numeric) =>
        {
            int i = lines.FindIndex(l => l.TrimStart().StartsWith(key, StringComparison.OrdinalIgnoreCase)
                && l.Substring(l.IndexOf(key, StringComparison.OrdinalIgnoreCase) + key.Length).TrimStart().StartsWith("="));
            if (i >= 0)
            {
                string have = lines[i].Substring(lines[i].IndexOf('=') + 1).Trim();
                int hn, wn = numeric ? int.Parse(want) : 0;
                bool keep = numeric ? (int.TryParse(have, out hn) && hn >= wn) : have.Equals(want, StringComparison.OrdinalIgnoreCase);
                if (!keep) { lines[i] = key + " = " + want; changed.Add(key + " = " + want); }
            }
            else { lines.Insert(head + 1, key + " = " + want); changed.Add(key + " = " + want); }
        };
        set("enable_overlay", "true", false);
        set("max_source_bytes", "262144", true);
        if (changed.Count > 0)
        {
            File.WriteAllLines(ini, lines.ToArray(), Encoding.ASCII);
            Say("vise.ini: " + string.Join(", ", changed.ToArray()));
        }
        else Say("vise.ini: already set");
    }

    void StartGame()
    {
        try
        {
            string launch = Path.Combine(Path.GetFullPath(Target), "launch.ps1");
            Process.Start(new ProcessStartInfo("powershell.exe",
                "-NoProfile -ExecutionPolicy Bypass -File \"" + launch + "\"")
                { WorkingDirectory = Path.GetDirectoryName(launch), UseShellExecute = true });
            Say("Game runner started.");
        }
        catch (Exception ex) { Say("Could not start the game: " + ex.Message); }
    }
}
