using System;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Diagnostics;
using System.Security.Cryptography;
using System.Text;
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
        private string pending;
        private Asset expected;
        private System.Threading.CancellationTokenSource downloading;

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
            public string phase { get; set; } = "";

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

        internal sealed class Asset
        {
            public string name { get; set; }
            public string state { get; set; }
            public long size { get; set; }
            public string sha256 { get; set; }
            public string signature { get; set; }

            internal bool Authenticated()
            {
                if (state != "uploaded" || size <= 0 || size > 268435456 || sha256?.Length != 64 ||
                    !sha256.All(Uri.IsHexDigit) || string.IsNullOrEmpty(signature)) return false;
                using (var rsa = new RSACng())
                {
                    rsa.ImportParameters(new RSAParameters { Modulus = Convert.FromBase64String(UpdateKey.Modulus), Exponent = new byte[] { 1, 0, 1 } });
                    var message = Encoding.UTF8.GetBytes("Interlude/v1\n" + name + "\n" + size.ToString(System.Globalization.CultureInfo.InvariantCulture) + "\n" + sha256);
                    return rsa.VerifyData(message, Convert.FromBase64String(signature), HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
                }
            }

            internal bool Matches(Stream input)
            {
                using (var hash = SHA256.Create())
                    return input.Length == size && BitConverter.ToString(hash.ComputeHash(input)).Replace("-", "").ToLowerInvariant() == sha256;
            }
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
            Current.phase = "";
            foreach (var file in Directory.EnumerateFiles(folder, "update-*.exe"))
                if (Guid.TryParseExact(Path.GetFileNameWithoutExtension(file).Substring(7), "N", out _)) DeleteDownload(file);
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
            if (!enabled) Discard();
            Save();
            Schedule();
        }

        public void Schedule()
        {
            if (pending != null || !Current.automatic || Current.checking) return;
            if (Current.Due(Program.Now) || (Current.outcome == "available" && Current.blockedUntil <= Program.Now)) Check();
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

        private static void DeleteDownload(string path)
        {
            try { if (path != null) File.Delete(path); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        private void Discard()
        {
            downloading?.Cancel();
            DeleteDownload(pending);
            pending = null;
            expected = null;
            Current.phase = "";
        }

        private async Task Prepare(string body, string version)
        {
            string name = "Interlude-" + version + "-Windows-x64.exe";
            var asset = json.Deserialize<Release>(body).assets.Single(item => item?.name == name);
            if (!asset.Authenticated()) throw new InvalidDataException();
            var source = new Uri(Releases + "download/v" + version + "/" + name);
            var url = source;
            string path = Path.Combine(Program.Data, "update-" + Guid.NewGuid().ToString("N") + ".exe");
            try
            {
                downloading = new System.Threading.CancellationTokenSource(TimeSpan.FromMinutes(30));
                await Download(asset, url, path, downloading.Token);
                downloading.Token.ThrowIfCancellationRequested();
                expected = asset;
                pending = path;
                Current.phase = "ready";
            }
            finally
            {
                downloading?.Dispose();
                downloading = null;
                if (pending == null) DeleteDownload(path);
            }
        }

        private static async Task Download(Asset asset, Uri source, string path, System.Threading.CancellationToken token)
        {
            var url = source;
            using (var client = new HttpClient(new HttpClientHandler { UseCookies = false, AllowAutoRedirect = false, UseDefaultCredentials = false }))
            {
                client.Timeout = TimeSpan.FromMinutes(30);
                for (int count = 0; count < 5 && (url == source || Trusted(url)); count++)
                using (var response = await client.GetAsync(url, HttpCompletionOption.ResponseHeadersRead, token).ConfigureAwait(false))
                {
                    int code = (int)response.StatusCode;
                    if (code >= 300 && code < 400 && response.Headers.Location != null) { url = new Uri(url, response.Headers.Location); continue; }
                    if (code != 200 || (response.Content.Headers.ContentLength ?? asset.size) != asset.size) throw new InvalidDataException();
                    using (var input = await response.Content.ReadAsStreamAsync())
                    using (var output = new FileStream(path, FileMode.CreateNew, FileAccess.ReadWrite, FileShare.None, 81920, true))
                    {
                        var buffer = new byte[81920];
                        int read;
                        while ((read = await input.ReadAsync(buffer, 0, buffer.Length, token)) > 0)
                        {
                            if (output.Position + read > asset.size) throw new InvalidDataException();
                            await output.WriteAsync(buffer, 0, read, token);
                        }
                        output.Position = 0;
                        if (!asset.Matches(output)) throw new InvalidDataException();
                    }
                    return;
                }
            }
            throw new InvalidDataException();
        }

        internal bool InstallIfReady()
        {
            if (!Current.automatic || Current.checking || expected == null || pending == null) return false;
            try
            {
                string target = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "Interlude", "Interlude.exe");
                if (!string.Equals(target, System.Windows.Forms.Application.ExecutablePath, StringComparison.OrdinalIgnoreCase)) throw new InvalidDataException();
                using (var file = File.OpenRead(pending))
                {
                    if (!expected.Matches(file)) throw new InvalidDataException();
                    using (var process = Process.Start(new ProcessStartInfo(pending, "/S /UPDATE") { UseShellExecute = false }))
                        if (process == null) throw new InvalidOperationException();
                }
                return true;
            }
            catch (Exception)
            {
                Discard();
                Current.phase = "failed";
                Current.outcome = "unavailable";
                Current.checkedAt = Program.Now;
                Save();
                return false;
            }
        }

        public async void Check()
        {
            if (Current.checking || pending != null) return;
            if (Current.blockedUntil > Program.Now) { changed(); return; }
            Current.checking = true;
            Current.phase = "";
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
                        if (Current.automatic && Current.available != "")
                        {
                            Current.phase = "downloading";
                            changed();
                            try { await Prepare(body, version); }
                            catch (Exception)
                            {
                                Discard();
                                if (Current.automatic) { Current.phase = "failed"; Current.outcome = "unavailable"; }
                            }
                        }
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
