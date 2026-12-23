# AnimalDuo Builder

The **Mac builder 1.4.4** includes a private Python interpreter, its packages, the .NET 10 runtime, the prebuilt reader, SPIRV-Cross and zstd. The Windows x64 preview is also at 1.4.4. Both generate app build 3.0.86 for game version 3.0.3. Existing 1.4.2 and 1.4.3 outputs do not need rebuilding for this packaging change.

[Mac 1.4.4 DMG](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.4/AnimalDuo-Builder-1.4.4-macOS-arm64.dmg) · [Windows x64 1.4.4 preview (ZIP)](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.4/AnimalDuo-Builder-1.4.4-Windows-x64-Preview.zip)

[SHA-256](SHA256SUMS) · [Release notes](../RELEASES/1.4.4.md)

**Install the Mac builder from the DMG.** Open the disk image and drag **AnimalDuo 转译助手** to **Applications**. Eject the image, then launch the installed copy. The disk image is read-only. Updates require write access to the containing folder, so use `~/Applications` if necessary.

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

Starting with the 1.4.4 Mac builder, manual installs and updates use the same DMG. Double-click the green book in the Finder window for the offline first-open guide. The guide stays on the disk image. Install 1.4.4 once by hand when coming from 1.4.3. When only a DMG is published, the older client can link to the release page but cannot perform the replacement.

To check the DMG, run `shasum -a 256 AnimalDuo-Builder-1.4.4-macOS-arm64.dmg` in your download folder. Compare the result with the DMG entry in [SHA256SUMS](SHA256SUMS).

The updater retrieves the detached Ed25519 signature from the matching source tag, verifies the complete DMG before mounting it read-only, copies the app, ejects the image, checks the app identity, version, minimum OS and code signature, then swaps the staged app with the original on the same volume. It attempts to restore the original if launch fails. Updates are blocked while building or installing components. Use the release page for a manual download if the volume is read-only, lacks atomic exchange support or the signature is missing.

### Signing a Mac builder update

Keep the public key in `Mac/UpdateKey.pub` across releases. From `desktop/Mac`, use an external build directory, a fresh release directory, the clean app produced by `build.py` and a Python environment with `dmgbuild==2.0.0` and `reportlab==4.4.9`. The packaging tool uses the Mac system Heiti SC fonts, regenerates the Finder layout and illustrated PDF, and checks the app, book icon and disk image. Review the DMG and its contents before signing. Never sign game output or publish the signing key.

```sh
VERSION=$(cat VERSION)
python3 installer/package.py "$BUILT_APP" "$RELEASE_DIR"
DMG="$RELEASE_DIR/AnimalDuo-Builder-$VERSION-macOS-arm64.dmg"
xcrun swiftc -O -module-cache-path "$CLANG_MODULE_CACHE_PATH" SignUpdate.swift -o "$BUILD_DIR/animalduo-sign-update"
"$BUILD_DIR/animalduo-sign-update" sign "$DMG" "$PWD/updates"
```

The maintainer tool uses the existing signing Mac’s login Keychain. Include `desktop/Mac/updates/AnimalDuo-Builder-VERSION-macOS-arm64.dmg.sig` in the source commit **before** creating the matching `vVERSION` tag. This is a public signature. The updater reads it from the tag on `raw.githubusercontent.com`. Upload only the unchanged DMG as the Mac download. Keep the signature and Mac ZIP out of the release assets. If the DMG changes, generate and verify a fresh signature before tagging. If the signature is unavailable or mismatched, automatic replacement stops. Private signing material and the signer executable stay off GitHub.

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

