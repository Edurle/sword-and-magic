shader_type canvas_item;

// 受击闪一下: flash = 1 时完全变成 flash_color(平时是白, 霸体挨打是黄, 见 Entity.take_hit)。
// glow 是常驻的一层染色: 霸体的角色 / 怪身上泛黄光, 一明一暗(见 Entity._process), 压在闪的下面。
// alpha 是整个精灵的透明度: 起身无敌的时候半透明地闪(见 Entity._process), 平时是 1。
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float glow : hint_range(0.0, 1.0) = 0.0;
uniform vec4 glow_color = vec4(1.0, 0.84, 0.36, 1.0);
uniform float alpha : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 base = mix(c.rgb, glow_color.rgb, glow);
	COLOR = vec4(mix(base, flash_color.rgb, flash), c.a * alpha);
}
