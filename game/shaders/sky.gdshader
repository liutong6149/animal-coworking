shader_type sky;
uniform vec3 top : source_color = vec3(0.25, 0.5, 0.9);
uniform vec3 horizon : source_color = vec3(0.8, 0.9, 1.0);
uniform vec3 cloud : source_color = vec3(1.0);
uniform float cloud_amount = 0.5;
uniform float stars = 0.0;
uniform float energy = 1.0;
// 用整数散列：sin 散列在格子交界处会算出不同的值，云边会裂成碎片
float h2(vec2 p) { uvec2 q = uvec2(ivec2(p) + 32768); uint n = q.x * 1597334677u ^ q.y * 3812015801u; n = (n ^ (n >> 15u)) * 2246822519u; n ^= n >> 13u; return float(n & 0xffffffu) / 16777215.0; }
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f); return mix(mix(h2(i), h2(i+vec2(1,0)), f.x), mix(h2(i+vec2(0,1)), h2(i+vec2(1,1)), f.x), f.y); }
float fbm(vec2 p) { float a = 0.5, s = 0.0; for (int i = 0; i < 5; i++) { s += a * n2(p); p = p * 2.03 + 7.1; a *= 0.5; } return s; }
void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec3 c = mix(horizon, top, pow(y, 0.55));
	if (EYEDIR.y > 0.01) {
		vec2 u = EYEDIR.xz / (EYEDIR.y + 0.12) * 1.3;
		float d = smoothstep(1.0 - cloud_amount, 1.25 - cloud_amount, fbm(u + 3.0) * 1.35);
		vec3 lit = cloud * mix(1.55, 1.15, smoothstep(0.35, 1.0, d) * (1.0 - y));      // 边缘亮、厚处稍暗
		c = mix(c, lit, d * smoothstep(0.02, 0.18, EYEDIR.y) * 0.9);
		vec2 g = floor(EYEDIR.xz / (EYEDIR.y + 0.5) * 220.0);
		c += stars * step(0.9975, h2(g)) * (1.0 - d);
	}
	COLOR = c * energy;
}
