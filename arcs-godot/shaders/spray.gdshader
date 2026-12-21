// Neige projetée : éclats allongés dans le sens du vol, éclairés comme la neige (bleutés à l'ombre, dorés au soleil). Tailles très inégales.
shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;
varying flat float v_fade;
void vertex() {
	float h = fract(float(INSTANCE_ID) * 0.6180339);
	float k = h < 0.80 ? 0.30 + 0.35 * h : (h < 0.97 ? 1.35 : 3.2);
	VERTEX *= vec3(k, k, k);
	if (h >= 0.97) VERTEX.x *= 1.6;
	v_fade = -(MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z;
	NORMAL = normalize(vec3(fract(h * 7.0) - 0.5, 1.6, fract(h * 13.0) - 0.5));
}
void fragment() {
	if (v_fade < 1.1) discard;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = vec3(0.98, 0.985, 1.0); ROUGHNESS = 1.0;
}
void light() { DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.35 + 0.65 * max(dot(NORMAL, LIGHT), 0.0)) / PI * 1.25; }
