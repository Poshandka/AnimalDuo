# AnimalDuo Builder

The **Mac builder 1.4.3** includes a private Python interpreter, its packages, the .NET 10 runtime, the prebuilt reader, SPIRV-Cross and zstd. Windows remains at 1.4.2. Both generate app build 3.0.86 for game version 3.0.3. Existing 1.4.2 outputs do not need rebuilding for this packaging change.

[Mac 1.4.3 DMG](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.3/AnimalDuo-Builder-1.4.3-macOS-arm64.dmg) · [Windows x64 1.4.2 preview (ZIP)](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.3/AnimalDuo-Builder-1.4.2-Windows-x64-Preview.zip)

[SHA-256](SHA256SUMS) · [Release notes](../RELEASES/1.4.3.md)

**Install 1.4.3 from the DMG.** Open the disk image and drag **AnimalDuo 转译助手** to **Applications**. Eject the image, then launch the installed copy. The disk image is read-only. Updates require write access to the containing folder, so use `~/Applications` if necessary.

[Mac 中文说明](Mac/README.txt) · [Windows 中文说明](Windows/README.txt)

Build a private **AnimalDuo 3.0.86** app locally. The Mac client offers native Apple Silicon output for **macOS 27+** and an unsigned IPA for **iOS 26 / iPadOS 26** or later. The Windows preview builds mobile IPAs only.

| Choose local files | Building a native Mac app |
| --- | --- |
| ![Start screen of the macOS builder](images/builder.png) | ![macOS progress preview using sample folder names](images/progress.png) |

Both screenshots show the 1.4.3 Mac builder. The progress example uses a sample folder name and simulated values.

## Upgrading from 1.4.1 or earlier

Build a full app from your local inputs. The shader libraries carry a new chain stamp and must match the host. Keep a backup of your current saves before switching builds.

## Mac builder updates

