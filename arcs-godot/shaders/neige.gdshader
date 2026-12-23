// Neige remuée par le skieur (bords du sillon, bourrelet autour des tibias) : mêmes teintes et même lumière que la neige du terrain, en facettes nettes.
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/carte.gdshaderinc"
#include "res://shaders/air.gdshaderinc"
global uniform vec3 g_mood;
uniform sampler2D sun_core : filter_linear, repeat_disable;
uniform float flow = 0.0;      // bourrelet : distance parcourue, la neige défile sous le skieur
uniform float wave = 0.0;
varying float v_sunlit; varying vec4 v_air;
void vertex() {
	if (wave > 0.0) VERTEX.y *= 0.55 + 0.9 * air_noise(vec2(VERTEX.x * 5.0, VERTEX.z * 3.5 + flow * 1.6));
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; v_air = air(w, CAMERA_POSITION_WORLD);
	v_sunlit = smoothstep(0.31, 0.85, dot(textureLod(sun_core, core_uv(w.xz), 0.0).rgb, g_mood));
}
void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX))); if (dot(n, VIEW) < 0.0) n = -n; NORMAL = n;
	float s = dot((INV_VIEW_MATRIX * vec4(n, 0.0)).xz, normalize(g_sun.xz));
	ALBEDO = vec3(0.70, 0.765, 0.88) * mix(vec3(0.88, 0.92, 0.975), vec3(1.05), smoothstep(-0.35, 0.80, s));
	ROUGHNESS = 0.9; SPECULAR = 0.0; FOG = v_air;
}
void light() {
	float nl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * v_sunlit * max(0.0, (nl + 0.1) / 1.1) * mix(vec3(1.0), vec3(1.10, 0.97, 0.86), 1.0 - smoothstep(0.0, 0.45, nl)) / PI;
}
