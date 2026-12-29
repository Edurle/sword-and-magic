class_name WorldMapUI
extends CanvasLayer
## 普通模式将首领专属装备和当前难度的独立掉率列在猎物与补给上方。只有已解锁关卡的定向猎物可以兑换。
## 大地图(N): 世界地图 -> 大陆地图 -> 选地牢 -> 选难度 -> 进地牢(和 DNF 一样)。
## 左边那一块有两层(任务 47): **世界地图**上七个大陆围着城镇, 点一个大陆就放大成它的**大陆地图**——底是这个大陆的一张图, 上面摆着
## 每个地牢(大陆的一个区域)的一张图片; 左上角的「世界地图」回到世界地图。从城镇里通向某个大陆的门进来的, 直接开在那个大陆的大陆地图上。
## 游戏流程不在这里: 这里只看 Game 的通关记录、问它哪一档难度能进、区域 / 地牢开没开(没解锁的: 地图上变灰带锁,
## 能点开看它还差什么, 进不去, 见 Game.area_unlocked / unlock_state); 进地牢 / 回城都是 Game 的事。
##
## 普通模式在地图下方列出所选关卡的本职业首领装备和小怪可能掉落的补给。这里只查表，悬停借用物品栏提示框。
## 操作:
##   N / Esc              开 / 关(N 是默认键, 玩家能在设置里改)。城镇里随时能开, 地牢里要通关之后(结算画面上的"选择地下城"也是它; 能不能开由 Game 说了算);
##                        开着的时候人物不能动, 别的窗口和 R / B / 技能键都收不到按键(这里排在输入链的最前面, 截住了)
##   点世界地图上的大陆   放大到它的大陆地图, 选中它和它的第一个地牢(关了再开还看着那个大陆; 回到世界地图或者第一次打开才看着世界地图)
##   点地图上的地牢图片   选中这个地牢(和它所在的大陆)。还没解锁的大陆 / 地牢(没到等级 / 要通关的还没通关)也能选中:
##                                地图上变灰带锁, 面板下面红字写着还差什么, 进地牢的按钮是灰的
##   点难度块             选难度。没解锁的选不了, 下面用红字写要先通关哪一档
##   Enter dungeon        关掉窗口, 进这个地牢的这一档难度(在地牢里通关之后开的, 就直接从这个地牢换到那一个)
## 换一个地牢 / 重新打开的时候, 难度默认停在已经解锁的最高一档: 刚通关完(不用先回城), 按两下就能接着往上打。
## 图层: 在物品栏界面(2)、各处的提示框(10)和确认框(12)上面, 开着的时候盖住它们; 在 Game 的黑屏过渡(100)下面。
## 文字都过 I18n.t / I18n.f(见 i18n.gd): 写死的几个标题 / 按钮由 retranslate() 在换语言的时候重写;
## 地图、难度块自己画字, 画的时候翻译。

## 两层地图共用窗口。地牢图下方分行显示专属装备、普通掉落与定向猎物，世界总览把整块空间留给地图。
const MAP_SIZE := Vector2(728.0, 420.0)
## 右边的面板多宽
const SIDE_WIDTH := 392.0
## 难度块之间留多少
const CHIP_GAP := 6
## 一条"为什么进不了"的提示显示多久
const STATUS_TIME := 2.5
## 比人物等级高的地牢: 提示用的颜色(不拦着, 和 DNF 一样只标推荐等级)
const WARN := Color("ffa66a")

## 游戏流程(通关记录, 哪一档难度能进, 进地牢)在 Game 里
var game: Game = null
## 地图里的掉落只借用物品栏的提示框，不在背包里创建格子。
var items: CanvasLayer

