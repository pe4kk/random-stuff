## Ambiances de lumière : soleil, ciel, brume, neige et étalonnage changent ensemble pour rester accordés.
class_name Mood
const NAMES := ["Grand bleu", "Heure dorée", "Crépuscule", "Mer de nuages"]
## az = d'où vient le soleil, el = sa hauteur (les ombres des montagnes sont précalculées : tools/bake_sun.py)
const M := [
	{"az": 230.0, "el": 28.0, "sun": Color(1.0, 0.96, 0.89), "power": 3.5, "amb": Color(0.48, 0.68, 1.0), "amb_e": 0.86, "expo": 0.71,
	"zenith": Color(0.12, 0.34, 0.67), "middle": Color(0.36, 0.62, 0.88), "streak": Color(1.28, 1.30, 1.34), "streaks": 0.42,
	"haze": Color(0.53, 0.68, 0.90), "dens": 0.000085, "far": Color(0.76, 0.85, 0.97), "halo": 0.24, "glow": Color(0.90, 0.95, 1.0),
	"cloud": Color(0.97, 0.97, 0.98), "cloud_low": Color(0.58, 0.71, 0.92), "snow_sun": Color(0.90, 0.93, 0.965), "snow_cool": Color(0.77, 0.875, 1.0),
	"lo": Color(0.02, 0.03, 0.06), "hi": Color(1.0, 0.995, 0.975), "sat": 1.12},
	{"az": 250.0, "el": 18.0, "sun": Color(1.0, 0.86, 0.68), "power": 3.6, "amb": Color(0.42, 0.62, 1.0), "amb_e": 0.80, "expo": 0.76,
	"zenith": Color(0.17, 0.35, 0.62), "middle": Color(0.50, 0.63, 0.84), "streak": Color(1.0, 0.88, 0.78), "streaks": 0.75,
	"haze": Color(0.44, 0.55, 0.82), "dens": 0.00011, "far": Color(0.93, 0.76, 0.72), "halo": 0.75, "glow": Color(1.0, 0.77, 0.60),
	"cloud": Color(1.0, 0.93, 0.88), "cloud_low": Color(0.55, 0.62, 0.86), "snow_sun": Color(0.955, 0.95, 0.94), "snow_cool": Color(0.86, 0.90, 0.965),
	"lo": Color(0.025, 0.025, 0.065), "hi": Color(1.0, 0.985, 0.95), "sat": 1.12},
	{"az": 262.0, "el": 8.0, "sun": Color(1.0, 0.71, 0.55), "power": 4.3, "amb": Color(0.44, 0.58, 0.95), "amb_e": 1.1, "expo": 0.70,
	"zenith": Color(0.10, 0.16, 0.44), "middle": Color(0.42, 0.40, 0.70), "streak": Color(1.0, 0.56, 0.46), "streaks": 0.9,
	"haze": Color(0.44, 0.42, 0.72), "dens": 0.00012, "far": Color(0.90, 0.60, 0.62), "halo": 0.85, "glow": Color(1.0, 0.62, 0.42),
	"cloud": Color(1.0, 0.78, 0.74), "cloud_low": Color(0.50, 0.47, 0.76), "snow_sun": Color(0.92, 0.935, 0.95), "snow_cool": Color(0.82, 0.89, 0.96),
	"lo": Color(0.03, 0.02, 0.08), "hi": Color(1.0, 0.97, 0.94), "sat": 1.03},
	{"az": 250.0, "el": 18.0, "sun": Color(1.0, 0.89, 0.75), "power": 3.4, "amb": Color(0.44, 0.64, 1.0), "amb_e": 0.84, "expo": 0.74,
	"zenith": Color(0.09, 0.27, 0.63), "middle": Color(0.40, 0.60, 0.88), "streak": Color(1.0, 0.92, 0.86), "streaks": 0.35,
	"haze": Color(0.48, 0.60, 0.87), "dens": 0.00009, "far": Color(0.90, 0.80, 0.80), "halo": 0.6, "glow": Color(1.0, 0.82, 0.68),
	"cloud": Color(0.98, 0.965, 0.95), "cloud_low": Color(0.56, 0.66, 0.90), "snow_sun": Color(0.945, 0.945, 0.945), "snow_cool": Color(0.84, 0.895, 0.97),
	"lo": Color(0.02, 0.025, 0.06), "hi": Color(1.0, 0.99, 0.96), "sat": 1.12, "map": 1, "sea": 0.97}]
