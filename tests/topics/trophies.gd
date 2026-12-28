extends "res://tests/harness.gd"
## 首领专属装备验证。真实怪物共用模板时仍按关卡结算。地面拾取、词条、穿戴和变招走正式路径。

func _wear_trophy(p: Player, room: String) -> bool:
	var id := BossTrophyDB.item_for(room)
	var item := ItemDB.item(id)
	var inv := p.inventory
	p.level = CharacterDB.max_level()
	if inv.equipped.has(item.slot):
		inv.unequip(item.slot)
	if _ref_of(inv,id) == null:
		inv.add(item)
	return inv.equip_from(_ref_of(inv,id)) and p.arts.trophies.equipped.has(id)

func _cast(p: Player, id := "rising_slash") -> AttackDef:
	var move := SkillDB.attack(SkillDB.skill(id),1)
	p.arts.prepare(move,p)
	return move

func _foe(main: Node2D, x := 566) -> Monster:
	var p := _player(main)
	p.accuracy = 100
	p.crit_rate = -100
	var m := _spawn_monster(main,"slime",Vector2(x,461))
	m.arena = p.arena
	m.max_hp = 99999
	m.hp = m.max_hp
	return m

func _pulses(p: Player) -> Array:
	return p.battle.hazards.filter(func(h: Hazard) -> bool: return h is TrophyPulse and not h.is_queued_for_deletion())

func _test_trophy_config() -> void:
	BossTrophyDB.ensure_loaded()
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BossTrophyDB.PATH))
	var broken := original.duplicate(true)
	broken.rooms.bloomway.item = broken.rooms.forest_trail.item
	broken.rooms.arc_plain.extra = true
	broken.rooms.dry_riverbed.item = "iron_sword"
	broken.rooms.thunder_ruins.power = 120
	broken.rooms.ashen_plain.fx = "missing"
	broken.rooms.chainway.beats = 1
	broken.rooms.mirage_oasis.delay = -1
	broken.rooms.spacetime_rift.trigger = "unknown"
	BossTrophyDB._parse(broken)
	_check(BossTrophyDB.errors.size() == 8 and BossTrophyDB.item_for("spacetime_rift") == "" and BossTrophyDB.source("trophy_forest_trail") == "forest_trail","TROPHIES: reject duplicates, malformed timing, moves and mismatched items")
	broken.rates[1] = 104
	BossTrophyDB._parse(broken)
	_check(BossTrophyDB.chance(1) == 0 and BossTrophyDB.item_for("forest_trail").is_empty(),"TROPHIES: malformed rates disable the pool")
	BossTrophyDB._parse(original)
	var items := {}
	var icons := {}
	var effects := {}
	for area in WorldDB.areas():
		var slots := {}
		var ok := true
		for d in area.dungeons:
			var id := BossTrophyDB.item_for(d.id)
			if id == "" or not ItemDB.has(id):
				ok = false
				continue
			var item := ItemDB.item(id)
			var rule := BossTrophyDB.rule_for(id)
			ok = ok and BossTrophyDB.source(id) == d.id and not item.monster_drop and item.attune == "" and item.level == d.level and RealmArt.item_icon(item) != null and not item.desc.is_empty()
			items[id] = true
			icons[item.icon] = true
			effects[[rule.trigger,rule.effect]] = true
			slots[item.slot] = true
		_check(ok and slots.size() == 8,"TROPHIES: eight class-neutral slots in " + area.id)
	_check(BossTrophyDB.errors.is_empty() and items.size() == 56 and icons.size() == 56 and effects.size() >= 40,"TROPHIES: 56 independent icons, sources and diverse triggers")

