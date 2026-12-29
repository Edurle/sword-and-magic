extends "res://tests/harness.gd"
## 用真实背包与商店验收保护条件、跨页勾选、单次通知和结算。报价、失败、复核都不能消耗随机数。
func _put(p: Player, index: int, id := "training_sword") -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	p.inventory._put(Inventory.Ref.bag("equipment",index),piece)
	return piece

func _clear(p: Player) -> void:
	var inv := p.inventory
	for ref in inv.equipment_refs(true):
		inv._put(ref,null)
	inv.changed.emit()

func _setup(p: Player, item: ItemStack) -> void:
	p.kits._saved["1"] = {"gear":{item.def.slot:{"uid":item.ensure_uid(),"id":item.def.id}}}

func _test_salvage_safety() -> void:
	var main := await _spawn()
	var p := _player(main)
	_clear(p)
	var piece := _put(p,0)
	_check(BatchSalvage.reason(p,piece).is_empty() and not BatchSalvage.quote(p,{0:piece}).is_empty(),"SALVAGE: a plain, unwatched white item can be selected")
	piece.favorite = true
	_check(BatchSalvage.reason(p,piece) == I18n.t(BatchSalvage.FAVORITE) and BatchSalvage.quote(p,{0:piece}).is_empty(),"SALVAGE: favorites are always protected")
	piece.favorite = false
	piece.sockets[1] = "iron_scrap"
	_check(BatchSalvage.reason(p,piece) == I18n.t(BatchSalvage.SOCKETED),"SALVAGE: a single occupied socket protects the item")
	piece.sockets[1] = ""
	piece.plus = 1
	_check(BatchSalvage.reason(p,piece) == I18n.t(BatchSalvage.FORGED),"SALVAGE: reinforcement protects gear")
	piece.plus = 0
	piece.amplify = "str"
	_check(BatchSalvage.reason(p,piece) == I18n.t(BatchSalvage.FORGED),"SALVAGE: amplification protects even at level zero")
	piece.amplify = ""
	piece.imprint_effect = "trophy_forest_trail"
	_check(BatchSalvage.reason(p,piece) == I18n.t(BatchSalvage.IMPRINT),"SALVAGE: imported imprint effects cannot be lost")
	piece.imprint_effect = ""
	piece.sockets = ["","","","",""]
	_check(not BatchSalvage.reason(p,piece).is_empty(),"SALVAGE: a default five-socket watch blocks disposal")
	var blue := _put(p,1,"iron_sword")
	blue.affixes = [{"id":"windsteel","value":5,"locked":true}]
	_check(BatchSalvage.reason(p,blue) == I18n.t(BatchSalvage.LOCKED),"SALVAGE: a locked affix protects the entire gear")
	blue.affixes[0].locked = false
	blue.legacy_roll = true
	_check(BatchSalvage.reason(p,blue) == I18n.t(BatchSalvage.LEGACY),"SALVAGE: old rolls stay safe")
	blue.legacy_roll = false
	_setup(p,blue)
	_check(BatchSalvage.reason(p,blue) == I18n.t(BatchSalvage.SETUP) and BatchSalvage.reason(p,_put(p,2,"iron_sword")).is_empty(),
		"SALVAGE: protect by the exact setup reference, leaving an identical spare available")
	p.kits._saved.clear()
	p.inventory._put(Inventory.Ref.equip("weapon"),blue)
	_check(BatchSalvage.reason(p,blue) == I18n.t(BatchSalvage.WORN) and BatchSalvage.quote(p,{1:blue}).is_empty(),"SALVAGE: a worn instance is protected even if a bag alias exists")
	p.inventory._put(Inventory.Ref.equip("weapon"),null)
	p.loot_filter.apply_save({"stats":["attack_speed"]})
	_check(not BatchSalvage.reason(p,blue).is_empty() and not p.loot_filter.hiding(),"SALVAGE: personal watches work even in highlight-only mode")
	_check(BatchSalvage.quote(p,{}).is_empty() and BatchSalvage.quote(p,{"1":blue}).is_empty() and BatchSalvage.quote(p,{2:null}).is_empty()
		and BatchSalvage.quote(p,{0:blue}).is_empty(),"SALVAGE: no empty, malformed or misplaced offers")
	await _drop(main)

