extends "res://tests/harness.gd"
## 符文跟随角色的技能等级和存档。覆盖单项坏档、角色冷却下限、逆时砂和训练借用。

func _rune_mage() -> SkillBook:
	var b := SkillBook.new()
	b.set_class("sorceress")
	b.sp_total = 999
	b.grant("thunder_strike")
	b.grant("spark_bolt")
	return b

func _test_rune_inscribe() -> void:
	var b := _rune_mage()
	b.grant("magic_shield")
	var sp := b.sp_left()
	var edits := []
	b.changed.connect(func() -> void: edits.append(true))
	_check(not b.inscribe("missing","haste") and not b.inscribe("rune_lance","fan") and not b.inscribe("magic_shield","haste"),"RUNES: only learned attacks can take runes")
	_check(not b.inscribe("thunder_strike","fan") and not b.inscribe("spark_bolt","missing") and edits.is_empty(),"RUNES: reject unknown and incompatible choices without a change")
	_check(b.inscribe("thunder_strike","haste") and b.inscribe("spark_bolt","haste") and edits.size() == 2,"RUNES: each skill may use the same rune")
	_check(not b.inscribe("thunder_strike","haste") and not b.inscribe("thunder_strike","fan") and b.rune_for("thunder_strike") == "haste" and edits.size() == 2,"RUNES: duplicates and rejected edits preserve the old rune")
	_check(b.inscribe("thunder_strike","bloom") and b.runes == {"thunder_strike":"bloom","spark_bolt":"haste"},"RUNES: replacing a rune leaves other skills intact")
	_check(b.inscribe("spark_bolt","") and not b.inscribe("spark_bolt","") and b.runes == {"thunder_strike":"bloom"} and edits.size() == 4 and b.sp_left() == sp,"RUNES: clear once without spending SP")
	b.set_slot(0,"thunder_strike")
	b.swap_slots(0,3)
	_check(b.slot_skill(3) == "thunder_strike" and b.rune_for("thunder_strike") == "bloom","RUNES: choice follows skill rather than slot")

func _test_rune_reset() -> void:
	var b := _rune_mage()
	b.inscribe("heavy_strike","pursuit")
	b.inscribe("thunder_strike","twin")
	_check(b.learn("thunder_strike",30) and b.forget("thunder_strike") and b.rune_for("thunder_strike") == "twin","RUNES: changing rank keeps the rune")
	_check(b.forget("thunder_strike") and b.rune_for("thunder_strike") == "" and b.grant("thunder_strike") and b.rune_for("thunder_strike") == "","RUNES: forgetting the last rank removes the rune permanently")
	b.inscribe("spark_bolt","fan")
	b.reset_all()
	_check(b.runes == {"heavy_strike":"pursuit"} and b.rank("heavy_strike") == 1,"RUNES: reset preserves only innate choices")
	b.set_class("archer")
	_check(b.runes.is_empty() and not b.is_learned("heavy_strike"),"RUNES: class change prunes unusable choices")
	b.ranks["thunder_strike"] = 1
	_check(not b.inscribe("thunder_strike","haste"),"RUNES: an out-of-class rank cannot unlock a rune")

func _test_rune_save() -> void:
	var b := _rune_mage()
	_check(not b.to_save().has("runes"),"RUNES: empty choices cost no save field")
	b.inscribe("thunder_strike","twin")
	b.inscribe("spark_bolt","fan")
	b.set_slot(0,"thunder_strike")
	var raw := _sample_save()
	raw.player["class"] = "sorceress"
	raw.player.skills = b.to_save()
	b.inscribe("thunder_strike","")
	var clean := _clean_save(raw)
	var wanted := {"thunder_strike":"twin","spark_bolt":"fan"}
	_check(clean.version == 16 and clean.player.skills.get("runes",{}) == wanted,"RUNES: version 16 JSON preserves a detached skill snapshot")
	b.apply_save(clean.player.skills)
	_check(b.runes == wanted and b.slot_skill(0) == "thunder_strike","RUNES: applying a save replaces current choices")
	b.inscribe("spark_bolt","haste")
	_check(clean.player.skills.get("runes",{}) == wanted,"RUNES: editing after load leaves the snapshot intact")
	raw.version = 11
	var old := _clean_save(raw)
	b.apply_save(old.player.skills)
	_check(old.version == 16 and not old.player.skills.has("runes") and b.runes.is_empty() and b.rank("spark_bolt") == 1,"RUNES: earlier versions retain skills and start without runes")

