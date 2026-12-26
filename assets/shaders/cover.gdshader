shader_type canvas_item;

// 窗口用障碍物本地坐标，镜头缩放和卷轴都不会影响落点。脚下保留一小段投影。
uniform vec4 bodies[8];
uniform int count;
uniform vec4 dangers[8];
uniform int danger_count;
uniform float feather;
varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float cover = 0.0;
	for (int i = 0; i < count; i++) {
		vec2 radius = bodies[i].zw;
		float arc = min(49.0, min(radius.x, radius.y));
		vec2 gap = abs(local_pos - bodies[i].xy) - radius + vec2(arc);
		float dist = length(max(gap, vec2(0.0))) - arc;
		cover = max(cover, 0.84 * (1.0 - smoothstep(-8.0, feather, dist)));
	}
	for (int i = 0; i < danger_count; i++) {
		vec2 pos = abs(local_pos - dangers[i].xy);
		vec2 r = abs(dangers[i].zw);
		float dist = dangers[i].z < 0.0 ? (length(pos / r) - 1.0) * min(r.x, r.y) : max(pos.x - r.x, pos.y - r.y);
		cover = max(cover, 0.67 * (1.0 - smoothstep(5.0, 29.0, dist)));
	}
	COLOR.a *= 1.0 - cover;
}
