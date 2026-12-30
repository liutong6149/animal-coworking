shader_type spatial;
render_mode cull_disabled;
// 瀑布：一条条往下跑的白水
uniform vec3 color : source_color = vec3(0.80, 0.92, 0.95);
uniform vec3 color2 : source_color = vec3(0.30, 0.55, 0.60);
uniform float rough = 0.25;
uniform float metal = 0.0;
float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y); }
void vertex() { VERTEX.z += 0.02 * sin(TIME * 7.0 + UV.y * 9.0 + UV.x * 5.0) * UV.y; }
void fragment() {
	float y = UV.y * 1.0 - TIME * 2.1;
	float s = n2(vec2(UV.x * 17.0, y * 1.1)) * 0.6 + n2(vec2(UV.x * 38.0, y * 2.3 + 7.0)) * 0.4;
	float k = clamp(smoothstep(0.30, 0.75, s) + smoothstep(2.2, 3.3, UV.y) * 0.5, 0.0, 1.0);
	ALBEDO = mix(color2, color, k); ROUGHNESS = rough;
	ALPHA = clamp((0.62 + 0.38 * k) * smoothstep(0.0, 0.10, UV.x + (s - 0.5) * 0.15) * smoothstep(1.0, 0.90, UV.x - (s - 0.5) * 0.15), 0.0, 1.0);
	BACKLIGHT = vec3(0.2);
}
