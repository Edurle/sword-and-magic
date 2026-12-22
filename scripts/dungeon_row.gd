class_name DungeonRow
extends Control
## WorldMapUI 的零件: _rebuild_rows 每个地牢建一行, 点了报 clicked, _refresh 每次同步选中 / 通关 / 锁着; 测试 / 截图从 WorldMapUI.row 拿到它
## 右边面板里地牢列表的一行: 名字、等级(比人物高的是红的), 右边是已经通关的最高难度(没通关过不写)。
## 还没解锁的地牢(没到等级 / 要通关的还没通关)整行是灰的, 左边的小圆换成一把锁。
## 点一下 = 选中这个地牢(报上去, 选不选由 WorldMapUI 决定)

signal clicked(row)

const HEIGHT := 30.0

var def: GameData.DungeonDef = null
var selected := false:
	set(value):
		selected = value
		queue_redraw()
## 鼠标停在上面
var hovered := false:
	set(value):
		hovered = value
		queue_redraw()
## 已经通关的最高一档; 一次都没通关过是 null
var cleared: GameData.DifficultyDef = null:
	set(value):
		cleared = value
		queue_redraw()
## 推荐等级比人物等级高
var too_high := false:
	set(value):
		too_high = value
		queue_redraw()
## 这个地牢还锁着(它所属的区域或它自己的解锁条件没满足)
var locked := false:
	set(value):
		locked = value
		queue_redraw()

var _bg := StyleBoxFlat.new()
var _frame := StyleBoxFlat.new()

func _init() -> void:
	custom_minimum_size = Vector2(0.0, HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))
	_bg.set_corner_radius_all(5)
	_bg.bg_color = Color(0.10, 0.11, 0.16, 0.95)
	_frame.set_corner_radius_all(5)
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
	_bg.bg_color = Color(0.10, 0.11, 0.16, 0.95).lerp(UiKit.KEY, 0.14 if selected else (0.06 if hovered else 0.0))
	draw_style_box(_bg, r)
	_frame.bg_color = Color.TRANSPARENT
	_frame.border_color = Color(UiKit.KEY, 0.9) if selected else Color(1, 1, 1, 0.10 if hovered else 0.0)
	draw_style_box(_frame, r.grow(-0.75))
	if def == null:
		return
	var font := UiKit.font()
	var text_color: Color = MapView.LOCKED_TEXT if locked else UiKit.TEXT
	# 左边的小圆: 和地图上的标记一个意思(通关过的最高难度的颜色); 锁着的是一把锁
	if locked:
		UiKit.draw_lock(self, Vector2(13.0, HEIGHT * 0.5 + 5.0), MapView.LOCKED_TEXT)
	else:
		draw_circle(Vector2(13.0, HEIGHT * 0.5), 5.0, cleared.color if cleared != null else MapView.UNCLEAR)
	draw_string(font, Vector2(25.0, 20.0), I18n.t(def.display_name), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, text_color)
	if cleared != null:
		draw_string(font, Vector2(r.size.x - 96.0, 20.0), I18n.t(cleared.display_name).to_upper(), HORIZONTAL_ALIGNMENT_RIGHT, 44.0, 11, cleared.color)
	var lv_color: Color = MapView.LOCKED_TEXT if locked else (UiKit.BAD if too_high else UiKit.TEXT)
	draw_string(font, Vector2(r.size.x - 50.0, 20.0), "Lv.%d" % def.level, HORIZONTAL_ALIGNMENT_RIGHT, 44.0, 13, lv_color)
