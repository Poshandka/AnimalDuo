# AnimalDuo

**AnimalDuo 1.4.4** includes matching offline first-open guides on Mac and Windows. Each platform uses the same installer for manual installation and in-app updates. The game app stays at **3.0.86** for game version **3.0.3**. [Release notes](RELEASES/1.4.4.md)

[简体中文](README.md) · English · [English source guide](PUBLIC-SOURCE.md)

AnimalDuo is an experimental open-source project providing compatibility support and interface enhancements for **Animal Crossing: New Horizons 3.0.3** on **iPad, iPhone and Apple Silicon Mac**.

Use the **local portrait companion** on iPad or an expanded Duo display, or keep the game running on a **Mac or iPad with an iPhone as its remote companion**. Resident management, island backups and save tools remain available within their existing platform scope.

The project builds on **nxnative**, using the native-execution approach originating in **d2r-mobile**, and integrates the **Eden Duo** Animal Crossing companion module. Adapted game code runs natively on Apple silicon, with graphics calls translated to Metal.

## Desktop Builder

> Mac users upgrading from 1.4.3 need one manual install. Windows 1.4.3 users can update directly with **Ctrl+U**. Existing apps and IPAs need no rebuild.

| Download | Output | Requirements |
| --- | --- | --- |
| [Apple Silicon Mac 1.4.4 (DMG)](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.4/AnimalDuo-Builder-1.4.4-macOS-arm64.dmg) | Native Mac `.app` or unsigned mobile `.ipa` | Builder UI on macOS 14+. Native game on macOS 27+. Building the Mac app also requires the macOS 27 SDK, Metal and [build dependencies](desktop/README.md). |
| [Windows x64 preview 1.4.4 (ZIP)](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.4/AnimalDuo-Builder-1.4.4-Windows-x64-Preview.zip) | Unsigned mobile `.ipa` | Windows 10/11 x64 and [Apple's Metal tools for Windows](https://developer.apple.com/metal/tools/). Full conversion on Windows remains experimental. |

**On Mac**

1. Open the DMG (about 61.2 MB). Double-click the **green book** at the bottom left for the offline first-open guide. Drag **AnimalDuo 转译助手** to **Applications**, eject the disk image and launch the installed copy. The builder takes about 155 MB and includes Python and the .NET runtime.
2. Open **安装向导** to check Xcode, platform SDKs, Metal and fonts. Follow the prompts for any missing tools.
3. Drop a folder with your authorized base game, matching 3.0.3 update and optional DLC. Open **文件设置** to override the detected local key file or destination. Reserve **32 GiB** for output.
4. The builder starts with **iPhone / iPad** selected. Choose the native Mac target if needed, then check the environment and build. Sign the IPA separately for iOS 26 or iPadOS 26 and later.

**On Windows** extract the entire ZIP to a new writable folder. Read `00-First-Open.pdf` and launch `AnimalDuo.exe`. Click the green book at the bottom of the window or press **F1** to reopen the guide. Use **安装向导** to locate the Metal tools and choose a local font. Drop your game folder, adjust **文件设置**, check the environment and generate an unsigned IPA. Allow 32 GiB free. Sign the IPA separately.

**Windows updates** require one manual installation from 1.4.2. For later stable versions, click the version badge or press **Ctrl+U**. Confirm the download to verify the signed file manifest inside the ZIP, replace the builder and reopen it. Modified or extra files stop replacement. A failed launch triggers a rollback attempt.

**Mac updates.** Moving from 1.4.3 to 1.4.4 requires a one-time manual install. Starting with 1.4.4, click the version badge or press **⌘U** and confirm **下载并更新**. The updater reads the signature from the matching source tag, verifies the same DMG used for manual installation and mounts it read-only. It copies the builder, ejects the image, validates the app, replaces the previous copy and reopens it. Updates require a writable local folder. If the system Applications folder requires administrator access, use `~/Applications`. The updater stops on verification failure and attempts to restore the previous version if launch fails. The Mac apps are ad hoc signed and have no Apple notarization.

Keep games, keys and saves outside the builder bundle. Public downloads exclude these files. Keep generated apps and IPAs private. [Setup](desktop/README.md) · [Checksums](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.4/SHA256SUMS)

| Select local files | Example progress |
| --- | --- |
| ![Mac builder start screen](desktop/images/builder.png) | ![Mac builder progress with sample values](desktop/images/progress.png) |

---

**Game build 3.0.86, introduced in 1.4.2**

- Fixed a race that could leave room loading waiting for an optional texture request that had already finished.
- Reduced peak texture upload memory, shrank reusable buffers after bursts and sped up memory pool retirement.
- Built all 9,766 shaders for each of macOS and iOS. Metal compiler warnings fell from 2,294 to zero. Five separate translator diagnostics remain for one vertex program.

An M4 Mac completed **266 room round trips in two hours** at about **30 fps** without a crash or loading timeout. Two brief stalls remain under investigation. The longest display interval was 167 ms. Physical iPhone and iPad endurance tests remain pending. [Results and limitations](RELEASES/1.4.2.md)

**Introduced in 1.4.1**

The Mac builder can generate a standalone Apple Silicon app or an unsigned mobile IPA. It checks the toolchain and local signing, tracks shader compilation and preserves existing outputs. [1.4.1 notes](RELEASES/1.4.1.md)

**Introduced in 1.4**

- Build a personal IPA locally using the Mac or Windows desktop builder. The release includes both front ends and their original vector artwork.

- Pair a phone with a running Mac or iPad game using a six-digit code on the same local network. The phone does not need local game assets or a save.
- Browse and zoom the map; search, filter, move, swap and sort pocket items; inspect collection availability, caught/donated states, recipes and material deficits.
- Preserve the original companion style in both phone orientations. Reuse page state and artwork, avoid redundant heartbeat work and retain the last view through a transient disconnection.
- Fix controller-mode collection/DIY scrolling, startup save paths before resources exist, native settings/root presentation and regular-phone shoulder symmetry. [PR #3](https://github.com/Poshandka/AnimalDuo/pull/3)

The 1.4 checks included 320 remote page visits and controlled startup and layout tests. Physical Wi-Fi handoff and full Duo fold testing remain pending. [1.4 notes](RELEASES/1.4.md) · [1.3 history](RELEASES/1.3.md)


---

**Features for everyday island life**

- **Phone companion for Mac or iPad**
  Map, Pockets, Critterpedia and DIY are read from the running game device. Guarded moves, swaps and sorting execute on that host. Recipe crafting and native item-use menus remain on the game device.

- **iPad portrait companion**  
  Keep the full game view above and switch between Map, Pockets, Critterpedia, DIY, Today and NookPhone below, with the game and island information visible together.

- **Inventory interaction**  
  Move, swap and sort items, and use the game's native item menus. Operations check item and game state; available actions depend on the current scene.

- **Resident management**  
  Before launching the game, search, filter and replace residents from a catalog of 417 ordinary animal residents. Add a resident to an existing vacant housing plot, or remove one while retaining the plot. The original ten-animal limit remains, and every edit first backs up the complete save.

- **Island backups and restore**  
  Create named checkpoints, browse backup history and restore a complete island. The current files are preserved before recovery. Restoring rolls back both player and island progress.

- **Save synchronization tools**  
  Share complete checkpoints through a common cloud folder selected by the user, with conflict selection and a local offline option. Actual cross-device cloud transfer remains unverified; two independently progressed saves cannot be merged automatically.

- **Experimental local multiplayer**  
  Matching builds and game versions provide island discovery, hosting, visits and return trips. Compatible rooms can wait for a brief absence, with 30 seconds by default or 60 seconds selected by the host.

- **Touch and controller support**  
  Use physical controllers, supported haptics, separate portrait and landscape touch layouts, and manual control visibility or automatic fade. Companion refreshes, shader prewarming, caches and graphics resource management continue to receive improvements.

AnimalDuo's adaptation work focuses on the Apple companion presentation, inventory interaction, resident and save management, touch layouts and runtime fixes. The underlying execution framework and companion modules are credited below.

---

**Minimum system and chip requirements**

| Platform | Minimum system | Chip baseline |
|---|---|---|
| iPhone | iOS 26.0 | A14 Bionic or newer, starting with iPhone 12. |
| iPad | iPadOS 26.0 | A14 Bionic or later A-series chip, or Apple M1 or later M-series chip. The fourth-generation iPad Air uses A14 Bionic. |
| Apple Silicon Mac | macOS 27.0 | Apple M1 or newer M-series. |

The mobile chip baseline follows the renderer's Metal 4 requirement. The Mac row uses the project's packaging baseline. Gameplay on the minimum hardware remains to be verified. [Apple Metal compatibility](https://support.apple.com/en-gb/102894) · [macOS 27 compatibility](https://support.apple.com/en-us/127255)

**Platforms and validation scope**

| Target platform | Main experience | Current validation |
|---|---|---|
| **iPad** | Local portrait companion, landscape play, management and remote-phone hosting | Native model/lifecycle checks pass; physical Wi-Fi and extended testing remain pending |
| **iPhone** | Local landscape play or remote companion mode | Simulator UI, transport and controlled layout checks pass; physical-device acceptance remains pending |
| **Duo** | Landscape cover and adaptive inner layout with a portrait half split | Current four-direction/fold acceptance is blocked by simulator startup; controlled layout checks do not clear cross-fold heading issues |
| **Apple Silicon Mac** | Native game, shared island saves and remote-phone host | Local native-game and simulator-client validation on an M4 Mac |

The Mac launcher does not include the Swift resident-management interface. It can load an island save edited on another platform and serve its running game data to a paired phone. See the build documentation for system, toolchain and device requirements.

The game targets approximately **30 fps**. Shader prewarming covers recorded scenes. Other scenes can still trigger first-use compilation. The M4 run covered inventory, phone and repeated room transitions.

Official Nintendo online services, direct multiplayer with an original Switch and direct island transfer to or from a Switch are not implemented. For synchronized saves, play on only one device at a time, save normally and wait for the cloud provider to finish uploading before switching devices.

See the [Animal Crossing profile note](dm/games/01006F8002326000/README.md) for detailed test records and known issues.

---

**Use an iPhone as the companion**

1. Run a compatible game host on Mac or iPad and enter the island. The current source includes the host. The existing local 3.0.81 Mac host is also compatible.
2. On Mac, choose **Phone companion → Pair phone…**. On iPad, enable **iPhone companion for iPad** and generate a code.
3. On the phone, open **Companion mode** in startup settings, select the game device and enter its six-digit code. Allow Local Network access on both devices.
4. Keep the host game running. iPad sharing pauses in the background and reconnects on return; its local companion returns when the phone disconnects.

The host executes inventory changes and saves progress. Remote DIY provides recipe and material information; crafting takes place in the game.

---

**Get the source and build**

[Download 1.4.4 source](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.4/AnimalDuo-1.4.4-source.zip) · [All downloads and checksums](https://github.com/Poshandka/AnimalDuo/releases/tag/v1.4.4) · [English source and build guide](PUBLIC-SOURCE.md) · [Browse the repository](https://github.com/Poshandka/AnimalDuo)

The linked source ZIP includes the Windows 1.4.4 addendum. The `v1.4.4` tag retains the original Mac release and update signature. The `main` branch is the development source. Commit-specific check results are available in [GitHub Actions](https://github.com/Poshandka/AnimalDuo/actions).

**The source archive contains the host and desktop clients. Build your Mac app or mobile IPA locally.**

Back up the entire save before switching builds. Keep your previous installation until you verify the island and player progress in the rebuilt app. The public 1.3 host predates phone-companion hosting, so upgrade the host as well if you want to pair a phone.

Report problems with the [issue form](https://github.com/Poshandka/AnimalDuo/issues/new?template=bug_report.yml), including build, device/system and reproduction steps. Redact personal paths and device identifiers; do not attach saves, keys or signing material.

Supply the base game, 3.0.3 update, any required DLC and console keys separately, and keep them outside the source directory. The public source archive does not include these inputs, player saves or private signing material.

For build inputs and optional features, start with the [English source guide](PUBLIC-SOURCE.md). The [development guide](docs/development.md) covers the build pipeline and its options; a [Chinese build guide](docs/BUILD.zh-CN.md) is also available.

---

**Technical foundations and open-source licenses**

Thanks to these projects and their contributors:

- **[d2r-mobile](https://github.com/jhaizhou-ops/d2r-mobile)**: the native-execution approach and early generic implementation. nxnative started from its generic NSO rewriter, Horizon host, NVN-on-Metal layer and iOS shell.
- **[nxnative](https://github.com/seedds/nxnative)**: the execution host, system-service adaptation, graphics translation and build tools. This snapshot uses upstream revision `b7a5cd43453722d448e07407d88a9c05ed294492` as its base.
- **[Eden Duo](https://github.com/igawa6/eden-duo)** and **[Eden Duo Companions](https://github.com/igawa6/eden-duo-companions)**: the Animal Crossing companion module and interface foundations.
- **[NHSE](https://github.com/kwsch/NHSE)**: save-format references and optional resident and house templates.
- Ryujinx, Zstandard, libvpx, stb and the other dependencies acknowledged below and in the component notices.

<details>
<summary>Further upstream acknowledgements</summary>

- **Ryujinx** (MIT): its `Ryujinx.Graphics.Shader`, `Ryujinx.Common` and `Spv.Generator` 1.3.2 libraries translate Maxwell shaders to SPIR-V. Its kernel and service implementations also provide a behavior reference. Local changes are recorded in [its README](dm/third_party/ryujinx/README.md).
- **[Atmosphère](https://github.com/Atmosphere-NX/Atmosphere)**: mesosphère provides a reference for Horizon synchronization semantics, including address arbitration and condition variables.
- **yuzu**: Maxwell instruction encodings for the shader reference tool and a cross-check for kernel behavior.
- **[LibHac](https://github.com/Thealexbarney/LibHac)**: reads NSPs and layers updates over the base game in `dm/tools/nx_extract`. **hactool** was used for the initial extractions.
- **[SPIRV-Cross](https://github.com/KhronosGroup/SPIRV-Cross)**: translates SPIR-V to Metal Shading Language. **[glslang](https://github.com/KhronosGroup/glslang)** compiles GLSL to SPIR-V for the generic OpenGL path.
- **deko3d** (zlib): the texture layout size algorithm ported into `dm/gfx/nvn/nvn_tex.c`.
- **libvpx**, **stb_vorbis**, the **Vulkan headers** and **NVIDIA FLIP**: vendored components with their own licenses, documented in the [third-party component list](dm/third_party/README.md).
- **Capstone**, **lz4**, **fontTools** and **XcodeGen**: tools used by the build.

</details>

Each component is governed by its own license. Relevant d2r-mobile and nxnative code is MIT-licensed; companion modules are GPL-3.0-or-later; other components retain their respective licenses. Combined programs that include the companion are distributed under the requirements of GPL-3.0-or-later.

Use and redistribution must comply with the applicable licenses and retain the required copyright, attribution and modification notices. See [licenses and component notices](LICENSES.txt) and the [companion integration notices](dm/third_party/eden_duo/NOTICES.txt).

---

AnimalDuo is independently maintained and **is not affiliated with, partnered with or endorsed by Nintendo**. Using upstream code does not imply maintenance or support by upstream authors. Game names and trademarks identify the compatibility target; the respective rights belong to their owners.

The project's open-source licenses cover only the relevant code and components. They do not grant rights to game content, trademarks or other third-party material, or authorize circumvention of technical protection measures. Use, building and distribution must comply with applicable law and licenses.
