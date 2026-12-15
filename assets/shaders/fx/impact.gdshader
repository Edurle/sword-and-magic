shader_type canvas_item;
// 重击的命中处(任务 113, 一次性的 0.34 秒): 背后一团毛边的柔光、当中一团奶白带紫的光核、十四根长短不一的细光针往外炸
// (紫 / 玫紫 / 淡金轮着来)、一圈很快扩开就淡掉的光环、四散的光点。原点 = 命中的那一点(四边形的中心)
#include "common.gdshaderinc"

uniform float t = 0.0;   // 活了几秒
uniform float k = 1.0;   // 收尾(这种是一次性的, 用不到)
uniform vec4 core : source_color = vec4(0.94, 0.89, 1.0, 1.0);    // 光核: 淡紫白的(不写近白: 三个通道都在 235 以上会成块的白)
uniform vec4 blush : source_color = vec4(0.93, 0.88, 1.0, 1.0);   // 背后那团柔光
uniform vec4 ray_a : source_color = vec4(0.6, 0.42, 1.0, 1.0);    // 光针: 蓝紫
uniform vec4 ray_b : source_color = vec4(0.93, 0.42, 0.78, 1.0);  //         玫紫
uniform vec4 ray_c : source_color = vec4(1.0, 0.86, 0.5, 1.0);    //         淡金
uniform vec4 ring : source_color = vec4(0.86, 0.76, 1.0, 1.0);    // 光环
uniform float reach = 175.0;   // 最长的光针伸多远
uniform float life = 0.34;     // 活多久(和 SkillFx.LIFETIMES 的 impact 一样)

varying vec2 v_p;

void vertex() {
	v_p = VERTEX;
}

// 一根光针: 从原点朝 dir 伸出去长 len——根上粗、尖上细, 边是软的
float needle(vec2 p, vec2 dir, float len, float width) {
	float along = dot(p, dir);
	float across = abs(dot(p, vec2(-dir.y, dir.x)));
	float u = clamp(along / max(len, 1.0), 0.0, 1.0);
	float w = width * (1.0 - u) + 1.0;
	// 往前那头收成尖; 往后那头(原点以后)不画
	return smoothstep(-1.5, 1.5, along) * (1.0 - smoothstep(len * 0.35, len, along)) * (1.0 - smoothstep(w * 0.2, w * 2.4, across));
}

void fragment() {
	vec2 p = v_p;
	vec4 c = vec4(0.0);
	if (t < life) {
		float d = length(p);
		float grow = ease_out(t / 0.09);                // 光针往外炸
		float fade = 1.0 - smoothstep(0.14, life, t);   // 之后淡掉
		// 背后的柔光: 一团, 边上毛毛的(手擦出来的那种)
		float ragged = (fbm(p * 0.028 + vec2(4.0, 1.0)) - 0.5) * 0.55;
		float open = ease_out(t / 0.14);
		float blob_r = mix(46.0, 118.0, open);
		float blob = (1.0 - smoothstep(0.3, 1.0, d / blob_r + ragged)) * fade;
		c = over(c, vec4(blush.rgb, blob * 0.7));
		c = over(c, vec4(blush.rgb, exp(-d / 40.0) * 0.9 * fade));
		c = over(c, vec4(core.rgb, (1.0 - smoothstep(0.0, blob_r * 0.55, d + ragged * 24.0)) * fade));
		// 柔光边上溅开的小点(擦出来的飞白)
		for (int i = 0; i < 16; i++) {
			float fi = float(i);
			float ang = hash11(fi * 11.3 + 3.0) * 6.2831853;
			float rr = blob_r * (0.75 + 0.55 * hash11(fi * 6.1 + 4.0));
			float s = 2.0 + 4.5 * hash11(fi * 2.9 + 5.0);
			float speck = soft_dot(length(p - vec2(cos(ang), sin(ang)) * rr), s) * fade;
			c = over(c, vec4(blush.rgb, speck * 0.85));
		}
		// 光环: 从 26 扩到 165, 越扩越细越淡
		float e = ease_out(t / 0.3);
		float rr = mix(26.0, 165.0, e) * (1.0 + 0.04 * (vnoise(p * 0.05 + 2.0) - 0.5));
		float ring_i = (1.0 - smoothstep(mix(6.0, 1.0, e), mix(13.0, 6.0, e), abs(d - rr))) * (1.0 - e) * 0.9;
		c = over(c, vec4(ring.rgb, ring_i));
		// 十四根光针: 长短差得远(几根长的、多数短), 方向也略歪一点
		for (int i = 0; i < 14; i++) {
			float fi = float(i);
			float h = hash11(fi * 7.3 + 0.2);
			float ang = fi * 0.448799 + 0.26 + (hash11(fi * 3.7 + 1.0) - 0.5) * 0.22;
			vec2 dir = vec2(cos(ang), sin(ang));
			float len = reach * mix(0.42, 1.0, h * h) * grow;
			if (len > 1.0) {
				vec4 tint = ray_a;
				if (i % 3 == 1) {
					tint = ray_c;
				} else if (i % 3 == 2) {
					tint = ray_b;
				}
				float along = dot(p, dir);
				float streaky = 0.65 + 0.35 * vnoise(vec2(along * 0.035, fi * 3.1));
				float n = needle(p, dir, len, 6.0) * fade * streaky;
				float heart = needle(p, dir, len * 0.75, 1.8) * fade;
				c = over(c, vec4(tint.rgb, n * 0.85));
				c = over(c, vec4(core.rgb, heart));
			}
		}
		// 光核: 头两帧最亮, 很快退成一个小亮点
		float core_i = (1.0 - smoothstep(0.0, 40.0 * (0.5 + 0.5 * grow), d)) * (1.0 - smoothstep(0.02, 0.19, t));
		c = over(c, vec4(core.rgb, core_i));
		c = over(c, vec4(core.rgb, exp(-d / 15.0) * fade));
		// 四散的光点: 十二粒, 各朝一个方向、大小不一
		for (int i = 0; i < 12; i++) {
			float fi = float(i);
			float ang = hash11(fi * 3.1 + 0.5) * 6.2831853;
			float u = ease_out(t / 0.26);
			float r = 26.0 + reach * 1.1 * (0.5 + 0.5 * hash11(fi * 5.7 + 1.0)) * u;
			vec2 at = vec2(cos(ang), sin(ang)) * r;
			float s = (2.0 + 2.4 * hash11(fi * 9.7 + 2.0)) * (1.0 - u * 0.6);
			float dot_i = soft_dot(length(p - at), s + 2.5) * (1.0 - smoothstep(0.55, 1.0, u));
			c = over(c, vec4(core.rgb, dot_i));
		}
		c.rgb *= grain(p);
	}
	COLOR = c;
}