func _test_trophy_odds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 178
	var valid := true
	var floor_ok := true
	for tier in 4:
		var hits := 0
		for area in WorldDB.areas():
			for d in area.dungeons:
				for rank: int in [Monster.Rank.NORMAL,Monster.Rank.ELITE]:
					valid = valid and BossTrophyDB.roll(d.id,d.boss,rank,tier,rng) == null
				valid = valid and BossTrophyDB.roll(d.id,"slime",Monster.Rank.BOSS,tier,rng) == null
				var found := false
				for i in 160:
					var stack := BossTrophyDB.roll(d.id,d.boss,Monster.Rank.BOSS,tier,rng)
					if stack == null:
						continue
					found = true
					hits += 1
					valid = valid and stack.def.id == BossTrophyDB.item_for(d.id) and not stack.affixes.is_empty()
					if not stack.affixes.is_empty():
						var first: Dictionary = stack.affixes[0]
						var bounds := GearDB.affix_range(GearDB.affix_entry(first.id),stack.def.level)
						floor_ok = floor_ok and (tier < 2 or first.value*2 >= bounds.x+bounds.y) and (tier < 3 or first.value == bounds.y)
				valid = valid and found
		var expected := int([8,13,20,30][tier])
		_check(BossTrophyDB.chance(tier) == expected and absi(hits-roundi(89.6*expected)) < 200,"TROPHIES: independent odds at tier %d, observed %d" % [tier,hits])
	_check(valid and BossTrophyDB.roll("missing","ogre_boss",Monster.Rank.BOSS,3,rng) == null,"TROPHIES: only the assigned boss can drop its actual gear")
	_check(floor_ok,"TROPHIES: higher tiers keep the midpoint and maximum affix floors")

func _test_trophy_claim() -> void:
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	var room := WorldDB.dungeon("forest_trail")
	await game.enter_dungeon(room,FirstChapter.greenhouse(room),WorldDB.difficulty(0))
	var d := _dungeon(main)
	d.jump_to(d.layout.boss_cell)
	_pacify(main)
	var boss := d.room.monsters[0]
	var id := BossTrophyDB.item_for(room.id)
	var rates := BossTrophyDB._rates
	BossTrophyDB._rates = [100,100,100,100]
	var table := boss.drop_table
	boss.drop_table = ""
	boss._drop_rewards()
	_check(d.room.ground_items().all(func(it: GroundItem) -> bool: return it.stack.def.id != id),"TROPHIES: no back door through disabled rewards")
	boss.drop_table = table
	p.global_position = d.room.center-Vector2(345,0)
	boss.hp = 0
	boss.die()
	BossTrophyDB._rates = rates
	await _step(68)
	var found := d.room.ground_items().filter(func(it: GroundItem) -> bool: return it.stack.def.id == id)
	_check(found.size() == 1 and game.boss_spoils().has(found[0]) and p.inventory.count_of(id) == 0,"TROPHIES: one physical item after boss death and guard cleanup")
	if not found.is_empty():
		var stack: ItemStack = found[0].stack
		var lines: Array = stack.to_save().affixes
		game.collect_boss_spoils()
		await _step(2)
		game.collect_boss_spoils()
		var inv := p.inventory
		_check(inv.count_of(id) == 1 and inv.stack_at(_ref_of(inv,id)) == stack and not lines.is_empty() and game.run.loot_count(id) == 1,"TROPHIES: collect original rolled object once")
		_check(inv.equip_from(_ref_of(inv,id)) and p.arts.trophies.equipped.has(id),"TROPHIES: real drop is wearable at the dungeon level")
		var snapshot := p.to_save()
		inv.unequip("bracelet")
		p.apply_save(snapshot)
		var restored: ItemStack = inv.equipped.get("bracelet")
		_check(restored != null and restored.def.id == id and restored.to_save().get("affixes",[]) == lines and p.arts.trophies.equipped.has(id),"TROPHIES: save round trip preserves affixes and rebuilds rules")
	await _drop(main)

