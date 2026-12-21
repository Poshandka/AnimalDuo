"""Exercise the production iPad controller with real TLS and an owned guest."""
from pathlib import Path
import json
import platform
import shutil
import subprocess
import time
import unittest
try:
    from . import test_remote_companion as remote
except ImportError:
    import test_remote_companion as remote

REPO=remote.REPO

@unittest.skipUnless(shutil.which('xcrun'),'UIKit and Apple Network frameworks required')
class MobileCompanionHostTests(remote.RemoteCompanionTests):
    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls.server=cls.root/'mobile-host'
        sdk=Path(subprocess.check_output(['xcrun','--sdk','macosx','--show-sdk-path'],text=True).strip())
        ios=sdk/'System/iOSSupport'
        command=['xcrun','clang','-target',platform.machine()+'-apple-ios26.0-macabi','-isysroot',str(sdk),'-F',str(ios/'System/Library/Frameworks'),'-isystem',str(ios/'usr/include'),'-fobjc-arc','-Wno-deprecated-declarations','-Wno-incompatible-pointer-types',str(REPO/'dm/host/remote_companion.m'),str(REPO/'dm/ios/Sources/RemoteCompanionHost.m'),str(REPO/'dm/ios/tests/mobile_companion_host_fixture.m'),'-framework','UIKit','-framework','Foundation','-framework','Network','-framework','Security','-framework','ImageIO','-framework','CoreGraphics','-o',str(cls.server)]
        result=subprocess.run(command,capture_output=True,text=True)
        assert result.returncode==0,result.stdout+result.stderr

    def setUp(self):
        super().setUp()
        # The UIKit fixture reports its disabled/starting state as well.
        self.wait_info(lambda info:info['port']>0 and bool(info['code']))

    def wait_info(self,predicate):
        for _ in range(160):
            info=json.loads((self.work/'ready.json').read_text())
            if predicate(info):self.info=info;return info
            time.sleep(.05)
        self.fail('iPad host did not reach the expected state')

    def control(self,command):
        # Publish a complete command; the fixture polls and removes this file.
        pending=self.work/'control.pending'
        pending.write_text(command)
        pending.replace(self.work/'control')

    def test_phone_production_client(self):
        result=subprocess.run([str(self.client),str(self.info['port']),self.info['code'],'iPad'],capture_output=True,text=True,timeout=45)
        self.assertEqual(result.returncode,0,result.stdout+result.stderr)
        self.assertIn('confirmed sort PASS',result.stdout)

    def test_background_restart_and_client_role(self):
        stream,hello,client,paired=self.pair();self.assertEqual(hello['device'],'iPad')
        state=self.state(stream);self.assertEqual(state['values']['bag.slots'],20)
        # A TLS state can precede the fixture timer's connected acknowledgement.
        # Require that transition before waiting for a later disconnected state,
        # or stale ready.json can let unblock overwrite block-background.
        self.wait_info(lambda v:v['connected'])
        port=self.info['port']
        self.control('block-background');self.wait_info(lambda v:not v['connected'])
        self.assertEqual(self.info['port'],port)  # The network queue has not closed yet.
        self.control('unblock');self.wait_info(lambda v:v['port']==0)
        self.assertTrue(self.info['enabled'])
        stream.close()
        self.control('foreground');self.wait_info(lambda v:v['port']>0)
        self.assertEqual(self.info['port'],port)
        stream,again=self.open();self.assertEqual(again['fingerprint'],hello['fingerprint'])
        self.send(stream,{'type':'auth','client':client,'token':paired['token']});self.until(stream,'ready')
        self.assertEqual(self.state(stream,3)['values']['ui.page'],3)
        self.wait_info(lambda v:v['connected'])
        self.control('client');self.wait_info(lambda v:v['port']==0 and not v['connected'])
        self.control('foreground');time.sleep(.15)
        self.assertEqual(json.loads((self.work/'ready.json').read_text())['port'],0)
        self.control('host');self.wait_info(lambda v:v['port']>0)
        self.assertEqual(self.info['port'],port)
        self.control('disable');self.wait_info(lambda v:not v['enabled'] and v['port']==0)

    def test_phone_does_not_enable_host(self):
        self.control('phone');self.wait_info(lambda v:not v['supported'] and not v['enabled'] and v['port']==0)

if __name__=='__main__':unittest.main()
