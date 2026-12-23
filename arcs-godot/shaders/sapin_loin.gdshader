// Sapins de loin (deux derniers niveaux de détail) : les quatre espèces d'un carré en un seul appel de dessin.
// Les sommets des quatre modèles sont dans une petite table (Forest._fuse) ; l'espèce est codée par les signes de INSTANCE_CUSTOM.r et .a.
// Aucun discard : l'ombre portée se passe de shader de pixel.
shader_type spatial;
#include "res://shaders/carte.gdshaderinc"
#include "res://shaders/air.gdshaderinc"
global uniform vec3 g_mood;
uniform sampler2D sun_core : filter_linear, repeat_disable;
uniform sampler2D table : filter_nearest, repeat_disable;      // ligne 2 k : position ; 2 k + 1 : normale (alpha : couleur, 3 x 8 bits)
varying flat vec4 v_air;
varying flat float v_sunlit;
varying vec3 v_tint;
void vertex() {
	int sp = (INSTANCE_CUSTOM.r < 0.0 ? 1 : 0) + (INSTANCE_CUSTOM.a < 0.0 ? 2 : 0);
	vec4 q0 = texelFetch(table, ivec2(VERTEX_ID, sp * 2), 0), q1 = texelFetch(table, ivec2(VERTEX_ID, sp * 2 + 1), 0);
	VERTEX = q0.xyz; NORMAL = q1.xyz;
	int c = int(q0.w + 0.5); COLOR = vec4(float(c & 255), float((c >> 8) & 255), float((c >> 16) & 255), 255.0) / 255.0;
	float v = abs(INSTANCE_CUSTOM.r); v_tint = vec3(v, v * abs(INSTANCE_CUSTOM.a), v * 0.98);
	vec2 off = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 0.0)).xz; VERTEX.y += dot(INSTANCE_CUSTOM.gb, off) / length(MODEL_MATRIX[1].xyz) * (1.0 - smoothstep(0.055, 0.075, VERTEX.y));
	if (!IN_SHADOW_PASS) {
	vec3 o = MODEL_MATRIX[3].xyz;
	v_air = air_objet(o, CAMERA_POSITION_WORLD); v_sunlit = smoothstep(0.31, 0.85, dot(textureLod(sun_core, core_uv(o.xz), 0.0).rgb, g_mood)); } }
void fragment() {
	vec3 c = COLOR.rgb; float white = step(0.5, min(c.r, min(c.g, c.b)));
	ALBEDO = c * mix(v_tint, vec3(1.0), white);
	ROUGHNESS = 0.9;
	SPECULAR = 0.0; FOG = v_air;
}
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * v_sunlit * max(dot(NORMAL, LIGHT), 0.0) / PI;
}
