class_name ClearUI
extends CanvasLayer
## 普通模式单列当前首领房的待拾取物品，通过 Game 一键收取。已获得的战利品仍只读 RunLog。
## 通关结算画面: 清空 Boss 房的时候弹出来(和 DNF 的通关结算一样), 写这一趟地牢拿到了什么,
## 下面是三个去向。数据在 RunLog 里(Game 进地牢时开的那一份), 这里只读它、显示它。
##
##   标题下面:  地牢的名字 + 这一带的难度。普通模式有战斗记录时展示本趟评分和下次建议。
##   左边:      用时 / 这一带得了多少经验 / 捡了多少金币 / 升了几级
##   右边:      战利品 = 捡起来的怪物掉落(图标 + 名字 + 个数, 一次露 LOOT_ROWS 行, 多了滚动; 一个都没捡到时写一句)
##   按钮:      再打一次(= R, 新的布局、同一个难度) / 选择地下城(在地牢里打开大地图) / 回城(= B)
##
## 操作:
##   R / B / N   和平时一样, 由 Game 处理(结算画面不拦它们)
##   Esc         收起结算画面。它排在场景树里所有窗口的前面, 别的窗口开着时 Esc 先关那些(一次只关一个窗口)
##   拖标题那一行  把结算画面拖走(位置记在设置文件里; 右键点标题回默认的地方, 见 UiWindow)
## 不锁人物: 通关以后还能在地牢里走动、捡东西, 这一趟的记录接着记, 画面上的数跟着变(RunLog.changed)。
## 开始切换地点(再打一次 / 回城 / 选了别的地牢)、地牢重新 build、离开地牢时收起来。
## 图层: 和 HUD / 技能 / 人物窗口同一层, 在物品栏界面(2)下面; 弹出来的时候提到最前(UiWindow): 开着的物品栏 / 人物属性窗口不会盖住它——
## 它 640 宽、摆在窗口带的哪儿都会和这两扇窗口叠, 通关那一刻要看的是它。手里拿着物品点到这个面板上不算扔(main.gd 把 panels() 交给 ItemUI)。
## 文字都过 I18n.t / I18n.f(见 i18n.gd): 写死的标题 / 行名 / 按钮 / 提示记着是哪几个控件, 换语言的时候 retranslate() 重写;
## 地牢的名字、难度、物品的名字显示时才翻译

## 实物清单从本趟第一次拾取装备起开放。合并计数仍留在战利品栏，逐件鉴定用另一层。
signal appraisal_requested
var _appraise: Button

## 面板多宽
const WIDTH := 640.0
## 左边三行统计多宽 / 两栏之间隔多少
const STATS_WIDTH := 208.0
const COLUMN_GAP := 16.0
## 战利品一次露几行、一行多高
const LOOT_ROWS := 4
const LOOT_ROW := 24.0
## 面板的底边离底部那一排的顶多远(和精英 / Boss 的大血条一样)
const GAP_ABOVE_ROW := 8.0
## 左边几行统计的名字(英文原文, 翻译键); "Gold" 是金币在配置里的名字(ShopDB), 这里不另写一句
const ROW_KEYS := ["Time", "EXP gained", "Gold", "Level"]

## 游戏流程(再打一次 / 选地牢 / 回城, 人物的等级)在 Game 里
var game: Game = null

var _window: PanelContainer
var _title: Label
var _sub: Label
## 几行统计: ROW_KEYS 里的键 -> 行名的 Label / 值的 Label
var _captions: Dictionary = {}
var _values: Dictionary = {}
var _loot_heading: Label
var _pending: HBoxContainer
var _pick_all: Button
var _collecting := false
var _left_behind := false
var _loot_box: VBoxContainer
var _retry: Button
var _choose: Button
var _town: Button
var _chapter: ChapterPlaque
var _rating: RatingPlaque
var _jewel_line: Label
## 标题右侧在战利品和本趟纪录之间切换。原有拾取、路线和再战仍使用同一份 RunLog。
var _overview: VBoxContainer
var _review: Button
var _records: RecordBoard
var _route: Button
var _hint: Label
## 正显示着的那一份记录
var _run: RunLog = null

