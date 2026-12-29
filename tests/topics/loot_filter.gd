extends "res://tests/harness.gd"
## 筛选不碰随机流。分别验证词条上限和职业指向、旧档兼容、真实地面、设置草稿与输入焦点。
const NONE := {"rarities":[],"holes":0,"tier":0,"quality":0,"perfect":false,"special":false,"skills":[],"stats":[],"hide":false}
const JOB := "warrioress"

class CountFilter extends LootFilter:
	var calls := 0

	func reason(stack: ItemStack, job: String) -> String:
		calls += 1
		return super(stack,job)

func _only(picks: Dictionary) -> Dictionary:
	var rules := NONE.duplicate(true)
	rules.merge(picks,true)
	return rules

func _gear(id: String, key := "", value := 0) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	if not key.is_empty():
		piece.affixes.append({"id":key,"value":value,"locked":false})
	return piece

func _test_loot_filter_rules() -> void:
	var f := LootFilter.new()
	var white := _gear("training_sword")
	var blue := _gear("iron_sword","windsteel",7)
	var purple := _gear("knight_blade","art_echo",30)
	white.sockets = ["","","","",""]
	_check(not f.hiding() and f.reason(white,JOB) == I18n.f("%d sockets",[5]) and f.reason(blue,JOB).is_empty(),
		"FILTER: five open sockets stand out without hiding ordinary gear")
	_check(f.reason(purple,JOB) == I18n.f("Special · %s",[ItemDB.stat_name("art_echo")]) and not f.reason(_gear("bell_axe"),JOB).is_empty(),
		"FILTER: special affixes and high rarities are recognized out of the box")
	blue.quality = 108
	_check(f.reason(blue,JOB) == I18n.f("Stock · %d%%",[108]),"FILTER: high stock quality has a concrete reason")
	white.sockets.resize(3)
	white.socket_capacity = 5
	_check(not f.reason(white,JOB).is_empty(),"FILTER: a temporarily sealed socket still counts toward the opened capacity")
	f.apply_save(_only({"holes":4,"quality":105}))
	white.socket_capacity = 0
	white.quality = 104
	_check(f.reason(white,JOB).is_empty(),"FILTER: low socket count and quality do not match")
	white.sockets.append("")
	_check(not f.reason(white,JOB).is_empty(),"FILTER: thresholds are inclusive alternatives")
	white.sockets.clear()
	white.quality = 105
	_check(not f.reason(white,JOB).is_empty(),"FILTER: a quality match needs no sockets")
	f.apply_save(_only({"rarities":["uncommon"]}))
	_check(not f.reason(blue,JOB).is_empty() and f.reason(purple,JOB).is_empty() and f.reason(_gear("bell_axe"),JOB).is_empty(),
		"FILTER: rarity selection is exact, never a floor")
	f.apply_save(_only({"tier":3}))
	blue.affixes[0].value = 8
	purple.affixes[0].value = 48
	_check(f.reason(blue,JOB).is_empty() and f.reason(purple,JOB) == I18n.f("Tier %d affix",[3]),"FILTER: capped blue is T2 while purple can reach T3")
	f.apply_save(_only({"perfect":true}))
	_check(not f.reason(blue,JOB).is_empty(),"FILTER: a perfect blue uses the blue ceiling")
	blue.affixes[0].value -= 1
	purple.legacy_roll = true
	_check(f.reason(blue,JOB).is_empty() and f.reason(purple,JOB).is_empty(),"FILTER: no false perfect flag on a near miss or legacy line")
	var epic := _gear("trophy_forest_trail")
	epic.epic_roll = EpicMarks.bounds(epic.def).y
	_check(f.reason(epic,JOB) == I18n.f("Perfect · %s",[EpicMarks.title(epic.def)]),"FILTER: max exclusive epic rolls count without a normal affix")
	epic.epic_roll -= 1
	_check(f.reason(epic,JOB).is_empty(),"FILTER: an almost perfect exclusive is not a perfect roll")
	f.apply_save(_only({"stats":["attack_speed"]}))
	_check(f.reason(blue,JOB) == I18n.f("Affix · %s",[ItemDB.stat_name("attack_speed")]) and f.reason(_gear("iron_sword"),JOB).is_empty(),
		"FILTER: watched stat uses the rolled affix rather than the item's fixed bonus")
	f.apply_save(_only({"skills":["moon_hook","shoulder_check"],"stats":["art_echo"]}))
	_check(f.reason(purple,JOB) == I18n.f("Skill · %s",[I18n.t(SkillDB.skill("moon_hook").display_name)])
		and f.reason(purple,"sorceress") == I18n.f("Affix · %s",[ItemDB.stat_name("art_echo")]),"FILTER: class-specific skill mapping outranks the watched stat")
	_check(not f.reason(_gear("bell_axe"),JOB).is_empty() and f.reason(_gear("bell_axe"),"archer").is_empty()
		and not f.reason(_gear("fault_focus"),JOB).is_empty(),"FILTER: item techniques and altered skills match their own class only")
	var choices := LootFilter.skill_choices(JOB)
	_check("moon_hook" in choices and "shoulder_check" in choices and "thunder_strike" not in choices
		and "thunder_strike" in LootFilter.skill_choices("sorceress"),"FILTER: choices are derived from each class's actual gear skills")
	f.apply_save(_only({"rarities":["common","uncommon","rare","unique","epic","legendary"]}))
	_check(f.reason(null,JOB).is_empty() and f.reason(_gear("iron_scrap"),JOB).is_empty(),"FILTER: material stacks and empty cells have no equipment reason")

