extends CanvasLayer
## HUD: 左上角是当前地点的说明(城镇 / 地牢各不相同; 这块说明面板**只在开发时有**——命令行带 -- --dev, Game.dev_mode, 真正玩的时候没有),
## 说明面板的正下方是任务追踪栏(追踪着的任务和它们的进度, 没有追踪的时不显示);
## 右上角在地牢里是实时状态(分格 / 命中统计 / 命中规则, 小地图),
## 在城镇里是城镇小地图(TownMap: 街区的方块 / 连线 / 门和商店的记号, 面板下面写焦点街区的名字和里面有什么), 两块面板互斥;
## 状态面板玩家可以关掉(设置里的 status_panel, 默认开着: 地牢里按 toggle_status_panel 翻它, 选项窗口的 Game 页也有一个开关), 关着的时候整块不画、连击数挪到右上角; 城镇小地图不归它管;
## 那块面板的正下方贴着右边缘是连击数(ComboReadout, 和 DNF 右上角的 hit 计数一样: 人物这一边打中了几下, 数在 BattleSpace.combo; 没有连击时不显示;
## 数字和单位 hit / 击 是数字字库的图, 每多打中一下弹一下);
## 底部正中是生命值条和法力值条(上下排着), 有特殊能力的角色在法力值下面再多一条特殊能力条——两边是 ItemUI 的快捷栏和
## SkillUI 的技能栏, 三块摆成和 DNF 一样的一排(位置见 UiKit.bottom_row);
## 地牢里底部那一排的上面是精英 / Boss 的大血条(BigBar): 房间里有活着的 Boss 就一直显示 Boss, 没有就显示最近打中的一只精英;
## 进了有 Boss / 精英的房间在屏幕中央报一下它们的名字(出场提示);
## 屏幕上方是施法条(CastBar, 任务 70, 和 DNF 顶上的"某某 正在施放 某技能"一样): 人物在读条、或者这个房间里有精英 / Boss 的怪在读条时挂着——
## 名字 + is casting + 技能名, 下面是读条的进度; 读条被打断的报一声(见 _update_cast_bar);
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
## 失明的遮罩(任务 83): _root 里最底下的一层, 人物失明才显示
var _blindfold: Blindfold
## 左上角的一列: 说明面板, 和它下面的任务追踪栏(两块面板上下挨着, 中间隔 TRACK_GAP)
var _left: VBoxContainer
var _labels: Dictionary = {}
## 底部正中那一块(面板)和里面的三条: 生命值 / 法力值 / 特殊能力(没有特殊能力的角色没有最后这一条)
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
	_blindfold = Blindfold.new()   # 最先加: 垫在所有面板的底下
	_root.add_child(_blindfold)
	_left = VBoxContainer.new()
	_left.add_theme_constant_override("separation", TRACK_GAP)
	_left.position = Vector2(16.0, 16.0)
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

func _process(delta: float) -> void:
	_yield_to_windows()
	_sync_town_info()
	if battle == null or player == null or not is_instance_valid(player):
		return
	_blindfold.follow(player)   # 失明的遮罩(任务 83): 没失明就藏着
	_hp_bar.set_stats(maxi(player.hp, 0), player.max_hp)
	_mp_bar.set_stats(floori(player.mp), player.max_mp)
	if _special_bar != null:
		_special_bar.set_stats(floori(player.special), int(player.max_special))
		_special_bar.overheat_left = player.overheat_left()
		_special_bar.thirst_left = player.bloodthirst_left()
		_special_bar.weak_left = player.weakened_left()
		_special_bar.weak_total = player.weakened_total()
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

## 地牢里右上角的状态面板这一帧该不该显示: 在地牢里、设置里没把它关掉(status_panel)、没被截图脚本整个收起来。开着窗口压到哪一行另算(_yield_to_windows)。测试用
func status_panel_wanted() -> bool:
	return _status_wanted and Settings.option("status_panel") and not panels_hidden

## 让位: 开着的窗口压到了面板里的哪一行, 那一行就先收起来; 窗口关掉 / 挪开, 再出来。
## 四块面板(左上角的说明、它下面的任务追踪栏、地牢里右上角的状态、城镇里右上角的小地图)里的每一行都算, 嵌着的一列(状态面板左列里的那几行统计)也一行一行看;
## 面板自己跟着变矮, 不会出现半行字被窗口压着; 一行都不剩的时候整块面板(连底板)收起来。人物属性窗口(480 高, 摆在窗口带的哪儿都压进说明面板)、
## 地牢里的物品栏窗口压着状态面板的底下三行、玩家把窗口拖到面板上, 都靠它。开着的窗口的矩形问 UiWindow。每帧都算一遍。
## 状态面板在设置里关掉了(status_panel)也是整块收起来, 连击数跟着挪到角上(见 _place_combo)
func _yield_to_windows() -> void:
	var covers := UiWindow.open_rects()
	var help: Control = _help.get_parent()
	help.visible = Game.dev_mode and not panels_hidden and _hide_covered(_help, covers)   # 说明面板只在开发时有(Game.dev_mode)
	UiKit.help_rect = help.get_global_rect() if help.visible else Rect2()   # 世界里的门牌躲开它(Portal.sign_rect)
	_track.visible = not panels_hidden and _hide_covered(_track_rows, covers)
	_status.visible = status_panel_wanted() and _hide_covered(_status.get_child(0), covers)
	_town_panel.visible = not panels_hidden and _town_wanted and _hide_covered(_town_panel.get_child(0), covers)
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
		if child is BoxContainer:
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
	game.player.quests.changed.connect(_rebuild_tracker)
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
	if dungeon != null:
		_town_map.map = null   # 刚才那个城镇已经跟着旧地点没了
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
	show_banner(I18n.t(m.def.display_name).to_upper(), Color("ffd96a"), 2.2)

