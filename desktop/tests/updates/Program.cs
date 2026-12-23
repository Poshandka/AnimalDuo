// Run on either host with a signed release ZIP and its expected version.
using System.IO.Compression;
using System.Text.Json;
using System.Security.Cryptography;

int tests = 0;
void Assert(bool condition) {
    if (!condition) throw new Exception($"Failed test {tests+1}");
    tests++;
}
void Reject(Action attempt) {
    try { attempt(); }
    catch (Exception error) when (error is InvalidDataException or FormatException or CryptographicException) {
        tests++; return;
    }
    throw new Exception($"Expected rejection in test {tests+1}");
}
var version = Version.Parse(args[1]);
var future = new Version(Updates.Current.Major+1,0,1);
Version? Feed(Version value, string? url = null, bool pre = false, bool draft = false) {
    return Updates.ReadFeed(JsonSerializer.SerializeToElement(new {
        tag_name = "v"+value, draft, prerelease = pre,
        assets = new[]{new {name=Updates.Name(value),size=100L, state="uploaded",
            browser_download_url=url ?? Updates.Download(value)}}
    }));
}
Assert(Feed(future)==future);
Assert(Feed(future,pre:true)==null && Feed(future,draft:true)==null);
Assert(Feed(Updates.Current)==null && Feed(new Version(0,0,1))==null);
Assert(Feed(future,"https://example.org/file.zip")==null);
Assert(Feed(future,Updates.Download(future)+".sig")==null);
foreach (var tag in new[]{"v1.4.5-rc","v01.4.4","v1.4.4/../test","1.4","v2.1.1.0"}) Reject(()=>Updates.ParseTag(tag));
string temp=Directory.CreateTempSubdirectory("ad-probe-").FullName;
try {
    string valid=Path.Combine(temp,"good");
    Package.Extract(args[0],valid,version,default);
    Package.Inspect(valid,version);
    tests++;
    Reject(()=>Package.Inspect(valid,future));
    if (version >= new Version(1,4,4)) {
        var guide=Path.Combine(valid,"00-First-Open.pdf");
        var pdf=File.ReadAllBytes(guide);
        Assert(pdf.AsSpan().StartsWith("%PDF-"u8));
        File.AppendAllText(guide," ");
        Reject(()=>Package.Inspect(valid,version));
        File.Delete(guide);
        Reject(()=>Package.Inspect(valid,version));
        File.WriteAllBytes(guide,pdf);
        Package.Inspect(valid,version);
    }
    var added=Path.Combine(valid,"extra.txt");
    File.WriteAllText(added,"keep");
    Reject(()=>Package.Inspect(valid,version));
    Assert(File.ReadAllText(added)=="keep");
    File.Delete(added);
    File.AppendAllText(Path.Combine(valid,"builder.json")," ");
    Reject(()=>Package.Inspect(valid,version));
    using var original=ZipFile.OpenRead(args[0]);
    void Malformed(string? extra=null,string? changed=null,int flags=0) {
        string archive=Path.Combine(temp,"case-"+tests+".zip");
        using (var zip=ZipFile.Open(archive,ZipArchiveMode.Create)) {
            foreach(var item in original.Entries) {
                string name=item.FullName;
                var entry=zip.CreateEntry(name);
                if(name=="AnimalDuo/"+changed)entry.ExternalAttributes=flags;
                if(name.EndsWith("SHA256SUMS.sig") || name.EndsWith("SHA256SUMS.txt")) {
                    using var writer=entry.Open();
                    using var input=item.Open();
                    if(name=="AnimalDuo/"+changed)writer.WriteByte(42);
                    input.CopyTo(writer);
                }
            }
            if(extra!=null)zip.CreateEntry(extra);
        }
        Reject(()=>Package.Extract(archive,Path.Combine(temp,"case-"+tests),version,default));
    }
    foreach (var name in new[]{"AnimalDuo/../file","AnimalDuo/aux.txt","AnimalDuo/other","AnimalDuo/a:b",
        "AnimalDuo/ANIMALDUO.DLL","AnimalDuo/a\\b","AnimalDuo/x.","AnimalDuo//path","wrong/prefix"})
        Malformed(extra:name);
    Malformed(changed:"SHA256SUMS.sig");
    Malformed(changed:"SHA256SUMS.txt");
    Malformed(changed:"builder.json",flags:0x400);
    Malformed(changed:"builder.json",flags:unchecked((int)0xa0000000));
    Malformed(); // Truncated payload with an unchanged signature.
    Assert(!File.Exists(Path.Combine(temp,"file")));
    Console.WriteLine($"Passed {tests} update checks, including the signed Windows {version} package.");
} finally { Directory.Delete(temp,true); }
