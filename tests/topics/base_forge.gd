extends "res://tests/harness.gd"
## 加工费用按每点与每孔分别核算。真实背包、装备槽、材料消耗与信号顺序一起检查。
const IRON := "iron_scrap"
const SHARD := "element_shard"
const SOUL := "soul_essence"
const DEW := "slime_jelly"
const HEART := "heart_briar"

func _piece(quality := 0) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item("training_sword"))
	piece.quality = quality
	piece.sockets = [DEW,HEART,DEW]
	return piece

func _fee(gold: int, iron := 0, shards := 0, souls := 0) -> Dictionary:
	var materials := {}
	if iron > 0:
		materials[IRON] = iron
	if shards > 0:
		materials[SHARD] = shards
	if souls > 0:
		materials[SOUL] = souls
	return {"gold":gold,"materials":materials}

func _test_base_forge_prices() -> void:
	BaseForge.ensure_loaded()
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BaseForge.PATH))
	_check(BaseForge.errors.is_empty() and not BaseForge._rules.is_empty(),"FORGE: complete material and gold prices load")
	var rejects := true
	for invalid: Variant in [null,{},{"gold":0,"materials":{IRON:1}},{"gold":1,"materials":{"training_sword":1}},
			{"gold":1,"materials":{"unknown":1}},{"gold":ShopDB.gold_max()+1,"materials":{IRON:1}},
			{"gold":1,"materials":{IRON:ItemStack.SAFE_COUNT + 1}},{"gold":1,"materials":{IRON:1.5}},{"gold":true,"materials":{IRON:2}}]:
		var copy := raw.duplicate(true)
		copy.expand["4"] = invalid
		var errors: Array[String] = []
		rejects = rejects and BaseForge.parse(copy,errors).is_empty() and not errors.is_empty()
	_check(rejects,"FORGE: reject incomplete costs, non-material items, booleans and fractional counts")
	var inv := Inventory.new()
	var ref := Inventory.Ref.bag("equipment",0)
	var piece := _piece()
	inv._put(ref,piece)
	var initial := BaseForge.quote(inv,ref,piece,"polish")
	_check(initial.get("quality") == 101 and initial.get("cost") == _fee(150,4,1) and piece.quality == 0 and inv.words.is_empty(),"FORGE: zero is neutral quality and an unfunded quote stays read-only")
	var grid := true
	for grade in range(90,111):
		piece.quality = grade
		for amount in range(1,6):
			var result := BaseForge.quote(inv,ref,piece,"polish",amount)
			var goal := grade+amount
			if goal > 110:
				grid = grid and result.is_empty()
				continue
			var a := maxi(0,mini(goal,100)-grade)
			var b := maxi(0,mini(goal,105)-maxi(grade,100))
			var c := maxi(0,mini(goal,109)-maxi(grade,105))
			var d := int(goal == 110)
			var expected := _fee(50*a+150*b+400*c+800*d,2*a+4*b+6*c+10*d,b+3*c+5*d,d)
			grid = grid and result.get("quality") == goal and result.get("cost") == expected and piece.quality == grade
	_check(grid,"FORGE: every quality and batch uses marginal prices and never crosses 110")
	piece.quality = 98
	_check(BaseForge.quote(inv,ref,piece,"polish",5).get("cost") == _fee(550,16,3),"FORGE: 98 to 103 pays two inexpensive and three intermediate steps")
	_check(BaseForge.quote(inv,ref,piece,"polish",6).is_empty() and BaseForge.quote(inv,ref,piece,"polish",0).is_empty()
		and BaseForge.quote(inv,ref,piece,"expand",2).is_empty() and BaseForge.quote(inv,ref,piece,"unknown").is_empty(),"FORGE: reject unsupported modes and batch sizes")
	var valid := true
	for id: String in ItemDB.ids():
		var def := ItemDB.item(id)
		if WhiteSockets.accepts(def):
			var white := ItemStack.new(def)
			white.sockets = ["","",""]
			inv._put(ref,white)
			valid = valid and not BaseForge.quote(inv,ref,white,"polish").is_empty()
	_check(valid,"FORGE: every socketable white base can be polished")

