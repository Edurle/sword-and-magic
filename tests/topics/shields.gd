extends "res://tests/harness.gd"
## 测试的主题之一: 护盾 / 按次数的盾和多层盾 / 常驻来源的护盾。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

## 一串护盾(ShieldSpec 的列表)写成一串字(比较用): "0:300/1:100" = 物理护盾盾值 300、魔法护盾盾值 100(整数的盾值不带小数点);
## 按次数的(任务 80)写 "1:3 hits"(每层挡 3 下), 多层的末尾带 x 几层("0:200x3" / "1:3 hitsx2")
func _shields_text(list: Array) -> String:
	var parts: PackedStringArray = []
	for s in list:
		var many := "" if s.layers_at(1) <= 1 else "x%d" % s.layers_at(1)
		if s.by_hits():
			parts.append("%d:%d hits%s" % [s.kind, s.size_at(1), many])
			continue
		elif s.amount == null:
			parts.append("%d:-" % s.kind)   # 盾值没读进来(规则被改坏时才会这样)
			continue
		var amount: float = s.amount.at(1)
		parts.append("%d:%s%s" % [s.kind, str(int(amount)) if amount == floorf(amount) else str(amount), many])
	return "/".join(parts)

## 一列状态(Entity.statuses() 的样子)里第 i 项的某一项; 越界、或者这一项没有这个键时是 nothing(同 _shield_stat: 让断言干净地红, 不是脚本错误)
func _status_at(list: Array, i: int, key: String, nothing: Variant = -1) -> Variant:
	if i < 0 or i >= list.size():
		return nothing
	var row: Dictionary = list[i]
	return row[key] if row.has(key) else nothing

## 一列状态里第 i 项的整份; 越界时是一项"什么都不是"的(各键都齐、数都是 -1: 护盾的 amount / hits / layers 也在), 拿去画图标(StatusIcons)不会出脚本错误
func _status_row(list: Array, i: int) -> Dictionary:
	if i < 0 or i >= list.size():
		return {"name": "", "color": Color.BLACK, "left": -1.0, "total": -1.0, "control": false, "amount": -1, "amount_total": -1, "hits": -1, "hits_total": -1, "layers": -1, "layers_total": -1}
	return list[i]

## 一份改过的技能表(护盾的规则 / 界面测试用, 真表里没有带护盾的技能): War Cry 带上 shields(配置里的写法),
## 只回血的 Second Wind 换成一个只带魔法护盾的增益 v_ward(它的格子空出来给它; 盾值的写法是 ward)。用完 SkillDB._reset() 再 ensure_loaded() 读回真的
func _shield_skills(shields: Variant, ward: Variant = "magic") -> Dictionary:
	var sd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var list: Array = []
	for s: Dictionary in sd["skills"]:
		if str(s["id"]) == "second_wind":
			list.append({"id": "v_ward", "name": "V Ward", "type": "buff", "icon": "res://icon.svg", "pos": [4, 1], "mp": 5, "time": 8, "shield": ward})
			continue
		if str(s["id"]) == "war_cry":
			s["shield"] = shields
		list.append(s)
	sd["skills"] = list
	return sd

## 一个带着减益(Hexed)和眩晕的判定段(魔法 / 物理), 拿去走 BattleSpace._resolve: 看这两样上不上得了。
## 判定框 400 x 80: 从出招的人脚下朝它面向的那一边铺开, 那一侧同格的都碰得到
func _tagged_hit(magic: bool) -> AttackDef:
	return AttackDef.make({"damage": 20, "magic": magic, "hitstop": 0.06, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 400.0, 80.0),
		"debuff": {"name": "Hexed", "time": 4.0, "stats": {"move_speed": -30.0}}, "ailment": {"kind": "stun", "chance": 100.0, "time": 2.0}})

## 测试里现搭的一个护盾(配置里写的那种, 见 CharacterDB.ShieldSpec): kind 是 CharacterDB.Shield, amount 是盾值(每一级都一样)
func _ward(kind: int, amount: float) -> CharacterDB.ShieldSpec:
	var s := CharacterDB.ShieldSpec.new()
	s.kind = kind
	s.amount = SkillDef.Scaled.new()
	s.amount.base = amount
	return s

# ---------------------------------------------------------------- 护盾: 配置
## 默认盾值(character.json 的 combat.shield: 不写 / 分开写 / 写坏了)、配置里写护盾的几种写法(只写种类用默认盾值 / 对象带盾值 / 写坏了报出来、那一种不收)、
## 增益技能 / 增益药水 / 怪物表里的 shield(读对了没: 技能的盾值按等级线性)、提示框里的那几句(英文 / 中文)
func _test_shields_config() -> void:
	var PHYSICAL: int = CharacterDB.Shield.PHYSICAL
	var MAGIC: int = CharacterDB.Shield.MAGIC

	# ---- 数值(真正的表): 两种护盾的默认盾值都是 100(character.json combat.shield); 种类的写法 / 名字 / 颜色
	CharacterDB.ensure_loaded()
	_check(CharacterDB.errors.is_empty() and is_equal_approx(CharacterDB.shield_amount(PHYSICAL), 100.0) and is_equal_approx(CharacterDB.shield_amount(MAGIC), 100.0)
		and CharacterDB.SHIELD_IDS == ["physical", "magic"] and PackedStringArray(CharacterDB.SHIELD_NAMES) == PackedStringArray(["Physical Shield", "Magic Shield"])
		and CharacterDB.SHIELD_COLORS.size() == 2 and CharacterDB.SHIELD_COLORS[0] != CharacterDB.SHIELD_COLORS[1] and CharacterDB.SHIELD_COLORS[0] != Entity.ARMOR_COLOR
		and CharacterDB.SHIELD_COLORS[0] != AilmentDB.DEBUFF_COLOR and CharacterDB.SHIELD_COLORS[1] != AilmentDB.DEBUFF_COLOR,
		"SHIELD CONFIG: two kinds of shield, physical and magic, each with a default amount of 100 (character.json combat.shield); ids, names and colors line up with the kinds")
	_check(CharacterDB.shield_text(PHYSICAL, "200") == "Absorbs 200 physical damage  ·  Super Armor"
		and CharacterDB.shield_text(MAGIC, "350") == "Absorbs 350 magic damage  ·  no control / debuff from magic hits  ·  no magic damage over time",
		"SHIELD TEXT: what each shield does, for tooltips - the amount is written into the sentence")
	I18n.set_locale("zh_CN")
	var zh_phys := CharacterDB.shield_text(PHYSICAL, "200")
	var zh_magic := CharacterDB.shield_text(MAGIC, "350")
	var zh_phys_name := I18n.t(CharacterDB.SHIELD_NAMES[PHYSICAL])
	var zh_magic_name := I18n.t(CharacterDB.SHIELD_NAMES[MAGIC])
	var zh_broken := I18n.f("%s broken", [zh_magic_name])
	var zh_pair := I18n.f("%s %s", [zh_magic_name, "80"])
	I18n.set_locale("en")
	_check(zh_phys == "吸收 200 点物理伤害  ·  霸体" and zh_magic == "吸收 350 点魔法伤害  ·  魔法攻击的控制 / 减益无效  ·  魔法持续伤害无效"
		and zh_phys_name == "物理护盾" and zh_magic_name == "魔法护盾" and zh_broken == "魔法护盾破碎" and zh_pair == "魔法护盾 80",
		"SHIELD TEXT: the sentences and both names are translated, so are the 'broken' call and name + amount (Chinese here)")

	# ---- 默认盾值: 不写 = 100; 两个数分开写, 读的是各自那一个; 很小的正数也收; 写坏了换成 100 并报错
	var cd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	var combat: Dictionary = cd["combat"]
	var feed := func() -> void:
		CharacterDB._reset()
		CharacterDB._loaded = true
		CharacterDB._parse(cd)
	combat.erase("shield")
	feed.call()
	_check(CharacterDB.errors.is_empty() and is_equal_approx(CharacterDB.shield_amount(PHYSICAL), 100.0) and is_equal_approx(CharacterDB.shield_amount(MAGIC), 100.0),
		"SHIELD CONFIG: combat.shield not written = both shields default to an amount of 100")
	combat["shield"] = {"physical": 30, "magic": 700}
	feed.call()
	_check(CharacterDB.errors.is_empty() and is_equal_approx(CharacterDB.shield_amount(PHYSICAL), 30.0) and is_equal_approx(CharacterDB.shield_amount(MAGIC), 700.0)
		and CharacterDB.shield_text(PHYSICAL, I18n.num(CharacterDB.shield_amount(PHYSICAL))) == "Absorbs 30 physical damage  ·  Super Armor",
		"SHIELD CONFIG: the two numbers are read separately (30 for the physical shield, 700 for the magic one)")
	combat["shield"] = {"physical": 0.5, "magic": 100000}
	feed.call()
	_check(CharacterDB.errors.is_empty() and is_equal_approx(CharacterDB.shield_amount(PHYSICAL), 0.5) and is_equal_approx(CharacterDB.shield_amount(MAGIC), 100000.0),
		"SHIELD CONFIG: any number above 0 is allowed, a fraction too")
	combat["shield"] = {"physical": -5, "magic": 0, "bonus": 1}
	feed.call()
	_check(CharacterDB.errors.size() == 3 and _reports(CharacterDB.errors, "combat.shield.physical 要是一个 >= 0 的数: '-5'")
		and _reports(CharacterDB.errors, "combat.shield.magic 要 > 0(没写盾值的这种护盾一共能吸收多少伤害): '0'")
		and _reports(CharacterDB.errors, "combat.shield 里有不认识的字段 'bonus'") and is_equal_approx(CharacterDB.shield_amount(PHYSICAL), 100.0) and is_equal_approx(CharacterDB.shield_amount(MAGIC), 100.0),
		"SHIELD VALIDATION: a negative amount, a zero and an unknown key are each reported once; broken values fall back to 100  %s" % str(CharacterDB.errors))
	combat["shield"] = "x"
	feed.call()
	_check(CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "缺少 shield(应该是一个对象)") and is_equal_approx(CharacterDB.shield_amount(PHYSICAL), 100.0),
		"SHIELD VALIDATION: combat.shield has to be an object")
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	_check(CharacterDB.errors.is_empty() and is_equal_approx(CharacterDB.shield_amount(PHYSICAL), 100.0) and is_equal_approx(CharacterDB.shield_amount(MAGIC), 100.0),
		"SHIELD CONFIG: the real config loads again after the broken ones")

	# ---- 配置里写护盾: 种类(一个 / 数组, 去重、按写的顺序)用默认盾值; 对象带盾值(kind 也能是数组); 写错了的那一种不收并报出来。
	#      这里的盾值读法是测试自己给的(> 0 的数收下, 别的算写坏了): 真的三个表各用自己的那一条, 下面分开考
	var errs: Array = []
	var amount_of := func(v, _where: String) -> SkillDef.Scaled:
		if not (v is int or v is float) or float(v) <= 0.0:
			return null
		var s := SkillDef.Scaled.new()
		s.base = float(v)
		return s
	var count_of := CharacterDB.count_value.bind(_collect(errs))
	var parse := func(v) -> String:
		errs.clear()
		return "%s|%d" % [_shields_text(CharacterDB.parse_shields(v, "X 的 shield", _collect(errs), amount_of, count_of)), errs.size()]
	_check(parse.call("physical") == "0:100|0" and parse.call("magic") == "1:100|0" and parse.call(["magic", "physical"]) == "1:100/0:100|0"
		and parse.call(["magic", "magic"]) == "1:100|0" and parse.call([]) == "|0" and parse.call("nope") == "|1" and parse.call(7) == "|1"
		and parse.call(["magic", 7]) == "1:100|1" and parse.call("Physical") == "|1",
		"SHIELD KINDS: physical / magic, one or an array in the order written without doubles, each on the default amount; a misspelled, capitalized or numeric kind is reported and left out")
	parse.call(["magic", 7])
	_check(errs.size() == 1 and str(errs[0]) == "X 的 shield 只能是 physical / magic 里的一个(护盾的种类, 也可以写成数组): '7'", "SHIELD KINDS: the message names the place and what was written  [%s]" % str(errs))
	_check(parse.call({"kind": "physical", "amount": 200}) == "0:200|0" and parse.call({"kind": ["magic", "physical"], "amount": 300}) == "1:300/0:300|0"
		and parse.call({"kind": "magic"}) == "1:100|0" and parse.call({"kind": ["magic", "magic"], "amount": 50}) == "1:50|0" and parse.call({"kind": "magic", "amount": 0}) == "|0",
		"SHIELD OBJECT: kind + amount gives the amount (kind may be an array, doubles dropped); amount left out = the default; one the amount reader rejects is left out without another word")
	_check(parse.call({"amount": 300}) == "|1" and parse.call({"kind": "nope", "amount": 300}) == "|1" and parse.call({"kind": "magic", "bonus": 1}) == "1:100|1",
		"SHIELD OBJECT: an object without kind, with a misspelled kind, or with an unknown field is reported - once; an unknown field does not cost the shield")
	parse.call({"amount": 300})
	var no_kind := _first_err(errs)
	parse.call({"kind": "nope", "amount": 300})
	var bad_kind := _first_err(errs)
	parse.call({"kind": "magic", "bonus": 1})
	var bonus := _first_err(errs)
	_check(no_kind == "X 的 shield 要有 kind(护盾的种类)" and bad_kind == "X 的 shield 的 kind 只能是 physical / magic 里的一个(护盾的种类, 也可以写成数组): 'nope'"
		and bonus == "X 的 shield 里有不认识的字段 'bonus'(可以用的是 [kind, amount, hits, layers])",
		"SHIELD OBJECT: the messages name the field that is wrong  [%s / %s / %s]" % [no_kind, bad_kind, bonus])

	# ---- 技能表: 只有增益能带 shield; 带了就要有 time; 只带护盾的增益也行; 盾值按等级线性(每一级都要 > 0); 写坏了只报 shield 那一条
	var icon := "res://icon.svg"
	var hit := {"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}
	var buff := func(id: String, pos: Array, extra := {}) -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "type": "buff", "icon": icon, "pos": pos}
		for k in extra:
			raw[k] = extra[k]
		return raw
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}}, "skills": [
		{"id": "v_slash", "name": "V Slash", "type": "attack", "icon": icon, "pos": [0, 0], "hits": [hit]},
		buff.call("v_ward", [1, 0], {"max_rank": 3, "time": 10, "stats": {"atk": 5}, "shield": {"kind": "physical", "amount": [200, 40]}}),
		buff.call("v_only_shield", [2, 0], {"time": 8, "shield": "magic"}),
		buff.call("v_both", [3, 0], {"time": 6, "shield": {"kind": ["magic", "physical"], "amount": 300}}),
		buff.call("v_heal_shield", [4, 0], {"heal": 20, "shield": "physical"}),
		buff.call("v_bad_shield", [0, 1], {"time": 5, "stats": {"atk": 5}, "shield": "nope"}),
		buff.call("v_bad_only", [1, 1], {"time": 5, "shield": "nope"}),
		buff.call("v_num_shield", [2, 1], {"time": 5, "shield": 7}),
		buff.call("v_no_kind", [0, 2], {"time": 5, "shield": {"amount": 300}}),
		buff.call("v_bad_amount", [1, 2], {"time": 5, "shield": {"kind": "magic", "amount": 0}}),
		buff.call("v_drop_amount", [2, 2], {"max_rank": 5, "time": 5, "shield": {"kind": "magic", "amount": [100, -30]}}),
		{"id": "v_atk_shield", "name": "V Atk Shield", "type": "attack", "icon": icon, "pos": [3, 1], "hits": [hit], "shield": "physical"},
		{"id": "v_passive_shield", "name": "V Passive Shield", "type": "passive", "icon": icon, "pos": [4, 1], "stats": {"atk": 1}, "shield": "magic"},
	]})
	SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := SkillDB.errors
	var shield_what := " 的 shield 只能是 physical / magic 里的一个(护盾的种类, 也可以写成数组): '"
	_check(bad.size() == 8 and _reports(bad, "技能 'v_heal_shield' 的 time 在 1 级的值 要 > 0")
		and _reports(bad, "技能 'v_bad_shield'" + shield_what + "nope'") and _reports(bad, "技能 'v_bad_only'" + shield_what + "nope'") and _reports(bad, "技能 'v_num_shield'" + shield_what + "7'")
		and _reports(bad, "技能 'v_no_kind' 的 shield 要有 kind(护盾的种类)")
		and _reports(bad, "技能 'v_bad_amount' 的 shield 的 amount 在 1 级的值 要 > 0: '0'")
		and _reports(bad, "技能 'v_drop_amount' 的 shield 的 amount 在 5 级的值 要 > 0: '-20'")
		and str(bad).count("里有不认识的字段") == 1 and not _reports(bad, "至少要一样") and not _reports(bad, "v_slash'"),
		"SHIELD SKILL VALIDATION: a shield on a heal-only buff that has no time, a misspelled / numeric kind, an object without kind, an amount that is 0 at rank 1 or drops below 0 by the top rank, and a shield written on an attack skill are each reported once (8 in all; a passive may carry one since task 81); a broken shield alone is not also called an empty buff  %s" % str(bad))
	_check(_shields_text(SkillDB.skill("v_ward").shields) == "0:200" and is_equal_approx((SkillDB.skill("v_ward").shields[0] as CharacterDB.ShieldSpec).amount.at(3), 280.0)
		and is_equal_approx(SkillDB.skill("v_ward").buff_time.at(1), 10.0)
		and _shields_text(SkillDB.skill("v_only_shield").shields) == "1:100" and SkillDB.skill("v_only_shield").stats.is_empty() and not SkillDB.skill("v_only_shield").heals
		and is_equal_approx(SkillDB.skill("v_only_shield").buff_time.at(1), 8.0)
		and _shields_text(SkillDB.skill("v_both").shields) == "1:300/0:300" and _shields_text(SkillDB.skill("v_heal_shield").shields) == "0:100" and SkillDB.skill("v_heal_shield").heals
		and SkillDB.skill("v_bad_shield").shields.is_empty() and SkillDB.skill("v_bad_only").shields.is_empty() and SkillDB.skill("v_no_kind").shields.is_empty()
		and SkillDB.skill("v_bad_amount").shields.is_empty() and SkillDB.skill("v_drop_amount").shields.is_empty()
		and SkillDB.skill("v_atk_shield").shields.is_empty() and _shields_text(SkillDB.skill("v_passive_shield").shields) == "1:100",
		"SHIELD SKILL CONFIG: a buff's shield reaches the skill with its amount (one kind or both in the order written; a per-rank amount; the default when only the kind is written); broken ones carry none")
	var rows := _rows_of(SkillDB.value_lines(SkillDB.skill("v_both"), 1))
	_check(rows["Duration"] == "6 s" and rows["Magic Shield"] == "Absorbs 300 magic damage  ·  no control / debuff from magic hits  ·  no magic damage over time"
		and rows["Physical Shield"] == "Absorbs 300 physical damage  ·  Super Armor" and rows.size() == 3,
		"SHIELD SKILL TEXT: a buff's value lines carry one row per shield, named after the shield and saying how much it absorbs and what else it does")
	rows = _rows_of(SkillDB.value_lines(SkillDB.skill("v_ward"), 2))
	_check(rows["Physical Shield"] == "Absorbs 240  (280) physical damage  ·  Super Armor"
		and _rows_of(SkillDB.value_lines(SkillDB.skill("v_ward"), 3))["Physical Shield"] == "Absorbs 280 physical damage  ·  Super Armor",
		"SHIELD SKILL TEXT: the amount is a per-rank value - this rank's with the next one's in brackets, the top rank's alone")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.ids().has("war_cry") and SkillDB.skill("war_cry").shields.is_empty(), "SHIELD SKILL VALIDATION: the real skill table loads again after the broken one")

	# ---- 药水: effect.buff 里的 shield(跟着这一瓶的 time); 只带护盾的药水也行; 写坏了不收、报出来
	var potion := func(id: String, effect: Dictionary) -> Dictionary:
		return {"id": id, "name": id.capitalize(), "type": "consumable", "rarity": "common", "icon": "res://icon.svg", "effect": effect}
	ItemDB._reset()
	ItemDB._parse({
		"slots": [{"id": "weapon", "name": "Weapon"}],
		"rarities": [{"id": "common", "name": "Common", "color": "#ffffff"}],
		"tabs": [{"id": "equipment", "name": "Gear"}, {"id": "consumable", "name": "Potions"}, {"id": "material", "name": "Materials"}],
		"items": [
			potion.call("p_ward", {"buff": {"time": 60, "stats": {"atk": 5}, "shield": {"kind": "physical", "amount": 250}}}),
			potion.call("p_only_shield", {"buff": {"time": 30, "shield": "magic"}}),
			potion.call("p_both", {"buff": {"time": 30, "armor": true, "shield": {"kind": ["magic", "physical"], "amount": 80}}}),
			potion.call("p_bad", {"buff": {"time": 30, "stats": {"atk": 5}, "shield": "nope"}}),
			potion.call("p_bad_only", {"buff": {"time": 30, "shield": "nope"}}),
			potion.call("p_num", {"buff": {"time": 30, "shield": 3}}),
			potion.call("p_bad_amount", {"buff": {"time": 30, "shield": {"kind": "magic", "amount": 0}}}),
			potion.call("p_junk", {"buff": {"time": 30, "stats": {"atk": 1}, "shield": {"kind": "magic", "bonus": 1}}}),
		],
	})
	ItemDB._loaded = true
	var ibad := ItemDB.errors
	var potion_what := " 的 effect.buff 的 shield 只能是 physical / magic 里的一个(护盾的种类, 也可以写成数组): '"
	_check(ItemDB.ids().size() == 8 and ibad.size() == 5 and _reports(ibad, "道具 'p_bad'" + potion_what + "nope'") and _reports(ibad, "道具 'p_bad_only'" + potion_what + "nope'")
		and _reports(ibad, "道具 'p_num'" + potion_what + "3'")
		and _reports(ibad, "道具 'p_bad_amount' 的 effect.buff 的 shield 的 amount 要是一个大于 0 的数(盾值: 护盾一共能吸收多少伤害): '0'")
		and _reports(ibad, "道具 'p_junk' 的 effect.buff 的 shield 里有不认识的字段 'bonus'(可以用的是 [kind, amount, hits, layers])") and not _reports(ibad, "不然喝了什么也不发生"),
		"SHIELD POTION VALIDATION: a misspelled / numeric kind and a zero amount are reported once per potion, an unknown field once; a broken shield alone is not also called an empty buff (5 in all)")
	# 读一瓶药水的增益里的护盾: 取不到(效果没了 / 没存护盾)是空的一串, 断言干净地红
	var potion_shields := func(id: String) -> String:
		var item: ItemDef = ItemDB.item(id)
		var effect: Dictionary = item.effect if item != null else {}
		var drink: Dictionary = effect.get("buff", {})
		return _shields_text(drink.get("shield", []))
	var ward_buff: Dictionary = ItemDB.item("p_ward").effect.get("buff", {})
	_check(potion_shields.call("p_ward") == "0:250" and str(ward_buff.get("name", "")) == "P Ward" and is_equal_approx(float(ward_buff.get("time", 0.0)), 60.0)
		and ward_buff.get("stats", {}) == {"atk": 5.0} and not bool(ward_buff.get("armor", false))
		and potion_shields.call("p_only_shield") == "1:100" and potion_shields.call("p_both") == "1:80/0:80" and potion_shields.call("p_junk") == "1:100"
		and bool(ItemDB.item("p_both").effect.get("buff", {}).get("armor", false))
		and ItemDB.item("p_bad").effect == {} and ItemDB.item("p_bad_only").effect == {} and ItemDB.item("p_num").effect == {} and ItemDB.item("p_bad_amount").effect == {},
		"SHIELD POTION CONFIG: the shield is read into the buff next to the stats and the armor, with its amount (the default when only the kind is written); broken ones are left without their effect")
	_check(ItemDB.describe_effect(ItemDB.item("p_ward").effect) == "Physical Attack +5 · Physical Shield 250 for 60 s"
		and ItemDB.describe_effect(ItemDB.item("p_only_shield").effect) == "Magic Shield 100 for 30 s"
		and ItemDB.describe_effect(ItemDB.item("p_both").effect) == "Super Armor · Magic Shield 80 · Physical Shield 80 for 30 s",
		"SHIELD POTION TEXT: the tooltip's Use line names each shield with its amount among what the buff does")
	I18n.set_locale("zh_CN")
	var zh_potion := ItemDB.describe_effect(ItemDB.item("p_only_shield").effect)
	I18n.set_locale("en")
	_check(zh_potion == "魔法护盾 100, 持续 30 秒" and ItemDB.describe_effect(ItemDB.item("p_only_shield").effect) == "Magic Shield 100 for 30 s", "SHIELD POTION TEXT: translated (Chinese here)")
	ItemDB._reset()
	ItemDB.ensure_loaded()
	_check(ItemDB.errors.is_empty() and ItemDB.ids().size() == JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json")).items.size() and ItemDB.item("tonic_ironhide").effect == {"buff": {"name": "Ironhide Tonic", "time": 10.0, "stats": {"def": 15.0}, "armor": true}},
		"SHIELD POTION VALIDATION: the real item table loads again after the test one; a potion without a shield reads exactly as before")

	# ---- 怪物表: 条目里的 shield(一直带着的), 一个 / 数组 / 带盾值 / 写坏了
	var mon := func(id: String, extra := {}) -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "hp": 30, "cost": 20, "scene": "res://scenes/slime.tscn"}
		for k in extra:
			raw[k] = extra[k]
		return raw
	DropDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		mon.call("s_none"), mon.call("s_phys", {"shield": "physical"}), mon.call("s_mag", {"shield": "magic"}), mon.call("s_both", {"shield": ["magic", "physical"]}),
		mon.call("s_val", {"shield": {"kind": "physical", "amount": 400}}),
		mon.call("s_bad", {"shield": "nope"}), mon.call("s_num", {"shield": 1}), mon.call("s_twice", {"shield": ["magic", "magic"]}),
		mon.call("s_no_kind", {"shield": {"amount": 300}}), mon.call("s_bad_amount", {"shield": {"kind": "magic", "amount": -5}}),
		mon.call("s_zero_amount", {"shield": {"kind": "magic", "amount": 0}}),
	]})
	MonsterDB._loaded = true
	var mbad := MonsterDB.errors
	_check(MonsterDB.ids().size() == 11 and mbad.size() == 5 and _reports(mbad, "怪物 's_bad' 的 shield 只能是 physical / magic 里的一个(护盾的种类, 也可以写成数组): 'nope'")
		and _reports(mbad, "怪物 's_num' 的 shield 只能是 physical / magic 里的一个") and _reports(mbad, "怪物 's_no_kind' 的 shield 要有 kind(护盾的种类)")
		and _reports(mbad, "怪物 's_bad_amount' 的 shield 的 amount 要是一个大于 0 的数(盾值: 护盾一共能吸收多少伤害): '-5'")
		and _reports(mbad, "怪物 's_zero_amount' 的 shield 的 amount 要是一个大于 0 的数(盾值: 护盾一共能吸收多少伤害): '0'") and str(mbad).count("里有不认识的字段") == 0,
		"SHIELD MONSTER VALIDATION: a misspelled / numeric shield, an object without kind and a negative / zero amount on a monster are each reported once; shield is an allowed key on a monster  %s" % str(mbad))
	_check(_shields_text(MonsterDB.monster("s_none").shields) == "" and _shields_text(MonsterDB.monster("s_phys").shields) == "0:100" and _shields_text(MonsterDB.monster("s_mag").shields) == "1:100"
		and _shields_text(MonsterDB.monster("s_both").shields) == "1:100/0:100" and _shields_text(MonsterDB.monster("s_twice").shields) == "1:100"
		and _shields_text(MonsterDB.monster("s_val").shields) == "0:400" and _shields_text(MonsterDB.monster("s_bad").shields) == "" and _shields_text(MonsterDB.monster("s_num").shields) == ""
		and _shields_text(MonsterDB.monster("s_no_kind").shields) == "" and _shields_text(MonsterDB.monster("s_bad_amount").shields) == ""
		and _shields_text(MonsterDB.monster("s_zero_amount").shields) == "",
		"SHIELD MONSTER CONFIG: a monster's shield reaches it with its amount - one kind, both in the order written, a written amount, doubles dropped; broken ones carry none")
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and MonsterDB.monster("ogre_boss") != null and MonsterDB.monster("ogre_boss").shields.is_empty(), "SHIELD MONSTER VALIDATION: the real monster table loads again after the test one")

	# ---- 魔法护盾管的是哪几种持续伤害: 表里标了 magic 的那几种(按魔法攻击力算的), 出血不是
	_check(AilmentDB.ailment("poison").magic and AilmentDB.ailment("burn").magic and AilmentDB.ailment("shock").magic and not AilmentDB.ailment("bleed").magic,
		"MAGIC DAMAGE OVER TIME: Poison, Burn and Shock are the magic kinds in ailments.json; Bleed is not")

