shader_type canvas_item;
// 魔法护盾放出来的时候(任务 113, 一次性的 0.55 秒): 一个罩在人身上的半透明的青色光罩(竖着的钟形, 上亮下深, 边上薄薄一层更亮的沿,
// 罩子上两道流来流去的细亮纹), 脚下一圈贴着地的光盘 + 两圈往外扩的光环(青的 / 淡紫的)。
// 头 0.12 秒鼓出来(先快后慢、过了头再回来一点), 之后罩子慢慢变淡、只剩薄薄的一层沿。原点 = 脚底(四边形里 center 那一点)
#include "common.gdshaderinc"

uniform float t = 0.0;   // 活了几秒
uniform float k = 1.0;   // 收尾(这种是一次性的, 用不到)
uniform vec2 center = vec2(0.0, 0.0);   // 原点(脚底)在四边形里的位置
uniform vec4 c_top : source_color = vec4(0.62, 0.93, 1.0, 1.0);     // 上头: 青白
uniform vec4 c_base : source_color = vec4(0.3, 0.72, 0.92, 1.0);    // 下头: 湖蓝
uniform vec4 c_rim : source_color = vec4(0.95, 0.99, 1.0, 1.0);     // 沿 / 亮纹(不写纯白)
uniform vec4 c_ring2 : source_color = vec4(0.71, 0.55, 1.0, 1.0);   // 第二圈光环: 淡紫
uniform float height = 280.0;   // 光罩多高
uniform float width = 118.0;    // 光罩多宽(一半)
uniform float life = 0.55;      // 活多久(和 SkillFx.LIFETIMES 的 shield_ring 一样)

varying vec2 v_p;

void vertex() {
	v_p = VERTEX;
}

// 光罩的轮廓: 上半是个鼓起来的钟形(圆角方), 下头直着落到地面。返回到边的距离(近似; 里头是负)
float dome_d(vec2 q, float rx, float ry) {
	float n = 2.6;
	float v = clamp(-q.y / max(ry, 1.0), 0.0, 1.0);
	float bx = abs(q.x) / max(rx * (1.0 + 0.14 * (1.0 - v)), 1.0);
	float by = max(-q.y, 0.0) / max(ry, 1.0);
	float val = pow(bx, n) + pow(by, n);
	return (pow(val, 1.0 / n) - 1.0) * min(rx, ry) + max(q.y, 0.0) * 60.0;
}

void fragment() {
	vec2 q = v_p - center;
	vec4 c = vec4(0.0);
	if (t < life) {
		float grow = ease_back(t / 0.12);
		float rx = width * grow;
		float ry = height * grow;
		float fill_fade = 1.0 - smoothstep(0.18, 0.44, t);
		float rim_fade = 1.0 - smoothstep(0.34, life, t);
		// ---- 脚下的光盘 + 两圈往外扩的光环(地上的椭圆)
		float e = ease_out(t / 0.5);
		float disc = ellipse_d(q, vec2(rx * 1.04, rx * 0.37));
		c = over(c, vec4(c_top.rgb, (1.0 - smoothstep(-2.0, 1.5, disc)) * 0.3 * fill_fade));
		c = over(c, vec4(c_rim.rgb, (1.0 - smoothstep(0.5, 2.8, abs(disc))) * 0.85 * rim_fade));
		float r1 = ellipse_d(q, vec2(mix(40.0, 172.0, e), mix(16.0, 69.0, e)));
		c = over(c, vec4(c_top.rgb, (1.0 - smoothstep(mix(7.0, 2.0, e), mix(10.0, 5.0, e), abs(r1))) * (1.0 - e) * 0.9));
		float r2 = ellipse_d(q, vec2(mix(26.0, 122.0, e), mix(10.0, 49.0, e)));
		c = over(c, vec4(c_ring2.rgb, (1.0 - smoothstep(mix(5.0, 1.5, e), mix(8.0, 4.0, e), abs(r2))) * (1.0 - e) * 0.75));
		// ---- 光罩
		float d = dome_d(q, rx, ry);
		float inside = 1.0 - smoothstep(-1.0, 1.0, d);
		float v = clamp(-q.y / max(ry, 1.0), 0.0, 1.0);
		vec3 tint = mix(c_base.rgb, c_top.rgb, v);
		c = over(c, vec4(tint, inside * 0.38 * (0.55 + 0.45 * v) * fill_fade));
		// 靠边的一层薄光
		c = over(c, vec4(c_top.rgb, exp(-abs(d) / 14.0) * inside * 0.22 * fill_fade));
		// 两道流来流去的细亮纹
		for (int j = 0; j < 2; j++) {
			float fj = float(j);
			float at = 0.3 + 0.32 * sin(t * 3.2 + fj * 2.2);
			float u = abs(q.x) / max(rx, 1.0);
			float line = (1.0 - smoothstep(0.012, 0.04, abs(u - at))) * inside * smoothstep(0.02, 0.14, v);
			c = over(c, vec4(c_rim.rgb, line * 0.6 * fill_fade));
		}
		// 边上薄薄的一层沿
		float rim = 1.0 - smoothstep(0.6, 2.6, abs(d));
		c = over(c, vec4(c_rim.rgb, rim * 0.9 * rim_fade));
		c.rgb *= grain(q);
	}
	COLOR = c;
}
