extends Node2D
## 受击物理只在这里连到飘字、音效和火花。实际位移、判定和保护在战斗层。
## 演示场景入口: 连接各系统, 处理调试开关和特效。
## 游戏流程(城镇 -> 大地图 -> 地牢)在 Game 节点里: 玩家、镜头和当前所在的地点都归它管。
## 物品栏 / 纸娃娃 / 快捷栏的界面在 ItemUI 节点里, 技能栏 / 技能树的界面在 SkillUI 节点里,
## 经验条 / 人物属性窗口在 CharacterUI 节点里, 选地牢和难度的世界地图在 WorldMapUI 节点里,
## 通关的结算画面在 ClearUI 节点里(这一趟的记录 RunLog 归 Game),
## 商店窗口在 ShopUI 节点里(商店的配置在 ShopDB, 钱和买卖在人物的 Inventory 里, 开 / 关商店由 Game 说了算);
## 任务手册 / 和 NPC 说话的面板在 QuestUI 节点里(任务在 QuestDB / 人物的 QuestLog 里; 说话的面板由 Game 说了算),
## 特性窗口(个性技能 / 特性技能)在 TraitUI 节点里(点数在人物的 TraitBook 里; 任务手册标题旁的 Traits 开它);
## 系统菜单和设置窗口在 SystemUI 节点里(开 / 关由 Game 说了算: Esc 没有别的窗口要的时候, 见 Game.open_system_menu);
## 地牢里的可破坏物(Breakable)碎了, 这里在它站的地方放一滩碎片(DebrisFx)。
## 特效(任务 44): 配了资源的特效(ArtFx: 图 / 序列帧 / Spine / 粒子场景)在这里放——自己配了的用自己配的(技能的 fx.cast / fx.hit、判定段的 fx、
## 可破坏物 visual 的 break), 没配才轮到特效表 data/fx.json 里同名的(FxDB: hit / crit / miss / cast / swing / level_up / break / trap_fire / die),
## 都没有就还是程序画的占位(SlashFx / RingFx / DebrisFx)。
## 数据在玩家的 Inventory / SkillBook 里(等级和经验在玩家自己身上)。
## WorldMapUI 排在最后: 它开着的时候按键事件先到它那里, 被它截住, 别的窗口和人物都收不到。
## SystemUI 排在 WorldMapUI 后面(整个场景的最后): 开着的时候它在输入链的最前面, 别的窗口和 Game 都收不到按键。
## ShopUI 排在 ItemUI 后面: Esc 先关商店, 再轮到物品栏窗口。
## TraitUI 排在 CharacterUI 前面、QuestUI 后面: Esc 先关人物窗口, 再关特性窗口, 再轮到任务手册 / 说话的面板, 最后才轮到结算画面。
## ClearUI 排在 HUD 的前面: Esc 最后才轮到它(别的窗口开着时先关那些)。
## 文字: 进树的时候关掉引擎对 Label 的自动翻译, 界面里的文字都显式过 I18n.t / f(见 i18n.gd); F2 换下一种语言; F3 开 / 关地牢里右上角的状态面板(设置里的 status_panel)。
## FX 层的 z_index(main.tscn)比怪物头顶的信息(MonsterTag)高: 伤害数字和特效画在名字 / 血条的上面。

@onready var battle: BattleSpace = $Battle
@onready var fx_layer: Node2D = $FX
@onready var overlay: Node2D = $DebugOverlay
@onready var clear_ui: ClearUI = $ClearUI
@onready var shop_ui: ShopUI = $ShopUI
@onready var quest_ui: QuestUI = $QuestUI
@onready var traits_ui: CanvasLayer = $TraitUI
@onready var hud: CanvasLayer = $HUD
@onready var items: CanvasLayer = $ItemUI
@onready var skills_ui: CanvasLayer = $SkillUI
@onready var character_ui: CanvasLayer = $CharacterUI
@onready var world_map: WorldMapUI = $WorldMapUI
@onready var system_ui: SystemUI = $SystemUI
@onready var game: Game = $Game

## 伤害数字是数字字库的图拼的(data/digits.json, 见 DigitDB): 物理的红、魔法的橙、被护盾吸收的白, 暴击的放大(crit_scale); 数字多高在配置里。
## 这里只有数字上下的两行: 暴击的数字上面那一行 CRITICAL 的字号、它的底边离数字上沿多远; 开发模式下数字下面那一行 L几 的底边离数字下沿多远
const CRITICAL_SIZE := FloatingText.CRITICAL_SIZE
const CRITICAL_ABOVE := FloatingText.CRITICAL_ABOVE
const LANE_BELOW := 16.0
## 没打中(和 DNF 的 Miss 一样): 人物打空的是灰白色, 人物躲开的是绿色
const MISS_COLOR := Color("c8d0e0")
const DODGE_COLOR := Color("9fe36a")
## 怪物出技能时飘在它头顶的技能名
const SKILL_COLOR := Color("ffb347")
## 回了多少 HP 的飘字的颜色(消耗品 / 奇遇房的治疗共用; 回 MP 的是法力条的蓝 UiKit.MP_COLOR)
const RESTORED_HP := Color("7cf29a")
## 增幅书打上去的红字(任务 84)飘在头顶的颜色: 红字
const RED_LETTER := Color("ff6a6a")
## 头顶同时飘好几句(回了血又回了蓝 / 花了钱又掉了东西)时一句一句往上叠, 每句隔这么高(见 _float_lines)
const LINE_GAP := 26.0

## 子界面的 _ready 都在这之后才跑, 所以在它们建界面之前把语言定下来
func _enter_tree() -> void:
	# 界面里的文字都显式过 I18n.t / I18n.f: 关掉引擎对 Label.text 的自动翻译, 这样只有写了要翻译的文字才会翻译,
	# Label.text 就是屏幕上的字(测试和截图都靠它)
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	I18n.ensure_loaded()
	# 玩家改过的按键套到输入映射上(各界面建的时候读的键帽就是改过之后的)
	Settings.ensure_loaded()
	# 界面的皮肤(字体 / 按钮 / 面板 / 鼠标指针, data/ui_skin.json): 主题给之后加进来的每个最外层的控件
	UiKit.install_skin(get_tree())

