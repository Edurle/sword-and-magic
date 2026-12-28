extends "res://tests/harness.gd"
## 测试的主题之一: 道具 / 消耗品 / 物品栏 / 装备的进阶(耐久、强化、分解、套装)/ 掉落 / 可破坏物。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

# ---------------------------------------------------------------- 道具配置
## data/items.json 能读出来, 而且每一项都写得对; 写错的地方 ItemDB 会报出来
func _test_items_config() -> void:
	ItemDB.ensure_loaded()
	_check(ItemDB.errors.is_empty(), "CONFIG: items.json loads without errors  %s" % str(ItemDB.errors))
	var ids := ItemDB.ids()
	_check(ids.size() >= 20, "CONFIG: the database holds the configured items (%d)" % ids.size())
	var same := true
	var fields_ok := true
	var slots_used := {}
	var rarities_used := {}
	for id in ids:
		var def := ItemDB.item(id)
		same = same and ItemDB.item(def.id) == def
		# 图标: 普通路径是那张图, 带 # 的是从掉落图上裁出来的那一块(任务 44), 都走 UiKit.icon
		fields_ok = fields_ok and def.display_name != "" and ItemDB.has_rarity(def.rarity) and UiKit.icon(def.icon) is Texture2D
		rarities_used[def.rarity] = true
		for k in def.stats:
			fields_ok = fields_ok and ItemDB.STAT_INFO.has(k)
		match def.type:
			ItemDef.Type.EQUIPMENT:
				fields_ok = fields_ok and ItemDB.has_slot(def.slot) and def.max_stack == 1 and not def.stats.is_empty()
				slots_used[def.slot] = true
			ItemDef.Type.CONSUMABLE:
				fields_ok = fields_ok and not def.effect.is_empty() and def.max_stack > 1
			ItemDef.Type.MATERIAL:
				fields_ok = fields_ok and def.effect.is_empty() and def.stats.is_empty() and def.max_stack > 1
	_check(same, "CONFIG: item ids are unique (an id always returns the same item)")
	_check(fields_ok, "CONFIG: every item has a name, a rarity, a loadable icon and the fields its type needs")
	_check(slots_used.size() == ItemDB.slots().size(), "CONFIG: there is gear for every slot (%d of %d)" % [slots_used.size(), ItemDB.slots().size()])
	_check(rarities_used.size() == ItemDB.rarities().size(), "CONFIG: every rarity is used at least once (%d of %d)" % [rarities_used.size(), ItemDB.rarities().size()])
	_check(ItemDB.tabs().size() == ItemDB.TYPE_NAMES.size(), "CONFIG: the inventory has one tab per item type")
	_check(ItemDB.format_stat("atk", 12.0) == "+12" and ItemDB.format_stat("move_speed", -2.0) == "-2%", "CONFIG: stats print as +12 / -2%")
	_check(ItemDB.describe_effect({"hp_pct": 30.0}) == "Restores 30% of HP MAX"
		and ItemDB.describe_effect({"hp": 50.0, "hp_pct": 10.0}) == "Restores 50 HP · Restores 10% of HP MAX", "CONFIG: effects have display text")
	# 纸娃娃的布局: 配置里的每个部位在纸上正好有一个格子
	var ui_script: GDScript = load("res://scripts/item_ui.gd")
	var layout: Array = []
	for group: Array in [ui_script.DOLL_LEFT, ui_script.DOLL_TOP, ui_script.DOLL_RIGHT, ui_script.DOLL_BOTTOM]:
		layout.append_array(group)
	var placed := {}
	for slot in ItemDB.slots():
		placed[slot["id"]] = 0
	var once := layout.size() == ItemDB.slots().size()
	for id in layout:
		if placed.has(id):
			placed[id] += 1
		else:
			once = false
	for n in placed.values():
		once = once and n == 1
	_check(once, "PAPER DOLL: every slot of the config has exactly one slot on the paper doll")
	# 开局礼包
	var kit := ItemDB.starter()
	var kit_ok: bool = not kit.get("equipped", {}).is_empty() and not kit.get("bag", []).is_empty() and not kit.get("quick", []).is_empty()
	for slot in kit.get("equipped", {}):
		var def := ItemDB.item(str(kit.equipped[slot]))
		kit_ok = kit_ok and def != null and def.slot == slot
	for entry in kit.get("bag", []):
		kit_ok = kit_ok and ItemDB.has(str(entry.get("id", ""))) and int(entry.get("count", 1)) > 0
	for entry in kit.get("quick", []):
		kit_ok = kit_ok and ItemDB.item(str(entry.get("id", ""))).type == ItemDef.Type.CONSUMABLE
	_check(kit_ok, "CONFIG: the starter kit refers to real items (gear on its own slot, only consumables on the quick bar)")

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	ItemDB._reset()
	ItemDB._parse({
		"slots": [{"id": "weapon", "name": "Weapon"}],
		"rarities": [{"id": "common", "name": "Common", "color": "#ffffff"}],
		"tabs": [{"id": "equipment", "name": "Gear"}, {"id": "consumable", "name": "Potions"}, {"id": "material", "name": "Materials"}],
		"items": [
			{"id": "ok_sword", "name": "OK Sword", "type": "equipment", "slot": "weapon", "level": 1, "rarity": "common", "icon": "res://icon.svg", "stats": {"atk": 3}},
			{"id": "ok_sword", "name": "Duplicate", "type": "material", "rarity": "common", "icon": "res://icon.svg"},
			{"id": "no_icon", "name": "No Icon", "type": "material", "rarity": "common", "icon": "res://assets/icons/missing.png"},
			{"id": "bad_slot", "name": "Bad Slot", "type": "equipment", "slot": "hat", "level": 1, "rarity": "common", "icon": "res://icon.svg"},
			{"id": "bad_stat", "name": "Bad Stat", "type": "equipment", "slot": "weapon", "level": 1, "rarity": "common", "icon": "res://icon.svg", "stats": {"luck": 1}},
			{"id": "no_level", "name": "No Level", "type": "equipment", "slot": "weapon", "rarity": "common", "icon": "res://icon.svg", "stats": {"atk": 3}},
			{"id": "no_effect", "name": "No Effect", "type": "consumable", "rarity": "epic", "icon": "res://icon.svg"},
			{"id": "bad_type", "name": "Bad Type", "type": "potion", "rarity": "common", "icon": "res://icon.svg"},
		],
		"starter": {"equipped": {"weapon": "no_icon"}, "bag": [{"id": "missing", "count": 2}], "quick": [{"id": "ok_sword"}]},
	})
	ItemDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := ItemDB.errors
	_check(ItemDB.ids().size() == 6 and ItemDB.has("ok_sword") and not ItemDB.has("bad_type"), "VALIDATION: a broken config is reported instead of crashing")
	_check(bad.size() == 11 and str(bad).contains("重复") and str(bad).contains("level"), "VALIDATION: all %d problems in the broken config are reported (expected 11)  %s" % [bad.size(), str(bad)])
	_check(ItemDB.item("no_level").level == 1, "VALIDATION: gear without a level still gets a usable level (1)")
	# 重新读真正的配置
	ItemDB._reset()
	ItemDB.ensure_loaded()
	_check(ItemDB.errors.is_empty() and ItemDB.ids().size() == ids.size(), "VALIDATION: the real config loads again after the broken one")
	# 价格 / 属性的值 / 字段名写错了、快捷栏给多了: 都报出来, 坏的按能用的算(负的价格按 0、坏的属性不收、多的个数按堆叠上限、多的项不放)
	ItemDB._reset()
	ItemDB._parse({
		"slots": [{"id": "weapon", "name": "Weapon"}],
		"rarities": [{"id": "common", "name": "Common", "color": "#ffffff"}],
		"tabs": [{"id": "equipment", "name": "Gear"}, {"id": "consumable", "name": "Potions"}, {"id": "material", "name": "Materials"}],
		"items": [
			{"id": "neg_price", "name": "Neg Price", "type": "material", "rarity": "common", "icon": "res://icon.svg", "price": -5},
			{"id": "typo_price", "name": "Typo Price", "type": "material", "rarity": "common", "icon": "res://icon.svg", "prize": 5},
			{"id": "word_stat", "name": "Word Stat", "type": "equipment", "slot": "weapon", "level": 1, "rarity": "common", "icon": "res://icon.svg", "stats": {"atk": "many", "def": 2}},
			{"id": "slot_on_potion", "name": "Slot On Potion", "type": "consumable", "rarity": "common", "icon": "res://icon.svg", "slot": "weapon", "effect": {"hp": 10}},
			{"id": "tiny_stack", "name": "Tiny Stack", "type": "consumable", "rarity": "common", "icon": "res://icon.svg", "max_stack": 3, "effect": {"hp": 10}},
			{"id": "pill", "name": "Pill", "type": "consumable", "rarity": "common", "icon": "res://icon.svg", "effect": {"mp": 10}},
		],
		"starter": {"equipped": {}, "bag": [], "quick": [{"id": "tiny_stack", "count": 9}, {"id": "pill"}, {"id": "pill"}, {"id": "pill"}, {"id": "pill"}, {"id": "pill"}, {"id": "pill"}, {"id": "pill"}]},
	})
	ItemDB._loaded = true
	var faults := ItemDB.errors
	var kit_inv := Inventory.new()
	kit_inv.apply_starter(ItemDB.starter())
	_check(faults.size() == 6 and _reports(faults, "道具 'neg_price': price 要是一个 >= 0 的整数") and ItemDB.item("neg_price").price == 0
		and _reports(faults, "道具 'typo_price' 里有不认识的字段 'prize'") and _reports(faults, "道具 'word_stat': 属性 'atk' 的值要是一个数")
		and ItemDB.item("word_stat").stats == {"def": 2.0} and _reports(faults, "道具 'slot_on_potion' 里有不认识的字段 'slot'"),
		"VALIDATION: a negative price, a misspelt field, a stat whose value is not a number and a field of the wrong type are each reported; the price falls back to 0 and the broken stat is left out  [%d] %s" % [faults.size(), str(faults)])
	_check(_reports(faults, "开局礼包: 快捷栏里 'tiny_stack' 给了 9 个, 一格最多放 3 个") and _reports(faults, "开局礼包: 快捷栏只有 6 格, starter.quick 写了 8 项")
		and kit_inv.stack_at(Inventory.Ref.quick(0)).count == 3 and kit_inv.stack_at(Inventory.Ref.quick(5)) != null,
		"VALIDATION: the starter kit's quick bar takes no more of an item than one stack holds and no more entries than it has slots - both are reported and the surplus is not handed out")
	ItemDB._reset()
	ItemDB.ensure_loaded()
	_check(ItemDB.errors.is_empty() and ItemDB.ids().size() == ids.size(), "VALIDATION: the real config loads again after that one")

# ---------------------------------------------------------------- 消耗品的效果: 配置
## 消耗品 effect 里新多的几种(items.json: mp / mp_pct / buff / cure / immunity / sp / learn)和技能重置的花费(skills.json 的 reset):
## 读出来的值、提示框里那一句; 写坏了每一处都报出来, 坏的那一样不收、别的一样照收; 技能书要教的技能在不在、带增益的药水跟技能重不重名(技能表读完了查)
func _test_consumables_config() -> void:
	ItemDB.ensure_loaded()
	SkillDB.ensure_loaded()
	var item_ids := ItemDB.ids()
	var skill_ids := SkillDB.ids()
	var small := ItemDB.item("potion_mp_small")
	var large := ItemDB.item("potion_mp_large")
	_check(small.effect == {"mp_pct": 30.0} and large.effect == {"mp_pct": 60.0} and small.cooldown == 5.0 and large.cooldown == 8.0 and small.price == 20 and large.price == 90
		and ItemDB.item("potion_cure").effect == {"cure": "all"} and ItemDB.item("potion_antidote").effect == {"cure": "poison"}
		and ItemDB.item("prism_immunity").effect == {"cure": "all", "immunity": 10.0} and ItemDB.item("prism_immunity").cooldown == 30.0
		and ItemDB.item("book_sp").effect == {"sp": 5.0} and ItemDB.item("book_rising").effect == {"learn": "rising_slash"},
		"EFFECT CONFIG: the MP potions, the cures, the immunity prism, the SP tome and the skill manual read as written")
	_check(ItemDB.item("tonic_strength").effect == {"buff": {"name": "Strength Tonic", "time": 60.0, "stats": {"str": 20.0}, "armor": false}}
		and ItemDB.item("tonic_keen").effect == {"buff": {"name": "Keen-Eye Tonic", "time": 60.0, "stats": {"crit": 10.0, "mcrit": 10.0}, "armor": false}}
		and ItemDB.item("tonic_ironhide").effect == {"buff": {"name": "Ironhide Tonic", "time": 10.0, "stats": {"def": 15.0}, "armor": true}}
		and ItemDB.item("tonic_ironhide").cooldown == 30.0 and ItemDB.item("tonic_strength").cooldown == 0.0,
		"EFFECT CONFIG: buff tonics carry their duration, their stat bonuses and the armor; a buff without a name of its own is named after its item")

	# 提示框里那一句
	_check(ItemDB.describe_effect({"mp_pct": 30.0}) == "Restores 30% of MP MAX" and ItemDB.describe_effect({"mp": 40.0}) == "Restores 40 MP"
		and ItemDB.describe_effect({"hp_pct": 30.0, "mp_pct": 30.0, "cure": "all"}) == "Restores 30% of HP MAX · Restores 30% of MP MAX · Removes all ailments",
		"EFFECT TEXT: restoring MP reads like restoring HP; several effects are joined with a dot")
	_check(ItemDB.describe_effect({"buff": {"name": "Strength Tonic", "time": 60.0, "stats": {"str": 20.0}, "armor": false}}) == "Strength +20 for 60 s"
		and ItemDB.describe_effect({"buff": {"name": "X", "time": 10.0, "stats": {"def": 15.0}, "armor": true}}) == "Physical Defense +15 · Super Armor for 10 s"
		and ItemDB.describe_effect({"buff": {"name": "X", "time": 90.0, "stats": {"crit": 10.0, "mcrit": 10.0}, "armor": false}}) == "Physical Critical Rate +10% · Magic Critical Rate +10% for 90 s"
		and ItemDB.describe_effect({"buff": {"name": "X", "time": 3.0, "stats": {}, "armor": true}}) == "Super Armor for 3 s",
		"EFFECT TEXT: a buff lists its stat bonuses, the armor and how long it lasts")
	_check(ItemDB.describe_effect({"cure": "all"}) == "Removes all ailments" and ItemDB.describe_effect({"cure": "poison"}) == "Removes Poison"
		and ItemDB.describe_effect({"cure": "all", "immunity": 10.0}) == "Removes all ailments · Immune to ailments for 10 s"
		and ItemDB.describe_effect({"sp": 5.0}) == "Grants 5 SP" and ItemDB.describe_effect({"learn": "rising_slash"}) == "Learn Rising Slash Lv.1"
		and ItemDB.describe_effect({}) == "" and ItemDB.describe_effect({"cure": "nope", "learn": "nope"}) == "",
		"EFFECT TEXT: curing, immunity, SP and skill manuals; what the tables do not know (a broken config, already reported) is left out")
	I18n.set_locale("zh_CN")
	var zh: String = ItemDB.describe_effect({"mp_pct": 30.0, "cure": "all", "immunity": 10.0})
	I18n.set_locale("en")
	_check(zh == "回复最大MP的 30% · 解除所有异常状态 · 10 秒内免疫异常状态" and ItemDB.describe_effect({"mp_pct": 30.0}) == "Restores 30% of MP MAX",
		"EFFECT TEXT: the sentences are translated (Chinese here); switching back restores the English")

	# 写坏了: 每一处报一条, 坏的那一样不收、别的一样照收(直接喂一份, 不动真正的配置文件)
	var potion := func(id: String, effect: Dictionary) -> Dictionary:
		return {"id": id, "name": id.capitalize(), "type": "consumable", "rarity": "common", "icon": "res://icon.svg", "effect": effect}
	ItemDB._reset()
	ItemDB._parse({
		"slots": [{"id": "weapon", "name": "Weapon"}],
		"rarities": [{"id": "common", "name": "Common", "color": "#ffffff"}],
		"tabs": [{"id": "equipment", "name": "Gear"}, {"id": "consumable", "name": "Potions"}, {"id": "material", "name": "Materials"}],
		"items": [
			potion.call("e_neg", {"hp": -5}), potion.call("e_text", {"mp_pct": "30"}), potion.call("e_bool", {"mp": true}), potion.call("e_zero", {"immunity": 0}),
			potion.call("e_frac", {"expand": 1.5}), potion.call("e_zero_sp", {"sp": 0}),
			potion.call("e_buff_num", {"buff": 60}), potion.call("e_buff_empty", {"buff": {}}), potion.call("e_buff_no_stats", {"buff": {"time": 30}}),
			potion.call("e_buff_no_time", {"buff": {"stats": {"atk": 5}}}), potion.call("e_buff_bad_time", {"buff": {"time": -1, "stats": {"atk": 5}}}),
			potion.call("e_buff_bad_stat", {"buff": {"time": 30, "stats": {"luck": 1}}}), potion.call("e_buff_neg_stat", {"buff": {"time": 30, "stats": {"atk": -1}}}),
			potion.call("e_buff_bad_armor", {"buff": {"time": 30, "stats": {"atk": 5}, "armor": "yes"}}), potion.call("e_buff_extra", {"buff": {"time": 30, "stats": {"atk": 5}, "luck": 1}}),
			potion.call("e_buff_bad_name", {"buff": {"name": "", "time": 30, "stats": {"atk": 5}}}), potion.call("e_buff_name_num", {"buff": {"name": 7, "time": 30, "stats": {"atk": 5}}}),
			potion.call("e_buff_stats_list", {"buff": {"time": 30, "stats": [1, 2]}}),
			potion.call("e_cure", {"cure": "nope"}), potion.call("e_cure_num", {"cure": 5}), potion.call("e_learn_empty", {"learn": ""}), potion.call("e_learn_num", {"learn": 5}),
			potion.call("e_unknown", {"flying": 1}), potion.call("e_mixed", {"hp": -5, "mp_pct": 30, "cure": "poison", "flying": 1}),
			potion.call("e_armor_only", {"buff": {"time": 5, "armor": true}}), potion.call("e_noname", {"buff": {"time": 5, "stats": {"atk": 5}}}),
		],
	})
	ItemDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := ItemDB.errors
	_check(ItemDB.ids().size() == 26 and bad.size() == 26 and _reports(bad, "道具 'e_neg' 的 effect.hp 要是一个大于 0 的数: '-5'")
		and _reports(bad, "道具 'e_text' 的 effect.mp_pct 要是一个大于 0 的数: '30'") and _reports(bad, "道具 'e_bool' 的 effect.mp 要是一个大于 0 的数: 'true'")
		and _reports(bad, "道具 'e_zero' 的 effect.immunity 要是一个大于 0 的数: '0'") and _reports(bad, "道具 'e_frac' 的 effect.expand 要是一个 >= 1 的整数: '1.5'")
		and _reports(bad, "道具 'e_zero_sp' 的 effect.sp 要是一个 >= 1 的整数: '0'"),
		"EFFECT VALIDATION: amounts have to be numbers above 0 and rows / SP whole numbers >= 1 (negative, text, a boolean, zero and a fraction are each reported; expected 26 problems)  %s" % str(bad))
	_check(_reports(bad, "道具 'e_buff_num' 的 effect.buff 要是一个对象")
		and _reports(bad, "道具 'e_buff_empty' 的 effect.buff 的 time 要是一个大于 0 的数(持续几秒): '<null>'")
		and _reports(bad, "道具 'e_buff_empty' 的 effect.buff 要有 stats(属性加成)、armor(霸体)、shield(护盾)或者 attack_element(属性攻击), 不然喝了什么也不发生")
		and _reports(bad, "道具 'e_buff_no_stats' 的 effect.buff 要有 stats(属性加成)、armor(霸体)、shield(护盾)或者 attack_element(属性攻击), 不然喝了什么也不发生")
		and _reports(bad, "道具 'e_buff_no_time' 的 effect.buff 的 time 要是一个大于 0 的数(持续几秒): '<null>'")
		and _reports(bad, "道具 'e_buff_bad_time' 的 effect.buff 的 time 要是一个大于 0 的数(持续几秒): '-1'")
		and _reports(bad, "道具 'e_buff_bad_stat' 的 effect.buff 的 stats 里不认识的属性 / 不是大于 0 的数: 'luck'")
		and _reports(bad, "道具 'e_buff_neg_stat' 的 effect.buff 的 stats 里不认识的属性 / 不是大于 0 的数: 'atk'")
		and _reports(bad, "道具 'e_buff_bad_armor' 的 effect.buff 的 armor 要是 true / false(这段时间霸体)")
		and _reports(bad, "道具 'e_buff_extra' 的 effect.buff 里有不认识的字段 'luck'")
		and _reports(bad, "道具 'e_buff_bad_name' 的 effect.buff 要有 name(增益的名字, 英文原文, 翻译键)")
		and _reports(bad, "道具 'e_buff_name_num' 的 effect.buff 要有 name(增益的名字, 英文原文, 翻译键)")
		and _reports(bad, "道具 'e_buff_stats_list' 的 effect.buff 的 stats 要是一个对象(属性加成)"),
		"EFFECT VALIDATION: a buff needs a duration and stats or armor - an object, an unknown key, a bad duration, an unknown or negative stat, stats that are not an object, armor that is not true / false and an empty or non-text name are each reported")
	_check(_reports(bad, "道具 'e_cure' 的 effect.cure 只能是 all(解除所有异常状态)或者异常状态里的一种: 'nope'")
		and _reports(bad, "道具 'e_cure_num' 的 effect.cure 只能是 all(解除所有异常状态)或者异常状态里的一种: '5'")
		and _reports(bad, "道具 'e_learn_empty' 的 effect.learn 要是一个技能的 id: ''") and _reports(bad, "道具 'e_learn_num' 的 effect.learn 要是一个技能的 id: '5'")
		and _reports(bad, "道具 'e_unknown' 的 effect 里有不认识的效果 'flying'") and _reports(bad, "道具 'e_mixed' 的 effect.hp 要是一个大于 0 的数: '-5'")
		and _reports(bad, "道具 'e_mixed' 的 effect 里有不认识的效果 'flying'"),
		"EFFECT VALIDATION: cure has to name an ailment or all, learn a skill id; an unknown effect is reported")
	_check(ItemDB.item("e_mixed").effect == {"mp_pct": 30.0, "cure": "poison"}
		and ItemDB.item("e_armor_only").effect == {"buff": {"name": "E Armor Only", "time": 5.0, "stats": {}, "armor": true}}
		and ItemDB.item("e_noname").effect == {"buff": {"name": "E Noname", "time": 5.0, "stats": {"atk": 5.0}, "armor": false}}
		and ItemDB.item("e_buff_extra").effect == {"buff": {"name": "E Buff Extra", "time": 30.0, "stats": {"atk": 5.0}, "armor": false}}
		and not ItemDB.item("e_neg").effect.has("hp") and not ItemDB.item("e_buff_bad_armor").effect.has("buff") and not ItemDB.item("e_buff_bad_stat").effect.has("buff")
		and ItemDB.item("e_learn_empty").effect.is_empty() and ItemDB.item("e_cure").effect.is_empty(),
		"EFFECT VALIDATION: what was written well is kept and what was not is left out - the rest of the item is still there, a broken buff is not")

	# 技能重置的花费(skills.json 的 reset): 第一次免费, 之后一次比一次贵, 封顶
	_check(SkillDB.reset_cost(0) == 0 and SkillDB.reset_cost(1) == 200 and SkillDB.reset_cost(2) == 400 and SkillDB.reset_cost(9) == 1800
		and SkillDB.reset_cost(10) == 2000 and SkillDB.reset_cost(11) == 2000 and SkillDB.reset_cost(50) == 2000 and SkillDB.reset_cost(-3) == 0,
		"RESET COST: the first reset is free, every further one costs 200 G more (200, 400, ... 1800, 2000), and it stops at 2000 G")
	_check(SkillDB.book_errors().is_empty() and SkillDB.errors.is_empty(), "RESET COST / BOOKS: the real configs agree - every skill manual's skill exists and no tonic shares a skill's id")
	# 规则写坏了: 报出来, 写坏的那一项当没写; 整块不能用的 = 重置不要钱
	var feed := func(reset) -> void:
		var data := {"basic": {"ground": [{}], "air": {}}, "skills": [{"id": "s", "name": "S", "type": "passive", "icon": "res://icon.svg", "pos": [0, 0], "stats": {"atk": 1}}]}
		if reset != null:
			data["reset"] = reset
		SkillDB._reset()
		SkillDB._parse(data)
		SkillDB._loaded = true
	feed.call(null)
	_check(SkillDB.errors.is_empty() and SkillDB.reset_cost(0) == 0 and SkillDB.reset_cost(7) == 0, "RESET COST: without a rule resetting is free")
	feed.call("cheap")
	_check(SkillDB.errors.size() == 1 and _reports(SkillDB.errors, "reset 不是一个对象") and SkillDB.reset_cost(3) == 0, "RESET COST: a rule that is not an object is reported and means free")
	feed.call({"step": 100})
	_check(SkillDB.errors.size() == 1 and _reports(SkillDB.errors, "reset 要有 base(>= 0 的整数): '<null>'") and SkillDB.reset_cost(3) == 0, "RESET COST: a rule without base is no rule")
	feed.call({"base": -5})
	_check(SkillDB.errors.size() == 1 and _reports(SkillDB.errors, "reset 要有 base(>= 0 的整数): '-5'") and SkillDB.reset_cost(3) == 0, "RESET COST: a negative base is reported and means free")
	feed.call({"base": 100.5})
	_check(SkillDB.errors.size() == 1 and _reports(SkillDB.errors, "reset 要有 base(>= 0 的整数): '100.5'"), "RESET COST: a base that is not a whole number is reported")
	feed.call({"base": 100, "step": -1, "cap": "x", "tax": 5})
	_check(SkillDB.errors.size() == 3 and _reports(SkillDB.errors, "reset.step 要是一个 >= 0 的整数: '-1'") and _reports(SkillDB.errors, "reset.cap 要是一个 >= 0 的整数: 'x'")
		and _reports(SkillDB.errors, "reset 里有不认识的字段 'tax'") and SkillDB.reset_cost(0) == 0 and SkillDB.reset_cost(1) == 100 and SkillDB.reset_cost(9) == 100,
		"RESET COST: a broken step / cap / unknown key is reported and left out - the base still works, the price stays the same")
	feed.call({"base": 100, "step": 50, "cap": 120})
	_check(SkillDB.errors.is_empty() and SkillDB.reset_cost(0) == 0 and SkillDB.reset_cost(1) == 100 and SkillDB.reset_cost(2) == 120 and SkillDB.reset_cost(9) == 120,
		"RESET COST: the price climbs by the step and stops at the cap")
	feed.call({"base": 100})
	_check(SkillDB.errors.is_empty() and SkillDB.reset_cost(0) == 0 and SkillDB.reset_cost(1) == 100 and SkillDB.reset_cost(9) == 100, "RESET COST: without a step every reset costs the base")
	feed.call({"base": 0})
	_check(SkillDB.errors.is_empty() and SkillDB.reset_cost(1) == 0 and SkillDB.reset_cost(9) == 0, "RESET COST: a base of 0 makes every reset free")
	feed.call({"base": 100, "step": 0, "cap": 0})
	_check(SkillDB.errors.is_empty() and SkillDB.reset_cost(1) == 0 and SkillDB.reset_cost(9) == 0, "RESET COST: a step of 0 and a cap of 0 are legal numbers - capped at 0 everything is free")

	# 技能书要教的技能不在表里、带增益的药水和技能重名: 道具表读的时候不能反过来问技能表, 所以技能表读完了在这里查
	SkillDB._reset()
	ItemDB._reset()
	ItemDB._parse({
		"slots": [{"id": "weapon", "name": "Weapon"}],
		"rarities": [{"id": "common", "name": "Common", "color": "#ffffff"}],
		"tabs": [{"id": "equipment", "name": "Gear"}, {"id": "consumable", "name": "Potions"}, {"id": "material", "name": "Materials"}],
		"items": [
			potion.call("t_manual", {"learn": "rising_slash"}),
			potion.call("t_book_bad", {"learn": "nope"}),
			potion.call("t_book_bad2", {"learn": "nope2"}),
			potion.call("t_tonic", {"buff": {"time": 5, "stats": {"atk": 1}}}),
			potion.call("war_cry", {"buff": {"time": 5, "stats": {"atk": 1}}}),
			potion.call("rising_slash", {"sp": 1}),
			potion.call("basic_mastery", {"hp": 10}),
		],
	})
	ItemDB._loaded = true
	SkillDB.quiet = true   # 这三处是故意写坏的: 不往日志里打警告
	SkillDB.ensure_loaded()
	SkillDB.quiet = false
	_check(ItemDB.errors.is_empty() and SkillDB.errors.size() == 3 and SkillDB.book_errors().size() == 3
		and _reports(SkillDB.errors, "道具 't_book_bad' 是技能书, 可 skills.json 里没有它要教的技能 'nope'")
		and _reports(SkillDB.errors, "道具 't_book_bad2' 是技能书, 可 skills.json 里没有它要教的技能 'nope2'")
		and _reports(SkillDB.errors, "带增益的药水 'war_cry' 和一个技能重名: 两边的增益记在同一本账上, 会互相顶掉")
		and SkillDB.has("war_cry") and ItemDB.has("t_manual"),
		"SKILL CONFIG: read together with the item table, the skill table reports every manual whose skill does not exist and a tonic named like a skill (a buff and a skill's buff share one ledger) - a same-named item without a buff is fine")
	# 重新读真正的配置
	ItemDB._reset()
	SkillDB._reset()
	ItemDB.ensure_loaded()
	SkillDB.ensure_loaded()
	_check(ItemDB.errors.is_empty() and SkillDB.errors.is_empty() and ItemDB.ids() == item_ids and SkillDB.ids() == skill_ids,
		"EFFECT CONFIG: the real configs load again after the broken ones")

