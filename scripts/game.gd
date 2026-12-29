class_name Game
extends Node2D
## 城镇可进入 TrainingGround。练习不记冒险进度，保存只认进场前的正式角色，回城按快照复原。
## 通关后可以从结算面板收取当前首领房的实际掉落实例，排除玩家丢弃物及已收取的物品。定向奖励之后优先收取首领专属散件。
## 游戏流程: 城镇 <-> 地牢, 以及在大地图上选地牢 / 难度。
## 玩家、镜头和当前所在的地点都挂在本节点下面; 切换地点时黑屏, 把旧的地点整个换掉。
##
##   城镇(PlaceMap): 安全区, 由几个街区组成。走到场地的边缘换到相邻的街区(PlaceMap 自己管);
##                   按 N, 或者走进后墙脚下通向某个大陆的门, 打开大地图(WorldMapUI: 世界地图 / 各个大陆的大陆地图)。
##                   走到开店的 NPC 旁边按 X 打开商店(ShopUI), 走到有任务的 NPC 旁边按 X 打开任务窗口(QuestUI):
##                   两个都不锁人物, 走出那个 NPC 的范围自动关
##   大地图:            世界地图 -> 大陆地图 -> 选地牢 -> 选难度 -> 进地牢。窗口开着的时候人物不能动(见 world_map_open)。
##                   城镇里随时能开(N / 走进某扇门); 地牢里要通关之后(结算画面上的"选择地下城", 或者按 N)
##   地牢(Dungeon):  规则见 dungeon.gd。通关时弹出结算画面(这一趟的经验 / 战利品 / 用时, 见 RunLog 和 ClearUI),
##                   三个去向: R 再打一次(新的布局, 同一个难度) / 选择地下城 / B 回城; 任何时候按 B 回城。
##                   奇遇房里的事件(和 DNF 的歇脚点 / 宝箱一样, 见 EventDB): 商人按 X 开商店(同城镇的店员), 治疗 / 赌一把按 X 用一次
##                   (规则在 RoomEvent, 这里只分发, 见 _on_interact_requested); 宝箱是打的, 不经这里
##
## 难度(和 DNF 一样): 第一档总能进, 第 i 档要这个地牢在第 i-1 档通关过才解锁(见 is_unlocked)。
## 通关记录 cleared[地牢 id] = 已经连续通关到第几档, 按这一次进的难度记(见 _on_dungeon_cleared)。
##
## 区域 / 地牢的解锁(和 DNF 一样, 配置里的 unlock, 见 GameData.UnlockDef): 到了等级、通关了前面的地牢才开。
## 开没开由人物的等级和通关记录现算(所以不用存): 问 area_unlocked / dungeon_unlocked, 还差什么问 unlock_state;
## 锁着的地牢 enter_dungeon 不进。人物升级 / 通关 / 交了任务之后原本锁着的开了, 发 unlocks_announced(见 _announce_unlocks)
##
## 地牢配置 room_rewards 时只在有敌人的房间首次清空时给经验，首领房在结算界面打开前到账。
## 任务和成就(和 DNF 一样): 人物身上的任务日志 Player.quests(QuestLog)只管规则和状态, 这里把事件记进去(见 _bind_quests):
## 怪死了 / 可破坏物碎了(BattleSpace)、通关了、捡了东西、和 NPC 说了话; 物品栏变了让它再看一遍(collect 的目标 / auto 的任务 / 成就)。
## 和 NPC 说话: 它有任务上的事就发 npc_talk_requested(界面开任务窗口), 不然是店员就开商店。
## NPC 头顶的任务记号、能不能说话每帧刷一遍(_update_npc_marks)。
##
## 存档(和 DNF 一样进度一直在, 关了游戏再开还接着上次玩; DNF 是记在服务器上): 开局有存档就读, 没有就新建人物并存一份;
## 之后人物的等级 / 经验 / 技能 / 物品栏 / 金币、通关记录任何一样改了, 这一帧的末尾写一次盘(见 _touch_save / save_game)。
## 文件的格式在 SaveDB; 人物的那一段由 Player.to_save 拼。读了档的人站在城镇里, HP / MP 回满; 地牢里走到哪儿不存。
## HP / MP 什么时候回满(和 DNF 一样): 升级、通关(见 _on_dungeon_cleared)、复活、读档; 进地牢 / 回城 / 换街区带着当前的走。
## 技能冷却只有通关那一下重置(和 DNF 一样, 同在 _on_dungeon_cleared); 换房间 / 回城 / 进地牢 / 没通关就重打 / 复活都带着走。
## 选人界面(TitleScreen, 项目的入口场景)只是这个场景的前脸: 进游戏 = 换到这个场景。
##
## 系统菜单(和 DNF 一样按 Esc): 没有别的窗口要这一下 Esc 的时候这里说开(open_system_menu, 界面 SystemUI 接 system_menu_requested),
## 里面是选项 / 返回角色选择(return_to_title: 先存盘再换回选人界面)/ 退出游戏(quit_game: 先存盘再退出)。
## 开着的时候 menu_open: 人物锁输入, 别的按键 SystemUI 截住了(它排在场景树的最后, 最先收到)
##
## 切换地点(渐隐 -> 换地点 -> 渐显)期间 transitioning = true: 玩家输入锁定, 门不再触发。
## 开局在城镇, 画面从全黑渐显。

signal place_changed(place: Node)
signal transition_started
signal transition_finished
signal gear_sorted(message: String)
## 要打开大地图了(走进了某扇门 / 按了 N / 结算画面上的"选择地下城"): area_id 不为空时打开后放大到那个大陆的大陆地图并选中它。界面(WorldMapUI)接上它
signal world_map_requested(area_id: String)
## 通关了一个地牢, 并且由此解锁了下一档难度(飘字用)
signal difficulty_unlocked(dungeon: GameData.DungeonDef, difficulty: GameData.DifficultyDef)
## 人物升级 / 通关之后, 原先锁着的区域 / 地牢开了(飘字用): 参数是这一回新开的区域和地牢, 各按配置里的顺序(见 _announce_unlocks)。
## 区域第一次开报区域; 区域早就开着、里面的地牢到这时候才开的报地牢
signal unlocks_announced(areas: Array[GameData.AreaDef], dungeons: Array[GameData.DungeonDef])
## 进了一个地牢(或者它原地重新 build 了 = 新的一趟): 这一趟的记录换成了新的一份; 离开地牢时是 null。
## 结算画面(ClearUI)听着它收起来
signal run_changed(run: RunLog)
## 通关了一个真的打过的地牢(Boss 房里刷过怪): run 是这一趟的记录, 结算画面拿出来显示。
## 和 Dungeon.dungeon_cleared 的区别: 那个每次清空 Boss 房都发, 一进来就通关的地牢(只有一个房间的测试布局)也算
signal dungeon_results(run: RunLog)
## 只有回城自动整理完成才允许结算页重新索引本趟装备。
signal loot_returned
## 人物在店员旁边按了 X(或者测试 / 截图直接调 open_shop): 要打开 id 这家商店了。界面(ShopUI)接上它打开窗口
signal shop_requested(id: String)
## 商店关了: 界面自己关的(Esc / 点了关闭), 或者是这里关的(走出店员的范围 / 换地点 / 开大地图)
signal shop_closed
## 人物在有任务的 NPC 旁边按了 X(或者测试 / 截图直接调 open_dialog): 要打开任务窗口了。界面(QuestUI)接上它
signal npc_talk_requested(npc: Prop)
## 人物在奇遇房的事件旁边按了 X(治疗 / 赌一把): 用了一次, result 是实际发生了的(RoomEvent.use, 飘字用, 见 main.gd);
## 没用成的也发, result 里是原因。商人开商店走 shop_requested, 不发它
signal event_used(event: RoomEvent, result: Dictionary)
## 任务窗口关了: 界面自己关的(Esc / 点了关闭 / 接完没别的了), 或者是这里关的(走出那个 NPC 的范围 / 换地点 / 开大地图)
signal dialog_closed
## 要打开系统菜单了(Esc 没有别的窗口要): 界面(SystemUI)接上它打开
signal system_menu_requested
## 选了返回角色选择(return_to_title) / 退出游戏(quit_game): 存盘之后发, leaves 为 true 时接着换场景 / 退出
signal returning_to_title
signal quitting

