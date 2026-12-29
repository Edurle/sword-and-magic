extends CanvasLayer
## HUD: 开发模式在左上角显示当前地点的说明。
## 说明面板的正下方是任务追踪栏(追踪着的任务和它们的进度, 没有追踪的时不显示);
## 右上角在地牢里是实时状态(分格 / 命中统计 / 命中规则, 小地图),
## 在城镇里是城镇小地图(TownMap: 街区的方块 / 连线 / 门和商店的记号, 面板下面写焦点街区的名字和里面有什么), 两块面板互斥;
## 游玩时悬停地城图可放大查看，两种小地图挡住角色时都会淡出。
## 状态面板玩家可以关掉(设置里的 status_panel, 默认开着: 地牢里按 toggle_status_panel 翻它, 选项窗口的 Game 页也有一个开关), 关着的时候整块不画、连击数挪到右上角; 城镇小地图不归它管;
## 那块面板的正下方贴着右边缘是连击数(ComboReadout, 和 DNF 右上角的 hit 计数一样: 人物这一边打中了几下, 数在 BattleSpace.combo; 没有连击时不显示;
## 数字和单位 hit / 击 是数字字库的图, 每多打中一下弹一下);
## 游玩时左上角是头像、生命、法力与职业资源，追踪栏在下方。技能居中，药品与经验靠两侧。开发模式保留底部三栏。
## 地牢里精英 / Boss 的大血条(BigBar)在上方居中，开发时仍放在三栏上面。 房间里有活着的 Boss 就一直显示 Boss, 没有就显示最近打中的一只精英;
## 进了有 Boss / 精英的房间在屏幕中央报一下它们的名字(出场提示);
## 屏幕上方是施法条(CastBar, 任务 70, 和 DNF 顶上的"某某 正在施放 某技能"一样): 人物在读条、或者这个房间里有精英 / Boss 的怪在读条时挂着——
## 首领读条后的回响与反击窗口沿用同一条提示。一般读条为名字 + is casting + 技能名, 下面是读条的进度; 读条被打断的报一声(见 _update_cast_bar);
## 地点名称 / 街区名称 / 房间清空 / 通关时屏幕中央的横幅。
## 切换地点时的黑屏过渡在 Game 里; 在城镇里换街区不黑屏, 由 PlaceMap 的 place_changed 通知这里。
## 开着的窗口压到面板里的哪一行, 那一行先收起来(让位, 见 _yield_to_windows); 窗口的位置在 UiWindow。
## 连击数也一样: 面板整个收起来的时候跟着收, 开着的窗口压到它也收, 位置每帧跟着显示着的那块面板的底边(见 _place_combo)。
## 文字都过 I18n.t / I18n.f(见 i18n.gd): 写死的文字记着是哪几个 Label, 换语言的时候 retranslate() 重写一遍;
## 每帧重写的那几行(_process)每次都翻译, 自己跟着换; 状态条和大血条里的字是画出来的, 画的时候翻译(I18n 换了语言会让它重画)。
## 人物失明的时候(任务 83)整个游戏画面上盖一层遮罩(Blindfold): 垫在所有面板的底下、圈跟着人物走(见 _process), 每帧 follow

const HINT := UiKit.HINT
const KEY := UiKit.KEY
const TEXT := UiKit.TEXT

## 屏幕中央的横幅(地点 / 街区名称、房间清空、出场提示、通关)的顶边离屏幕顶多远 / 多高: 夹在左上角的说明面板(地牢里 9 行, 到 305)和结算画面(顶在 368)之间——
## 以前顶在 296, 字坐在说明面板的底边上; 顶在 340 的话通关时又被结算画面切掉下半截。右上角的状态面板在小地图高的布局里底边到 332,
## 和横幅的上面二十来像素叠着(那一块是面板底上的留白, 横幅画在它上面)。横幅自己占一个图层(BANNER_LAYER): 开着窗口的时候(物品栏窗口就在屏幕中央的
## 右半边)进房间 / 清房, 报的还是要看得见——和 DNF 一样横幅在所有窗口的上面
const BANNER_TOP := 308.0
const BANNER_HEIGHT := 56.0
## 横幅的图层: 提到最前的窗口(UiWindow.TOP_LAYER)的上面, 提示框(10 / 11)的下面
const BANNER_LAYER := UiWindow.TOP_LAYER + 1

## 战斗空间: 打中了一只精英 / Boss 时大血条换成跟着它(hit_landed); 读条被打断的时候施法条报一声(cast_broken)
var battle: BattleSpace = null:
	set(value):
		if battle != null and is_instance_valid(battle) and battle.hit_landed.is_connected(_on_hit_landed):
			battle.hit_landed.disconnect(_on_hit_landed)
		if battle != null and is_instance_valid(battle) and battle.cast_broken.is_connected(_on_cast_broken):
			battle.cast_broken.disconnect(_on_cast_broken)
		battle = value
		if battle != null:
			battle.hit_landed.connect(_on_hit_landed)
			battle.cast_broken.connect(_on_cast_broken)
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
var _guard_cue := DefenseCue.new()
var _surge_cue := SurgeCue.new()
var _threat_cue := ThreatCue.new()
## 得分小徽章跟着连击框让位，收起面板或战斗结束时隐藏。
var _rating := RatingPlaque.new()
var _goal := RecordTracker.new()
## 失明的遮罩(任务 83): _root 里最底下的一层, 人物失明才显示
var _blindfold: Blindfold
## 左上角的一列: 说明面板, 和它下面的任务追踪栏(两块面板上下挨着, 中间隔 TRACK_GAP)
var _left: VBoxContainer
var _labels: Dictionary = {}
## 头像和资源面板，游玩在左上、开发在正下: 生命值 / 法力值 / 特殊能力(没有特殊能力的角色没有最后这一条)
var _medallion: BattleTrim.Medallion
var _gauge_class := ""
var _vitals: PanelContainer
var _hp_bar: VitalsBar
var _mp_bar: VitalsBar
var _special_bar: VitalsBar
## 那个面板里三条状态条的妈妈(第三条换职业的时候要重做)
var _vitals_box: VBoxContainer
## 右上角那块面板: 地牢里的状态(分格 / 命中统计 / 命中规则 / 小地图), 城镇里藏着
var _status: PanelContainer
## 两块面板按地点该不该显示(没被窗口压掉的话): 实际显不显示 = 这个 and 还有没被压掉的行, 见 _yield_to_windows。
## 状态面板还多一条: 设置里的 status_panel 开着(玩家可以用热键 / 选项窗口里的开关把它收起来, 默认开着)
var _status_wanted := false
var _town_wanted := false
## 上面这几块面板和连击数整个收起来(截图用: 缩小镜头拍整个房间的时候不让面板盖着)。见 set_panels_hidden
var panels_hidden := false
## 任务追踪栏(说明面板的下面): 追踪着的任务(QuestLog.tracked)一个一段——名字 + 每个目标一行进度。没有追踪的任务时整块不显示
var _track: PanelContainer
var _track_rows: VBoxContainer
var _minimap: Minimap
## 右上角那块面板在城镇里的样子: 标题(城镇的名字)/ 城镇小地图 / 焦点街区的名字和里面有什么。地牢里藏着
var _town_panel: PanelContainer
var _town_title: Label
var _town_map: TownMap
## 小地图下面写"街区里有什么"的那几行
var _town_info: VBoxContainer
## 上一次写那几行的时候焦点街区里 NPC 的任务记号(见 _sync_town_info): 变了就重写
var _town_marks := ""
## 右上角的连击数(挂在状态面板 / 城镇小地图面板的底下, 见 ComboReadout)
var _combo: ComboReadout
## 精英 / Boss 的大血条, 和它现在跟着的: 房间里活着的 Boss(_focus), 或者最近打中的一只精英(_elite)
var _chapter: ChapterPlaque
var _chapter_slot: Control
var _big_bar: BigBar
var _focus: Monster = null
var _elite: Monster = null
## 大血条是跟着哪个房间的怪(换房间就重新挑)
var _focus_room: Room = null
## 施法条(任务 70)和"被打断的那一条"的报信: 谁的读条被打断了、还留多久(秒)、它的名字和颜色
var _cast_bar: CastBar
var _broken: Entity = null
var _broken_left := 0.0
var _broken_name := ""
var _broken_color := Color.WHITE
var _seen_collapses: Dictionary = {}   ## 每种可破坏场景只在首次遇见时提示
var _banner: Label
var _banner_tween: Tween
var _banner_layer: CanvasLayer
var _help: VBoxContainer
var _stats: VBoxContainer
var _dungeon_column: VBoxContainer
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
	if not Game.dev_mode:
		_root.add_child(ExitSigns.new(self))
	_blindfold = Blindfold.new()   # 遮住路标，保留其他面板
	_root.add_child(_blindfold)
	_root.add_child(_threat_cue)
	_root.add_child(_guard_cue)
	_root.add_child(_surge_cue)
	_left = VBoxContainer.new()
	_left.add_theme_constant_override("separation", TRACK_GAP)
	_left.position = Vector2(16.0, 16.0 if Game.dev_mode else 115.0)
	_root.add_child(_left)
	_build_help()
	_build_status()
	_build_town_panel()
	_build_tracker()
	_build_vitals()
	_build_big_bar()
	_build_cast_bar()
	_build_banner()
	_build_combo()
	if not Game.dev_mode:
		_chapter_slot = Control.new()
		_chapter_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_chapter_slot.position = Vector2((1280 - ChapterPlaque.WIDTH) * 0.5, 14)
		_root.add_child(_chapter_slot)
		_chapter = ChapterPlaque.new()
		_chapter_slot.add_child(_chapter)

