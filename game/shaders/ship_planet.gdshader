// 窗外的行星：海、陆地、云，向阳面亮、背阳面暗，边缘一圈蓝色大气。颜色都能从外面改。
shader_type spatial;
render_mode unshaded, fog_disabled;

uniform vec3 sun_dir = vec3(0.7, 0.35, 0.3);
uniform vec3 ocean_a : source_color = vec3(0.02, 0.10, 0.32);
uniform vec3 ocean_b : source_color = vec3(0.06, 0.32, 0.62);
uniform vec3 land_a : source_color = vec3(0.22, 0.38, 0.16);
uniform vec3 land_b : source_color = vec3(0.62, 0.55, 0.38);
uniform vec3 air : source_color = vec3(0.35, 0.62, 1.0);
uniform float clouds = 0.85;
uniform float day = 1.0;                     // 0：转到背阳面，只剩夜面和城市灯光
uniform float town_lights = 1.0;             // 夜面的城市灯光（外星球的卫星、土星不要）
uniform float banded = 0.0;                  // 1：气态巨行星（土星那种一条条的带子），用 land_a / land_b 两种颜色
uniform float veil = 0.0;                    // 隔着浓雾看过去（泰坦）：蒙上一层雾的颜色
uniform vec3 veil_color : source_color = vec3(0.85, 0.63, 0.38);

varying vec3 n_obj;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 6; i++) {
		s += a * noise(p);
		p *= 2.05;
		a *= 0.5;
	}
	return s;
}

void vertex() {
	n_obj = NORMAL;
}

void fragment() {
	vec3 n = normalize(n_obj);
	float land = smoothstep(0.50, 0.54, fbm(n * 2.6));
	vec3 col = mix(mix(ocean_a, ocean_b, fbm(n * 7.0)), mix(land_a, land_b, fbm(n * 5.0 + 2.0)), land);
	float cl = smoothstep(0.48, 0.72, fbm(n * 4.0 + vec3(10.0, 0.0, 3.0) + fbm(n * 9.0) * 0.6));
	col = mix(col, vec3(0.96), cl * clouds);
	float stripes = 0.5 + 0.5 * sin(n.y * 26.0 + fbm(n * 3.0) * 2.5);
	col = mix(col, mix(land_a, land_b, stripes), banded);
	vec3 wn = normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float lit = smoothstep(-0.15, 0.6, dot(wn, normalize(sun_dir))) * day;
	float rim = pow(1.0 - clamp(dot(wn, v), 0.0, 1.0), 2.5);
	float town = land * smoothstep(0.62, 0.7, fbm(n * 22.0)) * (1.0 - cl) * (1.0 - lit);      // 夜面陆地上星星点点的灯
	vec3 c = col * (0.03 + lit * 1.05) + air * rim * (0.08 + lit) * 1.2 + vec3(1.0, 0.75, 0.4) * town * 0.9 * town_lights;
	ALBEDO = mix(c, veil_color, veil);
}
