"""Apple setup routing tests. No developer account, downloads or local Xcode required."""
from contextlib import ExitStack, redirect_stdout
import io
import json
import os
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))
import convert
import mac_setup as setup
import stages


class SetupTests(unittest.TestCase):
    def setUp(self):
        stack = ExitStack()
        self.addCleanup(stack.close)
        root = Path(stack.enter_context(tempfile.TemporaryDirectory()))
        self.app = root / "Dev tools" / "Xcode.app"
        self.dev = self.app / "Contents/Developer"
        self.dev.mkdir(parents=True)
        (self.dev.parent / "Info.plist").write_bytes(plistlib.dumps(
            {"CFBundleIdentifier": "com.apple.dt.Xcode", "CFBundleShortVersionString": "27.3"}))
        self.output = stack.enter_context(redirect_stdout(io.StringIO()))
        stack.enter_context(mock.patch.dict(os.environ, {"DEVELOPER_DIR": str(self.dev)}))
        os.environ.pop("ANIMALDUO_GUIDE", None)
        stack.enter_context(mock.patch.object(setup.platform, "machine", return_value="arm64"))
        stack.enter_context(mock.patch.object(setup.platform, "mac_ver", return_value=("27.3", (), "arm64")))
        stack.enter_context(mock.patch.object(os, "access", return_value=True))
        self.called = []
        self.fail = None
        self.version = "27.3"
        stack.enter_context(mock.patch.object(subprocess, "run", side_effect=self.run_tool))

    def run_tool(self, cmd, **kw):
        self.called.append(cmd)
        self.assertNotIn("-downloadComponent", cmd)
        self.assertNotIn("-runFirstLaunch", cmd)
        self.assertNotIn("-switch", cmd)
        self.assertFalse(kw.get("shell"))
        output = self.version if "--show-sdk-version" in cmd else "/fake/path"
        return subprocess.CompletedProcess(cmd, int(self.fail in cmd), stdout=output)

    def issue(self, code, mac=True):
        with self.assertRaises(setup.SetupError) as failure:
            setup.platform_tools(mac)
        self.assertEqual(failure.exception.issue, code)
        convert.fail(failure.exception)
        event = json.loads(self.output.getvalue().splitlines()[-1])
        self.assertEqual((event["stage"], event["issue"]), ("failed", code))

    def test_xcode_not_installed(self):
        os.environ.pop("DEVELOPER_DIR")
        os.environ.pop("ANIMALDUO_XCODE_HINT", None)
        with mock.patch.object(Path, "is_dir", return_value=False):
            self.issue("xcode")
        self.assertEqual(self.called, [["/usr/bin/xcode-select", "-p"]])

    def test_standalone_tools_use_registered_app(self):
        os.environ.pop("DEVELOPER_DIR")
        os.environ["ANIMALDUO_XCODE_HINT"] = str(self.app)
        with mock.patch.object(setup, "probe", return_value="/Library/Developer/CommandLineTools"), \
                mock.patch.object(Path, "is_dir", lambda p: p == self.app):
            self.assertEqual(setup.find_xcode(), self.app)

    def test_wrong_path_does_not_execute_selected_app(self):
        os.environ["DEVELOPER_DIR"] = str(self.dev.parent / "Missing")
        self.issue("select")
        self.assertFalse(self.called)

    def test_unsigned_tool_rejected_before_first_launch(self):
        self.fail = "--verify"
        self.issue("select")
        self.assertEqual(len(self.called), 1)

    def test_first_launch_not_performed_for_user(self):
        self.fail = "-checkFirstLaunchStatus"
        self.issue("firstLaunch")
        self.assertNotIn(str(self.app), self.output.getvalue())

    def test_old_macos_and_old_sdk(self):
        with mock.patch.object(setup.platform, "mac_ver", return_value=("26.4", (), "arm64")):
            self.issue("macOS")
            self.assertFalse(self.called)
            setup.platform_tools(False)
        self.version = "26.3"
        self.issue("upgrade")

    def test_native_build_does_not_require_ios(self):
        self.fail = "iphoneos"
        setup.platform_tools(True)
        self.assertTrue(any("clang++" in c for c in self.called))
        self.assertFalse(any("iphoneos" in c for c in self.called))
        self.issue("iosSDK", mac=False)

    def test_ipa_needs_both_metal_compilers_but_not_host_tools(self):
        self.fail = "make"
        setup.platform_tools(False)
        for sdk in ("macosx", "iphoneos"):
            for tool in ("metal", "metallib"):
                self.assertIn(["/usr/bin/xcrun", "--sdk", sdk, "--find", tool], self.called)
        self.issue("tools")

    def test_no_system_utility(self):
        with mock.patch.object(os, "access", side_effect=lambda f, _: f != "/usr/bin/codesign"):
            self.issue("system")

    def test_no_metal_or_linker(self):
        for name in ["metal", "metallib"]:
            self.fail = name
            self.issue("metal")

    def test_timed_out_probe_is_actionable(self):
        with mock.patch.object(subprocess, "run", side_effect=subprocess.TimeoutExpired("xcodebuild", 45)):
            self.issue("select")

    def test_reserved_environment_and_selected_path(self):
        os.environ.update(SDKROOT="/old", TOOLCHAINS="old", ANIMALDUO_GUIDE="1")
        setup.platform_tools(True)
        self.assertNotIn("SDKROOT", os.environ)
        self.assertNotIn("TOOLCHAINS", os.environ)
        self.assertEqual(os.environ["DEVELOPER_DIR"], str(self.dev))
        self.assertEqual(json.loads(self.output.getvalue().splitlines()[0])["application"], str(self.app))

    def test_game_file_errors_never_open_installer(self):
        convert.fail(stages.InputError("invalid inputs"))
        self.assertNotIn("issue", json.loads(self.output.getvalue()))


if __name__ == "__main__":
    unittest.main()

