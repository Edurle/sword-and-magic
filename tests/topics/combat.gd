extends "res://tests/harness.gd"
## 测试的主题之一: 命中 / 暴击 / 伤害减免 / 连击数 / 数字字库 / 技能放出去的东西。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

## 占位的数字图每张多宽(0 ~ 9, 高都是 128; 负号 66; 单位 hit 59 x 47、击 55 x 59; tools/gen_placeholder_digits.py 生成的)。
## 考"数字字库的图拼出来的数字多宽"的时候拿它当预期值(不从 DigitDB / 贴图上读: 那样是拿它自己比自己)
const DIGIT_WIDTHS := [98, 70, 94, 97, 100, 96, 97, 97, 97, 97]

const DIGIT_HEIGHT := 128.0

const MINUS_WIDTH := 66

const UNIT_EN_SIZE := Vector2(59.0, 47.0)

const UNIT_ZH_SIZE := Vector2(55.0, 59.0)

## 一串数字用占位的数字字库的图画出来多高 h 的时候多宽: 每张图按 h 等比缩、之间隔 gap x h(开头的负号按负号的图算)
func _digits_width(text: String, h: float, gap: float) -> float:
	var w := 0.0
	for i in text.length():
		var c := text[i]
		w += (float(MINUS_WIDTH) if c == "-" else float(DIGIT_WIDTHS[int(c)])) * h / DIGIT_HEIGHT
		if i > 0:
			w += gap * h
	return w

# ---------------------------------------------------------------- 技能放出去的东西(飞行物 / 持续区域 / 召唤物)、减益、空中技能: 配置
## data/skills.json 里判定段的 kind(shot / field / summon)、减益(debuff)、空中技能(air), 和怪物表里的召唤物(ally)都读得出来;
## 按等级拼出来的数据、提示框里的几行是对的; 写坏的地方各报一条并换成能用的; 召唤物不能刷在地牢里
func _test_objects_config() -> void:
	SkillDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	WorldDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty(), "OBJECT CONFIG: skills.json and monsters.json load without errors  %s %s" % [str(SkillDB.errors), str(MonsterDB.errors)])
	var blade := SkillDB.skill("flying_blade")
	var ground := SkillDB.skill("searing_ground")
	var double_ := SkillDB.skill("phantom_double")
	var hit: Dictionary = blade.hits[0]
	_check(hit["kind"] == AttackDef.Kind.SHOT and is_equal_approx(hit["speed"], 1536.0) and is_equal_approx(hit["range"], 1317.0) and hit["pierce"]
		and blade.air == SkillDef.AIR_HOVER and blade.usable_in_air() and not SkillDB.skill("rising_slash").usable_in_air(),
		"OBJECT CONFIG: a shot segment reads its speed / range / pierce (piercing by default); the skill's air says it can be cast in the air, hanging there, while an ordinary skill cannot")
	hit = ground.hits[0]
	var slow: Dictionary = hit["debuff"]
	_check(hit["kind"] == AttackDef.Kind.FIELD and (hit["time"] as SkillDef.Scaled).base == 3.0 and is_equal_approx((hit["time"] as SkillDef.Scaled).step, 0.1)
		and is_equal_approx(hit["interval"], 0.5) and hit["radius"] == Vector2(274.0, 110.0) and is_equal_approx(hit["reach"], 329.0) and not hit["follow"]
		and is_equal_approx(hit["knockback"].base, 0.0) and slow["name"] == "Unsteady" and (slow["time"] as SkillDef.Scaled).step == 0.2
		and slow["stats"].keys() == ["move_speed", "atk"] and (slow["stats"]["move_speed"] as SkillDef.Scaled).step == -2.0,
		"OBJECT CONFIG: a field segment reads how long it lasts, its beat, the ellipse, how far ahead it opens, and the debuff it leaves (a value per rank)")
	hit = double_.hits[0]
	_check(hit["kind"] == AttackDef.Kind.SUMMON and hit["monster"] == "shadow_clone" and (hit["time"] as SkillDef.Scaled).step == 2.0 and hit["max"] == 2
		and is_equal_approx((hit["hp"] as SkillDef.Scaled).step, 0.1) and not hit.has("damage") and not double_.usable_in_air(),
		"OBJECT CONFIG: a summon segment names the creature, its life span, how many may be out and the HP multiplier; it has no damage of its own")
	var clone := MonsterDB.monster("shadow_clone")
	_check(clone != null and clone.ally and clone.cost == 1 and clone.scene == "res://scenes/summon.tscn" and clone.drop_table == "" and clone.exp == 0
		and not MonsterDB.monster("slime").ally and clone.hp == 80 and clone.move_speed == 356.5,   # 怪物表的移速任务 61 减半了
		"OBJECT CONFIG: the summoned creature is an ally in the monster table (no cost needed, no drops or exp of its own, a scene of its own); ordinary monsters are not allies")

	# 按等级拼出来的数据
	var a := SkillDB.attack(blade, 3)
	_check(a.kind == AttackDef.Kind.SHOT and is_equal_approx(a.shot_speed, 1536.0) and is_equal_approx(a.range, 1317.0) and a.pierce and a.hover and not a.land
		and a.damage == 61 and is_equal_approx(a.active_from, 0.14) and a.active_to == a.active_from and a.debuff.is_empty(),
		"OBJECT CONFIG: attack() builds the shot of a rank (45 + 2 x 8 = 61%%, released at 0.14 s, hovering)")
	a = SkillDB.attack(ground, 3)
	var d: Dictionary = a.debuff
	_check(a.kind == AttackDef.Kind.FIELD and is_equal_approx(a.field_time, 3.2) and is_equal_approx(a.interval, 0.5) and a.radius == Vector2(274.0, 110.0) and is_equal_approx(a.reach, 329.0)
		and not a.follow and a.damage == 6 and a.knockback == 0.0 and a.hitstop == 0.0 and is_equal_approx(a.stun, 0.08)
		and str(d["name"]) == "Unsteady" and is_equal_approx(float(d["time"]), 2.4) and is_equal_approx(float(d["stats"]["move_speed"]), -44.0) and is_equal_approx(float(d["stats"]["atk"]), -12.0),
		"OBJECT CONFIG: attack() builds the field of a rank (4 + 2 x 1 = 6%%, 3 + 2 x 0.1 = 3.2 s) with its debuff resolved for that rank (2.4 s, -44%%, -12)")
	a = SkillDB.attack(double_, 2)
	_check(a.kind == AttackDef.Kind.SUMMON and a.monster == "shadow_clone" and is_equal_approx(a.summon_time, 14.0) and a.summon_max == 2 and is_equal_approx(a.summon_hp, 1.1)
		and not a.hover and a.damage == 0, "OBJECT CONFIG: attack() builds the summon of a rank (12 + 2 = 14 s, at most 2, 110% of the creature's HP)")
	_check(SkillDB.debuff(ground.hits[0], 4) == SkillDB.debuff(ground.hits[0], 4) and SkillDB.debuff(blade.hits[0], 4).is_empty(), "OBJECT CONFIG: debuff() gives a rank's debuff twice the same, and nothing for a segment without one")

	# 提示框里的几行
	_check(SkillDB.value_lines(blade, 1) == [
		{"label": "Damage", "text": "45%  (53%)"},
		{"label": "Spend Whistle Mark", "text": "Draw Again  +15 Steady Aim"}], "OBJECT CONFIG: a shot lists its own damage separately from its conditional reward")
	var lines: Array = SkillDB.value_lines(ground, 2)
	_check(lines == [
		{"label": "Damage", "text": "5%  (6%)"},
		{"label": "Duration", "text": "3.1 s  (3.2 s)"},
		{"label": "Interval", "text": "0.5 s"},
		{"label": "Debuff", "text": "Unsteady: Physical Attack -11  (-12), Move Speed -42%  (-44%)  ·  2.2 s  (2.4 s)"},
	], "OBJECT CONFIG: a field lists its damage per strike, how long it lasts, how often it strikes, and its debuff with the next rank in brackets (seconds to one decimal when they are not whole)  %s" % str(lines))
	_check(SkillDB.value_lines(double_, 0) == [{"label": "Summons", "text": "Shadow Clone"}, {"label": "Duration", "text": "12 s  (14 s)"}, {"label": "At most", "text": "2 at once"}],
		"OBJECT CONFIG: a summon lists the creature, its life span and how many may be out; a max of 1 would not be listed")
	_check(SkillDB.knockdown_text(double_) == "" and SkillDB.knockdown_text(SkillDB.skill("rising_slash")) == "Launches", "OBJECT CONFIG: a summon never knocks anything down by itself; other skills still say whether they do")
	_check(SkillDB.air_line(blade) == [{"label": "Usable in the air", "text": "hangs in the air while casting"}] and SkillDB.air_line(ground).is_empty(), "OBJECT CONFIG: the tooltip row of an air skill; a ground skill has none")
	blade.air = SkillDef.AIR_CAST
	var how: String = SkillDB.air_line(blade)[0]["text"]
	blade.air = SkillDef.AIR_LAND
	var land: String = SkillDB.air_line(blade)[0]["text"]
	blade.air = SkillDef.AIR_ONLY
	var only: Array = SkillDB.air_line(blade)
	blade.air = SkillDef.AIR_HOVER
	_check(how == "falls as usual while casting" and land == "drops to the ground while casting" and only == [{"label": "Only usable in the air", "text": "cannot be cast on the ground"}],
		"OBJECT CONFIG: the other ways to write air each get their wording (cast / land / only)")

	# 写错的配置: 每一处各报一条, 坏值换成能用的
	SkillDB._reset()
	SkillDB._parse({
		"basic": {"ground": [{}], "air": {}},
		"skills": [
			{"id": "k_kind", "name": "K Kind", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "air": "jump",
				"hits": [{"kind": "bolt", "from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}]},
			{"id": "k_shot", "name": "K Shot", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0],
				"hits": [{"kind": "shot", "from": 0.1, "speed": 0, "range": -5, "pierce": "yes", "to": 0.2, "box": [0, 0, 50], "damage": 10, "debuff": "slow"}]},
			{"id": "k_field", "name": "K Field", "type": "attack", "icon": "res://icon.svg", "pos": [2, 0],
				"hits": [{"kind": "field", "from": 0.9, "time": 0, "interval": 0, "radius": [0, 10], "reach": -4, "follow": "yes", "damage": 10,
					"debuff": {"name": "Bad", "time": 0, "stats": {"luck": 1}}}]},
			{"id": "k_summon", "name": "K Summon", "type": "attack", "icon": "res://icon.svg", "pos": [3, 0],
				"hits": [{"kind": "summon", "from": 0.1, "max": 0, "hp": 0, "damage": 10}]},
			{"id": "k_summon2", "name": "K Summon2", "type": "attack", "icon": "res://icon.svg", "pos": [4, 0],
				"hits": [{"kind": "summon", "from": 0.1, "monster": "slime", "time": 5}]},
			{"id": "k_summon3", "name": "K Summon3", "type": "attack", "icon": "res://icon.svg", "pos": [0, 1],
				"hits": [{"kind": "summon", "from": 0.1, "monster": "no_such_monster", "time": 5}]},
			{"id": "k_slow", "name": "K Slow", "type": "attack", "icon": "res://icon.svg", "pos": [1, 1],
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "debuff": {"name": "Weak", "time": [2, -1], "stats": {"atk": -10}}}]},
			{"id": "k_noname", "name": "K Noname", "type": "attack", "icon": "res://icon.svg", "pos": [2, 1],
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "debuff": {"time": 2, "stats": {"atk": -10}}}]},
			{"id": "k_nostats", "name": "K Nostats", "type": "attack", "icon": "res://icon.svg", "pos": [3, 1],
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "debuff": {"name": "Weak", "time": 2}}]},
			{"id": "k_overlap", "name": "K Overlap", "type": "attack", "icon": "res://icon.svg", "pos": [4, 1],
				"hits": [{"from": 0.1, "to": 0.3, "box": [0, 0, 50, 60], "damage": 10}, {"kind": "shot", "from": 0.2, "speed": 300, "range": 300, "box": [0, 0, 50, 60], "damage": 10}]},
		],
	})
	SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := SkillDB.errors
	_check(bad.size() == 27 and _reports(bad, "k_kind' 的 air 只能是 cast / hover / land / only") and _reports(bad, "k_kind' 的 hits[0] 的 kind 只能是 [\"melee\", \"shot\", \"field\", \"summon\"]")
		and _reports(bad, "k_shot' 的 hits[0] 的 speed 要 > 0") and _reports(bad, "k_shot' 的 hits[0] 的 range 要是一个 >= 0 的数") and _reports(bad, "k_shot' 的 hits[0] 的 pierce 只能是 true / false")
		and _reports(bad, "k_shot' 的 hits[0] 里有不认识的字段 'to'") and _reports(bad, "k_shot' 的 hits[0] 的 debuff 不是一个对象")
		and _reports(bad, "k_field' 的 hits[0]: from(0.90) 超过了动作的时长 cast.duration(0.40), 这一段永远放不出来") and _reports(bad, "k_field' 的 hits[0] 的 radius 要是 [横向半径, 纵深半径]")
		and _reports(bad, "k_field' 的 hits[0] 的 debuff 的 stats 里有不认识的属性 'luck'")
		and _reports(bad, "k_summon': 召唤的怪物 '' 在怪物表里不存在") and _reports(bad, "k_summon2': 召唤的怪物 'slime' 在怪物表里没有写")
		and _reports(bad, "k_summon3': 召唤的怪物 'no_such_monster' 在怪物表里不存在") and _reports(bad, "k_summon' 的 hits[0] 里有不认识的字段 'damage'")
		and _reports(bad, "k_noname' 的 hits[0] 的 debuff: 减益要有 name") and _reports(bad, "k_nostats' 的 hits[0] 的 debuff 的 stats 是空的")
		and _reports(bad, "k_overlap' 的 hits[1]: 和上一段判定在时间上重叠了"),
		"OBJECT VALIDATION: every broken shot / field / summon / debuff / air is reported once (a bad kind, a release after the cast, a shot in the middle of a hit, an unknown creature) (%d)  %s" % [bad.size(), str(bad)])
	var k_shot: Dictionary = SkillDB.skill("k_shot").hits[0]
	var k_field: Dictionary = SkillDB.skill("k_field").hits[0]
	var k_summon: Dictionary = SkillDB.skill("k_summon").hits[0]
	_check(SkillDB.skill("k_kind").air == SkillDef.AIR_NONE and SkillDB.skill("k_kind").hits[0]["kind"] == AttackDef.Kind.MELEE and not SkillDB.skill("k_shot").usable_in_air()
		and is_equal_approx(k_shot["speed"], 300.0) and is_equal_approx(k_shot["range"], 300.0) and k_shot["pierce"] and not k_shot.has("debuff"),
		"OBJECT VALIDATION: a bad kind falls back to a melee hit and a bad air to a ground skill; a shot with nothing usable flies at 300 px/s for 300 px, piercing; a debuff that is not an object leaves nothing")
	_check(is_equal_approx(k_field["interval"], 0.5) and k_field["radius"] == SkillDB.DEFAULT_FIELD_RADIUS and is_equal_approx(k_field["reach"], 0.0) and not k_field["follow"]
		and not k_field.has("debuff") and k_summon["max"] == 1 and SkillDB.skill("k_slow").hits[0].has("debuff"),
		"OBJECT VALIDATION: a broken field falls back to the default beat and ellipse, right under the player, not following; a broken max is 1; a well-formed debuff is kept")
	# 召唤物: 怪物表里 ally 的那一种要带 Summon 脚本、不用写 cost; 普通的怪还是要有 cost
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "m_plain", "name": "M Plain", "hp": 10},
		{"id": "m_ghost", "name": "M Ghost", "ally": true, "hp": 10},
		{"id": "m_ogre", "name": "M Ogre", "ally": true, "scene": "res://scenes/ogre.tscn", "hp": 10},
		{"id": "m_clone", "name": "M Clone", "ally": "yes", "scene": "res://scenes/summon.tscn", "hp": 10},
	]})
	MonsterDB._loaded = true
	bad = MonsterDB.errors
	_check(bad.size() == 6 and str(bad).count("要有 cost") == 2 and str(bad).count("场景不存在") == 2 and _reports(bad, "m_ghost': 场景不存在") and _reports(bad, "召唤物(ally)的场景 res://scenes/ogre.tscn 的根节点要带 Summon 脚本")
		and _reports(bad, "m_clone' 的 ally 只能是 true / false"),
		"ALLY VALIDATION: an ally needs a scene that exists and whose root is a Summon; an ordinary monster still needs a cost; a bad ally flag counts as no ally (%d)  %s" % [bad.size(), str(bad)])
	_check(MonsterDB.monster("m_ogre").ally and MonsterDB.monster("m_ogre").cost == 1 and not MonsterDB.monster("m_clone").ally, "ALLY VALIDATION: a well-formed ally is kept with cost 1; a broken flag reads as false")
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	var spawned: Monster = MonsterDB.spawn("shadow_clone")
	var is_clone: bool = spawned is Summon and spawned.get_node_or_null("Visual/Anim") != null and spawned.team == Entity.Team.MONSTER
	if spawned != null:
		spawned.free()
	_check(is_clone and MonsterDB.errors.is_empty(), "ALLY VALIDATION: spawning the ally from the table gives a Summon built from its own scene (the team is switched over when it is called)")
	# 地牢的刷怪表 / Boss 写了召唤物: 报错, 那一条不收
	WorldDB._reset()
	WorldDB._parse({
		"difficulties": [{"id": "normal", "name": "Normal", "color": "#ffffff", "level": 0, "hp": 1.0, "damage": 1.0, "exp": 1.0, "drops": 1.0}],
		"regions": [{"id": "woods", "name": "Woods", "at": [0.5, 0.5], "color": "#00ff00", "terrain": "woods", "dungeons": [
			{"id": "trail", "name": "Trail", "level": 1, "rooms": 3, "monsters": [{"id": "shadow_clone"}, {"id": "slime"}], "boss": "shadow_clone", "boss_minions": [{"id": "shadow_clone"}],
				"elites": [{"id": "shadow_clone"}]},
		]}],
	})
	WorldDB._loaded = true
	bad = WorldDB.errors
	_check(bad.size() == 4 and str(bad).count("是召唤物(怪物表里的 ally), 不能刷在地牢里") == 3 and _reports(bad, "'shadow_clone' 是召唤物(怪物表里的 ally), 不能当 Boss")
		and WorldDB.dungeon("trail").monsters.size() == 1 and WorldDB.dungeon("trail").monsters[0].id == "slime" and WorldDB.dungeon("trail").boss == "",
		"ALLY VALIDATION: a dungeon may not list an ally among its monsters, elites or boss minions, nor make it the boss (%d)  %s" % [bad.size(), str(bad)])
	# 重新读真正的配置
	WorldDB._reset()
	WorldDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty() and WorldDB.errors.is_empty() and SkillDB.skill("flying_blade").air == SkillDef.AIR_HOVER,
		"OBJECT VALIDATION: the real configs load again after the broken ones, Flying Blade back to hovering")

# ---------------------------------------------------------------- 近身判定: 静止的弹幕
## 近身判定(普攻 / 技能 / 怪物的招的普通判定段): 判定窗口一到放出去一个不动的 Strike——挂在房间的 World 里, 判定框挂在它自己身上、攻击者还是施放者;
## 放出去那一刻抄下施放者的脚底位置 / 朝向 / 离地高度, 之后人前冲 / 转身 / 换格 / 往下落它都留在原地, 格也是那一刻的那一格;
## 窗口一到自己没(放它的人顿帧时它停着), 每个目标只结算一次; 打中了让施放者顿帧; 施放者的攻击作废 / 它离开场景树, 它当场没
func _test_strike() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var lane := 416.0
	await _clear_field(main)
	player.crit_rate = 0.0   # 伤害要能逐点对上: 不出暴击
	player.magic_crit_rate = 0.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(2)

	# ---- 第一段普攻: 0.1 秒那一下放出一个 Strike, 站在人物当时的脚底上、朝着人物朝的方向, 判定框挂在它自己身上、攻击者还是人物;
	# 人物往前冲了, 它留在原地
	var first: AttackDef = player.basic_combo[0]
	var x0 := player.global_position.x
	var announced: Array = []   # attack_active 发出来的时候, 判定框挂在谁身上
	player.attack_active.connect(func(_e: Entity, hb: Hitbox) -> void: announced.append(hb.carrier))
	_check(player.start_attack(first) and _strikes_of(player).is_empty() and battle.hazards.is_empty(), "STRIKE: the swing starts with nothing out yet")
	await _step(5)
	_check(_strikes_of(player).is_empty(), "STRIKE: ...nothing comes out before the window opens (0.1 s)")
	var opened := await _until(func() -> bool: return not _strikes_of(player).is_empty(), 3)
	var s: Strike = _strikes_of(player)[0] if not _strikes_of(player).is_empty() else null
	var b := first.box
	var rect := Rect2(x0 + b.position.x, lane - b.position.y - b.size.y, b.size.x, b.size.y)
	_check(opened and s != null and s in battle.hazards and s.get_parent() == player.get_parent() and s.arena == _room(main).arena and s.caster == player
		and s.facing == 1 and s.height == 0.0 and s.global_position == Vector2(x0, lane) and s.def == first and s.freezes_caster
		and s.hitboxes.size() == 1 and s.hitboxes[0].attacker == player and s.hitboxes[0].carrier == s and announced.size() == 1 and announced[0] == s,
		"STRIKE: when the window opens a strike appears where the player stands, facing their way, in the room's World, carrying the hitbox; its attacker is still the player")
	_check(s != null and s.hitboxes[0].world_rect() == rect, "STRIKE: its box is the move's box, measured from where the player stood when it came out")
	await _step(3)
	_check(is_instance_valid(s) and player.global_position.x > x0 + 1.0 and s.global_position == Vector2(x0, lane) and s.hitboxes[0].world_rect() == rect,
		"STRIKE: the player lunges forward (x %.0f -> %.0f), the strike stays where it was let out" % [x0, player.global_position.x])
	var rest := 0
	var box := [s]
	while is_instance_valid(box[0]) and rest < 30:
		await _step(1)
		rest += 1
	_check(rest >= 4 and rest <= 6 and _strikes_of(player).is_empty() and battle.hazards.is_empty(),
		"STRIKE: it lives exactly its window (0.12 s) and is then gone by itself, unregistered (%d frames in all)" % (rest + 3))
	await _step(20)

	# ---- 打中: 站在判定区里的目标挨一下(伤害按人物算), 人物照旧顿帧; 同一个目标只吃一下
	var slime := _spawn_monster(main, "slime", Vector2(x0 + 60.0, lane))
	slime.max_hp = 5000
	slime.hp = 5000
	slime.crit_rate = 0.0
	slime.magic_crit_rate = 0.0
	var hp0 := slime.hp
	var dealt0 := battle.hits_dealt
	var dmg := _damage(player, slime, first)
	player.global_position = _at(main, Vector2(400.0, lane))
	player.start_attack(first)
	var bit := await _until(func() -> bool: return slime.hp < hp0, 15)
	_check(bit and slime.hp == hp0 - dmg and player.hitstop > 0.0 and player.state == Entity.State.ATTACK and battle.hits_dealt == dealt0 + 1,
		"STRIKE: a target standing in the box is struck for the move's damage (%d); the player freezes for the hitstop, as with any melee hit" % dmg)
	await _step(40)
	_check(slime.hp == hp0 - dmg and battle.hits_dealt == dealt0 + 1 and _strikes_of(player).is_empty(), "STRIKE: ...and no more than once: the same box does not strike the same target twice")
	slime.global_position = Vector2(1000.0, lane)

	# ---- 地上的范围和朝向都是放出去那一刻的: 判定区放出来的时候前面没有目标; 人接着往下换了格、转了身, 它还在原来的位置、还朝原来那边——
	# 这时摆进去的: 原来那一行里的挨打, 人换过去的那一行里的不挨打(哪怕个子高、够得着判定框; 食人魔的受击圆是占地 121 的一半 60.5,
	# 加上判定的半格 32 够到 92.5, 所以要隔 112 才在纵深范围之外)
	var long := AttackDef.make({"duration": 1.0, "active_from": 0.1, "active_to": 0.5, "box": Rect2(4, 0, 120, 120), "damage": 10, "knockback": 0.0,
		"hitstop": 0.0, "stun": 0.0, "lunge": 0.0})
	var x_long := player.global_position.x
	player.start_attack(long)
	var out := await _until(func() -> bool: return not _strikes_of(player).is_empty(), 12)
	var wall: Strike = _strikes_of(player)[0] if not _strikes_of(player).is_empty() else null
	var wall_rect: Rect2 = wall.hitboxes[0].world_rect() if wall != null else Rect2()
	var gone := lane + 112.0   # 人物待会儿换到的那一行: 出了判定的纵深范围
	player.global_position = _at(main, Vector2(400.0, gone))
	player.facing = -1
	var near := _spawn_monster(main, "slime", Vector2(460.0, lane))      # 判定区所在的那一行
	var tall := _spawn_monster(main, "ogre", Vector2(460.0, gone))       # 人物换到的那一行: 个子高, 身子够进了判定框的高度
	for m in [near, tall]:
		m.max_hp = 5000
		m.hp = 5000
	await _step(2)
	_check(out and wall != null and wall.hitboxes[0].world_rect() == wall_rect and wall.global_position == Vector2(x_long, lane) and wall.facing == 1,
		"STRIKE: after its owner moves 112 px down and turns around, the strike is still on its old line, still facing the old way")
	var struck := await _until(func() -> bool: return near.hp < 5000, 10)
	_check(struck and near.hp == 5000 - _damage(player, near, long) and tall.hp == 5000,
		"STRIKE: ...so it strikes what now stands on the line (and in the box) it was let out on, and not the tall monster on the line its owner went to, 112 px out of its depth range though that one reaches into the box")
	await _until_freed(wall, 60)
	near.free()
	tall.free()
	await _step(70)   # 这一招播完

	# ---- 攻击作废, 判定区当场没
	var weak := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0})
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(2)
	player.start_attack(long)
	await _until(func() -> bool: return not _strikes_of(player).is_empty(), 12)
	var live: Strike = _strikes_of(player)[0] if not _strikes_of(player).is_empty() else null
	player.take_hit(slime, Hitbox.new(slime, weak))
	_check(live != null and live.hitboxes.is_empty() and live.is_queued_for_deletion() and _strikes_of(player).is_empty() and player.state == Entity.State.HURT,
		"STRIKE: a hit that interrupts the swing takes the strike off the spot at once")
	await _step(20)
	player.start_attack(long)
	await _until(func() -> bool: return not _strikes_of(player).is_empty(), 12)
	live = _strikes_of(player)[0] if not _strikes_of(player).is_empty() else null
	player.chain_attack(long)
	_check(live != null and live.hitboxes.is_empty() and _strikes_of(player).is_empty() and player.state == Entity.State.ATTACK,
		"STRIKE: chaining into the next hit withdraws the old strike; nothing is out until the next window opens")
	await _until(func() -> bool: return not _strikes_of(player).is_empty(), 12)
	_check(_strikes_of(player).size() == 1 and not is_instance_valid(live), "STRIKE: ...and the next hit lets out a strike of its own (one is out at a time)")
	live = _strikes_of(player)[0] if not _strikes_of(player).is_empty() else null
	_check(player.apply_ailment({"kind": "stun", "chance": 100.0, "time": 1.0}, slime) and live != null and live.hitboxes.is_empty() and player.state == Entity.State.IDLE,
		"STRIKE: a control landing on the caster mid-swing cancels the swing, and its strike with it")
	player.ailments.clear()
	player._on_ailments_changed()
	await _step(2)

	# ---- 放它的人在顿帧: 判定窗口是它动作时间上的一段, 跟着停
	var heavy := AttackDef.make({"duration": 1.2, "active_from": 0.1, "active_to": 0.3, "box": Rect2(4, 0, 120, 120), "damage": 10, "knockback": 0.0,
		"hitstop": 0.2, "stun": 0.0, "lunge": 0.0})
	var block := _spawn_monster(main, "slime", Vector2(460.0, lane))
	block.max_hp = 5000
	block.hp = 5000
	player.start_attack(heavy)
	await _until(func() -> bool: return not _strikes_of(player).is_empty(), 12)
	var held := 0
	var froze := false
	box = _strikes_of(player)   # 什么都没放出来的话(实现坏了)循环一次都不走: 下面是一项红, 不是脚本错误
	while not box.is_empty() and is_instance_valid(box[0]) and held < 60:
		await _step(1)
		held += 1
		froze = froze or player.hitstop > 0.0
	_check(froze and held >= 22 and block.hp == 5000 - _damage(player, block, heavy),
		"STRIKE: while its owner is frozen by the hitstop (0.2 s) the strike waits - it outlives its 0.2 s window by that much (%d frames), and still strikes once" % held)
	block.free()
	await _step(90)

	# ---- 空中攻击: 判定区停在放出去那一刻的高度, 人物往下落它不跟
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(2)
	player.jump()
	await _step(24)   # 过了最高点, 正在往下掉
	var h0 := player.height
	player.start_attack(player.air_slash)
	var aloft := await _until(func() -> bool: return not _strikes_of(player).is_empty(), 8)
	var air: Strike = _strikes_of(player)[0] if not _strikes_of(player).is_empty() else null
	var air_rect: Rect2 = air.hitboxes[0].world_rect() if air != null else Rect2()
	await _step(4)
	_check(aloft and air != null and is_instance_valid(air) and player.height < h0 - 1.0 and air.height <= h0 + 0.5 and air.height >= player.height + 10.0
		and air.hitboxes[0].world_rect() == air_rect and air_rect.end.y > lane - player.height,
		"STRIKE: an air strike stays at the height it was let out at while the player falls on (strike %.0f px up, player %.0f -> %.0f)" % [air.height if air != null else -1.0, h0, player.height])
	await _step(70)

	# ---- 多段技能: 每一段各放一个, 站在放出它那一刻人物站的地方(段和段之间人物在前冲, 一个比一个靠前)
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(2)
	var spots: Array = []   # [判定区的 x, 放出它那一刻人物的 x]
	var on_active := func(_e: Entity, hb: Hitbox) -> void: spots.append([hb.carrier.global_position.x, player.global_position.x])
	player.attack_active.connect(on_active)
	var x_start := player.global_position.x
	player.start_attack(SkillDB.attack(SkillDB.skill("triple_slash"), 1))
	await _step(50)   # 0.5 秒的动作
	player.attack_active.disconnect(on_active)
	var apart := spots.size() == 3
	for pair in spots:
		apart = apart and pair[0] == pair[1]
	_check(apart and spots[0][0] == x_start and spots[0][0] < spots[1][0] and spots[1][0] < spots[2][0] and player.global_position.x > spots[2][0]
		and _strikes_of(player).is_empty() and battle.hazards.is_empty(),
		"STRIKE: a three-hit skill lets out three strikes, each where the player stands at that moment - further and further forward as the lunge goes on (%s)" % str(spots))

	# ---- 怪物的一招也是它: 打中人物让怪物顿帧; 怪出招时身体的包围盒不变; 怪死了 / 被拿掉, 它的判定区当场没
	slime.global_position = Vector2(700.0, lane)
	slime.facing = -1
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = _at(main, Vector2(670.0, lane))
	await _step(2)
	var slime_body := Rect2(slime.bounds.position - slime.global_position, slime.bounds.size)
	var php0 := player.hp
	var sdmg := _damage(slime, player, slime.attack)
	_check(slime.start_attack(slime.attack) and _strikes_of(slime).is_empty(), "STRIKE: a monster's move starts with nothing out yet")
	var stung := await _until(func() -> bool: return player.hp < php0, 20)
	var stings := _strikes_of(slime)
	_check(stung and player.hp == php0 - sdmg and stings.size() == 1 and stings[0].freezes_caster and stings[0].global_position == Vector2(700.0, lane) and slime.hitstop > 0.0,
		"STRIKE: a monster's basic attack lets out a strike of its own at its feet; landing it freezes the monster (%d damage)" % sdmg)
	await _step(4)
	var slime_body_now := Rect2(slime.bounds.position - slime.global_position, slime.bounds.size)
	_check(slime.state == Entity.State.ATTACK and slime_body_now == slime_body, "STRIKE: a monster's bbox does not change while it swings either (stays the body it had when the move began)")
	await _step(50)
	slime.hitstop = 0.0
	slime.start_attack(slime.attack)
	await _until(func() -> bool: return not _strikes_of(slime).is_empty(), 12)
	var dying: Strike = _strikes_of(slime)[0] if not _strikes_of(slime).is_empty() else null
	slime.die()
	_check(dying != null and dying.hitboxes.is_empty() and _strikes_of(slime).is_empty(), "STRIKE: the moment the monster dies its strike is gone")
	var second := _spawn_monster(main, "slime", Vector2(900.0, lane))
	second.start_attack(second.attack)
	await _until(func() -> bool: return not _strikes_of(second).is_empty(), 12)
	var taken: Strike = _strikes_of(second)[0] if not _strikes_of(second).is_empty() else null
	second.get_parent().remove_child(second)
	_check(taken != null and taken.hitboxes.is_empty() and _strikes_of(second).is_empty(), "STRIKE: a caster taken out of the tree takes its strike with it")
	second.free()
	await _drop(main)

