extends "res://tests/harness.gd"
## 直接操作工坊控件，验证两段确认、撤回、原件变化、跨部位转移和装备生效。
func _sample(id: String, attrs: Dictionary) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	piece.quality = 103
	for key: String in attrs:
		var entry := GearDB.affix_entry(key)
		var span := GearDB.roll_range(entry,piece.def)
		piece.affixes.append({"id":key,"value":clampi(attrs[key],span.x,span.y),"locked":false})
	return piece

func _blue() -> ItemStack:
	var blue := _sample("iron_sword",{"windsteel":7,"blue_heartwood":0,"blue_rhythm":6})
	blue.affixes[0].locked = true
	return blue

func _donor() -> ItemStack:
	return _sample("knight_blade",{"pact_split":68,"art_crit":45,"sword_dance":4})

func _ring() -> ItemStack:
	return _sample("falcon_ring",{"surge_chain":88,"glint":2})

func _fund(inv: Inventory) -> void:
	inv.add_gold(9600)
	inv.add(ItemDB.item("iron_scrap"),80)
	inv.add(ItemDB.item("element_shard"),60)
	inv.add(ItemDB.item("soul_essence"),8)

func _case(inv: Inventory) -> void:
	for pair: Array in [["art_sweep",2],["surge_chain",83],["art_edge",2],["pact_life",27],["art_crit",39]]:
		inv.etchings.append({"item":"knight_blade","id":pair[0],"value":pair[1]})

func _panel(inv: Inventory, ref: Inventory.Ref) -> AffixForgePanel:
	var panel := AffixForgePanel.new()
	add_child(panel)
	panel.open(inv,ref,"warrioress")
	return panel

func _test_weave_controls() -> void:
	var inv := Inventory.new()
	var ref := Inventory.Ref.equip("weapon")
	var piece := _blue()
	inv._put(ref,piece)
	_fund(inv)
	var panel := _panel(inv,ref)
	var save := inv.to_save().duplicate(true)
	_check(panel.visible and panel._index == 1 and panel._action == "weave" and panel._next.visible,"LOOM: opens at the first free line with more pages")
	panel.select_line(0)
	_check(panel._apply.disabled and panel._plan.is_empty() and panel._reason == "Unlock this affix first.","LOOM: a locked row explains how to unlock it")
	panel.select_line(3)
	panel.page(1)
	panel.select_choice(1)
	var id := panel._ids[5]
	_check(panel._page == 1 and panel._choice == id and panel._plan.get("line",{}).get("id") == id and panel._plan.get("cost",{}).get("gold") == 380,"LOOM: paged option binds the exact fourth affix and price")
	panel.apply()
	panel.select_mode(1)
	panel.select_line(0)
	panel.page(-1)
	panel.select_choice(0)
	_check(not panel._locked.is_empty() and panel._action == "weave" and panel._choice == id and panel._index == 3 and inv.to_save() == save,"LOOM: review freezes all controls and leaves inventory untouched")
	panel.cancel()
	_check(panel.visible and panel._locked.is_empty() and inv.to_save() == save,"LOOM: back cancels one step")
	panel.apply()
	panel.apply()
	_check(piece.affixes.size() == 4 and piece.affixes.back().id == id and piece.affixes[0].locked and inv.gold == 9220 and not panel._receipt.is_empty(),"LOOM: one confirmation adds one exact affix and keeps the lock")
	panel.apply()
	_check(panel._receipt.is_empty() and panel._index == 3 and panel._lines[4].visible and inv.gold == 9220,"LOOM: continuing cannot charge the same offer again")
	panel.select_line(4)
	panel.apply()
	panel.apply()
	_check(piece.affixes.size() == 5 and panel._slots() == 5 and inv.gold == 8370 and inv.count_of("soul_essence") == 7,"LOOM: five is final and only the fifth slot takes an essence")
	panel.free()

func _test_refine_controls() -> void:
	var inv := Inventory.new()
	var ref := Inventory.Ref.equip("weapon")
	var piece := _blue()
	inv._put(ref,piece)
	_fund(inv)
	var panel := _panel(inv,ref)
	var hp := int(inv.stat_totals().get("hp",0))
	panel.select_line(3)
	panel.select_mode(1)
	_check(panel._index == 2 and panel._action == "temper" and not panel._lines[3].visible,"REFINE: switching from an empty position selects a real line")
	panel.select_line(1)
	panel.adjust(0)
	_check(panel._steps == 14 and panel._max_step.disabled and panel._plan.get("cost",{}).get("gold") == 1680,"REFINE: maximum batches all fourteen steps in a single quote")
	panel.adjust(-1)
	_check(panel._steps == 13 and not panel._more.disabled and panel._plan.get("line",{}).get("value") == piece.affixes[1].value+13,"REFINE: a smaller order has a smaller projection")
	panel.adjust(1)
	panel.apply()
	panel.adjust(-1)
	_check(panel._steps == 14 and inv.stat_totals().get("hp") == hp,"REFINE: review blocks changes without applying a stat")
	panel.apply()
	_check(inv.stat_totals().get("hp") == hp+14 and inv.gold == 7920 and inv.count_of("iron_scrap") == 52,"REFINE: equipped health rises exactly by the quoted amount")
	panel.apply()
	_check(panel._apply.disabled and panel._reason == "This affix is at its blue limit." and panel._more.disabled,"REFINE: the retained row reports its own ceiling")
	panel.free()

