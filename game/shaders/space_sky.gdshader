// 星际战舰的天空：深空底色、两层星星、一条淡淡的星云带。颜色都能从外面改。
// 星云是柔的，放在半分辨率那一遍里算（AT_HALF_RES_PASS），星星在全分辨率那一遍里画、保持锐利：
// 2560×1440 透过窗户看天时，星云那几层噪声只算四分之一的像素（2026-12-28 性能检查）。照进屋里的环境光（AT_CUBEMAP_PASS）照旧全算
shader_type sky;
render_mode use_half_res_pass;

uniform vec3 deep : source_color = vec3(0.004, 0.006, 0.016);
uniform vec3 nebula_a : source_color = vec3(0.30, 0.14, 0.52);
uniform vec3 nebula_b : source_color = vec3(0.06, 0.38, 0.50);
uniform vec3 band_dir = vec3(0.35, 0.45, -0.82);
uniform float nebula = 0.55;
uniform float star_gain = 1.6;
uniform float warp = 0.0;                    // 跃迁：星星沿船头方向拉成光线，船头前面一团蓝光
uniform vec3 ahead = vec3(0.0, 0.0, -1.0);
// 大星云（只在“星云”天气里开，glory = 1；别的天气是 0，只剩上面那一条淡淡的星云带）：
// 几层颜色的气团（glory_a 紫红、glory_b 青蓝、glory_c 亮芯的暖橙粉），扭来扭去的丝缕，暗的尘带，亮芯超过 1 让辉光吃到，星云里星星更多更亮。
// 在地平线附近几个方向各有一大团（lobe_*），头顶一团（天窗看得见），别处飘着丝。颜色在天气文件里改。
uniform float glory = 0.0;
uniform vec3 glory_a : source_color = vec3(0.62, 0.10, 0.72);
uniform vec3 glory_b : source_color = vec3(0.05, 0.55, 0.85);
uniform vec3 glory_c : source_color = vec3(1.00, 0.55, 0.40);
uniform vec3 lobe_a = vec3(0.70, 0.20, -0.68);      // 东北
uniform vec3 lobe_b = vec3(-0.75, 0.28, 0.55);      // 西南
uniform vec3 lobe_c = vec3(0.55, 0.05, 0.80);       // 东南
uniform vec3 lobe_d = vec3(-0.70, 0.12, -0.55);     // 西北（小一点）
uniform vec3 lobe_up = vec3(0.10, 1.0, 0.15);       // 头顶（舰桥天窗）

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
	for (int i = 0; i < 5; i++) {
		s += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return s;
}

float fbm4(vec3 p) {                       // 少一层，大星云用（天空每个像素都要算，省一点）
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * noise(p);
		p *= 2.07;
		a *= 0.5;
	}
	return s;
}

float lobe(vec3 d, vec3 c, float k) {
	return exp(-(1.0 - dot(d, normalize(c))) * k);
}

// 大星云：返回颜色（可以超过 1），dust 给出尘带有多暗（星星也跟着暗），dens 是气有多浓（星星跟着多）
vec3 grand(vec3 d, out float dust, out float dens) {
	vec3 q = d * 2.2;
	vec3 w = vec3(fbm4(q + vec3(1.7, 9.2, 3.1)), fbm4(q + vec3(8.3, 2.8, 5.5)), fbm4(q + vec3(4.4, 6.1, 0.7)));   // 扭一扭：丝缕
	float gas = fbm4(q * 1.3 + w * 2.6);
	float hue = fbm4(q * 0.9 + w * 1.4 + vec3(5.0));
	float big = lobe(d, lobe_a, 3.0) + lobe(d, lobe_b, 3.2) + lobe(d, lobe_c, 3.6) + lobe(d, lobe_d, 5.0) * 0.7 + lobe(d, lobe_up, 4.0) * 0.9;
	big += smoothstep(0.45, 0.75, fbm4(d * 1.3 + vec3(11.0))) * 0.55;               // 别处随机飘着的丝
	big *= 1.0 - 0.35 * smoothstep(0.55, 0.95, -d.y);                              // 脚底下淡一点（窗外主要往平处看）
	dens = clamp(smoothstep(0.30, 0.78, gas) * big * 1.15, 0.0, 1.6);
	dust = smoothstep(0.47, 0.66, fbm4(q * 2.4 + w * 1.8 + vec3(2.0))) * smoothstep(0.05, 0.5, dens);
	float core = pow(clamp(dens * smoothstep(0.55, 0.85, gas), 0.0, 1.0), 2.2);
	vec3 col = mix(glory_a, glory_b, smoothstep(0.35, 0.65, hue));                 // 紫红和青蓝分层
	col = mix(col, glory_a * 1.3 + glory_b * 0.2, smoothstep(0.62, 0.8, hue) * 0.5);
	col = mix(col, glory_c * 0.9, smoothstep(0.34, 0.18, hue) * 0.55);              // 有的地方飘着暖橙粉的丝
	col *= dens;
	col += glory_c * core * 2.4 + vec3(1.0, 0.92, 0.85) * pow(core, 3.0) * 1.6;      // 亮芯：暖橙粉，最亮处发白
	return col * (1.0 - dust * 0.85);
}

