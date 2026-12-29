extends "res://tests/harness.gd"
## 背水从真实技能栏和战场判定验证。小半径目标放在原纵深之外，收益只在本次动作内有效。

func _equip(job: String, skill: String, value: int) -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn_main()
	Game.new_class = old
	await _clear_field(main)
	var p := _player(main)
	p.skills.grant(skill)
	p.skills.set_slot(0,skill)
	var lines: Array[Dictionary] = [{"id":"surge_area","value":value}]
	p.inventory.equipped.weapon.affixes = lines
	p.inventory.changed.emit()
	p.reset(_at(main,Vector2(360,461)))
	p.facing = 1
	return main

func _test_surge_area_melee() -> void:
	var main := await _equip("warrioress","moon_hook",50)
	var p := _player(main)
	var def := SkillDB.skill("moon_hook")
	p.max_hp = 1001
	p.hp = 351
	var normal := StarText.project(p,def,"",{})
	_check(not normal.area and not SurgeArea.active(p,def), "LAST STAND: rounding cannot activate above 35 percent")
	var lane: Rect2 = normal.motion.ground_area().world_rect(Vector2.ZERO,1)
	var foe := _spawn_monster(main,"slime",Vector2.ZERO)
	foe.arena = p.arena
	foe.hurt_radius = 2
	foe.max_hp = 50000
	foe.reset(p.global_position + Vector2(128,lane.size.y * 0.65))
	p.accuracy = 500
	p.max_hp = 1000
	p.hp = 350
	_check(not Hitbox.new(p,normal.motion).reaches(foe) and SurgeArea.active(p,def) and p.try_cast(0), "LAST STAND: exact threshold opens a wider lane")
	var first := p.attack_def
	if first != null:
		var actual := first.ground_area().world_rect(Vector2.ZERO,1)
		_check(actual.get_center().is_equal_approx(lane.get_center()) and actual.size.is_equal_approx(lane.size * Vector2(1,1.5))
			and first.damage == normal.motion.damage and first.box == normal.motion.box, "LAST STAND: centered melee expansion preserves reach, height and power")
		p.hp = p.max_hp
		_check(Hitbox.new(p,first).reaches(foe) and not StarText.project(p,def,"",{}).area, "LAST STAND: a heal during windup changes the next cast only")
		await _step(36)
		_check(foe.hp < foe.max_hp, "LAST STAND: a previously unreachable off-axis monster takes an actual hit")
	await _drop(main)

func _test_surge_area_health() -> void:
	var main := await _equip("sorceress","thunder_strike",30)
	var p := _player(main)
	var def := SkillDB.skill("thunder_strike")
	var native := SkillDB.attack(def,1)
	p.max_hp = 1000
	p.hp = 390
	_check(not SurgeArea.active(p,def), "LAST STAND: full price matters before a cast")
	p.stat_bonuses.pact_life = 22
	_check(SurgeArea.active(p,def) and p.hp == 390 and p.try_cast(0) and p.hp == 350, "LAST STAND: lifeburn itself can cross the threshold")
	var cast := p.attack_def
	_check(cast != null and cast.ground_area().same_as(HitArea.ellipse(330,0,176,228.8))
		and native.area.same_as(HitArea.circle(330,0,176)) and SkillDB.attack(def,1).area.same_as(native.area), "LAST STAND: a circle becomes a private ellipse without editing the template")
	p.cancel_attack()
	p.stars.light("echo",30)
	p.stars.assign("echo",def.id,p.class_id)
	p.stars.light("blood",30)
	p.stat_bonuses.pact_life = 22
	p.max_hp = 1000
	p.hp = 404
	var bare := StarText.project(p,def,"echo",{},null,"")
	var plan := StarText.project(p,def,"echo",{},null,"surge")
	_check(not bare.area and plan.area and p.hp == 404 and plan.motion.segments.size() == 2
		and plan.motion.segments.all(func(hit: AttackDef) -> bool: return hit.area.same_as(HitArea.ellipse(330,0,176,228.8))), "LAST STAND: rune-specific blood and lifeburn are quoted without spending")
	var other := p.stars.preview_copy()
	other.bindings.clear()
	_check(not StarText.project(p,def,"",{},other,"surge").area and StarText.project(p,def,"echo",{},p.stars.preview_copy(),"surge").area, "LAST STAND: proposed chart uses its own blood binding")
	p.hp = p.hp_cost(def)
	_check(not SurgeArea.active(p,def) and not StarText.project(p,def,"echo",{}).area, "LAST STAND: a lethal quote cannot activate")
	await _drop(main)

