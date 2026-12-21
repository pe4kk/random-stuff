// Vêtements de ski : le relief (boudins, coutures, plis) est modélisé ; ici, couleurs et matière.
// UV.x = distance signée (m) au motif contrasté, UV.y = distance à la fermeture (veste) ou hauteur (pantalon), COLOR = creux des coutures.
// part : 0 doudoune, 1 pantalon, 2 gants.
shader_type spatial;
render_mode cull_disabled;
uniform int part = 0;
uniform vec3 main_color : source_color = vec3(0.75, 0.08, 0.1);
uniform vec3 accent : source_color = vec3(0.06, 0.07, 0.1);

void fragment() {
	float aa = max(fwidth(UV.x), 1e-4);
	float k = smoothstep(-aa, aa, UV.x);
	vec3 c = main_color;
	float rough = 0.85;
	if (part == 0) {
		c = mix(main_color, accent, k);
		float az = max(fwidth(UV.y), 1e-4);
		float zip = 1.0 - smoothstep(0.0045 - az, 0.0045 + az, UV.y);
		c = mix(c, vec3(0.012), zip);
		rough = mix(0.48, 0.3, zip);
	} else if (part == 1) {
		c = mix(main_color, accent, k);
	} else {
		c = mix(vec3(0.028, 0.028, 0.032), vec3(0.09, 0.09, 0.1), k);
		rough = 0.6;
	}
	ALBEDO = c * mix(0.55, 1.0, COLOR.r) * (FRONT_FACING ? 1.0 : 0.35);
	ROUGHNESS = rough;
	SPECULAR = 0.4;
	RIM = 0.15; RIM_TINT = 0.6;      // léger duvet de lumière sur le tissu
}
