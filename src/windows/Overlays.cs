using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace Interlude
{
    internal class Overlay : Form
    {
        internal Overlay()
        {
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            TopMost = true;
            DoubleBuffered = true;
            AutoScaleMode = AutoScaleMode.None;
            BackColor = Color.FromArgb(20, 25, 39);
            ForeColor = Color.White;
            Text = "间奏 · Interlude";
        }

        protected override bool ShowWithoutActivation => true;

        protected void Round(int radius)
        {
            var previous = Region;
            if (radius == 0) Region = null;
            else using (var shape = Rounded(ClientRectangle, radius)) Region = new Region(shape);
            previous?.Dispose();
        }

        protected static GraphicsPath Rounded(Rectangle bounds, int radius)
        {
            var path = new GraphicsPath();
            var size = radius * 2;
            path.AddArc(bounds.X, bounds.Y, size, size, 180, 90);
            path.AddArc(bounds.Right - size, bounds.Y, size, size, 270, 90);
            path.AddArc(bounds.Right - size, bounds.Bottom - size, size, size, 0, 90);
            path.AddArc(bounds.X, bounds.Bottom - size, size, size, 90, 90);
            path.CloseFigure();
            return path;
        }
    }

    internal sealed class Curtain : Overlay
    {
        private readonly Label countdown;
        private WebView2 backdrop;
        private string photo;
        private bool ready;
        internal Curtain(Rectangle bounds, Action dismiss)
        {
            Bounds = bounds;
            countdown = new Label { Dock = DockStyle.Fill, Font = new Font("Segoe UI", 26), TextAlign = ContentAlignment.MiddleCenter, Text = "间奏 · 休息中" };
            Controls.Add(countdown);
            KeyDown += (sender, args) => { if (args.KeyCode == Keys.Escape) dismiss(); };
            FormClosing += (sender, args) => { if (args.CloseReason == CloseReason.UserClosing) { args.Cancel = true; dismiss(); } };
        }

        internal void Display(string text)
        {
            countdown.Text = text;
            RefreshPhoto();
        }

        private void RefreshPhoto()
        {
            if (!ready || IsDisposed) return;
            var message = new JavaScriptSerializer().Serialize(new { photo, counter = countdown.Text });
            try { backdrop.CoreWebView2.PostWebMessageAsJson(message); }
            catch (Exception error) when (error is InvalidOperationException || error is System.Runtime.InteropServices.COMException)
            {
                ShowCountdown();
            }
        }

        private void ShowCountdown()
        {
            ready = false;
            if (!IsDisposed) countdown.BringToFront();
        }

        internal async void ShowPhoto(string path, CoreWebView2Environment environment)
        {
            photo = path;
            if (backdrop != null) { RefreshPhoto(); return; }
            const string entry = "https://" + Desktop.Host + "/backdrop.html";
            backdrop = new WebView2 { Dock = DockStyle.Fill, TabStop = false, Enabled = false, DefaultBackgroundColor = BackColor };
            Controls.Add(backdrop);
            try
            {
                await backdrop.EnsureCoreWebView2Async(environment);
                if (IsDisposed) return;
                var core = backdrop.CoreWebView2;
                core.Settings.AreDefaultContextMenusEnabled = false;
                core.Settings.AreDevToolsEnabled = false;
                core.Settings.AreHostObjectsAllowed = false;
                core.Settings.IsZoomControlEnabled = false;
                core.SetVirtualHostNameToFolderMapping(Desktop.Host, Path.Combine(Application.StartupPath, "web"), CoreWebView2HostResourceAccessKind.Deny);
                core.NavigationStarting += (sender, args) => args.Cancel = args.Uri != entry;
                core.NavigationCompleted += (sender, args) => {
                    if (!args.IsSuccess || IsDisposed) return;
                    ready = true;
                    backdrop.BringToFront();
                    RefreshPhoto();
                };
                core.ProcessFailed += (sender, args) => ShowCountdown();
                core.Navigate(entry);
            }
            catch (Exception error) when (error is InvalidOperationException || error is System.Runtime.InteropServices.COMException || error is OperationCanceledException)
            {
                ShowCountdown();
            }
        }
    }

    internal sealed class Banner : Overlay
    {
        private readonly Button action;
        private readonly Timer animation = new Timer { Interval = 16 };
        private Font actionFont;
        private string heading, detail, iconKind = "bell";
        private bool reminder;
        private long startedAt, expires;
        private Action pressed;
        public bool IsReminder => reminder && Visible;

        internal Banner()
        {
            action = new Button { FlatStyle = FlatStyle.Flat, ForeColor = Color.White, BackColor = Color.FromArgb(44, 48, 56), Cursor = Cursors.Hand };
            action.FlatAppearance.BorderSize = 0;
            action.Click += (sender, args) => { Hide(); pressed?.Invoke(); };
            Controls.Add(action);
            animation.Tick += (sender, args) => {
                Invalidate();
                if (Program.Now - startedAt >= 2850) animation.Enabled = false;
            };
            VisibleChanged += (sender, args) => animation.Enabled = Visible && reminder && SystemInformation.IsMenuAnimationEnabled && Program.Now - startedAt < 2850;
            FormClosing += (sender, args) => { if (args.CloseReason == CloseReason.UserClosing) { args.Cancel = true; Hide(); } };
        }

        private static string ResolveKind(string explicitKind, string text)
        {
            if (explicitKind == "water" || explicitKind == "stand" || explicitKind == "eye" || explicitKind == "bell") return explicitKind;
            var lower = (text ?? "").ToLowerInvariant();
            if (lower.Contains("水") || lower.Contains("饮") || lower.Contains("茶") || lower.Contains("咖啡") || lower.Contains("water") || lower.Contains("drink")) return "water";
            if (lower.Contains("站") || lower.Contains("起") || lower.Contains("走") || lower.Contains("伸") || lower.Contains("腰") || lower.Contains("背") || lower.Contains("活动") || lower.Contains("stand") || lower.Contains("stretch")) return "stand";
            if (lower.Contains("眼") || lower.Contains("眺") || lower.Contains("眨") || lower.Contains("目") || lower.Contains("视") || lower.Contains("eye") || lower.Contains("blink")) return "eye";
            return "bell";
        }

        private static bool LightTheme()
        {
            try
            {
                using (var key = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"))
                    return key != null && Equals(key.GetValue("AppsUseLightTheme"), 1);
            }
            catch { return false; }
        }

        internal void Present(string title, string subtitle, string button, int lifetime, Action click, string icon = null)
        {
            bool isReminder = lifetime > 0;
            bool refresh = !Visible || reminder != isReminder;
            heading = title;
            detail = subtitle;
            reminder = isReminder;
            iconKind = ResolveKind(icon, title);
            startedAt = Program.Now;
            expires = startedAt + lifetime;
            pressed = click;
            if (isReminder)
            {
                bool light = LightTheme();
                action.Text = "✓";
                action.ForeColor = light ? Color.FromArgb(20, 22, 26) : Color.FromArgb(250, 249, 246);
                action.BackColor = light ? Color.FromArgb(245, 246, 249) : Color.FromArgb(30, 32, 38);
                BackColor = light ? Color.FromArgb(248, 249, 252) : Color.FromArgb(18, 20, 24);
                ForeColor = light ? Color.FromArgb(18, 20, 24) : Color.FromArgb(250, 249, 246);
            }
            else
            {
                action.Text = button;
                action.ForeColor = Color.White;
                action.BackColor = Color.FromArgb(51, 63, 84);
                BackColor = Color.FromArgb(20, 25, 39);
                ForeColor = Color.White;
            }
            if (refresh || isReminder)
            {
                var area = Screen.FromPoint(Cursor.Position).WorkingArea;
                Location = new Point(area.Right - 368, isReminder ? area.Top + 16 : area.Bottom - 130);
                float scale = Desktop.ScaleAt(Handle);
                if (isReminder)
                {
                    int w = (int)(318 * scale), h = (int)(62 * scale);
                    Size = new Size(w, h);
                    Location = new Point(area.Right - Width - (int)(20 * scale), area.Top + (int)(16 * scale));
                    Round(h / 2);
                    int orb = (int)(44 * scale);
                    action.Bounds = new Rectangle(Width - orb - (int)(9 * scale), (Height - orb) / 2, orb, orb);
                    using (var circle = new GraphicsPath())
                    {
                        circle.AddEllipse(0, 0, orb, orb);
                        var old = action.Region;
                        action.Region = new Region(circle);
                        old?.Dispose();
                    }
                    actionFont?.Dispose();
                    actionFont = new Font("Segoe UI Symbol", 14 * scale, FontStyle.Regular, GraphicsUnit.Pixel);
                    action.Font = actionFont;
                }
                else
                {
                    Size = new Size((int)(356 * scale), (int)(80 * scale));
                    Location = new Point(area.Right - Width - 16, area.Bottom - Height - 16);
                    Round((int)(18 * scale));
                    int wide = (int)(127 * scale);
                    action.Bounds = new Rectangle(Width - wide - (int)(14 * scale), (int)(21 * scale), wide, (int)(35 * scale));
                    using (var shape = Rounded(action.ClientRectangle, (int)(11 * scale)))
                    {
                        var old = action.Region;
                        action.Region = new Region(shape);
                        old?.Dispose();
                    }
                    actionFont?.Dispose();
                    actionFont = new Font("Microsoft YaHei UI", 12 * scale, FontStyle.Regular, GraphicsUnit.Pixel);
                    action.Font = actionFont;
                }
                Show();
                animation.Enabled = reminder && SystemInformation.IsMenuAnimationEnabled;
            }
            Invalidate();
        }

        internal void Expire() { if (IsReminder && Program.Now >= expires) Hide(); }

        private static double Clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
        private static double Lerp(double a, double b, double t) => a + (b - a) * t;
        private static double Smooth(double e0, double e1, double x) { double t = Clamp01((x - e0) / (e1 - e0)); return t * t * (3 - 2 * t); }
        private static double EaseInOut(double t) => t < 0.5 ? 4 * t * t * t : 1 - Math.Pow(-2 * t + 2, 3) / 2;

        private void DrawGlyph(Graphics g, float x, float y, float size, Color ink, double ms, bool reduced)
        {
            var state = g.Save();
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TranslateTransform(x, y);
            g.ScaleTransform(size / 28f, size / 28f);

            if (iconKind == "water")
            {
                double yEmpty = 23.6, yCalm = 13.0, lvl = yCalm, env = 0, phase = 0;
                if (!reduced)
                {
                    double t = Math.Max(0, ms - 380);
                    double rise = 1 - Math.Pow(1 - Clamp01(t / 1260), 2.35);
                    lvl = Lerp(yEmpty, yCalm, rise);
                    double damp = t <= 1180 ? 1 : Math.Exp(-3.4 * ((t - 1180) / 1000));
                    env = Smooth(0, 200, t) * damp * (1 - Smooth(2080, 2320, t));
                    phase = (t / 1000) * Math.PI * 3.85;
                }
                float tilt = (float)(Math.Sin(phase) * 2.65 * env);
                float crest = (float)(Math.Cos(phase * 1.32 + 0.55) * 1.65 * env);
                float fy = (float)lvl, yL = fy + tilt, yM = fy - crest * 0.48f, yR = fy - tilt;
                using (var drop = new GraphicsPath())
                {
                    drop.AddBezier(14f, 2.6f, 14.6f, 4.2f, 21.8f, 11.6f, 21.8f, 17f);
                    drop.AddArc(6.2f, 9.2f, 15.6f, 15.6f, 0f, 180f);
                    drop.AddBezier(6.2f, 17f, 6.2f, 11.6f, 13.4f, 4.2f, 14f, 2.6f);
                    drop.CloseFigure();
                    var clip = g.Save();
                    g.SetClip(drop);
                    using (var fill = new GraphicsPath())
                    using (var brush = new SolidBrush(Color.FromArgb(230, ink)))
                    using (var rimPen = new Pen(Color.FromArgb(242, ink), 1.15f))
                    {
                        fill.AddBezier(4f, yL, 8.4f, yL - crest * 1.15f, 11.2f, yM + crest * 0.65f, 14f, yM);
                        fill.AddBezier(14f, yM, 16.8f, yM - crest * 0.65f, 19.6f, yR + crest * 1.15f, 24f, yR);
                        fill.AddLine(24f, 27.5f, 4f, 27.5f);
                        fill.CloseFigure();
                        g.FillPath(brush, fill);
                        g.DrawBezier(rimPen, 4f, yL, 8.4f, yL - crest * 1.15f, 11.2f, yM + crest * 0.65f, 14f, yM);
                        g.DrawBezier(rimPen, 14f, yM, 16.8f, yM - crest * 0.65f, 19.6f, yR + crest * 1.15f, 24f, yR);
                    }
                    g.Restore(clip);
                    using (var pen = new Pen(Color.FromArgb(240, ink), 1.75f) { LineJoin = LineJoin.Round }) g.DrawPath(pen, drop);
                }
            }
            else if (iconKind == "stand")
            {
                double standP = 1, raiseP = 1, raiseFore = 1, lowerP = 1, lowerFore = 1, breath = 0;
                if (!reduced)
                {
                    double t = Math.Max(0, ms - 380);
                    standP = EaseInOut(Clamp01(t / 700));
                    raiseP = EaseInOut(Clamp01((t - 520) / 760));
                    raiseFore = EaseInOut(Clamp01((t - 600) / 780));
                    lowerP = EaseInOut(Clamp01((t - 1460) / 680));
                    lowerFore = EaseInOut(Clamp01((t - 1530) / 700));
                    breath = Math.Sin(Clamp01((t - 1200) / 380) * Math.PI);
                }
                double cx = 14, footY = 24.8, lift = raiseP * (1 - lowerP);
                double footDx = Lerp(2.85, 2.35, standP), hipY = Lerp(19.75, 16.5, standP) - lift * 0.35 - breath * 0.16;
                double hipDx = Lerp(1.58, 1.48, standP), kneeDx = Lerp(3.85, 2.02, standP), kneeY = Lerp(21.35, 20.65, standP);
                double torsoH = Lerp(5.15, 6.2, standP) + lift * 0.48 + breath * 0.18, shY = hipY - torsoH, shDx = Lerp(2.55, 2.65, standP);
                double headY = shY - Lerp(3.4, 3.68, standP);
                double t1 = Lerp(Lerp(Lerp(46, 22, standP), 145, raiseP), 18, lowerP) * Math.PI / 180;
                double t2 = Lerp(Lerp(Lerp(24, 8, standP), 192, raiseFore), 6, lowerFore) * Math.PI / 180;
                double rShX = cx + shDx, rElbX = rShX + 3.85 * Math.Sin(t1), rElbY = shY + 3.85 * Math.Cos(t1);
                double rWriX = rElbX + 3.75 * Math.Sin(t2), rWriY = rElbY + 3.75 * Math.Cos(t2);
                using (var brush = new SolidBrush(ink))
                using (var legPen = new Pen(ink, 2.05f) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round })
                using (var armPen = new Pen(ink, 1.9f) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round })
                {
                    g.FillEllipse(brush, (float)(cx - 2.25), (float)(headY - 2.25), 4.5f, 4.5f);
                    var torso = new[] { new PointF((float)(cx - shDx), (float)shY), new PointF((float)rShX, (float)shY), new PointF((float)(cx + hipDx), (float)hipY), new PointF((float)(cx - hipDx), (float)hipY) };
                    g.FillPolygon(brush, torso);
                    g.DrawLines(legPen, new[] { new PointF((float)(cx - hipDx), (float)hipY), new PointF((float)(cx - kneeDx), (float)kneeY), new PointF((float)(cx - footDx), (float)footY) });
                    g.DrawLines(legPen, new[] { new PointF((float)(cx + hipDx), (float)hipY), new PointF((float)(cx + kneeDx), (float)kneeY), new PointF((float)(cx + footDx), (float)footY) });
                    g.DrawLines(armPen, new[] { new PointF((float)rShX, (float)shY), new PointF((float)rElbX, (float)rElbY), new PointF((float)rWriX, (float)rWriY) });
                    g.DrawLines(armPen, new[] { new PointF((float)(2 * cx - rShX), (float)shY), new PointF((float)(2 * cx - rElbX), (float)rElbY), new PointF((float)(2 * cx - rWriX), (float)rWriY) });
                }
            }
            else if (iconKind == "eye")
            {
                double b1 = reduced ? 0 : Math.Sin(Clamp01((ms - 420) / 560) * Math.PI);
                double b2 = reduced ? 0 : Math.Sin(Clamp01((ms - 1650) / 480) * Math.PI) * 0.85;
                double blink = Math.Max(b1, b2);
                float topY = (float)(6.2 + 9.2 * blink), botY = (float)(21.8 - 5.8 * blink);
                using (var pen = new Pen(ink, 1.75f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
                using (var brush = new SolidBrush(ink))
                {
                    g.DrawBezier(pen, 3.5f, 14f, 10f, topY, 18f, topY, 24.5f, 14f);
                    g.DrawBezier(pen, 3.5f, 14f, 10f, botY, 18f, botY, 24.5f, 14f);
                    float r = (float)(2.9 * Math.Max(0, 1 - blink * 1.35));
                    if (r > 0.1f) g.FillEllipse(brush, 14f - r, 14f - r, r * 2, r * 2);
                }
            }
            else
            {
                using (var pen = new Pen(ink, 1.75f) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round })
                {
                    g.DrawArc(pen, 8.2f, 5.6f, 11.6f, 11.6f, 180, 180);
                    g.DrawLines(pen, new[] { new PointF(8.2f, 11.4f), new PointF(8.2f, 15.6f), new PointF(6.2f, 19.6f), new PointF(21.8f, 19.6f), new PointF(19.8f, 15.6f), new PointF(19.8f, 11.4f) });
                    g.DrawArc(pen, 11.6f, 20.6f, 4.8f, 3.2f, 0, 180);
                }
            }
            g.Restore(state);
        }

        protected override void OnPaint(PaintEventArgs args)
        {
            base.OnPaint(args);
            var graphics = args.Graphics;
            var flags = TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine;
            if (reminder)
            {
                float scale = Height / 62f;
                bool light = LightTheme();
                using (var bg = new LinearGradientBrush(ClientRectangle, light ? Color.FromArgb(254, 255, 255) : Color.FromArgb(28, 30, 36), BackColor, 90f))
                using (var border = new Pen(light ? Color.FromArgb(30, 18, 20, 24) : Color.FromArgb(72, 255, 255, 255), 1f))
                using (var bold = new Font("Microsoft YaHei UI", 14.5f * scale, FontStyle.Bold, GraphicsUnit.Pixel))
                using (var small = new Font("Microsoft YaHei UI", 11 * scale, GraphicsUnit.Pixel))
                {
                    graphics.FillRectangle(bg, ClientRectangle);
                    graphics.SmoothingMode = SmoothingMode.AntiAlias;
                    using (var shape = Rounded(new Rectangle(0, 0, Width - 1, Height - 1), (Height - 1) / 2))
                        graphics.DrawPath(border, shape);
                    DrawGlyph(graphics, 17 * scale, (Height - 28 * scale) / 2, 28 * scale, ForeColor, Program.Now - startedAt, !SystemInformation.IsMenuAnimationEnabled);
                    int textX = (int)(55 * scale), textW = Math.Max(40, action.Left - textX - (int)(10 * scale));
                    TextRenderer.DrawText(graphics, heading, bold, new Rectangle(textX, (int)(10 * scale), textW, (int)(24 * scale)), ForeColor, flags);
                    TextRenderer.DrawText(graphics, detail, small, new Rectangle(textX, (int)(34 * scale), textW, (int)(18 * scale)), light ? Color.FromArgb(120, 18, 20, 24) : Color.FromArgb(148, 250, 249, 246), flags);
                }
                return;
            }
            float nScale = Width / 356f;
            int left = (int)(18 * nScale);
            using (var bold = new Font("Microsoft YaHei UI", 15 * nScale, FontStyle.Bold, GraphicsUnit.Pixel))
            using (var small = new Font("Microsoft YaHei UI", 12 * nScale, GraphicsUnit.Pixel))
            using (var background = new LinearGradientBrush(ClientRectangle, Color.FromArgb(35, 43, 64), BackColor, 28f))
            {
                graphics.FillRectangle(background, ClientRectangle);
                TextRenderer.DrawText(graphics, heading, bold, new Rectangle(left, (int)(13 * nScale), action.Left - left * 2, (int)(27 * nScale)), ForeColor, flags);
                TextRenderer.DrawText(graphics, detail, small, new Rectangle(left, (int)(41 * nScale), action.Left - left * 2, (int)(23 * nScale)), Color.FromArgb(191, 211, 235), flags);
            }
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) { animation.Dispose(); actionFont?.Dispose(); }
            base.Dispose(disposing);
        }
    }
}
