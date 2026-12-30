shader_type spatial;
// 溪水和池塘。UV.x 水深（米），UV2 水流的方向和快慢
uniform vec3 color : source_color = vec3(0.30, 0.55, 0.52);
uniform vec3 color2 : source_color = vec3(0.06, 0.22, 0.26);
uniform float rough = 0.05;
uniform float metal = 0.0;
global uniform float rain;
global uniform float snow;
varying vec3 w;
float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y); }
float waves(vec2 p, vec2 dir, float t) {
	vec2 a = p - dir * t * 1.0, b = p - dir * t * 0.55;
	mat2 m = mat2(dir, vec2(-dir.y, dir.x));
	vec2 s = transpose(m) * a, q = transpose(m) * b;      // 顺着水流拉长
	return n2(s * vec2(1.3, 4.2)) * 0.6 + n2(q * vec2(3.1, 9.0) + 4.0) * 0.4;
}
float rings(vec2 p, float t) {      // 雨点的涟漪
	vec2 i = floor(p), f = fract(p) - 0.5; float r = h2(i); float k = fract(t * 0.9 + r);
	float d = length(f - (vec2(h2(i + 3.0), h2(i + 9.0)) - 0.5) * 0.5) ;
	return sin((d - k * 0.45) * 60.0) * smoothstep(0.05, 0.0, abs(d - k * 0.45)) * (1.0 - k);
}
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 v = UV2; float sp = length(v); vec2 dir = sp > 0.05 ? v / sp : vec2(1.0, 0.0);
	float t = TIME * (0.12 + sp * 1.0), e = 0.05;
	float a = waves(w.xz, dir, t), ax = waves(w.xz + vec2(e, 0.0), dir, t), az = waves(w.xz + vec2(0.0, e), dir, t);
	vec2 g = vec2(ax - a, az - a) / e * (0.045 + 0.05 * sp);
	if (rain > 0.01) { float rr = rings(w.xz * 2.6, TIME) + rings(w.xz * 3.7 + 5.0, TIME * 1.1); g += vec2(dFdx(rr), dFdy(rr)) * 1.2 * rain; }
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-g.x, 1.0, -g.y)), 0.0)).xyz);
	float deep = smoothstep(0.0, 0.75, UV.x);
	vec3 c = mix(color, color2, deep);
	float foam = smoothstep(0.17, 0.02, UV.x + (a - 0.5) * 0.16) * 0.75;
	foam += smoothstep(0.70, 0.86, a) * sp * 0.40;
	c = mix(c, vec3(0.86, 0.94, 0.95), clamp(foam, 0.0, 0.9));
	c = mix(c, vec3(0.78, 0.86, 0.93), snow * smoothstep(0.30, 0.10, UV.x));      // 岸边结一圈薄冰
	ALBEDO = c; ROUGHNESS = mix(rough, 0.6, clamp(foam, 0.0, 1.0)); SPECULAR = 0.6; METALLIC = metal;
}
