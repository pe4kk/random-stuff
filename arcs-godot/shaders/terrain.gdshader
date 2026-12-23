// Terrain des Arcs, style à facettes : le relief est réellement taillé (tools/make_lowpoly_terrain.py), les couleurs sont des aplats.
// Maillage en anneaux concentriques (clipmap) déplacés dans le vertex shader. Aucune photo : tout est calculé.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#include "res://shaders/carte.gdshaderinc"
#include "res://shaders/air.gdshaderinc"
global uniform vec3 g_mood;
uniform sampler2D sun_core : filter_linear, repeat_disable;    // ombres des montagnes, une ambiance par canal
uniform sampler2D sun_mid : filter_linear, repeat_disable;
uniform sampler2D sun_far : filter_linear, repeat_disable;

uniform sampler2D core_h : filter_linear, repeat_disable;   // 4096², 2 m
uniform sampler2D mid_h : filter_linear, repeat_disable;    // 1024², ±8192 m
uniform sampler2D far_h : filter_linear, repeat_disable;    // 2048², ±40960 m
uniform float mid_half = 8192.0;
uniform float far_half = 40960.0;
uniform sampler2D glow_map : filter_linear, repeat_disable;
uniform sampler2D core_mask : filter_linear_mipmap, repeat_disable;   // R piste, G forêt, B Mont-Blanc, A bâtiments
uniform sampler2D mogul : filter_linear, repeat_disable;              // bosses à 1 m, par pages de 128 m : R hauteur / 1,2 m, A zone
uniform sampler2D mogul_at : filter_nearest, repeat_disable;          // numéro de page (0 : pas de bosses)
uniform sampler2D mid_forest : filter_linear_mipmap, repeat_disable;
uniform sampler2D groom : filter_linear, repeat_disable;              // R distance signée à l'axe de piste, G validité
uniform sampler2D core_tint : filter_nearest, repeat_disable;         // une teinte par facette
uniform sampler2D mid_tint : filter_nearest, repeat_disable;
uniform vec3 snow_sun : source_color = vec3(0.945, 0.95, 0.965);
uniform vec3 snow_cool : source_color = vec3(0.86, 0.905, 0.965);
uniform vec3 rock_dark : source_color = vec3(0.36, 0.355, 0.385);
uniform vec3 rock_light : source_color = vec3(0.475, 0.455, 0.465);

instance uniform vec4 level_info;    // x = taille de maille, y = demi-étendue
instance uniform vec4 inner_info;    // centre et demi-étendue de l'anneau plus fin
varying vec3 v_world;
varying float v_mog;     // champ de bosses à proximité
varying float v_sunlit;
varying float v_sheen;   // voile brillant face au soleil
varying float v_spark;   // éclat ponctuel (SPECULAR_AMOUNT est la force de la lampe, pas celle du matériau)
varying float v_soft;     // 1 = neige : lumière douce qui traverse un peu

float hash12(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), u.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), u.x), u.y);
}
float core_reach(vec2 p) { p = abs(p - CORE_AT); return max(p.x, p.y); }
float Hc(vec2 p) { return textureLod(core_h, core_uv(p), 0.0).r; }
float H(vec2 p) {
	float m = core_reach(p);
	// le raccord avec le relief lointain se fait hors de la zone skiable (Skier.EDGE) : partout où l'on skie, le sol vu est le sol joué
	if (m < core_half - 38.0) return Hc(p);
	float wc = 1.0 - smoothstep(core_half - 38.0, core_half - 6.0, m);
	float ma = max(abs(p.x), abs(p.y));
	float wm = 1.0 - smoothstep(mid_half - 900.0, mid_half - 100.0, ma);
	float h = wm < 1.0 ? textureLod(far_h, (p + far_half) / (2.0 * far_half), 0.0).r : 0.0;
	if (wm > 0.0) h = mix(h, textureLod(mid_h, (p + mid_half) / (2.0 * mid_half), 0.0).r, wm);
	if (wc > 0.0) h = mix(h, Hc(p), wc);
	return h - smoothstep(far_half - 6000.0, far_half, ma) * 400.0;      // bord du monde
}

