shader_type canvas_item;
// 冰刃(任务 113, 一直播的): 地上一片霜(淡青白的椭圆, 边上毛毛的、外头一圈细亮的边), 当中三根有棱面的冰晶(当中一根大、两旁各一根小的)
// 从地里长出来——左边的棱面受光、右边的背光, 每根上头一道白的高光、四周一圈细亮的边, 大的那根上三粒会闪的星芒; 根上一堆碎雪霜盖住落地的切口;
// 绕着冰晶两道打着旋的寒气(头亮尾淡的短弧, 一顺一逆)。
// 原点 = 地上的那一点(四边形里 center 那一点)。长出来 0.14 秒(先快后慢、过了头再回来一点);
// 收尾(k 从 1 退到 0): 冰晶矮下去化掉、霜也退掉
#include "common.gdshaderinc"

uniform float t = 0.0;          // 活了几秒
uniform float k = 1.0;          // 收尾: 1 = 完整, 放开之后退到 0
uniform vec2 center = vec2(0.0, 0.0);   // 原点(地上的那一点)在四边形里的位置
uniform vec4 c_lit : source_color = vec4(0.86, 0.95, 1.0, 1.0);     // 受光的棱面(淡青, 不写近白)
uniform vec4 c_mid : source_color = vec4(0.71, 0.9, 0.98, 1.0);     // 当中的棱面
uniform vec4 c_shade : source_color = vec4(0.45, 0.78, 0.93, 1.0);  // 背光的棱面
uniform vec4 c_dark : source_color = vec4(0.25, 0.66, 0.9, 1.0);    // 最靠边的那一面
uniform vec4 c_line : source_color = vec4(0.96, 0.99, 1.0, 1.0);    // 高光和边线
uniform vec4 c_frost : source_color = vec4(0.87, 0.96, 0.99, 1.0);  // 霜
uniform float height = 300.0;    // 当中那根冰晶多高

varying vec2 v_p;

void vertex() {
	v_p = VERTEX;
}

// 一根冰晶: 底在 base、半宽 w、高 h、尖往 lean 偏(像素)。side = 在晶体里的横向位置(-1 左边 ~ 1 右边); 返回到边的距离(里头是负)
float crystal(vec2 q, vec2 base, float w, float h, float lean, out float side) {
	side = 0.0;
	float v = (base.y - q.y) / max(h, 1.0);       // 0 在底、1 在尖
	if (v < -0.02 || v > 1.0) {
		return 1e3;
	}
	float limit = w * pow(1.0 - v, 0.72);          // 底下最宽, 往上收成尖(收得先慢后快)
	float dx = q.x - (base.x + lean * v * v);
	float d = max(abs(dx) - limit, q.y - base.y);
	side = dx / max(limit, 1.0);
	return d;
}

// 按横向位置挑棱面的颜色(过渡是软的)
vec3 facet(float side) {
	vec3 c = mix(c_lit.rgb, c_mid.rgb, smoothstep(-0.62, -0.5, side));
	c = mix(c, c_shade.rgb, smoothstep(0.05, 0.18, side));
	c = mix(c, c_dark.rgb, smoothstep(0.6, 0.72, side));
	return c;
}