float stars(vec3 d, float scale, float keep) {
	vec3 p = d * scale;
	vec3 i = floor(p);
	vec3 f = fract(p) - 0.5;
	float h = hash(i);
	if (h < keep) {
		return 0.0;
	}
	vec3 off = vec3(hash(i + 1.7), hash(i + 3.1), hash(i + 5.3)) - 0.5;
	float r = length(f - off * 0.5);
	return smoothstep(0.16, 0.0, r) * (0.35 + 0.65 * (h - keep) / (1.0 - keep));
}

void sky() {
	vec3 d = EYEDIR;
	vec3 neb = vec3(0.0);
	float dust = 0.0;
	float dens = 0.0;
	if (AT_HALF_RES_PASS || AT_CUBEMAP_PASS) {                 // 星云（贵的几层噪声）只在这两遍里算
		float n = fbm(d * 2.4 + vec3(3.0));
		float along = dot(d, normalize(band_dir));
		float band = exp(-pow(along * 2.0, 2.0));
		neb = mix(nebula_a, nebula_b, fbm(d * 4.0 + 7.0)) * smoothstep(0.42, 0.85, n) * band * nebula;
		if (glory > 0.001) {
			vec3 g = grand(d, dust, dens) * nebula * glory;
			if (AT_CUBEMAP_PASS) {
				g *= 0.3;                                       // 照进屋里的环境光少算一些，免得满屋紫红
			}
			neb = mix(neb, g, glory);
		}
	}
	if (AT_HALF_RES_PASS) {
		COLOR = neb;
		ALPHA = dens * (1.0 - dust);                        // 星云多浓（尘带算淡的），全分辨率那遍拿来加星星
	} else {
	if (!AT_CUBEMAP_PASS) {
		neb = HALF_RES_COLOR.rgb;
		dens = HALF_RES_COLOR.a;
	}
	vec3 f = normalize(ahead);
	vec3 q = normalize(d - f * dot(d, f) * warp * 0.94);      // 沿船头方向压扁：星星变成一道道光
	float s = stars(q, 150.0, 0.90) * 1.4 + stars(q, 380.0, 0.94) * 0.8 + stars(q, 60.0, 0.985) * 2.5;
	s += glory * dens * (stars(q, 520.0, 0.90) * 1.2 + stars(q, 240.0, 0.95) * 1.6);   // 星云里星星多一些
	s *= (1.0 + glory * dens * 1.2) * (1.0 - dust * 0.7);
	vec3 tint = mix(vec3(1.0, 0.86, 0.72), vec3(0.75, 0.85, 1.0), hash(floor(d * 150.0)));
	float front = max(dot(d, f), 0.0);
	vec3 tunnel = vec3(0.35, 0.6, 1.0) * warp * (pow(front, 24.0) * 1.5 + pow(abs(dot(d, f)), 3.0) * 0.12);
	COLOR = deep + neb + s * star_gain * (1.0 + warp) * tint + tunnel;
	}
}
