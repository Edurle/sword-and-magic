extends "res://tests/harness.gd"
## 装备联动。原招和接招走真实命中判定，附伤由 TrophyPulse 自己走完。
const VINE := "trophy_forest_trail"
const LIFT := "launch_boots"
const STRIDE := "crowd_stride"
const CHIME := "sky_chime"
const ANVIL := "trophy_forge_remains"
const TWIN := "trophy_abandoned_outpost"
const ECHO := "trophy_sunset_terrace"
const LINE := "trophy_ashen_plain"

func _test_link_config() -> void:
	GearLinkDB.ensure_loaded()
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GearLinkDB.PATH))
	var bad := original.duplicate(true)
	bad.step = 0
	bad.echo.fx = "missing"
	bad.flow.refund = 110
	GearLinkDB._parse(bad)
	_check(GearLinkDB.errors.size() == 3 and GearLinkDB.window() == 0, "LINKS: invalid reach, missing art and unsafe refund disable all links")
	bad = original.duplicate(true)
	bad.cooldown = 2
	bad.hunt.power = 12.5
	bad.resources.extra = 1
	GearLinkDB._parse(bad)
	_check(GearLinkDB.errors.size() == 3 and GearLinkDB.rule("echo").is_empty(), "LINKS: enforce cooldown, integer damage and known resources")
	GearLinkDB._parse(original)
	_check(GearLinkDB.errors.is_empty() and GearLinkDB.step() == 120 and GearLinkDB.window() == 3 and GearLinkDB.cooldown() == 4, "LINKS: restore valid configuration")
	var inv := Inventory.new()
	var one := ItemStack.new(ItemDB.item(VINE))
	inv.equipped[one.def.slot] = one
	var boots := ItemStack.new(ItemDB.item(LIFT))
	inv.equipped[boots.def.slot] = boots
	var same := ItemStack.new(ItemDB.item(LINE))
	_check(GearLinkDB.pairs(inv, null) == [{"kind":"rise","first":VINE,"second":LIFT}], "LINKS: an ordinary launcher can follow the first boss")
	_check(GearLinkDB.pairs(inv, same).is_empty() and inv.equipped[one.def.slot] == one, "LINKS: trial replaces the slot without committing")
	_check(GearLinkDB.pairs(inv, same, VINE) == [{"kind":"rise","first":LINE,"second":LIFT}], "LINKS: preview uses the selected power on its actual host")
	var broken := ItemStack.new(ItemDef.new())
	broken.def.id = LIFT
	broken.def.slot = boots.def.slot
	broken.def.stats = boots.def.stats
	broken.def.durability = 8
	_check(GearLinkDB.pairs(inv, broken).is_empty(), "LINKS: broken candidates cannot participate")
	inv.equipped[boots.def.slot] = broken
	_check(GearLinkDB.pairs(inv, null).is_empty(), "LINKS: broken partner cannot participate")

func _test_link_pairs() -> void:
	var gear: Array[ItemStack] = []
	for area in WorldDB.areas():
		for d in area.dungeons:
			gear.append(ItemStack.new(ItemDB.item(BossTrophyDB.item_for(d.id))))
	var inv := Inventory.new()
	var covered := {}
	var totals := {}
	var invalid := 0
	for a in gear:
		inv.equipped.clear()
		inv.equipped[a.def.slot] = a
		for b in gear:
			for pair in GearLinkDB.pairs(inv, b):
				if a.def.slot == b.def.slot or pair.first == pair.second or not (pair.first in [a.def.id,b.def.id] and pair.second in [a.def.id,b.def.id]):
					invalid += 1
				covered[pair.first] = true
				covered[pair.second] = true
				if pair.first == a.def.id:
					totals[pair.kind] = totals.get(pair.kind, 0) + 1
	_check(invalid == 0 and covered.size() == 56, "LINKS: every boss reward participates across slots [%d/%d]" % [covered.size(), invalid])
	_check(totals == {"flow":441,"rise":201,"hunt":196,"echo":55}, "LINKS: count distinct directional opportunities %s" % [totals])

var _events: Array[String] = []

func _link_room(gear: Array) -> Node2D:
	var old := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	Game.new_class = old
	await _clear_field(main)
	var p := _player(main)
	p.reset(_at(main, Vector2(360,461)))
	p.level = CharacterDB.max_level()
	for id: String in gear:
		p.inventory.add(ItemDB.item(id))
		p.inventory.equip_from(_ref_of(p.inventory, id))
	p.accuracy = 100
	p.crit_rate = -100
	_events.clear()
	p.arts.links.completed.connect(func(kind: String, reward: String) -> void: _events.append(kind + "/" + reward))
	return main

