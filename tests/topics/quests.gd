extends "res://tests/harness.gd"
## 测试的主题之一: 任务 / 成就 / 金币和商店 / 职业和特性。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

# ---------------------------------------------------------------- 金币与商店: 配置和规则(纯数据)
## shops.json / 掉落表的金币 / 难度的金币倍率能读出来而且每一项都写得对; 掷金币; Inventory 的钱包(上限)和买 / 卖 / 回购;
## 写错的地方 ShopDB / DropDB / ItemDB 会报出来
func _test_shop_data() -> void:
	ShopDB.ensure_loaded()
	var ids := ShopDB.ids()
	_check(ShopDB.errors.is_empty(), "SHOP CONFIG: shops.json loads without errors  %s" % str(ShopDB.errors))
	_check(ids == ["general_store", "forge", "dungeon_supply"], "SHOP CONFIG: the shops come from the config, in its order  %s" % str(ids))
	var store := ShopDB.shop("general_store")
	var potion := ItemDB.item("potion_hp_small")
	var large := ItemDB.item("potion_hp_large")
	_check(store != null and store.display_name == "General Store" and store.goods.size() == 13 and store.item(0) == potion and int(store.goods[0]["price"]) == potion.price
		and store.item(1) == large and int(store.goods[1]["price"]) == large.price and store.item(2) == ItemDB.item("bag_ticket") and int(store.goods[2]["price"]) == 300
		and store.item(12) == ItemDB.item("book_rising") and int(store.goods[12]["price"]) == 200 and store.item(13) == null
		and ShopDB.has("forge") and not ShopDB.has("no_such"),
		"SHOP CONFIG: a shop lists its goods; goods without a price of their own sell at the item's price")
	_check(ShopDB.sell_price(potion) == 5 and ShopDB.sell_price(ItemDB.item("slime_jelly")) == 1 and ShopDB.sell_price(ItemDB.item("moonlit_sabre")) == 1500,
		"SHOP CONFIG: selling pays the price times sell_ratio, rounded down (20 -> 5, 5 -> 1, 6000 -> 1500)")
	_check(ShopDB.gold_name() == "Gold" and ShopDB.gold_color() == Color("ffd96a") and ShopDB.gold_max() == 200000000 and ShopDB.buyback_max() == 24,
		"SHOP CONFIG: gold has a name, a colour and a cap; a shop remembers a limited number of sold stacks")
	# 城镇里的店员: 摆设里写了 shop 的 NPC 开的都是配置里有的商店, 别的摆设不是店员
	var keepers := 0
	var keepers_ok := true
	for p in TownDB.start_town().places:
		for raw in p.props:
			var prop := Prop.make(raw)
			if raw.has("shop"):
				keepers += 1
				keepers_ok = keepers_ok and prop.kind == Prop.Kind.NPC and ShopDB.has(prop.shop)
			else:
				keepers_ok = keepers_ok and not prop.is_keeper()
			prop.free()   # 没进场景树的节点用完自己释放, 不然进程退出时报泄漏
	_check(keepers == 2 and keepers_ok, "SHOP CONFIG: the town's shopkeepers (%d) are NPCs that open shops the config knows; other props are not keepers" % keepers)
	var gold_by_difficulty: Array = []
	for d in WorldDB.difficulties():
		gold_by_difficulty.append(d.gold)
	_check(gold_by_difficulty == [1.0, 1.2, 1.5, 2.0], "GOLD CONFIG: every difficulty has a gold multiplier  %s" % str(gold_by_difficulty))

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	ShopDB._reset()
	ShopDB._parse({
		"gold": {"name": "", "color": "nope", "max": 0, "bogus": 1},
		"sell_ratio": 1.5,
		"buyback_max": 0,
		"extra": 1,
		"shops": [
			{"name": "No Id"},
			{"id": "a", "name": "A", "goods": [{"id": "potion_hp_small"}, {"id": "no_such"}, {"id": "potion_hp_small"}, {"id": "iron_sword", "price": -1}, "bogus"]},
			{"id": "a"},
			{"id": "b", "goods": "nope"},
			"not a dict",
			{"id": "c", "goods": [{"id": "slime_jelly", "prce": 3}]},
		],
	})
	ShopDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := ShopDB.errors
	var kept: Array[String] = ShopDB.ids()
	_check(kept == ["a", "c"] and bad.size() == 17 and str(bad).contains("不认识的字段") and str(bad).contains("重复") and str(bad).contains("no_such") and str(bad).contains("一件货都没有"),
		"SHOP VALIDATION: a broken config is reported instead of crashing; broken shops are dropped, broken goods skipped (%d problems, expected 17)  %s" % [bad.size(), str(bad)])
	_check(ShopDB.shop("a").goods.size() == 1 and int(ShopDB.shop("a").goods[0]["price"]) == 20 and int(ShopDB.shop("c").goods[0]["price"]) == 5
		and ShopDB.sell_price(potion) == 0 and ShopDB.gold_max() == ShopDB.DEFAULT_GOLD_MAX,
		"SHOP VALIDATION: a bad price / an unknown field costs only that good; a bad sell_ratio means shops pay nothing, a bad cap falls back to the default")
	ShopDB._reset()
	ShopDB.ensure_loaded()
	_check(ShopDB.errors.is_empty() and ShopDB.ids() == ids, "SHOP VALIDATION: the real config loads again after the broken one")

	# 掷金币: 按掉落表的金币规则和等级; 精英 / Boss 的倍率; 掉落表可以覆盖一部分
	DropDB.ensure_loaded()
	var slime_rule := DropDB.table("slime").gold
	var boss_rule := DropDB.table("ogre_boss").gold
	_check(slime_rule.chance == 1.0 and slime_rule.min_amount == 3 and slime_rule.max_amount == 7 and slime_rule.per_level == 2
		and boss_rule.min_amount == 30 and boss_rule.max_amount == 60 and boss_rule.chance == 1.0 and boss_rule.per_level == 2,
		"GOLD CONFIG: every drop table rolls gold by the shared rule; a table can override part of it (the boss drops more)")
	_check(DropDB.gold_scale(Monster.Rank.NORMAL) == 1.0 and DropDB.gold_scale(Monster.Rank.ELITE) == 4.0 and DropDB.gold_scale(Monster.Rank.BOSS) == 12.0, "GOLD CONFIG: elites and bosses drop more gold")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var in_range := true
	for i in 100:
		var g := DropDB.roll_gold("slime", 4, 1.0, rng)
		in_range = in_range and g >= 9 and g <= 13   # [3, 7] + 2 x (4 - 1)
	_check(in_range, "GOLD CONFIG: with the real rule a Lv.4 slime drops 9 ~ 13 gold")
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 0.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"gold": {"chance": 1.0, "amount": [10, 10], "per_level": 5, "elite": 4.0, "boss": 12.0},
		"monsters": [{"id": "g_always"}, {"id": "g_never", "gold": {"chance": 0.0}}, {"id": "g_fixed", "gold": {"amount": [3, 3], "per_level": 0}}, {"id": "g_rare", "gold": {"chance": 0.5}}],
	})
	DropDB._loaded = true
	var rolled := true
	var seen_rare := false
	for i in 60:
		var r := DropDB.roll_gold("g_rare", 1, 1.0, rng)
		seen_rare = seen_rare or r > 0
		rolled = rolled and (r == 10 or r == 0) and DropDB.roll_gold("g_always", 1, 1.0, rng) == 10 and DropDB.roll_gold("g_always", 5, 1.0, rng) == 30 \
			and DropDB.roll_gold("g_always", 1, 4.0, rng) == 40 and DropDB.roll_gold("g_never", 1, 1.0, rng) == 0 \
			and DropDB.roll_gold("g_fixed", 9, 1.0, rng) == 3 and DropDB.roll_gold("no_such", 1, 1.0, rng) == 0
	_check(rolled and seen_rare, "GOLD ROLL: gold follows the table's rule and the monster's level, times the scale passed in; chance 0 or no table -> none, chance 0.5 -> some of the time")
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 0.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"gold": "nope",
		"monsters": [{"id": "g_bad", "gold": {"chance": 2, "amount": [3, 1], "per_level": -1, "elite": 3}}],
	})
	DropDB._loaded = true
	var bad_gold := DropDB.errors
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 0.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"gold": {"elite": 0},
		"monsters": [{"id": "g_bad2", "gold": "x"}],
	})
	DropDB._loaded = true
	var bad_gold2: int = DropDB.errors.size()
	var rolls_nothing := DropDB.roll_gold("g_bad", 1, 1.0, rng) == 0 and DropDB.roll_gold("g_bad2", 1, 1.0, rng) == 0
	DropDB._reset()
	DropDB.ensure_loaded()
	_check(bad_gold.size() == 5 and str(bad_gold).contains("不是一个对象") and str(bad_gold).contains("elite") and bad_gold2 == 2 and rolls_nothing and DropDB.errors.is_empty(),
		"GOLD VALIDATION: a broken gold rule is reported (not an object, chance out of range, min above max, negative per level, elite only on the shared rule, elite must be above 0) and rolls nothing  %d / %d" % [bad_gold.size(), bad_gold2])
	# 配置里没写 gold: 谁都不掉金币
	DropDB._reset()
	DropDB._parse({"gear": {"chance": 0.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]}, "monsters": [{"id": "g_none"}]})
	DropDB._loaded = true
	var none := DropDB.roll_gold("g_none", 5, 1.0, rng) == 0 and DropDB.errors.is_empty()
	DropDB._reset()
	DropDB.ensure_loaded()
	_check(none, "GOLD ROLL: a config without a gold rule drops no gold")

	# 钱包: 上限; 得到 / 花掉
	var inv := Inventory.new()
	var deltas: Array = []
	inv.gold_changed.connect(func(delta: int) -> void: deltas.append(delta))
	_check(inv.gold == 0 and inv.add_gold(50) == 50 and inv.gold == 50 and deltas == [50], "GOLD: gold is a number on the character, not an item; adding reports the change")
	_check(inv.add_gold(0) == 0 and inv.add_gold(-5) == 0 and deltas.size() == 1 and inv.spend_gold(0) and deltas.size() == 1, "GOLD: zero or negative amounts change nothing")
	inv.gold = ShopDB.gold_max() - 30
	_check(inv.add_gold(100) == 30 and inv.gold == ShopDB.gold_max() and deltas.back() == 30 and inv.add_gold(1) == 0, "GOLD: gold is capped at the config's max; what does not fit is not taken")
	_check(not inv.spend_gold(ShopDB.gold_max() + 1) and inv.gold == ShopDB.gold_max() and not inv.spend_gold(-1) and inv.spend_gold(25)
		and inv.gold == ShopDB.gold_max() - 25 and deltas.back() == -25, "GOLD: spending needs enough gold; a failed spend changes nothing")
	_check(I18n.num(0) == "0" and I18n.num(999) == "999" and I18n.num(1000) == "1,000" and I18n.num(1234567) == "1,234,567" and I18n.num(-1500) == "-1,500",
		"GOLD: amounts are written with thousands separators (I18n.num; how it follows the language is in _test_i18n_numbers)")
	_check(Inventory.new().gold == 0, "GOLD: a fresh inventory has no gold")
	var fresh := Inventory.new()
	fresh.apply_starter(ItemDB.starter())
	_check(fresh.gold == 150, "GOLD: the starter kit's gold is handed out with its items")

	inv.apply_starter(ItemDB.starter())   # 后面的买卖用带着开局礼包的物品栏
	# 买: 钱够、放得下才成交
	inv.gold = 0
	var shop_id := "general_store"
	var potions: int = inv.count_of("potion_hp_small")
	var gold_events0: int = deltas.size()
	_check(inv.buy(shop_id, 0) == Inventory.Trade.NO_GOLD and inv.count_of("potion_hp_small") == potions, "BUY: without gold nothing is sold")
	inv.gold = 19
	_check(inv.buy(shop_id, 0) == Inventory.Trade.NO_GOLD and inv.gold == 19, "BUY: one gold short is still not enough")
	inv.gold = 100
	_check(inv.buy(shop_id, 0) == Inventory.Trade.OK and inv.gold == 80 and inv.count_of("potion_hp_small") == potions + 1 and deltas.slice(gold_events0) == [-20],
		"BUY: buying pays the price and puts the item into the bag")
	_check(inv.buy(shop_id, 0, 3) == Inventory.Trade.OK and inv.gold == 20 and inv.count_of("potion_hp_small") == potions + 4, "BUY: buying several at once pays several times")
	_check(inv.buy(shop_id, 0, 2) == Inventory.Trade.NO_GOLD and inv.buy(shop_id, 13) == Inventory.Trade.NO_SUCH_THING and inv.buy("no_such", 0) == Inventory.Trade.NO_SUCH_THING
		and inv.buy(shop_id, 0, 0) == Inventory.Trade.NO_SUCH_THING and inv.buy(shop_id, -1) == Inventory.Trade.NO_SUCH_THING and inv.gold == 20 and inv.count_of("potion_hp_small") == potions + 4,
		"BUY: not enough gold for the whole lot, or no such goods / shop / count -> nothing happens")
	var tight := Inventory.new()
	tight.gold = 100000
	var stack_max := potion.max_stack
	potion.max_stack = 2
	while tight.add(potion, 2) == 0:
		pass   # 把消耗品页塞满(每格 2 个)
	var room: int = tight.room_for(potion)
	var full_buys: bool = tight.buy(shop_id, 0) == Inventory.Trade.NO_ROOM and tight.buy(shop_id, 0, 5) == Inventory.Trade.NO_ROOM and tight.gold == 100000
	potion.max_stack = stack_max
	_check(room == 0 and full_buys and tight.room_for(potion) > 0, "BUY: with a full bag nothing is sold, not even part of it")
	# 卖: 只收物品栏 / 快捷栏里的, 整堆一起卖, 得 定价 x sell_ratio x 个数, 记进这家商店的回购列表
	inv.gold = 0
	var jelly_ref := _ref_of(inv, "slime_jelly")
	_check(inv.sell(shop_id, jelly_ref) == Inventory.Trade.OK and inv.gold == 3 and inv.count_of("slime_jelly") == 0
		and inv.buyback_of(shop_id) == [{"id": "slime_jelly", "count": 3, "total": 3}] and inv.buyback_of("forge").is_empty(),
		"SELL: a whole stack goes for sell price x count and is remembered by that shop for buying back")
	_check(inv.sell(shop_id, jelly_ref) == Inventory.Trade.CANNOT_SELL and inv.sell(shop_id, Inventory.Ref.equip("weapon")) == Inventory.Trade.CANNOT_SELL
		and inv.sell(shop_id, Inventory.Ref.bag("equipment", 23)) == Inventory.Trade.CANNOT_SELL and inv.sell("no_such", _ref_of(inv, "iron_sword")) == Inventory.Trade.NO_SUCH_THING
		and inv.count_of("iron_sword") == 1, "SELL: an empty slot, something worn, or a shop that does not exist -> nothing is sold")
	var medal := ItemDB.item("novice_medal")
	var price := medal.price
	medal.price = 0
	var unsold: bool = ShopDB.sell_price(medal) == 0 and inv.sell(shop_id, _ref_of(inv, "novice_medal")) == Inventory.Trade.CANNOT_SELL and inv.count_of("novice_medal") == 1
	medal.price = price
	_check(unsold, "SELL: something with no price is not bought by shops")
	# 回购: 按卖价整条买回; 钱不够 / 放不下时那条还在
	inv.gold = 2
	_check(inv.buy_back(shop_id, 0) == Inventory.Trade.NO_GOLD and inv.count_of("slime_jelly") == 0 and inv.buyback_of(shop_id).size() == 1,
		"BUY BACK: without the gold it cost nothing comes back; the offer stays")
	var jelly := ItemDB.item("slime_jelly")
	var jelly_max := jelly.max_stack
	jelly.max_stack = 1
	while inv.add(jelly, 1) == 0:
		pass   # 把材料页塞满(每格 1 个)
	inv.gold = 100
	_check(inv.buy_back(shop_id, 0) == Inventory.Trade.NO_ROOM and inv.buyback_of(shop_id).size() == 1, "BUY BACK: with a full bag it stays in the list")
	jelly.max_stack = jelly_max
	while true:
		var left_ref := _ref_of(inv, "slime_jelly")
		if left_ref == null:
			break
		inv.take(left_ref)
	_check(inv.gold == 100 and inv.buy_back(shop_id, 0) == Inventory.Trade.OK and inv.gold == 97 and inv.count_of("slime_jelly") == 3 and inv.buyback_of(shop_id).is_empty(),
		"BUY BACK: the sold stack comes back for what it sold for")
	_check(inv.buy_back(shop_id, 0) == Inventory.Trade.NO_SUCH_THING and inv.buy_back("forge", 0) == Inventory.Trade.NO_SUCH_THING and inv.buy_back(shop_id, -1) == Inventory.Trade.NO_SUCH_THING,
		"BUY BACK: nothing left to buy back")
	# 超了 buyback_max 条: 最早卖的挤掉
	_check(inv.sell(shop_id, _ref_of(inv, "slime_jelly")) == Inventory.Trade.OK and inv.gold == 100 and inv.buyback_of(shop_id).size() == 1, "SELL: setup - the jelly is sold again")
	var limit := ShopDB._buyback_max
	ShopDB._buyback_max = 2
	for id in ["iron_sword", "copper_ring", "swift_boots"]:
		inv.sell(shop_id, _ref_of(inv, id))
	var remembered: Array = inv.buyback_of(shop_id)
	ShopDB._buyback_max = limit
	_check(remembered.size() == 2 and remembered[0]["id"] == "swift_boots" and remembered[1]["id"] == "copper_ring" and inv.buyback_of("forge").is_empty(),
		"SELL: a shop remembers at most buyback_max sold stacks - the oldest are dropped; other shops keep their own lists")

	# 开局带的钱写坏了会报出来
	ItemDB._reset()
	ItemDB._parse({
		"slots": [{"id": "weapon", "name": "Weapon"}],
		"rarities": [{"id": "common", "name": "Common", "color": "#ffffff"}],
		"tabs": [{"id": "equipment", "name": "Gear"}, {"id": "consumable", "name": "Potions"}, {"id": "material", "name": "Materials"}],
		"items": [],
		"starter": {"gold": -3},
	})
	var bad_starter: int = ItemDB.errors.size()
	ItemDB._reset()
	ItemDB.ensure_loaded()
	ShopDB._reset()
	ShopDB.ensure_loaded()
	_check(bad_starter == 1 and ItemDB.errors.is_empty() and ShopDB.errors.is_empty() and ItemDB.item("potion_hp_small").price == 20,
		"GOLD VALIDATION: a starter gold that is not a non-negative whole number is reported; the real items and shops load again")

# ---------------------------------------------------------------- 地上的金币
## 怪物死了掉金币(按掉落表和等级, 精英 / Boss / 难度乘倍率); 走过去自动捡(不用按 X); 没落地 / 死了 / 钱包满了不捡;
## 和物品不压着; 换房间收走再放回; 结算画面的金币一行
func _test_gold_ground() -> void:
	var main := await _spawn_main()
	var game := _game(main)
	var player := _player(main)
	var inv := player.inventory
	var world: Node2D = _room(main).world
	var arena: Arena = _room(main).arena
	_check(inv.gold == 150 and game.run != null and game.run.gold == 0, "GOLD: the character starts with the starter kit's gold; a run's gold count starts at 0")
	var picked: Array = []
	player.gold_picked.connect(func(amount: int, at: Vector2) -> void: picked.append([amount, at]))
	var g0: int = inv.gold
	var spot := _at(main, Vector2(600, 464))
	var pile := GroundGold.place(world, arena, spot, 25)
	player.global_position = _at(main, Vector2(300, 464))
	await _step(2)
	var as_drop: GroundDrop = pile   # 按基类看它: 地上的金币不是物品(_ground 不收它)
	_check(is_instance_valid(pile) and pile.settled and pile.amount == 25 and not (as_drop is GroundItem) and player.nearest_gold() == null and inv.gold == g0,
		"GOLD: a pile of gold lies on the ground (it is not an item); from far away it is not picked up")
	player.global_position = spot + Vector2(30.0, 0.0)
	await _step(2)
	_check(not is_instance_valid(pile) and inv.gold == g0 + 25 and picked == [[25, spot]] and _floating(main, "+25 G") and game.run.gold == 25,
		"GOLD: walking up to it picks it up without pressing anything; '+25 G' floats where it lay; the run counts it")
	# 没落稳不捡
	player.global_position = _at(main, Vector2(300, 464))
	await _step(2)
	var bounced := GroundGold.scatter(world, arena, _at(main, Vector2(640, 464)), 9, RandomNumberGenerator.new())
	player.global_position = bounced.landing_point()
	await _step(2)
	var still_bouncing: bool = is_instance_valid(bounced) and not bounced.settled and inv.gold == g0 + 25
	await _step(45)
	_check(still_bouncing and not is_instance_valid(bounced) and inv.gold == g0 + 34 and picked.back()[0] == 9, "GOLD: a pile still bouncing cannot be picked up; once it has settled it is")
	# 死了不捡
	var dead_pile := GroundGold.place(world, arena, player.global_position, 5)
	player.die()
	await _step(3)
	var dead_keeps: bool = is_instance_valid(dead_pile) and inv.gold == g0 + 34
	player.reset(player.global_position)
	await _step(2)
	_check(dead_keeps and not is_instance_valid(dead_pile) and inv.gold == g0 + 39, "GOLD: a dead character picks nothing up; back on their feet it is collected")
	# 钱包满了捡不动; 差多少捡多少, 剩下的留在地上
	inv.gold = ShopDB.gold_max()
	var at_cap := GroundGold.place(world, arena, player.global_position, 7)
	await _step(2)
	var capped: bool = is_instance_valid(at_cap) and at_cap.amount == 7 and inv.gold == ShopDB.gold_max()
	inv.gold = ShopDB.gold_max() - 3
	await _step(2)
	_check(capped and is_instance_valid(at_cap) and at_cap.amount == 4 and inv.gold == ShopDB.gold_max() and picked.back()[0] == 3,
		"GOLD: at the cap nothing is taken; 3 short of it, 3 are taken and the rest stays on the ground")
	at_cap.take(4)
	inv.gold = g0 + 39
	_check(game.run.gold == 42 and picked.size() == 4, "GOLD: the run counts exactly the gold picked up  [%d]" % game.run.gold)
	# 和物品不压着(共用一套落点规则); 物品照旧要按 X, 金币不用
	# (人物先站远: 这两堆金币落点是随机的, 人物还站在上一堆的落点上, 新的一堆偶尔正好落在脚边被捡走——这个断言和下面的金币数就错了)
	player.global_position = _at(main, Vector2(200, 464))
	var goods := GroundItem.place(world, arena, _at(main, Vector2(900, 464)), ItemStack.new(ItemDB.item("slime_jelly")))
	var beside := GroundGold.scatter(world, arena, _at(main, Vector2(880, 464)), 5, RandomNumberGenerator.new())
	await _step(45)
	_check(is_instance_valid(beside) and beside.landing_point().distance_to(goods.global_position) >= GroundDrop.MIN_GAP and is_instance_valid(goods)
		and not _ground(world).is_empty() and _piles(world).size() == 1, "GOLD: gold and items share one rule for landing spots, so they do not land on each other")

	# 怪物死了掉金币
	for node in world.get_children():
		if node is GroundGold or node is GroundItem:
			node.queue_free()
	player.global_position = _at(main, Vector2(200, 464))
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 0.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"gold": {"chance": 1.0, "amount": [8, 8], "per_level": 0, "elite": 4.0, "boss": 12.0},
		"monsters": [{"id": "slime", "gold": {"chance": 0.0}}, {"id": "ogre"}, {"id": "ogre_boss"}],
	})
	DropDB._loaded = true
	await _step(2)
	var slime := _spawn_monster(main, "slime", Vector2(500, 300))
	var ogre := _spawn_monster(main, "ogre", Vector2(620, 300))
	var elite := _spawn_monster(main, "ogre", Vector2(740, 300))
	elite.rank = Monster.Rank.ELITE
	var boss := _spawn_monster(main, "ogre_boss", Vector2(860, 300))
	boss.rank = Monster.Rank.BOSS
	var hard := GameData.DifficultyDef.new()
	hard.gold = 2.0
	hard.drops = 1.0
	hard.exp = 1.0
	boss.difficulty = hard
	slime.die()
	ogre.die()
	elite.die()
	boss.die()
	await _step(2)
	var amounts: Array = []
	for p in _piles(world):
		amounts.append(p.amount)
	amounts.sort()
	_check(amounts == [8, 32, 192] and slime.is_dead() and game.run.gold == 42,
		"GOLD: a dying monster drops gold by its table and level; an elite x4, a boss x12, times the difficulty's gold multiplier; a table with chance 0 drops none  %s" % str(amounts))
	DropDB._reset()
	DropDB.ensure_loaded()

	# 结算画面的金币一行(这里直接把这一份记录交给结算画面; 通关时怎么交给它在 _test_clear_screen 里)
	var run: RunLog = game.run
	var clear_ui: ClearUI = main.get_node("ClearUI")
	clear_ui.show_results(run)
	await _step(1)
	var gold_line: String = clear_ui.rows()["Gold"]
	run.add_gold(0)
	run.add_gold(8)
	var gold_line2: String = clear_ui.rows()["Gold"]
	clear_ui.hide_results()
	_check(gold_line == "+42 G" and gold_line2 == "+50 G" and not clear_ui.is_open(),
		"GOLD: the results window has a Gold line with what was picked up during the run, and it keeps counting after the clear  [%s -> %s]" % [gold_line, gold_line2])

	# 换房间: 没捡的金币留在原来的房间, 回来还在原来的位置; 重新开始就清掉
	var d := _dungeon(main)
	d.build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	var lying := GroundGold.place(d.room.world, d.room.arena, spot, 21)
	player.global_position = spot + Vector2(-400.0, 0.0)
	_check(game.run != run and game.run.gold == 0 and _piles(d.room.world).size() == 1, "GOLD: a new run starts its gold count at 0")
	var went: bool = await _walk_into_door(main, DungeonLayout.Dir.LEFT, Vector2(130, 484))
	_pacify(main)
	await _step(30)
	_check(went and d.cell == Vector2i(-1, 0) and _piles(d.room.world).is_empty() and game.run.gold == 0, "GOLD: gold stays behind in the room you left")
	_kill_all(main)
	await _step(5)
	went = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(1216.0 - 120.0, 464))
	_pacify(main)
	await _step(30)
	var back := _piles(d.room.world)
	_check(went and d.cell == START and back.size() == 1 and back[0].amount == 21 and back[0].settled and back[0].global_position.distance_to(spot) <= 0.01,
		"GOLD: coming back on foot, the pile is still lying where it was")
	GroundGold.place(d.room.world, d.room.arena, spot, 3)
	d.build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	_check(d._leftovers.is_empty() and _piles(d.room.world).is_empty() and game.run.gold == 0, "GOLD: starting the dungeon over clears the gold that was lying around")
	await _step(105)   # 等 Game 的复活计时器到点(上面死过一次), 免得它等一会儿去碰已经释放的玩家
	await _drop(main)

