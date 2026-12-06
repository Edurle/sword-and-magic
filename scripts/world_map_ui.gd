class_name WorldMapUI
extends CanvasLayer
## 世界地图(N): 选区域 -> 选地牢 -> 选难度 -> 进地牢(和 DNF 一样)。
## 游戏流程不在这里: 这里只看 Game 的通关记录、问它哪一档难度能进、区域 / 地牢开没开(没解锁的: 大地图上变灰带锁,
## 能点开看它还差什么, 进不去, 见 Game.area_unlocked / unlock_state); 进地牢 / 回城都是 Game 的事。
##
## 操作:
##   N / Esc              开 / 关(N 是默认键, 玩家能在设置里改)。城镇里随时能开, 地牢里要通关之后(结算画面上的"选择地下城"也是它; 能不能开由 Game 说了算);
##                        开着的时候人物不能动, 别的窗口和 R / B / 技能键都收不到按键(这里排在输入链的最前面, 截住了)
##   点地图上的区域       选中它和它的第一个地牢
##   点地牢标记 / 右边的地牢行   选中这个地牢(和它所在的区域)。还没解锁的区域 / 地牢(没到等级 / 要通关的还没通关)也能选中:
##                                地图上变灰带锁, 面板下面红字写着还差什么, 进地牢的按钮是灰的
##   点难度块             选难度。没解锁的选不了, 下面用红字写要先通关哪一档
##   Enter dungeon        关掉窗口, 进这个地牢的这一档难度(在地牢里通关之后开的, 就直接从这个地牢换到那一个)
## 换一个地牢 / 重新打开的时候, 难度默认停在已经解锁的最高一档: 刚通关完(不用先回城), 按两下就能接着往上打。
## 图层: 在物品栏界面(2)、各处的提示框(10)和确认框(12)上面, 开着的时候盖住它们; 在 Game 的黑屏过渡(100)下面。
## 文字都过 I18n.t / I18n.f(见 i18n.gd): 写死的几个标题 / 按钮由 retranslate() 在换语言的时候重写;
## 地图、地牢行、难度块自己画字, 画的时候翻译。

## 地图多大。高度和右边的面板差不多(区域 + 3 行地牢 + 一个地牢的详情), 窗口两边齐平
const MAP_SIZE := Vector2(728.0, 420.0)
## 右边的面板多宽
const SIDE_WIDTH := 392.0
## 难度块之间留多少
const CHIP_GAP := 6
## 地牢列表一次最多露出几行(更多可以滚动)
const ROWS_SHOWN := 4
## 一条"为什么进不了"的提示显示多久
const STATUS_TIME := 2.5
## 比人物等级高的地牢: 提示用的颜色(不拦着, 和 DNF 一样只标推荐等级)
const WARN := Color("ffa66a")

## 游戏流程(通关记录, 哪一档难度能进, 进地牢)在 Game 里
var game: Game = null

## 铺满屏幕的一层: 压暗后面的画面, 挡住鼠标。它看不看得见 = 大地图开没开
var _shade: Control
var _map: MapView
var _level_label: Label
var _area_name: Label
var _area_levels: Label
var _area_blurb: Label
var _rows_scroll: ScrollContainer
var _rows_box: VBoxContainer
## 地牢列表现在是按哪个区域建的(区域换了一起重建)
var _rows_area: GameData.AreaDef = null
var _rows: Array[DungeonRow] = []
var _dungeon_name: Label
var _dungeon_meta: Label
var _dungeon_desc: Label
var _chips_box: HBoxContainer
var _chips: Array[DifficultyChip] = []
var _monsters_line: Label
var _rewards_line: Label
var _status: Label
var _status_time := 0.0
var _enter: Button
## 写死了文字的控件(换语言的时候重写, 见 retranslate)
var _title: Label
var _hint: Label
var _dungeons_label: Label
var _difficulty_label: Label
var _close: Button

## 选中了的区域 / 地牢 / 难度。关掉窗口之后记着, 下次打开还是它们
## (从某扇门进来的时候例外: 那时选中那扇门通向的区域)
var _area: GameData.AreaDef = null
var _dungeon: GameData.DungeonDef = null
var _difficulty: GameData.DifficultyDef = null

func _ready() -> void:
	_shade = Control.new()
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.visible = false
	add_child(_shade)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.64)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.add_child(dim)
	var window := PanelContainer.new()
	window.add_theme_stylebox_override("panel", UiKit.panel_style())
	window.set_anchors_preset(Control.PRESET_CENTER)
	window.grow_horizontal = Control.GROW_DIRECTION_BOTH
	window.grow_vertical = Control.GROW_DIRECTION_BOTH
	_shade.add_child(window)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	window.add_child(box)

	# 标题: 左边是名字, 右边是人物等级(挑地牢的时候对着看)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	box.add_child(head)
	_title = UiKit.label(I18n.t("WORLD MAP"), UiKit.KEY, 18, head)
	_spring(head)
	_level_label = UiKit.label("", UiKit.TEXT, 14, head)

	# 主体: 左边地图, 右边面板
	_map = MapView.new()
	_map.areas = WorldDB.areas()
	_map.town_name = TownDB.start_town().display_name
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	box.add_child(body)
	_map.custom_minimum_size = MAP_SIZE
	_map.clip_contents = true
	_map.area_picked.connect(_select_area.bind(true))
	_map.dungeon_picked.connect(_select_dungeon)
	body.add_child(_map)
	body.add_child(_build_side())
	_build_chips()
	_hint = UiKit.label(_hint_text(), UiKit.HINT, 12, box)

