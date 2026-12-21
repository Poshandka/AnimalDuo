"""Windows tool adapter for the original shader compiler subprocess only.
This module is never imported by the Mac build, except by the isolated compatibility tests.
"""
import sys,os,shutil,subprocess,time,runpy,json
from pathlib import Path

def compiler_args(sdk,name,flags,bin_dir):
    if sdk not in ('iphoneos','macosx') or name not in ('metal','metallib'):
        raise ValueError("Unexpected Metal tool")
    command=[str(Path(bin_dir)/(name+'.exe'))]
    if name=='metal' and '--version' not in flags:
        default='18.0' if sdk=='iphoneos' else '15.0'
        version=next((a.split('=',1)[1] for a in flags if a.startswith(('-mios-version-min=','-mmacosx-version-min='))),default)
        command+=['-target','air64-apple-'+('ios' if sdk=='iphoneos' else 'macos')+version]
    return command+[f for f in flags if not f.startswith(('-mios-version-min=','-mmacosx-version-min='))]

def adapt(args,bin_dir):
    a=list(map(os.fspath,args))
    if Path(a[0]).name=='dmsh_xlate':
        return ['dotnet',str(Path(a[0]).with_suffix('.dll')),*a[1:]]
    if a[0]=='xcrun' and a[1] in ('-sdk','--sdk'):
        return compiler_args(a[2],a[3],a[4:],bin_dir)
    return args

def setup(repo):
    """Only a fresh private checkout is adapted. Chain source hashes and DLL checks stay in place."""
    def change(rel,edits):
        path=repo/rel
        data=path.read_text(encoding='utf-8')
        for before,after,n in edits:
            if data.count(before)!=n:raise RuntimeError('Portability check failed for '+path.name)
            data=data.replace(before,after)
        path.write_text(data,encoding='utf-8',newline='\n')
    change('scripts/build_ipa_from_nsp.py',[
      ("repo / 'dm/gfx/tools/own_compilers.py', sh / 'pkg', sh / 'cache'", "repo / 'windows_metal.py', sh / 'pkg', sh / 'cache'",1)])
    change('dm/gfx/tools/shader_split.py',[
      ("subprocess.run(['zstd', '-d', '-c', '-q', path], capture_output=True, check=True).stdout","zstd_mod().decompress(d)",1),
      ("os.path.relpath(os.path.join(dp, f), romfs)", "os.path.relpath(os.path.join(dp, f), romfs).replace(chr(92),'/')",2)])
    change('dm/gfx/tools/dmsh_mtlcache.py',[
      ("getattr(ctypes.CDLL(None, use_errno=True), 'clonefile', None)","None",1)])
    # The published .NET assemblies are portable IL. The upstream dependency
    # manifest specifies its packaging machine even though it has no native assets.
    dep=repo/'dm/gfx/tools/dmsh_xlate_bin/dmsh_xlate.deps.json'
    data=json.loads(dep.read_bytes())
    rid=data['runtimeTarget']['name']
    framework=rid.split('/')[0]
    items=data['targets'][rid]
    if rid!=framework+'/osx-arm64' or data['targets'][framework] or not items or any(
            'native' in item or 'runtimeTargets' in item for item in items.values()):
        raise RuntimeError('Unexpected .NET translator dependencies')
    data['runtimeTarget']['name']=framework
    data['targets']={framework:items}
    dep.write_text(json.dumps(data),encoding='utf-8')
    shutil.copyfile(Path(__file__),repo/'windows_metal.py')

def main():
    # The locked translator DLL, sources, shader compiler and generated code stay intact.
    tools=Path(__file__).resolve().parent/'dm/gfx/tools'
    box=os.environ['ANIMALDUO_METAL_BIN']
    original_run=subprocess.run
    def dispatch(args,*extra,**kw):
        if isinstance(args,(tuple,list)) and len(args)>1:
            if args[0]=='which' and args[1]=='spirv-cross':
                p=shutil.which('spirv-cross')
                return subprocess.CompletedProcess(args,0 if p else 1,(p or '')+'\n','')
            if args[0]=='xcrun' and len(args)>3 and args[3] in ('--show-sdk-version','--show-sdk-build-version'):
                # The cache identity also includes both actual compiler version strings.
                return subprocess.CompletedProcess(args,0,'Windows Metal tools '+args[2]+'\n','')
            if args[0]=='spirv-cross':
                # MSVCRT tools may use the system codepage. All job paths share the same volume.
                files=[Path(x) for x in args[1:] if isinstance(x,(str,os.PathLike)) and Path(x).is_absolute()]
                if files and 'cwd' not in kw:
                    cur=files[0].parent
                    kw['cwd']=str(cur)
                    args=[args[0],*(os.path.relpath(os.fspath(x),cur) if isinstance(x,(str,os.PathLike)) and Path(x).is_absolute() else x for x in args[1:])]
            args=adapt(args,box)
            if '--version' in args and Path(args[0]).name in ('metal.exe','metallib.exe'):
                version=original_run(args,*extra,**kw)
                if not version.stdout and version.stderr and not version.returncode:version.stdout=version.stderr
                return version
        return original_run(args,*extra,**kw)
    original_replace=os.replace
    def replace(src,dst,*a,**kw):
        for attempt in range(9):
            try:return original_replace(src,dst,*a,**kw)
            except PermissionError:
                if attempt==8:raise
                time.sleep(0.02*(1+attempt))
    os.replace=replace
    subprocess.run=dispatch
    try:
        runpy.run_path(str(tools/'own_compilers.py'),run_name='__main__')
    finally:
        subprocess.run=original_run
        os.replace=original_replace

if __name__=='__main__': main()
