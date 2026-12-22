"""Local unsigned IPA assembly and validation. Never consumes an existing IPA."""
import ctypes, hashlib,json,os,plistlib,runpy,shutil,stat,subprocess,sys,time,zipfile
from pathlib import Path
from stages import TITLE,CHAIN,MODULES,UPDATE,ensure,emit
import host
MARKER='Movie/OpeningMovie.webm'
NAME=f'AnimalDuo-{host.VERSION}-Standalone.ipa'
PREFIX=host.APP
NO_COMPRESS=('.barslistpack','.bwav','.pack','.srsizetable','.szs','.webm','.xtx','.zs','.metallib')
INDEX='dm/resource-files.plist'
DESCRIPTOR='dm/resource-set.plist'

def fonts(choice=None):
    if os.name=='nt':
        d=Path(os.environ.get('WINDIR',r'C:\Windows'))/'Fonts'
        options=[d/n for n in ('ARIALUNI.TTF','msyh.ttc','msyh.ttf','simhei.ttf','meiryo.ttc','malgun.ttf','arial.ttf')]
        label=d/'arialbd.ttf'
    else:
        d=Path('/System/Library/Fonts/Supplemental')
        options=[d/'Arial Unicode.ttf']
        label=d/'Arial Rounded Bold.ttf'
    f=Path(choice) if choice else next((p for p in options if p.is_file()),None)
    ensure(f and f.is_file() and f.suffix.lower() in ('.ttf','.ttc'),'请指定本机可用的标准字体文件（TTF 或 TTC）。')
    return f,label if label.is_file() else None

def write_fonts(repo,dm,choice):
    folder=dm/'font';folder.mkdir()
    standard=folder/'standard.ttf'
    src,button=fonts(choice)
    if src.suffix.lower()=='.ttc':
        from fontTools.ttLib import TTFont
        with TTFont(str(src),fontNumber=0) as f:
            ensure('glyf' in f,'这个字体集合不含 TrueType 轮廓，请换用 TTF。')
            f.save(str(standard))
    else:shutil.copyfile(src,standard)
    subprocess.run([sys.executable,'-B',repo/'dm/tools/make_ext_font.py',folder/'nintendo_ext.ttf',button or standard],
                   stdout=subprocess.DEVNULL,check=True)

def newline_copy(src,out):
    if sys.platform=='win32':out.write_bytes(src.read_bytes().replace(b'\r\n',b'\n'))
    else:shutil.copyfile(src,out)

def prepare_files(repo,work,blank,choice=None):
    app=work/'client'
    app.mkdir()
    host.template(blank,app)
    dm=app/'dm'
    patched=work/('patched_'+UPDATE)
    game=work/'extract'/UPDATE
    for m in MODULES:
        for ext in ('fixups','cuts','gates','obs'):
            path=patched/(m+'.'+ext+'.tsv')
            newline_copy(path,dm/path.name)
    profile=repo/'dm/games'/TITLE
    for name in ['shader_map.tsv','pso_manifest.tsv','c1_full.tsv','cb_extent.tsv','shader_pairs.tsv','pso_pairs.tsv']:
        p=profile/name
        if name=='pso_pairs.tsv' and not p.exists():continue
        newline_copy(p,dm/name)
    subprocess.run([sys.executable,'-B',repo/'dm/games/settings.py',TITLE,patched,game/'control.nacp',dm/'launcher.json'],
                   env=dict(os.environ,GFXAPI='nvn'),stdout=subprocess.DEVNULL,check=True)
    ensure(json.loads((dm/'launcher.json').read_text(encoding='utf-8'))['settings'],'没有生成启动设置。')
    write_fonts(repo,dm,choice)
    digest=host.fill(app/'DmIOS',patched)
    host.validate_filled((app/'DmIOS').read_bytes(),patched)
    sources=[('romfs/',game/'RomFS'),('msl/b-'+CHAIN+'/',work/'shader/ios'/('b-'+CHAIN))]
    if (work/'aoc').is_dir():sources.append(('aoc/',work/'aoc'))
    sources.append(('',app))
    return sources,digest

def check_path(name):
    parts=name.rstrip('/').split('/')
    ensure(all(p not in ('','.','..') and not any(ord(c)<32 or c in '\\:' for c in p) for p in parts),'数据文件路径异常。')
    ensure(not any(p.casefold() in ('_codesignature','embedded.mobileprovision','personal.dat','main.dat','mainheader.dat','personalheader.dat','save','saves')
                   or p.lower().endswith(('.keys','.p8','.p12','.mobileprovision','.nsp','.xci')) for p in parts),'不允许打包存档、密钥、证书或游戏原始安装文件。')

def walk(folder,prefix):
    ensure(folder.is_dir() and not folder.is_symlink(),'资源目录缺失或指向外部。')
    if prefix:yield prefix,None
    with os.scandir(folder) as entries:
        items=sorted(entries,key=lambda p:p.name)
    for item in items:
        n=item.name
        if n=='.DS_Store' or n.startswith('._'):continue
        path=Path(item.path)
        ensure(not item.is_symlink() and not (hasattr(path,'is_junction') and path.is_junction()),'资源目录中有链接。')
        if item.is_dir(follow_symlinks=False):yield from walk(path,prefix+n+'/')
        else:
            ensure(item.is_file(follow_symlinks=False),'发现非普通资源文件。')
            if prefix.startswith('msl/'):
                if n.endswith('_bp.metallib'):continue
                if n.endswith('.metallib'):
                    with path.open('rb') as file:
                        head=file.read(24)
                    ensure(head[:4]==b'MTLB' and int.from_bytes(head[16:24],'little')==item.stat().st_size,'发现损坏的 Metal 库。')
            yield prefix+n,path

