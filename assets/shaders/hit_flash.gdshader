shader_type canvas_item;

// 受击闪一下: flash = 1 时普通精灵变成 flash_color，立绘保留墨线和局部色(平时是白, 霸体挨打是黄, 见 Entity.take_hit)。
// glow 是常驻的一层染色: 霸体的角色 / 怪身上泛黄光, 一明一暗(见 Entity._process), 压在闪的下面。
// alpha 是整个精灵的透明度: 起身无敌的时候半透明地闪(见 Entity._process), 平时是 1。
// ailment_color / ailment_mix 是身上异常状态的染色(冰冻染冰蓝色、灼烧染橙色 ..., 见 Entity._sync_ailment_look): mix = 0 不染。
// 压在霸体黄光的上面、闪的下面
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float glow : hint_range(0.0, 1.0) = 0.0;
uniform bool preserve_ink = false;
uniform vec4 glow_color = vec4(1.0, 0.84, 0.36, 1.0);
uniform float alpha : hint_range(0.0, 1.0) = 1.0;
uniform vec4 ailment_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float ailment_mix : hint_range(0.0, 1.0) = 0.0;

// Entity.Rim。只补立绘外侧的透明像素，左上受光，右下压暗。限在本格，避免翻面时串到隔壁的怪物。
uniform int rim = 0;
uniform vec4 ink_uv;
uniform vec2 ink_step;
varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

float ink_mask(vec2 uv) {
	vec2 inside = step(ink_uv.xy, uv) * step(uv, ink_uv.zw);
	return inside.x * inside.y;
}

// 内置的 TEXTURE 留在 fragment 中采样，无头渲染器不能把它作为自定义采样器传参。
#define INK_AT(coord) (texture(TEXTURE, coord).a * ink_mask(coord))

void fragment() {
	// COLOR 进来的时候已经是 贴图 x 画面的 modulate: 怪物表的 tint、死亡 / 召唤物到时间的淡出(改的是 modulate 的透明度)都在它里面。
	// 从它开始算, 不然染色和淡出都不生效(以前直接取贴图, tint 一直看不出来)
	vec4 c = COLOR;
	// 立绘的常驻光和受击闪光主要落在亮部，保留暗色轮廓和异常染色。
	float weight = preserve_ink ? smoothstep(0.0, 0.75, dot(c.rgb, vec3(0.299, 0.587, 0.114))) : 1.0;
	vec3 base = mix(mix(c.rgb, glow_color.rgb, glow * weight), ailment_color.rgb, ailment_mix);
	float light = preserve_ink ? flash * (0.12 + 0.50 * weight) : flash;
	vec3 paint = mix(base, flash_color.rgb, light);
	if (rim != 0 && preserve_ink) {
		vec2 d = ink_step * (rim == 2 ? 1.45 : 2.05);
		vec2 diag = d * 0.72;
		float lit = max(INK_AT(UV + vec2(d.x, 0.0)), INK_AT(UV + vec2(0.0, d.y)));
		lit = max(lit, INK_AT(UV + diag));
		float shade = max(INK_AT(UV - vec2(d.x, 0.0)), INK_AT(UV - vec2(0.0, d.y)));
		shade = max(shade, INK_AT(UV - diag));
		float side = max(INK_AT(UV + vec2(diag.x, -diag.y)), INK_AT(UV - vec2(diag.x, -diag.y)));
		float mask = smoothstep(0.12, 0.81, max(side, max(lit, shade)));
		vec3 gold = rim == 3 ? vec3(1.0, 0.49, 0.23) : vec3(1.0, 0.88, 0.63);
		if (rim == 4) {
			gold = vec3(0.41, 1.0, 0.8);
		}
		vec3 edge = mix(vec3(0.13, 0.06, 0.12), gold, smoothstep(-0.19, 0.58, lit - shade));
		float extra = mask * max(opacity - c.a, 0.0) * (rim == 2 ? 0.53 : 0.87);
		paint = mix(paint, edge, extra / max(0.0001, c.a + extra));
		c.a += extra;
	}
	COLOR = vec4(paint, c.a * alpha);
}
