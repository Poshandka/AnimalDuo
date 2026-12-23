"""Activate and validate the private Apple Silicon toolchain for a single job."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

from stages import ensure, InputError


def digest(file):
    with file.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def verify_manifest(tools):
    root = tools / "runtime"
    index = root / "manifest.json"
    error = "内置组件不完整或已损坏，请重新解压整个 Mac 转译助手。"
    try:
        pins = json.loads((tools / "packages.json").read_text())
        ensure(not root.is_symlink() and not index.is_symlink()
               and digest(index) == pins["runtime/manifest.json"], error)
        files = json.loads(index.read_text())
        required = {"bin/python3", "bin/spirv-cross", "bin/zstd", "dotnet/dotnet",
                    "reader/nx_extract", "reader/nx_extract.dll", "reader/LibHac.dll"}
        ensure(isinstance(files, dict) and required.issubset(files), error)
        for name, expected in files.items():
            path = root / name
            ensure(path.is_relative_to(root) and ".." not in Path(name).parts
                   and not path.is_symlink() and path.is_file() and digest(path) == expected, error)
        for name in ("bin/python3", "bin/spirv-cross", "bin/zstd", "dotnet/dotnet", "reader/nx_extract"):
            ensure(os.access(root / name, os.X_OK), "运行组件没有执行权限，请在本机 APFS 磁盘重新解压。")
    except (OSError, ValueError, KeyError, TypeError) as exc:
        raise InputError(error) from exc
    return root


def activate(tools):
    root = verify_manifest(tools)
    ensure(Path(sys.executable).resolve() == root / "bin/python3"
           and Path(sys.base_prefix).resolve() == root and sys.version_info[:2] == (3, 14),
           "请通过转译助手启动内置 Python。")
    # xcrun, clang, codesign and make come from the selected Apple toolchain.
    # All other tools and child Python interpreters must come from this bundle.
    net = root / "dotnet"
    os.environ.update(PATH=os.pathsep.join([str(root / "bin"), str(net), "/usr/bin", "/bin", "/usr/sbin", "/sbin"]),
                      DOTNET_ROOT=str(net), DOTNET_ROOT_ARM64=str(net), DOTNET_MULTILEVEL_LOOKUP="0",
                      DOTNET_CLI_HOME=os.environ["TMPDIR"], DOTNET_EnableDiagnostics="0",
                      PYTHONNOUSERSITE="1")
    os.environ.setdefault("CLANG_MODULE_CACHE_PATH", str(Path(os.environ["TMPDIR"]) / "clang-modules"))
    for tool in ("python3", "spirv-cross", "zstd", "dotnet"):
        expected = (net if tool == "dotnet" else root / "bin") / tool
        ensure(shutil.which(tool) == str(expected), f"找不到内置组件 {tool}，请重新解压助手。")
    runtimes = subprocess.run([net / "dotnet", "--list-runtimes"], capture_output=True, text=True, timeout=20)
    ensure(runtimes.returncode == 0 and any(
        row.startswith("Microsoft.NETCore.App 10.") and row.endswith(f"[{net}/shared/Microsoft.NETCore.App]")
        for row in runtimes.stdout.splitlines()), "无法载入内置 .NET 10 运行时，请重新解压助手。")
    probe = subprocess.run([root / "bin/zstd", "--version"], capture_output=True, timeout=15)
    ensure(probe.returncode == 0, "无法启动内置 zstd。")