func _test_loot_filter_save() -> void:
	var f := LootFilter.new()
	_check(f.to_save().is_empty() and LootFilter.sanitize({},PackedStringArray()).is_empty(),"FILTER SAVE: default rules leave old saves untouched")
	var settings := _only({"hide":true,"skills":["moon_hook"],"stats":["art_edge"],"tier":2,"quality":110,"holes":3,"rarities":["common"]})
	var issues := PackedStringArray()
	var saved := LootFilter.sanitize(JSON.parse_string(JSON.stringify(settings)),issues)
	_check(saved == settings and saved.tier is int and issues.is_empty(),"FILTER SAVE: normalize JSON numbers and keep disabled conditions")
	f.apply_save(settings)
	var snapshot := f.to_save()
	settings.stats.clear()
	snapshot.skills.clear()
	_check(f.hiding() and f.to_save() == saved,"FILTER SAVE: settings and serialized lists are independent copies")
	var revision := f.revision
	f.apply_save(saved)
	_check(f.revision == revision,"FILTER SAVE: reapplying identical rules does not invalidate the ground cache")
	var ok := true
	for invalid: Variant in [null,[],{"hide":3},{"extra":"?"},{"quality":true},{"quality":111},{"tier":2.5},{"holes":2},{"rarities":"rare"},
			{"skills":["unknown"]},{"stats":["bad"]},{"rarities":["epic","epic"]},{"stats":[false]},{"special":0}]:
		issues.clear()
		var result := LootFilter.sanitize(invalid,issues)
		ok = ok and not issues.is_empty() and not result.get("hide",false)
	_check(ok,"FILTER SAVE: invalid types, thresholds, unknown ids and duplicates fail visibly")
	issues.clear()
	var recovered := LootFilter.sanitize({"hide":true,"skills":["moon_hook","unknown"],"stats":["art_echo"]},issues)
	_check(not recovered.get("hide",true) and recovered.get("skills") == ["moon_hook"] and recovered.get("stats") == ["art_echo"] and not issues.is_empty(),
		"FILTER SAVE: retain valid preferences but stop hiding after recovery")
	f.apply_save({})
	_check(f.to_save().is_empty() and f.revision > revision,"FILTER SAVE: switching to a default character clears previous choices")
	var main := await _spawn_main()
	var p := _player(main)
	var old := p.to_save()
	p.loot_filter.apply_save(saved)
	var custom := p.to_save()
	p.apply_save(old)
	_check(not old.has("loot_filter") and custom.get("loot_filter") == saved and p.loot_filter.to_save().is_empty(),
		"FILTER SAVE: character payload omits defaults and resets on legacy load")
	p.apply_save(custom)
	_check(p.loot_filter.to_save() == saved,"FILTER SAVE: character restores the complete selection")
	await _drop(main)

