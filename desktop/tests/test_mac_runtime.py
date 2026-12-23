"""Regression checks for the private Mac builder environment. Uses synthetic files only."""
import contextlib
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))
import convert
import mac_runtime
import stages


class RuntimeTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.tools = Path(temp.name).resolve() / "Test tool.app/Contents/Resources/tools"
        self.root = self.tools / "runtime"
        self.files = {}
        for name in ["bin/python3", "bin/spirv-cross", "bin/zstd", "dotnet/dotnet",
                     "reader/nx_extract", "reader/nx_extract.dll", "reader/LibHac.dll"]:
            p = self.root / name
            p.parent.mkdir(exist_ok=True, parents=True)
            p.write_text(name)
            p.chmod(0o755)
            self.files[name] = hashlib.sha256(p.read_bytes()).hexdigest()
        self.pin()

    def pin(self):
        manifest = self.root / "manifest.json"
        manifest.write_text(json.dumps(self.files))
        value = hashlib.sha256(manifest.read_bytes()).hexdigest()
        (self.tools / "packages.json").write_text(json.dumps({"runtime/manifest.json": value}))

    def test_pristine_and_missing_library(self):
        self.assertEqual(mac_runtime.verify_manifest(self.tools), self.root)
        (self.root / "reader/LibHac.dll").unlink()
        with self.assertRaises(stages.InputError):
            mac_runtime.verify_manifest(self.tools)

    def test_modified_tool_and_manifest(self):
        binary = self.root / "bin/zstd"
        binary.write_bytes(b"modified")
        with self.assertRaises(stages.InputError):
            mac_runtime.verify_manifest(self.tools)
        self.files["bin/zstd"] = hashlib.sha256(binary.read_bytes()).hexdigest()
        (self.root / "manifest.json").write_text(json.dumps(self.files))
        with self.assertRaises(stages.InputError):
            mac_runtime.verify_manifest(self.tools)

    def test_escaped_name_rejected(self):
        outside = self.tools / "outside"
        outside.write_text("fixture")
        self.files["../outside"] = hashlib.sha256(outside.read_bytes()).hexdigest()
        self.pin()
        with self.assertRaises(stages.InputError):
            mac_runtime.verify_manifest(self.tools)

    @unittest.skipIf(os.name == "nt", "POSIX mode and link checks")
    def test_link_and_lost_executable_bits(self):
        exe = self.root / "reader/nx_extract"
        exe.chmod(0o644)
        with self.assertRaises(stages.InputError):
            mac_runtime.verify_manifest(self.tools)
        moved = exe.rename(self.tools / "other")
        moved.chmod(0o755)
        exe.symlink_to(moved)
        with self.assertRaises(stages.InputError):
            mac_runtime.verify_manifest(self.tools)

    def test_wrong_python_cannot_use_fallback(self):
        with self.assertRaises(stages.InputError):
            mac_runtime.activate(self.tools)

    @unittest.skipIf(os.name == "nt", "Mac PATH isolation")
    def test_isolated_runtime_probe(self):
        net = self.root / "dotnet"
        python = str(self.root / "bin/python3")

        def probe(command, **kwargs):
            if command[0] == net / "dotnet":
                self.assertEqual(command[1], "--list-runtimes")
                output = f"Microsoft.NETCore.App 10.0.16 [{net}/shared/Microsoft.NETCore.App]\n"
            else:
                self.assertIn(command[0], [self.root / "bin/zstd", "/usr/bin/xcrun"])
                output = b"found"
            return subprocess.CompletedProcess(command, 0, stdout=output)

        with contextlib.ExitStack() as ctx:
            ctx.enter_context(mock.patch.dict(os.environ, {"TMPDIR": str(self.tools.parent),
                                                          "PATH": "/foreign", "DOTNET_ROOT": "/foreign"}))
            ctx.enter_context(mock.patch.object(sys, "base_prefix", str(self.root)))
            ctx.enter_context(mock.patch.object(sys, "executable", python))
            ctx.enter_context(mock.patch.object(sys, "version_info", (3, 14, 10)))
            ctx.enter_context(mock.patch.object(subprocess, "run", side_effect=probe))
            mac_runtime.activate(self.tools)
            self.assertEqual(os.environ["DOTNET_ROOT_ARM64"], str(net))
            self.assertEqual(os.environ["DOTNET_ROOT"], str(net))
            self.assertNotIn("/foreign", os.environ["PATH"])

    def test_app_always_requires_the_bundle(self):
        with mock.patch.object(sys, "platform", "darwin"), mock.patch.object(convert, "HERE", self.tools):
            self.assertTrue(convert.mac_bundle())
            (self.root / "manifest.json").unlink()
            with self.assertRaises(stages.InputError):
                convert.tools(False)

    def test_prebuilt_reader_is_used(self):
        reader = self.root / "reader/nx_extract"
        driver = mock.Mock()
        profile = mock.Mock()
        profile.words.return_value = stages.MODULES
        driver.extract.side_effect = RuntimeError("stopped before reading")
        work = self.tools / "scratch"
        work.mkdir()
        with contextlib.ExitStack() as ctx:
            ctx.enter_context(mock.patch.dict(sys.modules, {"game": mock.Mock(load=mock.Mock(return_value=profile))}))
            ctx.enter_context(mock.patch.object(sys, "path", sys.path.copy()))
            ctx.enter_context(mock.patch.object(stages, "prepare_environment", return_value={}))
            ctx.enter_context(mock.patch.object(stages, "driver", return_value=driver))
            ctx.enter_context(mock.patch.object(stages, "selection", return_value=(0, {"dlc": []}, ["a", "b"])))
            with self.assertRaisesRegex(RuntimeError, "stopped before reading"):
                stages.run(self.tools, work, self.tools, None, reader=reader)
            driver.build_nx_extract.assert_not_called()
            self.assertEqual(driver.extract.call_args.args[0], reader)


if __name__ == "__main__":
    unittest.main()
