class_name BattleSpace
extends Node
## 碰撞管理器: 汇总所有实体与地形, 执行碰撞规则。
## 没有使用 Godot 物理引擎, 规则全部在这里显式实现, 方便调试和以后扩展。
##
##   攻击命中: 同格 且 判定框与目标包围盒相交          (_resolve_hits); 死了 / 无敌的(起身期间)目标打不到
##   命中 / 暴击(和 DNF 一样): 碰到了还要掷命中率(100 + 攻方命中率 - 目标回避率 - 等级压制, 见 Entity.hit_chance), 没掷过就是 Miss:
##             什么都不发生, 发 hit_missed; 掷过了再掷暴击(物理 / 魔法分开, 见 Entity.crit_chance), 暴击的伤害 x 1.5 起
##   伤害: 判定框的伤害按攻击者的攻击力放大, 再按目标的防御力减免, 暴击再乘暴击伤害(Hitbox.damage / Entity.damage_taken)
##   减益: 打中了之后判定段上带减益的给目标上(Entity.apply_debuff), 发 debuff_applied
##   异常状态(和 DNF 的灼烧 / 眩晕一样): 打中了之后判定段上带异常状态的掷发动几率(Entity.try_ailment, 几率看目标的抗性和等级), 上了发 ailment_applied;
##     持续伤害到节拍掉一跳, 发 ailment_ticked(不算打中)
##   地形卡位: 脚底占地区域不能进入障碍的占地区域     (Entity._move 通过 first_obstacle 查询)
##   人物 / 怪物之间不卡位; 异格的实体即使在屏幕上重叠, 攻击也不会命中。
##   持续区域不看格: 脚底在它的椭圆里的目标都算(Hitbox.area)。
##   判定框都挂在放出去的东西身上(Hazard: 近身判定的 Strike / 飞行物 / 持续区域), 实体自己身上没有: 一段判定到了时刻由
##     Entity._release 放一个出来, 按放出来的先后结算(_resolve_hits)。近身判定放出去之后不动(静止的弹幕), 格是放出它那一刻施放者的那一格
##
## entities / obstacles / hazards 是登记表: 实体和障碍进入场景树时登记(Entity / Obstacle 自己调用), 离开场景树时注销;
## 技能放出去的东西(Hazard)也一样。它们的判定挂在它们自己身上, 攻击者还是施放的那个人。
## 不用每个物理帧重新扫分组: queue_free() 的节点要到下一帧物理步末尾才真正释放, 扫出来的快照会在这段时间里
## 留着已经释放的节点, 调试绘制和地形查询直接遍历列表就会出错(脱离编辑器运行时直接崩溃)。
## 登记表里永远只有活着的节点, 任何时刻都可以直接遍历。

## 打中了: damage = 目标实际掉的 HP(防御已经算进去); 这一下是不是暴击看 hitbox.is_crit(target)
signal hit_landed(attacker: Entity, target: Entity, hitbox: Hitbox, damage: int)
## 没打中(和 DNF 的 Miss 一样): 命中率没掷过, 目标什么都不掉, 只发这一个信号
signal hit_missed(attacker: Entity, target: Entity, hitbox: Hitbox)
## 减益落在目标身上了(打中了之后): debuff = {"name", "time", "stats"}(见 SkillDB.debuff), source = 谁上的
signal debuff_applied(target: Entity, debuff: Dictionary, source: Entity)
## 异常状态落在目标身上了(打中了、发动几率掷过了之后): kind = 哪一种(data/ailments.json 的 id), source = 谁上的
signal ailment_applied(target: Entity, kind: String, source: Entity)
## 持续伤害掉了一跳(见 Entity._dot_tick): damage = 这一跳掉了多少 HP。不算"打中": 没有 hit_landed / hit_taken
signal ailment_ticked(target: Entity, kind: String, source: Entity, damage: int)
## 一只怪出了一个技能(不是普攻, 见 Monster._use_move): 界面在它头顶报技能名
signal monster_skill(monster: Monster, skill: MonsterDef.Skill)

@export var debug_draw := true

## 场景树里的全部实体 / 地形障碍 / 技能放出来的东西
var entities: Array[Entity] = []
var obstacles: Array[Obstacle] = []
var hazards: Array[Hazard] = []
var fx_layer: Node2D = null
## 调试: "判定框碰到了却没有命中"的标记 {pos, ttl, text}: 异格穿透的画 "L2 != L4", 命中率没掷过的画 "MISS"
var lane_misses: Array[Dictionary] = []
var lane_miss_count := 0
var hits_dealt := 0
var hits_taken := 0
## 人物打空的次数 / 怪打人物落空的次数(人物躲开的)
var misses_dealt := 0
var misses_dodged := 0

## 在 _enter_tree 而不是 _ready 里加入分组: 所有实体的 _ready 都晚于整棵树的 enter_tree,
## 这样 Entity._ready() 里一定能通过 "battle_space" 分组找到这个节点
func _enter_tree() -> void:
	add_to_group("battle_space")

