// 战舰外壳：按世界坐标分成一块块面板，板缝深一点，每块深浅略有不同，少数几块是点缀色。颜色由主题的 hull / hull_dark / accent 槽给。
shader_type spatial;
render_mode cull_disabled;

uniform vec3 color : source_color = vec3(0.87, 0.89, 0.92);
uniform vec3 seam : source_color = vec3(0.44, 0.48, 0.53);
uniform vec3 accent : source_color = vec3(0.25, 0.62, 0.96);
uniform float panel = 1.6;
uniform float accent_amount = 0.025;
uniform float rough = 0.58;
uniform float metal = 0.35;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float h(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 n = abs(wn);
	vec2 uv = n.y > 0.6 ? wp.xz : (n.x > n.z ? wp.zy : wp.xy);
	vec2 g = uv / vec2(panel, panel * 0.55);
	g.x += floor(g.y) * 0.5;                 // 一行一行错开，像铺板
	vec2 id = floor(g);
	vec2 f = fract(g);
	float e = min(min(f.x, 1.0 - f.x) * panel, min(f.y, 1.0 - f.y) * panel * 0.55);
	float line = 1.0 - smoothstep(0.0, 0.025, e);
	float r = h(id);
	vec3 c = color * (0.94 + 0.09 * r);
	if (r > 1.0 - accent_amount) {
		c = mix(color, accent, 0.6);           // 点缀色淡一点，别像积木
	}
	ALBEDO = mix(c, seam, line * 0.75);
	ROUGHNESS = rough + line * 0.2;
	METALLIC = metal;
}