# ---------------------------------------------------------------- 护盾: 规则
## 人物和怪身上的两种护盾(任务 54: 盾值固定的吸收盾): 物理护盾(吸收物理伤害、霸体)/ 魔法护盾(吸收魔法伤害, 魔法那一下没有受击反应、它带的减益 / 控制类异常状态上不了,
## 魔法的持续伤害不掉血); 吸收 / 溢出 / 碎 / 把盾打碎的那一下整个算盾挡着的; 时间(取长的 / 到点自己没 / 一直有的)、盾值再挂取大的、陷阱、两种都在、怪物表里的跟着生命放大、
## 来源(增益技能 / 增益药水, 药水补盾)、死了不丢
func _test_shields_rules() -> void:
	var PHYSICAL: int = CharacterDB.Shield.PHYSICAL
	var MAGIC: int = CharacterDB.Shield.MAGIC
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	_pacify(main)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var dummy := _spawn_monster(main, "slime", Vector2(700.0, lane))
	dummy.max_hp = 5000
	dummy.hp = 5000
	var phys := AttackDef.make({"damage": 20, "hitstop": 0.05, "stun": 0.3, "knockback": 200.0})
	var magic := AttackDef.make({"damage": 20, "magic": true, "hitstop": 0.05, "stun": 0.3, "knockback": 200.0})
	var big := AttackDef.make({"damage": 1000})
	var p_full := _damage(dummy, player, phys)
	var m_full := _damage(dummy, player, magic)
	var pool := 10 * (p_full + m_full)   # 一份够挨好几下的盾值
	var taken := [0]
	player.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: taken[0] += 1)
	var absorbed: Array = []
	var broken: Array = []
	battle.shield_absorbed.connect(func(e: Entity, kind: int, amount: int) -> void: absorbed.append([e, kind, amount]))
	battle.shield_broken.connect(func(e: Entity, kind: int) -> void: broken.append([e, kind]))
	_check(not player.has_shield(PHYSICAL) and not player.has_shield(MAGIC) and player.shields.is_empty() and not player.has_super_armor() and player.shield_against(false) == -1
		and player.shield_against(true) == -1 and p_full >= 4 and m_full >= 4,
		"SHIELD: setup - without a shield a physical and a magic hit of 20 cost what they always did (%d / %d)" % [p_full, m_full])

	# ---- 物理护盾: 物理伤害先从盾值里扣(全吸收 = 不掉血, 还是算打中了), 霸体(挨魔法的那一下也不硬直, 魔法伤害不吸收);
	#      控制类的异常状态上不了, 持续伤害照上、不扣盾值
	var hp0 := player.hp
	player.gain_shield(PHYSICAL, 10.0, pool)
	var lost := player.take_hit(dummy, Hitbox.new(dummy, phys))
	_check(lost == 0 and player.hp == hp0 and _damage(dummy, player, phys) == p_full and player.has_shield(PHYSICAL) and not player.has_shield(MAGIC) and player.has_super_armor()
		and int(_shield_stat(player, PHYSICAL, "amount")) == pool - p_full and is_equal_approx(_shield_stat(player, PHYSICAL, "left"), 10.0)
		and absorbed == [[player, PHYSICAL, p_full]] and broken.is_empty()
		and player.state == Entity.State.IDLE and player.knockback == Vector2.ZERO and player.hurt_timer == 0.0 and player.hitstop == 0.0 and taken[0] == 1
		and player._flash == 1.0 and player._flash_mat.get_shader_parameter("flash_color") == Entity.ARMOR_COLOR,
		"PHYSICAL SHIELD: a physical hit is taken out of the shield's amount - no HP lost, still a hit (hit_taken, the armor flash, shield_absorbed) and nothing else happens - no flinch, no knockback, no hitstop")
	lost = player.take_hit(dummy, Hitbox.new(dummy, magic))
	_check(lost == m_full and player.hp == hp0 - m_full and int(_shield_stat(player, PHYSICAL, "amount")) == pool - p_full and player.state == Entity.State.IDLE
		and player.knockback == Vector2.ZERO and player.hurt_timer == 0.0 and player.hitstop == 0.0 and taken[0] == 2 and absorbed.size() == 1,
		"PHYSICAL SHIELD: a magic hit costs what it always did (the physical shield absorbs no magic damage) - and does not make the player flinch either (super armor)")
	var stun := {"kind": "stun", "chance": 100.0, "time": 2.0}
	var burn := {"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 20.0}
	var bleed := {"kind": "bleed", "chance": 100.0, "time": 3.0, "damage": 20.0}
	_check(not player.can_take_ailment(AilmentDB.ailment("stun")) and not player.try_ailment(stun, dummy) and not player.try_ailment(stun, dummy, true) and player.ailments.is_empty()
		and player.apply_ailment(burn, dummy) and player.ailments.has("burn"),
		"PHYSICAL SHIELD: super armor - a control ailment cannot land, be its hit physical or magic (warded); damage over time goes on all the same")
	player.apply_ailment(bleed, dummy)
	var bleed_tick := int(_layer(player, "bleed").get("per_tick", -1.0))
	var burn_tick := int(_layer(player, "burn").get("per_tick", -1.0))
	hp0 = player.hp
	player._tick_ailments(0.5)
	_check(bleed_tick > 0 and burn_tick > 0 and player.hp == hp0 - bleed_tick - burn_tick and int(_shield_stat(player, PHYSICAL, "amount")) == pool - p_full,
		"PHYSICAL SHIELD: Bleed and Burn both take their ticks - a shield does not touch damage over time, and the ticks take nothing out of the shield")
	player.ailments.clear()
	player._on_ailments_changed()

	# ---- 身上的状态里列出来(时间 + 盾值)
	var listed := player.statuses()
	_check(listed.size() == 1 and str(_status_at(listed, 0, "name", "")) == "Physical Shield" and _status_at(listed, 0, "color", Color.BLACK) == CharacterDB.SHIELD_COLORS[PHYSICAL]
		and is_equal_approx(float(_status_at(listed, 0, "left")), 10.0) and is_equal_approx(float(_status_at(listed, 0, "total")), 10.0) and not bool(_status_at(listed, 0, "control"))
		and int(_status_at(listed, 0, "amount")) == pool - p_full and int(_status_at(listed, 0, "amount_total")) == pool,
		"SHIELD STATUS: statuses() lists a shield with its name, color, time and the amount left out of the total")

	# ---- 碎: 盾值扣完护盾当场没(霸体跟着没), 溢出去的伤害才掉血; 把盾打碎的那一下整个算盾挡着的(没有受击反应); 下一下才是普通的一下
	var half := int(float(p_full) * 0.5)
	player.shields.clear()
	player.gain_shield(PHYSICAL, 10.0, half)
	hp0 = player.hp
	absorbed.clear()
	broken.clear()
	lost = player.take_hit(dummy, Hitbox.new(dummy, phys))
	_check(half >= 1 and lost == p_full - half and lost > 0 and player.hp == hp0 - lost and not player.has_shield(PHYSICAL) and player.shields.is_empty() and not player.has_super_armor()
		and absorbed == [[player, PHYSICAL, half]] and broken == [[player, PHYSICAL]]
		and player.state == Entity.State.IDLE and player.knockback == Vector2.ZERO and player.hurt_timer == 0.0 and player.hitstop == 0.0 and taken[0] == 3,
		"SHIELD BREAK: a hit bigger than what is left on the shield uses the shield up and only the rest costs HP - the shield is gone on the spot, with the super armor (shield_broken once); the hit that broke it still gives no flinch")
	_check(player.statuses().is_empty() and broken.size() == 1, "SHIELD BREAK: nothing left in statuses()")
	lost = player.take_hit(dummy, Hitbox.new(dummy, phys))
	_check(lost == p_full and player.state == Entity.State.HURT and player.hurt_timer > 0.0 and player.knockback.length() > 0.0 and player.hitstop > 0.0
		and absorbed.size() == 1 and broken.size() == 1,
		"SHIELD BREAK: the next hit is an ordinary one - full damage and a flinch, nothing more is absorbed")
	player.hitstop = 0.0
	player._enter_state(Entity.State.IDLE)
	player.knockback = Vector2.ZERO
	player.hurt_timer = 0.0
	hp0 = player.hp
	player.gain_shield(PHYSICAL, 5.0, p_full)
	broken.clear()
	lost = player.take_hit(dummy, Hitbox.new(dummy, phys))
	_check(lost == 0 and player.hp == hp0 and not player.has_shield(PHYSICAL) and broken == [[player, PHYSICAL]],
		"SHIELD BREAK: a shield whose amount is exactly the hit's damage takes the whole hit and breaks")
	# 盾值取整之后是 0 的挂不上; 盾值不写用配置里的默认值
	player.gain_shield(PHYSICAL, 5.0, 0)
	player.gain_shield(MAGIC, 5.0, 0.4)
	_check(player.shields.is_empty(), "SHIELD: a shield whose amount rounds to 0 cannot be put up")
	player.gain_shield(MAGIC, 5.0)
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 100 and int(_shield_stat(player, MAGIC, "amount_total")) == 100,
		"SHIELD: an amount left out means the default from the config (100)")
	player.shields.clear()
	player.gain_shield(PHYSICAL, 5.0, 60.6)
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 61 and int(_shield_stat(player, PHYSICAL, "amount_total")) == 61,
		"SHIELD: an amount with a fraction is rounded to the nearest whole point")
	player.shields.clear()
	# 伤害是 0 的一下: 不吸收、不发信号
	player.gain_shield(PHYSICAL, 5.0, 50)
	hp0 = player.hp
	absorbed.clear()
	lost = player.take_hit(dummy, Hitbox.new(dummy, AttackDef.make({"damage": 0})))
	_check(lost == 0 and player.hp == hp0 and int(_shield_stat(player, PHYSICAL, "amount")) == 50 and absorbed.is_empty() and player.has_shield(PHYSICAL),
		"SHIELD: a hit that does no damage takes nothing out of a shield and reports nothing")
	player.shields.clear()

	# ---- 时间: 再挂短的没变化、长的续上; 到点自己没; 盾值再挂取大的(被吃掉一部分之后再挂 = 补回满的)
	player.gain_shield(PHYSICAL, 10.0, 50)
	player._tick_shields(4.0)
	player.gain_shield(PHYSICAL, 3.0, 50)
	listed = player.statuses()
	_check(is_equal_approx(_shield_stat(player, PHYSICAL, "left"), 6.0) and is_equal_approx(_shield_stat(player, PHYSICAL, "total"), 10.0)
		and listed.size() == 1 and is_equal_approx(float(_status_at(listed, 0, "left")), 6.0) and is_equal_approx(float(_status_at(listed, 0, "total")), 10.0),
		"SHIELD TIME: the same shield put up again for a shorter time changes nothing (statuses() shows the time left and the total)")
	player.gain_shield(PHYSICAL, 12.0, 20)
	_check(is_equal_approx(_shield_stat(player, PHYSICAL, "left"), 12.0) and is_equal_approx(_shield_stat(player, PHYSICAL, "total"), 12.0)
		and int(_shield_stat(player, PHYSICAL, "amount")) == 50 and int(_shield_stat(player, PHYSICAL, "amount_total")) == 50,
		"SHIELD TIME: ...for a longer one the time is stretched to it - while a smaller amount leaves both amounts alone")
	player.take_hit(dummy, Hitbox.new(dummy, phys))
	_check(int(_shield_stat(player, PHYSICAL, "amount")) == 50 - p_full, "SHIELD AMOUNT: a hit eats into the amount")
	player.gain_shield(PHYSICAL, 12.0, 50)
	_check(int(_shield_stat(player, PHYSICAL, "amount")) == 50 and int(_shield_stat(player, PHYSICAL, "amount_total")) == 50 and is_equal_approx(_shield_stat(player, PHYSICAL, "left"), 12.0),
		"SHIELD AMOUNT: putting the same shield up again fills the amount back to what it gives")
	player._tick_shields(11.7)
	_check(player.has_shield(PHYSICAL) and _shield_stat(player, PHYSICAL, "left") > 0.0 and _shield_stat(player, PHYSICAL, "left") <= 0.5, "SHIELD TIME: the clock runs while the shield is up")
	await _step(30)   # 每个物理帧走一点(顿帧里也走): 这 30 帧是 0.5 秒, 走完过了
	_check(not player.has_shield(PHYSICAL) and player.shields.is_empty() and not player.has_super_armor() and player.statuses().is_empty(),
		"SHIELD TIME: the clock ticks every physics frame - when the time is up the shield is gone by itself, and the super armor with it")
	player.gain_shield(MAGIC, 0.0)
	_check(player.has_shield(MAGIC), "SHIELD TIME: a shield put up for 0 seconds is up until the clock next ticks")
	player._tick_shields(1.0 / 60.0)
	_check(not player.has_shield(MAGIC) and player.shields.is_empty(), "SHIELD TIME: ...and the first tick takes it away - it does not turn into one for good")

	# ---- 魔法护盾: 魔法伤害先从盾值里扣, 魔法那一下没有受击反应(人物并没有霸体); 物理那一下的伤害和反应都照常, 不扣魔法护盾的盾值
	player.hp = player.max_hp
	player.gain_shield(MAGIC, 10.0, pool)
	hp0 = player.hp
	lost = player.take_hit(dummy, Hitbox.new(dummy, magic))
	_check(lost == 0 and player.hp == hp0 and player.has_shield(MAGIC) and not player.has_super_armor() and int(_shield_stat(player, MAGIC, "amount")) == pool - m_full
		and player.state == Entity.State.IDLE and player.knockback == Vector2.ZERO and player.hurt_timer == 0.0 and player.hitstop == 0.0
		and player._flash == 1.0 and player._flash_mat.get_shader_parameter("flash_color") == Entity.ARMOR_COLOR,
		"MAGIC SHIELD: a magic hit is taken out of the shield's amount - no HP lost, still counts as a hit and flashes like armor, but nothing else happens - although the player is not in super armor")
	lost = player.take_hit(dummy, Hitbox.new(dummy, phys))
	_check(lost == p_full and int(_shield_stat(player, MAGIC, "amount")) == pool - m_full and player.state == Entity.State.HURT and player.hurt_timer > 0.0
		and player.knockback.length() > 0.0 and player.hitstop > 0.0,
		"MAGIC SHIELD: a physical hit is not touched - full damage, flinch, knockback and hitstop as usual, and nothing comes off the magic shield")
	player.hitstop = 0.0
	player._enter_state(Entity.State.IDLE)
	player.knockback = Vector2.ZERO
	player.hurt_timer = 0.0
	player.hp = player.max_hp
	player.take_hit(dummy, Hitbox.new(dummy, AttackDef.make({"damage": 20, "magic": true, "launch": 400.0, "down": 1.0, "stun": 0.3})))
	_check(not player.is_airborne() and player.vz == 0.0 and player.state == Entity.State.IDLE and player._pending_down == 0.0 and player.height == 0.0,
		"MAGIC SHIELD: a magic hit cannot launch the player, so there is no knockdown either")
	player.take_hit(dummy, Hitbox.new(dummy, AttackDef.make({"damage": 20, "launch": 400.0, "stun": 0.3})))
	_check(player.is_airborne() and player.state == Entity.State.HURT, "MAGIC SHIELD: a physical hit launches as usual")
	player.reset(player.global_position)
	_check(not player.is_airborne() and player.state == Entity.State.IDLE and player.has_shield(MAGIC) and is_equal_approx(_shield_stat(player, MAGIC, "left"), 10.0)
		and int(_shield_stat(player, MAGIC, "amount")) == pool - 2 * m_full,
		"SHIELD: coming back to one's feet (reset) does not drop a shield - buffs survive it, the shield goes with them, amount and all")

	# ---- 走 BattleSpace 结算: 被魔法护盾挡着的魔法那一下带的减益 / 控制类异常状态上不了, 物理那一下带的照常; 出手的人的顿帧照旧
	var debuffed: Array = []
	var ailed: Array = []
	battle.debuff_applied.connect(func(target: Entity, _d: Dictionary, _s: Entity) -> void: debuffed.append(target))
	battle.ailment_applied.connect(func(target: Entity, kind: String, _s: Entity) -> void: ailed.append([target, kind]))
	dummy.facing = -1
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	await _step(1)
	player.shields.clear()
	player.gain_shield(MAGIC, 10.0, pool)
	hp0 = player.hp
	dummy.hitstop = 0.0
	battle._resolve([Hitbox.new(dummy, _tagged_hit(true))], player.arena, true)
	_check(player.hp == hp0 and debuffed.is_empty() and ailed.is_empty() and player.debuffs.is_empty() and player.ailments.is_empty()
		and player.state == Entity.State.IDLE and player.hitstop == 0.0 and is_equal_approx(dummy.hitstop, 0.06),
		"MAGIC SHIELD: a magic hit's debuff and its control ailment do not land (nothing rolled, no signals); the player does not flinch - while the attacker still gets its hitstop")
	battle._resolve([Hitbox.new(dummy, _tagged_hit(false))], player.arena, true)
	_check(player.hp == hp0 - p_full and debuffed == [player] and ailed == [[player, "stun"]] and player.debuffs.has("Hexed") and player.is_stunned()
		and player.hitstop > 0.0,
		"MAGIC SHIELD: a physical hit's debuff and control ailment land as usual (it flinches too)")
	player.hitstop = 0.0
	player.debuffs.clear()
	player.ailments.clear()
	player._on_ailments_changed()
	player._refresh_stats()
	player.reset(player.global_position)
	player.hp = player.max_hp

	# ---- 把魔法护盾打碎的那一下整个算盾挡着的: 溢出去的伤害掉血、盾碎了, 但没有受击反应, 它带的减益 / 控制也上不了; 下一下才是普通的一下
	player.shields.clear()
	player.gain_shield(MAGIC, 10.0, 3)   # 只剩 3 点盾值
	hp0 = player.hp
	debuffed.clear()
	ailed.clear()
	broken.clear()
	dummy.hitstop = 0.0
	battle._resolve([Hitbox.new(dummy, _tagged_hit(true))], player.arena, true)
	_check(player.hp == hp0 - (m_full - 3) and not player.has_shield(MAGIC) and broken == [[player, MAGIC]] and debuffed.is_empty() and ailed.is_empty()
		and player.debuffs.is_empty() and not player.is_stunned() and player.state == Entity.State.IDLE and player.hitstop == 0.0,
		"MAGIC SHIELD: the hit that breaks the shield is still warded - only the damage over the last 3 points costs HP, there is no flinch and its debuff / control ailment do not land")
	battle._resolve([Hitbox.new(dummy, _tagged_hit(true))], player.arena, true)
	_check(player.hp == hp0 - (m_full - 3) - m_full and debuffed == [player] and ailed == [[player, "stun"]] and player.debuffs.has("Hexed") and player.is_stunned(),
		"MAGIC SHIELD: the next magic hit, with the shield gone, lands its debuff and its stun")
	player.hitstop = 0.0
	player.debuffs.clear()
	player.ailments.clear()
	player._on_ailments_changed()
	player._refresh_stats()
	player.reset(player.global_position)
	player.shields.clear()
	player.gain_shield(PHYSICAL, 10.0, 2)
	hp0 = player.hp
	debuffed.clear()
	ailed.clear()
	broken.clear()
	battle._resolve([Hitbox.new(dummy, _tagged_hit(false))], player.arena, true)
	_check(player.hp == hp0 - (p_full - 2) and not player.has_shield(PHYSICAL) and broken == [[player, PHYSICAL]] and debuffed == [player] and ailed.is_empty()
		and player.debuffs.has("Hexed") and not player.is_stunned() and player.state == Entity.State.IDLE and player.hitstop == 0.0,
		"PHYSICAL SHIELD: the hit that breaks a physical shield is still super armor - its debuff lands (a physical shield never stopped those), its stun does not, no flinch")
	player.debuffs.clear()
	player._refresh_stats()

	# ---- 魔法的持续伤害不掉血(灼烧), 出血照常; 都不扣盾值; 护盾没了接着跳; 中途拿到护盾也立刻管用
	var ticks: Array = []
	battle.ailment_ticked.connect(func(target: Entity, kind: String, _s: Entity, dmg: int) -> void: ticks.append([target, kind, dmg]))
	player.hp = player.max_hp
	player.gain_shield(MAGIC, 10.0, 500)
	player.apply_ailment(burn, dummy)
	player.apply_ailment(bleed, dummy)
	bleed_tick = int(_layer(player, "bleed").get("per_tick", -1.0))
	burn_tick = int(_layer(player, "burn").get("per_tick", -1.0))
	_check(player.ailments.size() == 2 and bleed_tick > 0 and burn_tick > 0, "MAGIC SHIELD: Burn and Bleed go on a magic-shielded player all the same")
	player.ailments.clear()
	player._on_ailments_changed()
	_check(player.try_ailment(burn, dummy, true) and player.ailments.has("burn") and not player.try_ailment(stun, dummy, true) and player.ailments.size() == 1,
		"MAGIC SHIELD: a Burn carried by a magic hit is rolled and goes on like any other (it just cannot tick); the Stun of a magic hit is not even rolled")
	player.ailments.clear()
	player._on_ailments_changed()
	player.apply_ailment(burn, dummy)
	player.apply_ailment(bleed, dummy)
	hp0 = player.hp
	player._tick_ailments(0.5)
	_check(player.hp == hp0 - bleed_tick and ticks == [[player, "bleed", bleed_tick]] and player.ailments.size() == 2 and int(_shield_stat(player, MAGIC, "amount")) == 500,
		"MAGIC SHIELD: half a second in, Bleed takes its tick - Burn's does nothing: no HP lost, no ailment_ticked, nothing off the shield; the Burn itself stays on")
	player.shields.erase(MAGIC)
	hp0 = player.hp
	player._tick_ailments(0.5)
	_check(player.hp == hp0 - bleed_tick - burn_tick and ticks.size() == 3 and ticks[1] == [player, "burn", burn_tick] and ticks[2] == [player, "bleed", bleed_tick],
		"MAGIC SHIELD: the shield gone, the Burn that is still on ticks again")
	player.gain_shield(MAGIC, 10.0)
	hp0 = player.hp
	player._tick_ailments(0.5)
	_check(player.hp == hp0 - bleed_tick and ticks.size() == 4, "MAGIC SHIELD: a shield picked up halfway stops the Burn's ticks at once")
	player.ailments.clear()
	player._on_ailments_changed()
	player.shields.clear()
	ticks.clear()

	# ---- 怪物那一侧是同一个算法
	var d_mfull := _damage(player, dummy, magic)
	var d_pfull := _damage(player, dummy, phys)
	dummy.gain_shield(MAGIC, 5.0, 10 * d_mfull)
	var d_hp := dummy.hp
	absorbed.clear()
	broken.clear()
	var d_lost := dummy.take_hit(player, Hitbox.new(player, magic))
	_check(d_lost == 0 and dummy.hp == d_hp and int(_shield_stat(dummy, MAGIC, "amount")) == 10 * d_mfull - d_mfull and dummy.state == Entity.State.IDLE
		and dummy.knockback == Vector2.ZERO and not dummy.has_super_armor() and absorbed == [[dummy, MAGIC, d_mfull]] and broken.is_empty(),
		"MAGIC SHIELD (monster): a magic hit is taken out of a monster's shield - no HP lost, no flinch or knockback (the shield's signals go out for monsters too)")
	debuffed.clear()
	ailed.clear()
	player.facing = 1
	player.global_position = _at(main, Vector2(400.0, lane))
	await _step(1)
	battle._resolve([Hitbox.new(player, _tagged_hit(true))], dummy.arena, true)
	_check(debuffed.is_empty() and ailed.is_empty() and dummy.debuffs.is_empty() and dummy.ailments.is_empty(), "MAGIC SHIELD (monster): the debuff and the control ailment of the player's magic hit do not land on it")
	battle._resolve([Hitbox.new(player, _tagged_hit(false))], dummy.arena, true)
	_check(debuffed == [dummy] and ailed == [[dummy, "stun"]] and dummy.debuffs.has("Hexed") and dummy.is_stunned(), "MAGIC SHIELD (monster): those of a physical hit do")
	dummy.debuffs.clear()
	dummy.ailments.clear()
	dummy._on_ailments_changed()
	dummy.hitstop = 0.0
	dummy._enter_state(Entity.State.IDLE)
	player.hitstop = 0.0
	var dot: Array = []
	battle.ailment_ticked.connect(func(target: Entity, _k: String, _s: Entity, dmg: int) -> void: dot.append([target, dmg]))
	dummy.apply_ailment(burn, player)
	var dtick := int(_layer(dummy, "burn").get("per_tick", -1.0))
	d_hp = dummy.hp
	dummy._tick_ailments(0.5)
	_check(dtick > 0 and dummy.hp == d_hp and dot.is_empty() and dummy.ailments.has("burn") and int(_shield_stat(dummy, MAGIC, "amount")) == 10 * d_mfull - 2 * d_mfull,
		"MAGIC SHIELD (monster): a magic damage-over-time tick does nothing to it - no HP, nothing off the shield")
	dummy.shields.clear()
	dummy._tick_ailments(0.5)
	_check(dummy.hp == d_hp - dtick and dot == [[dummy, dtick]], "MAGIC SHIELD (monster): ...and takes its tick once the shield is gone")
	dummy.ailments.clear()
	dummy._on_ailments_changed()
	dummy.gain_shield(PHYSICAL, 5.0, 10 * d_pfull)
	d_hp = dummy.hp
	absorbed.clear()
	broken.clear()
	d_lost = dummy.take_hit(player, Hitbox.new(player, phys))
	_check(d_lost == 0 and dummy.hp == d_hp and dummy.has_super_armor() and dummy.state == Entity.State.IDLE and dummy.knockback == Vector2.ZERO
		and dummy._flash_mat.get_shader_parameter("flash_color") == Entity.ARMOR_COLOR and not dummy.try_ailment(stun, player, true) and dummy.ailments.is_empty()
		and absorbed == [[dummy, PHYSICAL, d_pfull]] and broken.is_empty(),
		"PHYSICAL SHIELD (monster): a physical hit is taken out of the shield and gives no flinch; the monster is in super armor (no control ailment from a magic hit either)")
	d_lost = dummy.take_hit(player, Hitbox.new(player, magic))
	_check(d_lost == d_mfull and int(_shield_stat(dummy, PHYSICAL, "amount")) == 10 * d_pfull - d_pfull and d_mfull != d_pfull,
		"PHYSICAL SHIELD (monster): magic damage is not absorbed - it costs what it always did and takes nothing off the physical shield (%d / %d)" % [d_pfull, d_mfull])
	d_lost = dummy.take_hit(player, Hitbox.new(player, big))
	_check(d_lost == _damage(player, dummy, big) - (10 * d_pfull - d_pfull) and not dummy.has_shield(PHYSICAL) and broken == [[dummy, PHYSICAL]]
		and not dummy.has_super_armor(),
		"SHIELD BREAK (monster): the hit that uses the shield up costs only the rest, and the monster's super armor is gone with the shield")
	# 走结算的那条路: 全被吸收的一下 hit_landed 带的 damage 是 0
	var landed: Array = []
	battle.hit_landed.connect(func(a: Entity, t: Entity, _h: Hitbox, dmg: int) -> void: landed.append([a, t, dmg]))
	dummy.gain_shield(PHYSICAL, 5.0, 10 * d_pfull)
	player.hitstop = 0.0
	battle._resolve([Hitbox.new(player, _tagged_hit(false))], dummy.arena, true)
	_check(landed == [[player, dummy, 0]] and dummy.has_shield(PHYSICAL) and int(_shield_stat(dummy, PHYSICAL, "amount")) == 10 * d_pfull - d_pfull and not dummy.is_stunned(),
		"SHIELD (monster): through BattleSpace a fully absorbed hit still lands - hit_landed carries a damage of 0 - and its stun does not go on a shielded monster")
	player.hitstop = 0.0
	dummy.debuffs.clear()
	dummy.hitstop = 0.0
	dummy._enter_state(Entity.State.IDLE)
	dummy.shields.clear()

	# ---- 两种都在身上: 物理那一下只扣物理护盾的盾值、魔法那一下只扣魔法护盾的
	player.shields.clear()
	player.gain_shield(PHYSICAL, 10.0, pool)
	player.gain_shield(MAGIC, 10.0, pool)
	hp0 = player.hp
	player.take_hit(dummy, Hitbox.new(dummy, phys))
	player.take_hit(dummy, Hitbox.new(dummy, magic))
	_check(player.hp == hp0 and int(_shield_stat(player, PHYSICAL, "amount")) == pool - p_full and int(_shield_stat(player, MAGIC, "amount")) == pool - m_full
		and player.shield_against(false) == PHYSICAL and player.shield_against(true) == MAGIC and player.shields.size() == 2 and player.has_super_armor(),
		"BOTH SHIELDS: each kind of damage comes off the shield that matches it - not off both")
	player.shields.clear()
	_check(player.shield_against(false) == -1 and player.shield_against(true) == -1, "BOTH SHIELDS: neither on = nothing is absorbed")

	# ---- 怪物表里的一直带着的护盾(Monster.apply_def): 没有时间, 走多久都还在; 盾值是表里写的; 进地牢跟着生命放大; 再挂定时的也不改掉它; 状态里的时间是负数
	var md := MonsterDef.new()
	md.hp = 5000
	md.shields.assign([_ward(PHYSICAL, 300.0), _ward(MAGIC, 150.0)])
	dummy.apply_def(md)
	_check(dummy.has_shield(PHYSICAL) and dummy.has_shield(MAGIC) and _shield_stat(dummy, PHYSICAL, "left") < 0.0 and _shield_stat(dummy, PHYSICAL, "total") < 0.0
		and int(_shield_stat(dummy, PHYSICAL, "amount")) == 300 and int(_shield_stat(dummy, PHYSICAL, "amount_total")) == 300
		and int(_shield_stat(dummy, MAGIC, "amount")) == 150 and int(_shield_stat(dummy, MAGIC, "amount_total")) == 150,
		"SHIELD FROM THE TABLE: a monster whose entry carries shields gets them for good when its entry is applied, each with its written amount")
	dummy._tick_shields(100000.0)
	dummy.gain_shield(MAGIC, 5.0, 10)
	_check(dummy.has_shield(PHYSICAL) and dummy.has_shield(MAGIC) and _shield_stat(dummy, MAGIC, "left") < 0.0 and _shield_stat(dummy, MAGIC, "total") < 0.0
		and int(_shield_stat(dummy, MAGIC, "amount")) == 150,
		"SHIELD FROM THE TABLE: it never runs out, and a timed shield put up later does not turn it into a timed one (nor cut its amount down)")
	dummy.scale_shields(2.0)
	_check(int(_shield_stat(dummy, PHYSICAL, "amount")) == 600 and int(_shield_stat(dummy, PHYSICAL, "amount_total")) == 600 and int(_shield_stat(dummy, MAGIC, "amount")) == 300
		and int(_shield_stat(dummy, MAGIC, "amount_total")) == 300,
		"SHIELD FROM THE TABLE: scaling a monster's shields multiplies both amounts (the dungeon's level / difficulty, like its HP)")
	dummy.scale_shields(0.0001)   # 600 / 300 乘它都不到 0.5: 不保底的话四舍五入是 0
	_check(int(_shield_stat(dummy, PHYSICAL, "amount")) == 1 and int(_shield_stat(dummy, MAGIC, "amount")) == 1
		and int(_shield_stat(dummy, PHYSICAL, "amount_total")) == 1 and int(_shield_stat(dummy, MAGIC, "amount_total")) == 1, "SHIELD FROM THE TABLE: ...but never below 1")
	dummy.scale_shields(300.0)
	var dlisted := dummy.statuses()
	_check(dlisted.size() == 2 and str(_status_at(dlisted, 0, "name", "")) == "Physical Shield" and str(_status_at(dlisted, 1, "name", "")) == "Magic Shield" and float(_status_at(dlisted, 0, "left")) < 0.0
		and _status_at(dlisted, 0, "color", Color.BLACK) == CharacterDB.SHIELD_COLORS[PHYSICAL] and _status_at(dlisted, 1, "color", Color.BLACK) == CharacterDB.SHIELD_COLORS[MAGIC] and not bool(_status_at(dlisted, 0, "control"))
		and int(_status_at(dlisted, 0, "amount")) == 300 and int(_status_at(dlisted, 1, "amount_total")) == 300,
		"SHIELD FROM THE TABLE: statuses() lists both with a negative time (= no time limit) and their amounts")
	dummy.apply_debuff({"name": "Test Chill", "time": 30.0, "stats": {"move_speed": -30.0}}, player)
	dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 10.0, "damage": 10.0}, player)
	dummy.gain_ailment_immunity(5.0)
	dlisted = dummy.statuses()
	_check(dlisted.size() == 5 and str(_status_at(dlisted, 0, "name", "")) == "Burn" and str(_status_at(dlisted, 1, "name", "")) == Entity.IMMUNITY_NAME and str(_status_at(dlisted, 2, "name", "")) == "Physical Shield"
		and str(_status_at(dlisted, 3, "name", "")) == "Magic Shield" and str(_status_at(dlisted, 4, "name", "")) == "Test Chill",
		"SHIELD STATUS: in statuses() the shields come after the ailments and the immunity, before the debuffs")
	dummy.debuffs.clear()
	dummy.ailments.clear()
	dummy.ailment_immunity = 0.0
	dummy._on_ailments_changed()
	# 一直有的护盾也会被打碎, 碎了不会自己回来
	dummy.shields.clear()
	dummy.gain_shield(MAGIC, Entity.SHIELD_FOREVER, 3)
	broken.clear()
	dummy.take_hit(player, Hitbox.new(player, AttackDef.make({"damage": 1000, "magic": true})))
	dummy._tick_shields(1.0)
	_check(not dummy.has_shield(MAGIC) and broken == [[dummy, MAGIC]] and dummy.statuses().is_empty(),
		"SHIELD FROM THE TABLE: a shield for good still breaks when its amount is used up, and does not come back")
	# 套上另一份没有护盾的怪物表: 原来的护盾跟着换掉
	dummy.gain_shield(PHYSICAL, 5.0)
	var plain := MonsterDef.new()
	plain.hp = 5000
	dummy.apply_def(plain)
	_check(dummy.shields.is_empty(), "SHIELD FROM THE TABLE: applying an entry without shields leaves the monster without any")
	# 一直有的和定时的同在一个身上: 定时的到点自己没, 一直有的不受牵连(到点的清理只清到点的那一种)
	dummy.shields.clear()
	dummy.gain_shield(PHYSICAL, -1.0)
	dummy.gain_shield(MAGIC, 1.0)
	dummy._tick_shields(2.0)
	_check(dummy.has_shield(PHYSICAL) and not dummy.has_shield(MAGIC) and _shield_stat(dummy, PHYSICAL, "left") < 0.0 and int(_shield_stat(dummy, PHYSICAL, "amount")) == 100,
		"SHIELD FROM THE TABLE: a timed shield put next to one for good runs out by itself and leaves the other alone")
	dummy.gain_shield(MAGIC, 1.0)
	dummy._tick_shields(1.0)
	_check(not dummy.has_shield(MAGIC), "SHIELD TIME: a shield is gone the moment its time is exactly up (0 left), not one tick later")
	dummy.shields.clear()
	dummy.gain_shield(MAGIC, 5.0, 40)
	dummy.gain_shield(MAGIC, -1.0, 10)
	_check(_shield_stat(dummy, MAGIC, "left") < 0.0 and int(_shield_stat(dummy, MAGIC, "amount")) == 40, "SHIELD TIME: a shield for good put up over a timed one lasts for good, and keeps the bigger amount")
	dummy.shields.clear()
	# 进了地牢: 房间按等级 / 难度加强怪物时, 盾值和生命乘同一个倍率(Room._scale_monster)
	var room := _room(main)
	var saved_level: int = room.level
	var saved_diff: GameData.DifficultyDef = room.difficulty
	var scaled: Monster = MonsterDB.spawn("slime")
	scaled.gain_shield(PHYSICAL, Entity.SHIELD_FOREVER, 100)
	var hp_before: int = scaled.max_hp
	room.level = 5
	var hard := GameData.DifficultyDef.new()
	hard.hp = 2.0
	hard.damage = 1.5
	room.difficulty = hard
	room._scale_monster(scaled)
	_check(hp_before > 0 and scaled.max_hp == hp_before * 4 and int(_shield_stat(scaled, PHYSICAL, "amount")) == 400 and int(_shield_stat(scaled, PHYSICAL, "amount_total")) == 400,
		"SHIELD FROM THE TABLE: a dungeon scales a monster's shields with its HP - level 5 and a x2 difficulty turn 100 into 400 (not by the damage multiplier)")
	room.level = saved_level
	room.difficulty = saved_diff
	scaled.free()

	# ---- 陷阱伤的是物理伤害: 物理护盾先吸收它(扣完就碎、不击飞), 魔法护盾不管它; damage_on 是护盾之前的伤害
	TrapDB.ensure_loaded()
	var trap: Trap = TrapDB.spawn("spike_trap")
	var defense := player.defense
	player.reset(player.global_position)
	player.hp = player.max_hp
	player.shields.clear()
	player.defense = 0   # 不留防御的零头: 伤害是整数的一半, 期望值不会差在取整上
	var t_full := trap.damage_on(player)
	player.gain_shield(PHYSICAL, 5.0, 4)
	var t_shielded := trap.damage_on(player)
	broken.clear()
	var t_lost := player.take_trap_hit(trap)
	_check(t_full == 10 and t_shielded == 10 and t_lost == 6 and player.hp == player.max_hp - 6 and not player.has_shield(PHYSICAL) and broken == [[player, PHYSICAL]]
		and player.state == Entity.State.IDLE and player.knockback == Vector2.ZERO,
		"SHIELD vs TRAPS: a spike trap's hit (10) is physical damage - a physical shield takes 4 of it and breaks, the other 6 cost HP, and there is no flinch; damage_on itself is the damage before the shield")
	player.hp = player.max_hp
	player.gain_shield(MAGIC, 5.0, 100)
	t_lost = player.take_trap_hit(trap)
	_check(t_lost == 10 and player.hp == player.max_hp - 10 and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 100 and player.state == Entity.State.HURT,
		"SHIELD vs TRAPS: a magic shield leaves a trap alone - full damage, a flinch as usual, nothing comes off the shield")
	player.shields.clear()
	player.defense = defense
	player.reset(player.global_position)
	trap.free()

	# ---- 来源: 增益技能(配置里的 shield, 跟着增益的时间; 盾值按技能等级算; 被打碎的再放一次补回来; 只有护盾的增益也挂得上)
	player.shields.clear()
	_use_skills(_shield_skills({"kind": "physical", "amount": [300, 40]}))
	_check(SkillDB.errors.is_empty() and _shields_text(SkillDB.skill("war_cry").shields) == "0:300" and _shields_text(SkillDB.skill("v_ward").shields) == "1:100",
		"SHIELD SKILL: setup - War Cry with a physical shield whose amount grows per rank and a shield-only buff read without complaints")
	var book := player.skills
	book.add_sp(1000)
	book.learn("war_cry", 1)
	book.learn("war_cry", 1)
	book.set_slot(0, "war_cry")
	book.learn("v_ward", 1)
	book.set_slot(1, "v_ward")
	player.mp = float(player.max_mp)
	player.try_cast(0)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	player.try_cast(1)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(2)
	_check(player.has_shield(PHYSICAL) and player.has_shield(MAGIC) and int(_shield_stat(player, PHYSICAL, "amount")) == 340 and int(_shield_stat(player, PHYSICAL, "amount_total")) == 340
		and int(_shield_stat(player, MAGIC, "amount")) == 100 and int(_shield_stat(player, MAGIC, "amount_total")) == 100
		and _shield_stat(player, PHYSICAL, "left") > 10.0 and _shield_stat(player, PHYSICAL, "left") <= 11.0
		and is_equal_approx(_shield_stat(player, PHYSICAL, "left"), float(player.buffs()["war_cry"]["left"])) and _shield_stat(player, MAGIC, "left") > 7.0
		and is_equal_approx(_shield_stat(player, MAGIC, "left"), float(player.buffs()["v_ward"]["left"])) and player.buffs().size() == 2,
		"SHIELD SKILL: casting the buffs puts both shields up, each for as long as its buff and with its amount at the skill's rank (340 at rank 2) - a shield alone makes a buff too")
	for i in 40:
		if player.has_shield(PHYSICAL):
			player.take_hit(dummy, Hitbox.new(dummy, phys))   # 一直打到它碎(每一刀都被盾吸收, 只有最后溢出的一点掉血)
	_check(not player.has_shield(PHYSICAL) and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 100 and player.buffs().has("war_cry"),
		"SHIELD SKILL: the shield of a buff can be broken while the buff itself is still on - the other buff's shield is untouched (War Cry's own super armor is the buff's, not the shield's)")
	player._tick_buffs(1.0)
	player._tick_shields(1.0)
	book.reset_cooldowns()
	player.mp = float(player.max_mp)
	player.try_cast(0)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(2)
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 340 and _shield_stat(player, PHYSICAL, "left") > 10.0
		and _shield_stat(player, PHYSICAL, "left") <= 11.0,
		"SHIELD SKILL: casting the buff again brings a broken shield back, full, and refreshes its time with the buff")
	player._tick_buffs(11.0)
	player._tick_shields(11.0)
	_check(not player.has_shield(PHYSICAL) and not player.buffs().has("war_cry") and not player.has_shield(MAGIC) and player.buffs().is_empty(),
		"SHIELD SKILL: when the buffs run out their shields go with them")

	# ---- 来源: 增益药水(effect.buff 里的 shield): 增益还在、时间不比这一瓶短、盾值也不比这一瓶少 = 没效果、不消耗;
	#      盾被打掉过 / 碎了(哪怕增益还在)再喝一瓶 = 把盾补回来。这几步之间不推进帧: 增益刚挂上时剩的时间正好等于这一瓶的
	player.hp = player.max_hp
	player.shields.clear()
	var tonic := _make_potion("t_ward_tonic", {"buff": {"name": "Ward Tonic", "time": 30.0, "stats": {}, "armor": false, "shield": [_ward(MAGIC, 50.0)]}})
	player.inventory.add(tonic, 3)
	_check(not player.has_shield(MAGIC) and player.use_consumable(_ref_of(player.inventory, "t_ward_tonic")) and player.has_shield(MAGIC)
		and is_equal_approx(_shield_stat(player, MAGIC, "left"), 30.0) and int(_shield_stat(player, MAGIC, "amount")) == 50 and int(_shield_stat(player, MAGIC, "amount_total")) == 50
		and player.buffs().has("t_ward_tonic") and player.inventory.count_of("t_ward_tonic") == 2,
		"SHIELD POTION: drinking a tonic whose buff carries a shield puts the shield up for the bottle's time and amount, and uses up one")
	_check(not player.use_consumable(_ref_of(player.inventory, "t_ward_tonic")) and player.inventory.count_of("t_ward_tonic") == 2
		and is_equal_approx(_shield_stat(player, MAGIC, "left"), 30.0) and int(_shield_stat(player, MAGIC, "amount")) == 50,
		"SHIELD POTION: another while the first one still lasts just as long and its shield is still full does nothing and is not used up")
	player.take_hit(dummy, Hitbox.new(dummy, magic))
	_check(int(_shield_stat(player, MAGIC, "amount")) == 50 - m_full and player.use_consumable(_ref_of(player.inventory, "t_ward_tonic"))
		and int(_shield_stat(player, MAGIC, "amount")) == 50 and is_equal_approx(_shield_stat(player, MAGIC, "left"), 30.0) and player.inventory.count_of("t_ward_tonic") == 1,
		"SHIELD POTION: once the shield has been eaten into, another bottle fills it back up (and the buff's time with it) and is used up")
	for i in 6:
		if player.has_shield(MAGIC):
			player.take_hit(dummy, Hitbox.new(dummy, magic))
	_check(not player.has_shield(MAGIC) and player.buffs().has("t_ward_tonic") and is_equal_approx(float(player.buffs()["t_ward_tonic"]["left"]), 30.0)
		and player.use_consumable(_ref_of(player.inventory, "t_ward_tonic")) and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 50
		and player.inventory.count_of("t_ward_tonic") == 0,
		"SHIELD POTION: with the shield broken but the buff still as long as a bottle, a bottle is not wasted - it brings the shield back")
	var plain_tonic := _make_potion("t_plain_tonic", {"buff": {"name": "Plain Tonic", "time": 30.0, "stats": {"atk": 5.0}, "armor": false}})
	player.inventory.add(plain_tonic, 2)
	_check(player.use_consumable(_ref_of(player.inventory, "t_plain_tonic")) and not player.use_consumable(_ref_of(player.inventory, "t_plain_tonic"))
		and player.inventory.count_of("t_plain_tonic") == 1,
		"SHIELD POTION: a tonic without a shield still goes by time alone - another while it lasts just as long does nothing")

	# ---- 死了不丢(增益现在就是带着走的); 读档 / 重生时增益清掉的地方见 Player.apply_save
	player.die()
	_check(player.is_dead() and player.has_shield(MAGIC), "SHIELD: dying does not drop a shield - it goes with the buff")
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and not SkillDB.has("v_ward") and SkillDB.skill("war_cry").shields.is_empty(), "SHIELD SKILL: the real skill table is back after the test one")

