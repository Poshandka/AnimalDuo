"""Desktop builder target selection and native bundle contract. No game inputs."""
import contextlib
import hashlib
import io
import json
import os
from pathlib import Path
import platform
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "desktop/src"))
import convert
import mac_app
import pack
import stages


class TargetTests(unittest.TestCase):
    def setUp(self):
        self.files = tempfile.TemporaryDirectory()
        self.addCleanup(self.files.cleanup)
        self.root = Path(self.files.name)

    def test_matching_runtime_versions(self):
        header = (ROOT / "dm/gfx/nvn/dmsh_chain.h").read_text()
        self.assertIn(f'#define DMSH_CHAIN "{stages.CHAIN}"', header)
        self.assertEqual(pack.host.VERSION, (ROOT / "APP_BUILD").read_text().strip())
        self.assertIn(pack.host.VERSION, pack.NAME)
        self.assertIn(pack.host.VERSION, mac_app.NAME)

    def test_monotone_shader_passes(self):
        for target in ("Mac shaders", "iOS shaders"):
            with mock.patch.object(stages, "emit") as emitted:
                for phase in ("cache check", "translating", "compiling", "finishing"):
                    for done in (0, 300, 600):
                        stages.status(dict(ev="progress", name=target, step=phase, done=done, total=600, eta=120))
            result = [call.kwargs for call in emitted.call_args_list]
            steps = [event["percent"] for event in result]
            self.assertEqual(steps, sorted(steps))
            self.assertEqual((steps[0], steps[-1]), (28, 89))
            self.assertLess(steps[5], 35)
            self.assertNotIn("预计", result[4]["message"])
            self.assertIn("预计", result[7]["message"])

    def test_mac_target_rejects_windows_before_reading_inputs(self):
        with mock.patch.object(sys, "platform", "win32"), mock.patch.object(sys, "argv", [
                "convert.py", "verify-tool", "--output", str(self.root), "--target", "mac-app"]):
            with self.assertRaises(stages.InputError):
                convert.start()
        self.assertEqual(list(self.root.iterdir()), [])

    def test_invalid_sources_rejected(self):
        folder = self.root / "tools/mac"
        folder.mkdir(parents=True)
        sources = {"mac/launcher.c": hashlib.sha256(b"valid").hexdigest()}
        (folder / "launcher.c").write_bytes(b"altered")
        with self.assertRaises(stages.InputError):
            mac_app.install_sources(self.root, folder.parent, sources)
        self.assertFalse((self.root / "dm/mac/launcher.c").exists())

    def test_private_inputs_and_links_rejected(self):
        for name in ("prod.keys", "save", "main.dat", "archive.nsp", "profile.p12"):
            with self.subTest(name=name):
                path = self.root / name
                path.write_bytes(b"example")
                with self.assertRaises(stages.InputError):
                    mac_app.inventory(self.root)
                path.unlink()
        if sys.platform != "win32":
            (self.root / "link").symlink_to(self.root)
            with self.assertRaises(stages.InputError):
                mac_app.inventory(self.root)

    @unittest.skipUnless(sys.platform == "darwin", "uses macOS atomic renames")
    def test_repeat_publish_preserves_previous_ipa_and_app(self):
        for name in (pack.NAME, mac_app.NAME):
            old = self.root / name
            src = self.root / "pending"
            if old.suffix == ".app":
                old.mkdir()
                (old / "previous").touch()
                src.mkdir()
                (src / "next").touch()
            else:
                old.write_bytes(b"previous")
                src.write_bytes(b"next")
            new = pack.publish(src, self.root, name)
            self.assertEqual(new.name, old.stem + "-2" + old.suffix)
            if new.suffix == ".app":
                self.assertTrue((old / "previous").is_file() and (new / "next").is_file())
            else:
                self.assertEqual((old.read_bytes(), new.read_bytes()), (b"previous", b"next"))

    @unittest.skipUnless(sys.platform == "darwin", "uses macOS atomic renames")
    def test_cli_dispatch_and_cleanup(self):
        for target in (None, "ios", "mac-app"):
            inputs = self.root / "input"
            out = self.root / (target or "default")
            inputs.mkdir(exist_ok=True)
            out.mkdir()
            cli = ["convert.py", "convert", "--input", str(inputs), "--output", str(out)]
            if target:
                cli += ["--target", target]
            def build_ipa(repo, job, blank, font):
                path = job / "result.ipa"
                path.write_bytes(b"ipa")
                return path, {"ipa_bytes": 3}
            def build_app(repo, job, exe, facts, font):
                path = job / mac_app.NAME
                path.mkdir()
                return path, 77
            with contextlib.ExitStack() as ctx:
                def patch(obj, attr, **kw):
                    return ctx.enter_context(mock.patch.object(obj, attr, **kw))
                for obj, attr in ((stages, "prepare_environment"), (stages, "driver"), (convert, "tools"),
                                  (convert, "test_metal"), (convert, "validate_inputs"), (mac_app, "probe"),
                                  (mac_app, "check_environment"), (os, "chdir")):
                    patch(obj, attr)
                patch(sys, "argv", new=cli)
                patch(convert, "unpack", side_effect=lambda job, win, mac: (job / "engine", job / "blank"))
                patch(stages, "selection", return_value=(0, {"dlc": []}, []))
                run = patch(stages, "run", return_value={"dlc": 0, "shaders": 2})
                native = patch(mac_app, "build_host")
                patch(mac_app, "assemble", side_effect=build_app)
                ipa = patch(pack, "build_ipa", side_effect=build_ipa)
                log = ctx.enter_context(contextlib.redirect_stdout(io.StringIO()))
                convert.start()
                done = json.loads(log.getvalue().splitlines()[-1])
                mac = target == "mac-app"
                self.assertEqual(done["target"], target or "ios")
                self.assertEqual(run.call_args.kwargs["mac"], mac)
                self.assertEqual(native.called, mac)
                self.assertEqual(ipa.called, not mac)
                self.assertEqual(done["stage"], "done")
                self.assertEqual("IPA" in done["message"], not mac)
                self.assertEqual(list(out.iterdir()), [out / (mac_app.NAME if mac else pack.NAME)])


