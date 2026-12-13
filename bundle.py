"""Build only local archives. Copy individual files from an explicit allow list."""
from pathlib import Path
from hashlib import sha256
from zipfile import ZipFile, ZIP_DEFLATED
from shutil import copyfile
root=Path(__file__).resolve().parent
dist=root/'Dist'
version='TadpoleCam-0.3.2'
game=dist/version/'Subnautica2'
plugin=game/'Mods/TadpoleLink'
lua=game/'Binaries/Win64/ue4ss/Mods/TadpoleCam'
source=[root/x for x in ['README.md','run.py','stage.py','mk_tc.py','RegistryTags.json','bundle.py','Tests/mock.lua','Tests/Calibration.png']]
runtime=[]
def stage(src,dst):
    dst.parent.mkdir(parents=True,exist_ok=True)
    copyfile(src,dst)
    source.append(src)
    runtime.append(dst)
for path in ('enabled.txt','Scripts/main.lua','Scripts/TadpoleStation.lua','Scripts/TadpoleCamView.lua','Scripts/TadpoleScreen.lua','Scripts/TadpoleData.lua'):
    stage(root/'TadpoleCam'/path,lua/path)
stage(root/'Plugins/TadpoleLink/TadpoleLink.uplugin',plugin/'TadpoleLink.uplugin')
assets=sorted((root/'Plugins/TadpoleLink/Content').glob('*.uasset'))
assert len(assets)==11
source+=assets
source += [root/'CameraFX/README.md']
source += [root/'CameraFX/PNG'/(f.stem+'.png') for f in assets if f.stem.startswith('T_TC_Monitor_')]
for ext in ['utoc','ucas','pak']:
    path=plugin/'Content/Paks/Windows'/('TadpoleLink-Windows.'+ext)
    assert path.stat().st_mtime>=max(x.stat().st_mtime for x in assets)
    runtime.append(path)
assert {p for p in game.rglob('*') if p.is_file()}==set(runtime)
for label,files,base in [(version,runtime,game.parent),(version+'-src',source,root)]:
    archive=dist/(label+'.zip')
    with ZipFile(archive,'w',compression=ZIP_DEFLATED) as z:
        for file in files:z.write(file,file.relative_to(base).as_posix())
    with ZipFile(archive) as z:
        assert not z.testzip() and len(z.namelist())==len(files)
        for file in files:assert z.read(file.relative_to(base).as_posix())==file.read_bytes()
    print(len(files),archive.name,sha256(archive.read_bytes()).hexdigest())
