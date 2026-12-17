using System;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Threading.Tasks;
using System.Web.Script.Serialization;

namespace Interlude
{
    internal sealed class Updates
    {
        private const string Repository = "IdleGoethe/Interlude";
        private const string Latest = "https://api.github.com/repos/" + Repository + "/releases/latest";
        private const string Releases = "https://github.com/" + Repository + "/releases/";
        private readonly string stateFile;
        private readonly Action changed;
        private readonly JavaScriptSerializer json = new JavaScriptSerializer();
        public State Current { get; private set; }

        internal sealed class State
        {
            public string installed { get; set; }
            public string available { get; set; } = "";
            public bool automatic { get; set; } = true;
            public long checkedAt { get; set; }
            public string outcome { get; set; } = "idle";
            public bool checking { get; set; }
        }

        private sealed class Asset
        {
            public string name { get; set; }
            public string state { get; set; }
            public long size { get; set; }
        }

        private sealed class Release
        {
            public string tag_name { get; set; }
            public bool? draft { get; set; }
            public bool? prerelease { get; set; }
            public Asset[] assets { get; set; }
        }

        internal static bool Valid(string value)
        {
            Version version;
            return Version.TryParse(value, out version) && version.Build >= 0 && version.Revision < 0 && version.ToString() == value;
        }

        internal static string Parse(string body)
        {
            var release = new JavaScriptSerializer().Deserialize<Release>(body);
            if (release == null || release.draft != false || release.prerelease != false ||
                release.tag_name?.StartsWith("v", StringComparison.Ordinal) != true || release.assets == null) return null;
            var version = release.tag_name.Substring(1);
            var files = release.assets.Where(asset => asset != null && asset.state == "uploaded" && asset.size > 0).Select(asset => asset.name).ToArray();
            return Valid(version) && files.Contains("Interlude-" + version + "-Windows-x64.exe") && files.Contains("SHA256SUMS") ? version : null;
        }

        public Updates(string folder, Action onChange)
        {
            stateFile = Path.Combine(folder, "updates.json");
            changed = onChange;
            State saved = null;
            try { if (File.Exists(stateFile)) saved = json.Deserialize<State>(File.ReadAllText(stateFile)); }
            catch (Exception error) when (error is IOException || error is ArgumentException || error is InvalidOperationException || error is UnauthorizedAccessException) { }
            Current = saved?.installed == Program.Version ? saved : new State { installed = Program.Version, automatic = saved?.automatic ?? true };
            Current.checking = false;
            if (!Valid(Current.available) || new Version(Current.available) <= new Version(Program.Version)) Current.available = "";
        }

        private void Save()
        {
            try { File.WriteAllText(stateFile, json.Serialize(Current)); }
            catch (Exception error) when (error is IOException || error is UnauthorizedAccessException) { }
            changed();
        }

        public void SetAutomatic(bool enabled)
        {
            Current.automatic = enabled;
            Save();
            Schedule();
        }

        public void Schedule()
        {
            if (!Current.automatic || Current.checking) return;
            long age = Program.Now - Current.checkedAt;
            bool success = Current.outcome == "current" || Current.outcome == "available";
            if (age < 0 || age >= (success ? 86400000 : 3600000)) Check();
        }

        public async void Check()
        {
            if (Current.checking) return;
            Current.checking = true;
            changed();
            try
            {
                using (var client = new HttpClient(new HttpClientHandler { UseCookies = false, AllowAutoRedirect = false, UseDefaultCredentials = false }))
                {
                    client.Timeout = TimeSpan.FromSeconds(20);
                    client.MaxResponseContentBufferSize = 2097152;
                    client.DefaultRequestHeaders.UserAgent.ParseAdd("Interlude-Windows");
                    client.DefaultRequestHeaders.Accept.ParseAdd("application/vnd.github+json");
                    using (var response = await client.GetAsync(Latest))
                    {
                        var code = (int)response.StatusCode;
                        bool limited = response.Headers.RetryAfter != null ||
                            (response.Headers.TryGetValues("X-RateLimit-Remaining", out var values) && values.Contains("0"));
                        if (code == 429 || (code == 403 && limited)) { Current.outcome = "rateLimited"; return; }
                        if (code != 200) { Current.outcome = "unavailable"; return; }
                        var version = Parse(await response.Content.ReadAsStringAsync());
                        if (version == null) { Current.outcome = "invalid"; return; }
                        Current.available = new Version(version) > new Version(Program.Version) ? version : "";
                        Current.outcome = Current.available == "" ? "current" : "available";
                    }
                }
            }
            catch (Exception error) when (error is TaskCanceledException || error is HttpRequestException || error is IOException) { Current.outcome = "unavailable"; }
            catch (Exception error) when (error is ArgumentException || error is InvalidOperationException || error is FormatException) { Current.outcome = "invalid"; }
            finally
            {
                Current.checkedAt = Program.Now;
                Current.checking = false;
                Save();
            }
        }

        public void OpenRelease()
        {
            var page = Valid(Current.available) ? "tag/v" + Current.available : "latest";
            Program.Open(Releases + page);
        }
    }
}
