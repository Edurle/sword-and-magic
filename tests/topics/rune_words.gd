extends "res://tests/harness.gd"
## 完整孔序、材料守恒、真实穿戴和按角色保存的配方手册。
const T := "ogre_tusk"
const J := "slime_jelly"
const S := "element_shard"
const I := "iron_scrap"

func _piece(id: String, word: String) -> ItemStack:
	var s := ItemStack.new(ItemDB.item(id))
	s.sockets = RuneWords.order(word)
	return s

func _test_words_config() -> void:
	var src: Array = JSON.parse_string(FileAccess.get_file_as_string(RuneWords.PATH))
	var issues: Array[String] = []
	_check(RuneWords.parse(src,issues).size() == 18 and issues.is_empty() and RuneWords.errors.is_empty(), "Nine basic and nine advanced hidden recipes")
	_check(RuneWords.ids(3) == ["cleave","pierce","spring","briar","anvil","relay"] and RuneWords.ids(4) == ["fork","ripple","plague","rime","raptor","hail"]
		and RuneWords.ids(5) == ["comet","vortex","crush","undertow","rift","ballista"] and RuneWords.ids(2).is_empty(), "Three basic and three advanced recipes in each socket bracket")
	var a: Dictionary = src[0].duplicate(true)
	var b: Dictionary = src[1].duplicate(true)
	b.order = a.order
	_check(RuneWords.parse([a,b],issues).size() == 1 and issues.size() == 1, "Ambiguous duplicate orders rejected")
	b = src[1].duplicate(true)
	b.name = a.name
	_check(RuneWords.parse([a,b],issues).size() == 1 and issues.size() == 2, "Titles cannot collide")
	var invalid := [null,[],{},7]
	for patch: Dictionary in [{"id":"unknown"},{"extra":1},{"name":""},{"hint":null},{"order":[T,I]},{"order":[I,S,""]},
			{"order":[T,T,"training_sword"]},{"params":{"loss":0}},{"params":{"loss":100}},{"params":{"oops":5}},{"params":{"loss":1,"extra":1}},
			{"power":1.5},{"power":0},{"power":81}]:
		invalid.append(a.merged(patch,true))
	issues.clear()
	_check(RuneWords.parse(invalid,issues).is_empty() and issues.size() == invalid.size(), "Reject unrecognized schema, materials, size and unsafe battle parameters")
	issues.clear()
	_check(RuneWords.parse({},issues).is_empty() and issues.size() == 1 and RuneWords.order("unknown").is_empty(), "Bad root and unknown ids are inert")

func _test_words_exact() -> void:
	var valid := true
	for word: String in RuneWords.ids():
		var holes := RuneWords.order(word)
		var d := RuneWords.description(word)
		valid = valid and RuneWords.match_id(holes) == word and not RuneWords.clue(word).is_empty() and not d.is_empty() and not d.contains("{")
		holes[1] = ""
		valid = valid and RuneWords.match_id(holes).is_empty() and not RuneWords.order(word).has("")
	_check(valid, "All ordered recipes match, gaps fail and order snapshots cannot corrupt definitions")
	_check(RuneWords.match_id([I,S,T]) == "pierce" and RuneWords.match_id([T,S,I]) == "" and RuneWords.match_id([I,S,T,S]) == ""
		and RuneWords.match_id([S,I,S,T]) == "", "No reversal, substring, prefix or suffix matches")
	var piece := _piece("training_sword","comet")
	_check(RuneWords.stats(piece) == {"word_comet":85} and WhiteSockets.patterns(piece.sockets) == ["prism","mirror"]
		and GearDB.rolled_name(piece).ends_with(RuneWords.title("comet")), "A named word coexists with both ordinary patterns")
	_check(RuneWords.power({"word_comet":9999},"comet") == 85 and RuneWords.power({"word_comet":0},"comet") == 0
		and RuneWords.power({"word_nope":30},"nope") == 0, "A stat flag cannot inject custom combat numbers")
	piece.legacy_roll = true
	_check(RuneWords.on_piece(piece) == "" and RuneWords.stats(piece).is_empty() and RuneWords.stats(_piece("iron_sword","comet")).is_empty(), "Legacy and colored gear cannot gain a word")
	_check(RuneWords.description("comet").contains(I18n.num(0.18,2)) and RuneWords.description("spring").contains(I18n.num(2.5,1)), "Descriptions format millisecond durations in seconds")

