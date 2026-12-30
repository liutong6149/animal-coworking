shader_type spatial;
// 所有家具和房间共用。kind: 0 纯色 1 木纹 2 织物 3 地毯 4 墙面 5 叶子 6 发光
uniform int kind = 0;
uniform vec3 color : source_color = vec3(0.8);
uniform vec3 color2 : source_color = vec3(0.7);
uniform float rough = 0.6;
uniform float metal = 0.0;
uniform float energy = 0.0;
uniform float outside = 0.0;            // 摆在户外的：会淋湿、会积雪
global uniform float snow;
global uniform float wet;
varying float upward;
varying vec3 op;
varying vec3 on;
float h3(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float vn(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { op = VERTEX; on = NORMAL; upward = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y; }
void fragment() {
	vec3 c = color; float r = rough;
	float px = length(fwidth(op));
	if (kind == 1) {
		float warp = vn(op * vec3(1.6, 9.0, 9.0)) * 1.6;
		float ring = vn(vec3(op.x * 1.2, op.y * 26.0, op.z * 26.0) + warp);
		float fine = vn(vec3(op.x * 14.0, op.y * 420.0, op.z * 420.0)) - 0.5;
		c = mix(color, color2, smoothstep(0.25, 0.85, ring) * 0.75) * (1.0 + fine * 0.10 * smoothstep(0.004, 0.0008, px));
		r = rough + (ring - 0.5) * 0.10;
	} else if (kind == 2) {
		vec2 u = abs(on.y) > 0.6 ? op.xz : (abs(on.x) > 0.6 ? op.zy : op.xy);
		float w = sin(u.x * 1500.0) * sin(u.y * 1500.0);
		float k = smoothstep(0.0035, 0.0006, px);
		c = mix(color, color2, 0.35 * vn(op * 60.0) + 0.25 * w * k);
	} else if (kind == 3) {
		float n = vn(op * vec3(330.0, 330.0, 330.0)), m = vn(op * 45.0);
		float stripe = smoothstep(0.35, 0.65, abs(fract(op.x * 1.6667) - 0.5) * 2.0);
		c = mix(color, color2, clamp(stripe * 0.30 + (n - 0.5) * 0.7 * smoothstep(0.008, 0.001, px) + (m - 0.5) * 0.3, 0.0, 1.0));
	} else if (kind == 4) {
		c = color * (0.985 + 0.03 * vn(op * 90.0));
	} else if (kind == 5) {
		c = mix(color, color2, vn(op * vec3(40.0)));
		BACKLIGHT = c * 0.35;
	}
	else if (kind == 8) {          // 外墙的横木板
		vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz; float u = w.x + w.z;
		float b = floor(w.y / 0.145), f = fract(w.y / 0.145), n = h3(vec3(b, floor(u / 2.4 + b * 0.37), 3.0));
		float g = vn(vec3(u * 1.5 + n * 40.0, w.y * 26.0, 1.0)) * 0.6 + vn(vec3(u * 9.0, w.y * 160.0, 2.0)) * 0.4 * smoothstep(0.006, 0.001, px);
		c = mix(color, color2, clamp(n * 0.55 + (g - 0.35) * 0.7, 0.0, 1.0));
		c *= mix(0.82, mix(0.45, 1.0, smoothstep(0.0, 0.09, f) * smoothstep(1.0, 0.985, f)), smoothstep(0.03, 0.006, px));
		c *= 0.80;
	}
	else if (kind == 7) {
		vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float n = vn(w * vec3(0.35)) * 0.6 + vn(w * vec3(1.7)) * 0.4;
		c = mix(color, color2, smoothstep(0.25, 0.8, n)) * (0.94 + 0.12 * vn(w * 14.0));
	}
	if (outside > 0.0) {
		c *= mix(1.0, 0.75, wet * outside); r = mix(r, min(r, 0.35), wet * outside);
		c = mix(c, vec3(0.80, 0.86, 0.95), snow * outside * smoothstep(0.35, 0.65, upward));
	}
	ALBEDO = c; ROUGHNESS = clamp(r, 0.04, 1.0); METALLIC = metal;
	EMISSION = color * energy;
}
