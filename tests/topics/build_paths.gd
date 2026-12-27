extends "res://tests/harness.gd"
## 单件装备、自由衔接及四个旧职业档的实战兼容性。
func _test_build_rules() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GearMoveDB.PATH))
	GearMoveDB.ensure_loaded()
	_check(GearMoveDB.errors.is_empty() and GearMoveDB._moves.size() == 28, "GEAR: all twenty-eight independent pieces registered")
	var bad := raw.duplicate(true)
	var rows: Dictionary = bad.items
	rows.fault_focus[0].scale = 99
	rows.fault_ring[0].skill = "reed_step"
	rows.fervor_focus[0].extra = 1
	rows.kestrel_focus[0].pattern = "rush"
	rows.kestrel_ring[0] = rows.kestrel_ring[1]
	rows.quiver_ring[0].art = "searing_ground"
	rows.inkwell_ring = [rows.inkwell_focus[0]]
	rows.governor_focus = []
	rows.fervor_ring[0].beats = 2.1
	GearMoveDB._parse(bad)
	_check(GearMoveDB.errors.size() == 9 and GearMoveDB._moves.size() == 19, "GEAR: limits, job, keys, kind, repeats, donor, ambiguous slot, empty list and fractional beats")
	GearMoveDB._parse(raw)
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	var p := _player(main)
	for id: String in raw.items:
		var arts := GearArts.new()
		var bag := Inventory.new()
		var item := ItemDB.item(id)
		bag.level = 60
		bag.add(item)
		var worn := bag.equip_from(_ref_of(bag, id))
		arts.rebuild(bag, item.attune)
		_check(worn and arts._moves.size() == 2, "GEAR: both variants without any other equipment " + id)
		for m in raw.items[id]:
			var def := SkillDB.skill(m.skill)
			var move := SkillDB.attack(def, 1)
			var base := SkillDB.attack(def, 1)
			arts.prepare(move, p)
			var good: bool = arts.variant(m.skill) == m and not move.gear_cast.is_empty()
			var all_hits: Array = [move] + move.segments
			for hit: AttackDef in all_hits:
				good = good and is_same(hit.gear_cast, move.gear_cast)
			match m.pattern:
				"impact":
					good = good and move.gear_cast.impact == m and move.afterwave.is_empty()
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
					good = good and move.radius.x > base.radius.x and move.radius.y > base.radius.y and (move.visual != base.visual or move.fx != base.fx)
					good = good and (move.launch == m.lift if m.pattern == "geyser" else move.reach > base.reach)
				"orbit", "wave":
					if m.has("art"):
						good = good and all_hits.back().afterwave == m
					else:
						good = good and move.follow and move.reach == 0 and move.pull == m.pull
			var fresh := SkillDB.attack(def, 1)
			_check(good and fresh.gear_cast.is_empty() and fresh.afterwave.is_empty() and fresh.visual == base.visual and fresh.damage == base.damage, "PATH: %s %s %s changes only this cast" % [id, m.skill, m.pattern])
	var a := p.arts
	p.level = 8
	p.inventory.add(ItemDB.item("fault_focus"))
	p.inventory.equip_from(_ref_of(p.inventory, "fault_focus"))
	var prep := func(id: String) -> AttackDef:
		var hit := SkillDB.attack(SkillDB.skill(id), 1)
		a.prepare(hit, p)
		return hit
	var key := "searing_ground"
	for order: Array in [[key, "moon_hook"], ["moon_hook", key]]:
		a.clear_chain()
		var premature: AttackDef = prep.call(order[1])
		var opener: AttackDef = prep.call(order[0])
		p.skills.set_cooldown(order[0], 10, 9)
		a.contact(p, opener)
		a.contact(p, premature)
		var possible := a.can_link(opener, order[1], p) and not a.can_link(opener, order[0], p)
		_check(possible and a._first == order[0] and p.skills.cooldown_left(order[0]) == 9, "GEAR: old projectile cannot spend a newer opening")
		var finisher: AttackDef = prep.call(order[1])
		a.contact(p, finisher)
		a.contact(p, opener)
		a.contact(p, finisher)
		_check(p.skills.cooldown_left(order[0]) == 4 and a._first.is_empty(), "GEAR: both orders refund half total CD once per pair")
	a.contact(p, prep.call(key))
	a.contact(p, prep.call(key))
	_check(a._first == key and p.skills.cooldown_left(key) == 4, "GEAR: same move cannot refund itself")
	var old: AttackDef = prep.call(key)
	a.clear_chain()
	a.contact(p, old)
	_check(a._first.is_empty(), "GEAR: stale cast cannot arm after changing gear")
	p.skills.set_cooldown(key, 10, 9)
	a.contact(p, prep.call(key))
	a._first_until = Engine.get_physics_frames()
	a.contact(p, prep.call("moon_hook"))
	_check(a._first == "moon_hook" and p.skills.cooldown_left(key) == 9, "GEAR: exact deadline starts a fresh window")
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
		# 回放旧档里原有的按键和两件实物，检验迁移后所有曾经能打出的招式仍然生效。
		var trials: Array = {
			"warrioress": [["fault","fault","searing_ground","flame_slash"], ["fervor","fervor","axe_wheel","sky_splitter"], ["fault","fervor","moon_hook","plant_axe"], ["fervor","fault","sky_splitter","searing_ground"]],
			"archer": [["kestrel","kestrel","whistling_arrow","twin_fang"], ["quiver","quiver","hawk_rise","wind_hunt"], ["kestrel","quiver","reed_step","pin_feather"], ["quiver","kestrel","whistling_arrow","wind_hunt"]],
			"steamwright": [["governor","governor","magnet_core","rivet_salvo"], ["furnace","furnace","stoke","emergency_brake"], ["governor","furnace","flywheel","steam_bolt"], ["furnace","governor","stoke","rivet_salvo"]],
			"sorceress": [["inkwell","inkwell","rimefire","rune_lance"], ["orrery","orrery","eclipse_pair","sigil_burst"], ["inkwell","orrery","fire_ball","rune_lance"], ["orrery","inkwell","eclipse_pair","ink_skip"]],
		}[job]
		for trial: Array in trials:
			await _clear_field(main)
			p.reset(start)
			for id: String in [trial[0] + "_focus", trial[1] + "_ring"]:
				var ref := _ref_of(p.inventory, id)
				if ref != null:
					p.inventory.equip_from(ref)
			p.facing = 1
			p.accuracy = 100
			p.crit_rate = -100
			p.magic_crit_rate = -100
			p.skills.reset_cooldowns()
			var first: String = trial[2]
			var last: String = trial[3]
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
			p.gain_special(60 if first == "stoke" and last == "emergency_brake" else 20)
			hits.clear()
			var ready: bool = i >= 0 and j >= 0 and p.arts._moves.size() == 4 and p.arts._moves.has(first) and p.arts._moves.has(last) and bar.bar_slot(i).attuned and bar.bar_slot(j).attuned
			var started := p.try_cast(i)
			await _step(70)
			var armed: bool = p.arts._first == first and bar.bar_slot(j).charge_left == 0.0
			_check(ready and started and armed and first in hits, "PATH: %s arms on real opening hit %s %s" % [first, started, hits])
			if first == "moon_hook":
				var gap := mobs[2].global_position.x - start.x
				_check(gap < 230 and first + "+" in hits, "PATH: converging waves drag a distant foe back into the launcher %.0f" % gap)
			var spent := p.try_cast(j)
			await _step(66)
			var reduced := p.skills.cooldown_left(first) <= maxf(0.0, p.skills.cooldown_total(first) * 0.5 - 1.0)
			_check(spent and last in hits and p.arts._first.is_empty() and reduced, "PATH: %s follow-up connected %s %s" % [first, spent, hits])
		await _drop(main)
	Game.dev_mode = dev
