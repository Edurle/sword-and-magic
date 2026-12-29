extends "res://tests/harness.gd"
## 真实背包入口，确认时同时检查原件、装备属性、发现记录和费用。
const T := "ogre_tusk"
const I := "iron_scrap"
const J := "slime_jelly"

func _click(button: Button) -> void:
	await _mouse_click(button.get_global_rect().get_center())

func _stock(inv: Inventory) -> void:
	inv.add_gold(6000)
	inv.add(ItemDB.item(I),80)
	inv.add(ItemDB.item("element_shard"),40)
	inv.add(ItemDB.item("soul_essence"),3)

func _workshop(main: Node2D, holes: Array[String], grade := 100) -> SocketPanel:
	var inv := _player(main).inventory
	var ref := Inventory.Ref.equip("weapon")
	var piece := inv.stack_at(ref)
	piece.sockets = holes.duplicate()
	piece.quality = grade
	RuneWords.discover(inv,piece)
	inv.changed.emit()
	var ui: CanvasLayer = main.get_node("ItemUI")
	await _press("toggle_inventory")
	await _mouse_click(ui.slot_view(ref).get_global_rect().get_center(),MOUSE_BUTTON_RIGHT,true)
	var panel: SocketPanel = ui._socket_panel
	await _click(panel._forge_button)
	return panel

func _test_forge_projection() -> void:
	var inv := Inventory.new()
	var piece := ItemStack.new(ItemDB.item("training_sword"))
	piece.sockets = RuneWords.order("cleave")
	piece.quality = 105
	inv.equipped.weapon = piece
	inv.words.append("cleave")
	var coat := ItemStack.new(ItemDB.item("leather_coat"))
	coat.quality = 108
	coat.sockets = piece.sockets.duplicate()
	inv.equipped.top = coat
	var ref := Inventory.Ref.equip("weapon")
	var saved := inv.to_save()
	var first := ForgePreview.new(inv,piece,BaseForge.quote(inv,ref,piece,"polish",1))
	_check(first.state == I18n.t("Outranked") and first.priority.contains("108%"),"WORK: a small gain still yields to the stronger trait")
	var last := ForgePreview.new(inv,piece,BaseForge.quote(inv,ref,piece,"polish",5))
	_check(last.state == I18n.t("Will activate") and last.priority == I18n.f("Will replace the trait on %s (%d%%).",[I18n.t(coat.def.display_name),108]),"WORK: the higher quality preview displaces the right piece")
	_check(last.result != piece and last.result.quality == 110 and BaseTraits.power(last.result) == 29 and last.rows[0].slice(1) == ["105%","110%"],"WORK: preview is a detached copy with the real quality curve")
	var larger := ItemStack.new(ItemDB.item("summit_blade"))
	larger.quality = 105
	inv.equipped.weapon = larger
	var up := ForgePreview.new(inv,larger,BaseForge.quote(inv,ref,larger,"polish",5))
	_check(up.rows[2].slice(1) == ["+44","+46"] and up.result.base_stats().atk == 46 and larger.base_stats().atk == 44,"WORK: a higher base previews the real rounded attack gain")
	inv.equipped.weapon = piece
	var extension := ForgePreview.new(inv,piece,BaseForge.quote(inv,ref,piece,"expand"))
	_check(extension.result.sockets.size() == 4 and extension.result.max_sockets() == 4 and extension.warning.contains(RuneWords.title("cleave")) and extension.next_word.is_empty(),"WORK: an extra socket warns before losing a word")
	_check(extension.rows[1].slice(1) == ["3 / 3","4 / 4"] and inv.to_save() == saved and BaseTraits.winners(inv.equipped).cleave == coat,"WORK: a simulation changes neither the original nor its current priority")
	inv.equipped.erase("weapon")
	inv.add_stack(piece)
	var stored := ForgePreview.new(inv,piece,BaseForge.quote(inv,Inventory.Ref.bag("equipment",0),piece,"polish",5))
	_check(stored.state == I18n.t("Equip to activate") and stored.priority.contains("108%"),"WORK: a projected bag upgrade still requires equipping")

