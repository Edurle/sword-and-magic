extends "res://tests/harness.gd"
## 直接点结果区的真实按钮。重复命中都是实物引用，数量压力不需要构造几万套装备。
const JOB := "warrioress"

func _result() -> WishResults:
	var view := WishResults.new()
	view.position = Vector2(42, 72)
	add_child(view)
	return view

func _record(piece: ItemStack, src: String, index: int, tag := "") -> Dictionary:
	return {"piece":piece, "source":src, "index":index, "tag":tag}

func _report() -> Dictionary:
	return {"rule":{"quality":100, "lines":[{"stat":"art_edge", "min":1, "perfect":false, "tier":0}]},
		"owned":[], "sources":[], "possible":2, "town":true, "vault":true}

func _item(quality: int) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item("knight_blade"))
	piece.affixes = [{"id":"art_edge", "value":2, "locked":false}]
	piece.quality = quality
	return piece

func _click(control: Control) -> void:
	await _mouse_click(control.get_global_rect().get_center())
	await _step(2)

func _test_wish_results_owned() -> void:
	var view := _result()
	var inspected: Array[ItemStack] = []
	view.inspect.connect(func(piece: ItemStack) -> void: inspected.append(piece))
	var report := _report()
	var sword := _item(105)
	var last := _item(108)
	var saved := sword.to_save()
	var entry := _record(sword, "bag", 25)
	report.owned.resize(12001)
	report.owned.fill(entry)
	report.owned[1] = _record(_item(102), "worn", -1)
	report.owned[2] = _record(_item(104), "vault", 58, "For later")
	report.owned[-1] = _record(last, "bag", 211)
	view.present(report, JOB)
	await _step(3)
	var size_before := view.get_child_count()
	var details := GearWish.describe(sword, report.rule, JOB)
	_check(view._tab == 0 and view._rows.size() == WishResults.PAGE and view._pages == 2401 and view._prev.disabled and view._last.visible,
		"Wish: over twelve thousand hits allocate just the visible page")
	_check(not details.is_empty() and details.contains("105") and details.contains("2") and view._rows[0].detail == details and view._tips[0].tooltip_text.contains(details),
		"Wish: the actual skill bonus and item quality share the matching rule's summary and full tooltip")
	_check(view._rows[0].place.contains("Page 2") and view._rows[0].place.contains("Slot 2") and view._rows[1].tag == "Equipped"
		and view._rows[2].tag == "For later" and view._rows[2].place.contains("59"), "Wish: actual bag coordinates, equipped state and chest tab identify each instance")
	_check(view._actions[0].is_visible_in_tree() and not view._actions[1].visible and not view._actions[2].visible, "Wish: only gear in this character's bag offers a comparison")
	await _click(view._actions[0])
	view._activate(1)
	view._activate(2)
	_check(inspected == [sword] and sword.to_save() == saved, "Wish: comparison emits the original item once without changing or equipping it")
	await _click(view._last)
	_check(view._page == 2400 and view._rows.size() == 1 and view._next.disabled and not view._actions[1].visible and view._tips[1].tooltip_text.is_empty(),
		"Wish: jumping to the last page clears old controls, actions and hidden tooltips")
	await _click(view._actions[0])
	_check(inspected == [sword, last] and view._rows[0].detail.contains("108") and view.get_child_count() == size_before,
		"Wish: recycled actions address the last physical item, not a same-name copy on page one")
	await _click(view._first)
	await _mouse_wheel(view._tips[0].get_global_rect().get_center())
	_check(view._page == 1, "Wish: first and wheel navigation work over the item text itself")
	await _click(view._prev)
	_check(view._page == 0 and view._first.disabled, "Wish: previous stops at the first page")
	I18n.set_locale("zh_CN")
	view.retranslate()
	_check(view._rows[0].place.contains("第 2 页第 2 格") and view._tabs[0].text.contains("已拥有") and view._actions[0].text == "对比"
		and view._rows[0].detail == GearWish.describe(sword, report.rule, JOB), "Wish: Chinese coordinates, values, tabs and buttons refresh together")
	var lines := view._wrap("神锋攻击技能等级 +2 · 攻击速度 +10% · 技能伤害 +13% · 底材品质 105% · 额外攻击效果 +33%")
	_check(lines.size() > 1 and lines.size() <= 3, "Wish: compound rolls wrap within their row")
	view.queue_free()
	await _step(1)
	I18n.set_locale("en")

