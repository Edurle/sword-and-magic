extends "res://tests/harness.gd"
## 沉锋和舍命在训练场从实际穿戴、技能试算一直测到施放扣款、冷却快照和衍生攻击。

func _trial(job: String, skill: String, lines: Array[Dictionary]) -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn()
	Game.new_class = old
	var g := _game(main)
	var p := g.player
	p.level = 30
	g.enter_training()
	(g.place as TrainingGround).lend_skills()
	p.skills.set_slot(0,skill)
	p.inventory.equipped.weapon.affixes = lines
	p.inventory.changed.emit()
	await _step(3)
	return main

func _test_price_scope() -> void:
	var both := {"pact_slow":20,"pact_life":18}
	var buff := SkillDB.skill("magic_shield")
	var summon := SkillDB.skill("phantom_double")
	var attack := SkillDB.skill("moon_hook")
	var free := SkillDef.new()
	free.type = SkillDef.Type.ATTACK
	free.hits = attack.hits
	_check(PactAffixes.skill_bonus(both,buff) == 0 and PactAffixes.life(both,buff,101) == 0 and PactAffixes.slow(both,buff) == 0,"PRICE: buffs never receive either benefit or cost")
	_check(PactAffixes.skill_bonus(both,summon) == 0 and PactAffixes.life(both,summon,101) == 0 and PactAffixes.slow(both,summon) == 0,"PRICE: a pure summon neither scales nor pays for its independent monster")
	_check(PactAffixes.skill_bonus(both,free) == 18 and PactAffixes.slow(both,free) == 0 and PactAffixes.life(both,free,101) == 5,"PRICE: only life powers an attack with no native cooldown")
	_check(PactAffixes.skill_bonus({"pact_slow":20},attack) == 20 and PactAffixes.life({"pact_slow":20},attack,101) == 0,"PRICE: the heavy edge alone grants exactly its roll and charges no health")
	_check(PactAffixes.skill_bonus({"pact_life":18},attack) == 18 and PactAffixes.slow({"pact_life":18},attack) == 0,"PRICE: lifeburn alone grants exactly its roll and adds no cooldown")
	_check(PactAffixes.life(both,attack,100) == 4 and PactAffixes.life(both,attack,1) == 1,"PRICE: round up only fractional HP, including a one-HP character")

func _test_price_cast() -> void:
	var main := await _trial("warrioress","moon_hook",[{"id":"pact_slow","value":30},{"id":"pact_life","value":28}])
	var p := _player(main)
	var def := SkillDB.skill("moon_hook")
	var hp := p.hp
	var mp := p.mp
	var life := ceili(p.max_hp*0.04)
	var paid := []
	p.resource_paid.connect(func(m: int, h: int, _s: float, _n: int) -> void: paid.append([m,h]))
	var preview: AttackDef = StarText.project(p,def,"",{}).motion
	_check(preview.damage == 79 and p.hp == hp and p.mp == mp and paid.is_empty(),"PRICE: 50 x (1 + 30% + 28%) is previewed without payment")
	_check(is_equal_approx(p.cooldown_time(def),5.4) and p.mp_cost(def) == 8 and p.hp_cost(def) == life,"PRICE: the live shortcut quotes both costs and the longer cooldown")
	_check(p.try_cast(0) and p.attack_def != null and p.attack_def.damage == 79 and p.hp == hp-life and p.mp == mp-8,"PRICE: the real cast uses both rolls and pays both currencies")
	var copy := AffixStrike._copy(p,def.id,100)
	_check(copy != null and copy.damage == 50 and copy.branch and not p.try_cast(0) and paid == [[8,life]],"PRICE: pursuit and echo copies use ordinary power, failed repeats and copies do not pay again")
	p.inventory.equipped.weapon.affixes.clear()
	p.inventory.changed.emit()
	_check(p.cooldown_time(def) == 4 and p.hp_cost(def) == 0 and is_equal_approx(p.skills.cooldown_total(def.id),5.4),"PRICE: removing the weapon leaves the committed cooldown intact")
	await _drop(main)

