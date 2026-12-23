using System.IO.Compression;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

// The same ZIP is used for manual installs and upgrades. Authenticate the manifest
// before unpacking, then require an exact match for every path and every file.
internal static class Package {
    internal const long MaxZip = 220L << 20;
    private const long MaxTree = 512L << 20;
    private const int MaxCount = 5000, MaxList = 1 << 20;
    private const string ListName = "SHA256SUMS.txt", Signature = "SHA256SUMS.sig";
    private static readonly StringComparer Names = StringComparer.OrdinalIgnoreCase;
    private static readonly UTF8Encoding Utf8 = new(false, true);

    internal static void Require(bool ok) {
        if (!ok) throw new InvalidDataException("更新文件未通过校验。");
    }
    internal static void Regular(string path) {
        Require(!File.GetAttributes(path).HasFlag(FileAttributes.ReparsePoint));
    }

    private static void CheckName(string name) {
        Require(name.Length is > 0 and < 224 && name.All(c => c >= ' ' && c < 127 && !"\\:*?\"<>|".Contains(c)));
        foreach (var part in name.Split('/')) {
            Require(part.Length > 0 && part[^1] != '.' && part[^1] != ' ');
            Require(!Regex.IsMatch(part.Split('.')[0].TrimEnd(), @"^(CON|PRN|AUX|NUL|COM\d|LPT\d|CONIN\$|CONOUT\$)$",
                                   RegexOptions.IgnoreCase | RegexOptions.CultureInvariant));
        }
    }

    private static Dictionary<string, string> Authenticate(byte[] list, byte[] sig) {
        using var resource = Assembly.GetExecutingAssembly().GetManifestResourceStream("AnimalDuo.Windows.UpdateKey")!;
        using var reader = new StreamReader(resource);
        var pin = Convert.FromBase64String(reader.ReadToEnd());
        using var key = ECDsa.Create();
        key.ImportSubjectPublicKeyInfo(pin, out int used);
        Require(used == pin.Length && key.KeySize == 256 &&
                key.VerifyData(list, Convert.FromBase64String(Utf8.GetString(sig)), HashAlgorithmName.SHA256,
                               DSASignatureFormat.IeeeP1363FixedFieldConcatenation));
        var sums = new Dictionary<string, string>(Names);
        foreach (string line in Utf8.GetString(list).Split('\n', StringSplitOptions.RemoveEmptyEntries)) {
            Require(sums.Count < MaxCount && line.Length > 66 && line[64..66] == "  " && line[..64].All(Uri.IsHexDigit));
            string name = line[66..];
            CheckName(name);
            Require(!Names.Equals(name, ListName) && !Names.Equals(name, Signature) && sums.TryAdd(name, line[..64]));
        }
        foreach (string name in new[]{"builder.json","AnimalDuo.exe","AnimalDuo.dll","tools/dotnet/dotnet.exe",
                                     "Island/theme.json","tools/convert.py","tools/python/python.exe"})
            Require(sums.ContainsKey(name));
        return sums;
    }
    private static void Identity(string root, Version version) {
        using var doc = JsonDocument.Parse(File.ReadAllBytes(Path.Combine(root, "builder.json")));
        Require(doc.RootElement.GetProperty("id").GetString() == "AnimalDuo.Windows.x64" &&
                doc.RootElement.GetProperty("version").GetString() == version.ToString(3));
        var actual = AssemblyName.GetAssemblyName(Path.Combine(root, "AnimalDuo.dll"));
        Require(actual.Name == "AnimalDuo" && actual.Version?.ToString(3) == version.ToString(3));
    }

    private static byte[] Small(ZipArchiveEntry entry, int limit) {
        Require(entry.Length > 0 && entry.Length <= limit);
        using var stream = entry.Open();
        var data = new byte[entry.Length];
        stream.ReadExactly(data);
        Require(stream.ReadByte() == -1);
        return data;
    }

