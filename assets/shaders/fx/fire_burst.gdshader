shader_type canvas_item;
// 火球术打中的地方(任务 113, 一次性的 0.5 秒): 一团炸开的手绘的火——外圈九瓣大的火瓣、里圈五瓣小的、瓣心提亮成金、瓣间有折痕、靠边压成朱红、
// 外头一圈深橙的边线; 十根细细的火针往外窜; 后半程散成几团暖灰的烟。原点 = 炸开的那一点(四边形的中心)
#include "common.gdshaderinc"

uniform float t = 0.0;   // 活了几秒
uniform float k = 1.0;   // 收尾(这种是一次性的, 用不到)
uniform vec4 c_deep : source_color = vec4(0.9, 0.24, 0.1, 1.0);    // 最外: 朱红
uniform vec4 c_main : source_color = vec4(1.0, 0.47, 0.16, 1.0);   // 橙
uniform vec4 c_hot : source_color = vec4(1.0, 0.77, 0.29, 1.0);    // 金
uniform vec4 c_core : source_color = vec4(1.0, 0.93, 0.7, 1.0);    // 核: 奶黄(不写纯白)
uniform vec4 c_smoke : source_color = vec4(0.62, 0.4, 0.36, 1.0); // 烟: 暖的褐紫(火团退了以后剩的, 不用灰的)
uniform float radius = 150.0;   // 炸开之后多大
uniform float life = 0.5;       // 活多久(和 SkillFx.LIFETIMES 的 explosion 一样)

varying vec2 v_p;

void vertex() {
	v_p = VERTEX;
}

// 一根火针: 从 from 朝 dir 伸出去长 len, 根上粗、尖上细
float spike(vec2 p, vec2 from, vec2 dir, float len, float width) {
	vec2 q = p - from;
	float along = dot(q, dir);
	float across = abs(dot(q, vec2(-dir.y, dir.x)));
	float u = clamp(along / max(len, 1.0), 0.0, 1.0);
	float w = width * (1.0 - u) + 0.8;
	return smoothstep(-1.0, 1.0, along) * (1.0 - smoothstep(len * 0.3, len, along)) * (1.0 - smoothstep(w * 0.3, w + 1.6, across));
}

void fragment() {
	vec2 p = v_p;
	vec4 c = vec4(0.0);
	if (t < life) {
		float grow = ease_out(t / 0.14);
		float r = radius * mix(0.22, 1.0, grow);
		float fade = 1.0 - smoothstep(0.2, 0.46, t);
		// ---- 外圈九瓣大的
		float d1 = 1e5;   // 最近的一瓣
		float d2 = 1e5;   // 第二近的一瓣(折痕看它俩差多少)
		float lit = 0.0;
		for (int i = 0; i < 9; i++) {
			float fi = float(i);
			float ang = fi * 0.698132 + 0.05 * sin(t * 2.0 + fi);
			vec2 at = vec2(cos(ang), sin(ang)) * r * 0.62;
			float lr = r * 0.5 * (1.0 + 0.15 * sin(t * 7.0 + fi * 2.3));
			float dd = length(p - at);
			float di = dd - lr;
			if (di < d1) {
				d2 = d1;
				d1 = di;
			} else if (di < d2) {
				d2 = di;
			}
			lit = max(lit, 1.0 - smoothstep(0.0, lr * 0.75, dd));
		}
		// ---- 里圈五瓣小的(更亮, 往外涨)+ 当中的一团: 一起并进轮廓, 正中不留空
		float lit2 = 0.0;
		float lr2 = r * 0.36;
		for (int i = 0; i < 5; i++) {
			float fi = float(i);
			float ang = fi * 1.256637 + 0.5 + 0.04 * sin(t * 3.0 + fi);
			float dd = length(p - vec2(cos(ang), sin(ang)) * r * mix(0.28, 0.52, ease_out(t / 0.3)));
			float di = dd - lr2;
			if (di < d1) {
				d2 = d1;
				d1 = di;
			} else if (di < d2) {
				d2 = di;
			}
			lit2 = max(lit2, 1.0 - smoothstep(0.0, lr2, dd));
		}
		float dc = length(p) - r * 0.5;
		if (dc < d1) {
			d2 = d1;
			d1 = dc;
		} else if (dc < d2) {
			d2 = dc;
		}
		float body = 1.0 - smoothstep(-1.5, 1.5, d1);
		// 柔光(只在火团的外头)
		c = over(c, vec4(c_main.rgb, exp(-max(d1, 0.0) / 26.0) * 0.4 * fade));
		// 火团: 橙的底, 瓣心提亮成金, 靠边压成朱红
		float edge = 1.0 - smoothstep(-12.0, 0.0, d1);
		float x = (0.3 + 0.4 * lit + 0.55 * lit2) * (1.0 - 0.5 * edge);
		vec4 tint = ramp4(clamp(x, 0.0, 1.0), c_deep, c_main, c_hot, c_core);
		float crease = (1.0 - smoothstep(0.0, 5.0, d2 - d1)) * (1.0 - edge) * step(d2, 0.0) * (1.0 - lit2);
		tint.rgb *= 1.0 - 0.22 * crease;
		c = over(c, vec4(tint.rgb, body * fade));
		float outline = 1.0 - smoothstep(0.5, 3.0, abs(d1 + 1.2));
		c = over(c, vec4(c_deep.rgb * 0.8, outline * 0.7 * fade));
		// 当中奶黄的核: 头一下最亮
		float core_i = (1.0 - smoothstep(0.0, r * 0.34, length(p))) * (1.0 - smoothstep(0.08, 0.28, t));
		c = over(c, vec4(c_core.rgb, core_i * 0.95));
		// ---- 十根火针
		float dash = ease_out(t / 0.1);
		float dash_fade = 1.0 - smoothstep(0.08, 0.24, t);
		for (int i = 0; i < 8; i++) {
			float fi = float(i);
			float ang = fi * 0.785398 + 0.3 + (hash11(fi * 4.7) - 0.5) * 0.5;
			vec2 dir = vec2(cos(ang), sin(ang));
			float len = radius * (0.35 + 0.65 * hash11(fi * 8.3 + 1.0)) * dash;
			float n = spike(p, dir * r * 0.82, dir, len, 2.6) * dash_fade;
			c = over(c, vec4(c_hot.rgb, n * 0.9));
		}
		// ---- 后半程的烟: 几团暖褐紫的, 散在火团里、往上飘
		float smoke_on = smoothstep(0.14, 0.3, t) * (1.0 - smoothstep(0.36, life, t));
		float n = fbm(p / (radius * 0.42) + vec2(0.0, -t * 0.9) + vec2(3.0, 1.0));
		float spread = mix(0.5, 1.3, ease_out((t - 0.14) / 0.36));
		float in_cloud = 1.0 - smoothstep(0.1, 1.0, length(p - vec2(0.0, -radius * 0.3 * smoothstep(0.2, 0.5, t))) / (radius * spread));
		float smoke = smoothstep(0.52, 0.78, n) * in_cloud * smoke_on;
		c = over(c, vec4(c_smoke.rgb, smoke * 0.5));
		c.rgb *= grain(p);
	}
	COLOR = c;
}