func _test_surge_area_shots() -> void:
	var main := await _equip("archer","pin_feather",40)
	var p := _player(main)
	var def := SkillDB.skill("pin_feather")
	p.skills.inscribe(def.id,"twin")
	p.stat_bonuses.pact_split = 60
	p.stat_bonuses.art_echo = 48
	var regular := StarText.project(p,def,"",{})
	p.hp = 1
	var wide := StarText.project(p,def,"",{})
	_check(wide.area and wide.split and regular.split and not regular.area and StarText.hits(regular.motion) == StarText.hits(wide.motion), "LAST STAND: scatter and afterstrike keep their per-hit damage")
	var depth := CharacterDB.hit_depth()
	_check(p.try_cast(0) and p._segments.size() == 2 and p._segments.all(func(hit: AttackDef) -> bool:
		return is_equal_approx(hit.ground_area().size.y,depth*1.4) and Projectile.slopes(hit).size() == 3 and hit.damage == wide.motion.damage),
		"LAST STAND: each original beat gets wider just once, retaining the same three lanes")
	var echo := p.attack_def.affix_echo if p.attack_def != null else null
	_check(echo != null and echo.branch and is_equal_approx(echo.ground_area().size.y,depth), "LAST STAND: equipment echoes do not inherit the expanded lane")
	await _drop(main)

func _test_surge_area_field() -> void:
	var main := await _equip("sorceress","astral_seed",50)
	var p := _player(main)
	var def := SkillDB.skill("astral_seed")
	var native := SkillDB.attack(def,1)
	var art := native.visual.duplicate(true)
	var fx := native.fx.duplicate(true)
	var normal := StarText.project(p,def,"",{},null,"bloom")
	p.hp = 1
	var wide := StarText.project(p,def,"",{},null,"bloom")
	var field: AttackDef = wide.motion
	_check(wide.area and field.pulse_only and field.radius.is_equal_approx(Vector2(184,82.8) * 1.35 * Vector2(1,1.5))
		and field.reach == normal.motion.reach and field.interval == normal.motion.interval and field.damage == normal.motion.damage, "LAST STAND: native pulses expand after the area rune without changing timing or placement")
	_check(field.visual.scale.is_equal_approx(normal.motion.visual.scale * Vector2(1,1.5)) and field.fx.scale.is_equal_approx(normal.motion.fx.scale * Vector2(1,1.5))
		and native.visual == art and native.fx == fx and native.radius.is_equal_approx(Vector2(184,82.8)), "LAST STAND: private field art matches the new ground footprint")
	var actual := Field.open(p.arena,p,field)
	var point := actual.global_position + Vector2(0,130)
	_check(not normal.motion.ground_area().meets_circle(actual.global_position,1,point,1) and actual.hitboxes[0].reaches_at(point,1,Vector2.ZERO), "LAST STAND: field ticks use the widened radius")
	await _drop(main)

func _test_surge_area_exclusions() -> void:
	var main := await _equip("archer","pin_feather",50)
	var p := _player(main)
	p.hp = 1
	_check(not SurgeArea.active(p,SkillDB.skill("magic_shield")) and not SurgeArea.active(p,SkillDB.skill("phantom_double")), "LAST STAND: skip buffs and summons")
	var shot := AttackDef.make({"kind":AttackDef.Kind.SHOT,"area":HitArea.rect(8,-6,70,28),"damage":10})
	_check(not SurgeArea.apply(p,shot), "LAST STAND: basic projectiles keep their shape")
	shot.skill = "pin_feather"
	var branch := shot.copy_all()
	branch.branch = true
	var returned := shot.copy_all()
	returned.returned = true
	var other := shot.copy_all()
	other.skill = "twin_fang"
	var blank := shot.copy_all()
	blank.damage = 0
	shot.segments = [branch,returned,other,blank]
	_check(SurgeArea.apply(p,shot) and shot.area.same_as(HitArea.rect(8,-13,70,42)) and shot.segments.all(func(hit: AttackDef) -> bool:
		return hit.area.same_as(HitArea.rect(8,-6,70,28))), "LAST STAND: centered growth excludes reflected, derived, unrelated and harmless segments")
	var tail := SkillDB.attack(SkillDB.skill("pin_feather"),1)
	branch.segments = [tail]
	returned.segments = [tail]
	_check(not SurgeArea.apply(p,branch) and not SurgeArea.apply(p,returned), "LAST STAND: a non-native parent cannot grant coverage to children")
	p.stat_bonuses.erase("surge_area")
	_check(not SurgeArea.active(p,SkillDB.skill("pin_feather")) and not SurgeArea.apply(p,shot), "LAST STAND: removal restores normal coverage at low life")
	await _drop(main)
