extends "res://tests/harness.gd"
## 测试的主题之一: 怪物的走位和站位 / 技能的触发条件和增益段。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

## 触发条件 / 增益的探针(只在内存里, 不写盘)。t_berserker 八个带 trigger 的技能(0 狂暴 / 1 反击 / 2 追打浮空 / 3 追打倒地 / 4 人物放技能才出 /
## 5 带几率的反击 / 6 带几率的状态触发 / 7 没写 priority 的反击 / 8 带几率的状态触发 / 9 一定出的狂暴 / 10 带几率的人物放技能才出),
## t_shaman 三个增益技能(0 给同伴回血 / 1 给周围的同队上增益 / 2 给自己回血), t_grunt 一只挨打的同队(暴击率 12.5),
## t_pet 人物的一只召唤物(另一队的怪)、t_imp 一只小弟(同队的怪, 直接摆进去的没有主人, 头两个物理帧就开始消失)
func _trigger_probes() -> Array:
	var cut := {"from": 0.1, "to": 0.2, "box": [0, 0, 220, 240], "damage": 6}
	var reach := {"from": 0.1, "to": 0.2, "box": [0, 0, 220, 420], "damage": 12, "launch": 900.0}
	return [
		{"id": "t_berserker", "name": "T Berserker", "scene": "res://scenes/ogre.tscn", "hp": 2000, "cost": 10, "move_speed": 0.0, "attack_cooldown": 0.5,
			"attack": {"duration": 0.3, "active_from": 0.05, "active_to": 0.1, "box": [0, 0, 220, 240], "damage": 2},
			"skills": [
				{"name": "T Rage", "duration": 0.5, "cooldown": 4, "trigger": {"hp_below": 30}, "hits": [{"kind": "buff", "from": 0.2,
					"buff": {"name": "T Fury", "time": 5.0, "stats": {"atk": 50.0, "attack_speed": 20.0}}}]},
				{"name": "T Counter", "duration": 0.3, "cooldown": 0, "trigger": {"on_hit": 0.8}, "hits": [cut]},
				{"name": "T Anti-Air", "duration": 0.3, "cooldown": 0, "trigger": {"foe_airborne": true}, "hits": [reach]},
				{"name": "T Pummel", "duration": 0.3, "cooldown": 0, "trigger": {"foe_down": true}, "hits": [cut]},
				{"name": "T Cube Sense", "duration": 0.3, "cooldown": 0, "trigger": {"foe_cast": 1.0}, "hits": [cut]},
				{"name": "T Coin Counter", "duration": 0.3, "cooldown": 0, "trigger": {"on_hit": 2.0, "chance": 50}, "hits": [cut]},
				{"name": "T Slow Rage", "duration": 0.3, "cooldown": 0, "trigger": {"hp_below": 60, "chance": 1}, "hits": [cut]},
				{"name": "T Polite Counter", "duration": 0.3, "cooldown": 0, "trigger": {"on_hit": 1.0, "priority": false}, "weight": 1000, "hits": [cut]},
				{"name": "T Coin Rage", "duration": 0.3, "cooldown": 0, "trigger": {"hp_below": 60, "chance": 50}, "hits": [cut]},
				{"name": "T Sure Rage", "duration": 0.3, "cooldown": 0, "trigger": {"hp_below": 70}, "hits": [cut]},
				{"name": "T Cube Coin", "duration": 0.3, "cooldown": 0, "trigger": {"foe_cast": 1.0, "chance": 50}, "hits": [cut]},
			]},
		{"id": "t_shaman", "name": "T Shaman", "scene": "res://scenes/ogre.tscn", "hp": 600, "cost": 10, "move_speed": 0.0,
			"skills": [
				{"name": "T Mending", "duration": 0.4, "cooldown": 1, "trigger": {"ally_hp_below": 80}, "hits": [{"kind": "buff", "from": 0.2, "target": "allies", "radius": [300, 120], "heal": 20}]},
				{"name": "T War Cry", "duration": 0.4, "cooldown": 1, "hits": [{"kind": "buff", "from": 0.2, "target": "allies", "radius": [120, 40],
					"buff": {"name": "T War Cry", "time": 3.0, "stats": {"atk": 10.0}, "armor": true}}]},
				{"name": "T Self Care", "duration": 0.4, "cooldown": 1, "hits": [{"kind": "buff", "from": 0.2, "heal": 30}]},
			]},
		{"id": "t_grunt", "name": "T Grunt", "scene": "res://scenes/slime.tscn", "hp": 200, "cost": 5, "move_speed": 0.0, "crit": 12.5,
			"attack": {"box": [5, 0, 126, 71], "damage": 10}},
		{"id": "t_pet", "name": "T Pet", "ally": true, "scene": "res://scenes/summon.tscn", "hp": 100, "attack": {"box": [5, 0, 126, 71], "damage": 4}},
		{"id": "t_imp", "name": "T Imp", "underling": true, "scene": "res://scenes/underling.tscn", "hp": 100, "attack": {"box": [5, 0, 126, 71], "damage": 4}},
	]

## 真的怪物表 + 触发条件 / 增益的探针(只在内存里, 不写盘)。用完 MonsterDB._reset() 再 ensure_loaded()
func _use_trigger_probes() -> void:
	MonsterDB.ensure_loaded()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	data["monsters"].append_array(_trigger_probes())
	MonsterDB._reset()
	MonsterDB._parse(data)
	MonsterDB._loaded = true

# ---------------------------------------------------------------- 触发条件: 配置
## 技能的触发条件(任务 73)的读法和校验: trigger 里的 hp_below / ally_hp_below / foe_airborne / foe_down / on_hit / foe_cast / chance / priority;
## 不打人的招不写 range = 不限距离; 写坏了的每一处报一条、那一条当没写
func _test_trigger_config() -> void:
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "TRIGGER CONFIG: the real monster table loads clean  %s" % str(MonsterDB.errors))
	# 树皮颂者带了一段增益，其他触发条件、等级沿用探针。
	var triggers := 0
	var levels := 0
	var supports := 0
	for id: String in MonsterDB.ids():
		var d: MonsterDef = MonsterDB.monster(id)
		for s in d.skills:
			triggers += 1 if s.trigger != null else 0
		for move in _moves_of(d):
			levels += 1 if move.skill_level > 0 else 0
			for seg: AttackDef in [move] + move.segments:
				supports += 1 if seg.kind == AttackDef.Kind.BUFF else 0
	_check(triggers == 0 and levels == 0 and supports == 1 and MonsterDB.monster("bark_cantor").skills[0].attack.kind == AttackDef.Kind.BUFF and AttackDef.Kind.BUFF == 4 and MonsterDB.HIT_KINDS == ["melee", "shot", "field", "summon", "buff"]
		and MonsterDB.TRIGGER_KEYS == ["hp_below", "ally_hp_below", "foe_airborne", "foe_down", "on_hit", "foe_cast", "chance", "priority"]
		and MonsterDB.DEFAULT_REACTION == 1.0 and AttackDef.new().skill_level == 0 and MonsterDef.Skill.new().trigger == null,
		"TRIGGER CONFIG: only the Bark Cantor uses support and no move has a trigger or level; buff is the fifth kind of hit segment and a plain skill has no trigger")

	# ---- 读了: 每一条条件、默认值、不打人的招不限距离
	MonsterDB._reset()
	MonsterDB._parse({"monsters": _trigger_probes()})
	MonsterDB._loaded = true
	var lord := MonsterDB.monster("t_berserker")
	var shaman := MonsterDB.monster("t_shaman")
	_check(MonsterDB.errors.is_empty() and lord != null and lord.skills.size() == 11 and shaman != null and shaman.skills.size() == 3,
		"TRIGGER CONFIG: the probe monsters load clean  %s" % str(MonsterDB.errors))
	var rage: MonsterDef.Trigger = lord.skills[0].trigger if lord != null else null
	_check(rage != null and rage.hp_below == 30.0 and rage.ally_hp_below == 100.0 and not rage.foe_airborne and not rage.foe_down
		and rage.on_hit == 0.0 and rage.foe_cast == 0.0 and rage.chance == 100.0 and rage.priority and not rage.by_event()
		and lord.skills[0].cooldown == 4.0 and lord.skills[0].weight == 1.0 and lord.skills[0].display_name == "T Rage",
		"TRIGGER CONFIG: hp_below: 30 reads as one condition - own HP under 30% - with everything else left out; the skill keeps its cooldown / weight / name")
	_check(lord.skills[1].trigger.on_hit == 0.8 and lord.skills[1].trigger.by_event() and lord.skills[2].trigger.foe_airborne and not lord.skills[2].trigger.by_event()
		and lord.skills[3].trigger.foe_down and lord.skills[4].trigger.foe_cast == 1.0 and lord.skills[4].trigger.by_event()
		and lord.skills[5].trigger.chance == 50.0 and lord.skills[5].trigger.on_hit == 2.0 and not lord.skills[7].trigger.priority and lord.skills[7].weight == 1000.0
		and lord.skills[10].trigger.chance == 50.0 and lord.skills[10].trigger.foe_cast == 1.0 and lord.skills[10].trigger.by_event(),
		"TRIGGER CONFIG: on_hit / foe_cast read seconds, the two pursuit flags read in, chance reads a percentage and priority may be turned off")
	_check(lord.skills[0].range == Vector2(0.0, INF) and shaman.skills[0].range == Vector2(0.0, INF) and shaman.skills[1].range == Vector2(0.0, INF)
		and shaman.skills[2].range == Vector2(0.0, INF) and lord.skills[1].range == Vector2(0.0, 252.0) and lord.skills[9].range == Vector2(0.0, 252.0),
		"TRIGGER CONFIG: a move that strikes nobody (a support segment only) reads an unlimited range when none is written; a striking one still defaults to the attack range (the berserker writes none, so it is derived from its longest move: 220 + the hurt circle 32 = 252, task 75)")
	var copy := MonsterDB.spawn("t_berserker")
	_check(copy != null and copy.skills.size() == 11 and copy._lucky.size() == 11 and copy._was_on.size() == 11 and copy._hit_at == -INF and copy._cast_at == -INF
		and copy._buffs.is_empty() and not copy._buff_armor and copy.def.skills[0].trigger == rage,
		"TRIGGER CONFIG: a spawned monster carries its trigger bookkeeping - no roll yet, never struck, no skill seen cast, no buffs")
	if copy != null:
		copy.free()

	# ---- 写坏了的每一处报一条、那一条当没写(全坏了的 = 没写)
	var cut := {"from": 0.1, "to": 0.2, "box": [0, 0, 220, 240], "damage": 6}
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [{"id": "x_lord", "name": "X Lord", "scene": "res://scenes/ogre.tscn", "hp": 100, "cost": 10, "skills": [
		{"name": "X Junk", "duration": 0.3, "trigger": "always", "hits": [cut]},
		{"name": "X Extra", "duration": 0.3, "trigger": {"hp_below": 50, "rage": 1}, "hits": [cut]},
		{"name": "X Bounds", "duration": 0.3, "trigger": {"hp_below": 0, "ally_hp_below": 150}, "hits": [cut]},
		{"name": "X Types", "duration": 0.3, "trigger": {"hp_below": "half", "foe_airborne": "yes", "foe_down": 1}, "hits": [cut]},
		{"name": "X Windows", "duration": 0.3, "trigger": {"on_hit": 0, "foe_cast": -1}, "hits": [cut]},
		{"name": "X Soon", "duration": 0.3, "trigger": {"on_hit": "soon"}, "hits": [cut]},
		{"name": "X Odds", "duration": 0.3, "trigger": {"hp_below": 50, "chance": 0}, "hits": [cut]},
		{"name": "X Nothing", "duration": 0.3, "trigger": {}, "hits": [cut]},
		{"name": "X Only Priority", "duration": 0.3, "trigger": {"priority": "no"}, "hits": [cut]},
		{"name": "X True Windows", "duration": 0.3, "trigger": {"on_hit": true, "foe_cast": true, "priority": false}, "hits": [cut]},
	]}]})
	MonsterDB._loaded = true
	var bad := MonsterDB.errors
	_check(bad.size() == 14
		and _reports(bad, "怪物 'x_lord' 的 skills[0] 的 trigger 不是一个对象: 'always'")
		and _reports(bad, "怪物 'x_lord' 的 skills[1] 的 trigger 里有不认识的字段 'rage'(可以用的是 [\"hp_below\", \"ally_hp_below\", \"foe_airborne\", \"foe_down\", \"on_hit\", \"foe_cast\", \"chance\", \"priority\"])")
		and _reports(bad, "怪物 'x_lord' 的 skills[2] 的 trigger 的 hp_below 要是一个 > 0 且不超过 100 的数(百分之几): '0'")
		and _reports(bad, "怪物 'x_lord' 的 skills[2] 的 trigger 的 ally_hp_below 要是一个 > 0 且不超过 100 的数(百分之几): '150'")
		and _reports(bad, "怪物 'x_lord' 的 skills[3] 的 trigger 的 hp_below 要是一个数: 'half'")
		and _reports(bad, "怪物 'x_lord' 的 skills[3] 的 trigger 的 foe_airborne 只能是 true / false: 'yes'")
		and _reports(bad, "怪物 'x_lord' 的 skills[3] 的 trigger 的 foe_down 只能是 true / false: '1'")
		and _reports(bad, "怪物 'x_lord' 的 skills[4] 的 trigger 的 on_hit 要是一个 > 0 的数(秒), 或者 true(= 1 秒): '0'")
		and _reports(bad, "怪物 'x_lord' 的 skills[4] 的 trigger 的 foe_cast 要是一个 > 0 的数(秒), 或者 true(= 1 秒): '-1'")
		and _reports(bad, "怪物 'x_lord' 的 skills[6] 的 trigger 的 chance 要是一个 > 0 且不超过 100 的数(条件满足的时候出的几率, 百分数): '0'")
		and _reports(bad, "怪物 'x_lord' 的 skills[7] 的 trigger 里一条触发条件都没写(可以用的是 [\"hp_below\", \"ally_hp_below\", \"foe_airborne\", \"foe_down\", \"on_hit\", \"foe_cast\", \"chance\", \"priority\"])")
		and _reports(bad, "怪物 'x_lord' 的 skills[8] 的 trigger 的 priority 只能是 true / false: 'no'")
		and str(bad).count("skills[4]") == 2 and str(bad).count("skills[5]") == 1 and str(bad).count("skills[7]") == 1 and str(bad).count("skills[8]") == 2,
		"TRIGGER VALIDATION: every broken spot is reported once (%d, expected 14) - a trigger that is not an object, a stray key, percentages out of bounds, wrong types, windows that are not seconds, a chance out of range, nothing written at all  %s" % [bad.size(), str(bad)])
	var broken := MonsterDB.monster("x_lord")
	_check(broken != null and broken.skills.size() == 10 and broken.skills[0].trigger == null and broken.skills[1].trigger != null and broken.skills[1].trigger.hp_below == 50.0
		and broken.skills[2].trigger == null and broken.skills[3].trigger == null and broken.skills[4].trigger == null and broken.skills[5].trigger == null
		and broken.skills[6].trigger != null and broken.skills[6].trigger.hp_below == 50.0 and broken.skills[6].trigger.chance == 100.0
		and broken.skills[7].trigger == null and broken.skills[8].trigger == null
		and broken.skills[9].trigger != null and broken.skills[9].trigger.on_hit == 1.0 and broken.skills[9].trigger.foe_cast == 1.0 and not broken.skills[9].trigger.priority,
		"TRIGGER VALIDATION: a broken value drops its own condition and the rest stand; a trigger left with no condition at all reads as none; true takes the 1 s window and priority: false reads in")

	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and not MonsterDB.has("t_berserker"), "TRIGGER CONFIG: the real monster table is back")

