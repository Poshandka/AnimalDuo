"""AnimalDuo 3.0.86. Run the existing offline conversion components for one profile.
Only the caller's newly-created private work directory is writable by this code.
"""
from pathlib import Path
import importlib.util
import json, os, sys, time, tempfile, subprocess, shutil, re
TITLE = '01006F8002326000'
UPDATE = 'v2228224'
MODULES = ('main','subsdk0','sdk')
CHAIN = '60e8164af967'
class InputError(Exception): pass

def ensure(ok, msg):
    if not ok:
        raise InputError(msg)

# Stable, path-free progress for both native front ends.
STEPS={
    'build nx_extract':('准备本地读取组件',3,5),
    'extract v2228224':('读取本体与更新',5,10),
    'extract DLC':('读取追加内容',10,11),
    'rewrite':('转译程序模块',11,21),
    'shader split':('分析图形数据',21,28),
    'iOS shaders':('编译着色器',28,89),
    'Mac shaders':('编译 Mac 着色器',28,89)
}
LABELS={
    'check':('检查依赖和应用模板',1), 'checked':('环境检查通过',3),
    'prepared':('转译完成',89),'modules':('写入程序模块和字体',90),
    'pack':('打包完整 IPA',91),'index':('生成资源校验清单',97),
    'verify':('校验安装包和所有资源',99),'done':('完整 IPA 已生成，安装前需要签名。',100)
}
def emit(stage, **details):
    if stage in LABELS:
        label,step=LABELS[stage]
        if stage=='pack' and details.get('bytes'):
            label+=f"  ·  {details['bytes']/1e9:.2f} GB"
            step+=min(5,int(details['bytes']/2e9))
        if stage=='done':
            if details.get('target')=='mac-app':
                label=f"Mac 应用已生成并通过本机签名验证，大小 {details['size']/1e9:.2f} GB。"
            else:label=f"已生成 {details['size']/1e9:.2f} GB 的完整 IPA，安装前需要签名。"
        details.setdefault('message',label)
        details.setdefault('percent',step)
    print(json.dumps(dict(ev='local',stage=stage,**details),ensure_ascii=False),flush=True)

def status(obj):
    name=obj.get('name')
    if name not in STEPS or obj.get('ev') not in ('stage','progress'):return
    text,lower,upper=STEPS[name]
    # ShaderWatch restarts its counter for each pass. Never report the cache
    # scan as completed compilation, or use the scan rate for the compile ETA.
    shader=name in ('iOS shaders','Mac shaders')
    phase=obj.get('step')
    if shader:
        if phase=='cache check':text,lower,upper='核对着色器缓存',28,29
        elif phase=='translating':text,lower,upper='转换着色器',29,31
        elif phase=='compiling':lower,upper=31,88
        elif phase=='finishing':text,lower,upper='整理着色器库',88,89
        elif not phase:text,upper='准备着色器',28
    val=lower
    if obj.get('total') and obj.get('done') is not None:
        amount=max(0,min(1,obj['done']/obj['total']))
        val=int(lower+(upper-lower)*amount)
        if shader:
            text+=f"  ·  {int(obj['done']):,} / {int(obj['total']):,}"
            if phase=='compiling' and obj.get('eta') and obj['eta']>60 and obj['done']>120:
                text+=f"  ·  预计还需 {int(obj['eta']/60)+1} 分钟"
    emit('building',percent=val,message=text)

def driver(repo):
    spec=importlib.util.spec_from_file_location('animalduo_driver',repo/'scripts/build_ipa_from_nsp.py')
    a=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(a)
    a.PROG=a.Progress('json')
    a.PROG._json=status
    return a

def selection(a, folder, key):
    ensure(folder.is_dir(),'请选择存放本体和更新的文件夹。')
    try:
        title,fam=a.scan_nsps(folder)
    except (a.BuildError,ValueError,OSError,IndexError) as e:
        raise InputError('未识别到单一游戏。请将本体和 3.0.3 更新放在同一文件夹。') from e
    selected=[path for version,path in fam['updates'] if version==2228224]
    ensure(f'{title:016X}'==TITLE,'此版仅支持动森 3.0.3。')
    ensure(len(selected)==1,'请放入一份 3.0.3 更新，（v2228224）。')
    ensure(key.is_file() and key.stat().st_size>0,'请选取你自己的本机密钥文件。')
    files=[fam['base'],selected[0]]+[item[2] for item in fam['dlc']]
    ensure(all(p.is_file() and p.suffix.lower() in ('.nsp','.xci') for p in files),'请先将输入解压为 NSP 或 XCI。')
    return title,fam,files

