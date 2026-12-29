extends "res://tests/harness.gd"
## 验证首领入匣、存读档、实际点击锁定与二选一，以及训练期间的临时副本。
func _mage() -> Node2D:
	var job := Game.new_class
	Game.new_class = "sorceress"
	var main := await _spawn()
	Game.new_class = job
	_game(main).player.stars.jewels.rng.seed = 197
	return main

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)

func _raid(main: Node2D, tier: int) -> void:
	var g := _game(main)
	g.enter_dungeon(WorldDB.dungeon("forest_trail"),DungeonLayout.from_cells(CROSS,START,BOSS),WorldDB.difficulty(tier))
	var room := _dungeon(main)
	room.jump_to(BOSS)
	_pacify(main)
	await _step(3)
	_kill_all(main)
	await _step(6)

func _test_workshop_boss() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var lang := I18n.current()
	I18n.set_locale("zh_CN")
	var main := await _mage()
	var g := _game(main)
	var c := g.player.stars.jewels
	var ui := main.get_node("ClearUI") as ClearUI
	await _raid(main,0)
	var lines := c.lines("dew")
	var first := g.run.jewel
	_check(GemTraits.valid(lines) and first.get("lines") == lines and c.credits("dew") == 0,"FACETS RAID: boss automatically identifies the first copy once")
	for locale: String in ["zh_CN","en"]:
		I18n.set_locale(locale)
		await _step(3)
		_check(lines.size() == 2 and ui._jewel_line.text.contains(GemTraits.describe(lines[0])) and ui._jewel_line.text.contains(GemTraits.describe(lines[1])),"FACETS RAID: translated affixes on the clear screen "+locale)
	g._on_dungeon_cleared()
	_check(c.credits("dew") == 0 and c.lines("dew") == lines,"FACETS RAID: duplicate clear does not grant a reroll")
	await _raid(main,3)
	_check(c.count("dew") == 5 and c.credits("dew") == 1 and g.run.jewel.get("credit") == 1 and c.lines("dew") == lines,"FACETS RAID: four points and exactly one free reforge on a repeat")
	_check(ui._jewel_line.text.contains("Free reforge") and not ui._jewel_line.text.contains("Identified"),"FACETS RAID: previous lines replaced by the new credit receipt")
	g.enter_town()
	await _step(4)
	_check(c.roll("dew") and c.credits("dew") == 0 and c.dust == 0,"FACETS RAID: use the actual free roll in town")
	var pending := c.candidate("dew")
	await _raid(main,1)
	_check(c.candidate("dew") == pending and c.credits("dew") == 1 and c.lines("dew") == lines,"FACETS RAID: a later clear never overwrites a pending offer")
	await _drop(main)
	I18n.set_locale(lang)
	Game.dev_mode = dev

func _test_workshop_reload() -> void:
	var main := await _mage()
	var b := _game(main).player.stars
	var c := b.jewels
	c.earn("chime",10,true)
	c.earn("chime",4,true)
	c.earn("chime",2,true)
	b.light("pulse",1)
	c.set_stone("pulse","chime",b.lit)
	var original := c.lines("chime")
	var before := b.stats()
	_check(c.roll("chime",1) and c.dust == 4 and c.credits("chime") == 1 and b.stats() == before,"FACETS SAVE: locked request spends dust and credit while keeping old stats")
	var offered := c.candidate("chime")
	var snapshot := b.to_save()
	await _step(5)
	_check(SaveDB.read().player.get("stars") == snapshot,"FACETS SAVE: autosave includes both pairs before the choice")
	await _drop(main)
	main = await _spawn_saved()
	b = _game(main).player.stars
	c = b.jewels
	_check(c.lines("chime") == original and c.candidate("chime") == offered and c.dust == 4 and c.credits("chime") == 1 and b.stats() == before and SaveDB.errors.is_empty(),"FACETS SAVE: pending offer, current power, fees and remaining credit survive reload")
	_check(not c.roll("chime") and c.resolve("chime",true) and c.lines("chime") == offered and b.stats() != before,"FACETS SAVE: apply once and refresh socket stats")
	await _step(5)
	await _drop(main)
	main = await _spawn_saved()
	c = _game(main).player.stars.jewels
	_check(c.lines("chime") == offered and c.candidate("chime").is_empty() and c.dust == 4 and c.credits("chime") == 1,"FACETS SAVE: acceptance persists with no second charge")
	await _drop(main)

func _test_workshop_practice() -> void:
	var main := await _mage()
	var g := _game(main)
	var b := g.player.stars
	var c := b.jewels
	c.earn("dew",11,true)
	c.earn("dew",2,true)
	c.roll("dew",0)
	var before := b.to_save()
	var pending := c.candidate("dew")
	g.enter_training()
	await _step(4)
	_check(c.resolve("dew",true) and c.lines("dew") == pending,"FACETS LAB: try a real pending offer temporarily")
	_check(c.roll("chime") and c.roll("chime",1) and c.resolve("chime",true) and c.dust == 1 and c.credits("chime") == 0,"FACETS LAB: identify and reforge borrowed jewels at no cost")
	b.light("echo",30)
	c.set_stone("pulse","chime",b.lit)
	var active := c.lines("chime")
	(g.place as TrainingGround).restart()
	_check(c.lines("chime") == active and g.save_game() and SaveDB.read().player.get("stars") == before,"FACETS LAB: round reset retains trial, saves stay permanent")
	g.enter_town()
	await _step(5)
	_check(b.to_save() == before and c.candidate("dew") == pending and c.lines("chime").is_empty(),"FACETS LAB: restore unresolved original offer and undisturbed dust")
	await _drop(main)

