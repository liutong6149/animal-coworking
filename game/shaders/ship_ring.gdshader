// 带环行星的环（泰坦天上的土星）：一圈圈深浅不一的环带，半透明；veil 是隔着浓雾看过去蒙上的一层颜色
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, blend_mix, depth_draw_never;

uniform vec3 tint : source_color = vec3(0.91, 0.82, 0.66);
uniform vec3 tint2 : source_color = vec3(0.61, 0.5, 0.38);
uniform float veil = 0.0;
uniform vec3 veil_color : source_color = vec3(0.85, 0.63, 0.38);

float hash(float x) {
	return fract(sin(x * 127.1) * 43758.5453);
}

void fragment() {
	float t = UV.x;
	float band = 0.5 + 0.5 * sin(t * 90.0) * 0.4 + 0.3 * (hash(floor(t * 40.0)) - 0.5);
	float gap = smoothstep(0.58, 0.6, t) * (1.0 - smoothstep(0.64, 0.66, t));      // 中间一道缝
	float a = (0.25 + 0.55 * band) * (1.0 - gap * 0.85) * smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.95, 1.0, t));
	vec3 c = mix(tint2, tint, band);
	ALBEDO = mix(c, veil_color, veil);
	ALPHA = a * (1.0 - veil * 0.4);
}
