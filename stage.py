import unreal as u,traceback
from pathlib import Path
f=open(Path(__file__).with_suffix('.txt'),'w')
def out(*x):print(*x,file=f,flush=True)
try:
 bp=u.load_asset('/TadpoleLink/BP_TC_Monitor')
 wb=u.load_asset('/TadpoleLink/WBP_TadpoleMonitor')
 sys=u.get_engine_subsystem(u.SubobjectDataSubsystem)
 lib=u.SubobjectDataBlueprintFunctionLibrary
 out([x for x in dir(lib) if 'parent' in x])
 for h in sys.k2_gather_subobject_data_for_blueprint(bp):
  d=lib.get_data(h)
  o=lib.get_object_for_blueprint(d,bp)
  if not isinstance(o,u.SceneComponent):continue
  n=str(lib.get_variable_name(d))
  try:p=str(lib.get_variable_name(lib.get_data(lib.get_parent_handle(d))))
  except:p='?'
  out(n,p,*[str(o.get_editor_property(x)).split('{')[-1] for x in ('relative_location','relative_rotation','relative_scale3d')])
  if n=='TCDisplay':
   out('widget',*[o.get_editor_property(x) for x in ('draw_size','widget_class','manually_redraw','redraw_time','space','visible','tick_mode')],o.get_collision_profile_name())
   assert not o.get_editor_property('visible') and o.get_editor_property('tick_mode')==u.TickMode.DISABLED
   assert o.get_editor_property('widget_class')==wb.generated_class()
 assert wb.generated_class() and bp.generated_class()
 content=Path(__file__).parent/'Plugins/TadpoleLink/Content'
 names=sorted(asset.stem for asset in content.glob('*.uasset'))
 assert len(names)==11
 for name in names:
  b=u.load_asset('/TadpoleLink/'+name)
  assert b
  if name.startswith('T_TC_Monitor_'):
   assert isinstance(b,u.Texture2D)
   out('FX',name,b.get_editor_property('compression_settings'),b.get_editor_property('srgb'))
  out('cooking',b)
  u.CookFunctionLibrary.cook_asset(b,'Windows','TCStage032','-unversioned')
 out('finished')
except:out(traceback.format_exc());raise
