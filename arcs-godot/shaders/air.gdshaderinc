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
	return mix(mix(g_haze.rgb, g_far.rgb, (smoothstep(2600.0, 3400.0, d) + smoothstep(6000.0, 8000.0, d) + smoothstep(12500.0, 15500.0, d) + smoothstep(23000.0, 29000.0, d)) * 0.25), g_glow, s * g_far.a);
}
float air_puff(vec2 q, float L, float l) { float a = abs(air_noise(q / L) * 2.0 - 1.0), b = abs(air_noise(q / l + 7.0) * 2.0 - 1.0); return sqrt(a) * 0.55 + sqrt(b) * 0.30 + 0.05; }
// le nuage monte-t-il au-dessus de « need » ici ? (air_puff > need, en s'arrêtant dès que la réponse est sûre)
bool air_under(vec2 q, float need, float L, float l) {
	if (need >= 0.90) return false;
	if (need < 0.05) return true;
	float a = sqrt(abs(air_noise(q / L) * 2.0 - 1.0)) * 0.55 + 0.05;
	if (a > need) return true;
	if (a + 0.30 <= need) return false;
	return a + sqrt(abs(air_noise(q / l + 7.0) * 2.0 - 1.0)) * 0.30 > need;
}
vec4 air(vec3 w, vec3 cam) {
	vec3 v = w - cam; float d = length(v); vec3 dir = v / max(d, 0.001);
	float a = 1.0 - exp(-d * g_haze.w);
	vec4 o = vec4(air_color(dir, d), a);
	// mer de nuages : le rayon avance dans un vrai relief de nuages, les dos cachent les creux
	const float R = 120.0;
	if (g_cloud_low.a > 0.01 && dir.y < -0.002 && w.y < g_cloud.w + R && cam.y > g_cloud.w + R) {
		float t0 = (cam.y - g_cloud.w - R) / -dir.y, t1 = min(d, (cam.y - g_cloud.w + R) / -dir.y);
		if (t0 > 900.0 && t1 > t0) {
			float t = t0, dt = (t1 - t0) / 15.0, n = 0.0; const float L = 1500.0, l = 560.0;      // tailles fixes : liées à la distance, elles étiraient les nuages en traînées
			for (int i = 0; i < 16; i++) {
				vec2 q = cam.xz + dir.xz * t;
				if (air_under(q, (cam.y + dir.y * t - g_cloud.w) / (2.0 * R) + 0.5, L, l)) {                 // surface franchie : cinq dichotomies, sinon les tranches du pas se voient en terrasses
					float lo = t - dt, hi = t;
					for (int j = 0; j < 5; j++) { t = 0.5 * (lo + hi); if (air_under(cam.xz + dir.xz * t, (cam.y + dir.y * t - g_cloud.w) / (2.0 * R) + 0.5, L, l)) hi = t; else lo = t; }
					t = 0.5 * (lo + hi); break;
				}
				t += dt;
			}
			if (t < d) {
				vec2 q = cam.xz + dir.xz * t; n = air_puff(q, L, l);
				float n2 = air_puff(q + normalize(g_sun.xz) * L * 0.16, L, l), x = 0.5 + (n - n2) * 2.0 + (n - 0.5) * 0.9;
				// bourgeons : deux tailles de petites boules éclairées de côté, qui se fondent au loin
				vec2 sd = normalize(g_sun.xz); float far = smoothstep(3500.0, 9000.0, t);
				float p1 = air_puff(q, 210.0, 75.0), p2 = air_puff(q + sd * 26.0, 210.0, 75.0); x += ((p1 - p2) * 0.9 + (p1 - 0.5) * 0.45) * (1.0 - far);
				float lit = smoothstep(-0.05, 0.95, x);
				vec3 cc = mix(g_cloud_low.rgb, g_cloud.rgb * 1.7, lit); float ca = (1.0 - exp(-t * g_haze.w)) * 0.45;
				float k = smoothstep(0.0, 90.0, d - t) * g_cloud_low.a * smoothstep(900.0, 2200.0, t);
				o = vec4(mix(o.rgb * o.a, mix(cc, air_color(dir, t), ca), k) / max(mix(o.a, 1.0, k), 0.0001), mix(o.a, 1.0, k));
			}
		}
	}
	return o;
}

// Version des objets (calculée par sommet, des millions de fois) : même brume, et un simple fondu de hauteur dans la mer de nuages.
vec4 air_objet(vec3 w, vec3 cam) {
	vec3 v = w - cam; float d = length(v); vec3 dir = v / max(d, 0.001);
	vec4 o = vec4(air_color(dir, d), 1.0 - exp(-d * g_haze.w));
	float k = (1.0 - smoothstep(g_cloud.w - 60.0, g_cloud.w + 50.0, w.y)) * step(g_cloud.w + 120.0, cam.y) * g_cloud_low.a * smoothstep(900.0, 2200.0, d);
	return vec4(mix(o.rgb, mix(g_cloud_low.rgb, g_cloud.rgb * 1.7, 0.6), k), mix(o.a, 1.0, k));
}
