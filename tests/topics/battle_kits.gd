extends "res://tests/harness.gd"
## 同一角色先登记出城装备，再改变技能、符文、星盘和珠宝。每组都独立建号。
func _town() -> Node2D:
	var job := Game.new_class
	Game.new_class = "sorceress"
	var main := await _spawn()
	Game.new_class = job
	var p := _game(main).player
	p.level = 30
	p.skills.sp_total = 80
	return main

func _lightning(p: Player) -> void:
	p.skills.grant("thunder_strike")
	p.skills.set_slot(0,"thunder_strike")
	p.skills.inscribe("thunder_strike","spectrum")
	p.skills.toggle_lock("thunder_strike")
	p.stars.light("echo",30)
	p.stars.assign("echo","thunder_strike",p.class_id)
	p.stars.light("wind",30)
	var c := p.stars.jewels
	c.earn("chime",10)
	c.earn("gale",10)
	c.set_stone("pulse","chime",p.stars.lit)
	c.set_stone("wind","gale",p.stars.lit)
	p.inventory.unequip("weapon")

func _test_kits_slots() -> void:
	var main := await _town()
	var g := _game(main)
	var p := g.player
	var b := p.kits
	_check(b.COUNT == 6 and b.to_save().is_empty() and not p.to_save().has("kits"),"KITS: each new character starts with six unused slots and no extra save fields")
	_check(not b.record(g,-1) and not b.record(g,6) and not b.rename(g,0,"A") and not b.erase(g,0) and b.preview(g,0).reason == "empty","KITS: reject invalid indices and edits on blank slots")
	_check(not BattleKits.new().record(g,0) and not b.apply(g,0),"KITS: detached books cannot act on this game")
	_check(b.record(g,5,"  AB\nCD\t12345678901234  ") and b.entry(5).name == "ABCD1234567890" and b.matches(p,5),"KITS: normalize controls and cap user labels at fourteen characters")
	var first := b.to_save()
	first["6"].gear.clear()
	_check(not b.entry(5).gear.is_empty() and not b.record(g,5,"A") and not b.apply(g,5),"KITS: exported snapshots are independent and implicit overwrites and redundant changes fail")
	_check(b.rename(g,5,"   练习  ") and b.entry(5).name == "练习" and b.matches(p,5),"KITS: rename changes only the label")
	_lightning(p)
	_check(not b.matches(p,5) and b.record(g,5,"B",true) and b.matches(p,5) and b.to_save().size() == 1,"KITS: explicit overwrite captures the new setup in the same slot")
	var before := KitDiff.current(p)
	_check(b.erase(g,5) and b.to_save().is_empty() and KitDiff.current(p) == before,"KITS: deleting the active setup leaves all items and choices alone")
	await _drop(main)

func _test_kits_switch() -> void:
	var main := await _town()
	var g := _game(main)
	var p := g.player
	var k := p.kits
	var sword: ItemStack = p.inventory.equipped.weapon
	k.record(g,0)
	_lightning(p)
	_check(k.record(g,1) and k.matches(p,1) and p.stars.bond().get("tier") == 2,"KITS: record a second setup with a rune and a two-jewel bond")
	var saved := k.to_save()
	sword.plus = 6
	sword.durability -= 1
	p.inventory.add_gold(159)
	p.skills.resets = 3
	p.skills.set_cooldown("thunder_strike",9,6)
	p.stars.jewels.dust = 54
	var purse := p.inventory.gold
	var durability := sword.durability
	var notifications := []
	var observe := func() -> void: notifications.append(k.matches(p,0))
	for signal_ref: Signal in [p.inventory.changed,p.skills.changed,p.stars.changed,k.changed]:
		signal_ref.connect(observe)
	var before := p.to_save()
	var plan := k.preview(g,0)
	_check(plan.ok and p.to_save() == before and notifications.is_empty(),"KITS: a preview neither moves gear nor notifies observers")
	_check(k.apply(g,0) and notifications == [true,true,true,true],"KITS: every observer sees the whole finished setup exactly once")
	_check(p.inventory.equipped.get("weapon") == sword and sword.plus == 6 and sword.durability == durability and p.inventory.gold == purse,"KITS: keep recent upgrades, wear, physical item and gold")
	_check(p.stars.lit.is_empty() and p.stars.jewels.sockets.is_empty() and p.stars.jewels.dust == 54 and p.stars.jewels.count("gale") == 10,"KITS: unsocketing retains the current collection and dust")
	_check(p.skills.rank("thunder_strike") == 0 and p.skills.sp_total == 80 and p.skills.resets == 3 and is_equal_approx(p.skills.cooldown_left("thunder_strike"),6.0),"KITS: preserve the current SP budget, reset count and live cooldown")
	_check(k.apply(g,1) and p.skills.slot_skill(0) == "thunder_strike" and p.skills.rune_for("thunder_strike") == "spectrum" and p.skills.is_locked("thunder_strike"),"KITS: restore skill choices, rune and command lock together")
	_check(p.stars.form_for("thunder_strike") == "echo" and p.stars.bond().get("tier") == 2 and k.to_save() == saved,"KITS: the restored form and bond are live without rewriting either loadout")
	for signal_ref: Signal in [p.inventory.changed,p.skills.changed,p.stars.changed,k.changed]:
		signal_ref.disconnect(observe)
	await _drop(main)