The Mac builder is maintained by Poshanka. Its footer opens the [AnimalDuo repository](https://github.com/Poshandka/AnimalDuo) and the [author’s Xiaohongshu page](https://xhslink.com/o/3VwQf1aEJ3h) on demand.

Click the version badge or press ⌘U to check the public GitHub release API. If the API is unavailable, the builder can follow the official latest-release redirect. Choose **下载并更新** to download, verify, replace and reopen this copy of the builder. The check never sends local files, paths or credentials. Select inputs again after restarting. Keep inputs, saves and generated apps outside the builder bundle.

The updater fetches an archive and its detached Ed25519 signature from the same stable release. You only need the DMG for a manual install.

To check the DMG, run `shasum -a 256 AnimalDuo-Builder-1.4.3-macOS-arm64.dmg` in your download folder. Compare the result with the DMG entry in [SHA256SUMS](SHA256SUMS).

The updater verifies the signature before extraction, checks the app identity, version, minimum OS and code signature, then swaps the staged app with the original on the same volume. It attempts to restore the original if launch fails. Updates are blocked while building or installing components. Use the release page for a manual download if the volume is read-only, lacks atomic exchange support or the signature is missing.

### Signing a Mac builder update

Keep the exact public key in `Mac/UpdateKey.pub` across releases. The maintainer's signing tool is separate from the distributed builder. Run it on the signing Mac with its existing login Keychain item. Review the resource-free ZIP and checksum before signing. Never sign a game output or upload the signing key. From `desktop/Mac`, use the following commands with an external build directory.

```sh
xcrun swiftc -O -module-cache-path "$CLANG_MODULE_CACHE_PATH" SignUpdate.swift -o "$BUILD_DIR/animalduo-sign-update"
"$BUILD_DIR/animalduo-sign-update" sign "$RELEASE_DIR/AnimalDuo-Builder-$VERSION-macOS-arm64.zip"
```

Package the exact app from the signed ZIP in `AnimalDuo-Builder-VERSION-macOS-arm64.dmg` with an Applications shortcut. Mount the image read-only, copy the app, eject the image, and compare all file contents and executable bits with the signed ZIP. Publish the DMG, `AnimalDuo-Builder-VERSION-macOS-arm64.zip`, its `.zip.sig`, the source archive and `SHA256SUMS` together under the matching stable version tag. The detached signature applies only to the ZIP. A missing private key requires manual distribution of a new trust anchor. Use `init` only to bootstrap a separate project before shipping its first trusted build.

## Mac setup assistant

Open **安装向导** before choosing any files. If a required external component is missing, the same panel opens during preflight. It preserves your selections.

- Install or update [Xcode in the Mac App Store](https://apps.apple.com/app/xcode/id497799835), open it to complete first launch and confirm the license, or choose an existing Xcode app. This choice applies only to the builder session.
- The Mac target checks the macOS SDK and native build tools. IPA generation checks both macOS and iOS SDKs. Manage platform support under Xcode → Settings → Components.
- **下载并安装 Metal** starts the [Apple Metal Toolchain installer](https://developer.apple.com/documentation/xcode/downloading-and-installing-additional-xcode-components) only when you click it. The assistant displays progress when supplied by Xcode and verifies the compiler by compiling and linking a small shader. You can cancel the download or install from Xcode.
- If Arial Unicode is unavailable, open Font Book or select a local TTF or TTC containing TrueType outlines and Chinese glyphs.
- Return to the assistant to recheck. After the checks pass, return to the main screen to start a build. Signing and installation of the resulting IPA remain separate.

## Choosing a target on Mac

- Choose **Mac 原生应用** on macOS 27 or later with the macOS 27 SDK. Use the same local inputs as for iOS. **检查环境** tests the compiler, Metal and local signing on the chosen output volume. Select **生成 Mac 应用** to compile the native host and the Mac shader libraries. The builder verifies the app before publishing it under a new name. You can launch it with **打开游戏** or directly in Finder.
- The Mac app uses the existing save directory at `~/Library/Application Support/nxnative/01006F8002326000/save`. Back up first. Run only one copy of the game at a time. The app includes your personal inputs and is ad hoc signed for local use. Keep it private.
- The Mac builder starts with **iPhone / iPad** selected each time. This generates the unsigned IPA. The Windows builder stays IPA-only. The command line still defaults to an IPA. Pass `--target mac-app` to `verify-tool`, `check` or `convert` for native output.

### Rebuilding the Mac tool from source

Maintainers build the arm64 runtime on an Apple Silicon Mac with Python 3.14, the .NET 10 SDK and Xcode. Users of the packaged assistant can skip these steps.

From `desktop`, use the [pinned 1.4 Mac archive](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4/AnimalDuo-Builder-1.4-macOS-arm64.zip) for the launcher resources. Pass the tools folder of the verified 1.4.2 Mac archive as `--packages`. The two engine package hashes must match `src/packages.json`. No player files are needed. Keep all build folders outside the source tree. Use new output directories for each build and retain the download cache.

```sh
python3.14 Mac/runtime.py /path/to/cache /path/to/runtime --download
python3.14 Mac/build.py /path/to/AnimalDuo-Builder-1.4-macOS-arm64.zip /path/to/new-build \
  --runtime /path/to/runtime --packages /path/to/verified/Contents/Resources/tools
python3.14 -m unittest discover -s tests -p 'test_*.py'
```

Omit `--download` to use the pinned archives already in the cache. The .NET build also needs the reader's NuGet package in its cache or an available package source. The Mac package version is in `Mac/VERSION`. The builder checks the private file manifest and the 200,000,000-byte app budget before delivery. To test from a freshly unpacked copy, run its `Contents/MacOS/AnimalDuoHelper` executable with `verify-tool --target ios --output /path/to/scratch` and again with `--target mac-app` on macOS 27+. A writable scratch directory must exist. The checks exercise Metal for the selected target, the private runtimes, the reader, the translator and, for a Mac target, local compilation and signing.

## Before you start

- **Windows 10/11 x64**. Extract the entire archive. Keep `AnimalDuo.exe`, `Island` and `tools` together. The bundle includes private copies of Python, .NET Desktop and SPIRV-Cross. Install [Metal Developer Tools for Windows](https://developer.apple.com/metal/tools/) separately. If detection fails, set `ANIMALDUO_METAL_BIN` to the folder containing `metal.exe` and `metallib.exe` and restart the app. A Windows user can run the builder without a Mac. End-to-end conversion on Windows is still experimental.
- **Apple Silicon, macOS 14+**. The desktop app is ad hoc signed and has no Apple notarization. Install Xcode and the Metal toolchain. The 1.4.3 Mac package runs its own bundled tools and does not require Homebrew, pip, a separate Python installation or a .NET SDK. Keep its app bundle intact. If verification reports a damaged runtime, unpack a clean copy. The installed Xcode and SDK may require a newer OS than the desktop UI.
- Use only your own authorized inputs. These downloads contain no game files, game icons, private resident templates, saves, console keys, signing credentials or Apple SDKs. Keep all private files outside the project and the installed builder.

## Build on your computer

1. Compare the download's SHA-256 against [the pinned digests](SHA256SUMS). Use `Get-FileHash` in PowerShell or `shasum -a 256` in Terminal.
2. Put your base game, matching **3.0.3** update (`v2228224`) and optional DLC in one folder. Use standard NSP or XCI inputs. Extract ordinary archives first.
3. On Mac, choose the target, then click the dashed area or drop a game folder onto it. The builder looks for your local key file in that folder. Open **文件设置** to change the key file or destination. On Windows, use the three file selectors. Allow **at least 32 GiB free** at the destination. Prefer APFS on Mac and a short local path on NTFS or exFAT on Windows.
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
xcrun swiftc -target arm64-apple-macos14.0 -swift-version 5 -parse-as-library -O Mac/Main.swift Mac/Guide.swift Mac/Updates.swift Mac/Upgrade.swift Island/Sketch.swift -o build/AnimalDuoHelper
xcrun swiftc -parse-as-library Mac/Updates.swift tests/MacUpdateTests.swift -o build/UpdateTests
build/UpdateTests
xcrun swiftc -parse-as-library Mac/Updates.swift Mac/Upgrade.swift tests/MacUpgradeTests.swift -o build/UpgradeTests
# Use a previously verified ZIP with a matching .zip.sig beside it, an unpacked copy and an empty scratch directory.
build/UpgradeTests "$BUILDER_ZIP" "$UNPACKED_APP" "$SCRATCH_DIR"
xcrun swiftc -parse-as-library Island/IconBuild.swift Island/Sketch.swift -o build/IconBuild
build/IconBuild "$PWD"
iconutil -c icns temp/Helper.iconset -o build/Helper.icns
```

On Windows, run the archive test from PowerShell 7. It checks the pinned archive, its file manifest, the blank host, Python modules, native .NET components, SPIRV-Cross and the main window. It needs no game files or Metal SDK. It opens and closes only its own temporary copy.

```powershell
./tests/windows_smoke.ps1 -Archive C:\Downloads\AnimalDuo-Builder-1.4.2-Windows-x64-Preview.zip
```

For the Apple-only host build, start with the supplied engine source, `make_host.py` and `src` in a separate working directory. See [component notices](NOTICES.txt) for layout, licenses and dependencies. Keep the desktop release downloads, unpacked engine and generated files out of Git.