func _test_salvage_trade() -> void:
	var main := await _spawn()
	var p := _player(main)
	_clear(p)
	var inv := p.inventory
	var a := _put(p,0)
	var b := _put(p,1,"iron_sword")
	var spare := _put(p,2,"iron_sword")
	var plan := BatchSalvage.quote(p,{1:b,0:a})
	_check(plan.get("count") == 2 and plan.get("materials") == {"iron_scrap":[6,16],"element_shard":[1,2]},
		"SALVAGE: add all minimum and maximum outputs without rolling")
	var rng := RandomNumberGenerator.new()
	rng.seed = 215
	var expected := RandomNumberGenerator.new()
	expected.seed = 215
	var initial := inv.to_save()
	var iron := inv.count_of("iron_scrap")
	var shards := inv.count_of("element_shard")
	var seen := []
	var listener := func() -> void: seen.append([inv.bag.equipment[0] == null,inv.bag.equipment[1] == null,inv.count_of("iron_scrap")-iron,inv.count_of("element_shard")-shards])
	inv.changed.connect(listener)
	var forged := plan.duplicate(true)
	if not forged.is_empty():
		forged.materials.iron_scrap[0] = 99
	_check(BatchSalvage.commit(p,forged,rng).is_empty() and BatchSalvage.commit(p,{},rng).is_empty(),"SALVAGE: reject tampered ranges and incomplete plans")
	inv._put(Inventory.Ref.bag("equipment",1),spare)
	var replaced := BatchSalvage.commit(p,plan,rng)
	inv._put(Inventory.Ref.bag("equipment",1),b)
	b.durability -= 0.1
	var damaged := BatchSalvage.commit(p,plan,rng)
	b.durability = b.def.durability
	b.favorite = true
	var protected := BatchSalvage.commit(p,plan,rng)
	b.favorite = false
	_check(replaced.is_empty() and damaged.is_empty() and protected.is_empty() and seen.is_empty() and inv.to_save() == initial and rng.state == expected.state,
		"SALVAGE: identity changes, fractional wear and new favorites abort the entire batch without RNG, payment or signals")
	_setup(p,b)
	_check(BatchSalvage.commit(p,plan,rng).is_empty() and seen.is_empty(),"SALVAGE: a new battle setup stops a pending trade")
	p.kits._saved.clear()
	plan = BatchSalvage.quote(p,{1:b,0:a})
	p.loot_filter.apply_save({"rarities":["uncommon"]})
	_check(BatchSalvage.commit(p,plan,rng).is_empty() and seen.is_empty(),"SALVAGE: a new watch stops an existing quote")
	p.loot_filter.apply_save({})
	plan = BatchSalvage.quote(p,{1:b,0:a})
	var white := GearDB.disassemble_roll(a.def,expected)
	var blue := GearDB.disassemble_roll(b.def,expected)
	var scrap: int = white.iron_scrap + blue.iron_scrap
	var receipt := BatchSalvage.commit(p,plan,rng)
	_check(receipt.get("got") == {"iron_scrap":scrap,"element_shard":blue.element_shard} and receipt.get("count") == 2 and rng.state == expected.state,
		"SALVAGE: normal per-item tables and rolls in bag order produce the receipt")
	_check(seen == [[true,true,scrap,blue.element_shard]] and inv.bag.equipment[2] == spare,
		"SALVAGE: one event observes final materials and all intended removals without touching the spare")
	_check(BatchSalvage.commit(p,plan,rng).is_empty() and seen.size() == 1 and rng.state == expected.state,"SALVAGE: cannot replay a successful receipt")
	inv.changed.disconnect(listener)
	await _drop(main)

func _smith(main: Node2D) -> ShopUI:
	var game := _game(main)
	var town := game.place as PlaceMap
	town.jump_to(Vector2i.LEFT)
	game.player.global_position = _npc_of(town.current,"Blacksmith").global_position + Vector2(70,50)
	await _step(4)
	game.open_shop("forge")
	await _step(2)
	var shop: ShopUI = main.get_node("ShopUI")
	shop.tab_button(ShopUI.Tab.DISASSEMBLE).pressed.emit()
	await _step(3)
	return shop

