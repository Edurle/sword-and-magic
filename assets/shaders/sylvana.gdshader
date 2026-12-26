shader_type canvas_item;
render_mode unshaded;
#include "regional.gdshaderinc"
#include "woodland_light.gdshaderinc"

uniform sampler2D ground_paint : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 paint_rect;
uniform vec2 paint_span;
uniform bool organic;
uniform float wet;
uniform sampler2D debris : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 debris_rect = vec4(0.0);

vec3 sample_floor(vec2 uv, float lod) {
	// 缩小时也留在图集的本格内，裁区以砖缝的中线为界。
	vec2 px = paint_rect.xy + uv * paint_rect.zw;
	return textureLod(ground_paint, px / vec2(textureSize(ground_paint, 0)), lod).rgb;
}

vec3 surface_at(vec2 p, float lod) {
	vec2 at = p / paint_span;
	if (!organic) {
		// 每组板材沿横缝错开半幅，左右在完整的板内折返。
		float x = at.x + floor(at.y) * 0.5 + 0.19;
		float u = 1.0 - abs(mod(x, 2.0) - 1.0);
		return sample_floor(vec2(mix(0.003, 0.997, u), fract(at.y)), lod);
	}
	// 岩石和树根没有水平接缝。让交界绕过石片，在画幅两端各留一段重合带。
	vec2 warp = vec2(noise_at(p / vec2(180.0, 89.0)), noise_at(p / vec2(113.0, 96.0))) - 0.5;
	vec2 uv = fract(at + warp * vec2(0.034, 0.098) + vec2(0.12, 0.23));
	vec2 blend = smoothstep(vec2(0.0), vec2(0.042, 0.087), uv);
	vec2 pos = vec2(0.005) + uv * vec2(0.946, 0.91);
	vec3 paint = sample_floor(pos, lod);
	if (blend.x < 1.0) {
		paint = mix(sample_floor(pos + vec2(0.946, 0.0), lod), paint, blend.x);
	}
	if (blend.y < 1.0) {
		vec2 lower = pos + vec2(0.0, 0.91);
		vec3 edge = sample_floor(lower, lod);
		if (blend.x < 1.0) {
			edge = mix(sample_floor(lower + vec2(0.946, 0.0), lod), edge, blend.x);
		}
		paint = mix(edge, paint, blend.y);
	}
	return paint;
}

// 倒影留在湿地和湖岸的水迹里，按世界坐标取后墙的倒像，不随视差漂移。
vec3 reflection(vec3 base, vec2 p) {
	float broken = noise_at(p / vec2(54.0, 3.8));
	float water = noise_at(p / vec2(204.0, 54.0)) + 0.16 * noise_at(p / vec2(68.0, 11.0)) + 0.056 * broken;
	float mask = smoothstep(0.72, 0.83, water);
	vec2 coord = vec2((ground.x - extent.x * 0.5) / 1400.0 + 0.5, ground.y / 540.0);
	coord = 1.0 - abs(mod(coord, 2.0) - 1.0);
	vec2 px = vec2(coord.x * light_rect.z, light_rect.y - 28.0 - coord.y * 336.0) + (broken - 0.5) * vec2(16.0, 39.0);
	vec3 reflected = textureLod(plate, px / vec2(textureSize(plate, 0)), 2.65).rgb;
	float rim = smoothstep(0.708, 0.726, water) * (1.0 - smoothstep(0.726, 0.75, water));
	return mix(base, reflected * 0.88 + vec3(0.09, 0.14, 0.18), mask * wet) + vec3(0.34, 0.4, 0.41) * wet * rim * broken;
}

// 仅在后沿和前沿落少量花瓣或碎屑。投影、翻转和疏密与格子编号固定，不读时间或相机。
vec3 scatter_edges(vec3 color, vec2 fp) {
	bool back = ground.y < 65.0;
	float edge = back ? ground.y : extent.y - ground.y;
	if (edge > 65.0 || debris_rect.z <= 0.0) {
		return color;
	}
	float lane = back ? 0.0 : 1.0;
	float x = ground.x + lane * 84.0;
	vec2 random_pair = scatter(vec2(floor(x / 294.0), lane) + vec2(7.33, 2.93));
	float width = 79.0 + random_pair.y * 94.0;
	float height = width * debris_rect.w / debris_rect.z * 0.78;
	vec2 d = vec2(mod(x, 294.0) - 86.0 - 117.0 * random_pair.x, edge - 25.0 - random_pair.y * 14.0);
	d.x *= random_pair.x < 0.5 ? -1.0 : 1.0;
	d.y *= back ? 1.0 : -1.0;
	vec2 uv = d / vec2(width, height) + 0.5;
	if (uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0) {
		vec2 at = (debris_rect.xy + uv * debris_rect.zw) / vec2(textureSize(debris, 0));
		float lod = clamp(log2(fp.y * debris_rect.w / height), 0.0, 3.4);
		vec4 chip = textureLod(debris, at, lod);
		color = mix(color, chip.rgb * (0.63 + 0.47 * luma(color)), chip.a * 0.89);
	}
	return color;
}

void fragment() {
	vec2 fp = fwidth(ground);
	if (ground.x >= extent.x || ground.y >= extent.y) {
		discard;
	}
	vec2 stride = fp * paint_rect.zw / paint_span;
	float lod = clamp(log2(max(stride.x, stride.y)), 0.0, 2.0);
	vec3 paint = surface_at(ground, lod);
	vec3 light = stone_light();
	float lum = luma(light);
	vec2 p = ground * vec2(1.0, 1.92);
	float shade = noise_at(p / 149.0 + 0.24 * noise_at(p / 46.0));
	float canopy = smoothstep(0.36, 0.68, shade);
	// 留住木纹与矿脉的固有色，首领房染色更深。画面中央的亮暗变化保持柔和。
	vec3 color = mix(paint, light, seal.z > 0.0 ? 0.44 : 0.23);
	color *= 0.8 + 0.22 * canopy;
	color += mix(vec3(0.053, 0.042, 0.026), foliage.rgb * 0.06, foliage.a * 0.4) * smoothstep(0.65, 0.73, shade);
	if (wet > 0.0) {
		color = reflection(color, p);
	}
	float value = luma(paint) - lum;
	color = inlay(color, fp, lum, value * 0.52, 5.0 * smoothstep(-0.32, 0.0, value));
	COLOR = finish_surface(scatter_edges(color, fp));
}
