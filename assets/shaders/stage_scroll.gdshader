shader_type canvas_item;
render_mode unshaded;

// 整幅墙面用一张连续的网格取样，跨屏处没有相邻两个矩形的舍入误差。
uniform vec4 wall;
uniform vec2 apron;
uniform vec2 span;
uniform float center;
uniform vec4 wings;
uniform bool arcade;
uniform vec4 vista;
uniform vec2 shift;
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
	uv.y = uv.y < 0.0 ? -uv.y * 0.49 : uv.y;
	float flank = max(wings.x - uv.x, uv.x - wings.w);
	// 柱心留有重叠区域。拱窗同向衔接，避免神像、旗帜和树影出现镜面对称。
	float other = 0.0;
	float weight = 0.0;
	float feather = 0.012;
	if (arcade && flank > -feather) {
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
	vec3 color = textureLod(TEXTURE, (wall.xy + pixel) * TEXTURE_PIXEL_SIZE, 0.0).rgb * tint.rgb;
	if (weight > 0.0) {
		vec2 adjacent = vec2(other * wall.z, pixel.y) + wall.xy;
		color = mix(color, textureLod(TEXTURE, adjacent * TEXTURE_PIXEL_SIZE, 0.0).rgb * tint.rgb, weight);
	}
	color *= 1.0 - smoothstep(0.0, 0.54, flank) * 0.115;
	color = mix(color, vec3(0.09, 0.13, 0.22), min(0.86, above * 1.35));
	// 墙脚下沿借用几像素原画投影，渐隐到脚下的瓦片。两幅画始终有重叠。
	float alpha = 1.0 - smoothstep(1.5, apron.x, local.y);
	COLOR = vec4(color, tint.a * alpha);
}
