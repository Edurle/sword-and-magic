shader_type canvas_item;
// 程序画的"线和光"(任务 113 第三轮): 画面由画好的形状(FxLayer)撑着, 这里只补几样适合算出来的——地上的光斑、扩开的冲击环、转着的弧、
// 每一拍的横闪、重击那一下的集中线。挂在 MeshInstance2D + QuadMesh 上, 一块四边形画一样。
// 坐标是四边形自己的像素(center = 特效的原点在四边形里的位置, y 向下为正); 不用贴图、不用随机数, 同一个 t 画出来的一模一样。
//   kind 0 光斑: size = 两个半轴, strength = 当中多实; dark > 0 = 椭圆里压一层深色(边上是软的; 重击的星芒后面垫一块深紫), rim > 0 = 沿着边描一圈(裂缝的范围)
//   kind 1 冲击环: size = (起 / 止的横向半径), squash = 竖向压成几成(地上的 0.4 / 空中的 1.0), span = 几秒扩到头, 越扩越淡
//   kind 2 转着的弧: size = (半径, 圈的中心离地多高), 三道绕着一个竖着的圈转
//   kind 3 每一拍的横闪: size = (半长, 在离地多高的地方), 看 since_beat
//   kind 4 集中线: 打中 / 劈下的那一下从当中戳出去的又细又密的线(长短 / 有没有按扇区定), size = (从多远起, 到多远), 冒出来 span 秒就散
// life > 0 的是一次性的(和 SkillFx.LIFETIMES 是同一个数), 后半程淡出去; life = 0 的一直播, 按 k 收
#include "common.gdshaderinc"

uniform float t = 0.0;                       // 活了几秒
uniform float k = 1.0;                       // 收尾: 1 = 完整, 宿主放开之后退到 0
uniform float since_beat = -1.0;             // 离上一次宿主打了一下过了几秒(没有过是 -1)
uniform int kind = 0;
uniform vec2 center = vec2(0.0, 0.0);        // 原点在四边形里的位置
uniform vec4 color : source_color = vec4(1.0, 0.88, 0.6, 1.0);      // 主色(光晕 / 深色那一层)
uniform vec4 color2 : source_color = vec4(1.0, 0.96, 0.84, 1.0);    // 亮一点的那一层(线 / 芯)
uniform vec2 size = vec2(120.0, 48.0);
uniform float strength = 0.5;
uniform float squash = 0.4;
uniform float span = 0.3;
uniform float dark = 0.0;
uniform float rim = 0.0;
uniform float life = 0.0;                    // 活几秒(0 = 一直播)
uniform float lines = 28.0;                  // 集中线: 分几个扇区(每个扇区里最多一根)

varying vec2 v_p;

void vertex() {
	v_p = VERTEX;
}

void fragment() {
	vec2 q = v_p - center;
	vec4 c = vec4(0.0);
	float fade = 1.0;
	if (life > 0.0) {
		fade = 1.0 - smoothstep(life * 0.45, life, t);
	}
	if (kind == 0) {
		// ---- 光斑: 当中最实、到边上没有了(椭圆); 要压暗的先压一层深色、描一圈边
		vec2 r = size * (0.7 + 0.3 * k);
		float rho = length(q / max(r, vec2(1.0)));
		float gd = ellipse_d(q, r);
		if (dark > 0.0) {
			float soft = 1.0 - smoothstep(-min(r.x, r.y) * 0.5, 2.0, gd);
			c = over(c, vec4(color.rgb * 0.25, soft * dark * k * fade));
		}
		if (rim > 0.0) {
			c = over(c, vec4(color.rgb, (1.0 - smoothstep(1.0, 9.0, abs(gd))) * rim * k * fade));
		}
		float blob = 1.0 - smoothstep(0.0, 1.0, rho);
		c = over(c, vec4(color2.rgb, blob * blob * strength * k * fade));
	} else if (kind == 1) {
		// ---- 冲击环: 地上的椭圆, 扩开、变细、变淡; 外头一圈更淡更宽的
		float p = ease_out(t / span);
		float rx = mix(size.x, size.y, p);
		float gd = ellipse_d(q, vec2(rx, rx * squash) * (1.0 + 0.05 * (vnoise(q * 0.05 + 2.0) - 0.5)));
		float w = mix(9.0, 3.0, p);
		c = over(c, vec4(color.rgb, (1.0 - smoothstep(w, w * 3.5, abs(gd))) * (1.0 - p) * strength * 0.55 * fade));
		c = over(c, vec4(color2.rgb, (1.0 - smoothstep(w * 0.4, w, abs(gd))) * (1.0 - p) * strength * fade));
	} else if (kind == 2) {
		// ---- 三道转着的弧(绕着一个竖着的圈, 压扁成围着裂缝的形状); 每一拍亮一点
		vec2 e = vec2(q.x / 0.62, q.y + size.y);
		float rho_e = length(e);
		float th_e = atan(e.y, e.x);
		float beat = since_beat >= 0.0 ? exp(-since_beat * 9.0) : 0.0;
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			float head = t * 3.4 + fi * 2.094395;
			float back = fract((head - th_e) / 6.2831853) * 6.2831853;
			float reach = 1.1;
			float wdt = 1.6 + 3.6 * back / reach;
			float arc = (1.0 - smoothstep(wdt * 0.4, wdt + 1.5, abs(rho_e - size.x))) * (1.0 - smoothstep(0.0, reach, back)) * step(back, reach);
			c = over(c, vec4(color2.rgb, arc * (0.75 + 0.25 * beat) * k * fade));
		}
	} else if (kind == 3) {
		// ---- 每一拍的横闪: 打的那一下最亮, 很快散掉
		float beat = since_beat >= 0.0 ? exp(-since_beat * 9.0) : 0.0;
		float cut = (1.0 - smoothstep(1.5, 4.0 + 7.0 * beat, abs(q.y + size.y))) * (1.0 - smoothstep(size.x * 1.8, size.x * 4.2, abs(q.x))) * beat * k;
		c = over(c, vec4(color2.rgb, cut * 0.9));
	} else {
		// ---- 集中线: 每个扇区一根, 位置 / 长短 / 有没有按扇区号算; 又细又密, 只在打中 / 劈下的那一下冒出来(span 秒就散), 不压过画的那一帧
		float r = length(q);
		float sector = floor((atan(q.y, q.x) + 3.14159265) / 6.2831853 * lines);
		float h1 = hash11(sector + 3.0);
		float h2 = hash11(sector * 7.0 + 1.0);
		float mid = (sector + 0.5 + (h1 - 0.5) * 0.7) / lines * 6.2831853 - 3.14159265;
		float d = abs(atan(q.y, q.x) - mid);
		float from = size.x;
		float to = from + (size.y - size.x) * (0.35 + 0.65 * h2);
		float along = clamp((r - from) / max(to - from, 1.0), 0.0, 1.0);
		float w = 0.009 * (0.6 + 0.4 * h2) * (0.35 + 0.65 * along);
		float line = (1.0 - smoothstep(w * 0.3, w, d)) * step(from, r) * (1.0 - smoothstep(to * 0.8, to, r)) * step(0.38, h1);
		c = over(c, vec4(color2.rgb, line * strength * (1.0 - smoothstep(span * 0.3, span, t))));
	}
	COLOR = vec4(c.rgb * grain(q), c.a);
}