# ---------------------------------------------------------------- 物品栏的规则
## Inventory 是纯数据: 分页 / 堆叠 / 两个格子之间挪动 / 穿脱 / 消耗 / 冷却 / 整理, 不依赖场景
func _test_inventory() -> void:
	var potion := ItemDB.item("potion_hp_small")
	var large := ItemDB.item("potion_hp_large")
	var sword := ItemDB.item("iron_sword")
	var training := ItemDB.item("training_sword")
	var ring := ItemDB.item("copper_ring")
	var jelly := ItemDB.item("slime_jelly")

	# 堆叠: 同种物品并成一格, 到了上限另开一格; 放不下的返回剩下的个数
	potion.max_stack = 3
	var inv := Inventory.new()
	_check(inv.add(potion, 7) == 0 and _counts(inv, "consumable") == [3, 3, 1], "ADD: stackable items share a slot and split at max_stack  %s" % [_counts(inv, "consumable")])
	potion.max_stack = ItemDB.DEFAULT_STACK
	_check(inv.add(potion, 5) == 0 and _counts(inv, "consumable") == [8, 3, 1], "ADD: more of the same go into the stacks that have room")
	inv = Inventory.new()
	_check(inv.add(jelly, 18 * 999 + 5) == 5 and inv.count_of("slime_jelly") == 18 * 999, "ADD: what does not fit stays out (the leftover is returned; 3 rows of 6 slots are open)")
	_check(inv.add(jelly, 1) == 1 and inv.add(sword) == 0 and inv.count_of("iron_sword") == 1, "ADD: a full tab refuses more, each type has its own tab")

	# 能放什么
	_check(not inv.accepts(Inventory.Ref.bag("material", 0), potion) and inv.accepts(Inventory.Ref.bag("consumable", 0), potion), "ACCEPT: each tab takes only its own type")
	_check(inv.accepts(Inventory.Ref.equip("ring"), ring) and not inv.accepts(Inventory.Ref.equip("weapon"), ring) and not inv.accepts(Inventory.Ref.equip("ring"), potion), "ACCEPT: an equipment slot takes only gear for that slot")
	_check(inv.accepts(Inventory.Ref.quick(0), potion) and not inv.accepts(Inventory.Ref.quick(0), sword), "ACCEPT: the quick bar takes only consumables")
	_check(not inv.accepts(Inventory.Ref.bag("equipment", 99), sword) and not inv.accepts(Inventory.Ref.equip("nose"), sword) and inv.stack_at(Inventory.Ref.bag("equipment", 99)) == null, "ACCEPT: slots that do not exist take nothing")

	# 两个格子之间: 挪到空格 / 合并 / 挪一部分 / 互换 / 拒绝
	inv = Inventory.new()
	inv.add(sword)
	inv.add(training)
	_check(inv.transfer(Inventory.Ref.bag("equipment", 0), Inventory.Ref.bag("equipment", 7)) and inv.stack_at(Inventory.Ref.bag("equipment", 7)).def == sword
		and inv.stack_at(Inventory.Ref.bag("equipment", 0)) == null, "MOVE: to an empty slot")
	potion.max_stack = 5
	inv = Inventory.new()
	inv.add(potion, 8)
	_check(inv.transfer(Inventory.Ref.bag("consumable", 1), Inventory.Ref.quick(0)) and inv.quick[0].count == 3, "MOVE: onto the quick bar")
	_check(inv.transfer(Inventory.Ref.bag("consumable", 0), Inventory.Ref.quick(0)) and inv.quick[0].count == 5 and inv.stack_at(Inventory.Ref.bag("consumable", 0)).count == 3,
		"MOVE: merging onto a stack stops at max_stack and leaves the rest where it was")
	potion.max_stack = ItemDB.DEFAULT_STACK
	_check(inv.transfer(Inventory.Ref.bag("consumable", 0), Inventory.Ref.quick(1), 2) and inv.quick[1].count == 2 and inv.stack_at(Inventory.Ref.bag("consumable", 0)).count == 1,
		"MOVE: a given amount moves part of a stack")
	inv = Inventory.new()
	inv.add(sword)
	inv.add(training)
	inv.add(ring)
	_check(inv.transfer(Inventory.Ref.bag("equipment", 0), Inventory.Ref.equip("weapon")) and inv.equipped["weapon"].def == sword, "MOVE: gear moves onto its slot")
	_check(inv.transfer(Inventory.Ref.bag("equipment", 1), Inventory.Ref.equip("weapon")) and inv.equipped["weapon"].def == training
		and inv.stack_at(Inventory.Ref.bag("equipment", 1)).def == sword, "SWAP: new gear on an occupied slot swaps the old one back into the bag")
	_check(not inv.transfer(Inventory.Ref.equip("weapon"), Inventory.Ref.bag("consumable", 0)) and inv.equipped["weapon"].def == training
		and inv.stack_at(Inventory.Ref.bag("consumable", 0)) == null, "SWAP: nothing changes when the other slot cannot take what is here")
	_check(not inv.transfer(Inventory.Ref.bag("equipment", 2), Inventory.Ref.equip("weapon")) and inv.stack_at(Inventory.Ref.bag("equipment", 2)).def == ring
		and inv.equipped["weapon"].def == training, "SWAP: a ring cannot be put on the weapon slot")
	inv = Inventory.new()
	inv.add(potion, 4)
	inv.add(large, 2)
	inv.transfer(Inventory.Ref.bag("consumable", 0), Inventory.Ref.quick(0))
	_check(inv.transfer(Inventory.Ref.quick(0), Inventory.Ref.bag("consumable", 1)) and inv.quick[0].def == large and inv.quick[0].count == 2
		and inv.stack_at(Inventory.Ref.bag("consumable", 1)).def == potion and inv.stack_at(Inventory.Ref.bag("consumable", 1)).count == 4, "SWAP: two different consumables trade places")
	_check(not inv.transfer(Inventory.Ref.quick(0), Inventory.Ref.quick(0)) and not inv.transfer(Inventory.Ref.quick(0), Inventory.Ref.quick(9)) and inv.quick[0].count == 2,
		"MOVE: a slot cannot move to itself or to a slot that does not exist")

	# 右键穿 / 脱
	inv = Inventory.new()
	inv.add(ring)
	inv.add(sword)
	_check(inv.equip_from(Inventory.Ref.bag("equipment", 0)) and inv.equipped["ring"].def == ring and inv.stack_at(Inventory.Ref.bag("equipment", 0)) == null, "EQUIP: equip_from puts gear on and empties the bag slot")
	_check(not inv.equip_from(Inventory.Ref.equip("ring")) and not inv.equip_from(Inventory.Ref.bag("consumable", 0)), "EQUIP: nothing to equip -> false")
	_check(inv.unequip("ring") and not inv.equipped.has("ring") and inv.stack_at(Inventory.Ref.bag("equipment", 0)).def == ring, "UNEQUIP: comes off into the first free bag slot")
	_check(not inv.unequip("ring"), "UNEQUIP: nothing on that slot -> false")
	while inv.add(sword) == 0:
		pass   # 把装备页填满
	_check(inv.count_of("iron_sword") == 17, "SETUP: the equipment tab is full (17 swords and the ring fill its 18 open slots)")
	_check(inv.equip_from(Inventory.Ref.bag("equipment", 0)), "UNEQUIP: setup - the ring goes back on, freeing one bag slot")
	inv.add(sword)
	_check(not inv.unequip("ring") and inv.equipped.has("ring") and inv.count_of("iron_sword") == 18 and inv.count_of("copper_ring") == 1,
		"UNEQUIP: with a full bag the gear stays on (nothing is lost)")

	# 消耗一个
	inv = Inventory.new()
	inv.add(potion, 3)
	inv.consume(Inventory.Ref.bag("consumable", 0))
	inv.consume(Inventory.Ref.bag("consumable", 0))
	_check(inv.stack_at(Inventory.Ref.bag("consumable", 0)).count == 1, "CONSUME: one at a time")
	inv.consume(Inventory.Ref.bag("consumable", 0))
	_check(inv.stack_at(Inventory.Ref.bag("consumable", 0)) == null and inv.count_of("potion_hp_small") == 0, "CONSUME: the slot is empty once they are gone")

	# 冷却按物品记, 到时间就好了
	inv.start_cooldown(large)
	_check(inv.cooldown_left("potion_hp_large") > 7.5 and inv.cooldown_left("potion_hp_small") == 0.0, "COOLDOWN: tracked per item")
	await _step(60 * 8 + 3)
	_check(inv.cooldown_left("potion_hp_large") == 0.0, "COOLDOWN: it runs out")

	# 整理: 按稀有度从高到低, 再按名字, 往左上角靠; 别的页不动
	inv = Inventory.new()
	inv.add(jelly, 3)
	inv.add(ItemDB.item("ogre_tusk"))
	inv.add(ItemDB.item("iron_scrap"), 2)
	inv.add(sword)
	inv.add(training)
	inv.transfer(Inventory.Ref.bag("material", 0), Inventory.Ref.bag("material", 11))
	_check(_ids(inv, "material") == ["ogre_tusk", "iron_scrap", "slime_jelly"], "SETUP: the materials page is out of order  %s" % [_ids(inv, "material")])
	var changes := [0]
	inv.changed.connect(func() -> void: changes[0] += 1)
	inv.sort_tab("material")
	_check(_ids(inv, "material") == ["ogre_tusk", "iron_scrap", "slime_jelly"] and inv.stack_at(Inventory.Ref.bag("material", 0)).def.id == "ogre_tusk"
		and _ids(inv, "equipment") == ["iron_sword", "training_sword"], "SORT: by rarity first, then name, packed to the top")
	# changed: 真的改了才发, 被拒绝的移动不发
	inv.transfer(Inventory.Ref.bag("material", 0), Inventory.Ref.bag("material", 5))
	inv.transfer(Inventory.Ref.bag("material", 0), Inventory.Ref.bag("equipment", 0))
	inv.sort_tab("material")
	_check(changes[0] == 3, "CHANGED: emitted once per real change, never for a refused move (%d)" % changes[0])

## 这一页里每格的数量(空格是 0), 从左上角排下来
func _counts(inv: Inventory, tab: String) -> Array:
	var result: Array = []
	for s in inv.bag[tab]:
		result.append(s.count if s != null else 0)
	while not result.is_empty() and result.back() == 0:
		result.pop_back()   # 末尾的空格不列
	return result

## 这一页里有东西的格子的物品 id, 从左上角排下来
func _ids(inv: Inventory, tab: String) -> Array:
	var result: Array = []
	for s in inv.bag[tab]:
		if s != null:
			result.append(s.def.id)
	return result

# ---------------------------------------------------------------- 装备的进阶: 配置
## gear.json(磨损 / 修理 / 强化 / 分解)、items.json 里部位的耐久 / 套装 / 物品栏开几行 / 扩展券、shops.json 里的服务都能读出来,
## 每一项算出来的数和表上写的一样; 写错的地方报出来, 读不进去的当没写
func _test_gear_config() -> void:
	GearDB.ensure_loaded()
	ShopDB.ensure_loaded()
	ItemDB.ensure_loaded()
	_check(GearDB.errors.is_empty() and ShopDB.errors.is_empty() and ItemDB.errors.is_empty(), "GEAR CONFIG: gear.json, shops.json and items.json load without errors  %s" % str(GearDB.errors))
	var sword := ItemDB.item("iron_sword")
	var jacket := ItemDB.item("scout_jacket")
	var badge := ItemDB.item("scout_badge")
	var medal := ItemDB.item("novice_medal")
	var ring := ItemDB.item("copper_ring")
	var chain := ItemDB.item("chain_mail")
	var potion := ItemDB.item("potion_hp_small")

	# 磨损: 打中一下武器磨 0.2, 被打中一下防具磨 0.5。哪些部位会磨、各多少耐久在部位表里: 武器 24, 五件防具 32, 首饰 / 称号不磨
	var slots_ok := true
	var wearing := 0
	for slot in ItemDB.slots():
		var wears: bool = str(slot.get("wear", "")) != ""
		slots_ok = slots_ok and (not wears or GearDB.WEAR_KINDS.has(str(slot["wear"]))) and wears == (int(slot.get("durability", 0)) > 0)
		wearing += 1 if wears else 0
	var gear_ok := true
	for id in ItemDB.ids():
		var def := ItemDB.item(id)
		if def.type == ItemDef.Type.EQUIPMENT:
			gear_ok = gear_ok and ((def.durability > 0) == (def.wear != ""))
	_check(GearDB.wear_amount("attack") == 0.2 and GearDB.wear_amount("hit") == 0.5 and GearDB.wear_amount("jump") == 0.0 and slots_ok and wearing == 6 and gear_ok,
		"GEAR CONFIG: a landed hit wears the weapon by 0.2, a hit taken wears each armour piece by 0.5; six slots wear (the weapon: 24, five armour slots: 32), the rest never do")
	_check(sword.durability == 24 and sword.wear == "attack" and jacket.durability == 32 and jacket.wear == "hit" and medal.durability == 0 and medal.wear == "" and ring.durability == 0,
		"GEAR CONFIG: a piece of gear takes its durability and its wearing from its slot; accessories and titles do not wear")

	# 修理: 每修 1 点 ceil((2 + 1 x (等级 - 1)) x 稀有度倍率)
	_check(GearDB.repair_cost(sword, 1) == 3 and GearDB.repair_cost(sword, 5) == 15 and GearDB.repair_cost(jacket, 1) == 7 and GearDB.repair_cost(chain, 2) == 18
		and GearDB.repair_cost(ring, 3) == 0 and GearDB.repair_cost(badge, 3) == 0 and GearDB.repair_cost(sword, 0) == 0 and GearDB.repair_cost(null, 3) == 0,
		"GEAR CONFIG: repairing costs ceil((2 + 1 x (level - 1)) x rarity) a point - the Lv.1 uncommon sword 3, the Lv.6 common jacket 7, the Lv.6 uncommon chain mail 9; gear that does not wear is free")

	# 强化: 每一步的成功率、失败的后果(和 DNF 一样: 武器到 +13, 别的部位到 +11)
	_check(GearDB.max_plus("weapon") == 13 and GearDB.max_plus("ring") == 11 and GearDB.max_plus("title") == 11
		and GearDB.enhance_step("weapon", 0) == {"to": 1, "fail": GearDB.Fail.NONE, "by": 1} and GearDB.enhance_step("weapon", 9) == {"to": 10, "fail": GearDB.Fail.DROP, "by": 1}
		and GearDB.enhance_step("weapon", 10) == {"to": 11, "fail": GearDB.Fail.DROP, "by": 3} and GearDB.enhance_step("weapon", 11) == {"to": 12, "fail": GearDB.Fail.DROP, "by": 3}
		and GearDB.enhance_step("weapon", 12) == {"to": 13, "fail": GearDB.Fail.BREAK, "by": 1} and GearDB.enhance_step("weapon", 13).is_empty()
		and GearDB.enhance_step("ring", 10)["fail"] == GearDB.Fail.BREAK and GearDB.enhance_step("ring", 11).is_empty() and GearDB.enhance_step("nose", 11).is_empty(),
		"GEAR CONFIG: the reinforce table step by step (as in DNF) - weapons go to +13 (a failed 10 -> 11 or 11 -> 12 drops to +7 / +8, a failed 12 -> 13 destroys the weapon), everything else to +11 (destroyed by a failed 10 -> 11)")
	_check(GearDB.enhance_chance("weapon", 0, "legendary") == 100.0 and GearDB.enhance_chance("weapon", 2, "common") == 100.0 and GearDB.enhance_chance("weapon", 8, "uncommon") == 50.0 and GearDB.enhance_chance("weapon", 9, "uncommon") == 45.0
		and GearDB.enhance_chance("weapon", 12, "common") == 25.0 and GearDB.enhance_chance("ring", 10, "epic") == 35.0 and GearDB.enhance_chance("ring", 11, "epic") == 0.0,
		"GEAR CONFIG: +1 to +3 never fail, then 95 / 90 / 80 / 70 / 60 / 50 / 45 up to +10 and 35 on the breaking step (weapons: 35 / 30 / 25); nothing beyond the top")
	_check(GearDB.enhance_stats("weapon", 0).is_empty() and GearDB.enhance_stats("weapon", 1) == {"ignore_atk": 3, "ignore_matk": 3} and GearDB.enhance_stats("weapon", 2) == {"ignore_atk": 6, "ignore_matk": 6}
		and GearDB.enhance_stats("weapon", 3) == {"ignore_atk": 10, "ignore_matk": 10} and GearDB.enhance_stats("weapon", 10) == {"ignore_atk": 44, "ignore_matk": 44} and GearDB.enhance_stats("weapon", 13) == {"ignore_atk": 62, "ignore_matk": 62}
		and GearDB.enhance_stats("top", 5) == {"def": 30} and GearDB.enhance_stats("ring", 2) == {"mdef": 8} and GearDB.enhance_stats("title", 3).is_empty(),
		"GEAR CONFIG: what reinforcing adds - a weapon's +n is 3 x (n + 0.1 x n(n-1)/2) physical and magic attack that ignore defense (+2: 6, +3: 10, +10: 44, +13: 62; task 84, as on DNF's official page), armour +6 defence a level, rings +4 magic defence; titles cannot be reinforced")
	_check(GearDB.can_enhance(sword) and GearDB.can_enhance(jacket) and GearDB.can_enhance(ring) and not GearDB.can_enhance(medal) and not GearDB.can_enhance(potion) and not GearDB.can_enhance(null),
		"GEAR CONFIG: weapons, armour and accessories can be reinforced, titles and non-gear cannot")
	_check(GearDB.enhance_cost(sword, 0) == {"gold": 60, "materials": {}} and GearDB.enhance_cost(sword, 3) == {"gold": 96, "materials": {"iron_scrap": 2}}
		and GearDB.enhance_cost(jacket, 0) == {"gold": 150, "materials": {}} and GearDB.enhance_cost(jacket, 3) == {"gold": 240, "materials": {"iron_scrap": 2}}
		and GearDB.enhance_cost(badge, 9) == {"gold": 1050, "materials": {"iron_scrap": 3}} and GearDB.enhance_cost(medal, 0) == {"gold": 0, "materials": {}}
		and GearDB.enhance_cost(sword, 13) == {"gold": 0, "materials": {}} and GearDB.enhance_cost(null, 0) == {"gold": 0, "materials": {}},
		"GEAR CONFIG: reinforcing costs ceil((50 + 20 x (level - 1)) x (1 + 0.2 x (n - 1)) x rarity) gold and, from +4 on, iron scrap - the Lv.1 uncommon sword: 60 G, then 96 G + 2 scrap for +4; the Lv.11 rare badge: 1050 G + 3 scrap for +10; nothing for what cannot be reinforced")

	# 分解: 按稀有度一份产物表, 装备每高一级两头各涨一点
	_check(GearDB.can_disassemble(sword) and GearDB.can_disassemble(jacket) and not GearDB.can_disassemble(potion) and not GearDB.can_disassemble(null)
		and GearDB.disassemble_outputs(sword) == [{"id": "iron_scrap", "min": 4, "max": 10}, {"id": "element_shard", "min": 1, "max": 2}]
		and GearDB.disassemble_outputs(jacket) == [{"id": "iron_scrap", "min": 7, "max": 11}] and GearDB.disassemble_outputs(badge) == [{"id": "element_shard", "min": 12, "max": 15}]
		and GearDB.disassemble_outputs(potion).is_empty(),
		"GEAR CONFIG: what disassembling gives, by rarity - the uncommon sword 4-10 iron scrap and 1-2 elemental shards, the Lv.6 common jacket 7-11 scrap (+1 a level), the Lv.11 rare badge 12-15 shards; materials cannot be taken apart")
	# 掷 300 次: 每一条各一个数、都在范围内, 而且两头都掷得到
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var rolls_ok := true
	var low := [999, 999]
	var high := [0, 0]
	for i in 300:
		var got := GearDB.disassemble_roll(sword, rng)
		var n: int = int(got.get("iron_scrap", 0))
		var m: int = int(got.get("element_shard", 0))
		rolls_ok = rolls_ok and n >= 4 and n <= 10 and m >= 1 and m <= 2 and got.size() == 2
		low[0] = mini(low[0], n)
		high[0] = maxi(high[0], n)
		low[1] = mini(low[1], m)
		high[1] = maxi(high[1], m)
	_check(rolls_ok and low == [4, 1] and high == [10, 2], "GEAR CONFIG: a roll gives one count per line of the table, each inside its range - over 300 rolls both ends of each range come up")

	# 商店的服务、套装、扩展券、物品栏一开始开几行
	var store := ShopDB.shop("general_store")
	var forge := ShopDB.shop("forge")
	_check(store.offers("repair") and not store.offers("enhance") and not store.offers("disassemble") and forge.services == ["repair", "enhance", "disassemble", "reroll", "imprint"] and ItemDB.open_rows() == 3,
		"GEAR CONFIG: the general store repairs, the forge repairs, reinforces, disassembles and rerolls; three of the four inventory rows start open")
	var set := ItemDB.item_set("scout")
	_check(ItemDB.sets().size() == 11 and set != null and set.display_name == "Scout's Kit" and set.items.size() == 2 and set.items.has(jacket) and set.items.has(badge)
		and jacket.set_id == "scout" and badge.set_id == "scout" and sword.set_id == "" and set.active(0).is_empty() and set.active(1).is_empty() and set.active(2).size() == 1 and set.active(9).size() == 1
		and set.active(2)[0]["stats"] == {"move_speed": 3.0, "hit": 2.0},
		"GEAR CONFIG: the Scout's Kit has two pieces (the jacket and the badge) and its bonus needs both worn: +3%% move speed, +2%% hit rate")
	var ticket := ItemDB.item("bag_ticket")
	_check(ticket.type == ItemDef.Type.CONSUMABLE and ticket.effect == {"expand": 1.0} and ItemDB.describe_effect({"expand": 1.0}) == "Expands the inventory by 1 row"
		and ItemDB.describe_effect({"expand": 2.0}) == "Expands the inventory by 2 rows" and ItemDB.describe_effect({"hp": 10.0, "expand": 1.0}) == "Restores 10 HP · Expands the inventory by 1 row",
		"GEAR CONFIG: a Bag Expansion Ticket opens one row in every page; its effect reads '1 row' / '2 rows'")

	# 成功率 / 花费的倍率可以按稀有度分开写(真正的配置里没这么写, 这里喂一份小的): 没写的稀有度用 default
	GearDB._reset()
	GearDB._parse({
		"enhance": {
			"levels": {"default": [{"chance": {"default": 90, "legendary": 50}}, {"chance": 100, "fail": "drop"}]},
			"stats": {"weapon": {"per_level": {"atk": 3}}},
			"cost": {"gold": {"base": 100}, "materials": [{"id": "iron_scrap", "base": 1}], "rarity": {"common": 1.0, "legendary": 5.0}},
		},
	})
	GearDB._loaded = true
	var legendary := ItemDB.item("worldbreaker")
	_check(GearDB.errors.is_empty() and GearDB.enhance_chance("weapon", 0, "legendary") == 50.0 and GearDB.enhance_chance("weapon", 0, "common") == 90.0
		and GearDB.enhance_chance("weapon", 0, "epic") == 90.0 and GearDB.enhance_chance("weapon", 1, "legendary") == 100.0
		and GearDB.enhance_cost(sword, 0) == {"gold": 100, "materials": {"iron_scrap": 1}} and GearDB.enhance_cost(legendary, 0) == {"gold": 500, "materials": {"iron_scrap": 5}},
		"GEAR CONFIG: chances and prices may be written per rarity - in the small table a legendary weapon's first step is 50% and costs five times the common price; a rarity that is not listed uses default")
	GearDB._reset()
	GearDB.ensure_loaded()
	_check(GearDB.errors.is_empty() and GearDB.enhance_chance("weapon", 0, "legendary") == 100.0, "GEAR CONFIG: the real rules load again after the small table")

	# 写错的 gear.json 会被报出来(直接喂一份坏数据, 不动真正的配置文件); 写坏的那一步 / 那一项当没写
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GearDB.PATH))
	data["bonus"] = 1
	data["wear"]["hit"] = -1
	data["wear"]["jump"] = 0.3
	data["repair"]["rarity"]["mythic"] = 2.0
	data["enhance"]["levels"]["nose"] = [{"chance": 100}]
	data["enhance"]["levels"]["weapon"] = [{"chance": 100, "fail": "explode"}, "nope"]
	data["enhance"]["levels"]["ring"] = [{"chance": {"mythic": 50}, "fail": "reset", "by": 0}]
	data["enhance"]["stats"]["weapon"]["per_level"] = {"luck": 3}
	data["enhance"]["stats"]["nose"] = {"per_level": {"atk": 1}}
	data["enhance"]["stats"]["earring"] = {"per_level": {}}
	data["enhance"]["cost"]["gold"]["extra"] = 1
	data["enhance"]["cost"]["materials"] = [{"id": "potion_hp_small"}, {"id": "iron_scrap", "from": 0}, "junk"]
	data["disassemble"]["mythic"] = [{"id": "iron_scrap", "count": 1}]
	data["disassemble"]["common"] = [{"id": "iron_scrap", "count": [6, 2]}, {"id": "potion_hp_large", "count": 1}, {"id": "iron_scrap", "count": [1, "x"], "per_level": -1}]
	GearDB._reset()
	GearDB._parse(data)
	GearDB._loaded = true
	var bad := GearDB.errors
	_check(bad.size() == 19 and _reports(bad, "配置文件 里有不认识的字段 'bonus'") and _reports(bad, "wear.hit 要是一个 >= 0.0 的数") and _reports(bad, "wear 里有不认识的字段 'jump'")
		and _reports(bad, "repair.rarity 里没有稀有度 'mythic'") and _reports(bad, "enhance.levels.nose: 没有这个部位") and _reports(bad, "的 fail 只能是") and _reports(bad, "chance 里没有稀有度 'mythic'")
		and _reports(bad, "的 by 要是一个 >= 1 的整数") and _reports(bad, "enhance.stats.weapon 的 per_level 里不认识的属性 'luck'") and _reports(bad, "enhance.stats.nose: 没有这个部位")
		and _reports(bad, "enhance.stats.earring 的 per_level 要是一个不为空的对象") and _reports(bad, "enhance.cost.gold 里有不认识的字段 'extra'")
		and _reports(bad, "enhance.cost.materials[potion_hp_small]: 要是一种材料") and _reports(bad, "enhance.cost.materials[iron_scrap] 的 from 要是一个 >= 1 的整数")
		and _reports(bad, "enhance.cost.materials 里的一项不是一个对象") and _reports(bad, "disassemble.mythic: 没有这个稀有度") and _reports(bad, "disassemble.common 的 iron_scrap 的 count 要是")
		and _reports(bad, "disassemble.common 的 potion_hp_large: 要是一种材料"),
		"GEAR VALIDATION: every problem in a broken gear.json is reported (unknown keys, slots, rarities, stats, a bad fail, a bad drop, non-materials, a reversed count; expected 19)  %s" % str(bad))
	_check(GearDB.max_plus("weapon") == 11 and not GearDB.can_enhance(sword) and GearDB.max_plus("ring") == 11 and GearDB.disassemble_outputs(jacket).is_empty()
		and GearDB.enhance_cost(sword, 0) == {"gold": 0, "materials": {}} and GearDB.wear_amount("hit") == 0.0
		and not GearDB._levels[GearDB.Kind.ENHANCE].has("nose") and not GearDB._stats[GearDB.Kind.ENHANCE].has("nose"),
		"GEAR VALIDATION: a table stops at its first broken step (the weapon falls back to the default table), a slot with no usable stat cannot be reinforced, a rarity with no usable line cannot be disassembled, a negative wear amount becomes 0")
	GearDB._reset()
	GearDB.ensure_loaded()
	_check(GearDB.errors.is_empty() and GearDB.max_plus("weapon") == 13 and GearDB.enhance_chance("weapon", 3, "uncommon") == 95.0, "GEAR VALIDATION: the real rules load again after the broken ones")
	# 同一种材料写了两条的: 报一条、第二条不收(个数的范围写在一条里)
	var twice: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GearDB.PATH))
	twice["disassemble"]["common"] = [{"id": "iron_scrap", "count": [2, 4]}, {"id": "iron_scrap", "count": 3}]
	GearDB._reset()
	GearDB._parse(twice)
	GearDB._loaded = true
	_check(GearDB.errors.size() == 1 and _reports(GearDB.errors, "同一种材料写了两条") and GearDB.disassemble_outputs(ItemDB.item("scout_jacket")) == [{"id": "iron_scrap", "min": 2, "max": 4}],
		"GEAR VALIDATION: the same material written twice among a rarity's outputs is reported and the second line is not taken  [%s]" % str(GearDB.errors))
	GearDB._reset()
	GearDB.ensure_loaded()

	# items.json: 部位的耐久 / 磨损、套装、物品栏的行数、装备的堆叠上限、扩展券的效果
	ItemDB._reset()
	ItemDB._parse({
		"slots": [{"id": "weapon", "name": "Weapon", "durability": 10, "wear": "attack"}, {"id": "ring", "name": "Ring", "durability": -1, "wear": "jump"}, {"id": "title", "name": "Title", "luck": 1}],
		"rarities": [{"id": "common", "name": "Common", "color": "#ffffff"}],
		"tabs": [{"id": "equipment", "name": "Gear"}, {"id": "consumable", "name": "Potions"}, {"id": "material", "name": "Materials"}],
		"sets": [
			{"id": "lone", "name": "Lone Set", "bonuses": [{"pieces": 2, "stats": {"atk": 1}}]},
			{"id": "two", "name": "Two Set", "bonuses": [{"pieces": 2, "stats": {}}, {"pieces": 2, "stats": {"luck": 1}}, {"pieces": 5, "stats": {"atk": 1}}]},
			{"id": "", "name": "No Id", "bonuses": [{"pieces": 1, "stats": {"atk": 1}}]},
			{"id": "no_bonus", "name": "No Bonus", "bonuses": []},
			{"id": "keys", "name": "Keys Set", "bonuses": [{"pieces": 1, "stats": {"atk": 1}, "luck": 2}]},
			"junk",
		],
		"inventory": {"open_rows": 9, "rows": 2},
		"items": [
			{"id": "s_a", "name": "S A", "type": "equipment", "slot": "weapon", "level": 1, "rarity": "common", "icon": "res://icon.svg", "stats": {"atk": 3}, "set": "two", "max_stack": 3, "durability": 7},
			{"id": "s_b", "name": "S B", "type": "equipment", "slot": "ring", "level": 1, "rarity": "common", "icon": "res://icon.svg", "stats": {"atk": 3}, "set": "nope", "durability": "x"},
			{"id": "s_c", "name": "S C", "type": "equipment", "slot": "title", "level": 1, "rarity": "common", "icon": "res://icon.svg", "stats": {"atk": 3}},
			{"id": "t_ticket", "name": "T Ticket", "type": "consumable", "rarity": "common", "icon": "res://icon.svg", "effect": {"expand": 0}},
		],
	})
	ItemDB._loaded = true
	bad = ItemDB.errors
	_check(bad.size() == 18 and _reports(bad, "slots 里的 ring: durability 要是一个 >= 0 的整数") and _reports(bad, "slots 里的 ring: wear 只能是") and _reports(bad, "slots 里的 title 里有不认识的字段 'luck'")
		and _reports(bad, "套装 'two' 的 pieces = 2 那一档的 stats 要是一个不为空的对象") and _reports(bad, "套装 'two' 的 pieces = 2 那一档: 不认识的属性 'luck'")
		and _reports(bad, "套装 'two' 最高的一档要 5 件, 属于它的道具只有 1 件, 凑不齐") and _reports(bad, "套装 'lone' 没有一件道具属于它") and _reports(bad, "要有 id 和 name")
		and _reports(bad, "的 bonuses 要是一个不为空的数组") and _reports(bad, "套装 'keys' 的 bonuses[1] 里有不认识的字段 'luck'") and _reports(bad, "套装 'keys' 没有一件道具属于它")
		and _reports(bad, "sets 里的一项不是一个对象") and _reports(bad, "inventory 的 open_rows 要是 1 ~ 4 的整数")
		and _reports(bad, "inventory 里有不认识的字段 'rows'") and _reports(bad, "道具 's_a': 装备一件一格, max_stack 只能是 1: '3'") and _reports(bad, "道具 's_b': 没有这个套装 'nope'")
		and _reports(bad, "道具 's_b': durability 要是一个 >= 0 的整数") and _reports(bad, "道具 't_ticket' 的 effect.expand 要是一个 >= 1 的整数"),
		"GEAR VALIDATION: every problem in the new item fields is reported (slot durability / wearing, sets, the inventory's rows, an unknown key in a tier, a stackable piece of gear, an unknown set, a broken durability, a zero expansion; expected 18)  %s" % str(bad))
	_check(ItemDB.item("s_a").max_stack == 1 and ItemDB.item("s_a").durability == 7 and ItemDB.item("s_a").wear == "attack" and ItemDB.item("s_b").durability == 0
		and ItemDB.item_set("two") != null and ItemDB.item_set("two").bonuses.size() == 1 and ItemDB.item_set("two").items.size() == 1
		and ItemDB.item_set("keys") != null and ItemDB.item_set("keys").bonuses == [{"pieces": 1, "stats": {"atk": 1.0}}] and ItemDB.sets().size() == 3
		and ItemDB.open_rows() == Inventory.TAB_GRID.y and ItemDB.item("t_ticket").effect.is_empty(),
		"GEAR VALIDATION: what can be kept is kept - the piece's own durability, the set's one good tier with its one piece, a tier with an unknown key still gives its known stats, all rows open when the number is unusable; a ticket with no rows to open has no effect  %s"
		% str([ItemDB.sets().map(func(s: ItemDB.ItemSet) -> String: return s.id), ItemDB.item_set("keys").bonuses if ItemDB.item_set("keys") != null else []]))
	ItemDB._reset()
	ItemDB.ensure_loaded()
	_check(ItemDB.errors.is_empty() and ItemDB.open_rows() == 3, "GEAR VALIDATION: the real items load again after the broken ones")
	# 开 0 行和开太多一样是写坏了(否则一页一格都放不了): 真正的配置只改这一个数, 其余照读
	var items_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	items_data["inventory"]["open_rows"] = 0
	ItemDB._reset()
	ItemDB._parse(items_data)
	ItemDB._loaded = true
	bad = ItemDB.errors
	_check(bad.size() == 1 and _reports(bad, "inventory 的 open_rows 要是 1 ~ 4 的整数") and ItemDB.open_rows() == Inventory.TAB_GRID.y,
		"GEAR VALIDATION: open_rows 0 is as unusable as a count past the tab - reported, and every row is open  %s" % str(bad))
	ItemDB._reset()
	ItemDB.ensure_loaded()
	_check(ItemDB.errors.is_empty() and ItemDB.open_rows() == 3, "GEAR VALIDATION: the real items load again after the zero")

	# shops.json: 服务只认识三种, 写了两遍的不要
	ShopDB._reset()
	ShopDB._parse({"shops": [{"id": "t_shop", "name": "T Shop", "services": ["repair", "polish", "repair", 5], "goods": [{"id": "potion_hp_small"}]}]})
	ShopDB._loaded = true
	bad = ShopDB.errors
	_check(bad.size() == 3 and _reports(bad, "services 只能是") and _reports(bad, "写了两遍") and ShopDB.has("t_shop") and ShopDB.shop("t_shop").services == ["repair"],
		"SHOP VALIDATION: an unknown or duplicated service is reported and left out  %s" % str(bad))
	ShopDB._reset()
	ShopDB.ensure_loaded()
	_check(ShopDB.errors.is_empty() and ShopDB.shop("forge").services == ["repair", "enhance", "disassemble", "reroll", "imprint"], "SHOP VALIDATION: the real shops load again after the broken one")

