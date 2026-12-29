extends "res://tests/harness.gd"
## 工坊及手册共用的底材说明。用真实背包鼠标入口检查空孔、候选孔序与实装争用。
const TOOTH := "ogre_tusk"
const IRON := "iron_scrap"
const JELLY := "slime_jelly"

func _gear(id: String, holes: Array[String], quality := 0) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	piece.sockets = holes
	piece.quality = quality
	return piece

func _open(main: Node2D, ref: Inventory.Ref, piece: ItemStack) -> SocketPanel:
	var ui: CanvasLayer = main.get_node("ItemUI")
	var inv := _game(main).player.inventory
	inv._put(ref, piece)
	inv.changed.emit()
	await _press("toggle_inventory")
	await _mouse_click(ui.slot_view(ref).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT, true)
	return ui._socket_panel

func _click(b: Button) -> void:
	await _mouse_click(b.get_global_rect().get_center())

func _test_base_workshop() -> void:
	var main := await _spawn()
	var inv := _game(main).player.inventory
	inv.add(ItemDB.item(TOOTH), 2)
	inv.add(ItemDB.item(IRON))
	var piece := _gear("training_sword", ["", "", ""])
	var panel := await _open(main, Inventory.Ref.equip("weapon"), piece)
	var base := panel._base
	_check(base.is_visible_in_tree() and base.heading.contains(BaseTraits.title(piece.def)) and base.quality == I18n.f("Base quality %d%%", [100]),
		"Unrolled gear shows its base trait and neutral quality even with empty sockets")
	_check(base.effect.text != "" and base.effect.text == BaseTraits.describe(piece) and base.current == I18n.t("Incomplete")
		and base.state_text == I18n.f("Current · %s", [base.current]), "The empty preview names the missing requirement and displays the exact trait amounts")
	await _click(panel._choices[TOOTH])
	_check(base.state_text == I18n.f("Preview · %s", [I18n.t("Incomplete")]), "A partial order remains explicitly marked as a preview")
	await _click(panel._apply)
	await _click(panel._choices[IRON])
	await _click(panel._apply)
	var before := inv.to_save()
	await _click(panel._choices[TOOTH])
	_check(base.current == I18n.t("Incomplete") and base.forecast == I18n.t("Will activate")
		and base.state_text == "%s → %s" % [base.current, base.forecast], "A final socket previews the change from incomplete to active")
	_check(inv.to_save() == before and inv.words.is_empty() and not panel._notice.contains(RuneWords.title("cleave"))
		and not panel._note.text.contains(RuneWords.description("cleave")) and base.effect.text == BaseTraits.describe(piece),
		"Forecasting the base cannot identify, describe or grant an undiscovered rune word")
	await _click(panel._apply)
	_check(base.current == I18n.t("Active") and base.forecast == base.current and inv.words == ["cleave"], "Confirming activates the base and discovers the word")
	await _click(panel._choices[JELLY])
	_check(base.current == I18n.t("Active") and base.forecast == I18n.t("Incomplete") and RuneWords.on_piece(piece) == "cleave"
		and panel._notice == I18n.f("Will deactivate  ·  %s", [RuneWords.title("cleave")]), "Breaking a completed order forecasts losing both bonuses before spending material")
	await _click(panel._holes[1])
	piece.durability = 0
	inv.worn.emit()
	_check(base.current == I18n.t("Repair first") and base.forecast == base.current and not panel._recover.disabled,
		"Durability changes refresh the state without blocking material recovery")
	await _drop(main)

func _test_base_manual() -> void:
	var main := await _spawn()
	var inv := _game(main).player.inventory
	inv.words.append("cleave")
	inv.words.append("ballista")
	var piece := _gear("leather_coat", ["", "", ""], 108)
	var panel := await _open(main, Inventory.Ref.bag("equipment", 4), piece)
	var book := panel._book
	var base := book._base
	panel.open_book("briar")
	_check(base.is_visible_in_tree() and base.heading == panel._base.heading and base.quality == I18n.f("Base quality %d%%", [108])
		and base.effect.text == BaseTraits.describe(piece), "The manual repeats this piece's base quality and effect rather than a generic trait")
	_check(book._detail.text == RuneWords.clue("briar") and book.sequence.is_empty() and base.current == I18n.t("Incomplete")
		and base.forecast == base.current and not book._shortage, "An unsolved page never simulates the hidden sequence")
	panel.open_book("cleave")
	_check(book._shortage and book._action.disabled and book._detail.text == RuneWords.description("cleave")
		and base.forecast == I18n.t("Equip to activate"), "A known recipe can preview the bag requirement while missing materials remain visible")
	panel.open_book("ballista")
	_check(not book.same_size and book._action.disabled and base.forecast == base.current and base.current == I18n.t("Incomplete"),
		"An incompatible page resets the forecast to the real piece")
	panel.open_book("cleave")
	inv.add(ItemDB.item(TOOTH), 2)
	inv.add(ItemDB.item(IRON))
	await _click(book._action)
	_check(not book.visible and panel._base.current == I18n.t("Equip to activate") and panel._base.quality == base.quality
		and RuneWords.on_piece(piece) == "cleave", "Recreation in the bag shows that equipping is still required")
	panel.open_book("briar")
	_check(not book.known and base.current == panel._base.current and base.forecast == base.current,
		"Returning to an unsolved clue shows only the current base state")
	await _drop(main)

func _test_base_conflicts() -> void:
	var main := await _spawn()
	var inv := _game(main).player.inventory
	var coat := _gear("leather_coat", [TOOTH, IRON, TOOTH], 105)
	inv._put(Inventory.Ref.equip("top"), coat)
	inv.words.append("cleave")
	inv.add(ItemDB.item(TOOTH))
	var piece := _gear("training_sword", [TOOTH, IRON, ""], 95)
	var panel := await _open(main, Inventory.Ref.equip("weapon"), piece)
	var base := panel._base
	await _click(panel._choices[TOOTH])
	_check(base.forecast == I18n.t("Outranked") and base.current == I18n.t("Incomplete"), "The final socket warns when a higher quality copy already owns this word")
	await _click(panel._book_button)
	_check(panel._book._base.forecast == base.forecast and panel._book._base.current == base.current,
		"The book and workshop predict the same winner")
	await _click(panel._book._back)
	await _click(panel._apply)
	_check(base.current == I18n.t("Outranked"), "An equipped but outranked piece is not advertised as active")
	piece.quality = coat.quality
	inv.changed.emit()
	_check(base.current == I18n.t("Active") and base.quality == I18n.f("Base quality %d%%", [105]) and base.effect.text == BaseTraits.describe(piece),
		"Matching quality follows equipment slot order and refreshes the displayed amounts")
	piece.quality = 95
	inv.changed.emit()
	coat.durability = 0
	inv.worn.emit()
	_check(base.current == I18n.t("Active"), "When the higher quality piece breaks, the weaker intact piece becomes active immediately")
	await _drop(main)
