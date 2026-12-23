// Végétation et rochers à facettes : couleur par sommet, une teinte par exemplaire ; la neige se pose sur les faces tournées vers le ciel.
shader_type spatial;
#include "res://shaders/carte.gdshaderinc"
#include "res://shaders/air.gdshaderinc"
global uniform vec3 g_mood;
uniform sampler2D sun_core : filter_linear, repeat_disable;
varying flat vec4 v_air;
varying flat float v_sunlit;
uniform float cliff = 0.0;               // 1 pour les parois (maillage unique, teinte tirée de l'orientation de la face)
varying flat float v_id;
uniform float snow_on_top = 0.0;        // 1 pour les rochers
varying vec3 v_tint;
varying vec3 v_w;
void vertex() { v_tint = INSTANCE_CUSTOM.rgb; v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (!IN_SHADOW_PASS) {                    // l'air et le soleil ne servent à rien dans les passes d'ombre
	if (cliff > 0.5) { v_tint = vec3(1.0); v_id = fract(dot(NORMAL, vec3(37.1, 91.7, 53.3))); }
	vec3 o = cliff > 0.5 ? (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz : MODEL_MATRIX[3].xyz;       // une seule évaluation par exemplaire suffit
	v_air = air_objet(o, CAMERA_POSITION_WORLD); v_sunlit = smoothstep(0.31, 0.85, dot(textureLod(sun_core, core_uv(o.xz), 0.0).rgb, g_mood)); } }
void fragment() {
	vec3 c = COLOR.rgb;
	if (cliff > 0.5) c = mix(vec3(0.105, 0.102, 0.122), vec3(0.205, 0.192, 0.20), v_id);
	float white = step(0.5, min(c.r, min(c.g, c.b)));
	c *= mix(v_tint, vec3(1.0), white);
	c *= mix(vec3(1.0), vec3(0.62, 0.69, 0.82), max(cliff, snow_on_top) * (1.0 - white));      // schiste froid : le soleil le réchauffe assez
	c *= mix(vec3(1.0), vec3(1.60, 0.90, 0.60), max(cliff, snow_on_top) * (1.0 - white) * (1.0 - smoothstep(420.0, 900.0, distance(v_w.xz, vec2(3760.0, 4090.0)))));      // la roche rouille qui donne son nom à l'Aiguille Rouge
	float vire = 0.0;
	float rk = max(cliff, snow_on_top) * (1.0 - white);
	if (rk > 0.0) {      // schiste : bancs inclinés, clairs et sombres, et à l'ombre un gris moins bleu
		// épaisseurs inégales, décalées d'un pan à l'autre et interrompues : à pas régulier, on lisait du bardage
		float y = v_w.y + v_w.x * 0.22 - v_w.z * 0.13 + v_id * cliff * 5.0 + (air_noise(v_w.xz / 6.0) - 0.5) * 1.3; y += 1.1 * sin(y * 0.8);
		float b = y / 1.25, fw = fwidth(b), q = air_hash(vec2(floor(b), 3.0)), run = smoothstep(0.42, 0.50, air_noise(vec2(floor(b) * 7.3, dot(v_w.xz, vec2(0.7)) / 3.5))), sh = 1.0 - v_sunlit * smoothstep(-0.05, 0.25, dot((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz, g_sun));
		c *= mix(1.0, 0.84 + 0.34 * q - 0.30 * run * (1.0 - smoothstep(0.05, 0.05 + max(0.04, fw), fract(b))), rk * (1.0 - smoothstep(0.35, 1.1, fw)));
		c *= mix(vec3(1.0), vec3(1.42, 1.12, 0.80), sh * rk);
		vire = cliff * step(0.72, q) * run * (1.0 - smoothstep(0.24, 0.24 + max(0.03, fw), fract(b))) * (1.0 - smoothstep(0.5, 1.2, fw)) * smoothstep(0.30, 0.42, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);      // neige retenue sur les vires
	}
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float s = max(snow_on_top * smoothstep(0.60, 0.66, up), vire);
	if (cliff > 0.5) {
		// découpe à arêtes droites, mais jamais deux fois la même : grille tordue, et de grandes plaques où la neige tient ou ne tient pas (à pas régulier, on voyait un damier)
		vec2 g = v_w.xz + (vec2(air_noise(v_w.xz / 7.0), air_noise(v_w.zx / 7.0 + 31.0)) - 0.5) * 11.0;
		vec3 t = abs(fract(vec3(dot(g, vec2(0.17, 0.08)), dot(g, vec2(-0.09, 0.21)), dot(g, vec2(0.24, -0.19)))) - 0.5);
		float e = up - 0.60 + (t.x + t.y + t.z - 0.75) * 0.09 + (air_noise(v_w.xz / 13.0 + 7.0) - 0.5) * 0.24 + (air_noise(v_w.xz / 3.1) - 0.5) * 0.05, w = fwidth(e); s = max(s, smoothstep(-w, w, e));
	}      // pans les moins raides : la neige les mange, plus de triangle nu posé sur la pente
	ALBEDO = mix(c, vec3(0.83, 0.86, 0.91) * mix(mix(vec3(1.0), vec3(0.84, 0.89, 0.97), cliff), vec3(1.0), v_sunlit), s);      // à l'ombre, la neige des vires a le bleu de celle du sol
	ROUGHNESS = 0.9;
	SPECULAR = 0.0; FOG = v_air;
}
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * v_sunlit * max(dot(NORMAL, LIGHT), 0.0) / PI;
}