## 说明面板里的键帽都从输入映射里读(SkillDB.action_key): 玩家改了按键、换了语言, 这几行跟着重写(retranslate / I18n.refresh_texts)。
## 最长的一行不能比 R / B / F1 / F2 那一行更长(英文 14 号字 544 px): 面板的宽度就是被最长的一行撑出来的, 再长就压到场地上了
const DIR_ORDER := ["move_up", "move_left", "move_down", "move_right"]

## 地牢里的说明面板: 标题是地牢的名字(没有定义时是 DUNGEON), 名字下面的一行带着这一趟的难度
func _set_dungeon_help() -> void:
	var title := I18n.t("DUNGEON") if dungeon.def == null else I18n.t(dungeon.def.display_name).to_upper()
	var sub := "" if dungeon.def == null else dungeon.def.describe(dungeon.difficulty)
	_set_help(title, sub, [
		[I18n.f("Move        %s        left / right,  and depth (up / down)", [_dir_keys()]), TEXT],
		[I18n.f("Jump         %s        Attack     %s        (air attack: %s while jumping)", [SkillDB.action_key("jump"), SkillDB.action_key("attack"), SkillDB.action_key("attack")]), TEXT],
		[I18n.t("Doors       walk into an open door to change room"), HINT],
		[I18n.t("                 locked until the room is cleared"), HINT],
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
	if r.had_monsters:
		show_banner(I18n.t("ROOM CLEARED   ·   doors open"), Color("9fe36a"), 1.8)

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
	_track.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_track.visible = false
	_left.add_child(_track)
	_track_rows = VBoxContainer.new()
	_track_rows.add_theme_constant_override("separation", 3)
	_track.add_child(_track_rows)

## 重写追踪栏(任务日志里有改动 / 换了语言): 标题 + 追踪着的任务各一段。一个都没追踪时整块收起来
func _rebuild_tracker() -> void:
	if _track_rows == null or player == null or not is_instance_valid(player) or player.quests == null:
		return
	for child in _track_rows.get_children():
		_track_rows.remove_child(child)
		child.queue_free()
	var tracked: Array[String] = player.quests.tracked()
	_track.visible = not tracked.is_empty()
	if tracked.is_empty():
		return
	_title(_track_rows, I18n.t("TRACKED"))
	_spacer(_track_rows, 2)
	for id in tracked:
		var q := QuestDB.quest(id)
		if q == null:
			continue
		_label(_track_rows, "", I18n.t(q.display_name), UiKit.quest_color(q.kind), 14)
		for i in q.goals.size():
			_objective_row(_track_rows, q.goals[i], player.quests.progress_of(q, i, player))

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
## 面板 600 宽, 小地图 220 宽, 剩下的左列 336 宽: 命中规则那三行字 13 号字最宽 328。整体高度控制在地面(y = 336)以上, 不挡场地。
const STATUS_WIDTH := 600.0
const MINIMAP_WIDTH := 220.0
const COLUMN_GAP := 16.0
const STATUS_LEFT_WIDTH := STATUS_WIDTH - UiKit.PANEL_SIDE * 2.0 - COLUMN_GAP - MINIMAP_WIDTH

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
	_minimap.custom_minimum_size = Vector2(MINIMAP_WIDTH, 150)
	map_box.add_child(_minimap)
	right.add_child(map_box)
	_label(right, "room", "", Color("ffd96a"))
	# 当前房间的大小(几个单元)和类型
	_label(right, "kind", "")
	_label(right, "explored", "")
	_label(right, "monsters", "")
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
	for e in _town_map.entries(place):
		var gate: bool = e["kind"] == TownMap.EntryKind.GATE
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

## 底部正中那一块(和 DNF 一样): 生命值条在上、法力值条在下, 职业有特殊能力条的(职业表那一档的 special)在法力值下面再多一条。
## 三条在面板里上下居中: 三条正好填满一格的高度, 只有两条时上下各留一点。第三条按人物现在的职业来, 见 _sync_special_bar
func _build_vitals() -> void:
	_vitals = PanelContainer.new()
	_vitals.add_theme_stylebox_override("panel", _panel_style())
	_vitals.custom_minimum_size = Vector2(0.0, UiKit.ROW_HEIGHT)
	UiKit.place_in_row(_vitals, UiKit.bottom_row()["vitals"])
	_root.add_child(_vitals)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", VitalsBar.GAP)
	_vitals.add_child(box)
	_vitals_box = box
	_hp_bar = _vital_bar(box, "HP", UiKit.HP_COLOR, "hp")
	_mp_bar = _vital_bar(box, "MP", UiKit.MP_COLOR, "mp")

## 第三条(特殊能力条)按人物现在的职业来: 职业链上哪一档都没写 special 的没有这一条。接上人物的时候做一次,
## 转职 / 觉醒了(人物的 class_changed)重做一条——名字 / 颜色 / 上限跟着新职业走
func _sync_special_bar() -> void:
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
	_special_bar.set_stats(floori(player.special), int(player.max_special))

func _vital_bar(parent: Control, caption: String, color: Color, key := "") -> VitalsBar:
	var bar := VitalsBar.new()
	bar.caption = caption
	bar.color = color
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

## 连击数的右边离屏幕右边多远(和那两块面板一样); 它那块面板离上面那块面板(地牢里的状态面板 / 城镇里的小地图)多远
const COMBO_MARGIN := 16.0
const COMBO_GAP := 8.0

## 连击数挂在显示着的右上角面板的底下、贴着右边缘(两块面板都没显示的时候回到右上角 16 起——那时压着面板的窗口多半也压着它, 见下), 定它显不显示。
## 每帧跟着面板的让位一起算: 有连击才显示; 面板整个收起来(panels_hidden)、开着的窗口压到它的时候收起来
func _place_combo(covers: Array[Rect2]) -> void:
	_combo.counter = battle.combo if battle != null else null
	_combo.sync()   # 宽度先定下来, 再按它摆
	var top := COMBO_MARGIN
	for panel: Control in [_status, _town_panel]:
		if panel.visible:
			top = panel.get_global_rect().end.y + COMBO_GAP
	_combo.position = Vector2(_root.size.x - COMBO_MARGIN - _combo.size.x, top)
	var covered := false
	for r in covers:
		if _combo.get_global_rect().intersects(r):
			covered = true
	_combo.visible = not panels_hidden and _combo.has_combo() and not covered

## 底部正中那一块(面板), 测试 / 截图用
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

## 施法条每帧: 有人在读条就跟它(名字 / 技能 / 进度 / 读条期间霸不霸体); 没有人、刚才有一条被打断的, 报那一条(字换成 Cast interrupted,
## 留 BROKEN_HOLD 秒); 都没有就收起来。位置在 _cast_bar_at 里挑; 被开着的窗口压到的时候收(面板整个收起来了也照常显示: 它就是给玩家看的)
func _update_cast_bar(delta: float) -> void:
	var now := _casting_now()
	if now != null:
		var what: Array = _cast_label(now)
		_broken_left = 0.0   # 有人在读条: 刚才被打断的那一条不报了
		_cast_bar.show_cast(now, what[0], what[1], what[2], now.cast_progress(), now.has_super_armor())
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
	var right_panel: Control = _status if _status.visible else _town_panel
	var right_rect := right_panel.get_global_rect() if right_panel.visible else Rect2()
	var column := _left.get_global_rect()   # 左边那一列(两块面板上下挨着); 都收起来的时候是 0 x 0
	var has_column := column.size.x > 0.0 and column.size.y > 0.0
	var fits := func(at: Vector2) -> bool:
		var r := Rect2(at, size)
		return not (has_column and r.intersects(column)) and not (right_panel.visible and r.intersects(right_rect))
	var center := Vector2((_root.size.x - size.x) * 0.5, COMBO_MARGIN)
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
## 大血条跟着谁: 房间里有活着的 Boss 就一直跟着 Boss; 没有就跟着最近打中的一只还活着的精英(_on_hit_landed)。
## 换了房间、跟着的怪死了、不在地牢里了, 就收起来重新挑。进了新房间顺便报一下里面的 Boss / 精英(_announce)
func _update_big_bar() -> void:
	var room: Room = dungeon.room if dungeon != null else null
	if room != _focus_room:
		_focus_room = room
		_focus = null
		_elite = null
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
## Boss 优先; 没有 Boss 有精英就报精英(几种怪就把名字都写上)。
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


## 底部中间那一块里的一条状态条: 深色的槽, 左边写它是什么(HP / MP / 特殊能力的名字), 彩色的填充, 右边写 "现在 / 上限"。
## 特殊能力条还能带着档位的分界(marks: 条填到哪儿换一档, 画成细线); 过热的时候整条填满、换成过热的颜色, 左边写 Overheated、右边写还剩几秒
## (见 Player.is_overheated); 渴战 / 虚弱的时候(见 Player.is_bloodthirsty / is_weakened)也是左边写状态、右边写还剩几秒: 渴战换成渴战的颜色、
## 条还是战意(花掉了就看得出少了一截), 虚弱换成灰蓝、条从满往空退(画的是虚弱还剩多久——战意本身是空的, 不然只是一根空槽)。
## 文字自己画(条才 14 像素高, 摆 Label 放不下)。caption 是翻译键时画的时候才翻译, 所以换语言后 I18n 让它重画就够了;
## 画出来的字测试 / 截图从 caption_text / count_text 读
class VitalsBar extends Control:
	const HEIGHT := 14.0
	## 和下一条之间隔多少
	const GAP := 3
	const TEXT_SIZE := 11
	## 左右两头的字离边多远
	const PAD := 7.0

	## 左边的字: HP / MP, 或者特殊能力名字的英文原文
	var caption := ""
	## caption 是不是翻译键
	var translated := false
	## 填充的颜色
	var color := Color.WHITE:
		set(value):
			if value != color:
				color = value
				queue_redraw()
	## 这一条是哪条(界面的皮肤 bars 里的键: hp / mp; 特殊能力条是 "")——配了填充图的用图, 见 UiKit.draw_fill
	var skin_key := ""
	## 攒满的时候描一圈亮边(特殊能力条: 攒够了才放得出要消耗它的技能)
	var glow_when_full := false
	## 档位的分界(条的 0.0 ~ 1.0; 特殊能力条按档位改伤害的那种才有, 见 CharacterDB.Special.marks)
	var marks: Array[float] = []:
		set(value):
			if value != marks:
				marks = value.duplicate()
				queue_redraw()
	## 过热还剩几秒(> 0 = 过热中, 见 Player.overheat_left)
	var overheat_left := 0.0:
		set(value):
			if value != overheat_left:
				overheat_left = value
				queue_redraw()
	## 渴战还剩几秒(> 0 = 渴战中, 见 Player.bloodthirst_left)
	var thirst_left := 0.0:
		set(value):
			if value != thirst_left:
				thirst_left = value
				queue_redraw()
	## 虚弱还剩几秒 / 一共几秒(> 0 = 虚弱中, 见 Player.weakened_left): 条按它俩的比从满往空退
	var weak_left := 0.0:
		set(value):
			if value != weak_left:
				weak_left = value
				queue_redraw()
	var weak_total := 0.0:
		set(value):
			if value != weak_total:
				weak_total = value
				queue_redraw()
	var value := 0:
		set(v):
			if v != value:
				value = v
				queue_redraw()
	## 上限; <= 0 时条是空的(比如法力值上限还没算出来)
	var max_value := 0:
		set(v):
			if v != max_value:
				max_value = v
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(UiKit.VITALS_WIDTH, HEIGHT)

	func set_stats(p_value: int, p_max: int) -> void:
		value = p_value
		max_value = p_max

	## 填了几成: 0.0 ~ 1.0
	func ratio() -> float:
		return 0.0 if max_value <= 0 else clampf(float(value) / float(max_value), 0.0, 1.0)

	## 左边的字: HP / MP, 或者特殊能力的名字(过热 / 渴战 / 虚弱中写那一段的名字)
	func caption_text() -> String:
		if overheat_left > 0.0:
			return I18n.t("Overheated")
		if thirst_left > 0.0:
			return I18n.t("Bloodthirst")
		if weak_left > 0.0:
			return I18n.t("Weakened")
		return I18n.t(caption) if translated else caption

	## 右边的 "现在 / 上限"(过热 / 渴战 / 虚弱中写还剩几秒)
	func count_text() -> String:
		if overheat_left > 0.0 or thirst_left > 0.0 or weak_left > 0.0:
			return I18n.f("%d s", [ceili(maxf(overheat_left, maxf(thirst_left, weak_left)))])
		return "%d / %d" % [value, max_value]

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.10, 0.11, 0.16, 0.95))
		var paint := color
		var k := ratio()
		if overheat_left > 0.0:
			# 过热: 温度停在满的, 整条填满、换成过热的颜色
			paint = UiKit.OVERHEAT_COLOR
			k = 1.0
		elif thirst_left > 0.0:
			# 渴战: 换成渴战的颜色, 条还是战意(满的, 渴战里花掉了就少一截)
			paint = UiKit.BLOODTHIRST_COLOR
		elif weak_left > 0.0:
			# 虚弱: 战意是空的, 条画的是虚弱还剩多久(从满往空退)
			paint = UiKit.WEAKENED_COLOR
			k = clampf(weak_left / weak_total, 0.0, 1.0) if weak_total > 0.0 else 0.0
		if k > 0.0:
			var fill := Rect2(1.0, 1.0, maxf((r.size.x - 2.0) * k, 2.0), r.size.y - 2.0)
			UiKit.draw_fill(self, skin_key, fill, paint)
		# 档位的分界: 每一档的上沿一道细线(画在填充的上面)
		for mark in marks:
			var x := 1.0 + (r.size.x - 2.0) * mark
			draw_line(Vector2(x, 1.0), Vector2(x, r.size.y - 1.0), Color(0.0, 0.0, 0.0, 0.6), 1.0)
		if glow_when_full and max_value > 0 and value >= max_value:
			draw_rect(r.grow(-0.5), paint.lightened(0.3), false, 1.0)
		var font := UiKit.font()
		# 基线: 11 号字的大写高约 8 像素, 让它在 14 像素高的条里上下居中
		var baseline := Vector2(PAD, (r.size.y + 8.0) * 0.5)
		_text(font, baseline, caption_text(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, UiKit.TEXT)
		var count := count_text()
		var w := font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
		_text(font, Vector2(r.end.x - PAD - w, baseline.y), count, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UiKit.TEXT)

	## 带黑边的一行小字
	func _text(font: Font, at: Vector2, text: String, align: int, width: float, color: Color) -> void:
		draw_string_outline(font, at, text, align, width, TEXT_SIZE, 3, Color(0, 0, 0, 0.9))
		draw_string(font, at, text, align, width, TEXT_SIZE, color)


## 精英 / Boss 的大血条: 底部那一排的上面、屏幕正中(和 DNF 一样)。一次只跟着一只怪: 上面一行左边是身份 + 等级 + 名字,
## 右边是"现在 / 上限"; 下面是它的生命条, 分几层、一层一种颜色都和头顶的条是同一个画法(MonsterTag.draw_hp_bar)。
## 文字和条都是画的, 画的时候才翻译: 换了语言 I18n 让它重画。不接鼠标
class BigBar extends Control:
	const WIDTH := 460.0
	## 底边离底部那一排的顶多远
	const GAP_ABOVE_ROW := 8.0
	## 生命条每一层多高 / 层与层之间隔多少; 上面文字那一行多高, 它和条之间隔多少
	const ROW := 10.0
	const ROW_GAP := 2.0
	const TEXT_ROW := 20.0
	const TEXT_SIZE := 14
	## 字和条离面板的边多远
	const PAD := 12.0

	static var _style: StyleBox = null

	## 跟着哪只怪; null / 已经释放了 = 收起来
	var monster: Monster = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		anchor_left = 0.5
		anchor_right = 0.5
		anchor_top = 1.0
		anchor_bottom = 1.0
		offset_left = -WIDTH * 0.5
		offset_right = WIDTH * 0.5
		grow_vertical = Control.GROW_DIRECTION_BEGIN
		_layout()
		visible = false

	## 换成跟着 value(null = 收起来)。还是同一只时只重画(生命每帧都可能变), 换了才重新摆
	func set_monster(value: Monster) -> void:
		var same := is_instance_valid(value) and is_instance_valid(monster) and monster == value
		monster = value
		visible = is_instance_valid(monster)
		if not same:
			_layout()
		queue_redraw()

	## 画出来的三段字(已翻译, 画的时候现拼): 身份(BOSS / ELITE)、"  Lv.等级  名字"、"现在 / 上限"。没有跟着的怪时都是空串
	func label() -> String:
		if not is_instance_valid(monster):
			return ""
		return I18n.t("BOSS") if monster.rank == Monster.Rank.BOSS else I18n.t("ELITE")

	func title() -> String:
		if not is_instance_valid(monster):
			return ""
		return "  Lv.%d  %s" % [monster.level, I18n.t(monster.display_name)]

	func count_text() -> String:
		if not is_instance_valid(monster):
			return ""
		return "%d / %d" % [maxi(monster.hp, 0), monster.max_hp]

	## 面板多高: 上面留白 + 文字那一行 + 条(几层)+ 下面留白
	static func height(bars: int) -> float:
		var rows := float(maxi(bars, 1))
		return UiKit.PANEL_TOP + TEXT_ROW + 4.0 + rows * ROW + (rows - 1.0) * ROW_GAP + UiKit.PANEL_BOTTOM

	## 底边贴在底部那一排的上面, 往上长到跟着的怪的生命有几层那么高
	func _layout() -> void:
		offset_bottom = -(UiKit.BOTTOM + UiKit.ROW_HEIGHT + GAP_ABOVE_ROW)
		offset_top = offset_bottom - height(monster.hp_bars() if is_instance_valid(monster) else 1)

	func _draw() -> void:
		if _style == null:
			_style = UiKit.panel_style()
		draw_style_box(_style, Rect2(Vector2.ZERO, size))
		if not is_instance_valid(monster):
			return
		var font := UiKit.font()
		# 基线: 14 号字的大写高约 10 像素, 让它在 20 像素高的那一行里上下居中
		var baseline := Vector2(PAD, UiKit.PANEL_TOP + 15.0)
		var rank := label()
		_text(font, baseline, rank, MonsterTag.rank_color(monster.rank))
		var w := font.get_string_size(rank, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
		var name := title()
		_text(font, baseline + Vector2(w, 0.0), name, MonsterTag.WHITE)
		var count := count_text()
		var cw := font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
		_text(font, Vector2(size.x - PAD - cw, baseline.y), count, UiKit.TEXT)
		var rows := maxi(monster.hp_bars(), 1)
		var bar := Rect2(PAD, UiKit.PANEL_TOP + TEXT_ROW + 4.0, size.x - PAD * 2.0, float(rows) * ROW + float(rows - 1) * ROW_GAP)
		MonsterTag.draw_hp_bar(self, bar, monster, ROW_GAP)

	## 带黑边的一行字
	func _text(font: Font, at: Vector2, text: String, color: Color) -> void:
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, 3, Color(0, 0, 0, 0.9))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, color)


