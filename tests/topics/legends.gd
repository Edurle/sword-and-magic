extends "res://tests/harness.gd"
## 传奇珠宝目录、锻造、镶孔、真实存档、逆时砂和面板。另两颗的实战见 legend_blood 与 legend_shield。

func _mage() -> Node2D:
	var old := Game.new_class
	Game.new_class = "sorceress"
	var main := await _spawn()
	Game.new_class = old
	return main

func _recipe(c: JewelCase, id: String) -> void:
	for key: String in LegendDB.catalog[id].pair:
		c.earn(key,4)
	c.earn("starfall",16)

func _test_legend_table() -> void:
	JewelDB.ensure_loaded()
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LegendDB.FILE))
	var ordinary := JewelDB.catalog
	_check(LegendDB.errors.is_empty() and LegendDB.catalog.size() == 3 and LegendDB.validate(raw,ordinary) == "","LEGEND: three valid recipes")
	_check(LegendDB.price == 6 and LegendDB.rank_needed == 2 and ordinary.size() == 14 and JewelDB.title("hour") != "" and JewelDB.tone("hour") == Color("86e5ff"),"LEGEND: common tiers and sources stay separate")
	_check(LegendDB.effect("hour",0).is_empty() and LegendDB.effect("missing",4).is_empty(),"LEGEND: no active path, no effect")
	var wrong := raw.duplicate(true)
	wrong.stones[0].pair = ["dew","dew"]
	_check(LegendDB.validate(wrong,ordinary) != "","LEGEND: distinct ingredients")
	wrong = raw.duplicate(true)
	wrong.stones[1].pair[1] = "hour"
	_check(LegendDB.validate(wrong,ordinary) != "","LEGEND: no legendary ingredient loops")
	wrong = raw.duplicate(true)
	wrong.stones[1].id = "gore"
	wrong.stones[1].erase("cap")
	wrong.stones[1].seconds = 2
	_check(LegendDB.validate(wrong,ordinary) != "","LEGEND: no duplicate ids")
	wrong = raw.duplicate(true)
	wrong.stones[1].cap = 0
	_check(LegendDB.validate(wrong,ordinary) != "","LEGEND: positive shield cap")
	wrong = raw.duplicate(true)
	wrong.stones[2].limit_ms = 1.5
	_check(LegendDB.validate(wrong,ordinary) != "","LEGEND: integer cast limits")
	wrong = raw.duplicate(true)
	wrong.stones[2].speed = 100
	_check(LegendDB.validate(wrong,ordinary) != "","LEGEND: reject extra keys")
	wrong = raw.duplicate(true)
	wrong.rank = 4
	_check(LegendDB.validate(wrong,ordinary) != "","LEGEND: no unreachable recipe")

func _test_legend_forge() -> void:
	var c := JewelCase.new()
	_check(c.earn("hour",1).is_empty() and not c.forge("dew") and not c.forge("missing") and c.to_save().is_empty(),"LEGEND: no direct awards or invalid crafts")
	c.earn("gale",3)
	c.earn("chime",4)
	c.earn("amber",16)
	_check(not c.forge("hour") and c.dust == 6,"LEGEND: rank one cannot substitute for rank two")
	c.earn("gale",1)
	c.dust = 5
	_check(not c.forge("hour") and c.dust == 5,"LEGEND: insufficient dust never spends")
	c.earn("amber",1)
	var signals := []
	c.changed.connect(func() -> void: signals.append(true))
	_check(c.can_forge("hour") and c.forge("hour") and signals == [true] and c.dust == 0 and c.count("hour") == 1,"LEGEND: one atomic permanent craft")
	_check(c.progress == {"chime":4,"gale":4,"amber":10,"hour":1} and c.sockets.is_empty(),"LEGEND: keep prerequisites, do not auto equip")
	c.earn("amber",6)
	_check(not c.can_forge("hour") and not c.forge("hour") and not c.polish("hour") and c.dust == 6,"LEGEND: cannot recraft or polish a unique jewel")
	_check(not c.can_forge("gore") and not c.can_forge("shatter"),"LEGEND: recipes have different pairs")
	c.loan = true
	_check(not c.forge("shatter") and c.count("shatter") == 1 and not c.progress.has("shatter") and c.dust == 6,"LEGEND: borrowed collection does not spend or persist")