func _process(delta: float) -> void:
	_yield_to_windows()
	_sync_town_info()
	if battle == null or player == null or not is_instance_valid(player):
		return
	if not Game.dev_mode:
		var panel := _status if dungeon != null else _town_panel
		if panel.visible and (game == null or not game.camera.sliding):
			var body := player.get_canvas_transform() * player.cover_body()
			var opacity := map_opacity(panel.get_global_rect(), body, panel.get_global_mouse_position())
			panel.modulate.a = move_toward(panel.modulate.a, opacity, delta * 9.0)
	_threat_cue.sync(player, battle)
	_guard_cue.sync(player)
	_surge_cue.sync(player,panels_hidden or game == null or game.menu_open or game.world_map_open)
	_blindfold.follow(player)   # 失明的遮罩(任务 83): 没失明就藏着
	# set_base_class 不是转职，不发 class_changed。换基础职业也要同步头像和资源。
	if player.class_id != _gauge_class:
		_sync_special_bar()
	_hp_bar.set_stats(maxi(player.hp, 0), player.max_hp)
	_mp_bar.set_stats(floori(player.mp), player.max_mp)
	if _special_bar != null:
		_special_bar.set_stats(floori(player.special), int(player.max_special))
		_special_bar.overheat_left = player.overheat_left()
		_special_bar.thirst_left = player.bloodthirst_left()
		_special_bar.weak_left = player.weakened_left()
		_special_bar.weak_total = player.weakened_total()
	if _medallion != null:
		_medallion.level = player.level
	_update_big_bar()
	_update_cast_bar(delta)
	# 分格 / 命中的信息只有在地城里才有意义
	if dungeon == null or player.arena == null:
		return
	var arena := player.arena
	_set_label("lane", I18n.f("Lane   Y%d / %d", [arena.lane_of(player.global_position.y), arena.get_lane_count()]))
	_set_label("lanes", arena.describe_lanes())
	_set_label("height", I18n.f("Height above ground   %d px %s", [roundi(player.height), _stance()]))
	_set_label("hits", I18n.f("Hits dealt  %d      taken  %d", [battle.hits_dealt, battle.hits_taken]))
	_set_label("dodge", I18n.f("Missed  %d      dodged  %d", [battle.misses_dealt, battle.misses_dodged]))
	_set_label("miss", I18n.f("Attacks out of depth range  %d", [battle.depth_miss_count]))
	_set_label("toggles", I18n.f("Debug draw %s", [I18n.t("ON") if battle.debug_draw else I18n.t("OFF")]))
	if dungeon.layout != null and dungeon.room != null:
		_set_label("room", I18n.f("Room  (%d, %d)      seed  %d", [dungeon.cell.x, dungeon.cell.y, dungeon.layout.rng_seed]))
		var plan := dungeon.room.plan
		_set_label("kind", I18n.f("%d x %d      %s", [plan.size.x, plan.size.y, plan.kind_name()]) if plan != null else "")
		_set_label("explored", I18n.f("Explored  %d / %d", [dungeon.visited.size(), dungeon.layout.room_count()]))
		_set_label("monsters", I18n.f("Monsters  %d      doors  %s", [dungeon.room.live_monster_count(), I18n.t("OPEN") if not dungeon.room.arena.doors_locked else I18n.t("LOCKED")]))
		# 怪物值: 刷这个房间用了多少 / 这个房间有多少(调数值的时候看; 精英和 Boss 的怪物值算在用了的里面, 所以精英房会比房间的还多)
		_set_label("points", I18n.f("Points  %d / %d", [dungeon.room.points_used, dungeon.room.points_budget()]))

## 状态面板里人物现在是什么姿势(已翻译): 倒地 / 起身(无敌) / 中了睡眠 / 石化 / 眩晕 / 冰冻 / 束缚 / 混乱 / 冲刺中的时候写出来, 不然按在不在空中写
func _stance() -> String:
	match player.state:
		Entity.State.DOWN:
			return I18n.t("(downed)")
		Entity.State.GET_UP:
			return I18n.t("(getting up · invincible)")
		_:
			if player.is_stunned():
				if player.is_asleep():
					return I18n.t("(asleep)")
				if player.is_petrified():
					return I18n.t("(petrified)")
				return I18n.t("(frozen)") if player.is_frozen() else I18n.t("(stunned)")
			if player.is_rooted():
				return I18n.t("(rooted)")
			if player.is_confused():
				return I18n.t("(confused)")
			if player.is_overheated():
				return I18n.t("(overheated)")
			if player.is_bloodthirsty():
				return I18n.t("(bloodthirsty)")
			if player.is_weakened():
				return I18n.t("(weakened)")
			if player.is_casting():
				return I18n.t("(casting)")
			if player.is_airborne():
				return I18n.t("(airborne)")
			return I18n.t("(dashing)") if player.is_dashing() else I18n.t("(grounded)")

func _set_label(key: String, text: String) -> void:
	if _labels.has(key):
		_labels[key].text = text

## 常驻图保留连击区，移入地图再向左下展开。窗口打开时不扩张，避开面板显隐循环。
func _map_size(covers: Array[Rect2]) -> void:
	var inspect := covers.is_empty() and _status.visible and _minimap.is_visible_in_tree() and _minimap.get_global_rect().has_point(_minimap.get_global_mouse_position())
	var extent := MAP_INSPECT if inspect else MAP_REST
	if inspect and _big_bar.visible:
		var available := _root.size.x - _big_bar.get_global_rect().end.x - 24.0
		extent.x = clampf(available - (_status.size.x - _minimap.size.x), MAP_REST.x, MAP_INSPECT.x)
	if _minimap.custom_minimum_size != extent:
		_minimap.custom_minimum_size = extent
		_fit_map.call_deferred()

func _fit_map() -> void:
	_status.reset_size()
	_status.position.x = _root.size.x - _status.size.x - 16.0

## 镜头靠边时给人物让出视线。鼠标移到地图上仍能完整查看，保持右上角锚点。
static func map_opacity(panel: Rect2, body: Rect2, mouse: Vector2) -> float:
	if panel.has_point(mouse):
		return 1.0
	var gap := (panel.position - body.end).max(body.position - panel.end)
	# 横向只看头肩。披风飘进面板下方时，正常跑动仍然看得清路线。
	gap.x += maxf(0, body.size.x * 0.5 - body.size.y * 0.10)
	return lerpf(0.16, 1.0, maxf(smoothstep(-12, 22, gap.x), smoothstep(0, 62, gap.y)))

## 地牢里右上角的状态面板这一帧该不该显示: 在地牢里、设置里没把它关掉(status_panel)、没被截图脚本整个收起来。开着窗口压到哪一行另算(_yield_to_windows)。测试用
func status_panel_wanted() -> bool:
	return _status_wanted and Settings.option("status_panel") and not panels_hidden

