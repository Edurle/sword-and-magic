extends "res://tests/harness.gd"
## 交易走正式背包、装备槽和消耗路径。预览、失败、成功各自核对词条、秘纹、支出与通知顺序。
const IRON := "iron_scrap"
const SHARD := "element_shard"
const SOUL := "soul_essence"

func _line(id: String, value: int, locked := false) -> Dictionary:
	return {"id":id,"value":value,"locked":locked}

func _stamp(id: String, value: int, item := "knight_blade") -> Dictionary:
	return {"item":item,"id":id,"value":value}

func _blue() -> ItemStack:
	var piece := ItemStack.new(ItemDB.item("iron_sword"))
	piece.affixes = [_line("windsteel",5),_line("blue_heartwood",10),_line("blue_dew",10,true)]
	return piece

func _purple() -> ItemStack:
	var piece := ItemStack.new(ItemDB.item("knight_blade"))
	piece.affixes = [_line("surge_chain",75),_line("might",7)]
	return piece

func _funded() -> Inventory:
	var inv := Inventory.new()
	inv.gold = 5000
	inv._add_quiet(ItemDB.item(IRON),100)
	inv._add_quiet(ItemDB.item(SHARD),50)
	inv._add_quiet(ItemDB.item(SOUL),5)
	return inv

func _fee(gold: int, iron: int, shards: int, souls := 0) -> Dictionary:
	var materials := {SHARD:shards}
	if iron > 0:
		materials[IRON] = iron
	if souls > 0:
		materials[SOUL] = souls
	return {"gold":gold,"materials":materials}

func _test_affix_forge_weave() -> void:
	var inv := _funded()
	var ref := Inventory.Ref.equip("weapon")
	var piece := _blue()
	inv._put(ref,piece)
	_check(AffixForge.eligible(piece) and AffixForge.eligible(_purple()) and not AffixForge.eligible(null)
		and not AffixForge.eligible(ItemStack.new(piece.def)),"WEAVE: only rolled items enter the forge")
	piece.legacy_roll = true
	_check(not AffixForge.eligible(piece) and AffixForge.options(piece,0).is_empty(),"WEAVE: no conversion of legacy rolls")
	piece.legacy_roll = false
	var badge := ItemStack.new(ItemDB.item("scout_badge"))
	badge.affixes = [_line("surge_chain",75)]
	_check(not AffixForge.eligible(badge),"WEAVE: a rolled set piece stays outside the forge")
	var choices := AffixForge.options(piece,0)
	_check("blue_grip" in choices and "windsteel" not in choices and "blue_dew" not in choices and "might" not in choices
		and "art_echo" not in choices and AffixForge.options(piece,2).is_empty(),"WEAVE: list only unused eligible blue stats on unlocked lines")
	_check(AffixForge.quote(inv,ref,piece,"weave",0,"windsteel").is_empty() and AffixForge.quote(inv,ref,piece,"weave",3,"blue_dew").is_empty()
		and AffixForge.quote(inv,ref,piece,"weave",0,"might").is_empty() and AffixForge.quote(inv,ref,piece,"weave",2,"blue_grip").is_empty()
		and AffixForge.quote(inv,ref,piece,"temper",2).is_empty(),"WEAVE: no repeated stat, cross-pool pick or change to a locked row")
	_check(AffixForge.quote(inv,ref,piece,"weave",4,"blue_grip").is_empty() and AffixForge.quote(inv,ref,piece,"temper",3).is_empty()
		and AffixForge.quote(inv,ref,piece,"temper",-1).is_empty() and AffixForge.quote(inv,ref,piece,"extract",0).is_empty()
		and AffixForge.quote(inv,ref,piece,"weave",0,"blue_grip",-1,2).is_empty(),"WEAVE: reject gaps, wrong action, nonexistent row or bulk weaving")
	var single := AffixForge.quote(inv,ref,piece,"temper",0)
	_check(single.get("cost") == _fee(120,2,1) and single.get("line") == _line("windsteel",6),"WEAVE: temper defaults to one point")
	var all := AffixForge.quote(inv,ref,piece,"temper",1,"",-1,14)
	_check(all.get("steps") == 14 and all.get("cost") == _fee(1680,28,14) and all.get("line") == _line("blue_heartwood",24)
		and piece.affixes[1].value == 10,"WEAVE: quote fourteen HP points at linear cost without modifying the roll")
	_check(AffixForge.quote(inv,ref,piece,"temper",1,"",-1,15).is_empty() and AffixForge.quote(inv,ref,piece,"temper",1,"",-1,0).is_empty()
		and AffixForge.quote(inv,ref,piece,"temper",1,"",-1,-1).is_empty(),"WEAVE: enforce the remaining blue range and positive steps")
	_check(AffixForge.commit(inv,ref,piece,all) and piece.affixes[1] == _line("blue_heartwood",24)
		and AffixForge.quote(inv,ref,piece,"temper",1).is_empty(),"WEAVE: reaching the blue ceiling disables further tempering")
	var swap := AffixForge.quote(inv,ref,piece,"weave",0,"blue_pulse")
	_check(swap.get("cost") == _fee(160,6,1) and AffixForge.commit(inv,ref,piece,swap) and piece.affixes[0] == _line("blue_pulse",4)
		and "windsteel" in AffixForge.options(piece,0),"WEAVE: change stat at its legal minimum and release the old stat")
	var fourth := AffixForge.quote(inv,ref,piece,"weave",3,"blue_grip")
	_check(fourth.get("cost") == _fee(380,10,3) and AffixForge.commit(inv,ref,piece,fourth)
		and piece.affixes.size() == 4 and piece.affixes[3] == _line("blue_grip",1),"WEAVE: append the fourth affix at the fourth-row price")
	var fifth := AffixForge.quote(inv,ref,piece,"weave",4,"blue_footing")
	_check(fifth.get("cost") == _fee(850,16,5,1) and AffixForge.commit(inv,ref,piece,fifth)
		and piece.affixes.size() == 5 and piece.affixes[4] == _line("blue_footing",1) and piece.affixes[2] == _line("blue_dew",10,true)
		and AffixForge.options(piece,5).is_empty(),"WEAVE: a fifth affix costs essence and never allows a sixth")
	_check(inv.gold == 1930 and inv.count_of(IRON) == 40 and inv.count_of(SHARD) == 27 and inv.count_of(SOUL) == 4,"WEAVE: charge the exact aggregate resources once")