# ---------------------------------------------------------------- 商店窗口
## 在店员旁边按 X 开商店(脚边有东西先捡); 不锁人物; 走出范围 / Esc / 开大地图 / 换地点时关; 地牢里没有;
## 买(左键 1 个, Shift + 左键 10 个; 钱不够 / 物品栏满); 卖(整堆, 稀有先确认, 定价 0 的不列); 回购;
## 从物品栏拖进来卖; 停在一行上的提示框; 换语言
func _test_shop_ui() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var inv := player.inventory
	var shop_ui: ShopUI = main.get_node("ShopUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var hud: CanvasLayer = main.get_node("HUD")
	var requested: Array = []
	var closes := [0]
	var quest_ui: QuestUI = main.get_node("QuestUI")
	game.shop_requested.connect(func(id: String) -> void: requested.append(id))
	game.shop_closed.connect(func() -> void: closes[0] += 1)
	var town := game.place as PlaceMap
	_check(game.shop == null and not shop_ui.is_open() and game.can_open_shop() and player.nearest_npc() == null, "SHOP: in town no shop is open at first")
	# 广场上的卫兵不是店员: 站到它旁边按 X 什么都不发生
	var guard := _npc_of(town.current, "Guard")
	player.global_position = guard.global_position + Vector2(40.0, 30.0)
	await _step(2)
	var near_guard: bool = player.nearest_npc() == null and not guard.highlighted
	await _press("pick_up")
	_check(near_guard and not shop_ui.is_open() and requested.is_empty(), "SHOP: a guard is not a shopkeeper - X next to them does nothing")

	# 南街的商人开杂货铺
	var south := town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(2)
	var merchant := _npc_of(south, "Merchant")
	player.global_position = merchant.global_position + Vector2(-300.0, 0.0)
	await _step(2)
	var far_ok: bool = player.nearest_npc() == null and not merchant.highlighted
	player.global_position = merchant.global_position + Vector2(Prop.TALK_RANGE.x + 1.0, 0.0)
	await _step(2)
	var edge_ok: bool = player.nearest_npc() == null
	player.global_position = merchant.global_position + Vector2(Prop.TALK_RANGE.x, Prop.TALK_RANGE.y)
	await _step(2)
	_check(merchant.is_keeper() and merchant.shop == "general_store" and far_ok and edge_ok and player.nearest_npc() == merchant and merchant.highlighted,
		"SHOP: the merchant of South Street is a shopkeeper; within arm's reach (exactly on the edge counts) they are marked with the X key badge, further away not")
	# 脚边有东西时 X 先捡东西
	var jelly0: int = inv.count_of("slime_jelly")
	GroundItem.place(south.world, south.arena, player.global_position + Vector2(20.0, 0.0), ItemStack.new(ItemDB.item("slime_jelly")))
	await _press("pick_up")
	_check(inv.count_of("slime_jelly") == jelly0 + 1 and not shop_ui.is_open() and requested.is_empty(), "SHOP: with something to pick up at their feet, X picks it up first and leaves the shop closed")
	await _press("pick_up")
	await _step(2)
	# 新人物来了商人有任务给(头顶金色的 !): X 开的是说话的面板, 不是商店; 面板上的 Shop 开它的杂货铺
	var talked: bool = merchant.quest_mark == QuestLog.Mark.AVAILABLE and quest_ui.talk_open() and quest_ui.npc() == merchant and game.dialog_npc == merchant \
		and game.shop == null and not shop_ui.is_open() and requested.is_empty() and not player.input_locked
	quest_ui.talk_shop_button().pressed.emit()
	await _step(2)
	_check(talked and not quest_ui.talk_open() and game.dialog_npc == null and requested == ["general_store"] and game.shop != null and game.shop.id == "general_store" and shop_ui.is_open()
		and shop_ui.title_text() == "General Store" and shop_ui.gold_text() == "150 G" and shop_ui.tab() == ShopUI.Tab.BUY and not player.input_locked,
		"SHOP: X next to a shopkeeper who also has a quest to give opens the talk panel (the shop stays closed, the player is not locked); its Shop button opens their shop: the window names the shop and shows the character's gold")
	# 这一段后面只考商店: 把任务都算完成过, 商人没有任务上的事了, X 直接开商店(有任务的时候先开说话的面板, 见 _test_quests_ui)
	for q in QuestDB.quests():
		player.quests.done[q.id] = 1
	var tabs_ok: bool = shop_ui.tab_button(0).text == "Buy" and shop_ui.tab_button(1).text == "Sell" and shop_ui.tab_button(2).text == "Buy back" and shop_ui.tab_button(3).text == "Repair" \
		and shop_ui.tab_button(4) == null and shop_ui.tab_button(0).button_pressed and not shop_ui.tab_button(1).button_pressed
	_check(tabs_ok and shop_ui.row_count() == 13 and shop_ui.row(0).def.id == "potion_hp_small" and shop_ui.row(0).price == 20 and shop_ui.row(0).name_text() == "Small HP Potion"
		and shop_ui.row(0).count_text() == "" and shop_ui.row(0).price_text() == "20 G" and shop_ui.row(1).def.id == "potion_hp_large" and shop_ui.row(1).price == 90
		and shop_ui.row(2).def.id == "bag_ticket" and shop_ui.row(2).price_text() == "300 G" and shop_ui.row(2).count_text() == ""
		and shop_ui.row(5).def.id == "potion_cure" and shop_ui.row(5).price == 60 and shop_ui.row(12).def.id == "book_rising" and shop_ui.row(13) == null
		and shop_ui.hint_text() == "Click: buy 1      Shift + click: buy 10" and shop_ui.status_text() == "",
		"SHOP: the general store's pages - Buy, Sell, Buy back and Repair - starting on Buy, which lists all 13 goods (six rows at a time) with their name and price and says how to buy")
	# 不锁人物: 开着也能走; 走出店员的范围自动关(往左走: 往右一出门店的 SHOP_RANGE 就出了开放右边缘的触发线, 会换街区)
	var x0: float = player.global_position.x
	Input.action_press("move_left")
	await _step(10)
	Input.action_release("move_left")
	await _step(2)
	var walked: bool = player.global_position.x < x0 - 20.0 and shop_ui.is_open() and game.shop != null
	player.global_position = merchant.global_position + Vector2(-Game.SHOP_RANGE.x - 11.0, 0.0)
	await _step(2)
	_check(walked and game.shop == null and not shop_ui.is_open() and closes[0] == 1 and not merchant.highlighted,
		"SHOP: the window stays open while the player walks about, and closes by itself once they leave the shopkeeper's range")
	# 再开; 开着的时候再按 X 不动; Esc 关
	player.global_position = merchant.global_position + Vector2(60.0, 40.0)
	await _step(2)
	await _press("pick_up")
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(1)
	var on_sell: bool = shop_ui.is_open() and shop_ui.tab() == ShopUI.Tab.SELL
	await _press("pick_up")
	_check(on_sell and shop_ui.tab() == ShopUI.Tab.SELL and requested.size() == 2, "SHOP: pressing X while the shop is open changes nothing (the page stays)")
	await _press("ui_cancel")
	_check(game.shop == null and not shop_ui.is_open() and closes[0] == 2, "SHOP: Esc closes the shop")
	# Esc 一次只关一个窗口: 商店排在物品栏前面
	await _press("pick_up")
	await _press("toggle_inventory")
	var both: bool = shop_ui.is_open() and items.is_open()
	await _press("ui_cancel")
	var shop_first: bool = not shop_ui.is_open() and items.is_open()
	await _press("ui_cancel")
	_check(both and shop_first and not items.is_open(), "SHOP: the inventory can be open at the same time; Esc closes the shop first, the inventory only on the next press")
	# 开大地图 / 锁着输入 / 换地点 / 地牢里
	await _press("pick_up")
	await _press("toggle_world_map")
	await _step(2)
	var map_open: bool = game.world_map_open and game.shop == null and not shop_ui.is_open()
	await _press("toggle_world_map")
	await _step(2)
	_check(map_open and not game.world_map_open and not shop_ui.is_open(), "SHOP: opening the world map closes the shop; closing the map does not bring it back")
	var refused: bool = not game.open_shop("no_such") and game.shop == null
	player.input_locked = true
	refused = refused and not game.open_shop("general_store") and not game.can_open_shop()
	player.input_locked = false
	_check(refused, "SHOP: a shop the config does not know cannot be opened; nor can any while the player's input is locked")
	await _press("pick_up")
	await game.enter_town()
	await _settle(main)
	_check(game.shop == null and not shop_ui.is_open(), "SHOP: changing place closes the shop")
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _step(2)
	var dungeon_help := _help_texts(hud)
	# 地牢里没有商人的时候(这个地牢没配事件)没人开得了商店: 附近没有 NPC 也没有事件, 不说是谁开的就不开(地牢里的商店只有奇遇房里的商人能开, 见 _test_events_rules)
	_check(game.can_open_shop() and not game.open_shop("general_store") and game.shop == null and not shop_ui.is_open() and player.nearest_npc() == null and player.nearest_event() == null,
		"SHOP: a dungeon without a merchant has nobody to open a shop: nothing to talk to is in reach, and open_shop without a keeper opens nothing")
	await game.enter_town()
	await _settle(main)

	# --- 买
	town = game.place as PlaceMap
	south = town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(2)
	merchant = _npc_of(south, "Merchant")
	player.global_position = merchant.global_position + Vector2(60.0, 40.0)
	await _step(2)
	_check(game.open_shop("general_store") and shop_ui.is_open() and shop_ui.tab() == ShopUI.Tab.BUY, "SHOP: opening it again starts on the Buy page")
	var click_row := func(i: int, shift := false) -> void:
		await _mouse_click(shop_ui.row(i).get_global_rect().get_center(), MOUSE_BUTTON_LEFT, shift)
		await _step(1)
	var potions: int = inv.count_of("potion_hp_small")
	await click_row.call(0)
	_check(inv.gold == 130 and inv.count_of("potion_hp_small") == potions + 1 and shop_ui.status_text() == "Bought  -20 G" and shop_ui.gold_text() == "130 G",
		"BUY: clicking a good buys one - the gold goes down, the item goes into the bag, the window shows both")
	await click_row.call(1, true)
	_check(inv.gold == 130 and inv.count_of("potion_hp_large") == 0 and shop_ui.status_text() == "Not enough gold" and not shop_ui.row(1).too_dear and not shop_ui.row(0).too_dear,
		"BUY: ten large potions cost more than the character carries - nothing is sold and the window says the gold is not enough")
	inv.spend_gold(inv.gold - 15)
	await _step(1)
	var dear: bool = shop_ui.row(0).too_dear and shop_ui.row(1).too_dear
	inv.add_gold(4985)
	await _step(1)
	await click_row.call(1, true)
	_check(dear and not shop_ui.row(0).too_dear and inv.gold == 4100 and inv.count_of("potion_hp_large") == 10 and shop_ui.status_text() == "Bought  -900 G",
		"BUY: goods the character cannot afford are marked; Shift + click buys ten at once")
	# 物品栏放不下: 一个都不卖
	var potion := ItemDB.item("potion_hp_small")
	var stack_max := potion.max_stack
	potion.max_stack = 1
	while inv.add(potion, 1) == 0:
		pass   # 把消耗品页的空格都占上(每格 1 个)
	var full: int = inv.count_of("potion_hp_small")
	var gold_before: int = inv.gold
	await click_row.call(0)
	potion.max_stack = stack_max
	_check(inv.gold == gold_before and inv.count_of("potion_hp_small") == full and shop_ui.status_text() == "Inventory full",
		"BUY: with a full bag nothing is sold, not even part of it - the window says the bag is full")
	var loose := 0   # 收拾: 散成一格一个的药水并回一格
	while true:
		var one := _ref_of(inv, "potion_hp_small")
		if one == null:
			break
		loose += inv.stack_at(one).count
		inv.take(one)
	inv.add(potion, loose)
	await _step(1)

	# --- 卖: 物品栏 + 快捷栏里的东西(穿在身上的不列), 整堆的卖价
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(1)
	var sellable: Array = []
	for tab in inv.bag:
		for s: ItemStack in inv.bag[tab]:
			if s != null and ShopDB.sell_price(s.def) > 0:
				sellable.append(s.def.id)
	for s in inv.quick:
		if s != null and ShopDB.sell_price(s.def) > 0:
			sellable.append(s.def.id)
	var listed: Array = []
	for i in shop_ui.row_count():
		listed.append(shop_ui.row(i).def.id)
	var ji := listed.find("slime_jelly")
	_check(shop_ui.tab() == ShopUI.Tab.SELL and listed == sellable and not listed.has("training_sword") and not listed.has("leather_coat") and ji >= 0
		and shop_ui.row(ji).count == 4 and shop_ui.row(ji).price == 4 and shop_ui.row(ji).count_text() == "x4" and shop_ui.row(ji).price_text() == "4 G"
		and shop_ui.hint_text() == "Click: sell the whole stack      rare or better asks first",
		"SELL: the Sell page lists the bag and the quick bar (worn gear is not), each line a whole stack with what it sells for")
	# 货单比窗口长: 鼠标放在货单上滚滚轮, 露在外面看不见的那一行滚进来
	var list := shop_ui._scroll.get_global_rect()
	var off_view: bool = not list.intersects(shop_ui.row(ji).get_global_rect())
	var notches := 0
	while notches < 12 and not list.encloses(shop_ui.row(ji).get_global_rect()):
		notches += 1
		await _mouse_wheel(list.position + Vector2(list.size.x * 0.5, list.size.y * 0.5))
	_check(off_view and notches > 0 and notches < 12 and list.encloses(shop_ui.row(ji).get_global_rect()) and shop_ui.row(0).get_global_rect().position.y < list.position.y,
		"SHOP: a list longer than the window scrolls with the mouse wheel - the row out of view comes into view")
	await _mouse_move(shop_ui.row(ji).get_global_rect().get_center())
	var tip_ok: bool = items._tooltip.visible and items._tt_name.text == "Slime Jelly" and items._tt_price.text == "Sell price  1 G each  (4 G for all)" \
		and items._tt_hint.text == "Click: sell the whole stack      rare or better asks first"
	await _mouse_move(Vector2(640.0, 80.0))
	_check(tip_ok and not items._tooltip.visible, "SHOP: hovering a line shows the item's tooltip with its price here and how to act; moving off hides it")
	var gold0: int = inv.gold
	await click_row.call(ji)
	_check(inv.gold == gold0 + 4 and inv.count_of("slime_jelly") == 0 and shop_ui.status_text() == "Sold  +4 G" and inv.buyback_of("general_store") == [{"id": "slime_jelly", "count": 4, "total": 4}],
		"SELL: clicking a stack sells all of it for sell price x count, and the shop remembers it")
	# 稀有及以上: 先确认
	listed.clear()
	for i in shop_ui.row_count():
		listed.append(shop_ui.row(i).def.id)
	var bi := listed.find("swift_boots")
	var boots: int = inv.count_of("swift_boots")
	gold0 = inv.gold
	while shop_ui.row(bi).get_global_rect().position.y < shop_ui._scroll.get_global_rect().position.y:
		await _mouse_wheel(shop_ui._scroll.get_global_rect().get_center(), false)   # 滚回顶上
	await click_row.call(bi)
	var asked: bool = shop_ui.confirm_open() and shop_ui.confirm_name_text() == "Swift Boots" \
		and shop_ui.confirm_hint_text() == "You get 130 G for it. You can buy it back at this shop." and inv.count_of("swift_boots") == boots and inv.gold == gold0
	await click_row.call(0)
	var blocked: bool = inv.gold == gold0 and shop_ui.confirm_open()
	await _press("ui_cancel")
	_check(asked and blocked and not shop_ui.confirm_open() and shop_ui.is_open() and inv.count_of("swift_boots") == boots,
		"SELL: something rare or better asks first - nothing moves until confirmed; while it asks the list behind does not react; Esc keeps the item and the shop open")
	await click_row.call(bi)
	await _mouse_click(shop_ui.confirm_cancel().get_global_rect().get_center())
	_check(not shop_ui.confirm_open() and inv.count_of("swift_boots") == boots and inv.gold == gold0, "SELL: Cancel keeps the item")
	await click_row.call(bi)
	await _mouse_click(shop_ui.confirm_yes().get_global_rect().get_center())
	await _step(1)
	_check(not shop_ui.confirm_open() and inv.count_of("swift_boots") == 0 and inv.gold == gold0 + 130 and shop_ui.status_text() == "Sold  +130 G"
		and inv.buyback_of("general_store")[0]["id"] == "swift_boots", "SELL: Sell does it - the item is gone, the gold is in, and it can be bought back")
	# 定价 0 的东西商店不收: 卖的那一页不列它, 物品栏的提示框里写明
	var medal := ItemDB.item("novice_medal")
	var price := medal.price
	medal.price = 0
	shop_ui._refresh()
	var gone := true
	for i in shop_ui.row_count():
		gone = gone and shop_ui.row(i).def.id != "novice_medal"
	await _press("toggle_inventory")
	await _mouse_move(items.slot_view(_ref_of(inv, "novice_medal")).get_global_rect().get_center())
	var noted: bool = items._tt_price.text == "Not bought by shops"
	medal.price = price
	shop_ui._refresh()
	_check(gone and noted, "SELL: something with no price is not listed, and its tooltip in the inventory says shops do not buy it")

	# --- 回购: 最后卖的在前, 按卖价整条买回
	await _press("toggle_inventory")
	await _mouse_click(shop_ui.tab_button(2).get_global_rect().get_center())
	await _step(1)
	_check(shop_ui.tab() == ShopUI.Tab.BUYBACK and shop_ui.row_count() == 2 and shop_ui.row(0).def.id == "swift_boots" and shop_ui.row(0).price == 130 and shop_ui.row(0).price_text() == "130 G"
		and shop_ui.row(1).def.id == "slime_jelly" and shop_ui.row(1).count == 4 and shop_ui.row(1).price_text() == "4 G" and shop_ui.hint_text() == "Click: buy it back",
		"BUY BACK: the Buy back page lists what was sold here, newest first, at the price it sold for")
	gold0 = inv.gold
	await click_row.call(1)
	_check(inv.gold == gold0 - 4 and inv.count_of("slime_jelly") == 4 and shop_ui.row_count() == 1 and shop_ui.row(0).def.id == "swift_boots" and shop_ui.status_text() == "Bought back  -4 G",
		"BUY BACK: clicking a line brings the sold stack back for what it sold")
	inv.spend_gold(inv.gold)
	await _step(1)
	await click_row.call(0)
	_check(inv.gold == 0 and inv.count_of("swift_boots") == 0 and shop_ui.row_count() == 1 and shop_ui.status_text() == "Not enough gold",
		"BUY BACK: without the gold it stays in the list")

	# 换一家: 西巷的铁匠开铁匠铺, 卖的是铁匠的货。离南街的商人远了, 那家商店已经关了
	game.close_shop()
	var west := town.place_at(Vector2i(-1, 0))
	town.jump_to(west.cell)
	await _step(2)
	var smith := _npc_of(west, "Blacksmith")
	player.global_position = smith.global_position + Vector2(70.0, 50.0)
	await _step(2)
	_check(smith.is_keeper() and game.open_shop("forge") and shop_ui.title_text() == "Forge" and shop_ui.row_count() == 13 and shop_ui.row(0).def.id == "training_sword"
		and shop_ui.row(9).def.id == "amp_book" and shop_ui.row(10).def.id == "constellation_chain"
		and shop_ui.row(11).def.id == "riposte_chain" and shop_ui.row(12).def.id == "tremor_chain",
		"SHOP: the blacksmith of West Lane keeps the forge, which sells gear, two protection tickets, the amplify book and all three pendants")
	await _step(2)
	_check(shop_ui.is_open() and game.shop != null and game.shop.id == "forge", "SHOP: it stays open next to its own shopkeeper")
	await _mouse_click(shop_ui.tab_button(2).get_global_rect().get_center())
	await _step(1)
	var nothing_sold: bool = shop_ui.empty_text() == "Nothing sold yet" and shop_ui.row_count() == 0
	var held: Array[ItemStack] = []
	for tab in inv.bag:
		for i in inv.bag[tab].size():
			var taken := inv.take(Inventory.Ref.bag(tab, i))
			if taken != null:
				held.append(taken)
	for i in Inventory.QUICK_SIZE:
		var taken := inv.take(Inventory.Ref.quick(i))
		if taken != null:
			held.append(taken)
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(1)
	var nothing_to_sell: bool = shop_ui.empty_text() == "Nothing to sell" and shop_ui.row_count() == 0
	for s in held:
		inv.add(s.def, s.count)
	await _step(1)
	_check(nothing_sold and nothing_to_sell and shop_ui.row_count() > 0, "SHOP: an empty list says so - nothing sold yet on Buy back, nothing to sell on Sell - and refills when the bag changes")

	# --- 回南街的商人这里: 把物品从物品栏拖到商店窗口上松开 = 卖; 拿着物品点商店窗口不扔也不卖
	game.close_shop()
	town.jump_to(south.cell)
	await _step(2)
	player.global_position = merchant.global_position + Vector2(60.0, 40.0)
	await _step(2)
	game.open_shop("general_store")
	await _step(2)
	await _press("toggle_inventory")
	inv.add_gold(1000)
	gold0 = inv.gold
	# 窗口里货单的长短跟着那一页有几行走(底边不动、往上长), 每次拖之前按现在的窗口算"窗口里面的一个点"
	var over_at := func() -> Vector2:
		return shop_ui.window().get_global_rect().position + Vector2(240.0, 60.0)
	var over: Vector2 = over_at.call()
	var sword := _ref_of(inv, "iron_sword")
	await _mouse_drag(items.slot_view(sword).get_global_rect().get_center(), over)
	await _step(1)
	_check(items.hand() == null and _ref_of(inv, "iron_sword") == null and inv.gold == gold0 + 30 and shop_ui.status_text() == "Sold  +30 G" and shop_ui.is_open() and items.is_open(),
		"SELL: dragging an item from the inventory window onto the shop window sells it")
	# 稀有的拖进来也要先确认(先把刚卖掉的疾行之靴回购回来)
	await _mouse_click(shop_ui.tab_button(2).get_global_rect().get_center())
	await _step(1)
	var newest := 0
	for i in shop_ui.row_count():
		if shop_ui.row(i).def.id == "swift_boots":
			newest = i
	await click_row.call(newest)
	var boots_ref := _ref_of(inv, "swift_boots")
	var boots0: int = inv.count_of("swift_boots")
	gold0 = inv.gold
	over = over_at.call()   # 买回来以后回购页只剩一行, 窗口矮了一截
	await _mouse_drag(items.slot_view(boots_ref).get_global_rect().get_center(), over)
	await _step(1)
	_check(boots0 == 1 and items.hand() == null and shop_ui.confirm_open() and shop_ui.confirm_name_text() == "Swift Boots" and inv.count_of("swift_boots") == 1 and inv.gold == gold0,
		"SELL: dragging something rare onto the shop asks first, like clicking it in the list")
	await _mouse_click(shop_ui.confirm_cancel().get_global_rect().get_center())
	await _mouse_click(items.slot_view(boots_ref).get_global_rect().get_center())
	var lying: int = _ground(player.get_parent()).size()
	await _mouse_click(over)
	var kept: bool = items.hand() != null and _ground(player.get_parent()).size() == lying and inv.count_of("swift_boots") == 1
	await _mouse_click(Vector2(640.0, 80.0), MOUSE_BUTTON_RIGHT)
	_check(kept and items.hand() == null and inv.count_of("swift_boots") == 1 and _ground(player.get_parent()).size() == lying,
		"SELL: holding an item and clicking the shop window neither drops it nor sells it; a right-click elsewhere puts it back")
	await _press("toggle_inventory")
	_check(not items.is_open() and shop_ui.is_open(), "SELL: setup - the inventory window is closed, the shop still open")

	# 停在"买"的一行上: 物品的说明 + 这里的价钱和操作
	await _mouse_click(shop_ui.tab_button(0).get_global_rect().get_center())
	await _step(1)
	await _mouse_move(shop_ui.row(0).get_global_rect().get_center())
	var buy_tip: bool = items._tooltip.visible and items._tt_name.text == "Small HP Potion" and items._tt_price.text == "Price  20 G" and items._tt_hint.text == "Click: buy 1      Shift + click: buy 10" \
		and items._tt_effect.text == "Use: Restores 30% of HP MAX"
	await _mouse_move(Vector2(640.0, 80.0))
	_check(buy_tip and not items._tooltip.visible, "SHOP: hovering a good shows its tooltip - stats and all - with the shop's price and how to buy")
	var town_help := _help_texts(hud)

	# --- 换语言: 开着的商店窗口跟着换
	I18n.set_locale("zh_CN")
	await _step(2)
	var zh: bool = shop_ui.title_text() == "杂货铺" and shop_ui.tab_button(0).text == "购买" and shop_ui.tab_button(1).text == "出售" and shop_ui.tab_button(2).text == "回购" \
		and shop_ui.close_button().text == "关闭" and shop_ui.row(0).name_text() == "小HP药水" and shop_ui.row(0).price_text() == "20 G" and shop_ui.hint_text() == "左键: 买 1 个      Shift + 左键: 买 10 个"
	I18n.set_locale("en")
	await _step(2)
	_check(zh and shop_ui.title_text() == "General Store" and shop_ui.tab_button(2).text == "Buy back" and shop_ui.hint_text() == "Click: buy 1      Shift + click: buy 10",
		"SHOP: the open shop window follows a language switch, and back")
	# 说明面板: 城镇里 X 那一项写的是"说话"(和 NPC 说话: 开它的商店 / 接交它的任务); 地牢里只写拾取; 两边都多了任务的键 L
	await _press("ui_cancel")
	_check(town_help.has("I  inventory      K  skills      P  character      L  quests      X  talk      Escape  menu") and dungeon_help.has("I  inventory      K  skills      P  character      L  quests      X  pick up      Escape  menu")
		and not dungeon_help.has("I  inventory      K  skills      P  character      L  quests      X  talk      Escape  menu") and not town_help.has("X  pick up") and game.shop == null,
		"SHOP: the town's help panel names X as talking to an NPC (shops and quests); in a dungeon the line is still just 'pick up'; both name the quest key")
	var world_map: WorldMapUI = main.get_node("WorldMapUI")
	await _press("toggle_world_map")
	await _step(2)
	await _mouse_click(world_map.area_center(WorldDB.area("sylvana")))
	await _step(2)
	_check(world_map.is_open() and world_map._rewards_line.is_visible_in_tree() and world_map._rewards_line.text == "Rewards      EXP x1      drops x1      gold x1", "SHOP: the world map's rewards line includes the difficulty's gold multiplier")
	await _press("toggle_world_map")
	await _step(2)
	_check(I18n.current() == "en" and not world_map.is_open() and not shop_ui.is_open(), "SHOP: back to English with everything closed, ready for the i18n tests")
	await _drop(main)

## 写坏的职业表(_test_jobs_config 用): 每一处都有一处错
func _bad_class_table() -> Dictionary:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JobDB.PATH))
	d["slots"] = 0
	d["name"] = {"max": 0, "default": "", "extra": 1}
	d["extra"] = 1
	d["classes"] = [
		{"name": "No Id"},
		{"id": "base", "extra": 1, "desc": 5, "level": 0, "awaken": "yes", "stats": {"str": -1, "zzz": 1, "int": "x"}, "special": "nope"},
		{"id": "base", "name": "Twice"},
		{"id": "orphan", "name": "Orphan", "from": "nobody"},
		{"id": "a", "name": "A", "from": "b"},
		{"id": "b", "name": "B", "from": "a"},
		{"id": "c", "name": "C", "from": "a"},
		"junk",
	]
	return d

## 职业表 classes.json 读得对不对、写坏了报不报: 基础职业 / 下一档 / 觉醒、属性的成长、特殊能力条沿链继承、能不能转;
## 人物表里不再写特殊能力条; 技能表的 class / granted、任务表的 advance 对着职业表查
func _test_jobs_config() -> void:
	JobDB.ensure_loaded()
	CharacterDB.ensure_loaded()
	SkillDB.ensure_loaded()
	var ids := _class_ids(JobDB.classes())
	_check(JobDB.errors.is_empty() and ids == PackedStringArray(["swordsman", "blade_saint", "blade_god", "berserker", "blood_lord", "archer", "hawk_eye", "steamwright", "sorceress", "warrioress"])
		and JobDB.slots() == 8 and JobDB.name_max() == 12 and JobDB.default_name() == "PLAYER" and JobDB.has("swordsman") and not JobDB.has("nope") and JobDB.def("nope") == null,
		"JOBS CONFIG: the class table loads without errors - ten test classes in the order of the table, 8 character slots, names up to 12 characters  [%s]" % str(JobDB.errors))
	var base := JobDB.def("swordsman")
	var saint := JobDB.def("blade_saint")
	var god := JobDB.def("blade_god")
	var berserk := JobDB.def("berserker")
	_check(base != null and saint != null and god != null and berserk != null and base.display_name == "Swordsman" and base.is_base() and base.level == 1 and not base.awaken and base.from == ""
		and base.level_text() == "" and saint.from == "swordsman" and saint.level == 5 and not saint.awaken and saint.level_text() == "Lv.5" and saint.growth == {"str": 2.0, "vit": 1.0} and saint.special == null
		and god.from == "blade_saint" and god.level == 10 and god.awaken and berserk.growth == {"str": 3.0, "vit": 2.0, "hp": 8.0, "mp": 5.0, "spi": 1.0},
		"JOBS CONFIG: a class's fields - the base class (no from, Lv.1), an advanced one (from / level / stat growth per level), an awakened one (awaken)")
	_check(_class_ids(JobDB.base_classes()) == PackedStringArray(["swordsman", "archer", "steamwright", "sorceress", "warrioress"]) and JobDB.default_class() == "swordsman"
		and _class_ids(JobDB.line("blade_god")) == PackedStringArray(["swordsman", "blade_saint", "blade_god"]) and _class_ids(JobDB.next("swordsman")) == PackedStringArray(["blade_saint", "berserker"])
		and JobDB.next("blade_god").is_empty() and JobDB.line("nope").is_empty() and JobDB.stage("swordsman") == 1 and JobDB.stage("blade_saint") == 2 and JobDB.stage("blood_lord") == 3 and JobDB.stage("nope") == 0,
		"JOBS CONFIG: the base classes (the ones offered at character creation), the default one, the line of classes behind one, what comes next, the stage a class is at")
	_check(JobDB.owns("blade_god", "swordsman") and JobDB.owns("blade_god", "blade_saint") and JobDB.owns("blade_god", "blade_god") and not JobDB.owns("blade_god", "berserker") and not JobDB.owns("blade_god", "blood_lord")
		and JobDB.owns("archer", "") and JobDB.owns("nope", "") and not JobDB.owns("nope", "swordsman") and not JobDB.owns("archer", "blade_saint"),
		"JOBS CONFIG: owns - a class has every class on its own line and none from another path; an empty owner (something common) belongs to everyone")
	_check(JobDB.growth("swordsman", "str", 10) == 0 and JobDB.growth("blade_saint", "str", 1) == 0 and JobDB.growth("blade_saint", "str", 10) == 18 and JobDB.growth("blade_god", "str", 10) == 18
		and JobDB.growth("blade_god", "vit", 11) == 10 and JobDB.growth("blood_lord", "hp", 6) == 40 and JobDB.growth("blood_lord", "str", 11) == 30 and JobDB.growth("blade_saint", "atk", 30) == 0
		and JobDB.growth("hawk_eye", "int", 6) == 15 and JobDB.growth("archer", "int", 6) == 10,
		"JOBS CONFIG: stat growth is per level x (level - 1), by the character's level; the nearest class on the line that names a stat wins (Hawk Eye replaces Archer's Intelligence growth), unnamed stats grow by 0")
	_check(JobDB.special("swordsman").name == "Battle Aura" and JobDB.special("blade_god").name == "Battle Aura" and JobDB.special("berserker").name == "Blood Rage" and JobDB.special("blood_lord").name == "Blood Rage"
		and JobDB.special("blood_lord").max == 100.0 and JobDB.special("blood_lord").gain["hurt"] == 10.0 and JobDB.special("archer").name == "Steady Aim" and JobDB.special("hawk_eye").max == 60.0,
		"JOBS CONFIG: the special ability gauge belongs to a class and is inherited down the line - both blade classes share Battle Aura, both berserker classes Blood Rage, both archers Steady Aim")
	_check(JobDB.clean_name("  Ada  ") == "Ada" and JobDB.clean_name("ABCDEFGHIJKLMNOP") == "ABCDEFGHIJKL" and JobDB.clean_name("   ") == "",
		"JOBS CONFIG: a name is trimmed and cut to the table's maximum (12)")
	_check(JobDB.can_advance("swordsman", 5, "blade_saint") == "" and JobDB.can_advance("swordsman", 5, "berserker") == "" and JobDB.can_advance("swordsman", 4, "blade_saint") == "Requires Lv.5"
		and JobDB.can_advance("blade_saint", 10, "blade_god") == "" and JobDB.can_advance("blade_saint", 10, "berserker") == "Not the next step of your class" and JobDB.can_advance("blade_god", 30, "blade_saint") == "Already Blade Saint"
		and JobDB.can_advance("swordsman", 30, "blade_god") == "Not the next step of your class" and JobDB.can_advance("swordsman", 30, "nope") == "No such class" and JobDB.can_advance("swordsman", 30, "swordsman") == "Already Swordsman",
		"JOBS CONFIG: can_advance - only the next step of the current class and only from that class's level; anything else says why (already it / not your next step / no such class)")

	# --- 写坏了: 每一处都报出来; 整份不合格的 / from 接不上的不要
	_use_classes(_bad_class_table())
	var e := JobDB.errors
	var gap := _missing(e, [
		"slots 要是一个 >= 1 的整数", "name 里有不认识的字段 'extra'", "name.max 要是一个 >= 1 的整数", "name.default 要是一段不为空的文字",
		"配置文件里有不认识的字段 'extra'", "classes[0] 的 id 要是一段不为空的文字", "classes[1] 里有不认识的字段 'extra'",
		"classes[1] 'base' 的 name 要是一段不为空的文字", "的 desc 要是一段文字", "的 level 要是一个 >= 1 的整数", "的 awaken 只能是 true / false",
		"的 stats 里有不认识的键 'zzz'", "的 stats.str 要是一个 >= 0 的数", "的 stats.int 要是一个 >= 0 的数", "classes[1] 'base' 的 special 不是一个对象",
		"classes[2] 的 id 'base' 和前面的一档重了", "classes[7] 不是一个对象", "职业 'orphan' 的 from 'nobody' 不在表里", "职业 'a' 的 from 转了一圈又回到自己这一串上",
		"职业 'b' 的 from 'a' 不在表里", "职业 'c' 的 from 'a' 不在表里",
	])
	_check(e.size() == 21 and gap == "", "JOBS VALIDATION: every problem of the class table is reported (expected 21, %d reported)  %s" % [e.size(), gap])
	var kept := JobDB.def("base")
	_check(kept != null and JobDB.classes().size() == 1 and kept.growth.is_empty() and kept.special == null and kept.level == 1 and not kept.awaken and not JobDB.has("a") and not JobDB.has("orphan")
		and JobDB.default_class() == "base",
		"JOBS VALIDATION: what is unusable is dropped (a class whose from leads nowhere / in a circle, a duplicate id, junk); broken numbers fall back (Lv.1, not awakened, no growth, no gauge)")
	_use_classes({"classes": []})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "classes 里一档职业都没有"), "JOBS VALIDATION: a table without a single class is reported")
	_use_classes({"classes": [{"id": "x", "name": "X", "from": "x"}, "junk"]})
	_check(JobDB.errors.size() == 3 and _reports(JobDB.errors, "转了一圈") and _reports(JobDB.errors, "classes[1] 不是一个对象") and _reports(JobDB.errors, "职业表里没有基础职业")
		and JobDB.classes().is_empty() and JobDB.default_class() == "",
		"JOBS VALIDATION: a class that is its own predecessor is dropped; with no base class left the table says so (nothing can be created)")
	_use_classes({"classes": "x", "name": "x", "slots": "x"})
	_check(JobDB.errors.size() == 4 and _reports(JobDB.errors, "classes 要是一个数组") and _reports(JobDB.errors, "name 要是一个对象") and _reports(JobDB.errors, "slots 要是一个 >= 1 的整数"),
		"JOBS VALIDATION: a classes that is not a list, a name that is not an object and a slots that is not a number are each reported  [%d %s]" % [JobDB.errors.size(), str(JobDB.errors)])
	JobDB._reset()
	JobDB.ensure_loaded()
	_check(JobDB.errors.is_empty() and JobDB.classes().size() == 10, "JOBS VALIDATION: the real table loads again afterwards")
	# --- 不写的都是默认值(角色栏 1 个、名字最长 12 个字、默认名 PLAYER); desc / from 不是文字的报出来
	_use_classes({"classes": [{"id": "x", "name": "X", "desc": 5, "from": 7, "stats": "str"}]})
	_check(JobDB.errors.size() == 3 and _reports(JobDB.errors, "classes[0] 'x' 的 desc 要是一段文字") and _reports(JobDB.errors, "classes[0] 'x' 的 from 要是一段文字(上一档的 id): '7', 当基础职业")
		and _reports(JobDB.errors, "classes[0] 'x' 的 stats 要是一个对象 {键: 每级的量}: 'str', 当没有")
		and JobDB.slots() == 1 and JobDB.name_max() == 12 and JobDB.default_name() == "PLAYER" and _class_ids(JobDB.classes()) == PackedStringArray(["x"]) and JobDB.default_class() == "x"
		and JobDB.def("x") != null and JobDB.def("x").growth.is_empty(),
		"JOBS VALIDATION: a desc / from that is not text and stats that is not an object are reported (the class stays, as a base class without growth); slots, the name's maximum and the default name are 1 / 12 / PLAYER when the table does not say  [%s]" % str(JobDB.errors))
	JobDB._reset()
	JobDB.ensure_loaded()
	_check(JobDB.errors.is_empty() and JobDB.classes().size() == 10, "JOBS VALIDATION: the real table loads again afterwards")

	# --- 人物表里不再写特殊能力条(它是职业的东西); level_up.tp 写坏了报出来、当不给
	var cd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	cd["special"] = {"name": "Old", "max": 100}
	CharacterDB._reset()
	CharacterDB._loaded = true
	CharacterDB._parse(cd)
	_check(CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "special(特殊能力条)不写在人物表里了") and CharacterDB.tp_total(30) == 21,
		"JOBS VALIDATION: a special ability written in the character table is reported - it belongs to the class table now  [%s]" % str(CharacterDB.errors))
	cd.erase("special")
	cd["level_up"]["tp"] = {"from_level": 0, "per_level": -1, "soon": 1}
	CharacterDB._reset()
	CharacterDB._loaded = true
	CharacterDB._parse(cd)
	_check(CharacterDB.errors.size() == 3 and _reports(CharacterDB.errors, "level_up.tp 里有不认识的字段 'soon'") and _reports(CharacterDB.errors, "level_up.tp.from_level 要是一个 >= 1 的整数")
		and _reports(CharacterDB.errors, "level_up.tp.per_level 要是一个 >= 0 的整数") and CharacterDB.tp_total(30) == 0 and CharacterDB.tp_from_level() == 1,
		"JOBS VALIDATION: a broken TP rule is reported and counts as no TP (from Lv.1, 0 a level)  [%s]" % str(CharacterDB.errors))
	cd["level_up"]["tp"] = "x"
	CharacterDB._reset()
	CharacterDB._loaded = true
	CharacterDB._parse(cd)
	_check(CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "level_up.tp 要是一个对象") and CharacterDB.tp_total(30) == 0, "JOBS VALIDATION: a TP rule that is not an object is reported")
	CharacterDB._reset()
	CharacterDB.ensure_loaded()

	# --- 技能表的 class / granted: 写错了报出来; 两条路线上各一个技能可以画在同一个格子, 同一条路线上的不行
	var sd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var kept_skills: Array = []
	# 职业校验在第五行摆探针，整行腾空，并移除所有指向这行的接招。
	var vacant: Array = []
	for s: Dictionary in sd.skills:
		if int(s.pos[1]) == 4:
			vacant.append(s.id)
		else:
			kept_skills.append(s)
	for s: Dictionary in kept_skills:
		if s.has("links"):
			for id in vacant:
				s.links.erase(id)
	var hit := {"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 30}
	var icon := "res://icon.svg"
	kept_skills.append({"id": "v_bad_class", "name": "V Bad Class", "type": "attack", "icon": icon, "req_level": 5, "pos": [1, 4], "class": "nope", "hits": [hit]})
	kept_skills.append({"id": "v_no_class", "name": "V No Class", "type": "attack", "icon": icon, "req_level": 5, "pos": [2, 4], "granted": true, "hits": [hit]})
	kept_skills.append({"id": "v_yes_flag", "name": "V Yes Flag", "type": "attack", "icon": icon, "pos": [0, 4], "class": "berserker", "granted": "yes", "hits": [hit]})
	kept_skills.append({"id": "v_clash", "name": "V Clash", "type": "attack", "icon": icon, "req_level": 5, "pos": [2, 0], "hits": [hit]})
	kept_skills.append({"id": "v_line_a", "name": "V Line A", "type": "attack", "icon": icon, "pos": [3, 4], "class": "berserker", "hits": [hit]})
	kept_skills.append({"id": "v_line_b", "name": "V Line B", "type": "attack", "icon": icon, "pos": [3, 4], "class": "blood_lord", "hits": [hit]})
	sd["skills"] = kept_skills
	_use_skills(sd)
	var se := SkillDB.errors
	var skill_gap := _missing(se, [
		"技能 'v_bad_class': class 要是职业表里的 id: 'nope', 当通用技能", "技能 'v_no_class': 天生具备的技能要写 class", "技能 'v_yes_flag': granted 只能是 true / false",
		"技能 'v_clash': pos (2, 0) 和技能 'rising_slash' 挤在同一个格子里(同一个人物看得到它们两个)", "技能 'v_line_b': pos (3, 4) 和技能 'v_line_a' 挤在同一个格子里",
	])
	_check(se.size() == 5 and skill_gap == "", "SKILLS BY CLASS VALIDATION: an unknown class, granted without a class, granted that is not a flag, a cell shared with a common skill and a cell shared by two classes on one line are each reported  [%d %s] %s"
		% [se.size(), skill_gap, str(se)])
	_check(SkillDB.skill("v_bad_class").owner_class == "" and not SkillDB.skill("v_no_class").granted and not SkillDB.skill("v_yes_flag").granted and SkillDB.skill("v_yes_flag").owner_class == "berserker"
		and SkillDB.granted_skills("berserker").is_empty(),
		"SKILLS BY CLASS VALIDATION: broken values fall back (common, not granted); a class skill without granted grants nothing")
	# 一开始什么都学不了: 没有 1 级、没有前置的通用技能
	for s: Dictionary in kept_skills:
		if ["basic_mastery", "swift_step", "war_cry", "iron_body"].has(str(s["id"])):
			s.erase("starter_for")
			s["class"] = "berserker"
	_use_skills(sd)
	_check(SkillDB.errors.size() == 6 and _reports(SkillDB.errors, "至少要有一个通用的(不写 class)、req_level 1、没有前置的技能"),
		"SKILLS BY CLASS VALIDATION: the tree needs a common skill a brand-new character can learn (reported next to the five above)  %s" % str(SkillDB.errors))
	SkillDB._reset()
	SkillDB.ensure_loaded()

	# --- 真表: 谁看得到哪些技能、天生具备的是哪几个
	_check(SkillDB.errors.is_empty() and SkillDB.skills_for("swordsman").size() == 19 and SkillDB.skills_for("blade_saint").size() == 20 and SkillDB.skills_for("blade_god").size() == 21
		and SkillDB.skills_for("berserker").size() == 20 and SkillDB.skills_for("blood_lord").size() == 21 and SkillDB.skills_for("archer").size() == 22
		and _shown("swordsman", ["rising_slash", true, "saint_edge", false, "rage_swing", false, "god_blade", false, "blood_storm", false]) and _shown("blade_saint", ["saint_edge", true, "rage_swing", false, "god_blade", false])
		and _shown("blade_god", ["saint_edge", true, "god_blade", true, "rage_swing", false]) and _shown("blood_lord", ["rage_swing", true, "blood_storm", true, "saint_edge", false]) and _shown("archer", ["saint_edge", false]),
		"SKILLS BY CLASS: a character sees the common skills plus those of the classes on his own line - never a skill of the other path")
	_check(PackedStringArray(SkillDB.granted_skills("blade_god")) == PackedStringArray(["god_blade"]) and PackedStringArray(SkillDB.granted_skills("blood_lord")) == PackedStringArray(["blood_storm"])
		and SkillDB.granted_skills("blade_saint").is_empty()
		and SkillDB.granted_skills("swordsman").is_empty() and SkillDB.skill("saint_edge").open_to("blade_saint") and not SkillDB.skill("saint_edge").open_to("berserker") and not SkillDB.skill("rising_slash").open_to("archer"),
		"SKILLS BY CLASS: granted skills belong to the awakened classes; open_to follows the line")

	# --- 任务表的 advance: 写错了当没有; 转职的任务不能是主线、等级不能比那一档职业低
	var qd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(QuestDB.PATH))
	for q: Dictionary in qd["quests"]:
		match str(q["id"]):
			"path_of_the_blade":
				q["advance"] = "nope"
			"path_of_fury":
				q["advance"] = 5
			"awakening_blade":
				q["kind"] = "main"
			"awakening_blood":
				q["level"] = 3
	QuestDB.quiet = true
	QuestDB._reset()
	QuestDB._loaded = true
	QuestDB._parse(qd)
	var qe := QuestDB.errors
	_check(qe.size() == 4 and _missing(qe, [
			"任务 'path_of_the_blade' 的 advance 要是职业表里的 id(交了这个任务转成哪一档): 'nope', 当没有", "任务 'path_of_fury' 的 advance 要是一段文字(职业的 id): '5', 当没有",
			"任务 'awakening_blade' 是转职 / 觉醒的任务(advance), 不能是主线(完成过去的任务会替人转职): 先按支线算", "任务 'awakening_blood' 转成 'blood_lord'(要 Lv.10), 可任务的 level 是 3: 先按 Lv.10 算"]) == ""
		and QuestDB.quest("path_of_the_blade").advance == "" and QuestDB.quest("path_of_fury").advance == "" and QuestDB.quest("awakening_blade").kind == QuestDef.Kind.SIDE
		and QuestDB.quest("awakening_blade").advance == "blade_god" and QuestDB.quest("awakening_blood").level == 10 and QuestDB.quest("awakening_blood").advance == "blood_lord",
		"ADVANCE VALIDATION: an advancement quest with an unknown / non-text class loses it, one written as a main quest becomes a side quest, one below its class's level is raised to it  [%d] %s" % [qe.size(), str(qe)])
	QuestDB._reset()
	QuestDB.quiet = false
	QuestDB.ensure_loaded()
	_check(QuestDB.errors.is_empty() and QuestDB.quest("path_of_the_blade").advance == "blade_saint" and QuestDB.quest("slime_hunt").advance == "" and QuestDB.quest("tower_pass").advance == "",
		"ADVANCE VALIDATION: the real table loads again afterwards")