## 铺满屏幕的一层: 压暗后面的画面, 挡住鼠标。它看不看得见 = 大地图开没开
var _body: HBoxContainer
var _chart: QuestChart
var _task: Button
var _district: Button
var _catalog: CatalogPanel
var _catalog_button: Button
var _target_button: Button
var _walk: Button
var _browse: Button
var _chapter: Label
var _shade: Control
var _map: MapView
var _loot: PanelContainer
var _trophy_row: HBoxContainer
var _trophy_slot: ItemSlot
var _loot_row: HBoxContainer
var _hunt_row: HBoxContainer
var _redeem: Button
var _hunt_confirm := 0.0
var _showing_loot_tip := false
## 标题左边的返回世界地图按钮。
var _back: Button
## 上次放大看着的那个大陆; null = 看的是世界地图。关了再开还看着它
var _zoomed: GameData.AreaDef = null
var _level_label: Label
var _area_name: Label
var _area_levels: Label
var _area_blurb: Label
var _overview: VBoxContainer
var _preview: GameData.AreaDef
var _explored: Label
var _completed: Label
var _progress: Control
var _opened_count := 0
var _clear_count := 0
var _region_note: Label
var _detail: VBoxContainer
## 地图左侧临时切换为当前关卡的挑战，仍可在右侧切换难度和出发。
var _records: RecordBoard
var _challenge: Button
var _vista: Control
var _record: Label
var _boss: Label
var _dungeon_name: Label
var _dungeon_meta: Label
var _dungeon_desc: Label
var _chips_box: HBoxContainer
var _chips: Array[DifficultyChip] = []
var _monsters_line: Label
var _rewards_line: Label
var _jewel_line: Label
var _status: Label
var _status_time := 0.0
var _enter: Button
## 写死了文字的控件(换语言的时候重写, 见 retranslate)
var _title: Label
var _hint: Label
var _terrain: Label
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
	dim.color = Color("090914", 0.79)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.add_child(dim)
	var window := PanelContainer.new()
	WardrobeTrim.panel(window)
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
	_back = UiKit.button(I18n.t("World map"))
	WardrobeTrim.button(_back)
	_back.hide()
	_back.pressed.connect(_show_world)
	head.add_child(_back)
	_title = UiKit.label(I18n.t("WORLD MAP"), WardrobeTrim.LIGHT, 19, head)
	if Game.dev_mode:
		_spring(head)
	else:
		_chapter = UiKit.label("", QuestChart.SEA, 14, head)
		_chapter.add_theme_constant_override("outline_size", 2)
		_chapter.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_chapter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_chapter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_task = UiKit.button("")
		_task.pressed.connect(_locate)
		head.add_child(_task)
		_district = UiKit.button("")
		_district.pressed.connect(_show_districts)
		head.add_child(_district)
		_catalog_button = UiKit.button("")
		_catalog_button.pressed.connect(_open_catalog)
		_target_button = UiKit.button("")
		_target_button.pressed.connect(_resume_hunt)
		for b: Button in [_catalog_button, _target_button]:
			WardrobeTrim.button(b)
			head.add_child(b)
		_target_button.add_theme_color_override("font_color", QuestChart.SEA)
		_catalog = CatalogPanel.new()
		_catalog.locate.connect(_locate_gear)
		_catalog.refreshed.connect(_sync_catalog)
		_shade.add_child(_catalog)
	_level_label = UiKit.label("", UiKit.TEXT, 14, head)

	# 主体: 左边地图, 右边面板
	_close = UiKit.button(I18n.t("Close"))
	WardrobeTrim.button(_close)
	_close.pressed.connect(close)
	head.add_child(_close)
	_map = MapView.new()
	_map.areas = WorldDB.areas()
	_map.town_name = TownDB.start_town().display_name
	var body := HBoxContainer.new()
	body.custom_minimum_size.y = 528
	body.add_theme_constant_override("separation", 20)
	box.add_child(body)
	_map.custom_minimum_size = MAP_SIZE
	_map.clip_contents = true
	_map.town_picked.connect(_show_districts)
	_map.area_picked.connect(_pick_area)
	_map.area_hovered.connect(_preview_area)
	_map.dungeon_picked.connect(_select_dungeon)
	if _task == null:
		body.add_child(_map)
	else:
		var left := VBoxContainer.new()
		left.add_theme_constant_override("separation", 6)
		body.add_child(left)
		_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
		left.add_child(_map)
		left.add_child(_build_loot())
	# 大陆地图左上角的「世界地图」: 回到世界地图。它是地图那一块的子节点, 位置写死在那一块的左上角
	body.add_child(_build_side())
	_body = body
	if _task != null:
		_records = RecordBoard.new()
		_map.add_child(_records)
		_records.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_records.chosen.connect(_track_goal)
		_records.closed.connect(_toggle_records)
		_challenge = UiKit.button("")
		_vista.add_child(_challenge)
		_challenge.position = Vector2(14,12)
		_challenge.custom_minimum_size = Vector2(160,33)
		WardrobeTrim.button(_challenge)
		_challenge.add_theme_color_override("font_color",QuestChart.SEA)
		_challenge.pressed.connect(_toggle_records)
		_challenge.hide()
		_chart = QuestChart.new()
		_chart.hide()
		box.add_child(_chart)
		_browse = UiKit.button("")
		_browse.pressed.connect(_show_world)
		_chart.add_child(_browse)
		_browse.position = Vector2(744, 407)
		_browse.custom_minimum_size = Vector2(158, 34)
		_walk = UiKit.button("")
		_walk.pressed.connect(_follow)
		_chart.add_child(_walk)
		_walk.position = Vector2(915, 407)
		for button: Button in [_task, _district, _browse]:
			WardrobeTrim.button(button)
		QuestTrim.primary(_walk)
		_walk.custom_minimum_size.x = 210
		_task.add_theme_color_override("font_color", QuestChart.SEA)
	_build_chips()
	var foot := HBoxContainer.new()
	box.add_child(foot)
	_hint = UiKit.label(_hint_text(), UiKit.HINT, 12, foot)
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_terrain = UiKit.label("", WardrobeTrim.LIGHT, 12, foot)
	_fit_texts()

func _process(delta: float) -> void:
	if not _shade.visible:
		return
	if _hunt_confirm > 0.0:
		_hunt_confirm -= delta
		if _hunt_confirm <= 0.0 and _redeem != null:
			_redeem.text = I18n.t("Redeem")
	# "点了没解锁的难度"的提示过一会儿换回原来的那一句
	if _status_time > 0.0:
		_status_time -= delta
		if _status_time <= 0.0:
			_set_status(_default_status())

# ---------------------------------------------------------------- 输入
## 这个节点在场景树里排在最后, 所以 _unhandled_input 它最先收到: 开着的时候别的键都到不了别的窗口和 Game
func _unhandled_input(event: InputEvent) -> void:
	if _shade.visible:
		if event.is_action_pressed("ui_cancel") and _catalog != null and _catalog.visible:
			_catalog.hide()
		elif event.is_action_pressed("ui_cancel") and _records != null and _records.is_visible_in_tree():
			_toggle_records()
		elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_world_map"):
			close()
		# 切换语言(F2)不拦: 留给 main.gd, 它换了语言之后这里会 retranslate。看的是"是不是换语言的键", 不看事件的类型
		# (真的按键是 InputEventKey: 按类型拦的话 F2 到不了 main.gd; 测试里 _press 发的是 InputEventAction, 测不出来)
		if not event.is_action_pressed("switch_language") and (event is InputEventKey or event is InputEventAction):
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_world_map"):
		# 开不开得成由 Game 决定(地牢里开不了)
		if game != null:
			game.open_world_map()
		get_viewport().set_input_as_handled()

## 打开大地图。area_id 不为空 = 从通向那个大陆的门进来的: 放大到它的大陆地图、选中它;
## 不然沿用上一次的(放大看着哪个大陆还看着它, 第一次打开看的是世界地图)和上一次选中的区域(和它的地牢), 没有就选第一个区域
func open(area_id := "") -> void:
	if game == null:
		return
	if _chart != null:
		_body.show()
		_chart.hide()
		if not game.guide_changed.is_connected(_guide_updated):
			game.guide_changed.connect(_guide_updated)
	_shade.visible = true
	_map.game = game   # 地图上的通关记录 / 等级提示都问它
	_level_label.text = I18n.f("You  ·  Lv.%d", [game.player.level])
	var all := WorldDB.areas()
	var target: GameData.AreaDef = WorldDB.area(area_id) if area_id != "" else null
	if target == null:
		target = _area if _area != null else (all[0] if not all.is_empty() else null)
	# 首次从结算界面打开时可直接出发。已经浏览过则尊重上次关闭时停留的层级。
	var first_clear := _area == null and game.place is Dungeon
	_zoom(target if area_id != "" or first_clear else _zoomed)
	_select_area(target, true)

	if _chart != null:
		var r := game.guide
		if r != null and (game.locating or (area_id != "" and r.area == target)):
			_locate()

