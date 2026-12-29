class_name BattleSpace
extends Node
## 碰撞管理器: 汇总所有实体与地形, 执行碰撞规则。
## 没有使用 Godot 物理引擎, 规则全部在这里显式实现, 方便调试和以后扩展。
##
##   高速击退的撞人检查只查询实际扫过的区间。hit_motion 是提示信号，不触发伤害或装备。
##   攻击命中: 这一段在地上的范围(矩形 / 圆 / 椭圆, HitArea)碰到目标的受击圆(圆心 = 脚底), 并且判定的高度和目标身体的高度重合(_resolve_hits, Hitbox.reaches;
##             任务 64: 老规则"同一个纵深格 + 判定框和包围盒相交"是它的简化); 死了 / 无敌的(起身期间)目标打不到
##   命中 / 暴击(和 DNF 一样): 碰到了还要掷命中率(100 + 攻方命中率 - 目标回避率 - 等级压制, 见 Entity.hit_chance), 没掷过就是 Miss:
##             什么都不发生, 发 hit_missed; 掷过了再掷暴击(物理 / 魔法分开, 见 Entity.crit_chance), 暴击的伤害 x 1.5 起(物理 / 魔法伤害都会暴击);
##             目标的暴击抗性从暴击率里扣(任务 78, Entity.crit_roll_chance)。蚀血石与定心最后禁用暴击，连灼烧加成也不能绕过。
##   伤害: 判定框的伤害按攻击者的攻击力放大, 再按目标的防御力减免, 带属性的再乘属强, 打中了背对着自己的 / 空中的目标再乘背击 / 浮空的加成(任务 78, Hitbox.bonus_mult),
##             暴击最后乘暴击伤害(暴击的乘数是最后一步; Hitbox.damage / Entity.damage_taken);
##             目标带着对得上的护盾时先从盾值里扣、扣完的部分才掉 HP(Entity._absorb, 任务 54), hit_landed 的 damage 是实际掉的 HP
##   护盾: 结算一下之前先记下它被哪种护盾挡着(Entity.shield_against)——把护盾打碎的那一下也算它挡着的: 没有受击反应, 它带的减益 / 控制类异常状态也上不了
##   双珠共鸣只给无盾且实际扣血的怪物直击记账，击破护盾的当次仍被格挡。
##   减益: 打中了之后判定段上带减益的给目标上(Entity.apply_debuff), 发 debuff_applied; 被魔法护盾挡着的魔法那一下带的减益上不了
##   异常状态(和 DNF 的灼烧 / 眩晕一样): 打中了之后判定段上带异常状态的掷发动几率(Entity.try_ailment, 几率看目标的抗性和等级), 上了发 ailment_applied;
##     持续伤害到节拍掉一跳, 发 ailment_ticked(不算打中); 被护盾挡着的那一下带的控制类异常状态不上(魔法护盾 / 物理护盾 = 霸体), 魔法的持续伤害不掉血;
##     没打中(Miss)的那一下不算打中, 但睡着的照样醒(任务 83, Entity.wake_up)
##   属性自带的附加效果(任务 66 / 77, character.json 的 combat.element.effects): 人物这一边带属性的攻击、怪物这一边写了 element_effects 的招(AttackDef), 打中了再掷
##     这种属性的那一块——火灼烧 / 冰霜冻和冻结 / 光眩晕 / 暗穿透魔法护盾, 段上自己写了同一种异常状态的不再掷; 火的"打灼烧中的目标加暴击率"照同一条分人物 / 怪。
##     带几种属性的(技能自己的几种 / 并上了属性攻击, 任务 82)每一种的那一块都掷(Hitbox.elements)
##   可破坏物(和 DNF 地牢里的木桶 / 罐子一样, 见 Breakable): 常规容器接受人物一方攻击(人物 / 召唤物 / 他们的飞行物 / 持续区域),
##             守钟者第一锤能砸碎箱桶和震落悬钟，怪物专门瞄准的弹道能打破指定的油桶 / 爆桶，普通招式仍穿过容器。不掷命中(必中)、不暴击、不顿帧、不算"打中"(没有 hit_landed, 不进命中统计);
##             判定框要碰到它的受击圆并且高度够得着(持续区域 = 它的受击圆碰到区域), 一个判定框对它只算一下 (_resolve_breakable);
##             一个判定框先碰可破坏物、再碰实体: 不穿透的飞行物碰上它就到此为止
##   陷阱(和 DNF 的地刺一样, 见 Trap): 房间里的东西, 到时候 / 被人物踩上去弹出来伤人。计时在这里走(_tick_traps, 排在实体和判定框之后):
##             常规陷阱只伤人物这一边。环境机关结算双方，同帧重叠只取较重的一次，踩油减速。受击圆碰到范围里就算(任务 75); 不掷命中、不暴击、不算"打中"(没有 hit_landed / hit_taken), 发 trap_triggered / trap_hit
##   连击数(和 DNF 右上角的 hit 计数一样): 人物这一边每打中一下(就是下面记进 hits_dealt 的那一下)加一, 最后一下之后 combat.combo.timeout 秒
##             不再打中就归零(规则在 ComboCounter, 数在 combo; 走表在 _physics_process, 排在结算之后; 换地点由 main.gd 归零)
##   读条(和 DNF 的读条技能一样, 任务 70): 一招写了读条时间的先站着读条, 读完动作才开始(规则在 Entity)。读条期间被控制——挨了有受击反应的一下、
##             被上了控制类异常状态——就断: 发 cast_broken, 界面在施法条上报一声(霸体的不断); MP / 冷却照扣
##   击退撞碎裂墙 / 冰柱，地面火点油、冰灭火。场景冲击按环境机关结算，不产生额外的攻击命中。
##   地形卡位: 脚底占地区域不能进入障碍的占地区域     (Entity._move 通过 first_obstacle 查询)
##   人物 / 怪物之间不卡位; 攻击只在纵向 / 横向 / 高度都够得着的时候命中(见上面"攻击命中"), 隔得远的即使在屏幕上重叠也不打。
##   持续区域不看高度: 受击圆碰到它的椭圆的目标都算(Hitbox.area)。
##   判定框都挂在放出去的东西身上(Hazard: 近身判定的 Strike / 飞行物 / 持续区域), 实体自己身上没有: 一段判定到了时刻由
##     相向弹道先由 ShotClash 检查，截击只消耗真正相交的弹。
##     Entity._release 放一个出来, 按放出来的先后结算(_resolve_hits)。近身判定放出去之后不动(静止的弹幕), 地上的范围是放出它那一刻施放者脚底上的那一块
##
## entities / obstacles / hazards / breakables / traps 是登记表: 实体和障碍进入场景树时登记(Entity / Obstacle 自己调用), 离开场景树时注销;
## 技能放出去的东西(Hazard)也一样; 可破坏物碎了的那一刻就从登记表里注销(它立刻不挡路了, 见 Breakable._break)。它们的判定挂在它们自己身上, 攻击者还是施放的那个人。
## 不用每个物理帧重新扫分组: queue_free() 的节点要到下一帧物理步末尾才真正释放, 扫出来的快照会在这段时间里
## 留着已经释放的节点, 调试绘制和地形查询直接遍历列表就会出错(脱离编辑器运行时直接崩溃)。
## 登记表里永远只有活着的节点, 任何时刻都可以直接遍历。