func _link_foe(main: Node2D, x := 530) -> Monster:
	var m := _spawn_monster(main, "slime", Vector2(x,461))
	m.arena = _player(main).arena
	m.max_hp = 99999
	m.hp = m.max_hp
	m.super_armor = true
	return m

func _swing(p: Player, id := "searing_ground") -> AttackDef:
	var move := SkillDB.attack(SkillDB.skill(id),1)
	p.arts.prepare(move, p)
	move.kind = AttackDef.Kind.MELEE
	move.damage = 100
	move.box = Rect2(-110,0,720,500)
	move.area = null
	move.knockback = 0
	move.launch = 0
	move.stun = 0
	move.poise = 0
	move.hitstop = 0
	move.magic = false
	return move

func _resolve_hit(p: Player, move: AttackDef) -> void:
	var boxes: Array[Hitbox] = [Hitbox.new(p, move)]
	p.battle._resolve(boxes, p.arena, false)

func _bursts(p: Player) -> Array:
	return p.battle.hazards.filter(func(h: Hazard) -> bool: return h is TrophyPulse and not h.is_queued_for_deletion())

func _test_link_rise() -> void:
	var main := await _link_room([VINE, LIFT, STRIDE])
	var p := _player(main)
	var m := _link_foe(main)
	var side := _link_foe(main, 560)
	_resolve_hit(p, _swing(p))
	var early := _swing(p, "flame_slash")
	_check(GearLinks.prompt(m).is_empty() and _bursts(p).size() == 1, "LINK HIT: casting alone cannot start a link")
	await _step(16)
	var mark := GearLinks.prompt(m)
	_check(mark.get("kind") == "rise" and mark.get("ready",false) and not GearLinks.prompt(side).is_empty(), "LINK HIT: one pull marks two enemies and beats generic reflow")
	await _step(16)
	_check(not mark.is_empty() and mark == GearLinks.prompt(m), "LINK HIT: later beats cannot refresh the opening")
	_resolve_hit(p, early)
	_resolve_hit(p, _swing(p))
	_check(_events.is_empty(), "LINK HIT: reject earlier casts and a repeat of the opener")
	m.gain_shield(CharacterDB.Shield.PHYSICAL, 2, 100000)
	side.gain_shield(CharacterDB.Shield.PHYSICAL, 2, 100000)
	_resolve_hit(p, _swing(p, "flame_slash"))
	_check(_events.is_empty(), "LINK HIT: fully shielded attacks cannot consume marks")
	m.shields.clear()
	side.shields.clear()
	var close := _swing(p, "flame_slash")
	close.poise = 1
	m.super_armor = false
	_resolve_hit(p, close)
	_check(_events.size() == 1 and _events[0].begins_with("rise/") and _events[0].length() > 5 and GearLinks.prompt(side).is_empty(), "LINK HIT: a crowd grants one reward and clears parallel windows")
	_check(m.poise_lost() == 2 and side.poise_lost() == 1 and close.poise == 1, "LINK HIT: extra wear stays on the first target [%d,%d]" % [m.poise_lost(),side.poise_lost()])
	var waves := _bursts(p)
	_check(waves.size() == 1 and waves[0].def.branch and waves[0].def.link_seed.is_empty() and waves[0].def.damage == 32, "LINK HIT: a single non-recursive follow-up")
	var hp := m.hp
	await _step(11)
	_check(m.hp < hp and m.is_airborne() and not side.is_airborne(), "LINK HIT: delayed lift obeys armor")
	await _drop(main)

func _test_link_hunt() -> void:
	for sky in [true, false]:
		var main := await _link_room([ANVIL, CHIME])
		var p := _player(main)
		var m := _link_foe(main)
		_resolve_hit(p, _swing(p))
		await _step(34)
		var mark := GearLinks.prompt(m)
		_check(mark.get("kind") == "hunt" and not mark.get("ready", true), "LINK HUNT: armored target shows a pending prompt")
		var close := _swing(p, "flame_slash")
		if sky:
			m.super_armor = false
			close.launch = 780
		else:
			close.poise = 30
		_resolve_hit(p, close)
		_check(_events.is_empty() and GearLinks.prompt(m).get("ready", false), "LINK HUNT: the hit that launches or breaks cannot chase itself")
		_resolve_hit(p, _swing(p, "flame_slash"))
		var hits := _bursts(p).filter(func(h: TrophyPulse) -> bool: return h._pattern == "track" and h.def.damage == 24)
		_check(_events.size() == 1 and _events[0].begins_with("hunt/") and hits.size() == 1 and hits[0]._beats == 2, "LINK HUNT: follow with two tracking blows after launch or break")
		var hp := m.hp
		m.global_position.x += 243
		await _step(9)
		var after := m.hp
		m.global_position.x += 225
		await _step(11)
		_check(after < hp and m.hp < after, "LINK HUNT: both pulses follow the moving target")
		await _drop(main)

