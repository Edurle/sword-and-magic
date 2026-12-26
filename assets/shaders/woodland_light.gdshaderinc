// 石缝、落叶和镶纹均在地图坐标中取样。默认值保留区域通用地面。
uniform vec4 stone_tone : source_color = vec4(0.0);
uniform vec4 foliage : source_color = vec4(0.0);
uniform sampler2D mosaic : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 inset;
uniform vec3 seal = vec3(0.0);

// 双层背景图集只在墙脚留一条窄带。限制采光范围和 mip，避开下方另一幅场景。
vec3 stone_light() {
	vec2 phase = 1.0 - abs(mod(ground / light_period, 2.0) - 1.0);
	vec2 center = light_rect.xy + vec2(mix(36.0, light_rect.z - 36.0, phase.x), light_rect.w * 0.5);
	vec2 size = vec2(textureSize(plate, 0));
	float level = clamp(floor(log2(light_rect.w * 0.28)), 1.0, 4.0);
	vec3 mid = textureLod(plate, center / size, level).rgb;
	vec2 off = vec2(20.0, 0.0);
	vec3 side = textureLod(plate, (center - off) / size, level).rgb + textureLod(plate, (center + off) / size, level).rgb;
	return stone_tone.rgb * clamp(0.62 + 0.66 * luma((mid + side) / 3.0), 0.80, 1.14);
}

vec3 inlay(vec3 color, vec2 fp, float lum, float value, float stone) {
	// 镶纹铺在砖面之下，露出石缝和磕碰，避免看起来像在倒计时的攻击圈。
	float diameter = seal.z;
	if (diameter > 0.0) {
		vec2 local = (ground - seal.xy) * vec2(1.0, 2.0) / diameter;
		float dist = length(local);
		if (dist < 0.5) {
			vec2 uv = (inset.xy + (local + 0.5) * inset.zw) / vec2(textureSize(mosaic, 0));
			float lod = max(0.0, log2(max(0.001, 2.0 * fp.y * inset.w / diameter)));
			vec4 tile_art = textureLod(mosaic, uv, lod);
			float coverage = tile_art.a * (1.0 - smoothstep(0.482, 0.495, dist));
			vec3 aged = tile_art.rgb * (0.51 + 0.79 * lum) + vec3(0.28 * value);
			color = mix(color, aged, coverage * (0.48 + 0.34 * smoothstep(0.0, 3.8, stone)));
		}
	}
	return color;
}