func _test_trophy_blades() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main,Vector2(363,461)))
	var m := _foe(main)
	_check(_wear_trophy(p,"abandoned_outpost"),"FOX RING: equipped outside a set")
	var move := _cast(p,"triple_slash")
	p.arts.contact(p,move,m)
	p.arts.contact(p,move.segments[-1],m)
	var nodes := _pulses(p)
	_check(nodes.size() == 1,"FOX RING: all segments share one delayed twin cut")
	if not nodes.is_empty():
		var pulse := nodes.front() as TrophyPulse
		var initial := m.hp
		var dir := pulse.facing
		var strike := pulse.def
		_check(strike.branch and strike.gear_cast.is_empty() and strike.damage == maxi(1,roundi(move.damage*0.21)) and pulse.global_position == m.global_position,"FOX RING: snapshot a fresh nonrecursive attack")
		await _step(18)
		_check(m.hp == initial,"FOX RING: no early damage")
		await _step(12)
		var first := m.hp
		_check(first < initial and pulse._index == 1 and pulse.facing == dir,"FOX RING: first cut lands after delay")
		await _step(16)
		_check(m.hp < first and _pulses(p).is_empty(),"FOX RING: second cut damages and ends without recursion")
		p.arts.contact(p,_cast(p),m)
		_check(_pulses(p).is_empty(),"FOX RING: new skills respect the internal cooldown")
		await _step(148)
		p.arts.contact(p,_cast(p),m)
		_check(_pulses(p).size() == 1,"FOX RING: cooldown expires")
	await _drop(main)

func _test_trophy_dial() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main,Vector2(360,461)))
	var m := _foe(main)
	_check(_wear_trophy(p,"eclipse_altar") and _wear_trophy(p,"spacetime_rift"),"DIAL: mix necklace and mirror")
	p.arts.contact(p,_cast(p),m)
	p.arts.contact(p,_cast(p),m)
	_check(_pulses(p).is_empty(),"DIAL: repeated opener alone does not arm the mirror or dial")
	var closer := _cast(p,"triple_slash")
	p.arts.contact(p,closer,m)
	var active := _pulses(p)
	_check(active.size() == 2 and closer.gear_cast.trophy_paid.size() == 2,"DIAL: one link triggers both distinct pieces")
	p.skills.set_cooldown("triple_slash",10,10)
	await _step(15)
	_check(is_equal_approx(p.skills.cooldown_left("triple_slash"),9.5),"DIAL: double recovery inside the sun")
	p.global_position.x += 235
	await _step(12)
	_check(is_equal_approx(p.skills.cooldown_left("triple_slash"),9.3),"DIAL: ordinary recovery outside")
	p.global_position.x -= 235
	await _step(98)
	_check(_pulses(p).is_empty() and is_equal_approx(p.skills.cooldown_left("triple_slash"),10.0-233.0/60.0),"DIAL: two seconds only, no permanent boost")
	var before := p.skills.cooldown_left("triple_slash")
	p.skills.advance_cooldowns_frame()
	p.skills.advance_cooldowns_frame()
	_check(is_equal_approx(before-p.skills.cooldown_left("triple_slash"),1.0/60),"DIAL: overlapping sundials cap at double speed")
	await _drop(main)

func _test_trophy_replay() -> void:
	var previous_class := Game.new_class
	for job: String in ["warrioress","archer","steamwright","sorceress"]:
		Game.new_class = job
		var main := await _spawn_main()
		await _clear_field(main)
		var p := _player(main)
		p.reset(_at(main,Vector2(409,461)))
		var m := _foe(main,563)
		var mirror := _wear_trophy(p,"spacetime_rift")
		var skill: String = {"warrioress":"rising_slash","archer":"gale_nock","steamwright":"turbine_shot","sorceress":"astral_seed"}[job]
		var move := _cast(p,skill)
		p.arts.contact(p,_cast(p,"triple_slash"),m)
		p.arts.contact(p,move,m)
		var active := _pulses(p)
		_check(mirror and active.size() == 1,"MIRROR: available to " + job)
		if not active.is_empty():
			var replay := (active.front() as TrophyPulse).def
			_check(replay.kind == move.kind and replay.branch and replay.damage == maxi(1,roundi(move.damage*0.55)) and replay.segments.is_empty() and replay.gear_cast.is_empty() and replay.elements == move.elements,"MIRROR: single scaled hit for " + job)
			var before := m.hp
			await _step(27)
			_check(before == m.hp,"MIRROR: wait before the echo " + job)
			await _step(38)
			_check(m.hp < before and _pulses(p).is_empty(),"MIRROR: actual replay damages once as " + job)
		await _drop(main)
	Game.new_class = previous_class

