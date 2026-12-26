shader_type canvas_item;
render_mode unshaded;
#include "regional.gdshaderinc"

// 带切角的铸铁踏板。方铆钉压在沉孔里，亮边朝向炉口。
float chamfer(vec2 margin, float cut) {
	return min(min(margin.x, margin.y), (margin.x + margin.y - cut) * 0.707);
}

vec3 rivet(vec3 color, vec2 p, float aa, float wear) {
	float pit = length(p);
	float cap = max(max(abs(p.x), abs(p.y)), (abs(p.x) + abs(p.y)) * 0.72);
	float side = clamp(0.57 + p.y * 0.21 + p.x * 0.11, 0.0, 1.0);
	color += vec3(0.28, 0.19, 0.09) * (1.0 - smoothstep(0.0, aa, abs(pit - 5.0))) * (1.0 - side);
	color = mix(color, color * 0.27, mask_at(4.6 - pit, aa));
	vec3 metal = mix(vec3(0.24,0.143,0.10), vec3(0.93,0.72,0.46), side);
	return mix(color, metal * (0.70 + 0.33 * wear), mask_at(3.15 - cap, aa));
}

void fragment() {
	vec2 fp = fwidth(ground);
	if (ground.x >= extent.x || ground.y >= extent.y) {
		discard;
	}
	vec3 tile = tile_sample(UV, TEXTURE_PIXEL_SIZE);
	vec3 point = sample_point(TEXTURE_PIXEL_SIZE, tile, fp);
	vec3 paint = textureLod(TEXTURE, point.xy, point.z).rgb;
	vec3 light = light_at(ground);
	vec2 p = ground * vec2(1.0, 1.77);
	vec2 span = cell_pixels * vec2(1.0, 0.885);
	vec2 center = (tile.xy - 0.5) * span;
	vec2 edge = 0.5 * span - abs(center);
	float aa = max(0.55, 0.90 * fp.x);
	float hammer = noise_at(p / 3.1);
	float wear = noise_at(p / 22.0) * 0.63 + hammer * 0.37;
	float face = chamfer(edge, 7.9) - (hammer - 0.5) * 1.55;
	float value = (luma(paint) - 0.237) * 0.99 + (wear - 0.5) * 0.088;
	float heat = smoothstep(0.074, 0.32, light.r - light.b);
	vec3 iron = light * vec3(0.625, 0.682, 0.777) + vec3(0.006, 0.012, 0.019);
	iron += value + vec3(0.16,0.064,0.013) * heat;
	// 两个受光方向和磨损中断的细铜边。
	float top = edge.y < edge.x ? step(center.y, 0.0) : step(center.x, 0.0) * 0.86;
	// 炉灰聚在深处，表面留下锻锤、斜擦和金属氧化的痕迹。
	float scuff = noise_at(vec2((p.x + p.y * 2.7) / 3.8, p.y / 44.0));
	float bronze = smoothstep(0.58, 0.81, wear + (scuff - 0.5) * 0.20);
	iron += vec3(0.065, 0.028, -0.021) * bronze;
	iron += (smoothstep(0.71, 0.87, scuff) - 0.08) * wear * 0.082;
	float bevel = 1.0 - smoothstep(2.0, 5.7, face);
	iron *= 1.0 + (top - 0.52) * bevel * 0.79;
	float polish = 1.0 - smoothstep(0.0, 1.5 * aa, abs(face - 3.6));
	iron += vec3(0.35, 0.225, 0.108) * polish * wear * (0.23 + top);
	// 沿炉边的散热孔。其余缝隙仅偶有暗红余烬，避开危险区的亮橙色。
	float course = floor(ground.y / (cell_pixels.y * 0.5));
	bool vent = mod(course, 6.0) == 0.0;
	float fire = smoothstep(0.43, 0.80, noise_at(p * vec2(0.013,0.022)) + (hammer - 0.5) * 0.19);
	vec3 embers = vec3(0.12,0.081,0.094) + vec3(0.58,0.202,0.042) * fire;
	iron += vec3(0.166,0.052,0.012) * exp(-face * 0.135) * fire;
	iron = mix(embers, iron, mask_at(face - 1.05, aa * 1.25));
	if (vent) {
		float bar = abs(mod(center.x + center.y * 0.29 + 6.0, 12.0) - 6.0);
		float cut = chamfer(vec2(3.4 - bar, 12.7 - abs(center.y)), 1.4);
		float band = chamfer(edge - vec2(15.0, 23.0), 6.0);
		iron = mix(iron, iron * 0.48, mask_at(band, aa) * 0.56);
		iron += vec3(0.27,0.14,0.041) * mask_at(1.3 - abs(band), aa) * wear;
		float vents = mask_at(cut, aa) * mask_at(edge.x - 23.0, aa);
		iron = mix(iron, vec3(0.145,0.066,0.066) + vec3(0.75,0.285,0.03) * (0.34 + 0.66 * fire) * smoothstep(-13.0, 7.0, center.y), vents);
	} else if (mod(tile.z, 4.0) == 0.0) {
		float mark = abs(center.x) + abs(center.y);
		float stamp = min(abs(mark - 18.0), abs(mark - 12.0));
		iron = mix(iron, iron * vec3(1.47,1.23,0.89), mask_at(1.12 - stamp, aa) * wear);
	}
	if (vent || center.x * center.y > 0.0) {
		iron = rivet(iron, edge - vec2(10.5, 11.0), aa, wear);
	}
	COLOR = finish_surface(iron);
}
