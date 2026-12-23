"""Public entry point for Windows and Mac. All user material stays in a private job outside the tool."""
from pathlib import Path
import argparse,sys,subprocess,os,json,zipfile,tempfile,hashlib,shutil,stat,time,re,signal,platform
HERE=Path(__file__).resolve().parent
def tool_root():
    if HERE.name=='tools':
        if HERE.parent.name=='Resources' and HERE.parent.parent.name=='Contents':
            return HERE.parents[2]
        if (HERE.parent/'AnimalDuo.exe').is_file():return HERE.parent
    return HERE
sys.path.insert(0,str(HERE))
import stages,host,pack
from stages import ensure,InputError,emit

def sha(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()

def mac_bundle():
    return sys.platform == 'darwin' and HERE.name == 'tools' and HERE.parent.name == 'Resources'


def tools(win):
    bundled = mac_bundle()
    if bundled:
        import mac_runtime
        mac_runtime.activate(HERE)
        extra=[]
    elif win:
        runtime=HERE/'dotnet'
        if (runtime/'dotnet.exe').is_file():
            os.environ.update(DOTNET_ROOT=str(runtime),DOTNET_ROOT_X64=str(runtime),DOTNET_MULTILEVEL_LOOKUP='0')
        search=[runtime,HERE/'bin']
        for k in ['ANIMALDUO_METAL_BIN','VULKAN_SDK','VK_SDK_PATH','ProgramFiles','ProgramFiles(x86)']:
            if os.environ.get(k):
                base=Path(os.environ[k])
                if k.startswith('Program'):
                    search.extend([base/'dotnet'])
                    for parent in sorted(base.glob('Metal Developer Tools*'),reverse=True):
                        search.extend([parent/'bin',parent/'metal/bin',parent])
                else:search.extend([base/'Bin',base])
        for parent in sorted(Path('C:/VulkanSDK').glob('*'),reverse=True):search.append(parent/'Bin')
        extra=[p for p in search if p.is_dir()]
        os.environ['NoDefaultCurrentDirectoryInExePath']='1'
    else:
        extra=[Path(path) for path in ['/opt/homebrew/bin','/usr/local/bin','/usr/local/share/dotnet','/usr/bin','/bin','/usr/sbin','/sbin']]
        extra.insert(0,Path(sys.executable).parent)
    if extra:
        os.environ['PATH']=os.pathsep.join([*map(str,extra),os.environ.get('PATH','')])
    missing=[]
    if not shutil.which('spirv-cross'):missing.append('SPIRV-Cross（Vulkan SDK）' if win else 'spirv-cross')
    dot=shutil.which('dotnet')
    if bundled:
        ensure(dot is not None, '未找到内置 .NET 运行时。')
    elif not dot:missing.append('.NET 10 Desktop Runtime' if win else '.NET 10 SDK')
    else:
        rt=subprocess.run([dot,'--list-runtimes' if win else '--list-sdks'],capture_output=True,text=True,errors='replace',timeout=25)
        if not re.search(r'(?m)^'+(r'Microsoft\.NETCore\.App ' if win else '')+r'10\.',rt.stdout):
            missing.append('.NET 10 Runtime' if win else '.NET 10 SDK')
    if win:
        cmd=shutil.which('metal.exe')
        if cmd and (Path(cmd).with_name('metallib.exe')).is_file():
            os.environ['ANIMALDUO_METAL_BIN']=str(Path(cmd).parent)
        else:missing.append('Metal Developer Tools for Windows（5.x 或更新）')
    else:
        if not shutil.which('zstd'):missing.append('zstd')
        if not shutil.which('xcrun'):missing.append('Xcode')
    for name in ('capstone','lz4.block','fontTools'):
        try:__import__(name)
        except (ImportError,OSError):missing.append(name.split('.')[0])
    try:__import__('compression.zstd')
    except ImportError:
        try:__import__('backports.zstd')
        except ImportError:missing.append('backports.zstd')
    if bundled and missing:
        raise InputError('无法加载内置组件 '+ '、'.join(missing)+'，请重新解压整个助手。')
    ensure(not missing,'请先安装或检查 '+'、'.join(missing)+'，然后重新检测。')
    check=subprocess.run(['spirv-cross','--revision'],capture_output=True,timeout=15)
    ensure(check.returncode==0,'无法启动 SPIRV-Cross。')
    if not bundled:pack.fonts(os.environ.get('ANIMALDUO_FONT'))

def test_metal(job,win,*,mac=False):
    # Minimal original empty compute shader. Exercise the real translator before importing anything.
    import struct
    words=[0x07230203,0x00010000,0,5,0,
        0x20011,1,0x3000e,0,1,0x5000f,5,3,0x6e69616d,0,0x60010,3,17,1,1,1,
        0x20013,1,0x30021,2,1,0x50036,1,3,0,2,0x200f8,4,0x100fd,0x10038]
    (job/'probe.spv').write_bytes(struct.pack('<'+'I'*len(words),*words))
    cross=subprocess.run(['spirv-cross','probe.spv','--msl','--output','cross.metal'],cwd=job,capture_output=True,timeout=30)
    ensure(cross.returncode==0 and (job/'cross.metal').is_file() and b'kernel' in (job/'cross.metal').read_bytes(),'SPIRV-Cross 未能转换测试程序。')
    src=job/'probe.metal'
    src.write_text('#include <metal_stdlib>\nusing namespace metal;\nkernel void checkKernel(device uint* dst [[buffer(0)]], uint id [[thread_position_in_grid]]){dst[id]=id;}\n',encoding='ascii')
    targets=('iphoneos','macosx')
    if mac_bundle():
        from mac_setup import metal_targets
        targets=metal_targets(mac)
    for sdk in targets:
        if sdk=='macosx':src=job/'cross.metal'
        air=job/(sdk+'.air');lib=job/(sdk+'.metallib')
        args=['-c','-O1','-fpreserve-invariance']
        if sdk=='iphoneos':args+=['-mios-version-min=18.0','-fmetal-math-mode=relaxed']
        for tool,flags in [('metal',args+[str(src),'-o',str(air)]),('metallib',[str(air),'-o',str(lib)])]:
            if win:
                from windows_metal import compiler_args
                cmd=compiler_args(sdk,tool,flags,os.environ['ANIMALDUO_METAL_BIN'])
            else:cmd=['xcrun','--sdk',sdk,tool]+flags
            if mac_bundle():
                from mac_setup import probe
                probe(*cmd,issue='metalBuild',timeout=60,
                      message='Metal 试编译失败。请检查 Xcode 的「设置 → 组件」或重新安装 Metal 工具链。')
                continue
            check=subprocess.run(cmd,cwd=job,capture_output=True,timeout=60)
            ensure(check.returncode==0,('Windows Metal 工具' if win else 'Xcode Metal 组件')+'未能编译 '+sdk+' 测试程序，请确认组件版本和安装路径。')
        if not lib.is_file() or lib.read_bytes()[:4]!=b'MTLB':
            if mac_bundle():
                from mac_setup import SetupError
                raise SetupError('metalBuild','Metal 输出不完整，请在 Xcode 中检查 Metal 工具链。')
            raise InputError('Metal 工具输出不完整。')

def unpack(job,win,*,mac=False):
    engine=HERE/'engine.zip'
    blank=HERE/'blank-host.zip'
    hashes=json.loads((HERE/'packages.json').read_text(encoding='utf-8'))
    for p in ([engine] if mac else [engine,blank]):
        ensure(p.is_file() and sha(p)==hashes[p.name],'工具包不完整，请重新解压。')
    if not mac:host.template(blank)
    with zipfile.ZipFile(engine) as z:
        for e in z.infolist():
            ensure(e.filename.startswith('AnimalDuo/') and '..' not in e.filename.split('/') and '\\' not in e.filename and ':' not in e.filename and not stat.S_ISLNK(e.external_attr>>16),'工具组件路径错误。')
        z.extractall(job)
    repo=job/'AnimalDuo'
    ensure((repo/'APP_BUILD').read_text().strip()==host.VERSION,'模板版本不匹配。')
    os.environ['ANIMALDUO_ENGINE']=str(repo)
    if win:
        from windows_metal import setup
        setup(repo)
    else:
        (repo/'dm/gfx/tools/dmsh_xlate_bin/dmsh_xlate').chmod(0o755)
    if mac:
        import mac_app
        mac_app.install_sources(repo,HERE,hashes)
    return repo,blank

def validate_inputs(folder,output,key):
    ensure(folder.is_dir(),'请选择游戏文件夹。')
    ensure(output.is_dir(),'请选择已存在的输出文件夹。')
    ensure(not output.is_relative_to(tool_root()),'请将输出放在工具目录之外。')
    ensure(not folder.is_relative_to(tool_root()),'请把游戏文件放在工具目录以外。')
    if sys.platform=='win32':
        ensure(len(str(output))<=96,'Windows 输出路径过长，请选择靠近盘符的短路径。')
        import ctypes
        fmt=ctypes.create_unicode_buffer(64)
        if ctypes.windll.kernel32.GetVolumeInformationW(str(output.anchor),None,0,None,None,None,fmt,len(fmt)):
            ensure(fmt.value.upper() not in ('FAT32','FAT'),'FAT32 不支持大于 4 GB 的文件，请改用 NTFS 或 exFAT。')
    ensure(',' not in str(output),'输出目录路径中不能有英文逗号。')
    if sys.platform=='darwin':
        # Avoid creating fake mount directories when a selected external volume is no longer attached.
        for p in (folder,output,key):
            if p.is_relative_to('/Volumes') and len(p.parts)>2:
                ensure(Path('/Volumes',p.parts[2]).is_mount(),'所选的外置盘没有挂载。')
    ensure(shutil.disk_usage(output).free >= 32*(1<<30),'输出盘剩余空间不足。请保留至少 32 GiB 可用空间。')

def start():
    p=argparse.ArgumentParser()
    p.add_argument('action',choices=['check','convert','verify-tool'])
    p.add_argument('--target',choices=['ios','mac-app'],default='ios',
                   help='ios builds an unsigned IPA. mac-app builds an Apple Silicon app on macOS.')
    p.add_argument('--input',type=Path)
    p.add_argument('--keys',type=Path)
    p.add_argument('--output',type=Path,required=True)
    a=p.parse_args()
    mac=a.target=='mac-app'
    if mac:
        ensure(sys.platform=='darwin','Mac 原生应用需要在 Apple 芯片 Mac 上生成。')
        import mac_app
        if not mac_bundle():mac_app.check_environment()
    win=sys.platform=='win32'
    if win:
        ensure((HERE/'reader/nx_extract.exe').is_file() and (HERE/'reader/LibHac.dll').is_file() and 'sitecustomize' in sys.modules,'工具组件缺失，请将整个压缩包解压后再打开。')
    ensure(win or sys.platform=='darwin','当前版本支持 Windows x64 和 macOS。')
    out=a.output.resolve(strict=True)
    ensure(out.is_dir() and not out.is_relative_to(tool_root()),'请选择工具目录外的可写文件夹。')
    if a.action!='verify-tool':
        ensure(a.input and a.input.is_dir(),'请选择本体和 3.0.3 更新所在的文件夹。')
        folder=a.input.resolve()
        key=(a.keys or folder/'prod.keys').resolve()
        validate_inputs(folder,out,key)
    emit('check',message='检查 Mac 编译工具和签名环境' if mac else '检查依赖和应用模板')
    before=time.monotonic()
    with tempfile.TemporaryDirectory(dir=out,prefix='.animalduo-') as name:
        job=Path(name)
        stages.prepare_environment(job)
        os.chdir(HERE)
        if mac_bundle():
            import mac_setup
            mac_setup.platform_tools(mac)
        tools(win)
        test_metal(job,win,mac=mac)
        if mac_bundle():
            emit('dependency',component='metal',detail='已通过 Mac 试编译' if mac else '已通过 Mac 和 iOS 试编译')
            mac_setup.check_font()
        repo,blank=unpack(job,win,mac=mac)
        if mac:
            try:mac_app.probe(job)
            except (InputError,subprocess.TimeoutExpired) as exc:
                if not mac_bundle():raise
                raise mac_setup.SetupError('sign','编译或本机签名验证失败。请检查 Xcode 和输出盘权限，建议使用 APFS。') from exc
        reader = HERE / 'runtime/reader/nx_extract' if mac_bundle() else None
        if win or reader is not None:
            executable = HERE / 'reader/nx_extract.exe' if win else reader
            pre=subprocess.run([executable],cwd=job,capture_output=True,timeout=40)
            ensure(b'usage: nx_extract' in pre.stderr+pre.stdout,'本机读取组件无法启动，请检查解压包与内置运行时。')
            dll=repo/'dm/gfx/tools/dmsh_xlate_bin/dmsh_xlate.dll'
            check=subprocess.run(['dotnet',dll,'--source-sha'],cwd=job,capture_output=True,text=True,errors='replace',timeout=40)
            ensure(check.returncode==0 and check.stdout.strip()=='f21af1efa737a270','无法加载 .NET 图形转译组件，请检查 .NET 10。')
        if a.action=='verify-tool':
            if reader is not None:
                emit('checked',message='内置组件、Xcode 和 Metal 检查通过。' if not mac else '内置组件、Metal、Mac 编译和本机签名检查通过。')
                return
            emit('checked',message='Mac 编译、Metal 和本机签名检查通过。' if mac else '模板和构建环境检查通过。')
            return
        _,family,_=stages.selection(stages.driver(repo),folder,key)
        emit('checked',dlc=len(family['dlc']),message='环境检查通过，已识别本体、3.0.3 更新和 '+str(len(family['dlc']))+' 个 DLC。')
        if a.action=='check':return
        facts=stages.run(repo,job,folder,key,mac=mac,reader=reader)
        font=os.environ.get('ANIMALDUO_FONT')
        if mac:
            executable=mac_app.build_host(repo,job)
            temporary,size=mac_app.assemble(repo,job,executable,facts,font)
            target=pack.publish(temporary,out,mac_app.NAME)
        else:
            temporary,details=pack.build_ipa(repo,job,blank,font)
            size=details['ipa_bytes']
            target=pack.publish(temporary,out)
    emit('done',file=str(target),target=a.target,size=size,elapsed=round(time.monotonic()-before,1))

def fail(error):
    if isinstance(error,InputError):msg=str(error)
    elif isinstance(error,PermissionError):msg='无法读写所选目录，请检查访问权限或换用本地可写目录。'
    elif isinstance(error,subprocess.TimeoutExpired):msg='构建工具启动超时，请检查 Metal 和 .NET。'
    elif isinstance(error,FileNotFoundError):msg='缺少文件或工具，请检查依赖、输出盘和解压内容。'
    elif isinstance(error,OSError) and error.errno==28:msg='输出盘可用空间不足，未覆盖原文件。'
    elif type(error).__name__=='BuildError':
        text=str(error).lower()
        if 'shader' in text or 'dmsh' in text:msg='图形转换失败。请核对版本、Metal 工具和 SPIRV-Cross。'
        elif 'patch_nso' in text:msg='程序模块转译失败，请检查 3.0.3 版本和程序依赖。'
        else:msg='未完成读取或转换，请核对本体、更新和用户提供的文件。'
    else:msg='转换未完成，原文件已保留。错误类型为 '+type(error).__name__+'。'
    issue=getattr(error,'issue',None)
    emit('failed',message=msg,**({'issue':issue} if issue else {}))

if __name__=='__main__':
    try:start()
    except (KeyboardInterrupt,BrokenPipeError):sys.exit(130)
    except Exception as error:
        fail(error)
        sys.exit(1)
