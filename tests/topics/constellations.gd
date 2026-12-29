extends "res://tests/harness.gd"
## 星盘独立养成。检查通路、实际换装、存盘和正式入口，覆盖低级角色借点试配。

func _test_stars_table() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ConstellationDB.FILE))
	ConstellationDB.ensure_loaded()
	_check(ConstellationDB.errors.is_empty() and ConstellationDB.stars.size() == 35 and ConstellationDB.links.origin.size() == 6,"STARS: six complete paths")
	var ok := 0
	for job: String in raw.skills:
		var choices := ConstellationDB.skills(job)
		for id: String in choices:
			var skill := SkillDB.skill(id)
			var attack := SkillDB.attack(skill,1)
			var size := attack.segments.size()+1
			StarMotion.apply(attack,"echo",{})
			if skill.open_to(job) and choices.size() == 4 and attack.segments.size()+1 == (3 if size == 1 else 2*size):
				ok += 1
	_check(ok == 16 and ConstellationDB.skills("swordsman").is_empty(),"STARS: all sixteen real skills accept the transformation")
	var rejects := 0
	for i in 8:
		var broken := raw.duplicate(true)
		match i:
			0: broken.paths[2].nodes[0].id = "pulse"
			1: broken.paths[0].nodes[0].stats = {"invalid":1}
			2: broken.paths[1].nodes[3].convert.step = 0
			3: broken.skills.archer[1] = "thunder_strike"
			4: broken.paths[4].nodes[3].form = "echo"
			5: broken.paths[2].nodes[1].cost = 0.5
			6: broken.paths[0].nodes[0].mods = {"flat":50}
			7: broken.paths[1].nodes[3].convert.source.append("res_ice")
		if ConstellationDB._validate(broken) != "":
			rejects += 1
	_check(rejects == 8,"STARS: validate unique ids, stats, conversion sources, jobs, forms, costs and single effects")
	_check(ConstellationDB.budget(1) == 4 and ConstellationDB.budget(2) == 4 and ConstellationDB.budget(3) == 5 and ConstellationDB.next_level(4) == 5 and ConstellationDB.budget(99) == 17 and ConstellationDB.next_level(27) == 0,"STARS: independent grant curve and cap")

func _test_stars_routes() -> void:
	var b := StarBook.new()
	_check(b.path("echo") == ["pulse","spark","echo"] and b.left(1) == 4 and b.path("missing").is_empty(),"STARS: cheapest deterministic route")
	_check(b.light("echo",1) and b.left(1) == 0 and not b.light("echo",1) and not b.light("focus",1) and b.lit.size() == 3,"STARS: no duplicate charges or partial routes under budget")
	_check(b.assign("echo","spark_bolt","sorceress") and b.lost("pulse").size() == 3 and b.refund("pulse") and b.bindings.is_empty() and b.left(1) == 4,"STARS: disconnected crown and binding refunded")
	b.light("needle",1)
	_check(b.path("echo") == ["echo"] and b.light("echo",1) and not b.lit.has("spark"),"STARS: branch choice avoids default path")
	for id: String in ["glass","rain","shell"]:
		b.light(id,30)
	_check(b.lost("pulse") == ["pulse"] and b.refund("pulse") and b.left(30) == 11 and b.unlocked("echo"),"STARS: a connected bridge preserves the other side")
	_check(b.lost("glass").size() == 3 and b.refund("glass") and not b.unlocked("echo") and b.lit.size() == 2,"STARS: last bridge removed refunds only its dependents")

