extends "res://tests/harness.gd"
## 共鸣由实际镶嵌位置、珠宝种类和已接受的词缀决定。试配不能修改人物或存档。
func _test_bond_table() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GemBond.FILE))
	_check(GemBond.validate(raw).is_empty() and GemBond.effect("burst",3).get("poise") == 3 and GemBond.errors.is_empty(),"BONDS: load all three effects")
	_check(not GemBond.validate(raw.merged({"unknown":0})).is_empty() and not GemBond.validate(null).is_empty(),"BONDS: require the exact configuration")
	_check(not GemBond.validate(raw.merged({"pull_speed":-2},true)).is_empty(),"BONDS: positive pull speed")
	var bad := 0
	for line: Variant in [null,[1,2],[1,2,2],[3,2,4],[0,1,2],[1.5,2,3],[1,2,51]]:
		if not GemBond.validate(raw.merged({"burst":line},true)).is_empty():
			bad += 1
	_check(bad == 7,"BONDS: reject missing, fractional, excessive and nonascending tiers")
	_check(GemBond.effect("unknown",2).is_empty() and GemBond.effect("relay",0).is_empty() and GemBond.effect("pull",4).is_empty(),"BONDS: invalid effect queries are inert")
	_check(GemBond.effect("pull",2).get("pull_speed") == 1080 and GemBond.effect("relay",3).get("value") == 800,"BONDS: read the configured speed and timer")

func _pair(stat: String, form: String, n := 1) -> Array:
	return [{"key":stat,"tier":n},{"key":form,"tier":1}]

func _two(second := "gale", other := "wind") -> StarBook:
	var b := StarBook.new()
	b.light("echo",30)
	b.light(other,30)
	for id: String in ["chime", second]:
		b.jewels.earn(id,10)
	b.jewels.set_stone("pulse","chime",b.lit)
	b.jewels.set_stone(other,second,b.lit)
	return b

func _test_bond_distance() -> void:
	var b := StarBook.new()
	b.loan = true
	var roots := ["pulse","shell","iron","wind","knot","mist"]
	for root: String in roots:
		b.light(root,30)
	var pairs := 0
	for i in 6:
		for j in 6:
			if i == j:
				continue
			b.jewels.sockets.clear()
			b.jewels.set_stone(roots[i],"chime",b.lit)
			b.jewels.set_stone(roots[j],"dew",b.lit)
			var r := b.bond()
			var gap := absi(i-j)
			var expected := "burst" if gap == 3 else "relay" if gap in [2,4] else "pull"
			if r.get("kind") == expected and r.get("tier") == 1 and r.get("roots") == [roots[mini(i,j)],roots[maxi(i,j)]]:
				pairs += 1
	_check(pairs == 30,"BONDS: both orders of all fifteen path pairs include the wraparound gap")
	_check(b.preview_copy().bond() == b.bond() and b.jewels.progress.is_empty(),"BONDS: preserve both practice sockets on a character with no permanent stones")
	b.jewels.sockets = {"mist":"chime","pulse":"dew"}
	_check(b.bond().get("value") == 80,"BONDS: first and last paths pull")
	b.lit.erase("pulse")
	_check(b.bond().is_empty(),"BONDS: dark sockets cannot fuel a bond")
	b.lit.pulse = true
	b.jewels.sockets.mist = "dew"
	_check(b.bond().is_empty(),"BONDS: one jewel cannot pair with itself")
	b.jewels.sockets = {"mist":"chime","pulse":"dew"}
	b.loan = false
	_check(b.bond().is_empty(),"BONDS: unowned permanent stones are inert")
	b.reset()
	_check(b.bond().is_empty(),"BONDS: reset drops the bond")

