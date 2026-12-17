using System;
using System.Collections.Generic;
using System.IO;
using System.Threading.Tasks;

namespace Interlude
{
    internal sealed partial class Desktop
    {
        internal static void VerifyLogic()
        {
            const string sample = "{\"tag_name\":\"v0.2.10\",\"draft\":false,\"prerelease\":false,\"assets\":[{\"name\":\"Interlude-0.2.10-Windows-x64.exe\",\"size\":123,\"state\":\"uploaded\"},{\"name\":\"SHA256SUMS\",\"size\":120,\"state\":\"uploaded\"}]}";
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
            await core.ExecuteScriptAsync("act('pause');true");
            await Until(() => paused, "pause");
            await core.ExecuteScriptAsync("act('resume');session.start-=25000;render();true");
            if (await core.ExecuteScriptAsync("session.completed && !!byId('restClock')") != "true") throw new Exception("Free rest");
            await core.ExecuteScriptAsync("act('skip');true");
            await Until(() => !locked, "unlock");
            HidePanel();
            await core.ExecuteScriptAsync("scheduleFocus(8000);home();notify();true");
            await Until(() => plan.deadline - Program.Now < 9000, "hidden timer");
            await core.ExecuteScriptAsync("declineNotice(deadline);true");
            await Until(() => plan.deadline - Program.Now > 270000, "deferral");
            await core.ExecuteScriptAsync("prefs.idleMinutes=0;scheduleFocus(1500);home();notify();true");
            await Until(() => plan.deadline - Program.Now <= 1500 && plan.idleMinutes == 0, "timer armed");
            if (Visible) throw new Exception("Panel should stay hidden");
            nextProbe = long.MaxValue;
            clock.Start();
            await Until(() => banner.Visible && !banner.IsReminder, "hidden notice");
            await Until(() => locked && Visible && !banner.Visible, "scheduled break");
            await core.ExecuteScriptAsync("act('skip');true");
            await Until(() => !locked && !Visible && plan.deadline > Program.Now, "return to tray");
            clock.Stop();
            ShowPanel();
            await Task.Run(() => Activity.Observe());
            Activity.IdleMilliseconds();
            Activity.Mirroring();
            File.WriteAllText(Program.Report, "PASS: Interlude " + Program.Version + " WebView2, tray reopen, reminder, cover, pause, free rest, hidden notice, scheduled break, return to tray, snooze, activity and release checks");
            Quit();
        }
    }
}
