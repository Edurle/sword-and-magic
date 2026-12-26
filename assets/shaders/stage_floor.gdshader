shader_type canvas_item;
render_mode unshaded;

// 同一张瓦片表的三种长度，列 0 / 1–2 / 3–5。用四角坐标校正原画上每块石板的透视。
// 前后两条边各存左右两个顶点。美术原图不裁文件，不用把整片透视地面拉长。
uniform vec4 north[16];
uniform vec4 south[16];
uniform vec2 cell_pixels;
uniform vec2 origin;
uniform vec2 extent;
uniform sampler2D plate : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 light_rect;
uniform vec2 light_period;
uniform float contrast;
uniform float moss;
uniform vec3 tint : source_color;
uniform sampler2D ornament : source_color, filter_linear_mipmap, repeat_disable;
uniform float leaves;
uniform bool compass;
uniform vec4 border : source_color;
uniform vec4 seal;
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

void fragment() {
	// 用连续的地面坐标估算屏幕像素覆盖的范围。跨格的 UV 是跳变的，不能拿它计算 mip 等级。
	vec2 footprint = fwidth(ground);
	if (ground.x >= extent.x || ground.y >= extent.y) {
		discard;
	}
	vec2 code = UV / (TEXTURE_PIXEL_SIZE * cell_pixels);
	int variant = clamp(int(floor(code.y)), 0, 15);
	float span = code.x < 1.0 ? 1.0 : (code.x < 3.0 ? 2.0 : 3.0);
	float x = code.x < 1.0 ? code.x : (code.x < 3.0 ? code.x - 1.0 : code.x - 3.0);
	vec2 uv = vec2(x / span, fract(code.y));
	uv.x = mix(0.016, 0.985, uv.x);
	uv.y = mix(0.016, 0.984, uv.y);
	vec4 sides = mix(north[variant], south[variant], uv.y);
	vec2 stride = vec2(length(sides.zw - sides.xy), length(mix(south[variant].xy - north[variant].xy,
			south[variant].zw - north[variant].zw, uv.x)));
	vec2 texels = stride * footprint / (cell_pixels * 0.5 * vec2(span, 1.0));
	float lod = clamp(log2(max(texels.x, texels.y)) - 0.14, 0.0, 2.0);
	vec3 slab = textureLod(TEXTURE, mix(sides.xy, sides.zw, uv.x) * TEXTURE_PIXEL_SIZE, lod).rgb;
	float value = dot(slab, vec3(0.27, 0.62, 0.11));
	vec3 light = light_at(ground);
	if (leaves > 0.0 && moss == 0.0) {
		// 原图高饱和的黄叶由装饰层单独绘制，不留下发光的重影。
		light.b = max(light.b, light.g - 0.069);
	}
	// 原画的矿物颗粒补足砖面细节。每格抽不同石片，避免一整排复制同一道裂纹。
	vec2 grain_uv = (vec2(440.0 + mod(float(variant) * 331.0, 706.0), 65.0 + mod(float(variant) * 53.0, 92.0))
			+ vec2(uv.x * span * 85.0, uv.y * 27.0)) / vec2(textureSize(ornament, 0));
	float detail = clamp(log2(1.72 * max(footprint.x, footprint.y)), 0.0, 1.6);
	float grain = clamp(textureLod(ornament, grain_uv, detail).g - 0.693, -0.09, 0.09);
	float edge = min(uv.y, 1.0 - uv.y);
	float joint = (1.0 - smoothstep(0.0, 0.06, edge)) * (0.058 + 0.19 * abs(grain));
	float relief = (max(value - 0.8, -0.36) * 0.67 + grain * 0.55 - joint) * contrast;
	vec3 color = light + (light + 0.14) * relief;
	// 与石板共用坐标的一道细金属压边，局部磨损取自同一块石料。
	if (border.a > 0.0 && ground.y < 34.0) {
		float y = abs(ground.y - 20.0);
		float x = abs(mod(ground.x - extent.x * 0.5 + 96.0, 192.0) - 96.0);
		float diamond = x * 0.42 + y;
		float path = min(abs(y - 1.65), abs(diamond - 5.35));
		float band = max(1.0 - smoothstep(0.25, 0.93, path), 1.0 - smoothstep(1.35, 2.35, diamond));
		vec3 brass = border.rgb * (0.48 + value * 0.57 + 0.13 * sin(ground.x * 0.022));
		color *= 0.73 + 0.27 * smoothstep(0.6, 2.2, path);
		color = mix(color, brass, band * 0.87);
	}
	// 石缝的苔色来自当地草木的光斑，冷暖与室内照明随房间设定变化。
	float shade = smoothstep(0.055, 0.19, light.g - light.b);
	color = mix(color, color * vec3(0.68, 0.89, 0.34), (1.0 - smoothstep(0.48, 0.77, value)) * shade * moss);
	if (leaves > 0.0) {
		vec2 st = (ground + vec2(127.0, 9.0)) * vec2(1.72, 1.68) / vec2(textureSize(ornament, 0));
		st.x += 0.327 * floor(st.y);
		vec2 leaf_uv = fract(st);
		vec2 fade = min(leaf_uv, 1.0 - leaf_uv);
		vec3 leaf = textureLod(ornament, leaf_uv, detail).rgb;
		float mask = smoothstep(0.29, 0.51, leaf.r - leaf.b) * smoothstep(0.46, 0.74, leaf.g);
		color = mix(color, leaf, mask * leaves * smoothstep(0.0, 0.023, min(fade.x, fade.y)));
	}
	if (compass) {
		vec2 offset = ground - extent * 0.5;
		vec2 st = offset / seal.zw;
		float radius = length(st);
		if (radius < 1.07) {
			vec3 gold = textureLod(ornament, (seal.xy + offset * 1.7) / vec2(textureSize(ornament, 0)), detail).rgb;
			float metal = smoothstep(0.095, 0.186, gold.r - gold.b);
			float rim = 1.0 - smoothstep(0.009, 0.024, abs(radius - 1.0));
			color = mix(color, gold * vec3(1.12, 1.03, 0.93), max(metal, 0.75 * rim) * (1.0 - smoothstep(1.03, 1.07, radius)));
		}
	}
	// 墙脚压暗，前缘收光。锚定在房间边界，镜头推拉时不跟着人物漂移。
	float occlusion = 1.0 - 0.22 * exp(-ground.y * 0.073) - 0.115 * exp((ground.y - extent.y) * 0.011);
	COLOR = vec4(color * tint * occlusion, 1.0);
}