# ---------------------------------------------------------------- 触发条件: 规则
## 触发条件的规则(任务 73, 和 DNF 的狂暴 / 反击 / 追打 / 无色感应一样): 写了条件的招条件满足了才出得了; 条件一满足、写了 priority(不写就是)的就先出——不和普攻 / 别的招抽签、
## 不等两次出手之间的间隔; 自己的冷却照旧要等。反击的窗口从挨打那一刻算(同队打的 / 陷阱不算), 无色感应从人物的技能真放出去那一刻算(普攻不算);
## 几率按机会掷一次: 带事件的每来一次事件掷一次, 不带的在条件从不满足变成满足的那一刻掷一次; 不打人的招不用先凑到人物的纵深
func _test_trigger_rules() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	_use_trigger_probes()
	_check(MonsterDB.errors.is_empty(), "TRIGGER: the probe monsters load clean  %s" % str(MonsterDB.errors))
	_pacify(main)
	player.max_hp = 5000
	player.hp = 5000
	player.hp_regen = 0.0
	var lane := 416.0
	player.global_position = _at(main, Vector2(300.0, lane))
	player.facing = 1
	var names: Array = []
	battle.monster_skill.connect(func(_m: Monster, s: MonsterDef.Skill) -> void: names.append(s.display_name))
	var tap := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.05, "knockback": 0.0})
	var lord := _spawn_monster(main, "t_berserker", Vector2(430.0, lane))   # 离人物 130 像素: 在普攻 / 技能的默认距离 165 以内
	for i in 10:
		if i != 1:
			lord._skill_cooldowns[i] = 999.0   # 这一段只让反击(1)出得了

	# ---- 满血的时候狂暴出不了; 掉到线以下才出得了——而且不等两次出手之间的间隔
	_check(not lord._trigger_met(0, null) and lord._pick_move(130, null) == Monster.BASIC and not lord._trigger_met(1, player)
		and lord._pick_move(130, player) == Monster.BASIC,
		"TRIGGER: at full HP, never struck and with nobody casting, none of the triggered moves can come out - only the basic attack")
	lord._skill_cooldowns[0] = 0.0
	lord.hp = int(float(lord.max_hp) * 0.29)
	_check(lord._trigger_met(0, null) and lord._pick_move(130, null) == 0, "TRIGGER: own HP under the line lets the rage move out")
	lord._skill_cooldowns[0] = 5.0
	_check(lord._pick_move(130, null) == Monster.BASIC, "TRIGGER: a triggered move still waits for its own cooldown")
	lord._skill_cooldowns[0] = 0.0
	lord._cooldown = 9.0
	_check(lord._pick_move(130, null) == 0, "TRIGGER: ...but not for the gap between two moves - a satisfied trigger cuts ahead of it")
	lord._cooldown = 0.0
	lord._skill_cooldowns[0] = 999.0
	lord._skill_cooldowns[9] = 0.0
	lord.hp = 1400   # 2000 的 70%: 线上, 不算低
	_check(not lord._trigger_met(9, null) and lord._pick_move(130, null) == Monster.BASIC, "TRIGGER: at exactly 70% of 2000 HP the line at 70% is not under yet")
	lord.hp = 1390
	_check(lord._trigger_met(9, null), "TRIGGER: one HP under the line is under")
	lord.hp = lord.max_hp
	lord._skill_cooldowns[9] = 999.0

	# ---- 反击: 挨了人物一下之后的一段窗口里出得了; 窗口从挨打那一刻算; 同队打的、自己发出去的都不算
	lord.take_hit(player, Hitbox.new(player, tap))
	_check(lord._trigger_met(1, null) and lord.state == Entity.State.HURT and not lord._trigger_met(4, null), "TRIGGER: struck by the player, the counter's window opens at once - the cast-sense window does not")
	await _step(50)   # 0.8 秒 = 48 帧, 从挨那一帧算
	_check(not lord._trigger_met(1, null) and lord.state != Entity.State.HURT, "TRIGGER: ...and shuts after its 0.8 s, counted from the blow")
	var mate := _spawn_monster(main, "t_grunt", Vector2(900.0, lane + 200.0))
	lord.take_hit(mate, Hitbox.new(mate, tap))
	_check(not lord._trigger_met(1, null), "TRIGGER: a blow from its own side opens no counter window")

	# ---- 条件满足了、写了 priority 的先出: 不等间隔、不和普攻 / 没写 priority 的招抽签; 没写 priority 的照旧抽签、照旧等间隔
	lord._cooldown = 9.0
	lord.take_hit(player, Hitbox.new(player, tap))
	_check(lord._pick_move(130, player) == 1 and lord._trigger_met(7, player), "TRIGGER: with the interval still running only the triggered counter is offered - the polite one (priority off) is satisfied but waits")
	lord._skill_cooldowns[1] = 999.0
	_check(lord._pick_move(130, player) == Monster.NO_MOVE, "TRIGGER: with the triggered one on cooldown and the interval running nothing comes out")
	lord._cooldown = 0.0
	lord._skill_cooldowns[7] = 0.0
	seed(73)
	_check(lord._pick_move(130, player) == 7, "TRIGGER: once the interval is over the polite one joins the draw like any move (weight 1000 against the basic attack's 1)")
	lord._skill_cooldowns[1] = 0.0
	seed(73)
	_check(lord._pick_move(130, player) == 1, "TRIGGER: a satisfied trigger with priority on is drawn among triggered moves only - the polite one's weight does not compete")
	# 真出: 进了硬直的, 硬直完了才出得了手; 出的是反击(不等间隔)
	lord._cooldown = 9.0
	lord.take_hit(player, Hitbox.new(player, tap))
	lord.ai_enabled = true
	var countered := await _until(func() -> bool: return lord.state == Entity.State.ATTACK and lord.attack_def == lord.skills[1], 12)
	_check(countered and names == ["T Counter"], "TRIGGER: AI on - struck, it counters as soon as the hit stun is over, although the gap between two moves had 9 s to run  %s" % str(names))
	lord.ai_enabled = false
	await _step(25)
	lord._skill_cooldowns[1] = 999.0
	lord._cooldown = 0.0
	# 没写 priority 的那个: 挨了打、间隔没到就不出
	lord._skill_cooldowns[7] = 0.0
	lord._cooldown = 9.0
	lord.take_hit(player, Hitbox.new(player, tap))
	lord.ai_enabled = true
	await _step(12)
	_check(lord.state != Entity.State.ATTACK and names == ["T Counter"], "TRIGGER: the polite counter (priority off) does not cut ahead of the gap - struck, it only stands there")
	lord.ai_enabled = false
	lord._cooldown = 0.0
	lord._skill_cooldowns[7] = 999.0

	# ---- 追打: 目标在空中 / 倒在地上才出得了; 离线查(不给目标)不看这两条
	_check(not player.is_airborne() and not lord._trigger_met(2, player) and not lord._trigger_met(3, player) and lord._trigger_met(2, null) and lord._trigger_met(3, null),
		"TRIGGER: a player standing on the ground is neither airborne nor down; asked without a target the two pursuit conditions are not looked at")
	player.jump()
	await _step(3)
	_check(player.is_airborne() and lord._trigger_met(2, player) and not lord._trigger_met(3, player), "TRIGGER: a jumping player is airborne - the anti-air move may come out, the ground pursuit may not")
	var landed := await _until(func() -> bool: return not player.is_airborne() and player.state != Entity.State.HURT, 120)
	var launch := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0, "launch": 900.0, "down": 1.0})
	player.take_hit(lord, Hitbox.new(lord, launch))
	await _step(2)
	_check(player.is_airborne() and player.state != Entity.State.JUMP and lord._trigger_met(2, player) and not lord._trigger_met(3, player),
		"TRIGGER: knocked into the air the player is airborne all the same - no jump state needed: the anti-air move may come out, the ground pursuit may not")
	var downed := await _until(func() -> bool: return player.state == Entity.State.DOWN, 120)
	_check(landed and downed and not lord._trigger_met(2, player) and lord._trigger_met(3, player), "TRIGGER: knocked down, the player is down - the ground pursuit may come out, the anti-air move may not")
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 150)
	_check(not lord._trigger_met(2, player) and not lord._trigger_met(3, player), "TRIGGER: back on its feet neither pursuit condition holds")

	# ---- 无色感应: 人物的技能真放出去的那一刻开窗(普攻不算); 窗口 1 秒; 怪物自己这边放技能的不算
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 150)
	player.global_position = _at(main, Vector2(300.0, lane))
	player.skills.add_sp(50)
	player.set_base_class("warrioress")
	var learned := player.skills.learn("flame_slash", player.level)
	player.skills.set_slot(0, "flame_slash")
	player.mp = float(player.max_mp)
	_check(learned and not lord._trigger_met(4, null) and player.try_cast(0) and lord._trigger_met(4, null),
		"TRIGGER: the moment the player's skill goes off the cast-sense window opens")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(70)
	_check(not lord._trigger_met(4, null), "TRIGGER: ...and shuts after 1 s")
	# 普攻不开窗
	lord._cast_at = -INF
	_press("attack")
	await _step(6)
	_release_all()
	_check(not lord._trigger_met(4, null) and lord._cast_at == -INF, "TRIGGER: a basic attack opens no window")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	lord._cast_at = -INF
	lord.start_attack(lord.skills[4])
	await _step(2)
	_check(not lord._trigger_met(4, null) and lord._cast_at == -INF, "TRIGGER: a skill let fly on the monsters' side opens no window")
	lord.cancel_attack()
	lord._enter_state(Entity.State.IDLE)
	await _step(2)

	# ---- 几率: 带事件的每来一次事件掷一次(挨一下掷一次); 掷过的那一次才出得了
	seed(7301)
	var lucky := 0
	var always_matched := true
	for k in 40:
		lord._skill_cooldowns[5] = 0.0
		lord.take_hit(player, Hitbox.new(player, tap))
		var roll := int(lord._lucky[5]) == 1
		lucky += 1 if roll else 0
		always_matched = always_matched and lord._trigger_met(5, null) == roll and (lord._pick_move(130, null) == 5) == roll
		await _step(4)
	_check(lucky >= 10 and lucky <= 30 and always_matched,
		"TRIGGER: a 50%% counter is rolled once per blow - %d of 40 blows let it out, and each time the move is offered exactly when that roll passed" % lucky)

	# ---- 几率: 不带事件的在条件从不满足变成满足的那一刻掷一次, 一直满足着不重复掷; 退出再进来是新的机会
	lord.hp = int(float(lord.max_hp) * 0.5)
	await _step(1)
	var slow := int(lord._lucky[6])
	_check(lord._was_on[6] == 1 and lord._trigger_met(6, null) == (slow == 1), "TRIGGER: own HP dropping under the line is one opportunity - the 1% rage is rolled right then")
	await _step(120)
	_check(int(lord._lucky[6]) == slow and lord._was_on[6] == 1 and lord._trigger_met(6, null) == (slow == 1),
		"TRIGGER: HP staying under the line is the same opportunity - 2 s later the roll has not been taken again")
	var coin := 0
	for k in 20:
		lord.hp = lord.max_hp
		await _step(2)
		lord.hp = int(float(lord.max_hp) * 0.5)
		await _step(2)
		coin += 1 if int(lord._lucky[8]) == 1 else 0
	_check(coin >= 4 and coin <= 16 and lord._was_on[8] == 1,
		"TRIGGER: HP leaving the line and coming back under it is a new opportunity each time - %d of 20 let the 50%% rage out" % coin)

	# ---- 同队缺血: 自己或者同一个房间里的同队实体里有一只低于线以下才出得了
	lord.hp = lord.max_hp
	mate.hp = mate.max_hp
	var shaman := _spawn_monster(main, "t_shaman", Vector2(640.0, lane))
	var hurt_mate := _spawn_monster(main, "t_grunt", Vector2(900.0, lane))
	_check(not shaman._trigger_met(0, null) and not shaman._ally_hurt(80.0), "TRIGGER: nobody on the side short of HP - the mending move cannot come out")
	hurt_mate.hp = 100
	_check(shaman._trigger_met(0, null) and shaman._ally_hurt(80.0), "TRIGGER: a mate at half HP opens it")
	hurt_mate.hp = hurt_mate.max_hp
	shaman.hp = 300
	_check(shaman._trigger_met(0, null), "TRIGGER: the caster itself being short counts too")
	shaman.hp = shaman.max_hp
	_check(not shaman._trigger_met(0, null), "TRIGGER: everyone back over the line shuts it again")
	player.hp = 10
	_check(not shaman._ally_hurt(80.0) and not shaman._trigger_met(0, null), "TRIGGER: the player being short of HP opens nothing - only its own side counts")
	player.hp = player.max_hp
	hurt_mate.hp = 1
	hurt_mate.die()
	_check(hurt_mate.is_dead() and not shaman._ally_hurt(80.0) and not shaman._trigger_met(0, null), "TRIGGER: a dead mate lying there does not count as short of HP")
	# 人物的召唤物也是 Monster, 站在另一队: 它缺不缺血不算(顺手看一眼它照抄人物的暴击率)
	var pc := player.crit_rate
	var pm := player.magic_crit_rate
	player.crit_rate = 17.0
	player.magic_crit_rate = 23.0
	var pet: Summon = Summon.call_(_room(main).world, _room(main).arena, player, AttackDef.make({"kind": AttackDef.Kind.SUMMON, "monster": "t_pet", "summon_time": 20.0}))
	player.crit_rate = pc
	player.magic_crit_rate = pm
	pet.hp = 10
	_check(pet != null and pet.team != shaman.team and is_equal_approx(pet.crit_rate, 17.0) and is_equal_approx(pet.magic_crit_rate, 23.0)
		and not shaman._ally_hurt(80.0) and not shaman._trigger_met(0, null),
		"TRIGGER: a summon on the player's side is no mate of theirs although it is short of HP - the mending move stays shut; the summon copies the player's crit rates as it is called (17 / 23)")
	pet.queue_free()
	await _step(1)
	# 正在消失的同队(到时间的小弟)也不算
	var imp := MonsterDB.spawn("t_imp")
	_room(main).world.add_child(imp)
	imp.team = shaman.team
	imp.hp = 10
	await _step(2)
	_check(imp.is_gone() and not imp.is_dead() and not shaman._ally_hurt(80.0), "TRIGGER: a mate that is on its way out - expiring, not dead - does not count as short of HP")
	imp.queue_free()
	await _step(1)
	hurt_mate = _spawn_monster(main, "t_grunt", Vector2(900.0, lane))
	hurt_mate.hp = 100
	_check(shaman._ally_hurt(80.0), "TRIGGER: a living mate at half HP counts")

	# ---- 那一掷认死理(种子定死的一掷, 不看统计): 挨打的那一下只掷"挨打触发的"那几招——没写 on_hit 的(只按血量的)不因为挨了一下重掷;
	#      挨打触发的几率按这一次掷出来的算, 掷不过就是不过; 对方放技能触发的几率也是每来一次事件掷一次, 走的是人物放技能的那条路;
	#      不带事件的几率在"从不满足变成满足"的那一刻掷一次, 掷不过就不过, 一直满足着也不重掷
	lord.ai_enabled = false
	lord.hp = lord.max_hp
	await _step(2)
	for i in lord.skills.size():   # 先都当成掷过了的: 谁被重掷了谁就翻过来
		lord._lucky[i] = 1
	var seed_hit := -1   # 第一个数 >= 0.5(第 5 招的那一掷不过), 第二个数 >= 0.01、第三个数 >= 0.5(两招狂暴要是被重掷, 掷出来的都是不过)
	for k in range(1, 400):
		seed(k)
		if randf() >= 0.5 and randf() >= 0.01 and randf() >= 0.5:
			seed_hit = k
			break
	var seed_cast := -1   # 第一个数 < 0.5(第 10 招的那一掷过)
	for k in range(1, 400):
		seed(k)
		if randf() < 0.5:
			seed_cast = k
			break
	var seed_edge := -1   # 第一个数 >= 0.01(1% 的狂暴不过), 第二个数 >= 0.5(50% 的狂暴不过)
	for k in range(1, 400):
		seed(k)
		if randf() >= 0.01 and randf() >= 0.5:
			seed_edge = k
			break
	_check(seed_hit > 0 and seed_cast > 0 and seed_edge > 0, "TRIGGER: setup - a seed was found for each roll")
	seed(seed_hit)
	lord._note_event("on_hit")
	_check(int(lord._lucky[5]) == 0 and not lord._trigger_met(5, null) and int(lord._lucky[6]) == 1 and int(lord._lucky[8]) == 1 and int(lord._lucky[10]) == 1,
		"TRIGGER: one blow is one roll for the 50% counter - failed, it stays in; the triggers that are not about blows keep the rolls they already had")
	lord._lucky[10] = 0
	seed(seed_cast)
	lord.battle.foe_skill_cast.emit(player)   # 和人物放技能走的是同一条路(BattleSpace.note_skill_cast)
	_check(int(lord._lucky[10]) == 1 and lord._trigger_met(10, null) and int(lord._lucky[5]) == 0,
		"TRIGGER: the player casting a skill is one roll for a cast-sensed 50% move - passed, it may come out while its window is open; the blow counter is not touched")
	lord._lucky[10] = 1
	seed(seed_hit)   # 第一个数 >= 0.5: 这一掷不过
	lord.battle.foe_skill_cast.emit(player)
	_check(int(lord._lucky[10]) == 0 and not lord._trigger_met(10, null), "TRIGGER: ...and a roll that fails keeps a cast-sensed move in although its window is open")
	lord.hp = lord.max_hp
	await _step(2)
	seed(seed_edge)
	lord.hp = int(float(lord.max_hp) * 0.5)
	await _step(3)
	_check(int(lord._lucky[6]) == 0 and int(lord._lucky[8]) == 0 and lord._was_on[6] == 1 and lord._was_on[8] == 1
		and not lord._trigger_met(6, null) and not lord._trigger_met(8, null), "TRIGGER: crossing the HP line is one roll for each chance rage - failed, they stay in")
	await _step(200)
	_check(int(lord._lucky[6]) == 0 and int(lord._lucky[8]) == 0 and lord._was_on[6] == 1 and lord._was_on[8] == 1
		and not lord._trigger_met(6, null) and not lord._trigger_met(8, null), "TRIGGER: ...and neither is rolled again while the HP stays under the line")
	lord.hp = lord.max_hp
	await _step(2)

	# ---- 不打人的招不用先凑到人物的纵深: 狂暴是增益段, 人物在别的行上照样当场出
	var far_lord := _spawn_monster(main, "t_berserker", Vector2(480.0, lane + 300.0))
	far_lord.hp = int(float(far_lord.max_hp) * 0.29)
	far_lord.ai_enabled = true
	_check(not far_lord._depth_reaches(player), "TRIGGER: setup - this one is not lined up with the player")
	var raged := await _until(func() -> bool: return far_lord.has_buff("T Fury"), 40)
	_check(raged and far_lord._skill_cooldowns[0] > 0.0 and not far_lord._depth_reaches(player) and names.has("T Rage")
		and far_lord.attack_power == 150 and is_equal_approx(far_lord.attack_speed, 1.2) and far_lord.has_buff("T Fury"),
		"TRIGGER: ...and still rages at once - a move that strikes nobody is not held back by the depth check; the fury it gains is +50 attack and +20% attack speed")
	await _drop(main)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "TRIGGER: the real monster table is back")

