// ombre portée des montagnes (cuite, tools/bake_sun.py) pour les objets, immeubles et skieurs ; à inclure après « global uniform vec3 g_mood »
#include "res://shaders/carte.gdshaderinc"
global uniform sampler2D g_ombre : filter_linear, repeat_disable;
varying float v_sunlit;
float au_soleil(vec3 w) { vec2 u = core_uv(w.xz); return max(step(0.5, max(abs(u.x - 0.5), abs(u.y - 0.5))), smoothstep(0.31, 0.85, dot(textureLod(g_ombre, u, 0.0).rgb, g_mood))); }
void light() {
	float nl = max(dot(NORMAL, LIGHT), 0.0), p = mix(180.0, 6.0, ROUGHNESS); vec3 l = LIGHT_COLOR * ATTENUATION * v_sunlit * nl / PI;
	DIFFUSE_LIGHT += l; SPECULAR_LIGHT += l * pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), p) * (p + 8.0) * 0.010
#ifdef TISSU
		* v_lustre      // vêtements : le reflet suit la matière
#endif
		;
}
