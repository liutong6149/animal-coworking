shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
// 树叶、草：顶点色 R 明暗，G 每片叶子的随机数；每棵树色调略有不同，随风轻摆
uniform vec3 color : source_color = vec3(0.6, 0.85, 0.4);
uniform vec3 color2 : source_color = vec3(0.25, 0.55, 0.3);
uniform float rough = 0.9;
uniform float metal = 0.0;
uniform float wind = 1.0;
uniform float vary = 0.35;             // 每片叶子颜色差多少
uniform vec3 color3 : source_color = vec3(1.0, 0.0, 1.0);
uniform float mixup = 0.0;             // 有多少棵偏向 color3
uniform float clumps = 0.0;            // 远树没有叶片，用斑驳的明暗代替
uniform float gain = 1.0;
global uniform float snow;
global uniform float wet;
global uniform float night;
varying float tint;
varying vec3 w;
float h3(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float vn(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	tint = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float s = sin(TIME * 1.3 + o.x * 0.5 + o.z * 0.3) + 0.5 * sin(TIME * 2.9 + VERTEX.x * 3.0 + COLOR.g * 6.0);
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += s * 0.012 * wind * VERTEX.y;
	VERTEX.z += s * 0.007 * wind * VERTEX.y;
}
void fragment() {
	float k = clamp(COLOR.r + (COLOR.g - 0.5) * vary, 0.0, 1.0);
	if (clumps > 0.0) k = clamp(k + (vn(w * 1.5) * 0.55 + vn(w * 4.3) * 0.45 - 0.55) * 1.5 * clumps, 0.0, 1.0);
	vec3 c = mix(color2, mix(color, color3, mixup * smoothstep(0.35, 0.95, fract(tint * 7.3))), k);
	c *= mix(vec3(0.90, 0.97, 0.92), vec3(1.10, 1.03, 0.86), tint);
	c *= mix(1.0, 0.80, wet);
	c = mix(c, vec3(0.80, 0.86, 0.95), snow * smoothstep(0.50, 0.80, COLOR.r * 0.8 + COLOR.g * 0.35));
	c *= gain;
	c = mix(c, vec3(dot(c, vec3(0.3, 0.6, 0.1))) * vec3(0.60, 0.80, 1.15), night * 0.62);
	ALBEDO = c; ROUGHNESS = rough; METALLIC = metal;
	BACKLIGHT = c * 0.45;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