func _test_trophy_conditions() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main,Vector2(331,461)))
	var m := _foe(main,502)
	var other := _foe(main,804)
	_check(_wear_trophy(p,"crystal_roots") and _wear_trophy(p,"elder_canopy") and _wear_trophy(p,"dry_riverbed"),"TRIGGERS: switch overlapping shoulder slot and keep ring")
	var cast := _cast(p)
	p.arts.contact(p,cast,m)
	p.arts.contact(p,cast,m)
	_check(_pulses(p).is_empty(),"TRIGGERS: duplicate contact at close range cannot pay")
	p.arts.contact(p,cast,other)
	_check(_pulses(p).size() == 2 and cast.gear_cast.trophy_paid.size() == 2,"TRIGGERS: same attack connects at range with a second target")
	_check(_wear_trophy(p,"elder_canopy"),"TRIGGERS: re-equip air chase")
	cast = _cast(p)
	p.arts.contact(p,cast,m,false)
	_check(cast.gear_cast.trophy_paid.is_empty(),"TRIGGERS: target was grounded")
	p.arts.contact(p,cast,m,true)
	_check(cast.gear_cast.trophy_paid.has("trophy_elder_canopy"),"TRIGGERS: chase only after launch")
	await _drop(main)

func _test_trophy_reset() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	var p := _player(main)
	var m := _foe(main)
	_check(_wear_trophy(p,"abandoned_outpost"),"RESET: equip ring")
	var old := _cast(p)
	p.inventory.unequip("ring")
	_wear_trophy(p,"abandoned_outpost")
	p.arts.contact(p,old,m)
	var branch := _cast(p)
	branch.branch = true
	p.arts.contact(p,branch,m)
	_check(_pulses(p).is_empty(),"RESET: no old-generation credit or branch feedback")
	p.arts.contact(p,_cast(p),m)
	p.inventory.unequip("ring")
	_wear_trophy(p,"abandoned_outpost")
	p.arts.contact(p,_cast(p),m)
	_check(_pulses(p).size() == 1,"RESET: swap cannot reset internal cooldown")
	var hp := m.hp
	p.input_locked = true
	await _step(39)
	_check(m.hp == hp and _pulses(p).is_empty(),"RESET: player lock cancels queued damage")
	p.input_locked = false
	await _drop(main)

func _test_trophy_bonuses() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main,Vector2(355,461)))
	var m := _foe(main,489)
	_check(_wear_trophy(p,"lava_rift") and _wear_trophy(p,"bonefield") and _wear_trophy(p,"witch_lab") and _wear_trophy(p,"still_lake") and _wear_trophy(p,"tower_base"),"BONUS: five slots can be combined")
	p.hp = floori(p.max_hp*0.4)
	p.mp = 0
	p.skills.set_cooldown("rising_slash",10,10)
	m.hp = floori(m.max_hp*0.45)
	var hp := p.hp
	p.arts.contact(p,_cast(p),m)
	_check(p.hp > hp and p.has_shield(CharacterDB.Shield.PHYSICAL),"BONUS: wounded target heals and close contact grants a ward")
	_check(p.mp == 0 and p.skills.cooldown_left("rising_slash") == 10.0,"BONUS: no free resources for the opener")
	p.arts.contact(p,_cast(p,"triple_slash"),m)
	_check(p.mp > 0,"BONUS: alternating skills restores mana")
	p.arts.contact(p,_cast(p),m)
	_check(is_equal_approx(p.skills.cooldown_left("rising_slash"),7.6),"BONUS: third cast recovers part of its own cooldown")
	await _drop(main)

