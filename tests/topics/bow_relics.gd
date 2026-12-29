extends "res://tests/harness.gd"
## 训练借用下的射手传奇。检查技能栏、支付、印记与实际放出的箭，不依赖命中随机数。

func _bow_room(stone: String, id: String) -> Node2D:
	var old := Game.new_class
	Game.new_class = "archer"
	var main := await _spawn()
	Game.new_class = old
	_game(main).enter_training()
	var hall := _game(main).place as TrainingGround
	hall.lend_skills()
	var p := hall.p
	p.skills.set_slot(0,id)
	p.stars.light("pulse",30)
	p.stars.jewels.set_stone("pulse",stone,p.stars.lit)
	await _step(3)
	return main

func _test_bow_volley() -> void:
	var main := await _bow_room("volley","whistling_arrow")
	var p := _player(main)
	var def := SkillDB.skill("whistling_arrow")
	var b := p.stars
	_check(BowRelics.cost(p,def,0) == 0,"VOLLEY: unbound free skills stay free")
	b.light("bind",30)
	b.assign("bind",def.id,p.class_id)
	b.light("focus",30)
	b.assign("focus","twin_fang",p.class_id)
	_check(BowRelics.cost(p,def,0) == 20 and BowRelics.cost(p,SkillDB.skill("twin_fang"),20) == 20,"VOLLEY: only free bound attacks require the new payment")
	var labels := []
	p.relic_triggered.connect(func(id: String) -> void: labels.append(id))
	p.special = 19
	var mana := p.mp
	_check(not p._is_ready(def) and not p.try_cast(0) and p.special == 19 and p.mp == mana and labels.is_empty(),"VOLLEY: rejected before mana, cooldown and trigger")
	p.special = 30
	_check(p.try_cast(0) and p.special == 10 and labels == ["volley"],"VOLLEY: pay once and trigger once")
	var parts := p._segments
	_check(parts.size() == 3 and parts.all(func(hit: AttackDef) -> bool: return hit.damage == 18),"VOLLEY: 66 percent whistle at 65 percent bind then 42 percent volley")
	_check(parts.size() == 3 and parts[0].debuff.is_empty() and parts[1].ailment.is_empty() and parts[2].debuff.get("name") == "Whistle Mark" and parts[2].ailment.get("kind") == "root","VOLLEY: the last arrow applies the mark and root")
	await _drop(main)

func _test_bow_chime() -> void:
	var main := await _bow_room("volley","whistling_arrow")
	var p := _player(main)
	var b := p.stars
	b.light("echo",30)
	var def := SkillDB.skill("whistling_arrow")
	var motion := SkillDB.attack(def,1)
	motion.aim_gain = 10
	StarMotion.apply(motion,"echo",{})
	BowRelics.preview(p,def,motion,"echo",b)
	var hits := [motion]+motion.segments
	_check(hits.size() == 9 and motion.damage == 10 and motion.aim_gain == 10 and motion.segments.all(func(hit: AttackDef) -> bool: return hit.aim_gain == 0),"VOLLEY: preview at three lit stars splits each echo without multiplying resource gain")
	_check(b.form_for(def.id).is_empty() and SkillDB.attack(def,1).segments.is_empty(),"VOLLEY: preview leaves bindings and skill templates intact")
	b.assign("echo",def.id,p.class_id)
	b.light("iron",30)
	b.jewels.set_stone("iron","volley",b.lit)
	b.jewels.set_stone("pulse","chime",b.lit)
	p.attack_speed = 2.0
	p.special = 20
	var arrows := []
	p.fx_released.connect(func(_actor: Entity,hit: AttackDef) -> void: arrows.append(hit))
	_check(p.try_cast(0) and p.special == 0 and p._segments.size() == 12,"VOLLEY: four chimes times three arrows")
	await _step(35)
	_check(arrows.size() == 12 and arrows[11].debuff.get("name") == "Whistle Mark" and arrows[10].debuff.is_empty(),"VOLLEY: even at double speed all twelve arrows actually launch")
	await _drop(main)

func _test_bow_deadeye() -> void:
	var main := await _bow_room("deadeye","twin_fang")
	var p := _player(main)
	var def := SkillDB.skill("twin_fang")
	p.special = 19.9
	_check(BowRelics.cost(p,def,20) == 20 and not p.try_cast(0),"DEADEYE: no discount below normal threshold")
	p.special = 49.9
	_check(BowRelics.cost(p,def,20) == 49 and BowRelics.cost(p,SkillDB.skill("flying_blade"),0) == 0,"DEADEYE: only naturally paid skills use all Aim")
	var motion := SkillDB.attack(def,1)
	BowRelics.preview(p,def,motion,"",p.stars)
	_check(motion.damage == 70 and p.special == 49.9,"DEADEYE: preview counts two complete tens without draining Aim")
	_check(p.try_cast(0) and p.special == 0,"DEADEYE: fractional remainder cleared on cast")
	p.special = 60
	_check(p._segments.size() == 2 and p._segments[0].damage == 70 and p._segments[1].damage == 96,"DEADEYE: both arrows snapshot 18 percent, later refills do not affect them")
	await _drop(main)

func _test_bow_skyhunt() -> void:
	var main := await _bow_room("skyhunt","twin_fang")
	var p := _player(main)
	var def := SkillDB.skill("twin_fang")
	p.special = 39
	_check(BowRelics.cost(p,def,20) == 40 and not p.try_cast(0),"SKYHUNT: ground surcharge blocks underfunded cast")
	_check(BowRelics.cost(p,SkillDB.skill("wild_hunt"),60) == 60 and BowRelics.cost(p,SkillDB.skill("pin_feather"),0) == 0,"SKYHUNT: cap at maximum and preserve free attacks")
	p.special = 0
	await _tap("jump")
	_check(p.is_airborne() and p.aerial.offer(p,def) and not BowRelics.air_allowed(p,SkillDB.skill("sunshaft")) and BowRelics.cost(p,SkillDB.skill("sunshaft"),40) == 60,"SKYHUNT: only Twin Fangs gains air permission")
	_check(p.try_cast(0) and p.special == 0 and p._hover and p.aerial.active(p),"SKYHUNT: airborne cast hovers and costs no Aim")
	var shots := p._segments
	_check(shots.size() == 2 and shots[0].damage == 71 and shots[1].damage == 97 and shots[0].descent > 0 and shots[1].descent == shots[0].descent and shots[1].finish.get("mark") == "Whistle Mark","SKYHUNT: both arrows dive at 120 percent and still finish marks")
	p.stars.jewels.set_stone("pulse","",p.stars.lit)
	_check(not BowRelics.air_allowed(p,def) and BowRelics.cost(p,def,20) == 20 and not def.usable_in_air(),"SKYHUNT: removal restores ground-only skill and resource requirement")
	await _drop(main)
