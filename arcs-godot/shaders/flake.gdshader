// Flocons dans l'air : étirés dans le sens de la vitesse, comme sur une photo de descente.
shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_never;
uniform vec3 vel;
void vertex() {
	vec4 c = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	vec3 v = (VIEW_MATRIX * vec4(vel, 0.0)).xyz;
	float sp = length(vel);
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 d = sp > 3.0 ? v / sp : vec3(0.0, 1.0, 0.0);
	vec3 w = normalize(cross(d, normalize(c.xyz)) + vec3(1e-5, 0.0, 0.0));
	float len = 0.030 + 0.020 * max(0.0, sp - 7.0);
	VERTEX = (inverse(MODELVIEW_MATRIX) * vec4(c.xyz + w * VERTEX.x * 0.030 * s + d * VERTEX.y * len * s, 1.0)).xyz;
	COLOR.a *= smoothstep(1.2, 3.0, -c.z) * mix(1.0, 0.6, smoothstep(10.0, 25.0, sp));
}
void fragment() { ALBEDO = vec3(0.97, 0.985, 1.0); ALPHA = COLOR.a * (1.0 - smoothstep(0.6, 1.0, abs(UV.y * 2.0 - 1.0))); }