func _ready() -> void:
	_window = PanelContainer.new()
	_window.add_theme_stylebox_override("panel", UiKit.panel_style())
	# 屏幕正中, 底边贴在底部那一排的上面, 往上长
	_window.anchor_left = 0.5
	_window.anchor_right = 0.5
	_window.anchor_top = 1.0
	_window.anchor_bottom = 1.0
	_window.offset_left = -WIDTH * 0.5
	_window.offset_right = WIDTH * 0.5
	_window.offset_bottom = -(UiKit.BOTTOM + UiKit.ROW_HEIGHT + GAP_ABOVE_ROW)
	_window.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_window.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_window.visible = false
	add_child(_window)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_window.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_title = UiKit.label(I18n.t("DUNGEON CLEAR"), UiKit.KEY, 18, head)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not Game.dev_mode:
		_review = UiKit.button("")
		_review.add_theme_font_size_override("font_size",14)
		WardrobeTrim.button(_review)
		_review.add_theme_color_override("font_color",QuestChart.SEA)
		_review.pressed.connect(_toggle_review)
		head.add_child(_review)
	_title.mouse_filter = Control.MOUSE_FILTER_STOP   # 标题是把结算画面拖走的把手: 接鼠标
	var subtitle := HBoxContainer.new()
	box.add_child(subtitle)
	_sub = UiKit.label("", UiKit.HINT, 12, subtitle)
	_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sub.clip_text = true
	_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_appraise = UiKit.button("")
	WardrobeTrim.button(_appraise,true)
	_appraise.add_theme_font_size_override("font_size",14)
	_appraise.add_theme_color_override("font_color",LootFilter.TRACK_COLOR)
	_appraise.pressed.connect(appraisal_requested.emit)
	subtitle.add_child(_appraise)
	_appraise.hide()
	var frame := box
	if not Game.dev_mode:
		_records = RecordBoard.new()
		frame.add_child(_records)
		_overview = VBoxContainer.new()
		_overview.add_theme_constant_override("separation",6)
		frame.add_child(_overview)
		box = _overview

	if not Game.dev_mode:
		_rating = RatingPlaque.new()
		box.add_child(_rating)
		_rating.hide()

	_jewel_line = UiKit.label("", WardrobeTrim.TEXT, 14, box)
	_jewel_line.hide()

	# 主体: 左边三行统计, 右边战利品
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", COLUMN_GAP)
	box.add_child(body)
	var stats := GridContainer.new()
	stats.columns = 2
	stats.custom_minimum_size.x = STATS_WIDTH
	stats.add_theme_constant_override("h_separation", 16)
	stats.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(stats)
	for key: String in ROW_KEYS:
		_captions[key] = UiKit.label(I18n.t(key), UiKit.HINT, 13, stats)
		_values[key] = UiKit.label("", UiKit.TEXT, 13, stats)
	var loot := VBoxContainer.new()
	loot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loot.add_theme_constant_override("separation", 4)
	body.add_child(loot)
	_loot_heading = UiKit.label(I18n.t("Loot"), UiKit.HINT, 11, loot)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0.0, LOOT_ROWS * LOOT_ROW)
	loot.add_child(scroll)
	_loot_box = VBoxContainer.new()
	_loot_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_loot_box.add_theme_constant_override("separation", 2)
	scroll.add_child(_loot_box)

	if not Game.dev_mode:
		var bar := HBoxContainer.new()
		box.add_child(bar)
		_pending = HBoxContainer.new()
		_pending.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pending.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_pending.add_theme_constant_override("separation", 6)
		bar.add_child(_pending)
		_pick_all = UiKit.button("")
		_pick_all.pressed.connect(_on_pick_all)
		WardrobeTrim.button(_pick_all, true)
		_pick_all.custom_minimum_size.x = 116
		_pick_all.add_theme_color_override("font_color", WardrobeTrim.LIGHT)
		bar.add_child(_pick_all)
		_chapter = ChapterPlaque.new()
		box.add_child(_chapter)
		_route = UiKit.button("")
		WardrobeTrim.button(_route)
		_route.add_theme_color_override("font_color", QuestChart.SEA)
		_route.pressed.connect(_open_route)
		box.add_child(_route)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	frame.add_child(buttons)
	_retry = UiKit.button(_retry_text())
	_retry.pressed.connect(_on_retry)
	buttons.add_child(_retry)
	_choose = UiKit.button(I18n.t("Choose dungeon"))
	_choose.pressed.connect(_on_choose)
	buttons.add_child(_choose)
	_town = UiKit.button(_town_text())
	_town.pressed.connect(_on_town)
	buttons.add_child(_town)
	if not Game.dev_mode:
		WardrobeTrim.panel(_window)
		for button: Button in [_retry, _choose, _town]:
			WardrobeTrim.button(button, true)
	_hint = UiKit.label(_hint_text(), UiKit.HINT, 11, frame)
	UiWindow.attach(self, _window, _title, "results")