# ---------------------------------------------------------------- 装备的进阶: 规则
## ItemStack 带着自己的强化等级 / 耐久; 物品栏的行一开始没全开、扩展券开; 打中 / 被打中磨损、磨到 0 属性失效、修理;
## 强化(成了 / 降级 / 归 0 / 损坏, 花费成不成都要花, 钱 / 材料不够不动); 分解(放不下最多次数就不拆); 套装; 整理、买卖带着实例数据
func _test_gear_rules() -> void:
	var sword := ItemDB.item("iron_sword")
	var training := ItemDB.item("training_sword")
	var jacket := ItemDB.item("scout_jacket")
	var badge := ItemDB.item("scout_badge")
	var medal := ItemDB.item("novice_medal")
	var ring := ItemDB.item("copper_ring")
	var scrap := ItemDB.item("iron_scrap")
	var jelly := ItemDB.item("slime_jelly")
	var changes := [0]
	var count_changes := func() -> void:
		changes[0] += 1

	# ---- 一格装备自己的数据
	var fresh := ItemStack.new(sword)
	_check(fresh.plus == 0 and fresh.durability == 24.0 and fresh.wears() and not fresh.is_broken() and fresh.durability_shown() == 24 and fresh.durability_lost() == 0
		and fresh.prefix() == "" and fresh.enhance_stats().is_empty() and fresh.to_save() == {"id": "iron_sword", "count": 1},
		"INSTANCE: a new piece of gear is unreinforced and at full durability, and saves as a plain stack")
	fresh.plus = 3
	fresh.durability = 20.5
	var back := ItemStack.from_save(fresh.to_save())
	_check(fresh.durability_shown() == 21 and fresh.durability_lost() == 3 and fresh.prefix() == "+3 " and fresh.enhance_stats() == {"ignore_atk": 10, "ignore_matk": 10}
		and fresh.to_save() == {"id": "iron_sword", "count": 1, "plus": 3, "durability": 20.5} and back.plus == 3 and back.durability == 20.5,
		"INSTANCE: a reinforced, worn piece carries +3 and 21/24 (3 points lost, as the repair bill counts them) and its reinforcement's stats; both go into the save and come back")
	var part := fresh.split(1)
	_check(part.plus == 3 and part.durability == 20.5 and not ItemStack.new(ring).wears() and ItemStack.new(ring).durability_shown() == 0 and ItemStack.new(ring).durability_lost() == 0,
		"INSTANCE: a split copies the piece's data; a piece that does not wear never shows durability or loses any")
	fresh.durability = 0.0
	_check(fresh.is_broken() and fresh.durability_shown() == 0 and fresh.durability_lost() == 24 and back.to_save() == {"id": "iron_sword", "count": 1, "plus": 3, "durability": 20.5},
		"INSTANCE: at 0 the piece is worn out; a rebuilt stack saves only what is not the default")

	# ---- 物品栏的行: 一页 6 x 4 格, 开局开着 3 行, 第 4 行锁着; 扩展券开
	var inv := Inventory.new()
	var last_open := Inventory.Ref.bag("equipment", 17)
	var locked := Inventory.Ref.bag("equipment", 18)
	_check(inv.open_rows == 3 and inv.is_valid(locked) and inv.is_open(last_open) and not inv.is_open(locked) and inv.stack_at(locked) == null
		and not inv.accepts(locked, sword) and not inv.accepts(Inventory.Ref.bag("consumable", 18), jelly) and not inv.is_open(Inventory.Ref.bag("equipment", 99)),
		"ROWS: the fourth row of every page exists but is locked - nothing can be read from or put into it")
	var left := inv.add(sword, 30)
	_check(left == 12 and inv.count_of("iron_sword") == 18 and inv.room_for(sword) == 0 and inv.stack_at(last_open) != null and inv.add_stack(ItemStack.new(sword)) == 0,
		"ROWS: a tab holds only its open slots (18): 30 swords leave 12 outside, and a stack from the ground stays out too")
	inv = Inventory.new()
	inv.add(sword, 2)
	_check(not inv.transfer(Inventory.Ref.bag("equipment", 0), locked) and inv.stack_at(Inventory.Ref.bag("equipment", 0)) != null, "ROWS: nothing moves into a locked slot")
	inv.changed.connect(count_changes)
	_check(inv.expand_rows(1) and inv.open_rows == 4 and inv.is_open(locked) and changes[0] == 1 and inv.transfer(Inventory.Ref.bag("equipment", 0), locked) and inv.stack_at(locked).def == sword,
		"ROWS: an expansion opens the next row (one changed) and the row takes items from then on")
	_check(not inv.expand_rows(1) and inv.open_rows == 4 and changes[0] == 2 and not inv.can_expand() and not inv.expand_rows(-2), "ROWS: with every row open there is nothing left to expand - a ticket does nothing and changes nothing")
	inv.open_rows = 2
	_check(inv.expand_rows(9) and inv.open_rows == 4 and changes[0] == 3, "ROWS: opening several rows at once stops at the tab's last row")

	# ---- 磨损: 打中一下武器磨 0.2, 被打中一下五件防具各磨 0.5; 磨到 0 属性失效
	inv = Inventory.new()
	inv.apply_starter(ItemDB.starter())
	var weapon: ItemStack = inv.equipped["weapon"]
	var coat: ItemStack = inv.equipped["top"]
	var worn := [0]
	var broken: Array = []
	inv.changed.connect(count_changes)
	inv.worn.connect(func() -> void: worn[0] += 1)
	inv.gear_worn_out.connect(func(s: ItemStack) -> void: broken.append(s))
	changes[0] = 0
	inv.wear("attack")
	_check(is_equal_approx(weapon.durability, 23.8) and weapon.durability_shown() == 24 and inv.repair_cost(weapon) == 0 and worn[0] == 1 and changes[0] == 0
		and is_equal_approx(coat.durability, 32.0), "WEAR: one landed hit takes 0.2 off the weapon (23.8, still shown as 24, nothing to pay yet) and emits worn, not changed; armour is untouched")
	for i in 4:
		inv.wear("attack")
	_check(weapon.durability_shown() == 23 and weapon.durability_lost() == 1 and inv.repair_cost(weapon) == 2 and worn[0] == 5 and changes[0] == 0,
		"WEAR: five hits are one point - 23/24, repairing the common Lv.1 sword costs 2 G; still no changed")
	inv.wear("hit")
	inv.wear("hit")
	var all_worn := true
	for s: ItemStack in inv.equipped.values():
		if s.def.wear == "hit":
			all_worn = all_worn and s.durability_shown() == 31 and inv.repair_cost(s) == 2
	_check(all_worn and worn[0] == 7 and changes[0] == 0 and inv.repair_costs() == 12, "WEAR: two hits taken cost every armour piece one point (31/32, 2 G each); the bill for everything worn is 12 G")
	inv.equip_from(Inventory.Ref.bag("equipment", 3))
	var title: ItemStack = inv.equipped["title"]
	inv.wear("hit")
	_check(title.def == medal and not title.wears() and not title.is_broken() and inv.repair_cost(title) == 0, "WEAR: a title never wears and is never off")
	var atk0 := int(inv.stat_totals().get("atk", 0))
	changes[0] = 0
	weapon.durability = 0.1
	inv.wear("attack")
	_check(weapon.is_broken() and weapon.durability == 0.0 and weapon.durability_lost() == 24 and broken == [weapon] and changes[0] == 1 and int(inv.stat_totals()["atk"]) == atk0 - 12,
		"WEAR: the hit that uses up the last of it wears the piece out (durability stops at 0, never below) - gear_worn_out names it, changed follows (stats are recomputed) and its stats no longer count")
	worn[0] = 0
	inv.wear("attack")
	inv.wear("nope")
	_check(worn[0] == 0 and changes[0] == 1 and broken.size() == 1, "WEAR: a worn-out piece is not worn further, and an unknown kind wears nothing at all")

	# ---- 修理: 掉了几点 x 单价; 钱不够不动; 一键全修; 物品栏里磨损的也一样
	_check(inv.repair_costs() == 58 and inv.spend_gold(inv.gold) and not inv.repair(Inventory.Ref.equip("weapon")) and weapon.is_broken() and inv.repair_all() == 0
		and coat.durability_shown() == 31 and inv.gold == 0, "REPAIR: the bill is 58 G (the worn-out sword: 24 points x 2, five armour pieces one point each); without the gold neither one repair nor Repair all changes anything")
	inv.add_gold(57)
	_check(inv.repair_all() == 0 and weapon.is_broken() and inv.gold == 57, "REPAIR: Repair all needs the gold for everything or does nothing")
	inv.add_gold(43)
	changes[0] = 0
	_check(inv.repair(Inventory.Ref.equip("weapon")) and weapon.durability == 24.0 and not weapon.is_broken() and inv.gold == 52 and changes[0] == 1 and int(inv.stat_totals()["atk"]) == atk0,
		"REPAIR: repairing the sword takes 48 G, puts it back to 24/24 and its attack counts again")
	_check(inv.repair_all() == 10 and inv.gold == 42 and inv.repair_costs() == 0 and coat.durability == 32.0 and not inv.repair(Inventory.Ref.equip("weapon"))
		and not inv.repair(Inventory.Ref.equip("ring")), "REPAIR: Repair all takes 10 G for the five armour pieces; then nothing is left to repair, and an empty slot cannot be repaired")
	var bag_sword: ItemStack = inv.stack_at(Inventory.Ref.bag("equipment", 0))
	bag_sword.durability = 10.0
	_check(inv.repair_cost(bag_sword) == 42 and inv.repair(Inventory.Ref.bag("equipment", 0)) and bag_sword.durability == 24.0 and inv.gold == 0,
		"REPAIR: a worn piece in the bag is repaired the same way (the uncommon sword: 14 points x 3 G)")
	_check(inv.equipment_refs().size() == 10 and inv.equipment_refs(true).size() == 3 and inv.equipment_refs()[0].slot == "weapon" and inv.equipment_refs()[6].slot == "shoes"
		and inv.equipment_refs()[7].index == 0, "REPAIR: the equipment list names what is worn first (in slot order), then the bag's gear page")

	# ---- 强化。掷出来一定成(< 1)/ 一定败(> 99.9)的种子
	var pass_seed := 0
	var fail_seed := 0
	var probe := RandomNumberGenerator.new()
	for s in 2000:
		probe.seed = s + 1
		var roll := probe.randf()
		if roll < 0.01 and pass_seed == 0:
			pass_seed = s + 1
		if roll > 0.999 and fail_seed == 0:
			fail_seed = s + 1
	_check(pass_seed != 0 and fail_seed != 0, "ENHANCE: setup - a seed that always passes and one that always fails are found")
	inv = Inventory.new()
	inv.apply_starter(ItemDB.starter())
	inv.add_gold(9850)
	inv.changed.connect(count_changes)
	var sword_ref := Inventory.Ref.bag("equipment", 0)
	var sword_stack: ItemStack = inv.stack_at(sword_ref)
	var rng := RandomNumberGenerator.new()
	var r := inv.enhance(Inventory.Ref.bag("consumable", 0))
	atk0 = int(inv.stat_totals().get("atk", 0))
	_check(int(r["result"]) == Inventory.Forge.CANNOT and int(inv.enhance(Inventory.Ref.bag("equipment", 3))["result"]) == Inventory.Forge.CANNOT
		and int(inv.enhance(Inventory.Ref.equip("ring"))["result"]) == Inventory.Forge.CANNOT and inv.gold == 10000,
		"ENHANCE: a consumable, a title and an empty slot cannot be reinforced - nothing is paid")
	changes[0] = 0
	rng.seed = fail_seed
	r = inv.enhance(sword_ref, rng)
	_check(int(r["result"]) == Inventory.Forge.OK and int(r["plus"]) == 1 and r["chance"] == 100.0 and sword_stack.plus == 1 and inv.gold == 10000 - 60 and changes[0] == 1
		and int(inv.stat_totals().get("atk", 0)) == atk0 and sword_stack.prefix() == "+1 ", "ENHANCE: +1 never fails (not even on a roll that would fail): the sword in the bag is +1, 60 G gone, what is worn is unaffected")
	for i in 2:
		inv.enhance(sword_ref)
	_check(sword_stack.plus == 3 and inv.gold == 10000 - 216 and inv.count_of("iron_scrap") == 0, "ENHANCE: +2 costs 72 G and +3 84 G (the price climbs with the level) and no materials")
	changes[0] = 0
	inv.spend_gold(inv.gold)
	r = inv.enhance(sword_ref)
	_check(int(r["result"]) == Inventory.Forge.NO_GOLD and r["chance"] == 95.0 and sword_stack.plus == 3 and inv.gold == 0 and changes[0] == 0
		and not inv.can_afford(GearDB.enhance_cost(sword, 3)), "ENHANCE: without the gold nothing happens (NO_GOLD) - the piece is not rolled")
	inv.add_gold(1000)
	r = inv.enhance(sword_ref)
	_check(int(r["result"]) == Inventory.Forge.NO_MATERIAL and sword_stack.plus == 3 and inv.gold == 1000 and changes[0] == 0, "ENHANCE: from +4 on iron scrap is needed as well - without it nothing happens (NO_MATERIAL) and the gold stays")
	inv.add(scrap, 2)
	rng.seed = pass_seed
	r = inv.enhance(sword_ref, rng)
	_check(int(r["result"]) == Inventory.Forge.OK and sword_stack.plus == 4 and inv.count_of("iron_scrap") == 0 and inv.gold == 904 and sword_stack.enhance_stats() == {"ignore_atk": 14, "ignore_matk": 14},
		"ENHANCE: a lucky roll at 95%% takes the sword to +4: 2 scrap and 96 G gone, its bonus is now +14")
	inv.add(scrap, 2)
	changes[0] = 0
	rng.seed = fail_seed
	r = inv.enhance(sword_ref, rng)
	_check(int(r["result"]) == Inventory.Forge.FAILED and int(r["plus"]) == 3 and r["chance"] == 90.0 and sword_stack.plus == 3 and inv.gold == 796
		and inv.count_of("iron_scrap") == 0 and changes[0] == 1, "ENHANCE: a failed +5 costs the same 2 scrap and 108 G and drops the sword one level, back to +3")
	sword_stack.plus = 10
	inv.add(scrap, 9)
	var gold0 := inv.gold
	rng.seed = fail_seed
	r = inv.enhance(sword_ref, rng)
	var cost10: Dictionary = GearDB.enhance_cost(sword, 10)
	_check(int(r["result"]) == Inventory.Forge.FAILED and sword_stack.plus == 7 and r["chance"] == 35.0 and inv.gold == gold0 - int(cost10["gold"])
		and inv.count_of("iron_scrap") == 9 - int(cost10["materials"]["iron_scrap"]), "ENHANCE: a failed 10 -> 11 on a weapon drops it to +7 (the DNF rule), the full price paid")
	sword_stack.plus = 11
	inv.add(scrap, 9)
	gold0 = inv.gold
	rng.seed = fail_seed
	inv.enhance(sword_ref, rng)
	_check(sword_stack.plus == 8 and inv.gold == gold0 - int(GearDB.enhance_cost(sword, 11)["gold"]), "ENHANCE: a failed 11 -> 12 drops it to +8")
	sword_stack.plus = 12
	inv.add(scrap, 9)
	gold0 = inv.gold
	rng.seed = fail_seed
	r = inv.enhance(sword_ref, rng)
	_check(int(r["result"]) == Inventory.Forge.BROKEN and int(r["plus"]) == -1 and inv.stack_at(sword_ref) == null and inv.count_of("iron_sword") == 0
		and inv.gold == gold0 - int(GearDB.enhance_cost(sword, 12)["gold"]), "ENHANCE: a failed 12 -> 13 destroys the weapon - the slot is empty, the gold and scrap are gone all the same")
	var ring_ref := Inventory.Ref.bag("equipment", 2)
	inv.stack_at(ring_ref).plus = 10
	inv.add(scrap, 9)
	gold0 = inv.gold
	rng.seed = fail_seed
	r = inv.enhance(ring_ref, rng)
	_check(int(r["result"]) == Inventory.Forge.BROKEN and inv.stack_at(ring_ref) == null and inv.count_of("copper_ring") == 0 and inv.gold == gold0 - int(GearDB.enhance_cost(ring, 10)["gold"]),
		"ENHANCE: other slots are destroyed by a failed 10 -> 11 (the ring is gone), the price paid")
	var w_ref := Inventory.Ref.equip("weapon")
	var w_stack: ItemStack = inv.stack_at(w_ref)
	inv.add_gold(1000)
	r = inv.enhance(w_ref)
	_check(w_stack.plus == 1 and int(r["plus"]) == 1 and int(inv.stat_totals().get("ignore_atk", 0)) == 3 and int(inv.stat_totals().get("atk", 0)) == atk0,
		"ENHANCE: a worn piece can be reinforced too - the training sword's +1 adds 3 attack that ignores defense (task 84), plain attack stays")
	w_stack.plus = GearDB.max_plus("weapon")
	gold0 = inv.gold
	r = inv.enhance(w_ref)
	_check(int(r["result"]) == Inventory.Forge.CANNOT and w_stack.plus == 13 and inv.gold == gold0 and int(GearDB.enhance_cost(training, 13)["gold"]) == 0,
		"ENHANCE: a piece at the top (+13 for a weapon) cannot be reinforced any further")
	w_stack.durability = 0.0
	_check(int(inv.stat_totals().get("atk", 0)) == atk0 - 12, "ENHANCE: a worn-out piece loses its reinforcement's stats along with its own (back to 0 with nothing else worn that adds attack)")
	# 归 0 / 一次降好几级: 表上这么写才有的两种后果(真正的配置里没有, 这里喂一份小的)
	GearDB._reset()
	GearDB._parse({"enhance": {"levels": {"ring": [{"chance": 50}, {"chance": 50, "fail": "reset"}, {"chance": 50, "fail": "drop", "by": 5}]}, "stats": {"ring": {"per_level": {"mdef": 4}}}}})
	GearDB._loaded = true
	var inv2 := Inventory.new()
	inv2.add(ring)
	var ring2 := Inventory.Ref.bag("equipment", 0)
	rng.seed = pass_seed
	inv2.enhance(ring2, rng)
	rng.seed = fail_seed
	r = inv2.enhance(ring2, rng)
	_check(int(r["result"]) == Inventory.Forge.FAILED and int(r["plus"]) == 0 and inv2.stack_at(ring2).plus == 0 and r["chance"] == 50.0, "ENHANCE: a step set to reset brings a failed piece back to +0")
	inv2.stack_at(ring2).plus = 2
	rng.seed = fail_seed
	r = inv2.enhance(ring2, rng)
	_check(int(r["plus"]) == 0 and inv2.stack_at(ring2).plus == 0 and int(inv2.enhance(Inventory.Ref.bag("equipment", 2))["result"]) == Inventory.Forge.CANNOT,
		"ENHANCE: dropping by more levels than the piece has stops at +0; an empty slot cannot be reinforced")
	# 成功率 0 的一步不是"不到 5% 就一定成": 掷 200 次一次都不成(这里不配花费, 什么都不扣)
	GearDB._reset()
	GearDB._parse({"enhance": {"levels": {"default": [{"chance": 0}, {"chance": 0}]}, "stats": {"ring": {"per_level": {"mdef": 4}}}}})
	GearDB._loaded = true
	var none_ok := true
	rng.seed = 7
	for i in 200:
		var r0: Dictionary = inv2.enhance(ring2, rng)
		none_ok = none_ok and int(r0["result"]) == Inventory.Forge.FAILED and int(r0["plus"]) == 0 and inv2.stack_at(ring2).plus == 0 and r0["chance"] == 0.0
	_check(GearDB.errors.is_empty() and none_ok, "ENHANCE: a chance below 5% is not a sure success either - a step with a 0% chance never reinforces")
	GearDB._reset()
	GearDB.ensure_loaded()
	_check(GearDB.errors.is_empty() and GearDB.max_plus("weapon") == 13, "ENHANCE: the real rules load again after the small table")

	# ---- 分解: 只收物品栏里的装备; 放不下每一种产物"最多个数"就不拆
	inv = Inventory.new()
	inv.apply_starter(ItemDB.starter())
	inv.changed.connect(count_changes)
	changes[0] = 0
	var sr := Inventory.Ref.bag("equipment", 0)
	r = inv.disassemble(Inventory.Ref.equip("weapon"))
	var g: Dictionary = r["got"]
	_check(int(r["result"]) == Inventory.Forge.CANNOT and g.is_empty() and int(inv.disassemble(Inventory.Ref.bag("material", 0))["result"]) == Inventory.Forge.CANNOT
		and inv.stack_at(sr) != null and changes[0] == 0, "DISASSEMBLE: only gear in the bag can be taken apart - not what is worn, not materials")
	jelly.max_stack = 2
	while inv.add(jelly, 2) == 0:
		pass   # 把材料页塞满
	changes[0] = 0
	r = inv.disassemble(sr)
	_check(int(r["result"]) == Inventory.Forge.NO_ROOM and inv.stack_at(sr) != null and r["got"].is_empty() and changes[0] == 0, "DISASSEMBLE: with the materials page full nothing is taken apart (NO_ROOM)")
	jelly.max_stack = ItemDB.DEFAULT_STACK
	scrap.max_stack = 2
	inv.take(Inventory.Ref.bag("material", 3))   # 腾出两格: 废铁片这样最多放得下 4 个
	inv.take(Inventory.Ref.bag("material", 4))
	r = inv.disassemble(sr)
	_check(int(r["result"]) == Inventory.Forge.NO_ROOM and inv.stack_at(sr) != null, "DISASSEMBLE: there must be room for the most a line can give - room for 4 scrap is not enough for up to 10")
	# 只剩一格空、两种产物都没有现成的堆: 逐种各查一遍放不放得下会把这同一格算两遍(两种都放行), 第二种放不下就悄悄丢了——合起来算, 不拆
	var shard := ItemDB.item("element_shard")
	for i in inv._capacity():
		var ref := Inventory.Ref.bag("material", i)
		var st: ItemStack = inv.stack_at(ref)
		if st != null and (st.def == scrap or st.def == shard):
			inv.take(ref)
			inv.add(jelly, 2)   # 换成胶: 两种产物都没有自己的堆
	jelly.max_stack = 2
	inv.add(jelly, 2)   # 两格空里塞回去一格
	jelly.max_stack = ItemDB.DEFAULT_STACK
	var n_scrap := inv.count_of("iron_scrap")
	var n_shard := inv.count_of("element_shard")
	changes[0] = 0
	r = inv.disassemble(sr)
	_check(int(r["result"]) == Inventory.Forge.NO_ROOM and r["got"].is_empty() and inv.stack_at(sr) != null and changes[0] == 0
		and n_scrap == 0 and n_shard == 0 and inv.count_of("iron_scrap") == n_scrap and inv.count_of("element_shard") == n_shard,
		"DISASSEMBLE: one free slot and no stack of either material yet - both lines would have been counted against that same slot, so nothing is taken apart (NO_ROOM)")
	inv.take(Inventory.Ref.bag("material", 1))   # 再腾出一格: 下面这一次两种产物各占一格
	scrap.max_stack = ItemDB.DEFAULT_STACK
	changes[0] = 0
	var scrap0 := inv.count_of("iron_scrap")
	var shard0 := inv.count_of("element_shard")
	rng.seed = 5
	r = inv.disassemble(sr, rng)
	g = r["got"]
	_check(int(r["result"]) == Inventory.Forge.OK and inv.stack_at(sr) == null and g.size() == 2 and int(g.get("iron_scrap", 0)) >= 4 and int(g.get("iron_scrap", 0)) <= 10
		and int(g.get("element_shard", 0)) >= 1 and int(g.get("element_shard", 0)) <= 2 and inv.count_of("iron_scrap") == scrap0 + int(g["iron_scrap"])
		and inv.count_of("element_shard") == shard0 + int(g["element_shard"]) and changes[0] == 1 and inv.gold == 150,
		"DISASSEMBLE: the uncommon iron sword comes apart into 4-10 iron scrap and 1-2 elemental shards, which land in the materials page; no gold moves")
	r = inv.disassemble(sr)
	_check(int(r["result"]) == Inventory.Forge.CANNOT and changes[0] == 1, "DISASSEMBLE: the emptied slot cannot be taken apart again")

	# ---- 套装: 穿着同一个套装、没磨损的部件到了几件, 那一档生效
	inv = Inventory.new()
	inv.level = 20
	inv.apply_starter(ItemDB.starter())
	inv.add_gold(1000)
	inv.add(jacket)
	inv.add(badge)
	var coat_ref := Inventory.Ref.equip("top")
	inv.equip_from(_ref_of(inv, "scout_jacket"))
	_check(inv.set_counts() == {"scout": 1} and inv.stat_totals()["move_speed"] == 3.0 and not inv.stat_totals().has("hit"),
		"SET: one piece of the Scout's Kit alone gives nothing beyond its own stats (the boots' +3%% move speed is all there is)")
	inv.equip_from(_ref_of(inv, "scout_badge"))
	_check(inv.set_counts() == {"scout": 2} and inv.stat_totals()["move_speed"] == 6.0 and inv.stat_totals()["hit"] == 2.0, "SET: with both pieces worn the 2-piece bonus counts: +3%% move speed and +2%% hit rate")
	inv.stack_at(coat_ref).plus = 2
	_check(inv.stat_totals()["def"] == 56.0, "SET: a reinforced piece's bonus counts with its own stats (56 defence in all with a +2 jacket)")
	inv.stack_at(coat_ref).durability = 0.0
	inv.wear("hit")
	_check(inv.set_counts() == {"scout": 1} and inv.stat_totals()["move_speed"] == 3.0 and not inv.stat_totals().has("hit") and inv.stat_totals()["def"] == 28.0,
		"SET: a worn-out piece no longer counts towards the set, and loses its own and its reinforcement's stats")
	_check(inv.repair(coat_ref) and inv.set_counts() == {"scout": 2} and inv.stat_totals()["hit"] == 2.0 and inv.stat_totals()["def"] == 56.0, "SET: repairing it brings the set bonus and the stats back")

	# ---- 整理: 装备整件地挪, 强化等级 / 耐久跟着走, 同一种里强化高的在前
	inv = Inventory.new()
	inv.add(sword, 3)
	inv.add(training)
	var s0: ItemStack = inv.stack_at(Inventory.Ref.bag("equipment", 0))
	var s1: ItemStack = inv.stack_at(Inventory.Ref.bag("equipment", 1))
	var s2: ItemStack = inv.stack_at(Inventory.Ref.bag("equipment", 2))
	s1.plus = 3
	s1.durability = 10.0
	s0.durability = 20.0
	inv.sort_tab("equipment")
	_check(inv.stack_at(Inventory.Ref.bag("equipment", 0)) == s1 and inv.stack_at(Inventory.Ref.bag("equipment", 1)) == s2 and inv.stack_at(Inventory.Ref.bag("equipment", 2)) == s0
		and inv.stack_at(Inventory.Ref.bag("equipment", 3)).def == training and inv.stack_at(Inventory.Ref.bag("equipment", 4)) == null,
		"SORT: sorting moves gear whole - the very same stacks, +3 and worn as they were; within a kind the highest reinforcement (then the most durability) comes first")

	# ---- 买卖: 卖出去再买回来还是那一件; 商店里买的是新的
	inv = Inventory.new()
	inv.add_gold(1000)
	inv.add(sword)
	s1 = inv.stack_at(Inventory.Ref.bag("equipment", 0))
	s1.plus = 2
	s1.durability = 12.0
	_check(inv.sell("forge", Inventory.Ref.bag("equipment", 0)) == Inventory.Trade.OK
		and inv.buyback_of("forge") == [{"id": "iron_sword", "count": 1, "plus": 2, "durability": 12.0, "total": 30}] and inv.gold == 1030
		and inv.buy_back("forge", 0) == Inventory.Trade.OK and inv.stack_at(Inventory.Ref.bag("equipment", 0)).plus == 2 and inv.stack_at(Inventory.Ref.bag("equipment", 0)).durability == 12.0
		and inv.gold == 1000, "TRADE: a +2 sword sold for 30 G is remembered as that sword and bought back for 30 G as it is - +2, 12/24")
	_check(inv.buy("forge", 0) == Inventory.Trade.OK and inv.buyback_of("forge").is_empty() and inv.stack_at(Inventory.Ref.bag("equipment", 1)).def == training
		and inv.stack_at(Inventory.Ref.bag("equipment", 1)).plus == 0 and inv.stack_at(Inventory.Ref.bag("equipment", 1)).durability == 24.0,
		"TRADE: what the shop sells is always new - unreinforced and at full durability")

# ---------------------------------------------------------------- 装备的进阶: 打起来的时候
## 打中一下武器磨、被打中一下防具磨(别人打中的不算人物打的); 磨到 0 头顶报一声、属性当场掉; 磨了要存盘;
## 地上强化过的装备捡起来还是那一件; 扩展券在快捷栏上用掉就多开一行, 行都开满了再用不算
func _test_gear_battle() -> void:
	var main := await _spawn_main()
	var game := _game(main)
	var player := _player(main)
	var inv := player.inventory
	var weapon: ItemStack = inv.equipped["weapon"]
	var coat: ItemStack = inv.equipped["top"]
	var worn := [0]
	var broken: Array = []
	inv.worn.connect(func() -> void: worn[0] += 1)
	inv.gear_worn_out.connect(func(s: ItemStack) -> void: broken.append(s))
	_pacify(main)
	var lane := 416.0
	player.accuracy = 1000.0
	var slime := _spawn_monster(main, "slime", Vector2(672.0, lane))
	slime.max_hp = 5000
	slime.hp = 5000
	player.global_position = _at(main, Vector2(620.0, lane))
	player.facing = 1
	await _step(2)
	var writes: int = SaveDB.writes
	player.start_attack(player.basic_combo[0])
	await _step(8)
	_check(slime.hp < 5000 and is_equal_approx(weapon.durability, 23.8) and is_equal_approx(coat.durability, 32.0) and worn[0] == 1 and broken.is_empty(),
		"WEAR IN BATTLE: a landed hit wears the weapon by 0.2 (worn once); armour is untouched")
	await _step(40)   # 动作播完
	slime.global_position = _at(main, Vector2(672.0, lane))
	slime.hp = 5000
	writes = SaveDB.writes
	player.start_attack(player.basic_combo[0])
	await _step(8)
	_check(slime.hp < 5000 and worn[0] == 2 and is_equal_approx(weapon.durability, 23.6) and SaveDB.writes == writes + 1,
		"WEAR IN BATTLE: a second hit wears again, and the durability goes into the save at the end of that frame")
	await _step(40)
	slime.global_position = player.global_position + Vector2(52.0, 0.0)
	slime.facing = -1
	var hp0 := player.hp
	# 没有特殊能力条的人物照样磨
	var special0: float = player.max_special
	player.max_special = 0.0
	var no_gauge: bool = not player.has_special()
	slime.start_attack(slime.attack)
	var hurt := await _until(func() -> bool: return worn[0] >= 3, 90)
	player.max_special = special0
	_check(no_gauge and hurt and player.hp < hp0 and is_equal_approx(coat.durability, 31.5) and is_equal_approx(weapon.durability, 23.6) and worn[0] == 3,
		"WEAR IN BATTLE: a hit the character takes wears every armour piece by 0.5 - worn once for the whole hit, the weapon not - and a character without the special gauge wears all the same")
	await _step(40)
	player.global_position = _at(main, Vector2(620.0, lane))
	slime.global_position = _at(main, Vector2(672.0, lane))
	slime.hp = 5000
	var power0 := player.attack_power
	weapon.durability = 0.2
	player.start_attack(player.basic_combo[0])
	await _step(8)
	_check(weapon.is_broken() and broken == [weapon] and player.attack_power == power0 - 12 and _floating(main, "Training Sword worn out"),
		"WEAR IN BATTLE: the hit that uses up the weapon's last durability wears it out - a line names it over the character and the attack power drops at once")
	worn[0] = 0
	player._on_hit_landed(slime, slime, Hitbox.new(slime, slime.attack), 5)
	_check(worn[0] == 0, "WEAR IN BATTLE: a hit that is neither the character's own nor one they take (a summon's, a monster's on a monster) wears nothing")

	# ---- 地上强化过的装备捡起来还是那一件
	await _step(40)
	slime.free()
	var dropped := ItemStack.new(ItemDB.item("iron_sword"))
	dropped.plus = 3
	dropped.durability = 11.0
	var world: Node2D = player.get_parent()
	GroundItem.place(world, _room(main).arena, player.global_position + Vector2(10.0, 0.0), dropped)
	await _step(2)
	_check(player.try_pick_up() and inv.stack_at(Inventory.Ref.bag("equipment", 4)) == dropped and dropped.plus == 3 and dropped.durability == 11.0 and _ground(world).is_empty(),
		"PICKUP: a +3, 11/24 sword lying on the ground comes into the bag as that very stack")

	# ---- 扩展券: 快捷栏上用掉, 物品栏每一页多开一行, 窗口里第 4 行的格子跟着解锁
	var items: CanvasLayer = main.get_node("ItemUI")
	var used: Array = []
	player.item_used.connect(func(def: ItemDef, _result: Dictionary) -> void: used.append(def.id))
	inv.add(ItemDB.item("bag_ticket"))
	_check(inv.open_rows == 3 and items.slot_view(Inventory.Ref.bag("equipment", 18)).locked and not items.slot_view(Inventory.Ref.bag("equipment", 17)).locked
		and not items.slot_view(Inventory.Ref.equip("weapon")).locked, "EXPAND: the fourth row's slots are locked at first")
	var opened_slot: ItemSlot = items.slot_view(Inventory.Ref.bag("equipment", 18))
	var locked_bg := opened_slot._background()
	_check(inv.transfer(_ref_of(inv, "bag_ticket"), Inventory.Ref.quick(1)), "EXPAND: setup - a ticket goes onto the quick bar")
	await _press("quick_2")
	_check(inv.open_rows == 4 and inv.count_of("bag_ticket") == 0 and inv.stack_at(Inventory.Ref.quick(1)) == null and used == ["bag_ticket"] and _floating(main, "Inventory expanded")
		and not items.slot_view(Inventory.Ref.bag("equipment", 18)).locked and inv.stack_at(Inventory.Ref.bag("equipment", 18)) == null,
		"EXPAND: using a ticket from the quick bar opens the fourth row of every page, uses the ticket up and says so over the character")
	_check(locked_bg == opened_slot._locked_bg and opened_slot._background() == opened_slot._bg and opened_slot._bg.bg_color == opened_slot.OPEN_BG,
		"EXPAND: a slot that was locked goes back to the ordinary background once its row is open (it used to keep the locked one's darker colour)")
	inv.add(ItemDB.item("bag_ticket"))
	inv.transfer(_ref_of(inv, "bag_ticket"), Inventory.Ref.quick(1))
	used.clear()
	await _press("quick_2")
	_check(inv.open_rows == 4 and inv.count_of("bag_ticket") == 1 and used.is_empty() and inv.stack_at(Inventory.Ref.quick(1)) != null, "EXPAND: with every row open a ticket does nothing and is not used")
	await _drop(main)