func _ready() -> void:
	randomize()
	if not Game.dev_mode:
		battle.debug_draw = false
	battle.fx_layer = fx_layer
	battle.hit_landed.connect(_on_hit_landed)
	battle.hit_missed.connect(_on_hit_missed)
	battle.debuff_applied.connect(_on_debuff_applied)
	battle.ailment_applied.connect(_on_ailment_applied)
	battle.ailment_ticked.connect(_on_ailment_ticked)
	battle.monster_skill.connect(_on_monster_skill)
	battle.buff_applied.connect(_on_buff_applied)
	battle.entity_healed.connect(_on_entity_healed)
	battle.breakable_broken.connect(_on_breakable_broken)
	battle.fx_released.connect(_on_fx_released)
	battle.slam_landed.connect(_on_slam_landed)
	battle.hit_motion.connect(_on_hit_motion)
	battle.anim_event.connect(_on_anim_event)
	battle.entity_died.connect(_on_entity_died)
	battle.trap_triggered.connect(_on_trap_triggered)
	battle.oil_quenched.connect(func(at: Vector2) -> void: FxDB.spawn(fx_layer, at, "steam"))
	battle.breakable_hit.connect(_on_breakable_hit)
	battle.trap_hit.connect(_on_trap_hit)
	battle.shield_absorbed.connect(_on_shield_absorbed)
	battle.shield_broken.connect(_on_shield_broken)
	battle.shield_layer_broken.connect(_on_shield_layer_broken)
	game.place_changed.connect(_on_place_changed)
	overlay.battle = battle
	overlay.game = game
	hud.battle = battle
	hud.bind_game(game)
	game.gear_sorted.connect(func(message: String) -> void: hud.queue_banner(message,UiKit.KEY,2.6))
	items.game = game
	items.player = game.player
	skills_ui.game = game
	skills_ui.player = game.player
	character_ui.player = game.player
	# 世界地图: Game 说开(走进了某扇门 / 通关之后), 它就开; 通关之后解锁了新的难度, 在人物头顶报一下;
	# 人物升级 / 通关之后原先锁着的区域 / 地牢开了, 也报一下
	world_map.game = game
	world_map.items = items
	game.world_map_requested.connect(world_map.open)
	game.difficulty_unlocked.connect(_on_difficulty_unlocked)
	game.unlocks_announced.connect(_on_unlocks_announced)
	# 通关结算画面: Game 通关了拿这一趟的记录给它显示
	clear_ui.bind_game(game)
	clear_ui.appraisal_requested.connect(items.open_loot)
	game.transition_started.connect(items.close_loot)
	game.run_changed.connect(items.check_loot)
	game.loot_returned.connect(items.resume_loot)
	# 商店窗口: 人物在店员旁边按了 X, Game 说开它就开; Game 关了商店它收起来。提示框借物品栏界面的
	shop_ui.game = game
	shop_ui.items = items
	game.shop_requested.connect(shop_ui.open)
	game.shop_closed.connect(shop_ui.closed_by_game)
	# 任务窗口: 人物在有任务的 NPC 旁边按了 X, Game 说开它就开(和 NPC 说话的面板); Game 关了它收起来。
	# 任务手册是能拖的窗口, 说话的面板在屏幕正中: 手里拿着物品点到它们上面不算扔
	quest_ui.game = game
	game.npc_talk_requested.connect(quest_ui.open_talk)
	game.dialog_closed.connect(quest_ui.closed_by_game)
	# 特性窗口: 任务手册标题旁的 Traits 开 / 关它(学了什么、点数够不够在人物的 TraitBook / Player 里)
	traits_ui.player = game.player
	quest_ui.traits_requested.connect(traits_ui.toggle_window)
	# 接了 / 交了任务、达成了成就、称号换了档: 头顶报一声, 换档用横幅
	game.player.quests.quest_accepted.connect(_on_quest_accepted)
	game.player.quests.quest_completed.connect(_on_quest_completed)
	game.player.quests.achievement_unlocked.connect(_on_achievement_unlocked)
	game.player.quests.stage_changed.connect(_on_stage_changed)
	# 系统菜单: Game 说开(Esc 没有别的窗口要的时候)它就开; 打开的时候把物品栏 / 技能界面的提示框收起来(它们开着的话会留在压暗层的上面)
	system_ui.game = game
	game.system_menu_requested.connect(system_ui.open)
	system_ui.on_open = [items.hide_tooltip, skills_ui.hide_tooltip]
	# 底部那一排(整体居中): 物品快捷栏 | 生命值 / 法力值 / 特殊能力条 | 技能栏, 三块各自按 UiKit.bottom_row 摆;
	# 增益图标摆在快捷栏的上面; 手里拿着物品点到技能窗口 / 技能栏 / 人物属性窗口 / 结算画面 / 商店窗口上不算扔,
	# 拖到开着的商店窗口上松开 = 卖给商店
	skills_ui.place_buffs_above(items.quick_bar())
	items.extra_areas = skills_ui.panels() + character_ui.panels() + clear_ui.panels() + shop_ui.panels() + quest_ui.panels() + traits_ui.panels()
	items.sell_target = shop_ui.sell_held
	items.attributes_requested.connect(character_ui.toggle_window)
	items.stage_requested.connect(_locate_wish)
	battle.attack_active.connect(_on_attack_active)
	game.player.item_used.connect(_on_item_used)
	# 奇遇房里的事件: 人物在旁边按了 X(治疗 / 赌一把), 用成了 / 没成都在头顶报一声
	game.event_used.connect(_on_event_used)
	game.player.item_picked.connect(_on_item_picked)
	game.player.wish_picked.connect(_on_wish_picked)
	game.goals.acquired.connect(_on_goal_acquired)
	game.player.gold_picked.connect(_on_gold_picked)
	game.player.skill_cast.connect(_on_skill_cast)
	game.player.mp_refunded.connect(_on_mp_refunded)
	game.player.skill_failed.connect(_on_skill_failed)
	game.player.sp_gained.connect(_on_sp_gained)
	game.player.leveled_up.connect(_on_leveled_up)
	game.player.item_blocked.connect(_on_item_blocked)
	# 转职 / 觉醒了(交了转职任务): 头顶报一声, 觉醒另用横幅
	game.player.class_changed.connect(_on_class_changed)
	# 特殊能力条涨满了(过热)/ 退热了: 头顶各报一声
	game.player.overheated.connect(_on_overheated)
	game.player.overheat_ended.connect(_on_overheat_ended)
	# 战意涨满了: 进渴战 / 进虚弱 / 虚弱结束各报一声; 渴战中吸回了血, 每一下报一句
	game.player.bloodthirst_started.connect(_on_bloodthirst_started)
	game.player.weakened.connect(_on_weakened)
	game.player.weakness_ended.connect(_on_weakness_ended)
	game.player.lifestealed.connect(_on_lifestealed)
	game.player.ward_spent.connect(_on_ward_spent)
	game.player.relic_triggered.connect(_on_relic)
	game.player.star_paid.connect(_on_star_paid)
	game.player.star_guarded.connect(_on_star_guarded)
	game.player.countered.connect(_on_countered)
	game.player.reversal.perfect.connect(_on_perfect)
	game.player.surge_chain.fired.connect(_on_chain_burst)
	game.player.counter.noted.connect(_on_counterplay)
	game.player.drive_landed.connect(_on_drive_landed)
	game.player.arts.feedback.connect(_on_gear_feedback)
	game.player.arts.links.completed.connect(_on_gear_link)
	game.player.necklace_triggered.connect(func(msg: String) -> void: _show_will_gain(msg, -48))
	var charge := AxeCharge.new()
	charge.z_index = 2
	game.player.add_child(charge)
	# 放了重置冷却的技能(技能表里的 reset, 任务 67): 头顶报一声
	game.player.cooldowns_reset.connect(_on_cooldowns_reset)
	# 放了强力法术(身上的魔法纹章全消耗掉了): 头顶报一句消耗掉的是哪几种
	game.player.sigils_burst.connect(_on_sigils_burst)
	# 身上的装备磨到 0 了: 头顶报一句(数据在人物的 Inventory 里)
	game.player.inventory.gear_worn_out.connect(_on_gear_worn_out)
	var training := TrainingUI.new()
	training.name = "TrainingUI"
	shop_ui.add_sibling(training)   # 保留世界地图和系统菜单在普通窗口之后的按键顺序
	training.bind_game(game, items)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		# Spine 的实体跟着画 / 不画骨架、场景树的"显示碰撞形状"跟着开关, 都在 BattleSpace.debug_draw 的 setter 里(新生成的实体按它现在的样子定, 见 Entity.set_spine)
		battle.debug_draw = not battle.debug_draw
	elif event.is_action_pressed("switch_language"):
		# 换成下一种语言: 各界面的文字自己跟着换(I18n 换了语言之后会在场景树里调它们的 retranslate), 屏幕中央报一下现在是什么语言
		hud.show_banner(I18n.f("Language: %s", [I18n.locale_name(I18n.next_locale())]), UiKit.KEY, 1.5)
	elif event.is_action_pressed("toggle_status_panel"):
		# 地牢里右上角的状态面板开着 / 关掉(设置里的 status_panel, 记进设置文件: 下一次开局还是这样)。HUD 每帧读它, 面板当场收起来 / 出来。
		# 只在地牢里有用, 和 R / B 一样: 城镇里那个角上是城镇小地图, 不是这一块, 这个键不动它
		if game.place is Dungeon:
			Settings.set_option("status_panel", not Settings.option("status_panel"))