// valeurs aux mètres entiers : mêmes hauteurs que HeightField, sommet pour sommet
vec2 Mogul(vec2 p) {
	vec2 q = p - CORE_AT + core_half; ivec2 k = ivec2(floor(q / 128.0)), sz = textureSize(mogul_at, 0);
	if (k.x < 0 || k.y < 0 || k.x >= sz.x || k.y >= sz.y) return vec2(0.0);
	int i = int(texelFetch(mogul_at, k, 0).r * 255.0 + 0.5) - 1;
	if (i < 0) return vec2(0.0);
	return textureLod(mogul, (vec2(float(i % 16), float(i / 16)) * 130.0 + q - vec2(k) * 128.0 + 0.5) / vec2(textureSize(mogul, 0)), 0.0).ra;
}
float Bump(vec2 p) { return Mogul(p).x * 1.2; }
void vertex() {
	float s = level_info.x, e = level_info.y;
	vec2 c = MODEL_MATRIX[3].xz;
	vec3 w = vec3(VERTEX.x * s + c.x, 0.0, VERTEX.z * s + c.y);
	// transition douce vers la maille deux fois plus grosse au bord de l'anneau (pas de fissures)
	vec2 d = abs(w.xz - c) / e;
	float morph = smoothstep(0.78, 0.97, max(d.x, d.y));
	w.xz -= (w.xz - floor(w.xz / (2.0 * s) + 0.5) * (2.0 * s)) * morph;
	float h = H(w.xz);
	v_mog = 0.0;
	float cd = length(CAMERA_POSITION_WORLD.xz - w.xz);
	if (core_reach(w.xz) < core_half - 10.0 && cd < 420.0) {
		if (!IN_SHADOW_PASS) {      // sert à la couleur seulement
		float o = 3.0 + s;
		v_mog = max(Mogul(w.xz).y, max(max(Mogul(w.xz + vec2(o, 0.0)).y, Mogul(w.xz - vec2(o, 0.0)).y), max(Mogul(w.xz + vec2(0.0, o)).y, Mogul(w.xz - vec2(0.0, o)).y)));
		}
		if (cd < 180.0) h += Bump(w.xz) * (1.0 - smoothstep(110.0, 180.0, cd));
	}
	VERTEX = vec3(w.x - c.x, h, w.z - c.y);
	v_world = vec3(w.x, h, w.z);
}