func _test_kits_atomic() -> void:
	var main := await _town()
	var g := _game(main)
	var p := g.player
	var k := p.kits
	var sword: ItemStack = p.inventory.equipped.weapon
	k.record(g,0)
	_lightning(p)
	k.record(g,1)
	_check(k.preview(g,0).ok,"KITS: a saved weapon is initially available")
	var bag: Array = p.inventory.bag.equipment
	var index := bag.find(sword)
	bag[index] = ItemStack.new(sword.def)
	var state := p.to_save()
	_check(not k.apply(g,0) and k.preview(g,0).reason == "missing" and k.preview(g,0).item == sword.def.id and p.to_save() == state,"KITS: click rechecks a stale preview, a same-name replacement cannot satisfy it")
	bag[index] = sword
	_check(k.apply(g,0),"KITS: getting the original back repairs the same plan")
	p.stars.jewels.progress.erase("gale")
	state = p.to_save()
	_check(k.preview(g,1).reason == "jewel" and not k.apply(g,1) and p.to_save() == state,"KITS: a missing jewel prevents even an otherwise safe equipment swap")
	p.skills.sp_total = 0
	state = p.to_save()
	_check(k.preview(g,1).reason == "sp" and not k.apply(g,1) and p.to_save() == state,"KITS: no partial change if SP runs out")
	p.skills.sp_total = 80
	g.transitioning = true
	_check(not k.record(g,2) and not k.rename(g,1,"A") and not k.erase(g,0) and not k.apply(g,0),"KITS: reject edits during travel")
	g.transitioning = false
	await g.enter_dungeon(_test_dungeon_def(),DungeonLayout.from_cells(SINGLE,START,START))
	await _step(2)
	_check(k.preview(g,0).reason == "place" and not k.apply(g,1) and not k.erase(g,1) and not k.record(g,2),"KITS: dungeon rooms cannot change loadouts")
	await _drop(main)

func _test_kits_save() -> void:
	var main := await _town()
	var g := _game(main)
	var p := g.player
	var k := p.kits
	k.record(g,0,"A")
	_lightning(p)
	k.record(g,1,"B")
	var raw := g.progress()
	var clean := _clean_save(raw)
	_check(SaveDB.VERSION == 21 and SaveDB.errors.is_empty() and clean.player.get("kits") == k.to_save(),"KITS: version twenty-one JSON preserves both independent slots and item references")
	p.apply_save(clean.player)
	_check(k.matches(p,1) and k.apply(g,0) and k.apply(g,1),"KITS: restored item identities and socket choices work in either direction")
	raw.version = 12
	var old := _clean_save(raw)
	_check(old.version == 21 and not old.player.has("kits") and old.player.skills.get("runes") == {"thunder_strike":"spectrum"},"KITS: upgrade v12 with empty slots while retaining the original rune book")
	var broken := clean.duplicate(true)
	broken.player.kits["1"].gear.weapon.uid = "fake"
	broken.player.kits["7"] = clean.player.kits["2"]
	broken.player.kits["5"] = clean.player.kits["2"].merged({"job":"archer"},true)
	broken.player.kits["3"] = null
	broken.player.kits["4"] = clean.player.kits["2"].merged({"inventory":{}},true)
	var fixed := _clean_save(broken)
	_check(SaveDB.errors.size() == 5 and fixed.player.get("kits") == {"2":k.entry(1)} and fixed.player.inventory == clean.player.inventory,"KITS: isolate broken, extra, cross-class and malformed slots without touching owned items")
	broken.player.kits = []
	fixed = _clean_save(broken)
	_check(SaveDB.errors.size() == 1 and not fixed.player.has("kits"),"KITS: ignore a malformed container")
	p.set_base_class("archer")
	_check(k.to_save().is_empty(),"KITS: changing base profession retires incompatible setups")
	await _drop(main)