## 打中了: damage = 目标实际掉的 HP(防御已经算进去); 这一下是不是暴击看 hitbox.is_crit(target)
signal hit_landed(attacker: Entity, target: Entity, hitbox: Hitbox, damage: int)
## 战斗评价读取命中前的浮空快照、破招结算和撞击来源。破盾、免疫、无实际扣血不计。
signal direct_landed(p: Player, target: Monster, box: Hitbox, was_airborne: bool)
signal forced_contact(target: Monster, action: Dictionary, wall: bool)
## 挑飞后真正着地的一次反馈，不再结算伤害 / 连击。
signal slam_landed(target: Entity)
## 每个物理事件只报一次，独立于伤害、连击与装备触发。
signal hit_motion(target: Monster, event: HitPhysics.Event)
## 油火被寒气扑灭，界面只播一次蒸汽。
signal oil_quenched(at: Vector2)
## 没打中(和 DNF 的 Miss 一样): 命中率没掷过, 目标什么都不掉, 只发这一个信号
signal hit_missed(attacker: Entity, target: Entity, hitbox: Hitbox)
## 减益落在目标身上了(打中了之后): debuff = {"name", "time", "stats"}(见 SkillDB.debuff), source = 谁上的
signal debuff_applied(target: Entity, debuff: Dictionary, source: Entity)
## 异常状态落在目标身上了(打中了、发动几率掷过了之后): kind = 哪一种(data/ailments.json 的 id), source = 谁上的
signal ailment_applied(target: Entity, kind: String, source: Entity)
## 持续伤害掉了一跳(见 Entity._dot_tick): damage = 这一跳掉了多少 HP。不算"打中": 没有 hit_landed / hit_taken
signal ailment_ticked(target: Entity, kind: String, source: Entity, damage: int)
## 一个护盾吸收了一下伤害的一部分 / 全部(见 Entity._absorb): kind = 哪种护盾(CharacterDB.Shield), amount = 这一下吸收了多少。
## 一个实体的护盾碎了: 最后一层用完了(时间到了自己没的不发); 一层碎了还有层在的是下面那一个。都是每个实体自己的信号汇总出来的(人物 / 怪 / 召唤物都有), 界面只连这一处
signal shield_absorbed(entity: Entity, kind: int, amount: int)
signal shield_broken(entity: Entity, kind: int)
## 一个护盾的一层碎了、还有层在(任务 80, 见 Entity._absorb): left = 还剩几层。界面在挨打的那位头顶报一声
signal shield_layer_broken(entity: Entity, kind: int, left: int)
## 一只怪出了一个技能(不是普攻, 见 Monster._use_move): 界面在它头顶报技能名
signal monster_skill(monster: Monster, skill: MonsterDef.Skill)
## 人物这一边的一个实体放出了一个技能(人物自己的 skill_cast, 见 Player._skill_goes_off; 读条的读完才算): 怪物听着它反应——
## 触发条件里写了 foe_cast 的招在这之后的一段窗口里出得了(无色感应那种, 任务 73, 见 Monster._on_foe_cast)
signal foe_skill_cast(caster: Entity)
## 怪物的增益段落在同队的实体身上了(任务 73, 见 Monster._support): buff = {"name", "time", "stats"}(见 MonsterDB), source = 谁放的。界面在目标头顶飘它的名字
signal buff_applied(target: Entity, buff: Dictionary, source: Entity)
## 一个怪回了血(怪物的增益段, 任务 73): amount = 实际回了多少。界面在它头顶报 +N HP
signal entity_healed(entity: Entity, amount: int, source: Entity)
## 一个实体的读条被打断了(任务 70: 读条期间挨了有受击反应的一下 / 被上了控制类异常状态, 见 Entity._break_cast): 界面在施法条上报一声。
## 人物和怪的都有, 由 BattleSpace 汇总
signal cast_broken(entity: Entity, def: AttackDef)
## 可破坏物被人物一方的判定框、守钟者落锤或专瞄它的怪物弹道打了一下(每一下都发, 在 Breakable.take_hit 之前; 不算"打中": 没有 hit_landed)。
## 不穿透的飞行物听它: 和打中人一样, 到此为止(见 Projectile)
signal breakable_hit(attacker: Entity, hitbox: Hitbox, breakable: Breakable)
## 可破坏物碎了(挨够了打几下碎): 界面在它站的地方放碎片(见 main.gd)。掉落和不挡路在 Breakable._break 里
signal breakable_broken(breakable: Breakable, attacker: Entity)
## 一个实体死了(人物的 / 怪物的都算; 每个实体自己的 died 从这里汇总出来, 任务日志听着记数)
signal entity_died(entity: Entity)
## 哪个实体放出了一段判定(它自己的 fx_released 汇总出来的; 怪是动态生成的, 界面只连这一处): 这一段配了特效的话界面在这时放(见 main.gd)
signal fx_released(entity: Entity, def: AttackDef)
## 哪个实体放出了一个近身判定(它自己的 attack_active 汇总出来的, 人物 / 怪 / 召唤物的都有): 界面放这一段的声音和挥砍的特效(见 main.gd)
signal attack_active(entity: Entity, hitbox: Hitbox)
## 一个实体的 Spine 动画里打的事件到了(它自己的 anim_event 汇总出来的, 任务 53): name = 音效名(事件 sfx:<音效名> 的那一段), 界面放声音(见 main.gd)
signal anim_event(entity: Entity, name: String)
## 陷阱弹出来了(进了弹着的状态, 见 Trap): 界面放声音 / 特效(见 main.gd)
signal trap_triggered(trap: Trap)
## 陷阱伤到了人物这一边的实体: damage = 它实际掉的 HP(防御已经算进去)。不算"打中": 没有 hit_landed / hit_taken
signal trap_hit(target: Entity, trap: Trap, damage: int)