# ---------------------------------------------------------------- 消耗品的效果: 规则
## 蓝药水、增益药水(同一瓶刷新不叠、不同的各挂各的、霸体、到点消失)、解除异常状态(所有 / 一种, 被控制着的时候也能用)、一段时间的免疫、
## SP 书、技能书(只教没学的, 等级 / 前置照查)。每一种都是"没效果不消耗", 做成了才扣一个、进冷却; item_used 报出发生了什么、头上飘什么
func _test_consumables() -> void:
	var main := await _spawn()
	var player := _player(main)
	var inv := player.inventory
	var book := player.skills
	var used: Array = []
	player.item_used.connect(func(def: ItemDef, result: Dictionary) -> void: used.append([def.id, result.duplicate(true)]))
	var slime := MonsterDB.spawn("slime")   # 上异常状态 / 挨打的时候当"对方"(不进场景树, 只借它的攻击力)
	var poison := {"kind": "poison", "chance": 100.0, "time": 6.0, "damage": 10.0}
	var burn := {"kind": "burn", "chance": 100.0, "time": 6.0, "damage": 10.0}
	var stun := {"kind": "stun", "chance": 100.0, "time": 6.0}

	# ---- 蓝药水
	inv.add(ItemDB.item("potion_mp_small"))
	var small := _ref_of(inv, "potion_mp_small")
	var want := roundi(30.0 * float(player.max_mp) / 100.0)
	player.mp = 10.0
	_check(player.use_consumable(small) and is_equal_approx(player.mp, 10.0 + float(want)) and inv.count_of("potion_mp_small") == 0 and inv.cooldown_left("potion_mp_small") > 4.0
		and used == [["potion_mp_small", {"mp": want}]] and _floating(main, "+%d MP" % want),
		"MP POTION: a small MP potion restores 30%% of MP MAX (%d), is used up, starts its cooldown, and is reported by item_used and over the character" % want)
	inv.add(ItemDB.item("potion_mp_large"))
	player.mp = 0.0
	var want60 := roundi(60.0 * float(player.max_mp) / 100.0)
	_check(player.use_consumable(_ref_of(inv, "potion_mp_large")) and is_equal_approx(player.mp, float(want60)) and inv.count_of("potion_mp_large") == 0
		and inv.cooldown_left("potion_mp_large") > 7.0 and used.back() == ["potion_mp_large", {"mp": want60}], "MP POTION: a large one restores 60% of MP MAX")
	var flat := _make_potion("t_mp_flat", {"mp": 40.0}, 7.0)
	inv.add(flat, 2)
	player.mp = float(player.max_mp)
	_check(not player.use_consumable(_ref_of(inv, "t_mp_flat")) and inv.count_of("t_mp_flat") == 2 and used.size() == 2 and inv.cooldown_left("t_mp_flat") == 0.0,
		"MP POTION: with MP MAX full it does nothing, is not used up and starts no cooldown")
	player.mp = float(player.max_mp - 5)
	_check(player.use_consumable(_ref_of(inv, "t_mp_flat")) and is_equal_approx(player.mp, float(player.max_mp)) and inv.count_of("t_mp_flat") == 1
		and used.back() == ["t_mp_flat", {"mp": 5}] and inv.cooldown_left("t_mp_flat") > 6.0,
		"MP POTION: a fixed amount tops MP up only to MP MAX (5 of its 40 here) and reports what it really restored")

	# 回血又回蓝的一瓶: 两样都算, 头上两句叠着
	var mix := _make_potion("t_mix", {"hp_pct": 30.0, "mp_pct": 30.0})
	inv.add(mix)
	player.hp = 10
	player.mp = 0.0
	var hp_want := mini(roundi(30.0 * float(player.max_hp) / 100.0), player.max_hp - 10)
	_check(player.use_consumable(_ref_of(inv, "t_mix")) and player.hp == 10 + hp_want and is_equal_approx(player.mp, float(want)) and inv.count_of("t_mix") == 0
		and used.back() == ["t_mix", {"hp": hp_want, "mp": want}] and _floating(main, "+%d HP" % hp_want) and _floating(main, "+%d MP" % want),
		"USE: one potion may restore HP and MP at once; both are reported and both float over the character")
	# 同一句话可能前面已经飘过一枚(小瓶蓝药也回了 24 点): 取最后飘出来的那一枚
	var last_float := func(text: String) -> FloatingText:
		var found: FloatingText = null
		for f in main.get_node("FX").get_children():
			if f is FloatingText and f.text == text:
				found = f
		return found
	_check(is_equal_approx((last_float.call("+%d HP" % hp_want) as FloatingText).position.y - (last_float.call("+%d MP" % want) as FloatingText).position.y, 26.0),
		"USE: several lines stack upwards (the MP line sits 26 px above the HP line) instead of covering each other")
	inv.add(mix)
	player.hp = player.max_hp
	player.mp = float(player.max_mp)
	_check(not player.use_consumable(_ref_of(inv, "t_mix")) and inv.count_of("t_mix") == 1 and used.size() == 4 and not player.use_consumable(Inventory.Ref.bag("material", 10)),
		"USE: with HP and MP both full that potion has no effect and stays in the bag; an empty slot cannot be used at all")

	# ---- 增益药水
	var str0: int = player.strength
	var atk0: int = player.attack_power
	inv.add(ItemDB.item("tonic_strength"), 3)
	var tonic := _ref_of(inv, "tonic_strength")
	var uses: int = used.size()
	var first: bool = player.buffs().is_empty() and player.use_consumable(tonic) and player.strength == str0 + 20 and player.attack_power > atk0 and player.buffs().size() == 1 \
		and player.buffs().has("tonic_strength") and is_equal_approx(float(player.buffs()["tonic_strength"]["left"]), 60.0) \
		and is_equal_approx(float(player.buffs()["tonic_strength"]["total"]), 60.0) and player.buffs()["tonic_strength"]["name"] == "Strength Tonic" \
		and player.buffs()["tonic_strength"]["icon"] == ItemDB.item("tonic_strength").icon and player.buffs()["tonic_strength"]["stats"] == {"str": 20.0} \
		and player.buffs()["tonic_strength"]["armor"] == false and inv.count_of("tonic_strength") == 2 and used.back() == ["tonic_strength", {"buff": true}] \
		and inv.cooldown_left("tonic_strength") == 0.0
	_check(first, "TONIC: a strength tonic raises Strength by 20 for 60 s (attack power follows), hangs on the character like a skill's buff, is used up and has no cooldown")
	# "一瓶的时长还全在"只在喝下去的同一帧里成立: 钟从下一帧起就在走
	_check(not player.use_consumable(tonic) and inv.count_of("tonic_strength") == 2 and used.size() == uses + 1 and player.buffs().size() == 1
		and is_equal_approx(float(player.buffs()["tonic_strength"]["left"]), 60.0),
		"TONIC: the same tonic again while a whole bottle's duration is still on does nothing and is not used up")
	player._tick_buffs(25.0)
	_check(is_equal_approx(float(player.buffs()["tonic_strength"]["left"]), 35.0) and player.use_consumable(tonic) and inv.count_of("tonic_strength") == 1
		and is_equal_approx(float(player.buffs()["tonic_strength"]["left"]), 60.0) and player.strength == str0 + 20,
		"TONIC: once less than a bottle's worth is left, another one refreshes it to 60 s - the bonus does not stack")
	await _step(2)
	var strip: Control = main.get_node("SkillUI")._buff_strip
	_check(strip.buffs.size() == 1 and strip.buffs.has("tonic_strength") and strip.statuses.is_empty(), "TONIC: the buff strip above the quick bar shows the tonic's icon")
	var crit0: float = player.crit_rate
	var mcrit0: float = player.magic_crit_rate
	inv.add(ItemDB.item("tonic_keen"))
	_check(player.use_consumable(_ref_of(inv, "tonic_keen")) and is_equal_approx(player.crit_rate, crit0 + 10.0) and is_equal_approx(player.magic_crit_rate, mcrit0 + 10.0)
		and player.buffs().size() == 2 and player.buffs().has("tonic_strength") and player.buffs().has("tonic_keen"),
		"TONIC: a different tonic stacks with the first (both critical rates +10%)")
	# _use_effect 自己就把能力重算了(扣一个的时候跟着 inventory.changed 还会再算一遍, 那是另一条路)
	# (手拼的增益要带上读配置之后才有的那两个键: name / armor)
	var solo := _make_potion("t_solo_buff", {"buff": {"name": "T Solo Buff", "time": 30.0, "stats": {"vit": 7.0}, "armor": false}})
	var vit0: int = player.vitality
	player._use_effect(solo)
	_check(player.vitality == vit0 + 7 and player.buffs().has("t_solo_buff") and player.buffs().size() == 3,
		"TONIC: applying a buff recomputes the character's stats at once (here Vitality +7), without waiting for anything else to trigger it")
	player.buffs().erase("t_solo_buff")
	player._refresh_stats()
	var def0: int = player.defense
	inv.add(ItemDB.item("tonic_ironhide"))
	var iron := _ref_of(inv, "tonic_ironhide")
	_check(not player.has_super_armor() and player.use_consumable(iron) and player.has_super_armor() and player.buffs()["tonic_ironhide"]["armor"] == true
		and player.defense > def0 and inv.cooldown_left("tonic_ironhide") > 29.0, "TONIC: an ironhide tonic gives super armor and defense for 10 s and starts its 30 s cooldown")
	var poke := AttackDef.make({"damage": 5, "hitstop": 0.0, "stun": 0.4, "knockback": 80.0})
	var hp0: int = player.hp
	player.take_hit(slime, Hitbox.new(slime, poke))
	_check(player.hp < hp0 and player.state != Entity.State.HURT and player.knockback == Vector2.ZERO and player.has_super_armor(),
		"TONIC: under the tonic a hit costs HP and nothing else - no flinch, no knockback")
	player._tick_buffs(10.5)
	_check(not player.has_super_armor() and not player.buffs().has("tonic_ironhide") and player.defense == def0 and player.buffs().size() == 2,
		"TONIC: when its 10 s are over the armor and the defense go with it; the other tonics are still on")
	player._tick_buffs(60.0)
	_check(player.buffs().is_empty() and player.strength == str0 and is_equal_approx(player.crit_rate, crit0) and is_equal_approx(player.magic_crit_rate, mcrit0),
		"TONIC: when the minute is over every bonus is gone")

	# 物品栏窗口里停在药水上: 提示框里写着它做什么
	var items: CanvasLayer = main.get_node("ItemUI")
	var tooltip: PanelContainer = items._tooltip
	await _press("toggle_inventory")
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())   # 消耗品那一页: 格子只在自己这一页显示着的时候才有
	await _mouse_move(items.slot_view(tonic).get_global_rect().get_center())
	_check(tooltip.visible and items._tt_name.text == "Strength Tonic" and items._tt_effect.text == "Use: Strength +20 for 60 s",
		"TONIC: hovering it in the inventory window shows what it does")
	await _mouse_move(OUTSIDE)
	await _press("toggle_inventory")
	_check(not tooltip.visible and not items.is_open(), "TONIC: (the window is closed again)")

	# ---- 解除异常状态: 一种 / 所有; 被控制着的时候照样能用
	_check(player.apply_ailment(poison, slime) and player.apply_ailment(burn, slime) and player.apply_ailment(stun, slime) and player.ailments.size() == 3
		and player.is_stunned() and player.is_disabled(), "CURE: setup - poison, burn and a stun on the character")
	inv.add(ItemDB.item("potion_antidote"), 2)
	var antidote := _ref_of(inv, "potion_antidote")
	_check(player.use_consumable(antidote) and not player.ailments.has("poison") and player.ailments.has("burn") and player.is_stunned() and inv.count_of("potion_antidote") == 1
		and used.back() == ["potion_antidote", {"cure": 1}] and inv.cooldown_left("potion_antidote") > 4.0,
		"CURE: an antidote takes off the poison and nothing else - it can be drunk while stunned")
	var poison_only := _make_potion("t_cure_poison", {"cure": "poison"}, 6.0)
	inv.add(poison_only)
	_check(not player.use_consumable(_ref_of(inv, "t_cure_poison")) and inv.count_of("t_cure_poison") == 1 and inv.cooldown_left("t_cure_poison") == 0.0,
		"CURE: a cure for a kind that is not on (the poison is gone) does nothing, is not used up and starts no cooldown")
	inv.add(ItemDB.item("potion_cure"))
	_check(inv.transfer(_ref_of(inv, "potion_cure"), Inventory.Ref.quick(5)), "CURE: setup - the cure-all goes onto quick slot 6")
	await _press("quick_6")
	_check(player.ailments.is_empty() and not player.is_stunned() and not player.is_disabled() and inv.count_of("potion_cure") == 0 and inv.quick[5] == null
		and used.back() == ["potion_cure", {"cure": 2}] and inv.cooldown_left("potion_cure") > 9.0,
		"CURE: the cure-all, drunk from the quick bar while stunned, takes off what is left - the burn and the stun - and frees the character")
	var burn_only := _make_potion("t_cure_burn", {"cure": "burn"}, 6.0)
	inv.add(burn_only)
	_check(not player.use_consumable(_ref_of(inv, "t_cure_burn")) and inv.count_of("t_cure_burn") == 1 and inv.cooldown_left("t_cure_burn") == 0.0,
		"CURE: with nothing at all on to cure, a cure does nothing, is not used up and starts no cooldown")

	# ---- 一段时间的免疫: 先解除所有异常状态, 再免疫几秒(只拦新上的)
	player.apply_ailment(stun, slime)
	inv.add(ItemDB.item("prism_immunity"))
	var prism := _ref_of(inv, "prism_immunity")
	_check(player.is_stunned() and player.use_consumable(prism) and player.ailments.is_empty() and is_equal_approx(player.ailment_immunity, 10.0)
		and used.back() == ["prism_immunity", {"cure": 1, "immunity": true}] and inv.cooldown_left("prism_immunity") > 29.0,
		"IMMUNITY: the prism cures what is on and keeps new ailments off for 10 s")
	var shown: Array = player.statuses()
	_check(shown.size() == 1 and shown[0]["name"] == "Ailment Immunity" and shown[0]["color"] == Entity.IMMUNITY_COLOR and is_equal_approx(float(shown[0]["left"]), 10.0)
		and is_equal_approx(float(shown[0]["total"]), 10.0) and shown[0]["control"] == false,
		"IMMUNITY: the immunity is one of the character's statuses (name, colour, time left, not a control)")
	var prism2 := _make_potion("t_prism2", {"cure": "all", "immunity": 10.0})
	inv.add(prism2, 2)
	# "还满着 10 秒"只在用的同一帧里成立(钟从下一帧起就在走)
	_check(not player.use_consumable(_ref_of(inv, "t_prism2")) and inv.count_of("t_prism2") == 2, "IMMUNITY: with a full 10 s still on, another prism has nothing to add and is not used up")
	await _step(2)
	_check(strip.statuses.size() == 1 and strip.statuses[0]["name"] == "Ailment Immunity", "IMMUNITY: the buff strip shows it after the tonics' icons")
	_check(not player.apply_ailment(poison, slime) and not player.try_ailment(stun, slime) and not player.try_ailment(burn, slime) and player.ailments.is_empty()
		and not player.is_stunned(), "IMMUNITY: while it lasts no ailment goes on - damage over time and control included")
	player._tick_ailments(8.0)
	_check(player.ailment_immunity < 2.0 and player.ailment_immunity > 1.0 and float(player.statuses()[0]["left"]) < 2.0 and is_equal_approx(float(player.statuses()[0]["total"]), 10.0),
		"IMMUNITY: its clock runs down")
	_check(player.use_consumable(_ref_of(inv, "t_prism2")) and inv.count_of("t_prism2") == 1 and is_equal_approx(player.ailment_immunity, 10.0)
		and is_equal_approx(float(player.statuses()[0]["total"]), 10.0) and used.back() == ["t_prism2", {"immunity": true}],
		"IMMUNITY: with less than a bottle's worth left another one refreshes it to 10 s")
	player._tick_ailments(10.5)
	_check(player.ailment_immunity == 0.0 and player.statuses().is_empty() and player.apply_ailment(poison, slime) and player.ailments.has("poison"),
		"IMMUNITY: when the time is over ailments go on again, and nothing shows among the statuses")
	player.ailments.clear()
	player._on_ailments_changed()
	# Entity 层: cure_ailments 对谁都一样; 控制解了星星收起来
	slime.apply_ailment(burn, player)
	slime.apply_ailment(stun, player)
	_check(slime.is_stunned() and slime.cure_ailments("burn") == 1 and slime.ailments.size() == 1 and slime.is_stunned() and slime.cure_ailments("burn") == 0
		and slime.cure_ailments("all") == 1 and slime.ailments.is_empty() and not slime.is_stunned() and not slime._stars.visible and slime.cure_ailments("all") == 0,
		"CURE: cure_ailments works the same on any entity - a monster here: one kind or all, 0 when there was nothing to take off, the stun stars go away")

	# ---- SP 书 / 技能书
	var sp0: int = book.sp_total
	var sp_left0: int = book.sp_left()
	inv.add(ItemDB.item("book_sp"))
	_check(player.use_consumable(_ref_of(inv, "book_sp")) and book.sp_total == sp0 + 5 and book.sp_left() == sp_left0 + 5 and inv.count_of("book_sp") == 0
		and used.back() == ["book_sp", {"sp": 5}] and _floating(main, "SP +5"), "SP TOME: reading the tome grants 5 SP, reported like level-up SP")
	var sp_now: int = book.sp_left()
	inv.add(ItemDB.item("book_rising"), 2)
	var manual := _ref_of(inv, "book_rising")
	_check(book.rank("rising_slash") == 0 and player.use_consumable(manual) and book.rank("rising_slash") == 1 and book.sp_total == sp0 + 5
		and book.sp_left() == sp_now - SkillDB.sp_spent(SkillDB.skill("rising_slash"), 1)
		and inv.count_of("book_rising") == 1 and used.back() == ["book_rising", {"learn": "rising_slash"}] and _floating(main, "Learned Rising Slash"),
		"MANUAL: the manual teaches Rising Slash Lv.1 - no SP is paid for it (SP gained is unchanged; the ledger counts the rank as spent, which is the SP it saved)")
	_check(not player.use_consumable(manual) and inv.count_of("book_rising") == 1 and book.rank("rising_slash") == 1,
		"MANUAL: once the skill is learned another manual does nothing and is not used up")
	var triple := _make_potion("t_manual_triple", {"learn": "triple_slash"})
	inv.add(triple)
	book.ranks["rising_slash"] = 3   # 前置够了, 看等级那一条
	_check(not player.use_consumable(_ref_of(inv, "t_manual_triple")) and inv.count_of("t_manual_triple") == 1 and book.rank("triple_slash") == 0,
		"MANUAL: a manual for a skill the character's level is too low for (Triple Slash needs Lv.5) does nothing - prerequisite or not")
	player.level = 20
	book.ranks["rising_slash"] = 1   # 等级够了, 看前置那一条
	_check(not player.use_consumable(_ref_of(inv, "t_manual_triple")) and book.rank("triple_slash") == 0, "MANUAL: ...nor one whose prerequisite is not met (Rising Slash Lv.3) - level or not")
	book.ranks["rising_slash"] = 3
	_check(player.use_consumable(_ref_of(inv, "t_manual_triple")) and book.rank("triple_slash") == 1
		and book.sp_left() == book.sp_total - SkillDB.sp_spent(SkillDB.skill("rising_slash"), 3) - SkillDB.sp_spent(SkillDB.skill("triple_slash"), 1)
		and used.back() == ["t_manual_triple", {"learn": "triple_slash"}], "MANUAL: with level and prerequisite met it teaches that skill")
	var ghost := _make_potion("t_manual_ghost", {"learn": "no_such"})
	inv.add(ghost)
	_check(not player.use_consumable(_ref_of(inv, "t_manual_ghost")) and inv.count_of("t_manual_ghost") == 1 and ItemDB.describe_effect(ghost.effect) == "",
		"MANUAL: a manual naming a skill that does not exist (the config loader reports it) does nothing and describes nothing")

	# ---- 死了: 免疫跟异常状态一起清掉, 死人用不了
	player.gain_ailment_immunity(30.0)
	player.hp = 1
	player.die()
	_check(player.ailment_immunity == 0.0 and player.statuses().is_empty() and not player.use_consumable(manual) and inv.count_of("book_rising") == 1,
		"USE: dying clears the immunity (like ailments and debuffs); the dead cannot use items")
	await _step(105)   # 等 Game 的复活计时器到点, 免得它等一会儿去碰已经释放的玩家
	slime.free()
	await _drop(main)