## 黑屏渐隐 / 渐显的时间(秒)
@export_range(0.0, 2.0, 0.01, "suffix:s") var fade_time := 0.25
## 全黑的时候停留多久, 给人看清要去的地方
@export_range(0.0, 3.0, 0.01, "suffix:s") var fade_hold := 0.45

## 开着商店 / 任务窗口的时候人物离那个 NPC 多远(横向 / 纵深, 像素)还算在说话: 走出去了窗口自动关。能说话的范围是 Prop.TALK_RANGE
const SHOP_RANGE := Vector2(549.0, 320.0)

## 开发模式: 命令行带 -- --dev 才开(godot --path . -- --dev)。只在开发时才有的东西靠它——现在只有左上角的说明面板(HUD):
## 真正玩的时候(不带这个参数)没有。测试 / 截图脚本是开发, 自己直接改成 true
static var dev_mode := dev_mode_from(OS.get_cmdline_user_args())

## 命令行的用户参数(-- 之后的那一些)里带 --dev = 开发模式(写成一个函数是为了测试能对着几组参数考)
static func dev_mode_from(args: PackedStringArray) -> bool:
	return args.has("--dev")

@export var map_scene: PackedScene
@export var dungeon_scene: PackedScene

@onready var camera: CameraRig = $Camera
@onready var player: Player = $Player

## 当前所在的地点: PlaceMap(城镇)或 Dungeon
var place: Node = null
## 最近一次进的地牢所属的区域。回城时, 玩家站在城镇里通往这个区域的那扇门前
var area: GameData.AreaDef = null
## 正在(或最近一次)挑战的地牢
var current_dungeon: GameData.DungeonDef = null
## 通关记录: 地牢 id -> 已经连续通关到第几档(0 = 没通关过, 1 = 通关了第一档 ...)
var cleared: Dictionary = {}
## 这一趟地牢的记录(经验 / 战利品 / 用时), 通关结算画面用; 不在地牢里是 null。
## 进地牢 / 地牢原地重新 build 的时候换新的一份(见 _start_run)
var run: RunLog = null
## 通关实物清单仅在本次游戏内保留到下一次出发，进训练场会重建角色，也须清空。
var _last_clear: RunLog
## 评价只保留当前地牢或训练轮次，不入档。
var judge := CombatJudge.new()
## 只有有战斗的首领房通关写入，本轮的战利品变化和训练成绩都不回写。
var records := PersonalRecords.new()
var goals := GearGoals.new()
## 开着的商店(ShopDB 里的那一家); null = 没开商店。窗口本身在 ShopUI 里, 它接 shop_requested / shop_closed
var shop: ShopDB.Shop = null
## 任务窗口正开着和哪个 NPC 说话(有 npc 的 NPC 摆设); null = 没开。窗口本身在 QuestUI 里, 它接 npc_talk_requested / dialog_closed
var dialog_npc: Prop = null
var transitioning := false
## 当前导航只保留在这次游戏里。选择未接或未追踪的委托仅作预览，不修改日志或挤占追踪栏。
signal guide_changed
var guide: QuestRoute
var locating := false
var _focus_quest := ""
var _focus_tracked := false
var _focus_offer := false

## 世界地图窗口开着: 人物不能动。城镇里随时能开, 地牢里要通关之后; 都要没在切换地点 / 换街区 / 换房间(见 can_open_world_map)
var world_map_open := false:
	set(value):
		world_map_open = value
		player.input_locked = value or transitioning
## 系统菜单开着(界面 SystemUI 开 / 关它): 人物不能动, 按键被 SystemUI 截住。别的窗口不用关, 开在它后面
var menu_open := false:
	set(value):
		menu_open = value
		player.input_locked = value or transitioning
## 返回角色选择 / 退出游戏时真的换场景 / 退出: 测试里设成 false, 只收 returning_to_title / quitting
var leaves := true

var _fade: ColorRect
var _fade_title: Label
var _fade_sub: Label
## 开着的商店是哪个 NPC 开的(城镇里是摆设 Prop, 地牢的奇遇房里是商人 RoomEvent): 人物走出它的范围商店就关(见 _near_keeper)
var _shop_keeper: Node2D = null
## 这个人物是什么时候建的(Unix 秒, 存档里带着)
var _created := 0
## 进度改了、还没写盘: 这一帧的末尾写一次(_process)
var _save_dirty := false
## 上一次算的时候开着的地牢 / 区域(地牢 id -> 它的定义)。人物升级 / 通关之后重算一遍, 新开的就是要报的(见 _announce_unlocks)
var _open_dungeons: Dictionary = {}
var _open_areas: Dictionary = {}

func _ready() -> void:
	camera.make_current()
	player.died.connect(_on_player_died)
	player.exp_gained.connect(_on_exp_gained)
	player.loot_picked.connect(_on_loot_picked)
	player.gear_looted.connect(_on_gear_looted)
	player.gold_picked.connect(_on_gold_picked)
	player.talk_requested.connect(_on_talk_requested)
	player.interact_requested.connect(_on_interact_requested)
	player.skill_cast.connect(_on_skill_cast_camera)
	_build_fade()
	_load_progress()
	_bind_quests()
	place_changed.connect(_update_music)
	# 开局在城镇: 画面从全黑渐显。不等待: 渐显完成之前 transitioning 一直是 true
	var def := TownDB.start_town()
	_swap(_make_map(def, def.layout.start_cell), _town_spawn)
	_fade_to(0.0, I18n.t(def.display_name), I18n.t("TOWN"))

func _process(_delta: float) -> void:
	if _save_dirty:
		save_game()

## 关窗口: 还有没写的先写
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _save_dirty:
		save_game()

