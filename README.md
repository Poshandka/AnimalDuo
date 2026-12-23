# AnimalDuo

简体中文 · [English](README.en.md) · [中文构建说明](docs/BUILD.zh-CN.md)

AnimalDuo 是面向 **iPad、iPhone 和 Apple Silicon Mac** 的动森增强开源项目，将实时地图、背包、DIY、岛民管理和存档工具整合到触控界面。

**AnimalDuo 1.4.3** 为 Mac 转译助手带来 DMG 拖放安装、组件安装向导和一键更新。游戏应用仍为 **3.0.86**，适配游戏 **3.0.3**。

项目基于 [nxnative](https://github.com/seedds/nxnative)，沿用源自 [d2r-mobile](https://github.com/jhaizhou-ops/d2r-mobile) 的原生执行方案，并集成 [Eden Duo Companions](https://github.com/igawa6/eden-duo-companions)。游戏代码经适配后在 Apple 芯片上执行，图形接口转换为 Metal。

## 下载转译助手

> 本次仅更新 Mac 转译助手。用 1.4.2 生成的 Mac 应用和 IPA 无需重建。[1.4.3 更新说明](RELEASES/1.4.3.md)

| 选择下载 | 可生成的文件 | 环境要求 |
| --- | --- | --- |
| [Mac 1.4.3（DMG）](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.3/AnimalDuo-Builder-1.4.3-macOS-arm64.dmg) | Mac 原生应用 `.app` 或 iPhone / iPad 未签名 `.ipa` | Apple 芯片，助手界面要求 macOS 14+。生成和运行 Mac 游戏要求 macOS 27+，编译另需对应 SDK 和 Metal 工具链。[Mac 使用说明](desktop/Mac/README.txt) |
| [Windows x64 预览版 1.4.2（ZIP）](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.3/AnimalDuo-Builder-1.4.2-Windows-x64-Preview.zip) | iPhone / iPad 未签名 `.ipa` | Windows 10/11 x64，需安装 [Apple 的 Windows 版 Metal 工具](https://developer.apple.com/metal/tools/)。无需 Mac，完整转译仍待 Windows 实测。 |

### 在 Mac 上开始

1. 打开 DMG（约 60.5 MB），把「AnimalDuo 转译助手」拖到「应用程序」。复制完成后推出磁盘映像，从「应用程序」启动助手。安装后约占 155 MB，已内置 Python 和 .NET 运行时。
2. 打开**安装向导**检查 Xcode、平台 SDK、Metal 和字体，按照提示补齐缺少的组件。
3. 在同一文件夹中准备自己有权使用的本体、3.0.3 更新和可选 DLC。拖入文件夹后，助手会自动查找同目录的 `prod.keys`。在**文件设置**中可另选密钥和保存位置。输出位置至少预留 **32 GiB**。
4. 默认选择 **iPhone / iPad**，也可切换到 **Mac 原生应用**。点击「检查环境」，再生成对应文件。IPA 需自行签名安装，Mac 版完成后可直接点击「打开游戏」。

| 启动界面，默认生成 IPA | Mac 转译进度，使用示例数据 |
| --- | --- |
| ![Mac 助手的游戏文件夹和平台选择](desktop/images/builder.png) | ![Mac 应用的编译阶段、百分比和用时](desktop/images/progress.png) |

### 以后如何更新助手

点击顶部版本号或按 **⌘U**。有新正式版时，选择「下载并更新」，助手会下载新版 ZIP 和配套的 `.zip.sig`，验证签名后替换自身并重新打开。下载期间可以取消。签名缺失或验证失败会停止安装，新版启动失败时会尝试恢复旧版。转译和组件安装期间不能替换助手。

请从本机可写的文件夹启动助手。磁盘映像是只读的，无法在其中更新。如果「应用程序」需要管理员授权，可把助手放在个人目录的 `~/Applications`。

更新助手不会改动已生成的游戏和存档。Mac 助手和生成的 Mac 应用采用本机临时签名，未经 Apple 公证。请把游戏、存档和密钥放在助手应用包外。公开下载不含这些文件，个人生成的应用和 IPA 请勿分发。[使用说明](desktop/README.md) · [下载校验值](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.3/SHA256SUMS)

## 主要功能

| 功能 | 内容 |
|---|---|
| 竖屏双屏 | iPad 和 Duo 展开竖屏时主副屏各占一半，横屏铺满游戏；保留完整画面模式。 |
| 本机六页副屏 | 地图、背包、生物图鉴、DIY、今日信息、狸端机；查看位置、岛民、物品、材料和部分每日任务。 |
| 手机远程副屏 | 手机通过局域网连接正在运行游戏的 Mac 或 iPad，查看地图、背包、图鉴和 DIY；手机端无需本地游戏资源或存档。 |
| 背包操作 | 点选或拖动交换物品、分类整理，调用游戏原生的使用、装备、摆放及拆分菜单，并通过游戏保存。 |
| 屏幕按键 | 在副屏左右两侧分布，横竖屏分别调整位置、大小、透明度、死区和左摇杆慢走区。默认 3D 且持续显示，可选 2D、淡化或隐藏。 |
| 原生触控 | 已适配的游戏内键盘与公告栏绘画接收屏幕触摸；横屏在原生操作期间让出按键，竖屏保留下方按键。 |
| 岛民管理 | 417 位普通动物，中英文搜索及分类筛选，替换、空地添加、删除；保留 10 位上限，修改前自动备份完整存档。 |
| 备份与云存档 | 命名备份、完整恢复，用户选择共同的 iCloud 文件夹，保存后发布完整快照，支持冲突选择、重试和本机继续。 |
| 实验性局域网 | 兼容原生移植端之间搜索、开岛、访问和返程；全员支持时可暂离等待 30／60 秒。 |
| 画面适配 | 普通 iPhone 全屏横屏、Duo 内外屏切换、按实际比例扩展渲染；保留完整画面模式。 |
| 小包更新 | 兼容版本可复用已安装的大资源。从早于 3.0.86 的游戏应用升级时，需重新生成完整应用。 |
| 性能优化 | 扩大已记录场景的着色器预热，合并重复加载，修复退休线程栈及纹理视图回收，限制副屏缓存并减少隐藏页面刷新。 |
| 平滑与诊断 | 可选平滑显示，移动端默认关闭、过热自动停用；提供帧时间、内存、温控和手柄震动诊断。 |

## 游戏应用 3.0.86 的改进（1.4.2 起）

- 修复了**进屋时偶尔卡住**的问题。多个线程同时更新资源状态时，不再互相覆盖加载结果。
- **场景切换时减少临时内存占用**，纹理集中上传结束后缩小复用缓冲区，并更快释放不用的内存池。
- Mac 和 iOS 各成功构建 9,766 个着色器，**Metal 编译警告从 2,294 条降至 0**。另有一个顶点程序仍有 5 条底层转译诊断。

在 M4 Mac 上连续测试 **2 小时**，完成 **266 次进出房屋**，平均约 **30 FPS**，没有闪退或加载超时。测试中仍出现两次短暂卡顿，最长帧间隔约 167 毫秒。iPhone 和 iPad 真机长测仍待完成。

[1.4.2 完整更新说明与实测数据](RELEASES/1.4.2.md) · [1.4.1 Mac 原生应用](RELEASES/1.4.1.md) · [1.4 手机远程副屏](RELEASES/1.4.md) · [1.3](RELEASES/1.3.md) · [1.2](RELEASES/1.2.md)

## 把手机用作 Mac／iPad 的副屏

1. 在 Mac 或 iPad 上运行支持手机副屏的版本，并进入岛屿。当前源码包含主机功能，已有本地 3.0.81 Mac 主机也可连接当前手机端。
2. Mac 打开「手机副屏 → 配对手机…」；iPad 在设置中打开「将 iPhone 用作副屏」，允许手机连接并生成验证码。
3. 手机连接同一局域网，在 App 启动设置打开「副屏模式」，选择游戏设备并输入六位验证码。两端需要允许本地网络访问。
4. 主机负责执行物品操作与保存进度。iPad 共享时保持游戏在前台；断线后会重新连接，iPad 本地副屏恢复原页。

远程背包支持移动、交换与整理。远程 DIY 显示配方和材料，制作在游戏主机内完成。本机六页副屏的原生使用道具菜单沿用原有适配范围。

## 从早于 3.0.86 的游戏应用升级

1. 退出游戏并备份完整存档。保留旧应用和备份，直到确认新版本能正常读取进度。
2. 用自己的游戏 **3.0.3** 文件重新生成完整的 Mac 应用或 IPA。请勿混用旧版着色器库。详见[中文构建说明](docs/BUILD.zh-CN.md)。
3. 在新版本上确认岛屿和角色进度。使用云存档时，一次只在一台设备上游玩。若从 1.3 升级并希望使用手机副屏，记得同时更新游戏主机。

## 最低系统与芯片

| 平台 | 最低系统 | 芯片基线 |
|---|---|---|
| iPhone | iOS 26.0 | A14 仿生或更新芯片，例如 iPhone 12。 |
| iPad | iPadOS 26.0 | A14 仿生或更新的 A 系列（如 iPad Air 第 4 代），或 Apple M1 及更新的 M 系列。 |
| Apple Silicon Mac | macOS 27.0 | Apple M1 或更新的 M 系列。 |

以上是本地运行游戏的构建与渲染基线。移动端采用 Metal 4，Mac 采用项目的 macOS 27 打包基线。最低机型的实际游戏表现仍待验证；手机远程副屏无需本地游戏资源，硬件兼容性沿用本表。 [Apple Metal 兼容机型](https://support.apple.com/en-gb/102894) · [macOS 27 兼容机型](https://support.apple.com/en-us/127255)

## 平台与验证范围

| 平台 | 主要体验 | 验证边界 |
|---|---|---|
| iPad | 横屏铺满、竖屏各半、触控管理，也可向手机提供副屏 | 本机模型与生命周期检查通过；新版真机 Wi-Fi 和长时间表现仍待验证。 |
| iPhone | 本地横屏游戏，或作为 Mac／iPad 的远程副屏 | 原生 iPhone 17 模拟器完成界面、传输与布局检查；真机游戏及 Wi-Fi 验证仍待补充。 |
| Duo | 外屏横屏、内屏按窗口布局，竖屏 50/50 | 受控布局／状态检查通过；当前系统级四方向与折叠验收受模拟器启动故障限制，反向折叠绝对朝向仍有已知问题。 |
| Apple Silicon Mac | 原生游戏、共享岛屿存档，并向手机提供远程副屏 | 原生 Mac 游戏配合手机模拟器验证数据和物品操作；原生启动器不提供 Swift 岛民管理界面。 |

iPad 与 Duo 展开竖屏提供本机六页副屏；手机远程模式提供地图、背包、图鉴和 DIY 四页。iPad 和 iPhone 可在启动页管理岛民，普通 iPhone 本地游戏保持横屏。

游戏维持约 30 FPS 的目标，平滑显示不改变游戏模拟速度。预热覆盖已记录的场景，首次进入其他场景时仍可能触发编译。上述 M4 Mac 实测仅覆盖开关背包、手机和进出房屋的固定路线。

本机双进程已验证完整互访，以及房主和访客各两次暂离 4 秒后恢复。真机跨设备 Wi-Fi 与后台恢复仍待验证。云存档已检查完整快照、冲突和恢复，跨设备的 iCloud 传输仍待全面验证。同步续玩时一次只在一台设备游玩。Xbox USB 无震动仍未解决，蓝牙修复的最终游戏输出仍需确认。“我的设计”画布直接触摸尚未完成。

不支持任天堂官方在线联机、原版 Switch 互访或官方岛屿迁移。详细边界见[动森适配记录](dm/games/01006F8002326000/README.md)。

## 问题反馈

请使用[问题反馈模板](https://github.com/Poshandka/AnimalDuo/issues/new?template=bug_report.yml)，填写应用构建、设备／系统、复现步骤、预期与实际结果。公开日志前去除个人路径和设备标识；不要提交密钥、签名资料、完整存档或云快照。

## 获取源码与构建

```sh
git clone --depth 1 https://github.com/Poshandka/AnimalDuo.git
cd AnimalDuo
```

[下载 1.4.3 完整源码](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.3/AnimalDuo-1.4.3-source.zip) · [发布页及校验值](https://github.com/Poshandka/AnimalDuo/releases/tag/v1.4.3)

使用 `v1.4.3` 标签可取得固定版本，`main` 提供后续开发源码。仓库包含动森配置、运行宿主、构建工具和组件许可。构建步骤见[中文构建说明](docs/BUILD.zh-CN.md)及[英文源码说明](PUBLIC-SOURCE.md)，自动化检查以提交对应的 [GitHub Actions](https://github.com/Poshandka/AnimalDuo/actions) 为准。

请自行准备匹配的游戏本体、3.0.3 更新、所需 DLC、字体和主机密钥，并放在源码目录之外。

## 隐私与公开内容

本次发布排除个人路径、设备标识、原始设备及游戏日志、玩家存档、云存档快照、云目录书签、游戏密钥、签名私钥和本地 Git 历史。公开的更新验签公钥只用于校验发布包。保留上游作者署名、公开技术引用及各组件许可证。源码包含逐文件 SHA-256 清单；发布不会改变账号隐私设置。

---

**技术来源与开源许可**

感谢以下项目及其贡献者：

- **[d2r-mobile](https://github.com/jhaizhou-ops/d2r-mobile)**：原生执行方案及早期通用实现的技术来源。
- **[nxnative](https://github.com/seedds/nxnative)**：运行宿主、系统服务适配、图形转换与构建工具基础。
- **[Eden Duo](https://github.com/igawa6/eden-duo)** 与 **[Eden Duo Companions](https://github.com/igawa6/eden-duo-companions)**：动森副屏模块及相关界面基础。
- **[NHSE](https://github.com/kwsch/NHSE)**：存档格式参考及可选岛民、房屋模板来源。
- Ryujinx、Zstandard、libvpx、stb 等依赖项目。

各组件分别适用其许可证。d2r-mobile 与 nxnative 的相关代码采用 MIT 许可，副屏相关模块采用 GPL-3.0-or-later，其他组件依各自许可提供。包含副屏的组合程序按 GPL-3.0-or-later 的要求分发。

使用或再分发时须遵守对应许可，保留所需的版权、署名与修改声明。详见[许可证与组件声明](https://github.com/Poshandka/AnimalDuo/blob/main/LICENSES.txt)。

---

AnimalDuo 由独立开发者维护，**与 Nintendo 不存在官方隶属、合作或背书关系**。采用上游项目代码不代表由上游作者维护或提供支持。游戏名称与商标用于说明兼容对象，相关权利属于各自权利人。

项目开源许可仅覆盖相应代码及组件，不授予游戏内容、商标或其他第三方材料的使用权，也不构成绕过技术保护措施的授权。具体使用、构建和分发行为须符合适用法律及相关许可。