func _test_rune_repair() -> void:
	var b := _rune_mage()
	b.grant("magic_shield")
	var raw := _sample_save()
	raw.player["class"] = "sorceress"
	raw.player.skills = b.to_save()
	raw.player.skills.ranks["whistling_arrow"] = 1
	raw.player.skills.runes = {
		"thunder_strike":"twin","spark_bolt":3,"magic_shield":"haste","rune_lance":"fan",
		"heavy_strike":"missing","whistling_arrow":"fan","missing":"haste",
	}
	var clean := _clean_save(raw)
	_check(clean.player.skills.get("runes",{}) == {"thunder_strike":"twin"} and SaveDB.errors.size() >= 6,"RUNES: corrupt choices are reported individually, keeping valid siblings")
	_check(clean.player.skills.ranks.get("spark_bolt",0) == 1 and clean.player.skills.sp == b.sp_total,"RUNES: recovery leaves learned ranks and SP intact")
	raw.player.skills.runes = {"thunder_strike":"fan","spark_bolt":""}
	clean = _clean_save(raw)
	_check(not clean.player.skills.has("runes") and not SaveDB.errors.is_empty(),"RUNES: incompatible and empty entries are removed")
	raw.player.skills.runes = ["haste"]
	clean = _clean_save(raw)
	_check(not clean.player.skills.has("runes") and not SaveDB.errors.is_empty(),"RUNES: malformed rune containers are discarded")

func _test_rune_timing() -> void:
	var b := _rune_mage()
	var spell := SkillDB.skill("thunder_strike")
	b.cooldown_scale = 0.8
	b.inscribe(spell.id,"haste")
	_check(is_equal_approx(b.cooldown_time(spell),3.6) and is_equal_approx(b.timing(spell).cooldown,3.6),"RUNES: haste affects the real cooldown without jewels")
	_check(is_equal_approx(b.timing(spell,null,"").cooldown,4.8) and is_equal_approx(b.timing(spell,null,"bloom").cooldown,4.8) and b.rune_for(spell.id) == "haste","RUNES: clear and replace previews do not mutate live choices")
	b.start_cooldown(spell)
	b.inscribe(spell.id,"bloom")
	_check(is_equal_approx(b.cooldown_total(spell.id),3.6) and is_equal_approx(b.cooldown_left(spell.id),3.6) and is_equal_approx(b.cooldown_time(spell),4.8),"RUNES: replacing haste leaves an active cooldown intact")
	var chart := StarBook.new()
	chart.loan = true
	chart.light("echo",30)
	chart.assign("echo",spell.id,"sorceress")
	chart.jewels.set_stone("pulse","hour",chart.lit)
	var forecast := b.timing(spell,chart,"haste")
	_check(is_equal_approx(forecast.cooldown,2.088) and is_equal_approx(forecast.charge,0.378) and b.stars == null,"RUNES: hour converts only time saved after haste")
	b.stars = chart
	b.inscribe(spell.id,"haste")
	_check(b.timing(spell) == forecast and is_equal_approx(b.cooldown_time(spell),forecast.cooldown),"RUNES: live cooldown and charge match the preview")
	b.cooldown_scale = 0.5
	_check(is_equal_approx(b.cooldown_time(spell),1.8) and is_equal_approx(b.timing(spell).charge,0.1125),"RUNES: hour respects the remaining room above the cap")
	b.cooldown_scale = 0.35
	_check(is_equal_approx(b.cooldown_time(spell),1.8) and is_zero_approx(b.timing(spell).charge),"RUNES: no hour charge when haste alone reaches the cap")
	b.stars = null
	_check(is_equal_approx(b.cooldown_time(spell),1.8),"RUNES: haste alone cannot exceed the character cap")

func _test_rune_practice() -> void:
	var old := Game.new_class
	Game.new_class = "sorceress"
	var main := await _spawn()
	Game.new_class = old
	var g := _game(main)
	var p := g.player
	p.level = 30
	p.skills.grant("thunder_strike")
	p.skills.inscribe("thunder_strike","haste")
	p.skills.set_slot(0,"thunder_strike")
	var original := p.skills.runes.duplicate()
	g.enter_training()
	var hall := g.place as TrainingGround
	hall.lend_skills()
	await _step(4)
	var spell := SkillDB.skill("thunder_strike")
	var wanted := spell.cooldown * p.skills.cooldown_scale * 0.75
	_check(p.try_cast(0) and is_equal_approx(p.skills.cooldown_total(spell.id),wanted),"RUNES: casting in training uses the inscription from town")
	_check(p.skills.inscribe(spell.id,"twin") and p.skills.inscribe("rune_lance","fan"),"RUNES: practice edits both owned and loaned skills")
	hall.restart()
	_check(p.skills.rune_for(spell.id) == "twin" and p.skills.rune_for("rune_lance") == "fan" and g.progress().player.skills.get("runes",{}) == original,"RUNES: practice restart keeps edits out of permanent progress")
	g.enter_town()
	await _step(4)
	_check(p.skills.runes == original and p.skills.rune_for(spell.id) == "haste","RUNES: returning to town restores entry choices")
	await _drop(main)
