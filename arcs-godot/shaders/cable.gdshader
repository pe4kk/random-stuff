// Câble : ruban face à l'œil, 4 cm de large, jamais plus fin qu'un pixel ; au loin c'est l'opacité qui baisse, pas le trait qui se casse.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
varying float v_a;
void vertex() {      // NORMAL = direction du câble, UV.x = côté
	vec3 e = CAMERA_POSITION_WORLD - VERTEX; float px = length(e) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y), hw = max(0.021, 0.75 * px);
	VERTEX += normalize(cross(NORMAL, e)) * hw * UV.x; v_a = clamp(0.021 / hw * 1.6, 0.35, 1.0);
}
void fragment() { ALBEDO = vec3(0.045, 0.055, 0.07); ALPHA = v_a; }