const CLOUD_TOP := 1290.0

static func sun_dir(i: int) -> Vector3:
	var a := deg_to_rad(M[i].az); var e := deg_to_rad(M[i].el)
	return Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e))

static func _v(c: Color, w: float) -> Vector4:
	var l := c.srgb_to_linear(); return Vector4(l.r, l.g, l.b, w)
static func _v3(c: Color) -> Vector3:
	var l := c.srgb_to_linear(); return Vector3(l.r, l.g, l.b)

## la mer de nuages s'efface quand on descend vers elle
static func sea(i: int, y: float) -> void:
	if M[i].has("sea"): RenderingServer.global_shader_parameter_set("g_cloud_low", _v(M[i].cloud_low, M[i].sea * smoothstep(CLOUD_TOP + 125.0, CLOUD_TOP + 260.0, y)))

static func apply(i: int, env: Environment, sky: ShaderMaterial, sun: DirectionalLight3D, terrain_mats: Array, tracks: Material, cloud: ShaderMaterial = null) -> void:
	var m: Dictionary = M[i]; var d := sun_dir(i); var rs := RenderingServer
	rs.global_shader_parameter_set("g_sun", d)
	rs.global_shader_parameter_set("g_haze", _v(m.haze, m.dens)); rs.global_shader_parameter_set("g_far", _v(m.far, m.halo))
	rs.global_shader_parameter_set("g_glow", _v3(m.glow))
	rs.global_shader_parameter_set("g_cloud", _v(m.cloud, CLOUD_TOP)); rs.global_shader_parameter_set("g_cloud_low", _v(m.cloud_low, m.get("sea", 0.0)))
	var k: int = m.get("map", i); rs.global_shader_parameter_set("g_mood", Vector3(k == 0, k == 1, k == 2))      # soleil précalculé utilisé
	sky.set_shader_parameter("zenith", _v3(m.zenith)); sky.set_shader_parameter("middle", _v3(m.middle)); sky.set_shader_parameter("streak", _v3(m.streak)); sky.set_shader_parameter("streaks", m.streaks)
	sun.light_color = m.sun; sun.light_energy = m.power; sun.look_at_from_position(Vector3.ZERO, -d, Vector3.UP)
	env.ambient_light_color = m.amb; env.ambient_light_energy = m.amb_e; env.tonemap_exposure = m.expo; env.adjustment_saturation = m.sat
	env.fog_light_color = m.haze; env.fog_density = m.dens
	# étalonnage : ombres légèrement bleutées, hautes lumières crémeuses, jamais de blanc pur
	var g := Gradient.new(); g.set_color(0, m.lo); g.set_color(1, m.hi)
	var gt := GradientTexture1D.new(); gt.gradient = g; gt.width = 256; env.adjustment_color_correction = gt
	for t in terrain_mats: t.set_shader_parameter("snow_sun", m.snow_sun); t.set_shader_parameter("snow_cool", m.snow_cool)
	(tracks as ShaderMaterial).set_shader_parameter("sun_dir", d)
	if cloud:      # la poudre en l'air prend la lumière du moment
		var w := Vector3.ONE.lerp(_v3(m.sun), 0.28); var b := _v3(m.amb); cloud.set_shader_parameter("lit_top", w * 2.55 + b * 0.35); cloud.set_shader_parameter("lit_low", w * 1.35 + b * 0.5)
