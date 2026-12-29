extends "res://tests/harness.gd"
## 珠宝收集、星路转化、改写的实战值、存档与界面。通关与世界地图见 jewel_rewards.gd。

func _mage() -> Node2D:
	var old := Game.new_class
	Game.new_class = "sorceress"
	var main := await _spawn()
	Game.new_class = old
	return main

func _wear_on(book: StarBook, id: String, root: String, count := 10) -> bool:
	book.jewels.earn(id,count)
	return book.jewels.set_stone(root,id,book.lit)

func _test_gem_table() -> void:
	var b := StarBook.new()
	var rules := JewelDB.settings
	_check(JewelDB.errors.is_empty() and JewelDB.validate(rules) == "" and JewelDB.catalog.size() == 14,"GEM: load all unique entries")
	_check(rules.tiers == [1.0,4.0,10.0] and rules.price == 3 and rules.sockets == 2,"GEM: collection thresholds, exchange price and cap")
	var changed := rules.duplicate(true)
	changed.jewels.back().stages[0] = changed.jewels.front().stages[0]
	_check(JewelDB.validate(changed) != "","GEM: no two jewels on one boss")
	changed = rules.duplicate(true)
	changed.tiers[2] = 4
	_check(JewelDB.validate(changed) != "","GEM: increasing rank thresholds")
	changed = rules.duplicate(true)
	changed.jewels[4].edits.beats[2] = 40
	_check(JewelDB.validate(changed) != "","GEM: bounded hit count")
	changed = rules.duplicate(true)
	changed.jewels[5].from.append("el_light")
	_check(JewelDB.validate(changed) != "","GEM: no feedback through the source stat")
	changed = rules.duplicate(true)
	changed.jewels.back().step = 0
	_check(JewelDB.validate(changed) != "","GEM: no division by zero")
	changed = rules.duplicate(true)
	changed.jewels[0].gain[1] = 0.1
	_check(JewelDB.validate(changed) != "","GEM: integer increments only")
	_check(JewelDB.source("unknown") == "" and JewelDB.amount(-1) == 0 and JewelDB.amount(4) == 0,"GEM: no accidental fallback")
	var reachable := 0
	var targets := {}
	for j: Dictionary in rules.jewels:
		if j.has("target"):
			var root := JewelDB.socket_of(j.target)
			b.reset()
			b.light(root,30)
			b.light(j.target,30)
			if _wear_on(b,j.id,root) and not b.jewels.edits(j.target,b.lit).is_empty():
				targets[j.target] = true
		else:
			for path: Dictionary in ConstellationDB.data.paths:
				b.reset()
				for node: Dictionary in path.nodes:
					b.light(node.id,30)
				if JewelCase.scale(path.nodes[0].id,j,b.lit) > 0:
					reachable += 1
					break
	_check(targets.size() == 8 and reachable == 6,"GEM: all rules and conversions reachable within the point budget")

func _test_gem_polish() -> void:
	var c := JewelCase.new()
	_check(c.earn("lost",3).is_empty() and c.earn("dew",-1).is_empty() and c.to_save().is_empty(),"GEM: reject invalid awards")
	c.earn("dew",3)
	_check(c.rank("dew") == 1 and not c.polish("dew") and c.count("dew") == 3,"GEM: insufficient dust never advances")
	c.earn("ruby",12)
	_check(c.dust == 2 and not c.polish("dew"),"GEM: need three full dust")
	c.earn("ruby",1)
	_check(not c.polish("ruby") and not c.polish("chime") and c.dust == 3,"GEM: cannot buy missing jewels or overpay")
	_check(c.polish("dew") and c.dust == 0 and c.rank("dew") == 2 and c.count("dew") == 4,"GEM: one paid point crosses the second threshold")
	var receipt := c.earn("dew",9)
	_check(c.rank("dew") == 3 and c.count("dew") == 10 and receipt.get("before") == 2 and receipt.get("dust") == 3,"GEM: cap and credit only excess")
	c.dust = JewelCase.DUST_CAP-1
	_check(c.earn("ruby",4).get("dust") == 1 and c.dust == JewelCase.DUST_CAP,"GEM: receipt credits only usable stardust")

