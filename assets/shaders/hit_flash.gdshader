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

void fragment() {
	// COLOR 进来的时候已经是 贴图 x 画面的 modulate: 怪物表的 tint、死亡 / 召唤物到时间的淡出(改的是 modulate 的透明度)都在它里面。
	// 从它开始算, 不然染色和淡出都不生效(以前直接取贴图, tint 一直看不出来)
	vec4 c = COLOR;
	// 立绘的常驻光和受击闪光主要落在亮部，保留暗色轮廓和异常染色。
	float weight = preserve_ink ? smoothstep(0.0, 0.75, dot(c.rgb, vec3(0.299, 0.587, 0.114))) : 1.0;
	vec3 base = mix(mix(c.rgb, glow_color.rgb, glow * weight), ailment_color.rgb, ailment_mix);
	float light = preserve_ink ? flash * (0.12 + 0.50 * weight) : flash;
	COLOR = vec4(mix(base, flash_color.rgb, light), c.a * alpha);
}
