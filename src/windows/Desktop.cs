using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using Microsoft.Win32;

namespace Interlude
{
    internal sealed partial class Desktop : Overlay
    {
        internal const string Host = "interlude.example";
        private const string Entry = "https://" + Host + "/index.html";
        private const int PowerBroadcast = 0x0218, PowerSettingChange = 0x8013;
        private static readonly Guid SessionDisplayStatus = new Guid("2B84C20E-AD23-4DDF-93DB-05FFBD7EFCA5");
        [DllImport("user32.dll")] private static extern IntPtr RegisterPowerSettingNotification(IntPtr window, ref Guid setting, uint flags);
        [DllImport("user32.dll")] private static extern bool UnregisterPowerSettingNotification(IntPtr registration);
        [DllImport("user32.dll")] private static extern uint GetDpiForWindow(IntPtr window);
        internal static float ScaleAt(IntPtr window) => Math.Max(1f, GetDpiForWindow(window) / 96f);
        private readonly WebView2 web = new WebView2 { Dock = DockStyle.Fill, DefaultBackgroundColor = Color.FromArgb(24, 29, 42) };
        private readonly NotifyIcon tray = new NotifyIcon();
        private readonly ContextMenuStrip menu = new ContextMenuStrip();
        private readonly Timer clock = new Timer { Interval = 250 };
        private readonly Banner banner = new Banner();
        private readonly List<Curtain> curtains = new List<Curtain>();
        private string[] landscapes = Array.Empty<string>();
        private readonly JavaScriptSerializer json = new JavaScriptSerializer();
        private readonly Updates updates;
        private readonly bool background;
        private Activity activity = new Activity();
        private MessageData plan;
        private bool locked, compact, paused, restorePanel, probing, suspended, sessionLocked, mirrored, exiting;
        private long lastPulse, nextProbe, nextWake, nextUpdate;
        private uint? waitingSince, resumedAt;
        private IntPtr displayNotification;
        private bool displayOff;
        private bool Sleeping => suspended || sessionLocked || displayOff;
        private string reason = "", meeting = "", signalled = "", display, counter;

        private sealed class MessageData
        {
            public string command { get; set; }
            public long deadline { get; set; }
            public long reminderAt { get; set; }
            public long meetingUntil { get; set; }
            public bool outside { get; set; }
            public bool manualHold { get; set; }
            public int notice { get; set; }
            public int snooze { get; set; }
            public int nextFocus { get; set; }
            public string lesson { get; set; }
            public bool detectMeetings { get; set; }
            public int idleMinutes { get; set; }
            public bool enabled { get; set; }
            public int left { get; set; }
            public bool paused { get; set; }
            public bool compact { get; set; }
            public string[] photos { get; set; }
            public string text { get; set; }
            public string icon { get; set; }
            public int minutes { get; set; }
            public int volume { get; set; }
            public bool preview { get; set; }
        }

        protected override bool ShowWithoutActivation => compact || (background && plan == null);

        internal Desktop(bool startHidden)
        {
            background = startHidden;
            updates = new Updates(Program.Data, SyncUpdates);
            Icon = new Icon(Path.Combine(Application.StartupPath, "Interlude.ico"));
            Controls.Add(web);
            SetPanelBounds();
            if (background) Location = new Point(-20000, -20000);
            tray.Icon = Icon;
            tray.Text = "间奏 · Interlude";
            tray.ContextMenuStrip = menu;
            tray.MouseClick += (sender, args) => {
                if (args.Button != MouseButtons.Left) return;
                if (locked || !Visible) ShowPanel(); else HidePanel();
            };
            menu.Opening += (sender, args) => { BuildMenu(); args.Cancel = false; };
            tray.Visible = !Program.Verify;
            clock.Tick += (sender, args) => Pulse();
            Deactivate += (sender, args) => { if (plan != null && !locked && !Program.Verify) HidePanel(); };
            Shown += async (sender, args) => {
                try { await Initialize(); }
                catch (Exception error) { Program.Error(error); }
            };
        }