func _process(delta: float) -> void:
	if not _shade.visible:
		return
	# "点了没解锁的难度"的提示过一会儿换回原来的那一句
	if _status_time > 0.0:
		_status_time -= delta
		if _status_time <= 0.0:
			_set_status(_default_status())

# ---------------------------------------------------------------- 输入
## 这个节点在场景树里排在最后, 所以 _unhandled_input 它最先收到: 开着的时候别的键都到不了别的窗口和 Game
func _unhandled_input(event: InputEvent) -> void:
	if _shade.visible:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_world_map"):
			close()
		# 切换语言(F2)不拦: 留给 main.gd, 它换了语言之后这里会 retranslate
		if event is InputEventKey or (event is InputEventAction and not event.is_action_pressed("switch_language")):
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_world_map"):
		# 开不开得成由 Game 决定(地牢里开不了)
		if game != null:
			game.open_world_map()
		get_viewport().set_input_as_handled()

## 打开大地图。area_id 不为空 = 从那扇门进来的, 选中那个区域;
## 不然沿用上一次选中的区域(和它的地牢), 第一次打开选第一个区域
func open(area_id := "") -> void:
	if game == null:
		return
	_shade.visible = true
	_map.game = game   # 地图上的通关记录 / 等级提示都问它
	_level_label.text = I18n.f("You  ·  Lv.%d", [game.player.level])
	var all := WorldDB.areas()
	var target: GameData.AreaDef = WorldDB.area(area_id) if area_id != "" else null
	if target == null:
		target = _area if _area != null else (all[0] if not all.is_empty() else null)
	_select_area(target, true)

## 关掉大地图, 人物恢复控制
func close() -> void:
	_shade.visible = false
	if game != null:
		game.close_world_map()

func is_open() -> bool:
	return _shade.visible

func selected_area() -> GameData.AreaDef:
	return _area

func selected_dungeon() -> GameData.DungeonDef:
	return _dungeon

func selected_difficulty() -> GameData.DifficultyDef:
	return _difficulty

## 选中的地牢现在是不是还锁着(区域或它自己的解锁条件没满足; 没选中地牢 = 锁着)
func dungeon_locked() -> bool:
	return game == null or not game.dungeon_unlocked(_dungeon)

## 面板下面那一行现在写的字(测试用)
func status_text() -> String:
	return _status.text

## 第 index 个难度块 / 地牢行, 进地牢的按钮(测试 / 截图用)
func chip(index: int) -> DifficultyChip:
	return _chips[index] if index >= 0 and index < _chips.size() else null

func row(index: int) -> DungeonRow:
	return _rows[index] if index >= 0 and index < _rows.size() else null

func enter_button() -> Button:
	return _enter

## 地图上这个地牢的标记 / 这个区域的中心(界面坐标, 测试点它用)
func marker_center(def: GameData.DungeonDef) -> Vector2:
	return _map.get_global_rect().position + _map.marker_of(def)

func area_center(a: GameData.AreaDef) -> Vector2:
	return _map.get_global_rect().position + _map.center_of(a)

# ---------------------------------------------------------------- 选择
## 选中区域 a。keep = true 时原来选中的地牢要是属于 a 就留着, 不然换成 a 的第一个地牢。
## 难度回到默认的: 已经解锁的最高一档
func _select_area(a: GameData.AreaDef, keep: bool) -> void:
	_area = a
	if a == null:
		_dungeon = null
	elif not (keep and _dungeon != null and a.dungeons.has(_dungeon)):
		_dungeon = a.dungeons[0] if not a.dungeons.is_empty() else null
	_select_default_difficulty()

## 选中地牢 d(和它所在的区域), 难度回到默认的
func _select_dungeon(d: GameData.DungeonDef) -> void:
	if d == null:
		return
	var owner := WorldDB.area_of(d.id)
	if owner != null:
		_area = owner
	_dungeon = d
	_select_default_difficulty()

func _select_default_difficulty() -> void:
	_difficulty = game.highest_unlocked(_dungeon) if _dungeon != null else null
	_status_time = 0.0
	_refresh()

## 点了一个难度块: 能进的选上; 不能进的选不过去, 写出要先通关哪一档。地牢自己还锁着(等级不够 / 要通关的还没通关)时写的全是这个原因
func _on_chip_clicked(chip_view: DifficultyChip) -> void:
	var d := chip_view.difficulty
	if dungeon_locked():
		_flash_status(_lock_text(game.unlock_state(_dungeon)))
		return
	if _dungeon != null and not game.is_unlocked(_dungeon, d):
		var before := WorldDB.difficulty(d.index - 1)
		_flash_status(I18n.f("Locked  ·  clear %s first", [I18n.t(before.display_name) if before != null else I18n.t("the dungeon")]))
		return
	_difficulty = d
	_status_time = 0.0
	_refresh()

