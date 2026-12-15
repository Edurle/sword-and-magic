shader_type canvas_item;
// 画好的那一层(任务 113 第三轮——形状是生成的图, 动是 Godot 做的): 形状是 FxLayer 的贴图(assets/fx/sorceress/painted/), 这里只做几样逐像素的"动":
//   - 沸腾 boil: 像素按噪声挪一挪; 噪声一秒钟只换 boil_fps 次(步进的时间)——一帧一帧画出来的那种抖, 不是顺滑地流
//   - 切片 slice: 一条条横带各错开一点, 每 1/15 秒换一次(闪电劈着的噼啪)
//   - 升出来 reveal: 头 reveal 秒从下往上升出来(reveal_down = 1 是从上往下劈下来), 边是毛的、亮一条线(edge_color)
//   - 消散: t 到了 erode_from ~ erode_to 之间碎掉(erode_mode: 0 哪儿都碎 / 1 从顶上化 / 2 从外往里); melt = 1 的话宿主放开之后跟着 k 碎(冰柱化掉)
//   - 闪: 出生的头几帧 / 每一拍亮一下——往 flash_color 上靠(它是有颜色的, 不发白)
//   - 扫光 sweep: 一道斜着的高光 sweep 秒扫一遍
//   - 剪影帧 silhouette: 出生那一下的头 sil_time 秒整张压成一种颜色(sil_color)——手绘动画里重击那一帧的"闪白", 只有一两帧, 颜色留着不发白
// 缩放 / 位置 / 透明度 / 颜色是 FxLayer 在节点上动的(经 COLOR 乘进来)。t / k / since_beat 是 SkillFx 写进来的, 这里不自己算时间;
// 图上最亮的地方是画的时候就留着颜色的, 闪和边线用的颜色也都不写纯白(V3 的画风, 防过曝光)
#include "common.gdshaderinc"

uniform float t = 0.0;                       // 活了几秒
uniform float k = 1.0;                       // 收尾: 1 = 完整, 宿主放开之后退到 0
uniform float since_beat = -1.0;             // 离上一次宿主打了一下过了几秒(没有过是 -1)
uniform float boil = 0.0;                    // 沸腾: 最多挪多少(图的 0 ~ 1 里算)
uniform float boil_fps = 12.0;               // 沸腾一秒钟换几次
uniform float slice = 0.0;                   // 切片: 每条横带最多错开多少
uniform float slice_rows = 16.0;             // 切成几条
uniform float reveal = 0.0;                  // 几秒升出来(0 = 一出来就是整个)
uniform int reveal_down = 0;                 // 1 = 从上往下
uniform int erode_mode = 0;                  // 碎的先后: 0 哪儿都碎 / 1 从顶上化 / 2 从外往里
uniform float erode_from = 0.0;              // 从这几秒开始碎
uniform float erode_to = 0.0;                // 到这几秒碎完(to <= from = 不碎)
uniform int melt = 0;                        // 1 = 宿主放开之后跟着 k 碎
uniform vec4 edge_color : source_color = vec4(1.0, 0.96, 0.84, 0.9);   // 升出来 / 碎掉的那条边
uniform float edge_width = 0.05;             // 那条边多宽(图的 0 ~ 1 里算)
uniform float born_flash = 0.0;              // 出生那一下闪多少(头 3 帧最亮)
uniform float beat_flash = 0.0;              // 每一拍闪多少
uniform float flash_decay = 0.15;            // 每一拍的闪几秒散掉
uniform vec4 flash_color : source_color = vec4(1.0, 0.93, 0.7, 1.0);
uniform float sweep = 0.0;                   // 扫光几秒扫一遍(0 = 不扫)
uniform vec4 sweep_color : source_color = vec4(1.0, 0.98, 0.9, 1.0);
uniform float silhouette = 0.0;               // 剪影帧: 1 = 出生那一下的头几帧整张压成一种颜色(0 = 不压)
uniform float sil_time = 0.033;               // 压几秒
uniform vec4 sil_color : source_color = vec4(1.0, 0.9, 0.72, 1.0);

