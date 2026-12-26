shader_type canvas_item;
render_mode unshaded;
#include "regional.gdshaderinc"

// 取最近两块冰的分界，并保留每块冰的朝向。距离在房间坐标里计算，裂纹可以穿过任意格边。
vec4 floe(vec2 p, float size) {
	vec2 u = p / size;
	vec2 base = floor(u);
	vec2 best = vec2(20.0);
	vec2 next = vec2(20.0);
	float depth = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 id = base + vec2(float(x), float(y));
			vec2 rnd = scatter(id + vec2(3.7, 1.8));
			vec2 delta = id + 0.12 + 0.76 * rnd - u;
			if (dot(delta, delta) < dot(best, best)) {
				next = best;
				best = delta;
				depth = rnd.x;
			} else if (dot(delta, delta) < dot(next, next)) {
				next = delta;
			}
		}
	}
	vec2 normal = normalize(next - best);
	return vec4(dot(best + next, normal) * 0.5 * size, normal, depth);
}

void fragment() {
	vec2 fp = fwidth(ground);
	if (ground.x >= extent.x || ground.y >= extent.y) {
		discard;
	}
	vec3 tile = tile_sample(UV, TEXTURE_PIXEL_SIZE);
	vec3 point = sample_point(TEXTURE_PIXEL_SIZE, tile, fp);
	vec3 paint = textureLod(TEXTURE, point.xy, point.z).rgb;
	float inside = smoothstep(0.0, 0.16, min(min(tile.x, 1.0-tile.x), min(tile.y, 1.0-tile.y)));
	float flecks = (luma(paint) - 0.76) * inside;
	vec2 p = ground * vec2(1.0, 1.94);
	float aa = max(0.53, fp.x * 1.05);
	float fine = noise_at(p / 4.2);
	float frost = noise_at(p / 23.0) * 0.57 + noise_at(p / 9.5) * 0.28 + fine * 0.15;
	vec2 q = p + vec2(p.y * 0.19, 0.0) + vec2(8.3, -4.8) * (frost - 0.5) + vec2(6.0,-12.0) * (noise_at(p / 41.0) - 0.5);
	vec4 plate_ice = floe(q, 141.0);
	float d = plate_ice.x;
	float sun = clamp(dot(plate_ice.yz, vec2(-0.74, -0.67)) * 0.65 + 0.46, 0.0, 1.0);
	vec3 light = light_at(ground);
	vec3 ice = light * vec3(0.75, 0.924, 0.998) + vec3(0.01, 0.035, 0.025);
	ice += (plate_ice.w - 0.5) * vec3(0.105, 0.083, 0.065) + flecks * 0.23 + (frost - 0.5) * 0.048;
	// 冰层深处的细纹和斜向反光，亮斑固定在冰下。
	float beam = noise_at(vec2((p.x + 0.69*p.y) / 88.0, p.y / 680.0));
	float streak = noise_at(vec2((p.x + 0.69*p.y) / 13.0, p.y / 380.0));
	ice += vec3(0.115, 0.136, 0.145) * (smoothstep(0.54, 0.83, beam) + 0.26 * smoothstep(0.74, 0.9, streak));
	float cracks = floe(q + vec2(49.0, 81.0) + frost * 4.8, 54.0).x;
	float thread = (1.0 - smoothstep(0.0, aa * 1.7, cracks)) * smoothstep(0.55, 0.85, frost + exp(-d * 0.05) * 0.4);
	ice += vec3(0.22, 0.24, 0.25) * thread;
	// 深蓝断层、背光面、向阳的白冰边缘。
	vec3 smooth_ice = ice;
	float width = 0.3 + frost * 1.8;
	float bevel = 1.0 - smoothstep(width, width + 4.9 + frost * 2.0, d);
	ice += vec3(0.123, 0.163, 0.193) * bevel * (0.35 + sun);
	ice += vec3(0.133, 0.115, 0.087) * (1.0 - smoothstep(0.0, aa * 1.6, abs(d - width - 0.9))) * sun;
	ice = mix(ice, ice * vec3(0.51, 0.7, 0.84), mask_at(width - d, aa));
	// 雪粉积在边缘，中央留出透明的蓝色冰面。
	float sharp = noise_at(p / 79.0) * 0.93 + frost * 0.29;
	ice = mix(smooth_ice, ice, 0.21 + 0.79 * smoothstep(0.28, 0.83, sharp));
	float bank = noise_at(p / 102.0) + (frost - 0.5) * 0.71 + fine * 0.09;
	bank += 0.34 * exp(-ground.y / 41.0) + 0.22 * exp((ground.y - extent.y) / 35.0);
	float powder = smoothstep(0.86, 0.975, bank + (noise_at(p / 2.93) - 0.5) * 0.22);
	vec3 snow = vec3(0.84, 0.906, 0.996) * (0.98 + flecks * 0.18 + (fine - 0.5) * 0.075);
	ice = mix(ice, snow, powder * 0.88);
	COLOR = finish_surface(ice);
}
