// Nuage de poudreuse : bouffées légères rongées par un bruit, dorées face au soleil, bleutées dessous. Peu nombreuses, jamais opaques.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, unshaded;
#include "res://shaders/carte.gdshaderinc"
global uniform vec3 g_mood;
uniform sampler2D sun_core : filter_linear, repeat_disable;
uniform float thick = 1.0;                 // plus léger quand on file droit : il ne cache pas le skieur
uniform float clear_sky = 1.0;             // 0 : à l'ombre des arbres
uniform vec3 rider = vec3(0.0, -1e4, 0.0);      // buste du skieur : la poudre ne l'avale jamais
global uniform vec3 g_sun;
uniform vec3 lit_low = vec3(1.5, 1.45, 1.5);   // dessous et dessus au soleil : posés par Mood, toujours plus lumineux que la neige
uniform vec3 lit_top = vec3(2.6, 2.4, 2.2);
varying flat float v_back;                 // contre-jour : la poudre s'allume
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
varying flat float v_lit;
varying flat float v_seed;
varying float v_a;
varying float v_z;
varying vec2 v_sun;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void vertex() {
	// face à l'œil quel que soit le cap : l'orientation du lanceur faisait voir les bouffées par la tranche (lames verticales)
	float sz = length(MODEL_MATRIX[0].xyz); MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sz, INV_VIEW_MATRIX[1] * sz, INV_VIEW_MATRIX[2] * sz, MODEL_MATRIX[3]);
	v_seed = fract(float(INSTANCE_ID) * 0.6180339) * 50.0; v_a = COLOR.a;
	v_lit = smoothstep(0.31, 0.85, dot(textureLod(sun_core, core_uv(MODEL_MATRIX[3].xz), 0.0).rgb, g_mood)) * clear_sky;
	v_z = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z; v_sun = normalize((VIEW_MATRIX * vec4(g_sun, 0.0)).xy + 1e-4);
	if (v_z < 1.2 || v_a * thick < 0.001) MODELVIEW_MATRIX = mat4(0.0);      // invisible (trop près de l'œil, ou dissipée) : aucun pixel à calculer
	v_back = pow(max(dot(normalize((MODEL_MATRIX[3].xyz - CAMERA_POSITION_WORLD)), g_sun), 0.0), 6.0);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0; float r = length(p);
	vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_tex, SCREEN_UV, 0.0).r, 1.0); float gap = -q.z / q.w - v_z;
	float most = thick * v_a * smoothstep(0.0, 0.5, gap) * smoothstep(1.2, 3.0, v_z);
	if (r >= 1.0 || most < 0.001) discard;      // rien à voir ici : on ne calcule pas les bruits
	float n = vn(p * 2.3 + v_seed) * 0.6 + vn(p * 5.1 - v_seed) * 0.28 + vn(p * 11.0 + v_seed) * 0.12;
	float a = smoothstep(0.12, 0.50, (1.0 - r) * 0.95 + n * 0.75 - 0.42) * (1.0 - smoothstep(0.75, 1.0, r));
	float up = clamp(0.55 + 0.5 * dot(vec2(p.x, -p.y), v_sun) + (n - 0.5) * 0.7, 0.0, 1.0);
	ALBEDO = mix(mix(vec3(0.44, 0.46, 0.86), lit_low, v_lit), mix(vec3(0.68, 0.70, 1.22), lit_top * (1.0 + 0.6 * v_back), v_lit), up);
	// bouffées passées entre l'œil et le skieur : trouées autour de lui, intactes derrière et sur les côtés
	vec3 rv = (VIEW_MATRIX * vec4(rider, 1.0)).xyz; float off = length(cross(normalize(VERTEX), rv));
	float veil = (1.0 - smoothstep(0.9, 2.3, off + (n - 0.5) * 0.9)) * (1.0 - smoothstep(0.4, 1.3, v_z + rv.z));
	ALPHA = (1.0 - 0.97 * veil) * a * most;
}