## 普通开图保留记忆中的选择。只有点定位或从对应城门进入才主动选关。
func _locate() -> void:
	var r := game.guide
	if r == null:
		return
	if r.dungeon == null:
		_show_districts()
		return
	_chart.hide()
	_body.show()
	_zoom(r.area)
	if _dungeon != r.dungeon:
		_select_dungeon(r.dungeon)
	else:
		_refresh()

func _show_districts() -> void:
	if _records != null:
		_records.hide()
	if game.guide == null or game.guide.district == null:
		return
	_body.hide()
	_chart.show()
	_sync_route()

func _show_world() -> void:
	if _chart != null:
		_chart.hide()
	_body.show()
	_zoom(null)
	_refresh()

func _follow() -> void:
	var returning := game.place is Dungeon
	close()
	if returning:
		game.enter_town()

func _open_catalog(id := "") -> void:
	if _catalog == null or not _shade.visible:
		return
	_hide_loot_tip()
	_records.hide()
	_hunt_confirm = 0.0
	if _redeem != null:
		_redeem.text = I18n.t("Redeem")
	if id != "" and _dungeon != null and _difficulty != null:
		_catalog.open(game, id, _dungeon.id, _difficulty.index)
	else:
		_catalog.open(game)

func _from_trophy(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _trophy_slot != null:
		_open_catalog(_trophy_slot.stack.def.id)

func _from_loot(slot: ItemSlot, button: MouseButton, _shift: bool) -> void:
	if button == MOUSE_BUTTON_LEFT:
		_open_catalog(slot.stack.def.id)

func _sync_catalog() -> void:
	_catalog_button.text = I18n.t("Gear catalog")
	var t := game.goals.target
	_target_button.visible = not t.is_empty()
	if _target_button.visible:
		_target_button.text = I18n.t("Tracked route")
		_target_button.tooltip_text = I18n.f("%s  ·  %s  ·  %s  ·  %d clears", [I18n.t(ItemDB.item(t.id).display_name), I18n.t(WorldDB.dungeon(t.stage).display_name), I18n.t(WorldDB.difficulty(t.tier).display_name), t.clears])

func _resume_hunt() -> void:
	var t := game.goals.target
	if not t.is_empty():
		_locate_gear(t.stage, t.tier)

## 可提前查看未开放的关卡。难度沿用地图规则，不能越级选中或自动出发。
func _locate_gear(stage: String, tier: int) -> void:
	var d := WorldDB.dungeon(stage)
	var diff := WorldDB.difficulty(tier)
	if d == null or diff == null:
		return
	if _catalog != null:
		_catalog.hide()
	if _chart != null:
		_chart.hide()
	_body.show()
	_area = WorldDB.area_of(stage)
	_zoom(_area)
	_dungeon = d
	_difficulty = diff if game.is_unlocked(d, diff) else game.highest_unlocked(d)
	_status_time = 0.0
	_refresh()
	if diff != _difficulty and game.dungeon_unlocked(d):
		_flash_status(I18n.f("clear %s first", [I18n.t(WorldDB.difficulty(tier - 1).display_name)]))

func _guide_updated() -> void:
	if _shade.visible:
		_sync_route()

func _sync_route() -> void:
	if _chart == null:
		return
	_sync_catalog()
	var r := game.guide
	if r == null or r.district == null:
		_body.show()
		_chart.hide()
	var city := _chart.visible
	_sync_title(city)
	_chapter.text = ""
	_chapter.tooltip_text = ""
	_task.visible = r != null and (not city or r.dungeon != null)
	_district.visible = r != null and r.dungeon != null and r.district != null and not city
	_map.quest_route = r
	_map.queue_redraw()
	_hint.text = _hint_text()
	_hint.tooltip_text = ""
	if r == null:
		return
	_chapter.text = I18n.t(r.quest.display_name) + "   ·   " + r.objective(game.player)
	_chapter.tooltip_text = _chapter.text
	_chapter.mouse_filter = Control.MOUSE_FILTER_PASS
	_task.text = r.link()
	_district.text = I18n.t("Town route")
	if city:
		_chart.show_route(game, r)
		_browse.text = I18n.t("World map")
		_walk.text = I18n.t("Return to town") if game.place is Dungeon else I18n.t("Continue on foot")
		_hint.text = I18n.t("Follow the teal markers. Routes update as you move.")
	elif _zoomed == null and r.dungeon != null:
		_hint.text = I18n.t("The teal marker shows the region of your quest.")
	elif r.dungeon != null and _dungeon != r.dungeon:
		_hint.text = I18n.t("Browsing other dungeons. Click the quest destination above to return to its marker.")
	elif r.suggested:
		_hint.text = I18n.t("Suggested location. Enemy groups and drops can vary. You can choose another dungeon.")
	else:
		_hint.text = I18n.t("The teal marker shows your quest target. Select a difficulty before entering.") if r.dungeon != null else I18n.t("Open the quest destination to see the town route.")
	_hint.tooltip_text = _hint.text
	_hint.mouse_filter = Control.MOUSE_FILTER_PASS

func route_button() -> Button:
	return _task

func district_button() -> Button:
	return _district

## 关掉大地图, 人物恢复控制
func close() -> void:
	if _catalog != null:
		_catalog.hide()
	if _records != null:
		_records.hide()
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

## 第 index 个难度块, 进地牢的按钮(测试 / 截图用)
func chip(index: int) -> DifficultyChip:
	return _chips[index] if index >= 0 and index < _chips.size() else null

func enter_button() -> Button:
	return _enter

## 现在是不是放大看着某个大陆的大陆地图; null = 看的是世界地图
func zoomed_area() -> GameData.AreaDef:
	return _zoomed

## 大陆地图左上角那个回世界地图的按钮(测试 / 截图用)
func back_button() -> Button:
	return _back

## 地图上这个地牢的图片的中心(界面坐标, 测试点它用): 放大到它所属的大陆时是那张图片的正中;
## 看世界地图时是那块大陆陆地的中心(那里没有图片, 点下去放大到那个大陆)
func marker_center(def: GameData.DungeonDef) -> Vector2:
	return _map.get_global_rect().position + _map.marker_of(def)

## 世界地图上一块大陆陆地的中心(界面坐标)。放大着的时候那里没有陆地, 点了没用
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

## 放大到大陆 a 的大陆地图; null = 回到世界地图。放大着哪个大陆记着(关了再开还看着它), 选中的地牢不动
func _zoom(a: GameData.AreaDef) -> void:
	if _records != null:
		_records.hide()
	_zoomed = a
	_map.focus = a
	_map.clear_hover()
	_map.queue_redraw()

## 点了世界地图上的一块大陆: 选中它(和它的第一个地牢), 放大到它的大陆地图
func _pick_area(a: GameData.AreaDef) -> void:
	if _chart != null and game.guide != null and game.guide.area == a:
		_locate()
		return
	_zoom(a)
	_select_area(a, true)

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
	if _zoomed == null or _dungeon == null or _difficulty == null or dungeon_locked() or not game.is_unlocked(_dungeon, _difficulty):
		return
	close()
	game.enter_dungeon(_dungeon, null, _difficulty)

# ---------------------------------------------------------------- 刷新
## 城区、世界、大陆三层共用标题栏，返回入口只在大陆上出现。
func _sync_title(city: bool) -> void:
	_back.visible = not city and _zoomed != null
	_terrain.visible = _back.visible
	if city:
		_title.text = I18n.t(TownDB.start_town().display_name).to_upper()
	else:
		_title.text = I18n.t(_zoomed.display_name).to_upper() if _zoomed != null else I18n.t("WORLD MAP")

## 总览只预览大陆。鼠标移开还原上次的选择，不改变任务、关卡和难度。
func _preview_area(hover: GameData.AreaDef) -> void:
	if _zoomed != null or game == null:
		return
	_preview = hover if hover != null else _area
	_vista.queue_redraw()
	_overview.visible = _preview != null
	if _preview == null:
		return
	_area_name.text = I18n.t(_preview.display_name).to_upper()
	_area_levels.text = "Lv.%d – %d" % [_preview.levels.x, _preview.levels.y]
	_area_blurb.text = I18n.t(_preview.blurb)
	_opened_count = 0
	_clear_count = 0
	for d in _preview.dungeons:
		if game.dungeon_unlocked(d):
			_opened_count += 1
		if game.cleared_rank(d.id) > 0:
			_clear_count += 1
	var total := _preview.dungeons.size()
	_explored.text = I18n.f("Dungeons unlocked    %d / %d", [_opened_count, total])
	_completed.text = I18n.f("Dungeons cleared    %d / %d", [_clear_count, total])
	_progress.queue_redraw()
	_region_note.text = I18n.t("Select a region on the map to see its dungeons.")
	if _opened_count == 0 and total > 0:
		_region_note.text = _lock_text(game.unlock_state(_preview.dungeons[0]))

func _toggle_records() -> void:
	_records.visible = not _records.visible
	_map.clear_hover()
	_refresh_records()

func _track_goal(key: String) -> void:
	if _enter.disabled or not _records.visible:
		return
	game.records.toggle(_dungeon.id,_difficulty,key)
	_refresh_records()

func _refresh_records() -> void:
	if _records == null:
		return
	_challenge.visible = not _enter.disabled and not _records.visible
	if _enter.disabled:
		_records.hide()
		return
	var tracked := game.records.tracked(_dungeon.id,_difficulty)
	var best := game.records.best(_dungeon.id,_difficulty)
	_records.preview(best,tracked,_difficulty)
	var marks: Dictionary = best.get("medals",{})
	_challenge.text = I18n.f("Records  ·  %d/%d",[marks.size(),PersonalRecords.FEATS.size()])
	if tracked != "":
		_challenge.text = I18n.f("Goal  ·  %s",[I18n.t(PersonalRecords.TITLES[tracked])])

func _refresh() -> void:
	var overview := _zoomed == null
	if _chart == null:
		_sync_title(false)
		_hint.text = _hint_text()
	_overview.visible = overview
	_detail.visible = not overview
	_record.visible = not overview
	_boss.visible = not overview
	_vista.custom_minimum_size.y = 244 if overview else 168
	if overview:
		_preview_area(_map.hovered_area())
	_vista.queue_redraw()
	var has := _dungeon != null
	var locked := dungeon_locked()   # 没选中地牢也算锁着: 下面的东西都不给点
	_dungeon_name.text = I18n.t(_dungeon.display_name) if has else ""
	_dungeon_meta.text = I18n.n("%d room", "%d rooms", _dungeon.room_count, [_dungeon.room_count]) if has else ""
	_dungeon_desc.text = I18n.t(_dungeon.desc) if has else ""
	_boss.text = ""
	if has and _area != null and MonsterDB.has(_dungeon.boss):
		var enemy := RealmArt.enemy(_area.id, _dungeon.boss, _dungeon.id)
		var title := I18n.t(enemy.get("name", MonsterDB.monster(_dungeon.boss).display_name))
		_boss.text = I18n.f("Boss  ·  %s", [title])
	var best := game.highest_cleared(_dungeon) if has else null
	_record.text = I18n.f("Best  ·  %s", [I18n.t(best.display_name)]) if best != null else ""
	_record.add_theme_color_override("font_color", best.color.lightened(0.32) if best != null else UiKit.TEXT)
	_boss.position = Vector2(16, 130 if best == null else 105)
	_terrain.text = ""
	if has and _area != null and _difficulty != null and _difficulty.tactics.get("environment", false) and _dungeon.traps.is_empty() and not _area.encounters.is_empty():
		var local := TrapDB.trap(_area.encounters[0].get("trap", ""))
		if local != null and not local.hint.is_empty():
			_terrain.text = I18n.t(local.display_name) + "   ·   " + I18n.t(local.hint)
	var ok := has and _difficulty != null
	_monsters_line.text = I18n.f("Monsters   Lv.%d      HP x%s      Attack x%s", [_dungeon.monster_level(_difficulty), _mult(_difficulty.hp), _mult(_difficulty.damage)]) if ok else ""
	_difficulty_label.text = I18n.t("DIFFICULTY")
	if ok and not _difficulty.hint.is_empty():
		_difficulty_label.text += "    ·    " + I18n.t(_difficulty.hint)
	_difficulty_label.add_theme_color_override("font_color", _difficulty.color if ok else UiKit.HINT)
	if ok and _difficulty.boss_hp > 0.0:
		_monsters_line.text = I18n.f("Lv.%d    HP ×%s    Boss ×%s    ATK ×%s", [
			_dungeon.monster_level(_difficulty), _mult(_difficulty.hp), _mult(_difficulty.boss_hp), _mult(_difficulty.damage)])
	_rewards_line.text = I18n.f("Rewards      EXP x%s      drops x%s      gold x%s", [_mult(_difficulty.exp), _mult(_difficulty.drops), _mult(_difficulty.gold)]) if ok else ""
	var gem := game.jewel_for(_dungeon) if ok else ""
	_jewel_line.visible = not gem.is_empty()
	if _jewel_line.visible:
		_jewel_line.text = I18n.f("Guaranteed jewel  ·  %s ×%d", [JewelDB.title(gem), JewelDB.amount(_difficulty.index)])
		_jewel_line.add_theme_color_override("font_color", JewelDB.tone(gem).lightened(0.32))
	_enter.disabled = overview or locked or not ok or not game.is_unlocked(_dungeon, _difficulty)
	_refresh_records()
	if _status_time <= 0.0:
		_set_status(_default_status())
	for c: DifficultyChip in _chips:
		c.selected = ok and not locked and c.difficulty == _difficulty
		c.locked = locked or not ok or not game.is_unlocked(_dungeon, c.difficulty)
		c.level = _dungeon.monster_level(c.difficulty) if has else 0
		c.too_high = has and _dungeon.monster_level(c.difficulty) > game.player.level

	if _chart != null:
		_sync_route()
		if overview:
			_loot.hide()
			_hunt_confirm = 0.0
		else:
			_refresh_loot()
	_map.selected_area = _area
	_map.selected_dungeon = _dungeon
	_map.queue_redraw()

## 和右列分开排，选到未解锁的地牢也能查看。城镇路线、关闭地图都会隐藏这一整列。
func _build_loot() -> PanelContainer:
	_loot = PanelContainer.new()
	var face := StyleBoxFlat.new()
	face.bg_color = WardrobeTrim.SHADE
	face.border_color = WardrobeTrim.EDGE
	face.border_width_top = 1
	face.set_content_margin_all(5)
	face.content_margin_left = 12
	face.content_margin_right = 10
	_loot.add_theme_stylebox_override("panel", face)
	_loot_row = HBoxContainer.new()
	_loot_row.add_theme_constant_override("separation", 6)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 5)
	_loot.add_child(rows)
	_trophy_row = HBoxContainer.new()
	_trophy_row.add_theme_constant_override("separation", 12)
	_trophy_row.mouse_filter = Control.MOUSE_FILTER_STOP
	_trophy_row.gui_input.connect(_from_trophy)
	_trophy_row.mouse_entered.connect(_show_trophy_tip)
	_trophy_row.mouse_exited.connect(_hide_loot_tip)
	_trophy_row.draw.connect(_draw_trophy_row)
	rows.add_child(_trophy_row)
	rows.add_child(_loot_row)
	_hunt_row = HBoxContainer.new()
	_hunt_row.add_theme_constant_override("separation", 8)
	rows.add_child(_hunt_row)
	_loot.visibility_changed.connect(_hide_loot_tip)
	return _loot