func _test_gem_sockets() -> void:
	var b := StarBook.new()
	var c := b.jewels
	b.light("echo",30)
	b.light("shell",30)
	b.light("iron",30)
	_check(not c.set_stone("pulse","chime",b.lit),"GEM: must own a jewel")
	c.earn("chime",1)
	_check(not c.set_stone("knot","chime",b.lit) and not c.set_stone("spark","chime",b.lit),"GEM: no dark or non-root sockets")
	_check(c.set_stone("pulse","chime",b.lit) and not c.set_stone("pulse","chime",b.lit),"GEM: equip once")
	_check(c.bonus(b.lit) == {"el_light":6} and b.stats().el_light == 14 and b.mods({}).get("echo",{}).get("echo") == 26,"GEM: one bonus per local lit star including the form")
	b.light("needle",30)
	_check(c.bonus(b.lit) == {"el_light":8},"GEM: adjacent star immediately scales the bonus")
	_check(_wear_on(b,"dew","shell") and not _wear_on(b,"ruby","iron"),"GEM: two sockets per character")
	_check(c.set_stone("iron","chime",b.lit) and c.sockets == {"iron":"chime","shell":"dew"} and not b.mods({}).has("echo"),"GEM: move while full, lose off-path resonance")
	_check(c.set_stone("iron","ruby",b.lit) and c.count("chime") == 1 and c.bonus(b.lit) == {"str":4,"hp":20},"GEM: replace for free, keep displaced stone")
	_check(c.set_stone("shell","",b.lit) and c.sockets == {"iron":"ruby"},"GEM: remove only the chosen jewel")
	b.refund("iron")
	_check(c.sockets.is_empty() and c.count("ruby") == 10,"GEM: losing the root returns its jewel")
	c.set_stone("pulse","chime",b.lit)
	b.refund("echo")
	_check(not b.mods({}).has("echo") and c.sockets.has("pulse"),"GEM: resonance requires lit target")
	b.reset()
	_check(c.sockets.is_empty() and c.progress.size() == 3 and not b.to_save().is_empty(),"GEM: refund all leaves the collection intact")

func _test_gem_convert() -> void:
	var b := StarBook.new()
	for row: Array in [["amber","shell",24],["blizzard","mist",6],["gale","wind",6],["abyss","iron",8],["sand","shell",6],["starfall","shell",6]]:
		b.reset()
		for node: Dictionary in ConstellationDB.data.paths[ConstellationDB.stars[row[1]].sector].nodes:
			b.light(node.id,30)
		var base := b.stats()
		var key: String = JewelDB.catalog[row[0]].stat
		base[key] = int(base.get(key,0))+row[2]
		_check(_wear_on(b,row[0],row[1]) and b.stats() == base,"GEM: keep source and floor summed units on "+row[0])
	b.reset()
	b.light("shell",30)
	b.light("knot",30)
	_wear_on(b,"dew","knot")
	_wear_on(b,"starfall","shell")
	b.light("bind",30)
	_check(b.stats().get("hp") == 60 and not b.stats().has("attack_speed"),"GEM: other path and jewel-granted HP cannot feed a conversion")
	var main := await _mage()
	var p := _game(main).player
	p.level = 30
	p.stars.light("rain",30)
	_wear_on(p.stars,"amber","shell")
	_wear(p,"tempered_chain")
	_check(p.stat_bonuses.get("el_light") == 12 and p.element_resist.ice >= 23,"GEM: equipment resists still work but do not feed the local conversion")
	await _drop(main)

