extends CanvasLayer
## HUD: 左上操作说明, 右上实时状态, 底部规则说明。

var battle: BattleSpace = null
var player: Player = null

var _root: Control
var _labels: Dictionary = {}
var _hp_fill: ColorRect

func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_help()
	_build_status()
	_build_rule()

func _process(_delta: float) -> void:
	if battle == null or player == null or not is_instance_valid(player):
		return
	var lane := battle.arena.lane_of(player.global_position.y)
	_set_label("lane", "Lane   Y%d / %d" % [lane, battle.arena.get_lane_count()])
	_set_label("lanes", battle.arena.describe_lanes())
	_set_label("height", "Height above ground   %d px %s" % [roundi(player.height), "(airborne)" if player.is_airborne() else "(grounded)"])
	_set_label("hits", "Hits dealt  %d      taken  %d" % [battle.hits_dealt, battle.hits_taken])
	_set_label("miss", "Attacks passed through other lanes  %d" % [battle.lane_miss_count])
	_set_label("toggles", "Debug draw %s" % ("ON" if battle.debug_draw else "OFF"))
	_set_label("hp", "%d / %d" % [maxi(player.hp, 0), player.max_hp])
	_hp_fill.size.x = 200.0 * clampf(float(player.hp) / player.max_hp, 0.0, 1.0)

func _set_label(key: String, text: String) -> void:
	if _labels.has(key):
		_labels[key].text = text

# ---------------------------------------------------------------- 构建
func _build_help() -> void:
	var box := _panel(false, 480)
	_title(box, "LANE × SPRITE-BBOX   COLLISION DEMO")
	_label(box, "", "Y axis (depth) split into lanes  ·  collider = sprite bounding box  ·  configure on the Arena node", Color("9aa6bf"))
	_spacer(box, 10)
	_label(box, "", "Move        WASD / Arrows        X = left/right,  Y = depth")
	_label(box, "", "Jump         Space")
	_label(box, "", "Attack     J        (air attack: J while jumping)")
	_spacer(box, 10)
	_label(box, "", "F1  debug draw        R  reset", Color("ffd96a"))

func _build_status() -> void:
	var box := _panel(true, 360)
	_title(box, "PLAYER")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.custom_minimum_size = Vector2(202, 12)
	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.3, 0.95, 0.4)
	_hp_fill.position = Vector2(1, 1)
	_hp_fill.size = Vector2(200, 10)
	bg.add_child(_hp_fill)
	row.add_child(bg)
	_label(row, "hp", "100 / 100")
	_spacer(box, 8)
	_label(box, "lane", "Lane   Y0 / 8", Color("ffd96a"), 22)
	_label(box, "lanes", "", Color("9aa6bf"), 12)
	_label(box, "height", "Height above ground   0 px")
	_spacer(box, 8)
	_label(box, "hits", "Hits dealt  0      taken  0")
	_label(box, "miss", "Attacks passed through other lanes  0", Color("a0a8bb"))
	_label(box, "toggles", "Debug draw ON", Color("a0a8bb"))

func _build_rule() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -470
	panel.offset_right = 470
	panel.offset_top = -54
	panel.offset_bottom = -14
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(panel)
	var label := Label.new()
	label.text = "Hit rule:   SAME Y-LANE   AND   sprite bbox overlap          ·          jumping raises the bbox, so low attacks miss          ·          characters never block each other, only terrain does"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color("d5dbea"))
	panel.add_child(label)

func _panel(anchor_right: bool, width: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	if anchor_right:
		panel.anchor_left = 1.0
		panel.anchor_right = 1.0
		panel.offset_left = -(width + 16)
		panel.offset_right = -16
		panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	else:
		panel.offset_left = 16
		panel.offset_right = 16 + width
		panel.grow_horizontal = Control.GROW_DIRECTION_END
	panel.offset_top = 16
	_root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	panel.add_child(box)
	return box

func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.1, 0.86)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	return sb

func _title(parent: VBoxContainer, text: String) -> void:
	_label(parent, "", text, Color("ffd96a"), 18)

func _label(parent: Container, key: String, text: String, color := Color("e1e6f0"), size := 14) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	if key != "":
		_labels[key] = label
	return label

func _spacer(parent: VBoxContainer, height: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	parent.add_child(c)