func _test_legend_paths() -> void:
	var b := StarBook.new()
	var c := b.jewels
	b.loan = true
	for key: String in ["echo","shell","iron"]:
		b.light(key,1)
	var original := b.stats()
	_check(not c.set_stone("spark","hour",b.lit) and not c.set_stone("wind","hour",b.lit),"LEGEND: lit path roots only")
	_check(c.set_stone("pulse","hour",b.lit) and b.legend("hour") == {"percent":42,"ratio":25,"limit_ms":1200} and not b.mods({}).has("echo") and b.stats() == original,"LEGEND: counts local stars, no ordinary bonus or edit")
	_check(not c.set_stone("shell","gore",b.lit) and c.conflict("shell","gore") == "pulse","LEGEND: no second legendary even with an empty socket")
	c.set_stone("shell","dew",b.lit)
	_check(not c.set_stone("iron","chime",b.lit) and not c.set_stone("shell","gore",b.lit) and c.sockets == {"shell":"dew","pulse":"hour"},"LEGEND: reject before replacing a common jewel")
	_check(c.set_stone("iron","hour",b.lit) and b.legend("hour").get("percent") == 34 and c.sockets.size() == 2 and not c.sockets.has("pulse"),"LEGEND: full chart permits moving the same jewel and recalculates")
	_check(c.set_stone("iron","gore",b.lit) and b.legend("hour").is_empty() and b.legend("gore").get("percent") == 12,"LEGEND: same socket replacement releases old rule")
	b.light("wound",30)
	_check(b.legend("gore").get("percent") == 16,"LEGEND: lit keystone increases the local rate")
	b.refund("iron")
	_check(b.legend("gore").is_empty() and c.sockets == {"shell":"dew"},"LEGEND: refund releases only disconnected rules")
	b.reset()
	_check(c.sockets.is_empty() and b.legend("shatter").is_empty(),"LEGEND: reset clears active mechanics")

func _test_legend_save() -> void:
	var b := StarBook.new()
	var c := b.jewels
	_recipe(c,"hour")
	c.forge("hour")
	_recipe(c,"gore")
	c.forge("gore")
	b.light("pulse",30)
	b.light("shell",30)
	c.set_stone("pulse","hour",b.lit)
	var raw := b.to_save()
	var errors := PackedStringArray()
	raw.jewels.sockets.shell = "gore"
	var safe := StarBook.sanitize(raw,30,"sorceress",errors)
	_check(not errors.is_empty() and safe.get("jewels",{}).get("sockets") == {"pulse":"hour"} and safe.jewels.progress.has("gore"),"LEGEND: reject dual legendary loadouts but keep ownership")
	errors.clear()
	raw.jewels.progress.hour = 2
	raw.jewels.progress.briar = 3
	safe = StarBook.sanitize(raw,30,"sorceress",errors)
	_check(not errors.is_empty() and not safe.jewels.progress.has("hour") and not safe.jewels.progress.has("gore") and safe.jewels.sockets.is_empty(),"LEGEND: discard duplicate ranks and impossible recipes")
	var main := await _mage()
	var p := _game(main).player
	b = p.stars
	_recipe(b.jewels,"hour")
	b.jewels.forge("hour")
	b.light("echo",1)
	b.assign("echo","thunder_strike",p.class_id)
	b.jewels.set_stone("pulse","hour",b.lit)
	var before := b.to_save()
	await _step(4)
	_check(SaveDB.read().player.get("stars") == before,"LEGEND: normal autosave stores the forge and socket")
	await _drop(main)
	main = await _spawn_saved()
	var g := _game(main)
	b = g.player.stars
	_check(b.to_save() == before and SaveDB.errors.is_empty() and b.legend("hour").get("percent") == 42,"LEGEND: correct power after real reload")
	g.enter_training()
	await _step(4)
	_check(b.jewels.set_stone("pulse","gore",b.lit) and g.save_game() and SaveDB.read().player.get("stars") == before,"LEGEND: training may replace but cannot save a loan")
	g.enter_town()
	await _step(4)
	_check(b.to_save() == before and b.jewels.count("gore") == 0,"LEGEND: restore permanent stone when leaving practice")
	b.reset()
	await _step(4)
	_check(SaveDB.read().player.stars.jewels.progress.get("hour") == 1 and b.jewels.sockets.is_empty(),"LEGEND: permanent craft even with no stars")
	await _drop(main)