func _test_gem_strikes() -> void:
	var b := StarBook.new()
	b.light("echo",30)
	_wear_on(b,"chime","pulse")
	var spell := SkillDB.skill("thunder_strike")
	var move := SkillDB.attack(spell,1)
	StarMotion.apply(move,"echo",b.mods({}))
	var hits: Array = [move]+move.segments
	_check(hits.size() == 4 and hits.all(func(a: AttackDef) -> bool: return a.damage == 56),"GEM: four 28 percent hits")
	_check(hits.size() == 4 and hits[3].knockback == 329 and hits[2].knockback == 0 and hits[3].active_to <= move.duration,"GEM: only final strike pushes and fits original duration")
	var salvo := SkillDB.attack(SkillDB.skill("rivet_salvo"),1)
	var base := salvo.damage
	StarMotion.apply(salvo,"echo",b.mods({}))
	_check(salvo.segments.size() == 8 and salvo.damage == roundi(base*0.36) and salvo.segments[7].debuff.get("name") == "Hot Rivet","GEM: multi-hit triple split, preserved finisher")
	b.reset()
	b.light("focus",30)
	_wear_on(b,"gloom","iron")
	move = SkillDB.attack(spell,1)
	var start := move.active_from
	StarMotion.apply(move,"focus",b.mods({}))
	_check(move.damage == 300 and move.active_from == start and move.segments.is_empty(),"GEM: full focus forgoes extra windup")
	b.reset()
	b.light("bind",30)
	_wear_on(b,"rime","knot")
	move = SkillDB.attack(spell,1)
	StarMotion.apply(move,"bind",b.mods({}))
	_check(move.damage == 110 and move.ailment.get("kind") == "root" and move.ailment.get("time") == 1.9,"GEM: frost swaps damage for longer control")
	move = SkillDB.attack(spell,1)
	StarMotion.apply(move,"echo",b.mods({}))
	_check(move.damage == 68 and move.segments.size() == 2,"GEM: no global changes to other forms")

func _test_gem_cast() -> void:
	var main := await _mage()
	var g := _game(main)
	var p := g.player
	p.level = 30
	for id: String in ["echo","needle","prism"]:
		p.stars.light(id,p.level)
	var spell := SkillDB.skill("thunder_strike")
	p.stars.assign("echo",spell.id,p.class_id)
	_wear_on(p.stars,"chime","pulse")
	_wear(p,"tempered_chain")
	var plan := p.stars.mods(p.stat_bonuses)
	_check(plan.flat == 11 and StarText.preview(p,spell,"echo",plan).ends_with("67% × 4"),"GEM: gear and support apply after 28 percent scaling")
	g.enter_training()
	(g.place as TrainingGround).lend_skills()
	p.skills.set_slot(0,spell.id)
	await _step(3)
	_check(p.try_cast(0) and p._segments.size() == 4 and p._segments.all(func(a: AttackDef) -> bool: return a.damage == 67),"GEM: live attack matches the equipped preview")
	_check(p.sigil_count() == 1 and p.skills.cooldown_left(spell.id) > 0,"GEM: one resource trigger per cast")
	await _drop(main)

func _test_gem_special() -> void:
	var main := await _mage()
	var p := _game(main).player
	p.level = 30
	var b := p.stars
	var spell := SkillDB.skill("thunder_strike")
	b.light("echo",30)
	b.light("blood",30)
	b.assign("echo",spell.id,p.class_id)
	_wear_on(b,"ruby","pulse",1)
	_check(p.hp_cost(spell) == 7 and p.mp_cost(spell) == 0,"GEM: blood cost uses first rank")
	b.jewels.earn("ruby",3)
	_check(p.hp_cost(spell) == 5,"GEM: equipped rule updates at second rank")
	b.jewels.earn("ruby",6)
	_check(p.hp_cost(spell) == 3,"GEM: final blood price")
	b.reset()
	b.light("ward",30)
	p.hp = p.max_hp
	p.recover(100)
	var physical := CharacterDB.Shield.PHYSICAL
	var magic := CharacterDB.Shield.MAGIC
	_check(p.has_shield(physical) and _wear_on(b,"dew","shell") and not p.has_shield(physical),"GEM: changing shield kind drops the previous overflow")
	p.hp = p.max_hp
	var amount := floori(p.max_hp*0.18)
	_check(p.recover(99999).get("ward") == amount and p.shields.get(magic,{}).get("amount") == amount and not p.has_shield(physical),"GEM: shield now protects against magic up to 18 percent")
	b.jewels.set_stone("shell","",b.lit)
	_check(not p.has_shield(magic) and b.rule("ward").cap == 12,"GEM: removing jewel trims magic ward")
	b.reset()
	b.light("relay",30)
	_wear_on(b,"briar","knot")
	_check(b.rule("relay").targets == 5 and b.rule("relay").time_ms == 600 and b.rule("relay").radius == 360,"GEM: wider but shorter control")
	b.light("wound",30)
	_wear_on(b,"flare","iron")
	_check(b.rule("wound").seconds == 1 and b.rule("wound").percent == 165 and AilmentDB.tick_count(1.0) > 0,"GEM: short bleed still ticks")
	b.reset()
	b.light("drift",30)
	_wear_on(b,"aero","wind")
	var field := SkillDB.attack(SkillDB.skill("void_rift"),1)
	var period := field.interval
	var duration := field.field_time
	StarMotion.drift(field,b.rule("drift"))
	_check(field.follow and field.damage == 32 and is_equal_approx(field.interval,period*0.75) and field.field_time == duration,"GEM: faster field pulses rather than extra lifetime")
	await _drop(main)

