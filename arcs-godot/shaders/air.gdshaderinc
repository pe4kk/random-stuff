// L'air, partagé par tout le décor : brume en couches de couleur selon la distance, halo du côté du soleil, mer de nuages dans la vallée.
global uniform vec3 g_sun;          // direction du soleil
global uniform vec4 g_haze;         // couleur des plans moyens, densité
global uniform vec4 g_far;          // couleur des lointains, force du halo
global uniform vec3 g_glow;         // couleur du halo
global uniform vec4 g_cloud;        // dessus des nuages au soleil, altitude
global uniform vec4 g_cloud_low;    // creux des nuages, opacité
float air_hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float air_noise(vec2 p) { vec2 i = floor(p), f = fract(p), u = f * f * (3.0 - 2.0 * f); return mix(mix(air_hash(i), air_hash(i + vec2(1, 0)), u.x), mix(air_hash(i + vec2(0, 1)), air_hash(i + vec2(1, 1)), u.x), u.y); }
vec3 air_color(vec3 dir, float d) {
	float s = max(dot(dir, g_sun), 0.0); s = s * s * s;
	return mix(mix(g_haze.rgb, g_far.rgb, smoothstep(2500.0, 26000.0, d)), g_glow, s * g_far.a);
}
vec4 air(vec3 w, vec3 cam) {
	vec3 v = w - cam; float d = length(v); vec3 dir = v / max(d, 0.001);
	float a = 1.0 - exp(-d * g_haze.w);
	vec4 o = vec4(air_color(dir, d), a);
	// mer de nuages : évaluée sur son plan, elle garde sa vraie perspective
	if (w.y < g_cloud.w + 120.0 && cam.y > g_cloud.w + 60.0) {
		vec2 q = cam.xz + dir.xz * min(d, (cam.y - g_cloud.w) / max(-dir.y, 0.0001));
		float n0 = air_noise(q / 900.0), n = n0 * 0.6 + air_noise(q / 310.0 + 7.0) * 0.4;
		float n2 = air_noise((q + g_sun.xz * 160.0) / 900.0) * 0.6 + air_noise((q + g_sun.xz * 160.0) / 310.0 + 7.0) * 0.4;
		float top = g_cloud.w + (n - 0.5) * 230.0;
		float k = smoothstep(top + 22.0, top - 34.0, w.y) * g_cloud_low.a * smoothstep(900.0, 2600.0, d);
		vec3 cc = mix(g_cloud_low.rgb, g_cloud.rgb * 1.12, smoothstep(0.05, 0.75, 0.55 + (n - n2) * 1.1 + (n - 0.5) * 0.35));
		o = vec4(mix(o.rgb * o.a, mix(cc, o.rgb, a * 0.55), k) / max(mix(o.a, 1.0, k), 0.0001), mix(o.a, 1.0, k));
	}
	return o;
}
