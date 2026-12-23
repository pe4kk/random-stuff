// limites du terrain de près (scripts/main.gd, tools/stitch.py)
const vec2 CORE_AT = vec2(2048.0, 2048.0);
const float core_half = 4096.0;
vec2 core_uv(vec2 p) { return (p - CORE_AT) / (2.0 * core_half) + 0.5; }