func _physics_process(_delta: float) -> void:
	judge.advance(_delta)
	# 系统菜单开着人物就一直锁着: 换地点 / 换房间的流程收尾时会把输入解开(比如开着菜单挨了一下、被击退进门洞), 这里每帧再锁上
	if menu_open and not player.input_locked:
		player.input_locked = true
	# NPC 头顶的任务记号 / 能不能说话: 切换地点的时候也要刷(新地点的 NPC 一进来就该带着记号)
	_update_npc_marks()
	# 大地图开着 / 正在换地点的时候什么都不查: 商店和任务窗口在开大地图 / 换地点的时候已经关了; 下面的门也不查——
	# 关掉大地图之后人物还站在门洞里, 不能马上又触发一次
	if transitioning or world_map_open:
		return
	# 开着商店: 人物走出开店的那位的范围就关(它没了也算——地牢里换了房间, 旧房间里的商人跟着房间没了)。城镇和地牢里都查
	if shop != null and not _near_keeper():
		close_shop()
	# 开着任务窗口: 一样(任务窗口只有城镇里有)
	if dialog_npc != null and not _near(dialog_npc):
		close_dialog()
	if not (place is PlaceMap):
		return   # 下面的门只有城镇里有
	# 走进一扇门 -> 打开世界地图, 选中它通向的区域(场地边缘上的出口由 PlaceMap 自己处理)
	for portal in (place as PlaceMap).current.portals:
		if portal.player_entering(player):
			_use_portal(portal)
			return

func _unhandled_input(event: InputEvent) -> void:
	# 这一下 Esc 前面的界面都不要(大地图 / 商店 / 物品栏 / 技能 / 人物 / 结算画面开着的话, 轮不到这里): 没有窗口开着 -> 开系统菜单。
	# 系统菜单自己开着的时候按键到不了这里(SystemUI 截住了)
	if event.is_action_pressed("ui_cancel"):
		open_system_menu()
	if place is TrainingGround and not transitioning and not menu_open:
		if event.is_action_pressed("reset"):
			(place as TrainingGround).restart()
		elif event.is_action_pressed("back_to_town"):
			enter_town()
		return
	if transitioning or world_map_open or not (place is Dungeon):
		return   # 练习已处理，这里是地牢重试和回城; 大地图开着的时候按键都被 WorldMapUI 截住了
	if (place as Dungeon).transitioning:
		return   # 正在切换房间
	if event.is_action_pressed("reset") and current_dungeon != null:
		retry_dungeon()
	elif event.is_action_pressed("back_to_town"):
		enter_town()

# ---------------------------------------------------------------- 去哪里
## 回到城镇。从地牢回来时站在城镇里通往最近一次进的区域的那扇门前(那扇门所在的街区);
## 没有当前区域(刚开局)时站在城镇开局的街区。
func enter_town() -> void:
	var def := TownDB.start_town()
	_go(_make_map.bind(def, _town_arrival_cell(def)), _town_spawn, I18n.t(def.display_name), I18n.t("TOWN"))

## 训练场从城内进入，战斗中不能借此重置人物。入场前落盘，场内的临时变动不触碰存档。
func enter_training() -> bool:
	if not place is PlaceMap or not can_open_shop() or menu_open or shop != null or dialog_npc != null or TrainingDB.config().is_empty():
		return false
	if _save_dirty and not save_game():
		_save_dirty = true
		return false
	_go(_make_training, Callable(), I18n.t("Training Hall"), I18n.t("Practice changes are reverted on exit."))
	return true

func _make_training() -> TrainingGround:
	var hall := TrainingGround.new()
	hall.origin = progress().duplicate(true)
	return hall

## 开始一个地牢。layout = null 时普通温室首访按 opening 编排，其余按地牢定义随机生成布局; difficulty = null 时不按难度加强怪物
## (从大地图进来的一定带着难度; 不传的只有测试 / 截图)。之后回城时站在城镇里通往它所属区域的那扇门前。
## 区域 / 地牢还锁着(等级不够 / 要通关的地牢还没通关)时不进, 返回 false; 测试 / 截图自己拼的、不在配置里的地牢没有条件。返回进没进成
func enter_dungeon(def: GameData.DungeonDef, layout: DungeonLayout = null, difficulty: GameData.DifficultyDef = null) -> bool:
	if transitioning or place is TrainingGround:
		return false   # 上一次切换还没结束
	if not dungeon_unlocked(def):
		return false   # 锁着的地牢: 大地图上进不去, 直接调它也不进
	var owner := WorldDB.area_of(def.id)
	if owner != null:
		area = owner
	_go(_make_dungeon.bind(def, layout, difficulty), Callable(), I18n.t(def.display_name), I18n.f("DUNGEON  ·  %s", [def.describe(difficulty)]))
	return true

## 再挑战一次当前的地牢: 新的布局, 同一个难度
func retry_dungeon() -> void:
	var d := place as Dungeon
	if d != null and d.def != null:
		enter_dungeon(d.def, null, d.difficulty)

## 走进了一扇门: 打开世界地图, 选中它通向的区域
func _use_portal(portal: Portal) -> void:
	if WorldDB.area(portal.target_id) == null:
		push_warning("WorldDB 里没有区域 %s" % portal.target_id)
		return
	open_world_map(portal.target_id)

## 追踪项默认按任务表排序。手动查看的委托优先，到接取、取消追踪、交付或放弃时重新取有效的下一站。
func refresh_guide() -> void:
	if place is TrainingGround:
		guide = null
		return
	var log := player.quests
	var ids := log.tracked()
	guide = null
	var tracked := ids.has(_focus_quest)
	var same_status := _focus_offer == (not log.active.has(_focus_quest))
	if _focus_quest != "" and same_status and (tracked or not _focus_tracked):
		guide = QuestRoute.resolve(self, _focus_quest)
		_focus_tracked = tracked
	if guide == null:
		_focus_quest = ""
		for id in ids:
			guide = QuestRoute.resolve(self, id)
			if guide != null:
				break
	guide_changed.emit()

func clear_preview() -> void:
	_focus_quest = ""
	refresh_guide()

## 仍由世界地图检查能否打开，地图里仍要自己选难度、点进入。游戏进度与存档不受定位影响。
func open_quest_map(id: String) -> bool:
	if menu_open or not can_open_world_map() or QuestRoute.resolve(self, id) == null:
		return false
	_focus_quest = id
	_focus_tracked = player.quests.tracked().has(id)
	_focus_offer = not player.quests.active.has(id)
	refresh_guide()
	locating = true
	var opened := open_world_map()
	locating = false
	return opened

# ---------------------------------------------------------------- 世界地图
## 大地图能不能开: 城镇里随时能开; 地牢里要通关之后(和 DNF 通关后能直接选下一个地牢一样: 结算画面上的"选择地下城",
## 或者按 N), 没通关不选地牢。都要没在切换地点 / 换街区 / 换房间, 人物正由玩家控制着的时候
func can_open_world_map() -> bool:
	if transitioning or world_map_open or player.input_locked:
		return false
	if place is PlaceMap:
		return true
	return place is Dungeon and (place as Dungeon).is_cleared()

## 打开大地图(area_id 不为空 = 打开后选中那个区域), 人物停下。返回开没开成。
## 窗口本身在 WorldMapUI 里, 它接 world_map_requested
func open_world_map(area_id := "") -> bool:
	if not can_open_world_map():
		return false
	close_shop()
	close_dialog()
	world_map_open = true
	world_map_requested.emit(area_id)
	return true