# ---------------------------------------------------------------- 护盾: 界面
## 人物的状态条上护盾的图标(按盾值填、角上写盾值)、身上的光(魔法护盾的颜色 / 带物理护盾时是霸体的黄)、飘字(吸收了多少 / 碎了 / 全被吸收时不飘 -0)、
## 增益技能提示框里护盾的那几行(按等级带括号)、怪物头顶的状态(盾值 / 定时的带秒数)、中文
func _test_shields_ui() -> void:
	var PHYSICAL: int = CharacterDB.Shield.PHYSICAL
	var MAGIC: int = CharacterDB.Shield.MAGIC
	_use_skills(_shield_skills({"kind": ["physical", "magic"], "amount": [300, 40]}))
	_check(SkillDB.errors.is_empty(), "SHIELD UI: setup - the skill table with both shields on War Cry and a shield-only buff reads without complaints")
	var main := await _spawn_main()
	var player := _player(main)
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var battle: BattleSpace = main.get_node("Battle")
	_pacify(main)
	await _mouse_move(Vector2(-200.0, -200.0))
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var book := player.skills
	book.add_sp(1000)
	var strip = skills_ui._buff_strip

	# ---- 身上的光: 只有魔法护盾的时候是它的颜色; 带上物理护盾 = 霸体, 用霸体的黄; 都没了就灭
	book.learn("v_ward", 1)
	book.set_slot(0, "v_ward")
	player.mp = float(player.max_mp)
	player.try_cast(0)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(2)
	# 着色器的 glow 参数从没设过的时候取出来是 null: 当 0 看坏的时候是一项干净的红, 不是 float(null) 的脚本错误
	var glow_of := func() -> float:
		var g: Variant = player._flash_mat.get_shader_parameter("glow")
		return 0.0 if g == null else float(g)
	_check(player.has_shield(MAGIC) and not player.has_super_armor() and glow_of.call() > 0.1
		and player._flash_mat.get_shader_parameter("glow_color") == CharacterDB.SHIELD_COLORS[MAGIC],
		"SHIELD UI: with only a magic shield on, the player glows in the shield's color, breathing")
	player.gain_shield(PHYSICAL, 5.0)
	await _step(2)
	_check(player.has_super_armor() and glow_of.call() > 0.1 and player._flash_mat.get_shader_parameter("glow_color") == Entity.ARMOR_COLOR,
		"SHIELD UI: with a physical shield added the player is in super armor - the glow is the armor's yellow again")
	player.shields.clear()
	await _step(2)
	_check(not player.has_shield(MAGIC) and glow_of.call() == 0.0, "SHIELD UI: no shield left - the glow is off")

	# ---- 状态条: 增益图标的后面列出两种护盾(名字 / 颜色 / 时间 / 盾值); 图标按盾值填、角上写盾值; 打掉一点之后跟着变
	book.learn("war_cry", 1)
	book.set_slot(1, "war_cry")
	player.mp = float(player.max_mp)
	player.try_cast(1)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(2)
	var listed: Array = strip.statuses
	_check(strip.buffs.has("war_cry") and strip.buffs.has("v_ward") and listed.size() == 2 and str(_status_at(listed, 0, "name", "")) == "Physical Shield" and str(_status_at(listed, 1, "name", "")) == "Magic Shield"
		and int(_status_at(listed, 0, "amount")) == 300 and int(_status_at(listed, 0, "amount_total")) == 300 and float(_status_at(listed, 0, "left")) > 8.0 and float(_status_at(listed, 0, "total")) == 10.0
		and int(_status_at(listed, 1, "amount")) == 300 and _status_at(listed, 0, "color", Color.BLACK) == CharacterDB.SHIELD_COLORS[PHYSICAL] and _status_at(listed, 1, "color", Color.BLACK) == CharacterDB.SHIELD_COLORS[MAGIC],
		"SHIELD UI: the status strip above the inventory lists both shields after the buff icons - name, color, time and amount")
	_check(StatusIcons.fill_of(_status_row(listed, 0)) == 1.0 and StatusIcons.corner_text(_status_row(listed, 0)) == "300" and StatusIcons.time_text(_status_row(listed, 0)) != "",
		"SHIELD UI: a full shield's icon is filled and its corner shows the amount (the seconds are on the buff's own icon)")
	var dummy := _spawn_monster(main, "slime", Vector2(700.0, lane))
	dummy.max_hp = 50000
	dummy.hp = 50000
	dummy.facing = -1
	await _step(2)
	var plain_hit := AttackDef.make({"damage": 20, "hitstop": 0.05, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 400.0, 80.0)})
	var p_hit := _damage(dummy, player, plain_hit)
	player.hp = player.max_hp
	battle._resolve([Hitbox.new(dummy, plain_hit)], player.arena, true)
	await _step(1)
	listed = strip.statuses
	_check(int(_status_at(listed, 0, "amount")) == 300 - p_hit and is_equal_approx(StatusIcons.fill_of(_status_row(listed, 0)), (300.0 - float(p_hit)) / 300.0)
		and StatusIcons.corner_text(_status_row(listed, 0)) == str(300 - p_hit) and int(_status_at(listed, 1, "amount")) == 300 and player.hp == player.max_hp,
		"SHIELD UI: after a hit the shield's amount on the strip is smaller, the icon is filled to match and the corner shows what is left; the other shield is untouched and no HP was lost")
	var taken_float := _floating_node(main, "-%d" % p_hit)
	_check(taken_float != null and taken_float.digits == DigitDB.SHIELD and taken_float.font_size == 48 and not _floating(main, "-0"),
		"SHIELD UI: the part the shield took floats above the head as the white digit set (48 px, whatever kind of shield it was); there is no '-0' damage number for HP that was not lost")
	if player.has_shield(PHYSICAL):
		player.shields[PHYSICAL]["amount"] = 1   # 盾已经没了(规则被改坏时)就不动它, 让下面那条断言红——直接赋值是脚本错误, 这个测试函数就地断掉
	dummy.hitstop = 0.0
	battle._resolve([Hitbox.new(dummy, plain_hit)], player.arena, true)
	await _step(1)
	_check(not player.has_shield(PHYSICAL) and _floating(main, "Physical Shield broken") and _floating(main, "-%d" % (p_hit - 1)) and strip.statuses.size() == 1
		and str(_status_at(strip.statuses, 0, "name", "")) == "Magic Shield",
		"SHIELD UI: when the shield breaks, 'Physical Shield broken' floats above the head and the shield's icon leaves the strip; the HP that did get through still shows as a damage number")
	dummy.hitstop = 0.0

	# ---- 怪物头顶: 一直带着的护盾写盾值(没有秒数), 从没挨过打的怪也显示; 定时的在括号里写还剩几秒; 怪的盾吸收 / 碎了也飘字
	dummy.gain_shield(MAGIC, Entity.SHIELD_FOREVER, 2)
	player.hitstop = 0.0
	var magic_hit := AttackDef.make({"damage": 500, "magic": true, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 400.0, 80.0)})
	battle._resolve([Hitbox.new(player, magic_hit)], dummy.arena, true)
	await _step(1)
	_check(not dummy.has_shield(MAGIC) and _floating(main, "Magic Shield broken") and _floating(main, "-2"),
		"SHIELD UI: a monster's shield reports the same way - what it took and that it broke")
	player.hitstop = 0.0
	dummy.gain_shield(PHYSICAL, Entity.SHIELD_FOREVER, 400)
	await _step(2)
	_check(dummy.tag.visible and dummy.tag.status_text() == "Physical Shield 400",
		"SHIELD UI: a monster shielded for good shows its tag with the shield's name and amount and no seconds, though it was never hit")
	dummy.gain_shield(MAGIC, 5.0, 80)
	await _step(2)
	_check(dummy.tag.status_text() == "Physical Shield 400  ·  Magic Shield 80 (5 s)", "SHIELD UI: a timed shield shows its amount with the seconds in brackets")
	var forever := {"name": "Physical Shield", "color": Color.WHITE, "left": -1.0, "total": -1.0, "control": false, "amount": 250, "amount_total": 400}
	var timed := {"name": "Magic Shield", "color": Color.WHITE, "left": 2.5, "total": 10.0, "control": false, "amount": 100, "amount_total": 400}
	_check(is_equal_approx(StatusIcons.fill_of(forever), 0.625) and StatusIcons.corner_text(forever) == "250" and StatusIcons.time_text(forever) == ""
		and StatusIcons.fill_of(timed) == 0.25 and StatusIcons.corner_text(timed) == "100" and StatusIcons.time_text(timed) == "3"
		and StatusIcons.fill_of({"left": 20.0, "total": 10.0}) == 1.0 and StatusIcons.time_text({"left": 0.2, "total": 10.0}) == "1"
		and StatusIcons.corner_text({"left": 2.2, "total": 10.0}) == "3",
		"SHIELD UI: a shield's icon fills by the amount left (even one for good) and its corner shows the amount; other statuses still fill by time and show the seconds")

	# ---- 提示框: 带护盾的增益多出每种护盾一行(名字 / 吸收多少、括号里是下一级 / 还做什么); 只带护盾的增益只有它和持续时间
	await _mouse_move(Vector2(-200.0, -200.0))
	await _press("toggle_skills")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("war_cry").get_global_rect().get_center())
	await _step(2)
	var rows := _tooltip_rows(skills_ui)
	_check(rows.get("Physical Shield") == "Absorbs 300  (340) physical damage  ·  Super Armor"
		and rows.get("Magic Shield") == "Absorbs 300  (340) magic damage  ·  no control / debuff from magic hits  ·  no magic damage over time"
		and rows.get("Super Armor") == "while it lasts" and rows.get("Duration") == "10 s  (11 s)",
		"SHIELD UI: a buff's tooltip has a row per shield, named after the shield, saying how much it absorbs at this rank (the next rank in brackets) and what else it does  %s" % str(rows))
	await _mouse_move(skills_ui.tree_slot("v_ward").get_global_rect().get_center())
	await _step(2)
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Magic Shield") == "Absorbs 100 magic damage  ·  no control / debuff from magic hits  ·  no magic damage over time" and not rows.has("Physical Shield")
		and not rows.has("Super Armor") and rows.get("Duration") == "8 s",
		"SHIELD UI: the shield-only buff shows just its shield (the default amount) and how long it lasts  %s" % str(rows))

	# ---- 换语言: 怪物头顶、提示框跟着换
	await _mouse_move(skills_ui.tree_slot("war_cry").get_global_rect().get_center())
	await _step(2)
	await _press("switch_language")
	await _step(3)
	rows = _tooltip_rows(skills_ui)
	_check(I18n.current() == "zh_CN" and dummy.tag.status_text() == "物理护盾 400  ·  魔法护盾 80 (5 秒)" and rows.get("物理护盾") == "吸收 300  (340) 点物理伤害  ·  霸体"
		and rows.get("魔法护盾") == "吸收 300  (340) 点魔法伤害  ·  魔法攻击的控制 / 减益无效  ·  魔法持续伤害无效" and not rows.has("Physical Shield"),
		"SHIELD UI: after F2 the names and amounts above a monster and the tooltip's shield rows are in Chinese  %s" % str(rows))
	await _press("switch_language")
	await _step(3)
	_check(I18n.current() == "en" and dummy.tag.status_text() == "Physical Shield 400  ·  Magic Shield 80 (5 s)", "SHIELD UI: ...and back in English")
	await _mouse_move(Vector2(-200.0, -200.0))
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and not SkillDB.has("v_ward"), "SHIELD UI: the real skill table is back after the test one")

# ---------------------------------------------------------------- 按次数的盾 / 多层盾(任务 80): 配置
## 测试里现搭的一个按次数的护盾(配置里写的那种, 见 CharacterDB.ShieldSpec): kind 是 CharacterDB.Shield, 每一层挡 hits 下, layers 层
func _ward_hits(kind: int, hits: int, layers := 1) -> CharacterDB.ShieldSpec:
	var s := CharacterDB.ShieldSpec.new()
	s.kind = kind
	s.hits = CharacterDB._fixed(float(hits))
	s.layers = CharacterDB._fixed(float(layers))
	return s

## 一份改过的技能表(按次数 / 多层的规则 / 界面测试用, 真表里没有带护盾的技能): War Cry 带 cry(配置里的写法),
## 只回血的 Second Wind 换成一个带 ward 的增益 v_ward(它的格子空出来给它)。用完 SkillDB._reset() 再 ensure_loaded() 读回真的
func _shield_hits_skills(cry: Variant, ward: Variant) -> Dictionary:
	var sd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var list: Array = []
	for s: Dictionary in sd["skills"]:
		if str(s["id"]) == "second_wind":
			list.append({"id": "v_ward", "name": "V Ward", "type": "buff", "icon": "res://icon.svg", "pos": [4, 1], "mp": 5, "max_rank": 5, "time": 8, "shield": ward})
			continue
		if str(s["id"]) == "war_cry":
			s["shield"] = cry
		list.append(s)
	sd["skills"] = list
	return sd