func _test_trophy_map() -> void:
	var saved_language := I18n.current()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var game := _game(main)
	var map := _world_map(main)
	var items: CanvasLayer = main.get_node("ItemUI")
	game.open_world_map("sylvana")
	await _step(6)
	for lang: String in ["en","zh_CN"]:
		I18n.set_locale(lang)
		var ok := true
		for region in WorldDB.areas():
			for d in region.dungeons:
				map._select_dungeon(d)
				await _step(3)
				var slot := map._trophy_slot
				ok = ok and is_instance_valid(slot) and slot.stack.def.id == BossTrophyDB.item_for(d.id) and map._trophy_row.is_visible_in_tree()
				ok = ok and map._loot.get_global_rect().encloses(map._trophy_row.get_global_rect()) and not map._trophy_row.get_global_rect().intersects(map._map.get_global_rect())
		_check(ok,"TROPHY MAP: all 56 entries inside their card in " + lang)
		await _mouse_move(map._trophy_slot.get_global_rect().get_center())
		await _step(5)
		var last := WorldDB.dungeon("spacetime_rift")
		_check(items._tooltip.visible and items._tt_extra.get_child_count() > 0 and items._tt_extra.get_child(0).text.contains(I18n.t(last.display_name)) and items._tt_desc.text.contains(I18n.t(map._trophy_slot.stack.def.desc)),"TROPHY MAP: hover reveals source and rule in " + lang)
		await _mouse_move(Vector2(1238,71))
		game.player.level = CharacterDB.max_level()
		game.cleared["forest_trail"] = 3
		map._select_dungeon(WorldDB.dungeon("forest_trail"))
		for i in 4:
			map._on_chip_clicked(map.chip(i))
			await _step(3)
			_check(map._trophy_row.get_child(-1).text == "%d%%" % BossTrophyDB.chance(i),"TROPHY MAP: rates follow difficulty %d in %s" % [i,lang])
	_check(not items._tooltip.visible,"TROPHY MAP: previous tooltip released")
	await _drop(main)
	I18n.set_locale(saved_language)
	Game.dev_mode = dev

func _test_trophy_paths() -> void:
	var main := await _spawn_main()
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main,Vector2(312,461)))
	var m := _foe(main,679)
	var other := _foe(main,904)
	m.super_armor = true
	other.super_armor = true
	var original := m.global_position
	var move := _cast(p)
	var paths := {}
	for name: String in ["return","follow","orbit","chain","flank"]:
		var room: String = {"return":"chainway","follow":"fungal_wood","orbit":"root_labyrinth","chain":"sealed_hall","flank":"crystal_roots"}[name]
		var rule := BossTrophyDB.rule_for(BossTrophyDB.item_for(room))
		paths[name] = TrophyPulse.begin(p,move,m,rule)
	var line := TrophyPulse.begin(p,move,m,BossTrophyDB.rule_for("trophy_ashen_plain"))
	await _step(14)
	_check(paths.flank.global_position.y < original.y and paths["return"].global_position == original,"PATH: lateral fork and tether start at distinct points")
	m.global_position.x -= 96
	p.global_position.x += 63
	await _step(12)
	_check(paths["return"].global_position.distance_to(original.lerp(_at(main,Vector2(312,461)),0.5)) < 1.0,"PATH: return toward the original position")
	_check(paths.orbit.global_position.distance_to(p.global_position) < 1.0 and paths.follow.global_position.distance_to(m.global_position) < 12.0,"PATH: orbit and pursuit move with their respective owners")
	_check(paths.chain.global_position.distance_to(other.global_position) < 8.0,"PATH: arc selects a different target")
	_check(is_instance_valid(line) and line._index == 2 and line.global_position == original+Vector2(158,0),"PATH: forward wave advances one step")
	await _step(5)
	_check(_pulses(p).size() >= 1,"PATH: overlapping branches are independent")
	await _drop(main)
