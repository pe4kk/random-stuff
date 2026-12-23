// Rails et box : couleur par sommet, transparence = part de métal poli.
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/air.gdshaderinc"
global uniform vec3 g_mood;
#include "res://shaders/ombre.gdshaderinc"
varying vec4 v_air; varying vec3 v_w;
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; if (!IN_SHADOW_PASS) { v_air = air_objet(v_w, CAMERA_POSITION_WORLD); v_sunlit = au_soleil(v_w); } }
void fragment() {
	float m = COLOR.a; vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), v = normalize(v_w - CAMERA_POSITION_WORLD), r = reflect(v, n);
	vec3 sky = mix(vec3(0.80, 0.80, 0.84), mix(vec3(0.62, 0.72, 0.88), vec3(0.16, 0.30, 0.56), clamp(r.y * 1.4, 0.0, 1.0)), smoothstep(-0.03, 0.03, r.y));      // la neige dessous, le ciel dessus
	ALBEDO = COLOR.rgb * (1.0 - 0.6 * m); EMISSION = sky * COLOR.rgb * m * 0.55 * (0.45 + 0.55 * v_sunlit) * (1.0 - 0.6 * g_mood.z);
	ROUGHNESS = mix(0.55, 0.22, m); SPECULAR = mix(0.35, 0.8, m); FOG = v_air;
}