func _open(main: Node2D) -> JewelPanel:
	var ui: CanvasLayer = main.get_node("SkillUI")
	var atlas: ConstellationUI = ui._atlas
	await _press("toggle_skills")
	await _step(4)
	await _click(ui._sky)
	await _click(atlas._chest)
	return atlas._gems

func _test_workshop_panel() -> void:
	var dev := Game.dev_mode
	var lang := I18n.current()
	Game.dev_mode = false
	I18n.set_locale("en")
	var main := await _mage()
	var c := _game(main).player.stars.jewels
	var box := await _open(main)
	var page := box.workshop
	_check(not box._forge.visible and not page.visible,"FACETS UI: no forging an undiscovered jewel")
	c.earn("dew",16)
	await _mouse_click(box.global_position+JewelPanel.cell(0).get_center())
	await _click(box._forge)
	_check(page.visible and not box._action.visible and not box._switch.visible and not page._locks[0].visible and page._roll.text.contains("Free"),"FACETS UI: identify old jewel with one free action")
	await _click(page._roll)
	var original := c.lines("dew")
	_check(original.size() == 2 and c.dust == 6 and page._locks[1].visible and not page._take.visible,"FACETS UI: reveal both lines without touching progress")
	await _click(page._locks[0])
	await _click(page._roll)
	_check(page._lock == 0 and page._confirm and c.dust == 6 and c.candidate("dew").is_empty() and page._roll.text.contains("4 stardust"),"FACETS UI: confirmation shows exact locked price")
	await _click(page._locks[1])
	_check(page._lock == 1 and not page._confirm,"FACETS UI: switch lock cancels confirmation")
	await _click(page._roll)
	await _click(page._roll)
	var offered := c.candidate("dew")
	_check(offered.size() == 2 and original.size() == 2 and offered[1] == original[1] and offered[0] != original[0] and c.dust == 2 and not page._roll.visible and not page._locks[1].visible,"FACETS UI: one locked line and one decision")
	await _press("switch_language")
	_check(page._take.text == "采用新词缀" and c.candidate("dew") == offered,"FACETS UI: locale change leaves price and offer alone")
	await _press("ui_cancel")
	_check(not page.visible and box.visible and box._forge.text == "查看候选" and c.candidate("dew") == offered,"FACETS UI: escape returns to the same jewel and marks its offer")
	await _click(box._forge)
	await _click(page._keep)
	_check(c.lines("dew") == original and c.dust == 2 and c.candidate("dew").is_empty() and page._roll.visible,"FACETS UI: keep old lines without refund")
	await _click(page._locks[0])
	_check(page._roll.disabled,"FACETS UI: cannot spend missing lock surcharge")
	await _click(page._back)
	await _click(box._switch)
	_check(not box._forge.visible and LegendDB.has(box.id),"FACETS UI: no random lines on the legendary page")
	await _drop(main)
	Game.dev_mode = dev
	I18n.set_locale(lang)

func _test_workshop_compare() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _mage()
	var p := _game(main).player
	var b := p.stars
	var c := b.jewels
	var id := "chime"
	p.skills.grant("thunder_strike")
	b.light("echo",1)
	b.assign("echo","thunder_strike",p.class_id)
	c.earn(id,10,true)
	c.set_stone("pulse",id,b.lit)
	c.facets[id] = {"active":[{"key":"int","tier":2},{"key":"bind","tier":1}],"pending":[{"key":"int","tier":2},{"key":"echo","tier":3}]}
	c.changed.emit()
	var box := await _open(main)
	var page := box.workshop
	var before := b.to_save()
	await _click(box._forge)
	_check(page._comparison.contains("56% × 4") and page._comparison.ends_with("62% × 4") and b.to_save() == before and b.mods({}).echo.echo == 28,"FACETS UI: forecast both snapshots without applying the candidate")
	await _click(page._take)
	_check(b.mods({}).echo.echo == 31 and c.candidate(id).is_empty() and c.lines(id)[1].key == "echo" and page._comparison.is_empty(),"FACETS UI: applying updates the actual four-hit coefficient")
	await _click(page._back)
	var ui: CanvasLayer = main.get_node("SkillUI")
	var atlas: ConstellationUI = ui._atlas
	await _click(atlas._chest)
	_check(atlas._preview.ends_with("62% × 4"),"FACETS UI: normal constellation tooltip shows the same result")
	await _click(atlas._close)
	await _press("toggle_skills")
	p.skills.set_slot(0,"thunder_strike")
	_game(main).enter_training()
	await _step(5)
	_check(p.try_cast(0) and p._segments.size() == 4 and p._segments.all(func(hit: AttackDef) -> bool: return hit.damage == 62),"FACETS UI: actual hits match the proposed damage")
	await _drop(main)
	Game.dev_mode = dev