func _test_gem_save() -> void:
	var raw := _sample_save()
	raw.version = 9
	raw.player["class"] = "sorceress"
	raw.player["stars"] = {"lit":["pulse"],"bindings":{},"jewels":{"progress":{"chime":4},"dust":6,"sockets":{"pulse":"chime"}}}
	var clean := SaveDB.sanitize(raw.duplicate(true))
	_check(clean.version == SaveDB.VERSION and clean.player.get("stars") == {"lit":["pulse"],"bindings":{}},"GEM: v9 migration retains stars without fabricated jewels")
	raw.version = 10
	clean = SaveDB.sanitize(raw)
	_check(clean.player.get("stars") == raw.player.stars,"GEM: v10 round trip retains socket ownership and dust")
	var errors := PackedStringArray()
	var data := {"lit":["pulse","iron","shell","knot"],"bindings":{},"jewels":{"progress":{"dew":10,"ruby":1,"chime":4,"ghost":1,"rime":3.5,"flare":11},"dust":-5,"sockets":{"pulse":"chime","iron":"chime","shell":"dew","knot":"ruby","wind":"fake"}}}
	var safe := StarBook.sanitize(data,30,"sorceress",errors)
	_check(not errors.is_empty() and safe.get("jewels",{}).get("progress") == {"dew":10,"ruby":1,"chime":4} and safe.jewels.dust == 0,"GEM: keep valid counts only")
	_check(safe.jewels.sockets == {"pulse":"chime","shell":"dew"},"GEM: reject duplicate, excess and disconnected sockets")
	var main := await _mage()
	var p := _game(main).player
	p.stars.light("echo",1)
	p.stars.assign("echo","thunder_strike",p.class_id)
	_wear_on(p.stars,"chime","pulse",16)
	await _step(5)
	var expected := p.stars.to_save()
	_check(SaveDB.read().player.get("stars") == expected,"GEM: socket-only changes trigger autosave")
	await _drop(main)
	main = await _spawn_saved()
	p = _game(main).player
	_check(SaveDB.errors.is_empty() and p.stars.to_save() == expected and p.stars.mods({}).get("echo",{}).get("beats") == 4,"GEM: real reload restores live resonance")
	p.stars.reset()
	await _step(4)
	_check(SaveDB.read().player.get("stars",{}).get("jewels") == {"progress":{"chime":10},"dust":6,"sockets":{}},"GEM: empty star chart still saves all progress")
	await _drop(main)
	main = await _mage()
	_check(_game(main).player.stars.jewels.to_save().is_empty(),"GEM: no inheritance across characters")
	await _drop(main)