## 一个实体(人物 / 怪 / 召唤物)的近身判定放出去了(BattleSpace.attack_active 汇总的)。声音: 这一段自己写了 sound 的用它
## (普攻的段 / 怪物一招的 sound), 不然人物的用 audio.json 的 swing, 怪的没有自己的就不出声。
## 特效只给人物的: 这一段自己配了特效的放出去的时候已经放过(_on_fx_released), 技能配了 fx.cast 的放技能的时候放过;
## 其余的先看特效表的 swing, 没有才画程序画的挥砍(颜色和大小取这一段的)
func _on_attack_active(entity: Entity, hitbox: Hitbox) -> void:
	if not is_instance_valid(entity):
		return
	# 声音(人物 / 怪 / 召唤物的都放): 这一段自己写了 sound 的用它, 不然人物的用 audio.json 的 swing, 怪的没有自己的就不出声。
	# 画面是 Spine 的人物不另放默认的挥砍声: 出招的声音跟着时间轴走(动画里打的 sfx: 事件, 见 _on_anim_event), 不然响两遍
	if not Sound.play_sound(hitbox.def.sound, entity.global_position) and entity is Player and not entity.anim.is_spine():
		Sound.play("swing", entity.global_position)
	if not (entity is Player):
		return
	if not hitbox.def.fx.is_empty() or not hitbox.def.visual.is_empty() or not _cast_fx_of(hitbox.def).is_empty():
		return
	var pos: Vector2 = entity.global_position + Vector2(0, -entity.height)
	if FxDB.spawn(fx_layer, pos, "swing", entity.facing) != null:
		return
	var fx := SlashFx.new()
	fx.facing = entity.facing
	fx.position = pos
	fx.color = hitbox.def.fx_color
	fx.scale_up = hitbox.def.fx_size
	fx_layer.add_child(fx)

## 这一段是哪个技能的、那个技能配没配放技能时的特效(fx.cast); 不是技能的(普攻 / 怪物的招)/ 没配的是 {}
func _cast_fx_of(def: AttackDef) -> Dictionary:
	if def.skill == "":
		return {}
	var skill := SkillDB.skill(def.skill)
	return skill.fx_cast if skill != null else {}

## 哪个实体放出了一段判定(人物 / 怪物 / 召唤物的都算, 见 BattleSpace.fx_released): 这一段自己配了特效(AttackDef.fx)的,
## 在出招者出手时的高度放一次、跟着它的朝向翻。只播一遍的(序列帧 / Spine)播完自己没; 图活 time 秒(不写 0.4)
func _on_fx_released(entity: Entity, def: AttackDef) -> void:
	# 职业远程普攻没有近身判定；放箭 / 送出短铆时只播一次配置的出手声。
	if def.kind == AttackDef.Kind.SHOT and def.skill == "" and entity is Player:
		Sound.play_sound(def.sound, entity.global_position)
	if def.fx.is_empty() or not is_instance_valid(entity):
		return
	var fx := ArtFx.spawn(fx_layer, entity.global_position - Vector2(0, entity.height), def.fx, entity.facing)
	fx.follow_strike(entity, def)

## 精准防御没有伤害事件，成功的声音和命中闪光在这里单独播放。
## 持续的破绽由 ThreatCue 标在脚边。截弹和追击结算只在接触点提示一次。
func _on_counterplay(key: String, at: Vector2, _target: String, bonus: int, _ms: int) -> void:
	var text := I18n.t(key)
	if key == "Opening hit":
		at.y -= 105
		text += " +%d%%" % bonus
	elif key in ["Shot cut","Shot returned"]:
		FxDB.spawn(fx_layer,at,"glint")
		Sound.play("impact_land",at)
		at.y -= 48
	else:
		return
	var view := game.camera.view_rect()
	at.x = clampf(at.x,view.position.x+90,view.end.x-90)
	var label := FloatingText.spawn(fx_layer,at,text,Color("ffda83"),20)
	label.ribbon = true
	label.z_index = 1

func _on_chain_burst() -> void:
	var key := "surge_chain"
	FloatingText.spawn(fx_layer,game.player.global_position+Vector2(0,-130),ItemDB.stat_name(key),SurgeCue.COLORS[key],17)

func _on_perfect(block: bool) -> void:
	var p := game.player
	var at := p.global_position + Vector2(p.facing * 96, -140)
	FxDB.spawn(fx_layer, at, "glint")
	Sound.play("impact_land" if block else "swing", at)

## 连续托空只记在训练场，碰撞和保护才在战场上提示。贴墙时把字往屏内让。
func _on_hit_motion(m: Monster, event: HitPhysics.Event) -> void:
	if event not in [HitPhysics.Event.WALL, HitPhysics.Event.CRASH, HitPhysics.Event.GUARD, HitPhysics.Event.PICKUP, HitPhysics.Event.SLAM]:
		return
	var pos := m.global_position - Vector2(0, m.height + m.bounds.size.y * 0.5)
	if event in [HitPhysics.Event.WALL, HitPhysics.Event.CRASH]:
		FxDB.spawn(fx_layer, pos, "glint")
		Sound.play("impact_land", pos)
	var view := game.camera.view_rect()
	pos.x = clampf(pos.x, view.position.x + 99, view.end.x - 99)
	var tint := Color("96ddff") if event == HitPhysics.Event.GUARD else Color("ffe29c")
	var label := FloatingText.spawn(fx_layer, pos, HitPhysics.title(event), tint, 19)
	label.ribbon = true
	label.z_index = 1
	label.life = 0.52

func _on_slam_landed(target: Entity) -> void:
	FxDB.spawn(fx_layer, target.global_position, "land")
	Sound.play("impact_land", target.global_position)

## 一个实体的 Spine 动画里打的事件到了(见 Entity.anim_event): sfx:<音效名> = 在它站的地方放 audio.json 里叫这个名的一段音效
## (读配置时对过表, 这里的名字一定有)
func _on_anim_event(entity: Entity, name: String) -> void:
	if is_instance_valid(entity):
		Sound.play(name, entity.global_position)

## 陷阱弹出来了: 特效表的 trap_fire 放在它范围的中心; 声音用它自己配的, 不然 audio.json 的 trap_fire
func _on_trap_triggered(trap: Trap) -> void:
	var at: Vector2 = trap.area().get_center()
	# 区域机关自己画实际命中的格子或涡眼，避免在整块地面中心误报一次爆炸。
	if not trap is RegionalTerrain and trap.def.environment not in TrapDef.COLLAPSES:
		FxDB.spawn(fx_layer, at, "trap_fire")
	_sound(trap.def.sound, "trap_fire", at)

## 陷阱伤到了人物这一边的实体: 声音(audio.json 的 trap_hit)
func _on_trap_hit(target: Entity, _trap: Trap, _damage: int) -> void:
	if is_instance_valid(target):
		Sound.play("trap_hit", target.global_position)

## 可破坏物挨了一下(没碎): 声音(audio.json 的 breakable_hit)
func _on_breakable_hit(_attacker: Entity, _hitbox: Hitbox, breakable: Breakable) -> void:
	if is_instance_valid(breakable):
		Sound.play("breakable_hit", breakable.foot())

## 换了地点: 进地牢的时候一声(audio.json 的 door); 地牢里的清空房间 / 通关的声音接在它自己的信号上;
## 连击数归零(上一趟 / 刚才在地牢里的连击不带到新的地点去, 见 ComboCounter)
func _on_place_changed(place: Node) -> void:
	battle.combo.reset()
	if place is Dungeon:
		Sound.play("door")
		var d := place as Dungeon
		d.room_cleared.connect(func(_cell: Vector2i, _room: Room) -> void: Sound.play("room_clear"))
		d.dungeon_cleared.connect(func() -> void: Sound.play("dungeon_clear"))

## 放一段自己配的音效(别的表里的 sound); 没配 / 没放成用 audio.json 里 fallback 那一段
func _sound(spec: Dictionary, fallback: String, at := Vector2.INF) -> void:
	if not Sound.play_sound(spec, at):
		Sound.play(fallback, at)