func _test_words_starter() -> void:
	var inv := Inventory.new()
	inv.apply_starter(ItemDB.starter())
	var ref := Inventory.Ref.equip("weapon")
	var sword := inv.stack_at(ref)
	var changes: Array[int] = []
	var watch := func() -> void: changes.append(inv.words.size())
	inv.changed.connect(watch)
	_check(sword.sockets.size() == 3 and inv.count_of(J) >= 3 and inv.words.is_empty(), "A fresh starter can solve the first word without farming")
	for i in 3:
		WhiteSockets.change(inv,ref,sword,i,J)
	_check(changes == [0,0,1] and inv.words == ["spring"], "Only the final confirmed socket reveals a word, before refresh")
	_check(inv.stat_totals().get("word_spring") == 4 and WhiteSockets.stats(sword) == {"hp":54,"basic":4}, "Active word stacks with Chorus and all three base materials")
	_check(WhiteSockets.change(inv,ref,sword,0,"") and inv.words == ["spring"] and not inv.stat_totals().has("word_spring"), "Removal ends power but keeps the learned order")
	_check(RuneWords.recreate(inv,ref,sword,"spring") and inv.words == ["spring"] and changes.size() == 5, "Recreate using the refund does not rediscover the word")
	var coat := _piece("leather_coat","spring")
	inv.equipped.top = coat
	_check(inv.stat_totals().get("word_spring") == 4, "Duplicate words have one combat effect")
	coat.sockets = RuneWords.order("comet")
	_check(inv.stat_totals().get("word_spring") == 4 and inv.stat_totals().get("word_comet") == 85, "Different words work together")
	sword.durability = 0
	_check(RuneWords.stats(sword).is_empty() and not inv.stat_totals().has("word_spring") and RuneWords.on_piece(sword) == "spring", "Wear disables the power without erasing the inscription")
	sword.durability = 1
	_check(inv.stat_totals().get("word_spring") == 4, "Repair restores the word")
	inv.changed.disconnect(watch)

func _test_words_guard() -> void:
	var inv := Inventory.new()
	var s := _piece("training_sword","pierce")
	inv.add_stack(s)
	var ref := Inventory.Ref.bag("equipment",0)
	var before := inv.to_save()
	_check(inv.words == ["pierce"] and not RuneWords.recreate(inv,ref,s,"cleave") and RuneWords.shortage(inv,s,"cleave").is_empty()
		and inv.to_save() == before, "Receiving an inscription teaches that word only, unknown recipes reveal no costs")
	inv.words.append_array(["cleave","fork"])
	_check(RuneWords.shortage(inv,s,"cleave") == {T:1} and not RuneWords.recreate(inv,ref,s,"cleave"), "Cost uses embedded items but requires the full balance")
	inv.add(ItemDB.item(T),3)
	inv.add(ItemDB.item(S),3)
	before = inv.to_save()
	_check(not RuneWords.recreate(inv,ref,s,"pierce") and not RuneWords.recreate(inv,ref,s,"fork")
		and not RuneWords.recreate(inv,ref,_piece("training_sword","pierce"),"cleave")
		and not RuneWords.recreate(inv,Inventory.Ref.bag("equipment",inv._capacity()),s,"cleave")
		and inv.to_save() == before, "Same order, wrong hole count, stale item and closed slot cannot consume materials")
	s.durability = 0
	before = inv.to_save()
	_check(not RuneWords.recreate(inv,ref,s,"cleave") and inv.to_save() == before, "Broken white gear refuses recreation")

func _test_words_trade() -> void:
	var inv := Inventory.new()
	var s := _piece("training_sword","pierce")
	s.plus = 3
	s.durability = 5
	var uid := s.ensure_uid()
	inv.add_stack(s)
	var ref := Inventory.Ref.bag("equipment",0)
	inv.words.append("cleave")
	inv.add(ItemDB.item(T))
	var changes: Array[int] = []
	var watch := func() -> void: changes.append(inv.count_of(S))
	inv.changed.connect(watch)
	var before := inv.to_save()
	_check(RuneWords.problem(inv,ref,s,"cleave") == "" and inv.to_save() == before and changes.is_empty(), "A valid plan never writes on preview")
	_check(RuneWords.recreate(inv,ref,s,"cleave") and changes == [1] and inv.count_of(T) == 0 and inv.count_of(I) == 0
		and s.sockets == [T,I,T] and inv.count_of(S) == 1, "One notification after net costs and refunds settle")
	_check(s.uid == uid and inv.stack_at(ref) == s and s.plus == 3 and s.durability == 5, "Changing the word preserves identity and forging")
	_check(RuneWords.recreate(inv,ref,s,"pierce") and changes == [1,0] and inv.count_of(T) == 1 and inv.count_of(S) == 0
		and inv.to_save() == before, "Reversing two known words conserves every material and bit of gear state")
	inv.changed.disconnect(watch)