// 一粒四角的星芒(在 at, 长 len): 离得越远越淡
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
	float g = ease_back(t / 0.14);                 // 长出来的进度
	float g2 = clamp((t - 0.03) / 0.14, 0.0, 1.0); // 两旁的慢一点
	float u2 = g2 - 1.0;
	float g2b = 1.0 + 2.2 * u2 * u2 * u2 + 1.2 * u2 * u2;
	float wide = 0.4 + 0.6 * clamp(t / 0.14, 0.0, 1.0);
	// ---- 霜: 地上一片
	float fr = ease_out(t / 0.2);
	vec2 fr_r = vec2(150.0, 54.0) * fr * k;
	float ragged = (fbm(q * 0.05 + vec2(1.0, 7.0)) - 0.5) * 0.4;
	float rho = length(q / max(fr_r, vec2(1.0))) + ragged;
	float frost = (1.0 - smoothstep(0.55, 1.0, rho)) * k;
	c = over(c, vec4(c_frost.rgb, frost * 0.4));
	c = over(c, vec4(c_line.rgb, (1.0 - smoothstep(0.0, 2.5, abs(rho - 0.92) * 40.0)) * 0.55 * k));
	// ---- 寒气: 两道绕着冰晶打着旋的短弧(头亮尾淡, 一顺一逆)
	vec2 e = vec2(q.x, (q.y + 125.0 * g) / 0.8);
	float rho_e = length(e);
	float th = atan(e.y, e.x);
	for (int j = 0; j < 2; j++) {
		float fj = float(j);
		float dir = j == 0 ? 1.0 : -1.0;
		float head = t * (1.5 + fj * 0.4) + fj * 2.6;
		float back = fract((head - th * dir) / 6.2831853) * 6.2831853;   // 落后头多少
		if (back < 1.2) {
			float rad = (122.0 + 14.0 * sin(back * 3.0 - t * 2.0)) * g;
			float arc = (1.0 - smoothstep(0.5, 1.8, abs(rho_e - rad))) * (1.0 - back / 1.2) * g * k;
			c = over(c, vec4(c_line.rgb, arc * 0.7));
		}
	}
	// ---- 三根冰晶
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		vec2 base = vec2(0.0, 0.0);
		float w = 54.0;
		float h = height;
		float lean = 6.0;
		if (i == 1) {
			base = vec2(-65.0, 2.0);
			w = 26.0;
			h = height * 0.48;
			lean = -10.0;
		} else if (i == 2) {
			base = vec2(65.0, 2.0);
			w = 22.0;
			h = height * 0.38;
			lean = 12.0;
		}
		float grow = i == 0 ? g : g2b;
		float side;
		float d = crystal(q, base, w * wide * (0.6 + 0.4 * k), h * grow * k, lean, side);
		float inside = 1.0 - smoothstep(-1.0, 1.0, d);
		float v = (base.y - q.y) / max(h * grow * k, 1.0);
		vec3 tint = facet(side) * (0.86 + 0.14 * clamp(v, 0.0, 1.0));
		c = over(c, vec4(tint, inside * 0.92 * k));
		// 一道白的高光(偏左)
		float glint = (1.0 - smoothstep(0.03, 0.11, abs(side + 0.24))) * smoothstep(0.1, 0.22, v) * (1.0 - smoothstep(0.82, 0.94, v));
		c = over(c, vec4(c_line.rgb, glint * 0.8 * inside * k));
		// 四周一圈细亮的边
		float rim = 1.0 - smoothstep(0.5, 2.6, abs(d + 1.2));
		c = over(c, vec4(c_line.rgb, rim * 0.85 * k * step(-0.01, v)));
	}
	// ---- 根上一堆碎雪霜: 盖住冰晶落地的那个切口
	vec2 m = vec2(q.x, q.y - 9.0);
	float mound_rho = length(m / max(vec2(104.0, 19.0) * g2 * k, vec2(1.0))) + (fbm(q * 0.09 + vec2(5.0, 2.0)) - 0.5) * 0.28;
	float mound = (1.0 - smoothstep(0.7, 1.0, mound_rho)) * g2 * k;
	c = over(c, vec4(c_frost.rgb, mound * 0.85));
	c = over(c, vec4(c_mid.rgb, (1.0 - smoothstep(0.0, 2.0, abs(mound_rho - 0.78) * 16.0)) * (0.4 + 0.6 * step(0.0, q.y - 9.0)) * g2 * k * 0.5));
	// 大的那根上三粒会闪的星芒
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float v = 0.3 + 0.25 * fi;
		float tw = 0.35 + 0.65 * pow(tri(t * 0.9 + fi * 0.37), 3.0);
		vec2 at = vec2(-16.0 + 14.0 * fi, -height * v * g * k);
		float s = star(q, at, (9.0 + 5.0 * hash11(fi * 5.1)) * tw) * g * k;
		c = over(c, vec4(c_line.rgb, s * 0.9));
	}
	COLOR = vec4(c.rgb * grain(q), c.a);
}