        private async Task Initialize()
        {
            var options = new CoreWebView2EnvironmentOptions("--autoplay-policy=no-user-gesture-required");
            var environment = await CoreWebView2Environment.CreateAsync(null, Path.Combine(Program.Data, "WebView"), options);
            await web.EnsureCoreWebView2Async(environment);
            var core = web.CoreWebView2;
            core.Settings.AreDefaultContextMenusEnabled = false;
            core.Settings.AreDevToolsEnabled = false;
            core.Settings.AreBrowserAcceleratorKeysEnabled = false;
            core.Settings.AreHostObjectsAllowed = false;
            core.Settings.IsZoomControlEnabled = false;
            core.Settings.IsStatusBarEnabled = false;
            core.SetVirtualHostNameToFolderMapping(Host, Path.Combine(Application.StartupPath, "web"), CoreWebView2HostResourceAccessKind.Deny);
            core.NavigationStarting += (sender, args) => args.Cancel = args.Uri != Entry;
            core.NewWindowRequested += (sender, args) => args.Handled = true;
            core.PermissionRequested += (sender, args) => args.State = CoreWebView2PermissionState.Deny;
            core.DownloadStarting += (sender, args) => args.Cancel = true;
            core.WebMessageReceived += (sender, args) => {
                if (args.Source != Entry || exiting) return;
                var data = json.Deserialize<MessageData>(args.WebMessageAsJson);
                if (data != null) Receive(data);
            };
            core.ProcessFailed += (sender, args) => {
                if (exiting || (args.ProcessFailedKind != CoreWebView2ProcessFailedKind.BrowserProcessExited && args.ProcessFailedKind != CoreWebView2ProcessFailedKind.RenderProcessExited)) return;
                Uncover(false);
                Program.Error(new InvalidOperationException("训练界面已关闭，请重新打开间奏。"));
            };
            if (!Program.Verify)
            {
                SystemEvents.PowerModeChanged += PowerChanged;
                SystemEvents.SessionSwitch += SessionChanged;
                SystemEvents.DisplaySettingsChanged += ScreensChanged;
            }
            core.Navigate(Entry);
            if (Program.Verify) await VerifyDesktop();
        }

        private void Script(string script)
        {
            if (!exiting && web.CoreWebView2 != null) _ = web.CoreWebView2.ExecuteScriptAsync(script);
        }

        private void SyncUpdates() { Script("setUpdateState(" + json.Serialize(updates.Current) + ")"); }
        private void SyncStartup() { Script("updateLoginItem('" + (Program.Startup ? "on" : "off") + "')"); }

        private void ToggleStartup(bool enabled)
        {
            try { Program.Startup = enabled; }
            catch (Exception error) when (error is UnauthorizedAccessException || error is IOException || error is System.Security.SecurityException)
            { MessageBox.Show("无法更改启动项，请检查系统权限。", "间奏"); }
            SyncStartup();
        }

        private void BuildMenu()
        {
            while (menu.Items.Count > 0)
            {
                var item = menu.Items[0];
                menu.Items.RemoveAt(0);
                item.Dispose();
            }
            menu.Items.Add("间奏 · " + Program.Version, null, (sender, args) => ShowPanel());
            menu.Items.Add(new ToolStripSeparator());
            if (locked) menu.Items.Add(waitingSince.HasValue ? "返回桌面" : "结束休息", null, (sender, args) => Dismiss());
            else if (plan != null)
            {
                menu.Items.Add("立即休息", null, (sender, args) => Script("act('start')")).Enabled = reason == "" && !mirrored;
                menu.Items.Add(plan.manualHold ? "继续专注" : "暂停专注", null, (sender, args) => Script("act('hold')"));
                menu.Items.Add(new ToolStripSeparator());
                menu.Items.Add(new ToolStripMenuItem("开机自启", null, (sender, args) => ToggleStartup(!Program.Startup)) { Checked = Program.Startup });
                if (updates.Current.available != "") menu.Items.Add("查看新版 " + updates.Current.available, null, (sender, args) => updates.OpenRelease());
                menu.Items.Add("检查更新…", null, (sender, args) => { ShowPanel(); Script("showUpdates()"); updates.Check(); });
                menu.Items.Add(new ToolStripMenuItem("自动检查并安装更新", null, (sender, args) => updates.SetAutomatic(!updates.Current.automatic)) { Checked = updates.Current.automatic });
            }
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("退出间奏", null, (sender, args) => Quit());
        }

