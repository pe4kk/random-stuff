"""Étape 1 : corps réaliste MakeHuman (MPFB2 dans Blender 4.2, assets CC0), enregistré en .blend.
Usage : python (avec le module bpy) make_human.py corps.blend ; puis make_outfit.py corps.blend models/"""
import bpy, os, sys, importlib
bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")
P = "bl_ext.user_default.mpfb."
HumanService = importlib.import_module(P + "services.humanservice").HumanService
TargetService = importlib.import_module(P + "services.targetservice").TargetService
LocationService = importlib.import_module(P + "services.locationservice").LocationService
D = LocationService.get_user_data()
out = sys.argv[-1]

for o in list(bpy.data.objects): bpy.data.objects.remove(o)
macro = TargetService.get_default_macro_info_dict()
macro.update({"gender": 1.0, "age": 0.5, "muscle": 0.56, "weight": 0.52, "proportions": 0.65, "height": 0.6,
              "race": {"asian": 0.0, "caucasian": 1.0, "african": 0.0}})
human = HumanService.create_human(mask_helpers=True, detailed_helpers=True, extra_vertex_groups=True, feet_on_ground=True, scale=0.1, macro_detail_dict=macro)
rig = HumanService.add_builtin_rig(human, "game_engine", import_weights=True)
HumanService.set_character_skin(os.path.join(D, "skins/young_caucasian_male/young_caucasian_male.mhmat"), human, skin_type="GAMEENGINE")
for f, t in [("eyes/low-poly/low-poly.mhclo", "Eyes"), ("eyebrows/eyebrow001/eyebrow001.mhclo", "Eyebrows"),
             ("eyelashes/eyelashes01/eyelashes01.mhclo", "Eyelashes"), ("hair/short02/short02.mhclo", "Hair")]:
    try:
        HumanService.add_mhclo_asset(os.path.join(D, f), human, asset_type=t, subdiv_levels=0, material_type="GAMEENGINE")
    except Exception as e:
        print("ASSET FAIL", f, e)
# fige les formes (cibles) et supprime la géométrie d'aide masquée
bpy.context.view_layer.objects.active = human
human.select_set(True)
if human.data.shape_keys:
    bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
for m in list(human.modifiers):
    if m.type == 'MASK':
        bpy.ops.object.modifier_apply(modifier=m.name)
bpy.ops.object.select_all(action='SELECT')
bpy.context.view_layer.objects.active = rig
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=out)
