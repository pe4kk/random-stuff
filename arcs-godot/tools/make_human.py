"""Corps réaliste MakeHuman (MPFB2 dans Blender, assets CC0), enregistré en .blend. Usage : make_human.py corps.blend (lancé par tools/tenue/fabrique.sh)"""
import bpy, importlib, sys
bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")
P="bl_ext.user_default.mpfb."
HS=importlib.import_module(P+"services.humanservice").HumanService; TS=importlib.import_module(P+"services.targetservice").TargetService
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
macro=TS.get_default_macro_info_dict()
macro.update({"gender":1.0,"age":0.5,"muscle":0.56,"weight":0.52,"proportions":0.65,"height":0.6,"race":{"asian":0.0,"caucasian":1.0,"african":0.0}})
h=HS.create_human(mask_helpers=True,detailed_helpers=True,extra_vertex_groups=True,feet_on_ground=True,scale=0.1,macro_detail_dict=macro)
rig=HS.add_builtin_rig(h,"game_engine",import_weights=True)
bpy.context.view_layer.objects.active=h; h.select_set(True)
if h.data.shape_keys: bpy.ops.object.shape_key_remove(all=True,apply_mix=True)
for m in list(h.modifiers):
    if m.type=='MASK': bpy.ops.object.modifier_apply(modifier=m.name)
bpy.ops.object.select_all(action='SELECT'); bpy.context.view_layer.objects.active=rig
bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
bpy.ops.wm.save_as_mainfile(filepath=sys.argv[-1])
print("CORPS",len(h.data.vertices),h.dimensions[:],{b.name:[round(x,3) for x in b.head_local] for b in rig.data.bones if b.name in('pelvis','hand_l','head','foot_l')})
