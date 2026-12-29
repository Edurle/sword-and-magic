extends "res://tests/harness.gd"
## 稀有镶材独立来源、实物掉落、复刻材料守恒与跨章组合。
const KEYS := ["heart_briar","heart_cinder","heart_storm","heart_rime","heart_gale","heart_dusk","heart_dust"]

func _test_hearts_config() -> void:
	var issues: Array[String] = []
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HeartDB.PATH))
	var book := HeartDB.parse(data,issues)
	_check(HeartDB.ids() == KEYS and issues.is_empty() and HeartDB.errors.is_empty() and book.stages.size() == 14, "Seven valid rare materials with fourteen distinct boss sources")
	var broken := [null,{},data.merged({"extra":true},true),data.merged({"materials":[]},true)]
	for rate: Variant in [null,[],[[1,2,3,4]],[[1,2,3],[1,2,3,4]],[[1,2,3,4],[1,2,3,101]],[[0,1,2,3],[1,2,3,4]],[[1.5,2,3,4],[1,2,3,4]]]:
		broken.append(data.merged({"rates":rate},true))
	var safe := true
	for bad: Variant in broken:
		safe = safe and HeartDB.parse(bad,issues).is_empty()
	_check(safe and issues.size() == broken.size(), "Malformed sources, unknown fields and invalid difficulty weights do not roll")
	var a: Dictionary = data.materials[0]
	var bad_rows := [null,[]]
	for patch: Dictionary in [{"id":"element_shard"},{"id":"heart_missing"},{"stat":"oops"},{"color":"blue!"},{"unused":1},
		{"value":0},{"value":101},{"sources":["forest_trail","forest_trail"]},{"sources":["forest_trail","caldera"]},
		{"sources":["forest_trail","missing"]},{"sources":["forest_trail"]},{"sources":[false,"poison_marsh"]}]:
		bad_rows.append(a.merged(patch,true))
	issues.clear()
	# 先单独验证坏数据，避免一条坏记录抢占合法 id 后仍然碰巧得到相同的条目总数。
	var rejected := HeartDB.parse(data.merged({"materials":bad_rows},true),issues)
	var invalid_ok: bool = rejected.materials.is_empty() and rejected.stages.is_empty() and issues.size() == bad_rows.size()
	issues.clear()
	bad_rows.append(a)
	bad_rows.append(data.materials[1].merged({"sources":a.sources},true))
	bad_rows.append(a.merged({"sources":["bloomway","still_lake"]},true))
	var partial := HeartDB.parse(data.merged({"materials":bad_rows},true),issues)
	_check(invalid_ok and partial.materials.keys() == [KEYS[0]] and partial.stages.keys() == a.sources and issues.size() == bad_rows.size()-1, "Reject invalid, cross-region and duplicate routes without poisoning valid entries")
	book.materials[KEYS[0]].value = 77
	var src := HeartDB.sources(KEYS[0])
	src.clear()
	_check(HeartDB.sources(KEYS[0]) == ["forest_trail","poison_marsh"] and WhiteSockets.materials()[KEYS[0]].value == 24, "Parsed previews and route snapshots leave live tables alone")

