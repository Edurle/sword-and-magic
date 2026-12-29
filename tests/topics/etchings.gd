extends "res://tests/harness.gd"
## 紫装秘纹是每个角色独有的消耗品。重复行代表不同的实物，修复存档时保持相对顺序。
const EDGE := {"item":"knight_blade", "id":"art_edge", "value":2}
const PACT := {"item":"stormcaller_ring", "id":"pact_life", "value":18}
const SURGE := {"item":"raptor_pauldron", "id":"surge_area", "value":50}

func _test_etching_rules() -> void:
	_check(Inventory.valid_etching(EDGE) and Inventory.valid_etching(PACT) and Inventory.valid_etching(SURGE),
		"ETCH: an art, pact and surge all qualify on their own rare sources")
	_check(Inventory.valid_etching(EDGE.merged({"value":1.0}, true)) and Inventory.valid_etching(PACT.merged({"value":28}, true)),
		"ETCH: the inclusive endpoints and integral JSON floats are valid")
	_check(not Inventory.valid_etching(SURGE.merged({"value":29}, true)) and not Inventory.valid_etching(SURGE.merged({"value":51}, true)),
		"ETCH: reject both sides of the actual roll range instead of clamping")
	_check(not Inventory.valid_etching({"item":"knight_blade", "id":"steel_edge", "value":5})
		and not Inventory.valid_etching(EDGE.merged({"id":"unknown"}, true)), "ETCH: ordinary lines and unknown ids are not mechanics")
	_check(not Inventory.valid_etching(EDGE.merged({"item":"swift_boots"}, true)), "ETCH: a valid mechanic must belong to the source slot")
	var accepted := []
	for source: String in ["missing", "potion_hp_small", "training_sword", "iron_sword", "ember_blade", "moonlit_sabre", "bell_axe"]:
		if Inventory.valid_etching(EDGE.merged({"item":source}, true)):
			accepted.append(source)
	_check(accepted.is_empty(), "ETCH: non-rare and non-equipment sources rejected " + str(accepted))
	# 临时放宽一条词条的池限制，单独验证套装仍不属于现制散件。
	var art := GearDB.affix_entry("art_edge")
	var flag: bool = art.variable_only
	art.variable_only = false
	var in_pool := art in GearDB.affix_pool_for(ItemDB.item("fault_ring"))
	var set_allowed := Inventory.valid_etching(EDGE.merged({"item":"fault_ring"}, true))
	art.variable_only = flag
	_check(in_pool and not set_allowed, "ETCH: even an eligible line on set gear cannot be a source")
	var malformed := [null, true, "edge", [], {}, EDGE.merged({"locked":false}), EDGE.merged({"item":1}, true),
		EDGE.merged({"id":null}, true), {"item":"knight_blade", "id":"art_edge", "power":2}]
	for value: Variant in [null, false, "2", 1.5, -1, INF, NAN]:
		malformed.append(EDGE.merged({"value":value}, true))
	_check(not malformed.any(Inventory.valid_etching), "ETCH: exact fields, string ids and finite whole values are required")

func _test_etching_save() -> void:
	var inv := Inventory.new()
	_check(not inv.to_save().has("etchings"), "ETCH: an empty collection adds no save field")
	inv.etchings = [EDGE.duplicate(), PACT.duplicate(), EDGE.duplicate(), SURGE.duplicate()]
	var expected := inv.etchings.duplicate(true)
	var raw := _sample_save()
	raw.player.inventory = inv.to_save()
	inv.etchings[0].value = 1
	inv.etchings.remove_at(1)
	_check(raw.player.inventory.etchings == expected, "ETCH: a snapshot owns its array and its rows")
	_wipe_save()
	var wrote := SaveDB.write(raw)
	var clean := SaveDB.read()
	_wipe_save()
	_check(wrote and clean.get("version") == 20 and SaveDB.errors.is_empty() and clean.player.inventory.get("etchings") == expected,
		"ETCH: v20 disk round trip preserves duplicate items and order")
	if clean.is_empty() or clean.player.inventory.get("etchings", []).size() != expected.size():
		return
	_check(clean.player.inventory.etchings[0].value is int, "ETCH: sanitized JSON values are integers")
	var other := Inventory.new()
	other.apply_save(clean.player.inventory)
	_check(other.etchings == expected and other.stat_totals().is_empty(), "ETCH: unspent copies grant no passive stats")
	if other.etchings.size() != expected.size():
		return
	other.etchings[0].value = 1
	_check(other.etchings[2] == EDGE and clean.player.inventory.etchings == expected, "ETCH: copies and the save snapshot are independent")
	other.etchings.remove_at(0)
	inv.apply_save(JSON.parse_string(JSON.stringify(other.to_save())))
	_check(inv.etchings == [PACT, EDGE, SURGE] and inv.etchings[0].value is int,
		"ETCH: spending the first copy keeps later copies in their original order")
	inv.apply_save(_sample_save().player.inventory)
	_check(inv.etchings.is_empty() and not inv.to_save().has("etchings"), "ETCH: switching characters clears the previous stock")

