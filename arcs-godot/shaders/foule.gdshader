// Les autres skieurs : corps du joueur allégé (tools/make_foule.py). Trois poses mélangées selon « lean » ; la case de teinte (COLOR.a) choisit la couleur de la tenue.
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/air.gdshaderinc"
global uniform vec3 g_mood;
#include "res://shaders/ombre.gdshaderinc"
instance uniform float lean = 0.0;           // -1 à droite, 1 à gauche
instance uniform vec4 jacket : source_color = vec4(0.4, 0.09, 0.03, 1.0);       // a : 1 = sac à dos
instance uniform vec4 pants : source_color = vec4(0.05, 0.05, 0.06, 1.0);       // a : 1 = natte
instance uniform vec4 trim : source_color = vec4(0.8, 0.8, 0.8, 1.0);
instance uniform vec4 helmet : source_color = vec4(0.8, 0.8, 0.8, 1.0);
varying flat vec3 v_col; varying flat vec4 v_air; varying flat float v_gloss; varying vec3 v_pos;
void vertex() {
	int s = int(COLOR.a * 255.0 + 0.5); vec3 c = pow(COLOR.rgb, vec3(2.2));
	VERTEX += CUSTOM0.xyz * max(lean, 0.0) + CUSTOM1.xyz * max(-lean, 0.0);
	if ((s == 7 && jacket.a < 0.5) || (s == 8 && pants.a < 0.5)) VERTEX = vec3(0.0, 1.1, 0.1);
	c *= s == 1 ? jacket.rgb : s == 2 ? trim.rgb : s == 3 ? pants.rgb : s == 4 ? pants.rgb * 1.5 : s == 5 ? helmet.rgb : s == 6 ? trim.rgb : s == 7 ? mix(pants.rgb, trim.rgb, 0.35) : s == 8 ? vec3(0.20, 0.105, 0.05) : vec3(1.0);
	v_col = c; v_gloss = s == 5 || s == 6 ? 1.0 : 0.0; v_pos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (!IN_SHADOW_PASS) { vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; v_air = air_objet(w, CAMERA_POSITION_WORLD); v_sunlit = au_soleil(MODEL_MATRIX[3].xyz); }
}
void fragment() {
	NORMAL = normalize(cross(dFdy(v_pos), dFdx(v_pos))); if (dot(NORMAL, VIEW) < 0.0) NORMAL = -NORMAL;      // facettes franches, justes dans toutes les poses
	ALBEDO = v_col; ROUGHNESS = mix(0.85, 0.35, v_gloss); SPECULAR = mix(0.15, 0.5, v_gloss); FOG = v_air;
}
