# AnimalDuo

**AnimalDuo 1.3** corresponds to application build **3.0.76** for game **3.0.3**. It improves companion interactions, refines portrait controls and the bottom dock, and puts the Today page's weather art in a circular badge. [Release notes](RELEASES/1.3.md)

[简体中文](README.md) · English · [English source guide](PUBLIC-SOURCE.md)

AnimalDuo is an experimental open-source project providing compatibility support and interface enhancements for **Animal Crossing: New Horizons 3.0.3** on **iPad, iPhone and Apple Silicon Mac**.

Its signature feature is an **iPad portrait companion display**, with live map, inventory and Critterpedia pages alongside resident management, island backups and save synchronization tools. These additions make everyday exploring, organizing and island life easier to manage with touch controls and across devices.

The project builds on **nxnative**, using the native-execution approach originating in **d2r-mobile**, and integrates the **Eden Duo** Animal Crossing companion module. Adapted game code runs natively on Apple silicon, with graphics calls translated to Metal.

## Desktop Builder 1.2.1

[Windows x64 preview](https://github.com/Poshandka/AnimalDuo/releases/download/builder-v1.2.1/AnimalDuo-Builder-1.2.1-Windows-x64-Preview.zip) · [Apple Silicon Mac](https://github.com/Poshandka/AnimalDuo/releases/download/builder-v1.2.1/AnimalDuo-Builder-1.2.1-macOS-arm64.zip) · [Setup and checksums](desktop/README.md) · [Release notes](RELEASES/builder-1.2.1.md)

Use your own authorized game files, the 3.0.3 update and local keys to build a standalone, unsigned **AnimalDuo 3.0.85** IPA for iOS 26 or iPadOS 26 and later. Allow at least 32 GiB of free space. Back up saves before signing and installing. The downloads exclude game content, keys and saves. Keep the resulting IPA private.

The Windows preview runs without a Mac and requires [Apple's Metal tools for Windows](https://developer.apple.com/metal/tools/). The Windows main window and bundled components passed native startup tests. End-to-end packaging has been validated on Mac. Builder versions are separate from the v1.3 application source release.

| Select local files | Example progress |
| --- | --- |
| ![Mac builder start screen](desktop/images/builder.png) | ![Mac builder progress with sample values](desktop/images/progress.png) |

---

**New in 1.3**

- Companion interactions refresh when the new snapshot arrives. Rapid tab changes give the current page's images priority.
- Portrait content keeps its original proportions and centers above the compact dock. Connecting a physical controller fills the companion backdrop edge to edge.
- Portrait sticks and buttons follow the size controls. The main controls are spaced more evenly down the sides, with more room between Y and A.
- Dock colors are calibrated, and the Today page shows the game's forecast art in one circular badge.

Local checks cover companion interactions, portrait controls, an unsigned iOS build and Mac startup. Physical-device switching latency has yet to be measured. [1.3 release notes](RELEASES/1.3.md)

---

**Features for everyday island life**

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
| **iPad** | Portrait companion, landscape play, touch controls and management interfaces | Physical-device and extended testing of this build remain pending |
| **iPhone** | Landscape play with touch or controller input | Physical-device and extended testing of this build remain pending |
| **Apple Silicon Mac** | Native launcher and shared island saves | Current validation is primarily on an M4 Mac |

The Mac launcher does not currently include the resident-management interface, but it can load an island save edited on another platform. See the build documentation for system, toolchain and device requirements.

The game retains its original target of approximately **30 fps**. Shader prewarming covers recorded scenes; other scenes may still require first-use compilation. Repeatedly entering and leaving houses has produced a loading timeout whose cause remains unresolved.

Official Nintendo online services, direct multiplayer with an original Switch and direct island transfer to or from a Switch are not implemented. For synchronized saves, play on only one device at a time, save normally and wait for the cloud provider to finish uploading before switching devices.

See the [Animal Crossing profile note](dm/games/01006F8002326000/README.md) for detailed test records and known issues.

---

**Get the source and build**

[Download 1.3 source](https://github.com/Poshandka/AnimalDuo/releases/tag/v1.3) · [English source and build guide](PUBLIC-SOURCE.md) · [Browse the repository](https://github.com/Poshandka/AnimalDuo)

Use the `v1.3` tag for the fixed release snapshot. The `main` branch is the development source. Commit-specific check results are available in [GitHub Actions](https://github.com/Poshandka/AnimalDuo/actions).

**The v1.3 download contains application source code.**

Both 1.2 (build 3.0.68) and 1.3 (build 3.0.76) use game 3.0.3. Back up the complete save first. Use the same installation identity and application container to reuse compatible resources. A first installation needs matching game resources.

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
