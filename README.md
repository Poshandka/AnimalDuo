# AnimalDuo

简体中文 · [English](README.en.md) · [中文构建说明](docs/BUILD.zh-CN.md)

AnimalDuo 是面向 **iPad、iPhone 和 Apple Silicon Mac** 的动森增强开源项目，将实时地图、背包、DIY、岛民管理和存档工具整合到触控界面。

**AnimalDuo 1.4.2** 修复了反复进出房屋时偶尔卡在加载画面的问题，减少场景切换时的临时内存占用，并加快内存回收。应用构建为 **3.0.86**，适配《集合啦！动物森友会》**3.0.3**。

项目基于 [nxnative](https://github.com/seedds/nxnative)，沿用源自 [d2r-mobile](https://github.com/jhaizhou-ops/d2r-mobile) 的原生执行方案，并集成 [Eden Duo Companions](https://github.com/igawa6/eden-duo-companions)。游戏代码经适配后在 Apple 芯片上执行，图形接口转换为 Metal。

[下载 1.4.2 源码](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.2/AnimalDuo-1.4.2-source.zip) · [全部下载与校验值](https://github.com/Poshandka/AnimalDuo/releases/tag/v1.4.2) · [更新说明](RELEASES/1.4.2.md) · [中文构建说明](docs/BUILD.zh-CN.md)

## 电脑转译助手 1.4.2

> **从旧版升级时，请先备份存档，再用 1.4.2 重新生成完整的 Mac 应用或 IPA。** 新程序需要配套的着色器库，仅更新转译助手不会改变已安装的游戏。

| 选择下载 | 可生成的文件 | 环境要求 |
| --- | --- | --- |
| [Apple 芯片 Mac 版](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.2/AnimalDuo-Builder-1.4.2-macOS-arm64.zip) | Mac 原生应用 `.app` 或 iPhone / iPad 未签名 `.ipa` | 助手界面需要 macOS 14+。生成和运行 Mac 游戏需要 Apple 芯片及 macOS 27+，编译另需 macOS 27 SDK、Metal 等[依赖](desktop/Mac/README.txt)。 |
| [Windows x64 预览版](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.2/AnimalDuo-Builder-1.4.2-Windows-x64-Preview.zip) | iPhone / iPad 未签名 `.ipa` | Windows 10/11 x64，需安装 [Apple 的 Windows 版 Metal 工具](https://developer.apple.com/metal/tools/)。无需 Mac，完整转译仍待 Windows 实测。 |

1. 准备自己有权使用的游戏本体、3.0.3 更新和本机密钥。输出位置至少预留 **32 GiB**，切换版本前备份存档。
2. 在 Mac 上选择目标平台，拖入游戏文件夹，点击「检查环境」。切换目标会保留已选文件。
3. 选择「生成 Mac 应用」后，可在完成页点击「打开游戏」，以后直接在访达双击。选择「生成完整 IPA」后，需自行签名并安装到 iOS 26 或 iPadOS 26 及以上的设备。

助手和源码均不含游戏资源、存档或密钥。生成的应用和 IPA 含个人导入的内容，请勿分发。[使用说明](desktop/README.md) · [下载校验值](desktop/SHA256SUMS)

| 选择目标与文件 | Mac 着色器编译进度示例 |
| --- | --- |
| ![Mac 转译助手选择原生应用或 IPA](desktop/images/builder.png) | ![Mac 转译助手用示例数据演示编译进度](desktop/images/progress.png) |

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
| 小包更新 | 兼容版本可复用已安装的大资源。1.4.2 更新了着色器库，需重新生成完整应用。 |
| 性能优化 | 扩大已记录场景的着色器预热，合并重复加载，修复退休线程栈及纹理视图回收，限制副屏缓存并减少隐藏页面刷新。 |
| 平滑与诊断 | 可选平滑显示，移动端默认关闭、过热自动停用；提供帧时间、内存、温控和手柄震动诊断。 |

## 1.4.2 更新

- 修复了**进屋时偶尔卡住**的问题。多个线程同时更新资源状态时，不再互相覆盖加载结果。
- **场景切换时减少临时内存占用**，纹理集中上传结束后缩小复用缓冲区，并更快释放不用的内存池。
- Mac 和 iOS 各成功构建 9,766 个着色器，**Metal 编译警告从 2,294 条降至 0**。另有一个顶点程序仍有 5 条底层转译诊断。

在 M4 Mac 上连续测试 **2 小时**，完成 **266 次进出房屋**，平均约 **30 FPS**，没有闪退或加载超时。测试中仍出现两次短暂卡顿，最长帧间隔约 167 毫秒。iPhone 和 iPad 真机长测仍待完成。

[1.4.2 完整更新说明与实测数据](RELEASES/1.4.2.md) · [1.4.1 Mac 原生应用](RELEASES/1.4.1.md) · [1.4 手机远程副屏](RELEASES/1.4.md) · [1.3](RELEASES/1.3.md) · [1.2](RELEASES/1.2.md)

## 把手机用作 Mac／iPad 的副屏

1. 在 Mac 或 iPad 上运行支持手机副屏的版本，并进入岛屿。1.4.2 源码包含主机功能，已有本地 3.0.81 Mac 主机也可连接当前手机端。
2. Mac 打开「手机副屏 → 配对手机…」；iPad 在设置中打开「将 iPhone 用作副屏」，允许手机连接并生成验证码。
3. 手机连接同一局域网，在 App 启动设置打开「副屏模式」，选择游戏设备并输入六位验证码。两端需要允许本地网络访问。
4. 主机负责执行物品操作与保存进度。iPad 共享时保持游戏在前台；断线后会重新连接，iPad 本地副屏恢复原页。

远程背包支持移动、交换与整理。远程 DIY 显示配方和材料，制作在游戏主机内完成。本机六页副屏的原生使用道具菜单沿用原有适配范围。

## 从旧版升级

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

使用 `v1.4.2` 标签可取得固定版本，`main` 提供后续开发源码。仓库包含动森配置、运行宿主、构建工具和组件许可。构建步骤见[中文构建说明](docs/BUILD.zh-CN.md)及[英文源码说明](PUBLIC-SOURCE.md)，自动化检查以提交对应的 [GitHub Actions](https://github.com/Poshandka/AnimalDuo/actions) 为准。

请自行准备匹配的游戏本体、3.0.3 更新、所需 DLC、字体和主机密钥，并放在源码目录之外。

## 隐私与公开内容

本次发布排除个人路径、设备标识、原始设备及游戏日志、玩家存档、云存档快照、云目录书签、密钥、签名资料和本地 Git 历史。保留上游作者署名、公开技术引用及各组件许可证。源码包含逐文件 SHA-256 清单；发布不会改变账号隐私设置。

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