# ---------------------------------------------------------------- 职业: 规则
## 新人物的名字 / 职业、选基础职业; 转职 / 觉醒(Player.advance_to): 等级 / 下一档 / 已经转过了的拦住, 成了换职业、属性按新职业的成长重来、
## 特殊能力条换一条并清零、天生具备的技能学到 1 级; 技能表里写了 class 的技能只有那条路线上的人学得了
func _test_jobs_rules() -> void:
	var main := await _spawn()
	var player := _player(main)
	var book := player.skills
	_check(player.player_name == "PLAYER" and player.class_id == "swordsman" and book.class_id == "swordsman" and player.class_def() == JobDB.def("swordsman") and player.class_title() == "Swordsman"
		and player.has_special() and player.max_special == 100.0 and player.special_gauge().name == "Battle Aura",
		"JOBS: a character that was given no name or class starts with the default name and the first base class, with that class's gauge")
	var str6: int = CharacterDB.base_stat("str", 6)
	var int6: int = CharacterDB.base_stat("int", 6)
	player.level = 6
	_check(player.strength == str6 and player.intelligence == int6, "JOBS: the swordsman's growth is not configured - his stats are the character table's")
	_check(not player.set_base_class("blade_saint") and not player.set_base_class("nope") and not player.set_base_class("hawk_eye") and player.class_id == "swordsman",
		"JOBS: only a base class can be chosen as the base class")
	player.gain_special(50.0)
	_check(player.set_base_class("archer") and player.class_id == "archer" and book.class_id == "archer" and player.special == 0.0 and player.max_special == 60.0 and player.special_gauge().name == "Steady Aim"
		and player.strength == str6 and player.intelligence == int6 + 10,
		"JOBS: choosing another base class swaps the gauge (emptied) and the growth - the archer gains 2 Intelligence a level (10 at Lv.6)")
	_check(player.set_base_class("swordsman") and player.class_id == "swordsman" and player.strength == str6 and player.intelligence == int6 and player.max_special == 100.0, "JOBS: ...and choosing the first one again swaps back")

	# --- 转职 / 觉醒: 转不了的返回原因、什么都不改
	player.level = 4
	var heard: Array = []
	player.class_changed.connect(func(id: String, woke: bool) -> void: heard.append([id, woke]))
	_check(player.advance_to("blade_saint") == "Requires Lv.5" and player.advance_to("blade_god") == "Not the next step of your class" and player.advance_to("nope") == "No such class"
		and player.advance_to("swordsman") == "Already Swordsman" and player.advance_to("archer") == "Not the next step of your class" and heard.is_empty() and player.class_id == "swordsman" and book.class_id == "swordsman",
		"ADVANCE: too low a level, not the next step, no such class, already there - nothing changes and the reason says which")
	_check(book.why_not_learn("saint_edge", 4) == "Requires Blade Saint" and book.why_not_learn("rage_swing", 30) == "Requires Berserker" and book.why_not_learn("god_blade", 30) == "Requires Blade God"
		and not book.learn("saint_edge", 30) and book.rank("saint_edge") == 0,
		"ADVANCE: a class skill cannot be learned by a character whose line does not hold that class - whatever his level")

	# --- 转职成了
	player.level = 5
	player.gain_special(40.0)
	var str5: int = player.strength
	var vit5: int = player.vitality
	var hp5: int = player.max_hp
	var sp5: int = book.sp_left()
	_check(player.advance_to("blade_saint") == "" and player.class_id == "blade_saint" and book.class_id == "blade_saint" and heard == [["blade_saint", false]] and player.class_title() == "Blade Saint"
		and player.special == 0.0 and player.strength == str5 + 8 and player.vitality == vit5 + 4 and player.max_hp > hp5 and player.special_gauge().name == "Battle Aura" and book.sp_left() == sp5,
		"ADVANCE: turning into the blade saint at Lv.5 changes the class everywhere, empties the gauge, adds the growth for every level lived so far (+8 Strength, +4 Vitality), costs no SP")
	_check(book.why_not_learn("saint_edge", 5) == "" and book.learn("saint_edge", 5) and book.rank("saint_edge") == 1 and book.sp_left() == sp5 - 20 and not player.set_base_class("archer") and player.class_id == "blade_saint",
		"ADVANCE: the class skill can be learned now (20 SP); a character that has advanced can no longer choose a base class")

	# --- 觉醒: 天生具备的技能
	player.level = 10
	_check(player.advance_to("blade_god") == "" and player.class_id == "blade_god" and heard[heard.size() - 1] == ["blade_god", true] and book.rank("god_blade") == 1 and book.sp_left() == sp5 - 20
		and player.strength == CharacterDB.base_stat("str", 10) + 18,
		"ADVANCE: awakening grants God Blade at Lv.1 for free (its level 20 and its SP cost do not matter), the growth keeps following the level (+18 Strength at Lv.10)  [%s %s rank %d sp %d/%d str %d/%d]" % [str(heard), player.class_id, book.rank("god_blade"), book.sp_left(), sp5 - 20, player.strength, CharacterDB.base_stat("str", 10) + 18])
	_check(book.why_not_learn("god_blade", 10) == "Requires Lv.20" and book.why_not_forget("god_blade") == "Granted on advancement" and not book.forget("god_blade") and book.rank("god_blade") == 1,
		"ADVANCE: the granted rank cannot be refunded")
	book.add_sp(100)
	_check(not book.learn("god_blade", 19) and player.level == 10 and book.why_not_learn("god_blade", 19) == "Requires Lv.20", "ADVANCE: rank 2 of the granted skill waits for its level (20)")
	player.level = 20
	_check(book.learn("god_blade", 20) and book.rank("god_blade") == 2 and book.forget("god_blade") and book.rank("god_blade") == 1 and not book.forget("god_blade"),
		"ADVANCE: from rank 2 on a granted skill is learned and refunded like any other (level and SP checked); rank 1 stays  [%s %d %d]" % [book.why_not_learn("god_blade", 19), book.rank("god_blade"), player.level])
	_check(not book.grant("god_blade") and book.rank("god_blade") == 1 and not book.grant("nope") and SkillBook.sp_spent(null, 3) == 0
		and SkillDB.tree_size([SkillDB.skill("rising_slash"), SkillDB.skill("god_blade")]) == Vector2i(4, 5),
		"ADVANCE: granting a skill that is already known (or not in the table) does nothing; a skill the table no longer has costs no SP; the tree's size counts only the skills it is given")
	var tree := SkillTree.new()
	tree.build([SkillDB.skill("rising_slash"), SkillDB.skill("god_blade")])
	tree.build([SkillDB.skill("triple_slash")])
	var one := SkillDB.tree_size([SkillDB.skill("triple_slash")])
	_check(tree.all_slots().size() == 1 and tree.slot("rising_slash") == null and tree.slot("god_blade") == null and tree.slot("triple_slash") != null \
		and tree.custom_minimum_size == Vector2(one) * ItemSlot.SIZE + Vector2(one - Vector2i.ONE) * SkillTree.GAP and one != SkillDB.tree_size(),
		"ADVANCE: building the tree again replaces its slots and sizes it by the skills it was given this time, not by the whole table")
	tree.free()
	book.ranks.erase("god_blade")
	var bought: bool = not book.learn("god_blade", 30) and book.why_not_learn("god_blade", 30) == "Granted on advancement" and book.grant("god_blade") and book.rank("god_blade") == 1
	_check(bought, "ADVANCE: rank 1 of a granted skill cannot be bought with SP - only the class gives it")
	# --- 读档把职业 / 技能书的职业 / 特殊能力条 / 天生具备的技能 / 特性都套回来(先摆成别的职业、没学特性的样子)
	player.gain_qp(2)
	player.learn_trait("might")
	SaveDB.errors = PackedStringArray()
	var saved: Dictionary = SaveDB.sanitize(_game(main).progress())
	player.class_id = "archer"
	book.class_id = "archer"
	player.traits.levels.clear()
	player.traits.qp_total = 0
	player._sync_gauge()
	player.apply_save(saved["player"])
	_check(SaveDB.errors.is_empty() and player.class_id == "blade_god" and book.class_id == "blade_god" and player.special_gauge().name == "Battle Aura" and player.max_special == 100.0 \
		and book.rank("god_blade") == 1 and player.traits.rank("might") == 1 and player.qp_left() == 1,
		"ADVANCE: loading the saved piece brings the class back - the skill book's class, the gauge (it was the archer's a moment ago), the granted skill and the traits with it")
	book.locked["god_blade"] = true   # 天生具备的技能没有指令、锁不上: 直接写一本账, 考重置的时候它的锁留着
	book.toggle_lock("rising_slash")
	book.reset_all()
	_check(book.rank("god_blade") == 1 and book.rank("saint_edge") == 0 and player.class_id == "blade_god" and book.sp_left() == SkillDB.start_sp() + 100
		and book.why_not_forget("god_blade") == "Granted on advancement" and book.is_locked("god_blade") and not book.is_locked("rising_slash"),
		"ADVANCE: resetting the skills refunds every SP (none was ever charged for the granted rank) but leaves that rank - it is the class's own - and the lock of a granted skill; other locks go  [sp %d rank %d]" % [book.sp_left(), book.rank("god_blade")])
	await _drop(main)

	# --- 靠任务转职 / 觉醒(和 DNF 一样只走任务): 接不了另一条路的, 交成了才转; 转过去之后另一条路接着的任务自动放弃
	main = await _spawn()
	player = _player(main)
	heard = []
	player.class_changed.connect(func(id: String, woke: bool) -> void: heard.append([id, woke]))
	var quests := player.quests
	book = player.skills
	var blade := QuestDB.quest("path_of_the_blade")
	var fury := QuestDB.quest("path_of_fury")
	var wake := QuestDB.quest("awakening_blade")
	_check(blade != null and fury != null and wake != null and blade.advance == "blade_saint" and fury.advance == "berserker" and wake.advance == "blade_god" and blade.kind == QuestDef.Kind.SIDE
		and blade.level == 5 and wake.level == 10 and QuestDB.quest("slime_hunt").advance == "",
		"ADVANCE QUESTS: the test advancement quests turn in for a class, are side quests at the class's level")
	_check(QuestDB.reward_lines(blade.rewards, false, blade.advance) == PackedStringArray(["15 EXP", "1 QP", "Advance to Blade Saint"])
		and QuestDB.reward_lines(blade.rewards, true, blade.advance) == PackedStringArray(["+15 EXP", "+1 QP"]),
		"ADVANCE QUESTS: the quest's reward lines name the class it turns in for; the lines floated over the head when it is completed do not  [%s | %s]" % [str(QuestDB.reward_lines(blade.rewards, false, blade.advance)), str(QuestDB.reward_lines(blade.rewards, true, blade.advance))])
	_check(quests.can_accept(blade, 4) == "Requires Lv.5" and quests.can_accept(blade, 5) == "" and quests.can_accept(fury, 5) == "" and quests.can_accept(wake, 10) == "Complete Path of the Blade first"
		and quests.can_accept(blade, 30, "archer") == "Not the next step of your class" and quests.can_accept(blade, 30, "blade_saint") == "Already Blade Saint"
		and quests.can_accept(blade, 30, "blade_god") == "Already Blade Saint" and quests.can_accept(QuestDB.quest("slime_hunt"), 1, "archer") == "",
		"ADVANCE QUESTS: an advancement quest can only be taken by a character whose class can turn into it (never one already on his line); ordinary quests do not care about the class  [%s | %s | %s | %s | %s | %s | %s | %s]" % [quests.can_accept(blade, 4), quests.can_accept(blade, 5), quests.can_accept(fury, 5), quests.can_accept(wake, 10), quests.can_accept(blade, 30, "archer"), quests.can_accept(blade, 30, "blade_saint"), quests.can_accept(blade, 30, "blade_god"), quests.can_accept(QuestDB.quest("slime_hunt"), 1, "archer")])
	player.level = 5
	_check(quests.accept(blade, 5) and quests.accept(fury, 5) and quests.available_at("instructor", 5, "swordsman").is_empty() and quests.npc_mark("instructor", player) == QuestLog.Mark.PROGRESS,
		"ADVANCE QUESTS: at Lv.5 both paths can be taken; then there is nothing left to take at the instructor")
	_check(quests.complete("path_of_the_blade", player) == "Objectives not met" and heard.is_empty(), "ADVANCE QUESTS: the objectives have to be met first")
	quests.note("clear:forest_trail", 1, player)
	_check(quests.is_ready(blade, player) and not quests.is_ready(fury, player) and quests.npc_mark("instructor", player) == QuestLog.Mark.READY, "ADVANCE QUESTS: clearing the trail readies the blade path")
	player.level = 4
	_check(quests.complete("path_of_the_blade", player) == "Requires Lv.5" and player.class_id == "swordsman" and quests.is_done("path_of_the_blade") == false and quests.active.has("path_of_the_blade") and quests.active.has("path_of_fury"),
		"ADVANCE QUESTS: a level too low for the class at turn-in time blocks the quest - nothing changes")
	player.level = 5
	_check(quests.complete("path_of_the_blade", player) == "" and player.class_id == "blade_saint" and heard == [["blade_saint", false]] and quests.is_done("path_of_the_blade")
		and not quests.active.has("path_of_fury") and quests.active.has("path_of_the_blade") == false and player.qp_left() == 1 and quests.npc_mark("instructor", player) == QuestLog.Mark.NONE
		and quests.can_accept(fury, 30, player.class_id) == "Not the next step of your class",
		"ADVANCE QUESTS: turning it in advances the character, pays its QP, and abandons the other path's quest that was still active; the instructor has nothing more for him")
	player.level = 10
	var at_instructor: Array[QuestDef] = quests.available_at("instructor", 10, player.class_id)
	_check(at_instructor.size() == 1 and at_instructor[0] == wake and quests.available_list(10, player.class_id).has(wake) and not quests.available_list(10, "swordsman").has(wake)
		and not quests.available_list(10, "berserker").has(wake) and quests.npc_mark("instructor", player) == QuestLog.Mark.AVAILABLE and not quests.accept(fury, 10, player.class_id),
		"ADVANCE QUESTS: at Lv.10 the blade saint is offered the awakening quest - because of the class he is (a swordsman or a berserker is not); the other path's quest can no longer be taken")
	_check(quests.can_accept(wake, 10, player.class_id) == "" and quests.accept(wake, 10, player.class_id) and quests.complete("awakening_blade", player) == "Objectives not met", "ADVANCE QUESTS: the awakening quest opens at Lv.10 once the path was taken")
	quests.note("kill_rank:boss", 2, player)
	_check(quests.complete("awakening_blade", player) == "" and player.class_id == "blade_god" and heard[heard.size() - 1] == ["blade_god", true] and book.rank("god_blade") == 1 and player.qp_left() == 3
		and quests.available_at("instructor", 30, player.class_id).is_empty() and not quests.past_quests(player).has(wake),
		"ADVANCE QUESTS: two bosses later the blade saint awakens - God Blade granted, 3 QP in hand (both quests and the Lv.10 achievement); 'finish past quests' never does it for him  [qp %d]" % player.qp_left())
	await _drop(main)

# ---------------------------------------------------------------- 技能锁
## 技能锁(和 DNF 一样): 已学、配了指令的技能右键锁上, 指令(搓招)就放不出它——直接搓的和普攻里按指令强制接的都不行, 那几个键退回原本的功能; 技能栏的键照常;
## 只能锁学了又有指令的; 退到最后一级 / 重置的时候锁跟着没了
func _test_skill_lock() -> void:
	var main := await _spawn_main()
	_pacify(main)
	var game := _game(main)
	var player := _player(main)
	var book := player.skills
	player.level = 30
	book.add_sp(1000)
	for id in ["rising_slash", "rising_slash", "rising_slash", "war_cry", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash",
			"shockwave", "shockwave", "shockwave", "charge_strike", "charge_strike", "charge_strike", "force_shockwave"]:
		book.learn(id, player.level)
	book.set_slot(0, "rising_slash")
	book.set_slot(1, "shockwave")
	var casts: Array = []
	player.skill_cast.connect(func(def: SkillDef, _r: int, _h: int) -> void: casts.append(def.id))
	player.global_position = _at(main, Vector2(640, 464))
	player.facing = 1
	await _step(2)
	_check(not book.is_locked("rising_slash") and not book.toggle_lock("basic_mastery") and not book.toggle_lock("war_cry") and not book.toggle_lock("blade_storm") and not book.toggle_lock("nope")
		and not book.is_locked("basic_mastery") and not book.is_locked("war_cry") and not book.is_locked("nope"),
		"SKILL LOCK: only a learned skill that has a command can be locked (not a passive, not a skill without a command, not one that is not learned)")

	# 没锁: 方向 + 攻击键 = 升龙斩
	await _command(["move_up"], "attack")
	_check(casts == ["rising_slash"] and player._segments[0].skill == "rising_slash", "SKILL LOCK: unlocked - tap up, then attack casts Rising Slash")
	await _step(40)
	book._cooldowns.clear()
	casts.clear()
	game._save_dirty = false
	_check(book.toggle_lock("rising_slash") and book.is_locked("rising_slash") and game._save_dirty, "SKILL LOCK: locking a skill (and marking the save dirty - the lock is saved)")
	SaveDB.errors = PackedStringArray()
	var saved: Dictionary = SaveDB.sanitize(game.progress())
	var reloaded := SkillBook.new()
	reloaded.apply_save(saved["player"]["skills"])
	_check(not _reports(SaveDB.errors, "锁了指令的技能") and (saved["player"]["skills"]["locked"] as Array) == ["rising_slash"] and reloaded.is_locked("rising_slash") and reloaded.rank("rising_slash") == 3,
		"SKILL LOCK: the lock is in the saved piece and comes back on load  [%s]" % str(saved["player"]["skills"]["locked"]))
	await _command(["move_up"], "attack")
	_check(casts.is_empty() and player.state == Entity.State.ATTACK and player._combo_step == 0 and player._segments[0].skill == "", "SKILL LOCK: locked - the same keys fall back to the basic attack")
	await _step(40)
	book._cooldowns.clear()
	_check(player.try_cast(0) and casts == ["rising_slash"], "SKILL LOCK: the bar key still casts a locked skill")
	await _step(40)

	# 普攻里按指令强制接: 锁了的不行, 技能栏的键(第 2 格是震荡波)照常能强制接
	book._cooldowns.clear()
	casts.clear()
	await _tap("attack")
	await _tap("move_down")
	await _tap("jump")
	await _step(40)
	_check(book.is_forced("shockwave") and casts == ["shockwave"], "SKILL LOCK: setup - with Shockwave unlocked, its command forces it out of a basic hit  [forced %s casts %s mp %.1f state %s]" % [str(book.is_forced("shockwave")), str(casts), player.mp, str(player.state)])
	await _step(40)
	book._cooldowns.clear()
	casts.clear()
	_check(book.toggle_lock("shockwave") and book.toggle_lock("rising_slash") == false and not book.is_locked("rising_slash"), "SKILL LOCK: a second skill locked, the first one unlocked again  [%d %s %s]" % [book.rank("shockwave"), str(book.is_locked("shockwave")), str(book.is_locked("rising_slash"))])
	await _tap("attack")
	await _tap("move_down")
	await _tap("jump")
	await _step(40)
	_check(casts.is_empty() and player._queued_skill == null, "SKILL LOCK: locked - its command no longer forces the skill out of a basic hit")
	await _step(20)
	book._cooldowns.clear()
	casts.clear()
	await _tap("attack")
	Input.action_press("skill_2")
	await _step(1)
	Input.action_release("skill_2")
	await _until(func() -> bool: return not casts.is_empty(), 60)
	_check(casts == ["shockwave"], "SKILL LOCK: ...while a skill-bar key still forces it  [%s mp %.1f]" % [str(casts), player.mp])
	await _step(70)

	# 锁跟着没了: 退到最后一级 / 重置
	_check(not book.forget("shockwave") and book.is_locked("shockwave"), "SKILL LOCK: setup - Shockwave locked at rank 3, and a skill another skill needs cannot be refunded  [%d %s %s]" % [book.rank("shockwave"), book.why_not_forget("shockwave"), str(book.is_locked("shockwave"))])
	book.forget("force_shockwave")   # 它把震荡波当前置: 先退它
	for i in 3:
		book.forget("shockwave")
	_check(book.rank("shockwave") == 0 and not book.is_locked("shockwave"), "SKILL LOCK: forgetting the last rank drops the lock with it")
	book.learn("shockwave", 30)
	book.toggle_lock("shockwave")
	book.reset_all()
	_check(book.is_locked("shockwave") == false and book.to_save()["locked"] == [], "SKILL LOCK: resetting the skills clears every lock")
	await _drop(main)

# ---------------------------------------------------------------- 特性(个性技能 / 特性技能): 配置
## 写坏的特性表(_test_traits_config 用): 每一处都有一处错
func _bad_trait_table() -> Dictionary:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TraitDB.PATH))
	d["reset"] = {"base": -1}
	d["extra"] = 1
	d["traits"] = [
		{"name": "No Id"},
		{"id": "a"},
		{"id": "b", "name": "B", "points": "sp"},
		{"id": "c", "name": "C", "points": "tp"},
		{"id": "d", "name": "D", "points": "tp", "stats": {"zzz": 1, "str": -1}, "reinforce": {"skill": "nope"}},
		{"id": "e", "name": "E", "points": "qp", "max": 0, "req_level": -2, "cost": [1, -1], "stats": {"hp": "x", "zzz": 1}, "extra": 1},
		{"id": "f", "name": "F", "points": "tp", "reinforce": "x"},
		{"id": "g", "name": "G", "points": "tp", "reinforce": {"skill": "war_cry", "per": -1}},
		{"id": "h", "name": "H", "points": "tp", "reinforce": {"skill": "rising_slash", "per": "x", "zzz": 1}},
		{"id": "i", "name": "I", "points": "qp", "max": 3, "cost": [3, -2], "stats": {"hp": 1}},
		{"id": "no_skill", "name": "No Skill", "points": "tp", "reinforce": {"skill": "nope"}},
		{"id": "h", "name": "Twice", "points": "tp", "reinforce": {"skill": "rising_slash", "per": 5}},
		"junk",
		{"id": "j", "name": "J", "points": "qp", "stats": "x"},
		{"id": "k", "name": "K", "points": "qp", "cost": [1, 1, 1], "stats": {"hp": 1}},
		{"id": "l", "name": "L", "points": "qp", "cost": -2, "stats": {"hp": 1}},
		{"id": "m", "name": "M", "points": "qp", "max": true, "stats": {"hp": 1}},
		{"id": "n", "name": "N", "desc": 3, "points": "qp", "stats": {"hp": 1}},
		{"id": "o", "name": "O", "points": "qp", "cost": true, "stats": {"hp": 1}},
	]
	return d

## 特性表 traits.json 读得对不对、写坏了报不报: 花哪种点数、几级、每级几点、属性加成 / 强化技能、重置的花费
func _test_traits_config() -> void:
	TraitDB.ensure_loaded()
	var ids := PackedStringArray(TraitDB.traits().map(func(t: TraitDef) -> String: return t.id))
	_check(TraitDB.errors.is_empty() and ids == PackedStringArray(["might", "vitae", "quick_step", "iron_skin", "keen_eye", "reinforce_rising_slash", "reinforce_aura_burst"])
		and TraitDB.traits_of(TraitDef.Points.QP).size() == 3 and TraitDB.traits_of(TraitDef.Points.TP).size() == 4 and TraitDB.has("might") and not TraitDB.has("nope") and TraitDB.def("nope") == null,
		"TRAITS CONFIG: the trait table loads without errors - seven test traits, three paid with QP and four with TP  [%s]" % str(TraitDB.errors))
	var might := TraitDB.def("might")
	var quick := TraitDB.def("quick_step")
	var skin := TraitDB.def("iron_skin")
	var rs := TraitDB.def("reinforce_rising_slash")
	_check(might != null and quick != null and skin != null and rs != null and might.points == TraitDef.Points.QP and might.max_rank == 5 and might.req_level == 1 and might.cost_at(0) == 1
		and might.cost_at(4) == 1 and might.display_name == "Might" and might.stat_at("str", 1) == 10.0 and might.stat_at("str", 5) == 30.0 and not might.has_reinforce() and might.points_text() == "QP",
		"TRAITS CONFIG: a stat trait - which points it takes, its ranks, the cost of a rank, its bonus per rank (Strength +10, +5 more each rank)")
	_check(quick.req_level == 3 and quick.max_rank == 3 and quick.cost_at(0) == 1 and quick.cost_at(1) == 2 and quick.cost_at(2) == 3 and quick.stat_at("move_speed", 2) == 2.0 and skin.stat_at("def", 1) == 30.0
		and skin.stat_at("mdef", 3) == 30.0 and TraitDB.def("keen_eye").stat_at("crit", 2) == 2.0,
		"TRAITS CONFIG: a level requirement, a cost that rises with the rank (from Lv.0 / 1 / 2 the next rank takes 1 / 2 / 3), a flat bonus, several stats on one trait")
	_check(rs.points == TraitDef.Points.TP and rs.max_rank == 3 and rs.has_reinforce() and rs.reinforce_skill == "rising_slash" and rs.reinforce_per == 8.0 and rs.stats.is_empty()
		and rs.display_name == "Reinforce - Rising Slash",
		"TRAITS CONFIG: a reinforcement trait names one skill and how many percent a rank adds to its damage")
	_check(TraitDB.reset_cost(0) == 0 and TraitDB.reset_cost(1) == 10000 and TraitDB.reset_cost(2) == 15000 and TraitDB.reset_cost(9) == 50000 and TraitDB.reset_cost(10) == 50000
		and TraitDB.reset_cost(50) == 50000,
		"TRAITS CONFIG: resetting traits costs gold the way resetting skills does - the first time free, then 10,000 G and 5,000 more each time, up to 50,000 G")

	# --- 写坏了: 每一处都报出来; 没有点数种类 / 没有效果 / 效果指错了的不要
	_use_traits(_bad_trait_table())
	var e := TraitDB.errors
	var gap := _missing(e, [
		"reset 要有 base(>= 0 的整数)", "配置文件 里有不认识的字段 'extra'", "traits[0] 的 id 要是一段不为空的文字", "traits[1] 'a' 的 name 要是一段不为空的文字",
		"traits[1] 'a' 的 points 要是", "traits[2] 'b' 的 points 要是", "traits[3] 'c' 要写 stats(属性加成)和 reinforce(强化一个技能)里的一种, 这一项不要了",
		"traits[4] 'd' 要写 stats(属性加成)和 reinforce(强化一个技能)里的一种(只能写一种), 这一项不要了",
		"traits[5] 'e' 的 max 要是一个 >= 1 的整数", "traits[5] 'e' 的 req_level 要是一个 >= 1 的整数", "traits[5] 'e' 的 stats.hp 在 1 级的值 要是一个数",
		"traits[5] 'e' 的 stats 里有不认识的键 'zzz'", "traits[11] 的 id 'h' 和前面的一项重了, 这一项不要了",
		"traits[13] 'j' 的 stats 要是一个对象", "traits[14] 'k' 的 cost 要是一个数, 或者 [1 级的值, 每级加多少]: '[1, 1, 1]'",
		"traits[15] 'l' 的 cost 在 1 级的值 要是一个 >= 0 的数", "traits[16] 'm' 的 max 要是一个 >= 1 的整数", "traits[17] 'n' 的 desc 要是一段文字",
		"traits[18] 'o' 的 cost 在 1 级的值 要是一个 >= 0 的数: 'true'",
		"traits[5] 里有不认识的字段 'extra'", "traits[6] 'f' 的 reinforce 要是一个对象", "traits[7] 'g' 的 reinforce.skill 'war_cry' 不是一个攻击技能",
		"traits[8] 'h' 的 reinforce 里有不认识的字段 'zzz'", "traits[8] 'h' 的 reinforce.per 要是一个 >= 0 的数", "traits[9] 'i' 的 cost 在 3 级的值 要是一个 >= 0 的数",
		"traits[10] 'no_skill' 的 reinforce.skill 要是技能表里的 id: 'nope'", "traits[12] 不是一个对象",
	])
	_check(e.size() == 27 and gap == "", "TRAITS VALIDATION: every problem of the trait table is reported (expected 27, %d reported)  %s" % [e.size(), gap])
	var kept := TraitDB.def("e")
	_check(kept != null and TraitDB.traits().size() == 8 and PackedStringArray(TraitDB.traits().map(func(t: TraitDef) -> String: return t.id)) == PackedStringArray(["e", "h", "i", "k", "l", "m", "n", "o"])
		and not TraitDB.has("c") and not TraitDB.has("j") and not TraitDB.has("d") and kept.max_rank == 1 and kept.req_level == 1 and kept.cost.at(1) == 1.0 and kept.stat_at("hp", 1) == 0.0 and not kept.stats.has("zzz")
		and TraitDB.def("h").reinforce_per == 0.0 and TraitDB.def("h").max_rank == 1 and TraitDB.def("h").req_level == 1 and TraitDB.def("i").cost.at(3) == -1.0
		and TraitDB.def("k").cost.at(1) == 0.0 and TraitDB.def("l").cost.at(1) == 0.0 and TraitDB.def("o").cost.at(1) == 0.0 and TraitDB.def("m").max_rank == 1 and TraitDB.reset_cost(3) == 0,
		"TRAITS VALIDATION: what is unusable is dropped (no points kind, no effect, two effects, stats that is not an object, a reinforcement that is not an object / names no attack skill, a duplicate id, junk); broken numbers fall back (1 rank, Lv.1, 0 bonus, no reset price)")
	_use_traits({"reset": "x", "traits": []})
	_check(TraitDB.errors.size() == 2 and _reports(TraitDB.errors, "reset 不是一个对象") and _reports(TraitDB.errors, "traits 里一项都没有"), "TRAITS VALIDATION: a reset that is not an object and a table without traits are reported")
	_use_traits({"reset": {"base": 500, "cap": 100}, "traits": "x"})
	_check(TraitDB.errors.size() == 3 and _reports(TraitDB.errors, "reset.cap(100) 比 reset.base(500) 还小") and _reports(TraitDB.errors, "traits 要是一个数组") and _reports(TraitDB.errors, "traits 里一项都没有")
		and TraitDB.reset_cost(7) == 100,
		"TRAITS VALIDATION: a cap below the base price is reported (the rule is kept as written); a traits that is not a list is reported")
	_use_traits({"reset": {"base": 500, "cap": 0}, "traits": []})
	_check(TraitDB.errors.size() == 2 and _reports(TraitDB.errors, "traits 里一项都没有") and _reports(TraitDB.errors, "reset.cap(0) 比 reset.base(500) 还小")
		and TraitDB.reset_cost(7) == 0 and TraitDB.reset_cost(0) == 0,
		"TRAITS VALIDATION: a cap of 0 is a cap (reported below the base price, kept as written: every reset is free), not 'no cap'")
	_use_traits({"reset": {"base": 500, "step": "x", "cap": -3, "zz": 1}})
	_check(TraitDB.errors.size() == 4 and _reports(TraitDB.errors, "reset 里有不认识的字段 'zz'") and _reports(TraitDB.errors, "reset.step 要是一个 >= 0 的整数")
		and _reports(TraitDB.errors, "reset.cap 要是一个 >= 0 的整数") and TraitDB.reset_cost(7) == 500,
		"TRAITS VALIDATION: a broken step / cap in the reset rule counts as 0 / no cap")
	TraitDB._reset()
	TraitDB.ensure_loaded()
	_check(TraitDB.errors.is_empty() and TraitDB.traits().size() == 7 and TraitDB.reset_cost(1) == 10000, "TRAITS VALIDATION: the real table loads again afterwards")

# ---------------------------------------------------------------- 特性: 规则
## QP(任务 / 成就给的)和 TP(升级给的, 按等级现算)花在特性上: 学一级花几点、属性加成马上生效(是"这一级的值", 同被动技能)、
## 强化只放大那一个技能的伤害(放出来的真的乘上了); 重置和技能的重置一样花金币(第一次免费、封顶), 点数全部返还; 特性这本账存得下读得回
func _test_traits_rules() -> void:
	_check(CharacterDB.tp_total(1) == 0 and CharacterDB.tp_total(9) == 0 and CharacterDB.tp_total(10) == 1 and CharacterDB.tp_total(11) == 2 and CharacterDB.tp_total(30) == 21
		and CharacterDB.tp_from_level() == 10,
		"TRAIT POINTS: TP comes with levels - in the test data one point per level from Lv.10 (21 by Lv.30); QP comes only from quests and achievements")
	var main := await _spawn()
	var player := _player(main)
	var book: TraitBook = player.traits
	_check(player.tp_total() == 0 and player.tp_left() == 0 and player.qp_left() == 0 and book.levels.is_empty() and book.resets == 0 and book.qp_total == 0 and book.spent(TraitDef.Points.QP) == 0
		and book.stats().is_empty() and book.reinforce("rising_slash") == 0.0,
		"TRAITS: a new character has learned no trait and holds no points")
	_check(book.why_not_learn("might", 0, 1) == "Not enough QP" and book.why_not_learn("iron_skin", 0, 1) == "Not enough TP" and book.why_not_learn("nope", 5, 1) == "No such trait"
		and book.why_not_learn("quick_step", 5, 1) == "Requires Lv.3" and not player.learn_trait("might") and book.levels.is_empty(),
		"TRAITS: learning needs the right kind of points and the level - the reason says which is missing")
	var gained: Array = []
	player.qp_gained.connect(func(n: int) -> void: gained.append(n))
	player.gain_qp(0)
	player.gain_qp(-3)
	_check(gained.is_empty() and book.qp_total == 0, "TRAITS: no QP arrives from nothing")
	player.gain_qp(2)
	var str0: int = player.strength
	_game(main)._save_dirty = false
	_check(gained == [2] and book.qp_total == 2 and player.qp_left() == 2 and player.learn_trait("might") and book.rank("might") == 1 and player.strength == str0 + 10 and player.qp_left() == 1 and _game(main)._save_dirty
		and book.spent(TraitDef.Points.QP) == 1 and PackedStringArray(book.stats().keys()) == PackedStringArray(["str"]) and float(book.stats()["str"]) == 10.0,
		"TRAITS: QP from a quest is announced and kept; one rank of Might costs 1 QP and gives +10 Strength at once")
	_check(player.learn_trait("might") and book.rank("might") == 2 and player.strength == str0 + 15 and player.qp_left() == 0 and not player.learn_trait("might")
		and book.why_not_learn("might", 0, 1) == "Not enough QP",
		"TRAITS: the second rank makes it +15 in all (a rank's bonus replaces the one before, like a passive skill's); with no QP left a third one is refused  [str %d, qp %d]" % [player.strength, player.qp_left()])
	player.gain_qp(20)
	_check(not player.learn_trait("quick_step") and book.rank("quick_step") == 0, "TRAITS: with QP in hand a trait still waits for its level (Quick Step needs Lv.3)")
	player.level = 3
	var hp0: int = player.max_hp
	var speed0: float = player.move_speed
	var str3: int = player.strength   # 这时大力是 2 级(+15); 升到 3 级本身也长了一点力量, 所以另记一个起点
	_check(player.learn_trait("vitae") and book.rank("vitae") == 1 and hp0 < player.max_hp and float(book.stats()["hp"]) == 40.0
		and player.learn_trait("quick_step") and player.learn_trait("quick_step") and player.learn_trait("quick_step") and is_equal_approx(player.move_speed, speed0 + player._base_move_speed * 0.02)
		and book.why_not_learn("quick_step", 22, 3) == "Already at max rank" and book.rank("quick_step") == 3 and player.qp_left() == 13,
		"TRAITS: HP MAX from Vitae (+40), 2%% movement from Quick Step (the same at every rank in the test data; three ranks cost 1 + 2 + 3 QP)  [hp %d -> %d, speed %.2f -> %.2f, qp %d, ranks %d %d]" % [hp0, player.max_hp, speed0, player.move_speed, player.qp_left(), book.rank("vitae"), book.rank("quick_step")])
	_check(player.learn_trait("might") and player.learn_trait("might") and player.learn_trait("might") and book.rank("might") == 5 and player.strength == str3 + 15 and player.qp_left() == 10
		and book.why_not_learn("might", 50, 3) == "Already at max rank",
		"TRAITS: the last three ranks are bought with the QP that arrived later; Might ends at rank 5 (+30 Strength in all)  [rank %d str %d vs %d qp %d %s]" % [book.rank("might"), player.strength, str3 + 15, player.qp_left(), book.why_not_learn("might", 0, 3)])

	# --- TP: 升级给的
	player.level = 9
	_check(player.tp_total() == 0 and player.tp_left() == 0 and not player.learn_trait("iron_skin") and book.why_not_learn("iron_skin", player.tp_total(), 9) == "Not enough TP",
		"TRAITS: below Lv.10 there is no TP to spend")
	player.level = 10
	var def0: int = player.defense
	var mdef0: int = player.magic_defense
	_check(player.tp_total() == 1 and player.tp_left() == 1 and player.learn_trait("iron_skin") and book.rank("iron_skin") == 1 and player.tp_left() == 0 and player.defense > def0
		and player.magic_defense > mdef0 and player.qp_left() == 10 and not player.learn_trait("keen_eye"),
		"TRAITS: at Lv.10 the first TP arrives; Iron Skin raises both defences; TP and QP are kept apart")
	var crit0: float = player.crit_rate
	player.level = 12
	_check(player.tp_total() == 3 and player.tp_left() == 2 and player.learn_trait("keen_eye") and player.tp_left() == 1 and is_equal_approx(player.crit_rate, crit0 + 1.0)
		and book.why_not_learn("reinforce_aura_burst", player.tp_total(), 12) == "Not enough TP",
		"TRAITS: two more levels, two more TP; Keen Eye adds 1%% physical critical rate; a 2-point trait is refused with 1 TP left")

	# --- 强化技能: 只放大那一个技能, 放出来的伤害真的乘上了
	var scale0: float = player.skill_damage_scale()
	_check(player.learn_trait("reinforce_rising_slash") and player.tp_left() == 0 and book.reinforce("rising_slash") == 8.0 and is_equal_approx(player.skill_damage_scale("rising_slash"), scale0 * 1.08)
		and is_equal_approx(player.skill_damage_scale("triple_slash"), scale0) and is_equal_approx(player.skill_damage_scale("rising_slah"), scale0),
		"TRAITS: a reinforcement rank adds 8% to that one skill's damage and to no other")
	player.level = 18
	_check(player.tp_total() == 9 and player.learn_trait("reinforce_aura_burst") and player.learn_trait("reinforce_aura_burst") and book.reinforce("aura_burst") == 20.0 and player.tp_left() == 2
		and book.why_not_learn("reinforce_aura_burst", player.tp_total(), 18) == "Already at max rank" and player.learn_trait("reinforce_rising_slash")
		and is_equal_approx(player.skill_damage_scale("rising_slash"), scale0 * 1.16),
		"TRAITS: a reinforcement trait has ranks too (10%% each for Aura Burst); a second rank of the slash reinforcement makes it +16%%  [tp %d left %d]" % [player.tp_total(), player.tp_left()])
	player.skills.add_sp(500)
	for i in 3:
		player.skills.learn("rising_slash", 18)
	for i in 3:
		player.skills.learn("triple_slash", 18)   # 要升龙斩 3 级
	player.skills.learn("charge_strike", 18)      # 要三连斩 3 级
	player.skills.learn("aura_burst", 18)
	player.skills.set_slot(0, "rising_slash")
	player.skills.set_slot(1, "aura_burst")
	player.mp = float(player.max_mp)
	player.gain_special(60.0)
	var plain: int = SkillDB.attack(SkillDB.skill("rising_slash"), 3).damage
	var casted := player.try_cast(0)
	var dealt: int = player._segments[0].damage if not player._segments.is_empty() else -1
	_check(casted and player._segments[0].skill == "rising_slash" and plain == 38 and dealt == roundi(float(plain) * scale0 * 1.16) and roundi(float(plain) * 1.16) == 44,
		"TRAITS: the skill really comes out harder - Rising Slash at rank 3 (38) deals 44 with two reinforcement ranks  [cast %s skill %s dealt %d plain %d scale %.3f]" % [str(casted), str(player._segments[0].skill) if not player._segments.is_empty() else "-", dealt, plain, player.skill_damage_scale("rising_slash")])
	await _step(60)
	player.gain_special(60.0)
	var plain_burst: int = SkillDB.attack(SkillDB.skill("aura_burst"), 1).damage
	var casted_burst := player.try_cast(1)
	var dealt_burst: int = player._segments[0].damage if not player._segments.is_empty() else -1
	_check(casted_burst and player._segments[0].skill == "aura_burst" and dealt_burst == roundi(float(plain_burst) * scale0 * 1.2),
		"TRAITS: ...and Aura Burst with its own two ranks  [cast %s skill %s dealt %d plain %d | learned %s rank %d slot %s state %s disabled %s cd %.1f mp %.1f special %.0f]" % [str(casted_burst), str(player._segments[0].skill) if not player._segments.is_empty() else "-", dealt_burst, plain_burst, str(player.skills.is_learned("aura_burst")), player.skills.rank("aura_burst"), str(player.skills.slot_skill(1)), str(player.state), str(player.is_disabled()), player.skills.cooldown_left("aura_burst"), player.mp, player.special])
	await _step(60)

	# --- 重置: 同技能的重置, 第一次免费、之后一次比一次贵、封顶; 点数全部返还, QP 的总数不动
	var inv := player.inventory
	book.resets = 0
	var str_with: int = player.strength
	var str_bonus: float = float(book.stats().get("str", 0.0))
	_check(str_bonus > 0.0 and book.reset_cost() == 0 and player.reset_traits() == "" and book.levels.is_empty() and book.resets == 1 and player.qp_left() == 22 and player.tp_left() == 9 and book.reset_cost() == 10000
		and is_equal_approx(player.skill_damage_scale("rising_slash"), scale0) and player.strength == str_with - int(str_bonus),
		"TRAITS: the first reset is free - every trait back to Lv.0, all points come back (QP total untouched), the reinforcement is gone and the stats follow (Might's Strength is off again)")
	inv.gold = 60000
	_check(player.reset_traits() == "" and inv.gold == 50000 and book.resets == 2 and book.reset_cost() == 15000, "TRAITS: the second reset costs 10,000 G; the next one will cost 15,000")
	book.resets = 10
	var capped: bool = book.reset_cost() == 50000
	book.resets = 0
	_check(capped, "TRAITS: the price stops at 50,000 G")
	player.learn_trait("iron_skin")
	inv.gold = 5
	book.resets = 1
	_check(player.reset_traits() == "Not enough gold  (10,000 G)" and inv.gold == 5 and book.resets == 1 and book.rank("iron_skin") == 1, "TRAITS: without the gold for it nothing is reset")

	# --- 存得下读得回(SaveDB 那一层的校验在存档的测试里)
	_check(book.to_save() == {"levels": {"iron_skin": 1}, "qp": 22, "resets": 1}, "TRAITS: the saved piece holds the ranks, the QP total and the resets")
	book.levels.clear()
	book.qp_total = 0
	book.resets = 7
	book.apply_save({"levels": {"iron_skin": 9, "nope": 3}, "qp": 22, "resets": 1})
	_check(book.rank("iron_skin") == 3 and book.rank("nope") == 0 and book.qp_total == 22 and book.resets == 1 and player.tp_left() == 6,
		"TRAITS: the book reads its saved piece back - ranks the table does not know are dropped, ones above the maximum cut to it")
	var probe := TraitBook.new()
	probe.add_qp(1)
	_check(probe.why_not_learn("quick_step", 0, 3) == "" and probe.learn("quick_step", 0, 3) and probe.left(TraitDef.Points.QP, 0) == 0
		and probe.why_not_learn("quick_step", 0, 3) == "Not enough QP",
		"TRAITS: the price checked is the next rank's (Quick Step costs 1, then 2, then 3) - one QP in hand buys the first rank and is then short of the second")
	probe.add_qp(1)
	_check(probe.why_not_learn("quick_step", 0, 3) == "Not enough QP" and not probe.learn("quick_step", 0, 3) and probe.rank("quick_step") == 1 and probe.spent(TraitDef.Points.QP) == 1,
		"TRAITS: ...one more QP is still short of the second rank - that one takes 2, not the 1 the first rank took")
	probe.add_qp(1)
	_check(probe.learn("quick_step", 0, 3) and probe.rank("quick_step") == 2 and probe.left(TraitDef.Points.QP, 0) == 0 and probe.spent(TraitDef.Points.QP) == 3
		and probe.why_not_learn("quick_step", 0, 3) == "Not enough QP",
		"TRAITS: ...the second QP buys it (3 spent in all, never more than is in hand); the third rank is short again")
	probe.add_qp(2)
	_check(not probe.learn("quick_step", 0, 3) and probe.rank("quick_step") == 2, "TRAITS: ...the third rank takes 3 - two are not enough")
	probe.add_qp(1)
	_check(probe.learn("quick_step", 0, 3) and probe.rank("quick_step") == 3 and probe.spent(TraitDef.Points.QP) == 6
		and probe.why_not_learn("quick_step", 50, 3) == "Already at max rank" and not probe.learn("quick_step", 50, 3),
		"TRAITS: ...the third one buys the third rank (6 spent in all); then the trait is at its maximum whatever is in hand")
	await _drop(main)

