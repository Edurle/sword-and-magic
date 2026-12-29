extends "res://tests/harness.gd"
## 结算只读清单。特意使用同名不同格与乱序勾选，处理后即使原背包不再有这件装备也能核对。

func _batch() -> Dictionary:
	return {"picks":{}, "slots":{}, "materials":{}, "locked":0, "stored":0, "salvaged":0}

func _put(plan: Dictionary, action: String, slot: int, quality := 101, id := "knight_blade") -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	piece.quality = quality
	if id == "knight_blade":
		piece.affixes = [{"id":"art_edge", "value":2, "locked":false}]
	plan.picks[piece] = action
	plan.slots[piece] = slot
	plan[{"lock":"locked", "store":"stored", "salvage":"salvaged"}[action]] += 1
	return piece

func _view(plan: Dictionary) -> LootReview:
	var view := LootReview.new()
	view.position = Vector2(64, 94)
	view.present(plan, "Future")
	add_child(view)
	return view

func _test_loot_review_plan() -> void:
	var plan := _batch()
	var locked := _put(plan, "lock", 0)
	var stored := _put(plan, "store", 1)
	var late := _put(plan, "salvage", 24, 105)
	var early := _put(plan, "salvage", 23, 102)
	var snapshot := early.to_save()
	plan.materials = {"iron_scrap":[3, 8], "element_shard":[2, 2], "heart_briar":[0, 1]}
	var view := _view(plan)
	await _step(2)
	_check(view.size == Vector2(1080, 500) and view._rows.size() == 4 and view._materials.size() == 3,
		"Review: the fixed inset accepts a plan before entering the scene")
	_check(view._pieces == [early, late, stored, locked] and view._rows[0].piece == early and view._rows[2].action == "store"
		and view._rows[3].action == "lock", "Review: destructive items come first and each group uses the original bag order")
	_check(view._rows[0].title == view._rows[1].title and view._rows[0].place == "Bag · Page 1 · Slot 24" and view._rows[1].place == "Bag · Page 2 · Slot 1"
		and view._rows[0].detail.contains("102%") and view._rows[1].detail.contains("105%"), "Review: identical names keep their original page, slot and quality")
	var affix := GearDB.affix_caption(early.affixes[0], early.def)
	_check(not affix.is_empty() and view._tips[0].tooltip_text.contains(affix) and view._tips[0].tooltip_text.contains("Slot 24"),
		"Review: the full tooltip uses the selected piece's actual affix and position")
	_check(view._counts == [1, 1, 2] and view._actions.lock == "Favorite & lock" and view._actions.store == "Store in vault" and view._actions.salvage == "Disassemble"
		and view._destination == "Future" and view._warning == "Salvage is permanent", "Review: all three actions, the destination and irreversible warning are explicit")
	_check(view._material_title == "Materials preview" and view._materials[0].def.id == "iron_scrap" and view._materials[0].amount == "3–8"
		and view._materials[1].amount == "2" and view._materials[2].amount == "0–1", "Review: fixed, ranged and optional outputs remain distinguishable")
	_check(not view._next.visible and not view._mat_prev.visible and not view._tips[4].visible and early.to_save() == snapshot and not locked.favorite,
		"Review: a short preview has no unused controls or inventory side effects")
	I18n.set_locale("zh_CN")
	view.retranslate()
	_check(view._warning == "分解后无法恢复" and view._rows[1].place.contains("第 2 页第 1 格") and view._actions.store == "存入共享仓库"
		and view._materials[0].name == I18n.t(ItemDB.item("iron_scrap").display_name) and view._destination == "Future",
		"Review: retranslation updates gear, warning and materials without translating the supplied tab name")
	I18n.set_locale("en")
	var safe := _batch()
	_put(safe, "lock", 3)
	view.present(safe, "Not a destination")
	_check(view._destination.is_empty() and view._warning.is_empty() and view._notice == "Only the listed gear will change."
		and view._empty == "No gear selected for salvage.", "Review: locking alone shows no destination, salvage warning or predicted rewards")
	var white := _put(safe, "lock", 4, 100, "training_sword")
	white.socket_capacity = 5
	var epic := _put(safe, "lock", 5, 0, "trophy_forest_trail")
	epic.epic_roll = EpicMarks.bounds(epic.def).y
	view.present(safe, "")
	var mark := EpicMarks.describe(epic.def, epic.epic_roll)
	_check(view._rows[1].detail.contains("5 sockets") and not mark.is_empty() and view._tips[2].tooltip_text.contains(mark),
		"Review: sealed capacity and the actual epic mark are visible before confirmation")
	view.queue_free()
	await _step(1)

