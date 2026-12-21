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
        private readonly Timer animation = new Timer { Interval = 33 };
        private string heading, detail;
        private bool reminder;
        private long expires;
        private Action pressed;
        public bool IsReminder => reminder && Visible;
        private static readonly PointF[] Wave = {
            new PointF(0,0), new PointF(18,0), new PointF(24,-3), new PointF(30,0), new PointF(42,0),
            new PointF(45,4), new PointF(49,-13), new PointF(54,9), new PointF(58,0), new PointF(68,0),
            new PointF(75,-4), new PointF(82,0), new PointF(104,0)
        };

        internal Banner()
        {
            action = new Button { FlatStyle = FlatStyle.Flat, ForeColor = Color.White, BackColor = Color.FromArgb(51, 63, 84), Cursor = Cursors.Hand };
            action.FlatAppearance.BorderSize = 0;
            action.Click += (sender, args) => { Hide(); pressed?.Invoke(); };
            Controls.Add(action);
            animation.Tick += (sender, args) => Invalidate();
            VisibleChanged += (sender, args) => animation.Enabled = Visible && reminder && SystemInformation.IsMenuAnimationEnabled;
            FormClosing += (sender, args) => { if (args.CloseReason == CloseReason.UserClosing) { args.Cancel = true; Hide(); } };
        }

        internal void Present(string title, string subtitle, string button, int lifetime, Action click)
        {
            bool refresh = !Visible || reminder != (lifetime > 0);
            heading = title;
            detail = subtitle;
            reminder = lifetime > 0;
            expires = Program.Now + lifetime;
            action.Text = button;
            pressed = click;
            if (refresh)
            {
                var area = Screen.FromPoint(Cursor.Position).WorkingArea;
                Location = new Point(area.Right - 368, area.Bottom - 130);
                float scale = Desktop.ScaleAt(Handle);
                Size = new Size((int)(356 * scale), (int)((reminder ? 98 : 80) * scale));
                Location = new Point(area.Right - Width - 16, area.Bottom - Height - 16);
                Round((int)(18 * scale));
                int wide = (int)((reminder ? 80 : 127) * scale);
                action.Bounds = new Rectangle(Width - wide - (int)(14 * scale), (int)(21 * scale), wide, (int)(35 * scale));
                using (var shape = Rounded(action.ClientRectangle, (int)(11 * scale)))
                {
                    var old = action.Region;
                    action.Region = new Region(shape);
                    old?.Dispose();
                }
                Show();
                animation.Enabled = reminder && SystemInformation.IsMenuAnimationEnabled;
            }
            Invalidate();
        }

        internal void Expire() { if (IsReminder && Program.Now >= expires) Hide(); }

        protected override void OnPaint(PaintEventArgs args)
        {
            base.OnPaint(args);
            var graphics = args.Graphics;
            float scale = Width / 356f;
            int left = (int)(18 * scale);
            var flags = TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine;
            using (var bold = new Font("Microsoft YaHei UI", 15 * scale, FontStyle.Bold, GraphicsUnit.Pixel))
            using (var small = new Font("Microsoft YaHei UI", 12 * scale, GraphicsUnit.Pixel))
            using (var background = new LinearGradientBrush(ClientRectangle, Color.FromArgb(35, 43, 64), BackColor, 28f))
            {
                graphics.FillRectangle(background, ClientRectangle);
                TextRenderer.DrawText(graphics, heading, bold, new Rectangle(left, (int)(13 * scale), action.Left - left * 2, (int)(27 * scale)), ForeColor, flags);
                TextRenderer.DrawText(graphics, detail, small, new Rectangle(left, (int)(41 * scale), action.Left - left * 2, (int)(23 * scale)), Color.FromArgb(191, 211, 235), flags);
            }
            if (!reminder) return;
            graphics.SmoothingMode = SmoothingMode.AntiAlias;
            graphics.ScaleTransform(scale, scale);
            graphics.TranslateTransform(22, 81);
            using (var faint = new Pen(Color.FromArgb(115, 90, 197, 255), 1.4f))
            using (var bright = new Pen(Color.FromArgb(108, 255, 227), 2f))
            using (var glow = new Pen(Color.FromArgb(48, 77, 243, 255), 6f))
            {
                float peak = (Program.Now % 3600) / 3600f * 380 - 30;
                for (int segment = 0; segment < 3; segment++)
                {
                    graphics.DrawLines(faint, Wave);
                    graphics.SetClip(new RectangleF(peak - 54, -18, 54, 34));
                    graphics.DrawLines(glow, Wave);
                    graphics.DrawLines(bright, Wave);
                    graphics.ResetClip();
                    graphics.TranslateTransform(104, 0);
                    peak -= 104;
                }
            }
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) animation.Dispose();
            base.Dispose(disposing);
        }
    }
}