func _physics_process(_delta: float) -> void:
	_resolve_hits()

func _process(delta: float) -> void:
	for i in range(lane_misses.size() - 1, -1, -1):
		lane_misses[i]["ttl"] -= delta
		if lane_misses[i]["ttl"] <= 0.0:
			lane_misses.remove_at(i)

func register_entity(e: Entity) -> void:
	if not entities.has(e):
		entities.append(e)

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
	for h in hazards:
		if not h.hitboxes.is_empty() and h.arena != null:
			_resolve(h.hitboxes, h.arena, h.freezes_caster)

## 结算一份判定框(boxes, 都在 arena 这块场地上)。每个判定框的攻击者是 Hitbox.attacker, 位置 / 朝向取 Hitbox.carrier。
## freeze = 打中了让攻击者顿帧: 近身判定的判定框是(Hazard.freezes_caster, 人就在跟前), 飞行物 / 持续区域的不是(施放的人不在跟前)。
## 结算的中途 boxes 可能被改(打中就炸的飞行物把自己的判定撤了、目标把手里带着判定的攻击作废了), 所以倒着按序号走
func _resolve(boxes: Array[Hitbox], arena: Arena, freeze: bool) -> void:
	for i in range(boxes.size() - 1, -1, -1):
		var hitbox := boxes[i]
		var attacker := hitbox.attacker
		var rect := hitbox.world_rect()
		for target in entities:
			# 无敌(起身期间, 和 DNF 的起身无敌一样)和死了的一样: 攻击直接穿过, 这一下对它也不算"打过了"
			if target == attacker or target.team == attacker.team or target.is_dead() or target.is_invincible():
				continue
			if target.arena != arena:
				continue   # 不在同一个房间
			if hitbox.victims.has(target):
				continue
			if hitbox.area:
				# 持续区域: 脚底在椭圆里就算, 不看同不同格
				if not hitbox.in_area(target.global_position):
					continue
			else:
				if not rect.intersects(target.bounds):
					continue
				if not arena.same_lane(hitbox.carrier, target):
					# 精灵在屏幕上被砍中了, 但不在同一格 -> 不命中
					if debug_draw and not hitbox.lane_miss_noted.has(target):
						hitbox.lane_miss_noted[target] = true
						lane_miss_count += 1
						var overlap := rect.intersection(target.bounds)
						lane_misses.append({
							"pos": overlap.get_center(),
							"ttl": 0.7,
							"text": "L%d != L%d" % [arena.lane_of(hitbox.carrier.global_position.y), arena.lane_of(target.global_position.y)],
						})
					continue
			# 先记下"这个判定框对这个目标结算过了"再掷: 判定框生效好几帧, 同一个目标只掷一次(多段技能每段是新判定框, 各掷各的)
			hitbox.victims[target] = true
			# 命中判定(和 DNF 一样): 判定框碰到了还要掷命中率。没掷过就穿过去——不掉血、不顿帧、不发 hit_landed / hit_taken
			if not roll_hit(attacker, target):
				if attacker.team == Entity.Team.PLAYER:
					misses_dealt += 1
				else:
					misses_dodged += 1
				if debug_draw:
					lane_misses.append({"pos": rect.intersection(target.bounds).get_center(), "ttl": 0.7, "text": "MISS"})
				hit_missed.emit(attacker, target, hitbox)
				continue
			if attacker.team == Entity.Team.PLAYER:
				hits_dealt += 1
			else:
				hits_taken += 1
			# 暴击: 物理伤害看攻方的物理暴击率, 魔法伤害看魔法暴击率。记在判定框上, 听 hit_landed / hit_taken 的人自己查
			var crit := randf() * 100.0 < attacker.crit_chance(hitbox)
			if crit:
				hitbox.crits[target] = true
			if freeze:
				attacker.apply_hitstop(hitbox.def.hitstop)
			var damage := target.take_hit(attacker, hitbox, crit)
			hit_landed.emit(attacker, target, hitbox, damage)
			# 打中了, 判定段上带着减益的: 给目标上(目标被这一下打死了 / 是霸体挨打时照常, 起身无敌的在上面就跳过了)
			if not hitbox.def.debuff.is_empty() and target.apply_debuff(hitbox.def.debuff, attacker):
				debuff_applied.emit(target, hitbox.def.debuff, attacker)
			# 打中了, 判定段上带着异常状态的: 掷发动几率, 上了就挂在目标身上(目标被这一下打死了 / 是起身无敌的不上; 霸体、浮空 / 倒地的不上控制)
			if not hitbox.def.ailment.is_empty() and target.try_ailment(hitbox.def.ailment, attacker):
				ailment_applied.emit(target, str(hitbox.def.ailment["kind"]), attacker)
			if not boxes.has(hitbox):
				break   # 这一下把它自己用掉了(打中就炸的飞行物): 不再拿它打别人
		if hitbox.once and boxes.has(hitbox):
			boxes.erase(hitbox)   # 持续区域的一个节拍: 结算一次就撤