# ---------------------------------------------------------------- 增益技能: 配置
## 怪物的增益技能(任务 73): 判定段的 kind 写 buff——target(self / allies)/ radius / buff(名字、时间、属性、霸体)/ heal 的读法和校验;
## 这一段没有伤害和判定框; 既不增益也不回血的 / 写坏了的每一处报一条
func _test_support_config() -> void:
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "SUPPORT CONFIG: the real monster table loads clean  %s" % str(MonsterDB.errors))
	MonsterDB._reset()
	MonsterDB._parse({"monsters": _trigger_probes()})
	MonsterDB._loaded = true
	var lord := MonsterDB.monster("t_berserker")
	var shaman := MonsterDB.monster("t_shaman")
	_check(MonsterDB.errors.is_empty() and lord != null and shaman != null, "SUPPORT CONFIG: the probe monsters load clean  %s" % str(MonsterDB.errors))
	var rage: AttackDef = lord.skills[0].attack if lord != null else null
	var mending: AttackDef = shaman.skills[0].attack if shaman != null else null
	var cry: AttackDef = shaman.skills[1].attack if shaman != null else null
	var care: AttackDef = shaman.skills[2].attack if shaman != null else null
	_check(rage != null and rage.kind == AttackDef.Kind.BUFF and not rage.buff_allies and rage.buff_radius == MonsterDB.DEFAULT_BUFF_RADIUS
		and rage.buff == {"name": "T Fury", "time": 5.0, "stats": {"atk": 50.0, "attack_speed": 20.0}, "armor": false} and rage.heal == 0.0
		and is_equal_approx(rage.active_from, 0.2) and rage.active_to == rage.active_from and is_equal_approx(rage.duration, 0.5)
		and rage.damage == 0 and rage.knockback == 0.0 and rage.launch == 0.0 and rage.down == 0.0 and rage.hitstop == 0.0 and rage.stun == 0.0
		and rage.debuff.is_empty() and rage.ailment.is_empty() and rage.visual.is_empty() and rage.box == AttackDef.new().box and Monster._blow_of(rage) == null,
		"SUPPORT CONFIG: a buff segment reads its buff - name, seconds, stats, armour off - as one instant (to = from) that strikes nobody and carries no hit reactions")
	_check(cry != null and cry.kind == AttackDef.Kind.BUFF and cry.buff_allies and cry.buff_radius == Vector2(120.0, 40.0) and cry.heal == 0.0
		and cry.buff == {"name": "T War Cry", "time": 3.0, "stats": {"atk": 10.0}, "armor": true} and not cry.buff.is_empty(),
		"SUPPORT CONFIG: target: allies reads in with its radius, and armour: true inside the buff")
	_check(mending != null and mending.kind == AttackDef.Kind.BUFF and mending.buff_allies and mending.buff_radius == Vector2(300.0, 120.0)
		and is_equal_approx(mending.heal, 20.0) and mending.buff.is_empty() and mending.buff_steps.is_empty()
		and care != null and care.kind == AttackDef.Kind.BUFF and not care.buff_allies and care.buff_radius == MonsterDB.DEFAULT_BUFF_RADIUS
		and is_equal_approx(care.heal, 30.0) and care.buff.is_empty(),
		"SUPPORT CONFIG: a heal-only segment reads heal as a percentage of the target's max HP; allies take the written radius and self alone the default one")
	_check(Monster._blow_of(lord.skills[1].attack) != null and Monster._blow_of(lord.skills[1].attack).kind == AttackDef.Kind.MELEE,
		"SUPPORT CONFIG: a striking move still has its striking segment (only support-only moves are nobody-striking)")

	# ---- 写坏了的每一处报一条; 什么都不做的那一段不收(只剩它的技能跟着不要)
	var cut := {"from": 0.1, "to": 0.2, "box": [0, 0, 220, 240], "damage": 6}
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [{"id": "x_preacher", "name": "X Preacher", "scene": "res://scenes/ogre.tscn", "hp": 100, "cost": 10, "skills": [
		{"name": "X Empty Help", "duration": 0.3, "hits": [{"kind": "buff", "from": 0.2}]},
		{"name": "X Bad Help", "duration": 0.3, "hits": [{"kind": "buff", "from": 0.2, "target": "foes", "radius": [0, 30], "damage": 5, "to": 0.3,
			"buff": {"time": 0, "stats": {"luck": 1, "atk": "low", "def": -5}}, "visual": {"image": "res://icon.svg"}}]},
		{"name": "X Bad Heal", "duration": 0.3, "hits": [{"kind": "buff", "from": 0.2, "heal": -5}]},
		{"name": "X Late Help", "duration": 0.3, "hits": [{"kind": "buff", "from": 0.9, "heal": 5}]},
		{"name": "X Armor", "duration": 0.3, "hits": [{"kind": "buff", "from": 0.2, "heal": 5, "buff": {"name": "X Skin", "armor": "yes"}}]},
		{"name": "X Stray", "duration": 0.3, "hits": [{"kind": "buff", "from": 0.2, "heal": 5, "visual": {"image": "res://icon.svg"}, "debuff": {"name": "X Slow", "time": 2, "stats": {"move_speed": -30}}}]},
		{"name": "X Then Cut", "duration": 0.6, "hits": [{"kind": "buff", "from": 0.2, "heal": 5}, {"from": 0.3, "to": 0.4, "box": [0, 0, 220, 240], "damage": 6}]},
	]}]})
	MonsterDB._loaded = true
	var bad := MonsterDB.errors
	_check(bad.size() == 16
		and _reports(bad, "怪物 'x_preacher' 的 skills[0] 的 hits[0]: 增益的那一段要写 buff(给目标上的增益)或者 heal(回目标最大生命的百分之几), 不然什么都不做")
		and _reports(bad, "怪物 'x_preacher' 的 skills[1] 的 hits[0] 里有不认识的字段 'damage'(可以用的是 [\"kind\", \"from\", \"fx\", \"target\", \"radius\", \"buff\", \"heal\"])")
		and _reports(bad, "怪物 'x_preacher' 的 skills[1] 的 hits[0] 里有不认识的字段 'to'(可以用的是 [\"kind\", \"from\", \"fx\", \"target\", \"radius\", \"buff\", \"heal\"])")
		and _reports(bad, "怪物 'x_preacher' 的 skills[1] 的 hits[0] 里有不认识的字段 'visual'(可以用的是 [\"kind\", \"from\", \"fx\", \"target\", \"radius\", \"buff\", \"heal\"])")
		and _reports(bad, "怪物 'x_preacher' 的 skills[1] 的 hits[0] 的 target 只能是 self(不写: 只给自己)/ allies(自己 + 周围的同队): 'foes'")
		and _reports(bad, "怪物 'x_preacher' 的 skills[1] 的 hits[0] 的 radius 要是 [x, y], 两个都是 > 0 的数: '[0, 30]'")
		and _reports(bad, "怪物 'x_preacher' 的 skills[1] 的 hits[0] 的 buff: 增益要有 name(英文名, 显示在目标头顶)")
		and _reports(bad, "怪物 'x_preacher' 的 skills[1] 的 hits[0] 的 buff 的 stats 里有不认识的属性 'luck'")
		and _reports(bad, "怪物 'x_preacher' 的 skills[1] 的 hits[0] 的 buff 的 stats.atk 要是一个数, 或者 [1 级的值, 每级加多少] 两个数: 'low'")
		and _reports(bad, "怪物 'x_preacher' 的 skills[1] 的 hits[0] 的 target 只能是 self(不写: 只给自己)/ allies(自己 + 周围的同队): 'foes'")
		and _reports(bad, "怪物 'x_preacher' 的 skills[2] 的 hits[0] 的 heal 要 > 0: '-5'")
		and _reports(bad, "怪物 'x_preacher' 的 skills[3] 的 hits[0]: from(0.90) 超过了动作的时长 duration(0.30), 这一段永远放不出来")
		and _reports(bad, "怪物 'x_preacher' 的 skills[4] 的 hits[0] 的 buff 的 armor 只能是 true / false: 'yes'")
		and _reports(bad, "怪物 'x_preacher' 的 skills[5] 的 hits[0] 里有不认识的字段 'debuff'")
		and _reports(bad, "怪物 'x_preacher' 的 skills[5] 的 hits[0] 里有不认识的字段 'visual'"),
		"SUPPORT VALIDATION: every broken spot is reported once (%d, expected 16) - stray keys on a support segment, a bad target / radius, a buff without a name / seconds / good stats, a bad heal, a late release, a bad armour flag; a segment that would do nothing at all  %s" % [bad.size(), str(bad)])
	var preacher := MonsterDB.monster("x_preacher")
	var kept: Array = []
	for s in (preacher.skills if preacher != null else []):
		kept.append(s.display_name)
	_check(preacher != null and kept == ["X Late Help", "X Armor", "X Stray", "X Then Cut"] and is_equal_approx(preacher.skills[0].attack.active_from, 0.3)
		and preacher.skills[0].attack.active_to == preacher.skills[0].attack.active_from and is_equal_approx(preacher.skills[0].attack.heal, 5.0)
		and preacher.skills[1].attack.buff.is_empty() and is_equal_approx(preacher.skills[1].attack.heal, 5.0) and not preacher.skills[1].attack.buff_allies
		and preacher.skills[2].attack.debuff.is_empty() and preacher.skills[2].attack.visual.is_empty() and is_equal_approx(preacher.skills[2].attack.heal, 5.0)
		and preacher.skills[3].attack.kind == AttackDef.Kind.BUFF and preacher.skills[3].attack.segments.size() == 1
		and preacher.skills[3].attack.segments[0].kind == AttackDef.Kind.MELEE and preacher.skills[3].attack.segments[0].damage == 6,
		"SUPPORT VALIDATION: the three do-nothing segments are dropped along with their skills; a late release is pulled to the end; a buff without stats is dropped and its heal kept; a stray debuff on a support segment is not read; a buff segment may lead a move that strikes afterwards")

	# ---- 不到 1 秒的时间是合法的: 增益 / 减益都照写的读(只有没写 / 写坏了的才换成 1 秒)
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [{"id": "x_quick", "name": "X Quick", "scene": "res://scenes/ogre.tscn", "hp": 100, "cost": 10, "skills": [
		{"name": "X Quick Cry", "duration": 0.3, "hits": [{"kind": "buff", "from": 0.2, "buff": {"name": "X Haste", "time": 0.5, "stats": {"atk": 5}}}]},
		{"name": "X Quick Hex", "duration": 0.3, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 220, 240], "damage": 6, "debuff": {"name": "X Daze", "time": 0.25, "stats": {"def": -5}}}]},
	]}]})
	MonsterDB._loaded = true
	var quick := MonsterDB.monster("x_quick")
	_check(MonsterDB.errors.is_empty() and quick != null and is_equal_approx(float(quick.skills[0].attack.buff.get("time", 0.0)), 0.5)
		and is_equal_approx(float(quick.skills[1].attack.debuff.get("time", 0.0)), 0.25),
		"SUPPORT CONFIG: a buff / a debuff written to last less than a second keeps its seconds - only a missing or a broken time becomes 1  %s" % str(MonsterDB.errors))
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "SUPPORT CONFIG: the real monster table is back")

# ---------------------------------------------------------------- 增益技能: 规则
## 怪物的增益技能的规则(任务 73): 增益段到了时刻给自己 / 地上椭圆里的同队上增益(属性并进能力、带 armor 的霸体)、回最大生命的百分之几;
## 同名的不叠加(时间取长的、属性换新的), 到时间回去, 死了清掉; 满血的不回、死了的不回; 回了血 / 上了增益各发一个信号;
## 怪物不白放: 没人回得了血、身上都带着这个增益的招不出; 同队缺血的时候才回血的触发条件在 AI 上管用
func _test_support_rules() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	_use_trigger_probes()
	_check(MonsterDB.errors.is_empty(), "SUPPORT: the probe monsters load clean  %s" % str(MonsterDB.errors))
	_pacify(main)
	player.max_hp = 5000
	player.hp = 5000
	var lane := 416.0
	player.global_position = _at(main, Vector2(300.0, lane))
	var buffed: Array = []   # [目标, 增益, 谁放的]
	var healed: Array = []   # [目标, 回了多少, 谁放的]
	var released: Array = []   # [放出者, 那一段]
	battle.buff_applied.connect(func(t: Entity, b: Dictionary, src: Entity) -> void: buffed.append([t, b, src]))
	battle.entity_healed.connect(func(e: Entity, n: int, src: Entity) -> void: healed.append([e, n, src]))
	battle.fx_released.connect(func(a: Entity, seg: AttackDef) -> void: released.append([a, seg]))
	var shaman := _spawn_monster(main, "t_shaman", Vector2(640.0, lane))
	var near := _spawn_monster(main, "t_grunt", Vector2(680.0, lane))
	var far := _spawn_monster(main, "t_grunt", Vector2(680.0, lane + 200.0))
	var cut_before := _damage(near, player, near.attack)
	var guard := float(player.defense)   # 人物的防御: 一下打在人物身上的伤害 = 写的数 x 200 / (200 + 防御), 四舍五入
	_check(shaman._buffs.is_empty() and near._buffs.is_empty() and far._buffs.is_empty() and near.attack_power == 100 and not near.has_super_armor()
		and cut_before == roundi(10.0 * 200.0 / (200.0 + guard)) and shaman._worth_it(shaman.skills[1]) and not shaman._worth_it(shaman.skills[0]) and not shaman._worth_it(shaman.skills[2]),
		"SUPPORT: setup - three monsters, nobody buffed; the war cry is worth casting (nobody has it) while nobody is short of HP, so a heal would do nothing - not worth casting")

	# ---- 给周围的同队上增益: 自己 + 椭圆里的同队; 椭圆外的 / 对方没有
	_check(shaman.start_attack(shaman.skills[1]) and near._buffs.is_empty(), "SUPPORT: a support move starts like any move; nothing lands before its segment's moment")
	var landed := await _until(func() -> bool: return near.has_buff("T War Cry"), 20)
	_check(landed and shaman.has_buff("T War Cry") and not far.has_buff("T War Cry") and player.statuses().is_empty()
		and buffed.size() == 2 and buffed[0][0] == shaman and buffed[1][0] == near and buffed[0][2] == shaman and buffed[1][2] == shaman
		and buffed[1][1] == {"name": "T War Cry", "time": 3.0, "stats": {"atk": 10.0}, "armor": true} and released.size() == 1 and released[0][0] == shaman
		and released[0][1] == shaman.skills[1],
		"SUPPORT: at 0.2 s the buff lands on the caster and the mate whose feet are inside the ellipse - not on the mate outside it nor on the other side; one report per target and the segment's own effect is released")
	var cut_after := _damage(near, player, near.attack)
	_check(near.attack_power == 110 and shaman.attack_power == 110 and far.attack_power == 100 and cut_after == roundi(11.0 * 200.0 / (200.0 + guard)) and cut_after > cut_before
		and near.has_super_armor() and shaman.has_super_armor() and not far.has_super_armor(),
		"SUPPORT: the buff's stats join the monster's own - +10 attack is +10% damage (10 -> 11) - and armour: true makes it armoured while it lasts")
	var hp0 := near.hp
	near.take_hit(player, Hitbox.new(player, AttackDef.make({"damage": 4, "hitstop": 0.0, "stun": 0.3, "knockback": 300.0})))
	_check(near.hp == hp0 - 4 and near.state != Entity.State.HURT and near.knockback == Vector2.ZERO,
		"SUPPORT: struck while armoured by the buff it only loses HP - no hit stun, no knockback")
	var st: Array = near.statuses()
	_check(st.size() == 1 and st[0]["name"] == "T War Cry" and st[0]["color"] == Monster.BUFF_COLOR and st[0]["left"] > 2.5 and st[0]["left"] <= 3.0
		and st[0]["total"] == 3.0 and not st[0]["control"],
		"SUPPORT: the buff shows up among the monster's statuses in the buff colour with its seconds left")
	_check(not shaman._worth_it(shaman.skills[1]), "SUPPORT: while everyone in reach wears the war cry it is not worth casting again")
	near._buffs.erase("T War Cry")
	near._on_buffs_changed()
	_check(shaman._worth_it(shaman.skills[1]) and not near.has_super_armor(), "SUPPORT: a mate that lost it makes it worth casting again (and the armour went with it)")

	# ---- 再上一次: 时间取长的、属性换新的; 不同名的各走各的钟; 到时间回去
	near.apply_buff({"name": "T War Cry", "time": 3.0, "stats": {"atk": 10.0}, "armor": true}, shaman)
	await _step(60)
	var left := near.buff_left("T War Cry")
	near.apply_buff({"name": "T War Cry", "time": 1.0, "stats": {"atk": 5.0}}, shaman)
	_check(left < 2.1 and left > 1.9 and is_equal_approx(near.buff_left("T War Cry"), left) and near._buffs["T War Cry"]["total"] == 3.0
		and near.attack_power == 105 and not near.has_super_armor() and buffed.size() == 2,
		"SUPPORT: the same buff applied again keeps the longer time left and takes the new stats; applying it by hand reports nothing")
	near.apply_buff({"name": "T Other", "time": 4.0, "stats": {"atk": 20.0}}, shaman)
	_check(near.attack_power == 125 and near._buffs.size() == 2, "SUPPORT: buffs of different names stack")
	await _step(130)
	_check(not near.has_buff("T War Cry") and near.has_buff("T Other") and near.attack_power == 120, "SUPPORT: each buff runs on its own clock; the first is gone, the second still on")
	await _step(150)
	_check(near._buffs.is_empty() and near.attack_power == 100 and not near.has_super_armor() and not shaman.has_buff("T War Cry")
		and shaman.attack_power == 100 and not shaman.has_super_armor() and shaman._worth_it(shaman.skills[1]),
		"SUPPORT: when a buff runs out the stats go back where they were - on the mate and on the caster - and the war cry is worth casting again")
	_check(near.apply_buff({"name": "T War Cry", "time": 3.0, "stats": {"atk": 10.0}}, shaman), "SUPPORT: a living monster takes a buff applied by hand")
	# 暴击: 怪物表的 crit 物理 / 魔法共用(探针的这只写了 12.5), 增益 / 减益的 crit 两个都加, mcrit 只加魔法; 不低于 0
	_check(far.crit_rate == 12.5 and far.magic_crit_rate == 12.5, "SUPPORT: a monster's crit from the table serves both the physical and the magic crit rate")
	far.apply_buff({"name": "T Keen", "time": 5.0, "stats": {"crit": 20.0}}, shaman)
	far.apply_buff({"name": "T Keen Magic", "time": 5.0, "stats": {"mcrit": 5.0}}, shaman)
	_check(far.crit_rate == 32.5 and far.magic_crit_rate == 37.5, "SUPPORT: crit in a buff raises both of a monster's crit rates - it has but one, here 12.5 - and mcrit only the magic one")
	far.apply_debuff({"name": "T Hexed", "time": 5.0, "stats": {"crit": -60.0}}, player)
	_check(far.crit_rate == 0.0 and far.magic_crit_rate == 0.0 and far._buffs.size() == 2, "SUPPORT: a crit debuff lowers them the same way, never under 0, and leaves the buffs alone")
	far.debuffs.clear()
	far._on_debuffs_changed()
	_check(far.crit_rate == 32.5 and far.magic_crit_rate == 37.5, "SUPPORT: ...and back once the debuff is gone")
	near.die()
	_check(near.is_dead() and near._buffs.is_empty() and not near.has_super_armor() and near.statuses().is_empty()
		and not near.apply_buff({"name": "T Late", "time": 3.0, "stats": {"atk": 10.0}}, shaman) and not near._buffs.has("T Late"),
		"SUPPORT: a dead monster loses its buffs and takes no new one")
	near.queue_free()
	await _step(1)

	# ---- 回血: 目标最大生命的百分之几; 满血的不回、死了的不回; 回了多少发 entity_healed; 只给自己的只回自己
	far.hp = 100
	shaman.hp = 300
	_check(shaman.start_attack(shaman.skills[0]) and healed.is_empty(), "SUPPORT: the mending move starts; nothing is healed before its moment")
	await _step(26)
	_check(far.hp == 100 and shaman.hp == 420 and healed.size() == 1 and healed[0][0] == shaman and healed[0][1] == 120 and healed[0][2] == shaman,
		"SUPPORT: allies within 300 x 120 - the caster itself is healed 20% of 600, the mate 200 px deeper is out of reach and stays at 100")
	shaman.hp = 595
	shaman.start_attack(shaman.skills[2])
	await _step(26)
	_check(shaman.hp == 600 and healed.size() == 2 and healed[1][0] == shaman and healed[1][1] == 5 and far.hp == 100,
		"SUPPORT: a heal never goes past max HP - 595 + 30% of 600 reports +5; a self-only segment leaves the mate alone")
	healed.clear()
	shaman.hp = shaman.max_hp
	shaman.start_attack(shaman.skills[2])
	await _step(26)
	_check(healed.is_empty() and shaman.hp == shaman.max_hp, "SUPPORT: a monster at full HP gets nothing out of a heal segment and nothing is reported for it")
	far.take_hit(player, Hitbox.new(player, _lethal_def()))
	far.hp = -50
	shaman.hp = 100
	shaman.start_attack(shaman.skills[0])
	await _step(26)
	_check(far.is_dead() and far.hp == -50 and far.restore_hp(10) == 0 and far.hp == -50 and shaman.hp == 220 and healed.size() == 1 and healed[0][0] == shaman,
		"SUPPORT: a dead body in the ellipse is not healed (it only takes the caster's own heal) - and restore_hp by hand gives a dead body nothing")
	far.queue_free()
	await _step(1)

	# ---- AI: 满血的时候不白放回血的; 同队里有人缺血了才放(触发条件 ally_hp_below), 放了就把他补回来
	var mate := _spawn_monster(main, "t_grunt", Vector2(680.0, lane))
	shaman.hp = shaman.max_hp
	shaman._cooldown = 0.0
	shaman._skill_cooldowns.fill(0.0)
	shaman.ai_enabled = true
	await _step(90)
	_check(shaman._skill_cooldowns[2] == 0.0 and shaman._skill_cooldowns[0] == 0.0 and shaman._skill_cooldowns[1] > 0.0
		and shaman.has_buff("T War Cry") and mate.has_buff("T War Cry"),
		"SUPPORT: AI on with everyone at full HP - the shaman cries war (nobody had it) and never wastes the two heals  [%s]" % str(shaman._skill_cooldowns))

	# 出招的时候也过"放了有效果"这一道门(离线查 _pick_move): 谁都满血、身上都带着增益, 几招增益都不该被抽到——抽得到普攻就只有普攻
	var picks: Array = []
	for k in 20:
		shaman._cooldown = 0.0
		shaman._skill_cooldowns.fill(0.0)
		seed(k)
		picks.append(shaman._pick_move(130.0, player))
	_check(not picks.has(0) and not picks.has(1) and not picks.has(2), "SUPPORT: asked what it would cast with everyone at full HP and all buffed - never the mending, never the war cry again, never the self heal  %s" % str(picks))
	mate.hp = 100
	var topped := await _until(func() -> bool: return mate.hp == 180, 150)
	_check(topped and shaman._skill_cooldowns[0] > 0.0, "SUPPORT: a mate dropping to half HP is the mending move's moment - within a few seconds the mate is back up by 20% of its max")
	await _drop(main)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "SUPPORT: the real monster table is back")

