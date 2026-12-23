"""One-page, offline first-open guide for the Mac disk image and Windows ZIP."""
from pathlib import Path

from reportlab.lib.colors import HexColor
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen.canvas import Canvas

GUIDE = "首次打开指引.pdf"
WINDOWS_GUIDE = "00-First-Open.pdf"  # The Windows 1.4.3 updater only accepts ASCII paths.
WINDOWS_HELP = "https://support.microsoft.com/zh-cn/windows/security/windows-security/app-browser-control-in-the-windows-security-app"
RELEASES = "https://github.com/Poshandka/AnimalDuo/releases"
SUPPORT = "https://support.apple.com/zh-cn/102445"
WIDTH, HEIGHT = 704, 960
COCOA, INK, GREEN = "#604934", "#70563F", "#166854"


def render_guide(folder: Path, version: str, *, windows: bool = False) -> Path:
    regular, bold = "HeitiSC", "HeitiSC-Medium"
    for face, weight in [(regular, "Light"), (bold, "Medium")]:
        file = f"/System/Library/Fonts/STHeiti {weight}.ttc"
        pdfmetrics.registerFont(TTFont(face, file, subfontIndex=1))

    output = folder / (WINDOWS_GUIDE if windows else GUIDE)
    c = Canvas(str(output), pagesize=(WIDTH, HEIGHT), pageCompression=1, invariant=1, lang="zh-CN")
    c.setTitle("AnimalDuo · Windows 首次打开指引" if windows else "AnimalDuo · Mac 首次打开指引")
    c.setAuthor("Poshanka")
    c.setCreator("AnimalDuo")
    c.drawImage(str(folder / "GuideBackground.png"), 0, 0, WIDTH, HEIGHT)

    def box(x, top, w, h, r, color):
        c.setFillColor(HexColor(color))
        c.roundRect(x, HEIGHT-top-h, w, h, r, stroke=0, fill=1)

    def text(x, y, label, size=16, face=regular, color=INK, *, center=False, right=650):
        width = pdfmetrics.stringWidth(label, face, size)
        left = x-width/2 if center else x
        if left < 35 or left+width > right:
            raise ValueError(f"Guide line overflow: {label}")
        c.setFont(face, size)
        c.setFillColor(HexColor(color))
        c.drawString(left, HEIGHT-y, label)

    def link(x, y, w, label, url):
        box(x, y, w, 32, 16, "#D8EFE2")
        text(x+w/2, y+21.5, label, 14, bold, GREEN, center=True)
        c.linkURL(url, (x, HEIGHT-y-32, x+w, HEIGHT-y), relative=0, thickness=0)

    def step(index, baseline, title, lines):
        box(55, baseline-24, 35, 35, 17.5, "#F2B74A")
        box(55, baseline-26, 35, 35, 17.5, "#FFDA69")
        text(72.5, baseline-2, str(index), 17, "Helvetica-Bold", COCOA, center=True)
        text(105, baseline, title, 21, bold, COCOA)
        for i, line in enumerate(lines):
            text(105, baseline+33+26*i, line)

    box(48, 102, 218, 35, 17.5, "#51B9A8")
    box(48, 99, 218, 35, 17.5, "#FFF9E9")
    text(157, 122, f"首次打开指引    ·    v{version}", 17, bold, GREEN, center=True)
    if windows:
        step(1, 204, "核对 Windows 安装包", [
            "从项目发布页下载 Windows x64 的 ZIP 和 SHA256SUMS。",
            "在 PowerShell 输入 Get-FileHash，留一个空格，拖入 ZIP 后按回车。",
            "将 SHA256 结果与清单里同名文件的校验值逐位比对，字母大小写不限。",
        ])
        step(2, 337, "全部提取，再打开助手", [
            "右键点击 ZIP，选择「全部提取」，放进本机可写的新文件夹。",
            "打开解压后的 AnimalDuo 文件夹，双击 AnimalDuo.exe。",
            "请保留同目录的所有文件。单独移出程序或直接在压缩包里启动会缺少组件。",
        ])
        step(3, 470, "如果 Windows 提示无法确认发布者", [
            "助手使用独立的更新签名，Windows 可能无法识别发布者。",
            "先关闭提示，核对下载来源和校验值。若系统拦截，请查看下方的",
            "微软安全说明。校验值一致只能确认文件匹配，无法保证程序安全。",
        ])
        box(104, 573, 538, 45, 18, "#D9F2E4")
        text(373, 602, "Windows 安全中心    →    应用和浏览器控制", 17, bold, GREEN, center=True)
        box(55, 638, 593, 63, 16, "#FFEADB")
        text(73, 664, "请停止安装", 16, bold, "#963F2A")
        text(179, 664, "如果来源不明、校验值不符，或系统提示有恶意软件，", 15, bold, "#963F2A")
        text(179, 686, "请勿继续。请保留系统保护，不要添加排除项。", 15, regular, "#963F2A")
        step(4, 744, "打开「安装向导」，检查转译环境", [
            "按「获取工具」前往 Apple 下载 Windows 版 Metal 工具，安装后",
            "点击「重新检查」。生成 IPA 需预留 32 GiB，安装到手机或平板前需签名。",
            "按 F1 重看本页，按 Ctrl+U 检查更新。更新前请先关闭本页。",
        ])
    else:
        step(1, 204, "核对下载的 DMG", [
            "在项目发布页找到同一版本的 SHA256SUMS。打开「终端」，输入",
            "shasum -a 256，留一个空格，把 DMG 拖进终端窗口，再按回车。",
            "对照同名文件的校验值。校验值一致只能确认文件匹配，不能证明来源可信。",
        ])
        step(2, 337, "拷贝助手，再从「应用程序」打开", [
            "把「AnimalDuo 转译助手」拖入安装窗口右侧的「应用程序」文件夹。",
            "如果没有写入权限，可以改放到个人的「应用程序」文件夹。",
            "等拷贝完成后，推出磁盘映像，再双击刚刚拷贝的助手。",
        ])
        step(3, 470, "如果 macOS 提示无法验证开发者", [
            "助手采用本机临时签名，未经 Apple 公证。如果只提示无法验证开发者",
            "或无法检查恶意软件，请先关闭提示。确认来源可信、文件未被篡改后，",
            "按下方路径找到「AnimalDuo 转译助手」，核对名称并按系统提示确认。",
        ])
        box(104, 573, 538, 45, 18, "#D9F2E4")
        text(373, 602, "系统设置    →    隐私与安全性    →    仍要打开", 17, bold, GREEN, center=True)
        box(55, 638, 593, 63, 16, "#FFEADB")
        text(73, 664, "请停止安装", 16, bold, "#963F2A")
        text(179, 664, "如果校验值不符，或系统提示应用已损坏、会损坏电脑或", 15, bold, "#963F2A")
        text(179, 686, "含有恶意软件，请勿继续。无需关闭系统安全保护。", 15, regular, "#963F2A")
        step(4, 744, "打开「安装向导」，检查转译环境", [
            "按提示检查 Xcode、Metal 和字体，给输出目录预留至少 32 GiB。",
            "默认生成 iPhone / iPad 的 IPA，安装前需要自行签名。也可以选择",
            "「Mac 原生应用」，生成和运行游戏需要 macOS 27 或更高版本。",
        ])
    box(56, 854, 592, 1.3, 0.6, "#E7DBBA")
    c.drawImage(str(folder / "Sprout.png"), 55, HEIGHT-897, 32, 30, mask="auto")
    text(92, 889, "by Poshanka", 14, "Helvetica-Bold")
    platforms = "Windows 10 / 11 x64 预览版" if windows else "Apple 芯片，macOS 14 或更高版本"
    text(59, 915, "助手适用  ·  " + platforms, 13, regular)
    link(373, 873, 124, "GitHub 发布页", RELEASES)
    if windows:
        link(506, 873, 142, "微软安全说明", WINDOWS_HELP)
    else:
        link(506, 873, 142, "Apple 安全说明", SUPPORT)
    c.showPage()
    c.save()
    return output