## 调试绘制(按 F1 开关, 画的东西见 DebugOverlay 的文件头): 画分格 / 判定框 / 包围盒, Spine 的实体同时画出骨架(运行库的 debug_bones)。
## 怎么改都一样(按 F1 / 截图脚本直接写): 每个实体跟着换, 场景树的"显示碰撞形状"跟着开关(见 _sync_debug_draw)
@export var debug_draw := true:
	set(on):
		debug_draw = on
		_sync_debug_draw()

## 场景树里的全部实体 / 地形障碍 / 技能放出来的东西 / 还没碎的可破坏物
var entities: Array[Entity] = []
var obstacles: Array[Obstacle] = []
var hazards: Array[Hazard] = []
## 还没碎的可破坏物(挡路的那些同时在 obstacles 里)
var breakables: Array[Breakable] = []
## 房间里的陷阱(不挡路、不计入清房; 计时在这里走)
var traps: Array[Trap] = []
var fx_layer: Node2D = null
## 调试: "判定框够不着却没有命中"的标记 {pos, ttl, text}: 横向和高度都够得着、只是纵深上没碰到受击圆的画 "Y MISS", 命中率没掷过的画 "MISS"
var depth_misses: Array[Dictionary] = []
var depth_miss_count := 0
var hits_dealt := 0
var hits_taken := 0
## 人物打空的次数 / 怪打人物落空的次数(人物躲开的)
var misses_dealt := 0
var misses_dodged := 0
## 连击数(见 ComboCounter): 人物这一边打中了几下、还有多久归零
var combo := ComboCounter.new()

## 在 _enter_tree 而不是 _ready 里加入分组: 所有实体的 _ready 都晚于整棵树的 enter_tree,
## 这样 Entity._ready() 里一定能通过 "battle_space" 分组找到这个节点
func _enter_tree() -> void:
	add_to_group("battle_space")
	_sync_debug_draw()

## 调试绘制换了(或者刚进了场景树): 每个实体跟着换; 场景树的"显示碰撞形状"(SceneTree.debug_collisions_hint)跟着开关。
## Spine 的运行库画骨架的条件是"在编辑器里, 或者运行着的游戏开着这一项"——光设节点的 debug_bones 是不画的。
## 本项目不用 Godot 的物理, 开着它没有别的东西会画出来
func _sync_debug_draw() -> void:
	if not is_inside_tree():
		return
	get_tree().debug_collisions_hint = debug_draw
	for e in entities:
		e.set_debug_bones(debug_draw)

