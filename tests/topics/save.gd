extends "res://tests/harness.gd"
## 测试的主题之一: 存档 / 选人界面。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

# ---------------------------------------------------------------- 装备的进阶: 存档
## 存档里装备带着自己的强化等级 / 耐久、物品栏开了几行(版本 2): 写出去再读回来一样; 版本 1 的存档照读;
## 写坏的夹回来 / 丢掉并报出来; 还锁着的行上放了东西的挪开
func _test_gear_save() -> void:
	var sword := ItemDB.item("iron_sword")
	# 实例数据和开了几行: 写出去再读回来一样
	var inv := Inventory.new()
	inv.apply_starter(ItemDB.starter())
	inv.add_gold(777)
	inv.open_rows = 4
	inv.equipped["weapon"].plus = 3
	for i in 15:
		inv.add(sword)   # 装备页的第 5 ~ 19 格: 最后一格在第 4 行上
	inv.stack_at(Inventory.Ref.bag("equipment", 0)).durability = 9.0
	var far: ItemStack = inv.stack_at(Inventory.Ref.bag("equipment", 18))
	far.plus = 2
	far.durability = 1.5
	inv.stack_at(Inventory.Ref.bag("equipment", 17)).plus = 5
	inv.stack_at(Inventory.Ref.bag("equipment", 17)).durability = 20.0
	inv.sell("forge", Inventory.Ref.bag("equipment", 17))
	var full := _sample_save()
	full["player"]["inventory"] = inv.to_save()
	var saved: Dictionary = SaveDB.sanitize(full)
	var again := Inventory.new()
	again.apply_save(saved["player"]["inventory"])
	_check(SaveDB.errors.is_empty() and again.to_save() == inv.to_save() and again.open_rows == 4 and again.equipped["weapon"].plus == 3
		and again.stack_at(Inventory.Ref.bag("equipment", 0)).durability == 9.0 and again.stack_at(Inventory.Ref.bag("equipment", 18)).plus == 2
		and again.stack_at(Inventory.Ref.bag("equipment", 18)).durability == 1.5 and again.buyback_of("forge")[0]["plus"] == 5 and again.buyback_of("forge")[0]["durability"] == 20.0,
		"GEAR SAVE: a save carries each piece's reinforcement and durability, the sold +5 sword in the buy-back list and the fourth row being open - what comes back is what was saved  %s" % str(SaveDB.errors))
	var kit := Inventory.new()
	kit.apply_starter(ItemDB.starter())
	full = _sample_save()
	full["player"]["inventory"] = kit.to_save()
	var clean: Dictionary = SaveDB.sanitize(full)["player"]["inventory"]
	_check(SaveDB.errors.is_empty() and int(clean["expanded"]) == 3 and clean["bag"]["equipment"][0] == {"id": "iron_sword", "count": 1}
		and clean["equipped"]["weapon"] == {"id": "training_sword", "count": 1, "sockets":["","",""]} and clean["equipped"]["shoes"] == {"id": "leather_boots", "count": 1, "sockets":["","",""]},
		"GEAR SAVE: plain blue piece has id and count, white starters keep three empty sockets - reinforcement and durability are written just when they are not the default  %s" % str(SaveDB.errors))

	# 版本 1 的存档(没有装备的实例数据、没写开了几行)照读
	var old := _sample_save()
	old["version"] = 1
	var upgraded: Dictionary = SaveDB.sanitize(old)
	var through_json: Dictionary = SaveDB.sanitize(JSON.parse_string(JSON.stringify(old)))
	_check(SaveDB.errors.is_empty() and int(upgraded["version"]) == SaveDB.VERSION and int(upgraded["player"]["inventory"]["expanded"]) == ItemDB.open_rows()
		and upgraded["player"]["inventory"]["equipped"]["weapon"] == {"id": "training_sword", "count": 1} and through_json["player"]["inventory"]["bag"]["equipment"][0] == {"id": "iron_sword", "count": 1},
		"GEAR SAVE: a version 1 save reads as it is (through JSON too) - comes out as version 2, the config's rows open, plain gear")
	var older := _sample_save()
	older["version"] = 0
	_check(SaveDB.sanitize(older).is_empty() and SaveDB.errors.size() == 1 and _reports(SaveDB.errors, "这里只认识 1 ~ %d" % SaveDB.VERSION), "GEAR SAVE: version 0 is no version at all")

	# 写坏的: 强化等级超出上限的夹回来, 耐久不是 0 ~ 上限的数按满的算, 开了几行越界的夹回来; 都报出来
	var bad := _sample_save()
	var worn: Dictionary = bad["player"]["inventory"]["equipped"]
	worn["weapon"]["plus"] = 99
	worn["shoes"] = {"id": "leather_boots", "count": 1, "durability": -5.0}
	var page: Array = bad["player"]["inventory"]["bag"]["equipment"]
	page.resize(6)
	page[2] = {"id": "iron_sword", "plus": 12, "durability": 7.5}
	page[3] = {"id": "swift_boots", "plus": 1, "durability": 99.0}
	page[4] = {"id": "novice_medal", "plus": 4}
	var potions: Array = bad["player"]["inventory"]["bag"]["consumable"]
	potions.resize(2)
	potions[1] = {"id": "potion_hp_small", "count": 2, "plus": 3, "durability": 3.0}
	bad["player"]["inventory"]["buyback"]["forge"] = [{"id": "iron_sword", "count": 1, "total": 30, "plus": 20, "durability": 4.0}]
	bad["player"]["inventory"]["expanded"] = 9
	var fixed: Dictionary = SaveDB.sanitize(bad)["player"]["inventory"]
	_check(SaveDB.errors.size() == 6 and _reports(SaveDB.errors, "training_sword 的强化等级(99)比 13 大, 夹到 13") and _reports(SaveDB.errors, "leather_boots 的耐久('-5.0')不是一个 0 ~ 32 的数")
		and _reports(SaveDB.errors, "swift_boots 的耐久('99.0')不是一个 0 ~ 32 的数") and _reports(SaveDB.errors, "novice_medal 的强化等级(4)比 0 大, 夹到 0")
		and _reports(SaveDB.errors, "回购列表里 iron_sword: iron_sword 的强化等级(20)比 13 大, 夹到 13") and _reports(SaveDB.errors, "物品栏开了几行(9)比 4 大, 夹到 4"),
		"GEAR SAVE: a reinforcement level above the slot's top, a durability outside 0 ~ max, a level on what cannot be reinforced and a row count past the tab are each reported and pulled back  %s" % str(SaveDB.errors))
	var gear_out: Array = fixed["bag"]["equipment"]
	_check(fixed["equipped"]["weapon"] == {"id": "training_sword", "count": 1, "plus": 13} and fixed["equipped"]["shoes"] == {"id": "leather_boots", "count": 1}
		and gear_out[2] == {"id": "iron_sword", "count": 1, "plus": 12, "durability": 7.5} and gear_out[3] == {"id": "swift_boots", "count": 1, "plus": 1}
		and gear_out[4] == {"id": "novice_medal", "count": 1} and fixed["bag"]["consumable"][1] == {"id": "potion_hp_small", "count": 2}
		and fixed["buyback"]["forge"] == [{"id": "iron_sword", "count": 1, "plus": 13, "durability": 4.0, "total": 30}] and int(fixed["expanded"]) == 4,
		"GEAR SAVE: what was good stays - the +12 / 7.5 sword, the +1 boots, the buy-back sword's durability; the rest is pulled back to what the game can use")
	# 磨损了的(耐久 0)存进去读出来还是磨损的: 0 是合法的耐久, 不报错、不替玩家修
	var spent_save := _sample_save()
	spent_save["player"]["inventory"]["bag"]["equipment"][0] = {"id": "iron_sword", "count": 1, "plus": 2, "durability": 0}
	var spent_fixed: Dictionary = SaveDB.sanitize(spent_save)["player"]["inventory"]
	var reloaded := Inventory.new()
	reloaded.apply_save(spent_fixed)
	var re_sword: ItemStack = reloaded.stack_at(Inventory.Ref.bag("equipment", 0))
	_check(SaveDB.errors.is_empty() and spent_fixed["bag"]["equipment"][0] == {"id": "iron_sword", "count": 1, "plus": 2, "durability": 0.0}
		and re_sword.is_broken() and re_sword.durability == 0.0 and re_sword.plus == 2 and re_sword.durability_shown() == 0,
		"GEAR SAVE: durability 0 is a durability like any other - a worn-out piece comes back worn out (not quietly repaired to 1), reinforcement and all  %s %s"
		% [str(SaveDB.errors), str([spent_fixed["bag"]["equipment"][0], re_sword.durability, re_sword.plus, re_sword.wears(), re_sword.durability_shown()])])
	# 不磨损的装备(称号)存档里写了耐久: 丢掉这一个字段, 不报错
	var plain_save := _sample_save()
	plain_save["player"]["inventory"]["bag"]["equipment"][0] = {"id": "novice_medal", "count": 1, "durability": 3}
	var plain_fixed: Dictionary = SaveDB.sanitize(plain_save)["player"]["inventory"]
	_check(SaveDB.errors.is_empty() and plain_fixed["bag"]["equipment"][0] == {"id": "novice_medal", "count": 1},
		"GEAR SAVE: a durability on a piece that never wears is simply dropped - it is not a mistake to have one  %s" % str(SaveDB.errors))

	# 还锁着的行上放了东西(存的时候开着、读的时候配置里的初始行数变少了): 挪到这一页开着的空格里, 放不下的丢掉, 都报出来
	var moved := _sample_save()
	var gear_page: Array = moved["player"]["inventory"]["bag"]["equipment"]
	gear_page.resize(24)
	for i in range(2, 18):
		gear_page[i] = {"id": "iron_sword"}
	gear_page[18] = {"id": "copper_ring", "plus": 2}
	gear_page[23] = {"id": "leather_coat"}
	var mats: Array = moved["player"]["inventory"]["bag"]["material"]
	mats.resize(24)
	mats[18] = {"id": "ogre_tusk", "count": 2}
	var moved_fixed: Dictionary = SaveDB.sanitize(moved)["player"]["inventory"]
	_check(SaveDB.errors.size() == 3 and _reports(SaveDB.errors, "物品栏 equipment 页第 19 格还锁着, 里面的东西放不下, 丢掉")
		and _reports(SaveDB.errors, "物品栏 equipment 页第 24 格还锁着, 里面的东西放不下, 丢掉") and _reports(SaveDB.errors, "物品栏 material 页第 19 格还锁着, 里面的东西挪到第 2 格"),
		"GEAR SAVE: gear found on a locked row moves to an open slot of its page - or is dropped when the page has no open slot left; both are reported  %s" % str(SaveDB.errors))
	var out_page: Array = moved_fixed["bag"]["equipment"]
	var out_mats: Array = moved_fixed["bag"]["material"]
	_check(out_page[17] == {"id": "iron_sword", "count": 1} and _empty_from(out_page, 18) and out_mats[0] == {"id": "slime_jelly", "count": 3}
		and out_mats[1] == {"id": "ogre_tusk", "count": 2} and out_mats[18] == null and int(moved_fixed["expanded"]) == 3,
		"GEAR SAVE: the moved stack keeps its count and the locked slots come back empty")
	var opened := moved.duplicate(true)
	opened["player"]["inventory"]["expanded"] = 4
	var kept: Dictionary = SaveDB.sanitize(opened)["player"]["inventory"]
	_check(SaveDB.errors.is_empty() and kept["bag"]["equipment"][18] == {"id": "copper_ring", "count": 1, "plus": 2} and kept["bag"]["material"][18] == {"id": "ogre_tusk", "count": 2},
		"GEAR SAVE: in a save whose fourth row is open the same slots are simply open - nothing moves")