## 关掉大地图, 人物恢复控制
func close_world_map() -> void:
	world_map_open = false

# ---------------------------------------------------------------- 商店 / 奇遇房的事件
## 商店(城镇的店员 / 地牢奇遇房里的商人)和别的奇遇房事件现在能不能用: 在城镇或地牢里, 人物正由玩家控制着(没在切换地点 / 换房间、
## 大地图没开着), 活着
func can_open_shop() -> bool:
	return not transitioning and not world_map_open and (place is PlaceMap or place is Dungeon) and not player.input_locked and not player.is_dead()

## 打开 id 这家商店(keeper = 开它的 NPC, 不传就在当前的街区里找): 发 shop_requested, 窗口由 ShopUI 开。
## keeper 是城镇里的摆设(Prop)或者地牢奇遇房里的商人(RoomEvent): 人物走出它的范围商店就关。
## 开不了(不在城里 / 地牢里、没有这家商店、地牢里没说是谁开的)、或者这家商店已经开着时什么都不做, 返回 false
func open_shop(id: String, keeper: Node2D = null) -> bool:
	if not can_open_shop() or ShopDB.shop(id) == null:
		return false
	if shop != null and shop.id == id:
		return false
	if keeper == null and place is PlaceMap:
		for node in (place as PlaceMap).current.world.get_children():
			var npc := node as Prop
			if npc != null and npc.is_keeper() and npc.shop == id:
				keeper = npc
				break
	if keeper == null and place is Dungeon:
		return false   # 地牢里的商店只有奇遇房里的商人能开: 它调的时候把自己当 keeper 传进来, 没有它就不知道人物走出范围没有
	shop = ShopDB.shop(id)
	_shop_keeper = keeper
	shop_requested.emit(id)
	return true

## 关掉商店(界面自己关的, 或者这里关的: 走出店员的范围 / 换地点 / 开大地图)。没开着就什么都不做
func close_shop() -> void:
	if shop == null:
		return
	shop = null
	_shop_keeper = null
	shop_closed.emit()

## 人物还在不在开店的那位(NPC / 地牢里的商人)的范围里(SHOP_RANGE)。它没了(换了街区 / 房间 / 地点)也算不在
func _near_keeper() -> bool:
	return is_instance_valid(_shop_keeper) and _near(_shop_keeper)   # 它可能已经随房间释放了: 释放了的不能传给带类型的参数

## 人物还在不在 who(城镇的 NPC / 地牢里的商人)的范围里(SHOP_RANGE)。它没了(换了街区 / 房间 / 地点)也算不在
func _near(who: Node2D) -> bool:
	return is_instance_valid(who) and who.is_inside_tree() \
		and absf(who.global_position.x - player.global_position.x) <= SHOP_RANGE.x \
		and absf(who.global_position.y - player.global_position.y) <= SHOP_RANGE.y

## 人物在 NPC 旁边按了 X(或者测试 / 截图直接调): 找人说话的任务目标记一笔; 这个 NPC 有任务上的事就开任务窗口,
## 不然它是店员就开商店。开不了(切换地点中 / 大地图开着 / 不在城里 / 人物没被玩家控制着)什么都不做
func _on_talk_requested(npc: Prop) -> void:
	if not can_open_shop() or npc == null:
		return
	if npc.npc != "":
		player.quests.note("talk:" + npc.npc, 1, player)
	if npc.npc != "" and player.quests.has_business(npc.npc, player):
		dialog_npc = npc
		npc_talk_requested.emit(npc)
	else:
		open_shop(npc.shop, npc)

## 测试 / 截图直接打开和 npc 的任务窗口(同人物按 X)
func open_dialog(npc: Prop) -> void:
	_on_talk_requested(npc)

## 关掉任务窗口(界面自己关的, 或者这里关的: 走出那个 NPC 的范围 / 换地点 / 开大地图)。没开着就什么都不做
func close_dialog() -> void:
	if dialog_npc == null:
		return
	dialog_npc = null
	dialog_closed.emit()

## 人物在奇遇房的事件旁边按了 X(见 Player.interact_requested): 商人开它的商店(同城镇的店员), 别的(治疗 / 赌一把)用一次——
## RoomEvent.use 自己判做不做得成, 做不成什么都不改; 成了 / 没成都发 event_used(没成的带着原因, 飘字用)。
## 开不了(切换地点 / 换房间中 / 大地图开着 / 不在城里也不在地牢里 / 人物没被玩家控制着)什么都不做
func _on_interact_requested(event: RoomEvent) -> void:
	if not can_open_shop() or event == null:
		return
	if event.def.kind == EventDef.Kind.MERCHANT:
		open_shop(event.def.shop, event)
		return
	event_used.emit(event, event.use(player))

# ---------------------------------------------------------------- 镜头的特写(任务 120, 规则在 CameraRig)
## 人物放了一个必杀技(技能表里 camera: "closeup" 的, 见 SkillDef.camera): 镜头推近看他, 停到这个技能放完
func _on_skill_cast_camera(def: SkillDef, _rank: int, _healed: int) -> void:
	if def.camera == SkillDef.CAMERA_CLOSEUP:
		camera.closeup(player.skill_length(def))

## 人物这一边(人物 / 他的召唤物)的一下把精英 / Boss 打死了(take_hit 之后才发 hit_landed, 这时候它已经死了): 镜头慢动作 + 推过去。
## 普通怪死了(小弟 / 召唤物也是普通rank, 只有房间刷出来的才有精英 / Boss)、怪打死的人物、持续伤害磨死的(没有这一下)都不算
func _on_hit_landed_camera(attacker: Entity, target: Entity, _hitbox: Hitbox, _damage: int) -> void:
	if attacker == null or target == null or attacker.team != Entity.Team.PLAYER or not (target is Monster):
		return
	var m := target as Monster
	if not m.is_dead() or m.rank < Monster.Rank.ELITE:
		return
	camera.kill_shot(player.global_position, m.global_position)

# ---------------------------------------------------------------- 任务 / 成就
## 把任务日志接上事件: 怪死了 / 可破坏物碎了(BattleSpace)、捡了东西、物品栏变了、任务日志里有改动(要存盘)、交了任务(解锁条件里有"完成某任务")。
## 读在 _load_progress 之后: 读档本身不算改动, 读档带进来的东西不让它现在就交任务 / 达成成就(那一步也不报)
func _bind_quests() -> void:
	var battle := get_tree().get_first_node_in_group("battle_space") as BattleSpace
	if battle != null:
		judge.bind(player,battle)
		battle.entity_died.connect(_on_entity_died)
		battle.breakable_broken.connect(_on_quest_breakable_broken)
		battle.hit_landed.connect(_on_hit_landed_camera)
	player.item_picked.connect(_on_item_picked)
	player.inventory.changed.connect(_on_inventory_changed)
	player.quests.changed.connect(_touch_save)
	if not dev_mode:
		player.quests.changed.connect(refresh_guide)
		player.inventory.changed.connect(refresh_guide)
		place_changed.connect(func(_place: Node) -> void: refresh_guide())
		player.leveled_up.connect(func(_to: int, _gain: int, _sp: int) -> void: refresh_guide())
	player.quests.quest_completed.connect(_on_quest_completed)
	player.quests.check(player)