# ---------------------------------------------------------------- 增益技能: 界面
## 怪物的增益在界面上的样子(任务 73): 带着增益的普通怪一直挂着头顶的信息(那一列字里写着增益的名字和还剩几秒), 增益落在谁身上就在谁头顶飘它的名字(绿色),
## 回了血在头顶报 +N HP; 增益到点了头顶的信息跟着收
func _test_support_ui() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	_use_trigger_probes()
	_check(MonsterDB.errors.is_empty(), "SUPPORT UI: the probe monsters load clean  %s" % str(MonsterDB.errors))
	_pacify(main)
	player.max_hp = 5000
	player.hp = 5000
	var lane := 416.0
	player.global_position = _at(main, Vector2(300.0, lane))
	await _mouse_move(Vector2(640.0, 650.0))
	var shaman := _spawn_monster(main, "t_shaman", Vector2(640.0, lane))
	var near := _spawn_monster(main, "t_grunt", Vector2(680.0, lane))
	await _step(2)
	_check(near.tag != null and not near.tag.visible and near.tag.status_text() == "", "SUPPORT UI: an ordinary monster carrying nothing keeps its tag hidden")
	shaman.start_attack(shaman.skills[1])
	var got := await _until(func() -> bool: return near.has_buff("T War Cry"), 20)
	await _step(2)
	var cry := _floating_node(main, "T War Cry")
	_check(got and near.tag.visible and near.tag.status_text() == "T War Cry 3" and cry != null and cry.color == Monster.BUFF_COLOR and cry.font_size == 15
		and cry.global_position.y < shaman.global_position.y - shaman.bounds.size.y
		and _floating(main, "T War Cry") and shaman.tag.visible,
		"SUPPORT UI: a buffed ordinary monster keeps its tag up - the status line names the buff and its seconds left - and the buff's name floats over each target in the buff colour  [%s]" % near.tag.status_text())
	var head: Vector2 = get_viewport().get_canvas_transform() * (near.global_position + Vector2(0.0, -20.0))
	await _mouse_move(head)
	_check(near.tag.visible and near.tag.text() == "Lv.1  T Grunt", "SUPPORT UI: hovering it still shows its tag - level and name")
	await _mouse_move(Vector2(640.0, 650.0))
	await _until(func() -> bool: return shaman.state == Entity.State.IDLE, 40)
	near.hp = 100
	shaman.start_attack(shaman.skills[0])
	await _step(26)
	var mend := _floating_node(main, "+40 HP")
	_check(near.hp == 140 and mend != null and mend.color == Color("7cf29a") and mend.font_size == 20
		and mend.global_position.y < near.global_position.y - near.bounds.size.y,
		"SUPPORT UI: a healed monster gets +N HP over its head, in the colour of the player's own healing")
	await _step(190)
	_check(not near.has_buff("T War Cry") and not near.tag.visible, "SUPPORT UI: once the buff runs out the tag of an unbuffed ordinary monster goes again")
	await _drop(main)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "SUPPORT UI: the real monster table is back")

# ---------------------------------------------------------------- 技能等级: 配置
## 怪物技能的等级(任务 73): 一招写 level(几级就是几级, 不写跟怪物的等级); damage / 持续伤害的 damage / 减益 / 增益的属性值能写成 [1 级的值, 每级加多少];
## 普攻的单段简写和召唤物(ally)的招不认这种写法; 写坏了的每一处报一条
func _level_probes() -> Array:
	return [{"id": "x_vet", "name": "X Vet", "scene": "res://scenes/ogre.tscn", "hp": 100, "cost": 10,
		"attack": {"duration": 0.4, "level": 3, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 220, 240], "damage": [100, 7.5],
			"debuff": {"name": "X Weak", "time": 2, "stats": {"def": [-20, -2], "mdef": -10}},
			"ailment": {"kind": "burn", "chance": 100, "time": 3, "damage": [6, 1]}}]},
		"skills": [
			{"name": "X Plain And Paired", "duration": 0.4, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 220, 240], "damage": 100},
				{"from": 0.2, "to": 0.3, "box": [0, 0, 220, 240], "damage": [100, 10]}]},
			{"name": "X Helping", "duration": 0.4, "hits": [{"kind": "buff", "from": 0.1, "buff": {"name": "X Bless", "time": 5, "stats": {"atk": [10, 2.5]}}}]},
		]}]

func _test_move_level_config() -> void:
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "LEVEL CONFIG: the real monster table loads clean  %s" % str(MonsterDB.errors))
	MonsterDB._reset()
	MonsterDB._parse({"monsters": _level_probes()})
	MonsterDB._loaded = true
	var vet := MonsterDB.monster("x_vet")
	_check(MonsterDB.errors.is_empty() and vet != null and vet.skills.size() == 2, "LEVEL CONFIG: the probe monster loads clean  %s" % str(MonsterDB.errors))
	var a: AttackDef = vet.attack if vet != null else null
	_check(a != null and a.skill_level == 3 and a.damage == 100 and a.damage_step == 7.5
		and a.debuff == {"name": "X Weak", "time": 2.0, "stats": {"def": -20.0, "mdef": -10.0}} and a.debuff_steps == {"def": -2.0}
		and a.ailment == {"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 6.0} and a.ailment_step == 1.0 and not a.ailment.has("damage_step"),
		"LEVEL CONFIG: a move's level and its paired values read in - damage [100, +7.5], a debuff's def [-20, -2] beside a plain mdef, a burn's damage [6, +1] - the steps kept apart from the numbers themselves")
	var both: AttackDef = vet.skills[0].attack if vet != null else null
	var help: AttackDef = vet.skills[1].attack if vet != null else null
	_check(both != null and both.skill_level == 0 and both.damage == 100 and both.damage_step == -1.0 and both.segments.size() == 1
		and both.segments[0].damage == 100 and both.segments[0].damage_step == 10.0 and both.segments[0].skill_level == 0
		and help != null and help.skill_level == 0 and help.buff == {"name": "X Bless", "time": 5.0, "stats": {"atk": 10.0}, "armor": false} and help.buff_steps == {"atk": 2.5},
		"LEVEL CONFIG: a level belongs to the whole move (first segment only); in one move a plain 100 and a paired [100, +10] sit side by side; a buff's stat may be paired too")
	var spawned := MonsterDB.spawn("x_vet")
	_check(spawned != null and spawned.attack.skill_level == 3 and spawned.attack.damage_step == 7.5 and spawned.attack.debuff_steps == {"def": -2.0}
		and spawned.skills[1].buff_steps == {"atk": 2.5} and spawned.attack != a,
		"LEVEL CONFIG: spawn copies the level and the paired bookkeeping into the monster's own copy of every move")
	if spawned != null:
		spawned.free()

	# ---- 写坏了的每一处报一条、换成能用的
	var cut := {"from": 0.1, "to": 0.2, "box": [0, 0, 220, 240], "damage": 6}
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "y_bad", "name": "Y Bad", "scene": "res://scenes/ogre.tscn", "hp": 100, "cost": 10,
			"attack": {"box": [5, 0, 126, 71], "damage": [10, 1]},
			"skills": [
				{"name": "Y Level", "level": 0, "duration": 0.3, "hits": [cut]},
				{"name": "Y Neg", "level": -2, "duration": 0.3, "hits": [cut]},
				{"name": "Y Frac", "level": 1.5, "duration": 0.3, "hits": [cut]},
				{"name": "Y Word", "level": "high", "duration": 0.3, "hits": [cut]},
				{"name": "Y Short", "duration": 0.3, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 220, 240], "damage": [10]}]},
				{"name": "Y Neg Step", "duration": 0.3, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 220, 240], "damage": [10, -1]}]},
				{"name": "Y Neg Base", "duration": 0.3, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 220, 240], "damage": [-5, 1]}]},
				{"name": "Y Junk", "duration": 0.3, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 220, 240], "damage": [10, "x"]}]},
				{"name": "Y Dot", "duration": 0.3, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 220, 240], "damage": 5, "ailment": {"kind": "burn", "time": 3, "damage": [6, -1]}}]},
				{"name": "Y Zero Dot", "duration": 0.3, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 220, 240], "damage": 5, "ailment": {"kind": "burn", "time": 3, "damage": [0, 1]}}]},
				{"name": "Y Stat", "duration": 0.3, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 220, 240], "damage": 5,
					"debuff": {"name": "Y Weaken", "time": 2, "stats": {"def": [-20], "mdef": [-10, -1]}}}]},
			]},
		{"id": "y_pet", "name": "Y Pet", "ally": true, "scene": "res://scenes/summon.tscn", "hp": 30, "skills": [{"name": "Y Pet Level", "level": 2, "duration": 0.3, "hits": [cut]}]},
		{"id": "y_pair_pet", "name": "Y Pair Pet", "ally": true, "scene": "res://scenes/summon.tscn", "hp": 30,
			"attack": {"duration": 0.3, "hits": [{"from": 0.1, "to": 0.2, "box": [5, 0, 126, 71], "damage": [10, 2]}]}},
		{"id": "y_plain_pet", "name": "Y Plain Pet", "ally": true, "scene": "res://scenes/summon.tscn", "hp": 30, "attack": {"box": [5, 0, 126, 71], "damage": 4}},
		{"id": "y_dot_pet", "name": "Y Dot Pet", "ally": true, "scene": "res://scenes/summon.tscn", "hp": 30,
			"skills": [{"name": "Y Pet Dot", "duration": 0.3, "hits": [{"from": 0.1, "to": 0.2, "box": [5, 0, 126, 71], "damage": 4, "ailment": {"kind": "burn", "time": 3, "damage": [6, 1]}}]}]},
		{"id": "y_buff_pet", "name": "Y Buff Pet", "ally": true, "scene": "res://scenes/summon.tscn", "hp": 30,
			"skills": [{"name": "Y Pet Bless", "duration": 0.3, "hits": [{"kind": "buff", "from": 0.1, "buff": {"name": "Y Pet Ward", "time": 5, "stats": {"atk": [10, 2]}}}]}]},
	]})
	MonsterDB._loaded = true
	var bad := MonsterDB.errors
	_check(bad.size() == 17
		and _reports(bad, "怪物 'y_bad' 的 attack 的 damage 要是一个 >= 0 的整数: '[10, 1]'")
		and _reports(bad, "怪物 'y_bad' 的 skills[0] 的 level(这一招的等级) 要是一个 >= 1 的整数: '0'")
		and _reports(bad, "怪物 'y_bad' 的 skills[1] 的 level(这一招的等级) 要是一个 >= 1 的整数: '-2'")
		and _reports(bad, "怪物 'y_bad' 的 skills[2] 的 level(这一招的等级) 要是一个 >= 1 的整数: '1.5'")
		and _reports(bad, "怪物 'y_bad' 的 skills[3] 的 level(这一招的等级) 要是一个 >= 1 的整数: 'high'")
		and _reports(bad, "怪物 'y_bad' 的 skills[4] 的 hits[0] 的 damage 要是一个数, 或者 [1 级的值, 每级加多少] 两个数: '[10]'")
		and _reports(bad, "怪物 'y_bad' 的 skills[5] 的 hits[0] 的 damage: 1 级的值要 >= 0、每级加多少要 >= 0: '[10, -1]'")
		and _reports(bad, "怪物 'y_bad' 的 skills[6] 的 hits[0] 的 damage: 1 级的值要 >= 0、每级加多少要 >= 0: '[-5, 1]'")
		and _reports(bad, "怪物 'y_bad' 的 skills[7] 的 hits[0] 的 damage 要是一个数, 或者 [1 级的值, 每级加多少] 两个数: '[10, \"x\"]'")
		and _reports(bad, "怪物 'y_bad' 的 skills[8] 的 hits[0] 的 ailment 的 damage: 1 级的值要 >= 0、每级加多少要 >= 0: '[6, -1]'")
		and _reports(bad, "怪物 'y_bad' 的 skills[8] 的 hits[0] 的 ailment: 持续伤害类('burn')的异常要写 damage(每秒掉施放者攻击力的百分之几, 每一级都要 > 0)")
		and _reports(bad, "怪物 'y_bad' 的 skills[9] 的 hits[0] 的 ailment: 持续伤害类('burn')的异常要写 damage(每秒掉施放者攻击力的百分之几, 每一级都要 > 0)")
		and _reports(bad, "怪物 'y_bad' 的 skills[10] 的 hits[0] 的 debuff 的 stats.def 要是一个数, 或者 [1 级的值, 每级加多少] 两个数: '[-20]'")
		and _reports(bad, "怪物 'y_pet': 召唤物(ally)的招不按等级算(它的伤害照抄人物的攻击力), 不能写 level、数值也不能写成 [1 级的值, 每级加多少]")
		and _reports(bad, "怪物 'y_pair_pet': 召唤物(ally)的招不按等级算(它的伤害照抄人物的攻击力), 不能写 level、数值也不能写成 [1 级的值, 每级加多少]")
		and _reports(bad, "怪物 'y_dot_pet': 召唤物(ally)的招不按等级算(它的伤害照抄人物的攻击力), 不能写 level、数值也不能写成 [1 级的值, 每级加多少]")
		and _reports(bad, "怪物 'y_buff_pet': 召唤物(ally)的招不按等级算(它的伤害照抄人物的攻击力), 不能写 level、数值也不能写成 [1 级的值, 每级加多少]")
		and not _reports(bad, "y_plain_pet"),
		"LEVEL VALIDATION: every broken spot is reported once (%d, expected 17) - a level that is not a whole number >= 1, pairs that are not two numbers / have a negative side, a paired value in the old single-segment shorthand, a burn that ends up without damage, a pair on an ally's move (a damage, a burn's damage, a buff's stat)  %s" % [bad.size(), str(bad)])
	var poor := MonsterDB.monster("y_bad")
	_check(poor != null and poor.skills.size() == 11 and poor.attack.damage == 10 and poor.attack.damage_step == -1.0
		and poor.skills[0].attack.skill_level == 0 and poor.skills[1].attack.skill_level == 0 and poor.skills[2].attack.skill_level == 0 and poor.skills[3].attack.skill_level == 0
		and poor.skills[4].attack.damage == 10 and poor.skills[4].attack.damage_step == -1.0 and poor.skills[5].attack.damage == 10 and poor.skills[6].attack.damage == 10
		and poor.skills[7].attack.damage == 10 and poor.skills[8].attack.ailment.is_empty() and poor.skills[8].attack.ailment_step == -1.0
		and poor.skills[9].attack.ailment.is_empty() and poor.skills[10].attack.debuff == {"name": "Y Weaken", "time": 2.0, "stats": {"mdef": -10.0}}
		and poor.skills[10].attack.debuff_steps == {"mdef": -1.0} and MonsterDB.monster("y_pet").skills[0].attack.skill_level == 2,
		"LEVEL VALIDATION: a broken level reads as none; a broken pair falls back to the plain default 10; a burn with a broken / zero damage is dropped; a broken stat keeps its good neighbour; an ally's written level is reported but kept")
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "LEVEL CONFIG: the real monster table is back")