# ---------------------------------------------------------------- 技能的重置: 存档
## 重置过几次记在存档的 skills 那一段里(版本 3): 写出去再读回来一样; 2 版的存档没写这一项, 读进来是 0; 写坏的夹回来 / 当 0 并报出来;
## 重置过两次存盘、重开, 下一次还是 400 G
func _test_reset_save() -> void:
	var book := SkillBook.new()
	book.learn("rising_slash", 1)
	book.reset_all()
	book.reset_all()
	book.reset_all()
	var data: Dictionary = book.to_save()
	var again := SkillBook.new()
	again.apply_save(data)
	_check(int(data["resets"]) == 3 and book.reset_cost() == 600 and again.resets == 3 and again.reset_cost() == 600 and again.to_save() == data,
		"RESET SAVE: the skill book saves how often its skills were reset (3 -> the next one costs 600 G); what comes back is what was saved")
	again.apply_save({"sp": 35, "ranks": {}, "hotbar": []})
	_check(again.resets == 0 and again.reset_cost() == 0 and int(again.to_save()["resets"]) == 0, "RESET SAVE: a block that does not say (a version 2 save) means never reset")
	var full := _sample_save()
	full["player"]["skills"]["resets"] = 3
	var clean: Dictionary = _clean_save(full)
	_check(SaveDB.errors.is_empty() and int(clean["player"]["skills"]["resets"]) == 3, "RESET SAVE: it survives the file's round trip through JSON")
	var older := _sample_save()
	older["version"] = 2
	older["player"]["skills"].erase("resets")
	clean = _clean_save(older)
	_check(SaveDB.errors.is_empty() and int(clean["version"]) == SaveDB.VERSION and int(clean["player"]["skills"]["resets"]) == 0
		and int(clean["player"]["skills"]["ranks"]["rising_slash"]) == 3, "RESET SAVE: a version 2 save (no reset count) reads as never reset; the rest is as before")
	var broken := _sample_save()
	broken["player"]["skills"]["resets"] = -2
	clean = _clean_save(broken)
	_check(int(clean["player"]["skills"]["resets"]) == 0 and SaveDB.errors.size() == 1 and _reports(SaveDB.errors, "重置过几次技能(-2)比 0 小, 夹到 0"),
		"RESET SAVE: a negative count is pulled back to 0 and reported")
	broken["player"]["skills"]["resets"] = 2.5
	clean = _clean_save(broken)
	_check(int(clean["player"]["skills"]["resets"]) == 0 and SaveDB.errors.size() == 1 and _reports(SaveDB.errors, "重置过几次技能 不是一个整数('2.5'), 按 0 算"),
		"RESET SAVE: a count that is not a whole number is read as 0 and reported")
	broken["player"]["skills"]["resets"] = "many"
	clean = _clean_save(broken)
	_check(int(clean["player"]["skills"]["resets"]) == 0 and SaveDB.errors.size() == 1 and _reports(SaveDB.errors, "重置过几次技能 不是一个整数('many'), 按 0 算"),
		"RESET SAVE: so is text")
	broken["player"]["skills"]["resets"] = SaveDB.CAP + 5
	clean = _clean_save(broken)
	_check(int(clean["player"]["skills"]["resets"]) == SaveDB.CAP and SaveDB.errors.size() == 1
		and _reports(SaveDB.errors, "重置过几次技能(%d)比 %d 大, 夹到 %d" % [SaveDB.CAP + 5, SaveDB.CAP, SaveDB.CAP]), "RESET SAVE: an absurd count is capped and reported")

	# 玩了一会儿存盘、重开: 次数还在, 下一次的价照它算
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	player.inventory.add_gold(400)
	player.reset_skills()
	player.reset_skills()
	_check(game.save_game() and player.skills.resets == 2 and player.skills.reset_cost() == 400 and player.inventory.gold == 350, "RESET SAVE: setup - two resets, then saved")
	await _drop(main)
	main = await _spawn_saved()
	player = _player(main)
	_check(player.skills.resets == 2 and player.skills.reset_cost() == 400 and player.inventory.gold == 350
		and _game(main).save_game(), "RESET SAVE: starting from that save the count is back (the next reset still costs 400 G)")
	player.gain_ailment_immunity(30.0)
	player.apply_ailment({"kind": "poison", "chance": 100.0, "time": 30.0, "damage": 10.0}, player)
	player.apply_save(player.to_save())
	_check(player.ailment_immunity == 0.0 and player.ailments.is_empty() and player.statuses().is_empty(), "RESET SAVE: loading a save clears the immunity like any ailment (it is never saved)")
	player.inventory.add_gold(100)
	_check(player.reset_skills() == "" and player.skills.resets == 3 and player.inventory.gold == 50 and player.skills.reset_cost() == 600, "RESET SAVE: ...and it goes on counting")
	await _drop(main)

## 直接往存档文件里写一段文字(把文件弄坏用)
func _write_raw_save(text: String) -> void:
	var f := FileAccess.open(SaveDB.path(), FileAccess.WRITE)
	f.store_string(text)
	f.close()

## arr 的第 from 格起是不是都是空格
func _empty_from(arr: Array, from: int) -> bool:
	for i in range(from, arr.size()):
		if arr[i] != null:
			return false
	return true

