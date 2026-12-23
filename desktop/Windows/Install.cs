using System.Diagnostics;
using System.Text.RegularExpressions;

// All renames stay on the installation volume. Neither an elevated process
// nor a system copy of .NET is required. No install path comes from the feed.
internal static class Install {
    internal static readonly string Home = Path.TrimEndingDirectorySeparator(AppContext.BaseDirectory);
    private const string Prefix = ".animalduo-update-";
    private static string Exe(string dir) => Path.Combine(dir, "AnimalDuo.exe");
    private static bool Same(string? a, string b) => StringComparer.OrdinalIgnoreCase.Equals(a,b);
    private static bool IsToken(string name) => Regex.IsMatch(name, @"\A\.animalduo-update-[0-9a-f]{32}\z");

    private static Process Launch(string dir, params string[] args) {
        var info = new ProcessStartInfo(Exe(dir)) {WorkingDirectory = dir, UseShellExecute = false};
        foreach (string arg in args) info.ArgumentList.Add(arg);
        return Process.Start(info) ?? throw new IOException();
    }
    private static bool Wait(Process process, string marker, int seconds) {
        var time = Stopwatch.StartNew();
        while (time.Elapsed.TotalSeconds < seconds && !process.HasExited) {
            if (File.Exists(marker)) return true;
            process.WaitForExit(100);
        }
        return false;
    }

    internal static async Task Prepare(Version next, IProgress<int> progress, CancellationToken token) {
        Package.Require(next > Updates.Current && Same(Environment.ProcessPath, Exe(Home)));
        string parent = Directory.GetParent(Home)!.FullName;
        string work = Path.Combine(parent,Prefix + Guid.NewGuid().ToString("N"));
        string worker = Path.Combine(work,"worker"), zip = Path.Combine(work,"update.zip");
        Directory.CreateDirectory(work);
        bool transferred = false;
        try {
            await Updates.Fetch(next, zip, progress, token);
            progress.Report(86);
            await Task.Run(() => {
                Package.Extract(zip, Path.Combine(work,"next"), next, token);
                File.Delete(zip);
                progress.Report(91);
                Package.Inspect(Home, Updates.Current, token, worker);
                Package.Inspect(worker, Updates.Current, token);
            },token);
            token.ThrowIfCancellationRequested();
            progress.Report(96);
            await Task.Run(() => Handoff(worker, next));
            transferred = true;
        } finally {
            if (!transferred) Discard(work);
        }
    }

    internal static void Handoff(string worker, Version next) {
        using var process = Launch(worker, "--apply", Environment.ProcessId.ToString(), next.ToString());
        if (!Wait(process,Path.Combine(Directory.GetParent(worker)!.FullName,"ready"),90)) {
            if (!process.HasExited) { process.Kill(); process.WaitForExit(5000); }
            throw new IOException();
        }
    }

    private static void Rename(string from, string to) {
        for (int tries = 0; ; tries++) {
            try { Directory.Move(from,to); return; }
            catch (Exception e) when (tries < 24 && (e is IOException or UnauthorizedAccessException)) {
                Thread.Sleep(150);
            }
        }
    }

    // Called from a separately verified copy, never from either tree being moved.
    internal static int Apply(string[] args) {
        var dir = Directory.GetParent(Home)!;
        string work = dir.FullName, previous = Path.Combine(work,"previous"), next = Path.Combine(work,"next");
        try {
            Package.Require(args.Length == 3 && IsToken(dir.Name) && Same(Home,Path.Combine(work,"worker")));
            Package.Regular(work);
            var version = Updates.ParseTag("v" + args[2]);
            Package.Require(version > Updates.Current);
            using var owner = Process.GetProcessById(int.Parse(args[1]));
            string exe = owner.MainModule!.FileName;
            string origin = Path.GetDirectoryName(exe)!;
            Package.Require(Same(dir.Parent?.FullName,Directory.GetParent(origin)!.FullName)
                            && !Same(origin, work) && Same(exe,Exe(origin)));
            Package.Inspect(origin,Updates.Current);
            Package.Inspect(next,version);
            File.WriteAllText(Path.Combine(work,"ready"),"");
            if (!owner.WaitForExit(45000)) return 2;
            try {
                Rename(origin,previous);
                Package.Inspect(previous,Updates.Current);
                Rename(next,origin);
                using var app = Launch(origin,"--updated",dir.Name,Environment.ProcessId.ToString());
                if (Wait(app,Path.Combine(work,"opened"),30) && !app.WaitForExit(1200)) {
                    File.WriteAllText(Path.Combine(work,"complete"),Updates.Current.ToString());
                    return 0;
                }
                if (!app.HasExited) { app.Kill(); app.WaitForExit(5000); }
                throw new IOException();
            } catch {
                if (Directory.Exists(previous)) {
                    if (Directory.Exists(origin)) Rename(origin,next);
                    Rename(previous,origin);
                }
                using var restored = Launch(origin,"--restored");
                return 3;
            }
        } catch {
            if (Directory.Exists(previous))
                MessageBox.Show("无法恢复到原目录。旧版完整保留在以下位置，请关闭占用的程序后移回。\n"+previous,"AnimalDuo");
            return 4;
        }
    }

    internal static async Task Confirm(string[] args) {
        if (args.Length != 3 || args[0] != "--updated" || !IsToken(args[1])) return;
        try {
            string work = Path.Combine(Directory.GetParent(Home)!.FullName,args[1]);
            string worker = Path.Combine(work,"worker"), previous = Path.Combine(work,"previous");
            using var process = Process.GetProcessById(int.Parse(args[2]));
            Package.Require(Same(process.MainModule!.FileName,Exe(worker)));
            // Keep the worker handle valid while it finishes, including across a rapid exit.
            _ = process.SafeHandle;
            File.WriteAllText(Path.Combine(work,"opened"),"");
            await Task.Run(() => {
                // A handle acquired by PID may not expose ExitCode after the worker
                // exits. Require the success marker written after a responsive launch.
                if (!process.WaitForExit(60000) || !File.Exists(Path.Combine(work,"complete"))) return;
                Package.Regular(work);
                var version = Updates.ParseTag("v" + File.ReadAllText(Path.Combine(work,"complete")));
                Package.Require(version < Updates.Current);
                Package.Inspect(previous,version);
                Package.Inspect(worker,version);
                foreach (var path in new[]{previous,worker}) {
                    for (int attempt=0; Directory.Exists(path); attempt++) {
                        try { Directory.Delete(path,true); }
                        catch (Exception e) when (attempt<16 && (e is UnauthorizedAccessException or IOException)) {
                            Thread.Sleep(250);
                        }
                    }
                }
                foreach (string name in new[]{"opened","complete","ready"}) File.Delete(Path.Combine(work,name));
                Directory.Delete(work);
            });
        } catch { /* Leave the backup intact if cleanup cannot be verified. */ }
    }

    private static void Discard(string work) {
        try {
            if (IsToken(Path.GetFileName(work)) && !Directory.Exists(Path.Combine(work,"previous")))
                Directory.Delete(work,true);
        } catch { /* A locked staging folder can be removed after the worker exits. */ }
    }
}
