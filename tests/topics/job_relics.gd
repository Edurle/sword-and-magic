extends "res://tests/harness.gd"
## 验证职业限制、锻造与持久化、真实界面入口、过热施放与冷却置换。
func _test_relic_table() -> void:
	JewelDB.ensure_loaded()
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RelicDB.FILE))
	var ordinary := JewelDB.catalog
	_check(RelicDB.errors.is_empty() and RelicDB.catalog.size() == 12 and RelicDB.groups.size() == 4 and RelicDB.validate(raw,ordinary) == "","RELIC: four classes with three recipes apiece")
	var ok := true
	for id: String in RelicDB.catalog:
		var entry := LegendDB.entry(id)
		var effect := LegendDB.effect(id,6)
		ok = ok and LegendDB.has(id) and RelicDB.groups[entry.job].size() == 3 and LegendPage.description(id,effect).size() == 4
		ok = ok and (effect.percent == entry.base+6*entry.step) and JewelDB.tone(id) == Color(entry.color)
	_check(ok and LegendDB.effect("twins",6).percent == 17 and LegendDB.effect("thirst",1).percent == 30,"RELIC: all recipes resolve to localized cards with scaled details")
	var bad := raw.duplicate(true)
	bad.stones[1].job = "archer"
	_check(RelicDB.validate(bad,ordinary) != "","RELIC: no crossed class IDs")
	bad = raw.duplicate(true)
	bad.stones[0].pair = ["ruby","ruby"]
	_check(RelicDB.validate(bad,ordinary) != "","RELIC: different prerequisites")
	bad.stones[0].pair = ["ruby","gore"]
	_check(RelicDB.validate(bad,ordinary) != "","RELIC: no legendary prerequisites")
	bad = raw.duplicate(true)
	bad.stones[6].burn_ms = 0
	_check(RelicDB.validate(bad,ordinary) != "","RELIC: no free overheat casts")
	bad = raw.duplicate(true)
	bad.stones[9].step = -7
	_check(RelicDB.validate(bad,ordinary) != "","RELIC: extra cost stays positive on the longest path")
	bad = raw.duplicate(true)
	bad.stones[5].air_skill = "pressure_cannon"
	_check(RelicDB.validate(bad,ordinary) != "","RELIC: cannot teach other skills to dive")

func _recipe(c: JewelCase, id: String) -> void:
	for key: String in LegendDB.entry(id).pair:
		c.earn(key,4)
	c.dust = 6

func _test_relic_ownership() -> void:
	var b := StarBook.new()
	var c := b.jewels
	b.set_class("archer")
	b.light("pulse",30)
	b.light("shell",30)
	_recipe(c,"sundown")
	_check(not c.can_forge("sundown") and not c.forge("sundown") and c.dust == 6,"RELIC: cannot craft across classes even with both ingredients")
	_recipe(c,"skyhunt")
	_check(c.forge("skyhunt") and c.count("aero") == 4 and c.count("gale") == 4 and c.dust == 0,"RELIC: keep both ingredients and pay only dust")
	c.dust = 6
	_check(not c.forge("skyhunt") and not c.polish("skyhunt") and c.dust == 6,"RELIC: no repeat costs")
	_check(c.set_stone("pulse","skyhunt",b.lit) and b.legend("skyhunt").percent == 20,"RELIC: active class jewel")
	b.set_class("hawk_eye")
	_check(c.job == "archer" and c.class_group().keys() == ["volley","deadeye","skyhunt"] and b.legend("skyhunt").percent == 20,"RELIC: promotions keep original recipes and equipped effects")
	var raw := b.to_save()
	var errors := PackedStringArray()
	_check(StarBook.sanitize(raw,30,"hawk_eye",errors) == raw and errors.is_empty(),"RELIC: promoted save roundtrip")
	var safe := StarBook.sanitize(raw,30,"steamwright",errors)
	_check(not errors.is_empty() and safe.jewels.sockets.is_empty() and safe.jewels.progress.has("skyhunt"),"RELIC: strip foreign sockets on load, keep collection")
	b.set_class("steamwright")
	_check(c.count("skyhunt") == 1 and c.sockets.is_empty() and not c.can_set("pulse","skyhunt",b.lit),"RELIC: changing class unequips without destroying ownership")
	c.loan = true
	_check(c.count("skyhunt") == 0 and c.count("redline") == 1 and not c.can_set("pulse","skyhunt",b.lit),"RELIC: training loans respect class")
	c.set_stone("pulse","redline",b.lit)
	_check(not c.can_set("shell","gore",b.lit) and not c.can_set("shell","condenser",b.lit) and c.set_stone("pulse","hour",b.lit) and not c.can_set("shell","redline",b.lit),"RELIC: shared cap in both directions")
	raw.jewels.progress.gale = 1
	errors.clear()
	safe = StarBook.sanitize(raw,30,"archer",errors)
	_check(not errors.is_empty() and not safe.jewels.progress.has("skyhunt"),"RELIC: cannot load a forged recipe without both ranks")