## 让位: 开着的窗口压到了面板里的哪一行, 那一行就先收起来; 窗口关掉 / 挪开, 再出来。
## 四块面板(左上角的说明、它下面的任务追踪栏、地牢里右上角的状态、城镇里右上角的小地图)里的每一行都算, 嵌着的一列(状态面板左列里的那几行统计)也一行一行看;
## 面板自己跟着变矮, 不会出现半行字被窗口压着; 一行都不剩的时候整块面板(连底板)收起来。人物属性窗口(480 高, 摆在窗口带的哪儿都压进说明面板)、
## 地牢里的物品栏窗口压着状态面板的底下三行、玩家把窗口拖到面板上, 都靠它。开着的窗口的矩形问 UiWindow。每帧都算一遍。
## 状态面板在设置里关掉了(status_panel)也是整块收起来, 连击数跟着挪到角上(见 _place_combo)
func _yield_to_windows() -> void:
	var practicing := game != null and game.place is TrainingGround
	var covers := UiWindow.open_rects()
	var help: Control = _help.get_parent()
	help.visible = not practicing and Game.dev_mode and not panels_hidden and _hide_covered(_help, covers)   # 说明面板只在开发时有(Game.dev_mode)
	UiKit.help_rect = help.get_global_rect() if help.visible else Rect2()   # 世界里的门牌躲开它(Portal.sign_rect)
	# 对话和柜台在左侧会只露出追踪栏的标题，临时收起整栏，结束时继续追踪。
	var talking := game != null and (game.dialog_npc != null or game.shop != null)
	# 铁匠铺的提取确认和成就横幅会重叠。交易期间暂停横幅，关店后从原进度读完。
	var in_shop := game != null and game.shop != null
	if _banner.visible == in_shop:
		_banner.visible = not in_shop
		if _banner_tween != null and _banner_tween.is_valid():
			if in_shop:
				_banner_tween.pause()
			else:
				_banner_tween.play()
	_track.visible = not practicing and not panels_hidden and (Game.dev_mode or not talking) and _hide_covered(_track_rows, covers)
	_status.visible = status_panel_wanted() and _hide_covered(_status.get_child(0), covers)
	_town_panel.visible = not panels_hidden and _town_wanted and _hide_covered(_town_panel.get_child(0), covers)
	if not Game.dev_mode:
		_map_size(covers)
	if _chapter != null:
		var spot := Vector2((_root.size.x - ChapterPlaque.WIDTH) * 0.5, 14)
		if _chapter.compact:
			spot = Vector2(16, _track.get_global_rect().end.y + 8 if _track.visible else 115.0)
		elif _chapter.visible and game != null and game.place is PlaceMap:
			var current := (game.place as PlaceMap).current
			if current != null:
				for portal in current.portals:
					var sign := portal.get_global_transform_with_canvas() * portal.sign_rect()
					if sign.intersects(Rect2(spot, _chapter.size)):
						spot.y = sign.end.y + 6
		_chapter_slot.position = spot
		# 结算窗口上沿向上长，避免把新成就显示在战利品上。
		var y := 147.0 if dungeon != null and dungeon.is_cleared() else BANNER_TOP
		_banner.offset_top = y
		_banner.offset_bottom = y + BANNER_HEIGHT
		_chapter_slot.visible = not practicing and not panels_hidden and not talking and game != null and not game.world_map_open and not game.menu_open
		for cover in covers:
			if _chapter.get_global_rect().intersects(cover):
				_chapter_slot.hide()
				break
	_place_combo(covers)

## 把上面这几块面板和连击数整个收起来(on = true) / 放回来: 截图脚本缩小镜头拍整个房间的时候用。显不显示每帧都在 _yield_to_windows 里定,
## 所以不能从外面直接改它们的 visible。和设置里的 status_panel 各管各的: 这里是拍某一张的临时收起, 那一个是玩家关掉了调试面板
func set_panels_hidden(on: bool) -> void:
	panels_hidden = on
	_yield_to_windows()

## box 里的每一行: 被任何一个矩形压到就藏起来, 没被压到的显示。嵌着的一列(BoxContainer)进去一行一行看。返回还有没有留着的行
func _hide_covered(box: Node, covers: Array[Rect2]) -> bool:
	var any := false
	for child in box.get_children():
		if not Game.dev_mode and child in [_labels.get("room"), _labels.get("points"), _labels.get("kind")]:
			child.hide()
			continue
		if child is BoxContainer:
			if not child.visible:
				continue
			any = _hide_covered(child, covers) or any
			continue
		var c := child as Control
		if c == null:
			continue
		var covered := false
		for r in covers:
			if c.get_global_rect().intersects(r):
				covered = true
				break
		c.visible = not covered
		any = any or not covered
	return any

## 接上游戏流程: 之后 HUD 跟着 Game 切换地点(城镇 / 地牢)换内容
func bind_game(p_game: Game) -> void:
	game = p_game
	player = game.player
	# 左上角那块面板的标题是人物的名字(名字不过翻译: 玩家起的名字原样显示)
	_player_title.text = player_name()
	game.place_changed.connect(_on_place_changed)
	# 第三条状态条按职业来: 转职 / 觉醒了换一条
	game.player.class_changed.connect(func(_id: String, _awakened: bool) -> void: _sync_special_bar())
	_sync_special_bar()
	# 开始切换地点时收掉横幅, 免得和黑屏上的地名叠在一起
	game.transition_started.connect(hide_banner)
	# 追踪栏: 任务日志里有改动(接了 / 交了 / 放弃了 / 进度涨了 / 换了追踪的)就重写一遍
	if Game.dev_mode:
		game.player.quests.changed.connect(_rebuild_tracker)
	else:
		game.guide_changed.connect(_rebuild_tracker)
		game.dungeon_results.connect(func(_run: RunLog) -> void: _rebuild_tracker())
	_on_place_changed(game.place)
	_rebuild_tracker()

## 人物的名字(还没接上人物的时候是职业表里的默认名)
func player_name() -> String:
	return player.player_name if player != null and is_instance_valid(player) else JobDB.default_name()

## 换了地点: 左上角的说明重写; 右上角在地牢里是状态面板(分格 / 命中统计 / 命中规则 / 小地图), 在城镇里是城镇小地图, 两块互斥。
## 进城时屏幕中央报一下地名; 之后在城镇里换街区由 _on_district_changed 跟着改。
func _on_place_changed(place: Node) -> void:
	dungeon = place as Dungeon
	_status_wanted = dungeon != null
	_town_wanted = dungeon == null and place is PlaceMap   # 显不显示由 _yield_to_windows 每帧套上去
	if dungeon != null or place is TrainingGround:
		_town_map.steps.clear()
		_town_map.map = null   # 刚才那个城镇已经跟着旧地点没了
		if dungeon != null:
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
	_town_map.map = m
	_town_title.text = I18n.t(m.def.display_name).to_upper()
	_set_town_help(m.current)
	_sync_road()
	show_banner(I18n.t(m.def.display_name).to_upper(), Color("ffd96a"), 2.2)

## 说明面板里的键帽都从输入映射里读(SkillDB.action_key): 玩家改了按键、换了语言, 这几行跟着重写(retranslate / I18n.refresh_texts)。
## 最长的一行不能比 R / B / F1 / F2 那一行更长(英文 14 号字 544 px): 面板的宽度就是被最长的一行撑出来的, 再长就压到场地上了
const DIR_ORDER := ["move_up", "move_left", "move_down", "move_right"]

## 地牢里的说明面板: 标题是地牢的名字(没有定义时是 DUNGEON), 名字下面的一行带着这一趟的难度
func _set_dungeon_help() -> void:
	var title := I18n.t("DUNGEON") if dungeon.def == null else I18n.t(dungeon.def.display_name).to_upper()
	var sub := "" if dungeon.def == null else dungeon.def.describe(dungeon.difficulty)
	var defensive := is_instance_valid(player) and player.reversal.enabled(player)
	_set_room_title(dungeon.room)
	_set_help(title, sub, [
		[I18n.f("Move        %s        left / right,  and depth (up / down)", [_dir_keys()]), TEXT],
		[I18n.f("Jump         %s        Attack     %s        (air attack: %s while jumping)", [SkillDB.action_key("jump"), SkillDB.action_key("attack"), SkillDB.action_key("attack")]), TEXT],
		[I18n.t("Clear the room to unlock doors") if defensive else I18n.t("Doors       walk into an open door to change room"), HINT],
		[ActiveDefense.help() if defensive else I18n.t("                 locked until the room is cleared"), KEY if defensive else HINT],
		[_combo_line(), TEXT],
		[_command_line(), TEXT],
		[_windows_line(false), KEY],
		[_bars_line(false), KEY],
		[I18n.f("%s  play again (new layout)        %s  back to town        %s  debug draw      %s  language",
			[SkillDB.action_key("reset"), SkillDB.action_key("back_to_town"), SkillDB.action_key("toggle_debug"), SkillDB.action_key("switch_language")]), KEY],
	])

## 城镇里的说明面板: 标题是城镇的名字, 名字下面一行写当前街区。
## 说明要短(最多 6 行, 连击 / 冲刺并在第一行里、换街区的两句并成一行)。人物 288 高之后门牌最高到 y = 30, 探得到这块面板:
## 门牌压到了自己往右挪到面板外面(Portal.sign_rect), 面板本身不用躲
func _set_town_help(place: Place) -> void:
	_set_help(I18n.t(_map.def.display_name).to_upper(), _district_text(place), [
		[_move_line(), TEXT],
		[_command_line(), TEXT],
		[I18n.f("World map     %s  ->  pick a continent, a dungeon and a difficulty", [SkillDB.action_key("toggle_world_map")]), KEY],
		[I18n.t("Travel     street's edge  ->  next district        back-wall gates  ->  that region's map"), HINT],
		[_windows_line(true), KEY],
		[_bars_line(true), KEY],
	])

## 说明面板里移动的那几个键(已翻译): 上下左右各取第 n 格的键算一套, 套与套之间用 / 隔开——默认是 "WASD / ↑←↓→"。
## 一套里的键挨着写(单字符的键名之间不留空格, 像 WASD; 键名不止一个字符的(Page Up)前后空一格), 面板宽不了
func _dir_keys() -> String:
	var sets: PackedStringArray = []
	for slot in Settings.SLOTS:
		var keys: PackedStringArray = []
		for action: String in DIR_ORDER:
			var codes := Settings.keys_of(action)
			if slot < codes.size():
				keys.append(Settings.key_text(codes[slot]))   # 空格位是 "", 不占地方
		var text := ""
		var wide := false   # 前一个键的名字不止一个字符: 这个键前面空一格
		for key: String in keys:
			text += (" " if wide or key.length() > 1 else "") + key
			wide = key.length() > 1
		if text != "":
			sets.append(text)
	return " / ".join(sets)

