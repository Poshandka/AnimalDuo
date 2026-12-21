"""Typed remote content and image lifetimes use owned snapshot/pixel fixtures."""
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

REPO=Path(__file__).resolve().parents[3]

@unittest.skipUnless(shutil.which('xcrun'),'Apple Swift toolchain required')
class RemoteCatalogTests(unittest.TestCase):
    def test_projection_and_image_lifecycle(self):
        with tempfile.TemporaryDirectory()as folder:
            exe=Path(folder)/'catalog-check'
            command=['xcrun','swiftc','-swift-version','5','-parse-as-library',str(REPO/'dm/ios/Sources/RemoteCompanionCatalog.swift'),str(REPO/'dm/ios/Sources/RemoteCompanionArtwork.swift'),str(REPO/'dm/ios/tests/remote_catalog_check.swift'),'-o',str(exe)]
            result=subprocess.run(command,capture_output=True,text=True);self.assertEqual(result.returncode,0,result.stdout+result.stderr)
            result=subprocess.run([str(exe)],capture_output=True,text=True,timeout=20);self.assertEqual(result.returncode,0,result.stdout+result.stderr)
            self.assertIn('image lifetimes PASS',result.stdout)

if __name__=='__main__':unittest.main()
