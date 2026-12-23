# AnimalDuo 中文构建与使用说明

[返回中文首页](../README.md) · [English source guide](../PUBLIC-SOURCE.md)

## 这是什么

要在 Mac 生成原生应用或在 Mac、Windows 生成 IPA，可先查看[桌面转译助手](../desktop/README.md)、[Windows 说明](../desktop/Windows/README.txt)和[Mac 说明](../desktop/Mac/README.txt)。下文介绍从源码构建主程序及其配套功能。

AnimalDuo 公开的是《集合啦！动物森友会》3.0.3 的 Apple 移植增强源码。游戏代码通过宿主原生执行，图形接口由 Metal 实现，iPad 竖屏副屏使用 Eden Duo 的动森模块。

**AnimalDuo 1.4.4** 对应应用构建 **3.0.86** 和游戏 **3.0.3**。 [1.4.4 更新说明](../RELEASES/1.4.4.md)

本仓库不提供游戏包、主机密钥、固件、玩家存档、生成的岛民模板或已签名安装包。构建时使用自己的匹配资源，所有提取文件和输出都应放在源码目录之外。

### 安装与更新 Mac 转译助手

下载并打开 [Mac 助手 1.4.4 的 DMG](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.4/AnimalDuo-Builder-1.4.4-macOS-arm64.dmg)。将「AnimalDuo 转译助手」拖到「应用程序」，等复制完成后推出磁盘映像，再打开已安装的助手。若「应用程序」不可写，可改用个人目录的 `~/Applications`。

打开「安装向导」检查 Xcode、SDK、Metal 和字体。助手默认选择「iPhone / iPad」，可在「文件设置」中更改密钥与输出位置。