func _test_forge_polish() -> void:
	var main := await _spawn()
	var p := _player(main)
	var inv := p.inventory
	var panel := await _workshop(main,RuneWords.order("cleave"),105)
	var forge := panel._forge
	var piece := panel._piece
	var old := piece.base_stats()
	_check(forge.is_visible_in_tree() and not panel._card.visible and forge._apply.disabled and forge._amount == 1,"WORK: open from the socket workshop with an unaffordable preview")
	_stock(inv)
	await _click(forge._more)
	_check(forge._amount == 5 and forge._plus.disabled and forge._plan.cost.gold == 2400 and forge._plan.cost.materials == {I:34,"element_shard":17,"soul_essence":1},"WORK: maximum step adds all four expensive points and the final tier")
	await _click(forge._minus)
	_check(forge._amount == 4 and not forge._plus.disabled and forge._plan.cost.gold == 1600,"WORK: decrement recalculates across the last tier")
	await _click(forge._plus)
	var gold := inv.gold
	var saved := inv.to_save()
	await _click(forge._apply)
	_check(not forge._locked.is_empty() and forge._tabs.reorder.disabled and inv.to_save() == saved and piece.base_stats() == old,"WORK: first click locks the cost without committing")
	await _press("ui_cancel")
	_check(forge.visible and forge._locked.is_empty() and inv.to_save() == saved,"WORK: Escape unwinds only the confirmation")
	await _click(forge._apply)
	await _click(forge._apply)
	_check(forge._paid and inv.gold == gold-2400 and piece.quality == 110 and inv.count_of(I) == 46 and inv.count_of("soul_essence") == 2,"WORK: actual confirmation charges exactly once")
	_check(p.base_proc.active.get(piece.def.id) == "cleave" and BaseTraits.power(inv.equipped.weapon) == 29 and piece.base_stats() == old and old.atk == 13, "WORK: training sword power rises even when attack rounds to the same value")
	forge.select("polish")
	_check(forge._apply.disabled and forge._plan.is_empty() and forge._reason() == I18n.t("Maximum quality reached"),"WORK: a maximum-quality piece has no further polishing offer")
	await _drop(main)

func _test_forge_capacity() -> void:
	var main := await _spawn()
	var p := _player(main)
	var inv := p.inventory
	_stock(inv)
	var panel := await _workshop(main,RuneWords.order("cleave"))
	var forge := panel._forge
	var blade := panel._piece
	var gold := inv.gold
	await _click(forge._tabs.expand)
	_check(not forge._preview.warning.is_empty() and blade.sockets.size() == 3 and forge._seal.disabled,"WORK: expansion starts with a reversible warning and a three-socket floor")
	await _click(forge._apply)
	await _click(forge._apply)
	_check(blade.sockets == [T,I,T,""] and inv.gold == gold-300 and not p.base_proc.active.has(blade.def.id) and "cleave" in inv.words,"WORK: the fourth socket suspends the word without losing its recipe or contents")
	await _click(forge._seal)
	_check(forge._plan.cost.gold == 0 and forge._preview.next_word == "cleave" and forge._preview.state == I18n.t("Will activate"),"WORK: sealing predicts the return of a prior word")
	await _click(forge._apply)
	await _click(forge._apply)
	_check(blade.sockets == [T,I,T] and blade.max_sockets() == 4 and p.base_proc.active.get(blade.def.id) == "cleave" and WhiteSockets.lines(blade)[0].contains(I18n.f("%d sealed",[1])),"WORK: active socket count shrinks and capacity remains visible")
	await _click(forge._open)
	_check(forge._open.text == I18n.t("Reopen socket") and forge._plan.cost.materials.is_empty(),"WORK: a sealed socket is listed as a free restoration")
	await _click(forge._apply)
	await _click(forge._apply)
	_check(inv.gold == gold-300 and inv.count_of(I) == 70 and blade.sockets == [T,I,T,""] and blade.socket_capacity == 0,"WORK: reopening is free and clears redundant saved capacity")
	await _click(forge._back)
	_check(not forge.visible and panel._card.visible and panel._index == 3 and panel._holes[3].visible,"WORK: returns to the newly available socket")
	await _drop(main)

