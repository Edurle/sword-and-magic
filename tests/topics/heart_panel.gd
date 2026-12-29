extends "res://tests/harness.gd"
## 稀有镶材与进阶手册。鼠标实际选择材料、切换册页、跟踪首领来源和复刻。
const THORN := "heart_briar"
const GALE := "heart_gale"
const CINDER := "heart_cinder"
const JELLY := "slime_jelly"
const HIGH := ["briar", "anvil", "relay", "rime", "raptor", "hail", "undertow", "rift", "ballista"]

func _open(main: Node2D, n := 3) -> SocketPanel:
	var inv := _game(main).player.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	var ref := Inventory.Ref.equip("weapon")
	var piece := ItemStack.new(ItemDB.item("training_sword"))
	piece.sockets.resize(n)
	piece.sockets.fill("")
	inv._put(ref, piece)
	inv.changed.emit()
	await _press("toggle_inventory")
	await _mouse_click(ui.slot_view(ref).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT, true)
	return ui._socket_panel

func _click(b: Button) -> void:
	await _mouse_click(b.get_global_rect().get_center())

func _visible_choices(panel: SocketPanel) -> Array[String]:
	var ids: Array[String] = []
	for id: String in panel._choices:
		if panel._choices[id].is_visible_in_tree():
			ids.append(id)
	return ids

func _test_heart_cards() -> void:
	var main := await _spawn()
	var panel := await _open(main)
	var inv := panel._inv
	var before := inv.to_save()
	_check(_visible_choices(panel).size() == 4 and panel._basic_tab.button_pressed and not panel._rare_tab.button_pressed,
		"Basic materials still open first on an empty item")
	await _click(panel._rare_tab)
	_check(_visible_choices(panel) == HeartDB.ids() and panel._rare_tab.button_pressed and not panel._basic_tab.button_pressed,
		"The rare tab presents all seven regional materials, including those not owned")
	var reachable := true
	var hints := true
	for id in HeartDB.ids():
		await _click(panel._choices[id])
		reachable = reachable and panel._material == id and panel._source == id and panel._routes == HeartDB.routes(id) and panel._routes.size() == 2
		hints = hints and panel._apply.disabled and panel._hint == I18n.t("You need one of this material.")
		panel.apply_selection()
	_check(reachable, "Each card has a distinct click target and shows both boss routes with rates")
	_check(hints and inv.to_save() == before, "Previewing unowned rare materials never grants a free insertion or changes the bag")
	await _click(panel._basic_tab)
	_check(panel._routes.is_empty() and panel._material == "" and panel._apply.disabled and _visible_choices(panel).size() == 4,
		"Returning to the basic page clears hidden selections and old routes")
	await _click(panel._choices[JELLY])
	await _click(panel._rare_tab)
	_check(panel._material == "" and panel._apply.disabled, "A common material cannot be inserted from a hidden page")
	panel.select_material(GALE)
	_check(panel._routes == HeartDB.routes(GALE), "The last rare selection is independent of the socket index")
	inv.add(ItemDB.item(GALE))
	_check(not panel._apply.disabled and panel._hint == "", "Restocking immediately enables the highlighted preview")
	await _click(panel._apply)
	_check(panel._piece.sockets[0] == GALE and inv.count_of(GALE) == 0 and panel._index == 1, "An acquired heart is consumed once and advances the selected socket")
	panel.select_material(JELLY)
	_check(panel._basic_tab.button_pressed and panel._choices[JELLY].visible, "Selecting a basic material directly reveals its page")
	await _click(panel._holes[0])
	_check(panel._rare_tab.button_pressed and panel._source == GALE and panel._material == "" and not panel._recover.disabled,
		"Returning to an occupied socket reveals its own material page and source")
	await _drop(main)