func _test_loot_review_receipt() -> void:
	var plan := _batch()
	var lost := _put(plan, "salvage", 28)
	_put(plan, "store", 3)
	_put(plan, "lock", 7)
	plan.materials = {"iron_scrap":[4, 9], "element_shard":[0, 1]}
	var receipt := {"got":{"iron_scrap":6}}
	var view := _view(plan)
	view.present(plan, "Garden", receipt)
	await _step(2)
	_check(view._materials.size() == 1 and view._materials[0].amount == "6" and view._material_title == "Materials received",
		"Receipt: only realized drops are shown, never a preview-only reward or its range")
	_check(view._actions.lock == "Favorited" and view._actions.store == "In vault" and view._actions.salvage == "Salvaged"
		and view._title == "Processed gear" and view._notice == "All listed actions are complete." and view._warning.is_empty(),
		"Receipt: the action labels and notice confirm completion with no pending destruction warning")
	_check(view._rows[0].piece == lost and view._rows[0].place == "Original bag · Page 2 · Slot 5" and view._destination == "Garden",
		"Receipt: the former bag address cannot be mistaken for a current item location")
	view.present(plan, "Garden", {"got":{}})
	_check(view._materials.is_empty() and view._empty == "No materials recovered.", "Receipt: a zero roll cannot show forecast materials")
	var safe := _batch()
	_put(safe, "store", 6)
	view.present(safe, "Books", {"got":{}})
	_check(view._empty == "No gear was salvaged." and view._destination == "Books", "Receipt: a storage-only run is distinct from an empty salvage roll")
	view.present(plan, "Garden", receipt)
	view.clear_review()
	_check(view._pieces.is_empty() and view._plan.is_empty() and view._receipt.is_empty() and view._shelf.is_empty() and view._rows.is_empty()
		and view._materials.is_empty() and view._amounts.is_empty() and view._tips[0].tooltip_text.is_empty() and not view._tips[0].visible,
		"Receipt: closing releases item references, material data and recycled tooltips")
	_check(plan.picks.size() == 3 and plan.slots[lost] == 28 and receipt.got == {"iron_scrap":6},
		"Receipt: closing never clears the owner's transaction dictionary")
	view.queue_free()
	await _step(1)

func _click(b: Button) -> void:
	await _mouse_click(b.get_global_rect().get_center())
	await _step(2)

func _test_loot_review_pages() -> void:
	var plan := _batch()
	for i in 120:
		_put(plan, "lock", i + 1)
	var first := _put(plan, "salvage", 0)
	plan.materials = {"iron_scrap":[1, 3], "element_shard":[0, 2], "soul_essence":[0, 1], "slime_jelly":[1, 1], "ogre_tusk":[0, 5]}
	var view := _view(plan)
	await _step(2)
	var children := view.get_child_count()
	_check(view._rows.size() == LootReview.PAGE and view._rows[0].piece == first and view._pages == 21 and view._first.disabled
		and view._materials.size() == 4 and view._mat_pages == 2 and view._mat_prev.disabled, "Review pages: only the first visible page of each list is populated")
	await _click(view._next)
	_check(view._counts == [120, 0, 1] and view._page == 1 and view._mat_page == 0 and view._rows[0].place.contains("Slot 7") and not view._warning.is_empty(),
		"Review pages: danger remains visible after paging away from the destructive rows")
	await _click(view._mat_next)
	_check(view._mat_page == 1 and view._mat_next.disabled and view._materials.size() == 1 and view._materials[0].def.id == "ogre_tusk"
		and view._materials[0].amount == "0–5" and view._page == 1, "Review pages: the independent material pager addresses the last reward")
	await _click(view._last)
	_check(view._page == 20 and view._rows.size() == 1 and view._next.disabled and view._rows[0].place == "Bag · Page 6 · Slot 1"
		and not view._tips[1].visible and view._tips[1].tooltip_text.is_empty() and view._mat_page == 1,
		"Review pages: the tail clears hidden tooltips and leaves the material page unchanged")
	await _mouse_wheel(view._tips[0].get_global_rect().get_center(), false)
	_check(view._page == 19 and view._mat_page == 1, "Review pages: the wheel over equipment only changes the item page")
	await _mouse_wheel(view.global_position + LootReview.YIELDS.get_center(), false)
	_check(view._page == 19 and view._mat_page == 0, "Review pages: the wheel over materials only changes the material page")
	await _click(view._prev)
	_check(view._page == 18, "Review pages: previous button decrements by one page")
	await _click(view._first)
	_check(view._page == 0 and view._prev.disabled and view._rows[0].piece == first, "Review pages: return to the first selected piece")
	view.turn(10)
	view.turn(9, true)
	view.retranslate()
	_check(view._page == 10 and view._mat_page == 1 and view.get_child_count() == children,
		"Review pages: retranslation preserves both pages and reuses the same controls")
	view.present(plan, "Future", {"got":{"soul_essence":1}})
	_check(view._page == 0 and view._mat_page == 0 and view._mat_pages == 1 and not view._mat_next.visible and view._materials[0].amount == "1",
		"Review pages: presenting the receipt resets both page positions and removes stale paging controls")
	view.queue_free()
	await _step(1)