func _refresh_loot() -> void:
	_hide_loot_tip()
	_refresh_trophy()
	_refresh_hunt()
	for child in _loot_row.get_children():
		_loot_row.remove_child(child)
		child.queue_free()
	_loot.hide()
	if _dungeon == null:
		return
	var gear := DropDB.trophies(_dungeon.boss, game.player.class_id)
	if not gear.is_empty():
		var rule := I18n.t("Guaranteed") if gear.size() == 1 else I18n.t("One at random")
		_loot_caption(I18n.t("Boss loot"), rule, WardrobeTrim.LIGHT)
		for id in gear:
			_add_loot(id, [_dungeon.boss], true)
	# 不同小怪能掉同一份补给。每种只摆一次，提示里列出全部来源。
	var sources: Dictionary[String, Array] = {}
	var enemies := _dungeon.monsters + _dungeon.boss_minions
	if _dungeon.elite_rooms > 0:
		enemies += _dungeon.elites
	for spawn in enemies:
		for id in DropDB.provisions(spawn.id):
			if not sources.has(id):
				sources[id] = []
			if spawn.id not in sources[id]:
				sources[id].append(spawn.id)
	if not sources.is_empty():
		_loot_caption(I18n.t("Enemy loot"), I18n.t("May drop"), QuestChart.SEA)
		for id in sources:
			_add_loot(id, sources[id], gear.is_empty())
	var piece := HuntDB.single(_dungeon.id, game.player.class_id)
	if piece != "" and _difficulty != null:
		var rate := HuntDB.single_rates(_difficulty.index)
		var title := I18n.t("Extra gear")
		if sources.is_empty():
			_loot_caption(title, I18n.f("Boss %d%%", [rate.boss]), WardrobeTrim.LIGHT)
		var note := I18n.f("Normal %d%% · Elite %d%% · Boss %d%%", [rate.normal, rate.elite, rate.boss]) if _dungeon.elite_rooms > 0 else I18n.f("Normal %d%% · Boss %d%%", [rate.normal, rate.boss])
		_hunt_item(piece, title, note, _loot_row)
	# 限定镶材与装备、散件各自独立结算。预览直接读取正式概率表。
	var heart := HeartDB.material_for(_dungeon.id)
	if heart != "" and _difficulty != null:
		var rate := I18n.f("Boss %d%%", [HeartDB.chance(_dungeon.id,_difficulty.index)])
		var title := I18n.t(ItemDB.item(heart).display_name)
		_hunt_item(heart, rate, I18n.t(_difficulty.display_name), _loot_row)
		_loot_caption(title, rate, Color(HeartDB.materials()[heart].color))
	_loot.visible = _trophy_row.visible or _loot_row.get_child_count() > 0 or _hunt_row.visible