## 次数 / 层数的读法和校验(CharacterDB.count_value: >= 1 的整数; 技能的能写成 [1 级的值, 每级加多少], 药水 / 怪物表的只收一个数)、
## 配置里写护盾的新写法(按次数的 hits / 多层的 layers; amount 和 hits 只能写一个)、增益技能 / 增益药水 / 怪物表里的、提示框里的那几句(英文 / 中文)
func _test_shield_hits_config() -> void:
	var PHYSICAL: int = CharacterDB.Shield.PHYSICAL
	var MAGIC: int = CharacterDB.Shield.MAGIC
	CharacterDB.ensure_loaded()

	# ---- 次数 / 层数的读法: >= 1 的整数; 技能的(最高等级 > 1)可以是 [1 级的值, 每级加多少], 每一级都要是 >= 1 的整数、每级加的是 >= 0 的整数
	var errs: Array = []
	var plain := func(v) -> String:
		errs.clear()
		var s: SkillDef.Scaled = CharacterDB.count_value(v, "X 的 hits", _collect(errs))
		return "-|%d" % errs.size() if s == null else "%s|0" % str(int(s.at(1)))
	var paired := func(v) -> String:
		errs.clear()
		var s: SkillDef.Scaled = CharacterDB.count_value(v, "X 的 layers", _collect(errs), 5)
		return "-|%d" % errs.size() if s == null else "%d  %d|0" % [int(s.at(1)), int(s.at(5))]
	_check(plain.call(3) == "3|0" and plain.call(1) == "1|0" and plain.call(3.0) == "3|0" and plain.call(2.5) == "-|1" and plain.call(0) == "-|1" and plain.call(-2) == "-|1"
		and plain.call("3") == "-|1" and plain.call(true) == "-|1" and plain.call([3, 1]) == "-|1",
		"HIT COUNT: a hit count / layer count is a whole number >= 1 (3.0 as JSON reads it counts); a fraction, 0, a negative, a string, a boolean or a pair are each reported once and not taken")
	plain.call(2.5)
	var m_base := _first_err(errs)
	plain.call([3, 1])
	var m_pair := _first_err(errs)
	paired.call([3, 0.5])
	var m_step := _first_err(errs)
	paired.call([3, 1, 2])
	var m_three := _first_err(errs)
	paired.call([4, -1])
	var m_minus := _first_err(errs)
	var bad_first: String = paired.call([2.5, 1])
	_check(m_base == "X 的 hits 在 1 级的值 要是一个 >= 1 的整数: '2.5'" and m_pair == "X 的 hits 要是一个 >= 1 的整数: '[3, 1]'"
		and m_step == "X 的 layers 的每级增量 要是一个 >= 0 的整数: '0.5'" and m_three == "X 的 layers 要是一个数, 或者 [1 级的值, 每级加多少]: '[3, 1, 2]'"
		and m_minus == "X 的 layers 的每级增量 要是一个 >= 0 的整数: '-1'" and bad_first == "-|1",
		"HIT COUNT: the messages name the field and what was written  [%s / %s / %s / %s / %s]" % [m_base, m_pair, m_step, m_three, m_minus])
	_check(paired.call([3, 1]) == "3  7|0" and paired.call([3, 0]) == "3  3|0" and paired.call(2) == "2  2|0",
		"HIT COUNT: a skill's count may grow per rank - [3, 1] is 3 at rank 1 and 7 at rank 5, a step of 0 keeps it, a plain number is the same at every rank")

	# ---- 配置里写护盾: 按次数的(hits)/ 多层的(layers); amount 和 hits 只能写一个; 写坏了的那一种不收并报出来
	var amount_of := func(v, _where: String) -> SkillDef.Scaled:
		if not (v is int or v is float) or float(v) <= 0.0:
			return null
		return CharacterDB._fixed(float(v))
	var count_of := CharacterDB.count_value.bind(_collect(errs))
	var parse := func(v) -> String:
		errs.clear()
		return "%s|%d" % [_shields_text(CharacterDB.parse_shields(v, "X 的 shield", _collect(errs), amount_of, count_of)), errs.size()]
	_check(parse.call({"kind": "magic", "hits": 3}) == "1:3 hits|0" and parse.call({"kind": "magic", "hits": 3, "layers": 2}) == "1:3 hitsx2|0"
		and parse.call({"kind": "physical", "amount": 200, "layers": 3}) == "0:200x3|0" and parse.call({"kind": "physical", "layers": 2}) == "0:100x2|0"
		and parse.call({"kind": ["magic", "physical"], "hits": 2, "layers": 2}) == "1:2 hitsx2/0:2 hitsx2|0",
		"SHIELD HITS / LAYERS: hits makes a shield that blocks that many hits a layer, layers makes several (each kind of an array gets both); an amount shield may have layers too, one without an amount uses the default")
	var both: String = parse.call({"kind": "magic", "amount": 200, "hits": 3})
	_check(both == "|1" and _first_err(errs) == "X 的 shield 的 amount(盾值)和 hits(次数)只能写一个: 按盾值的盾写 amount, 按次数的盾写 hits",
		"SHIELD HITS / LAYERS: amount and hits cannot both be written - reported once, the shield is left out  [%s / %s]" % [both, _first_err(errs)])
	_check(parse.call({"kind": "magic", "hits": 0}) == "|1" and parse.call({"kind": "magic", "hits": 2.5}) == "|1" and parse.call({"kind": "magic", "hits": [3, 1]}) == "|1"
		and parse.call({"kind": "magic", "layers": 0}) == "|1" and parse.call({"kind": "physical", "amount": 200, "layers": 1.5}) == "|1",
		"SHIELD HITS / LAYERS: a broken count (0, a fraction, a pair where only a number is allowed) or a fraction for layers is reported once and the shield is left out")
	var specs: Array[CharacterDB.ShieldSpec] = CharacterDB.parse_shields({"kind": "magic", "hits": 3, "layers": 2}, "X", _quiet(), amount_of, count_of)
	_check(specs.size() == 1 and specs[0].by_hits() and specs[0].amount == null and specs[0].size_at(1) == 3 and specs[0].layers_at(1) == 2,
		"SHIELD HITS / LAYERS: a parsed hit shield carries its hits and its layers and no amount")
	# 测试里现搭的 ShieldSpec 可能没写层数 / 写了不到 1 的: 都当成 1 层(提示框读的层数也是); 报错里的整数不带 ".0"(JSON 读出来的 3 是 3.0)
	var bare := CharacterDB.ShieldSpec.new()
	bare.kind = MAGIC
	var bare_count: SkillDef.Scaled = bare.layer_count()
	_check(bare.layers_at(1) == 1 and bare_count != null and bare_count.at(1) == 1.0 and bare_count.step == 0.0 and _ward_hits(MAGIC, 2, 0).layers_at(1) == 1,
		"SHIELD LAYERS: a spec built in code with no layer count is a single layer (what its tooltip rows read too), one written below 1 reads as 1")
	_check(CharacterDB._shown(3.0) == "3" and CharacterDB._shown(-1.0) == "-1" and CharacterDB._shown(0.0) == "0" and CharacterDB._shown(2.5) == "2.5"
		and CharacterDB._shown(7) == "7" and CharacterDB._shown("three") == "three",
		"HIT COUNT: a report shows a whole number without '.0' (JSON reads 3 as 3.0) and anything else as written")

	# ---- 技能表: 增益的 hits / layers 按等级线性(每一级都要是 >= 1 的整数); 写坏了只报那一条
	var icon := "res://icon.svg"
	var buff := func(id: String, pos: Array, extra := {}) -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "type": "buff", "icon": icon, "pos": pos}
		for k in extra:
			raw[k] = extra[k]
		return raw
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}}, "skills": [
		buff.call("v_hits", [1, 0], {"max_rank": 5, "time": 10, "shield": {"kind": "magic", "hits": [3, 1], "layers": 2}}),
		buff.call("v_layers", [2, 0], {"max_rank": 3, "time": 8, "shield": {"kind": "physical", "amount": [300, 40], "layers": [2, 1]}}),
		buff.call("v_hits_plain", [3, 0], {"time": 8, "shield": {"kind": "physical", "hits": 2}}),
		buff.call("v_both", [0, 1], {"time": 8, "shield": {"kind": "magic", "amount": 100, "hits": 3}}),
		buff.call("v_bad_hits", [1, 1], {"time": 8, "shield": {"kind": "magic", "hits": 2.5}}),
		buff.call("v_frac_hits", [2, 1], {"max_rank": 5, "time": 8, "shield": {"kind": "magic", "hits": [3, 0.5]}}),
		buff.call("v_bad_layers", [3, 1], {"max_rank": 5, "time": 8, "shield": {"kind": "magic", "layers": [4, -1]}}),
		buff.call("v_zero_hits", [4, 1], {"max_rank": 5, "time": 8, "shield": {"kind": "magic", "hits": [0, 1]}}),
	]})
	SkillDB._loaded = true
	var bad := SkillDB.errors
	_check(bad.size() == 5 and _reports(bad, "技能 'v_both' 的 shield 的 amount(盾值)和 hits(次数)只能写一个")
		and _reports(bad, "技能 'v_bad_hits' 的 shield 的 hits 在 1 级的值 要是一个 >= 1 的整数: '2.5'")
		and _reports(bad, "技能 'v_frac_hits' 的 shield 的 hits 的每级增量 要是一个 >= 0 的整数: '0.5'")
		and _reports(bad, "技能 'v_bad_layers' 的 shield 的 layers 的每级增量 要是一个 >= 0 的整数: '-1'")
		and _reports(bad, "技能 'v_zero_hits' 的 shield 的 hits 在 1 级的值 要是一个 >= 1 的整数: '0'") and not _reports(bad, "至少要一样"),
		"SHIELD HITS SKILL VALIDATION: amount written with hits, a fractional count, a fractional per-rank step, a negative step and a count of 0 at rank 1 that grows are each reported once; a broken shield alone is not also called an empty buff (5 in all)  %s" % str(bad))
	var at := func(id: String, rank: int) -> Array:
		var d: SkillDef = SkillDB.skill(id)
		return [d.shields[0].size_at(rank), d.shields[0].layers_at(rank)] if d != null and not d.shields.is_empty() else [-1, -1]
	_check(at.call("v_hits", 1) == [3, 2] and at.call("v_hits", 5) == [7, 2] and at.call("v_layers", 1) == [300, 2] and at.call("v_layers", 3) == [380, 4] and at.call("v_zero_hits", 5) == [-1, -1]
		and _shields_text(SkillDB.skill("v_hits_plain").shields) == "0:2 hits" and _shields_text(SkillDB.skill("v_both").shields) == ""
		and _shields_text(SkillDB.skill("v_bad_hits").shields) == "" and _shields_text(SkillDB.skill("v_frac_hits").shields) == "" and _shields_text(SkillDB.skill("v_bad_layers").shields) == ""
		and _shields_text(SkillDB.skill("v_zero_hits").shields) == "",
		"SHIELD HITS SKILL CONFIG: a buff's hit count and layer count reach the skill per rank ([3, 1] hits is 3 at rank 1 and 7 at rank 5; [2, 1] layers is 4 at rank 3); broken ones carry none")
	var lines_of := func(id: String, rank: int) -> Dictionary:
		var d: SkillDef = SkillDB.skill(id)
		return _rows_of(SkillDB.value_lines(d, rank)) if d != null else {}
	_check(lines_of.call("v_hits", 2).get("Magic Shield") == "Blocks 4  (5) magic hits  ·  2 layers  ·  no control / debuff from magic hits  ·  no magic damage over time"
		and lines_of.call("v_hits", 5).get("Magic Shield") == "Blocks 7 magic hits  ·  2 layers  ·  no control / debuff from magic hits  ·  no magic damage over time"
		and lines_of.call("v_hits_plain", 1).get("Physical Shield") == "Blocks 2 physical hits  ·  Super Armor",
		"SHIELD HITS SKILL TEXT: a hit shield's row says how many hits it blocks at this rank (the next rank in brackets) and how many layers; a plain count has no brackets")
	_check(lines_of.call("v_layers", 1).get("Physical Shield") == "Absorbs 300  (340) physical damage  ·  2  (3) layers  ·  Super Armor"
		and lines_of.call("v_layers", 3).get("Physical Shield") == "Absorbs 380 physical damage  ·  4 layers  ·  Super Armor",
		"SHIELD LAYERS SKILL TEXT: an amount shield with layers says its amount and its layer count, each with the next rank in brackets")
	I18n.set_locale("zh_CN")
	var zh_hits := str(lines_of.call("v_hits", 2).get("魔法护盾"))
	var zh_layers := str(lines_of.call("v_layers", 1).get("物理护盾"))
	var zh_plain := str(lines_of.call("v_hits_plain", 1).get("物理护盾"))
	var zh_label := CharacterDB.shield_label(MAGIC, "", "3", "2")
	I18n.set_locale("en")
	_check(zh_hits == "抵挡 4  (5) 次魔法攻击  ·  2 层  ·  魔法攻击的控制 / 减益无效  ·  魔法持续伤害无效"
		and zh_layers == "吸收 300  (340) 点物理伤害  ·  2  (3) 层  ·  霸体" and zh_plain == "抵挡 2 次物理攻击  ·  霸体" and zh_label == "魔法护盾 3 次 ×2",
		"SHIELD HITS TEXT: translated (Chinese here) - the tooltip sentences and the short label")
	_check(CharacterDB.shield_label(MAGIC, "", "3", "2") == "Magic Shield 3 hits x2" and CharacterDB.shield_label(PHYSICAL, "300", "", "3") == "Physical Shield 300 x3"
		and CharacterDB.shield_label(MAGIC, "80", "", "1") == "Magic Shield 80" and CharacterDB.shield_text(PHYSICAL, "200", "", "3") == "Absorbs 200 physical damage  ·  3 layers  ·  Super Armor",
		"SHIELD LABEL: name + hits or amount + layers; a single layer is not written")
	SkillDB._reset()
	SkillDB.ensure_loaded()

	# ---- 药水: effect.buff 里的 hits / layers(只收一个数, 不能写成对)
	var potion := func(id: String, effect: Dictionary) -> Dictionary:
		return {"id": id, "name": id.capitalize(), "type": "consumable", "rarity": "common", "icon": "res://icon.svg", "effect": effect}
	ItemDB._reset()
	ItemDB._parse({
		"slots": [{"id": "weapon", "name": "Weapon"}],
		"rarities": [{"id": "common", "name": "Common", "color": "#ffffff"}],
		"tabs": [{"id": "equipment", "name": "Gear"}, {"id": "consumable", "name": "Potions"}, {"id": "material", "name": "Materials"}],
		"items": [
			potion.call("p_hits", {"buff": {"time": 30, "shield": {"kind": "magic", "hits": 3, "layers": 2}}}),
			potion.call("p_layers", {"buff": {"time": 30, "armor": true, "shield": {"kind": "physical", "amount": 80, "layers": 3}}}),
			potion.call("p_both", {"buff": {"time": 30, "shield": {"kind": "magic", "amount": 100, "hits": 3}}}),
			potion.call("p_bad_hits", {"buff": {"time": 30, "shield": {"kind": "magic", "hits": 0}}}),
			potion.call("p_pair", {"buff": {"time": 30, "shield": {"kind": "magic", "hits": [3, 1]}}}),
			potion.call("p_bad_layers", {"buff": {"time": 30, "shield": {"kind": "magic", "layers": -2}}}),
		],
	})
	ItemDB._loaded = true
	var ibad := ItemDB.errors
	_check(ItemDB.ids().size() == 6 and ibad.size() == 4 and _reports(ibad, "道具 'p_both' 的 effect.buff 的 shield 的 amount(盾值)和 hits(次数)只能写一个")
		and _reports(ibad, "道具 'p_bad_hits' 的 effect.buff 的 shield 的 hits 在 1 级的值 要是一个 >= 1 的整数: '0'")
		and _reports(ibad, "道具 'p_pair' 的 effect.buff 的 shield 的 hits 要是一个 >= 1 的整数: '[3, 1]'")
		and _reports(ibad, "道具 'p_bad_layers' 的 effect.buff 的 shield 的 layers 在 1 级的值 要是一个 >= 1 的整数: '-2'") and not _reports(ibad, "不然喝了什么也不发生"),
		"SHIELD HITS POTION VALIDATION: amount written with hits, a zero count, a pair (potions take a plain number) and a negative layer count are each reported once; a broken shield alone is not also called an empty buff (4 in all)")
	var potion_shields := func(id: String) -> String:
		var item: ItemDef = ItemDB.item(id)
		var effect: Dictionary = item.effect if item != null else {}
		var drink: Dictionary = effect.get("buff", {})
		return _shields_text(drink.get("shield", []))
	_check(potion_shields.call("p_hits") == "1:3 hitsx2" and potion_shields.call("p_layers") == "0:80x3" and potion_shields.call("p_both") == ""
		and potion_shields.call("p_bad_hits") == "" and potion_shields.call("p_pair") == "" and potion_shields.call("p_bad_layers") == "",
		"SHIELD HITS POTION CONFIG: a potion's shield reaches its buff with its hits / layers; broken ones are left without their effect")
	_check(ItemDB.item("p_hits") != null and ItemDB.describe_effect(ItemDB.item("p_hits").effect) == "Magic Shield 3 hits x2 for 30 s"
		and ItemDB.describe_effect(ItemDB.item("p_layers").effect) == "Super Armor · Physical Shield 80 x3 for 30 s",
		"SHIELD HITS POTION TEXT: the tooltip's Use line names the shield with its hits or amount and its layers")
	I18n.set_locale("zh_CN")
	var zh_potion := ItemDB.describe_effect(ItemDB.item("p_hits").effect) if ItemDB.item("p_hits") != null else "(no potion)"
	I18n.set_locale("en")
	_check(zh_potion == "魔法护盾 3 次 ×2, 持续 30 秒", "SHIELD HITS POTION TEXT: translated (Chinese here)")
	ItemDB._reset()
	ItemDB.ensure_loaded()
	_check(ItemDB.errors.is_empty() and ItemDB.ids().size() == JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json")).items.size(), "SHIELD HITS POTION VALIDATION: the real item table loads again after the test one")

	# ---- 怪物表: 条目里的 hits / layers
	var mon := func(id: String, extra := {}) -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "hp": 30, "cost": 20, "scene": "res://scenes/slime.tscn"}
		for k in extra:
			raw[k] = extra[k]
		return raw
	DropDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		mon.call("s_hits", {"shield": {"kind": "magic", "hits": 3}}), mon.call("s_layers", {"shield": {"kind": "physical", "amount": 400, "layers": 3}}),
		mon.call("s_both", {"shield": {"kind": "magic", "amount": 10, "hits": 3}}), mon.call("s_bad", {"shield": {"kind": "magic", "hits": 0}}),
		mon.call("s_pair", {"shield": {"kind": "magic", "hits": [3, 1]}}),
	]})
	MonsterDB._loaded = true
	var mbad := MonsterDB.errors
	_check(MonsterDB.ids().size() == 5 and mbad.size() == 3 and _reports(mbad, "怪物 's_both' 的 shield 的 amount(盾值)和 hits(次数)只能写一个")
		and _reports(mbad, "怪物 's_bad' 的 shield 的 hits 在 1 级的值 要是一个 >= 1 的整数: '0'")
		and _reports(mbad, "怪物 's_pair' 的 shield 的 hits 要是一个 >= 1 的整数: '[3, 1]'"),
		"SHIELD HITS MONSTER VALIDATION: amount written with hits, a zero count on a monster and a pair (a monster takes a plain number) are each reported once  %s" % str(mbad))
	_check(_shields_text(MonsterDB.monster("s_hits").shields) == "1:3 hits" and _shields_text(MonsterDB.monster("s_layers").shields) == "0:400x3"
		and _shields_text(MonsterDB.monster("s_both").shields) == "" and _shields_text(MonsterDB.monster("s_bad").shields) == "" and _shields_text(MonsterDB.monster("s_pair").shields) == "",
		"SHIELD HITS MONSTER CONFIG: a monster's hit shield / layered shield reaches it; broken ones carry none")
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and MonsterDB.monster("ogre_boss") != null and MonsterDB.monster("ogre_boss").shields.is_empty(), "SHIELD HITS MONSTER VALIDATION: the real monster table loads again after the test one")

	# ---- 霜晶果是唯一按次挡伤的物品，其余来源仍然按盾值。
	var layered := 0
	for id in SkillDB.ids():
		for s in SkillDB.skill(id).shields:
			layered += 1 if s.by_hits() or s.layers_at(1) != 1 else 0
	for id in ItemDB.ids():
		var effect: Dictionary = ItemDB.item(id).effect
		for s in (effect.get("buff", {}) as Dictionary).get("shield", []):
			layered += 1 if s.by_hits() or s.layers_at(1) != 1 else 0
	for id in MonsterDB.ids():
		for s in MonsterDB.monster(id).shields:
			layered += 1 if s.by_hits() or s.layers_at(1) != 1 else 0
	_check(layered == 1 and ItemDB.item("frost_fig").effect.buff.shield[0].by_hits(), "SHIELD HITS / LAYERS: only the Hoarfrost Fig uses a hit-count shield")

# ---------------------------------------------------------------- 按次数的盾 / 多层盾(任务 80): 规则
## 按次数的盾(挡 N 下, 每一下整个挡下)、多层(外层先用、下一层从满的开始、最后一层碎了才没; 按盾值的层多出来的伤害落到下一层)、物理那一下不耗魔法护盾的次数、
## 伤害 0 / 持续伤害不耗、暗属性的无视、走结算的那条路、时间到点、再挂(取大的 / 换种类)、药水补盾、陷阱、增益技能 / 怪物表两个来源、放大只乘盾值、死了不丢
func _test_shield_hits_rules() -> void:
	var PHYSICAL: int = CharacterDB.Shield.PHYSICAL
	var MAGIC: int = CharacterDB.Shield.MAGIC
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	_pacify(main)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var dummy := _spawn_monster(main, "slime", Vector2(700.0, lane))
	dummy.max_hp = 5000
	dummy.hp = 5000
	var phys := AttackDef.make({"damage": 20, "hitstop": 0.05, "stun": 0.3, "knockback": 200.0})
	var magic := AttackDef.make({"damage": 20, "magic": true, "hitstop": 0.05, "stun": 0.3, "knockback": 200.0})
	var huge := AttackDef.make({"damage": 1000, "magic": true})
	var huge_phys := AttackDef.make({"damage": 1000})
	var mid := AttackDef.make({"damage": 150})
	var flat := AttackDef.make({"damage": 100})
	var ten := AttackDef.make({"damage": 10})
	# 攻防都拨到 0 / 100: 这一段里的伤害就是 AttackDef 写的数(挨几刀、掉几点都算得出来)
	player.max_hp = 5000
	var exact := func() -> void:
		player.max_hp = 5000
		player.hp = 5000
		player.defense = 0
		player.magic_defense = 0
		player.attack_power = 100.0
		player.magic_power = 100.0
	exact.call()
	var calm := func() -> void:
		player.hitstop = 0.0
		player._enter_state(Entity.State.IDLE)
		player.knockback = Vector2.ZERO
		player.hurt_timer = 0.0
	var log: Array = []
	var taken := [0]
	player.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: taken[0] += 1)
	battle.shield_absorbed.connect(func(_e: Entity, kind: int, amount: int) -> void: log.append("absorbed %d %d" % [kind, amount]))
	battle.shield_layer_broken.connect(func(_e: Entity, kind: int, left: int) -> void: log.append("layer %d %d" % [kind, left]))
	battle.shield_broken.connect(func(_e: Entity, kind: int) -> void: log.append("broken %d" % kind))
	var hit_m := func() -> int:
		return player.take_hit(dummy, Hitbox.new(dummy, magic))
	var hit_p := func() -> int:
		return player.take_hit(dummy, Hitbox.new(dummy, phys))
	var took := _damage(dummy, player, magic)
	_check(took == 20 and _damage(dummy, player, huge) == 1000 and _damage(dummy, player, mid) == 150, "HIT SHIELD: setup - with defense and attack power zeroed a hit does exactly its written damage (%d)" % took)

	# ---- 按次数的盾: 对得上的那一下整个挡下(伤害多大都一样), 这一层还剩的次数减 1; 挡够 N 下才碎; 物理的那一下不耗魔法护盾的次数
	player.gain_shield(MAGIC, 10.0, -1.0, 3)
	log.clear()
	var lost := player.take_hit(dummy, Hitbox.new(dummy, huge))
	_check(lost == 0 and player.hp == 5000 and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "hits")) == 2 and int(_shield_stat(player, MAGIC, "hits_total")) == 3
		and _shield_stat(player, MAGIC, "amount") == -1.0 and int(_shield_stat(player, MAGIC, "layers")) == 1 and int(_shield_stat(player, MAGIC, "layers_total")) == 1
		and is_equal_approx(_shield_stat(player, MAGIC, "left"), 10.0) and taken[0] == 1 and player.state == Entity.State.IDLE and player.hitstop == 0.0
		and player.knockback == Vector2.ZERO and log == ["absorbed %d 1000" % MAGIC],
		"HIT SHIELD: a magic shield with 3 hits blocks a 1000-damage magic hit whole - no HP lost, still a hit, no flinch - one hit comes off; the entry carries hits / hits_total and layers, no amount")
	lost = hit_m.call()
	_check(lost == 0 and player.hp == 5000 and int(_shield_stat(player, MAGIC, "hits")) == 1 and log.size() == 2, "HIT SHIELD: the next magic hit takes the second hit off, whatever its damage")
	lost = hit_p.call()
	_check(lost == 20 and player.hp == 4980 and int(_shield_stat(player, MAGIC, "hits")) == 1 and log.size() == 2 and player.state == Entity.State.HURT,
		"HIT SHIELD: a physical hit is none of the magic shield's business - full damage and a flinch as usual, no hit comes off")
	calm.call()
	lost = hit_m.call()
	_check(lost == 0 and player.hp == 4980 and not player.has_shield(MAGIC) and player.shields.is_empty() and log == ["absorbed %d 1000" % MAGIC, "absorbed %d 20" % MAGIC, "absorbed %d 20" % MAGIC, "broken %d" % MAGIC]
		and player.state == Entity.State.IDLE and player.hitstop == 0.0,
		"HIT SHIELD: the third hit uses the shield up - it still gives no flinch; the absorb is reported before the break")
	lost = hit_m.call()
	_check(lost == 20 and player.hp == 4960 and player.state == Entity.State.HURT and log.size() == 4, "HIT SHIELD: the next hit is an ordinary one - damage and a flinch, nothing more absorbed")
	calm.call()
	exact.call()

	# ---- 伤害是 0 的一下不耗次数、不发信号; 魔法的持续伤害不掉血也不耗次数; 暗属性的无视魔法护盾(pierce): 伤害照掉、不耗次数
	player.gain_shield(MAGIC, 5.0, -1.0, 2)
	log.clear()
	lost = player.take_hit(dummy, Hitbox.new(dummy, AttackDef.make({"damage": 0, "magic": true})))
	_check(lost == 0 and player.hp == 5000 and int(_shield_stat(player, MAGIC, "hits")) == 2 and log.is_empty(), "HIT SHIELD: a hit that does no damage takes no hit off the shield and reports nothing")
	player.apply_ailment({"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 20.0}, dummy)
	player._tick_ailments(0.5)
	_check(player.ailments.has("burn") and player.hp == 5000 and int(_shield_stat(player, MAGIC, "hits")) == 2,
		"HIT SHIELD: a magic damage-over-time tick does nothing under a magic hit shield - no HP lost, no hit comes off")
	player.ailments.clear()
	player._on_ailments_changed()
	lost = player.take_hit(dummy, Hitbox.new(dummy, magic), false, true)
	_check(lost == 20 and player.hp == 4980 and int(_shield_stat(player, MAGIC, "hits")) == 2 and player.shield_against(true, true) == -1,
		"HIT SHIELD: a piercing hit (the Dark effect) ignores a hit shield - full damage, no hit comes off")
	calm.call()
	exact.call()
	player.shields.clear()

	# ---- 接口上的小规则: 层数写 0 的当成 1 层; "是不是比给的少"不写盾值 = 按默认盾值(combat.shield, 100)比
	player.gain_shield(MAGIC, 5.0, -1.0, 2, 0)
	_check(int(_shield_stat(player, MAGIC, "layers")) == 1 and int(_shield_stat(player, MAGIC, "layers_total")) == 1 and int(_shield_stat(player, MAGIC, "hits")) == 2,
		"LAYERS AT LEAST ONE: a layer count below 1 put up through the interface is one layer")
	player.shields.clear()
	player.gain_shield(MAGIC, 5.0)
	_check(not player.shield_run_down(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 100, "SHIELD RUN DOWN: a fresh shield with the default amount (100) is not below the default")
	hit_m.call()
	_check(player.shield_run_down(MAGIC) and not player.shield_run_down(MAGIC, 60.0) and int(_shield_stat(player, MAGIC, "amount")) == 80,
		"SHIELD RUN DOWN: with 20 off it is below the default amount but not below 60 - asked without an amount it compares with the default one")
	player.shields.clear()

	# ---- 走 BattleSpace 结算: 把按次数的盾用掉的那一下整个算挡着的(减益 / 控制上不了), 下一下才是普通的一下
	var debuffed: Array = []
	var ailed: Array = []
	battle.debuff_applied.connect(func(target: Entity, _d: Dictionary, _s: Entity) -> void: debuffed.append(target))
	battle.ailment_applied.connect(func(target: Entity, kind: String, _s: Entity) -> void: ailed.append([target, kind]))
	dummy.facing = -1
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	await _step(1)
	player.gain_shield(MAGIC, 10.0, -1.0, 1)
	log.clear()
	dummy.hitstop = 0.0
	battle._resolve([Hitbox.new(dummy, _tagged_hit(true))], player.arena, true)
	_check(player.hp == player.max_hp and not player.has_shield(MAGIC) and debuffed.is_empty() and ailed.is_empty() and player.debuffs.is_empty() and player.ailments.is_empty()
		and player.state == Entity.State.IDLE and player.hitstop == 0.0 and log == ["absorbed %d 20" % MAGIC, "broken %d" % MAGIC],
		"HIT SHIELD: through BattleSpace the hit that uses a hit shield up is still warded - no HP lost, no flinch, its debuff / control ailment do not land")
	dummy.hitstop = 0.0
	battle._resolve([Hitbox.new(dummy, _tagged_hit(true))], player.arena, true)
	_check(player.hp == player.max_hp - 20 and debuffed == [player] and ailed == [[player, "stun"]] and player.is_stunned(), "HIT SHIELD: the next magic hit, with the shield gone, lands its debuff and its stun")
	player.hitstop = 0.0
	player.debuffs.clear()
	player.ailments.clear()
	player._on_ailments_changed()
	player._refresh_stats()
	player.reset(player.global_position)
	exact.call()   # 减益上了之后人物的生命上限被重算回自己的了: 这一段开头再拨一次

	# ---- 多层(按次数): 3 层 x 2 下 = 6 下; 每 2 下碎一层(报一声还剩几层), 下一层从满的开始; 第 6 下护盾才没
	player.gain_shield(MAGIC, 10.0, -1.0, 2, 3)
	log.clear()
	hit_m.call()
	hit_m.call()
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "hits")) == 2 and int(_shield_stat(player, MAGIC, "hits_total")) == 2
		and int(_shield_stat(player, MAGIC, "layers")) == 2 and int(_shield_stat(player, MAGIC, "layers_total")) == 3 and player.hp == 5000
		and log == ["absorbed %d 20" % MAGIC, "absorbed %d 20" % MAGIC, "layer %d 2" % MAGIC],
		"LAYERED HIT SHIELD: 3 layers of 2 hits - two magic hits use the outer layer up: shield_layer_broken says 2 are left and the next layer starts with its full 2 hits")
	var listed := player.statuses()
	_check(listed.size() == 1 and str(_status_at(listed, 0, "name", "")) == "Magic Shield" and int(_status_at(listed, 0, "hits")) == 2 and int(_status_at(listed, 0, "hits_total")) == 2
		and int(_status_at(listed, 0, "layers")) == 2 and int(_status_at(listed, 0, "layers_total")) == 3 and _status_at(listed, 0, "amount") == -1
		and is_equal_approx(float(_status_at(listed, 0, "left")), 10.0) and _status_at(listed, 0, "color", Color.BLACK) == CharacterDB.SHIELD_COLORS[MAGIC],
		"HIT SHIELD STATUS: statuses() lists a hit shield with the hits left on this layer out of the layer's count, the layers left out of the total, its time and color - and no amount")
	hit_m.call()
	_check(int(_shield_stat(player, MAGIC, "hits")) == 1 and int(_shield_stat(player, MAGIC, "layers")) == 2 and log.size() == 4, "LAYERED HIT SHIELD: the third hit only eats into the second layer")
	hit_m.call()
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "hits")) == 2 and int(_shield_stat(player, MAGIC, "layers")) == 1 and log.size() == 6 and str(log[5]) == "layer %d 1" % MAGIC,
		"LAYERED HIT SHIELD: the fourth hit breaks the second layer - one left, again starting full")
	hit_m.call()
	hit_m.call()
	_check(not player.has_shield(MAGIC) and player.shields.is_empty() and log.size() == 9 and str(log[8]) == "broken %d" % MAGIC and player.hp == 5000,
		"LAYERED HIT SHIELD: the sixth hit breaks the last layer - shield_broken, the shield is gone")
	hit_m.call()
	_check(player.hp == 4980 and log.size() == 9, "LAYERED HIT SHIELD: the seventh hit is an ordinary one")
	calm.call()
	exact.call()

	# ---- 时间: 到点整个护盾没(不管还剩几层), 自己没的不发信号
	player.gain_shield(MAGIC, 1.0, -1.0, 2, 3)
	log.clear()
	player._tick_shields(2.0)
	_check(not player.has_shield(MAGIC) and log.is_empty(), "LAYERED SHIELD TIME: when the time is up the whole shield is gone, layers and all - by itself, nothing reported")

	# ---- 再挂(同一种按次数的): 时间和层数取大的, 这一层剩的次数取大的(补回满的); 小的不改; 层数被吃掉一层之后再挂补回来
	player.gain_shield(MAGIC, 5.0, -1.0, 3, 2)
	hit_m.call()
	player.gain_shield(MAGIC, 12.0, -1.0, 3, 2)
	_check(int(_shield_stat(player, MAGIC, "hits")) == 3 and int(_shield_stat(player, MAGIC, "layers")) == 2 and is_equal_approx(_shield_stat(player, MAGIC, "left"), 12.0)
		and is_equal_approx(_shield_stat(player, MAGIC, "total"), 12.0), "SHIELD AGAIN: the same hit shield put up again fills the hits back to what it gives and stretches the time")
	player.gain_shield(MAGIC, 3.0, -1.0, 1, 1)
	_check(int(_shield_stat(player, MAGIC, "hits")) == 3 and int(_shield_stat(player, MAGIC, "hits_total")) == 3 and int(_shield_stat(player, MAGIC, "layers")) == 2
		and is_equal_approx(_shield_stat(player, MAGIC, "left"), 12.0), "SHIELD AGAIN: a smaller one (1 hit, 1 layer, shorter) changes nothing")
	hit_m.call()
	player.gain_shield(MAGIC, 5.0, -1.0, 1, 1)
	_check(int(_shield_stat(player, MAGIC, "layers")) == 2 and int(_shield_stat(player, MAGIC, "hits")) == 2 and int(_shield_stat(player, MAGIC, "hits_total")) == 3,
		"SHIELD AGAIN: one hit off the outer layer, then a smaller one put up again - the two hits left stay two, the total is not cut")
	hit_m.call()
	hit_m.call()
	_check(int(_shield_stat(player, MAGIC, "layers")) == 1 and int(_shield_stat(player, MAGIC, "hits")) == 3, "SHIELD AGAIN: setup - two more hits broke the outer layer, one is left, starting full")
	player.gain_shield(MAGIC, 5.0, -1.0, 1, 2)
	_check(int(_shield_stat(player, MAGIC, "layers")) == 2 and int(_shield_stat(player, MAGIC, "hits")) == 3 and int(_shield_stat(player, MAGIC, "hits_total")) == 3
		and int(_shield_stat(player, MAGIC, "layers_total")) == 2 and is_equal_approx(_shield_stat(player, MAGIC, "left"), 12.0),
		"SHIELD AGAIN: the layers come back (the bigger count wins); what is left on the layer is not cut down to the smaller count")
	player.gain_shield(MAGIC, 5.0, -1.0, 5, 1)
	_check(int(_shield_stat(player, MAGIC, "layers")) == 2 and int(_shield_stat(player, MAGIC, "hits")) == 5 and int(_shield_stat(player, MAGIC, "hits_total")) == 5,
		"SHIELD AGAIN: more hits a layer win, the layers stay at the bigger count")

	# ---- 换了种类(按盾值 <-> 按次数): 上限整份换成新给的那一种, 层数照旧取大的
	player.shields.clear()
	player.gain_shield(PHYSICAL, 10.0, 10, -1, 3)
	player.take_hit(dummy, Hitbox.new(dummy, ten))
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "layers")) == 2 and int(_shield_stat(player, PHYSICAL, "amount")) == 10, "SHIELD SWITCH: setup - a 3-layer amount shield of 10 lost one layer to a 10-damage hit")
	player.gain_shield(PHYSICAL, 10.0, -1.0, 2, 1)
	_check(player.has_shield(PHYSICAL) and _shield_stat(player, PHYSICAL, "amount") == -1.0 and int(_shield_stat(player, PHYSICAL, "hits")) == 2
		and int(_shield_stat(player, PHYSICAL, "hits_total")) == 2 and int(_shield_stat(player, PHYSICAL, "layers")) == 2 and int(_shield_stat(player, PHYSICAL, "layers_total")) == 3,
		"SHIELD SWITCH: an amount shield put up again as a hit shield turns into one - the hits are the new ones, the layers stay")
	hit_p.call()
	_check(int(_shield_stat(player, PHYSICAL, "hits")) == 1, "SHIELD SWITCH: it works as a hit shield now")
	player.gain_shield(PHYSICAL, 10.0, 50, -1, 1)
	_check(_shield_stat(player, PHYSICAL, "amount") == 50 and int(_shield_stat(player, PHYSICAL, "amount_total")) == 50 and _shield_stat(player, PHYSICAL, "hits") == -1.0
		and int(_shield_stat(player, PHYSICAL, "layers")) == 2, "SHIELD SWITCH: and back - an amount put up over a hit shield makes it an amount shield again, the layers still there")

	# ---- 多层(按盾值): 每一层自己一份盾值; 这一层扣完就碎, 多出来的伤害落到下一层上接着扣(最后一层多出来的才掉血); 一下打穿好几层的只报最后的结果
	exact.call()
	player.shields.clear()
	player.gain_shield(PHYSICAL, 10.0, 100, -1, 3)
	log.clear()
	lost = player.take_hit(dummy, Hitbox.new(dummy, mid))
	_check(lost == 0 and player.hp == 5000 and player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 50 and int(_shield_stat(player, PHYSICAL, "layers")) == 2
		and log == ["absorbed %d 150" % PHYSICAL, "layer %d 2" % PHYSICAL] and player.state == Entity.State.IDLE,
		"LAYERED AMOUNT SHIELD: 3 layers of 100 - a 150 hit uses the outer layer up and 50 lands on the next one: no HP lost, one absorb of 150 reported, then the layer break")
	lost = hit_p.call()
	_check(lost == 0 and int(_shield_stat(player, PHYSICAL, "amount")) == 30 and int(_shield_stat(player, PHYSICAL, "layers")) == 2 and log.size() == 3, "LAYERED AMOUNT SHIELD: the next hit only eats into the second layer")
	lost = player.take_hit(dummy, Hitbox.new(dummy, mid))
	_check(lost == 20 and player.hp == 4980 and not player.has_shield(PHYSICAL) and log.size() == 5 and str(log[3]) == "absorbed %d 130" % PHYSICAL and str(log[4]) == "broken %d" % PHYSICAL
		and player.state == Entity.State.IDLE,
		"LAYERED AMOUNT SHIELD: a hit that gets through two layers at once - 30 of the second, 100 of the third, 20 cost HP - reports one absorb and only the final result: the shield is broken")
	exact.call()
	player.shields.clear()
	player.gain_shield(PHYSICAL, 10.0, 100, -1, 3)
	log.clear()
	lost = player.take_hit(dummy, Hitbox.new(dummy, huge_phys))
	_check(lost == 700 and player.hp == 4300 and not player.has_shield(PHYSICAL) and log == ["absorbed %d 300" % PHYSICAL, "broken %d" % PHYSICAL]
		and player.state == Entity.State.IDLE and player.hitstop == 0.0,
		"LAYERED AMOUNT SHIELD: a 1000 hit goes through all three layers - 300 absorbed, 700 cost HP, shield_broken alone (no layer report), and no flinch on the way")
	player.shields.clear()
	player.gain_shield(PHYSICAL, 10.0, 100, -1, 2)
	log.clear()
	lost = player.take_hit(dummy, Hitbox.new(dummy, flat))
	_check(lost == 0 and int(_shield_stat(player, PHYSICAL, "amount")) == 100 and int(_shield_stat(player, PHYSICAL, "layers")) == 1
		and log == ["absorbed %d 100" % PHYSICAL, "layer %d 1" % PHYSICAL], "LAYERED AMOUNT SHIELD: a hit exactly the layer's amount uses the layer up and the next one starts full")
	lost = player.take_hit(dummy, Hitbox.new(dummy, flat))
	_check(lost == 0 and not player.has_shield(PHYSICAL) and log.size() == 4 and str(log[3]) == "broken %d" % PHYSICAL, "LAYERED AMOUNT SHIELD: ...and the same again on the last layer breaks the shield")
	var amount_status := {"name": "Physical Shield", "color": Color.WHITE, "left": -1.0, "total": -1.0, "control": false, "amount": 30, "amount_total": 100, "layers": 2, "layers_total": 3}
	_check(_shield_stat(player, PHYSICAL, "amount") == -1.0 and StatusIcons.corner_text(amount_status) == "30" and StatusIcons.layers_text(amount_status) == "2",
		"LAYERED AMOUNT SHIELD: nothing left on the player; a layered amount status shows the amount left on this layer and the layers left")
	exact.call()

	# ---- 陷阱算物理伤害: 物理的按次数护盾挡下它、耗一次; 魔法的不耗
	TrapDB.ensure_loaded()
	var trap: Trap = TrapDB.spawn("spike_trap")
	player.shields.clear()
	player.gain_shield(PHYSICAL, 5.0, -1.0, 2)
	var trap_full := trap.damage_on(player)
	var trap_lost := player.take_trap_hit(trap)
	_check(trap_full == 10 and trap_lost == 0 and player.hp == 5000 and int(_shield_stat(player, PHYSICAL, "hits")) == 1 and player.state == Entity.State.IDLE,
		"TRAP vs HIT SHIELD: a spike trap's hit (10) is physical damage - a physical hit shield blocks it and loses one hit, no flinch")
	trap_lost = player.take_trap_hit(trap)
	_check(trap_lost == 0 and not player.has_shield(PHYSICAL) and player.state == Entity.State.IDLE, "TRAP vs HIT SHIELD: the second trap hit uses it up")
	player.gain_shield(MAGIC, 5.0, -1.0, 2)
	trap_lost = player.take_trap_hit(trap)
	_check(trap_lost == 10 and player.hp == 4990 and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "hits")) == 2, "TRAP vs HIT SHIELD: a magic hit shield leaves a trap alone - full damage, no hit comes off")
	calm.call()
	trap.free()
	exact.call()

	# ---- 来源: 增益药水(effect.buff 里按次数的盾, 2 层 x 3 下): 全满的时候再喝一瓶没效果; 次数被打掉过 / 层被打掉过再喝补回来; 换了一种盾的药水不白喝
	player.shields.clear()
	var tonic := _make_potion("t_hit_tonic", {"buff": {"name": "Hit Tonic", "time": 30.0, "stats": {}, "armor": false, "shield": [_ward_hits(MAGIC, 3, 2)]}})
	player.inventory.add(tonic, 3)
	var drink := func() -> bool:
		return player.use_consumable(_ref_of(player.inventory, "t_hit_tonic"))
	_check(not player.has_shield(MAGIC) and drink.call() and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "hits")) == 3 and int(_shield_stat(player, MAGIC, "layers")) == 2
		and player.inventory.count_of("t_hit_tonic") == 2 and player.buffs().has("t_hit_tonic"),
		"SHIELD POTION: a tonic whose buff carries a 2-layer, 3-hit shield puts it up and uses up one bottle")
	_check(not drink.call() and player.inventory.count_of("t_hit_tonic") == 2 and int(_shield_stat(player, MAGIC, "hits")) == 3, "SHIELD POTION: another while the shield is full does nothing and is not used up")
	hit_m.call()
	_check(drink.call() and int(_shield_stat(player, MAGIC, "hits")) == 3 and int(_shield_stat(player, MAGIC, "layers")) == 2 and player.inventory.count_of("t_hit_tonic") == 1,
		"SHIELD POTION: once a hit came off, a bottle fills it back and is used up")
	for i in 4:
		hit_m.call()
	_check(int(_shield_stat(player, MAGIC, "layers")) == 1 and int(_shield_stat(player, MAGIC, "hits")) == 2 and drink.call()
		and int(_shield_stat(player, MAGIC, "layers")) == 2 and int(_shield_stat(player, MAGIC, "hits")) == 3 and player.inventory.count_of("t_hit_tonic") == 0,
		"SHIELD POTION: with a layer gone, a bottle is not wasted either - the layers come back")
	var amount_tonic := _make_potion("t_amount_tonic", {"buff": {"name": "Amount Tonic", "time": 30.0, "stats": {}, "armor": false, "shield": [_ward(MAGIC, 50.0)]}})
	player.inventory.add(amount_tonic, 2)
	var drink_amount := func() -> bool:
		return player.use_consumable(_ref_of(player.inventory, "t_amount_tonic"))
	_check(drink_amount.call() and _shield_stat(player, MAGIC, "amount") == 50 and _shield_stat(player, MAGIC, "hits") == -1.0 and int(_shield_stat(player, MAGIC, "layers")) == 2
		and player.inventory.count_of("t_amount_tonic") == 1,
		"SHIELD POTION: a bottle of the other kind of shield is never wasted over a full one - the shield turns into its kind (the layers stay)")
	_check(not drink_amount.call() and player.inventory.count_of("t_amount_tonic") == 1, "SHIELD POTION: another of the same kind over the full shield does nothing")
	_check(not player.shield_run_down(MAGIC, 50.0) and player.shield_run_down(MAGIC, 60.0) and player.shield_run_down(MAGIC, -1.0, 3)
		and player.shield_run_down(PHYSICAL, 50.0) and player.shield_run_down(MAGIC, 50.0, -1, 3),
		"SHIELD RUN DOWN: a shield is below what is given only when it is of the other kind, has fewer layers, or has less on its current layer - or is not there")
	player.shields.clear()

	# ---- 来源: 怪物表里的一直带着的(apply_def): 没有时间; 放大只乘盾值, 次数 / 层数不动; 怪那一侧是同一个算法(人物打它)
	var md := MonsterDef.new()
	md.hp = 5000
	md.shields.assign([_ward_hits(PHYSICAL, 2, 3), _ward(MAGIC, 150.0)])
	dummy.apply_def(md)
	_check(dummy.has_shield(PHYSICAL) and dummy.has_shield(MAGIC) and int(_shield_stat(dummy, PHYSICAL, "hits")) == 2 and int(_shield_stat(dummy, PHYSICAL, "hits_total")) == 2
		and int(_shield_stat(dummy, PHYSICAL, "layers")) == 3 and int(_shield_stat(dummy, PHYSICAL, "layers_total")) == 3 and _shield_stat(dummy, PHYSICAL, "left") < 0.0
		and _shield_stat(dummy, PHYSICAL, "amount") == -1.0 and int(_shield_stat(dummy, MAGIC, "amount")) == 150 and int(_shield_stat(dummy, MAGIC, "layers")) == 1,
		"SHIELD FROM THE TABLE: a monster entry's 3-layer, 2-hit shield is on for good when its entry is applied, next to an ordinary amount one")
	dummy.scale_shields(2.0)
	_check(int(_shield_stat(dummy, MAGIC, "amount")) == 300 and int(_shield_stat(dummy, MAGIC, "amount_total")) == 300
		and int(_shield_stat(dummy, PHYSICAL, "hits")) == 2 and int(_shield_stat(dummy, PHYSICAL, "hits_total")) == 2 and int(_shield_stat(dummy, PHYSICAL, "layers")) == 3,
		"SHIELD FROM THE TABLE: scaling a monster's shields multiplies the amounts only - hits and layers are counts, they stay")
	dummy._tick_shields(100000.0)
	_check(dummy.has_shield(PHYSICAL) and dummy.has_shield(MAGIC), "SHIELD FROM THE TABLE: ...and they never run out by time")
	log.clear()
	player.facing = 1
	player.global_position = _at(main, Vector2(400.0, lane))
	await _step(1)
	exact.call()
	var d_lost := dummy.take_hit(player, Hitbox.new(player, phys))
	d_lost = dummy.take_hit(player, Hitbox.new(player, phys))
	_check(d_lost == 0 and dummy.hp == 5000 and dummy.has_shield(PHYSICAL) and int(_shield_stat(dummy, PHYSICAL, "layers")) == 2 and int(_shield_stat(dummy, PHYSICAL, "hits")) == 2
		and log.size() == 3 and str(log[2]) == "layer %d 2" % PHYSICAL and dummy.state == Entity.State.IDLE,
		"LAYERED HIT SHIELD (monster): the player's two physical hits use the outer layer of the monster's shield - reported with 2 layers left, the next one full, no flinch (super armor)")
	var dlisted := dummy.statuses()
	_check(dlisted.size() == 2 and int(_status_at(dlisted, 0, "hits")) == 2 and int(_status_at(dlisted, 0, "hits_total")) == 2 and int(_status_at(dlisted, 0, "layers")) == 2
		and int(_status_at(dlisted, 0, "layers_total")) == 3 and _status_at(dlisted, 0, "amount") == -1 and float(_status_at(dlisted, 0, "left")) < 0.0
		and int(_status_at(dlisted, 1, "amount")) == 300 and int(_status_at(dlisted, 1, "layers")) == 1 and _status_at(dlisted, 1, "hits") == -1,
		"SHIELD FROM THE TABLE: statuses() lists the hit shield with its hits and layers (no time, no amount) and the amount shield with its amount and one layer")
	player.hitstop = 0.0
	var plain := MonsterDef.new()
	plain.hp = 5000
	dummy.apply_def(plain)
	_check(dummy.shields.is_empty(), "SHIELD FROM THE TABLE: applying an entry without shields leaves the monster without any")
	var room := _room(main)
	var scaled: Monster = MonsterDB.spawn("slime")
	scaled.gain_shield(MAGIC, Entity.SHIELD_FOREVER, -1.0, 2, 2)
	var saved_level: int = room.level
	var saved_diff: GameData.DifficultyDef = room.difficulty
	room.level = 5
	var hard := GameData.DifficultyDef.new()
	hard.hp = 2.0
	hard.damage = 1.5
	room.difficulty = hard
	room._scale_monster(scaled)
	_check(scaled.has_shield(MAGIC) and int(_shield_stat(scaled, MAGIC, "hits")) == 2 and int(_shield_stat(scaled, MAGIC, "layers")) == 2,
		"SHIELD FROM THE TABLE: a dungeon scaling the monster leaves a hit shield's counts alone")
	room.level = saved_level
	room.difficulty = saved_diff
	scaled.free()

	# ---- 来源: 增益技能(hits 按等级涨 [2, 1]、层数按等级涨 [2, 1]): 2 级是 3 下 x 3 层; 被打碎的再放一次补回来; 增益到点护盾跟着没
	_use_skills(_shield_hits_skills({"kind": "physical", "hits": [2, 1], "layers": [2, 1]}, "magic"))
	_check(SkillDB.errors.is_empty() and _shields_text(SkillDB.skill("war_cry").shields) == "0:2 hitsx2" and _shields_text(SkillDB.skill("v_ward").shields) == "1:100",
		"SHIELD SKILL: setup - War Cry with a hit shield whose hit count and layer count grow per rank, and a shield-only buff, read without complaints")
	var book := player.skills
	book.add_sp(1000)
	book.learn("war_cry", 1)
	book.learn("war_cry", 1)
	book.set_slot(0, "war_cry")
	player.mp = float(player.max_mp)
	player.try_cast(0)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(2)
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "hits")) == 3 and int(_shield_stat(player, PHYSICAL, "hits_total")) == 3
		and int(_shield_stat(player, PHYSICAL, "layers")) == 3 and int(_shield_stat(player, PHYSICAL, "layers_total")) == 3 and _shield_stat(player, PHYSICAL, "left") > 10.0
		and is_equal_approx(_shield_stat(player, PHYSICAL, "left"), float(player.buffs()["war_cry"]["left"])),
		"SHIELD SKILL: casting War Cry at rank 2 puts up its shield - 3 hits on each of 3 layers, both counts as they read at rank 2 - for as long as the buff")
	for i in 9:
		if player.has_shield(PHYSICAL):
			player.take_hit(dummy, Hitbox.new(dummy, phys))
	_check(not player.has_shield(PHYSICAL) and player.buffs().has("war_cry"), "SHIELD SKILL: nine hits use the shield up while the buff itself is still on")
	player._tick_buffs(1.0)
	player._tick_shields(1.0)
	book.reset_cooldowns()
	player.mp = float(player.max_mp)
	player.try_cast(0)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(2)
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "hits")) == 3 and int(_shield_stat(player, PHYSICAL, "layers")) == 3 and _shield_stat(player, PHYSICAL, "left") > 10.0,
		"SHIELD SKILL: casting it again brings the used-up shield back, full, and refreshes its time with the buff")
	player._tick_buffs(11.0)
	player._tick_shields(11.0)
	_check(not player.has_shield(PHYSICAL) and not player.buffs().has("war_cry"), "SHIELD SKILL: when the buff runs out its shield goes with it")
	player.gain_shield(MAGIC, 5.0, -1.0, 2, 2)
	player.die()
	_check(player.is_dead() and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "layers")) == 2, "HIT SHIELD: dying does not drop a shield - it goes with the buff")
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and not SkillDB.has("v_ward") and SkillDB.skill("war_cry").shields.is_empty(), "SHIELD SKILL: the real skill table is back after the test one")