# ---------------------------------------------------------------- 飞行物 / 持续区域
## 飞行物: 到了时刻从人物身上飞出去, 判定挂在它自己身上而攻击者还是人物(伤害 / 命中按人物算), 每个目标只吃一下, 默认穿透,
## 飞到头 / 出了地面就没, 朝着人物的朝向飞; 持续区域: 落在人物前面, 开出来先结算一次, 之后按节拍, 不看格, 能跟着人物走;
## 两种都不让人物顿帧, 换房间跟着旧房间一起没了
func _test_projectile_field() -> void:
	_probe_moves(["flying_blade"])
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var book := player.skills
	player.level = 30
	book.add_sp(1000)
	book.learn("flying_blade", 30)
	book.set_slot(0, "flying_blade")
	_pacify(main)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var blade := SkillDB.skill("flying_blade")
	var ground := SkillDB.skill("searing_ground")
	var dmg := roundi(45.0 * float(player.attack_power) / 100.0)
	var carriers: Array = []
	battle.hit_landed.connect(func(_a: Entity, _t: Entity, hb: Hitbox, _n: int) -> void: carriers.append(hb.carrier))
	var slime := _spawn_monster(main, "slime", Vector2(700.0, lane))
	slime.max_hp = 5000
	slime.hp = 5000

	# 放出去: 施放动作里人物身上始终没有判定框; 0.14 秒那一下 World 里多出一个飞行物
	var mp0: float = player.mp
	_check(player.try_cast(0) and player.state == Entity.State.ATTACK and battle.hazards.is_empty(), "SHOT: casting Flying Blade starts its cast motion; nothing is in the air yet")
	await _step(7)
	_check(battle.hazards.is_empty(), "SHOT: before the release moment (0.14 s) there is nothing in the air and no hitbox anywhere")
	var released := await _until(func() -> bool: return not battle.hazards.is_empty(), 8)
	var shot: Projectile = battle.hazards[0] if not battle.hazards.is_empty() else null
	_check(released and shot != null and shot is Projectile and shot.get_parent() == player.get_parent() and shot.caster == player and shot.facing == 1 and shot.height == 0.0
		and shot.hitboxes.size() == 1 and shot.hitboxes[0].attacker == player and shot.hitboxes[0].carrier == shot and shot.def.skill == "flying_blade"
		and shot.global_position.x >= player.global_position.x - 0.5 and shot.global_position.x <= player.global_position.x + 20.0,
		"SHOT: at the release moment a projectile appears just in front of the player, in the room's World, carrying its own hitbox; its attacker is still the player")
	_check(player.mp < mp0 - 17.0 and book.cooldown_left("flying_blade") > 5.0, "SHOT: the cast cost its MP and started its cooldown like any skill")
	var dealt0 := battle.hits_dealt
	var hp0 := slime.hp
	var landed := await _until(func() -> bool: return slime.hp < hp0, 60)
	_check(landed and slime.hp == hp0 - dmg and battle.hits_dealt == dealt0 + 1 and player.hitstop == 0.0 and carriers == [shot],
		"SHOT: it flies straight ahead and hits what it meets for the skill's 45%% of the attack power (%d); the player far behind gets no hitstop" % dmg)
	await _step(70)
	_check(slime.hp == hp0 - dmg and battle.hazards.is_empty() and not is_instance_valid(shot) and player.state != Entity.State.ATTACK,
		"SHOT: a target is hit once; the blade flies on and is gone after its 480 px range (unregistered from the battle)")

	# 穿过一排怪: 各挨一下, 隔着格的不打
	await _clear_field(main)
	var row: Array[Monster] = []
	for x in [520.0, 600.0, 680.0]:
		var m := _spawn_monster(main, "slime", Vector2(x, lane))
		m.max_hp = 5000
		m.hp = 5000
		row.append(m)
	# 隔 112 像素的高个子: 横向和高度都够得着它, 挡住它的只有纵深——飞行物的范围在它自己脚下那一格(半格 32), 够不到 32 + 食人魔的受击圆 60.5 之外
	# (矮的史莱姆本来就从刀底下过, 考不到纵深)
	var off := _spawn_monster(main, "ogre", Vector2(600.0, lane + 112.0))
	off.max_hp = 5000
	off.hp = 5000
	carriers.clear()
	_check(await _cast_now(main, SkillDB.attack(blade, 1)), "SHOT: setup - another blade is thrown straight from its attack data, bypassing MP and cooldown")
	await _step(80)
	var row_ok := true
	for m in row:
		row_ok = row_ok and m.hp == 5000 - dmg
	_check(row_ok and off.hp == 5000 and carriers.size() == 3 and battle.hazards.is_empty(),
		"SHOT: one blade passes through a row of three monsters and hits each of them once; a tall monster 112 px off in depth is untouched (the shot's depth range rules for shots)")

	# 朝左
	await _clear_field(main)
	player.facing = -1
	var left := _spawn_monster(main, "slime", Vector2(150.0, lane))
	left.max_hp = 5000
	left.hp = 5000
	carriers.clear()
	await _cast_now(main, SkillDB.attack(blade, 1))
	var out := await _until(func() -> bool: return not battle.hazards.is_empty(), 12)
	var back: Projectile = battle.hazards[0] if not battle.hazards.is_empty() else null
	_check(out and back != null and back.facing == -1, "SHOT: facing left throws the blade to the left (it starts at the player's feet)")
	await _step(3)
	_check(back != null and back.global_position.x < player.global_position.x - 5.0, "SHOT: ...and it moves away to the left")
	await _step(60)
	_check(left.hp == 5000 - dmg and carriers.size() == 1 and battle.hazards.is_empty(), "SHOT: ...and it hits what stands there")

	# 不穿透的: 打中第一个就没
	await _clear_field(main)
	player.facing = 1
	var twins: Array[Monster] = []
	for x in [620.0, 626.0]:
		var m := _spawn_monster(main, "slime", Vector2(x, lane))
		m.max_hp = 5000
		m.hp = 5000
		twins.append(m)
	var stop := SkillDB.attack(blade, 1)
	stop.pierce = false
	carriers.clear()
	await _cast_now(main, stop)
	await _until(func() -> bool: return twins[0].hp < 5000 or twins[1].hp < 5000, 60)
	await _step(2)
	var spent: bool = (twins[0].hp == 5000 - dmg and twins[1].hp == 5000) or (twins[1].hp == 5000 - dmg and twins[0].hp == 5000)
	_check(spent and carriers.size() == 1 and battle.hazards.is_empty(),
		"SHOT: with pierce false the blade is spent on the first target it hits (one of two overlapping monsters) instead of going through both")

	# 没掷中: Miss, 目标不掉血, 飞行物照旧往前飞, 后面那只照样挨
	await _clear_field(main)
	var misses0 := battle.misses_dealt
	var ghost := _spawn_monster(main, "mirage_slime", Vector2(560.0, lane))
	ghost.max_hp = 5000
	ghost.hp = 5000
	ghost.evasion = 1000.0
	var behind := _spawn_monster(main, "slime", Vector2(660.0, lane))
	behind.max_hp = 5000
	behind.hp = 5000
	carriers.clear()
	await _cast_now(main, SkillDB.attack(blade, 1))
	var through := await _until(func() -> bool: return behind.hp < 5000, 60)
	_check(through and ghost.hp == 5000 and behind.hp == 5000 - dmg and battle.misses_dealt == misses0 + 1 and _floating(main, "Miss") and carriers.size() == 1,
		"SHOT: a blade that fails its hit roll on the first target (Miss) keeps flying and hits the next one")

	# 出了地面就没
	await _clear_field(main)
	player.global_position = _at(main, Vector2(1183.0, lane))
	await _cast_now(main, SkillDB.attack(blade, 1))
	var edge_x := player.global_position.x
	var thrown := await _until(func() -> bool: return not battle.hazards.is_empty(), 12)
	var lost := await _until(func() -> bool: return battle.hazards.is_empty(), 10)
	# 地面右缘 1184, 人物的身体宽了: 脚底最多站到 ~1084(包围盒留在地面里)
	_check(thrown and lost and edge_x > 1000.0, "SHOT: a blade thrown at the edge of the ground is gone as soon as it leaves it")

	# 还没放出去就被打中: 那一段作废, 什么都不会飞出来
	await _clear_field(main)
	player.global_position = _at(main, Vector2(400.0, lane))
	await _cast_now(main, SkillDB.attack(blade, 1))
	var bully := _spawn_monster(main, "slime", Vector2(900.0, lane))
	player.take_hit(bully, Hitbox.new(bully, AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0})))
	await _step(20)
	_check(player.state != Entity.State.ATTACK and battle.hazards.is_empty(), "SHOT: getting hit before the release moment cancels the cast - nothing is thrown")

	# 持续区域(Fault Zone): 0.2 秒那一下在人物前面 120 像素开出来, 开出来先结算一次。
	# 它是火属性的: 任务 66 起每一击还可能按火的附加效果给目标上灼烧(见 _test_sorceress_elements); 这一段只看区域自己的节拍, 拍之前把火的附加效果拿掉
	await _clear_field(main)
	var fire_ails: Array = CharacterDB.element_effect(AttackDef.Element.FIRE)["ails"]
	var kept_ails: Array = fire_ails.duplicate()
	fire_ails.clear()
	var tick := roundi(4.0 * float(player.attack_power) / 100.0)
	var slows := [0]
	battle.debuff_applied.connect(func(_t: Entity, _d: Dictionary, _s: Entity) -> void: slows[0] += 1)
	var dummy := _spawn_monster(main, "slime", Vector2(520.0, lane))
	dummy.max_hp = 5000
	dummy.hp = 5000
	var taken := [0]
	dummy.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: taken[0] += 1)
	var pos0 := dummy.global_position
	_check(await _cast_now(main, SkillDB.attack(ground, 1)), "FIELD: setup - Fault Zone cast from its attack data")
	var opened := await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	var field: Field = battle.hazards[0] if not battle.hazards.is_empty() else null
	_check(opened and field != null and field is Field and field.global_position == player.global_position + Vector2(329.0, 0.0) and field.get_parent() == _room(main).arena and field.hitboxes.is_empty()
		and taken[0] == 1 and dummy.hp == 5000 - tick,
		"FIELD: at 0.2 s a patch opens 329 px in front of the player (under the arena, above the ground drawing) and strikes at once (4%% of the attack power = %d); its per-beat hitbox is spent in that same frame" % tick)
	var slow: Dictionary = dummy.debuffs.get("Unsteady", {})
	_check(dummy.debuffs.size() == 1 and is_equal_approx(float(slow.get("left", 0.0)), 2.0) and is_equal_approx(dummy.move_speed, 90.6) and dummy.attack_power == 90
		and slows[0] == 1 and _floating(main, "Unsteady"),
		"FIELD DEBUFF: the strike leaves the monster slowed by 40%% (151 -> 90.6) with 10 less attack for 2 s; the name floats over it")
	await _step(26)
	_check(taken[0] == 1, "FIELD: the patch strikes on a beat (0.5 s), not every frame")
	await _step(6)
	_check(taken[0] == 2 and dummy.hp == 5000 - tick * 2 and absf(float(dummy.debuffs["Unsteady"]["left"]) - 2.0) < 0.1,
		"FIELD: half a second after it opened it strikes again, and the debuff's clock starts over")
	_check(dummy.global_position.distance_to(pos0) < 0.5 and player.hitstop == 0.0 and player.state != Entity.State.ATTACK,
		"FIELD: knockback 0 leaves the target where it stood, and the beats never freeze the player")
	var closed := await _until(func() -> bool: return battle.hazards.is_empty(), 200)
	_check(closed and taken[0] == 6 and dummy.hp == 5000 - tick * 6 and not is_instance_valid(field) and slows[0] == 6,
		"FIELD: 3 s on a 0.5 s beat is six strikes (the first at once), then the patch is gone")
	_check(dummy.debuffs.size() == 1, "FIELD DEBUFF: the slow outlasts the patch (2 s from its last strike)")
	fire_ails.append_array(kept_ails)
	await _step(125)
	_check(dummy.debuffs.is_empty() and is_equal_approx(dummy.move_speed, 151.0) and dummy.attack_power == 100,
		"FIELD DEBUFF: ...and when its time is up the monster is back to its own speed and attack")

	# 不看高度, 也不看格: 受击圆碰到椭圆的都算, 哪怕和人物不在同一格(任务 64: 脚底出了一点椭圆、圆还搭在椭圆上的也挨打); 圆整个出了椭圆的不打
	# (椭圆: 横 274 纵 110, 开在人物前面 329; 近处的隔一格在椭圆里, 再下去 28 像素的那只脚底在椭圆外、受击圆(半径 38.5)还碰得到,
	#  隔 154 的那只 / 右边的那只碰不到)
	await _clear_field(main)
	var near := _spawn_monster(main, "slime", Vector2(729.0, 480.0))
	var edge := _spawn_monster(main, "slime", Vector2(729.0, 538.0))
	var far := _spawn_monster(main, "slime", Vector2(729.0, 570.0))
	var side := _spawn_monster(main, "slime", Vector2(1060.0, lane))
	for m in [near, edge, far, side]:
		m.max_hp = 5000
		m.hp = 5000
	slows[0] = 0
	await _cast_now(main, SkillDB.attack(ground, 1))
	var wide := await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	_check(wide and near.hp == 5000 - tick and edge.hp == 5000 - tick and far.hp == 5000 and side.hp == 5000
		and near.debuffs.has("Unsteady") and edge.debuffs.has("Unsteady") and slows[0] == 2,
		"FIELD: a patch ignores lanes and height - anything whose hurt circle touches the ellipse is struck, one lane over or not, feet just outside it or not; a circle clear of the ellipse is never touched")

	# 一拍里够得着的目标挨个都算, 不是只算头两个: 四只都站在椭圆里, 开出来那一下四只都挨打、都上减益, 之后这一拍的判定框才撤
	await _clear_field(main)
	var pack: Array[Monster] = []
	for y in [392.0, 416.0, 440.0, 464.0]:
		var one := _spawn_monster(main, "slime", Vector2(729.0, y))
		one.max_hp = 5000
		one.hp = 5000
		pack.append(one)
	slows[0] = 0
	await _cast_now(main, SkillDB.attack(ground, 1))
	var packed := await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	var patch: Field = battle.hazards[0] if not battle.hazards.is_empty() else null
	var struck := 0
	for one in pack:
		if one.hp == 5000 - tick and one.debuffs.has("Unsteady"):
			struck += 1
	_check(packed and patch != null and struck == pack.size() and slows[0] == pack.size() and patch.hitboxes.is_empty(),
		"FIELD: one beat strikes every target whose hurt circle touches the ellipse, however many there are (%d of %d were struck), and only then is the beat's hitbox spent" % [struck, pack.size()])

	# 跟着人物走的
	await _clear_field(main)
	var aura := SkillDB.attack(ground, 1)
	aura.follow = true
	aura.reach = 0.0
	await _cast_now(main, aura)
	var under := await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	var halo: Field = battle.hazards[0] if not battle.hazards.is_empty() else null
	var here: bool = halo != null and halo.global_position.distance_to(player.global_position) < 1.0
	player.global_position = _at(main, Vector2(300.0, 480.0))
	await _step(1)
	_check(under and here and halo != null and halo.global_position.distance_to(player.global_position) < 1.0, "FIELD: a patch with follow on stays under the player as they move")

	# Miss 的一下不上减益; 霸体的怪照样上(不进受击状态)
	await _clear_field(main)
	player.global_position = _at(main, Vector2(400.0, lane))
	var ghost2 := _spawn_monster(main, "mirage_slime", Vector2(520.0, lane))
	ghost2.max_hp = 5000
	ghost2.hp = 5000
	ghost2.evasion = 1000.0
	await _cast_now(main, SkillDB.attack(ground, 1))
	await _step(20)
	_check(ghost2.hp == 5000 and ghost2.debuffs.is_empty(), "FIELD DEBUFF: a strike that misses leaves no debuff")
	await _clear_field(main)
	var boss := _spawn_monster(main, "ogre_boss", Vector2(520.0, lane))
	boss.max_hp = 5000
	boss.hp = 5000
	await _cast_now(main, SkillDB.attack(ground, 1))
	await _step(20)
	_check(boss.debuffs.has("Unsteady") and is_equal_approx(boss.move_speed, 69.9) and boss.state != Entity.State.HURT and boss.hp == 5000 - tick,
		"FIELD DEBUFF: a super-armored monster takes the debuff too (116.5 -> 69.9) without ever flinching")
	await _drop(main)

	# 换房间: 飞行物 / 持续区域挂在旧房间的 World 里, 跟着旧房间一起没了
	main = await _spawn()
	await _game(main).enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells([Vector2i.ZERO, Vector2i.RIGHT], START, Vector2i.RIGHT))
	await _step(2)
	player = _player(main)
	battle = main.get_node("Battle")
	_pacify(main)
	player.global_position = _at(main, Vector2(400.0, lane))
	await _cast_now(main, SkillDB.attack(blade, 1))
	var thrown2 := await _until(func() -> bool: return not battle.hazards.is_empty(), 12)
	player._release(SkillDB.attack(ground, 1))
	_check(thrown2 and battle.hazards.size() == 2, "ROOM CHANGE: setup - a blade in the air and a patch on the ground in the starting room")
	_dungeon(main).jump_to(Vector2i.RIGHT)
	_pacify(main)
	await _step(3)
	_check(battle.hazards.is_empty(), "ROOM CHANGE: changing rooms takes the old room away, and with it everything a skill left in it")
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

# ---------------------------------------------------------------- 减益的规则
## 同名的减益不叠加(剩下的时间取长的, 属性换成新的), 不同名的叠在一起、各走各的钟; 无敌 / 死了的上不了, 死了清掉;
## 人物身上的减益和增益一个算法(并进能力, 到时间回去, 重生清掉)
func _test_debuffs() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	_pacify(main)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	await _step(3)
	var dummy := _spawn_monster(main, "ogre", Vector2(700.0, lane))
	dummy.max_hp = 5000
	dummy.hp = 5000
	var slow := {"name": "Test Slow", "time": 1.0, "stats": {"move_speed": -50.0}}
	var weak := {"name": "Test Weak", "time": 3.0, "stats": {"atk": -20.0}}
	_check(dummy.apply_debuff(slow, player) and dummy.apply_debuff(weak, player) and dummy.debuffs.size() == 2 and is_equal_approx(dummy.move_speed, 51.5)
		and dummy.attack_power == 80 and dummy.debuffs["Test Slow"]["source"] == player,
		"DEBUFF: two differently named debuffs stack (an ogre at 103 speed goes to 51.5, attack 100 goes to 80)")
	var again := {"name": "Test Slow", "time": 5.0, "stats": {"move_speed": -10.0}}
	_check(dummy.apply_debuff(again, player) and dummy.debuffs.size() == 2 and is_equal_approx(float(dummy.debuffs["Test Slow"]["left"]), 5.0) and is_equal_approx(dummy.move_speed, 92.7),
		"DEBUFF: the same debuff applied again does not stack - its clock starts over and the new numbers replace the old (5 s, slowed 10%)")
	await _step(70)
	var left0 := float(dummy.debuffs["Test Slow"]["left"])
	_check(dummy.apply_debuff(slow, player) and absf(float(dummy.debuffs["Test Slow"]["left"]) - left0) < 0.001 and is_equal_approx(dummy.move_speed, 51.5),
		"DEBUFF: a shorter reapplication does not cut the time left, but its numbers do replace the old ones (slowed 50% again)")
	await _step(130)
	_check(dummy.debuffs.size() == 1 and dummy.debuffs.has("Test Slow") and dummy.attack_power == 100 and is_equal_approx(dummy.move_speed, 51.5),
		"DEBUFF: each debuff keeps its own clock - the 3 s one is gone, the longer one is still on")
	await _step(140)
	_check(dummy.debuffs.is_empty() and is_equal_approx(dummy.move_speed, 103.0), "DEBUFF: ...and the last one comes off by itself")

	# 无敌的(起身期间)上不了; 死了的上不了、身上的也清掉
	dummy._enter_state(Entity.State.GET_UP)
	_check(not dummy.apply_debuff(weak, player), "DEBUFF: an invincible target (getting up) can't be debuffed")
	dummy.reset(dummy.global_position)
	dummy.apply_debuff(weak, player)
	dummy.die()
	_check(dummy.debuffs.is_empty() and not dummy.apply_debuff(slow, player), "DEBUFF: a dead target loses its debuffs and takes none")

	# 人物: 和增益一个算法, 并进能力; 到时间回去; 重生清掉
	await _clear_field(main)
	var source := _spawn_monster(main, "slime", Vector2(900.0, lane))
	var ap0 := player.attack_power
	var speed0 := player.move_speed
	var acc0 := player.accuracy
	var gear_speed := float(player.inventory.stat_totals().get("move_speed", 0.0))
	var gear_atk := int(player.inventory.stat_totals().get("atk", 0))
	_check(player.apply_debuff({"name": "Test Weakness", "time": 2.0, "stats": {"atk": -50, "move_speed": -50, "hit": 12}}, source)
		and player.attack_power == CharacterDB.scaled(CharacterDB.base_stat("attack", player.level) + gear_atk - 50, player.strength, "attack") and player.attack_power < ap0
		and is_equal_approx(player.move_speed, player._base_move_speed * (1.0 + (gear_speed - 50.0) / 100.0)) and player.move_speed < speed0
		and is_equal_approx(player.accuracy, acc0 + 12.0) and is_equal_approx(float(player.stat_bonuses["move_speed"]), gear_speed - 50.0),
		"PLAYER DEBUFF: on the player a debuff works like a buff with negative numbers - attack, move speed and hit rate go into the stats (slower by half, hit rate +12)")
	await _step(125)
	_check(player.debuffs.is_empty() and player.attack_power == ap0 and is_equal_approx(player.move_speed, speed0) and is_equal_approx(player.accuracy, acc0),
		"PLAYER DEBUFF: when the time is up everything is back")
	player.apply_debuff({"name": "Test Weakness", "time": 30.0, "stats": {"atk": -50}}, source)
	_check(player.attack_power < ap0, "PLAYER DEBUFF: setup - weakened again, for 30 s")
	player.reset(player.global_position)
	_check(player.debuffs.is_empty() and player.attack_power == ap0, "PLAYER DEBUFF: respawning clears it at once")
	await _drop(main)

# ---------------------------------------------------------------- 召唤物
## 召出来站在人物这边, 照抄施放那一下的人物的攻击 / 暴击 / 命中 / 等级; 自己找怪打, 打死怪的经验照常给人物; 会被怪打中、会死,
## 死了不留东西; 同时最多两只, 超了最早的消失; 到时间消失, 人物死了跟着消失, 换房间跟着走; 没有目标就跟着人物
func _test_summons() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var book := player.skills
	player.level = 20   # 满级(30)拿不到经验, 这里要能拿到
	book.add_sp(1000)
	book.learn("phantom_double", 20)
	book.set_slot(0, "phantom_double")
	_pacify(main)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var exp0 := player.exp
	# 史莱姆站远一点: 它死了撒一地的金币会自动飞进 261 px 内的人物口袋(金币走近了自动捡),
	# 离人物太近的话"死了不留东西"那一查会偶发地少一堆金币
	var slime := _spawn_monster(main, "slime", Vector2(880.0, lane))
	slime.max_hp = 5000
	slime.hp = 5000
	var dmg := roundi(12.0 * float(player.attack_power) / 100.0)
	var taken := [0]
	slime.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: taken[0] += 1)
	var hits: Array = []
	battle.hit_landed.connect(func(a: Entity, _t: Entity, _h: Hitbox, _n: int) -> void: hits.append(a))

	# 召出来: 0.2 秒那一下, 人物身后多出一个队伍 = 人物的怪
	_check(player.try_cast(0) and player.summons_of("phantom_double").is_empty(), "SUMMON: casting Phantom Double starts the cast motion; nothing is called yet")
	var called := await _until(func() -> bool: return not player.summons_of("phantom_double").is_empty(), 20)
	var living := player.summons_of("phantom_double")
	var s: Summon = living[0] if not living.is_empty() else null
	_check(called and s != null and s is Summon and s.get_parent() == player.get_parent() and s.team == Entity.Team.PLAYER and s.master == player and s.skill == "phantom_double"
		and s.def.id == "shadow_clone" and s.tag == null and s.level == player.level and s.max_hp == 80 and s.hp == 80 and s.attack_power == player.attack_power
		and s.crit_rate == player.crit_rate and s.accuracy == player.accuracy and s.life > 11.5 and battle.entities.has(s)
		and s.global_position.x < player.global_position.x and is_equal_approx(s.global_position.y, player.global_position.y + 33.0),
		"SUMMON: at 0.2 s a Shadow Clone appears behind the player, on the player's team, registered like any fighter - with the player's level / attack / crit / accuracy and 12 s of life")

	# 它自己找怪打: 走过去、同格了出手, 伤害按人物的攻击力算(12%); 打中了是人物这边打的(物理的那一套数字), 不涨人物的特殊能力条
	var aura0 := player.special
	var fought := await _until(func() -> bool: return taken[0] > 0, 150)
	var number := _floating_node(main, "-%d" % dmg)
	_check(fought and slime.hp == 5000 - dmg and hits == [s] and is_equal_approx(player.special, aura0) and number != null and number.digits == DigitDB.PHYSICAL,
		"SUMMON: the clone walks up to the monster, lines up with its lane and strikes it for 12%% of the player's attack power (%d); the number is the physical digit set like the character's own hits, the gauge does not move" % dmg)
	var power0 := s.attack_power
	player.attack_power += 100
	_check(s.attack_power == power0, "SUMMON: the clone keeps the attack it was called with - the player's stats changing later do not reach it")
	player.attack_power -= 100

	# 打死了怪: 经验照常给人物
	slime.hp = 1
	var killed := await _until(func() -> bool: return slime.is_dead(), 150)
	_check(killed and player.exp == exp0 + CharacterDB.monster_exp(5, 1, 20), "SUMMON: a monster the clone kills gives the player its exp as usual")

	# 它会被怪打中、会死; 死了不留东西
	s.ai_enabled = false
	s.global_position = _at(main, Vector2(600.0, lane))
	var ogre := _spawn_monster(main, "ogre", Vector2(660.0, lane))
	ogre.facing = -1
	var hp0 := s.hp
	ogre.start_attack(ogre.attack)
	var hurt := await _until(func() -> bool: return s.hp < hp0, 40)
	_check(hurt and s.hp == hp0 - 18 and s.state == Entity.State.HURT, "SUMMON: a monster's attack can hit a clone - it has HP like anyone else")
	var exp1 := player.exp
	var drops0 := _ground(s.get_parent()).size() + _piles(s.get_parent()).size()
	s.take_hit(player, Hitbox.new(player, _lethal_def()))
	_check(s.is_dead() and not player.summons_of("phantom_double").has(s), "SUMMON: a beaten clone dies like anything else and no longer counts as out")
	var gone := await _until_freed(s, 200)
	_check(gone and player.exp == exp1 and _ground(ogre.get_parent()).size() + _piles(ogre.get_parent()).size() == drops0,
		"SUMMON: a clone that dies leaves nothing behind - no exp, no loot")

	# 同时最多两只: 第三只出来时最早的那只消失
	await _clear_field(main)
	var seg := SkillDB.attack(SkillDB.skill("phantom_double"), 1)
	player._release(seg)
	player._release(seg)
	var pair := player.summons_of("phantom_double")
	var first: Summon = pair[0]
	_check(pair.size() == 2 and pair[1] != first, "SUMMON: two clones can be out at once (the skill's max)")
	player._release(seg)
	pair = player.summons_of("phantom_double")
	_check(pair.size() == 2 and not pair.has(first) and first.is_gone() and is_instance_valid(first), "SUMMON: calling a third one sends the oldest away")
	var faded := await _until_freed(first, 60)
	_check(faded and player.summons_of("phantom_double").size() == 2, "SUMMON: the one sent away fades out and is freed")

	# 到时间消失
	var two := player.summons_of("phantom_double")
	var timed: Summon = two[0]
	timed.life = 0.05
	await _step(6)
	var expiring: bool = timed.is_gone() and timed.life <= 0.0
	var vanished := await _until_freed(timed, 60)
	_check(expiring and vanished and player.summons_of("phantom_double").size() == 1, "SUMMON: when its time is up a clone fades away on its own")

	# 没有要打的: 走回人物身边, 离得近就站着
	var lone: Summon = player.summons_of("phantom_double")[0]
	lone.global_position = player.global_position + Vector2(300.0, 0.0)
	await _step(2)
	_check(lone.state == Entity.State.MOVE and lone.velocity.x < 0.0, "SUMMON: with nothing to fight a clone walks back to its master")
	var close := await _until(func() -> bool: return lone.velocity == Vector2.ZERO, 200)
	_check(close and lone.global_position.distance_to(player.global_position) <= Summon.FOLLOW_GAP + 1.0, "SUMMON: ...and waits nearby")

	# 人物死了: 跟着消失
	player.die()
	await _step(2)
	_check(lone.is_gone(), "SUMMON: when the player dies the clones go with them")
	await _step(105)   # 等 Game 的复活计时器到点, 免得它等一会儿去碰已经释放的场景
	_check(not player.is_dead() and player.summons_of("phantom_double").is_empty(), "SUMMON: the player comes back without them")
	await _drop(main)

	# 换房间: 召唤物跟着人物过去
	main = await _spawn()
	await _game(main).enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells([Vector2i.ZERO, Vector2i.RIGHT], START, Vector2i.RIGHT))
	await _step(2)
	player = _player(main)
	battle = main.get_node("Battle")
	_pacify(main)
	player._release(seg)
	var follow: Summon = player.summons_of("phantom_double")[0]
	follow.ai_enabled = false
	_dungeon(main).jump_to(Vector2i.RIGHT)
	_pacify(main)
	await _step(3)
	_check(follow.get_parent() == player.get_parent() and follow.arena == player.arena and follow.global_position.distance_to(player.global_position) < 80.0,
		"SUMMON: a clone follows its master into the next room")
	await _drop(main)

