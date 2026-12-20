class_name Blindfold
extends ColorRect
## 失明的遮罩(任务 83, 占位的画面): 人物身上挂着失明的时候盖在游戏画面上——身边一圈看得见, 往外暗下去, 远处全黑; 圈跟着人物走。
## HUD 建它、垫在所有面板的底下(界面画在它上面, 见 HUD._ready), 每帧 follow 一次: 人物没失明就不显示。
## 画面是着色器画的(assets/shaders/blindfold.gdshader, 圆心 / 半径 / 过渡 / 黑到什么程度都是它的参数); 这里的几个数是占位的, 以后调

const SHADER := preload("res://assets/shaders/blindfold.gdshader")
## 看得见的那一圈的半径 / 从圈边到全黑的过渡, 像素(逻辑一屏 1280 x 720; 人物看得见的高是 288——圈比人物大一圈) / 远处黑到什么程度(1 = 全黑)
const RADIUS := 170.0
const SOFT := 110.0
const DARKNESS := 0.95

var _mat: ShaderMaterial

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 四条边都贴到父节点上。要用带 offsets 的这一个: 这时候已经在场景树里、父节点有了尺寸, 只设 anchors 的那个会把偏移量算成正好抵消(控件还是 0 宽, 什么都画不出来)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("radius", RADIUS)
	_mat.set_shader_parameter("soft", SOFT)
	_mat.set_shader_parameter("darkness", DARKNESS)
	material = _mat
	visible = false

## 每帧: who 失明了就显示, 圈心挪到它身子正中在屏幕上的位置; 不然藏起来
func follow(who: Entity) -> void:
	visible = who != null and is_instance_valid(who) and who.is_blind()
	if not visible:
		return
	set_center(body_center(who))

## who 的身子正中在屏幕上的位置(世界坐标过镜头变换; 没有包围盒的时候按脚底)
func body_center(who: Entity) -> Vector2:
	var at := who.bounds.get_center() if who.bounds.has_area() else who.global_position
	return who.get_canvas_transform() * at

## 把圈心挪到屏幕上的 at: 换成这个控件里的像素坐标交给着色器
func set_center(at: Vector2) -> void:
	_mat.set_shader_parameter("center", get_global_transform().affine_inverse() * at)