func _test_base_forge_sockets() -> void:
	var inv := Inventory.new()
	var ref := Inventory.Ref.equip("weapon")
	var piece := _piece()
	inv._put(ref,piece)
	inv.gold = 1200
	inv.add(ItemDB.item(IRON),30)
	inv.add(ItemDB.item(SHARD),7)
	inv.add(ItemDB.item(SOUL))
	_check(BaseForge.quote(inv,ref,piece,"seal").is_empty(),"FORGE: never shrink below three active sockets")
	var fourth := BaseForge.quote(inv,ref,piece,"expand")
	_check(fourth.get("holes") == [DEW,HEART,DEW,""] and fourth.get("capacity") == 4 and fourth.get("cost") == _fee(300,10,2)
		and BaseForge.commit(inv,ref,piece,fourth) and piece.quality == 0 and piece.socket_capacity == 0,"FORGE: buy an empty fourth socket without rolling quality or losing materials")
	var fifth := BaseForge.quote(inv,ref,piece,"expand")
	_check(fifth.get("cost") == _fee(900,20,5,1) and BaseForge.commit(inv,ref,piece,fifth)
		and piece.max_sockets() == 5 and piece.sockets.size() == 5 and BaseForge.quote(inv,ref,piece,"expand").is_empty(),"FORGE: the fifth and final socket uses its own price")
	_check(inv.gold == 0 and inv.count_of(IRON) == 0 and inv.count_of(SHARD) == 0 and inv.count_of(SOUL) == 0,"FORGE: exact two-socket payment with no additional charge")
	var valid := true
	for size in [4,3]:
		var seal := BaseForge.quote(inv,ref,piece,"seal")
		valid = valid and seal.get("cost") == _fee(0) and seal.get("capacity") == 5 and BaseForge.commit(inv,ref,piece,seal)
		valid = valid and piece.socket_capacity == 5 and piece.sockets.size() == size
	_check(valid and RuneWords.on_piece(piece) == "briar" and "briar" in inv.words,"FORGE: two free seals restore the original rare word and remember five sockets")
	for size in [4,5]:
		var restore := BaseForge.quote(inv,ref,piece,"expand")
		valid = valid and restore.get("cost") == _fee(0) and BaseForge.commit(inv,ref,piece,restore)
		valid = valid and piece.max_sockets() == 5 and piece.sockets.size() == size
	_check(valid and piece.socket_capacity == 0 and piece.sockets == [DEW,HEART,DEW,"",""] and RuneWords.on_piece(piece) == "","FORGE: unseal for free and clear redundant capacity at the limit")
	var order: Array[String] = ["",DEW,"",HEART,DEW]
	var plan := BaseForge.quote(inv,ref,piece,"reorder",1,order)
	order[0] = IRON
	_check(plan.get("cost") == _fee(0) and BaseForge.commit(inv,ref,piece,plan)
		and piece.sockets == ["",DEW,"",HEART,DEW] and inv.count_of(HEART) == 0 and inv.count_of(DEW) == 0,"FORGE: reorder blanks, repeated materials and rare hearts without a bag trade")
	_check(BaseForge.quote(inv,ref,piece,"seal").is_empty() and BaseForge.quote(inv,ref,piece,"reorder",1,piece.sockets).is_empty(),"FORGE: a filled last socket cannot be sealed and a no-op cannot be submitted")
	_check(BaseForge.quote(inv,ref,piece,"reorder",1,[HEART,HEART,DEW,"",""]).is_empty()
		and BaseForge.quote(inv,ref,piece,"reorder",1,[DEW,HEART,DEW,""]).is_empty(),"FORGE: compare multiplicities and exact socket counts")