func _test_hearts_sources() -> void:
	var valid := true
	var count := 0
	var expected := [[10,15,20,25],[16,24,32,40]]
	var regions := WorldDB.areas()
	for i in regions.size():
		var area := regions[i]
		var key: String = KEYS[i]
		var routes := HeartDB.sources(key)
		valid = valid and routes == [area.dungeons.front().id,area.dungeons.back().id]
		for d: GameData.DungeonDef in area.dungeons:
			if d.id not in routes:
				valid = valid and HeartDB.material_for(d.id) == "" and HeartDB.chance(d.id,3) == 0
				continue
			count += 1
			for tier in 4:
				valid = valid and HeartDB.material_for(d.id) == key and HeartDB.chance(d.id,tier) == expected[routes.find(d.id)][tier]
	_check(valid and count == 14, "Only each chapter's entry and finale have hearts, with exact four-tier rates")
	_check(HeartDB.chance("forest_trail",-1) == 0 and HeartDB.chance("forest_trail",4) == 0 and HeartDB.routes("missing").is_empty(),
		"Unknown items and invalid difficulty have no drop route")
	var lang := I18n.current()
	for code: String in ["zh_CN","en"]:
		I18n.set_locale(code)
		var ok := true
		for key: String in KEYS:
			var labels := HeartDB.routes(key)
			for j in 2:
				var d := WorldDB.dungeon(HeartDB.sources(key)[j])
				var art := RealmArt.enemy(WorldDB.area_of(d.id).id,d.boss,d.id)
				ok = ok and labels[j].contains(I18n.t(d.display_name)) and labels[j].contains(I18n.t(art.get("name",MonsterDB.monster(d.boss).display_name)))
				ok = ok and labels[j].ends_with("10/15/20/25%" if j == 0 else "16/24/32/40%")
		for tier in 4:
			ok = ok and HeartDB.legend().contains(I18n.t(WorldDB.difficulty(tier).display_name))
		_check(ok,"Localized boss, dungeon and difficulty legend use live drop data " + code)
	I18n.set_locale(lang)

func _test_hearts_odds() -> void:
	var rng := RandomNumberGenerator.new()
	var mirror := RandomNumberGenerator.new()
	rng.seed = 210
	mirror.seed = 210
	var boss := WorldDB.dungeon("forest_trail").boss
	_check(HeartDB.roll("forest_trail",boss,Monster.Rank.ELITE,3,rng) == null and HeartDB.roll("forest_trail",boss,Monster.Rank.NORMAL,3,rng) == null
		and HeartDB.roll("forest_trail","slime",Monster.Rank.BOSS,3,rng) == null and HeartDB.roll("missing",boss,Monster.Rank.BOSS,0,rng) == null
		and rng.state == mirror.state, "Unassigned boss, normal, elite and unknown stages spend no random draws")
	var exact := true
	var boundaries := 0
	for id: String in KEYS:
		for stage: String in HeartDB.sources(id):
			var d := WorldDB.dungeon(stage)
			for tier in 4:
				var rate := HeartDB.chance(stage,tier)
				for i in 180:
					var n := mirror.randi_range(1,100)
					var result := HeartDB.roll(stage,d.boss,Monster.Rank.BOSS,tier,rng)
					if n == rate:
						boundaries += 1
					if n > rate:
						exact = exact and result == null
					else:
						exact = exact and result != null and result.def.id == id and result.count == 1 and result.def.type == ItemDef.Type.MATERIAL
	_check(exact and boundaries > 0 and mirror.state == rng.state, "One independent inclusive roll returns the exact material even with shared monster templates")