        private void SetPanelBounds()
        {
            var area = Screen.FromPoint(Cursor.Position).WorkingArea;
            Location = new Point(area.Right - 380, area.Bottom - 500);
            float scale = ScaleAt(Handle);
            Size = new Size(Math.Min(area.Width, (int)Math.Ceiling(356 * scale)), Math.Min(area.Height, (int)Math.Ceiling(468 * scale)));
            Location = new Point(Math.Max(area.Left, area.Right - Width - 12), Math.Max(area.Top, area.Bottom - Height - 12));
            Round((int)(18 * scale));
        }

        private void ShowPanel()
        {
            if (!locked) { SetPanelBounds(); SyncStartup(); }
            Show();
            Activate();
            web.Focus();
        }

        private void HidePanel()
        {
            if (locked || exiting || !Visible) return;
            Hide();
            Script("closePanel()");
        }

        private void Receive(MessageData data)
        {
            switch (data.command)
            {
                case "schedule":
                    bool first = plan == null;
                    plan = data;
                    if (!data.detectMeetings) { activity = new Activity(); meeting = ""; }
                    if (data.reminderAt == 0 && banner.IsReminder) banner.Hide();
                    if (first)
                    {
                        SyncUpdates();
                        SyncStartup();
                        if (background) HidePanel();
                        if (!Program.Verify) { clock.Start(); Pulse(); }
                    }
                    break;
                case "lock":
                    if (mirrored || reason != "") { Script("if(session)finish('skip')"); break; }
                    if (locked) break;
                    restorePanel = Visible;
                    locked = true;
                    compact = data.compact;
                    paused = false;
                    lastPulse = Program.Now;
                    banner.Hide();
                    display = Screen.FromPoint(Cursor.Position).DeviceName;
                    counter = "间奏 · 休息中";
                    LayoutScreens();
                    break;
                case "windowMode":
                    if (!locked || compact == data.compact) break;
                    compact = data.compact;
                    LayoutScreens();
                    break;
                case "scenery":
                    if (!locked || data.photos == null) break;
                    landscapes = data.photos;
                    ShowLandscapes();
                    break;
                case "awaitInput":
                    if (!locked || waitingSince.HasValue) break;
                    waitingSince = unchecked((uint)Environment.TickCount);
                    counter = "休息结束 · 移动鼠标或按任意键返回";
                    foreach (var cover in curtains) cover.Display(counter);
                    break;
                case "tick":
                    if (!locked || waitingSince.HasValue) break;
                    lastPulse = Program.Now;
                    paused = data.paused;
                    counter = paused ? "已暂停" : string.Format("间奏 · {0:00}:{1:00}", data.left / 60, data.left % 60);
                    foreach (var cover in curtains) cover.Display(counter);
                    break;
                case "unlock": Uncover(restorePanel); break;
                case "closePanel": HidePanel(); break;
                case "quit": Quit(); break;
                case "reminder":
                    if (locked || reason != "" || mirrored) break;
                    banner.Present(data.text, (data.preview ? "预览 · " : "") + "每 " + data.minutes + " 分钟", "知道了", data.preview ? 4000 : 12000, null, data.icon);
                    if (data.volume > 0 && !Program.Verify) Script("playReminderTone(" + Math.Min(data.volume, 100) + ")");
                    break;
                case "setLoginItem": if (!locked) ToggleStartup(data.enabled); break;
                case "checkUpdates": if (!locked && !Program.Verify) updates.Check(); break;
                case "setAutomaticChecks": if (!locked && !Program.Verify) updates.SetAutomatic(data.enabled); break;
                case "openRelease": if (!locked && !Program.Verify) updates.OpenRelease(); break;
            }
        }

        private static Rectangle CompactBounds(Rectangle area, float scale)
        {
            int width = Math.Min(area.Width, (int)Math.Ceiling(320 * scale));
            int height = Math.Min(area.Height, (int)Math.Ceiling(352 * scale));
            int margin = (int)Math.Ceiling(16 * scale);
            return new Rectangle(Math.Max(area.Left, area.Right - width - margin), Math.Max(area.Top, area.Bottom - height - margin), width, height);
        }