func _test_gem_loan() -> void:
	var main := await _mage()
	var g := _game(main)
	var p := g.player
	var b := p.stars
	b.light("iron",1)
	_wear_on(b,"ruby","iron",1)
	b.jewels.earn("dew",15)
	var before := b.to_save()
	var power := p.strength
	g.enter_training()
	await _step(4)
	_check(b.loan and b.jewels.rank("ruby") == 3 and b.jewels.rank("chime") == 3 and p.strength == power+2,"GEM: borrowed ranks immediately affect the equipped stone")
	_check(not b.jewels.polish("ruby") and b.jewels.earn("chime",1).is_empty() and b.to_save() == before,"GEM: no crafting or rewards on loan")
	b.light("echo",1)
	_check(b.jewels.set_stone("pulse","chime",b.lit) and b.mods({}).has("echo"),"GEM: try undiscovered jewels")
	(g.place as TrainingGround).restart()
	_check(b.jewels.sockets.size() == 2 and g.save_game() and SaveDB.read().player.get("stars") == before,"GEM: no borrowed sockets in persistent saves")
	g.enter_town()
	await _step(4)
	_check(not b.loan and b.jewels.rank("chime") == 0 and b.to_save() == before and p.strength == power,"GEM: return original gear stats and rank on exit")
	await _drop(main)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(3)

func _test_gem_panel() -> void:
	var dev := Game.dev_mode
	var lang := I18n.current()
	Game.dev_mode = false
	I18n.set_locale("zh_CN")
	var main := await _mage()
	var p := _game(main).player
	var ui: CanvasLayer = main.get_node("SkillUI")
	var atlas: ConstellationUI = ui._atlas
	var box := atlas._gems
	var gems := p.stars.jewels
	await _press("toggle_skills")
	await _step(5)
	await _click(ui._sky)
	await _click(atlas._chest)
	_check(box.is_visible_in_tree() and box.id == "dew" and box._action.disabled and not atlas._action.visible and box._source.size() == 4,"GEM: empty case previews four real bosses without spending")
	await _mouse_click(box.global_position+Vector2(68,378))
	_check(box.root == "shell" and atlas.chart.socket_root == "shell" and p.stars.lit.is_empty(),"GEM: resonance hint jumps to the related path without spending")
	gems.earn("chime",9)
	gems.earn("dew",13)
	await _mouse_click(box.global_position+JewelPanel.cell(4).get_center())
	await _mouse_click(atlas.chart.global_position+atlas.chart.point("echo"))
	_check(box.id == "chime" and box.root == "pulse" and not box._action.disabled and box._cost == 1 and box._effect.contains("27%"),"GEM: preview reroutes on crown click")
	await _click(box._action)
	_check(gems.sockets.get("pulse") == "chime" and p.stars.left(1) == 3 and atlas._dirty,"GEM: paid socket activates only its root")
	await _click(box._polish)
	_check(box._ask and gems.dust == 3 and gems.rank("chime") == 2,"GEM: confirmation before spending dust")
	await _click(box._polish)
	_check(gems.dust == 0 and gems.rank("chime") == 3 and box._polish.disabled and box._effect.contains("28%"),"GEM: paid rank refreshes the panel")
	await _press("switch_language")
	_check(box.visible and atlas._chest.text == "Back to stars" and box._action.text == "Unsocket" and box._source.size() == 4,"GEM: retranslate without losing selection")
	await _press("ui_cancel")
	_check(not box.visible and atlas.visible and atlas._preview.ends_with("56% × 4") and atlas._explain.text.contains("4 strikes"),"GEM: pending resonance appears in projected attack and explanation")
	await _click(atlas._action)
	_check(p.stars.form_for("thunder_strike") == "echo" and atlas._preview.ends_with("56% × 4"),"GEM: projected values match the activated crown")
	await _click(atlas._chest)
	await _click(box._action)
	await _click(atlas._chest)
	_check(gems.sockets.is_empty() and atlas._preview.ends_with("68% × 3") and p.stars.left(1) == 0,"GEM: removing for free restores basic strikes without refunding stars")
	await _click(atlas._close)
	await _drop(main)
	Game.dev_mode = dev
	I18n.set_locale(lang)
