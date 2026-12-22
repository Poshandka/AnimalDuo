AnimalDuo 转译助手 1.4.1  ·  Windows x64 预览版

Windows 版仅生成 IPA。生成 Mac 原生应用需要使用 Mac 版转译助手。

这个工具为 AnimalDuo 3.0.85 生成适用于 iPhone 和 iPad 的完整未签名 IPA。目标系统从 iOS 26 或 iPadOS 26 起。请只使用自己有权使用的本机文件。

首次使用

1. 完整解压到本机，例如 D:\AnimalDuo。将 AnimalDuo.exe、Island 和 tools 保留在同一目录中。
2. 在 Apple 官网的 Metal Developer Tools for Windows 一节下载安装包，使用支持 iOS 18 或更新目标的版本。下载可能要求登录 Apple 账号。
   https://developer.apple.com/metal/tools/
3. 双击 AnimalDuo.exe，点「检查环境」。程序会实际编译两段 Metal 测试代码，检查运行时、图形转译组件和空白模板。自定义安装位置时，可将包含 metal.exe 和 metallib.exe 的文件夹设为 ANIMALDUO_METAL_BIN，然后重新打开工具。

生成完整 IPA

1. 将自己的游戏本体、3.0.3 更新（v2228224）和可选 DLC 放在同一文件夹。支持标准 NSP 和 XCI 输入。请事先解压普通压缩包。工具只支持此游戏版本。
2. 将这个文件夹拖到窗口或点击「选择」。工具会查找同一文件夹中的 prod.keys，也可单独选择本机密钥。请勿将这些文件放进工具包。
3. 选择至少有 32 GiB 可用空间的本机 NTFS 或 exFAT 目录。默认保存到游戏文件夹。建议路径简短，例如 D:\Output。输出路径请避开英文逗号。
4. 点击「生成完整 IPA」。需要编译数千个着色器，耗时可能超过半小时。保留电源并避免待机。结束时会检查程序模块、安装清单、Metal 库和每个压缩条目。重名文件自动加序号。
5. 在「打开文件夹」中找到 AnimalDuo-3.0.85-Standalone.ipa。请在安装前备份设备存档，并自行完成正常签名和安装。生成的 IPA 已包含个人导入的内容，约 11 GB，勿上传或分发。

使用范围

• Windows 10/11 x64 预览版。随附私有 Python、.NET 桌面运行时和 SPIRV-Cross。用户端无需 Mac、Xcode、远程编译或云端上传。需要单独安装 Apple 的 Windows 版 Metal 工具。
• 工具包含空白 iOS 程序、开源组件和适配参数。没有游戏程序、游戏图像、资源包、预编译游戏着色器、用户密钥、存档、证书或 Apple SDK。构建工作目录位于所选输出目录内，正常结束时自动移除。
• 保留原应用启动设置、触控与副屏。此版不附带游戏图标和岛民管理所需的第三方模板。已在 Mac 上完成转译验证。Windows 版仍处预览阶段，完整转译与生成后的真机安装尚待验证。
• 输出为个人未签名 IPA，签名有效期、安装工具的大文件支持和设备兼容性需要另行确认。签名安装完成后，单机游玩无需保持电脑连接。
• 依赖和许可证见 NOTICES.txt。若在系统未启用中文字体的电脑上显示缺字，可用 ANIMALDUO_FONT 指向有权使用的本机中文 TTF 或 TTC 字体。
