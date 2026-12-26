extends "res://tests/harness.gd"

## 正式怪物表、四档出怪与实际攻击判定。出手后离开红圈、打断读条或跳过低扫都必须能避开。
func _test_sylvana() -> void:
	var picks := {"forest_trail": "spindle_cap", "bloomway": "briar_maw", "elder_canopy": "needle_wasp", "thunder_ruins": "needle_wasp",
		"crystal_roots": "bark_cantor", "still_lake": "bog_mauler", "root_labyrinth": "bark_cantor", "poison_marsh": "bog_mauler"}
	var rng := RandomNumberGenerator.new()
	rng.seed = 145
	var rooms := true
	var actors := true
	var roster := {}
	var locale := I18n.current()
	I18n.set_locale("zh_CN")
	for realm in WorldDB.areas():
		for d in realm.dungeons:
			var extra: Array[String] = []
			for row in d.monsters:
				if row.id in picks.values():
					extra.append(row.id)
					rooms = rooms and row.room_max == 1
			if realm.id != "sylvana":
				rooms = rooms and extra.is_empty()
				continue
			roster[d.boss] = true
			for entry in d.monsters + d.elites + d.boss_minions:
				if not MonsterDB.monster(entry.id).picture.is_empty():
					roster[entry.id] = true
			var id: String = picks.get(d.id, "")
			rooms = rooms and extra == [id]
			var found := false
			for draw in 32:
				var units := 1 + draw % 3
				var pack := d.roll_room(0.6, units, rng)
				var total := 0
				for mob in pack:
					total += MonsterDB.monster(mob).cost
				found = found or id in pack
				rooms = rooms and total <= d.budget(units) and pack.count(id) <= 1
			rooms = rooms and found
			var kind := MonsterDB.monster(id)
			if kind == null or kind.skills.is_empty():
				actors = false
				continue
			actors = actors and not kind.attack.visual.is_empty() and kind.display_name != I18n.t(kind.display_name) \
				and kind.skills[0].display_name != I18n.t(kind.skills[0].display_name)
	I18n.set_locale(locale)
	_check(rooms and WorldDB.errors.is_empty(), "SYLVANA: eight pools, up to one specialist each, affordable in all room sizes, none in the other six regions")
	_check(actors, "SYLVANA: all specialists have attack art and translated creature and move names")
	var portraits := {}
	for id: String in roster:
		var entry := RealmArt.enemy("sylvana", id)
		var tex := RealmArt.crop(entry)
		if tex != null and tex.atlas.resource_path.begins_with("res://assets/atlas/") and entry.get("left", false) and entry.get("height", 0) > 0:
			portraits[[tex.atlas.resource_path, tex.region]] = true
	_check(roster.size() == 37 and portraits.size() == roster.size(), "SYLVANA: every native monster and boss has a distinct, valid left-facing atlas portrait")
	var cap := MonsterDB.monster("spindle_cap").skills[0].attack
	var wasp := MonsterDB.monster("needle_wasp").skills[0].attack
	_check(cap.returning and cap.pierce and not wasp.returning and wasp.spread > 0 and MonsterDB.monster("steelrender").skills[1].attack.returning,
		"SYLVANA: the mushroom teaches a returning throw before Steelrender and the wasp fires a fan")
	var main := await _spawn_main()
	await _clear_field(main)
	var arena := _room(main).arena
	var p := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var aim := _at(main, Vector2(347, 448))
	p.reset(aim)
	var bee := _spawn_monster(main, "needle_wasp", Vector2(903, 484))
	var original := bee.bounds
	var shown := bee._show_still(RealmArt.enemy("sylvana", bee.def.id))
	await _step(2)
	var shadow: Node = bee.get_node_or_null("Shadow")
	_check(shown and not bee.visual.visible and bee._still.visible and original.is_equal_approx(bee.bounds) \
		and is_equal_approx(bee._still.position.y, -bee._picture.lift_now() * bee.visual_scale) and bee._still.position.y < 0.0 \
		and shadow != null and is_equal_approx(shadow._drawn.x, bee._still.texture.get_width() * bee._still.scale.x) \
		and is_equal_approx(shadow._drawn.y, -bee._still.position.y), "SYLVANA: the hovering atlas sprite and ground shadow follow the illustrated size and lift without moving the hitbox")
	await _clear_field(main)
	var moth := _spawn_monster(main, "spore_moth", Vector2(903, 484))
	moth.arena = arena
	var began := moth._use_move(p)
	await _step(15)
	var mark := moth._warning
	_check(began and moth.is_casting() and is_instance_valid(mark) and mark.global_position == aim and mark._shape.size == moth.skills[0].radius \
		and battle.hazards.is_empty(), "SYLVANA: a ranged moth telegraphs the exact target point and radius before dealing damage")
	var before := mark.progress() if is_instance_valid(mark) else -1.0
	p.global_position += Vector2(0, 141)
	moth.apply_hitstop(0.2)
	await _step(6)
	_check(is_instance_valid(mark) and mark.global_position == aim and before > 0.18 and before < 0.31 and is_equal_approx(mark.progress(), before), "SYLVANA: moving and hitstop do not drag the marker or advance its clock")
	await _step(60)
	var f := battle.hazards.front() as Field if not battle.hazards.is_empty() else null
	_check(f != null and f.global_position == aim and f.shows_visual() and not is_instance_valid(mark) and moth._landing == Vector2.INF and p.hp == p.max_hp,
		"SYLVANA: pollen blooms on the old mark and misses the sidestep")
	await _clear_field(main)
	p.reset(aim)
	var plant := _spawn_monster(main, "briar_maw", Vector2(887, 448))
	plant.arena = arena
	plant.ai_enabled = true
	plant.accuracy = 500.0
	var origin := plant.global_position
	await _step(66)
	_check(not plant.walks() and plant.global_position == origin and p.hp < p.max_hp and p.debuffs.has("Bramble Drag"), "SYLVANA: a real rooted AI casts without walking and snares a stationary target")
	await _clear_field(main)
	p.reset(aim)
	var boss := _spawn_monster(main, "coilroot", Vector2(1000, 448))
	boss.arena = arena
	began = boss._use_move(p)
	await _step(18)
	var exposed := boss.is_casting() and not boss.has_super_armor() and boss._landing == aim
	var tap := AttackDef.make({"damage": 2, "hitstop": 0.0, "stun": 0.17, "knockback": 0.0})
	boss.take_hit(p, Hitbox.new(p, tap))
	await _step(55)
	_check(began and exposed and not boss.is_casting() and boss._warning == null and boss._landing == Vector2.INF and battle.hazards.is_empty() \
		and boss.has_super_armor() and boss._skill_cooldowns[1] > 0.0, "SYLVANA: hitting Coilroot during the windup cancels the thorns, consumes cooldown and restores armour")
	await _clear_field(main)
	p.reset(aim)
	var cantor := _spawn_monster(main, "bark_cantor", Vector2(921, 448))
	var near := _spawn_monster(main, "root_guard", Vector2(693, 490))
	var far := _spawn_monster(main, "slime", Vector2(191, 448))
	var teams := true
	for m in [cantor, near, far]:
		m.arena = arena
	for grade in 4:
		cantor.difficulty = WorldDB.difficulty(grade)
		var chosen := cantor._support_targets(cantor.skills[0])
		teams = teams and chosen.has(cantor) and chosen.has(near) == (grade >= 2) and not chosen.has(far)
	_check(teams, "SYLVANA: the ward is personal below Master and shared only with nearby allies in coordinated tiers")
	cantor.tactics.observe(p, 2.0)
	began = cantor._use_move(p)
	await _step(69)
	var warded := near.has_shield(CharacterDB.Shield.PHYSICAL) and near.has_buff("Bark Ward")
	near.take_hit(p, Hitbox.new(p, tap))
	_check(began and warded and near.hp == near.max_hp and not near.has_shield(CharacterDB.Shield.PHYSICAL) and not far.has_buff("Bark Ward"),
		"SYLVANA: one physical hit can spend the entire ward, and a distant ally received none")
	await _clear_field(main)
	var low := true
	for leap: bool in [false, true]:
		p.reset(aim)
		var beast := _spawn_monster(main, "bog_mauler", Vector2(772, 448))
		beast.arena = arena
		beast.accuracy = 500.0
		low = low and beast._use_move(p) and beast._warning != null and not beast.skills[0].visual.is_empty() and beast.skills[0].fx == FxDB.effect("land")
		await _step(33)
		if leap:
			p.jump()
		await _step(24)
		low = low and (p.hp == p.max_hp) == leap and beast.global_position.x < aim.x + 370
		await _clear_field(main)
	_check(low, "SYLVANA: the marked rush hits a standing target, advances and passes beneath a jump")
	await _drop(main)
	var issues := MonsterDB.errors.size()
	var shot := {"kind": "shot", "from": 0.1, "box": [1, 1, 20, 20], "speed": 300, "range": 700, "spread": 1.5, "returning": true, "pierce": false}
	var test := MonsterDB._parse_move({"hits": [shot]}, "probe", MonsterDB.ATTACK_KEYS)
	var valid := test != null and test.spread == 0.0 and not test.returning
	shot.merge({"spread": 0.25, "pierce": true}, true)
	test = MonsterDB._parse_move({"hits": [shot]}, "probe", MonsterDB.ATTACK_KEYS)
	valid = valid and test != null and test.spread == 0.25 and not test.returning
	var zone := {"kind": "field", "from": 0.1, "time": 1.0, "targeted": true}
	test = MonsterDB._parse_move({"hits": [zone]}, "probe", MonsterDB.ATTACK_KEYS)
	valid = valid and test != null and not test.targeted
	zone["follow"] = true
	test = MonsterDB._parse_move({"cast_time": 0.5, "hits": [zone]}, "probe", MonsterDB.ATTACK_KEYS)
	_check(valid and test != null and not test.targeted and MonsterDB.errors.size() == issues + 5, "SYLVANA: invalid slopes, incompatible returns and untelegraphed or following marks report and fall back")
	MonsterDB.errors.resize(issues)
