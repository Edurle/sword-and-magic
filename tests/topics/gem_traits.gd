extends "res://tests/harness.gd"
## 普通珠宝词缀。固定种子遍历可抽取范围；另测已镶属性、改型、共鸣与传奇的计算顺序。

func _pair(stat: String, skill: String, tier := 3) -> Array:
	return [{"key":stat,"tier":tier},{"key":skill,"tier":tier}]

func _wear_pair(b: StarBook, root: String, id: String, lines: Array) -> void:
	b.jewels.earn(id,10)
	b.jewels.facets[id] = {"active":lines}
	b.jewels.set_stone(root,id,b.lit)

func _test_gem_traits_table() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GemTraits.FILE))
	_check(GemTraits.cost() == 2 and GemTraits.lock_cost() == 2 and GemTraits.errors.is_empty() and GemTraits.validate(raw) == "","GEM TRAITS: base and lock prices load from a valid table")
	var bad := raw.duplicate(true)
	bad.stats.extra = [1,2,3]
	_check(GemTraits.validate(bad) != "","GEM TRAITS: refuse unknown stats")
	bad = raw.duplicate(true)
	bad.skills.echo = [1,2,2]
	_check(GemTraits.validate(bad) != "","GEM TRAITS: strict tier progression")
	bad.skills.echo = [1,2,1000]
	_check(GemTraits.validate(bad) != "","GEM TRAITS: reject overpowered form modifiers")
	bad = raw.duplicate(true)
	bad.lock_cost = 0
	_check(GemTraits.validate(bad) != "","GEM TRAITS: no zero lock price")
	var rows := _pair("hp","flat")
	var parsed: Variant = JSON.parse_string(JSON.stringify(rows))
	_check(GemTraits.valid(parsed) and GemTraits.value(parsed[0]) == 50 and GemTraits.value(parsed[1]) == 3,"GEM TRAITS: whole JSON tiers resolve through the table")
	_check(not GemTraits.valid([rows[1],rows[0]]) and not GemTraits.valid(_pair("hp","crit")) and not GemTraits.valid([rows[0]]) and not GemTraits.valid(null),"GEM TRAITS: enforce two ordered pools")
	rows[1].bonus = 1000
	_check(not GemTraits.valid(rows) and GemTraits.describe(rows[1]).is_empty(),"GEM TRAITS: raw bonuses cannot be injected")
	var invalid := false
	for v: Variant in [null,0,-1,4,1.5,true,"2"]:
		rows = _pair("str","power")
		rows[0].tier = v
		invalid = invalid or GemTraits.valid(rows)
	_check(not invalid,"GEM TRAITS: tier must be an integer from one to three")

func _test_gem_traits_roll() -> void:
	var rng := RandomNumberGenerator.new()
	var twin := RandomNumberGenerator.new()
	rng.seed = 197
	twin.seed = 197
	var seen := [{},{}]
	var consistent := true
	for i in 512:
		var roll := GemTraits.roll(rng)
		if not GemTraits.valid(roll) or roll != GemTraits.roll(twin):
			consistent = false
			break
		for j in 2:
			var line: Dictionary = roll[j]
			if GemTraits.describe(line).is_empty():
				consistent = false
			seen[j][line.key+str(line.tier)] = true
	_check(consistent and seen[0].size() == 27 and seen[1].size() == 21,"GEM TRAITS: seeded independent streams reproduce every tier and description")
	var state := rng.state
	var first := _pair("hp","flat",1)
	var saved := first.duplicate(true)
	_check(GemTraits.roll(rng,[],1).is_empty() and GemTraits.roll(rng,first,2).is_empty() and GemTraits.roll(rng,first,-2).is_empty() and GemTraits.roll(rng,[{}]).is_empty() and rng.state == state,"GEM TRAITS: invalid locks and pairs cannot advance the stream")
	var different := true
	var rerated := false
	for i in 384:
		var lock := i%3-1
		var next := GemTraits.roll(rng,first,lock)
		if not GemTraits.valid(next):
			different = false
			break
		for j in 2:
			if (next[j] == first[j]) != (j == lock):
				different = false
			if j != lock and next[j].key == first[j].key:
				rerated = true
		if lock >= 0:
			next[lock].tier = 3
	_check(different and rerated,"GEM TRAITS: unlocked lines always change, including same key at a different tier")
	_check(first == saved,"GEM TRAITS: copied locks do not share caller dictionaries")

func _test_gem_traits_stats() -> void:
	var b := StarBook.new()
	b.light("prism",30)
	b.light("iron",30)
	_wear_pair(b,"shell","amber",_pair("all_res","flat"))
	_wear_pair(b,"iron","ruby",_pair("all_res","flat",2))
	var stats := b.stats()
	_check(stats.get("res_fire") == 13 and stats.get("res_ice") == 13 and stats.get("res_light") == 5 and stats.get("res_dark") == 5,"GEM TRAITS: two prefixes stack once apiece on top of Cold rain")
	_check(stats.get("el_light") == 12 and b.mods(stats).get("flat") == 12,"GEM TRAITS: global resistance conversion sees both prefixes while amber sees only the original sixteen")
	b.jewels.facets.ruby.pending = _pair("hp","power")
	_check(b.stats() == stats and not b.mods(stats).has("power"),"GEM TRAITS: pending lines never leak into either calculation")
	b.refund("iron")
	_check(b.stats().get("res_light") == 3 and b.mods(b.stats()).get("flat") == 8,"GEM TRAITS: refund removes only the unequipped contribution")
	var dark := {}
	GemTraits.add_stats(dark,b.jewels,{})
	GemTraits.add_mods(dark,b.jewels,{})
	_check(dark.is_empty(),"GEM TRAITS: an unlit socket grants nothing")
	b.reset()
	_check(b.stats().is_empty() and b.mods({}).is_empty() and b.jewels.lines("amber") == _pair("all_res","flat"),"GEM TRAITS: refund preserves the rolls in the case")

