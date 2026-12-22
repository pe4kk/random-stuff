// Végétation et rochers à facettes : couleur par sommet, une teinte par exemplaire ; la neige se pose sur les faces tournées vers le ciel.
shader_type spatial;
#include "res://shaders/air.gdshaderinc"
global uniform vec3 g_mood;
uniform sampler2D sun_core : filter_linear, repeat_disable;
varying flat vec4 v_air;
varying flat float v_sunlit;
uniform float cliff = 0.0;               // 1 pour les parois (maillage unique, teinte tirée de l'orientation de la face)
varying flat float v_id;
uniform float snow_on_top = 0.0;        // 1 pour les rochers
varying vec3 v_tint;
void vertex() { v_tint = INSTANCE_CUSTOM.rgb;
	if (!IN_SHADOW_PASS) {                    // l'air et le soleil ne servent à rien dans les passes d'ombre
	if (cliff > 0.5) { v_tint = vec3(1.0); v_id = fract(dot(NORMAL, vec3(37.1, 91.7, 53.3))); }
	vec3 o = cliff > 0.5 ? (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz : MODEL_MATRIX[3].xyz;       // une seule évaluation par exemplaire suffit
	v_air = air_objet(o, CAMERA_POSITION_WORLD); v_sunlit = smoothstep(0.15, 0.85, dot(textureLod(sun_core, (o.xz + 2048.0) / 4096.0, 0.0).rgb, g_mood)); } }
void fragment() {
	vec3 c = COLOR.rgb;
	if (cliff > 0.5) c = mix(vec3(0.105, 0.102, 0.122), vec3(0.205, 0.192, 0.20), v_id);
	float white = step(0.5, min(c.r, min(c.g, c.b)));
	c *= mix(v_tint, vec3(1.0), white);
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float s = snow_on_top * smoothstep(0.60, 0.66, up);
	ALBEDO = mix(c, vec3(0.83, 0.86, 0.91), s);
	ROUGHNESS = 0.9;
	SPECULAR = 0.0; FOG = v_air;
}
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * v_sunlit * max(dot(NORMAL, LIGHT), 0.0) / PI;
}