# ---------------------------------------------------------------- 技能等级: 规则
## 技能等级的规则(任务 73): 进了地牢(Room.scale_monster)写成了对的数值按这一招的等级算(写了 level 用它, 没写用怪物的等级)——1 级的值 + 每级加多少 x (等级 - 1);
## 伤害类的只乘难度的倍率(不乘按等级加强的那一份), 属性值什么倍率都不乘; 普通的数照旧乘整体的倍率; 算过的不叠第二次; 写了等级的招, 它的异常状态没写 level 的按这一招的等级
func _test_move_level_rules() -> void:
	MonsterDB._reset()
	MonsterDB._parse({"monsters": _level_probes()})
	MonsterDB._loaded = true
	_check(MonsterDB.errors.is_empty(), "LEVEL: the probe monster loads clean  %s" % str(MonsterDB.errors))
	# 没进地牢的: 写成了对的还是 1 级的值; 地牢的整体倍率(scale_damage)只动普通的数
	var fresh := MonsterDB.spawn("x_vet")
	_check(fresh != null and fresh.attack.damage == 100 and fresh.skills[0].damage == 100 and fresh.skills[1].buff["stats"] == {"atk": 10.0},
		"LEVEL: a monster that never entered a dungeon holds the level-1 values")
	if fresh != null:
		fresh.scale_damage(2.0)
	_check(fresh != null and fresh.attack.damage == 100 and fresh.attack.ailment["damage"] == 6.0 and fresh.skills[0].damage == 200
		and fresh.skills[0].segments[0].damage == 100 and fresh.skills[0].segments[0].damage_step == 10.0,
		"LEVEL: the dungeon's plain multiplier (scale_damage) leaves paired values alone and doubles the plain ones")
	if fresh != null:
		fresh.free()

	var hard := GameData.DifficultyDef.new()
	hard.damage = 1.5
	var m := MonsterDB.spawn("x_vet")
	Room.scale_monster(m, 5, null)
	var k := 1.0 + Room.DAMAGE_PER_LEVEL * 4.0
	_check(m != null and m.max_hp == roundi(100.0 * (1.0 + Room.HP_PER_LEVEL * 4.0))
		and m.attack.skill_level == 3 and m.attack.damage == 115 and m.attack.damage_step == -1.0
		and m.attack.debuff["stats"] == {"def": -24.0, "mdef": -10.0} and m.attack.debuff_steps.is_empty()
		and m.attack.ailment["damage"] == 8.0 and m.attack.ailment_step == -1.0 and m.attack.ailment["level"] == 3,
		"LEVEL: scaled at dungeon level 5, a move written as level 3 counts two levels up - damage 100 + 7.5 x 2 = 115, the debuff's def -20 - 2 x 2, the burn 6 + 1 x 2 - with no plain level multiplier on them; the burn becomes level 3 like its move")
	_check(m != null and m.skills[0].skill_level == 0 and m.skills[0].damage == roundi(100.0 * k) and m.skills[0].damage_step == -1.0
		and m.skills[0].segments[0].damage == 140 and m.skills[0].segments[0].damage_step == -1.0
		and m.skills[1].buff["stats"] == {"atk": 20.0} and m.skills[1].buff_steps.is_empty() and not m.skills[1].buff.has("level"),
		"LEVEL: a move without a level follows the monster - its plain 100 becomes 100 x 1.6 = 160, its paired one 100 + 10 x 4 = 140; a paired buff stat grows the same way (10 + 2.5 x 4) and the pairing is spent")
	_check(MonsterDB.monster("x_vet").attack.damage == 100 and MonsterDB.monster("x_vet").attack.damage_step == 7.5 and MonsterDB.monster("x_vet").skills[1].attack.buff_steps == {"atk": 2.5},
		"LEVEL: the table itself is never touched")
	var hard_m := MonsterDB.spawn("x_vet")
	Room.scale_monster(hard_m, 5, hard)
	_check(hard_m != null and hard_m.attack.damage == 173 and hard_m.skills[0].damage == 240 and hard_m.skills[0].segments[0].damage == 210
		and hard_m.attack.ailment["damage"] == 12.0 and hard_m.attack.debuff["stats"] == {"def": -24.0, "mdef": -10.0} and hard_m.skills[1].buff["stats"] == {"atk": 20.0},
		"LEVEL: difficulty still multiplies damage - plain 100 x 1.6 x 1.5 = 240, paired 100 + 40 then x 1.5 = 210, the level-3 move 115 x 1.5; stats take no multiplier at all")
	for stale in [hard_m, m]:
		if stale != null:
			stale.free()
	var high := MonsterDB.spawn("x_vet")
	Room.scale_monster(high, 20, null)
	_check(high != null and high.attack.damage == 115 and high.skills[0].segments[0].damage == roundi(100.0 + 10.0 * 19.0) and high.skills[0].damage == roundi(100.0 * (1.0 + Room.DAMAGE_PER_LEVEL * 19.0)),
		"LEVEL: at dungeon level 20 the level-3 move stays at 115 while a move without a level follows the monster up to level 20")
	if high != null:
		high.free()
	# 真打出来: 这一只的招已经是算过的数(伤害按攻击力 100 放大)
	var main := await _spawn_main()
	var player := _player(main)
	_pacify(main)
	var in_room := _spawn_monster(main, "x_vet", Vector2(600.0, 416.0))
	Room.scale_monster(in_room, 5, null)
	player.global_position = _at(main, Vector2(300.0, 416.0))
	var plain_clone := AttackDef.make({"damage": 160, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var paired_clone := AttackDef.make({"damage": 140, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	_check(_damage(in_room, player, in_room.skills[0]) == _damage(in_room, player, plain_clone)
		and _damage(in_room, player, in_room.skills[0].segments[0]) == _damage(in_room, player, paired_clone)
		and _damage(in_room, player, in_room.skills[0]) > _damage(in_room, player, in_room.skills[0].segments[0]),
		"LEVEL: what the monster actually deals follows - its plain first hit lands like a 160, the paired second hit like a 140")
	in_room.apply_buff({"name": "X Bless", "time": 5.0, "stats": (in_room.skills[1].buff["stats"] as Dictionary)}, in_room)
	_check(in_room.attack_power == 120, "LEVEL: the paired buff, scaled, gives +20 attack")
	await _drop(main)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "LEVEL: the real monster table is back")

# ---------------------------------------------------------------- 怪物的走位 / 站位(任务 74)
## 任务 74 用的怪物表(探针, 只在内存里; 测完读回真的)。ai = 顶层的 ai 块(不写 = 传 null, 没有这一块、全是默认值)。
## 都拿史莱姆的画面、移速 240(一帧走 4 像素):
##   T Poster     近身: 攻击距离 200(站位的横向距离 = 7 成半 = 150), 普攻向前 160 + 受击圆 32 = 192 够得着, 纵深是默认的一格(+-32, 加受击圆 32 = 64)
##   T Narrow     同 Poster, 普攻的纵深只有 +-4(+ 受击圆 32 = 36): 站在离人物的行 56 的一排上够不着, 要凑回人物的行上才出得了手
##   T Short      同 Poster, 普攻只向前 50(+ 32 = 82): 站在 150 远横向够不着, 要走近; 自己不去另一侧(ai.flank = false)
##   T Loner      同 Poster, 不占站位(ai.posts = false)
##   T Homebody   同 Poster, 不去另一侧(ai.flank = false)
##   T Eager      同 Poster, 占站位、也去另一侧都自己写了 true(顶层关着的时候考"自己的写法管用")
##   T Sniper     没有普攻, 只有一招纵深 +-4 的近身技能 Poke: 站在排上够不着, 技能的冷却好了才凑回人物的行上放
##   T Ranger     远程: keep_distance 300, 只有飞行物 Bolt(纵深 +-32)
func _ai_tables(ai = null) -> void:
	var md := {"monsters": [
		{"id": "t_poster", "name": "T Poster", "scene": "res://scenes/slime.tscn", "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 200,
			"attack": {"box": [0, 0, 160, 80], "damage": 3, "knockback": 0}},
		{"id": "t_narrow", "name": "T Narrow", "scene": "res://scenes/slime.tscn", "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 200,
			"attack": {"box": [0, 0, 160, 80], "area": {"rect": [0, -4, 160, 8]}, "damage": 3, "knockback": 0}},
		{"id": "t_short", "name": "T Short", "scene": "res://scenes/slime.tscn", "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 200, "ai": {"flank": false},
			"attack": {"box": [0, 0, 50, 80], "damage": 3, "knockback": 0}},
		{"id": "t_loner", "name": "T Loner", "scene": "res://scenes/slime.tscn", "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 200, "ai": {"posts": false},
			"attack": {"box": [0, 0, 160, 80], "damage": 3, "knockback": 0}},
		{"id": "t_homebody", "name": "T Homebody", "scene": "res://scenes/slime.tscn", "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 200, "ai": {"flank": false},
			"attack": {"box": [0, 0, 160, 80], "damage": 3, "knockback": 0}},
		{"id": "t_eager", "name": "T Eager", "scene": "res://scenes/slime.tscn", "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 200, "ai": {"posts": true, "flank": true},
			"attack": {"box": [0, 0, 160, 80], "damage": 3, "knockback": 0}},
		{"id": "t_ranger", "name": "T Ranger", "scene": "res://scenes/slime.tscn", "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 300, "keep_distance": 300,
			"skills": [{"name": "Bolt", "cooldown": 5, "range": [0, 900], "weight": 5, "hits": [{"kind": "shot", "from": 0.1, "speed": 600, "range": 900, "box": [0, 0, 50, 60], "damage": 3}]}]},
		{"id": "t_sniper", "name": "T Sniper", "scene": "res://scenes/slime.tscn", "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 200,
			"skills": [{"name": "Poke", "cooldown": 5, "range": [0, 200], "weight": 1, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 160, 80], "area": {"rect": [0, -4, 160, 8]}, "damage": 3, "knockback": 0}]}]}]}
	if ai != null:
		md["ai"] = ai
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true

## 怪物走位的配置(任务 74): 怪物表顶层的 ai 块和一种怪自己的 ai 块——读法、默认值、校验。单房间地面纵深的范围是 336 ~ 592(人物站在 464 = 正中)
func _test_ai_config() -> void:
	MonsterDB.ensure_loaded()
	# 只跑这几个测试的时候别的表还没读过: 先让会对着怪物表读的那几份(WorldDB 的刷怪表 / SkillDB 的召唤段 / QuestDB 和 AchievementDB 的讨伐目标)对着真的读一遍,
	# 不然换成了探针的表它们才头一回读, 报一串"怪物表里没有这种怪物"
	WorldDB.ensure_loaded()
	SkillDB.ensure_loaded()
	QuestDB.ensure_loaded()
	AchievementDB.ensure_loaded()
	var k1 := MonsterDB.errors.is_empty() and MonsterDB.ai_posts() and MonsterDB.ai_flank() and MonsterDB.ai_row_gap() == 56.0 and MonsterDB.ai_rows() == 2 and MonsterDB.ai_dodge()
	_check(k1, "AI CONFIG: the real monster table carries a top-level ai block - posts and flanking on, post rows 56 px off the target's line, two rows above and below, ranged monsters back off diagonally  [%s]" % str(MonsterDB.errors))
	var offsets: Array = []
	for id in range(1, Monster.post_count() + 1):
		offsets.append(Monster.post_offset(id))
	_check(Monster.post_count() == 8 and offsets == [Vector2(1, 56), Vector2(1, -56), Vector2(-1, 56), Vector2(-1, -56), Vector2(1, 112), Vector2(1, -112), Vector2(-1, 112), Vector2(-1, -112)],
		"AI CONFIG: with two rows there are eight posts - right below / right above / left below / left above on the first row, the same four on the second  [%d %s]" % [Monster.post_count(), offsets])

	# 一份只带一种怪(T One)的表: ai = 顶层的 ai 块, own = 那一种怪自己的 ai 块(不写传 null)。返回报了几条
	var feed := func(ai, own) -> int:
		var row := {"id": "t_one", "name": "T One", "scene": "res://scenes/slime.tscn", "hp": 30, "cost": 10, "attack": {"box": [0, 0, 100, 80]}}
		if own != null:
			row["ai"] = own
		var md := {"monsters": [row]}
		if ai != null:
			md["ai"] = ai
		MonsterDB._reset()
		MonsterDB._parse(md)
		MonsterDB._loaded = true
		return MonsterDB.errors.size()
	var defaults := func() -> bool:
		return MonsterDB.ai_posts() and MonsterDB.ai_flank() and MonsterDB.ai_row_gap() == 56.0 and MonsterDB.ai_rows() == 2 and MonsterDB.ai_dodge()
	var n0: int = feed.call({}, {})
	_check(n0 == 0 and defaults.call() and MonsterDB.monster("t_one").posts == -1 and MonsterDB.monster("t_one").flank == -1,
		"AI CONFIG: empty ai blocks are fine and everything is at its default - the global block as well as a monster's own (both switches unset, i.e. follow the global one)  [%d errors]" % n0)
	var n1: int = feed.call({"posts": false, "flank": false, "row_gap": 40, "rows": 3, "dodge": false}, {"posts": true, "flank": false})
	var one := MonsterDB.monster("t_one")
	_check(n1 == 0 and not MonsterDB.ai_posts() and not MonsterDB.ai_flank() and MonsterDB.ai_row_gap() == 40.0 and MonsterDB.ai_rows() == 3 and not MonsterDB.ai_dodge()
		and one.posts == 1 and one.flank == 0 and Monster.post_count() == 12 and Monster.post_offset(9) == Vector2(1, 120) and Monster.post_offset(12) == Vector2(-1, -120),
		"AI CONFIG: written values are read - the global switches off, a 40 px row gap, three rows (twelve posts, the third one 120 px off the line), and a monster's own ai block overriding posts / flank for that monster  [%d errors]" % n1)
	_ai_tables()
	_check(MonsterDB.errors.is_empty() and defaults.call() and Monster.post_count() == 8, "AI CONFIG: a table without an ai block is back to the defaults - the previous table's values do not carry over")

	# 写坏了的: 每一处只报一条, 那一项用默认值 / 当没写, 别的不受影响
	var bad := [
		[5, {}, "the top-level ai block is not an object"],
		[{"foo": 1}, {}, "an unknown key in the top-level ai block"],
		[{"posts": "yes"}, {}, "posts is not true / false"],
		[{"flank": 1}, {}, "flank is not true / false"],
		[{"row_gap": 0}, {}, "row_gap 0"],
		[{"row_gap": -5.0}, {}, "a negative row_gap"],
		[{"row_gap": "56"}, {}, "row_gap written as text"],
		[{"row_gap": true}, {}, "row_gap written as true"],
		[{"rows": 0}, {}, "rows 0"],
		[{"rows": 2.5}, {}, "a fractional rows"],
		[{"rows": "2"}, {}, "rows written as text"],
		[{"dodge": "no"}, {}, "dodge is not true / false"],
		[{}, 5, "a monster's ai block is not an object"],
		[{}, {"posts": "no"}, "a monster's posts is not true / false"],
		[{}, {"flank": 0}, "a monster's flank is not true / false"],
		[{}, {"bar": true}, "an unknown key in a monster's ai block"],
	]
	var all_bad := true
	var notes: Array = []
	for c: Array in bad:
		var n: int = feed.call(c[0], c[1])
		var o := MonsterDB.monster("t_one")
		var ok := n == 1 and bool(defaults.call()) and o.posts == -1 and o.flank == -1
		all_bad = all_bad and ok
		if not ok:
			notes.append("%s: %d errors, posts %d flank %d" % [c[2], n, o.posts, o.flank])
	_check(all_bad, "AI CONFIG: each mistake reports exactly one line and falls back - the faulty item to its default, a monster's faulty switch to 'unset', everything else untouched (%d cases)  %s" % [bad.size(), str(notes)])
	var n2: int = feed.call({"posts": false, "row_gap": 0, "flank": true}, {"flank": true, "posts": "x"})
	one = MonsterDB.monster("t_one")
	_check(n2 == 2 and not MonsterDB.ai_posts() and MonsterDB.ai_flank() and MonsterDB.ai_row_gap() == 56.0 and one.posts == -1 and one.flank == 1,
		"AI CONFIG: one bad item does not take its good neighbours down with it - posts off and flank on are kept while row_gap 0 falls back to 56; the monster keeps flank on  [%d errors]" % n2)

	# 怎么查: 自己写了的管用, 没写的跟顶层的
	_ai_tables({"posts": false, "flank": false})
	var loner := MonsterDB.spawn("t_loner") as Monster
	var homebody := MonsterDB.spawn("t_homebody") as Monster
	var eager := MonsterDB.spawn("t_eager") as Monster
	var poster := MonsterDB.spawn("t_poster") as Monster
	var off := not loner.uses_posts() and not homebody.uses_posts() and not homebody.uses_flank() and not loner.uses_flank() and not poster.uses_posts() and not poster.uses_flank()
	_check(off and eager.uses_posts() and eager.uses_flank(),
		"AI CONFIG: with both global switches off a monster follows them unless its own ai block says otherwise - only T Eager (posts / flank: true written on the monster) takes posts and crosses over  [%s %s %s]" % [off, eager.uses_posts(), eager.uses_flank()])
	_ai_tables()
	_check(loner.uses_flank() and homebody.uses_posts() and poster.uses_posts() and poster.uses_flank() and not loner.uses_posts() and not homebody.uses_flank() and eager.uses_posts() and eager.uses_flank(),
		"AI CONFIG: with the global switches back on a monster's own 'false' still holds - T Loner never takes a post, T Homebody never crosses over, the rest do")
	for stale: Monster in [loner, homebody, eager, poster]:
		stale.free()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and defaults.call(), "AI CONFIG: the real monster table is back")

