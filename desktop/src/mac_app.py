"""Build and verify a private Apple Silicon game bundle on the user's Mac."""
from pathlib import Path
import hashlib
import os
import platform
import plistlib
import shutil
import subprocess
import sys

import host
import pack
from stages import CHAIN, MODULES, TITLE, UPDATE, emit, ensure

NAME = f"AnimalDuo-{host.VERSION}-Mac.app"
BUNDLE = host.BUNDLE + ".lan"
MIN_OS = "27.0"
GAME_VERSION = "3.0.3"
# Use the same pacing, LAN and runtime pipeline settings as the Mac release.
SETTINGS = "DM_LDN=1\nDM_PSO_MTL4=0\nDM_PSO_PREBUILD=0\nDM_PRESENT_LINK=1\nDM_FPS_TARGET=30\n"


def check_environment():
    ensure(sys.platform == "darwin" and platform.machine() == "arm64",
           "请在 Apple 芯片 Mac 上使用原生 arm64 的 Python 生成 Mac 应用。")
    ensure(int(platform.mac_ver()[0].split(".")[0]) >= 27,
           "生成和运行 Mac 应用需要 macOS 27 或更高版本。仍可选择生成 IPA。")
    ensure(all(shutil.which(tool) for tool in ("make", "clang", "clang++", "codesign", "xcrun", "otool", "strip")),
           "缺少 Mac 构建工具，请检查 Xcode 安装和开发者工具路径。")
    sdk = subprocess.run(["xcrun", "--sdk", "macosx", "--show-sdk-version"],
                         capture_output=True, text=True, timeout=30)
    major = sdk.stdout.strip().split(".")[0]
    ensure(sdk.returncode == 0 and major.isdigit() and int(major) >= 27,
           "请在 Xcode 中选择包含 macOS 27 或更新 SDK 的开发者工具。")


def probe(work):
    """Fail early on an unusable SDK, output filesystem or local signing tool."""
    source = work / "probe.c"
    exe = work / "probe"
    source.write_text("int main(void) { return 0; }\n", encoding="ascii")
    for cmd in (["xcrun", "--sdk", "macosx", "clang", "-arch", "arm64",
                 f"-mmacosx-version-min={MIN_OS}", source, "-o", exe],
                ["codesign", "--force", "--sign", "-", "--timestamp=none", exe],
                ["codesign", "--verify", "--strict", exe]):
        result = subprocess.run(cmd, capture_output=True, timeout=60)
        ensure(result.returncode == 0, "Mac 编译或本机签名检查失败，请检查 Xcode 和输出盘权限。")
    check_executable(exe)


def check_sources(repo):
    required = ("dm/mac/launcher.c", "dm/mac/pack_app.py", "dm/host/Makefile",
                "dm/host/front_mac.m", "dm/host/remote_companion_mac.m",
                "dm/third_party/eden_duo/NOTICES.txt", "LICENSES.txt")
    ensure(all((repo / name).is_file() for name in required),
           "缺少 Mac 组件，请重新解压完整的 Mac 转译助手。")


def build_host(repo, work):
    """Use the game's complete make target, including the C++ companion and libvpx."""
    emit("mac-host", percent=90, message="编译 Apple 芯片原生程序和手机副屏服务")
    folder = repo / "dm/host"
    env = dict(os.environ, MACOSX_DEPLOYMENT_TARGET=MIN_OS)
    for key in ("MAKEFLAGS", "MFLAGS", "MAKEFILES", "SDKROOT", "IPHONEOS_DEPLOYMENT_TARGET"):
        env.pop(key, None)
    logs = work / "logs"
    logs.mkdir(exist_ok=True)
    with (logs / "mac-host.log").open("wb") as log:
        status = subprocess.run(["make", "-s", "-j3", f"GAME={TITLE}", "dmhost"],
                                cwd=folder, env=env, stdout=log, stderr=subprocess.STDOUT)
        ensure(status.returncode == 0 and (folder / "dmhost").is_file(),
               "Mac 原生程序编译失败，请检查 Xcode、macOS SDK 和磁盘空间。")
        strip = subprocess.run(["strip", "-S", "-o", work / "dmhost", folder / "dmhost"],
                               stdout=log, stderr=subprocess.STDOUT)
        ensure(strip.returncode == 0, "无法生成精简的 Mac 可执行文件。")
    return work / "dmhost"


