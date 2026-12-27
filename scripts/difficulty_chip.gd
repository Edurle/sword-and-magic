class_name DifficultyChip
extends Control
## WorldMapUI 的零件: _build_chips 一档难度建一块, 点了报 clicked, _refresh 每次同步选中 / 锁着; 测试 / 截图从 WorldMapUI.chip 拿到它
## 一档难度的块: 名字用这一档的颜色, 下面是这一档里怪物的等级。选中的用这一档的颜色填底;
## 没解锁的变暗、画一把锁(点它没用, 原因写在面板下面): 这一档没通关过, 或者地牢自己还锁着; 怪物等级比人物高的时候等级是红的

signal clicked(chip)

const HEIGHT := 54.0
const DIM := Color(0.55, 0.58, 0.68)

var difficulty: GameData.DifficultyDef = null
## 这一档里怪物的等级
var level := 1:
	set(value):
		level = value
		queue_redraw()
var selected := false:
	set(value):
		selected = value
		queue_redraw()
var locked := false:
	set(value):
		locked = value
		queue_redraw()
var hovered := false:
	set(value):
		hovered = value
		queue_redraw()
var too_high := false:
	set(value):
		too_high = value
		queue_redraw()

var _bg := StyleBoxFlat.new()
var _frame := StyleBoxFlat.new()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))
	_bg.set_corner_radius_all(4)
	_bg.bg_color = Color(0.10, 0.11, 0.16, 0.95)
	_frame.set_corner_radius_all(3)
	_frame.set_border_width_all(1)

func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		clicked.emit(self)

func _set_hover(over: bool) -> void:
	hovered = over

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var tint: Color = difficulty.color.lightened(0.15) if difficulty != null and not locked else DIM
	_bg.bg_color = Color(0.10, 0.11, 0.16, 0.95).lerp(tint, 0.26 if selected else (0.12 if hovered else 0.0))
	draw_style_box(_bg, r)
	_frame.bg_color = Color.TRANSPARENT
	_frame.border_color = Color(tint, 1.0 if selected else (0.8 if hovered else 0.31))
	_frame.set_border_width_all(2 if selected else 1)
	draw_style_box(_frame, r.grow(-1.5))
	if difficulty == null:
		return
	var font := UiKit.font()
	var cx := r.get_center().x
	if selected:
		draw_line(Vector2(8, 2), Vector2(size.x - 8, 2), tint, 3)
		UiKit.draw_compass(self, Vector2(cx, 2), 6, tint)
	_text(font, Vector2(cx, 22), I18n.t(difficulty.display_name), 14, WardrobeTrim.LIGHT if selected else tint)
	var lv := "Lv.%d" % level
	var color := DIM if locked else (UiKit.BAD if too_high else WardrobeTrim.TEXT)
	if locked:
		# 一把小锁摆在等级后面
		var w := font.get_string_size(lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		UiKit.draw_lock(self, Vector2(cx + w * 0.5 + 4, 43), DIM, 0.86)
	_text(font, Vector2(cx - 5 if locked else cx, 43), lv, 12, color, 60.0)

## 居中的一行带黑边的字: 基线在 at, 在 at.x 两侧各 half 宽的范围里居中
func _text(font: Font, at: Vector2, text: String, px: int, color: Color, half := 400.0) -> void:
	var pos := Vector2(at.x - half, at.y)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, px, 3, Color(0, 0, 0, 0.85))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, px, color)