## 存档(数据层): 文件的读 / 写 / 删, 校验(好的原样、坏的修到能玩、整份坏了当作没有), 物品栏和技能书的 to_save / apply_save
func _test_save_data() -> void:
	var slots := Inventory.TAB_GRID.x * Inventory.TAB_GRID.y
	# ---- 好的存档: 校验之后原样(短的那几段补齐), 数都是整数, 不报错
	var clean := _clean_save(_sample_save())
	_check(SaveDB.errors.is_empty(), "SAVE FILE: a well-formed save passes the checks without complaints  [%s]" % str(SaveDB.errors))
	var p: Dictionary = clean["player"]
	_check(clean.size() == 5 and int(clean["version"]) == SaveDB.VERSION and int(clean["created"]) == 1700000000 and int(clean["saved"]) == 1700000100,
		"SAVE FILE: the top level is version / created / saved / player / cleared")
	_check(p["level"] == 5 and typeof(p["level"]) == TYPE_INT and p["exp"] == 45 and typeof(p["exp"]) == TYPE_INT,
		"SAVE FILE: level and exp come back as integers (JSON turns every number into a float)")
	var spent: int = _sample_save()["player"]["skills"]["sp"]
	_check(p["skills"]["sp"] == spent and typeof(p["skills"]["sp"]) == TYPE_INT and p["skills"]["ranks"] == {"basic_mastery": 2, "rising_slash": 3},
		"SAVE FILE: SP and the learned ranks")
	_check(p["skills"]["hotbar"] == PackedStringArray(["rising_slash", "war_cry", "", "", "", ""]), "SAVE FILE: a short hotbar is padded with empty slots  [%s]" % str(p["skills"]["hotbar"]))
	var inv: Dictionary = p["inventory"]
	_check(inv["gold"] == 1234 and typeof(inv["gold"]) == TYPE_INT and inv["equipped"] == {"weapon": {"id": "training_sword", "count": 1}, "top": {"id": "leather_coat", "count": 1}},
		"SAVE FILE: gold and the equipped gear")
	_check(inv["bag"]["equipment"].slice(0, 3) == [{"id": "iron_sword", "count": 1}, {"id": "swift_boots", "count": 1}, null] and (inv["bag"]["equipment"] as Array).size() == slots \
		and _empty_from(inv["bag"]["equipment"], 2), "SAVE FILE: a bag page is filled up to the tab's size with empty slots (a count left out is 1)")
	_check(inv["bag"].size() == 3 and inv["bag"]["consumable"][0] == {"id": "potion_hp_small", "count": 5} and (inv["bag"]["consumable"] as Array).size() == slots and _empty_from(inv["bag"]["consumable"], 1) \
		and inv["bag"]["material"][0] == {"id": "slime_jelly", "count": 3} and _empty_from(inv["bag"]["material"], 1), "SAVE FILE: the other bag pages")
	_check(inv["quick"].slice(0, 2) == [{"id": "potion_hp_small", "count": 3}, null] and (inv["quick"] as Array).size() == Inventory.QUICK_SIZE and _empty_from(inv["quick"], 1),
		"SAVE FILE: the quick bar")
	_check(inv["buyback"] == {"general_store": [{"id": "copper_ring", "count": 1, "total": 45}]} and clean["cleared"] == {"forest_trail": 2, "thunder_ruins": 1},
		"SAVE FILE: the buy-back lists and the dungeon clears")

	# ---- 坏了的存档: 每一处都修到能玩, 并且报出来
	var bad := _sample_save()
	var bp: Dictionary = bad["player"]
	bp["level"] = 99                                   # 等级上限 30: 夹回来, 满级经验清零
	bp["exp"] = -5                                     # 负数: 0
	bp["skills"]["sp"] = 10                            # 比学掉的少: 补到够
	bp["skills"]["ranks"]["no_such_skill"] = 1         # 不认识的: 丢掉
	bp["skills"]["ranks"]["rising_slash"] = 99         # 超过最高级: 夹回来
	bp["skills"]["ranks"]["war_cry"] = 2.5             # 不是整数: 丢掉
	bp["skills"]["hotbar"] = ["rising_slash", "rising_slash", "basic_mastery", "force_shockwave", "no_such_skill", 7, "war_cry"]
	var bi: Dictionary = bp["inventory"]
	bi["gold"] = 999999999999
	bi["bag"]["equipment"] = [{"id": "no_such_item"}, {"id": "potion_hp_small"}, {"id": "iron_sword", "count": 5}, {"id": "slime_jelly", "count": 2.5}]
	bi["bag"]["consumable"] = "oops"
	bi["bag"]["no_such_tab"] = [{"id": "iron_sword"}]
	bi["equipped"] = {"weapon": {"id": "leather_coat"}, "ring": {"id": "iron_sword"}, "no_slot": {"id": "iron_sword"}, "top": "junk"}
	bi["quick"] = [{"id": "iron_sword"}, {"id": "potion_hp_small", "count": 0}, {"id": "potion_hp_large", "count": 5000}]
	bi["buyback"] = {"general_store": [{"id": "no_such_item"}, {"id": "copper_ring", "count": 0, "total": -3}, {"id": "copper_ring", "count": 1}], "no_such_shop": [], "forge": "junk"}
	bad["cleared"] = {"forest_trail": 9, "no_such_dungeon": 1, "thunder_ruins": 1.5}
	var fixed := SaveDB.sanitize(bad)
	var fp: Dictionary = fixed["player"]
	_check(not fixed.is_empty() and fp["level"] == CharacterDB.max_level() and fp["exp"] == 0,
		"SAVE FILE: a level above the cap is clamped to it, a max-level character's exp is 0, a negative exp is 0")
	_check(fp["skills"]["ranks"] == {"basic_mastery": 2, "rising_slash": 10} \
		and fp["skills"]["sp"] == SkillDB.sp_spent(SkillDB.skill("basic_mastery"), 2) + SkillDB.sp_spent(SkillDB.skill("rising_slash"), 10),
		"SAVE FILE: unknown skills and non-integer ranks are dropped, a rank above the max is clamped, SP below what was spent is raised")
	_check(fp["skills"]["hotbar"] == PackedStringArray(["rising_slash", "", "", "", "", ""]),
		"SAVE FILE: a hotbar keeps only the first copy of a skill and only active skills; junk slots and extra slots go  [%s]" % str(fp["skills"]["hotbar"]))
	var fi: Dictionary = fp["inventory"]
	_check(fi["gold"] == ShopDB.gold_max() and fi["equipped"] == {}, "SAVE FILE: gold is clamped to the wallet's cap; gear on a wrong slot / an unknown slot / not a stack is dropped")
	_check(fi["bag"]["equipment"].slice(0, 4) == [null, null, {"id": "iron_sword", "count": 1}, null] and _empty_from(fi["bag"]["equipment"], 3),
		"SAVE FILE: unknown items and items on the wrong page become empty slots, counts are clamped to the stack size / set to 1")
	_check((fi["bag"]["consumable"] as Array).size() == slots and _empty_from(fi["bag"]["consumable"], 0) and fi["bag"].size() == 3 and fi["bag"]["material"][0] == {"id": "slime_jelly", "count": 3},
		"SAVE FILE: a page that is not an array is emptied, an unknown page is dropped")
	_check(fi["quick"].slice(0, 3) == [null, {"id": "potion_hp_small", "count": 1}, {"id": "potion_hp_large", "count": 999}] and _empty_from(fi["quick"], 3),
		"SAVE FILE: the quick bar only takes consumables, with sane counts")
	_check(fi["buyback"] == {"general_store": [{"id": "copper_ring", "count": 1, "total": 0}]}, "SAVE FILE: buy-back lists lose unknown shops / items and get sane counts")
	_check(fixed["cleared"] == {"forest_trail": 4}, "SAVE FILE: a clear above the last difficulty is clamped, unknown dungeons and non-integers go")
	_check(SaveDB.errors.size() == 36 and _reports(SaveDB.errors, "技能 'no_such_skill' 不认识了, 丢掉") and _reports(SaveDB.errors, "'potion_hp_small' 不属于这一页") \
		and _reports(SaveDB.errors, "回购列表里的商店 'no_such_shop'") and _reports(SaveDB.errors, "回购列表里 copper_ring 没写卖得了多少(total), 丢掉") and _reports(SaveDB.errors, "地牢 'no_such_dungeon' 不认识了, 丢掉"),
		"SAVE FILE: every repair is reported  [%d] %s" % [SaveDB.errors.size(), str(SaveDB.errors)])

	# ---- 整份坏了: 版本不认识 / 没写版本 → 当作没有存档
	var newer := _sample_save()
	newer["version"] = SaveDB.VERSION + 1
	_check(SaveDB.sanitize(newer).is_empty() and SaveDB.errors.size() == 1 and _reports(SaveDB.errors, "这里只认识 1 ~ %d" % SaveDB.VERSION),
		"SAVE FILE: a save written by a newer version is not trusted")
	var no_version := _sample_save()
	no_version.erase("version")
	_check(SaveDB.sanitize(no_version).is_empty() and SaveDB.sanitize({}).is_empty(), "SAVE FILE: a file without a version counts as no save")
	var bare := SaveDB.sanitize({"version": float(SaveDB.VERSION)})
	_check(not bare.is_empty() and bare["player"]["level"] == 1 and bare["player"]["skills"]["ranks"] == {} and bare["player"]["inventory"]["gold"] == 0 and bare["cleared"] == {} \
		and SaveDB.errors.size() == 6, "SAVE FILE: a save with nothing but a version is a bare level 1 character, every missing number reported  [%d] %s" % [SaveDB.errors.size(), str(SaveDB.errors)])

	# ---- 版本 5 多出来的: 名字 / 职业 / 特性 / 锁了指令的技能。好的原样; 4 版的(没写)= 默认值, 不报
	var old := _sample_save()
	old["version"] = 4
	var upgraded := SaveDB.sanitize(old)
	_check(int(upgraded["version"]) == SaveDB.VERSION and upgraded["player"]["name"] == "PLAYER" and upgraded["player"]["class"] == "swordsman" \
		and upgraded["player"]["skills"]["locked"] == [] and upgraded["player"]["traits"] == {"levels": {}, "qp": 0, "resets": 0} and SaveDB.errors.is_empty(),
		"SAVE FILE: a version 4 save reads with the default name, the first base class, no command locks and no traits - nothing to report  [%s]" % str(SaveDB.errors))
	var fifth := _sample_save()
	fifth["player"]["name"] = "  Ada  "
	fifth["player"]["class"] = "blade_god"
	fifth["player"]["skills"]["ranks"]["god_blade"] = 1          # 觉醒给的技能: 第 1 级没花 SP
	fifth["player"]["skills"]["locked"] = ["rising_slash"]
	fifth["player"]["traits"] = {"levels": {"might": 2, "keen_eye": 1}, "qp": 7, "resets": 1}
	var kept := SaveDB.sanitize(fifth)
	_check(SaveDB.errors.is_empty() and kept["player"]["name"] == "Ada" and kept["player"]["class"] == "blade_god" and kept["player"]["skills"]["ranks"]["god_blade"] == 1 \
		and kept["player"]["skills"]["locked"] == ["rising_slash"] and kept["player"]["traits"] == {"levels": {"might": 2, "keen_eye": 1}, "qp": 7, "resets": 1},
		"SAVE FILE: name, class, command locks and traits pass the checks as written (the name trimmed)  [%s]" % str(SaveDB.errors))
	var innate := _sample_save()
	innate["player"]["skills"]["ranks"] = {"god_blade": 1}
	innate["player"]["skills"]["sp"] = 0
	_check(SaveDB.sanitize(innate)["player"]["skills"]["sp"] == 0 and SaveDB.errors.is_empty(),
		"SAVE FILE: SP counts only what was really spent - a character with nothing but a granted skill may be down to 0  [%s]" % str(SaveDB.errors))
	var bought := _sample_save()
	bought["player"]["skills"]["ranks"]["rising_slash"] = 1
	bought["player"]["skills"]["sp"] = 5
	_check(SaveDB.sanitize(bought)["player"]["skills"]["sp"] == SkillDB.sp_spent(SkillDB.skill("basic_mastery"), 2) + SkillDB.sp_spent(SkillDB.skill("rising_slash"), 1) \
		and SaveDB.errors.size() == 1 and _reports(SaveDB.errors, "SP(5)比"), "SAVE FILE: an ordinary skill's ranks still have to be paid for")

	# ---- 5 版的那几样写坏了: 名字 / 职业不对按默认的; 锁里没学的 / 没有指令的 / 不认识的丢掉, 重复的只留一个; 特性不认识的丢掉, 等级 / QP 夹回来
	var off := _sample_save()
	off["player"]["name"] = "   "
	off["player"]["class"] = "no_such_class"
	off["player"]["skills"]["locked"] = ["rising_slash", "rising_slash", "basic_mastery", "no_such_skill", 7]
	off["player"]["traits"] = {"levels": {"might": 99, "no_such_trait": 1}, "qp": -3, "resets": 2.5}
	var repaired := SaveDB.sanitize(off)
	_check(repaired["player"]["name"] == "PLAYER" and repaired["player"]["class"] == "swordsman" and repaired["player"]["skills"]["locked"] == ["rising_slash"] \
		and repaired["player"]["traits"] == {"levels": {"might": 5}, "qp": 0, "resets": 0},
		"SAVE FILE: a blank name / an unknown class fall back to the defaults; a command lock for an unlearned skill, a skill without a command or an unknown one is dropped, a duplicate kept once; an unknown trait is dropped, its rank and the QP are clamped  [%s]" % str(repaired["player"]))
	_check(SaveDB.errors.size() == 9 and _reports(SaveDB.errors, "存档里人物的名字是空的") and _reports(SaveDB.errors, "职业 'no_such_class' 不认识了") \
		and _reports(SaveDB.errors, "锁了指令的技能 'basic_mastery'") and _reports(SaveDB.errors, "锁了指令的技能 'no_such_skill'") and _reports(SaveDB.errors, "锁了指令的技能 '7'") \
		and _reports(SaveDB.errors, "存档里的特性 'no_such_trait' 不认识了") and _reports(SaveDB.errors, "特性 might 的等级(99)") and _reports(SaveDB.errors, "一共拿到过多少 QP(-3)") \
		and _reports(SaveDB.errors, "重置过几次特性 不是一个整数"),
		"SAVE FILE: every one of those repairs is reported  [%d] %s" % [SaveDB.errors.size(), str(SaveDB.errors)])
	var mis := _sample_save()
	mis["player"]["name"] = 42
	mis["player"]["traits"] = "oops"
	var mended := SaveDB.sanitize(mis)
	_check(mended["player"]["name"] == "PLAYER" and mended["player"]["traits"] == {"levels": {}, "qp": 0, "resets": 0} and SaveDB.errors.size() == 2 \
		and _reports(SaveDB.errors, "存档里人物的名字不是一段文字") and _reports(SaveDB.errors, "人物的特性里的 traits 不是一个对象"),
		"SAVE FILE: a name that is not text is the default name, a traits block that is not an object is empty - both reported  [%d] %s" % [SaveDB.errors.size(), str(SaveDB.errors)])

	# ---- 文件: 写(先写临时文件再改名)、读、摘要、删; 目录不存在就建
	_wipe_save()
	_check(not SaveDB.exists() and SaveDB.read().is_empty() and SaveDB.summary().is_empty() and SaveDB.errors.is_empty(), "SAVE FILE: with no file there is no save and nothing to report")
	_check(SaveDB.write(_sample_save()) and SaveDB.exists() and not FileAccess.file_exists(SaveDB.path() + ".tmp"), "SAVE FILE: writing leaves the finished file and no temporary one behind")
	var writes := SaveDB.writes
	SaveDB.write(_sample_save())
	_check(SaveDB.writes == writes + 1 and int(SaveDB.read()["player"]["level"]) == 5 and SaveDB.errors.is_empty(), "SAVE FILE: what was written reads back")
	var sum: Dictionary = SaveDB.summary()
	_check(sum == {"name": "PLAYER", "class": "swordsman", "level": 5, "exp": 45, "next": CharacterDB.exp_to_next(5), "cleared": 2, "saved": 1700000100},
		"SAVE FILE: the summary the character select shows  [%s]" % str(sum))
	var top := _sample_save()
	top["player"]["level"] = CharacterDB.max_level()
	SaveDB.write(top)
	_check(int(SaveDB.summary()["next"]) == 0, "SAVE FILE: a max-level character needs no exp")
	_write_raw_save("{ this is not json")
	_check(SaveDB.read().is_empty() and SaveDB.summary().is_empty() and SaveDB.errors.size() == 1, "SAVE FILE: a file that is not JSON counts as no save and is reported")
	_write_raw_save("[1, 2, 3]")
	_check(SaveDB.read().is_empty() and _reports(SaveDB.errors, "不是一个 JSON 对象"), "SAVE FILE: so does a file that is not an object")
	SaveDB.erase()
	_check(not SaveDB.exists(), "SAVE FILE: erase removes the file")
	var keep := SaveDB.dir
	SaveDB.dir = "user://tests_save/deeper/nested"
	_check(SaveDB.write(_sample_save()) and SaveDB.exists() and int(SaveDB.read()["player"]["level"]) == 5, "SAVE FILE: the folder is created on the way")
	SaveDB.erase()
	DirAccess.remove_absolute("user://tests_save/deeper/nested")
	DirAccess.remove_absolute("user://tests_save/deeper")
	SaveDB.dir = keep

	# ---- 物品栏 / 技能书: 自己存的自己读得回来(先塞满别的东西再套: 原来的不能留)
	var source := Inventory.new()
	source.add(ItemDB.item("iron_sword"))
	source.add(ItemDB.item("potion_hp_small"), 5)
	source.add(ItemDB.item("slime_jelly"), 3)
	source.equip_from(_ref_of(source, "iron_sword"))
	source.quick[0] = ItemStack.new(ItemDB.item("potion_hp_small"), 3)
	source.gold = 777
	source.buyback["general_store"] = [{"id": "copper_ring", "count": 1, "total": 45}]
	var raw := _sample_save()
	raw["player"]["inventory"] = source.to_save()
	var back := Inventory.new()
	back.apply_starter(ItemDB.starter())
	back.apply_save(_clean_save(raw)["player"]["inventory"])
	_check(SaveDB.errors.is_empty() and back.to_save() == source.to_save() and back.count_of("potion_hp_small") == 8 and back.count_of("training_sword") == 0 \
		and str(back.equipped["weapon"].def.id) == "iron_sword" and back.gold == 777 and back.stack_at(Inventory.Ref.quick(0)).count == 3,
		"INVENTORY SAVE: what to_save writes apply_save restores, replacing whatever was there before (bag pages, equipment, quick bar, gold, buy-back)")
	var book := SkillBook.new()
	book.sp_total = 400
	book.ranks = {"basic_mastery": 2, "rising_slash": 3}
	book.set_slot(0, "rising_slash")
	book.set_slot(1, "war_cry")
	var other := SkillBook.new()
	other.learn("basic_mastery", 1)
	var fired := [0]
	other.changed.connect(func() -> void: fired[0] += 1)
	raw = _sample_save()
	raw["player"]["skills"] = book.to_save()
	other.apply_save(_clean_save(raw)["player"]["skills"])
	_check(SaveDB.errors.is_empty() and fired[0] == 0 and other.to_save() == book.to_save() and other.rank("rising_slash") == 3 and other.slot_skill(1) == "war_cry" \
		and other.sp_left() == book.sp_left(), "SKILL BOOK SAVE: SP, ranks and the hotbar round-trip; applying a save emits no signal (nothing floats up at startup)")