func _hero(job: String) -> Node2D:
	var old := Game.new_class
	Game.new_class = job
	var main := await _spawn()
	Game.new_class = old
	return main

func _test_relic_reload() -> void:
	var main := await _hero("archer")
	var b := _game(main).player.stars
	_recipe(b.jewels,"volley")
	b.jewels.forge("volley")
	b.light("pulse",1)
	b.jewels.set_stone("pulse","volley",b.lit)
	var before := b.to_save()
	await _step(5)
	await _drop(main)
	main = await _spawn_saved()
	var g := _game(main)
	b = g.player.stars
	_check(SaveDB.errors.is_empty() and b.to_save() == before and b.legend("volley").get("percent") == 42,"RELIC: autosave restores permanent class, socket and power")
	g.enter_training()
	await _step(4)
	_check(b.jewels.set_stone("pulse","deadeye",b.lit) and g.save_game() and SaveDB.read().player.stars == before,"RELIC: temporary replacement never leaks into saves")
	g.enter_town()
	await _step(4)
	_check(b.to_save() == before and b.legend("volley").get("percent") == 42 and b.jewels.count("deadeye") == 0,"RELIC: restore permanent loadout after training")
	await _drop(main)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)

func _test_relic_page() -> void:
	var lang := I18n.current()
	var dev := Game.dev_mode
	Game.dev_mode = false
	I18n.set_locale("zh_CN")
	var main := await _hero("sorceress")
	var p := _game(main).player
	_recipe(p.stars.jewels,"twins")
	var ui: CanvasLayer = main.get_node("SkillUI")
	var atlas: ConstellationUI = ui._atlas
	var box := atlas._gems
	await _press("toggle_skills")
	await _step(4)
	await _click(ui._sky)
	await _click(atlas._chest)
	await _click(box._switch)
	await _mouse_click(box.global_position+LegendPage.tab(1).get_center())
	_check(box.id == "twins" and JewelDB.title(box.id) == "双生墨" and not box._polish.disabled,"RELIC: class tab opens three matching recipes")
	await _click(box._polish)
	await _mouse_click(box.global_position+LegendPage.tab(0).get_center())
	_check(box.id == "gore" and not box._ask and p.stars.jewels.dust == 6,"RELIC: tab switch cancels forge confirmation")
	await _mouse_click(box.global_position+LegendPage.tab(1).get_center())
	await _click(box._polish)
	await _click(box._polish)
	await _click(box._action)
	_check(p.stars.legend("twins").get("percent") == 32 and p.stars.jewels.dust == 0,"RELIC: forge, light and wear through the UI")
	I18n.set_locale("en")
	await _mouse_click(box.global_position+LegendPage.cell(2).get_center())
	_check(box.id == "prismink" and JewelDB.title(box.id) == "Prism ink" and box._action.disabled,"RELIC: switched language and selected another class recipe")
	await _mouse_click(box.global_position+LegendPage.ingredient(1).get_center())
	_check(box.id == "chime" and box._source.size() == 4,"RELIC: jump to ordinary ingredient sources")
	await _click(box._switch)
	_check(box.id == "prismink","RELIC: return to same recipe from source list")
	await _drop(main)
	I18n.set_locale(lang)
	Game.dev_mode = dev

func _steam(id: String, skill: String) -> Node2D:
	var main := await _hero("steamwright")
	var g := _game(main)
	var p := g.player
	p.level = 30
	g.enter_training()
	(g.place as TrainingGround).lend_skills()
	p.skills.set_slot(0,skill)
	p.stars.light("pulse",30)
	p.stars.jewels.set_stone("pulse",id,p.stars.lit)
	await _step(4)
	return main

func _test_relic_redline() -> void:
	var main := await _steam("redline","stoke")
	var p := _game(main).player
	var def := SkillDB.skill("stoke")
	var events := []
	p.relic_triggered.connect(func(id: String) -> void: events.append(id))
	p.special = p.max_special
	_check(p.class_ready(def) and not p.class_ready(SkillDB.skill("pressure_cannon")) and p.class_ready(SkillDB.skill("arc_welder")) and not p.class_ready(SkillDB.skill("piston_lift")) and p.class_ready(SkillDB.skill("emergency_brake")),"REDLINE: only free class attacks and vents")
	p.mp = 0
	_check(not p.try_cast(0) and p.overheat_left() == 5 and events.is_empty(),"REDLINE: failed cast does not spend time")
	p.mp = 100
	p._overheat_left = 1.25
	_check(not p._is_ready(def) and not p.try_cast(0) and p.overheat_left() == 1.25,"REDLINE: leave a positive overheat duration")
	p._overheat_left = 3.25
	_check(p.try_cast(0) and p.overheat_left() == 2 and p.special == p.max_special and events == ["redline"],"REDLINE: burn 1.25 s once without reheating")
	_check(p.attack_def != null and p.attack_def.damage == 22 and p._segments.back().damage == 37,"REDLINE: scale both piston hits to 69 percent")
	p.reset_practice(p.global_position)
	_check(p.try_cast(0) and p.attack_def.damage == 32 and p.special == 40 and events.size() == 1,"REDLINE: regular heat and power while cool")
	await _drop(main)