        private void LayoutScreens()
        {
            ClearScreens();
            var screens = Screen.AllScreens;
            var primary = screens.FirstOrDefault(screen => screen.DeviceName == display) ?? Screen.FromPoint(Cursor.Position);
            display = primary.DeviceName;
            if (compact)
            {
                var area = primary.WorkingArea;
                if (Screen.FromHandle(Handle).DeviceName != display) Bounds = CompactBounds(area, 1f);
                float scale = ScaleAt(Handle);
                Bounds = CompactBounds(area, scale);
                Round((int)(17 * scale));
                if (!Visible) Show();
                return;
            }
            Round(0);
            Bounds = primary.Bounds;
            foreach (var other in screens.Where(screen => screen.DeviceName != display))
            {
                var cover = new Curtain(other.Bounds, Dismiss);
                curtains.Add(cover);
                cover.Display(counter);
                cover.Show();
            }
            ShowLandscapes();
            ShowPanel();
        }

        private void ShowLandscapes()
        {
            for (int index = 0; index < curtains.Count && index + 1 < landscapes.Length; index++)
                curtains[index].ShowPhoto(landscapes[index + 1], web.CoreWebView2.Environment);
        }

        private void ClearScreens()
        {
            foreach (var cover in curtains) cover.Dispose();
            curtains.Clear();
        }

        private void Uncover(bool show)
        {
            if (!locked) return;
            if (compact && !ContainsFocus) show = false;
            compact = false;
            locked = false;
            waitingSince = null;
            resumedAt = null;
            landscapes = Array.Empty<string>();
            ClearScreens();
            Hide();
            SetPanelBounds();
            if (show && !exiting) ShowPanel();
        }

        private void Dismiss()
        {
            if (!locked) return;
            Uncover(false);
            Script("if(session)finish('skip')");
        }

        private void ScreensChanged(object sender, EventArgs args)
        {
            Post(() => {
                nextProbe = 0;
                if (Sleeping) return;
                if (locked) LayoutScreens(); else if (Visible) SetPanelBounds();
            });
        }

        protected override void OnHandleCreated(EventArgs args)
        {
            base.OnHandleCreated(args);
            if (Program.Verify) return;
            var setting = SessionDisplayStatus;
            displayNotification = RegisterPowerSettingNotification(Handle, ref setting, 0);
        }

        protected override void OnHandleDestroyed(EventArgs args)
        {
            if (displayNotification != IntPtr.Zero) UnregisterPowerSettingNotification(displayNotification);
            displayNotification = IntPtr.Zero;
            base.OnHandleDestroyed(args);
        }

        protected override void WndProc(ref Message message)
        {
            if (message.Msg == PowerBroadcast && message.WParam == (IntPtr)PowerSettingChange && message.LParam != IntPtr.Zero &&
                Marshal.PtrToStructure<Guid>(message.LParam) == SessionDisplayStatus && Marshal.ReadInt32(message.LParam, 16) == 4)
            {
                bool off = Marshal.ReadInt32(message.LParam, 20) == 0;
                Post(() => {
                    if (off == displayOff) return;
                    displayOff = off;
                    nextProbe = 0;
                    Pulse();
                });
            }
            base.WndProc(ref message);
        }

        private void PowerChanged(object sender, PowerModeChangedEventArgs args)
        {
            if (args.Mode == PowerModes.StatusChange) return;
            Post(() => { suspended = args.Mode == PowerModes.Suspend; nextProbe = 0; Pulse(); });
        }

        private void SessionChanged(object sender, SessionSwitchEventArgs args)
        {
            if (args.Reason != SessionSwitchReason.SessionLock && args.Reason != SessionSwitchReason.SessionUnlock) return;
            Post(() => { sessionLocked = args.Reason == SessionSwitchReason.SessionLock; nextProbe = 0; Pulse(); });
        }

        private void Post(Action action)
        {
            if (!exiting && IsHandleCreated) BeginInvoke(action);
        }

        private async void Probe()
        {
            probing = true;
            var monitor = activity;
            bool detect = plan.detectMeetings;
            try
            {
                bool clone = Activity.Mirroring();
                if (clone != mirrored)
                {
                    mirrored = clone;
                    banner.Hide();
                    if (clone) Uncover(false);
                    Script("projecting(" + (clone ? "true" : "false") + ")");
                }
                if (detect)
                {
                    var signals = await Task.Run(() => Activity.Observe());
                    if (monitor == activity && !exiting) meeting = monitor.Sample(signals, Program.Now);
                }
            }
            finally { probing = false; }
        }

