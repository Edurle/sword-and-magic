extends "res://tests/harness.gd"
## 实物图、金币、名牌的布局与拾取逻辑分离。检查实际挂载的图与世界坐标，不依赖有窗口时才执行的绘制回调。

func _test_ground_art() -> void:
	var main := await _spawn_main()
	# 检查真实表里的全部常规道具，而不只抽查一件铁剑。专属配置的大图走另一套断言。
	var probe := GroundItem.new()
	var missing: Array[String] = []
	for id: String in ItemDB.ids():
		var def := ItemDB.item(id)
		probe.stack = ItemStack.new(def)
		if def.drop.is_empty() and (not probe.picture() is AtlasTexture or probe.picture() != RealmArt.item_icon(def)):
			missing.append(id)
	probe.free()
	_check(missing.is_empty() and not ItemDB.item("drop_art_blade").monster_drop,
		"GROUND ART: live loot has inventory art, legacy weapon fixture stays out of random drops " + str(missing))
	var room := _room(main)
	var world := room.world
	var arena := room.arena
	var p := _player(main)
	p.reset(Vector2(280, 470))
	var sword := GroundItem.place(world, arena, Vector2(710, 500), ItemStack.new(ItemDB.item("iron_sword")))
	var axe := GroundItem.place(world, arena, Vector2(565, 500), ItemStack.new(ItemDB.item("bell_axe")))
	var blade := GroundItem.place(world, arena, Vector2(1010, 500), ItemStack.new(ItemDB.item("drop_art_blade")))
	var gold := GroundGold.place(world, arena, Vector2(865, 500), 2345)
	var stack := ItemStack.new(ItemDB.item("iron_scrap"), 12)
	var scrap := GroundItem.place(world, arena, Vector2(375, 495), stack)
	var labels := scrap.labels
	await _step(3)
	var coin := gold.image.texture as AtlasTexture
	var sprite := sword.image.texture as AtlasTexture
	_check(sprite != null and sprite == RealmArt.item_icon(sword.stack.def) and sword.image.material is ShaderMaterial
		and sprite != UiKit.icon(sword.stack.def.icon) and sword.picture_size() == Vector2.ONE * GroundItem.ICON,
		"GROUND ART: bag atlas on the floor, old matte removed on the sprite only")
	_check(axe.image.texture == RealmArt.item_icon(axe.stack.def) and axe.image.texture.get_size() == Vector2(192, 192)
		and axe.image.material == null and axe.picture_rect().size == Vector2.ONE * GroundItem.ICON,
		"GROUND ART: transparent forged weapon retains its native colors at a readable scale")
	_check(blade.image.texture == Art.texture(blade.stack.def.drop) and blade.image.material == null and blade._beam()
		and blade.picture_size().x <= GroundItem.ICON and is_equal_approx(blade.picture_size().aspect(), 1.5)
		and not sword._beam(), "GROUND ART: oversized dedicated art retains its aspect ratio, epic signal stays distinct")
	_check(coin != null and coin.region == RealmArt.crop(RealmArt.find("loot_icons", "_coins")).region
		and gold.image.material == sword.image.material and is_equal_approx(gold.picture_height(), 54.0)
		and labels.card_for(gold).get("text") == I18n.num(2345) + " G" and labels.card_for(gold).get("key") == "",
		"GROUND ART: minted coin region and localized amount with no manual pickup prompt")
	_check(axe.labels == labels and gold.labels == labels and p.nearest_item() == scrap and scrap.highlighted
		and labels.card_for(scrap).get("key") == SkillDB.action_key("pick_up") and labels.card_for(axe).get("key") == ""
		and labels.card_for(axe).get("tint") == ItemDB.rarity_color(axe.stack.def.rarity),
		"GROUND ART: one shared layer, only the actual nearest item advertises pickup, rarity follows the definition")
	var keys: PackedInt32Array = Settings._keys["pick_up"]
	Settings._keys["pick_up"] = PackedInt32Array([KEY_PAGEUP, KEY_NONE])
	I18n.refresh_texts()
	await _step(2)
	var plate := labels.card_for(scrap)
	_check(plate.get("key") == SkillDB.action_key("pick_up") and plate.get("badge", 0) > 21,
		"GROUND ART: a remapped long key gets its own measured badge")
	Settings._keys["pick_up"] = keys
	I18n.refresh_texts()
	scrap.take(3)
	gold.take(2222)
	await _step(2)
	_check(labels.card_for(scrap).get("text") == I18n.t(stack.def.display_name) + " ×9"
		and labels.card_for(gold).get("text") == "123 G", "GROUND ART: partial pickup updates both counts")
	scrap.take(8)
	await _step(2)
	_check(labels.card_for(scrap).get("text") == I18n.t(stack.def.display_name), "GROUND ART: no obsolete stack count on a single item")
	var listed := p.try_pick_up()
	await _step(2)
	_check(listed and not is_instance_valid(scrap) and labels._cards.size() == 4,
		"GROUND ART: a pickup removes only its plate, no stale reference")
	# 直接堆在同一处，模拟墙角无处再撒和读档挤在一起的最坏情况。
	var at := Vector2(450, 465)
	var pile: Array[GroundDrop] = []
	for id: String in ["bell_axe", "ironroot", "ruby_ring", "fault_focus", "element_shard", "iron_scrap"]:
		var item := ItemStack.new(ItemDB.item(id))
		if id == "bell_axe":
			item.plus = 9
		pile.append(GroundItem.place(world, arena, at, item))
	p.reset(at - Vector2(15, 0))
	await _step(3)
	var all_fit := true
	var full_view := Rect2(Vector2.ZERO, CameraRig.UNIT)
	var used: Array[Rect2] = []
	for item in pile:
		var r: Rect2 = labels.card_for(item).get("rect", Rect2())
		all_fit = all_fit and labels.card_for(item).get("thumb") == item.image.texture and r.has_area() and full_view.encloses(r) and not item.picture_rect().intersects(r)
		for other in used:
			all_fit = all_fit and not r.intersects(other)
		used.append(r)
	_check(all_fit and labels.card_for(pile[0]).get("text", "").begins_with("+9 ") and labels.card_for(pile[0]).get("focus", false),
		"GROUND ART: six piled drops keep separate readable labels, enhancement prefix and correct pickup priority")
	var edge := GroundItem.place(world, arena, Vector2(42, 611), ItemStack.new(ItemDB.item("tremor_chain")))
	var flying := GroundItem.toss(world, arena, Vector2(305, 450), -1, ItemStack.new(ItemDB.item("potion_hp_small")))
	await _step(3)
	labels.layout(Rect2(Vector2(2.28, 0.47), CameraRig.UNIT))
	var rect: Rect2 = labels.card_for(edge).get("rect", Rect2())
	_check(rect.has_area() and rect.position.x >= 11.28 and rect.end.y < 720.0 - UiKit.BOTTOM - UiKit.ROW_HEIGHT
		and not rect.intersects(edge.picture_rect()), "GROUND ART: left edge and combat bar do not cut off the item tag")
	_check(flying.height > 0 and not flying.settled and flying.image.position.y < -flying.height and labels.card_for(flying).is_empty(),
		"GROUND ART: only the object is visible while the item is airborne")
	await _step(43)
	_check(flying.settled and labels.card_for(flying).get("rect", Rect2()).has_area(), "GROUND ART: landing adds the pickup label")
	# 自定义金币图不走旧图集，未被放大的小图也不会被强制撑大。
	ShopDB._gold_image = "res://assets/drops/ember_blade.png"
	ShopDB._gold_visual = {"scale": Vector2.ONE * 0.25}
	var custom := GroundGold.place(world, arena, Vector2(1040, 384), 50)
	_check(custom.image.texture == Art.texture(ShopDB._gold_image) and custom.image.material == null and custom.picture_size() == Vector2(24, 16),
		"GROUND ART: a custom currency sprite keeps its own scale and transparency")
	ShopDB._reset()
	ShopDB.ensure_loaded()
	await _drop(main)