func _test_loot_filter_ground() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var room := _room(main)
	var at := Vector2(530,480)
	p.reset(at)
	var counter := CountFilter.new()
	p.loot_filter = counter
	var ordinary := _gear("training_sword")
	var wanted := _gear("iron_sword","windsteel",8)
	var plain := GroundItem.place(room.world,room.arena,at,ordinary,true)
	var blue := GroundItem.place(room.world,room.arena,at+Vector2(32,0),wanted,true)
	var discarded := GroundItem.place(room.world,room.arena,at+Vector2(250,0),_gear("training_sword"))
	var material := GroundItem.place(room.world,room.arena,at+Vector2(360,0),_gear("iron_scrap"),true)
	var gold := GroundGold.place(room.world,room.arena,at+Vector2(470,0),8)
	var labels := plain.labels
	await _step(3)
	_check(p.nearest_item() == plain and plain.visible and blue.visible and not blue.watch_reason.is_empty()
		and labels.card_for(blue).get("reason") == blue.watch_reason,"FILTER GROUND: normal pickup stays nearest while marked loot carries its reason")
	var before := counter.calls
	for i in 5:
		p.nearest_item()
		labels.layout(Rect2(i,0,1280,720))
	_check(before > 0 and counter.calls == before,"FILTER GROUND: moving the camera or checking reach never scans the same affixes twice")
	p.loot_filter.apply_save(_only({"hide":true,"stats":["attack_speed"]}))
	_check(p.nearest_item() == blue and not p._store_drop(plain) and plain.stack == ordinary and not plain.is_queued_for_deletion(),
		"FILTER GROUND: hidden equipment cannot slip through pickup or collect-all before the next frame")
	await _step(3)
	_check(not plain.visible and not plain.highlighted and labels.card_for(plain).is_empty() and blue.highlighted and blue.visible
		and not labels.card_for(blue).is_empty(),"FILTER GROUND: hidden icon and label release the pickup key to visible loot")
	_check(discarded.visible and material.visible and gold.visible and not labels.card_for(discarded).is_empty() and not labels.card_for(material).is_empty()
		and not labels.card_for(gold).is_empty(),"FILTER GROUND: hand drops, materials and gold never disappear")
	_check(p.try_pick_up() and blue.is_queued_for_deletion() and not p.try_pick_up() and plain.stack == ordinary,
		"FILTER GROUND: the actual button collects only matching equipment")
	p.loot_filter.apply_save({})
	await _step(3)
	_check(plain.visible and plain.highlighted and p.nearest_item() == plain and not labels.card_for(plain).is_empty()
		and plain.stack == ordinary,"FILTER GROUND: reveal the very same item without rerolling or respawning")
	p.loot_filter.apply_save(_only({"hide":true,"skills":["moon_hook"]}))
	p.class_id = JOB
	var class_drop := GroundItem.place(room.world,room.arena,at+Vector2(-120,0),_gear("knight_blade","art_edge",1),true)
	await _step(2)
	var shown := class_drop.visible and not class_drop.watch_reason.is_empty()
	var original := I18n.current()
	var label := class_drop.watch_reason
	var next := "zh_CN" if original != "zh_CN" else "en"
	I18n.set_locale(next)
	await _step(3)
	_check(class_drop.watch_reason != label and class_drop.watch_reason == p.loot_filter.reason(class_drop.stack,JOB),
		"FILTER GROUND: stationary loot reasons follow locale changes")
	I18n.set_locale(original)
	await _step(3)   # 先完成语言刷新，下一次重判只能由职业变化触发。
	p.class_id = "sorceress"
	await _step(3)
	_check(shown and not class_drop.visible,"FILTER GROUND: a class change invalidates even stationary loot away from the player")
	var burst := GroundItem.scatter(room.world,room.arena,at,[_gear("training_sword")])
	_check(not burst[0].visible and burst[0].dropped,"FILTER GROUND: fresh scatter respects filtering from the first frame")
	await _drop(main)

func _test_loot_filter_panel() -> void:
	var main := await _spawn_main()
	var p := _player(main)
	var ui := LootFilterPanel.new()
	main.add_child(ui)
	var events := []
	ui.changed.connect(func() -> void: events.append("changed"))
	ui.closed.connect(func() -> void: events.append("closed"))
	ui.open(_game(main))
	_check(ui.visible and ui._tab == 0 and ui._modes[0].button_pressed and ui._values[0].button_pressed,"FILTER UI: default thresholds and display mode are visible")
	ui.clear_rules()
	ui._mode(1)
	ui.adjust(0,1)
	ui.cancel()
	_check(events == ["closed"] and p.loot_filter.to_save().is_empty() and not ui.visible,"FILTER UI: cancellation leaves no edited state")
	events.clear()
	ui.open(_game(main))
	ui.clear_rules()
	ui.select_tab(1)
	ui._pick(0)
	ui.select_tab(2)
	ui._pick(0)
	ui.page(1)
	var page_ok := ui._page == 1 and ui._picks[0].text.begins_with(ItemDB.stat_name(ui._stats[15]))
	ui.select_tab(0)
	ui._mode(1)
	ui.adjust(0,-1)
	ui.adjust(1,-1)
	ui.adjust(2,-1)
	ui.apply()
	var saved := p.loot_filter.to_save()
	_check(page_ok and saved.get("quality") == 110 and saved.get("tier") == 3 and saved.get("holes") == 5 and saved.get("hide",false)
		and saved.skills.size() == 1 and saved.stats.size() == 1 and events == ["changed","closed"],"FILTER UI: tabs, pagination, selection and limits share one draft and one confirmation")
	ui.open(_game(main))
	ui.restore_defaults()
	ui.apply()
	_check(p.loot_filter.to_save().is_empty(),"FILTER UI: restore defaults re-enables ordinary loot")
	p.inventory.add(ItemDB.item("iron_sword"),530)
	ui.open(_game(main))
	ui.clear_rules()
	_check(ui._cursor > 0 and ui._cursor < ui._samples.size(),"FILTER UI: a large preview yields between batches")
	ui._toggle("rarities","uncommon")
	await _step(5)
	_check(ui._cursor == ui._samples.size() and ui._hits >= 530 and ui._matches.size() == 3,"FILTER UI: a new draft supersedes any partial results")
	ui.cancel()
	var edit := LineEdit.new()
	main.add_child(edit)
	edit.grab_focus()
	await _step(1)
	var origin := p.global_position
	Input.action_press("move_right")
	Input.action_press("attack")
	Input.action_press("jump")
	await _step(3)
	_check(p.global_position == origin and not p.is_airborne() and p.state != Entity.State.ATTACK and not p.input_locked,
		"FILTER UI: typing cannot attack, jump or move the player and leaves no sticky input lock")
	Input.action_release("jump")
	Input.action_release("attack")
	edit.release_focus()
	await _step(3)
	_check(p.global_position.x > origin.x,"FILTER UI: movement resumes when the text field releases focus")
	await _drop(main)
