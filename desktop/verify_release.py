"""Check both builders together before publishing the release directory."""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import re
from xml.etree import ElementTree
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]


def require(ok, message):
    if not ok:
        raise ValueError(message)


def check_sources(root=ROOT):
    desktop = root / "desktop"
    version = (root / "VERSION").read_text().strip()
    require(re.fullmatch(r"\d+\.\d+\.\d+", version), "Invalid project release")
    mac = (desktop / "Mac/VERSION").read_text().strip()
    windows = ElementTree.parse(desktop / "Windows/AnimalDuo.csproj").findtext("PropertyGroup/Version")
    require(mac == windows == version, f"Version mismatch (project {version}, Mac {mac}, Windows {windows})")
    dmg = f"AnimalDuo-Builder-{version}-macOS-arm64.dmg"
    archive = f"AnimalDuo-Builder-{version}-Windows-x64-Preview.zip"
    signature = desktop / "Mac/updates" / (dmg + ".sig")
    require(len(base64.b64decode(signature.read_bytes().strip(), validate=True)) == 64, "Invalid Mac signature file")
    sums = {}
    for row in (desktop / "SHA256SUMS").read_text().splitlines():
        digest, name = row.split("  ", 1)
        require(name not in sums and re.fullmatch("[0-9a-f]{64}", digest), f"Invalid checksum entry {name}")
        sums[name] = digest
    require(dmg in sums and archive in sums, "Pin both installers before publishing")
    prefix = f"https://github.com/Poshandka/AnimalDuo/releases/download/v{version}/"
    for name in ("README.md", "README.en.md", "desktop/README.md", "docs/BUILD.zh-CN.md", f"RELEASES/{version}.md"):
        text = (root / name).read_text(encoding="utf-8")
        links = set(re.findall(r"\]\((https://github\.com/Poshandka/AnimalDuo/releases/download/[^)\s]+/AnimalDuo-Builder-[^)\s]+)\)", text))
        # The build instructions also pin a historical Mac ZIP for its launcher resources.
        installers = {link for link in links if link.endswith(("-macOS-arm64.dmg", "-Windows-x64-Preview.zip"))}
        require(installers == {prefix + dmg, prefix + archive}, f"Update both download links in {name}")
    return version, dmg, archive, sums


def check_packages(folder, root=ROOT):
    version, dmg, archive, sums = check_sources(root)
    installers = {p.name for p in folder.iterdir() if p.name.startswith("AnimalDuo-Builder-") or p.suffix == ".sig"}
    require(installers == {dmg, archive}, "Stage only one Mac DMG and one Windows ZIP, without sidecar signatures")
    for name in (dmg, archive):
        with (folder / name).open("rb") as stream:
            require(hashlib.file_digest(stream, "sha256").hexdigest() == sums[name], f"Unexpected package {name}")
    with ZipFile(folder / archive) as z:
        meta = json.loads(z.read("AnimalDuo/builder.json"))
        require(meta["id"] == "AnimalDuo.Windows.x64" and meta["version"] == version, "Wrong Windows build")
        guide = "00-First-Open.pdf"
        pdf = z.read("AnimalDuo/" + guide)
        entry = hashlib.sha256(pdf).hexdigest() + "  " + guide
        require(pdf.startswith(b"%PDF-") and entry in z.read("AnimalDuo/SHA256SUMS.txt").decode().splitlines(),
                "Missing first-open PDF or checksum")
        require(len(base64.b64decode(z.read("AnimalDuo/SHA256SUMS.sig").strip(), validate=True)) == 64,
                "Invalid Windows signature file")
    return version


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="Directory containing the two previously verified installers")
    print("Paired installers verified for", check_packages(parser.parse_args().folder))
