using System;
using System.Diagnostics;
using System.IO;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;
using Microsoft.Web.WebView2.Core;

[assembly: System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.8")]

namespace Interlude
{
    internal static class Program
    {
        internal static readonly string Version = typeof(Program).Assembly.GetName().Version.ToString(3);
        internal static long Now => DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        internal static bool Verify { get; private set; }
        internal static string Data { get; private set; }
        internal static readonly string Report = Path.Combine(Path.GetTempPath(), "Interlude-" + Process.GetCurrentProcess().Id + ".log");
        private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
        private static string Command => "\"" + Application.ExecutablePath + "\" --background";

        internal static bool Startup
        {
            get
            {
                if (Verify) return false;
                using (var key = Registry.CurrentUser.OpenSubKey(RunKey))
                    return string.Equals(key?.GetValue("Interlude") as string, Command, StringComparison.OrdinalIgnoreCase);
            }
            set
            {
                if (Verify) return;
                using (var key = Registry.CurrentUser.CreateSubKey(RunKey))
                {
                    if (value) key.SetValue("Interlude", Command);
                    else key.DeleteValue("Interlude", false);
                }
            }
        }

        internal static void Open(string address)
        {
            try { Process.Start(new ProcessStartInfo(address) { UseShellExecute = true }); }
            catch (System.ComponentModel.Win32Exception) { MessageBox.Show(address, "请在浏览器中打开"); }
        }

        internal static void Error(Exception error)
        {
            Environment.ExitCode = 1;
            if (Verify) File.WriteAllText(Report, error.ToString());
            else if (error is WebView2RuntimeNotFoundException)
            {
                if (MessageBox.Show("间奏需要 Microsoft Edge WebView2 运行时。是否前往微软官网下载？", "间奏", MessageBoxButtons.YesNo) == DialogResult.Yes)
                    Open("https://developer.microsoft.com/microsoft-edge/webview2/");
            }
            else MessageBox.Show("间奏未能正常运行：" + error.Message, "间奏");
            Application.Exit();
        }

        [STAThread]
        private static void Main(string[] args)
        {
            Verify = Array.IndexOf(args, "--verify") >= 0;
            Data = Verify ? Path.Combine(Path.GetTempPath(), "Interlude-" + Guid.NewGuid().ToString("N")) :
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Interlude", "Data");
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.ThreadException += (sender, eventArgs) => Error(eventArgs.Exception);
            try
            {
                using (var mutex = new Mutex(true, Verify ? null : @"Local\Interlude.Desktop", out bool owner))
                {
                    if (!owner)
                    {
                        MessageBox.Show("间奏正在运行。请点击任务栏右下角的心电波图标，可在隐藏图标中找到。", "间奏");
                        return;
                    }
                    Directory.CreateDirectory(Data);
                    using (var desktop = new Desktop(Array.IndexOf(args, "--background") >= 0)) Application.Run(desktop);
                }
            }
            catch (Exception error) { Error(error); }
        }
    }
}