func _hour_trial() -> Node2D:
	var main := await _mage()
	var g := _game(main)
	var p := g.player
	p.level = 30
	g.enter_training()
	(g.place as TrainingGround).lend_skills()
	p.skills.set_slot(0,"thunder_strike")
	var b := p.stars
	b.light("echo",30)
	b.assign("echo","thunder_strike",p.class_id)
	b.jewels.set_stone("pulse","hour",b.lit)
	await _step(3)
	return main

func _test_hour_rates() -> void:
	var main := await _hour_trial()
	var p := _game(main).player
	var spell := SkillDB.skill("thunder_strike")
	var other := SkillDB.skill("spark_bolt")
	var book := p.skills
	var b := p.stars
	_check(is_equal_approx(p.cooldown_time(spell),3.48) and is_equal_approx(p.cast_time(spell),0.63/p.cast_speed),"SAND: three stars save 42 percent and convert a quarter before cast speed")
	_check(book.timing(other) == {"cooldown":other.cooldown,"charge":0.0},"SAND: unbound attacks unchanged")
	book.cooldown_scale = 0.8
	_check(is_equal_approx(p.cooldown_time(spell),2.784) and is_equal_approx(book.timing(spell).charge,0.504),"SAND: apply jewel after equipment recovery")
	book.cooldown_scale = 0.4
	_check(is_equal_approx(p.cooldown_time(spell),1.8) and is_equal_approx(book.timing(spell).charge,0.15),"SAND: charge only for cooldown actually recovered")
	book.cooldown_scale = 1.0-CharacterDB.cooldown_cap()/100.0
	_check(is_zero_approx(p.cast_time(spell)) and is_equal_approx(p.cooldown_time(spell),1.8),"SAND: no penalty at the hard cap")
	book.cooldown_scale = 3.0
	_check(is_equal_approx(book.timing(spell).charge,1.2),"SAND: casting delay ceiling")
	book.cooldown_scale = 1.0
	b.assign("echo","",p.class_id)
	_check(p.cooldown_time(spell) == spell.cooldown and p.cast_time(spell) == 0.0,"SAND: unbinding removes both effects")
	await _drop(main)

func _test_hour_cast() -> void:
	var main := await _hour_trial()
	var p := _game(main).player
	var spell := SkillDB.skill("thunder_strike")
	var signals := []
	p.skill_cast.connect(func(def: SkillDef, _rank: int, _healed: int) -> void: signals.append(def.id))
	var pay := p.mp_cost(spell)
	var mp := p.mp
	var time := p.cast_time(spell)
	var cd := p.cooldown_time(spell)
	_check(p.try_cast(0) and p.is_casting() and is_equal_approx(p.cast_total(),time),"SAND: instant attack enters a real windup")
	_check(p.mp == mp-pay and is_equal_approx(p.skills.cooldown_total(spell.id),cd) and not p.try_cast(0),"SAND: resources and single cooldown committed on press")
	await _step(12)
	_check(p.cast_progress() > 0.0 and p.attack_time == 0 and p.sigil_count() == 0 and signals.is_empty() and p._next_segment == 0,"SAND: no skill release, marks or damage during windup")
	p.stars.jewels.set_stone("pulse","",p.stars.lit)
	_check(is_equal_approx(p.skills.cooldown_total(spell.id),cd) and is_equal_approx(p.cast_total(),time) and p.cast_time(spell) == 0.0,"SAND: swapping changes the next preview, not committed clocks")
	await _until(func() -> bool: return not p.is_casting(),60)
	_check(signals == [spell.id] and p.sigil_count() == 1 and p._segments.size() == 3 and p.skills.cooldown_left(spell.id) > 0,"SAND: one delayed release with three echoes")
	await _drop(main)