func _physics_process(delta: float) -> void:
	_resolve_hits()
	_tick_traps(delta)
	combo.tick(delta)   # 排在结算之后: 打中的那一帧窗口是满的

func _process(delta: float) -> void:
	for ob in obstacles:
		if ob.masonry != null and ob.is_visible_in_tree():
			ob.update_cover(entities)
	for i in range(depth_misses.size() - 1, -1, -1):
		depth_misses[i]["ttl"] -= delta
		if depth_misses[i]["ttl"] <= 0.0:
			depth_misses.remove_at(i)

func register_entity(e: Entity) -> void:
	if not entities.has(e):
		entities.append(e)
		if not e.died.is_connected(_on_entity_died):
			e.died.connect(_on_entity_died)
		if not e.fx_released.is_connected(_on_fx_released):
			e.fx_released.connect(_on_fx_released)
		if not e.attack_active.is_connected(_on_attack_active):
			e.attack_active.connect(_on_attack_active)
		if not e.anim_event.is_connected(_on_anim_event):
			e.anim_event.connect(_on_anim_event)
		if not e.shield_absorbed.is_connected(_on_shield_absorbed):
			e.shield_absorbed.connect(_on_shield_absorbed)
		if not e.shield_broken.is_connected(_on_shield_broken):
			e.shield_broken.connect(_on_shield_broken)
		if not e.shield_layer_broken.is_connected(_on_shield_layer_broken):
			e.shield_layer_broken.connect(_on_shield_layer_broken)
		if not e.cast_broken.is_connected(_on_cast_broken):
			e.cast_broken.connect(_on_cast_broken)

func _on_entity_died(entity: Entity) -> void:
	entity_died.emit(entity)

func _on_cast_broken(entity: Entity, def: AttackDef) -> void:
	cast_broken.emit(entity, def)

## 人物放出了一个技能(Player._skill_goes_off 调): 转发 foe_skill_cast(怪物不直接连人物的——人物换房间 / 换地点, 这一个节点一直在)
func note_skill_cast(caster: Entity) -> void:
	foe_skill_cast.emit(caster)

func _on_fx_released(entity: Entity, def: AttackDef) -> void:
	fx_released.emit(entity, def)

func _on_attack_active(entity: Entity, hitbox: Hitbox) -> void:
	attack_active.emit(entity, hitbox)

func _on_anim_event(entity: Entity, name: String) -> void:
	anim_event.emit(entity, name)

func _on_shield_absorbed(entity: Entity, kind: int, amount: int) -> void:
	shield_absorbed.emit(entity, kind, amount)

func _on_shield_broken(entity: Entity, kind: int) -> void:
	shield_broken.emit(entity, kind)

func _on_shield_layer_broken(entity: Entity, kind: int, left: int) -> void:
	shield_layer_broken.emit(entity, kind, left)

func unregister_entity(e: Entity) -> void:
	entities.erase(e)

func register_obstacle(o: Obstacle) -> void:
	if not obstacles.has(o):
		obstacles.append(o)

func unregister_obstacle(o: Obstacle) -> void:
	obstacles.erase(o)

func register_hazard(h: Hazard) -> void:
	if not hazards.has(h):
		hazards.append(h)

func unregister_hazard(h: Hazard) -> void:
	hazards.erase(h)

func register_breakable(b: Breakable) -> void:
	if not breakables.has(b):
		breakables.append(b)

func unregister_breakable(b: Breakable) -> void:
	breakables.erase(b)

func register_trap(t: Trap) -> void:
	if not traps.has(t):
		traps.append(t)

func unregister_trap(t: Trap) -> void:
	traps.erase(t)

## 陷阱走一步(见 Trap.tick): 排在实体和判定框之后, 所以伤的是人物这一帧走完之后站的地方
func _tick_traps(delta: float) -> void:
	if traps.is_empty():
		return
	# 爆桶可能产生新机关。只推进这帧开始时已有的，第二只桶也得走完整引信。
	var strongest: Dictionary = {}
	for t: Trap in traps.duplicate():
		if t.is_queued_for_deletion():
			continue
		t.tick(delta)
		if not (t is EnvironmentTrap and t.pulsing):
			continue
		for target in entities:
			if target.arena != t.arena or target.is_dead() or (target is Monster and target.is_gone()) or not t._touches(target):
				continue
			if t.def.environment == "relay" and t._struck.has(target):
				continue
			var earlier: Trap = strongest.get(target)
			if earlier == null or t.damage_on(target) > earlier.damage_on(target):
				strongest[target] = t
	for target: Entity in strongest:
		var t: Trap = strongest[target]
		if not t.is_queued_for_deletion():
			if t.def.environment == "relay":
				t._struck[target] = true
			var damage := target.take_trap_hit(t)
			if damage > 0:
				trap_hit.emit(target, t, damage)

## 多块减速地面重叠取最强的一块，永远不叠乘。
func ground_speed(target: Entity) -> float:
	var speed := 1.0
	for t in traps:
		if t is EnvironmentTrap and t.def.slow > 0.0 and t.arena == target.arena and t.state == Trap.State.FIRE and not t.is_queued_for_deletion() and t._touches(target):
			var slow := t.def.slow
			if t is RegionalTerrain and t.def.environment == "sand":
				slow *= t.sunk(target)
			speed = minf(speed, 1.0 - slow)
	return speed

