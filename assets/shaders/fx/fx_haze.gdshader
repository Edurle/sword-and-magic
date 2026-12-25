shader_type canvas_item;
// 热浪(任务 113 第三轮): 把屏幕上这块四边形底下的画面扭一扭——火球和炸开的火周围空气在抖。挂在 MeshInstance2D + QuadMesh 上。
// 读的是屏幕(画到它的时候它底下的东西都已经画好了), 所以要挂在火的后面、别的东西的前面; 中间扭得多、边上不扭(看不出四边形的边)。
// 每块热浪前的 BackBufferCopy 更新这一小块，防止多团火复用上一层背景把人物擦掉。
// 不用贴图、不用随机数, 只看 t: 同一个 t 扭得一样。
#include "common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float t = 0.0;                       // 活了几秒
uniform float k = 1.0;                       // 收尾: 1 = 完整, 宿主放开之后退到 0(扭得越来越少)
uniform float strength = 0.010;              // 最多扭多少(屏幕的 0 ~ 1 里算)
uniform vec2 size = vec2(130.0, 100.0);      // 四边形的两个半轴(像素)
uniform float rise = 3.0;                    // 噪声一秒钟往上走多快

varying vec2 v_p;

void vertex() {
	v_p = VERTEX;
}

void fragment() {
	vec2 q = v_p / size;
	float m = (1.0 - smoothstep(0.55, 1.0, dot(q, q))) * k;
	vec2 w = vec2(vnoise(q * 3.0 + vec2(0.0, -t * rise)), vnoise(q * 3.0 + vec2(5.2, 1.3 - t * rise))) - 0.5;
	COLOR = texture(screen_tex, SCREEN_UV + w * strength * m);
}