## 一个实体死了(人物的 / 怪物的都算): 特效表的 die 放在它站的地方; 声音, 人物倒下还有配音
func _on_entity_died(entity: Entity) -> void:
	if not is_instance_valid(entity):
		return
	FxDB.spawn(fx_layer, entity.global_position, "die", entity.facing)
	if entity is Player:
		Sound.play("player_dead")
		Sound.voice("dead", (entity as Player).class_id)
	else:
		Sound.play("die", entity.global_position)

## 打中了: 伤害数字(任务 59 起是数字字库的图拼的, 见 DigitDB): 魔法伤害(这一段写了 magic)用橙的一套, 别的用红的一套——打出的和挨到的一样
## (召唤物打中的也算人物打的); 暴击的数字放大(暴击上面多一行 CRITICAL)。"CRITICAL" 和伤害数字一样不用翻译。
## 连击数不在这里加(它数的是 BattleSpace._resolve 里那一下, Miss 了就没有飘字)。
## damage 是目标实际掉的 HP(任务 54): 被护盾全吸收的那一下是 0, 不飘 "-0"——吸收了多少由 _on_shield_absorbed 另外飘(白的一套)
func _on_hit_landed(attacker: Entity, target: Entity, hitbox: Hitbox, damage: int) -> void:
	var pos := hitbox.hit_point(target) + Vector2(0, -18)
	var crit := hitbox.is_crit(target)
	var set := DigitDB.MAGIC if hitbox.def.magic else DigitDB.PHYSICAL
	var height := DigitDB.crit_height(set) if crit else DigitDB.height(set)
	# 火花留在真正的接触点。数字上移，另占一层，避免连续的命中特效盖住读数。
	var label := pos - Vector2(0, 116 if crit else 86)
	# 消耗标记的重击单独占上排，和聚拢的其他敌人的普通伤害错开。
	if hitbox.finishes.has(target):
		label.y -= 104.0
		var gap := label.x - attacker.global_position.x
		if absf(gap) < 136.0:
			label.x = attacker.global_position.x + (signf(gap) if gap != 0 else attacker.facing) * 136.0
	# 只有攻击霸体真正顶住一次伤害时才报。血量和受击数字照常扣，避免把霸体看成无敌。
	var braced := damage > 0 and target is Player and target.state == Entity.State.ATTACK \
		and target.attack_def != null and target.attack_def.super_armor and target.has_super_armor()
	if braced:
		var screen := game.camera.view_rect()
		label.x = clampf(target.global_position.x - target.facing * 110.0, screen.position.x + 80, screen.end.x - 80)
		var tag_y := -height * 0.5 - CRITICAL_ABOVE - (CRITICAL_SIZE + 6 if crit else 0)
		FloatingText.spawn(fx_layer, label + Vector2(0, tag_y), I18n.t("Super Armor"), UiKit.KEY, 21).z_index = 1
	var impact: Dictionary = hitbox.finishes.get(target, {}).get("impact", hitbox.def.impact)
	var finisher: bool = hitbox.finishes.has(target) or impact.get("id") == "finisher"
	var stack := damage > 0 and target is Monster
	var outward := 0.0
	if stack:
		# 正式立绘的头顶可能高于判定框。避开名字 / 血条，给镜头顶端的 HUD 留出空间。
		var monster := target as Monster
		if not Game.dev_mode and monster.tag != null:
			height = roundf(height * 0.79)
			outward = signf(monster.global_position.x - attacker.global_position.x)
			if outward == 0:
				outward = attacker.facing
			if absf(label.x - attacker.global_position.x) < 104.0:
				label.x = attacker.global_position.x + outward * 104.0
			var above := monster.tag.global_position.y - 36.0 - height * 0.5
			label.y = minf(label.y, above)
		label = FloatingText.damage_position(fx_layer, label, "-%d" % damage, set, height, crit, finisher, outward)
	var critical: FloatingText
	if crit and damage > 0:
		critical = FloatingText.spawn(fx_layer, label + Vector2(0, -height * 0.5 - CRITICAL_ABOVE), "CRITICAL", UiKit.KEY, CRITICAL_SIZE)
		critical.z_index = 1
	if damage > 0:
		var number := FloatingText.spawn_number(fx_layer, label, "-%d" % damage, set, height)
		number.z_index = 1
		if stack:
			number.as_damage(critical, finisher)
	if Game.dev_mode and target.arena != null:
		FloatingText.spawn(fx_layer, label + Vector2(0, height * 0.5 + LANE_BELOW), "L%d" % target.arena.lane_of(target.global_position.y), Color(0.8, 0.9, 1.0, 0.8), 12)
	# 人物受击仍走 hurt。配置过的判定段第一次扣血时响一次，穿过后排不会重复推镜。
	if target is Player:
		Sound.play("hurt", target.global_position)
		Sound.voice("hurt", (target as Player).class_id)
	elif impact.is_empty():
		Sound.play("crit" if crit else "hit", target.global_position)
	elif damage > 0 and not hitbox.impact_sent:
		hitbox.impact_sent = true
		Sound.play(impact.sound, target.global_position)
		if impact.kick > 0.0 and Settings.option("hit_shake"):
			var direction := target.global_position.x - attacker.global_position.x
			game.camera.kick(direction if direction != 0.0 else attacker.facing, impact.kick, impact.decay)
	# 连招和技能专属火花优先。暴击至少保留原来金色火花的大小。
	var spec: Dictionary = hitbox.def.fx_hit
	if hitbox.finishes.has(target):
		# 每名目标独立替换命中火花，沿用原命中和伤害数字，多段不会额外计数。
		spec = hitbox.def.finish.fx
	if spec.is_empty() and damage > 0 and (not crit or finisher):
		spec = impact.get("fx", {})
	if spec.is_empty():
		spec = FxDB.effect("crit" if crit else "hit")
	if not spec.is_empty():
		ArtFx.spawn(fx_layer, pos, spec, attacker.facing)

## 护盾吸收了一下伤害的一部分 / 全部(见 Entity._absorb, 任务 54): 头顶飘一个 "-吸收了多少", 白的一套数字字库的图(打在盾上的数字是白字, 任务 59;
## 两种护盾一个颜色, 溢出去掉了 HP 的那一下由 _on_hit_landed 另外飘红的 / 橙的)。人物和怪身上的都报——人物看得见自己的盾被打掉了多少, 打怪的时候也看得出它有盾
func _on_shield_absorbed(entity: Entity, _kind: int, amount: int) -> void:
	if not is_instance_valid(entity):
		return
	var height := DigitDB.height(DigitDB.SHIELD)
	var top := entity.global_position.y - entity.bounds.size.y - height * 0.5 - 2.0
	FloatingText.spawn_number(fx_layer, Vector2(entity.global_position.x, top), "-%d" % amount, DigitDB.SHIELD, height)

## 一个护盾的一层碎了、还有层在(任务 80, 见 Entity._absorb): 头顶报一句哪种护盾碎了一层、还剩几层(位置同下一句)
func _on_shield_layer_broken(entity: Entity, kind: int, left: int) -> void:
	if not is_instance_valid(entity):
		return
	var top := entity.global_position.y - entity.bounds.size.y - 56.0
	FloatingText.spawn(fx_layer, Vector2(entity.global_position.x, top), I18n.f("%s: a layer broke  ·  %s left", [I18n.t(CharacterDB.SHIELD_NAMES[kind]), I18n.num(float(left))]), CharacterDB.SHIELD_COLORS[kind], 20)

## 一个护盾碎了(最后一层用完了, 见 Entity._absorb): 头顶报一句哪种护盾碎了(比吸收的数字高一行, 字大一号)
func _on_shield_broken(entity: Entity, kind: int) -> void:
	if not is_instance_valid(entity):
		return
	var top := entity.global_position.y - entity.bounds.size.y - 56.0
	FloatingText.spawn(fx_layer, Vector2(entity.global_position.x, top), I18n.f("%s broken", [I18n.t(CharacterDB.SHIELD_NAMES[kind])]), CharacterDB.SHIELD_COLORS[kind], 20)

