using System.Net;
using System.Text.Json;
using System.Text.RegularExpressions;

internal static class Updates {
    internal const string Repository = "https://github.com/Poshandka/AnimalDuo";
    internal const string Latest = Repository + "/releases/latest";
    private const string Endpoint = "https://api.github.com/repos/Poshandka/AnimalDuo/releases/latest";
    internal static readonly Version Current = Version.Parse(typeof(Updates).Assembly.GetName().Version!.ToString(3));
    internal static string Name(Version v) => $"AnimalDuo-Builder-{v}-Windows-x64-Preview.zip";
    internal static string Download(Version v) => $"{Repository}/releases/download/v{v}/{Name(v)}";

    internal static Version ParseTag(string? tag) {
        if (tag == null || !Regex.IsMatch(tag, @"\Av[0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5}\z") ||
            !Version.TryParse(tag[1..],out var version) || "v" + version != tag) throw new InvalidDataException();
        return version;
    }

    internal static Version? ReadFeed(JsonElement release) {
        if (release.GetProperty("draft").GetBoolean() || release.GetProperty("prerelease").GetBoolean())
            return null;
        Version version = ParseTag(release.GetProperty("tag_name").GetString());
        if (version <= Current) return null;
        foreach (var file in release.GetProperty("assets").EnumerateArray()) {
            if (file.GetProperty("name").GetString() == Name(version) &&
                file.GetProperty("state").GetString() == "uploaded" &&
                file.GetProperty("browser_download_url").GetString() == Download(version) &&
                file.GetProperty("size").GetInt64() is > 0 and <= Package.MaxZip) return version;
        }
        return null; // A Mac-only release.
    }

    private static HttpClient Client(int seconds) {
        var client = new HttpClient(new HttpClientHandler {AllowAutoRedirect = false}) {
            Timeout = TimeSpan.FromSeconds(seconds), MaxResponseContentBufferSize = 2 << 20
        };
        client.DefaultRequestHeaders.UserAgent.ParseAdd("AnimalDuo-Windows/" + Current);
        return client;
    }

    internal static async Task<Version?> LatestWindows(CancellationToken token) {
        using var client = Client(15);
        using var response = await client.GetAsync(Endpoint, token);
        if (response.StatusCode is HttpStatusCode.Forbidden or HttpStatusCode.TooManyRequests) {
            using var tag = await client.GetAsync(Latest, HttpCompletionOption.ResponseHeadersRead, token);
            const string prefix = Repository + "/releases/tag/";
            string location = tag.Headers.Location?.ToString() ?? "";
            if (!location.StartsWith(prefix, StringComparison.Ordinal)) throw new InvalidDataException();
            var v = ParseTag(location[prefix.Length..]);
            if (v <= Current) return null;
            using var head = await client.SendAsync(new HttpRequestMessage(HttpMethod.Head, Download(v)), token);
            if (head.StatusCode == HttpStatusCode.NotFound) return null;
            if (head.StatusCode != HttpStatusCode.OK && !ValidRedirect(head)) throw new InvalidDataException();
            return v;
        }
        response.EnsureSuccessStatusCode();
        using var json = JsonDocument.Parse(await response.Content.ReadAsByteArrayAsync(token));
        return ReadFeed(json.RootElement);
    }

    private static bool ValidRedirect(HttpResponseMessage response) =>
        (int)response.StatusCode is 302 or 307 &&
        response.Headers.Location is { IsAbsoluteUri:true, Scheme:"https", IsDefaultPort:true,
            Host:"release-assets.githubusercontent.com" or "objects.githubusercontent.com", UserInfo:"" };

    internal static async Task Fetch(Version version, string path, IProgress<int> progress, CancellationToken token) {
        Package.Require(version > Current);
        using var client = Client(60);
        using var limit = CancellationTokenSource.CreateLinkedTokenSource(token);
        limit.CancelAfter(TimeSpan.FromMinutes(12));
        using var start = await client.GetAsync(Download(version), HttpCompletionOption.ResponseHeadersRead, limit.Token);
        using var remote = ValidRedirect(start)
            ? await client.GetAsync(start.Headers.Location!, HttpCompletionOption.ResponseHeadersRead, limit.Token) : null;
        var content = (remote ?? start).EnsureSuccessStatusCode().Content;
        long? total = content.Headers.ContentLength;
        Package.Require(total is null or (> 0 and <= Package.MaxZip));
        await using var stream = await content.ReadAsStreamAsync(limit.Token);
        await using var output = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None, 81920, true);
        byte[] bytes = new byte[81920];
        int last = -1;
        while (true) {
            int read = await stream.ReadAsync(bytes,limit.Token);
            if (read == 0) break;
            Package.Require(output.Position + read <= Package.MaxZip);
            await output.WriteAsync(bytes.AsMemory(0,read),limit.Token);
            int percent = (int)(output.Position * 85 / (total ?? Package.MaxZip));
            if (percent > last) progress.Report(last = percent);
        }
        Package.Require(output.Position > 0 && (total == null || total == output.Position));
    }
}