## 一个实体死了: 怪物(不是召唤物)记三笔——任意怪、这一种、这一种身份。和经验的算法一样, 不管是谁打的都算人物的
## (怪死的时候经验也是给人物的, 见 Monster._drop_rewards)
func _on_entity_died(entity: Entity) -> void:
	if place is TrainingGround:
		return
	if entity is Monster and not (entity is Summon):
		var m := entity as Monster
		player.quests.note_all(["kill:", "kill:" + m.def.id, "kill_rank:" + QuestGoal.RANKS[m.rank]], 1, player)

## 可破坏物碎了: 人物这一边打碎的(召唤物也算)记一笔。怪物主动冲撞或射击不算。保留原先击退和环境连锁的记账。
func _on_quest_breakable_broken(breakable: Breakable, attacker: Entity) -> void:
	if place is TrainingGround:
		return
	if attacker != null and attacker.team != Entity.Team.PLAYER:
		return
	player.quests.note_all(["break:", "break:" + breakable.def.id], 1, player)

## 捡起来了一堆东西(地上捡的 / 买来放进来的不算, 见 Player.item_picked): 记一笔
func _on_item_picked(def: ItemDef, taken: int, _left: int) -> void:
	if place is TrainingGround:
		return
	player.quests.note_all(["loot:", "item:" + def.id], taken, player)

## 物品栏变了: collect 的目标够没够、auto 的任务交不交得成、成就, 让任务日志再看一遍
func _on_inventory_changed() -> void:
	if place is TrainingGround:
		return
	player.quests.check(player)

## 交了一个任务: 解锁条件里有"完成某任务"的区域 / 地牢可能开了
func _on_quest_completed(_id: String, _rewards: Dictionary) -> void:
	_announce_unlocks()

## 城镇里每帧刷一遍这块场地里有 npc 的 NPC: 能不能和它说话(店员, 或者有任务上的事)、头顶的任务记号。
## 别的街区里的 NPC 等人物走过去的第一帧再刷
func _update_npc_marks() -> void:
	var m := place as PlaceMap
	if m == null or m.current == null:
		return
	for npc in m.current.npcs():
		var mark: int = player.quests.npc_mark(npc.npc, player)
		npc.talkable = npc.is_keeper() or mark != QuestLog.Mark.NONE
		npc.quest_mark = mark

# ---------------------------------------------------------------- 系统菜单
## 系统菜单现在能不能开: 人物锁着输入的时候开不了(切换地点 / 换街区 / 换房间、大地图和菜单自己开着的时候人物都锁着; 开着大地图的时候 Esc 也是大地图先收)
func can_open_system_menu() -> bool:
	return not player.input_locked

## 打开系统菜单(Esc 没有别的窗口要): 人物锁输入, 发 system_menu_requested(SystemUI 接上它显示)。开不了返回 false
func open_system_menu() -> bool:
	if not can_open_system_menu():
		return false
	menu_open = true
	system_menu_requested.emit()
	return true

## 关掉系统菜单(SystemUI 关的时候调): 人物恢复控制
func close_system_menu() -> void:
	menu_open = false

## 返回角色选择(系统菜单里选的, 和 DNF 一样): 先把没写的存盘, 再换回选人界面。
## 地牢里走到哪儿、这一趟的记录不存(和退出游戏一样)
func return_to_title() -> void:
	save_game()
	returning_to_title.emit()
	if leaves:
		get_tree().change_scene_to_file(TitleScreen.SCENE)

## 退出游戏(系统菜单里选的): 先把没写的存盘, 再退出
func quit_game() -> void:
	save_game()
	quitting.emit()
	if leaves:
		Sound.quit(get_tree())   # 先把声音停了再退(见 Sound.quit)

# ---------------------------------------------------------------- 难度
## 这个地牢已经连续通关到第几档(0 = 没通关过)
func cleared_rank(dungeon_id: String) -> int:
	return int(cleared.get(dungeon_id, 0))

## 已经通关的最高一档难度; 一次都没通关过返回 null
func highest_cleared(dungeon: GameData.DungeonDef) -> GameData.DifficultyDef:
	return WorldDB.difficulty(cleared_rank(dungeon.id) - 1)

## 难度 difficulty 现在能不能进: 第一档总能进; 第 i 档要这个地牢通关过第 i-1 档(和 DNF 一样)
func is_unlocked(dungeon: GameData.DungeonDef, difficulty: GameData.DifficultyDef) -> bool:
	return difficulty.index <= cleared_rank(dungeon.id)

## 已经解锁的最高一档(大地图打开时默认选它)
func highest_unlocked(dungeon: GameData.DungeonDef) -> GameData.DifficultyDef:
	return WorldDB.difficulty(mini(cleared_rank(dungeon.id), WorldDB.difficulty_count() - 1))

# ---------------------------------------------------------------- 区域 / 地牢的解锁
## 区域 a 现在开没开: 它的解锁条件(到了等级、通关过它要的地牢, 见 GameData.UnlockDef)都满足了
func area_unlocked(a: GameData.AreaDef) -> bool:
	return _meets(a.unlock if a != null else null)

## 地牢 d 现在能不能进: 它所属的区域开着, 并且它自己的解锁条件也满足了。
## 不在配置里的地牢(测试 / 截图自己拼的)没有所属的区域、也没有条件, 总是能进
func dungeon_unlocked(d: GameData.DungeonDef) -> bool:
	return unlock_state(d)["ok"]

## 地牢 d 还差什么才开(大地图上写原因用): {"ok": 现在开没开, "level": 人物还不到的等级(0 = 等级已经够了),
## "missing": 还没通关的那些地牢(GameData.DungeonDef 的列表, 按条件里写的顺序; 空的 = 这一项够了),
## "quests": 还没完成的那些任务(QuestDef 的列表, 按条件里写的顺序; 空的 = 这一项够了)}。
## 等级、要通关的地牢、要完成的任务都是"它所属区域的条件 + 它自己的条件"合起来的: 等级取高的, 其余并起来
func unlock_state(d: GameData.DungeonDef) -> Dictionary:
	var owner := WorldDB.area_of(d.id) if d != null else null
	var need := GameData.UnlockDef.merge(owner.unlock if owner != null else null, d.unlock if d != null else null)
	var level := need.level if need != null else 0
	var missing: Array[GameData.DungeonDef] = []
	var undone: Array[QuestDef] = []
	if need != null:
		for id in need.cleared:
			if cleared_rank(id) <= 0:
				var wants := WorldDB.dungeon(id)
				if wants != null:
					missing.append(wants)
		for id in need.quests:
			if not player.quests.is_done(id):
				var quest := QuestDB.quest(id)
				if quest != null:
					undone.append(quest)
	return {"ok": d != null and player.level >= level and missing.is_empty() and undone.is_empty(), "level": level if player.level < level else 0,
		"missing": missing, "quests": undone}