# ---------------------------------------------------------------- 装备的进阶: 界面
## 物品栏窗口里锁着的行(画着锁、提示怎么开、不接鼠标)、格子角上的强化等级、提示框里的强化 / 耐久 / 套装;
## 商店窗口多出来的三个页(修理 / 强化 / 分解): 货单、提示框、确认框、状态行; 换语言
func _test_gear_ui() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var inv := player.inventory
	var items: CanvasLayer = main.get_node("ItemUI")
	var tooltip: PanelContainer = items._tooltip
	# texts / colors: 提示框里一块的几行字 / 它们的颜色
	var texts := func(box: Control) -> PackedStringArray:
		var out := PackedStringArray()
		for l in box.get_children():
			out.append((l as Label).text)
		return out
	var colors := func(box: Control) -> Array:
		var out := []
		for l in box.get_children():
			out.append((l as Label).get_theme_color("font_color"))
		return out
	var at := func(ref: Inventory.Ref) -> Vector2:
		return items.slot_view(ref).get_global_rect().get_center()

	# ---- 锁着的行
	await _mouse_move(OUTSIDE)
	await _press("toggle_inventory")
	var locked := Inventory.Ref.bag("equipment", 18)
	_check(items.is_open() and items.slot_view(locked).locked and not items.slot_view(Inventory.Ref.bag("equipment", 17)).locked
		and not items.slot_view(Inventory.Ref.equip("weapon")).locked, "UI: the inventory window draws the gear page's fourth row as locked")
	await _mouse_click(items._tab_buttons[2].get_global_rect().get_center())
	_check(items.slot_view(Inventory.Ref.bag("material", 18)).locked and not items.slot_view(Inventory.Ref.bag("material", 17)).locked and items.slot_view(locked) == null,
		"UI: the materials page's fourth row is locked too (only the shown page has slots)")
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())
	var locked_at: Vector2 = at.call(locked)
	await _mouse_move(locked_at)
	_check(tooltip.visible and items._tt_name.text == "Locked" and items._tt_kind.text == "Use a Bag Expansion Ticket to open this row" and items._tt_hint.text == ""
		and items._tt_price.text == "" and not items._tt_stats.visible and not items._tt_durability.visible and items._tt_desc.text == "", "UI: hovering a locked slot says how to open the row and nothing else")
	await _mouse_click(locked_at)
	await _mouse_click(locked_at, MOUSE_BUTTON_RIGHT)
	_check(items.hand() == null and not items.confirm_open() and inv.stack_at(locked) == null, "UI: clicking a locked slot does nothing - nothing is picked up, no dialog opens")
	_check(items._slot_at(locked_at) == null and items._slot_at(at.call(Inventory.Ref.bag("equipment", 17))) != null, "UI: a locked slot is not found by position, so nothing can be dropped onto it")

	# ---- 提示框: 耐久 / 强化 / 磨损
	var weapon := Inventory.Ref.equip("weapon")
	await _mouse_move(at.call(weapon))
	_check(tooltip.visible and items._tt_name.text == "Training Sword" and items._tt_durability.visible and items._tt_durability.text == "Durability  24/24"
		and not items._tt_enhance.visible and not items._tt_set.visible, "UI: a worn piece's tooltip shows its durability (24/24); a plain piece has no reinforcement or set block")
	inv.wear("attack")
	_check(items._tt_durability.text == "Durability  24/24" and inv.stack_at(weapon).durability_shown() == 24, "UI: a little wear does not show yet - 23.8 still reads 24/24 (what is left rounds up)")
	for i in 4:
		inv.wear("attack")
	_check(items._tt_durability.text == "Durability  23/24" and items._tt_name.text == "Training Sword", "UI: while the tooltip is open, wearing the piece rewrites its durability line")
	var sword := Inventory.Ref.bag("equipment", 0)
	var s: ItemStack = inv.stack_at(sword)
	s.plus = 2
	s.durability = 20.0
	inv.changed.emit()
	_check(items.slot_view(sword).plus_text() == "+2" and items.slot_view(weapon).plus_text() == "", "UI: a reinforced piece shows its level in the corner of its slot (+2)")
	await _mouse_move(at.call(sword))
	_check(tooltip.visible and items._tt_name.text == "+2 Iron Sword" and items._tt_enhance.visible and items._tt_enhance.text == "Reinforce +2: Physical Attack (Ignore Defense) +6 · Magic Attack (Ignore Defense) +6"
		and items._tt_durability.text == "Durability  20/24", "UI: its tooltip names it '+2 Iron Sword' and lists what the reinforcement adds (attack that ignores defense, task 84) and its durability")
	s.durability = 0.0
	inv.changed.emit()
	_check(items._tt_durability.text == "Durability  0/24  ·  worn out, its stats are off" and items._tt_durability.get_theme_color("font_color") == UiKit.BAD,
		"UI: a worn-out piece's tooltip says its stats are off, in red")
	s.durability = 24.0
	s.plus = 0
	inv.changed.emit()

	# ---- 提示框: 套装
	inv.level = 20
	inv.add(ItemDB.item("scout_jacket"))
	inv.add(ItemDB.item("scout_badge"))
	await _mouse_move(at.call(_ref_of(inv, "scout_jacket")))
	var names: Array = [texts.call(items._tt_set)[2], texts.call(items._tt_set)[3]]
	var both: bool = names == ["Scout Jacket", "Scout's Badge"] or names == ["Scout's Badge", "Scout Jacket"]
	_check(tooltip.visible and items._tt_set.visible and texts.call(items._tt_set).size() == 4 and texts.call(items._tt_set)[0] == "Set  ·  Scout's Kit  (0/2)"
		and texts.call(items._tt_set)[1] == "2 pieces: Move Speed +3% · Hit Rate +2%" and colors.call(items._tt_set)[1] == UiKit.HINT and both
		and colors.call(items._tt_set)[2] == UiKit.HINT and colors.call(items._tt_set)[3] == UiKit.HINT,
		"UI: a set piece's tooltip names the set, counts what is worn (0/2), lists its bonus in grey and names the pieces")
	inv.equip_from(_ref_of(inv, "scout_jacket"))
	inv.equip_from(_ref_of(inv, "scout_badge"))
	await _mouse_move(at.call(Inventory.Ref.equip("top")))
	_check(items._tt_name.text == "Scout Jacket" and texts.call(items._tt_set)[0] == "Set  ·  Scout's Kit  (2/2)" and colors.call(items._tt_set)[1] == UiKit.GOOD
		and colors.call(items._tt_set)[2] == UiKit.KEY and colors.call(items._tt_set)[3] == UiKit.KEY, "UI: with both pieces worn the tooltip counts 2/2, the bonus line turns green and both names gold")
	var bonus: Dictionary = ItemDB.item_set("scout").bonuses[0]
	bonus["pieces"] = 1
	items._refresh()
	_check(texts.call(items._tt_set)[1] == "1 piece: Move Speed +3% · Hit Rate +2%", "UI: a one-piece tier reads '1 piece'")
	bonus["pieces"] = 2
	inv.stack_at(Inventory.Ref.equip("top")).durability = 0.0
	inv.changed.emit()
	var jacket_i: int = texts.call(items._tt_set).find("Scout Jacket")
	_check(texts.call(items._tt_set)[0] == "Set  ·  Scout's Kit  (1/2)" and colors.call(items._tt_set)[1] == UiKit.HINT and jacket_i >= 2
		and colors.call(items._tt_set)[jacket_i] == UiKit.HINT and colors.call(items._tt_set)[5 - jacket_i] == UiKit.KEY,
		"UI: a piece worn out no longer counts in the tooltip (1/2): its name goes grey and the bonus is off")
	inv.stack_at(Inventory.Ref.equip("top")).durability = 32.0
	inv.stack_at(weapon).plus = 1
	inv.changed.emit()

	# ---- 铁匠铺多出来的三个页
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
	# row_at: 货单的第 index 行在屏幕上的中点, 货单比窗口长的时候先把它滚进来(一行 30 + 间距 3, 一次露 6 行)
	# hover_row / click_row: 鼠标先挪开再停到 / 点在这一行上(货单重画过之后要重新停上去才有提示框)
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
	var tab_button := func(i: int) -> Vector2:
		return shop_ui.tab_button(i).get_global_rect().get_center()
	_check(shop_ui.is_open() and shop_ui.tabs() == [ShopUI.Tab.BUY, ShopUI.Tab.SELL, ShopUI.Tab.BUYBACK, ShopUI.Tab.REPAIR, ShopUI.Tab.ENHANCE, ShopUI.Tab.DISASSEMBLE, ShopUI.Tab.REROLL, ShopUI.Tab.IMPRINT]
		and shop_ui.tab_button(3).text == "Repair" and shop_ui.tab_button(4).text == "Reinforce" and shop_ui.tab_button(5).text == "Disassemble" and shop_ui.tab_button(6).text == "Reroll"
		and not shop_ui.repair_all_button().is_visible_in_tree(), "SHOP UI: the forge adds Repair, Reinforce, Disassemble, Reroll and Imprint")

	# 修理页
	inv.add_gold(1000)
	var gold0 := inv.gold
	await _mouse_click(tab_button.call(3))
	await _step(1)
	_check(shop_ui.tab() == ShopUI.Tab.REPAIR and shop_ui.row_count() == 1 and row_of.call("training_sword") == 0 and shop_ui.row(0).name_text() == "+1 Training Sword"
		and shop_ui.row(0).note_text() == "23/24" and shop_ui.row(0).right_text() == "2 G" and shop_ui.repair_all_button().is_visible_in_tree()
		and shop_ui.repair_all_button().text == "Repair all  -2 G" and shop_ui.hint_text() == "Click: repair it      Repair all: every worn piece",
		"SHOP UI: the Repair page lists worn pieces only - a reinforced one under its level - with its durability, its bill and a Repair all button")
	for i in 2:
		inv.wear("hit")   # 磨损只发 worn(磨到 0 才发 changed): 商店自己听着它重写, 不用别人再补一个 changed
	var j: int = row_of.call("scout_jacket")
	_check(shop_ui.row_count() == 6 and shop_ui.row(j).name_text() == "Scout Jacket" and shop_ui.row(j).note_text() == "31/32" and shop_ui.row(j).price == 7
		and shop_ui.row(j).right_text() == "7 G" and shop_ui.repair_all_button().text == "Repair all  -17 G" and not shop_ui.repair_all_button().disabled,
		"SHOP UI: after two hits taken the five armour pieces join the list (31/32) on the worn signal alone; Repair all names the total (17 G)")
	await hover_row.call(0)
	_check(tooltip.visible and items._tt_name.text == "+1 Training Sword" and items._tt_durability.text == "Durability  23/24"
		and items._tt_enhance.text == "Reinforce +1: Physical Attack (Ignore Defense) +3 · Magic Attack (Ignore Defense) +3" and items._tt_price.text == "Repair cost  2 G"
		and items._tt_hint.text == "Click: repair it      Repair all: every worn piece",
		"SHOP UI: hovering a line shows the piece's tooltip - reinforcement, durability - with the repair bill as its price line")
	await click_row.call(0)
	_check(inv.stack_at(weapon).durability == 24.0 and inv.gold == gold0 - 2 and shop_ui.status_text() == "Repaired  -2 G" and shop_ui.row_count() == 5,
		"SHOP UI: clicking a line repairs that piece, and the status line says what it cost")
	await _mouse_click(shop_ui.repair_all_button().get_global_rect().get_center())
	await _step(1)
	_check(inv.repair_costs() == 0 and inv.gold == gold0 - 17 and shop_ui.status_text() == "Repaired all  -15 G" and shop_ui.row_count() == 0
		and shop_ui.empty_text() == "Nothing to repair" and shop_ui.repair_all_button().text == "Repair all", "SHOP UI: Repair all fixes everything left for 15 G, then the list is empty again")
	_check(shop_ui.repair_all_button().disabled, "SHOP UI: with nothing to repair the Repair all button is greyed out - it used to answer Not enough gold")
	shop_ui._on_repair_all()   # 按钮灰着点不到; 规则自己也分得清: 没什么可修的时候说的是这一句, 不是钱不够
	await _step(1)
	_check(inv.gold == gold0 - 17 and shop_ui.status_text() == "Nothing to repair", "SHOP UI: asked to repair with nothing worn, the status line says Nothing to repair, not that the gold is short")
	inv.spend_gold(inv.gold)
	inv.stack_at(weapon).durability = 0.0
	inv.changed.emit()
	_check(row_of.call("training_sword") == 0 and shop_ui.row(0).note_text() == "0/24" and shop_ui.row(0).price == 48 and shop_ui.repair_all_button().text == "Repair all  -48 G",
		"SHOP UI: a worn-out piece is listed as 0/24 with the bill for all 24 points")
	await click_row.call(0)
	_check(inv.stack_at(weapon).is_broken() and inv.gold == 0 and shop_ui.status_text() == "Not enough gold", "SHOP UI: without the gold nothing is repaired and the status line says so")
	# 列表是旧的(这一行还在, 其实已经不用修了——耐久是不经过信号改回来的): 点它什么都不做, 不报"钱不够"
	inv.stack_at(weapon).durability = 24.0
	shop_ui._on_repair_all()
	await _step(1)
	await click_row.call(0)
	_check(shop_ui.status_text() == "Nothing to repair" and inv.gold == 0 and inv.stack_at(weapon).durability == 24.0,
		"SHOP UI: a line that is out of date (its piece is whole again, changed without a signal) does nothing when clicked - it does not answer Not enough gold")
	inv.stack_at(weapon).durability = 0.0
	inv.changed.emit()   # 摆回磨损了的样子
	inv.add_gold(100)
	await _mouse_click(shop_ui.repair_all_button().get_global_rect().get_center())
	await _step(1)
	_check(inv.repair_costs() == 0 and inv.gold == 52 and shop_ui.status_text() == "Repaired all  -48 G", "SHOP UI: with the gold, Repair all fixes the worn-out piece too")

	# 强化页
	inv.add_gold(10000)
	await _mouse_click(tab_button.call(4))
	await _step(1)
	var e: int = row_of.call("iron_sword")
	_check(shop_ui.tab() == ShopUI.Tab.ENHANCE and shop_ui.row_count() == 11 and row_of.call("training_sword") == 0 and row_of.call("novice_medal") == -1 and e == 7
		and shop_ui.row(0).name_text() == "+1 Training Sword" and shop_ui.row(0).note_text() == "→ +2" and shop_ui.row(e).note_text() == "→ +1" and shop_ui.row(e).right_text() == "100%  ·  60 G"
		and shop_ui.hint_text() == "Click: reinforce      gold and materials are spent whether it succeeds or fails",
		"SHOP UI: the Reinforce page lists what can be reinforced and is not at the top - worn pieces first, then the bag's gear; titles are left out")
	await hover_row.call(e)
	_check(tooltip.visible and items._tt_name.text == "Iron Sword" and items._tt_price.text == "Cost  60 G" and texts.call(items._tt_extra) == PackedStringArray(["Success rate  100%"])
		and items._tt_extra.is_visible_in_tree() and items._tt_hint.text == "Click: reinforce      gold and materials are spent whether it succeeds or fails",
		"SHOP UI: hovering a line shows the piece's tooltip with the cost as its price line and the success rate under the description")
	s = inv.stack_at(_ref_of(inv, "iron_sword"))
	s.plus = 3
	s.durability = 20.0
	inv.changed.emit()
	await hover_row.call(e)
	_check(shop_ui.row(e).name_text() == "+3 Iron Sword" and shop_ui.row(e).note_text() == "→ +4" and shop_ui.row(e).right_text() == "95%  ·  96 G + 2 Iron Scrap"
		and items._tt_name.text == "+3 Iron Sword" and items._tt_durability.is_visible_in_tree() and items._tt_durability.text == "Durability  20/24" and items._tt_price.text == "Cost  96 G + 2 Iron Scrap"
		and texts.call(items._tt_extra) == PackedStringArray(["Success rate  95%", "On failure: down by 1 level"]),
		"SHOP UI: a +3 sword is listed as '+3 Iron Sword', next +4: 95%, 96 G + 2 iron scrap; its tooltip adds what a failure does")
	gold0 = inv.gold
	await click_row.call(e)
	_check(s.plus == 3 and inv.gold == gold0 and shop_ui.status_text() == "Not enough Iron Scrap" and shop_ui.row(e).too_dear,
		"SHOP UI: without the materials nothing is reinforced and the status line names what is missing; with the gold but not the scrap the line counts as too dear")
	inv.add(ItemDB.item("iron_scrap"), 2)
	await _step(1)
	_check(not shop_ui.row(e).too_dear, "SHOP UI: with the gold and the scrap both in hand the line is no longer too dear")
	await click_row.call(e)
	_check(s.plus != 3 and inv.gold == gold0 - 96 and inv.count_of("iron_scrap") == 0 and (shop_ui.status_text() == "Reinforced  +4" or shop_ui.status_text() == "Reinforce failed  +2")
		and (s.plus == 4 or s.plus == 2), "SHOP UI: with the materials the click reinforces - at 95% it either works or drops one level; the price is paid either way")
	# 可能损坏的那一步先弹确认框
	var w: ItemStack = inv.stack_at(weapon)
	w.plus = 10
	inv.changed.emit()
	var wi: int = row_of.call("training_sword")
	await hover_row.call(wi)
	_check(wi == 0 and shop_ui.row(wi).note_text() == "→ +11" and shop_ui.row(wi).right_text() == "35%  ·  150 G + 2 Iron Scrap"
		and texts.call(items._tt_extra) == PackedStringArray(["Success rate  35%", "On failure: down by 3 levels"]),
		"SHOP UI: a +10 weapon's line is 35% and its price; its tooltip says a failure drops it by 3 levels")
	w.plus = GearDB.max_plus("weapon")
	inv.changed.emit()
	_check(row_of.call("training_sword") == -1 and shop_ui.row_count() == 10, "SHOP UI: a piece reinforced to the top is no longer listed")
	w.plus = 12
	inv.add(ItemDB.item("iron_scrap"), 9)
	gold0 = inv.gold
	await hover_row.call(wi)
	_check(shop_ui.row(wi).note_text() == "→ +13" and shop_ui.row(wi).right_text() == "25%  ·  170 G + 3 Iron Scrap"
		and texts.call(items._tt_extra) == PackedStringArray(["Success rate  25%", "On failure: the item is destroyed", "Protection ticket  ·  none in the bag"]),
		"SHOP UI: a +12 weapon's next step is the one that can destroy it - the line and its tooltip say so (and that no protection ticket is in the bag, task 84)")
	await click_row.call(wi)
	_check(shop_ui.confirm_open() and shop_ui.confirm_title_text() == "Reinforce this item?" and shop_ui.confirm_name_text() == "+12 Training Sword"
		and shop_ui.confirm_hint_text() == "Success rate 25%. If it fails, the item is destroyed." and shop_ui.confirm_yes().text == "Reinforce" and w.plus == 12
		and inv.gold == gold0 and inv.count_of("iron_scrap") == 9, "SHOP UI: a step that may destroy the piece asks first - the piece, the chance and the consequence are spelled out; nothing has moved")
	await _mouse_click(shop_ui.confirm_cancel().get_global_rect().get_center())
	await _step(1)
	_check(not shop_ui.confirm_open() and w.plus == 12 and inv.gold == gold0, "SHOP UI: Cancel keeps the piece as it is")
	await click_row.call(wi)
	await _press("ui_cancel")
	_check(not shop_ui.confirm_open() and shop_ui.is_open() and w.plus == 12, "SHOP UI: Esc closes the confirmation and leaves the shop open")
	await click_row.call(wi)
	await _mouse_click(shop_ui.confirm_yes().get_global_rect().get_center())
	await _step(1)
	var gone: bool = inv.stack_at(weapon) == null
	_check(not shop_ui.confirm_open() and inv.gold == gold0 - 170 and inv.count_of("iron_scrap") == 6 and (w.plus == 13 or gone)
		and (shop_ui.status_text() == "Reinforced  +13" or shop_ui.status_text() == "Reinforce failed  ·  the item was destroyed") and (gone or row_of.call("training_sword") == -1),
		"SHOP UI: confirming rolls it - at 25% the weapon comes out +13 or is destroyed; the gold and the scrap are gone either way, and a +13 weapon is no longer listed")

	# 分解页
	await _mouse_move(OUTSIDE)
	await _mouse_click(tab_button.call(5))
	await _step(1)
	var d: int = row_of.call("iron_sword")
	_check(shop_ui.tab() == ShopUI.Tab.DISASSEMBLE and d == 0 and shop_ui.row(d).name_text().begins_with("+") and shop_ui.row(d).right_text() == "→ 4-10 Iron Scrap + 1-2 Elemental Shard"
		and row_of.call("leather_coat") == 4 and row_of.call("training_sword") == -1 and row_of.call("scout_badge") == -1 and row_of.call("slime_jelly") == -1
		and shop_ui.hint_text() == "Click: disassemble      rare or better asks first", "SHOP UI: the Disassemble page lists the bag's gear only - not what is worn, not materials - with what each piece gives")
	await hover_row.call(d)
	_check(tooltip.visible and items._tt_name.text == "+%d Iron Sword" % s.plus and items._tt_price.text == "Gives  4-10 Iron Scrap + 1-2 Elemental Shard"
		and items._tt_hint.text == "Click: disassemble      rare or better asks first" and not items._tt_extra.is_visible_in_tree(), "SHOP UI: hovering a line shows what the piece gives in the price line")
	var scrap0: int = inv.count_of("iron_scrap")
	var shard0: int = inv.count_of("element_shard")
	await click_row.call(d)
	var got: int = inv.count_of("iron_scrap") - scrap0
	_check(inv.count_of("iron_sword") == 0 and got >= 4 and got <= 10 and inv.count_of("element_shard") >= shard0 + 1 and inv.count_of("element_shard") <= shard0 + 2
		and shop_ui.status_text().begins_with("Disassembled  ·  got ") and shop_ui.status_text().contains("%d Iron Scrap" % got) and shop_ui.status_text().contains("Elemental Shard"),
		"SHOP UI: clicking an uncommon piece takes it apart at once; the status line says what came out")
	inv.add(ItemDB.item("knight_blade"))
	var kb: int = row_of.call("knight_blade")
	await click_row.call(kb)
	_check(shop_ui.confirm_open() and shop_ui.confirm_title_text() == "Disassemble this item?" and shop_ui.confirm_name_text() == "Knight's Blade"
		and shop_ui.confirm_hint_text() == "It is taken apart for materials. This cannot be undone." and shop_ui.confirm_yes().text == "Disassemble" and inv.count_of("knight_blade") == 1,
		"SHOP UI: a rare piece asks before it is taken apart, and says it cannot be undone")
	await _mouse_click(shop_ui.confirm_cancel().get_global_rect().get_center())
	await _step(1)
	_check(not shop_ui.confirm_open() and inv.count_of("knight_blade") == 1, "SHOP UI: Cancel keeps it whole")
	# 确认框开着的时候那一格里换了东西(这一件被拿走了): 确认了也不办
	await click_row.call(kb)
	var shards_before: int = inv.count_of("element_shard")
	var blade: ItemStack = inv.take(_ref_of(inv, "knight_blade"))
	_check(shop_ui.confirm_open() and blade != null and blade.def.id == "knight_blade", "SHOP UI: setup - the confirmation stays open while the piece leaves its slot")
	await _mouse_click(shop_ui.confirm_yes().get_global_rect().get_center())
	await _step(1)
	_check(not shop_ui.confirm_open() and inv.count_of("knight_blade") == 0 and inv.count_of("element_shard") == shards_before and shop_ui.row_count() == 4,
		"SHOP UI: confirming does nothing when the slot no longer holds that piece")
	# 那一格空了之后又放进了别的(不用确认的)装备: 确认的是记下来的那一件, 这一格里的这件不拆
	inv.add(blade.def)
	kb = row_of.call("knight_blade")
	await click_row.call(kb)
	var kb_ref: Inventory.Ref = _ref_of(inv, "knight_blade")
	var coat_ref: Inventory.Ref = _ref_of(inv, "leather_coat")
	var moved_away: ItemStack = inv.take(kb_ref)
	inv.transfer(coat_ref, kb_ref)
	await _step(1)
	_check(shop_ui.confirm_open() and moved_away != null and moved_away.def.id == "knight_blade" and inv.stack_at(kb_ref) != null and inv.stack_at(kb_ref).def.id == "leather_coat",
		"SHOP UI: setup - the confirmation is still up, and a different piece now sits in the slot it was about")
	await _mouse_click(shop_ui.confirm_yes().get_global_rect().get_center())
	await _step(1)
	_check(not shop_ui.confirm_open() and inv.count_of("leather_coat") == 1 and inv.count_of("element_shard") == shards_before,
		"SHOP UI: confirming then takes nothing apart - not the other piece that was put into the slot meanwhile")
	inv.add(blade.def)
	kb = row_of.call("knight_blade")
	shards_before = inv.count_of("element_shard")
	await click_row.call(kb)
	var asked: bool = shop_ui.confirm_open() and shop_ui.confirm_name_text() == "Knight's Blade"
	await _mouse_click(shop_ui.confirm_yes().get_global_rect().get_center())
	await _step(1)
	_check(asked and inv.count_of("knight_blade") == 0 and not shop_ui.confirm_open() and inv.count_of("element_shard") >= shards_before + 7
		and shop_ui.status_text() == "Disassembled  ·  got %d Elemental Shard" % (inv.count_of("element_shard") - shards_before),
		"SHOP UI: confirming takes the rare blade apart - 7-10 elemental shards (a Lv.6 rare piece), and the status line names them")
	inv.add(ItemDB.item("knight_blade"))
	var jelly := ItemDB.item("slime_jelly")
	jelly.max_stack = 2
	while inv.add(jelly, 2) == 0:
		pass   # 把材料页塞满
	jelly.max_stack = ItemDB.DEFAULT_STACK
	var shard := ItemDB.item("element_shard")
	shard.max_stack = 2   # 没有空格、已有的那堆按这个上限也放不下 10 个
	kb = row_of.call("knight_blade")
	await click_row.call(kb)
	await _mouse_click(shop_ui.confirm_yes().get_global_rect().get_center())
	await _step(1)
	_check(inv.count_of("knight_blade") == 1 and shop_ui.status_text() == "Not enough room in the inventory",
		"SHOP UI: when the bag cannot hold what the piece would give, it stays whole and the status line says so")
	shard.max_stack = ItemDB.DEFAULT_STACK
	# 没配产物表的稀有度不列(真正的配置里每种都有: 这里喂一份只有稀有装备有产物表的小表), 重新开这一页
	GearDB._reset()
	GearDB._parse({"disassemble": {"rare": [{"id": "element_shard", "count": [7, 10], "per_level": 1}]}})
	GearDB._loaded = true
	await _mouse_click(tab_button.call(3))
	await _mouse_click(tab_button.call(5))
	await _step(1)
	var rare_rows := 0
	for ref in inv.equipment_refs(true):
		if inv.stack_at(ref).def.rarity == "rare":
			rare_rows += 1
	_check(GearDB.errors.is_empty() and rare_rows > 0 and rare_rows < 4 and shop_ui.row_count() == rare_rows and row_of.call("knight_blade") != -1 and row_of.call("leather_coat") == -1,
		"SHOP UI: a rarity with no product table cannot be taken apart, so its pieces are left off the Disassemble page (in the small table only rare gear has one)")
	GearDB._reset()
	GearDB.ensure_loaded()
	_check(GearDB.errors.is_empty() and GearDB.max_plus("weapon") == 13, "SHOP UI: the real rules load again after the small table")

	# 换语言
	I18n.set_locale("zh_CN")
	await _step(2)
	var zh: bool = shop_ui.tab_button(3).text == "修理" and shop_ui.tab_button(4).text == "强化" and shop_ui.tab_button(5).text == "分解" and shop_ui.tab_button(6).text == "转换" and shop_ui.hint_text() == "点击: 分解      稀有及以上的会先确认"
	I18n.set_locale("en")
	await _step(2)
	_check(zh and shop_ui.tab_button(5).text == "Disassemble" and shop_ui.tab_button(6).text == "Reroll" and shop_ui.hint_text() == "Click: disassemble      rare or better asks first",
		"SHOP UI: the open shop follows a language switch - the four new pages too")

	# 杂货铺只多修理一页
	game.close_shop()
	var south := town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(2)
	var merchant := _npc_of(south, "Merchant")
	player.global_position = merchant.global_position + Vector2(60.0, 40.0)
	await _step(2)
	game.open_shop("general_store")
	await _step(2)
	_check(shop_ui.is_open() and shop_ui.tabs() == [ShopUI.Tab.BUY, ShopUI.Tab.SELL, ShopUI.Tab.BUYBACK, ShopUI.Tab.REPAIR] and shop_ui.tab_button(4) == null,
		"SHOP UI: the general store has only Repair among the new pages")
	await _drop(main)

# ---------------------------------------------------------------- 装备与消耗品对人物的影响
## 穿戴改变人物的能力; 伤害按攻击力放大、按防御减免; 消耗品回血, 有冷却, 快捷键可用
func _test_items_player() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var inv := player.inventory
	var kit := ItemDB.starter()
	var kit_ok := true
	for slot in kit.get("equipped", {}):
		kit_ok = kit_ok and inv.equipped.has(slot) and inv.equipped[slot].def.id == kit.equipped[slot]
	for entry in kit.get("bag", []):
		kit_ok = kit_ok and inv.count_of(str(entry["id"])) >= int(entry.get("count", 1))
	_check(kit_ok and battle_has_player_only(main), "KIT: a new player starts with the starter kit on and in the bag")

	# 能力 = 基础值 + 身上装备的合计
	var t := inv.stat_totals()
	_check(player.max_hp == 100 + int(t.get("hp", 0)) and player.hp == player.max_hp, "GEAR: HP MAX = base + gear (%d)" % player.max_hp)
	_check(player.attack_power == 100 + int(t.get("atk", 0)) and player.defense == int(t.get("def", 0)), "GEAR: attack power / defense come from the gear (%d / %d)" % [player.attack_power, player.defense])
	_check(is_equal_approx(player.move_speed, CharacterDB.move_speed() * (1.0 + float(t.get("move_speed", 0.0)) / 100.0)), "GEAR: move speed = base x (1 + bonus %%) (%.1f)" % player.move_speed)
	_check(is_equal_approx(player.attack_speed, 1.0 + float(t.get("attack_speed", 0.0)) / 100.0) and is_equal_approx(player.basic_combo[0].duration, 0.42 / player.attack_speed),
		"GEAR: attack speed scales the attack's timeline")

	# 伤害: 按攻击者的攻击力放大, 再按自己的防御减免
	var hundred := AttackDef.make({"damage": 100, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	_check(Hitbox.new(player, hundred).damage() == player.attack_power, "DAMAGE: a hit deals AttackDef.damage x attack power / 100")
	var expected := roundi(float(player.attack_power) * 200.0 / (200.0 + float(player.defense)))
	_check(player.damage_taken(Hitbox.new(player, hundred)) == expected, "DAMAGE: what the player takes is reduced by defense (%d from %d)" % [expected, player.attack_power])

	# 换装备 -> 能力跟着变
	var power0: int = player.attack_power
	_check(inv.equip_from(Inventory.Ref.bag("equipment", 0)), "GEAR: equipping from the bag")
	_check(player.attack_power == power0 + 10 and is_equal_approx(player.attack_speed, 1.05), "GEAR: the iron sword adds attack power and +5% attack speed")
	_check(is_equal_approx(player.basic_combo[0].active_from, 0.1 / 1.05) and is_equal_approx(player.air_slash.duration, 0.36 / 1.05) and is_equal_approx(player.basic_combo[2].cancel_from, 0.28 / 1.05),
		"GEAR: every hit of the combo and the air attack follow the new speed (cancel_from included)")
	for slot in inv.equipped.keys().duplicate():
		inv.unequip(slot)
	_check(player.max_hp == 100 and player.attack_power == 100 and player.defense == 0 and is_equal_approx(player.move_speed, CharacterDB.move_speed()) and is_equal_approx(player.attack_speed, 1.0),
		"GEAR: with nothing equipped the player is back to base stats")
	_check(player.hp == 100, "GEAR: current HP is clamped to the new maximum")

	# HP MAX 变多少, 当前 HP 跟着变多少; 脱下来不会低于 1
	player.hp = 40
	var coat := _ref_of(inv, "leather_coat")
	_check(inv.equip_from(coat) and player.max_hp == 120 and player.hp == 60, "GEAR: putting on +HP gear raises current HP by the same amount")
	_check(inv.unequip("top") and player.max_hp == 100 and player.hp == 40, "GEAR: taking it off lowers it again")
	inv.equip_from(coat)
	player.hp = 10
	inv.unequip("top")
	_check(player.hp == 1 and player.max_hp == 100, "GEAR: current HP never drops below 1 by taking gear off")

	# 防御再高也至少掉 1 点; 没有防御就是原伤害
	player.defense = 100000
	_check(player.damage_taken(Hitbox.new(player, hundred)) == 1, "DAMAGE: defense never makes the player immune (at least 1)")
	player.defense = 0
	_check(player.damage_taken(Hitbox.new(player, hundred)) == 100 and player.damage_taken(Hitbox.new(player, AttackDef.make({"damage": 0}))) == 0,
		"DAMAGE: no defense = full damage; a zero-damage hit deals nothing")
	# 怪物没有加成也没有防御
	var slime := MonsterDB.spawn("slime")
	var slime_takes: int = slime.damage_taken(Hitbox.new(player, hundred))
	var base_ok := slime.attack_power == 100 and slime.defense == 0 and slime_takes == 100 and Hitbox.new(slime, hundred).damage() == 100
	slime.free()
	_check(base_ok, "DAMAGE: monsters have no attack bonus and no defense")

	# 消耗品: 回血, 用掉一个, 冷却, 数字键, 没效果就不消耗
	player.hp = 30
	var used: Array = []
	player.item_used.connect(func(def: ItemDef, result: Dictionary) -> void: used.append([def.id, result]))
	_check(player.use_consumable(Inventory.Ref.quick(0)) and player.hp == 60 and inv.quick[0].count == 2, "USE: a potion from the quick bar restores 30%% of HP MAX, one is consumed (hp %d)" % player.hp)
	_check(used == [["potion_hp_small", {"hp": 30}]], "USE: item_used reports what happened (here: the HP restored)")
	_check(not player.use_consumable(Inventory.Ref.quick(0)) and inv.quick[0].count == 2 and inv.cooldown_left("potion_hp_small") > 4.0, "USE: the same potion is blocked while it cools down")
	_check(not player.use_consumable(Inventory.Ref.bag("equipment", 0)), "USE: gear cannot be used")
	await _step(60 * 5 + 3)
	_check(inv.cooldown_left("potion_hp_small") == 0.0, "USE: the cooldown runs out")
	var healed := player.hp   # 等冷却的 5 秒里 HP 自己回了 2 点(自然回复), 从这儿接着算
	await _press("quick_1")
	_check(healed == 62 and player.hp == healed + 30 and inv.quick[0].count == 1, "USE: number key 1 uses the first quick slot (HP had crept up by 2 on its own meanwhile)")
	player.hp = player.max_hp
	await _press("quick_1")
	_check(player.hp == player.max_hp and inv.quick[0].count == 1, "USE: not consumed when it would have no effect (HP already full)")
	# 用光了格子就空了
	var large := ItemDB.item("potion_hp_large")
	large.cooldown = 0.0
	inv.add(large, 2)
	var large_ref := _ref_of(inv, "potion_hp_large")
	_check(inv.transfer(large_ref, Inventory.Ref.quick(2)), "USE: setup - two large potions onto quick slot 3")
	player.hp = 10
	await _press("quick_3")
	await _press("quick_3")
	_check(player.hp == player.max_hp and inv.quick[2] == null and inv.count_of("potion_hp_large") == 0, "USE: potions are used until the slot is empty")
	large.cooldown = 8.0
	await _press("quick_3")
	_check(player.hp == player.max_hp, "USE: an empty quick slot does nothing")
	# 死了不能用; 锁着输入(切换房间)的时候也不能用
	inv.transfer(Inventory.Ref.bag("consumable", 0), Inventory.Ref.quick(3))
	player.input_locked = true
	_check(not player.use_consumable(Inventory.Ref.quick(3)) and player.hp == player.max_hp, "USE: locked input blocks it")
	player.input_locked = false
	player.hp = 20
	player.die()
	_check(not player.use_consumable(Inventory.Ref.quick(3)) and player.hp == 20, "USE: the dead cannot drink potions")
	await _step(105)   # 等 Game 的复活计时器到点, 免得它等一会儿去碰已经释放的玩家
	await _drop(main)

func battle_has_player_only(main: Node2D) -> bool:
	var battle: BattleSpace = main.get_node("Battle")
	return battle.entities.size() == 1 and battle.entities.has(_game(main).player)

# ---------------------------------------------------------------- 物品栏的界面
## 用鼠标和键盘走一遍界面: 开关窗口, 悬停提示, 右键穿 / 用 / 脱, 左键拿起放下, 拖动, Shift 快速移动, 分页, 整理, 快捷栏的数字键和冷却
func _test_item_ui() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var inv := player.inventory
	var ui := main.get_node("ItemUI")
	var tooltip: PanelContainer = ui._tooltip
	# at: 某个格子中心的界面坐标     id_at: 某个格子里物品的 id(空格是 "")
	var at := func(ref: Inventory.Ref) -> Vector2:
		return ui.slot_view(ref).get_global_rect().get_center()
	var id_at := func(ref: Inventory.Ref) -> String:
		var s := inv.stack_at(ref)
		return s.def.id if s != null else ""
	var gear := Inventory.Ref.bag("equipment", 0)   # 开局礼包: 铁剑
	var free := Inventory.Ref.bag("equipment", 4)   # 空格
	var weapon := Inventory.Ref.equip("weapon")
	var ring := Inventory.Ref.equip("ring")
	var quick0 := Inventory.Ref.quick(0)

	# 窗口开局是关着的; 快捷栏一直在
	_check(not ui.is_open() and ui.slot_view(gear) != null and ui.slot_view(quick0).is_visible_in_tree() and not ui.slot_view(gear).is_visible_in_tree(), "UI: the window starts closed, the quick bar is always on screen")
	_check(ui.slot_view(quick0).key_label == "1" and ui.slot_view(ring).caption == "Ring", "UI: quick slots are numbered, empty equipment slots name their slot")
	await _press("toggle_inventory")
	_check(ui.is_open() and ui.slot_view(gear).is_visible_in_tree(), "UI: I opens the window")
	await _press("ui_cancel")
	_check(not ui.is_open(), "UI: Esc closes it")
	await _press("toggle_inventory")
	await _press("toggle_inventory")
	_check(not ui.is_open(), "UI: I toggles it closed")
	await _press("toggle_inventory")
	_check(ui.is_open(), "UI: and open again")

	# 纸娃娃和物品栏显示物品栏里的东西
	var views_ok := true
	for view: ItemSlot in ui._slots.values():
		views_ok = views_ok and view.stack == inv.stack_at(view.get_meta("ref"))
	_check(views_ok, "UI: every slot shows what the inventory holds in it")
	_check(ui._stat_labels["atk"].text == str(player.attack_power) and ui._stat_labels["hp"].text == str(player.max_hp) and ui._stat_labels["move_speed"].text == "+3%",
		"UI: the paper doll lists the player's attack power, HP MAX and bonuses")
	_check(ui._doll_preview.texture != null, "UI: the paper doll shows the character")

	# 悬停 -> 提示框
	await _mouse_move(at.call(gear))
	_check(tooltip.visible and ui._tt_name.text == "Iron Sword" and ui._tt_kind.text == "Uncommon · Lv.1 · Weapon"
		and ui._tt_hint.text == "Right-click to equip  ·  drag out of the window to drop",
		"UI: hovering a slot shows its name, rarity, level, type and how to use it")
	_check(ui._tt_stats.get_child_count() == 4 and ui._tt_stats.get_child(1).text == "+22" and ui._tt_stats.get_child(3).text == "+5%", "UI: the tooltip lists the item's stats")
	await _mouse_move(at.call(ring))
	_check(tooltip.visible and ui._tt_name.text == "Ring" and ui._tt_kind.text == "Nothing equipped", "UI: hovering an empty equipment slot names the slot")
	await _mouse_move(at.call(quick0))
	_check(tooltip.visible and ui._tt_name.text == "Small HP Potion" and ui._tt_effect.text == "Use: Restores 30% of HP MAX" and ui._tt_hint.text.begins_with("Press 1 to use"),
		"UI: hovering a quick slot explains the consumable and its key")
	await _mouse_move(OUTSIDE)
	_check(not tooltip.visible, "UI: the tooltip goes away when the mouse leaves")

	# 右键: 物品栏里的装备穿上(部位上原来的换回这一格)
	var power0: int = player.attack_power
	await _mouse_click(at.call(gear), MOUSE_BUTTON_RIGHT)
	_check(inv.equipped["weapon"].def.id == "iron_sword" and id_at.call(gear) == "training_sword" and ui.hand() == null, "UI: right-click equips gear from the bag, swapping the old one back")
	_check(player.attack_power == power0 + 10 and tooltip.visible and ui._tt_name.text == "Training Sword", "UI: the player got stronger and the tooltip now shows the swapped-in item")
	await _mouse_click(at.call(weapon), MOUSE_BUTTON_RIGHT)
	_check(not inv.equipped.has("weapon") and id_at.call(free) == "iron_sword" and player.attack_power == power0 - 12, "UI: right-click on an equipment slot takes the gear off into the first free bag slot")

	# 左键拿起 / 放下
	await _mouse_click(at.call(free))
	_check(ui.hand() != null and ui.hand().is_same(free) and ui._held_view.visible and ui.slot_view(free).held, "UI: left-click picks an item up, it follows the mouse; its slot shows it dimmed")
	var hand_at: Vector2 = at.call(weapon)
	await _mouse_move(hand_at)
	_check(ui._held_view.position.distance_to(hand_at - Vector2(ItemSlot.SIZE, ItemSlot.SIZE) * 0.5) < 0.01, "UI: the held item follows the mouse")
	await _mouse_click(hand_at)
	_check(ui.hand() == null and inv.equipped["weapon"].def.id == "iron_sword" and not ui._held_view.visible, "UI: clicking a slot puts the held item down")
	await _mouse_click(at.call(weapon))
	_check(ui.hand() != null and inv.equipped["weapon"].def.id == "iron_sword", "UI: picking up keeps the item in its slot until it is placed")
	await _mouse_click(at.call(weapon))
	_check(ui.hand() == null and inv.equipped["weapon"].def.id == "iron_sword", "UI: clicking the source slot puts it back")
	# 拖动: 在武器格按下, 拖到空格上松开
	await _mouse_drag(at.call(weapon), at.call(free))
	_check(ui.hand() == null and not inv.equipped.has("weapon") and id_at.call(free) == "iron_sword", "UI: press, drag onto another slot and release moves the item")
	# 放不下的格子: 东西还拿在手里, 什么都不变
	await _mouse_click(at.call(free))
	await _mouse_click(at.call(ring))
	_check(ui.hand() != null and not inv.equipped.has("ring") and id_at.call(free) == "iron_sword", "UI: a slot that cannot take the item refuses it; it stays in hand")
	# 左键点窗口外面 = 扔到地上(高级装备不用确认); 落在脚前, 走过去按 X 捡回来
	await _mouse_click(OUTSIDE)
	var world: Node2D = player.get_parent()
	var dropped := _ground(world)
	_check(ui.hand() == null and id_at.call(free) == "" and dropped.size() == 1 and dropped[0].stack.def.id == "iron_sword", "UI: left-clicking outside the window drops the held item on the ground")
	await _step(45)
	player.global_position = dropped[0].global_position + Vector2(-30.0, 0.0)
	await _press("pick_up")
	_check(_ground(world).is_empty() and id_at.call(free) == "iron_sword", "UI: the dropped item lies in front of the player and X picks it back up")
	await _mouse_click(at.call(free))
	await _press("toggle_inventory")
	_check(ui.hand() == null and not ui.is_open() and id_at.call(free) == "iron_sword", "UI: closing the window returns the held item")
	await _press("toggle_inventory")

	# Shift + 左键: 物品栏里的装备 -> 部位; 部位 -> 物品栏
	await _mouse_click(at.call(free), MOUSE_BUTTON_LEFT, true)
	_check(inv.equipped["weapon"].def.id == "iron_sword" and id_at.call(free) == "" and ui.hand() == null, "UI: Shift + click equips gear straight from the bag")
	await _mouse_click(at.call(weapon), MOUSE_BUTTON_LEFT, true)
	_check(not inv.equipped.has("weapon") and id_at.call(free) == "iron_sword", "UI: Shift + click on an equipment slot takes it off")

	# 分页
	var potion := Inventory.Ref.bag("consumable", 0)
	_check(ui.slot_view(potion) == null, "UI: only the selected tab has slots")
	await _mouse_click(ui._tab_buttons[1].get_global_rect().get_center())
	_check(ui.slot_view(potion) != null and ui.slot_view(potion).is_visible_in_tree() and ui.slot_view(gear) == null and id_at.call(potion) == "potion_hp_small",
		"UI: clicking a tab shows that page (its slots are rebuilt, the old ones are gone)")
	# Shift + 左键: 消耗品 <-> 快捷栏(同种物品并堆)
	await _mouse_click(at.call(potion), MOUSE_BUTTON_LEFT, true)
	_check(inv.quick[0].count == 8 and id_at.call(potion) == "", "UI: Shift + click moves a consumable to the quick bar, merging with the stack there")
	await _mouse_click(at.call(quick0), MOUSE_BUTTON_LEFT, true)
	_check(inv.quick[0] == null and id_at.call(potion) == "potion_hp_small" and inv.stack_at(potion).count == 8, "UI: Shift + click on a quick slot moves it back to the bag")

	# 右键消耗品用一个; 数字键用快捷栏的; 冷却显示在格子上
	var quick2 := Inventory.Ref.quick(2)
	inv.transfer(potion, quick2)
	player.hp = 40
	var healed := 40 + roundi(0.3 * player.max_hp)
	await _mouse_click(at.call(quick2), MOUSE_BUTTON_RIGHT)
	_check(player.hp == healed and inv.quick[2].count == 7, "UI: right-click on a consumable uses one (hp %d)" % player.hp)
	_check(ui._quick_views[2].cooldown > 4.0 and ui._quick_views[2].cooldown_total == 5.0, "UI: a cooling quick slot shows its cooldown")
	await _press("quick_3")
	_check(player.hp == healed and inv.quick[2].count == 7, "UI: pressing the key during the cooldown does nothing")
	await _mouse_move(at.call(quick2))
	_check(tooltip.visible and ui._tt_cooldown.text.begins_with("Cooldown"), "UI: the tooltip shows the cooldown")

	# 整理
	inv.add(ItemDB.item("slime_jelly"), 2)
	inv.add(ItemDB.item("ogre_tusk"))
	inv.add(ItemDB.item("iron_scrap"))
	inv.transfer(Inventory.Ref.bag("material", 0), Inventory.Ref.bag("material", 11))
	await _mouse_click(ui._tab_buttons[2].get_global_rect().get_center())
	var sort := _find_button(ui, "Sort")
	await _mouse_click(sort.get_global_rect().get_center())
	var ids: Array = []
	for i in 4:
		ids.append(id_at.call(Inventory.Ref.bag("material", i)))
	_check(ids == ["ogre_tusk", "iron_scrap", "slime_jelly", ""], "UI: Sort orders the page by rarity, then name  %s" % [ids])
	_check(ui.slot_view(Inventory.Ref.bag("material", 0)).stack.def.id == "ogre_tusk", "UI: the slots follow the sort")

	# 窗口开着游戏不停: 键盘照常操作人物
	var x0: float = player.global_position.x
	Input.action_press("move_right")
	await _step(10)
	Input.action_release("move_right")
	_check(player.global_position.x > x0 + 20.0, "UI: with the window open the keyboard still moves the player")
	await _drop(main)

# ---------------------------------------------------------------- 怪物掉落: 配置
## data/drops.json 能读出来, 怪物表里每种怪引用的掉落表都在, 装备按等级分成一池一池的; 写错的地方 DropDB 会报出来
func _test_drops_config() -> void:
	DropDB.ensure_loaded()
	_check(DropDB.errors.is_empty(), "DROP CONFIG: drops.json loads without errors  %s" % str(DropDB.errors))
	var ids := DropDB.ids()
	var monsters_ok := true
	var monster_tables := {}
	for id in MonsterDB.ids():
		var table_id: String = MonsterDB.monster(id).drop_table
		monsters_ok = monsters_ok and (table_id == "" or DropDB.has_table(table_id))
		monster_tables[table_id] = true
	_check(ids.size() >= 3 and monsters_ok, "DROP CONFIG: every monster in the monster table names an existing drop table (%d tables)" % ids.size())
	var breakables_ok := true
	for id in BreakableDB.ids():
		var table_id: String = BreakableDB.breakable(id).drop_table
		breakables_ok = breakables_ok and (table_id == "" or DropDB.has_table(table_id))
	_check(breakables_ok, "DROP CONFIG: every breakable in the breakable table names an existing drop table too")
	var tables_ok := true
	for id in ids:
		var t := DropDB.table(id)
		if monster_tables.has(id):
			tables_ok = tables_ok and t.gear_chance > 0.0 and t.gear_rolls >= 1   # 怪物的表都掷装备; 可破坏物的不一定(罐子里不出装备)
		for e in t.drops:
			tables_ok = tables_ok and ItemDB.has(str(e["id"])) and float(e["chance"]) > 0.0 and int(e["min"]) >= 1 and int(e["max"]) >= int(e["min"])
	_check(tables_ok, "DROP CONFIG: every monster's table rolls for gear, and every table lists real items with chances and counts")
	var boss := DropDB.table("ogre_boss")
	_check(boss != null and boss.gear_chance == 1.0 and boss.gear_rolls >= 2, "DROP CONFIG: the boss always drops several pieces of gear")
	var gear_ok := true
	var max_level := 0
	for id in ItemDB.ids():
		var def := ItemDB.item(id)
		if def.type == ItemDef.Type.EQUIPMENT:
			gear_ok = gear_ok and def.level >= 1
			if def.monster_drop:
				max_level = maxi(max_level, def.level)
	_check(gear_ok and not ItemDB.item("novice_medal").monster_drop, "DROP CONFIG: every piece of gear has a level; the title is not dropped by monsters")
	# 等级窗口: 每个地牢等级都有一池等级相近的装备, 而且每一档稀有度都有货
	var window := DropDB.level_window()
	var bands_ok := true
	var rarities_ok := true
	var sample := ""
	for level in [1, 3, 6, 10, 13, 16, 20, 23, 26]:
		var pool := DropDB.gear_pool(level)
		var used := {}
		bands_ok = bands_ok and not pool.is_empty()
		for def in pool:
			bands_ok = bands_ok and absi(def.level - level) <= window and def.monster_drop
			used[def.rarity] = true
		for r in ItemDB.rarities():
			rarities_ok = rarities_ok and used.has(r["id"])
		sample += "Lv.%d: %d  " % [level, pool.size()]
	_check(bands_ok, "DROP CONFIG: every dungeon level has a pool of gear near its own level  [%s]" % sample)
	_check(rarities_ok, "DROP CONFIG: every rarity can drop at every dungeon level")
	var far := DropDB.gear_pool(100)
	_check(not far.is_empty() and far.all(func(d: ItemDef) -> bool: return d.level == max_level), "DROP CONFIG: a level with no gear nearby falls back to the closest level")
	_check(DropDB.gear_pool(1).all(func(d: ItemDef) -> bool: return d.id != "novice_medal"), "DROP CONFIG: gear marked monster_drop: false stays out of the pool")
	var chances := DropDB.rarity_chances()
	var total := 0.0
	var falling := true
	var prev := INF
	for c in chances:
		total += float(c["chance"])
		falling = falling and float(c["chance"]) <= prev
		prev = float(c["chance"])
	_check(is_equal_approx(total, 1.0) and falling and str(chances[0]["id"]) == "common", "DROP CONFIG: the rarity weights add up to 1, higher rarities rarer")

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 1.5, "level_window": 2, "rarities": [
			{"rarity": "common", "weight": 100},
			{"rarity": "no_such_rarity", "weight": 5},
			{"rarity": "uncommon", "weight": -3},
			{"rarity": "rare"},
			"bogus",
		]},
		"monsters": [
			{"id": "t_slime", "drops": [
				{"item": "slime_jelly", "chance": 0.5, "count": [1, 2]},
				{"item": "no_such_item", "chance": 0.5},
				{"item": "slime_jelly", "chance": 60},
				{"item": "slime_jelly", "chance": 0.5, "count": [3, 1]},
				{"item": "slime_jelly", "chance": 0.5, "count": [0, 2]},
				{"item": "slime_jelly", "chance": 0.5, "count": "two"},
				{"item": "iron_sword", "chance": 0.5, "count": 2},
				"not a dict",
			]},
			{"id": "t_slime", "drops": []},
			{"drops": []},
			{"id": "t_bad", "gear_chance": 1.5, "gear_rolls": 0},
			{"id": "t_nodrops", "drops": "nope"},
			"not a dict",
		],
	})
	DropDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := DropDB.errors
	_check(DropDB.ids() == ["t_slime", "t_bad", "t_nodrops"], "DROP VALIDATION: a broken config is reported instead of crashing (%d tables kept)" % DropDB.ids().size())
	_check(bad.size() == 18 and str(bad).contains("no_such_item") and str(bad).contains("堆叠上限") and str(bad).contains("重复"),
		"DROP VALIDATION: all %d problems in the broken config are reported (expected 18)  %s" % [bad.size(), str(bad)])
	# 坏掉的条目不会掷出不可能的东西
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var safe := true
	for i in 100:
		for s in DropDB.roll("t_slime", 1, rng):
			safe = safe and (s.def.id == "slime_jelly" or s.def.id == "iron_sword") and s.count >= 1 and s.count <= s.def.max_stack
		safe = safe and DropDB.roll("t_bad", 1, rng).is_empty()
	_check(safe and DropDB.table("t_bad").gear_chance == 0.0 and DropDB.table("t_bad").gear_rolls == 1, "DROP VALIDATION: broken entries never roll something impossible")
	# 重新读真正的配置
	DropDB._reset()
	DropDB.ensure_loaded()
	_check(DropDB.errors.is_empty() and DropDB.ids() == ids, "DROP VALIDATION: the real config loads again after the broken one")

