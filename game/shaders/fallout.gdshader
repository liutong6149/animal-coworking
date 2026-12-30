shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// 雨和雪。只在镜头周围一圈，出了圈从另一边补上；屋顶下面不下
uniform sampler2D roof : filter_nearest, repeat_disable, hint_default_black;
uniform vec4 area = vec4(0.0, 0.0, 1.0, 1.0);      // 屋顶图覆盖的范围：x z 宽 深
uniform bool flake = false;
uniform vec3 box = vec3(24.0, 8.0, 24.0);
uniform vec3 tint = vec3(0.8, 0.88, 1.0);
uniform float alpha = 0.35;
uniform vec2 wind = vec2(0.6, 0.2);
uniform float speed = 1.0;     // 雨落得多快（1 是地球上的雨；泰坦的甲烷雨约 0.2：大气厚、重力小）
uniform float size = 1.0;      // 雨点多粗（泰坦的雨点更大）
varying float fade;
void vertex() {
	vec4 r = INSTANCE_CUSTOM;
	float fall = flake ? 0.75 + r.w * 0.6 : (8.5 + r.w * 2.5) * speed;
	vec3 p = r.xyz * box; p.y -= TIME * fall; p.xz += wind * TIME;
	if (flake) { p.x += sin(TIME * 0.8 + r.x * 50.0) * 0.30; p.z += cos(TIME * 0.65 + r.z * 50.0) * 0.30; }
	vec3 cam = CAMERA_POSITION_WORLD;
	p = mod(p - cam + box * 0.5, box) - box * 0.5 + cam;
	vec2 u = (p.xz - area.xy) / area.zw;
	bool dry = p.y < 3.3 && u.x > 0.0 && u.x < 1.0 && u.y > 0.0 && u.y < 1.0 && textureLod(roof, u, 0.0).r > 0.5;
	vec3 to = normalize(cam - p), up = flake ? normalize(cross(to, vec3(to.z, 0.0, -to.x)) + vec3(0.0001)) : normalize(vec3(-wind.x, fall, -wind.y));
	vec3 side = normalize(cross(up, to));
	float s = flake ? 0.013 + 0.017 * r.w : 1.0;
	float streak = (0.18 + 0.12 * r.w) * mix(0.35, 1.0, clamp(speed, 0.0, 1.0)) * size;      // 落得慢，拖影就短
	vec3 v = p + (flake ? side * VERTEX.x * s + up * VERTEX.y * s : side * VERTEX.x * 0.0055 * size + up * VERTEX.y * streak);
	float d = distance(p, cam);
	fade = smoothstep(box.x * 0.5, box.x * 0.35, d) * smoothstep(0.5, 1.5, d);
	POSITION = dry ? vec4(2.0, 2.0, 2.0, 1.0) : PROJECTION_MATRIX * VIEW_MATRIX * vec4(v, 1.0);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float a = flake ? smoothstep(1.0, 0.35, length(q)) : (1.0 - abs(q.x)) * smoothstep(1.0, 0.2, abs(q.y));
	ALBEDO = tint; ALPHA = a * alpha * fade;
}
