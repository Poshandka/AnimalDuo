"""Assemble a resource-free Mac builder using the pinned 1.4 runtime and source files."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import plistlib
import shutil
import subprocess
import tempfile

DESKTOP = Path(__file__).resolve().parents[1]
APP = "AnimalDuo 转译助手.app"
ARCHIVE = "AnimalDuo-Builder-1.4-macOS-arm64.zip"
BASE_SHA256 = "b531694c047c6efec2980b39e0e0c2b17961772edef55e5781f7ca3a27e14024"
MAC_FILES = ("launcher.c", "pack_app.py")
SCRIPTS = ("convert.py", "host.py", "mac_app.py", "stages.py", "pack.py", "windows_metal.py")


def digest(file):
    with file.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def run(*args):
    subprocess.run(args, check=True)


def build(base, dest, packages=None):
    if digest(base) != BASE_SHA256:
        raise ValueError("Provide the official 1.4 Mac builder zip with its original checksum")
    dest.mkdir(parents=True, exist_ok=True)
    out = dest / APP
    if os.path.lexists(out):
        raise FileExistsError(out)
    with tempfile.TemporaryDirectory(dir=dest) as temp:
        app = Path(temp) / APP
        run("ditto", "-x", "-k", "--noextattr", "--noacl", base, temp)
        run("codesign", "--verify", "--strict", app)
        c = app / "Contents"
        resources = c / "Resources"
        tools = resources / "tools"
        sources = resources / "sources"
        props = plistlib.loads((c / "Info.plist").read_bytes())
        props.update(CFBundleShortVersionString=(DESKTOP.parent / "VERSION").read_text().strip(),
                     CFBundleVersion="17", NSRemovableVolumesUsageDescription="读取所选文件并在指定位置生成 Mac 应用或 IPA。")
        (c / "Info.plist").write_bytes(plistlib.dumps(props))
        manifest = json.loads((DESKTOP / "src/packages.json").read_bytes())
        # The empty host and the translator must use the same shader chain.
        # The pinned launcher archive supplies the surrounding runtime only.
        if set(manifest) != {"engine.zip", "blank-host.zip"}:
            raise ValueError("Unexpected runtime manifest")
        if packages is not None:
            for name in manifest:
                shutil.copyfile(packages / name, tools / name)
        if any(digest(tools / n) != expected for n, expected in manifest.items()):
            raise ValueError("Provide matching engine.zip and blank-host.zip with --packages")
        for name in SCRIPTS:
            shutil.copyfile(DESKTOP / "src" / name, tools / name)
        (tools / "mac").mkdir()
        for name in MAC_FILES:
            dst = tools / "mac" / name
            shutil.copyfile(DESKTOP.parent / "dm/mac" / name, dst)
            manifest["mac/" + name] = digest(dst)
        (tools / "packages.json").write_text(json.dumps(manifest, indent=2) + "\n")
        shutil.copyfile(DESKTOP / "Mac/README.txt", resources / "README.txt")
        shutil.copyfile(DESKTOP / "NOTICES.txt", resources / "NOTICES.txt")
        for name in ("Mac/Main.swift", "Windows/Program.cs", "Windows/AnimalDuo.csproj"):
            shutil.copyfile(DESKTOP / name, sources / name)
        shutil.copyfile(DESKTOP / "Island/Sketch.swift", resources / "sources/Island/Sketch.swift")
        shutil.copyfile(DESKTOP / "Island/theme.json", resources / "Island/theme.json")
        run("xcrun", "swiftc", "-target", "arm64-apple-macos14.0", "-swift-version", "5",
            "-parse-as-library", "-O", "-module-cache-path", os.environ.get("CLANG_MODULE_CACHE_PATH", str(Path(temp) / "modules")),
            DESKTOP / "Mac/Main.swift", DESKTOP / "Island/Sketch.swift", "-o", c / "MacOS/AnimalDuoHelper")
        run("codesign", "--force", "--sign", "-", "--timestamp=none", app)
        run("codesign", "--verify", "--strict", app)
        app.rename(out)
    return out


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("base", type=Path, help=ARCHIVE)
    args.add_argument("output", type=Path, help="A new or empty output directory")
    args.add_argument("--packages", type=Path, help="Directory with the version-matched, pinned engine and empty iOS host")
    options = args.parse_args()
    print(build(options.base.resolve(), options.output.resolve(), options.packages))