# ---------------------------------------------------------------- 怪物掉落: 掷点(纯数据)
## 掉落表的每一条按自己的概率独立掷; 随机装备按等级配池、按权重掷稀有度
func _test_drops_roll() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 0.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"monsters": [
			{"id": "r_fixed", "drops": [
				{"item": "slime_jelly", "chance": 1.0, "count": [2, 3]},
				{"item": "ogre_tusk", "chance": 0.0},
				{"item": "iron_scrap", "chance": 0.5},
			]},
			{"id": "r_gear", "gear_chance": 1.0, "gear_rolls": 2, "drops": [{"item": "potion_hp_small", "chance": 1.0}]},
			{"id": "r_never", "gear_chance": 0.0},
		],
	})
	DropDB._loaded = true
	var always := true
	var never := true
	var some := false
	var not_always := false
	for i in 200:
		var got := {}
		for s in DropDB.roll("r_fixed", 1, rng):
			got[s.def.id] = int(got.get(s.def.id, 0)) + s.count
		var jelly: int = int(got.get("slime_jelly", 0))
		always = always and jelly >= 2 and jelly <= 3 and got.size() <= 2
		never = never and not got.has("ogre_tusk")
		some = some or got.has("iron_scrap")
		not_always = not_always or not got.has("iron_scrap")
	_check(always and never, "ROLL: a 100% entry always drops inside its count range, a 0% entry never")
	_check(some and not_always, "ROLL: a 50% entry drops some of the time (200 rolls)")
	var gear_ok := true
	for i in 60:
		var gear := 0
		var potions := 0
		for s in DropDB.roll("r_gear", 1, rng):
			if s.def.type == ItemDef.Type.EQUIPMENT:
				gear += 1
				gear_ok = gear_ok and absi(s.def.level - 1) <= 2 and s.count == 1 and s.def.rarity == "common"
			elif s.def.id == "potion_hp_small":
				potions += 1
			else:
				gear_ok = false
		gear_ok = gear_ok and gear == 2 and potions == 1
	_check(gear_ok, "ROLL: gear_chance 1 with 2 rolls gives exactly two pieces of gear near the monster's level, rolled by rarity weight")
	_check(DropDB.roll("r_never", 1, rng).is_empty() and DropDB.roll("no_such_table", 1, rng).is_empty(), "ROLL: no roll or no table -> nothing")
	# 真配置: 怪物几级就掉几级的装备
	DropDB._reset()
	DropDB.ensure_loaded()
	var high := DropDB.roll_gear(26, rng)
	var low := DropDB.roll_gear(1, rng)
	_check(high != null and high.def.level == 26 and low != null and low.def.level == 1, "ROLL: a Lv.26 monster drops Lv.26 gear, a Lv.1 monster Lv.1 gear")
	# 池里没有掷中的那一档 -> 往下找最近的有货的一档(把 1 级的传说和史诗暂时改成普通, 1 级就没有这两档了)
	var sabre := ItemDB.item("moonlit_sabre")
	var ember := ItemDB.item("ember_blade")
	var sabre_rarity := sabre.rarity
	var ember_rarity := ember.rarity
	sabre.rarity = "common"
	ember.rarity = "common"
	DropDB._reset()
	DropDB._parse({"gear": {"chance": 1.0, "level_window": 2, "rarities": [{"rarity": "legendary", "weight": 1}]}, "monsters": [{"id": "x", "gear_chance": 1.0}]})
	DropDB._loaded = true
	var stepped := true
	for i in 20:
		var s := DropDB.roll_gear(1, rng)
		stepped = stepped and s != null and s.def.id == "silver_earring"
	sabre.rarity = sabre_rarity
	ember.rarity = ember_rarity
	_check(stepped, "ROLL: a rarity with no gear at that level steps down to the next one that has (legendary -> unique)")
	# 真配置的权重: 稀有度越高越少见
	DropDB._reset()
	DropDB.ensure_loaded()
	var counts := {}
	for i in 4000:
		var s := DropDB.roll_gear(13, rng)
		counts[s.def.rarity] = int(counts.get(s.def.rarity, 0)) + 1
	var ranks := ItemDB.rarities()
	var falling := true
	for i in range(1, ranks.size() - 1):
		falling = falling and int(counts.get(ranks[i - 1]["id"], 0)) > int(counts.get(ranks[i]["id"], 0))
	falling = falling and int(counts.get("legendary", 0)) <= int(counts.get("epic", 0))
	_check(falling, "ROLL: with the real weights higher rarities are rarer (4000 rolls at Lv.13)  %s" % str(counts))

# ---------------------------------------------------------------- 怪物掉落: 掉在地上
## 怪物死的那一刻按掉落表掉东西: 从脚底弹出来、散开、落在地面里; 再死一次不掉两次; 没有掉落表的不掉
func _test_drops_ground() -> void:
	# 测试用的掉落表: 必掉 2 个果冻 + 1 块碎铁; 或者必掉 1 件随机装备
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 1.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"monsters": [
			{"id": "t_fixed", "gear_chance": 0.0, "drops": [
				{"item": "slime_jelly", "chance": 1.0},
				{"item": "slime_jelly", "chance": 1.0},
				{"item": "iron_scrap", "chance": 1.0},
			]},
			{"id": "t_gear", "gear_chance": 1.0},
		],
	})
	DropDB._loaded = true
	var main := await _spawn_main()
	# 怪物掷掉落用的是全局随机数: 固定种子, 这一段可以复现。种子要设在生成主场景之后: main._ready 会 randomize()
	seed(20241203)
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var world: Node2D = _room(main).world
	var arena: Arena = _room(main).arena
	player.global_position = _at(main, Vector2(400, 464))
	player.facing = 1
	var slime := _spawn_monster(main, "slime", Vector2(640, 464))
	slime.drop_table = "t_fixed"
	var from := slime.global_position
	var deaths := [0]
	slime.died.connect(func(_entity: Entity) -> void: deaths[0] += 1)
	slime.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(1)
	var items := _ground(world)
	var ids := []
	for it in items:
		ids.append(it.stack.def.id)
	ids.sort()
	_check(deaths[0] == 1 and ids == ["iron_scrap", "slime_jelly", "slime_jelly"], "LOOT: a monster drops what its table says, exactly once  %s" % [ids])
	_check(items.size() == 3 and items.all(func(it: GroundItem) -> bool: return not it.settled and it.global_position.distance_to(from) < 12.0 and it.get_parent() == world),
		"LOOT: the loot pops out of the monster's feet into the same room, still in the air")
	await _step(50)
	var landed := true
	var spread := true
	var ground := arena.ground_rect().grow(-1.0)
	for i in items.size():
		var it := items[i]
		landed = landed and it.settled and it.height == 0.0 and ground.has_point(it.global_position)
		landed = landed and battle.first_obstacle(Rect2(it.global_position - Vector2(10.0, 6.0), Vector2(20.0, 12.0))) == null
		landed = landed and it.global_position.distance_to(from) <= GroundItem.SCATTER_MAX + 1.0
		for j in i:
			spread = spread and items[j].global_position.distance_to(it.global_position) > GroundItem.MIN_GAP - 1.0
	_check(landed and spread, "LOOT: it lands scattered around the monster, inside the ground, clear of obstacles and of each other")
	_check(_room(main).ground_items().size() == 3, "LOOT: the room lists what lies on its ground")
	# 再死一次不掉两次; 没有掉落表的怪物什么都不掉
	slime.die()
	var ogre := _spawn_monster(main, "ogre", Vector2(1000, 560))
	ogre.drop_table = ""
	ogre.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	_check(_ground(world).size() == 3, "LOOT: a monster without a drop table drops nothing; dying twice does not drop twice")
	# 怪物几级就掉几级的装备
	var veteran := _spawn_monster(main, "ogre", Vector2(900, 400))
	veteran.drop_table = "t_gear"
	veteran.level = 26
	veteran.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	var gear := _ground(world)
	_check(gear.size() == 4 and gear[3].stack.def.type == ItemDef.Type.EQUIPMENT and gear[3].stack.def.level == 26 and gear[3].stack.count == 1,
		"LOOT: a Lv.26 monster drops one piece of Lv.26 gear (%s)" % (gear[3].stack.def.display_name if gear.size() == 4 else "-"))
	# 死在墙角: 东西朝屋里散开, 不会被全挤到角落里; 前后几批掉落互相也不叠
	var corner := _spawn_monster(main, "slime", Vector2(100, 350))
	corner.drop_table = "t_fixed"
	corner.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(50)
	var all := _ground(world)
	var inner := Rect2(arena.ground_rect().position + GroundItem.EDGE_MARGIN, arena.ground_rect().size - GroundItem.EDGE_MARGIN * 2.0)
	var spread_ok := all.size() == 7
	for i in all.size():
		var one := all[i]
		spread_ok = spread_ok and one.settled and inner.has_point(one.global_position)
		spread_ok = spread_ok and battle.first_obstacle(Rect2(one.global_position - Vector2(10.0, 6.0), Vector2(20.0, 12.0))) == null
		for j in i:
			spread_ok = spread_ok and all[j].global_position.distance_to(one.global_position) > GroundItem.MIN_GAP - 1.0
	_check(spread_ok, "LOOT: a monster dying in a corner still spills its loot into the room, and no two items anywhere land on top of each other (%d items)" % all.size())
	# 死在墙角、随机数各种各样(150 个种子): 每次掉 3 件, 落点都要在地面里、彼此不叠在一起。
	# 以前在墙角里只有两圈粗候选位, 第三件有五分之一的概率退回怪物脚下, 和兄弟物品叠在一起
	var rng := RandomNumberGenerator.new()
	var corner_ok := true
	var crowd_ok := true
	var jelly := ItemDB.item("slime_jelly")
	var batch: Array[ItemStack] = []
	var many: Array[ItemStack] = []
	for i in 3:
		batch.append(ItemStack.new(jelly))
	for i in 8:
		many.append(ItemStack.new(jelly))
	for i in 150:
		rng.seed = i
		for spot: Vector2 in [Vector2(100, 350), Vector2(1180, 350), Vector2(100, 580), Vector2(1180, 580)]:
			for it in _ground(world):
				it.free()
			GroundItem.scatter(world, arena, spot, batch, rng)
			var lying := _ground(world)
			corner_ok = corner_ok and lying.size() == 3
			for a in lying.size():
				corner_ok = corner_ok and inner.has_point(lying[a].landing_point())   # 刚撒出来还在飞: 看将要落到的地方
				for b in a:
					corner_ok = corner_ok and lying[b].landing_point().distance_to(lying[a].landing_point()) > GroundItem.MIN_GAP - 1.0
		# 屋子中间一次掉 8 件(Boss 那样): 也要散得开
		for it in _ground(world):
			it.free()
		GroundItem.scatter(world, arena, Vector2(640, 464), many, rng)
		var pile := _ground(world)
		crowd_ok = crowd_ok and pile.size() == 8
		for a in pile.size():
			for b in a:
				crowd_ok = crowd_ok and pile[b].landing_point().distance_to(pile[a].landing_point()) > GroundItem.MIN_GAP - 1.0
	for it in _ground(world):
		it.free()
	_check(corner_ok, "LOOT: dying in any of the four corners never stacks the loot (150 seeds x 4 corners)")
	_check(crowd_ok, "LOOT: eight drops in the middle of a room never stack either (150 seeds)")
	await _drop(main)
	# 测试用的掉落表换回真的。原来没换、靠后面 _test_drops_rooms 开头顺手还原: 并行跑的时候它不一定跟在后面, 留着的测试表
	# 会让这个进程里后面重读怪物表 / 技能表的测试报一片"没有掉落表"
	DropDB._reset()
	DropDB.ensure_loaded()

# ---------------------------------------------------------------- 拾取
## 走到物品旁边: 拾取范围内最近的一件高亮, 按 X 捡起来; 范围外 / 锁输入 / 死了不行; 物品栏满了能拿多少拿多少
func _test_drops_pickup() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var inv := player.inventory
	var fx: Node2D = main.get_node("FX")
	var world: Node2D = _room(main).world
	var arena: Arena = _room(main).arena
	var jelly := ItemDB.item("slime_jelly")
	# 头上飘着的字里有没有 text
	var floats := func(text: String) -> bool:
		for f in fx.get_children():
			if f is FloatingText and f.text == text:
				return true
		return false
	var a := GroundItem.place(world, arena, _at(main, Vector2(600, 464)), ItemStack.new(jelly, 2))
	var b := GroundItem.place(world, arena, _at(main, Vector2(660, 464)), ItemStack.new(ItemDB.item("iron_scrap")))
	player.global_position = _at(main, Vector2(300, 464))
	await _step(2)
	_check(player.nearest_item() == null and not a.highlighted and not b.highlighted, "PICKUP: from far away nothing is in reach")
	player.global_position = _at(main, Vector2(610, 464))
	await _step(2)
	_check(player.nearest_item() == a and a.highlighted and not b.highlighted, "PICKUP: the nearest item in reach is highlighted")
	player.global_position = _at(main, Vector2(600, 464 + Player.PICKUP_RANGE.y + 12.0))
	await _step(2)
	_check(player.nearest_item() == null and not a.highlighted, "PICKUP: outside the range in depth nothing is highlighted")
	player.global_position = _at(main, Vector2(600 - Player.PICKUP_RANGE.x - 12.0, 464))
	await _step(2)
	_check(player.nearest_item() == null and not a.highlighted, "PICKUP: outside the range sideways nothing is highlighted")
	# 锁着输入(切换房间)/ 死了的时候不捡
	player.global_position = _at(main, Vector2(610, 464))
	await _step(2)
	player.input_locked = true
	await _press("pick_up")
	var locked_out := is_instance_valid(a) and a.stack.count == 2
	player.input_locked = false
	player.die()
	var dead_out := not player.try_pick_up() and a.stack.count == 2
	player.reset(_at(main, Vector2(610, 464)))
	_check(locked_out and dead_out, "PICKUP: locked input (changing rooms) or being dead blocks it")
	# X: 捡最近的一件; 再按一次捡下一件; 没有了就什么都不发生
	var events: Array = []
	player.item_picked.connect(func(def: ItemDef, taken: int, left: int) -> void: events.append([def.id, taken, left]))
	var jelly0: int = inv.count_of("slime_jelly")
	var scrap0: int = inv.count_of("iron_scrap")
	await _step(2)
	await _press("pick_up")
	_check(events == [["slime_jelly", 2, 0]] and inv.count_of("slime_jelly") == jelly0 + 2 and not is_instance_valid(a) and b.highlighted,
		"PICKUP: X takes the highlighted stack into the bag and it leaves the ground; the highlight moves on")
	await _press("pick_up")
	_check(events.size() == 2 and events[1] == ["iron_scrap", 1, 0] and inv.count_of("iron_scrap") == scrap0 + 1 and player.nearest_item() == null,
		"PICKUP: the next press takes the next item until nothing is left")
	await _press("pick_up")
	_check(events.size() == 2 and _ground(world).is_empty(), "PICKUP: nothing in reach -> nothing happens")
	# 稀有及以上捡起来时在头上报名字(和 DNF 一样), 普通的不报
	GroundItem.place(world, arena, _at(main, Vector2(640, 464)), ItemStack.new(ItemDB.item("knight_blade")))
	await _press("pick_up")
	_check(inv.count_of("knight_blade") == 1 and floats.call("Knight's Blade"), "PICKUP: picking up a rare item names it above the player")
	GroundItem.place(world, arena, _at(main, Vector2(640, 464)), ItemStack.new(jelly))
	await _press("pick_up")
	_check(not floats.call("Slime Jelly"), "PICKUP: common loot goes into the bag silently")
	# 物品栏满了: 能放多少拿多少, 剩下的留在地上, 提示物品栏满
	jelly.max_stack = 2
	while inv.add(jelly, 2) == 0:
		pass   # 把材料页塞满
	var full: int = inv.count_of("slime_jelly")
	var pile := GroundItem.place(world, arena, _at(main, Vector2(640, 464)), ItemStack.new(jelly, 5))
	await _press("pick_up")
	_check(is_instance_valid(pile) and pile.stack.count == 5 and events.back() == ["slime_jelly", 0, 5] and floats.call("Inventory full"),
		"PICKUP: with a full bag nothing is taken, the pile stays and the player is told the bag is full")
	inv.take(Inventory.Ref.bag("material", 1))   # 腾出一格(能放 2 个)
	await _press("pick_up")
	_check(pile.stack.count == 3 and events.back() == ["slime_jelly", 2, 3] and inv.count_of("slime_jelly") == full + 2,
		"PICKUP: with room for some, that much is taken and the rest stays on the ground")
	inv.take(Inventory.Ref.bag("material", 2))   # 再腾出两格(能放 4 个)
	inv.take(Inventory.Ref.bag("material", 3))
	var before: int = inv.count_of("slime_jelly")
	await _press("pick_up")
	_check(not is_instance_valid(pile) and events.back() == ["slime_jelly", 3, 0] and inv.count_of("slime_jelly") == before + 3 and _ground(world).is_empty(),
		"PICKUP: once everything fits the pile is gone for good")
	jelly.max_stack = ItemDB.DEFAULT_STACK
	await _step(105)   # 等 Game 的复活计时器到点(上面死过一次), 免得它等一会儿去碰已经释放的玩家
	await _drop(main)

# ---------------------------------------------------------------- 从物品栏扔到地上
## 手里的物品点窗口外面 / 拖出窗口松开 = 扔到地上; 稀有及以上先弹确认框(Esc / Cancel 留下, Drop 才扔)
func _test_drops_ui() -> void:
	var main := await _spawn()
	var player := _game(main).player
	var inv := player.inventory
	var ui := main.get_node("ItemUI")
	var world: Node2D = player.get_parent()
	# at: 某个格子中心的界面坐标     id_at: 某个格子里物品的 id(空格是 "")
	var at := func(ref: Inventory.Ref) -> Vector2:
		return ui.slot_view(ref).get_global_rect().get_center()
	var id_at := func(ref: Inventory.Ref) -> String:
		var s := inv.stack_at(ref)
		return s.def.id if s != null else ""
	var boots := Inventory.Ref.bag("equipment", 1)   # 开局礼包: 疾行之靴(稀有)
	var sword := Inventory.Ref.bag("equipment", 0)   # 铁剑(高级)
	## 等地上的东西落稳, 再按 X 把它捡回来
	var pick_back := func() -> bool:
		await _step(45)
		var lying := _ground(world)
		if lying.size() != 1:
			return false
		player.global_position = lying[0].global_position + Vector2(-30.0, 0.0)
		await _press("pick_up")
		return _ground(world).is_empty()
	await _press("toggle_inventory")
	_check(_ground(world).is_empty() and not ui.confirm_open(), "DROP: setup - nothing on the ground, no dialog")
	# 稀有: 先确认, 东西还在原来的格子里
	await _mouse_click(at.call(boots))
	await _mouse_click(OUTSIDE)
	_check(ui.confirm_open() and ui._confirm_name.text == "Swift Boots" and ui.hand() == null and id_at.call(boots) == "swift_boots" and _ground(world).is_empty(),
		"DROP: dropping a rare item asks first; nothing has moved yet")
	# 确认框开着: 后面的物品栏点不动, Esc / I 只关确认框
	await _mouse_click(at.call(sword))
	await _press("toggle_inventory")
	_check(ui.hand() == null and id_at.call(sword) == "iron_sword" and not ui.confirm_open() and ui.is_open(), "DROP: while the dialog is open the inventory behind it does not react; I only closes the dialog")
	await _mouse_click(at.call(boots))
	await _mouse_click(OUTSIDE)
	await _press("ui_cancel")
	_check(not ui.confirm_open() and ui.is_open() and id_at.call(boots) == "swift_boots", "DROP: Esc keeps the item and leaves the inventory open")
	await _mouse_click(at.call(boots))
	await _mouse_click(OUTSIDE)
	await _mouse_click(_find_button(ui, "Cancel").get_global_rect().get_center())
	_check(not ui.confirm_open() and id_at.call(boots) == "swift_boots" and _ground(world).is_empty(), "DROP: Cancel keeps the item")
	# Drop: 扔到脚前, 落地后走过去按 X 捡回来
	var boots0: int = inv.count_of("swift_boots")
	await _mouse_click(at.call(boots))
	await _mouse_click(OUTSIDE)
	await _mouse_click(_find_button(ui, "Drop").get_global_rect().get_center())
	var dropped := _ground(world)
	_check(not ui.confirm_open() and id_at.call(boots) == "" and dropped.size() == 1 and dropped[0].stack.def.id == "swift_boots", "DROP: Drop puts the item on the ground and empties the slot")
	var thrown_out := dropped.size() == 1 and not dropped[0].settled and dropped[0].global_position.distance_to(player.global_position) < 12.0
	await _step(45)
	var ahead := dropped.size() == 1 and dropped[0].settled and dropped[0].global_position.x - player.global_position.x > 20.0 and dropped[0].global_position.x - player.global_position.x <= Player.PICKUP_RANGE.x
	var dx: float = dropped[0].global_position.x - player.global_position.x if dropped.size() == 1 else -999.0
	var came_back: bool = await pick_back.call()
	_check(thrown_out and ahead and came_back and inv.count_of("swift_boots") == boots0,
		"DROP: it is tossed from where the player stands, lands in front of them and can be picked back up with X  [tossed %s ahead %s back %s dx %.0f boots %d -> %d]"
			% [thrown_out, ahead, came_back, dx, boots0, inv.count_of("swift_boots")])
	# 高级 / 普通: 不问, 直接扔
	await _mouse_click(at.call(sword))
	await _mouse_click(OUTSIDE)
	var straight: bool = not ui.confirm_open() and id_at.call(sword) == "" and _ground(world).size() == 1 and _ground(world)[0].stack.def.id == "iron_sword"
	came_back = await pick_back.call()
	_check(straight and came_back and id_at.call(sword) == "iron_sword", "DROP: an uncommon item is dropped right away, and comes back into the first free slot")
	# 拖出窗口松开 = 扔; 在窗口里面的空当上松开 = 还拿在手里; 右键点窗口外面 = 收回
	await _mouse_drag(at.call(sword), OUTSIDE)
	var dragged: bool = ui.hand() == null and id_at.call(sword) == "" and _ground(world).size() == 1
	came_back = await pick_back.call()
	_check(dragged and came_back and id_at.call(sword) == "iron_sword", "DROP: dragging an item out of the window and releasing drops it")
	var inside: Vector2 = ui._window.get_global_rect().position + Vector2(10.0, 10.0)
	await _mouse_down(at.call(sword))
	await _mouse_up(inside)
	_check(ui.hand() != null and id_at.call(sword) == "iron_sword" and _ground(world).is_empty(), "DROP: releasing inside the window (not on a slot) keeps the item in hand")
	await _mouse_click(OUTSIDE, MOUSE_BUTTON_RIGHT)
	_check(ui.hand() == null and id_at.call(sword) == "iron_sword" and _ground(world).is_empty(), "DROP: right-clicking outside puts it back instead")
	await _drop(main)