func _test_kits_autosave() -> void:
	var main := await _town()
	var g := _game(main)
	g.player.kits.record(g,0,"A")
	await _step(4)
	_check(SaveDB.read().player.get("kits",{}).has("1"),"KITS: recording marks the character for auto-save")
	g.player.kits.rename(g,0,"B")
	await _step(4)
	_check(SaveDB.read().player.get("kits",{}).get("1",{}).get("name") == "B","KITS: renaming alone also reaches disk")
	await _drop(main)
	main = await _spawn_saved()
	g = _game(main)
	_check(g.player.kits.matches(g.player,0) and g.player.kits.entry(0).get("name") == "B","KITS: reopen the same character with a matching named setup")
	g.player.kits.erase(g,0)
	await _step(4)
	_check(not SaveDB.read().player.has("kits"),"KITS: deleting the last slot removes the save field")
	await _drop(main)

func _test_kits_practice() -> void:
	var main := await _town()
	var g := _game(main)
	var p := g.player
	var k := p.kits
	k.record(g,0,"A")
	k.record(g,1,"B")
	var town := p.to_save()
	g.enter_training()
	var hall := g.place as TrainingGround
	var disk := FileAccess.get_file_as_string(SaveDB.path())
	var pocket: Array = p.inventory.bag.consumable
	hall.lend_skills()
	var target := hall.rack("weapon").back() as ItemDef
	hall.try_on("weapon",target)
	p.skills.inscribe("thunder_strike","twin")
	p.stars.light("echo",30)
	p.stars.jewels.set_stone("pulse","chime",p.stars.lit)
	_check(k.record(g,2,"C") and k.temporary(2) and k.matches(p,2),"KITS: store the trial weapon, borrowed skill and jewel together")
	_check(k.rename(g,0,"trial") and k.temporary(0) and k.erase(g,1) and k.entry(1).is_empty(),"KITS: trial renames and deletions only mask the saved slots")
	_check(k.to_save() == town.kits and g.progress().player == town and not p.to_save().has("kits") and FileAccess.get_file_as_string(SaveDB.path()) == disk,"KITS: trial edits cannot enter the town snapshot or the save file")
	_check(k.apply(g,0) and k.matches(p,0) and p.inventory.to_save() == town.inventory,"KITS: the original is available after trial gear replaced it")
	_check(k.apply(g,2) and p.inventory.equipped.weapon.def == target and p.skills.rune_for("thunder_strike") == "twin" and p.stars.jewels.sockets.get("pulse") == "chime","KITS: reapply borrowed gear and choices from the temporary rack")
	_check(is_same(pocket,p.inventory.bag.consumable),"KITS: a practice swap never replaces the consumables tab")
	_check(k.record(g,0,"C",true) and k.temporary(0) and k.to_save() == town.kits,"KITS: overlaying a permanent slot does not replace its town copy")
	g.enter_town()
	await _step(3)
	_check(k.matches(p,0) and k.entry(1).name == "B" and k.entry(2).is_empty() and not k.temporary(0) and k._rack.is_empty() and p.to_save() == town,"KITS: leaving practice restores the character, both names and all six original slots")
	await _drop(main)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)