func _test_stars_choices() -> void:
	var b := StarBook.new()
	_check(not b.assign("echo","thunder_strike","sorceress"),"STARS: locked crown cannot bind")
	for id: String in ["echo","focus","bind"]:
		b.light(id,30)
	_check(not b.assign("echo","twin_fang","sorceress") and not b.assign("focus","fake","sorceress"),"STARS: reject foreign and missing skills")
	b.assign("echo","spark_bolt","sorceress")
	b.assign("focus","thunder_strike","sorceress")
	b.assign("bind","rune_lance","sorceress")
	_check(b.bindings.size() == 3 and b.form_for("rune_lance") == "bind","STARS: three independent bindings")
	b.assign("echo","thunder_strike","sorceress")
	_check(b.bindings.size() == 2 and not b.bindings.has("focus") and b.form_for("spark_bolt") == "" and b.form_for("thunder_strike") == "echo","STARS: moving a crown also releases the former skill")
	_check(b.assign("echo","","sorceress") and b.unlocked("echo") and b.form_for("thunder_strike") == "","STARS: free unbind retains passive path")
	b.set_class("archer")
	_check(b.bindings.is_empty() and b.unlocked("bind"),"STARS: class change clears only incompatible bindings")

func _test_stars_conversion() -> void:
	var b := StarBook.new()
	for id: String in ["prism","tempo","storm"]:
		b.light(id,30)
	var small := b.mods({"res_fire":2,"res_dark":2,"attack_speed":4,"el_light":3})
	_check(small == {"flat":0,"power":0,"afflict":0},"STARS: fractions never round up")
	var bonuses := {"res_ice":8,"res_fire":8,"res_light":2,"res_dark":2,"attack_speed":4,"cast_speed":6,"el_light":7,"el_ice":3,"el_fire":1,"el_dark":1}
	var before := bonuses.duplicate()
	_check(b.mods(bonuses) == {"flat":4,"power":4,"afflict":15} and before == bonuses,"STARS: sum each family and keep original stats")
	b.light("needle",30)
	b.light("arc",30)
	_check(b.mods({"res_fire":300,"attack_speed":500,"el_ice":200}) == {"flat":21,"power":16,"afflict":75},"STARS: capped conversions stack with flat support")
	_check(b.mods({"res_fire":-20,"attack_speed":-10,"el_light":-5}) == {"flat":5,"power":0,"afflict":20},"STARS: negative totals never penalize the skill")

func _test_stars_repair() -> void:
	var raw := _sample_save()
	raw.version = 8
	raw.player["class"] = "sorceress"
	raw.player["stars"] = {"lit":["pulse"],"bindings":{}}
	var clean := SaveDB.sanitize(raw)
	_check(clean.version == SaveDB.VERSION and not clean.player.has("stars") and clean.cleared == raw.cleared,"STARS: old saves start unspent without fabricated allocations")
	var errors := PackedStringArray()
	var nodes := {"lit":["echo","needle","glass","rain","shell"],"bindings":{"echo":"thunder_strike"}}
	var safe := StarBook.sanitize(nodes,5,"sorceress",errors)
	_check(errors.is_empty() and safe.lit.size() == 5 and safe.bindings == nodes.bindings and not safe.lit.has("pulse"),"STARS: reversed order and refund bridge survive validation")
	var bad := {"lit":["pulse","pulse","ghost","echo","spark","shell","iron"],"bindings":{"echo":"twin_fang","bind":"thunder_strike"}}
	var fixed := StarBook.sanitize(bad,1,"sorceress",errors)
	_check(not errors.is_empty() and fixed.bindings.is_empty() and not fixed.lit.has("ghost") and not fixed.lit.has("echo") and fixed.lit.size() == 4,"STARS: damaged budget, invalid bindings and unknown ids repaired")
	errors.clear()
	_check(StarBook.sanitize({"lit":["bind"],"bindings":{}},30,"sorceress",errors).is_empty() and not errors.is_empty(),"STARS: orphan cannot supply its own path")
	errors.clear()
	_check(StarBook.sanitize(false,5,"sorceress",errors).is_empty() and not errors.is_empty(),"STARS: malformed save resets safely")
	raw.version = 9
	raw.player.stars = nodes
	clean = SaveDB.sanitize(raw)
	_check(clean.player.get("stars",{}) == safe,"STARS: current save uses validated graph")
	SaveDB.sanitize(_sample_save())

func _mage() -> Node2D:
	var old := Game.new_class
	Game.new_class = "sorceress"
	var main := await _spawn()
	Game.new_class = old
	return main

