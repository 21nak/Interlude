using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Linq;
using System.Runtime.InteropServices;

namespace Interlude
{
    internal sealed class Activity
    {
        [StructLayout(LayoutKind.Sequential)]
        private struct LastInput { public uint size, time; }
        [StructLayout(LayoutKind.Sequential)]
        private struct Bounds { public int left, top, right, bottom; }
        private delegate bool VisitWindow(IntPtr window, IntPtr parameter);
        [DllImport("user32.dll")] private static extern bool GetLastInputInfo(ref LastInput input);
        [DllImport("user32.dll")] private static extern bool EnumWindows(VisitWindow visitor, IntPtr parameter);
        [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr window);
        [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr window, out Bounds bounds);
        [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr window, out int pid);
        [DllImport("user32.dll")] private static extern int GetWindowLong(IntPtr window, int key);
        [DllImport("user32.dll")] private static extern int GetDisplayConfigBufferSizes(uint flags, out uint paths, out uint modes);
        [DllImport("user32.dll")] private static extern int QueryDisplayConfig(uint flags, ref uint paths, [Out] byte[] pathData, ref uint modes, [Out] byte[] modeData, out uint topology);

        public static uint? IdleMilliseconds()
        {
            var input = new LastInput { size = (uint)Marshal.SizeOf(typeof(LastInput)) };
            if (!GetLastInputInfo(ref input)) return null;
            return unchecked((uint)Environment.TickCount - input.time);
        }

        public static bool Mirroring()
        {
            const uint databaseCurrent = 4;
            if (GetDisplayConfigBufferSizes(databaseCurrent, out uint paths, out uint modes) != 0 || paths < 2) return false;
            return QueryDisplayConfig(databaseCurrent, ref paths, new byte[paths * 72], ref modes, new byte[modes * 64], out uint topology) == 0 && topology == 2;
        }

        internal sealed class Evidence
        {
            public bool input, output, meetingWindow, floating;
            public int windows;
            public bool Active => input || meetingWindow || (output && (floating || windows > 1));
        }

        private static string Client(string process, out bool dedicated)
        {
            dedicated = true;
            switch (process)
            {
                case "dingmeeting": case "dingtalkmeeting": return "钉钉";
                case "video_conference_sdk": case "feishumeeting": case "larkmeeting": return "飞书";
                case "wemeetapp": case "tencentmeeting": return "腾讯";
                case "zoom": case "cpthost": return "Zoom";
            }
            dedicated = false;
            switch (process)
            {
                case "dingtalk": case "dingtalkapp": return "钉钉";
                case "feishu": case "lark": return "飞书";
                case "ms-teams": case "teams": return "Teams";
                default: return null;
            }
        }

        public static Dictionary<string, Evidence> Observe()
        {
            var signals = new Dictionary<string, Evidence>();
            var names = new Dictionary<int, string>();
            Func<int, string> lookup = processId => {
                if (!names.TryGetValue(processId, out string name))
                {
                    try { using (var process = Process.GetProcessById(processId)) name = process.ProcessName.ToLowerInvariant(); }
                    catch (Exception error) when (error is ArgumentException || error is Win32Exception || error is InvalidOperationException ||
                        error is UnauthorizedAccessException || error is System.Security.SecurityException) { name = ""; }
                    names[processId] = name;
                }
                return name;
            };
            Func<string, Evidence> get = client => {
                if (!signals.TryGetValue(client, out Evidence evidence)) signals[client] = evidence = new Evidence();
                return evidence;
            };
            foreach (bool input in new[] { true, false })
            {
                AudioSessions.Visit(input, processId => {
                    string client = Client(lookup(processId), out bool dedicated);
                    if (client == null) return;
                    var signal = get(client);
                    if (input) signal.input = true;
                    else { signal.output = true; signal.meetingWindow |= dedicated; }
                });
            }
            EnumWindows((window, parameter) => {
                if (!IsWindowVisible(window) || !GetWindowRect(window, out Bounds rect)) return true;
                int width = rect.right - rect.left, height = rect.bottom - rect.top;
                if (width < 180 || height < 100) return true;
                GetWindowThreadProcessId(window, out int pid);
                string client = Client(lookup(pid), out bool dedicated);
                if (client == null) return true;
                var evidence = get(client);
                bool floating = (GetWindowLong(window, -20) & 8) != 0 && width <= 900 && height <= 620;
                evidence.floating |= floating;
                if (width >= 460 && height >= 280) evidence.windows++;
                if (dedicated && (client == "钉钉" || client == "飞书") && (floating || width >= 460 && height >= 280)) evidence.meetingWindow = true;
                return true;
            }, IntPtr.Zero);
            return signals;
        }

        private string candidate = "", active = "";
        private long since, confirmed;
        public string Sample(Dictionary<string, Evidence> signals, long now)
        {
            string client = signals.Where(pair => pair.Value.Active).OrderByDescending(pair => pair.Value.input).Select(pair => pair.Key).FirstOrDefault() ?? "";
            if (client != candidate) { since = now; candidate = client; }
            if (client != "" && (signals[client].input || now - since >= 3500)) { confirmed = now; active = client; }
            if (now < confirmed || now - confirmed >= 8000) active = "";
            return active;
        }

        internal static string Reason(bool suspended, string meeting, int minutes, uint idle, bool training)
        {
            if (suspended) return "sleep";
            if (meeting != "") return "meeting";
            return !training && minutes > 0 && idle >= minutes * 60000 ? "idle" : "";
        }
    }
}