func _test_bond_affixes() -> void:
	var b := _two()
	var box := b.jewels
	_check(b.bond().get("tier") == 2 and b.bond().paired and not b.bond().matched,"BONDS: rewrite plus conversion works even before identification")
	box.facets.chime = {"active":_pair("hp","stun")}
	box.facets.gale = {"active":_pair("int","bind",3),"pending":_pair("hp","stun",2)}
	_check(b.bond().get("value") == 18,"BONDS: top tier alone and pending double match cannot boost a normal pair")
	var before := b.to_save()
	var copy := b.preview_copy()
	copy.jewels.resolve("gale",true)
	_check(copy.bond().get("tier") == 3 and copy.bond().value == 24 and before == b.to_save(),"BONDS: two matching affixes grant just one tier on a private preview")
	box.resolve("gale",false)
	_check(b.bond().get("tier") == 2,"BONDS: declined offers never take effect")
	box.facets.gale.active = _pair("hp","bind",3)
	_check(b.bond().get("matched",false),"BONDS: same prefix at different tiers counts")
	box.facets.gale.active = _pair("int","stun")
	_check(b.bond().get("matched",false),"BONDS: same suffix counts independently")
	var errors := PackedStringArray()
	var clean := StarBook.sanitize(JSON.parse_string(JSON.stringify(b.to_save())),30,"sorceress",errors)
	var loaded := StarBook.new()
	loaded.apply_save(clean)
	_check(errors.is_empty() and loaded.bond() == b.bond() and not clean.jewels.has("bond"),"BONDS: recompute after save without storing derived effects")
	var old := b.bond()
	old.ids.reverse()
	old.value = 0
	_check(b.bond().get("value") == 24 and b.bond().ids == ["chime","gale"],"BONDS: never share the computed result")
	b.refund("wind")
	_check(b.bond().is_empty() and box.lines("gale").size() == 2,"BONDS: refund removes the bonus but preserves the affixes")
	b = _two("dew","iron")
	_check(b.bond().get("value") == 400 and not b.bond().paired,"BONDS: two rewrites use base strength")
	b.jewels.earn("gale",1)
	b.jewels.earn("sand",1)
	b.jewels.set_stone("pulse","gale",b.lit)
	b.jewels.set_stone("iron","sand",b.lit)
	_check(b.bond().get("tier") == 1,"BONDS: two conversions do not satisfy the mixed type rule")

func _test_bond_recipe() -> void:
	var b := _two("gale","shell")
	var c := b.jewels
	c.earn("chime",8)
	c.forge("hour")
	c.set_stone("shell","hour",b.lit)
	_check(b.bond().get("rare",false) and b.bond().paired and b.bond().tier == 2,"BONDS: recipe ingredient powers an existing legend")
	c.facets.chime = {"active":_pair("hp","echo",3)}
	_check(b.bond().get("value") == 180,"BONDS: highest stat tier boosts the legendary pair")
	c.facets.chime.active[0].tier = 2
	var below: bool = b.bond().get("value") == 130
	c.facets.chime.active[1].tier = 3
	_check(below and b.bond().get("value") == 180,"BONDS: either affix can reach the legendary threshold")
	c.loan = true
	c.use_class("sorceress")
	c.set_stone("shell","twins",b.lit)
	_check(b.bond().get("value") == 130 and not b.bond().paired,"BONDS: a noningredient can still reach tier two")
	c.set_stone("shell","prismink",b.lit)
	_check(b.bond().get("value") == 180,"BONDS: class recipes accept their second ingredient")
	c.loan = false
	c.earn("abyss",4)
	c.earn("chime",6)
	c.forge("prismink")
	c.job = "warrioress"
	_check(c.count("prismink") == 1 and b.bond().is_empty(),"BONDS: reject an incompatible relic even before pruning sockets")
	c.use_class("sorceress")
	c.sockets.pulse = "hour"
	_check(b.bond().is_empty(),"BONDS: no legend pair even on malformed input")
	c.sockets.pulse = "chime"
	b.set_class("archer")
	_check(b.bond().is_empty() and c.sockets == {"pulse":"chime"},"BONDS: swapping classes ends a relic bond")

func _click(c: Control) -> void:
	await _mouse_click(c.get_global_rect().get_center())
	await _step(4)

func _setup_mage() -> Node2D:
	var job := Game.new_class
	Game.new_class = "sorceress"
	var main := await _spawn()
	Game.new_class = job
	var p := _game(main).player
	p.level = 30
	p.skills.grant("thunder_strike")
	p.skills.set_slot(0,"thunder_strike")
	var book := p.stars
	book.apply_save(_two().to_save())
	book.assign("echo","thunder_strike",p.class_id)
	var c := book.jewels
	c.facets.chime = {"active":_pair("hp","stun",2),"pending":_pair("int","stun",3)}
	c.facets.gale = {"active":_pair("hp","bind",3)}
	return main

func _test_bond_cast() -> void:
	var main := await _setup_mage()
	var g := _game(main)
	var p := g.player
	var book := p.stars
	var original := book.to_save()
	var def := SkillDB.skill("thunder_strike")
	var preview := StarText.estimate(p,def,"echo",book.mods(p.stat_bonuses))
	_check(preview[1] == "56% × 3 + 69%" and book.to_save() == original,"BONDS: Chime and Mirror preview exactly one finishing hit")
	_check(StarText.estimate(p,def,"",book.mods(p.stat_bonuses))[1] == "200%","BONDS: an unbound skill has no extra multiplier")
	g.enter_training()
	await _step(5)
	var hall := g.place as TrainingGround
	_check(p.try_cast(0) and p._segments.size() == 4 and p._segments[0].damage == 56 and p._segments[3].damage == 69,"BONDS: the real cast matches the projected fourth hit")
	var tail: AttackDef = p._segments.back()
	GemImpact.landed(p,tail)
	var entries := hall.report.journal.events.filter(func(r: Dictionary) -> bool: return r.kind == "bond")
	_check(entries.size() == 1 and entries[0].info.value == 24,"BONDS: training stores the triggered strength once")
	book.jewels.resolve("chime",true)
	_check(book.bond().get("tier") == 2 and entries.size() == 1 and TrainingJournal.describe(entries[0])[2].contains("24%"),"BONDS: reforge does not rewrite combat history")
	g.enter_town()
	await _step(4)
	_check(book.to_save() == original and book.bond().get("value") == 24,"BONDS: leaving practice restores the original offer and bond")
	await _drop(main)

