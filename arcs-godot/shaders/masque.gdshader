// Verre de masque de ski : miroir teinté. Il reflète le vrai ciel ; une crête de montagnes et la neige passent dans le reflet quand on tourne.
shader_type spatial;
uniform vec3 face : source_color = vec3(1.0, 0.66, 0.2);
uniform vec3 bord : source_color = vec3(1.0, 0.24, 0.05);
void fragment() {
	vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz);
	float az = atan(r.x, r.z); float crete = 0.10 + 0.055 * sin(az * 5.0 + 1.0) + 0.035 * abs(sin(az * 11.0)) + 0.02 * sin(az * 23.0);
	float ciel = smoothstep(crete - 0.02, crete + 0.02, r.y); float neige = 1.0 - smoothstep(-0.12, 0.02, r.y);
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	vec3 t = mix(face, bord, clamp(f * 1.5, 0.0, 1.0));
	ALBEDO = t * mix(0.34, 1.0, max(ciel, neige * 0.8)); METALLIC = 1.0; ROUGHNESS = 0.06; SPECULAR = 0.7;
}