## 点了 Enter: 关窗, 以选中的难度进这个地牢。地牢还锁着时什么都不做(按钮本来也是灰的)
func _on_enter() -> void:
	if _dungeon == null or _difficulty == null or dungeon_locked() or not game.is_unlocked(_dungeon, _difficulty):
		return
	close()
	game.enter_dungeon(_dungeon, null, _difficulty)

# ---------------------------------------------------------------- 刷新
## 选中的区域 / 地牢 / 难度变了, 或者重新打开了: 右边的面板按它们重写一遍, 地图跟着换高亮
func _refresh() -> void:
	var has_area := _area != null
	_area_name.text = I18n.t(_area.display_name).to_upper() if has_area else ""
	_area_name.add_theme_color_override("font_color", _area.color.lightened(0.4) if has_area else UiKit.TEXT)
	var has_levels := has_area and not _area.dungeons.is_empty()
	_area_levels.text = "Lv.%d ~ %d" % [_area.levels.x, _area.levels.y] if has_levels else ""
	_area_blurb.text = I18n.t(_area.blurb) if has_area else ""

	# 地牢列表: 区域换了一起重建; 每一行按通关记录重画, 没解锁的变灰
	if _rows_area != _area:
		_rebuild_rows()
	for r: DungeonRow in _rows:
		r.selected = r.def == _dungeon
		r.cleared = game.highest_cleared(r.def)
		r.too_high = r.def.level > game.player.level
		r.locked = not game.dungeon_unlocked(r.def)

	var has := _dungeon != null
	var locked := dungeon_locked()   # 没选中地牢也算锁着: 下面的东西都不给点
	_dungeon_name.text = I18n.t(_dungeon.display_name) if has else ""
	_dungeon_meta.text = _dungeon.describe() if has else ""
	_dungeon_desc.text = I18n.t(_dungeon.desc) if has else ""
	var ok := has and _difficulty != null
	_monsters_line.text = I18n.f("Monsters   Lv.%d      HP x%s      Attack x%s", [_dungeon.monster_level(_difficulty), _mult(_difficulty.hp), _mult(_difficulty.damage)]) if ok else ""
	_rewards_line.text = I18n.f("Rewards      EXP x%s      drops x%s      gold x%s", [_mult(_difficulty.exp), _mult(_difficulty.drops), _mult(_difficulty.gold)]) if ok else ""
	_enter.disabled = locked or not ok or not game.is_unlocked(_dungeon, _difficulty)
	if _status_time <= 0.0:
		_set_status(_default_status())
	for c: DifficultyChip in _chips:
		c.selected = ok and not locked and c.difficulty == _difficulty
		c.locked = locked or not ok or not game.is_unlocked(_dungeon, c.difficulty)
		c.level = _dungeon.monster_level(c.difficulty) if has else 0
		c.too_high = has and _dungeon.monster_level(c.difficulty) > game.player.level

	_map.selected_area = _area
	_map.selected_dungeon = _dungeon

func _rebuild_rows() -> void:
	_rows_area = _area
	for r in _rows:
		_rows_box.remove_child(r)
		r.queue_free()
	_rows.clear()
	var n := 0
	if _area != null:
		for d in _area.dungeons:
			var r := DungeonRow.new()
			r.def = d
			r.clicked.connect(_select_dungeon_by_row)
			_rows_box.add_child(r)
			_rows.append(r)
			n += 1
	# 列表按行数长高, 最多 ROWS_SHOWN 行
	_rows_scroll.custom_minimum_size.y = DungeonRow.HEIGHT * mini(ROWS_SHOWN, maxi(n, 1)) + 3.0 * float(maxi(mini(n, ROWS_SHOWN) - 1, 0))

func _select_dungeon_by_row(r: DungeonRow) -> void:
	_select_dungeon(r.def)

## 没有别的提示时状态行写什么: [字(已翻译), 颜色]。地牢还锁着的时候写还差什么; 这一档通关过了 / 比人物等级高的时候提一句; 别的时候空着
func _default_status() -> Array:
	if _dungeon == null or _difficulty == null:
		return ["", UiKit.KEY]
	if dungeon_locked():
		return [_lock_text(game.unlock_state(_dungeon)), UiKit.BAD]
	if game.cleared_rank(_dungeon.id) > _difficulty.index:
		if WorldDB.difficulty(_difficulty.index + 1) != null:
			return [I18n.t("Cleared"), UiKit.GOOD]
		return [I18n.t("Cleared  ·  the highest difficulty"), UiKit.GOOD]
	if _dungeon.monster_level(_difficulty) > game.player.level:
		return [I18n.f("Above your level  ·  you are Lv.%d", [game.player.level]), WARN]
	return ["", UiKit.KEY]

