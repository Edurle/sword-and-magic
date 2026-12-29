class_name LootSettlement
extends RefCounted
## 本次战报中的实物才可选择，锁定、入库、分解互斥。副本内只锁定；入库和分解须回城。
## 提交前重新报价。库存按实物校验，仓库沿用双档提交，成功后才登记去向并通知背包。

static func quote(game: Game, run: RunLog, picks: Dictionary, target: String = "") -> Dictionary:
	return _quote(game, run, picks, target, SharedChest.new())

static func _quote(game: Game, run: RunLog, picks: Dictionary, target: String, box: SharedChest) -> Dictionary:
	if not is_instance_valid(game) or not is_instance_valid(game.player) or run == null or not run.finished():
		return {}
	if picks.is_empty() or game.loot_report() != run or game.transitioning or game.world_map_open or game.menu_open or game.player.is_dead():
		return {}
	var town := SharedChest.available(game)
	if not town and (not game.place is Dungeon or game.place.transitioning):
		return {}
	var p := game.player
	var inv := p.inventory
	var selected := {}
	for item in run.gear:
		if picks.has(item):
			selected[item] = true
	if selected.size() != picks.size():
		return {}
	# 只遍历背包装备页一次，也拦截意外占用两个格子的同一实例。
	var slots := {}
	var state := {}
	var deposits: Array[Dictionary] = []
	var salvage := {}
	var locked := 0
	var bag: Array = inv.bag.equipment
	for i in bag.size():
		var piece: ItemStack = bag[i]
		if piece == null or not selected.has(piece):
			continue
		if piece.def == null or piece.def.type != ItemDef.Type.EQUIPMENT or piece.count != 1 or slots.has(piece):
			return {}
		if inv.equipped.get(piece.def.slot) == piece or run.disposition(piece) == "salvage":
			return {}
		if not picks[piece] is String:
			return {}
		var action: String = picks[piece]
		match action:
			"lock":
				if piece.favorite:
					return {}
				locked += 1
			"store":
				if not town or BatchSalvage.in_setup(p, piece) or not SharedChest.can_receive(inv, piece):
					return {}
				deposits.append({"slot":i, "piece":piece, "target":target})
			"salvage":
				if not town:
					return {}
				salvage[i] = piece
			_:
				return {}
		slots[piece] = i
		state[piece] = [action, piece.to_save(), piece.durability]
	if slots.size() != picks.size():
		return {}
	var batch := {}
	if not salvage.is_empty():
		batch = BatchSalvage.quote(p, salvage)
		if batch.is_empty():
			return {}
	if not deposits.is_empty():
		if not box.load_for(game) or not box.tabs.has(target):
			return {}
		# 提前拒绝仓库内或本批中重复的方案标识，确认前不能把它算作可入库。
		var known := {}
		for stored: ItemStack in box.inventory.bag.equipment:
			if stored != null and not stored.uid.is_empty():
				known[stored.uid] = true
		for entry in deposits:
			var uid: String = entry.piece.uid
			if not uid.is_empty():
				if known.has(uid):
					return {}
				known[uid] = true
	return {"picks":picks.duplicate(), "slots":slots, "target":target, "materials":batch.get("materials", {}),
		"locked":locked, "stored":deposits.size(), "salvaged":salvage.size(), "batch":batch, "deposits":deposits,
		"state":state, "bag":inv.revision, "owner":inv.get_instance_id(), "run":run.get_instance_id(),
		"place":game.place.get_instance_id(), "job":p.class_id, "filter":p.loot_filter.revision,
		"path":SaveDB.path(), "warehouse":box._stamp}

static func commit(game: Game, run: RunLog, plan: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	if not plan.get("picks") is Dictionary or not plan.get("target") is String:
		return {}
	var box := SharedChest.new()
	var latest := _quote(game, run, plan.picks, plan.target, box)
	if latest.is_empty() or latest != plan:
		return {}
	var inv := game.player.inventory
	var materials: Array[ItemStack] = []
	var counts := {}
	var got := {}
	if latest.salvaged > 0:
		# 分解只产出材料。浅拷贝保留原格引用，另记会被并堆的数量，失败时可连新页一起撤销。
		materials = inv.bag.material.duplicate()
		for stack in materials:
			if stack != null and latest.materials.has(stack.def.id):
				counts[stack] = stack.count
		var outcome := BatchSalvage._apply_quoted(game.player, latest.batch, rng if rng != null else RandomNumberGenerator.new())
		got = outcome.got
	for piece: ItemStack in latest.picks:
		if latest.picks[piece] == "lock":
			piece.favorite = true
	var dirty := game._save_dirty
	var saved := box.deposit_group(latest.deposits) if latest.stored > 0 else game.save_game()
	if not saved:
		# 共享箱已撤销入库。其余操作由这里还原，不能发出任何半成功通知。
		for piece: ItemStack in latest.picks:
			match latest.picks[piece]:
				"lock":
					piece.favorite = false
				"salvage":
					inv._put(Inventory.Ref.bag("equipment", latest.slots[piece]), piece)
		if latest.salvaged > 0:
			inv.bag.material.assign(materials)
			for stack: ItemStack in counts:
				stack.count = counts[stack]
			inv.reindex("material")
		if dirty:
			game._touch_save()
		return {}
	for piece: ItemStack in latest.picks:
		if latest.picks[piece] == "salvage":
			run.processed(piece, "salvage")
	inv.changed.emit()
	return {"locked":latest.locked, "stored":latest.stored, "salvaged":latest.salvaged, "got":got}