## 说明面板里讲移动 / 跳跃 / 攻击的那一行(城镇, 已翻译): 人物会冲刺(skills.json 的 basic.dash)的时候在方向键后面写上连按两下 = 冲刺
func _move_line() -> String:
	var steps := SkillDB.basic_steps().size()
	if SkillDB.has_dash():
		return I18n.f("Move      %s (x2 = dash)        Jump  %s        Attack  %s  (x%d = combo)",
			[_dir_keys(), SkillDB.action_key("jump"), SkillDB.action_key("attack"), steps])
	return I18n.f("Move      %s        Jump  %s        Attack  %s  (x%d = combo)", [_dir_keys(), SkillDB.action_key("jump"), SkillDB.action_key("attack"), steps])

## 说明面板里讲普通攻击连击的那一行(已翻译): 连按几下、最后一下击倒。段数跟着配置走;
## 人物会冲刺的时候后面再带上跑攻(城镇里没有这一行: 那里只有 6 行的位置, 冲刺并在第一行里)
func _combo_line() -> String:
	var steps := SkillDB.basic_steps().size()
	if SkillDB.has_dash():
		return I18n.f("Combo      %s x%d: the last hit knocks down          Dash attack      %s while dashing",
			[SkillDB.action_key("attack"), steps, SkillDB.action_key("attack")])
	return I18n.f("Combo      %s x%d: the last hit knocks down", [SkillDB.action_key("attack"), steps])

## 说明面板里讲指令的那一行(已翻译): 攻击 / 跳跃 / 技能栏前两格的键帽从输入映射里读。用指令放技能回 MP 的话写上回百分之几(skills.json 的 commands.refund);
## 设置里关了指令输入的时候写"关着"和去哪儿打开(Settings 的 commands)。
## 重击键(heavy_attack, 任务 66)只有这个人物学了的技能里有用到它的指令才写上(别的职业按它什么都不发生, 写上去反而费解); 面板的宽度别因此变——这一行比最宽的那一行短
func _command_line() -> String:
	if not Settings.option("commands"):
		return I18n.f("Command    commands are off  ·  %s > Options turns them on", [SkillDB.action_key("ui_cancel")])
	var keys := "%s / %s / %s / %s" % [SkillDB.action_key("attack"), SkillDB.action_key("jump"), SkillDB.slot_key(0), SkillDB.slot_key(1)]
	if is_instance_valid(player) and SkillDB.command_uses(player.skills, "heavy_attack"):
		keys += " / %s" % SkillDB.action_key("heavy_attack")
	if SkillDB.command_refund() > 0.0:
		return I18n.f("Command    tap a direction, then %s: casts the skill, %s%% MP back", [keys, SkillDB.command_refund_text()])
	return I18n.f("Command    tap a direction, then %s: casts the skill with that command", [keys])

## 说明面板里讲开窗口的那一行(已翻译): 物品栏 / 技能 / 人物 / 任务的键, 城镇里是和 NPC 说话的键(X)、地牢里是拾取的键, 最后是系统菜单(Esc)。
## 两行都不比最宽的那一行(快捷栏 / 技能栏那一行)长, 面板不会比原来宽(城镇里的说明面板不能压到门牌, 见 _set_town_help)
func _windows_line(in_town: bool) -> String:
	var keys := [SkillDB.action_key("toggle_inventory"), SkillDB.action_key("toggle_skills"), SkillDB.action_key("toggle_character"),
		SkillDB.action_key("toggle_quests"), SkillDB.action_key("ui_cancel")]
	if in_town:
		return I18n.f("%s  inventory      %s  skills      %s  character      %s  quests      %s  talk      %s  menu",
			[keys[0], keys[1], keys[2], keys[3], SkillDB.action_key("pick_up"), keys[4]])
	return I18n.f("%s  inventory      %s  skills      %s  character      %s  quests      %s  pick up      %s  menu",
		[keys[0], keys[1], keys[2], keys[3], SkillDB.action_key("pick_up"), keys[4]])

## 说明面板里讲快捷栏 / 技能栏的那一行(已翻译): 快捷栏和技能栏各列出每一格的键, 键与键之间空一格。with_system = 再带上调试绘制和语言(城镇里这两样在这一行);
## 不带 = 地牢里(调试绘制和语言在最后一行): 后面接右上角状态面板的热键——接在 R / B / F1 / F2 那一行后面会把面板撑宽 100 px(探针量过: 671 对 544), 这一行接了才 447
func _bars_line(with_system: bool) -> String:
	var items: PackedStringArray = []
	for i in Inventory.QUICK_SIZE:
		items.append(SkillDB.action_key("quick_%d" % (i + 1)))
	var casts: PackedStringArray = []
	for i in SkillBook.SLOT_COUNT:
		casts.append(SkillDB.slot_key(i))
	if with_system:
		return I18n.f("%s  quick items      %s  cast skills      %s  debug draw      %s  language",
			[" ".join(items), " ".join(casts), SkillDB.action_key("toggle_debug"), SkillDB.action_key("switch_language")])
	return I18n.f("%s  quick items      %s  cast skills      %s  status panel", [" ".join(items), " ".join(casts), SkillDB.action_key("toggle_status_panel")])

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
	# 小地图的焦点它自己每帧看着(人物在哪个街区), 这里不用管; 要管的是城镇被整个重新生成过的情况(PlaceMap.build):
	# 那时它最后也发这个信号, 面板的标题跟着换成新城镇的名字
	if _map.def != null:
		_town_title.text = I18n.t(_map.def.display_name).to_upper()
	if place != null and place.def != null:
		_sync_road()
		_sync_chapter()
		show_banner(I18n.t(place.def.display_name).to_upper(), Color("c8d0e0"), 1.6)

## 排在后面报的横幅(见 queue_banner): [字, 颜色, 显示多久]
var _banner_queue: Array = []

## 房间清空 / 通关 / 地点名称的横幅。duration > 0 时显示这么久后淡出, 否则一直显示到下一次调用。
## 正显示着的横幅被它顶掉(新的一句最要紧); 淡完之后排在后面的(见 queue_banner)接着报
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
		_banner_tween.tween_callback(_next_banner)
		if not _banner.visible:
			_banner_tween.pause()

## 和 show_banner 一样, 但现在正有一条横幅显示着(还没淡完)的时候不顶掉它, 排在它后面。
## 给不是这一刻最要紧的事用: 成就的称号换了档——达成一个成就常常和通关 / 清空房间是同一刻, "DUNGEON CLEAR" 不能被它顶掉
func queue_banner(text: String, color := Color("ffd96a"), duration := 0.0) -> void:
	if _banner.modulate.a > 0.0:
		_banner_queue.append([text, color, duration])
		return
	show_banner(text, color, duration)

func _next_banner() -> void:
	if not _banner_queue.is_empty():
		var next: Array = _banner_queue.pop_front()
		show_banner(next[0], next[1], next[2])

## 收掉横幅, 排在后面的也不要了(换地点的时候)
func hide_banner() -> void:
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner.modulate.a = 0.0
	_banner_queue.clear()

## 换了语言(I18n 换了语言之后会在场景树里找有这个方法的节点): 把写死的文字重写一遍, 说明面板按现在所在的地方重建。
## 每帧重写的那几行(_process)、状态条(自己画)和横幅 / 飘字不用管: 下一次写 / 画的时候就是新语言了
func retranslate() -> void:
	if _player_title == null:
		return
	_player_title.text = player_name()
	_dungeon_title.text = I18n.t("DUNGEON")
	_rule_label.text = _rule_text()
	if dungeon != null:
		_set_dungeon_help()
	elif _map != null and is_instance_valid(_map) and _map.def != null and _map.current != null:
		_set_town_help(_map.current)
		_town_title.text = I18n.t(_map.def.display_name).to_upper()
		_set_town_info(_town_map.focus())
	_rebuild_tracker()

func _on_room_cleared(_cell: Vector2i, r: Room) -> void:
	_sync_chapter()
	if r.had_monsters:
		var message := I18n.t("ROOM CLEARED   ·   doors open")
		if r.earned_exp > 0:
			message += "    " + I18n.f("+%s EXP", [I18n.num(r.earned_exp)])
		show_banner(message, Color("9fe36a"), 1.8)

## 通关: 横幅报 2.2 秒(和 Boss 出场提示一样长)。去哪儿(再打一次 / 选择地下城 / 回城)写在通关结算画面(ClearUI)的按钮上;
## Boss 房里没刷过怪的地牢没有结算画面, 横幅照旧
func _on_dungeon_cleared() -> void:
	show_banner(I18n.t("DUNGEON CLEAR"), Color("ffd96a"), 2.2)

# ---------------------------------------------------------------- 构建
func _build_help() -> void:
	_help = _panel(false, 480, _left)
	# 它的底板是半透明的: 人物占画面高度的 40% 之后, 站在左上角这一块后面的的人和怪的头(都在 y 300 以上)整个在它后面,
	# 不透一点就看不见。文字照旧(这块面板只在开发时有, 真正玩的时候没有)
	(_help.get_parent() as PanelContainer).add_theme_stylebox_override("panel", UiKit.panel_style(Color.TRANSPARENT, false, HELP_SEE_THROUGH))