func _flash_status(text: String) -> void:
	_set_status([text, UiKit.BAD])
	_status_time = STATUS_TIME

## 锁着的地牢还差什么(已翻译): state 是 Game.unlock_state 的那一份。等级 / 要通关的地牢 / 要完成的任务, 差哪样写哪样,
## 中间用点隔开。三样各自是一句(先翻译再拼, 顺序都是"等级、通关、任务"), 不用为每种组合单独写一句
static func _lock_text(state: Dictionary) -> String:
	var parts: PackedStringArray = []
	if int(state["level"]) > 0:
		parts.append(I18n.f("reach Lv.%d", [int(state["level"])]))
	var names: PackedStringArray = []
	for d in state["missing"]:
		names.append(I18n.t((d as GameData.DungeonDef).display_name))
	if not names.is_empty():
		parts.append(I18n.f("clear %s first", [", ".join(names)]))
	var quests: PackedStringArray = []
	for q in state["quests"]:
		quests.append(I18n.t((q as QuestDef).display_name))
	if not quests.is_empty():
		parts.append(I18n.f("finish %s first", [", ".join(quests)]))
	return I18n.f("Locked  ·  %s", ["  ·  ".join(parts)])

func _set_status(s: Array) -> void:
	_status.text = s[0]
	_status.add_theme_color_override("font_color", s[1])

## 倍率怎么写: 整数写 x2, 其余写 x1.3
static func _mult(v: float) -> String:
	return I18n.num(v, 0 if v == floorf(v) else 1)

## 最下面那行操作提示(已翻译): 开 / 关大地图的键从输入映射读(玩家改了按键跟着换, 见 Settings)
func _hint_text() -> String:
	return I18n.f("%s / Esc  close      click a region, then a dungeon, then a difficulty", [SkillDB.action_key("toggle_world_map")])

## 换了语言 / 按键(I18n 换了语言之后会在场景树里找有这个方法的节点): 重写标题、提示和按钮, 面板按现在选中的东西再写一遍。
## 地图 / 地牢行 / 难度块自己画字, I18n 会让它们重画。正闪着的红字提示等它自己换回来
func retranslate() -> void:
	if _title == null:
		return
	_title.text = I18n.t("WORLD MAP")
	_hint.text = _hint_text()
	_dungeons_label.text = I18n.t("DUNGEONS")
	_difficulty_label.text = I18n.t("DIFFICULTY")
	_enter.text = I18n.t("Enter dungeon")
	_close.text = I18n.t("Close")
	if _shade.visible and game != null:
		_level_label.text = I18n.f("You  ·  Lv.%d", [game.player.level])
		_refresh()

# ---------------------------------------------------------------- 构建
## 右边的面板: 区域(名字 / 等级范围 / 说明) -> 地牢列表 -> 选中的地牢 -> 难度 -> 进地牢
func _build_side() -> VBoxContainer:
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = SIDE_WIDTH
	side.add_theme_constant_override("separation", 5)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	side.add_child(head)
	_area_name = UiKit.label("", UiKit.TEXT, 18, head)
	_spring(head)
	_area_levels = UiKit.label("", UiKit.HINT, 14, head)
	_area_blurb = UiKit.label("", UiKit.HINT, 12, side)
	_wrap(_area_blurb)

	_dungeons_label = UiKit.label(I18n.t("DUNGEONS"), UiKit.HINT, 11, side)
	_rows_scroll = ScrollContainer.new()
	_rows_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(_rows_scroll)
	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", 3)
	_rows_scroll.add_child(_rows_box)

	var detail := VBoxContainer.new()
	detail.add_theme_constant_override("separation", 3)
	side.add_child(detail)
	var dhead := HBoxContainer.new()
	dhead.add_theme_constant_override("separation", 8)
	detail.add_child(dhead)
	_dungeon_name = UiKit.label("", UiKit.TEXT, 16, dhead)
	_spring(dhead)
	_dungeon_meta = UiKit.label("", UiKit.HINT, 13, dhead)
	_dungeon_desc = UiKit.label("", UiKit.HINT, 12, detail)
	_wrap(_dungeon_desc)
	_difficulty_label = UiKit.label(I18n.t("DIFFICULTY"), UiKit.HINT, 11, detail)
	_chips_box = HBoxContainer.new()
	_chips_box.add_theme_constant_override("separation", CHIP_GAP)
	detail.add_child(_chips_box)
	_monsters_line = UiKit.label("", UiKit.TEXT, 13, detail)
	_rewards_line = UiKit.label("", UiKit.TEXT, 13, detail)
	_status = UiKit.label("", UiKit.KEY, 12, detail)
	_status.custom_minimum_size = Vector2(0.0, 18.0)   # 没有字的时候也占一行, 窗口不跟着跳
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	detail.add_child(buttons)
	_enter = UiKit.button(I18n.t("Enter dungeon"))
	_enter.pressed.connect(_on_enter)
	buttons.add_child(_enter)
	_close = UiKit.button(I18n.t("Close"))
	_close.pressed.connect(close)
	buttons.add_child(_close)
	return side