## 人物现在的等级、通关记录和任务日志满不满足一份解锁条件(没写 = 满足): 到了等级, 要通关的地牢每一个都通关过(任意一档),
## 要完成的任务每一个都完成过
func _meets(u: GameData.UnlockDef) -> bool:
	if u == null:
		return true
	if player.level < u.level:
		return false
	for id in u.cleared:
		if cleared_rank(id) <= 0:
			return false
	for id in u.quests:
		if not player.quests.is_done(id):
			return false
	return true

## 人物升级了: 任务日志再看一遍(到了几级的目标 / 成就看它; 交任务得的经验升的级也走这里), 原先因为等级不够锁着的可能开了
func _on_leveled_up(_to: int, _gained: int, _sp: int) -> void:
	player.quests.check(player)
	_announce_unlocks()

## 重算哪些区域 / 地牢现在开着, 换成新的快照。返回 [这一回新开的区域, 这一回新开的地牢](各按配置里的顺序):
## 区域第一次开的报区域, 它里面跟着一起开的地牢不算; 区域早就开着、里面的地牢到这时候才开的算地牢
func _rescan_unlocks() -> Array:
	var areas_now := {}
	var dungeons_now := {}
	for a in WorldDB.areas():
		if area_unlocked(a):
			areas_now[a.id] = a
		for d in a.dungeons:
			if dungeon_unlocked(d):
				dungeons_now[d.id] = d
	var new_areas: Array[GameData.AreaDef] = []
	var new_dungeons: Array[GameData.DungeonDef] = []
	for id in areas_now:
		if not _open_areas.has(id):
			new_areas.append(areas_now[id])
	for id in dungeons_now:
		var owner := WorldDB.area_of(id)
		if not _open_dungeons.has(id) and _open_areas.has(owner.id):
			new_dungeons.append(dungeons_now[id])
	_open_areas = areas_now
	_open_dungeons = dungeons_now
	return [new_areas, new_dungeons]

## 人物升级 / 通关记录变了之后调: 原先锁着、现在开了的报上去(unlocks_announced)
func _announce_unlocks() -> void:
	var opened := _rescan_unlocks()
	if not (opened[0] as Array).is_empty() or not (opened[1] as Array).is_empty():
		unlocks_announced.emit(opened[0], opened[1])

## 回城时开局的街区: 通往当前区域的那扇门所在的街区; 没有当前区域(刚开局)时是城镇开局的街区
func _town_arrival_cell(def: GameData.MapDef) -> Vector2i:
	if area != null:
		var p := def.place_of_portal(area.id)
		if p != null:
			return p.cell
	return def.layout.start_cell

## 回城时的落点: 通往当前区域的那扇门的前面; 没有当前区域时是所在街区的开局位置
func _town_spawn(m: PlaceMap) -> Vector2:
	if area != null:
		var p := m.def.place_of_portal(area.id)
		if p != null:
			return m.place_at(p.cell).arrival_at_portal(area.id)
	return m.current.spawn_point()

# ---------------------------------------------------------------- 切换地点
## 切换地点的主流程: 渐隐 -> 换地点 -> 渐显。
## build 返回新的地点节点; spawn_at 在新的地点生成之后算出玩家站的位置(地牢的落点由 Dungeon 自己决定, 传空的 Callable)。
func _go(build: Callable, spawn_at: Callable, title: String, sub: String) -> void:
	if transitioning:
		return   # 上一次切换还没结束
	transition_started.emit()
	await _fade_to(1.0, title, sub)
	var from_dungeon := place is Dungeon
	_swap(build.call(), spawn_at)
	await _fade_to(0.0)
	if from_dungeon and place is PlaceMap:
		var message := player.organizer.on_return(self)
		if not message.is_empty():
			gear_sorted.emit(message)
		loot_returned.emit()

## 换地点: 玩家先回到 Game 下面, 旧的地点整个换掉, 再把新的加进来。
func _swap(new_place: Node, spawn_at: Callable) -> void:
	close_shop()   # 店员跟着旧地点一起没了
	close_dialog()   # 给任务的那个 NPC 也一样
	# 玩家可能还在旧地点的某个场地的 World 里
	if player.get_parent() != self:
		player.reparent(self)
	if place is TrainingGround:
		(place as TrainingGround).restore_character()
	if place != null:
		# 旧地点立刻移出场景树(不是只 queue_free): 它里面的节点马上从 BattleSpace 注销,
		# 不会和新地点的节点(屏幕坐标是重叠的)同时留在登记表里
		place.queue_free()
		remove_child(place)
	place = new_place
	add_child(place)
	if place is Dungeon:
		var d := place as Dungeon
		d.room_cleared.connect(_on_room_cleared)
		d.dungeon_cleared.connect(_on_dungeon_cleared)
		# 地牢的背景音乐能按房间挑: 换房间再看一遍
		d.room_entered.connect(_on_room_entered)
		# 它进场景树时已经 build 过一次(那时还没接上 rebuilt): 这一趟的记录现在补上; 之后原地重新 build 由 rebuilt 换新的
		d.rebuilt.connect(_start_run.bind(d))
		_start_run(d)
		current_dungeon = d.def
		if player.is_dead():
			player.reset(d.player_entry)   # 死着换地点(再来一次): 过来时满血复活
	elif place is TrainingGround:
		_end_run()
		_last_clear = null
		(place as TrainingGround).start(self)
	else:
		_end_run()
		var m := place as PlaceMap
		# 城镇的每条街能有自己的背景音乐: 换街区再看一遍
		m.place_changed.connect(_on_town_place_changed)
		if spawn_at.is_valid():
			_place_player(m.current, spawn_at.call(m))
	place_changed.emit(place)

# ---------------------------------------------------------------- 背景音乐(任务 44)
## 现在该放哪首背景音乐(见 Sound.play_music: 还是同一首就不从头放)。城镇 = 这条街自己的 bgm, 没写用城镇的, 再没有用 audio.json 里 town 那一段;
## 地牢 = 这个房间按类型 / 大小挑出来的那首(Room.bgm), 没写用 audio.json 的 dungeon。换地点的时候调(place_changed), 城镇里换街区 / 地牢里换房间再调
func _update_music(_place: Node = null) -> void:
	if place is Dungeon:
		Sound.play_music(dungeon_music(place as Dungeon))
	elif place is PlaceMap:
		var m := place as PlaceMap
		var music: Dictionary = m.current.def.bgm if m.current != null else {}
		if music.is_empty():
			music = m.def.bgm
		if music.is_empty():
			music = AudioDB.bgm("town")
		Sound.play_music(music)

## 一个地牢现在该放的那一段背景音乐(见 _update_music); 测试 / 截图也用它核对
static func dungeon_music(d: Dungeon) -> Dictionary:
	var music: Dictionary = d.room.bgm() if d.room != null else {}
	return music if not music.is_empty() else AudioDB.bgm("dungeon")

func _on_room_entered(_cell: Vector2i, _room: Room) -> void:
	judge.reset_chain()
	_update_music()

func _on_town_place_changed(_cell: Vector2i, _place: Place) -> void:
	_update_music()