## 这台机器本地时间 year-month-day hour:minute 的 Unix 秒: 测试里喂给假时钟的数。和 QuestDB.reset_day 各算各的(那边把 Unix 秒换回钟面,
## 这边把钟面换成真正的 Unix 秒): 时区的符号哪边反了, 下面的重置日就对不上。get_unix_time_from_datetime_dict 把钟面当成 UTC, 所以要减掉
## "钟面当成 UTC 的数"比真正的 Unix 秒多出来的那一段(东八区 28800 秒; 两次取时间差着不到一秒, 归到整分)
func _local_time(year: int, month: int, day: int, hour: int, minute: int) -> float:
	var ahead := float(Time.get_unix_time_from_datetime_dict(Time.get_datetime_dict_from_system())) - Time.get_unix_time_from_system()
	return float(Time.get_unix_time_from_datetime_dict({"year": year, "month": month, "day": day, "hour": hour, "minute": minute})) - roundf(ahead / 60.0) * 60.0

# ---------------------------------------------------------------- 任务 / 成就: 配置
## 任务表 / 成就表读得对不对、写坏了报不报; NPC 的 id、可破坏物的名字、解锁条件里的任务; 每日任务的重置日
func _test_quests_config() -> void:
	QuestDB.ensure_loaded()
	AchievementDB.ensure_loaded()
	TownDB.ensure_loaded()
	BreakableDB.ensure_loaded()
	var ids := PackedStringArray(QuestDB.quests().map(func(q: QuestDef) -> String: return q.id))
	_check(QuestDB.errors.is_empty() and AchievementDB.errors.is_empty() and ids == PackedStringArray(["slime_hunt", "trail_report", "gel_for_the_smith", "smash_crates", "boss_tusk", "ruins_sweep", "tower_pass", "path_of_the_blade", "path_of_fury", "awakening_blade", "awakening_blood"])
		and AchievementDB.achievements().size() == 12 and QuestDB.has("slime_hunt") and not QuestDB.has("nope") and QuestDB.quest("nope") == null,
		"QUESTS CONFIG: the quest table and the achievement table load without errors; quests are found by id in the order of the table (11 test quests, 12 test achievements)  [%s %s]"
		% [str(QuestDB.errors), str(AchievementDB.errors)])
	_check(QuestDB.max_active == 30 and QuestDB.max_side_active == 20 and QuestDB.past_after == 2 and QuestDB.daily_reset_hour == 6 and QuestDB.track_max == 3,
		"QUESTS CONFIG: the rules default to DNF's - 30 quests at a time, 20 of them off the main line, a main quest is past 2 levels on, dailies reset at 6:00, the tracker holds 3")

	# --- 一个任务的各个字段
	var hunt := QuestDB.quest("slime_hunt")
	var report := QuestDB.quest("trail_report")
	var gel := QuestDB.quest("gel_for_the_smith")
	var crates := QuestDB.quest("smash_crates")
	var tusk := QuestDB.quest("boss_tusk")
	var sweep := QuestDB.quest("ruins_sweep")
	var permit := QuestDB.quest("tower_pass")
	var found := hunt != null and report != null and gel != null and crates != null and tusk != null and sweep != null and permit != null
	var main_ok := found
	var others_ok := found
	if found:
		main_ok = hunt.display_name == "Slime Hunt" and hunt.desc.begins_with("Slimes are all over") and hunt.kind == QuestDef.Kind.MAIN and hunt.is_once() and hunt.giver == "merchant" and hunt.turn_in == "merchant" \
			and hunt.level == 1 and hunt.requires.is_empty() and not hunt.auto and hunt.goals.size() == 1 and hunt.goals[0].type == QuestGoal.Type.KILL and hunt.goals[0].id == "slime" \
			and hunt.goals[0].count == 3 and hunt.goals[0].rank == -1 and int(hunt.rewards["exp"]) == 60 and int(hunt.rewards["gold"]) == 30 and int(hunt.rewards["qp"]) == 1 and (hunt.rewards["items"] as Array).is_empty()
		main_ok = main_ok and report.kind == QuestDef.Kind.MAIN and report.giver == "merchant" and report.turn_in == "guard" and report.requires == ["slime_hunt"] and report.goals.size() == 2 \
			and report.goals[0].type == QuestGoal.Type.CLEAR and report.goals[0].id == "forest_trail" and report.goals[0].count == 1 and report.goals[1].type == QuestGoal.Type.TALK and report.goals[1].id == "guard" \
			and int(report.rewards["exp"]) == 10 and int(report.rewards["gold"]) == 80 and int(report.rewards["qp"]) == 1 and report.rewards["items"] == [{"id": "potion_hp_small", "count": 2}]
		others_ok = gel.kind == QuestDef.Kind.REPEAT and not gel.is_once() and gel.giver == "blacksmith" and gel.level == 2 and gel.goals[0].type == QuestGoal.Type.COLLECT and gel.goals[0].id == "slime_jelly" \
			and gel.goals[0].count == 3 and not gel.goals[0].keep and crates.kind == QuestDef.Kind.DAILY and crates.giver == "gatekeeper" and crates.auto and crates.goals[0].type == QuestGoal.Type.BREAK \
			and crates.goals[0].id == "" and crates.goals[0].count == 5 and tusk.kind == QuestDef.Kind.SIDE and tusk.auto and tusk.level == 3 and tusk.goals[0].rank == Monster.Rank.BOSS and tusk.goals[0].id == "" \
			and sweep.kind == QuestDef.Kind.MAIN and sweep.level == 3 and sweep.requires == ["trail_report"] and sweep.goals.size() == 2 and sweep.goals[0].key() == "clear:thunder_ruins" and sweep.goals[1].type == QuestGoal.Type.LEVEL \
			and sweep.goals[1].level == 4 and sweep.goals[1].count == 1 and permit.giver == "guard" and permit.turn_in == "north_guard" and permit.level == 5 and permit.requires == ["ruins_sweep"] \
			and permit.goals[0].key() == "clear:root_labyrinth" and permit.goals[1].type == QuestGoal.Type.LEVEL and permit.goals[1].level == 6
	_check(main_ok, "QUESTS CONFIG: a quest's fields - name, description, kind, giver (turn_in defaults to it), level, the line it follows, its goals and rewards")
	_check(others_ok, "QUESTS CONFIG: the four kinds (a daily and a side quest complete on their own), a level, a rank, a talk, a collect and a break goal; collect goals watch the inventory, not a counter")

	# --- 目标写成"做什么 对象", 进度另外写; 奖励写成几段
	var words_ok := not found
	if found:
		words_ok = hunt.goals[0].label() == "Defeat" and hunt.goals[0].target() == "Slime" and hunt.goals[0].text() == "Defeat  Slime" and hunt.goals[0].progress_text(1) == "Defeat  Slime   1 / 3" \
			and report.goals[0].text() == "Clear  Spore Greenhouse" and report.goals[1].text() == "Talk to  Guard" and sweep.goals[1].text() == "Reach  Lv.4" and gel.goals[0].text() == "Collect  Slime Jelly" \
			and tusk.goals[0].text() == "Defeat  a boss" and crates.goals[0].text() == "Break  any breakable" and permit.goals[0].text() == "Clear  Root Labyrinth" and permit.goals[1].text() == "Reach  Lv.6" \
			and AchievementDB.achievement("hoarder").goal.text() == "Pick up  any item" and AchievementDB.achievement("quest_10").goal.text() == "Complete  any quest" \
			and AchievementDB.achievement("main_5").goal.text() == "Complete  Main quest"
	var lines_ok := not found
	if found:
		lines_ok = QuestDB.reward_lines(report.rewards) == PackedStringArray(["10 EXP", "80 G", "1 QP", "Small HP Potion x2"]) \
			and QuestDB.reward_lines(report.rewards, true) == PackedStringArray(["+10 EXP", "+80 G", "+1 QP", "Small HP Potion x2"]) and QuestDB.reward_lines({}).is_empty()
	_check(words_ok, "QUESTS CONFIG: a goal reads as 'verb  target' (a monster, an NPC, a dungeon, an item, a breakable, a level, or 'any ...'), with its progress written after it")
	_check(lines_ok, "QUESTS CONFIG: rewards read as lines - exp, gold, trait points (QP) and items by name (with a + in front of exp, gold and QP when they were just gained)")

	# --- 成就: 种类、成就点、条件(和任务的目标是同一套词汇)、奖励; 种类的顺序; 称号的档
	var slayer := AchievementDB.achievement("slayer_1")
	var keys_ok := true
	for a in AchievementDB.achievements():
		keys_ok = keys_ok and a.goal != null and (a.goal.type == QuestGoal.Type.LEVEL or SaveDB._counter_known(a.goal.key())) and a.points >= 1 and a.display_name != "" and a.desc != ""
	var stage_points: Array = AchievementDB.stages().map(func(s: AchievementDB.Stage) -> int: return s.points)
	_check(slayer != null and slayer.category == "Battle" and slayer.points == 10 and slayer.goal.key() == "kill:" and slayer.goal.count == 10 and int(slayer.rewards["exp"]) == 5 and not AchievementDB.has("nope")
		and keys_ok and PackedStringArray(AchievementDB.categories()) == PackedStringArray(["Battle", "Dungeons", "Adventure", "Growth"]),
		"ACHIEVEMENTS CONFIG: an achievement's category, points, condition and rewards; every condition is a counter the quest log keeps (or the level); categories in order of first appearance")
	_check(stage_points == [0, 30, 80, 150] and AchievementDB.stages()[1].name == "Adventurer" and AchievementDB.stage_for(0) == 0 and AchievementDB.stage_for(29) == 0 and AchievementDB.stage_for(30) == 1
		and AchievementDB.stage_for(79) == 1 and AchievementDB.stage_for(80) == 2 and AchievementDB.stage_for(150) == 3 and AchievementDB.stage_for(99999) == 3,
		"ACHIEVEMENTS CONFIG: the title stages rise with the points (0 / 30 / 80 / 150) and a point total picks the highest stage it reaches")

	# --- NPC 的 id / 在哪儿、可破坏物的名字、解锁条件里的任务
	_check(TownDB.has_npc("guard") and TownDB.has_npc("merchant") and TownDB.has_npc("blacksmith") and TownDB.has_npc("gatekeeper") and TownDB.has_npc("north_guard") and TownDB.has_npc("instructor")
		and not TownDB.has_npc("") and not TownDB.has_npc("nobody") and TownDB.npc_name("blacksmith") == "Blacksmith" and TownDB.npc_label("blacksmith") == "Blacksmith" and TownDB.npc_name("nobody") == "nobody"
		and TownDB.npc_place("north_guard") != null and TownDB.npc_place("north_guard").id == "north_quarter" and TownDB.npc_place("nobody") == null
		and TownDB.npc_where("north_guard") == "Guard  ·  North Quarter" and TownDB.npc_where("merchant") == "Merchant  ·  South Street" and TownDB.npc_where("nobody") == "nobody",
		"QUESTS CONFIG: the quest NPCs have ids in the town config; where to find one reads as its name and its district (three guards share a name)")
	_check(BreakableDB.breakable("barrel") != null and BreakableDB.breakable("barrel").display_name == "Barrel" and BreakableDB.breakable("bone_pile").display_name == "Bone Pile",
		"QUESTS CONFIG: breakables have names (goals and the tracker name them)")
	var tower := WorldDB.area("strum")
	var tower_ok := tower != null and tower.unlock != null and tower.unlock.level == 10 and tower.unlock.quests == ["tower_pass"] and not tower.unlock.is_empty() and tower.unlock.cleared.is_empty()
	var other := GameData.UnlockDef.new()
	other.level = 5
	other.cleared.append("forest_trail")
	other.quests.append("tower_pass")
	other.quests.append("another")
	var merged := GameData.UnlockDef.merge(tower.unlock if tower != null else null, other)
	_check(tower_ok and merged != null and merged.level == 10 and merged.cleared == ["forest_trail"] and merged.quests == ["tower_pass", "another"] and GameData.UnlockDef.merge(null, null) == null
		and GameData.UnlockDef.new().is_empty(),
		"QUESTS CONFIG: an unlock condition can ask for finished quests (world.json's unlock.quests); conditions of a region and its dungeon merge - the higher level, all the dungeons, all the quests")

	# --- 每日任务的重置日: 每天本地时间 6 点换一天。喂的是本地时间 2026-12-<day> hour:minute 的 Unix 秒(真的换算过的, 不是钟面数)
	var at := func(day: int, hour: int, minute: int) -> float:
		return _local_time(2026, 12, day, hour, minute)
	_check(QuestDB.reset_day(at.call(6, 5, 59)) + 1 == QuestDB.reset_day(at.call(6, 6, 0)) and QuestDB.reset_day(at.call(6, 6, 0)) == QuestDB.reset_day(at.call(6, 23, 30))
		and QuestDB.reset_day(at.call(6, 23, 30)) == QuestDB.reset_day(at.call(7, 5, 59)) and QuestDB.reset_day(at.call(7, 5, 59)) + 1 == QuestDB.reset_day(at.call(7, 6, 0)),
		"QUESTS CONFIG: the daily reset day changes at 6:00 local time - 5:59 is still the day before, 6:00 and 23:30 the same day, 5:59 next morning still that day, 6:00 the next one")
	# 喂进去的得是真正的 Unix 秒, 不是"钟面当成 UTC"的数(那一种比真的多一个时区: 东八区差 8 小时): 21:00 和开始这一天的 6:00 是同一个重置日。
	# 真的时钟也算得对: 现在所在的重置日 = 今天(还不到 6 点是昨天) 6 点那一下的重置日
	var today := Time.get_datetime_dict_from_system()
	var six := _local_time(int(today["year"]), int(today["month"]), int(today["day"]), 6, 0) - (0.0 if int(today["hour"]) >= 6 else 86400.0)
	var real_now := QuestDB.reset_day(Time.get_unix_time_from_system())
	_check(QuestDB.reset_day(at.call(6, 21, 0)) == QuestDB.reset_day(at.call(6, 6, 0)) and QuestDB.reset_day(at.call(6, 5, 59)) == QuestDB.reset_day(at.call(5, 21, 0))
		and real_now == QuestDB.reset_day(six) and real_now + 1 == QuestDB.reset_day(six + 86400.0),
		"QUESTS CONFIG: the day is read from real Unix seconds on this machine's clock - 21:00 is the day its 6:00 began, 5:59 the one the evening before belongs to; the real clock sits in the day that began at today's 6:00 (yesterday's, before 6 in the morning)")

	# --- 任务表写坏了: 每一处都报出来; 接不了的任务 / 目标不要, 别的换成能用的值
	QuestDB.quiet = true
	QuestDB._reset()
	QuestDB._parse({"bogus": 1, "max_active": 0, "daily_reset_hour": 24, "quests": [
		{"name": "No Id", "giver": "merchant", "objectives": [{"type": "kill"}]},
		{"id": "a", "giver": "nobody", "objectives": [{"type": "kill"}], "zzz": 1},
		{"id": "b", "giver": "merchant", "objectives": [{"type": "kill"}, {"type": 5}, {"type": "nope"}, "loot"], "kind": "epic", "level": 0, "turn_in": "nobody", "auto": "yes", "desc": 5, "requires": "x"},
		{"id": "b", "giver": "merchant", "objectives": [{"type": "kill"}]},
		{"id": "c", "giver": "merchant", "objectives": [{"type": "collect", "item": "nope"}, {"type": "loot"}]},
		{"id": "d", "giver": "merchant", "objectives": [
			{"type": "kill", "monster": "slime", "rank": "boss"}, {"type": "kill", "monster": "nope"}, {"type": "kill", "monster": 5, "count": 0},
			{"type": "talk", "npc": "nobody"}, {"type": "level", "level": 0, "count": 3}, {"type": "clear", "dungeon": "nope"}, {"type": "break", "breakable": "nope"},
			{"type": "kill", "rank": "king"}, {"type": "collect", "item": "slime_jelly", "keep": "yes"}, {"type": "clear", "dungeon": 7}, {"type": "break", "breakable": 3}],
			"rewards": {"exp": -5, "gold": "ten", "sp": 1, "items": [{"id": "nope", "count": 2}, {"id": "slime_jelly", "count": 0}, "slime_jelly"]}},
		{"id": "e", "giver": "merchant", "objectives": [{"type": "kill"}], "requires": ["zzz", "e", 3]},
		{"id": "f", "giver": "merchant", "objectives": [{"type": "kill"}], "requires": ["e", "e"]},
		{"id": "g", "giver": "merchant", "objectives": [{"type": "kill"}], "rewards": 5},
		{"id": "h", "giver": "merchant", "objectives": [{"type": "kill"}], "rewards": {"exp": 7, "items": "x"}},
		{"id": "i", "giver": "merchant", "objectives": [{"type": "kill"}], "rewards": {"exp": 0, "gold": 0, "items": [{"id": "slime_jelly", "count": 2, "zzz": 1}]}},
		"junk",
	]})
	QuestDB._loaded = true   # 不然下面第一次查询会去读真正的配置文件
	var e := QuestDB.errors
	var gap := _missing(e, [
		"配置文件里有不认识的字段 'bogus'", "配置文件的 max_active 要是 1 ~ ", "配置文件的 daily_reset_hour 要是 0 ~ 23 的整数",
		"quests 里的一项要有 id", "任务 'a' 里有不认识的字段 'zzz'", "任务 'a' 的 giver 要是一个 NPC 的 id", "任务 'b': id 重复了",
		"的 kind 只能是", "的 turn_in 要是一个 NPC 的 id", "的 level 要是 1 ~ ", "的 requires 要是一个数组", "的 desc 要是一段文字", "的 auto 要是 true / false",
		"的目标[1] 的 type 要是", "的目标[3] 不是一个对象", "一条合格的目标都没有", "的 item 要是道具表里的 id", "这里的目标不能是 loot",
		"monster 和 rank 只能写一个", "的 monster 要是怪物表里的 id", "的 monster / rank 要是一段文字", "的 count 要是 >= 1 的整数", "的 npc 要是一个 NPC 的 id",
		"的 level 要是 1 ~ ", "里有不认识的字段 'count'", "的 dungeon 要是 world.json 里地牢的 id", "的 breakable 要是 breakables.json 里的 id",
		"的 rank 只能是", "的 keep 要是 true / false", "的 dungeon 要是一段文字", "的 breakable 要是一段文字", "的 rewards.items[0] 里有不认识的字段 'zzz'",
		"的 rewards 里有不认识的字段 'sp'", "的 rewards.exp 要是 >= 0 的整数", "的 rewards.gold 要是 >= 0 的整数", "的 rewards.items[0] 的 id 要是道具表里的 id",
		"的 rewards.items[1] 的 count 要是 >= 1 的整数", "的 rewards.items[2] 不是一个对象", "的 requires 里的一项要是任务的 id",
		"任务 'e' 的 requires 里有不认识的任务 'zzz'", "任务 'e' 的 requires 成了一圈", "任务 'f' 的 requires 成了一圈", "quests 里的一项不是一个对象",
		"任务 'g' 的 rewards 要是一个对象", "任务 'h' 的 rewards.items 要是一个数组",
	])
	var b := QuestDB.quest("b")
	var d := QuestDB.quest("d")
	var read_ok := QuestDB.quests().size() == 7 and not QuestDB.has("a") and not QuestDB.has("c") and b != null and d != null and QuestDB.quest("e") != null and QuestDB.quest("f") != null \
		and QuestDB.quest("g") != null and QuestDB.quest("h") != null and QuestDB.quest("i") != null \
		and QuestDB.max_active == 30 and QuestDB.daily_reset_hour == 6
	if read_ok:
		read_ok = b.kind == QuestDef.Kind.SIDE and b.level == 1 and b.turn_in == "merchant" and not b.auto and b.desc == "" and b.requires.is_empty() and b.goals.size() == 1 and b.goals[0].id == "" \
			and d.goals.size() == 6 and d.goals[0].type == QuestGoal.Type.KILL and d.goals[0].id == "" and d.goals[0].count == 1 and d.goals[0].rank == -1 \
			and d.goals[1].type == QuestGoal.Type.CLEAR and d.goals[1].id == "" and d.goals[2].type == QuestGoal.Type.BREAK and d.goals[2].id == "" and d.goals[2].count == 1 \
			and d.goals[3].type == QuestGoal.Type.COLLECT and d.goals[3].id == "slime_jelly" and not d.goals[3].keep \
			and d.goals[4].type == QuestGoal.Type.CLEAR and d.goals[4].id == "" and d.goals[5].type == QuestGoal.Type.BREAK and d.goals[5].id == "" \
			and int(d.rewards["exp"]) == 0 and int(d.rewards["gold"]) == 0 \
			and d.rewards["items"] == [{"id": "slime_jelly", "count": 1}] and QuestDB.quest("e").requires == ["e"] and QuestDB.quest("f").requires == ["e"] \
			and QuestDB.quest("g").rewards == {"exp": 0, "gold": 0, "qp": 0, "items": []} and QuestDB.quest("h").rewards == {"exp": 7, "gold": 0, "qp": 0, "items": []} \
			and QuestDB.quest("i").rewards == {"exp": 0, "gold": 0, "qp": 0, "items": [{"id": "slime_jelly", "count": 2}]}
	_check(e.size() == 46 and gap == "", "QUESTS CONFIG: every problem of the quest table is reported (expected 46, %d reported)  %s" % [e.size(), gap])
	_check(read_ok, "QUESTS CONFIG: a quest without an id, with a duplicate id, an unknown giver or no usable goal is dropped; broken optional fields fall back (a side quest, Lv.1, the giver as turn-in, not auto), a broken goal is dropped, a reward item that is unknown is not taken; rewards that are not an object count as none, reward items that are not a list as no items (the rest of that reward stands)")
	QuestDB._reset()
	QuestDB._parse({"max_active": 5, "max_side_active": 7, "past_after": 4, "daily_reset_hour": 0, "track_max": 2, "quests": []})
	QuestDB._loaded = true
	var rules_ok := QuestDB.errors.is_empty() and QuestDB.max_active == 5 and QuestDB.max_side_active == 7 and QuestDB.past_after == 4 and QuestDB.daily_reset_hour == 0 and QuestDB.track_max == 2 \
		and QuestDB.reset_day(at.call(6, 0, 0)) + 1 == QuestDB.reset_day(at.call(7, 0, 0)) and QuestDB.reset_day(at.call(6, 0, 0)) > QuestDB.reset_day(at.call(5, 23, 59))
	QuestDB._reset()
	QuestDB.quiet = false
	QuestDB.ensure_loaded()
	_check(rules_ok and QuestDB.errors.is_empty() and QuestDB.quests().size() == 11 and QuestDB.max_active == 30 and QuestDB.past_after == 2,
		"QUESTS CONFIG: the rules can be set in the table (caps, how far past a main quest counts, the daily reset hour - midnight here - and the tracker's size); the real table loads again afterwards")
	var counter_keys: bool = QuestDB.quest("slime_hunt").goals[0].key() == "kill:slime" and QuestDB.quest("trail_report").goals[0].key() == "clear:forest_trail" \
		and QuestDB.quest("trail_report").goals[1].key() == "talk:guard" and QuestDB.quest("boss_tusk").goals[0].key() == "kill_rank:boss" \
		and QuestDB.quest("smash_crates").goals[0].key() == "break:" and QuestDB.quest("ruins_sweep").goals[0].key() == "clear:thunder_ruins" and QuestDB.quest("ruins_sweep").goals[1].key() == "" \
		and QuestDB.quest("gel_for_the_smith").goals[0].key() == "" and QuestDB.quest("tower_pass").goals[0].key() == "clear:root_labyrinth" and QuestDB.quest("tower_pass").goals[1].key() == "" \
		and AchievementDB.achievement("hoarder").goal.key() == "loot:" and AchievementDB.achievement("gel_collector").goal.key() == "item:slime_jelly" \
		and AchievementDB.achievement("quest_10").goal.key() == "quest:" and AchievementDB.achievement("main_5").goal.key() == "quest:main" \
		and AchievementDB.achievement("dungeon_clear_10").goal.key() == "clear:" and AchievementDB.achievement("level_10").goal.key() == ""
	_check(counter_keys and QuestDB.errors.is_empty() and AchievementDB.errors.is_empty(), "QUESTS CONFIG: each goal reads the lifetime counter that fits it (a kind of monster / a rank / a dungeon / an NPC / a kind of item or quest; collect and level read none)")
	_check(QuestDB.reward_lines({"exp": 12345, "gold": 6789}) == PackedStringArray(["12,345 EXP", "6,789 G"]) and QuestDB.reward_lines({"exp": 12345}, true) == PackedStringArray(["+12,345 EXP"])
		and QuestDB.reward_lines({"exp": 12345}, false) == PackedStringArray(["12,345 EXP"]),
		"QUESTS CONFIG: the exp and gold of a reward are written the language's way (grouped by thousands) on the quest's reward lines")
	_check(UiKit.quest_color(QuestDef.Kind.MAIN) == UiKit.KEY and UiKit.quest_color(QuestDef.Kind.DAILY) == Color("7cb8ff") and UiKit.quest_color(QuestDef.Kind.REPEAT) == UiKit.GOOD
		and UiKit.quest_color(QuestDef.Kind.SIDE) == UiKit.TEXT, "QUESTS CONFIG: each kind of quest has its own colour - gold for the main line, blue for dailies, green for repeatables, plain for side quests")

	# --- 成就表写坏了
	AchievementDB.quiet = true
	AchievementDB._reset()
	AchievementDB._parse({"extra": 1, "stages": [{"points": 30, "name": "Late"}, {"points": 50}, {"points": 50, "zzz": 1}, {"points": "ten", "name": "X"}, "flat"], "achievements": [
		{"goal": {"type": "kill"}},
		{"id": "a", "goal": {"type": "collect", "item": "slime_jelly"}},
		{"id": "b", "category": 5, "desc": 7, "points": 0, "zzz": 1, "goal": {"type": "level", "level": 3}},
		{"id": "c", "points": "ten", "goal": {"type": "quest", "kind": "main"}},
		{"id": "c", "goal": {"type": "kill"}},
		{"id": "d"},
		{"id": "p0", "points": 0, "goal": {"type": "loot", "item": "nope"}},
		{"id": "k", "goal": {"type": "quest", "kind": "epic"}},
		{"id": "k2", "goal": {"type": "quest", "kind": 9}},
		"junk",
	]})
	AchievementDB._loaded = true
	e = AchievementDB.errors
	gap = _missing(e, [
		"配置文件里有不认识的字段 'extra'", "stages[2] 里有不认识的字段 'zzz'", "stages[3] 的 points 要是 >= 0 的整数", "stages[4] 不是一个对象", "stages 的第一档的 points 要是 0",
		"achievements 里的一项要有 id", "这里的目标不能是 collect", "成就 'a': 没有合格的条件", "成就 'b' 里有不认识的字段 'zzz'", "成就 'b' 的 category 要是一段文字",
		"成就 'b' 的 desc 要是一段文字", "成就 'b' 的 points 要是 >= 1 的整数", "成就 'c' 的 points 要是 >= 1 的整数", "成就 'c': id 重复了", "成就 'd' 的 goal 不是一个对象",
		"成就 'd': 没有合格的条件", "achievements 里的一项不是一个对象", "stages[2] 的 points(50)要比前一档大",
		"成就 'p0' 的 points 要是 >= 1 的整数", "成就 'p0' 的 goal 的 item 要是道具表里的 id", "成就 'k' 的 goal 的 kind 只能是", "成就 'k2' 的 goal 的 kind 要是一段文字",
	])
	var ab := AchievementDB.achievement("b")
	var ac := AchievementDB.achievement("c")
	var ach_read := AchievementDB.achievements().size() == 5 and ab != null and ac != null and AchievementDB.stages().size() == 3 and AchievementDB.stages()[0].points == 0 and AchievementDB.stages()[0].name == "Unranked"
	if ach_read:
		ach_read = ab.points == 1 and ab.display_name == "b" and ab.category == "" and ab.desc == "" and ab.goal.level == 3 and ac.points == 1 and ac.goal.id == "main" and AchievementDB.categories().is_empty() \
			and AchievementDB.stage_for(29) == 0 and AchievementDB.stage_for(30) == 1 and AchievementDB.stage_for(50) == 2 and AchievementDB.stages()[2].name == "50" \
			and AchievementDB.achievement("p0").points == 1 and AchievementDB.achievement("p0").goal.id == "" and AchievementDB.achievement("k").goal.id == ""
	_check(e.size() == 26 and gap == "" and QuestDB.errors.is_empty(), "ACHIEVEMENTS CONFIG: every problem of the achievement table is reported (expected 26, %d reported), and the ones found while checking its goals belong to it alone  %s %s" % [e.size(), gap, str(QuestDB.errors)])
	_check(ach_read, "ACHIEVEMENTS CONFIG: an achievement without id, with a duplicate id, with a goal quests may not use or without a usable goal is dropped; broken fields fall back (1 point, no category); a stage list not starting at 0 gets an 'Unranked' stage in front")
	# stages / achievements 不是数组: 各报一条, 当成空的(照样补一档 0 点的)
	AchievementDB._reset()
	AchievementDB.quiet = true
	AchievementDB._parse({"stages": "x", "achievements": "y"})
	AchievementDB._loaded = true
	_check(AchievementDB.errors == PackedStringArray(["配置文件的 stages 不是一个数组(称号的档, 按点数升序): 'x'", "配置文件的 achievements 不是一个数组: 'y'"])
		and AchievementDB.stages().size() == 1 and AchievementDB.achievements().is_empty(), "ACHIEVEMENTS CONFIG: stages / achievements that are not arrays are reported and count as empty  [%s]" % str(AchievementDB.errors))
	AchievementDB._reset()
	AchievementDB.quiet = false
	AchievementDB.ensure_loaded()
	_check(AchievementDB.errors.is_empty() and AchievementDB.achievements().size() == 12 and AchievementDB.stages().size() == 4, "ACHIEVEMENTS CONFIG: the real table loads again after the broken one")

	# --- world.json 的 unlock.quests: 写坏了报出来, 不认识的任务丢掉并报错(世界地图把每一条解锁条件交给任务表查)
	WorldDB._reset()
	var broken_world := {
		"difficulties": [{"id": "normal", "name": "Normal"}],
		"regions": [{"id": "r", "name": "R", "unlock": {"quests": "tower_pass"}, "dungeons": [
			{"id": "d1", "name": "D1", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"level": 2, "quests": ["tower_pass", "nope", "nope", 5, ""]}},
			{"id": "d2", "name": "D2", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"quests": []}},
			{"id": "d3", "name": "D3", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "unlock": {"quests": ["tower_pass"]}},
		]}],
	}
	WorldDB._parse(broken_world)
	WorldDB._loaded = true
	e = WorldDB.errors
	gap = _missing(e, ["区域 'r' 的 unlock.quests 要是一个数组", "地牢 'd1' 的 unlock.quests 里的一项要是任务的 id", "地牢 'd1' 的 unlock.quests 里有不认识的任务 'nope'"])
	var d1 := WorldDB.dungeon("d1")
	_check(e.size() == 4 and gap == "" and d1 != null and d1.unlock != null and d1.unlock.level == 2 and d1.unlock.quests == ["tower_pass"] and WorldDB.dungeon("d2").unlock == null \
		and WorldDB.dungeon("d3").unlock != null and WorldDB.dungeon("d3").unlock.level == 0 and WorldDB.dungeon("d3").unlock.quests == ["tower_pass"] and WorldDB.dungeon("d3").unlock.is_empty() == false,
		"QUESTS CONFIG: unlock.quests must be an array of quest ids (duplicates collapse, junk is reported); an unknown quest is dropped with an error - left in, its region could never open  %s" % gap)
	WorldDB._reset()
	WorldDB.ensure_loaded()
	_check(WorldDB.errors.is_empty() and WorldDB.area("strum").unlock.quests == ["tower_pass"], "QUESTS CONFIG: the real world map loads again, its quest condition intact")
	# --- 世界地图先读、任务表后读: 世界地图读完的时候任务表还空着, 不认识的任务这时查不出来(先不报); 任务表读完了替它查一遍, 错还是记在世界地图那里
	QuestDB._reset()
	WorldDB._reset()
	WorldDB._parse(broken_world)
	WorldDB._loaded = true
	var early: bool = WorldDB.errors.size() == 3 and WorldDB.dungeon("d1").unlock.quests == ["tower_pass", "nope"]
	QuestDB.quiet = true
	QuestDB._parse({"quests": [{"id": "tower_pass", "giver": "guard", "objectives": [{"type": "kill"}]}]})
	QuestDB._loaded = true
	QuestDB.pull_world()   # 读配置的入口(ensure_loaded)读完替世界地图查一遍; 这里直接调 _parse, 要自己叫
	QuestDB.quiet = false
	var late: bool = WorldDB.errors.size() == 4 and WorldDB.dungeon("d1").unlock.quests == ["tower_pass"] and QuestDB.errors.is_empty()
	_check(early and late, "QUESTS CONFIG: when the world map is read before the quest table, an unknown quest in an unlock condition is not judged yet - the quest table checks the whole world map once it has been read  %s" % str(WorldDB.errors))
	WorldDB._reset()
	WorldDB.ensure_loaded()   # 先把世界地图换回真的: 任务表的目标要对着它查地牢
	QuestDB._reset()
	QuestDB.ensure_loaded()
	_check(QuestDB.errors.is_empty() and WorldDB.errors.is_empty() and QuestDB.quests().size() == 11, "QUESTS CONFIG: the real tables load again afterwards")
	# 查询函数自己读配置(不靠别的查询先读过)
	QuestDB._reset()
	var lazy: bool = QuestDB.has("slime_hunt")
	QuestDB._reset()
	lazy = lazy and QuestDB.quests().size() == 11
	AchievementDB._reset()
	lazy = lazy and AchievementDB.stages().size() == 4
	AchievementDB._reset()
	lazy = lazy and AchievementDB.has("slayer_1")
	AchievementDB._reset()
	lazy = lazy and AchievementDB.achievements().size() == 12 and AchievementDB.stage_for(30) == 1 and AchievementDB.stage_for(150) == 3
	_check(lazy and QuestDB.errors.is_empty() and AchievementDB.errors.is_empty(), "QUESTS CONFIG: has() / quests() / achievements() load their table themselves")

	# --- towns.json: 只有 NPC 能写 npc, 一个城镇里不能重, 不能是空的 / 不是文字
	e = _town_errors({"towns": [{"id": "t", "places": [{"id": "a", "props": [
		{"kind": "npc", "at": [5, 6], "label": "One", "npc": "one"},
		{"kind": "npc", "at": [5, 6], "label": "Two", "npc": "one"},
		{"kind": "npc", "at": [5, 6], "label": "Three", "npc": ""},
		{"kind": "tree", "at": [5, 6], "npc": "four"},
		{"kind": "npc", "at": [5, 6], "label": "Five", "npc": 7},
	]}]}]})
	gap = _missing(e, ["npc 'one' 这个城镇里已经有别的 NPC 用了", "npc 要是一段不为空的文字", "摆设[3](tree): 只有 NPC 能写 npc"])
	var props := TownDB.town("t").place_at(Vector2i.ZERO).props
	var npc_ok: bool = props.size() == 5 and props[0].get("npc", "") == "one" and not props[1].has("npc") and not props[2].has("npc") and not props[3].has("npc") and not props[4].has("npc")
	_check(e.size() == 4 and gap == "" and npc_ok, "QUESTS CONFIG: an NPC's id is only for NPCs, once per town, a non-empty text; a broken one counts as not written  %s" % gap)
	TownDB._reset()
	TownDB.ensure_loaded()
	_check(TownDB.errors.is_empty() and TownDB.has_npc("merchant") and not TownDB.has_npc("one"), "QUESTS CONFIG: the real town loads again")
	# 摆设建出来的时候: 店员能说话, 别的不能(进城之后由 Game 每帧按人物的任务日志刷); 没写 npc 的摆设 npc 是空的
	var holder := Node2D.new()
	add_child(holder)
	var keeper_prop := Prop.make({"kind": "npc", "at": Vector2(5, 6), "label": "Keeper", "shop": "general_store"})
	var plain_prop := Prop.make({"kind": "npc", "at": Vector2(5, 6), "label": "Guard"})
	holder.add_child(keeper_prop)
	holder.add_child(plain_prop)
	var born_talkable: bool = keeper_prop.talkable and not plain_prop.talkable and keeper_prop.npc == "" and plain_prop.npc == "" and plain_prop.quest_mark == QuestLog.Mark.NONE
	holder.queue_free()
	_check(born_talkable, "QUESTS CONFIG: a prop that keeps a shop can be talked to from the moment it exists; other NPCs wait for the quest log to say so")