## 难度块: 按配置里的难度建一次(从低到高, 一排), 一排正好面板那么宽
func _build_chips() -> void:
	var list := WorldDB.difficulties()
	if list.is_empty():
		return
	var w := maxf(72.0, floorf((SIDE_WIDTH - float((list.size() - 1) * CHIP_GAP)) / float(list.size())))
	for d in list:
		var c := DifficultyChip.new()
		c.difficulty = d
		c.custom_minimum_size = Vector2(w, DifficultyChip.HEIGHT)
		c.clicked.connect(_on_chip_clicked)
		_chips_box.add_child(c)
		_chips.append(c)

## 一段说明: 到面板宽度就折行
func _wrap(label: Label) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(SIDE_WIDTH, 0.0)

func _spring(parent: Container) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(c)


## 世界地图: 海、每个区域一块陆地、城镇和通往各区域的路、地牢标记。自己画, 自己管鼠标(点区域 / 点地牢, 悬停高亮)。
## 画成什么样看 GameData.AreaDef(at / color / terrain)和 DungeonDef.at; 哪个通关过、哪个还没解锁问 Game:
## 没解锁的区域陆地蒙一层暗色、名字变灰、等级范围前面一把锁; 没解锁的地牢标记里写等级的地方是一把锁。都照样能点
class MapView extends Control:
	signal area_picked(area)
	signal dungeon_picked(def)

	## 城镇在地图正中
	const TOWN_AT := Vector2(0.5, 0.5)
	## 一块陆地 / 城镇占多大(半宽, 半高)
	const LAND := Vector2(104.0, 68.0)
	const TOWN_LAND := Vector2(62.0, 44.0)
	## 地牢标记的半径; 鼠标离标记多远以内(连它下面的名字)算点在它上面
	const MARKER := 13.0
	const MARKER_HIT := 20.0
	## 陆地轮廓上的点数
	const COAST := 40
	## 景物画在区域名字的两边(相对陆地半宽 / 半高的比例)
	const FLANK := Vector2(0.80, -0.44)
	const WAVE_STEP_X := 72.0
	const WAVE_STEP_Y := 46.0

	const SEA_TOP := Color("121e35")
	const SEA_BOTTOM := Color("1e3255")
	const SAND := Color("cdbf93")
	const ROAD := Color("e3d4a4", 0.45)
	const TOWN_COLOR := Color("a39574")
	## 没通关过的地牢, 标记的圈是这个颜色
	const UNCLEAR := Color("7f889c")
	const NAME := Color("f6f1e4")
	## 还没解锁的区域 / 地牢: 名字 / 锁 / 标记的圈是这个颜色, 陆地上再蒙一层 LOCKED_VEIL
	const LOCKED_TEXT := Color("8d93a6")
	const LOCKED_VEIL := Color(0.14, 0.15, 0.2, 0.58)

	## 通关记录 / 人物等级在这里
	var game: Game = null
	var areas: Array = []
	## 城镇的名字: 英文原文(翻译键), 画的时候才翻译
	var town_name := "TOWN"
	var selected_area: GameData.AreaDef = null
	var selected_dungeon: GameData.DungeonDef = null
	var _hover_area: GameData.AreaDef = null
	var _hover_dungeon: GameData.DungeonDef = null
	## 区域的 id -> 单位轮廓(半径 0.8 ~ 1.2 的起伏, 按区域的 id 定, 每次画出来都一样)
	var _coasts: Dictionary = {}

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _ready() -> void:
		mouse_exited.connect(_set_hover.bind(null, null))

	func _process(_delta: float) -> void:
		if is_visible_in_tree():
			queue_redraw()   # 选中的标记一闪一闪, 海浪慢慢漂

	## 区域的中心(本控件的坐标): 配置里的 at 是 0 ~ 1, 乘上地图的大小
	func center_of(a: GameData.AreaDef) -> Vector2:
		return Vector2(a.at.x * size.x, a.at.y * size.y)

	## 地牢标记的中心: 所属区域的中心 + 配置里的偏移
	func marker_of(d: GameData.DungeonDef) -> Vector2:
		var owner := area_of(d)
		return center_of(owner) + d.at if owner != null else Vector2.ZERO

	## d 在哪个区域里, 没有返回 null
	func area_of(d: GameData.DungeonDef) -> GameData.AreaDef:
		for a in areas:
			if a.dungeons.has(d):
				return a
		return null

	## a 这个区域现在锁着吗(没到等级 / 要通关的地牢还没通关, 见 Game.area_unlocked)。还没接上 Game 时按开着算
	func is_locked(a: GameData.AreaDef) -> bool:
		return game != null and not game.area_unlocked(a)

	## d 这个地牢现在锁着吗: 它所属的区域或者它自己的解锁条件没满足(见 Game.dungeon_unlocked)。还没接上 Game 时按开着算
	func dungeon_locked(d: GameData.DungeonDef) -> bool:
		return game != null and not game.dungeon_unlocked(d)

	# ---------------------------------------------------------------- 鼠标
	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var d := _dungeon_at(mb.position)
			var a := _area_at(mb.position)
			if d != null:
				accept_event()
				dungeon_picked.emit(d)
			elif a != null:
				accept_event()
				area_picked.emit(a)
		var mm := event as InputEventMouseMotion
		if mm != null:
			_set_hover(_dungeon_at(mm.position), _area_at(mm.position))

	## pos 处的地牢标记(连它下面的名字), 没有返回 null
	func _dungeon_at(pos: Vector2) -> GameData.DungeonDef:
		for a in areas:
			for d in a.dungeons:
				var c := marker_of(d)
				if Rect2(c.x - 110.0, c.y - MARKER_HIT, 220.0, MARKER_HIT + 30.0).has_point(pos):
					return d
		return null

	## pos 处是哪个区域(陆地轮廓里; 几块重叠时后画的优先), 没有返回 null
	func _area_at(pos: Vector2) -> GameData.AreaDef:
		for i in range(areas.size() - 1, -1, -1):
			var a: GameData.AreaDef = areas[i]
			if ((pos - center_of(a)) / LAND).length() <= 1.08:
				return a
		return null

	func _set_hover(d: GameData.DungeonDef, a: GameData.AreaDef) -> void:
		if d == _hover_dungeon and a == _hover_area:
			return
		_hover_dungeon = d
		_hover_area = a
		queue_redraw()

	# ---------------------------------------------------------------- 画
	func _draw() -> void:
		var font := UiKit.font()
		# 背景图(world.json 顶上的 map, 任务 44): 换掉程序画的海——按比例裁到盖住; 陆地 / 路 / 标记 / 名字照旧画在它上面
		var backdrop := WorldDB.map_bg()
		if not Art.draw(self, backdrop, Rect2(Vector2.ZERO, size), "cover"):
			_draw_sea()
		# 先画路, 再画陆地(路从陆地底下穿过), 最后是景物和字
		for a in areas:
			draw_dashed_line(_town(), center_of(a), ROAD, 2.0, 9.0)
		for a in areas:
			_draw_land(a)
		_draw_town(font)
		for a in areas:
			_draw_names(a, font)
		for a in areas:
			for d in a.dungeons:
				_draw_marker(d, font)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.45), false, 1.0)

	func _town() -> Vector2:
		return TOWN_AT * size

	## 上深下浅的海, 上面一排排慢慢往右漂的小波纹
	func _draw_sea() -> void:
		var bands := 8
		for i in bands:
			var y := size.y * float(i) / float(bands)
			draw_rect(Rect2(0.0, y, size.x, size.y / float(bands) + 1.0), SEA_TOP.lerp(SEA_BOTTOM, float(i) / float(bands - 1)))
		var drift := fmod(Time.get_ticks_msec() * 0.004, WAVE_STEP_X)
		var n := 0
		var y := 26.0
		while y < size.y - 8.0:
			var x := drift - WAVE_STEP_X + (WAVE_STEP_X * 0.5 if n % 2 == 1 else 0.0)
			while x < size.x + WAVE_STEP_X:
				draw_arc(Vector2(x, y), 8.0, PI + 0.4, TAU - 0.4, 10, Color(1, 1, 1, 0.08), 1.5, true)
				draw_arc(Vector2(x - 9.0, y + 5.0), 5.0, PI + 0.5, TAU - 0.5, 8, Color(1, 1, 1, 0.05), 1.2, true)
				x += WAVE_STEP_X
			y += WAVE_STEP_Y
			n += 1

	## 一块陆地: 底下的影子 -> 一圈沙滩 -> 地面 -> 海岸线。选中的提亮、描金边; 鼠标停在上面的描白边; 还没解锁的蒙一层暗色
	func _draw_land(a: GameData.AreaDef) -> void:
		var c := center_of(a)
		var coast := _coast_of(a.id)
		var chosen := a == selected_area
		draw_colored_polygon(_scaled(c + Vector2(0.0, 6.0), LAND, coast), Color(0, 0, 0, 0.28))
		draw_colored_polygon(_scaled(c, LAND * 1.08, coast), SAND)
		var fill := a.color.lightened(0.14) if chosen else (a.color.lightened(0.06) if a == _hover_area else a.color)
		var ground := _scaled(c, LAND, coast)
		draw_colored_polygon(ground, fill)
		if is_locked(a):
			draw_colored_polygon(ground, LOCKED_VEIL)
		var edge := a.color.darkened(0.45)
		var width := 2.0
		if chosen:
			edge = UiKit.KEY
			width = 2.5
		elif a == _hover_area:
			edge = Color(1, 1, 1, 0.6)
		draw_polyline(_closed(_scaled(c, LAND, coast)), edge, width, true)

	## 城镇: 中间一块小陆地, 上面几间房子
	func _draw_town(font: Font) -> void:
		var c := _town()
		var coast := _coast_of("town")
		draw_colored_polygon(_scaled(c + Vector2(0.0, 5.0), TOWN_LAND, coast), Color(0, 0, 0, 0.28))
		draw_colored_polygon(_scaled(c, TOWN_LAND * 1.1, coast), SAND)
		draw_colored_polygon(_scaled(c, TOWN_LAND, coast), TOWN_COLOR)
		draw_polyline(_closed(_scaled(c, TOWN_LAND, coast)), TOWN_COLOR.darkened(0.45), 2.0, true)
		_house(c + Vector2(-21.0, 6.0), 15.0, 11.0, 9.0, Color("c9bca0"), Color("9a4a3c"))
		_house(c + Vector2(21.0, 6.0), 15.0, 11.0, 9.0, Color("c9bca0"), Color("4a6a9a"))
		_house(c + Vector2(0.0, 8.0), 22.0, 17.0, 13.0, Color("ddd2b8"), Color("7c5a3c"))
		_text(font, c + Vector2(0.0, 33.0), I18n.t(town_name).to_upper(), 13, UiKit.KEY)

	## 区域名(选中的是金色)、等级范围, 名字两边各一个景物。还没解锁的区域名字和等级是灰的, 等级范围前面一把锁
	func _draw_names(a: GameData.AreaDef, font: Font) -> void:
		var c := center_of(a)
		var locked := is_locked(a)
		var color: Color = UiKit.KEY if a == selected_area else (LOCKED_TEXT if locked else NAME)
		_text(font, c + Vector2(0.0, -38.0), I18n.t(a.display_name).to_upper(), 16, color)
		if not a.dungeons.is_empty():
			var range_text := "Lv.%d ~ %d" % [a.levels.x, a.levels.y]
			_text(font, c + Vector2(0.0, -22.0), range_text, 11, LOCKED_TEXT if locked else Color("f2ead6"))
			if locked:
				var w := font.get_string_size(range_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
				UiKit.draw_lock(self, c + Vector2(-w * 0.5 - 13.0, -19.0), LOCKED_TEXT)
		var off := Vector2(FLANK.x * LAND.x, FLANK.y * LAND.y)
		for side in [-1.0, 1.0]:
			var at := c + Vector2(off.x * side, off.y)
			match a.terrain:
				"tower":
					_cloud(at)
				"marsh":
					_dead_tree(at)
				_:
					_tree(at)

	## 地牢标记: 一个圆, 里面写等级; 圈是已经通关的最高难度的颜色(没通关过是灰的); 下面写名字。
	## 选中的外面一圈呼吸的金环, 鼠标停在上面的描白环。还没解锁的: 圈是暗的, 写等级的地方是一把锁, 名字是灰的
	func _draw_marker(d: GameData.DungeonDef, font: Font) -> void:
		var at := marker_of(d)
		var cleared: GameData.DifficultyDef = game.highest_cleared(d) if game != null else null
		var locked := dungeon_locked(d)
		var ring := UNCLEAR
		if locked:
			ring = LOCKED_TEXT
		elif cleared != null:
			ring = cleared.color
		var chosen := d == selected_dungeon
		draw_circle(at + Vector2(0.0, 2.0), MARKER, Color(0, 0, 0, 0.35))
		draw_circle(at, MARKER, Color("12151f"))
		draw_arc(at, MARKER - 1.0, 0.0, TAU, 40, ring, 2.5 if chosen else 2.0, true)
		if locked:
			UiKit.draw_lock(self, at + Vector2(0.0, 5.0), LOCKED_TEXT)
		else:
			var lv_color := UiKit.BAD if game != null and d.level > game.player.level else UiKit.TEXT
			_text(font, at + Vector2(0.0, 4.5), str(d.level), 12, lv_color, 40.0)
		if chosen:
			var pulse := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.005)
			draw_arc(at, MARKER + 5.0, 0.0, TAU, 40, Color(UiKit.KEY, pulse), 2.0, true)
		elif d == _hover_dungeon:
			draw_arc(at, MARKER + 5.0, 0.0, TAU, 40, Color(1, 1, 1, 0.4), 1.5, true)
		_text(font, at + Vector2(0.0, MARKER + 22.0), I18n.t(d.display_name), 11, LOCKED_TEXT if locked else Color("f2ead6"), 130.0)

	## 一棵树: 树干 + 深绿的树冠 + 受光的一面
	func _tree(at: Vector2) -> void:
		draw_rect(Rect2(at.x - 1.5, at.y - 2.0, 3.0, 8.0), Color("4a3526"))
		draw_circle(at + Vector2(0.0, -9.0), 11.0, Color("3c6630"))
		draw_circle(at + Vector2(-3.0, -12.0), 7.0, Color("7aa858"))

	## 一朵云: 三个连在一起的圆
	func _cloud(at: Vector2) -> void:
		var c := Color(1, 1, 1, 0.7)
		draw_circle(at + Vector2(-8.0, 0.0), 6.0, c)
		draw_circle(at + Vector2(8.0, 0.0), 6.0, c)
		draw_circle(at + Vector2(0.0, -3.0), 8.0, c)

	## 一棵枯树: 光秃秃的树干和两根枝
	func _dead_tree(at: Vector2) -> void:
		var c := Color("1f2622")
		draw_line(at + Vector2(0.0, 5.0), at + Vector2(0.0, -19.0), c, 2.5, true)
		draw_line(at + Vector2(0.0, -9.0), at + Vector2(-9.0, -19.0), c, 2.0, true)
		draw_line(at + Vector2(0.0, -13.0), at + Vector2(8.0, -23.0), c, 2.0, true)

	## 一间房子: 墙 + 三角形的屋顶。at = 墙底边的正中间往上一点的落脚处
	func _house(at: Vector2, w: float, h: float, roof_h: float, wall: Color, roof: Color) -> void:
		draw_rect(Rect2(at.x - w * 0.5, at.y - h, w, h), wall)
		draw_colored_polygon(PackedVector2Array([
			Vector2(at.x - w * 0.5 - 2.0, at.y - h), Vector2(at.x + w * 0.5 + 2.0, at.y - h), Vector2(at.x, at.y - h - roof_h),
		]), roof)

	## 居中的一行带黑边的字: 基线在 at, 在 at.x 两侧各 half 宽的范围里居中
	func _text(font: Font, at: Vector2, text: String, px: int, color: Color, half := 400.0) -> void:
		var pos := Vector2(at.x - half, at.y)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, px, 3, Color(0, 0, 0, 0.85))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, px, color)

	## 单位轮廓摊到以 c 为中心、半宽半高是 r 的椭圆上
	func _scaled(c: Vector2, r: Vector2, coast: PackedVector2Array) -> PackedVector2Array:
		var points := PackedVector2Array()
		for p in coast:
			points.append(c + Vector2(p.x * r.x, p.y * r.y))
		return points

	func _closed(points: PackedVector2Array) -> PackedVector2Array:
		var line := points.duplicate()
		line.append(points[0])
		return line

	## 一块地的单位轮廓: 几个不同频率的正弦波叠在圆上(首尾相接, 每次算出来都一样)
	func _coast_of(id: String) -> PackedVector2Array:
		if _coasts.has(id):
			return _coasts[id]
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(id)
		var p1 := rng.randf_range(0.0, TAU)
		var p2 := rng.randf_range(0.0, TAU)
		var p3 := rng.randf_range(0.0, TAU)
		var points := PackedVector2Array()
		for i in COAST:
			var t := TAU * float(i) / float(COAST)
			var radius := 1.0 + 0.11 * sin(3.0 * t + p1) + 0.07 * sin(5.0 * t + p2) + 0.04 * sin(7.0 * t + p3)
			points.append(Vector2(cos(t), sin(t)) * radius)
		_coasts[id] = points
		return points


