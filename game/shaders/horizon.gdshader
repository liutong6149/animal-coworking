shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// 远山和小镇的剪影：不受光，只按雾的颜色变淡。顶点色 R 从脚到顶，G 层的远近，B 是不是房子
uniform vec3 color : source_color = vec3(0.25, 0.42, 0.45);
uniform vec3 color2 : source_color = vec3(0.45, 0.60, 0.70);
uniform float rough = 1.0;
uniform float metal = 0.0;
uniform vec3 haze : source_color = vec3(0.8, 0.9, 1.0);
uniform float light = 1.0;
uniform float town = 0.0;
global uniform float snow;
global uniform float mist;
varying vec3 w;
float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y); }
void vertex() { w = VERTEX; }
void fragment() {
	vec3 c = mix(color, color2, COLOR.g);
	float n = n2(UV * vec2(0.35, 0.9)) * 0.6 + n2(UV * vec2(1.3, 2.6)) * 0.4;
	c *= mix(1.0, 0.82 + 0.36 * n, 1.0 - COLOR.b);
	float cap = max(snow * 0.8, UV2.x) * smoothstep(0.45, 0.75, COLOR.r + (n - 0.5) * 0.5);
	c = mix(c, vec3(0.90, 0.94, 1.0), cap * (1.0 - COLOR.b)) * light;
	float far = clamp(0.30 + 0.50 * COLOR.g + mist * 0.45 + (1.0 - COLOR.r) * mix(0.55, 0.25, COLOR.b), 0.0, 1.0);
	c = mix(c, haze, far);
	vec2 cell = floor(UV * vec2(1.1, 1.0)); vec2 f = fract(UV * vec2(1.1, 1.0));
	float lit = COLOR.b * step(0.55, h2(cell)) * step(0.25, f.x) * step(f.x, 0.75) * step(0.30, f.y) * step(f.y, 0.75);
	c += vec3(1.0, 0.72, 0.38) * lit * town * (1.0 - mist * 0.6);
	ALBEDO = c;
}