## 站位(任务 74): 第一个贴着人物的行, 后面的一只一个站位——两侧均衡(包抄 / 绕后)、先换排再沿着排过去、同排挑不挤的那一个、不占站位的不算人数、
## 自己不去另一侧的、站得下才占 / 让位 / 换位、站在排上出手 / 招窄的凑回去 / 招短的走近 / 只靠技能的、靠墙、没有空位、压上障碍、换了追的目标;
## 算人数的只有同一个场地里、追同一个目标、还没在消失的(还在路上的按它的站位算), 换了站位就按新站位来, 排数改少了超出范围的编号不算。
## 人物站在 (640, 464) = 场地纵深的正中(地面 336 ~ 592: 上下两排站位 520 / 408 / 576 / 352 都还在地面里)
func _test_ai_posts() -> void:
	var p := Vector2(640.0, 464.0)
	_ai_tables()
	var main := await _spawn_main()
	var player := _player(main)
	player.max_hp = 5000
	player.hp = 5000
	_ai_park(player, p)
	await _step(1)

	# ---- 只有一只在追: 占"人物的行", 照老样子走——纵深上凑到自己的招够得着(64)就不再挪, 横向走到站位的距离(150)
	var a := _ai_spawn(main, "t_poster", Vector2(1000.0, 564.0))
	var rested := await _ai_settled(a)
	var gap_a := a.global_position.y - p.y
	_check(rested and a._post == Monster.ON_ROW and absf(a.global_position.x - (p.x + 150.0)) <= 4.01 and gap_a > 60.0 and gap_a <= 64.0,
		"AI POSTS: the first monster to close in takes the target's line and walks the old way - it stops lining up in depth once its move reaches (about 64 px short of the line) and stops sideways at its standing distance of 150  [rested %s, post %d, dx %.1f, %.1f px off the line]" % [rested, a._post, a.global_position.x - p.x, gap_a])

	# ---- 第二只从同一侧来: 去人少的另一侧(包抄 / 绕后)。走法是先换到离人物的行 56 的那一排、再沿着这一排过去——从人物身边绕的时候不踩在人物的那一行上
	var b := _ai_spawn(main, "t_poster", Vector2(1050.0, 480.0))
	await _step(1)
	var post_b := b._post
	var start_x := b.global_position.x
	var last_x := start_x
	var last_y := b.global_position.y
	var leg_y := -1.0
	var only_y := true
	var only_x := true
	var crossed := false
	var faced := true
	for i in 320:
		await _step(1)
		var at := b.global_position
		if leg_y < 0.0:
			if at.x == start_x:
				only_y = only_y and at.y >= last_y - 0.001   # 换排: 只往下走(往 +56 的那一排), 横向一步不动
				faced = faced and b.facing == -1             # 横向一步没动的时候也朝着人物(人物在左边), 不掉头
			else:
				leg_y = last_y                               # 横向开始动的前一帧: 已经站在排上了
				only_x = absf(leg_y - (p.y + 56.0)) <= 2.01
		else:
			only_x = only_x and absf(at.y - leg_y) < 0.001 and at.x <= last_x + 0.001   # 沿着排: 纵深一步不动, 只往左
		crossed = crossed or (absf(at.x - p.x) < 4.01 and absf(at.y - p.y) > 54.0 and absf(at.y - p.y) < 58.0)
		last_x = at.x
		last_y = at.y
		if b.velocity == Vector2.ZERO:
			break
	_check(post_b == 3 and only_y and faced and only_x and crossed and leg_y > 0.0 and b.velocity == Vector2.ZERO and absf(b.global_position.x - (p.x - 150.0)) <= 2.01 and b.global_position.x < p.x
		and a.global_position.x > p.x and a._post == Monster.ON_ROW,
		"AI POSTS: the second one, arriving from the same side, goes round to the other side - first it steps down onto the row 56 px below the player's line (sideways not moved), then it runs along that row past the player (4 px either side of the player's x, 54 ~ 58 px off the line) and stops 150 px out on the left, facing the player all the while it steps down; the first one keeps the line on the right  [post %d, y-leg %s, facing %s, x-leg %s, crossed %s]" % [post_b, only_y, faced, only_x, crossed])

	# ---- 一只一只地来(都从右边来, 每一只等上一只站定了再放): 两侧人数保持均衡——右 1 左 1 之后回右边, 再左、再右;
	#      同一排的上 / 下两个挑离这一侧已经占着位的怪远的: 贴着人物行的那只(停在人物行下边 64)右边的头一个偏掉的站位站到上边(-56)去, 不跟它叠在一起;
	#      右边第一排满了才用第二排, 第二排也是挑远的那个
	var posts: Array = [a._post, b._post]
	var late: Array = []
	for at: Vector2 in [Vector2(1000.0, 480.0), Vector2(1060.0, 480.0), Vector2(1120.0, 480.0), Vector2(1180.0, 480.0)]:
		var m := _ai_spawn(main, "t_poster", at)
		await _step(1)
		posts.append(m._post)
		late.append(m)
		await _ai_settled(m)
	_check(posts == [Monster.ON_ROW, 3, 2, 4, 6, 7],
		"AI POSTS: coming one after another from the right the sides stay even - on-row right, left below, right above (far from the on-row one that stopped below the line), left above; the right side's last post on the first row lies within 8 px of where the on-row one stands, so it is crowded and the next one goes to the second row above instead (farther from the two standing there than the lower one); then - the left side being one short - the left side's second row, the lower one being as far from the two already standing there as the upper one and nearer to where it came from  [%s]" % str(posts))
	var at_rest := b.global_position
	var e: Monster = late[2]

	# ---- 站在排上出手: 左边那只站在离人物的行 56 的一排上, 招够得着(纵深 64、横向 192), 间隔到了就在排上出手——纵深上一步不挪
	b._cooldown = 0.0
	var swung := await _until(func() -> bool: return b.state == Entity.State.ATTACK, 4)
	_check(swung and absf(b.global_position.y - (p.y + 56.0)) <= 2.01 and absf(b.global_position.x - (p.x - 150.0)) <= 2.01 and b.facing == 1,
		"AI POSTS: from its post, 56 px off the player's line, a monster whose move reaches in depth swings right where it stands - sideways 150 out, not a step in depth, facing the player  [%s]" % swung)
	await _until(func() -> bool: return b.state != Entity.State.ATTACK, 40)

	# ---- 到过站位之后人物朝它走过来: 不往后退到站位上去(老规矩是站在原地等出手), 只管自己那一排
	var rest_x := b.global_position.x
	_ai_park(player, b.global_position + Vector2(100.0, -56.0))
	await _step(30)
	_check(b.velocity == Vector2.ZERO and absf(b.global_position.x - rest_x) < 0.01 and absf(b.global_position.y - (p.y + 56.0)) <= 2.01,
		"AI POSTS: once a melee monster has reached its post it holds its ground - the player walking up to 100 px away does not push it back out to the 150 px post while its moves cool  [x %.1f vs %.1f]" % [b.global_position.x, rest_x])
	_ai_park(player, p)
	await _step(2)

	# ---- 让出来: AI 关了 / 出了追击的范围就不占了; 回来重新占(还是它刚才那一个: 右边第二排上面)
	e.ai_enabled = false
	await _step(1)
	var r1 := e._post == Monster.NO_POST
	e.ai_enabled = true
	await _step(1)
	var r2 := e._post == 6
	e.aggro_range = 100.0
	e.global_position = _at(main, Vector2(p.x + 400.0, 480.0))
	await _step(1)
	var r3 := e._post == Monster.NO_POST
	e.aggro_range = 1152.0
	await _step(1)
	var r4 := e._post == 6
	_check(r1 and r2 and r3 and r4, "AI POSTS: a post is given up when the monster stops hunting - its AI switched off, or the player out of its aggro range - and taken again when it comes back  [%s %s %s %s]" % [r1, r2, r3, r4])

	# ---- 死了的让出来; 别的怪照旧占着自己那一个(不顶上去); 新来的占"人物的行"
	a.take_hit(player, Hitbox.new(player, _lethal_def()))
	var d1 := a.is_dead() and a._post == Monster.NO_POST and b._post == 3
	var g := _ai_spawn(main, "t_poster", Vector2(1050.0, 480.0))
	await _step(1)
	_check(d1 and g._post == Monster.ON_ROW, "AI POSTS: a killed monster gives its post up at once, the others keep theirs (nobody moves up to the freed line), and the next one to arrive takes the line  [%s, new post %d]" % [d1, g._post])
	await _drop(main)

	# ---- 关了包抄(顶层的 ai.flank = false): 都站自己来的这一侧, 这一侧满了才去另一侧。
	#      挑哪一排: 近的一排优先; 同排的上 / 下两个挑离这一侧已占位的怪远的; 一样远挑离自己近的
	_ai_tables({"flank": false})
	main = await _spawn_main()
	player = _player(main)
	player.max_hp = 5000
	player.hp = 5000
	_ai_park(player, p)
	await _step(1)
	var posts2: Array = []
	for at: Vector2 in [Vector2(1000.0, 564.0), Vector2(1050.0, 480.0), Vector2(1060.0, 540.0), Vector2(1070.0, 480.0), Vector2(1080.0, 540.0), Vector2(1090.0, 410.0)]:
		var m := _ai_spawn(main, "t_poster", at)
		await _step(1)
		posts2.append(m._post)
		await _ai_settled(m)
	_check(posts2 == [Monster.ON_ROW, 2, 6, 5, 1, 4],
		"AI POSTS: with flanking off nobody crosses over while their own side has room - all five stay on the right: above (far from the on-row one below the line); the post below on that row is within 8 px of the on-row one, so it is left for the second row above and below (the upper one farther from the two standing there); only then, nothing else being free on the right, that crowded one is taken; the sixth finds the right side full and only then goes left, taking the row nearer to where it stands  [%s]" % str(posts2))
	await _drop(main)

	# ---- 不占站位的怪(T Loner): 自己照老样子冲到人物的行上, 也不算进两侧的人数里;
	#      自己不去另一侧的(T Homebody): 顶层的包抄开着, 它那一侧人多了也照旧站自己这一侧
	_ai_tables()
	main = await _spawn_main()
	player = _player(main)
	player.max_hp = 5000
	player.hp = 5000
	_ai_park(player, p)
	await _step(1)
	var a3 := _ai_spawn(main, "t_poster", Vector2(1000.0, 564.0))
	await _ai_settled(a3)
	var b3 := _ai_spawn(main, "t_poster", Vector2(1050.0, 480.0))
	await _ai_settled(b3)
	var loner := _ai_spawn(main, "t_loner", Vector2(1050.0, 470.0))
	await _step(1)
	var l0 := loner._post == Monster.NO_POST
	var c3 := _ai_spawn(main, "t_poster", Vector2(1050.0, 480.0))
	await _step(1)
	var home := _ai_spawn(main, "t_homebody", Vector2(1050.0, 540.0))
	await _step(1)
	var settled_l := await _ai_settled(loner)
	_check(l0 and settled_l and loner._post == Monster.NO_POST and absf(loner.global_position.x - (p.x + 150.0)) <= 4.01 and absf(loner.global_position.y - 470.0) < 0.01,
		"AI POSTS: a monster written with ai.posts false never takes a post and walks the old way - straight to its standing distance on the row it was already able to hit from  [%s]" % l0)
	_check(c3._post == 2 and home._post == 6,
		"AI POSTS: the postless monster does not count towards either side - the right still has one, so the next one from the right stays there (above, away from the on-row one); and a monster written with ai.flank false stays on its own side even though that side now has the more - it takes the right side's second row above, the first-row post below being crowded against the on-row one  [%d %d]" % [c3._post, home._post])
	await _drop(main)

	# ---- 站得下才占: 人物站在贴着地面下沿的地方, 人物行下面的两排出了地面——右边只剩上面的两排, 离自己近的那一排出了地面就不算;
	#      站的地方后来出了地面就换一个站得下的空位; "人物的行"空出来了就换到它上面去
	_ai_tables()
	main = await _spawn_main()
	player = _player(main)
	player.max_hp = 5000
	player.hp = 5000
	var ground: Rect2 = _room(main).arena.ground_rect()
	var low := Vector2(640.0, ground.end.y - 10.0)
	_ai_park(player, low)
	await _step(1)
	var a4 := _ai_spawn(main, "t_poster", Vector2(1000.0, 540.0))
	await _step(1)
	var h := _ai_spawn(main, "t_homebody", Vector2(1050.0, low.y + 4.0))
	await _step(1)
	var s1 := a4._post == Monster.ON_ROW and h._post == 6
	_ai_park(player, Vector2(640.0, ground.position.y + 4.0))
	await _step(1)
	var s2 := h._post == 5
	a4.ai_enabled = false
	_ai_park(player, low)
	await _step(1)
	var s3 := h._post == Monster.ON_ROW
	_check(s1 and s2 and s3, "AI POSTS: only posts that are still on the ground are taken - the player by the bottom edge leaves the two rows below off the ground; the on-row monster stands 42 px above the line, so the first row above is too crowded (14 px) and the next one takes the second row above, the only post left that fits; when the player walks to the top edge and its post leaves the ground it swaps for the second row below (the first row below is where the on-row one, still down there, will stop: 8 px off); once the line itself is free it takes that  [%s %s %s]" % [s1, s2, s3])
	await _drop(main)

	# ---- 招窄的(T Narrow: 纵深只有 +-4, 加受击圆 32 = 36): 站在排上(56)够不着人物, 凑回人物的行上才出手, 出完手退回自己那一排等着
	#      招短的(T Short: 横向只有 50, 加受击圆 32 = 82): 站在排上纵深够得着、横向够不着, 沿着自己的排走近才出手
	_ai_tables()
	main = await _spawn_main()
	player = _player(main)
	player.max_hp = 5000
	player.hp = 5000
	_ai_park(player, p)
	await _step(1)
	var a5 := _ai_spawn(main, "t_poster", Vector2(1000.0, 564.0))
	await _ai_settled(a5)
	var n := _ai_spawn(main, "t_narrow", Vector2(1050.0, 480.0))
	var settled_n := await _ai_settled(n)
	var n0 := n.global_position
	n._cooldown = 0.0
	n._cooldown = 0.0
	var closed := await _until(func() -> bool: return n.state == Entity.State.ATTACK, 20)
	var gap_n := n.global_position.y - p.y
	# 出手的那一刻差 36(4 + 受击圆 32, 刚刚碰上); 出招的头一帧还带着走路的速度(Entity._tick_attack 下一帧才把它清掉), 所以拍到的时候又近了一步(4 像素)
	_check(settled_n and n._post == 3 and closed and gap_n >= 32.0 - 0.01 and gap_n <= 36.0 + 0.01 and absf(n.global_position.x - n0.x) < 0.001,
		"AI POSTS: a move only 36 px deep cannot reach from a post 56 px off the line - the monster steps back towards the line (in depth only) and swings the moment it is within reach, 36 px short of the line  [settled %s, %.1f px off]" % [settled_n, gap_n])
	await _until(func() -> bool: return n.state != Entity.State.ATTACK, 40)
	var back := await _until(func() -> bool: return absf(n.global_position.y - (p.y + 56.0)) <= 2.01, 20)
	_check(back and n.state != Entity.State.ATTACK and absf(n.global_position.x - n0.x) < 0.001,
		"AI POSTS: after the swing it steps back out to its own row while its moves cool - back to 56 px off the line  [%s]" % back)
	var s := _ai_spawn(main, "t_short", Vector2(1050.0, 540.0))
	var settled_s := await _ai_settled(s)
	var s0 := s.global_position
	s._cooldown = 0.0
	var swung_s := await _until(func() -> bool: return s.state == Entity.State.ATTACK, 30)
	_check(settled_s and s._post == 2 and swung_s and s.global_position.y == s0.y and p.x + 66.0 - 0.01 < s.global_position.x and s.global_position.x <= p.x + 70.0 + 0.01,
		"AI POSTS: a move only 82 px long cannot reach from a post 150 px out - the monster closes in along its own row (in depth not a step) and swings once the corner of its range touches the player's hurt circle, 70 px out (the 56 px depth offset costs part of the 82)  [settled %s, dx %.1f, y %.1f vs %.1f]" % [settled_s, s.global_position.x - p.x, s.global_position.y, s0.y])
	await _drop(main)

	# ---- 只靠技能打的、招又窄的(T Sniper: 没有普攻, 只有纵深 +-4 的一招): 站在排上够不着人物; 两次出手的间隔到了、技能的冷却也好了才凑回人物的行上,
	#      出完这一招(技能的冷却走起来了)又退回自己那一排
	_ai_tables()
	main = await _spawn_main()
	player = _player(main)
	player.max_hp = 5000
	player.hp = 5000
	_ai_park(player, p)
	await _step(1)
	var a9 := _ai_spawn(main, "t_poster", Vector2(1000.0, 564.0))
	await _ai_settled(a9)
	var k := _ai_spawn(main, "t_sniper", Vector2(1050.0, 480.0))
	var settled_k := await _ai_settled(k)
	k._cooldown = 0.0               # 间隔到了, 技能还在冷却: 还是不凑
	k._skill_cooldowns[0] = 3.0
	await _step(30)
	var held := k.velocity == Vector2.ZERO and absf(k.global_position.y - (p.y + 56.0)) <= 2.01 and k.state != Entity.State.ATTACK
	k._skill_cooldowns[0] = 0.0
	var poked := await _until(func() -> bool: return k.state == Entity.State.ATTACK, 20)
	var gap_k := k.global_position.y - p.y
	await _until(func() -> bool: return k.state != Entity.State.ATTACK, 90)
	var back_k := await _until(func() -> bool: return absf(k.global_position.y - (p.y + 56.0)) <= 2.01, 30)
	_check(settled_k and k._post == 3 and held and poked and gap_k >= 32.0 - 0.01 and gap_k <= 36.0 + 0.01 and back_k and k._skill_cooldowns[0] > 0.0,
		"AI POSTS: a monster with no basic attack and one narrow skill waits on its row while the skill cools even with the between-attacks interval over, steps back towards the line once the skill is ready, casts it from within reach and returns to its row while the skill cools again  [settled %s, post %d, held %s, poked %s, %.1f px off, back %s]" % [settled_k, k._post, held, poked, gap_k, back_k])
	await _drop(main)

	# ---- 别的场地里的不算人数(隔壁房间里的怪隔着墙也追着人物, 可它不在这块场地上): 这边新来的只看同一个场地里的
	_ai_tables()
	main = await _spawn_main()
	player = _player(main)
	player.max_hp = 5000
	player.hp = 5000
	_ai_park(player, p)
	await _step(1)
	var a10 := _ai_spawn(main, "t_poster", Vector2(1000.0, 564.0))
	await _ai_settled(a10)
	var away := _ai_spawn(main, "t_homebody", Vector2(1052.0, 482.0))   # 落点和站位点的差不是一步(4 像素)的整数倍: 最后差 1 ~ 3 像素, 离站位点不到 2 像素就算走到了, 不该在点位旁边一来一回地蹭
	var settled_away := await _ai_settled(away)
	away.set_physics_process(false)   # 定住它: 不走了, 站位还在身上
	var home_arena = away.arena
	away.arena = null                 # 只在下一个物理帧里当成"别的场地里的"
	var c4 := _ai_spawn(main, "t_homebody", Vector2(1062.0, 482.0))
	await _step(1)
	var took := c4._post
	var drawn_here: Array = main.get_node("DebugOverlay").post_marks()
	away.arena = home_arena
	_check(settled_away and away._post == 2 and absf(away.global_position.x - (p.x + 150.0)) <= 2.01 and absf(away.global_position.y - (p.y - 56.0)) <= 2.01 and took == 2
		and drawn_here.size() == 1 and drawn_here[0][0] == c4,
		"AI POSTS: a rival counted towards the two sides must be in the same arena - the monster holding the post above on the right is taken for one from another arena for a frame, so the next arrival from the right is given that very post instead of the one below; nor is a monster outside the arena drawn a mark. Meanwhile the first one, dropped 2 px off the grid, walks up to its post and stands still within 2 px of it  [settled %s, at %s vs %s, held %d, taken %d, marks %d]" % [settled_away, away.global_position, Vector2(p.x + 150.0, p.y - 56.0), away._post, took, drawn_here.size()])
	await _drop(main)

	# ---- 还在路上的按它的站位算纵深, 不按它此刻站的地方: 右边上头第二排(站位的纵深 -112)已经有一只, 人却还在下面(+80)没换上去;
	#      这时右边又来一只, 第一排的上 / 下两个空位里挑离那只的站位远的 = 下面那个(按它此刻站的地方算就是上面那个近了)
	_ai_tables()
	main = await _spawn_main()
	player = _player(main)
	player.max_hp = 5000
	player.hp = 5000
	_ai_park(player, p)
	await _step(1)
	var a11 := _ai_spawn(main, "t_poster", Vector2(1000.0, 434.0))   # 贴着人物的行, 停在人物的行上面 30(纵横都够得着, 不再挪)
	await _ai_settled(a11)
	var enroute := _ai_spawn(main, "t_homebody", Vector2(1050.0, 544.0))
	enroute.set_physics_process(false)   # 定住它, 站位直接给它写上: 它还没换到那一排
	enroute._post = 6
	enroute._post_foe = player
	var c5 := _ai_spawn(main, "t_homebody", Vector2(1060.0, 480.0))
	await _step(1)
	_check(a11._post == Monster.ON_ROW and absf(a11.global_position.y - 434.0) < 0.01 and c5._post == 1,
		"AI POSTS: a rival still on its way to its post is judged by where that post is, not by where it stands - with one holding the second row above (its monster still 80 px below the line) and the on-row one 30 px above it, the next arrival from the right takes the post below, the one far from both  [on row %d at %.1f, taken %d]" % [a11._post, a11.global_position.y - p.y, c5._post])
	await _drop(main)

	# ---- 换了站位就按新站位来: 第二只到过自己的站位(左边、人物的行下面那一排、离人物 150), 人物朝它走到 100 它不退;
	#      人物再往下走到贴着地面的下沿——它那个站位出了地面, 换成左边上面那一排, 新的站位点离人物 150, 它退回 150 去(到过的是老站位)
	_ai_tables()
	main = await _spawn_main()
	player = _player(main)
	player.max_hp = 5000
	player.hp = 5000
	_ai_park(player, p)
	await _step(1)
	var a12 := _ai_spawn(main, "t_poster", Vector2(1000.0, 564.0))
	await _ai_settled(a12)
	var b6 := _ai_spawn(main, "t_poster", Vector2(1050.0, 480.0))
	await _ai_settled(b6)
	_ai_park(player, Vector2(590.0, 464.0))   # 离它 100(它站在 490)
	await _step(30)
	var held6 := b6.velocity == Vector2.ZERO and absf(b6.global_position.x - 490.0) < 0.01
	_ai_park(player, Vector2(590.0, 540.0))
	var swapped6 := await _until(func() -> bool: return b6._post == 4, 6)
	var settled6 := await _ai_settled(b6)
	_check(held6 and swapped6 and settled6 and absf(b6.global_position.x - 440.0) <= 2.01 and absf(b6.global_position.y - 484.0) <= 2.01,
		"AI POSTS: reaching a post counts for that post only - the monster holds its ground when the player walks up to 100 px, but once its post leaves the ground and it is given the one above the line (150 px out again) it backs away from the player to that new post  [held %s, post %d, at %s vs %s]" % [held6, b6._post, b6.global_position, Vector2(440.0, 484.0)])
	await _drop(main)

	# ---- 排数改少了(测试里换了一份表; 游戏里配置不会中途变): 手里的站位编号已经超出范围的怪不算进人数里(不然下标出界), 新来的照旧找空位
	_ai_tables({"flank": false})
	main = await _spawn_main()
	player = _player(main)
	player.max_hp = 5000
	player.hp = 5000
	_ai_park(player, p)
	await _step(1)
	var old: Array = []
	for at: Vector2 in [Vector2(1000.0, 564.0), Vector2(1050.0, 480.0), Vector2(1060.0, 540.0), Vector2(1070.0, 480.0), Vector2(1080.0, 540.0)]:
		var m := _ai_spawn(main, "t_homebody", at)
		await _step(1)
		old.append(m)
	var old_posts: Array = []
	for m: Monster in old:
		old_posts.append(m._post)
	_ai_tables({"rows": 1, "flank": false})   # 偏掉的站位从 8 个变成 4 个: 站着 5 / 6 的那两只超出了范围
	var stale := Monster.post_count() == 4 and old_posts == [Monster.ON_ROW, 2, 6, 5, 1]
	var late2 := _ai_spawn(main, "t_homebody", Vector2(1090.0, 480.0))
	await _step(1)
	_check(stale and late2._post == 3,
		"AI POSTS: a monster whose post number lies beyond the post range is left alone and left out of the count - the next arrival is placed as usual: its own side is full, so it crosses over to the lower post on the other side  [%s %s, post %d]" % [stale, str(old_posts), late2._post])
	await _drop(main)

	# ---- 靠墙: 人物站在贴着右墙的地方, 右边那个站位的横向(人物 + 150)出了地面——走到墙边就算走到了(被场地的边夹住了), 在墙边的排上照旧出手
	_ai_tables()
	main = await _spawn_main()
	player = _player(main)
	player.max_hp = 5000
	player.hp = 5000
	var wall := Vector2(_room(main).arena.ground_rect().end.x - 40.0, p.y)
	_ai_park(player, wall)
	await _step(1)
	var a6 := _ai_spawn(main, "t_poster", Vector2(wall.x - 300.0, 500.0))
	await _ai_settled(a6)
	var w := _ai_spawn(main, "t_homebody", Vector2(wall.x + 5.0, 540.0))
	await _step(1)
	var post_w := w._post
	var settled_w := await _ai_settled(w, 120)
	# 贴到墙边了: 再往前 200 也走不出 60(包围盒一帧宽一帧窄, 能走的余地在一个包络盒的宽度之内; 走到头是 0 ~ 19)
	var room_left := w._clamp_x(w.global_position.x + 200.0, w.global_position.y) - w.global_position.x
	var pinned := room_left >= 0.0 and room_left < 60.0
	var row_w := absf(w.global_position.y - (wall.y + 56.0)) <= 2.01
	var wall_x := w.global_position.x
	w._cooldown = 0.0
	var hit_wall := await _until(func() -> bool: return w.state == Entity.State.ATTACK, 4)
	_check(post_w == 1 and settled_w and pinned and row_w and w.post_spot(player).x > _room(main).arena.ground_rect().end.x and hit_wall and absf(w.global_position.x - wall_x) < 0.01,
		"AI POSTS: a post that lies beyond the room's side wall is not given up - the monster walks up to the wall, which pins it (that counts as arrived sideways), gets onto its row 56 below the line and, once its moves are ready, swings from there  [post %d, spot x %.1f, x %.1f, y %.1f]" % [post_w, w.post_spot(player).x, wall_x, w.global_position.y])
	await _drop(main)

	# ---- 没有空位了(顶层的 ai.rows = 1: 偏掉的站位一共 4 个): 后来的不占站位, 照老样子冲到人物的行上
	_ai_tables({"rows": 1})
	main = await _spawn_main()
	player = _player(main)
	player.max_hp = 5000
	player.hp = 5000
	_ai_park(player, p)
	await _step(1)
	var few := Monster.post_count() == 4
	var fews: Array = []
	for at: Vector2 in [Vector2(1000.0, 564.0), Vector2(1050.0, 480.0), Vector2(1000.0, 480.0), Vector2(1060.0, 480.0), Vector2(1120.0, 480.0), Vector2(1180.0, 480.0)]:
		var m := _ai_spawn(main, "t_poster", at)
		await _step(1)
		fews.append(m)
	var taken := {}
	for m: Monster in fews:
		if m._post != Monster.NO_POST:
			taken[m._post] = true
	var last: Monster = fews[5]
	var settled_last := await _ai_settled(last)
	var posts_few: Array = []
	for m: Monster in fews:
		posts_few.append(m._post)
	_check(few and taken.size() == 5 and posts_few == [Monster.ON_ROW, 3, 2, 4, 1, Monster.NO_POST] and settled_last and absf(last.global_position.x - (p.x + 150.0)) <= 4.01
		and absf(last.global_position.y - 480.0) < 0.01,
		"AI POSTS: with a single row there are four offset posts for the line and the next four monsters (the fifth one gets the last free post, above on the right); the sixth finds none and charges the old way - straight to its standing distance on the row it could already hit from  [%s]" % str(posts_few))
	await _drop(main)

	# ---- 压上障碍的不占: 站位的地方被地形占着就跳过它; 站着的地方后来被障碍压上了就换一个
	_ai_tables()
	main = await _spawn_main()
	player = _player(main)
	player.max_hp = 5000
	player.hp = 5000
	_ai_park(player, p)
	await _step(1)
	var a8 := _ai_spawn(main, "t_poster", Vector2(788.0, 528.0))   # 已经站在它该站的地方: 不动
	var block := Obstacle.new()
	block.size = Vector2(120, 70)
	block.position = Vector2(730.0, 488.0)   # 右边下头那一排的站位 (790, 520) 在它里面
	_room(main).world.add_child(block)
	var h8 := _ai_spawn(main, "t_homebody", Vector2(1050.0, 480.0))
	await _step(1)
	var o1 := a8._post == Monster.ON_ROW and h8._post == 2
	var settled_h := await _ai_settled(h8)
	var block2 := Obstacle.new()
	block2.size = Vector2(120, 64)
	block2.position = Vector2(730.0, 376.0)   # 它现在站的 (790, 408) 被压上了
	_room(main).world.add_child(block2)
	await _step(1)
	var o2 := h8._post == 6
	_check(o1 and settled_h and o2, "AI POSTS: a post lying on an obstacle is skipped - the monster takes the row above instead of the one below that is blocked; when an obstacle later appears on the post it stands on it swaps for a free one that fits  [%s %s, post %d]" % [o1, settled_h, h8._post])
	await _drop(main)

	# ---- 换了追的目标(人物的召唤物找的是最近的敌人): 原来的站位是对着旧的目标的, 让出来对着新的重新占; 没有要打的就不占了
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	main = await _spawn_main()
	player = _player(main)
	_ai_park(player, p)
	var m1 := _spawn_monster(main, "slime", Vector2(800.0, 520.0))
	var m2 := _spawn_monster(main, "slime", Vector2(400.0, 520.0))
	var m3 := _spawn_monster(main, "slime", Vector2(300.0, 520.0))
	for m: Monster in [m1, m2, m3]:
		m.max_hp = 5000
		m.hp = 5000
	var clone: Summon = Summon.call_(_room(main).world, _room(main).arena, player, SkillDB.attack(SkillDB.skill("phantom_double"), 1))
	await _step(1)
	var q1 := clone != null and clone._post == Monster.ON_ROW and clone._post_foe == m2
	# 正在消失的不算人数: 第二只(绕到另一侧)到时间了, 还在淡出(0.3 秒)、站位还挂在身上, 第三只照旧拿得到它那一个站位
	var twin: Summon = Summon.call_(_room(main).world, _room(main).arena, player, SkillDB.attack(SkillDB.skill("phantom_double"), 1))
	var twin_at := twin.global_position
	await _step(1)
	var twin_post := twin._post
	twin.expire()
	var third: Summon = Summon.call_(_room(main).world, _room(main).arena, player, SkillDB.attack(SkillDB.skill("phantom_double"), 1))
	third.global_position = twin_at
	await _step(1)
	var q0 := twin_post > Monster.ON_ROW and twin.is_gone() and twin._post == twin_post and third._post_foe == twin._post_foe and third._post == twin_post
	# 追的不是同一个目标的不算人数: 又来一只召唤物, 落在 m1 旁边——它追的是 m1(前几只追的是 m2), m1 这边还没有人占"目标的行", 它就占它
	var fourth: Summon = Summon.call_(_room(main).world, _room(main).arena, player, SkillDB.attack(SkillDB.skill("phantom_double"), 1))
	fourth.global_position = m1.global_position + Vector2(-20.0, -56.0)
	await _step(1)
	var q4 := fourth._post_foe == m1 and fourth._post == Monster.ON_ROW
	m2.take_hit(player, Hitbox.new(player, _lethal_def()))
	var retargeted := await _until(func() -> bool: return clone._post_foe == m3, 90)   # 它多半正出着招(出招时不走行为函数), 等它出完
	var q2 := retargeted and clone._post == Monster.ON_ROW
	m3.take_hit(player, Hitbox.new(player, _lethal_def()))
	m1.take_hit(player, Hitbox.new(player, _lethal_def()))
	var dropped := await _until(func() -> bool: return clone._post == Monster.NO_POST, 90)
	var q3 := dropped
	_check(q1 and q2 and q3, "AI POSTS: a summoned monster's post belongs to the enemy it hunts - taken against the nearest one, taken anew against the next one when that dies (the old post is dropped first), given up when there is nothing left to fight  [%s %s %s]" % [q1, q2, q3])
	_check(q0, "AI POSTS: a monster that is on its way out (a summon past its time, still fading) does not hold others off its post - the next summon landing where the fading one did is given the same post  [post %d, gone %s, third %d]" % [twin_post, twin.is_gone() if is_instance_valid(twin) else false, third._post if is_instance_valid(third) else -99])
	_check(q4, "AI POSTS: rivals are only those hunting the same target - a summon landing next to another enemy, one no summon hunts yet, is given that enemy's line although other summons hold the line and a post against a different one  [%s, post %d]" % [q4, fourth._post if is_instance_valid(fourth) else -99])
	await _drop(main)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "AI POSTS: the real monster table is back")