## 地面影响只改变这帧的步速，不改攻击的击退量。所有位移仍经过实体原有的墙体和边界检测。
func floor_velocity(target: Entity, delta: float) -> Vector2:
	var walk := target.velocity
	if traps.is_empty():
		return walk
	walk *= ground_speed(target)
	for t in traps:
		if t is RegionalTerrain and t.arena == target.arena and not t.is_queued_for_deletion():
			walk = t.adjust_walk(target, walk, delta)
	return walk

## 清场即撤掉剩余环境伤害，未打破的桶在拾取战利品时也不会再炸。
func clear_environment(arena: Arena) -> void:
	for t in traps:
		if t is EnvironmentTrap and t.arena == arena:
			t.queue_free()
	for b in breakables:
		if b.arena == arena and b.def.spill != null:
			b.disarmed = true

## 只在高速击退时查询。用脚底圆扫过的线段找本房间最早的接触点，已经重叠、错层、隔空或
## 同时挨了范围攻击的怪不接力。只传递动量，不再造一次命中或递归击退。
func first_body(m: Monster, start: Vector2) -> Monster:
	var best: Monster
	var path := m.global_position - start
	var length := path.length()
	var axis := path.normalized()
	var nearest := INF
	var band := m.body_band()
	for e in entities:
		if not e is Monster or e == m or e.arena != m.arena or e.team != m.team or e.is_queued_for_deletion():
			continue
		var other := e as Monster
		if other.rank == Monster.Rank.BOSS or other.is_dead() or other.is_invincible() or other.has_super_armor() or other.is_disabled() or other.is_airborne():
			continue
		var body := other.body_band()
		if band.x >= body.y or body.x >= band.y:
			continue
		var gap := other.global_position - start
		var radius := other.circle_radius() + m.circle_radius()
		var span := radius * radius - pow(gap.cross(axis), 2)
		if span <= 0:
			continue
		var distance := gap.dot(axis) - sqrt(span)
		if distance >= 0 and distance <= length and distance < nearest:
			nearest = distance
			best = other
	return best

## 横向撞击由 Entity 在分轴贴边时报告，只认可击退或重型怪真正冲到目标处。走路、冲刺、风道和玩家自身都不会拆墙。
func crash_into(target: Entity, obstacle: Obstacle, pushed: bool) -> bool:
	if target.team != Entity.Team.MONSTER or target.is_dead() or not obstacle is Breakable:
		return false
	var block := obstacle as Breakable
	if block.arena != target.arena or block.disarmed or not block.brittle():
		return false
	var ram: bool = not pushed and target is Monster and target.tactics != null and target.tactics.ram_contact(block)
	if not pushed and not ram:
		return false
	var cause: Dictionary = target.motion.cause if pushed and target is Monster else {}
	block.take_hit(target if ram else null, block.left, cause)
	return true

## 只响应覆盖地面的判定。混合属性优先灭火，避免一次判定一边浇灭又一边点燃。
func _react_oil(hitbox: Hitbox, arena: Arena) -> void:
	var elements := hitbox.elements()
	if elements.is_empty():
		return
	for t in traps:
		if not t is EnvironmentTrap or t.arena != arena or t.is_queued_for_deletion() or t.def.environment not in ["oil", "burn"]:
			continue
		if AttackDef.Element.ICE in elements:
			if t.def.environment == "burn" and t.catches(hitbox):
				t.quench()
		elif AttackDef.Element.FIRE in elements and t.def.environment == "oil" and t.catches(hitbox):
			t.ignite(hitbox.action)
			# 主动瞄准油迹的单发弹点火即用掉，同帧不再对落点上的人结算一次直击。
			if hitbox.carrier is Projectile and hitbox.carrier.scenery != null and hitbox.carrier.scenery.target == t:
				hitbox.carrier.vanish()

## 地形查询: 返回第一个占地区域与 rect 相交的障碍(没有则返回 null)
func first_obstacle(rect: Rect2) -> Obstacle:
	for obstacle in obstacles:
		if rect.intersects(obstacle.footprint()):
			return obstacle
	return null

## 掷一次"打不打得中"(命中率见 Entity.hit_chance)
func roll_hit(attacker: Entity, target: Entity) -> bool:
	return randf() * 100.0 < attacker.hit_chance(target)

## 攻击命中规则。地城里有多个房间, 分格用的是判定框所在的那块场地(Hazard.arena)。
## 判定框都在放出去的东西身上, 按登记的先后结算: 谁的判定先放出来谁先
func _resolve_hits() -> void:
	ShotClash.resolve(self)
	for h in hazards:
		if not h.hitboxes.is_empty() and h.arena != null:
			_resolve(h.hitboxes, h.arena, h.freezes_caster)