从 1.4.3 升级到 1.4.4 时请手动安装一次。在 1.4.4 的安装窗口双击左下方的绿皮书，可以离线查看《首次打开指引》。若系统阻止打开助手，请先核对具体提示和安装包来源，再参考 [Apple 安全说明](https://support.apple.com/zh-cn/102445)。自 1.4.4 起，按 ⌘U 或点击版本号查看新版。确认后，助手从对应源码标签读取签名，下载与手动安装相同的 DMG。验签通过后只读挂载，复制助手并推出映像，再校验应用、原位替换和重新打开。下载页只需提供一个 Mac 安装包。手动安装时可用 SHA256SUMS 核对下载文件。请把个人材料保存在应用包外。

### Windows 转译助手

Windows 1.4.3 用户可按 Ctrl+U 直接升级。首次安装或从 1.4.2 升级时，将 [Windows 1.4.4 预览版 ZIP](https://github.com/Poshandka/AnimalDuo/releases/download/v1.4.4/AnimalDuo-Builder-1.4.4-Windows-x64-Preview.zip) 完整解压到新的可写文件夹。打开 `00-First-Open.pdf` 查看离线指引。在助手中可点击底部的绿皮书或按 F1 重看。如果系统没有可用的 PDF 阅读器，助手会尝试打开同目录的 `README.txt`。启动 `AnimalDuo.exe`，按「安装向导」检查 Metal 和字体，拖入文件夹，用「文件设置」调整路径，再检查环境、生成完整 IPA。Windows 仅提供移动端输出。

后续点击版本号或按 Ctrl+U 查找新版。确认后自动下载同一份 ZIP，验证包内签名与清单并替换助手。请将助手放在可写目录中，保留原始文件，个人材料放在其他位置。

### 用助手生成 Mac 应用

在 Apple 芯片 Mac 上选择「Mac 原生应用」，拖入已准备好的游戏文件夹。请在输出卷预留至少 32 GiB，建议使用 APFS。点击「检查环境」验证 macOS 27 SDK、Metal 工具和本机签名，再点「生成 Mac 应用」。生成和运行原生游戏均需要 macOS 27 或以上。助手界面本身可在 macOS 14 或以上打开。

在访达中双击生成的应用即可启动。应用为本机临时签名，未经 Apple 公证。已有的 Mac 存档沿用原目录，请先备份并避免同时运行两份游戏。需要移动端版本时切换到「iPhone / iPad」，生成 IPA 后另行签名安装。

## 平台与验证

| 平台 | 当前方案 |
| --- | --- |
| iPad | 通用 arm64 iOS 构建；竖屏为游戏加副屏，横屏为完整游戏画面及可选触控按键。 |
| iPhone | 与 iPad 共用源码；本地游戏默认全屏横屏，也可在副屏模式连接 Mac／iPad。Duo 外屏横屏、内屏按实际窗口布局，竖屏主副屏各半。 |
| Apple Silicon Mac | 原生 arm64 宿主；历史发布包使用 Apple-m1 CPU 基线，最低 macOS 27。Mac 原生启动器不提供 Swift 岛民管理界面。 |

1.4.4 沿用 1.4.2 的通用 arm64 iOS 空白模板，最低部署目标仍为 iOS 26。两小时 Mac 游戏测试记录见 [1.4.2 更新说明](../RELEASES/1.4.2.md)。移动端真机长测与跨设备联机恢复仍待验证。

## 准备环境与基础构建

在 Apple Silicon Mac 上准备 Xcode 及其命令行工具，并按[开发文档](development.md)安装构建依赖。NSP 提取、重写和着色器转换还会使用该文档列出的 .NET、Python、XcodeGen 及其他工具。

克隆仓库：

    git clone --depth 1 https://github.com/Poshandka/AnimalDuo.git
    cd AnimalDuo

查看打包脚本的完整参数：

    python3 scripts/build_ipa_from_nsp.py --help

下面是基础处理流程的示例；将示例路径换成自己的外部游戏目录与密钥文件：

    python3 scripts/build_ipa_from_nsp.py /external/game-packages -k /external/keys/prod.keys --platform mac --keep-extracted --language zh-Hans

该流程用于提取、重写、转换着色器及准备 Mac 运行所需内容。普通 iOS 打包可选择 --platform ios，可双击的 Mac 应用选择 --platform mac-app。基础命令不会替你提供岛民目录、模板或已生成的对话补丁；需要这些增强功能时，继续完成下面的准备和最终打包步骤。

通用 Mac 宿主以 Apple M1 和 macOS 27.0 为基线。使用干净的构建目录，让宿主和静态库使用相同的部署目标。

    MACOSX_DEPLOYMENT_TARGET=27.0 make -C dm/host GAME=01006F8002326000 'CFLAGS=-O1 -g -Wall -Wno-unused-function -arch arm64 -mcpu=apple-m1 -mmacosx-version-min=27.0' dmhost

## 岛民目录与初期对话补丁

岛民管理保留原版 10 位动物上限。增加动物需要已有的空住宅地块，不能把“增加岛民”理解为任意新增建筑位置。修改前应先建立完整存档备份；读盘、游戏版本、存档哈希和并发写入等检查失败时，工具会拒绝修改。

可选岛民目录由[生成脚本](../scripts/build_acnh_resident_catalog.py)从自己的 RomFS 读取；模板来自单独准备的 [NHSE cb07454 源码](https://github.com/kwsch/NHSE/tree/cb07454)。查看参数：

    python3 scripts/build_acnh_resident_catalog.py --help

生成示例：

    python3 scripts/build_acnh_resident_catalog.py /external/game/RomFS /external/game/resident_catalog.json --templates /external/NHSE/NHSE.Villagers/Resources

模板目录指向本地 NHSE 源码中的 NHSE.Villagers/Resources。使用当前版本的脚本重新生成目录可获得全部 11 种语言的默认口头禅。生成结果放在外部构建目录，并按原组件要求保留模板相关许可和对应源码。

替换最初两位岛民的性格后，原游戏的部分初期剧情分支可能缺少台词或动作。打包含岛民管理的版本前，从自己的完整 3.0.3 RomFS 生成补丁并验证：

    python3 scripts/build_acnh_starter_dialogue.py /external/game/RomFS /external/game/dialogue-overlay --report /external/game/dialogue-overlay.json --merged-romfs /external/game/dialogue-RomFS
    python3 scripts/build_acnh_starter_dialogue.py /external/game/dialogue-RomFS --verify

补丁只补缺失或空白的初期内容，保留已有非空台词及岛民的初始身份、住宅与建设状态。生成后的对话资源仍属于外部游戏构建数据。

## 最终打包

iOS 使用 [build_ipa.sh](../dm/ios/tools/build_ipa.sh)。对应功能构建需要设置以下外部输入：

| 变量 | 含义 |
| --- | --- |
| GAME | 动森基础 Title ID：01006F8002326000。 |
| W | 外部 iOS 构建工作目录。 |
| PATCHED | 对应 3.0.3 的重写后模块目录。 |
| ROMFS | 已验证的合并对话资源目录，例如 /external/game/dialogue-RomFS。 |
| MSL_IOS | 同一转换链生成的 iOS Metal 库目录。 |
| AOC | 匹配的附加内容目录。 |
| FONT_PY | 安装了字体构建依赖的 Python。 |
| DM_CONTROL_NACP | 原始游戏 control.nacp，保留游戏语言能力等元数据。 |
| DM_RESIDENT_CATALOG | 在外部生成的岛民目录 JSON。 |
| DM_RESIDENT_LICENSE | 随模板提供的许可声明文件。 |

历史通用配置还使用 DM_LANG=zh-Hans 和 DM_PSO_GPUS=none。使用准备好的 Xcode 项目构建 Release generic/platform=iOS，将 CURRENT_PROJECT_VERSION 设置为 APP_BUILD 文件中的版本，并禁用签名。Gen 目录属于构建输出。 [基础资源准备](../BUILD-RESIDENT-DIALOGUE-FIX.txt) · [开发文档](development.md)

Mac 使用 [pack_app.py](../dm/mac/pack_app.py)，传入匹配的宿主、重写模块、合并 RomFS、Mac 着色器库、配置表、字体和 DLC。需要启动时的云存档入口时使用 --cloud-save-setup。Mac 的本地临时签名与 iOS 的未签名打包是两套流程。

公开仓库不包含 Apple 签名身份或设备配置。iOS 构建产物为未签名 IPA，需要使用自己的侧载方式；更新已有安装时保持安装身份，先备份存档。

## 资源保留与薄更新

> **1.4.2 已生成的应用无需重建。** 如果游戏应用早于 3.0.86，请先备份存档，再重新生成 Mac 应用或 IPA。构建 3.0.86 使用着色器链 `60e8164af967`，不能与旧版着色器库混用。新版本确认能正常读档前，请保留旧应用和备份。

资源安装实现位于 ResourceStore.inc／ResourceInstallUI.inc，资源描述与打包工具见 dm/ios/tools/persistent_resources.py。首次安装应由自己的匹配资源生成完整描述及安装包，先完成资源校验和安装；后续兼容更新可以只更新程序并复用 Application Support 中的不可变资源。

不能用薄更新建立一份全新安装，也不能用不匹配的资源描述跳过校验。卸载或变更应用数据容器会失去保留的资源和本机数据；游戏／着色器链变化可能需要重新生成匹配资源。存档与云同步格式沿用当前实现。

## 手机远程副屏

手机端进入 App 启动设置中的「副屏模式」，无需先安装游戏资源或选择本地存档。两端使用同一局域网并允许本地网络访问。

- Mac：运行支持手机副屏的游戏包，菜单打开「手机副屏 → 配对手机…」，开启服务并生成验证码。
- iPad：设置中开启「将 iPhone 用作副屏」，允许手机连接并生成验证码；运行游戏进入岛屿后提供实时内容。
- 手机：选择游戏设备并输入六位验证码；自动发现不可用时可填写主机地址和端口。

当前远程页包括地图、背包、图鉴和 DIY。背包支持移动、交换和整理，物品使用及 DIY 制作在主机游戏中完成。主机负责保存进度。iPad 进入后台时暂停共享，回到前台后重新连接；手机断开后本地副屏恢复。

当前源码同时包含客户端和主机。已有本地 3.0.81 Mac 主机兼容当前手机端；公开 1.3 主机需更新才能提供服务。Mac 菜单及移动端文案、网络协议与库存写入边界均来自生产源码，测试使用自有模拟标签和图像。

## 游戏中的功能

**副屏与按键。** iPad 竖屏主副屏各占一半，横屏游戏铺满；下方为六页副屏，底栏置底、触控按键分布在左右两侧。1.1 默认使用 3D 按键，旧 2D 设置仅迁移一次；L3／R3 上移并保持侧框内居中；操作副屏、背包及上屏键盘或公告栏绘画时，下屏按键持续显示。横屏隐藏副屏；没有实体手柄时默认持续显示触控按键，也可在按键菜单选择自动淡化：持续操作约 8 秒后隐藏图案但仍能按原位置操作，停止约 1.5 秒后恢复。手动隐藏会关闭虚拟按键触控，与自动淡出不同。可在「按键布局」预览和调整左摇杆慢走区，横屏和竖屏分别保存。1.3 的竖屏大小调节、等比居中与紧凑底栏继续保留；1.4 收录普通 iPhone 肩键对称与手柄模式图鉴滚动修复。

**背包。** 点选物品后可调用游戏允许的原生操作；支持拖动、点选移动、交换和整理。读盘、对话、联机或物品状态变化时，操作可能暂时不可用。修改通过正常游戏保存落盘。

**云存档。** 在各设备选择同一个 iCloud Drive 文件夹。游戏运行时仍使用本机存档，成功保存后发布完整检查点；等待 iCloud 上传完成后再切换设备。两台设备分别玩出的新进度需要选择完整版本，不能自动合并。无法访问云目录时可使用本机存档继续，冲突留待下次处理。命名备份保存在当前设备，恢复前会先备份被替换的进度。

**局域网。** 需要匹配的移植版、游戏版本及本地网络权限。机场可用后，通过本地联机菜单开岛或出行。房主可选择 30／60 秒暂离等待，全部成员支持时才启用。1.2 改善短暂返回时的连接恢复，并恢复访客的副屏。iOS 提前结束进程或网络断开仍会结束登岛。Mac 主机可通过 DM_LDN_WAIT_SECONDS=60 选择较长上限。真机跨设备 Wi-Fi 验证有待补充。 [联机范围和验证](../RELEASES/1.2.md#局域网互访)

**性能记录。** 默认关闭，开启后最多记录 30 分钟真实显示帧间隔、内存和温控等状态。它是诊断工具，不会改变游戏原有 30 帧目标。

## 已知问题与反馈

目前仍有 Xbox USB 手柄无震动、部分室内／物品路径贴图维度警告，以及反复切换房屋时一次未定位的加载就绪超时。未预热的状态仍可能首次编译，现有优化不等于全部场景都不会卡顿。

1.2 源码包含 1.1 发布后的 SDK 兼容、震动测试与 Python 检查修复。远端结果按提交查看。 [GitHub Actions](https://github.com/Poshandka/AnimalDuo/actions)

完整历史测试、已修问题及待验证范围见[动森适配记录](../dm/games/01006F8002326000/README.md)。反馈问题时可提供版本、平台和操作步骤；日志应先去除个人路径等信息，不要公开密钥、签名资料或完整玩家存档。

## 许可与原作者

原 nxnative 的 MIT 声明保留；Eden Duo 副屏模块和作者编写的本地化文本采用 GPL-3.0-or-later，BC 解码等组件另有 MPL-2.0／MIT 等许可，不能将整个组合构建简单视为全部 MIT。

参见 [LICENSES.txt](../LICENSES.txt)、[Eden Duo 组件声明](../dm/third_party/eden_duo/NOTICES.txt)及[英文源码说明](../PUBLIC-SOURCE.md)。本项目与 Nintendo 或上述上游项目均无官方隶属或背书关系。