def install_sources(repo, tools, hashes):
    """The 1.4 engine is shared with Windows. Add only the two Mac-specific sources."""
    folder = repo / "dm/mac"
    sources = [tools / "mac" / name for name in ("launcher.c", "pack_app.py")]
    for source in sources:
        ensure(source.is_file() and not source.is_symlink()
               and hashlib.sha256(source.read_bytes()).hexdigest() == hashes.get("mac/" + source.name),
               "Mac 打包组件缺失或已损坏，请重新解压转译助手。")
    ensure(folder.parent.is_dir(), "Mac 引擎目录缺失，请重新解压转译助手。")
    folder.mkdir(exist_ok=True)
    for source in sources:
        shutil.copyfile(source, folder / source.name)
    check_sources(repo)


def check_executable(exe):
    ensure(exe.is_file() and not exe.is_symlink() and os.access(exe, os.X_OK),
           "Mac 应用缺少可执行文件，请使用可保存执行权限的磁盘。")
    arch = subprocess.run(["lipo", "-archs", exe], capture_output=True, text=True, timeout=15)
    target = subprocess.run(["xcrun", "vtool", "-show-build", exe],
                            capture_output=True, text=True, timeout=15)
    fields = [line.split() for line in target.stdout.splitlines()]
    ensure(arch.returncode == target.returncode == 0 and arch.stdout.strip() == "arm64"
           and ["platform", "MACOS"] in fields and ["minos", MIN_OS] in fields,
           "可执行文件没有匹配 Apple 芯片和 macOS 27，请检查编译器。")


def inventory(folder):
    """Verify copied game trees, including all optional DLC files, without following links."""
    result = {}
    for name, path in pack.walk(folder, ""):
        pack.check_path(name)
        if path is not None:
            result[name] = path.stat().st_size
    return result


def verify(app, work, facts):
    contents = app / "Contents"
    res = contents / "Resources"
    dm = res / "dm"
    info = plistlib.loads((contents / "Info.plist").read_bytes())
    expected = dict(CFBundleExecutable="nxnative", CFBundleIdentifier=BUNDLE, CFBundleVersion=host.VERSION,
                    CFBundleShortVersionString=GAME_VERSION, LSMinimumSystemVersion=MIN_OS, DMTitleID=TITLE,
                    DMLanguage="zh-Hans", DMCloudSaveSetup=True, DMFrameSmoothingDefault=True)
    ensure(all(info.get(k) == v for k, v in expected.items()), "Mac 应用信息或最低系统不匹配。")
    for exe in ("dmhost", "nxnative"):
        check_executable(contents / "MacOS" / exe)
    for name in ("dm/companion.json", "dm/shader_map.tsv", "dm/c1_full.tsv", "dm/cb_extent.tsv",
                 "dm/shader_pairs.tsv", "dm/pso_manifest.tsv", "dm/font/standard.ttf",
                 "dm/font/nintendo_ext.ttf", "romfs/" + pack.MARKER, "LICENSES.txt",
                 "zh-Hans.lproj/SaveSync.strings", "zh-Hans.lproj/RemoteCompanion.strings"):
        f = res / name
        ensure(f.is_file() and not f.is_symlink() and f.stat().st_size, "Mac 应用缺少必要资源。")
    ensure((dm / "env.txt").read_text() == SETTINGS, "Mac 应用启动选项不匹配。")
    for module in MODULES:
        for suffix in (".patched.bin", ".fixups.tsv", ".obs.tsv", ".cuts.tsv", ".gates.tsv"):
            name = module + suffix
            f = dm / name
            ensure(name in info["DMModuleFiles"] and f.is_file() and not f.is_symlink()
                   and f.stat().st_size == (work / ("patched_" + UPDATE) / name).stat().st_size,
                   "Mac 应用的程序模块不完整。")
    msl = res / "msl" / ("b-" + CHAIN)
    shaders = list(msl.glob("*_b.metallib"))
    ensure(len(shaders) == facts["shaders"] > 0, "Mac 着色器数量不匹配。")
    for f in msl.glob("*.metallib"):
        with f.open("rb") as library:
            header = library.read(24)
        ensure(header[:4] == b"MTLB" and int.from_bytes(header[16:24], "little") == f.stat().st_size,
               "Mac 着色器库不完整。")
    trees = [(work / "extract" / UPDATE / "RomFS", res / "romfs")]
    aoc = res / "aoc"
    if facts["dlc"]:
        ensure(aoc.is_dir() and sum(p.is_dir() for p in aoc.iterdir()) == facts["dlc"], "Mac 追加内容数量不一致。")
        trees.append((work / "aoc", aoc))
    else:
        ensure(not aoc.exists(), "发现未选中的追加内容。")
    for source, dest in trees:
        ensure(inventory(source) == inventory(dest), "Mac 应用的游戏资源不完整。")
    signature = subprocess.run(["codesign", "--verify", "--strict", "--deep", app], capture_output=True)
    ensure(signature.returncode == 0, "Mac 应用本机签名验证失败，请选择本机 APFS 磁盘。")
    return sum((Path(folder) / name).stat().st_size for folder, _, names in os.walk(contents)
               for name in names)


