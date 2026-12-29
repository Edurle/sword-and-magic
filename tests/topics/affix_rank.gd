extends "res://tests/harness.gd"
## 秘技等级只改已学攻击的判定。学习、存档、资源和装备切换分开验证。

func _test_affix_learning() -> void:
	var b := SkillBook.new()
	b.set_class("swordsman")
	b.stat_bonuses = {"art_point": 2}
	b.sp_total = 500
	_check(b.effective_rank("rising_slash") == 0 and not b.is_learned("rising_slash"),
		"RANK: an affix alone cannot unlock a skill")
	b.grant("rising_slash")
	_check(b.effective_rank("rising_slash") == 3 and not b.requirements_met("triple_slash"),
		"RANK: temporary levels never satisfy a prerequisite")
	_check(b.sp_left() == 485 and b.to_save().ranks == {"rising_slash": 1},
		"RANK: save and SP reflect only the single learned rank")
	b.learn("rising_slash", 30)
	b.learn("rising_slash", 30)
	_check(b.requirements_met("triple_slash") and b.effective_rank("rising_slash") == 5,
		"RANK: prerequisite unlocks with the third learned rank")
	b.reset_all()
	_check(b.effective_rank("rising_slash") == 0 and b.sp_left() == 500,
		"RANK: refunding a skill disables its bonus without refunding gear as SP")
	for job: String in ["warrioress", "sorceress", "archer", "steamwright"]:
		b.set_class(job)
		var boosted := 0
		for key: String in ArtAffixes.RANKS:
			var id := ArtAffixes.target(key, job)
			b.grant(id)
			b.stat_bonuses = {key: 2}
			if b.rank(id) == 1 and b.effective_rank(id) == 3 and b.effective_rank("rising_slash") == 0:
				boosted += 1
		_check(boosted == 4, "RANK: all four attack affixes map to the new class " + job)

func _rank_scene(job: String, combat := false) -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn_main() if combat else await _spawn()
	Game.new_class = old
	if combat:
		await _clear_field(main)
	var p := _player(main)
	p.level = 30
	p.skills.sp_total = 500
	return main

func _test_affix_cast_rank() -> void:
	var main := await _rank_scene("warrioress", true)
	var p := _player(main)
	p.reset(_at(main, Vector2(360, 461)))
	var def := SkillDB.skill("moon_hook")
	p.skills.grant(def.id)
	p.skills.set_slot(0, def.id)
	var sword := p.inventory.equipped.weapon as ItemStack
	sword.affixes = [{"id": "art_edge", "value": 2}]
	p.inventory.changed.emit()
	var preview: AttackDef = StarText.project(p, def, "", {}).motion
	_check(preview.damage == 68 and p.skills.rank(def.id) == 1, "RANK: projected attack uses rank 3 without changing rank 1")
	# 测试用临时斜率，让按错误等级扣款确实有代价。起手后立即还原。
	var steps := Vector2(def.mp.step, def.special.step)
	def.mp.step = 4
	def.special.step = 6
	p.special = 0
	var mp := p.mp
	var casts := []
	p.skill_cast.connect(func(_d: SkillDef, rank: int, _heal: int) -> void: casts.append(rank))
	var cast := p.try_cast(0)
	def.mp.step = steps.x
	def.special.step = steps.y
	_check(cast and p.mp == mp - 8 and p.special == 0, "RANK: increasing power does not increase MP or Will costs")
	_check(cast and p.attack_def != null and p.attack_def.damage == 68 and casts == [3],
		"RANK: the attack snapshot and release event both use the boosted value")
	await _drop(main)

func _test_affix_rank_kit() -> void:
	var main := await _rank_scene("sorceress")
	var g := _game(main)
	var p := g.player
	var id := "thunder_strike"
	p.skills.grant("heavy_strike")
	p.skills.grant(id)
	var raw := p.skills.to_save()
	p.kits.record(g, 0)
	_wear(p, "iron_sword")
	_wear(p, "copper_ring")
	var sword := p.inventory.equipped.weapon as ItemStack
	var ring := p.inventory.equipped.ring as ItemStack
	sword.affixes = [{"id": "art_edge", "value": 2}]
	ring.affixes = [{"id": "art_edge", "value": 2}]
	p.inventory.changed.emit()
	_check(p.skills.effective_rank(id) == 4 and p.skills.effective_rank("heavy_strike") == 1 and p.skills.to_save() == raw,
		"RANK: two plus-two pieces cap at three bonus levels, without affecting another spell")
	_check(p.kits.record(g, 1) and p.kits.apply(g, 0) and p.skills.effective_rank(id) == 1,
		"RANK: switching to the original gear removes all temporary levels")
	_check(p.kits.apply(g, 1) and p.skills.effective_rank(id) == 4 and p.skills.rank(id) == 1,
		"RANK: restoring both items recomputes the capped bonus exactly once")
	sword.durability = 0.001
	p.inventory.wear("attack")
	_check(sword.is_broken() and p.skills.effective_rank(id) == 3,
		"RANK: worn-out weapon loses its bonus, leaving the ring active")
	await _drop(main)

func _test_affix_rank_ui() -> void:
	var main := await _rank_scene("warrioress")
	var p := _player(main)
	var id := "moon_hook"
	var ui: CanvasLayer = main.get_node("SkillUI")
	var sword := p.inventory.equipped.weapon as ItemStack
	sword.affixes = [{"id": "art_edge", "value": 2}]
	p.inventory.changed.emit()
	ui.toggle_window()
	var slot: SkillSlot = ui.tree_slot(id)
	ui._show_tooltip(slot)
	_check(not _tooltip_rows(ui).has("Skill rank") and slot.gear_rank == 0, "RANK: unlearned tooltip previews only the natural rank")
	for i in 4:
		p.skills.learn(id, p.level)
	p.skills.set_slot(0, id)
	var rows := _tooltip_rows(ui)
	_check(slot.rank_label() == "4+2" and ui.bar_slot(0).rank_label() == "4+2" and slot.can_plus and rows.get("Damage") == "95%  (104%)",
		"RANK: boosted damage can exceed the learning cap and still preview the last purchasable rank")
	p.skills.learn(id, p.level)
	rows = _tooltip_rows(ui)
	_check(rows.get("Skill rank") == "Learned 5  ·  Gear +2  →  Lv.7" and rows.get("Damage") == "104%" and rows.get("SP") == "MAX" and not slot.can_plus,
		"RANK: distinguish learned, bonus and total ranks even at natural maximum")
	p.inventory.unequip("weapon")
	_check(slot.rank_label() == "MAX" and not _tooltip_rows(ui).has("Skill rank") and _tooltip_rows(ui).get("Damage") == "86%",
		"RANK: hovered tooltip and rank badge refresh immediately after unequipping")
	await _drop(main)
