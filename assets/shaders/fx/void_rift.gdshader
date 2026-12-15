shader_type canvas_item;
// 空间裂缝(任务 113, 一直播的): 地上一圈深紫的椭圆(吸力的范围, 里头几道往里旋的细纹), 正中一道竖着的裂缝——两头尖的透镜形、边是撕开的锯齿、
// 外头泛着紫光、里头是紫黑的、当中一道亮缝、亮缝里几点星光; 绕着裂缝三道转着的斩击弧; 从外圈打着旋飞进缝里的暗尘。
// 每一拍(宿主打了一下, since_beat 归零): 裂缝亮一下、当中斩出一道横闪、暗尘猛地往里一吸。
// 原点 = 地上的那一点(四边形里 center 那一点)。刚出来 0.12 秒裂开; 收尾(k 从 1 退到 0): 裂缝合上、地上的圈退掉
#include "common.gdshaderinc"

uniform float t = 0.0;                   // 活了几秒
uniform float k = 1.0;                   // 收尾: 1 = 完整, 放开之后退到 0
uniform float since_beat = -1.0;         // 离上一次宿主打了一下过了几秒(没有过是 -1)
uniform vec2 center = vec2(0.0, 0.0);    // 原点(地上的那一点)在四边形里的位置
uniform vec4 c_deep : source_color = vec4(0.1, 0.04, 0.18, 1.0);    // 里头: 紫黑
uniform vec4 c_mid : source_color = vec4(0.48, 0.18, 0.9, 1.0);     // 里层: 紫
uniform vec4 c_edge : source_color = vec4(0.69, 0.42, 1.0, 1.0);    // 边上泛的光
uniform vec4 c_line : source_color = vec4(0.91, 0.82, 1.0, 1.0);    // 亮缝 / 斩击
uniform float height = 320.0;            // 裂缝多高
uniform float width = 44.0;              // 裂缝最宽处的一半
uniform vec2 field = vec2(280.0, 112.0); // 地上的圈的两个半轴(技能表里区域的大小)

varying vec2 v_p;

void vertex() {
	v_p = VERTEX;
}

void fragment() {
	vec2 q = v_p - center;
	vec4 c = vec4(0.0);
	float open = ease_out(t / 0.12);
	float h = height * (0.35 + 0.65 * k) * open;
	float pulse = 1.0 + 0.08 * sin(t * 7.0);
	float w = width * pulse * k * open;
	float beat = since_beat >= 0.0 ? exp(-since_beat * 9.0) : 0.0;
	vec2 mid = vec2(0.0, -h * 0.5);
	// ---- 地上的圈: 吸力的范围
	vec2 fr = field * (0.6 + 0.4 * open) * k;
	float gd = ellipse_d(q, fr);
	float rho = length(q / max(fr, vec2(1.0)));
	c = over(c, vec4(c_deep.rgb, (1.0 - smoothstep(-6.0, 2.0, gd)) * 0.36 * k));
	c = over(c, vec4(c_edge.rgb, (1.0 - smoothstep(0.5, 3.0, abs(gd))) * 0.6 * k));
	// 往里旋的细纹
	float th = atan(q.y / max(fr.y, 1.0), q.x / max(fr.x, 1.0));
	float sp = tri(th * 0.477465 + rho * 1.1 - t * 0.32);
	float swirl = smoothstep(0.84, 0.96, sp) * (1.0 - smoothstep(0.75, 1.0, rho)) * step(gd, 0.0);
	c = over(c, vec4(c_edge.rgb, swirl * 0.2 * k * (1.0 - rho)));
	// ---- 裂缝: 两头尖的透镜形, 边是锯齿
	float s = -q.y / max(h, 1.0);
	float jag = 0.72 + 0.56 * vnoise(vec2(s * 7.0, 3.0));
	float hw = w * pow(max(sin(3.14159265 * clamp(s, 0.0, 1.0)), 0.0), 0.8) * jag;
	float in_y = step(0.0, s) * step(s, 1.0);
	float f = abs(q.x) - hw;
	// 外头泛的紫光
	c = over(c, vec4(c_edge.rgb, exp(-max(f, 0.0) / 15.0) * in_y * (0.55 + 0.35 * beat) * k * step(f, 70.0)));
	// 里头: 紫黑
	c = over(c, vec4(c_deep.rgb, (1.0 - smoothstep(-1.0, 1.0, f)) * 0.94 * in_y * k));
	// 里层: 紫
	c = over(c, vec4(c_mid.rgb, (1.0 - smoothstep(-1.0, 1.0, f + hw * 0.5)) * 0.5 * in_y * k));
	// 当中的亮缝(有点歪)
	float wob = (vnoise(vec2(q.y * 0.02, 1.0)) - 0.5) * 7.0;
	float slit = (1.0 - smoothstep(0.8, 2.4, abs(q.x - wob))) * smoothstep(0.06, 0.16, s) * (1.0 - smoothstep(0.86, 0.96, s));
	c = over(c, vec4(c_line.rgb, slit * 0.95 * k));
	// 亮缝里的星光
	for (int i = 0; i < 8; i++) {
		float fi = float(i);
		vec2 at = vec2((hash11(fi * 4.1 + 0.3) - 0.5) * w * 1.1, -h * (0.12 + 0.76 * hash11(fi * 6.7 + 1.1)));
		float tw = 0.3 + 0.7 * tri(t * 1.3 + fi * 0.41);
		float d = soft_dot(length(q - at), 1.6 + 1.6 * tw);
		c = over(c, vec4(c_line.rgb, d * tw * 0.9 * k * in_y));
	}
	// 边上的一圈亮线
	c = over(c, vec4(c_line.rgb, (1.0 - smoothstep(0.5, 2.2, abs(f))) * 0.85 * in_y * k));
	// ---- 每一拍的横闪
	float cut = (1.0 - smoothstep(1.5, 4.0 + 7.0 * beat, abs(q.y - mid.y))) * (1.0 - smoothstep(w * 1.8, w * 4.2, abs(q.x))) * beat * k;
	c = over(c, vec4(c_line.rgb, cut * 0.9));
	// ---- 三道转着的斩击弧(绕着裂缝的中段, 压扁成围着它的一个竖着的圈)
	vec2 e = vec2(q.x / 0.62, q.y - mid.y);
	float rho_e = length(e);
	float th_e = atan(e.y, e.x);
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float head = t * 3.4 + fi * 2.094395;
		float back = fract((head - th_e) / 6.2831853) * 6.2831853;
		float span = 1.1;
		float wdt = 1.6 + 3.6 * back / span;
		float arc = (1.0 - smoothstep(wdt * 0.4, wdt + 1.5, abs(rho_e - 128.0))) * (1.0 - smoothstep(0.0, span, back)) * step(back, span);
		c = over(c, vec4(c_line.rgb, arc * (0.8 + 0.2 * beat) * k));
	}
	// ---- 暗尘: 从外圈打着旋飞进缝里
	for (int i = 0; i < 14; i++) {
		float fi = float(i);
		float prog = fract(t * 0.8 + fi * 0.618);
		float ang = fi * 2.39996 + t * 1.6;
		float reach = 250.0 * (1.0 - prog) * (0.7 + 0.3 * sin(fi * 1.7)) * (1.0 - 0.3 * beat);
		vec2 at = mid + vec2(cos(ang) * reach * 0.75, sin(ang) * reach * 0.4);
		float d = soft_dot(length(q - at), 2.0 + 4.0 * prog);
		c = over(c, vec4(c_edge.rgb, d * prog * 0.9 * k));
	}
	COLOR = vec4(c.rgb * grain(q), c.a);
}
