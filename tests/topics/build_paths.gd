extends "res://tests/harness.gd"
## 流派从登记、施放到命中。测试档只从 res:// 读，不触碰玩家的槽位。
func _test_build_rules() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BuildDB.PATH))
	BuildDB.ensure_loaded()
	_check(BuildDB.errors.is_empty() and BuildDB._paths.size() == 16, "PATH: all sixteen pairs registered")
	var bad := raw.duplicate(true)
	var rows: Array = bad.paths
	rows[0].moves[0].scale = 99
	rows[1].moves[0].skill = "reed_step"
	rows[2].ring = rows[4].ring
	rows[3].moves[1].extra = 1
	rows[4].moves[0].pattern = "rush"
	rows[5].moves[0] = rows[5].moves[1]
	rows[6].moves[0].art = "pin_feather"
	rows[7].moves[1].beats = 2.1
	rows.append(rows[8])
	BuildDB._parse(bad)
	_check(BuildDB.errors.size() == 9 and BuildDB._paths.size() == 8, "PATH: reject bad limits, class, slot, field, kind, repeats, donor, fractional beats and duplicate")
	BuildDB._parse(raw)
	for path in BuildDB._paths:
		var arts := GearArts.new()
		arts._set_path(path)
		for i in 2:
			var m: Dictionary = path.moves[i]
			var def := SkillDB.skill(m.skill)
			var move := SkillDB.attack(def, 1)
			var base := SkillDB.attack(def, 1)
			arts.prepare(move)
			var good := arts.step(m.skill) == i + 1 and not move.path_cast.is_empty()
			var all_hits: Array = [move] + move.segments
			for hit: AttackDef in all_hits:
				good = good and is_same(hit.path_cast, move.path_cast)
			match m.pattern:
				"fan":
					good = good and all_hits.all(func(h: AttackDef) -> bool: return is_equal_approx(h.spread, m.slope)) and base.spread == 0
				"return":
					good = good and all_hits.all(func(h: AttackDef) -> bool: return h.returning and h.pierce and h.range == m.range) and not base.returning and move.damage == maxi(1, roundi(base.damage * 0.72))
				"rush":
					var distance := 0.0
					for h: AttackDef in all_hits:
						distance += h.lunge * (h.active_to - h.active_from)
						good = good and h.follow
					good = good and is_equal_approx(distance, m.distance)
				"sweep":
					good = good and move.launch == m.lift and move.knockback == 84
				"anchor":
					good = good and not move.follow and move.pull == m.pull and move.reach == m.reach
				"basin", "geyser":
					good = good and move.radius.x > base.radius.x and move.radius.y > base.radius.y and move.visual != base.visual
					good = good and (move.launch == m.lift if m.pattern == "geyser" else move.reach > base.reach)
				"orbit", "wave":
					if m.has("art"):
						good = good and all_hits.back().afterwave == m
					else:
						good = good and move.follow and move.reach == 0 and move.pull == m.pull
			var fresh := SkillDB.attack(def, 1)
			_check(good and fresh.path_cast.is_empty() and fresh.afterwave.is_empty() and fresh.visual == base.visual and fresh.damage == base.damage, "PATH: %s %s %s changes only this cast" % [path.id, m.skill, m.pattern])
	var main := await _spawn_main()
	var p := _player(main)
	var a := p.arts
	a._set_path(BuildDB.paths("warrioress")[0])
	var prep := func(id: String) -> AttackDef:
		var hit := SkillDB.attack(SkillDB.skill(id), 1)
		a.prepare(hit)
		return hit
	var key := "searing_ground"
	var premature: AttackDef = prep.call("flame_slash")
	var opener: AttackDef = prep.call(key)
	p.skills.set_cooldown(key, 10, 9)
	a.contact(p, opener)
	a.contact(p, premature)
	_check(a.window(p) == 1 and p.skills.cooldown_left(key) == 9, "PATH: an earlier projectile cannot spend a newer opening")
	var finisher: AttackDef = prep.call("flame_slash")
	a.contact(p, finisher)
	a.contact(p, opener)
	a.contact(p, finisher)
	_check(p.skills.cooldown_left(key) == 4 and a.window(p) == 0, "PATH: half total CD exactly once per pair, including multi-hit casts")
	var old: AttackDef = prep.call(key)
	a.clear_chain()
	a.contact(p, old)
	_check(a.window(p) == 0, "PATH: stale cast cannot arm after changing build")
	a.contact(p, prep.call(key))
	a._until = Engine.get_physics_frames()
	a.contact(p, prep.call("flame_slash"))
	_check(a.window(p) == 0 and p.skills.cooldown_left(key) == 4, "PATH: the window closes even on the exact timeout frame")
	await _drop(main)

func _test_build_paths() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	for slot in range(5, 9):
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/builds/character_%d.json" % slot))
		var save := SaveDB.sanitize(raw)
		var job: String = save.player["class"]
		Game.new_class = job
		var main := await _spawn_main()
		var p := _player(main)
		p.apply_save(save.player)
		var bar: CanvasLayer = main.get_node("SkillUI")
		bar._refresh()
		var battle: BattleSpace = main.get_node("Battle")
		var hits: Array[String] = []
		battle.hit_landed.connect(func(a: Entity, _target: Entity, h: Hitbox, _d: int) -> void:
			if a == p:
				hits.append(h.def.skill + ("+" if h.def.branch else "")))
		var start := _at(main, Vector2(438, 442))
		var paths := BuildDB.paths(job)
		_check(paths.size() == 4, "PATH: four options on " + job)
		for path in paths:
			await _clear_field(main)
			p.reset(start)
			p.inventory.equip_build(path)
			p.facing = 1
			p.accuracy = 100
			p.crit_rate = -100
			p.magic_crit_rate = -100
			p.skills.reset_cooldowns()
			var first: String = path.moves[0].skill
			var last: String = path.moves[1].skill
			var i := p.skills.slot_of(first)
			var j := p.skills.slot_of(last)
			var mobs: Array[Monster] = []
			for dx: int in [122, 318, 486]:
				var m := _spawn_monster(main, "slime", Vector2.ZERO)
				mobs.append(m)
				m.max_hp = 12000
				m.reset(start + Vector2(dx, 0))
				m.facing = -1
			await _step(2)
			p.gain_special(60 if path.id == "furnace" else 20)
			hits.clear()
			var ready: bool = i >= 0 and j >= 0 and p.arts.path == path and bar.bar_slot(i).build_step == 1 and bar.bar_slot(j).build_step == 2
			var started := p.try_cast(i)
			await _step(70)
			var armed: bool = p.arts.window(p) > 0 and bar.bar_slot(j).build_window > 0
			_check(ready and started and armed and first in hits, "PATH: %s arms on real opening hit %s %s" % [path.id, started, hits])
			if path.id == "fault_fervor":
				var gap := mobs[2].global_position.x - start.x
				_check(gap < 230 and first + "+" in hits, "PATH: converging waves drag a distant foe back into the launcher %.0f" % gap)
			var spent := p.try_cast(j)
			await _step(66)
			var reduced := p.skills.cooldown_left(first) <= maxf(0.0, p.skills.cooldown_total(first) * 0.5 - 1.0)
			_check(spent and last in hits and p.arts.window(p) == 0 and reduced, "PATH: %s follow-up connected %s %s" % [path.id, spent, hits])
		await _drop(main)
	Game.dev_mode = dev