func _test_stars_equipment() -> void:
	var main := await _mage()
	var g := _game(main)
	var p := g.player
	p.level = 30
	var base := p.strength
	var resist: float = p.element_resist.ice
	for id: String in ["echo","needle","prism","iron"]:
		p.stars.light(id,p.level)
	p.stars.assign("echo","thunder_strike",p.class_id)
	_check(p.strength == base+7 and p.element_resist.ice == resist+8 and p.stars.mods(p.stat_bonuses).flat == 8,"STARS: attribute and resistance enter the character totals")
	var def := SkillDB.skill("thunder_strike")
	var preview := StarText.preview(p,def,"echo",p.stars.mods(p.stat_bonuses))
	_check(preview.ends_with("76% × 3") and not p.skills.is_learned(def.id),"STARS: preview uses level one without granting the spell")
	_wear(p,"tempered_chain")
	_check(p.element_resist.ice == resist+23 and p.stars.mods(p.stat_bonuses).flat == 11 and StarText.preview(p,def,"echo",p.stars.mods(p.stat_bonuses)).ends_with("79% × 3"),"STARS: armor resistance supplies additional power on each hit")
	p.inventory.unequip("top")
	_check(p.stars.mods(p.stat_bonuses).flat == 8 and p.element_resist.ice == resist+8,"STARS: unequipping immediately reverses the conversion")
	_wear(p,"tempered_chain")
	g.enter_training()
	var hall := g.place as TrainingGround
	hall.lend_skills()
	p.skills.set_slot(0,def.id)
	await _step(3)
	_check(p.try_cast(0) and p._segments.size() == 3 and p._segments.all(func(hit: AttackDef) -> bool: return hit.damage == 79),"STARS: real equipped cast matches preview on every segment")
	g.enter_town()
	await _step(4)
	p.stars.reset()
	_check(p.strength == base and p.element_resist.ice == resist+15 and p.stars.mods(p.stat_bonuses).is_empty(),"STARS: reset restores base and keeps equipment")
	await _drop(main)

func _test_stars_slot() -> void:
	var main := await _mage()
	var g := _game(main)
	var p := g.player
	var before := p.skills.to_save()
	var wallet := p.inventory.gold
	p.stars.light("echo",p.level)
	p.stars.assign("echo","thunder_strike",p.class_id)
	var current := p.stars.to_save()
	_check(g._save_dirty and p.skills.to_save() == before and p.inventory.gold == wallet,"STARS: saved independently of SP and currency")
	await _step(4)
	_check(SaveDB.read().player.get("stars",{}) == current,"STARS: automatically saved to current slot")
	await _drop(main)
	main = await _spawn_saved()
	p = _game(main).player
	_check(SaveDB.errors.is_empty() and p.stars.to_save() == current and p.stars.left(p.level) == 0 and p.stars.form_for("thunder_strike") == "echo","STARS: real reload keeps preset and spend")
	p.level = 30
	p.stars.light("prism",p.level)
	p.level = 1
	_check(p.stars.left(p.level) >= 0 and not p.stars.lit.has("prism"),"STARS: level correction revalidates allocations")
	await _drop(main)
	main = await _mage()
	_check(_game(main).player.stars.lit.is_empty() and not _game(main).progress().player.has("stars"),"STARS: fresh slot has no inherited stars")
	await _drop(main)

func _test_stars_training() -> void:
	var main := await _mage()
	var g := _game(main)
	var p := g.player
	p.stars.light("iron",p.level)
	var starting := p.strength
	var before := p.stars.to_save()
	g.enter_training()
	await _step(3)
	_check(p.stars.loan and p.stars.left(p.level) == 16,"STARS: trial borrows to cap without gifting levels")
	p.stars.reset()
	p.stars.light("echo",p.level)
	p.stars.light("focus",p.level)
	p.stars.assign("echo","thunder_strike",p.class_id)
	_check(p.stars.left(p.level) == 9 and not p.to_save().has("stars") and g.progress().player.get("stars",{}) == before,"STARS: loan isolated from original progress")
	(g.place as TrainingGround).restart()
	_check(p.stars.left(p.level) == 9 and g.save_game() and SaveDB.read().player.get("stars",{}) == before,"STARS: restart keeps trial and never saves it")
	g.enter_town()
	await _step(3)
	_check(not p.stars.loan and p.stars.left(p.level) == 3 and p.stars.to_save() == before and p.strength == starting,"STARS: leaving returns original graph and attributes")
	await _drop(main)