func _test_affix_forge_extract() -> void:
	var inv := _funded()
	var ref := Inventory.Ref.bag("equipment",0)
	var piece := _purple()
	var equipped := Inventory.Ref.equip("weapon")
	inv._put(equipped,piece)
	_check(AffixForge.quote(inv,equipped,piece,"extract",0).is_empty(),"EXTRACT: equipped gear is never destroyed")
	inv._put(equipped,null)
	inv._put(ref,piece)
	_check(AffixForge.quote(inv,ref,piece,"extract",1).is_empty() and AffixForge.quote(inv,ref,piece,"extract",0,"",-1,2).is_empty()
		and AffixForge.quote(inv,ref,piece,"temper",0).is_empty(),"EXTRACT: only a single special purple affix may be extracted")
	piece.affixes[1].locked = true
	_check(AffixForge.quote(inv,ref,piece,"extract",0).is_empty(),"EXTRACT: even a lock on a different line protects the entire gear")
	piece.affixes[1].locked = false
	piece.plus = 1
	_check(AffixForge.quote(inv,ref,piece,"extract",0).is_empty(),"EXTRACT: reinforced gear is protected")
	piece.plus = 0
	piece.amplify = "str"
	_check(AffixForge.quote(inv,ref,piece,"extract",0).is_empty(),"EXTRACT: zero-level amplified gear is protected")
	piece.amplify = ""
	piece.durability = 0
	_check(AffixForge.quote(inv,ref,piece,"extract",0).is_empty(),"EXTRACT: repair broken gear first")
	piece.durability = piece.def.durability
	var stamp := _stamp("surge_chain",75)
	inv.etchings.append(stamp.duplicate())
	var plan := AffixForge.quote(inv,ref,piece,"extract",0)
	_check(plan.get("cost") == _fee(450,0,4,1) and plan.get("line") == _line("surge_chain",75)
		and inv.etchings.size() == 1 and inv.stack_at(ref) == piece,"EXTRACT: read-only preview preserves the exact mechanic")
	var seen := []
	var paid := func(n: int) -> void: seen.append([n,inv.stack_at(ref) == null,inv.etchings.size(),inv.count_of(SHARD),inv.count_of(SOUL)])
	var changed := func() -> void: seen.append("changed")
	inv.gold_changed.connect(paid)
	inv.changed.connect(changed)
	_check(AffixForge.commit(inv,ref,piece,plan) and inv.stack_at(ref) == null and inv.etchings == [stamp,stamp]
		and not AffixForge.commit(inv,ref,piece,plan),"EXTRACT: sacrifice once for a second identical etching with source intact")
	_check(seen == [[-450,true,2,46,4],"changed"],"EXTRACT: both listeners see the final inventory and payment exactly once")
	inv.gold_changed.disconnect(paid)
	inv.changed.disconnect(changed)