## 存档(游戏里): 没有存档就新建人物并存一份; 改了什么自动存、没改不存; 关窗口之前兜底; 关了再开进度都在; 坏档新建人物
func _test_save_game() -> void:
	# ---- 新开一局: 没有存档 → 新建人物, 立刻存一份(1 级、开局礼包)
	_wipe_save()
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var starter := ItemDB.starter()
	_check(SaveDB.exists() and not game._save_dirty, "SAVE: starting with no save file creates a new character and writes it at once")
	var data := SaveDB.read()
	_check(SaveDB.errors.is_empty() and int(data["player"]["level"]) == 1 and int(data["player"]["exp"]) == 0 and data["cleared"] == {} and int(data["created"]) > 0 \
		and int(data["saved"]) >= int(data["created"]), "SAVE: the new character's file holds a level 1 character with no clears  [%s]" % str(data))
	_check(int(data["player"]["skills"]["sp"]) == SkillDB.start_sp() and int(data["player"]["inventory"]["gold"]) == int(starter["gold"]) \
		and str(data["player"]["inventory"]["equipped"]["weapon"]["id"]) == "training_sword" and int(data["player"]["inventory"]["quick"][0]["count"]) == 3,
		"SAVE: the starter kit is in it (SP, gold, worn gear, quick bar)")
	_check(str(data["player"]["name"]) == "PLAYER" and str(data["player"]["class"]) == "swordsman" and (data["player"]["skills"]["locked"] as Array).is_empty() \
		and data["player"]["traits"] == {"levels": {}, "qp": 0, "resets": 0} and player.player_name == "PLAYER" and player.class_id == "swordsman",
		"SAVE: a new character is called by the default name, starts as the first base class, has no command locks and no traits")

	# ---- 没改东西不写盘
	await _step(3)
	var writes := SaveDB.writes
	await _step(60)
	_check(SaveDB.writes == writes and not game._save_dirty, "SAVE: while nothing changes nothing is written")

	# ---- 得了经验: 这一帧的末尾写一次
	player.gain_exp(10)
	_check(game._save_dirty and int(SaveDB.read()["player"]["exp"]) == 0, "SAVE: gaining exp marks the save dirty; the file is still the old one until the end of the frame")
	await _step(1)
	_check(SaveDB.writes == writes + 1 and not game._save_dirty and int(SaveDB.read()["player"]["exp"]) == 10, "SAVE: the change is written at the end of the frame")

	# ---- 升级 + 学技能 + 技能栏 + 换装备 + 捡钱: 连着改, 一帧只写一次
	writes = SaveDB.writes
	player.gain_exp(CharacterDB.exp_to_next(1) - 10)
	player.skills.learn("basic_mastery", player.level)
	player.skills.set_slot(0, "rising_slash")
	player.inventory.equip_from(_ref_of(player.inventory, "iron_sword"))
	player.inventory.add_gold(100)
	await _step(1)
	data = SaveDB.read()
	_check(SaveDB.writes == writes + 1 and int(data["player"]["level"]) == 2 and int(data["player"]["skills"]["ranks"]["basic_mastery"]) == 1 \
		and str(data["player"]["skills"]["hotbar"][0]) == "rising_slash" and str(data["player"]["inventory"]["equipped"]["weapon"]["id"]) == "iron_sword" \
		and int(data["player"]["inventory"]["gold"]) == int(starter["gold"]) + 100,
		"SAVE: several changes in one frame are written once, all of them  [%d writes]" % (SaveDB.writes - writes))
	_check(JSON.stringify(data["player"]) == JSON.stringify(player.to_save()),
		"SAVE: the file is exactly the character (level, exp, SP, ranks, hotbar, bag pages, equipment, quick bar, gold, buy-back)")

	# ---- 卖给商店: 回购列表进存档
	writes = SaveDB.writes
	_check(player.inventory.sell("general_store", _ref_of(player.inventory, "slime_jelly")) == Inventory.Trade.OK, "SAVE: selling the jelly to the general store works")
	await _step(1)
	data = SaveDB.read()
	_check(SaveDB.writes == writes + 1 and int(data["player"]["inventory"]["buyback"]["general_store"][0]["count"]) == 3, "SAVE: what was sold to a shop is in the file's buy-back list")

	# ---- 通关: 通关记录进存档, 下一档难度解锁
	var trail := WorldDB.dungeon("forest_trail")
	await game.enter_dungeon(trail, DungeonLayout.from_cells(SINGLE, START, START), WorldDB.difficulty(0))
	await _step(2)
	_pacify(main)
	_kill_all(main)
	await _step(2)
	data = SaveDB.read()
	_check(int(data["cleared"].get("forest_trail", 0)) == 1 and game.is_unlocked(trail, WorldDB.difficulty(1)) and not game.is_unlocked(trail, WorldDB.difficulty(2)),
		"SAVE: clearing the boss room on Normal records the clear, which unlocks the next difficulty")

	# ---- 关窗口: 还有没写的先写
	player.gain_exp(1)
	game.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	data = SaveDB.read()
	_check(not game._save_dirty and int(data["player"]["exp"]) == player.exp and int(data["player"]["level"]) == player.level,
		"SAVE: a close request flushes what was not written yet")

	# ---- 关了游戏再开: 人物和通关记录都是存档里的; 站在城镇里, HP / MP 回满(位置和 HP / MP 不存)
	player.hp = 3
	player.mp = 1.0
	var file := SaveDB.read()
	var lv := player.level
	var gained := player.exp
	await _drop(main)
	writes = SaveDB.writes
	var again := await _spawn_saved()
	var loaded := _player(again)
	_check(SaveDB.errors.is_empty() and SaveDB.writes == writes and loaded.level == lv and loaded.exp == gained and JSON.stringify(loaded.to_save()) == JSON.stringify(file["player"]),
		"SAVE: on the next start the character is exactly what the file holds (level, exp, skills, hotbar, bag, equipment, quick bar, gold, buy-back), and loading is not a change")
	_check(loaded.hp == loaded.max_hp and int(loaded.mp) == loaded.max_mp and _game(again).place is PlaceMap and not loaded.is_dead(),
		"SAVE: the loaded character stands in town with full HP / MP (the place, HP and MP are not saved)")
	_check(_game(again).cleared == file["cleared"] and _game(again).is_unlocked(trail, WorldDB.difficulty(1)), "SAVE: the dungeon clears come back, so do the unlocked difficulties")
	var s := loaded.inventory.stat_totals()
	var expect := CharacterDB.scaled(CharacterDB.base_stat("attack", loaded.level) + int(s.get("atk", 0)), CharacterDB.base_stat("str", loaded.level) + int(s.get("str", 0)), "attack")
	_check(loaded.attack_power == expect and expect > CharacterDB.base_stat("attack", loaded.level) and loaded.inventory.level == loaded.level \
		and loaded.skills.rank("basic_mastery") == 1 and loaded.skills.slot_skill(0) == "rising_slash" and loaded.skills.sp_left() >= 0,
		"SAVE: the attributes were refreshed from the loaded gear and skills (the iron sword's attack is in there)")
	# 读了档的人物再存: 还是那一份
	loaded.gain_exp(1)
	await _step(1)
	_check(int(SaveDB.read()["player"]["exp"]) == loaded.exp and int(SaveDB.read()["player"]["level"]) == loaded.level, "SAVE: the loaded character keeps saving as it plays")

	# ---- 存档整份坏了: 当作没有 → 新建人物, 第一份新的把坏的换掉
	await _drop(again)
	_write_raw_save("{ this is not json")
	var fresh := await _spawn_saved()
	_check(SaveDB.errors.size() == 1 and _player(fresh).level == 1 and _player(fresh).exp == 0 and _player(fresh).skills.rank("basic_mastery") == 0 \
		and _game(fresh).cleared.is_empty() and _player(fresh).inventory.count_of("iron_sword") == 1, "SAVE: a file that is not JSON counts as no save: a new character starts")
	data = SaveDB.read()
	_check(SaveDB.errors.is_empty() and int(data["player"]["level"]) == 1 and str(data["player"]["inventory"]["equipped"]["weapon"]["id"]) == "training_sword",
		"SAVE: the new character's file replaces the broken one")
	await _drop(fresh)
	var newer := _sample_save()
	newer["version"] = 99
	_write_raw_save(JSON.stringify(newer))
	fresh = await _spawn_saved()
	_check(SaveDB.errors.size() == 1 and _player(fresh).level == 1 and not _game(fresh).is_unlocked(trail, WorldDB.difficulty(1)), "SAVE: a save of an unknown version counts as no save too")

	# ---- 存档坏了几处: 能读的读, 坏的丢掉; 再存回去就是干净的
	await _drop(fresh)
	var part := _sample_save()
	part["player"]["inventory"]["bag"]["equipment"] = [{"id": "no_such_item"}, {"id": "swift_boots"}]
	part["player"]["skills"]["ranks"]["no_such_skill"] = 1
	_write_raw_save(JSON.stringify(part))
	var part_main := await _spawn_saved()
	var pp := _player(part_main)
	_check(SaveDB.errors.size() == 2 and pp.level == 5 and pp.inventory.count_of("swift_boots") == 1 and pp.inventory.count_of("no_such_item") == 0 \
		and pp.skills.rank("basic_mastery") == 2 and pp.skills.rank("no_such_skill") == 0 and _game(part_main).cleared_rank("forest_trail") == 2 \
		and _game(part_main).is_unlocked(trail, WorldDB.difficulty(2)),
		"SAVE: a file with a few broken spots loads the rest; the unknown item and skill are gone  [%s]" % str(SaveDB.errors))
	pp.gain_exp(1)
	await _step(1)
	data = SaveDB.read()
	_check(SaveDB.errors.is_empty() and int(data["player"]["exp"]) == 46, "SAVE: once the loaded character saves, the file is clean")
	await _drop(part_main)
	_wipe_save()

