# PowerShell 7. Run on a clean Windows x64 machine. No player input or Apple SDK required.
param([Parameter(Mandatory)][string]$Archive)
$ErrorActionPreference = 'Stop'
$archiveFile = Get-Item -LiteralPath $Archive
$hashList = Join-Path $PSScriptRoot '../SHA256SUMS'
$expected = (Get-Content -LiteralPath $hashList | Where-Object { $_.EndsWith('  ' + $archiveFile.Name) })
if (!$expected -or $expected.Substring(0,64) -ne (Get-FileHash -LiteralPath $archiveFile.FullName).Hash) {
    throw 'Download does not match the pinned Windows archive.'
}

$work = Join-Path ([IO.Path]::GetTempPath()) ('ad-' + [guid]::NewGuid().ToString('N').Substring(0,8))
$null = New-Item -ItemType Directory -Path $work
try {
    [IO.Compression.ZipFile]::ExtractToDirectory($archiveFile.FullName, $work)
    $app = Join-Path $work 'AnimalDuo'
    $tools = Join-Path $app 'tools'
    $python = Join-Path $tools 'python/python.exe'
    $checks = @'
import os, subprocess, sys, tempfile, zipfile
from pathlib import Path
root = Path(sys.argv[1])
tools = root / 'tools'
sys.path.insert(0, str(tools))
assert sys.version_info[:2] == (3, 14) and 'sitecustomize' in sys.modules
import capstone, lz4.block, fontTools, compression.zstd, host, convert
entries = (root / 'SHA256SUMS.txt').read_text('utf-8').splitlines()
for line in entries:
    assert convert.sha(root / line[66:]) == line[:64], line[66:]
guide = root / '00-First-Open.pdf'
assert any(line[66:] == guide.name for line in entries)
assert guide.read_bytes().startswith(b'%PDF-') and guide.read_bytes().rstrip().endswith(b'%%EOF')
print('Verified first-open PDF in the signed package.')
print(f'Checked {len(entries)} file digests and loaded embedded Python dependencies.')
assert host.template(tools / 'blank-host.zip') == 21
os.environ.update(DOTNET_ROOT=str(tools / 'dotnet'), DOTNET_ROOT_X64=str(tools / 'dotnet'),
                  DOTNET_MULTILEVEL_LOOKUP='0')
def run(*args):
    return subprocess.run(args, cwd=tools, capture_output=True, timeout=45)
dotnet = tools / 'dotnet' / 'dotnet.exe'
runtimes = run(dotnet, '--list-runtimes')
assert b'Microsoft.WindowsDesktop.App 10.' in runtimes.stdout
reader = run(tools / 'reader' / 'nx_extract.exe')
assert b'usage: nx_extract' in reader.stdout + reader.stderr
cross = run(tools / 'bin' / 'spirv-cross.exe', '--revision')
assert cross.returncode == 0, cross.returncode
with zipfile.ZipFile(tools / 'engine.zip') as z, tempfile.TemporaryDirectory(dir=root.parent) as job:
    folder = 'AnimalDuo/dm/gfx/tools/dmsh_xlate_bin/'
    for name in z.namelist():
        if name.startswith(folder):
            z.extract(name, job)
    check = run(dotnet, Path(job) / folder / 'dmsh_xlate.dll', '--source-sha')
    assert check.returncode == 0 and check.stdout.strip() == b'f21af1efa737a270'
print('Verified empty host, .NET Desktop, reader, SPIRV-Cross and translator.')
'@
    & $python -I -B -X utf8 -c $checks $app
    if ($LASTEXITCODE -ne 0) { throw 'Runtime or package check failed.' }

    $meta = (Get-Item -LiteralPath (Join-Path $app 'AnimalDuo.exe')).VersionInfo
    # Only test installers matching the shared desktop release.
    [xml]$project = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../Windows/AnimalDuo.csproj') -Raw
    $expectedVersion = $project.SelectSingleNode('/Project/PropertyGroup/Version').InnerText.Trim()
    $macVersion = (Get-Content -LiteralPath (Join-Path $PSScriptRoot '../Mac/VERSION') -Raw).Trim()
    $releaseVersion = (Get-Content -LiteralPath (Join-Path $PSScriptRoot '../../VERSION') -Raw).Trim()
    $packagedVersion = (Get-Content -LiteralPath (Join-Path $app 'builder.json') -Raw | ConvertFrom-Json).version
    if ($macVersion -ne $expectedVersion -or $releaseVersion -ne $expectedVersion -or $packagedVersion -ne $expectedVersion) {
        throw 'Desktop versions differ between project, Mac, Windows or the ZIP.'
    }
    $actualVersion = "$($meta.FileMajorPart).$($meta.FileMinorPart).$($meta.FileBuildPart)"
    if ($actualVersion -ne $expectedVersion) {
        throw "Unexpected executable version $actualVersion (expected $expectedVersion)."
    }
    $titlePattern = "AnimalDuo *$expectedVersion*Windows*"
    $ui = Start-Process -FilePath (Join-Path $app 'AnimalDuo.exe') -WorkingDirectory $app -PassThru
    try {
        for ($i = 0; $i -lt 60; $i++) {
            Start-Sleep -Milliseconds 500
            $ui.Refresh()
            if ($ui.HasExited) { throw 'Desktop builder exited before displaying a window.' }
            if ($ui.MainWindowTitle -like $titlePattern -and $ui.Responding) { break }
        }
        if ($ui.MainWindowTitle -notlike $titlePattern -or !$ui.Responding) {
            throw 'No responsive AnimalDuo main window.'
        }
        Write-Host 'Windows desktop builder opened its main window.'
    } finally {
        if (!$ui.HasExited) {
            $null = $ui.CloseMainWindow()
            if (!$ui.WaitForExit(5000)) { $ui.Kill(); $ui.WaitForExit() }
        }
        $ui.Dispose()
    }
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force
}