## 说明面板底板的透明度再乘几(1 = 和别的面板一样)
const HELP_SEE_THROUGH := 0.5

## 任务追踪栏: 贴在说明面板的正下方(左上角那一列的第二块, 隔 TRACK_GAP), 和它一样左对齐、宽度跟着里面的字。
## 追踪着的任务(QuestLog.tracked, 最多 QuestDB.track_max 个)一个一段: 名字(按种类上色), 下面每个目标一行"做什么 对象   现在的 / 要多少"(够了的绿色)。
## 没有追踪的任务时整块收起来(显不显示由 _rebuild_tracker 定, 被窗口压到的行照说明面板的规矩收起来)。文字是显示时才翻译的
## 它和说明面板之间隔多少
const TRACK_GAP := 8.0
const TRACK_SIZE := 13

func _build_tracker() -> void:
	_track = PanelContainer.new()
	_track.add_theme_stylebox_override("panel", _panel_style())
	if not Game.dev_mode:
		WardrobeTrim.panel(_track)
	_track.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_track.visible = false
	_left.add_child(_track)
	_track_rows = VBoxContainer.new()
	_track_rows.add_theme_constant_override("separation", 3)
	_track.add_child(_track_rows)

## 每次换街区或任务进度更新时重算一次；小地图、路口和说话人共用一条路径。
func _sync_chapter() -> void:
	if _chapter != null and game != null and game.place != null:
		_chapter.update_field(game)

func _sync_road() -> void:
	if Game.dev_mode or game == null or not game.place is PlaceMap:
		return
	var town := game.place as PlaceMap
	if town.current == null or not _town_map.has_map():
		return
	var r := game.guide
	_town_map.steps.clear()
	if r != null:
		_town_map.steps = r.road(game)
	var dir := QuestRoute.direction(_town_map.steps)
	for place in town.places:
		place.arena.guide_dir = dir if place == town.current else -1
		var arrived := r != null and place == town.current and _town_map.steps.size() == 1
		for person in place.npcs():
			person.route_target = arrived and r.npc != "" and r.npc == person.npc
		for portal in place.portals:
			portal.route_target = arrived and r.area != null and portal.target_id == r.area.id
	_set_town_info(_town_map.focus())

func _link_to(r: QuestRoute) -> void:
	var d := game.place as Dungeon
	if d != null and not d.is_cleared():
		if r.hand_in:
			return
		var here := r.goal != null and QuestRoute.matches(r.goal, d.def, game.player.class_id)
		var info := I18n.t("In this dungeon") if here else I18n.f("Next · %s", [r.target()])
		_label(_track_rows, "", info, QuestChart.SEA, 13)
		return
	var b := UiKit.button(I18n.t("Town route") if r.hand_in else r.link())
	WardrobeTrim.button(b)
	b.add_theme_color_override("font_color", QuestChart.SEA if game.guide == r else WardrobeTrim.TEXT)
	b.pressed.connect(game.open_quest_map.bind(r.quest.id))
	_track_rows.add_child(b)

## 重写追踪栏(任务日志里有改动 / 换了语言): 标题 + 追踪着的任务各一段。一个都没追踪时整块收起来
func _rebuild_tracker() -> void:
	if _track_rows == null or player == null or not is_instance_valid(player) or player.quests == null:
		return
	for child in _track_rows.get_children():
		_track_rows.remove_child(child)
		child.queue_free()
	_sync_road()
	_sync_chapter()
	var tracked: Array[String] = player.quests.tracked()
	var active := game.guide if game != null and not Game.dev_mode else null
	var preview := active != null and not tracked.has(active.quest.id)
	if preview:
		tracked.push_front(active.quest.id)
	_track.visible = not tracked.is_empty()
	if tracked.is_empty():
		return
	_title(_track_rows, I18n.t("Route preview") if preview else I18n.t("TRACKED"))
	_spacer(_track_rows, 2 if Game.dev_mode else 11)
	for id in tracked:
		var q := QuestDB.quest(id)
		if q == null:
			continue
		_label(_track_rows, "", I18n.t(q.display_name), UiKit.quest_color(q.kind), 14)
		if preview and id == active.quest.id:
			_link_to(active)
			var cancel := UiKit.button(I18n.t("End preview"))
			WardrobeTrim.button(cancel)
			cancel.pressed.connect(game.clear_preview)
			_track_rows.add_child(cancel)
			if tracked.size() > 1:
				_title(_track_rows, I18n.t("TRACKED"))
			continue
		var ready := not Game.dev_mode and player.quests.is_ready(q, player)
		var report := not Game.dev_mode and not q.auto and q.turn_in != "" and (ready or q.turn_in != q.giver)
		if not ready or not player.quests.waives_goals(q, player):
			for i in q.goals.size():
				if report and q.goals[i].type == QuestGoal.Type.TALK and q.goals[i].id == q.turn_in:
					continue
				_objective_row(_track_rows, q.goals[i], player.quests.progress_of(q, i, player))
		if report and q.id == "slime_hunt" and dungeon != null and dungeon.def != null and dungeon.def.id == "forest_trail" and not dungeon.is_cleared():
			_label(_track_rows, "", I18n.t("Follow the footprints"), QuestChart.SEA, TRACK_SIZE)
		elif report:
			_label(_track_rows, "", I18n.f("Report to %s", [TownDB.npc_where(q.turn_in)]), QuestTrim.GREEN, TRACK_SIZE)

		if not Game.dev_mode:
			var route := active if active != null and id == active.quest.id else QuestRoute.resolve(game, id)
			if route != null:
				_link_to(route)

## 一个目标一行(缩进一点): "做什么 对象   现在的 / 要多少"(QuestGoal.progress_text), 够了的写成绿的
func _objective_row(parent: Control, g: QuestGoal, now: int) -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	parent.add_child(margin)
	_label(margin, "", g.progress_text(now), UiKit.GOOD if now >= g.need() else HINT, TRACK_SIZE)

## 任务追踪栏 / 它里面写着的几行(测试 / 截图用)
func tracker_panel() -> Control:
	return _track

func tracker_texts() -> PackedStringArray:
	var texts: PackedStringArray = []
	if _track_rows == null:
		return texts
	for child in _track_rows.get_children():
		if child is Label:
			texts.append((child as Label).text)
		elif child is MarginContainer and child.get_child_count() > 0 and child.get_child(0) is Label:
			texts.append((child.get_child(0) as Label).text)
	return texts

## 重写左上角的说明: 标题, 灰色的一行说明(之后可以用 _set_label("sub", ...) 改), 然后是若干行 [文字, 颜色]
func _set_help(title: String, sub: String, lines: Array) -> void:
	for child in _help.get_children():
		child.queue_free()
	_title(_help, title)
	_label(_help, "sub", sub, HINT)
	_spacer(_help, 8)
	for line: Array in lines:
		_label(_help, "", line[0], line[1])

## 右上角一整块面板(只在地牢里显示; 城镇里同一个角上是 _town_panel): 左列是分格 / 命中的统计和它们的规则, 右列是小地图。
## 开发模式的面板 600 宽, 小地图 220 宽, 剩下的左列 336 宽: 命中规则那三行字 13 号字最宽 328。整体高度控制在地面(y = 336)以上, 不挡场地。
const STATUS_WIDTH := 600.0
const MINIMAP_WIDTH := 220.0
const MAP_REST := Vector2(128, 78)
const MAP_INSPECT := Vector2(MINIMAP_WIDTH, 150)
const COLUMN_GAP := 16.0
const STATUS_LEFT_WIDTH := STATUS_WIDTH - UiKit.PANEL_SIDE * 2.0 - COLUMN_GAP - MINIMAP_WIDTH