func _test_link_echo() -> void:
	var main := await _link_room([TWIN,ECHO])
	var p := _player(main)
	var m := _link_foe(main)
	_resolve_hit(p, _swing(p))
	await _step(43)
	var mark := GearLinks.prompt(m)
	_check(mark.get("kind") == "echo" and not mark.get("ready", true), "LINK ECHO: the second slash leaves a pending step")
	p.global_position.x -= 119
	_resolve_hit(p, _swing(p, "flame_slash"))
	_check(_events.is_empty(), "LINK ECHO: 119 pixels is short")
	p.global_position.x -= 1
	_check(GearLinks.prompt(m).get("ready",false), "LINK ECHO: 120 pixels completes the step")
	_resolve_hit(p, _swing(p, "flame_slash"))
	var echoes := _bursts(p)
	_check(_events.size() == 1 and _events[0].begins_with("echo/") and echoes.size() == 1 and echoes[0]._pattern == "replay" and echoes[0].def.damage == 42 and echoes[0].def.skill == "flame_slash", "LINK ECHO: replay the closing skill at reduced power")
	var hp := m.hp
	await _step(17)
	_check(m.hp == hp, "LINK ECHO: leave time to turn")
	await _step(14)
	_check(m.hp < hp and GearLinks.prompt(m).is_empty(), "LINK ECHO: delayed hit does not open a chain")
	await _drop(main)

func _test_link_flow() -> void:
	var main := await _link_room([VINE,STRIDE])
	var p := _player(main)
	var m := _link_foe(main)
	_resolve_hit(p, _swing(p))
	await _step(30)
	var other := _link_foe(main, 622)
	m.global_position.x += 760
	_resolve_hit(p, _swing(p, "flame_slash"))
	_check(_events.is_empty() and GearLinks.prompt(other).is_empty() and GearLinks.prompt(m).get("kind") == "flow", "LINK FLOW: a different enemy cannot redeem the opening")
	m.global_position.x -= 760
	p.skills.set_cooldown("searing_ground", 10, 6)
	p.skills.set_cooldown("flame_slash", 8, 5)
	_resolve_hit(p, _swing(p, "flame_slash"))
	_check(_events.size() == 1 and _events[0].begins_with("flow/") and is_equal_approx(p.skills.cooldown_left("searing_ground"), 4.0) and is_equal_approx(p.skills.cooldown_left("flame_slash"), 3.56), "LINK FLOW: refund a fifth on the opener alongside the closer's own 18% crowd refund")
	var frame := Engine.get_physics_frames()
	p.arts.clear_chain()
	var close := _swing(p)
	_check(p.arts.links.seed_for(close, VINE).is_empty() and p.arts.links._ready == frame + 240, "LINK FLOW: changing rooms cannot clear the shared cooldown")
	await _step(243)
	_check(not p.arts.links.seed_for(_swing(p), VINE).is_empty(), "LINK FLOW: available again after four seconds")
	await _drop(main)

func _test_link_reset() -> void:
	var main := await _link_room([VINE,LIFT])
	var p := _player(main)
	var m := _link_foe(main)
	_resolve_hit(p, _swing(p))
	await _step(16)
	_check(not GearLinks.prompt(m).is_empty(), "LINK RESET: mark live before swapping gear")
	p.inventory.unequip(ItemDB.item(LIFT).slot)
	p.inventory.equip_from(_ref_of(p.inventory, LIFT))
	_swing(p)
	await _step(15)
	_check(GearLinks.prompt(m).is_empty(), "LINK RESET: re-equipping cannot recover a stale mark or its next beat")
	await _step(219)
	_resolve_hit(p, _swing(p))
	await _step(16)
	_check(not GearLinks.prompt(m).is_empty(), "LINK RESET: the re-equipped pair can open new windows")
	await _step(180)
	_resolve_hit(p, _swing(p, "flame_slash"))
	_check(GearLinks.prompt(m).is_empty() and _events.is_empty(), "LINK RESET: a three-second window expires before the next skill")
	await _drop(main)

