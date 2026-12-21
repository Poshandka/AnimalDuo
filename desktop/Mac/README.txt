AnimalDuo 转译助手 1.4  ·  Apple Silicon Mac

将自己有权使用的本体、3.0.3 更新和可选 DLC 放到同一文件夹。拖入文件夹，选择自己的本机密钥和输出目录，点击「生成完整 IPA」。如果游戏文件夹内已有 prod.keys，工具会自动选用。支持 NSP 和 XCI，普通压缩包请先解压。工作目录放在输出位置，建议预留至少 32 GiB。

该工具只提供开源宿主、适配参数和转换程序。生成的 IPA 包含用户自己的游戏资源，大小约 11 GB，仅供个人使用。版本为 AnimalDuo 3.0.85，目标为 iOS / iPadOS 26 及以上。请先备份现有存档，使用支持大文件的签名工具完成正常签名与安装。安装后的单机游戏无需连接电脑。此版没有单独的游戏应用图标，也没有附带岛民管理所需的第三方模板。

请准备 Python 3.14、capstone、lz4、fontTools、.NET 10 SDK、Xcode 及 Metal 工具链、spirv-cross、zstd。可以用 ANIMALDUO_PYTHON 指定含依赖的虚拟环境解释器。组件和许可证见 NOTICES.txt。此工具采用本地签名，未经 Apple 公证。
