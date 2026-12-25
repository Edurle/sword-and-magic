extends "res://tests/harness.gd"
## 破阵冲。迎面挨一下能挑飞的攻击，再结算撞击、横扫和收招，检查霸体和接技的边界。

func _test_iron_rush() -> void:
	var rush := SkillDB.skill("iron_rush")
	var ready := rush != null and rush.open_to("warrioress") and not rush.open_to("archer") and not rush.open_to("sorceress")
	_check(ready, "RUSH: the attack belongs to the axe fighter")
	if not ready:
		return
	var motion := SkillDB.attack(rush, 1)
	_check(rush.free_cancel and rush.links == ["moon_hook", "bridge_breaker"] and motion.super_armor,
		"RUSH: basic cancel, armor and two routes out")
	_check(motion.segments.size() == 1 and motion.damage == 30 and motion.segments[0].damage == 53
		and motion.fx == FxDB.effect("ram_axe") and motion.segments[0].fx == FxDB.effect("fire_arc")
		and motion.impact.id == "light" and motion.segments[0].impact.id == "heavy",
		"RUSH: light shoulder and heavier sweep carry separate effects and timings")
	var icon := RealmArt.skill_icon("iron_rush", "") as AtlasTexture
	_check(icon != null and icon.region == Rect2(2, 530, 128, 128) and icon.region.end.y <= icon.atlas.get_height(),
		"RUSH: dedicated icon is within the technique atlas")
	var dev := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	_pacify(main)
	var p := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var start := _at(main, Vector2(350, 460))
	var m := _spawn_monster(main, "slime", Vector2(480, 460))
	var side := _spawn_monster(main, "slime", Vector2(480, 610))
	m.max_hp = 5000
	m.reset(start + Vector2(130, 0))
	p.reset(start)
	p.facing = 1
	p.skills.add_sp(90)
	var sp := p.skills.sp_left()
	_check(not p.skills.learn(rush.id, 1) and p.skills.learn(rush.id, 2) and p.skills.sp_left() == sp - 15,
		"RUSH: first available at level two for fifteen SP without a prerequisite")
	p.skills.set_slot(0, rush.id)
	p.level = 2
	p.accuracy = 100
	p.crit_rate = -100
	p.mp_regen = 0.0
	var mp := p.mp
	var hp := p.hp
	var side_hp := side.hp
	var strikes: Array[int] = []
	battle.hit_landed.connect(func(a: Entity, target: Entity, box: Hitbox, _lost: int) -> void:
		if a == p and target == m and box.def.skill == rush.id:
			strikes.append(box.def.damage))
	_check(p.try_cast(0) and p.has_super_armor() and p.mp == mp - 10 and is_equal_approx(p.skills.cooldown_left(rush.id), 7.0),
		"RUSH: ten MP and seven second cooldown, armored from the first frame")
	var jab := AttackDef.make({"damage": 9, "launch": 750.0, "down": 0.5, "knockback": 600.0, "stun": 0.3, "hitstop": 0.04})
	var incoming := Hitbox.new(m, jab)
	var lost := p.take_hit(m, incoming)
	battle.hit_landed.emit(m, p, incoming, lost)
	_check(lost > 0 and p.hp == hp - lost and p.state == Entity.State.ATTACK and not p.is_airborne()
		and p.knockback == Vector2.ZERO and p.hitstop == 0.0, "RUSH: take real damage without being launched, pushed or stopped")
	_check(_floating_newest(main, I18n.t("Super Armor")) != null, "RUSH: armor shown on a damaging trade")
	await _step(29)
	_check(p.has_super_armor() and p.take_hit(m, Hitbox.new(m, jab)) > 0 and p.state == Entity.State.ATTACK,
		"RUSH: armor covers the axe follow-through, including a second enemy hit")
	await _step(24)
	_check(strikes == [30, 53] and m.hp < m.max_hp and side.hp == side_hp,
		"RUSH: carry the same target into the sweep, never hit the other lane (%s)" % [strikes])
	var dx := p.global_position.x - start.x
	_check(dx > 140 and dx < 185 and p.global_position.y == start.y, "RUSH: bounded forward movement (%.1f)" % dx)
	_check(not p.has_super_armor() and not p.try_cast(0) and p.mp == mp - 10, "RUSH: recovery ends armor, cooldown blocks repeat")
	p.take_hit(m, Hitbox.new(m, jab))
	_check(p.is_airborne() or p.vz > 0.0, "RUSH: the very same launcher works after recovery")
	p.reset(start)
	p.skills.reset_cooldowns()
	p.jump()
	await _step(2)
	mp = p.mp
	_check(p.is_airborne() and not p.try_cast(0) and p.mp == mp and p.skills.cooldown_left(rush.id) == 0.0,
		"RUSH: no airborne cast or wasted cost")
	p.reset(start)
	p.facing = 1
	m.reset(start + Vector2(160, 0))
	p.level = 6
	var hook := SkillDB.skill("moon_hook")
	var bridge := SkillDB.skill("bridge_breaker")
	p.skills.learn(hook.id, p.level)
	p.skills.learn(bridge.id, p.level)
	p.skills.set_slot(1, hook.id)
	p.skills.set_slot(2, bridge.id)
	await _tap("attack")
	await _tap("skill_1")
	var window := await _until(func() -> bool: return p.can_link(hook), 50)
	_check(window and p.can_link(bridge) and p.has_super_armor(), "RUSH: basic attack can cancel into either follow-up route")
	await _tap("skill_2")
	var linked := await _until(func() -> bool: return p.attack_def != null and p.attack_def.skill == hook.id, 45)
	_check(linked and not p.has_super_armor(), "RUSH: no armor leaks through the cancel into Moon Hook")
	p.reset(start)
	p.skills.reset_cooldowns()
	p.hp = 1
	_check(p.try_cast(0) and p.take_hit(m, Hitbox.new(m, jab)) > 0 and p.is_dead() and not p.has_super_armor(),
		"RUSH: a fatal blow still ends the attack")
	await _drop(main)
	Game.dev_mode = dev
