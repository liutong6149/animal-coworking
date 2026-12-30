shader_type spatial;
// 小动物皮毛 / 毛衣。顶点色：R 第二毛色，G 粉色，B 深色
uniform vec3 main_color : source_color = vec3(0.9, 0.7, 0.5);
uniform vec3 second : source_color = vec3(1.0);
uniform vec3 pink : source_color = vec3(1.0, 0.65, 0.65);
uniform vec3 dark : source_color = vec3(0.25, 0.18, 0.15);
uniform bool knit = false;
uniform float fuzz = 0.5;
// 花纹：0 没有 1 色块 2 手脚耳尾和脸上深色 3 尾巴和手脚的条纹 4 头颈换色
uniform int pattern = 0;
uniform vec3 pat_a : source_color = vec3(0.3);
uniform vec3 pat_b : source_color = vec3(0.3);
uniform float pat_scale = 8.0;
uniform float cover = 0.4;
uniform float soft = 0.02;              // 色块边缘的软硬
uniform vec3 pat_seed = vec3(0.0);
instance uniform float part = 0.0;      // 0 身体 1 头 2 手脚 3 耳朵 4 尾巴
varying vec3 op;
varying vec3 on;
float h3(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float vn(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float cloud(vec3 p) {                    // 斜着叠两层，圆润，不显出方格
	p = mat3(vec3(0.36, 0.48, -0.80), vec3(-0.80, 0.60, 0.0), vec3(0.48, 0.64, 0.60)) * p;
	return vn(p) * 0.72 + vn(p * 2.03 + 5.3) * 0.28;
}
vec3 markings(vec3 c) {
	vec3 q = op + part * vec3(1.7, 3.1, 2.3) + pat_seed;
	float rag = (vn(op * vec3(260.0, 90.0, 260.0)) - 0.5) * 0.035;      // 毛边
	if (pattern == 1) {
		float th = mix(0.72, 0.34, cover);
		c = mix(c, pat_a, smoothstep(th - soft, th + soft, cloud(q * pat_scale) + rag));
		c = mix(c, pat_b, smoothstep(th + 0.03 - soft, th + 0.03 + soft, cloud(q * pat_scale * 1.1 + 31.7) + rag));
	} else if (pattern == 3) {
		float w = part == 4.0 ? length(op) * 92.0 : part == 2.0 ? op.y * 105.0 : part == 1.0 ? op.y * 120.0 + abs(op.x) * 30.0 : 0.0;
		float amt = part == 4.0 ? 1.0 : part == 2.0 ? 0.55 : part == 1.0 ? smoothstep(0.02, -0.05, op.z) * 0.6 : 0.0;
		c = mix(c, pat_a, smoothstep(0.05, 0.45, sin(w + rag * 14.0)) * amt);
	} else if (pattern == 4) {
		if (part == 1.0 || part == 3.0) c = mix(c, pat_a, smoothstep(0.045, 0.060, op.y + rag * 0.2));
		else if (part == 2.0) c = mix(c, pat_b, smoothstep(-0.115, -0.125, op.y + rag * 0.1) * smoothstep(-0.185, -0.175, op.y));
	}
	return c;
}
float points() {
	if (part == 3.0 || part == 4.0) return 0.94;
	float rag = (vn(op * vec3(260.0, 90.0, 260.0)) - 0.5) * 0.018;
	if (part == 2.0) return smoothstep(-0.05, -0.17, op.y + rag) * 0.94;
	if (part == 1.0) return smoothstep(0.150, 0.070, length(vec2(op.x, (op.y - 0.125) * 1.05)) + rag) * smoothstep(0.02, 0.12, op.z) * 0.88;
	return 0.0;
}
void vertex() { op = VERTEX; on = NORMAL; }
void fragment() {
	vec3 c = main_color; float px = length(fwidth(op));
	if (knit) {
		float a = atan(op.x, op.z) * 26.0, y = op.y * 150.0;
		float v = abs(fract(a / 3.14159) - 0.5) * 2.0;
		float st = 0.5 + 0.5 * sin((y + v * 2.2) * 3.14159);
		c *= mix(1.0, 0.80 + 0.26 * st, smoothstep(0.0045, 0.0012, px));
	} else {
		if (pattern > 0) c = markings(c);
		c = mix(c, second, COLOR.r); if (pattern == 2) c = mix(c, pat_a, points()); c = mix(c, pink, COLOR.g); c = mix(c, dark, COLOR.b);
		float n = vn(op * vec3(520.0, 170.0, 520.0)) * 0.6 + vn(op * vec3(190.0, 70.0, 190.0)) * 0.4;
		c *= mix(1.0, 0.86 + 0.28 * n, smoothstep(0.006, 0.0012, px));
	}
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = clamp(c + f * fuzz * (0.25 + 0.5 * c), 0.0, 1.0);
	ROUGHNESS = 0.95; SPECULAR = 0.15;
	BACKLIGHT = c * 0.12;
}