# ---------------------------------------------------------------- 按次数的盾 / 多层盾(任务 80): 界面
## 人物的状态条(按次数的图标按还剩几下填、角上写它, 多层的左上角写层数)、飘字(挡下的那一下 / 碎了一层 / 碎了)、怪物头顶悬停(次数 / 层数 / 秒数)、
## 增益技能提示框里护盾的那几行(按等级带括号)、中文
func _test_shield_hits_ui() -> void:
	var PHYSICAL: int = CharacterDB.Shield.PHYSICAL
	var MAGIC: int = CharacterDB.Shield.MAGIC
	_use_skills(_shield_hits_skills({"kind": "physical", "amount": [300, 40], "layers": [2, 1]}, {"kind": "magic", "hits": [3, 1], "layers": 2}))
	_check(SkillDB.errors.is_empty(), "SHIELD HITS UI: setup - the skill table with a layered amount shield and a layered hit shield reads without complaints")
	var main := await _spawn_main()
	var player := _player(main)
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var battle: BattleSpace = main.get_node("Battle")
	_pacify(main)
	await _mouse_move(Vector2(-200.0, -200.0))
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	player.max_hp = 5000
	player.hp = 5000
	var book := player.skills
	book.add_sp(1000)
	var strip = skills_ui._buff_strip
	var cast := func(slot: int) -> void:
		player.mp = float(player.max_mp)
		player.try_cast(slot)
		await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
		await _step(2)

	# ---- 状态条: 增益图标的后面两种护盾; 按次数的图标按这一层还剩几下填、角上写它; 多层的层数在(layers / layers_total)
	book.learn("war_cry", 1)
	book.set_slot(0, "war_cry")
	await cast.call(0)
	book.learn("v_ward", 1)
	book.set_slot(1, "v_ward")
	await cast.call(1)
	var hp0: int = player.hp
	var listed: Array = strip.statuses
	_check(listed.size() == 2 and str(_status_at(listed, 0, "name", "")) == "Physical Shield" and str(_status_at(listed, 1, "name", "")) == "Magic Shield"
		and int(_status_at(listed, 0, "amount")) == 300 and int(_status_at(listed, 0, "layers")) == 2 and int(_status_at(listed, 0, "layers_total")) == 2 and _status_at(listed, 0, "hits") == -1
		and int(_status_at(listed, 1, "hits")) == 3 and int(_status_at(listed, 1, "hits_total")) == 3 and int(_status_at(listed, 1, "layers")) == 2 and int(_status_at(listed, 1, "layers_total")) == 2
		and _status_at(listed, 1, "amount") == -1 and _status_at(listed, 1, "color", Color.BLACK) == CharacterDB.SHIELD_COLORS[MAGIC],
		"SHIELD HITS UI: the status strip above the inventory lists the layered amount shield (amount, layers, no hits) and the layered hit shield (hits, layers, no amount)")
	_check(StatusIcons.fill_of(_status_row(listed, 1)) == 1.0 and StatusIcons.corner_text(_status_row(listed, 1)) == "3" and StatusIcons.layers_text(_status_row(listed, 1)) == "2"
		and StatusIcons.corner_text(_status_row(listed, 0)) == "300" and StatusIcons.layers_text(_status_row(listed, 0)) == "2" and StatusIcons.time_text(_status_row(listed, 1)) != "",
		"SHIELD HITS UI: each shield's icon is filled and its corner shows what is left on the layer (hits or amount); a layered shield shows the layers left (the seconds are on the buff's own icon)")
	var single := {"name": "Magic Shield", "color": Color.WHITE, "left": 5.0, "total": 10.0, "control": false, "hits": 1, "hits_total": 4, "layers": 1, "layers_total": 1}
	_check(StatusIcons.fill_of(single) == 0.25 and StatusIcons.corner_text(single) == "1" and StatusIcons.layers_text(single) == "" and StatusIcons.layers_text({"left": 1.0, "total": 2.0}) == ""
		and not StatusIcons.is_shield({"left": 1.0, "total": 2.0}) and StatusIcons.is_shield(single),
		"SHIELD HITS UI: a single-layer hit shield fills by the hits left out of the layer's count and writes no layer count; other statuses are not shields")

	# ---- 挨一下: 次数少了、图标跟着短、角上写 2, 头顶飘白的 -伤害, HP 不掉, 物理护盾不动; 第二下碎了一层: 飘一句还剩几层, 下一层从满的开始
	var dummy := _spawn_monster(main, "slime", Vector2(700.0, lane))
	dummy.max_hp = 50000
	dummy.hp = 50000
	dummy.facing = -1
	await _step(2)
	var magic_hit := AttackDef.make({"damage": 500, "magic": true, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 400.0, 80.0)})
	var zap := func() -> void:
		dummy.hitstop = 0.0
		battle._resolve([Hitbox.new(dummy, magic_hit)], player.arena, true)
		await _step(1)
	var zap_damage := _damage(dummy, player, magic_hit)
	await zap.call()
	listed = strip.statuses
	var taken_float := _floating_node(main, "-%d" % zap_damage)
	_check(player.hp == hp0 and int(_status_at(listed, 1, "hits")) == 2 and int(_status_at(listed, 1, "layers")) == 2 and is_equal_approx(StatusIcons.fill_of(_status_row(listed, 1)), 2.0 / 3.0)
		and StatusIcons.corner_text(_status_row(listed, 1)) == "2" and int(_status_at(listed, 0, "amount")) == 300 and taken_float != null and taken_float.digits == DigitDB.SHIELD,
		"SHIELD HITS UI: a magic hit comes off the hit shield's count - the icon is filled to match, the corner shows 2, the absorbed damage floats as the white digit set; HP and the physical shield are untouched")
	await zap.call()
	listed = strip.statuses
	_check(player.hp == hp0 and not _floating(main, "Magic Shield: a layer broke  ·  1 left") and int(_status_at(listed, 1, "hits")) == 1 and int(_status_at(listed, 1, "layers")) == 2
		and is_equal_approx(StatusIcons.fill_of(_status_row(listed, 1)), 1.0 / 3.0) and StatusIcons.corner_text(_status_row(listed, 1)) == "1",
		"SHIELD HITS UI: a second hit only eats into the layer - one hit left, the icon a third full")
	await zap.call()
	listed = strip.statuses
	_check(player.hp == hp0 and _floating(main, "Magic Shield: a layer broke  ·  1 left") and not _floating(main, "Magic Shield broken")
		and int(_status_at(listed, 1, "hits")) == 3 and int(_status_at(listed, 1, "layers")) == 1 and StatusIcons.fill_of(_status_row(listed, 1)) == 1.0
		and StatusIcons.corner_text(_status_row(listed, 1)) == "3" and StatusIcons.layers_text(_status_row(listed, 1)) == "1",
		"SHIELD HITS UI: the third hit uses the layer up - 'a layer broke · 1 left' floats above the head; the next layer starts full - the icon fills again, the corner shows 3, one layer left")
	for i in 3:
		await zap.call()
	_check(_floating(main, "Magic Shield: a layer broke  ·  1 left") and _floating(main, "Magic Shield broken") and strip.statuses.size() == 1
		and str(_status_at(strip.statuses, 0, "name", "")) == "Physical Shield" and player.hp == hp0 and player.has_shield(PHYSICAL),
		"SHIELD HITS UI: three more hits break the last layer - 'Magic Shield broken' floats and the hit shield's icon leaves the strip; the physical shield stays")
	dummy.hitstop = 0.0

	# ---- 怪物头顶: 一直带着的按次数的盾写次数 + 层数(没有秒数), 从没挨过打的怪也显示; 定时的按盾值的多层盾带秒数; 中文
	dummy.gain_shield(MAGIC, Entity.SHIELD_FOREVER, -1.0, 2, 2)
	await _step(2)
	_check(dummy.tag.visible and dummy.tag.status_text() == "Magic Shield 2 hits x2", "SHIELD HITS UI: a monster with a 2-layer hit shield for good shows its name, hits and layers, no seconds")
	dummy.gain_shield(PHYSICAL, 5.0, 400, -1, 3)
	await _step(2)
	_check(dummy.tag.status_text() == "Magic Shield 2 hits x2  ·  Physical Shield 400 x3 (5 s)", "SHIELD HITS UI: a timed layered amount shield shows its amount, its layers and the seconds, after the one for good")

	# ---- 提示框: 按次数的 / 多层的那几行(括号里是下一级)
	await _mouse_move(Vector2(-200.0, -200.0))
	await _press("toggle_skills")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("v_ward").get_global_rect().get_center())
	await _step(2)
	var rows := _tooltip_rows(skills_ui)
	_check(rows.get("Magic Shield") == "Blocks 3  (4) magic hits  ·  2 layers  ·  no control / debuff from magic hits  ·  no magic damage over time" and rows.get("Duration") == "8 s  (8 s)",
		"SHIELD HITS UI: the tooltip of a hit-shield buff says how many hits it blocks at this rank (the next in brackets) and how many layers  %s" % str(rows))
	await _mouse_move(skills_ui.tree_slot("war_cry").get_global_rect().get_center())
	await _step(2)
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Physical Shield") == "Absorbs 300  (340) physical damage  ·  2  (3) layers  ·  Super Armor", "SHIELD LAYERS UI: the tooltip of a layered amount shield says amount and layers, each with the next rank in brackets  %s" % str(rows))
	await _press("switch_language")
	await _step(3)
	rows = _tooltip_rows(skills_ui)
	_check(I18n.current() == "zh_CN" and rows.get("物理护盾") == "吸收 300  (340) 点物理伤害  ·  2  (3) 层  ·  霸体"
		and dummy.tag.status_text() == "魔法护盾 2 次 ×2  ·  物理护盾 400 ×3 (5 秒)" and not rows.has("Physical Shield"),
		"SHIELD HITS UI: after F2 the names above the monster and the tooltip's shield row are in Chinese  %s" % str(rows))
	await _press("switch_language")
	await _step(3)
	_check(I18n.current() == "en" and dummy.tag.status_text() == "Magic Shield 2 hits x2  ·  Physical Shield 400 x3 (5 s)", "SHIELD HITS UI: ...and back in English")
	await _mouse_move(Vector2(-200.0, -200.0))
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and not SkillDB.has("v_ward"), "SHIELD HITS UI: the real skill table is back after the test one")

	# ---- 截图脚本要能编译: 整套测试只有这一份读它——合并两个任务的改动时它被手解坏过(默认的那一支丢了 `_:` 和右括号), 整套测试照样全绿、截图一张都拍不了
	var capture_broken: String = _capture_compiles()
	_check(capture_broken == "", "CAPTURE SCRIPT: tests/capture.gd, capture_base.gd and every file under tests/shots/ compile - the screenshot suite needs them (a merge that breaks one is caught here, not at the next capture)")

## 测试里现搭的一个常驻来源的护盾(装备 / 被动 / 特性的 shield, 任务 81): amount 是每一层的盾值(hits > 0 的改成按次数的: 每一层挡 hits 下)、layers 层数、
## time 挂上之后持续几秒(0 = 没有时间限制)、cooldown 没了之后几秒内不再挂(0 = 不自己回来)、on_hit 挨了一下才挂; 每一级都一样
func _kept(kind: int, amount: int, layers := 1, time := 0.0, cooldown := 0.0, on_hit := false, hits := 0) -> CharacterDB.ShieldSpec:
	var s := CharacterDB.ShieldSpec.new()
	s.kind = kind
	s.amount = CharacterDB._fixed(float(amount))
	s.hits = CharacterDB._fixed(float(hits)) if hits > 0 else null
	s.layers = CharacterDB._fixed(float(layers))
	s.time = time
	s.cooldown = cooldown
	s.on_hit = on_hit
	return s

## 一串护盾的 time / cooldown / on_hit 写成一串字(比较用): "0/0/0" = 没有时间限制、没有冷却、不是挨打才挂; 几个的用 ; 隔开
func _life_text(list: Array) -> String:
	var parts: PackedStringArray = []
	for s in list:
		parts.append("%s/%s/%d" % [CharacterDB._shown(s.time), CharacterDB._shown(s.cooldown), 1 if s.on_hit else 0])
	return ";".join(parts)

## 真的道具表 + 几件带护盾的探针装备(只在内存里, 不写盘)。读档按 id 从表里找道具, 所以规则 / 界面的测试都从这里拿:
##   v_stone_coat  上衣  物理护盾 100(没有时间限制、没有冷却)      v_other_coat  上衣  同上(另一件: 另一个来源)
##   v_big_coat    上衣  物理护盾 300 x 2 层                        v_worn_coat   上衣  魔法护盾 200, 会磨损(20 耐久)
##   v_cool_ring   戒指  魔法护盾 100, 冷却 5 秒                    v_timed_ring  戒指  魔法护盾 100, 4 秒
##   v_cycle_ring  戒指  魔法护盾 100, 4 秒、冷却 2 秒              v_small_ring  戒指  魔法护盾 60
##   v_ward_ring   戒指  魔法护盾 120, 3 秒、冷却 30 秒、挨打才挂(DNF 手游那一种)
##   v_plain_ring  戒指  魔法护盾 100(没有时间限制)                 v_ward_only   戒指  只有护盾、没有属性: 物理护盾 2 下 x 2 层
##   v_plain_coat  上衣  物理护盾 100(重算 / 死了那一节用: 前面的大衣碎过了, 同一个来源穿回来不是新的)   v_fresh_coat  上衣  物理护盾 300 x 2 层(读档那一节用)
## 用完 ItemDB._reset() 再 ensure_loaded() 读回真的
func _shield_gear_items() -> Dictionary:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	d["items"].append_array([
		{"id": "v_stone_coat", "name": "V Stone Coat", "type": "equipment", "slot": "top", "level": 1, "rarity": "common", "icon": "res://icon.svg", "shield": {"kind": "physical", "amount": 100}},
		{"id": "v_other_coat", "name": "V Other Coat", "type": "equipment", "slot": "top", "level": 1, "rarity": "common", "icon": "res://icon.svg", "shield": {"kind": "physical", "amount": 100}},
		{"id": "v_big_coat", "name": "V Big Coat", "type": "equipment", "slot": "top", "level": 1, "rarity": "common", "icon": "res://icon.svg", "shield": {"kind": "physical", "amount": 300, "layers": 2}},
		{"id": "v_worn_coat", "name": "V Worn Coat", "type": "equipment", "slot": "top", "level": 1, "rarity": "common", "icon": "res://icon.svg", "durability": 20, "shield": {"kind": "magic", "amount": 200}},
		{"id": "v_cool_ring", "name": "V Cool Ring", "type": "equipment", "slot": "ring", "level": 1, "rarity": "common", "icon": "res://icon.svg", "shield": {"kind": "magic", "amount": 100, "cooldown": 5}},
		{"id": "v_timed_ring", "name": "V Timed Ring", "type": "equipment", "slot": "ring", "level": 1, "rarity": "common", "icon": "res://icon.svg", "shield": {"kind": "magic", "amount": 100, "time": 4}},
		{"id": "v_cycle_ring", "name": "V Cycle Ring", "type": "equipment", "slot": "ring", "level": 1, "rarity": "common", "icon": "res://icon.svg", "shield": {"kind": "magic", "amount": 100, "time": 4, "cooldown": 2}},
		{"id": "v_small_ring", "name": "V Small Ring", "type": "equipment", "slot": "ring", "level": 1, "rarity": "common", "icon": "res://icon.svg", "shield": {"kind": "magic", "amount": 60}},
		{"id": "v_ward_ring", "name": "V Ward Ring", "type": "equipment", "slot": "ring", "level": 1, "rarity": "common", "icon": "res://icon.svg", "shield": {"kind": "magic", "amount": 120, "time": 3, "cooldown": 30, "on": "hit"}},
		{"id": "v_plain_ring", "name": "V Plain Ring", "type": "equipment", "slot": "ring", "level": 1, "rarity": "common", "icon": "res://icon.svg", "shield": {"kind": "magic", "amount": 100}},
		{"id": "v_ward_only", "name": "V Ward Only", "type": "equipment", "slot": "ring", "level": 1, "rarity": "common", "icon": "res://icon.svg", "shield": {"kind": "physical", "hits": 2, "layers": 2}},
		{"id": "v_plain_coat", "name": "V Plain Coat", "type": "equipment", "slot": "top", "level": 1, "rarity": "common", "icon": "res://icon.svg", "shield": {"kind": "physical", "amount": 100}},
		{"id": "v_fresh_coat", "name": "V Fresh Coat", "type": "equipment", "slot": "top", "level": 1, "rarity": "common", "icon": "res://icon.svg", "shield": {"kind": "physical", "amount": 300, "layers": 2}},
	])
	return d

## 把上面那一份喂给 ItemDB 重读一遍(同 _use_skills)
func _use_shield_gear() -> void:
	ItemDB.ensure_loaded()
	ItemDB._reset()
	ItemDB._parse(_shield_gear_items())
	ItemDB._loaded = true

