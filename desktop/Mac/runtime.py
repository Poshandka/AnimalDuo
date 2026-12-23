"""Build a relocatable Apple Silicon runtime. Run on a maintainer Mac, never at app startup."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
import urllib.request
import zipfile

REPO = Path(__file__).resolve().parents[2]
NET = "10.0.16"
PYTHON = "3.14"
ARCHIVES = {
    "python.tar.gz": (
        "https://releases.astral.sh/github/python-build-standalone/releases/download/20261110/"
        "cpython-3.14.10%2B20261110-aarch64-apple-darwin-install_only_stripped.tar.gz",
        "f15ec3d15460dd66c2eb88639b152cd9040e7d1ece11e38bf89e8f53f0171e02"),
    f"dotnet-runtime-{NET}-osx-arm64.tar.gz": (
        f"https://builds.dotnet.microsoft.com/dotnet/Runtime/{NET}/dotnet-runtime-{NET}-osx-arm64.tar.gz",
        "fa832935df78a4fc7888645bc7adf7fa6ec402acb94b3b032e32d74904409b52"),
    "SPIRV-Cross.tar.gz": (
        "https://codeload.github.com/KhronosGroup/SPIRV-Cross/tar.gz/refs/tags/vulkan-sdk-1.4.363.0",
        "f708982e88b763ef5b0394ed468fc2c3628f68cdab89f2e7a946cd628c04e721"),
    "zstd.tar.gz": (
        "https://codeload.github.com/facebook/zstd/tar.gz/refs/tags/v1.5.7",
        "37d7284556b20954e56e1ca85b80226768902e2edabd3b649e9e72c0c9012ee3"),
}
WHEELS = {
    "capstone-5.0.9-py3-none-macosx_11_0_arm64.whl": "fc269c5082e17d7f9f265cd6980e2fdc6ab572df913951d76db0357e06b8001d",
    "fonttools-4.67.0-cp314-cp314-macosx_10_15_universal2.whl": "846982e89b1861d6c9d7fcd6567aec3fa5a10ad313e7f2076045fcd339cfbd8e",
    "lz4-4.4.5-cp314-cp314-macosx_11_0_arm64.whl": "c8e71b14938082ebaf78144f3b3917ac715f72d14c076f384a4c062df96f9df6",
}


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def inputs(cache, download):
    cache.mkdir(parents=True, exist_ok=True)
    sources = dict(ARCHIVES)
    for name, expected in WHEELS.items():
        package, version = name.split("-")[:2]
        url = ""
        if download and not (cache / name).exists():
            with urllib.request.urlopen(f"https://pypi.org/pypi/{package}/{version}/json", timeout=45) as f:
                url = next(x["url"] for x in json.load(f)["urls"] if x["filename"] == name)
            if not url.startswith("https://files.pythonhosted.org/"):
                raise ValueError("Unexpected wheel host")
        sources[name] = (url, expected)
    for name, (url, expected) in sources.items():
        path = cache / name
        if download and not path.exists():
            with tempfile.TemporaryDirectory(dir=cache) as tmp:
                part = Path(tmp) / name
                subprocess.run(["curl", "--proto", "=https", "--proto-redir", "=https", "-fsSL",
                                "--retry", "3", "--max-time", "180", "-o", part, url], check=True)
                if digest(part) != expected:
                    raise ValueError(f"Download mismatch for {name}")
                part.rename(path)
        if not path.is_file() or digest(path) != expected:
            raise ValueError(f"Missing or incorrect {name}")


def unpack(archive, out):
    with tarfile.open(archive, "r:gz") as tar:
        tar.extractall(out, filter="data")


def copy_executable(src, target):
    shutil.copyfile(src, target)
    target.chmod(0o755)


def install_python(cache, root, tmp):
    # This stripped build statically links CPython and its extension modules.
    # Keep os.py and lib-dynload as landmarks for a relocated interpreter.
    unpack(cache / "python.tar.gz", tmp)
    py = tmp / "python"
    copy_executable(py / "bin/python3.14", root / "bin/python3")
    lib = root / "lib" / f"python{PYTHON}"
    omit = {"site-packages", "__pycache__", "ensurepip", "idlelib", "tkinter", "turtledemo",
            "test", "tests", "config-3.14-darwin", "lib-dynload", "venv"}
    shutil.copytree(py / "lib" / lib.name, lib, ignore=shutil.ignore_patterns(*omit, "*.pyc"))
    (lib / "lib-dynload").mkdir()
    (lib / "lib-dynload/README.txt").write_text("Extension modules are built into this interpreter.\n")
    packages = lib / "site-packages"
    for wheel in WHEELS:
        with zipfile.ZipFile(cache / wheel) as z:
            z.extractall(packages)
    # Only arm64 is shipped. Keep upstream copyright notices and package metadata.
    for f in packages.rglob("*.so"):
        if len(subprocess.check_output(["lipo", "-archs", f], text=True).split()) > 1:
            subprocess.run(["lipo", f, "-thin", "arm64", "-output", tmp / "slice"], check=True)
            (tmp / "slice").replace(f)
    for record in packages.glob("*.dist-info/RECORD"):
        record.unlink()  # This directory is sealed with a new whole-runtime manifest.


def install_native_tools(cache, root, tmp):
    env = dict(os.environ, MACOSX_DEPLOYMENT_TARGET="14.0", PATH="/usr/bin:/bin:/usr/sbin:/sbin",
               COPYFILE_DISABLE="1")
    for key in ("CPATH", "CPLUS_INCLUDE_PATH", "LIBRARY_PATH", "LDFLAGS", "MAKEFLAGS",
                "CFLAGS", "CPPFLAGS", "CXXFLAGS", "ARCHFLAGS", "SDKROOT"):
        env.pop(key, None)
    unpack(cache / "SPIRV-Cross.tar.gz", tmp)
    cross = tmp / "SPIRV-Cross-vulkan-sdk-1.4.363.0"
    files = [p.name for p in sorted(cross.glob("*.cpp")) if p.name != "spirv_cross_c.cpp"]
    flags = ["-arch", "arm64", "-std=c++17", "-DNDEBUG", "-O2", "-g0", "-mmacosx-version-min=14.0"]
    subprocess.run(["clang++", *flags, *files, "-o", root / "bin/spirv-cross"], cwd=cross, env=env, check=True)
    shutil.copytree(cross / "LICENSES", root / "licenses/SPIRV-Cross")
    shutil.copyfile(cross / "LICENSE", root / "licenses/SPIRV-Cross/LICENSE")
    unpack(cache / "zstd.tar.gz", tmp)
    zstd = tmp / "zstd-1.5.7"
    subprocess.run(["make", "-j3", "-C", "programs", "CC=clang", "HAVE_ZLIB=0", "HAVE_LZMA=0",
                    "HAVE_LZ4=0", "ZSTD_LEGACY_SUPPORT=0", "zstd"], cwd=zstd, env=env, check=True)
    copy_executable(zstd / "programs/zstd", root / "bin/zstd")
    shutil.copyfile(zstd / "LICENSE", root / "licenses/zstd.txt")
    for name in ("zstd", "spirv-cross"):
        subprocess.run(["strip", "-x", root / "bin" / name], check=True)


def install_dotnet(cache, root, tmp):
    # Only the maintainer uses the SDK. Do not put the SDK, an obj directory,
    # package caches or a dependency on a system apphost into the distributed app.
    unpack(cache / f"dotnet-runtime-{NET}-osx-arm64.tar.gz", root / "dotnet")
    source = REPO / "dm/tools/nx_extract"
    project = tmp / "reader"
    project.mkdir()
    for name in ("nx_extract.csproj", "Program.cs"):
        shutil.copyfile(source / name, project / name)
    dest = root / "reader"
    subprocess.run(["dotnet", "build", "nx_extract.csproj", "-c", "Release", "-o", dest,
                    "--disable-build-servers", "--nologo", "-v:q", "-p:DebugType=None",
                    "-p:DebugSymbols=false", "-p:NuGetAudit=false", "-p:Deterministic=true",
                    "-p:UseAppHost=true", "-p:PathMap=" + str(project) + "=/reader"], cwd=project, check=True)
    if {p.name for p in dest.iterdir()} != {"nx_extract", "nx_extract.dll", "nx_extract.deps.json",
                                            "nx_extract.runtimeconfig.json", "LibHac.dll"}:
        raise ValueError("Unexpected files in the reader package")
    shutil.copyfile(Path(__file__).with_name("LibHac-LICENSE.txt"), root / "licenses/LibHac.txt")

def seal(root):
    # Do not depend on a developer machine's Homebrew tree or signed-in account.
    for f in sorted(root.rglob("*")):
        if f.is_symlink():
            raise ValueError(f"Unexpected link {f.name}")
        if not f.is_file():
            continue
        if f.suffix in {".so", ".dylib"} or f.name in {
                "python3", "zstd", "spirv-cross", "nx_extract", "dotnet", "createdump"}:
            subprocess.run(["codesign", "--force", "--sign", "-", "--timestamp=none", f], check=True,
                           stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
            f.chmod(0o755)
        else:
            f.chmod(0o644)
    files = {str(p.relative_to(root)): digest(p) for p in sorted(root.rglob("*")) if p.is_file()}
    (root / "manifest.json").write_text(json.dumps(files, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cache", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--download", action="store_true", help="Fetch missing pinned archives into cache")
    options = parser.parse_args()
    dest = options.output.resolve()
    cache = options.cache.resolve()
    if os.path.lexists(dest):
        raise FileExistsError(dest)
    inputs(cache, options.download)
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        stage = Path(tmp)
        root = stage / "runtime"
        (root / "bin").mkdir(parents=True)
        print("Building SPIRV-Cross and zstd", flush=True)
        install_native_tools(cache, root, stage)
        print("Packaging private Python and .NET runtimes", flush=True)
        install_python(cache, root, stage)
        install_dotnet(cache, root, stage)
        seal(root)
        root.rename(dest)
    print("Runtime bytes", sum(f.stat().st_size for f in dest.rglob("*") if f.is_file()))


if __name__ == "__main__":
    main()