# ---------------------------------------------------------------- 空中技能
## 配了 air 的技能空中能放(没配的和原来一样不放): hover 的施放期间停在空中、动作播完接着落, 空中放出来的飞行物飞在空中;
## cast 照常下落, land 很快落地, only 只能在空中放; 悬停的时候挨了一下照常掉下去
func _test_air_skills() -> void:
	_probe_moves(["flying_blade"])
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var book := player.skills
	player.level = 30
	book.add_sp(1000)
	book.learn("flying_blade", 30)
	book.learn("rising_slash", 30)
	book.set_slot(0, "flying_blade")
	book.set_slot(1, "rising_slash")
	_pacify(main)
	var lane := 480.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var blade := SkillDB.skill("flying_blade")
	var weak := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0})
	var jump := func() -> void:
		Input.action_press("jump")
		await _step(1)
		Input.action_release("jump")

	# 没配 air 的(升龙斩)空中还是不放, 资源不动; 配了 hover 的(飞刃)空中能放
	await jump.call()
	await _step(3)
	_check(player.is_airborne() and not player.try_cast(1) and player.state != Entity.State.ATTACK and book.cooldown_left("rising_slash") == 0.0,
		"AIR: in mid-air a skill without air (Rising Slash) still cannot be cast - no cooldown starts")
	var h0 := player.height
	_check(player.try_cast(0) and player.state == Entity.State.ATTACK and player.anim.animation == "attack_air" and player._hover, "AIR: a skill with \"air\": \"hover\" can be cast in mid-air")
	await _step(12)
	_check(is_equal_approx(player.height, h0) and player.vz == 0.0 and player.is_airborne() and player.state == Entity.State.ATTACK,
		"AIR: while casting it the player hangs at the height the cast began at (%.0f px) instead of falling" % h0)
	var thrown := await _until(func() -> bool: return not battle.hazards.is_empty(), 6)
	var high: Projectile = battle.hazards[0] if not battle.hazards.is_empty() else null
	_check(thrown and high != null and is_equal_approx(high.height, h0) and h0 > 20.0 and high.hitboxes[0].world_rect().end.y < player.global_position.y - h0,
		"AIR: the blade thrown in mid-air flies at the player's height, above the ground")
	_check(high != null and is_equal_approx(high._draw_y(), -h0 - 93.5),
		"AIR: ...and it is drawn up there too (the picture follows the hit box's height, not the ground)")

	# 落回地面之后再来一遍: 这回跳到半空放, 让刀从矮的史莱姆头上越过、砍在后面高个子的食人魔身上
	await _until(func() -> bool: return battle.hazards.is_empty(), 90)
	await _until(func() -> bool: return not player.is_airborne() and player.state != Entity.State.ATTACK, 90)
	await _step(20)
	var low := _spawn_monster(main, "slime", Vector2(640.0, lane))
	low.max_hp = 5000
	low.hp = 5000
	var tall := _spawn_monster(main, "ogre", Vector2(760.0, lane))
	tall.max_hp = 5000
	tall.hp = 5000
	var dmg := roundi(45.0 * float(player.attack_power) / 100.0)
	book._cooldowns.clear()
	await jump.call()
	var rising := await _until(func() -> bool: return player.height >= 70.0, 30)
	var h1 := player.height
	_check(rising and player.try_cast(0) and h1 >= 70.0 and h1 < 100.0, "AIR: setup - cast again part-way up a jump (%.0f px)" % h1)
	var cut := await _until(func() -> bool: return tall.hp < 5000, 80)
	_check(cut and low.hp == 5000 and tall.hp == 5000 - dmg, "AIR: a blade thrown from up high sails over a low slime and cuts the tall ogre behind it")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 40)
	_check(player.is_airborne() and player.state == Entity.State.JUMP and player.height < h1 and not player._hover, "AIR: once the motion has played out the player falls again")
	var landed := await _until(func() -> bool: return not player.is_airborne(), 120)
	_check(landed and player.height == 0.0 and player.state != Entity.State.JUMP, "AIR: ...and lands as usual")

	# 地面上放: 和普通的技能一样
	await _step(20)
	book._cooldowns.clear()
	_check(player.try_cast(0) and not player.is_airborne(), "AIR: on the ground the same skill is cast like any other")
	var low_thrown := await _until(func() -> bool: return not battle.hazards.is_empty(), 12)
	_check(low_thrown and player.height == 0.0 and player.vz == 0.0 and battle.hazards[0].height == 0.0, "AIR: nothing lifts the player - the blade flies low")

	# cast: 空中能放, 施放期间照常往下落
	await _until(func() -> bool: return battle.hazards.is_empty() and player.state != Entity.State.ATTACK, 90)
	blade.air = SkillDef.AIR_CAST
	await jump.call()
	await _step(22)   # 过了最高点、正在往下掉的时候
	var h2 := player.height
	player.start_attack(SkillDB.attack(blade, 1))
	await _step(6)
	_check(player.state == Entity.State.ATTACK and player.height < h2 - 5.0 and not player._hover, "AIR: with \"air\": \"cast\" the skill goes off in the air and the player keeps falling while casting")
	await _until(func() -> bool: return not player.is_airborne() and player.state != Entity.State.ATTACK, 120)

	# land: 一放就很快落地, 落地之后动作接着播完
	blade.air = SkillDef.AIR_LAND
	await _step(10)
	await jump.call()
	await _step(10)
	_check(player.height > 60.0, "AIR: setup - high up again")
	player.start_attack(SkillDB.attack(blade, 1))
	var quick := await _until(func() -> bool: return not player.is_airborne(), 12)
	_check(quick and player.vz == 0.0 and player.state == Entity.State.ATTACK and player.attack_time < 0.4, "AIR: with \"air\": \"land\" the player drops to the ground in a few frames while the motion is still playing")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 40)
	_check(not player.is_airborne() and player.state != Entity.State.JUMP, "AIR: ...and the cast ends on the ground")

	# only: 只能在空中放——地面上不放(不扣蓝、不进冷却), 空中放得出来
	blade.air = SkillDef.AIR_ONLY
	await _step(10)
	book._cooldowns.clear()
	var mp0: float = player.mp
	_check(not player.try_cast(0) and player.state != Entity.State.ATTACK and book.cooldown_left("flying_blade") == 0.0 and player.mp >= mp0,
		"AIR: with \"air\": \"only\" the skill is refused on the ground (no MP, no cooldown)")
	await jump.call()
	await _step(3)
	_check(player.try_cast(0) and player.state == Entity.State.ATTACK and book.cooldown_left("flying_blade") > 5.0, "AIR: ...and goes off in the air")

	# 悬停的动作里挨了一下: 照常掉下去
	blade.air = SkillDef.AIR_HOVER
	await _until(func() -> bool: return not player.is_airborne() and player.state != Entity.State.ATTACK, 150)
	await _step(30)
	var bully := _spawn_monster(main, "slime", Vector2(900.0, lane))
	book._cooldowns.clear()
	await jump.call()
	await _step(10)
	_check(player.try_cast(0) and player._hover, "AIR: setup - hanging in a cast again")
	await _step(6)
	var h3 := player.height
	player.take_hit(bully, Hitbox.new(bully, weak))
	await _step(6)
	_check(player.state == Entity.State.HURT and player.height < h3 and not player._hover, "AIR: getting hit out of a hanging cast drops the player as usual")
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 150)

	# 还原成真正的配置(上面改过它的 air)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.skill("flying_blade").air == SkillDef.AIR_HOVER, "AIR: the real skill table is back, Flying Blade hovering")
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

# ---------------------------------------------------------------- 放出去的东西在提示框里
## 技能栏上放出去的东西: 飞行物只有伤害, 持续区域多出持续时间 / 节拍 / 减益, 召唤物是召唤的是谁 / 存在多久 / 同时几只;
## 空中技能多一行说空中能放
func _test_objects_ui() -> void:
	_probe_moves(["flying_blade", "searing_ground"])
	var main := await _spawn()
	var player := _player(main)
	var book := player.skills
	var ui: CanvasLayer = main.get_node("SkillUI")
	var ids := ["flying_blade", "searing_ground", "phantom_double", "rising_slash"]
	player.level = 30
	book.add_sp(1000)
	for id in ids:
		book.learn(id, 30)
	for i in ids.size():
		book.set_slot(i, ids[i])
	await _step(2)
	var center := func(i: int) -> Vector2:
		return ui.bar_slot(i).get_global_rect().get_center()
	await _mouse_move(center.call(0))
	var rows := _tooltip_rows(ui)
	_check(rows.get("Usable in the air") == "hangs in the air while casting" and rows.get("Damage") == "45%  (53%)" and not rows.has("Debuff") and not rows.has("Interval"),
		"OBJECT UI: the tooltip of an air skill says it can be cast in the air and hangs there; a shot has no duration or debuff rows")
	await _mouse_move(center.call(1))
	rows = _tooltip_rows(ui)
	_check(rows.get("Debuff") == "Unsteady: Physical Attack -10  (-11), Move Speed -40%  (-42%)  ·  2 s  (2.2 s)" and rows.get("Interval") == "0.5 s"
		and rows.get("Duration") == "3 s  (3.1 s)" and rows.get("Damage") == "4%  (5%)",
		"OBJECT UI: the tooltip of a field shows its damage per strike, how long it lasts, its beat and the debuff it leaves")
	await _mouse_move(center.call(2))
	rows = _tooltip_rows(ui)
	_check(rows.get("Summons") == "Shadow Clone" and rows.get("Duration") == "12 s  (14 s)" and rows.get("At most") == "2 at once" and not rows.has("Damage")
		and not rows.has("Knockdown") and not rows.has("Usable in the air"),
		"OBJECT UI: the tooltip of a summon names the creature, its life span and how many may be out - no damage, knockdown or air rows")
	await _mouse_move(center.call(3))
	rows = _tooltip_rows(ui)
	_check(not rows.has("Usable in the air") and not rows.has("Only usable in the air") and not rows.has("Debuff"), "OBJECT UI: an ordinary ground skill says nothing about the air")
	await _mouse_move(OUTSIDE)
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