func _test_base_forge_commit() -> void:
	var inv := Inventory.new()
	var ref := Inventory.Ref.bag("equipment",0)
	var piece := _piece(105)
	piece.plus = 4
	piece.ensure_uid()
	var uid := piece.uid
	inv._put(ref,piece)
	var plan := BaseForge.quote(inv,ref,piece,"polish",5)
	var expected := _fee(2400,34,17,1)
	_check(plan.get("cost") == expected,"FORGE: polishing to the cap requires one soul essence")
	var seen := []
	var paid := func(n: int) -> void: seen.append([n,piece.quality,inv.gold,inv.count_of(IRON),inv.count_of(SHARD),inv.count_of(SOUL),"briar" in inv.words])
	var changed := func() -> void: seen.append("changed")
	inv.gold_changed.connect(paid)
	inv.changed.connect(changed)
	inv.gold = 2400
	inv._put(Inventory.Ref.bag("material",0),ItemStack.new(ItemDB.item(IRON),14))
	inv._put(Inventory.Ref.bag("material",1),ItemStack.new(ItemDB.item(IRON),20))
	inv._add_quiet(ItemDB.item(SHARD),17)
	var missing := BaseForge.commit(inv,ref,piece,plan)
	inv._add_quiet(ItemDB.item(SOUL),1)
	inv.gold -= 1
	var poor := BaseForge.commit(inv,ref,piece,plan)
	_check(not missing and not poor and inv.count_of(IRON) == 34 and inv.count_of(SHARD) == 17 and inv.gold == 2399 and inv.words.is_empty() and seen.is_empty(),"FORGE: missing currency or materials never consumes another ingredient or emits events")
	inv.gold += 1
	var protected := true
	for key: String in ["amount","action","capacity","quality","cost","holes","order","source"]:
		var bad := plan.duplicate(true)
		bad[key] = {"amount":1,"action":"expand","capacity":5,"quality":109,"cost":_fee(0),"holes":[DEW,DEW,HEART],"order":[false],"source":[]}[key]
		protected = protected and not BaseForge.commit(inv,ref,piece,bad)
	_check(protected and not BaseForge.commit(inv,ref,piece,{}) and piece.quality == 105 and inv.gold == 2400 and seen.is_empty(),"FORGE: malformed or tampered plans are rejected before any write")
	var twin := _piece(105)
	inv._put(ref,twin)
	var swapped := BaseForge.commit(inv,ref,twin,plan)
	inv._put(ref,piece)
	piece.durability = 0
	_check(BaseForge.quote(inv,ref,piece,"expand").is_empty(),"FORGE: broken equipment cannot obtain a new quote")
	var broken := BaseForge.commit(inv,ref,piece,plan)
	piece.durability = piece.def.durability
	_check(not swapped and not broken and seen.is_empty() and inv.gold == 2400,"FORGE: an identical replacement or newly broken item invalidates the old quote")
	var another := Inventory.Ref.bag("equipment",1)
	inv._put(another,twin)
	var locked := Inventory.Ref.bag("equipment",Inventory.TAB_GRID.x)
	inv.open_rows = 1
	inv._put(locked,piece)
	_check(BaseForge.quote(inv,another,piece,"expand").is_empty() and not BaseForge.quote(inv,locked,piece,"expand").is_empty(),"FORGE: reject a misplaced reference but ignore legacy row locks")
	inv._put(locked,null)
	var changed_order := BaseForge.quote(inv,ref,piece,"reorder",1,[HEART,DEW,DEW])
	piece.sockets = [DEW,DEW,HEART]
	_check(not BaseForge.commit(inv,ref,piece,changed_order),"FORGE: reject a stale order even with identical material counts")
	piece.sockets = [DEW,HEART,DEW]
	_check(BaseForge.commit(inv,ref,piece,plan) and not BaseForge.commit(inv,ref,piece,plan) and seen == [[-2400,110,0,0,0,0,true],"changed"],"FORGE: discovery, result and split-stack payment are visible together before a single inventory refresh")
	_check(piece.quality == 110 and piece.uid == uid and piece.plus == 4 and piece.sockets == [DEW,HEART,DEW] and plan.get("cost") == expected,"FORGE: retain identity, enhancement, materials and the original preview")
	inv.gold_changed.disconnect(paid)
	inv.changed.disconnect(changed)
	piece.legacy_roll = true
	var legacy := BaseForge.quote(inv,ref,piece,"expand")
	piece.legacy_roll = false
	var quick := Inventory.Ref.quick(0)
	inv._put(quick,piece)
	_check(legacy.is_empty() and BaseForge.quote(inv,quick,piece,"expand").is_empty() and BaseForge.quote(inv,null,piece,"expand").is_empty(),"FORGE: quick slots, legacy affixes and missing references cannot be processed")