## 结算一份判定框(boxes, 都在 arena 这块场地上)。每个判定框的攻击者是 Hitbox.attacker, 位置 / 朝向取 Hitbox.carrier。
## freeze = 打中了让攻击者顿帧: 近身判定的判定框是(Hazard.freezes_caster, 人就在跟前), 飞行物 / 持续区域的不是(施放的人不在跟前)。
## 结算的中途 boxes 可能被改(打中就炸的飞行物把自己的判定撤了、目标把手里带着判定的攻击作废了), 所以倒着按序号走。
## 一个判定框先碰可破坏物、再碰实体(_resolve_breakable): 不穿透的飞行物碰上可破坏物就到此为止, 不再拿它打人。
## 下面那个"once 就撤"在实体循环的后面: 持续区域的一个节拍, 这一轮里够得着的目标都结算过了才撤(挨个都算, 见 Hitbox.once);
## pulse_only 的空拍也撤，其余的打中了人才撤——没人 / 全 Miss 的时候留着, 下一步走进来的当场挨这一下(那个目标自己只掷一次)
func _resolve(boxes: Array[Hitbox], arena: Arena, freeze: bool) -> void:
	for i in range(boxes.size() - 1, -1, -1):
		var hitbox := boxes[i]
		var attacker := hitbox.attacker
		if attacker.team == Entity.Team.PLAYER:
			_resolve_breakable(hitbox, arena)
		elif hitbox.carrier is BellKeeper and hitbox == hitbox.carrier.hammer_hit:
			_resolve_breakable(hitbox, arena, true)
		elif hitbox.carrier is Projectile and hitbox.carrier.scenery != null:
			var plan: SceneryShot = hitbox.carrier.scenery
			if not plan.live(arena):
				hitbox.carrier.vanish()
				continue
			if plan.target is Breakable:
				_strike_prop(hitbox, plan.target)
		if not traps.is_empty():
			_react_oil(hitbox, arena)
		if not boxes.has(hitbox):
			continue   # 被可破坏物用掉了(不穿透的飞行物)
		# 先判是否真的碰到前排的盾，再遍历角色。贯穿弹也只消耗一次，不受前后排登记顺序影响。
		if attacker.team == Entity.Team.PLAYER and hitbox.carrier is Projectile and MonsterSquad.blocked(hitbox, arena, entities):
			hitbox.carrier.vanish()
			continue
		var axe_contact := false
		var landed := false   # 这个判定框这一轮打中了人没有(once 的按它决定撤不撤)
		for target in entities:
			# 无敌(起身期间, 和 DNF 的起身无敌一样)和死了的一样: 攻击直接穿过, 这一下对它也不算"打过了"
			if target == attacker or target.team == attacker.team or target.is_dead() or target.is_invincible():
				continue
			if target.arena != arena:
				continue   # 不在同一个房间
			if hitbox.victims.has(target):
				continue
			# 地上的范围要碰到目标的受击圆, 高度要够得着它的身体(任务 64, 见 Hitbox.reaches)。
			# 持续区域只看地上: 它的椭圆碰到受击圆就算, 不看高度
			if not hitbox.reaches(target):
				# 横向和高度都够得着, 只是纵深上没碰到受击圆 -> 不命中, 记一个标记
				if debug_draw and hitbox.missed_in_depth(target) and not hitbox.depth_miss_noted.has(target):
					hitbox.depth_miss_noted[target] = true
					depth_miss_count += 1
					depth_misses.append({"pos": hitbox.hit_point(target), "ttl": 0.7, "text": "Y MISS"})
				continue
			# 先记下"这个判定框对这个目标结算过了"再掷: 判定框生效好几帧, 同一个目标只掷一次(多段技能每段是新判定框, 各掷各的)
			hitbox.victims[target] = true
			# 命中判定(和 DNF 一样): 判定框碰到了还要掷命中率。没掷过就穿过去——不掉血、不顿帧、不发 hit_landed / hit_taken
			# 真实相交才允许主动防御。精准防御和避击在随机命中之前消耗本次接触，不冒充命中或随机 Miss。
			if target is Player and target.reversal.avoid(target, hitbox):
				if not boxes.has(hitbox):
					break
				continue
			if not roll_hit(attacker, target):
				if attacker.team == Entity.Team.PLAYER:
					misses_dealt += 1
				else:
					misses_dodged += 1
				if debug_draw:
					depth_misses.append({"pos": hitbox.hit_point(target), "ttl": 0.7, "text": "MISS"})
				hit_missed.emit(attacker, target, hitbox)
				target.wake_up()   # 没打中也是挨了一下攻击: 睡着的照样醒(任务 83, 见 Entity.wake_up)
				continue
			landed = true
			hitbox.landed_count += 1
			if attacker.team == Entity.Team.PLAYER:
				hits_dealt += 1
				combo.add()
			else:
				hits_taken += 1
			# 属性自带的附加效果(任务 66, character.json 的 combat.element.effects): 人物这一边打出去的带属性攻击都自带; 怪物这一边(怪 / 小弟)的招写了
			# element_effects 的才自带(任务 77)——真表里的招没写, 异常状态照旧写在判定段上
			var innate := (attacker.team == Entity.Team.PLAYER and not hitbox.def.returned) or hitbox.def.element_effects
			var elements: Array[AttackDef.Element] = []   # 带几种属性的(任务 82: 技能自己的几种 / 并上了属性攻击)每一种的附加效果都掷
			if innate:
				elements = hitbox.elements()
			# 暴击: 物理伤害看攻方的物理暴击率, 魔法伤害看魔法暴击率。记在判定框上, 听 hit_landed / hit_taken 的人自己查。
			# 火的附加效果: 目标是灼烧状态的时候, 人物的任何一下(任何伤害类型、带不带属性)暴击率再加几点; 怪物这一边只有自带附加效果的那一招也加。
			# 目标的暴击抗性(任务 78, Entity.crit_resist)最后从里面扣掉, 夹在 0 以上(同 Entity.crit_roll_chance)
			var crit_chance := attacker.crit_chance(hitbox)
			if innate and target.has_ailment(CharacterDB.BURN_ID):
				crit_chance += CharacterDB.burn_crit()
			crit_chance = Entity.crit_roll_chance(crit_chance, target.crit_resist)
			var crit := randf() * 100.0 < crit_chance and PactAffixes.allows_crit(attacker)
			if crit:
				hitbox.crits[target] = true
			if freeze:
				attacker.apply_hitstop(hitbox.def.hitstop)
			# 暗的附加效果: 这一下有百分之几的几率无视目标的魔法护盾(掷中了: 伤害不扣盾值、护盾的免控 / 免减益 / 没有受击反应都不算); 没写的不掷, 几种属性各掷各的
			var pierce := false
			for e in elements:
				var chance := float(CharacterDB.element_effect(e).get("pierce", 0.0))
				if chance > 0.0 and randf() * 100.0 < chance:
					pierce = true
			# 打之前记下这一下被哪种护盾挡着(物理护盾只挡物理那一下、魔法护盾只挡魔法那一下): 护盾还在的那一下——包括把它打碎的那一下——
			# 没有受击反应(Entity.take_hit), 它带的减益 / 控制类异常状态也上不了(下面这几条)
			var shield := target.shield_against(hitbox.def.magic, pierce)
			# 必须在受击之前读浮空。地面敌人不能靠这一击自己触发返还。
			var aim := hitbox.def.aim_gain
			var was_airborne := target.is_airborne()
			if hitbox.def.air_aim > 0 and was_airborne:
				aim += hitbox.def.air_aim
			# 处决会清掉破韧。联动只认受击前已经存在的浮空和破韧，不吃本击自己的控制。
			var broken: bool = target is Monster and target.break_left() > 0.0
			# 取重击前的异常层；击飞和死亡都会清掉受击者的部分记录。
			var reaction := {}
			if not hitbox.def.reaction.is_empty() and attacker is Player and target is Monster:
				reaction = attacker.arts.ailments.before_hit(attacker,hitbox.def,target)
			if attacker is Player and target is Monster:
				attacker.counter.prepare(attacker,target,hitbox,shield)
			var words := {}
			var marks: Array[String] = []
			if shield < 0 and attacker is Player and target is Monster:
				marks = attacker.epic_marks.before_hit(attacker,target,hitbox,was_airborne,broken,crit)
				words = attacker.word_strike.before_hit(attacker,target,hitbox,was_airborne)
			var link_poise := 0
			var damage := target.take_hit(attacker, hitbox, crit, pierce)
			if damage > 0 and shield < 0 and attacker is Player and target is Monster and not hitbox.def.returned and not hitbox.def.affix_hit:
				attacker.surge_chain.landed(attacker,target,hitbox)
				if crit:
					attacker.affix_strike.critical(attacker, hitbox)
				GemImpact.landed(attacker,hitbox.def)
				WeaponRunes.landed(attacker,hitbox.def)
				if hitbox.def.kind == AttackDef.Kind.MELEE:
					axe_contact = true
				link_poise = attacker.arts.gear_hit(attacker, hitbox.def, target, was_airborne, broken)
				if not hitbox.def.gear_cast.is_empty():
					attacker.arts.contact(attacker, hitbox.def, target, was_airborne)
				# 凝神按这一次判定结算，贯穿、跨帧和满条后继续命中都不再返还。
				if aim > 0 and not hitbox.aim_paid:
					hitbox.aim_paid = true
					attacker.gain_special(aim)
			if hitbox.finishes.has(target) and attacker.team == Entity.Team.PLAYER:
				var finish: Dictionary = hitbox.finishes[target]
				combo.note_finish(finish)
				# 处决提升命中档。一次判定仍只扣一次血，旁边没破韧的敌人保留原来的受击。
				if finish.has("impact"):
					attacker.apply_hitstop(finish.impact.stop)
					if not target.has_super_armor():
						target.apply_hitstop(finish.impact.stop)
			elif damage > 0 and shield < 0 and hitbox.def.poise > 0 and attacker is Player and target is Monster:
				# 破盾的那次也挡削韧；打破韧性的这一斧不能同时吃到自己的处决。
				target.erode_poise(attacker, hitbox.def, link_poise)
			if attacker is Player and target is Monster:
				if hitbox.def.returned and shield < 0 and damage > 0:
					attacker.counter.returned(attacker,target)
				else:
					attacker.counter.resolve(attacker,target,hitbox,damage)
				if damage > 0 and shield < 0:
					direct_landed.emit(attacker,target,hitbox,was_airborne)
			hit_landed.emit(attacker, target, hitbox, damage)
			if damage > 0 and shield < 0 and not hitbox.def.reaction.is_empty() and attacker is Player and target is Monster:
				attacker.arts.ailments.landed(attacker,hitbox.def,target,reaction)
			# 打中了, 判定段上带着减益的: 给目标上(目标被这一下打死了 / 是霸体挨打时照常, 起身无敌的在上面就跳过了; 被魔法护盾挡着的魔法那一下带的也不上)
			if not hitbox.def.debuff.is_empty() and target.apply_debuff(hitbox.def.debuff, attacker, shield == CharacterDB.Shield.MAGIC):
				debuff_applied.emit(target, hitbox.def.debuff, attacker)
			# 打中了, 判定段上带着异常状态的: 掷发动几率, 上了就挂在目标身上(目标被这一下打死了 / 是起身无敌的不上; 霸体、浮空 / 倒地的不上控制,
			# 被护盾挡着的那一下带的控制类也不上)
			if not hitbox.def.ailment.is_empty() and target.try_ailment(hitbox.def.ailment, attacker, shield >= 0, hitbox.def.dot_crit):
				ailment_applied.emit(target, str(hitbox.def.ailment["kind"]), attacker)
			# 属性自带的异常状态(火的灼烧 / 冰的霜冻和冻结 / 光的眩晕): 段上已经写了同一种的不再掷(按它自己写的几率); 带几种属性的每一种都掷(任务 82)
			for e in elements:
				for spec: Dictionary in CharacterDB.element_effect(e).get("ails", []):
					if str(hitbox.def.ailment.get("kind", "")) == str(spec["kind"]):
						continue
					if target.try_ailment(spec, attacker, shield >= 0):
						ailment_applied.emit(target, str(spec["kind"]), attacker)
			if damage > 0 and shield < 0 and not hitbox.def.gear_cast.is_empty() and attacker is Player and target is Monster:
				attacker.arts.inflict(attacker,hitbox.def,target)
			if damage > 0 and not words.is_empty():
				attacker.word_strike.landed(attacker,target,words)
			if damage > 0 and shield < 0 and not hitbox.def.base_words.is_empty() and attacker is Player and target is Monster:
				attacker.base_proc.contact(attacker,target,hitbox.def)
			if damage > 0 and not marks.is_empty():
				attacker.epic_marks.landed(attacker,target,hitbox.def,marks)
			# 抓取命中后短拉到身前。沿用霸体、浮空与护盾保护，抛投型抓取由原招挑飞。
			if hitbox.def.threat == "grab" and damage > 0 and shield < 0 and target is Player and not target.control_protected(attacker):
				var space := target.global_position.distance_to(attacker.global_position) - 96.0
				if space > 0.0:
					target.drag(attacker.global_position, minf(980.0, sqrt(2.0 * Entity.KNOCKBACK_DECAY * space)))
			# 持续区域的 pull(任务 66: 空间裂缝): 打中了把目标往区域的中心吸一段(霸体、浮空的不挪, 见 Entity.drag)
			if hitbox.def.pull > 0.0 and hitbox.carrier != null and not (target is Player and target.reversal.blocks(target, hitbox)):
				# 向内合拢的地裂始终往施放者牵引，避免第一拍把比震中更近的怪推远。
				if hitbox.def.pull_to_owner:
					var gap := maxf(0.0, target.global_position.distance_to(attacker.global_position) - 80.0)
					var pull := minf(hitbox.def.pull, sqrt(2.0 * Entity.KNOCKBACK_DECAY * gap))
					if pull > 0.0:
						target.drag(attacker.global_position, pull)
				else:
					target.drag(hitbox.carrier.global_position, hitbox.def.pull)
			if not boxes.has(hitbox):
				break   # 这一下把它自己用掉了(打中就炸的飞行物): 不再拿它打别人
		if axe_contact:
			(attacker as Player).finish_drive(hitbox.def)
		if hitbox.once and (landed or hitbox.def.pulse_only) and boxes.has(hitbox):
			boxes.erase(hitbox)   # 持续区域的一个节拍: 这一轮够得着的都结算完了才撤(第一个打中的之后不撤, 不然第二个吃满、第三个起全跳过)