# ---------------------------------------------------------------- 任务 / 成就: 规则
## 任务日志的规则: 接 / 进度(接了之后才算)/ 交(拿走收集的东西、发奖)/ 放弃 / 追踪 / 每日 / 过了等级的主线和"完成过去的任务" / 同时接着的上限;
## 成就的达成、成就点、称号换档
func _test_quests_rules() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var quests := player.quests
	var accepted: Array = []
	var completed: Array = []
	var achieved: Array = []
	var stages: Array = []
	var gained := [0]
	quests.quest_accepted.connect(func(id: String) -> void: accepted.append(id))
	quests.quest_completed.connect(func(id: String, _rewards: Dictionary) -> void: completed.append(id))
	quests.achievement_unlocked.connect(func(a: AchievementDef) -> void: achieved.append(a.id))
	quests.stage_changed.connect(func(stage: int) -> void: stages.append(stage))
	player.exp_gained.connect(func(amount: int) -> void: gained[0] += amount)
	var changes := [0]
	quests.changed.connect(func() -> void: changes[0] += 1)
	var ids := func(list: Array[QuestDef]) -> PackedStringArray:
		var out: PackedStringArray = []
		for q in list:
			out.append(q.id)
		return out
	var hunt := QuestDB.quest("slime_hunt")
	var report := QuestDB.quest("trail_report")
	var gel := QuestDB.quest("gel_for_the_smith")
	var crates := QuestDB.quest("smash_crates")
	var tusk := QuestDB.quest("boss_tusk")
	var sweep := QuestDB.quest("ruins_sweep")
	var permit := QuestDB.quest("tower_pass")
	var inv := player.inventory

	# --- 新人物: 什么都没接、没完成过、没有计数、没有成就; 能接的在谁那儿
	_check(quests.active.is_empty() and quests.done.is_empty() and quests.counters.is_empty() and quests.achieved.is_empty() and quests.points == 0 and quests.stage() == 0 and quests.tracked().is_empty()
		and quests.active_list().is_empty() and quests.completed_list().is_empty() and quests.past_quests(player).is_empty() and quests.progress("nope", player).is_empty() and not quests.is_done("slime_hunt")
		and quests.times_done("slime_hunt") == 0 and quests.is_ready(null, player) == false,
		"QUESTS: a new character has no quests in progress, none done, no counters and no achievements")
	var found: bool = ids.call(quests.available_at("merchant", 1)) == PackedStringArray(["slime_hunt"]) and ids.call(quests.available_list(1)) == PackedStringArray(["slime_hunt", "smash_crates"]) \
		and quests.available_at("guard", 1).is_empty() and quests.available_at("nobody", 1).is_empty() \
		and ids.call(quests.available_list(2)) == PackedStringArray(["slime_hunt", "gel_for_the_smith", "smash_crates"]) \
		and ids.call(quests.available_list(3)) == PackedStringArray(["slime_hunt", "gel_for_the_smith", "smash_crates", "boss_tusk"])
	_check(found and quests.npc_mark("merchant", player) == QuestLog.Mark.AVAILABLE and quests.npc_mark("gatekeeper", player) == QuestLog.Mark.AVAILABLE and quests.npc_mark("guard", player) == QuestLog.Mark.NONE
		and quests.npc_mark("blacksmith", player) == QuestLog.Mark.NONE and quests.npc_mark("north_guard", player) == QuestLog.Mark.NONE and quests.npc_mark("nobody", player) == QuestLog.Mark.NONE
		and quests.has_business("merchant", player) and not quests.has_business("guard", player),
		"QUESTS: what can be taken now and where from - a new character finds the merchant's and the gatekeeper's quests; the smith's waits for Lv.2, the guard's for Lv.3 and the line before it; NPCs with a quest wear the gold mark")
	_check(quests.can_accept(null, 1) == "No such quest" and quests.can_accept(report, 1) == "Complete Slime Hunt first" and quests.can_accept(gel, 1) == "Requires Lv.2" and quests.can_accept(hunt, 1) == ""
		and not quests.accept(null, 1) and not quests.accept(gel, 1) and accepted.is_empty() and quests.complete("nope", player) == "No such quest",
		"QUESTS: why a quest cannot be taken - no such quest, the one before it is not done, the level is too low; taking it then does nothing")

	# --- 接: 进度从现在开始数(接之前打的不算); 主线接上就追踪; 目标够了才能交
	var slain := func(id: String, rank: String, n: int) -> void:   # 照 Game 的记法: 怪死了记三种
		quests.note_all(["kill:", "kill:" + id, "kill_rank:" + rank], n, player)
	slain.call("slime", "normal", 2)
	_check(quests.accept(hunt, 1) and not quests.accept(hunt, 1) and quests.active.has("slime_hunt") and accepted == ["slime_hunt"] and quests.can_accept(hunt, 1) == "Already accepted"
		and quests.tracked() == ["slime_hunt"] and quests.progress("slime_hunt", player) == PackedInt32Array([0]) and quests.count("kill:slime") == 2 and quests.progress("nope", player).is_empty(),
		"QUESTS: taking a quest starts its progress from now (kills before it do not count); a main quest is tracked from the start; it cannot be taken twice")
	_check(not quests.is_ready(hunt, player) and quests.complete("slime_hunt", player) == "Objectives not met" and completed.is_empty() and quests.active.has("slime_hunt")
		and quests.complete("slime_hunt", null) == "Objectives not met",
		"QUESTS: a quest whose goals are not met cannot be turned in - nothing changes")
	slain.call("slime", "normal", 2)
	slain.call("ogre", "normal", 1)
	_check(quests.progress("slime_hunt", player) == PackedInt32Array([2]) and quests.progress_of(hunt, 0, player) == 2 and not quests.is_ready(hunt, player) and quests.npc_mark("merchant", player) == QuestLog.Mark.PROGRESS
		and quests.count("kill:") == 5 and quests.count("kill:ogre") == 1 and ids.call(quests.pending_at("merchant", player)) == PackedStringArray(["slime_hunt"]) and quests.ready_at("merchant", player).is_empty(),
		"QUESTS: progress is what happened since the quest was taken (2 of 3 slimes); other monsters only feed the lifetime counters; its giver shows the grey mark meanwhile")
	var noted := int(changes[0])
	quests.note("kill:slime", 0, player)
	quests.note_all(["kill:slime"], 0, player)
	var still_two := quests.count("kill:slime") == 4 and int(changes[0]) == noted
	slain.call("slime", "normal", 1)
	var gold0 := inv.gold
	var level0 := player.level
	var no_one: bool = quests.is_ready(hunt, player) and quests.complete("slime_hunt", null) == I18n.t("Objectives not met") and quests.active.has("slime_hunt") and completed.is_empty()
	_check(no_one and still_two and quests.is_ready(hunt, player) and quests.complete("slime_hunt", player) == "" and not quests.active.has("slime_hunt") and completed == ["slime_hunt"]
		and quests.is_done("slime_hunt") and quests.times_done("slime_hunt") == 1 and gained[0] == 60 and inv.gold == gold0 + 30 and quests.can_accept(hunt, 1) == "Already completed" and quests.tracked().is_empty()
		and ids.call(quests.completed_list()) == PackedStringArray(["slime_hunt"]) and not quests.accept(hunt, player.level) and player.level == level0 + 1 and accepted.size() == 1,
		"QUESTS: turning a quest in grants its exp (enough for a level here) and gold, marks it done for good, takes it off the tracker and the list; a finished quest cannot be taken again")

	# --- 两个目标的: 都够了才能交; 回另一个 NPC 那儿交, 头顶的记号换成能交的
	_check(quests.can_accept(report, player.level) == "" and ids.call(quests.available_at("merchant", player.level)) == PackedStringArray(["trail_report"]),
		"QUESTS: the next quest of the line opens up once the one before it is done")
	quests.accept(report, player.level)
	player.gain_exp(60)   # 本例不进房，补上温室四次清房的经验
	quests.note("clear:forest_trail", 1, player)
	_check(quests.progress("trail_report", player) == PackedInt32Array([1, 0]) and not quests.is_ready(report, player) and quests.complete("trail_report", player) == "Objectives not met"
		and quests.npc_mark("guard", player) == QuestLog.Mark.PROGRESS and ids.call(quests.pending_at("guard", player)) == PackedStringArray(["trail_report"]) and quests.ready_at("guard", player).is_empty()
		and quests.npc_mark("merchant", player) == QuestLog.Mark.PROGRESS,
		"QUESTS: a quest with two goals needs both - clearing the dungeon alone leaves the report to give; the guard to report to shows the grey mark meanwhile")
	quests.note("talk:guard", 1, player)
	var potions := inv.count_of("potion_hp_small")
	_check(quests.is_ready(report, player) and quests.npc_mark("guard", player) == QuestLog.Mark.READY and ids.call(quests.ready_at("guard", player)) == PackedStringArray(["trail_report"])
		and quests.ready_at("merchant", player).is_empty() and quests.available_at("guard", player.level).is_empty() and quests.ready_at("nobody", player).is_empty()
		and quests.pending_at("guard", player).is_empty() and quests.npc_mark("merchant", player) == QuestLog.Mark.PROGRESS and quests.complete("trail_report", player) == ""
		and quests.npc_mark("merchant", player) == QuestLog.Mark.NONE and completed == ["slime_hunt", "trail_report"] and inv.count_of("potion_hp_small") == potions + 2
		and inv.gold == gold0 + 110 and gained[0] == 130 and player.level == 3 and player.exp == 0
		and quests.can_accept(report, player.level) == "Already completed" and achieved == ["trail_blazer"] and quests.points == 10,
		"QUESTS: talking to the guard finishes its goal - the guard shows the gold question mark and it is turned in there for exp, gold and items; the first dungeon cleared is an achievement worth 10 points")

	# --- 自动完成的: 和别的任务一样地接, 等目标
	_check(quests.accept(tusk, player.level) and not quests.is_ready(tusk, player), "QUESTS: a quest that completes on its own is taken like any other and waits for its goal")

	# --- 收集: 看现在的物品栏, 交成了拿走; 重复的交了马上能再接(开局礼包里带着的史莱姆果冻先拿走, 从 0 数起)
	var jelly := inv.count_of("slime_jelly")
	inv.take_items("slime_jelly", jelly)
	jelly = 0
	_check(quests.accept(gel, player.level) and quests.progress("gel_for_the_smith", player) == PackedInt32Array([0]) and not quests.is_ready(gel, player)
		and quests.npc_mark("blacksmith", player) == QuestLog.Mark.PROGRESS and not quests.tracked().has("gel_for_the_smith"),
		"QUESTS: a collect quest counts what is in the inventory now; quests off the main line are not tracked unless asked")
	_check(ids.call(quests.active_list()) == PackedStringArray(["gel_for_the_smith", "boss_tusk"]) and quests.tracked().is_empty(),
		"QUESTS: quests in progress are listed in the table's order, not in the order they were taken (the tusk quest was taken first)")
	inv.add(ItemDB.item("slime_jelly"), 3)
	_check(quests.progress("gel_for_the_smith", player) == PackedInt32Array([3]) and quests.is_ready(gel, player) and quests.npc_mark("blacksmith", player) == QuestLog.Mark.READY
		and quests.complete("gel_for_the_smith", player) == "" and inv.count_of("slime_jelly") == jelly and inv.gold == gold0 + 150 and quests.times_done("gel_for_the_smith") == 1
		and quests.can_accept(gel, player.level) == "" and quests.npc_mark("blacksmith", player) == QuestLog.Mark.AVAILABLE,
		"QUESTS: turning in a collect quest takes the items and can be repeated at once - the giver shows the exclamation mark again")

	# --- keep = 只看不拿; 奖励的道具放不下交不了
	var keep_goal := QuestDB.parse_goal({"type": "collect", "item": "slime_jelly", "count": 1, "keep": true}, "test", QuestGoal.QUEST_TYPES)
	var tmp := QuestDef.new()
	tmp.id = "tmp_keep"
	tmp.display_name = "Keep It"
	tmp.giver = "merchant"
	tmp.goals.append(keep_goal)
	var bulky := QuestDef.new()
	bulky.id = "tmp_bulky"
	bulky.display_name = "Bulky"
	bulky.giver = "merchant"
	bulky.goals.append(QuestDB.parse_goal({"type": "talk", "npc": "guard"}, "test", QuestGoal.QUEST_TYPES))
	bulky.rewards = QuestDB.parse_rewards({"items": [{"id": "training_sword", "count": 50}]}, "test")
	QuestDB._quests.append(tmp)
	QuestDB._quests.append(bulky)
	inv.add(ItemDB.item("slime_jelly"), 1)
	var kept := keep_goal.keep and quests.accept(tmp, player.level) and quests.is_ready(tmp, player) and quests.complete("tmp_keep", player) == "" and inv.count_of("slime_jelly") == jelly + 1
	var bulky_ok := quests.accept(bulky, player.level)
	if bulky_ok:
		quests.note("talk:guard", 1, player)
		bulky_ok = quests.is_ready(bulky, player) and quests.complete("tmp_bulky", player) == "Inventory full" and not quests.is_done("tmp_bulky") and quests.active.has("tmp_bulky") and quests.abandon("tmp_bulky")
	_check(kept and bulky_ok and not quests.abandon("tmp_bulky"), "QUESTS: a goal marked keep only looks at the items (they stay); when the reward items do not fit the inventory the quest cannot be turned in and nothing changes")
	QuestDB._quests.erase(tmp)
	QuestDB._quests.erase(bulky)

	# --- 自动完成的: 目标够了当场交、发奖(不用回 NPC 那儿)
	slain.call("ogre", "boss", 1)
	_check(completed == ["slime_hunt", "trail_report", "gel_for_the_smith", "tmp_keep", "boss_tusk"] and not quests.active.has("boss_tusk") and quests.count("kill_rank:boss") == 1 and gained[0] == 145
		and quests.can_accept(tusk, player.level) == "Already completed" and inv.count_of("iron_scrap") == 2 and player.level == 3 and player.exp == 15,
		"QUESTS: when the goal of such a quest is met it is completed on the spot - the full reward granted immediately, marked done, no NPC needed")

	# --- 每日: 当天交过了就不能再接, 过了一个重置日(本地时间 6 点)又能接。钟拨到固定的时刻: 凌晨 3 点交的, 早上 5:59 还算同一天, 6 点才是新的一天
	var at_time := func(day: int, hour: int, minute: int) -> float:   # 这台机器本地时间 2026-12-<day> hour:minute 的 Unix 秒
		return _local_time(2026, 12, day, hour, minute)
	QuestLog.clock = at_time.call(6, 3, 0)
	var day0 := quests.today()
	var mp_before := inv.count_of("potion_mp_small")
	quests.accept(crates, player.level)
	quests.note("break:", 4, player)
	var waiting := quests.active.has("smash_crates") and not quests.is_done("smash_crates")
	quests.note_all(["break:", "break:barrel"], 1, player)   # 照 Game 的记法: 打碎了记两种
	QuestLog.clock = at_time.call(6, 5, 59)
	var same_day := quests.today() == day0 and quests.can_accept(crates, player.level) == "Come back tomorrow"
	QuestLog.clock = at_time.call(6, 6, 0)
	var tomorrow := quests.can_accept(crates, player.level) == "" and quests.today() == day0 + 1 and quests.today() == QuestDB.reset_day(QuestLog.now())
	QuestLog.clock = -1.0   # 换回真的时钟(现在是哪一天看机器, 所以下面不再问这个任务今天交过没有, 只问"今天"是按真的时钟算的)
	# 两次读系统时间差着几个微秒(连着读两次只有九成多相等): 比"差不到一秒", 别用 ==
	var real_now := Time.get_unix_time_from_system()
	var real_today := absf(QuestLog.now() - real_now) < 1.0 and quests.today() == QuestDB.reset_day(real_now)
	_check(waiting and same_day and completed.has("smash_crates") and quests.count("break:") == 5 and quests.count("break:barrel") == 1 and int(quests.done_day.get("smash_crates", -1)) == day0
		and tomorrow and not quests.is_past(crates, player) and real_today \
		and quests.times_done("smash_crates") == 1 and completed.count("smash_crates") == 1 and inv.count_of("potion_mp_small") == mp_before + 1,
		"QUESTS: a daily quest completes on its own and is then done for the day - still that day at 5:59 the next morning; after the 6:00 reset it can be taken again; back on the real clock today is the machine's day")
		# 接着的两条把钟拨回那个 5:59: 这一个每日任务算"今天交过了"(真的时钟是哪一天看机器, 不能拿来考这个)
	QuestLog.clock = at_time.call(6, 5, 59)

	# --- 同时接着的上限: 所有的 / 主线以外的
	QuestDB.max_active = 1
	var noted2 := int(changes[0])
	quests.accept(gel, player.level)
	_check(quests.active.size() == 1 and quests.can_accept(sweep, player.level) == "At most 1 quests at a time" and not quests.accept(sweep, player.level) and int(changes[0]) == noted2 + 1,
		"QUESTS: at most N quests at a time - one more is refused with the reason; taking one is a change the UI and the save hear about")
	inv.add(ItemDB.item("slime_jelly"), 3)
	quests.complete("gel_for_the_smith", player)
	QuestDB.max_active = 30
	QuestDB.max_side_active = 0
	_check(quests.active.is_empty() and quests.can_accept(gel, player.level) == "At most 0 quests other than the main line at a time" and not quests.accept(gel, player.level)
		and quests.can_accept(sweep, player.level) == "" and quests.can_accept(crates, player.level) == "Come back tomorrow",
		"QUESTS: at most N quests off the main line at a time (the main line is not counted there)")
	QuestLog.clock = -1.0
	QuestDB.max_side_active = 1
	var liner := QuestDef.new()
	liner.id = "tmp_liner"
	liner.display_name = "Liner"
	liner.giver = "merchant"
	liner.kind = QuestDef.Kind.MAIN
	QuestDB._quests.append(liner)
	var main_free: bool = quests.accept(liner, player.level) and quests.active.size() == 1 and quests.can_accept(gel, player.level) == ""
	quests.abandon("tmp_liner")
	QuestDB._quests.pop_back()
	QuestDB.max_side_active = 20
	_check(main_free, "QUESTS: a main quest in progress leaves the slots for quests off the main line alone")

	# --- 到了几级的目标看人物现在的等级: 升级让任务日志再看一遍
	var climb := QuestDef.new()
	climb.id = "tmp_climb"
	climb.display_name = "Climb"
	climb.giver = "merchant"
	climb.kind = QuestDef.Kind.MAIN
	climb.level = player.level   # 不然它算"过了等级"的主线, 不看目标就能交
	climb.goals.append(QuestDB.parse_goal({"type": "talk", "npc": "blacksmith"}, "test", QuestGoal.QUEST_TYPES))
	climb.goals.append(QuestDB.parse_goal({"type": "level", "level": player.level + 1}, "test", QuestGoal.QUEST_TYPES))
	QuestDB._quests.append(climb)
	quests.accept(climb, player.level)
	quests.note("talk:blacksmith", 1, player)
	quests.check(player)
	var stuck := quests.progress("tmp_climb", player) == PackedInt32Array([1, player.level]) and not quests.is_ready(climb, player)
	level0 = player.level
	player.gain_exp(CharacterDB.exp_to_next(level0) - player.exp)
	var reached := player.level == level0 + 1 and quests.is_ready(climb, player)
	quests.complete("tmp_climb", player)
	QuestDB._quests.erase(climb)
	_check(stuck and reached, "QUESTS: a 'reach Lv.N' goal follows the character's level - the level-up that reaches it makes the quest ready (the quest log is checked on level-up)")
	var books := inv.count_of("book_sp")
	quests.accept(sweep, player.level)
	slain.call("ogre", "normal", 2)
	var no_ogres := not quests.is_ready(sweep, player)
	quests.note("clear:thunder_ruins", 1, player)
	_check(no_ogres and quests.is_ready(sweep, player) and quests.complete("ruins_sweep", player) == "" and inv.count_of("book_sp") == books + 1 and quests.can_accept(permit, player.level) == "",
		"QUESTS: a quest with a clear goal and a level goal is ready when both are met; its item reward lands in the inventory; the next main quest opens up")

	# --- 放弃：一般任务进度从头数；章节里的真实通关记录保留。
	var contract := QuestDef.new()
	contract.id = "tmp_barrels"
	contract.giver = "merchant"
	contract.goals.append(QuestDB.parse_goal({"type": "break", "breakable": "barrel", "count": 2}, "test", QuestGoal.QUEST_TYPES))
	QuestDB._quests.append(contract)
	quests.accept(contract, player.level)
	quests.note("break:barrel", 1, player)
	var halfway := quests.progress(contract.id, player) == PackedInt32Array([1])
	var fresh := quests.abandon(contract.id) and quests.accept(contract, player.level) and quests.progress(contract.id, player) == PackedInt32Array([0])
	quests.abandon(contract.id)
	QuestDB._quests.erase(contract)
	quests.accept(permit, player.level)
	_check(halfway and fresh and not quests.abandon("nope") and quests.abandon("tower_pass") and not quests.active.has("tower_pass") and not quests.is_done("tower_pass") and quests.tracked().is_empty()
		and quests.accept(permit, player.level) and quests.progress("tower_pass", player)[0] == 0 and quests.can_accept(permit, player.level) == "Already accepted",
		"QUESTS: abandoning resets counted break progress and untracks an unfinished main quest")

	# --- 追踪: 主线接上就追踪, 最多 track_max 个
	var mains: Array[QuestDef] = []
	for i in 3:
		var q := QuestDef.new()
		q.id = "tmp_main%d" % i
		q.display_name = "Tmp %d" % i
		q.giver = "merchant"
		q.kind = QuestDef.Kind.MAIN
		q.goals.append(QuestDB.parse_goal({"type": "kill", "count": 1}, "test", QuestGoal.QUEST_TYPES))
		QuestDB._quests.append(q)
		mains.append(q)
	var tracking := quests.tracked() == ["tower_pass"]
	for q in mains:
		quests.accept(q, player.level)
	tracking = tracking and quests.tracked() == ["tower_pass", "tmp_main0", "tmp_main1"] and not quests.track("tmp_main2", true) and not quests.track("nope", true) and quests.track("tower_pass", false)
	tracking = tracking and quests.track("tmp_main2", true) and quests.tracked() == ["tmp_main0", "tmp_main1", "tmp_main2"] and quests.track("tmp_main0", false) and quests.track("tmp_main0", false)
	tracking = tracking and quests.tracked() == ["tmp_main1", "tmp_main2"] and quests.track("tmp_main0", false) and quests.tracked() == ["tmp_main1", "tmp_main2"]
	for q in mains:
		quests.abandon(q.id)
		QuestDB._quests.erase(q)
	quests.abandon("tower_pass")
	_check(tracking and quests.tracked().is_empty() and quests.active.is_empty(), "QUESTS: main quests are tracked as they are taken, up to the tracker's size; Track / Untrack swap them within that limit")

	# --- 成就: 看的是终身的计数(接不接任务都算), 达成了给成就点、发奖; 分到了下一档发 stage_changed
	var kills := quests.count("kill:")
	var g0: int = gained[0]
	var ninth := kills == 9   # 到这里一辈子打死了 9 只(接之前 2、任务里 4、Boss 1、废墟里 2)
	quests.note("kill:", 10 - kills, player)
	var first: bool = ninth and achieved == ["trail_blazer", "slayer_1"] and quests.achieved.has("slayer_1") and quests.points == 20 and stages.is_empty() and quests.stage() == 0 and gained[0] == g0 + 5
	slain.call("ogre", "boss", 2)
	_check(first and achieved == ["trail_blazer", "slayer_1", "boss_slayer"] and quests.points == 40 and stages == [1] and quests.stage() == 1
		and quests.achievement_progress(AchievementDB.achievement("slayer_2"), player) == 12 and quests.achievement_progress(AchievementDB.achievement("boss_slayer"), player) == 3,
		"ACHIEVEMENTS: the tenth monster of the character's life unlocks an achievement - 10 points and its exp; three bosses bring the total to 40, over the first stage: the title changes to Adventurer")
	slain.call("ogre", "boss", 1)
	slain.call("slime", "normal", 1)
	level0 = player.level
	var need := -player.exp
	for l in range(level0, 10):
		need += CharacterDB.exp_to_next(l)
	player.gain_exp(need)
	_check(achieved.size() == 4 and stages == [1] and player.level == 10 and achieved == ["trail_blazer", "slayer_1", "boss_slayer", "level_10"] and quests.points == 70 and quests.stage() == 1
		and quests.achievement_progress(AchievementDB.achievement("level_10"), player) == 10,
		"ACHIEVEMENTS: counters past a reached goal unlock nothing more; reaching Lv.10 unlocks the level achievement (70 points, still short of the next stage)")

	# --- 过了等级的主线: 不看目标就能交; "完成过去的任务"把它完成掉(收集的东西不拿)
	quests.accept(permit, player.level)
	jelly = inv.count_of("slime_jelly")
	_check(not quests.is_ready(permit, player) and ids.call(quests.past_quests(player)) == PackedStringArray(["tower_pass"]) and quests.is_past(hunt, player) and not quests.is_past(gel, player)
		and not quests.is_past(report, null) and not quests.is_past(null, player) and quests.complete("tower_pass", player) == "Objectives not met" and quests.catch_up(player) == 1 and inv.count_of("slime_jelly") == jelly and quests.catch_up(player) == 0,
		"QUESTS: chapter level alone cannot hand in a quest; explicit catch-up still works once and does not take materials")
	await _drop(main)

	# --- 新人物直接是 10 级: 整条主线都过了等级, 一次完成掉(按等级、配置里的顺序), 不用先接着
	main = await _spawn()
	game = _game(main)
	player = _player(main)
	quests = player.quests
	var order: Array = []
	gained = [0]
	var stages2: Array = []
	var achieved2: Array = []
	quests.quest_completed.connect(func(id: String, _rewards: Dictionary) -> void: order.append(id))
	player.exp_gained.connect(func(amount: int) -> void: gained[0] += amount)
	quests.stage_changed.connect(func(stage: int) -> void: stages2.append(stage))
	quests.achievement_unlocked.connect(func(a: AchievementDef) -> void: achieved2.append(a.id))
	player.level = 10
	gold0 = player.inventory.gold
	potions = player.inventory.count_of("potion_hp_small")
	books = player.inventory.count_of("book_sp")
	# 表的末尾临时补一个 2 级的主线: 排在 1 级的两个后面、3 级的那个前面(按等级排, 不按它在表里的位置)
	var late := QuestDef.new()
	late.id = "late_main"
	late.kind = QuestDef.Kind.MAIN
	late.level = 2
	QuestDB._quests.append(late)
	var late_ok: bool = ids.call(quests.past_quests(player)) == PackedStringArray(["slime_hunt", "trail_report", "late_main", "ruins_sweep", "tower_pass"])
	QuestDB._quests.pop_back()
	_check(late_ok and ids.call(quests.past_quests(player)) == PackedStringArray(["slime_hunt", "trail_report", "ruins_sweep", "tower_pass"]) and quests.active.is_empty() and not quests.is_past(gel, player),
		"QUESTS: at Lv.10 the whole main line is past - listed by level, then in the table's order (a lower-level quest appended at the end of the table is not listed last); quests off the main line never are")
	_check(quests.catch_up(player) == 4 and order == ["slime_hunt", "trail_report", "ruins_sweep", "tower_pass"] and gained[0] == 185 and player.inventory.gold == gold0 + 560
		and player.inventory.count_of("potion_hp_small") == potions + 2 and player.inventory.count_of("book_sp") == books + 1 and quests.active.is_empty() and quests.past_quests(player).is_empty()
		and quests.count("quest:") == 4 and quests.count("quest:main") == 4 and quests.count("quest:side") == 0 and quests.catch_up(player) == 0 and quests.tracked().is_empty()
		and ids.call(quests.completed_list()) == PackedStringArray(["slime_hunt", "trail_report", "ruins_sweep", "tower_pass"]),
		"QUESTS: finishing the past quests completes them one by one with their rewards, taken or not; afterwards none is left and nothing is in progress")
	_check(achieved2 == ["level_10"] and quests.points == 30 and stages2 == [1] and quests.stage() == 1 and not quests.achieved.has("main_5"),
		"ACHIEVEMENTS: the level reached along the way unlocks its achievement - 30 points lift a fresh character to the first title stage")

	# --- 进度不超过要多少; 没接着的不算能交(东西再多也不算)、也不能交(没传人物也交不了); 没人看的时候 collect / level 按 0 算; level 的那一行写要到几级;
	#     能交的和能接的同时有, NPC 头顶是"能交"; 可重复的任务完成过几次照实记
	player.inventory.add(ItemDB.item("slime_jelly"), 10)
	var gel_now := QuestDB.quest("gel_for_the_smith")
	var sweep_goals := QuestDB.quest("ruins_sweep").goals
	var jelly_now: int = player.inventory.count_of("slime_jelly")
	var gold_now: int = player.inventory.gold
	var turns := quests.times_done("gel_for_the_smith")
	var capped: bool = not quests.active.has("gel_for_the_smith") and not quests.is_ready(gel_now, player) and quests.progress_of(gel_now, 0, null) == 0 \
		and quests.complete("gel_for_the_smith", null) == I18n.t("No such quest") and quests.accept(gel_now, player.level) and quests.progress_of(gel_now, 0, player) == 3 \
		and quests.is_ready(gel_now, player) and quests.complete("gel_for_the_smith", null) == I18n.t("Objectives not met") and quests.times_done("gel_for_the_smith") == turns
	_check(capped and quests.progress_of(QuestDB.quest("ruins_sweep"), 1, null) == 0 and sweep_goals[1].need() == 4 and sweep_goals[1].progress_text(3) == "Reach  Lv.4   3 / 4" \
		and sweep_goals[0].progress_text(1) == "Clear  Hive Ruins   1 / 1",
		"QUESTS: progress never exceeds what a goal needs; a quest not taken cannot be turned in however many items are at hand, nor without the character; with nobody to look at, collect / level goals read 0; a goal's line reads 'do what  target   now / needed'")
	var later := QuestDef.new()
	later.id = "tmp_later"
	later.display_name = "Later"
	later.giver = "blacksmith"
	QuestDB._quests.append(later)
	player.inventory.quick[5] = ItemStack.new(ItemDB.item("slime_jelly"), 2)   # 快捷栏里先放着两个: 交任务先拿快捷栏里的
	var stock := [0]
	var on_change := func() -> void: stock[0] += 1
	player.inventory.changed.connect(on_change)
	var marks_ok: bool = quests.npc_mark("blacksmith", player) == QuestLog.Mark.READY and quests.can_accept(later, player.level) == "" \
		and quests.complete("gel_for_the_smith", player) == "" and quests.times_done("gel_for_the_smith") == turns + 1 and player.inventory.count_of("slime_jelly") == jelly_now - 1 and player.inventory.gold == gold_now + 40 \
		and player.inventory.quick[5] == null and int(stock[0]) >= 1 \
		and quests.npc_mark("blacksmith", player) == QuestLog.Mark.AVAILABLE
	QuestDB._quests.pop_back()
	var taken: int = player.inventory.take_items("slime_jelly", 1)
	var took := int(stock[0])
	player.inventory.take_items("slime_jelly", 0)
	player.inventory.changed.disconnect(on_change)
	player.inventory.add(ItemDB.item("slime_jelly"), 3)
	var twice: bool = quests.accept(gel_now, player.level) and quests.complete("gel_for_the_smith", player) == "" and quests.times_done("gel_for_the_smith") == turns + 2
	_check(twice, "QUESTS: a repeatable quest goes on counting its turns-in - turned in again it has been done twice")
	_check(marks_ok and taken == 1 and took >= 2 and player.inventory.quick[5] == null,
		"QUESTS: with a quest ready to turn in and another one to take at the same NPC the mark says 'ready to turn in'; a repeatable quest counts its turns-in and pays every time; what it collects goes from the quick bar first; taking items is a change the inventory tells about")

	# --- 交成了自己也看一眼成就(不等着下一次记一笔): 主线交到第 5 个, 当场达成
	var fifth := QuestDef.new()
	fifth.id = "tmp_fifth"
	fifth.display_name = "Fifth"
	fifth.giver = "merchant"
	fifth.kind = QuestDef.Kind.MAIN
	fifth.goals.append(QuestDB.parse_goal({"type": "talk", "npc": "guard"}, "test", QuestGoal.QUEST_TYPES))
	QuestDB._quests.append(fifth)
	var fifth_ok: bool = quests.accept(fifth, player.level)
	quests.note("talk:guard", 1, player)
	fifth_ok = fifth_ok and not quests.achieved.has("main_5") and quests.complete("tmp_fifth", player) == "" and quests.achieved.has("main_5") and quests.count("quest:main") == 5
	QuestDB._quests.pop_back()
	_check(fifth_ok, "ACHIEVEMENTS: turning in a quest checks the achievements itself - the fifth main quest unlocks its achievement on the spot")

	# --- 完成过去的任务: 有一个的奖励放不下就停在那一个(后面的也不完成), 替它接着的不算接着
	var blocker := QuestDef.new()
	blocker.id = "tmp_blocker"
	blocker.display_name = "Blocker"
	blocker.giver = "merchant"
	blocker.kind = QuestDef.Kind.MAIN
	blocker.goals.append(QuestDB.parse_goal({"type": "talk", "npc": "guard"}, "test", QuestGoal.QUEST_TYPES))
	blocker.rewards = QuestDB.parse_rewards({"items": [{"id": "training_sword", "count": 50}]}, "test")
	QuestDB._quests.append(blocker)
	QuestDB._quests.append(later)
	later.kind = QuestDef.Kind.MAIN
	later.rewards = {"gold": 5}
	gold_now = player.inventory.gold
	var stopped: bool = player.inventory.room_for(ItemDB.item("training_sword")) < 50 and quests.catch_up(player) == 0 and not quests.is_done("tmp_blocker") and not quests.is_done("tmp_later") \
		and player.inventory.gold == gold_now and quests.active.is_empty() and ids.call(quests.past_quests(player)) == PackedStringArray(["tmp_blocker", "tmp_later"])
	QuestDB._quests.pop_back()
	QuestDB._quests.pop_back()
	_check(stopped, "QUESTS: finishing past quests stops at the first one whose reward does not fit - the ones after it wait too, and the one it had to take for that is not left in progress")

	# --- 物品栏变了让任务日志再看一遍: 自己完成的收集任务, 东西够了当场交
	var gather := QuestDef.new()
	gather.id = "tmp_gather"
	gather.display_name = "Gather"
	gather.giver = "merchant"
	gather.kind = QuestDef.Kind.DAILY
	gather.auto = true
	gather.goals.append(QuestDB.parse_goal({"type": "collect", "item": "slime_jelly", "count": 3}, "test", QuestGoal.QUEST_TYPES))
	gather.rewards = {"gold": 7}
	QuestDB._quests.append(gather)
	gold_now = player.inventory.gold
	var gathered: bool = quests.accept(gather, player.level) and quests.active.has("tmp_gather")
	player.inventory.add(ItemDB.item("slime_jelly"), 1)
	gathered = gathered and quests.is_done("tmp_gather") and not quests.active.has("tmp_gather") and player.inventory.gold == gold_now + 7
	_check(gathered, "QUESTS: a change in the inventory makes the quest log look again - a quest that completes on its own is finished as soon as it has what it collects")
	QuestDB._quests.pop_back()

	# --- auto 的任务交成了一个, 可能让别的 auto 任务也够了(这里: 它的奖励让人物升了级): 当场接着交, 不等着升级的信号再进来看一遍
	var link_a := QuestDef.new()
	link_a.id = "tmp_first"
	link_a.display_name = "First"
	link_a.giver = "merchant"
	link_a.kind = QuestDef.Kind.DAILY
	link_a.auto = true
	link_a.goals.append(QuestDB.parse_goal({"type": "break", "count": 1}, "test", QuestGoal.QUEST_TYPES))
	link_a.rewards = {"exp": CharacterDB.exp_to_next(player.level) - player.exp, "gold": 0, "items": []}
	var link_b := QuestDef.new()
	link_b.id = "tmp_second"
	link_b.display_name = "Second"
	link_b.giver = "merchant"
	link_b.kind = QuestDef.Kind.DAILY
	link_b.auto = true
	link_b.goals.append(QuestDB.parse_goal({"type": "level", "level": player.level + 1}, "test", QuestGoal.QUEST_TYPES))
	QuestDB._quests.append(link_b)
	QuestDB._quests.append(link_a)
	var lv := player.level
	var chained: bool = quests.accept(link_b, player.level) and quests.accept(link_a, player.level)   # 先接"到了几级"的那个: 一遍扫过去它排在前面
	player.leveled_up.disconnect(game._on_leveled_up)   # 只考任务日志自己: 升级的信号不让 Game 再调一遍 check
	quests.note("break:", 1, player)
	player.leveled_up.connect(game._on_leveled_up)
	chained = chained and quests.is_done("tmp_first") and quests.is_done("tmp_second") and player.level == lv + 1 and quests.active.is_empty()
	QuestDB._quests.pop_back()
	QuestDB._quests.pop_back()
	_check(chained, "QUESTS: finishing a quest that completes on its own may make another one ready - its reward leveled the character up - and the quest log looks again right away")

	# --- 成就发的经验让人物升了级: 升完再看一遍(表里排在它前面的"到了几级"的成就是升完才够的); 成就的进度也封顶
	var reach := AchievementDef.new()
	reach.id = "tmp_reach"
	reach.display_name = "Reach"
	reach.points = 1
	reach.goal = QuestDB.parse_goal({"type": "level", "level": player.level + 1}, "test", QuestGoal.ACHIEVEMENT_TYPES)
	AchievementDB._list.insert(0, reach)
	var unlocks: Array = []
	var seen := func(a: AchievementDef) -> void: unlocks.append(a.id)
	quests.achievement_unlocked.connect(seen)
	player.exp = CharacterDB.exp_to_next(player.level) - 15   # 同时触发的两份成就合计 15 经验，足够触发等级成就
	player.leveled_up.disconnect(game._on_leveled_up)   # 只考任务日志自己: 升级之后不再靠 Game 调一遍 check, 要靠它发完奖自己再看一遍
	quests.note("kill:", 100, player)
	player.leveled_up.connect(game._on_leveled_up)
	quests.achievement_unlocked.disconnect(seen)
	var rechecked: bool = player.level == lv + 2 and quests.achieved.has("tmp_reach") and unlocks.has("tmp_reach") and unlocks.has("slayer_2") and unlocks.has("slayer_1") \
		and quests.achievement_progress(AchievementDB.achievement("level_10"), player) == 10 and quests.achievement_progress(AchievementDB.achievement("slayer_1"), player) == 10 \
		and quests.achievement_progress(AchievementDB.achievement("slayer_2"), player) == 100
	AchievementDB._list.pop_front()
	quests.achieved.erase("tmp_reach")
	quests.points -= 1
	_check(rechecked and quests.count("kill:") >= 100, "ACHIEVEMENTS: the exp an achievement gives may level the character up - the achievements are checked again afterwards; an achievement's progress never exceeds what it needs")

	# --- 一次检查里发经验的成就正好把人物升到 10 级、升级型成就正好过档(升了级 Game 还会再调一遍 check): stage_changed 只发一次, 横幅不出两条
	await _drop(main)
	main = await _spawn()
	game = _game(main)
	player = _player(main)
	quests = player.quests
	var stages3: Array = []
	quests.stage_changed.connect(func(stage: int) -> void: stages3.append(stage))
	player.level = 9
	player.exp = CharacterDB.exp_to_next(9) - 5   # 下一次击杀成就恰好升级
	quests.note("clear:", 10, player)   # dungeon_clear_10: 20 点
	quests.note_all(["kill_rank:boss"], 3, player)   # boss_slayer: 20 点 -> 过了第一档(30)
	quests.note("break:", 20, player)   # breaker_1: 10 点
	quests.note("loot:", 50, player)   # hoarder: 10 点: 一共 60 点, 还在第一档
	var sixty: bool = quests.points == 60 and quests.stage() == 1 and stages3 == [1] and player.level == 9
	quests.note("kill:", 10, player)   # slayer_1: 10 点 + 5 经验 -> 升到 10 级 -> level_10 再加 30 点 = 100, 过了第二档(80)
	_check(sixty and player.level == 10 and quests.points == 100 and quests.stage() == 2 and stages3 == [1, 2],
		"ACHIEVEMENTS: when the exp of one achievement levels the player up and the level achievement then crosses a stage, stage_changed fires once for that crossing (it fired twice: once from Game's check on level-up, once from the check already running)  %s  [sixty %s, Lv.%d, %d points, stage %d, achieved %s]" % [str(stages3), str(sixty), player.level, quests.points, quests.stage(), str(quests.achieved.keys())])

	# --- QuestLog.apply_save 自己也认得出坏的(不靠着 SaveDB 先校验过)
	var bare := QuestLog.new()
	bare.apply_save({"active": {"slime_hunt": 5, "nope": {"since": [1], "tracked": true}, "gel_for_the_smith": {"since": "x", "tracked": 1}},
		"done": {"slime_hunt": -2, "nope": 3}, "day": {"smash_crates": 2.5}, "counters": {"kill:": -1.5, "bogus": 1}, "achieved": ["slayer_1", "slayer_1", "nope", 5]})
	_check(bare.active.size() == 1 and bare.active.has("gel_for_the_smith") and bare.active["gel_for_the_smith"] == {"since": PackedInt64Array([0]), "tracked": true} \
		and bare.done.is_empty() and bare.times_done("slime_hunt") == 0 and bare.done_day.is_empty() and bare.count("kill:") == 0 and bare.count("bogus") == 1 \
		and bare.achieved == {"slayer_1": true} and bare.points == 10 and bare.stage() == 0,
		"QUEST LOG: applying a save drops what is broken on its own - counts and turn-ins that are not whole numbers, unknown quests and achievements; a repeated achievement counts once")
	await _drop(main)