func _test_forge_order() -> void:
	var main := await _spawn()
	var p := _player(main)
	var inv := p.inventory
	var panel := await _workshop(main,[T,T,I])
	var forge := panel._forge
	var blade := panel._piece
	await _click(forge._tabs.reorder)
	var saved := inv.to_save()
	await _click(forge._sockets[1])
	_check(forge._selected == 1 and forge._apply.disabled,"WORK: one selection is not a transaction")
	await _click(forge._sockets[2])
	_check(forge._preview.discovery and not forge._preview.word_title(true).contains(RuneWords.title("cleave")) and saved == inv.to_save() and inv.words.is_empty(),"WORK: a rearrangement can show a discovery without naming the hidden word or moving any material")
	await _click(forge._reset)
	_check(forge._order == [T,T,I] and forge._apply.disabled and not forge._preview.discovery,"WORK: reset discards the trial layout")
	forge.swap(2)
	forge.swap(1)
	forge.swap(0)
	_check(forge._apply.disabled and not forge._plan.is_empty(),"WORK: a pending second selection blocks the previous quote")
	forge.swap(0)
	await _click(forge._apply)
	await _click(forge._apply)
	_check(blade.sockets == [T,I,T] and inv.words == ["cleave"] and p.base_proc.active.get(blade.def.id) == "cleave" and forge._status.contains(RuneWords.title("cleave")),"WORK: confirmed reorder discovers and equips the word")
	_check(inv.gold == saved.gold and inv.to_save().bag == saved.bag and inv.equipped.weapon == blade,"WORK: reorder moves no bag items and spends no gold")
	await _press("ui_cancel")
	_check(panel.visible and not forge.visible and panel._notice.contains(RuneWords.title("cleave")),"WORK: Escape returns to the revealed word in context")
	await _drop(main)

func _test_forge_guard() -> void:
	var main := await _spawn()
	var inv := _player(main).inventory
	_stock(inv)
	var panel := await _workshop(main,[T,J,T,I])
	var forge := panel._forge
	var blade := panel._piece
	forge.select("seal")
	_check(forge._apply.disabled and forge._reason().contains(I18n.t("Empty the last socket first, or move its material to an empty socket.")), "WORK: an occupied end cannot be sealed")
	forge.select("reorder")
	forge.swap(0)
	forge.swap(1)
	_check(ForgePreview.patterns(forge._preview.result) != ForgePreview.patterns(blade),"WORK: preview compares the actual pattern bonus")
	forge.select("polish")
	forge.apply()
	var gold := inv.gold
	blade.durability = 0
	inv.worn.emit()
	_check(forge._locked.is_empty() and forge._apply.disabled and forge._reason() == I18n.t("Repair first"),"WORK: a broken item cancels the quote")
	blade.durability = 4
	inv.changed.emit()
	forge.apply()
	inv.spend_gold(inv.gold)
	_check(forge._locked.is_empty() and forge._apply.disabled and blade.quality == 100,"WORK: a wallet change cancels an unaffordable confirmation")
	inv.add_gold(gold)
	forge.apply()
	var other := blade.split(1)
	inv.equipped.weapon = other
	inv.changed.emit()
	forge.apply()
	_check(not panel.visible and not forge.visible and inv.gold == gold and blade.quality == 100 and other.quality == 100,"WORK: replacing an item in its slot closes the page and rejects stale input")
	await _drop(main)