## 没打中(和 DNF 的 Miss 一样): 目标身上飘一个 Miss——人物打空的灰白色, 人物躲开的绿色
func _on_hit_missed(_attacker: Entity, target: Entity, hitbox: Hitbox) -> void:
	var pos := hitbox.hit_point(target) + Vector2(0, -18)
	FloatingText.spawn(fx_layer, pos, "Miss", DODGE_COLOR if target.team == Entity.Team.PLAYER else MISS_COLOR, 20)
	FxDB.spawn(fx_layer, pos, "miss", target.facing)
	Sound.play("miss", target.global_position)

## 减益落在目标身上了(和 DNF 的异常状态一样报一下): 头顶(名字的上面)飘它的名字, 配置里的英文原文过 I18n
func _on_debuff_applied(target: Entity, debuff: Dictionary, _source: Entity) -> void:
	var top := target.global_position.y - target.bounds.size.y - 36.0
	FloatingText.spawn(fx_layer, Vector2(target.global_position.x, top), I18n.t(str(debuff["name"])), AilmentDB.DEBUFF_COLOR, 15)

## 异常状态落在目标身上了(和 DNF 的异常状态提示一样): 头顶(名字的上面)飘它的名字, 用这一种异常的颜色; 人物中了控制类的(眩晕 / 冰冻 / 束缚)字更大
func _on_ailment_applied(target: Entity, kind: String, _source: Entity) -> void:
	var def := AilmentDB.ailment(kind)
	if def == null:
		return
	var top := target.global_position.y - target.bounds.size.y - 36.0
	var control: bool = def.controls() and target is Player
	FloatingText.spawn(fx_layer, Vector2(target.global_position.x, top), I18n.t(def.display_name), def.color, 20 if control else 15)

## 持续伤害掉了一跳: 头顶飘一个小一点的、这一种异常的颜色的数字(和普通伤害的黄色 / 红色区分开)
func _on_ailment_ticked(target: Entity, kind: String, _source: Entity, damage: int) -> void:
	var def := AilmentDB.ailment(kind)
	if def == null:
		return
	var top := target.global_position.y - target.bounds.size.y - 20.0
	FloatingText.spawn(fx_layer, Vector2(target.global_position.x, top), "-%d" % damage, def.color, 14)

## 一只怪出了一个技能: 头顶(名字的上面)飘技能名(配置里的英文原文过 I18n)。没起名字的技能不飘
func _on_monster_skill(monster: Monster, skill: MonsterDef.Skill) -> void:
	if skill.display_name == "":
		return
	var top := monster.global_position.y - monster.bounds.size.y - 36.0
	FloatingText.spawn(fx_layer, Vector2(monster.global_position.x, top), I18n.t(skill.display_name), SKILL_COLOR, 15)

## 怪物的增益段落在一只怪身上了(任务 73): 头顶(名字的上面)飘这个增益的名字(配置里的英文原文过 I18n), 绿色(减益是紫色)
func _on_buff_applied(target: Entity, buff: Dictionary, _source: Entity) -> void:
	var top := target.global_position.y - target.bounds.size.y - 36.0
	FloatingText.spawn(fx_layer, Vector2(target.global_position.x, top), I18n.t(str(buff["name"])), Monster.BUFF_COLOR, 15)

## 一只怪回了血(怪物的增益段, 任务 73): 头顶报 +N HP(同人物吃药 / 增益回血的样子和颜色)
func _on_entity_healed(entity: Entity, amount: int, _source: Entity) -> void:
	Sound.play("healed")
	var top := entity.global_position.y - entity.bounds.size.y - 20.0
	FloatingText.spawn(fx_layer, Vector2(entity.global_position.x, top), "+%d HP" % amount, RESTORED_HP, 20)

## 可破坏物碎了(和 DNF 的木桶碎裂一样): 它站的地方炸开一圈碎片, 颜色取它自己的。
## 表里给它配了碎的特效(def.visual 的 break, 任务 44)就放它: 序列帧 / Spine 播完自己没, 图 / 粒子场景活 time 秒(ArtFx)
## 掉了什么东西在地上看得到, 不另飘字
func _on_breakable_broken(breakable: Breakable, _attacker: Entity) -> void:
	if not is_instance_valid(breakable) or breakable.def == null:
		return
	Sound.play("breakable_break", breakable.foot())
	var spec: Dictionary = breakable.def.visual.get("break", {})
	if not spec.is_empty():
		ArtFx.spawn(fx_layer, breakable.foot(), spec)
		return
	if FxDB.spawn(fx_layer, breakable.foot(), "break") != null:
		return   # 特效表里配了通用的
	DebrisFx.spawn(fx_layer, breakable.foot(), breakable.def.body, breakable.def.accent, breakable.def.height)

## 用了一个消耗品: 回了的 HP / MP、开了物品栏的行、学会的技能在头上报一声(同时几句就一句一句往上叠);
## 增益 / 解异常状态 / 免疫不飘字(物品栏上面的状态条里看得到)。飘字里的话过 I18n, "+N HP" / "+N MP" 不用
func _on_item_used(def: ItemDef, result: Dictionary) -> void:
	var player := game.player
	_sound(def.sound, "potion")   # 用了消耗品的音效: 道具自己配了的, 不然 audio.json 的 potion
	var lines: Array = []   # [文字, 颜色]: 同时有好几句(回了血又回了蓝)一句一句往上叠
	if int(result.get("hp", 0)) > 0:
		lines.append(["+%d HP" % int(result["hp"]), RESTORED_HP])
	if int(result.get("mp", 0)) > 0:
		lines.append(["+%d MP" % int(result["mp"]), UiKit.MP_COLOR])
	if result.get("expand", false):
		lines.append([I18n.t("Inventory expanded"), UiKit.KEY])
	if int(result.get("reset_cooldowns", 0)) > 0:
		lines.append([I18n.t("Cooldowns reset"), UiKit.KEY])   # 重置冷却的道具(任务 67)
	if str(result.get("learn", "")) != "":
		lines.append([I18n.f("Learned %s", [I18n.t(SkillDB.skill(str(result["learn"])).display_name)]), UiKit.KEY])
	if str(result.get("amplify", "")) != "":
		lines.append([I18n.f("Red letter: %s", [ItemDB.stat_name(str(result["amplify"]))]), RED_LETTER])   # 增幅书(任务 84): Red letter: Strength
	_float_lines(lines)

## 用了一次奇遇房里的东西(治疗 / 赌一把, 见 RoomEvent.use): 回了的 HP / MP、花掉的 / 赢到的金币、挨的一下、什么都没有,
## 在人物头顶一句一句往上叠(同消耗品); 没用成的(钱不够 / 用完了 / 都是满的)原因红字(同 skill_failed)。
## 飘字里的话过 I18n, "+N HP" / "+N MP" / "+N G" / "-N HP" 不用
func _on_event_used(event: RoomEvent, result: Dictionary) -> void:
	var player := game.player
	if result.has("reason"):
		Sound.play("ui_error")   # 没用成(钱不够 / 用完了): 和点了没用的按钮一个声
		FloatingText.spawn(fx_layer, player.global_position + Vector2(0, -110.0), str(result["reason"]), UiKit.BAD, 18)
		return
	var lines: Array = []   # [文字, 颜色]: 同时有好几句(花了钱又掉了东西)一句一句往上叠
	if event.def != null:
		_sound(event.def.sound, "event")   # 事件自己配了的音效, 不然 audio.json 的 event
	else:
		Sound.play("event")
	if int(result.get("hp", 0)) > 0:
		lines.append(["+%d HP" % int(result["hp"]), RESTORED_HP])
	if int(result.get("mp", 0)) > 0:
		lines.append(["+%d MP" % int(result["mp"]), UiKit.MP_COLOR])
	var gold := int(result.get("gold", 0))
	if gold > 0:
		lines.append(["+%s G" % I18n.num(gold), ShopDB.gold_color()])
	elif gold < 0:
		lines.append(["-%s G" % I18n.num(-gold), ShopDB.gold_color()])
	if int(result.get("damage", 0)) > 0:
		lines.append(["-%d HP" % int(result["damage"]), UiKit.BAD])
	if result.get("nothing", false):
		lines.append([I18n.t("Nothing happened..."), UiKit.HINT])
	_float_lines(lines)

