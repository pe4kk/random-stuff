// Fantôme du meilleur temps
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque, shadows_disabled;
instance uniform float fade = 1.0;
void fragment() { float r = 1.0 - max(dot(NORMAL, VIEW), 0.0); ALBEDO = vec3(0.15, 0.62, 0.95); ALPHA = (0.28 + 0.5 * r) * fade; }
