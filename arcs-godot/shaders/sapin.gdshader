// Arbres à facettes : couleur par sommet, une teinte par exemplaire. Les niveaux de détail se fondent l'un dans l'autre, arbre par arbre (r_in, r_out : distances en m).
shader_type spatial;
#include "res://shaders/carte.gdshaderinc"
#include "res://shaders/air.gdshaderinc"
global uniform vec3 g_mood;
uniform sampler2D sun_core : filter_linear, repeat_disable;
varying flat vec4 v_air;
varying flat float v_sunlit;
uniform float r_in = 0.0;
uniform float r_out = 0.0;                // 0 : pas de limite
uniform float shadow_all = 0.0;          // 1 : porte aussi l'ombre du niveau plus fin
global uniform vec3 g_eye;
varying flat vec2 v_show;
varying vec3 v_tint;
varying flat float v_h;                  // tirage de la facette : les arbres apparaissent et s'effacent facette par facette, sans tramage de points
void vertex() { v_h = fract(dot(round(NORMAL * 60.0), vec3(0.6180, 0.3247, 0.7549)) + dot(COLOR.rgb, vec3(71.3, 137.1, 291.7))); float v = abs(INSTANCE_CUSTOM.r); v_tint = vec3(v, v * abs(INSTANCE_CUSTOM.a), v * 0.98);      // signes : espèce, pour les modèles de loin
	// le pied (bourrelet de neige, bas du tronc) suit la pente du terrain
	vec2 off = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 0.0)).xz; VERTEX.y += dot(INSTANCE_CUSTOM.gb, off) / length(MODEL_MATRIX[1].xyz) * (1.0 - smoothstep(0.055, 0.075, VERTEX.y));
	vec3 o = MODEL_MATRIX[3].xyz; float d = distance(o.xz, g_eye.xz);
	v_show = vec2(r_in > 0.0 ? smoothstep(r_in - 2.0, r_in + 2.0, d) : 1.0, r_out > 0.0 ? smoothstep(r_out - 2.0, r_out + 2.0, d) : 0.0);
	if (IN_SHADOW_PASS) v_show = vec2(shadow_all > 0.5 ? 1.0 : step(0.5, v_show.x), step(0.5, v_show.y));
	if (v_h >= v_show.x || v_h < v_show.y) VERTEX = vec3(0.0);
	if (!IN_SHADOW_PASS) {                    // l'air et le soleil ne servent à rien dans les passes d'ombre
	v_air = air_objet(o, CAMERA_POSITION_WORLD); v_sunlit = smoothstep(0.31, 0.85, dot(textureLod(sun_core, core_uv(o.xz), 0.0).rgb, g_mood)); } }
void fragment() {
	//AIGUILLES
	vec3 c = COLOR.rgb; float white = step(0.5, min(c.r, min(c.g, c.b)));
	ALBEDO = c * mix(v_tint, vec3(1.0), white);
	ROUGHNESS = 0.9;
	SPECULAR = 0.0; FOG = v_air;
}
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * v_sunlit * max(dot(NORMAL, LIGHT), 0.0) / PI;
}
