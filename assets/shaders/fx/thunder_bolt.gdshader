shader_type canvas_item;
// 雷击(任务 113, 一次性的 0.5 秒): 一道从天上劈下来的闪电——当中一条奶白的芯、外头一层淡金的光身(宽窄不匀、边上撕开的)、再外一圈柔和的紫晕,
// 两条斜着甩出去的分岔; 落点一圈扩开的光环 + 一滩光; 旁边几粒会闪的紫色星芒。头两帧最亮, 之后闪两下散掉(第二次换一个形状, 像又劈了一道)。
// 原点 = 落点(四边形里 center 那一点)
#include "common.gdshaderinc"

uniform float t = 0.0;   // 活了几秒
uniform float k = 1.0;   // 收尾(这种是一次性的, 用不到)
uniform vec2 center = vec2(0.0, 0.0);   // 原点(落点)在四边形里的位置
uniform vec4 c_core : source_color = vec4(1.0, 0.97, 0.86, 1.0);   // 芯: 奶白偏暖(不写纯白)
uniform vec4 c_body : source_color = vec4(1.0, 0.88, 0.45, 1.0);   // 光身: 淡金
uniform vec4 c_glow : source_color = vec4(0.62, 0.45, 1.0, 1.0);   // 紫晕
uniform vec4 c_ring : source_color = vec4(0.78, 0.62, 1.0, 1.0);   // 光环
uniform float top = 760.0;   // 从多高劈下来
uniform float life = 0.5;    // 活多久(和 SkillFx.LIFETIMES 的 thunder 一样)

varying vec2 v_p;

void vertex() {
	v_p = VERTEX;
}

// 闪电的中线在高度 y 处的横向位置: 几段三角波叠出来的折线, seed 换一个形状
float bolt_x(float y, float seed) {
	float s = -y / top;
	return (tri(s * 3.4 + 0.37 + seed) - 0.5) * 48.0 + (tri(s * 7.3 + 0.1 + seed * 2.0) - 0.5) * 22.0 + (tri(s * 15.0 + 0.6 + seed * 3.0) - 0.5) * 7.0;
}

// 一粒四角的星芒(在 at, 长 len)
float star(vec2 p, vec2 at, float len) {
	vec2 d = p - at;
	float ax = abs(d.x);
	float ay = abs(d.y);
	float nx = (1.0 - smoothstep(len * 0.2, len, ax)) * (1.0 - smoothstep(0.6, 1.8, ay));
	float ny = (1.0 - smoothstep(len * 0.2, len, ay)) * (1.0 - smoothstep(0.6, 1.8, ax));
	return clamp(nx + ny, 0.0, 1.0);
}

void fragment() {
	vec2 q = v_p - center;
	vec4 c = vec4(0.0);
	if (t < life) {
		// ---- 这一刻多亮、用哪个形状
		float flash = 0.0;
		float seed = 1.0;
		if (t < 0.08) {
			flash = 1.0;
			seed = 0.0;
		} else if (t < 0.14) {
			flash = 0.3;
			seed = 0.0;
		} else if (t < 0.22) {
			flash = 0.9;
		} else {
			flash = 0.9 * (1.0 - smoothstep(0.22, life, t)) * (0.55 + 0.45 * step(0.5, tri(t * 24.0)));
		}
		if (flash > 0.001) {
			// ---- 主干: 到中线的距离(按斜度折算)
			float xb = bolt_x(q.y, seed);
			float slope = fwidth(xb) / max(fwidth(q.y), 1e-4);
			float dist = abs(q.x - xb) / sqrt(1.0 + slope * slope);
			float in_range = step(-top, q.y) * step(q.y, 1.0);
			// 紫晕
			c = over(c, vec4(c_glow.rgb, exp(-dist / 40.0) * 0.58 * flash * in_range));
			// 光身: 宽窄不匀, 边上撕开的
			float hw = (9.0 + 8.0 * vnoise(vec2(q.y * 0.011, seed * 7.0))) * (0.6 + 0.4 * flash);
			float tear = 0.5 + 0.5 * smoothstep(0.3, 0.6, vnoise(vec2(q.y * 0.045, (q.x - xb) * 0.08 + seed * 3.0)));
			float body = (1.0 - smoothstep(hw * 0.55, hw, dist)) * tear * in_range;
			c = over(c, vec4(c_body.rgb, body * 0.88 * flash));
			// 芯
			float core_i = (1.0 - smoothstep(1.0, 3.2, dist)) * in_range;
			c = over(c, vec4(c_core.rgb, core_i * flash));
			// ---- 两条分岔: 从主干的两个结点斜着往下甩出去
			for (int j = 0; j < 2; j++) {
				float fj = float(j);
				float y0 = -top * (0.36 + 0.26 * fj);
				vec2 joint = vec2(bolt_x(y0, seed), y0);
				vec2 dir = normalize(vec2(j == 0 ? 0.8 : -0.85, 0.6));
				vec2 normal = vec2(-dir.y, dir.x);
				vec2 rel = q - joint;
				float u = dot(rel, dir);
				float len = 125.0 - 30.0 * fj;
				float perp = abs(dot(rel, normal) - (tri(u * 0.045 + fj * 1.7 + seed) - 0.5) * 14.0);
				float along = min(max(u, 0.0), len);
				vec2 nearest = joint + dir * along;
				float df = length(q - nearest);
				df = u > 0.0 && u < len ? max(perp, 0.0) : df;
				float f_on = step(0.0, u) * step(u, len) * flash * (j == 0 ? 1.0 : 0.8);
				c = over(c, vec4(c_body.rgb, exp(-df / 9.0) * 0.8 * f_on * step(df, 30.0)));
				c = over(c, vec4(c_core.rgb, (1.0 - smoothstep(0.8, 2.2, df)) * f_on));
			}
		}
		// ---- 落点: 一滩光 + 一圈扩开的光环(地上的椭圆)
		float e = ease_out(t / 0.3);
		vec2 rr = vec2(mix(40.0, 128.0, e), mix(16.0, 52.0, e));
		float gd = ellipse_d(q, rr * (1.0 + 0.05 * (vnoise(q * 0.05 + 2.0) - 0.5)));
		c = over(c, vec4(c_glow.rgb, (1.0 - smoothstep(-rr.x * 0.9, 0.0, gd)) * 0.3 * (1.0 - e)));
		c = over(c, vec4(c_ring.rgb, (1.0 - smoothstep(mix(7.0, 1.5, e), mix(11.0, 6.0, e), abs(gd))) * (1.0 - e) * 0.9));
		c = over(c, vec4(c_core.rgb, (1.0 - smoothstep(2.0, 5.0, abs(gd))) * (1.0 - e) * (1.0 - smoothstep(0.0, 0.16, t))));
		// ---- 旁边几粒会闪的紫色星芒
		for (int i = 0; i < 6; i++) {
			float fi = float(i);
			vec2 at = vec2((hash11(fi * 3.3 + 0.7) - 0.5) * 300.0, -70.0 - hash11(fi * 5.9 + 1.3) * 460.0);
			float tw = pow(tri(t * 5.0 + fi * 0.37), 4.0);
			float s = star(q, at, (9.0 + 9.0 * hash11(fi * 7.7)) * tw) * smoothstep(0.05, 0.14, t);
			c = over(c, vec4(c_glow.rgb, s * 0.95));
			c = over(c, vec4(c_core.rgb, star(q, at, 3.5 * tw) * smoothstep(0.05, 0.14, t) * 0.9));
		}
		c.rgb *= grain(q);
	}
	COLOR = c;
}