func _test_salvage_panel() -> void:
	var main := await _spawn()
	var p := _player(main)
	_clear(p)
	for i in 19:
		_put(p,i)
	var blue := _put(p,19,"iron_sword")
	blue.favorite = true
	var purple := _put(p,20,"knight_blade")
	p.inventory.changed.emit()
	var shop := await _smith(main)
	var panel := shop._salvage_panel
	_check(shop._batch_button.visible and shop.tab() == ShopUI.Tab.DISASSEMBLE,"SALVAGE UI: smith shows an explicit batch action on disassembly")
	await _mouse_click(shop._batch_button.get_global_rect().get_center())
	await _step(2)
	_check(panel.visible and panel._picked.is_empty() and panel._results.size() == 20 and panel._blocked.size() == 1
		and UiWindow.pinned() == UiWindow.find("shop"),"SALVAGE UI: no preselection, white and blue only, one protected row and modal pin")
	if not panel.visible:
		await _drop(main)
		return
	panel.pick(0)
	panel.page(1)
	panel.pick(0)
	_check(panel._picked.keys() == [0,8],"SALVAGE UI: manual selections persist between pages")
	panel.toggle_rarity("rare")
	panel._query.text = "knight_blade"
	await _step(2)
	panel.select_all()
	_check(panel._picked.size() == 3 and panel._picked.get(20) == purple and panel._results == [20],"SALVAGE UI: rarity opt-in and a new query retain other selected results")
	panel.toggle_rarity("rare")
	_check(not panel._picked.has(20),"SALVAGE UI: removing a rarity deselects its hidden rows")
	panel.clear_selection()
	panel._query.text = ""
	await _step(2)
	panel.select_all()
	_check(panel._picked.size() == 19 and not panel._picked.has(19) and panel._plan.get("materials") == {"iron_scrap":[38,114]},
		"SALVAGE UI: select all spans every result page and skips favorites")
	panel._query.text = "iron_sword"
	await _step(2)
	_check(panel._outside == 19,"SALVAGE UI: explicitly counts selections outside the current search")
	var before := p.inventory.to_save()
	panel.apply()
	_check(panel._review.get("count") == 19 and panel._results.size() == 19 and p.inventory.to_save() == before,
		"SALVAGE UI: first confirmation reviews even rows hidden by the current query, without side effects")
	panel.cancel()
	_check(panel._review.is_empty() and panel.visible and panel._picked.size() == 19,"SALVAGE UI: back from review preserves selection")
	panel.apply()
	p.inventory.bag.equipment[0].favorite = true
	panel.apply()
	_check(panel._invalid and panel._receipt.is_empty() and panel._picked.is_empty() and p.inventory.bag.equipment[1] != null,
		"SALVAGE UI: an invalidated review returns to selection without consuming another item")
	panel._query.text = ""
	await _step(2)
	panel.select_all()
	panel.apply()
	panel.apply()
	_check(panel._receipt.get("count") == 18 and panel._receipt.get("got",{}).has("iron_scrap") and p.inventory.bag.equipment[19] == blue
		and p.inventory.bag.equipment[20] == purple,"SALVAGE UI: second confirmation displays the actual payout and leaves excluded gear in place")
	panel.apply()
	_check(not panel.visible and UiWindow.pinned() == null and shop.is_open(),"SALVAGE UI: closing a receipt unpins the counter")
	shop._batch_button.pressed.emit()
	_game(main).close_shop()
	_check(not panel.visible and UiWindow.pinned() == null,"SALVAGE UI: leaving the smith also closes the modal")
	await _drop(main)

func _test_salvage_favorites() -> void:
	var main := await _spawn()
	var p := _player(main)
	_clear(p)
	var inv := p.inventory
	var piece := _put(p,0,"iron_sword")
	var ref := Inventory.Ref.bag("equipment",0)
	piece.favorite = true
	inv.changed.emit()
	var shop := await _smith(main)
	_check(not shop._eligible(inv,piece),"SALVAGE FAVORITE: hidden from single disassembly")
	shop._disassemble(ref)
	shop.tab_button(ShopUI.Tab.SELL).pressed.emit()
	_check(not shop._eligible(inv,piece) and not shop._batch_button.visible,"SALVAGE FAVORITE: also hidden from single sale")
	shop._sell(ref)
	_check(inv.stack_at(ref) == piece and not shop._confirm.visible,"SALVAGE FAVORITE: sale and salvage shortcuts cannot consume it")
	shop.tab_button(ShopUI.Tab.ENHANCE).pressed.emit()
	piece.plus = GearDB.max_plus("weapon")-1
	shop.use_ticket = false
	shop._reinforce(ref)
	_check(not shop._confirm.visible and shop._status.text == I18n.t("Remove the favorite first or use a protection ticket."),
		"SALVAGE FAVORITE: risky reinforcement warns before opening the destructive prompt")
	inv.add(ItemDB.item(GearDB.ticket_item()),1)
	shop.use_ticket = true
	shop._reinforce(ref)
	_check(shop._confirm.visible and shop._pending_ticket,"SALVAGE FAVORITE: reinforcement with a ticket remains possible")
	shop.cancel_confirm()
	await _drop(main)
