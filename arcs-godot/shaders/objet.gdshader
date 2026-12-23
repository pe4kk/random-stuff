// Objets à facettes : couleur par sommet ; le magenta pur est remplacé par la teinte de l'exemplaire.
shader_type spatial;
#include "res://shaders/air.gdshaderinc"
varying vec3 v_tint;
varying flat vec4 v_air;
uniform float alpha = 1.0;
global uniform vec3 g_mood;
uniform float ciel = 0.0;      // 1 : loin au-dessus du sol, hors de l'ombre des montagnes
#include "res://shaders/ombre.gdshaderinc"
void vertex() { v_tint = INSTANCE_CUSTOM.rgb; if (!IN_SHADOW_PASS) { vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; v_air = air_objet(w, CAMERA_POSITION_WORLD); v_sunlit = max(ciel, au_soleil(w)); } }
void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = (c.r > 0.9 && c.b > 0.9 && c.g < 0.1) ? v_tint : c;
	if (c.r > 0.9 && c.g > 0.9 && c.b < 0.1) { ALBEDO = vec3(0.75, 0.52, 0.26); EMISSION = vec3(1.0, 0.42, 0.11) * (0.10 + 0.9 * (1.0 - v_sunlit) + 5.0 * g_mood.z); }      // lampe : allumée au crépuscule
	ROUGHNESS = 0.65; SPECULAR = 0.35; FOG = v_air;
}