func _test_words_space() -> void:
	var inv := Inventory.new()
	var s := _piece("training_sword","spring")
	var ref := Inventory.Ref.bag("equipment",0)
	inv.add_stack(s)
	inv.words.append("cleave")
	var row: Array[ItemStack] = inv.bag.material
	for i in inv._capacity():
		row[i] = ItemStack.new(ItemDB.item(S),ItemDB.item(S).max_stack)
	row[0] = ItemStack.new(ItemDB.item(T),3)
	row[1] = ItemStack.new(ItemDB.item(I),8)
	var before := inv.to_save()
	_check(RuneWords.problem(inv,ref,s,"cleave") == "" and inv.to_save() == before, "A full page accepts a refund preview without mutation")
	_check(RuneWords.recreate(inv,ref,s,"cleave") and row[1].count == 7 and inv.count_of(J) == 3 and inv.count_of(T) == 1 and inv.cell_count("material") == 48,
		"Recreating a word consumes the required amounts and opens a new page for refunds")
	s.sockets = [J,S,S]
	row[2] = ItemStack.new(ItemDB.item(I),1)
	row[0].count = 3
	before = inv.to_save()
	_check(RuneWords.problem(inv,ref,s,"cleave") == "" and inv.to_save() == before, "Two different refunds preview without reserving or moving any stacks")
	_check(RuneWords.recreate(inv,ref,s,"cleave") and row[1].count == 7 and inv.count_of(J) == 4 and row[3].count == row[3].def.max_stack + 2,
		"Consume the smallest pile first, merge the refunds across pages and past the former limit")

func _test_words_save() -> void:
	var raw := _sample_save()
	raw.version = 16
	var src: Dictionary = raw.player.inventory
	src.words = ["crush"]
	src.equipped.weapon.sockets = RuneWords.order("spring")
	src.bag.equipment.append(_piece("leather_coat","fork").to_save())
	var clean := _clean_save(raw)
	var inv := Inventory.new()
	inv.apply_save(clean.player.inventory)
	_check(clean.version == 23 and not clean.player.inventory.has("words") and inv.words.size() == 2 and "fork" in inv.words
		and "spring" in inv.words, "v16 migration credits owned and equipped inscriptions, never invented history")
	clean.player.inventory = Inventory.new().to_save()
	clean.player.inventory.words = ["spring","nope","spring",null,4,"fork"]
	var fixed := _clean_save(clean)
	_check(fixed.player.inventory.words == ["spring","fork"] and SaveDB.errors.size() == 4, "Sanitize duplicate, unknown and non-string discovery ids")
	inv.apply_save(fixed.player.inventory)
	_check(inv.words == ["spring","fork"] and not inv.stat_totals().has("word_spring") and inv.to_save().words == inv.words, "Discovery persists without gear and cannot grant stats by itself")
	clean.player.inventory.words = {"spring":true}
	_check(not _clean_save(clean).player.inventory.has("words") and not SaveDB.errors.is_empty(), "A malformed discovery ledger does not block loading")
	inv.apply_save(_clean_save(_sample_save()).player.inventory)
	_check(inv.words.is_empty() and not inv.to_save().has("words"), "Switching characters clears the previous ledger")

func _test_words_catalog() -> void:
	var main := await _spawn()
	var game := _game(main)
	var book := GearCatalog.new()
	var sword := ItemDB.item("training_sword")
	book.prepare(game)
	book.choose(sword)
	var query := RuneWords.title("spring")
	var effect := RuneWords.description("spring")
	book.filter(query,"",0)
	_check(sword not in book.results and not "\n".join(book.notes(1)).contains(effect), "Catalog neither indexes nor explains undiscovered words")
	game.player.inventory.add_stack(_piece("training_sword","spring"))
	book.prepare(game)
	book.filter(query,"",0)
	book.choose(sword)
	_check(sword in book.results and "\n".join(book.notes(1)).contains(effect) and ItemDB.item("iron_sword") not in book.results, "A discovered title locates compatible bases and explains its effect")
	await _drop(main)
