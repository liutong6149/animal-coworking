shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// 外墙的窗玻璃：平时几乎看不见；下雨时有水珠往下滑
uniform vec3 color : source_color = vec3(0.85, 0.93, 0.97);
global uniform float rain;
varying vec3 w;
varying vec3 wn;
float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
// 返回 (亮边, 遮住多少)
vec2 drop(vec2 p, float scale, float slide, float keep) {
	p *= scale; float col = floor(p.x); p.y += TIME * slide * (0.4 + h2(vec2(col, 3.0))) + h2(vec2(col, 1.0)) * 9.0;
	vec2 i = floor(p * vec2(1.0, 0.7)), f = fract(p * vec2(1.0, 0.7)) - 0.5; float r = h2(i + 0.5);
	if (r > keep) return vec2(0.0);
	vec2 q = f - (vec2(h2(i + 5.0), h2(i + 8.0)) - 0.5) * 0.5; q.y *= 1.0 + 0.6 * step(0.0, q.y) * step(0.01, slide);
	float s = 0.10 + 0.16 * h2(i + 2.0), d = length(q) / s;
	float in_ = smoothstep(1.0, 0.85, d);
	return vec2(in_ * smoothstep(0.1, 0.9, dot(q / s, normalize(vec2(-0.4, -0.8))) + 0.3), in_);
}
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize(mat3(MODEL_MATRIX) * NORMAL); }
void fragment() {
	ALBEDO = color * 0.12; ALPHA = 0.05; ROUGHNESS = 0.05; SPECULAR = 0.5;
	if (rain > 0.01) {
		vec2 u = vec2(abs(wn.z) > 0.5 ? w.x : w.z, w.y);
		vec2 a = drop(u, 9.0, 0.35, 0.35 * rain), b = drop(u + 3.7, 26.0, 0.0, 0.30 * rain), c = drop(u + 8.1, 52.0, 0.0, 0.28 * rain);
		vec2 k = max(a, max(b, c * 0.8));
		ALBEDO = mix(color * 0.25, vec3(1.0), k.x); ALPHA = clamp(0.05 + k.y * 0.20 + k.x * 0.55, 0.0, 0.8);
	}
}
