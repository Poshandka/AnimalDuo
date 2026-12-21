# AnimalDuo Builder 1.2.1

[Windows x64 preview](https://github.com/Poshandka/AnimalDuo/releases/download/builder-v1.2.1/AnimalDuo-Builder-1.2.1-Windows-x64-Preview.zip) · [Apple Silicon Mac](https://github.com/Poshandka/AnimalDuo/releases/download/builder-v1.2.1/AnimalDuo-Builder-1.2.1-macOS-arm64.zip) · [SHA-256](SHA256SUMS) · [Release notes](../RELEASES/builder-1.2.1.md)

[Windows 中文说明](Windows/README.txt) · [Mac 中文说明](Mac/README.txt)

Build a private, unsigned IPA on your computer. The desktop builder targets AnimalDuo **3.0.85** for **iOS 26 / iPadOS 26** and later. It has its own version number. The [v1.3 source release](https://github.com/Poshandka/AnimalDuo/releases/tag/v1.3) remains on 3.0.76.

| Choose local files | Building an IPA |
| --- | --- |
| ![Start screen of the macOS builder](images/builder.png) | ![macOS progress preview using sample folder names](images/progress.png) |

Both screenshots show the macOS interface. The progress screen uses example values. The Windows and Mac clients draw the same original island illustration.

## Before you start

- **Windows 10/11 x64**. Extract the entire archive. Keep `AnimalDuo.exe`, `Island` and `tools` together. The bundle includes private copies of Python, .NET Desktop and SPIRV-Cross. Install [Metal Developer Tools for Windows](https://developer.apple.com/metal/tools/) separately. If detection fails, set `ANIMALDUO_METAL_BIN` to the folder containing `metal.exe` and `metallib.exe` and restart the app. A Windows user can run the builder without a Mac. End-to-end conversion on Windows is still experimental.
- **Apple Silicon, macOS 14+**. The desktop app is ad hoc signed and has no Apple notarization. The conversion environment needs Xcode with Metal tools, .NET 10 SDK, SPIRV-Cross, zstd and Python 3.14 with `capstone`, `lz4` and `fonttools`. Set `ANIMALDUO_PYTHON` to the full path to your virtual environment's Python executable if needed. The installed Xcode and SDK may require a newer OS than the desktop UI.
- Use only your own authorized inputs. Neither download includes a game, a game icon, private resident templates, saves, keys, signing credentials or an Apple SDK. Keep all private files outside the project and the extracted tool.

## Build on your computer

1. Compare the download's SHA-256 against [the two pinned digests](SHA256SUMS). Use `Get-FileHash` in PowerShell or `shasum -a 256` in Terminal.
2. Launch the builder and run **检查环境**. Put your base game, matching **3.0.3** update (`v2228224`) and optional DLC in one folder. Use standard NSP or XCI inputs. Extract ordinary archives first.
3. Choose the folder and your own local key file. Choose a writable destination with **at least 32 GiB free**. On Windows, use a short local path on NTFS or exFAT. Keep the computer awake.
4. Select **生成完整 IPA**. After verification, **打开文件夹** reveals the output. The complete IPA is roughly 11 GB and contains your private content. Keep it off GitHub, including in bug reports.
5. Back up your existing save. Sign and install the IPA separately with a tool that supports large files. A completed standalone installation can run offline.

## Source and verification

The two downloads contain the same version-pinned engine source and an empty iOS host. Find them in `tools` on Windows or inside the app under `Contents/Resources/tools` on Mac. Compare their digests with [src/packages.json](src/packages.json). The host has nine zero-filled sections that [host.py](src/host.py) checks before conversion. The source tree here contains the desktop clients, packaging scripts and artwork. The engine snapshot and platform runtimes travel with the release downloads.

Run these commands from `desktop` in a clean checkout. They build the desktop executables. The release directories supply the runtime and the resources to place alongside them.

```sh
node Island/theme.mjs
dotnet publish Windows/AnimalDuo.csproj -c Release -r win-x64 --self-contained false -o build/windows
```

On an Apple Silicon Mac with Xcode, use the following to build the Swift front end and regenerate the icons.

```sh
mkdir -p build
xcrun swiftc -target arm64-apple-macos14.0 -swift-version 5 -parse-as-library -O Mac/Main.swift Island/Sketch.swift -o build/AnimalDuoHelper
xcrun swiftc -parse-as-library Island/IconBuild.swift Island/Sketch.swift -o build/IconBuild
build/IconBuild "$PWD"
iconutil -c icns temp/Helper.iconset -o build/Helper.icns
```

On Windows, run the archive test from PowerShell 7. It checks the pinned archive, its file manifest, the blank host, Python modules, native .NET components, SPIRV-Cross and the main window. It needs no game files or Metal SDK. It opens and closes only its own temporary copy.

```powershell
./tests/windows_smoke.ps1 -Archive C:\Downloads\AnimalDuo-Builder-1.2.1-Windows-x64-Preview.zip
```

For the Apple-only host build, start with the supplied engine source, `make_host.py` and `src` in a separate working directory. See [component notices](NOTICES.txt) for layout, licenses and dependencies. Keep the desktop release downloads, unpacked engine and generated files out of Git.