@unittest.skipUnless(sys.platform == "darwin" and platform.machine() == "arm64"
                     and int(platform.mac_ver()[0].split(".")[0]) >= 27, "requires an Apple Silicon Mac on macOS 27")
class NativePackageTests(unittest.TestCase):
    def test_sign_run_and_detect_damage(self):
        with tempfile.TemporaryDirectory(prefix="native app ") as folder:
            root = Path(folder)
            work = root / "build"
            data = work / "extract" / stages.UPDATE / "RomFS"
            profile = root / "dm/games" / stages.TITLE
            libs = work / "shader/cache" / ("b-" + stages.CHAIN)
            modules = work / ("patched_" + stages.UPDATE)
            for d in (data, profile, libs, modules, work / "logs", root / "dm/mac",
                      root / "dm/ios/Sources/zh-Hans.lproj"):
                d.mkdir(parents=True)
            for file in mac_app_files():
                shutil.copyfile(ROOT / file, root / file)
            for f in ("dm/third_party/eden_duo/UPSTREAM.json", "dm/third_party/eden_duo/NOTICES.txt",
                      "dm/third_party/zstd/LICENSE", "LICENSES.txt"):
                (root / f).parent.mkdir(parents=True, exist_ok=True)
                (root / f).write_text("Fixture")
            for module in stages.MODULES:
                for ext in ("patched.bin", "fixups.tsv", "obs.tsv", "cuts.tsv", "gates.tsv"):
                    (modules / (module + "." + ext)).write_bytes(b"Fixture")
            for name in ("companion.json", "shader_map.tsv", "c1_full.tsv", "cb_extent.tsv",
                         "shader_pairs.tsv", "pso_manifest.tsv"):
                (profile / name).write_bytes(b"Fixture")
            (data / pack.MARKER).parent.mkdir()
            (data / pack.MARKER).write_bytes(b"Fixture")
            (libs / "sample_b.metallib").write_bytes(b"MTLB" + bytes(12) + (24).to_bytes(8, "little"))
            mac_app.probe(work)
            def fonts(repo, dest, choice):
                (dest / "font").mkdir()
                for name in ("standard.ttf", "nintendo_ext.ttf"):
                    (dest / "font" / name).write_bytes(b"Fixture")
            facts = dict(shaders=1, dlc=0)
            with mock.patch.object(pack, "write_fonts", side_effect=fonts):
                result, size = mac_app.assemble(root, work, work / "probe", facts)
            self.assertGreater(size, 0)
            info = plistlib.loads((result / "Contents/Info.plist").read_bytes())
            self.assertEqual(info["CFBundleIdentifier"], mac_app.BUNDLE)
            self.assertTrue(info["DMCloudSaveSetup"])
            self.assertFalse((result / "Contents/Resources/aoc").exists())
            clean = {k: v for k, v in os.environ.items() if not k.startswith("DM_")}
            clean.update(HOME=str(root), CFFIXED_USER_HOME=str(root))
            subprocess.run([result / "Contents/MacOS/nxnative"], env=clean, check=True, timeout=8)
            self.assertTrue((root / "Library/Application Support/nxnative" / stages.TITLE / "save").is_dir())
            (result / "Contents/Resources" / "romfs" / pack.MARKER).write_bytes(b"Changed")
            with self.assertRaises(stages.InputError):
                mac_app.verify(result, work, facts)


def mac_app_files():
    return ("dm/mac/launcher.c", "dm/mac/pack_app.py", "dm/ios/Sources/zh-Hans.lproj/RemoteCompanion.strings",
            "dm/ios/Sources/zh-Hans.lproj/SaveSync.strings")


if __name__ == "__main__":
    unittest.main()
