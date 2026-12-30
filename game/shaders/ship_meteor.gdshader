shader_type spatial;
// 流星（scenery.gd 的 _streaks，流星雨时用）：沿飞行方向的一条带子，绕自己的长轴转向镜头。
// 前头一颗圆的、很亮的头（会泛光），后面一条越来越细、越来越淡的尾巴；颜色是每颗流星自己的（MultiMesh 的颜色）。
// 网格是 1×1 的 PlaneMesh：x 是宽（实例缩放 x = 带子多宽），z 从 -0.5（头，飞的方向）到 0.5（尾），实例缩放 z = 多长。
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform float head_size = 0.16;     // 头的亮核多大（带子宽度的几分之几）
uniform float head_gain = 3.2;
uniform float tail_width = 0.2;     // 尾巴根部的半宽（带子宽度的几分之几）
uniform float tail_gain = 1.1;

varying vec2 q;          // x：-1..1 横着；y：0 头 .. 1 尾
varying float ratio;     // 长是宽的几倍

void vertex() {
	vec3 axis = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz;
	float len = length(axis);
	axis /= len;
	float w = length((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	vec3 c = (MODELVIEW_MATRIX * vec4(0.0, 0.0, VERTEX.z, 1.0)).xyz;
	vec3 side = normalize(cross(axis, c));
	q = vec2(VERTEX.x * 2.0, VERTEX.z + 0.5);
	ratio = len / max(w, 0.0001);
	POSITION = PROJECTION_MATRIX * vec4(c + side * VERTEX.x * w, 1.0);
}

void fragment() {
	vec2 p = vec2(q.x * 0.5, q.y * ratio);           // 以带子宽度为单位
	vec2 h = vec2(0.0, 0.5);                          // 头的中心：离前端半个宽度
	float d = length(p - h);
	float core = exp(-d * d / (head_size * head_size));
	float halo = pow(smoothstep(0.48, 0.0, d), 2.2) * 0.5;      // 在带子边上之前就淡完，头是圆的（不然被带子的边切成方块）
	core *= smoothstep(0.5, 0.3, d);
	float t = clamp((p.y - 0.5) / max(ratio - 0.5, 0.001), 0.0, 1.0);    // 0 头 .. 1 尾巴末梢
	float tw = mix(tail_width, 0.008, pow(t, 0.7));
	float tail = smoothstep(tw, tw * 0.15, abs(p.x)) * pow(1.0 - t, 1.8) * step(0.5, p.y);
	float b = max(COLOR.r, max(COLOR.g, COLOR.b));    // 这颗流星多亮
	vec3 hot = vec3(1.0, 0.97, 0.92) * b;             // 头是白热的
	ALBEDO = hot * core * head_gain + mix(hot, COLOR.rgb, 0.6) * halo + mix(COLOR.rgb, COLOR.rgb * vec3(1.0, 0.7, 0.5), t) * tail * tail_gain;
}