## 远程怪斜着退(任务 74): 被逼得太近(不到 keep_distance 的 6 成)横向 + 纵深一起让, 往场地里纵深空得多的一边让, 一段退让里方向不变;
## 贴到地面的边了只横向退, 横向也退不了(被逼到角上)就顺着边往另一头让; 退开了凑回人物的行上站着; 关了(ai.dodge = false)只横向退;
## 站在偏掉的站位上的远程怪照样斜着退, 人物停在 6 成 ~ 1 倍之间它先横向退够、再回自己那一排; 人物只在横向上贴着追时纵深只让到自己的招够得着为止
func _test_ai_retreat() -> void:
	var p := Vector2(640.0, 464.0)
	_ai_tables()
	var main := await _spawn_main()
	var player := _player(main)
	player.max_hp = 5000
	player.hp = 5000
	var ground: Rect2 = _room(main).arena.ground_rect()
	var mid := (ground.position.y + ground.end.y) * 0.5   # 464
	_ai_park(player, p)
	await _step(1)

	# ---- 往哪边让: 在场地上半边的往下让, 下半边的往上让, 正中往下; 退的速度是斜 45 度(横 / 纵深各 240 x 0.707), 退着也朝着人物
	var diag := func(v: Vector2, way: float) -> bool:
		return v.x > 0.0 and absf(absf(v.x) - absf(v.y)) < 0.01 and signf(v.y) == way and absf(v.length() - 240.0) < 0.5
	var seen: Array = []
	for y: float in [mid - 100.0, mid + 100.0, mid]:
		var r := _ai_spawn(main, "t_ranger", Vector2(800.0, y))
		r._skill_cooldowns[0] = 99.0
		_ai_park(player, Vector2(700.0, y))   # 离它 100: 不到 300 的 6 成(180)
		await _step(1)
		seen.append([r.velocity, r.facing, r.state, r._post])
		r.queue_free()
		await _step(1)
	var s0: Array = seen[0]
	var s1: Array = seen[1]
	var s2: Array = seen[2]
	_check(diag.call(s0[0], 1.0) and diag.call(s1[0], -1.0) and diag.call(s2[0], 1.0) and s0[1] == -1 and s0[2] == Entity.State.MOVE and s0[3] == Monster.ON_ROW,
		"AI RETREAT: a ranged monster crowded to under 60%% of its keep_distance backs off diagonally, sideways and in depth at once at its full speed, towards the side of the room that has more room in depth - down from the upper half, up from the lower half, down from the middle - and keeps facing the player  [%s / %s / %s]" % [s0[0], s1[0], s2[0]])

	# ---- 一段退让里方向不变: 从上半边退开(往下让)的, 越过场地的正中以后还是往下让, 不折回去
	var r := _ai_spawn(main, "t_ranger", Vector2(800.0, mid - 100.0))
	r._skill_cooldowns[0] = 99.0
	var steady := true
	for i in 50:
		_ai_park(player, r.global_position + Vector2(-100.0, 0.0))   # 人物一路贴着它: 一直在"太近"里
		await _step(1)
		steady = steady and r.velocity.y > 0.0 and r.velocity.x > 0.0
	_check(steady and r.global_position.y > mid, "AI RETREAT: the side it gives ground to is picked when the retreat starts and kept - it keeps giving ground downwards past the middle of the room instead of turning back  [%s, y %.1f vs mid %.1f]" % [steady, r.global_position.y, mid])
	r.queue_free()
	await _step(1)

	# ---- 贴到地面的下沿了: 纵深让不了, 只横向退(贴着边退); 横向也退不了(右边是墙, 被逼到角上): 顺着边往上让
	var r2 := _ai_spawn(main, "t_ranger", Vector2(700.0, mid - 100.0))
	r2._skill_cooldowns[0] = 99.0
	var saw := [false, false, false]   # 斜着退 / 贴着下沿只横向退 / 贴着右墙往上让
	var in_order := true
	var last_phase := -1
	var corner_y := -1.0     # 进角落那一刻的纵深; 之后 20 帧里往上走了多少
	var corner_frames := 0
	var climbed := 0.0
	var wall_y := -1.0       # 头一回被右墙挡住那一刻的纵深; 之后 24 帧里往上走了多少
	var wall_frames := 0
	var climbed_early := 0.0
	var last_x := r2.global_position.x
	for i in 200:
		_ai_park(player, r2.global_position + Vector2(-100.0, 0.0))
		await _step(1)
		var v := r2.velocity
		var phase := -1
		if v.y > 1.0:
			phase = 0
		elif absf(v.y) < 0.01 and v.x > 1.0 and r2.global_position.y >= ground.end.y - 1.0:
			phase = 1
		elif v.y < -1.0 and Monster._pinned(r2.global_position.x, r2._clamp_x(r2.global_position.x + 1.0, r2.global_position.y)):
			phase = 2
		if phase >= 0:
			in_order = in_order and phase >= last_phase
			last_phase = phase
			saw[phase] = true
		if phase == 2 and corner_y < 0.0:
			corner_y = r2.global_position.y
		elif corner_y >= 0.0 and corner_frames < 20:
			corner_frames += 1
			climbed = corner_y - r2.global_position.y
		if wall_y < 0.0 and r2.velocity.x > 1.0 and r2.global_position.x - last_x < 3.0 and r2.global_position.x > ground.end.x - 80.0:
			wall_y = r2.global_position.y   # 还在往右使劲、横向却走不动了(被右墙挡住; 包围盒一帧宽一帧窄, 哪一帧挡住的都算)
		elif wall_y >= 0.0 and wall_frames < 24:
			wall_frames += 1
			climbed_early = wall_y - r2.global_position.y
		last_x = r2.global_position.x
	_check(saw[0] and saw[1] and saw[2] and in_order, "AI RETREAT: crowded all the way it backs off diagonally to the bottom edge, then straight along that edge (no longer any depth to give), and once the side wall stops it too it slips back up along the wall - the only way still open  [%s]" % str(saw))

	# ---- 进了角落就顺着墙一直走(不在原地一步上一笔下地抖); 退完了(人物退开 240)它站着不动; 人物再逼上来是一段新的退让——
	#      重新挑方向(它已经在场地的上半边了: 往下让), 不接着顺着刚才那条墙往上走
	_ai_park(player, r2.global_position + Vector2(-240.0, 0.0))
	var calm := true
	for i in 20:
		await _step(1)
		calm = calm and r2.velocity == Vector2.ZERO
	for i in 4:
		_ai_park(player, r2.global_position + Vector2(-100.0, 0.0))
		await _step(1)
	var again := r2.velocity.x > 1.0 and r2.velocity.y > 1.0 and r2.global_position.y < mid
	_check(climbed >= 40.0 and wall_frames == 24 and climbed_early >= 8.0 and calm and again, "AI RETREAT: once in the corner it keeps slipping along the wall - it is already 8 px higher up within 24 frames of first being stopped by the wall (no standing still there first) and 20 frames on it at least 40 px, not jittering on the spot; with the player backing off 240 it stands still, and the next time the player crowds it, it is a fresh retreat: the side is picked anew (down now, being in the upper half) instead of carrying on up the wall  [early %.1f, climbed %.1f, calm %s, again %s, velocity %s]" % [climbed_early, climbed, calm, again, r2.velocity])
	await _drop(main)

	# ---- 关了(顶层的 ai.dodge = false): 老的样子, 只横向退
	_ai_tables({"dodge": false})
	main = await _spawn_main()
	player = _player(main)
	_ai_park(player, Vector2(700.0, mid - 100.0))
	await _step(1)
	var r3 := _ai_spawn(main, "t_ranger", Vector2(800.0, mid - 100.0))
	r3._skill_cooldowns[0] = 99.0
	var straight := true
	for i in 5:
		await _step(1)
		straight = straight and r3.velocity.x > 1.0 and r3.velocity.y == 0.0
	_check(straight and r3.facing == -1, "AI RETREAT: with ai.dodge off a crowded ranged monster backs straight off sideways, the way it used to  [%s]" % straight)
	await _drop(main)

	# ---- 退开了(人物停在 6 成 ~ 1 倍之间): 不再退, 纵深上凑回够得着人物的行(离人物的行 64 以内)就站着
	_ai_tables()
	main = await _spawn_main()
	player = _player(main)
	_ai_park(player, p)
	await _step(1)
	var r4 := _ai_spawn(main, "t_ranger", Vector2(800.0, mid - 100.0))
	r4._skill_cooldowns[0] = 99.0
	for i in 30:
		_ai_park(player, r4.global_position + Vector2(-100.0, 0.0))
		await _step(1)
	var dodged := r4.global_position.y - (mid - 100.0)
	_ai_park(player, Vector2(r4.global_position.x - 240.0, mid - 100.0))   # 人物回到原来那一行, 离它 240
	var x4 := r4.global_position.x
	var settled4 := await _ai_settled(r4, 60)
	var gap4 := r4.global_position.y - player.global_position.y
	_check(dodged > 80.0 and settled4 and r4.velocity == Vector2.ZERO and gap4 > 60.0 and gap4 <= 64.0 and absf(r4.global_position.x - x4) < 0.01,
		"AI RETREAT: with the player stopping 240 px off (between 60%% and 100%% of keep_distance) the retreat is over - the monster, now %.1f px below the player's row after dodging, walks back in depth only until its shot reaches again (64 px) and stands  [dodged %.1f, %.1f px off]" % [dodged, dodged, gap4])
	await _drop(main)

	# ---- 人物只在横向上贴着追(一直在原来那一行上): 纵深只让到自己的招还够得着人物为止(离人物的行 64 以内), 之后只横向退——
	#      不让出了够得着的范围就停、凑回来又退, 在纵深上一下一下地抖; 人物退开 240 它凑回够得着的地方站着
	_ai_tables()
	main = await _spawn_main()
	player = _player(main)
	_ai_park(player, p)
	await _step(1)
	var r6 := _ai_spawn(main, "t_ranger", Vector2(p.x + 300.0, p.y))
	r6._skill_cooldowns[0] = 99.0
	await _ai_settled(r6)
	var diag_frames := 0
	var side_frames := 0
	var relapse := false
	for i in 60:
		_ai_park(player, Vector2(r6.global_position.x - 100.0, p.y))   # 人物贴在它左边 100, 一直在原来那一行上
		await _step(1)
		if absf(r6.velocity.y) < 0.01:
			side_frames += 1
		else:
			diag_frames += 1
			relapse = relapse or side_frames > 0
	var gap6 := r6.global_position.y - p.y
	var side_only := side_frames > 20 and r6.velocity.y == 0.0 and r6.velocity.x > 1.0
	_ai_park(player, Vector2(r6.global_position.x - 240.0, p.y))
	var settled6b := await _ai_settled(r6, 60)
	var gap6b := r6.global_position.y - p.y
	_check(diag_frames >= 21 and diag_frames <= 25 and side_only and not relapse and gap6 > 60.0 and gap6 <= 66.0 and settled6b and gap6b > 60.0 and gap6b <= 64.0,
		"AI RETREAT: with the player crowding it in x only (staying on the row it started from) the ranged monster gives ground in depth no further than its shot reaches - about 23 diagonal frames, 65 px off the player's row - and then backs off sideways alone for as long as the player keeps within 60%%, never jittering in depth; once the player stops 240 short it steps back within reach and stands  [diag %d, sideways only %s, relapse %s, %.1f px off, then %.1f]" % [diag_frames, side_only, relapse, gap6, gap6b])
	await _drop(main)

	# ---- 站在偏掉的站位上的远程怪(第二只: 人物的行下面 56 那一排、离人物 300): 人物逼近了照样斜着退;
	#      人物停在 6 成 ~ 1 倍之间(和它同一行): 先横向退回 300(只走横向), 退够了再回自己那一排
	_ai_tables()
	main = await _spawn_main()
	player = _player(main)
	player.max_hp = 5000
	player.hp = 5000
	_ai_park(player, p)
	await _step(1)
	var a := _ai_spawn(main, "t_poster", Vector2(1000.0, 564.0))
	await _ai_settled(a)
	var r5 := _ai_spawn(main, "t_ranger", Vector2(300.0, 464.0))
	await _step(1)
	var post5 := r5._post
	r5._skill_cooldowns[0] = 99.0
	var settled5 := await _ai_settled(r5, 120)
	var at5 := r5.global_position
	_ai_park(player, at5 + Vector2(100.0, -56.0))
	await _step(1)
	var v5 := r5.velocity
	_check(post5 == 3 and settled5 and absf(at5.x - (p.x - 300.0)) <= 2.01 and absf(at5.y - (p.y + 56.0)) <= 2.01 and v5.x < -1.0 and absf(v5.y) > 1.0,
		"AI RETREAT: a ranged monster on an offset post (300 out on the left, one row below the line) backs off diagonally too when the player comes within 60%%  [post %d, at %s, velocity %s]" % [post5, at5, v5])
	_ai_park(player, r5.global_position + Vector2(240.0, 0.0))
	await _step(1)
	var straight5 := r5.velocity.y == 0.0 and r5.velocity.x < -1.0
	var settled5b := await _ai_settled(r5, 120)
	_check(straight5 and settled5b and absf(r5.global_position.x - (player.global_position.x - 300.0)) <= 2.01 and absf(r5.global_position.y - (player.global_position.y + 56.0)) <= 2.01,
		"AI RETREAT: with the player stopping at 240 on its own row it first backs straight out to its 300 again (sideways only), then drops back onto its row 56 below the player's  [%s %s, at %s vs player %s]" % [straight5, settled5b, r5.global_position, player.global_position])
	await _drop(main)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "AI RETREAT: the real monster table is back")

