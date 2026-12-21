"""Native settings retain orientation ownership through nested remote covers."""
from pathlib import Path
import platform
import shutil
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[3]


@unittest.skipUnless(shutil.which("xcrun"), "Apple UIKit toolchain required")
class NativeOrientationTests(unittest.TestCase):
    def test_presentation_lifecycle(self):
        with tempfile.TemporaryDirectory() as folder:
            exe = Path(folder) / "native-orientation"
            sdk = Path(subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip())
            support = sdk / "System/iOSSupport"
            command = ["xcrun", "clang", "-target", platform.machine() + "-apple-ios26.0-macabi",
                       "-isysroot", str(sdk), "-F", str(support / "System/Library/Frameworks"),
                       "-isystem", str(support / "usr/include"), "-fobjc-arc",
                       str(REPO / "dm/ios/Sources/NativePresentationOrientation.m"),
                       str(REPO / "dm/ios/tests/native_orientation_check.m"),
                       "-framework", "UIKit", "-framework", "Foundation", "-o", str(exe)]
            build = subprocess.run(command, capture_output=True, text=True)
            self.assertEqual(build.returncode, 0, build.stdout + build.stderr)
            result = subprocess.run([str(exe)], capture_output=True, text=True, timeout=15)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("orientation ownership PASS", result.stdout)


if __name__ == "__main__":
    unittest.main()
