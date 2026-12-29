extends "res://tests/harness.gd"
## 表单与外层共用一份草稿。名称、条件选项与数值编辑均测信号及取消，另外检查分页和弹窗边界。
const JOB := "warrioress"

func _wish() -> Dictionary:
	return {"name":"Test","enabled":true,"item":"","slot":"","rarity":"","quality":0,"holes":0,"skill":"","rank":0,"lines":[]}

func _editor(main: Node2D, draft: Dictionary) -> WishEditor:
	var layer := CanvasLayer.new()
	layer.layer = 100
	main.add_child(layer)
	var ui := WishEditor.new()
	ui.bind(draft,JOB)
	ui.position = Vector2(173,130)
	layer.add_child(ui)
	return ui

func _find(ui: WishEditor, word: String) -> void:
	ui._search.text = word
	ui._search.text_changed.emit(word)

func _test_wish_editor_form() -> void:
	var main := await _spawn()
	var row := _wish()
	var ui := _editor(main,row)
	var log := []
	ui.edited.connect(func() -> void: log.append(row.duplicate(true)))
	await _step(2)
	_check(ui.size == Vector2(730,465) and ui.position == Vector2(173,130) and ui._name.text == row.name and ui._buttons.rank.disabled,
		"WISH FORM: embedding at a custom offset and binding before ready preserve size and initial values")
	ui._name.text = "Axe"
	ui._name.text_changed.emit("Axe")
	_check(row.name == "Axe" and log.size() == 1 and log[0].name == "Axe","WISH FORM: text input mutates the same draft before notifying the parent")
	ui.set_field("name","x".repeat(20))
	ui.set_field("name","x".repeat(16))
	_check(row.name.length() == 16 and log.size() == 2,"WISH FORM: names are bounded and unchanged input emits no duplicate edit")
	ui.set_field("item","grove_bow")
	ui.set_field("quality",111)
	ui.set_field("holes",6)
	ui.set_field("rank",1)
	ui.set_field("skill","thunder_strike")
	_check(log.size() == 2 and row.item == "" and row.quality == 0 and row.holes == 0 and row.rank == 0 and row.skill == "",
		"WISH FORM: reject other class equipment, invalid thresholds and skill rank without a skill")
	ui.set_field("slot","weapon")
	ui.set_field("rarity","uncommon")
	ui.set_field("item","iron_sword")
	ui.set_field("quality",105)
	ui.set_field("holes",4)
	_check(row.slot == "weapon" and row.rarity == "uncommon" and row.item == "iron_sword" and row.quality == 105 and row.holes == 4,
		"WISH FORM: an exact item does not remove the other AND constraints")
	ui.choose("skill")
	_find(ui,"moon_hook")
	ui._pick(0)
	ui.choose("rank")
	ui._pick(1)
	_check(row.skill == "moon_hook" and row.rank == 2 and not ui._buttons.rank.disabled,"WISH FORM: choose a linked skill and require two bonus levels")
	var count := log.size()
	ui.choose("skill")
	ui._clear.pressed.emit()
	_check(row.skill.is_empty() and row.rank == 0 and ui._buttons.rank.disabled and log.size() == count+1,"WISH FORM: clearing a skill resets rank in the same edit")
	ui._name.grab_focus()
	_check(ui.cancel() and not ui._name.has_focus() and not ui.cancel(),"WISH FORM: escape releases focus once and then defers to the owner")
	ui.bind({},JOB)
	_check(not ui._form.visible and row.enabled,"WISH FORM: empty selection hides controls and never changes the outer activation flag")
	await _drop(main)

