# AnimalDuo 转译助手 1.2.1 · Desktop Builder

[Windows x64 预览版](https://github.com/Poshandka/AnimalDuo/releases/download/builder-v1.2.1/AnimalDuo-Builder-1.2.1-Windows-x64-Preview.zip) · [Apple Silicon Mac](https://github.com/Poshandka/AnimalDuo/releases/download/builder-v1.2.1/AnimalDuo-Builder-1.2.1-macOS-arm64.zip) · [SHA-256](https://github.com/Poshandka/AnimalDuo/releases/download/builder-v1.2.1/SHA256SUMS) · [源码与构建说明](https://github.com/Poshandka/AnimalDuo/tree/builder-v1.2.1/desktop)

这是独立编号的桌面工具。它在本机生成适用于 iPhone 和 iPad 的 **AnimalDuo 3.0.85 未签名 IPA**，要求 iOS 26 或 iPadOS 26 及以上。主程序的稳定源码版本仍为 [1.3](https://github.com/Poshandka/AnimalDuo/releases/tag/v1.3)。

### 选哪个版本

- **Windows 10 / 11 x64** 用户可以在本机操作，无需 Mac。完整解压后安装 [Apple 的 Windows 版 Metal 工具](https://developer.apple.com/metal/tools/)，再打开 `AnimalDuo.exe`。工具包已内置 Python、.NET Desktop 和 SPIRV-Cross。[Windows 使用说明](https://github.com/Poshandka/AnimalDuo/blob/builder-v1.2.1/desktop/Windows/README.txt)
- **Apple Silicon Mac** 上的转译助手最低支持 macOS 14，采用本地签名，未经 Apple 公证。需自行准备 Xcode、Metal 组件、Python 3.14 及相关依赖、.NET 10 SDK、SPIRV-Cross 和 zstd。具体系统要求还取决于构建环境。[Mac 使用说明](https://github.com/Poshandka/AnimalDuo/blob/builder-v1.2.1/desktop/Mac/README.txt)

### 从导入到打包

两个平台共用原创海岛插画和图标。点击「检查环境」，把有权使用的本体、3.0.3 更新及可选 DLC 放入同一文件夹，选好本机密钥和输出目录，再点击「生成完整 IPA」。输出盘至少预留 **32 GiB**，转换结束后会校验生成的文件。

工具包只提供构建组件、开源代码和空白宿主。包内没有游戏资源、游戏图标、第三方岛民模板、密钥、存档或签名资料。生成的 IPA 约 11 GB，包含个人导入的内容，请勿上传或分发。安装前请备份存档并自行签名。

### 验证范围

- Mac 已完成从本机输入到完整 IPA 的打包和文件校验。新版界面使用相同的转译组件。
- [Windows 原生测试](https://github.com/Poshandka/AnimalDuo/actions/runs/50744975887)已核对 996 个文件，验证内置依赖和空白模板，打开并关闭了主窗口。Windows 完整 Metal 转译和本版 IPA 的真机安装仍待验证。

### English

Builder 1.2.1 brings the same original island artwork to both desktop clients. The [setup guide](https://github.com/Poshandka/AnimalDuo/tree/builder-v1.2.1/desktop) covers local inputs, platform requirements and verification. Windows needs Apple's Metal tools and can run without a Mac. Both downloads exclude game content, saves, keys and signing material. The output is an unsigned, personal IPA targeting build 3.0.85. Only the Mac conversion path has completed a full package build. Windows passed native startup and dependency tests. Device installation remains unverified.