func _test_affix_forge_infuse() -> void:
	var inv := _funded()
	var ref := Inventory.Ref.equip("weapon")
	var piece := ItemStack.new(ItemDB.item("wolf_fang_dagger"))
	piece.affixes = [_line("art_echo",30),_line("hawk_eye",2),_line("surge_chain",74,true)]
	piece.plus = 3
	var identity := piece.ensure_uid()
	inv._put(ref,piece)
	inv.etchings = [_stamp("pact_steady",25),_stamp("pact_slow",30),_stamp("surge_chain",75),_stamp("art_echo",30)]
	_check(AffixForge.quote(inv,ref,piece,"infuse",0,"",-1).is_empty() and AffixForge.quote(inv,ref,piece,"infuse",0,"",4).is_empty()
		and AffixForge.quote(inv,ref,piece,"infuse",0,"",1,2).is_empty(),"INFUSE: select exactly one existing etching")
	_check(AffixForge.quote(inv,ref,piece,"infuse",2,"",1).is_empty() and AffixForge.quote(inv,ref,piece,"infuse",3,"",1).is_empty(),
		"INFUSE: neither overwrite a lock nor append a new row")
	_check(AffixForge.quote(inv,ref,piece,"infuse",0,"",0).is_empty() and not AffixForge.quote(inv,ref,piece,"infuse",1,"",0).is_empty(),
		"INFUSE: a pact conflicts with existing critical chance unless it replaces that very stat")
	_check(AffixForge.quote(inv,ref,piece,"infuse",1,"",2).is_empty(),"INFUSE: no duplicate stat even if the other copy is locked")
	_check(AffixForge.quote(inv,ref,piece,"infuse",0,"",3).is_empty(),"INFUSE: no same-stat sidegrade")
	inv.etchings[3].value = 29
	_check(AffixForge.quote(inv,ref,piece,"infuse",0,"",3).is_empty(),"INFUSE: no same-stat downgrade")
	inv.etchings[3].value = 31
	_check(not AffixForge.quote(inv,ref,piece,"infuse",0,"",3).is_empty(),"INFUSE: a stronger same-stat etching is welcome")
	var bag := Inventory.Ref.bag("equipment",0)
	var boots := ItemStack.new(ItemDB.item("swift_boots"))
	boots.affixes = [_line("pact_life",23)]
	inv._put(bag,boots)
	_check(AffixForge.blocker(inv,bag,boots,"infuse",0,"",1) == "This etching does not fit this slot."
		and not AffixForge.quote(inv,bag,boots,"infuse",0,"",3).is_empty(),"INFUSE: a weapon etching must also exist in the recipient pool")
	inv.etchings[3].item = "iron_sword"
	_check(AffixForge.quote(inv,ref,piece,"infuse",0,"",3).is_empty(),"INFUSE: reject an impossible source despite a valid target")
	var higher := _purple()
	inv._put(bag,higher)
	inv.etchings[3] = _stamp("art_echo",27,"wolf_fang_dagger")
	# 当前机制词条没有等级斜率，临时给其中一条加斜率以分开来源与目标的合法范围。
	var entry := GearDB.affix_entry("art_echo")
	var original := int(entry.per_level)
	entry.per_level = 2
	var reason := AffixForge.blocker(inv,bag,higher,"infuse",1,"",3)
	entry.per_level = original
	_check(reason == "The value is outside this item's range.","INFUSE: target range is checked independently of the donor")
	var plan := AffixForge.quote(inv,ref,piece,"infuse",0,"",1)
	_check(plan.get("cost") == _fee(680,0,6,1) and plan.get("line") == _line("pact_slow",30),"INFUSE: quote original strength and the transfer price")
	_check(AffixForge.commit(inv,ref,piece,plan) and piece.affixes == [_line("pact_slow",30),_line("hawk_eye",2),_line("surge_chain",74,true)]
		and piece.plus == 3 and piece.uid == identity and inv.stack_at(ref) == piece,"INFUSE: transplant into equipped gear without replacing its identity or other lines")
	_check(inv.etchings == [_stamp("pact_steady",25),_stamp("surge_chain",75),_stamp("art_echo",27,"wolf_fang_dagger")]
		and inv.gold == 4320 and inv.count_of(SHARD) == 44 and inv.count_of(SOUL) == 4,"INFUSE: consume only the selected etching and exact resources")

