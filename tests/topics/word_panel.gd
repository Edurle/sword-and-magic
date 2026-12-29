extends "res://tests/harness.gd"
## 符文之语手册与白装镶嵌工坊。通过真实背包入口检查未解谜页、首次揭晓、缺料和复刻。
const TUSK := "ogre_tusk"
const IRON := "iron_scrap"
const JELLY := "slime_jelly"
const WORD := "cleave"

func _open_panel(main: Node2D, holes: Array[String]) -> SocketPanel:
	var inv := _game(main).player.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	var worn := Inventory.Ref.equip("weapon")
	var piece := ItemStack.new(ItemDB.item("training_sword"))
	piece.sockets = holes
	inv._put(worn, piece)
	inv.changed.emit()
	await _press("toggle_inventory")
	await _mouse_click(ui.slot_view(worn).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT, true)
	return ui._socket_panel

func _click(button: Button) -> void:
	await _mouse_click(button.get_global_rect().get_center())

func _basic_words(n := 0) -> Array[String]:
	var ids: Array[String] = []
	for id in RuneWords.ids(n):
		if not RuneWords.advanced(id):
			ids.append(id)
	return ids

func _test_word_book() -> void:
	var main := await _spawn()
	var panel := await _open_panel(main, ["", "", ""])
	var book := panel._book
	var inv := panel._inv
	var before := inv.to_save()
	_check(panel._book_button.is_visible_in_tree() and not panel._book_button.disabled and inv.words.is_empty(), "The workshop offers the book before a single word is known")
	await _click(panel._book_button)
	_check(book.visible and not panel._card.visible and book._ids == _basic_words(3) and book.selected == WORD, "The book initially filters by the item's socket count")
	_check(not book.known and book.sequence.is_empty() and book._detail.text == RuneWords.clue(WORD) and not book._action.disabled,
		"The unsolved page only displays a clue, never the order or effect")
	await _click(book._all)
	_check(book._ids == _basic_words() and book._all.button_pressed and not book._same.button_pressed, "All words displays every socket count")
	await _click(book._rows[_basic_words().find("comet")])
	_check(book.selected == "comet" and book._action.disabled and book.sequence.is_empty()
		and book._status == I18n.f("Requires %d sockets. This item has %d.", [5, 3]), "Wrong-size clue states the exact requirement and disables pinning")
	await _click(book._same)
	_check(book.selected == WORD and not book._rows[3].visible and book._same.button_pressed, "Filtering resets an incompatible selection and removes extra rows")
	await _click(book._action)
	_check(panel._card.visible and not book.visible and panel._note.text == RuneWords.clue(WORD)
		and panel._notice.contains(RuneWords.title(WORD)) and inv.to_save() == before, "Pinning a clue keeps its text beside the workbench without changing inventory")
	await _click(panel._book_button)
	await _press("ui_cancel")
	_check(panel.visible and not book.visible and UiWindow.pinned() == UiWindow.find("inventory"), "The first Esc returns from the book to the pinned workshop")
	await _press("ui_cancel")
	_check(not panel.visible and UiWindow.pinned() == null, "The next Esc closes the workshop")
	await _drop(main)