func _build_status() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -((STATUS_WIDTH if Game.dev_mode else 236.0) + 16)
	if not Game.dev_mode:
		BattleTrim.gild(panel)
	panel.offset_right = -16
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_top = 16
	_root.add_child(panel)
	_status = panel
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(COLUMN_GAP))
	panel.add_child(row)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = STATUS_LEFT_WIDTH
	left.add_theme_constant_override("separation", 3)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 3)
	row.add_child(left)
	left.visible = Game.dev_mode
	row.add_child(right)

	# 左列: 所在的格 / 命中的统计(只有在地城里才有意义: 命中 / 没打中 / 纵深够不着), 最下面是它们的规则。
	# 这几行的字每帧由 _process 重写(按当前语言), 建的时候先空着
	_player_title = _title(left, player_name())
	_stats = VBoxContainer.new()
	_stats.add_theme_constant_override("separation", 3)
	left.add_child(_stats)
	_label(_stats, "lane", "", Color("ffd96a"), 22)
	_label(_stats, "lanes", "", HINT, 12)
	_label(_stats, "height", "")
	_spacer(_stats, 8)
	_label(_stats, "hits", "")
	# 没打中的(命中率 vs 回避率): 人物打空的 / 人物躲开的
	_label(_stats, "dodge", "", Color("a0a8bb"))
	_label(_stats, "miss", "", Color("a0a8bb"))
	_label(_stats, "toggles", "", Color("a0a8bb"))
	_spacer(left, 8)
	_rule_label = Label.new()
	_rule_label.text = _rule_text()
	_rule_label.add_theme_font_size_override("font_size", 13)
	_rule_label.add_theme_color_override("font_color", Color("d5dbea"))
	left.add_child(_rule_label)

	# 右列: 地城小地图
	_dungeon_column = right
	_dungeon_title = _title(right, I18n.t("DUNGEON"))
	var map_box := CenterContainer.new()
	_minimap = Minimap.new()
	_minimap.custom_minimum_size = MAP_INSPECT if Game.dev_mode else MAP_REST
	map_box.add_child(_minimap)
	if Game.dev_mode:
		right.add_child(map_box)
	else:
		# 地图贴右，名称和门锁信息在左。小地图留在同一个容器，保留窗口避让。
		right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_dungeon_title.add_theme_color_override("font_color", BattleTrim.BRIGHT)
		row.add_child(map_box)
	_label(right, "room", "", Color("ffd96a"))
	# 当前房间的大小(几个单元)和类型
	_label(right, "kind", "")
	_label(right, "explored", "", TEXT, 14 if Game.dev_mode else 13)
	_label(right, "monsters", "", TEXT, 14 if Game.dev_mode else 13)
	# 这个房间刷怪用的怪物值 / 房间的怪物值
	_label(right, "points", "")

## 命中规则的三行说明(任务 64: 攻击在地上的范围碰到受击圆 + 高度重合)
func _rule_text() -> String:
	return "\n".join([
		I18n.t("Hit rule:   range meets hurt circle  +  heights overlap"),
		I18n.t("jumping raises the bbox, so low attacks miss"),
		I18n.t("characters never block each other, only terrain does"),
	])

## 城镇里右上角的面板: 和地牢的状态面板贴着同一个角(右 / 上都离屏幕边 16), 两块互斥。
## 从上到下: 标题(城镇的名字)、城镇小地图、焦点街区的名字、它里面有什么(一样一行)。
## 整体高度要留在物品栏窗口(右下角, 顶在 y = 294)的上面: 小地图 3 行高 + 至少 3 行文字, 底边在 280
const TOWN_WIDTH := 220.0
## 小地图多高: 3 行的城镇、方块取最大(TownMap.CELL_MAX)时正好装下
const TOWN_MAP_HEIGHT := TownMap.CELL_MAX * 3.0 + TownMap.GAP * 2.0
## "街区里有什么"那几行的字号; 至少留几行的高度(鼠标在街区之间挪的时候面板不跟着忽高忽低)
const TOWN_INFO_SIZE := 13
const TOWN_INFO_ROWS := 3