func _test_kits_panel() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var lang := I18n.current()
	var main := await _town()
	var g := _game(main)
	var p := g.player
	var ui: CanvasLayer = main.get_node("SkillUI")
	var page: KitPanel = ui._kits
	await _press("toggle_skills")
	await _step(4)
	await _click(ui._kit_button)
	_check(page.visible and get_tree().paused and not page._erase.visible and p.kits.to_save().is_empty() and p.inventory.equipped.weapon.uid == "","KITS UI: opening the first empty slot pauses without marking items")
	page._edit.text = "A"
	await _click(page._apply)
	_check(page._apply.disabled and p.kits.entry(0).get("name") == "A","KITS UI: save the current setup and mark it in use")
	page._edit.text = "B"
	page._edit.text_changed.emit("B")
	await _click(page._rename)
	_check(p.kits.entry(0).get("name") == "B","KITS UI: commit the name without recapturing")
	await _click(page._erase)
	_check(page._pending == "erase" and p.kits.matches(p,0),"KITS UI: delete needs confirmation")
	await _press("ui_cancel")
	_check(page.visible and page._pending == "" and p.kits.matches(p,0),"KITS UI: escape cancels a pending action first")
	await _press("ui_cancel")
	_check(not page.visible and not get_tree().paused and ui._window.visible,"KITS UI: back returns to the open tree and resumes play")
	_lightning(p)
	await _click(ui._kit_button)
	await _click(page._toggle)
	_check(page._list and page._rows.size() > 0 and p.kits.entry(0).name == "B" and p.skills.is_learned("thunder_strike"),"KITS UI: preview the changes without applying them")
	var text := page._toggle.text
	await _press("switch_language")
	_check(page._list and page._toggle.text != text,"KITS UI: comparison keeps its place during translation")
	I18n.set_locale(lang)
	await _click(page._write)
	_check(page._pending == "write" and not p.kits.matches(p,0),"KITS UI: overwrite cannot fire on the first click")
	await _click(page._erase)
	await _click(page._apply)
	_check(p.kits.matches(p,0) and not p.skills.is_learned("thunder_strike") and page._apply.disabled,"KITS UI: one click applies all changes")
	await _mouse_click(page.global_position+page.cell(5).get_center())
	await _step(4)
	await _click(page._apply)
	await _click(page._erase)
	await _click(page._apply)
	_check(page.selected == 5 and p.kits.entry(5).is_empty() and p.kits.matches(p,0),"KITS UI: deleting the last slot preserves the first")
	await _click(page._back)
	await _press("toggle_skills")
	await _drop(main)
	Game.dev_mode = dev

func _test_kits_hall_ui() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _town()
	var g := _game(main)
	var p := g.player
	p.kits.record(g,0,"original")
	g.enter_training()
	var hall := g.place as TrainingGround
	hall.lend_skills()
	var room := hall.room.get_instance_id()
	var ui: CanvasLayer = main.get_node("SkillUI")
	var page: KitPanel = ui._kits
	await _press("toggle_skills")
	await _step(4)
	await _click(ui._kit_button)
	await _click(page._back)
	_check(hall.room.get_instance_id() == room and not get_tree().paused,"KITS UI: merely inspecting does not restart training")
	await _click(ui._kit_button)
	await _click(page._apply)
	await _click(page._back)
	_check(hall.room.get_instance_id() != room and p.kits.matches(p,0) and not get_tree().paused,"KITS UI: switching starts a fresh training round when the sheet closes")
	await _press("toggle_skills")
	await _drop(main)
	Game.dev_mode = dev

func _test_kits_classes() -> void:
	var main := await _town()
	var g := _game(main)
	var p := g.player
	var first := true
	for job: String in ["sorceress","archer","steamwright","warrioress"]:
		if not first:
			p.set_base_class(job)
		first = false
		var k := p.kits
		_check(p.class_id == job and k.to_save().is_empty() and k.record(g,0,job) and k.matches(p,0),"KITS: each profession records its own starter choices "+job)
		var kit := k.entry(0)
		var errors := PackedStringArray()
		var clean := BattleKits.sanitize(JSON.parse_string(JSON.stringify(k.to_save())),job,errors)
		_check(not kit.is_empty() and clean.get("1") == kit and errors.is_empty(),"KITS: class grants and defaults survive JSON "+job)
	await _drop(main)
