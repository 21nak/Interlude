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
        private const string Releases = "https://github.com/" + Repository + "/releases/";
        internal const string Latest = Releases + "latest/download/latest.json";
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
            public long retryAt { get; set; }
            public int consecutiveLimits { get; set; }
            public string outcome { get; set; } = "idle";
            public bool checking { get; set; }

            public long blockedUntil => BlockedUntil(Program.Now);

            internal long BlockedUntil(long now)
            {
                if (checkedAt <= 0 || now < checkedAt) return 0;
                if (outcome != "rateLimited") return checkedAt + 60000;
                return retryAt > checkedAt ? retryAt : checkedAt + 3600000;
            }

            internal bool Due(long now)
            {
                if (!automatic || checking || BlockedUntil(now) > now) return false;
                if (outcome == "rateLimited" || checkedAt <= 0 || now < checkedAt) return true;
                return now - checkedAt >= (outcome == "current" || outcome == "available" ? 86400000 : 3600000);
            }

            internal void RecordLimit(long now, long deadline)
            {
                checkedAt = now;
                outcome = "rateLimited";
                int[] delays = { 5, 10, 20, 40, 60 };
                int index = Math.Min(Math.Max(0, consecutiveLimits), delays.Length - 1);
                consecutiveLimits = index + 1;
                retryAt = deadline > now ? Math.Max(now + 60000, deadline) : now + delays[index] * 60000;
            }
        }

        private sealed class Asset
        {
            public string name { get; set; }
            public string state { get; set; }
            public long size { get; set; }
            public string sha256 { get; set; }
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
            var files = release.assets.Where(asset => asset != null && asset.state == "uploaded" && asset.size > 0 &&
                asset.sha256?.Length == 64 && asset.sha256.All(Uri.IsHexDigit)).Select(asset => asset.name).ToArray();
            return Valid(version) && files.Contains("Interlude-" + version + "-Windows-x64.exe") && files.Contains("SHA256SUMS") ? version : null;
        }

        public Updates(string folder, Action onChange)
        {
            stateFile = Path.Combine(folder, "updates.json");
            changed = onChange;
            State saved = null;
            try { if (File.Exists(stateFile)) saved = json.Deserialize<State>(File.ReadAllText(stateFile)); }
            catch (Exception error) when (error is IOException || error is ArgumentException || error is InvalidOperationException || error is UnauthorizedAccessException) { }
            if (saved?.installed != Program.Version && saved?.outcome == "rateLimited" && saved.blockedUntil > Program.Now)
            {
                saved.installed = Program.Version;
                saved.available = "";
            }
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
            if (Current.Due(Program.Now)) Check();
        }

        internal static long? LimitDeadline(HttpResponseMessage response, string body, long now)
        {
            int code = (int)response.StatusCode;
            if (code != 403 && code != 429) return null;
            var headers = response.Headers;
            bool exhausted = headers.TryGetValues("X-RateLimit-Remaining", out var values) && values.Contains("0");
            if (code == 403 && !exhausted && !headers.Contains("Retry-After") &&
                body.IndexOf("rate limit", StringComparison.OrdinalIgnoreCase) < 0) return null;
            long deadline = 0;
            long latest = now + 7 * 86400000;
            var retry = headers.RetryAfter;
            if (retry?.Delta != null && retry.Delta.Value.TotalDays <= 7) deadline = now + (long)retry.Delta.Value.TotalMilliseconds;
            if (retry?.Date != null && retry.Date.Value.ToUnixTimeMilliseconds() <= latest) deadline = retry.Date.Value.ToUnixTimeMilliseconds();
            if ((exhausted || code == 429) && headers.TryGetValues("X-RateLimit-Reset", out var resets) &&
                long.TryParse(resets.FirstOrDefault(), out long reset) && reset > 0 && reset <= latest / 1000)
                deadline = Math.Max(deadline, reset * 1000);
            return Math.Max(0, deadline);
        }

        internal static bool Trusted(Uri url)
        {
            if (url.Scheme != Uri.UriSchemeHttps || !url.IsDefaultPort || url.UserInfo != "") return false;
            return url.Host == "release-assets.githubusercontent.com" || url.AbsoluteUri == Latest ||
                (url.Host == "github.com" && url.AbsolutePath.StartsWith("/" + Repository + "/releases/download/", StringComparison.Ordinal) &&
                 url.AbsolutePath.EndsWith("/latest.json", StringComparison.Ordinal));
        }

        private static async Task<HttpResponseMessage> Fetch(HttpClient client)
        {
            var url = new Uri(Latest);
            using (var timeout = new System.Threading.CancellationTokenSource(TimeSpan.FromSeconds(20)))
            {
                for (int count = 0; count < 5 && Trusted(url); count++)
                {
                    var response = await client.GetAsync(url, timeout.Token);
                    int code = (int)response.StatusCode;
                    if (code < 300 || code >= 400 || response.Headers.Location == null) return response;
                    using (response) url = new Uri(url, response.Headers.Location);
                }
            }
            throw new HttpRequestException("Unexpected release redirect");
        }

        public async void Check()
        {
            if (Current.checking) return;
            if (Current.blockedUntil > Program.Now) { changed(); return; }
            Current.checking = true;
            changed();
            try
            {
                using (var client = new HttpClient(new HttpClientHandler { UseCookies = false, AllowAutoRedirect = false, UseDefaultCredentials = false }))
                {
                    client.Timeout = TimeSpan.FromSeconds(20);
                    client.MaxResponseContentBufferSize = 65536;
                    client.DefaultRequestHeaders.UserAgent.ParseAdd("Interlude-Windows");
                    using (var response = await Fetch(client))
                    {
                        var code = (int)response.StatusCode;
                        string body = await response.Content.ReadAsStringAsync();
                        long? deadline = LimitDeadline(response, body, Program.Now);
                        if (deadline.HasValue) { Current.RecordLimit(Program.Now, deadline.Value); return; }
                        if (code != 200) { Current.outcome = "unavailable"; return; }
                        var version = Parse(body);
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
                if (Current.outcome != "rateLimited")
                {
                    Current.checkedAt = Program.Now;
                    Current.consecutiveLimits = 0;
                    Current.retryAt = 0;
                }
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