    internal static void Extract(string zip, string root, Version version, CancellationToken cancel) {
        Require(new FileInfo(zip).Length <= MaxZip && !Directory.Exists(root));
        using var archive = ZipFile.OpenRead(zip);
        Require(archive.Entries.Count <= MaxCount + 2);
        var files = new Dictionary<string, ZipArchiveEntry>(Names);
        long left = MaxTree;
        foreach (var item in archive.Entries) {
            cancel.ThrowIfCancellationRequested();
            Require(item.FullName.StartsWith("AnimalDuo/", StringComparison.Ordinal));
            string name = item.FullName["AnimalDuo/".Length..];
            CheckName(name);
            int kind = (item.ExternalAttributes >> 16) & 0xf000;
            Require((kind == 0 || kind == 0x8000) && (item.ExternalAttributes & 0x410) == 0 &&
                    item.Length >= 0 && item.Length <= left && files.TryAdd(name, item));
            left -= item.Length;
        }
        var list = Small(files[ListName], MaxList);
        var signature = Small(files[Signature], 256);
        var sums = Authenticate(list, signature);
        Require(files.Count == sums.Count + 2);
        Directory.CreateDirectory(root);
        var buffer = new byte[81920];
        foreach (var (name, expected) in sums) {
            cancel.ThrowIfCancellationRequested();
            var item = files[name];
            string target = Path.Combine(root, name);
            Directory.CreateDirectory(Path.GetDirectoryName(target)!);
            using var input = item.Open();
            using var output = new FileStream(target, FileMode.CreateNew, FileAccess.Write, FileShare.None);
            using var digest = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
            long remaining = item.Length;
            int count;
            while ((count = input.Read(buffer)) != 0) {
                cancel.ThrowIfCancellationRequested();
                Require((remaining -= count) >= 0);
                digest.AppendData(buffer, 0, count);
                output.Write(buffer, 0, count);
            }
            Require(remaining == 0 && Names.Equals(Convert.ToHexString(digest.GetHashAndReset()), expected));
        }
        File.WriteAllBytes(Path.Combine(root, ListName), list);
        File.WriteAllBytes(Path.Combine(root, Signature), signature);
        Identity(root, version);
    }

    // Stop on extra files, even in an otherwise genuine installation. Never move
    // someone's projects into a disposable backup during a folder replacement.
    internal static void Inspect(string root, Version version, CancellationToken cancel = default, string? copyTo = null) {
        Regular(root);
        byte[] Read(string name, long max) {
            string path = Path.Combine(root, name);
            Regular(path);
            Require(new FileInfo(path).Length <= max);
            return File.ReadAllBytes(path);
        }
        var sums = Authenticate(Read(ListName, MaxList), Read(Signature, 256));
        var dirs = new HashSet<string>(Names);
        foreach (var name in sums.Keys) {
            for (int i = name.IndexOf('/'); i >= 0; i = name.IndexOf('/', i + 1))
                dirs.Add(name[..i]);
        }
        long left = MaxTree + MaxList + 256;
        void Walk(string folder) {
            foreach (var path in Directory.EnumerateFileSystemEntries(folder)) {
                cancel.ThrowIfCancellationRequested();
                Regular(path);
                var name = Path.GetRelativePath(root, path).Replace('\\','/');
                if (Directory.Exists(path)) {
                    Require(dirs.Remove(name));
                    Walk(path);
                    continue;
                }
                Require((left -= new FileInfo(path).Length) >= 0);
                if (!Names.Equals(name,ListName) && !Names.Equals(name,Signature)) {
                    Require(sums.Remove(name, out var sum));
                    using var file = File.OpenRead(path);
                    Require(Names.Equals(Convert.ToHexString(SHA256.HashData(file)), sum));
                }
                if (copyTo != null) {
                    string dest = Path.Combine(copyTo, name);
                    Directory.CreateDirectory(Path.GetDirectoryName(dest)!);
                    File.Copy(path, dest);
                }
            }
        }
        Walk(root);
        Require(sums.Count == 0 && dirs.Count == 0);
        Identity(root, version);
    }
}