## 把玩家挪进场地(参与 Y 排序), 更新它所在的场地, 镜头对准他(画面不出这块场地; 之后 PlaceMap 每帧隔着死区跟着他)
func _place_player(target: Place, pos: Vector2) -> void:
	if player.get_parent() != target.world:
		player.reparent(target.world)
	player.arena = target.arena
	if player.is_dead():
		player.reset(pos)   # 死着换了地点(比如回城): 过来时满血复活
	else:
		player.global_position = pos
		player.velocity = Vector2.ZERO
		player.knockback = Vector2.ZERO
	camera.set_frame(Rect2(target.position, Place.SIZE))
	camera.focus_on(pos)

func _make_map(def: GameData.MapDef, start: Vector2i) -> PlaceMap:
	var m: PlaceMap = map_scene.instantiate()
	m.def = def
	m.start_cell = start
	m.player = player
	m.camera = camera
	return m

func _make_dungeon(def: GameData.DungeonDef, layout: DungeonLayout, difficulty: GameData.DifficultyDef) -> Dungeon:
	var d: Dungeon = dungeon_scene.instantiate()
	d.player = player
	d.camera = camera
	d.def = def
	d.difficulty = difficulty
	if layout == null and FirstChapter.use_opening(self, def, difficulty):
		layout = FirstChapter.greenhouse(def)
	d.initial_layout = layout
	d.room_count = def.room_count
	d.grid_size = def.grid_size
	d.elite_rooms = def.elite_rooms
	d.event_rooms = def.event_rooms
	return d

## Dungeon 每趟只发一次该房间的清空信号。入口、奇遇房和没有敌人的房间均不给经验。
func _on_room_cleared(_cell: Vector2i, room: Room) -> void:
	if room.had_monsters and room.def != null and room.plan != null and not room.def.room_rewards.is_empty():
		if player.level < CharacterDB.max_level():
			room.earned_exp = room.def.room_exp(room.plan.kind_id(), player.level, room.difficulty)
			player.gain_exp(room.earned_exp)

## 通关: 按这一次进的难度记下来(没带难度的算第一档)。正好接在之前的记录后面、由此解锁了下一档的时候报一下。
## 结算画面只给真的打过的: Boss 房里刷过怪才收这一趟的记录(没刷过怪的是一进来就通关的地牢, 见 dungeon_results);
## 记录收尾(用时停表)只做一次
func _on_dungeon_cleared() -> void:
	var d := place as Dungeon
	if d == null or d.def == null:
		return
	var index := 0 if d.difficulty == null else d.difficulty.index
	var was := cleared_rank(d.def.id)
	cleared[d.def.id] = maxi(was, index + 1)
	_save_dirty = true
	if d.difficulty != null and was == index:
		var next := WorldDB.difficulty(index + 1)
		if next != null:
			difficulty_unlocked.emit(d.def, next)
	# 任务日志记一笔通关(真的打过的才算, 和结算画面同一个条件): "通关某地牢"的目标 / 成就看它
	if d.room != null and d.room.had_monsters:
		player.quests.note_all(["clear:", "clear:" + d.def.id], 1, player)
	# 通关记录变了: 原先因为"要通关这个地牢"锁着的区域 / 地牢可能开了
	_announce_unlocks()
	# 通关回满(和 DNF 一样: 普通地下城通关之后 HP / MP 重置), 接着留下来捡东西的人是满状态的;
	# 技能冷却也是这时候重置(和 HP / MP 同一个出处, 见 SkillBook.reset_cooldowns): 进地牢 / 回城 / 没通关就重打都不重置, 带着走
	player.restore()
	player.skills.reset_cooldowns()
	if run != null and d.room != null and d.room.had_monsters and run.finish():
		# 首领珠宝直接入匣，每趟只在第一次结算时发放，不占背包也不重抽掉落。
		if d.is_cleared() and d.cell == d.layout.boss_cell and d.room.defeated_boss \
				and d.room.def == d.def and run.def == d.def and not d.room.arena.training:
			goals.note_clear(d.def.id, index)
			var gem := jewel_for(d.def)
			if not gem.is_empty():
				run.jewel = player.stars.jewels.earn(gem, JewelDB.amount(index),true)
		records.settle(run)
		dungeon_results.emit(run)

## 世界地图和结算共用同一套关卡、职业条件。
func jewel_for(stage: GameData.DungeonDef) -> String:
	if stage == null or stage != WorldDB.dungeon(stage.id) or player == null or ConstellationDB.skills(player.class_id).is_empty():
		return ""
	return JewelDB.source(stage.id)

# ---------------------------------------------------------------- 这一趟的记录
## 进了一个地牢, 或者它原地重新 build 了(= 新的一趟): 换一份新的记录, 人物现在几级就是从几级开始。
## 只认现在所在的这个地牢(已经换掉的地牢不会再记)
func _start_run(d: Dungeon) -> void:
	if d != place:
		return
	_last_clear = null
	run = RunLog.new(d.def, d.difficulty, player.level)
	records.begin(run)
	if player.battle != null:
		player.battle.combo.reset()
	judge.begin(run.rating)
	run_changed.emit(run)

## 离开地牢后不再计分。只让回城的已通关记录保留实物清单，不再接收拾取。
func _end_run() -> void:
	judge.begin(null)
	if run == null:
		return
	_last_clear = run if run.finished() and place is PlaceMap else null
	run = null
	run_changed.emit(null)

func loot_report() -> RunLog:
	if place is Dungeon and run != null and run.finished():
		return run
	if place is PlaceMap:
		return _last_clear
	return null

func _on_gear_looted(piece: ItemStack) -> void:
	if run != null and place is Dungeon:
		run.remember_gear(piece)

## 人物得了经验: 记进这一趟(等级差打折 / 难度倍率都算完之后的数)
func _on_exp_gained(amount: int) -> void:
	if run != null:
		run.add_exp(amount)

## 捡起来了一堆怪物掉的东西: 记进这一趟的战利品
func _on_loot_picked(def: ItemDef, count: int) -> void:
	if run != null:
		run.add_loot(def.id, count)
		var d := place as Dungeon
		if d != null and d.def == run.def and d.difficulty != null and d.room != null and not d.room.arena.training:
			goals.note_pickup(def.id, d.def.id, d.difficulty.index, count)

## 在地里捡起来 amount 金币: 记进这一趟(结算画面的金币一行)
func _on_gold_picked(amount: int, _at: Vector2) -> void:
	if run != null:
		run.add_gold(amount)

## 结算只扫当前首领房的真实掉落，包括正在落地的，不碰自己扔掉的东西和其他房间。
func boss_spoils() -> Array[GroundDrop]:
	var pending: Array[GroundDrop] = []
	var d := place as Dungeon
	if d == null or run == null or not run.finished() or not d.is_cleared() or d.room == null or d.cell != d.layout.boss_cell:
		return pending
	for item in d.room.ground_items():
		if item.dropped and not item.is_queued_for_deletion() and item.stack != null and not item.filtered_out(player):
			pending.append(item)
	pending.sort_custom(func(a: GroundItem, b: GroundItem) -> bool:
		return _priority(a.stack.def) > _priority(b.stack.def))
	for pile in d.room.ground_gold():
		if not pile.is_queued_for_deletion() and pile.amount > 0:
			pending.append(pile)
	return pending

