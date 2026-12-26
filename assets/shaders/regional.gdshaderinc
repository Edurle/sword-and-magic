#include "floor_light.gdshaderinc"

// 用瓦片表的 4×4 组半砖定位原画上的 16 个四边形。UV 不决定相邻格子的亮度与外轮廓。
vec3 tile_sample(vec2 texcoord, vec2 texel) {
	vec2 p = texcoord / (texel * cell_pixels * vec2(2.0, 1.0));
	vec2 id = clamp(floor(p), vec2(0.0), vec2(3.0));
	return vec3(fract(p), id.x + 4.0 * id.y);
}

// 校正原画透视。用连续地面坐标的像素覆盖范围选 mip，避免瓦片边缘或推拉时的闪烁。
vec3 sample_point(vec2 texel, vec3 tile, vec2 footprint) {
	int id = int(tile.z);
	vec2 uv = mix(vec2(0.038, 0.065), vec2(0.962, 0.935), tile.xy);
	vec4 row = mix(north[id], south[id], uv.y);
	vec2 stride = vec2(length(row.zw - row.xy), length(south[id].xy - north[id].xy));
	vec2 scale = stride * footprint / (cell_pixels * vec2(1.0, 0.5));
	float lod = clamp(log2(max(scale.x, scale.y)), 0.0, 1.75);
	return vec3(mix(row.xy, row.zw, uv.x) * texel, lod);
}

float luma(vec3 color) {
	return dot(color, vec3(0.27, 0.62, 0.11));
}

vec2 scatter(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xx + p.yz) * p.zy);
}

float noise_at(vec2 p) {
	vec2 id = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(scatter(id).x, scatter(id + vec2(1,0)).x, f.x),
			mix(scatter(id + vec2(0,1)).x, scatter(id + vec2(1,1)).x, f.x), f.y);
}

// 有轻微磨损的轮廓。距离为正表示落在石块里面。
float mask_at(float distance_in, float aa) {
	return smoothstep(-aa, aa, distance_in);
}

vec4 finish_surface(vec3 color) {
	float shade = 1.0 - 0.24 * exp(-ground.y * 0.07) - 0.12 * exp((ground.y - extent.y) * 0.012);
	return vec4(color * tint * shade, 1.0);
}