# ---------------------------------------------------------------- 换房间时地上的东西
## 没捡的掉落物留在原来的房间, 回去还在原来的位置(走回去 / jump_to 都一样); 重新开始地牢就清掉
func _test_drops_rooms() -> void:
	DropDB._reset()
	DropDB.ensure_loaded()
	var main := await _spawn_main()
	var d := _dungeon(main)
	var player := _player(main)
	d.build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	var jelly := ItemDB.item("slime_jelly")
	var spot := _at(main, Vector2(500, 464))
	GroundItem.place(d.room.world, d.room.arena, spot, ItemStack.new(jelly, 4))
	# 走进左边的房间: 东西留在身后的房间里
	var went: bool = await _walk_into_door(main, DungeonLayout.Dir.LEFT, Vector2(130, 484))
	_pacify(main)
	await _step(30)
	_check(went and d.cell == Vector2i(-1, 0) and _ground(d.room.world).is_empty() and player.nearest_item() == null, "LOOT: items stay behind in the room you left")
	# 清空这个房间, 走回起点房: 东西还在原来的位置
	_kill_all(main)
	await _step(5)
	went = await _walk_into_door(main, DungeonLayout.Dir.RIGHT, Vector2(1216.0 - 120.0, 464))
	_pacify(main)
	await _step(30)
	var back := _ground(d.room.world)
	_check(went and d.cell == START and back.size() == 1 and back[0].stack.count == 4 and back[0].settled and back[0].global_position.distance_to(spot) <= 0.01,
		"LOOT: coming back on foot, it is still lying where it was")
	var jelly0: int = player.inventory.count_of("slime_jelly")
	player.global_position = spot + Vector2(-20.0, 0.0)
	await _press("pick_up")
	_check(player.inventory.count_of("slime_jelly") == jelly0 + 4 and _ground(d.room.world).is_empty(), "LOOT: it can be picked up as usual")
	# 调试用的 jump_to 也一样
	GroundItem.place(d.room.world, d.room.arena, spot, ItemStack.new(jelly))
	d.jump_to(BOSS)
	_pacify(main)
	await _step(2)
	_check(d.cell == BOSS and _ground(d.room.world).is_empty(), "LOOT: jump_to leaves the item in the room you jumped out of")
	d.jump_to(START)
	await _step(2)
	back = _ground(d.room.world)
	_check(d.cell == START and back.size() == 1 and back[0].global_position.distance_to(spot) <= 0.01, "LOOT: and jumping back brings it back")
	# 还在飞的(刚撒下来)就离开房间: 回来的时候它躺在将要落到的地方, 不是此刻半空中的位置
	var flying := GroundItem.scatter(d.room.world, d.room.arena, _at(main, Vector2(500, 464)), [ItemStack.new(jelly, 2)])
	var where: Vector2 = flying[0].landing_point() if not flying.is_empty() else Vector2.INF
	var midair: Vector2 = flying[0].global_position if not flying.is_empty() else Vector2.INF
	d.jump_to(BOSS)   # 一帧都没走: 它还在飞
	_pacify(main)
	await _step(2)
	d.jump_to(START)
	await _step(2)
	back = _ground(d.room.world)
	var landed := false
	for g in back:
		landed = landed or (g.stack.count == 2 and g.settled and g.global_position.distance_to(where) <= 0.01)
	_check(flying.size() == 1 and not where.is_equal_approx(midair) and landed,
		"LOOT: an item still in the air when the room is left comes back where it was going to land, not hanging at the point it had reached by then")
	# 重新开始: 地上的东西清掉
	GroundItem.place(d.room.world, d.room.arena, spot, ItemStack.new(jelly))
	d.build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	_check(_ground(d.room.world).is_empty() and d._leftovers.is_empty(), "LOOT: starting the dungeon over clears what was lying around")
	await _drop(main)

# ---------------------------------------------------------------- 可破坏物
## 配了可破坏物的测试地牢: kinds = [{"id": 种类, "weight": 权重(不写 1)}], count = 每个单元摆几个 [最少, 最多](不写正好 1 个)。
## 怪物和 _test_dungeon_def 一样
func _breakable_dungeon(id: String, kinds: Array, count := Vector2i(1, 1), level := 1) -> GameData.DungeonDef:
	var def := _make_dungeon(id, id, level)
	for k in kinds:
		def.breakables.append(_allow(k["id"], 0.0, float(k.get("weight", 1.0))))
	def.breakable_count = count
	return def

## 人物手里没有动作、场上没有放出去的东西(判定框都没了)。再摆下一批可破坏物之前先等这个:
## 上一招还没到期的判定框(横向 +-300)会打到新摆的, 下一个 start_attack 也放不出来(攻击状态里不放行)
func _idle_field(main: Node2D, player: Entity, max_frames := 60) -> bool:
	var battle: BattleSpace = main.get_node("Battle")
	return await _until(func() -> bool: return player.state != Entity.State.ATTACK and battle.hazards.is_empty(), max_frames)

## 可破坏物还剩几下碎; 已经碎了(节点释放了)返回 -1
func _left_int(b) -> int:
	return b.left if is_instance_valid(b) else -1

## 房间里的障碍(算上可破坏物)有没有两块占地区域互相压着的
func _obstacles_overlap(r: Room) -> bool:
	var found: Array = _obstacles_in(r)
	for i in found.size():
		for j in range(i + 1, found.size()):
			if (found[i] as Obstacle).footprint().intersects((found[j] as Obstacle).footprint()):
				return true
	return false

## 地上的东西(金币堆 + 物品)都落地停稳了
func _all_settled(world: Node) -> bool:
	var piles := _piles(world).all(func(p: GroundGold) -> bool: return p.settled)
	var items := _ground(world).all(func(g: GroundItem) -> bool: return g.settled)
	return piles and items

## FX 层里飘着的碎片(可破坏物碎了放的那个)有几个
func _debris_count(fx: Node) -> int:
	var n := 0
	for f in fx.get_children():
		if f is DebrisFx:
			n += 1
	return n

## 房间里障碍(不算可破坏物)的占地区域和活着的怪, 按先后: 比"摆不摆可破坏物, 怪和障碍的位置一样不一样"
func _furniture_of(r: Room) -> Array:
	var result: Array = []
	for node in r.world.get_children():
		if node is Breakable:
			continue
		if node is Obstacle:
			result.append(["obstacle", r.to_local(node.global_position), node.size])
		elif node is Monster and not node.is_dead():
			result.append(["monster", r.to_local(node.global_position), node.def.id])
	return result

# ---------------------------------------------------------------- 可破坏物: 配置
## data/breakables.json 能读出来、不写的就是默认值; 地牢配置里的 breakables / breakable_count、按权重和数量抽;
## 写错的地方两边的 DB 都报出来并换成能用的
func _test_breakables_config() -> void:
	BreakableDB.ensure_loaded()
	_check(BreakableDB.errors.is_empty(), "BREAKABLE CONFIG: breakables.json loads without errors  %s" % str(BreakableDB.errors))
	var ids := BreakableDB.ids()
	var barrel := BreakableDB.breakable("barrel")
	var pot := BreakableDB.breakable("pot")
	var crate := BreakableDB.breakable("crate")
	var boulder := BreakableDB.breakable("boulder")
	var pile := BreakableDB.breakable("bone_pile")
	_check(ids == ["barrel", "pot", "crate", "boulder", "bone_pile", "old_chest", "supply_crate", "syl_flowerpot", "syl_jar", "syl_crate", "poison_jar", "oil_barrel", "blast_barrel", "chain_bell", "ice_pillar", "weak_wall"] and BreakableDB.has("boulder") and not BreakableDB.has("nope") and BreakableDB.breakable("nope") == null,
		"BREAKABLE CONFIG: the kinds come in the file's order and are found by id")
	_check(barrel != null and barrel.shape == "barrel" and barrel.hits == 1 and barrel.size == Vector2(77, 55) and barrel.height == 126.0
		and barrel.body == Color("7a5a36") and barrel.accent == Color("3a3f4c") and barrel.blocking and barrel.drop_table == "barrel",
		"BREAKABLE CONFIG: a Barrel reads its shape, the hits it takes, its footprint, height, colors and drop table")
	_check(pot != null and pot.shape == "pot" and pot.hits == 1 and pot.size == Vector2(71, 49) and pot.height == 110.0 and pot.blocking
		and pot.body == Color("a07a4c") and pot.accent == Color("3a3f4c") and pot.drop_table == "pot",
		"BREAKABLE CONFIG: a kind that only names its drop table gets every default (a pot, 1 hit, 71 x 49, 110 high, blocking, default colors)")
	_check(crate != null and crate.hits == 2 and crate.shape == "crate" and boulder != null and boulder.hits == 3
		and pile != null and not pile.blocking and pile.drop_table == "" and pile.height == 38.0,
		"BREAKABLE CONFIG: a Crate takes 2 and a Boulder 3; a Bone Pile does not block and drops nothing")
	_check(Breakable.SHAPES == ["barrel", "pot", "crate", "rock", "chest", "bell", "spire", "wall"], "BREAKABLE CONFIG: the placeholder shapes a kind may name")
	# 翠郁大陆的三种(任务 52 生成的画面): 数值还是表里的, 画面读得出来、是落盘时裁好的尺寸。
	# 画面和它的三段先取出来(没有的是空字典): 少了一段是一条干净的红, 不是脚本错误
	var flower := BreakableDB.breakable("syl_flowerpot")
	var jar := BreakableDB.breakable("syl_jar")
	var vine := BreakableDB.breakable("syl_crate")
	var flower_visual: Dictionary = flower.visual if flower != null else {}
	var jar_visual: Dictionary = jar.visual if jar != null else {}
	var vine_visual: Dictionary = vine.visual if vine != null else {}
	var flower_idle: Dictionary = flower_visual.get("idle", {})
	var jar_idle: Dictionary = jar_visual.get("idle", {})
	var vine_idle: Dictionary = vine_visual.get("idle", {})
	var vine_hit: Dictionary = vine_visual.get("hit", {})
	var vine_break: Dictionary = vine_visual.get("break", {})
	_check(flower != null and flower.display_name == "Flower Pot" and flower.shape == "pot" and flower.hits == 1 and flower.size == Vector2(77, 55) and flower.height == 82.0
		and flower.blocking and flower.drop_table == "pot" and flower_visual.size() == 1 and str(flower_idle.get("kind", "")) == "image"
		and str(flower_idle.get("path", "")) == "res://assets/breakables/syl_flowerpot.png" and flower_idle.get("scale", Vector2.ONE) == Vector2(1.37, 1.37)
		and jar != null and jar.display_name == "Culture Jar" and jar.size == Vector2(66, 49) and jar.height == 110.0 and jar.drop_table == "pot"
		and str(jar_idle.get("path", "")) == "res://assets/breakables/syl_jar.png" and jar_idle.get("scale", Vector2.ONE) == Vector2(1.37, 1.37)
		and jar_visual.size() == 1 and not jar_visual.has("hit"),
		"BREAKABLE CONFIG: a Flower Pot and a Culture Jar (pictures generated in task 52: the files hold twice the old screen's pixels, the config draws them at 1.37x) read their footprint, height, drop table and a single idle picture")
	_check(vine != null and vine.display_name == "Overgrown Crate" and vine.shape == "crate" and vine.hits == 2 and vine.size == Vector2(110, 71) and vine.height == 104.0
		and vine.drop_table == "crate" and vine_visual.size() == 3
		and str(vine_idle.get("path", "")) == "res://assets/breakables/syl_crate.png" and str(vine_hit.get("path", "")) == "res://assets/breakables/syl_crate_hit.png"
		and vine_idle.get("scale", Vector2.ONE) == Vector2(1.37, 1.37) and vine_hit.get("scale", Vector2.ONE) == Vector2(1.37, 1.37)
		and vine_break.get("scale", Vector2.ONE) == Vector2(1.37, 1.37)
		and str(vine_break.get("kind", "")) == "image" and str(vine_break.get("path", "")) == "res://assets/breakables/syl_crate_break.png"
		and float(vine_break.get("time", -1.0)) == 0.5 and str(vine_break.get("anchor", "")) == "center",
		"BREAKABLE CONFIG: an Overgrown Crate names an idle, a hit and a break picture (generated in task 52); the break is a one-shot effect of half a second centred on the crate")
	var spawned: Breakable = BreakableDB.spawn("crate")
	var carries: bool = spawned != null and crate != null and spawned.def == crate and spawned.size == crate.size and spawned.left == 2
	if spawned != null:
		spawned.free()
	_check(carries and BreakableDB.spawn("nope") == null, "BREAKABLE CONFIG: spawn() builds one that carries its kind (footprint, hits left); an unknown id gives null")

	# 地牢的配置: 允许哪几种(带权重)、每个单元几个; 什么都不写的没有
	var trail := WorldDB.dungeon("bloomway")
	var ruins := WorldDB.dungeon("thunder_ruins")
	var crypt := WorldDB.dungeon("sunken_crypt")
	_check(trail != null and trail.breakables.size() == 2 and trail.breakables[0].id == "barrel" and trail.breakables[0].weight == 1.0
		and trail.breakables[1].id == "pot" and trail.breakables[1].weight == 2.0 and trail.breakable_count == Vector2i(0, 3)
		and ruins != null and ruins.breakables.is_empty() and ruins.breakable_count == Vector2i(0, 2)
		and crypt != null and crypt.breakables.size() == 2 and crypt.breakables[1].id == "bone_pile" and crypt.breakables[1].weight == 3.0,
		"BREAKABLE CONFIG: a dungeon names the kinds it may place (with weights) and how many per screen; one that says nothing gets none, with the default 0 ~ 2")
	var greenhouse := WorldDB.dungeon("forest_trail")
	_check(greenhouse != null and greenhouse.breakables.size() == 3 and greenhouse.breakables[0].id == "syl_flowerpot" and greenhouse.breakables[0].weight == 2.0
		and greenhouse.breakables[1].id == "syl_jar" and greenhouse.breakables[1].weight == 1.0 and greenhouse.breakables[2].id == "syl_crate" and greenhouse.breakables[2].weight == 1.0
		and greenhouse.breakable_count == Vector2i(0, 3),
		"BREAKABLE CONFIG: the Spore Greenhouse places the three kinds of its continent - flower pots (weighted 2), culture jars and overgrown crates (task 52)")

	# 抽: 每个单元掷一次数量, 每个按权重抽种类
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var heavy := _breakable_dungeon("heavy", [{"id": "barrel"}, {"id": "pot", "weight": 99.0}], Vector2i(20, 20))
	var roll := heavy.roll_breakables(3, rng)
	var pots := 0
	var allowed := true
	for id in roll:
		pots += 1 if id == "pot" else 0
		allowed = allowed and (id == "barrel" or id == "pot")
	_check(roll.size() == 60 and allowed and pots >= 50, "BREAKABLE CONFIG: [20, 20] on 3 screens gives 60, nearly all of the 99-weighted kind (%d pots)" % pots)
	var ranged := _breakable_dungeon("ranged", [{"id": "crate"}], Vector2i(1, 3))
	var lowest := 99
	var highest := -1
	var within := true
	for i in 200:
		var n := ranged.roll_breakables(2, rng).size()
		lowest = mini(lowest, n)
		highest = maxi(highest, n)
		within = within and n >= 2 and n <= 6
	_check(within and lowest == 2 and highest == 6, "BREAKABLE CONFIG: [1, 3] per screen gives 2 ~ 6 in a 2-screen room, and both ends come up (%d ~ %d)" % [lowest, highest])
	var loose := _breakable_dungeon("loose", [{"id": "barrel"}], GameData.DungeonDef.DEFAULT_BREAKABLE_COUNT)
	var none := _make_dungeon("none", "None", 1)
	var quiet := _breakable_dungeon("quiet", [{"id": "barrel"}], Vector2i(0, 0))
	var loose_ok := true
	for i in 100:
		loose_ok = loose_ok and loose.roll_breakables(1, rng).size() <= 2
	_check(loose_ok and none.roll_breakables(3, rng).is_empty() and quiet.roll_breakables(3, rng).is_empty(),
		"BREAKABLE CONFIG: the default is 0 ~ 2 per screen; no kinds at all (or a count of 0) rolls nothing")

	# 写坏的可破坏物表: 每一处各报一条, 没法的不要、别的换成能用的
	BreakableDB._reset()
	BreakableDB._parse({"breakables": [
		{"id": "b_ok"},
		{"shape": "crate"},
		{"id": "b_ok"},
		"junk",
		{"id": "b_shape", "shape": "blob"},
		{"id": "b_hits", "hits": 0},
		{"id": "b_hits2", "hits": 1.5},
		{"id": "b_size", "size": [20, 0]},
		{"id": "b_size2", "size": [20]},
		{"id": "b_h", "height": -3},
		{"id": "b_blk", "blocking": "no"},
		{"id": "b_body", "body": "red"},
		{"id": "b_acc", "accent": 5},
		{"id": "b_drop", "drop_table": "no_such"},
		{"id": "b_keys", "colour": 1},
		{"id": "b_name", "name": 5},
		{"id": "b_noname"},
	], "extra": 1})
	BreakableDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := BreakableDB.errors
	_check(BreakableDB.ids() == ["b_ok", "b_shape", "b_hits", "b_hits2", "b_size", "b_size2", "b_h", "b_blk", "b_body", "b_acc", "b_drop", "b_keys", "b_name", "b_noname"],
		"BREAKABLE VALIDATION: a broken table is reported instead of crashing (%d kinds kept)" % BreakableDB.ids().size())
	var want := ["breakables 里的一项要有 id", "id 重复了", "不是一个对象: junk", "shape 只能是", "hits 要是", "size 要是", "height 要是",
		"blocking 要是", "body 要是", "accent 要是", "没有掉落表 'no_such'", "里有不认识的字段 'colour'", "配置文件 里有不认识的字段 'extra'", "可破坏物 'b_name' 的 name 要是一段不为空的文字"]
	_check(bad.size() == 16 and _missing(bad, want) == "", "BREAKABLE VALIDATION: all 16 problems in the broken table are reported (expected 16)  %s" % _missing(bad, want))
	_check(BreakableDB.breakable("b_name").display_name == "b_name" and BreakableDB.breakable("b_noname").display_name == "b_noname" and BreakableDB.breakable("b_ok").display_name == "b_ok",
		"BREAKABLE VALIDATION: a breakable's name is what the table says, else its id - also when the name was broken")
	var fixed_up := true
	for id in ["b_shape", "b_hits", "b_hits2", "b_size", "b_size2", "b_h", "b_blk", "b_body", "b_acc", "b_drop", "b_keys"]:
		var d := BreakableDB.breakable(id)
		fixed_up = fixed_up and d != null
		if d != null:
			fixed_up = fixed_up and d.shape == "pot" and d.hits == 1 and d.size == Vector2(71, 49) and d.height == 110.0
			fixed_up = fixed_up and d.blocking and d.body == Color("a07a4c") and d.accent == Color("3a3f4c") and d.drop_table == ""
	_check(fixed_up, "BREAKABLE VALIDATION: what could be kept was kept with something usable in place of the broken value - the default shape, 1 hit, the default size / height / colors, blocking, no drop table")
	BreakableDB._reset()
	BreakableDB._parse({"breakables": "nope"})
	BreakableDB._loaded = true
	_check(BreakableDB.ids().is_empty() and BreakableDB.errors.size() == 1 and _says(BreakableDB.errors, "不是一个数组"),
		"BREAKABLE VALIDATION: a table that is not an array is one error and no kinds")
	BreakableDB._reset()
	BreakableDB._parse({"breakables": []})
	BreakableDB._loaded = true
	_check(BreakableDB.ids().is_empty() and BreakableDB.errors.is_empty(), "BREAKABLE VALIDATION: an empty table is not an error (no dungeon can place anything, that is all)")

	# 写坏的地牢配置: 种类那一条坏一条丢一条(权重写坏了换成 1), 数量写坏了按 0。校验要认得真正的种类: 先把表恢复成真的
	BreakableDB._reset()
	BreakableDB.ensure_loaded()
	WorldDB._reset()
	WorldDB._parse({"difficulties": [{"id": "normal", "name": "Normal", "color": "#ffffff"}], "regions": [{"id": "r", "dungeons": [
		{"id": "d_ok", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "breakables": [{"id": "barrel"}, {"id": "pot", "weight": 2}], "breakable_count": [1, 3]},
		{"id": "d_bad", "monsters": [{"id": "slime"}], "boss": "ogre_boss",
			"breakables": [{"id": "nope"}, {"weight": 2}, {"id": "barrel", "weight": 0}, {"id": "crate", "weight": -1}, "junk", {"id": "pot", "extra": 1}], "breakable_count": [3, 1]},
		{"id": "d_bad2", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "breakables": "barrel", "breakable_count": -1},
		{"id": "d_count", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "breakable_count": 2},
	]}]})
	WorldDB._loaded = true
	var wbad := WorldDB.errors
	var okay := WorldDB.dungeon("d_ok")
	var broken := WorldDB.dungeon("d_bad")
	var worse := WorldDB.dungeon("d_bad2")
	var counted := WorldDB.dungeon("d_count")
	var wanted := ["'nope': 可破坏物表里没有这一种", "breakables 里的一项要有 id", "weight 要是一个大于 0 的倍率", "不是一个对象: junk",
		"里有不认识的字段 'extra'", "breakable_count 要是一个 >= 0 的整数或者 [最少, 最多]", "breakables 不是一个数组"]
	_check(wbad.size() == 9 and _missing(wbad, wanted) == "", "BREAKABLE VALIDATION: all 9 problems in the dungeon configs are reported (expected 9)  %s" % _missing(wbad, wanted))
	_check(okay != null and okay.breakables.size() == 2 and okay.breakables[0].id == "barrel" and okay.breakables[0].weight == 1.0
		and okay.breakables[1].id == "pot" and okay.breakables[1].weight == 2.0 and okay.breakable_count == Vector2i(1, 3),
		"BREAKABLE VALIDATION: a well-formed dungeon keeps its kinds and weights and its count")
	_check(broken != null and broken.breakables.size() == 3 and broken.breakables[0].id == "barrel" and broken.breakables[0].weight == 1.0
		and broken.breakables[1].id == "crate" and broken.breakables[1].weight == 1.0 and broken.breakables[2].id == "pot" and broken.breakables[2].weight == 1.0
		and broken.breakable_count == Vector2i.ZERO,
		"BREAKABLE VALIDATION: entries with no id / an unknown kind / junk are dropped, the rest stay with a weight of 1 (one with an unknown key is reported but stays); an upside-down count gives 0")
	_check(worse != null and worse.breakables.is_empty() and worse.breakable_count == Vector2i.ZERO and counted != null and counted.breakables.is_empty()
		and counted.breakable_count == Vector2i(2, 2) and counted.roll_breakables(2, rng).is_empty(),
		"BREAKABLE VALIDATION: breakables that are not an array give none and a bad count gives 0; a count without kinds still rolls nothing")

	# 重新读真正的配置
	BreakableDB._reset()
	BreakableDB.ensure_loaded()
	WorldDB._reset()
	WorldDB.ensure_loaded()
	_check(BreakableDB.errors.is_empty() and BreakableDB.ids() == ids and WorldDB.errors.is_empty() and WorldDB.dungeon("forest_trail") != null,
		"BREAKABLE VALIDATION: the real tables load again after the broken ones")