## 确定结算展示与拾取顺序，先收定向装备和纹章，再收首领专属散件与职业战利品，其余按稀有度。
static func _priority(item: ItemDef) -> int:
	if HuntDB.price(item.id) > 0 or item.id == HuntDB.SEAL:
		return 100
	if not BossTrophyDB.source(item.id).is_empty():
		return 90
	if item.attune != "":
		return 50
	return ItemDB.rarity_rank(item.rarity)

func collect_boss_spoils() -> void:
	var d := place as Dungeon
	if d == null or transitioning or d.transitioning or world_map_open or player.is_dead() or player.input_locked:
		return
	for drop in boss_spoils():
		if drop is GroundGold:
			player._store_gold(drop)
		elif player.inventory.room_for(drop.stack.def) > 0:
			player._store_drop(drop)

## 玩家死亡: 1.6 秒后在进入这个房间时的位置复活。期间换了地点(比如回城)就不再在这里复活。
func _on_player_died(_entity: Entity) -> void:
	if place is TrainingGround:
		return
	await get_tree().create_timer(1.6).timeout
	if not player.is_dead():
		return
	var d := place as Dungeon
	if d != null:
		player.reset(d.player_entry)

# ---------------------------------------------------------------- 存档
## 选人界面上创建角色时定下的名字和基础职业(TitleScreen 写): 开局没有存档时 _load_progress 拿来建新人物, 用完清掉
static var new_name := ""
static var new_class := ""

## 开局: 有存档就读(人物和通关记录套上, 站在城镇里), 没有就新建人物(选人界面上定下的名字和职业, 见 new_name / new_class)、立刻存一份(下次选人界面上就看得到它)。
## 存档整份坏了(SaveDB 读不了)也按新建算: 第一份新的写上去把坏的换掉。
## 读在接"要存"的信号之前: 读档本身不算改动
func _load_progress() -> void:
	var data := SaveDB.read()
	if data.is_empty():
		_created = int(Time.get_unix_time_from_system())
		# 选人界面上刚创建的角色: 用它定下的名字和基础职业(测试 / 截图不经过选人界面: 默认名 + 第一个基础职业)
		player.set_base_class(new_class)
		# 只在选人界面创建时预配第一格，消耗正常 SP。洗点可退，读档不改玩家的选择。
		var starter := SkillDB.starter(new_class)
		if starter != "" and (player.skills.is_learned(starter) or player.skills.learn(starter, player.level)):
			player.skills.set_slot(0, starter)
		var name := JobDB.clean_name(new_name)
		player.player_name = name if name != "" else JobDB.default_name()
	else:
		_created = int(data["created"])
		player.apply_save(data["player"])
		cleared = data["cleared"]
		records.apply_save(data.get("records",{}))
		goals.apply_save(data.get("goals",{}))
	# 建人物的那两个值用完就清: 有存档可读的开局用不到它们, 也不留着带到下一次新建里
	new_name = ""
	new_class = ""
	player.exp_gained.connect(_touch_save)
	player.skills.changed.connect(_touch_save)
	player.kits.changed.connect(_touch_save)
	goals.changed.connect(_touch_save)
	player.inventory.changed.connect(_touch_save)
	player.inventory.gold_changed.connect(_touch_save)
	# 特性(学了一级 / 得了 QP)也是要存的(转职 / 觉醒不用单独接: advance_to 一定调 skills.set_class, 它一定发 changed)
	player.traits.changed.connect(_touch_save)
	player.stars.changed.connect(_touch_save)
	# 身上的装备磨了一下: 耐久存在存档里, 也记一笔
	player.inventory.worn.connect(_touch_save)
	player.leveled_up.connect(_on_leveled_up)
	# 只对一下"现在哪些开着"的快照, 返回的丢掉: 读档进来的人早就开着的那些不算"刚开的", 不报
	_rescan_unlocks()
	if data.is_empty():
		save_game()

## 人物的等级 / 经验 / 技能 / 物品栏 / 金币改了、身上装备的耐久磨了: 这一帧的末尾写一次盘。
## 一步里发好几个信号的(买东西: 进货 + 扣钱)只写一次; 写盘在 _process 里, 看到的总是改完之后的样子。
## 接的信号有的带参数(得了多少经验 / 金币)、有的不带, 所以这里收一个可有可无的
func _touch_save(_amount := 0) -> void:
	if place is TrainingGround:
		return
	_save_dirty = true

## 现在就存一次(开局新建的人物、这一帧改过的、关窗口之前)。返回写没写成
func save_game() -> bool:
	if place is TrainingGround:
		return true
	_save_dirty = false
	return SaveDB.write(progress())

## 存档的内容(SaveDB 的格式): 人物的那一段(Player.to_save)+ 通关记录 + 时间。还没写盘
func progress() -> Dictionary:
	if place is TrainingGround:
		return (place as TrainingGround).origin.duplicate(true)
	var data := {
		"version": SaveDB.VERSION, "created": _created, "saved": int(Time.get_unix_time_from_system()),
		"player": player.to_save(), "cleared": cleared,
	}
	var entries := records.to_save()
	if not entries.is_empty():
		data["records"] = entries
	var wanted := goals.to_save()
	if not wanted.is_empty():
		data["goals"] = wanted
	return data

# ---------------------------------------------------------------- 黑屏过渡
## 黑屏过渡。target = 1: 淡到黑, 全黑时中间显示要去的地方并停留 fade_hold 秒; target = 0: 从黑屏淡回来。
## 结束之前 transitioning 一直是 true, 玩家输入锁定。
func _fade_to(target: float, title := "", sub := "") -> void:
	transitioning = true
	player.input_locked = true
	_fade_title.text = title
	_fade_sub.text = sub
	if fade_time > 0.0:
		var tw := create_tween()
		tw.tween_property(_fade, "modulate:a", target, fade_time)
		await tw.finished
		if target >= 1.0 and fade_hold > 0.0:
			await get_tree().create_timer(fade_hold).timeout
	else:
		_fade.modulate.a = target
	if target <= 0.0:
		transitioning = false
		player.input_locked = world_map_open
		transition_finished.emit()

## 黑屏过渡用的一层: 盖在所有画面(包括 HUD)上面, 全黑时中间显示要去的地方
func _build_fade() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.modulate.a = 1.0
	layer.add_child(_fade)
	# 这一层渐显之后一直留在场景树里(只是变透明): 里面的东西都必须忽略鼠标, 否则屏幕正中的一块会一直吃掉点击
	var card := CenterContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.add_child(card)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)
	_fade_title = Label.new()
	_fade_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fade_title.add_theme_font_size_override("font_size", 40)
	_fade_title.add_theme_color_override("font_color", Color("ffd96a"))
	_fade_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_fade_title.add_theme_constant_override("outline_size", 6)
	box.add_child(_fade_title)
	_fade_sub = Label.new()
	_fade_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fade_sub.add_theme_font_size_override("font_size", 16)
	_fade_sub.add_theme_color_override("font_color", Color("c8d0e0"))
	box.add_child(_fade_sub)