## 头顶同时飘几句([文字, 颜色], 消耗品 / 奇遇房的事件共用): 第一句在人物头顶 110 px 处, 后面的每句再高 LINE_GAP
func _float_lines(lines: Array) -> void:
	for i in lines.size():
		FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, -110.0 - LINE_GAP * float(i)), lines[i][0], lines[i][1], 20)

func _locate_wish(stage: String, tier: int) -> void:
	var area := WorldDB.area_of(stage)
	if area == null or not game.can_open_world_map():
		return
	if items.is_open():
		items.toggle_window()
	if game.open_world_map(area.id):
		world_map._locate_gear(stage,tier)

func _on_wish_picked(label: String, def: ItemDef) -> void:
	# 多件同时捡起时使用已有的浮字通道，不在屏幕中央排队播报。
	var height := 174 if ItemDB.rarity_rank(def.rarity) >= ItemDB.RANK_RARE else 142
	FloatingText.spawn(fx_layer,game.player.global_position + Vector2(0,-height),I18n.f("Found · %s",[label]),QuestChart.SEA,17)

## 图鉴路线追踪物品拾取。与同一件上的词条追踪分行显示。
func _on_goal_acquired(id: String) -> void:
	var rare := ItemDB.rarity_rank(ItemDB.item(id).rarity) >= ItemDB.RANK_RARE
	var title := I18n.t("Tracked gear acquired") if rare else I18n.f("Target acquired  ·  %s", [I18n.t(ItemDB.item(id).display_name)])
	FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, -142 if rare else -110), title, QuestChart.SEA, 18)

## 捡起了地上的东西: 稀有及以上在头上报物品名(和 DNF 一样, 普通的直接进包);
## 物品栏放不下、有剩下的留在地上时也提示一下。
## 飘字里有话的(下面这些)过 I18n; 伤害数字和 "+N HP" / "SP +N" / "L2" / "CRITICAL" / "Miss" 这种只有数字和缩写的不用翻译
func _on_item_picked(def: ItemDef, _taken: int, left: int) -> void:
	Sound.play("pickup")
	var head := game.player.global_position + Vector2(0, -110)
	if left > 0:
		FloatingText.spawn(fx_layer, head, I18n.t("Inventory full"), UiKit.BAD, 18)
	if ItemDB.rarity_rank(def.rarity) >= ItemDB.RANK_RARE:
		var big := ItemDB.rarity_rank(def.rarity) >= ItemDB.RANK_EPIC
		if left > 0:
			head.y -= 28.0
		FloatingText.spawn(fx_layer, head, I18n.t(def.display_name), ItemDB.rarity_color(def.rarity), 22 if big else 18)

## 捡起了地上的金币(走过去自动捡的): 在金币堆的位置报一声捡了多少。"+N G"和伤害数字一样不用翻译
func _on_gold_picked(amount: int, at: Vector2) -> void:
	FloatingText.spawn(fx_layer, at + Vector2(0, -34), "+%s G" % I18n.num(amount), ShopDB.gold_color(), 16)
	Sound.play("gold", at)

## 用指令放的技能回了一点 MP(和 DNF 一样搓出来的有奖励): 在头上报一下回了多少, 法力条的蓝色(和 "+N HP" 一个位置)
func _on_mp_refunded(amount: int) -> void:
	FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, -110), "+%d MP" % amount, UiKit.MP_COLOR, 20)

## 放了一个技能: 按配置放起手特效。判定段自带出手特效或画面时不再垫占位光环，等真正出手才亮。
## 增益技能回了血的话在头上报一下
func _on_skill_cast(def: SkillDef, _rank: int, healed: int) -> void:
	var player := game.player
	_sound(def.sound, "cast")
	Sound.voice("skill." + def.id, player.class_id)
	var cast: Dictionary = def.fx_cast
	if cast.is_empty():
		cast = FxDB.effect("cast")
	if not cast.is_empty():
		ArtFx.spawn(fx_layer, player.global_position, cast, player.facing)
	elif not def.hits.any(func(hit: Dictionary) -> bool: return not hit.get("fx", {}).is_empty() or not hit.get("visual", {}).is_empty()):
		RingFx.spawn(fx_layer, player.global_position, def.fx_color, 92.0 * def.fx_size)
	if healed > 0:
		Sound.play("healed")
		FloatingText.spawn(fx_layer, player.global_position + Vector2(0, -110), "+%d HP" % healed, Color("7cf29a"), 20)

## 想放技能没放出来(MP 不够): 头上报原因
func _on_skill_failed(_def: SkillDef, reason: String) -> void:
	FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, -110), reason, UiKit.BAD, 18)
	Sound.play("cast_fail")

## 得到了 SP(升级, 或者读了加 SP 的书): 头上报一下, 排进头顶报信的那一排里(见 _relayout); 同一帧里得了好几次并成一句
func _on_sp_gained(amount: int) -> void:
	if quest_ui.handing_in != "":
		return
	_sp_total += amount
	if _sp == null:
		_sp = FloatingText.spawn(fx_layer, game.player.global_position, "SP +%d" % amount, UiKit.KEY, 20)
	else:
		_sp.text = "SP +%d" % _sp_total
	_relayout()

## 通关了一个地牢、下一档难度解锁了(和 DNF 一样): 头顶用那一档的颜色报一下(和升级的飘字是同一排, 见 _relayout)
func _on_difficulty_unlocked(_dungeon: GameData.DungeonDef, difficulty: GameData.DifficultyDef) -> void:
	_band_spawn(I18n.f("%s difficulty unlocked", [I18n.t(difficulty.display_name)]), difficulty.color, 20, true)

## 一个区域 / 地牢开了(人物升级 / 通关之后原本锁着的开了, 见 Game._announce_unlocks): 头顶一行一行往上叠着写,
## 区域用它在大地图上的颜色。比升级 / 新难度的飘字(-142)还高一截: 清空 Boss 房那一刻这几句常常一起来, 不叠在一起
func _on_unlocks_announced(areas: Array[GameData.AreaDef], dungeons: Array[GameData.DungeonDef]) -> void:
	if quest_ui.handing_in != "":
		for entry: Variant in Array(areas) + Array(dungeons):
			quest_ui.receipt.unlocks.append(I18n.f("%s unlocked", [I18n.t(entry.display_name)]))
		return
	for a in areas:
		_band_spawn(I18n.f("%s unlocked", [I18n.t(a.display_name)]), a.color.lightened(0.5), 20, false)
	for d in dungeons:
		_band_spawn(I18n.f("%s unlocked", [I18n.t(d.display_name)]), UiKit.KEY, 20, false)

## 升级了(HP / MP 回满、SP 进技能书都在 Player 里): 脚下一圈金色光环, 头顶报一下(比 "SP +N" 高一截, 不叠在一起)。
## 不用横幅: 清空最后一个怪的时候 "ROOM CLEARED" 和升级是同一时刻。
## 同一帧里又升了一次(交任务的经验是分几次给的): 并进已经飘出来的那一句。
## 这几级里得了 TP(和 DNF 一样到了等级每级一点, 见 CharacterDB.tp_total): 接在升级那一句的上面再报一句, 同一帧里的并成一句;
## "TP +N" 和 "SP +N" 一样只有缩写和数字, 不用翻译
func _on_leveled_up(to: int, gained: int, _sp: int) -> void:
	var player := game.player
	if FxDB.spawn(fx_layer, player.global_position, "level_up") == null:
		RingFx.spawn(fx_layer, player.global_position, UiKit.KEY, 120.0)
	Sound.play("level_up")
	Sound.voice("level_up", player.class_id)
	if quest_ui.handing_in != "":
		return
	_level_gained += gained
	if _level == null:
		_level = _band_spawn(_level_text(to), UiKit.KEY, 24, true)
	else:
		_level.text = _level_text(to)
	var tp := CharacterDB.tp_total(to) - CharacterDB.tp_total(to - gained)
	if tp > 0:
		_tp_total += tp
		if _tp == null:
			_tp = _band_spawn("TP +%d" % _tp_total, UiKit.KEY, 20, true)
		else:
			_tp.text = "TP +%d" % _tp_total