def put(z,name,p=None):
    info=zipfile.ZipInfo(name,(2026,1,1,0,0,0))
    info.create_system=3
    if p is None:
        info.external_attr=((stat.S_IFDIR|0o755)<<16)|16
        z.writestr(info,b'')
        return
    info.external_attr=(stat.S_IFREG|(0o755 if name==PREFIX+'DmIOS' else 0o644))<<16
    info.compress_type=zipfile.ZIP_STORED if name.lower().endswith(NO_COMPRESS) else zipfile.ZIP_DEFLATED
    info.file_size=p.stat().st_size
    with p.open('rb') as r,z.open(info,'w',force_zip64=info.file_size>=2**31) as f:shutil.copyfileobj(r,f,1<<20)

def build_ipa(repo,work,blank,choice=None):
    facts=json.loads((work/'prepared.json').read_text())
    emit('modules')
    sources,digest=prepare_files(repo,work,blank,choice)
    pending=work/'local-result.ipa'
    tick=time.monotonic()
    emit('pack')
    names=set()
    with zipfile.ZipFile(pending,'x',allowZip64=True) as z:
        for n in ('Payload/',PREFIX,PREFIX+'msl/'):put(z,n)
        for prefix,src in sources:
            for n,p in walk(src,prefix):
                check_path(n)
                ensure(n not in names,'输出文件发生重复。')
                names.add(n)
                put(z,PREFIX+n,p)
                if time.monotonic()-tick>1:
                    emit('pack',files=len(names),bytes=z.fp.tell());tick=time.monotonic()
    emit('index')
    index=runpy.run_path(str(repo/'dm/ios/tools/persistent_resources.py'),run_name='resource_index')
    meta=index['index_ipa'](pending,work,TITLE,'3.0.3',CHAIN,MARKER)
    with zipfile.ZipFile(pending,'a',allowZip64=True) as z:
        for n in [INDEX,DESCRIPTOR]:put(z,PREFIX+n,work/Path(n).name)
    emit('verify')
    with zipfile.ZipFile(pending) as z:
        items=z.infolist()
        ensure(len(z.namelist())==len(set(z.namelist())) and len(items)==len(names)+5,'安装包目录校验失败。')
        for item in items:
            ensure(not stat.S_ISLNK(item.external_attr>>16)and not item.flag_bits&1,'安装包含有异常条目。')
        info=host.appinfo(z.read(PREFIX+'Info.plist'))
        ensure(z.getinfo(PREFIX+'DmIOS').external_attr>>16&0o111,'程序缺少执行权限。')
        raw=z.read(PREFIX+'DmIOS')
        host.validate_filled(raw,work/('patched_'+UPDATE))
        ensure(hashlib.sha256(raw).hexdigest()==digest,'主程序完整性校验失败。')
        del raw
        descriptor=plistlib.loads(z.read(PREFIX+DESCRIPTOR))
        ensure(descriptor==meta and hashlib.sha256(z.read(PREFIX+INDEX)).hexdigest()==meta['manifestSHA256'],'安装清单校验失败。')
        ensure(z.getinfo(PREFIX+'romfs/'+MARKER).file_size>0 and z.getinfo(PREFIX+'dm/font/standard.ttf').file_size>0,'游戏内容或字体缺失。')
        ensure(sum(n.startswith('msl/') and n.endswith('_b.metallib') for n in names)==facts['shaders'],'Metal 库数量不一致。')
        ensure(sum(n.startswith('aoc/') and n.count('/')==2 and n.endswith('/') for n in names)==facts['dlc'],'附加内容数量不一致。')
        ensure(z.testzip() is None,'安装包 CRC 校验失败。')
    facts.update(ipa_bytes=pending.stat().st_size,manifest_files=meta['files'],entries=len(items),crc=True,
                 game_version=info['CFBundleShortVersionString'],version=info['CFBundleVersion'],signed=False,verified_sections=9)
    (work/'result.json').write_text(json.dumps(facts))
    return pending,facts

def publish(pending,output,name=NAME):
    stem,suffix=os.path.splitext(name)
    for num in range(1,1000):
        file=output/(name if num==1 else f'{stem}-{num}{suffix}')
        if os.path.lexists(file):continue
        try:
            if sys.platform=='darwin':
                libc=ctypes.CDLL(None,use_errno=True)
                if libc.renamex_np(os.fsencode(pending),os.fsencode(file),4):
                    err=ctypes.get_errno()
                    raise OSError(err,os.strerror(err))
            elif os.name=='nt':pending.rename(file)
            else:raise ValueError('Unsupported operating system')
        except FileExistsError:continue
        return file
    raise ValueError('Too many files in output directory')
