// Végétation et rochers à facettes : couleur par sommet, une teinte par exemplaire ; la neige se pose sur les faces tournées vers le ciel.
shader_type spatial;
uniform float snow_on_top = 0.0;        // 1 pour les rochers
varying vec3 v_tint;
void vertex() { v_tint = INSTANCE_CUSTOM.rgb; }
void fragment() {
	vec3 c = COLOR.rgb;
	float white = step(0.5, min(c.r, min(c.g, c.b)));
	c *= mix(v_tint, vec3(1.0), white);
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float s = snow_on_top * smoothstep(0.60, 0.66, up);
	ALBEDO = mix(c, vec3(0.88, 0.91, 0.96), s);
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
}
