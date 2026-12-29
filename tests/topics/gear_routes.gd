extends "res://tests/harness.gd"
## 以真实表的固定样本校验图鉴，不掷点、不更改全局掉落配置。

func _route(index: Dictionary, id: String, stage: String) -> Dictionary:
	for entry: Dictionary in index.get(id, []):
		if entry.stage == stage:
			return entry
	return {}

func _test_gear_routes_trophy() -> void:
	var index := GearRoutes.build("warrioress")
	var route := _route(index, "trophy_ashen_plain", "ashen_plain")
	_check(not route.is_empty() and index.trophy_ashen_plain.size() == 1 and route.kind == "trophy" \
		and route.tiers[0].enemies == ["ogre_boss"] and route.tiers[3].boss == 30.0, "trophy belongs to one stage even when several use the same boss")
	var only := GearRoutes.build("warrioress", "ashen_plain")
	_check(only.get("trophy_ashen_plain", []) == [route] and not only.has("trophy_charred_wood") \
		and GearRoutes.build("warrioress", "removed_stage").is_empty(), "single-stage lookup preserves tier data and rejects unrelated and unknown stages")

func _test_gear_routes_job() -> void:
	var index := GearRoutes.build("hawk_eye")
	var route := _route(index, "kestrel_focus", "still_lake")
	_check(not route.is_empty() and route.kind == "job" and route.tiers[1].boss == 50.0 \
		and route.tiers[1].normal == 0.0 and not index.has("bell_axe"), "advanced archer inherits the two-way boss draw and excludes other jobs")

func _test_gear_routes_target() -> void:
	var index := GearRoutes.build("sorceress")
	var route := _route(index, "moon_echo", "thunder_ruins")
	_check(not route.is_empty() and route.kind == "target" and route.tiers[2].elite == 7.0 \
		and route.tiers[2].boss == 30.0 and route.tiers[2].normal == 0.0 and "scythe_mantis" in route.tiers[2].enemies, "target uses the job group and elite and boss rates only")

func _test_gear_routes_single() -> void:
	var index := GearRoutes.build("steamwright")
	var route := _route(index, "valve_coat", "forest_trail")
	_check(not route.is_empty() and route.kind == "single" and route.tiers[3].normal == 2.0 \
		and route.tiers[3].elite == 18.0 and route.tiers[3].boss == 40.0 and "backliner" not in route.tiers[0].enemies \
		and "backliner" in route.tiers[3].enemies, "single covers all ranks and tactical reinforcements only where available")

func _test_gear_routes_random() -> void:
	var index := GearRoutes.build("warrioress")
	var route := _route(index, "iron_sword", "forest_trail")
	_check(not route.is_empty() and route.kind == "random" and is_equal_approx(route.tiers[0].boss, 100.0 * 15.0 / 140.6) \
		and route.tiers[0].normal == -1.0 and route.tiers[2].is_empty() and not index.has("training_sword"), "level window, rarity weights, mixed base rates and non-drop exclusions")

func _test_gear_routes_relic() -> void:
	var index := GearRoutes.build("archer")
	var route := _route(index, "thorn_ring", "forest_trail")
	var count := 0
	for row: Dictionary in index.get("thorn_ring", []):
		if row.stage == "forest_trail":
			count += 1
	_check(count == 1 and route.kind == "relic" and route.tiers[0].boss == 4.0 and route.tiers[0].normal == 0.0 \
		and route.tiers[2].boss > 9.0 and route.tiers[2].normal != 0.0, "regional relic merges random and dedicated chances only in eligible tiers")
