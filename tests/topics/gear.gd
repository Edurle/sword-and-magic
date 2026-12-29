extends "res://tests/harness.gd"
## 测试的主题之一: 强化的进阶(无视防御、保护券、增幅)/ 装备的随机词条。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

# ---------------------------------------------------------------- 强化的进阶(任务 84): 配置
## 无视防御的攻击的两个属性键、保护券(gear.json 的 enhance.ticket + 会碎的那几步的 ticket)、增幅那一套表(gear.json 的 amplify)和增幅书(道具 effect 的 amplify)怎么读、写坏了怎么报。
## 真表里的数值都是测试数据(红字每级加多少、增幅的成功率 / 花费)
func _test_forge_config() -> void:
	GearDB.ensure_loaded()
	ItemDB.ensure_loaded()
	ShopDB.ensure_loaded()
	var sword := ItemDB.item("iron_sword")
	var ring := ItemDB.item("copper_ring")
	var medal := ItemDB.item("novice_medal")
	var amp := GearDB.Kind.AMPLIFY
	var forge := ShopDB.shop("forge")
	_check(GearDB.errors.is_empty() and ItemDB.errors.is_empty() and ShopDB.errors.is_empty(), "FORGE CONFIG: gear.json, items.json and shops.json load without errors  %s %s %s" % [str(GearDB.errors), str(ItemDB.errors), str(ShopDB.errors)])
	_check(ItemDB.STAT_INFO.has("ignore_atk") and ItemDB.STAT_INFO["ignore_atk"]["kind"] == "int" and ItemDB.STAT_INFO.has("ignore_matk") and ItemDB.STAT_INFO["ignore_matk"]["kind"] == "int"
		and ItemDB.stat_name("ignore_atk") == "Physical Attack (Ignore Defense)" and ItemDB.stat_name("ignore_matk") == "Magic Attack (Ignore Defense)" and ItemDB.format_stat("ignore_atk", 9.0) == "+9"
		and ItemDB.EFFECT_KEYS.has("amplify") and ItemDB.AMPLIFY_KINDS == ["str", "int", "vit", "spi"],
		"FORGE CONFIG: two stat keys for attack that ignores defence - ignore_atk / ignore_matk, whole numbers shown like plain attack (+9); the amplify book's effect key and the four attributes a red letter can be")
	_check(GearDB.enhance_stats("weapon", 3) == {"ignore_atk": 10, "ignore_matk": 10} and not GearDB.enhance_stats("weapon", 3).has("atk") and GearDB.enhance_stats("weapon", 1) == {"ignore_atk": 3, "ignore_matk": 3}
		and GearDB.enhance_stats("top", 3) == {"def": 18} and GearDB.enhance_stats("ring", 3) == {"mdef": 12} and GearDB.enhance_stats("earring", 2) == {"atk": 4, "matk": 4},
		"FORGE CONFIG: reinforcing a weapon adds physical and magic attack that ignore defence (DNF's own page), by the same curve as before (+3: 10); armour still adds defence, jewellery magic defence, earrings plain attack")

	# ---- 保护券: 强化的那一种是 forge_ticket; 只有会碎的那两步(武器的 12 -> 13、别的的 10 -> 11)有用券的写法, 用了券 = 归零
	_check(GearDB.ticket_item() == "forge_ticket" and ItemDB.has("forge_ticket") and ItemDB.item("forge_ticket").type == ItemDef.Type.MATERIAL and ItemDB.item("forge_ticket").max_stack > 1
		and GearDB.step_ticket("weapon", 12) and GearDB.step_ticket("ring", 10) and not GearDB.step_ticket("weapon", 11) and not GearDB.step_ticket("weapon", 13) and not GearDB.step_ticket("weapon", 9)
		and not GearDB.step_ticket("nope", 0),
		"FORGE CONFIG: the reinforce ticket is a stackable material (forge_ticket); only the two steps that can destroy a piece - a weapon's 12 -> 13, anything else's 10 -> 11 - have a 'with a ticket' line")
	_check(GearDB.enhance_step("weapon", 12) == {"to": 13, "fail": GearDB.Fail.BREAK, "by": 1} and GearDB.enhance_step("weapon", 12, true) == {"to": 13, "fail": GearDB.Fail.RESET, "by": 1}
		and GearDB.enhance_step("ring", 10, true) == {"to": 11, "fail": GearDB.Fail.RESET, "by": 1} and GearDB.enhance_step("weapon", 11, true) == {"to": 12, "fail": GearDB.Fail.DROP, "by": 3}
		and GearDB.enhance_step("weapon", 11) == {"to": 12, "fail": GearDB.Fail.DROP, "by": 3} and GearDB.enhance_step("ring", 2) == {"to": 3, "fail": GearDB.Fail.NONE, "by": 1} and GearDB.enhance_step("ring", 3)["fail"] == GearDB.Fail.DROP
		and GearDB.enhance_chance("weapon", 12, "common") == 25.0,
		"FORGE CONFIG: with a ticket the destroying step becomes 'back to +0'; any other step reads the same with or without one (the first three never fail, the fourth drops one level), and the chance is the same either way")

	# ---- 增幅: 另一套表
	_check(GearDB.KIND_NAMES == ["enhance", "amplify"] and GearDB.ticket_item(amp) == "amp_ticket" and ItemDB.item("amp_ticket").type == ItemDef.Type.MATERIAL
		and GearDB.max_plus("weapon", amp) == 13 and GearDB.max_plus("ring", amp) == 11 and GearDB.max_plus("weapon") == 13 and GearDB.max_plus("ring") == 11,
		"FORGE CONFIG: the amplify table sits beside the reinforce table with a ticket of its own (amp_ticket); both are as long (weapons to +13, the rest to +11)")
	_check(GearDB.enhance_step("ring", 3, false, amp) == {"to": 4, "fail": GearDB.Fail.NONE, "by": 1} and GearDB.enhance_step("ring", 4, false, amp)["fail"] == GearDB.Fail.DROP
		and GearDB.enhance_step("ring", 6, false, amp)["fail"] == GearDB.Fail.DROP and GearDB.enhance_step("ring", 7, false, amp)["fail"] == GearDB.Fail.RESET
		and GearDB.enhance_step("ring", 9, false, amp)["fail"] == GearDB.Fail.RESET and GearDB.enhance_step("ring", 10, false, amp) == {"to": 11, "fail": GearDB.Fail.BREAK, "by": 1}
		and GearDB.enhance_step("ring", 10, true, amp) == {"to": 11, "fail": GearDB.Fail.RESET, "by": 1} and GearDB.enhance_step("ring", 11, true, amp).is_empty()
		and GearDB.enhance_step("weapon", 12, false, amp) == {"to": 13, "fail": GearDB.Fail.BREAK, "by": 1} and GearDB.enhance_step("weapon", 12, true, amp)["fail"] == GearDB.Fail.RESET
		and GearDB.enhance_step("weapon", 4, false, amp) == {"to": 5, "fail": GearDB.Fail.DROP, "by": 1} and GearDB.enhance_step("weapon", 7, false, amp) == {"to": 8, "fail": GearDB.Fail.RESET, "by": 1}
		and GearDB.enhance_step("weapon", 10, true, amp) == {"to": 11, "fail": GearDB.Fail.RESET, "by": 1}
		and GearDB.enhance_step("weapon", 10, false, amp)["fail"] == GearDB.Fail.BREAK and GearDB.step_ticket("weapon", 10, amp) and GearDB.step_ticket("weapon", 11, amp) and GearDB.step_ticket("weapon", 12, amp),
		"FORGE CONFIG: amplifying fails as in DNF - +1 to +4 never fail, +5 to +7 drop one level, +8 to +10 go back to +0, beyond that the piece is destroyed unless a ticket makes it +0 (a weapon: +11 to +13)")
	_check(GearDB.enhance_chance("ring", 3, "legendary", amp) == 100.0 and GearDB.enhance_chance("ring", 4, "common", amp) == 90.0 and GearDB.enhance_chance("ring", 9, "common", amp) == 45.0
		and GearDB.enhance_chance("ring", 10, "epic", amp) == 35.0 and GearDB.enhance_chance("weapon", 10, "common", amp) == 40.0 and GearDB.enhance_chance("weapon", 12, "common", amp) == 30.0
		and GearDB.enhance_chance("ring", 11, "common", amp) == 0.0 and GearDB.enhance_chance("weapon", 3, "common") == 95.0 and GearDB.enhance_chance("weapon", 10, "common") == 35.0,
		"FORGE CONFIG: amplify's chances are test data shaped on the community's numbers - 100 four times, 90 / 80 / 70, 60 / 50 / 45, then 40 / 35 / 30 for a weapon's last three - and leave the reinforce table alone")
	_check(GearDB.amplify_stats("weapon", 0, "str").is_empty() and GearDB.amplify_stats("weapon", 1, "str") == {"str": 2} and GearDB.amplify_stats("weapon", 3, "int") == {"int": 7}
		and GearDB.amplify_stats("ring", 10, "spi") == {"spi": 29} and GearDB.amplify_stats("weapon", 13, "vit") == {"vit": 42} and GearDB.amplify_stats("weapon", 2, "atk").is_empty()
		and GearDB.amplify_stats("title", 3, "str").is_empty() and GearDB.amplify_stats("weapon", 2, "").is_empty() and GearDB.amplify_stats("weapon", 13, "str") == {"str": 42},
		"FORGE CONFIG: the red letter of an amplified piece grows with its level - 2 x (n + 0.1 x n(n-1)/2), the same curve as before - in whichever of the four attributes it carries (+3: 7, +10: 29, +13: 42)")
	_check(GearDB.enhance_cost(sword, 0, amp) == {"gold": 120, "materials": {"soul_essence": 2}} and GearDB.enhance_cost(sword, 3, amp) == {"gold": 192, "materials": {"soul_essence": 2}}
		and GearDB.enhance_cost(ring, 9, amp) == {"gold": 336, "materials": {"soul_essence": 2}} and GearDB.enhance_cost(ItemDB.item("worldbreaker"), 0, amp)["materials"] == {"soul_essence": 5}
		and GearDB.enhance_cost(sword, 13, amp) == {"gold": 0, "materials": {}} and GearDB.enhance_cost(sword, 0) == {"gold": 60, "materials": {}} and GearDB.enhance_cost(medal, 0, amp) == {"gold": 0, "materials": {}},
		"FORGE CONFIG: amplifying costs its own gold - ceil((100 + 40 x (level - 1)) x (1 + 0.2 x (n - 1)) x rarity) - and Soul Essences every step (ceil(1 x rarity): 2 for an uncommon piece, 5 for a legendary one): the Lv.1 uncommon sword 120 G for +1, 192 G for +4, the uncommon ring 336 G for +10; reinforcing still costs 60 G and no material for +1")
	_check(GearDB.can_amplify(sword) and GearDB.can_amplify(ring) and not GearDB.can_amplify(medal) and not GearDB.can_amplify(ItemDB.item("potion_hp_small")) and not GearDB.can_amplify(null)
		and GearDB.kind_of(null) == GearDB.Kind.ENHANCE and GearDB.kind_of(ItemStack.new(sword)) == GearDB.Kind.ENHANCE,
		"FORGE CONFIG: whatever can be reinforced can be amplified - titles and non-gear cannot; a piece without a red letter goes by the reinforce table")

	# ---- 测试道具: 两张保护券(材料)和增幅书(消耗品), 铁匠铺卖
	var book := ItemDB.item("amp_book")
	var goods: Array = forge.goods.map(func(g: Dictionary) -> String: return str(g["id"]))
	_check(ItemDB.item("forge_ticket").type == ItemDef.Type.MATERIAL and ItemDB.item("amp_ticket").type == ItemDef.Type.MATERIAL and book.type == ItemDef.Type.CONSUMABLE
		and book.effect == {"amplify": "str"} and ItemDB.describe_effect(book.effect) == "Red letter: Strength" and ItemDB.describe_effect({"amplify": "vit"}) == "Red letter: Vitality"
		and book.display_name == "Amplify Book" and goods.size() == 13 and goods.slice(7) == ["forge_ticket", "amp_ticket", "amp_book", "constellation_chain", "riposte_chain", "tremor_chain"] and forge.offers("enhance"),
		"FORGE CONFIG: three test items - a Reinforce Protection Ticket and an Amplify Protection Ticket (materials) and an Amplify Book (a consumable whose effect names the attribute) - are sold at the forge")

	# ---- 写法与校验(喂一份小的): ticket 里没写的键照这一步自己的; ticket 只能写 fail / by、至少一样; 写了 ticket 的那一步要配了保护券才用得上;
	#      保护券要是材料; 增幅的属性里只能写四维
	GearDB._reset()
	GearDB._parse({
		"enhance": {
			"ticket": "iron_scrap",
			"levels": {"ring": [{"chance": 50, "ticket": {"fail": "none"}}, {"chance": 40, "fail": "drop", "by": 3, "ticket": {"fail": "reset"}}, {"chance": 30, "fail": "break", "ticket": {"by": 5}}, {"chance": 20, "ticket": {}}],
				"weapon": [{"chance": 100}]},
			"stats": {"ring": {"per_level": {"mdef": 4}}, "weapon": {"per_level": {"atk": 1}}},
		},
		"amplify": {
			"ticket": "potion_hp_small",
			"levels": {"ring": [{"chance": 50, "ticket": {"fail": "none"}}, {"chance": 50, "ticket": "junk"}]},
			"stats": {"ring": {"per_level": {"str": 2, "atk": 3, "luck": 1}}},
		},
	})
	GearDB._loaded = true
	var bad := GearDB.errors
	_check(bad.size() == 6 and _reports(bad, "enhance.levels.ring 的第 4 步 的 ticket 里 fail / by 至少要写一样") and _reports(bad, "amplify.levels.ring 的第 2 步 的 ticket 不是一个对象")
		and _reports(bad, "amplify.stats.ring 的 per_level 里只能写四维(红字: [\"str\", \"int\", \"vit\", \"spi\"]): 'atk'") and _reports(bad, "amplify.stats.ring 的 per_level 里只能写四维(红字: [\"str\", \"int\", \"vit\", \"spi\"]): 'luck'")
		and _reports(bad, "amplify.ticket: 要是一种材料的道具 id(保护券): 'potion_hp_small'")
		and _reports(bad, "amplify.levels.ring 的第 1 步写了 ticket(用保护券的那一步), 但 amplify.ticket 没有配保护券是哪种道具"),
		"FORGE VALIDATION: an empty ticket line, a ticket that is not an object, each attribute outside the four on a red letter, a ticket item that is not a material and a ticket line with no ticket item configured are each reported once  %s" % str(bad))
	_check(GearDB.max_plus("ring") == 3 and GearDB.ticket_item() == "iron_scrap" and GearDB.enhance_step("ring", 0, true) == {"to": 1, "fail": GearDB.Fail.NONE, "by": 1}
		and GearDB.enhance_step("ring", 1) == {"to": 2, "fail": GearDB.Fail.DROP, "by": 3} and GearDB.enhance_step("ring", 1, true) == {"to": 2, "fail": GearDB.Fail.RESET, "by": 3}
		and GearDB.enhance_step("ring", 2) == {"to": 3, "fail": GearDB.Fail.BREAK, "by": 1} and GearDB.enhance_step("ring", 2, true) == {"to": 3, "fail": GearDB.Fail.DROP, "by": 5},
		"FORGE VALIDATION: what can be kept is kept - a ticket line that writes fail alone keeps the step's own drop count, one that writes by alone means 'on failure drop that many levels', and 'none' means a failure costs nothing; a broken step still ends its table there")
	_check(GearDB.max_plus("ring", amp) == 1 and GearDB.ticket_item(amp) == "" and not GearDB.step_ticket("ring", 0, amp) and GearDB.enhance_step("ring", 0, false, amp) == {"to": 1, "fail": GearDB.Fail.NONE, "by": 1}
		and GearDB.amplify_stats("ring", 1, "str") == {"str": 2} and GearDB.enhance_cost(sword, 0, amp) == {"gold": 0, "materials": {}} and GearDB.can_amplify(ring),
		"FORGE VALIDATION: on the amplify side the broken second step ends the table at one step, the red letter keeps its four-attribute entry, and the first step loses its ticket line because no amplify ticket is configured")
	_check(GearDB.can_enhance(sword) and not GearDB.can_amplify(sword), "FORGE VALIDATION: a slot that can be reinforced here but has no amplify table at all (the weapon in this small table) cannot take a red letter")
	# 存档里的强化等级按那一件自己那一套表的上限夹: 小表里强化的戒指到 +4、增幅的到 +1
	SaveDB.errors = PackedStringArray()
	var plain_saved: Dictionary = SaveDB._stack({"id": "copper_ring", "count": 1, "plus": 2}, "x")
	var red_saved: Dictionary = SaveDB._stack({"id": "copper_ring", "count": 1, "plus": 2, "amplify": "str"}, "x")
	_check(plain_saved == {"id": "copper_ring", "count": 1, "plus": 2} and red_saved == {"id": "copper_ring", "count": 1, "plus": 1, "amplify": "str"} and SaveDB.errors.size() == 1
		and _reports(SaveDB.errors, "x: copper_ring 的强化等级(2)比 1 大, 夹到 1"),
		"FORGE VALIDATION: a saved level is pulled back by the top of the table the piece goes by - +2 on a plain ring stays (the reinforce table here goes to +4), +2 on an amplified ring is pulled to the amplify table's +1  %s" % str(SaveDB.errors))
	SaveDB.errors = PackedStringArray()
	GearDB._reset()
	GearDB.ensure_loaded()
	_check(GearDB.errors.is_empty() and GearDB.ticket_item() == "forge_ticket" and GearDB.max_plus("ring", amp) == 11, "FORGE VALIDATION: the real rules load again after the small table")
	# ticket 不是文字(写成了数组 / 数): 报一条、当没有配保护券; ticket 里写了 fail / by 以外的键: 报一条、这一步不要; 空文字 = 没有保护券, 不报
	GearDB._reset()
	GearDB._parse({"enhance": {"ticket": ["iron_scrap"], "levels": {"ring": [{"chance": 100, "ticket": {"luck": 1}}]}, "stats": {"ring": {"per_level": {"mdef": 4}}}}})
	GearDB._loaded = true
	var not_word: PackedStringArray = GearDB.errors
	var not_word_top: int = GearDB.max_plus("ring")
	var not_word_ticket: String = GearDB.ticket_item()
	GearDB._reset()
	GearDB._parse({"enhance": {"ticket": "", "levels": {"ring": [{"chance": 100}]}, "stats": {"ring": {"per_level": {"mdef": 4}}}}})
	GearDB._loaded = true
	_check(not_word.size() == 2 and _reports(not_word, "enhance.ticket 要是一个不为空的文字(保护券的道具 id)") and _reports(not_word, "enhance.levels.ring 的第 1 步 的 ticket 里有不认识的字段 'luck'")
		and not_word_top == 0 and not_word_ticket == "" and GearDB.errors.is_empty() and GearDB.ticket_item() == "" and GearDB.max_plus("ring") == 1,
		"FORGE VALIDATION: a ticket that is not a word is reported once and counts as none; a ticket line with a key other than fail / by is reported once and that step is dropped; an empty word simply means there is no ticket  %s" % str(not_word))
	GearDB._reset()
	GearDB.ensure_loaded()
	_check(GearDB.errors.is_empty() and GearDB.ticket_item() == "forge_ticket", "FORGE VALIDATION: the real rules load again after those")

	# ---- 增幅书的 effect.amplify 只能是四维的一种
	ItemDB._reset()
	ItemDB._parse({
		"slots": [{"id": "weapon", "name": "Weapon"}],
		"rarities": [{"id": "common", "name": "Common", "color": "#ffffff"}],
		"tabs": [{"id": "equipment", "name": "Gear"}, {"id": "consumable", "name": "Potions"}, {"id": "material", "name": "Materials"}],
		"items": [
			{"id": "b_ok", "name": "B Ok", "type": "consumable", "rarity": "common", "icon": "res://icon.svg", "effect": {"amplify": "vit"}},
			{"id": "b_luck", "name": "B Luck", "type": "consumable", "rarity": "common", "icon": "res://icon.svg", "effect": {"amplify": "luck"}},
			{"id": "b_num", "name": "B Num", "type": "consumable", "rarity": "common", "icon": "res://icon.svg", "effect": {"amplify": 5}},
		],
	})
	ItemDB._loaded = true
	var ibad := ItemDB.errors
	_check(ibad.size() == 2 and _reports(ibad, "道具 'b_luck' 的 effect.amplify 只能是") and _reports(ibad, "道具 'b_num' 的 effect.amplify 只能是")
		and ItemDB.item("b_ok").effect == {"amplify": "vit"} and ItemDB.item("b_luck") != null and ItemDB.item("b_luck").effect.is_empty() and ItemDB.item("b_num").effect.is_empty(),
		"ITEM VALIDATION: an amplify book names one of the four attributes; another name or a number is reported and leaves the book without its effect  %s" % str(ibad))
	ItemDB._reset()
	ItemDB.ensure_loaded()
	_check(ItemDB.errors.is_empty() and ItemDB.ids().size() == JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json")).items.size() and ItemDB.item("amp_book").effect == {"amplify": "str"}, "ITEM VALIDATION: the real items load again after the broken ones")

	# ---- 截图脚本要能编译(同任务 80 ~ 83)
	var capture_broken: String = _capture_compiles()
	_check(capture_broken == "", "CAPTURE SCRIPT: tests/capture.gd, capture_base.gd and every file under tests/shots/ compile - the screenshot suite needs them (a merge that breaks one is caught here, not at the next capture)")

# ---------------------------------------------------------------- 强化的进阶(任务 84): 规则
## 无视防御的攻击: 伤害里出自它的那一段不乘防御(打中的一下 / 持续伤害的每一跳), 武器强化加的就是它(磨损了跟着没了, 召唤物照抄), 增幅书;
## 保护券: 成了不消耗、失败了才用掉、用券失败归零、没有券 NO_TICKET、用不上券的那一步不消耗; 增幅: 红字、走增幅的表和花费、加成 = 强化的 + 红字、存档带着红字
func _test_forge_rules() -> void:
	var sword := ItemDB.item("iron_sword")
	var ring := ItemDB.item("copper_ring")
	var essence := ItemDB.item("soul_essence")
	var amp := GearDB.Kind.AMPLIFY

	# ---- 无视防御的攻击: 伤害怎么算(探针判定: 100 伤害、不硬直不击退; 人物攻击力 200, 其中 60 无视防御)
	var main := await _spawn_main()
	var player := _player(main)
	_pacify(main)
	var slime := _spawn_monster(main, "slime", Vector2(672.0, 416.0))
	slime.max_hp = 100000
	slime.hp = 100000
	var probe := AttackDef.make({"damage": 100, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var spell := AttackDef.make({"damage": 100, "magic": true, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var hit := Hitbox.new(player, probe)
	player.attack_power = 200
	player.magic_power = 200
	player.ignore_attack = 60
	player.ignore_magic = 60
	slime.defense = 0.0
	slime.magic_defense = 0.0
	slime.facing = -player.facing
	_check(hit.damage() == 200 and hit.ignore_damage() == 60 and slime.damage_taken(hit) == 200 and slime.damage_taken(hit, true) == 300,
		"IGNORE DEFENSE: 200 attack against no defence is 200 damage, whichever part of it ignores defence (a critical multiplies the whole of it: 300)")
	slime.defense = 200.0
	var kept := slime.damage_taken(hit)
	player.ignore_attack = 0
	var plain := slime.damage_taken(hit)
	player.ignore_attack = 60
	_check(kept == 130 and plain == 100, "IGNORE DEFENSE: 200 defence halves 200 damage to 100; with 60 of the attack ignoring defence only the other 140 is halved - 70 + 60 = 130")
	var half := AttackDef.make({"damage": 50, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	_check(Hitbox.new(player, half).damage() == 100 and Hitbox.new(player, half).ignore_damage() == 30 and slime.damage_taken(Hitbox.new(player, half)) == 65,
		"IGNORE DEFENSE: a smaller hit from the same attack (a 50% skill): 100 damage with 30 of it ignoring defence - halved to 35 + 30 = 65; the ignoring part is the same share of the hit")
	slime.defense = 2000.0
	_check(slime.damage_taken(hit) == 73, "IGNORE DEFENSE: against 2000 defence the 140 comes to 13 and the 60 stays 60 (73)")
	player.attack_power = 60
	_check(hit.damage() == 60 and hit.ignore_damage() == 60 and slime.damage_taken(hit) == 60, "IGNORE DEFENSE: an attack that ignores defence entirely is not reduced at all")
	player.attack_power = 200
	player.ignore_attack = 300
	_check(hit.ignore_damage() == 200 and slime.damage_taken(hit) == 200, "IGNORE DEFENSE: the part that ignores defence is never more than the whole attack")
	player.ignore_attack = 60
	slime.defense = 200.0
	slime.damage_reduction = 50.0
	_check(slime.damage_taken(hit) == 65, "IGNORE DEFENSE: what comes out of the defence step is one number - damage reduction (and elements, back / aerial, the critical) multiply the whole of it: 130 halved is 65")
	slime.damage_reduction = 0.0
	slime.defense = 0.0
	slime.magic_defense = 200.0
	_check(Hitbox.new(player, spell).ignore_damage() == 60 and slime.damage_taken(Hitbox.new(player, spell)) == 130, "IGNORE DEFENSE: a magic hit works the same way, by the magic attack that ignores defence against magic defence")
	player.ignore_magic = 0
	_check(Hitbox.new(player, spell).ignore_damage() == 0 and slime.damage_taken(Hitbox.new(player, spell)) == 100, "IGNORE DEFENSE: without any of it the magic hit is back to 100")
	player.magic_power = 100
	_check(slime.damage_taken(Hitbox.new(player, spell)) == 50, "IGNORE DEFENSE: a weaker attacker (100 magic attack) is halved to 50")
	player.magic_power = 200
	player.ignore_magic = 60
	_check(Hitbox.new(player, spell).ignore_damage() == 60 and slime.damage_taken(Hitbox.new(player, spell)) == 130, "IGNORE DEFENSE: with 200 magic attack, 60 of it ignoring defence: 50 + 60 = 130 (the hitbox reads what the attacker has at that moment)")
	slime.attack_power = 200
	_check(Hitbox.new(slime, probe).ignore_damage() == 0, "IGNORE DEFENSE: a monster normally has none - its hitbox's ignoring part is 0")
	slime.ignore_attack = 60
	_check(Hitbox.new(slime, probe).ignore_damage() == 60, "IGNORE DEFENSE: a monster that gains the stat (a buff on it) gets the same on its own hits")
	slime.ignore_attack = 0
	# 持续伤害的每一跳: 上的时候按来源的攻击力算, 其中无视防御的那一段不乘防御
	_check(AilmentDB.tick_damage(40.0, 100.0, 200.0, 0.0) == 10 and AilmentDB.tick_damage(40.0, 100.0, 200.0, 0.0, 0.0) == 10 and AilmentDB.tick_damage(40.0, 100.0, 200.0, 0.0, 40.0) == 14
		and AilmentDB.tick_damage(40.0, 100.0, 0.0, 0.0, 40.0) == 20 and AilmentDB.tick_damage(40.0, 100.0, 2000.0, 0.0, 100.0) == 20 and AilmentDB.tick_damage(40.0, 100.0, 2000.0, 0.0, 0.0) == 2,
		"IGNORE DEFENSE: damage over time - 40 a second from 100 attack is 10 a tick against 200 defence; with 40 of the attack ignoring defence only the 60 that does not is halved (12) - 14 a tick; against 2000 defence 2, or the full 20 when all of it ignores defence")
	slime.defense = 200.0
	# 持续伤害按自己是不是魔法读物理 / 魔法的那一种: 先只给物理的
	player.ignore_magic = 0
	_check(slime.apply_ailment({"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 40.0}, player) and int(_layer(slime, "burn")["per_tick"]) == 20,
		"IGNORE DEFENSE: a burn (magic) laid by the player (200 magic attack) while only the PHYSICAL attack has the part that ignores defence ticks 20 - magic damage over time does not read that one")
	_check(slime.apply_ailment({"kind": "bleed", "chance": 100.0, "time": 3.0, "damage": 40.0}, player) and int(_layer(slime, "bleed")["per_tick"]) == 26,
		"IGNORE DEFENSE: a bleed (physical) does - 40% of 200 is 80 a second, 24 of it gets through whole, the other 56 halved: 26")
	player.ignore_attack = 0
	player.ignore_magic = 60
	_check(slime.apply_ailment({"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 40.0}, player) and int(_layer(slime, "burn")["per_tick"]) == 26
		and slime.apply_ailment({"kind": "bleed", "chance": 100.0, "time": 3.0, "damage": 40.0}, player) and int(_layer(slime, "bleed")["per_tick"]) == 20,
		"IGNORE DEFENSE: with only the MAGIC part it is the other way round - the burn ticks 26, the bleed 20")
	player.ignore_magic = 0
	_check(slime.apply_ailment({"kind": "poison", "chance": 100.0, "time": 3.0, "damage": 40.0}, player) and int(_layer(slime, "poison")["per_tick"]) == 20, "IGNORE DEFENSE: the same without the ignoring part ticks 20 - the old number")

	# ---- 人物的属性: 武器强化加的是无视防御的攻击(固定值, 不乘力量); 磨损了跟着没了; 召唤物照抄
	player._refresh_stats()
	var inv := player.inventory
	var scaled_attack := func(atk: int) -> int:
		return CharacterDB.scaled(CharacterDB.base_stat("attack", player.level) + JobDB.growth(player.class_id, "attack", player.level) + atk, player.strength, "attack")
	var p0: int = player.attack_power
	var sword_ref := Inventory.Ref.bag("equipment", 0)
	inv.stack_at(sword_ref).plus = 3
	_check(p0 == int(scaled_attack.call(12)) and player.ignore_attack == 0 and inv.equip_from(sword_ref) and player.ignore_attack == 10 and player.ignore_magic == 10
		and player.attack_power == int(scaled_attack.call(22)) + 10 and int(inv.stat_totals().get("atk", 0)) == 22,
		"GEAR: a +3 iron sword worn: its 22 attack is still scaled by Strength, its reinforcement's 10 attack that ignores defence is added as it is")
	var piece: ItemStack = inv.stack_at(Inventory.Ref.equip("weapon"))
	piece.durability = 0.0
	inv.changed.emit()
	_check(player.ignore_attack == 0 and player.attack_power == int(scaled_attack.call(0)), "GEAR: worn out, the sword gives neither its attack nor the part that ignores defence")
	piece.durability = 24.0
	inv.changed.emit()
	_check(player.ignore_attack == 10 and player.attack_power == int(scaled_attack.call(22)) + 10, "GEAR: repaired, both are back")
	# 减益里写的也算: 只从攻击力里扣(负的也是), "无视的那一部分"不比 0 小; 物理 / 魔法各看各的
	var magic0: int = player.magic_power
	player.apply_debuff({"name": "probe_dull", "time": 30.0, "stats": {"ignore_atk": -15, "ignore_matk": 3}}, slime)
	_check(player.ignore_attack == 0 and player.attack_power == int(scaled_attack.call(22)) - 5 and player.ignore_magic == 13 and player.magic_power == magic0 + 3,
		"GEAR: a debuff's part that ignores defence counts too - taken off the attack itself (10 - 15 leaves 5 off) while the part that ignores defence never goes below 0; the physical and the magic one are read separately")
	player.debuffs.erase("probe_dull")
	player._on_debuffs_changed()
	_check(player.ignore_attack == 10 and player.attack_power == int(scaled_attack.call(22)) + 10 and player.ignore_magic == 10 and player.magic_power == magic0, "GEAR: the debuff gone, the sword's numbers are back")
	player.level = 20
	player.skills.add_sp(1000)
	player.skills.learn("phantom_double", 20)
	player.skills.set_slot(0, "phantom_double")
	player.global_position = _at(main, Vector2(400.0, 416.0))
	player.facing = 1
	await _step(3)
	var cast: bool = player.try_cast(0)
	await _until(func() -> bool: return not player.summons_of("phantom_double").is_empty(), 20)
	var doubles: Array[Summon] = player.summons_of("phantom_double")
	_check(cast and doubles.size() == 1 and doubles[0].ignore_attack == 10 and doubles[0].ignore_magic == 10 and doubles[0].attack_power == player.attack_power and doubles[0].magic_power == player.magic_power,
		"GEAR: a summon copies the part that ignores defence along with the attack it was summoned with")

	# ---- 增幅书: 用在一件装备上
	inv.add(ItemDB.item("amp_book"), 2)
	inv.add(ring)
	var medal := _ref_of(inv, "novice_medal")
	var title_worn: bool = medal != null and inv.equip_from(medal)   # 称号槽开局是空的: 先把开局礼包里的徽章戴上, "称号当目标"才不是一句空话
	var potion := _ref_of(inv, "potion_hp_small")
	var potions0: int = inv.count_of("potion_hp_small")
	var book_ref := _ref_of(inv, "amp_book")
	var target := Inventory.Ref.bag("equipment", -1)
	for ref in inv.equipment_refs(true):
		if inv.stack_at(ref).def == ring:
			target = ref
	var uses: Array = []
	player.item_used.connect(func(def: ItemDef, result: Dictionary) -> void: uses.append([def.id, result]))
	_check(title_worn and potion != null and target.index >= 0 and not player.use_amplify_book(potion, target) and not player.use_amplify_book(book_ref, Inventory.Ref.equip("title"))
		and not player.use_amplify_book(book_ref, Inventory.Ref.bag("equipment", 17)) and uses.is_empty() and inv.count_of("amp_book") == 2
		and inv.count_of("potion_hp_small") == potions0 and inv.stack_at(Inventory.Ref.equip("title")).amplify == "",
		"AMPLIFY BOOK: a tonic as the book, a worn title or an empty slot as the target - nothing happens and no book (or tonic) is spent")
	_check(player.use_amplify_book(book_ref, target) and inv.stack_at(target).amplify == "str" and inv.count_of("amp_book") == 1 and uses == [["amp_book", {"amplify": "str"}]],
		"AMPLIFY BOOK: used on a ring it writes the Strength red letter, spends one book and reports the use")
	await _step(2)
	_check(_floating(main, "Red letter: Strength"), "AMPLIFY BOOK: what it wrote floats over the player's head")
	_check(not player.use_amplify_book(book_ref, target) and inv.count_of("amp_book") == 1 and not player.use_consumable(book_ref) and inv.count_of("amp_book") == 1 and uses.size() == 1,
		"AMPLIFY BOOK: the same attribute again is no effect - the book stays; used like a tonic it does nothing either, it only works on a piece of gear")
	inv.stack_at(target).amplify = ""
	player.input_locked = true
	var refused: bool = not player.use_amplify_book(book_ref, target)
	player.input_locked = false
	_check(refused and inv.stack_at(target).amplify == "" and inv.count_of("amp_book") == 1 and player.use_amplify_book(book_ref, target) and inv.count_of("amp_book") == 0 and uses.size() == 2,
		"AMPLIFY BOOK: while the player's input is locked it cannot be used; unlocked it works and the last book is gone")
	await _drop(main)

	# ---- 人物带着伤害倍率的时候(渴战 150%): 无视防御的那一段跟着整一下一起乘
	_use_class_special({"name": "Will", "max": 100, "color": "#ffffff", "gain": {"hit": 1}, "bloodthirst": {"time": 30, "damage": 150}})
	main = await _spawn_main()
	player = _player(main)
	_pacify(main)
	inv = player.inventory
	var iron := _ref_of(inv, "iron_sword")
	inv.stack_at(iron).plus = 3
	player.gain_special(1000.0)
	_check(inv.equip_from(iron) and player.is_bloodthirsty() and player.ignore_attack == 10 and player.ignore_magic == 10, "GEAR SCALING: setup - a +3 iron sword on a bloodthirsty character (its hits deal 150%)")
	var big := Hitbox.new(player, probe)
	_check(big.damage() == roundi(player.attack_power * 1.5) and big.ignore_damage() == 15, "GEAR SCALING: while the character's hits deal 150% the part of the hit that ignores defence is scaled the same way - 10 becomes 15")
	slime = _spawn_monster(main, "slime", Vector2(672.0, 416.0))
	slime.max_hp = 100000
	slime.hp = 100000
	slime.defense = 2000.0
	slime.magic_defense = 2000.0
	_check(slime.damage_taken(big) == roundi(float(big.damage() - 15) * 200.0 / 2200.0) + 15, "GEAR SCALING: against 2000 defence the rest of the hit is cut to a sixteenth and the 15 stays whole")
	await _drop(main)
	JobDB._reset()
	JobDB.ensure_loaded()
	_check(JobDB.errors.is_empty() and JobDB.special("warrioress").bloodthirst.time == 8.0, "GEAR SCALING: the real class table loads again afterwards")

	# ---- 保护券。掷出来一定成 / 一定败的种子
	var pass_seed := 0
	var fail_seed := 0
	var dice := RandomNumberGenerator.new()
	for k in 2000:
		dice.seed = k + 1
		var roll := dice.randf()
		if roll < 0.01 and pass_seed == 0:
			pass_seed = k + 1
		if roll > 0.999 and fail_seed == 0:
			fail_seed = k + 1
	inv = Inventory.new()
	inv.apply_starter(ItemDB.starter())
	inv.add_gold(20000)
	sword_ref = Inventory.Ref.bag("equipment", 0)
	var blade: ItemStack = inv.stack_at(sword_ref)
	var rng := RandomNumberGenerator.new()
	inv.add(ItemDB.item("forge_ticket"), 2)
	rng.seed = fail_seed
	var r := inv.enhance(sword_ref, rng, true)
	_check(pass_seed != 0 and fail_seed != 0 and int(r["result"]) == Inventory.Forge.OK and int(r["plus"]) == 1 and blade.plus == 1 and not r["ticket"] and inv.count_of("forge_ticket") == 2,
		"TICKET: +1 never fails, so the ticket stays (that step has no 'with a ticket' line at all)")
	blade.plus = 3
	inv.add(ItemDB.item("iron_scrap"), 50)
	rng.seed = fail_seed
	r = inv.enhance(sword_ref, rng, true)
	_check(int(r["result"]) == Inventory.Forge.FAILED and blade.plus == 2 and r["chance"] == 95.0 and not r["ticket"] and inv.count_of("forge_ticket") == 2,
		"TICKET: a failed 4 -> 5 drops one level as ever - that step cannot destroy the piece, so the ticket is neither needed nor used")
	blade.plus = 12
	var gold0: int = inv.gold
	rng.seed = fail_seed
	r = inv.enhance(sword_ref, rng)
	_check(int(r["result"]) == Inventory.Forge.BROKEN and inv.stack_at(sword_ref) == null and inv.count_of("forge_ticket") == 2,
		"TICKET: not asking for the ticket, a failed 12 -> 13 destroys the weapon although two tickets sit in the bag")
	_check(inv.add(sword) == 0 and inv.stack_at(sword_ref) != null, "TICKET: a new sword takes the empty slot")
	blade = inv.stack_at(sword_ref)
	blade.plus = 12
	gold0 = inv.gold
	var scrap0: int = inv.count_of("iron_scrap")
	rng.seed = fail_seed
	r = inv.enhance(sword_ref, rng, true)
	_check(int(r["result"]) == Inventory.Forge.FAILED and int(r["plus"]) == 0 and blade.plus == 0 and r["ticket"] and inv.count_of("forge_ticket") == 1
		and inv.gold == gold0 - int(GearDB.enhance_cost(sword, 12)["gold"]) and inv.count_of("iron_scrap") == scrap0 - int(GearDB.enhance_cost(sword, 12)["materials"]["iron_scrap"]),
		"TICKET: a failed 12 -> 13 with a ticket leaves the weapon at +0 instead of destroying it, uses up one ticket, and still costs the gold and scrap")
	blade.plus = 12
	gold0 = inv.gold
	scrap0 = inv.count_of("iron_scrap")
	rng.seed = pass_seed
	r = inv.enhance(sword_ref, rng, true)
	_check(int(r["result"]) == Inventory.Forge.OK and blade.plus == 13 and int(r["plus"]) == 13 and not r["ticket"] and inv.count_of("forge_ticket") == 1
		and inv.gold == gold0 - int(GearDB.enhance_cost(sword, 12)["gold"]) and inv.count_of("iron_scrap") == scrap0 - int(GearDB.enhance_cost(sword, 12)["materials"]["iron_scrap"]),
		"TICKET: a success at 12 -> 13 costs the gold and the scrap but no ticket - it is used up only by a failure")
	inv.add(sword)
	var spare := Inventory.Ref.bag("equipment", -1)
	for ref in inv.equipment_refs(true):
		if inv.stack_at(ref).def == sword and inv.stack_at(ref).plus == 0:
			spare = ref
	var spare_blade: ItemStack = inv.stack_at(spare)
	spare_blade.plus = 12
	inv.take_items("forge_ticket", 9)
	gold0 = inv.gold
	scrap0 = inv.count_of("iron_scrap")
	rng.seed = fail_seed
	r = inv.enhance(spare, rng, true)
	_check(spare.index >= 0 and int(r["result"]) == Inventory.Forge.NO_TICKET and int(r["plus"]) == 12 and spare_blade.plus == 12 and r["chance"] == 25.0 and inv.gold == gold0 and inv.count_of("iron_scrap") == scrap0,
		"TICKET: asked for a ticket with none in the bag - nothing happens at all (NO_TICKET): no roll, no cost")
	rng.seed = fail_seed
	r = inv.enhance(spare, rng)
	_check(int(r["result"]) == Inventory.Forge.BROKEN and inv.stack_at(spare) == null, "TICKET: the same step without a ticket is the old rule - destroyed")

	# ---- 增幅: 红字(实例上的一个字段)、走增幅的表和花费
	var red := ItemStack.new(sword)
	_check(not red.amplified() and red.amplify_stats().is_empty() and red.to_save() == {"id": "iron_sword", "count": 1}, "AMPLIFY: a fresh piece has no red letter and saves as before")
	red.amplify = "str"
	_check(red.amplified() and red.amplify_stats().is_empty() and red.to_save() == {"id": "iron_sword", "count": 1, "amplify": "str"}, "AMPLIFY: the red letter alone is saved with the piece and gives nothing until it is amplified")
	red.plus = 3
	var back := ItemStack.from_save(red.to_save())
	_check(red.amplify_stats() == {"str": 7} and red.enhance_stats() == {"ignore_atk": 10, "ignore_matk": 10} and back.amplify == "str" and back.plus == 3 and back.amplify_stats() == {"str": 7}
		and red.split(1).amplify == "str" and GearDB.kind_of(red) == amp and GearDB.kind_of(ItemStack.new(sword)) == GearDB.Kind.ENHANCE,
		"AMPLIFY: at +3 the red letter adds Strength 7 on top of what reinforcing gives; the save round trip and a split copy carry it; an amplified piece goes by the amplify table")
	var changes := [0]
	inv.changed.connect(func() -> void: changes[0] += 1)
	var ring_ref := Inventory.Ref.bag("equipment", 2)
	changes[0] = 0
	_check(not inv.give_amplify(Inventory.Ref.equip("title"), "str") and not inv.give_amplify(Inventory.Ref.bag("consumable", 0), "str") and not inv.give_amplify(Inventory.Ref.bag("equipment", 17), "str")
		and not inv.give_amplify(ring_ref, "luck") and changes[0] == 0, "AMPLIFY: a title, a consumable, an empty slot and an attribute that does not exist take no red letter - nothing changes")
	_check(inv.give_amplify(ring_ref, "str") and inv.stack_at(ring_ref).amplify == "str" and changes[0] == 1 and not inv.give_amplify(ring_ref, "str") and changes[0] == 1
		and inv.give_amplify(ring_ref, "int") and inv.stack_at(ring_ref).amplify == "int" and changes[0] == 2,
		"AMPLIFY: the red letter goes on (one changed); the same attribute again changes nothing; another attribute replaces it")
	inv.stack_at(ring_ref).plus = 3
	var t0: Dictionary = inv.stat_totals()
	var worn_ring := Inventory.Ref.equip("ring")
	_check(inv.equip_from(ring_ref) and inv.stack_at(worn_ring).amplify == "int" and int(inv.stat_totals().get("int", 0)) - int(t0.get("int", 0)) == 7
		and int(inv.stat_totals().get("ignore_atk", 0)) == int(t0.get("ignore_atk", 0)) and float(inv.stat_totals().get("mdef", 0.0)) - float(t0.get("mdef", 0.0)) == 12.0,
		"AMPLIFY: worn, an amplified +3 ring adds its red letter's Intelligence 7 to the character's stats on top of its reinforcement's 12 magic defence")
	var rp: ItemStack = inv.stack_at(worn_ring)
	rp.plus = 7
	gold0 = inv.gold
	rng.seed = fail_seed
	r = inv.enhance(worn_ring, rng)
	_check(int(r["result"]) == Inventory.Forge.NO_MATERIAL and rp.plus == 7 and inv.gold == gold0 and r["chance"] == 60.0,
		"AMPLIFY: amplifying a +7 ring to +8 needs a Soul Essence - without one nothing happens (NO_MATERIAL); the chance is the amplify table's 60%")
	inv.add(essence, 3)
	gold0 = inv.gold
	rng.seed = fail_seed
	r = inv.enhance(worn_ring, rng)
	_check(int(r["result"]) == Inventory.Forge.FAILED and int(r["plus"]) == 0 and rp.plus == 0 and not r["ticket"] and inv.count_of("soul_essence") == 1
		and inv.gold == gold0 - int(GearDB.enhance_cost(ring, 7, amp)["gold"]),
		"AMPLIFY: a failed amplify 7 -> 8 takes the ring back to +0 (reinforcing would only drop it one level) and costs the amplify price and its two essences")
	rp.plus = 10
	inv.add(ItemDB.item("forge_ticket"), 1)
	gold0 = inv.gold
	rng.seed = fail_seed
	r = inv.enhance(worn_ring, rng, true)
	_check(int(r["result"]) == Inventory.Forge.NO_TICKET and rp.plus == 10 and inv.gold == gold0,
		"AMPLIFY: a reinforce ticket does not protect an amplified piece - asked for a ticket with no amplify ticket in the bag, nothing happens (NO_TICKET)")
	inv.add(ItemDB.item("amp_ticket"), 1)
	inv.add(essence, 5)
	gold0 = inv.gold
	rng.seed = fail_seed
	r = inv.enhance(worn_ring, rng, true)
	_check(int(r["result"]) == Inventory.Forge.FAILED and int(r["plus"]) == 0 and r["ticket"] and rp.plus == 0 and inv.count_of("amp_ticket") == 0 and inv.count_of("forge_ticket") == 1
		and inv.gold == gold0 - int(GearDB.enhance_cost(ring, 10, amp)["gold"]),
		"AMPLIFY: with an amplify ticket a failed 10 -> 11 leaves the ring at +0, uses up that ticket and costs the amplify price - the reinforce ticket is untouched")
	inv.add(ring)
	var bare := Inventory.Ref.bag("equipment", -1)
	for ref in inv.equipment_refs(true):
		if inv.stack_at(ref).def == ring and inv.stack_at(ref).amplify == "":
			bare = ref
	# 两张表只有 +3 -> +4 这一步的成功率不一样(强化 95 / 增幅 100): 拿它分得出走的是哪一张
	inv.stack_at(bare).plus = 3
	inv.add(ItemDB.item("iron_scrap"), 10)
	rng.seed = fail_seed
	r = inv.enhance(bare, rng)
	_check(int(r["result"]) == Inventory.Forge.FAILED and inv.stack_at(bare).plus == 2 and r["chance"] == 95.0,
		"AMPLIFY: the same ring without a red letter is reinforced by the reinforce table - 3 -> 4 is the reinforce table's 95% and a failure only drops it to +2")
	rp.plus = 3
	inv.take_items("soul_essence", 99)
	gold0 = inv.gold
	rng.seed = fail_seed
	r = inv.enhance(worn_ring, rng)
	_check(int(r["result"]) == Inventory.Forge.NO_MATERIAL and rp.plus == 3 and inv.gold == gold0 and r["chance"] == 100.0,
		"AMPLIFY: the same step on the amplified ring goes by the amplify table - 100% there, and it needs an essence, so without one nothing happens")
	# 卖掉的增幅装备: 回购列表里带着红字和等级, 买回来还在
	inv.add_stack(red)
	var sold := Inventory.Ref.bag("equipment", -1)
	for ref in inv.equipment_refs(true):
		if inv.stack_at(ref).amplify == "str":
			sold = ref
	_check(sold.index >= 0 and inv.sell("forge", sold) == Inventory.Trade.OK and str(inv.buyback_of("forge")[0].get("amplify", "")) == "str" and int(inv.buyback_of("forge")[0].get("plus", 0)) == 3
		and inv.buy_back("forge", 0) == Inventory.Trade.OK, "AMPLIFY: selling an amplified piece keeps its red letter and level in the buy-back list, and it can be bought back")
	var rebought := Inventory.Ref.bag("equipment", -1)
	for ref in inv.equipment_refs(true):
		if inv.stack_at(ref).amplify == "str":
			rebought = ref
	_check(rebought.index >= 0 and inv.stack_at(rebought).plus == 3 and inv.stack_at(rebought).amplify_stats() == {"str": 7}, "AMPLIFY: bought back, it is the same +3 piece with its Strength red letter")

	# ---- 存档: 红字跟着这一件; 写坏的丢掉、报出来; 增幅的装备上限看增幅那张表
	var full := _sample_save()
	var kept_inv := Inventory.new()
	kept_inv.apply_starter(ItemDB.starter())
	kept_inv.stack_at(Inventory.Ref.bag("equipment", 0)).amplify = "vit"
	kept_inv.stack_at(Inventory.Ref.bag("equipment", 0)).plus = 3
	(kept_inv.equipped["weapon"] as ItemStack).amplify = "str"
	(kept_inv.equipped["weapon"] as ItemStack).plus = 13
	full["player"]["inventory"] = kept_inv.to_save()
	var fixed: Dictionary = SaveDB.sanitize(full)["player"]["inventory"]
	var again := Inventory.new()
	again.apply_save(fixed)
	_check(SaveDB.errors.is_empty() and again.to_save() == kept_inv.to_save() and again.stack_at(Inventory.Ref.bag("equipment", 0)).amplify == "vit"
		and again.stack_at(Inventory.Ref.bag("equipment", 0)).plus == 3 and (again.equipped["weapon"] as ItemStack).amplify == "str" and (again.equipped["weapon"] as ItemStack).plus == 13,
		"GEAR SAVE: a red letter and its level go through the save and come back on the same pieces  %s" % str(SaveDB.errors))
	var bad := _sample_save()
	var bi: Dictionary = bad["player"]["inventory"]
	(bi["bag"]["equipment"] as Array)[0] = {"id": "iron_sword", "count": 1, "plus": 3, "amplify": "luck"}
	(bi["bag"]["equipment"] as Array)[1] = {"id": "iron_sword", "count": 1, "plus": 13, "amplify": "int"}
	(bi["equipped"] as Dictionary)["title"] = {"id": "novice_medal", "count": 1, "amplify": "str"}
	(bi["equipped"] as Dictionary)["ring"] = {"id": "copper_ring", "count": 1, "plus": 12, "amplify": "str"}
	bi["buyback"] = {"forge": [{"id": "iron_sword", "count": 1, "plus": 5, "amplify": "spi", "total": 30}]}
	var out: Dictionary = SaveDB.sanitize(bad)["player"]["inventory"]
	_check(SaveDB.errors.size() == 3 and _reports(SaveDB.errors, "iron_sword 的红字('luck')不是四维的一种") and _reports(SaveDB.errors, "novice_medal 的红字('str')不是四维的一种")
		and _reports(SaveDB.errors, "copper_ring 的强化等级(12)比 11 大, 夹到 11"),
		"GEAR SAVE: a red letter that is not one of the four and one on a title are dropped with a report each, and a level above the top is pulled back  %s" % str(SaveDB.errors))
	_check((out["bag"]["equipment"] as Array)[0] == {"id": "iron_sword", "count": 1, "plus": 3} and (out["bag"]["equipment"] as Array)[1] == {"id": "iron_sword", "count": 1, "plus": 13, "amplify": "int"}
		and (out["equipped"] as Dictionary)["title"] == {"id": "novice_medal", "count": 1} and (out["equipped"] as Dictionary)["ring"] == {"id": "copper_ring", "count": 1, "plus": 11, "amplify": "str"}
		and (out["buyback"] as Dictionary)["forge"] == [{"id": "iron_sword", "count": 1, "plus": 5, "amplify": "spi", "total": 30}],
		"GEAR SAVE: the bad letters are dropped, the level is pulled back to the amplify table's top, and what was good (the +3, the int letter, the buy-back entry's spi letter) stays")

# ---------------------------------------------------------------- 强化的进阶(任务 84): 界面
## 提示框(强化加的是无视防御的攻击 / Amplify / 红字 / 增幅书)、增幅书选装备(红框 + 两行提示; 左键点一件 / Esc / 右键 / 关窗口取消)、
## 铁匠铺强化页的保护券开关(提示框里用不用券、确认框、用券失败的那一句、没有券)、增幅的那一行和它的确认框、中文
func _test_forge_ui() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var inv := player.inventory
	var items: CanvasLayer = main.get_node("ItemUI")
	var tooltip: PanelContainer = items._tooltip
	var texts := func(box: Control) -> PackedStringArray:
		var out := PackedStringArray()
		for l in box.get_children():
			out.append((l as Label).text)
		return out
	var at := func(ref: Inventory.Ref) -> Vector2:
		return items.slot_view(ref).get_global_rect().get_center()
	# 正在选装备的是不是这一格(Ref 是对象, 按格子比; lambda 捕获的是创建那一刻的值, 所以把格子传进去)
	var picking := func(ref: Inventory.Ref) -> bool:
		var now: Inventory.Ref = items.targeting()
		return now != null and ref != null and now.key() == ref.key()

	await _mouse_move(OUTSIDE)
	await _press("toggle_inventory")
	# ---- 提示框: 强化加的是无视防御的攻击
	var sword := Inventory.Ref.bag("equipment", 0)
	var s: ItemStack = inv.stack_at(sword)
	s.plus = 3
	inv.changed.emit()
	await _mouse_move(at.call(sword))
	_check(tooltip.visible and items._tt_name.text == "+3 Iron Sword" and items._tt_enhance.text == "Reinforce +3: Physical Attack (Ignore Defense) +10 · Magic Attack (Ignore Defense) +10"
		and items._tt_enhance.get_theme_color("font_color") == UiKit.KEY, "FORGE UI: a reinforced weapon's tooltip lists the attack that ignores defence, in the reinforce colour")

	# ---- 增幅书: 提示框、选装备
	inv.add(ItemDB.item("amp_book"), 2)
	var medal_worn: bool = inv.equip_from(_ref_of(inv, "novice_medal"))   # 称号槽开局是空的: 先把开局礼包里的徽章戴上, "称号不描红框"才不是一句空话
	var book := _ref_of(inv, "amp_book")
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	await _mouse_move(at.call(book))
	_check(tooltip.visible and items._tt_name.text == "Amplify Book" and items._tt_effect.text == "Use: Red letter: Strength" and items._tt_hint.text == "Right-click it then click a piece of gear  ·  drag out of the window to drop",
		"FORGE UI: the amplify book's tooltip says what it writes and that a piece of gear has to be picked - not 'press a key to use'")
	_check(medal_worn and items.targeting() == null and not items.slot_view(Inventory.Ref.equip("weapon")).targetable and not items.slot_view(Inventory.Ref.equip("title")).targetable
		and items._hints[0].text == "Right-click: equip / use" and items._hints[1].text == "Shift + click: quick move", "FORGE UI: nothing is being picked: no red frame on the worn gear (the medal in the title slot included), the usual two hint lines")
	var room0: Rect2 = items.slot_view(Inventory.Ref.equip("weapon")).get_global_rect()
	await _mouse_click(at.call(book), MOUSE_BUTTON_RIGHT)
	await _step(1)
	var room: Rect2 = items.slot_view(Inventory.Ref.equip("weapon")).get_global_rect()
	_check(room == room0 and bool(picking.call(book)) and not tooltip.visible and items.slot_view(Inventory.Ref.equip("weapon")).targetable and not items.slot_view(Inventory.Ref.equip("title")).targetable
		and not items.slot_view(book).targetable and items._hints[0].text == "Click gear: Strength" and items._hints[1].text == "Esc / right-click: cancel" and inv.count_of("amp_book") == 2 and items.hand() == null,
		"FORGE UI: right-clicking the book starts picking - worn gear that can take the letter gets a red frame (the title and the book do not), the two hint lines say how to pick and how to cancel; no book is spent yet")
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _step(1)
	var framed: bool = bool(picking.call(book)) and items.slot_view(sword).targetable
	s.amplify = "str"
	inv.changed.emit()
	_check(framed and not items.slot_view(sword).targetable, "FORGE UI: the picking survives changing page - a piece that already carries the same red letter gets no frame")
	await _mouse_click(at.call(sword))
	_check(items.targeting() == null and inv.count_of("amp_book") == 2 and items.hand() == null and items._hints[0].text == "Right-click: equip / use",
		"FORGE UI: clicking a piece that cannot take it ends the picking - nothing goes into the hand, no book is spent")
	s.amplify = ""
	inv.changed.emit()
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	await _mouse_click(at.call(book), MOUSE_BUTTON_RIGHT)
	await _press("ui_cancel")
	_check(items.targeting() == null and items.is_open() and inv.count_of("amp_book") == 2, "FORGE UI: Esc ends the picking and leaves the window open")
	await _mouse_click(at.call(book), MOUSE_BUTTON_RIGHT)
	await _step(1)
	await _mouse_move(OUTSIDE)
	var takes_mouse: bool = bool(picking.call(book)) and items._backdrop.mouse_filter == Control.MOUSE_FILTER_STOP
	await _mouse_down(OUTSIDE)
	_check(takes_mouse, "FORGE UI: while picking, the full-screen layer takes the mouse (a click outside every window reaches it)")
	await _mouse_up(OUTSIDE)
	_check(items.targeting() == null and items.is_open() and inv.count_of("amp_book") == 2 and items._hints[0].text == "Right-click: equip / use",
		"FORGE UI: a click outside every window ends the picking; the window stays open, no book is spent")
	await _mouse_click(at.call(book), MOUSE_BUTTON_RIGHT)
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _mouse_click(at.call(sword), MOUSE_BUTTON_RIGHT)
	var still_worn: bool = inv.stack_at(Inventory.Ref.equip("weapon")).def.id == "training_sword"
	_check(items.targeting() == null and inv.count_of("amp_book") == 2 and still_worn and s.plus == 3, "FORGE UI: a right-click ends it too - and does not equip what was under the mouse")
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	await _mouse_click(at.call(book), MOUSE_BUTTON_RIGHT)
	await _press("toggle_inventory")
	var closed: bool = items.targeting() == null and not items.is_open()
	await _press("toggle_inventory")
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	await _mouse_click(at.call(book), MOUSE_BUTTON_RIGHT)
	inv.take_items("amp_book", 9)
	_check(closed and items.targeting() == null and items._hints[0].text == "Right-click: equip / use", "FORGE UI: closing the window ends the picking; so does the book leaving its slot")
	inv.add(ItemDB.item("amp_book"), 2)
	book = _ref_of(inv, "amp_book")
	await _mouse_click(at.call(book), MOUSE_BUTTON_RIGHT)
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	await _mouse_click(at.call(sword))
	_check(items.targeting() == null and s.amplify == "str" and inv.count_of("amp_book") == 1 and items.hand() == null and not items.slot_view(sword).targetable
		and items._hints[0].text == "Right-click: equip / use" and items.slot_view(sword).plus_text() == "+3",
		"FORGE UI: left-clicking a framed piece uses the book on it: the red letter is written, one book is gone, the picking ends")
	await _mouse_move(at.call(sword))
	_check(tooltip.visible and items._tt_enhance.text == "Amplify +3: Physical Attack (Ignore Defense) +10 · Magic Attack (Ignore Defense) +10 · Strength +7" and items._tt_enhance.get_theme_color("font_color") == ItemSlot.RED_LETTER,
		"FORGE UI: an amplified piece's tooltip says Amplify +3 with what reinforcing gives and the red letter's attribute, in red")
	inv.add(ItemDB.item("copper_ring"))
	var fresh := Inventory.Ref.bag("equipment", -1)
	for ref in inv.equipment_refs(true):
		if inv.stack_at(ref).def.id == "copper_ring" and inv.stack_at(ref).plus == 0:
			fresh = ref
	inv.stack_at(fresh).amplify = "int"
	inv.changed.emit()
	await _mouse_move(at.call(fresh))
	_check(tooltip.visible and items._tt_enhance.text == "Red letter: Intelligence" and items.slot_view(fresh).plus_text() == "",
		"FORGE UI: a piece that has its red letter but no level yet says only which attribute the letter is; no level in its corner")

	# ---- 铁匠铺: 保护券。掷出来一定成 / 一定败的种子(界面用的是全局的随机数)
	await _mouse_move(OUTSIDE)
	await _press("toggle_inventory")
	var shop_ui: ShopUI = main.get_node("ShopUI")
	var town := game.place as PlaceMap
	var west := town.place_at(Vector2i(-1, 0))
	town.jump_to(west.cell)
	await _step(2)
	var smith := _npc_of(west, "Blacksmith")
	player.global_position = smith.global_position + Vector2(70.0, 50.0)
	await _step(2)
	game.open_shop("forge")
	await _step(2)
	var row_at := func(index: int) -> Vector2:
		shop_ui._scroll.scroll_vertical = maxi(0, index * 33 - 66)
		await get_tree().process_frame
		return shop_ui.row(index).get_global_rect().get_center()
	var hover_row := func(index: int) -> void:
		await _mouse_move(OUTSIDE)
		await _mouse_move(await row_at.call(index))
	var click_row := func(index: int) -> void:
		await _mouse_move(OUTSIDE)
		await _mouse_click(await row_at.call(index))
		await _step(1)
	var row_of := func(id: String) -> int:
		for i in shop_ui.row_count():
			if shop_ui.row(i).def.id == id:
				return i
		return -1
	var pass_seed := 0
	var fail_seed := 0
	for k in range(1, 20000):
		seed(k)
		var roll := randf()
		if roll > 0.999 and fail_seed == 0:
			fail_seed = k
		if roll < 0.001 and pass_seed == 0:
			pass_seed = k
		if pass_seed != 0 and fail_seed != 0:
			break
	await _mouse_click(shop_ui.tab_button(4).get_global_rect().get_center())
	await _step(1)
	var tb: Button = shop_ui.ticket_button()
	_check(shop_ui.tab() == ShopUI.Tab.ENHANCE and tb.is_visible_in_tree() and tb.disabled and tb.text == "Protection tickets: ON",
		"FORGE UI: the Reinforce page has the Protection tickets switch by the title - ON, greyed out while no ticket is in the bag")
	await _mouse_click(shop_ui.tab_button(3).get_global_rect().get_center())
	await _step(1)
	var off_page: bool = not tb.is_visible_in_tree()
	await _mouse_click(shop_ui.tab_button(4).get_global_rect().get_center())
	await _step(1)
	var w: ItemStack = inv.stack_at(Inventory.Ref.equip("weapon"))
	w.plus = 12
	inv.add(ItemDB.item("iron_scrap"), 9)
	inv.add_gold(5000)
	inv.changed.emit()
	var wi: int = row_of.call("training_sword")
	await hover_row.call(wi)
	_check(off_page and pass_seed != 0 and fail_seed != 0 and texts.call(items._tt_extra) == PackedStringArray(["Success rate  25%", "On failure: the item is destroyed", "Protection ticket  ·  none in the bag"]),
		"FORGE UI: other pages do not show the switch; back on Reinforce, a +12 weapon with no ticket in the bag reads as before, plus 'none in the bag'")
	inv.add(ItemDB.item("forge_ticket"), 2)
	inv.changed.emit()
	await hover_row.call(wi)
	_check(not tb.disabled and tb.text == "Protection tickets: ON" and texts.call(items._tt_extra) == PackedStringArray(["Success rate  25%", "On failure: back to +0", "Protection ticket  ·  used only if it fails  ·  2 in the bag"]),
		"FORGE UI: with two tickets and the switch on, the step is 'back to +0' and the tooltip says a ticket is used only if it fails, and how many are in the bag")
	await _mouse_click(tb.get_global_rect().get_center())
	await _step(1)
	await hover_row.call(wi)
	_check(tb.text == "Protection tickets: OFF" and texts.call(items._tt_extra) == PackedStringArray(["Success rate  25%", "On failure: the item is destroyed", "Protection ticket  ·  not used  ·  2 in the bag"]),
		"FORGE UI: switching it off: the step destroys again and the tooltip says the tickets are not used")
	await click_row.call(wi)
	var asked_plain: bool = shop_ui.confirm_open() and shop_ui.confirm_title_text() == "Reinforce this item?" and shop_ui.confirm_hint_text() == "Success rate 25%. If it fails, the item is destroyed."
	await _mouse_click(shop_ui.confirm_cancel().get_global_rect().get_center())
	var cancelled: bool = not shop_ui.confirm_open()
	await _mouse_click(tb.get_global_rect().get_center())
	await _step(1)
	await click_row.call(wi)
	_check(asked_plain and cancelled and shop_ui.confirm_open() and shop_ui.confirm_title_text() == "Reinforce this item?" and shop_ui.confirm_name_text() == "+12 Training Sword"
		and shop_ui.confirm_hint_text() == "Success rate 25%. If it fails, the item drops to +0 and a protection ticket is used up." and shop_ui.confirm_yes().text == "Reinforce" and w.plus == 12,
		"FORGE UI: off, the confirmation is the old one; on, it says a failure takes the piece to +0 and uses up a ticket")
	var gold0: int = inv.gold
	seed(fail_seed)
	shop_ui._confirm_go()
	_check(not shop_ui.confirm_open() and w.plus == 0 and inv.count_of("forge_ticket") == 1 and inv.gold == gold0 - 170
		and shop_ui.status_text() == "Reinforce failed  +0  ·  protection ticket used", "FORGE UI: confirming a failing roll with a ticket: the weapon is back at +0, one ticket gone, the gold is paid and the status line says so")
	w.plus = 12
	inv.changed.emit()
	await click_row.call(wi)
	inv.take_items("forge_ticket", 9)
	gold0 = inv.gold
	seed(fail_seed)
	shop_ui._confirm_go()
	_check(w.plus == 12 and inv.gold == gold0 and shop_ui.status_text() == "No protection ticket",
		"FORGE UI: the ticket gone while the confirmation was open (used elsewhere): nothing is reinforced or paid and the status line says there is no protection ticket")
	w.plus = 0
	inv.changed.emit()

	# ---- 增幅的装备在强化页上
	var ai: int = row_of.call("iron_sword")
	await hover_row.call(ai)
	_check(ai >= 0 and shop_ui.row(ai).name_text() == "+3 Iron Sword" and shop_ui.row(ai).note_text() == "→ +4  ·  Amplify" and shop_ui.row(ai).right_text() == "100%  ·  192 G + 2 Soul Essence"
		and shop_ui.row(ai).too_dear and texts.call(items._tt_extra) == PackedStringArray(["Amplify  ·  Strength +7  →  +9", "Success rate  100%"])
		and items._tt_enhance.text == "Amplify +3: Physical Attack (Ignore Defense) +10 · Magic Attack (Ignore Defense) +10 · Strength +7"
		and items._tt_price.text == "Cost  192 G + 2 Soul Essence",
		"FORGE UI: an amplified piece on the Reinforce page is marked Amplify and priced by the amplify table - Soul Essences it does not have yet, so the line counts as too dear; its tooltip shows the red letter now and after, the Amplify line in red, and its price line is the amplify price")
	seed(pass_seed)
	shop_ui._reinforce_now(sword, false)
	_check(s.plus == 3 and shop_ui.status_text() == "Not enough Soul Essence",
		"FORGE UI: trying it without the essences it needs: nothing is done, and the status line names the missing material of the amplify table")
	inv.add(ItemDB.item("soul_essence"), 9)
	inv.changed.emit()
	var affordable: bool = not shop_ui.row(ai).too_dear
	gold0 = inv.gold
	seed(pass_seed)
	shop_ui._reinforce_now(sword, false)
	_check(affordable and s.plus == 4 and shop_ui.status_text() == "Amplified  +4" and inv.count_of("soul_essence") == 7 and inv.gold == gold0 - 192,
		"FORGE UI: with the essences in the bag the line is affordable; reinforcing it amplifies - two essences and 192 G gone, the status line says Amplified")
	s.plus = 10
	inv.add(ItemDB.item("amp_ticket"), 1)
	inv.changed.emit()
	await hover_row.call(ai)
	_check(shop_ui.row(ai).note_text() == "→ +11  ·  Amplify" and shop_ui.row(ai).right_text() == "40%  ·  360 G + 2 Soul Essence"
		and texts.call(items._tt_extra) == PackedStringArray(["Amplify  ·  Strength +29  →  +33", "Success rate  40%", "On failure: back to +0", "Protection ticket  ·  used only if it fails  ·  1 in the bag"])
		and inv.count_of("forge_ticket") == 0 and not tb.disabled,
		"FORGE UI: an amplified piece at +10 is at the step that can destroy it - the tooltip shows the red letter now and next, the chance, what a failure does with the ticket, and how many amplify tickets are in the bag; with only an amplify ticket in the bag the switch stays lit")
	await click_row.call(ai)
	_check(shop_ui.confirm_open() and shop_ui.confirm_title_text() == "Amplify this item?" and shop_ui.confirm_name_text() == "+10 Iron Sword" and shop_ui.confirm_yes().text == "Amplify"
		and shop_ui.confirm_hint_text() == "Success rate 40%. If it fails, the item drops to +0 and a protection ticket is used up.",
		"FORGE UI: the step that can destroy an amplified piece asks 'Amplify this item?' - and says a failure takes it to +0 and uses up a ticket")
	seed(fail_seed)
	shop_ui._confirm_go()
	_check(not shop_ui.confirm_open() and s.plus == 0 and inv.count_of("amp_ticket") == 0 and shop_ui.status_text() == "Amplify failed  +0  ·  protection ticket used",
		"FORGE UI: confirming a failing roll with an amplify ticket: back to +0, the ticket is gone, the status line says so")
	s.plus = 10
	inv.add(ItemDB.item("forge_ticket"), 1)
	inv.changed.emit()
	await hover_row.call(ai)
	var no_amplify_ticket: bool = texts.call(items._tt_extra) == PackedStringArray(["Amplify  ·  Strength +29  →  +33", "Success rate  40%", "On failure: the item is destroyed", "Protection ticket  ·  none in the bag"])
	seed(fail_seed)
	shop_ui._reinforce_now(sword, true)
	var refused: bool = s.plus == 10 and shop_ui.status_text() == "No protection ticket"
	seed(fail_seed)
	shop_ui._reinforce_now(sword, false)
	_check(no_amplify_ticket and refused and inv.stack_at(sword) == null and shop_ui.status_text() == "Amplify failed  ·  the item was destroyed",
		"FORGE UI: a reinforce ticket in the bag does not protect an amplified piece - 'none in the bag'; asked for a ticket anyway nothing happens; without one a failing amplify destroys the piece")

	# ---- 中文
	inv.add(ItemDB.item("iron_sword"))
	var zh_piece := Inventory.Ref.bag("equipment", -1)
	for ref in inv.equipment_refs(true):
		if inv.stack_at(ref).def.id == "iron_sword":
			zh_piece = ref
	inv.stack_at(zh_piece).plus = 3
	inv.stack_at(zh_piece).amplify = "str"
	inv.changed.emit()
	await _press("switch_language")
	await _press("toggle_inventory")
	await _mouse_move(at.call(zh_piece))
	var zh_tip: bool = I18n.current() == "zh_CN" and items._tt_enhance.text == "增幅 +3: 无视防御的物理攻击力 +10 · 无视防御的魔法攻击力 +10 · 力量 +7"
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	await _mouse_move(at.call(book))
	var zh_book: bool = items._tt_effect.text.ends_with("红字: 力量") and items._tt_hint.text.begins_with("右键一下再左键点一件装备")
	await _mouse_click(at.call(book), MOUSE_BUTTON_RIGHT)
	var zh_hints: bool = items._hints[0].text == "左键点装备: 力量" and items._hints[1].text == "Esc / 右键: 取消"
	await _mouse_click(at.call(book), MOUSE_BUTTON_RIGHT)
	await _press("toggle_inventory")
	_check(zh_tip and zh_book and zh_hints and tb.is_visible_in_tree() and tb.text == "保护券: 开",
		"FORGE UI (Chinese): the Amplify line, the book's tooltip, the two picking hints and the switch by the title")
	await _press("switch_language")
	_check(I18n.current() == "en", "FORGE UI (Chinese): back to English")
	await _drop(main)

	# ---- 截图脚本要能编译(同任务 80 ~ 83)
	var capture_broken: String = _capture_compiles()
	_check(capture_broken == "", "CAPTURE SCRIPT: tests/capture.gd, capture_base.gd and every file under tests/shots/ compile - the screenshot suite needs them (a merge that breaks one is caught here, not at the next capture)")

# ---------------------------------------------------------------- 装备的随机词条(任务 85): 配置
## gear.json 的 affix(每一档稀有度带几条 / 词条池 / 同一种属性出不重复 / 变换的花费和能锁几条)怎么读、写坏了怎么报; 商店的 reroll 服务;
## ItemStack 和存档里的词条(SaveDB 的版本 6)、坏了的怎么整理。真表里的数值都是测试数据
func _test_affix_config() -> void:
	GearDB.ensure_loaded()
	ItemDB.ensure_loaded()
	ShopDB.ensure_loaded()
	var blade := ItemDB.item("ember_blade")
	var ring := ItemDB.item("falcon_ring")
	var boots := ItemDB.item("swift_boots")
	var sword := ItemDB.item("iron_sword")
	var earring := ItemDB.item("silver_earring")
	var potion := ItemDB.item("potion_hp_small")
	var forge := ShopDB.shop("forge")
	_check(GearDB.errors.is_empty() and ItemDB.errors.is_empty() and ShopDB.errors.is_empty() and GearDB.SERVICES == ["repair", "enhance", "disassemble", "reroll", "imprint"] and forge.offers("reroll"),
		"AFFIX CONFIG: gear.json, items.json and shops.json load without errors; reroll is the fourth shop service and the forge offers it  %s %s %s" % [str(GearDB.errors), str(ItemDB.errors), str(ShopDB.errors)])
	_check(GearDB.affix_count("rare") == 1 and GearDB.affix_count("unique") == 2 and GearDB.affix_count("epic") == 2 and GearDB.affix_count("legendary") == 4 and GearDB.affix_count("common") == 0 and GearDB.affix_count("nope") == 0
		and GearDB.affix_lines(blade) == 2 and GearDB.affix_lines(earring) == 4 and GearDB.affix_lines(ring) == 3 and GearDB.affix_lines(ItemDB.item("moonlit_sabre")) == 5
		and GearDB.affix_lines(sword) == 5 and GearDB.affix_lines(potion) == 0 and GearDB.affix_lines(null) == 0,
		"AFFIX CONFIG: baseline counts apply to excluded gear while variable caps reflect the actual maximum number of lines")
	var ids := func(def: ItemDef) -> PackedStringArray:
		var out := PackedStringArray()
		for e in GearDB.affix_pool_for(def):
			out.append(str(e["id"]))
		return out

	_check(GearDB._affix_pool.size() == 64 and GearDB.affix_entry("vigor") == {"id": "vigor", "stat": "hp", "min": 10, "max": 30, "per_level": 4, "weight": 10.0, "slots": [], "rarities": []}
		and GearDB.affix_entry("gale")["slots"] == ["shoes", "belt", "title"] and GearDB.affix_entry("gale")["per_level"] == 0 and GearDB.affix_entry("ember")["slots"] == ["weapon", "necklace", "ring", "magic_stone"]
		and GearDB.affix_entry("haste")["rarities"] == ["epic", "legendary"] and GearDB.affix_entry("haste")["weight"] == 5.0 and GearDB.affix_entry("nope").is_empty(),
		"AFFIX CONFIG: the pool reads in order - an entry is its stat, its range, what each level adds, its weight and the slots / rarities it is limited to (nothing written = anywhere); what is not there is an empty entry")
	_check(ids.call(blade) == PackedStringArray(["might", "haste"]) and "gale" in ids.call(boots) and "ember" in ids.call(ring)
		and "windsteel" in ids.call(sword) and "haste" not in ids.call(sword) and "gale" not in ids.call(sword) and GearDB.affix_pool_for(potion).is_empty() and GearDB.affix_pool_for(null).is_empty(),
		"AFFIX CONFIG: epic supporting stats are fixed, the fast uncommon attack speed roll is slot specific")
	_check(GearDB.affix_range(GearDB.affix_entry("vigor"), 1) == Vector2i(10, 30) and GearDB.affix_range(GearDB.affix_entry("vigor"), 6) == Vector2i(30, 50) and GearDB.affix_range(GearDB.affix_entry("vigor"), 0) == Vector2i(10, 30)
		and GearDB.affix_range(GearDB.affix_entry("hawk_eye"), 26) == Vector2i(1, 3) and GearDB.affix_range(GearDB.affix_entry("ember"), 11) == Vector2i(13, 19),
		"AFFIX CONFIG: the range is min ~ max plus what each level adds on both ends - HP 10 ~ 30 at Lv.1, 30 ~ 50 at Lv.6, fire 3 ~ 9 growing to 13 ~ 19 at Lv.11; an entry without per_level stays put")
	_check(GearDB.affix_reroll_cost(blade) == {"gold": 120, "materials": {"element_shard": 3}} and GearDB.affix_reroll_cost(ring) == {"gold": 60, "materials": {"element_shard": 2}}
		and GearDB.affix_reroll_cost(ItemDB.item("knight_blade")) == {"gold": 173, "materials": {"element_shard": 2}} and GearDB.affix_reroll_cost(ItemDB.item("moonlit_sabre")) == {"gold": 200, "materials": {"element_shard": 5}}
		and GearDB.affix_reroll_cost(sword) == {"gold": 48, "materials": {"element_shard": 2}} and GearDB.affix_reroll_cost(potion) == {"gold": 0, "materials": {}} and GearDB.affix_reroll_cost(null) == {"gold": 0, "materials": {}},
		"AFFIX CONFIG: rerolling costs ceil((40 + 15 x (level - 1)) x the rarity's scale) gold and as many Elemental Shards - the Lv.1 epic 120 G + 3, the Lv.1 rare 60 G + 2, the Lv.6 rare 173 G + 2, the legendary 200 G + 5; a low level uncommon 48 G and two shards")
	_check(ItemDB.item("element_shard").type == ItemDef.Type.MATERIAL and GearDB.affix_line_text({"id": "vigor", "value": 12}) == "HP MAX +12" and GearDB.affix_line_text({"id": "hawk_eye", "value": 2}) == "Physical Critical Rate +2%"
		and GearDB.affix_line_text({"id": "ember", "value": 3}) == "Fire Strengthening +3" and GearDB.affix_line_text({"id": "gale", "value": 1}) == "Move Speed +1%" and GearDB.affix_line_text({"id": "nope", "value": 3}) == "" and GearDB.affix_line_text({}) == "",
		"AFFIX CONFIG: the reroll material is a material; a line reads as its stat and value in the stat's own format; an unknown line is blank")

	# ---- ItemStack: 词条是这一件自己的数据
	var piece := ItemStack.new(ring)
	piece.affixes = [{"id": "vigor", "value": 12, "locked": false}, {"id": "might", "value": 3, "locked": true}]
	var saved: Dictionary = piece.to_save()
	var back := ItemStack.from_save(JSON.parse_string(JSON.stringify(saved)))
	_check(saved == {"id": "falcon_ring", "count": 1, "affixes": [{"id": "vigor", "value": 12}, {"id": "might", "value": 3, "locked": true}]} and back.to_save() == saved and back.locked_affixes() == 1 and back.affix_stats() == {"hp": 12.0, "str": 3.0}
		and piece.affix_stats() == {"hp": 12.0, "str": 3.0} and ItemStack.new(ring).to_save() == {"id": "falcon_ring", "count": 1} and ItemStack.new(ring).affix_stats().is_empty() and ItemStack.new(ring).locked_affixes() == 0,
		"AFFIX CONFIG: a piece's lines are its own data - saved as id and value, the locked mark only when set - and what comes back through JSON saves the same; the stats are summed per stat, a piece without lines saves as before")
	var same_stat := ItemStack.new(ring)
	same_stat.affixes = [{"id": "vigor", "value": 12}, {"id": "vigor", "value": 5}]
	var odd := ItemStack.new(ring)
	odd.affixes = [{"id": "nope", "value": 5}, {"id": "vigor", "value": 7}]
	var odd_stats: Variant = odd.affix_stats()
	_check(odd_stats == {"hp": 7.0} and odd.locked_affixes() == 0, "AFFIX CONFIG: a line the pool no longer knows adds nothing - the other lines still do")
	var copy := piece.split(1)
	var copied: bool = copy.affixes.size() == piece.affixes.size()
	if copied:
		copy.affixes[0]["value"] = 99   # 改这一份不动那一份(深拷贝)
	var copy_value: int = int(copy.affixes[0]["value"]) if copied else -1   # 先看形状再取下标: 取不着的时候是断言红, 不是脚本报错
	var shaped: Variant = ItemStack.from_save({"id": "falcon_ring", "affixes": [1, "x", {"value": 3}, {"id": ""}, {"id": "vigor"}, {"id": "might", "value": "3", "locked": "yes"}]})
	var junk_lines: Variant = ItemStack.from_save({"id": "falcon_ring", "affixes": "junk"})
	_check(is_equal_approx(float(same_stat.affix_stats()["hp"]), 17.0) and piece.affixes[0]["value"] == 12 and copied and copy_value == 99 and copy.locked_affixes() == 1 and piece.locked_affixes() == 1
		and junk_lines is ItemStack and (junk_lines as ItemStack).affixes.is_empty()
		and shaped is ItemStack and (shaped as ItemStack).affixes == [{"id": "vigor", "value": 0}, {"id": "might", "value": 3}],
		"AFFIX CONFIG: two lines of one stat add up; a split copies the lines deep (changing one side leaves the other); from_save takes only lines shaped right - anything that is not an object with an id is skipped, a value that is not whole becomes 0, locked counts only when it is true")
	var three := ItemStack.new(blade)
	three.affixes = [{"id": "vigor", "value": 1}, {"id": "mana", "value": 1}, {"id": "might", "value": 1}]
	_check(GearDB.affix_lock_limit(three) == 2 and GearDB.affix_lock_limit(piece) == 1 and GearDB.affix_lock_limit(ItemStack.new(ring)) == 0 and GearDB._affix_locks.is_empty(),
		"AFFIX CONFIG: with no locks written a piece may lock all but one of its lines - three lines two, two lines one, one line none")

	# ---- 写法与校验(喂一份小的): 不认识的键、稀有度不认识 / 条数不是整数、池子里每一样写坏了各报一条、repeat 不是 true / false、
	#      花费的金币不是对象 / 材料不是材料 / 倍率里的稀有度不认识 / 能锁几条不是整数; 能留下的照留
	GearDB._reset()
	GearDB._parse({
		"affix": {
			"junk": 1,
			"count": {"rare": 2, "nope": 1, "epic": "many", "uncommon": -1},
			"pool": [
				"junk",
				{"stat": "hp"},
				{"id": "a", "stat": "luck", "min": 1, "max": 3},
				{"id": "a", "stat": "hp", "min": 5, "max": 2},
				{"id": "b", "stat": "hp", "min": 0, "max": 3},
				{"id": "c", "stat": "hp", "min": 1, "max": 3, "per_level": -1},
				{"id": "d", "stat": "hp", "min": 1, "max": 3, "weight": 0},
				{"id": "e", "stat": "hp", "min": 1, "max": 3, "slots": "nope"},
				{"id": "f", "stat": "hp", "min": 1, "max": 3, "slots": 5},
				{"id": "g", "stat": "hp", "min": 1, "max": 3, "rarities": ["rare", "bogus"]},
				{"id": "h", "stat": "hp", "min": 1, "max": 3, "luck": 1},
				{"id": "i", "stat": "hp", "min": 1.5, "max": 3},
				{"id": "h", "stat": "mp", "min": 1, "max": 3},
			],
			"repeat": "yes",
			"reroll": {"gold": 5, "materials": [{"id": "iron_sword", "base": 1}, {"id": "nope", "base": 1}, "junk", {"id": "iron_scrap", "base": -1}], "rarity": {"nope": 2.0, "rare": 1.5}, "locks": {"rare": -1, "bogus": 1}},
		},
	})
	GearDB._loaded = true
	var bad := GearDB.errors
	_check(bad.size() == 26 and _reports(bad, "affix 里有不认识的字段 'junk'") and _reports(bad, "affix.count 里没有稀有度 'nope'") and _reports(bad, "affix.count.epic 要是一个 >= 0 的整数")
		and _reports(bad, "affix.count.uncommon 要是一个 >= 0 的整数") and _reports(bad, "affix.pool 里的一项不是一个对象: junk") and _reports(bad, "': 要有 id")
		and _reports(bad, "词条 'a' 的 stat 要是属性键(ItemDB.STAT_INFO 里的一个): 'luck'") and _reports(bad, "词条 'a' 的 min / max 要是两个 >= 1 的整数、最少不大于最多(数值掷在它们之间): '5' / '2'")
		and _reports(bad, "词条 'b' 的 min / max") and _reports(bad, "词条 'c' 的 per_level 要是一个 >= 0 的整数(装备每高一级两头各涨多少): '-1'") and _reports(bad, "词条 'd' 的 weight 要是一个大于 0 的数(抽中的权重, 相对值): '0'")
		and _reports(bad, "词条 'e' 的 slots 里没有 'nope', 这一个不收") and _reports(bad, "词条 'f' 的 slots 要是一个 id 或者它们的数组, 当不限: '5'") and _reports(bad, "词条 'g' 的 rarities 里没有 'bogus', 这一个不收")
		and _reports(bad, "词条 'h' 里有不认识的字段 'luck'") and _reports(bad, "词条 'i' 的 min / max 要是两个 >= 1 的整数、最少不大于最多(数值掷在它们之间): '1.5' / '3'") and _reports(bad, "词条 'h': id 重复了")
		and _reports(bad, "affix.repeat 只能是 true / false(一件装备上同一种属性能不能出几条): 'yes', 当 false") and _reports(bad, "affix.reroll.gold 不是一个对象")
		and _reports(bad, "affix.reroll.materials[iron_sword]: 要是一种材料(items.json 里 type 是 material 的道具)") and _reports(bad, "affix.reroll.materials[nope]: 要是一种材料")
		and _reports(bad, "affix.reroll.materials 里的一项不是一个对象: junk") and _reports(bad, "affix.reroll.materials[iron_scrap].base 要是一个 >= 0.0 的数: '-1'")
		and _reports(bad, "affix.reroll.rarity 里没有稀有度 'nope'") and _reports(bad, "affix.reroll.locks 里没有稀有度 'bogus'") and _reports(bad, "affix.reroll.locks.rare 要是一个 >= 0 的整数(这一档的装备最多锁几条): '-1'"),
		"AFFIX VALIDATION: an unknown key, an unknown rarity or a non-integer count, each broken pool entry, a repeat that is not true / false, a gold cost that is not an object, a material that is not a material, an unknown rarity in the scales and a lock count that is not a whole number are each reported once  %s" % str(bad))
	_check(GearDB.affix_count("rare") == 2 and GearDB.affix_count("epic") == 0 and not GearDB._affix_repeat and GearDB._affix_pool.size() == 4 and GearDB.affix_entry("a").is_empty() and GearDB.affix_entry("i").is_empty()
		and GearDB.affix_entry("e")["slots"] == [] and GearDB.affix_entry("f")["slots"] == [] and GearDB.affix_entry("g")["rarities"] == ["rare"] and GearDB.affix_entry("h")["stat"] == "hp" and GearDB.affix_entry("h")["weight"] == 1.0
		and GearDB._affix_gold == {"base": 0.0, "per_level": 0.0} and GearDB._affix_materials == [{"id": "iron_scrap", "base": 0.0, "per_level": 0.0}] and GearDB._affix_rarity == {"rare": 1.5} and GearDB._affix_locks.is_empty(),
		"AFFIX VALIDATION: what can be kept is kept - an unknown slot / rarity id or an unknown key drops only itself, a bad number drops its entry, a bad cost counts as none; nothing here is left to reroll or lock")
	# 整块不是对象 / count 不是对象 / pool 不是数组 / reroll 的几样不是该有的形状; count 配了、池子里却没有这一档能用的(报一条, 掷的时候一条也带不上);
	# slots 里重复的只收一个; locks 配了的按它来(夹到 0 ~ 条数 - 1), 倍率里的 default 管没写的稀有度
	GearDB._reset()
	GearDB._parse({})
	GearDB._loaded = true
	var quiet: bool = GearDB.errors.is_empty() and GearDB.affix_lines(blade) == 0 and GearDB.affix_pool_for(blade).is_empty() and GearDB.affix_reroll_cost(blade) == {"gold": 0, "materials": {}}
	GearDB._reset()
	GearDB._parse({"affix": [1]})
	GearDB._loaded = true
	var whole := GearDB.errors
	GearDB._reset()
	GearDB._parse({"affix": {"count": [], "pool": {}, "reroll": {"materials": {}, "locks": [], "rarity": []}}})
	GearDB._loaded = true
	var shapes := GearDB.errors
	GearDB._reset()
	GearDB._parse({"affix": {"count": {"rare": 1}, "reroll": "later"}})
	GearDB._loaded = true
	var no_reroll := GearDB.errors
	var no_reroll_count: int = GearDB.affix_count("rare")   # 这一份小表当值的时候读(下一份换上去就不是它了)
	var no_reroll_cost: Dictionary = GearDB.affix_reroll_cost(ring)
	GearDB._reset()
	GearDB._parse({"affix": {
		"count": {"legendary": 4, "rare": 3},
		"pool": [{"id": "only", "stat": "hp", "min": 1, "max": 2, "slots": ["weapon", "weapon"], "rarities": ["rare"]}],
		"reroll": {"gold": {"base": 10}, "locks": {"legendary": 5, "rare": 0}, "rarity": {"default": 2.0}},
	}})
	GearDB._loaded = true
	var sabre := ItemDB.item("moonlit_sabre")
	var four := ItemStack.new(sabre)
	four.affixes = [{"id": "only", "value": 1}, {"id": "only", "value": 1}, {"id": "only", "value": 1}, {"id": "only", "value": 1}]
	var rare_piece := ItemStack.new(ItemDB.item("knight_blade"))
	rare_piece.affixes = [{"id": "only", "value": 1}, {"id": "only", "value": 1}, {"id": "only", "value": 1}]
	_check(quiet and whole.size() == 1 and _reports(whole, "affix 不是一个对象(随机词条: count / pool / repeat / reroll)") and shapes.size() == 5 and _reports(shapes, "affix.count 不是一个对象(稀有度 -> 这一档的装备带几条)")
		and _reports(shapes, "affix.pool 不是一个数组(词条池)") and _reports(shapes, "affix.reroll.materials 不是一个数组") and _reports(shapes, "affix.reroll.locks 不是一个对象(稀有度 -> 最多锁几条)") and _reports(shapes, "affix.reroll.rarity 不是一个对象")
		and no_reroll.size() == 2 and _reports(no_reroll, "affix.reroll 不是一个对象(变换词条的花费 / 最多锁几条)") and _reports(no_reroll, "affix: rare 的装备带 1 条随机词条, 词条池里却没有它能用的") and no_reroll_count == 1 and no_reroll_cost == {"gold": 0, "materials": {}}
		and GearDB.errors.size() == 1 and _reports(GearDB.errors, "affix: legendary 的装备带 4 条随机词条, 词条池里却没有它能用的(哪一条的 rarities 都不含它)")
		and GearDB.roll_affixes(sabre).is_empty() and rare_piece.affixes.size() == 3 and GearDB.affix_entry("only")["slots"] == ["weapon"] and GearDB.affix_pool_for(blade).is_empty() and GearDB.affix_pool_for(rare_piece.def).size() == 1,
		"AFFIX VALIDATION: no affix block at all is fine (nothing carries lines, nothing costs); the block, count, pool, the reroll itself and its parts of the wrong shape are each reported once; a count for a rarity no entry can serve is reported and such a piece rolls nothing; a slot written twice is kept once  %s %s %s %s" % [str(whole), str(shapes), str(no_reroll), str(GearDB.errors)])
	_check(GearDB.affix_lock_limit(four) == 3 and GearDB.affix_lock_limit(three) == 2 and GearDB.affix_lock_limit(rare_piece) == 0 and GearDB.affix_lock_limit(ItemStack.new(ring)) == 0
		and GearDB.affix_reroll_cost(ring) == {"gold": 20, "materials": {}} and GearDB.affix_reroll_cost(sabre) == {"gold": 20, "materials": {}} and GearDB.affix_reroll_cost(blade) == {"gold": 0, "materials": {}},
		"AFFIX VALIDATION: locks written in the config win where they apply and are pulled into 0 ~ lines - 1 (a legendary may lock three of four whatever it says, a rare none here, an epic falls back to all but one); the default scale serves rarities with none of their own, a piece of a rarity without lines still costs nothing")
	GearDB._reset()
	GearDB.ensure_loaded()
	_check(GearDB.errors.is_empty() and GearDB.affix_lines(blade) == 2 and GearDB._affix_pool.size() == 64 and GearDB.affix_lock_limit(three) == 2 and GearDB._affix_locks.is_empty() and GearDB.affix_reroll_cost(blade) == {"gold": 120, "materials": {"element_shard": 3}},
		"AFFIX VALIDATION: the real rules load again after the small tables - and the locks written for the small ones are gone with them")
	var sabre_locks := ItemStack.new(sabre)
	sabre_locks.affixes = [{"id": "vigor", "value": 1}, {"id": "mana", "value": 1}, {"id": "might", "value": 1}, {"id": "wisdom", "value": 1}]
	_check(GearDB.affix_lock_limit(sabre_locks) == 3 and GearDB.affix_lock_limit(rare_piece) == 2, "AFFIX VALIDATION: the real table has no locks of its own - a legendary weapon locks three of four again, the rare piece two of three (the small table's 'rare: none / legendary: all' did not stick)")


	# ---- 存档里的词条整理(SaveDB 用): 不认识的 / 这一件用不上的丢掉, 数值夹回来, 比这一档带的条数多的丢掉(按留下了的条数算), 重复的属性留最先的一条,
	#      锁定不是 true / false 的当没锁, 锁的比能锁的多, 多出来的解开; 每一样报一条
	var got: Array = []   # lambda 捕获的是这一个数组: 中间只 clear, 不换成新的
	var fail := func(msg: String) -> void:
		got.append(msg)
	var fixed: Array[Dictionary] = GearDB.fix_affixes(blade, [
		"junk",
		{"id": "nope", "value": 3},
		{"id": "gale", "value": 1},
		{"id": "hawk_eye", "value": 2},
		{"id": "vigor", "value": 99.0},
		{"id": "might", "value": "3"},
		{"id": "mana", "value": 5},
	], "x", fail, true)
	_check(fixed == [{"id": "hawk_eye", "value": 2, "locked": false}, {"id": "vigor", "value": 30, "locked": false}, {"id": "might", "value": 2, "locked": false}] and got.size() == 6
		and got[0] == "x: ember_blade 的第 1 条词条不是一个对象('junk'), 丢掉" and got[2] == "x: ember_blade 的第 3 条词条('gale')不认识了, 或者这一件的部位 / 稀有度用不上, 丢掉"
		and got[3] == "x: ember_blade 的第 5 条词条的数值(99)不在 10 ~ 30 里, 夹回来" and got[4] == "x: ember_blade 的第 6 条词条的数值('3')不是一个 >= 1 的整数, 按最少的 2 算"
		and got[5] == "x: ember_blade 的第 7 条词条这一档的装备只带 3 条, 多出来的丢掉",
		"AFFIX SAVE: lines that are not objects, unknown or of no use to this piece are dropped; a value outside the range is pulled back and one that is not whole becomes the minimum; what a rarity's count does not hold is dropped - each reported once  %s" % str(got))
	got.clear()
	var sixth: Array[Dictionary] = GearDB.fix_affixes(blade, [{"id": "nope", "value": 1}, {"id": "hawk_eye", "value": 2}, {"id": "gale", "value": 1}, {"id": "vigor", "value": 10}, {"id": "might", "value": 2}], "x2", fail, true)
	var sixth_reports: Array = got.duplicate()
	got.clear()
	var locked: Array[Dictionary] = GearDB.fix_affixes(blade, [
		{"id": "vigor", "value": 10, "locked": true},
		{"id": "vigor", "value": 11},
		{"id": "might", "value": 2, "locked": true},
		{"id": "mana", "value": 10, "locked": "yes"},
	], "y", fail, true)
	var locked_reports: Array = got.duplicate()
	got.clear()
	var all_locked: Array[Dictionary] = GearDB.fix_affixes(blade, [{"id": "vigor", "value": 10, "locked": true}, {"id": "might", "value": 2, "locked": true}, {"id": "mana", "value": 10, "locked": true}], "z", fail, true)
	var all_reports: Array = got.duplicate()
	got.clear()
	var too_many: Array[Dictionary] = GearDB.fix_affixes(ItemDB.item("fault_focus"), [{"id": "vigor", "value": 14, "locked": true}, {"id": "might", "value": 2}], "w", fail)
	var too_reports: Array = got.duplicate()
	got.clear()
	var none_at_all: Array[Dictionary] = GearDB.fix_affixes(ItemDB.item("scout_jacket"), [{"id": "vigor", "value": 10}], "v", fail)
	var none_reports: Array = got.duplicate()
	_check(sixth.size() == 3 and sixth[2] == {"id": "might", "value": 2, "locked": false} and sixth_reports.size() == 2,
		"AFFIX SAVE: the count is taken over the lines that are kept - two bad ones among five leave room for all three good ones; the bad ones are what gets reported  %s" % str(sixth_reports))
	_check(locked == [{"id": "vigor", "value": 10, "locked": true}, {"id": "might", "value": 2, "locked": true}, {"id": "mana", "value": 10, "locked": false}] and locked_reports.size() == 2
		and _reports(PackedStringArray(locked_reports), "y: ember_blade 的第 2 条词条和前面的一条是同一种属性('hp'), 丢掉") and _reports(PackedStringArray(locked_reports), "y: ember_blade 的第 4 条词条的锁定('yes')不是 true / false, 当没锁"),
		"AFFIX SAVE: a second line of a stat already on the piece is dropped, a locked mark that is not true / false reads as unlocked - each reported once  %s" % str(locked_reports))
	_check(all_locked == [{"id": "vigor", "value": 10, "locked": true}, {"id": "might", "value": 2, "locked": true}, {"id": "mana", "value": 10, "locked": false}] and all_reports == ["z: ember_blade 锁着 3 条, 这一档最多锁 2 条, 多出来的解开"],
		"AFFIX SAVE: more locks than the piece may hold - the ones at the back are released and it is said once  %s" % str(all_reports))
	_check(too_many == [{"id": "vigor", "value": 14, "locked": false}] and too_reports.size() == 2 and _reports(PackedStringArray(too_reports), "w: fault_focus 的第 2 条词条这一档的装备只带 1 条, 多出来的丢掉")
		and _reports(PackedStringArray(too_reports), "w: fault_focus 锁着 1 条, 这一档最多锁 0 条, 多出来的解开"),
		"AFFIX SAVE: a rare set piece keeps one line however many it comes with, and since one line can never be locked that lock is released too  %s" % str(too_reports))
	_check(none_at_all.is_empty() and none_reports == ["v: scout_jacket 的第 1 条词条这一档的装备只带 0 条, 多出来的丢掉"],
		"AFFIX SAVE: a piece of a rarity without lines loses them all - said once")
	got.clear()
	var not_list: Array[Dictionary] = GearDB.fix_affixes(blade, {"id": "vigor"}, "u", fail)
	_check(not_list.is_empty() and got == ["u: ember_blade 的词条不是一个列表, 当没有词条"], "AFFIX SAVE: a list that is not a list ends with none and says so once  %s" % str(got))
	got.clear()
	var low: Array[Dictionary] = GearDB.fix_affixes(ring, [{"id": "vigor", "value": 1}], "t", fail)
	_check(low == [{"id": "vigor", "value": 10, "locked": false}] and got == ["t: falcon_ring 的第 1 条词条的数值(1)不在 10 ~ 30 里, 夹回来"], "AFFIX SAVE: a whole value under the minimum is pulled up to it - said once  %s" % str(got))
	SaveDB.errors = PackedStringArray()
	var kept: Dictionary = SaveDB._stack({"id": "ember_blade", "legacy_roll": true, "count": 1, "affixes": [{"id": "vigor", "value": 10, "locked": true}, {"id": "might", "value": 2}]}, "存档")   # 整理过的每一条都带着锁定true / false
	var mended: Dictionary = SaveDB._stack({"id": "ember_blade", "legacy_roll": true, "count": 1, "plus": 2, "affixes": [{"id": "vigor", "value": 99, "locked": true}, {"id": "gale", "value": 1}, {"id": "mana", "value": 10, "locked": true}, {"id": "might", "value": 2, "locked": true}, {"id": "hawk_eye", "value": 1, "locked": true}]}, "存档")
	var stripped: Dictionary = SaveDB._stack({"id": "scout_jacket", "count": 1, "affixes": [{"id": "vigor", "value": 10}]}, "存档")
	_check(kept == {"id": "ember_blade", "legacy_roll": true, "epic_roll": EpicMarks.bounds(blade).x, "count": 1, "affixes": [{"id": "vigor", "value": 10, "locked": true}, {"id": "might", "value": 2, "locked": false}]} and mended == {"id": "ember_blade", "legacy_roll": true, "epic_roll": EpicMarks.bounds(blade).x, "count": 1, "plus": 2, "affixes": [{"id": "vigor", "value": 30, "locked": true}, {"id": "mana", "value": 10, "locked": true}, {"id": "might", "value": 2, "locked": false}]}
		and stripped == {"id": "scout_jacket", "count": 1} and SaveDB.errors.size() == 5 and _reports(SaveDB.errors, "存档: ember_blade 的第 5 条词条这一档的装备只带 3 条, 多出来的丢掉") and _reports(SaveDB.errors, "存档: ember_blade 的第 1 条词条的数值(99)不在 10 ~ 30 里, 夹回来")
		and _reports(SaveDB.errors, "存档: ember_blade 的第 2 条词条('gale')不认识了") and _reports(SaveDB.errors, "存档: scout_jacket 的第 1 条词条这一档的装备只带 0 条, 多出来的丢掉")
		and _reports(SaveDB.errors, "存档: ember_blade 锁着 3 条, 这一档最多锁 2 条, 多出来的解开"),
		"AFFIX SAVE: what a saved slot keeps goes through the same mending and every mending is reported once in the save's errors - a clean piece is untouched  %s" % str(SaveDB.errors))

	# ---- 商店的服务里多一个 reroll(别的照旧不认识 / 写两遍报出来)
	ShopDB._reset()
	ShopDB._parse({"sell_ratio": 0.25, "shops": [{"id": "probe", "services": ["reroll", "reroll", "bogus"], "goods": [{"id": "iron_sword"}]}]})
	ShopDB._loaded = true
	var probe := ShopDB.shop("probe")
	_check(ShopDB.errors.size() == 2 and _reports(ShopDB.errors, "商店 probe 的 services 里 'reroll' 写了两遍") and _reports(ShopDB.errors, "商店 probe 的 services 只能是 [\"repair\", \"enhance\", \"disassemble\", \"reroll\", \"imprint\"] 里的: 'bogus'")
		and probe != null and probe.services == ["reroll"] and probe.offers("reroll"),
		"SHOP VALIDATION: reroll is a service a shop may offer; written twice or beside an unknown one it is the duplicates and the unknown that are reported  %s" % str(ShopDB.errors))
	ShopDB._reset()
	ShopDB.ensure_loaded()
	_check(ShopDB.errors.is_empty() and ShopDB.shop("forge").services == ["repair", "enhance", "disassemble", "reroll", "imprint"] and not ShopDB.shop("general_store").offers("reroll"), "SHOP VALIDATION: the real shops load again after the probe")

	# ---- 截图脚本要能编译(同任务 80 ~ 84)
	var capture_broken: String = _capture_compiles()
	_check(capture_broken == "", "CAPTURE SCRIPT: tests/capture.gd, capture_base.gd and every file under tests/shots/ compile - the screenshot suite needs them (a merge that breaks one is caught here, not at the next capture)")

# ---------------------------------------------------------------- 装备的随机词条(任务 85): 规则
## 掷词条(条数 / 同一种属性不重复 / 数值在范围里、两头都掷得到 / 权重 / 池子不够的时候 / repeat)、变换(锁着的不换、换上的避开同一种属性、
## 换不动的不算换过)、锁的上限、穿着的装备词条算进属性(没穿的 / 磨损了的不算)、怪物掉的随机装备带词条(写死在掉落表里的不带)、存档(版本 6)
func _test_affix_rules() -> void:
	var blade := ItemDB.item("ember_blade")
	var ring := ItemDB.item("falcon_ring")
	var sword := ItemDB.item("iron_sword")
	var shard := ItemDB.item("element_shard")
	var sabre := ItemDB.item("moonlit_sabre")
	var earring := ItemDB.item("silver_earring")
	var rng := RandomNumberGenerator.new()
	var stats_of := func(lines: Array[Dictionary]) -> PackedStringArray:
		var out := PackedStringArray()
		for line in lines:
			out.append(GearDB._stat_of(str(line["id"])))
		out.sort()
		return out
	# 每条都是这一件能用的、数值在它这个等级的范围里、没锁; 条数对、同一种属性不出两条
	var sound := func(lines: Array[Dictionary], def: ItemDef) -> bool:
		var span := GearDB.line_range(def)
		if lines.size() < span.x or lines.size() > span.y:
			return false
		var seen := {}
		for line in lines:
			var e := GearDB.affix_entry(str(line["id"]))
			if e.is_empty():
				return false
			var r := GearDB.roll_range(e, def)
			if not GearDB.affix_pool_for(def).has(e) or int(line["value"]) < r.x or int(line["value"]) > r.y or bool(line["locked"]) or seen.has(str(e["stat"])):
				return false
			seen[str(e["stat"])] = true
		return true

	# ---- 掷词条: 条数跟着稀有度, 数值在范围里, 同一种属性不出两条; 固定种子掷出一样的
	rng.seed = 8501
	var lines: Array[Dictionary] = GearDB.roll_affixes(blade, rng)
	var one: Array[Dictionary] = GearDB.roll_affixes(ring, rng)
	var two: Array[Dictionary] = GearDB.roll_affixes(earring, rng)
	_check(lines.size() == 2 and lines[0].id == "might" and lines[1].id == "haste" and one.size() in [2, 3] and two.size() in [3, 4]
		and sound.call(lines, blade) and sound.call(one, ring) and sound.call(two, earring),
		"AFFIX RULES: seeded epic Strength and Attack Speed, rare and unique within their new budgets")
	rng.seed = 8501
	var again: Array[Dictionary] = GearDB.roll_affixes(blade, rng)
	GearDB.roll_affixes(ring, rng)
	var earring_again: Array[Dictionary] = GearDB.roll_affixes(earring, rng)
	var loose: Array[Dictionary] = GearDB.roll_affixes(blade)
	_check(again == lines and earring_again == two and loose.size() == 2 and sound.call(loose, blade), "AFFIX RULES: the generator is drawn in order - the same seed and the same calls give the same lines; with no generator given the global one is used and the lines are just as sound")
	_check(sound.call(GearDB.roll_affixes(sword, rng), sword) and GearDB.roll_affixes(ItemDB.item("potion_hp_small"), rng).is_empty() and GearDB.roll_affixes(null, rng).is_empty(), "AFFIX RULES: the uncommon sword gets lines, consumables and null do not")
	var all_sound := true
	var ends := Vector2i(999, -999)
	var ruby := ItemDB.item("ruby_ring")
	for i in 400:
		for line in GearDB.roll_affixes(blade, rng):
			if str(line["id"]) == "might":
				ends.x = mini(ends.x, int(line["value"]))
				ends.y = maxi(ends.y, int(line["value"]))
		all_sound = all_sound and sound.call(GearDB.roll_affixes(sabre, rng), sabre) and sound.call(GearDB.roll_affixes(ruby, rng), ruby)
	_check(all_sound and ends == Vector2i(2, 6), "AFFIX RULES: 400 rolls of a legendary weapon (four or five lines) and a legendary ring never repeat a stat on one piece nor leave the range, and Strength on the epic weapon reaches both 2 and 6")
	var high := true
	var lv6: Array[Dictionary] = GearDB.roll_affixes(ItemDB.item("knight_blade"), rng)
	for i in 200:
		for line in GearDB.roll_affixes(ItemDB.item("knight_blade"), rng):
			if str(line["id"]) == "vigor" and (int(line["value"]) < 30 or int(line["value"]) > 50):
				high = false
	_check(lv6.size() in [2, 3] and high, "AFFIX RULES: the range follows the piece's level - HP on a Lv.6 rare weapon is 30 ~ 50, 200 rolls never leave it")

	# ---- 权重 / 池子不够 / repeat(探针小表)
	GearDB._reset()
	GearDB._parse({"affix": {"count": {"epic": 2, "common": 2}, "pool": [
		{"id": "heavy", "stat": "hp", "min": 1, "max": 2, "weight": 99}, {"id": "light", "stat": "mp", "min": 1, "max": 2, "weight": 1}, {"id": "strong", "stat": "str", "min": 1, "max": 2}]}})
	GearDB._loaded = true
	var potion := ItemDB.item("potion_hp_small")
	var hunting := ItemDB.item("hunting_sword")
	_check(GearDB.affix_lines(potion) == 0 and GearDB.affix_pool_for(potion).is_empty() and GearDB.roll_affixes(potion, rng).is_empty()
		and GearDB.affix_lines(hunting) == 2 and GearDB.affix_lines(sword) == 0 and GearDB.affix_reroll_cost(potion) == {"gold": 0, "materials": {}} and GearDB.affix_reroll_cost(hunting) == {"gold": 0, "materials": {}},
		"AFFIX RULES: only equipment carries lines - with commons given two, a common weapon gets them and a common potion does not (no pool, no price either)")
	var heavy := 0
	var repeated := 0
	for i in 300:
		var drawn: Array[Dictionary] = GearDB.roll_affixes(blade, rng)
		for line in drawn:
			if str(line["id"]) == "heavy":
				heavy += 1
		if drawn.size() == 2 and GearDB._stat_of(str(drawn[0]["id"])) == GearDB._stat_of(str(drawn[1]["id"])):
			repeated += 1
	GearDB._affix_repeat = true
	var repeats_now := 0
	for i in 300:
		var drawn: Array[Dictionary] = GearDB.roll_affixes(blade, rng)
		if drawn.size() == 2 and GearDB._stat_of(str(drawn[0]["id"])) == GearDB._stat_of(str(drawn[1]["id"])):
			repeats_now += 1
	_check(heavy >= 250 and repeated == 0 and repeats_now > 20,
		"AFFIX RULES: the weight decides how often an entry is drawn (99 against 1 and 1: of 300 pieces the heavy one is on at least 250); with the default a piece never carries a stat twice, with repeat on it does  [%d / %d / %d]" % [heavy, repeated, repeats_now])
	GearDB._reset()
	GearDB._parse({"affix": {"count": {"epic": 3}, "pool": [{"id": "only", "stat": "hp", "min": 1, "max": 2}]}})
	GearDB._loaded = true
	var short: Array[Dictionary] = GearDB.roll_affixes(blade, rng)
	_check(short.size() == 3 and GearDB._stat_of(str(short[0]["id"])) == "hp" and GearDB._stat_of(str(short[2]["id"])) == "hp", "AFFIX RULES: when the pool is too small to keep stats apart, a piece still gets its count - three lines of the only entry there is")
	GearDB._reset()
	GearDB.ensure_loaded()
	_check(GearDB.errors.is_empty() and GearDB._affix_pool.size() == 64 and not GearDB._affix_repeat and GearDB._affix_locks.is_empty(), "AFFIX RULES: the real rules load again after the probes")

	# ---- 变换: 锁着的不换, 没锁的每条换一条新的(避开自己原来的属性和别的行的), 换了几条照数
	var variable_weapon := ItemDB.item("bell_axe")
	var piece := ItemStack.new(variable_weapon)
	piece.affixes = [{"id": "keen", "value": 3}, {"id": "vigor", "value": 27}, {"id": "wisdom", "value": 2, "locked": true}]
	rng.seed = 8502
	var r: Dictionary = GearDB.reroll_affixes(piece, rng)
	rng.seed = 8502
	var same: Dictionary = GearDB.reroll_affixes(piece, rng)
	var fresh: Array[Dictionary] = r["lines"]
	_check(r["changed"] == 2 and fresh.size() == 3 and fresh[2] == {"id": "wisdom", "value": 2, "locked": true} and str(fresh[0]["id"]) != "keen" and str(fresh[1]["id"]) != "vigor"
		and stats_of.call(fresh).size() == 3 and stats_of.call(fresh).has("int") and GearDB._stat_of(str(fresh[0]["id"])) != "hit" and GearDB._stat_of(str(fresh[1]["id"])) != "hp"
		and int(fresh[0]["value"]) >= GearDB.affix_range(GearDB.affix_entry(str(fresh[0]["id"])), 1).x and int(fresh[0]["value"]) <= GearDB.affix_range(GearDB.affix_entry(str(fresh[0]["id"])), 1).y
		and int(fresh[1]["value"]) >= GearDB.affix_range(GearDB.affix_entry(str(fresh[1]["id"])), 1).x and int(fresh[1]["value"]) <= GearDB.affix_range(GearDB.affix_entry(str(fresh[1]["id"])), 1).y
		and same == r and piece.affixes[0]["id"] == "keen",
		"AFFIX RULES: rerolling replaces the unlocked lines - each with another stat than its own and than the others' - and leaves the locked one as it was; it says how many changed, the same seed does the same, and the piece itself is not touched until the caller takes the lines")
	var loops_ok := true
	for i in 300:
		var trial: Dictionary = GearDB.reroll_affixes(piece, rng)
		var got_lines: Array[Dictionary] = trial["lines"]
		var got_stats: PackedStringArray = stats_of.call(got_lines)
		if int(trial["changed"]) != 2 or got_lines.size() != 3 or got_lines[2] != piece.affixes[2] or got_stats.size() != 3:
			loops_ok = false
		if GearDB._stat_of(str(got_lines[0]["id"])) in ["hit", "int"] or GearDB._stat_of(str(got_lines[1]["id"])) in ["hp", "int"]:
			loops_ok = false
	_check(loops_ok, "AFFIX RULES: 300 rerolls in a row - the locked line never moves, each new line is another stat than the one it replaces and than the locked one's, and the two new ones never clash")
	var locked_all := ItemStack.new(blade)
	locked_all.affixes = [{"id": "keen", "value": 3, "locked": true}, {"id": "vigor", "value": 27, "locked": true}]
	_check(GearDB.reroll_affixes(locked_all, rng) == {"lines": locked_all.affixes, "changed": 0} and GearDB.reroll_affixes(ItemStack.new(blade), rng) == {"lines": [], "changed": 0}
		and GearDB.reroll_affixes(ItemStack.new(sword), rng) == {"lines": [], "changed": 0} and locked_all.affixes[0]["id"] == "keen",
		"AFFIX RULES: every line locked, or none to begin with: nothing changes")
	# 这一件能用的词条一条都没有(配置改过): 换不动的留着原来的, 不算换过
	GearDB._reset()
	GearDB._parse({"affix": {"count": {"epic": 3}, "pool": [{"id": "only", "stat": "hp", "min": 1, "max": 2, "slots": ["shoes"]}]}})
	GearDB._loaded = true
	var stuck: Dictionary = GearDB.reroll_affixes(piece, rng)
	_check(stuck == {"lines": piece.affixes, "changed": 0} and piece.affixes[0]["id"] == "keen", "AFFIX RULES: with nothing this piece can draw (the pool holds an entry for shoes only), every line stays and none counts as changed")
	# 池子里只有两条、锁着的那一条占了其中一种: 避不开自己原来的属性的时候让步——换上的可以还是那一种, 但不和锁着的撞
	GearDB._reset()
	GearDB._parse({"affix": {"count": {"unique": 2}, "pool": [{"id": "a", "stat": "hp", "min": 1, "max": 2, "weight": 1}, {"id": "b", "stat": "mp", "min": 1, "max": 2, "weight": 99}]}})
	GearDB._loaded = true
	var tight := ItemStack.new(earring)
	tight.affixes = [{"id": "a", "value": 1}, {"id": "b", "value": 1, "locked": true}]
	var tight_ok := true
	for i in 40:
		var tight_trial: Dictionary = GearDB.reroll_affixes(tight, rng)
		tight_ok = tight_ok and int(tight_trial["changed"]) == 1 and str(tight_trial["lines"][0]["id"]) == "a" and tight_trial["lines"][1] == {"id": "b", "value": 1, "locked": true}
	_check(tight_ok, "AFFIX RULES: a pool of two with the other line locked - the one line cannot avoid its own stat, and still never doubles the locked one's (40 rerolls)")
	GearDB._reset()
	GearDB.ensure_loaded()

	# ---- 物品栏: 穿着的装备词条算进属性(没穿的、磨损了的不算)
	var inv := Inventory.new()
	inv.apply_starter(ItemDB.starter())
	inv.add(variable_weapon)
	var bagged := _ref_of(inv, "bell_axe")
	var worn_at := Inventory.Ref.equip("weapon")
	var grew := func(before: Dictionary, after: Dictionary, add: Dictionary) -> bool:
		for key in after:
			if not is_equal_approx(float(after[key]), float(before.get(key, 0.0)) + float(add.get(key, 0.0))):
				return false
		return before.keys().all(func(key) -> bool: return after.has(key))
	var lines_worn: Array[Dictionary] = [{"id": "vigor", "value": 20}, {"id": "might", "value": 4}, {"id": "hawk_eye", "value": 2}]
	var adds := {"hp": 20.0, "str": 4.0, "crit": 2.0}
	inv.stack_at(bagged).affixes = lines_worn.duplicate(true)
	var in_bag: Dictionary = inv.stat_totals()
	inv.stack_at(bagged).affixes = []
	var in_bag_plain: Dictionary = inv.stat_totals()
	var worn := inv.equip_from(bagged)
	var plain: Dictionary = inv.stat_totals()
	inv.stack_at(worn_at).affixes = lines_worn.duplicate(true)
	var dressed: Dictionary = inv.stat_totals()
	var full: float = float(inv.stack_at(worn_at).durability)
	inv.stack_at(worn_at).durability = 0.0
	var broke: Dictionary = inv.stat_totals()
	inv.stack_at(worn_at).durability = full
	var broken_before: float = float(inv.stack_at(worn_at).durability)
	_check(worn and in_bag == in_bag_plain and grew.call(plain, dressed, adds) and is_equal_approx(float(broke.get("hp", 0.0)), float(plain.get("hp", 0.0)) - float(variable_weapon.stats.get("hp", 0.0)))
		and not broke.has("crit") and is_equal_approx(float(dressed.get("hp", 0.0)), float(plain.get("hp", 0.0)) + 20.0) and broken_before > 0.0,
		"AFFIX RULES: lines count while the piece is worn and whole - HP +20, Strength +4, Physical Critical Rate +2 on top of the blade's own stats; in the bag or worn out they add nothing (nor do the blade's own stats when it is worn out)")

	# ---- 变换花钱花材料、只报一次; 锁的上限; 什么都不动的那几种
	var fired := [0]
	var paid := [0]
	# 未带词条的套装仍不能转换。蓝装底材可付费开启。
	inv.add(ItemDB.item("scout_jacket"))
	var ineligible := _ref_of(inv, "scout_jacket")
	inv.changed.connect(func() -> void: fired[0] += 1)
	inv.gold_changed.connect(func(delta: int) -> void: paid[0] += delta)
	inv.add_gold(500)
	inv.add(shard, 5)
	var gold0: int = inv.gold
	fired[0] = 0
	paid[0] = 0
	rng.seed = 8503
	var done: Dictionary = inv.reroll_affixes(worn_at, rng)
	var now: Array[Dictionary] = inv.stack_at(worn_at).affixes
	_check(done == {"result": Inventory.Forge.OK, "changed": 3} and inv.gold == gold0 - 80 and inv.count_of("element_shard") == 3 and fired[0] == 1 and paid[0] == -80 and sound.call(now, variable_weapon)
		and now[0]["id"] != "vigor" and now[1]["id"] != "might" and now[2]["id"] != "hawk_eye",
		"AFFIX RULES: rerolling through the inventory pays the gold and the shards, swaps every unlocked line for another stat and tells the UI once")
	fired[0] = 0
	var locked_first: bool = not inv.set_affix_lock(worn_at, 0, false) and inv.set_affix_lock(worn_at, 0, true) and bool(now[0]["locked"]) and fired[0] == 1
	var locked_second: bool = inv.set_affix_lock(worn_at, 1, true) and inv.stack_at(worn_at).locked_affixes() == 2
	var third_refused: bool = not inv.set_affix_lock(worn_at, 2, true) and not bool(now[2].get("locked", false)) and inv.stack_at(worn_at).locked_affixes() == 2
	var unlocked: bool = inv.set_affix_lock(worn_at, 1, false) and inv.set_affix_lock(worn_at, 2, true) and inv.stack_at(worn_at).locked_affixes() == 2
	fired[0] = 0
	var out_of_range: bool = not inv.set_affix_lock(worn_at, -1, true) and not inv.set_affix_lock(worn_at, 3, true) and not inv.set_affix_lock(bagged, 0, true) and fired[0] == 0
	_check(locked_first and locked_second and third_refused and unlocked and out_of_range,
		"AFFIX RULES: a line is locked and unlocked by its index, each change told once; three lines hold two locks at most, so the third stays as it is; a line already in the state asked for, an index off the piece and a piece without lines change nothing")
	fired[0] = 0
	paid[0] = 0
	var gold1: int = inv.gold
	var refuse: Dictionary = inv.reroll_affixes(ineligible)
	inv.stack_at(worn_at).affixes = [{"id": "vigor", "value": 10, "locked": true}, {"id": "might", "value": 2, "locked": true}]
	var held: Array[Dictionary] = inv.stack_at(worn_at).affixes.duplicate(true)
	var all_hold: Dictionary = inv.reroll_affixes(worn_at)
	inv.gold = 0   # 钱不够也是 CANNOT: 没有能换的行不看钱
	var refuse_poor: Dictionary = inv.reroll_affixes(ineligible)
	var all_hold_poor: Dictionary = inv.reroll_affixes(worn_at)
	inv.gold = gold1
	var after_hold: Array[Dictionary] = inv.stack_at(worn_at).affixes.duplicate(true)
	inv.stack_at(worn_at).affixes = [{"id": "vigor", "value": 10}]
	inv.gold = 0
	var poor: Dictionary = inv.reroll_affixes(worn_at)
	inv.gold = gold1
	inv.take_items("element_shard", 9)
	fired[0] = 0
	paid[0] = 0
	var short_of: Dictionary = inv.reroll_affixes(worn_at)
	_check(refuse["result"] == Inventory.Forge.CANNOT and all_hold["result"] == Inventory.Forge.CANNOT and all_hold["changed"] == 0 and after_hold == held
		and refuse_poor["result"] == Inventory.Forge.CANNOT and all_hold_poor["result"] == Inventory.Forge.CANNOT
		and poor["result"] == Inventory.Forge.NO_GOLD and short_of["result"] == Inventory.Forge.NO_MATERIAL and inv.gold == gold1 and fired[0] == 0 and paid[0] == 0 and inv.stack_at(worn_at).affixes == [{"id": "vigor", "value": 10}],
		"AFFIX RULES: a piece without lines, one with every line locked, not enough gold or not enough material: nothing is paid, changed or told")
	# 这一件能用的词条一条都没有(配置改过): 物品栏也拒掉, 不收钱
	GearDB._reset()
	GearDB._parse({"affix": {"count": {"unique": 3}, "pool": [{"id": "only", "stat": "hp", "min": 1, "max": 2, "slots": ["shoes"]}], "reroll": {"gold": {"base": 10}, "materials": [{"id": "iron_scrap", "base": 1}]}}})
	GearDB._loaded = true
	inv.add_gold(100)
	inv.add(ItemDB.item("iron_scrap"), 5)
	fired[0] = 0
	paid[0] = 0
	var gold2: int = inv.gold
	var stuck_inv: Dictionary = inv.reroll_affixes(worn_at, rng)
	_check(stuck_inv == {"result": Inventory.Forge.CANNOT, "changed": 0} and inv.gold == gold2 and inv.count_of("iron_scrap") == 5 and inv.count_of("element_shard") == 0 and fired[0] == 0 and paid[0] == 0
		and inv.stack_at(worn_at).affixes == [{"id": "vigor", "value": 10}],
		"AFFIX RULES: when nothing can be drawn for the piece (the config changed under it) the inventory refuses too - CANNOT, nothing paid or told")
	GearDB._reset()
	GearDB.ensure_loaded()
	_check(GearDB.errors.is_empty(), "AFFIX RULES: the real rules load again after that probe")
	_check(inv.affix_reroll_cost(worn_at) == {"gold": 80, "materials": {"element_shard": 2}} and inv.affix_reroll_cost(ineligible) == {"gold": 0, "materials": {}} and inv.affix_reroll_cost(Inventory.Ref.quick(5)) == {"gold": 0, "materials": {}},
		"AFFIX RULES: the inventory names the price of a slot - the worn blade's, nothing for a piece without lines or an empty slot")

	# ---- 随机普通装备与指定史诗分别走散件和固定规则
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 1.0, "level_window": 2, "rarities": [{"rarity": "epic", "weight": 1}, {"rarity": "common", "weight": 1}]},
		"monsters": [{"id": "slime", "gear_chance": 1.0, "gear_rolls": 40, "drops": [{"item": "ember_blade", "chance": 1.0}]}],
	})
	DropDB._loaded = true
	rng.seed = 8504
	var loot: Array[ItemStack] = DropDB.roll("slime", 1, rng)
	var rolled_epic := 0
	var fixed_epic := 0
	var commons_valid := true
	var others_ok := true
	for stack in loot:
		if stack.def.id == "ember_blade" and stack != loot.back() and stack.affixes.size() == 2 and stack.epic_roll > 0:
			rolled_epic += 1
			others_ok = others_ok and sound.call(stack.affixes, blade)
		elif stack.def.id == "ember_blade" and stack == loot.back() and stack.affixes.size() == 2 and stack.epic_roll > 0:
			fixed_epic += 1
		elif stack.def.rarity == "common":
			commons_valid = commons_valid and stack.sockets.size() in [3,4,5] and sound.call(stack.affixes, stack.def)
		else:
			others_ok = false
	_check(loot.size() == 41 and rolled_epic > 10 and rolled_epic < 40 and fixed_epic == 1 and commons_valid and others_ok,
		"AFFIX RULES: all forty mixed rolls and a guaranteed epic respect socket and fixed mark rules")
	rng.seed = 8505
	rng.seed = 8504
	var loot_again: Array[ItemStack] = DropDB.roll("slime", 1, rng)
	var same_loot: bool = loot_again.size() == loot.size()
	for i in mini(loot.size(), loot_again.size()):
		var a: ItemStack = loot[i]
		var b: ItemStack = loot_again[i]
		same_loot = same_loot and a.def.id == b.def.id and a.count == b.count and a.to_save() == b.to_save()
	_check(same_loot, "AFFIX RULES: the same seed rolls the same loot down to every line (the generator passed in is the one drawn from)")
	rng.seed = 8505
	var drawn_piece: ItemStack = DropDB.roll_gear(1, rng)
	rng.seed = 8506
	var far: ItemStack = DropDB.roll_gear(60, rng)
	var far_ok := false
	for i in 60:
		var one_piece: ItemStack = DropDB.roll_gear(60, rng)
		far_ok = far != null and one_piece != null and sound.call(far.affixes, far.def) and sound.call(one_piece.affixes, one_piece.def)
	_check(drawn_piece.def.id == "ember_blade" and sound.call(drawn_piece.affixes, blade) and far_ok,
		"AFFIX RULES: roll_gear alone does the same (the seeded epic with two supporting lines); far above every piece's level it falls back to the nearest ones, which carry their lines the same way")
	DropDB._reset()
	DropDB.ensure_loaded()
	_check(DropDB.errors.is_empty(), "AFFIX RULES: the real drop tables load again after the probe")

	# ---- 存档: 版本 6; 带词条的装备存进去读出来一样; 版本 5 的存档(没有词条)照读
	var kit := Inventory.new()
	kit.apply_starter(ItemDB.starter())
	kit.add(earring)
	kit.stack_at(_ref_of(kit, "silver_earring")).affixes = [{"id": "hawk_eye", "value": 2, "locked": true}, {"id": "mana", "value": 10}]
	var kept_lines: Array[Dictionary] = [{"id": "hawk_eye", "value": 2, "locked": true}, {"id": "mana", "value": 10}]   # 读回来没锁的那条不带 locked(同 to_save)
	var file := _sample_save()
	file["player"]["inventory"] = kit.to_save()
	SaveDB.errors = PackedStringArray()
	var clean: Dictionary = SaveDB.sanitize(JSON.parse_string(JSON.stringify(file)))
	var loaded := Inventory.new()
	loaded.apply_save(clean["player"]["inventory"])
	var old := _sample_save()
	old["version"] = 5
	SaveDB.errors = PackedStringArray()
	var upgraded: Dictionary = SaveDB.sanitize(old)
	_check(SaveDB.VERSION == 18 and SaveDB.errors.is_empty() and loaded.stack_at(_ref_of(loaded, "silver_earring")).affixes == kept_lines
		and int(clean["version"]) == SaveDB.VERSION and int(upgraded["version"]) == SaveDB.VERSION and upgraded["player"]["inventory"]["bag"]["equipment"][0] == {"id": "iron_sword", "count": 1},
		"AFFIX SAVE: the save is version 18 and carries the lines with their locks; a version 5 save (no lines anywhere) reads as it is  %s" % str(SaveDB.errors))

	# ---- 截图脚本要能编译(同任务 80 ~ 84)
	var capture_broken: String = _capture_compiles()
	_check(capture_broken == "", "CAPTURE SCRIPT: tests/capture.gd, capture_base.gd and every file under tests/shots/ compile - the screenshot suite needs them (a merge that breaks one is caught here, not at the next capture)")

# ---------------------------------------------------------------- 装备的随机词条(任务 85): 界面
## 提示框里词条的那一块(薄荷绿; 锁着的后面写一声; 没带词条的装备没有这一块)、格子角上的小圆点、铁匠铺的转换页(列表 / 进到某一件的词条 / 锁和解锁 /
## 变换和状态行 / 空货单 / 这一件没了回到列表 / 换页清掉)、中文
func _test_affix_ui() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var inv := player.inventory
	var items: CanvasLayer = main.get_node("ItemUI")
	var tooltip: PanelContainer = items._tooltip
	var texts := func(box: Control) -> PackedStringArray:
		var out := PackedStringArray()
		for l in box.get_children():
			out.append((l as Label).text)
		return out
	var tinted := func(box: Control) -> bool:
		for l in box.get_children():
			if (l as Label).get_theme_color("font_color") != UiKit.AFFIX:
				return false
		return true
	var at := func(ref: Inventory.Ref) -> Vector2:
		return items.slot_view(ref).get_global_rect().get_center()
	var same := func(a: Inventory.Ref, b: Inventory.Ref) -> bool:
		return a != null and b != null and a.key() == b.key()

	await _mouse_move(OUTSIDE)
	await _press("toggle_inventory")
	# ---- 提示框: 带词条的那一块、格子角上的记号
	var plain := Inventory.Ref.bag("equipment", 0)   # 开局礼包里的铁剑(不带词条)
	inv.add(ItemDB.item("bell_axe"))
	var blade := _ref_of(inv, "bell_axe")
	var blade_lines: Array[Dictionary] = [{"id": "keen", "value": 2}, {"id": "vigor", "value": 27}, {"id": "wisdom", "value": 2, "locked": true}]
	var shown: PackedStringArray = PackedStringArray(["Suffix · Hit Rate +2%  [1–3]", "Prefix · HP MAX +27  [10–30]", "Prefix · Intelligence +2  [2–6]  ·  locked"])
	inv.stack_at(blade).affixes = blade_lines.duplicate(true)
	inv.changed.emit()
	await _step(1)
	await _mouse_move(at.call(plain))
	var none: bool = tooltip.visible and not items._tt_affix.visible and items._tt_affix.get_child_count() == 0 and not items.slot_view(plain).shows_affixes()
	await _mouse_move(at.call(blade))
	_check(none and tooltip.visible and items._tt_affix.visible and texts.call(items._tt_affix) == shown and tinted.call(items._tt_affix) and items.slot_view(blade).shows_affixes(),
		"AFFIX UI: a piece with lines lists them in its tooltip in the mint colour, the locked one marked; a piece without lines has no such block, and only the one with lines is marked in its slot")
	await _press("switch_language")
	await _mouse_move(OUTSIDE)
	await _mouse_move(at.call(blade))
	var zh_tip: PackedStringArray = texts.call(items._tt_affix)
	await _press("switch_language")
	await _mouse_move(OUTSIDE)
	await _mouse_move(at.call(blade))
	_check(I18n.current() == "en" and zh_tip == PackedStringArray(["后缀 · 命中率 +2%  [1–3]", "前缀 · 最大HP +27  [10–30]", "前缀 · 智力 +2  [2–6]  ·  已锁定"]) and texts.call(items._tt_affix) == shown,
		"AFFIX UI (Chinese): the lines and the locked mark follow the language, in both directions")
	# 物品栏第 4 行还锁着: 停上去是"怎么开"的提示框, 词条那一块跟着别的收起来; 回到那一件又出来
	var locked_slot := Inventory.Ref.bag("equipment", inv.open_rows * int(Inventory.TAB_GRID.x))
	await _mouse_move(at.call(locked_slot))
	var locked_tip: bool = tooltip.visible and items._tt_name.text == "Locked" and not items._tt_affix.visible
	await _mouse_move(at.call(blade))
	_check(locked_tip and items._tt_affix.visible and texts.call(items._tt_affix) == shown, "AFFIX UI: hovering a locked slot swaps the tooltip for the 'how to open' one with no line block in it; back on the piece the block is back")

	# ---- 铁匠铺的转换页
	await _press("toggle_inventory")
	var shop_ui: ShopUI = main.get_node("ShopUI")
	var town := game.place as PlaceMap
	var west := town.place_at(Vector2i(-1, 0))
	town.jump_to(west.cell)
	await _step(2)
	var smith := _npc_of(west, "Blacksmith")
	player.global_position = smith.global_position + Vector2(70.0, 50.0)
	await _step(2)
	game.open_shop("forge")
	await _step(2)
	var row_at := func(index: int) -> Vector2:
		shop_ui._scroll.scroll_vertical = maxi(0, index * 33 - 66)
		await _step(1)
		return shop_ui.row(index).get_global_rect().get_center()
	var hover_row := func(index: int) -> void:
		await _mouse_move(OUTSIDE)
		await _mouse_move(await row_at.call(index))
	var click_row := func(index: int) -> void:
		await _mouse_move(OUTSIDE)
		await _mouse_click(await row_at.call(index))
		await _step(1)
	var row_of := func(id: String) -> int:
		for i in shop_ui.row_count():
			if shop_ui.row(i).def.id == id:
				return i
		return -1
	# 空货单
	inv.stack_at(blade).affixes = []
	inv.changed.emit()
	await _step(1)
	await _mouse_click(shop_ui.tab_button(6).get_global_rect().get_center())
	await _step(1)
	var blanks := 0
	for r in inv.equipment_refs():
		if GearDB.can_roll_blank(inv.stack_at(r)):
			blanks += 1
	blanks -= 1   # 新加的斧子也能首次开启，下文单独统计。
	_check(blanks > 0 and shop_ui.tab() == ShopUI.Tab.REROLL and shop_ui.tab_button(6).text == "Reroll" and shop_ui.reroll_piece() == null and shop_ui.row_count() == blanks + 1
		and shop_ui.row(0).note_text().contains("Roll first affixes") and shop_ui.hint_text() == "Click: pick a piece of gear" and not shop_ui.ticket_button().is_visible_in_tree(),
		"AFFIX UI: eligible unrolled gear is listed when there are no existing lines")
	# 列表
	inv.stack_at(blade).affixes = blade_lines.duplicate(true)
	inv.add(ItemDB.item("falcon_ring"))
	var ring := _ref_of(inv, "falcon_ring")
	inv.stack_at(ring).affixes = [{"id": "mana", "value": 12}]
	inv.changed.emit()
	await _step(1)
	var bi: int = row_of.call("bell_axe")
	var ri: int = row_of.call("falcon_ring")
	_check(shop_ui.row_count() == blanks + 2 and bi == 0 and ri == 1 and shop_ui.row(0).name_text() == "Bellkeeper's Axe" and shop_ui.row(0).note_text() == "3 lines  ·  1 locked"
		and shop_ui.row(0).right_text() == "80 G + 2 Elemental Shard" and shop_ui.row(0).too_dear and shop_ui.row(1).name_text() == "Falcon Ring" and shop_ui.row(1).note_text() == "1 line"
		and shop_ui.row(1).right_text() == "60 G + 2 Elemental Shard" and shop_ui.row(1).too_dear,
		"AFFIX UI: the list names each piece with how many lines it carries and how many are locked, the price of a reroll on the right; with no shards in the bag every line is too dear")
	inv.add(ItemDB.item("element_shard"), 9)
	inv.changed.emit()
	await _step(1)
	var affordable: bool = not shop_ui.row(0).too_dear and not shop_ui.row(1).too_dear
	await hover_row.call(bi)
	_check(affordable and tooltip.visible and items._tt_affix.visible and texts.call(items._tt_affix) == shown and items._tt_price.text == "Cost  80 G + 2 Elemental Shard"
		and items._tt_hint.text == "Click: pick a piece of gear", "AFFIX UI: with the shards in the bag the lines are affordable; hovering one shows the piece's tooltip with its lines and the reroll's price")
	# 进到某一件的词条里
	await click_row.call(bi)
	_check(same.call(shop_ui.reroll_piece(), blade) and shop_ui.row_count() == 5 and shop_ui.row(0).name_text() == "Bellkeeper's Axe" and shop_ui.row(0).note_text() == "3 lines  ·  1 locked" and shop_ui.row(0).right_text() == "Back"
		and shop_ui.row(1).name_text() == "Suffix · Hit Rate +2%  [1–3]" and shop_ui.row(1).note_text() == "" and shop_ui.row(1).right_text() == "Lock" and shop_ui.row(2).name_text() == "Prefix · HP MAX +27  [10–30]" and shop_ui.row(2).right_text() == "Lock"
		and shop_ui.row(3).name_text() == "Prefix · Intelligence +2  [2–6]" and shop_ui.row(3).note_text() == "locked" and shop_ui.row(3).right_text() == "Unlock"
		and shop_ui.row(4).name_text() == "Reroll the unlocked lines" and shop_ui.row(4).note_text() == "2 of 3 lines" and shop_ui.row(4).right_text() == "80 G + 2 Elemental Shard" and not shop_ui.row(4).too_dear
		and shop_ui.hint_text() == "Click a line: lock / unlock it      Reroll: the unlocked lines change at random",
		"AFFIX UI: clicking a piece opens its lines - the piece on top (Back), one line each with Lock, the locked one marked and offering Unlock, and the Reroll line with how many of the lines change and the price")
	# 锁 / 解锁
	await click_row.call(1)
	var locked_one: bool = (inv.stack_at(blade).locked_affixes() == 2 and shop_ui.row(1).note_text() == "locked" and shop_ui.row(1).right_text() == "Unlock" and shop_ui.row(0).note_text() == "3 lines  ·  2 locked"
		and shop_ui.row(2).right_text() == "—" and shop_ui.row(4).note_text() == "1 of 3 line")
	await click_row.call(2)
	var still_free: bool = inv.stack_at(blade).locked_affixes() == 2 and shop_ui.row(2).right_text() == "—" and not bool(inv.stack_at(blade).affixes[1].get("locked", false))
	await click_row.call(1)
	var unlocked_again: bool = inv.stack_at(blade).locked_affixes() == 1 and shop_ui.row(1).right_text() == "Lock" and shop_ui.row(2).right_text() == "Lock" and shop_ui.row(4).note_text() == "2 of 3 lines"
	_check(locked_one and still_free and unlocked_again, "AFFIX UI: clicking a line locks it (the header counts it, and with the two locks taken the last free line offers a dash instead of Lock), clicking a locked one unlocks it")
	await hover_row.call(3)
	var line_tip: bool = tooltip.visible and texts.call(items._tt_affix) == shown and items._tt_price.text == "Cost  80 G + 2 Elemental Shard"
	await _mouse_move(OUTSIDE)
	_check(line_tip, "AFFIX UI: hovering a line shows the piece's tooltip the same way")
	await click_row.call(0)
	_check(shop_ui.reroll_piece() == null and shop_ui.row_count() == blanks + 2 and shop_ui.hint_text() == "Click: pick a piece of gear", "AFFIX UI: the top line goes back to the list")
	# 变换
	await click_row.call(bi)
	var gold0: int = inv.gold
	seed(8506)
	await click_row.call(4)
	var after: Array[Dictionary] = (inv.stack_at(blade).affixes as Array).duplicate(true)
	_check(same.call(shop_ui.reroll_piece(), blade) and shop_ui.status_text() == "Rerolled  ·  2 lines changed  ·  -80 G" and inv.gold == gold0 - 80 and inv.count_of("element_shard") == 7
		and after[2] == {"id": "wisdom", "value": 2, "locked": true} and after[0]["id"] != "hawk_eye" and after[1]["id"] != "vigor" and GearDB._stat_of(str(after[0]["id"])) != GearDB._stat_of(str(after[1]["id"]))
		and shop_ui.row(4).note_text() == "2 of 3 lines",
		"AFFIX UI: the Reroll line changes the unlocked lines for gold and shards - the status line says how many and what it cost - and the locked line is still there")
	# 全锁着(别的规则留下的存档): 没有能换的——钱和碎片都给够, 灰掉只因为一条也换不了
	inv.stack_at(blade).affixes = [{"id": "vigor", "value": 10, "locked": true}, {"id": "might", "value": 2, "locked": true}, {"id": "mana", "value": 3, "locked": true}]
	inv.gold = 10000
	inv.changed.emit()
	await _step(1)
	var full_locks: bool = shop_ui.row(4).note_text() == "0 of 3 lines" and shop_ui.row(4).too_dear and inv.can_afford(inv.affix_reroll_cost(blade))
	await click_row.call(4)
	var nothing: bool = shop_ui.status_text() == "Nothing to reroll" and inv.stack_at(blade).locked_affixes() == 3 and inv.gold == 10000
	# 钱不够 / 材料不够
	inv.stack_at(blade).affixes[1]["locked"] = false
	inv.gold = 0
	inv.changed.emit()
	await _step(1)
	var broke_rows: bool = shop_ui.row(4).too_dear and shop_ui.row(4).right_text() == "80 G + 2 Elemental Shard"
	await click_row.call(4)
	var no_gold: bool = shop_ui.status_text() == "Not enough gold"
	inv.gold = gold0
	inv.take_items("element_shard", 9)
	inv.changed.emit()
	await _step(1)
	await click_row.call(4)
	_check(full_locks and nothing and broke_rows and no_gold and shop_ui.status_text() == "Not enough Elemental Shard" and inv.gold == gold0
		and inv.stack_at(blade).affixes == [{"id": "vigor", "value": 10, "locked": true}, {"id": "might", "value": 2, "locked": false}, {"id": "mana", "value": 3, "locked": true}],
		"AFFIX UI: a piece with every line locked (other rules' save) offers nothing - 0 of 3 lines, the line greyed, 'Nothing to reroll'; without the gold or without the shards the price turns red and the status line names what is missing; the lines are untouched")
	# 一条的那一件: 锁不上; 换了一条(单数的那两句)
	await click_row.call(0)
	await click_row.call(ri)
	# 碎片在上面那一轮全拿走了: 这一把买不起; 补上就能换
	var one_line: bool = (same.call(shop_ui.reroll_piece(), ring) and shop_ui.row_count() == 3 and shop_ui.row(1).name_text().contains("MP MAX +12") and shop_ui.row(1).right_text() == "—"
		and shop_ui.row(2).name_text() == "Reroll the unlocked lines" and shop_ui.row(2).note_text() == "1 of 1 line" and shop_ui.row(2).right_text() == "60 G + 2 Elemental Shard" and shop_ui.row(2).too_dear)
	inv.add(ItemDB.item("element_shard"), 9)
	inv.changed.emit()
	await _step(1)
	var shards_back: bool = not shop_ui.row(2).too_dear
	var ring_gold: int = inv.gold
	seed(8507)
	await click_row.call(2)
	_check(one_line and shards_back and not bool(inv.stack_at(ring).affixes[0].get("locked", false)) and shop_ui.status_text() == "Rerolled  ·  1 line changed  ·  -60 G" and inv.gold == ring_gold - 60
		and inv.stack_at(ring).affixes.size() == 1 and str(inv.stack_at(ring).affixes[0]["id"]) != "mana",
		"AFFIX UI: a piece with one line cannot lock it (a dash; 1 of 1 line, the singular count); too dear without the shards and affordable once they are back, it rerolls for its own price - one line changed, the singular sentence")
	# 这一件没了: 回到列表; 换页再回来: 从列表开始
	inv.take(ring)
	await _step(1)
	var gone: bool = shop_ui.reroll_piece() == null and shop_ui.row_count() == blanks + 1 and shop_ui.hint_text() == "Click: pick a piece of gear"
	await click_row.call(0)
	await _mouse_click(shop_ui.tab_button(5).get_global_rect().get_center())
	await _step(1)
	await _mouse_click(shop_ui.tab_button(6).get_global_rect().get_center())
	await _step(1)
	_check(gone and shop_ui.tab() == ShopUI.Tab.REROLL and shop_ui.reroll_piece() == null and shop_ui.row_count() == blanks + 1, "AFFIX UI: the piece leaving the bag while its lines are open drops back to the list; leaving the page and coming back starts at the list again")

	# ---- 中文
	inv.add_gold(1000)
	await click_row.call(bi)
	await _press("switch_language")
	await _step(2)
	var bl: ItemStack = inv.stack_at(blade)
	var zh_page: bool = (shop_ui.tab_button(6).text == "转换" and shop_ui.row(0).note_text() == "3 条  ·  2 条锁着" and shop_ui.row(0).right_text() == "返回"
		and shop_ui.row(1).name_text() == GearDB.affix_caption(bl.affixes[0], bl.def) and shop_ui.row(1).note_text() == "已锁定" and shop_ui.row(1).right_text() == "解锁"
		and shop_ui.row(2).right_text() == "—" and shop_ui.row(4).name_text() == "转换没锁的几条" and shop_ui.row(4).note_text() == "1 / 3 条" and shop_ui.row(4).right_text() == "80 G + 2 元素碎片"
		and shop_ui.hint_text() == "左键点一条: 锁定 / 解开      转换: 没锁的几条随机换掉")
	var zh_gold: int = inv.gold
	seed(8508)
	await click_row.call(4)
	var zh_done: bool = shop_ui.status_text() == "转换了  ·  1 条换了  ·  -80 G" and inv.gold == zh_gold - 80
	await _mouse_click(shop_ui.tab_button(6).get_global_rect().get_center())   # 点着当前的页签: 不换页, 还在这一件的词条里
	var zh_stays: bool = same.call(shop_ui.reroll_piece(), blade)
	await click_row.call(0)
	await _press("switch_language")
	await _step(2)
	var back_en: bool = shop_ui.tab_button(6).text == "Reroll" and shop_ui.row(0).note_text() == "3 lines  ·  2 locked" and I18n.current() == "en"
	# 关了商店再开(界面的关闭 / Esc / 走出店员的范围 / 换地点, 都走 Game.close_shop → closed_by_game): 再进转换页从列表开始
	await click_row.call(bi)
	shop_ui.close()
	await _step(1)
	var shut: bool = not shop_ui.is_open() and game.shop == null and shop_ui.reroll_piece() == null   # 关了之后正看着的那一件也清掉
	game.open_shop("forge")
	await _step(2)
	await _mouse_click(shop_ui.tab_button(6).get_global_rect().get_center())
	await _step(1)
	var reopened: bool = shut and shop_ui.reroll_piece() == null and shop_ui.row_count() == blanks + 1 and shop_ui.hint_text() == "Click: pick a piece of gear"
	# 正看着的那一件词条没了(比如换了一件一样的进来): 回到列表, 列表里也没有它
	await click_row.call(bi)
	var kept_lines := (inv.stack_at(blade).affixes as Array).duplicate(true)
	inv.stack_at(blade).affixes = []
	inv.stack_at(blade).quality = 100
	inv.changed.emit()
	await _step(1)
	var emptied: bool = shop_ui.reroll_piece() == null and shop_ui.row_count() == blanks and row_of.call("bell_axe") == -1
	inv.stack_at(blade).affixes.clear()
	(inv.stack_at(blade).affixes as Array).assign(kept_lines)
	_check(back_en and reopened and emptied, "AFFIX UI: back in English the page reads as before; a shop closed and opened again starts the page at the list; a piece whose lines are gone while open cannot be rolled again when it already has quality")
	_check(zh_page and zh_done and zh_stays,
		"AFFIX UI (Chinese): the page, the counts, Lock / Unlock / locked, the Reroll line, the hint and the status sentence are all in Chinese; clicking the page's own tab stays where it is")
	await _drop(main)

	# ---- 截图脚本要能编译(同任务 80 ~ 84)
	var capture_broken: String = _capture_compiles()
	_check(capture_broken == "", "CAPTURE SCRIPT: tests/capture.gd, capture_base.gd and every file under tests/shots/ compile - the screenshot suite needs them (a merge that breaks one is caught here, not at the next capture)")
