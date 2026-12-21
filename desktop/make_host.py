"""Maintainer-only build. Needs no user's games, game program, save or keys.
Run in a folder with the pinned clean AnimalDuo source and src/ beside this script.
"""
import sys,os,hashlib,shutil,subprocess,plistlib,json,zipfile,stat
from pathlib import Path
w=Path(__file__).resolve().parent
sys.path.insert(0,str(w/'src'))
from host import PAGES, BUNDLE,VERSION,APP,template,inspect
from stages import TITLE,CHAIN,ensure
repo=w/'AnimalDuo'; ios=repo/'dm/ios'
ensure((repo/'APP_BUILD').read_text().strip()==VERSION and not (repo/'dm/games'/TITLE/'resident_catalog.json').exists(),'Unexpected source')
root=w/'build'; root.mkdir(exist_ok=True)
project=root/'project';gen=project/'Gen';dd=root/'derived'; dm=gen/'dm'
gen.mkdir(exist_ok=True,parents=True);dm.mkdir(exist_ok=True)
for t in ['Sources','tools']:
    link=project/t
    if not link.exists():link.symlink_to(ios/t, target_is_directory=True)
    ensure(link.is_symlink() and link.resolve()==ios/t,'Invalid build directory')
for d in ['main','src']:
    if (gen/d).is_dir():
        assert all(p.is_symlink() for p in (gen/d).iterdir())
        shutil.rmtree(gen/d)
spec=(ios/'project.yml').read_text()
spec=spec.replace('CURRENT_PROJECT_VERSION: $'+'{DM_APP_VERSION}','CURRENT_PROJECT_VERSION: "'+VERSION+'"')
spec=spec[:spec.index('    postBuildScripts:')]+spec[spec.index('    info:'):]
spec=spec.replace('DM_COPY_GAME_RESOURCES: YES','DM_COPY_GAME_RESOURCES: NO').replace('excludes: [Info.plist]', 'excludes: [Info.plist, "*.inc"]')
spec='\n'.join(s for s in spec.splitlines() if 'path: Gen/Assets.xcassets' not in s)
(project/'project.yml').write_text(spec+'\n')
tmp=w/'temp';tmp.mkdir(exist_ok=True)
env=dict(PATH=os.environ['PATH'],HOME=os.environ['HOME'],USER=os.environ['USER'],LANG='en_US.UTF-8',
         CLANG_MODULE_CACHE_PATH=os.environ['CLANG_MODULE_CACHE_PATH'],TMPDIR=str(tmp)+'/',PYTHONDONTWRITEBYTECODE='1',
         GAME=TITLE,DM_GAME=TITLE,DM_BUNDLE_ID=BUNDLE,DM_DISPLAY_NAME='AnimalDuo',DM_APP_VERSION='3.0.3',
         DM_APP_CATEGORY='public.app-category.simulation-games',DM_SHOW_FPS='NO',DM_APPICON='',DM_TEAM_ID='',
         DM_LANG='zh-Hans',DM_SCHEME_NAME='DmIOS',DM_COPY_GAME_RESOURCES='NO',DM_XCODE_OUTPUT_ROOT=str(dd))
def run(*args,out=False):
    with (root/'template-build.log').open('a') as log:
        return subprocess.run(list(map(str,args)),cwd=project,env=env,check=True,stdout=subprocess.PIPE if out else log,stderr=log,text=True).stdout
config=run(sys.executable,'-B',ios/'tools/gen_build.py',repo/'dm/host',gen,out=True)
flags=[];assembly=[]
for name,(a,b,c) in PAGES.items():
    for owner,part,sz in [('__TEXT','__dm'+name+'x0',a),('__DM'+name+'W','__img',b),('__TEXT','__dm'+name+'x1',c)]:
        assembly.extend(['    .section '+owner+','+part,'    .p2align 14','    .space '+str(sz)+', 0','    .p2align 14'])
    flags.append('-Wl,-segprot,__DM'+name+'W,rw,rw')
(gen/'embed.S').write_text('\n'.join(assembly)+'\n')
(gen/'dm.xcconfig').write_text(config+'OTHER_LDFLAGS = $(inherited) $(DM_FRAMEWORKS) '+' '.join(flags)+'\nDM_APPICON =\n')
eden=repo/'dm/third_party/eden_duo'
# Companion developers' original UI strings and layout only.
labels=eden/'acnh/companion-labels.json'
if labels.is_file():
    ui=json.loads((eden/'acnh/manifest.json').read_text())
    ui['apple_flavor']=json.loads(labels.read_text())
    (dm/'companion-ui.json').write_text(json.dumps(ui,ensure_ascii=False,separators=(',',':'))+'\n')
else:
    run(sys.executable,'-B',ios/'tools/gen_companion.py',eden/'acnh',dm/'companion-ui.json')
shutil.copyfile(repo/'dm/games'/TITLE/'companion.json',dm/'companion.json')
shutil.copyfile(eden/'LICENSE-GPL-3.0.txt',dm/'companion-license.txt')
ld=dm/'companion-licenses';ld.mkdir(exist_ok=True)
for f in [*eden.glob('LICENSE-*.txt'),eden/'NOTICES.txt',eden/'UPSTREAM.json']:shutil.copyfile(f,ld/f.name)
shutil.copyfile(eden.parent/'zstd/LICENSE',ld/'LICENSE-ZSTD.txt')
shutil.copyfile(repo/'LICENSE',ld/'LICENSE-HOST.txt')
run('xcodegen','generate','-q')
run('xcodebuild','-project',project/'DmIOS.xcodeproj','-scheme','DmIOS','-configuration','Release',
    '-destination','generic/platform=iOS','-derivedDataPath',dd,'-jobs','3',
    'CODE_SIGNING_ALLOWED=NO','CODE_SIGNING_REQUIRED=NO','CODE_SIGN_IDENTITY=','DM_COPY_GAME_RESOURCES=NO',
    'DM_XCODE_OUTPUT_ROOT='+str(dd),'SYMROOT='+str(dd/'Build/Products'),'OBJROOT='+str(dd/'Build/Intermediates.noindex'),
    'OTHER_CFLAGS=$(inherited) -ffile-prefix-map='+str(project)+'=/ui -ffile-prefix-map='+str(repo)+'=/src',
    'OTHER_SWIFT_FLAGS=$(inherited) -file-prefix-map '+str(repo)+'=/src -file-prefix-map '+str(project)+'=/ui','build')
product=dd/'Build/Products/Release-iphoneos/DmIOS.app'
dest=root/'blank-host.zip'
run('xcrun','--sdk','iphoneos','strip','-S',product/'DmIOS')
inspect((product/'DmIOS').read_bytes(),True)
with zipfile.ZipFile(dest,'w',zipfile.ZIP_DEFLATED,compresslevel=6) as z:
    for path in sorted(product.rglob('*')):
        if path.is_dir() or path.suffix=='.inc':continue
        ensure(not path.is_symlink(),'Unexpected link')
        raw=path.read_bytes()
        ensure(not (os.environ['USER'].encode()in raw or str(w).encode()in raw or b'/Users/' in raw),'Private file path in host')
        z.writestr(path.relative_to(product).as_posix(),raw)
n=template(dest)
print('Clean unsigned iOS host verified:',n,'files, 9 empty sections,',dest.stat().st_size,'compressed bytes.')
