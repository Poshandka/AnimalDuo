"""Build the sole Mac download from a clean app produced by Mac/build.py."""
import argparse
import os
import plistlib
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

from dmgbuild import build_dmg

from guide import GUIDE, render_guide

MAC = Path(__file__).resolve().parents[1]
ISLAND = MAC.parent / "Island"
APP = "AnimalDuo 转译助手.app"


def run(*args, cwd=None):
    subprocess.run(args, cwd=cwd, check=True)


def package(app, release):
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    version = (MAC / "VERSION").read_text().strip()
    if (app.name != APP or not re.fullmatch(r"[0-9]+(?:\.[0-9]+){1,2}", version)
            or info["CFBundleIdentifier"] != "local.animalduo.standalone-builder"
            or info["CFBundleShortVersionString"] != version
            or info["AnimalDuoUpdateKey"] != (MAC / "UpdateKey.pub").read_text().strip()):
        raise ValueError("Unexpected app, version or pinned verification key")
    run("/usr/bin/codesign", "--verify", "--strict", "--deep", app)
    release.mkdir(parents=True, exist_ok=True)
    image = release / f"AnimalDuo-Builder-{version}-macOS-arm64.dmg"
    volume = f"AnimalDuo 转译助手 {version}"
    if os.path.lexists(image) or (Path("/Volumes") / volume).exists():
        raise FileExistsError("Use a fresh release directory and eject any existing installer")

    with tempfile.TemporaryDirectory(dir=release.parent) as stage:
        stage = Path(stage)
        copy = stage / APP
        # No aliases, filesystem attributes, local timestamps or desktop litter.
        for path in sorted(app.rglob("*")):
            if path.is_symlink() or path.name == ".DS_Store" or path.name.startswith("._"):
                raise ValueError(f"Unexpected entry in the app: {path.name}")
            if path.is_dir():
                continue
            if not path.is_file():
                raise ValueError("Unexpected filesystem entry")
            target = copy / path.relative_to(app)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, target)
            target.chmod(0o755 if path.stat().st_mode & 0o111 else 0o644)
            os.utime(target, (1767225600, 1767225600))
        run("/usr/bin/codesign", "--verify", "--strict", "--deep", copy)
        run("xcrun", "swiftc", "-module-cache-path", os.environ.get("CLANG_MODULE_CACHE_PATH", str(stage / "cache")),
            ISLAND / "Sketch.swift", MAC / "installer/Layout.swift", "-o", stage / "layout")
        run(stage / "layout", ISLAND / "theme.json", version, cwd=stage)
        run("/usr/bin/tiffutil", "-cathidpicheck", "Island.png", "Island@2x.png", "-out", "Island.tiff", cwd=stage)

        guide = render_guide(stage, version)
        run(stage / "layout", ISLAND / "theme.json", "--icon", cwd=stage)

        def check(mount, _options):
            if os.readlink(Path(mount) / "Applications") != "/Applications":
                raise ValueError("Missing Applications shortcut")
            run("/usr/bin/codesign", "--verify", "--strict", "--deep", Path(mount) / APP)
            # The Finder book icon is in the resource fork. Leave the signed app intact.
            target = Path(mount) / GUIDE
            run("/usr/bin/ditto", "--rsrc", "--noacl", guide, target)
            run("xcrun", "SetFile", "-a", "E", target)
            attributes = subprocess.check_output(["/usr/bin/xattr", target]).splitlines()
            if target.read_bytes() != guide.read_bytes() or b"com.apple.ResourceFork" not in attributes:
                raise ValueError("Incomplete first-open guide or missing book icon")

        candidate = stage / image.name
        build_dmg(str(candidate), volume, settings={
            "format": "UDZO", "filesystem": "HFS+", "shrink": False, "files": [str(copy)],
            "icon": str(copy / "Contents/Resources/Helper.icns"), "symlinks": {"Applications": "/Applications"},
            "icon_locations": {APP: (172, 286), "Applications": (532, 286), GUIDE: (143, 443)},
            "background": str(stage / "Island.tiff"), "window_rect": ((150, 96), (704, 672)),
            "icon_size": 96, "text_size": 13, "show_icon_preview": False,
            "show_status_bar": False, "show_tab_view": False, "show_toolbar": False,
            "show_pathbar": False, "show_sidebar": False, "create_hook": check,
        }, lookForHiDPI=False, detach_retries=4)
        if not 0 < candidate.stat().st_size <= 150_000_000:
            raise ValueError("DMG exceeds the update download limit")
        run("/usr/bin/hdiutil", "verify", candidate)
        candidate.rename(image)
    return image


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    parser.add_argument("release", type=Path)
    args = parser.parse_args()
    print(package(args.app.resolve(), args.release.resolve()))
