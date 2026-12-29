extends "res://tests/harness.gd"
## 面板经真实地图打开，不能绕开地区锁、难度锁或修改既有任务。
const FIRST := "forest_trail"
const ID := "trophy_forest_trail"
const JOB := "warrioress"

func _test_catalog_panel_query() -> void:
	var old := Game.new_class
	Game.new_class = JOB
	var main := await _spawn()
	var game := _game(main)
	var book := GearCatalog.new()
	book.prepare(game)
	book.filter("", "", 0)
	var all := book.results.duplicate()
	_check(all.size() == 139 and ItemDB.item("falcon_ring") not in all and ItemDB.item("bell_axe") in all and ItemDB.item("kestrel_focus") not in all, "CATALOG: current line and shared prototypes only")
	var missed := []
	for def in all:
		book.choose(def)
		if book.sources.is_empty() and CatalogInfo.outside(def, JOB).is_empty():
			missed.append(def.id)
	_check(missed.is_empty(), "CATALOG: every prototype has a source %s" % str(missed))
	book.filter("", "", 3)
	_check(book.results.size() == 10 and ItemDB.item("bell_axe") in book.results, "CATALOG: exclusive filter excludes shared gear")
	book.filter("", "", 2)
	_check(ItemDB.item("training_sword") not in book.results and ItemDB.item("iron_sword") not in book.results and ItemDB.item(ID) in book.results, "CATALOG: missing gear omits worn and stored copies")
	var focus := ItemDB.item("fault_focus")
	var move: Dictionary = GearMoveDB.moves(focus.id)[0]
	book.filter(I18n.t(SkillDB.skill(move.skill).display_name), focus.slot, 0)
	_check(focus in book.results and book.results.size() < all.size(), "CATALOG: effects and slot can be combined")
	book.filter(focus.display_name.to_upper(), "weapon", 0)
	_check(focus not in book.results, "CATALOG: name cannot bypass the slot restriction")
	game.goals.toggle(ID, JOB)
	book.filter("", "", 1)
	_check(book.results == [ItemDB.item(ID)], "CATALOG: favorites are exact")
	game.player.inventory.add(ItemDB.item("falcon_ring"))
	book.prepare(game)
	book.filter("", "", 0)
	_check(ItemDB.item("falcon_ring") in book.results and ItemDB.item("drop_art_blade") not in book.results, "CATALOG: keep owned legacy gear while hiding unavailable fixtures")
	await _drop(main)
	Game.new_class = old

## 轮换四条职业线，检验索引不会沿用前一个人的定向池。
func _test_catalog_panel_jobs() -> void:
	var main := await _spawn()
	var g := _game(main)
	var book := GearCatalog.new()
	var union := {}
	for job: String in ["warrioress", "archer", "steamwright", "sorceress"]:
		g.player.set_base_class(job)
		book.prepare(g)
		book.filter("", "", 0)
		var by_id := {}
		var wrong := []
		for item in book.results:
			union[item.id] = true
			by_id[item.id] = true
			if not JobDB.owns(job, item.attune) or not book._index.has(item.id) and CatalogInfo.outside(item, job).is_empty():
				wrong.append(item.id)
		_check(by_id.size() == 139 and wrong.is_empty(), "CATALOG: shared and class sources for %s %s" % [job, str(wrong)])
		var stages := 0
		for area in WorldDB.areas():
			for d in area.dungeons:
				stages += 1
				for id: String in [BossTrophyDB.item_for(d.id), HuntDB.target(d.id, job), HuntDB.single(d.id, job)]:
					book.choose(ItemDB.item(id), d.id, 2)
					if not by_id.has(id) or book.route().get("stage") != d.id or book.tier != 2:
						wrong.append([d.id, id])
		_check(stages == 56 and wrong.is_empty(), "CATALOG: boss exclusive, exchange and independent pools for %s %s" % [job, str(wrong)])
	_check(union.size() == 169, "CATALOG: all obtainable gear across the four classes")
	await _drop(main)

func _test_catalog_panel_sources() -> void:
	var main := await _spawn()
	var g := _game(main)
	g.player.set_base_class(JOB)
	g.cleared[FIRST] = 3
	var book := GearCatalog.new()
	book.prepare(g)
	book.choose(ItemDB.item("iron_sword"), FIRST, 3)
	_check(book.tier == 1 and book.route().get("stage") == FIRST and book.route().tiers[2].is_empty(), "CATALOG: highest available difficulty still inside the drop window")
	var odds: Dictionary = book.route().tiers[1]
	var rows := book.notes(2)
	_check(odds.get("units", {}).get("boss", {}).has(book.dungeon().boss) and rows.has(I18n.t("Starting gear")) and rows[0].contains(GearCatalog.rate(odds.boss)), "CATALOG: per-enemy odds coexist with starter and store routes")
	_check(GearCatalog.rate(-1) == I18n.t("Varies") and GearCatalog.rate(0.002).begins_with("<") and GearCatalog.rate(30.0) == "30%", "CATALOG: mixed, tiny and round odds cannot be misread as zero")
	book.choose(ItemDB.item("thorn_ring"))
	_check(book.sources.size() > 1 and book.route().get("kind") == "relic" and book.dungeon().id == FIRST, "CATALOG: reachable dedicated sources precede random alternatives")
	book.select_route(-1)
	_check(book.source == book.sources.size()-1 and not book.route().tiers[book.tier].is_empty(), "CATALOG: route pages wrap and always select an eligible tier")
	book.choose(ItemDB.item("training_sword"))
	_check(book.sources.is_empty() and not book.notes(2).is_empty() and book.notes(1).has(I18n.f("Affixes %d–%d  ·  Prefixes & suffixes", [1,2])), "CATALOG: town-only gear has random stats and no farm route")
	await _drop(main)

