// Objets à facettes : couleur par sommet ; le magenta pur est remplacé par la teinte de l'exemplaire.
shader_type spatial;
varying vec3 v_tint;
uniform float alpha = 1.0;
void vertex() { v_tint = INSTANCE_CUSTOM.rgb; }
void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = (c.r > 0.9 && c.b > 0.9 && c.g < 0.1) ? v_tint : c;
	ROUGHNESS = 0.65; SPECULAR = 0.35;
}
