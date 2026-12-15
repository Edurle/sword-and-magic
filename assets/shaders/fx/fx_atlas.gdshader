shader_type canvas_item;
// 画好的小图当粒子(任务 113 第三轮): 贴图是横着几格的拼图(assets/fx/sorceress/painted/p_*.png), 每一粒按自己的随机数挑一格画——
// 2D 的 CPU 粒子在着色器里拿到的 INSTANCE_CUSTOM 是 (0, 活了几成, 这一粒的随机数): x 恒为 0(没有动画相位), z 是每粒不一样的随机数, 乘格数取整就是它那一格。
// 颜色是粒子自己的(COLOR: 场景里的 color_ramp × 透明度), 图只是乘上去; 不用 t
#include "common.gdshaderinc"

uniform int frames = 4;       // 横着几格
uniform float cell = 72.0;    // 一格多少像素(正方形)

varying float v_frame;        // 这一粒画第几格(INSTANCE_CUSTOM 只在 vertex 里读得到)

void vertex() {
	v_frame = floor(clamp(INSTANCE_CUSTOM.z, 0.0, 0.999) * float(frames));
}

void fragment() {
	vec4 tex = texture(TEXTURE, vec2((UV.x + v_frame) / float(frames), UV.y));
	COLOR = vec4(COLOR.rgb * tex.rgb, COLOR.a * tex.a);
}
