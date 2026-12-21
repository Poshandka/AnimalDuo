"""Production listener and phone client, using owned pixels and inventory only."""
from pathlib import Path
import hmac
import json
import shutil
import socket
import ssl
import struct
import subprocess
import tempfile
import time
import unittest
import uuid

REPO=Path(__file__).resolve().parents[3]

@unittest.skipUnless(shutil.which('xcrun'),'Apple Network and Security frameworks required')
class RemoteCompanionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp=tempfile.TemporaryDirectory();cls.root=Path(cls.temp.name)
        cls.server=cls.root/'server';cls.client=cls.root/'client'
        for cmd in [
            ['xcrun','clang','-fobjc-arc','-Wno-deprecated-declarations','-Wno-incompatible-pointer-types',str(REPO/'dm/host/remote_companion.m'),str(REPO/'dm/ios/tests/remote_server_fixture.m'),'-framework','Foundation','-framework','Network','-framework','Security','-framework','ImageIO','-framework','CoreGraphics','-o',str(cls.server)],
            ['xcrun','swiftc','-swift-version','5','-parse-as-library',str(REPO/'dm/ios/Sources/RemoteCompanionConnection.swift'),str(REPO/'dm/ios/tests/remote_client_check.swift'),'-o',str(cls.client)]
        ]:
            r=subprocess.run(cmd,capture_output=True,text=True);assert r.returncode==0,r.stdout+r.stderr
        cls.legacy_server=cls.server
    @classmethod
    def tearDownClass(cls):cls.temp.cleanup()
    def setUp(self):
        self.work=self.root/str(uuid.uuid4());self.work.mkdir();self.log=(self.work/'server.log').open('w')
        self.process=subprocess.Popen([str(self.server),str(self.work)],stdout=self.log,stderr=self.log)
        for _ in range(160):
            ready=self.work/'ready.json'
            if ready.exists():
                self.info=json.loads(ready.read_text())
                if self.info['port']>0:break
            if self.process.poll() is not None:self.fail('server died: '+(self.work/'server.log').read_text())
            time.sleep(.05)
        else:self.fail('listener did not start: '+(self.work/'server.log').read_text())
        self.sockets=[]
    def tearDown(self):
        for stream in self.sockets:stream.close()
        self.process.terminate();self.process.wait(timeout=5);self.log.close()
    def open(self):
        context=ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT);context.check_hostname=False;context.verify_mode=ssl.CERT_NONE
        s=context.wrap_socket(socket.create_connection(('127.0.0.1',self.info['port']),timeout=4),server_hostname='localhost');self.sockets.append(s)
        return s,self.read(s)
    @staticmethod
    def read(s):
        def take(n):
            result=b''
            while len(result)<n:
                d=s.recv(n-len(result))
                if not d:raise EOFError
                result+=d
            return result
        size=struct.unpack('!I',take(4))[0];assert 0<size<=12<<20
        return json.loads(take(size))
    @staticmethod
    def send(s,message,fragment=False):
        data=json.dumps(message).encode();data=struct.pack('!I',len(data))+data
        if fragment:
            for part in (data[:1],data[1:3],data[3:8],data[8:]):s.sendall(part)
        else:s.sendall(data)
    def until(self,s,kind,rid=None):
        for _ in range(100):
            m=self.read(s)
            if m['type']==kind and (rid is None or m.get('id')==rid):return m
        self.fail('no response '+kind)
    def pair(self):
        s,hello=self.open();client=str(uuid.uuid4());message='|'.join([hello['nonce'],client,hello['fingerprint']]).encode()
        import base64
        proof=base64.b64encode(hmac.digest(self.info['code'].encode(),message,'sha256')).decode()
        self.send(s,{'type':'pair','client':client,'proof':proof},fragment=True)
        paired=self.until(s,'paired');self.until(s,'ready');return s,hello,client,paired
    def state(self,s,page=2):
        # A periodic snapshot of the same page may already be queued. The host
        # acknowledges this request after its page action has finished.
        rid=str(uuid.uuid4())
        self.send(s,{'type':'page','id':rid,'page':page})
        self.assertEqual(self.until(s,'reply',rid)['status'],'ok')
        for _ in range(20):
            m=self.until(s,'state')
            if m['page']==page:return m
        self.fail('no selected page')
    def test_phone_production_client(self):
        r=subprocess.run([str(self.client),str(self.info['port']),self.info['code']],capture_output=True,text=True,timeout=45)
        self.assertEqual(r.returncode,0,r.stdout+r.stderr);self.assertIn('confirmed sort PASS',r.stdout)
    def test_listener_restart_client_recovery(self):
        if type(self)is not RemoteCompanionTests:self.skipTest('Mac listener control fixture')
        result=subprocess.run([str(self.client),str(self.info['port']),self.info['code'],'Mac','restart',str(self.work/'control')],capture_output=True,text=True,timeout=45)
        self.assertEqual(result.returncode,0,result.stdout+result.stderr)
    def test_replay_stale_inventory_and_protocol_limits(self):
        s,hello,client,paired=self.pair();state=self.state(s)
        rid=str(uuid.uuid4());request={'type':'action','id':rid,'sequence':1,'epoch':hello['epoch'],'inventory':state['inventory'],'action':'bag_sort','argument':0}
        self.send(s,request);self.assertEqual(self.until(s,'result',rid)['status'],'running')
        self.send(s,request);self.until(s,'result',rid)
        s.close();s,again=self.open();self.assertEqual(again['fingerprint'],hello['fingerprint'])
        self.send(s,{'type':'auth','client':client,'token':paired['token']});self.until(s,'ready');state=self.state(s)
        self.send(s,request);result=self.until(s,'result',rid)
        self.assertIn(result['status'],['running','completed'])
        if result['status']=='running':
            self.assertEqual(self.until(s,'result',rid)['status'],'completed')
        state=self.state(s)
        self.assertFalse(state['values']['bag.busy'])
        self.assertEqual(state['values']['fixture.writes'],1)
        bad=dict(request,id=str(uuid.uuid4()),sequence=2,inventory='stale')
        self.send(s,bad);self.assertEqual(self.until(s,'reply',bad['id'])['status'],'inventory_changed')
        bad=dict(request,id=str(uuid.uuid4()),sequence=2,action='bag_move')
        self.send(s,bad);self.assertEqual(self.until(s,'reply',bad['id'])['status'],'unsupported')
        image_id=str(uuid.uuid4());self.send(s,{'type':'image','id':image_id,'key':'module:acnh/../../save/main.dat'})
        self.assertEqual(self.until(s,'reply',image_id)['status'],'invalid_image')
        bad=dict(request,id=str(uuid.uuid4()),sequence=1)
        self.send(s,bad);self.assertEqual(self.until(s,'reply',bad['id'])['status'],'expired_operation')
        s.sendall(struct.pack('!I',20000));
        with self.assertRaises((EOFError,OSError,ssl.SSLError)):
            while True:self.read(s)
        self.assertIsNone(self.process.poll())
    def test_pairing_refusal_and_identity_permissions(self):
        s,_=self.open();self.send(s,{'type':'auth','client':str(uuid.uuid4()),'token':'not-authorized'})
        self.assertEqual(self.until(s,'error')['status'],'pairing_required')
        self.assertEqual((self.work/'pairing.plist').stat().st_mode&0o777,0o600)

    def test_legacy_greeting_keeps_three_page_client(self):
        import os
        directory=self.root/str(uuid.uuid4());directory.mkdir()
        with (directory/'server.log').open('w')as log:
            process=subprocess.Popen([str(self.legacy_server),str(directory)],stdout=log,stderr=log,env={**os.environ,'DM_FIXTURE_LEGACY':'1'})
            try:
                for _ in range(160):
                    ready=directory/'ready.json'
                    if ready.exists():
                        info=json.loads(ready.read_text())
                        if info['port']>0:break
                    time.sleep(.05)
                else:self.fail('legacy fixture not ready')
                result=subprocess.run([str(self.client),str(info['port']),info['code'],'Mac','legacy'],capture_output=True,text=True,timeout=45)
                self.assertEqual(result.returncode,0,result.stdout+result.stderr)
            finally:
                process.terminate();process.wait(timeout=5)

    def test_diy_readonly_capability_and_page_guards(self):
        stream,hello,_,_=self.pair();self.assertEqual(hello['pages'],[1,2,3,4]);self.assertEqual(hello['catalog'],1)
        current=self.state(stream,4)
        self.assertEqual(current['values']['diy.cat'],0);self.assertEqual(current['values']['diy.filter'],0)
        request={'type':'action','id':str(uuid.uuid4()),'epoch':hello['epoch'],'action':'diy_sel','argument':1}
        self.send(stream,request);self.assertEqual(self.until(stream,'reply',request['id'])['status'],'ok')
        current=self.state(stream,4);self.assertEqual(current['values']['diy.sel.uid'],102);self.assertEqual(current['values']['fixture.writes'],0)
        for name,value in [('diy_sel',9999),('diy_fav',0),('phone_open',0),('bag_sort',0)]:
            request=dict(request,id=str(uuid.uuid4()),action=name,argument=value,inventory=current['inventory'],sequence=1)
            self.send(stream,request);self.assertNotEqual(self.until(stream,'reply',request['id'])['status'],'ok')
        self.state(stream,2)
        request=dict(request,id=str(uuid.uuid4()),action='diy_sel',argument=0)
        self.send(stream,request);self.assertEqual(self.until(stream,'reply',request['id'])['status'],'unsupported')
        rid=str(uuid.uuid4());self.send(stream,{'type':'page','id':rid,'page':6});self.assertEqual(self.until(stream,'reply',rid)['status'],'unsupported')

if __name__=='__main__':unittest.main()