## 转职 / 觉醒了(交了转职任务, 和 DNF 一样): 头顶报一声"转职为 <职业名>"——它跟着交任务的提示一起飘, 当任务提示的下一句排(接了 / 交了的上面);
## 觉醒另用横幅(和称号换档一样排队报 2.2 秒)
func _on_class_changed(id: String, awakened: bool) -> void:
	var job := JobDB.def(id)
	if job == null:
		return
	if awakened:
		_quest_notice(I18n.f("Awakened  ·  %s", [I18n.t(job.display_name)]), UiKit.KEY, 22)
		hud.queue_banner(I18n.f("AWAKENED   ·   %s", [I18n.t(job.display_name)]), UiKit.KEY, 2.2)
	else:
		_quest_notice(I18n.f("Advanced  ·  %s", [I18n.t(job.display_name)]), UiKit.KEY, 22)
	Sound.voice("awakened" if awakened else "advanced", id)

func _level_text(to: int) -> String:
	return I18n.f("LEVEL UP!  Lv.%d", [to]) if _level_gained == 1 else I18n.f("LEVEL UP!  x%d  ·  Lv.%d", [_level_gained, to])

## 特殊能力条涨满了、过热了(见 Player._check_overheat): 头顶用过热的颜色报一声; 这期间技能放不出来, 普通攻击强化
func _on_overheated(_time: float) -> void:
	FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, -110), I18n.t("Overheated"), UiKit.OVERHEAT_COLOR, 20)

## 过热时间走完、退热了: 头顶报一声(法力条的蓝)
func _on_overheat_ended() -> void:
	FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, -110), I18n.t("Cooled down"), UiKit.MP_COLOR, 18)

## 战意技与迎击共用角色背后的飘字位置，不占用正面的伤害数字。
func _on_drive_landed(phase: Player.Phase, amount: float, reserve: bool) -> void:
	var n := I18n.num(amount, 0 if is_equal_approx(amount, roundf(amount)) else 1)
	var text := I18n.f("Will +%s", [n])
	if reserve:
		text = I18n.f("Next weakness -%s s", [n])
	elif phase == Player.Phase.BLOODTHIRST:
		text = I18n.f("Bloodthirst +%s s", [n])
	elif phase == Player.Phase.WEAKENED:
		text = I18n.f("Weakness -%s s", [n])
	_show_will_gain(text)

func _on_countered(phase: Player.Phase, amount: float) -> void:
	var amount_text := I18n.num(amount, 0 if is_equal_approx(amount, roundf(amount)) else 1)
	var text := I18n.f("Counter  ·  Will +%s", [amount_text])
	if phase == Player.Phase.BLOODTHIRST:
		text = I18n.f("Counter  ·  Bloodthirst +%s s", [amount_text])
	elif phase == Player.Phase.WEAKENED:
		text = I18n.f("Counter  ·  Weakness -%s s", [amount_text])
	_show_will_gain(text)

## 与普通装备触发分开显示，避免两条反馈写在同一位置。
func _on_gear_link(kind: String, reward: String) -> void:
	var p := game.player
	var screen := game.camera.view_rect()
	var pos := p.global_position + Vector2(0, 53)
	pos.x = clampf(pos.x, screen.position.x + 166, screen.end.x - 166)
	pos.y = minf(pos.y, screen.end.y - 136)
	var words := GearLinkDB.title(kind)
	if not reward.is_empty():
		words += "  ·  " + reward
	var tag := FloatingText.spawn(fx_layer, pos, words, Color("ffe19a"), 23)
	tag.ribbon = true
	tag.z_index = 3
	tag.life = 1.0

func _on_gear_feedback(text: String) -> void:
	var p := game.player
	var screen := game.camera.view_rect()
	var pos := p.global_position + Vector2(p.facing * 110, -286)
	pos.x = clampf(pos.x, screen.position.x + 165, screen.end.x - 165)
	pos.y = maxf(screen.position.y + 106, pos.y)
	var tag := FloatingText.spawn(fx_layer, pos, text, Color("8affd6"), 20)
	tag.ribbon = true
	tag.z_index = 2
	tag.life = 0.86

func _show_will_gain(text: String, offset := 0) -> void:
	var p := game.player
	var screen := game.camera.view_rect()
	var pos := p.global_position + Vector2(-p.facing * 164, -106 + offset)
	pos.x = clampf(pos.x, screen.position.x + 130, screen.end.x - 130)
	var note := FloatingText.spawn(fx_layer, pos, text, UiKit.KEY, 24)
	note.z_index = 2
	note.life = 1.05
	note.ribbon = true

## 战意涨满了、进渴战了(见 Player._check_bloodthirst): 头顶用渴战的颜色报一声
func _on_bloodthirst_started(_time: float) -> void:
	FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, -110), I18n.t("Bloodthirst"), UiKit.BLOODTHIRST_COLOR, 20)

## 渴战时间走完、进虚弱了: 头顶用虚弱的颜色报一声
func _on_weakened(_time: float) -> void:
	FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, -110), I18n.t("Weakened"), UiKit.WEAKENED_COLOR, 18)

## 虚弱时间走完、回正常了: 头顶报一声(法力条的蓝, 同退热)
func _on_weakness_ended() -> void:
	FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, -110), I18n.t("Recovered"), UiKit.MP_COLOR, 18)

## 渴战中打中一下、吸回了血(见 Player._drink): 人物头顶飘回了多少 HP, 回血的绿、字小一号(每一下都有, 别太抢眼)。
## 比别的报信低一行: 把条打满之后紧接着的那几下, "Bloodthirst" 还在头顶飘着, 一样高会叠成一团。
## "+N HP" 和消耗品的一样不用翻译
func _on_relic(id: String) -> void:
	var origin := game.player.global_position+Vector2(-game.player.facing*82,-142)
	FloatingText.spawn(fx_layer,origin,JewelDB.title(id),JewelDB.tone(id),17).ribbon = true

func _on_ward_spent(amount: int, boost: int) -> void:
	var line := I18n.f("Shield −%d   Heavy +%d%%",[amount,boost])
	FloatingText.spawn(fx_layer,game.player.global_position+Vector2(0,-182),line,Color("ffca79"),18)

func _on_star_paid(amount: int) -> void:
	var text := "−%d HP" % amount if game.player.stat_bonuses.has("pact_life") else I18n.f("Pact  −%d HP",[amount])
	FloatingText.spawn(fx_layer,game.player.global_position+Vector2(0,-102),text,UiKit.BAD,16)

func _on_star_guarded(amount: int) -> void:
	FloatingText.spawn(fx_layer,game.player.global_position+Vector2(0,-142),I18n.f("Guard  +%d",[amount]),UiKit.MP_COLOR,16)

func _on_lifestealed(amount: int) -> void:
	FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, -84), "+%d HP" % amount, RESTORED_HP, 16)

## 放了重置冷却的技能(见 Player._cast_skill): 头顶报一声别的技能的冷却都回来了, 金色
func _on_cooldowns_reset(_count: int) -> void:
	FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, -110), I18n.t("Cooldowns reset"), UiKit.KEY, 20)

## 放了强力法术(见 Player._cast_skill): 头顶报一句消耗掉的魔法纹章是哪几种、各几枚("Sigil burst  ·  Fire x2  ·  Ice"), 金色。
## 有组合时显示生效的招式名，后面仍按属性表顺序显示消耗。
func _on_sigils_burst(def: SkillDef, mix: Dictionary) -> void:
	var parts: PackedStringArray = PackedStringArray()
	for i in ItemDB.ELEMENTS.size():
		var n := int(mix.get(ItemDB.ELEMENTS[i], 0))
		if n <= 0:
			continue
		parts.append(ItemDB.element_name(i) if n == 1 else "%s x%d" % [ItemDB.element_name(i), n])
	var form: Dictionary = def.weaves.get(SkillDB.weave_key(mix), {})
	var spent := "  ·  ".join(parts)
	var label := I18n.f("Sigil burst  ·  %s", [spent]) if form.is_empty() else I18n.t(form.name) + "  ·  " + spent
	FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, -269), label, UiKit.KEY, 18)

