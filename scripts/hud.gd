extends CanvasLayer
## HUD: 左上操作说明, 右上实时状态 + 地城小地图, 底部规则说明, 房间清空 / 通关时屏幕中央的横幅。

var battle: BattleSpace = null
var player: Player = null
var dungeon: Dungeon = null:
	set(value):
		if dungeon != null and dungeon.room_cleared.is_connected(_on_room_cleared):
			dungeon.room_cleared.disconnect(_on_room_cleared)
			dungeon.dungeon_cleared.disconnect(_on_dungeon_cleared)
		dungeon = value
		if dungeon != null:
			dungeon.room_cleared.connect(_on_room_cleared)
			dungeon.dungeon_cleared.connect(_on_dungeon_cleared)
		if _minimap != null:
			_minimap.dungeon = dungeon

var _root: Control
var _labels: Dictionary = {}
var _hp_fill: ColorRect
var _minimap: Minimap
var _banner: Label
var _banner_tween: Tween

func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_help()
	_build_status()
	_build_rule()
	_build_banner()

func _process(_delta: float) -> void:
	if battle == null or player == null or not is_instance_valid(player):
		return
	var arena := player.arena
	if arena == null:
		return
	_set_label("lane", "Lane   Y%d / %d" % [arena.lane_of(player.global_position.y), arena.get_lane_count()])
	_set_label("lanes", arena.describe_lanes())
	_set_label("height", "Height above ground   %d px %s" % [roundi(player.height), "(airborne)" if player.is_airborne() else "(grounded)"])
	_set_label("hits", "Hits dealt  %d      taken  %d" % [battle.hits_dealt, battle.hits_taken])
	_set_label("miss", "Attacks passed through other lanes  %d" % [battle.lane_miss_count])
	_set_label("toggles", "Debug draw %s" % ("ON" if battle.debug_draw else "OFF"))
	_set_label("hp", "%d / %d" % [maxi(player.hp, 0), player.max_hp])
	_hp_fill.size.x = 200.0 * clampf(float(player.hp) / player.max_hp, 0.0, 1.0)
	if dungeon != null and dungeon.layout != null and dungeon.room != null:
		_set_label("room", "Room  (%d, %d)      seed  %d" % [dungeon.cell.x, dungeon.cell.y, dungeon.layout.rng_seed])
		_set_label("explored", "Explored  %d / %d" % [dungeon.visited.size(), dungeon.layout.room_count()])
		_set_label("monsters", "Monsters  %d      doors  %s" % [dungeon.room.live_monster_count(), "OPEN" if dungeon.cleared.has(dungeon.cell) else "LOCKED"])

func _set_label(key: String, text: String) -> void:
	if _labels.has(key):
		_labels[key].text = text

## 房间清空 / 通关的横幅。duration > 0 时显示这么久后淡出, 否则一直显示到下一次调用。
func show_banner(text: String, color := Color("ffd96a"), duration := 0.0) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner.modulate.a = 1.0
	if duration > 0.0:
		_banner_tween = create_tween()
		_banner_tween.tween_interval(duration)
		_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.5)

func hide_banner() -> void:
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner.modulate.a = 0.0

func _on_room_cleared(_cell: Vector2i, r: Room) -> void:
	if r.had_monsters:
		show_banner("ROOM CLEARED   ·   doors open", Color("9fe36a"), 1.8)

func _on_dungeon_cleared() -> void:
	show_banner("DUNGEON CLEAR   ·   press R for a new layout", Color("ffd96a"))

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
	_label(box, "", "Doors       walk into an open door to change room  ·  locked until the room is cleared", Color("9aa6bf"))
	_spacer(box, 6)
	_label(box, "", "F1  debug draw        R  new dungeon", Color("ffd96a"))

## 右上角一整块面板: 左列是玩家状态, 右列是小地图。
## 整体高度控制在地面(y = 336)以上, 不挡场地。
const STATUS_WIDTH := 544.0

func _build_status() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -(STATUS_WIDTH + 16)
	panel.offset_right = -16
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_top = 16
	_root.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	panel.add_child(row)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 280
	left.add_theme_constant_override("separation", 3)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 3)
	row.add_child(left)
	row.add_child(right)

	# 左列: 玩家
	_title(left, "PLAYER")
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 10)
	left.add_child(hp_row)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.custom_minimum_size = Vector2(202, 12)
	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.3, 0.95, 0.4)
	_hp_fill.position = Vector2(1, 1)
	_hp_fill.size = Vector2(200, 10)
	bg.add_child(_hp_fill)
	hp_row.add_child(bg)
	_label(hp_row, "hp", "100 / 100")
	_spacer(left, 8)
	_label(left, "lane", "Lane   Y0 / 8", Color("ffd96a"), 22)
	_label(left, "lanes", "", Color("9aa6bf"), 12)
	_label(left, "height", "Height above ground   0 px")
	_spacer(left, 8)
	_label(left, "hits", "Hits dealt  0      taken  0")
	_label(left, "miss", "Attacks passed through other lanes  0", Color("a0a8bb"))
	_label(left, "toggles", "Debug draw ON", Color("a0a8bb"))

	# 右列: 地城小地图
	_title(right, "DUNGEON")
	var map_box := CenterContainer.new()
	_minimap = Minimap.new()
	_minimap.custom_minimum_size = Vector2(220, 150)
	_minimap.dungeon = dungeon
	map_box.add_child(_minimap)
	right.add_child(map_box)
	_label(right, "room", "Room  (0, 0)", Color("ffd96a"))
	_label(right, "explored", "Explored  1 / 9")
	_label(right, "monsters", "Monsters  0      doors  OPEN")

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

func _build_banner() -> void:
	_banner = Label.new()
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_size_override("font_size", 36)
	_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_banner.add_theme_constant_override("outline_size", 8)
	_banner.anchor_left = 0.5
	_banner.anchor_right = 0.5
	_banner.anchor_top = 0.0
	_banner.anchor_bottom = 0.0
	_banner.offset_left = -520
	_banner.offset_right = 520
	# 横幅放在场地上沿(面板都在 y=290 以上, 不会互相遮挡)
	_banner.offset_top = 296
	_banner.offset_bottom = 352
	_banner.add_theme_font_size_override("font_size", 32)
	_banner.modulate.a = 0.0
	_root.add_child(_banner)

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
