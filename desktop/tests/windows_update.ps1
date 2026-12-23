# Run in a clean Windows x64 test environment with the .NET 10 SDK.
# The ephemeral key never leaves this process. Both fixture apps use their own bundled runtime.
param([Parameter(Mandatory)][string]$Archive,[Parameter(Mandatory)][string]$Screens)
$ErrorActionPreference = 'Stop'
$work = Join-Path ([IO.Path]::GetTempPath()) ('ad-test-' + [guid]::NewGuid().ToString('N').Substring(0,8))
$null = New-Item -ItemType Directory -Path $work
$null = New-Item -ItemType Directory -Force -Path $Screens
$Screens = (Resolve-Path $Screens).Path
$key = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
function Write-TestManifest([string]$dir,[string]$version) {
    [IO.File]::WriteAllText("$dir/builder.json",('{"id":"AnimalDuo.Windows.x64","version":"' + $version + '"}'))
    $lines = foreach ($file in Get-ChildItem $dir -File -Recurse) {
        $name = [IO.Path]::GetRelativePath($dir, $file.FullName).Replace('\','/')
        if ($name -in 'SHA256SUMS.txt','SHA256SUMS.sig') { continue }
        (Get-FileHash -LiteralPath $file.FullName).Hash.ToLowerInvariant() + '  ' + $name
    }
    [IO.File]::WriteAllText("$dir/SHA256SUMS.txt", ($lines -join "`n") + "`n")
    $bytes = [IO.File]::ReadAllBytes("$dir/SHA256SUMS.txt")
    $sig = $key.SignData($bytes,[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllText("$dir/SHA256SUMS.sig",[Convert]::ToBase64String($sig))
}
function Start-Test([string]$folder,[string[]]$options) {
    $job = Start-Process -FilePath "$folder/AnimalDuo.exe" -WorkingDirectory $folder -ArgumentList $options -PassThru
    try {
        if (!$job.WaitForExit(100000)) { $job.Kill(); throw 'Fixture timed out' }
        if ($job.ExitCode -ne 0) {
            if (Test-Path "$work/fixture-error.txt") { Get-Content "$work/fixture-error.txt" }
            throw "Fixture exited with $($job.ExitCode)"
        }
    } finally { $job.Dispose() }
}
try {
    [IO.Compression.ZipFile]::ExtractToDirectory((Resolve-Path $Archive).Path,$work)
    $app = Join-Path $work 'AnimalDuo'
    $source = "$app/sources/Windows"
    [IO.File]::WriteAllText("$source/UpdateKey.pub",[Convert]::ToBase64String($key.ExportSubjectPublicKeyInfo()))
    # Keep test-only diagnostics outside both signed trees.
    $install = [IO.File]::ReadAllText("$source/Install.cs")
    $install = $install.Replace('catch { /* Leave the backup intact if cleanup cannot be verified. */ }','catch (Exception error) { File.WriteAllText(Path.Combine(Directory.GetParent(Home)!.FullName,"cleanup-error.txt"),error.ToString()); }')
    [IO.File]::WriteAllText("$source/Install.cs",$install)
    Copy-Item "$PSScriptRoot/updates/WindowsDriver.cs.test" "$source/WindowsDriver.cs"
    Copy-Item "$app/Island/theme.json" "$app/sources/Island/"
    $current = (Get-Content -LiteralPath "$app/builder.json" -Raw | ConvertFrom-Json).version
    $previous = '1.4.3'
    foreach ($v in $previous,$current) {
        $target = Join-Path $work $v
        dotnet publish "$source/AnimalDuo.csproj" -c Release -o "$target" --self-contained false -r win-x64 "-p:Version=$v" -p:StartupObject=WindowsDriver -p:NuGetAudit=false
        if ($LASTEXITCODE -ne 0) { throw 'Fixture build failed' }
        $null=New-Item -ItemType Directory -Path "$target/tools/python" -Force
        Copy-Item "$app/tools/dotnet" "$target/tools/dotnet" -Recurse
        Copy-Item "$app/tools/python/python.exe" "$target/tools/python"
        Copy-Item "$app/tools/convert.py" "$target/tools/"
        foreach ($n in 'reader','bin','engine.zip','blank-host.zip') { Copy-Item "$app/tools/$n" "$target/tools/$n" -Recurse }
        Copy-Item "$app/README.txt" "$target/"
        if ($v -eq $current) { Copy-Item "$app/00-First-Open.pdf" "$target/" }
        Write-TestManifest $target $v
    }
    Start-Test "$work/$current" @('--test-pages',('"' + $Screens + '"'))
    Write-Host 'Main, Files and Guide windows rendered. All actions inside window, no overlap. Guide button, F1 and offline fallback verified on each page.'
    foreach ($rollback in $false,$true) {
        $root = "$work/trial-$rollback"
        $homeDir = "$root/Builder Test"
        $name = '.animalduo-update-' + [guid]::NewGuid().ToString('N')
        $txn = "$root/$name"
        $null=New-Item -ItemType Directory -Path $txn -Force
        Copy-Item "$work/$previous" $homeDir -Recurse
        Copy-Item "$work/$current" "$txn/next" -Recurse
        if ($rollback) {
            # Valid signature, deliberately unusable UI. The new app must exit before acknowledging startup.
            [IO.File]::WriteAllText("$txn/next/Island/theme.json","{}")
            Write-TestManifest "$txn/next" $current
        }
        $expected = if ($rollback) {$previous} else {$current}
        Start-Test $homeDir @('--test-handoff',$name,$current)
        $ok = $false
        for ($i=0;$i -lt 150;$i++) {
            Start-Sleep -Milliseconds 400
            $desktop = Get-Process -Name AnimalDuo -ErrorAction SilentlyContinue |
                Where-Object { $_.Path -eq "$homeDir\AnimalDuo.exe".Replace('/','\') -and $_.MainWindowTitle -like "AnimalDuo *$expected*Windows*" -and $_.Responding } | Select-Object -First 1
            if (Test-Path "$root/cleanup-error.txt") { Get-Content "$root/cleanup-error.txt"; break }
            if ($desktop -and ($rollback -or !(Test-Path -LiteralPath $txn))) { $ok = $true;break }
        }
        if (!$ok) {
            Get-Process -Name AnimalDuo -ErrorAction SilentlyContinue | Select-Object MainWindowTitle,Responding
            Get-ChildItem $txn -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name
            throw "Expected a responsive $expected window after the upgrade test"
        }
        if (!(Test-Path "$homeDir/Island/theme.json") -or (Get-Content -Raw "$homeDir/builder.json"|ConvertFrom-Json).version -ne $expected) {
            throw 'Unexpected version in installation folder'
        }
        if ((Test-Path "$homeDir/00-First-Open.pdf") -eq $rollback) { throw 'Wrong guide after update or rollback' }
        $null = $desktop.CloseMainWindow()
        if (!$desktop.WaitForExit(5000)) { throw 'Updated window would not close' }
        Write-Host "Real process replacement verified. Rollback $rollback, final version $expected."
    }
} finally {
    $key.Dispose()
    Get-Process -Name AnimalDuo -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$work\*" } | Stop-Process -Force
    Remove-Item -LiteralPath $work -Recurse -Force
}