func _build_town_panel() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -(TOWN_WIDTH + 16)
	panel.offset_right = -16
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_top = 16
	panel.visible = false
	_root.add_child(panel)
	_town_panel = panel
	if not Game.dev_mode:
		BattleTrim.gild(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	panel.add_child(box)
	_town_title = _title(box, "")
	_town_map = TownMap.new()
	_town_map.custom_minimum_size = Vector2(TOWN_WIDTH - UiKit.PANEL_SIDE * 2.0, TOWN_MAP_HEIGHT)
	_town_map.focus_changed.connect(_on_town_focus_changed)
	box.add_child(_town_map)
	_label(box, "town_place", "", KEY)
	_town_info = VBoxContainer.new()
	_town_info.add_theme_constant_override("separation", 3)
	# 游玩时只占用实际行高，小地图的位置不随内容变化。调试面板仍为说明预留行数。
	if Game.dev_mode:
		_town_info.custom_minimum_size = Vector2(0.0, TOWN_INFO_ROWS * (UiKit.font().get_height(TOWN_INFO_SIZE) + 3.0))
	box.add_child(_town_info)

## 焦点街区换了(人物换了个街区 / 鼠标停到别的方块上): 马上重写一遍
func _on_town_focus_changed(_place: Place) -> void:
	_set_town_info(_town_map.focus())

## 焦点街区里 NPC 的任务记号: 焦点街区换了、或者记号变了, 小地图下面那几行都要重写
func _town_marks_of(place: Place) -> String:
	var marks := ""
	if is_instance_valid(place):
		for npc in place.npcs():
			marks += "%d," % npc.quest_mark
	return marks

## 每帧对一遍焦点街区里 NPC 的任务记号: 它们是人物走进那块场地之后的第一帧才刷的(Game._update_npc_marks),
## 换街区那一刻写下的几行可能还是旧的记号(少一行"任务")。变了就重写。记号之外的东西(门 / 商店)不跟着任务变
func _sync_town_info() -> void:
	if _town_info == null or _town_map == null or not _town_map.has_map():
		return
	var marks := _town_marks_of(_town_map.focus())
	if marks != _town_marks:
		_town_marks = marks
		_set_town_info(_town_map.focus())


## 小地图下面写焦点街区(鼠标停着的那个, 没停 = 人物所在的街区)的名字和里面有什么: 一样一行,
## 门的那行用门的颜色、商店的那行金色、有任务的 NPC 金色(接着还没够的灰色)。place 没了 / 不在城镇里时都空着
func _set_town_info(place: Place) -> void:
	_set_label("town_place", I18n.t(place.def.display_name) if is_instance_valid(place) and place.def != null else "")
	# 旧的几行马上挪走(不是只 queue_free): 它们要到帧末才释放, 留在容器里的话这一帧的排版里新旧两套都在
	for child in _town_info.get_children():
		_town_info.remove_child(child)
		child.queue_free()
	if not is_instance_valid(place):
		return
	var route := game.guide if game != null and place == _town_map.current_place() else null
	if route != null:
		_label(_town_info, "", route.instruction(game, _town_map.steps), QuestChart.SEA, 14)
	for e in _town_map.entries(place):
		var gate: bool = e["kind"] == TownMap.EntryKind.GATE
		if route != null and _town_map.steps.size() == 1:
			if gate and e["area"] == route.area:
				continue
			if e["kind"] == TownMap.EntryKind.QUEST and (e["npc"] as Prop).npc == route.npc:
				continue
		# 任务那一行: 能接 / 能交的金色, 接着还没够的灰色(和方块上的记号一个颜色)
		var color: Color = Portal.COLOR if gate else KEY
		if e["kind"] == TownMap.EntryKind.QUEST and int(e["mark"]) == QuestLog.Mark.PROGRESS:
			color = HINT
		_label(_town_info, "", TownMap.entry_text(e), color, TOWN_INFO_SIZE)

## 城镇里右上角的面板 / 里面的城镇小地图, 测试 / 截图用
func town_panel() -> Control:
	return _town_panel

func town_map() -> TownMap:
	return _town_map

## 小地图下面写着的几行(焦点街区的名字, 然后它里面有什么), 测试 / 截图用
func town_info_texts() -> PackedStringArray:
	var texts: PackedStringArray = []
	if not _labels.has("town_place"):
		return texts
	texts.append(_labels["town_place"].text)
	for child in _town_info.get_children():
		if child is Label:
			texts.append(child.text)
	return texts

## 资源面板: 生命值条在上、法力值条在下, 职业有特殊能力条的(职业表那一档的 special)在法力值下面再多一条。
## 三条在面板里上下居中: 三条正好填满一格的高度, 只有两条时上下各留一点。第三条按人物现在的职业来, 见 _sync_special_bar
func _build_vitals() -> void:
	_vitals = PanelContainer.new()
	if Game.dev_mode:
		_vitals.add_theme_stylebox_override("panel", _panel_style())
		_vitals.custom_minimum_size = Vector2(0.0, UiKit.ROW_HEIGHT)
		UiKit.place_in_row(_vitals, UiKit.bottom_row()["vitals"])
	else:
		_vitals.add_theme_stylebox_override("panel", BattleTrim.empty_panel())
		_vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vitals.position = Vector2(82, 15)
		_vitals.size = Vector2(294, 75)
	_root.add_child(_vitals)
	if not Game.dev_mode:
		_medallion = BattleTrim.Medallion.new()
		_root.add_child(_medallion)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", VitalsBar.GAP if Game.dev_mode else 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vitals.add_child(box)
	_vitals_box = box
	_hp_bar = _vital_bar(box, "HP", UiKit.HP_COLOR, "hp")
	_mp_bar = _vital_bar(box, "MP", UiKit.MP_COLOR, "mp")

## 第三条(特殊能力条)按人物现在的职业来: 职业链上哪一档都没写 special 的没有这一条。接上人物的时候做一次,
## 转职 / 觉醒了(人物的 class_changed)重做一条——名字 / 颜色 / 上限跟着新职业走
func _sync_special_bar() -> void:
	_gauge_class = player.class_id if player != null else ""
	if _medallion != null and player != null:
		_medallion.choose(player.class_id)
	if _special_bar != null:
		_vitals_box.remove_child(_special_bar)
		_special_bar.queue_free()
		_special_bar = null
	var gauge := player.special_gauge() if player != null else null
	if gauge == null:
		return
	_special_bar = _vital_bar(_vitals_box, gauge.name, gauge.color)
	_special_bar.translated = true
	_special_bar.glow_when_full = true
	_special_bar.marks = gauge.marks()
	# 定弦按强化箭的花费分格，不额外加一行按钮。
	var kit := SkillDB.style(player.class_id)
	if kit != null and kit.charged != null:
		for threshold in range(kit.charged.charge_cost, int(gauge.max), kit.charged.charge_cost):
			_special_bar.marks.append(float(threshold) / gauge.max)
		_special_bar.shot_cost = kit.charged.charge_cost
	_special_bar.set_stats(floori(player.special), int(player.max_special))

func _vital_bar(parent: Control, caption: String, color: Color, key := "") -> VitalsBar:
	var bar := VitalsBar.new()
	bar.caption = caption
	bar.color = color
	if not Game.dev_mode:
		bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		bar.custom_minimum_size = Vector2(294, 20) if key == "hp" else (Vector2(244, 17) if key == "mp" else Vector2(208, 16))
	bar.skin_key = key
	parent.add_child(bar)
	return bar

## 精英 / Boss 的大血条: 底部那一排的上面、屏幕正中, 位置在 BigBar 里摆
func _build_big_bar() -> void:
	_big_bar = BigBar.new()
	_root.add_child(_big_bar)

## 施法条(任务 70): 位置每帧在 _update_cast_bar 里摆
func _build_cast_bar() -> void:
	_cast_bar = CastBar.new()
	_root.add_child(_cast_bar)

## 连击数: 位置每帧在 _place_combo 里摆。不学那两块面板把锚点放在右边——贴着右边缘、靠 GROW_DIRECTION_BEGIN 往左长的控件,
## 改 size 的时候其实还是往右长(4.7.2 实测: offset_right 跟着挪, 右边缘跑出屏幕); 锚点留在左上, 按现在的宽度直接摆 position
func _build_combo() -> void:
	_combo = ComboReadout.new()
	_root.add_child(_combo)
	_rating.hide()
	_root.add_child(_rating)
	_root.add_child(_goal)

## 连击数的右边离屏幕右边多远(和那两块面板一样); 它那块面板离上面那块面板(地牢里的状态面板 / 城镇里的小地图)多远
const COMBO_MARGIN := 16.0
const COMBO_GAP := 8.0

## 连击数挂在显示着的右上角面板的底下、贴着右边缘(两块面板都没显示的时候回到右上角 16 起——那时压着面板的窗口多半也压着它, 见下), 定它显不显示。
## 每帧跟着面板的让位一起算: 有连击才显示; 面板整个收起来(panels_hidden)、开着的窗口压到它的时候收起来
func _place_combo(covers: Array[Rect2]) -> void:
	_combo.counter = battle.combo if battle != null else null
	_combo.sync()   # 宽度先定下来, 再按它摆
	var top := COMBO_MARGIN
	if game != null and game.place is TrainingGround:
		top = 100.0 + COMBO_GAP   # 训练场右上方的伤害统计
	for panel: Control in [_status, _town_panel]:
		if panel.visible:
			top = panel.get_global_rect().end.y + COMBO_GAP
	_goal.sync(game.run if game != null else null,Vector2(_root.size.x-COMBO_MARGIN,top),covers,
		panels_hidden or game == null or game.world_map_open or game.menu_open or player == null or player.input_locked)
	if _goal.visible:
		top = _goal.get_global_rect().end.y+COMBO_GAP
	_combo.position = Vector2(_root.size.x - COMBO_MARGIN - _combo.size.x, top)
	var covered := false
	for r in covers:
		if _combo.get_global_rect().intersects(r):
			covered = true
	_combo.visible = not panels_hidden and _combo.has_combo() and not covered
	if _combo.visible:
		top = _combo.get_global_rect().end.y + COMBO_GAP
	_rating.sync(game.judge if game != null else null,Vector2(_root.size.x-COMBO_MARGIN,top),covers,
		panels_hidden or player == null or player.input_locked or player.is_dead())

## 资源面板, 测试 / 截图用
func vitals_panel() -> Control:
	return _vitals

## 生命值条 / 法力值条 / 特殊能力条(没有特殊能力的角色 special_bar() 是 null), 测试 / 截图用
func hp_bar() -> Control:
	return _hp_bar

func mp_bar() -> Control:
	return _mp_bar

func special_bar() -> Control:
	return _special_bar

## 精英 / Boss 的大血条, 测试 / 截图用
func big_bar() -> Control:
	return _big_bar

## 施法条(人物 / 精英 / Boss 读条的时候才看得见), 测试 / 截图用
func cast_bar() -> Control:
	return _cast_bar

# ---------------------------------------------------------------- 施法条
## 读条被打断的那一条在施法条上留多久(秒), 之后收起来
const BROKEN_HOLD := 1.2

## 现在该跟谁在读条(施法条一次只跟一条): 人物优先, 再 Boss, 再精英; 普通怪读条不报(只有姿势); 不在人物这个房间里的怪不算。没有 = null
func _casting_now() -> Entity:
	if battle == null or player == null or not is_instance_valid(player):
		return null
	if player.is_casting():
		return player
	var pick: Monster = null
	for e in battle.entities:
		var m := e as Monster
		if m == null or m.rank == Monster.Rank.NORMAL or m.arena != player.arena or not m.is_casting():
			continue
		if pick == null or (pick.rank != Monster.Rank.BOSS and m.rank == Monster.Rank.BOSS):
			pick = m
	return pick

## 读条的人 / 怪的名字(已翻译; 人物的名字是玩家起的, 不翻译)和它在施法条上的颜色: 人物蓝, 精英绿, Boss 橙(同头顶的名字)
func _cast_who(e: Entity) -> Array:
	if e is Player:
		return [player_name(), UiKit.MP_COLOR]
	var m := e as Monster
	return [I18n.t(m.display_name), MonsterTag.rank_color(m.rank)]

## 施法条上写的三样(已翻译): 读条的叫什么、它的颜色(见 _cast_who)、放的这一招叫什么。
## 怪物出的是普攻的读条、技能没起名字的写"普通攻击"; 人物的技能一定有名字
func _cast_label(e: Entity) -> Array:
	var who := _cast_who(e)
	var skill := ""
	if e is Player:
		var def := SkillDB.skill(e.attack_def.skill) if e.attack_def != null else null
		skill = I18n.t(def.display_name) if def != null else ""
	else:
		var s := (e as Monster).casting_skill()
		skill = I18n.t(s.display_name) if s != null and s.display_name != "" else I18n.t("its attack")
	return [who[0], who[1], skill]

## 优先显示玩家的施法条。首领第一击出手后，空闲的施法条继续提示回响、终钟或反击窗口。
func _boss_notice() -> bool:
	if not is_instance_valid(_focus) or _focus.is_dead() or _focus.tactics == null or _focus.tactics.boss_phase < 1:
		return false
	if not is_instance_valid(player) or player.input_locked or _focus.arena != player.arena or not _focus.ai_enabled:
		return false
	var who := I18n.t(_focus.display_name)
	var cue := _focus.tactics.rite
	if is_instance_valid(cue) and cue.following():
		_cast_bar.show_cast(_focus, who, cue.notice_color(), I18n.t(cue.prompt()), cue.progress(), false, true)
		return true
	if _focus.state == Entity.State.HURT and _focus._clock < _focus.tactics._broken_until:
		var hint := _focus.tactics.counter_hint
		_cast_bar.show_cast(_focus, who, MonsterRite.MINT, I18n.t(hint), _focus.hurt_timer / _focus.tactics.break_span, false, true)
		return true
	return false

## 施法条每帧: 有人在读条就跟它(名字 / 技能 / 进度 / 读条期间霸不霸体); 没有人、刚才有一条被打断的, 报那一条(字换成 Cast interrupted,
## 留 BROKEN_HOLD 秒); 都没有就收起来。位置在 _cast_bar_at 里挑; 被开着的窗口压到的时候收(面板整个收起来了也照常显示: 它就是给玩家看的)
func _update_cast_bar(delta: float) -> void:
	var now := _casting_now()
	if now != null:
		var what: Array = _cast_label(now)
		_broken_left = 0.0   # 有人在读条: 刚才被打断的那一条不报了
		_cast_bar.show_cast(now, what[0], what[1], what[2], now.cast_progress(), now.has_super_armor())
	elif _boss_notice():
		_broken_left = 0.0
	elif is_instance_valid(_broken) and _broken_left > 0.0:
		_broken_left = maxf(_broken_left - delta, 0.0)
		_cast_bar.show_broken(_broken, _broken_name, _broken_color)
	else:
		_cast_bar.hide_cast()
		return
	_cast_bar.position = _cast_bar_at()
	var covered := false
	for r in UiWindow.open_rects():
		if _cast_bar.get_global_rect().intersects(r):
			covered = true
	_cast_bar.visible = not covered   # 面板整个收起来的时候照常显示(截图 / 真正玩的时候它就是给玩家看的), 位置自己挑(见 _cast_bar_at)

## 一个实体的读条被打断了(BattleSpace.cast_broken): 人物 / 精英 / Boss 的才报(普通怪的读条本来就不挂在施法条上)。
## 它已经不在读条了, 名字和颜色现在记下; 报不报、报多久见 _update_cast_bar
func _on_cast_broken(entity: Entity, _def: AttackDef) -> void:
	if not (entity is Player or (entity is Monster and (entity as Monster).rank != Monster.Rank.NORMAL)):
		return
	var who := _cast_who(entity)
	_broken = entity
	_broken_name = who[0]
	_broken_color = who[1]
	_broken_left = BROKEN_HOLD

## 施法条摆在哪儿(返回它左上角的位置)。三个位置挨个试, 取第一个不压着面板的:
##   1. 屏幕正中, 顶在屏幕上沿(和 DNF 一样);
##   2. 左边那一列(说明面板 / 任务追踪栏)和右上角那块面板(状态面板 / 城镇小地图)之间那一带的正中, 也顶在上沿——右上角的面板默认开着、有 600 宽,
##      正中放不下的时候多半是这儿;
##   3. 左边那一列的正下方(没有左边那一列就是上沿), 横向在页边距和右上角面板之间居中——开发时的说明面板有 580 宽, 前两个位置都放不下。
##      顶边落进横幅(地点 / 出场提示那一行, BANNER_TOP 起)里的话挪到横幅的下面, 不压横幅。
## 压没压着按面板这一帧的矩形算(被窗口压掉了的行不算)
func _cast_bar_at() -> Vector2:
	var size := _cast_bar.size
	if game != null and game.place is TrainingGround:
		return Vector2((_root.size.x - size.x) * 0.5, 105)
	var right_panel: Control = _status if _status.visible else _town_panel
	var right_rect := right_panel.get_global_rect() if right_panel.visible else Rect2()
	var column := _left.get_global_rect()   # 左边那一列(两块面板上下挨着); 都收起来的时候是 0 x 0
	var has_column := column.size.x > 0.0 and column.size.y > 0.0
	var fits := func(at: Vector2) -> bool:
		var r := Rect2(at, size)
		return not (has_column and r.intersects(column)) and not (right_panel.visible and r.intersects(right_rect))
	var center := Vector2((_root.size.x - size.x) * 0.5, COMBO_MARGIN)
	if not Game.dev_mode:
		if _big_bar.visible:
			center.y = _big_bar.get_global_rect().end.y + 6.0
		return center
	if fits.call(center):
		return center
	if right_panel.visible:
		var from := (column.end.x + COMBO_MARGIN) if has_column else COMBO_MARGIN
		var to := right_rect.position.x - COMBO_MARGIN
		if to - from >= size.x:
			var between := Vector2((from + to - size.x) * 0.5, COMBO_MARGIN)
			if fits.call(between):
				return between
	var top := (column.end.y + COMBO_GAP) if has_column else COMBO_MARGIN
	if top < BANNER_TOP + BANNER_HEIGHT and top + size.y > BANNER_TOP:
		top = BANNER_TOP + BANNER_HEIGHT + 4.0
	var edge := right_rect.position.x if right_panel.visible else _root.size.x
	return Vector2((COMBO_MARGIN + edge - size.x) * 0.5, top)

## 右上角的连击数(挂着的时候才看得见), 测试 / 截图用
func combo_readout() -> Control:
	return _combo

# ---------------------------------------------------------------- 大血条 / 出场提示
## 有独立房名时优先展示，离开时恢复地牢名。语言切换与换房共用。
func _set_room_title(room: Room) -> void:
	if Game.dev_mode or dungeon == null:
		return
	var key := dungeon.def.display_name if dungeon.def != null else "DUNGEON"
	if room != null:
		key = room.arena.painting.get("name", key)
		if room.plan != null and room.plan.sequence >= 0:
			key = FirstChapter.room_title(room.plan.sequence)
	_dungeon_title.text = I18n.t(key).to_upper()

## 大血条跟着谁: 房间里有活着的 Boss 就一直跟着 Boss; 没有就跟着最近打中的一只还活着的精英(_on_hit_landed)。
## 换了房间、跟着的怪死了、不在地牢里了, 就收起来重新挑。进了新房间顺便报一下里面的 Boss / 精英(_announce)
func _update_big_bar() -> void:
	# 训练场用工具条中的薄血条，仍向首领读条和反击提示提供真实目标。
	if game != null and game.place is TrainingGround:
		_focus = (game.place as TrainingGround).boss()
		_focus_room = (game.place as TrainingGround).room
		_elite = null
		_big_bar.set_monster(null)
		return
	var room: Room = dungeon.room if dungeon != null else null
	if room != _focus_room:
		_focus_room = room
		_focus = null
		_elite = null
		_set_room_title(room)
		_sync_chapter()
		_announce(room)
	if is_instance_valid(_focus) and (_focus.is_dead() or not room.monsters.has(_focus)):
		_focus = null
	if is_instance_valid(_elite) and (_elite.is_dead() or not room.monsters.has(_elite)):
		_elite = null
	if room != null and _focus == null:
		for m in room.monsters:
			if is_instance_valid(m) and not m.is_dead() and m.rank == Monster.Rank.BOSS:
				_focus = m
				break
	_big_bar.set_monster(_focus if _focus != null else _elite)

## 打中了一只精英 / Boss: 大血条换成跟着它(Boss 本来就一直跟着)
func _on_hit_landed(_attacker: Entity, target: Entity, _hitbox: Hitbox, _damage: int) -> void:
	var m := target as Monster
	if m == null or m.rank == Monster.Rank.NORMAL:
		return
	if m.rank == Monster.Rank.BOSS:
		_focus = m
	else:
		_elite = m

## 进了一个刷了怪的房间: 里面有 Boss / 精英就在屏幕中央报一下名字(和 DNF 一样, 强敌登场有提示)。
## Boss 优先; 没有 Boss 有精英就报精英(几种怪就把名字都写上)。普通房第一次遇到可破坏场景时提示操作。
## 进了一个事件还在的奇遇房(和 DNF 的歇脚点一样): 先报事件的名字(Room.event_available; 宝箱开走了 / 治疗用完了的不再报)
func _announce(room: Room) -> void:
	if room == null:
		return
	if room.event_available():
		var event := EventDB.event(room.event_id)
		if event != null:
			show_banner(I18n.f("EVENT   ·   %s", [I18n.t(event.display_name)]), Minimap.EVENT_COLOR, 2.2)
			return
	if not room.had_monsters:
		return
	var boss: Monster = null
	var names: Array[String] = []
	for m in room.monsters:
		if not is_instance_valid(m) or m.is_dead():
			continue
		if m.rank == Monster.Rank.BOSS:
			boss = m
		elif m.rank == Monster.Rank.ELITE:
			var what := I18n.t(m.display_name)
			if not names.has(what):
				names.append(what)
	if boss != null:
		show_banner(I18n.f("BOSS   ·   %s", [I18n.t(boss.display_name)]), MonsterTag.rank_color(Monster.Rank.BOSS), 2.2)
	elif not names.is_empty():
		show_banner(I18n.f("ELITE   ·   %s", [" / ".join(names)]), MonsterTag.rank_color(Monster.Rank.ELITE), 2.2)
	else:
		for b in room.breakables:
			if not is_instance_valid(b) or b.is_broken() or b.disarmed or b.def.spill == null:
				continue
			var spill := b.def.spill
			if spill.environment in TrapDef.COLLAPSES and not _seen_collapses.has(spill.id) and not spill.hint.is_empty():
				_seen_collapses[spill.id] = true
				show_banner(I18n.t(spill.hint), UiKit.KEY, 2.2)
				break

## 右上角的状态面板(只在地牢里显示), 测试 / 截图用
func status_panel() -> Control:
	return _status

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
	# 横幅夹在左上角的说明面板(到 305)和结算画面(368)之间: 以前在 296, 字坐在说明面板的底边上(见 BANNER_TOP)
	_banner.offset_top = BANNER_TOP
	_banner.offset_bottom = BANNER_TOP + BANNER_HEIGHT
	_banner.add_theme_font_size_override("font_size", 32)
	_banner.modulate.a = 0.0
	_banner_layer = CanvasLayer.new()
	_banner_layer.layer = BANNER_LAYER
	add_child(_banner_layer)
	_banner_layer.add_child(_banner)

## 一块面板(里面的那一列): 默认摆在 _root 里, anchor_right = 贴着右上角、宽度 width, 不然贴着左上角(最少这么宽, 内容更宽就往右长);
## parent 不为空就放进它里面(左上角那一列, 位置由它排): 那时 offset 不起作用, 最少多宽写进 custom_minimum_size——
## 说明面板被窗口压得只剩标题的时候也要是这么宽(不能缩成标题那么宽)
func _panel(anchor_right: bool, width: float, parent: Node = null) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	if parent != null:
		panel.custom_minimum_size.x = width
		parent.add_child(panel)
	else:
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

func _panel_style() -> StyleBox:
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