func _click_star(b: Control) -> void:
	await _mouse_click(b.get_global_rect().get_center())
	await _step(3)

func _test_stars_panel() -> void:
	var dev := Game.dev_mode
	var old := I18n.current()
	Game.dev_mode = false
	I18n.set_locale("zh_CN")
	var main := await _mage()
	var g := _game(main)
	var p := g.player
	var ui: CanvasLayer = main.get_node("SkillUI")
	var panel: ConstellationUI = ui._atlas
	await _press("toggle_skills")
	await _step(5)
	await _click_star(ui._sky)
	_check(panel.visible and get_tree().paused and panel._tiles.size() == 4 and panel._preview.ends_with("68% × 3"),"STARS: real skill window opens a paused spell preview")
	await _click_star(panel._action)
	_check(p.stars.form_for("thunder_strike") == "echo" and p.stars.left(1) == 0 and not p.skills.is_learned("thunder_strike"),"STARS: clicking an unlearned spell creates only a preset")
	await _mouse_click(panel.chart.global_position+panel.chart.point("focus"))
	_check(panel.selected == "focus" and panel._action.disabled and panel._preview.ends_with("270%"),"STARS: mouse selects a different crown without spending missing points")
	await _press("switch_language")
	_check(panel._close.text == "Back to skills" and panel.visible,"STARS: modal language switch updates the same selection")
	await _mouse_click(panel.chart.global_position+panel.chart.point("echo"))
	await _click_star(panel._tiles[1])
	await _click_star(panel._action)
	_check(p.stars.form_for("spark_bolt") == "echo" and p.stars.form_for("thunder_strike") == "","STARS: swap a skill without destroying the route")
	await _click_star(panel._reset)
	await _press("ui_cancel")
	_check(panel.visible and not panel._confirm and p.stars.left(1) == 0,"STARS: cancel reset preserves graph")
	await _click_star(panel._reset)
	await _click_star(panel._reset)
	_check(p.stars.left(1) == 4 and p.stars.bindings.is_empty(),"STARS: reset requires a second click")
	await _press("ui_cancel")
	_check(not panel.visible and not get_tree().paused and ui.is_open(),"STARS: back returns to skills and resumes simulation")
	await _drop(main)
	I18n.set_locale(old)
	Game.dev_mode = dev

func _test_stars_places() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _mage()
	var g := _game(main)
	var ui: CanvasLayer = main.get_node("SkillUI")
	var panel: ConstellationUI = ui._atlas
	g.enter_training()
	var hall := g.place as TrainingGround
	var room := hall.room.get_instance_id()
	await _press("toggle_skills")
	await _step(5)
	await _click_star(ui._sky)
	await _click_star(panel._close)
	_check(hall.room.get_instance_id() == room,"STARS: browsing a trial preserves its report")
	await _click_star(ui._sky)
	await _click_star(panel._action)
	await _click_star(panel._close)
	_check(hall.room.get_instance_id() != room and g.player.stars.left(1) == 13,"STARS: applying an edit begins a new trial round")
	await _press("toggle_skills")
	g.enter_town()
	await _step(4)
	g.enter_dungeon(WorldDB.dungeon("forest_trail"),DungeonLayout.from_cells(SINGLE,START,START))
	await _step(5)
	await _press("toggle_skills")
	await _step(5)
	await _click_star(ui._sky)
	_check(g.place is Dungeon and ui.is_open() and not panel.visible and not get_tree().paused and g.player.stars.left(1) == 4,"STARS: dungeon blocks respec and pause")
	await _drop(main)
	Game.dev_mode = dev