func _test_heart_pages() -> void:
	var main := await _spawn()
	var inv := _game(main).player.inventory
	inv.words.append("cleave")
	inv.words.append("ballista")
	var panel := await _open(main, 5)
	var book := panel._book
	await _click(panel._book_button)
	_check(not book.advanced and book._known == ["cleave"] and book._page.size() == 9 and book._ids.size() == 3, "The base book counts only its own discoveries")
	await _click(book._advanced)
	_check(book.advanced and book._advanced.button_pressed and book._ids == ["undertow", "rift", "ballista"]
		and book._known == ["ballista"], "The advanced tab preserves the same-socket filter and has its own discovery progress")
	await _click(book._all)
	_check(book._ids == HIGH and book._rows.size() == 9 and book._rows.back().visible,
		"All advanced words fit in nine selectable rows, including the last one")
	await _click(book._rows[8])
	_check(book.selected == "ballista" and book.known and book.sequence == RuneWords.order("ballista") and book._action.disabled,
		"A known but unaffordable advanced word reveals the exact sequence")
	var complete := book._help.contains("\n")
	for id: String in RuneWords.shortage(inv, panel._piece, "ballista"):
		complete = complete and book._help.contains(I18n.t(ItemDB.item(id).display_name))
	_check(complete and book._source_ids == [CINDER, GALE] and book._sources[0].visible and book._sources[1].visible,
		"Long shopping lists wrap and link both missing rare materials")
	var before := inv.to_save()
	await _click(book._sources[1])
	_check(not book.visible and panel._rare and panel._source == GALE and panel._routes == HeartDB.routes(GALE)
		and panel._material == "" and inv.to_save() == before, "The second boss link jumps to its sources without reserving or inserting anything")
	await _click(panel._book_button)
	_check(book.selected == "ballista" and book.advanced, "Reopening the book returns to the requested recipe")
	inv.add(ItemDB.item(GALE))
	_check(book._source_ids == [CINDER] and not book._sources[1].visible, "A restock removes just the acquired heart from the shopping links")
	await _click(book._all)
	await _click(book._rows[0])
	_check(not book.known and book.sequence.is_empty() and book._source_ids.is_empty() and not book._sources[0].visible
		and book._detail.text == RuneWords.clue("briar") and book._action.disabled, "Unsolved off-size pages do not expose the old sequence, effects or sources")
	await _click(book._basic)
	_check(not book.advanced and not book.same_size and book._ids.size() == 9 and book._ids[0] == "cleave" and book._basic.button_pressed,
		"Switching to basic keeps the all-sizes filter and never mixes tiers")
	panel.open_book("relay")
	_check(book.advanced and not book.same_size and book.selected == "relay", "A named advanced recipe automatically opens its tier and compatible filter")
	await _drop(main)

func _test_heart_inscribe() -> void:
	var main := await _spawn()
	var panel := await _open(main)
	var inv := panel._inv
	var book := panel._book
	var piece := panel._piece
	inv.add(ItemDB.item(THORN))
	await _click(panel._rare_tab)
	await _click(panel._book_button)
	_check(book.advanced and book.selected == "briar" and not book.known and book.sequence.is_empty() and not book._action.disabled,
		"The rare page opens directly on an unsolved advanced clue of the right size")
	await _click(book._action)
	_check(panel._rare and panel._note.text == RuneWords.clue("briar") and not book.visible,
		"Pinning an advanced clue brings it back to the rare page")
	await _click(panel._basic_tab)
	await _click(panel._choices[JELLY])
	await _click(panel._apply)
	await _click(panel._rare_tab)
	await _click(panel._choices[THORN])
	await _click(panel._apply)
	_check(piece.sockets == [JELLY, THORN, ""] and inv.words.is_empty() and panel._note.text == RuneWords.clue("briar"),
		"Basic and rare insertions share the same sequence and keep the unsolved clue")
	await _click(panel._basic_tab)
	await _click(panel._choices[JELLY])
	_check(panel._notice == I18n.t("A hidden word awaits") and panel._note.text != RuneWords.description("briar") and inv.words.is_empty(),
		"An exact advanced preview does not reveal the effect in advance")
	await _click(panel._apply)
	_check(inv.words == ["briar"] and panel._note.text == RuneWords.description("briar")
		and panel._notice == I18n.f("New rune word discovered  ·  %s", [RuneWords.title("briar")]), "First confirmation discovers the advanced word and reveals its effect")
	await _click(panel._book_button)
	_check(book.advanced and book.known and book.sequence == [JELLY, THORN, JELLY] and book._action.disabled,
		"The active word overrides the last material page when opening the book")
	await _click(book._back)
	await _click(panel._holes[1])
	await _click(panel._recover)
	_check(inv.count_of(THORN) == 1 and piece.sockets[1] == "", "Recovering the rare material leaves a gap without deleting the recipe")
	await _click(panel._book_button)
	_check(not book._action.disabled and book._source_ids.is_empty(), "Recovering the heart leaves enough net stock for a remake")
	await _click(book._action)
	_check(not book.visible and piece.sockets == [JELLY, THORN, JELLY] and inv.count_of(THORN) == 0
		and inv.words == ["briar"], "A one-click remake restores the exact mixed sequence without double charging")
	await _drop(main)