## 右边面板里地牢列表的一行: 名字、等级(比人物高的是红的), 右边是已经通关的最高难度(没通关过不写)。
## 还没解锁的地牢(没到等级 / 要通关的还没通关)整行是灰的, 左边的小圆换成一把锁。
## 点一下 = 选中这个地牢(报上去, 选不选由 WorldMapUI 决定)
class DungeonRow extends Control:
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


## 一档难度的块: 名字用这一档的颜色, 下面是这一档里怪物的等级。选中的用这一档的颜色填底;
## 没解锁的变暗、画一把锁(点它没用, 原因写在面板下面): 这一档没通关过, 或者地牢自己还锁着; 怪物等级比人物高的时候等级是红的
class DifficultyChip extends Control:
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
		_bg.set_corner_radius_all(6)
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
		var tint: Color = difficulty.color if difficulty != null and not locked else DIM
		_bg.bg_color = Color(0.10, 0.11, 0.16, 0.95).lerp(tint, 0.24 if selected else 0.0)
		draw_style_box(_bg, r)
		_frame.bg_color = Color.TRANSPARENT
		_frame.border_color = Color(tint, 1.0 if selected else (0.8 if hovered else 0.55))
		_frame.set_border_width_all(2 if selected else 1)
		draw_style_box(_frame, r.grow(-1.5))
		if difficulty == null:
			return
		var font := UiKit.font()
		var cx := r.get_center().x
		_text(font, Vector2(cx, 21.0), I18n.t(difficulty.display_name), 13, DIM if locked else tint)
		var lv := "Lv.%d" % level
		var color := UiKit.BAD if too_high else UiKit.HINT
		if locked:
			# 一把小锁摆在等级后面
			var w := font.get_string_size(lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			UiKit.draw_lock(self, Vector2(cx + w * 0.5 + 6.0, 45.0), DIM)
		_text(font, Vector2(cx, 45.0), lv, 11, color, 60.0)

	## 居中的一行带黑边的字: 基线在 at, 在 at.x 两侧各 half 宽的范围里居中
	func _text(font: Font, at: Vector2, text: String, px: int, color: Color, half := 400.0) -> void:
		var pos := Vector2(at.x - half, at.y)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, px, 3, Color(0, 0, 0, 0.85))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, px, color)
