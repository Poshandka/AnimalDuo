"""Coverage for the signed Mac updater's archive policy."""
import hashlib
from pathlib import Path
import stat
import sys
import tempfile
import unittest
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))
import unpack_update


class ArchiveTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.folder = Path(work.name)
        self.source = self.folder / "builder.zip"
        self.out = self.folder / "stage"
        self.out.mkdir()
        self.root = unpack_update.ROOT + "/Contents/"

    def make(self, names, mode=stat.S_IFREG | 0o755):
        with zipfile.ZipFile(self.source, "w") as z:
            for name in names:
                entry = zipfile.ZipInfo(name)
                entry.external_attr = mode << 16
                z.writestr(entry, b"test")
        return hashlib.sha256(self.source.read_bytes()).hexdigest()

    def test_regular(self):
        name = self.root + "MacOS/AnimalDuoHelper"
        unpack_update.unpack(self.source, self.out, self.make([name]))
        self.assertEqual((self.out / name).read_bytes(), b"test")
        self.assertTrue((self.out / name).stat().st_mode & 0o100)

    def test_nonempty(self):
        data = self.out / "existing"
        data.write_bytes(b"existing")
        with self.assertRaises(ValueError):
            unpack_update.unpack(self.source, self.out, self.make([self.root + "Info.plist"]))
        self.assertEqual(data.read_bytes(), b"existing")

    def test_paths(self):
        for name in ("other.app/Contents/x", "/abs", "extra", self.root + "x/../y",
                     self.root + "\\x", self.root + ":x", self.root + "a//x", self.root + "../../escape"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                unpack_update.unpack(self.source, self.out, self.make([name]))
        self.assertEqual(list(self.out.iterdir()), [])

    def test_link_or_device(self):
        for kind in (stat.S_IFLNK, stat.S_IFBLK, stat.S_IFIFO, stat.S_IFCHR):
            with self.assertRaises(ValueError):
                unpack_update.unpack(self.source, self.out, self.make([self.root + "x"], kind))

    def test_digest(self):
        self.make([self.root + "Info.plist"])
        with self.assertRaises(ValueError):
            unpack_update.unpack(self.source, self.out, "0" * 64)
        self.assertEqual(list(self.out.iterdir()), [])

