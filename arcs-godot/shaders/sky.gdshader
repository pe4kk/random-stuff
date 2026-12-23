// Ciel peint : dégradé, disque et halo du soleil, longs nuages d'altitude à bords nets. Sans animation : rien à recalculer à chaque image.
shader_type sky;
#include "res://shaders/air.gdshaderinc"
uniform vec3 zenith; uniform vec3 middle; uniform vec3 streak; uniform float streaks = 0.6; uniform float power = 1.0;
void sky() {
	vec3 d = EYEDIR; float h = max(d.y, 0.0);
	vec3 low = air_color(d, 40000.0);
	vec3 c = mix(low, middle, smoothstep(0.0, 0.20, h)); c = mix(c, zenith, smoothstep(0.12, 0.75, h));
	float s = max(dot(d, g_sun), 0.0);
	if (h > 0.03 && h < 0.48) {      // plus bas et plus haut, aucune bande
		// bandes horizontales enroulées autour du ciel (aucune convergence vers l'horizon)
		// inclinées et gondolées : à hauteur constante elles faisaient des anneaux autour du soleil
		vec2 q = normalize(d.xz + 1e-5); float hh = h + 0.055 * dot(q, vec2(0.8, 0.6)) + 0.04 * (air_noise(q * 1.3 + 5.0) - 0.5);
		vec2 p = q * 2.0 + vec2(0.25, 1.0) * hh * 15.0;
		float n = air_noise(p + 3.0) * 0.55 + air_noise(p * vec2(2.6, 2.1) + 9.0) * 0.30 + air_noise(p * vec2(6.5, 4.0) + 4.0) * 0.15;
		float k = (smoothstep(0.58, 0.64, n) * 0.55 + smoothstep(0.67, 0.71, n) * 0.45) * smoothstep(0.03, 0.16, h) * (1.0 - smoothstep(0.22, 0.48, h));
		c = mix(c, mix(mix(mix(streak, middle, 0.35) * 1.35, streak * 1.6, smoothstep(0.66, 0.70, n)), g_glow * 1.6, s * s * 0.6), k * streaks);
	}
	c += g_glow * (pow(s, 40.0) * 0.35 + pow(s, 400.0) * 0.8);
	c = mix(c, vec3(6.0, 5.4, 4.4) * g_glow, smoothstep(0.99955, 0.9997, s));
	COLOR = mix(c, low, step(d.y, 0.0)) * power;
}