// 碎的先后: 0 的先碎, 1 的最后碎
float erode_field(vec2 uv, int mode) {
	float n = clamp((fbm(uv * 5.0) - 0.5) * 2.6 + 0.5, 0.0, 1.0);
	if (mode == 1) {
		return clamp(uv.y + (n - 0.5) * 0.55, 0.0, 1.0);
	}
	if (mode == 2) {
		float r = length((uv - 0.5) * vec2(1.0, 1.15)) * 1.5;
		return clamp(r + (n - 0.5) * 0.5, 0.0, 1.0);
	}
	return n;
}

void fragment() {
	// ---- 换一个地方取色: 沸腾(步进的时间)+ 切片(每 1/15 秒换一次)
	float tq = floor(t * boil_fps) / boil_fps;
	vec2 uv = UV;
	if (boil > 0.0) {
		vec2 w = vec2(vnoise(uv * 5.0 + vec2(tq * 3.1, 0.0)), vnoise(uv * 5.0 + vec2(7.3, tq * 2.7))) - 0.5;
		uv += w * boil;
	}
	if (slice > 0.0) {
		float band = floor(uv.y * slice_rows);
		uv.x += (hash21(vec2(band, floor(t * 15.0))) - 0.5) * slice;
	}
	// COLOR = 贴图 × FxLayer 的 modulate: 除回去拿到 modulate, 乘到挪过位置的像素上
	vec4 plain = texture(TEXTURE, UV);
	vec4 m = COLOR / max(plain, vec4(0.0001));
	vec4 tex = texture(TEXTURE, clamp(uv, vec2(0.0, 0.0), vec2(1.0, 1.0)));
	vec4 c = vec4(tex.rgb * m.rgb, tex.a * m.a);
	// ---- 升出来
	if (reveal > 0.0 && t < reveal * 1.08) {
		float p = clamp(t / reveal, 0.0, 1.0);
		float along = 1.0 - UV.y;
		if (reveal_down == 1) {
			along = UV.y;
		}
		float edge = p * (1.0 + edge_width * 3.0) - edge_width * 1.5 * vnoise(vec2(UV.x * 12.0, 4.0));
		float kept = 1.0 - smoothstep(edge - 0.012, edge + 0.012, along);
		float rim = (1.0 - smoothstep(0.0, edge_width, abs(along - edge))) * step(p, 0.999);
		c.a *= kept;
		c = over(c, vec4(edge_color.rgb, rim * edge_color.a * step(0.05, tex.a) * 0.9));
	}
	// ---- 碎掉: 按岁数的那一段, 和放开之后的 k, 取碎得多的那个
	float e = 0.0;
	if (erode_to > erode_from) {
		e = clamp((t - erode_from) / (erode_to - erode_from), 0.0, 1.0);
	}
	if (melt == 1) {
		e = max(e, 1.0 - k);
	}
	if (e > 0.0) {
		float f = erode_field(UV, erode_mode);
		float th = e * 1.15;
		float kept = smoothstep(th - 0.03, th + 0.01, f);
		float rim = (1.0 - smoothstep(0.0, edge_width, f - th)) * kept * step(0.01, e);
		c.a *= kept;
		c = over(c, vec4(edge_color.rgb, rim * edge_color.a * step(0.05, tex.a)));
	}
	// ---- 闪: 出生那一下 + 每一拍
	float flash = born_flash * exp(-t / 0.05);
	if (beat_flash > 0.0 && since_beat >= 0.0) {
		flash = max(flash, beat_flash * exp(-since_beat / flash_decay));
	}
	c.rgb = mix(c.rgb, flash_color.rgb, clamp(flash, 0.0, 1.0) * 0.85);
	// ---- 扫光: 一道斜着的亮带
	if (sweep > 0.0) {
		float ph = fract(t / sweep) * 2.4 - 0.7;
		float d = UV.x + UV.y * 0.5 - ph;
		c.rgb = min(c.rgb + sweep_color.rgb * exp(-d * d / 0.006) * 0.22, vec3(1.0));
	}
	// ---- 剪影帧: 最重的那一下的头一两帧, 整张是一种颜色(亮的地方略亮), 边缘还是图的边缘
	if (silhouette > 0.5 && t < sil_time) {
		float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
		c.rgb = sil_color.rgb * (0.72 + 0.28 * smoothstep(0.2, 0.9, lum));
	}
	COLOR = c;
}