func _test_hearts_loot() -> void:
	var main := await _spawn()
	var game := _game(main)
	var p := game.player
	var stage := WorldDB.dungeon("forest_trail")
	await game.enter_dungeon(stage,FirstChapter.greenhouse(stage),WorldDB.difficulty(0))
	var d := _dungeon(main)
	d.jump_to(d.layout.boss_cell)
	_pacify(main)
	var boss := d.room.monsters[0]
	var id := HeartDB.material_for(stage.id)
	var record: Dictionary = HeartDB._book.stages[stage.id]
	var rates: Array = record.rates
	record.rates = [100,1,1,1]
	var trophy := BossTrophyDB.item_for(stage.id)
	var trophy_rates := BossTrophyDB._rates
	BossTrophyDB._rates = [100,100,100,100]
	var table := boss.drop_table
	boss.drop_table = ""
	boss._drop_rewards()
	boss.drop_table = table
	_check(d.room.ground_items().all(func(it: GroundItem) -> bool: return it.stack.def.id != id), "No rare material through disabled drop table")
	p.global_position = d.room.center - Vector2(345,0)
	boss.hp = 0
	boss.die()
	record.rates = rates
	BossTrophyDB._rates = trophy_rates
	await _step(68)
	var drops := d.room.ground_items().filter(func(it: GroundItem) -> bool: return it.stack.def.id == id)
	_check(drops.size() == 1 and game.boss_spoils().has(drops[0]) and p.inventory.count_of(id) == 0, "Boss and guard cleanup leaves one physical heart for collection")
	game.collect_boss_spoils()
	await _step(2)
	game.collect_boss_spoils()
	_check(p.inventory.count_of(id) == 1 and game.run.loot_count(id) == 1 and p.inventory.count_of(trophy) == 1
		and p.inventory.count_of(HuntDB.SEAL) >= 1, "Single pickup updates run, bag, trophy and seals independently")
	var inv := p.inventory
	var ref := Inventory.Ref.equip("weapon")
	var gear := inv.stack_at(ref)
	var pattern := RuneWords.order("briar")
	var fitted := true
	for i in pattern.size():
		fitted = fitted and WhiteSockets.change(inv,ref,gear,i,pattern[i])
	_check(fitted and inv.count_of(id) == 0 and inv.words.has("briar") and p.stat_bonuses.get("word_briar") == 1200, "The collected drop and two starter jellies immediately power a real skill effect")
	await _drop(main)

func _test_hearts_stats() -> void:
	var stats := ["hp","str","int","mp","move_speed","mdef","def"]
	var powers := [24,3,3,20,1,8,8]
	var valid := true
	var sword := ItemDB.item("training_sword")
	for i in KEYS.size():
		var id: String = KEYS[i]
		var s := ItemStack.new(sword)
		s.sockets = [id,"",id]
		var value := WhiteSockets.stats(s)
		valid = valid and value.size() == 1 and value.get(stats[i]) == powers[i]*2 and RuneWords.on_piece(s) == ""
		valid = valid and WhiteSockets.lines(s).size() == 2 and ItemDB.item(id).rarity == "rare"
	_check(valid,"Every rare material grants a real independent base stat with no word or adjacency")
	var inv := Inventory.new()
	var ref := Inventory.Ref.bag("equipment",0)
	var piece := ItemStack.new(sword)
	piece.sockets = ["heart_briar","heart_briar","","heart_briar","heart_briar"]
	inv.add_stack(piece)
	inv.add(ItemDB.item("heart_briar"))
	_check(WhiteSockets.change(inv,ref,piece,2,"heart_briar") and WhiteSockets.stats(piece) == {"hp":120,"basic":4}
		and inv.disassemble(ref).result == Inventory.Forge.CANNOT, "Five rare sockets still receive Chorus once and protect against salvage")
	_check(WhiteSockets.change(inv,ref,piece,2,"") and inv.count_of("heart_briar") == 1 and WhiteSockets.stats(piece) == {"hp":96}, "Removing a rare material refunds it and splits the run")

func _test_hearts_words() -> void:
	var seen := {}
	var singles := 0
	var pairs := 0
	var old := 0
	var valid := true
	for word: String in RuneWords.ids():
		var rare: Array[String] = []
		var sequence := RuneWords.order(word)
		for id: String in sequence:
			if id in KEYS:
				rare.append(id)
		valid = valid and RuneWords.advanced(word) == (rare.size() > 0) and RuneWords.match_id(sequence) == word
		if rare.size() == 1:
			singles += 1
			seen[rare[0]] = word
		elif rare.size() == 2:
			pairs += 1
			valid = valid and rare[0] != rare[1]
		elif rare.is_empty():
			old += 1
	_check(valid and singles == 7 and seen.size() == 7 and pairs == 2 and old == 9 and not RuneWords.advanced("unknown"), "One single-heart word per chapter, two cross-region pairs and no changes to the basic nine")
	_check(RuneWords.order("hail") == ["heart_storm","element_shard","slime_jelly","heart_rime"]
		and RuneWords.order("ballista") == ["heart_cinder","iron_scrap","ogre_tusk","iron_scrap","heart_gale"],"Paired words have explicit orientation")
	_check(RuneWords.description("briar").contains(I18n.num(1.2,1)) and RuneWords.description("rime").contains(I18n.num(0.9,1))
		and RuneWords.description("hail").contains(I18n.num(2.3,1)), "Control durations display as localized seconds")