func _test_hour_break() -> void:
	var main := await _hour_trial()
	var g := _game(main)
	var p := g.player
	var target := (g.place as TrainingGround).room.monsters[0]
	var broken := []
	var launches := []
	p.cast_broken.connect(func(_e: Entity, d: AttackDef) -> void: broken.append(d.skill))
	p.skill_cast.connect(func(def: SkillDef, _rank: int, _healed: int) -> void: launches.append(def.id))
	var before := p.mp
	p.try_cast(0)
	await _step(4)
	p.apply_ailment({"kind":"stun","time":0.5},target)
	_check(not p.is_casting() and broken == ["thunder_strike"] and p.mp < before,"SAND: hard control interrupts the extra cast without a refund")
	await _step(52)
	_check(launches.is_empty() and p.sigil_count() == 0 and p.skills.cooldown_left("thunder_strike") > 0.0,"SAND: no delayed ghost release or cooldown reset after interruption")
	await _drop(main)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(3)

func _test_legend_window() -> void:
	var dev := Game.dev_mode
	var lang := I18n.current()
	Game.dev_mode = false
	I18n.set_locale("zh_CN")
	var main := await _mage()
	var p := _game(main).player
	p.level = 30
	var b := p.stars
	var c := b.jewels
	var ui: CanvasLayer = main.get_node("SkillUI")
	var atlas: ConstellationUI = ui._atlas
	var box := atlas._gems
	await _press("toggle_skills")
	await _step(4)
	await _click(ui._sky)
	await _click(atlas._chest)
	await _click(box._switch)
	_check(box.id == "gore" and box._polish.disabled and box._action.disabled and box._stars == 1 and b.lit.is_empty(),"LEGEND: recipe preview does not spend")
	await _mouse_click(box.global_position+LegendPage.ingredient(1).get_center())
	_check(box.id == "flare" and box._source.size() == 4,"LEGEND: click material to see boss sources")
	_recipe(c,"hour")
	await _click(box._switch)
	await _mouse_click(box.global_position+LegendPage.cell(2).get_center())
	_check(box.id == "hour" and not box._polish.disabled and box._action.disabled,"LEGEND: switch back and preview an available craft")
	await _click(box._polish)
	_check(box._ask and c.dust == 6 and c.count("hour") == 0,"LEGEND: first press confirms only")
	await _mouse_click(atlas.chart.global_position+atlas.chart.point("shell"))
	_check(not box._ask and c.dust == 6 and box.root == "shell","LEGEND: switching paths cancels confirmation")
	await _click(box._polish)
	await _click(box._polish)
	_check(c.count("hour") == 1 and c.dust == 0 and box._polish.disabled and not box._action.disabled,"LEGEND: craft automatically refreshes socket controls")
	await _click(box._action)
	_check(b.lit == {"shell":true} and c.sockets == {"shell":"hour"} and b.left(30) == 16,"LEGEND: socket unlocks only its own origin")
	await _press("switch_language")
	_check(box._switch.text == "Jewel case" and box._action.text == "Unsocket" and box._stars == 1,"LEGEND: language switch preserves the page")
	await _click(atlas._chest)
	_check(atlas._sample.contains("Cooldown") and atlas._sample.contains("Cast") and b.bindings.is_empty(),"LEGEND: proposed form previews new timing without changing the binding")
	await _click(atlas._action)
	_check(atlas._sample.contains("3.96") and b.form_for("thunder_strike") == "echo","LEGEND: preview reflects actual socket path after binding")
	await _click(atlas._close)
	await _drop(main)
	Game.dev_mode = dev
	I18n.set_locale(lang)

func _test_hour_ui() -> void:
	var lang := I18n.current()
	I18n.set_locale("en")
	var main := await _hour_trial()
	var p := _game(main).player
	var ui: CanvasLayer = main.get_node("SkillUI")
	var def := SkillDB.skill("thunder_strike")
	await _press("toggle_skills")
	await _step(5)
	await _mouse_move(ui.bar_slot(0).get_global_rect().get_center())
	var rows := _tooltip_rows(ui)
	_check(rows.has("Cast Time") and rows.get("Cooldown","").begins_with("3.5 s") and ui._tt_arts.text.contains("3.48"),"SAND: forecast and detailed tooltip agree")
	await _press("toggle_skills")
	p.try_cast(0)
	await _step(5)
	var bar: Control = main.get_node("HUD").cast_bar()
	_check(bar.visible and bar.caster == p and is_equal_approx(ui.bar_slot(0).cooldown_total,p.cooldown_time(def)),"SAND: existing cast bar and cooldown mask show both clocks")
	await _drop(main)
	I18n.set_locale(lang)
