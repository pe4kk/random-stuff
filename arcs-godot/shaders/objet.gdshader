// Objets à facettes : couleur par sommet ; le magenta pur est remplacé par la teinte de l'exemplaire.
shader_type spatial;
#include "res://shaders/air.gdshaderinc"
varying vec3 v_tint;
varying flat vec4 v_air;
uniform float alpha = 1.0;
void vertex() { v_tint = INSTANCE_CUSTOM.rgb; if (!IN_SHADOW_PASS) v_air = air_objet((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD); }
void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = (c.r > 0.9 && c.b > 0.9 && c.g < 0.1) ? v_tint : c;
	ROUGHNESS = 0.65; SPECULAR = 0.35; FOG = v_air;
}