func _test_hearts_trade() -> void:
	var inv := Inventory.new()
	var s := ItemStack.new(ItemDB.item("training_sword"))
	s.sockets = RuneWords.order("rift")
	var ref := Inventory.Ref.bag("equipment",0)
	inv.add_stack(s)
	inv.words.append("ballista")
	inv.add(ItemDB.item("heart_cinder"))
	var before := inv.to_save()
	_check(not RuneWords.recreate(inv,ref,s,"ballista") and RuneWords.shortage(inv,s,"ballista") == {"heart_gale":1} and inv.to_save() == before,
		"No partial deductions when a single cross-region material is missing")
	inv.add(ItemDB.item("heart_gale"))
	_check(RuneWords.recreate(inv,ref,s,"ballista") and inv.count_of("heart_dust") == 1 and inv.count_of("ogre_tusk") == 1
		and inv.count_of("heart_gale") == 0 and inv.count_of("heart_cinder") == 0 and WhiteSockets.patterns(s.sockets) == ["prism"], "Recreate reuses embedded iron and returns both a rare gem and a normal material")
	var raw := _sample_save()
	raw.player.inventory = inv.to_save()
	var fresh := Inventory.new()
	var clean := _clean_save(raw)
	fresh.apply_save(clean.player.inventory)
	var restored := fresh.stack_at(ref)
	_check(SaveDB.errors.is_empty() and fresh.words == ["rift","ballista"] and RuneWords.on_piece(restored) == "ballista" and fresh.count_of("heart_dust") == 1,
		"Rare items, full order and discovery history survive a v17 disk round-trip")
	_check(RuneWords.recreate(fresh,ref,restored,"rift") and fresh.count_of("heart_gale") == 1 and fresh.count_of("heart_cinder") == 1
		and RuneWords.stats(restored) == {"word_rift":110} and WhiteSockets.patterns(restored.sockets) == ["prism","mirror"], "Both hearts are recoverable, with ordinary patterns and gear power restored")

func _test_hearts_map() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var g := _game(main)
	var map := _world_map(main)
	var items: CanvasLayer = main.get_node("ItemUI")
	g.player.level = CharacterDB.max_level()
	g.cleared["forest_trail"] = 3
	g.open_world_map("sylvana")
	map._select_dungeon(WorldDB.dungeon("forest_trail"))
	var ok := true
	for tier in 4:
		map._on_chip_clicked(map.chip(tier))
		await _step(4)
		var slot := map._loot_row.get_child(-2) as ItemSlot
		var text := I18n.f("Boss %d%%",[HeartDB.chance("forest_trail",tier)])
		ok = ok and slot != null and slot.stack.def.id == "heart_briar" and map._loot_row.get_child(-1).get_child(-1).text == text
		if slot != null:
			await _mouse_move(slot.get_global_rect().get_center())
			await _step(4)
			ok = ok and items._tooltip.visible and items._tt_hint.text == text and items._tt_affix.visible and items._tt_affix.get_child_count() == 5
			ok = ok and items._tt_affix.get_child(4).text == HeartDB.routes("heart_briar")[1]
			await _mouse_move(Vector2(1240,118))
	_check(ok, "World map matches selected difficulty, rare stat and both localized drop routes")
	map._select_dungeon(WorldDB.dungeon("bloomway"))
	await _step(3)
	var absent := true
	for child in map._loot_row.get_children():
		if child is ItemSlot and child.stack.def.id in KEYS:
			absent = false
	_check(absent and not items._tooltip.visible, "A neighboring dungeon has no leftover rare gem or tooltip")
	await _drop(main)
	Game.dev_mode = dev
