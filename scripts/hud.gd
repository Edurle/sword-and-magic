extends CanvasLayer
## HUD: 左上角是当前地点的说明(城镇 / 地牢各不相同), 右上角实时状态(在地城里还有小地图),
## 左下角的命中规则说明只在在地城里显示(底部正中是 ItemUI 的快捷栏);
## 地点名称 / 街区名称 / 房间清空 / 通关时屏幕中央的横幅。
## 切换地点时的黑屏过渡在 Game 里; 在城镇里换街区不黑屏, 由 PlaceMap 的 place_changed 通知这里。
## 文字都过 I18n.t / I18n.f(见 i18n.gd): 写死的文字记着是哪几个 Label, 换语言的时候 retranslate() 重写一遍;
## 每帧重写的那几行(_process)每次都翻译, 自己跟着换。

const HINT := UiKit.HINT
const KEY := UiKit.KEY
const TEXT := UiKit.TEXT

var battle: BattleSpace = null
var game: Game = null
var player: Player = null
var dungeon: Dungeon = null:
	set(value):
		if dungeon != null and is_instance_valid(dungeon) and dungeon.room_cleared.is_connected(_on_room_cleared):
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
var _mp_fill: ColorRect
var _minimap: Minimap
var _banner: Label
var _banner_tween: Tween
var _help: VBoxContainer
var _stats: VBoxContainer
var _dungeon_column: VBoxContainer
var _rule: PanelContainer
## 写死了文字的几个 Label(换语言的时候重写, 见 retranslate): 状态面板的两个标题、命中规则那一段
var _player_title: Label
var _dungeon_title: Label
var _rule_label: Label
## 当前所在的城镇(PlaceMap), 用来跟着换街区改说明; 在地牢里为 null
var _map: PlaceMap = null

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
	_set_label("hp", "%d / %d" % [maxi(player.hp, 0), player.max_hp])
	_hp_fill.size.x = 200.0 * clampf(float(player.hp) / player.max_hp, 0.0, 1.0)
	_set_label("mp", "%d / %d" % [floori(player.mp), player.max_mp])
	_mp_fill.size.x = 200.0 * clampf(player.mp / player.max_mp, 0.0, 1.0)
	# 分格 / 命中 / 房间的信息只有在地城里才有意义
	if dungeon == null or player.arena == null:
		return
	var arena := player.arena
	_set_label("lane", I18n.f("Lane   Y%d / %d", [arena.lane_of(player.global_position.y), arena.get_lane_count()]))
	_set_label("lanes", arena.describe_lanes())
	_set_label("height", I18n.f("Height above ground   %d px %s", [roundi(player.height), I18n.t("(airborne)") if player.is_airborne() else I18n.t("(grounded)")]))
	_set_label("hits", I18n.f("Hits dealt  %d      taken  %d", [battle.hits_dealt, battle.hits_taken]))
	_set_label("miss", I18n.f("Attacks passed through other lanes  %d", [battle.lane_miss_count]))
	_set_label("toggles", I18n.f("Debug draw %s", [I18n.t("ON") if battle.debug_draw else I18n.t("OFF")]))
	if dungeon.layout != null and dungeon.room != null:
		_set_label("room", I18n.f("Room  (%d, %d)      seed  %d", [dungeon.cell.x, dungeon.cell.y, dungeon.layout.rng_seed]))
		var plan := dungeon.room.plan
		_set_label("kind", I18n.f("%d x %d      %s", [plan.size.x, plan.size.y, plan.kind_name()]) if plan != null else "")
		_set_label("explored", I18n.f("Explored  %d / %d", [dungeon.visited.size(), dungeon.layout.room_count()]))
		_set_label("monsters", I18n.f("Monsters  %d      doors  %s", [dungeon.room.live_monster_count(), I18n.t("OPEN") if not dungeon.room.arena.doors_locked else I18n.t("LOCKED")]))

func _set_label(key: String, text: String) -> void:
	if _labels.has(key):
		_labels[key].text = text

## 接上游戏流程: 之后 HUD 跟着 Game 切换地点(城镇 / 地牢)换内容
func bind_game(p_game: Game) -> void:
	game = p_game
	player = game.player
	game.place_changed.connect(_on_place_changed)
	# 开始切换地点时收掉横幅, 免得和黑屏上的地名叠在一起
	game.transition_started.connect(hide_banner)
	_on_place_changed(game.place)

## 换了地点: 左上角的说明重写, 只有地城里才用得到的东西(分格统计, 小地图, 命中规则)按需显示。
## 进城时屏幕中央报一下地名; 之后在城镇里换街区由 _on_district_changed 跟着改。
func _on_place_changed(place: Node) -> void:
	dungeon = place as Dungeon
	var in_dungeon := dungeon != null
	_stats.visible = in_dungeon
	_dungeon_column.visible = in_dungeon
	_rule.visible = in_dungeon
	if in_dungeon:
		_set_dungeon_help()
		hide_banner()
		return
	var m := place as PlaceMap
	if m == null or m.def == null:
		return
	if _map != null and is_instance_valid(_map) and _map.place_changed.is_connected(_on_district_changed):
		_map.place_changed.disconnect(_on_district_changed)
	_map = m
	m.place_changed.connect(_on_district_changed)
	_set_town_help(m.current)
	show_banner(I18n.t(m.def.display_name).to_upper(), Color("ffd96a"), 2.2)

