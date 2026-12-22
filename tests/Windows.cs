using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Threading.Tasks;

namespace Interlude
{
    internal sealed partial class Desktop
    {
        internal static void VerifyLogic()
        {
            const long now = 1000000;
            using (var response = new HttpResponseMessage(HttpStatusCode.Forbidden))
            {
                if (Updates.LimitDeadline(response, "", now) != null || Updates.LimitDeadline(response, "secondary rate limit", now) != 0) throw new Exception("403 classification");
                response.Headers.Add("Retry-After", "60");
                if (Updates.LimitDeadline(response, "", now) != 1060000) throw new Exception("Relative deadline");
                response.Headers.Add("X-RateLimit-Remaining", "0");
                response.Headers.Add("X-RateLimit-Reset", "1600");
                if (Updates.LimitDeadline(response, "", now) != 1600000) throw new Exception("Reset deadline");
                response.Headers.Clear();
                response.StatusCode = (HttpStatusCode)429;
                response.Headers.Add("Retry-After", "Thu, 01 Jan 1970 00:30:00 GMT");
                if (Updates.LimitDeadline(response, "", now) != 1800000) throw new Exception("HTTP date");
            }
            var state = new Updates.State { checkedAt = now, outcome = "current" };
            if (state.BlockedUntil(now) != now + 60000 || state.Due(now + 60000) || !state.Due(now + 86400000)) throw new Exception("Check cadence");
            foreach (var minutes in new[] { 5, 10, 20, 40, 60, 60 })
            {
                state.RecordLimit(now, 0);
                long deadline = now + minutes * 60000;
                if (state.Due(deadline - 1) || !state.Due(deadline) || state.BlockedUntil(now) != deadline) throw new Exception("Limit backoff");
            }
            state.RecordLimit(now, now + 7200000);
            if (state.Due(now + 3600000) || !state.Due(now + 7200000)) throw new Exception("Extended limit");
            var serializer = new System.Web.Script.Serialization.JavaScriptSerializer();
            var restored = serializer.Deserialize<Updates.State>(serializer.Serialize(state));
            if (restored.BlockedUntil(now) != now + 7200000 || restored.consecutiveLimits != state.consecutiveLimits) throw new Exception("Persisted rate limit");
            if (!Updates.Trusted(new Uri(Updates.Latest)) || !Updates.Trusted(new Uri("https://github.com/IdleGoethe/Interlude/releases/download/v0.2.2/latest.json")) ||
                !Updates.Trusted(new Uri("https://release-assets.githubusercontent.com/file")) || Updates.Trusted(new Uri("http://release-assets.githubusercontent.com/file")) ||
                Updates.Trusted(new Uri("https://github.com/other/Interlude/releases/download/v0.2.2/latest.json"))) throw new Exception("Release redirect");
            var sample = "{\"tag_name\":\"v0.2.10\",\"draft\":false,\"prerelease\":false,\"assets\":[{\"name\":\"Interlude-0.2.10-Windows-x64.exe\",\"size\":123,\"sha256\":\"HASH\",\"state\":\"uploaded\"},{\"name\":\"SHA256SUMS\",\"size\":120,\"sha256\":\"HASH\",\"state\":\"uploaded\"}]}".Replace("HASH", new string('a', 64));
            if (Updates.Parse(sample) != "0.2.10" || Updates.Parse(sample.Replace("Windows-x64.exe", "Universal.dmg")) != null ||
                Updates.Parse(sample.Replace("uploaded", "starter")) != null || Updates.Parse(sample.Replace("SHA256SUMS", "absent")) != null ||
                Updates.Parse(sample.Replace("false", "true")) != null || Updates.Valid("1.2.3/other")) throw new Exception("Release metadata");
            if (Activity.Reason(false, "", 5, 300000, false) != "idle" || Activity.Reason(false, "", 5, 300000, true) != "" ||
                Activity.Reason(true, "", 5, 0, false) != "sleep" || Activity.Reason(false, "飞书", 5, 300000, false) != "meeting") throw new Exception("Pause priority");
            foreach (var name in new[] { "飞书", "钉钉", "腾讯" })
            {
                var monitor = new Activity();
                var evidence = new Activity.Evidence { output = true, windows = 1 };
                var signals = new Dictionary<string, Activity.Evidence> { [name] = evidence };
                if (monitor.Sample(signals, 10000) != "" || monitor.Sample(signals, 15000) != "") throw new Exception("Chat audio");
                evidence.floating = true;
                if (monitor.Sample(signals, 16000) != "" || monitor.Sample(signals, 20000) != name) throw new Exception("Muted call");
                signals.Clear();
                if (monitor.Sample(signals, 22000) != name || monitor.Sample(signals, 29000) != "") throw new Exception("Call end");
            }
        }