## 接上游戏流程(main.gd 调): 通关了弹出结算画面; 这一趟的记录换了一份、开始切换地点时收起来
func bind_game(p_game: Game) -> void:
	game = p_game
	if _route != null:
		game.guide_changed.connect(_sync_route)
	game.dungeon_results.connect(show_results)
	game.run_changed.connect(_on_run_changed)
	game.transition_started.connect(hide_results)

# ---------------------------------------------------------------- 输入
func _unhandled_input(event: InputEvent) -> void:
	# Esc 收起它。R / B / N 不拦: 和平时一样由 Game 处理
	if _window.visible and event.is_action_pressed("ui_cancel"):
		hide_results()
		get_viewport().set_input_as_handled()

## 这一趟的记录换了一份(再打一次 / 换了地点 / 地牢重新 build; 离开地牢时是 null): 不是正在显示的那一份就收起来
func _on_run_changed(run: RunLog) -> void:
	if run != _run:
		hide_results()

## 弹出结算画面, 显示这一趟的记录。它之后再变(通关以后接着捡东西、打别的房间里剩下的怪), 画面跟着变
func show_results(run: RunLog) -> void:
	_listen(false)
	_run = run
	if _records != null:
		_records.hide()
		_overview.show()
	_left_behind = false
	var dungeon := game.place as Dungeon
	if _pending != null and dungeon != null and not dungeon.room_entered.is_connected(_room_changed):
		dungeon.room_entered.connect(_room_changed)
	_listen(true)
	_window.visible = true
	_refresh()

## 收起结算画面
func hide_results() -> void:
	_listen(false)
	_run = null
	_window.visible = false

func is_open() -> bool:
	return _window.visible

## 正显示着的那一份记录; 收着的时候是 null
func run() -> RunLog:
	return _run

## 物品栏界面判断"鼠标是不是在窗口里面"要用: 手里拿着物品点到这个窗口上, 不算点到窗口外面, 不会扔
func panels() -> Array[Control]:
	return [_window]

# ---------------------------------------------------------------- 读画面上的字(测试 / 截图用)
func title_text() -> String:
	return _title.text

## 名字下面的一行: 地牢的名字 + 这一带的难度
func subtitle_text() -> String:
	return _sub.text

## 几行统计: 行的名字 -> 值
func rows() -> Dictionary:
	var result := {}
	for key: String in ROW_KEYS:
		result[I18n.t(key)] = _values[key].text
	return result

## 战利品的第 index 行: {"id": 物品 id, "name": 名字, "count": 个数那一格的字(只有 1 个时是空的), "color": 名字的颜色}。
## 没有这一行(或者显示的是"什么都没捡到")返回空字典
func loot_row(index: int) -> Dictionary:
	if index < 0 or index >= _loot_box.get_child_count():
		return {}
	var row: Control = _loot_box.get_child(index)
	if not row.has_meta("id"):
		return {}   # "什么都没捡到"那一句(见 empty_text)
	return {
		"id": str(row.get_meta("id", "")),
		"name": row.get_child(1).text,
		"count": row.get_child(row.get_child_count() - 1).text if row.get_child_count() > 3 else "",
		"color": row.get_child(1).get_theme_color("font_color"),
	}

## 战利品一共几行(只算真的物品; "什么都没捡到"那句不算)
func loot_rows() -> int:
	var n := 0
	for row in _loot_box.get_children():
		if row.has_meta("id"):
			n += 1
	return n

## 没有战利品时写着的那一句; 有战利品时是空串
func empty_text() -> String:
	if _loot_box.get_child_count() == 1 and not _loot_box.get_child(0).has_meta("id"):
		return _loot_box.get_child(0).text
	return ""

func retry_button() -> Button:
	return _retry

func choose_button() -> Button:
	return _choose

