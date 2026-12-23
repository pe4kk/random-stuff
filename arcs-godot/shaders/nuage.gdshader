// Nuage de poudreuse : bouffées légères rongées par un bruit, dorées face au soleil, bleutées dessous. Peu nombreuses, jamais opaques.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, unshaded;
global uniform vec3 g_mood;
uniform sampler2D sun_core : filter_linear, repeat_disable;
uniform float thick = 1.0;                 // plus léger quand on file droit : il ne cache pas le skieur
uniform float clear_sky = 1.0;             // 0 : à l'ombre des arbres
uniform vec3 sun_dir = vec3(0.5, 0.5, 0.5);
uniform vec3 sun_col : source_color = vec3(1.0);
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
varying flat float v_lit;
varying flat float v_seed;
varying float v_a;
varying float v_z;
varying vec2 v_sun;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void vertex() {
	v_seed = fract(float(INSTANCE_ID) * 0.6180339) * 50.0; v_a = COLOR.a;
	v_lit = smoothstep(0.15, 0.85, dot(textureLod(sun_core, (MODEL_MATRIX[3].xz + 2048.0) / 4096.0, 0.0).rgb, g_mood)) * clear_sky;
	v_z = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z; v_sun = normalize((VIEW_MATRIX * vec4(sun_dir, 0.0)).xy + 1e-4);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0; float r = length(p);
	float n = vn(p * 2.3 + v_seed) * 0.6 + vn(p * 5.1 - v_seed) * 0.28 + vn(p * 11.0 + v_seed) * 0.12;
	float a = smoothstep(0.12, 0.50, (1.0 - r) * 0.95 + n * 0.75 - 0.42) * (1.0 - smoothstep(0.75, 1.0, r));
	vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_tex, SCREEN_UV, 0.0).r, 1.0); float gap = -q.z / q.w - v_z;
	float up = clamp(0.55 + 0.5 * dot(vec2(p.x, -p.y), v_sun) + (n - 0.5) * 0.7, 0.0, 1.0);
	ALBEDO = mix(mix(vec3(0.42, 0.52, 0.82), vec3(1.02, 0.93, 0.98), v_lit), mix(vec3(0.62, 0.72, 1.0), vec3(1.95, 1.66, 1.42) * mix(vec3(1.0), sun_col, 0.25), v_lit), up);
	ALPHA = thick * a * v_a * smoothstep(0.0, 0.5, gap) * smoothstep(1.2, 3.0, v_z);
}