## 角色栏(和 DNF 一样几个角色各一份存档): 每一栏一份文件互不相干, 开局 / 存盘都对着 SaveDB.slot 那一栏; 创建角色的名字 / 职业只用在新建的那一栏
func _test_save_slots() -> void:
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	var main := await _spawn()
	var first := _player(main)
	var first_level := first.level
	first.gain_exp(10)
	await _step(1)
	_check(int(SaveDB.summary_at("1")["exp"]) == 10 and SaveDB.summary_at("2").is_empty() and SaveDB.summary_at("4").is_empty() and SaveDB.slot == "1",
		"SLOTS: a new character is written in the selected slot only - the other slots stay empty")
	await _drop(main)
	# 第 2 栏: 另开一个角色(选人界面上起的名、选的职业); 第 1 栏的不动
	Game.new_name = "Ada"
	Game.new_class = "archer"
	SaveDB.slot = "2"
	main = await _spawn_saved()
	var second := _player(main)
	_check(second.player_name == "Ada" and second.class_id == "archer" and second.level == 1 and second.exp == 0 and second.special_gauge().name == "Steady Aim" \
		and int(SaveDB.summary_at("1")["exp"]) == 10 and SaveDB.summary_at("2")["name"] == "Ada" and SaveDB.summary_at("2")["class"] == "archer",
		"SLOTS: the next slot starts a character of its own with the name and class given; the first slot's file is not touched")
	second.gain_exp(30)
	await _step(1)
	_check(int(SaveDB.summary_at("2")["exp"]) == 30 and int(SaveDB.summary_at("1")["exp"]) == 10, "SLOTS: what the second character gains is saved in the second slot only")
	await _drop(main)
	# 回到第 1 栏: 读到的是第 1 个角色
	SaveDB.slot = "1"
	main = await _spawn_saved()
	var back := _player(main)
	_check(back.exp == 10 and back.level == first_level and back.player_name == "PLAYER" and back.class_id == "swordsman" \
		and back.special_gauge().name == "Battle Aura" and SaveDB.errors.is_empty(), "SLOTS: starting on the first slot loads the first character - level, exp, name and class")
	await _drop(main)
	# 补齐原来的四个角色，按旧文件名留一份原样。写满新栏位后再逐个删掉。
	for n in [3, 4]:
		SaveDB.slot = str(n)
		var data := _sample_save()
		data.player.name = "Old%d" % n
		SaveDB.write(data)
	var original: Array[PackedByteArray] = []
	for n in range(1, 5):
		original.append(FileAccess.get_file_as_bytes("%s/character_%d.json" % [SaveDB.dir, n]))
	var fresh := true
	for n in range(5, 9):
		SaveDB.slot = str(n)
		fresh = fresh and not SaveDB.exists() and SaveDB.path() == "%s/character_%d.json" % [SaveDB.dir, n]
		var data := _sample_save()
		data.player.name = "New%d" % n
		data.player.exp = n
		SaveDB.write(data)
	_check(fresh, "SLOTS: slots five through eight have new paths alongside the original four")
	var names := ["PLAYER", "Ada", "Old3", "Old4", "New5", "New6", "New7", "New8"]
	var independent := true
	for i in names.size():
		var summary := SaveDB.summary_at(str(i + 1))
		independent = independent and summary.get("name") == names[i] and SaveDB.slot == "8"
	_check(independent, "SLOTS: all eight files can be read without moving the active slot")
	main = await _spawn_saved()
	_check(_player(main).player_name == "New8" and _player(main).exp == 8, "SLOTS: the main scene resumes slot eight with its own progress")
	await _drop(main)
	var erased := true
	for n in range(5, 9):
		SaveDB.slot = str(n)
		SaveDB.erase()
		erased = erased and not SaveDB.exists() and (n == 8 or SaveDB.summary_at(str(n + 1)).get("name") == names[n])
	_check(erased, "SLOTS: deleting a new slot cannot remove the next one")
	var intact := true
	for n in range(1, 5):
		var bytes := FileAccess.get_file_as_bytes("%s/character_%d.json" % [SaveDB.dir, n])
		intact = intact and not bytes.is_empty() and bytes == original[n - 1]
	_check(intact, "SLOTS: writes, loading and deletion in slots 5-8 keep all four existing saves byte for byte")
	for n in [3, 4]:
		SaveDB.slot = str(n)
		SaveDB.erase()
	# 删掉第 2 栏: 别的不动
	SaveDB.slot = "2"
	SaveDB.erase()
	_check(not SaveDB.exists() and not SaveDB.summary_at("1").is_empty(), "SLOTS: deleting a slot's save leaves the other slots alone")
	SaveDB.slot = "1"
	_wipe_save()