func _test_relic_condenser() -> void:
	var main := await _steam("condenser","emergency_brake")
	var p := _game(main).player
	p.special = p.max_special
	p._tick_special(2)
	p.skills.set_cooldown("piston_dump",12,9)
	p.skills.set_cooldown("steam_bolt",6,1)
	p.skills.set_cooldown("pressure_cannon",15,8)
	_check(p.try_cast(0) and not p.is_overheated() and p.attack_def.damage == 55,"CONDENSER: active vent at half damage")
	_check(is_equal_approx(p.skills.cooldown_left("pressure_cannon"),5.3) and p.skills.cooldown_total("pressure_cannon") == 15,"CONDENSER: three seconds remaining cuts 2.7 seconds without changing base cooldown")
	_check(p.skills.cooldown_left("steam_bolt") == 0 and p.skills.cooldown_left("piston_dump") == 9 and p.skills.cooldown_left("emergency_brake") == 14,"CONDENSER: floor zero, exclude both vents")
	p.reset_practice(p.global_position)
	p.skills.set_slot(0,"piston_dump")
	p.special = p.max_special
	p.skills.set_cooldown("stoke",6,6)
	_check(p.try_cast(0) and p.attack_def.damage == 73 and is_equal_approx(p.skills.cooldown_left("stoke"),1.5),"CONDENSER: second vent also uses full time and half power")
	await _drop(main)

func _test_relic_backfire() -> void:
	var main := await _steam("backfire","pressure_cannon")
	var p := _game(main).player
	var events := []
	p.overheated.connect(func(seconds: float) -> void: events.append(seconds))
	p.special = 59
	_check(not p.try_cast(0) and p.special == 59 and events.is_empty(),"BACKFIRE: cannon threshold still applies")
	p.special = 60
	_check(p.try_cast(0) and p.attack_def.damage == 157 and p.special == p.max_special and p.overheat_left() == 5 and events == [5.0],"BACKFIRE: fire at 65 percent then trigger exactly one full overheat")
	_check(not p.class_ready(SkillDB.skill("steam_bolt")) and p.class_ready(SkillDB.skill("piston_dump")),"BACKFIRE: normal lockout and vents")
	p.reset_practice(p.global_position)
	p.stars.jewels.set_stone("pulse","",p.stars.lit)
	p.special = 80
	_check(p.try_cast(0) and p.attack_def.damage == 242 and not p.is_overheated() and p.special == 0,"BACKFIRE: unequip restores normal discharge")
	await _drop(main)

func _test_relic_journal() -> void:
	var lang := I18n.current()
	I18n.set_locale("en")
	var main := await _steam("redline","stoke")
	var g := _game(main)
	var p := g.player
	var hall := g.place as TrainingGround
	var ui: CanvasLayer = main.get_node("SkillUI")
	p.special = p.max_special
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(ui.bar_slot(0).get_global_rect().get_center())
	_check(ui.bar_slot(0).resource_hint.contains("1.25") and not ui.bar_slot(0).dimmed and ui._tt_arts.text.contains("69%") and _tooltip_rows(ui).get("Overheated","").contains("1.25"),"RELIC: hotbar, actual cost and tooltip agree")
	await _press("toggle_skills")
	_check(p.try_cast(0),"RELIC: trigger a real skill in the lab")
	var journal := hall.report.journal
	var rows := journal.events.filter(func(r: Dictionary) -> bool: return r.kind == "relic")
	_check(rows.size() == 1 and journal.gear_count == 0 and TrainingJournal.describe(rows[0])[1] == "Red furnace","RELIC: journal has one trigger independent of gear")
	p.stars.jewels.set_stone("pulse","",p.stars.lit)
	I18n.set_locale("zh_CN")
	_check(rows.size() == 1 and TrainingJournal.describe(rows[0])[1] == "赤炉" and TrainingJournal.describe(rows[0])[2].contains("69%"),"RELIC: translated history retains past power after removal")
	await _drop(main)
	I18n.set_locale(lang)