## 一份改过的技能表(常驻护盾的规则 / 界面测试用): Second Wind 的格子换成被动 v_skin(盾值 [100, 50], 8 秒、冷却 4 秒, 另带属性加成), 右下角空着的两个格子
## 放只带魔法护盾的增益 v_ward(盾值 100, 8 秒)和被动 v_skin_hits([2, 1] 下 x 2 层, 冷却 6 秒, 没有属性加成)。用完 SkillDB._reset() 再 ensure_loaded()
func _shield_source_skills() -> Dictionary:
	var sd: Dictionary = preload("res://tests/skill_fixture.gd").with_probe_space()
	var list: Array = []
	for s: Dictionary in sd["skills"]:
		if str(s["id"]) == "second_wind":
			list.append({"id": "v_skin", "name": "V Stone Skin", "type": "passive", "desc": "Probe.", "max_rank": 3, "req_level": 1, "req_sp": 1, "requires": [], "pos": [4, 1], "icon": "res://icon.svg", "stats": {"def": 2},
				"shield": {"kind": "physical", "amount": [100, 50], "time": 8, "cooldown": 4}})
			continue
		list.append(s)
	list.append_array([
		{"id": "v_ward", "name": "V Ward", "type": "buff", "icon": "res://icon.svg", "pos": [4, 6], "mp": 5, "time": 8, "shield": "magic"},
		{"id": "v_skin_hits", "name": "V Ward Skin", "type": "passive", "desc": "Probe.", "max_rank": 3, "req_level": 1, "req_sp": 1, "requires": [], "pos": [4, 7], "icon": "res://icon.svg",
			"shield": {"kind": "magic", "hits": [2, 1], "layers": 2, "cooldown": 6}},
	])
	sd["skills"] = list
	return sd

## 一份改过的特性表(同上): v_guard(盾值 [80, 40], 5 秒、冷却 3 秒, 另带力量)、v_ward_only(只带按次数的盾: 3 下 x 2 层, 没有冷却)、v_layers(层数按级: [1, 1])。用完 TraitDB._reset() 再 ensure_loaded()
func _shield_source_traits() -> Dictionary:
	var td: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TraitDB.PATH))
	td["traits"].append_array([
		{"id": "v_guard", "name": "V Guard", "desc": "Probe.", "points": "qp", "max": 3, "cost": 1, "stats": {"str": 2}, "shield": {"kind": "physical", "amount": [80, 40], "time": 5, "cooldown": 3}},
		{"id": "v_ward_only", "name": "V Ward Only", "desc": "Probe.", "points": "tp", "max": 1, "cost": 1, "shield": {"kind": "magic", "hits": 3, "layers": 2}},
		{"id": "v_layers", "name": "V Layers", "desc": "Probe.", "points": "qp", "max": 3, "cost": 1, "shield": {"kind": "magic", "amount": 30, "layers": [1, 1]}},
	])
	return td

## 怪物招里增益段带护盾的探针(只在内存里, 不写盘): v_warden 三个增益技能(0 给自己上带 300 盾值 x 2 层物理护盾的增益, 6 秒, 霸体 / 1 给周围的同队上带 200 盾值
## 魔法护盾的增益, 4 秒 / 2 给周围的同队上只带护盾的增益(物理护盾 2 下 x 2 层), 3 秒), v_grunt 一只挨打的同队
func _shield_move_probes() -> Array:
	return [
		{"id": "v_warden", "name": "V Warden", "scene": "res://scenes/ogre.tscn", "hp": 600, "cost": 10, "move_speed": 0.0,
			"skills": [
				{"name": "V Stone Skin", "duration": 0.4, "cooldown": 1, "hits": [{"kind": "buff", "from": 0.2, "buff": {"name": "V Stone Skin", "time": 6.0, "stats": {"def": 20.0}, "armor": true, "shield": {"kind": "physical", "amount": 300, "layers": 2}}}]},
				{"name": "V Circle Ward", "duration": 0.4, "cooldown": 1, "hits": [{"kind": "buff", "from": 0.2, "target": "allies", "radius": [120, 40], "buff": {"name": "V Circle Ward", "time": 4.0, "stats": {"atk": 10.0}, "shield": {"kind": "magic", "amount": 200}}}]},
				{"name": "V Ward Word", "duration": 0.4, "cooldown": 1, "hits": [{"kind": "buff", "from": 0.2, "target": "allies", "radius": [120, 40], "buff": {"name": "V Ward Word", "time": 3.0, "shield": {"kind": "physical", "hits": 2, "layers": 2}}}]},
			]},
		{"id": "v_grunt", "name": "V Grunt", "scene": "res://scenes/slime.tscn", "hp": 200, "cost": 5, "move_speed": 0.0, "attack": {"box": [5, 0, 126, 71], "damage": 10}},
	]

## 真的怪物表 + 上面那几个探针(同 _use_trigger_probes)。用完 MonsterDB._reset() 再 ensure_loaded()
func _use_shield_move_probes() -> void:
	MonsterDB.ensure_loaded()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	data["monsters"].append_array(_shield_move_probes())
	MonsterDB._reset()
	MonsterDB._parse(data)
	MonsterDB._loaded = true

# ---------------------------------------------------------------- 护盾的别的来源(任务 81): 配置
## 常驻来源的护盾对象里多写的三个(time / cooldown / on)的读法和校验、装备 / 被动技能 / 特性 / 怪物招里增益段的 shield、提示框里的那几句(英文 / 中文)、
## 怪物招里增益段的盾值放大(只乘盾值、不碰怪物表)、真的表里一处都没写
func _test_shield_sources_config() -> void:
	var PHYSICAL: int = CharacterDB.Shield.PHYSICAL
	var MAGIC: int = CharacterDB.Shield.MAGIC
	CharacterDB.ensure_loaded()

	# ---- parse_shields 的 lasting: 常驻来源的护盾对象里能多写 time / cooldown / on; 别的来源写了是"不认识的字段"
	var errs: Array = []
	var amount_of := func(v, _where: String) -> SkillDef.Scaled:
		if not (v is int or v is float) or float(v) <= 0.0:
			return null
		return CharacterDB._fixed(float(v))
	var count_of := CharacterDB.count_value.bind(_collect(errs))
	var parse := func(v, lasting: bool) -> String:
		errs.clear()
		var specs: Array[CharacterDB.ShieldSpec] = CharacterDB.parse_shields(v, "X 的 shield", _collect(errs), amount_of, count_of, lasting)
		return "%s|%s|%d" % [_shields_text(specs), _life_text(specs), errs.size()]
	var unknown := "X 的 shield 里有不认识的字段 '%s'(可以用的是 [kind, amount, hits, layers])"
	_check(parse.call({"kind": "magic", "amount": 100, "time": 5}, false) == "1:100|0/0/0|1" and _first_err(errs) == unknown % "time"
		and parse.call({"kind": "magic", "amount": 100, "time": 5}, true) == "1:100|5/0/0|0",
		"LASTING KEYS: an ordinary shield (a buff's / a potion's / a monster's) may not carry time - an unknown field, reported once, the shield itself still reads; a lasting source's takes it (lasting = true)")
	parse.call({"kind": "magic", "amount": 100, "cooldown": 30, "on": "hit"}, false)
	var two_keys := str(errs)
	_check(two_keys == str([unknown % "cooldown", unknown % "on"]) and parse.call({"kind": "magic", "amount": 100, "time": 5, "cooldown": 30, "on": "hit"}, true) == "1:100|5/30/1|0"
		and parse.call({"kind": "physical", "hits": 2, "layers": 2, "time": 2.5, "cooldown": 0}, true) == "0:2 hitsx2|2.5/0/0|0"
		and parse.call(["magic", {"kind": "physical", "amount": 80, "time": 6}], true) == "1:100/0:80|0/0/0;6/0/0|0",
		"LASTING KEYS: ...nor cooldown or on - each its own report, the list of allowed keys being the four ordinary ones; a lasting shield reads all three (cooldown 0 is a value), a kind written as a bare string carries none")
	_check(parse.call(["magic", {"kind": "magic", "amount": 500, "time": 6}], true) == "1:100|0/0/0|0",
		"LASTING KEYS: a kind written twice in the array - a bare string and then an object - is kept once, the first as ever, and nothing is reported")
	_check(parse.call({"kind": "magic", "time": 0}, true) == "1:100|0/0/0|1" and _first_err(errs) == "X 的 shield 的 time 要是一个大于 0 的数(护盾挂上之后持续几秒; 不写 = 没有时间限制): '0'"
		and parse.call({"kind": "magic", "time": -2}, true) == "1:100|0/0/0|1" and parse.call({"kind": "magic", "time": "5"}, true) == "1:100|0/0/0|1" and parse.call({"kind": "magic", "time": true}, true) == "1:100|0/0/0|1",
		"LASTING KEYS: a time of 0, a negative one, a string or a boolean is reported once (whole numbers without '.0') and reads as not written - no time limit")
	_check(parse.call({"kind": "magic", "cooldown": -1}, true) == "1:100|0/0/0|1" and _first_err(errs) == "X 的 shield 的 cooldown 要是一个 >= 0 的数(护盾没了之后几秒内不再挂; 不写 = 0): '-1'"
		and parse.call({"kind": "magic", "cooldown": true}, true) == "1:100|0/0/0|1" and parse.call({"kind": "magic", "cooldown": "30"}, true) == "1:100|0/0/0|1",
		"LASTING KEYS: a negative, a boolean or a string for the cooldown is reported once and reads as 0")
	_check(parse.call({"kind": "magic", "on": "attack"}, true) == "1:100|0/0/0|1" and _first_err(errs) == "X 的 shield 的 on 只能是 hit(挨了一下才挂上; 不写 = 来源生效 / 冷却一完就挂): 'attack'"
		and parse.call({"kind": "magic", "on": true}, true) == "1:100|0/0/0|1" and parse.call({"kind": "magic", "on": "Hit"}, true) == "1:100|0/0/0|1",
		"LASTING KEYS: on takes exactly the word hit - anything else is reported once and reads as not written")
	var full: CharacterDB.ShieldSpec = CharacterDB.parse_shields({"kind": "magic", "amount": 100, "time": 5, "cooldown": 30, "on": "hit"}, "X", _quiet(), amount_of, count_of, true)[0]
	var plain := _ward(PHYSICAL, 200.0)
	var copy := full.copy()
	var grown := plain.copy(CharacterDB._fixed(400.0))
	_check(full.time == 5.0 and full.cooldown == 30.0 and full.on_hit and plain.time == 0.0 and plain.cooldown == 0.0 and not plain.on_hit
		and copy.kind == MAGIC and copy.amount.at(1) == 100.0 and copy.time == 5.0 and copy.cooldown == 30.0 and copy.on_hit and copy.amount != full.amount
		and grown.kind == PHYSICAL and grown.amount.at(1) == 400.0 and not grown.on_hit and plain.amount.at(1) == 200.0 and grown.amount != plain.amount,
		"SHIELD COPY: a copy carries kind, amount and the three lasting keys and owns its own Scaled values; with a new amount it is a copy with that amount and the original is untouched")
	_check(CharacterDB.shield_life_text(plain) == "" and CharacterDB.shield_life_text(full) == "  ·  5 s  ·  cooldown 30 s  ·  when hit"
		and CharacterDB.shield_life_text(_kept(MAGIC, 100, 1, 2.5)) == "  ·  2.5 s" and CharacterDB.shield_life_text(_kept(MAGIC, 100, 1, 0.0, 1.5)) == "  ·  cooldown 1.5 s"
		and CharacterDB.shield_life_text(_kept(MAGIC, 100, 1, 0.0, 0.0, true)) == "  ·  when hit",
		"LASTING TEXT: time, cooldown and when hit are written after the shield's own line, in that order, only what was written (a fraction keeps its decimal)")
	_check(CharacterDB.shield_rank_text(_kept(MAGIC, 100), 1, 1) == "Absorbs 100 magic damage  ·  no control / debuff from magic hits  ·  no magic damage over time" and CharacterDB.shield_rank_text(_kept(PHYSICAL, 200, 1, 0.0, 0.0, true, 2), 1, 1) == "Blocks 2 physical hits  ·  Super Armor  ·  when hit",
		"LASTING TEXT: shield_rank_text is the shield's line (as the buff tooltips always wrote it) plus the lasting part - nothing added for a plain one")

	# ---- 装备: 穿着就生效的护盾(常驻的); 盾值是固定的数(不能写成对); 对象里多写的三个同上; 别的类型写了不算(报一条不认识的字段)
	var icon := "res://icon.svg"
	var gear := func(id: String, slot: String, extra := {}) -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "type": "equipment", "slot": slot, "level": 1, "rarity": "common", "icon": "res://icon.svg"}
		for k in extra:
			raw[k] = extra[k]
		return raw
	ItemDB._reset()
	ItemDB._parse({
		"slots": [{"id": "weapon", "name": "Weapon"}, {"id": "top", "name": "Coat", "durability": 32, "wear": "hit"}, {"id": "ring", "name": "Ring"}],
		"rarities": [{"id": "common", "name": "Common", "color": "#ffffff"}],
		"tabs": [{"id": "equipment", "name": "Gear"}, {"id": "consumable", "name": "Potions"}, {"id": "material", "name": "Materials"}],
		"items": [
			gear.call("v_ring", "ring", {"stats": {"atk": 4}, "shield": {"kind": "magic", "amount": 120, "time": 3, "cooldown": 30, "on": "hit"}}),
			gear.call("v_coat", "top", {"shield": ["physical", {"kind": "magic", "amount": 80}]}),
			gear.call("v_pair", "ring", {"shield": {"kind": "magic", "amount": [100, 20]}}),
			gear.call("v_bad", "ring", {"shield": {"kind": "magic", "amount": 100, "time": -1, "on": "attack"}}),
			gear.call("v_broken", "ring", {"shield": {"kind": "magic", "amount": 0}}),
			{"id": "v_potion", "name": "V Potion", "type": "consumable", "rarity": "common", "icon": icon, "shield": "magic", "effect": {"hp": 10}},
		],
	})
	ItemDB._loaded = true
	var ibad := ItemDB.errors
	_check(ItemDB.ids().size() == 6 and ibad.size() == 5 and _reports(ibad, "道具 'v_potion' 里有不认识的字段 'shield'") and _reports(ibad, "道具 'v_pair' 的 shield 的 amount 要是一个大于 0 的数(盾值: 护盾一共能吸收多少伤害): '[100, 20]'")
		and _reports(ibad, "道具 'v_bad' 的 shield 的 time 要是一个大于 0 的数(护盾挂上之后持续几秒; 不写 = 没有时间限制): '-1'")
		and _reports(ibad, "道具 'v_bad' 的 shield 的 on 只能是 hit(挨了一下才挂上; 不写 = 来源生效 / 冷却一完就挂): 'attack'")
		and _reports(ibad, "道具 'v_broken' 的 shield 的 amount 要是一个大于 0 的数(盾值: 护盾一共能吸收多少伤害): '0'"),
		"GEAR SHIELD VALIDATION: a per-rank pair (gear takes a plain number), a negative time, a wrong trigger word and a zero amount are each reported once  %s" % str(ibad))
	_check(ItemDB.item("v_ring") != null and _shields_text(ItemDB.item("v_ring").shields) == "1:120" and _life_text(ItemDB.item("v_ring").shields) == "3/30/1" and ItemDB.item("v_ring").stats.has("atk")
		and _shields_text(ItemDB.item("v_coat").shields) == "0:100/1:80" and _life_text(ItemDB.item("v_coat").shields) == "0/0/0;0/0/0" and ItemDB.item("v_coat").stats.is_empty(),
		"GEAR SHIELD CONFIG: an item's shield reaches its def with the three lasting keys, next to its stats; both kinds in the order written; a shield alone is a valid piece of gear")
	_check(_shields_text(ItemDB.item("v_pair").shields) == "" and _shields_text(ItemDB.item("v_broken").shields) == ""
		and _shields_text(ItemDB.item("v_bad").shields) == "1:100" and _life_text(ItemDB.item("v_bad").shields) == "0/0/0"
		and ItemDB.item("v_potion") != null and ItemDB.item("v_potion").shields.is_empty(),
		"GEAR SHIELD CONFIG: broken ones carry none; a bad time / trigger reads as not written; a shield written on a consumable is not a gear shield (nothing reported, nothing carried)")
	ItemDB._reset()
	ItemDB.ensure_loaded()
	_check(ItemDB.errors.is_empty() and ItemDB.ids().size() == JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json")).items.size(), "GEAR SHIELD VALIDATION: the real item table loads again after the test one")

	# ---- 被动技能: 盾值 / 次数 / 层数按级线性, 对象里多写的三个同上; 只带护盾的也行(没有 stats); 写坏了只报那一条
	var n := [0]
	var passive := func(id: String, extra := {}) -> Dictionary:
		n[0] += 1
		var raw := {"id": id, "name": id.capitalize(), "type": "passive", "desc": "Probe.", "max_rank": 3, "req_level": 1, "req_sp": 1, "requires": [], "pos": [n[0] % 5, 6 + n[0] / 5], "icon": icon}
		for k in extra:
			raw[k] = extra[k]
		return raw
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}}, "skills": [
		passive.call("v_skin", {"stats": {"def": 2}, "shield": {"kind": "physical", "amount": [100, 50], "time": 8, "cooldown": 4}}),
		passive.call("v_only", {"shield": "magic"}),
		passive.call("v_hits", {"shield": {"kind": "magic", "hits": [2, 1], "layers": [2, 1], "on": "hit"}}),
		passive.call("v_bad_time", {"shield": {"kind": "magic", "time": 0}}),
		passive.call("v_bad_shield", {"shield": {"kind": "magic", "amount": -5}}),
		passive.call("v_nothing", {}),
		{"id": "v_buff_life", "name": "V Buff Life", "type": "buff", "icon": icon, "pos": [0, 1], "time": 8, "shield": {"kind": "magic", "time": 5}},
	]})
	SkillDB._loaded = true
	var sbad := SkillDB.errors
	_check(sbad.size() == 5 and _reports(sbad, "技能 'v_bad_time' 的 shield 的 time 要是一个大于 0 的数(护盾挂上之后持续几秒; 不写 = 没有时间限制): '0'")
		and _reports(sbad, "技能 'v_bad_shield' 的 shield 的 amount 在 1 级的值 要 > 0: '-5'") and _reports(sbad, "技能 'v_bad_shield' 的 shield 的 amount 在 3 级的值 要 > 0: '-5'")
		and _reports(sbad, "技能 'v_nothing' 的 stats 是空的(至少要有一项属性加成)")
		and _reports(sbad, "技能 'v_buff_life' 的 shield 里有不认识的字段 'time'(可以用的是 [kind, amount, hits, layers])"),
		"PASSIVE SHIELD VALIDATION: a zero time on a passive's shield, a negative amount, a passive with neither stats nor a shield and time written on a buff's shield are each reported (a negative amount at both of the ranks it is wrong for); a passive whose shield is broken is not also called empty (5 in all)  %s" % str(sbad))
	var v_skin: SkillDef = SkillDB.skill("v_skin")
	var v_hits: SkillDef = SkillDB.skill("v_hits")
	_check(v_skin != null and _shields_text(v_skin.shields) == "0:100" and _life_text(v_skin.shields) == "8/4/0" and v_skin.shields[0].amount.at(3) == 200.0 and v_skin.stats.has("def")
		and _shields_text(SkillDB.skill("v_only").shields) == "1:100" and SkillDB.skill("v_only").stats.is_empty()
		and v_hits != null and _shields_text(v_hits.shields) == "1:2 hitsx2" and _life_text(v_hits.shields) == "0/0/1" and v_hits.shields[0].hits.at(3) == 4.0 and v_hits.shields[0].layers_at(3) == 4,
		"PASSIVE SHIELD CONFIG: a passive's shield reaches it with per-rank amount / hits / layers and the lasting keys; a passive may carry a shield and nothing else")
	_check(_shields_text(SkillDB.skill("v_bad_shield").shields) == "" and SkillDB.skill("v_bad_shield").stats.is_empty()
		and _shields_text(SkillDB.skill("v_bad_time").shields) == "1:100" and _life_text(SkillDB.skill("v_bad_time").shields) == "0/0/0",
		"PASSIVE SHIELD CONFIG: a broken shield carries none (the passive itself is still there); a bad time reads as not written")
	var lines_of := func(id: String, rank: int) -> Dictionary:
		var d: SkillDef = SkillDB.skill(id)
		return _rows_of(SkillDB.value_lines(d, rank)) if d != null else {}
	_check(lines_of.call("v_skin", 1).get("Physical Shield") == "Absorbs 100  (150) physical damage  ·  Super Armor  ·  8 s  ·  cooldown 4 s"
		and lines_of.call("v_skin", 3).get("Physical Shield") == "Absorbs 200 physical damage  ·  Super Armor  ·  8 s  ·  cooldown 4 s"
		and lines_of.call("v_hits", 1).get("Magic Shield") == "Blocks 2  (3) magic hits  ·  2  (3) layers  ·  no control / debuff from magic hits  ·  no magic damage over time  ·  when hit"
		and lines_of.call("v_only", 1).get("Magic Shield") == "Absorbs 100  (100) magic damage  ·  no control / debuff from magic hits  ·  no magic damage over time",
		"PASSIVE SHIELD TEXT: a passive's tooltip row says the shield as at this rank (the next rank in brackets), then how it comes and how long it stays")
	I18n.set_locale("zh_CN")
	var zh_skin := str(lines_of.call("v_skin", 1).get("物理护盾"))
	var zh_hits := str(lines_of.call("v_hits", 1).get("魔法护盾"))
	var zh_life := CharacterDB.shield_life_text(_kept(MAGIC, 100, 1, 3.0, 30.0, true))
	I18n.set_locale("en")
	_check(zh_skin == "吸收 100  (150) 点物理伤害  ·  霸体  ·  8 秒  ·  冷却 4 秒" and zh_hits == "抵挡 2  (3) 次魔法攻击  ·  2  (3) 层  ·  魔法攻击的控制 / 减益无效  ·  魔法持续伤害无效  ·  挨打时触发"
		and zh_life == "  ·  3 秒  ·  冷却 30 秒  ·  挨打时触发",
		"PASSIVE SHIELD TEXT: translated (Chinese here) - the tooltip rows and the lasting part")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and not SkillDB.has("v_skin"), "PASSIVE SHIELD VALIDATION: the real skill table is back after the test one")

	# ---- 特性: 盾值 / 次数 / 层数按级线性, 对象里多写的三个同上; 和属性加成 / 强化技能都能一起写、只带护盾的也行; 三样都没有的照旧报
	var td: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TraitDB.PATH))
	td["traits"] = [
		{"id": "v_guard", "name": "V Guard", "desc": "Probe.", "points": "qp", "max": 3, "cost": 1, "stats": {"str": 2}, "shield": {"kind": "magic", "amount": [50, 10], "layers": 2, "time": 6, "cooldown": 9, "on": "hit"}},
		{"id": "v_only", "name": "V Only", "desc": "Probe.", "points": "qp", "max": 1, "shield": "physical"},
		{"id": "v_edge", "name": "V Edge", "desc": "Probe.", "points": "tp", "max": 2, "reinforce": {"skill": "rising_slash", "per": 8}, "shield": {"kind": "physical", "amount": 80}},
		{"id": "v_bad_time", "name": "V Bad Time", "desc": "Probe.", "points": "qp", "stats": {"str": 1}, "shield": {"kind": "magic", "time": "6"}},
		{"id": "v_zero", "name": "V Zero", "desc": "Probe.", "points": "qp", "max": 3, "shield": {"kind": "magic", "amount": [0, 10]}},
		{"id": "v_both", "name": "V Both", "desc": "Probe.", "points": "qp", "stats": {"str": 1}, "reinforce": {"skill": "rising_slash", "per": 8}, "shield": "magic"},
		{"id": "v_nothing", "name": "V Nothing", "desc": "Probe.", "points": "qp"},
	]
	_use_traits(td)
	var tbad := TraitDB.errors
	_check(tbad.size() == 4 and _reports(tbad, "traits[3] 'v_bad_time' 的 shield 的 time 要是一个大于 0 的数(护盾挂上之后持续几秒; 不写 = 没有时间限制): '6'")
		and _reports(tbad, "traits[4] 'v_zero' 的 shield 的 amount 在每一级都要 > 0(盾值: 护盾一共能吸收多少伤害): '[0, 10]'")
		and _reports(tbad, "traits[5] 'v_both' 要写 stats(属性加成)和 reinforce(强化一个技能)里的一种(只能写一种), 这一项不要了")
		and _reports(tbad, "traits[6] 'v_nothing' 要写 stats(属性加成)和 reinforce(强化一个技能)里的一种, 这一项不要了"),
		"TRAIT SHIELD VALIDATION: a string for the time, an amount that is 0 at rank 1, stats together with reinforce (still one of the two, shield or no shield) and a trait with none of the three are each reported once  %s" % str(tbad))
	var guard := TraitDB.def("v_guard")
	_check(guard != null and _shields_text(guard.shields) == "1:50x2" and guard.shields[0].amount.at(3) == 70.0 and _life_text(guard.shields) == "6/9/1" and guard.stats.has("str")
		and _shields_text(TraitDB.def("v_only").shields) == "0:100" and _shields_text(TraitDB.def("v_zero").shields) == "" and TraitDB.def("v_zero") != null
		and _shields_text(TraitDB.def("v_bad_time").shields) == "1:100" and _life_text(TraitDB.def("v_bad_time").shields) == "0/0/0",
		"TRAIT SHIELD CONFIG: a trait's shield reaches it per rank with the lasting keys, next to its stats; a trait may carry a shield alone; broken ones carry none")
	_check(TraitDB.effect_text(guard, 1) == "Strength +2  (+2)  ·  Magic Shield  Absorbs 50  (60) magic damage  ·  2 layers  ·  no control / debuff from magic hits  ·  no magic damage over time  ·  6 s  ·  cooldown 9 s  ·  when hit"
		and TraitDB.effect_text(TraitDB.def("v_only"), 0) == "Physical Shield  Absorbs 100 physical damage  ·  Super Armor"
		and TraitDB.effect_text(TraitDB.def("v_edge"), 1) == "Rising Slash damage  +8%  (+16%)  ·  Physical Shield  Absorbs 80  (80) physical damage  ·  Super Armor"
		and TraitDB.effect_text(guard, 2) == "Strength +2  (+2)  ·  Magic Shield  Absorbs 60  (70) magic damage  ·  2 layers  ·  no control / debuff from magic hits  ·  no magic damage over time  ·  6 s  ·  cooldown 9 s  ·  when hit"
		and TraitDB.effect_text(TraitDB.def("v_edge"), 2) == "Rising Slash damage  +16%  ·  Physical Shield  Absorbs 80 physical damage  ·  Super Armor",
		"TRAIT SHIELD TEXT: the trait window's line appends the shield's row after the stats / the reinforcement as at the shown rank (the next rank in brackets); an unlearned trait reads rank 1; at rank 2 the shield reads rank 2 (60, 70 next) while a flat stat bonus stays what it is, a fixed amount at the top rank has no brackets")
	I18n.set_locale("zh_CN")
	var zh_guard := TraitDB.effect_text(guard, 1)
	I18n.set_locale("en")
	_check(zh_guard == "力量 +2  (+2)  ·  魔法护盾  吸收 50  (60) 点魔法伤害  ·  2 层  ·  魔法攻击的控制 / 减益无效  ·  魔法持续伤害无效  ·  6 秒  ·  冷却 9 秒  ·  挨打时触发", "TRAIT SHIELD TEXT: translated (Chinese here)")
	TraitDB._reset()
	TraitDB.ensure_loaded()
	_check(TraitDB.errors.is_empty() and not TraitDB.has("v_guard"), "TRAIT SHIELD VALIDATION: the real trait table is back after the test one")

	# ---- 怪物招里的增益段: buff 里能带 shield(写法 / 盾值同怪物条目的: 固定的数), 持续 = 增益的 time(不写 = 1 秒); 只带护盾的增益也行(名字还是要的)
	var mon := func(id: String, extra := {}) -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "hp": 600, "cost": 20, "scene": "res://scenes/ogre.tscn"}
		for k in extra:
			raw[k] = extra[k]
		return raw
	DropDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		mon.call("v_warden", {"skills": [
			{"name": "V Ward", "duration": 0.4, "cooldown": 1, "hits": [{"kind": "buff", "from": 0.2, "buff": {"name": "V Ward", "time": 6, "stats": {"def": 20}, "armor": true, "shield": {"kind": "physical", "amount": 300, "layers": 2}}}]},
			{"name": "V Only", "duration": 0.4, "cooldown": 1, "hits": [{"kind": "buff", "from": 0.2, "buff": {"name": "V Only", "time": 3, "shield": ["magic", {"kind": "physical", "hits": 2}]}}]},
			{"name": "V Bad Pair", "duration": 0.4, "cooldown": 1, "hits": [{"kind": "buff", "from": 0.2, "buff": {"name": "V Bad Pair", "time": 3, "shield": {"kind": "magic", "amount": [100, 20]}}}]},
			{"name": "V Bad Time", "duration": 0.4, "cooldown": 1, "hits": [{"kind": "buff", "from": 0.2, "buff": {"name": "V Bad Time", "time": 3, "shield": {"kind": "magic", "time": 5}}}]},
			{"name": "V No Name", "duration": 0.4, "cooldown": 1, "hits": [{"kind": "buff", "from": 0.2, "buff": {"shield": "magic"}}]},
			{"name": "V Heal Only", "duration": 0.4, "cooldown": 1, "hits": [{"kind": "buff", "from": 0.2, "heal": 10}]},
			{"name": "V Bad Hit Pair", "duration": 0.4, "cooldown": 1, "hits": [{"kind": "buff", "from": 0.2, "buff": {"name": "V Bad Hit Pair", "time": 3, "shield": {"kind": "physical", "hits": [2, 1]}}}]},
		]}),
	]})
	MonsterDB._loaded = true
	var mbad := MonsterDB.errors
	_check(MonsterDB.ids().size() == 1 and mbad.size() == 7 and _reports(mbad, "的 skills[2] 的 hits[0] 的 buff 的 shield 的 amount 要是一个大于 0 的数(盾值: 护盾一共能吸收多少伤害): '[100, 20]'")
		and _reports(mbad, "的 skills[2] 的 hits[0]: 增益的那一段要写 buff(给目标上的增益)或者 heal(回目标最大生命的百分之几), 不然什么都不做")
		and _reports(mbad, "的 skills[3] 的 hits[0] 的 buff 的 shield 里有不认识的字段 'time'(可以用的是 [kind, amount, hits, layers])")
		and _reports(mbad, "的 skills[4] 的 hits[0] 的 buff: 增益要有 name(英文名, 显示在目标头顶)")
		and _reports(mbad, "的 skills[4] 的 hits[0]: 增益的那一段要写 buff(给目标上的增益)或者 heal(回目标最大生命的百分之几), 不然什么都不做")
		and _reports(mbad, "的 skills[6] 的 hits[0] 的 buff 的 shield 的 hits 要是一个 >= 1 的整数: '[2, 1]'")
		and _reports(mbad, "的 skills[6] 的 hits[0]: 增益的那一段要写 buff(给目标上的增益)或者 heal(回目标最大生命的百分之几), 不然什么都不做"),
		"MONSTER BUFF SHIELD VALIDATION: a per-rank pair for the amount and one for the hit count (a monster's buff takes plain numbers) and time inside the shield object are each reported once; a buff whose only shield is broken and a nameless one are dropped as any empty buff is (their usual reports; 7 in all)  %s" % str(mbad))
	var warden := MonsterDB.monster("v_warden")
	_check(warden != null and warden.skills.size() == 4 and _shields_text(warden.skills[0].attack.buff["shield"]) == "0:300x2" and warden.skills[0].attack.buff["time"] == 6.0 and bool(warden.skills[0].attack.buff["armor"])
		and _shields_text(warden.skills[1].attack.buff["shield"]) == "1:100/0:2 hits" and warden.skills[1].attack.buff["time"] == 3.0 and (warden.skills[1].attack.buff["stats"] as Dictionary).is_empty()
		and not warden.skills[3].attack.buff.has("shield") and warden.skills[2].attack.buff["name"] == "V Bad Time" and _shields_text(warden.skills[2].attack.buff["shield"]) == "1:100",
		"MONSTER BUFF SHIELD CONFIG: a buff segment's shield reaches its buff - fixed numbers, both kinds, hit shields - lasting the buff's time as written; a buff that carries only a shield is kept, the skills whose buff is gone (its only shield broken / no name) are gone with it, a wrong key inside a shield is reported but the shield itself still reads, a heal-only segment carries no shield key")
	# 盾值放大: 只乘盾值(四舍五入, 至少 1), 次数 / 层数不动; 换成新的一份, 怪物表里的那一个不碰
	var table_amount: float = warden.skills[0].attack.buff["shield"][0].amount.at(1) if warden != null else -1.0
	var scaled: Monster = MonsterDB.spawn("v_warden")
	scaled.scale_shields(2.5)
	var ward: AttackDef = scaled.skills[0]
	var only: AttackDef = scaled.skills[1]
	_check(scaled.skills.size() == 4 and _shields_text(ward.buff["shield"]) == "0:750x2" and _shields_text(only.buff["shield"]) == "1:250/0:2 hits"
		and warden.skills[0].attack.buff["shield"][0].amount.at(1) == table_amount and table_amount == 300.0 and warden.skills[1].attack.buff["shield"][1].hits.at(1) == 2.0,
		"MONSTER BUFF SHIELD SCALING: scaling a spawned monster multiplies the amounts its buffs carry (300 -> 750, 100 -> 250) and leaves hit counts and layers alone - on the instance's own copy, the table's shield is untouched")
	scaled.free()
	var multi := AttackDef.new()
	multi.kind = AttackDef.Kind.BUFF
	multi.buff = {"name": "V Multi", "time": 2.0, "stats": {}, "armor": false, "shield": [_ward(MAGIC, 10.0)]}
	var later := AttackDef.new()
	later.kind = AttackDef.Kind.BUFF
	later.buff = {"name": "V Multi 2", "time": 2.0, "stats": {}, "armor": false, "shield": [_ward(MAGIC, 30.0)]}
	multi.segments.append(later)
	multi.scale_shields(1.5)
	_check(int(multi.buff["shield"][0].amount.at(1)) == 15 and int(multi.segments[0].buff["shield"][0].amount.at(1)) == 45, "MONSTER BUFF SHIELD SCALING: a move with later segments has those scaled too (rounding: 10 -> 15, 30 -> 45)")
	var tiny := AttackDef.new()
	tiny.kind = AttackDef.Kind.BUFF
	tiny.buff = {"name": "V Tiny", "time": 2.0, "stats": {}, "armor": false, "shield": [_ward(MAGIC, 3.0)]}
	tiny.scale_shields(0.1)
	_check(int(tiny.buff["shield"][0].amount.at(1)) == 1, "MONSTER BUFF SHIELD SCALING: an amount never drops under 1")
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and not MonsterDB.has("v_warden"), "MONSTER BUFF SHIELD VALIDATION: the real monster table is back after the test one")

	# ---- 真的表里没有这些(只做机制): 装备 / 被动技能 / 特性的 shield、怪物招里增益段的 shield 都还没写
	var written := 0
	for id in ItemDB.ids():
		var def := ItemDB.item(id)
		written += def.shields.size()
	for id in SkillDB.ids():
		written += SkillDB.skill(id).shields.size() if SkillDB.skill(id).type == SkillDef.Type.PASSIVE else 0
	for t in TraitDB.traits():
		written += t.shields.size()
	for id in MonsterDB.ids():
		var md := MonsterDB.monster(id)
		for move in [md.attack] + md.skills.map(func(s) -> AttackDef: return s.attack):
			if move != null and move.kind == AttackDef.Kind.BUFF:
				written += (move.buff.get("shield", []) as Array).size()
	_check(written == 1 and MonsterDB.monster("bark_cantor").skills[0].attack.buff.has("shield"), "KEPT SHIELDS / MONSTER BUFF SHIELDS: one ward in Bark Chorus and no permanent sources")

