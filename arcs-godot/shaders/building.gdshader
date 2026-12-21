// Façades : UV = mètres le long du mur et en hauteur, UV2 = (tirage du bâtiment, hauteur du mur).
shader_type spatial;
float hash12(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
void fragment() {
	vec3 c = COLOR.rgb;
	float fl = UV.y / 2.9, bay = UV.x / 3.1;
	vec2 f = vec2(fract(bay), fract(fl)); vec2 id = floor(vec2(bay, fl));
	float fade = 1.0 - smoothstep(0.25, 0.9, max(fwidth(bay), fwidth(fl)));
	float ok = step(0.0, UV.y) * step(UV.y, UV2.y - 1.2) ;
	float win = step(0.16, f.x) * step(f.x, 0.84) * step(0.30, f.y) * step(f.y, 0.80) * ok;
	float slab = step(f.y, 0.13) * ok * step(0.5, fl);
	float h = hash12(id + UV2.x * 71.0);
	vec3 glass = mix(vec3(0.05, 0.085, 0.13), vec3(0.16, 0.24, 0.33), h);
	vec3 avg = mix(c, vec3(0.10, 0.13, 0.17), 0.30 * ok);
	vec3 det = mix(mix(c, c * 0.62, slab), glass, win);
	ALBEDO = mix(avg, det, fade);
	ROUGHNESS = mix(0.85, 0.12, win * fade); SPECULAR = 0.5;
}