        private async Task Until(Func<bool> condition, string step)
        {
            long limit = Program.Now + 12000;
            while (!condition())
            {
                if (Program.Now >= limit) throw new Exception("Timed out: " + step);
                await Task.Delay(50);
            }
        }

        private async Task VerifyDesktop()
        {
            VerifyLogic();
            await Until(() => plan != null, "WebView2 schedule");
            if (plan.deadline <= Program.Now || plan.notice == 0) throw new Exception("Initial timer");
            BuildMenu();
            if (menu.Items.Count < 6) throw new Exception("Tray menu");
            int menuSize = menu.Items.Count;
            BuildMenu();
            if (menu.Items.Count != menuSize) throw new Exception("Tray menu reopen");
            var core = web.CoreWebView2;
            string check = await core.ExecuteScriptAsync("!!windowsHost && !!byId('loginItem') && document.querySelectorAll('.option').length===5");
            if (check != "true") throw new Exception("Windows bridge");
            await core.ExecuteScriptAsync("prefs.sound=false;showReminder('喝水啦',40);true");
            await Until(() => banner.IsReminder, "reminder");
            await core.ExecuteScriptAsync("act('eye');true");
            await Until(() => locked && counter != "间奏 · 休息中", "curtain");
            if (banner.Visible || curtains.Count != System.Windows.Forms.Screen.AllScreens.Length - 1) throw new Exception("Screen layout");
            await core.ExecuteScriptAsync("act('windowMode');true");
            await Until(() => compact && locked, "switch to corner");
            var area = System.Windows.Forms.Screen.FromHandle(Handle).WorkingArea;
            if (curtains.Count != 0 || Bounds != CompactBounds(area, ScaleAt(Handle)) || !area.Contains(Bounds)) throw new Exception("Corner layout");
            if (CompactBounds(new System.Drawing.Rectangle(-1920, 0, 1920, 1040), 1.5f) != new System.Drawing.Rectangle(-504, 488, 480, 528)) throw new Exception("Scaled corner");
            await core.ExecuteScriptAsync("act('pause');true");
            await Until(() => paused, "pause");
            displayOff = true;
            Pulse();
            if (!locked || !compact || !paused || reason != "sleep") throw new Exception("Display sleep dismissed paused corner");
            lastPulse = Program.Now - 60000;
            displayOff = false;
            nextProbe = long.MaxValue;
            Pulse();
            Pulse();
            if (!locked || !compact || !paused || reason != "" || Program.Now - lastPulse > 8000) throw new Exception("Unlock lost paused corner");
            await core.ExecuteScriptAsync("act('windowMode');true");
            await Until(() => !compact && paused && locked && curtains.Count == System.Windows.Forms.Screen.AllScreens.Length - 1, "restore cover while paused");
            await core.ExecuteScriptAsync("act('resume');session.start-=25000;render();true");
            if (await core.ExecuteScriptAsync("session.completed && !!byId('restClock')") != "true") throw new Exception("Free rest");
            await Until(() => landscapes.Length >= 3, "wallpaper allocation");
            if (new HashSet<string>(landscapes).Count != landscapes.Length) throw new Exception("Duplicate wallpaper");
            using (var screen = new Curtain(new System.Drawing.Rectangle(-20000, -20000, 640, 360), Dismiss))
            {
                screen.Show();
                screen.Display(counter);
                screen.ShowPhoto(landscapes[1], core.Environment);
                var view = screen.Controls.OfType<Microsoft.Web.WebView2.WinForms.WebView2>().Single();
                await Until(() => screen.Controls[0] == view, "secondary wallpaper page");
                await UntilPhoto(view.CoreWebView2, landscapes[1]);
                string previous = landscapes[1];
                await core.ExecuteScriptAsync("act('scenery');true");
                await Until(() => landscapes[1] != previous, "change wallpapers");
                screen.ShowPhoto(landscapes[1], core.Environment);
                await UntilPhoto(view.CoreWebView2, landscapes[1]);
            }
            await core.ExecuteScriptAsync("session.start-=300000;render();true");
            await Until(() => waitingSince.HasValue, "wait for input");
            var previousPlan = plan;
            uint later = unchecked(waitingSince.Value + 60000);
            CheckBreak(lastPulse + 60000, later, 61000);
            CheckBreak(lastPulse + 60000, later, null);
            if (!locked || !counter.Contains("休息结束") || landscapes.Length == 0) throw new Exception("Wallpaper dismissed without new input");
            var photos = landscapes;
            sessionLocked = true;
            Pulse();
            displayOff = true;
            suspended = true;
            Pulse();
            suspended = false;
            Pulse();
            displayOff = false;
            Pulse();
            if (!locked || reason != "sleep" || !waitingSince.HasValue) throw new Exception("Resume dismissed locked wallpaper");
            sessionLocked = false;
            Pulse();
            uint resumed = unchecked((uint)Environment.TickCount);
            CheckBreak(Program.Now, unchecked(resumed + 250), 0);
            CheckBreak(Program.Now, unchecked(resumed + 3000), 2800);
            if (!locked || reason != "" || landscapes != photos || await core.ExecuteScriptAsync("session?.scene==='waiting'") != "true") throw new Exception("Unlock input dismissed wallpaper");
            CheckBreak(Program.Now, unchecked(resumed + 3000), 100);
            await Until(() => !locked && plan != previousPlan && plan.deadline > Program.Now, "focus after new input");
            if (waitingSince.HasValue || landscapes.Length != 0) throw new Exception("Stale wallpaper");
            HidePanel();
            await core.ExecuteScriptAsync("scheduleFocus(8000);home();notify();true");
            await Until(() => plan.deadline - Program.Now < 9000, "hidden timer");
            await core.ExecuteScriptAsync("declineNotice(deadline);true");
            await Until(() => plan.deadline - Program.Now > 270000, "deferral");
            await core.ExecuteScriptAsync("prefs.compact=true;prefs.idleMinutes=0;scheduleFocus(1500);home();notify();true");
            await Until(() => plan.deadline - Program.Now <= 1500 && plan.idleMinutes == 0, "timer armed");
            if (Visible) throw new Exception("Panel should stay hidden");
            nextProbe = long.MaxValue;
            clock.Start();
            await Until(() => banner.Visible && !banner.IsReminder, "hidden notice");
            await Until(() => locked && compact && curtains.Count == 0 && Visible && !banner.Visible, "scheduled corner break");
            await core.ExecuteScriptAsync("act('skip');true");
            await Until(() => !locked && !Visible && plan.deadline > Program.Now, "return to tray");
            clock.Stop();
            ShowPanel();
            await Task.Run(() => Activity.Observe());
            Activity.IdleMilliseconds();
            Activity.Mirroring();
            File.WriteAllText(Program.Report, "PASS: Interlude " + Program.Version + " WebView2, tray reopen, reminder, cover, pause, free rest, display sleep, lock and unlock input, hidden notice, scheduled break, return to tray, snooze, activity and release checks");
            Quit();
        }

        private async Task UntilPhoto(Microsoft.Web.WebView2.Core.CoreWebView2 core, string expected)
        {
            const string source = "document.querySelector('main').previousElementSibling?.getAttribute('src')";
            long limit = Program.Now + 5000;
            while (await core.ExecuteScriptAsync(source) != json.Serialize(expected))
            {
                if (Program.Now >= limit) throw new Exception("Secondary wallpaper did not load: " + expected);
                await Task.Delay(50);
            }
        }
    }
}