## 首领专属按实际关卡查，不能按多个首领共用的怪物模板查。整行共用一个悬停区。
func _refresh_trophy() -> void:
	_trophy_slot = null
	for child in _trophy_row.get_children():
		_trophy_row.remove_child(child)
		child.queue_free()
	_trophy_row.hide()
	if _dungeon == null or _difficulty == null:
		return
	var id := BossTrophyDB.item_for(_dungeon.id)
	if id.is_empty():
		return
	_trophy_slot = _loot_slot(id, _trophy_row)
	_trophy_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var item := _trophy_slot.stack.def
	var title := VBoxContainer.new()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_constant_override("separation", 0)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_trophy_row.add_child(title)
	UiKit.label(I18n.t("Boss exclusive"), WardrobeTrim.LIGHT, 12, title)
	UiKit.label(I18n.t(item.display_name), ItemDB.rarity_color(item.rarity).lightened(0.3), 14, title)
	var effect := UiKit.label(I18n.t(item.desc), WardrobeTrim.TEXT, 13, _trophy_row)
	effect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect.max_lines_visible = 2
	effect.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UiKit.label(I18n.t(_difficulty.display_name), _difficulty.color.lightened(0.3), 13, _trophy_row)
	UiKit.label("%d%%" % BossTrophyDB.chance(_difficulty.index), WardrobeTrim.LIGHT, 17, _trophy_row)
	_trophy_row.show()