func _test_wish_editor_picker() -> void:
	var main := await _spawn()
	var row := _wish()
	var ui := _editor(main,row)
	var events := []
	ui.edited.connect(func() -> void: events.append(true))
	await _step(2)
	await _mouse_click(ui._buttons.item.get_global_rect().get_center())
	await _step(2)
	_check(ui._dialog.visible and ui._search.has_focus() and ui._dialog.mouse_filter == Control.MOUSE_FILTER_STOP
		and ui._dialog.get_global_rect() == ui.get_global_rect(),"WISH PICKER: a real click opens an input-blocking picker within the embedded editor")
	var jobs := not ui._choices.is_empty()
	for id: String in ui._choices:
		jobs = jobs and GearGoals.allowed(id,JOB)
	_check(jobs and ui._pages() > 1 and "iron_sword" in ui._choices and "grove_bow" not in ui._choices and "iron_scrap" not in ui._choices,
		"WISH PICKER: only equipment eligible for the current character is listed")
	ui.page(1)
	_check(ui._page == 1 and not ui._prev.disabled and ui._options[0].get_global_rect().end.x <= ui.get_global_rect().end.x,
		"WISH PICKER: paging keeps the option grid inside its bounds")
	_find(ui,"iron_sword  unavailable")
	_check(ui._hits.is_empty() and ui._page == 0 and not ui._options[0].visible,"WISH PICKER: all search words are required, resetting the page")
	_find(ui,"IRON_SWORD　weapon")
	ui.bind(row,JOB)
	_check(ui._hits.size() == 1 and ui._choices[ui._hits[0]] == "iron_sword" and ui._dialog.visible and ui._search.has_focus(),
		"WISH PICKER: case-insensitive search and full-width spaces survive a parent refresh")
	await _mouse_click(ui._options[0].get_global_rect().get_center())
	await _step(2)
	_check(row.item == "iron_sword" and events.size() == 1 and not ui._dialog.visible and not ui._search.has_focus(),
		"WISH PICKER: a searched result resolves the real id and releases text input")
	ui.choose("quality")
	ui.page(1)
	ui._pick(8)
	_check(row.quality == 90,"WISH PICKER: the final page exposes the lower quality boundary")
	ui.choose("quality")
	ui._pick(0)
	_check(row.quality == 110,"WISH PICKER: the first option reaches the upper quality boundary")
	ui.choose("holes")
	ui._pick(4)
	_check(row.holes == 5 and ui._buttons.holes.text.contains("5"),"WISH PICKER: require five opened sockets")
	var before := row.duplicate(true)
	ui.choose("item")
	_find(ui,"bell_axe")
	_check(ui.cancel() and not ui._dialog.visible and row == before,"WISH PICKER: cancel discards an unfinished search")
	ui.choose("skill")
	var mage := _wish()
	ui.bind(mage,"sorceress")
	_check(not ui._dialog.visible and not ui._search.has_focus(),"WISH PICKER: a new draft closes the previous selector even for an equal-looking row")
	ui.choose("skill")
	_check("thunder_strike" in ui._choices and "moon_hook" not in ui._choices,"WISH PICKER: skill associations switch with the class")
	ui.blur()
	await _drop(main)

func _test_wish_editor_lines() -> void:
	var main := await _spawn()
	var row := _wish()
	var ui := _editor(main,row)
	var events := []
	ui.edited.connect(func() -> void: events.append(row.duplicate(true)))
	ui.choose("stat")
	_check(ui._pages() > 1 and ui._choices.size() == LootFilter.stat_choices().size(),"WISH LINES: every tracked stat is available through the paged picker")
	_find(ui,"art_echo")
	ui._pick(0)
	_check(row.lines == [{"stat":"art_echo","min":0,"tier":0,"perfect":false}] and events.size() == 1
		and ui._lines[0].stat.text.begins_with(GearWish.stat_title("art_echo",JOB)),"WISH LINES: choose a class-aware affix before adding its row")
	if row.lines.is_empty():
		await _drop(main)
		return
	ui.choose("stat")
	_find(ui,"art_echo")
	ui._pick(0)
	_check(ui._dialog.visible and ui._options[0].disabled and row.lines.size() == 1 and events.size() == 1,"WISH LINES: duplicated stats cannot be selected a second time")
	ui.cancel()
	ui.choose("min",0)
	var invalid := true
	for bad: String in ["","-1","4.5","100000","1a","2 4"]:
		ui._number.text = bad
		ui._submit_number()
		invalid = invalid and ui._dialog.visible and ui._confirm.disabled and row.lines[0].min == 0
	_check(invalid and events.size() == 1,"WISH LINES: reject negatives, fractional values, text and six-digit numbers without changing the draft")
	ui._number.text = "99999"
	ui._adjust(1)
	ui._submit_number()
	_check(row.lines[0].min == 99999 and events.size() == 2,"WISH LINES: numeric adjustment stops at the configured ceiling")
	ui.choose("min",0)
	ui._number.text = "18"
	ui.cancel()
	_check(row.lines[0].min == 99999 and events.size() == 2,"WISH LINES: numeric cancellation retains the previous threshold")
	ui.choose("min",0)
	ui._clear.pressed.emit()
	_check(row.lines[0].min == 0,"WISH LINES: clearing the roll limit preserves the affix")
	ui.set_field("min",31,0)
	ui.choose("tier",0)
	ui._pick(2)
	ui._lines[0].perfect.pressed.emit()
	_check(row.lines[0] == {"stat":"art_echo","min":31,"tier":3,"perfect":true},"WISH LINES: minimum, tier and perfect are independent conditions on the same roll")
	ui.set_field("stat","hp")
	ui.set_field("stat","mp")
	var before := events.size()
	ui.set_field("stat","str")
	ui.set_field("stat","hp",0)
	ui.set_field("min",100000,0)
	ui.set_field("tier",4,0)
	ui.choose("stat")
	_check(not ui._dialog.visible and row.lines.size() == 3 and ui._add.disabled and events.size() == before and row.lines[0].stat == "art_echo",
		"WISH LINES: at most three distinct bounded affixes survive direct and visual edits")
	ui.choose("stat",0)
	_find(ui,"windsteel")
	ui.cancel()
	ui.set_field("stat","attack_speed",0)
	_check(row.lines[0] == {"stat":"attack_speed","min":31,"tier":3,"perfect":true},"WISH LINES: changing a stat retains that row's explicit thresholds")
	ui.remove_line(1)
	_check(row.lines.size() == 2 and row.lines[1].stat == "mp" and not ui._add.disabled and not ui._lines[2].stat.visible,
		"WISH LINES: deletion closes the gap and enables another condition")
	await _drop(main)