## 人物攻击遍历同场可破坏物。怪物的瞄准弹只把锁定物交给同一套受击判定。
## 这个判定框没碰过它(victims: 一个判定框对它只算一下, 多段的每一段各算), 碰得到: 持续区域 = 它的受击圆碰到椭圆,
## 别的 = 地上的范围碰到它的受击圆(圆心 = 落脚点)并且高度够得着它的身体(和实体一个规矩, 见 Hitbox.reaches)。
## 不掷命中、不暴击、不顿帧、不计进命中统计。
## 倒着按序号走: 碎了的那一下当场从登记表里注销(它立刻不挡路了), 正着走会跳过挨着它的下一个
func _resolve_breakable(hitbox: Hitbox, arena: Arena, hammer := false) -> void:
	for i in range(breakables.size() - 1, -1, -1):
		var b := breakables[i]
		if b.arena == arena and (not hammer or b.def.shape in ["crate", "barrel", "bell"]):
			_strike_prop(hitbox, b, hammer)

func _strike_prop(hitbox: Hitbox, b: Breakable, hammer := false) -> void:
	if hitbox.victims.has(b) or not hitbox.reaches_at(b.foot(), b.circle_radius(), b.body_band()):
		return
	hitbox.victims[b] = true
	breakable_hit.emit(hitbox.attacker, hitbox, b)
	if hammer:
		b.take_hit(hitbox.attacker, b.left)
	else:
		b.strike(hitbox)
