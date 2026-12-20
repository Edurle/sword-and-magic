shader_type canvas_item;

// 失明的遮罩(任务 83, 占位的画面): 盖在整个画面上的一块控件用的(见 Blindfold)——圆心附近是透明的(看得见),
// 从 radius 到 radius + soft 渐渐黑下去, 更远是 darkness 那么黑。位置都按这个控件的像素算(VERTEX 是控件里的局部像素坐标)
uniform vec2 center = vec2(640.0, 360.0);
uniform float radius = 170.0;
uniform float soft = 110.0;
uniform float darkness : hint_range(0.0, 1.0) = 0.95;

varying vec2 v_pos;

void vertex() {
	v_pos = VERTEX;
}

void fragment() {
	float d = clamp((length(v_pos - center) - radius) / max(soft, 0.001), 0.0, 1.0);
	COLOR = vec4(0.0, 0.0, 0.0, d * darkness);
}