## 右上角的连击数(和 DNF 的 hit 计数一样, 数在 counter = BattleSpace.combo): 一块小面板, 里面一行——连击数是大号的数字,
## 单位(英文 hit / 中文 击, 见 I18n)贴在数字的右下; 整块贴着屏幕右边缘, 挂在右上角那块面板的底下(位置由 HUD 每帧摆, 见 HUD._place_combo)。
## 数字和单位都是数字字库的图(任务 59, data/digits.json, 见 DigitDB): 数字是 combo 那一套(0 ~ 9 一张张拼), 单位按语言用 units 里那张。
## 哪一样没配图, 哪一样就退回字体画(数字是白字黑边 NUMBER_SIZE 号, 单位是金字 UNIT_SIZE 号)——所以测试 / 截图从 count_text / unit_text 读字。
## 有连击才有大小(没有连击是 0 x 0): HUD 按 has_combo() 定显不显示、按宽度摆位置。底板是界面的面板样式(UiKit.panel_style, 换了皮肤跟着换), 留白也按它的来;
## 它是不透明的(别的面板是 0.86): 连击数挂的位置正好压着地面右边第一格的格号 Y0, 半透明的话格号会透出来。
## 弹一下(任务 59): 每打中了一下(ComboCounter.adds 变了; 一下打到好几只的算一下), 整块从 pop_from 倍大升到 pop_peak 倍、再落回 1 倍(DigitDB 的 pop_*, 一共 pop_time 秒),
## 绕着右边的中点缩放(贴着屏幕右边缘, 往左、往上往下长, 不伸出右边缘); 归零 / 变小不弹。现在放大几倍是 pop_scale()(测试读)。不接鼠标
class ComboReadout extends Control:
	## 退回字体画的时候: 数字 / 单位的字号
	const NUMBER_SIZE := 44
	const UNIT_SIZE := 18
	## 数字看着有多高(字号的几成; 一般字体的数字是 0.7 上下): 退回字体画的时候面板按它的高留上下空白, 不按字体自己的行高(那样数字头上空出一大截)。
	## 用数字的图画的时候数字就是 DigitDB.height(combo) 那么高(图占满)。皮肤换了字体、数字比这更高的, 多出来的先吃上留白, 再往外才是描边的那 6 像素
	const DIGIT_HEIGHT := 0.72
	## 数字和单位之间隔多宽
	const GAP := 10.0
	## 描边多粗(数字 / 单位), 退回字体画的时候用
	const OUTLINE := 6
	const UNIT_OUTLINE := 4
	## 连击数的颜色: 怪物头顶的名字那种白(背景什么颜色都看得清, 靠黑边和底板), 退回字体画的时候用
	const NUMBER_COLOR := MonsterTag.WHITE
	## 弹一下的前几成用来从小升到最大, 后面的落回 1
	const POP_RISE := 0.6

	static var _style: StyleBox = null

	## 数在谁身上(null = 还没上战斗空间; 没有连击的时候这块是 0 x 0)
	var counter: ComboCounter = null
	## 上一次摆的时候用的字(数字 + 单位): 变了才重摆
	var _laid := ""
	## 上一次摆的时候加过几回(ComboCounter.adds; 没有连击记 0): 变了就是又打中了, 弹一下
	var _added := 0
	## 弹一下还剩多久(秒; 0 = 没在弹)
	var _pop_left := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	## 现在有没有连击可画(接上了数、连击数 > 0)
	func has_combo() -> bool:
		return counter != null and counter.active()

	## 画出来的连击数(没有连击是空串)。不过翻译
	func count_text() -> String:
		return str(counter.count) if has_combo() else ""

	## 数字后面跟着的单位(已翻译: 英文 hit / 中文 击); 配了图的语言画的是那张图, 这里读的还是字
	func unit_text() -> String:
		return I18n.t("hit")

	## 连击数 / 单位变了(打中了、归零了、换了语言)才重摆(大小按现在的字和面板样式的留白)、重画。返回有没有变。
		## 加过几回比上一次多了(打中了, 哪怕数没变——归零和 +1 撞在同一帧)就重新弹一下(见文件头)
	func sync() -> bool:
		var added := counter.adds if has_combo() else 0   # 没有连击(归零了)记 0: 下面才认得出"归零了"
		if added != _added:
			_pop_left = DigitDB.pop_time() if added != 0 else 0.0   # 打中了: 从头弹; 归零了: 弹到一半的钟也收掉(它反正不显示)
			queue_redraw()
		_added = added
		var text := count_text() + unit_text()
		if text == _laid:
			return false
		_laid = text
		if _style == null:
			_style = UiKit.panel_style(Color.TRANSPARENT, true)   # 不透明: 盖住底下的格号(半透明的话 Y0 会透出来)
		if not has_combo():
			size = Vector2.ZERO
		else:
			size = Vector2(_style.content_margin_left + _number_width() + GAP + _unit_width() + _style.content_margin_right,
				_style.content_margin_top + _number_height() + _style.content_margin_bottom)
		queue_redraw()
		return true

	## 弹一下的钟: 每帧走一点, 走完再画一遍(落回 1 倍的样子)
	func _process(delta: float) -> void:
		if _pop_left <= 0.0:
			return
		_pop_left = maxf(_pop_left - delta, 0.0)
		queue_redraw()

	## 现在整块放大几倍(没在弹是 1): 前 POP_RISE 那一段从 pop_from 匀滑地升到 pop_peak, 后面的落回 1
	func pop_scale() -> float:
		var t := 1.0 - _pop_left / DigitDB.pop_time()   # 0 -> 1(没在弹正好是 1, 后一段算出来就是 1)
		if t < POP_RISE:
			return lerpf(DigitDB.pop_from(), DigitDB.pop_peak(), smoothstep(0.0, 1.0, t / POP_RISE))
		return lerpf(DigitDB.pop_peak(), 1.0, smoothstep(0.0, 1.0, (t - POP_RISE) / (1.0 - POP_RISE)))

	## 弹一下还剩多久(秒; 没在弹是 0)
	func pop_left() -> float:
		return _pop_left

	## 数字是不是用数字字库的图画(这一套配了图; 没配退回字体画)
	func _number_art() -> bool:
		return DigitDB.drawable(count_text(), DigitDB.COMBO)

	## 数字 / 单位是不是用的数字字库的图(测试读)
	func number_is_art() -> bool:
		return _number_art()

	func unit_is_art() -> bool:
		return DigitDB.unit_image() != null

	## 数字的高: 用图画是 DigitDB.height(combo), 字体画是字号 x DIGIT_HEIGHT(数字看着的高); 面板的内容就是这么高, 单位的底边对在数字的底边上
	func _number_height() -> float:
		return DigitDB.height(DigitDB.COMBO) if _number_art() else NUMBER_SIZE * DIGIT_HEIGHT

	## 数字这一段多宽 / 单位这一段多宽
	func _number_width() -> float:
		if _number_art():
			return DigitDB.width(count_text(), DigitDB.COMBO, DigitDB.height(DigitDB.COMBO))
		return UiKit.font().get_string_size(count_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE).x

	func _unit_width() -> float:
		var tex := DigitDB.unit_image()
		if tex != null:
			return float(tex.get_width()) * DigitDB.unit_height() / float(maxi(tex.get_height(), 1))
		return UiKit.font().get_string_size(unit_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_SIZE).x

	## 内容的底边(上留白 + 数字的高): 数字坐在它上面, 单位的底边也对在它上面; 单位从数字的右沿 + GAP 起画
	func _baseline() -> Vector2:
		return Vector2(_style.content_margin_left, _style.content_margin_top + _number_height())

	func _draw() -> void:
		if not has_combo() or _style == null:
			return
		# 弹一下: 整块(底板 + 数字 + 单位)绕着右边的中点缩放
		var k := pop_scale()
		var pivot := Vector2(size.x, size.y * 0.5)
		draw_set_transform(pivot * (1.0 - k), 0.0, Vector2(k, k))
		draw_style_box(_style, Rect2(Vector2.ZERO, size))
		var font := UiKit.font()
		var baseline := _baseline()
		var edge := Color(0, 0, 0, 0.9)
		var unit_at := baseline + Vector2(_number_width() + GAP, 0.0)
		var unit_tex := DigitDB.unit_image()
		if unit_tex != null:
			var unit_h := DigitDB.unit_height()
			draw_texture_rect(unit_tex, Rect2(unit_at.x, baseline.y - unit_h, _unit_width(), unit_h), false)
		else:
			draw_string_outline(font, unit_at, unit_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_SIZE, UNIT_OUTLINE, edge)
			draw_string(font, unit_at, unit_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_SIZE, UiKit.KEY)
		# 数字: 数字字库的图(从左留白起、底边对在内容的底边上); 没配图退回白字黑边
		var art_h := DigitDB.height(DigitDB.COMBO)
		if not DigitDB.draw(self, count_text(), DigitDB.COMBO, art_h, Vector2(baseline.x, baseline.y - art_h * 0.5), 1, 1.0):
			draw_string_outline(font, baseline, count_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE, OUTLINE, edge)
			draw_string(font, baseline, count_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE, NUMBER_COLOR)