def prepare_environment(work):
    # Do not let unrelated build settings select other files or other games.
    for key in list(os.environ):
        if key.startswith(('DM_', 'DMSH_', 'XLATE','IOSOUT','PYTHONPATH')):os.environ.pop(key,None)
    temp=work/'tmp'
    temp.mkdir(parents=True,exist_ok=True)
    env=dict(DM_LANG="zh-Hans",DM_SHOW_FPS="NO",DM_GAME=TITLE, GAME=TITLE,DM_ROOT=str(work),WORK=str(temp),TMPDIR=str(temp),TMP=str(temp),TEMP=str(temp),
             PYTHONUTF8='1',PYTHONDONTWRITEBYTECODE='1',PYTHONIOENCODING='utf-8',DOTNET_CLI_TELEMETRY_OPTOUT='1',
             DOTNET_NOLOGO='1',J=str(max(1,min(4,os.cpu_count() or 2))))
    os.environ.update(env)
    tempfile.tempdir=str(temp)
    return dict(os.environ)

def run(repo,work,folder,key,*,mac=False,reader=None):
    start=time.monotonic()
    env=prepare_environment(work)
    for name in ['dm/tools','dm/games']:
        sys.path.insert(0,str(repo/name))
    import game
    a=driver(repo)
    a.configure_dotnet(env)
    title,family,files=selection(a,folder,key)
    g=game.load(TITLE)
    ensure(tuple(g.words('modules'))==MODULES,'转译器与应用模板不匹配。')
    logs=work/'logs'
    logs.mkdir(exist_ok=True)
    ex=work/'extract'
    ex.mkdir(exist_ok=True)
    a.PROG.plan(5+int(bool(family['dlc'])))
    a.PROG.stage('build nx_extract')
    if reader is not None:
        ensure(reader.is_file() and not reader.is_symlink() and os.access(reader,os.X_OK),
               '内置读取组件无法启动，请重新解压转译助手。')
        nx=reader
    elif os.name=='nt':
        nx=Path(__file__).resolve().parent/'reader/nx_extract.exe'
        ensure(nx.is_file(),'缺少 Windows 输入组件，请完整解压工具包。')
    else:
        nx=a.build_nx_extract(repo,work,logs,env)
    a.PROG.end()
    extracted=a.extract(nx,key,ex,UPDATE,files[0],files[1],None,logs,g)
    ensure(not a.build_mismatch(extracted,UPDATE,g),'游戏版本不匹配。请使用 3.0.3 的本体和更新。')
    ensure((extracted/'RomFS'/g.get('romfs_marker')).is_file(),'本体内容不完整。')
    addons=a.extract_aoc(nx,key,repo,work,title,family,logs)
    dlc=sorted(p for p in addons.iterdir() if p.is_dir()) if addons else []
    binary=work/('patched_'+UPDATE)
    a.rewrite(sys.executable,repo,extracted/'ExeFS',binary,env,logs,g)
    a.chain_header(sys.executable,repo,env,logs)
    ensure(a.chain_of(repo)==CHAIN,'图形转换引擎与空白模板不匹配。')
    sh=work/'shader'
    sh.mkdir(exist_ok=True)
    a.split_shaders(sys.executable,repo,[extracted/'RomFS'],[extracted/'ExeFS/main'],sh/'pkg',env,logs,g,dlc_roms=dlc)
    xlate=repo/'dm/gfx/tools/dmsh_xlate_bin/dmsh_xlate'
    # Each job is clean. We never look in another player's files or use a bundled shader cache.
    libraries=a.build_shaders(sys.executable,repo,sh,xlate,env,logs,g,mac=mac)
    msg=(logs/'dmsh_build.log').read_text(errors='replace')
    result=re.search(r'shaders (\d+): ok (\d+)',msg)
    ensure(result and result[1]==result[2] and int(result[1])>0,'有着色器未成功编译。请检查 Metal 版本和输入文件。')
    count=int(result[1])
    ensure(sum(1 for p in (libraries/('b-'+CHAIN)).glob('*_b.metallib') if p.stat().st_size>0)==count,'着色器文件不完整。')
    facts=dict(dlc=len(dlc),modules=len(MODULES),shaders=count,shader_warnings=msg.count('warning:'),seconds=round(time.monotonic()-start,1))
    (work/'prepared.json').write_text(json.dumps(facts))
    emit('prepared',**facts)
    return facts
