"""Checks an unsigned iOS host with blank, page-aligned module slots.

Only release 3.0.3 is supported. The layout is a list of lengths, never bytes
taken from an executable. Keep codesigning outside this tool.
"""
from pathlib import Path
import hashlib,os,struct,zipfile,plistlib,stat
from stages import ensure,MODULES,TITLE
PAGES={'main':(66093056,28344320,7929856),'subsdk0':(3506176,3244032,409600),'sdk':(6701056,6275072,671744)}
BUNDLE='org.nxnative.'+TITLE.lower()
APP='Payload/DmIOS.app/'
VERSION='3.0.86'

def inspect(binary,blank):
    magic,cpu,_,kind,n,size,_,_=struct.unpack_from('<8I',binary)
    ensure((magic,cpu,kind)==(0xfeedfacf,0x0100000c,2) and size+32<=len(binary),'iOS 模板格式错误。')
    slots={}
    for m,(x,w,y) in PAGES.items():
        slots[('__TEXT','__dm'+m+'x0')]=(m,0,x)
        slots[('__DM'+m+'W','__img')]=(m,1,w)
        slots[('__TEXT','__dm'+m+'x1')]=(m,2,y)
    found={}; offset=32;platform=0
    for _ in range(n):
        cmd,length=struct.unpack_from('<II',binary,offset)
        ensure(8<=length<=32+size-offset and cmd!=0x1d,'应用模板已签名或不完整。')
        if cmd==0x32: platform=struct.unpack_from('<I',binary,offset+8)[0]
        if cmd==0x19:
            count=struct.unpack_from('<I',binary,offset+64)[0]
            ensure(72+80*count<=length,'程序区段不完整。')
            for i in range(count):
                section,segment,address,num,pos=struct.unpack_from('<16s16sQQI',binary,offset+72+i*80)
                k=(segment.rstrip(b'\0').decode(),section.rstrip(b'\0').decode())
                if k not in slots:
                    ensure(not k[0].startswith('__DM') and not k[1].startswith('__dm'),'发现未授权的游戏模块。')
                    continue
                m,index,wanted=slots[k]
                ensure((m,index) not in found and num==wanted and pos%16384==0 and address%16384==0 and pos>=32+size and pos+num<=len(binary),'应用插槽布局不一致。')
                if blank: ensure(binary.count(b'\0',pos,pos+num)==num,'空模板含有非零游戏数据，已中止。')
                found[(m,index)]=(pos,num)
        offset+=length
    spans=sorted(found.values())
    ensure(len(found)==9 and platform==2 and offset==32+size and all(a+n<=b for (a,n),(b,_) in zip(spans,spans[1:])),'应用模板缺失或有重叠。')
    ensure(b'LauncherView' in binary and b'RemoteCompanionView' in binary,'缺少本机启动界面或副屏。')
    return found

def appinfo(info):
    p=plistlib.loads(info)
    ensure(p['CFBundleIdentifier']==BUNDLE and p['CFBundleExecutable']=='DmIOS'
           and p['CFBundleVersion']==VERSION and p['CFBundleShortVersionString']=='3.0.3'
           and set(p['UIDeviceFamily'])=={1,2} and p['MinimumOSVersion']=='26.0','应用版本与模板不匹配。')
    return p

def template(blob,destination=None):
    with zipfile.ZipFile(blob) as z:
        seen=set()
        for item in z.infolist():
            n=item.filename
            allow=(n in ('Info.plist','DmIOS','PkgInfo','Assets.car','AppIcon60x60@2x.png','AppIcon76x76@2x~ipad.png',
                         'dm/companion.json','dm/companion-ui.json','dm/companion-license.txt')
                   or (n.startswith('zh-Hans.lproj/') and n.endswith('.strings')) or
                   (n.startswith('dm/companion-licenses/') and n.endswith(('.txt','.json'))))
            ensure(allow and n.casefold() not in seen and all(p not in ('','.','..') for p in n.split('/')) and
                   '\\' not in n and ':' not in n and not stat.S_ISLNK(item.external_attr>>16) and item.file_size<160*1024**2,'应用模板包含额外文件。')
            seen.add(n.casefold())
            data=z.read(item)
            if n=='DmIOS':inspect(data,True)
            elif n=='Info.plist':appinfo(data)
            if destination:
                target=destination/n
                target.parent.mkdir(exist_ok=True,parents=True)
                target.write_bytes(data)
                if n=='DmIOS': target.chmod(0o755)
        ensure({'dmios','info.plist','pkginfo','dm/companion.json','dm/companion-ui.json'}<=seen,'模板文件缺失。')
    return len(seen)

def fill(binary,patched):
    """Populate the nine reserved sections from this user's freshly converted modules."""
    data=bytearray(binary.read_bytes())
    slots=inspect(data,True)
    for m in MODULES:
        source=patched/(m+'.patched.bin')
        meta={line[2:].split()[0]:int(line[2:].split()[1],16) for line in (patched/(m+'.fixups.tsv')).read_text().splitlines()
              if line.startswith(('# TEXT_END\t','# PATCH_OFF\t'))}
        align=lambda n:(n+16383)//16384*16384
        length=source.stat().st_size
        a=align(meta['TEXT_END']);b=meta['PATCH_OFF']
        ensure((a,b-a,align(length)-b)==PAGES[m],'游戏程序布局不匹配，不能在此模板上使用。')
        with source.open('rb') as stream:
            for index in range(3):
                pos,num=slots[(m,index)]
                amount=min(num,length-stream.tell())
                ensure(stream.readinto(memoryview(data)[pos:pos+amount])==amount,'程序模块读取不完整。')
            ensure(not stream.read(1),'程序模块超出预留范围。')
    binary.write_bytes(data)
    return hashlib.sha256(data).hexdigest()

def validate_filled(data,patched):
    slots=inspect(data,False)
    for m in MODULES:
        with (patched/(m+'.patched.bin')).open('rb') as f:
            for index in range(3):
                pos,length=slots[(m,index)]
                original=f.read(length)
                ensure(memoryview(data)[pos:pos+len(original)]==original and not any(data[pos+len(original):pos+length]),'程序模块校验失败。')
            ensure(not f.read(1),'模块未完整写入。')