## 选人界面: 角色栏(几个在职业表里), 没有角色 / 有角色两种样子, 键盘和鼠标, 创建角色(起名 → 选职业 → 交给游戏建人物), 删除角色的确认框, 换语言
func _test_title_screen() -> void:
	_check(str(ProjectSettings.get_setting("application/run/main_scene", "")) == "res://scenes/title.tscn" and TitleScreen.MAIN_SCENE == "res://scenes/main.tscn",
		"TITLE: the game starts on the character select, which hands over to the main scene")
	var plain: TitleScreen = load("res://scenes/title.tscn").instantiate()
	_check(plain.launches, "TITLE: by default choosing Start / Create switches to the game (the tests switch it off)")
	plain.free()
	var keys := [SkillDB.action_key("move_up"), SkillDB.action_key("move_down"), SkillDB.action_key("ui_accept"), SkillDB.action_key("ui_cancel"), SkillDB.action_key("switch_language")]
	var slot_keys := [SkillDB.action_key("move_left"), SkillDB.action_key("move_right")]
	# 清空全部角色栏，避免上一次测试留下存档
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"

	# ---- 没有角色: 空的角色栏, 创建角色 / 退出游戏
	var title := await _spawn_title()
	await _step(2)
	_check(title.title_text() == "Sword and Magic" and title.heading_text() == "SELECT CHARACTER" and title.slot_count() == JobDB.slots() and JobDB.slots() == 8 and title.slot() == 0 \
		and title.slot_name_text() == "EMPTY SLOT" and title.slot_level_text() == "" and title.slot_detail_text() == "Create a character to start playing." \
		and title.slot_name_at(7) == "EMPTY SLOT" and title.slot_detail_at(7) == "", "TITLE: all eight slots start empty and the selected one says how to start")
	var layout_ok := true
	var screen := Rect2(0, 0, 1280, 720)
	for i in title.slot_count():
		var r := title.slot_card(i).get_global_rect()
		layout_ok = layout_ok and title.slot_card(i).is_visible_in_tree() and r.size.x > 100.0 and r.size.y >= 40.0 and screen.encloses(r)
		if i % 2 == 1:
			var left := title.slot_card(i - 1).get_global_rect()
			layout_ok = layout_ok and r.position.x >= left.end.x and r.position.y == left.position.y
		if i >= 2:
			var above := title.slot_card(i - 2).get_global_rect()
			layout_ok = layout_ok and r.position.y >= above.end.y and r.position.x == above.position.x
	_check(layout_ok, "TITLE: eight clickable slots in two columns and four rows, on screen and not overlapping")
	_check(title.start_text() == "CREATE CHARACTER" and not title.delete_button().visible and title.quit_text() == "QUIT" and title._shown().size() == 2 and title.selected() == 0,
		"TITLE: with no save the buttons are Create Character and Quit, the first one selected")
	_check(title.hint_text() == "%s / %s  slot      %s / %s  select      %s  confirm      %s  quit      %s  language" % [slot_keys[0], slot_keys[1], keys[0], keys[1], keys[2], keys[3], keys[4]],
		"TITLE: the hint line names the keys of the input map (A / D change the slot)  [%s]" % title.hint_text())
	var asked := [0]
	title.play_requested.connect(func() -> void: asked[0] += 1)
	await _press("move_down")
	_check(title.selected() == 1, "TITLE: S / down moves the selection down")
	await _press("move_down")
	_check(title.selected() == 0, "TITLE: the selection wraps around")
	await _press("move_right")
	_check(title.slot() == 1 and SaveDB.slot == "2" and title.selected() == 0 and title.slot_detail_text() == "Create a character to start playing." and title.slot_detail_at(0) == "",
		"TITLE: D / right moves to the next slot (SaveDB.slot follows); only the selected empty slot carries the hint")
	await _press("move_left")
	await _press("move_left")
	_check(title.slot() == 7 and SaveDB.slot == "8", "TITLE: left wraps around to the last slot")
	var reachable := true
	for i in 8:
		await _press("move_right")
		reachable = reachable and title.slot() == i and SaveDB.slot == str(i + 1)
	_check(reachable, "TITLE: right wraps back to one and reaches every slot across all four rows")

	# ---- 创建角色: 起名 → 选职业 → 交给游戏建人物
	await _press("ui_accept")
	_check(title.create_open() and title.create_step() == 1 and title.create_title_text() == "CREATE CHARACTER" and title.name_edit().max_length == JobDB.name_max() and asked[0] == 0 \
		and title.name_note_text() == "Up to 12 characters. Leave it empty to be called PLAYER." and not title.create_back_button().visible \
		and title.create_hint_text() == "Enter  confirm      Escape  cancel",
		"TITLE: Enter on Create Character opens the creation panel on its name step; nothing is asked of the game yet")
	# 真实的按键事件(名字框拿着焦点): J 是往名字里打的一个字母, 不是确认; Esc 一下就关掉面板(名字框不把它吃掉); 回车定下名字
	await _tap_key(KEY_J, "j")
	_check(title.create_step() == 1 and title.create_open() and title.name_edit().text == "j" and asked[0] == 0,
		"TITLE: with the name box focused a real J is a letter of the name - it does not confirm anything")
	await _tap_key(KEY_ESCAPE, "")
	_check(not title.create_open() and asked[0] == 0 and Game.new_name == "" and Game.new_class == "",
		"TITLE: ...and one real Esc closes the panel at once (the name box would swallow it as the end of editing)")
	await _press("ui_accept")
	_check(title.create_open() and title.create_step() == 1 and title.name_edit().text == "", "TITLE: it opens again with the name empty")
	title.name_edit().text = "Ada"
	await _tap_key(KEY_ENTER, "")
	_check(title.create_step() == 2 and title.create_title_text() == "CHOOSE A CLASS" and title.class_card_count() == 5 and title.class_name_at(0) == "Swordsman" and title.class_name_at(1) == "Archer" \
		and title.class_name_at(2) == "Steamwright" and title.class_name_at(3) == "Sorceress" and title.class_name_at(4) == "Warrioress" \
		and title.chosen_class() == 0 and title.class_desc_text() == I18n.t(JobDB.def("swordsman").desc) and title.create_back_button().visible and asked[0] == 0 \
		and title.create_hint_text() == "A / D  class      Enter  create      Escape  back" and title.create_ok_button().text == "Create",
		"TITLE: confirming the name leads to the class step - every base class of the table on a card, the first one chosen with its description")
	await _press("move_right")
	_check(title.chosen_class() == 1 and title.class_desc_text() == I18n.t(JobDB.def("archer").desc), "TITLE: D / right picks the next class, its description follows")
	await _tap_key(KEY_ESCAPE, "")
	_check(title.create_step() == 1 and title.create_open() and title.name_edit().text == "Ada" and title.chosen_class() == 1,
		"TITLE: a real Esc on the class step goes back to the name (the name box is hidden there, so nothing swallows it)")
	await _tap_key(KEY_ENTER, "")
	_check(title.create_step() == 2 and title.chosen_class() == 1, "TITLE: a real Enter in the name box confirms it again - the chosen class is remembered")
	await _press("ui_cancel")
	_check(title.create_step() == 1 and title.create_open() and title.name_edit().text == "Ada", "TITLE: Esc on the class step goes back to the name, which is still there")
	await _press("ui_cancel")
	_check(not title.create_open() and asked[0] == 0 and Game.new_class == "" and Game.new_name == "", "TITLE: Esc on the name step closes the panel without creating anything")
	# 鼠标: 点空的角色栏开始创建; 面板里的 Cancel / OK / Back / Create
	await _mouse_move(Vector2(30.0, 700.0))
	await _mouse_click(title.slot_card(3).get_global_rect().get_center())
	_check(title.create_open() and title.create_step() == 1 and title.name_edit().text == "" and title.chosen_class() == 0,
		"TITLE: clicking an empty slot starts creating a character there - the name empty again, the first class chosen again")
	await _mouse_click(title.create_cancel_button().get_global_rect().get_center())
	_check(not title.create_open() and asked[0] == 0, "TITLE: Cancel closes the panel")
	await _mouse_click(title.slot_card(3).get_global_rect().get_center())
	title.name_edit().text = "Robin"
	await _step(1)
	await _mouse_click(title.create_ok_button().get_global_rect().get_center())
	_check(title.create_step() == 2 and title.create_ok_button().text == "Create", "TITLE: OK on the name step goes on to the class")
	await _mouse_move(Vector2(30.0, 700.0))
	title._choose(1)
	await _step(1)
	await _mouse_click(title.create_back_button().get_global_rect().get_center())
	_check(title.create_step() == 1 and title.name_edit().text == "Robin", "TITLE: Back returns to the name, which is still there")
	await _mouse_click(title.create_ok_button().get_global_rect().get_center())
	await _mouse_move(Vector2(30.0, 700.0))
	await _press("move_left")
	_check(title.create_step() == 2 and title.chosen_class() == 0, "TITLE: A / left on the class step picks the class before (it was remembered over the Back)")
	await _press("move_right")
	await _press("attack")
	_check(asked[0] == 1 and not title.create_open() and Game.new_name == "Robin" and Game.new_class == "archer" and SaveDB.slot == "4" and not SaveDB.exists(),
		"TITLE: J creates the character - the name and the class are handed to the game, which is asked for; nothing is saved here, the game creates and saves")
	# 名字那一行里按回车也算定下名字
	await _press("ui_accept")
	title.name_edit().text_submitted.emit("By Enter")
	_check(title.create_step() == 2 and asked[0] == 1, "TITLE: Enter inside the name box confirms the name as well")
	await _press("ui_cancel")
	await _press("ui_cancel")
	_check(not title.create_open() and asked[0] == 1, "TITLE: ...and two Escapes back out of it without a second character")

	# ---- 游戏那边: 新人物带着选人界面上定下的名字和职业, 开局就存了一档
	await _press("ui_accept")
	title.name_edit().text = "Robin"
	await _tap_key(KEY_ENTER, "")
	await _press("move_right")
	await _tap_key(KEY_J, "j")
	_check(asked[0] == 2 and Game.new_name == "Robin" and Game.new_class == "archer" and not title.create_open(),
		"TITLE: creating again works the same way - a real Enter in the name box, a real J on the class step")
	var main := await _spawn()
	var player := _player(main)
	_check(player.player_name == "Robin" and player.class_id == "archer" and player.skills.class_id == "archer" and player.special_gauge().name == "Steady Aim" \
		and Game.new_name == "" and Game.new_class == "" and SaveDB.exists(),
		"TITLE: the game builds the new character with the name and the class from the select screen (the archer's gauge), then saves it")
	_check(SaveDB.summary_at("4")["name"] == "Robin" and SaveDB.summary_at("4")["class"] == "archer" and SaveDB.summary_at("1").is_empty() and SaveDB.summary_at("3").is_empty(),
		"TITLE: the new character is saved in the slot it was created in - the other slots stay empty")
	await _drop(main)
	Game.new_name = "  Max Power Overflow Name  "
	Game.new_class = "swordsman"
	main = await _spawn()
	player = _player(main)
	_check(player.player_name == "Max Power Ov" and player.class_id == "swordsman" and player.special_gauge().name == "Battle Aura" and Game.new_name == "" and Game.new_class == "",
		"TITLE: a name is trimmed and cut to the length the class table allows (12 characters)")
	await _drop(main)
	Game.new_class = "blade_saint"   # 创建角色只能选基础职业: 别的不收, 按第一个基础职业
	Game.new_name = "Shop"
	main = await _spawn()
	_check(_player(main).class_id == "swordsman" and _player(main).player_name == "Shop" and Game.new_class == "" and Game.new_name == "",
		"TITLE: a class that is not a base class is not taken at creation - the first base class is")
	await _drop(main)
	Game.new_class = "archer"         # 有存档可读的开局不看这两个值
	Game.new_name = "Stale"
	main = await _spawn_saved()
	_check(_player(main).class_id == "swordsman" and _player(main).player_name == "Shop" and Game.new_class == "" and Game.new_name == "",
		"TITLE: with a save to load the leftover creation values are not used, and are dropped")
	await _drop(main)

	# ---- 选人界面上看得到它: 名字(不翻译)/ 职业 / 等级
	SaveDB.slot = "4"
	title.refresh()
	await _step(2)
	_check(title.slot() == 3 and title.slot_name_text() == "Shop" and title.slot_level_text() == "Swordsman  ·  Lv.1" \
		and title.slot_detail_text() == "EXP 0 / %d      ·      0 dungeons cleared" % CharacterDB.exp_to_next(1) and title.start_text() == "GAME START" and title.delete_button().visible,
		"TITLE: the new character shows in its slot - name, class, level - with Game Start / Delete Character")

	# ---- 有角色(第 1 栏放一份玩了一会儿的存档): 游戏开始 / 删除角色 / 退出游戏; 鼠标停上去就选中, 点一下就按。
	# refresh() 之后要等容器排完版(下一帧)再去量按钮的位置
	SaveDB.slot = "1"
	SaveDB.write(_sample_save())
	title.refresh()
	await _step(2)
	_check(title.slot() == 0 and title.start_text() == "GAME START" and title.delete_button().visible and title.delete_text() == "DELETE CHARACTER" and title._shown().size() == 3,
		"TITLE: with a save the buttons are Game Start, Delete Character and Quit")
	_check(title.slot_name_text() == "PLAYER" and title.slot_level_text() == "Swordsman  ·  Lv.5" and title.slot_level_at(3) == "Swordsman  ·  Lv.1" \
		and title.slot_detail_text() == "EXP 45 / %d      ·      2 dungeons cleared" % CharacterDB.exp_to_next(5), "TITLE: each slot shows its character's name, class, level, exp and clears")
	var before_slot: int = asked[0]
	await _mouse_move(title.slot_card(3).get_global_rect().get_center())
	_check(title.slot() == 0 and SaveDB.slot == "1" and title.slot_name_text() == "PLAYER",
		"TITLE: moving the mouse across another slot leaves the selected character alone")
	await _mouse_click(title.slot_card(3).get_global_rect().get_center())
	_check(title.slot() == 3 and SaveDB.slot == "4" and title.slot_name_text() == "Shop" and title.start_text() == "GAME START"
		and not title.create_open() and asked[0] == before_slot, "TITLE: one click selects a saved character without starting the game")
	await _mouse_click(title.slot_card(0).get_global_rect().get_center())
	_check(title.slot() == 0 and SaveDB.slot == "1" and title.slot_name_text() == "PLAYER", "TITLE: clicking another slot selects that one")
	await _mouse_move(Vector2(30.0, 700.0))
	await _mouse_move(title.quit_button().get_global_rect().get_center())
	_check(title.selected() == 2, "TITLE: the mouse hovering a button selects it")
	var played: int = asked[0]
	await _mouse_click(title.start_button().get_global_rect().get_center())
	_check(asked[0] == played + 1 and title.selected() == 0 and not title.create_open(), "TITLE: clicking Game Start asks for the game")

	# ---- 删除角色(键盘): 先弹确认框; Esc 取消, 角色还在; Enter 真的删, 角色栏变空
	await _mouse_move(Vector2(30.0, 700.0))
	await _press("move_down")
	_check(title.selected() == 1 and title.delete_button().visible, "TITLE: down from Game Start selects Delete Character")
	await _press("ui_accept")
	_check(title.confirm_open() and title.confirm_title_text() == "Delete this character?" and title.confirm_line_text() == "PLAYER  ·  Lv.5" \
		and title.confirm_note_text() == "The save file is deleted for good. This cannot be undone." and SaveDB.exists(), "TITLE: Delete Character asks first, naming the character; nothing is deleted yet")
	var before_delete: int = asked[0]
	await _press("ui_cancel")
	_check(not title.confirm_open() and SaveDB.exists() and title.start_text() == "GAME START" and asked[0] == before_delete, "TITLE: Esc on the confirmation keeps the character")
	await _press("ui_accept")
	await _press("ui_accept")
	_check(asked[0] == before_delete and not title.confirm_open() and not SaveDB.exists() and not title.delete_button().visible \
		and title.start_text() == "CREATE CHARACTER" and title.slot_name_text() == "EMPTY SLOT" and title.selected() == 0,
		"TITLE: confirming deletes the save for good: the slot is empty again and Create Character is selected")
	_check(SaveDB.summary_at("4")["name"] == "Shop", "TITLE: deleting one character leaves the others alone")

	# ---- 删除角色(鼠标): 点确认框的 Cancel / Delete
	SaveDB.write(_sample_save())
	title.refresh()
	await _step(2)
	await _mouse_click(title.delete_button().get_global_rect().get_center())
	await _step(2)
	_check(title.confirm_open(), "TITLE: clicking Delete Character opens the confirmation")
	await _mouse_click(title.confirm_cancel().get_global_rect().get_center())
	_check(not title.confirm_open() and SaveDB.exists(), "TITLE: the confirmation's Cancel button keeps the character")
	await _mouse_click(title.delete_button().get_global_rect().get_center())
	await _step(2)
	await _mouse_click(title.confirm_delete().get_global_rect().get_center())
	_check(not title.confirm_open() and not SaveDB.exists() and title.start_text() == "CREATE CHARACTER", "TITLE: the confirmation's Delete button deletes the save")

	# ---- 换语言: 所有的字跟着换(人物的名字不翻)
	SaveDB.write(_sample_save())
	title.refresh()
	await _step(2)
	_check(keys == ["W", "S", "Enter", "Escape", "F2"] and slot_keys == ["A", "D"] and title.hint_text() == "A / D  slot      W / S  select      Enter  confirm      Escape  quit      F2  language",
		"TITLE: the hint line names the keys from the input map (A, D, move keys, Enter, Escape, F2)")
	await _press("switch_language")
	_check(I18n.current() == "zh_CN" and title.heading_text() == "选择角色" and title.start_text() == "游戏开始" and title.delete_text() == "删除角色" \
		and title.quit_text() == "退出游戏" and title.slot_name_text() == "PLAYER" and title.slot_level_text() == "剑士  ·  Lv.5" and title.slot_name_at(3) == "Shop" \
		and title.slot_detail_text() == "EXP 45 / %d      ·      通关过 2 个地下城" % CharacterDB.exp_to_next(5), "TITLE: F2 switches the language and every text follows - the character's name excepted (a name is never translated), its class translated")
	var zh_keys := [SkillDB.action_key("move_up"), SkillDB.action_key("move_down"), SkillDB.action_key("ui_accept"), SkillDB.action_key("ui_cancel"), SkillDB.action_key("switch_language")]
	_check(zh_keys == ["W", "S", "回车", "Esc", "F2"] and title.hint_text() == "A / D  角色栏      W / S  选择      回车  确认      Esc  退出      F2  切换语言",
		"TITLE: the hint line follows, key caps included (Enter and Escape have Chinese names)")
	await _mouse_click(title.delete_button().get_global_rect().get_center())
	_check(title.confirm_title_text() == "删除这个角色？" and title.confirm_line_text() == "PLAYER  ·  Lv.5" and title.confirm_note_text() == "存档会被彻底删除。删除之后无法恢复。" \
		and title.confirm_delete().text == "删除" and title.confirm_cancel().text == "取消" \
		and title.confirm_hint_text() == "%s  删除      %s  取消" % [SkillDB.action_key("ui_accept"), SkillDB.action_key("ui_cancel")], "TITLE: the confirmation is translated too")
	await _press("ui_cancel")
	# 创建角色的面板也跟着换
	await _press("move_right")
	await _press("ui_accept")
	_check(title.slot() == 1 and title.create_open() and title.create_step() == 1 and title.create_title_text() == "创建角色" and title.create_hint_text() == "回车  确认      Esc  取消" \
		and title.name_edit().placeholder_text == "PLAYER" and title.name_edit().max_length == JobDB.name_max() and title.name_note_text() == "最多 12 个字。留空就叫PLAYER。" \
		and title.create_ok_button().text == "确定" and title.create_cancel_button().text == "取消",
		"TITLE: the creation panel is translated - title, buttons and hint")
	title.name_edit().text_submitted.emit("中文名")
	_check(title.create_step() == 2 and title.create_title_text() == "选择职业" and title.class_name_at(0) == "剑士" and title.class_name_at(1) == "弓箭手" \
		and title.class_desc_text() == I18n.t(JobDB.def("swordsman").desc) and I18n.current() == "zh_CN" and title.create_back_button().text == "返回" \
		and title.create_ok_button().text == "创建" and title.create_hint_text() == "A / D  职业      回车  创建      Esc  返回",
		"TITLE: ...its class step too - the class names and descriptions come from the class table")
	await _press("ui_cancel")
	await _press("ui_cancel")
	await _press("switch_language")
	_check(I18n.current() == "en" and title.slot() == 1 and title.start_text() == "CREATE CHARACTER" and title.slot_name_at(0) == "PLAYER" \
		and title.confirm_title_text() == "Delete this character?" and SaveDB.summary_at("1")["name"] == "PLAYER" and not SaveDB.exists() and not title.create_open(),
		"TITLE: back to English (still on the empty slot that was being created in), the character in the first slot still there")

	# ---- 创建角色的面板开着的时候换语言: 面板里的字跟着换(不是只在打开的时候写一遍)
	await _press("ui_accept")
	await _step(2)
	var create_en: bool = title.create_open() and title.create_step() == 1 and title.create_title_text() == "CREATE CHARACTER" and title.create_ok_button().text == "OK" \
		and title.create_cancel_button().text == "Cancel" and title.create_hint_text() == "Enter  confirm      Escape  cancel" and title.name_note_text() == "Up to 12 characters. Leave it empty to be called PLAYER."
	await _press("switch_language")
	_check(create_en and I18n.current() == "zh_CN" and title.create_open() and title.create_step() == 1 and title.create_title_text() == "创建角色" and title.create_ok_button().text == "确定" \
		and title.create_cancel_button().text == "取消" and title.create_hint_text() == "回车  确认      Esc  取消" and title.name_note_text() == "最多 12 个字。留空就叫PLAYER。",
		"TITLE: switching the language while the creation panel is open rewrites it - title, buttons, hint and note (the language key works there too)")
	await _press("ui_accept")
	await _step(2)
	var class_zh: bool = title.create_step() == 2 and title.create_title_text() == "选择职业" and title.class_name_at(0) == "剑士" and title.class_name_at(1) == "弓箭手" and title.create_ok_button().text == "创建"
	await _press("switch_language")
	_check(class_zh and I18n.current() == "en" and title.create_step() == 2 and title.create_title_text() == "CHOOSE A CLASS" and title.class_name_at(0) == "Swordsman" \
		and title.class_name_at(1) == "Archer" and title.create_ok_button().text == "Create",
		"TITLE: ...the language key works on the class step too - the class cards follow, both ways")
	await _press("ui_cancel")
	await _press("ui_cancel")
	_check(I18n.current() == "en" and not title.create_open(), "TITLE: ...and the panel shuts with everything back in English")

	# ---- 满级的角色: 经验那一行写 EXP MAX(没有下一级了)
	var top := _sample_save()
	SaveDB.slot = "1"   # 选中的是第 2 栏: 这份存档要写进第 1 栏
	top["player"]["level"] = CharacterDB.max_level()
	top["player"]["exp"] = 0
	SaveDB.write(top)
	title.refresh()
	await _step(2)
	await _mouse_click(title.slot_card(0).get_global_rect().get_center())
	_check(title.slot() == 0 and title.slot_name_text() == "PLAYER" and title.slot_level_text() == "Swordsman  ·  Lv.%d" % CharacterDB.max_level() \
		and title.slot_detail_text() == "EXP MAX      ·      2 dungeons cleared",
		"TITLE: a character at the level cap shows EXP MAX instead of a next level")
	SaveDB.erase()

	# ---- 最后一栏: 点击创建，实际进游戏后回到选人界面，取消删除再删除，原来第 4 栏不变。
	await _mouse_click(title.slot_card(7).get_global_rect().get_center())
	_check(title.create_open() and title.slot() == 7 and SaveDB.slot == "8", "TITLE: clicking the last empty slot begins creation in slot eight")
	await _mouse_move(Vector2(30.0, 700.0))
	title.name_edit().text = "Ivy"
	await _tap_key(KEY_ENTER, "")
	await _press("move_left")
	await _press("ui_accept")
	_check(Game.new_name == "Ivy" and Game.new_class == "warrioress" and SaveDB.slot == "8", "TITLE: creation hands off the name and class in the last slot")
	title.queue_free()
	await get_tree().process_frame
	main = await _spawn_saved()
	await _drop(main)
	title = await _spawn_title()
	_check(title.slot() == 7 and title.slot_name_text() == "Ivy" and title.slot_name_at(3) == "Shop" and title.start_text() == "GAME START",
		"TITLE: returning to character selection reselects slot eight, with slot four intact")
	await _press("move_down")
	await _press("ui_accept")
	await _press("move_left")
	_check(title.confirm_open() and title.confirm_line_text() == "Ivy  ·  Lv.1" and title.slot() == 7 and SaveDB.slot == "8",
		"TITLE: the delete prompt in slot eight blocks switching the target")
	await _press("ui_cancel")
	_check(not title.confirm_open() and SaveDB.summary_at("8").get("name") == "Ivy", "TITLE: cancelling deletion keeps slot eight")
	await _press("ui_accept")
	await _press("ui_accept")
	_check(not title.confirm_open() and not SaveDB.exists() and title.slot() == 7 and title.slot_name_text() == "EMPTY SLOT"
		and SaveDB.summary_at("4").get("name") == "Shop", "TITLE: deleting slot eight keeps the earlier character and leaves slot eight selected")

	# ---- 基础职业有三个以上的时候左右才分得出来(两个的时候两边都是"另一个"): 右 = 下一个, 到头绕回; 左 = 上一个
	_use_classes({"classes": [{"id": "a", "name": "Alpha", "desc": "First"}, {"id": "b", "name": "Beta", "desc": "Second"}, {"id": "c", "name": "Gamma", "desc": "Third"}]})
	title.queue_free()
	await get_tree().process_frame
	title = await _spawn_title()
	await _press("ui_accept")
	title.name_edit().text = "Dir"
	await _press("ui_accept")
	var three: bool = title.create_step() == 2 and title.class_card_count() == 3 and title.class_name_at(0) == "Alpha" and title.class_name_at(1) == "Beta" \
		and title.class_name_at(2) == "Gamma" and title.chosen_class() == 0 and title.class_desc_text() == "First"
	await _press("move_right")
	var right1: bool = title.chosen_class() == 1 and title.class_desc_text() == "Second"
	await _press("move_right")
	var right2: bool = title.chosen_class() == 2 and title.class_desc_text() == "Third"
	await _press("move_right")
	var wrapped: bool = title.chosen_class() == 0
	await _press("move_left")
	var left1: bool = title.chosen_class() == 2
	await _press("move_left")
	await _press("move_left")
	_check(three and right1 and right2 and wrapped and left1 and title.chosen_class() == 0,
		"TITLE: with three base classes D / right walks on to the next one and wraps round at the end, A / left goes back the other way")
	_check(is_equal_approx((title.class_card(0) as Control).get_global_rect().size.x, TitleScreen.CLASS_CARD_SIZE.x), "TITLE: with no more than four base classes the cards keep their full width")
	JobDB._reset()
	JobDB.ensure_loaded()
	_check(JobDB.errors.is_empty() and JobDB.slots() == 8 and JobDB.classes().size() == 10, "TITLE: the real class table loads again afterwards")
	title.queue_free()
	await get_tree().process_frame
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