        private void CheckBreak(long now, uint uptime, uint? inactive)
        {
            if (Sleeping || reason == "sleep") return;
            if (waitingSince.HasValue)
            {
                long elapsed = unchecked(uptime - waitingSince.Value);
                if (resumedAt.HasValue) elapsed = Math.Min(elapsed, unchecked(uptime - resumedAt.Value) - 1500L);
                if (inactive < elapsed)
                {
                    Uncover(restorePanel);
                    Script("returnFromRest()");
                }
            }
            else if (!paused && now - lastPulse > 8000) Dismiss();
        }

        private void Pulse()
        {
            if (plan == null || exiting) return;
            long now = Program.Now;
            banner.Expire();
            if (!Sleeping && !probing && now >= nextProbe) { nextProbe = now + 1800; Probe(); }
            uint uptime = unchecked((uint)Environment.TickCount);
            uint? inactive = Activity.IdleMilliseconds();
            string next = Activity.Reason(Sleeping, meeting, plan.idleMinutes, inactive ?? 0, locked);
            if (reason != next || signalled != meeting)
            {
                bool waking = reason == "sleep" && next == "";
                reason = next;
                signalled = meeting;
                banner.Hide();
                if (locked && waking)
                {
                    lastPulse = now;
                    resumedAt = uptime;
                    LayoutScreens();
                }
                else if (reason != "" && reason != "sleep") Uncover(false);
                Script("setActivity(" + json.Serialize(reason) + "," + now + "," + json.Serialize(meeting) + ")");
                return;
            }
            if (Sleeping) return;
            if (!Program.Verify && now >= nextUpdate) { nextUpdate = now + 30000; updates.Schedule(); }
            if (locked)
            {
                tray.Text = counter;
                CheckBreak(now, uptime, inactive);
                return;
            }
            int seconds = (int)Math.Max(0, Math.Ceiling((plan.deadline - now) / 1000.0));
            if (!Program.Verify && !Visible && !mirrored && !probing && reason != "meeting" && !banner.Visible &&
                (plan.deadline == 0 || seconds > plan.notice + 15) && updates.InstallIfReady()) { Quit(); return; }
            string status = mirrored ? "投屏中" : reason == "meeting" ? meeting + "会议中" : reason == "idle" ? "离席中" :
                plan.outside ? "非工作时段" : plan.manualHold ? "已暂停" : string.Format("{0:00}:{1:00}", seconds / 60, seconds % 60);
            tray.Text = "间奏 · " + status + (updates.Current.available != "" ? " · 有新版" : "");
            if (mirrored || reason != "") return;
            if (seconds > 0 && seconds <= plan.notice && !plan.outside)
            {
                long deadline = plan.deadline;
                banner.Present(seconds + (plan.nextFocus > 0 ? " 秒后开始新专注" : " 秒后休息一下"),
                    plan.nextFocus > 0 ? "已达目标 · 下一轮 " + plan.nextFocus + " 分钟" : "间奏 · " + plan.lesson,
                    "拒绝 · 推迟 " + plan.snooze + " 分钟", 0, () => Script("declineNotice(" + deadline + ")"));
            }
            else if (!banner.IsReminder && banner.Visible) banner.Hide();
            if (now >= nextWake)
            {
                nextWake = now + 1000;
                Script("tick(true)");
            }
        }

        private void Quit() { exiting = true; Close(); }

        protected override void OnFormClosing(FormClosingEventArgs args)
        {
            if (args.CloseReason == CloseReason.UserClosing && !exiting)
            {
                args.Cancel = true;
                if (locked) Dismiss(); else HidePanel();
                return;
            }
            exiting = true;
            clock.Stop();
            ClearScreens();
            tray.Visible = false;
            SystemEvents.PowerModeChanged -= PowerChanged;
            SystemEvents.SessionSwitch -= SessionChanged;
            SystemEvents.DisplaySettingsChanged -= ScreensChanged;
            base.OnFormClosing(args);
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) { clock.Dispose(); tray.Dispose(); menu.Dispose(); banner.Dispose(); }
            base.Dispose(disposing);
        }
    }
}