# ---------------------------------------------------------------- 任务 / 成就: 地牢里的事件
## 打怪 / 打碎东西 / 捡东西 / 通关由 Game 记进任务日志(谁打的都算, 真的打过的地牢通关才算)
func _test_quests_battle() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var quests := player.quests
	var hunt := QuestDB.quest("slime_hunt")
	quests.accept(hunt, player.level)
	var kills := quests.count("kill:")
	var cleared := quests.count("clear:")
	var trail := quests.count("clear:forest_trail")
	var bosses := quests.count("kill_rank:boss")
	var normal := quests.count("kill_rank:normal")
	# 普通房摆在原点(坐标按它算), 起点房不刷怪: 进来先去隔壁的普通房
	var layout := DungeonLayout.from_cells([Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, -1)], Vector2i(1, 0), BOSS)
	# 这间里要有史莱姆(Slime Hunt 数的就是它)。真的刷怪表(任务 65 起是孢子温室自己的怪 + 史莱姆)抽几只看权重、不保证有它:
	# 进这间之前把刷怪表临时换成只有史莱姆(精英和 Boss 房的两个表不动), 这间刷完之后读回去
	var greenhouse := WorldDB.dungeon("forest_trail")
	var real_monsters := greenhouse.monsters
	greenhouse.monsters = WorldDB._parse_spawns([{"id": "slime"}], "probe")
	var entered: bool = await game.enter_dungeon(greenhouse, layout, WorldDB.difficulty(0))
	await _settle(main)
	_dungeon(main).jump_to(Vector2i.ZERO)
	await _step(2)
	greenhouse.monsters = real_monsters
	_pacify(main)
	var alive := 0
	var by_id := {}
	for m in _room(main).monsters:
		if is_instance_valid(m) and not m.is_dead():
			alive += 1
			by_id[m.def.id] = int(by_id.get(m.def.id, 0)) + 1
	var slimes := int(by_id.get("slime", 0))
	for id in by_id:
		by_id[id] = [quests.count("kill:" + str(id)), by_id[id]]   # [之前, 房间里有几只]
	_kill_all(main)
	await _step(6)
	var counted := entered and alive > 0 and slimes > 0 and quests.count("kill:") == kills + alive \
		and quests.progress_of(hunt, 0, player) == mini(slimes, 3) and quests.count("kill_rank:normal") == normal + alive \
		and quests.count("kill_rank:elite") == 0 and quests.count("kill_rank:boss") == bosses
	for id in by_id:
		counted = counted and quests.count("kill:" + str(id)) == int(by_id[id][0]) + int(by_id[id][1])
	_check(counted, "QUESTS BATTLE: every monster that dies in the room is noted for the character - whoever killed it: any monster, its kind, its rank - and feeds the quest's goal")
	_check(quests.count("clear:") == cleared and quests.count("clear:forest_trail") == trail and not _dungeon(main).is_cleared(),
		"QUESTS BATTLE: emptying an ordinary room is not a clear - nothing is noted for it")

	# --- 清空 Boss 房 = 通关: 记一笔; Boss 房里的怪(Boss 和它带的小怪)也各记各的
	kills = quests.count("kill:")
	_dungeon(main).jump_to(_dungeon(main).layout.boss_cell)
	await _step(2)
	_pacify(main)
	var boss_n := 0
	var room_n := 0
	for m in _room(main).monsters:
		if is_instance_valid(m) and not m.is_dead():
			room_n += 1
			boss_n += 1 if m.rank == Monster.Rank.BOSS else 0
	_kill_all(main)
	await _step(5)
	_check(boss_n > 0 and _dungeon(main).is_cleared() and quests.count("clear:") == cleared + 1 and quests.count("clear:forest_trail") == trail + 1 \
		and quests.count("kill:") == kills + room_n and quests.count("kill_rank:boss") == bosses + boss_n and quests.count("kill_rank:normal") == normal + alive + room_n - boss_n,
		"QUESTS BATTLE: clearing the dungeon's boss room notes the clear - any dungeon and this one - and its monsters count like any others")

	# --- 没刷过怪的房间清空了不算通关
	entered = await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START), null)
	await _settle(main)
	await _clear_boss_room(main)
	_check(entered and _dungeon(main).is_cleared() and quests.count("clear:") == cleared + 1, "QUESTS BATTLE: a dungeon whose room never had monsters does not count as a clear")

	# --- 打碎了可破坏物(人物这一边打的)
	var breaks := quests.count("break:")
	var barrels := quests.count("break:barrel")
	player.global_position = _at(main, Vector2(400.0, 416.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	var barrel = _spawn_breakable(main, "barrel", _at(main, Vector2(540.0, 416.0)))
	var barrel_ref: WeakRef = weakref(barrel)   # 碎了之后节点就没了, 判定里不能再抓着它
	await _step(2)
	for i in 8:
		var left: Variant = barrel_ref.get_ref()
		if left == null or _is_smashed(left):
			break
		player.global_position = _at(main, Vector2(400.0, 416.0))
		player.velocity = Vector2.ZERO
		await _until(func() -> bool: return player.state != Entity.State.ATTACK and not player.is_disabled(), 90)
		player.start_attack(_smash_def())
		await _until(func() -> bool: var b = barrel_ref.get_ref(); return b == null or _is_smashed(b) or player.state != Entity.State.ATTACK, 90)
	await _step(3)
	_check(barrel_ref.get_ref() == null and quests.count("break:") == breaks + 1 and quests.count("break:barrel") == barrels + 1,
		"QUESTS BATTLE: a breakable the player smashes is noted - any breakable and its kind")

	# --- 捡了东西(地上捡的才算, 别的来路放进来的不算)
	var loot := quests.count("loot:")
	var jellies := quests.count("item:slime_jelly")
	var jelly := ItemDB.item("slime_jelly")
	# 木桶掉的东西(掉什么、掉不掉都是随机的)先清掉, 不让它们挤在下面"捡东西"的那一步里
	for g in _ground(_room(main).world):
		g.queue_free()
	for g in _piles(_room(main).world):
		g.queue_free()
	await _step(1)
	var lying := GroundItem.place(_room(main).world, _room(main).arena, _at(main, Vector2(600.0, 464.0)), ItemStack.new(jelly, 2))
	player.global_position = _at(main, Vector2(300.0, 464.0))
	await _step(3)
	var afar := quests.count("loot:") == loot and player.nearest_item() == null
	await _until(func() -> bool: return player.state != Entity.State.ATTACK and not player.is_disabled(), 90)   # 打碎木桶的那一下要先收招
	player.global_position = lying.global_position + Vector2(10.0, 0.0)   # 它落地的地方可能被障碍挤开了一点: 站到它跟前
	await _step(3)
	var in_reach := quests.count("loot:") == loot and player.nearest_item() == lying   # 走到跟前还没捡: 不记
	await _press("pick_up")
	await _step(2)
	var picked := not is_instance_valid(lying) and quests.count("loot:") == loot + 2 and quests.count("item:slime_jelly") == jellies + 2
	player.inventory.add(jelly, 5)
	_check(afar and in_reach and picked and quests.count("loot:") == loot + 2 and quests.count("item:slime_jelly") == jellies + 2,
		"QUESTS BATTLE: picking things up notes them when they are picked up (any item and the kind); items that arrive any other way do not count")

	# --- 怪不是人物打死的也一样记
	kills = quests.count("kill:")
	slimes = quests.count("kill:slime")
	var slime := _spawn_monster(main, "slime", Vector2(700.0, 464.0))
	await _step(2)
	slime.take_hit(slime, Hitbox.new(slime, _lethal_def()))
	await _step(4)
	_check(quests.count("kill:") == kills + 1 and quests.count("kill:slime") == slimes + 1 and quests.count("clear:") == cleared + 1,
		"QUESTS BATTLE: a monster that dies by any hand counts the same (exp is given to the character too); a room cleared this way is still not a dungeon clear")

	# --- 召唤物死了不算打死了一只怪(人物的召唤物, 真的死了一次: 战斗这一层照样发 entity_died)
	kills = quests.count("kill:")
	var died: Array = []
	(main.get_node("Battle") as BattleSpace).entity_died.connect(func(e: Entity) -> void: died.append(e))
	var clone: Summon = Summon.call_(_room(main).world, _room(main).arena, player, SkillDB.attack(SkillDB.skill("phantom_double"), 1))
	await _step(2)
	var called := clone != null and is_instance_valid(clone) and not clone.is_dead()
	if called:
		clone.take_hit(clone, Hitbox.new(clone, _lethal_def()))
	await _step(4)
	_check(called and died.size() == 1 and died[0] == clone and clone.is_dead() and quests.count("kill:") == kills and quests.count("kill:shadow_clone") == 0,
		"QUESTS BATTLE: a summon of the character's that dies is not a monster the character defeated")
	await _drop(main)

# ---------------------------------------------------------------- 任务 / 成就: 解锁条件里的任务
## world.json 的 unlock.quests: 完成了那个任务区域 / 地牢才开; 大地图上写着还差哪个任务(英文 / 中文); 完成的那一刻报一声
func _test_quests_unlock() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var quests := player.quests
	var map := _world_map(main)
	var tower := WorldDB.dungeon("tower_base")
	var sky := WorldDB.area("strum")
	var permit := QuestDB.quest("tower_pass")
	var announced: Array = []
	game.unlocks_announced.connect(func(a: Array, d: Array) -> void: announced.append([a, d]))
	var state: Dictionary = game.unlock_state(tower)
	var locked: bool = state["ok"] == false and state["level"] == 10 and state["quests"] == [permit] and (state["missing"] as Array).is_empty() and not game.dungeon_unlocked(tower) \
		and not game.area_unlocked(sky) and game.unlock_state(tower)["ok"] == false
	var refused: bool = await game.enter_dungeon(tower, DungeonLayout.from_cells(SINGLE, START, START), WorldDB.difficulty(0))
	_check(locked and not refused and game.place is PlaceMap, "QUEST UNLOCK: a region whose unlock asks for a finished quest stays closed - unlock_state lists the quest among what is missing, enter_dungeon refuses it")
	player.level = 10
	game._rescan_unlocks()
	game.open_world_map("strum")
	await _step(2)
	map._select_dungeon(tower)
	var reason := "Locked  ·  finish %s first" % permit.display_name
	var shown: bool = map.dungeon_locked() and map.enter_button().disabled and map.status_text() == reason and game.unlock_state(tower)["level"] == 0 and (game.unlock_state(tower)["quests"] as Array) == [permit]
	I18n.set_locale("zh_CN")
	await _step(2)
	var zh := map.status_text() == "没解锁  ·  先完成「通塔通行证」"
	I18n.set_locale("en")
	await _step(2)
	await _press("toggle_world_map")
	_check(shown and zh and map.status_text() == reason and not map.is_open(), "QUEST UNLOCK: at Lv.10 the world map names only the missing quest, in English and in Chinese; Enter stays disabled")
	# 整条主线在这个等级上都算过了等级的, 不看目标一个一个交掉(通行证要前面几个都完成过才接得上)
	quests.catch_up(player)
	await _step(2)
	var opened: bool = announced.size() == 1 and announced[0][0] == [sky] and (announced[0][1] as Array).is_empty() and game.area_unlocked(sky) and game.dungeon_unlocked(tower) and game.unlock_state(tower)["ok"]
	var entered: bool = await game.enter_dungeon(tower, null, WorldDB.difficulty(0))
	await _settle(main)
	_check(opened and entered and game.place is Dungeon and _dungeon(main).def == tower, "QUEST UNLOCK: turning the quest in opens the region (announced above the player's head like a level does); its dungeons can be entered")
	await _drop(main)

# ---------------------------------------------------------------- 任务窗口 / 追踪栏 / 和 NPC 说话
## 任务手册(L 开关、四页、选中看说明、追踪 / 放弃、完成过去的任务)、HUD 的追踪栏(让位)、NPC 头顶的记号和 X 打开的说话的面板
## (交 / 接 / 走开自动关 / Shop)、城镇小地图的任务记号、头顶的飘字和称号换档的横幅、换语言
func _test_quests_ui() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var quests := player.quests
	var quest_ui: QuestUI = main.get_node("QuestUI")
	var hud: CanvasLayer = main.get_node("HUD")
	var items: CanvasLayer = main.get_node("ItemUI")
	var shop_ui: ShopUI = main.get_node("ShopUI")
	var hunt := QuestDB.quest("slime_hunt")
	var crates := QuestDB.quest("smash_crates")
	var report := QuestDB.quest("trail_report")
	var quest_w := UiWindow.find("quests")
	var tracker_shown := func() -> PackedStringArray:   # 追踪栏里没被窗口压掉的几行
		var out: PackedStringArray = []
		for child in hud._track_rows.get_children():
			if child is Label and child.visible:
				out.append(child.text)
			elif child is MarginContainer and child.visible and child.get_child_count() > 0:
				out.append(child.get_child(0).text)
		return out
	_check(not quest_ui.is_open() and not quest_ui.talk_open() and not hud.tracker_panel().visible and hud.tracker_texts().is_empty() and quest_w != null and quest_w.base_layer == 1
		and items.extra_areas.has(quest_ui.window()) and items.extra_areas.has(quest_ui.talk_window()) and SkillDB.action_key("toggle_quests") == "L" and InputMap.has_action("toggle_quests"),
		"QUEST UI: the quest window, the NPC talk panel and the tracker start closed; both panels count as windows to the inventory (a held item is not dropped on them); L is the quest key")
	await _press("toggle_quests")
	await _press("toggle_character")
	await _step(2)
	var help_rect: Rect2 = hud._help.get_parent().get_global_rect()
	await _press("toggle_character")
	await _step(2)
	_check(is_equal_approx(help_rect.size.x, 480.0) and help_rect.position == Vector2(16.0, 16.0) and _help_visible(hud) == PackedStringArray(["ELMSFORD", "TOWN  ·  Market Square"]),
		"QUEST UI: with only its title left uncovered the help panel keeps its minimum width of 480 (it now sits in a column above the tracker, where offsets no longer size it)")
	_check(quest_ui.is_open() and quest_ui.tab() == QuestUI.Tab.ACTIVE and quest_ui.row_count() == 0 and quest_ui.empty_text() == "No quests in progress" and not quest_ui.past_button().visible
		and quest_ui.window().get_global_rect().position == Vector2(360.0, 90.0) and quest_ui.window().get_global_rect().size.x == 560.0 and not player.input_locked
		and quest_ui.tab_button(0).text == "In progress" and quest_ui.tab_button(1).text == "Available" and quest_ui.tab_button(2).text == "Completed" and quest_ui.tab_button(3).text == "Achievements"
		and quest_ui.hint_text() == "Click: select      Track / Abandon: the selected quest      L / Esc: close" and quest_ui.window().get_global_rect().end.y <= 720.0 - UiKit.WINDOW_BOTTOM,
		"QUEST UI: L opens the quest window in the middle of the screen (clear of the bottom row) on its first page, without locking the player; a new character has nothing in progress")
	await _mouse_click(quest_ui.tab_button(1).get_global_rect().get_center())
	_check(quest_ui.tab() == QuestUI.Tab.AVAILABLE and quest_ui.row_count() == 2 and quest_ui.row(0).title_text() == "Slime Hunt" and quest_ui.row(0).note_text() == "from  Merchant  ·  South Street"
		and quest_ui.row(0).right_text() == "" and quest_ui.row(1).title_text() == "Smash Crates" and quest_ui.row(1).note_text() == "from  Guard  ·  East Gate" and quest_ui.row(2) == null
		and quest_ui.selected() == "slime_hunt" and quest_ui.row(0).selected and not quest_ui.row(1).selected and quest_ui.hint_text() == "Click: select      L / Esc: close"
		and quest_ui.detail_texts() == PackedStringArray(["Slime Hunt", "Main quest  ·  from  Merchant  ·  South Street", "Slimes are all over the nursery in the Spore Greenhouse. Clear the flower cart route for the merchant.", "Defeat  Slime   0 / 3", "Rewards", "60 EXP", "30 G", "1 QP"])
		and not quest_ui.track_button().is_visible_in_tree() and not quest_ui.abandon_button().is_visible_in_tree(),
		"QUEST UI: the Available page lists what can be taken now and where, with the first one's description, goals and rewards on the right (no Track / Abandon here: quests are taken at the NPC)")
	player.level = 2   # 临时的: 要求等级的那一截(2 级的收集任务这时可接)
	quests.changed.emit()
	var lv_shown: bool = quest_ui.row_count() == 3 and quest_ui.row(1).title_text() == "Gel for the Smith" and quest_ui.row(1).right_text() == "Lv.2" and quest_ui.row(0).right_text() == ""
	player.level = 1
	quests.changed.emit()
	await _step(2)   # 行重建了, 等它排好版再点
	_check(lv_shown and quest_ui.row_count() == 2, "QUEST UI: on the Available page a quest that needs a level shows it on its row (nothing at Lv.1)")
	await _mouse_click(quest_ui.row(1).get_global_rect().get_center())
	_check(quest_ui.selected() == "smash_crates" and quest_ui.row(1).selected and not quest_ui.row(0).selected and quest_ui.detail_texts()[0] == "Smash Crates"
		and quest_ui.detail_texts()[1] == "Daily quest  ·  from  Guard  ·  East Gate" and quest_ui.detail_texts()[3] == "Break  any breakable   0 / 5" and quest_ui.detail_texts()[4] == "Rewards"
		and quest_ui.detail_texts()[5] == "10 EXP" and quest_ui.detail_texts()[6] == "Small MP Potion x1",
		"QUEST UI: clicking a row selects it - the right side now describes that quest")
	await _mouse_click(quest_ui.tab_button(2).get_global_rect().get_center())
	_check(quest_ui.tab() == QuestUI.Tab.DONE and quest_ui.row_count() == 0 and quest_ui.empty_text() == "No quests completed yet", "QUEST UI: the Completed page is empty for a new character")
	await _mouse_click(quest_ui.tab_button(3).get_global_rect().get_center())
	_check(quest_ui.tab() == QuestUI.Tab.ACHIEVEMENTS and quest_ui.row_count() == 12 and quest_ui.stage_text() == "Rookie   ·   0 / 30 points" and quest_ui.row(0).title_text() == "Slayer I"
		and quest_ui.row(0).right_text() == "0 / 10" and quest_ui.row(0).color == UiKit.HINT and quest_ui.row(12) == null and quest_ui.selected() == "slayer_1",
		"QUEST UI: the Achievements page lists all of them with their progress, grey while not unlocked, under the current title and points")
	var loose := AchievementDef.new()
	loose.id = "tmp_loose"
	loose.display_name = "Loose"
	loose.points = 1
	loose.goal = QuestDB.parse_goal({"type": "kill"}, "test", QuestGoal.ACHIEVEMENT_TYPES)
	AchievementDB._list.append(loose)   # 表里排在最后, 列表里却在最前面
	quests.changed.emit()
	var loose_first: bool = quest_ui.row_count() == 13 and quest_ui.row(0).title_text() == "Loose" and quest_ui.row(0).right_text() == "0 / 1" and quest_ui.row(1).title_text() == "Slayer I"
	AchievementDB._list.pop_back()
	quests.changed.emit()
	await _step(2)
	_check(loose_first and quest_ui.row_count() == 12 and quest_ui.row(0).title_text() == "Slayer I", "QUEST UI: an achievement without a category is listed first, ahead of the grouped ones")
	await _mouse_click(quest_ui.row(2).get_global_rect().get_center())
	_check(quest_ui.selected() == "ogre_hunter" and quest_ui.detail_texts() == PackedStringArray(["Ogre Hunter", "Battle", "Defeat 20 ogres.", "Defeat  Ogre   0 / 20", "+10 points"]),
		"QUEST UI: a selected achievement shows its category, description, condition and points")

	# --- Esc: 人物窗口开着先关它; L 再按一下关任务手册
	await _press("toggle_character")
	await _press("ui_cancel")
	var character_first := not UiWindow.find("character").panel.visible and quest_ui.is_open()
	await _press("ui_cancel")
	var by_esc := not quest_ui.is_open() and game.can_open_system_menu() and not game.menu_open
	await _press("toggle_quests")
	await _press("toggle_quests")
	_check(character_first and by_esc and not quest_ui.is_open(), "QUEST UI: Esc closes the character window first and the quest window on the next press (the system menu stays shut); L toggles it")

	# --- 换语言
	await _press("toggle_quests")
	await _mouse_click(quest_ui.tab_button(1).get_global_rect().get_center())
	I18n.set_locale("zh_CN")
	await _step(2)
	var zh: bool = quest_ui.tab_button(0).text == "进行中" and quest_ui.tab_button(1).text == "可接" and quest_ui.tab_button(2).text == "已完成" and quest_ui.tab_button(3).text == "成就" \
		and quest_ui.row(0).title_text() == "史莱姆讨伐" and quest_ui.row(0).note_text() == "找 商人  ·  南街 接" and quest_ui.detail_texts()[1] == "主线任务  ·  找 商人  ·  南街 接" \
		and quest_ui.detail_texts()[3] == "打败  史莱姆   0 / 3" and quest_ui.close_button().text == "关闭" and quest_ui.hint_text() == "点击：选中      L / Esc：关闭"
	I18n.set_locale("en")
	await _step(2)
	_check(zh and quest_ui.tab_button(1).text == "Available" and quest_ui.row(0).title_text() == "Slime Hunt", "QUEST UI: the quest window follows a language switch - tabs, rows, the description and the hint - and back")

	# --- 进行中: 两行; 主线接上就追踪, 别的用 Track; 追踪栏跟着(关着窗口的时候贴在说明面板的正下方)
	quests.accept(hunt, player.level)
	quests.accept(crates, player.level)
	quests.note("kill:slime", 2, player)
	quests.note("break:", 3, player)
	await _mouse_click(quest_ui.tab_button(0).get_global_rect().get_center())
	_check(quest_ui.row_count() == 2 and quest_ui.row(0).title_text() == "Slime Hunt" and quest_ui.row(0).note_text() == "Main quest" and quest_ui.row(0).right_text() == "0 / 1"
		and quest_ui.row(1).title_text() == "Smash Crates" and quest_ui.row(1).note_text() == "Daily quest" and quest_ui.row(0).color == UiKit.KEY
		and quest_ui.track_button().is_visible_in_tree() and quest_ui.track_button().text == "Untrack" and not quest_ui.track_button().disabled and quest_ui.abandon_button().text == "Abandon"
		and hud.tracker_panel().visible and hud.tracker_texts() == PackedStringArray(["TRACKED", "Slime Hunt", "Defeat  Slime   2 / 3"]),
		"QUEST UI: the In-progress page lists the quests taken with their kind and goal progress; the main quest is tracked from the start - the tracker panel appears with it")
	await _mouse_click(quest_ui.row(1).get_global_rect().get_center())
	await _mouse_click(quest_ui.track_button().get_global_rect().get_center())
	await _step(2)
	var tracked_ok: bool = quests.tracked() == ["slime_hunt", "smash_crates"] and quest_ui.track_button().text == "Untrack" \
		and hud.tracker_texts() == PackedStringArray(["TRACKED", "Slime Hunt", "Defeat  Slime   2 / 3", "Smash Crates", "Break  any breakable   3 / 5"])
	await _press("toggle_quests")
	await _step(2)
	var tracked_rect: Rect2 = hud.tracker_panel().get_global_rect()
	_check(tracked_ok and is_equal_approx(tracked_rect.position.x, 16.0) and is_equal_approx(tracked_rect.position.y, 244.0) and tracked_rect.size.x <= 220.0,
		"QUEST UI: Track puts a quest on the tracker - one block for each tracked quest right under the help panel (8 px below it in town), a line per goal")
	quests.note("kill:slime", 1, player)
	var ready_text: bool = hud.tracker_texts()[2] == "Defeat  Slime   3 / 3"
	# --- 追踪栏让位: 技能窗口(默认摆在它的位置上)开着, 它的行全被压到 -> 整块收起来; 关了再出来
	await _press("toggle_skills")
	var yielded: bool = not hud.tracker_panel().visible
	await _press("toggle_skills")
	await _step(2)
	_check(ready_text and yielded and hud.tracker_panel().visible and tracker_shown.call() == PackedStringArray(["TRACKED", "Slime Hunt", "Defeat  Slime   3 / 3", "Smash Crates", "Break  any breakable   3 / 5"]),
		"QUEST UI: the tracker follows progress; like the other panels it hides the lines a window covers - the skill window sits right on it - and comes back when the window closes")

	# --- 放弃: 先确认; 确认的时候这个界面钉在最前面; Cancel / Esc 什么都不变
	await _press("toggle_quests")
	_check(quest_ui.row(0).note_text() == "Ready" and quest_ui.row(0).right_text() == "1 / 1", "QUEST UI: a quest whose goals are met reads Ready on its row")
	# 不追踪: 再点一下, 追踪栏里少一段、按钮的字换回来; 再点又追踪上
	await _mouse_click(quest_ui.row(0).get_global_rect().get_center())
	await _mouse_click(quest_ui.track_button().get_global_rect().get_center())
	await _step(2)
	var untracked: bool = quests.tracked() == ["smash_crates"] and hud.tracker_texts() == PackedStringArray(["TRACKED", "Smash Crates", "Break  any breakable   3 / 5"]) \
		and quest_ui.track_button().text == "Track" and not quest_ui.track_button().disabled
	QuestDB.track_max = 1   # 追踪栏满了(追着一个上限就是一个): 选中的这个没追踪, Track 灰着
	quests.changed.emit()
	await _step(2)
	var full: bool = quest_ui.track_button().disabled and quest_ui.track_button().text == "Track"
	QuestDB.track_max = 3
	quests.changed.emit()
	await _step(2)
	I18n.set_locale("zh_CN")
	await _step(2)
	var zh_tracker: bool = hud.tracker_texts()[0] == "追踪中" and hud.tracker_texts().size() == 3
	I18n.set_locale("en")
	await _step(2)
	await _mouse_click(quest_ui.track_button().get_global_rect().get_center())
	await _step(2)
	_check(untracked and full and zh_tracker and hud.tracker_texts()[0] == "TRACKED" and quests.tracked() == ["slime_hunt", "smash_crates"] and hud.tracker_texts().size() == 5
		and quest_ui.track_button().text == "Untrack",
		"QUEST UI: Untrack takes the quest off the tracker; with the tracker full Track is greyed out; a language switch rewrites the tracker; Track puts the quest back")
	await _mouse_click(quest_ui.row(1).get_global_rect().get_center())
	await _mouse_click(quest_ui.abandon_button().get_global_rect().get_center())
	var asked: bool = quest_ui.confirm_open() and UiWindow.pinned() == quest_w and UiWindow.top() == quest_w and quest_ui.confirm_title_text() == "Abandon this quest?" \
		and quest_ui.confirm_hint_text() == "Its progress is lost. You can take it again from Guard  ·  East Gate." and quest_ui.confirm_yes().text == "Abandon" and quest_ui.confirm_cancel().text == "Cancel"
	await _press("toggle_quests")
	var l_ignored: bool = quest_ui.confirm_open() and quest_ui.is_open()
	await _press("ui_cancel")
	var cancelled := not quest_ui.confirm_open() and UiWindow.pinned() == null and quests.active.has("smash_crates") and quest_ui.is_open()
	await _mouse_click(quest_ui.abandon_button().get_global_rect().get_center())
	await _mouse_click(quest_ui.confirm_yes().get_global_rect().get_center())
	_check(asked and l_ignored and cancelled and not quests.active.has("smash_crates") and quest_ui.row_count() == 1 and quest_ui.status_text() == "Abandoned  ·  Smash Crates"
		and hud.tracker_texts() == PackedStringArray(["TRACKED", "Slime Hunt", "Defeat  Slime   3 / 3"]) and not quest_ui.confirm_open(),
		"QUEST UI: Abandon asks first (the quest window stays on top of its own dimmer); Esc / Cancel keep the quest, confirming drops it and takes it off the tracker")
	# 选中的那一个已经不是接着的了(刚放弃的那个): 问不了"放弃吗"
	quest_ui._selected = "smash_crates"
	quest_ui._ask_abandon()
	_check(not quest_ui.confirm_open() and quest_ui._pending == null, "QUEST UI: a quest that is no longer taken cannot be asked about - the confirm stays shut")
	await _press("toggle_quests")

	# --- 商人: 接着的任务目标够了 -> 头顶是能交的 ?; X 打开说话的面板: 交了、再接下一个
	var town := game.place as PlaceMap
	var south := town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	var merchant := _npc_of(south, "Merchant")
	player.global_position = merchant.global_position + Vector2(-Prop.TALK_RANGE.x - 26.0, 0.0)   # 说话的范围大了: 开局点已经够得着它, 先站出去
	await _step(2)
	var ready_mark := merchant.quest_mark == QuestLog.Mark.READY and merchant.talkable and not merchant.highlighted and player.nearest_npc() == null and not quest_ui.talk_open() \
		and south.npcs().size() == 1 and south.npcs()[0] == merchant
	player.global_position = merchant.global_position + Vector2(60.0, 40.0)
	await _step(2)
	var entries: Array = hud.town_map().entries(south)
	var quest_entries: Array = entries.filter(func(entry: Dictionary) -> bool: return entry["kind"] == TownMap.EntryKind.QUEST)
	_check(ready_mark and merchant.highlighted and player.nearest_npc() == merchant and entries.size() == 2 and quest_entries.size() == 1 and quest_entries[0]["npc"] == merchant
		and quest_entries[0]["mark"] == QuestLog.Mark.READY and TownMap.entry_text(quest_entries[0]) == "Quest   Merchant"
		and hud.town_info_texts() == PackedStringArray(["South Street", "Shop   General Store", "Quest   Merchant"]),
		"QUEST UI: an NPC wears the gold question mark while a quest is ready to turn in there; within reach the X badge shows; the town minimap lists the district's quest NPC under its shops")
	await _press("pick_up")
	var talked: bool = quest_ui.talk_open() and quest_ui.npc() == merchant and game.dialog_npc == merchant and quest_ui.talk_title_text() == "Merchant" and quest_ui.talk_row_count() == 1 \
		and quest_ui.talk_row(0).title_text() == "Slime Hunt" and quest_ui.talk_row(0).selected and quest_ui.talk_action(0) != null and quest_ui.talk_action(0).text == "Complete" \
		and quest_ui.talk_action(0).is_visible_in_tree() and quest_ui.talk_detail_texts()[0] == "Slime Hunt" and quest_ui.talk_shop_button().is_visible_in_tree() \
		and not shop_ui.is_open() and game.shop == null and not quest_ui.is_open() and not player.input_locked \
		and quest_ui.talk_window().get_global_rect().get_center() == Vector2(640.0, 360.0)
	# 说话的面板(不是窗口)也压得说明面板让位; 开大地图收起它; Esc 也收起它; 站在跟前按 X 再开
	var help_yields: bool = _help_visible(hud).size() < _help_texts(hud).size()
	await _press("toggle_world_map")
	await _step(2)
	game.open_dialog(merchant)
	var map_closes: bool = game.world_map_open and not quest_ui.talk_open() and game.dialog_npc == null and quest_ui.npc() == null
	await _press("ui_cancel")
	await _step(2)
	await _press("pick_up")
	await _step(2)
	var reopened: bool = quest_ui.talk_open() and game.dialog_npc == merchant and _help_visible(hud).size() < _help_texts(hud).size()
	await _press("ui_cancel")
	var esc_closes: bool = reopened and not quest_ui.talk_open() and game.dialog_npc == null and not game.world_map_open
	await _press("toggle_quests")
	await _step(2)
	await _press("pick_up")
	await _step(2)
	var from_journal: bool = not quest_ui.is_open() and quest_ui.talk_open() and game.dialog_npc == merchant
	_check(help_yields and map_closes and esc_closes and from_journal and quest_ui.talk_row_count() == 1 and _help_visible(hud).size() < _help_texts(hud).size(),
		"QUEST UI: the talk panel makes the help panel hide the lines it covers, like a window; the world map closes it (and while it is open nobody can be talked to), so does Esc; X opens it again while in reach - and puts the quest window away")
	await _mouse_click(quest_ui.talk_action(0).get_global_rect().get_center())
	await _step(2)
	# 飘字的排布: "完成了任务"在头顶(-110), 奖励再上一行(-136); 奖励的经验刚好升了一级: 升级得的 SP(-162)和升级的那一句(-194)整排让到它们上面, 四句不叠在一起
	var done_line := _floating_node(main, "Quest completed  ·  Slime Hunt")
	var gain_line := _floating_node(main, "+60 EXP   +30 G   +1 QP")
	var sp_line := _floating_node(main, "SP +100")
	var lift_line := _floating_node(main, "LEVEL UP!  Lv.2")
	var stacked := done_line != null and gain_line != null and sp_line != null and lift_line != null and is_equal_approx(done_line.position.y - gain_line.position.y, 26.0) \
		and is_equal_approx(gain_line.position.y - sp_line.position.y, 26.0) and is_equal_approx(sp_line.position.y - lift_line.position.y, 32.0) \
		and is_equal_approx(done_line.position.x, player.global_position.x)
	_check(stacked, "QUEST UI: the lines stack over the player's head without overlapping - the quest's own line, its rewards a line above, and the SP and level-up that came with the reward's exp above them")
	var turned_in: bool = talked and quests.is_done("slime_hunt") and _floating(main, "Quest completed  ·  Slime Hunt") and _floating(main, "+60 EXP   +30 G   +1 QP") and not hud.tracker_panel().visible \
		and quest_ui.talk_open() and quest_ui.talk_row_count() == 1 and quest_ui.talk_row(0).title_text() == "The Old Greenhouse" and quest_ui.talk_action(0).text == "Accept" \
		and quest_ui.talk_action(0).is_visible_in_tree() and merchant.quest_mark == QuestLog.Mark.AVAILABLE
	await _mouse_click(quest_ui.talk_action(0).get_global_rect().get_center())
	await _step(2)
	_check(turned_in and quests.active.has("trail_report") and quest_ui.talk_status_text() == "Accepted  ·  The Old Greenhouse" and _floating(main, "Quest accepted  ·  The Old Greenhouse")
		and quest_ui.talk_open() and quest_ui.talk_row_count() == 1 and quest_ui.talk_row(0).title_text() == "The Old Greenhouse" and quest_ui.talk_action(0) == null
		and quest_ui.talk_row(0).right_text() == "0 / 2" and merchant.quest_mark == QuestLog.Mark.PROGRESS and hud.town_info_texts().has("Quest   Merchant") and quest_ui.talk_shop_button().is_visible_in_tree(),
		"QUEST UI: X next to a shopkeeper opens the talk panel in the middle of the screen (the shop stays closed, the player is not locked) with a Complete button and a Shop button; turning in announces it with the rewards, the panel stays for the NPC's next quest, and accepting that one turns the mark grey")
	# 清单的次序: 能交的、能接的、接着还没够的(临时给商人加两个任务)
	var owed := QuestDef.new()
	owed.id = "tmp_owed"
	owed.display_name = "Owed"
	owed.giver = "merchant"
	owed.turn_in = "merchant"
	owed.goals.append(QuestDB.parse_goal({"type": "talk", "npc": "blacksmith"}, "test", QuestGoal.QUEST_TYPES))
	var spare := QuestDef.new()
	spare.id = "tmp_spare"
	spare.display_name = "Spare"
	spare.giver = "merchant"
	QuestDB._quests.append(owed)
	QuestDB._quests.append(spare)
	quests.accept(owed, player.level)
	quests.note("talk:blacksmith", 1, player)
	await _step(2)
	var talk_order: bool = quest_ui.talk_row_count() == 3 and quest_ui.talk_row(0).title_text() == "Owed" and quest_ui.talk_action(0).text == "Complete" \
		and quest_ui.talk_row(1).title_text() == "Spare" and quest_ui.talk_action(1).text == "Accept" and quest_ui.talk_row(2).title_text() == "The Old Greenhouse" \
		and quest_ui.talk_action(2) == null and quest_ui.talk_row(2).right_text() == "0 / 2"
	quests.abandon("tmp_owed")
	QuestDB._quests.pop_back()
	QuestDB._quests.pop_back()
	quests.changed.emit()   # 表里少了定义不会自己发信号: 让界面重写一遍
	await _step(2)
	_check(talk_order and quest_ui.talk_row_count() == 1, "QUEST UI: the talk panel lists what can be turned in first, then what can be taken there, then the quests still in progress")
	# 任务窗口和商店一样: 走出 SHOP_RANGE 才自动关(说话的范围本来就大, 只出说话范围不够)
	player.global_position = merchant.global_position + Vector2(-Game.SHOP_RANGE.x - 11.0, 0.0)
	await _step(3)
	_check(not quest_ui.talk_open() and game.dialog_npc == null and quest_ui.npc() == null, "QUEST UI: walking out of reach closes the talk panel")

	# --- 回卫兵那儿交: X 记一笔"找过卫兵", 目标当场够了 -> 面板里直接是能交的; 交了这个 NPC 还有别的任务, 面板留着
	player.gain_exp(60)   # 本例不进房，补上温室四次清房的经验
	quests.note("clear:forest_trail", 1, player)
	var square := town.place_at(Vector2i(0, 0))
	town.jump_to(square.cell)
	var guard := _npc_of(square, "Guard")
	await _step(2)
	var grey := guard.quest_mark == QuestLog.Mark.PROGRESS
	player.global_position = guard.global_position + Vector2(40.0, 30.0)
	await _step(2)
	var badge: bool = guard.highlighted
	await _press("pick_up")
	var ready_row: bool = grey and quest_ui.talk_open() and quest_ui.npc() == guard and quest_ui.talk_row_count() == 1 and quest_ui.talk_action(0) != null and quest_ui.talk_action(0).text == "Complete" \
		and quest_ui.talk_row(0).selected and quests.is_ready(report, player) and quest_ui.talk_title_text() == "Guard" and not quest_ui.talk_shop_button().is_visible_in_tree()
	await _mouse_click(quest_ui.talk_action(0).get_global_rect().get_center())
	await _step(2)
	_check(badge and ready_row and quests.is_done("trail_report") and _floating(main, "Quest completed  ·  The Old Greenhouse") and _floating(main, "+10 EXP   +80 G   +1 QP   Small HP Potion x2")
		and quest_ui.talk_open() and quest_ui.talk_row_count() == 1 and quest_ui.talk_row(0).title_text() == "Sweep the Ruins" and quest_ui.talk_action(0).text == "Accept"
		and guard.quest_mark == QuestLog.Mark.AVAILABLE and not shop_ui.is_open(),
		"QUEST UI: talking to the guard fulfils the 'talk to' goal on the spot - the panel offers Complete; turning the quest in announces it with the rewards, and the panel stays for the guard's next quest (no Shop button: the guard keeps no shop)")
	await _mouse_click(quest_ui.talk_leave_button().get_global_rect().get_center())
	await _step(2)
	var left := not quest_ui.talk_open() and game.dialog_npc == null
	await _press("pick_up")
	await _press("toggle_quests")
	_check(left and quest_ui.is_open() and not quest_ui.talk_open() and game.dialog_npc == null, "QUEST UI: Leave closes the panel; L while talking opens the quest window instead")

	# --- 成就: 头顶飘字; 称号换档用横幅, 正显示着的横幅不顶掉、排在它后面; 成就那页跟着变
	var stage_banner := I18n.f("ACHIEVEMENT   ·   %s", [AchievementDB.stages()[1].name])
	player.exp = CharacterDB.exp_to_next(3) - 5   # 成就与升级同帧排版
	hud.show_banner(I18n.t("DUNGEON CLEAR"), Color("ffd96a"), 2.2)
	quests.note("kill:", 10, player)
	quests.note("kill_rank:boss", 3, player)
	var queued: bool = _floating(main, "Achievement  ·  Slayer I") and _floating(main, "Achievement  ·  Boss Slayer") and hud._banner.text == I18n.t("DUNGEON CLEAR")
	# 排布: 两个成就各一句(-110 / -136); 第一个成就的经验升了级: SP(-162)和升级的那一句(-194)在它们上面
	var slayer_line := _floating_node(main, "Achievement  ·  Slayer I")
	var boss_line := _floating_node(main, "Achievement  ·  Boss Slayer")
	sp_line = _floating_newest(main, "SP +100")   # 前两次升级的 SP +100 还没淡掉
	lift_line = _floating_node(main, "LEVEL UP!  Lv.4")
	var fanned := slayer_line != null and boss_line != null and sp_line != null and lift_line != null and is_equal_approx(slayer_line.position.y - boss_line.position.y, 26.0) \
		and is_equal_approx(boss_line.position.y - sp_line.position.y, 26.0) and is_equal_approx(sp_line.position.y - lift_line.position.y, 32.0)
	await _step(60 * 3)
	await _mouse_click(quest_ui.tab_button(3).get_global_rect().get_center())
	_check(queued and fanned and hud._banner.text == stage_banner and quests.stage() == 1 and quest_ui.stage_text() == "Adventurer   ·   40 / 80 points" and quest_ui.row(0).right_text() == "+10"
		and quest_ui.row(0).color == UiKit.KEY and quest_ui.row(1).right_text() == "10 / 100" and quest_ui.row(3).right_text() == "+20" and quest_ui.row(5).right_text() == "+10",
		"QUEST UI: an achievement floats above the player's head (two in one go: one line each, the SP and level-up from the reward's exp above them); a new title stage is a banner that waits for the banner showing (here a dungeon clear); the Achievements page shows the new title and points")
	await _mouse_click(quest_ui.row(3).get_global_rect().get_center())
	_check(quest_ui.selected() == "boss_slayer" and quest_ui.detail_texts() == PackedStringArray(["Boss Slayer", "Battle", "Defeat 3 bosses.", "Defeat  a boss   3 / 3", "+20 points"]),
		"QUEST UI: an unlocked achievement's page shows the completed condition")

	# --- 东门的卫兵: 接了每日的打碎任务; 目标当场够了(auto) -> 这个 NPC 没有别的事了, 说话的面板自己收起
	await _press("toggle_quests")
	var gate: Place = town.place_at(Vector2i(1, 0))
	town.jump_to(gate.cell)
	var keeper := _npc_of(gate, "Guard")
	await _step(2)
	player.global_position = keeper.global_position + Vector2(40.0, 30.0)
	await _step(2)
	await _press("pick_up")
	var offered_row: bool = quest_ui.talk_open() and quest_ui.npc() == keeper and quest_ui.talk_row_count() == 1 and quest_ui.talk_row(0).title_text() == "Smash Crates" \
		and quest_ui.talk_action(0) != null and quest_ui.talk_action(0).text == "Accept" and not quest_ui.talk_shop_button().is_visible_in_tree()
	await _mouse_click(quest_ui.talk_action(0).get_global_rect().get_center())
	await _step(2)
	var taken: bool = quests.active.has("smash_crates") and quest_ui.talk_open() and quest_ui.talk_row_count() == 1 and quest_ui.talk_action(0) == null
	quests.note("break:", 5, player)
	await _step(2)
	_check(offered_row and taken and quests.is_done("smash_crates") and not quest_ui.talk_open() and game.dialog_npc == null and quest_ui.npc() == null \
		and keeper.quest_mark == QuestLog.Mark.NONE and _floating(main, "Quest completed  ·  Smash Crates"),
		"QUEST UI: the gate's guard gives the daily quest; once its goal is met on the spot (a daily completes by itself) he has nothing left to say and the talk panel closes on its own")
	await _drop(main)

	# --- 另一个人物: 头顶是能接的 !; 过了等级的主线: 标题旁的按钮出现, 点了一次完成掉(发奖、飘字)
	main = await _spawn()
	game = _game(main)
	player = _player(main)
	quests = player.quests
	quest_ui = main.get_node("QuestUI")
	hud = main.get_node("HUD")
	town = game.place as PlaceMap
	south = town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	merchant = _npc_of(south, "Merchant")
	player.global_position = merchant.global_position + Vector2(-Prop.TALK_RANGE.x - 26.0, 0.0)   # 说话的范围大了: 开局点已经够得着它, 先站出去
	await _step(2)
	var available_mark := merchant.quest_mark == QuestLog.Mark.AVAILABLE and merchant.talkable and not merchant.highlighted and player.nearest_npc() == null
	player.global_position = merchant.global_position + Vector2(60.0, 40.0)
	await _step(2)
	entries = hud.town_map().entries(south)
	quest_entries = entries.filter(func(entry: Dictionary) -> bool: return entry["kind"] == TownMap.EntryKind.QUEST)
	_check(available_mark and merchant.highlighted and player.nearest_npc() == merchant and quest_entries.size() == 1 and quest_entries[0]["mark"] == QuestLog.Mark.AVAILABLE
		and hud.town_info_texts() == PackedStringArray(["South Street", "Shop   General Store", "Quest   Merchant"]),
		"QUEST UI: an NPC with a quest to give wears the gold exclamation mark; out of reach there is no X badge, within reach it shows; the minimap marks the district")
	await _press("toggle_quests")
	var none := not quest_ui.past_button().visible
	player.gain_exp(CharacterDB.exp_to_next(player.level) - player.exp)
	player.gain_exp(CharacterDB.exp_to_next(player.level) - player.exp)
	# 一帧里升了两级(两次各升一级, 身上没有任务提示): 并成一句, 照旧 SP 在 -110、升级在 -142
	var only_lift := _floating_node(main, "LEVEL UP!  x2  ·  Lv.3")
	var both_sp := _floating_node(main, "SP +200")
	var two_lifts := only_lift != null and both_sp != null and not _floating(main, "LEVEL UP!  Lv.2") and not _floating(main, "SP +100") \
		and is_equal_approx(only_lift.position.y, player.global_position.y - 142.0) and is_equal_approx(both_sp.position.y, player.global_position.y - 110.0)
	await _step(2)
	# 专门压测同帧两次升级、连续三次补完的飘字排布。临时大额奖励只在此例有效。
	var prior_exp := {}
	for id: String in ["trail_report", "ruins_sweep", "tower_pass"]:
		prior_exp[id] = QuestDB.quest(id).rewards["exp"]
	QuestDB.quest("trail_report").rewards["exp"] = 150
	QuestDB.quest("ruins_sweep").rewards["exp"] = 400
	QuestDB.quest("tower_pass").rewards["exp"] = 500
	var offered := none and two_lifts and quest_ui.past_button().visible and quest_ui.past_button().text == "Finish past quests  x2"
	var jelly0: int = player.inventory.count_of("slime_jelly")
	await _mouse_click(quest_ui.past_button().get_global_rect().get_center())
	await _step(2)
	var first: bool = player.level == 5 and quests.is_done("slime_hunt") and quests.is_done("trail_report") and quest_ui.status_text() == "Finished past quests  x2" and quest_ui.row_count() == 0 \
		and _floating(main, "Quest completed  ·  Slime Hunt") and _floating(main, "Quest completed  ·  The Old Greenhouse") \
		and _floating(main, "+60 EXP   +30 G   +1 QP") and _floating(main, "+150 EXP   +80 G   +1 QP   Small HP Potion x2") and merchant.quest_mark == QuestLog.Mark.NONE
	# 排布: 第一个任务的两句(-110 / -136), 第二个任务的经验升了级(SP -162、升级 -194, 开出来的区域 -222), 第二个任务的两句跳到那一排的上面(-274 / -300)
	var hunt_line := _floating_node(main, "Quest completed  ·  Slime Hunt")
	var trail_line := _floating_node(main, "Quest completed  ·  The Old Greenhouse")
	var hunt_gain := _floating_node(main, "+60 EXP   +30 G   +1 QP")
	var trail_gain := _floating_node(main, "+150 EXP   +80 G   +1 QP   Small HP Potion x2")
	sp_line = _floating_newest(main, "SP +200")   # 点按钮之前那两次升级的 SP +200 还没淡掉
	var both_lifts := _floating_node(main, "LEVEL UP!  x2  ·  Lv.5")
	var ladder := hunt_line != null and trail_line != null and hunt_gain != null and trail_gain != null and sp_line != null and both_lifts != null \
		and is_equal_approx(hunt_line.position.y - hunt_gain.position.y, 26.0) and is_equal_approx(hunt_gain.position.y - sp_line.position.y, 26.0) \
		and is_equal_approx(sp_line.position.y - both_lifts.position.y, 32.0) and is_equal_approx(both_lifts.position.y - trail_line.position.y, 80.0) \
		and is_equal_approx(trail_line.position.y - trail_gain.position.y, 26.0)
	_check(ladder, "QUEST UI: catching up on past quests in one go stacks every line - both quests, their rewards and the level-up - without overlapping")
	# 发了奖升到 5 级: 下一个主线(3 级的)也过了等级 -> 按钮还在, 再点; 再下一个(5 级的)也一样, 直到整条主线都完成
	var again := first and quest_ui.past_button().visible and quest_ui.past_button().text == "Finish past quests  x1"
	await _mouse_click(quest_ui.past_button().get_global_rect().get_center())
	await _step(2)
	again = again and player.level == 7 and quests.is_done("ruins_sweep") and quest_ui.status_text() == "Finished past quests  x1" \
		and quest_ui.past_button().visible and quest_ui.past_button().text == "Finish past quests  x1"
	await _mouse_click(quest_ui.past_button().get_global_rect().get_center())
	await _step(2)
	_check(offered and first and again and player.level == 9 and quests.is_done("tower_pass") and quest_ui.status_text() == "Finished past quests  x1"
		and not quest_ui.past_button().visible and player.inventory.count_of("slime_jelly") == jelly0 and quests.past_quests(player).is_empty(),
		"QUEST UI: two levels past the first main quests the button appears ('Finish past quests x2'); each click completes the past main quests with their rewards - announced above the player's head, one line each - and the levels gained make the next ones past, until the whole line is done (collected items are not taken)")

	for id: String in prior_exp:
		QuestDB.quest(id).rewards["exp"] = prior_exp[id]
	# --- 已完成的那一页: 可重复的任务写完成过几次, 别的写种类; 都按表里的顺序
	quests.done["gel_for_the_smith"] = 2
	quests.changed.emit()
	await _mouse_click(quest_ui.tab_button(2).get_global_rect().get_center())
	var twice: bool = quest_ui.tab() == QuestUI.Tab.DONE and quest_ui.row_count() == 5 and quest_ui.row(0).title_text() == "Slime Hunt" and quest_ui.row(0).note_text() == "Main quest" \
		and quest_ui.row(1).title_text() == "The Old Greenhouse" and quest_ui.row(1).note_text() == "Main quest" and quest_ui.row(2).title_text() == "Gel for the Smith" and quest_ui.row(2).note_text() == "x2" \
		and quest_ui.row(3).title_text() == "Sweep the Ruins"
	quests.done.erase("gel_for_the_smith")
	quests.changed.emit()
	_check(twice and quest_ui.row_count() == 4 and not quest_ui.track_button().is_visible_in_tree(), "QUEST UI: on the Completed page a quest done more than once says how many times, the others their kind, in the table's order - nothing to track or abandon here")

	# --- 交了这个 NPC 唯一的事: 面板当场收起(北区那个卫兵: 主线都交过了, 只剩临时加的一个送信任务)
	var errand := QuestDef.new()
	errand.id = "tmp_errand"
	errand.display_name = "Errand"
	errand.giver = "merchant"
	errand.turn_in = "north_guard"
	errand.goals.append(QuestDB.parse_goal({"type": "talk", "npc": "blacksmith"}, "test", QuestGoal.QUEST_TYPES))
	QuestDB._quests.append(errand)
	quests.accept(errand, player.level)
	quests.note("talk:blacksmith", 1, player)
	await _press("toggle_quests")
	var north := town.place_at(Vector2i(0, -1))
	town.jump_to(north.cell)
	await _step(2)
	var receiver := _npc_of(north, "Guard")
	player.global_position = receiver.global_position + Vector2(40.0, 30.0)
	await _step(2)
	await _press("pick_up")
	await _step(2)
	var last_offer: bool = quest_ui.talk_open() and quest_ui.talk_row_count() == 1 and quest_ui.talk_row(0).title_text() == "Errand" and quest_ui.talk_action(0).text == "Complete"
	await _mouse_click(quest_ui.talk_action(0).get_global_rect().get_center())
	await _step(2)
	_check(last_offer and quests.is_done("tmp_errand") and not quest_ui.talk_open() and game.dialog_npc == null and receiver.quest_mark == QuestLog.Mark.NONE,
		"QUEST UI: turning in the only thing an NPC has a hand in closes the panel at once")
	QuestDB._quests.pop_back()
	for f: Node in main.get_node("FX").get_children():
		f.queue_free()
	await _step(2)

	# --- 头顶的飘字: 只有解锁的报信、没有升级 / SP 的那一帧(交任务开出的区域), 解锁的头一行排在升级的位置上(和任务提示隔一行);
	#     三个没有奖励的成就同一帧达成(任务提示三句); 再多几行解锁, 第三句提示让到它们上面; 第四句再上一行
	var area_batch: Array[GameData.AreaDef] = [WorldDB.area("strum")]
	var hall_batch: Array[GameData.DungeonDef] = [WorldDB.dungeon("sealed_hall")]
	game.unlocks_announced.emit(area_batch, hall_batch)
	quests.note_all(["kill:ogre", "break:", "clear:"], 99, player)
	var feet := player.global_position
	var area_line := _floating_newest(main, "%s unlocked" % I18n.t(WorldDB.area("strum").display_name))
	var hall_line := _floating_newest(main, "%s unlocked" % I18n.t(WorldDB.dungeon("sealed_hall").display_name))
	var notice_lines: Array[float] = []   # 三个成就的提示各在哪一行(次序看日志怎么数的, 只看行号)
	for f: Node in main.get_node("FX").get_children():
		if f is FloatingText and (f as FloatingText).text.begins_with("Achievement  ·  "):
			notice_lines.append(snappedf((f as FloatingText).position.y - feet.y, 1.0))
	notice_lines.sort()
	_check(area_line != null and hall_line != null and notice_lines == [-248.0, -136.0, -110.0] \
		and is_equal_approx(area_line.position.y, feet.y - 168.0) and is_equal_approx(hall_line.position.y, feet.y - 194.0),
		"QUEST UI: unlock lines that come without a level-up (a quest opened the area) stack one line above the quest notices instead of on them")
	for f: Node in main.get_node("FX").get_children():
		f.queue_free()
	var auto := QuestDef.new()
	auto.id = "tmp_auto"
	auto.display_name = "Auto"
	auto.giver = "merchant"
	auto.kind = QuestDef.Kind.DAILY
	auto.auto = true
	auto.goals.append(QuestDB.parse_goal({"type": "break", "count": 1}, "test", QuestGoal.QUEST_TYPES))
	QuestDB._quests.append(auto)
	quests.accept(auto, player.level)
	await _step(2)
	var area_batch2: Array[GameData.AreaDef] = [WorldDB.area("strum"), WorldDB.area("absus")]
	var hall_batch2: Array[GameData.DungeonDef] = [WorldDB.dungeon("sealed_hall"), WorldDB.dungeon("tower_summit")]
	game.unlocks_announced.emit(area_batch2, hall_batch2)
	quests.note_all(["item:slime_jelly", "quest:", "quest:main"], 99, player)
	quests.note("break:", 99, player)
	var unlocked_lines: Array[float] = []
	for f: Node in main.get_node("FX").get_children():
		if f is FloatingText and (f as FloatingText).text.ends_with("unlocked"):
			unlocked_lines.append(snappedf((f as FloatingText).position.y - feet.y, 1.0))
	unlocked_lines.sort()
	var auto_line := _floating_node(main, "Quest completed  ·  Auto")
	var jelly_line := _floating_node(main, "Achievement  ·  Jelly Collector")
	var runner_line := _floating_node(main, "Achievement  ·  Errand Runner")
	var liner_line := _floating_node(main, "Achievement  ·  On the Main Line")
	_check(unlocked_lines == [-246.0, -220.0, -194.0, -168.0] and auto_line != null and jelly_line != null and runner_line != null and liner_line != null \
		and is_equal_approx(jelly_line.position.y, feet.y - 110.0) and is_equal_approx(runner_line.position.y, feet.y - 136.0) and is_equal_approx(liner_line.position.y, feet.y - 272.0) \
		and is_equal_approx(auto_line.position.y, feet.y - 298.0),
		"QUEST UI: with more unlock lines the third and fourth quest notices move above them, a line apart")
	QuestDB._quests.pop_back()
	for f: Node in main.get_node("FX").get_children():
		f.queue_free()
	await _step(2)
	player.gain_exp(CharacterDB.exp_to_next(player.level) - player.exp)
	game.difficulty_unlocked.emit(WorldDB.dungeon("forest_trail"), WorldDB.difficulties()[1])
	var lift2 := _floating_node(main, "LEVEL UP!  Lv.10")
	var next2 := _floating_node(main, "%s difficulty unlocked" % I18n.t(WorldDB.difficulties()[1].display_name))
	var tp2 := _floating_node(main, "TP +1")   # 10 级起每级得一点 TP
	var sp2: FloatingText = null
	for f: Node in main.get_node("FX").get_children():
		if f is FloatingText and (f as FloatingText).text.begins_with("SP +"):
			sp2 = f
	_check(lift2 != null and next2 != null and sp2 != null and tp2 != null and is_equal_approx(lift2.position.y, feet.y - 168.0) and is_equal_approx(tp2.position.y, feet.y - 194.0) \
		and is_equal_approx(next2.position.y, feet.y - 220.0) and is_equal_approx(sp2.position.y, feet.y - 136.0) and _floating_node(main, "Achievement  ·  Seasoned Adventurer") != null,
		"QUEST UI: a level-up (with its SP line, the TP a level from 10 on brings and the achievement it unlocks) and a newly opened difficulty in one frame stack - a line each, nothing on top of anything")
	# 升一级(带 SP; 10 级起还带一行 TP)、同一帧开出三行解锁、又达成三个成就: 升级在 -194、TP 在 -220、解锁三行到 -300, 第三句任务提示让到它们上面(隔一行, -326)。
	# 先悄悄升到 11 级(测试数据里 11 级自己会开出雷霆峡谷 / 风暴沙海两行), 收掉飘字; 下面那一次升到 12 级, 12 级不开出什么,
	# 解锁的行数才是下面数出来的那三行
	for f: Node in main.get_node("FX").get_children():
		f.queue_free()
	await _step(2)
	player.gain_exp(CharacterDB.exp_to_next(player.level) - player.exp)
	await _step(2)
	for f: Node in main.get_node("FX").get_children():
		f.queue_free()
	await _step(2)
	player.gain_exp(CharacterDB.exp_to_next(player.level) - player.exp)
	var no_areas: Array[GameData.AreaDef] = []
	var tower_floors: Array[GameData.DungeonDef] = [WorldDB.dungeon("tower_base"), WorldDB.dungeon("sealed_hall"), WorldDB.dungeon("tower_summit")]
	game.unlocks_announced.emit(no_areas, tower_floors)
	quests.note_all(["kill_rank:boss", "clear:forest_trail", "loot:"], 99, player)
	var tower_lines: Array[float] = []
	var third_notices: Array[float] = []
	for f: Node in main.get_node("FX").get_children():
		if f is FloatingText and (f as FloatingText).text.ends_with("unlocked"):
			tower_lines.append(snappedf((f as FloatingText).position.y - feet.y, 1.0))
		elif f is FloatingText and (f as FloatingText).text.begins_with("Achievement  ·  "):
			third_notices.append(snappedf((f as FloatingText).position.y - feet.y, 1.0))
	tower_lines.sort()
	third_notices.sort()
	var lift3 := _floating_node(main, "LEVEL UP!  Lv.12")
	var tp3 := _floating_node(main, "TP +1")
	_check(tower_lines == [-300.0, -274.0, -248.0] and third_notices == [-326.0, -136.0, -110.0] and lift3 != null and is_equal_approx(lift3.position.y, feet.y - 194.0) \
		and tp3 != null and is_equal_approx(tp3.position.y, feet.y - 220.0),
		"QUEST UI: a level-up with three unlock lines under it pushes the third quest notice above all of them, a line clear of the last")
	await _step(90)

	# --- 说话的面板的标题是 NPC 登记的名字, 不是摆设自己身上那个 label
	var ghost := Prop.new()
	ghost.npc = "merchant"
	ghost.label = "Whatever"
	quest_ui.open_talk(ghost)
	var ghost_title: bool = quest_ui.talk_open() and quest_ui.talk_title_text() == TownDB.npc_name("merchant") and TownDB.npc_name("merchant") == "Merchant"
	quest_ui.closed_by_game()
	_check(ghost_title and not quest_ui.talk_open(), "QUEST UI: the talk panel is titled by the NPC's registered name, whatever label the prop itself carries")
	ghost.free()   # 没进场景树的节点得自己放掉, 不然退出时报泄漏

	# --- 收横幅的时候排在后面的也不要了(换地点就是这样)
	hud.show_banner("Hold", Color.WHITE, 0.0)
	hud.queue_banner("Later", Color.WHITE, 0.2)
	hud.hide_banner()
	hud.show_banner("Now", Color.WHITE, 0.1)
	await _step(45)
	_check(hud._banner.text == "Now" and is_zero_approx(hud._banner.modulate.a), "QUEST UI: hiding the banner drops what was waiting behind it - it does not turn up after the next one")

	# --- 换地点收起说话的面板(铁匠那儿总有可接的重复任务)
	await _step(60)
	var west := town.place_at(Vector2i(-1, 0))
	town.jump_to(west.cell)
	await _step(2)
	var smith := _npc_of(west, "Blacksmith")
	player.global_position = smith.global_position + Vector2(70.0, 50.0)
	await _step(2)
	await _press("pick_up")
	await _step(2)
	var talking: bool = quest_ui.talk_open() and game.dialog_npc == smith
	await game.enter_town()
	await _step(2)
	_check(talking and not quest_ui.talk_open() and game.dialog_npc == null and quest_ui.npc() == null, "QUEST UI: changing the place closes the talk panel")
	await _drop(main)

# ---------------------------------------------------------------- 任务 / 成就: 存档
## 任务日志进存档(版本 4): 接着的任务(每个目标接的时候的计数 / 追踪没)、完成过几次、每日任务的日子、终身的计数、达成了的成就。
## 写出去再读回来一样, 成就点不信存档里的(按达成了的重算); 写坏的丢掉 / 夹回来, 都报出来; 版本 3 的存档照读(空的任务日志);
## 日志改了记一笔要存, 关了游戏再开、接着上回的
func _test_quests_save() -> void:
	QuestLog.clock = 1700000000.0
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var quests := player.quests
	var hunt := QuestDB.quest("slime_hunt")
	var crates := QuestDB.quest("smash_crates")
	quests.note("kill:slime", 4, player)
	quests.note("kill:", 4, player)
	quests.accept(hunt, player.level)
	quests.note("kill:slime", 2, player)
	quests.note("kill:", 2, player)
	quests.track("slime_hunt", false)
	quests.accept(crates, player.level)
	quests.note("break:", 3, player)
	quests.note("kill:", 4, player)
	quests.note("kill_rank:boss", 1, player)
	var raw: Dictionary = quests.to_save()
	_check(SaveDB.VERSION == 14 and raw == {"active": {"slime_hunt": {"since": [4], "tracked": false}, "smash_crates": {"since": [0], "tracked": false}}, "done": {}, "day": {},
		"counters": {"kill:slime": 6, "kill:": 10, "break:": 3, "kill_rank:boss": 1}, "achieved": ["slayer_1"]},
		"QUEST SAVE: the quest log saves the quests taken (the count each goal started from, tracked or not), how often each quest was done, the reset day of dailies, the lifetime counters and the achievements unlocked")
	# JSON 里数字都是 float, 和真读文件一样
	var back := QuestLog.new()
	back.apply_save(JSON.parse_string(JSON.stringify(raw)))
	var round: bool = back.to_save() == raw and not raw.has("points") and back.points == 10 and back.stage() == 0 and back.tracked().is_empty() \
		and back.progress_of(hunt, 0, null) == 2 and back.progress_of(crates, 0, null) == 3 and back.active["slime_hunt"]["since"] is PackedInt64Array \
		and typeof(back.count("kill:")) == TYPE_INT and player.to_save().has("quests") and game.progress()["player"]["quests"] == raw
	# 旧档里对应的 since 分别是食人魔、凝胶和木桶，不能拿它们扣除真实通关次数。
	var legacy := QuestLog.new()
	legacy.apply_save({"active": {"ruins_sweep": {"since": [7, 0], "tracked": true}},
		"done": {"slime_hunt": 1, "trail_report": 1}, "counters": {"kill:ogre": 9, "clear:thunder_ruins": 1}})
	_check(legacy.is_done("trail_report") and legacy.tracked().has("ruins_sweep") and legacy.progress_of(QuestDB.quest("ruins_sweep"), 0, player) == 1,
		"QUEST SAVE: old ogre baseline cannot subtract a prior Hive clear or reset completed story and tracking")
	legacy.apply_save({"active": {"tower_pass": {"since": [0, 7], "tracked": true}},
		"done": {"ruins_sweep": 1}, "counters": {"break:barrel": 9, "clear:thunder_ruins": 1}})
	var pass_quest := QuestDB.quest("tower_pass")
	var locked := legacy.progress_of(pass_quest, 0, player) == 0
	legacy.note("clear:root_labyrinth")
	_check(locked and legacy.progress_of(pass_quest, 0, player) == 1 and legacy.times_done("ruins_sweep") == 1,
		"QUEST SAVE: old barrel counts cannot stand in for the Root Labyrinth and the first real clear is recognized")

	var lied := raw.duplicate(true)
	lied["points"] = 999
	var again := QuestLog.new()
	again.apply_save(lied)
	_check(round and again.points == 10,
		"QUEST SAVE: it reads back the same from JSON (the progress is still 2 / 3 and 3 / 5) and goes into the character's and the game's save; the achievement points are recomputed from what was unlocked - a saved number is not believed")

	# ---- 写坏的: 丢掉 / 夹回来, 都报出来
	var sample := _sample_save()
	(sample["player"] as Dictionary)["quests"] = {
		"active": {
			"slime_hunt": {"since": [-3, 9], "tracked": "yes"},
			"no_such_quest": {"since": [], "tracked": true},
			"smash_crates": 5,
			"tower_pass": {"since": 3, "tracked": true},
			"ruins_sweep": {},
		},
		"done": {"slime_hunt": 2.0, "gel_for_the_smith": -1, "no_such_quest": 1, "boss_tusk": "x", "tower_pass": 0},
		"day": {"smash_crates": 77, "no_such_quest": 3, "trail_report": 2.5},
		"counters": {"kill:": 12.0, "kill_rank:boss": 2, "kill:no_such_monster": 3, "bogus": 1, "talk:merchant": 1, "item:slime_jelly": 0, "quest:main": 1, "quest:nope": 1, "talk:": 1,
			"kill_rank:king": 1, "clear:nope": 1, "break:nope": 1, "talk:nobody": 1, "item:nope": 1, "zzz:x": 1},
		"achieved": ["slayer_1", "slayer_1", "no_such", 5],
	}
	var clean := _clean_save(sample)
	var fixed: Dictionary = clean["player"]["quests"]
	var repaired := fixed == {"active": {"slime_hunt": {"since": PackedInt64Array([0]), "tracked": false}, "tower_pass": {"since": PackedInt64Array([0, 0]), "tracked": true}, "ruins_sweep": {"since": PackedInt64Array([0, 0]), "tracked": false}},
		"done": {"slime_hunt": 2}, "day": {"smash_crates": 77, "trail_report": 0}, "counters": {"kill:": 12, "kill_rank:boss": 2, "talk:merchant": 1, "item:slime_jelly": 0, "quest:main": 1}, "achieved": ["slayer_1"]}
	_check(repaired, "QUEST SAVE: a broken quest log is repaired - unknown quests / counters / achievements and entries of the wrong shape dropped, negative counts clamped, missing counts / flags filled in, a quest done 0 times not kept  [%s]" % str(SaveDB.errors))
	_check(SaveDB.errors.size() == 23, "QUEST SAVE: every repair is reported once  [%s]" % str(SaveDB.errors))
	var odd := _sample_save()
	(odd["player"] as Dictionary)["quests"] = {"active": 5, "done": "x", "counters": [], "achieved": "no", "day": 1.5}
	clean = _clean_save(odd)
	_check(clean["player"]["quests"] == {"active": {}, "done": {}, "day": {}, "counters": {}, "achieved": []} and SaveDB.errors.size() == 5, "QUEST SAVE: blocks of the wrong type count as empty, each said once  [%s]" % str(SaveDB.errors))

	# ---- 版本 3 的存档(没有任务日志)照读
	clean = _clean_save(_sample_save())
	var empty: bool = SaveDB.errors.is_empty() and clean["player"]["quests"] == {"active": {}, "done": {}, "day": {}, "counters": {}, "achieved": []}
	await _step(2)   # 让上面改过的任务日志先自动存掉: 不然这一帧的末尾会把刚写进去的样例盖掉
	SaveDB.write(_sample_save())
	await _drop(main)
	main = await _spawn_saved()
	quests = _player(main).quests
	_check(empty and quests.to_save() == {"active": {}, "done": {}, "day": {}, "counters": {}, "achieved": []} and quests.points == 0 and quests.stage() == 0 and quests.tracked().is_empty(),
		"QUEST SAVE: a version 3 save (no quest log in it) still loads: nothing taken, nothing done, no counters, no achievements")

	# ---- 日志改了: 记一笔要存; 关了游戏再开, 接着上回的
	await _drop(main)
	main = await _spawn()
	game = _game(main)
	player = _player(main)
	quests = player.quests
	quests.accept(hunt, player.level)
	quests.note("kill:slime", 1, player)
	quests.accept(crates, player.level)
	var writes := SaveDB.writes
	var stale := game._save_dirty and (SaveDB.read()["player"]["quests"]["active"] as Dictionary).is_empty()
	await _step(1)
	var data := SaveDB.read()
	var saved := stale and SaveDB.writes == writes + 1 and not game._save_dirty and int(data["player"]["quests"]["counters"]["kill:slime"]) == 1 \
		and int(data["player"]["quests"]["active"]["slime_hunt"]["since"][0]) == 0 and (data["player"]["quests"]["active"] as Dictionary).size() == 2 and typeof(data["player"]["quests"]["active"]["smash_crates"]["tracked"]) == TYPE_BOOL
	raw = quests.to_save()
	await _drop(main)
	main = await _spawn_saved()
	game = _game(main)
	player = _player(main)
	quests = player.quests
	var hud: CanvasLayer = main.get_node("HUD")
	_check(saved and quests.to_save() == raw and quests.tracked() == ["slime_hunt"] and hud.tracker_texts() == PackedStringArray(["TRACKED", "Slime Hunt", "Defeat  Slime   1 / 3"])
		and not game._save_dirty and quests.progress_of(crates, 0, player) == 0,
		"QUEST SAVE: taking a quest / noting a kill marks the save dirty and it is written at the end of the frame; quitting and starting again, the quest log - and the tracker with it - is back where it was")
	# ---- 读档之后任务日志再看一遍: 存档里的计数早就够了一个成就、却没记着达成(版本升上来的老存档就是这样) -> 一读进来就达成, 顺手写盘
	await _drop(main)
	var data2: Dictionary = SaveDB.read()
	(data2["player"]["quests"] as Dictionary)["counters"]["kill:"] = 30.0
	(data2["player"]["quests"] as Dictionary)["achieved"] = []
	SaveDB.write(data2)
	main = await _spawn_saved()
	quests = _player(main).quests
	var caught_up: bool = quests.achieved.has("slayer_1") and quests.points == 10
	await _step(2)
	_check(caught_up and (SaveDB.read()["player"]["quests"]["achieved"] as Array).has("slayer_1"),
		"QUEST SAVE: loading a save checks the quest log once - counters that already satisfy an achievement unlock it at once, and it is saved")
	QuestLog.clock = -1.0
	await _drop(main)

## 普通模式下商店货单、鼠标报价和成本提示。独立存档，确认框全部取消。
func _test_counters() -> void:
	var regions := {}
	for id in ShopDB.ids():
		var icon := RealmArt.crop(RealmArt.find("counters", id))
		if icon != null and icon.get_width() > 5 * icon.get_height():
			regions[icon.region] = true
	_check(regions.size() == 3, "COUNTER: three separate panoramic shop signs")
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var game := _game(main)
	var shop: ShopUI = main.get_node("ShopUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var inv := game.player.inventory
	var point := func(index: int) -> Vector2:
		return shop.row(index).get_global_rect().get_center()
	var page := func(tab: int) -> void:
		await _mouse_click(shop.tab_button(tab).get_global_rect().get_center())
		await _step(4)
	var town := game.place as PlaceMap
	town.jump_to(Vector2i.DOWN)
	game.player.global_position = _npc_of(town.current, "Merchant").global_position + Vector2(120, 20)
	await _step(4)
	game.open_shop("general_store")
	await _step(6)
	var desk := shop.window().get_global_rect()
	_check(shop.is_open() and shop._sign.picture != null and shop._sign.picture.region.position.y > 0 and shop.row_count() == 13
		and Rect2(0, 100, 620, 516).encloses(desk) and shop._scroll.get_global_rect().encloses(shop.row(4).get_global_rect()), "COUNTER: general store keeps the first five entries below the HUD and above the action bar")
	var initial := inv.to_save()
	await _mouse_move(point.call(0))
	await _step(3)
	var quote := shop.row(0).offer
	_check(quote.marker.contains("8") and quote.total == 20 and not quote.blocked and shop._summary.text.contains("130 G")
		and items._tooltip.visible and not items._tooltip.get_global_rect().intersects(desk) and not items._comparison.visible, "COUNTER: owned count includes quick slots, and the potion tooltip leaves the goods visible")
	var shift := InputEventMouseMotion.new()
	shift.position = _to_window(point.call(0))
	shift.global_position = shift.position
	shift.shift_pressed = true
	Input.parse_input_event(shift)
	await _step(3)
	quote = shop.row(0).offer
	_check(quote.batch == 10 and quote.total == 200 and quote.blocked and shop._summary.text.contains("50 G") and items._tt_price.text.contains("200 G")
		and inv.to_save() == initial, "COUNTER: Shift previews the batch total and shortfall without spending")
	await _mouse_click(point.call(0), MOUSE_BUTTON_LEFT, true)
	await _step(3)
	_check(inv.to_save() == initial and shop.status_text() == "Not enough gold", "COUNTER: an unaffordable batch is rejected in full")
	await _mouse_click(point.call(0))
	await _step(4)
	_check(inv.gold == 130 and inv.count_of("potion_hp_small") == 9 and shop.row(0).offer.total == 20 and shop.row(0).offer.marker.contains("9"), "COUNTER: a single purchase refreshes price, stock and wallet")
	await page.call(ShopUI.Tab.SELL)
	_check(shop.row(0).offer.credit and shop.row(0).offer.total == 30, "COUNTER: sale proceeds use the whole stack")
	await _mouse_click(point.call(0))
	await _step(4)
	await page.call(ShopUI.Tab.BUYBACK)
	await _mouse_move(point.call(0))
	await _step(4)
	_check(items._comparison.is_visible_in_tree() and items._compare_title.text.contains("Training Sword") and items._compare_rows.get_child_count() == 4
		and inv.gold == 160 and shop.row(0).offer.total == 30, "COUNTER: buyback compares the sold sword to the worn one before payment")
	await _mouse_click(point.call(0))
	await _step(4)
	_check(inv.gold == 130 and shop.empty_text() == "Nothing sold yet" and shop.window().get_global_rect() == desk, "COUNTER: an empty list retains its label and layout")
	game.close_shop()
	town.jump_to(Vector2i.LEFT)
	game.player.global_position = _npc_of(town.current, "Blacksmith").global_position + Vector2(140, 20)
	await _step(4)
	game.open_shop("forge")
	await _step(5)
	await _mouse_move(point.call(0))
	await _step(4)
	_check(shop._sign.picture != null and shop._sign.picture.region.position.y == 0 and shop.tabs().size() == 8
		and items._comparison.is_visible_in_tree() and items._compare_title.text.contains("Training Sword"), "COUNTER: blacksmith loads its own sign and compares stock against equipped gear")
	var sword: ItemStack = inv.equipped.weapon
	sword.plus = 12
	sword.durability = 0
	inv.add_gold(6000)
	inv.add(ItemDB.item("iron_scrap"), 30)
	inv.add(ItemDB.item("forge_ticket"))
	inv.changed.emit()
	await page.call(ShopUI.Tab.REPAIR)
	var cost := inv.repair_costs()
	_check(shop.row(0).offer.wear == 0 and shop.row(0).offer.description.contains("Broken") and shop.row(0).offer.total == cost, "COUNTER: a broken weapon shows its exact repair cost")
	var gold := inv.gold
	await _mouse_click(shop.repair_all_button().get_global_rect().get_center())
	await _step(4)
	_check(inv.gold == gold - cost and not sword.is_broken() and shop.row_count() == 0 and shop.repair_all_button().disabled, "COUNTER: repair all clears wear and charges once")
	await page.call(ShopUI.Tab.ENHANCE)
	await _mouse_move(point.call(0))
	await _step(5)
	var before := inv.to_save()
	quote = shop.row(0).offer
	_check(quote.marker.contains("25%") and quote.description.contains("ticket") and quote.materials.contains("Iron Scrap") and not quote.blocked
		and not items._comparison.visible and shop._gain_lines(sword).size() == 2 and shop._gain_lines(sword)[0].ends_with("+6"), "COUNTER: reinforcement shows exact gains, chance, protection and material costs")
	await _mouse_click(point.call(0))
	await _step(4)
	_check(shop.confirm_open() and not items._tooltip.visible and shop.confirm_hint_text().contains("ticket") and shop._confirm_quote.text.contains("Iron Scrap")
		and shop._confirm_icon.texture == RealmArt.item_icon(sword.def), "COUNTER: the protected quote includes the exact item, materials and reset risk")
	await _press("ui_cancel")
	await _mouse_click(shop.ticket_button().get_global_rect().get_center())
	await _step(3)
	await _mouse_click(point.call(0))
	await _step(4)
	_check(shop.confirm_open() and shop.row(0).offer.description.contains("destroys") and shop.confirm_hint_text().contains("destroyed"), "COUNTER: turning off protection exposes the break risk before and during confirmation")
	await _press("ui_cancel")
	_check(inv.to_save() == before, "COUNTER: cancelled quotes consume no materials or tickets")
	await page.call(ShopUI.Tab.DISASSEMBLE)
	await _mouse_click(point.call(1))
	await _step(4)
	_check(shop.confirm_open() and shop._confirm_quote.text.contains("Elemental Shard") and shop._confirm_quote.text.contains("7-10"), "COUNTER: rare gear confirmation lists the disassembly range")
	await _press("ui_cancel")
	var rng := RandomNumberGenerator.new()
	rng.seed = 8501
	var blade := ItemDB.item("moonlit_sabre")
	inv.add(blade)
	var sabre := inv.stack_at(_ref_of(inv, blade.id))
	sabre.affixes = GearDB.roll_affixes(blade, rng)
	inv.changed.emit()
	await page.call(ShopUI.Tab.REROLL)
	await _mouse_click(point.call(0))
	await _step(4)
	_check(shop.row_count() == 6 and shop._scroll.get_global_rect().encloses(shop.row(5).get_global_rect())
		and shop.row(5).offer.total == GearDB.affix_reroll_cost(blade).gold, "COUNTER: all four affixes and the reroll action fit at once")
	await _mouse_click(point.call(1))
	await _step(4)
	_check(sabre.locked_affixes() == 1 and shop.row(1).offer.amount == "Unlock", "COUNTER: a locked line exposes the correct next action")
	await page.call(ShopUI.Tab.SELL)
	inv.add_gold(ShopDB.gold_max())
	await _step(5)
	_check(shop.row(0).offer.balance.contains("receive 0 G") and shop.row(0).offer.blocked, "COUNTER: the wallet limit is reflected in the sale preview")
	I18n.set_locale("zh_CN")
	await _press("toggle_inventory")
	await _step(5)
	_check(shop.is_open() and items.is_open() and not shop.window().get_global_rect().intersects(items._window.get_global_rect())
		and shop.title_text() == I18n.t("Forge") and not shop.row(0).offer.balance.contains("receive"), "COUNTER: changing language and opening the bag keep the counter usable")
	I18n.set_locale("en")
	game.close_shop()
	await _drop(main)
	Game.dev_mode = dev

## 普通模式：对白随目标推进，手册保留所选任务，手动交付才显示结算。走真实按钮和背包。
func _test_dialogue() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	var log := p.quests
	var inv := p.inventory
	var q: QuestUI = main.get_node("QuestUI")
	var hud: CanvasLayer = main.get_node("HUD")
	var town := game.place as PlaceMap
	var visit := func(cell: Vector2i, role: String, dx: int) -> void:
		town.jump_to(cell)
		p.global_position = _npc_of(town.current, role).global_position + Vector2(dx, 26)
		await _step(6)
		await _press("pick_up")
		await _step(6)
	var click := func(control: Control) -> void:
		await _mouse_click(control.get_global_rect().get_center())
		await _step(5)
	await visit.call(Vector2i.DOWN, "Merchant", 151)
	var bounds := q.talk_window().get_global_rect()
	var offer := q.talk_detail_texts()
	_check(q.talk_open() and Rect2(0, 100, 600, 517).encloses(bounds) and q._speaker.banner != null and q._speaker.person == "Merchant"
		and q._speaker.place == "South Street" and q.talk_shop_button().text == "General Store" and q._primary.text == "Take quest"
		and offer[0].contains("flowerpot") and offer.has("60 EXP") and offer.has("30 G") and offer.has("1 QP"), "DIALOGUE: illustrated merchant, translated district, actual rewards and separate action targets")
	var all_lines := true
	I18n.set_locale("zh_CN")
	await _step(4)
	for quest in QuestDB.quests():
		var keys := RealmArt.find("quest_lines", quest.id)
		all_lines = all_lines and keys.has("offer") and keys.has("active") and (quest.auto or keys.has("ready"))
		for key: String in keys.values():
			all_lines = all_lines and I18n.t(key) != key
	_check(all_lines and q.talk_detail_texts()[0].contains("花盆") and q._speaker.place == "南街" and q.talk_shop_button().text == "杂货铺"
		and q._primary.text == "接取任务", "DIALOGUE: changing language updates open dialogue, all authored lines have a translation")
	I18n.set_locale("en")
	await _step(4)
	await click.call(q.talk_shop_button())
	_check(not q.talk_open() and game.shop != null and log.active.is_empty(), "DIALOGUE: visiting the counter never takes a quest")
	await _press("ui_cancel")
	await _press("pick_up")
	await _step(6)
	await click.call(q._primary)
	log.note("kill:slime", 2, p)
	await _step(4)
	_check(log.active.has("slime_hunt") and q.talk_detail_texts()[0].contains("socks") and q.talk_row(0).right_text().ends_with("2 / 3")
		and q.talk_detail_texts().has("2 / 3") and not hud.tracker_panel().visible and q._primary.text == "Quest journal"
		and q.talk_window().get_global_rect() == bounds, "DIALOGUE: active conversation and single-goal count reflect real kills without a stray tracker heading")
	await click.call(q._primary)
	_check(q.is_open() and not q.talk_open() and q.selected() == "slime_hunt" and q.detail_texts().has("2 / 3") and q.row(0).right_text() == "2 / 3"
		and hud.tracker_panel().visible and Rect2(0, 98, 1280, 518).encloses(q.window().get_global_rect()), "DIALOGUE: the journal opens on that active quest inside the HUD margins")
	await click.call(q.abandon_button())
	_check(q.confirm_open() and q.confirm_title_text() == "Abandon this quest?", "DIALOGUE: abandoning still requires confirmation")
	await click.call(q.confirm_cancel())
	await _press("toggle_quests")
	log.note("kill:slime", 1, p)
	await _press("pick_up")
	await _step(6)
	_check(q._primary.text == "Hand in" and q.talk_detail_texts()[0].contains("petals") and q.talk_detail_texts().has("3 / 3"), "DIALOGUE: the ready line follows completion and introduces the next request")
	inv.gold = ShopDB.gold_max() - 7
	await click.call(q._primary)
	_check(log.is_done("slime_hunt") and q._talk_selected == "trail_report" and not log.active.has("trail_report") and q.receipt.visible
		and q.receipt.gains.text.contains("+7 G") and not q.receipt.gains.text.contains("+30 G") and q.receipt.extra.text.contains("SP +100")
		and not q.receipt.get_global_rect().intersects(bounds), "DIALOGUE: receipt reports the clamped gold and SP, next quest is offered but never accepted")
	inv.gold = 0
	await click.call(q._primary)
	_check(q.talk_detail_texts().has("Report to Guard  ·  Market Square") and q.talk_detail_texts()[0].contains("fountain")
		and q.talk_detail_texts().has("0 / 1"), "DIALOGUE: cross-district hand-in includes the destination, not only the NPC role")
	await _press("ui_cancel")
	_check(hud.tracker_panel().visible and hud.tracker_texts().has("Report to Guard  ·  Market Square"), "DIALOGUE: the field tracker keeps the hand-in location after leaving the shopkeeper")
	p.gain_exp(60)   # 同上，模拟实际通关经验
	log.note("clear:forest_trail", 1, p)
	await visit.call(Vector2i.ZERO, "Guard", 155)
	_check(q.talk_open() and q._speaker.portrait != null and q._speaker.scenery != null and q._speaker.banner == null and not q.talk_shop_button().visible
		and q.talk_detail_texts()[0].contains("roadblock") and q.talk_detail_texts().count("1 / 1") == 2, "DIALOGUE: guard has a district portrait and two complete objectives without a counter")
	var potion := ItemDB.item("potion_hp_small")
	var count := inv.count_of(potion.id)
	var space := inv.room_for(potion)
	inv.add(potion, space)
	await _step(4)
	await click.call(q._primary)
	_check(q.talk_open() and not q.receipt.visible and q.talk_status_text().contains("Make room") and log.active.has("trail_report")
		and inv.gold == 0 and p.level == 2 and q.handing_in.is_empty(), "DIALOGUE: failed hand-in keeps selection and payment intact, with retry guidance")
	inv.take_items(potion.id, space)
	await _step(4)
	await click.call(q._primary)
	_check(log.is_done("trail_report") and inv.gold == 80 and inv.count_of(potion.id) == count + 2 and q.receipt.visible and q.receipt.gains.text.contains("x2")
		and q.receipt.extra.text.contains("unlocked") and q.receipt.extra.text.contains("Lv.3") and q._talk_selected == "ruins_sweep", "DIALOGUE: retry grants once with the items, level and unlocked places together")
	await _press("toggle_quests")
	await click.call(q.tab_button(QuestUI.Tab.DONE))
	_check(not q.receipt.visible and q.detail_texts().has("Collected") and not q.detail_texts().has("0 / 3"), "DIALOGUE: completed page shows history instead of resetting live counters")
	await _press("toggle_quests")
	await visit.call(Vector2i.LEFT, "Blacksmith", 174)
	var gel := inv.count_of("slime_jelly")
	_check(q.talk_row_count() == 2 and q._speaker.banner != null and q.talk_detail_texts().has("Items due   Slime Jelly × 3")
		and q.talk_detail_texts().has("40 G") and q.talk_shop_button().text == "Forge", "DIALOGUE: material cost and repeatable payout shown before commitment")
	await click.call(q.talk_row(1))
	_check(q._talk_selected == "boss_tusk" and log.active.is_empty() and q.talk_detail_texts().has("Settled automatically")
		and not "Items due" in " ".join(q.talk_detail_texts()), "DIALOGUE: selecting another row only previews the automatic bounty")
	await click.call(q.talk_row(0))
	await click.call(q._primary)
	_check(q._primary.text == "Hand in" and inv.count_of("slime_jelly") == gel and q.talk_detail_texts().has("3 / 3"), "DIALOGUE: accepting with materials already held leaves them untouched")
	var pos := q._primary.get_global_rect().get_center()
	var second := InputEventMouseButton.new()
	second.position = _to_window(pos)
	second.global_position = second.position
	second.pressed = true
	second.double_click = true
	second.button_mask = MOUSE_BUTTON_MASK_LEFT
	second.button_index = MOUSE_BUTTON_LEFT
	Input.parse_input_event(second)
	await get_tree().process_frame
	await _mouse_up(pos)
	await _step(4)
	_check(log.active.has("gel_for_the_smith") and inv.count_of("slime_jelly") == gel, "DIALOGUE: double-clicking accept cannot silently spend materials")
	await click.call(q._primary)
	_check(inv.count_of("slime_jelly") == gel - 3 and inv.gold == 120 and q.receipt.visible and not q.receipt.extra.visible and q._primary.text == "Take quest",
		"DIALOGUE: explicit hand-in consumes exactly three, clears the old level summary and offers a repeat")
	await _press("ui_cancel")
	p.level = 5
	await visit.call(Vector2i.ZERO, "Instructor", -140)
	_check(q.talk_window().position.x > 640 and q.talk_row_count() == 2 and q.talk_detail_texts().has("Advance to Blade Saint")
		and q.talk_detail_texts().has("Choose your path at hand-in."), "DIALOGUE: instructor opens to the right and shows the advancement stakes")
	await click.call(q.talk_row(1))
	_check(q.talk_detail_texts().has("Advance to Berserker") and not log.active.has("path_of_fury"), "DIALOGUE: second path can be inspected safely")
	await _press("ui_cancel")
	p.level = QuestDB.past_after + 3
	await visit.call(Vector2i.ZERO, "Guard", 155)
	_check(not q.talk_detail_texts().has("Level exemption · No objectives or items required") and q.talk_detail_texts().has("0 / 1"),
		"DIALOGUE: an over-level story quest still shows the investigation until explicitly skipped")
	await _drop(main)
	Game.dev_mode = dev


## 用正式界面一路点过预览、接取、选关、结算和回城。另查数据来源与追踪生命周期。
func _test_guidance() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	var log := p.quests
	var q: QuestUI = main.get_node("QuestUI")
	var map: WorldMapUI = main.get_node("WorldMapUI")
	var hud: CanvasLayer = main.get_node("HUD")
	var town := game.place as PlaceMap
	var trail := WorldDB.dungeon("forest_trail")
	var click := func(control: Control) -> void:
		await _mouse_click(control.get_global_rect().get_center())
		await _step(5)
	var a := GameData.PlaceDef.new("a", "A")
	var b := GameData.PlaceDef.new("b", "B", Vector2i.RIGHT)
	a.exits.append(GameData.ExitDef.new(DungeonLayout.Dir.RIGHT))
	var book := GameData.MapDef.new("test", "Test")
	book.set_places([a, b], a.cell)
	_check(QuestRoute.path(book, a.cell, b.cell).is_empty(), "GUIDE: adjacent districts with only one exit are disconnected")
	var ogre := QuestDB.quest("path_of_fury").goals[0]
	_check(not QuestRoute.matches(ogre, WorldDB.dungeon("thunder_ruins")) and QuestRoute.matches(ogre, trail),
		"GUIDE: match the actual monster roster including bosses, not the district in the story")
	_check(QuestRoute.matches(QuestDB.parse_goal({"type": "break", "breakable": "barrel"}, "test", QuestGoal.QUEST_TYPES), WorldDB.dungeon("bloomway")), "GUIDE: barrels come from breakable tables")
	await _press("toggle_quests")
	await click.call(q.tab_button(1))
	await click.call(q.route_button())
	_check(map.is_open() and map._chart.visible and not q.is_open() and game.guide != null and game.guide.offer
		and game.guide.npc == "merchant" and log.active.is_empty() and log.tracked().is_empty(), "GUIDE: previewing the giver from the journal neither accepts nor tracks")
	await click.call(map._walk)
	_check(not map.is_open() and town.cell == Vector2i.ZERO and town.current.arena.guide_dir == DungeonLayout.Dir.DOWN, "GUIDE: on foot preserves position and marks the first exit")
	town.jump_to(Vector2i.DOWN)
	var merchant := _npc_of(town.current, "Merchant")
	p.global_position = merchant.global_position + Vector2(151, 22)
	await _step(6)
	_check(merchant.route_target and town.current.arena.guide_dir == -1, "GUIDE: on arrival the giver takes over from the exit")
	await _press("pick_up")
	await _step(6)
	await click.call(q.talk_action(0))
	await click.call(q.talk_leave_button())
	_check(game.guide != null and game.guide.suggested and game.guide.dungeon == trail and not merchant.route_target and log.tracked().has("slime_hunt"),
		"GUIDE: accepting replaces the giver with a suggested on-level hunting ground")
	_check(hud.town_map().steps == [Vector2i.DOWN, Vector2i.ZERO, Vector2i.LEFT] and town.current.arena.guide_dir == DungeonLayout.Dir.UP,
		"GUIDE: minimap and exit use the same shortest route via the square")
	await _press("toggle_world_map")
	_check(map.is_open() and map.zoomed_area() == null and not map._chart.visible and map._map.quest_route == game.guide and map.route_button().text.begins_with("Suggested"), "GUIDE: ordinary map opens on the world with a labelled suggestion")
	await _mouse_click(map._map.get_global_rect().get_center())
	_check(map._chart.visible, "GUIDE: the town on the world map opens the local route")
	await click.call(map._browse)
	await _mouse_click(map.area_center(WorldDB.area("sylvana")))
	_check(map.selected_dungeon() == trail and map.zoomed_area() == WorldDB.area("sylvana"), "GUIDE: choosing the highlighted continent zooms to the hunting ground")
	map.close()
	log.note("kill:slime", 3, p)
	_check(game.guide != null and game.guide.hand_in and merchant.route_target, "GUIDE: enough kills redirects to the hand-in NPC")
	log.complete("slime_hunt", p)
	log.accept(QuestDB.quest("trail_report"), p.level, p.class_id)
	await _step(5)
	await _press("toggle_quests")
	await click.call(q.tab_button(0))
	await click.call(q.route_button())
	_check(map.is_open() and not q.is_open() and map.selected_dungeon() == trail and game.guide != null and not game.guide.suggested
		and game.guide.index == 0 and map.route_button().text.begins_with("Locate"), "GUIDE: exact clear objective selects its dungeon from the active journal")
	var locked := WorldDB.dungeon("crystal_roots")
	await _mouse_click(map.marker_center(locked))
	_check(map.selected_dungeon() == locked and map.dungeon_locked() and map.enter_button().disabled, "GUIDE: browsing away keeps level locks enforced")
	map.close()
	await _press("toggle_world_map")
	_check(map.selected_dungeon() == locked, "GUIDE: ordinary map remembers manual exploration even during a quest")
	await click.call(map.route_button())
	_check(map.selected_dungeon() == trail and not map.enter_button().disabled, "GUIDE: explicit refocus restores the quest target")
	await click.call(map.district_button())
	_check(map._chart.visible and map._walk.is_visible_in_tree(), "GUIDE: region page links back to the town gate")
	await click.call(map._walk)
	town.jump_to(Vector2i.ZERO)
	await _step(4)
	_check(town.current.arena.guide_dir == DungeonLayout.Dir.LEFT and hud.town_map().steps.size() == 2, "GUIDE: next exit changes when crossing the square")
	town.jump_to(Vector2i.LEFT)
	await _step(4)
	_check(town.current.portals[0].route_target and town.current.arena.guide_dir == -1, "GUIDE: highlight the matching portal only at destination")
	var link: Button
	for child in hud._track_rows.get_children():
		if child is Button:
			link = child
	if link != null:
		await click.call(link)
	_check(map.is_open() and map.selected_dungeon() == trail, "GUIDE: HUD route opens the exact dungeon")
	if not map.is_open():
		game.open_world_map("sylvana")
	await click.call(map.enter_button())
	await _settle(main)
	if game.place is Dungeon:
		_check((game.place as Dungeon).def == trail and not game.open_quest_map("trail_report") and not map.is_open(), "GUIDE: no map shortcut during combat")
		await _clear_boss_room(main)
		var clear: ClearUI = main.get_node("ClearUI")
		_check(clear.is_open() and clear._route.is_visible_in_tree() and game.guide != null and game.guide.npc == "guard"
			and game.guide.road(game) == [Vector2i.LEFT, Vector2i.ZERO], "GUIDE: clear points to the guard via the actual return gate")
		await click.call(clear._route)
		_check(map.is_open() and map._chart.visible and map._walk.text == "Return to town", "GUIDE: open the return route directly from results")
		await click.call(map._walk)
		await _settle(main)
	else:
		_check(false, "GUIDE: selected quest dungeon is enterable")
	town = game.place as PlaceMap
	_check(town != null and town.cell == Vector2i.LEFT and town.current.arena.guide_dir == DungeonLayout.Dir.RIGHT, "GUIDE: return to the gate, not straight to the quest giver")
	if town != null:
		town.jump_to(Vector2i.ZERO)
		var guard := _npc_of(town.current, "Guard")
		p.global_position = guard.global_position + Vector2(155, 26)
		await _step(6)
		_check(guard.route_target, "GUIDE: changed receiver is highlighted in the square")
		await _press("pick_up")
		await _step(6)
		await click.call(q.talk_action(0))
		_check(not log.active.has("trail_report") and game.guide == null and not guard.route_target and hud.town_map().steps.is_empty(), "GUIDE: hand-in clears all stale markers")
		if q.talk_open():
			await _press("ui_cancel")
	p.level = 5
	var gel := "gel_for_the_smith"
	log.accept(QuestDB.quest(gel), p.level, p.class_id)
	p.inventory.take_items("slime_jelly", p.inventory.count_of("slime_jelly"))
	log.track(gel, false)
	_check(game.open_quest_map(gel) and log.tracked().is_empty() and game.guide != null and game.guide.suggested and game.guide.dungeon == WorldDB.dungeon("forest_trail")
		and QuestRoute.matches(QuestDB.quest(gel).goals[0], game.guide.dungeon), "GUIDE: untracked collection preview uses a real drop source without taking a slot")
	map.close()
	game.clear_preview()
	_check(game.guide == null and log.active.has(gel), "GUIDE: clearing a preview preserves the accepted quest")
	log.track(gel, true)
	p.inventory.add(ItemDB.item("slime_jelly"), 3)
	_check(game.guide != null and game.guide.hand_in and game.guide.npc == "blacksmith", "GUIDE: full stack redirects to smith immediately")
	p.inventory.take_items("slime_jelly", 1)
	_check(game.guide != null and game.guide.suggested and game.guide.dungeon != null, "GUIDE: spending the material restores the source")
	log.accept(QuestDB.quest("smash_crates"), p.level, p.class_id)
	log.track("smash_crates", true)
	game.open_quest_map("smash_crates")
	map.close()
	log.note("break:", 1, p)
	_check(game.guide != null and game.guide.quest.id == "smash_crates" and log.tracked() == [gel, "smash_crates"], "GUIDE: manual focus survives progress without reordering tracked quests")
	log.track("smash_crates", false)
	_check(game.guide != null and game.guide.quest.id == gel, "GUIDE: untracking manual focus restores the remaining route")
	log.abandon(gel)
	_check(game.guide == null, "GUIDE: abandonment removes the route")
	log.accept(QuestDB.quest(gel), p.level, p.class_id)
	log.track(gel, true)
	game.open_quest_map("smash_crates")
	map.close()
	await _step(3)
	await _drop(main)
	main = await _spawn_saved()
	game = _game(main)
	await _step(3)
	_check(game.guide != null and game.guide.quest.id == gel and game.guide.dungeon != null and not game.world_map_open,
		"GUIDE: reload rebuilds the tracked route but discards temporary preview")
	await _drop(main)
	Game.dev_mode = dev


## 从初始存档按实际出口过三关。只加快击杀和进门，不直接给经验、任务计数或通关记录。
func _test_chapter() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	var log := p.quests
	var q: QuestUI = main.get_node("QuestUI")
	var hud: CanvasLayer = main.get_node("HUD")
	var card: ChapterPlaque = hud._chapter
	var map := _world_map(main)
	var clear: ClearUI = main.get_node("ClearUI")
	var click := func(control: Control) -> void:
		await _mouse_click(control.get_global_rect().get_center())
		await _step(5)
	var visit := func(cell: Vector2i, label: String) -> void:
		var town := game.place as PlaceMap
		town.jump_to(cell)
		p.global_position = _npc_of(town.current, label).global_position + Vector2(150, 23)
		await _step(5)
		await _press("pick_up")
		await _step(5)
	var leave := func() -> void:
		if q.talk_open():
			await _press("ui_cancel")
		await _step(4)
	var travel := func(d: Dungeon) -> bool:
		var dist := d.layout.distances_from(d.layout.boss_cell)
		for door in d.layout.doors_from(d.cell):
			if int(dist[door.to]) >= int(dist[d.cell]):
				continue
			var start := d.to_local(d.room.arena.door_arrival(door.dir))
			var entered := await _walk_into_door(main, door.dir, start, 90)
			await _step(9)
			return entered and not d.transitioning and d.cell == door.to
		return false
	var begin := func(id: String) -> Dungeon:
		if not game.open_quest_map(id) or map.enter_button().disabled:
			return null
		await _step(5)
		await click.call(map.enter_button())
		await _settle(main)
		var d := game.place as Dungeon
		if d != null:
			d.slide_time = 0.09
		return d
	await _step(5)
	_check(card.is_visible_in_tree() and card.target == "slime_hunt" and card.number == 1 and log.active.is_empty(), "CHAPTER: new hero has a lead without auto-accepting it")
	await click.call(card.action)
	_check(map.is_open() and map._chart.visible and game.guide != null and game.guide.offer and game.guide.npc == "merchant", "CHAPTER: the opening lead locates the merchant")
	map.close()
	await visit.call(Vector2i.DOWN, "Merchant")
	await click.call(q.talk_action(0))
	await leave.call()
	_check(log.active.has("slime_hunt") and not card.visible, "CHAPTER: accepting the commission retires the offer card")
	var trail: Dungeon = await begin.call("slime_hunt")
	if trail == null:
		_check(false, "CHAPTER: enter greenhouse")
		await _drop(main)
		Game.dev_mode = dev
		return
	var sample: Dictionary = trail.def.opening.duplicate(true)
	sample["etc"] = 1
	_check(not WorldDB._opening_error(trail.def, sample).is_empty(), "CHAPTER: an unknown key invalidates the entire opening")
	sample.erase("etc")
	sample["minions"] = ["slime"]
	_check(not WorldDB._opening_error(trail.def, sample).is_empty(), "CHAPTER: a regular monster outside the boss pool cannot enter the lift")
	sample["minions"] = []
	_check(WorldDB._opening_error(trail.def, sample).is_empty() and (FirstChapter.greenhouse(trail.def).room(Vector2i(4, 0)).lineup.size() == 2), "CHAPTER: the designer can remove minions without changing the original table")
	_check(p.level == 1 and p.exp == 0, "PACE: taking the commission does not pay out")
	var roots := RealmArt.crop(RealmArt.enemy("sylvana", "coilroot"))
	var vines := RealmArt.crop(RealmArt.enemy("sylvana", "strangler"))
	_check(roots != null and vines != null and roots.atlas != vines.atlas, "CHAPTER: Coilroot has its own silhouette instead of Strangler's illustration")
	var cool := RealmArt.room("sylvana", "boss", "root_labyrinth")
	var warm := RealmArt.room("sylvana", "boss", "thunder_ruins")
	_check(cool.light.b > cool.light.r and warm.light.r > warm.light.b and cool.get("compact_tag", false), "CHAPTER: amber mill and cool roots leave the boss bar readable")
	var layout := trail.layout
	_check(layout.room_count() == 6 and layout.distances_from(layout.start_cell).get(layout.boss_cell, -1) == 5
		and layout.room(layout.boss_cell).size == DungeonLayout.BOSS_SIZE and trail.room.live_monster_count() == 0, "CHAPTER: first visit has six consecutive rooms from safe ticket booth to full-size boss room")
	var walked := true
	for i in range(1, 6):
		if not await travel.call(trail):
			walked = false
			break
		_pacify(main)
		var room := trail.room
		walked = walked and room.plan.sequence == i and card.number == i + 1
		match i:
			1:
				var pack := room.live_monster_count() == 3
				for m in room.monsters:
					pack = pack and m.def.id == "slime" and m.display_name == "Slime"
				_check(pack and room.arena.doors_locked, "CHAPTER: nursery guarantees exactly three targets matching the quest and locks the doors")
			2:
				_check(room.monsters.size() == 2 and room.monsters[0].def.id == "snare_vine" and room.monsters[1].def.id == "spore_moth",
					"CHAPTER: pump room combines a vine and a ranged moth")
			3:
				_check(room.monsters.size() == 1 and room.monsters[0].rank == Monster.Rank.ELITE and card.compact, "CHAPTER: garden has one elite with a compact tip")
			4:
				_check(room.event_id == "rest_stop" and room.event_available() and not room.arena.doors_locked and card.target == "ledger", "CHAPTER: safe office has a real supply counter and an optional ledger")
				var before := log.to_save()
				await click.call(card.action)
				_check(game.run.read_ledger and not card.action.visible and card.body.contains("Shadow") and log.to_save() == before and game.shop == null, "CHAPTER: read the ledger without spending supplies or modifying the quest")
				I18n.set_locale("zh_CN")
				await _step(4)
				_check(card.body.contains("第十七行"), "CHAPTER: switching language keeps the discovered line")
				I18n.set_locale("en")
			5:
				_check(room.monsters.size() == 2 and room.monsters[0].rank == Monster.Rank.BOSS and room.monsters[0].def.id == "strangler" \
					and room.monsters[1].def.id == "spindle_cap", "CHAPTER: Strangler and one Spindlecap guard the lift")
		if room.had_monsters:
			_kill_all(main)
			await _step(6)
		if i == 1:
			_check(log.progress("slime_hunt", p) == PackedInt32Array([3]) and room.arena.guide_dir == DungeonLayout.Dir.RIGHT and not room.arena.doors_locked,
				"CHAPTER: the first pack completes the hunt; unlocked exit points onward")
		if i == 3:
			_check(card.body.contains("17"), "CHAPTER: clearing the garden reveals the tag")
	_check(walked and trail.is_cleared() and clear.is_open() and clear._chapter.visible and clear._chapter.body.contains("ledger"), "CHAPTER: real door traversal reaches the annotated result")
	if not trail.is_cleared():
		await _drop(main)
		Game.dev_mode = dev
		return
	_check(p.level == 2 and p.exp == 0 and game.run.exp == 60, "PACE: the greenhouse alone pays exactly the first level")
	_check(not FirstChapter.use_opening(game, trail.def, trail.difficulty) and not FirstChapter.finding("forest_trail", false).contains("ledger"), "CHAPTER: replay uses random rooms and the optional clue has its own result")
	await _press("back_to_town")
	await _settle(main)
	await visit.call(Vector2i.DOWN, "Merchant")
	await click.call(q.talk_action(0))
	_check(q._talk_selected == "trail_report" and q.talk_detail_texts()[0].contains("Seventeen") and q.receipt.size.y < 210, "CHAPTER: merchant recognizes the tag; receipt fits beside the dialogue")
	await click.call(q.talk_action(0))
	await leave.call()
	_check(log.progress("trail_report", p) == PackedInt32Array([1, 0]) and game.guide != null and game.guide.npc == "guard" and not game.guide.hand_in, "CHAPTER: clearing the greenhouse before accepting the report counts, the conversation remains")
	await visit.call(Vector2i.ZERO, "Guard")
	await click.call(q.talk_action(0))
	await click.call(q.talk_action(0))
	await leave.call()
	_check(p.level == 3 and p.exp == 0 and not q.receipt.extra.text.contains("Fault Zone") and q.receipt.extra.text.contains("SP"), "PACE: level three shows the SP reward without recommending another class’s attack")
	for id: String in ["ruins_sweep", "tower_pass"]:
		var hive := id == "ruins_sweep"
		var dest := "thunder_ruins" if hive else "root_labyrinth"
		var boss := "steelrender" if hive else "coilroot"
		var ready := game.guide != null and game.guide.dungeon == WorldDB.dungeon(dest) and not game.guide.suggested
		_check(ready and not log.is_ready(QuestDB.quest(id), p) and log.complete(id, p) == "Objectives not met", "CHAPTER: exact destination still required even above the quest level - " + dest)
		if not ready:
			break
		var d: Dungeon = await begin.call(id)
		if d == null:
			_check(false, "CHAPTER: next dungeon unlocked by natural progress - " + dest)
			break
		for hop in d.layout.room_count():
			if not await travel.call(d):
				break
			_pacify(main)
			if d.cell == d.layout.boss_cell:
				_check(not d.room.monsters.is_empty() and d.room.monsters[0].def.id == boss and d.room.monsters[0].rank == Monster.Rank.BOSS, "CHAPTER: correct boss on actual route - " + boss)
			_kill_all(main)
			await _step(6)
			if d.is_cleared():
				break
		_check(p.level == (4 if hive else 6), "PACE: ready to turn in immediately after " + dest)
		_check(d.is_cleared() and clear._chapter.visible and game.guide != null and game.guide.hand_in and game.guide.npc == ("guard" if hive else "north_guard"),
			"CHAPTER: real boss clear unlocks the next hand-in - " + dest)
		if not d.is_cleared():
			break
		await _press("back_to_town")
		await _settle(main)
		await visit.call(Vector2i.ZERO if hive else Vector2i.UP, "Guard")
		await click.call(q.talk_action(0))
		if hive:
			await click.call(q.talk_action(0))
		await leave.call()
	_check(p.level == 6 and p.skills.sp_total == 535 and game.area_unlocked(WorldDB.area("ignis")), "PACE: the final roll opens Ignis with five SP awards")
	_check(log.is_done("tower_pass") and card.target == "home" and card.is_visible_in_tree() and game.guide == null, "CHAPTER: roll returned in the north and the eighth bell revealed")
	if card.target == "home":
		await click.call(card.action)
		_check(not card.visible and FirstChapter.next_offer(p) == null, "CHAPTER: closing the epilogue frees the screen")
	await _drop(main)

	# 高等级玩家可以明确选择补完；普通交付不越过任务条件。
	main = await _spawn()
	game = _game(main)
	q = main.get_node("QuestUI")
	p = game.player
	log = p.quests
	p.level = 10
	log.accept(QuestDB.quest("slime_hunt"), p.level, p.class_id)
	_check(not log.is_ready(QuestDB.quest("slime_hunt"), p) and game.guide != null and game.guide.dungeon == WorldDB.dungeon("forest_trail"), "CHAPTER: high-level first hunt still targets the guaranteed pack")
	await _press("toggle_quests")
	await click.call(q.past_button())
	_check(q.confirm_open() and log.done.is_empty(), "CHAPTER: past-story action asks before granting anything")
	await click.call(q.confirm_cancel())
	_check(not q.confirm_open() and log.active.has("slime_hunt") and log.done.is_empty(), "CHAPTER: cancel leaves the current story untouched")
	await click.call(q.past_button())
	await click.call(q.confirm_yes())
	_check(log.is_done("tower_pass") and log.times_done("slime_hunt") == 1 and not q.confirm_open(), "CHAPTER: explicit catch-up is still available once")
	await _drop(main)
	Game.dev_mode = dev

## 成长节奏。只用测试存档，从选人、战斗到读档；奖励范围另用最短的纯首领路径和单次全清上界核算。
func _test_pacing() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var starters := {"swordsman": "rising_slash", "warrioress": "flame_slash", "archer": "flying_blade", "steamwright": "steam_bolt", "sorceress": "fire_ball"}
	for job: String in starters:
		Game.new_class = job
		var hero := await _spawn()
		var book := _player(hero).skills
		var id: String = starters[job]
		_check(book.class_id == job and book.slot_skill(0) == id and book.rank(id) == 1 and book.sp_total == 35 and book.sp_left() == 35 - SkillDB.skill(id).sp_cost(1),
			"PACE: real character creation fills one refundable first slot - " + job)
		await _drop(hero)
	Game.new_class = "warrioress"
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	var book := p.skills
	_check(book.forget("flame_slash") and book.sp_left() == 35 and book.set_slot(0, "") and game.save_game(), "PACE: free respec of the opening move returns the original budget")
	await _drop(main)
	Game.new_class = "warrioress"
	main = await _spawn_saved()
	game = _game(main)
	p = game.player
	_check(p.class_id == "warrioress" and p.skills.slot_skill(0).is_empty() and p.skills.rank("flame_slash") == 0 and p.skills.sp_left() == 35, "PACE: loading a save leaves an intentionally empty shortcut alone")
	var garden := WorldDB.dungeon("forest_trail")
	var hive := WorldDB.dungeon("thunder_ruins")
	var root := WorldDB.dungeon("root_labyrinth")
	_check(garden.room_exp("normal", 1, null) == 8 and garden.room_exp("elite", 1, null) == 12 and garden.room_exp("boss", 1, null) == 32 and garden.room_exp("start", 1, null) == 0,
		"PACE: greenhouse combat rooms pay 8, 8, 12, 32 and empty rooms pay nothing")
	_check(garden.room_exp("boss", 1, WorldDB.difficulty(1)) == 35 and garden.room_exp("boss", 11, null) == 16, "PACE: expert bonus and overlevel reduction apply once")
	var before := WorldDB.errors.size()
	var bad := root.room_rewards.duplicate()
	bad.erase("elite")
	var fallback := WorldDB._room_rewards(bad, "test")
	_check(fallback.is_empty() and WorldDB.errors.size() == before + 1, "PACE: incomplete room tables fail as a unit so individual kill XP stays enabled")
	WorldDB.errors.resize(before)
	var early := int(QuestDB.quest("slime_hunt").rewards.exp) + int(QuestDB.quest("trail_report").rewards.exp)
	var at_hive := 60 + early + hive.room_exp("boss", 3, null)
	var at_tree := at_hive + int(QuestDB.quest("ruins_sweep").rewards.exp)
	var end := at_tree + root.room_exp("boss", 5, null)
	_check(early == 70 and at_hive == 215 and at_tree == 320 and end == 445, "PACE: even with no side rooms or achievements the bosses and hand-ins cover levels 4, 5 and 6")
	var total := end + int(QuestDB.quest("tower_pass").rewards.exp)
	for def in [hive, root]:
		total += (def.room_count - def.event_rooms - def.elite_rooms - 2) * int(def.room_rewards.normal) + int(def.room_rewards.elite) * def.elite_rooms
	for id: String in ["slayer_1", "slayer_2"]:
		total += int(AchievementDB.achievement(id).rewards.exp)
	_check(total == 549 and total < 595 and SkillDB.skill("searing_ground").req_level == 3 and SkillDB.skill("triple_slash").req_level == 5, "PACE: all combat rooms and both slayer rewards still finish at level six with attacks at three and five")
	_check(MonsterDB.monster("strangler").hp == 240 and MonsterDB.monster("steelrender").hp == 330 and MonsterDB.monster("coilroot").hp == 420, "PACE: bosses follow the new damage and health curve")
	_check(game.enter_dungeon(garden, null, WorldDB.difficulty(0)), "PACE: real greenhouse available")
	await _step(3)
	var d := game.place as Dungeon
	d.jump_to(Vector2i(1, 1))
	_pacify(main)
	var mob := d.room.monsters[0]
	mob.take_hit(p, Hitbox.new(p, _lethal_def()))
	await _step(3)
	_check(p.exp == 0 and p.quests.count("kill:slime") == 1 and d.room.arena.doors_locked, "PACE: first kill counts but does not pay the room early")
	_kill_all(main)
	await _step(4)
	_check(p.exp == 8 and game.run.exp == 8 and d.room.earned_exp == 8 and (main.get_node("HUD") as CanvasLayer)._banner.text.contains("+8 EXP"),
		"PACE: room reward enters both the banner and results once")
	d.jump_to(d.layout.start_cell)
	await _step(2)
	d.jump_to(Vector2i(1, 1))
	await _step(3)
	_check(p.exp == 8 and d.room.live_monster_count() == 0, "PACE: backtracking and safe rooms cannot pay twice")
	d.jump_to(d.layout.boss_cell)
	_pacify(main)
	_kill_all(main)
	await _step(4)
	var gear := 0
	var scraps := 0
	for item in d.room.ground_items():
		if item.stack.def.type == ItemDef.Type.EQUIPMENT:
			gear += 1
		if item.stack.def.id == "iron_scrap":
			scraps += item.stack.count
	_check(game.run.exp == 40 and d.is_cleared() and gear >= 1 and scraps >= 2, "PACE: boss XP reaches results before settlement, equipment and materials drop together")
	await _drop(main)
	var rng := RandomNumberGenerator.new()
	rng.seed = 129
	var amounts := [0, 0, 0]
	for i in 250:
		for stack: ItemStack in DropDB.roll("slime", 1, rng, 1.0, float(garden.room_rewards.gear)):
			if stack.def.type == ItemDef.Type.EQUIPMENT:
				amounts[0] += 1
			if stack.def.id == "slime_jelly":
				amounts[1] += 1
		for stack: ItemStack in DropDB.roll("ogre_boss", 1, rng, 1.0, 1.0, int(garden.room_rewards.boss_rolls)):
			if stack.def.type == ItemDef.Type.EQUIPMENT:
				amounts[2] += 1
	_check(amounts[0] > 0 and amounts[0] < 15 and amounts[1] > 100 and amounts[2] == 250, "PACE: fewer incidental gear rolls, normal materials and one guaranteed boss piece %s" % str(amounts))
	Game.dev_mode = dev
