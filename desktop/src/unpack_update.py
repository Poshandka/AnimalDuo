"""Unpack only a verified, bounded Mac builder distribution into a fresh directory."""
from pathlib import Path
import hashlib
import os
import shutil
import stat
import sys
import zipfile

ROOT = "AnimalDuo 转译助手.app"


def unpack(source: Path, destination: Path, expected: str) -> None:
    if not destination.is_dir() or destination.is_symlink() or any(destination.iterdir()):
        raise ValueError("Expected an empty update directory")
    with source.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != expected:
            raise ValueError("Update changed after signature verification")
        with zipfile.ZipFile(stream) as archive:
            members = archive.infolist()
            if not 1 <= len(members) <= 10000 or sum(m.file_size for m in members) > 250_000_000:
                raise ValueError("Unexpected update size")
            for member in members:
                name = member.filename
                parts = name.rstrip("/").split("/")
                mode = member.external_attr >> 16
                directory = member.is_dir()
                if (parts[0] != ROOT or (len(parts) > 1 and parts[1] != "Contents")
                        or any(part in {"", ".", ".."} for part in parts)
                        or name != member.orig_filename or "\\" in name or ":" in name
                        or member.flag_bits & 1 or member.compress_type not in {zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED}
                        or stat.S_IFMT(mode) not in {0, stat.S_IFDIR if directory else stat.S_IFREG}):
                    raise ValueError("Invalid update entry")
                path = destination.joinpath(*parts)
                if directory:
                    path.mkdir(parents=True, exist_ok=True)
                    continue
                path.parent.mkdir(parents=True, exist_ok=True)
                with archive.open(member) as incoming, path.open("xb") as target:
                    shutil.copyfileobj(incoming, target, length=256 * 1024)
                    if target.tell() != member.file_size:
                        raise ValueError("Truncated update")
                os.chmod(path, 0o755 if mode & 0o111 else 0o644)


if __name__ == "__main__":
    unpack(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])