func _draw_trophy_row() -> void:
	var bounds := Rect2(-9, -3, _trophy_row.size.x + 17, _trophy_row.size.y + 5)
	_trophy_row.draw_rect(bounds, Color(WardrobeTrim.GOLD, 0.09))
	_trophy_row.draw_line(bounds.position, Vector2(bounds.position.x, bounds.end.y), WardrobeTrim.GOLD, 2)

func _show_trophy_tip() -> void:
	if items == null or _trophy_slot == null or not _trophy_slot.is_visible_in_tree():
		return
	_showing_loot_tip = true
	var hint := I18n.f("%s · %d%%", [I18n.t(_difficulty.display_name), BossTrophyDB.chance(_difficulty.index)])
	var stack := _trophy_slot.stack
	items.show_item_tooltip(stack.def, hint, I18n.t("Base stats shown. Extra affixes vary."), stack, PackedStringArray(), true, layer)

func _loot_caption(title: String, rule: String, tint: Color) -> void:
	var caption := VBoxContainer.new()
	caption.add_theme_constant_override("separation", 0)
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_loot_row.add_child(caption)
	UiKit.label(title, tint, 14, caption)
	UiKit.label(rule, WardrobeTrim.MUTED, 12, caption)

## 第一行末尾按角色和当前难度展示本关散件与概率，第二行单列关卡目标。重选关卡、难度、语言或关窗时确认都作废。
func _refresh_hunt() -> void:
	_hunt_confirm = 0.0
	_redeem = null
	for child in _hunt_row.get_children():
		_hunt_row.remove_child(child)
		child.queue_free()
	_hunt_row.hide()
	if _dungeon == null or _difficulty == null:
		return
	var id := HuntDB.target(_dungeon.id, game.player.class_id)
	if id.is_empty():
		return
	_hunt_row.show()
	var tier := _difficulty.index
	var info := HuntDB.room_info(_dungeon.id)
	var rate := HuntDB.rates(tier)
	var supplies := HuntDB.supplies()
	var item := ItemDB.item(id)
	var names := I18n.f("Boss %d%% · Elite %d%%", [rate.boss, rate.elite]) if _dungeon.elite_rooms > 0 else I18n.f("Boss %d%%", [rate.boss])
	var note := I18n.t("Salvage for one seal. Exchange rolls fresh affixes.")
	if tier >= 2:
		note = I18n.t("Dropped gear · first affix at maximum." if tier >= 3 else "Dropped gear · first affix in upper half.") + " " + note
	_hunt_item(id, names, note)
	_hunt_labels(I18n.t(item.display_name), names, ItemDB.rarity_color(item.rarity).lightened(0.32))
	_spring(_hunt_row)
	_hunt_item(info.supply, I18n.t("Regional provisions"), I18n.f("Normal %d%% · Elite %d%% · Boss %d%%", [supplies.normal, supplies.elite, supplies.boss]))
	UiKit.label(I18n.t(ItemDB.item(info.supply).display_name), QuestChart.SEA, 13, _hunt_row)
	_spring(_hunt_row)
	var chance := I18n.f("Boss %d%%", [rate.relic])
	_hunt_item(info.relic, I18n.t("Regional relic"), chance)
	_hunt_labels(I18n.t("Regional relic"), chance, QuestChart.SEA)
	_spring(_hunt_row)
	_hunt_item(HuntDB.SEAL, I18n.t("Guaranteed"), I18n.t("Redeem on an unlocked dungeon."))
	_hunt_labels(I18n.f("Seals %d/%d", [game.player.inventory.count_of(HuntDB.SEAL), HuntDB.price(id)]), I18n.f("Boss +%d", [rate.seals]), WardrobeTrim.LIGHT)
	_redeem = UiKit.button(I18n.t("Redeem"))
	_redeem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_redeem.custom_minimum_size.x = 94
	_redeem.disabled = dungeon_locked() or game.player.inventory.count_of(HuntDB.SEAL) < HuntDB.price(id)
	_redeem.pressed.connect(_redeem_hunt.bind(_redeem, id))
	_hunt_row.add_child(_redeem)