func _test_link_resources() -> void:
	var main := await _link_room([])
	var p := _player(main)
	var move := AttackDef.new()
	p.link_reward(move)
	_check(p.special == 10, "LINK JOB: warrior gains ten will")
	p.gain_special(100)
	p._check_bloodthirst()
	p._phase_left = 1
	p.link_reward(move)
	_check(p.is_bloodthirsty() and p.bloodthirst_left() == 1.5, "LINK JOB: extend bloodthirst")
	p._end_bloodthirst()
	var left := p.weakened_left()
	p.link_reward(move)
	_check(p.is_weakened() and is_equal_approx(p.weakened_left(),left - 0.8), "LINK JOB: recover from weakness")
	p.set_base_class("archer")
	p.link_reward(move)
	_check(p.special == 10, "LINK JOB: archer gains aim")
	p.gain_special(500)
	_check(p.link_reward(move).is_empty() and p.special == p.max_special, "LINK JOB: no fake reward at full aim")
	p.set_base_class("steamwright")
	p.special = 73
	p.link_reward(move)
	_check(p.special == 80 and p.link_reward(move).is_empty(), "LINK JOB: heat stops at pressure threshold")
	p.special = 94
	p.link_reward(move)
	_check(p.special == 84, "LINK JOB: vent excess heat safely")
	p.gain_special(100)
	p._check_overheat()
	p._overheat_left = 1
	p.link_reward(move)
	_check(p.is_overheated() and p.overheat_left() == 1.5, "LINK JOB: extend existing overheat")
	move.discharge = true
	_check(p.link_reward(move).is_empty() and p.overheat_left() == 1.5, "LINK JOB: respect deliberate discharge")
	p.set_base_class("sorceress")
	move.elements = [AttackDef.Element.ICE, AttackDef.Element.FIRE]
	p.link_reward(move)
	_check(p.sigil_count() == 1 and p.oldest_sigil() == AttackDef.Element.ICE, "LINK JOB: record only the first element")
	for i in 3:
		p.gain_sigil(0)
	p.mp = 0
	p.link_reward(move)
	_check(p.sigil_count() == 4 and p.oldest_sigil() == AttackDef.Element.ICE and p.mp == ceilf(p.max_mp * 0.05), "LINK JOB: at capacity restore mana without replacing sigils")
	await _drop(main)

func _test_link_preview() -> void:
	var lang := I18n.current()
	var dev := Game.dev_mode
	I18n.set_locale("zh_CN")
	Game.dev_mode = false
	var main := await _spawn()
	var game := _game(main)
	var shop: ShopUI = main.get_node("ShopUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var pane := shop._imprint
	var p := game.player
	var inv := p.inventory
	var town := game.place as PlaceMap
	town.jump_to(Vector2i.LEFT)
	p.global_position = _npc_of(town.current, "Blacksmith").global_position + Vector2(140,20)
	p.level = CharacterDB.max_level()
	var donor := ItemStack.new(ItemDB.item(LINE))
	inv.add_stack(donor)
	inv.extract_imprint(_ref_of(inv, LINE), donor)
	var bangle := ItemStack.new(ItemDB.item(VINE))
	inv.add_stack(bangle)
	items.show_item_tooltip(bangle.def,"","",bangle)
	var hint: Label = items._tt_extra.get_node_or_null("LinkHint")
	_check(hint != null and hint.text == GearLinkDB.suggest(bangle) and not hint.text.is_empty(), "LINK UI: a single trophy suggests a useful partner")
	for id: String in [LIFT,STRIDE]:
		inv.add(ItemDB.item(id))
		inv.equip_from(_ref_of(inv,id))
	items.show_item_tooltip(bangle.def,"","",bangle)
	var title: Label = items._tt_extra.get_node_or_null("LinkTitle")
	_check(title != null and title.text.contains(I18n.t("On equip")) and title.text.contains(GearLinkDB.title("rise")) and title.text.contains("+1"), "LINK UI: preview on an unequipped item counts additional options")
	items.hide_item_tooltip()
	await _step(5)
	game.open_shop("forge")
	await _step(5)
	await _mouse_click(shop.tab_button(ShopUI.Tab.IMPRINT).get_global_rect().get_center())
	await _step(8)
	var old := inv.to_save()
	_check(pane.next_link.is_visible_in_tree() and pane.link.text.contains(GearLinkDB.title("rise")) and pane.link.tooltip_text.contains(GearLinkDB.hint("rise")), "LINK UI: forge opens on the priority match with details")
	await _mouse_click(pane.next_link.get_global_rect().get_center())
	await _step(5)
	_check(pane.link.text.contains(GearLinkDB.title("flow")) and pane.next_link.text.begins_with("2/2"), "LINK UI: cycle through all active pairings")
	if pane.effects.has(LINE):
		await _mouse_click(pane.effects[LINE].get_global_rect().get_center())
		await _step(5)
	_check(pane.effect == LINE and not pane.next_link.visible and pane.link.text.contains(GearLinkDB.title("flow")) and inv.to_save() == old, "LINK UI: changing power updates the preview without touching the item")
	I18n.set_locale("en")
	await _step(8)
	_check(pane.link.text.contains("Reflow") and Rect2(0,0,1280,720).encloses(shop.window().get_global_rect()), "LINK UI: English layout fits the viewport")
	game.close_shop()
	await _drop(main)
	Game.dev_mode = dev
	I18n.set_locale(lang)
