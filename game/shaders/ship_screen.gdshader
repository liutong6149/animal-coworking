// 预览用的屏幕画面：mode 0 是舰桥主屏（星空、行星弧、瞄准框），1 是控制台界面（条形、刻度、雷达圈）。
shader_type spatial;
render_mode unshaded;

uniform int mode = 1;
uniform float seed = 0.0;
uniform vec3 tint : source_color = vec3(0.35, 0.85, 1.0);
uniform float gain = 1.6;

float h1(float x) {
	return fract(sin(x * 91.17 + seed * 13.3) * 43758.5453);
}

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233)) + seed) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	vec3 col;
	if (mode == 0) {
		col = vec3(0.004, 0.008, 0.02);
		vec2 g = floor(uv * vec2(260.0, 90.0));
		float s = step(0.992, h2(g));
		col += vec3(s) * 0.9;
		vec2 c = vec2(0.62, 1.9);
		float r = length((uv - c) * vec2(2.8, 1.0));
		float body = smoothstep(1.405, 1.395, r);
		float bands = 0.5 + 0.5 * sin(uv.x * 22.0 + uv.y * 9.0 + sin(uv.x * 40.0) * 0.6);
		col = mix(col, mix(vec3(0.04, 0.2, 0.5), vec3(0.85, 0.9, 0.95), bands * 0.55), body);
		col += vec3(0.3, 0.6, 1.0) * smoothstep(0.06, 0.0, abs(r - 1.405)) * 0.9;
		vec2 q = abs(uv - vec2(0.5, 0.45));
		float box = step(q.x, 0.08) * step(q.y, 0.14) * (1.0 - step(q.x, 0.074) * step(q.y, 0.13));
		col += tint * box * 0.8;
		col += tint * 0.35 * step(0.996, fract(uv.y * 6.0)) * step(uv.x, 0.12);
		col += tint * 0.35 * step(0.996, fract(uv.y * 6.0)) * step(0.88, uv.x);
	} else {
		col = vec3(0.015, 0.04, 0.07);
		float grid = step(0.985, fract(uv.x * 14.0)) + step(0.975, fract(uv.y * 8.0));
		col += tint * grid * 0.08;
		if (uv.x < 0.55) {
			float row = floor(uv.y * 9.0);
			float len = 0.15 + h1(row) * 0.75;
			float bar = step(0.25, fract(uv.y * 9.0)) * step(fract(uv.y * 9.0), 0.75) * step(0.06, uv.x) * step(uv.x, 0.06 + len * 0.45);
			col += mix(tint, vec3(1.0, 0.7, 0.3), step(0.8, h1(row + 3.0))) * bar * 0.85;
		} else {
			vec2 p = (uv - vec2(0.78, 0.5)) * vec2(1.6, 1.0);
			float r = length(p);
			col += tint * smoothstep(0.012, 0.0, abs(r - 0.36)) * 0.8;
			col += tint * smoothstep(0.012, 0.0, abs(r - 0.22)) * 0.5;
			float a = atan(p.y, p.x);
			col += tint * smoothstep(0.35, 0.0, abs(fract((a + seed) / 6.2832) - 0.15)) * step(r, 0.36) * 0.35;
			col += vec3(1.0, 0.75, 0.35) * smoothstep(0.03, 0.0, length(p - vec2(0.12 + h1(7.0) * 0.1, -0.1))) * 1.2;
		}
	}
	ALBEDO = col * gain;
}