func _test_affix_forge_trade() -> void:
	AffixForge.ensure_loaded()
	_check(AffixForge.errors.is_empty() and not AffixForge._rules.is_empty(),"TRADE: complete price table loads cleanly")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AffixForge.PATH))
	var valid := true
	for invalid: Variant in [null,{},{"gold":0,"materials":{IRON:1}},{"gold":1,"materials":{"iron_sword":1}},{"gold":1,"materials":{SHARD:1.5}}]:
		var copy := raw.duplicate(true)
		copy.temper = invalid
		var errors: Array[String] = []
		valid = valid and AffixForge.parse(copy,errors).is_empty() and not errors.is_empty()
	_check(valid,"TRADE: reject malformed, non-material or fractional prices")
	var inv := Inventory.new()
	var ref := Inventory.Ref.bag("equipment",0)
	var piece := _purple()
	inv._put(ref,piece)
	inv.etchings = [_stamp("pact_slow",30)]
	var plan := AffixForge.quote(inv,ref,piece,"infuse",1,"",0)
	var original := piece.to_save()
	var seen := []
	var paid := func(n: int) -> void: seen.append([n,piece.affixes[1].id,inv.etchings.size(),inv.gold,inv.count_of(SHARD),inv.count_of(SOUL)])
	var changed := func() -> void: seen.append("changed")
	inv.gold_changed.connect(paid)
	inv.changed.connect(changed)
	inv.gold = 680
	inv._add_quiet(ItemDB.item(SHARD),6)
	var missing := AffixForge.commit(inv,ref,piece,plan)
	inv._add_quiet(ItemDB.item(SOUL),1)
	inv.gold -= 1
	var poor := AffixForge.commit(inv,ref,piece,plan)
	_check(not plan.is_empty() and not missing and not poor and piece.to_save() == original and inv.etchings == [_stamp("pact_slow",30)]
		and inv.gold == 679 and inv.count_of(SHARD) == 6 and inv.count_of(SOUL) == 1 and seen.is_empty(),"TRADE: missing funds or materials never consumes a stamp, item or currency")
	inv.gold += 1
	var rejects := true
	for key: String in ["action","index","choice","stamp","steps","line","cost","etching","source"]:
		var bad := plan.duplicate(true)
		bad[key] = {"action":"extract","index":0,"choice":0,"stamp":"0","steps":0,"line":_line("pact_slow",99),"cost":{},"etching":{},"source":[]}[key]
		rejects = rejects and not AffixForge.commit(inv,ref,piece,bad)
	_check(rejects and not AffixForge.commit(inv,ref,piece,{}) and seen.is_empty(),"TRADE: reject malformed and tampered offers")
	var twin := _purple()
	inv._put(ref,twin)
	var swapped := AffixForge.commit(inv,ref,twin,plan)
	var moved := AffixForge.commit(inv,ref,piece,plan)
	inv._put(ref,piece)
	piece.affixes[0].value += 1
	var stale := AffixForge.commit(inv,ref,piece,plan)
	piece.affixes[0].value -= 1
	_check(not swapped and not moved and not stale and seen.is_empty(),"TRADE: moved, identical replacement or edited gear invalidates the offer")
	if inv.etchings.size() == 1:
		inv.etchings[0].item = "wolf_fang_dagger"
		_check(not AffixForge.commit(inv,ref,piece,plan) and seen.is_empty(),"TRADE: a different source invalidates even an otherwise identical stamp")
		if not inv.etchings.is_empty():
			inv.etchings[0].item = "knight_blade"
	_check(AffixForge.commit(inv,ref,piece,plan) and not AffixForge.commit(inv,ref,piece,plan)
		and seen == [[-680,"pact_slow",0,0,0,0],"changed"],"TRADE: result and costs become visible together and refreshing happens only once")
	inv.gold_changed.disconnect(paid)
	inv.changed.disconnect(changed)