## 施法条(和 DNF 顶上的"某某 正在施放 某技能"一样, 任务 70): 人物在读条、或者这个房间里有精英 / Boss 的怪在读条时挂在屏幕上方——
## 上面一行: 名字(人物蓝 / 精英绿 / Boss 橙)、is casting、技能名, 整行居中; 下面是读条的进度(填充是名字的颜色)。
## 一次只跟一条(谁优先见 HUD._casting_now)。读条被打断的那一条留一会儿(见 HUD._update_cast_bar): 字换成 Cast interrupted(红字)、条换成灰的、停在断的那一刻。
## 读条期间霸体的(打不断)进度条外描一圈霸体的黄。文字和条都是画的, 画的时候才翻译: 换了语言 I18n 让它重画。不接鼠标。
## 显示不显示、摆在哪儿都由 HUD 每帧定(HUD._update_cast_bar)
class CastBar extends Control:
	const WIDTH := 400.0
	## 上面文字那一行多高 / 进度条多高; 字和条离面板的边多远
	const TEXT_ROW := 20.0
	const BAR_HEIGHT := 10.0
	const PAD := 12.0
	const TEXT_SIZE := 14
	## 名字 / 中间那一句 / 技能名之间隔多宽
	const GAP := 8.0
	## 被打断的那一条的条换成这个灰
	const BROKEN_COLOR := Color("9aa3b8")

	static var _style: StyleBox = null

	## 现在跟着的(在读条的那一个, 或者读条刚被打断的那一个); null = 收起来
	var caster: Entity = null
	## 读条的叫什么(已翻译)、它在条上的颜色、放的这一招叫什么(已翻译; 被打断的那一条不带技能名)
	var name_text := ""
	var color := Color.WHITE
	var skill := ""
	## 读了几成: 0.0 ~ 1.0(被打断的那一条停在断的那一刻)
	var progress := 0.0
	## 读条期间是不是霸体(打不断): 进度条外描一圈霸体的黄
	var armored := false
	## 这一条是不是"被打断了"的报信
	var broken := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(WIDTH, UiKit.PANEL_TOP + TEXT_ROW + 4.0 + BAR_HEIGHT + UiKit.PANEL_BOTTOM)
		visible = false

	## 跟着 p_caster 的读条: p_name 是它叫什么(已翻译)、p_color 它的颜色、p_skill 这一招叫什么(已翻译)、p_progress 读了几成、p_armored 读条期间霸体
	func show_cast(p_caster: Entity, p_name: String, p_color: Color, p_skill: String, p_progress: float, p_armored: bool) -> void:
		caster = p_caster
		name_text = p_name
		color = p_color
		skill = p_skill
		progress = clampf(p_progress, 0.0, 1.0)
		armored = p_armored
		broken = false
		visible = true
		queue_redraw()

	## 被打断的那一条: 名字还是它, 中间那一句换成 Cast interrupted, 条停在 progress 这里、换成灰的(见 BROKEN_COLOR)
	func show_broken(p_caster: Entity, p_name: String, p_color: Color) -> void:
		caster = p_caster
		name_text = p_name
		color = p_color
		broken = true
		visible = true
		queue_redraw()

	## 收起来
	func hide_cast() -> void:
		caster = null
		visible = false

	## 中间那一句(已翻译): 读条的时候是 is casting, 被打断的那一条是 Cast interrupted
	func phrase() -> String:
		return I18n.t("Cast interrupted") if broken else I18n.t("is casting")

	## 这一行画出来的字(已翻译): "名字  is casting  技能名" / "名字  Cast interrupted"(技能没起名字的只有前两段)。收起来的时候是空串
	func text() -> String:
		if caster == null:
			return ""
		if broken or skill == "":
			return "%s  %s" % [name_text, phrase()]
		return "%s  %s  %s" % [name_text, phrase(), skill]

	func _draw() -> void:
		if _style == null:
			_style = UiKit.panel_style()
		draw_style_box(_style, Rect2(Vector2.ZERO, size))
		if caster == null:
			return
		var font := UiKit.font()
		var parts: Array = [[name_text, color], [phrase(), UiKit.BAD if broken else UiKit.HINT]]
		if not broken and skill != "":
			parts.append([skill, MonsterTag.WHITE])
		var widths: Array[float] = []
		var total := GAP * float(parts.size() - 1)
		for part: Array in parts:
			widths.append(font.get_string_size(part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x)
			total += widths[widths.size() - 1]
		# 整行居中; 基线: 14 号字的大写高约 10 像素, 让它在 20 像素高的那一行里上下居中
		var x := (size.x - total) * 0.5
		for i in parts.size():
			_text(font, Vector2(x, UiKit.PANEL_TOP + 15.0), parts[i][0], parts[i][1])
			x += widths[i] + GAP
		var r := Rect2(PAD, UiKit.PANEL_TOP + TEXT_ROW + 4.0, size.x - PAD * 2.0, BAR_HEIGHT)
		draw_rect(r, Color(0.10, 0.11, 0.16, 0.95))
		if progress > 0.0:
			var fill := Rect2(r.position + Vector2(1.0, 1.0), Vector2(maxf((r.size.x - 2.0) * progress, 2.0), r.size.y - 2.0))
			draw_rect(fill, BROKEN_COLOR if broken else color)
		if armored:
			draw_rect(r.grow(-0.5), Entity.ARMOR_COLOR, false, 1.0)

	## 带黑边的一行字
	func _text(font: Font, at: Vector2, text: String, color: Color) -> void:
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, 3, Color(0, 0, 0, 0.9))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, color)