- **Windows 10/11 x64**. Extract the entire archive. Keep `AnimalDuo.exe`, `Island` and `tools` together. The bundle includes private copies of Python, .NET Desktop and SPIRV-Cross. Install [Metal Developer Tools for Windows](https://developer.apple.com/metal/tools/) separately. Use **安装向导** to select the folder containing `metal.exe` and `metallib.exe` and, if needed, a TTF or TTC font. The choices last for this session. A Windows user can run the builder without a Mac. End-to-end conversion on Windows is still experimental.
- **Apple Silicon, macOS 14+**. The desktop app is ad hoc signed and has no Apple notarization. Install Xcode and the Metal toolchain. The 1.4.4 Mac package runs its own bundled tools and does not require Homebrew, pip, a separate Python installation or a .NET SDK. Keep its app bundle intact. If verification reports a damaged runtime, unpack a clean copy. The installed Xcode and SDK may require a newer OS than the desktop UI.
- Use only your own authorized inputs. These downloads contain no game files, game icons, private resident templates, saves, console keys, signing credentials or Apple SDKs. Keep all private files outside the project and the installed builder.

## Build on your computer

1. Compare the download's SHA-256 against [the pinned digests](SHA256SUMS). Use `Get-FileHash` in PowerShell or `shasum -a 256` in Terminal.
2. Put your base game, matching **3.0.3** update (`v2228224`) and optional DLC in one folder. Use standard NSP or XCI inputs. Extract ordinary archives first.
3. On Mac, choose the target, then click the dashed area or drop a game folder onto it. The builder looks for your local key file in that folder. Open **文件设置** to change the key file or destination. Windows uses the same drop area and file settings. Allow **at least 32 GiB free** at the destination. Prefer APFS on Mac and a short local path on NTFS or exFAT on Windows.
4. Run **检查环境**. Choose **生成 Mac 应用** or **生成完整 IPA** and keep the computer awake. Existing outputs are preserved with numbered filenames.
5. Back up the existing save before launching the native app or installing the IPA. Sign the IPA separately with a tool that supports large files. Both outputs contain your private content. Keep them off GitHub, including in bug reports.

## Paired desktop releases

Ship Mac and Windows together at the same project version. Update `VERSION`, `desktop/Mac/VERSION` and the Windows project version in one change. Run both platform tests before publishing. Keep each public version tag in place once published.

Use the Mac installer artwork generated by `Layout.swift` and the same ReportLab environment for both PDFs. In `Mac/installer`, call `guide.render_guide(artwork_directory, version, windows=True)` with a Path containing `GuideBackground.png` and `Sprout.png`. Add the resulting `00-First-Open.pdf` to the Windows root before signing its manifest. Keep the ASCII filename compatible with the 1.4.3 updater.

Pin both installer digests in `desktop/SHA256SUMS`. From the repository root run `python3 desktop/verify_release.py /path/to/release` with Python 3.11 or later and the two verified installers. The check matches both versions, signatures' format, hashes, download links and the packaged PDF. It complements the platform signature verification tests. Run the same check against the downloaded releases. Use one Mac DMG and one Windows ZIP with no standalone signature downloads.

## Windows updates

For new installs, extract 1.4.4 into a fresh local folder. Open `00-First-Open.pdf` before launching `AnimalDuo.exe`. The green book or **F1** reopens the local guide from all three pages. If no PDF reader is available, the builder tries `README.txt`. Close the guide before updating. The installation and its parent must be writable. Keep at least 1 GiB free and store inputs and outputs elsewhere. From Windows 1.4.3 onward, click the version or use **Ctrl+U**. An update needs a newer stable GitHub release with an exact `AnimalDuo-Builder-X.Y.Z-Windows-x64-Preview.zip` asset. The Windows client asks for confirmation before downloading it.

The app verifies `SHA256SUMS.txt` with the P-256 public key embedded at build time, then verifies the exact file set and all SHA-256 digests. The manifest and its signature (`SHA256SUMS.sig`) live inside the same ZIP. A separate worker replaces the directory after the app exits, waits for the new window and attempts to restore the old version on failure. Extra files or modified files block an upgrade. Install manually in a new folder if the check fails. This update signature is independent of Authenticode.

For maintainers, compile `Windows/SignUpdate.swift` locally on a Mac. From `Windows` use `sign /path/to/SHA256SUMS.txt` with the existing login keychain entry. The UTF-8 manifest uses LF and one lowercase SHA-256 digest, two spaces and an install-relative path per line. Include every file except the manifest and signature, including `builder.json` with ID `AnimalDuo.Windows.x64` and the exact version. Store regular files under `AnimalDuo/` with no directory entries. The signer checks the pinned public key. Never ship a private key or upload it to a runner.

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
# Use a separate scratch directory. The transfer test launches and closes its own copy.
VERSION=$(cat Mac/VERSION)
SIG="Mac/updates/AnimalDuo-Builder-$VERSION-macOS-arm64.dmg.sig"
build/UpgradeTests "$DMG" "$SIG" "$BUILT_APP" "$SCRATCH_DIR"
xcrun swiftc -parse-as-library Mac/Updates.swift Mac/Upgrade.swift tests/MacDMGTransferTests.swift -o build/TransferTests
build/TransferTests "$VERSION" "$DMG" "$SIG" "$PREVIOUS_APP" "$SCRATCH_DIR"
xcrun swiftc -parse-as-library Island/IconBuild.swift Island/Sketch.swift -o build/IconBuild
build/IconBuild "$PWD"
iconutil -c icns temp/Helper.iconset -o build/Helper.icns
```

On Windows, run the archive test from PowerShell 7. It checks the pinned archive, its file manifest, the blank host, Python modules, native .NET components, SPIRV-Cross and the main window. It needs no game files or Metal SDK. It opens and closes only its own temporary copy.

```powershell
./tests/windows_smoke.ps1 -Archive C:\Downloads\AnimalDuo-Builder-1.4.4-Windows-x64-Preview.zip
```

With the .NET 10 SDK, run `dotnet run --project tests/updates/Probe.csproj -- <ZIP> 1.4.4` to exercise signed extraction and rejection cases. On Windows, run `./tests/windows_update.ps1 -Archive <ZIP> -Screens <folder>` for the three views, a live process upgrade and a failed-launch rollback. The fixtures use a temporary key and carry no player inputs.

For the Apple-only host build, start with the supplied engine source, `make_host.py` and `src` in a separate working directory. See [component notices](NOTICES.txt) for layout, licenses and dependencies. Keep the desktop release downloads, unpacked engine and generated files out of Git.