## 调试绘制(F1)里的站位(任务 74): 只有占了偏掉的站位的怪画(一个蓝圈 + 一条从它连过去的线)。画哪些由 DebugOverlay.post_marks 定——
## 无头模式跑不到 _draw, 规则要从 _draw 里拿出来考
func _test_ai_ui() -> void:
	var p := Vector2(640.0, 464.0)
	_ai_tables()
	var main := await _spawn_main()
	var player := _player(main)
	_ai_park(player, p)
	var overlay: Node = main.get_node("DebugOverlay")
	await _step(1)
	var none: Array = overlay.post_marks()
	var a := _ai_spawn(main, "t_poster", Vector2(1000.0, 564.0))
	await _ai_settled(a)
	var line_only: Array = overlay.post_marks()
	var b := _ai_spawn(main, "t_poster", Vector2(1050.0, 480.0))
	await _ai_settled(b)
	var marks: Array = overlay.post_marks()
	var mark: Array = marks[0] if marks.size() == 1 else [null, Vector2.ZERO]
	_ai_park(player, p + Vector2(30.0, -20.0))
	await _step(1)
	var moved: Array = overlay.post_marks()
	var moved_mark: Array = moved[0] if moved.size() == 1 else [null, Vector2.ZERO]
	_check(none.is_empty() and line_only.is_empty(), "AI UI: the debug overlay draws no post for a monster on the target's line - and nothing at all before any monster is there")
	_check(marks.size() == 1 and mark[0] == b and mark[1] == p + Vector2(-150.0, 56.0) and moved.size() == 1 and moved_mark[0] == b and moved_mark[1] == p + Vector2(-120.0, 36.0),
		"AI UI: a monster on an offset post is drawn with a mark at that post - 150 out on its side and one row below the player's line - and the mark follows the player  [%s / %s]" % [mark[1], moved_mark[1]])
	b.ai_enabled = false
	await _step(1)
	var gone: Array = overlay.post_marks()
	_check(gone.is_empty(), "AI UI: the mark goes with the post - nothing is drawn once the monster gives it up")
	await _drop(main)

	# 目标已经没了的(释放了)也不画: 召唤物的站位是对着它追的怪占的; 怪被释放了, 召唤物定着不走(站位还挂在身上), 也不给它画
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	main = await _spawn_main()
	player = _player(main)
	_ai_park(player, p)
	var prey := _spawn_monster(main, "slime", Vector2(400.0, 520.0))
	prey.max_hp = 5000
	prey.hp = 5000
	var hunter: Summon = Summon.call_(_room(main).world, _room(main).arena, player, SkillDB.attack(SkillDB.skill("phantom_double"), 1))
	var mate: Summon = Summon.call_(_room(main).world, _room(main).arena, player, SkillDB.attack(SkillDB.skill("phantom_double"), 1))
	for one: Summon in [hunter, mate]:
		one.global_position = Vector2(520.0, 464.0)
	await _step(1)
	overlay = main.get_node("DebugOverlay")
	var held_ui := mate._post > Monster.ON_ROW and mate._post_foe == prey
	var drawn: Array = overlay.post_marks()
	mate.set_physics_process(false)
	prey.queue_free()
	var freed := await _until_freed(prey, 30)
	var after: Array = overlay.post_marks()
	_check(held_ui and drawn.size() == 1 and drawn[0][0] == mate and freed and after.is_empty(),
		"AI UI: nothing is drawn for a monster whose target is gone - a summon holding an offset post against a monster that is then freed  [%s, marks %d -> %d]" % [held_ui, drawn.size(), after.size()])
	await _drop(main)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "AI UI: the real monster table is back")
