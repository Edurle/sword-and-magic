class_name GearRoutes
extends RefCounted
## 图鉴的击杀来源。逐地牢反查而不试掷，复用同等级的随机池。
## 每个概率都是单只怪至少掉一件的百分数；同身份不同怪的概率不一致时用 -1。

## 读档校验指定地牢时，只展开该地牢的四档来源。
static func build(job: String, stage := "") -> Dictionary:
	var index := {}
	var pools := {}
	for area in WorldDB.areas():
		for dungeon in area.dungeons:
			if stage != "" and dungeon.id != stage:
				continue
			var routes := {}
			for tier in WorldDB.difficulty_count():
				var diff := WorldDB.difficulty(tier)
				var level := dungeon.monster_level(diff)
				if not pools.has(level):
					pools[level] = _pool(level)
				var roster := _roster(dungeon, area.shooter if diff.tactics.get("team", false) else "")
				for rank: String in roster:
					var grants := _grants(dungeon, job, rank, tier)
					for enemy: String in roster[rank]:
						var base := MonsterDB.monster(enemy).drop_table
						var table := DropDB.table(HuntDB.base_table(dungeon.id, enemy, base))
						var odds := _base_drops(table, pools[level], dungeon.room_rewards, rank == "boss", diff.drops)
						if DropDB.has_table(base):
							for id: String in grants:
								var grant: Dictionary = grants[id]
								_add(odds, id, grant.kind, grant.chance)
						for id: String in odds:
							_record(routes, dungeon.id, tier, enemy, rank, id, odds[id])
			for id: String in routes:
				if not index.has(id):
					index[id] = []
				index[id].append(routes[id])
	return index

static func _roster(d: GameData.DungeonDef, shooter: String) -> Dictionary:
	var normal: Array[String] = []
	var elite: Array[String] = []
	for spawn in d.monsters:
		normal.append(spawn.id)
	var left := d.budget(DungeonLayout.BOSS_SIZE.x * DungeonLayout.BOSS_SIZE.y) - GameData.DungeonDef.monster_cost(d.boss)
	for spawn in d.boss_minions:
		if spawn.id not in normal and GameData.DungeonDef.monster_cost(spawn.id) <= left:
			normal.append(spawn.id)
	if shooter != "" and shooter not in normal:
		normal.append(shooter)
	if d.elite_rooms > 0:
		for spawn in d.elites:
			elite.append(spawn.id)
	return {"normal": normal, "elite": elite, "boss": [d.boss]}

## 与 DropDB.roll_gear 一致，某档无货时权重只向下找，不会向上补。
static func _pool(level: int) -> Dictionary:
	var groups := {}
	for item in DropDB.gear_pool(level):
		if not groups.has(item.rarity):
			groups[item.rarity] = []
		groups[item.rarity].append(item.id)
	var result := {}
	var ranks := DropDB.rarity_chances()
	ranks.reverse()
	var carry := 0.0
	for rarity: Dictionary in ranks:
		carry += float(rarity.chance)
		if groups.has(rarity.id):
			var ids: Array = groups[rarity.id]
			for id: String in ids:
				result[id] = carry / ids.size()
			carry = 0.0
	return result

static func _base_drops(table: DropDB.Table, pool: Dictionary, rewards: Dictionary, boss: bool, bonus: float) -> Dictionary:
	var odds := {}
	if table == null:
		return odds
	var factor := 1.0 if boss else float(rewards.get("gear", 1.0))
	var limit := int(rewards.get("boss_rolls", -1)) if boss else -1
	var rolls := table.gear_rolls if limit < 0 else mini(limit, table.gear_rolls)
	var chance := minf(1.0, table.gear_chance * bonus * factor)
	for id: String in pool:
		_add(odds, id, "random", 100.0 * (1.0 - pow(1.0 - chance * float(pool[id]), rolls)))
	for e in table.drops:
		var item := ItemDB.item(e.id)
		if item != null and item.type == ItemDef.Type.EQUIPMENT:
			_add(odds, item.id, "fixed", 100.0 * minf(1.0, float(e.chance) * bonus))
	return odds

static func _grants(d: GameData.DungeonDef, job: String, rank: String, tier: int) -> Dictionary:
	var odds := {}
	var info := HuntDB.room_info(d.id)
	if not info.is_empty():
		var rates := HuntDB.rates(tier)
		if rank == "boss":
			_add(odds, info.relic, "relic", rates.relic)
		if rank != "normal":
			_add(odds, HuntDB.target(d.id, job), "target", rates[rank])
		_add(odds, HuntDB.single(d.id, job), "single", HuntDB.single_rates(tier)[rank])
	if rank == "boss":
		var jobs := DropDB.trophies(d.boss, job)
		for id in jobs:
			_add(odds, id, "job", 100.0 / jobs.size())
		_add(odds, BossTrophyDB.item_for(d.id), "trophy", BossTrophyDB.chance(tier))
	return odds

## 地区珍品也可能在随机池中，两次都没出的补集才是实际击杀掉率。
static func _add(odds: Dictionary, id: String, kind: String, chance: float) -> void:
	if id == "" or chance <= 0.0:
		return
	if odds.has(id):
		chance += (1.0 - chance / 100.0) * float(odds[id].chance)
	odds[id] = {"kind": kind, "chance": chance}

static func _record(routes: Dictionary, stage: String, tier: int, enemy: String, rank: String, id: String, drop: Dictionary) -> void:
	if not routes.has(id):
		var tiers := []
		for i in WorldDB.difficulty_count():
			tiers.append({})
		routes[id] = {"stage": stage, "kind": drop.kind, "tiers": tiers}
	var route: Dictionary = routes[id]
	if drop.kind != "random":
		route.kind = drop.kind
	var row: Dictionary = route.tiers[tier]
	if row.is_empty():
		row.merge({"normal": 0.0, "elite": 0.0, "boss": 0.0, "enemies": [], "units": {}})
	if not row.units.has(rank):
		row.units[rank] = {}
	row.units[rank][enemy] = drop.chance
	var prior := float(row[rank])
	row[rank] = drop.chance if prior == 0.0 or is_equal_approx(prior, drop.chance) else -1.0
	if enemy not in row.enemies:
		row.enemies.append(enemy)
