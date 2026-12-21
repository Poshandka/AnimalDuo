"""The resource-free Mac update preserves its source and unrelated resources."""
from pathlib import Path
import hashlib
import os
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[3]


@unittest.skipUnless(sys.platform == "darwin" and shutil.which("xcrun"), "Apple signing tools required")
class MacCompanionUpdateTests(unittest.TestCase):
    def test_clone_integrity_and_refusals(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            updater = root / "update.command"
            shutil.copy2(ROOT / "scripts/update_mac_companion.command", updater)
            payload = root / "payload"
            payload.mkdir()
            unit = root / "main.c"
            unit.write_text("int main(void) { return 0; }\n")
            subprocess.run(["xcrun", "clang", str(unit), "-o", str(payload / "dmhost")], check=True, capture_output=True)
            strings = payload / "RemoteCompanion.strings"
            strings.write_text('"Fixture" = "Fixture update";\n')
            checksums = "".join(hashlib.sha256((payload / name).read_bytes()).hexdigest() + "  " + name + "\n"
                                for name in ("dmhost", "RemoteCompanion.strings"))
            (payload / "SHA256SUMS").write_text(checksums)
            source = root / "Existing app.app"
            contents = source / "Contents"
            (contents / "MacOS").mkdir(parents=True)
            resources = contents / "Resources"
            resources.mkdir()
            (resources / "owned-sentinel.txt").write_text("Unrelated owned resource\n")
            for name in ("dmhost", "nxnative"):
                shutil.copy2(payload / "dmhost", contents / "MacOS" / name)
            info = {"CFBundleIdentifier": "org.nxnative.01006f8002326000.lan", "CFBundleExecutable": "nxnative",
                    "CFBundlePackageType": "APPL", "CFBundleVersion": "3.0.78", "CFBundleShortVersionString": "3.0.3",
                    "DMTitleID": "01006F8002326000"}
            def sign():
                (contents / "Info.plist").write_bytes(plistlib.dumps(info))
                for target in (contents / "MacOS/dmhost", source):
                    subprocess.run(["codesign", "--force", "--sign", "-", str(target)], check=True, capture_output=True)
            def hashes():
                return {str(p.relative_to(source)): hashlib.sha256(p.read_bytes()).hexdigest()
                        for p in source.rglob("*") if p.is_file()}
            def run():
                return subprocess.run(["zsh", str(updater), str(source)], capture_output=True, text=True,
                                      env={**os.environ, "ANIMALDUO_UPDATE_NO_UI": "1"}, timeout=30)
            target = root / "AnimalCrossing-3.0.81-zh-Hans-Mac-M2.app"
            info["CFBundleIdentifier"] = "org.example.unrelated"
            sign()
            before = hashes()
            self.assertNotEqual(run().returncode, 0)
            self.assertEqual(hashes(), before)
            self.assertFalse(target.exists())
            info["CFBundleIdentifier"] = "org.nxnative.01006f8002326000.lan"
            sign()
            before = hashes()
            strings.write_text("Tampered payload\n")
            self.assertNotEqual(run().returncode, 0)
            self.assertEqual(hashes(), before)
            self.assertFalse(target.exists())
            strings.write_text('"Fixture" = "Fixture update";\n')
            result = run()
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(hashes(), before)
            new_info = plistlib.loads((target / "Contents/Info.plist").read_bytes())
            self.assertEqual(new_info["CFBundleVersion"], "3.0.81")
            self.assertEqual(new_info["CFBundleIdentifier"], info["CFBundleIdentifier"])
            self.assertEqual((target / "Contents/Resources/owned-sentinel.txt").read_bytes(),
                             (resources / "owned-sentinel.txt").read_bytes())
            self.assertEqual((target / "Contents/Resources/zh-Hans.lproj/RemoteCompanion.strings").read_bytes(), strings.read_bytes())
            subprocess.run(["codesign", "--verify", "--deep", "--strict", str(target)], check=True, capture_output=True)
            self.assertNotEqual(run().returncode, 0)
            self.assertEqual(hashes(), before)
            self.assertFalse(list(root.glob(".animalduo-3081.*")))


if __name__ == "__main__":
    unittest.main()