func _test_etching_controls() -> void:
	var inv := Inventory.new()
	var ref := Inventory.Ref.bag("equipment",0)
	var target := Inventory.Ref.equip("ring")
	var ring := _ring()
	var donor := _donor()
	inv._put(ref,donor)
	inv._put(target,ring)
	_fund(inv)
	var panel := _panel(inv,ref)
	_check(panel._action == "infuse" and panel._apply.disabled and not panel._choices[0].visible,"VAULT: an empty case never defaults to destroying gear")
	panel.select_mode(0)
	panel.select_line(2)
	_check(panel._apply.disabled and panel._reason == "Only special affixes can be extracted.","VAULT: ordinary rolls are not etchings")
	panel.select_line(0)
	var first := panel._apply.get_global_rect().get_center()
	panel.apply()
	_check(not panel._apply.get_global_rect().has_point(first),"VAULT: double-clicking the original review position cannot destroy gear")
	_check(panel._apply.text == I18n.t("Destroy and extract") and inv.stack_at(ref) == donor and inv.etchings.is_empty(),"VAULT: the destructive action names the loss before charging")
	panel.protected_piece = true
	panel.apply()
	_check(panel._locked.is_empty() and panel._apply.disabled and inv.gold == 9600 and inv.stack_at(ref) == donor and inv.etchings.is_empty(),"VAULT: adding a saved setup at the last moment vetoes destruction")
	panel.protected_piece = false
	panel.select_mode(0)
	panel.apply()
	panel.apply()
	_check(panel.visible and not panel._receipt.is_empty() and inv.stack_at(ref) == null and inv.etchings == [{"item":"knight_blade","id":"pact_split","value":68}],"VAULT: an empty original slot can still display the receipt")
	panel.apply()
	_check(not panel.visible and inv.gold == 9150,"VAULT: exiting the receipt returns to the forge")
	panel.open(inv,target,"warrioress")
	panel.select_line(1)
	panel.apply()
	panel.apply()
	var stats := inv.stat_totals()
	_check(stats.get("pact_split") == 68 and stats.get("surge_chain") == 88 and not stats.has("cdr") and inv.gold == 8470 and inv.etchings.is_empty(),"VAULT: weapon to ring transfers the original potency, retaining its other trigger and removing the old stat")
	panel.free()

func _test_etching_pages() -> void:
	var inv := Inventory.new()
	var ref := Inventory.Ref.bag("equipment",0)
	inv._put(ref,_ring())
	_fund(inv)
	_case(inv)
	var panel := _panel(inv,ref)
	panel.select_line(1)
	_check(panel._stamp == 2 and panel._plan.get("line",{}).get("id") == "art_edge","VAULT: selects the first compatible etching without hiding others")
	panel.select_choice(0)
	_check(panel._apply.disabled and panel._reason == "This etching does not fit this slot.","VAULT: wrong-slot entry stays inspectable")
	panel.select_choice(1)
	_check(panel._apply.disabled and panel._reason == "Another affix conflicts with this choice.","VAULT: competing affix is visible but disabled")
	panel.select_line(0)
	panel.select_choice(1)
	_check(panel._apply.disabled and panel._reason == "Use a stronger copy of this affix.","VAULT: a weaker version cannot replace the same affix")
	panel.select_line(1)
	panel.page(1)
	_check(panel._stamp == 4 and panel._next.disabled and not panel._choices[1].visible and panel._plan.get("line",{}).get("value") == 39,"VAULT: the last page exposes just its one etching")
	panel.apply()
	inv.etchings[4].value = 41
	panel.apply()
	_check(inv.gold == 9600 and panel._locked.is_empty() and panel._receipt.is_empty() and panel._plan.get("line",{}).get("value") == 41,"VAULT: replacing the selected copy invalidates the old payment")
	panel.apply()
	panel.apply()
	_check(inv.stack_at(ref).affixes[1].id == "art_crit" and inv.stack_at(ref).affixes[1].value == 41 and inv.etchings.size() == 4,"VAULT: a renewed offer spends precisely that copy")
	panel.apply()
	_check(panel._page == 0 and not panel._next.visible and panel._stamp == 2,"VAULT: continuing after spending the last page finds a remaining compatible choice")
	panel.free()

func _test_affix_review_guard() -> void:
	var inv := Inventory.new()
	var ref := Inventory.Ref.bag("equipment",0)
	var blue := _blue()
	inv._put(ref,blue)
	var panel := _panel(inv,ref)
	_check(panel._apply.disabled and not panel._plan.is_empty() and panel._message(false,true) == I18n.t("Not enough gold or materials."),"REVIEW: an unaffordable offer shows its real cost")
	_fund(inv)
	panel.sync()
	panel.apply()
	inv.gold = 0
	panel.sync()
	_check(panel._locked.is_empty() and panel._apply.disabled and not panel._notice.is_empty(),"REVIEW: losing funds clears the pending order")
	inv.gold = 700
	panel.sync()
	panel.apply()
	blue.affixes[1].value += 1
	panel.apply()
	_check(inv.gold == 700 and panel._locked.is_empty() and blue.affixes[1].id == "blue_heartwood","REVIEW: the preview depends on the original affix values")
	panel.apply()
	inv._put(ref,_blue())
	panel.sync()
	_check(not panel.visible and panel._locked.is_empty() and panel._piece == null and inv.gold == 700,"REVIEW: another item in that slot closes the whole workshop")
	panel.open(inv,ref,"warrioress")
	panel.open(inv,Inventory.Ref.equip("weapon"),"warrioress")
	_check(not panel.visible and panel._plan.is_empty(),"REVIEW: opening an invalid target also dismisses stale controls")
	panel.free()