## 地牢里的说明面板: 标题是地牢的名字(没有定义时是 DUNGEON), 名字下面的一行带着这一趟的难度
func _set_dungeon_help() -> void:
	var title := I18n.t("DUNGEON") if dungeon.def == null else I18n.t(dungeon.def.display_name).to_upper()
	var sub := "" if dungeon.def == null else dungeon.def.describe(dungeon.difficulty)
	_set_help(title, sub, [
		[I18n.t("Move        WASD / Arrows        left / right,  and depth (up / down)"), TEXT],
		[I18n.t("Jump         Space        Attack     J        (air attack: J while jumping)"), TEXT],
		[I18n.t("Doors       walk into an open door to change room"), HINT],
		[I18n.t("                 locked until the room is cleared"), HINT],
		[_combo_line(), TEXT],
		[_command_line(), TEXT],
		[I18n.t("I  inventory      K  skills      P  character      X  pick up"), KEY],
		[I18n.t("1 - 6  quick items      Q E F G H C  cast skills"), KEY],
		[I18n.t("R  play again (new layout)        B  back to town        F1  debug draw      F2  language"), KEY],
	])

## 城镇里的说明面板: 标题是城镇的名字, 名字下面的一行写当前街区。
## 说明要短, 面板不能压到后墙脚下的门牌(门牌最高到 y = 256): 最多 6 行, 所以连击并在第一行里、换街区的两句并成一行
func _set_town_help(place: Place) -> void:
	_set_help(I18n.t(_map.def.display_name).to_upper(), _district_text(place), [
		[I18n.f("Move      WASD / Arrows        Jump  Space        Attack  J  (x%d = combo)", [SkillDB.basic_steps().size()]), TEXT],
		[_command_line(), TEXT],
		[I18n.t("World map     N  ->  pick a region, a dungeon and a difficulty"), KEY],
		[I18n.t("Travel     street's edge  ->  next district        back-wall gates  ->  that region's map"), HINT],
		[I18n.t("I  inventory      K  skills      P  character      X  pick up"), KEY],
		[I18n.t("1 - 6  quick items      Q E F G H C  cast skills      F1  debug draw      F2  language"), KEY],
	])

## 说明面板里讲普通攻击连击的那一行(已翻译): 连按几下、最后一下击倒。段数跟着配置走
func _combo_line() -> String:
	return I18n.f("Combo      J x%d: the last hit knocks down", [SkillDB.basic_steps().size()])

## 说明面板里讲指令的那一行(已翻译): 攻击 / 跳跃 / 技能栏前两格的键帽从输入映射里读
func _command_line() -> String:
	var keys := "%s / %s / %s / %s" % [SkillDB.action_key("attack"), SkillDB.action_key("jump"), SkillDB.slot_key(0), SkillDB.slot_key(1)]
	return I18n.f("Command    tap a direction, then %s: casts the skill with that command", [keys])

## 说明里名字下面的一行: 城镇里写当前街区的名字
func _district_text(place: Place) -> String:
	if place == null or place.def == null:
		return ""
	return I18n.f("TOWN  ·  %s", [I18n.t(place.def.display_name)])

## 说明里名字下面那一行现在显示的是什么(测试用)
func current_subtitle() -> String:
	return _labels["sub"].text if _labels.has("sub") else ""

## 在城镇里换了一个街区: 说明里那行街区名跟着改, 屏幕中央报一下新街区的名字
func _on_district_changed(_cell: Vector2i, place: Place) -> void:
	_set_label("sub", _district_text(place))
	if place != null and place.def != null:
		show_banner(I18n.t(place.def.display_name).to_upper(), Color("c8d0e0"), 1.6)

## 房间清空 / 通关 / 地点名称的横幅。duration > 0 时显示这么久后淡出, 否则一直显示到下一次调用。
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

## 换了语言(I18n 换了语言之后会在场景树里找有这个方法的节点): 把写死的文字重写一遍, 说明面板按现在所在的地方重建。
## 每帧重写的那几行(_process)和横幅 / 飘字不用管: 下一次写的时候就是新语言了
func retranslate() -> void:
	if _player_title == null:
		return
	_player_title.text = I18n.t("PLAYER")
	_dungeon_title.text = I18n.t("DUNGEON")
	_rule_label.text = _rule_text()
	if dungeon != null:
		_set_dungeon_help()
	elif _map != null and is_instance_valid(_map) and _map.def != null and _map.current != null:
		_set_town_help(_map.current)