# ---------------------------------------------------------------- 暴击 / 命中 / 回避 / 施放速度
## character.json 的 combat、怪物表的 crit / hit / evasion、装备的暴击 / 命中 / 回避 / 施放速度、技能的 speed: 读出来的值; 写坏了会报出来;
## 命中率的算法(命中率 - 回避率 - 等级压制)、Miss、暴击(物理 / 魔法分开、伤害 x 1.5 起)、动作跟攻速还是施放速度; 界面上跟着变的几处
func _test_crit_accuracy() -> void:
	# ---- 配置(真正的表)
	CharacterDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	SkillDB.ensure_loaded()
	ItemDB.ensure_loaded()
	var clean := CharacterDB.errors.is_empty() and MonsterDB.errors.is_empty() and SkillDB.errors.is_empty() and ItemDB.errors.is_empty()
	_check(clean and CharacterDB.base_crit() == 0.0 and CharacterDB.base_crit(true) == 0.0 and CharacterDB.crit_damage() == 150.0,
		"COMBAT CONFIG: the character's base critical rates are 0 (physical and magic alike), a critical hit deals 150%% of the damage  %s" % str(CharacterDB.errors))
	_check(CharacterDB.hit_suppression(-3) == 0.0 and CharacterDB.hit_suppression(0) == 0.0 and CharacterDB.hit_suppression(5) == 0.0 and CharacterDB.hit_suppression(6) == 1.0
		and CharacterDB.hit_suppression(15) == 10.0 and CharacterDB.hit_suppression(35) == 30.0 and CharacterDB.hit_suppression(60) == 30.0,
		"COMBAT CONFIG: a monster up to 5 levels above the character costs no accuracy, beyond that 1 per level (6 levels: 1, 15 levels: 10), never more than 30")
	var mirage := MonsterDB.monster("mirage_slime")
	var slime_def := MonsterDB.monster("slime")
	_check(mirage != null and mirage.crit == 20.0 and mirage.evasion == 30.0 and mirage.accuracy == 0.0 and slime_def.evasion == 0.0 and slime_def.crit == 0.0
		and MonsterDB.monster("ogre_boss").accuracy == 0.0, "MONSTER CONFIG: crit / evasion / hit are read from a monster's entry (the mirage slime: 20% crit, 30% evasion); the other monsters have none")
	var spawned := MonsterDB.spawn("mirage_slime")
	var applied: bool = spawned != null and spawned.crit_rate == 20.0 and spawned.magic_crit_rate == 20.0 and spawned.evasion == 30.0 and spawned.accuracy == 0.0
	if spawned != null:
		spawned.free()
	_check(applied, "MONSTER CONFIG: a spawned monster carries its entry's crit (physical and magic alike), evasion and hit rate")
	_check(SkillDB.skill("wave_slash").speed == SkillDef.SPEED_CAST and SkillDB.skill("war_cry").speed == SkillDef.SPEED_CAST
		and SkillDB.skill("rising_slash").speed == SkillDef.SPEED_ATTACK and SkillDB.skill("second_wind").speed == SkillDef.SPEED_ATTACK,
		"SKILL CONFIG: a skill's \"speed\": \"cast\" makes it follow Casting Speed (Wave Slash, War Cry); without it a skill follows Attack Speed")
	var ring := ItemDB.item("falcon_ring")
	_check(ring != null and ring.stats == {"crit": 5.0, "mcrit": 3.0, "crit_dmg": 10.0, "hit": 4.0, "evasion": 2.0, "cast_speed": 5.0} and not ring.monster_drop,
		"ITEM CONFIG: gear can carry crit / mcrit / crit_dmg / hit / evasion / cast_speed (the test ring has a little of each and never drops)")
	_check(ItemDB.format_stat("crit", 5.0) == "+5%" and ItemDB.format_stat("evasion", -2.0) == "-2%" and ItemDB.format_stat("cast_speed", 25.0) == "+25%",
		"ITEM CONFIG: the new stats print like the other percentage stats (+5% / -2%)")

	# 写坏的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	data["combat"] = {
		"crit": {"physical": -1, "magic": "lots", "damage": 0, "luck": 1},
		"accuracy": {"gap": {"free": -2, "per_level": -1, "max": "lots"}, "extra": 1},
		"luck": 1,
	}
	CharacterDB._reset()
	CharacterDB._parse(data)
	CharacterDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := CharacterDB.errors
	_check(bad.size() == 9 and _reports(bad, "combat.crit.physical") and _reports(bad, "combat.crit.magic") and _reports(bad, "combat.crit.damage 要 > 0")
		and _reports(bad, "combat.crit 里有不认识的字段 'luck'") and _reports(bad, "combat.accuracy.gap.free") and _reports(bad, "combat.accuracy.gap.per_level")
		and _reports(bad, "combat.accuracy.gap.max") and _reports(bad, "combat.accuracy 里有不认识的字段 'extra'") and _reports(bad, "里有不认识的字段 'luck'"),
		"COMBAT VALIDATION: every problem in a broken combat block is reported (negative / non-numeric rates, a zero damage base, unknown fields; expected 9)  %s" % str(bad))
	_check(CharacterDB.base_crit() == 0.0 and CharacterDB.base_crit(true) == 0.0 and CharacterDB.crit_damage() == 150.0 and CharacterDB.hit_suppression(40) == 0.0,
		"COMBAT VALIDATION: broken values fall back to usable ones (no base crit, 150% critical damage, no level suppression)")
	data["combat"] = "nope"
	CharacterDB._reset()
	CharacterDB._parse(data)
	CharacterDB._loaded = true
	_check(CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat 不是一个对象") and CharacterDB.crit_damage() == 150.0, "COMBAT VALIDATION: a combat block that is not an object counts as no rules at all")
	data.erase("combat")
	CharacterDB._reset()
	CharacterDB._parse(data)
	CharacterDB._loaded = true
	_check(CharacterDB.errors.is_empty() and CharacterDB.base_crit() == 0.0 and CharacterDB.crit_damage() == 150.0 and CharacterDB.hit_suppression(30) == 0.0, "COMBAT VALIDATION: leaving the block out is fine - the same defaults")
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [{"id": "v_slime", "name": "V Slime", "scene": "res://scenes/slime.tscn", "hp": 10, "cost": 10, "crit": -5, "hit": "x", "evasion": true}]})
	MonsterDB._loaded = true
	bad = MonsterDB.errors
	_check(bad.size() == 3 and _reports(bad, "的 crit(暴击率)") and _reports(bad, "的 hit(命中率)") and _reports(bad, "的 evasion(回避率)")
		and MonsterDB.monster("v_slime").crit == 0.0 and MonsterDB.monster("v_slime").accuracy == 0.0 and MonsterDB.monster("v_slime").evasion == 0.0,
		"MONSTER VALIDATION: a negative crit, a non-numeric hit rate and a boolean evasion are each reported and become 0  %s" % str(bad))
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	SkillDB._reset()
	SkillDB._parse({
		"basic": {"ground": [{}], "air": {}},
		"skills": [
			{"id": "v_fast", "name": "Fast", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "speed": "fast", "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}]},
			{"id": "v_slow", "name": "Slow", "type": "buff", "icon": "res://icon.svg", "pos": [1, 0], "speed": "cast", "time": 5, "stats": {"atk": 3}},
		],
	})
	SkillDB._loaded = true
	_check(SkillDB.errors.size() == 1 and _reports(SkillDB.errors, "技能 'v_fast' 的 speed 只能是 attack") and SkillDB.skill("v_fast").speed == SkillDef.SPEED_ATTACK
		and SkillDB.skill("v_slow").speed == SkillDef.SPEED_CAST, "SKILL VALIDATION: a speed other than attack / cast is reported and falls back to attack speed  %s" % str(SkillDB.errors))
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty() and CharacterDB.errors.is_empty(), "VALIDATION: the real tables load again after the broken ones")

	# ---- 命中率: 100 + 自己的命中率 - 目标的回避率, 夹在 0 ~ 100
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var slime := _spawn_monster(main, "slime", Vector2(700, 464))
	player.global_position = _at(main, Vector2(620, 464))
	player.facing = 1
	var chance := player.hit_chance(slime) == 100.0 and slime.hit_chance(player) == 100.0
	slime.evasion = 30.0
	chance = chance and player.hit_chance(slime) == 70.0
	player.accuracy = 25.0
	chance = chance and player.hit_chance(slime) == 95.0
	player.accuracy = 500.0
	chance = chance and player.hit_chance(slime) == 100.0
	player.accuracy = 0.0
	slime.evasion = 150.0
	chance = chance and player.hit_chance(slime) == 0.0
	_check(chance, "ACCURACY: chance to hit = 100 + hit rate - evasion (nothing added: 100; 30 evasion: 70; 25 hit rate: 95), kept within 0 ~ 100")
	# 等级压制: 怪比人物高 5 级以内不扣, 再每级扣 1, 最多 30; 堆命中率抵得回来
	slime.evasion = 0.0
	player.level = 10
	slime.level = 15
	var suppressed := player.hit_chance(slime) == 100.0
	slime.level = 18
	suppressed = suppressed and player.hit_chance(slime) == 97.0
	slime.level = 60
	suppressed = suppressed and player.hit_chance(slime) == 70.0
	player.accuracy = 30.0
	suppressed = suppressed and player.hit_chance(slime) == 100.0
	player.accuracy = 12.0
	suppressed = suppressed and player.hit_chance(slime) == 82.0
	player.accuracy = 0.0
	slime.level = 4
	suppressed = suppressed and player.hit_chance(slime) == 100.0
	# 怪打人物不吃等级压制: 只看人物的回避率
	player.level = 1
	slime.level = 60
	suppressed = suppressed and slime.hit_chance(player) == 100.0
	player.evasion = 12.0
	suppressed = suppressed and slime.hit_chance(player) == 88.0
	player.evasion = 0.0
	slime.level = 1
	_check(suppressed, "ACCURACY: fighting a monster above your level costs accuracy (5 levels: none, 8: 3, 50: the cap of 30) and hit rate buys it back; a monster attacking the character is never suppressed - only the character's evasion counts")
	# 装备给的: 猎鹰之戒(暴击 5 / 魔法暴击 3 / 暴击伤害 10 / 命中 4 / 回避 2 / 施放速度 5)
	slime.evasion = 30.0
	player.inventory.add(ring)
	player.inventory.equip_from(_ref_of(player.inventory, "falcon_ring"))
	var geared := player.crit_rate == 5.0 and player.magic_crit_rate == 3.0 and player.crit_damage == 10.0 and player.accuracy == 4.0 and player.evasion == 2.0
	geared = geared and is_equal_approx(player.cast_speed, 1.05) and is_equal_approx(player.attack_speed, 1.0) and player.hit_chance(slime) == 74.0
	geared = geared and player.inventory.stat_totals().get("crit") == 5.0 and player.stat_bonuses.get("cast_speed") == 5.0
	_check(geared, "GEAR: the ring's crit / mcrit / crit_dmg / hit / evasion land on the character, its Casting Speed goes up 5% while Attack Speed stays (so the hit chance against 30% evasion is 74)")
	# 增益给的(可以带小数、可以是负的); 到时间就没了
	var focus := SkillDef.new()
	focus.id = "test_focus"
	focus.display_name = "Test Focus"
	focus.type = SkillDef.Type.BUFF
	focus.buff_time.base = 10.0
	var plus := SkillDef.Scaled.new()
	plus.base = 7.5
	var minus := SkillDef.Scaled.new()
	minus.base = -2.0
	var haste := SkillDef.Scaled.new()
	haste.base = 20.0
	focus.stats = {"crit": plus, "evasion": minus, "cast_speed": haste}
	player._apply_buff(focus, 1)
	_check(player.crit_rate == 12.5 and player.evasion == 0.0 and is_equal_approx(player.cast_speed, 1.25) and is_equal_approx(player.attack_speed, 1.0),
		"BUFF: a buff's crit (+7.5), evasion (-2) and casting speed (+20) are added the same way (Casting Speed 1.25, Attack Speed still untouched)")
	player._tick_buffs(11.0)
	_check(player.crit_rate == 5.0 and player.evasion == 2.0 and is_equal_approx(player.cast_speed, 1.05), "BUFF: when it runs out every one of those goes with it")
	# 配置里的基础暴击率 / 基数是刷新能力的时候读的
	data["combat"] = {"crit": {"physical": 3, "magic": 7, "damage": 200}}
	CharacterDB._reset()
	CharacterDB._parse(data)
	CharacterDB._loaded = true
	player._refresh_stats()
	var bases := player.crit_rate == 8.0 and player.magic_crit_rate == 10.0 and is_equal_approx(player.crit_multiplier(), 2.1)
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	player._refresh_stats()
	bases = bases and player.crit_rate == 5.0 and player.magic_crit_rate == 3.0 and is_equal_approx(player.crit_multiplier(), 1.6) and CharacterDB.errors.is_empty()
	_check(bases, "CRIT: base critical rates and the damage base come from the config and are read whenever the stats are refreshed (3 / 7 / 200% -> back to 0 / 0 / 150%)")

	# ---- Miss: 判定框碰到了, 命中率没掷过
	slime.evasion = 1000.0
	slime.max_hp = 2000
	slime.hp = 2000
	player.global_position = _at(main, Vector2(620, 464))
	player.facing = 1
	var misses: Array = []
	var lands: Array = []
	var slime_hurts: Array = []
	var player_hurts: Array = []
	battle.hit_missed.connect(func(a: Entity, t: Entity, hb: Hitbox) -> void: misses.append([a, t, hb]))
	battle.hit_landed.connect(func(a: Entity, t: Entity, hb: Hitbox, d: int) -> void: lands.append([a, t, hb, d]))
	slime.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: slime_hurts.append(1))
	player.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: player_hurts.append(1))
	var hp0 := slime.hp
	var sp0 := player.special
	await _step(2)
	player.start_attack(player.basic_combo[0])
	await _step(8)   # 判定第 6 帧起生效
	var gray := _floating_node(main, "Miss")
	_check(slime.hp == hp0 and slime.state != Entity.State.HURT and player.hitstop == 0.0 and slime_hurts.is_empty() and lands.is_empty(), "MISS: a hit box touching a target it cannot hit does nothing - no damage, no hurt state, no hitstop, no hit_landed / hit_taken")
	_check(misses.size() == 1 and misses[0][0] == player and misses[0][1] == slime and battle.misses_dealt == 1 and battle.hits_dealt == 0 and gray != null and gray.color == Color("c8d0e0")
		and player.special == sp0, "MISS: it is reported once (hit_missed), a grey Miss floats over the target, the battle space counts it, and the attacker's special gauge does not rise")
	await _step(1)   # 面板每帧写: 等一帧再读
	var counted := _hud_label(main, "dodge") == "Missed  1      dodged  0"
	await _step(24)  # 判定窗口剩下的几帧 + 动作播完
	_check(counted and battle.misses_dealt == 1 and battle.hits_dealt == 0 and player.state != Entity.State.ATTACK, "MISS: the status panel counts it (Missed 1), and the same hit box does not roll again on its next frames against the same target")
	# 多段: 每一段是新判定框, 各掷各的; 直接调 take_hit 不掷骰, 必中
	var two := AttackDef.make({"duration": 0.5, "active_from": 0.05, "active_to": 0.1, "box": Rect2(4, 0, 104, 124), "damage": 5, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	two.segments.append(AttackDef.make({"active_from": 0.2, "active_to": 0.25, "box": Rect2(4, 0, 104, 124), "damage": 5, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0}))
	player.start_attack(two)
	await _step(20)
	var per_segment := battle.misses_dealt == 3 and battle.hits_dealt == 0 and misses.size() == 3
	var direct := slime.damage_taken(Hitbox.new(player, two))
	slime.take_hit(player, Hitbox.new(player, two))
	_check(per_segment and slime.hp == hp0 - direct and battle.misses_dealt == 3, "MISS: every segment of a multi-hit attack rolls on its own (two more misses); take_hit called directly never misses and is never counted")
	await _step(15)
	# 掷骰跟着命中率走
	seed(2024)
	slime.evasion = 54.0
	var won := 0
	for i in 400:
		won += 1 if battle.roll_hit(player, slime) else 0
	slime.evasion = 0.0
	var every := true
	for i in 50:
		every = every and battle.roll_hit(player, slime)
	slime.evasion = 1000.0
	var never := true
	for i in 50:
		never = never and not battle.roll_hit(player, slime)
	randomize()
	slime.evasion = 0.0
	_check(won > 150 and won < 250 and every and never, "ACCURACY: the roll follows the chance (50%% against 54%% evasion: %d of 400 rolls), a sure hit always hits, a hopeless one never does" % won)

	# ---- 暴击: 打中了再掷; 物理 / 魔法分开; 伤害 = 减完防御的 x 1.5(+暴击伤害的加成)
	slime.hp = hp0
	var phys := Hitbox.new(player, player.basic_combo[0])
	var spell := Hitbox.new(player, AttackDef.make({"damage": 40, "magic": true}))
	player.crit_rate = 0.0
	player.magic_crit_rate = 0.0
	player.crit_damage = 0.0
	var plain := slime.damage_taken(phys)
	var crit_ok := player.crit_chance(phys) == 0.0 and player.crit_chance(spell) == 0.0 and slime.crit_chance(Hitbox.new(slime, slime.attack)) == 0.0
	player.crit_rate = 15.0
	player.magic_crit_rate = 7.0
	crit_ok = crit_ok and player.crit_chance(phys) == 15.0 and player.crit_chance(spell) == 7.0
	player.crit_damage = 10.0
	crit_ok = crit_ok and slime.damage_taken(phys, true) == roundi(float(plain) * 1.6) and slime.damage_taken(phys) == plain
	_check(crit_ok, "CRIT: physical and magic damage each roll on their own critical rate; a critical hit deals (150 + the critical damage bonus)% of what is left after defense (x1.6 with +10)")
	player.crit_rate = 100.0
	player.crit_damage = 0.0
	lands.clear()
	player.start_attack(player.basic_combo[0])
	await _step(8)
	var dealt := roundi(float(plain) * 1.5)
	var hitbox: Hitbox = lands[0][2] if lands.size() == 1 else null
	var big := _floating_node(main, "-%d" % dealt)
	var tag := _floating_node(main, "CRITICAL")
	_check(lands.size() == 1 and slime.hp == hp0 - dealt and hitbox != null and hitbox.is_crit(slime) and tag != null and tag.font_size == 22
		and big != null and big.digits == DigitDB.PHYSICAL and big.font_size == 72, "CRIT: in battle a critical hit deals x1.5, the hit box remembers that target was crit, and the damage number is enlarged (72 px digits against the usual 48, the physical set) with CRITICAL above it  [hp %d, want %d]" % [slime.hp, hp0 - dealt])
	await _step(40)
	# 霸体的目标挨暴击一样算
	slime.global_position = _at(main, Vector2(980, 464))
	var boss := _spawn_monster(main, "ogre_boss", Vector2(700, 464))
	boss.max_hp = 2000
	boss.hp = 2000
	var boss_plain := boss.damage_taken(Hitbox.new(player, player.basic_combo[0]))
	lands.clear()
	player.start_attack(player.basic_combo[0])
	await _step(8)
	_check(lands.size() == 1 and boss.hp == 2000 - roundi(float(boss_plain) * 1.5) and boss.state != Entity.State.HURT and lands[0][2].is_crit(boss), "CRIT: a super-armored target takes the critical damage all the same and keeps acting")
	await _step(40)
	boss.free()
	# 怪物打人物: 怪物表的暴击率; 挨了暴击是更大的红字 + CRITICAL; 人物的回避率让它落空(绿色的 Miss, 计在 dodged 里)
	# (人物挨打前普攻的滑步把它带到了 ~678: 蜃影史莱姆站在它右边, 第一刀打实了把它往回推, 第二刀照样够得着)
	var wisp := _spawn_monster(main, "mirage_slime", Vector2(780, 464))
	var from_table := wisp.crit_rate == 20.0 and wisp.magic_crit_rate == 20.0 and wisp.evasion == 30.0
	wisp.crit_rate = 100.0
	wisp.facing = -1
	player.hp = player.max_hp
	player.evasion = 0.0   # 猎鹰之戒给了 2% 回避: 这一刀必须挨实了
	var taken := player.damage_taken(Hitbox.new(wisp, wisp.attack), true)
	lands.clear()
	wisp.start_attack(wisp.attack)
	await _step(8)
	var red := _floating_node(main, "-%d" % taken)
	_check(from_table and lands.size() == 1 and player.hp == player.max_hp - taken and lands[0][2].is_crit(player) and _floating(main, "CRITICAL")
		and red != null and red.digits == DigitDB.PHYSICAL and red.font_size == 72, "CRIT: a monster's crit comes from its entry (the mirage slime's 20%) and hits physical and magic alike; a critical hit on the character is a bigger (72 px) number of the physical set")
	var keep := player.defense
	player.defense = 1000000
	var never_zero := player.damage_taken(Hitbox.new(wisp, wisp.attack)) == 1 and player.damage_taken(Hitbox.new(wisp, wisp.attack), true) == 2
	player.defense = keep
	_check(never_zero, "CRIT: damage never drops to zero - a hit that defense reduces to 1 still crits for 2")
	await _step(25)
	player.evasion = 1000.0
	var php := player.hp
	var taken_before := battle.hits_taken
	lands.clear()
	misses.clear()
	player_hurts.clear()
	wisp.start_attack(wisp.attack)
	await _step(8)
	var green := _floating_node(main, "Miss")
	var dodged := player.hp == php and player_hurts.is_empty() and lands.is_empty() and misses.size() == 1 and battle.misses_dodged == 1 and battle.hits_taken == taken_before
	dodged = dodged and green != null and green.color == Color("9fe36a")
	await _step(1)
	_check(dodged and _hud_label(main, "dodge") == "Missed  %d      dodged  1" % battle.misses_dealt, "DODGE: with evasion the monster's attack passes the character by - no damage, no hit_taken, a green Miss, and the panel counts a dodge")
	player.evasion = 0.0
	wisp.free()

	# ---- 动作跟攻速还是施放速度
	player.level = 30
	player.skills.add_sp(1000)
	for step: Array in [["rising_slash", 3], ["triple_slash", 3], ["charge_strike", 3], ["wave_slash", 1], ["war_cry", 1]]:
		for i in int(step[1]):
			player.skills.learn(step[0], player.level)
	for i in 4:
		player.skills.set_slot(i, ["rising_slash", "wave_slash", "war_cry", "triple_slash"][i])
	player.mp = float(player.max_mp)
	var ogre := _spawn_monster(main, "ogre", Vector2(700, 464))
	ogre.max_hp = 5000
	ogre.hp = 5000
	player.crit_rate = 0.0
	player.magic_crit_rate = 0.0
	player.global_position = _at(main, Vector2(620, 464))
	player.facing = 1
	await _step(3)
	_check(player.try_cast(0) and is_equal_approx(player.cast_speed, 1.05) and is_equal_approx(player._segments[0].duration, 0.46) and is_equal_approx(player.anim.speed_scale, 1.0),
		"SPEED: a skill without \"speed\": \"cast\" ignores Casting Speed (Rising Slash keeps its 0.46 s motion at +5% casting speed)")
	await _step(40)
	player.inventory.equip_from(_ref_of(player.inventory, "iron_sword"))
	var asp: float = player.attack_speed
	var motion := SkillDB.attack(SkillDB.skill("rising_slash"), 3, 1.0, asp)
	var dash := SkillDB.attack(SkillDB.skill("charge_strike"), 3, 1.0, 1.25)
	_check(is_equal_approx(asp, 1.05) and is_equal_approx(motion.duration, 0.46 / 1.05) and is_equal_approx(motion.active_from, 0.12 / 1.05) and is_equal_approx(motion.active_to, 0.24 / 1.05)
		and is_equal_approx(motion.speed, 1.05), "SPEED: SkillDB.attack squeezes the whole timeline into the speed it is given and remembers the speed for the animation")
	_check(is_equal_approx(dash.lunge, 1262.0 * 1.25) and is_equal_approx(SkillDB.skill("charge_strike").lunge, 1262.0) and is_equal_approx(SkillDB.attack(SkillDB.skill("charge_strike"), 1).lunge, 1262.0),
		"SPEED: the lunge speeds up with the motion, so a dash covers the same distance; the skill's own data is never touched")
	player.skills._cooldowns.clear()
	player.mp = float(player.max_mp)
	var basic := player.basic_combo
	var tuned := is_equal_approx(basic[0].duration, 0.42 / 1.05) and is_equal_approx(basic[0].speed, 1.05) and is_equal_approx(basic[0].lunge, 165.0 * 1.05) and is_equal_approx(basic[2].cancel_from, 0.28 / 1.05)
	_check(player.try_cast(0) and tuned and is_equal_approx(player._segments[0].duration, 0.46 / 1.05) and is_equal_approx(player.anim.speed_scale, 1.05) and player.state == Entity.State.ATTACK,
		"SPEED: with +5% Attack Speed (the iron sword) Rising Slash's motion is 5% shorter and its animation plays 5% faster; the basic attacks follow as before, their lunge now 5% faster too")
	var ohp := ogre.hp
	await _step(7)   # 0.12 / 1.05 = 0.114 秒: 第 7 帧就生效(原速是第 8 帧)
	var early := ogre.hp < ohp
	await _step(40)
	_check(early and is_equal_approx(player.anim.speed_scale, 1.0), "SPEED: the hit lands earlier (frame 7 instead of 8); the animation speed goes back to normal once the attack is over")
	# 跟施放速度的: 攻速再高也不动它。加上 +20% 施放速度的增益 -> 1.25
	player._apply_buff(focus, 1)
	player.magic_crit_rate = 0.0
	player.skills._cooldowns.clear()
	player.mp = float(player.max_mp)
	ohp = ogre.hp
	_check(is_equal_approx(player.cast_speed, 1.25) and player.try_cast(1) and is_equal_approx(player._segments[0].duration, 0.5 / 1.25) and is_equal_approx(player._segments[0].active_from, 0.14 / 1.25)
		and is_equal_approx(player.anim.speed_scale, 1.25), "SPEED: a \"speed\": \"cast\" skill follows Casting Speed whatever the Attack Speed - Wave Slash's motion is 20% shorter at 1.25 and its animation plays 25% faster")
	await _step(7)   # 0.14 / 1.25 = 0.112 秒: 第 7 帧生效(原速是第 9 帧)
	var cast_hit := ogre.hp == ohp - roundi(70.0 * float(player.magic_power) / 100.0)
	await _step(40)
	player.skills._cooldowns.clear()
	player.mp = float(player.max_mp)
	player.try_cast(2)
	var cry: AttackDef = player._segments[0]
	var buff_motion := is_equal_approx(cry.duration, 0.4 / 1.25) and cry.active_to <= cry.active_from and is_equal_approx(player.anim.speed_scale, 1.25)
	await _step(30)
	_check(cast_hit and buff_motion and is_equal_approx(player.basic_combo[0].speed, 1.05) and player.buffs().has("war_cry"), "SPEED: Wave Slash hits on frame 7 for its usual damage; a buff's cast motion follows its speed too (War Cry: 0.4 s -> 0.32 s); basic attacks still follow Attack Speed")
	# 强制取消接出来的技能是同一份数据; 怪物的动作永远是原速
	player._tick_buffs(11.0)
	player.skills._cooldowns.clear()
	player.mp = float(player.max_mp)
	player.start_attack(player.basic_combo[0])
	player.chain_attack(SkillDB.attack(SkillDB.skill("wave_slash"), 1, 1.0, player.cast_speed))
	var chained := is_equal_approx(player.attack_def.speed, player.cast_speed) and is_equal_approx(player.anim.speed_scale, player.cast_speed)
	await _step(40)
	var monster_speed: bool = is_equal_approx(ogre.attack.speed, 1.0) and is_equal_approx(ogre.attack.duration, 0.7)
	await _until(func() -> bool: return ogre.state == Entity.State.IDLE, 300)   # 被挑飞过: 等它落地、躺够、起来
	monster_speed = monster_speed and ogre.start_attack(ogre.attack)
	monster_speed = monster_speed and is_equal_approx(ogre.anim.speed_scale, 1.0) and is_equal_approx(ogre._segments[0].duration, 0.7)
	await _step(50)
	_check(chained and monster_speed and is_equal_approx(ogre.anim.speed_scale, 1.0), "SPEED: a skill chained in through a force cancel carries its speed like any other; a monster's motion always plays at its own pace")

	# ---- 界面
	var hud: CanvasLayer = main.get_node("HUD")
	var ui: CanvasLayer = main.get_node("CharacterUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _mouse_move(Vector2(640.0, 40.0))
	await _press("toggle_character")
	await _step(2)
	var rows: Dictionary = ui._rows
	_check(rows["crit"]["value"] == "5%" and rows["crit"]["bonus"] == "(+5%)" and rows["mcrit"]["value"] == "3%" and rows["mcrit"]["bonus"] == "(+3%)" and rows["crit_dmg"]["value"] == "160%"
		and rows["crit_dmg"]["bonus"] == "(+10%)" and rows["hit"]["value"] == "4%" and rows["hit"]["bonus"] == "(+4%)" and rows["evasion"]["value"] == "2%" and rows["evasion"]["bonus"] == "(+2%)"
		and rows["evasion"]["color"] == UiKit.GOOD and rows["cast_speed"]["value"] == "" and rows["cast_speed"]["bonus"] == "+5%" and rows["attack_speed"]["bonus"] == "+5%",
		"CHARACTER UI: critical rates, critical damage, hit rate and evasion are listed as totals with the gear's bonus in brackets; casting speed is listed as a bonus like attack speed")
	player.inventory.unequip("ring")
	await _step(2)
	var naked: bool = rows["crit"]["value"] == "0%" and rows["crit"]["bonus"] == "" and rows["crit_dmg"]["value"] == "150%" and rows["crit_dmg"]["bonus"] == "" and rows["evasion"]["value"] == "0%" and rows["cast_speed"]["bonus"] == "+0%"
	player._apply_buff(focus, 1)
	await _step(2)
	_check(naked and rows["crit"]["value"] == "8%" and rows["crit"]["bonus"] == "(+8%)" and rows["evasion"]["value"] == "-2%" and rows["evasion"]["bonus"] == "(-2%)" and rows["evasion"]["color"] == UiKit.BAD,
		"CHARACTER UI: with nothing on they show the base values and no bonus; a buff's +7.5% crit shows green, its -2% evasion red")
	player._tick_buffs(11.0)
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _step(2)
	var ring_slot := _ref_of(player.inventory, "falcon_ring")
	var listed := items.slot_view(ring_slot) != null
	if listed:
		await _mouse_move(items.slot_view(ring_slot).get_global_rect().get_center())
	var stat_texts: PackedStringArray = []
	for label in items._tt_stats.get_children():
		stat_texts.append(label.text)
	_check(listed and items._tooltip.visible and items._tt_name.text == "Falcon Ring" and stat_texts == PackedStringArray(["Casting Speed", "+5%", "Physical Critical Rate", "+5%", "Magic Critical Rate", "+3%",
		"Critical Damage", "+10%", "Hit Rate", "+4%", "Evasion Rate", "+2%"]), "ITEM UI: the ring's tooltip lists every new bonus  %s" % str(stat_texts))
	await _mouse_move(skills_ui.tree_slot("wave_slash").get_global_rect().get_center())
	var cast_rows := _tooltip_rows(skills_ui)
	await _mouse_move(skills_ui.tree_slot("rising_slash").get_global_rect().get_center())
	var attack_rows := _tooltip_rows(skills_ui)
	await _mouse_move(skills_ui.tree_slot("basic_mastery").get_global_rect().get_center())
	var passive_rows := _tooltip_rows(skills_ui)
	_check(cast_rows.get("Speed") == "Casting Speed" and cast_rows.get("Based on") == "Magic attack" and attack_rows.get("Speed") == "Attack Speed" and not passive_rows.has("Speed"),
		"SKILL UI: an active skill's tooltip says which speed its motion follows; a passive has no such row")
	await _press("ui_cancel")
	await _press("ui_cancel")
	await _press("ui_cancel")
	var counted_ok := battle.misses_dealt == 3 and battle.misses_dodged == 1 and _hud_label(main, "dodge") == "Missed  3      dodged  1"
	I18n.set_locale("zh_CN")
	await _step(2)
	var zh := _hud_label(main, "dodge") == "打空  3      回避  1" and ItemDB.stat_name("crit") == "物理暴击率" and ItemDB.stat_name("cast_speed") == "施放速度"
	zh = zh and ItemDB.stat_name("mcrit") == "魔法暴击率" and ItemDB.stat_name("crit_dmg") == "暴击伤害"
	zh = zh and I18n.t("Speed") == "速度" and I18n.t("Casting Speed") == "施放速度" and I18n.t("Hit Rate") == "命中率"
	I18n.set_locale("en")
	await _step(2)
	_check(counted_ok and zh and _hud_label(main, "dodge") == "Missed  3      dodged  1", "HUD: the status panel counts the player's misses and dodges in the dungeon, in both languages")
	await _drop(main)

# ---------------------------------------------------------------- 暴击伤害(任务 55)
## 暴击的乘数最后算: 伤害 = 攻击力 -> 防御 -> 属强 -> 暴击(基数 150% + 属性 crit_dmg 的加成), 每一步各自四舍五入、各有下限; 物理 / 魔法的暴击都乘它。
## 挑的数是"先后顺序不同、四舍五入之后的结果也不同"的(任务 25 的老顺序是先暴击后属强): 换回老顺序这几条就对不上。
## 实战里掷出来的、护盾吸收的、怪物打人物的、召唤物打怪的都是这个数; 减益 / 增益给的 crit_dmg 加减基数(人物窗口里看得到); 持续伤害不暴击
func _test_crit_damage() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	await _clear_field(main)
	var battle: BattleSpace = main.get_node("Battle")
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var dummy := _spawn_monster(main, "ogre", Vector2(700.0, lane))
	var target := _spawn_monster(main, "slime", Vector2(900.0, lane))
	target.max_hp = 5000
	target.hp = 5000
	var fire := AttackDef.make({"damage": 102, "elements": [AttackDef.Element.FIRE], "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var frost := AttackDef.make({"damage": 102, "magic": true, "elements": [AttackDef.Element.ICE], "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var plain := AttackDef.make({"damage": 102, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var fire50 := AttackDef.make({"damage": 50, "elements": [AttackDef.Element.FIRE], "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var fire46 := AttackDef.make({"damage": 46, "elements": [AttackDef.Element.FIRE], "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})

	# ---- 基数 150%: 怪物没有加成, 人物什么都不穿、什么都不带也是 150%
	_check(CharacterDB.crit_damage() == 150.0 and is_equal_approx(dummy.crit_multiplier(), 1.5) and is_equal_approx(player.crit_multiplier(), 1.5)
		and player.crit_damage == 0.0 and dummy.crit_damage == 0.0, "CRIT DAMAGE: the base is 150% - a monster and a character with nothing on both deal 1.5x on a critical hit")

	# ---- 乘数最后算: 减完防御 -> 属强 -> 暴击。每一条括号里是老顺序(先暴击后属强)会算出来的数
	target.defense = 200
	dummy.element_power["fire"] = 22.0
	_check(dummy.attack_power == 100 and _damage(dummy, target, plain) == 51 and _damage(dummy, target, fire) == 56 and target.damage_taken(Hitbox.new(dummy, plain), true) == 77
		and target.damage_taken(Hitbox.new(dummy, fire), true) == 84,
		"CRIT ORDER: defense (102 -> 51), Strengthening (51 -> 56), the critical multiplier last (56 -> 84; the crit first would give 85) - a plain hit has only the critical step on top (51 -> 77)")
	dummy.crit_damage = 10.0
	_check(_damage(dummy, target, fire50) == 28 and target.damage_taken(Hitbox.new(dummy, fire50), true) == 45,
		"CRIT ORDER: a crit_dmg bonus is in the last multiplier too - +10 makes it x1.6 (25 -> 28 -> 45; the crit first would give 44)")
	dummy.crit_damage = -30.0
	_check(_damage(dummy, target, fire46) == 25 and target.damage_taken(Hitbox.new(dummy, fire46), true) == 30,
		"CRIT ORDER: a crit_dmg penalty is in the last multiplier as well - -30 makes it x1.2 (23 -> 25 -> 30; the crit first would give 31)")
	dummy.crit_damage = 0.0
	dummy.element_power["fire"] = 0.0
	target.element_resist["fire"] = 22.0
	_check(_damage(dummy, target, fire50) == 23 and target.damage_taken(Hitbox.new(dummy, fire50), true) == 35,
		"CRIT ORDER: Resistance softens the hit before the crit (25 -> 23 -> 35; the crit first would give 34)")
	target.defense = 0
	target.magic_defense = 200
	target.element_resist["fire"] = 0.0
	dummy.element_power["ice"] = 22.0
	_check(dummy.magic_power == 100 and _damage(dummy, target, frost) == 56 and target.damage_taken(Hitbox.new(dummy, frost), true) == 84,
		"CRIT ORDER: a magic critical hit walks the same steps by Magic Defense, with the one multiplier both kinds of damage share (102 -> 51 -> 56 -> 84)")
	# 下限: 伤害是 0 的一下暴击也是 0; 属强把它压到 1 的, 暴击是 2
	dummy.element_power["fire"] = -1000.0
	_check(_damage(dummy, target, fire50) == 1 and target.damage_taken(Hitbox.new(dummy, fire50), true) == 2
		and target.damage_taken(Hitbox.new(dummy, AttackDef.make({"damage": 0})), true) == 0,
		"CRIT ORDER: the floors hold with the crit last - a hit that Strengthening presses down to 1 still crits for 2, a hit that deals 0 crits for 0")

	# ---- 实战: 人物真打出去的一下(掷出来的暴击), hit_landed 带的就是这个数
	target.defense = 200
	target.magic_defense = 0
	dummy.element_power["fire"] = 0.0
	target.global_position = _at(main, Vector2(440.0, lane))
	dummy.global_position = _at(main, Vector2(900.0, lane))   # 食人魔的身位很宽: 挪出这一刀的判定框, 不然它也挨上、两刀就死了
	var lands := []
	battle.hit_landed.connect(func(a: Entity, t: Entity, h: Hitbox, damage: int) -> void: lands.append([a, t, h, damage]))
	var absorbed := []
	battle.shield_absorbed.connect(func(e: Entity, kind: int, amount: int) -> void: absorbed.append([e, kind, amount]))
	player.crit_rate = 100.0
	player.crit_damage = 0.0
	player.attack_power = 100.0
	player.element_power["fire"] = 22.0
	await _cast_now(main, fire)
	await _until(func() -> bool: return not lands.is_empty(), 30)
	var first: Hitbox = lands[0][2] if lands.size() == 1 else null
	var big := _floating_node(main, "-84")
	_check(lands.size() == 1 and lands[0][0] == player and lands[0][1] == target and lands[0][3] == 84 and target.hp == 5000 - 84 and first != null and first.is_crit(target)
		and big != null and big.font_size == 72 and _floating_node(main, "CRITICAL") != null and player.attack_power == 100.0,
		"CRIT ORDER: in battle the rolled critical hit lands that same number (84) - hit_landed carries it, the hit box remembers the crit, the big number floats  [hp %d]" % target.hp)
	await _step(40)
	# 护盾吸收的也是乘完暴击的那个数(暴击之后才是减法)
	target.hp = 5000
	target.gain_shield(CharacterDB.Shield.PHYSICAL, Entity.SHIELD_FOREVER, 100)
	lands.clear()
	absorbed.clear()
	await _cast_now(main, fire)
	await _until(func() -> bool: return not lands.is_empty(), 30)
	_check(lands.size() == 1 and lands[0][3] == 0 and target.hp == 5000 and int(_shield_stat(target, CharacterDB.Shield.PHYSICAL, "amount")) == 16
		and absorbed.size() == 1 and absorbed[0][0] == target and absorbed[0][2] == 84,
		"CRIT ORDER: a shield absorbs the number after the critical multiplier - 100 of shield takes the 84 of a critical elemental hit, nothing reaches HP and hit_landed carries 0")
	await _step(40)
	target.shields.clear()

	# ---- 怪物打人物: 同一条公式、同一个基数(怪的暴击伤害没有加成); 魔法的招和物理的一样会暴击
	player.crit_rate = 0.0
	player.magic_crit_rate = 0.0
	player.element_power["fire"] = 0.0
	player.hp = player.max_hp
	player.magic_defense = 200
	player.element_resist["ice"] = 0.0
	dummy.global_position = _at(main, Vector2(560.0, lane))
	dummy.facing = -1
	dummy.crit_damage = 0.0
	dummy.element_power["ice"] = 22.0
	var expected := player.damage_taken(Hitbox.new(dummy, frost), true)
	var php := player.hp
	lands.clear()
	dummy.crit_rate = 100.0
	dummy.magic_crit_rate = 100.0
	dummy.start_attack(frost)
	await _until(func() -> bool: return not lands.is_empty(), 30)
	var on_player: Hitbox = lands[0][2] if lands.size() == 1 else null
	_check(expected == 84 and lands.size() == 1 and lands[0][0] == dummy and lands[0][1] == player and lands[0][3] == 84 and player.hp == php - 84
		and on_player != null and on_player.is_crit(player),
		"CRIT ORDER: a monster's magic critical hit on the character is the same steps again (102 -> 51 by Magic Defense -> 56 -> 84)  [hp %d, want %d]" % [player.hp, php - 84])
	await _step(60)

	# ---- 减益 / 增益给的 crit_dmg 加减基数(物理 / 魔法的暴击共用); 人物窗口里那一行跟着变
	player.apply_debuff({"name": "Test Dull Edge", "time": 5.0, "stats": {"crit_dmg": -30.0}}, dummy)
	var tuned := is_equal_approx(player.crit_multiplier(), 1.2)
	var ui: CanvasLayer = main.get_node("CharacterUI")
	await _press("toggle_character")
	await _step(2)
	var rows: Dictionary = ui._rows
	tuned = tuned and rows["crit_dmg"]["value"] == "120%" and rows["crit_dmg"]["bonus"] == "(-30%)" and rows["crit_dmg"]["color"] == UiKit.BAD
	await _press("ui_cancel")
	player._tick_debuffs(6.0)
	tuned = tuned and is_equal_approx(player.crit_multiplier(), 1.5)
	var focus := SkillDef.new()
	focus.id = "test_edge"
	focus.display_name = "Test Edge"
	focus.type = SkillDef.Type.BUFF
	focus.buff_time.base = 10.0
	var edge := SkillDef.Scaled.new()
	edge.base = 25.0
	focus.stats = {"crit_dmg": edge}
	player._apply_buff(focus, 1)
	tuned = tuned and is_equal_approx(player.crit_multiplier(), 1.75)
	player._tick_buffs(11.0)
	_check(tuned and is_equal_approx(player.crit_multiplier(), 1.5),
		"CRIT DAMAGE: a debuff's crit_dmg (-30) lowers the base and a buff's (+25) raises it; the character window's Critical Damage row follows (120% (-30%) in red); each goes with it")
	# 暴击伤害的加成被减得很低的时候(减益 -100: 乘数 0.5)才看得出"暴击至少 2 点": 伤害压到 1 的一下, 暴击还是 2
	player.apply_debuff({"name": "Test Broken Edge", "time": 5.0, "stats": {"crit_dmg": -100.0}}, dummy)
	target.defense = 1000000
	var floored := is_equal_approx(player.crit_multiplier(), 0.5) and _damage(player, target, plain) == 1 and target.damage_taken(Hitbox.new(player, plain), true) == 2
	target.defense = 0
	floored = floored and target.damage_taken(Hitbox.new(player, plain), true) == maxi(2, roundi(float(_damage(player, target, plain)) * 0.5))
	player._tick_debuffs(6.0)
	_check(floored and is_equal_approx(player.crit_multiplier(), 1.5),
		"CRIT ORDER: with the bonus driven down to x0.5 a critical hit still never drops under 2 - 1 becomes 2, a larger hit is halved")

	# ---- 召唤物: 照抄人物的暴击率 / 暴击伤害, 它打出的暴击也是这个数(刷新过能力, 这里重新给人物设一遍)
	player.attack_power = 100.0
	player.crit_damage = 10.0
	player.crit_rate = 25.0
	player.magic_crit_rate = 75.0
	target.defense = 200
	var clone := MonsterDB.spawn("shadow_clone") as Summon
	var copied := clone != null
	if copied:
		clone.inherit(player)
		clone.element_power["fire"] = 22.0
		copied = clone.crit_rate == 25.0 and clone.magic_crit_rate == 75.0 and clone.crit_damage == 10.0 and clone.attack_power == 100.0 \
			and target.damage_taken(Hitbox.new(clone, fire50), true) == 45
		clone.free()
	_check(copied, "CRIT ORDER: a summon copies the character's critical rates and critical damage, and its critical hit has the multiplier last too (x1.6: 25 -> 28 -> 45)")

	# ---- 持续伤害不暴击: 暴击率拉到 100, 灼烧的一跳还是它自己的数, 也不算打中
	player.crit_rate = 100.0
	player.magic_crit_rate = 100.0
	player.magic_power = 100.0
	target.defense = 200
	target.magic_defense = 0
	var ticks := []
	battle.ailment_ticked.connect(func(t: Entity, kind: String, s: Entity, damage: int) -> void: ticks.append(damage))
	var applied := target.apply_ailment({"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 40.0}, player)
	var per_tick: int = int(_layer(target, "burn").get("per_tick", -1))
	lands.clear()
	var before := target.hp
	await _until(func() -> bool: return not ticks.is_empty(), 70)
	_check(applied and per_tick == 13 and ticks.size() == 1 and ticks[0] == 13 and target.hp == before - 13 and lands.is_empty(),
		"CRIT: damage over time never crits - with a 100%% critical rate a burn (40%% of 100 magic attack a second) still ticks for 13 and is not a hit  [tick %d, hp %d]" % [per_tick, target.hp])
	await _drop(main)

# ---------------------------------------------------------------- 暴击的收尾(任务 78)
## 任务 78 用的怪物(探针, 只在内存里; 测完 MonsterDB._reset() 再 ensure_loaded() 读回真的)。都拿史莱姆 / 召唤物的画面、生命 300,
## 普攻是一下 20 的近身判定(不击退不顿帧):
##   t_savage     暴击伤害的加成 crit_dmg 50、暴击抗性 crit_resist 30
##   t_ambusher   普攻的判定段写了 back 100(打中背对着自己的目标伤害翻倍)
##   t_rear       一个技能: 第一段写了 back 25 / aerial 50 / dot_crit(带着灼烧), 第二段什么都不写
##   t_crit_mate  召唤物(ally): 一招不带任何加成的飞行物
func _crit_final_monsters() -> Array:
	var chop := func(extra: Dictionary) -> Dictionary:
		var hit := {"active_from": 0.1, "active_to": 0.2, "box": [0, 0, 300, 200], "damage": 20, "knockback": 0, "hitstop": 0, "stun": 0}
		for key in extra:
			hit[key] = extra[key]
		return hit
	return [
		{"id": "t_savage", "name": "T Savage", "scene": "res://scenes/slime.tscn", "hp": 300, "cost": 10, "crit_dmg": 50.0, "crit_resist": 30.0, "attack": chop.call({})},
		{"id": "t_ambusher", "name": "T Ambusher", "scene": "res://scenes/slime.tscn", "hp": 300, "cost": 10, "attack": chop.call({"back": 100.0})},
		{"id": "t_rear", "name": "T Rear", "scene": "res://scenes/slime.tscn", "hp": 300, "cost": 10,
			"skills": [{"name": "T Rear Strike", "cooldown": 1, "range": [0, 900], "duration": 0.5, "hits": [
				{"from": 0.1, "to": 0.2, "box": [0, 0, 300, 200], "damage": 20, "knockback": 0, "hitstop": 0, "stun": 0, "back": 25.0, "aerial": 50.0, "dot_crit": true,
					"ailment": {"kind": "burn", "chance": 100, "time": 3.0, "damage": 40.0}},
				{"from": 0.25, "to": 0.35, "box": [0, 0, 300, 200], "damage": 20, "knockback": 0, "hitstop": 0, "stun": 0}]}]},
		{"id": "t_crit_mate", "name": "T Crit Mate", "ally": true, "scene": "res://scenes/summon.tscn", "hp": 40,
			"skills": [{"name": "T Mate Bolt", "cooldown": 1, "range": [0, 900], "duration": 0.4,
				"hits": [{"kind": "shot", "from": 0.1, "speed": 900, "range": 900, "box": [0, 0, 60, 80], "damage": 3, "knockback": 0, "hitstop": 0, "stun": 0}]}]},
	]

## 真的怪物表 + 任务 78 的探针(只在内存里, 不写盘)。用完 MonsterDB._reset() 再 ensure_loaded()
func _use_crit_final_monsters() -> void:
	MonsterDB.ensure_loaded()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	data["monsters"].append_array(_crit_final_monsters())
	MonsterDB._reset()
	MonsterDB._parse(data)
	MonsterDB._loaded = true

## 任务 78 用的技能(探针; 界面测试用): 把只回血的 Second Wind 换成一个写了 back(按级 20 / +5)/ aerial 10 / dot_crit 的攻击技能 v_crit。
## 用完 SkillDB._reset() 再 ensure_loaded() 读回真的
func _crit_final_skills() -> Dictionary:
	var sd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var list: Array = []
	for s: Dictionary in sd["skills"]:
		if str(s["id"]) == "second_wind":
			list.append({"id": "v_crit", "name": "V Crit", "type": "attack", "icon": "res://icon.svg", "desc": "Probe.", "max_rank": 5, "req_level": 1, "req_sp": 1, "requires": [], "pos": [4, 1], "mp": 5,
				"cooldown": 3.0, "cast": {"anim": "attack", "duration": 0.5},
				"hits": [{"from": 0.1, "to": 0.2, "box": [5, 0, 241, 137], "damage": [100, 10], "knockback": 0, "hitstop": 0, "stun": 0,
					"back": [20, 5], "aerial": 10, "dot_crit": true, "ailment": {"kind": "burn", "chance": 100, "time": 3, "damage": 40}}]})
			continue
		list.append(s)
	sd["skills"] = list
	return sd

## 暴击的收尾(任务 78)的配置和校验: 属性键 crit_resist; character.json 的 combat.bonus; 怪物表的 crit_dmg / crit_resist 和判定段的 back / aerial / dot_crit
## (普攻的单段简写和 hits 里的段); 技能表的判定段(能按级写成成对的)和人物的连击; 召小弟 / 增益 / 召唤物的段不能写; 真表里一样都没写
func _test_crit_final_config() -> void:
	# ---- 属性键
	var stat_info: Dictionary = ItemDB.STAT_INFO   # 先接出来再查: 直接写 ItemDB.STAT_INFO["crit_resist"] 是编译期求值的常量表达式, 键没了整份测试脚本都读不上(变异检查里那一处成了解析错的红)
	_check(stat_info.has("crit_resist") and stat_info["crit_resist"]["kind"] == "pct" and ItemDB.format_stat("crit_resist", 5.0) == "+5%"
		and ItemDB.format_stat("crit_resist", -2.0) == "-2%", "CRIT FINAL CONFIG: crit_resist is a stat key (a percentage, printed like the other percentage stats)")

	# ---- character.json 的 combat.bonus: 真表里是 0 / 0(端游那样没有自带的加成); 写坏了的报一条、当没写
	CharacterDB.ensure_loaded()
	var cdata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	_check(CharacterDB.errors.is_empty() and CharacterDB.back_bonus() == 0.0 and CharacterDB.aerial_bonus() == 0.0 and (cdata["combat"] as Dictionary).has("bonus"),
		"CRIT FINAL CONFIG: combat.bonus in character.json is back 0 / aerial 0 - no built-in back-attack or aerial bonus, like the PC game (the mobile formula's 1.1 / 1.1 would be 10 / 10)  %s"
		% str(CharacterDB.errors))
	var bonus_ok := true
	for bad: Variant in [-5, "lots", true]:
		(cdata["combat"] as Dictionary)["bonus"] = {"back": bad, "aerial": 10}
		CharacterDB._reset()
		CharacterDB._parse(cdata)
		CharacterDB._loaded = true   # 不然下面第一次查询会去重新读真的配置文件
		bonus_ok = bonus_ok and CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat.bonus.back") and CharacterDB.back_bonus() == 0.0 and CharacterDB.aerial_bonus() == 10.0
	(cdata["combat"] as Dictionary)["bonus"] = {"back": 10, "aerial": -5}
	CharacterDB._reset()
	CharacterDB._parse(cdata)
	CharacterDB._loaded = true
	bonus_ok = bonus_ok and CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat.bonus.aerial") and CharacterDB.back_bonus() == 10.0 and CharacterDB.aerial_bonus() == 0.0
	(cdata["combat"] as Dictionary)["bonus"] = "lots"
	CharacterDB._reset()
	CharacterDB._parse(cdata)
	CharacterDB._loaded = true
	bonus_ok = bonus_ok and CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "缺少 bonus") and CharacterDB.back_bonus() == 0.0 and CharacterDB.aerial_bonus() == 0.0
	(cdata["combat"] as Dictionary)["bonus"] = {"back": 10, "luck": 1}
	CharacterDB._reset()
	CharacterDB._parse(cdata)
	CharacterDB._loaded = true
	bonus_ok = bonus_ok and CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat.bonus 里有不认识的字段 'luck'") and CharacterDB.back_bonus() == 10.0
	_check(bonus_ok, "CRIT FINAL VALIDATION: a negative (either one) / non-numeric / boolean bonus, a block that is not an object and an unknown key are each reported once and read as not written")
	CharacterDB._reset()
	CharacterDB.ensure_loaded()

	# ---- 怪物表: 真表里一样都没写(哪些怪 / 哪些招写是内容的事, 真表不动)
	MonsterDB.ensure_loaded()
	var flagged := 0
	for id in MonsterDB.ids():
		var d: MonsterDef = MonsterDB.monster(id)
		if d.crit_damage != 0.0 or d.crit_resist != 0.0:
			flagged += 1
		var moves: Array = []
		if d.attack != null:
			moves.append(d.attack)
		for s in d.skills:
			moves.append(s.attack)
		for m: AttackDef in moves:
			for seg: AttackDef in [m] + m.segments:
				flagged += 1 if (seg.back != 0.0 or seg.aerial != 0.0 or seg.dot_crit) else 0
	_check(MonsterDB.errors.is_empty() and flagged == 0,
		"CRIT FINAL CONFIG: the real monster table writes none of it - no crit_dmg / crit_resist on a monster, no back / aerial / dot_crit on a move  %s" % str(MonsterDB.errors))

	# 一份只有几种怪的表: rows 是那几行。返回报了几条
	var feed := func(rows: Array) -> int:
		MonsterDB._reset()
		MonsterDB._parse({"monsters": rows})
		MonsterDB._loaded = true
		return MonsterDB.errors.size()
	var row := func(extra: Dictionary) -> Dictionary:
		var one := {"id": "t_one", "name": "T One", "scene": "res://scenes/slime.tscn", "hp": 30, "cost": 10}
		for key in extra:
			one[key] = extra[key]
		return one
	var lad: Dictionary = {"id": "t_lad", "name": "T Lad", "underling": true, "scene": "res://scenes/underling.tscn", "hp": 40, "cost": 10,
		"attack": {"active_from": 0.1, "active_to": 0.2, "box": [5, 0, 126, 71], "damage": 3, "knockback": 0}}
	# crit_dmg / crit_resist: 不写是 0; 抗性可以是负的; 生成出来的怪带着
	var n: int = feed.call([row.call({})])
	var one: MonsterDef = MonsterDB.monster("t_one")
	var stats: bool = n == 0 and one.crit_damage == 0.0 and one.crit_resist == 0.0
	n = feed.call([row.call({"crit_dmg": 50, "crit_resist": -10})])
	one = MonsterDB.monster("t_one")
	stats = stats and n == 0 and one.crit_damage == 50.0 and one.crit_resist == -10.0
	var spawned: Monster = MonsterDB.spawn("t_one")
	stats = stats and spawned != null and spawned.crit_damage == 50.0 and spawned.crit_resist == -10.0 and is_equal_approx(spawned.crit_multiplier(), 2.0)
	if spawned != null:
		spawned.free()
	_check(stats, "CRIT FINAL CONFIG: a monster's crit_dmg / crit_resist read in (not written = 0; the resistance may be negative = easier to crit) and a spawned monster carries them  [%d errors]" % n)
	# 写坏了的: crit_dmg 写成文字 / 不到 -100(乘数要压到 0 以下)、crit_resist 写成文字: 各报一条、当没写
	n = feed.call([row.call({"crit_dmg": "lots", "crit_resist": -150.0})])
	one = MonsterDB.monster("t_one")
	var broken: bool = n == 1 and _reports(MonsterDB.errors, "crit_dmg(暴击伤害的加成)") and one.crit_damage == 0.0 and one.crit_resist == -150.0
	n = feed.call([row.call({"crit_dmg": -150.0, "crit_resist": "lots"})])
	one = MonsterDB.monster("t_one")
	broken = broken and n == 2 and _reports(MonsterDB.errors, "crit_dmg(暴击伤害的加成)") and _reports(MonsterDB.errors, "crit_resist(暴击抗性)") and one.crit_damage == 0.0 and one.crit_resist == 0.0
	_check(broken, "CRIT FINAL VALIDATION: a text crit_dmg / crit_resist, or an added critical damage under -100 (it would push the multiplier below zero), is reported once and reads as not written")
	# 判定段的 back / aerial / dot_crit: 普攻的单段简写和 hits 里的每一段都能写; 不写是 0 / 不暴击; 生成出来的怪、按攻速压过的一份都带着
	var hit := {"active_from": 0.1, "active_to": 0.2, "box": [0, 0, 300, 200], "damage": 20, "knockback": 0, "hitstop": 0, "stun": 0}
	var flat: Dictionary = hit.duplicate(true)
	var lit: Dictionary = hit.duplicate(true)
	lit["back"] = 20
	lit["aerial"] = 30
	lit["dot_crit"] = true
	var part := {"from": 0.1, "to": 0.2, "box": [0, 0, 300, 200], "damage": 20, "knockback": 0, "hitstop": 0, "stun": 0}
	var lit_part: Dictionary = part.duplicate(true)
	lit_part["back"] = 20
	lit_part["aerial"] = 30
	lit_part["dot_crit"] = true
	n = feed.call([row.call({"attack": flat})])
	one = MonsterDB.monster("t_one")
	var segs: bool = n == 0 and one.attack.back == 0.0 and one.attack.aerial == 0.0 and not one.attack.dot_crit
	var multi := {"name": "T Pair", "duration": 0.5, "hits": [lit_part, {"from": 0.3, "to": 0.4, "box": [0, 0, 300, 200], "damage": 20, "knockback": 0, "hitstop": 0, "stun": 0}]}
	n = feed.call([row.call({"attack": lit, "skills": [multi]})])
	one = MonsterDB.monster("t_one")
	var first: AttackDef = one.skills[0].attack
	segs = (segs and n == 0 and one.attack.back == 20.0 and one.attack.aerial == 30.0 and one.attack.dot_crit and first.back == 20.0 and first.aerial == 30.0
		and first.dot_crit and first.segments[0].back == 0.0 and first.segments[0].aerial == 0.0 and not first.segments[0].dot_crit)
	var m: Monster = MonsterDB.spawn("t_one")
	if m != null:
		m.attack_speed = 0.7
		var timed := m._timed(m.skills[0])
		segs = segs and m.attack.dot_crit and m.attack.aerial == 30.0 and timed != m.skills[0] and timed.dot_crit and is_equal_approx(timed.back, 20.0)
		m.free()
	else:
		segs = false
	_check(segs, "CRIT FINAL CONFIG: a hit segment's back / aerial / dot_crit read in - the single-hit short form of a basic attack and every segment in hits alike; not written = 0 / no crits; a spawned monster and the copy squeezed by its attack speed keep them")
	# 写坏了的: 负的加成 / 文字、不是 true / false 的开关: 各报一条、当没写
	var bad_back: Dictionary = hit.duplicate(true)
	bad_back["back"] = -5
	var bad_air: Dictionary = hit.duplicate(true)
	bad_air["aerial"] = "lots"
	var bad_dot: Dictionary = hit.duplicate(true)
	bad_dot["dot_crit"] = "yes"
	n = feed.call([row.call({"attack": bad_back})])
	one = MonsterDB.monster("t_one")
	segs = n == 1 and _reports(MonsterDB.errors, "back(背击的加成)") and one.attack.back == 0.0
	n = feed.call([row.call({"attack": bad_air})])
	one = MonsterDB.monster("t_one")
	segs = segs and n == 1 and _reports(MonsterDB.errors, "aerial(浮空的加成)") and one.attack.aerial == 0.0
	n = feed.call([row.call({"attack": bad_dot})])
	one = MonsterDB.monster("t_one")
	segs = segs and n == 1 and _reports(MonsterDB.errors, "dot_crit(持续伤害会暴击)") and not one.attack.dot_crit
	_check(segs, "CRIT FINAL VALIDATION: a negative back / aerial, a textual one and a dot_crit that is not true / false are each reported once and read as not written")
	# 召小弟 / 增益 / 召唤物的段不能写
	n = feed.call([row.call({"skills": [{"name": "T Call", "duration": 0.5, "hits": [{"kind": "summon", "from": 0.2, "monster": "t_lad", "back": 10}]}]}), lad])
	one = MonsterDB.monster("t_one")
	var outside: bool = n == 1 and _reports(MonsterDB.errors, "不认识的字段 'back'") and one.skills[0].attack.back == 0.0
	n = feed.call([row.call({"skills": [{"name": "T Drums", "duration": 0.5, "hits": [{"kind": "buff", "from": 0.1, "buff": {"name": "T Drums", "time": 3, "stats": {"atk": 5}}, "aerial": 10}]}]})])
	outside = outside and n == 1 and _reports(MonsterDB.errors, "不认识的字段 'aerial'")
	_check(outside, "CRIT FINAL VALIDATION: a summoning segment and a buff segment take none of them (reported as an unknown field)")
	MonsterDB._reset()
	MonsterDB.ensure_loaded()

	# ---- 技能表: 判定段能按级写成成对的(back [1 级的值, 每级加多少]); 人物的连击也能写 back / aerial。三连斩末剑、断岳和追风坠有额外对空加成
	SkillDB.ensure_loaded()
	var sflagged := 0
	for sid in SkillDB.ids():
		var def := SkillDB.skill(sid)
		for i in def.hits.size():
			var hit2: Dictionary = def.hits[i]
			if not hit2.has("back"):   # 召唤物那一段没有这三个(下面单独考)
				sflagged += 0 if (hit2["kind"] as AttackDef.Kind) == AttackDef.Kind.SUMMON else 1
				continue
			if (hit2["back"] as SkillDef.Scaled).at(1) != 0.0 or (hit2["back"] as SkillDef.Scaled).at(def.max_rank) != 0.0:
				sflagged += 1
			var air := 30.0 if sid == "triple_slash" and i == 2 else 0.0
			if sid == "mountain_fall" and i == 0:
				air = 50.0
			if sid == "wind_hunt" and i == 0:
				air = 60.0
			if sid == "talon_dive" and i == 1:
				air = 45.0
			if (hit2["aerial"] as SkillDef.Scaled).at(1) != air or (hit2["aerial"] as SkillDef.Scaled).at(def.max_rank) != air:
				sflagged += 1
			if bool(hit2["dot_crit"]):
				sflagged += 1
	for step in SkillDB.basic_steps():
		sflagged += 1 if (step.back != 0.0 or step.aerial != 0.0) else 0
	_check(SkillDB.errors.is_empty() and sflagged == 0, "CRIT FINAL CONFIG: the last hit of Triple Slash adds 30 aerial points, Mountain Fall adds 50 Downpour adds 60 and Talon Dive finishes with 45, no other skill or basic step carries back / aerial / dot_crit  %s" % str(SkillDB.errors))
	var sd := _crit_final_skills()
	_use_skills(sd)
	var probe := SkillDB.skill("v_crit")
	var a := SkillDB.attack(probe, 1)
	var top := SkillDB.attack(probe, 5)
	var plain_skill := SkillDB.attack(SkillDB.skill("rising_slash"), 1)
	var skill_ok: bool = (SkillDB.errors.is_empty() and probe != null and a.back == 20.0 and a.aerial == 10.0 and a.dot_crit and top.back == 40.0 and top.aerial == 10.0
		and top.dot_crit == a.dot_crit and plain_skill.back == 0.0 and plain_skill.aerial == 0.0 and not plain_skill.dot_crit)
	(sd["basic"] as Dictionary)["ground"][0]["back"] = 15
	_use_skills(sd)
	skill_ok = skill_ok and SkillDB.errors.is_empty() and SkillDB.basic_steps()[0].back == 15.0 and SkillDB.basic_steps()[1].back == 0.0
	_check(skill_ok, "CRIT FINAL CONFIG: a skill's hit segment reads back / aerial (plain or [rank 1, per rank]) and dot_crit - 20 at rank 1, 40 at rank 5; a basic-attack step may carry back / aerial too")
	# 写坏了的: 负的加成 / 不是 true / false 的开关 / 召唤物的段写了: 各报一条
	var bad_skill := func(hit3: Dictionary, extra_hits: Array = []) -> int:
		var data := _crit_final_skills()
		for s: Dictionary in data["skills"]:
			if str(s["id"]) == "v_crit":
				s["hits"] = [hit3] + extra_hits
		_use_skills(data)
		return SkillDB.errors.size()
	var base_hit := {"from": 0.1, "to": 0.2, "box": [5, 0, 241, 137], "damage": 100, "knockback": 0, "hitstop": 0, "stun": 0}
	var sb: Dictionary = base_hit.duplicate(true)
	sb["back"] = -5
	var sa: Dictionary = base_hit.duplicate(true)
	sa["aerial"] = "lots"
	var sc: Dictionary = base_hit.duplicate(true)
	sc["dot_crit"] = "yes"
	var ns: int = bad_skill.call(sb)
	skill_ok = ns == 2 and _reports(SkillDB.errors, "back(背击的加成)") and SkillDB.attack(SkillDB.skill("v_crit"), 1).back == 0.0   # 负的数 1 级 / 最高级各报一条(按级的数值都这样)
	ns = bad_skill.call(sa)
	skill_ok = skill_ok and ns == 1 and _reports(SkillDB.errors, "aerial(浮空的加成)") and SkillDB.attack(SkillDB.skill("v_crit"), 1).aerial == 0.0
	ns = bad_skill.call(sc)
	skill_ok = skill_ok and ns == 1 and _reports(SkillDB.errors, "dot_crit(持续伤害会暴击)") and not SkillDB.attack(SkillDB.skill("v_crit"), 1).dot_crit
	ns = bad_skill.call(base_hit, [{"kind": "summon", "from": 0.3, "monster": "shadow_clone", "time": 10, "back": 10}])
	skill_ok = skill_ok and ns == 1 and _reports(SkillDB.errors, "不认识的字段 'back'")
	_check(skill_ok, "CRIT FINAL VALIDATION: a negative back (reported at rank 1 and at the top rank, the way every scaled value is), a textual aerial, a dot_crit that is not true / false and one written on a summoning segment are reported and read as not written")
	SkillDB._reset()
	SkillDB.ensure_loaded()

## 暴击的收尾(任务 78)的规则: 怪物自己的暴击伤害(怪物表的 crit_dmg + 减益 / 增益的, 召唤物照抄人物的); 暴击抗性(从攻方的暴击率里扣, 人物和怪都有);
## 持续伤害的暴击(判定段写了 dot_crit 的才掷: 按上的时候记下的暴击率 / 暴击伤害, 再扣目标此刻的暴击抗性; 陷阱 / 可破坏物照旧不暴击);
## 背击 / 浮空的加成(判定框挂着的那个和目标朝向相同 = 背击, 目标在空中 = 浮空; 属强之后、暴击之前, 暴击还是最后一个乘数)
func _test_crit_final_rules() -> void:
	_use_crit_final_monsters()
	_check(MonsterDB.errors.is_empty(), "CRIT FINAL: the probe monsters load clean  %s" % str(MonsterDB.errors))
	var main := await _spawn_main()
	await _clear_field(main)
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	player.hp_regen = 0.0
	await _step(3)
	var foe := _spawn_monster(main, "slime", Vector2(500.0, lane))   # 人物右边 100 像素, 朝左(对着人物)
	foe.max_hp = 5000
	foe.hp = 5000
	foe.facing = -1
	foe.defense = 0
	foe.magic_defense = 0
	await _step(2)
	# attacker 用 def 打 target 一下, 返回 [打中的那个判定框, target 掉了多少 HP]
	var dealt := func(attacker: Entity, target: Entity, def: AttackDef) -> Array:
		var got: Array = []
		var listen := func(_a: Entity, t: Entity, box: Hitbox, dmg: int) -> void:
			if t == target:
				got.append([box, dmg])
		battle.hit_landed.connect(listen)
		var box := await _land_hit(main, attacker, target, def)
		battle.hit_landed.disconnect(listen)
		return got[0] if not got.is_empty() else [box, 0]

	# ---- 怪物自己的暴击伤害: 怪物表的 crit_dmg 加在基数上(怪打人物的暴击真的更疼); 减益 / 增益的 crit_dmg 也并进去
	var savage := _spawn_monster(main, "t_savage", Vector2(1000.0, lane))
	savage.facing = -1
	var bite := _aim(100.0, {"damage": 20, "stun": 0.0, "hitstop": 0.0})
	var plain_s: int = player.damage_taken(Hitbox.new(savage, bite), false)
	var crit_s: int = player.damage_taken(Hitbox.new(savage, bite), true)
	_check(savage.crit_damage == 50.0 and is_equal_approx(savage.crit_multiplier(), 2.0) and crit_s == 2 * plain_s and plain_s > 0
		and foe.crit_damage == 0.0 and is_equal_approx(foe.crit_multiplier(), 1.5),
		"CRIT FINAL: a monster's crit_dmg adds to the base - the probe (50) crits for 2x (plain %d, critical %d); a monster without one still crits for 1.5x" % [plain_s, crit_s])
	savage.apply_debuff({"name": "Test Dull Claws", "time": 5.0, "stats": {"crit_dmg": -150.0}}, player)
	var dulled: bool = (savage.crit_damage == -100.0 and is_equal_approx(savage.crit_multiplier(), 0.5)
		and player.damage_taken(Hitbox.new(savage, bite), true) == maxi(2, roundi(float(plain_s) * 0.5)))
	savage.apply_buff({"name": "T Fury", "time": 5.0, "stats": {"crit_dmg": 150.0}}, savage)
	_check(dulled and savage.crit_damage == 50.0, "CRIT FINAL: a debuff's and a buff's crit_dmg count on a monster too (50 - 150 = -100, then + 150 = 50 again)")
	savage._tick_debuffs(6.0)
	savage._tick_buffs(6.0)
	player.crit_damage = 30.0
	var mate := Summon.call_(_room(main).world, _room(main).arena, player, AttackDef.make({"kind": AttackDef.Kind.SUMMON, "monster": "t_crit_mate", "summon_time": 60.0, "summon_max": 1, "summon_hp": 1.0}))
	var inherited: bool = mate != null and mate.crit_damage == 30.0 and is_equal_approx(mate.crit_multiplier(), 1.8)
	if mate != null:
		mate.apply_debuff({"name": "Test Dull Claws", "time": 5.0, "stats": {"crit_dmg": -10.0}}, savage)
		inherited = inherited and mate.crit_damage == 20.0
		mate.queue_free()
	_check(inherited, "CRIT FINAL: a summon copies the character's crit_dmg at the moment it is called (its own debuffs still add on top)")
	player.crit_damage = 0.0

	# ---- 暴击抗性: 从攻方的暴击率里扣, 夹在 0 以上; 人物和怪都有, 怪物表的和减益给的都算; 火的加成先加、再扣
	var poke := _aim(100.0, {"damage": 10, "stun": 0.0, "hitstop": 0.0})
	player.crit_rate = 100.0
	player.magic_crit_rate = 100.0
	var box: Hitbox = await _land_hit(main, player, foe, poke)
	var roll: bool = (box != null and box.is_crit(foe) and is_equal_approx(Entity.crit_roll_chance(100.0, 30.0), 70.0) and Entity.crit_roll_chance(10.0, 50.0) == 0.0
		and is_equal_approx(Entity.crit_roll_chance(50.0, -20.0), 70.0))
	foe.crit_resist = 100.0
	var never := roll
	for i in 4:
		box = await _land_hit(main, player, foe, poke)
		foe.crit_resist = 100.0
		never = never and box != null and not box.is_crit(foe)
	_check(never, "CRIT FINAL: critical resistance comes off the attacker's rate (100 - 30 = 70; 10 - 50 stops at 0; 50 - (-20) = 70) - with 100 of it on the target a 100% critical rate never crits")
	foe.crit_resist = -50.0
	player.crit_rate = 50.0
	var always := true
	for i in 4:
		box = await _land_hit(main, player, foe, poke)
		foe.crit_resist = -50.0
		always = always and box != null and box.is_crit(foe)
	foe.crit_resist = 0.0
	player.crit_rate = 100.0
	foe.apply_debuff({"name": "Test Tough Hide", "time": 5.0, "stats": {"crit_resist": 100.0}}, player)
	var held: bool = foe.crit_resist == 100.0
	box = await _land_hit(main, player, foe, poke)
	held = held and box != null and not box.is_crit(foe)
	foe._tick_debuffs(6.0)
	_check(always and held and foe.crit_resist == 0.0, "CRIT FINAL: ...a negative resistance on the target makes it easier to crit (50 + 50 = 100, four hits four crits); a debuff's crit_resist counts on a monster and goes when the debuff does")
	var kept_burn_crit: float = float(_element_effects()["fire"]["burn_crit"])
	_element_effects()["fire"]["burn_crit"] = 100.0
	player.crit_rate = 0.0
	foe.apply_ailment({"kind": "burn", "chance": 100.0, "time": 30.0, "damage": 0.0}, player)
	foe.crit_resist = 100.0
	box = await _land_hit(main, player, foe, poke)
	var after: bool = box != null and not box.is_crit(foe)
	foe.crit_resist = 0.0
	box = await _land_hit(main, player, foe, poke)
	after = after and box != null and box.is_crit(foe)
	foe.cure_ailments()
	_element_effects()["fire"]["burn_crit"] = kept_burn_crit
	_check(after, "CRIT FINAL: ...the bonus against a burning target is added first and the resistance taken off the sum (0 + 100 - 100 never crits; the same hit with no resistance on the target always does)")
	# 人物这一边: 人物身上的减益给 crit_resist, 怪的暴击率再高也暴击不了
	var src := _spawn_monster(main, "slime", Vector2(1100.0, 380.0))
	player.crit_rate = 100.0
	savage.crit_rate = 100.0
	savage.magic_crit_rate = 100.0
	savage.crit_resist = 0.0
	savage.global_position = _at(main, Vector2(300.0, lane))
	savage.facing = 1
	player.facing = 1
	player.apply_debuff({"name": "Test Guarded", "time": 5.0, "stats": {"crit_resist": 100.0}}, src)
	var guarded: bool = player.crit_resist == 100.0
	player.hp = player.max_hp
	var landed: Array = await dealt.call(savage, player, bite)
	guarded = guarded and int(landed[1]) == player.damage_taken(Hitbox.new(savage, bite), false)
	player._tick_debuffs(6.0)
	player.hp = player.max_hp
	landed = await dealt.call(savage, player, bite)
	_check(guarded and player.crit_resist == 0.0 and int(landed[1]) == 2 * player.damage_taken(Hitbox.new(savage, bite), false),
		"CRIT FINAL: ...the character's side too - a debuff giving crit_resist keeps a monster's 100% critical rate from critting; with the debuff gone the same bite crits for 2x")
	savage.crit_rate = 0.0
	savage.magic_crit_rate = 0.0

	# ---- 持续伤害的暴击: 判定段写了 dot_crit 的才掷, 按上的时候记下的暴击率 / 暴击伤害; 再扣目标此刻的暴击抗性
	player.crit_rate = 100.0
	player.magic_crit_rate = 100.0
	player.crit_damage = 0.0
	player.magic_power = 100.0
	var ticks: Array = []
	var on_tick := func(_t: Entity, _k: String, _s: Entity, dmg: int) -> void: ticks.append(dmg)
	battle.ailment_ticked.connect(on_tick)
	var burn := {"kind": "burn", "chance": 100.0, "time": 30.0, "damage": 40.0}
	var quiet := _aim(100.0, {"damage": 1, "stun": 0.0, "hitstop": 0.0, "ailment": burn})
	var loud := _aim(100.0, {"damage": 1, "stun": 0.0, "hitstop": 0.0, "ailment": burn, "dot_crit": true})
	box = await _land_hit(main, player, foe, quiet)
	var per_tick: int = int(_layer(foe, "burn").get("per_tick", -1))
	for i in 3:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	_check(box != null and per_tick == 20 and ticks == [20, 20, 20] and not _layer(foe, "burn").has("crit"),
		"CRIT FINAL: damage over time without the switch never crits - a burn ticks for 20 three times running at a 100%% critical rate, and nothing about crits is recorded on it  [tick %d]" % per_tick)
	foe.cure_ailments()
	ticks.clear()
	box = await _land_hit(main, player, foe, loud)
	var recorded: Dictionary = _layer(foe, "burn").get("crit", {})
	for i in 3:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	var loud_ok: bool = box != null and float(recorded.get("chance", -1.0)) == 100.0 and is_equal_approx(float(recorded.get("mult", 0.0)), 1.5) and ticks == [30, 30, 30]
	# 记下的: 之后人物的暴击率变了不回头改; 目标此刻的暴击抗性照扣
	player.magic_crit_rate = 0.0
	ticks.clear()
	for i in 2:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	loud_ok = loud_ok and ticks == [30, 30]
	foe.crit_resist = 100.0
	ticks.clear()
	for i in 2:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	loud_ok = loud_ok and ticks == [20, 20]
	foe.crit_resist = 0.0
	_check(loud_ok, "CRIT FINAL: ...with dot_crit every tick rolls against the chance and multiplier recorded when it landed (100 / 1.5 here: 20 -> 30, three times; the character's rate dropping afterwards changes nothing) - and the target's critical resistance at that moment is taken off (100 of it: back to 20)")
	# 上的时候暴击率是 0 的不暴击; 灼烧是魔法的持续伤害, 只看魔法暴击率; 暴击伤害也记下; 至少 2
	ticks.clear()
	foe.cure_ailments()
	player.crit_rate = 100.0
	player.magic_crit_rate = 0.0
	box = await _land_hit(main, player, foe, loud)
	for i in 2:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	var kinds: bool = box != null and ticks == [20, 20]
	foe.cure_ailments()
	ticks.clear()
	player.crit_rate = 0.0
	player.magic_crit_rate = 100.0
	player.crit_damage = 40.0
	box = await _land_hit(main, player, foe, loud)
	for i in 2:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	kinds = kinds and box != null and ticks == [38, 38]
	player.crit_damage = 0.0
	foe.cure_ailments()
	ticks.clear()
	var tiny := _aim(100.0, {"damage": 1, "stun": 0.0, "hitstop": 0.0, "ailment": {"kind": "burn", "chance": 100.0, "time": 30.0, "damage": 1.0}, "dot_crit": true})
	box = await _land_hit(main, player, foe, tiny)
	for i in 2:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	kinds = kinds and box != null and int(_layer(foe, "burn").get("per_tick", -1)) == 1 and ticks == [2, 2]
	# 下限不靠四舍五入凑出来的: 记下的暴击伤害是 0(加成 -150)的时候暴击的一跳也还是 2
	player.crit_damage = -150.0
	foe.cure_ailments()
	ticks.clear()
	box = await _land_hit(main, player, foe, tiny)
	for i in 2:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	kinds = kinds and box != null and ticks == [2, 2]
	player.crit_damage = 0.0
	# 再上一次不带开关的: 换成不暴击
	foe.cure_ailments()
	ticks.clear()
	box = await _land_hit(main, player, foe, quiet)
	for i in 2:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	kinds = kinds and box != null and ticks == [20, 20]
	# 流血是物理的持续伤害: 只看记下的物理暴击率(魔法的那个是 0 照样暴击)
	foe.cure_ailments()
	ticks.clear()
	player.crit_rate = 100.0
	player.magic_crit_rate = 0.0
	player.crit_damage = 0.0
	var bleed := _aim(100.0, {"damage": 1, "stun": 0.0, "hitstop": 0.0, "ailment": {"kind": "bleed", "chance": 100.0, "time": 30.0, "damage": 40.0}, "dot_crit": true})
	box = await _land_hit(main, player, foe, bleed)
	var bleed_tick: int = int(_layer(foe, "bleed").get("per_tick", -1))
	for i in 2:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	var bleed_crit: int = maxi(2, roundi(float(bleed_tick) * 1.5))
	kinds = kinds and box != null and bleed_tick > 0 and ticks == [bleed_crit, bleed_crit]
	foe.cure_ailments()
	_check(kinds, "CRIT FINAL: ...a burn is magic damage, so it looks at the recorded magic critical rate alone (a 100%% physical one changes nothing) and a bleed, physical, at the physical one alone (tick %d -> %d); the recorded critical damage is used too (+40: 20 -> 38); a critical tick is at least 2 (a 1-point tick - and still 2 when the recorded critical damage is zero); applied again by a segment without the switch it stops critting"
		% [bleed_tick, bleed_crit])
	battle.ailment_ticked.disconnect(on_tick)

	# ---- 陷阱 / 可破坏物照旧不暴击: 陷阱的那一下就是它自己的数(和暴击率 / 暴击抗性都无关); 可破坏物只数挨了几下
	var trap := _spawn_trap(main, "spike_trap")
	player.crit_resist = -999.0
	player.hp = player.max_hp
	var trap_lost: int = player.take_trap_hit(trap)
	var trap_own: int = trap.damage_on(player)
	player.crit_resist = 0.0
	player.hp = player.max_hp
	trap.queue_free()
	await _step(30)   # 前面几下的判定散掉(它们还罩着这一块地方, 可破坏物一放下来就会被它们打碎)
	var crate := _spawn_breakable(main, "crate", Vector2(500.0, lane))
	var crate_left: int = crate.left
	player.crit_rate = 100.0
	box = await _land_hit(main, player, foe, poke)
	_check(trap_lost == trap_own and trap_lost > 0 and box != null and box.is_crit(foe) and crate.left == crate_left - 1 and not crate.is_broken(),
		"CRIT FINAL: ...a trap's damage is exactly its own number (whatever the critical rate or resistance around) and a breakable only counts the hits - a critical hit takes one of the crate's two")
	player.crit_rate = 0.0

	# ---- 背击 / 浮空的加成: 判定框挂着的那个和目标朝向相同 = 背击; 目标在空中 = 浮空; 属强之后、暴击之前(暴击还是最后一个乘数)
	# (打的人用攻击力 100 的探针怪 t_savage, 数取得整; 它自己的暴击伤害加成先拨回 0)
	foe.cure_ailments()
	var real_back := float(CharacterDB._back_bonus)
	var real_air := float(CharacterDB._aerial_bonus)
	CharacterDB._back_bonus = 0.0
	CharacterDB._aerial_bonus = 0.0
	savage.crit_damage = 0.0
	var cut := _aim(100.0, {"damage": 33, "stun": 0.0, "hitstop": 0.0})
	savage.facing = 1
	foe.facing = -1                     # 面对面
	var front: int = _damage(savage, foe, cut)
	var front_crit: int = foe.damage_taken(Hitbox.new(savage, cut), true)
	foe.facing = 1                      # 背对着打它的人
	var bare: int = _damage(savage, foe, cut)
	cut.back = 10.0
	var back: int = _damage(savage, foe, cut)
	var back_crit: int = foe.damage_taken(Hitbox.new(savage, cut), true)
	_check(front == 33 and front_crit == 50 and bare == 33 and back == 36 and back_crit == 54,
		"CRIT FINAL: a back attack (the hitbox's carrier and the target facing the same way) multiplies by 1 + back% before the critical multiplier - 33 -> 36 -> 54 (the critical first would give 55); head-on it is 33 (50 on a crit); a back attack by a segment with no bonus gains nothing")
	CharacterDB._back_bonus = 10.0
	back = _damage(savage, foe, cut)
	foe.facing = -1
	var plain_front: int = _damage(savage, foe, cut)
	foe.facing = 1
	CharacterDB._back_bonus = 0.0
	cut.back = 0.0
	cut.aerial = 20.0
	foe.height = 100.0
	var air: int = _damage(savage, foe, cut)
	foe.height = 0.0
	var ground: int = _damage(savage, foe, cut)
	cut.back = 10.0
	foe.height = 100.0
	var both: int = _damage(savage, foe, cut)
	foe.height = 0.0
	_check(back == 40 and plain_front == 33 and air == 40 and ground == 33 and both == 43,
		"CRIT FINAL: ...the global combat.bonus.back adds to the segment's (10 + 10: 33 -> 40), only on a back attack; an airborne target (height 100) takes the aerial bonus (33 -> 40), one on the ground none; back attack on an airborne target: both (36 -> 43)")
	cut.back = 0.0
	cut.aerial = 0.0
	CharacterDB._aerial_bonus = 10.0   # 只写全局的、这一段自己没写: 一样管用
	foe.height = 100.0
	var air_global: int = _damage(savage, foe, cut)
	foe.height = 0.0
	CharacterDB._aerial_bonus = 0.0
	foe._enter_state(Entity.State.DOWN)
	var lying: int = _damage(savage, foe, cut)
	var lying_air: bool = foe.is_airborne()
	foe._enter_state(Entity.State.IDLE)
	_check(not lying_air and lying == 33 and air_global == 36, "CRIT FINAL: ...lying on the ground is not airborne - no aerial bonus; the global combat.bonus.aerial on its own (10, on a segment carrying none) lifts 33 to 36 on an airborne target")
	# 判定框挂着的那个的朝向是放出去那一刻的: 放出去之后打的人转身, 那个判定框算不算背击还按放出去的时候
	savage.facing = 1
	foe.facing = 1
	var strike := Strike.open(_room(main).world, _room(main).arena, savage, cut)
	var frozen := Hitbox.new(savage, cut, strike)
	savage.facing = -1
	strike.queue_free()
	_check(frozen.is_back_attack(foe) and not Hitbox.new(savage, cut).is_back_attack(foe),
		"CRIT FINAL: ...a strike keeps the facing it was released with (the carrier's); a hitbox carried by the attacker itself follows the attacker")
	# 真的走一遍: 怪的招写了 back 100, 从人物背后打来(和人物朝向相同)伤害翻倍, 面对面不变; 招里写了 back 25 的是 1.25 倍
	player.facing = 1
	var ambusher := _spawn_monster(main, "t_ambusher", Vector2(300.0, lane))
	ambusher.facing = 1
	player.hp = player.max_hp
	landed = await dealt.call(ambusher, player, ambusher.attack)
	var from_behind: int = int(landed[1])
	player.facing = -1
	player.hp = player.max_hp
	landed = await dealt.call(ambusher, player, ambusher.attack)
	var from_front: int = int(landed[1])
	ambusher.queue_free()
	var rear := _spawn_monster(main, "t_rear", Vector2(300.0, lane))
	rear.facing = 1
	player.facing = 1
	player.hp = player.max_hp
	landed = await dealt.call(rear, player, rear.skills[0])
	var rear_back: int = int(landed[1])
	player.cure_ailments()
	player.facing = -1
	player.hp = player.max_hp
	landed = await dealt.call(rear, player, rear.skills[0])
	var rear_front: int = int(landed[1])
	player.cure_ailments()
	_check(from_front > 0 and from_behind == 2 * from_front and rear_front > 0 and rear_back == roundi(float(rear_front) * 1.25),
		"CRIT FINAL: ...through the real resolution: a monster whose move carries back 100 hits for double from behind the character (%d) and for the plain number head-on (%d); a move carrying back 25 hits for x1.25 (%d / %d)"
		% [from_behind, from_front, rear_back, rear_front])
	CharacterDB._back_bonus = real_back
	CharacterDB._aerial_bonus = real_air
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	await _drop(main)

## 暴击的收尾(任务 78)的界面: 技能提示框里写了 back / aerial 的判定段各多一行(括号里是下一级)、写了 dot_crit 的那一段异常状态那一行末尾写 can crit;
## 没写的一样不多; 属性键 crit_resist 的名字有中文。人物窗口没有加行(任务 67 量过: 再高一行就压到说明面板的街区那一行)
func _test_crit_final_ui() -> void:
	_use_skills(_crit_final_skills())
	var main := await _spawn_main()
	var player := _player(main)
	_pacify(main)
	var book := player.skills
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	book.add_sp(1000)
	book.learn("v_crit", 1)
	book.set_slot(0, "v_crit")
	book.learn("rising_slash", 1)
	book.set_slot(1, "rising_slash")
	await _mouse_move(Vector2(-200.0, -200.0))
	await _press("toggle_skills")
	await _step(4)
	var center := func(i: int) -> Vector2: return skills_ui.bar_slot(i).get_global_rect().get_center()
	await _mouse_move(center.call(0))
	var rows: Dictionary = _tooltip_rows(skills_ui)
	var burn_line: String = str(rows.get("Burn", ""))
	await _mouse_move(center.call(1))
	var plain: Dictionary = _tooltip_rows(skills_ui)
	_check(rows.get("Back attack") == "+20%  (+25%)" and rows.get("Aerial") == "+10%  (+10%)" and burn_line.ends_with("can crit") and not plain.has("Back attack") and not plain.has("Aerial"),
		"CRIT FINAL UI: a hit segment carrying back / aerial gets a line of its own in the tooltip (the next rank in brackets) and its ailment line ends with \"can crit\" - a skill without them has neither  [%s / %s]" % [str(rows.get("Back attack")), burn_line])
	I18n.set_locale("zh_CN")
	await _mouse_move(Vector2(-200.0, -200.0))
	await _mouse_move(center.call(0))
	var zh: Dictionary = _tooltip_rows(skills_ui)
	var zh_burn: String = str(zh.get("灼烧", ""))
	_check(zh.get("背击") == "+20%  (+25%)" and zh.get("浮空") == "+10%  (+10%)" and zh_burn.ends_with("可暴击") and I18n.t(ItemDB.stat_name("crit_resist")) == "暴击抗性",
		"CRIT FINAL UI: ...in Chinese (背击 / 浮空 / 可暴击; the stat's name too)  [%s]" % zh_burn)
	I18n.set_locale("en")
	await _mouse_move(Vector2(-200.0, -200.0))
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

# ---------------------------------------------------------------- 伤害减免(任务 79)
## 伤害减免用的探针怪(只在内存里, 不写盘)。用完 MonsterDB._reset() 再 ensure_loaded()
##   t_plated      怪物表的伤害减免 dmg_reduce 30
##   t_frail       dmg_reduce -25(受到的伤害增加)
##   t_curser      一个技能: 打中了给目标上减益 dmg_reduce -50
##   t_guard_mate  召唤物(ally): 自己的 dmg_reduce 15(不照抄人物的), 一招不带任何加成的飞行物
func _reduction_monsters() -> Array:
	var chop := func() -> Dictionary:
		return {"active_from": 0.1, "active_to": 0.2, "box": [0, 0, 300, 200], "damage": 20, "knockback": 0, "hitstop": 0, "stun": 0}
	return [
		{"id": "t_plated", "name": "T Plated", "scene": "res://scenes/slime.tscn", "hp": 600, "cost": 10, "dmg_reduce": 30.0, "attack": chop.call()},
		{"id": "t_frail", "name": "T Frail", "scene": "res://scenes/slime.tscn", "hp": 600, "cost": 10, "dmg_reduce": -25.0, "attack": chop.call()},
		{"id": "t_curser", "name": "T Curser", "scene": "res://scenes/slime.tscn", "hp": 300, "cost": 10,
			"skills": [{"name": "T Curse", "cooldown": 1, "range": [0, 900], "duration": 0.5, "hits": [
				{"from": 0.1, "to": 0.2, "box": [0, 0, 300, 200], "damage": 1, "knockback": 0, "hitstop": 0, "stun": 0,
					"debuff": {"name": "Test Exposed", "time": 5, "stats": {"dmg_reduce": -50.0}}}]}]},
		{"id": "t_guard_mate", "name": "T Guard Mate", "ally": true, "scene": "res://scenes/summon.tscn", "hp": 40, "dmg_reduce": 15.0,
			"skills": [{"name": "T Mate Bolt", "cooldown": 1, "range": [0, 900], "duration": 0.4,
				"hits": [{"kind": "shot", "from": 0.1, "speed": 900, "range": 900, "box": [0, 0, 60, 80], "damage": 3, "knockback": 0, "hitstop": 0, "stun": 0}]}]},
	]

## 真的怪物表 + 伤害减免的探针(只在内存里, 不写盘)。用完 MonsterDB._reset() 再 ensure_loaded()
func _use_reduction_monsters() -> void:
	MonsterDB.ensure_loaded()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	data["monsters"].append_array(_reduction_monsters())
	MonsterDB._reset()
	MonsterDB._parse(data)
	MonsterDB._loaded = true

## 伤害减免用的技能(探针; 界面测试用): 把只回血的 Second Wind 换成一个增益里写了 dmg_reduce(按级 20 / +5)的增益技能 v_guard。
## 用完 SkillDB._reset() 再 ensure_loaded() 读回真的
func _reduction_skills() -> Dictionary:
	var sd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var list: Array = []
	for s: Dictionary in sd["skills"]:
		if str(s["id"]) == "second_wind":
			list.append({"id": "v_guard", "name": "V Guard", "type": "buff", "icon": "res://icon.svg", "desc": "Probe.", "max_rank": 5, "req_level": 1, "req_sp": 1, "requires": [], "pos": [4, 1], "mp": 5,
				"time": 5, "stats": {"dmg_reduce": [20, 5]}, "cooldown": 12})
			continue
		list.append(s)
	sd["skills"] = list
	return sd

## 伤害减免(任务 79)的配置和校验: 属性键 dmg_reduce; character.json 的 combat.damage_reduction(上限)和倍率的算法; 怪物表的 dmg_reduce; 真表的铁根烈酒也带短时减伤
## (异常状态表里任务 83 起有石化那一行——它那一处归 _test_ailment_kinds_config 查)
func _test_reduction_config() -> void:
	# ---- 属性键
	var stat_info: Dictionary = ItemDB.STAT_INFO   # 先接出来再查: 直接写 ItemDB.STAT_INFO["dmg_reduce"] 是编译期求值的常量表达式, 键没了整份测试脚本都读不上(变异检查里那一处成了解析错的红)
	_check(stat_info.has("dmg_reduce") and str(stat_info["dmg_reduce"]["kind"]) == "pct" and ItemDB.stat_name("dmg_reduce") == "Damage Reduction"
		and ItemDB.format_stat("dmg_reduce", 12.0) == "+12%" and ItemDB.format_stat("dmg_reduce", -3.0) == "-3%",
		"REDUCTION CONFIG: dmg_reduce is a stat key (a percentage, printed like the other percentage stats)  [%s]" % str(stat_info.keys()))
	# 减伤来自石化、两种补给与暮色守望两件。
	var untouched := true
	for path in [SkillDB.PATH, TraitDB.PATH, MonsterDB.PATH]:
		untouched = untouched and not FileAccess.get_file_as_string(path).contains("dmg_reduce")
	untouched = untouched and FileAccess.get_file_as_string(AilmentDB.PATH).count("dmg_reduce") == 1
	_check(untouched and FileAccess.get_file_as_string(ItemDB.PATH).count("dmg_reduce") == 3
		and ItemDB.item("forge_brew").effect.buff.stats.dmg_reduce == 14 and ItemDB.item_set("dusk").active(2)[0].stats.dmg_reduce == 7
		and ItemDB.item("ironroot").effect.get("buff", {}).get("stats", {}).get("dmg_reduce") == 10,
		"REDUCTION CONFIG: only Petrify, Ironroot Cordial, Kiln Brew and Night Watch set damage reduction")

	# ---- character.json 的 combat.damage_reduction: 真表里是 75(和 DNF 一样); 写坏了的报一条、换成 75
	CharacterDB.ensure_loaded()
	var cdata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	_check(CharacterDB.errors.is_empty() and is_equal_approx(CharacterDB.reduction_cap(), 75.0) and (cdata["combat"] as Dictionary).get("damage_reduction") == {"max": 75.0},
		"REDUCTION CONFIG: combat.damage_reduction in character.json is max 75 - damage taken can drop by at most three quarters, like DNF  %s" % str(CharacterDB.errors))
	var cap_ok := true
	for bad: Variant in [-5, 100, "lots", true]:
		(cdata["combat"] as Dictionary)["damage_reduction"] = {"max": bad}
		CharacterDB._reset()
		CharacterDB._parse(cdata)
		CharacterDB._loaded = true   # 不然下面第一次查询会去重新读真的配置文件
		cap_ok = cap_ok and CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat.damage_reduction.max") and is_equal_approx(CharacterDB.reduction_cap(), 75.0)
	(cdata["combat"] as Dictionary)["damage_reduction"] = {"max": 60, "luck": 1}
	CharacterDB._reset()
	CharacterDB._parse(cdata)
	CharacterDB._loaded = true
	cap_ok = cap_ok and CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat.damage_reduction 里有不认识的字段 'luck'") and is_equal_approx(CharacterDB.reduction_cap(), 60.0)
	# 接着上一份读、中间不清空(_parse 开头自己把这一项清回兜底值, 不靠 _reset): 写坏的块回到 75, 整块不写也是 75
	(cdata["combat"] as Dictionary)["damage_reduction"] = "lots"
	CharacterDB._parse(cdata)
	CharacterDB._loaded = true
	cap_ok = cap_ok and CharacterDB.errors.size() == 2 and _reports(CharacterDB.errors, "缺少 damage_reduction") and is_equal_approx(CharacterDB.reduction_cap(), 75.0)
	(cdata["combat"] as Dictionary).erase("damage_reduction")
	CharacterDB._parse(cdata)
	CharacterDB._loaded = true
	cap_ok = cap_ok and CharacterDB.errors.size() == 2 and is_equal_approx(CharacterDB.reduction_cap(), 75.0)
	# 整个 combat 都不写: 一样回到 75(combat 是可选的)
	cdata.erase("combat")
	CharacterDB._parse(cdata)
	CharacterDB._loaded = true
	cap_ok = cap_ok and CharacterDB.errors.size() == 2 and is_equal_approx(CharacterDB.reduction_cap(), 75.0)
	_check(cap_ok, "REDUCTION VALIDATION: a cap under 0 / at 100 / non-numeric / boolean, a block that is not an object and an unknown key are each reported once and fall back to 75; a written cap of 60 reads as 60; the block not written - or no combat block at all - is 75")
	CharacterDB._reset()
	CharacterDB.ensure_loaded()

	# ---- 倍率: 1 - 减免 / 100; 正的那一头夹到上限, 负的不夹; 上限跟着配置走
	var scale: bool = (is_equal_approx(Entity.taken_scale(0.0), 1.0) and is_equal_approx(Entity.taken_scale(30.0), 0.7) and is_equal_approx(Entity.taken_scale(75.0), 0.25)
		and is_equal_approx(Entity.taken_scale(80.0), 0.25) and is_equal_approx(Entity.taken_scale(500.0), 0.25) and is_equal_approx(Entity.taken_scale(-25.0), 1.25)
		and is_equal_approx(Entity.taken_scale(-400.0), 5.0) and is_equal_approx(Entity.taken_scale(-0.5), 1.005))
	CharacterDB._reduction_cap = 50.0
	scale = scale and is_equal_approx(Entity.taken_scale(80.0), 0.5) and is_equal_approx(Entity.taken_scale(-25.0), 1.25)
	CharacterDB._reduction_cap = 0.0
	scale = scale and is_equal_approx(Entity.taken_scale(80.0), 1.0) and is_equal_approx(Entity.taken_scale(-25.0), 1.25)
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	_check(scale and is_equal_approx(CharacterDB.reduction_cap(), 75.0),
		"REDUCTION CONFIG: the multiplier is 1 - reduction / 100 with the reduction capped at combat.damage_reduction.max on the positive side only (30 -> 0.7; 75 / 80 / 500 -> 0.25; -25 -> 1.25, -400 -> 5; a cap of 50 -> 0.5, of 0 -> 1.0)")

	# ---- 怪物表: 真的 43 行没有一行写 dmg_reduce
	MonsterDB.ensure_loaded()
	var plated := 0
	for id in MonsterDB.ids():
		plated += 1 if MonsterDB.monster(id).damage_reduction != 0.0 else 0
	_check(MonsterDB.errors.is_empty() and plated == 0, "REDUCTION CONFIG: the real monster table writes no dmg_reduce  %s" % str(MonsterDB.errors))
	# 一份只有一种怪的表。返回报了几条
	var feed := func(rows: Array) -> int:
		MonsterDB._reset()
		MonsterDB._parse({"monsters": rows})
		MonsterDB._loaded = true
		return MonsterDB.errors.size()
	var row := func(extra: Dictionary) -> Dictionary:
		var one := {"id": "t_one", "name": "T One", "scene": "res://scenes/slime.tscn", "hp": 30, "cost": 10}
		for key in extra:
			one[key] = extra[key]
		return one
	# 不写是 0; 可以是负的(受到的伤害增加); 生成出来的怪带着
	var n: int = feed.call([row.call({})])
	var one: MonsterDef = MonsterDB.monster("t_one")
	var stats: bool = n == 0 and one.damage_reduction == 0.0
	n = feed.call([row.call({"dmg_reduce": 30})])
	one = MonsterDB.monster("t_one")
	stats = stats and n == 0 and is_equal_approx(one.damage_reduction, 30.0)
	n = feed.call([row.call({"dmg_reduce": -25.5})])
	one = MonsterDB.monster("t_one")
	stats = stats and n == 0 and is_equal_approx(one.damage_reduction, -25.5)
	var spawned: Monster = MonsterDB.spawn("t_one")
	stats = stats and spawned != null and is_equal_approx(spawned.damage_reduction, -25.5)
	if spawned != null:
		spawned.free()
	_check(stats, "REDUCTION CONFIG: a monster's dmg_reduce reads in (not written = 0; negative = takes more) and a spawned monster carries it  [%d errors]" % n)
	# 写坏了的: 写成文字: 报一条、当没写
	n = feed.call([row.call({"dmg_reduce": "lots"})])
	one = MonsterDB.monster("t_one")
	_check(n == 1 and _reports(MonsterDB.errors, "dmg_reduce(伤害减免)") and one.damage_reduction == 0.0, "REDUCTION VALIDATION: a textual dmg_reduce is reported once and reads as not written")
	MonsterDB._reset()
	MonsterDB.ensure_loaded()

## 伤害减免(任务 79)的规则: 乘在伤害公式的哪一步(属强 / 背击的后面、暴击的前面, 暴击还是最后一个乘数)、上限(正的夹到 combat.damage_reduction.max, 负的不夹)、至少 1;
## 人物(装备 / 增益 / 减益——怪的招真的打上来)和怪(怪物表 / 减益 / 增益)、召唤物不照抄人物的; 护盾吸收的是减免之后的数; 陷阱; 持续伤害(上的时候算进每一跳)
func _test_reduction_rules() -> void:
	_use_reduction_monsters()
	_check(MonsterDB.errors.is_empty(), "REDUCTION: the probe monsters load clean  %s" % str(MonsterDB.errors))
	var main := await _spawn_main()
	await _clear_field(main)
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	player.hp_regen = 0.0
	await _step(3)
	var real_back := float(CharacterDB._back_bonus)
	var real_air := float(CharacterDB._aerial_bonus)
	CharacterDB._back_bonus = 0.0
	CharacterDB._aerial_bonus = 0.0
	# 挨打的: 怪物表写了 dmg_reduce 30 的探针(怪物表的 → Entity.damage_reduction), 公式这一段先拨成 0 量
	var foe := _spawn_monster(main, "t_plated", Vector2(500.0, lane))   # 人物右边 100 像素
	foe.max_hp = 5000
	foe.hp = 5000
	var tabled: bool = is_equal_approx(foe.damage_reduction, 30.0)
	foe.facing = -1
	foe.defense = 0
	foe.magic_defense = 0
	foe.element_resist["fire"] = 0.0
	foe.damage_reduction = 0.0
	await _step(2)
	# 打人的用攻击力 100 的探针怪(数取得整): 站在挨打的那个的位置上、朝左对着人物; 它自己的减免 / 暴击先拨回 0
	var striker := _spawn_monster(main, "t_plated", Vector2(500.0, lane))
	striker.facing = -1
	striker.damage_reduction = 0.0
	striker.crit_damage = 0.0
	striker.crit_rate = 0.0
	striker.magic_crit_rate = 0.0
	# attacker 用 def 打 target 一下(走真的结算), 返回 [打中的那个判定框, target 掉了多少 HP]
	var dealt := func(attacker: Entity, target: Entity, def: AttackDef) -> Array:
		var got: Array = []
		var listen := func(_a: Entity, t: Entity, box: Hitbox, dmg: int) -> void:
			if t == target:
				got.append([box, dmg])
		battle.hit_landed.connect(listen)
		var box := await _land_hit(main, attacker, target, def)
		battle.hit_landed.disconnect(listen)
		return got[0] if not got.is_empty() else [box, 0]
	# 这一下不管减免的伤害(减免暂时拨成 0 量, 量完拨回去)
	var gross := func(target: Entity, attacker: Entity, def: AttackDef) -> int:
		var kept: float = target.damage_reduction
		target.damage_reduction = 0.0
		var value: int = target.damage_taken(Hitbox.new(attacker, def))
		target.damage_reduction = kept
		return value

	# ---- 公式里的位置: 属强 / 背击的后面、暴击的前面(暴击还是最后一个乘数)
	var cut := _aim(100.0, {"damage": 48, "stun": 0.0, "hitstop": 0.0})
	var ordered: bool = tabled and _damage(striker, foe, cut) == 48 and foe.damage_taken(Hitbox.new(striker, cut), true) == 72
	foe.damage_reduction = 30.0
	ordered = ordered and _damage(striker, foe, cut) == 34 and foe.damage_taken(Hitbox.new(striker, cut), true) == 51
	_check(ordered, "REDUCTION: with 30 on the target a 48 blow takes 34 and the critical 51 - the reduction is multiplied in before the critical multiplier (the critical first would give 50); with nothing on the target the numbers are what they were (48 / 72)")
	# 背击在减免的前面: 39、段上写了 back 20, 背对着打它的人 47 -> 33(先减免是 27 -> 32); 面对面 27
	var thirty_nine := _aim(100.0, {"damage": 39, "stun": 0.0, "hitstop": 0.0, "back": 20.0})
	foe.facing = -1
	var back_first := _damage(striker, foe, thirty_nine)
	foe.facing = 1
	ordered = back_first == 33 and _damage(striker, foe, thirty_nine) == 27
	# 属强也在减免的前面: 62、火、攻方属强 22(= +10%) 68 -> 48(先减免是 43 -> 47)
	striker.element_power["fire"] = 22.0
	var fiery := _aim(100.0, {"damage": 62, "stun": 0.0, "hitstop": 0.0, "elements": [AttackDef.Element.FIRE]})
	var after_el := _damage(striker, foe, fiery)
	striker.element_power["fire"] = 0.0
	_check(ordered and after_el == 48, "REDUCTION: ...and after the bonuses that depend on the hit: a back attack (39 with back 20, the hitbox's carrier and the target facing the same way) is 47 -> 33, not 27 -> 32, head-on 27; an elemental blow (62, fire against 22 strengthening) is 68 -> 48, not 43 -> 47")

	# ---- 上限 / 负的 / 至少 1: 正的最多减到 75(再多也留着四分之一), 负的不夹; 免不了的伤害至少 1(暴击至少 2)
	var plain33 := _aim(100.0, {"damage": 33, "stun": 0.0, "hitstop": 0.0})
	foe.facing = -1
	var caps := true
	for pair: Array in [[0.0, 33], [30.0, 23], [74.0, 9], [75.0, 8], [80.0, 8], [300.0, 8], [-25.0, 41], [-100.0, 66], [-0.5, 33]]:
		foe.damage_reduction = float(pair[0])
		caps = caps and _damage(striker, foe, plain33) == int(pair[1])
	var tiny := _aim(100.0, {"damage": 1, "stun": 0.0, "hitstop": 0.0})
	foe.damage_reduction = 74.9
	caps = caps and _damage(striker, foe, tiny) == 1 and foe.damage_taken(Hitbox.new(striker, tiny), true) == 2
	# 上限跟着配置走: 85 的减免在 75 的上限下是 8, 上限 90 才放它到 5; 上限 40 的时候 30 的减免不受影响、40 以上都是 20
	foe.damage_reduction = 85.0
	caps = caps and _damage(striker, foe, plain33) == 8
	CharacterDB._reduction_cap = 90.0
	caps = caps and _damage(striker, foe, plain33) == 5
	CharacterDB._reduction_cap = 40.0
	foe.damage_reduction = 30.0
	caps = caps and _damage(striker, foe, plain33) == 23
	foe.damage_reduction = 95.0
	caps = caps and _damage(striker, foe, plain33) == 20
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	_check(caps and is_equal_approx(CharacterDB.reduction_cap(), 75.0),
		"REDUCTION: 33 goes 23 at 30, 9 at 74, 8 at 75 and at anything above (the cap), 41 at -25 and 66 at -100 (more damage taken, not capped), 33 at -0.5; a 1-point blow stays 1 (2 on a critical); the cap follows combat.damage_reduction.max (85 -> 8 under 75, 5 under 90; under a cap of 40: 23 at 30, 20 from 40 up)")

	# ---- 人物: 装备 / 增益 / 减益(怪的招真的打上来)都并进 Entity.damage_reduction; 真的挨一下按它少掉 / 多掉
	var inv := player.inventory
	var ring := ItemDef.new()
	ring.id = "t_guard_ring"
	ring.display_name = "T Guard Ring"
	ring.type = ItemDef.Type.EQUIPMENT
	ring.slot = "ring"
	ring.level = 1
	ring.rarity = "common"
	ring.stats = {"dmg_reduce": 12.0}
	var from_gear: bool = player.damage_reduction == 0.0
	inv.add(ring)
	inv.equip_from(_ref_of(inv, "t_guard_ring"))
	var twenty := SkillDef.Scaled.new()
	twenty.base = 20.0
	player._apply_buff(_test_buff("test_guard", {"dmg_reduce": twenty}), 1)
	from_gear = from_gear and is_equal_approx(player.damage_reduction, 32.0)
	player.hp = player.max_hp
	var bite := _aim(100.0, {"damage": 20, "stun": 0.0, "hitstop": 0.0})
	player.defense = 0
	var landed: Array = await dealt.call(striker, player, bite)
	var cut_down: int = int(landed[1])
	from_gear = from_gear and landed[0] != null and cut_down == 14      # 20 x (1 - 32 / 100) = 13.6 -> 14(人物的防御拨成 0, 数取得整)
	player._tick_buffs(11.0)
	await _step(1)
	from_gear = from_gear and is_equal_approx(player.damage_reduction, 12.0)
	_check(from_gear, "REDUCTION: on the character a ring's dmg_reduce 12 and a buff's 20 add up (32) and a real bite is cut by it (20 -> 14); the buff gone leaves the ring's 12  [bite %d]" % cut_down)
	# 减益: 怪的招写着 debuff dmg_reduce -50, 真的打上来: 12 - 50 = -38(受到的伤害增加), 同一下 bite 更疼
	var curser := _spawn_monster(main, "t_curser", Vector2(300.0, lane))
	curser.facing = 1
	player.hp = player.max_hp
	landed = await dealt.call(curser, player, curser.skills[0])
	var exposed: bool = landed[0] != null and player.debuffs.has("Test Exposed") and is_equal_approx(player.damage_reduction, -38.0)
	player.hp = player.max_hp
	player.defense = 0
	landed = await dealt.call(striker, player, bite)
	exposed = exposed and int(landed[1]) == 28      # 20 x (1 + 38 / 100) = 27.6 -> 28
	player._tick_debuffs(6.0)
	await _step(1)
	exposed = exposed and is_equal_approx(player.damage_reduction, 12.0)
	_check(exposed, "REDUCTION: ...a debuff's dmg_reduce counts too, negative = more damage taken: a monster's move carrying dmg_reduce -50 lands through the real resolution and leaves the character at -38, so the same 20 bite now takes 28; the debuff gone it is back to 12  [bite %d]" % int(landed[1]))
	curser.queue_free()
	await _step(2)

	# ---- 怪: 怪物表的 + 减益 / 增益的; 真的挨人物一下按它少掉 / 多掉
	foe.facing = -1
	foe.hp = foe.max_hp
	foe.defense = 0
	foe.magic_defense = 0
	var monster_ok := true
	foe.apply_debuff({"name": "Test Cracked", "time": 5.0, "stats": {"dmg_reduce": -40.0}}, player)
	monster_ok = is_equal_approx(foe.damage_reduction, -10.0)
	foe.apply_buff({"name": "T Hardened", "time": 5.0, "stats": {"dmg_reduce": 60.0}}, foe)
	monster_ok = monster_ok and is_equal_approx(foe.damage_reduction, 50.0)
	foe._tick_debuffs(6.0)
	monster_ok = monster_ok and is_equal_approx(foe.damage_reduction, 90.0) and is_equal_approx(Entity.taken_scale(foe.damage_reduction), 0.25)
	foe._tick_buffs(6.0)
	monster_ok = monster_ok and is_equal_approx(foe.damage_reduction, 30.0)
	# 真的挨一下(人物的攻击力拨成 100, 33 的一下): 30 的减免 -> 23; 召唤物那一头不照抄人物的
	player.facing = 1
	player.attack_power = 100.0
	player.magic_power = 100.0
	player.crit_rate = 0.0
	player.magic_crit_rate = 0.0
	var poke := _aim(100.0, {"damage": 33, "stun": 0.0, "hitstop": 0.0})
	foe.hp = foe.max_hp
	landed = await dealt.call(player, foe, poke)
	monster_ok = monster_ok and landed[0] != null and int(landed[1]) == 23
	striker.global_position = _at(main, Vector2(1100.0, 560.0))   # 挪开: 下面 frail 站到挨打的位置上
	foe.global_position = _at(main, Vector2(900.0, 560.0))
	var frail := _spawn_monster(main, "t_frail", Vector2(500.0, lane))
	frail.facing = -1
	frail.defense = 0
	frail.hp = frail.max_hp
	await _step(2)
	landed = await dealt.call(player, frail, poke)
	monster_ok = monster_ok and landed[0] != null and is_equal_approx(frail.damage_reduction, -25.0) and int(landed[1]) == 41
	frail.global_position = _at(main, Vector2(900.0, 300.0))   # 挪开: 下面只有 foe 挨人物的持续伤害
	_check(monster_ok, "REDUCTION: on a monster the table's 30 takes a debuff's -40 (-> -10), a buff's +60 (-> 50), the debuff gone (-> 90, still capped at a quarter) and the buff gone (-> 30) - and a real 33 hit from the character takes 23; a monster written with -25 takes 41")
	player.damage_reduction = 33.0
	var mate := Summon.call_(_room(main).world, _room(main).arena, player, AttackDef.make({"kind": AttackDef.Kind.SUMMON, "monster": "t_guard_mate", "summon_time": 60.0, "summon_max": 1, "summon_hp": 1.0}))
	var own: bool = mate != null and is_equal_approx(mate.damage_reduction, 15.0)
	if mate != null:
		mate.apply_debuff({"name": "Test Exposed", "time": 5.0, "stats": {"dmg_reduce": -20.0}}, striker)
		own = own and is_equal_approx(mate.damage_reduction, -5.0)
		mate.queue_free()
	player.damage_reduction = 12.0
	_check(own, "REDUCTION: a summon does not copy the character's damage reduction (33 here) - it keeps its own table's 15, and its own debuffs add on top (-20 -> -5)")

	# ---- 护盾吸收的是减免之后的数
	foe.damage_reduction = 30.0
	foe.shields.clear()
	foe.gain_shield(CharacterDB.Shield.PHYSICAL, Entity.SHIELD_FOREVER, 50.0)
	var lost: int = foe.take_hit(striker, Hitbox.new(striker, plain33))
	var shielded: bool = lost == 0 and is_equal_approx(_shield_stat(foe, CharacterDB.Shield.PHYSICAL, "amount"), 27.0)
	foe.shields.clear()
	foe.gain_shield(CharacterDB.Shield.PHYSICAL, Entity.SHIELD_FOREVER, 10.0)
	lost = foe.take_hit(striker, Hitbox.new(striker, plain33))
	shielded = shielded and lost == 13 and not foe.has_shield(CharacterDB.Shield.PHYSICAL)
	_check(shielded, "REDUCTION: a shield absorbs what is left after the reduction - a 33 blow cut to 23 by 30 takes 23 off a 50 shield (27 left, no HP lost); a 10 shield breaks and 13 goes to HP")

	# ---- 陷阱: 同挨了一下(防御那一步之后乘)
	var trap := _spawn_trap(main, "spike_trap")
	var kept: float = player.damage_reduction
	player.damage_reduction = 0.0
	var trap_gross: int = trap.damage_on(player)
	player.damage_reduction = 50.0
	var trap_wanted := maxi(1, roundi(float(trap_gross) * 0.5))
	var trap_ok: bool = trap_gross > 1 and trap.damage_on(player) == trap_wanted
	player.hp = player.max_hp
	trap_ok = trap_ok and player.take_trap_hit(trap) == trap_wanted
	player.damage_reduction = kept
	player.hp = player.max_hp
	trap.queue_free()
	_check(trap_ok, "REDUCTION: a trap's damage is cut the same way, after the defence step (%d -> %d at 50; take_trap_hit takes that off HP)" % [trap_gross, trap_wanted])
	await _step(30)   # 前面几下的判定散掉, 受击 / 硬直也走完

	# ---- 持续伤害: 上的时候按目标那一刻的减免算进每一跳, 之后不变; 会暴击的按减免后的数乘暴击伤害; 至少 1; 每秒算出来是 0 的还是不跳
	foe.global_position = _at(main, Vector2(500.0, lane))
	foe.hp = foe.max_hp
	foe.defense = 0
	foe.magic_defense = 0
	foe.damage_reduction = 50.0
	player.attack_power = 100.0
	player.magic_power = 100.0
	player.crit_rate = 100.0
	player.magic_crit_rate = 100.0
	player.crit_damage = 0.0
	var ticks: Array = []
	var on_tick := func(_t: Entity, _k: String, _s: Entity, dmg: int) -> void: ticks.append(dmg)
	battle.ailment_ticked.connect(on_tick)
	var burn := {"kind": "burn", "chance": 100.0, "time": 30.0, "damage": 40.0}
	var quiet := _aim(100.0, {"damage": 1, "stun": 0.0, "hitstop": 0.0, "ailment": burn})
	var loud := _aim(100.0, {"damage": 1, "stun": 0.0, "hitstop": 0.0, "ailment": burn, "dot_crit": true})
	var box: Hitbox = await _land_hit(main, player, foe, quiet)
	var per_tick: int = int(_layer(foe, "burn").get("per_tick", -1))
	for i in 3:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	var dots: bool = box != null and per_tick == 10 and ticks == [10, 10, 10]
	# 之后目标的减免变了不回头改: 这一跳还是 10
	foe.damage_reduction = 0.0
	ticks.clear()
	for i in 2:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	dots = dots and ticks == [10, 10]
	# 会暴击的: 暴击的一跳 = 减免后的每一跳 x 记下的暴击伤害(10 x 1.5 = 15); 负的减免让每一跳更疼(20 x 1.25 = 25)
	foe.damage_reduction = 50.0
	foe.cure_ailments()
	ticks.clear()
	box = await _land_hit(main, player, foe, loud)
	for i in 2:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	dots = dots and box != null and ticks == [15, 15]
	foe.damage_reduction = -25.0
	foe.cure_ailments()
	ticks.clear()
	box = await _land_hit(main, player, foe, quiet)
	for i in 2:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	dots = dots and box != null and ticks == [25, 25]
	# 至少 1: 每秒 1 的持续伤害在减免 75 的目标身上一跳还是 1; 每秒算出来是 0 的不跳
	foe.cure_ailments()
	ticks.clear()
	foe.damage_reduction = 75.0
	box = await _land_hit(main, player, foe, _aim(100.0, {"damage": 1, "stun": 0.0, "hitstop": 0.0, "ailment": {"kind": "burn", "chance": 100.0, "time": 30.0, "damage": 1.0}}))
	per_tick = int(_layer(foe, "burn").get("per_tick", -1))
	for i in 2:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	dots = dots and box != null and per_tick == 1 and ticks == [1, 1]
	foe.cure_ailments()
	ticks.clear()
	box = await _land_hit(main, player, foe, _aim(100.0, {"damage": 1, "stun": 0.0, "hitstop": 0.0, "ailment": {"kind": "burn", "chance": 100.0, "time": 30.0, "damage": 0.0}}))
	for i in 2:
		foe._tick_ailments(AilmentDB.interval() + 0.01)
	dots = dots and box != null and int(_layer(foe, "burn").get("per_tick", -1)) == 0 and ticks.is_empty()
	battle.ailment_ticked.disconnect(on_tick)
	_check(dots, "REDUCTION: damage over time is cut by the reduction the target has when it lands (a burn ticking 20 ticks 10 on a target at 50, and keeps ticking 10 after the target's reduction drops to 0); a tick that crits is the cut number times the recorded critical damage (10 -> 15); a negative reduction makes it hurt more (20 -> 25); a tick is at least 1 (a 1-point burn on a target at 75), and one that comes out at 0 per second still does not tick")
	foe.cure_ailments()
	CharacterDB._back_bonus = real_back
	CharacterDB._aerial_bonus = real_air
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	await _drop(main)

## 伤害减免(任务 79)的界面: 装备 / 增益技能 / 增益药水的提示框里多一行(和别的属性一样, 自动列出来)、中文;
## 人物窗口没有加行(任务 67 量过: 再高一行就压到说明面板的街区那一行)
func _test_reduction_ui() -> void:
	_use_skills(_reduction_skills())
	var main := await _spawn_main()
	var player := _player(main)
	_pacify(main)
	var book := player.skills
	var inv := player.inventory
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var char_ui: CanvasLayer = main.get_node("CharacterUI")
	book.add_sp(1000)
	book.learn("v_guard", 1)
	book.set_slot(0, "v_guard")
	await _mouse_move(Vector2(-200.0, -200.0))

	# ---- 增益技能的提示框: stats 里写了 dmg_reduce(按级 20 / +5)的一行, 括号里是下一级
	await _press("toggle_skills")
	await _step(4)
	var slot_center: Vector2 = skills_ui.bar_slot(0).get_global_rect().get_center()
	await _mouse_move(slot_center)
	var rows: Dictionary = _tooltip_rows(skills_ui)
	_check(rows.get("Damage Reduction") == "+20%  (+25%)", "REDUCTION UI: a buff skill carrying dmg_reduce lists it in its tooltip like any other stat, the next rank in brackets  [%s]" % str(rows.get("Damage Reduction")))
	await _mouse_move(Vector2(-200.0, -200.0))
	await _press("ui_cancel")

	# ---- 人物窗口没有多出行, 窗口还是那么高(窗口放不下, 等重排的时候和冷却恢复速度 / 暴击抗性一起补)
	await _press("toggle_character")
	await _step(2)
	var grown: bool = char_ui._rows.has("dmg_reduce")
	var height: float = _win_rect("character").size.y
	await _press("ui_cancel")
	_check(not grown and is_equal_approx(height, 540.0), "REDUCTION UI: the character window gains no row for it (no room - the number is read off the tooltips), still 540 tall  [%s]" % str(height))

	# ---- 物品栏: 装备的提示框列出这一条(绿字); 增益药水的 Use: 那一句里有它
	var ring := ItemDef.new()
	ring.id = "t_guard_ring"
	ring.display_name = "T Guard Ring"
	ring.type = ItemDef.Type.EQUIPMENT
	ring.slot = "ring"
	ring.level = 1
	ring.rarity = "common"
	ring.stats = {"dmg_reduce": 12.0}
	inv.add(ring)
	inv.add(_make_potion("t_guard_potion", {"buff": {"name": "T Guard Potion", "time": 30.0, "stats": {"dmg_reduce": 15.0}, "armor": false}}))
	await _press("toggle_inventory")
	await _mouse_move(items.slot_view(_ref_of(inv, "t_guard_ring")).get_global_rect().get_center())
	var texts: PackedStringArray = []
	for label in items._tt_stats.get_children():
		texts.append(label.text)
	var gear_ok: bool = items._tooltip.visible and texts == PackedStringArray(["Damage Reduction", "+12%"])
	await _mouse_move(Vector2(-200.0, -200.0))
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())   # 消耗品那一页: 格子只在自己这一页显示着的时候才有
	var potion_center: Vector2 = items.slot_view(_ref_of(inv, "t_guard_potion")).get_global_rect().get_center()
	await _mouse_move(potion_center)
	var listed: bool = items._tooltip.visible and items._tt_effect.text == "Use: Damage Reduction +15% for 30 s"
	_check(gear_ok and listed, "REDUCTION UI: a ring's tooltip lists its Damage Reduction +12%% and a buff potion's Use line says \"Damage Reduction +15%% for 30 s\"  [%s / %s]" % [str(texts), items._tt_effect.text])

	# ---- 中文: 鼠标还停在这一格上的时候换语言, 提示框里属性的名字跟着换(属性那一块是拼过一回就留着的, 换语言要清掉重拼, 见 ItemUI.retranslate)
	await _mouse_move(Vector2(-200.0, -200.0))
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())   # 装备那一页
	var ring_center: Vector2 = items.slot_view(_ref_of(inv, "t_guard_ring")).get_global_rect().get_center()
	await _mouse_move(ring_center)
	I18n.set_locale("zh_CN")
	await _step(2)
	var zh_texts: PackedStringArray = []
	for label in items._tt_stats.get_children():
		zh_texts.append(label.text)
	var zh_ring: bool = items._tooltip.visible and zh_texts == PackedStringArray(["伤害减免", "+12%"])
	await _mouse_move(Vector2(-200.0, -200.0))
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())   # 消耗品那一页
	await _mouse_move(potion_center)
	var zh_potion: String = items._tt_effect.text
	await _press("ui_cancel")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	var zh: Dictionary = _tooltip_rows(skills_ui)
	_check(zh_ring and zh_potion.contains("伤害减免 +15%") and zh.get("伤害减免") == "+20%  (+25%)",
		"REDUCTION UI: ...in Chinese (伤害减免): the ring's tooltip re-labelled while the mouse still rests on it, the potion's line, the skill's tooltip  [%s / %s / %s]" % [str(zh_texts), zh_potion, str(zh.get("伤害减免"))])
	I18n.set_locale("en")
	await _mouse_move(Vector2(-200.0, -200.0))
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

# ---------------------------------------------------------------- 连击数 / 伤害数字
## 连击数(和 DNF 右上角的 hit 计数一样, 任务 56): 配置(combat.combo.timeout)、规则(ComboCounter)、打起来的时候什么算一下 / 什么不算、
## 到了时间归零 / 换地点归零(换房间不归零)、右上角地图底下的那一块(位置 / 让位 / 收起来 / 中英文); 暴击的伤害数字变红、放大
func _test_combo_counter() -> void:
	# ---- 配置: character.json 的 combat.combo
	CharacterDB.ensure_loaded()
	_check(CharacterDB.errors.is_empty() and CharacterDB.combo_timeout() == 3.0, "COMBO CONFIG: combat.combo.timeout in character.json is 3 seconds  %s" % str(CharacterDB.errors))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	var fallbacks := true
	for bad: Variant in [0, -1.5, "soon", true]:
		(data["combat"] as Dictionary)["combo"] = {"timeout": bad}
		CharacterDB._reset()
		CharacterDB._parse(data)
		CharacterDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
		fallbacks = fallbacks and CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat.combo.timeout") and CharacterDB.combo_timeout() == 3.0
	_check(fallbacks, "COMBO VALIDATION: a zero / negative / non-numeric / boolean timeout is each reported once and falls back to 3 seconds")
	(data["combat"] as Dictionary)["combo"] = {"timeout": 1.5, "luck": 1}
	CharacterDB._reset()
	CharacterDB._parse(data)
	CharacterDB._loaded = true
	var unknown := CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat.combo 里有不认识的字段 'luck'") and CharacterDB.combo_timeout() == 1.5
	# 下面几步接着上一份读、中间不清空: 读一遍就该是这一份的样子(_parse 开头自己把每一项清回兜底值, 不靠 _reset), 上一份的 1.5 秒不能带过来。
	# "整块不写"要直接从 1.5 秒的那一份接着读: 中间先读一份写坏的(它自己会把窗口换成兜底值)就分不出"开头清没清"了(变异检查里是绿的)
	(data["combat"] as Dictionary).erase("combo")
	CharacterDB._parse(data)
	CharacterDB._loaded = true
	var left_out := CharacterDB.errors.size() == 1 and CharacterDB.combo_timeout() == 3.0
	(data["combat"] as Dictionary)["combo"] = 5
	CharacterDB._parse(data)
	CharacterDB._loaded = true
	var not_object := CharacterDB.errors.size() == 2 and _reports(CharacterDB.errors, "缺少 combo") and CharacterDB.combo_timeout() == 3.0
	(data["combat"] as Dictionary)["combo"] = {"timeout": 1.5}
	CharacterDB._parse(data)
	CharacterDB._loaded = true
	var again := CharacterDB.errors.size() == 2 and CharacterDB.combo_timeout() == 1.5
	var combat: Variant = data["combat"]
	data.erase("combat")
	CharacterDB._parse(data)
	data["combat"] = combat
	CharacterDB._loaded = true
	var no_combat := CharacterDB.errors.size() == 2 and CharacterDB.combo_timeout() == 3.0
	_check(unknown and left_out and not_object and again and no_combat,
		"COMBO VALIDATION: an unknown field in combat.combo and a block that is not an object are each reported; leaving the block out - or the whole combat block - is fine and reads as 3 seconds again, each right after a 1.5 second one  [%s %s %s %s]" % [unknown, left_out, not_object, no_combat])

	# ---- 规则(不进场景): 加数、窗口从打中的那一下重新算、到了时间 / reset 归零
	var counter := ComboCounter.new()
	counter.add()
	var rule := counter.count == 1 and counter.active() and is_equal_approx(counter.left(), 3.0)
	counter.add(4)
	counter.tick(2.5)
	rule = rule and counter.count == 5 and counter.active() and is_equal_approx(counter.left(), 0.5)
	counter.add()   # 归零之前又打中: 连击接着数, 窗口重新算
	counter.tick(2.9)
	rule = rule and counter.count == 6 and counter.active()
	counter.tick(0.2)
	rule = rule and counter.count == 0 and not counter.active() and counter.left() == 0.0
	counter.tick(10.0)   # 没有连击的时候走表不出事
	counter.add()
	counter.reset()
	rule = rule and counter.count == 0 and not counter.active() and counter.left() == 0.0
	_check(rule, "COMBO RULE: every hit adds, a hit before the window runs out keeps the count and restarts the window, the window running out or reset() takes it back to 0, ticking with no combo does nothing")
	(data["combat"] as Dictionary)["combo"] = {"timeout": 1.0}
	CharacterDB._reset()
	CharacterDB._parse(data)
	CharacterDB._loaded = true
	counter.add()
	var from_config := CharacterDB.errors.is_empty() and counter.left() == 1.0
	_check(from_config, "COMBO RULE: the window is read from the config the moment a hit lands (combat.combo.timeout 1.0 -> 1 s left)")

	# ---- 打起来的时候: 窗口先放宽到 60 秒——这一段考"什么算一下、什么不算", 别让 3 秒到期搅进来
	(data["combat"] as Dictionary)["combo"] = {"timeout": 60.0}
	CharacterDB._reset()
	CharacterDB._parse(data)
	CharacterDB._loaded = true
	var main := await _spawn_main()
	var player := _player(main)
	var game := _game(main)
	var battle: BattleSpace = main.get_node("Battle")
	var hud: CanvasLayer = main.get_node("HUD")
	var readout: Control = hud.combo_readout()
	var combo: ComboCounter = battle.combo
	var lane := 464.0
	await _step(2)
	_check(combo.count == 0 and not combo.active() and not readout.visible and readout.size.x == 0.0, "COMBO: a battle starts with no combo - nothing is shown under the map")
	var dealt0 := battle.hits_dealt
	var slime := _spawn_monster(main, "slime", Vector2(720.0, lane))
	var slime2 := _spawn_monster(main, "slime", Vector2(980.0, lane))   # 站远一点: 普攻的判定框够不着, 下面那一扫(420 宽)够得着
	for m in [slime, slime2]:
		m.max_hp = 5000
		m.hp = 5000
	var lands: Array = []   # [谁打的, 打的谁, 掉了多少 HP]
	battle.hit_landed.connect(func(a: Entity, t: Entity, _h: Hitbox, n: int) -> void: lands.append([a, t, n]))
	# 每一招之前人物和两只怪站回原位(普攻有前冲, 怪挨了会退); 人物手里没有动作
	var line_up := func() -> void:
		player.global_position = _at(main, Vector2(620.0, lane))
		player.velocity = Vector2.ZERO
		player.facing = 1
		slime.global_position = _at(main, Vector2(720.0, lane))
		slime2.global_position = _at(main, Vector2(980.0, lane))
	var calm := func() -> bool:
		return player.state == Entity.State.IDLE
	await _step(2)
	line_up.call()
	await _step(2)
	player.start_attack(player.basic_combo[0])
	await _step(8)   # 判定 0.1 秒后生效: 第 6 帧命中
	var number := _floating_node(main, "-%d" % (5000 - slime.hp))
	var box: Rect2 = readout.get_global_rect()
	var panel: Rect2 = hud.status_panel().get_global_rect()
	_check(combo.count == 1 and combo.active() and combo.left() > 59.0 and combo.left() <= 60.0 and battle.hits_dealt == dealt0 + 1 and lands.size() == 1
		and readout.visible and readout.count_text() == "1" and readout.unit_text() == "hit",
		"COMBO: the first hit the character lands makes it 1 hit - the same hit the status panel counts; the readout under the map shows it  [%d, '%s' %s]" % [combo.count, readout.count_text(), readout.unit_text()])
	_check(number != null and number.digits == DigitDB.PHYSICAL and number.font_size == 48 and number.color == DigitDB.color(DigitDB.PHYSICAL),
		"DAMAGE NUMBER: an ordinary hit the character deals is the physical digit set, 48 px tall")
	_check(is_equal_approx(box.end.x, 1264.0) and is_equal_approx(box.position.y, panel.end.y + 8.0) and box.position.x > panel.position.x and box.size.x > 0.0,
		"COMBO UI: the readout hugs the right edge like the panels (16 px) and hangs 8 px under the dungeon status panel  [%s, panel ends %.0f]" % [str(box), panel.end.y])
	# 那块面板: 数字和单位都是数字字库的图(占位的图见 DIGIT_WIDTHS)——数字显示 60 高、之间隔数字高的 4%, 单位 28 高
	var want := UiKit.PANEL_SIDE + _digits_width("1", 60.0, 0.04) + 10.0 + UNIT_EN_SIZE.x * 28.0 / UNIT_EN_SIZE.y + UiKit.PANEL_SIDE
	var want_h := UiKit.PANEL_TOP + 60.0 + UiKit.PANEL_BOTTOM   # 上留白 + 数字的高 + 下留白
	_check(readout.number_is_art() and readout.unit_is_art() and is_equal_approx(box.size.x, want) and is_equal_approx(box.size.y, want_h), "COMBO UI: the plate is as wide as the digit images (a 60 px '1' and a 28 px 'hit') plus the gap and the panel margins, and as high as the margins plus the digits  [%.1f x %.1f, want %.2f x %.1f]" % [box.size.x, box.size.y, want, want_h])
	await _until(calm, 90)
	line_up.call()
	player.start_attack(player.basic_combo[0])
	await _step(8)
	_check(combo.count == 2 and readout.count_text() == "2", "COMBO: a second hit before the window runs out takes it to 2 - the combo goes on instead of starting over")
	await _until(calm, 90)
	line_up.call()
	var wide := AttackDef.make({"duration": 0.4, "active_from": 0.05, "active_to": 0.12, "box": Rect2(4, 0, 420, 124), "damage": 5, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	player.start_attack(wide)
	await _step(8)
	_check(combo.count == 4 and battle.hits_dealt == dealt0 + 4 and lands.size() == 4, "COMBO: one hit box touching two monsters is two hits - a sweep across two slimes takes 2 to 4")
	await _until(calm, 90)
	line_up.call()
	var two := AttackDef.make({"duration": 0.5, "active_from": 0.05, "active_to": 0.1, "box": Rect2(4, 0, 420, 124), "damage": 5, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	two.segments.append(AttackDef.make({"active_from": 0.25, "active_to": 0.3, "box": Rect2(4, 0, 420, 124), "damage": 5, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0}))
	player.start_attack(two)
	await _step(24)
	_check(combo.count == 8 and battle.hits_dealt == dealt0 + 8 and lands.size() == 8, "COMBO: every segment of a multi-hit attack counts on its own - two segments across two slimes add 4 (4 -> 8)")

	# 召唤物打中的也算人物的连击(影子分身朝右砍一刀, 够得着的只有第二只史莱姆)
	await _until(calm, 90)
	var clone: Monster = MonsterDB.spawn("shadow_clone")
	clone.team = Entity.Team.PLAYER
	clone.master = player
	clone.life = 600.0
	clone.ai_enabled = false
	clone.position = _at(main, Vector2(780.0, lane))
	clone.facing = 1
	_room(main).world.add_child(clone)
	await _step(2)
	clone.start_attack(clone.attack)
	var struck := await _until(func() -> bool: return lands.size() == 9, 30)   # 分身的判定框(脚前 16 ~ 235)够得着的只有它
	_check(struck and lands[8][0] == clone and lands[8][1] == slime2 and combo.count == 9 and battle.hits_dealt == dealt0 + 9,
		"COMBO: a summon's hit counts like the character's own (a shadow clone strikes the second slime: 8 -> 9)")

	# 被护盾全吸收的那一下照样是打中了
	line_up.call()
	var hp_before := slime.hp
	slime.gain_shield(CharacterDB.Shield.PHYSICAL, Entity.SHIELD_FOREVER, 100)
	await _step(2)
	player.start_attack(player.basic_combo[0])
	await _step(8)
	_check(combo.count == 10 and battle.hits_dealt == dealt0 + 10 and lands.size() == 10 and lands[9][1] == slime and lands[9][2] == 0 and slime.hp == hp_before,
		"COMBO: a hit a shield swallows whole is still a hit (hit_landed carries 0, the slime keeps its HP): 9 -> 10")
	slime.shields.clear()

	# ---- 不算的: 直接调 take_hit、Miss、怪打人物、持续伤害、可破坏物
	var kept := combo.count
	var dealt_before := battle.hits_dealt
	slime.take_hit(player, Hitbox.new(player, wide))
	_check(combo.count == kept and battle.hits_dealt == dealt_before and slime.hp < hp_before, "COMBO: take_hit called directly never goes through the battle space - it hurts the slime but is no hit for the combo")
	await _until(calm, 90)
	line_up.call()
	slime.evasion = 1000.0
	var left_before := combo.left()
	var misses0 := battle.misses_dealt
	player.start_attack(player.basic_combo[0])
	await _step(10)
	_check(battle.misses_dealt == misses0 + 1 and combo.count == kept and combo.left() < left_before, "COMBO: a Miss is no hit and does not restart the window either")
	slime.evasion = 0.0
	await _until(calm, 90)
	var taken0 := battle.hits_taken
	player.global_position = _at(main, Vector2(slime.global_position.x - 100.0, lane))
	player.velocity = Vector2.ZERO
	slime.facing = -1
	slime.start_attack(slime.attack)
	var hurt := await _until(func() -> bool: return battle.hits_taken > taken0, 40)
	_check(hurt and battle.hits_taken == taken0 + 1 and combo.count == kept, "COMBO: a monster hitting the character leaves the combo alone (that one is a hit taken, not dealt)")
	var ticks := [0]
	battle.ailment_ticked.connect(func(_t: Entity, _k: String, _s: Entity, _n: int) -> void: ticks[0] += 1)
	slime2.apply_ailment({"kind": "burn", "chance": 100.0, "time": 2.0, "damage": 50.0}, player)
	await _step(70)   # 持续伤害每 0.5 秒一跳
	_check(ticks[0] >= 2 and combo.count == kept and battle.hits_dealt == dealt_before, "COMBO: damage over time ticking away on a monster is no hit either (two burn ticks)")
	for m in [slime, slime2, clone]:
		m.free()
	var smashed := [0]
	battle.breakable_hit.connect(func(_a: Entity, _h: Hitbox, _b: Breakable) -> void: smashed[0] += 1)
	var barrel := _spawn_breakable(main, "barrel", _at(main, Vector2(760.0, lane)))
	await _until(calm, 90)
	player.global_position = _at(main, Vector2(640.0, lane))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(2)
	player.start_attack(player.basic_combo[0])
	await _step(10)
	_check(smashed[0] == 1 and combo.count == kept and battle.hits_dealt == dealt_before, "COMBO: smashing a barrel is not a hit on a fighter - the combo does not move")
	await _clear_breakables(main)

	# ---- 暴击的伤害数字: 变红、放大
	await _until(calm, 90)
	var dummy := _spawn_monster(main, "slime", Vector2(760.0, lane))
	dummy.max_hp = 5000
	dummy.hp = 5000
	player.crit_rate = 100.0
	player.global_position = _at(main, Vector2(620.0, lane))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(2)
	player.start_attack(player.basic_combo[0])
	await _step(8)
	var big := _floating_node(main, "-%d" % (5000 - dummy.hp))
	_check(big != null and big.digits == DigitDB.PHYSICAL and big.font_size == 72 and _floating_node(main, "CRITICAL") != null and combo.count == kept + 1,
		"DAMAGE NUMBER / COMBO: a critical hit the character deals is an enlarged number of the physical set (72 px; an ordinary hit: 48) with CRITICAL above it, and it counts like any hit")
	player.crit_rate = 0.0

	# ---- 界面: 面板整个收起来的时候跟着收; 开着的窗口压到它也收; 换了语言单位跟着换、宽度跟着重摆
	hud.set_panels_hidden(true)
	_check(not readout.visible and combo.count == kept + 1, "COMBO UI: hiding the panels for a zoomed-out shot takes the readout with them (the combo itself is untouched)")
	hud.set_panels_hidden(false)
	await _step(2)
	await _press("toggle_inventory")
	await _step(4)
	var items: CanvasLayer = main.get_node("ItemUI")
	var inventory: Rect2 = items._window.get_global_rect()
	var gave_way: bool = items.is_open() and inventory.position.y < 340.0 and inventory.end.x > 1200.0 and not readout.visible
	await _press("toggle_inventory")
	await _step(2)
	_check(gave_way and not items.is_open() and readout.visible, "COMBO UI: with the inventory window open over that corner the readout gives way like a panel row, and is back when it closes  [inventory %s]" % str(inventory))
	var shown := combo.count
	# 宽度按数字字库的图算(占位的图见 DIGIT_WIDTHS): 数字显示 60 高、之间隔数字高的 4%, 单位 28 高
	var want_en := UiKit.PANEL_SIDE + _digits_width(str(shown), 60.0, 0.04) + 10.0 + UNIT_EN_SIZE.x * 28.0 / UNIT_EN_SIZE.y + UiKit.PANEL_SIDE
	var want_zh := UiKit.PANEL_SIDE + _digits_width(str(shown), 60.0, 0.04) + 10.0 + UNIT_ZH_SIZE.x * 28.0 / UNIT_ZH_SIZE.y + UiKit.PANEL_SIDE
	var in_english: bool = readout.unit_text() == "hit" and is_equal_approx(readout.size.x, want_en)
	I18n.set_locale("zh_CN")
	await _step(2)
	var in_chinese: bool = readout.unit_text() == "击" and readout.count_text() == str(shown) and readout.visible and is_equal_approx(readout.size.x, want_zh) \
		and is_equal_approx(readout.get_global_rect().end.x, 1264.0)
	I18n.set_locale("en")
	await _step(2)
	_check(in_english and in_chinese and readout.unit_text() == "hit" and is_equal_approx(readout.size.x, want_en) \
		and is_equal_approx(readout.get_global_rect().end.x, 1264.0) and I18n.t("hit") == "hit",
		"COMBO UI: the unit follows the language (English hit / Chinese 击), the number is not translated, and the plate is laid out again - still hugging the right edge  [en %.0f, zh %.0f]" % [want_en, want_zh])

	# ---- 到了时间归零(读回真正的配置: 窗口 3 秒, 打中的那一刻读)
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	await _until(calm, 90)
	player.global_position = _at(main, Vector2(620.0, lane))
	player.facing = 1
	await _step(2)
	player.start_attack(player.basic_combo[0])
	await _step(8)
	var fresh := combo.count == shown + 1 and combo.left() > 2.8 and combo.left() <= 3.0
	await _step(120)
	var left_mid := combo.left()
	var still := combo.count == shown + 1 and readout.visible and left_mid > 0.8
	await _step(70)
	_check(fresh and still, "COMBO: the window is the config's again once it is read back (3 s from the hit), and the combo is still there 2 seconds on  [%.2f s left]" % left_mid)
	_check(combo.count == 0 and not combo.active() and combo.left() == 0.0 and not readout.visible and readout.count_text() == "" and readout.size.x == Vector2.ZERO.x,
		"COMBO: 3 seconds after the last hit the count is gone and the readout with it")

	# 归零和打中撞在同一帧上: 走表排在结算之后——窗口的最后那一帧又打中, 连击接着数(先走表再结算的话那一帧先归零、再从 1 数起)。
	# 先量两个数(都是定死的; 量出来再用, 不凭印象写"第几帧"): 没人打的时候记一下之后第几帧归零、普攻从 start_attack 起第几帧命中;
	# 再让命中落在那一帧的前一帧 / 那一帧 / 后一帧。挨打的是上面那只 dummy(最早的两只和影子分身在持续伤害那一步就收走了)
	var park := func() -> void:
		player.global_position = _at(main, Vector2(620.0, lane))
		player.velocity = Vector2.ZERO
		player.facing = 1
		dummy.global_position = _at(main, Vector2(760.0, lane))
	await _until(calm, 90)
	var expire_at := 0
	for f: int in 240:
		if f == 0:
			combo.reset()
			combo.add()
		await _step(1)
		if combo.count == 0:
			expire_at = f + 1
			break
	park.call()
	await _step(2)
	var lands0 := lands.size()
	var hit_at := 0
	player.start_attack(player.basic_combo[0])
	for f: int in 20:
		await _step(1)
		if lands.size() > lands0:
			hit_at = f + 1
			break
	var edge: Array[int] = []
	var landed := expire_at > 0 and hit_at > 0
	for lead: int in [expire_at - hit_at - 1, expire_at - hit_at, expire_at - hit_at + 1]:
		await _until(calm, 90)
		park.call()
		combo.reset()
		combo.add()
		lands0 = lands.size()
		await _step(lead)
		player.start_attack(player.basic_combo[0])
		await _step(hit_at + 2)
		landed = landed and lands.size() == lands0 + 1
		edge.append(combo.count)
	combo.reset()
	_check(landed and edge == [2, 2, 1], "COMBO: the window is ticked after the hits are resolved, so a hit on the very frame the window runs out keeps the combo going - one frame earlier it survives as well, one frame later it starts over from 1  [expires on frame %d, the hit lands on frame %d after start_attack: %s]" % [expire_at, hit_at, str(edge)])

	# ---- 换房间不归零、换地点归零(窗口又放宽, 别让到期搅进来); 城镇里挂在城镇小地图面板的底下
	(data["combat"] as Dictionary)["combo"] = {"timeout": 60.0}
	CharacterDB._reset()
	CharacterDB._parse(data)
	CharacterDB._loaded = true
	await _until(calm, 90)
	player.start_attack(player.basic_combo[0])
	await _step(8)
	var held := combo.count == 1 and combo.active()
	await game.enter_dungeon(_make_dungeon("combo_rooms", "Combo Rooms", 1, 5, Vector2i(5, 5)), DungeonLayout.from_cells(CROSS, START, BOSS))
	await _settle(main)
	_check(held and combo.count == 0 and not readout.visible, "COMBO: changing place (entering a dungeon) takes the combo away")
	battle.combo.add()   # 探针: 起点房里没有怪, 直接记一下, 换个房间看它还在不在
	await _step(2)
	var went: bool = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(1216.0 - 120.0, 464), 60)
	await _settle(main)
	_check(went and _dungeon(main).cell != START and combo.count == 1 and combo.active() and readout.visible, "COMBO: changing rooms inside a dungeon keeps the combo - only time ends it there")
	await game.enter_town()
	await _settle(main)
	_check(game.place is PlaceMap and combo.count == 0 and not combo.active() and not readout.visible, "COMBO: going back to town takes the combo away")
	battle.combo.add()   # 探针: 城镇里没有战斗, 看它挂在哪一块面板的底下
	await _step(2)
	box = readout.get_global_rect()
	var town_panel: Rect2 = hud.town_panel().get_global_rect()
	var in_town: bool = readout.visible and readout.count_text() == "1" and is_equal_approx(box.end.x, 1264.0) \
		and is_equal_approx(box.position.y, town_panel.end.y + 8.0) and not hud.status_panel().visible
	await _press("toggle_inventory")
	await _step(4)
	in_town = in_town and not readout.visible
	await _press("toggle_inventory")
	await _step(2)
	_check(in_town and readout.visible, "COMBO UI: in town the readout hangs under the town map panel instead (same corner, same margin), and gives way to the inventory window above it  [panel ends %.0f]" % town_panel.end.y)
	battle.combo.reset()
	await _step(2)
	_check(combo.count == 0 and not readout.visible, "COMBO: reset() clears it (what changing place does)")
	await _drop(main)
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	_check(CharacterDB.errors.is_empty() and CharacterDB.combo_timeout() == 3.0, "COMBO CONFIG: the real table loads again after the probes (3 seconds)")

# ---------------------------------------------------------------- 数字字库(伤害数字 / 连击数用 0 ~ 9 的图拼)
## 数字字库的表(data/digits.json)和占位的图读进来是什么样; 写坏了每一样各报一条、当没写 / 先按默认值算。
## 图读不读得出来的那几条用塞进 Art 缓存的假贴图考(不用真有文件), 用完拿掉
func _test_digits_config() -> void:
	# ---- 真的配置
	var files := true
	var sizes := true
	for id in DigitDB.SETS:
		for n in 10:
			var tex := DigitDB.glyph(id, n)
			files = files and tex != null and tex.resource_path == "res://assets/ui/digits/%s/%d.png" % [id, n]
			sizes = sizes and tex != null and tex.get_height() == int(DIGIT_HEIGHT) and tex.get_width() == int(DIGIT_WIDTHS[n])
		var sign_tex := DigitDB.minus(id)
		files = files and sign_tex != null and sign_tex.resource_path == "res://assets/ui/digits/%s/minus.png" % id
	var real := DigitDB.errors.is_empty() and DigitDB.ids().size() == 4
	for id in DigitDB.SETS:
		real = real and DigitDB.ready(id)
	_check(real and files and sizes and DigitDB.color(DigitDB.PHYSICAL) == Color("ff3b30") and DigitDB.color(DigitDB.MAGIC) == Color("ff9a3c")
		and DigitDB.color(DigitDB.SHIELD) == Color.WHITE and DigitDB.color(DigitDB.COMBO) == Color.WHITE
		and DigitDB.height(DigitDB.PHYSICAL) == 48.0 and DigitDB.height(DigitDB.MAGIC) == 48.0 and DigitDB.height(DigitDB.SHIELD) == 48.0 and DigitDB.height(DigitDB.COMBO) == 60.0
		and DigitDB.gap(DigitDB.PHYSICAL) == 0.04 and DigitDB.gap(DigitDB.COMBO) == 0.04,
		"DIGITS CONFIG: the real table has four sets - physical red / magic orange / shield white at 48 px, the combo count at 60 px - each a folder of 0.png ~ 9.png (128 px tall) plus minus.png")
	_check(DigitDB.crit_scale() == 1.5 and DigitDB.crit_height(DigitDB.PHYSICAL) == 72.0 and DigitDB.crit_height(DigitDB.COMBO) == 90.0 and DigitDB.unit_height() == 28.0
		and is_equal_approx(DigitDB.pop_time(), 0.22) and DigitDB.pop_from() == 0.5 and DigitDB.pop_peak() == 1.2,
		"DIGITS CONFIG: a critical number is 1.5x the ordinary one (48 -> 72), the unit picture is 28 px tall, the combo count pops from 0.5x up to 1.2x in 0.22 s")
	# 单位的图跟着语言: 英文 hit / 中文 击
	var unit_en := DigitDB.unit_image()
	I18n.set_locale("zh_CN")
	var unit_zh := DigitDB.unit_image()
	I18n.set_locale("en")
	_check(unit_en != null and unit_en.resource_path == "res://assets/ui/digits/unit_hit_en.png" and unit_zh != null and unit_zh.resource_path == "res://assets/ui/digits/unit_hit_zh.png"
		and DigitDB.unit_image() == unit_en, "DIGITS CONFIG: the unit picture follows the language (en -> hit, zh_CN -> 击)")
	# 没写的那一套: 没有图, 别的都按默认值
	_check(not DigitDB.ready("nope") and DigitDB.glyph("nope", 1) == null and DigitDB.minus("nope") == null and DigitDB.color("nope") == Color.WHITE
		and DigitDB.height("nope") == 48.0 and DigitDB.gap("nope") == 0.04, "DIGITS CONFIG: a set that is not in the table has no pictures and goes by the defaults")
	# 第一次用到的时候才读配置
	DigitDB._reset()
	_check(DigitDB.height(DigitDB.PHYSICAL) == 48.0 and DigitDB.errors.is_empty() and DigitDB.ready(DigitDB.COMBO), "DIGITS CONFIG: the table is read the first time something asks for it")
	# 读过了就不再读: 查询不重读配置(探针: 直接改一个读进来的值, 查两遍还是改过的——每次查询都重读的话就被真文件盖回去了)
	DigitDB._pop_time = 0.99
	_check(DigitDB.pop_time() == 0.99 and DigitDB.pop_time() == 0.99, "DIGITS CONFIG: once the table has been read, a query does not read it again")
	DigitDB._reset()
	DigitDB.ensure_loaded()

	# ---- 写坏了: 每一样各报一条。even / bare 的十张图一样高(40 x 50), uneven 里 5 那张高一点(40 x 60); even 里有负号的图(20 x 50)
	var even := "res://probe_digits/even/"
	var bare := "res://probe_digits/bare/"
	var uneven := "res://probe_digits/uneven/"
	var fakes: Array = []
	for n in 10:
		for dir in [even, bare]:
			Art._textures[dir + "%d.png" % n] = ImageTexture.create_from_image(Image.create(40, 50, false, Image.FORMAT_RGBA8))
			fakes.append(dir + "%d.png" % n)
		var tall := 60 if n == 5 else 50
		Art._textures[uneven + "%d.png" % n] = ImageTexture.create_from_image(Image.create(40, tall, false, Image.FORMAT_RGBA8))
		fakes.append(uneven + "%d.png" % n)
	Art._textures[even + "minus.png"] = ImageTexture.create_from_image(Image.create(20, 50, false, Image.FORMAT_RGBA8))
	fakes.append(even + "minus.png")
	DigitDB._reset()
	DigitDB._parse({"sets": {"": {"dir": even}, "a_junk": "junk", "a_key": {"dir": even, "extra": 1}, "a_color": {"color": "red"},
		"a_height": {"height": 0}, "a_height2": {"height": -3}, "a_height3": {"height": "48"}, "a_height4": {"height": true},
		"a_ok": {"height": 33, "color": "#123456", "gap": 0}, "a_gap": {"gap": -0.1},
		"a_missing": {"dir": "res://probe_digits/missing/", "color": "#123456", "height": 77}, "a_uneven": {"dir": uneven},
		"a_minus_junk": {"dir": even, "minus": "res://probe_digits/missing/minus.png"}, "a_minus_empty": {"dir": even, "minus": ""},
		"a_minus_tall": {"dir": even, "minus": uneven + "5.png"}, "a_minus_ok": {"dir": even, "minus": even + "minus.png"}, "a_none": {"dir": bare}},
		"damage": {"crit_scale": 0, "extra": 1}, "combo": {"unit_height": 0, "pop_time": 0, "pop_from": 0, "pop_peak": 1.0, "extra": 1},
		"units": {"en": "res://assets/ui/digits/unit_hit_en.png", "zh_CN": "res://probe_digits/missing/unit.png", "fr": 5}, "extra": 1})
	DigitDB._loaded = true
	var errs := DigitDB.errors
	var said := func(part: String) -> bool:
		for e in errs:
			if str(e).contains(part):
				return true
		return false
	_check(errs.size() == 33 and said.call("sets 里的一项要有名字") and said.call("数字 'a_junk' 要是一个对象") and said.call("数字 'a_key' 里有不认识的字段 'extra'")
		and said.call("数字 'a_color' 的 color 写的不像颜色") and said.call("数字 'a_height' 的 height 要是一个 > 0 的数") and said.call("数字 'a_height4' 的 height 要是一个 > 0 的数")
		and said.call("数字 'a_gap' 的 gap 要是一个 >= 0 的数") and said.call("数字 'a_missing' 的 7.png 读不出图") and said.call("数字 'a_uneven' 的十张图要一样高")
		and said.call("数字 'a_minus_junk' 的 minus 读不出图") and said.call("数字 'a_minus_empty' 的 minus 要是负号的图的路径") and said.call("数字 'a_minus_tall' 的 minus 要和数字的图一样高")
		and said.call("配置文件 里有不认识的字段 'extra'") and said.call("配置文件的 damage 里有不认识的字段 'extra'") and said.call("damage 的 crit_scale 要是一个 > 0 的数")
		and said.call("配置文件的 combo 里有不认识的字段 'extra'") and said.call("combo 的 unit_height 要是一个 > 0") and said.call("combo 的 pop_time 要是一个 > 0")
		and said.call("combo 的 pop_from 要是一个 > 0") and said.call("combo 的 pop_peak 要是一个 > 1 的数") and said.call("units 的 zh_CN 读不出图") and said.call("units 的 fr 读不出图"),
		"DIGITS CONFIG: a nameless set, junk, unknown keys, a colour / height / gap / crit scale / unit height / pop figure written wrong, ten missing pictures, pictures of different heights, a minus sign that cannot be read / is empty / is not as tall as the digits and unit pictures that cannot be read are each reported  [%d messages, first: '%s']" % [errs.size(), _first_err(errs)])
	var kept := (DigitDB.color("a_color") == Color.WHITE and DigitDB.height("a_height") == 48.0 and DigitDB.height("a_height2") == 48.0
		and DigitDB.height("a_height3") == 48.0 and DigitDB.height("a_height4") == 48.0 and DigitDB.gap("a_gap") == 0.04
		and DigitDB.color("a_ok") == Color("123456") and DigitDB.height("a_ok") == 33.0 and DigitDB.gap("a_ok") == 0.0 and DigitDB.crit_height("a_ok") == 50.0
		and DigitDB.crit_scale() == 1.5 and DigitDB.unit_height() == 26.0 and is_equal_approx(DigitDB.pop_time(), 0.22)
		and DigitDB.pop_from() == 0.5 and DigitDB.pop_peak() == 1.2)
	_check(kept, "DIGITS CONFIG: what was written wrong goes by its default (a zero / negative / textual / boolean height, a negative gap, a zero crit scale, bad pop figures), what was written right is kept (33 px rounds its critical number to 50, a gap of 0, the colour)")
	var pictures := (DigitDB.ready("a_key") and DigitDB.ready("a_ok") == false and DigitDB.ready("a_missing") == false and DigitDB.ready("a_uneven") == false
		and DigitDB.color("a_missing") == Color("123456") and DigitDB.height("a_missing") == 77.0 and DigitDB.glyph("a_missing", 0) == null
		and DigitDB.ready("a_minus_junk") and DigitDB.minus("a_minus_junk") == null and DigitDB.ready("a_minus_empty") and DigitDB.minus("a_minus_empty") == null
		and DigitDB.ready("a_minus_tall") and DigitDB.minus("a_minus_tall") == null and DigitDB.ready("a_minus_ok") and DigitDB.minus("a_minus_ok") != null
		and DigitDB.ready("a_none") and DigitDB.minus("a_none") == null and DigitDB.glyph("a_key", 3) != null and DigitDB.glyph("a_key", 10) == null and DigitDB.glyph("a_key", -1) == null)
	_check(pictures, "DIGITS CONFIG: a set with a missing picture or pictures of different heights has no pictures of its own but keeps its colour and height; a set with no usable minus sign still has its digits (the bar is drawn instead); an unknown key does not stop the set from being read")
	I18n.set_locale("zh_CN")
	var fell_back := DigitDB.unit_image()
	I18n.set_locale("en")
	_check(fell_back != null and fell_back.resource_path == "res://assets/ui/digits/unit_hit_en.png", "DIGITS CONFIG: a language whose unit picture cannot be read takes the English one")
	# 不清空接着读(不 _reset、连着 _parse): 写对了的都读进来, 上一份(写坏的那一份)不带过来; errors 是 _reset 才清的, 还是那 33 条
	DigitDB._parse({"sets": {"a": {"dir": even, "minus": even + "minus.png", "gap": 0.2, "height": 40}}, "damage": {"crit_scale": 2.0}, "combo": {"unit_height": 40, "pop_time": 0.5, "pop_from": 0.8, "pop_peak": 1.5}, "units": {}})
	DigitDB._loaded = true
	var fresh := (DigitDB.errors.size() == 33 and DigitDB.ready("a") and DigitDB.minus("a") == Art.texture(even + "minus.png") and DigitDB.gap("a") == 0.2 and DigitDB.height("a") == 40.0 and DigitDB.crit_scale() == 2.0
		and DigitDB.crit_height("a") == 80.0 and DigitDB.unit_height() == 40.0 and DigitDB.pop_time() == 0.5 and DigitDB.pop_from() == 0.8 and DigitDB.pop_peak() == 1.5
		and DigitDB.unit_image() == null and DigitDB.height("a_height") == 48.0 and DigitDB.ready("a_missing") == false)
	_check(fresh, "DIGITS CONFIG: read again with everything written right the new values are in place and nothing of the table read before remains (a set that is gone, the unit pictures); the old messages stay until _reset")
	# 再读一份什么都不写的: 全部回到默认值(上一份的 40 / 2.0 / 0.2 ... 不带过来)
	DigitDB._parse({"sets": {"a": {"dir": even}}})
	var cleared := (DigitDB.errors.size() == 33 and DigitDB.crit_scale() == 1.5 and DigitDB.unit_height() == 26.0 and DigitDB.pop_time() == 0.22
		and DigitDB.pop_from() == 0.5 and DigitDB.pop_peak() == 1.2 and DigitDB.gap("a") == 0.04 and DigitDB.height("a") == 48.0 and DigitDB.minus("a") == null
		and DigitDB.ids() == ["a"] and DigitDB.ready("a_key") == false and DigitDB.minus("a_minus_ok") == null and DigitDB.unit_image() == null)
	_check(cleared, "DIGITS CONFIG: reading again without those keys puts the defaults back (nothing is carried over from the table read before - not the values, not a set, its pictures or its minus sign, not the unit pictures)")
	DigitDB._parse({"sets": [], "damage": 5, "combo": "x", "units": 7})
	_check(DigitDB.errors.size() == 37 and DigitDB.ids().is_empty() and DigitDB.unit_image() == null and DigitDB.crit_scale() == 1.5 and DigitDB.ready("a") == false,
		"DIGITS CONFIG: sets / damage / combo / units that are not objects are reported and leave the defaults")
	# 不是有限的数也不收(JSON 里写 1e999 读进来就是无穷大): 报一条、先按默认值算
	DigitDB._parse({"damage": {"crit_scale": INF}, "sets": {"a": {"height": -INF}}})
	_check(DigitDB.errors.size() == 39 and DigitDB.crit_scale() == 1.5 and DigitDB.height("a") == 48.0, "DIGITS CONFIG: a number that is not finite (Infinity) counts as written wrong")
	for key in fakes:
		Art._textures.erase(key)
	DigitDB._reset()
	DigitDB.ensure_loaded()
	_check(DigitDB.errors.is_empty() and DigitDB.ready(DigitDB.PHYSICAL) and DigitDB.ready(DigitDB.COMBO) and DigitDB.height(DigitDB.PHYSICAL) == 48.0 and DigitDB.pop_time() == 0.22,
		"DIGITS CONFIG: the real table loads again after the probes")

## 量宽 / 每个字符画在哪 / 画不画(不进场景)
func _test_digits_rules() -> void:
	var drawable := DigitDB.drawable("123", DigitDB.PHYSICAL) and DigitDB.drawable("-12", DigitDB.MAGIC) and DigitDB.drawable("0", DigitDB.SHIELD) and DigitDB.drawable("9", DigitDB.COMBO)
	var refused := true
	for text in ["", "-", "1-2", "a1", "1.5", "12a", "+5", " 1", "1 "]:
		refused = refused and not DigitDB.drawable(text, DigitDB.PHYSICAL)
	_check(drawable and refused and not DigitDB.drawable("12", "nope") and not DigitDB.drawable("12", ""),
		"DIGITS RULE: a set with pictures draws strings of digits with an optional leading minus - nothing else (other characters, a bare minus, or a set without pictures fall back to the font)")
	# 负号 66 x 128 -> 24.75 宽, 1 是 70 x 128 -> 26.25, 2 是 94 x 128 -> 35.25; 之间各隔 48 x 0.04 = 1.92
	var w := DigitDB.width("-12", DigitDB.PHYSICAL, 48.0)
	_check(is_equal_approx(w, _digits_width("-12", 48.0, 0.04)) and absf(w - 90.09) < 0.001 and absf(DigitDB.width("12", DigitDB.PHYSICAL, 72.0) - 95.13) < 0.001
		and is_equal_approx(DigitDB.width("7", DigitDB.SHIELD, 48.0), 36.375) and DigitDB.width("x", DigitDB.PHYSICAL, 48.0) == -1.0 and DigitDB.width("12", "nope", 48.0) == -1.0,
		"DIGITS RULE: the width of a digit string is its pictures scaled to the height asked for plus the gaps - '-12' at 48 px is 90.09, '12' at 72 px is 95.13; anything that cannot be drawn is -1")
	# 居中在 x = 100: 整串 90.09 宽, 左沿 54.955; 竖直方向以 y = 200 为中线(上沿 176)
	var want := [Rect2(54.955, 176.0, 24.75, 48.0), Rect2(81.625, 176.0, 26.25, 48.0), Rect2(109.795, 176.0, 35.25, 48.0)]
	var boxes := DigitDB.rects("-12", DigitDB.PHYSICAL, 48.0, Vector2(100.0, 200.0), 0)
	var laid := boxes.size() == 3
	for i in mini(boxes.size(), want.size()):
		laid = laid and _rect_close(boxes[i], want[i])
	# 右对齐(右沿对着 100)/ 左对齐(左沿对着 100): "12" 是 63.42 宽
	var right := DigitDB.rects("12", DigitDB.PHYSICAL, 48.0, Vector2(100.0, 200.0), -1)
	var left := DigitDB.rects("12", DigitDB.PHYSICAL, 48.0, Vector2(100.0, 200.0), 1)
	_check(laid and right.size() == 2 and _rect_close(right[0], Rect2(36.58, 176.0, 26.25, 48.0)) and absf(right[1].end.x - 100.0) < 0.01
		and left.size() == 2 and absf(left[0].position.x - 100.0) < 0.01 and absf(left[1].end.x - 163.42) < 0.01,
		"DIGITS RULE: each character gets a box of the height asked for, centred on the line asked for and laid out left to right with the gap; the whole string is centred / right-aligned / left-aligned on the point given")
	_check(DigitDB.rects("a1", DigitDB.PHYSICAL, 48.0, Vector2.ZERO, 0).is_empty() and DigitDB.rects("12", "nope", 48.0, Vector2.ZERO, 0).is_empty(), "DIGITS RULE: nothing that cannot be drawn gets a box")
	# 画: 画得了的返回 true, 画不了的 false
	var layer := CanvasLayer.new()
	get_tree().root.add_child(layer)
	var canvas := Control.new()
	canvas.size = Vector2(400, 300)
	layer.add_child(canvas)
	var drew := [0]
	var painter := func() -> void:
		var ok: bool = DigitDB.draw(canvas, "12", DigitDB.PHYSICAL, 48.0, Vector2(200.0, 100.0), 0) and DigitDB.draw(canvas, "-7", DigitDB.SHIELD, 48.0, Vector2(200.0, 100.0), -1, 0.5)
		ok = ok and DigitDB.draw(canvas, "307", DigitDB.COMBO, 60.0, Vector2(20.0, 150.0), 1)
		var refused_draw: bool = DigitDB.draw(canvas, "x", DigitDB.PHYSICAL, 48.0, Vector2.ZERO, 0) or DigitDB.draw(canvas, "12", "nope", 48.0, Vector2.ZERO, 0)
		drew[0] = 1 if ok and not refused_draw else -1
	canvas.draw.connect(painter)
	canvas.queue_redraw()
	await _step(3)
	_check(drew[0] == 1, "DIGITS RULE: drawing a digit string of a set with pictures works (centred, right-aligned, left-aligned, half transparent) and drawing anything else refuses")
	layer.queue_free()
	await _step(1)
	# 间隔按配置: 写 0 就挨着
	var even := "res://probe_digits/even/"
	var fakes: Array = []
	for n in 10:
		Art._textures[even + "%d.png" % n] = ImageTexture.create_from_image(Image.create(40, 50, false, Image.FORMAT_RGBA8))
		fakes.append(even + "%d.png" % n)
	DigitDB._reset()
	DigitDB._parse({"sets": {"a": {"dir": even, "gap": 0.0}}})
	DigitDB._loaded = true
	var tight := DigitDB.errors.is_empty() and DigitDB.ready("a") and is_equal_approx(DigitDB.width("12", "a", 50.0), 80.0)
	var tight_boxes := DigitDB.rects("-1", "a", 50.0, Vector2.ZERO, 1)
	# 没有负号的图: 负号那一格是横杠的长度(50 x 0.36 = 18), 数字紧跟着它
	tight = tight and tight_boxes.size() == 2 and _rect_close(tight_boxes[0], Rect2(0.0, -25.0, 18.0, 50.0)) and _rect_close(tight_boxes[1], Rect2(18.0, -25.0, 40.0, 50.0))
	_check(tight, "DIGITS RULE: the gap is the set's own (0.04 of the height unless written; 0 puts the digits side by side); without a minus picture the leading minus gets a slot as wide as the bar that is drawn there")
	for key in fakes:
		Art._textures.erase(key)
	DigitDB._reset()
	DigitDB.ensure_loaded()
	_check(DigitDB.errors.is_empty() and DigitDB.ready(DigitDB.PHYSICAL), "DIGITS RULE: the real table is back after the probes")

## 两个矩形差不太多(1 / 100 像素以内)
func _rect_close(a: Rect2, b: Rect2) -> bool:
	return absf(a.position.x - b.position.x) < 0.01 and absf(a.position.y - b.position.y) < 0.01 and absf(a.size.x - b.size.x) < 0.01 and absf(a.size.y - b.size.y) < 0.01

## 打起来的时候: 物理的红 / 魔法的橙(打出的和挨到的一样)、暴击放大、被护盾吸收的白; 持续伤害的跳数还是字体画的;
## 连击数每多一下弹一下(从半倍升到 1.2 倍再落回 1); 没配图的时候都退回字体画
func _test_digits_ui() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var hud: CanvasLayer = main.get_node("HUD")
	var readout: Control = hud.combo_readout()
	var lane := 464.0
	await _step(2)
	# ---- 连击数弹一下的两条边上的(探针: 直接记数; 还没打过, 连击数是干净的 0): 归零的同一帧又打中——界面还没看到归零, 数看着没变(1 -> 1)——也要弹
	battle.combo.add()
	await _step(2)
	var first_pop: bool = readout.visible and readout.pop_left() > 0.0 and readout.pop_scale() < 0.7
	await _step(16)
	battle.combo.reset()
	battle.combo.add()
	await _step(2)
	_check(first_pop and readout.visible and readout.pop_left() > 0.0 and readout.pop_scale() < 0.7 and readout.count_text() == "1",
		"DIGITS UI: a hit landing on the very frame the count goes back to 0 still pops - the readout goes by how many hits were added, not by the count (which looks unchanged: 1 -> 1)  [%.2f]" % readout.pop_scale())
	battle.combo.reset()
	await _step(20)
	var calm := func() -> bool:
		return player.state == Entity.State.IDLE
	var slime := _spawn_monster(main, "slime", Vector2(720.0, lane))
	slime.max_hp = 5000
	slime.hp = 5000
	var line_up := func() -> void:
		player.global_position = _at(main, Vector2(620.0, lane))
		player.velocity = Vector2.ZERO
		player.facing = 1
		slime.global_position = _at(main, Vector2(720.0, lane))
		slime.velocity = Vector2.ZERO
	await _step(2)
	line_up.call()
	await _step(2)
	var hit := func(def: AttackDef) -> int:
		line_up.call()
		var before := slime.hp
		player.start_attack(def)
		return before
	var plain := AttackDef.make({"duration": 0.4, "active_from": 0.1, "active_to": 0.2, "box": Rect2(4, 0, 220, 124), "damage": 5, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var spell := AttackDef.make({"duration": 0.4, "active_from": 0.1, "active_to": 0.2, "box": Rect2(4, 0, 220, 124), "damage": 9, "magic": true, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	# 物理的一下: 红的那一套
	var hp0: int = hit.call(plain)
	await _step(8)
	var red := _floating_node(main, "-%d" % (hp0 - slime.hp))
	var lane_line := _floating_node(main, "L%d" % slime.arena.lane_of(slime.global_position.y))
	_check(slime.hp < hp0 and red != null and red.digits == DigitDB.PHYSICAL and red.font_size == 48 and red.color == DigitDB.color(DigitDB.PHYSICAL)
		and DigitDB.drawable(red.text, red.digits) and lane_line != null and absf(lane_line.position.y - red.position.y - 40.0) < 0.5,
		"DIGITS UI: a physical hit the character deals floats as the red (physical) set, 48 px tall; the lane line under it keeps 16 px below the number")
	await _until(calm, 90)
	# 魔法的一下: 橙的那一套
	var hp1: int = hit.call(spell)
	await _step(8)
	var orange := _floating_node(main, "-%d" % (hp1 - slime.hp))
	_check(slime.hp < hp1 and orange != null and orange.digits == DigitDB.MAGIC and orange.font_size == 48 and DigitDB.drawable(orange.text, orange.digits),
		"DIGITS UI: a magic hit (the segment is magic) floats as the orange (magic) set")
	await _until(calm, 90)
	# 暴击: 同一套放大到 72, 上面一行 CRITICAL(22 号, 底边离数字上沿 8)
	player.crit_rate = 100.0
	var hp2: int = hit.call(plain)
	await _step(8)
	var big := _floating_newest(main, "-%d" % (hp2 - slime.hp))   # 最新的那一个: 数值碰巧和前一下一样的时候, 前面那个可能还没飘没
	var tag := _floating_node(main, "CRITICAL")
	player.crit_rate = 0.0
	_check(big != null and big.digits == DigitDB.PHYSICAL and big.font_size == 72 and tag != null and tag.font_size == 22 and tag.color == UiKit.KEY
		and absf(tag.position.y - big.position.y + 44.0) < 0.5, "DIGITS UI: a critical hit is the same set 1.5x as tall (72 px) with CRITICAL above it  [%s %s %s | %s %s %s %s]" % [str(big), big.digits if big != null else "-", big.font_size if big != null else -1, str(tag), tag.font_size if tag != null else -1, tag.color if tag != null else Color.BLACK, (tag.position.y - big.position.y) if tag != null and big != null else 0.0])
	await _until(calm, 90)
	await _step(50)   # 等前面几个数字飘没(它们的字和下面的不重样, 这里只是别让它们堆着)
	# 挨到的: 和打出的一个样(物理红、魔法橙)
	player.evasion = 0.0   # 猎鹰之戒给了 2% 回避: 这两下都要挨实
	var taken_numbers: Array = []
	for def in [plain, spell]:
		await _until(calm, 90)
		player.global_position = _at(main, Vector2(620.0, lane))
		player.velocity = Vector2.ZERO
		slime.global_position = _at(main, Vector2(720.0, lane))
		slime.velocity = Vector2.ZERO
		slime.facing = -1
		await _step(2)
		var before: int = player.hp
		var taken0: int = battle.hits_taken
		slime.start_attack(def)
		await _until(func() -> bool: return battle.hits_taken > taken0, 40)
		var taken_float := _floating_node(main, "-%d" % (before - int(player.hp)))   # 飘字 0.75 秒就没: 当场记下是哪一套、多高
		taken_numbers.append([taken_float.digits, taken_float.font_size] if taken_float != null else ["none", 0])
		await _until(func() -> bool: return slime.state != Entity.State.ATTACK, 90)
	var hurt: Array = taken_numbers[0] if taken_numbers.size() == 2 else []
	var hurt_magic: Array = taken_numbers[1] if taken_numbers.size() == 2 else []
	_check(not hurt.is_empty() and hurt[0] == DigitDB.PHYSICAL and hurt[1] == 48 and not hurt_magic.is_empty() and hurt_magic[0] == DigitDB.MAGIC and hurt_magic[1] == 48,
		"DIGITS UI: damage the character takes is coloured the same way as what they deal - a physical hit red, a magic hit orange")
	await _until(calm, 90)
	player.hp = player.max_hp
	await _step(50)
	# 被护盾吸收的: 白的一套(哪种护盾都一样), 在头顶上
	slime.facing = 1
	line_up.call()
	var absorbed := []
	var hook := func(e: Entity, kind: int, amount: int) -> void: absorbed.append([e, kind, amount])
	battle.shield_absorbed.connect(hook)
	slime.gain_shield(CharacterDB.Shield.MAGIC, Entity.SHIELD_FOREVER, 100)
	await _step(2)
	var hp3: int = hit.call(spell)
	await _until(func() -> bool: return not absorbed.is_empty(), 20)   # 吸收的那一下: 数字刚飘出来(还没往上走)的时候量它在哪
	var first_absorbed: Array = absorbed[0] if not absorbed.is_empty() else []
	var white := _floating_newest(main, "-%d" % int(first_absorbed[2])) if first_absorbed.size() == 3 else null   # 白的数字写的是吸收了多少
	_check(absorbed.size() == 1 and first_absorbed.size() == 3 and first_absorbed[1] == CharacterDB.Shield.MAGIC and slime.hp == hp3 and white != null and white.digits == DigitDB.SHIELD and white.font_size == 48
		and white.color == Color.WHITE and absf(white.position.y - (slime.global_position.y - slime.bounds.size.y - 26.0)) < 0.5 and DigitDB.drawable(white.text, white.digits),
		"DIGITS UI: the part a shield swallows floats above the shielded one's head as the white set (48 px), whatever kind of shield it was  [%s | hp %d -> %d | %s]" % [str(absorbed), hp3, slime.hp, ("%.1f vs %.1f, %s %d" % [white.position.y, slime.global_position.y - slime.bounds.size.y - 26.0, white.digits, white.font_size]) if white != null else "no white number"])
	await _until(calm, 90)
	slime.shields.clear()
	battle.shield_absorbed.disconnect(hook)
	# 持续伤害的一跳: 还是字体画的小数字(按异常状态自己的颜色), 不是数字字库
	var ticks := []
	var tick_hook := func(_t: Entity, _k: String, _s: Entity, n: int) -> void: ticks.append(n)
	battle.ailment_ticked.connect(tick_hook)
	slime.apply_ailment({"kind": "burn", "chance": 100.0, "time": 2.0, "damage": 50.0}, player)
	await _until(func() -> bool: return not ticks.is_empty(), 40)   # 持续伤害每 0.5 秒一跳
	var ticked := _floating_newest(main, "-%d" % int(ticks[0])) if not ticks.is_empty() else null
	_check(ticked != null and ticked.digits == "" and ticked.font_size == 14 and ticked.color == AilmentDB.ailment("burn").color,
		"DIGITS UI: a damage-over-time tick is still the small number in the ailment's own colour, drawn with the font")
	battle.ailment_ticked.disconnect(tick_hook)
	# ---- 连击数: 每多打中一下弹一下(探针: 直接记一下)。0.22 秒 = 13.2 帧: 从 0.5 倍升到 1.2 倍(第 8 帧最高), 再落回 1 倍(第 14 帧起)。
	# 逐帧采样(记下连击数之后第 k 次采样 = 弹钟走了 k 帧; 先量过, 数和算的一样): 0.53 0.61 0.73 0.86 0.98 1.10 1.17 1.20 1.18 1.13 1.08 1.03 1.00 1 ...
	battle.combo.reset()
	await _step(20)
	battle.combo.add()
	var scales: Array[float] = []
	for f: int in 18:
		await _step(1)
		scales.append(readout.pop_scale())
	var up := scales[0] >= 0.5 and scales[0] < 0.6 and absf(scales[1] - 0.6114) < 0.02 and absf(scales[3] - 0.8553) < 0.02
	for i in range(1, 8):
		up = up and scales[i] > scales[i - 1]
	var down := absf(scales[7] - 1.2) < 0.01 and absf(scales[8] - 1.1783) < 0.01
	for i in range(8, 13):
		down = down and scales[i] < scales[i - 1]
	var settled := scales[12] > 1.0 and scales[12] < 1.01
	for i in range(13, scales.size()):
		settled = settled and scales[i] == 1.0
	_check(readout.visible and readout.count_text() == "1" and up and down and settled and readout.pop_left() == 0.0,
		"DIGITS UI: the first hit makes the combo count pop - it starts at half size, rises smoothly past its size to 1.2x on the 8th frame, comes back down and is exactly 1x from the 14th frame on  [%s]" % str(scales))
	# 不再打中: 不弹
	await _step(4)
	var idle: float = readout.pop_left()
	battle.combo.add()
	await _step(2)
	var again: bool = readout.pop_left() > 0.0 and readout.pop_scale() < 0.7 and readout.count_text() == "2"
	_check(idle == 0.0 and again, "DIGITS UI: every further hit pops it again (nothing pops while no hit lands)")
	# 弹到一半又打中: 从头弹
	await _step(3)
	var mid: float = readout.pop_scale()
	battle.combo.add()
	await _step(2)
	var restarted: bool = readout.pop_scale() < mid and readout.count_text() == "3"
	_check(mid > 0.7 and restarted, "DIGITS UI: a hit in the middle of a pop starts it over  [%.2f -> %.2f]" % [mid, readout.pop_scale()])
	# 弹到一半归零: 连击数收走, 弹的钟也收掉
	battle.combo.reset()
	await _step(2)
	_check(not readout.visible and readout.pop_scale() == 1.0 and readout.pop_left() == 0.0, "DIGITS UI: the count going back to 0 hides the readout, also in the middle of a pop (nothing keeps scaling unseen)")
	battle.combo.add()
	await _step(2)
	_check(readout.visible and readout.pop_left() > 0.0, "DIGITS UI: the first hit of a new combo pops again")
	await _step(16)
	# 单位的图跟着语言(数字不变)
	var wide_en: float = readout.size.x
	I18n.set_locale("zh_CN")
	await _step(2)
	var in_zh: bool = readout.unit_is_art() and readout.number_is_art() and DigitDB.unit_image() != null and DigitDB.unit_image().resource_path.ends_with("unit_hit_zh.png") and readout.size.x < wide_en
	I18n.set_locale("en")
	await _step(2)
	_check(in_zh and readout.size.x == wide_en and readout.unit_is_art(), "DIGITS UI: the unit picture follows the language (击 is narrower than hit), the number's pictures do not change")
	# ---- 没配图: 数字用字体画(那一套的 color)、连击数的数字和单位都用字体画, 面板按字体的量
	DigitDB._reset()
	DigitDB._parse({})
	DigitDB._loaded = true
	battle.combo.add()
	await _step(2)
	var font := UiKit.font()
	var want := UiKit.PANEL_SIDE + font.get_string_size("2", HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x + 10.0 + font.get_string_size("hit", HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + UiKit.PANEL_SIDE
	var want_h := UiKit.PANEL_TOP + 44.0 * 0.72 + UiKit.PANEL_BOTTOM
	var fell_back: bool = readout.visible and readout.count_text() == "2" and not readout.number_is_art() and not readout.unit_is_art() and is_equal_approx(readout.size.x, want) and is_equal_approx(readout.size.y, want_h)
	await _until(calm, 90)
	line_up.call()
	await _step(50)
	var hp4: int = hit.call(plain)
	await _step(8)
	var as_text := _floating_newest(main, "-%d" % (hp4 - slime.hp))
	fell_back = fell_back and as_text != null and as_text.digits == DigitDB.PHYSICAL and as_text.color == Color.WHITE and not DigitDB.drawable(as_text.text, as_text.digits)
	_check(fell_back, "DIGITS UI: with no pictures configured the damage number falls back to the font in the set's colour (white when it has none) and the combo count is text again, laid out by the font")
	DigitDB._reset()
	DigitDB.ensure_loaded()
	battle.combo.add()
	await _step(2)
	_check(DigitDB.errors.is_empty() and readout.number_is_art() and readout.unit_is_art(), "DIGITS UI: the real table is back after the probe")
	battle.combo.reset()
	await _step(2)
	await _drop(main)
