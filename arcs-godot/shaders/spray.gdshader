// Neige projetée : petits éclats allongés dans le sens du vol, en éventail bas, à deux tons (dorés face au soleil, bleutés à l'ombre).
shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;
#include "res://shaders/carte.gdshaderinc"
global uniform vec3 g_mood;
uniform sampler2D sun_core : filter_linear, repeat_disable;
varying flat float v_sunlit;
varying flat float v_fade;
varying flat vec3 v_n;
varying flat vec3 v_c;
void vertex() {
	float h = fract(float(INSTANCE_ID) * 0.6180339), g = fract(h * 57.0);
	VERTEX *= g < 0.85 ? 0.20 + 0.18 * h : 0.42 + 0.20 * h;      // des grains, pas des confettis
	VERTEX *= smoothstep(1.5, 7.0, -(MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z) * 0.7 + 0.3;      // près de l'œil, jamais de grands triangles
	v_sunlit = smoothstep(0.31, 0.85, dot(textureLod(sun_core, core_uv(MODEL_MATRIX[3].xz), 0.0).rgb, g_mood));
	v_fade = -(MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z;
	v_n = normalize(vec3(fract(h * 7.0) - 0.5, 0.45 + g * 0.5, fract(h * 13.0) - 0.5));
	v_c = mix(vec3(0.86, 0.89, 0.97), vec3(0.98, 0.98, 0.97), step(0.4, fract(h * 23.0)));
}
void fragment() {
	if (v_fade < 1.9) discard;
	NORMAL = normalize((VIEW_MATRIX * vec4(v_n, 0.0)).xyz); ALBEDO = v_c; ROUGHNESS = 1.0;
}
void light() { DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * v_sunlit * (0.25 + 0.75 * max(dot(NORMAL, LIGHT), 0.0)) / PI * 1.3; }
