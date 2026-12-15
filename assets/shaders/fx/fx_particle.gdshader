shader_type canvas_item;
// 粒子的小图(任务 113): 每个粒子是一块方方正正的四边形, UV 0 ~ 1, 形状在这里算, 不用贴图。
// 颜色是粒子自己的(COLOR: 场景里的 color / color_ramp × 透明度), 这里只决定形状的透明度和当中学的深浅。
// 用法: CPUParticles2D 不写贴图(SkillFx 给它一张 2 x 2 的白图), 挂一份这份着色器的材质, scale_amount 写成想要几个像素的一半
#include "common.gdshaderinc"

uniform int shape = 0;   // 0 柔和的圆点 / 1 四角的星芒(会闪)/ 2 细长的光丝(顺着粒子的 y 轴)/ 3 冰晶的碎片 / 4 边清楚的圆珠 / 5 烟团
uniform float t = 0.0;   // 这个特效活了几秒

void fragment() {
	vec2 p = UV * 2.0 - 1.0;     // -1 ~ 1, 中心是 0
	float a = 0.0;
	float light = 1.0;           // 当中比边上亮多少
	if (shape == 0) {
		float r = length(p);
		a = pow(clamp(1.0 - r, 0.0, 1.0), 1.5);
		light = 0.7 + 0.6 * clamp(1.0 - r * 1.8, 0.0, 1.0);
	} else if (shape == 1) {
		float tw = 0.5 + 0.5 * tri(t * 1.9 + UV.x * 9.0 + UV.y * 4.0);
		float nx = max(0.0, 1.0 - abs(p.x) * 15.0) * (1.0 - smoothstep(0.75, 1.0, abs(p.y)));
		float ny = max(0.0, 1.0 - abs(p.y) * 15.0) * (1.0 - smoothstep(0.75, 1.0, abs(p.x)));
		float core = pow(clamp(1.0 - length(p) * 2.6, 0.0, 1.0), 1.4);
		a = clamp(nx * tw + ny * tw + core, 0.0, 1.0);
		light = 0.6 + 0.7 * core;
	} else if (shape == 2) {
		float w = (1.0 - abs(p.y)) * 0.22;
		a = smoothstep(w + 0.1, w * 0.3, abs(p.x)) * smoothstep(1.0, 0.1, abs(p.y));
		light = 0.7 + 0.6 * (1.0 - abs(p.x) / max(w, 0.05));
	} else if (shape == 3) {
		// 六边的碎片: 上头尖、下头平, 当中一道亮
		float body = 1.0 - smoothstep(0.0, 0.08, abs(p.x) * 1.6 - (0.9 - p.y) * 0.9) - smoothstep(0.9, 1.0, p.y);
		a = clamp(body, 0.0, 1.0);
		float glint = 1.0 - smoothstep(0.0, 0.12, abs(p.x + 0.12 + p.y * 0.2));
		light = 0.75 + 0.5 * glint;
	} else if (shape == 4) {
		float r = length(p);
		a = 1.0 - smoothstep(0.72, 0.86, r);
		light = 0.75 + 0.5 * clamp(1.0 - length(p - vec2(-0.25, -0.3)) * 2.2, 0.0, 1.0);
	} else {
		float r = length(p);
		float n = fbm(p * 2.2 + vec2(3.1, 1.7));
		a = smoothstep(0.95, 0.25, r + (n - 0.5) * 0.7) * 0.85;
		light = 0.82 + 0.32 * n;
	}
	COLOR = vec4(COLOR.rgb * min(light, 1.0), COLOR.a * a);
}