func town_button() -> Button:
	return _town

func hint_text() -> String:
	return _hint.text

# ---------------------------------------------------------------- 刷新
func _toggle_review() -> void:
	_records.visible = not _records.visible
	_overview.visible = not _records.visible
	_refresh()

func _summary() -> String:
	if _records.visible:
		return I18n.t("Back to loot")
	var count := 0
	for key: String in PersonalRecords.STATS:
		if PersonalRecords.delta(_run,key) > 0:
			count += 1
	var title := I18n.t("First record") if _run.previous.is_empty() else I18n.t("Personal records")
	if count > 0:
		title = I18n.f("New best ×%d",[count])
	return title+"    ·    "+I18n.f("Challenges  %d/%d",[_run.medals.size(),PersonalRecords.FEATS.size()])+"   ›"

## 记录变了: 按它重写一遍(只在开着的时候)
func _refresh() -> void:
	if _run == null or not _window.visible or game == null or _collecting:
		return
	if _chapter != null:
		_review.visible = not _run.result.is_empty()
		_review.text = _summary()
		_records.review(_run)
		_rating.visible = _run.rating.started()
		_rating.show_card(_run.rating)
		_chapter.results(_run, game)
	_sync_route()
	_sub.text = I18n.t(_run.def.display_name) + "  ·  " + _run.def.describe(_run.difficulty)
	_sub.tooltip_text = _sub.text
	_appraise.visible = _run == game.loot_report() and not _run.gear.is_empty()
	_appraise.text = I18n.f("Appraise gear · %d",[_run.gear.size()])+"   ›"
	_values["Time"].text = _run.time_text()
	_values["EXP gained"].text = "+%s" % I18n.num(_run.exp)
	_values["Gold"].text = "+%s G" % I18n.num(_run.gold)
	_values["Level"].text = _level_text()
	_refresh_jewel()
	_rebuild_loot()
	_pending_row()

## 只读本趟结算快照。拾取、查看个人纪录和切换语言都不会再次入匣。
func _refresh_jewel() -> void:
	var earned := _run.jewel
	_jewel_line.visible = not earned.is_empty()
	if earned.is_empty():
		return
	var id: String = earned.id
	var parts := PackedStringArray([I18n.f("To jewel case  ·  %s ×%d", [JewelDB.title(id), earned.amount])])
	if earned.before == 0:
		parts.append(I18n.f("New · Rank %d", [earned.rank]))
	elif earned.rank > earned.before:
		parts.append(I18n.f("Rank up · %d → %d", [earned.before, earned.rank]))
	elif earned.rank < JewelDB.settings.tiers.size():
		parts.append(I18n.f("Next rank · %d/%d", [earned.count, int(JewelDB.settings.tiers[earned.rank])]))
	if earned.dust > 0:
		parts.append(I18n.f("Overflow · Stardust +%d", [earned.dust]))
	_jewel_line.text = "     ".join(parts)
	if earned.has("lines") and GemTraits.valid(earned.lines):
		var lines: Array = earned.lines
		_jewel_line.text += "\n"+I18n.f("Identified  ·  %s    /    %s",[GemTraits.describe(lines[0]),GemTraits.describe(lines[1])])
	elif earned.get("credit",0) > 0:
		_jewel_line.text += "\n"+I18n.f("Free reforge for %s  +1",[JewelDB.title(id)])
	_jewel_line.add_theme_color_override("font_color", JewelDB.tone(id).lightened(0.32))

func _room_changed(_cell: Vector2i, _room: Room) -> void:
	if is_open():
		_pending_row()

func _on_pick_all() -> void:
	if not is_open() or _collecting or game.run != _run:
		return
	_collecting = true
	game.collect_boss_spoils()
	_collecting = false
	_left_behind = not game.boss_spoils().is_empty()
	_refresh()

