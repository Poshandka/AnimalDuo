"""Preflight for the Apple tools and local font used by the packaged Mac builder.

The native window consumes stable issue codes. Probes never download components,
accept a license or switch the system-wide developer directory.
"""
import os
from pathlib import Path
import platform
import plistlib
import subprocess
import struct

import pack
from stages import InputError, emit


class SetupError(InputError):
    def __init__(self, issue, message):
        super().__init__(message)
        self.issue = issue


def probe(*args, issue, message, timeout=20):
    try:
        result = subprocess.run(list(args), capture_output=True, timeout=timeout,
                                stdin=subprocess.DEVNULL, text=True, errors="replace")
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise SetupError(issue, message) from exc
    if result.returncode != 0 or (("--find" in args or "--show-sdk-version" in args) and not result.stdout.strip()):
        raise SetupError(issue, message)
    return result.stdout.strip()


def app_for(path):
    path = Path(path)
    if path.name == "Developer" and path.parent.name == "Contents":
        path = path.parent.parent
    return path


def find_xcode():
    # Prefer an explicit selection, even if it needs repair. The standalone
    # Command Line Tools cannot supply the SDKs and Metal compiler we use.
    explicit = os.environ.get("DEVELOPER_DIR")
    if explicit:
        return app_for(explicit)
    try:
        selected = app_for(probe("/usr/bin/xcode-select", "-p", issue="xcode",
                                 message="未选择 Xcode。"))
        if selected.suffix == ".app" and selected.is_dir():
            return selected
    except SetupError:
        pass
    for path in ("/Applications/Xcode.app", os.environ.get("ANIMALDUO_XCODE_HINT")):
        if path and Path(path).is_dir():
            return Path(path)
    raise SetupError("xcode", "请在 App Store 安装完整的 Xcode，或选择已安装的版本。")


def developer_dir():
    app = find_xcode()
    dev = app / "Contents/Developer"
    bad = "请选择完整的 Xcode.app。只有命令行工具时，请先安装 Xcode。"
    try:
        info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
        if not isinstance(info, dict) or info.get("CFBundleIdentifier") != "com.apple.dt.Xcode":
            raise SetupError("select", bad)
    except (ValueError, OSError, plistlib.InvalidFileException) as exc:
        raise SetupError("select", bad) from exc
    # Check the Apple tool before passing a selected developer directory to
    # the system shims. Do not invoke an executable from an arbitrary folder.
    probe("/usr/bin/codesign", "--verify", '-R=anchor apple and identifier "com.apple.dt.xcodebuild"',
          str(dev / "usr/bin/xcodebuild"), issue="select", message=bad)
    os.environ["DEVELOPER_DIR"] = str(dev)
    if os.environ.get("ANIMALDUO_GUIDE") == "1":
        emit("developer", application=str(app))
    probe("/usr/bin/xcodebuild", "-checkFirstLaunchStatus", issue="firstLaunch",
          message="打开 Xcode，按提示确认许可并完成首次安装。完成后请回到助手。", timeout=45)
    return str(info.get("CFBundleShortVersionString", ""))


def metal_targets(mac):
    # IPA builds also use the Mac shader cache, native builds have no IOSOUT.
    return ("macosx",) if mac else ("iphoneos", "macosx")


def platform_tools(mac):
    if mac and (platform.machine() != "arm64" or int(platform.mac_ver()[0].split(".")[0]) < 27):
        raise SetupError("macOS", "生成 Mac 应用需要 macOS 27 或更高版本，也可以返回并改选 iPhone / iPad。")
    # Use system shims and the chosen Xcode. Do not inherit a custom SDK from
    # a shell, IDE or unrelated build.
    for key in ("SDKROOT", "TOOLCHAINS", "XCODE_DEFAULT_TOOLCHAIN_OVERRIDE"):
        os.environ.pop(key, None)
    required = ["xcrun", "codesign", "xcode-select", "xcodebuild"]
    if mac:
        required += ["sips", "iconutil", "xattr", "make", "ar", "clang", "clang++", "otool", "strip", "lipo"]
    for tool in required:
        if not os.access("/usr/bin/" + tool, os.X_OK):
            raise SetupError("system", f"缺少系统工具 {tool}。请检查 macOS 更新，或修复系统安装。")
    version = developer_dir()
    sdk = probe("/usr/bin/xcrun", "--sdk", "macosx", "--show-sdk-version", issue="upgrade",
                message="找不到 macOS SDK，请更新 Xcode 或选择完整的 Xcode。")
    if mac:
        major = sdk.split(".")[0]
        if not major.isdigit() or int(major) < 27:
            raise SetupError("upgrade", "生成 Mac 应用需要 macOS 27 SDK，请更新或切换 Xcode。")
        for tool in ("make", "clang", "clang++", "ld", "ar", "strip", "otool", "lipo", "vtool"):
            probe("/usr/bin/xcrun", "--find", tool, issue="tools",
                  message=f"找不到 {tool}。请完成 Xcode 的组件安装，或更新 Xcode。")
        detail = f"Xcode {version}  ·  macOS {sdk} SDK"
    else:
        ios = probe("/usr/bin/xcrun", "--sdk", "iphoneos", "--show-sdk-version", issue="iosSDK",
                    message="缺少 iOS SDK。请在 Xcode 的「设置 → 组件」中启用 iOS 支持，或更新 Xcode。")
        detail = f"Xcode {version}  ·  iOS {ios} SDK"
    emit("dependency", component="xcode", detail=detail)
    for sdk in metal_targets(mac):
        for tool in ("metal", "metallib"):
            probe("/usr/bin/xcrun", "--sdk", sdk, "--find", tool, issue="metal",
                  message="请安装 Metal 工具链。下载由 Xcode 完成，可能需要网络和系统授权。")


def check_font():
    # Decode the chosen face before reading any game inputs, not after the
    # shader job. The packer uses face zero of a TrueType collection.
    from fontTools.ttLib import TTFont, TTLibError
    try:
        font, _ = pack.fonts(os.environ.get("ANIMALDUO_FONT"))
        with TTFont(str(font), fontNumber=0, lazy=True) as face:
            if "glyf" not in face or "cmap" not in face or "head" not in face:
                raise InputError("TrueType")
    except (OSError, InputError, TTLibError, ValueError, IndexError, KeyError, struct.error) as exc:
        raise SetupError("font", "请在字体册中启用 Arial Unicode，或选择一份支持中文的 TTF / TTC 字体。") from exc
    emit("dependency", component="font", detail="已选择本机字体" if os.environ.get("ANIMALDUO_FONT")
         else "系统字体  ·  Arial Unicode")