func _hunt_labels(title: String, detail: String, tint: Color) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hunt_row.add_child(box)
	UiKit.label(title, tint, 14, box)
	UiKit.label(detail, WardrobeTrim.MUTED, 12, box)

func _hunt_item(id: String, hint: String, note: String, row: HBoxContainer = _hunt_row) -> void:
	var slot := _loot_slot(id, row)
	slot.mouse_entered.connect(func() -> void:
		if items != null and slot.is_visible_in_tree():
			_showing_loot_tip = true
			items.show_item_tooltip(slot.stack.def, hint, note, slot.stack, PackedStringArray(), slot.stack.def.type == ItemDef.Type.EQUIPMENT, layer))
	slot.mouse_exited.connect(_hide_loot_tip)

func _redeem_hunt(button: Button, id: String) -> void:
	if button != _redeem or not button.is_visible_in_tree() or button.disabled:
		return
	if game.player.inventory.room_for(ItemDB.item(id)) <= 0:
		_flash_status(I18n.t("Free a gear slot first."))
		return
	if _hunt_confirm <= 0.0:
		_hunt_confirm = 4.0
		button.text = I18n.t("Confirm")
		return
	button.disabled = true
	if game.player.inventory.redeem_hunt(game, _dungeon, id):
		_set_status([I18n.f("Received · %s", [I18n.t(ItemDB.item(id).display_name)]), UiKit.GOOD])
		_status_time = STATUS_TIME
	_refresh_loot()

func _loot_slot(id: String, row: HBoxContainer) -> ItemSlot:
	var def := ItemDB.item(id)
	var slot := ItemSlot.new()
	slot.wardrobe_slot = true
	slot.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	slot.custom_minimum_size = Vector2(36, 36)
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.stack = ItemStack.new(def)
	row.add_child(slot)
	if def.type == ItemDef.Type.EQUIPMENT:
		slot.clicked.connect(_from_loot)
	return slot

func _add_loot(id: String, sources: Array, show_name: bool) -> void:
	var slot := _loot_slot(id, _loot_row)
	var def := slot.stack.def
	slot.mouse_entered.connect(_show_loot_tip.bind(slot, sources))
	slot.mouse_exited.connect(_hide_loot_tip)
	if show_name:
		var name_label := UiKit.label(I18n.t(def.display_name), ItemDB.rarity_color(def.rarity).lightened(0.3), 13, _loot_row)
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.mouse_filter = Control.MOUSE_FILTER_STOP
		name_label.mouse_entered.connect(_show_loot_tip.bind(slot, sources))
		name_label.mouse_exited.connect(_hide_loot_tip)

func _show_loot_tip(slot: ItemSlot, sources: Array) -> void:
	if items == null or not slot.is_visible_in_tree():
		return
	_showing_loot_tip = true
	var names: PackedStringArray = []
	for id: String in sources:
		var art := RealmArt.enemy(WorldDB.area_of(_dungeon.id).id, id, _dungeon.id)
		var title := I18n.t(art.get("name", MonsterDB.monster(id).display_name))
		if title not in names:
			names.append(title)
	var hint := I18n.f("Dropped by %s", [" · ".join(names)])
	var gear := slot.stack.def.type == ItemDef.Type.EQUIPMENT
	var note := I18n.t("Base stats shown. Extra affixes vary.") if gear else ""
	var extra := PackedStringArray()
	var material := DropDB.trophy_material(_dungeon.boss) if gear else ""
	if not material.is_empty():
		extra.append(I18n.f("Also drops %s ×1", [I18n.t(ItemDB.item(material).display_name)]))
	items.show_item_tooltip(slot.stack.def, hint, note, slot.stack, extra, gear, layer)

func _hide_loot_tip() -> void:
	if _showing_loot_tip:
		_showing_loot_tip = false
		items.hide_item_tooltip()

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
	return I18n.num(v, 0 if v == floorf(v) else (1 if is_equal_approx(v * 10.0, roundf(v * 10.0)) else 2))

## 最下面那行操作提示(已翻译): 开 / 关大地图的键从输入映射读(玩家改了按键跟着换, 见 Settings)
func _hint_text() -> String:
	return I18n.f("%s / Esc  close", [SkillDB.action_key("toggle_world_map")])

func retranslate() -> void:
	if _catalog != null:
		_catalog.retranslate()
	if _title == null:
		return
	_title.text = I18n.t("WORLD MAP")
	_hint.text = _hint_text()
	_difficulty_label.text = I18n.t("DIFFICULTY")
	_enter.text = I18n.t("Enter dungeon")
	_close.text = I18n.t("Close")
	_back.text = I18n.t("World map")
	_fit_texts()
	if _shade.visible and game != null:
		_level_label.text = I18n.f("You  ·  Lv.%d", [game.player.level])
		_refresh()