func _test_etching_repair() -> void:
	var raw := _sample_save()
	var rows := [SURGE, null, EDGE.merged({"value":0}, true), EDGE, PACT.merged({"item":"fault_ring"}, true),
		SURGE.merged({"value":44.25}, true), EDGE.merged({"locked":true}), EDGE, PACT]
	raw.player.inventory.etchings = rows
	var clean := _clean_save(raw)
	_check(clean.player.inventory.get("etchings") == [SURGE, EDGE, EDGE, PACT] and SaveDB.errors.size() == 5,
		"ETCH: report each damaged row and preserve all good copies on either side")
	_check(clean.player.inventory.gold == 1234 and clean.player.inventory.equipped.weapon.id == "training_sword"
		and clean.player.inventory.buyback.general_store[0].id == "copper_ring", "ETCH: repair leaves ordinary inventory and buyback intact")
	var direct := Inventory.new()
	direct.apply_save(raw.player.inventory)
	_check(direct.etchings == [SURGE, EDGE, EDGE, PACT], "ETCH: direct inventory restoration uses the same validation")
	raw.player.inventory.etchings = [EDGE.merged({"item":"missing"}, true)]
	var empty := _clean_save(raw)
	_check(not empty.player.inventory.has("etchings") and SaveDB.errors.size() == 1, "ETCH: an entirely invalid stock is omitted")
	raw.player.inventory.etchings = {"id":"art_edge"}
	_check(not _clean_save(raw).player.inventory.has("etchings") and SaveDB.errors.size() == 1, "ETCH: reject a malformed collection")
	raw.player.inventory.etchings = []
	_check(not _clean_save(raw).player.inventory.has("etchings") and SaveDB.errors.is_empty(), "ETCH: an explicit empty stock is valid")

func _test_etching_upgrade() -> void:
	var raw := _sample_save()
	var inv: Dictionary = raw.player.inventory
	inv.etchings = [EDGE, SURGE, null]
	inv.words = ["fork"]
	inv.equipped.weapon.sockets = RuneWords.order("cleave")
	inv.equipped.weapon.socket_capacity = 5
	inv.bag.equipment[0] = {"id":"knight_blade", "affixes":[{"id":"art_edge", "value":2}]}
	for version: int in [18, 17, 16, 1]:
		raw.version = version
		var clean := _clean_save(raw)
		var saved: Dictionary = clean.player.inventory
		_check(clean.version == 20 and not saved.has("etchings") and SaveDB.errors.is_empty(),
			"ETCH: pre-v19 saves never import or create a stock from v%d" % version)
		_check(saved.equipped.weapon.get("socket_capacity", 0) == (5 if version == 18 else 0)
			and saved.equipped.weapon.get("sockets", []) == (RuneWords.order("cleave") if version >= 16 else [])
			and saved.get("words", []) == (["fork"] if version >= 17 else []),
			"ETCH: capacity, active sockets and discoveries respect v%d" % version)
		_check(saved.bag.equipment[0].get("affixes") == [{"id":"art_edge", "value":2, "locked":false}],
			"ETCH: migration leaves the existing v%d mechanic attached to its item" % version)
