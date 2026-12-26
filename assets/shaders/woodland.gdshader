shader_type canvas_item;
render_mode unshaded;
#include "regional.gdshaderinc"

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

// 沿叶脉削尖、两侧分别上色。叶尖上卷，根部贴在砖缝里。
vec3 frond(vec3 stone, vec2 p, vec2 tip, float width, vec3 green, float aa) {
	float t = dot(p, tip) / dot(tip, tip);
	float h = clamp(t, 0.0, 1.0);
	float side = dot(p, normalize(vec2(-tip.y, tip.x))) - 5.5 * h * (1.0 - h);
	float blade = 4.0 * h * (1.0 - h) * width;
	float leaf = mask_at(blade - abs(side), aa) * mask_at(0.5 - abs(t - 0.5), 0.05);
	return mix(stone, green * (0.64 + h * 0.54 + 0.2 * smoothstep(-aa, aa, side)), leaf);
}

void fragment() {
	vec2 fp = fwidth(ground);
	if (ground.x >= extent.x || ground.y >= extent.y) {
		discard;
	}
	vec2 code = UV / (TEXTURE_PIXEL_SIZE * cell_pixels);
	float length_cells = code.x < 1.0 ? 1.0 : (code.x < 3.0 ? 2.0 : 3.0);
	float start = code.x < 1.0 ? 0.0 : (code.x < 3.0 ? 1.0 : 3.0);
	vec3 tile = vec3((code.x - start) / length_cells, fract(code.y), clamp(floor(code.y), 0.0, 15.0));
	vec3 point = sample_point(TEXTURE_PIXEL_SIZE, tile, fp * vec2(2.0 / length_cells, 1.0));
	vec3 paint = textureLod(TEXTURE, point.xy, point.z).rgb;
	vec3 light = stone_tone.a > 0.0 ? stone_light() : light_at(ground);
	vec2 p = ground * vec2(1.0, 1.92);
	float aa = max(0.55, fp.x * 0.98);
	float lichen = noise_at(p * 0.046);
	float tuft = noise_at(p * 0.176);
	float fine = noise_at(p * 0.42);
	float shade = noise_at(p * 0.0097);
	float grit = tuft * 0.56 + fine * 0.44;
	float cluster = shade + (lichen - 0.5) * 0.54 + (grit - 0.5) * 0.58;
	// 石板边缘参差不齐，角部被草根顶起；草甸跨过格边，墙边更厚。
	vec2 half_size = cell_pixels * vec2(0.25 * length_cells, 0.48);
	vec2 center = (tile.xy - 0.5) * half_size * 2.0;
	float radius = 4.0 + 6.5 * fract(tile.z * 0.71);
	vec2 q = abs(center) - half_size + radius;
	float edge = radius - length(max(q, vec2(0))) - min(max(q.x, q.y), 0.0);
	float rounding = 0.63 + fract(tile.z * 0.621) * 0.67;
	float stone = edge - rounding + (lichen - 0.5) * 3.6 + (grit - 0.5) * 2.1;
	float root = smoothstep(0.42, 0.89, cluster);
	float growth = cluster + 0.40 * exp(-ground.y / 30.0) + 0.26 * exp((ground.y - extent.y) / 23.0);
	float moss = max(mask_at(root * 10.0 - stone, aa) * smoothstep(0.25, 0.60, growth), smoothstep(0.78, 1.045, growth));
	// 以林间原画的色块表现磨损、缺口和叶影，压低被阳光直射的原图亮斑。
	float lum = luma(light);
	float value = clamp(luma(paint) - 0.348, -0.184, 0.24);
	vec3 rock = mix(light, vec3(1.03,0.97,0.79) * lum, mix(0.46, 0.12, stone_tone.a)) * 0.90;
	rock += value * 0.59 + (grit - 0.5) * 0.071;
	float top_edge = 1.0 - smoothstep(0.3,4.5,stone);
	float bevel = top_edge * mix(-0.18, 0.125, smoothstep(-0.95,0.4,-center.y / half_size.y));
	rock *= 1.0 + bevel;
	vec3 soil = vec3(0.223,0.244,0.13) * (0.86 + 0.48 * lum);
	rock = mix(soil, rock, mask_at(stone, aa * 1.45));
	vec3 green = mix(vec3(0.125,0.21,0.078), vec3(0.49,0.61,0.21), smoothstep(0.15,0.89,grit * 0.69 + lichen * 0.31));
	green *= (0.57 + 0.61 * lum) * (0.85 + 0.18 * smoothstep(0.0, 7.0, edge));
	// 背阴的石缝随冷光转向青苔，避免湖岸和矿洞里大片草绿。
	float cool = stone_tone.a * smoothstep(0.025, 0.21, stone_tone.b - stone_tone.r);
	green = mix(green, vec3(0.28, 0.89, 0.86) * green.g, cool * 0.92);
	vec3 color = mix(rock, green, moss * (0.94 - cool * 0.22));
	// 潮湿的苔缘下压一层阴影。
	color *= 1.0 - 0.29 * moss * (1.0 - moss) - 0.06 * (1.0 - smoothstep(0.1, 7.0, stone));
	// 不跟镜头走的树影和斑驳日光。
	float canopy = noise_at((p + 32.0 * lichen) / 165.0);
	color *= 0.84 + 0.217 * smoothstep(0.32,0.65,canopy);
	color += vec3(0.108,0.095,0.05) * smoothstep(0.61, 0.74, canopy + (tuft - 0.5) * 0.11);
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
	// 每处孢子草从同一条横缝生长，叶片可自然探到相邻砖上。
	vec2 patch_size = cell_pixels * vec2(1.24, 1.92);
	vec2 at = p + vec2(0.0, half_size.y * 2.0);
	vec2 seed = scatter(floor(at / patch_size) + vec2(17.0, 46.0));
	vec2 sprout = mod(at, patch_size) - patch_size * vec2(0.28 + 0.44 * seed.x, 0.5);
	if (seed.y > 0.57 && abs(sprout.x) < 27.0 && abs(sprout.y) < 28.0) {
		sprout.x *= seed.x > 0.5 ? -1.0 : 1.0;
		sprout *= 0.81 + seed.x * 0.48;
		vec3 bud = mix(vec3(0.22,0.42,0.19), vec3(0.70,0.72,0.17), seed.x) * (0.64 + 0.62 * lum);
		color *= 0.69 + 0.31 * smoothstep(0.0, 1.0, length(sprout / vec2(18.0, 6.0)));
		color = frond(color, sprout, vec2(-17,-7), 2.8, bud, aa);
		color = frond(color, sprout, vec2(5,-17), 2.45, bud, aa);
		color = frond(color, sprout, vec2(18,-6), 3.3, bud, aa);
		color = frond(color, sprout, vec2(-7,-13), 2.95, bud * 1.19, aa);
		if (seed.y > 0.885) {
			vec2 petal = sprout - vec2(2.0, -13.0);
			float dist = length(petal);
			float flower = 3.3 + 0.95 * cos(atan(petal.y, petal.x + 0.0001) * 5.0);
			color = mix(color, vec3(0.98,0.94,0.76), mask_at(flower - dist, aa));
			color = mix(color, vec3(1.0,0.64,0.135), mask_at(1.72 - dist, aa));
		}
	}
	// 风吹落的叶片跨过几条砖缝。暗部和叶片一起固定在房间里。
	vec2 litter = p / vec2(169.0, 153.0) + vec2(0.17, 0.33);
	vec2 wind = scatter(floor(litter) + vec2(11.4, 12.2));
	if (wind.x > 0.54) {
		vec2 pos = (fract(litter) - (0.22 + wind * 0.56)) * vec2(169.0, 153.0);
		float lean = wind.y > 0.5 ? 1.0 : -1.0;
		vec2 dir = vec2(-13.0 - 5.0 * wind.y, lean * 11.0);
		vec3 leaf = mix(vec3(0.69,0.7,0.23), vec3(0.95,0.68,0.18), wind.y) * (0.76 + 0.34 * lum);
		leaf = mix(leaf, foliage.rgb * (0.7 + 0.42 * wind.y), foliage.a);
		color = frond(color, pos - vec2(1.0,1.5), dir, 4.9, color * 0.54, aa);
		color = frond(color, pos, dir, 4.85, leaf, aa);
		if (wind.x > 0.77) {
			color = frond(color, pos - vec2(9.0,4.0), vec2(9.5,-4.5), 3.1, leaf * 0.89, aa);
		}
	}
	COLOR = finish_surface(color);
}