func _test_word_discovery() -> void:
	var main := await _spawn()
	var inv := _game(main).player.inventory
	inv.add(ItemDB.item(TUSK), 2)
	var panel := await _open_panel(main, [TUSK, IRON, ""])
	var piece := panel._piece
	var name_text := RuneWords.title(WORD)
	await _click(panel._choices[TUSK])
	_check(panel._notice == I18n.t("A hidden word awaits") and not panel._note.text.contains(RuneWords.description(WORD))
		and piece.sockets[2] == "" and inv.words.is_empty(), "Even a perfect preview keeps the effect secret and does not grant discovery")
	await _click(panel._apply)
	_check(inv.words == [WORD] and panel._notice == I18n.f("New rune word discovered  ·  %s", [name_text])
		and panel._note.text == RuneWords.description(WORD), "The confirming click reveals a new word once with its actual effect")
	await _click(panel._book_button)
	_check(panel._book.selected == WORD and panel._book.known and panel._book.sequence == [TUSK, IRON, TUSK]
		and panel._book._detail.text == RuneWords.description(WORD) and panel._book._action.disabled, "A discovered word shows exact materials and effect, preventing redundant recreation")
	await _click(panel._book._rows[1])
	_check(panel._book.sequence.is_empty() and panel._book._detail.text == RuneWords.clue(_basic_words(3)[1]),
		"An unknown page cannot retain the previous page's order or description")
	await _click(panel._book._action)
	_check(panel._note.text == RuneWords.clue(_basic_words(3)[1]) and panel._notice.contains(name_text),
		"A new clue stays visible even on a currently active item")
	await _click(panel._choices[JELLY])
	_check(panel._notice == I18n.f("Will deactivate  ·  %s", [name_text]) and RuneWords.on_piece(piece) == WORD,
		"A replacement previews the lost word without applying it")
	await _click(panel._recover)
	_check(RuneWords.on_piece(piece) == "" and inv.words == [WORD], "Removing a material preserves the discovery")
	await _click(panel._choices[TUSK])
	_check(panel._notice == I18n.f("Will activate  ·  %s", [name_text]) and panel._note.text == RuneWords.description(WORD), "Known previews can show the full effect")
	await _click(panel._apply)
	_check(panel._notice.begins_with(I18n.f("Active  ·  %s", [name_text])) and inv.words == [WORD], "Reactivation never repeats first-discovery feedback")
	piece.durability = 0
	inv.changed.emit()
	_check(panel._notice.begins_with(I18n.f("Dormant until repaired  ·  %s", [name_text])), "Broken items do not claim an active word")
	await _drop(main)

func _test_word_recreate() -> void:
	var main := await _spawn()
	var inv := _game(main).player.inventory
	inv.words.append(WORD)
	var panel := await _open_panel(main, [TUSK, JELLY, ""])
	var piece := panel._piece
	var book := panel._book
	var jelly := inv.count_of(JELLY)
	panel.select_material(IRON)
	await _click(panel._book_button)
	_check(book._action.disabled and book._help.contains(I18n.t(ItemDB.item(TUSK).display_name) + " ×1")
		and book._help.contains(I18n.t(ItemDB.item(IRON).display_name) + " ×1"), "Shortages subtract fitted materials from the exact order")
	inv.add(ItemDB.item(TUSK))
	_check(book._action.disabled and book._help.contains(I18n.t(ItemDB.item(IRON).display_name)) and not book._help.contains(I18n.t(ItemDB.item(TUSK).display_name)), "Adding one resource refreshes the book without reopening")
	inv.add(ItemDB.item(IRON))
	_check(not book._action.disabled and book._action.text == I18n.t("Recreate word"), "Sufficient materials enable the one-click action")
	await _click(book._action)
	_check(not book.visible and panel._card.visible and piece.sockets == [TUSK, IRON, TUSK] and inv.count_of(JELLY) == jelly + 1
		and inv.count_of(IRON) == 0 and inv.count_of(TUSK) == 0, "Recreation consumes the net cost, refunds surplus and returns to the workshop")
	_check(panel._notice == I18n.f("Active  ·  %s", [RuneWords.title(WORD)]) and panel._material == "", "After recreation no old pending selection masks the active word")
	var alternative := _basic_words(3)[2]
	inv.words.append(alternative)
	inv.add(ItemDB.item(JELLY), 3)
	panel.open_book(alternative)
	_check(not book._action.disabled and book._status == I18n.f("Will deactivate  ·  %s", [RuneWords.title(WORD)]),
		"Recreating over an active word advertises the loss before any changes")
	await _click(book._back)
	_check(not book.visible and panel._card.visible and RuneWords.on_piece(piece) == WORD, "Backing out leaves the existing word active")
	panel.open_book("comet")
	_check(not book.same_size and book.selected == "comet" and book._action.disabled, "A requested page with another socket count opens in the full list")
	inv.take(Inventory.Ref.equip("weapon"))
	_check(not book.visible and not panel.visible, "Removing the target while browsing closes both book and panel")
	await _drop(main)
