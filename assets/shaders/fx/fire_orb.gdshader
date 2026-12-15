shader_type canvas_item;
// 火球术的弹体(任务 113, 一直播的): 一团手绘的火——一个边上有起伏、身后鼓出来的火球(当中奶黄, 往外金 → 橙, 受光的一侧偏金、背光的一侧偏朱红, 靠边压成朱红,
// 外头一圈深橙的边线), 后半边舔出三条火舌, 身后拖着五条摆动的火舌(底下垫着一片朱红的柔光, 都从球后面长出来), 外面一圈不大的柔光。
// 原点 = 弹体的中心(四边形里 center 那一点); 本地的 -x 是身后(节点朝左的时候 scale.x 取负)。收尾(k 从 1 退到 0): 整团火缩没
#include "common.gdshaderinc"

uniform float t = 0.0;          // 活了几秒
uniform float k = 1.0;          // 收尾: 1 = 完整, 放开之后退到 0
uniform vec2 center = vec2(0.0, 0.0);   // 原点(弹体的中心)在四边形里的位置
uniform vec4 c_deep : source_color = vec4(0.9, 0.24, 0.1, 1.0);    // 最外: 朱红
uniform vec4 c_main : source_color = vec4(1.0, 0.47, 0.16, 1.0);   // 橙
uniform vec4 c_hot : source_color = vec4(1.0, 0.77, 0.29, 1.0);    // 金
uniform vec4 c_core : source_color = vec4(1.0, 0.93, 0.7, 1.0);    // 核: 奶黄(不写纯白)
uniform float radius = 52.0;     // 火球的半径
uniform float tail_len = 170.0;  // 尾焰从球心往后拖多长

varying vec2 v_p;

void vertex() {
	v_p = VERTEX;
}

void fragment() {
	vec2 q = v_p - center;
	float r = radius * k * (1.0 + 0.04 * sin(t * 31.0));
	vec4 c = vec4(0.0);
	// ---- 尾焰: 底下一片贴着球往后拖的柔光 + 五条摆动的火舌(从球后面长出来, 越往后越细越淡)
	float along = -q.x;
	if (along > 0.0 && along < tail_len * k) {
		float u = along / max(tail_len * k, 1.0);
		float plume = (1.0 - smoothstep(0.0, 1.0, abs(q.y) / max(r * (0.9 - 0.62 * u), 1.0))) * (1.0 - smoothstep(0.05, 1.0, u)) * k;
		c = over(c, vec4(c_deep.rgb, plume * 0.4));
		for (int j = 0; j < 5; j++) {
			float fj = float(j) - 2.0;
			float side = fj * r * 0.46 * u;
			float wave = sin(along * 0.05 - t * 21.0 + fj * 1.3) * (3.0 + 24.0 * u);
			float w = (r * (0.3 - 0.05 * abs(fj)) * (1.0 - 0.75 * u) + 2.0) * (0.75 + 0.5 * vnoise(vec2(along * 0.09 - t * 10.0, fj * 5.0)));
			float d = abs(q.y - side - wave) - w;
			float wisp = (1.0 - smoothstep(-2.0, 6.0, d)) * (1.0 - smoothstep(0.3, 1.0, u)) * k;
			vec4 tint = ramp4(0.62 - u * 0.62, c_deep, c_main, c_hot, c_core);
			c = over(c, vec4(tint.rgb, wisp * 0.95));
		}
	}
	// ---- 后半边的三瓣火舌: 从球里舔出去(底下粗、尖上细), 长短跟着时间变
	for (int j = 0; j < 3; j++) {
		float fj = float(j) - 1.0;
		float a = 3.14159265 + fj * 0.7 + 0.12 * sin(t * 9.0 + fj * 2.0);
		vec2 dir = vec2(cos(a), sin(a));
		float len = r * (0.95 + 0.35 * sin(t * 12.0 + fj * 2.3));
		vec2 p = q - dir * r * 0.55;
		float along_t = dot(p, dir);
		float s = clamp(along_t / max(len, 1.0), 0.0, 1.0);
		float w = (r * 0.44 * (1.0 - s) + 1.0) * (1.0 - 0.5 * s * s);
		float d = max(abs(dot(p, vec2(-dir.y, dir.x))) - w, -along_t);
		float tongue = (1.0 - smoothstep(-1.5, 1.5, d)) * step(along_t, len) * k;
		c = over(c, vec4(mix(c_deep.rgb, c_main.rgb, 1.0 - s), tongue * 0.95));
	}
	// ---- 球: 圆的边 + 几道跟着时间动的起伏, 身后鼓出来一点
	float ang = atan(q.y, q.x);
	float back = 0.5 - 0.5 * cos(ang);
	float wob = 0.05 * sin(ang * 3.0 + t * 7.0) + 0.035 * sin(ang * 5.0 - t * 11.0 + 1.3) + 0.025 * sin(ang * 7.0 + t * 5.0);
	float big = r * (1.0 + 0.16 * back + wob);
	float len_q = max(length(q), 0.001);
	float d = len_q - big;
	float body = 1.0 - smoothstep(-1.5, 1.5, d);
	float u = len_q / max(big, 1.0);
	// 柔光(只在球的外头)
	c = over(c, vec4(c_main.rgb, exp(-max(d, 0.0) / 16.0) * 0.42 * k * (1.0 - body)));
	// 球身: 当中奶黄 → 金 → 橙, 受光的一侧偏金、背光的一侧偏朱红, 靠边压成朱红
	float ndl = dot(q / len_q, vec2(0.55, -0.83));
	float x = (1.0 - 0.75 * u + 0.12 * ndl) * (1.0 - 0.4 * (1.0 - smoothstep(-8.0, 0.0, d)));
	vec4 tint = ramp4(clamp(x, 0.0, 1.0), c_deep, c_main, c_hot, c_core);
	c = over(c, vec4(tint.rgb, body * k));
	// 外头一圈深橙的边线
	float outline = 1.0 - smoothstep(0.5, 2.8, abs(d + 1.2));
	c = over(c, vec4(c_deep.rgb * 0.8, outline * 0.75 * k));
	// 当中奶黄的核(偏前上一点)
	float core_i = 1.0 - smoothstep(r * 0.14, r * 0.42, length(q - vec2(r * 0.12, -r * 0.06)));
	c = over(c, vec4(c_core.rgb, core_i * 0.75 * k));
	COLOR = vec4(c.rgb * grain(q), c.a);
}