## 待拾取和已入包分开列，按真实优先顺序预览。成功后保留占位高度，防止连点误按重试。
func _pending_row() -> void:
	if _pending == null:
		return
	for child in _pending.get_children():
		_pending.remove_child(child)
		child.queue_free()
	var drops := game.boss_spoils()
	_pick_all.disabled = drops.is_empty()
	_pick_all.text = I18n.t("Loot collected" if drops.is_empty() else "Pick up all")
	if drops.is_empty():
		UiKit.label(I18n.t("No drops left here"), UiKit.HINT, 13, _pending)
		return
	var title := I18n.t("Make space") if _left_behind else I18n.t("On the ground")
	UiKit.label(title, UiKit.BAD if _left_behind else WardrobeTrim.LIGHT, 14, _pending)
	for i in mini(8, drops.size()):
		var icon := TextureRect.new()
		icon.texture = drops[i].picture()
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_pending.add_child(icon)
	if drops.size() > 8:
		UiKit.label("+%d" % (drops.size() - 8), UiKit.HINT, 13, _pending)

func _sync_route() -> void:
	if _route == null or game == null:
		return
	_route.visible = game.guide != null
	if _route.visible:
		_route.text = I18n.t(game.guide.quest.display_name) + "    ·    " + game.guide.link()

func _open_route() -> void:
	if game.guide != null:
		game.open_quest_map(game.guide.quest.id)

## 等级那一行: 升级了写"从几级 -> 几级", 没升只写现在的等级
func _level_text() -> String:
	var now: int = game.player.level
	if now == _run.level_from:
		return "Lv.%d" % now
	return "Lv.%d  ->  Lv.%d" % [_run.level_from, now]

## 战利品的几行: 按第一次捡到的先后; 一个都没捡到时写一句
func _rebuild_loot() -> void:
	for child in _loot_box.get_children():
		_loot_box.remove_child(child)
		child.queue_free()
	var ids: Array = _run.loot_ids()
	if ids.is_empty():
		UiKit.label(I18n.t("Nothing picked up" if _pending == null else "No loot collected yet"), UiKit.HINT, 13, _loot_box)
		return
	for id: String in ids:
		var def := ItemDB.item(id)
		if def == null:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.custom_minimum_size.y = LOOT_ROW - 2.0
		row.set_meta("id", id)
		_loot_box.add_child(row)
		var icon := TextureRect.new()
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.texture = UiKit.icon(def.icon) if Game.dev_mode else RealmArt.item_icon(def)
		icon.custom_minimum_size = Vector2(20.0, 20.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
		UiKit.label(I18n.t(def.display_name), ItemDB.rarity_color(def.rarity), 13, row)
		if _run.loot_count(id) > 1:
			var spring := Control.new()
			spring.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(spring)
			UiKit.label("x%d" % _run.loot_count(id), UiKit.HINT, 12, row)

## 听着 / 不听正显示的那一份记录的改动
func _listen(on: bool) -> void:
	if _run == null:
		return
	var connected := _run.changed.is_connected(_refresh)
	if on and not connected:
		_run.changed.connect(_refresh)
	elif not on and connected:
		_run.changed.disconnect(_refresh)

# ---------------------------------------------------------------- 按钮
## 再打一次: 新的布局, 同一个难度(R)
func _on_retry() -> void:
	if game != null:
		game.retry_dungeon()

## 选择地下城: 在地牢里打开大地图(通关之后才开得了, 由 Game 说了算)。结算画面留在下面, 大地图关掉还在
func _on_choose() -> void:
	if game != null:
		game.open_world_map()

## 回城(B)
func _on_town() -> void:
	if game != null:
		game.enter_town()

func _retry_text() -> String:
	return I18n.f("%s  play again", [SkillDB.action_key("reset")])

func _town_text() -> String:
	return I18n.f("%s  back to town", [SkillDB.action_key("back_to_town")])

func _hint_text() -> String:
	return I18n.f("%s  close      %s  world map", [SkillDB.action_key("ui_cancel"), SkillDB.action_key("toggle_world_map")])

## 换了语言(I18n 换了语言之后会在场景树里找有这个方法的节点): 重写标题、行名、按钮和提示, 开着的话里面的内容再写一遍。
## 地牢的名字 / 难度 / 物品的名字是显示时才翻译的, 跟着 _refresh 换
func retranslate() -> void:
	if _title == null:
		return
	_title.text = I18n.t("DUNGEON CLEAR")
	for key: String in ROW_KEYS:
		_captions[key].text = I18n.t(key)
	_retry.text = _retry_text()
	_choose.text = I18n.t("Choose dungeon")
	_loot_heading.text = I18n.t("Loot")
	_town.text = _town_text()
	_hint.text = _hint_text()
	_refresh()