# ---------------------------------------------------------------- 构建
## 右栏只显示当前地点，总览和选关共用一幅横图。
func _build_side() -> VBoxContainer:
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = SIDE_WIDTH
	side.add_theme_constant_override("separation", 10)
	_vista = Control.new()
	_vista.draw.connect(_draw_vista)
	side.add_child(_vista)

	_overview = VBoxContainer.new()
	_overview.add_theme_constant_override("separation", 13)
	side.add_child(_overview)
	var region := HBoxContainer.new()
	_overview.add_child(region)
	_area_name = UiKit.label("", WardrobeTrim.LIGHT, 24, region)
	_spring(region)
	_area_levels = UiKit.label("", WardrobeTrim.TEXT, 16, region)
	_area_blurb = UiKit.label("", WardrobeTrim.MUTED, 15, _overview)
	_wrap(_area_blurb)
	_rule(_overview)
	var counts := HBoxContainer.new()
	counts.add_theme_constant_override("separation", 20)
	_overview.add_child(counts)
	_explored = UiKit.label("", QuestChart.SEA, 15, counts)
	_completed = UiKit.label("", WardrobeTrim.LIGHT, 15, counts)
	for label: Label in [_explored, _completed]:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress = Control.new()
	_progress.custom_minimum_size.y = 6
	_progress.draw.connect(_draw_progress)
	_overview.add_child(_progress)
	_region_note = UiKit.label("", WardrobeTrim.MUTED, 14, _overview)
	_wrap(_region_note)

	_detail = VBoxContainer.new()
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 8)
	side.add_child(_detail)
	var head := HBoxContainer.new()
	_detail.add_child(head)
	_dungeon_name = UiKit.label("", WardrobeTrim.LIGHT, 23, head)
	_spring(head)
	_dungeon_meta = UiKit.label("", WardrobeTrim.TEXT, 14, head)
	_dungeon_desc = UiKit.label("", WardrobeTrim.MUTED, 14, _detail)
	_wrap(_dungeon_desc)
	_rule(_detail)
	_difficulty_label = UiKit.label("", UiKit.HINT, 14, _detail)
	_chips_box = HBoxContainer.new()
	_chips_box.add_theme_constant_override("separation", CHIP_GAP)
	_detail.add_child(_chips_box)
	_monsters_line = UiKit.label("", WardrobeTrim.MUTED, 14, _detail)
	_rewards_line = UiKit.label("", WardrobeTrim.LIGHT, 14, _detail)
	_jewel_line = UiKit.label("", WardrobeTrim.TEXT, 14, _detail)
	_jewel_line.hide()
	_status = UiKit.label("", UiKit.KEY, 14, _detail)
	_wrap(_status)
	_status.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_enter = UiKit.button(I18n.t("Enter dungeon"))
	_enter.pressed.connect(_on_enter)
	QuestTrim.primary(_enter)
	_enter.custom_minimum_size.y = 43
	_detail.add_child(_enter)
	_boss = UiKit.label("", WardrobeTrim.TEXT, 17)
	_record = UiKit.label("", UiKit.TEXT, 14)
	_record.position = Vector2(16, 132)
	for label: Label in [_boss, _record]:
		label.add_theme_constant_override("outline_size", 4)
		_vista.add_child(label)
	return side

func _rule(parent: Container) -> void:
	var rule := ColorRect.new()
	rule.color = WardrobeTrim.EDGE
	rule.custom_minimum_size.y = 1
	parent.add_child(rule)

func _draw_progress() -> void:
	if _preview == null or _preview.dungeons.is_empty():
		return
	var total := _preview.dungeons.size()
	var width := (_progress.size.x - 20) / 2
	for i in 2:
		var count := _opened_count if i == 0 else _clear_count
		var tint := QuestChart.SEA if i == 0 else WardrobeTrim.LIGHT
		for j in total:
			var r := Rect2(i * (width + 20) + j * width / total, 0, width / total - 3, 6)
			_progress.draw_colored_polygon(BattleTrim.bevel(r, 2), tint if j < count else Color("49424f"))

## 大图使用实际场景和首领原画。没有单独场景的关卡沿用当地实景。
func _draw_vista() -> void:
	var bounds := Rect2(Vector2.ZERO, _vista.size)
	var image: Texture2D
	var boss: Texture2D
	if _zoomed != null and _dungeon != null and _area != null:
		image = RealmArt.crop(RealmArt.room(_area.id, "normal", _dungeon.id))
		if image == null:
			image = MapView.dungeon_art(_dungeon, _area)
		boss = RealmArt.crop(RealmArt.enemy(_area.id, _dungeon.boss, _dungeon.id))
	elif _preview != null:
		image = RealmArt.crop(RealmArt.find("areas", _preview.id))
	QuestChart.photo(_vista, image, bounds, Color.WHITE)
	var rim := BattleTrim.bevel(bounds, 6)
	if _detail.visible:
		# 左侧叠一层由深至浅的色带，浅色背景上也能看清首领名和最高战绩。
		var dark := Color("10101e", 0.84)
		var light := Color("10101e", 0.07)
		_vista.draw_polygon(rim, PackedColorArray([dark, light, light, light, light, dark, dark, dark]))
		if boss != null:
			var scale_factor := minf(182.0 / boss.get_width(), 156.0 / boss.get_height())
			var extent := boss.get_size() * scale_factor
			var frame := Rect2(Vector2(bounds.end.x - extent.x - 10, (bounds.size.y - extent.y) * 0.5), extent)
			_vista.draw_texture_rect(boss, Rect2(frame.position + Vector2(-3, 3), extent), false, Color("0d0f20", 0.69))
			_vista.draw_texture_rect(boss, frame, false)
	BattleTrim.line(_vista, rim, WardrobeTrim.GOLD, 1.5)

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

## 两段说明(大陆的 / 选中的地牢的)各留几行高: 所有大陆 / 所有地牢里折行后行数最多的那一段的行数。
## 左边的地图和右边的面板一样高: 选中的换了、说明有长有短, 窗口就跟着忽高忽低, 地图上的地牢图片也跟着跳——所以两段说明的高度定死,
## 短的下面空着。换语言后重算(retranslate)
func _fit_texts() -> void:
	var blurbs: Array[String] = []
	var descs: Array[String] = []
	for a in WorldDB.areas():
		blurbs.append(I18n.t(a.blurb))
		for d in a.dungeons:
			descs.append(I18n.t(d.desc))
	_fit_label(_area_blurb, blurbs)
	_fit_label(_dungeon_desc, descs)

## label 的高度留到 texts 里折行行数最多的那一段
static func _fit_label(label: Label, texts: Array[String]) -> void:
	var lines := 1
	for text in texts:
		lines = maxi(lines, _line_count(label, text))
	label.custom_minimum_size.y = _line_height(label) * float(lines)

## 一行多高(label 自己的字体和行距)
static func _line_height(label: Label) -> float:
	return label.get_theme_font("font").get_height(label.get_theme_font_size("font_size")) + float(label.get_theme_constant("line_spacing"))

## text 在 label 里按它的宽度折行之后占几行(空的算一行)
static func _line_count(label: Label, text: String) -> int:
	if text.is_empty():
		return 1
	var para := TextParagraph.new()
	para.add_string(text, label.get_theme_font("font"), label.get_theme_font_size("font_size"))
	para.width = label.custom_minimum_size.x
	return maxi(1, para.get_line_count())

func _spring(parent: Container) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(c)