## 穿不上一件装备(等级不够): 头上报原因
func _on_item_blocked(_def: ItemDef, reason: String) -> void:
	FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, -110), reason, UiKit.BAD, 18)

## 身上一件装备磨到 0 了(和 DNF 一样磨损了属性失效): 头顶红字报是哪一件, 提醒去修
func _on_gear_worn_out(stack: ItemStack) -> void:
	var name := stack.prefix() + I18n.t(stack.def.display_name)
	FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, -110), I18n.f("%s worn out", [name]), UiKit.BAD, 18)

## 头顶报信的飘字: 一帧里飘了哪几句(帧末清空)。一帧里飘了几句就排几行、一句压不着一句: 每多一句整排重摆(_relayout)
##   - 任务 / 成就的提示(_quest_notices 句): 前两句在最低处——和喝药回血的一个高度(-110)、再上一行(-136); 第三句起排到最上面(_quest_notice)
##   - 得了 SP 的那一句(_sp)、升级 / 新难度(_level / _band_low): 清空 Boss 房那一刻先看见的是升级, 所以没有任务提示的时候照旧是
##     SP 在 -110、升级 / 新难度在 -142; 上面有任务提示就让过去(见 _band_drop), 一帧里飘了几句就叠几行
##   - 区域 / 地牢开了的报信(_band): 接在升级的上面, 一行一句
## 交了任务 / 达成了成就会发奖: 同一帧里升级、开区域是常事, 所以排布只认这一帧里已经飘出来的句子
var _quest_notices := 0
var _sp: FloatingText = null
var _sp_total := 0
var _level: FloatingText = null
var _level_gained := 0
## 升级带了 TP 的那一句(排在升级的上面); 同一帧里升了几次得的 TP 并进它
var _tp: FloatingText = null
var _tp_total := 0
var _band_low: Array[FloatingText] = []
var _band: Array[FloatingText] = []

## 一行飘字的高度; SP 那一句和升级那一句隔开的距离(-110 / -142); 升级和解锁的报信隔开的距离(-142 / -170);
## 这一排一句都没飘的时候按"一句升级 + 三行解锁"给任务的第三句起留地方(28 + 26 x 2)
const LINE := 26.0
const SP_TO_LEVEL := 32.0
const LEVEL_TO_UNLOCK := 28.0
const RESERVED := 80.0

func _process(_delta: float) -> void:
	if not Game.dev_mode and (items.is_open() or character_ui.is_open()):
		WardrobeTrim.arrange()
	_quest_notices = 0
	_sp = null
	_sp_total = 0
	_level = null
	_level_gained = 0
	_tp = null
	_tp_total = 0
	_band_low.clear()
	_band.clear()

## 升级 / 新难度那一句(排)从 -142 起要让出几行: 让过任务提示的后一句(第一句和 -142 本来就错开), 它下面还有得了 SP 的那一句的话再多一行
func _band_drop() -> int:
	var low := mini(_quest_notices, 2)
	return maxi(low - 1, 0) + (1 if _sp != null and low > 0 else 0)

## 飘一句升级 / 新难度(low = true)或者区域 / 地牢开了的报信(low = false), 返回它
func _band_spawn(text: String, color: Color, size: int, low: bool) -> FloatingText:
	var f := FloatingText.spawn(fx_layer, game.player.global_position, text, color, size)
	if low:
		_band_low.append(f)
	else:
		_band.append(f)
	_relayout()
	return f

## 整排重摆: SP 在最下面(升级的下一行), 升级 / 新难度从 -142(让出几行再往上)起一句一行, 解锁的报信接在后面(和升级隔 28);
## 这一帧只有解锁的报信、没有升级 / 新难度的(交任务开出的区域): 解锁的头一行自己排在升级的位置上(交任务的提示在 -110 / -136, 它隔一行)
func _relayout() -> void:
	var feet := game.player.global_position
	var y := -142.0 - LINE * float(_band_drop())
	if _sp != null:
		_sp.position = feet + Vector2(0.0, y + SP_TO_LEVEL)
	for f in _band_low:
		f.position = feet + Vector2(0.0, y)
		y -= LINE
	if _band_low.is_empty():
		for f in _band:
			f.position = feet + Vector2(0.0, y)
			y -= LINE
	else:
		y += LINE - LEVEL_TO_UNLOCK
		for f in _band:
			f.position = feet + Vector2(0.0, y)
			y -= LINE

## 这一排最高的一行离脚底多高(负数)。一句都没飘的时候就是 -142(任务提示的第三句起另外留地方, 见 _quest_notice)
func _band_top() -> float:
	var top := -142.0 - LINE * float(_band_drop())
	if not _band_low.is_empty():
		top -= LINE * float(_band_low.size() - 1)
	if not _band.is_empty():
		top -= (LEVEL_TO_UNLOCK if not _band_low.is_empty() else 0.0) + LINE * float(_band.size() - 1)
	return top

## 任务 / 成就的提示(接了 / 交了任务、达成了成就): 同一帧里一句一句往上叠。前两句在最低处(-110 / -136), 升级 / 解锁那一排给它们让路;
## 第三句起跳到那一排的上面——它一句都没飘的时候也让开它可能有的样子(一句升级 + 三行解锁, 原来就是从 -248 起; 那是 RESERVED)
func _quest_notice(text: String, color: Color, size: int) -> void:
	var index := _quest_notices
	_quest_notices += 1
	_relayout()
	var y := -110.0 - LINE * float(index)
	if index >= 2:
		y = minf(_band_top() - LINE, -142.0 - LINE * float(_band_drop()) - RESERVED) - LINE * float(index - 2)
	FloatingText.spawn(fx_layer, game.player.global_position + Vector2(0, y), text, color, size)

## 接了一个任务(在 NPC 那儿): 头顶报一声, 用任务种类的颜色
func _on_quest_accepted(id: String) -> void:
	Sound.play("quest")
	var q := QuestDB.quest(id)
	if q != null:
		if quest_ui.talk_open() and quest_ui.receipt != null:
			return
		_quest_notice(I18n.f("Quest accepted  ·  %s", [I18n.t(q.display_name)]), UiKit.quest_color(q.kind), 18)

## 交了一个任务: 头顶报一声, 得了什么(经验 / 金币 / 道具)再上一行。任务给的道具的名字已翻译, "+N EXP" / "+N G" 不用
func _on_quest_completed(id: String, rewards: Dictionary) -> void:
	var q := QuestDB.quest(id)
	if q == null:
		return
	Sound.play("quest")
	if quest_ui.handing_in == id:
		return
	_quest_notice(I18n.f("Quest completed  ·  %s", [I18n.t(q.display_name)]), UiKit.GOOD, 20)
	var lines := QuestDB.reward_lines(rewards, true)
	if not lines.is_empty():
		_quest_notice("   ".join(lines), ShopDB.gold_color(), 16)

## 达成了一个成就: 头顶报一声(金色的); 称号换了档另用横幅, 见 _on_stage_changed
func _on_achievement_unlocked(ach: AchievementDef) -> void:
	_quest_notice(I18n.f("Achievement  ·  %s", [I18n.t(ach.display_name)]), UiKit.KEY, 20)

## 成就的称号换了档(和 DNF 一样有提示): 横幅报 2.2 秒。正显示着的横幅(通关 / 清空房间)不顶掉, 排在它后面
func _on_stage_changed(stage: int) -> void:
	hud.queue_banner(I18n.f("ACHIEVEMENT   ·   %s", [I18n.t(AchievementDB.stages()[stage].name)]), UiKit.KEY, 2.2)