def assemble(repo, work, executable, facts, choice=None):
    emit("mac-pack", percent=92, message="准备 Mac 字体、启动选项和资源")
    game = work / "extract" / UPDATE
    output = work / NAME
    profile = repo / "dm/games" / TITLE
    pack.write_fonts(repo, work, choice)
    settings = work / "env.txt"
    settings.write_text(SETTINGS, encoding="ascii")
    cmd = [sys.executable, "-I", "-B", repo / "dm/mac/pack_app.py", output,
           "--host", executable, "--patched", work / ("patched_" + UPDATE),
           "--romfs", game / "RomFS", "--msl", work / "shader/cache" / ("b-" + CHAIN),
           "--tables", profile, "--font", work / "font", "--title-id", TITLE,
           "--name", "AnimalDuo", "--bundle-id", BUNDLE, "--lang", "zh-Hans",
           "--version", GAME_VERSION, "--build-version", host.VERSION, "--marker", pack.MARKER,
           "--env-file", settings, "--cloud-save-setup", "--smooth-default",
           "--licenses", repo / "LICENSES.txt", "--sign", "-"]
    if facts["dlc"]:
        cmd += ["--aoc", work / "aoc"]
    if (game / "icon.jpg").is_file():
        cmd += ["--icon", game / "icon.jpg"]
    pairs = work / "shader/pso_pairs.tsv"
    if pairs.is_file():
        cmd += ["--pso-pairs", pairs]
    messages = {"launcher": (93, "编译原生启动程序"), "shader": (94, "写入 Mac 着色器"),
                "game": (95, "复制游戏文件和追加内容"), "signing": (97, "为 Mac 应用进行本机签名")}
    with (work / "logs/mac-pack.log").open("w") as log:
        with subprocess.Popen(cmd, cwd=work, stdout=subprocess.PIPE, stderr=log,
                              text=True, errors="replace") as process:
            for line in process.stdout:
                if line.startswith("step: "):
                    event = line.split()[1]
                    if event in messages:
                        percent, message = messages[event]
                        emit("mac-pack", percent=percent, message=message)
            ensure(process.wait() == 0, "Mac 应用打包或签名失败，请检查 Xcode 和输出盘的可用空间及权限。")
    emit("mac-verify", percent=99, message="校验 Mac 应用、签名和全部游戏资源")
    size = verify(output, work, facts)
    return output, size