func _on_room_cleared(_cell: Vector2i, r: Room) -> void:
	if r.had_monsters:
		show_banner(I18n.t("ROOM CLEARED   ·   doors open"), Color("9fe36a"), 1.8)

func _on_dungeon_cleared() -> void:
	show_banner(I18n.t("DUNGEON CLEAR   ·   R  play again        B  back to town"), Color("ffd96a"))

# ---------------------------------------------------------------- 构建
func _build_help() -> void:
	_help = _panel(false, 480)

## 重写左上角的说明: 标题, 灰色的一行说明(之后可以用 _set_label("sub", ...) 改), 然后是若干行 [文字, 颜色]
func _set_help(title: String, sub: String, lines: Array) -> void:
	for child in _help.get_children():
		child.queue_free()
	_title(_help, title)
	_label(_help, "sub", sub, HINT)
	_spacer(_help, 8)
	for line: Array in lines:
		_label(_help, "", line[0], line[1])

## 右上角一整块面板: 左列是玩家状态, 右列是小地图(只在地城里显示)。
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

	# 左列: 玩家。HP 条和 MP 条上下叠着, 数值写在条里
	_player_title = _title(left, I18n.t("PLAYER"))
	var bars := VBoxContainer.new()
	bars.add_theme_constant_override("separation", 3)
	left.add_child(bars)
	_hp_fill = _bar(bars, Color(0.3, 0.95, 0.4))
	_mp_fill = _bar(bars, Color(0.3, 0.55, 1.0))
	_bar_label(_hp_fill, "hp", "100 / 100")
	_bar_label(_mp_fill, "mp", "0 / 0")
	# 分格 / 命中统计: 只有在地城里才显示
	_stats = VBoxContainer.new()
	_stats.add_theme_constant_override("separation", 3)
	left.add_child(_stats)
	_spacer(_stats, 8)
	# 这几行的字每帧由 _process 重写(按当前语言), 建的时候先空着
	_label(_stats, "lane", "", Color("ffd96a"), 22)
	_label(_stats, "lanes", "", HINT, 12)
	_label(_stats, "height", "")
	_spacer(_stats, 8)
	_label(_stats, "hits", "")
	_label(_stats, "miss", "", Color("a0a8bb"))
	_label(_stats, "toggles", "", Color("a0a8bb"))

	# 右列: 地城小地图, 只在地城里显示
	_dungeon_column = right
	_dungeon_title = _title(right, I18n.t("DUNGEON"))
	var map_box := CenterContainer.new()
	_minimap = Minimap.new()
	_minimap.custom_minimum_size = Vector2(220, 150)
	map_box.add_child(_minimap)
	right.add_child(map_box)
	_label(right, "room", "", Color("ffd96a"))
	# 当前房间的大小(几个单元)和类型
	_label(right, "kind", "")
	_label(right, "explored", "")
	_label(right, "monsters", "")

## 左下角的三行说明(高 76)。屏幕底部正中是快捷栏(ItemUI), 所以排在左边
func _build_rule() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 16
	panel.offset_right = 440
	panel.offset_top = -(76.0 + UiKit.BOTTOM)
	panel.offset_bottom = -UiKit.BOTTOM
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(panel)
	_rule = panel
	_rule_label = Label.new()
	_rule_label.text = _rule_text()
	_rule_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rule_label.add_theme_font_size_override("font_size", 13)
	_rule_label.add_theme_color_override("font_color", Color("d5dbea"))
	panel.add_child(_rule_label)

## 命中规则的三行说明
func _rule_text() -> String:
	return "\n".join([
		I18n.t("Hit rule:   SAME Y-LANE   AND   sprite bbox overlap"),
		I18n.t("jumping raises the bbox, so low attacks miss"),
		I18n.t("characters never block each other, only terrain does"),
	])

func _build_banner() -> void:
	_banner = Label.new()
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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

## 一条状态条(202 x 14: 黑底, 里面一条彩色的)。返回彩色的那条, 改它的 size.x 就是改它填到哪
func _bar(parent: Container, color: Color) -> ColorRect:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.custom_minimum_size = Vector2(202, 14)
	var fill := ColorRect.new()
	fill.color = color
	fill.position = Vector2(1, 1)
	fill.size = Vector2(200, 12)
	bg.add_child(fill)
	parent.add_child(bg)
	return fill

## 状态条里居中的数值(白字黑边): 记在 _labels[key] 里
func _bar_label(fill: ColorRect, key: String, text: String) -> void:
	var label := _label(fill.get_parent(), key, text, Color.WHITE, 10)
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 3)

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
	return UiKit.panel_style()

func _title(parent: VBoxContainer, text: String) -> Label:
	return _label(parent, "", text, Color("ffd96a"), 18)

func _label(parent: Control, key: String, text: String, color := TEXT, size := 14) -> Label:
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
