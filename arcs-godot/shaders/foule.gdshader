// Les autres skieurs : corps et tissus du joueur, allégés (tools/make_foule.py). Trois poses mélangées selon « lean » ; la case de teinte (CUSTOM3.a) choisit la couleur de la tenue.
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/air.gdshaderinc"
global uniform vec3 g_mood;
#define TISSU
varying float v_lustre;      // force du reflet : presque rien sur le tissu
#include "res://shaders/ombre.gdshaderinc"
uniform bool tissu = true;      // coutures, zips et panneaux : seulement de près
uniform sampler2D relief_veste : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D matiere_veste : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief_pantalon : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D matiere_pantalon : filter_linear_mipmap_anisotropic, repeat_enable;
instance uniform float lean = 0.0;           // -1 à droite, 1 à gauche
instance uniform vec4 jacket : source_color = vec4(0.4, 0.09, 0.03, 1.0);       // a : 1 = sac à dos
instance uniform vec4 pants : source_color = vec4(0.05, 0.05, 0.06, 1.0);       // a : 1 = natte
instance uniform vec4 trim : source_color = vec4(0.8, 0.8, 0.8, 1.0);
instance uniform vec4 helmet : source_color = vec4(0.8, 0.8, 0.8, 1.0);
varying vec3 v_col; varying vec4 v_air; varying flat int v_s; varying vec3 v_pos; varying float v_y;
vec3 oct(vec2 e) { vec3 n = vec3(e, 1.0 - abs(e.x) - abs(e.y)); float t = max(-n.z, 0.0); n.xy += vec2(n.x >= 0.0 ? -t : t, n.y >= 0.0 ? -t : t); return normalize(n); }
void vertex() {
	int s = int(CUSTOM3.a * 255.0 + 0.5); vec3 c = pow(CUSTOM3.rgb, vec3(2.2)); float l = max(lean, 0.0), r = max(-lean, 0.0);
	VERTEX += CUSTOM0.xyz * l + CUSTOM1.xyz * r;
	NORMAL = normalize(NORMAL * max(1.0 - l - r, 0.0) + oct(CUSTOM2.xy) * l + oct(CUSTOM2.zw) * r);
	bool sac = jacket.a > 0.5;
	if (((s == 7 || s == 10) && !sac) || (s == 9 && sac) || (s == 8 && pants.a < 0.5)) VERTEX = vec3(0.0, 1.1, 0.1);
	v_col = c; v_s = s; v_y = VERTEX.y; v_pos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (!IN_SHADOW_PASS) { vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; v_air = air_objet(w, CAMERA_POSITION_WORLD); v_sunlit = au_soleil(MODEL_MATRIX[3].xyz); }
}
void fragment() {
	int s = v_s; vec3 c; float rough = 0.88, spec = 0.07, ao = 1.0, metal = 0.0; vec3 n = NORMAL; bool toile = s == 1 || s == 3 || s == 7 || s == 9 || s == 10 || s == 12;
	if (toile) {
		c = s == 3 ? pants.rgb : s == 7 ? mix(pants.rgb, trim.rgb, 0.35) : jacket.rgb; ao = mix(0.35, 1.0, smoothstep(0.05, 0.75, v_col.r));
		if (s == 7) { int k = int(v_col.g * 3.0 + 0.5); c *= k == 0 ? 1.0 : k == 1 ? 0.45 : k == 2 ? 0.3 : 0.5; }
		if (tissu && (s == 1 || s == 3)) {
			vec3 k = s == 1 ? texture(matiere_veste, UV).rgb : texture(matiere_pantalon, UV).rgb; vec2 q = (s == 1 ? texture(relief_veste, UV).xy : texture(relief_pantalon, UV).xy) * 2.0 - 1.0;
			c = mix(c, s == 1 ? mix(c * 0.55, trim.rgb, 0.25) : c * 1.35, k.b); c = mix(c, trim.rgb, clamp((k.r - 0.45) * 1.6, 0.0, 0.7)); rough = clamp(k.g * 0.5 + 0.45, 0.0, 1.0);
			vec3 px = dFdx(v_pos), py = dFdy(v_pos); vec2 ux = dFdx(UV), uy = dFdy(UV); vec3 a = cross(py, n), b = cross(n, px); vec3 t = a * ux.x + b * uy.x, u = a * ux.y + b * uy.y; float m = inversesqrt(max(max(dot(t, t), dot(u, u)), 1e-12));
			n = normalize(n * sqrt(max(1.0 - dot(q, q), 0.05)) + (t * q.x - u * q.y) * m * (dot(cross(px, py), n) < 0.0 ? -1.0 : 1.0));
		}
		if (s == 3 && tissu) { float g = fract(sin(dot(floor(UV * vec2(170.0, 240.0)), vec2(12.99, 78.23))) * 43758.5); c = mix(c, vec3(0.86, 0.90, 0.96), step(0.93, g * (1.0 - smoothstep(0.12, 0.42, v_y)))); }      // poudre au bas des jambes
	} else {
		c = v_col; spec = 0.08; if (s == 5) { c *= helmet.rgb; rough = 0.38; spec = 0.5; } else if (s == 2) { c *= trim.rgb; rough = 0.45; spec = 0.45; } else if (s == 6) { c = trim.rgb * 0.8; rough = 0.3; spec = 0.5; }
		else if (s == 8) c *= vec3(0.20, 0.105, 0.05); else if (s == 11) { c = mix(vec3(1.0, 0.45, 0.10), vec3(0.25, 0.65, 0.95), step(0.5, fract(jacket.r * 37.0))); rough = 0.10; metal = 0.95; }
	}
	v_lustre = spec * 2.0;
	ALBEDO = c * (toile && !FRONT_FACING ? 0.4 : 1.0); NORMAL = n; ROUGHNESS = rough; SPECULAR = spec; METALLIC = metal; AO = ao; AO_LIGHT_AFFECT = 0.5; FOG = v_air;
	RIM = toile ? 0.10 : 0.0; RIM_TINT = 0.5;
}