func _test_gem_traits_forms() -> void:
	var b := StarBook.new()
	var spell := SkillDB.skill("thunder_strike")
	var defaults := StarMotion.rules().duplicate(true)
	b.light("echo",30)
	b.light("shell",30)
	_wear_pair(b,"pulse","chime",_pair("attack_speed","echo"))
	_wear_pair(b,"shell","dew",_pair("cast_speed","echo",2))
	var plan := b.mods({})
	var move := SkillDB.attack(spell,1)
	StarMotion.apply(move,"echo",plan)
	_check(move.damage == 66 and move.segments.size() == 3 and plan.get("echo",{}).get("split") == 41,"GEM TRAITS: two Echo lines stack on both chime ratios without losing the fourth hit")
	var salvo := SkillDB.attack(SkillDB.skill("rivet_salvo"),1)
	var base := salvo.damage
	StarMotion.apply(salvo,"echo",plan)
	_check(salvo.segments.size() == 8 and salvo.damage == roundi(base*0.41),"GEM TRAITS: original multi-hit attacks use the split ratio")
	_check(b.mods({}) == plan and b.jewels.edits("echo",b.lit).get("echo") == 28 and StarMotion.rules() == defaults,"GEM TRAITS: repeated previews do not modify shared rules or resonance")
	b.jewels.set_stone("pulse","",b.lit)
	plan = b.mods({})
	_check(plan.get("echo",{}).get("echo") == 36 and plan.get("echo",{}).get("split") == 53 and not plan.echo.has("beats"),"GEM TRAITS: off-path specialization falls back to unmodified base ratios")
	b.refund("echo")
	_check(not b.mods({}).has("echo"),"GEM TRAITS: specialist sleeps without its form")
	b.reset()
	b.light("focus",30)
	_wear_pair(b,"iron","gloom",_pair("str","focus"))
	move = SkillDB.attack(spell,1)
	var start := move.active_from
	StarMotion.apply(move,"focus",b.mods({}))
	_check(move.damage == 322 and move.active_from == start,"GEM TRAITS: focus stacks with the zero-windup jewel")
	b.reset()
	b.light("bind",30)
	_wear_pair(b,"knot","rime",_pair("int","bind"))
	move = SkillDB.attack(spell,1)
	StarMotion.apply(move,"bind",b.mods({}))
	_check(move.damage == 110 and move.ailment.get("kind") == "root" and move.ailment.get("time") == 2.2,"GEM TRAITS: longer root preserves the jewel damage tradeoff")

func _test_gem_traits_direct() -> void:
	var b := StarBook.new()
	b.light("echo",30)
	b.light("shell",30)
	_wear_pair(b,"pulse","chime",_pair("str","flat"))
	_wear_pair(b,"shell","dew",_pair("hp","power"))
	var spell := SkillDB.skill("thunder_strike")
	var move := SkillDB.attack(spell,1)
	StarMotion.apply(move,"echo",b.mods({}))
	_check(move.damage == 61 and move.segments.size() == 3 and move.segments.all(func(hit: AttackDef) -> bool: return hit.damage == 61),"GEM TRAITS: chime, power and flat apply in this order on every hit")
	move = SkillDB.attack(spell,1)
	StarMotion.apply(move,"",b.mods({}))
	_check(move.damage == 200 and move.segments.is_empty(),"GEM TRAITS: unbound attacks do not get bonus damage")
	_wear_pair(b,"pulse","ruby",_pair("move_speed","stun"))
	_wear_pair(b,"shell","aero",_pair("ailment_resist","afflict"))
	move = SkillDB.attack(spell,1)
	StarMotion.apply(move,"echo",b.mods({}))
	_check(is_equal_approx(move.stun,0.45) and move.ailment.get("kind") == "shock" and move.ailment.get("chance") == 10.0,"GEM TRAITS: stun milliseconds and shock chance feed the normal hit rules")

func _test_gem_traits_volley() -> void:
	var old := Game.new_class
	Game.new_class = "archer"
	var main := await _spawn()
	Game.new_class = old
	var g := _game(main)
	var p := g.player
	var b := p.stars
	b.light("echo",1)
	_wear_pair(b,"pulse","chime",_pair("cd_recovery","flat"))
	g.enter_training()
	(g.place as TrainingGround).lend_skills()
	var def := SkillDB.skill("whistling_arrow")
	p.skills.set_slot(0,def.id)
	b.assign("echo",def.id,p.class_id)
	b.light("iron",30)
	b.jewels.set_stone("iron","volley",b.lit)
	await _step(3)
	p.special = 20
	var preview := StarText.preview(p,def,"echo",b.mods(p.stat_bonuses))
	_check(preview.ends_with("9% × 12") and p.special == 20 and p.stat_bonuses.get("cd_recovery") == 4,"GEM TRAITS: real hero sees the prefix and previews Chime, flat and Volley together")
	_check(p.try_cast(0) and p._segments.size() == 12 and p._segments.all(func(hit: AttackDef) -> bool: return hit.damage == 9) and p.special == 0,"GEM TRAITS: one payment for twelve enhanced arrows")
	g.enter_town()
	await _step(4)
	_check(b.jewels.lines("chime") == _pair("cd_recovery","flat") and b.jewels.sockets == {"pulse":"chime"},"GEM TRAITS: leaving the lab restores the permanent pair and sockets")
	await _drop(main)
