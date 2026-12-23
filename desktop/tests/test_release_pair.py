"""Run the release checks in the regular tool test job, without binary downloads."""
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from desktop.verify_release import ROOT, check_sources


class ReleasePairTests(unittest.TestCase):
    def test_versions_checksums_and_links_match_both_platforms(self):
        check_sources()

    def test_single_platform_bump_is_rejected(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            version = (ROOT / "VERSION").read_text().strip()
            for name in ("VERSION", "desktop/Mac/VERSION", "desktop/Windows/AnimalDuo.csproj"):
                path = root / name
                path.parent.mkdir(exist_ok=True, parents=True)
                path.write_bytes((ROOT / name).read_bytes())
            for name in ("desktop/Mac/VERSION", "desktop/Windows/AnimalDuo.csproj"):
                with self.subTest(name=name):
                    path = root / name
                    original = path.read_text()
                    path.write_text(original.replace(version, "99.99.99"))
                    with self.assertRaisesRegex(ValueError, "Version mismatch"):
                        check_sources(root)
                    path.write_text(original)