# ---------------------------------------------------------------- 可破坏物: 规则
## 房间里怎么摆、谁能打得碎、一下怎么算、碎了之后(不挡路 / 掉东西 / 碎片 / 登记表)
func _test_breakables() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var arena := _room(main).arena
	var world := _room(main).world
	var fx: Node2D = main.get_node("FX")
	var lane := 416.0
	await _clear_field(main)
	var acc0 := player.accuracy
	player.crit_rate = 0.0
	player.magic_crit_rate = 0.0
	player.accuracy = -1000.0   # 对怪必 Miss: 可破坏物不掷命中, 照样打得中
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(2)
	var landed := [0]            # hit_landed 发了几次
	var hit_by: Array = []       # 谁的判定框打中了一下可破坏物(每一下记一个)
	var smashed: Array = []      # 碎的时候的样子(那一刻抄下来: 节点到帧末就释放了)
	battle.hit_landed.connect(func(_a: Entity, _t: Entity, _h: Hitbox, _n: int) -> void: landed[0] += 1)
	battle.breakable_hit.connect(func(a: Entity, _h: Hitbox, _b: Breakable) -> void: hit_by.append(a))
	battle.breakable_broken.connect(func(b: Breakable, a: Entity) -> void: smashed.append({
		"left": b.left, "obstacle": battle.obstacles.has(b), "listed": battle.breakables.has(b), "queued": b.is_queued_for_deletion(), "by_player": a == player}))

	# ---- 没碎的时候挡路(和障碍一样): 人物走到它跟前就停
	var crate := _spawn_breakable(main, "crate", Vector2(540.0, lane))
	await _step(1)
	var foot := crate.foot()
	_check(battle.breakables.size() == 1 and battle.breakables.has(crate) and battle.obstacles.has(crate) and crate.left == 2 and not crate.is_broken()
		and crate.level == _room(main).level and crate.difficulty == _dungeon(main).difficulty
		and crate.hurt_box() == Rect2(foot.x - 55.0, foot.y - 35.5 - 104.0, 110.0, 71.0 + 104.0),
		"BREAKABLE: an intact crate is listed as a breakable and as terrain, carrying the room's level; its hurt box is its 110 x 71 footprint grown 104 px upwards")
	Input.action_press("move_right")
	await _step(60)
	Input.action_release("move_right")
	_check(player.global_position.x > 440.0 and player.global_position.x < foot.x - 55.0 - 33.0, "BREAKABLE: the player walking at it stops short, as at any obstacle (%.0f)" % player.global_position.x)

	# ---- 一个判定框算一下: 挨了一下没碎; 不掷命中、不算打中、人物不顿帧
	var misses0 := battle.misses_dealt
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	var beyond := _spawn_breakable(main, "crate", Vector2(900.0, lane))   # 同一格, 但在判定框外面(框只到 700)
	await _step(2)
	player.start_attack(_smash_def())
	var cracked := await _until(func() -> bool: return _left_is(crate, 1), 12)
	var at_hit := player.hitstop
	await _step(40)   # 动作 0.6 秒(36 帧)早播完了: 要是顿了 0.3 秒的帧, 这会儿还在出招
	_check(cracked and at_hit == 0.0 and player.state != Entity.State.ATTACK and _left_is(crate, 1) and _left_is(beyond, 2)
		and battle.breakables.has(crate) and battle.obstacles.has(crate) and hit_by == [player] and smashed.is_empty(),
		"BREAKABLE: one swing counts as one hit - a crate that takes 2 is only cracked and still blocks; a box that stays out for several frames does not hit it twice, and the player does not freeze for it; one on the same lane but beyond the box is not touched")
	_check(landed[0] == 0 and battle.hits_dealt == 0 and battle.misses_dealt == misses0 and battle.depth_miss_count == 0,
		"BREAKABLE: hitting it is not a hit on a fighter - no hit_landed, nothing in the hit / miss statistics, and 0% accuracy does not matter")

	# ---- 再挨一下就碎了: 当场不挡路、从两份登记表里注销、发信号、放一滩碎片、到帧末释放; 人物能从它站的地方走过去
	player.start_attack(_smash_def())
	var broke := await _until(func() -> bool: return smashed.size() == 1, 12)
	_check(broke and smashed == [{"left": 0, "obstacle": false, "listed": false, "queued": true, "by_player": true}] and hit_by == [player, player] and landed[0] == 0,
		"BREAKABLE: the hit that uses up its last point breaks it - it is taken off both lists first, then announced with the player as the attacker")
	_check(not is_instance_valid(crate) and battle.breakables == [beyond] and battle.obstacles == [beyond] and _debris_count(fx) == 1
		and battle.first_obstacle(Rect2(foot - Vector2(55.0, 35.5), Vector2(110.0, 71.0))) == null,
		"BREAKABLE: ...the node is gone by the end of the frame, nothing of it stays in the lists, its old footprint no longer blocks, and a debris burst sits on the FX layer")
	var faded := await _until(func() -> bool: return _debris_count(fx) == 0, 60)
	_check(faded, "BREAKABLE: the debris fades out on its own")
	Input.action_press("move_right")
	await _step(70)
	Input.action_release("move_right")
	_check(player.global_position.x > foot.x + 55.0 + 33.0, "BREAKABLE: ...and the player now walks straight through where it stood (%.0f)" % player.global_position.x)

	# ---- 纵深够不着的不打(任务 64): 判定在地上的范围(纵深半格 32)碰到木箱的受击圆才算——圆心 = 占地区域的中心, 半径是占地宽度 110 的一半 55,
	# 一共够到 87 像素。人物站在下面那一行: 中心离它 112 像素的木箱够不着, 16 像素的那只够得着
	crate = _spawn_breakable(main, "crate", Vector2(540.0, lane))
	var straddle := _spawn_breakable(main, "crate", Vector2(700.0, lane + 96.0))
	var other := lane + 112.0
	player.global_position = _at(main, Vector2(400.0, other))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(2)
	var hits0 := hit_by.size()
	player.start_attack(_smash_def())
	await _step(45)
	_check(is_equal_approx(crate.circle_radius(), 55.0) and crate.foot().y - other == -112.0 and straddle.foot().y - other == -16.0
		and _left_is(crate, 2) and _left_is(straddle, 1) and hit_by.size() == hits0 + 1,
		"BREAKABLE: a box whose hurt circle is clear of the swing's depth range passes through - depth counts for breakables as for fighters (the swing's half lane 32 + the box's own radius 55 reach 87 px); one whose centre is 16 px from the player's line takes the hit")
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	await _step(2)
	player.start_attack(_smash_def())
	var same := await _until(func() -> bool: return _left_is(crate, 1), 12)
	await _step(40)
	_check(same and _left_is(straddle, 1) and hit_by.size() == hits0 + 2,
		"BREAKABLE: ...the same swing from the crate's own line cracks that one and leaves the other alone - 96 px away, 9 px out of the swing's depth range")
	await _idle_field(main, player)   # 这一下的判定框还在场上(活 3 帧), 等它没
	await _clear_breakables(main)

	# ---- 怪物的招打不碎它: 近身判定 / 飞行物 / 持续区域都从它身上穿过去(只有人物这一边的打得碎)。
	# 人物挪到下面一格的角落里: 不然怪的这些招会先打中他
	player.global_position = _at(main, Vector2(300.0, lane + 144.0))
	player.velocity = Vector2.ZERO
	crate = _spawn_breakable(main, "crate", Vector2(540.0, lane))
	hits0 = hit_by.size()
	var slime := _spawn_monster(main, "slime", Vector2(640.0, lane))
	slime.facing = -1
	slime.start_attack(_smash_def())
	await _step(45)
	_check(_left_is(crate, 2) and hit_by.size() == hits0, "BREAKABLE: a monster's melee swing goes right through it")
	await _clear_field(main)
	var spore := _spawn_monster(main, "spore_slime", Vector2(700.0, lane))
	spore.facing = -1
	spore.start_attack(spore.skills[0])
	var flown := await _until(func() -> bool: return battle.hazards.size() == 1 and battle.hazards[0] is Projectile, 30)
	await _step(20)   # 飞了约 0.33 秒 / 347 像素: 早从它(485 ~ 595)身上穿过去了, 还没飞出地面
	var shot: Projectile = battle.hazards[0] if not battle.hazards.is_empty() and battle.hazards[0] is Projectile else null
	_check(flown and shot != null and is_instance_valid(shot) and shot.global_position.x < foot.x - 55.0 and _left_is(crate, 2) and hit_by.size() == hits0,
		"BREAKABLE: a monster's shot passes a crate standing right in its path without touching it - and is not stopped by it")
	await _clear_field(main)
	var burster := _spawn_monster(main, "spore_slime", Vector2(560.0, lane + 10.0))
	burster.start_attack(burster.skills[1])
	await _step(50)   # 开出来那一下 + 0.6 秒的那一下, 椭圆正罩着它
	_check(not battle.hazards.is_empty() and _left_is(crate, 2) and hit_by.size() == hits0, "BREAKABLE: a monster's field ticking right on top of it leaves it alone")
	await _clear_field(main)

	# ---- 召唤物是人物这一边的: 它出手照样打得碎
	var seg := SkillDB.attack(SkillDB.skill("phantom_double"), 1)
	player._release(seg)
	var called := player.summons_of("phantom_double")
	var clone: Summon = called[0] if not called.is_empty() else null
	hits0 = hit_by.size()
	var clone_ok := clone != null and clone.team == Entity.Team.PLAYER
	if clone != null:
		clone.ai_enabled = false
		clone.global_position = _at(main, Vector2(450.0, lane))
		clone.facing = 1
		clone.start_attack(clone.attack)
	var by_clone := await _until(func() -> bool: return _left_is(crate, 1), 20)
	_check(clone_ok and by_clone and hit_by.size() == hits0 + 1 and hit_by[hit_by.size() - 1] == clone,
		"BREAKABLE: a summon is on the player's side - its own swing cracks the crate")
	await _clear_field(main)
	await _clear_breakables(main)

	# ---- 多段的技能: 每一段各算一下; 一下扫到两个也各算各的
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(2)
	crate = _spawn_breakable(main, "crate", Vector2(540.0, lane))
	var rock := _spawn_breakable(main, "boulder", Vector2(680.0, lane))
	hits0 = hit_by.size()
	var smashed0 := smashed.size()
	player.start_attack(_smash_def(0.05, 0.1, [[0.2, 0.25], [0.4, 0.45]]))
	await _step(14)   # 第一段(0.05 秒)和第二段(0.2 秒)都放过了
	_check(_left_is(rock, 1) and smashed.size() == smashed0 + 1 and hit_by.size() == hits0 + 4,
		"BREAKABLE: a 3-segment swing hits everything in reach once per segment: after two segments the crate (2) is gone and the boulder (3) has one point left")
	await _step(12)   # 第三段(0.4 秒)
	_check(not is_instance_valid(rock) and smashed.size() == smashed0 + 2 and hit_by.size() == hits0 + 5 and hit_by.slice(hits0).all(func(a: Entity) -> bool: return a == player),
		"BREAKABLE: ...and the third segment finishes the boulder - five hits in all, one per box, nothing once they are gone")
	await _idle_field(main, player)   # 第三段的判定框还能活一两帧: 等它没, 不然它会打到下一块新摆的

	# ---- 人物放的飞行物: 不穿透的打中它就没(它后面的怪挨不着); 穿透的穿过去、一路每个各算一下
	player.accuracy = acc0
	crate = _spawn_breakable(main, "crate", Vector2(560.0, lane))
	var target := _spawn_monster(main, "slime", Vector2(700.0, lane))
	target.max_hp = 5000
	target.hp = 5000
	var blade: AttackDef = SkillDB.attack(SkillDB.skill("flying_blade"), 1)
	var dmg := _damage(player, target, blade)
	var stuck: AttackDef = blade.duplicate()
	stuck.pierce = false
	hits0 = hit_by.size()
	Projectile.launch(world, arena, player, stuck)
	var stopped := await _until(func() -> bool: return battle.hazards.is_empty(), 90)
	_check(stopped and _left_is(crate, 1) and target.hp == 5000 and hit_by.size() == hits0 + 1,
		"BREAKABLE: the player's non-piercing shot is used up on the crate it reaches - it never gets to the monster behind it")
	hits0 = hit_by.size()
	Projectile.launch(world, arena, player, blade)
	await _step(40)
	_check(not is_instance_valid(crate) and target.hp == 5000 - dmg and hit_by.size() == hits0 + 1 and landed[0] == 1,
		"BREAKABLE: a piercing blade goes through the crate (breaking it with its last point) and on into the monster behind - one hit each, and only the monster's counts as a hit")
	await _clear_field(main)   # 被打飞到 716 的那只还在判定框(到 700)的边上看得到: 先清场

	# ---- 一个判定框先碰可破坏物、再碰人(BattleSpace._resolve 里可破坏物排在实体前面)。要在同一帧里两样都够着才看得出来:
	#      放一个不会飞的不穿透飞行物(速度 0, 停在放出来的地方), 受击框和怪的包围盒从第一帧起就都在它的判定框里——平局。
	#      木箱先挨: 这一下被它用掉, 怪一下都不挨。近身的判定框没有"打中就没了"这一说: 同一下里两样都打
	await _idle_field(main, player)
	await _clear_breakables(main)
	var still: AttackDef = blade.duplicate()
	still.pierce = false
	still.shot_speed = 0.0
	Projectile.launch(world, arena, player, still)
	var shot_box: Rect2 = battle.hazards[battle.hazards.size() - 1].hitboxes[0].world_rect()
	# 木箱立在判定框的右沿上(受击框压着判定框最后 20 像素), 怪紧挨在它右边(包围盒的左沿比受击框的左沿靠右 4 像素)
	crate = _spawn_breakable(main, "crate", Vector2(shot_box.end.x, lane))
	var crowd := _spawn_monster(main, "slime", Vector2(crate.hurt_box().position.x + 4.0 + 14.0, lane))
	crowd.max_hp = 5000
	crowd.hp = 5000
	crowd.global_position.x += (crate.hurt_box().position.x + 4.0) - crowd.bounds.position.x
	crowd.velocity = Vector2.ZERO
	hits0 = hit_by.size()
	var landed0: int = landed[0]
	var crate_box: Rect2 = crate.hurt_box()
	var crowd_box: Rect2 = crowd.bounds
	var tie := await _until(func() -> bool: return battle.hazards.is_empty(), 12)
	await _step(2)
	_check(tie and _left_is(crate, 1) and crowd.hp == 5000 and hit_by.size() == hits0 + 1 and landed[0] == landed0,
		"BREAKABLE: a box meets breakables before it meets fighters - a non-piercing shot whose box holds a crate and a monster crowding it at once is spent on the crate, and the monster takes nothing"
			+ "  [tie %s, crate %d, hp %s, hits +%d, landed %d -> %d, box %s, crate box %s, crowd box %s]" % [str(tie), _left_int(crate), str(crowd.hp), hit_by.size() - hits0,
			landed0, landed[0], str(shot_box), str(crate_box), str(crowd_box)])
	hits0 = hit_by.size()
	var smashed0b := smashed.size()
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(2)
	player.start_attack(_smash_def())
	var both := await _until(func() -> bool: return smashed.size() == smashed0b + 1 and landed[0] == landed0 + 1, 12)
	_check(both and _is_smashed(crate) and crowd.hp < 5000 and hit_by.size() == hits0 + 1,
		"BREAKABLE: ...a strike is never spent - the same swing breaks the crate and lands on the monster crowding it")
	await _clear_field(main)

	# ---- 持续区域: 每个节拍各算一下, 不看高度也不看格; 受击圆碰到椭圆的才算(石头的圆是占地 154 的一半 77: 中心离椭圆 137 像素的那只碰不到)
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	player.facing = 1
	crate = _spawn_breakable(main, "boulder", Vector2(729.0, lane - 20.0))   # 中心跟前 20 像素, 在另一格里: 区域不看格
	var far := _spawn_breakable(main, "boulder", Vector2(1140.0, lane - 20.0))   # 同一行, 但在椭圆外面(横向差 411, 椭圆的横向半径 274)
	hits0 = hit_by.size()
	Field.open(arena, player, SkillDB.attack(SkillDB.skill("searing_ground"), 1))   # 中心在人物前面 329: (729, lane), 横向 274 / 纵深 110
	var ticked := await _until(func() -> bool: return hit_by.size() >= hits0 + 3, 80)
	_check(ticked and hit_by.size() == hits0 + 3 and _is_smashed(crate) and _left_is(far, 3),
		"BREAKABLE: a field ticks a boulder whose hurt circle touches the ellipse once per beat until it breaks (3 beats), whatever lane it is in; one 137 px clear of it is never touched")
	await _clear_field(main)
	await _clear_breakables(main)

	# ---- 碎了掉东西: 按自己的掉落表掷(和怪物共用那一套), 吃等级和难度的倍率; 算怪物掉的, 捡起来记进这一趟
	var run := _game(main).run
	_sweep_ground(world)   # 前面几块碎的木箱 / 石头按真正的掉落表掉了东西: 先清场, 下面只数这一块的
	await _step(2)
	DropDB._reset()
	DropDB._parse({"gear": {"chance": 1.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]}, "monsters": [
		{"id": "t_box", "gear_chance": 0.0, "drops": [{"item": "slime_jelly", "chance": 0.5}], "gold": {"chance": 1.0, "amount": [10, 10], "per_level": 2}},
		{"id": "t_gear", "gear_chance": 1.0, "drops": []}]})
	DropDB._loaded = true
	BreakableDB._reset()
	BreakableDB._parse({"breakables": [{"id": "t_box", "shape": "crate", "hits": 1, "drop_table": "t_box"},
		{"id": "t_gear", "shape": "crate", "hits": 1, "drop_table": "t_gear"}]})
	BreakableDB._loaded = true
	var hard := GameData.DifficultyDef.new()
	hard.gold = 2.0
	hard.drops = 4.0
	# 箱子离人物 480 像素起: 金币会撒到离箱子 151 ~ 261 像素的地方, 人物在 400 站着拾取范围是 192 —— 再近就会被走过去自动捡走, 下面要先数地上有几堆
	for i in 6:
		_spawn_breakable(main, "t_box", Vector2(880.0 + 44.0 * float(i), lane), 1)                      # 1 级、没有难度
		_spawn_breakable(main, "t_box", Vector2(880.0 + 44.0 * float(i), lane + 80.0), 5, hard)   # 5 级、金币 x2 掉落率 x4
	# 3 级、必掉装备的三个箱子摆在更深的地方(下面两招够不着它: 第二招从 lane + 80 打, 纵深半格 32 + 这种箱子的受击圆 35.5 只到 67.5): 最后直接打碎, 看掉出来的装备是哪一档
	for i in 3:
		_spawn_breakable(main, "t_gear", Vector2(880.0 + 50.0 * float(i), lane + 160.0), 3)
	var items0 := _ground(world).size()
	var piles0 := _piles(world).size()
	var gold0 := run.gold
	var loot0 := run.loot_count("slime_jelly")
	seed(2901)   # 掷掉落用的是全局随机数: 固定下来(下面"每个都掉"靠的是倍率把 50% 顶到 100%, 不是运气)
	player.start_attack(_smash_def(0.05, 0.1, [], 800.0))
	var gone := await _until(func() -> bool: return battle.breakables.size() == 9, 12)   # 第一排的 6 个都没了: 剩第二排的 6 个 + 更深一格里的 3 个装备箱
	var settled := await _until(func() -> bool: return _all_settled(world), 60)
	var jelly := 0
	var dropped_ok := true
	for g in _ground(world):
		dropped_ok = dropped_ok and g.dropped and g.stack.def.id == "slime_jelly" and g.stack.count == 1
		jelly += 1
	var tens := true
	for p in _piles(world):
		tens = tens and p.amount == 10
	_check(gone and settled and _piles(world).size() == piles0 + 6 and tens and dropped_ok and jelly <= 6,
		"BREAKABLE: six 1st-level boxes with no difficulty break into six piles of 10 gold and up to six jellies (a 50%% roll each) - all of it marked as dropped loot (%d jellies)"
			% jelly + "  [gone %s settled %s piles %d -> %d tens %s items_ok %s]" % [str(gone), str(settled), piles0, _piles(world).size(), str(tens), str(dropped_ok)])
	# 捡东西: 地上还有就捡第一个(捡掉的节点到帧末就释放了, 不能拿着一份旧列表挨个走)。金币走过去自动捡, 物品站在旁边按 X
	var tries := 0
	while not _piles(world).is_empty() and tries < 30:
		player.global_position = _piles(world)[0].landing_point()
		player.velocity = Vector2.ZERO
		await _step(2)
		tries += 1
	tries = 0
	while not _ground(world).is_empty() and tries < 30:
		player.global_position = _ground(world)[0].landing_point() + Vector2(-30.0, 0.0)
		player.velocity = Vector2.ZERO
		await _step(2)
		await _press("pick_up")
		tries += 1
	await _step(2)
	_check(run.gold == gold0 + 60 and run.loot_count("slime_jelly") == loot0 + jelly and _piles(world).is_empty() and _ground(world).is_empty(),
		"BREAKABLE: picking it up goes to the run's log like any loot - the gold by walking over it, the items with X")
	await _idle_field(main, player)   # 捡东西用不了 36 帧: 上一下的动作可能还没播完(攻击状态里 start_attack 不放行)
	player.global_position = _at(main, Vector2(400.0, lane + 80.0))
	player.velocity = Vector2.ZERO
	await _step(2)
	player.start_attack(_smash_def(0.05, 0.1, [], 800.0))
	var gone2 := await _until(func() -> bool: return battle.breakables.size() == 3, 12)   # 第二排也没了, 只剩 3 个装备箱
	var settled2 := await _until(func() -> bool: return _all_settled(world), 60)
	var six := true
	for p in _piles(world):
		six = six and p.amount == 36   # (10 + 2 x 4) x 难度的 2
	_check(gone2 and settled2 and _piles(world).size() == 6 and six and _ground(world).size() == 6,
		"BREAKABLE: the same boxes at the 5th level under a 2x gold / 4x drop-rate difficulty give 36 gold each, and every one of the six drops its jelly")
	# 碎了掉的装备按房间的等级掷: 3 级的箱子里只会出 1 级那一档的装备(窗口是 +-2; 按别的等级掷就换了一档)
	var tier1 := true
	var gear_n := 0
	for b in battle.breakables.duplicate():   # 碎一个就从登记表里去掉一个: 拿一份副本挨个走
		b.take_hit(player)
	await _step(40)
	for g in _ground(world):
		if g.stack.def.type == ItemDef.Type.EQUIPMENT:
			gear_n += 1
			tier1 = tier1 and g.stack.def.level == 1
	_check(gear_n == 3 and tier1 and battle.breakables.is_empty(), "BREAKABLE: gear out of a box is rolled for the room's level - a 3rd-level box gives the 1st-level tier and nothing else (%d pieces)" % gear_n)
	for pile in _piles(world):
		pile.take(pile.amount)
	for g in _ground(world):
		g.take(g.stack.count)
	await _step(2)
	# 先把掉落表换回真正的, 再重读可破坏物表(它校验掉落表)
	DropDB._reset()
	DropDB.ensure_loaded()
	BreakableDB._reset()
	BreakableDB.ensure_loaded()

	# ---- 不挡路的那种: 不是地形, 人物从它身上走过去; 照样打得碎; 没写掉落表的什么都不掉
	await _idle_field(main, player)   # 等上一招的判定框没了再摆
	player.global_position = _at(main, Vector2(480.0, lane))
	player.velocity = Vector2.ZERO
	await _step(2)
	var pile := _spawn_breakable(main, "bone_pile", Vector2(540.0, lane))
	await _step(1)
	_check(battle.breakables.has(pile) and not battle.obstacles.has(pile), "BREAKABLE: a kind marked blocking: false is a breakable but not terrain")
	Input.action_press("move_right")
	await _step(40)
	Input.action_release("move_right")
	_check(player.global_position.x > 540.0 + 30.0, "BREAKABLE: ...so the player walks right over where it lies (%.0f)" % player.global_position.x)
	var left_behind := _ground(world).size() + _piles(world).size()
	pile.take_hit(player)
	await _step(2)
	_check(not is_instance_valid(pile) and _ground(world).size() + _piles(world).size() == left_behind,
		"BREAKABLE: ...it breaks like the rest, and a kind with no drop table leaves nothing behind")
	_check(DropDB.errors.is_empty() and BreakableDB.errors.is_empty() and BreakableDB.ids() == ["barrel", "pot", "crate", "boulder", "bone_pile", "old_chest", "supply_crate", "syl_flowerpot", "syl_jar", "syl_crate", "poison_jar", "oil_barrel", "blast_barrel", "chain_bell", "ice_pillar", "weak_wall"],
		"BREAKABLE: the real drop tables and the real breakable table load again after the test ones")
	await _drop(main)

	# ---- 房间里怎么摆: 地牢的配置说种类和数量; 和障碍一样让开门口 / 堆 / 障碍, 怪不刷在它里面; 起点 / 奇遇房没有;
	#      用另一条随机数流(摆不摆它, 怪和障碍的位置一样); 没清空的房间再进来是重建的, 清空过的再进来是空的
	main = await _spawn()
	player = _player(main)
	battle = main.get_node("Battle")
	var full := _breakable_dungeon("full", [{"id": "barrel"}, {"id": "pot", "weight": 3.0}, {"id": "bone_pile"}], Vector2i(1, 2), 3)
	var tough := GameData.DifficultyDef.new()
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(START, Vector2i.ONE, RoomDef.Kind.START), RoomDef.new(Vector2i(-1, 0)), RoomDef.new(Vector2i(1, 0)),
		RoomDef.new(Vector2i(0, 1), Vector2i.ONE, RoomDef.Kind.EVENT), RoomDef.new(BOSS, Vector2i.ONE, RoomDef.Kind.BOSS),
	], START, BOSS)
	# 手工布局的内容种子跟着 layout.rng_seed 走(不写是 0)。人物 288 高以后可破坏物 / 障碍都变大了: 0 号种子里 (-1, 0) 那间的
	# 障碍(285 宽)把能摆的地方占满了, 掷出来的 1 ~ 2 个可破坏物一个都摆不下——挑了 27 号: 每间都摆得上、怪都不在门边上,
	# 而且这间里的怪刷的时候没让过可破坏物的占地(换掉定义重建, 怪和障碍还在原地, 见下面那一考)
	layout.rng_seed = 27
	await _game(main).enter_dungeon(full, layout, tough)
	await _step(2)
	var d := _dungeon(main)
	var placed_ok := d.room.breakables.is_empty()
	var listed_ok := true
	var why := ""
	for c: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), BOSS, Vector2i(0, 1)]:
		d.jump_to(c)
		_pacify(main)
		var r := d.room
		# 怪站在哪儿看刚刷出来的那一刻(还没走物理帧): 贴着侧墙刷的怪第一帧会被自己的画面包围盒推离墙(Entity._clamp_x, 旧规矩, 对障碍也一样),
		# 推完可能正好站在一个不挡路的摆设上
		var spawned_ok := _content_is_valid(r)
		await _step(2)
		var room_ok := spawned_ok and r.breakables.size() >= 1 and r.breakables.size() <= 2 * r.units() and _obstacles_are_polite(r) and not _obstacles_overlap(r)
		why += "[%s: %d units, %d breakables, polite %s, spawned %s] " % [str(c), r.units(), r.breakables.size(), str(_obstacles_are_polite(r)), str(spawned_ok)]
		for b in r.breakables:
			room_ok = room_ok and (b.def.id == "barrel" or b.def.id == "pot" or b.def.id == "bone_pile") and b.get_parent() == r.world
			room_ok = room_ok and b.arena == r.arena and b.level == 3 and b.difficulty == tough
			listed_ok = listed_ok and battle.breakables.has(b) and battle.obstacles.has(b) == b.def.blocking
		if c == Vector2i(0, 1):
			room_ok = r.breakables.is_empty()   # 奇遇房什么都不摆
		placed_ok = placed_ok and room_ok
		var here := _all_alive(battle.breakables) and battle.breakables.all(func(b: Breakable) -> bool: return b.get_parent() == d.room.world)
		here = here and battle.obstacles.all(func(o: Obstacle) -> bool: return o.get_parent() == d.room.world)
		listed_ok = listed_ok and here
	_check(placed_ok and listed_ok,
		"BREAKABLE: rooms place 1 ~ 2 of the dungeon's kinds, carrying the room's level and difficulty; as polite as obstacles (clear of doors, packs, each other and the other obstacles, no monster inside); the start room and the event room place none; blocking kinds are terrain, the rest are not; the lists hold only the current room's  %s" % why)

	# 同一个房间: 打碎全部、出去再回来 -> 重建得和原来一模一样(打碎的也回来了, 怪也是, 房间没清空);
	# 换成没配可破坏物的地牢定义、同一个布局 -> 怪和障碍还在原来的位置(它们用的是另一条随机数流)
	var side := Vector2i(-1, 0)
	d.jump_to(side)
	_pacify(main)
	await _step(2)
	var before: Array = _furniture_of(d.room)
	var count0 := d.room.breakables.size()
	for b in d.room.breakables:
		b.take_hit(player)
	d.jump_to(Vector2i(1, 0))
	_pacify(main)
	await _step(2)
	d.jump_to(side)
	_pacify(main)
	await _step(2)
	var again := count0 > 0 and d.room.breakables.size() == count0 and _furniture_of(d.room) == before
	d.def = _make_dungeon("plain", "Plain", 1)
	d.build(layout)
	await _step(2)
	d.jump_to(side)
	_pacify(main)
	await _step(2)
	_check(again and d.room.breakables.is_empty() and _furniture_of(d.room) == before,
		"BREAKABLE: leaving a room that is not cleared and coming back rebuilds it whole - breakables back, monsters and obstacles where they were; and without breakables in the dungeon's def they all sit exactly there too")

	# 清空过的房间再进来是空的: 障碍和可破坏物都不重建
	d.def = full
	d.build(layout)
	await _step(2)
	d.jump_to(side)
	_pacify(main)
	await _step(2)
	var had := d.room.breakables.size()
	_kill_all(main)
	await _step(5)
	d.jump_to(Vector2i(1, 0))
	_pacify(main)
	await _step(2)
	d.jump_to(side)
	await _step(2)
	_check(had > 0 and d.cleared.has(side) and d.room.breakables.is_empty() and _obstacles_in(d.room).is_empty(),
		"BREAKABLE: a room that was cleared comes back empty - obstacles and breakables alike")

	# 摆放考得刁一点: 怪多、可破坏物也多(每个单元 8 个)的房间换 8 个内容种子重建——一个单元的房间和 3 x 2 的大房间(怪按单元分堆)各一个——
	# 每次刷出来的怪(刚刷出来、还没走物理帧)都不压着可破坏物, 障碍(算上可破坏物)都不压门口的留空和怪物的堆, 两两不互相压
	var busy := _breakable_dungeon("busy", [{"id": "barrel"}, {"id": "crate"}, {"id": "bone_pile"}], Vector2i(8, 8))
	busy.monsters = [_allow("slime")]
	busy.monster_budget = 600
	var roomy := _breakable_dungeon("roomy", [{"id": "barrel"}, {"id": "crate"}, {"id": "bone_pile"}], Vector2i(8, 8))
	roomy.monsters = [_allow("slime")]
	roomy.monster_budget = 50
	var wide := DungeonLayout.from_rooms([
		RoomDef.new(START, Vector2i.ONE, RoomDef.Kind.START), RoomDef.new(Vector2i(1, 0), Vector2i(3, 2), RoomDef.Kind.NORMAL),
		RoomDef.new(side, Vector2i.ONE), RoomDef.new(BOSS, Vector2i.ONE, RoomDef.Kind.BOSS),
	], START, BOSS)
	var inside := ""
	var rude := ""
	var crowds := ""
	for k in 8:
		for which in 2:
			var cell := side if which == 0 else Vector2i(1, 0)
			if which == 0:
				wide.rng_seed = k + 1
				d.def = busy
				d.build(wide)   # 从起点房重新开始: 下一次跳进去的房间按当时的定义重建
			else:
				d.def = roomy
			d.jump_to(cell)
			var r: Room = d.room
			crowds += "%d/%d " % [r.breakables.size(), r.monsters.size()]
			if not _obstacles_are_polite(r) or _obstacles_overlap(r):
				rude += "[seed %d, %s] " % [k + 1, str(cell)]
			for m in r.monsters:
				if not is_instance_valid(m):
					continue
				var area := Rect2(m.global_position - m.footprint * 0.5, m.footprint).grow(8.0)
				for b in r.breakables:
					if area.intersects(b.footprint()):
						inside += "[seed %d: %s stands in %s] " % [k + 1, m.def.id, b.def.id]
	_check(inside == "", "BREAKABLE: monsters are never spawned inside a breakable (crowded rooms, 1-unit and 3 x 2, rebuilt from 8 seeds; breakables/monsters each time: %s)  %s" % [crowds, inside])
	_check(rude == "", "BREAKABLE: ...and wherever they land, nothing sits in a door's keep-out or on a pack, and no two obstacles (breakables included) overlap - 8 seeds of two crowded rooms  %s" % rude)

	# 掷出来摆不下的可破坏物 / 陷阱当场释放, 不留孤儿节点(原来直接丢掉: 人物 288 高以后一屏的房间常常摆不下, 每建一次房间漏几个节点)
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var cramped := _breakable_dungeon("cramped", [{"id": "crate"}], Vector2i(8, 8))
	cramped.traps = [_allow("spike_trap")]
	cramped.trap_count = Vector2i(8, 8)
	d.def = cramped
	d.jump_to(side)
	var packed: Room = d.room
	_check(packed.breakables.size() + packed.traps.size() < 16 and is_equal_approx(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), orphans),
		"BREAKABLE: a breakable or a trap the room has no room for is freed on the spot - building a room leaves no orphan node behind (8 crates and 8 spikes rolled for one screen, %d and %d placed)" % [packed.breakables.size(), packed.traps.size()])
	await _drop(main)

## 正常模式的装备柜。试穿不能动存档，套装跨门槛、磨损和单件词条都跟真正穿戴走同一笔账。
func _test_wardrobe() -> void:
	var cuts := {}
	var complete := true
	for id in ItemDB.ids():
		var item := ItemDB.item(id)
		var icon := RealmArt.item_icon(item)
		if not item.drop.is_empty() and item.icon.contains("#"):
			complete = complete and icon != null and icon == UiKit.icon(item.icon)
			continue
		var piece := icon as AtlasTexture
		if piece == null or piece.atlas == null or not Rect2(Vector2.ZERO, piece.atlas.get_size()).encloses(piece.region):
			complete = false
			continue
		cuts[[piece.atlas, piece.region]] = true
	_check(complete and cuts.size() == ItemDB.ids().size() - 1, "WARDROBE: distinct atlas regions for ordinary items and the original custom drop art")
	var trial := Inventory.new()
	var jacket := ItemStack.new(ItemDB.item("scout_jacket"))
	var badge := ItemStack.new(ItemDB.item("scout_badge"))
	trial.equipped["top"] = jacket
	var delta := trial.equip_delta(badge)
	_check(delta == {"atk": 10.0, "def": 10.0, "move_speed": 3.0, "hit": 2.0}, "WARDROBE: preview includes newly activated two-piece bonuses")
	trial.equipped["support"] = badge
	var chain := ItemStack.new(ItemDB.item("tempered_chain"))
	delta = trial.equip_delta(chain)
	_check(delta.get("move_speed") == -3.0 and delta.get("hit") == -2.0, "WARDROBE: losing a set removes bonuses absent from the replacement")
	trial.equipped.erase("support")
	jacket.durability = 0
	_check(trial.equip_delta(badge) == {"atk": 10.0, "def": 10.0}, "WARDROBE: broken armor no longer activates a set")
	trial.equipped.clear()
	var blade := ItemStack.new(ItemDB.item("moonlit_sabre"))
	blade.plus = 3
	blade.amplify = "str"
	blade.affixes.append({"id": "vigor", "value": 14, "locked": true})
	delta = trial.equip_delta(blade)
	trial.equipped["weapon"] = blade
	_check(not blade.enhance_stats().is_empty() and not blade.amplify_stats().is_empty() and delta.get("hp") == 44.0
		and delta == trial.stat_totals() and trial.equip_delta(blade).is_empty(), "WARDROBE: reinforcement, amplification and locked affixes agree with actual gear, identical bonuses cancel")
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var player := _game(main).player
	player.set_base_class("warrioress")
	var inv := player.inventory
	var ui: CanvasLayer = main.get_node("ItemUI")
	var stats: CanvasLayer = main.get_node("CharacterUI")
	await _press("toggle_inventory")
	await _step(6)
	var rect: Rect2 = ui._window.get_global_rect()
	var places := {}
	for slot in ItemDB.slots():
		var view: ItemSlot = ui.slot_view(Inventory.Ref.equip(slot.id))
		if view != null and view.is_visible_in_tree() and rect.encloses(view.get_global_rect()):
			places[view.get_global_rect().get_center()] = true
	_check(places.size() == 13 and ui._space.text.ends_with("14 / 18"), "WARDROBE: all thirteen gear positions fit and the free count excludes locked rows")
	var art := ui._doll_preview.texture as AtlasTexture
	_check(art != null and art.atlas == RealmArt.sheet("warrioress"), "WARDROBE: use the selected hero's illustrated portrait")
	var at := func(ref: Inventory.Ref) -> Vector2:
		return ui.slot_view(ref).get_global_rect().get_center()
	var sword := Inventory.Ref.bag("equipment", 0)
	var data := inv.to_save()
	await _mouse_move(at.call(sword))
	await _step(4)
	_check(ui._comparison.is_visible_in_tree() and ui._compare_rows.get_child_count() == 4 and ui._compare_title.text.contains("Training Sword")
		and inv.equip_delta(inv.stack_at(sword)) == {"atk": 10.0, "attack_speed": 5.0} and inv.to_save() == data, "WARDROBE: hovering the starter sword previews the differences without a swap")
	var tip: Rect2 = ui._tooltip.get_global_rect()
	_check(Rect2(0, 0, 1280, 616).encloses(tip) and not tip.intersects(rect), "WARDROBE: comparison stays on screen clear of the bag and quick slots")
	await _mouse_click(at.call(sword), MOUSE_BUTTON_RIGHT)
	await _step(4)
	_check(inv.equipped.weapon.def.id == "iron_sword" and ui._compare_title.text.contains("Iron Sword")
		and inv.equip_delta(inv.stack_at(sword)) == {"atk": -10.0, "attack_speed": -5.0}, "WARDROBE: a real swap reverses the comparison under the pointer")
	await _mouse_move(at.call(Inventory.Ref.equip("weapon")))
	await _step(3)
	_check(ui._tooltip.visible and not ui._comparison.visible and ui._tt_name.text == "Iron Sword", "WARDROBE: worn equipment does not compare against itself")
	await _mouse_move(at.call(Inventory.Ref.bag("equipment", 18)))
	await _step(3)
	_check(not ui._comparison.visible and not ui._compare_icon.visible and ui._tt_name.text == "Locked", "WARDROBE: locked cells clear comparison and illustration")
	await _mouse_click(ui._tab_buttons[1].get_global_rect().get_center())
	await _step(3)
	await _mouse_move(at.call(Inventory.Ref.bag("consumable", 0)))
	await _step(3)
	_check(ui._tooltip.visible and ui._compare_icon.visible and not ui._comparison.visible and ui._tt_effect.visible, "WARDROBE: a potion restores the illustration and shows its use effect")
	await _mouse_click(ui._attributes.get_global_rect().get_center())
	await _step(5)
	_check(stats.is_open() and ui.is_open() and not stats._window.get_global_rect().intersects(ui._window.get_global_rect()), "WARDROBE: the stats button opens a second window next to equipment")
	var w := UiWindow.find("inventory")
	var start := w.handle.get_global_rect().get_center()
	await _mouse_drag(start, start + Vector2(-70, -30))
	await _step(4)
	_check(not w.is_home() and w.handle.get_global_rect().get_center().x < start.x - 40, "WARDROBE: automatic arrangement respects dragged windows")
	await _mouse_click(w.handle.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await _step(4)
	_check(w.is_home() and w.handle.get_global_rect().get_center().is_equal_approx(start), "WARDROBE: right-click restores the paired layout")
	player.set_base_class("sorceress")
	I18n.set_locale("zh_CN")
	await _step(4)
	art = ui._doll_preview.texture as AtlasTexture
	_check(art != null and art.atlas == RealmArt.sheet("sorceress") and ui._stat_names["atk"].text == ItemDB.stat_name("atk")
		and not ui._space.text.contains("Open slots"), "WARDROBE: portrait, summary and capacity follow class and language changes in place")
	I18n.set_locale("en")
	await _drop(main)
	Game.dev_mode = dev
