// 整幅墙面用一张连续的网格取样，跨屏处没有相邻两个矩形的舍入误差。
uniform vec4 wall;
uniform vec2 apron;
uniform vec2 span;
uniform float center;
uniform vec4 wings;
uniform bool arcade;
uniform vec4 vista;
uniform vec2 shift;
#ifdef PANORAMA
uniform float haze = 0.0;
uniform sampler2D annex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D pier : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 annex_rect;
uniform vec4 pier_rect;
#endif
varying vec2 local;
varying vec4 tint;

void vertex() {
	local = VERTEX;
	tint = COLOR;
}

// 只延伸两侧的拱窗、山体等。画面中心的大钟和主树始终只取一次。
float wing(float dist, float size) {
	return size - abs(mod(dist, 2.0 * size) - size);
}

void fragment() {
	vec2 uv = (local - vec2(center + shift.x, 0.0)) / span + vec2(0.5, 1.0);
	float above = max(-uv.y, 0.0);
#ifdef PANORAMA
	// 上抬时只取檐口的浅带，逐渐虚化到顶色，不让吊桥或月亮在上方倒挂。
	float lod = 0.0;
	if (haze > 0.0) {
		float footprint = max(fwidth(uv.x) * wall.z, fwidth(uv.y) * wall.w);
		lod = clamp(log2(max(1.0, footprint)) + 0.25, 0.0, 1.8);
		lod += 3.0 * smoothstep(0.0, 0.28, above);
	}
	uv.y = uv.y < 0.0 ? above * (haze > 0.0 ? 0.16 : 0.49) : uv.y;
#else
	uv.y = uv.y < 0.0 ? -uv.y * 0.49 : uv.y;
	const float lod = 0.0;
#endif
	float flank = max(wings.x - uv.x, uv.x - wings.w);
	// 柱心留有重叠区域。拱窗同向衔接，避免神像、旗帜和树影出现镜面对称。
	float other = 0.0;
	float weight = 0.0;
	float feather = 0.012;
#ifdef PANORAMA
	bool extended = annex_rect.z > 0.0;
#else
	const bool extended = false;
#endif
	if (extended) {
		flank = abs(uv.x - 0.5) - 0.5;
	} else if (arcade && flank > -feather) {
		bool west = uv.x < 0.5;
		vec2 band = west ? wings.xy : wings.zw;
		float width = band.y - band.x;
		float d = mod(flank + feather, width) - feather;
		uv.x = west ? band.x - d : band.y + d;
		other = west ? band.y - d : band.x + d;
		weight = smoothstep(-feather, feather, d);
		if (d >= feather) {
			uv.x = other;
			weight = 0.0;
		}
	} else if (uv.x < wings.x) {
		uv.x = wings.x + wing((wings.x - uv.x) * 0.9, wings.y - wings.x);
	} else if (uv.x > wings.w) {
		uv.x = wings.w - wing((uv.x - wings.w) * 0.9, wings.w - wings.z);
	}
	if (vista.z > 0.0 && vista.w > 0.0) {
		float radius = length((uv - vista.xy) / vista.zw);
		uv.x -= shift.y / span.x * (1.0 - smoothstep(0.28, 1.0, radius));
	}
	vec2 pixel = clamp(uv * wall.zw, vec2(0.5), wall.zw + vec2(-0.5, apron.y - 0.5));
	vec3 color = textureLod(TEXTURE, (wall.xy + pixel) * TEXTURE_PIXEL_SIZE, lod).rgb * tint.rgb;
	if (weight > 0.0) {
		vec2 adjacent = vec2(other * wall.z, pixel.y) + wall.xy;
		color = mix(color, textureLod(TEXTURE, adjacent * TEXTURE_PIXEL_SIZE, lod).rgb * tint.rgb, weight);
	}
#ifdef PANORAMA
	if (extended) {
		// 主景的两个边界为 0 和 1。侧景只向外展开，既不镜像，也不挪动脚线。
		bool west = uv.x < 0.5;
		float seam = west ? uv.x : uv.x - 1.0;
		if (flank > -feather) {
			// 三屏宽时两端各取约六成，远处的地标只在一侧出现。
			vec2 at = vec2((west ? 1.0 : 0.0) + seam * 0.726, uv.y);
			vec2 pos = annex_rect.xy + clamp(at * annex_rect.zw, vec2(1.0), annex_rect.zw + vec2(-1.0, 10.0));
			vec3 wing_color = textureLod(annex, pos / vec2(textureSize(annex, 0)), lod).rgb;
			color = mix(color, wing_color * tint.rgb, smoothstep(-feather, feather, flank));
		}
		vec2 p = vec2(0.5 + seam * span.x / span.y * pier_rect.w / pier_rect.z, min(uv.y, 1.0));
		if (p.x > 0.0 && p.x < 1.0) {
			vec2 pos = pier_rect.xy + p * pier_rect.zw;
			vec4 column = textureLod(pier, pos / vec2(textureSize(pier, 0)), lod);
			float fade = smoothstep(0.0, 0.033, min(p.x, 1.0 - p.x));
			color = mix(color, column.rgb * tint.rgb, fade * smoothstep(0.52, 0.90, column.a));
		}
	}
	if (haze > 0.0) {
		float low = smoothstep(0.35, 0.98, uv.y);
		color = mix(color, vec3(0.32, 0.38, 0.46), haze * (0.34 + low * 0.66));
	}
#endif
	color *= 1.0 - smoothstep(0.0, 0.54, flank) * 0.115;
	color = mix(color, vec3(0.09, 0.13, 0.22), min(0.86, above * 1.35));
	// 墙脚下沿借用几像素原画投影，渐隐到脚下的瓦片。两幅画始终有重叠。
	float alpha = 1.0 - smoothstep(1.5, apron.x, local.y);
	COLOR = vec4(color, tint.a * alpha);
}