func _test_price_health() -> void:
	var main := await _trial("archer","sunshaft",[{"id":"pact_life","value":18}])
	var p := _player(main)
	var def := SkillDB.skill("sunshaft")
	var cost := p.mp_cost(def)
	var paid := []
	var failed := []
	p.star_paid.connect(func(h: int) -> void: paid.append(h))
	p.skill_failed.connect(func(_d: SkillDef, why: String) -> void: failed.append(why))
	p.max_hp = 101
	p.special = 40
	p.hp = 5
	p.mp = cost
	_check(not p._is_ready(def) and not p.try_cast(0) and p.hp == 5 and p.mp == cost and p.special == 40 and failed == [I18n.f("Lifeburn needs more than %d HP",[5])],"PRICE: exactly the health price blocks the shot with the correct reason")
	p.hp = 6
	p.mp = cost-1
	_check(not p.try_cast(0) and p.hp == 6 and p.special == 40,"PRICE: missing mana cannot charge health or aim")
	p.mp = cost
	p.special = 39
	_check(not p.try_cast(0) and p.hp == 6 and p.mp == cost and paid.is_empty() and p.skills.cooldown_left(def.id) == 0,"PRICE: missing aim leaves other resources and cooldown untouched")
	p.special = 40
	_check(p._is_ready(def) and p.try_cast(0) and p.hp == 1 and p.mp == 0 and p.special == 0 and paid == [5],"PRICE: one HP above the price is enough to pay the entire shot")
	await _drop(main)

func _test_price_blood() -> void:
	var main := await _trial("sorceress","thunder_strike",[{"id":"pact_life","value":22}])
	var p := _player(main)
	var def := SkillDB.skill("thunder_strike")
	p.stars.light("echo",30)
	p.stars.assign("echo",def.id,p.class_id)
	p.stars.light("blood",30)
	p.skills.inscribe(def.id,"surge")
	var life := ceili(p.max_hp*0.04)
	var total := 14+life
	var paid := []
	p.star_paid.connect(func(h: int) -> void: paid.append(h))
	p.mp = 0
	p.hp = total
	_check(p.hp_cost(def,"") == 10+life and p.hp_cost(def) == total and p.mp_cost(def) == 0,"PRICE: blood converts only the rune-adjusted mana, lifeburn is added once")
	_check(not p.try_cast(0) and p.hp == total and paid.is_empty(),"PRICE: check combined health up front even if each cost alone is affordable")
	p.hp += 1
	_check(p._cast_skill(def,false,true) and p.hp == 1 and p.mp == 0 and paid == [total] and p._segments.size() == 3 and p.sigil_count() == 1,"PRICE: one command payment covers all three segments without a mana refund")
	await _drop(main)

func _test_price_hour() -> void:
	var main := await _trial("sorceress","thunder_strike",[{"id":"pact_slow","value":20}])
	var p := _player(main)
	var def := SkillDB.skill("thunder_strike")
	p.stars.light("echo",30)
	p.stars.assign("echo",def.id,p.class_id)
	p.stars.jewels.set_stone("pulse","hour",p.stars.lit)
	var t := p.skills.timing(def)
	_check(is_equal_approx(t.cooldown,3.48*1.35) and is_equal_approx(t.charge,0.63),"PRICE: heavy edge extends the recovered cooldown, not the hourglass windup")
	p.skills.inscribe(def.id,"haste")
	p.skills.cooldown_scale = 0.5
	t = p.skills.timing(def)
	_check(is_equal_approx(t.cooldown,1.8*1.35) and is_equal_approx(t.charge,0.1125),"PRICE: apply recovery and the rune floor before heavy edge")
	var hp := p.hp
	_check(p.try_cast(0) and p.is_casting() and p.hp == hp and is_equal_approx(p.skills.cooldown_total(def.id),1.8*1.35),"PRICE: the committed clock matches the preview and heavy edge alone never costs HP")
	await _drop(main)
