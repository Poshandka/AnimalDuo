# AnimalDuo Builder 1.4.2

Downloads for 1.4.2 · [Apple Silicon Mac](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.2/AnimalDuo-Builder-1.4.2-macOS-arm64.zip) · [Windows x64 preview](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.2/AnimalDuo-Builder-1.4.2-Windows-x64-Preview.zip) · [SHA-256](SHA256SUMS) · [Release notes](../RELEASES/1.4.2.md)

[Mac 中文说明](Mac/README.txt) · [Windows 中文说明](Windows/README.txt)

Build a private **AnimalDuo 3.0.86** app locally. The Mac client offers native Apple Silicon output for **macOS 27+** and an unsigned IPA for **iOS 26 / iPadOS 26** or later. The Windows preview builds mobile IPAs only.

| Choose local files | Building a native Mac app |
| --- | --- |
| ![Start screen of the macOS builder](images/builder.png) | ![macOS progress preview using sample folder names](images/progress.png) |

Both screenshots show the macOS interface. The progress screen uses example values. The Windows and Mac clients draw the same original island illustration.

## Switching to 1.4.2

Build a full app from your local inputs. The shader libraries carry a new chain stamp and must match the host. Keep a backup of your current saves before switching builds.

## Choosing a target on Mac

- Choose **Mac 原生应用** on macOS 27 or later with the macOS 27 SDK. Use the same local inputs as for iOS. **检查环境** tests the compiler, Metal and local signing on the chosen output volume. Select **生成 Mac 应用** to compile the native host and the Mac shader libraries. The builder verifies the app before publishing it under a new name. You can launch it with **打开游戏** or directly in Finder.
- The Mac app uses the existing save directory at `~/Library/Application Support/nxnative/01006F8002326000/save`. Back up first. Run only one copy of the game at a time. The app includes your personal inputs and is ad hoc signed for local use. Keep it private.
- Choose **iPhone / iPad** for the existing unsigned IPA. The Windows builder stays IPA-only. The command line still defaults to an IPA. Pass `--target mac-app` to `verify-tool`, `check` or `convert` for native output.

### Rebuilding the Mac tool from source

Users of the prebuilt 1.4.2 tool can skip this step. From `desktop`, rebuild the Mac client using the [pinned 1.4 Mac archive](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4/AnimalDuo-Builder-1.4-macOS-arm64.zip) for the shared runtime. Pass the directory containing the current `engine.zip` and `blank-host.zip` as `--packages`. Both checksums must match `src/packages.json`. The previous engine and template cannot be mixed with the new shader libraries. No game files are needed to package or test the builder.

```sh
python3.14 Mac/build.py /path/to/AnimalDuo-Builder-1.4-macOS-arm64.zip build/native --packages /path/to/current/tools
python3.14 -m unittest discover -s tests -p 'test_mac_target.py'
```

## Before you start

- **Windows 10/11 x64**. Extract the entire archive. Keep `AnimalDuo.exe`, `Island` and `tools` together. The bundle includes private copies of Python, .NET Desktop and SPIRV-Cross. Install [Metal Developer Tools for Windows](https://developer.apple.com/metal/tools/) separately. If detection fails, set `ANIMALDUO_METAL_BIN` to the folder containing `metal.exe` and `metallib.exe` and restart the app. A Windows user can run the builder without a Mac. End-to-end conversion on Windows is still experimental.
- **Apple Silicon, macOS 14+**. The desktop app is ad hoc signed and has no Apple notarization. The conversion environment needs Xcode with Metal tools, .NET 10 SDK, SPIRV-Cross, zstd and Python 3.14 with `capstone`, `lz4` and `fonttools`. Set `ANIMALDUO_PYTHON` to the full path to your virtual environment's Python executable if needed. The installed Xcode and SDK may require a newer OS than the desktop UI.
- Use only your own authorized inputs. Neither download includes a game, a game icon, private resident templates, saves, keys, signing credentials or an Apple SDK. Keep all private files outside the project and the extracted tool.

## Build on your computer

1. Compare the download's SHA-256 against [the two pinned digests](SHA256SUMS). Use `Get-FileHash` in PowerShell or `shasum -a 256` in Terminal.
2. Put your base game, matching **3.0.3** update (`v2228224`) and optional DLC in one folder. Use standard NSP or XCI inputs. Extract ordinary archives first.
3. Launch the builder. Choose your target on Mac, select the input folder and your local key file, then choose a destination with **at least 32 GiB free**. Prefer APFS on Mac. On Windows, use a short local path on NTFS or exFAT.
4. Run **检查环境**. Choose **生成 Mac 应用** or **生成完整 IPA** and keep the computer awake. Existing outputs are preserved with numbered filenames.
5. Back up the existing save before launching the native app or installing the IPA. Sign the IPA separately with a tool that supports large files. Both outputs contain your private content. Keep them off GitHub, including in bug reports.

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
./tests/windows_smoke.ps1 -Archive C:\Downloads\AnimalDuo-Builder-1.4.2-Windows-x64-Preview.zip
```

For the Apple-only host build, start with the supplied engine source, `make_host.py` and `src` in a separate working directory. See [component notices](NOTICES.txt) for layout, licenses and dependencies. Keep the desktop release downloads, unpacked engine and generated files out of Git.