# ---------------------------------------------------------------- 护盾的别的来源(任务 81): 规则
## 常驻来源的护盾(装备 / 被动技能 / 特性): 来源生效就挂上、来源没了就没、同一个来源是同一面盾(剩多少 / 碎过都记着, 不白补)、冷却 / 时间 / 挨打才挂、按等级、
## 几个来源出一个(按次数的先、上限大的先)、磨损、和增益带的同一种合成一份(哪一边没了都按还撑着的重摆)、重算不改变 / 死了 / 重生 / 读档;
## 怪物的招里增益段带的护盾(落在谁身上、跟着增益的时间、盾碎过才再放、放大、到点 / 同种的别的增益)
func _test_shield_sources_rules() -> void:
	var PHYSICAL: int = CharacterDB.Shield.PHYSICAL
	var MAGIC: int = CharacterDB.Shield.MAGIC
	_use_skills(_shield_source_skills())
	_use_shield_gear()
	_use_shield_move_probes()
	_check(SkillDB.errors.is_empty() and ItemDB.errors.is_empty() and MonsterDB.errors.is_empty() and ItemDB.item("v_stone_coat") != null and MonsterDB.monster("v_warden") != null,
		"KEPT SHIELD: setup - the probe tables (a passive with a shield, gear with shields, a monster whose buffs carry shields) read clean  %s" % str(ItemDB.errors))
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var inv := player.inventory
	var book := player.skills
	_pacify(main)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var dummy := _spawn_monster(main, "slime", Vector2(700.0, lane))
	dummy.max_hp = 5000
	dummy.hp = 5000
	await _step(2)
	var hit_p := func(dmg: int) -> int:
		return player.take_hit(dummy, Hitbox.new(dummy, AttackDef.make({"damage": dmg, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})))
	var hit_m := func(dmg: int) -> int:
		return player.take_hit(dummy, Hitbox.new(dummy, AttackDef.make({"damage": dmg, "magic": true, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})))
	# 攻防都拨到 0 / 5000: 挨一下就是 AttackDef 写的数。穿装备 / 学技能 / 上增益都会重算能力, 之后要再拨一次
	var exact := func() -> void:
		player.max_hp = 5000
		player.hp = 5000
		player.defense = 0
		player.magic_defense = 0
	var calm := func() -> void:
		player.hitstop = 0.0
		player._enter_state(Entity.State.IDLE)
		player.knockback = Vector2.ZERO
		player.hurt_timer = 0.0
	var log: Array = []
	battle.shield_absorbed.connect(func(_e: Entity, kind: int, amount: int) -> void: log.append("absorbed %d %d" % [kind, amount]))
	battle.shield_broken.connect(func(_e: Entity, kind: int) -> void: log.append("broken %d" % kind))
	# 某个来源的记号里的一项(没有这个来源 / 这一项时是 nothing, 断言干净地红)
	var has := func(who: String) -> bool:
		return player._kept_shields.has(who)
	var up := func(who: String) -> bool:
		var k: Dictionary = player._kept_shields.get(who, {})
		return bool(k.get("on", false)) and bool(k.get("up", false))
	var wait := func(who: String) -> float:
		var k: Dictionary = player._kept_shields.get(who, {})
		return float(k["wait"]) if k.has("wait") else -1.0
	var giver := func(kind: int) -> String:
		return str(player._kept_giver.get(kind, ""))
	exact.call()

	# ---- 穿上就挂上(没有时间限制的直到被打碎), 脱下就没, 再穿上还是原来那一面
	_check(player.shields.is_empty() and player._kept_shields.is_empty() and player._kept_giver.is_empty(), "KEPT SHIELD: setup - the starter gear carries no shield: nothing on, no source noted")
	_wear(player, "v_stone_coat")
	exact.call()
	_check(player.has_shield(PHYSICAL) and not player.has_shield(MAGIC) and player.has_super_armor() and int(_shield_stat(player, PHYSICAL, "amount")) == 100 and int(_shield_stat(player, PHYSICAL, "amount_total")) == 100
		and int(_shield_stat(player, PHYSICAL, "layers")) == 1 and _shield_stat(player, PHYSICAL, "left") < 0.0 and giver.call(PHYSICAL) == "item:v_stone_coat" and up.call("item:v_stone_coat"),
		"KEPT SHIELD: putting on a coat whose entry carries a 100-point physical shield puts the shield up at once, for good (no time limit) - and it is super armour, as any physical shield")
	inv.unequip("top")
	_check(not player.has_shield(PHYSICAL) and player.shields.is_empty() and giver.call(PHYSICAL) == "" and not up.call("item:v_stone_coat"), "KEPT SHIELD: taking the coat off takes its shield off with it")
	_wear(player, "v_stone_coat")
	exact.call()
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 100, "KEPT SHIELD: ...and putting it back on brings back what it was - untouched, so all 100")

	# ---- 碎了不回来(没写冷却): 自己不回来, 同一件脱了再穿也不回来(同一个来源的盾是同一面盾); 换一件是新的; 被吃过的穿回来还是剩的
	log.clear()
	var lost: int = hit_p.call(150)
	_check(lost == 50 and player.hp == 4950 and not player.has_shield(PHYSICAL) and player.shields.is_empty() and not player.has_super_armor() and player.state == Entity.State.IDLE and player.hitstop == 0.0
		and log == ["absorbed %d 100" % PHYSICAL, "broken %d" % PHYSICAL] and not up.call("item:v_stone_coat") and is_zero_approx(wait.call("item:v_stone_coat")),
		"KEPT SHIELD: a 150 hit uses the 100-point shield up - 100 absorbed, 50 cost HP, no flinch on the way - the coat's shield counts as broken, with no cooldown written to wait out")
	calm.call()
	await _step(30)
	player._tick_kept_shields(60.0)
	_check(not player.has_shield(PHYSICAL), "KEPT SHIELD: a kept shield written without a cooldown does not come back by itself - not in half a second of play, not after a minute more")
	inv.unequip("top")
	_wear(player, "v_stone_coat")
	exact.call()
	_check(not player.has_shield(PHYSICAL) and giver.call(PHYSICAL) == "item:v_stone_coat", "KEPT SHIELD: nor by taking the coat off and putting the same coat on again - the same source keeps the same shield, a broken one stays broken")
	hit_p.call(10)
	calm.call()
	_check(not player.has_shield(PHYSICAL) and player.hp == 4990, "KEPT SHIELD: ...nor does a hit while it is worn bring it back - only a shield written to come up when hit waits for a hit")
	exact.call()
	inv.unequip("top")
	_wear(player, "v_other_coat")
	exact.call()
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 100 and giver.call(PHYSICAL) == "item:v_other_coat", "KEPT SHIELD: a different coat with a shield is a new shield - full")
	hit_p.call(40)
	calm.call()
	inv.unequip("top")
	_check(not player.has_shield(PHYSICAL) and player.shields.is_empty(), "KEPT SHIELD: ...40 taken off it, the coat comes off")
	_wear(player, "v_other_coat")
	exact.call()
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 60 and int(_shield_stat(player, PHYSICAL, "amount_total")) == 100,
		"KEPT SHIELD: ...and goes back on as the shield it was - 60 of its 100, not refilled (swapping gear cannot refill a shield)")

	# ---- 冷却: 碎了开始等, 冷却完了自己回来(满的); 脱下来冷却照走, 冷却过了再穿上当场挂上
	inv.unequip("top")
	_wear(player, "v_cool_ring")
	exact.call()
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 100 and _shield_stat(player, MAGIC, "left") < 0.0, "KEPT SHIELD COOLDOWN: setup - a ring with a 100-point magic shield and a 5-second cooldown puts it up, for good")
	log.clear()
	lost = hit_m.call(150)
	_check(lost == 50 and not player.has_shield(MAGIC) and is_equal_approx(wait.call("item:v_cool_ring"), 5.0) and log == ["absorbed %d 100" % MAGIC, "broken %d" % MAGIC],
		"KEPT SHIELD COOLDOWN: when it breaks the ring's cooldown starts - 5 seconds")
	inv.unequip("ring")
	_wear(player, "v_cool_ring")
	exact.call()
	_check(not player.has_shield(MAGIC) and is_equal_approx(wait.call("item:v_cool_ring"), 5.0), "KEPT SHIELD COOLDOWN: taken off and put straight back on inside the cooldown - still down, the cooldown where it was")
	calm.call()
	exact.call()
	player._tick_kept_shields(4.0)
	_check(not player.has_shield(MAGIC) and is_equal_approx(wait.call("item:v_cool_ring"), 1.0), "KEPT SHIELD COOLDOWN: ...still down with a second to go")
	player._tick_kept_shields(1.5)
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 100 and int(_shield_stat(player, MAGIC, "amount_total")) == 100 and is_zero_approx(wait.call("item:v_cool_ring"))
		and up.call("item:v_cool_ring"),
		"KEPT SHIELD COOLDOWN: ...and it comes back by itself once the cooldown is over - full")
	hit_m.call(150)
	calm.call()
	exact.call()
	inv.unequip("ring")
	player._tick_kept_shields(5.5)
	_check(not player.has_shield(MAGIC) and not up.call("item:v_cool_ring") and is_zero_approx(wait.call("item:v_cool_ring")), "KEPT SHIELD COOLDOWN: broken again and taken off: nothing is on while the ring is off - its cooldown runs all the same")
	_wear(player, "v_cool_ring")
	exact.call()
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 100, "KEPT SHIELD COOLDOWN: put back on after its cooldown ran out - the shield is up at once")

	# ---- 时间: 到时间就没; 没写冷却的不回来, 脱了再穿是新的 4 秒; 时间没走完的时候脱了再穿, 剩下的时间照旧
	inv.unequip("ring")
	_wear(player, "v_timed_ring")
	exact.call()
	_check(player.has_shield(MAGIC) and is_equal_approx(_shield_stat(player, MAGIC, "left"), 4.0) and is_equal_approx(_shield_stat(player, MAGIC, "total"), 4.0),
		"KEPT SHIELD TIME: a ring whose shield lasts 4 seconds puts it up with those 4 seconds on it")
	player._tick_shields(3.0)
	player._tick_kept_shields(3.0)
	_check(player.has_shield(MAGIC) and is_equal_approx(_shield_stat(player, MAGIC, "left"), 1.0) and up.call("item:v_timed_ring"), "KEPT SHIELD TIME: three seconds on it is still there with one left")
	player._tick_shields(1.5)
	player._tick_kept_shields(1.5)
	_check(not player.has_shield(MAGIC) and player.shields.is_empty() and not up.call("item:v_timed_ring") and is_zero_approx(wait.call("item:v_timed_ring")),
		"KEPT SHIELD TIME: when the time is up the shield is gone and the ring's shield counts as down - with no cooldown written")
	player._tick_kept_shields(60.0)
	_check(not player.has_shield(MAGIC), "KEPT SHIELD TIME: ...and it does not come back while the ring stays on")
	inv.unequip("ring")
	_wear(player, "v_timed_ring")
	exact.call()
	_check(player.has_shield(MAGIC) and is_equal_approx(_shield_stat(player, MAGIC, "left"), 4.0), "KEPT SHIELD TIME: taken off and put on again after its time ran out - the shield comes up anew, 4 seconds")
	player._tick_shields(2.5)
	player._tick_kept_shields(2.5)
	inv.unequip("ring")
	_wear(player, "v_timed_ring")
	exact.call()
	_check(player.has_shield(MAGIC) and is_equal_approx(_shield_stat(player, MAGIC, "left"), 1.5), "KEPT SHIELD TIME: taken off and put back on while its time is still running - 1.5 of its 4 seconds left, the clock is not reset")
	inv.unequip("ring")
	_wear(player, "v_cycle_ring")
	exact.call()
	player._tick_shields(4.5)
	player._tick_kept_shields(4.5)
	_check(not player.has_shield(MAGIC) and is_equal_approx(wait.call("item:v_cycle_ring"), 2.0), "KEPT SHIELD CYCLE: a ring with a 4-second shield and a 2-second cooldown - the time runs out, the cooldown starts")
	player._tick_kept_shields(1.5)
	_check(not player.has_shield(MAGIC), "KEPT SHIELD CYCLE: ...a second and a half on, still down")
	player._tick_kept_shields(0.6)
	_check(player.has_shield(MAGIC) and is_equal_approx(_shield_stat(player, MAGIC, "left"), 4.0), "KEPT SHIELD CYCLE: ...then it is up again for 4 new seconds, and so on")

	# ---- 挨打才挂(DNF 手游那一种): 头一下照常挨、挨完才挂上; 碎了等冷却, 冷却完了还得再挨一下; 自己的时间到了也算没了; 打死人的那一下不挂; 重生不挂
	inv.unequip("ring")
	_wear(player, "v_ward_ring")
	exact.call()
	_check(not player.has_shield(MAGIC) and giver.call(MAGIC) == "item:v_ward_ring" and has.call("item:v_ward_ring"), "KEPT SHIELD ON HIT: a ring whose shield comes up when its wearer is hit puts nothing up while unhurt")
	var hp0: int = player.hp
	log.clear()
	lost = hit_p.call(20)
	_check(lost == 20 and player.hp == hp0 - 20 and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 120 and is_equal_approx(_shield_stat(player, MAGIC, "left"), 3.0) and log.is_empty(),
		"KEPT SHIELD ON HIT: the first hit lands normally (HP lost) - and puts the 120-point shield up for its 3 seconds; it wards from the next hit on")
	calm.call()
	lost = hit_m.call(50)
	_check(lost == 0 and player.hp == hp0 - 20 and int(_shield_stat(player, MAGIC, "amount")) == 70 and log == ["absorbed %d 50" % MAGIC], "KEPT SHIELD ON HIT: ...a magic hit is absorbed by it")
	calm.call()
	exact.call()
	lost = hit_m.call(200)
	_check(lost == 130 and player.hp == 5000 - 130 and not player.has_shield(MAGIC) and is_equal_approx(wait.call("item:v_ward_ring"), 30.0), "KEPT SHIELD ON HIT: ...a hit that gets through it breaks it and starts the 30-second cooldown")
	calm.call()
	exact.call()
	lost = hit_p.call(20)
	_check(lost == 20 and not player.has_shield(MAGIC), "KEPT SHIELD ON HIT: ...a hit during the cooldown does not bring it back")
	player._tick_kept_shields(29.0)
	lost = hit_p.call(20)
	_check(lost == 20 and not player.has_shield(MAGIC), "KEPT SHIELD ON HIT: ...nor one at 29 of the 30 seconds")
	player._tick_kept_shields(1.5)
	_check(not player.has_shield(MAGIC), "KEPT SHIELD ON HIT: the cooldown over, it still waits - nothing comes up by itself")
	calm.call()
	exact.call()
	lost = hit_p.call(20)
	_check(lost == 20 and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 120 and is_equal_approx(_shield_stat(player, MAGIC, "left"), 3.0),
		"KEPT SHIELD ON HIT: ...the first hit after the cooldown puts it up again, full (that hit itself lands)")
	player._tick_shields(3.5)
	player._tick_kept_shields(3.5)
	_check(not player.has_shield(MAGIC) and is_equal_approx(wait.call("item:v_ward_ring"), 30.0), "KEPT SHIELD ON HIT: when its own 3 seconds run out the shield goes and the cooldown starts")
	player._tick_kept_shields(31.0)
	calm.call()
	exact.call()
	player.hp = 10
	hit_p.call(20)
	_check(player.is_dead() and player.shields.is_empty() and not up.call("item:v_ward_ring"), "KEPT SHIELD ON HIT: a hit that kills does not put it up - the dead carry no shield from the ring")
	player.hitstop = 0.0
	player.reset(player.global_position)
	exact.call()
	_check(not player.is_dead() and not player.has_shield(MAGIC), "KEPT SHIELD ON HIT: ...nor does coming back to life by itself")
	calm.call()
	hit_p.call(20)
	_check(player.has_shield(MAGIC), "KEPT SHIELD ON HIT: ...the next hit after that does")
	inv.unequip("ring")

	# ---- 被动技能: 学了就生效; 升一级是新的一面(按级的盾值 / 新的时间); 碎了按冷却回来; 忘了就没(记号也不要了), 重新学是新的
	calm.call()
	exact.call()
	_check(player.shields.is_empty() and player._kept_giver.is_empty(), "KEPT SHIELD SKILL: setup - no gear with a shield on, nothing on")
	book.ranks["v_skin"] = 0   # 书里挂着 0 级的(老存档带来的 / 手改的): 不算学了
	player._refresh_stats()
	exact.call()
	_check(not player.has_shield(PHYSICAL) and player._kept_giver.is_empty() and not has.call("skill:v_skin@0"), "KEPT SHIELD SKILL: a rank-0 entry in the book is not a learned passive - it gives nothing and keeps no record")
	book.ranks.erase("v_skin")
	player._refresh_stats()
	exact.call()
	book.add_sp(1000)
	book.learn("v_skin", 1)
	exact.call()
	_check(book.rank("v_skin") == 1 and player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 100 and int(_shield_stat(player, PHYSICAL, "amount_total")) == 100
		and is_equal_approx(_shield_stat(player, PHYSICAL, "left"), 8.0) and giver.call(PHYSICAL) == "skill:v_skin@1",
		"KEPT SHIELD SKILL: learning the passive V Stone Skin at rank 1 puts its shield up - 100 points for 8 seconds (a passive works from the moment it is learned)")
	hit_p.call(60)
	calm.call()
	_check(int(_shield_stat(player, PHYSICAL, "amount")) == 40, "KEPT SHIELD SKILL: ...40 of it left after a 60 hit")
	book.learn("v_skin", 1)
	exact.call()
	_check(book.rank("v_skin") == 2 and int(_shield_stat(player, PHYSICAL, "amount")) == 150 and int(_shield_stat(player, PHYSICAL, "amount_total")) == 150 and is_equal_approx(_shield_stat(player, PHYSICAL, "left"), 8.0)
		and giver.call(PHYSICAL) == "skill:v_skin@2",
		"KEPT SHIELD SKILL: learning rank 2 is a new shield - 150 ([100, 50] at rank 2) for 8 new seconds")
	hit_p.call(300)
	calm.call()
	exact.call()
	_check(not player.has_shield(PHYSICAL) and is_equal_approx(wait.call("skill:v_skin@2"), 4.0), "KEPT SHIELD SKILL: broken - its 4-second cooldown runs")
	player._tick_kept_shields(4.5)
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 150 and is_equal_approx(_shield_stat(player, PHYSICAL, "left"), 8.0),
		"KEPT SHIELD SKILL: ...and it comes back by itself, the learned rank's size, for 8 seconds")
	book.learn("v_skin", 1)
	exact.call()
	_check(int(_shield_stat(player, PHYSICAL, "amount")) == 200 and giver.call(PHYSICAL) == "skill:v_skin@3", "KEPT SHIELD SKILL: rank 3 is 200")
	for i in 3:
		book.forget("v_skin")
	_check(book.rank("v_skin") == 0 and not player.has_shield(PHYSICAL) and player._kept_giver.is_empty() and not has.call("skill:v_skin@3"),
		"KEPT SHIELD SKILL: forgetting the passive takes its shield off - and its record with it")
	book.learn("v_skin", 1)
	exact.call()
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 100 and giver.call(PHYSICAL) == "skill:v_skin@1",
		"KEPT SHIELD SKILL: ...learning it again (a reset in town, as in DNF) is a new shield - the rank-1 one, full")
	for i in 3:
		book.forget("v_skin")
	book.learn("v_skin_hits", 1)
	book.learn("v_skin_hits", 1)
	book.learn("v_skin_hits", 1)
	exact.call()
	_check(book.rank("v_skin_hits") == 3 and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "hits")) == 4 and int(_shield_stat(player, MAGIC, "hits_total")) == 4
		and int(_shield_stat(player, MAGIC, "layers")) == 2 and int(_shield_stat(player, MAGIC, "layers_total")) == 2 and _shield_stat(player, MAGIC, "amount") == -1.0 and giver.call(MAGIC) == "skill:v_skin_hits@3",
		"KEPT SHIELD SKILL: a passive with a hit shield and nothing else - [2, 1] hits and 2 layers read at rank 3: 4 hits on each of 2 layers, no amount, for good")
	for i in 8:
		hit_m.call(10)
		player.hitstop = 0.0
	_check(player.hp == 5000 and not player.has_shield(MAGIC) and is_equal_approx(wait.call("skill:v_skin_hits@3"), 6.0), "KEPT SHIELD SKILL: eight magic hits use the 4 x 2 shield up; its 6-second cooldown starts")
	calm.call()
	exact.call()
	player._tick_kept_shields(6.5)
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "hits")) == 4 and int(_shield_stat(player, MAGIC, "layers")) == 2, "KEPT SHIELD SKILL: ...and it is back: 4 on each of 2 layers")
	for i in 3:
		book.forget("v_skin_hits")

	# ---- 特性: 同被动技能(和属性加成一起生效); 没写冷却的碎了就不回来, 重置了再学是新的
	_check(not player.has_shield(MAGIC) and player._kept_giver.is_empty(), "KEPT SHIELD TRAIT: setup - nothing on")
	_use_traits(_shield_source_traits())
	_check(TraitDB.errors.is_empty() and SkillDB.has("v_skin"), "KEPT SHIELD TRAIT: setup - the trait table with the probe traits reads clean (the skill probes stay loaded)  %s" % str(TraitDB.errors))
	player.traits.levels["v_guard"] = 0
	player.traits.changed.emit()
	exact.call()
	_check(not player.has_shield(PHYSICAL) and player._kept_giver.is_empty() and not has.call("trait:v_guard@0"), "KEPT SHIELD TRAIT: a trait sitting at level 0 in the book is not learned - it gives nothing and keeps no record")
	player.traits.levels.erase("v_guard")
	player.traits.changed.emit()
	var str0: float = player.strength
	player.traits.levels["v_guard"] = 1
	player.traits.changed.emit()
	exact.call()
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 80 and int(_shield_stat(player, PHYSICAL, "amount_total")) == 80 and is_equal_approx(_shield_stat(player, PHYSICAL, "left"), 5.0)
		and giver.call(PHYSICAL) == "trait:v_guard@1" and player.strength == str0 + 2.0,
		"KEPT SHIELD TRAIT: learning the trait V Guard at rank 1 - next to its Strength bonus, which lands as usual - puts up its shield, 80 points for 5 seconds")
	player.traits.levels["v_guard"] = 3
	player.traits.changed.emit()
	exact.call()
	_check(int(_shield_stat(player, PHYSICAL, "amount")) == 160 and int(_shield_stat(player, PHYSICAL, "amount_total")) == 160 and giver.call(PHYSICAL) == "trait:v_guard@3",
		"KEPT SHIELD TRAIT: rank 3 is a new shield: 160 ([80, 40] at rank 3)")
	player.traits.levels.erase("v_guard")
	player.traits.changed.emit()
	exact.call()
	_check(not player.has_shield(PHYSICAL) and player._kept_giver.is_empty(), "KEPT SHIELD TRAIT: resetting the trait takes it off")
	player.traits.levels["v_ward_only"] = 1
	player.traits.changed.emit()
	exact.call()
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "hits")) == 3 and int(_shield_stat(player, MAGIC, "layers")) == 2 and _shield_stat(player, MAGIC, "left") < 0.0,
		"KEPT SHIELD TRAIT: a trait that carries only a hit shield - 3 hits on each of 2 layers, for good")
	for i in 6:
		hit_m.call(10)
		player.hitstop = 0.0
	_check(not player.has_shield(MAGIC) and is_zero_approx(wait.call("trait:v_ward_only@1")), "KEPT SHIELD TRAIT: six magic hits use it up - and with no cooldown written it is gone for good")
	player.traits.levels.erase("v_ward_only")
	player.traits.changed.emit()
	player.traits.levels["v_ward_only"] = 1
	player.traits.changed.emit()
	exact.call()
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "hits")) == 3, "KEPT SHIELD TRAIT: ...until the trait is reset and learned again (a new record): back, full")
	player.traits.levels.erase("v_ward_only")
	player.traits.changed.emit()
	exact.call()
	_check(not player.has_shield(MAGIC), "KEPT SHIELD TRAIT: setup - the hit-shield trait off again, nothing on")
	player.traits.levels["v_layers"] = 1
	player.traits.changed.emit()
	exact.call()
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 30 and int(_shield_stat(player, MAGIC, "layers")) == 1 and int(_shield_stat(player, MAGIC, "layers_total")) == 1
		and giver.call(MAGIC) == "trait:v_layers@1",
		"KEPT SHIELD TRAIT: a trait whose shield's layers grow by rank ([1, 1]) - rank 1: one layer of 30")
	player.traits.levels["v_layers"] = 3
	player.traits.changed.emit()
	exact.call()
	_check(int(_shield_stat(player, MAGIC, "amount")) == 30 and int(_shield_stat(player, MAGIC, "layers")) == 3 and int(_shield_stat(player, MAGIC, "layers_total")) == 3
		and giver.call(MAGIC) == "trait:v_layers@3",
		"KEPT SHIELD TRAIT: ...rank 3 is a new shield: three layers, each as the rank says (not the rank-1 layer count)")
	player.traits.levels.erase("v_layers")
	player.traits.changed.emit()

	# ---- 几个来源: 同一种只出一个——按盾值的比上限(大的那个的规矩), 按次数的盖过按盾值的; 被盖过的来源挂回来还是它自己那一面
	exact.call()
	book.learn("v_skin", 1)
	exact.call()
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 100 and is_equal_approx(_shield_stat(player, PHYSICAL, "left"), 8.0), "KEPT SHIELD SOURCES: setup - the passive alone: its 100 for 8 seconds")
	_wear(player, "v_big_coat")
	exact.call()
	_check(int(_shield_stat(player, PHYSICAL, "amount")) == 300 and int(_shield_stat(player, PHYSICAL, "layers")) == 2 and _shield_stat(player, PHYSICAL, "left") < 0.0 and giver.call(PHYSICAL) == "item:v_big_coat",
		"KEPT SHIELD SOURCES: two sources of the same kind put out one shield - the coat's 300 x 2 layers beats the passive's 100: the coat's, under the coat's rules (no time limit)")
	hit_p.call(350)
	calm.call()
	_check(int(_shield_stat(player, PHYSICAL, "amount")) == 250 and int(_shield_stat(player, PHYSICAL, "layers")) == 1 and int(_shield_stat(player, PHYSICAL, "layers_total")) == 2,
		"KEPT SHIELD SOURCES: ...one layer used up by a 350 hit: 250 left on the second")
	inv.unequip("top")
	exact.call()
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 100 and int(_shield_stat(player, PHYSICAL, "layers")) == 1 and is_equal_approx(_shield_stat(player, PHYSICAL, "left"), 8.0)
		and giver.call(PHYSICAL) == "skill:v_skin@1",
		"KEPT SHIELD SOURCES: the coat off - the passive is what is left: its own shield, 100 for 8 seconds, one layer (it had not been on while the coat's was)")
	_wear(player, "v_big_coat")
	exact.call()
	_check(int(_shield_stat(player, PHYSICAL, "amount")) == 250 and int(_shield_stat(player, PHYSICAL, "layers")) == 1 and int(_shield_stat(player, PHYSICAL, "layers_total")) == 2
		and _shield_stat(player, PHYSICAL, "left") < 0.0 and giver.call(PHYSICAL) == "item:v_big_coat",
		"KEPT SHIELD SOURCES: the coat back on - its shield is as it was left, 250 on its second layer: not a new 300 x 2 (swapping sources cannot refill a shield)")
	_wear(player, "v_ward_only")
	exact.call()
	_check(player.has_shield(PHYSICAL) and _shield_stat(player, PHYSICAL, "amount") == -1.0 and int(_shield_stat(player, PHYSICAL, "hits")) == 2 and int(_shield_stat(player, PHYSICAL, "layers")) == 2
		and giver.call(PHYSICAL) == "item:v_ward_only",
		"KEPT SHIELD SOURCES: a hit shield and an amount shield of the same kind cannot be sized up against each other - the hit shield is the one put out")
	inv.unequip("ring")
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 250 and int(_shield_stat(player, PHYSICAL, "layers")) == 1 and giver.call(PHYSICAL) == "item:v_big_coat",
		"KEPT SHIELD SOURCES: ...with the ring off the coat's is back, as it was left")

	# ---- 磨损
	inv.unequip("top")
	book.forget("v_skin")
	exact.call()
	_check(player.shields.is_empty() and player._kept_giver.is_empty(), "KEPT SHIELD WEAR: setup - nothing on")
	_wear(player, "v_worn_coat")
	exact.call()
	var stack: ItemStack = inv.equipped["top"]
	_check(stack != null and not stack.is_broken() and stack.wears() and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 200, "KEPT SHIELD WEAR: a coat that can wear out gives its shield while it is intact")
	stack.durability = 0.0
	inv.changed.emit()
	exact.call()
	_check(not player.has_shield(MAGIC) and giver.call(MAGIC) == "" and not up.call("item:v_worn_coat"), "KEPT SHIELD WEAR: worn out it stops giving it - like its stats")
	stack.durability = 20.0
	inv.changed.emit()
	exact.call()
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 200 and giver.call(MAGIC) == "item:v_worn_coat", "KEPT SHIELD WEAR: ...repaired, it is back")
	inv.unequip("top")

	# ---- 和增益带的同一种合成一份: 增益到期它那一份跟着没(缩回常驻的, 不白补); 常驻的到时间只剩增益的; 常驻的来源换了不补
	book.learn("v_ward", 1)
	book.set_slot(1, "v_ward")
	var cast_ward := func() -> void:
		player.mp = float(player.max_mp)
		book.reset_cooldowns()
		player.try_cast(1)
		await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
		await _step(2)
		exact.call()
	await cast_ward.call()
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 100 and player.buffs().has("v_ward") and giver.call(MAGIC) == "" and float(player.buffs()["v_ward"]["left"]) > 7.0,
		"KEPT SHIELD & BUFF: setup - the buff V Ward alone puts its 100-point magic shield up for 8 seconds")
	hit_m.call(40)
	calm.call()
	exact.call()
	_check(int(_shield_stat(player, MAGIC, "amount")) == 60, "KEPT SHIELD & BUFF: setup - 60 left on the buff's shield")
	_wear(player, "v_small_ring")
	exact.call()
	_check(int(_shield_stat(player, MAGIC, "amount")) == 60 and int(_shield_stat(player, MAGIC, "amount_total")) == 100 and _shield_stat(player, MAGIC, "left") < 0.0
		and player.buffs().has("v_ward") and giver.call(MAGIC) == "item:v_small_ring",
		"KEPT SHIELD & BUFF: a ring whose kept shield is 60 goes on over it - one shield of that kind: still 60 (the smaller kept shield adds nothing), now with no time limit of its own")
	player._tick_buffs(9.0)
	_check(not player.buffs().has("v_ward") and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 60 and int(_shield_stat(player, MAGIC, "amount_total")) == 60
		and up.call("item:v_small_ring"),
		"KEPT SHIELD & BUFF: the buff runs out - its share goes with it: what is left is the ring's 60 (the buff's bigger shield is not left to the smaller kept one)")
	inv.unequip("ring")
	exact.call()
	_wear(player, "v_plain_ring")
	exact.call()
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 100, "KEPT SHIELD & BUFF: setup - the ring's 100 for good")
	await cast_ward.call()
	hit_m.call(50)
	calm.call()
	exact.call()
	_check(int(_shield_stat(player, MAGIC, "amount")) == 50, "KEPT SHIELD & BUFF: setup - the buff on as well, 50 taken off the one shield")
	player._tick_buffs(9.0)
	_check(not player.buffs().has("v_ward") and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 50 and int(_shield_stat(player, MAGIC, "amount_total")) == 100,
		"KEPT SHIELD & BUFF: the buff runs out with 50 left - the ring's shield is that 50, not refilled to 100 (and not dropped either)")
	await cast_ward.call()
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 100 and up.call("item:v_plain_ring"), "KEPT SHIELD & BUFF: setup - the buff cast again over the ring's 50: the one shield is back to 100")
	player.shields.erase(MAGIC)   # 别的代码擦掉的: 记号还挂着、身上已经没了
	player._tick_buffs(9.0)
	_check(not player.buffs().has("v_ward") and not player.has_shield(MAGIC) and not up.call("item:v_plain_ring") and bool(player._kept_shields["item:v_plain_ring"]["broken"]),
		"KEPT SHIELD & BUFF: a kept shield still marked up while the buff of the same kind runs out - and the shield on the body is already gone, wiped by other code - counts as broken on the spot, not refilled")
	inv.unequip("ring")
	_wear(player, "v_plain_ring")
	exact.call()
	_check(not player.has_shield(MAGIC) and giver.call(MAGIC) == "item:v_plain_ring", "KEPT SHIELD & BUFF: ...and a broken one without a cooldown does not come back with the ring off and on")
	# 同一种护盾的两个增益: 时间短的那个到点, 身上剩的是另一个的(按它自己的钟)
	inv.unequip("ring")
	exact.call()
	await cast_ward.call()
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 100 and player.buffs().has("v_ward"), "KEPT SHIELD & BUFF: setup - the buff V Ward alone again, its 100")
	player._buffs["v_big_ward"] = {"left": 2.0, "total": 2.0, "stats": {}, "icon": "", "name": "V Big Ward", "armor": false, "shield": [_ward(MAGIC, 500.0)], "rank": 1}
	player.gain_shield_spec(_ward(MAGIC, 500.0), 2.0)
	_check(player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 500 and float(player._buffs["v_big_ward"]["left"]) < float(player._buffs["v_ward"]["left"]),
		"KEPT SHIELD & BUFF: setup - a second buff bringing the same kind of shield (500, 2 seconds) over V Ward's 100: one shield of 500")
	hit_m.call(450)
	calm.call()
	exact.call()
	_check(int(_shield_stat(player, MAGIC, "amount")) == 50, "KEPT SHIELD & BUFF: setup - 450 taken off the one shield: 50 left")
	player._tick_buffs(2.5)
	_check(not player.buffs().has("v_big_ward") and player.buffs().has("v_ward") and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 50
		and int(_shield_stat(player, MAGIC, "amount_total")) == 100 and is_equal_approx(_shield_stat(player, MAGIC, "left"), float(player.buffs()["v_ward"]["left"])),
		"KEPT SHIELD & BUFF: the short one runs out - its share goes with it: what is left is V Ward's, on V Ward's own clock (a 100-point shield) - and no more than the 50 that was left, not refilled")
	_wear(player, "v_timed_ring")
	exact.call()
	await cast_ward.call()
	player._tick_shields(4.5)
	player._tick_buffs(4.5)
	player._tick_kept_shields(4.5)
	_check(player.has_shield(MAGIC) and player.buffs().has("v_ward") and not up.call("item:v_timed_ring") and int(_shield_stat(player, MAGIC, "amount")) == 100
		and float(player.buffs()["v_ward"]["left"]) < 4.0 and is_equal_approx(_shield_stat(player, MAGIC, "left"), float(player.buffs()["v_ward"]["left"])),
		"KEPT SHIELD & BUFF: the ring's 4 seconds run out under the buff - what stays is the buff's shield, on the buff's own clock")
	player._tick_buffs(4.0)
	_check(not player.has_shield(MAGIC) and player.shields.is_empty(), "KEPT SHIELD & BUFF: ...and when the buff runs out too, nothing is left")

	# ---- 重算能力(来源没变)不动它; 死了 / 重生不丢也不补; 碎过的重生还是碎过的
	inv.unequip("ring")
	exact.call()
	_check(player.shields.is_empty(), "KEPT SHIELD: setup - nothing on")
	_wear(player, "v_plain_coat")   # 新的一件: 前面那件碎过了, 同一个来源穿回来不是新的
	exact.call()
	hit_p.call(30)
	calm.call()
	for i in 3:
		player._refresh_stats()
	exact.call()
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 70, "KEPT SHIELD: recomputing the stats (a buff ending, a potion, a level...) with the source unchanged leaves the shield as it is - 70, not refilled")
	player.die()
	_check(player.is_dead() and player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 70, "KEPT SHIELD: dying does not drop a kept shield")
	player.hitstop = 0.0
	player.reset(player.global_position)
	exact.call()
	_check(player.has_shield(PHYSICAL) and int(_shield_stat(player, PHYSICAL, "amount")) == 70, "KEPT SHIELD: ...nor does coming back to life - still the 70, not refilled")
	hit_p.call(150)
	calm.call()
	exact.call()
	player.die()
	player.hitstop = 0.0
	player.reset(player.global_position)
	exact.call()
	_check(not player.has_shield(PHYSICAL) and not up.call("item:v_stone_coat"), "KEPT SHIELD: a broken one is still broken after dying and coming back")

	# ---- 读档: 常驻的护盾不存盘——开局 / 读档都是新的一面(被吃过的补满, 碎过的也回来)
	inv.unequip("top")
	_wear(player, "v_fresh_coat")
	_wear(player, "v_cool_ring")
	exact.call()
	hit_p.call(350)
	calm.call()
	hit_m.call(150)
	calm.call()
	exact.call()
	_check(int(_shield_stat(player, PHYSICAL, "amount")) == 250 and not player.has_shield(MAGIC), "KEPT SHIELD SAVE: setup - the coat's shield eaten to 250, the ring's broken")
	var data := player.to_save()
	await _drop(main)
	var main2 := await _spawn_main()
	var again := _player(main2)
	again.apply_save(data)
	_pacify(main2)
	_check(again.has_shield(PHYSICAL) and int(_shield_stat(again, PHYSICAL, "amount")) == 300 and int(_shield_stat(again, PHYSICAL, "layers")) == 2 and again.has_shield(MAGIC)
		and int(_shield_stat(again, MAGIC, "amount")) == 100 and again.inventory.equipped.has("ring") and again.inventory.equipped["ring"].def.id == "v_cool_ring",
		"KEPT SHIELD SAVE: a kept shield is not saved - loading the character puts every worn source's shield up anew: the coat's 300 x 2, the ring's back from broken")

	# ---- 怪物的招: 增益段带的护盾落在增益落在的人身上、跟着增益的时间; 盾还是满的不再放, 被打掉过才放; 到点跟着没; 死了的不给
	var battle2: BattleSpace = main2.get_node("Battle")
	again.global_position = _at(main2, Vector2(300.0, lane))
	again.facing = 1
	await _step(2)
	var warden := _spawn_monster(main2, "v_warden", Vector2(640.0, lane))
	var near := _spawn_monster(main2, "v_grunt", Vector2(680.0, lane))
	var far := _spawn_monster(main2, "v_grunt", Vector2(900.0, lane))
	await _step(2)
	_check(warden.skills.size() == 3 and warden._worth_it(warden.skills[1]) and not near.has_shield(MAGIC) and not warden.has_shield(MAGIC) and not far.has_buff("V Circle Ward"),
		"MONSTER BUFF SHIELD: setup - the warden, a mate inside the 120 x 40 ellipse, one outside; nobody carries anything; the circle move is worth casting")
	var got: Array = []
	battle2.buff_applied.connect(func(m: Entity, b: Dictionary, _s: Entity) -> void: got.append([m, str(b["name"])]))
	var cast := func(i: int, what: Callable) -> bool:
		warden.hitstop = 0.0
		warden._skill_cooldowns.fill(0.0)
		warden.start_attack(warden.skills[i])
		var ok := await _until(what, 30)
		await _until(func() -> bool: return warden.state != Entity.State.ATTACK, 60)
		return ok
	var warded: bool = await cast.call(1, func() -> bool: return near.has_buff("V Circle Ward"))
	_check(warded and near.has_buff("V Circle Ward") and warden.has_buff("V Circle Ward") and not far.has_buff("V Circle Ward")
		and near.has_shield(MAGIC) and int(_shield_stat(near, MAGIC, "amount")) == 200 and int(_shield_stat(near, MAGIC, "amount_total")) == 200 and int(_shield_stat(near, MAGIC, "layers")) == 1
		and warden.has_shield(MAGIC) and int(_shield_stat(warden, MAGIC, "amount")) == 200 and not far.has_shield(MAGIC)
		and is_equal_approx(_shield_stat(near, MAGIC, "left"), near.buff_left("V Circle Ward")) and got == [[warden, "V Circle Ward"], [near, "V Circle Ward"]],
		"MONSTER BUFF SHIELD: the warden's circle move puts its buff on itself and the mate inside the ellipse, not the one outside - and each of them gets the buff's 200-point magic shield for the buff's 4 seconds; buff_applied names both")
	_check(not warden._worth_it(warden.skills[1]), "MONSTER BUFF SHIELD: while they all carry the buff with its shield intact, the move is not worth casting again")
	var magic_hit := AttackDef.make({"damage": 50, "magic": true, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var ate := near.take_hit(again, Hitbox.new(again, magic_hit))
	_check(ate == 0 and near.hp == near.max_hp and int(_shield_stat(near, MAGIC, "amount")) == 150 and warden._worth_it(warden.skills[1]),
		"MONSTER BUFF SHIELD: a magic hit on the mate is absorbed whole by the buff's shield (150 left) - and with the shield eaten into, the move is worth casting again")
	warded = await cast.call(1, func() -> bool: return int(_shield_stat(near, MAGIC, "amount")) == 200)
	_check(warded and int(_shield_stat(near, MAGIC, "amount")) == 200 and _shield_stat(near, MAGIC, "left") > 3.0, "MONSTER BUFF SHIELD: casting it again fills the shield back to 200 and its time to 4 seconds (the buff's own refresh)")
	near._tick_buffs(4.5)
	_check(not near.has_buff("V Circle Ward") and not near.has_shield(MAGIC), "MONSTER BUFF SHIELD: when the buff runs out its shield goes with it")
	got.clear()
	var skinned: bool = await cast.call(0, func() -> bool: return warden.has_buff("V Stone Skin"))
	_check(skinned and warden.has_shield(PHYSICAL) and int(_shield_stat(warden, PHYSICAL, "amount")) == 300 and int(_shield_stat(warden, PHYSICAL, "layers")) == 2
		and is_equal_approx(_shield_stat(warden, PHYSICAL, "left"), warden.buff_left("V Stone Skin")) and warden.has_super_armor() and not near.has_shield(PHYSICAL) and got == [[warden, "V Stone Skin"]],
		"MONSTER BUFF SHIELD: the self move gives the warden a 300 x 2 physical shield for 6 seconds - super armour with it, as any physical shield - and nothing to the mates")
	var skin_hit := AttackDef.make({"damage": 100, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var skin_damage := maxi(1, roundi(Hitbox.new(again, skin_hit).damage() * 200.0 / (200.0 + float(warden.defense))))   # 这一下按公式能打多少(攻方的攻击力、它的防御)
	var through := warden.take_hit(again, Hitbox.new(again, skin_hit))
	_check(through == 0 and warden.hp == warden.max_hp and int(_shield_stat(warden, PHYSICAL, "amount")) == 300 - skin_damage and warden.has_super_armor(), "MONSTER BUFF SHIELD: a physical hit on it is absorbed")

	warden._tick_buffs(10.0)
	_check(not warden.has_shield(PHYSICAL) and not warden.has_shield(MAGIC) and not warden.has_super_armor(), "MONSTER BUFF SHIELD: its buffs run out - both shields go with them, the super armour too")
	far.die()
	warden.hitstop = 0.0
	warden._skill_cooldowns.fill(0.0)
	warden.start_attack(warden.skills[1])
	await _step(20)
	_check(far.is_dead() and not far.has_buff("V Circle Ward") and not far.has_shield(MAGIC), "MONSTER BUFF SHIELD: a dead mate is given neither the buff nor its shield")
	# 同一种护盾的两个增益: 时间短的那个到点, 身上剩的是另一个的(不多不少)
	var big_ward := {"name": "V Big Ward", "time": 2.0, "stats": {}, "armor": false, "shield": [_ward(MAGIC, 500.0)]}
	near.apply_buff(big_ward, warden)
	near.gain_shield_spec(_ward(MAGIC, 500.0), 2.0)
	_check(near.has_buff("V Big Ward") and near.has_buff("V Circle Ward") and int(_shield_stat(near, MAGIC, "amount")) == 500,
		"MONSTER BUFF SHIELD: setup - a second buff of the same kind of shield (500, 2 seconds) over the circle ward's 200 (4 seconds): one shield of 500")
	var bit: int = near.take_hit(again, Hitbox.new(again, AttackDef.make({"damage": 350, "magic": true, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})))
	var bit_left := int(_shield_stat(near, MAGIC, "amount"))
	_check(bit == 0 and bit_left == 150, "MONSTER BUFF SHIELD: setup - a 350 magic hit leaves 150 of the 500")
	near._tick_buffs(2.5)
	_check(not near.has_buff("V Big Ward") and near.has_buff("V Circle Ward") and near.has_shield(MAGIC) and int(_shield_stat(near, MAGIC, "amount")) == bit_left
		and int(_shield_stat(near, MAGIC, "amount_total")) == 200 and is_equal_approx(_shield_stat(near, MAGIC, "left"), near.buff_left("V Circle Ward")),
		"MONSTER BUFF SHIELD: the short one runs out - its share goes with it: what is left is the circle ward's (a 200-point shield) on its own clock - and no more than the 150 that was left, not refilled")
	near._tick_buffs(2.0)
	_check(not near.has_buff("V Circle Ward") and not near.has_shield(MAGIC), "MONSTER BUFF SHIELD: ...and when that runs out too, nothing is left")
	# 地牢的难度: 盾值跟着生命放大(次数 / 层数不动), 怪物表里的不碰
	var room := _room(main2)
	var spawned: Monster = MonsterDB.spawn("v_warden")
	var saved_level: int = room.level
	var saved_diff: GameData.DifficultyDef = room.difficulty
	room.level = 5
	var hard := GameData.DifficultyDef.new()
	hard.hp = 2.0
	hard.damage = 1.5
	room.difficulty = hard
	room._scale_monster(spawned)
	var hp_scale := (1.0 + Room.HP_PER_LEVEL * 4.0) * hard.hp   # 盾值跟着生命放大: 等级的 + 难度的
	_check(spawned.skills.size() == 3 and _shields_text(spawned.skills[0].buff["shield"]) == "0:%dx2" % roundi(300.0 * hp_scale) and _shields_text(spawned.skills[1].buff["shield"]) == "1:%d" % roundi(200.0 * hp_scale)
		and is_equal_approx(hp_scale, 4.0) and _shields_text(spawned.skills[2].buff["shield"]) == "0:2 hitsx2" and MonsterDB.monster("v_warden").skills[0].attack.buff["shield"][0].amount.at(1) == 300.0,
		"MONSTER BUFF SHIELD SCALING: a dungeon scales the amounts in a spawned monster's buff shields as it scales its HP (level 5 on a x2 difficulty: x4, 300 -> 1200, 200 -> 800), not hit counts or layers; the table is untouched")

	room.level = saved_level
	room.difficulty = saved_diff
	spawned.free()
	await _drop(main2)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	ItemDB._reset()
	ItemDB.ensure_loaded()
	TraitDB._reset()
	TraitDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and ItemDB.errors.is_empty() and TraitDB.errors.is_empty() and MonsterDB.errors.is_empty() and not SkillDB.has("v_skin") and not ItemDB.has("v_ward_ring")
		and not MonsterDB.has("v_warden"),
		"KEPT SHIELD: the real skill / item / trait / monster tables are back after the test ones")

# ---------------------------------------------------------------- 护盾的别的来源(任务 81): 界面
## 装备提示框里的护盾行(怎么来、待多久)、被动技能的提示框、特性窗口的一行、人物状态条上的常驻护盾(没有时间的 / 带时间的)、
## 怪物头顶的信息(增益 + 它带的护盾)、增益落在谁头上飘名字、中文
func _test_shield_sources_ui() -> void:
	var PHYSICAL: int = CharacterDB.Shield.PHYSICAL
	var MAGIC: int = CharacterDB.Shield.MAGIC
	_use_skills(_shield_source_skills())
	_use_shield_gear()
	_use_shield_move_probes()
	_use_traits(_shield_source_traits())
	_check(SkillDB.errors.is_empty() and ItemDB.errors.is_empty() and MonsterDB.errors.is_empty() and TraitDB.errors.is_empty(), "KEPT SHIELD UI: setup - the probe tables read clean")
	var main := await _spawn_main()
	var player := _player(main)
	var inv := player.inventory
	var book := player.skills
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var traits_ui: CanvasLayer = main.get_node("TraitUI")
	_pacify(main)
	await _mouse_move(OUTSIDE)
	var lane := 416.0
	player.global_position = _at(main, Vector2(300.0, lane))
	player.max_hp = 5000
	player.hp = 5000
	var strip = skills_ui._buff_strip
	var pairs := func(box: Control) -> Dictionary:
		var rows := {}
		var labels: Array = box.get_children()
		for i in range(0, labels.size() - 1, 2):
			rows[labels[i].text] = labels[i + 1].text
		return rows
	var at := func(ref: Inventory.Ref) -> Vector2:
		return items.slot_view(ref).get_global_rect().get_center()

	# ---- 状态条: 穿着带盾的装备, 物品栏上面那一排列着它的护盾(没有时间的没有秒数, 有时间的写着秒数)
	_check(strip.statuses.is_empty(), "KEPT SHIELD UI: at first the status strip above the inventory is empty")
	_wear(player, "v_stone_coat")
	_wear(player, "v_timed_ring")
	await _step(2)
	var listed: Array = strip.statuses
	_check(listed.size() == 2 and str(_status_at(listed, 0, "name", "")) == "Physical Shield" and int(_status_at(listed, 0, "amount")) == 100 and float(_status_at(listed, 0, "left", 0.0)) < 0.0
		and str(_status_at(listed, 1, "name", "")) == "Magic Shield" and int(_status_at(listed, 1, "amount")) == 100 and float(_status_at(listed, 1, "left", 0.0)) > 3.0
		and _status_at(listed, 0, "color", Color.BLACK) == CharacterDB.SHIELD_COLORS[PHYSICAL] and _status_at(listed, 1, "color", Color.BLACK) == CharacterDB.SHIELD_COLORS[MAGIC]
		and bool(_status_at(listed, 1, "timed", false)) and not bool(_status_at(listed, 0, "timed", false)),
		"KEPT SHIELD UI: the status strip lists a kept shield like any other - one per kind: name, colour, amount, time - with no buff icon of its own; one with a time limit of its own is marked timed (its seconds go on its icon), one without is not")
	_check(StatusIcons.fill_of(_status_row(listed, 0)) == 1.0 and StatusIcons.corner_text(_status_row(listed, 0)) == "100" and StatusIcons.time_text(_status_row(listed, 0)) == ""
		and StatusIcons.corner_text(_status_row(listed, 1)) == "100" and StatusIcons.time_text(_status_row(listed, 1)) == "4",
		"KEPT SHIELD UI: a kept shield with no time shows no seconds, one with a time shows them counting down")
	player._buffs["v_ward"] = {"left": 8.0, "total": 8.0, "stats": {}, "icon": "", "name": "V Ward", "armor": false, "shield": [_ward(MAGIC, 100.0)], "rank": 1}
	player.gain_shield_spec(_ward(MAGIC, 100.0), 8.0)
	await _step(2)
	listed = strip.statuses
	var magic_row := -1
	for i in listed.size():
		if str(_status_at(listed, i, "name", "")) == "Magic Shield":
			magic_row = i
	_check(player.buffs().has("v_ward") and strip.buffs.has("v_ward") and magic_row >= 0 and not bool(_status_at(listed, magic_row, "timed", false))
		and float(_status_at(listed, magic_row, "left", 0.0)) > 7.0,
		"KEPT SHIELD UI: while a buff carries a shield of the same kind the seconds are on the buff's own icon - the shield's icon is not marked timed, kept with a time limit or not")
	player._tick_buffs(9.0)
	await _step(2)

	# ---- 装备的提示框: 属性那一块里每种护盾一行(它做什么 + 怎么来、待多久); 只带护盾的也显示这一块
	await _press("toggle_inventory")
	await _step(2)
	_check(items.is_open(), "KEPT SHIELD UI: setup - the inventory window is open")
	await _mouse_move(at.call(Inventory.Ref.equip("top")))
	await _step(2)
	var rows: Dictionary = pairs.call(items._tt_stats)
	_check(items._tt_stats.visible and rows.get("Physical Shield", "") == "Absorbs 100 physical damage  ·  Super Armor", "KEPT SHIELD UI: the tooltip of the worn coat lists its shield in the stats block - what it does  %s" % str(rows))
	await _mouse_move(at.call(Inventory.Ref.equip("ring")))
	await _step(2)
	rows = pairs.call(items._tt_stats)
	_check(items._tt_stats.visible and rows.get("Magic Shield", "") == "Absorbs 100 magic damage  ·  no control / debuff from magic hits  ·  no magic damage over time  ·  4 s", "KEPT SHIELD UI: ...one with a time limit says how long it stays  %s" % str(rows))
	inv.add(ItemDB.item("v_ward_ring"))
	inv.add(ItemDB.item("v_ward_only"))
	await _step(2)
	await _mouse_move(at.call(_ref_of(inv, "v_ward_ring")))
	await _step(2)
	rows = pairs.call(items._tt_stats)
	_check(items._tt_stats.visible and rows == {"Magic Shield": "Absorbs 120 magic damage  ·  no control / debuff from magic hits  ·  no magic damage over time  ·  3 s  ·  cooldown 30 s  ·  when hit"},
		"KEPT SHIELD UI: the DNF-mobile style one in the bag - time, cooldown and the trigger, in that order  %s" % str(rows))
	await _mouse_move(at.call(_ref_of(inv, "v_ward_only")))
	await _step(2)
	rows = pairs.call(items._tt_stats)
	_check(items._tt_stats.visible and rows == {"Physical Shield": "Blocks 2 physical hits  ·  2 layers  ·  Super Armor"}, "KEPT SHIELD UI: a piece that carries nothing but a hit shield shows that line alone  %s" % str(rows))
	await _press("toggle_inventory")

	# ---- 被动技能的提示框: 护盾那一行按等级(括号里是下一级), 接着怎么来、待多久
	book.add_sp(1000)
	book.learn("v_skin", 1)
	await _step(2)
	await _mouse_move(OUTSIDE)
	await _press("toggle_skills")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("v_skin").get_global_rect().get_center())
	await _step(2)
	var skill_rows := _tooltip_rows(skills_ui)
	_check(skill_rows.get("Physical Shield", "") == "Absorbs 100  (150) physical damage  ·  Super Armor  ·  8 s  ·  cooldown 4 s",
		"KEPT SHIELD UI: a passive's tooltip has the shield's row with the next rank in brackets and how it comes and how long it stays  %s" % str(skill_rows))
	await _press("toggle_skills")
	await _mouse_move(OUTSIDE)
	await _step(2)

	# ---- 特性窗口: 一项的效果那一行里接一段护盾
	player.traits.levels["v_guard"] = 1
	player.traits.changed.emit()
	traits_ui.toggle_window()
	await _step(2)
	var row := -1
	for i in traits_ui.row_count():
		if traits_ui.row_id(i) == "v_guard":
			row = i
	var row_text: String = traits_ui.row_effect_text(row) if row >= 0 else "(no row)"
	_check(traits_ui.is_open() and row >= 0 and row_text == "Strength +2  (+2)  ·  Physical Shield  Absorbs 80  (120) physical damage  ·  Super Armor  ·  5 s  ·  cooldown 3 s",
		"KEPT SHIELD UI: the trait window's line for the trait appends its shield after the stat bonus  [%s]" % row_text)
	traits_ui.toggle_window()
	await _step(2)

	# ---- 怪物: 增益段的护盾落在谁身上——头顶飘增益的名字, 头顶的信息写着增益和护盾(盾值 + 秒数), 盾被吃掉跟着变
	player.global_position = _at(main, Vector2(300.0, lane))
	player.facing = 1
	await _step(2)
	var warden := _spawn_monster(main, "v_warden", Vector2(640.0, lane))
	var near := _spawn_monster(main, "v_grunt", Vector2(680.0, lane))
	await _step(2)
	_check(near.tag != null and not near.tag.visible and near.tag.status_text() == "", "MONSTER BUFF SHIELD UI: an ordinary monster carrying nothing keeps its tag hidden")
	warden.start_attack(warden.skills[1])
	var got := await _until(func() -> bool: return near.has_buff("V Circle Ward"), 20)
	await _step(2)
	var ward_float := _floating_node(main, "V Circle Ward")
	_check(got and near.tag.visible and near.tag.status_text() == "Magic Shield 200 (4 s)  ·  V Circle Ward 4" and ward_float != null and ward_float.color == Monster.BUFF_COLOR
		and warden.tag.visible and warden.tag.status_text() == "Magic Shield 200 (4 s)  ·  V Circle Ward 4",
		"MONSTER BUFF SHIELD UI: the buff's name floats over each target in the buff colour, and the tag above each keeps its status line - the buff with its seconds, then the shield it brought with its amount and seconds  [%s / %s]"
		% [near.tag.status_text(), warden.tag.status_text()])
	await _until(func() -> bool: return warden.state == Entity.State.IDLE, 40)
	var ate := near.take_hit(player, Hitbox.new(player, AttackDef.make({"damage": 50, "magic": true, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})))
	await _step(2)
	_check(ate == 0 and near.tag.visible and near.tag.status_text().begins_with("Magic Shield 150 (") and near.hp == near.max_hp, "MONSTER BUFF SHIELD UI: a hit eaten by the shield shows on the tag - 150 left  [%s]" % near.tag.status_text())

	# ---- 中文
	await _mouse_move(OUTSIDE)
	await _press("toggle_inventory")
	await _step(2)
	await _mouse_move(at.call(Inventory.Ref.equip("top")))
	await _step(2)
	await _press("switch_language")
	await _step(3)
	var zh_coat := str(pairs.call(items._tt_stats))
	await _mouse_move(at.call(Inventory.Ref.equip("ring")))
	await _step(2)
	var zh_ring := str(pairs.call(items._tt_stats))
	await _mouse_move(at.call(_ref_of(inv, "v_ward_ring")))
	await _step(2)
	var zh_ward := str(pairs.call(items._tt_stats))
	var zh_tag := near.tag.status_text()
	_check(I18n.current() == "zh_CN" and zh_coat == '{ "物理护盾": "吸收 100 点物理伤害  ·  霸体" }' and zh_ring == '{ "魔法护盾": "吸收 100 点魔法伤害  ·  魔法攻击的控制 / 减益无效  ·  魔法持续伤害无效  ·  4 秒" }'
		and zh_ward == '{ "魔法护盾": "吸收 120 点魔法伤害  ·  魔法攻击的控制 / 减益无效  ·  魔法持续伤害无效  ·  3 秒  ·  冷却 30 秒  ·  挨打时触发" }' and zh_tag == "魔法护盾 150 (4 秒)  ·  V Circle Ward 4",
		"KEPT SHIELD UI: after F2 the gear tooltips' shield rows and the names above the monster are in Chinese  [%s / %s / %s / %s]" % [zh_coat, zh_ring, zh_ward, zh_tag])
	await _press("switch_language")
	await _step(3)
	_check(I18n.current() == "en" and str(pairs.call(items._tt_stats)) == '{ "Magic Shield": "Absorbs 120 magic damage  ·  no control / debuff from magic hits  ·  no magic damage over time  ·  3 s  ·  cooldown 30 s  ·  when hit" }' and near.tag.status_text().begins_with("Magic Shield 150 (4 s)"),
		"KEPT SHIELD UI: ...and back in English")
	await _mouse_move(OUTSIDE)
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	ItemDB._reset()
	ItemDB.ensure_loaded()
	TraitDB._reset()
	TraitDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and ItemDB.errors.is_empty() and TraitDB.errors.is_empty() and MonsterDB.errors.is_empty(),
		"KEPT SHIELD UI: the real skill / item / trait / monster tables are back after the test ones")

	# ---- 截图脚本要能编译(同任务 80: 合并两个任务的改动时它被手解坏过一次)
	var capture_broken: String = _capture_compiles()
	_check(capture_broken == "", "CAPTURE SCRIPT: tests/capture.gd, capture_base.gd and every file under tests/shots/ compile - the screenshot suite needs them (a merge that breaks one is caught here, not at the next capture)")
