uniform vec4 north[16];
uniform vec4 south[16];
uniform vec2 cell_pixels;
uniform vec2 origin;
uniform vec2 extent;
uniform sampler2D plate : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 light_rect;
uniform vec2 light_period;
uniform vec3 tint : source_color;
varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy - origin;
}

// 场景下沿只取漫反射的色调与投影，不再用它决定砖面分辨率。取样须留在本格图集内。
vec3 light_at(vec2 pos) {
	vec2 uv = 1.0 - abs(mod(pos / light_period, 2.0) - 1.0);
	vec2 tc = (light_rect.xy + clamp(uv * light_rect.zw, vec2(36.0, 22.0), light_rect.zw - vec2(36.0, 22.0))) / vec2(textureSize(plate, 0));
	// 小块高亮（比如原画里的落叶）不能放大成第二层光斑。
	vec3 c = textureLod(plate, tc, 4.0).rgb;
	vec2 d = vec2(20.0, 6.0) / vec2(textureSize(plate, 0));
	vec3 avg = (textureLod(plate, tc + d, 4.0).rgb + textureLod(plate, tc - d, 4.0).rgb
			+ textureLod(plate, tc + vec2(d.x, -d.y), 4.0).rgb + textureLod(plate, tc - vec2(d.x, -d.y), 4.0).rgb) * 0.25;
	return mix(avg, clamp(c, avg - 0.04, avg + 0.04), 0.28);
}