func _catalog_click(control: Control) -> void:
	await _mouse_click(control.get_global_rect().get_center())
	await _step(3)

func _test_catalog_panel_map() -> void:
	var dev := Game.dev_mode
	var old := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = JOB
	var main := await _spawn()
	var g := _game(main)
	var ui := _world_map(main)
	g.open_world_map()
	await _step(4)
	await _catalog_click(ui._catalog_button)
	var c := ui._catalog
	_check(c.is_visible_in_tree() and g.world_map_open and c.book.item.id == ID and c._tiers.size() == 4, "CATALOG: real map entry keeps the player locked")
	await _catalog_click(c._star)
	await _catalog_click(c._modes[1])
	_check(g.goals.stars == [ID] and c.book.results.size() == 1 and c._star.visible, "CATALOG: favorite and isolate with two clicks")
	await _catalog_click(c._tabs[1])
	await _catalog_click(c._tiers[3])
	_check(c.tab == 1 and c.book.tier == 3 and c._notes.get_parsed_text().contains(I18n.f("First affix %s", ["+30"])), "CATALOG: highest-tier preview shows the true first-affix floor")
	await _catalog_click(c._track)
	_check(g.goals.matches(ID,FIRST,3) and ui._target_button.visible and c._resume.visible, "CATALOG: pinning the tier updates both menus")
	await _catalog_click(c._go)
	_check(not c.visible and ui.selected_dungeon().id == FIRST and ui.selected_difficulty().index == 0 and g.world_map_open and g.place is PlaceMap, "CATALOG: a locked difficulty never auto-enters or bypasses the map")
	g.cleared[FIRST] = 3
	await _catalog_click(ui._target_button)
	_check(ui.selected_difficulty().index == 3 and not ui.enter_button().disabled, "CATALOG: unlocked route jumps directly to its saved tier")
	await _catalog_click(ui._trophy_slot)
	_check(c.visible and c.book.item.id == ID and c.book.tier == 3 and not ui._showing_loot_tip, "CATALOG: boss row opens matching detail without a floating tip")
	await _catalog_click(c._track)
	_check(g.goals.target.is_empty() and not ui._target_button.visible and g.goals.stars == [ID], "CATALOG: stop tracking preserves independent favorites")
	await _press("ui_cancel")
	_check(not c.visible and g.world_map_open, "CATALOG: escape backs out one layer")
	await _catalog_click(ui._hunt_row.get_child(0))
	_check(c.visible and c.book.item.id == HuntDB.target(FIRST, JOB) and c.book.tier == 3, "CATALOG: target icon keeps the exact source difficulty")
	I18n.set_locale("zh_CN" if lang == "en" else "en")
	await _step(3)
	_check(c._go.text == I18n.t("Locate on map") and c._tabs[2].text == I18n.t("Sources") and c.book.tier == 3, "CATALOG: language changes refresh labels and preserve selection")
	ui.close()
	_check(not c.visible and not g.world_map_open, "CATALOG: map close hides every layer")
	await _drop(main)
	Game.dev_mode = dev
	Game.new_class = old
	I18n.set_locale(lang)

func _test_catalog_panel_browse() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var g := _game(main)
	var ui := _world_map(main)
	g.open_world_map("sylvana")
	await _step(4)
	var c := ui._catalog
	await _catalog_click(ui._catalog_button)
	await _catalog_click(c._next)
	await _mouse_click(c.row(2).get_center())
	await _step(3)
	_check(c.page == 1 and c.book.item == c.book.results[CatalogPanel.PAGE+2], "CATALOG: paging and mouse selection use the same row")
	await _catalog_click(c._search)
	await _tap_key(KEY_N, "n")
	_check(g.world_map_open and c.visible and c._search.text == "n", "CATALOG: typing the map hotkey in the search field does not close the map")
	c._search.release_focus()
	c._search.text = "absent_gear_203"
	c._search.text_changed.emit(c._search.text)
	_check(c.book.item == null and not c._go.visible and not c._track.visible and c._notes.get_parsed_text().is_empty(), "CATALOG: no stale buttons or descriptions for empty matches")
	c._reset("iron_sword",FIRST)
	_check(c._tiers[2].disabled and c._tiers[3].disabled and not c._tiers[0].disabled, "CATALOG: out-of-window tiers are distinct from locked previews")
	c._reset("thorn_ring", FIRST)
	c._routes.item_selected.emit(1)
	_check(c._routes.visible and c.book.source == 1 and c.book.dungeon().id != FIRST and c._routes.selected == 1, "CATALOG: alternate dungeon selection updates both entries")
	c._reset("training_sword")
	_check(not c._go.visible and not c._tiers[0].visible and not c._track.visible, "CATALOG: no travel or tracking on town-only entries")
	c._reset("trophy_ashen_plain")
	await _catalog_click(c._go)
	_check(ui.selected_dungeon().id == "ashen_plain" and ui.dungeon_locked() and ui.enter_button().disabled and g.world_map_open, "CATALOG: locked region remains a map preview")
	ui.close()
	await _drop(main)
	Game.dev_mode = dev
