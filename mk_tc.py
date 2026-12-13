"""Assemble mod-only registry and Windows container for the 5.7 local toolchain."""
import json, os, sys, subprocess, struct
from hashlib import sha1
from pathlib import Path
from struct import pack as p
base=Path(__file__).resolve().parent
tool=Path(os.environ.get('SN2_RETOC',base.parent/'Project/Automation/retoc/retoc.exe'))
dst=base/'Dist/TadpoleCam-0.3.2/Subnautica2/Mods/TadpoleLink/Content/Paks/Windows/TadpoleLink-Windows.utoc'
dst.parent.mkdir(parents=True,exist_ok=True)
pkg=Path('Subnautica2/Mods/TadpoleLink')
input_dir=base/'Input032'
src=input_dir/pkg
alltags=json.loads((base/'RegistryTags.json').read_text(encoding='utf-8-sig'))
names={}
def n(s):
    return names.setdefault(s,len(names))
body=bytearray()
offsets=[]
values=bytearray()
pairs=[]
def add(stem,module,cls,obj,tagmap):
    start=len(pairs)
    fields=[n(x) for x in ('/TadpoleLink',module,cls,'/TadpoleLink/'+stem,obj)]
    for k,v in sorted(tagmap.items()):
        pairs.append((n(k),len(offsets)<<3))
        offsets.append(len(values))
        values.extend(v.encode('ascii')+b'\0')
    handle=(1<<63)|(len(tagmap)<<32)|start if tagmap else 0
    body.extend(p('<5IQIIII',*fields,handle,0,1,0,0x80002200))
for asset,meta in sorted(alltags.items()):
    cls=meta['NativeClass'].split("'")[1].split('.')
    assert meta['PrimaryAssetName']==asset and meta['PrimaryAssetType']==cls[1]
    add(asset,*cls,asset,meta)
for stem,native in [('BP_TC_Monitor','/Script/Engine.Actor'),('BP_TC_Camera','/Script/UWEInventory.UWEBaseItem')]:
    path=f"/Script/CoreUObject.Class'{native}'"
    tagmap={'NativeParentClass':path,'ParentClass':path,'GeneratedClass':f"/Script/Engine.BlueprintGeneratedClass'/TadpoleLink/{stem}.{stem}_C'"}
    add(stem,'/Script/Engine','BlueprintGeneratedClass',stem+'_C',tagmap)
stem='WBP_TadpoleMonitor'
native="/Script/CoreUObject.Class'/Script/UMG.UserWidget'"
add(stem,'/Script/UMG','WidgetBlueprintGeneratedClass',stem+'_C',{
    'GeneratedClass':f"/Script/UMG.WidgetBlueprintGeneratedClass'/TadpoleLink/{stem}.{stem}_C'",
    'NativeParentClass':native,'ParentClass':native})
textures={'T_TC_Monitor_Lens':(960,540),'T_TC_Monitor_REC':(256,160),'T_TC_Monitor_RecordingLight':(144,144)}
for name,(width,height) in textures.items():
    add(name,'/Script/Engine','Texture2D',name,{'Dimensions':f'{width}x{height}','TextureGroup':'TEXTUREGROUP_UI'})
stems=set(alltags)|{'BP_TC_Monitor','BP_TC_Camera',stem}|set(textures)
stage=base/'Saved/UEUser/Saved/Temp/TCStage032/TadpoleLink'
def convert_summary(raw):
    # This kit writes UE5.7 IMPORT_TYPE_HIERARCHIES. The bundled retoc
    # 0.1.5 reader expects the preceding layout for unversioned packages.
    # Move only a confirmed empty pair into padding before the name map.
    assert raw[:8]==bytes.fromhex('c1832a9ef7ffffff') and raw[8:24]==bytes(16)
    assert struct.unpack_from('<II',raw,44)==(len(raw),0)
    start=56+struct.unpack_from('<I',raw,52)[0]
    flags,names,offset=struct.unpack_from('<III',raw,start)
    assert flags in (0x80082200,0x80002200) and offset==start+192
    pair=start+84
    assert raw[pair:pair+8]==bytes(8)
    assert struct.unpack_from('<III',raw,pair+8)==(1,struct.unpack_from('<I',raw,start+28)[0],names)
    return raw[:pair]+raw[pair+8:offset]+bytes(8)+raw[offset:]
