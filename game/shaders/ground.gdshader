shader_type spatial;
// 户外的地面和石头。mode 0 地面（顶点色 R 卵石滩），1 石头（朝上的地方长苔）
uniform int mode = 0;
uniform vec3 color : source_color = vec3(0.35, 0.5, 0.2);
uniform vec3 color2 : source_color = vec3(0.2, 0.35, 0.15);
uniform vec3 color3 : source_color = vec3(0.5, 0.47, 0.42);
uniform float rough = 0.95;
uniform float metal = 0.0;
uniform vec4 path = vec4(0.0, 0.0, 0.0, 0.0);      // 门口的小路：x、从 z、到 z、半宽
global uniform float snow;
global uniform float wet;
global uniform float night;
varying vec3 w;
varying vec3 wn;
float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y); }
// 卵石：每格一颗，返回 (离石头中心, 随机数)
vec2 stones(vec2 p) {
	vec2 i = floor(p), f = fract(p); vec2 best = vec2(9.0, 0.0);
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y)); float r = h2(i + g);
		float d = length(g + vec2(r, h2(i + g + 7.7)) * 0.7 + 0.15 - f);
		if (d < best.x) best = vec2(d, r);
	}
	return best;
}
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize(mat3(MODEL_MATRIX) * NORMAL); }
void fragment() {
	float px = length(fwidth(w)); vec3 c; float r = rough;
	float big = n2(w.xz * 0.22), mid = n2(w.xz * 1.3), fine = n2(w.xz * 9.0);
	if (mode == 0) {
		c = mix(color, color2, smoothstep(0.30, 0.75, big * 0.55 + mid * 0.45)) * (0.90 + 0.20 * fine);
		float beach = smoothstep(0.35, 0.65, COLOR.r + (mid - 0.5) * 0.45);
		vec2 s = stones(w.xz * 3.6);
		vec3 st = color3 * (0.72 + 0.55 * s.y) * mix(1.0, smoothstep(0.62, 0.30, s.x) * 0.75 + 0.40, smoothstep(0.06, 0.01, px));
		c = mix(c, st, beach);
		c = mix(c, mix(color3 * 1.12, color3 * 0.92, n2(w.xz * 22.0)), smoothstep(path.w + 0.10, path.w - 0.06, abs(w.x - path.x - 0.5 * sin(w.z * 0.35) * smoothstep(20.0, 30.0, w.z)) + (mid - 0.5) * 0.35) * step(path.y, w.z) * step(w.z, path.z));
	} else {
		float n = n2(w.xz * 3.1 + w.y * 2.3);
		c = color * (0.80 + 0.35 * n2(vec2(w.x + w.z, w.y * 3.0) * 2.4)) * (0.92 + 0.16 * n2(w.xz * 21.0 + w.y * 17.0));
		c = mix(c, color2 * (0.8 + 0.4 * fine), smoothstep(0.55, 0.85, wn.y + (n - 0.5) * 0.7) * 0.85);
	}
	c *= mix(1.0, 0.72, wet); r = mix(r, 0.55, wet * 0.8);
	float sn = snow * smoothstep(0.35 - 0.25 * snow, 0.70, wn.y - 0.42 * (1.0 - snow) + (mid * 0.6 + fine * 0.4 - 0.5) * 0.55);
	if (mode == 0) sn *= 1.0 - 0.55 * smoothstep(0.55, 0.9, COLOR.r);
	c = mix(c, vec3(0.80, 0.86, 0.95) * (0.96 + 0.06 * fine), sn);
	c = mix(c, vec3(dot(c, vec3(0.3, 0.6, 0.1))) * vec3(0.60, 0.80, 1.15), night * 0.62);
	ALBEDO = c * 0.80; ROUGHNESS = r; METALLIC = metal; SPECULAR = 0.3;
}