void fragment() {
	vec3 p = v_world;
	float hole = inner_info.z - 0.6 * level_info.x;      // l'anneau grossier déborde sous le fin (géométrie identique là) : plus de pointillés de ciel aux raccords
	if (inner_info.z > 0.0 && abs(p.x - inner_info.x) < hole && abs(p.z - inner_info.y) < hole) discard;
	float dist = length(CAMERA_POSITION_WORLD - p);
	float m8 = max(abs(p.x), abs(p.z));
	float mc = core_reach(p.xz);
	bool in_core = mc < core_half - 4.0;
	bool in_mid = m8 < mid_half - 100.0;
	vec4 m = in_core ? texture(core_mask, core_uv(p.xz)) : vec4(0.0);
	float piste = smoothstep(0.40, 0.60, m.r);
	// normale au pixel : arêtes franches entre facettes
	float st = in_core ? mix(1.0, 2.5, smoothstep(0.02, 0.3, m.r)) : (in_mid ? 9.0 : 24.0);
	st = max(st, dist * 0.0012);
	vec3 n = normalize(vec3(H(p.xz - vec2(st, 0)) - H(p.xz + vec2(st, 0)), 2.0 * st, H(p.xz - vec2(0, st)) - H(p.xz + vec2(0, st))));
	// bosses : relief fin ajouté à la normale, creux bleutés et crêtes claires
	float mog = 0.0, bh = 0.0, bshade = 0.0;
	if (v_mog > 0.01 && in_core) {
		vec2 mb = Mogul(p.xz); mog = mb.y; bh = mb.x * 1.2;
		float bs = max(0.5, dist * 0.0025);
		vec2 bg = vec2(Bump(p.xz - vec2(bs, 0.0)) - Bump(p.xz + vec2(bs, 0.0)), Bump(p.xz - vec2(0.0, bs)) - Bump(p.xz + vec2(0.0, bs))) / (2.0 * bs) * (1.0 - smoothstep(300.0, 420.0, dist));
		n = normalize(n / n.y + vec3(bg.x, 0.0, bg.y) * 1.5);
		// aplats à bords francs : flanc opposé au soleil, et fond du creux
		float w = 0.035 + dist * 0.0012;
		bshade = 0.62 * smoothstep(0.10 - w, 0.10 + w, -dot(bg, normalize(g_sun.xz))) + 0.38 * (1.0 - smoothstep(0.14 - w, 0.14 + w, bh));
	}
	float id = in_core ? texture(core_tint, core_uv(p.xz)).r : (in_mid ? texture(mid_tint, (p.xz + mid_half) / (2.0 * mid_half)).r : hash12(floor(p.xz / 330.0)));
	float low = vnoise(p.xz / 240.0);
	vec3 n0 = n; float pan = 0.0;
	// neige non damée taillée en facettes : normale d'un triangle d'environ 8 m (grille tordue pour casser la régularité)
	float fac = in_core ? (1.0 - smoothstep(0.04, 0.25, m.r)) * (1.0 - step(0.01, mog)) * (1.0 - smoothstep(600.0, 1000.0, dist)) : 0.0;
	if (fac > 0.01) {
		vec2 wq = (vec2(vnoise(p.xz / 38.0), vnoise(p.xz / 38.0 + 9.7)) - 0.5) * 14.0; const float FS = 8.0;
		vec2 u = (p.xz + wq) / FS, i = floor(u + (u.x + u.y) * 0.3660254), v0 = i - (i.x + i.y) * 0.2113249, a = u - v0;
		vec2 o = a.x > a.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
		vec2 q0 = v0 * FS - wq, e1 = (o - 0.2113249) * FS, e2 = vec2(0.5773503) * FS;
		float h0 = Hc(q0); vec3 t1 = vec3(e1.x, Hc(q0 + e1) - h0, e1.y), t2 = vec3(e2.x, Hc(q0 + e2) - h0, e2.y);
		vec3 nf = normalize(cross(t2, t1)); nf *= sign(nf.y);
		vec2 tj = vec2(hash12(v0 * 1.37 + o * 5.3), hash12(v0 * 2.11 + o * 9.1 + 31.0)) - 0.5;      // chaque pan de neige penche un peu à sa façon
		nf = normalize(nf + vec3(tj.x, 0.0, tj.y) * 0.20); pan = tj.x * fac;
		n = normalize(mix(n, nf, 0.85 * fac));
		// de près : éclats plus petits dans la poudreuse vierge (aucune lecture de texture)
		float fine = fac * (1.0 - smoothstep(45.0, 120.0, dist));
		if (fine > 0.01) {
			vec2 ws = (vec2(vnoise(p.xz / 6.0), vnoise(p.xz / 6.0 + 5.3)) - 0.5) * 4.0; vec2 uf = (p.xz * vec2(1.0, 0.7) + ws) / 2.6, jf = floor(uf + (uf.x + uf.y) * 0.3660254), vf = jf - (jf.x + jf.y) * 0.2113249, af = uf - vf;
			vec2 k2 = jf * 1.7 + (af.x > af.y ? 11.0 : 47.0), tf = vec2(hash12(k2), hash12(k2 + 23.0)) - 0.5;
			n = normalize(n + vec3(tf.x, 0.0, tf.y) * 0.17 * fine); pan += tf.x * 0.8 * fine;
		}
	}
	// montagnes lointaines : mêmes facettes franches, en plus grand (la roche suit les pans)
	if (!in_core && dist < 26000.0) {
		float FM = in_mid ? 110.0 : 300.0; vec2 wm = (vec2(vnoise(p.xz / (FM * 4.0)), vnoise(p.xz / (FM * 4.0) + 9.7)) - 0.5) * FM * 1.9;
		vec2 u = (p.xz + wm) / FM, i = floor(u + (u.x + u.y) * 0.3660254), v0 = i - (i.x + i.y) * 0.2113249, a = u - v0;
		vec2 o = a.x > a.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0), q0 = v0 * FM - wm, e1 = (o - 0.2113249) * FM, e2 = vec2(0.5773503) * FM;
		float h0 = H(q0); vec3 t1 = vec3(e1.x, H(q0 + e1) - h0, e1.y), t2 = vec3(e2.x, H(q0 + e2) - h0, e2.y);
		vec3 nf = normalize(cross(t2, t1)); nf *= sign(nf.y); n = normalize(mix(n, nf, 0.78)); n0 = nf; id = hash12(v0 + o * 3.7);
	}
	float slope = 1.0 - n0.y; if (mog > 0.0) slope = min(slope, 0.2);      // une bosse n'est pas un rocher

	// --- neige : une nuance par facette
	vec3 alb = mix(snow_cool, snow_sun, 0.35 + 0.4 * low + 0.25 * id);
	alb *= mix(vec3(0.89, 0.93, 0.985) * (0.93 + 0.09 * id), vec3(1.0), piste);        // hors piste plus froid : la piste se lit d'un coup d'œil
	// la pente se lit : versants tournés vers le soleil plus clairs, et grands pans de neige plus ou moins tassée
	alb *= mix(vec3(0.86, 0.90, 0.965), vec3(1.05), smoothstep(-0.35, 0.80, dot(n.xz, normalize(g_sun.xz)) + pan * 0.45));      // au soleil la neige plafonnait : la plage va maintenant jusqu'aux pentes raides
	alb *= 0.955 + 0.06 * smoothstep(0.47, 0.53, vnoise(p.xz / vec2(55.0, 140.0)));
	float rough = 0.72, drift = 0.0;
	vec3 nw = n;
	// --- piste damée : bandes de dameuse et velours, bord net
	alb *= mix(vec3(1.0), mix(vec3(1.03), vec3(0.74, 0.82, 0.95), bshade), mog * (1.0 - smoothstep(300.0, 420.0, dist)));
	float dame = piste * (1.0 - smoothstep(0.1, 0.4, mog));          // pas de trace de dameuse dans les bosses
	if (dame > 0.01) {
		vec2 g = texture(groom, core_uv(p.xz)).rg;
		vec2 fall = normalize(n.xz + vec2(1e-4));
		float across = mix(dot(p.xz, vec2(-fall.y, fall.x)), g.r, step(0.5, g.g));
		float fw = fwidth(across);
		// velours seulement où la distance à l'axe est régulière : ailleurs (croisements, virages) il faisait des chevrons
		float cord = 0.0;
		if (dist < 34.0 && fw < 0.05) {      // au-delà, il est éteint : pas de lecture pour rien
			float te = 4.0 / (2.0 * core_half); vec2 gu = core_uv(p.xz);
			vec2 gd = vec2(textureLod(groom, gu + vec2(te, 0.0), 0.0).r - textureLod(groom, gu - vec2(te, 0.0), 0.0).r, textureLod(groom, gu + vec2(0.0, te), 0.0).r - textureLod(groom, gu - vec2(0.0, te), 0.0).r) / 8.0;
			float net = mix(1.0, smoothstep(0.15, 0.45, length(gd)), step(0.5, g.g));
			cord = net * cos(across * 42.0) * (1.0 - smoothstep(0.015, 0.05, fw)) * (1.0 - smoothstep(12.0, 34.0, dist));
		}
		float lane = abs(fract(across / 5.2) - 0.5) * 5.2;                          // joint entre deux passages
		float seam = (1.0 - smoothstep(0.05, 0.05 + max(0.10, fw), lane)) * (1.0 - smoothstep(0.4, 1.6, fw));
		float band = step(0.5, fract(across / 10.4)) * (1.0 - smoothstep(2.0, 7.0, fw));
		// passages de skis : fines rainures qui serpentent, et neige un peu ramenée par plaques
		float ski = 0.0;
		if (dist < 90.0 && fw < 0.3) {
			float wav = (vnoise(p.xz / 24.0) - 0.5) * 7.0 + (vnoise(p.xz / 9.0 + 7.0) - 0.5) * 1.5, c0 = (across + wav) * 1.9, id0 = floor(c0), sf = abs(fract(c0) - 0.5) / 1.9, on = step(0.52, hash12(vec2(id0, 7.0))) * smoothstep(0.42, 0.58, vnoise(p.xz / 17.0 + id0 * 3.1));
			ski = on * (1.0 - smoothstep(0.035, 0.035 + max(0.05, fw), abs(sf - 0.10))) * (1.0 - smoothstep(35.0, 90.0, dist)) * (1.0 - smoothstep(0.1, 0.3, fw));
		}
		float worn = smoothstep(0.50, 0.68, vnoise(p.xz / vec2(6.5, 9.0) + 3.0) * 0.7 + vnoise(p.xz / 1.7) * 0.3) * (1.0 - smoothstep(60.0, 160.0, dist));
		cord *= 1.0 - 0.85 * max(ski, worn);
		alb *= mix(1.0, 0.99 - 0.095 * band - 0.07 * seam + 0.060 * cord + 0.022 * worn, dame) * (1.0 - vec3(0.13, 0.095, 0.05) * ski * dame);
		nw = normalize(n + vec3(-fall.y, 0.0, fall.x) * cord * 0.10 * max(0.45, smoothstep(0.08, 0.45, g_sun.y)) * dame);
	} else {
		// neige travaillée par le vent hors piste : crêtes fines couchées dans le même sens, puis grain, de près seulement
		float k = 1.0 - smoothstep(14.0, 80.0, dist);
		if (k > 0.0) {
			vec2 wq = vec2(p.x * 0.86 + p.z * 0.50, p.z * 0.86 - p.x * 0.50); wq += (vnoise(p.xz / 5.0) - 0.5) * vec2(1.0, 2.6);
			vec2 r0 = wq * vec2(0.42, 1.9); float w0 = vnoise(r0), w1 = vnoise(r0 + vec2(0.0, 0.30)), zone = smoothstep(0.35, 0.65, vnoise(p.xz / 14.0 + 21.0)), rg = 1.0 - abs(2.0 * w0 - 1.0);
			nw = normalize(n + vec3(-0.50, 0.0, 0.86) * (w0 - w1) * (0.10 + 0.34 * zone) * k);
			alb *= 1.0 + (0.045 * smoothstep(0.80, 0.93, rg) - 0.05 * smoothstep(0.55, 0.30, w0)) * zone * k;
		}
	}
	// en altitude, le vent fait courir des serpents de neige au ras du sol
	float gale = smoothstep(2380.0, 2900.0, p.y) * (1.0 - smoothstep(120.0, 260.0, dist));
	if (gale > 0.01) {
		vec2 q = vec2(dot(p.xz, vec2(-0.50, 0.86)), dot(p.xz, vec2(0.86, 0.50))); q.y += (vnoise(q / 13.0 - vec2(TIME * 0.35, 0.0)) - 0.5) * 3.4;
		float gust = smoothstep(0.42, 0.72, vnoise(vec2(q.x / 46.0 - TIME * 0.30, q.y / 11.0 + 3.0)));
		float snake = smoothstep(0.50, 0.86, vnoise(vec2(q.x / 7.5 - TIME * 1.75, q.y / 0.75)) * 0.65 + vnoise(vec2(q.x / 2.6 - TIME * 4.4, q.y / 0.34)) * 0.35);
		drift = gust * snake * gale * (1.0 - smoothstep(0.35, 0.60, slope));
		alb = mix(alb, vec3(0.93, 0.96, 1.0), drift * 0.75); nw = normalize(mix(nw, vec3(0.0, 1.0, 0.0), drift * 0.6));
	}
	if (dist < 16.0) alb *= 1.0 + (vnoise(p.xz * 23.0) * 0.6 + hash12(floor(p.xz * 90.0)) * 0.4 - 0.5) * 0.075 * (1.0 - smoothstep(4.0, 16.0, dist));      // grain
	// bord du damage : bourrelet de neige repoussée par la dameuse, arête franche
	if (in_core && m.r > 0.10 && m.r < 0.52 && dist < 400.0) {      // le bourrelet n'existe qu'entre ces deux valeurs
		vec2 cu = core_uv(p.xz); float ts = 1.2 / (2.0 * core_half);
		vec2 gr = vec2(texture(core_mask, cu + vec2(ts, 0.0)).r - texture(core_mask, cu - vec2(ts, 0.0)).r, texture(core_mask, cu + vec2(0.0, ts)).r - texture(core_mask, cu - vec2(0.0, ts)).r);
		float side = smoothstep(0.10, 0.22, m.r) * (1.0 - smoothstep(0.50, 0.52, m.r)) * (m.r < 0.36 ? -1.0 : 1.0);
		float gl = length(gr);
		if (gl > 0.02) nw = normalize(nw + vec3(gr.x, 0.0, gr.y) / gl * side * 0.42 * (1.0 - smoothstep(120.0, 400.0, dist)));
	}
	// --- roche : facettes raides, strates horizontales
	float lim = in_core ? 0.325 : 0.235;
	float rock = step(lim, slope + 0.10 * (id - 0.5)) * (1.0 - step(0.10, m.r)) * (1.0 - step(0.3, m.a));
	bool near_cliff = in_core && dist < 3300.0;
	if (near_cliff) rock *= step(lim + 0.24, slope);       // de près, les parois sont de vrais triangles (data/cliffs.bin) ; dessous, roche sombre dans les joints
	vec3 rc = mix(rock_dark, rock_light, id);
	float strata = fract((p.y + p.x * 0.12) / (in_core ? 6.5 : 60.0) + id * 0.3);
	rc *= 0.90 + 0.16 * step(0.42, strata);
	if (near_cliff || abs(mc - core_half) < 60.0) rock = 0.0;
	alb = mix(alb, rc, rock);
	nw = mix(nw, n, rock);
	// --- forêts lointaines et fond de vallée
	float forest = in_core ? m.g * smoothstep(2900.0, 3300.0, dist) : texture(mid_forest, (p.xz + mid_half) / (2.0 * mid_half)).r * (1.0 - smoothstep(mid_half - 600.0, mid_half, m8));
	if (!in_core) forest = max(forest, 0.10 * (1.0 - smoothstep(1100.0, 2600.0, mc - core_half)) * (1.0 - smoothstep(1700.0, 1950.0, p.y)));
	if (forest > 0.02) {
		// masses pleines à lisière déchiquetée, percées de clairières
		float e = vnoise(p.xz / 85.0) * 0.55 + vnoise(p.xz / 26.0) * 0.25 + mix(vnoise(p.xz / 4.0), 0.5, smoothstep(2500.0, 7000.0, dist)) * 0.20;
		// couloirs : la forêt s'ouvre dans les creux du vrai relief, le long de la pente
		float gully = in_core ? 0.0 : (H(p.xz + vec2(70.0, 0.0)) + H(p.xz - vec2(70.0, 0.0)) + H(p.xz + vec2(0.0, 70.0)) + H(p.xz - vec2(0.0, 70.0))) * 0.25 - p.y;
		forest *= 1.0 - 0.8 * smoothstep(1.5, 7.0, gully);
		float cover = smoothstep(0.38, 0.52, forest + (e - 0.5) * 0.75);
		if (!in_core) {      // juste après le dernier vrai sapin : la même forêt clairsemée, dessinée arbre par arbre
			float ring = 1.0 - smoothstep(1100.0, 2600.0, mc - core_half); vec2 tq = p.xz / 13.0, tc = floor(tq); float fwt = max(fwidth(tq.x), fwidth(tq.y)), th = hash12(tc), dens = (0.16 + 0.75 * forest) * smoothstep(0.30, 0.62, vnoise(p.xz / 120.0) + 0.35 * forest) * (1.0 - smoothstep(1650.0, 1950.0, p.y));
			float dot_ = step(th, dens) * (1.0 - smoothstep(0.13 + 0.10 * fract(th * 23.0), 0.17 + 0.10 * fract(th * 23.0) + max(0.06, fwt), length((fract(tq) - 0.5 - (vec2(fract(th * 57.0), fract(th * 91.0)) - 0.5) * 0.4) * vec2(1.0, 1.25))));
			cover = mix(cover, mix(dot_, dens * 0.22, smoothstep(0.25, 0.7, fwt)), ring);
		}
		alb = mix(alb, mix(vec3(0.042, 0.082, 0.085), vec3(0.055, 0.100, 0.098), step(0.5, vnoise(p.xz / 210.0))) * (0.85 + 0.3 * id), cover * (1.0 - rock));
	}
	float line = 1000.0 + 250.0 * (low - 0.5) + 150.0 * max(0.0, n.z);
	float ground = in_core ? 0.0 : 1.0 - smoothstep(line - 90.0, line + 90.0, p.y + (id - 0.5) * 160.0);
	ground *= smoothstep(1800.0, 5200.0, mc - core_half);      // pas de terre nue au pied des pistes
	alb = mix(alb, mix(vec3(0.27, 0.28, 0.19), vec3(0.38, 0.35, 0.25), id), ground * (1.0 - forest * 0.7));

	ALBEDO = alb; EMISSION = vec3(0.30, 0.36, 0.48) * drift * 0.35 * (1.0 - rock);
	ROUGHNESS = mix(rough, 0.95, max(rock, ground));
	SPECULAR = 0.06;
	// ombre portée des montagnes
	vec3 vis = in_core ? texture(sun_core, core_uv(p.xz)).rgb : (in_mid ? texture(sun_mid, (p.xz + mid_half) / (2.0 * mid_half)).rgb : texture(sun_far, (p.xz + far_half) / (2.0 * far_half)).rgb);
	v_sunlit = smoothstep(0.31, 0.85, dot(vis, g_mood)); v_soft = (1.0 - rock) * (1.0 - ground);
	float mk = mog * (1.0 - smoothstep(300.0, 420.0, dist));
	v_sunlit *= 1.0 - 0.62 * bshade * mk; v_sheen = v_soft * (1.0 - 0.85 * mk);      // le flanc est vraiment à l'ombre, sans voile brillant
	FOG = air(p, CAMERA_POSITION_WORLD);
	// crépuscule : les plus hauts sommets restent embrasés quand la vallée est déjà bleue
	if (g_mood.z > 0.5) EMISSION += vec3(1.0, 0.30, 0.17) * 0.55 * smoothstep(2700.0, 4000.0, p.y) * smoothstep(-0.1, 0.6, dot(n, g_sun)) * (1.0 - 0.6 * rock);
	// crépuscule : la lueur des fenêtres se pose sur la neige autour des immeubles (tools/bake_glow.py)
	if (g_mood.z > 0.5 && in_core && dist < 1800.0) {
		EMISSION += vec3(1.0, 0.36, 0.07) * alb * 3.2 * texture(glow_map, core_uv(p.xz)).r * (1.0 - 0.75 * v_sunlit);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	v_spark = 0.0;
	// scintillement discret au soleil, de près
	if (dist < 22.0 && rock < 0.5) {
		vec2 gp = p.xz * 7.0; vec2 cell = floor(gp); float h = hash12(cell);
		vec3 v = normalize(CAMERA_POSITION_WORLD - p);
		float tw = fract(h * 91.7 + dot(v, vec3(13.1, 7.7, 19.3)) * 3.0);
		float sp = step(0.990, tw) * (1.0 - smoothstep(0.03, 0.13, length(fract(gp) - 0.5))) * (1.0 - smoothstep(5.0, 20.0, dist));
		SPECULAR = mix(0.06, 1.0, sp); ALBEDO = mix(alb, vec3(1.0), sp * 0.8); v_spark = sp;        // éteint tout seul à l'ombre
	}
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	// la neige diffuse la lumière dans sa masse : le passage à l'ombre est un peu plus doux et plus chaud
	float w = 0.10 * v_soft;
	float k = max(0.0, (nl + w) / (1.0 + w));
	vec3 warm = mix(vec3(1.0), vec3(1.10, 0.97, 0.86), v_soft * (1.0 - smoothstep(0.0, 0.45, nl)));
	vec3 l = LIGHT_COLOR * ATTENUATION * v_sunlit;
	DIFFUSE_LIGHT += l * k * warm / PI;
	float nh = max(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0);
	SPECULAR_LIGHT += l * k * (pow(nh, 24.0) * (0.06 - 0.02 * g_mood.x) * v_sheen + pow(nh, 200.0) * v_spark);
}