assert {f.stem for f in stage.glob('*.uasset')}==stems
assert {f.stem for f in (base/'Plugins/TadpoleLink/Content').rglob('*.uasset')}==stems
(src/'Content').mkdir(exist_ok=True,parents=True)
for name in stems:
    asset=stage/(name+'.uasset')
    assert asset.stat().st_mtime >= (base/'Plugins/TadpoleLink/Content'/asset.name).stat().st_mtime
    (src/'Content'/asset.name).write_bytes(convert_summary(asset.read_bytes()))
    exp=asset.with_suffix('.uexp')
    payload=exp.read_bytes()
    if name in textures:
        w,h=textures[name]
        assert len(payload)>=w*h*4 and b'PF_B8G8R8A8' in payload[:256]
        assert p('<II',w,h) in payload[:128]
    if name=='WBP_TadpoleMonitor':
        assert all(('/TadpoleLink/'+k).encode() in asset.read_bytes() for k in textures)
    (src/'Content'/exp.name).write_bytes(payload)
assert {f.stem for f in (src/'Content').glob('*.uasset')}==stems
assert {f.stem for f in (src/'Content').glob('*.uexp')}==stems
# Version 22 with editor metadata filtered. Hash version zero requests local rehash.
header=bytes.fromhex('e79e7f713a49b0e93291b3880781381b1600000001000000')
blob=b''.join(k.encode('ascii') for k in names)
batch=p('<IIQ',len(names),len(blob),0)+bytes(8*len(names))+b''.join(p('>H',len(k)) for k in names)+blob
store=p('<13I',0x12345679,0,0,0,0,0,len(offsets),0,len(values),0,len(pairs),0,0)
store+=b''.join(p('<I',o) for o in offsets)+values+b''.join(p('<II',k,v) for k,v in pairs)+p('<I',0x87654321)
registry=src/'AssetRegistry.bin'
registry.write_bytes(header+batch+store+p('<I',len(stems))+body+p('<QII',4,0,0))
def run(*args):
    r=subprocess.run([tool,*args],capture_output=True)
    if r.returncode:
        print(r.stderr.decode(errors='replace')[:700]); sys.exit(1)
    return r.stdout.decode(errors='replace')
# retoc 0.1.5's reader only recognises registry versions through 21 and
# requires a specific hash-version field even though it never uses the hashes.
# Read a disposable compatibility copy; package the original v22 bytes only.
probe=base/'probe-registry.bin'
data=registry.read_bytes()
probe.write_bytes(data[:16]+p('<I',21)+data[20:32]+p('<Q',0xc1640000)+data[40:])
report=run('asset-registry',probe)
print('registry',len(report),report[:370])
(base/'tc_output.txt').write_text(report,encoding='utf8')
assert f'Assets: {len(stems)}' in report and all('package_name: "/TadpoleLink/'+k+'"' in report for k in stems)
assert report.count('Pair {')==len(pairs)
if '--pack' in sys.argv:
    assert len(list((src/'Content').iterdir()))==2*len(stems)
    assert sum(f.is_file() for f in input_dir.rglob('*'))==2*len(stems)+1
    print(run('to-zen','--version','UE5_7','--no-parallel',input_dir,dst)[:500])
    print(run('verify',dst))
    listing=run('list','--path','--package',dst)
    assert listing.count('ExportBundleData')==len(stems)
    for k in stems:
        assert f'../../../Subnautica2/Mods/TadpoleLink/Content/{k}.uasset' in listing
    data=dst.with_suffix('.ucas').read_bytes()
    assert all(('/TadpoleLink/'+k).encode() in data for k in stems)
    assert b'SM_Desk_A_Screen_01' in data
    for name in (b'TCDisplayRig',b'TCDisplay_GEN_VARIABLE',b'TCFeed',b'TCStandby',b'SM_PosterFrame_01_Horizontal_A',b'WBP_TadpoleMonitor_C',b'TCLens',b'TCRec',b'TCRecordingLight'):
        assert name in data,name
    assert b'/Script/TCLayout' not in data
    # The converter writes an empty companion pak. A single uncompressed
    # v8 entry is sufficient for the registry; the assets stay in IoStore.
    def fstr(s):
        return p('<I',len(s)+1)+s.encode('ascii')+bytes(1)
    meta=p('<QQQI20sBI',0,len(data0:=registry.read_bytes()),len(data0),0,sha1(data0).digest(),0,0)
    first=meta+data0
    index=fstr('../../../Subnautica2/Mods/TadpoleLink/')+p('<I',1)+fstr('AssetRegistry.bin')+meta
    footer=bytes(17)+p('<IIQQ20s',0x5a6f12e1,8,len(first),len(index),sha1(index).digest())+bytes(160)
    assert len(footer)==221 and len(meta)==53
    dst.with_suffix('.pak').write_bytes(first+index+footer)
    raw=dst.with_suffix('.pak').read_bytes()
    assert raw[53:53+len(data0)]==data0 and b'AssetRegistry.bin' in raw
    print('Verified',len(stems),'Zen assets, desk screen and plugin registry, bytes',len(data),len(raw))