func _test_wish_results_sources() -> void:
	var view := _result()
	var routes := []
	view.locate.connect(func(id: String, stage: String, tier: int) -> void: routes.append([id, stage, tier]))
	var report := _report()
	for i in 7:
		report.sources.append({"def":ItemDB.item("iron_sword" if i < 5 else "trophy_forest_trail"),
			"stage":"forest_trail", "tier":i % 4, "reachable":i == 0, "other":3 if i == 0 else 0})
	view.present(report, JOB)
	await _step(2)
	_check(view._empty == "No matching equipment" and view._suggestion.contains("Where to farm"), "Wish: an empty owned list points to the matching base drops")
	await _click(view._tabs[1])
	_check(view._tab == 1 and view._pages == 2 and view._rows.size() == 5 and view._notice.contains("not guaranteed"),
		"Wish: sources distinguish a possible base drop from an exact promised affix combination")
	_check(view._rows[0].status == "Available now" and view._rows[1].status == "Locked" and view._rows[0].entry.other == 3
		and view._rows[0].place == I18n.t(WorldDB.dungeon("forest_trail").display_name) and view._rows[1].detail.contains(I18n.t(WorldDB.difficulty(1).display_name)),
		"Wish: source rows retain stage, difficulty, other routes and whether the player can enter")
	await _click(view._actions[0])
	await _click(view._actions[1])
	await _click(view._next)
	await _click(view._actions[0])
	_check(routes == [["iron_sword", "forest_trail", 0], ["iron_sword", "forest_trail", 1], ["trophy_forest_trail", "forest_trail", 1]],
		"Wish: both locked and unlocked catalog actions send the right base, dungeon and tier after paging")
	await _click(view._tabs[0])
	_check(view._rows.is_empty() and not view._actions[0].visible and view._page == 0, "Wish: leaving a route page hides every stale action")
	await _click(view._tabs[1])
	_check(view._page == 1 and view._actions[0].text == "Gear catalog", "Wish: the source tab remembers its own page")
	view.present(_report(), JOB)
	_check(view._tab == 0 and view._page == 0 and view._rows.is_empty() and view._last.disabled, "Wish: a fresh query resets both pagers")
	view.queue_free()
	await _step(1)

func _test_wish_results_empty() -> void:
	var view := _result()
	var report := _report()
	report.town = false
	report.vault = false
	view.present(report, JOB)
	_check(view._notice.contains("Visit town") and not view._suggestion.is_empty(), "Wish: outside town the results explain why the chest is absent")
	report.town = true
	view.present(report, JOB)
	_check(view._notice.contains("Storage unavailable"), "Wish: chest read failure differs from an empty chest")
	report.vault = true
	view.present(report, JOB)
	_check(view._notice.contains("Shared chest"), "Wish: the chest is only included after a successful read")
	view.select_tab(1)
	_check(view._empty.contains("No recorded drops") and view._suggestion.contains("catalog"), "Wish: feasible bases without a route point to other acquisition methods")
	report.possible = 0
	view.present(report, JOB)
	view.select_tab(1)
	_check(view._empty.contains("No base can roll") and view._suggestion.contains("fewer affixes"), "Wish: impossible combinations recommend relaxing the search")
	report.owned.append(_record(_item(108), "bag", 54))
	view.present(report, JOB)
	view.clear_results()
	_check(not report.is_empty() and report.get("owned", []).size() == 1 and view._report.is_empty() and view._job.is_empty()
		and view._rows.is_empty() and not view._actions[0].visible and view._tips[0].tooltip_text.is_empty(),
		"Wish: closing drops all view references and preserves the caller's original report")
	_check(view._rows.is_empty() and view._empty.is_empty() and view._notice.is_empty(), "Wish: clearing the report also clears stale explanations")
	view.queue_free()
	await _step(1)
