// Étoile à ramasser : tourne sur elle-même et garde une taille lisible de loin, puis disparaît au-delà de 700 m.
shader_type spatial;
render_mode unshaded, shadows_disabled;
varying float v_l;
void vertex() {
	float a = TIME * 1.9 + INSTANCE_CUSTOM.r * 6.28; float c = cos(a), s = sin(a);
	vec3 o = MODEL_MATRIX[3].xyz; float d = distance(o, CAMERA_POSITION_WORLD);
	float k = (1.0 + clamp(d / 95.0 - 0.25, 0.0, 3.2)) * (1.0 - smoothstep(560.0, 700.0, d));
	vec3 n = vec3(c * NORMAL.x + s * NORMAL.z, NORMAL.y, -s * NORMAL.x + c * NORMAL.z);
	VERTEX = vec3(c * VERTEX.x + s * VERTEX.z, VERTEX.y + 0.12 * sin(TIME * 2.3 + INSTANCE_CUSTOM.r * 20.0), -s * VERTEX.x + c * VERTEX.z) * k;
	v_l = 0.62 + 0.38 * max(dot(n, normalize(vec3(0.4, 0.8, 0.3))), 0.0) + 0.55 * pow(max(dot(n, normalize(CAMERA_POSITION_WORLD - o)), 0.0), 14.0);
}
void fragment() { ALBEDO = COLOR.rgb * v_l * 1.5; }