func _test_bond_panel() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _setup_mage()
	var p := _game(main).player
	var book := p.stars
	var ui: CanvasLayer = main.get_node("SkillUI")
	var atlas: ConstellationUI = ui._atlas
	var box := atlas._gems
	var sheet := atlas._bond
	var before := book.to_save()
	await _press("toggle_skills")
	await _step(4)
	await _click(ui._sky)
	_check(atlas._link.visible and sheet.bond == book.bond() and not atlas.chart.trial and atlas._preview.ends_with("56% × 3 + 69%"),"BONDS UI: current arc and real skill total")
	await _click(atlas._link)
	_check(sheet.visible and sheet.bond.get("kind") == "burst","BONDS UI: open current pair")
	await _press("ui_cancel")
	_check(not sheet.visible and atlas.visible and not box.visible,"BONDS UI: close one level")
	await _click(atlas._chest)
	await _click(box._forge)
	var page := box.workshop
	_check(page.visible and sheet.bond.get("tier") == 2 and atlas.chart.trial and book.bond().get("tier") == 3,"BONDS UI: reforge preview sees a lost tier before applying")
	_check(page._comparison.ends_with("56% × 3 + 66%") and page._weaker and not page._bond_change.is_empty() and book.to_save() == before,"BONDS UI: pending choice compares the actual final strike only")
	await _click(atlas._link)
	var label := atlas._link.text
	await _press("switch_language")
	_check(sheet.visible and label != atlas._link.text and sheet.preview == "Reforge preview" and book.to_save() == before,"BONDS UI: retranslate the preview without committing")
	await _press("switch_language")
	await _press("ui_cancel")
	_check(page.visible and not sheet.visible and page._take.visible,"BONDS UI: escape to the untouched offer")
	await _click(page._take)
	_check(sheet.bond == book.bond() and not atlas.chart.trial and sheet.bond.tier == 2,"BONDS UI: accepting commits the new bond")
	await _click(page._back)
	await _click(atlas._link)
	before = book.to_save()
	await _mouse_click(atlas.chart.global_position+atlas.chart.point("shell"))
	await _step(4)
	_check(sheet.preview == "Socket preview" and sheet.bond.get("kind") == "relay" and book.to_save() == before and not book.lit.has("shell"),"BONDS UI: a trial move previews a new path without paying")
	await _click(sheet._back)
	await _click(box._action)
	_check(book.bond() == sheet.bond and book.bond().get("kind") == "relay" and book.lit.has("shell") and not atlas.chart.trial,"BONDS UI: committing the move activates the new effect")
	await _click(box._action)
	_check(book.bond().is_empty() and sheet.bond.is_empty(),"BONDS UI: removing one stone clears the effect")
	await _click(atlas._close)
	await _drop(main)
	Game.dev_mode = dev

func _test_bond_blocked() -> void:
	var main := await _setup_mage()
	var p := _player(main)
	var b := p.stars
	var plan := b.to_save()
	var panel := JewelPanel.new()
	var sheet := BondPanel.new()
	panel.open(p,"pulse")
	panel.sync()
	panel.id = "dew"
	panel.sync()
	sheet.sync(b,panel)
	_check(panel._action.disabled and sheet.bond == b.bond() and sheet.preview.is_empty(),"BONDS UI: missing jewels cannot replace an active pair")
	panel.id = "chime"
	panel.root = "iron"
	panel._level = 1
	panel.sync()
	sheet.sync(b,panel)
	_check(panel._action.disabled and sheet.preview.is_empty() and b.to_save() == plan,"BONDS UI: no misleading preview for an unaffordable path")
	panel._level = 30
	panel.root = "wind"
	panel.sync()
	sheet.sync(b,panel)
	_check(sheet.preview == "Socket preview" and sheet.bond.is_empty() and b.to_save() == plan,"BONDS UI: moving onto the other socket predicts losing the bond")
	panel.free()
	sheet.free()
	await _drop(main)
