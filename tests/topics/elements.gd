extends "res://tests/harness.gd"
## 测试的主题之一: 属强 / 属抗 / 异常状态 / 属性攻击。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

# ---------------------------------------------------------------- 属性强化 / 抗性、异常状态: 配置
## data/ailments.json、character.json 的 combat.element / combat.ailment、属性键 el_* / res_* / ailment_resist: 读出来的值;
## 写坏了每一处都报出来、换成能用的; 几条公式(发动几率、免疫、控制类的持续时间、持续伤害每一跳)
func _test_elements_config() -> void:
	AilmentDB.ensure_loaded()
	CharacterDB.ensure_loaded()
	ItemDB.ensure_loaded()
	_check(AilmentDB.errors.is_empty(), "AILMENT CONFIG: ailments.json loads without errors  %s" % str(AilmentDB.errors))
	var burn := AilmentDB.ailment("burn")
	var stun := AilmentDB.ailment("stun")
	var freeze := AilmentDB.ailment("freeze")
	var root := AilmentDB.ailment("root")
	_check(AilmentDB.ids() == ["bleed", "poison", "burn", "shock", "stun", "freeze", "root", "frost", "sleep", "petrify", "confuse", "blind", "curse", "armor_break"] and burn != null and burn.display_name == "Burn" and burn.type == AilmentDef.Type.DOT and burn.magic
		and burn.color == Color("ff9a3d") and not burn.controls() and not burn.stops(),
		"AILMENT CONFIG: the table lists its ailments in order (the six kinds of task 83 come after Frost); Burn is a magic damage-over-time ailment with a color of its own")
	_check(AilmentDB.ailment("bleed").type == AilmentDef.Type.DOT and not AilmentDB.ailment("bleed").magic and AilmentDB.ailment("poison").magic and AilmentDB.ailment("shock").magic
		and stun != null and stun.type == AilmentDef.Type.STUN and stun.controls() and stun.stops() and not stun.magic
		and freeze != null and freeze.type == AilmentDef.Type.FREEZE and freeze.controls() and freeze.stops()
		and root != null and root.type == AilmentDef.Type.ROOT and root.controls() and not root.stops(),
		"AILMENT CONFIG: Bleed goes by physical attack, the other damage-over-time ones by magic; Stun and Freeze stop their target, Root only stops it from walking")
	_check(is_equal_approx(AilmentDB.interval(), 0.5) and AilmentDB.has("burn") and not AilmentDB.has("nope") and AilmentDB.ailment("nope") == null
		and AilmentDB.controls("stun") and AilmentDB.controls("root") and not AilmentDB.controls("burn") and not AilmentDB.controls("nope"),
		"AILMENT CONFIG: damage over time ticks every 0.5 s; a kind that is not in the table is nothing")

	# 写坏的表: 每一处各报一条, 能用的留下、坏值换成能用的
	AilmentDB._reset()
	AilmentDB._parse({"interval": 0, "ailments": ["junk", {"name": "No Id"}, {"id": "noid"}, {"id": "dup", "name": "Dup", "type": "stun"},
		{"id": "dup", "name": "Dup", "type": "stun"}, {"id": "odd", "name": "Odd", "type": "nap", "extra": 1}, {"id": "c", "name": "C", "magic": "yes", "color": "red"}]})
	AilmentDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := AilmentDB.errors
	_check(bad.size() == 10 and _reports(bad, "interval 要 > 0") and _reports(bad, "不是一个对象") and _reports(bad, "要有 id 和 name") and _reports(bad, "id 重复")
		and _reports(bad, "type 只能是") and _reports(bad, "不认识的字段") and _reports(bad, "magic 只能是") and _reports(bad, "color 不是"),
		"AILMENT VALIDATION: every problem in a broken table is reported - a bad beat, junk, a missing id or name, a duplicate id, an unknown type / field, a missing type, a bad magic flag / color (%d)  %s" % [bad.size(), str(bad)])
	_check(AilmentDB.ids() == ["dup", "odd", "c"] and is_equal_approx(AilmentDB.interval(), 0.5) and AilmentDB.ailment("odd").type == AilmentDef.Type.DOT
		and AilmentDB.ailment("c").type == AilmentDef.Type.DOT and not AilmentDB.ailment("c").magic and AilmentDB.ailment("c").color == Color.WHITE and AilmentDB.ailment("dup").type == AilmentDef.Type.STUN,
		"AILMENT VALIDATION: the usable entries are kept and broken values replaced (the default beat, damage over time, physical, white)")
	AilmentDB._reset()
	AilmentDB._parse({"ailments": [{"id": "only"}]})
	AilmentDB._loaded = true
	_check(AilmentDB.errors.size() == 2 and _reports(AilmentDB.errors, "要有 id 和 name") and _reports(AilmentDB.errors, "一种异常状态都没有") and AilmentDB.ids().is_empty(),
		"AILMENT VALIDATION: an entry without a name is dropped - a table left without a single ailment is reported")
	AilmentDB._reset()
	AilmentDB.ensure_loaded()
	_check(AilmentDB.errors.is_empty() and AilmentDB.ids().size() == 14, "AILMENT VALIDATION: the real table loads again after the broken one")

	# 判定段上那一块的共同检查(SkillDB / MonsterDB 都走它): 种类要在表里, 持续伤害要写伤害(1 级和最高级都 > 0), 控制类的不带伤害
	var problems: Array = []
	_check(not AilmentDB.check_spec({"kind": "nope", "chance": 100.0, "time": 1.0}, 1, "x", problems) and problems.size() == 1 and str(problems[0]).contains("不存在"),
		"AILMENT SPEC: a kind that is not in the table is reported and the block is not taken")
	problems.clear()
	var fading := SkillDef.Scaled.new()
	fading.base = 10.0
	fading.step = -2.0
	_check(not AilmentDB.check_spec({"kind": "burn", "chance": 100.0, "time": 1.0}, 1, "x", problems) and problems.size() == 1 and str(problems[0]).contains("要写 damage")
		and not AilmentDB.check_spec({"kind": "burn", "chance": 100.0, "time": 1.0, "damage": fading}, 10, "x", problems) and problems.size() == 2,
		"AILMENT SPEC: damage over time needs a damage that is above 0 at the first rank and at the top rank")
	problems.clear()
	var control := {"kind": "stun", "chance": 100.0, "time": 1.0, "damage": 5.0}
	_check(AilmentDB.check_spec(control, 1, "x", problems) and problems.size() == 1 and str(problems[0]).contains("不用写 damage") and not control.has("damage")
		and AilmentDB.check_spec({"kind": "burn", "chance": 100.0, "time": 1.0, "damage": 5.0}, 1, "x", problems) and problems.size() == 1,
		"AILMENT SPEC: a control ailment does not damage - a damage written on it is reported and dropped; a well-formed block passes")

	# character.json 的 combat.element / combat.ailment
	_check(CharacterDB.element_divisor() == 220.0 and is_equal_approx(CharacterDB.element_scale(22.0, 0.0), 1.1) and is_equal_approx(CharacterDB.element_scale(0.0, 22.0), 0.9)
		and is_equal_approx(CharacterDB.element_scale(10.0, 10.0), 1.0) and is_equal_approx(CharacterDB.element_scale(-22.0, 22.0), 0.8)
		and CharacterDB.ailment_immune_resist() == 200.0 and CharacterDB.ailment_chance_per_level() == 2.0 and CharacterDB.ailment_immune_gap() == 50 and CharacterDB.ailment_time_per_level() == 1.0,
		"ELEMENT CONFIG: 22 Strengthening over the target's Resistance make an elemental hit 10% harder (22 under: 10% softer); the ailment rules are DNF's 200 / 2% / 50 levels / 1%")
	CharacterDB._reset()
	CharacterDB._parse({"combat": {"element": 5, "ailment": "nope", "extra": 1}})
	CharacterDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	bad = CharacterDB.errors
	_check(bad.size() == 5 and str(bad).count("不能都是 0") == 2 and _reports(bad, "combat 里有不认识的字段 'extra'") and _reports(bad, "缺少 element") and _reports(bad, "缺少 ailment")
		and is_equal_approx(CharacterDB.element_divisor(), 220.0) and CharacterDB.ailment_immune_gap() == 50,
		"ELEMENT VALIDATION: an unknown field and a rule block that is not an object are reported (the other two come from the bare-bones config); the rules keep their defaults (%d)  %s" % [bad.size(), str(bad)])
	CharacterDB._reset()
	CharacterDB._parse({"combat": {"element": {"divisor": 0}, "ailment": {"immune": -5, "level_chance": -1, "immune_gap": 0, "level_time": -2, "extra": 1}}})
	CharacterDB._loaded = true
	bad = CharacterDB.errors
	_check(bad.size() == 8 and _reports(bad, "combat.element.divisor 要 > 0") and _reports(bad, "combat.ailment.immune 要 > 0") and _reports(bad, "combat.ailment.level_chance")
		and _reports(bad, "combat.ailment.immune_gap") and _reports(bad, "combat.ailment.level_time") and _reports(bad, "不认识的字段 'extra'")
		and is_equal_approx(CharacterDB.element_divisor(), 220.0) and CharacterDB.ailment_immune_resist() == 200.0 and CharacterDB.ailment_chance_per_level() == 2.0
		and CharacterDB.ailment_immune_gap() == 50 and CharacterDB.ailment_time_per_level() == 1.0,
		"ELEMENT VALIDATION: a divisor / immunity of 0 or less, negative per-level numbers and a gap under 1 are reported and fall back to the defaults (%d)  %s" % [bad.size(), str(bad)])
	CharacterDB._reset()
	CharacterDB._parse({"combat": {"element": {"divisor": 100}, "ailment": {"immune": 150, "level_chance": 5, "immune_gap": 10, "level_time": 3}}})
	CharacterDB._loaded = true
	_check(CharacterDB.errors.size() == 2 and str(CharacterDB.errors).count("不能都是 0") == 2 and is_equal_approx(CharacterDB.element_divisor(), 100.0) and is_equal_approx(CharacterDB.element_scale(10.0, 0.0), 1.1)
		and CharacterDB.ailment_immune_resist() == 150.0 and CharacterDB.ailment_chance_per_level() == 5.0 and CharacterDB.ailment_immune_gap() == 10 and CharacterDB.ailment_time_per_level() == 3.0,
		"ELEMENT VALIDATION: the rules can be tuned in the config - a divisor of 100 makes 10 points 10%%, and the ailment numbers follow suit (the two errors are the bare-bones config's)  %s" % str(CharacterDB.errors))
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	_check(CharacterDB.errors.is_empty(), "ELEMENT VALIDATION: the real config loads again after the broken one")

	# 属性键: 四种属性、编号、el_<id> / res_<id>
	_check(ItemDB.ELEMENTS == ["fire", "ice", "light", "dark"] and ItemDB.element_index("light") == 2 and ItemDB.element_index("nope") == -1 and ItemDB.element_name(1) == "Ice"
		and AttackDef.element_of("dark") == AttackDef.Element.DARK and AttackDef.element_of("nope") == AttackDef.Element.NONE and AttackDef.element_id(AttackDef.Element.FIRE) == "fire"
		and AttackDef.element_id(AttackDef.Element.NONE) == "" and ItemDB.element_stat({"el_fire": 12.0, "res_fire": 3.0}, 0) == 12.0
		and ItemDB.element_stat({"el_fire": 12.0, "res_fire": 3.0}, 0, true) == 3.0 and ItemDB.element_stat({"el_fire": 12.0}, 3) == 0.0,
		"ELEMENT CONFIG: the four elements are fire / ice / light / dark, numbered like AttackDef.Element, with the stat keys el_<id> (Strengthening) / res_<id> (Resistance)")
	_check(ItemDB.STAT_INFO["el_fire"]["name"] == "Fire Strengthening" and ItemDB.STAT_INFO["res_ice"]["kind"] == "int" and ItemDB.STAT_INFO["ailment_resist"]["name"] == "Status Ailment Resistance"
		and ItemDB.ELEMENT_NAMES == ["Fire", "Ice", "Light", "Dark"] and ItemDB.ELEMENT_COLORS.size() == 4,
		"ELEMENT CONFIG: Strengthening, Resistance and ailment resistance are ordinary integer stats, so gear / passives / buffs / debuffs all use them the same way")
	_check(ItemDB.item("flame_stone").stats["el_fire"] == 15.0 and ItemDB.item("ember_blade").stats["el_fire"] == 10.0 and ItemDB.item("star_sapphire").stats["el_ice"] == 12.0
		and ItemDB.item("star_sapphire").stats["res_fire"] == 10.0 and ItemDB.item("relic_band").stats["ailment_resist"] == 20.0 and ItemDB.item("tempered_chain").stats["res_ice"] == 15.0
		and ItemDB.item("training_sword").stats.keys() == ["atk"],
		"ELEMENT CONFIG: some of the test gear carries them (Flame Stone Fire +15, Star Sapphire Ice +12 / Fire Resistance 10, Relic Band ailment resistance 20); ordinary gear is unchanged")

	# 几率 / 持续时间 / 每一跳: 纯公式
	var burn_spec := {"kind": "burn", "chance": 50.0, "time": 3.0, "damage": 6.0}
	_check(is_equal_approx(AilmentDB.chance(burn_spec, 1, 0.0, 1, false), 50.0) and is_equal_approx(AilmentDB.chance(burn_spec, 1, 100.0, 1, false), 25.0)
		and is_equal_approx(AilmentDB.chance(burn_spec, 1, 50.0, 1, false), 37.5) and is_equal_approx(AilmentDB.chance(burn_spec, 11, 0.0, 1, false), 60.0)
		and is_equal_approx(AilmentDB.chance(burn_spec, 1, 0.0, 11, false), 40.0) and is_equal_approx(AilmentDB.chance(burn_spec, 1, -100.0, 1, false), 75.0),
		"AILMENT CHANCE: chance x (1 - ailment resistance / 200) x (1 + level difference x 2%) - 100 resistance halves it, 10 levels up add a fifth, 10 levels down take a fifth")
	_check(AilmentDB.chance(burn_spec, 1, 200.0, 1, false) == 0.0 and AilmentDB.chance(burn_spec, 1, 250.0, 1, false) == 0.0 and AilmentDB.chance(burn_spec, 1, 0.0, 1, true) == 0.0
		and AilmentDB.chance(burn_spec, 1, 0.0, 51, false) == 0.0 and is_equal_approx(AilmentDB.chance(burn_spec, 1, 0.0, 50, false), 1.0)
		and AilmentDB.chance({"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 6.0}, 30, 0.0, 1, false) == 100.0,
		"AILMENT CHANCE: 200 resistance, an immune target or one 50 levels above the ailment's level make it 0; it never goes past 100")
	_check(not AilmentDB.roll(burn_spec, 1, 200.0, 1, false) and AilmentDB.roll({"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 6.0}, 1, 0.0, 1, false), "AILMENT CHANCE: the roll follows the chance (never at 200 resistance, always at 100%)")
	var stun_spec := {"kind": "stun", "chance": 100.0, "time": 2.0}
	_check(is_equal_approx(AilmentDB.duration(stun_spec, 1, 1), 2.0) and is_equal_approx(AilmentDB.duration(stun_spec, 11, 1), 2.2) and is_equal_approx(AilmentDB.duration(stun_spec, 1, 11), 1.8)
		and is_equal_approx(AilmentDB.duration(stun_spec, 1, 300), 0.0) and is_equal_approx(AilmentDB.duration(burn_spec, 11, 1), 3.0),
		"AILMENT DURATION: a control lasts x (1 + level difference x 1%) - 2 s is 2.2 s ten levels up and 1.8 s ten levels down, never under 0; damage over time keeps its time")
	_check(AilmentDB.level_of(burn_spec, 7) == 7 and AilmentDB.level_of({"kind": "stun", "chance": 100.0, "time": 2.0, "level": 3}, 7) == 3, "AILMENT LEVEL: an ailment without a level of its own is cast at its source's level")
	_check(AilmentDB.tick_count(3.0) == 6 and AilmentDB.tick_count(0.4) == 0 and AilmentDB.tick_count(1.2) == 2 and AilmentDB.tick_count(0.0) == 0,
		"AILMENT TICKS: 3 s of damage over time is 6 ticks; a remainder under half a second is nothing")
	_check(AilmentDB.tick_damage(6.0, 134.0, 0.0, 0.0) == 4 and AilmentDB.tick_damage(0.4, 100.0, 0.0, 0.0) == 0 and AilmentDB.tick_damage(40.0, 100.0, 200.0, 0.0) == 10
		and AilmentDB.tick_damage(40.0, 100.0, 200.0, 100.0) == 5 and AilmentDB.tick_damage(10.0, 100.0, 0.0, 199.0) == 1 and AilmentDB.tick_damage(10.0, 100.0, 0.0, 500.0) == 1,
		"AILMENT TICK DAMAGE: per tick = 6% of 134 attack a second is 8, so 4 a tick; 200 defense halves it, 100 ailment resistance halves it again; never under 1 (nothing at all when the per-second damage rounds to 0)")

# ---------------------------------------------------------------- 技能 / 怪物表里的属性和异常状态: 配置
## skills.json 的 element / 判定段的 ailment、怪物表的 res / ailment_resist / immune、招上的 element / ailment: 读出来的值(技能按等级线性)、按等级拼出来的攻击数据、
## 提示框里的那一行; 写坏了每一处都报出来、换成能用的
func _test_ailments_config() -> void:
	SkillDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty(), "ELEMENT / AILMENT CONFIG: skills.json and monsters.json load without errors  %s %s" % [str(SkillDB.errors), str(MonsterDB.errors)])
	var axe := SkillDB.attack(SkillDB.skill("flame_slash"), 1)
	_check(not axe.magic and axe.elements.is_empty() and axe.ailment.is_empty()
		and SkillDB.skill("searing_ground").elements.is_empty() and SkillDB.skill("sundering_dusk").elements.is_empty(),
		"ELEMENT / AILMENT CONFIG: the axe starter has no innate element or ailment, and the ground strike and three-cut finisher also use no element")
	_use_skills(_element_attack_skills())
	var slash := SkillDB.skill("v_ember_cut")
	var sting := SkillDB.skill("frost_sting")
	var ail: Dictionary = slash.hits[0]["ailment"]
	_check(SkillDB.errors.is_empty() and slash.elements == [AttackDef.Element.FIRE] and sting.elements == [AttackDef.Element.ICE]
		and SkillDB.skill("rising_slash").elements.is_empty() and str(ail["kind"]) == "burn" and ail["chance"].base == 50.0
		and ail["time"].base == 3.0 and ail["time"].step == 0.3 and ail["damage"].base == 6.0 and ail["damage"].step == 1.0 and not ail.has("level"),
		"ELEMENT / AILMENT CONFIG: a skill reads its element (none without one); a hit segment reads its ailment with a value per rank (Burn: 50% chance, 3 s, 6% per second)")
	var data := SkillDB.attack(slash, 3)
	_check(not data.ailment.is_empty() and data.elements == [AttackDef.Element.FIRE] and is_equal_approx(float(data.ailment["chance"]), 50.0) and is_equal_approx(float(data.ailment["time"]), 3.6)
		and is_equal_approx(float(data.ailment["damage"]), 8.0) and not data.ailment.has("level") and str(data.ailment["kind"]) == "burn"
		and SkillDB.attack(SkillDB.skill("rising_slash"), 1).ailment.is_empty(),
		"ELEMENT / AILMENT CONFIG: the attack data of rank 3 carries the element and the ailment at that rank (3.6 s, 8% per second); an ordinary skill carries no ailment")
	_check(not sting.hits[0]["ailment"].has("damage") and not SkillDB.attack(sting, 1).ailment.has("damage") and SkillDB.attack(sting, 1).ailment.has("chance")
		and is_equal_approx(float(SkillDB.attack(sting, 1).ailment["chance"]), 40.0),
		"ELEMENT / AILMENT CONFIG: a control ailment has no damage at all, just its chance and time")
	_check(SkillDB.value_lines(slash, 1) == [{"label": "Damage", "text": "60%  (70%)"}, {"label": "Burn", "text": "50%  (50%)  ·  3 s  (3.3 s)  ·  6% / s  (7% / s)"}]
		and SkillDB.value_lines(sting, 10) == [{"label": "Damage", "text": "117%"}, {"label": "Freeze", "text": "67%  ·  3.3 s"}],
		"ELEMENT / AILMENT CONFIG: the tooltip lists an ailment under its own name - chance (left out only when it is 100%%), time and damage per second, the next rank in brackets until the top rank  %s %s" % [str(SkillDB.value_lines(slash, 1)), str(SkillDB.value_lines(sting, 10))])
	_check(SkillDB.value_lines(sting, 1) == [{"label": "Damage", "text": "45%  (53%)"}, {"label": "Freeze", "text": "40%  (43%)  ·  1.5 s  (1.7 s)"}],
		"ELEMENT / AILMENT CONFIG: at rank 1 Frost Sting shows the next rank in brackets (43% next to 40%, 1.7 s next to 1.5 s)")

	# 真正的怪物表: 属抗 / 异常抗性 / 免疫, 招上的属性和异常状态
	var ember_def := MonsterDB.monster("ember_slime")
	var frost_def := MonsterDB.monster("frost_slime")
	var warlord := MonsterDB.monster("ogre_warlord")
	_check(ember_def.res == {"fire": 50.0, "ice": -25.0} and ember_def.ailment_resist == 0.0 and ember_def.immune.is_empty() and MonsterDB.monster("slime").res.is_empty()
		and ember_def.attack.elements == [AttackDef.Element.FIRE] and str(ember_def.attack.ailment["kind"]) == "burn" and ember_def.attack.ailment["chance"] == 100.0 and ember_def.attack.ailment["damage"] == 4.0
		and ember_def.skills[0].attack.elements == [AttackDef.Element.FIRE] and ember_def.skills[0].attack.ailment["time"] == 3.0 and str(ember_def.skills[1].attack.ailment["kind"]) == "stun"
		and not ember_def.skills[1].attack.ailment.has("damage"),
		"ELEMENT / AILMENT CONFIG: a monster reads its Resistances (negative = weak), ailment resistance and immunity; each of its moves carries its element and its ailment with plain numbers")
	_check(frost_def.res == {"ice": 60.0} and frost_def.ailment_resist == 30.0 and frost_def.immune == PackedStringArray(["freeze"]) and str(frost_def.skills[0].attack.ailment["kind"]) == "freeze"
		and str(frost_def.skills[1].attack.ailment["kind"]) == "root" and warlord.res == {"fire": 30.0, "light": -20.0} and warlord.ailment_resist == 50.0
		and warlord.immune == PackedStringArray(["freeze", "stun", "burn"]) and MonsterDB.monster("slime").immune.is_empty() and MonsterDB.monster("slime").ailment_resist == 0.0,
		"ELEMENT / AILMENT CONFIG: a Frost Slime resists ice and ailments and is immune to Freeze; the Ogre Warlord resists fire, is weak to light and is immune to Freeze / Stun / Burn")
	var ember: Monster = MonsterDB.spawn("ember_slime")
	var carried: bool = (ember != null and is_equal_approx(float(ember.element_resist["fire"]), 50.0) and is_equal_approx(float(ember.element_resist["ice"]), -25.0)
		and is_equal_approx(float(ember.element_resist["light"]), 0.0) and is_equal_approx(float(ember.element_power["dark"]), 0.0) and ember.ailment_resist == 0.0
		and not ember.is_immune_to("stun") and ember.attack.elements == [AttackDef.Element.FIRE] and str(ember.attack.ailment["kind"]) == "burn")
	if ember != null:
		var doubled := ember.attack.copy_all()
		doubled.scale_damage(2.0)
		carried = carried and doubled.damage == 12 and is_equal_approx(float(doubled.ailment["damage"]), 8.0)
		ember.free()
	var frost: Monster = MonsterDB.spawn("frost_slime")
	var chilled: bool = frost != null and frost.ailment_resist == 30.0 and frost.is_immune_to("freeze") and not frost.is_immune_to("stun") and not frost.is_immune_to("nope")
	if frost != null:
		frost.free()
	_check(carried and chilled, "ELEMENT / AILMENT CONFIG: a spawned monster carries all of it; scaling a dungeon's damage scales the per-second damage of its ailment too")

	# 写坏的技能: 每一处各报一条, 坏值换成能用的
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}}, "skills": [
		{"id": "e_elem", "name": "E Elem", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "element": "water",
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"kind": "nope", "time": 2}}]},
		{"id": "e_kind", "name": "E Kind", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0],
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"time": 2}}]},
		{"id": "e_nodmg", "name": "E Nodmg", "type": "attack", "icon": "res://icon.svg", "pos": [2, 0],
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"kind": "burn", "time": 2}}]},
		{"id": "e_zero", "name": "E Zero", "type": "attack", "icon": "res://icon.svg", "pos": [3, 0], "max_rank": 10,
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"kind": "poison", "time": 2, "damage": [5, -1]}}]},
		{"id": "e_ctrl", "name": "E Ctrl", "type": "attack", "icon": "res://icon.svg", "pos": [4, 0],
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"kind": "stun", "time": 2, "damage": 5}}]},
		{"id": "e_chance", "name": "E Chance", "type": "attack", "icon": "res://icon.svg", "pos": [0, 1],
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"kind": "stun", "chance": 150, "time": 0, "extra": 1}}]},
		{"id": "e_junk", "name": "E Junk", "type": "attack", "icon": "res://icon.svg", "pos": [1, 1],
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": "slow"}]},
		{"id": "e_level", "name": "E Level", "type": "attack", "icon": "res://icon.svg", "pos": [2, 1],
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"kind": "stun", "time": 2, "level": [1, 1]}}]},
		{"id": "e_buff", "name": "E Buff", "type": "buff", "icon": "res://icon.svg", "pos": [3, 1], "element": "fire", "time": 3, "stats": {"atk": 1}},
		{"id": "e_shot", "name": "E Shot", "type": "attack", "icon": "res://icon.svg", "pos": [4, 1], "max_rank": 10,
			"hits": [{"kind": "shot", "from": 0.1, "speed": 300, "range": 300, "box": [0, 0, 50, 60], "damage": 10, "ailment": {"kind": "bleed", "chance": 30, "time": [2, 0.5], "damage": [4, 1], "level": 3}}]},
	]})
	SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := SkillDB.errors
	_check(bad.size() == 12 and _reports(bad, "e_elem' 的 element 只能是") and _reports(bad, "e_elem' 的 hits[0] 的 ailment: 异常状态 'nope' 在 ailments.json 里不存在")
		and _reports(bad, "e_kind' 的 hits[0] 的 ailment: 异常状态要有 kind") and _reports(bad, "e_nodmg' 的 hits[0] 的 ailment: 持续伤害类('burn')的异常要写 damage")
		and _reports(bad, "e_zero' 的 hits[0] 的 ailment 的 damage 在 10 级的值") and _reports(bad, "e_ctrl' 的 hits[0] 的 ailment: 控制类('stun')的异常不扣血")
		and _reports(bad, "e_chance' 的 hits[0] 的 ailment 的 chance 不能超过 100") and _reports(bad, "e_chance' 的 hits[0] 的 ailment 的 time 在 1 级的值")
		and _reports(bad, "e_chance' 的 hits[0] 的 ailment 里有不认识的字段 'extra'") and _reports(bad, "e_junk' 的 hits[0] 的 ailment 不是一个对象")
		and _reports(bad, "e_buff' 里有不认识的字段 'element'"),
		"ELEMENT / AILMENT VALIDATION: every broken element / ailment on a skill is reported once - an unknown element or kind, no kind, no damage, damage that fades below 0, damage on a control, a chance over 100, no time, an unknown field, junk, an element on a buff (%d)  %s" % [bad.size(), str(bad)])
	_check(SkillDB.skill("e_elem").elements.is_empty() and not SkillDB.skill("e_elem").hits[0].has("ailment") and not SkillDB.skill("e_kind").hits[0].has("ailment")
		and not SkillDB.skill("e_nodmg").hits[0].has("ailment") and not SkillDB.skill("e_zero").hits[0].has("ailment") and not SkillDB.skill("e_junk").hits[0].has("ailment")
		and SkillDB.skill("e_buff").elements.is_empty(),
		"ELEMENT / AILMENT VALIDATION: an ailment with nothing usable in it leaves nothing; a bad element reads as no element")
	var fixed_stun: Dictionary = SkillDB.skill("e_ctrl").hits[0]["ailment"]
	var fixed_chance: Dictionary = SkillDB.skill("e_chance").hits[0]["ailment"]
	_check(str(fixed_stun["kind"]) == "stun" and not fixed_stun.has("damage") and fixed_stun["chance"].base == 100.0 and fixed_chance["chance"].base == 100.0 and fixed_chance["time"].base == 1.0,
		"ELEMENT / AILMENT VALIDATION: a damage on a control is dropped and the rest kept; a chance over 100 and a missing time become 100% and 1 s")
	_check(SkillDB.attack(SkillDB.skill("e_shot"), 1).ailment == {"kind": "bleed", "chance": 30.0, "time": 2.0, "damage": 4.0, "level": 3.0}
		and SkillDB.attack(SkillDB.skill("e_shot"), 3).ailment == {"kind": "bleed", "chance": 30.0, "time": 3.0, "damage": 6.0, "level": 3.0}
		and SkillDB.ailment(SkillDB.skill("e_level").hits[0], 5) == {"kind": "stun", "chance": 100.0, "time": 2.0, "level": 5.0},
		"ELEMENT / AILMENT CONFIG: attack() resolves every number for the rank - chance, time, damage per second and the ailment's level; a shot can carry one too")
	_check(SkillDB.value_lines(SkillDB.skill("e_shot"), 1) == [{"label": "Damage", "text": "10%  (10%)"}, {"label": "Bleed", "text": "30%  (30%)  ·  2 s  (2.5 s)  ·  4% / s  (5% / s)"}]
		and SkillDB.value_lines(SkillDB.skill("e_level"), 1) == [{"label": "Damage", "text": "10%"}, {"label": "Stun", "text": "2 s"}],
		"ELEMENT / AILMENT CONFIG: a 100%% control lists only its time; damage over time lists chance, time and damage per second  %s" % str(SkillDB.value_lines(SkillDB.skill("e_shot"), 1)))

	# 写坏的怪物表
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "m_ok", "scene": "res://scenes/slime.tscn", "name": "M Ok", "hp": 10, "cost": 10, "res": {"fire": 20, "ice": -10}, "ailment_resist": 30, "immune": ["freeze", "stun"],
			"attack": {"duration": 0.36, "active_to": 0.24, "box": [2, 0, 46, 26], "element": "ice", "ailment": {"kind": "freeze", "chance": 100, "time": 1.5}},
			"skills": [{"name": "M Skill", "duration": 0.4, "cooldown": 3, "element": "dark",
				"hits": [{"kind": "shot", "from": 0.1, "speed": 300, "range": 300, "box": [0, 0, 50, 60], "damage": 5, "ailment": {"kind": "poison", "chance": 50, "time": 3, "damage": 4, "level": 2}}]}]},
		{"id": "m_bad", "scene": "res://scenes/slime.tscn", "name": "M Bad", "hp": 10, "cost": 10, "res": "nope", "ailment_resist": "high", "immune": "all", "extra": 1},
		{"id": "m_res", "scene": "res://scenes/slime.tscn", "name": "M Res", "hp": 10, "cost": 10, "res": {"water": 5, "fire": "hot"}, "immune": ["nope", "stun", "stun"]},
		{"id": "m_move", "scene": "res://scenes/slime.tscn", "name": "M Move", "hp": 10, "cost": 10,
			"attack": {"duration": 0.36, "active_to": 0.24, "box": [2, 0, 46, 26], "element": "wind", "ailment": {"kind": "stun", "time": 2, "damage": 3}},
			"skills": [{"name": "M Skill", "duration": 0.4, "cooldown": 3, "element": 5,
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 5, "ailment": "slow"}]},
			{"name": "M Skill2", "duration": 0.4, "cooldown": 3,
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 5, "ailment": {"kind": "burn", "time": 2}}]}]},
	]})
	MonsterDB._loaded = true
	bad = MonsterDB.errors
	_check(bad.size() == 12 and _reports(bad, "m_bad' 的 res 不是一个对象") and _reports(bad, "m_bad' 的 ailment_resist(异常抗性)") and _reports(bad, "m_bad' 的 immune 不是一个数组")
		and _reports(bad, "m_bad' 里有不认识的字段 'extra'") and _reports(bad, "m_res' 的 res 里有不认识的属性 'water'") and _reports(bad, "m_res' 的 res.fire 要是一个数")
		and _reports(bad, "m_res' 的 immune 里有不认识的异常状态 'nope'") and _reports(bad, "m_move' 的 attack 的 element 只能是") and _reports(bad, "m_move' 的 attack 的 ailment: 控制类('stun')的异常不扣血")
		and _reports(bad, "m_move' 的 skills[0] 的 element 只能是") and _reports(bad, "m_move' 的 skills[0] 的 hits[0] 的 ailment 不是一个对象")
		and _reports(bad, "m_move' 的 skills[1] 的 hits[0] 的 ailment: 持续伤害类('burn')的异常要写 damage"),
		"ELEMENT / AILMENT VALIDATION: every broken resistance / immunity / element / ailment in the monster table is reported once (%d)  %s" % [bad.size(), str(bad)])
	var m_ok := MonsterDB.monster("m_ok")
	var m_attack: AttackDef = m_ok.skills[0].attack
	_check(m_ok.res == {"fire": 20.0, "ice": -10.0} and m_ok.ailment_resist == 30.0 and m_ok.immune == PackedStringArray(["freeze", "stun"]) and m_ok.attack.elements == [AttackDef.Element.ICE]
		and m_ok.attack.ailment == {"kind": "freeze", "chance": 100.0, "time": 1.5} and m_attack.elements == [AttackDef.Element.DARK]
		and m_attack.ailment == {"kind": "poison", "chance": 50.0, "time": 3.0, "damage": 4.0, "level": 2.0},
		"ELEMENT / AILMENT VALIDATION: a well-formed monster keeps everything - Resistances, ailment resistance, immunity, the element and ailment of its attack and of its skill")
	_check(MonsterDB.monster("m_bad").res.is_empty() and MonsterDB.monster("m_bad").ailment_resist == 0.0 and MonsterDB.monster("m_bad").immune.is_empty()
		and MonsterDB.monster("m_res").res.is_empty() and MonsterDB.monster("m_res").immune == PackedStringArray(["stun"])
		and MonsterDB.monster("m_move").attack.elements.is_empty() and MonsterDB.monster("m_move").attack.ailment == {"kind": "stun", "chance": 100.0, "time": 2.0}
		and MonsterDB.monster("m_move").skills[0].attack.elements.is_empty() and MonsterDB.monster("m_move").skills[0].attack.ailment.is_empty()
		and MonsterDB.monster("m_move").skills[1].attack.ailment.is_empty(),
		"ELEMENT / AILMENT VALIDATION: broken values fall back - no resistance / immunity, no element, no ailment; a damage on a control is dropped; a kind named twice is kept once")
	# 重新读真正的配置(怪物表先读: 技能表读完要查召唤物在不在怪物表里)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty() and SkillDB.skill("flame_slash").elements.is_empty() and SkillDB.skill("v_ember_cut") == null and MonsterDB.monster("frost_slime").immune == PackedStringArray(["freeze"]),
		"ELEMENT / AILMENT VALIDATION: the real configs load again after the broken ones  %s %s" % [str(SkillDB.errors), str(MonsterDB.errors)])

# ---------------------------------------------------------------- 属性强化 / 抗性的规则
## 属强 / 属抗从装备并进人物的能力、从怪物表并进怪物的(减抗的减益加在上面); 带属性的攻击按(攻方属强 - 目标属抗)放大 / 减免, 无属性的不动;
## 先减防御、再乘属强、最后乘暴击(任务 55: 暴击的乘数最后算, 专门考它的在 _test_crit_damage); 人物的技能和怪物的招带着配置里的属性
func _test_elements() -> void:
	_use_skills(_element_attack_skills())
	var main := await _spawn_main()
	var player := _player(main)
	_pacify(main)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var dummy := _spawn_monster(main, "ogre", Vector2(700.0, lane))
	var target := _spawn_monster(main, "slime", Vector2(900.0, lane))
	target.max_hp = 5000
	target.hp = 5000
	var fire := AttackDef.make({"damage": 100, "elements": [AttackDef.Element.FIRE], "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var ice := AttackDef.make({"damage": 100, "elements": [AttackDef.Element.ICE], "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var plain := AttackDef.make({"damage": 100, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	_check(dummy.attack_power == 100 and _damage(dummy, target, plain) == 100 and _damage(dummy, target, fire) == 100, "ELEMENT: an elemental hit with no Strengthening against no Resistance deals what a plain hit does (100)")
	dummy.element_power["fire"] = 22.0
	_check(_damage(dummy, target, plain) == 100 and _damage(dummy, target, ice) == 100 and _damage(dummy, target, fire) == 110, "ELEMENT: 22 Fire Strengthening make the fire hit 10% harder (110); a plain hit and other elements are untouched")
	target.element_resist["fire"] = 22.0
	_check(_damage(dummy, target, fire) == 100, "ELEMENT: 22 Fire Resistance on the target cancels 22 Strengthening on the attacker (back to 100)")
	dummy.element_power["fire"] = 44.0
	target.element_resist["fire"] = -22.0
	_check(_damage(dummy, target, fire) == 130 and _damage(dummy, target, plain) == 100, "ELEMENT: only the difference counts - 44 against -22 is 66 points, +30% (130)")
	dummy.element_power["fire"] = -22.0
	target.element_resist["fire"] = 0.0
	_check(_damage(dummy, target, fire) == 90, "ELEMENT: negative Strengthening (from a debuff) makes the hit softer (90)")
	dummy.element_power["fire"] = -1000.0
	_check(_damage(dummy, target, fire) == 1, "ELEMENT: an elemental hit never drops under 1")
	dummy.element_power["fire"] = 44.0
	target.defense = 200
	var fire_hit := Hitbox.new(dummy, fire)
	_check(_damage(dummy, target, plain) == 50 and _damage(dummy, target, fire) == 60 and target.damage_taken(fire_hit, true) == 90 and target.damage_taken(Hitbox.new(dummy, plain), true) == 75,
		"ELEMENT: defense comes first (200: 100 -> 50), Strengthening next (50 -> 60), the critical multiplier last (75 on a plain hit, 60 -> 90 on the elemental one)")
	target.magic_defense = 200
	var frost := AttackDef.make({"damage": 100, "magic": true, "elements": [AttackDef.Element.ICE], "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	dummy.element_power["ice"] = 22.0
	_check(_damage(dummy, target, frost) == 55 and _damage(dummy, target, fire) == 60, "ELEMENT: a magic hit is the same by Magic Defense and Magic Strengthening (50 -> 55)")

	# 人物: 装备的属强 / 属抗 / 异常抗性并进能力
	var inv := player.inventory
	player.level = 26
	var wear := func(id: String) -> void:
		inv.add(ItemDB.item(id))
		inv.equip_from(_ref_of(inv, id))
	wear.call("ember_blade")
	_check(is_equal_approx(float(player.element_power["fire"]), 10.0) and is_equal_approx(float(player.element_power["ice"]), 0.0) and is_equal_approx(float(player.element_resist["fire"]), 0.0)
		and is_equal_approx(float(player.ailment_resist), 0.0) and is_equal_approx(float(player.stat_bonuses["el_fire"]), 10.0),
		"ELEMENT: gear's Strengthening goes into the player's stats (Ember Blade: Fire +10); Resistances stay at 0")
	wear.call("star_sapphire")
	wear.call("relic_band")
	_check(is_equal_approx(float(player.element_power["fire"]), 10.0) and is_equal_approx(float(player.element_power["ice"]), 12.0) and is_equal_approx(float(player.element_resist["fire"]), 10.0)
		and is_equal_approx(float(player.element_resist["ice"]), 0.0) and is_equal_approx(float(player.ailment_resist), 20.0),
		"ELEMENT: more gear adds up - Ice Strengthening 12, Fire Resistance 10, ailment resistance 20")
	# 带属性的近战探针(60%, 火)打在没有属抗的怪身上(异常抗性拉满, 灼烧必不上: 这里只考伤害)
	target.defense = 0
	target.magic_defense = 0
	target.ailment_resist = 200.0
	target.global_position = _at(main, Vector2(440.0, lane))
	var slash := SkillDB.attack(SkillDB.skill("v_ember_cut"), 1)
	var before := target.hp
	if await _cast_now(main, slash):
		await _until(func() -> bool: return target.hp < before, 30)
	_check(target.hp == before - 163 and player.attack_power == 260 and target.ailments.is_empty(),
		"ELEMENT: Ember Cut probe (60%%, Fire) from a Lv.26 character with Fire +10 deals 60%% x 260 attack (Ember Blade 30 + Star Sapphire 40, x 1.532 by Strength) = 156, x 1.045 = 163  [hp %d, attack %d]" % [target.hp, player.attack_power])

	# 怪物: 属抗在怪物表里, 减抗的减益加在这上面; 怪物的招带着属性, 人物的属抗减免它
	var ember := _spawn_monster(main, "ember_slime", Vector2(700.0, 560.0))
	dummy.element_power["fire"] = 0.0
	dummy.element_power["ice"] = 0.0
	_check(is_equal_approx(float(ember.element_resist["fire"]), 50.0) and is_equal_approx(float(ember.element_resist["ice"]), -25.0) and is_equal_approx(float(ember.element_power["fire"]), 0.0)
		and _damage(dummy, ember, plain) == 100 and _damage(dummy, ember, fire) == 77 and _damage(dummy, ember, ice) == 111,
		"ELEMENT: an Ember Slime resists fire (50: 100 -> 77) and is weak to ice (-25: 100 -> 111); a plain hit is unaffected")
	ember.apply_debuff({"name": "Test Chill", "time": 5.0, "stats": {"res_fire": -50.0, "res_ice": 10.0}}, player)
	_check(_damage(dummy, ember, fire) == 100 and _damage(dummy, ember, ice) == 107, "ELEMENT: a resistance-lowering debuff adds to the table's Resistances (fire 50 - 50 = 0; ice -25 + 10 = -15: 107)")
	ember._tick_debuffs(6.0)
	_check(_damage(dummy, ember, fire) == 77, "ELEMENT: ...and when the debuff is gone so is its effect")
	var big := AttackDef.make({"damage": 100, "elements": [AttackDef.Element.FIRE]})
	var geared := player.damage_taken(Hitbox.new(ember, big))
	player.element_resist["fire"] = 0.0
	var bare := player.damage_taken(Hitbox.new(ember, big))
	player.element_resist["fire"] = 210.0
	var proof := player.damage_taken(Hitbox.new(ember, big))
	_check(ember.attack.elements == [AttackDef.Element.FIRE] and ember.skills[0].elements == [AttackDef.Element.FIRE] and geared < bare and proof < geared and proof == maxi(1, roundi(float(bare) * CharacterDB.element_scale(0.0, 210.0))),
		"ELEMENT: a monster's elemental move is softened by the player's Fire Resistance (100 from an Ember Slime: %d geared, %d with none, %d at 210)" % [geared, bare, proof])
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

# ---------------------------------------------------------------- 异常状态的规则
## 持续伤害: 每隔 0.5 秒掉一跳, 伤害是上的时候算好的, 同一种不叠加、不同种的叠在一起; 发动几率看异常抗性和等级, 200 抗性 / 高 50 级 / 免疫的不上;
## 控制(眩晕 / 冰冻 / 束缚): 动不了 / 走不了, 霸体 / 浮空 / 倒地的不上, 同时只挂一种, 被挑飞 / 击倒会解掉; 死了 / 重生清掉; 结算里打中了才上; 持续伤害把怪打死算人物的
func _test_ailments() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var hud: CanvasLayer = main.get_node("HUD")
	_pacify(main)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var dummy := _spawn_monster(main, "slime", Vector2(700.0, lane))
	dummy.max_hp = 5000
	dummy.hp = 5000
	var burn := {"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 10.0}
	var poison := {"kind": "poison", "chance": 100.0, "time": 3.0, "damage": 10.0}
	var stun := {"kind": "stun", "chance": 100.0, "time": 2.0}
	var freeze := {"kind": "freeze", "chance": 100.0, "time": 1.0}
	var root := {"kind": "root", "chance": 100.0, "time": 2.0}
	var ticks: Array = []
	var taken := [0]
	battle.ailment_ticked.connect(func(target: Entity, _kind: String, _source: Entity, dmg: int) -> void: ticks.append([target, dmg, target.is_dead()]))
	dummy.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: taken[0] += 1)

	# ---- 持续伤害
	_check(player.magic_power == 100 and dummy.apply_ailment(burn, player) and dummy.ailments.has("burn") and is_equal_approx(float(_layer(dummy, "burn")["left"]), 3.0)
		and int(_layer(dummy, "burn")["per_tick"]) == 5 and is_equal_approx(float(_layer(dummy, "burn")["tick"]), 0.5) and _layer(dummy, "burn")["source"] == player
		and dummy.state == Entity.State.IDLE and dummy.hp == 5000 and not dummy.is_disabled(),
		"AILMENT: a damage-over-time ailment goes on without any hit reaction (nothing off at once); its tick is fixed when it is applied - 10% of 100 magic attack a second is 5 a tick")
	await _step(29)
	_check(dummy.hp == 5000 and ticks.is_empty(), "AILMENT: nothing happens before the first beat (0.5 s)")
	await _step(1)
	_check(dummy.hp == 4995 and ticks.size() == 1 and ticks[0][0] == dummy and ticks[0][1] == 5 and taken[0] == 0 and dummy.state == Entity.State.IDLE and player.hitstop == 0.0 and battle.hits_dealt == 0,
		"AILMENT: the first tick takes 5 HP half a second in; a tick is not a hit (no hit_taken, no flinch, not counted as a hit dealt)")
	await _step(150)
	_check(dummy.hp == 4970 and ticks.size() == 6 and dummy.ailments.is_empty() and taken[0] == 0, "AILMENT: 3 s is 6 ticks of 5 (30 HP), then it is over by itself")

	# 伤害是上的时候算好的: 之后施放者变强 / 变弱、目标的防御变了都不改; 再上同一种不叠加(时间取长的、数值换成新的、节拍照走)
	dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 40.0}, player)
	var was := player.magic_power
	player.magic_power = 999.0
	_check(int(_layer(dummy, "burn")["per_tick"]) == 20, "AILMENT: the per-tick damage is settled when the ailment lands - the source growing stronger afterwards changes nothing (still 20)")
	player.magic_power = was
	await _step(20)
	var beat := float(_layer(dummy, "burn")["tick"])
	var left := float(_layer(dummy, "burn")["left"])
	_check(dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 1.0, "damage": 10.0}, player) and dummy.ailments.size() == 1 and is_equal_approx(float(_layer(dummy, "burn")["left"]), left)
		and int(_layer(dummy, "burn")["per_tick"]) == 5 and float(_layer(dummy, "burn")["tick"]) == beat,
		"AILMENT: the same ailment applied again does not stack - a shorter time does not cut what is left, the new numbers replace the old, the beat goes on from where it was")
	var hp0 := dummy.hp
	await _step(10)
	_check(dummy.hp == hp0 - 5 and ticks.size() == 7, "AILMENT: ...so the next tick lands on the old beat, for the new damage (5)")
	dummy.ailments.clear()
	dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 1.0, "damage": 10.0}, player)
	_check(is_equal_approx(float(_layer(dummy, "burn")["left"]), 1.0) and dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 5.0, "damage": 10.0}, player)
		and is_equal_approx(float(_layer(dummy, "burn")["left"]), 5.0) and dummy.ailments.size() == 1,
		"AILMENT: a longer reapplication does stretch the time (1 s -> 5 s); still only one Burn")
	dummy.defense = 200
	dummy.magic_defense = 200
	dummy.ailment_resist = 100.0
	dummy.ailments.clear()
	_check(dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 40.0}, player) and int(_layer(dummy, "burn")["per_tick"]) == 5,
		"AILMENT: each tick is softened by the target's defenses (200: half) and its ailment resistance (100: half again) - 40 a second comes to 5 a tick")
	dummy.defense = 0
	_check(int(_layer(dummy, "burn")["per_tick"]) == 5, "AILMENT: the target's defense changing afterwards does not touch a tick that was already settled")
	dummy.ailments.clear()
	dummy.magic_defense = 0
	dummy.ailment_resist = 199.0
	_check(dummy.apply_ailment(burn, player) and int(_layer(dummy, "burn")["per_tick"]) == 1, "AILMENT: a tick never drops under 1")
	dummy.ailments.clear()

	# ---- 发动几率: 异常抗性到了 200、目标比异常等级高 50 级及以上、免疫的, 不掷就是不上
	dummy.ailment_resist = 200.0
	_check(not dummy.try_ailment(burn, player) and dummy.ailments.is_empty(), "AILMENT CHANCE: a target with 200 ailment resistance never takes one")
	dummy.ailment_resist = 0.0
	dummy.level = 60
	_check(not dummy.try_ailment(burn, player) and dummy.ailments.is_empty(), "AILMENT CHANCE: a target 50 levels above the ailment's level (its caster's) is immune")
	dummy.level = 1
	_check(dummy.try_ailment(burn, player) and dummy.ailments.has("burn"), "AILMENT CHANCE: a 100% ailment on a target without resistance always goes on")
	dummy.ailments.clear()

	# ---- 控制类的持续时间按等级差放大 / 缩小
	player.level = 11
	_check(dummy.apply_ailment(stun, player) and is_equal_approx(float(_layer(dummy, "stun")["left"]), 2.2), "AILMENT DURATION: a control cast 10 levels above the target lasts 10% longer (2 s -> 2.2 s)")
	player.level = 1
	dummy.ailments.clear()
	dummy._on_ailments_changed()

	# ---- 眩晕: 和受击硬直 / 倒地一样动不了
	var x0 := player.global_position.x
	_check(player.apply_ailment(stun, dummy) and player.is_stunned() and player.is_disabled() and not player.is_rooted() and not player.is_frozen() and player.state == Entity.State.IDLE,
		"CONTROL: Stun on the player - disabled like a flinch or a knockdown")
	Input.action_press("move_right")
	await _step(10)
	Input.action_release("move_right")
	await _tap("attack")
	await _tap("jump")
	_check(is_equal_approx(player.global_position.x, x0) and player.state == Entity.State.IDLE and not player.is_airborne() and player.attack_def == null,
		"CONTROL: a stunned player can't walk, attack or jump")
	_check(hud._stance() == "(stunned)" and player._stars != null and player._stars.visible and is_equal_approx(float(player._flash_mat.get_shader_parameter("ailment_mix")), 0.2)
		and player._flash_mat.get_shader_parameter("ailment_color") == AilmentDB.ailment("stun").color,
		"CONTROL: the status panel says so; stars circle above the player's head and the sprite is tinted a little")
	await _until(func() -> bool: return not player.is_stunned(), 150)
	_check(not player.is_stunned() and not player.is_disabled() and player.ailments.is_empty() and not player._stars.visible and is_equal_approx(float(player._flash_mat.get_shader_parameter("ailment_mix")), 0.0),
		"CONTROL: when the time is up the player is free again - the stars and the tint go with it")

	# ---- 冰冻: 动画停在当前这一帧
	_check(player.apply_ailment(freeze, dummy) and player.is_frozen() and player.is_stunned() and not player.is_rooted(), "CONTROL: Freeze is a Stun that also freezes")
	await _step(1)
	_check(not player.anim.is_playing() and is_equal_approx(float(player._flash_mat.get_shader_parameter("ailment_mix")), 0.6) and hud._stance() == "(frozen)",
		"CONTROL: a frozen player's animation stops on its frame; the sprite is tinted strongly")
	_check(player._sprite_anim.sprite.material == player._flash_mat and dummy._sprite_anim.sprite.material == dummy._flash_mat,
		"CONTROL: the player's and the monster's sprites draw with their own flash material - the tint / hit flash / armour glow go through it")
	Input.action_press("move_right")
	await _step(10)
	Input.action_release("move_right")
	_check(is_equal_approx(player.global_position.x, x0), "CONTROL: a frozen player can't walk")
	await _until(func() -> bool: return not player.is_frozen(), 90)
	_check(not player.is_stunned() and player.anim.is_playing() and hud._stance() == "(grounded)", "CONTROL: thawed - the animation plays on and the player moves again")

	# ---- 束缚: 走不了, 照样能出手
	_check(player.apply_ailment(root, dummy) and player.is_rooted() and not player.is_stunned() and not player.is_disabled() and hud._stance() == "(rooted)",
		"CONTROL: Root only stops walking - the player is not disabled")
	Input.action_press("move_right")
	await _step(10)
	Input.action_release("move_right")
	await _tap("jump")
	_check(is_equal_approx(player.global_position.x, x0) and not player.is_airborne(), "CONTROL: a rooted player can't walk or jump")
	await _tap("attack")
	_check(player.state == Entity.State.ATTACK, "CONTROL: ...but attacks as usual")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK and not player.is_disabled(), 60)
	await _step(2)
	var x1 := player.global_position.x   # 普攻自己会往前冲一点: 冲刺之前的位置打完再量
	await _double_tap("move_right")
	await _step(5)
	Input.action_release("move_right")
	_check(not player.is_dashing() and is_equal_approx(player.global_position.x, x1), "CONTROL: ...and can't start a dash")
	dummy.apply_ailment(root, player)
	dummy.velocity = Vector2(100.0, 0.0)
	dummy._apply_velocity()
	_check(dummy.velocity == Vector2.ZERO and dummy.state == Entity.State.IDLE, "CONTROL: a rooted monster doesn't walk either")

	# ---- 同时只挂一种控制, 再上一种就换掉; 持续伤害不同种的叠在一起、和控制也叠; statuses() 是界面的那份
	dummy.ailments.clear()
	dummy._on_ailments_changed()
	_check(dummy.apply_ailment(burn, player) and dummy.apply_ailment(poison, player) and dummy.apply_ailment(stun, player) and dummy.ailments.size() == 3 and dummy.is_stunned(),
		"AILMENT: damage over time of different kinds stacks, and with a control")
	_check(dummy.apply_ailment(root, player) and dummy.ailments.size() == 3 and not dummy.ailments.has("stun") and dummy.ailments.has("root") and dummy.is_rooted() and not dummy.is_stunned(),
		"CONTROL: only one control at a time - a new one replaces the old (as in DNF); the damage over time stays")
	dummy.apply_debuff({"name": "Test Slow", "time": 4.0, "stats": {"move_speed": -30.0}}, player)
	var listed := dummy.statuses()
	_check(listed.size() == 4 and str(listed[0]["name"]) == "Burn" and str(listed[1]["name"]) == "Poison" and str(listed[2]["name"]) == "Root" and str(listed[3]["name"]) == "Test Slow"
		and listed[2]["color"] == AilmentDB.ailment("root").color and bool(listed[2]["control"]) and not bool(listed[0]["control"]) and listed[3]["color"] == AilmentDB.DEBUFF_COLOR
		and is_equal_approx(float(listed[2]["total"]), 2.0),
		"AILMENT: statuses() lists the ailments first and the debuffs after, each with its name, color, time and whether it is a control")
	dummy.debuffs.clear()

	# ---- 哪些目标上不了控制: 霸体(一直的 / 出招时的)、浮空的、倒地的; 持续伤害不受这几条限制
	dummy.ailments.clear()
	dummy._on_ailments_changed()
	var stun_def := AilmentDB.ailment("stun")
	var burn_def := AilmentDB.ailment("burn")
	_check(dummy.start_attack(AttackDef.make({"duration": 1.0, "super_armor": true})) and dummy.has_super_armor() and not dummy.can_take_ailment(stun_def) and dummy.can_take_ailment(burn_def)
		and not dummy.apply_ailment(stun, player) and dummy.apply_ailment(burn, player) and dummy.state == Entity.State.ATTACK,
		"CONTROL: a target in super armor (while swinging an armored move) can't be controlled - it takes damage over time all the same, and its swing goes on")
	dummy.cancel_attack()
	dummy._enter_state(Entity.State.IDLE)
	dummy.ailments.clear()
	dummy.height = 50.0
	_check(not dummy.can_take_ailment(stun_def) and not dummy.apply_ailment(stun, player) and dummy.apply_ailment(burn, player) and dummy.ailments.size() == 1, "CONTROL: an airborne target can't be controlled either")
	dummy.height = 0.0
	dummy.ailments.clear()
	dummy._enter_state(Entity.State.DOWN)
	_check(not dummy.can_take_ailment(stun_def) and not dummy.apply_ailment(stun, player), "CONTROL: ...nor one lying on the ground")
	dummy.reset(dummy.global_position)
	var boss := _spawn_monster(main, "ogre_boss", Vector2(700.0, 600.0))
	_check(boss.has_super_armor() and not boss.can_take_ailment(stun_def) and boss.can_take_ailment(burn_def) and not boss.try_ailment(stun, player) and boss.ailments.is_empty()
		and boss.apply_ailment(burn, player) and boss.ailments.has("burn") and boss.ailment_resist == 0.0,
		"CONTROL: a monster armored for good (the Ogre Boss) shakes controls off but still burns")

	# ---- 免疫(怪物表): 掷几率之前就不掷, 持续伤害也一样
	var warlord := _spawn_monster(main, "ogre_warlord", Vector2(900.0, 600.0))
	var immune: bool = (warlord.ailment_resist == 50.0 and warlord.is_immune_to("freeze") and warlord.is_immune_to("stun") and warlord.is_immune_to("burn") and not warlord.is_immune_to("poison")
		and not warlord.try_ailment(burn, player) and not player.is_immune_to("burn"))
	warlord.ailment_resist = 200.0
	immune = immune and not warlord.try_ailment(poison, player) and warlord.ailments.is_empty()
	warlord.ailment_resist = 0.0
	immune = immune and warlord.try_ailment(poison, player) and warlord.ailments.has("poison") and not warlord.try_ailment(burn, player) and warlord.ailments.size() == 1
	_check(immune, "AILMENT CHANCE: a monster's immunity in the table blocks that kind outright whatever the resistance (Ogre Warlord: never Burn); Poison goes on once the resistance is gone")

	# ---- 上上去的这一下手里的攻击作废; 受击硬直里的照旧走完硬直再被控住
	dummy.ailments.clear()
	_check(dummy.start_attack(AttackDef.make({"duration": 1.0})) and dummy.state == Entity.State.ATTACK and dummy.apply_ailment(stun, player) and dummy.state == Entity.State.IDLE
		and dummy.attack_def == null and _strikes_of(dummy).is_empty() and dummy.is_stunned(), "CONTROL: a control landing on a monster mid-swing cancels the swing")
	dummy.ailments.clear()
	dummy._on_ailments_changed()
	player.ailments.clear()
	player._on_ailments_changed()
	player.hp = player.max_hp
	player.take_hit(dummy, Hitbox.new(dummy, AttackDef.make({"damage": 1, "knockback": 0.0, "hitstop": 0.0, "stun": 0.5})))
	_check(player.state == Entity.State.HURT and player.apply_ailment(stun, dummy) and player.is_stunned() and player.state == Entity.State.HURT,
		"CONTROL: a control can land on a target in hit stun - the stun plays out first, the control's clock is already running")
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 60)
	_check(player.is_stunned() and not player.is_frozen() and player.anim.is_playing() and float(_layer(player, "stun")["left"]) < 1.6, "CONTROL: ...and once the hit stun is over the target is held (a Stun is not a Freeze: its animation keeps playing)")

	# ---- 被挑飞 / 击倒: 控制解了(倒地顶替了控制), 持续伤害留着
	player.ailments.clear()
	player._on_ailments_changed()
	player.hp = player.max_hp
	player.apply_ailment(stun, dummy)
	player.apply_ailment(burn, dummy)
	player.take_hit(dummy, Hitbox.new(dummy, AttackDef.make({"damage": 1, "knockback": 0.0, "hitstop": 0.0, "stun": 0.3, "launch": 400.0})))
	_check(player.is_airborne() and player.ailments.size() == 1 and player.ailments.has("burn") and not player.is_stunned(), "CONTROL: getting launched shakes a control off (the knockdown takes over); damage over time stays on")
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 240)
	player.apply_ailment(root, dummy)
	player.take_hit(dummy, Hitbox.new(dummy, AttackDef.make({"damage": 1, "knockback": 0.0, "hitstop": 0.0, "stun": 0.3, "down": 1.0})))
	_check(player.state == Entity.State.DOWN and not player.is_rooted() and player.ailments.size() == 1 and player.ailments.has("burn"), "CONTROL: so does a knockdown")
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 240)

	# ---- 重生 / 死了: 身上的清掉
	player.apply_ailment(stun, dummy)
	player.reset(player.global_position)
	_check(player.ailments.is_empty() and not player.is_stunned() and not player._stars.visible and is_equal_approx(float(player._flash_mat.get_shader_parameter("ailment_mix")), 0.0),
		"AILMENT: respawning clears every ailment - control, tint and stars")
	dummy.apply_ailment(stun, player)
	dummy.apply_ailment(burn, player)
	dummy.die()
	_check(dummy.ailments.is_empty() and not dummy.is_stunned() and not dummy.apply_ailment(burn, player) and not dummy.try_ailment(burn, player), "AILMENT: a dead target loses its ailments and takes none")

	# ---- 结算里: 打中了才掷, 没打中(被回避)不上, 这一下把目标打死的不上, 起身无敌的不上
	await _clear_field(main)
	var slime := _spawn_monster(main, "slime", Vector2(440.0, lane))
	slime.max_hp = 5000
	slime.hp = 5000
	var applied: Array = []
	battle.ailment_applied.connect(func(target: Entity, kind: String, source: Entity) -> void: applied.append([target, kind, source]))
	var tagged := AttackDef.make({"damage": 10, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 120.0, 80.0), "ailment": burn})
	var boxes: Array[Hitbox] = [Hitbox.new(player, tagged)]
	battle._resolve(boxes, player.arena, true)
	_check(slime.hp == 4989 and slime.ailments.has("burn") and int(_layer(slime, "burn")["per_tick"]) == 5 and applied == [[slime, "burn", player]],
		"AILMENT IN BATTLE: a landed hit with an ailment on it applies the ailment (a 100% one) and announces it - Burn from the starter gear: 10% of 100 magic attack against 28 defense is 5 a tick")
	var missed: Array = []
	battle.hit_missed.connect(func(_a: Entity, target: Entity, _h: Hitbox) -> void: missed.append(target))
	slime.evasion = 1000.0
	slime.ailments.clear()
	var hp_before := slime.hp
	var swing: Array[Hitbox] = [Hitbox.new(player, tagged)]
	battle._resolve(swing, player.arena, true)
	_check(slime.hp == hp_before and slime.ailments.is_empty() and missed == [slime] and applied.size() == 1, "AILMENT IN BATTLE: a hit that was dodged applies nothing")
	slime.evasion = 0.0
	slime.hp = 5
	var kill: Array[Hitbox] = [Hitbox.new(player, tagged)]
	battle._resolve(kill, player.arena, true)
	_check(slime.is_dead() and slime.ailments.is_empty() and applied.size() == 1, "AILMENT IN BATTLE: a hit that kills outright applies nothing - the target is already dead")
	var rising := _spawn_monster(main, "slime", Vector2(440.0, lane))
	rising.max_hp = 5000
	rising.hp = 5000
	rising._enter_state(Entity.State.GET_UP)
	var safe: Array[Hitbox] = [Hitbox.new(player, tagged)]
	battle._resolve(safe, player.arena, true)
	_check(rising.ailments.is_empty() and rising.hp == 5000 and applied.size() == 1, "AILMENT IN BATTLE: an invincible target (getting up) is skipped like a dead one")
	rising._enter_state(Entity.State.IDLE)
	rising.ailment_resist = 200.0
	var proof2: Array[Hitbox] = [Hitbox.new(player, tagged)]
	battle._resolve(proof2, player.arena, true)
	_check(rising.hp == 4989 and rising.ailments.is_empty() and applied.size() == 1, "AILMENT IN BATTLE: a landed hit on a target with 200 ailment resistance does not apply the ailment")
	var ward := _spawn_monster(main, "ogre_warlord", Vector2(470.0, lane))
	ward.hp = 5000
	ward.max_hp = 5000
	ward.ailment_resist = 0.0
	var burning: Array[Hitbox] = [Hitbox.new(player, AttackDef.make({"damage": 10, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 200.0, 220.0), "ailment": burn}))]
	var hp_ward := ward.hp
	battle._resolve(burning, player.arena, true)
	_check(ward.hp < hp_ward and ward.ailments.is_empty() and applied.size() == 1, "AILMENT IN BATTLE: ...nor does one on a monster that is immune to that kind, however high the chance")

	# ---- 怪物表里的招给人物上: 余烬史莱姆(火, 普攻灼烧 / 烈焰冲撞眩晕)、霜冻史莱姆(冰冻弹冰冻 / 寒冰束缚束缚)
	player.ailments.clear()
	player._on_ailments_changed()
	var ember := _spawn_monster(main, "ember_slime", Vector2(380.0, lane))
	ember.facing = 1
	var from_monster: Array[Hitbox] = [Hitbox.new(ember, ember.attack)]
	battle._resolve(from_monster, ember.arena, true)
	_check(player.ailments.has("burn") and int(_layer(player, "burn")["per_tick"]) == 2 and applied.size() == 2 and applied[1] == [player, "burn", ember] and player.hp < player.max_hp,
		"AILMENT IN BATTLE: an Ember Slime's attack burns the player - 4% of its attack a second against 28 defense is 2 a tick")
	player.knockback = Vector2.ZERO
	player.ailments.clear()
	player._on_ailments_changed()
	player.hp = player.max_hp
	player.global_position = _at(main, Vector2(400.0, lane))
	var bump: Array[Hitbox] = [Hitbox.new(ember, ember.skills[1])]
	battle._resolve(bump, ember.arena, true)
	_check(player.is_stunned() and is_equal_approx(float(_layer(player, "stun")["left"]), 1.2) and applied.size() == 3, "AILMENT IN BATTLE: its Blazing Bump stuns the player for 1.2 s")
	player.knockback = Vector2.ZERO
	player.ailments.clear()
	player._on_ailments_changed()
	player.hp = player.max_hp
	player.global_position = _at(main, Vector2(400.0, lane))
	var frost := _spawn_monster(main, "frost_slime", Vector2(380.0, lane))
	frost.facing = 1
	var bolt: Array[Hitbox] = [Hitbox.new(frost, frost.skills[0])]
	battle._resolve(bolt, frost.arena, true)
	_check(player.is_frozen() and player.ailments.has("freeze"), "AILMENT IN BATTLE: a Frost Slime's Freezing Bolt freezes the player")
	player.knockback = Vector2.ZERO
	player.ailments.clear()
	player._on_ailments_changed()
	player.global_position = _at(main, Vector2(400.0, lane))
	var bind: Array[Hitbox] = [Hitbox.new(frost, frost.skills[1])]
	battle._resolve(bind, frost.arena, true)
	_check(player.is_rooted() and not player.is_stunned() and player.ailments.has("root") and applied.size() == 5, "AILMENT IN BATTLE: its Ice Bind roots the player")

	# ---- 持续伤害把怪打死: 经验照给、特殊能力条涨 kill; 听到信号时目标已经是死的
	await _clear_field(main)
	player.reset(player.global_position)
	var weak := _spawn_monster(main, "slime", Vector2(700.0, lane))
	weak.max_hp = 5
	weak.hp = 5
	var tank := _spawn_monster(main, "slime", Vector2(760.0, lane))
	tank.max_hp = 5000
	tank.hp = 5000
	var box := [weak]
	var exp0 := player.exp
	var gauge0 := player.special
	ticks.clear()
	tank.apply_ailment(burn, player)
	weak.apply_ailment(burn, player)
	var died := await _until(func() -> bool: return (box[0] as Monster).is_dead(), 60)
	_check(died and (box[0] as Monster).ailments.is_empty() and ticks.size() == 2 and bool(ticks[0][2]) and not bool(ticks[1][2]) and tank.hp == 4995
		and player.exp == exp0 + CharacterDB.monster_exp(5, 1, 1) and is_equal_approx(player.special, gauge0 + float(player.special_gauge().gain["kill"])),
		"AILMENT KILL: a monster burned to death counts as the player's kill - the exp is given, the special gauge gets its kill share (once: the same tick on a monster it did not kill gives nothing), and the tick is announced after the death (listeners see it dead)  [exp +%d, gauge %s -> %s]" % [player.exp - exp0, str(gauge0), str(player.special)])
	# 读档也清掉(和增益 / 冷却一样不存)
	player.apply_ailment(stun, tank)
	player.apply_save(player.to_save())
	_check(player.ailments.is_empty() and not player.is_stunned(), "AILMENT: loading a save clears what is on the player (ailments are not saved)")
	await _drop(main)

# ---------------------------------------------------------------- 异常状态 / 属性在界面上
## 怪物头顶的状态图标和名字、人物状态条上的图标、中招 / 掉血的飘字、状态面板里的姿势、技能提示框里的属性和异常状态两行、人物窗口里的属强 / 属抗 / 异常抗性; 换语言
func _test_ailments_ui() -> void:
	_use_skills(_element_attack_skills())
	_probe_moves(["frost_sting"])
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var hud: CanvasLayer = main.get_node("HUD")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var ui: CanvasLayer = main.get_node("CharacterUI")
	var inv := player.inventory
	_pacify(main)
	await _mouse_move(Vector2(-200.0, -200.0))
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var dummy := _spawn_monster(main, "slime", Vector2(700.0, lane))
	dummy.max_hp = 5000
	dummy.hp = 5000
	await _step(2)
	_check(not dummy.tag.visible, "AILMENT UI: setup - an ordinary monster that was never hit shows nothing above its head")
	dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 10.0, "damage": 10.0}, player)
	await _step(2)
	_check(dummy.tag.visible and dummy.tag.status_text() == "Burn 10", "AILMENT UI: a monster carrying an ailment shows its tag even though it was never hit - names and seconds sit under the status icons")
	dummy.apply_debuff({"name": "Hexed", "time": 4.0, "stats": {"move_speed": -30.0}}, player)
	await _step(2)
	_check(dummy.tag.status_text() == "Burn 10  ·  Hexed 4", "AILMENT UI: debuffs are listed after the ailments")
	dummy._tick_debuffs(5.0)
	dummy._tick_ailments(11.0)
	await _step(2)
	_check(not dummy.tag.visible and dummy.tag.status_text() == "", "AILMENT UI: when everything has run out, the tag of an ordinary monster is gone again")

	# 飘字: 中招飘名字(这一种异常的颜色), 持续伤害的每一跳飘一个小一点的数字
	var tagged := AttackDef.make({"damage": 10, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 400.0, 80.0), "ailment": {"kind": "burn", "chance": 100.0, "time": 1.0, "damage": 10.0}})
	var boxes: Array[Hitbox] = [Hitbox.new(player, tagged)]
	battle._resolve(boxes, player.arena, true)
	await _step(1)
	var name_text := _floating_node(main, "Burn")
	_check(name_text != null and name_text.color == AilmentDB.ailment("burn").color and name_text.font_size == 15, "AILMENT UI: an ailment landing on a monster floats its name above it, in the ailment's color")
	await _until(func() -> bool: return _floating(main, "-5"), 40)
	var tick_text := _floating_node(main, "-5")
	_check(tick_text != null and tick_text.color == AilmentDB.ailment("burn").color and tick_text.font_size == 14, "AILMENT UI: every damage-over-time tick floats a smaller number in the same color")

	# 人物中了控制: 名字字更大, 状态面板写出来, 状态条上列出
	var ember := _spawn_monster(main, "ember_slime", Vector2(380.0, lane))
	ember.facing = 1
	var bump: Array[Hitbox] = [Hitbox.new(ember, ember.skills[1])]
	battle._resolve(bump, ember.arena, true)
	await _step(2)
	var shout := _floating_node(main, "Stun")
	_check(shout != null and shout.font_size == 20 and shout.color == AilmentDB.ailment("stun").color and hud._stance() == "(stunned)"
		and skills_ui._buff_strip.statuses.size() == 1 and str(skills_ui._buff_strip.statuses[0]["name"]) == "Stun",
		"AILMENT UI: a control landing on the player floats its name in big letters; the status panel and the player's status strip show it")

	# 换语言: 画出来的字跟着换
	player.ailments.clear()
	player._on_ailments_changed()
	player.apply_ailment({"kind": "stun", "chance": 100.0, "time": 30.0}, ember)
	dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 10.0, "damage": 10.0}, player)
	await _press("switch_language")
	await _step(2)
	_check(I18n.current() == "zh_CN" and hud._stance() == "(眩晕)" and dummy.tag.status_text() == "灼烧 10", "AILMENT UI: after F2 the status panel and the names above a monster are in Chinese")
	await _press("switch_language")
	await _step(2)
	_check(I18n.current() == "en" and hud._stance() == "(stunned)" and dummy.tag.status_text() == "Burn 10", "AILMENT UI: ...and back in English")
	player.ailments.clear()
	player._on_ailments_changed()

	# 技能提示框: 属性一行, 异常状态一行
	player.level = 30
	var book := player.skills
	book.add_sp(1000)
	for i in 10:
		book.learn("v_ember_cut", 30)
		book.learn("frost_sting", 30)
		book.learn("rising_slash", 30)
	book.set_slot(0, "v_ember_cut")
	book.set_slot(1, "frost_sting")
	book.set_slot(2, "rising_slash")
	await _step(2)
	var center := func(i: int) -> Vector2:
		return skills_ui.bar_slot(i).get_global_rect().get_center()
	await _mouse_move(center.call(0))
	var rows := _tooltip_rows(skills_ui)
	_check(rows.get("Element") == "Fire" and rows.get("Damage") == "150%" and rows.get("Burn") == "50%  ·  5.7 s  ·  15% / s",
		"AILMENT UI: the tooltip of an elemental skill names its element and its ailment - chance, time and damage per second (here at the top rank)  %s" % str(rows.get("Burn")))
	await _mouse_move(center.call(1))
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Element") == "Ice" and rows.get("Freeze") == "67%  ·  3.3 s", "AILMENT UI: ...at the top rank without the brackets")
	await _mouse_move(center.call(2))
	rows = _tooltip_rows(skills_ui)
	_check(not rows.has("Element") and not rows.has("Burn") and not rows.has("Freeze"), "AILMENT UI: an ordinary skill has neither row")
	await _mouse_move(Vector2(-200.0, -200.0))

	# 人物窗口: 属强 / 属抗两列 + 异常抗性一行
	await _press("toggle_character")
	await _step(4)
	var win: Rect2 = ui._window.get_global_rect()
	var table: Rect2 = ui._table.get_global_rect()
	var block: Rect2 = ui._elements.get_global_rect()
	_check(ui.is_open() and win.encloses(block) and block.position.y >= table.end.y and is_equal_approx(block.size.y, 75.0) and is_equal_approx(win.end.y, 720.0 - UiKit.WINDOW_BOTTOM)
		and win.position.y > 0.0 and is_equal_approx(win.position.x, 372.0),
		"CHARACTER UI: under the stat table the window carries the element block - a header row and one row per Fire / Ice / Light / Dark, inside the window  [window top y = %.0f, block %s]" % [win.position.y, str(block)])
	_check(ui._rows["el_fire"]["value"] == "0" and ui._rows["el_fire"]["bonus"] == "" and ui._rows["res_ice"]["value"] == "0" and ui._rows["res_ice"]["bonus"] == ""
		and ui._rows["ailment_resist"]["value"] == "0" and ui._rows["ailment_resist"]["bonus"] == "",
		"CHARACTER UI: without gear every Strengthening / Resistance is 0 with nothing in brackets")
	player.level = 26
	var wear := func(id: String) -> void:
		inv.add(ItemDB.item(id))
		inv.equip_from(_ref_of(inv, id))
	wear.call("ember_blade")
	wear.call("star_sapphire")
	wear.call("relic_band")
	await _step(2)
	_check(ui._rows["el_fire"]["value"] == "10" and ui._rows["el_fire"]["bonus"] == "(+10)" and ui._rows["el_fire"]["color"] == UiKit.GOOD and ui._rows["el_ice"]["value"] == "12"
		and ui._rows["res_fire"]["value"] == "10" and ui._rows["res_fire"]["bonus"] == "(+10)" and ui._rows["res_light"]["value"] == "0" and ui._rows["res_light"]["bonus"] == ""
		and ui._rows["ailment_resist"]["value"] == "20" and ui._rows["ailment_resist"]["bonus"] == "(+20)",
		"CHARACTER UI: gear's Strengthening, Resistance and ailment resistance show as totals with the bonus in green brackets")
	player.apply_debuff({"name": "Test Chill", "time": 30.0, "stats": {"res_ice": -15.0, "ailment_resist": -5.0}}, dummy)
	await _step(2)
	_check(ui._rows["res_ice"]["value"] == "-15" and ui._rows["res_ice"]["bonus"] == "(-15)" and ui._rows["res_ice"]["color"] == UiKit.BAD
		and ui._rows["ailment_resist"]["value"] == "15" and ui._rows["ailment_resist"]["bonus"] == "(+15)" and ui._rows["ailment_resist"]["color"] == UiKit.GOOD,
		"CHARACTER UI: the brackets hold the whole bonus, debuffs included - a net loss is red (Ice Resistance -15), 20 from gear less 5 is still a green +15  [%s %s]" % [ui._rows["res_ice"], ui._rows["ailment_resist"]])
	player._tick_debuffs(31.0)
	await _step(2)
	_check(ui._rows["res_ice"]["value"] == "0" and ui._rows["res_ice"]["bonus"] == "" and ui._rows["ailment_resist"]["value"] == "20", "CHARACTER UI: the rows follow the player live (debuff over)")
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

# ---------------------------------------------------------------- 属性攻击 / 多属性的攻击(任务 82)
## 属性攻击 / 多属性的技能(任务 82)用的探针表: 技能表加四个探针——v_duo(火 + 冰两种属性的攻击技能)、v_pact(只带属性攻击的增益: 暗, 6 秒)、
## v_affinity(只带属性攻击的被动: 火 + 冰)、v_ember_cut(自带灼烧的火属性近战，独立验证伤害和按级成长的异常)。用完 SkillDB._reset() 再 ensure_loaded() 读回真的
func _element_attack_skills() -> Dictionary:
	var sd: Dictionary = preload("res://tests/skill_fixture.gd").with_probe_space()
	var list: Array = []
	for s: Dictionary in sd["skills"]:
		list.append(s)
	list.append({"id": "v_duo", "name": "Twin Edge", "type": "attack", "icon": "res://assets/icons/skills/flame_slash.png", "pos": [3, 6], "element": ["ice", "fire"],
		"desc": "A probe: an attack that carries two elements.", "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 197, 241], "damage": 60}]})
	list.append({"id": "v_pact", "name": "Dark Pact", "type": "buff", "icon": "res://assets/icons/skills/war_cry.png", "pos": [4, 6], "mp": 5, "time": 6, "attack_element": "dark",
		"desc": "A probe: a buff that lends every attack an element."})
	list.append({"id": "v_affinity", "name": "Twin Affinity", "type": "passive", "icon": "res://assets/icons/skills/basic_mastery.png", "pos": [3, 7], "attack_element": ["ice", "fire"],
		"desc": "A probe: a passive that lends every attack two elements."})
	list.append({"id": "v_ember_cut", "name": "Ember Cut", "type": "attack", "icon": "res://assets/icons/skills/flame_slash.png", "pos": [4, 7],
		"max_rank": 10, "req_sp": 20, "element": "fire", "hits": [{"from": 0.16, "to": 0.26, "box": [5, 0, 225, 197], "damage": [60, 10],
			"ailment": {"kind": "burn", "chance": 50, "time": [3, 0.3], "damage": [6, 1]}}]})
	sd["skills"] = list
	return sd

## 属性攻击(任务 82)的探针道具: 火焰之刃(武器, 属性攻击: 火)、日月双刃(武器, 只带两种属性攻击: 光 + 暗)、火蜥蜴药水(只带属性攻击的增益药水: 火, 10 秒)、
## 火力 tonic(属性加成 + 属性攻击的药水)
func _element_attack_items() -> Dictionary:
	var id: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	var items: Array = []
	for it: Dictionary in id["items"]:
		items.append(it)
	items.append({"id": "v_flame_edge", "name": "Flame Edge", "type": "equipment", "slot": "weapon", "level": 1, "rarity": "uncommon", "icon": "res://assets/icons/ember_blade.png",
		"stats": {"atk": 10}, "attack_element": "fire", "desc": "A probe: a blade that lends every attack its fire.", "price": 0})
	items.append({"id": "v_sun_moon", "name": "Sun-Moon Blades", "type": "equipment", "slot": "weapon", "level": 1, "rarity": "uncommon", "icon": "res://assets/icons/iron_sword.png",
		"attack_element": ["dark", "light"], "desc": "A probe: a blade that carries nothing but two elements.", "price": 0})
	items.append({"id": "v_fire_draught", "name": "Fire Draught", "type": "consumable", "rarity": "common", "icon": "res://assets/icons/tonic_strength.png",
		"effect": {"buff": {"time": 10, "attack_element": "fire"}}, "desc": "A probe: a draught that lends every attack its fire for a while.", "price": 0})
	items.append({"id": "v_fire_tonic", "name": "Fire Tonic", "type": "consumable", "rarity": "common", "icon": "res://assets/icons/tonic_strength.png",
		"effect": {"buff": {"time": 60, "stats": {"str": 20}, "attack_element": "fire"}}, "desc": "A probe: strength and a fire attack for a minute.", "price": 0})
	id["items"] = items
	return id

## 属性攻击(任务 82)的探针特性: 火之亲和(属性加成 + 属性攻击: 火)、暗之契约(只带属性攻击: 暗)
func _element_attack_traits() -> Dictionary:
	var td: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TraitDB.PATH))
	var list: Array = []
	for t: Dictionary in td["traits"]:
		list.append(t)
	list.append({"id": "v_affinity", "name": "Fire Affinity", "desc": "A probe: a trait that lends every attack its fire.", "points": "qp", "max": 1, "cost": 1, "stats": {"el_fire": 10}, "attack_element": "fire"})
	list.append({"id": "v_pact", "name": "Dark Pact", "desc": "A probe: a trait that lends every attack darkness.", "points": "tp", "max": 1, "cost": 1, "attack_element": "dark"})
	td["traits"] = list
	return td

## 把道具表里的一件探针道具读进来(同 _use_shield_gear)
func _use_attack_gear() -> void:
	ItemDB.ensure_loaded()
	ItemDB._reset()
	ItemDB._parse(_element_attack_items())
	ItemDB._loaded = true

## 属性攻击 / 多属性的配置(任务 82): 配置里 element / attack_element 的写法(一种 / 几种, 去重、按次序; 写坏了的各报一条、不收); 技能(攻击技能的几种属性、
## 增益 / 被动技能的属性攻击, 只带属性攻击的也行)、怪物的一招(几种属性, element_effects 要有属性可带)、装备 / 增益药水 / 特性的读法; 真表只有女巫师的两招自带双属性
func _test_element_attack_config() -> void:
	var FIRE: int = AttackDef.Element.FIRE
	var ICE: int = AttackDef.Element.ICE
	var LIGHT: int = AttackDef.Element.LIGHT
	var DARK: int = AttackDef.Element.DARK

	# ---- 配置的写法: AttackDef.parse_elements(技能 / 怪物 / 装备 / 药水 / 特性都走它)
	var errs: Array = []
	var parse := func(v, key := "element", none := "不写 = 无属性") -> String:
		errs.clear()
		return "%s|%d" % [str(AttackDef.parse_elements(v, "X", _collect(errs), key, none)), errs.size()]
	_check(parse.call(null) == "[]|0" and parse.call("fire") == "[1]|0" and parse.call(["ice", "fire"]) == "[1, 2]|0" and parse.call(["fire", "fire"]) == "[1]|0"
		and parse.call(["dark", "light", "ice", "fire"]) == "[1, 2, 3, 4]|0",
		"ELEMENT ATTACK CONFIG: an element is written as one id or an array of ids; doubles are kept once and the order is always Fire, Ice, Light, Dark (Fire first, as DNF defaults to)")
	_check(parse.call("water") == "[]|1" and parse.call(7) == "[]|1" and parse.call(["fire", 5]) == "[1]|1" and parse.call([]) == "[]|1" and parse.call(["fire", "wind", 5, []]) == "[1]|3",
		"ELEMENT ATTACK CONFIG: a misspelled element, a number, an empty array and junk inside an array are each reported once and left out - the rest of the array is kept")
	parse.call("water")
	var unknown: String = str(errs[0]) if not errs.is_empty() else "(nothing)"
	parse.call([])
	var empty: String = str(errs[0]) if not errs.is_empty() else "(nothing)"
	var keyed: String = parse.call("wind", "attack_element", "不写 = 没有")
	var keyed_msg: String = str(errs[0]) if not errs.is_empty() else "(nothing)"
	_check(unknown == "X 的 element 只能是 [\"fire\", \"ice\", \"light\", \"dark\"](不写 = 无属性): 'water'" and empty == "X 的 element 至少要写一种属性(不写 = 无属性): '[]'"
		and keyed == "[]|1" and keyed_msg == "X 的 attack_element 只能是 [\"fire\", \"ice\", \"light\", \"dark\"](不写 = 没有): 'wind'",
		"ELEMENT ATTACK CONFIG: the messages name the place, the field and what was written - the same words as before for a move's element, 'nothing' for a source's  [%s / %s / %s]" % [unknown, empty, keyed_msg])

	# ---- 真的表: 三招双属性，其他技能最多一种。技能、装备、药水和特性仍不赋予攻击属性。
	SkillDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	ItemDB.ensure_loaded()
	TraitDB.ensure_loaded()
	var multi := {}
	var sourced := 0
	for def: SkillDef in SkillDB.skills():
		if def.elements.size() > 1:
			multi[def.id] = def.elements
		sourced += 1 if not def.attack_elements.is_empty() else 0
	for id in ItemDB.ids():
		var it: ItemDef = ItemDB.item(id)
		sourced += 1 if not it.attack_elements.is_empty() else 0
		sourced += 1 if it.effect.get("buff", {}).has("elements") else 0
	for d in TraitDB.traits():
		sourced += 1 if not d.attack_elements.is_empty() else 0
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty() and ItemDB.errors.is_empty() and TraitDB.errors.is_empty() and sourced == 0
		and multi == {"rimefire": [FIRE, ICE], "eclipse_pair": [LIGHT, DARK], "astral_seed": [ICE, LIGHT]}
		and SkillDB.skill("fire_ball").elements == [FIRE] and SkillDB.skill("flame_slash").elements.is_empty() and SkillDB.skill("frost_sting").elements == [ICE] and SkillDB.skill("rising_slash").elements.is_empty()
		and SkillDB.skill("war_cry").attack_elements.is_empty() and ItemDB.item("ember_blade").attack_elements.is_empty(),
		"ELEMENT ATTACK CONFIG: only Rimefire Twins, Eclipse Twins and Astral Seed carry two elements, no skill, item or trait grants an attack element")

	# ---- 技能表里的探针: 攻击技能写两种属性(读进来按次序, 每一段都带、各是各的一份); 增益 / 被动技能只带属性攻击也行(增益跟着 time 计时)
	_use_skills(_element_attack_skills())
	var duo: SkillDef = SkillDB.skill("v_duo")
	var pact: SkillDef = SkillDB.skill("v_pact")
	var affinity: SkillDef = SkillDB.skill("v_affinity")
	var data: AttackDef = SkillDB.attack(duo, 1)
	data.elements.append(LIGHT)
	_check(SkillDB.errors.is_empty() and duo.elements == [FIRE, ICE] and SkillDB.attack(duo, 1).elements == [FIRE, ICE] and duo.attack_elements.is_empty()
		and pact.type == SkillDef.Type.BUFF and pact.attack_elements == [DARK] and pact.stats.is_empty() and pact.buff_time.at(1) == 6.0
		and affinity.type == SkillDef.Type.PASSIVE and affinity.attack_elements == [FIRE, ICE] and affinity.stats.is_empty(),
		"ELEMENT ATTACK CONFIG: a skill reads two elements in order and every hit segment carries its own copy; a buff and a passive may carry nothing but an attack element - the buff keeps its time  %s" % str(SkillDB.errors))
	_check(duo.elements == [FIRE, ICE] and SkillDB.buff(pact, 1).get("elements", []) == [DARK] and SkillDB.buff(SkillDB.skill("war_cry"), 1)["elements"] == [],
		"ELEMENT ATTACK CONFIG: the segment's copy is not the skill's own; SkillDB.buff hands the buff's attack elements on")
	var pact_rows := _rows_of(SkillDB.value_lines(pact, 1))
	var affinity_rows := _rows_of(SkillDB.value_lines(affinity, 0))
	_check(pact_rows.get("Attack Element", "") == "Dark" and pact_rows.get("Duration", "") == "6 s" and affinity_rows.get("Attack Element", "") == "Fire  ·  Ice",
		"ELEMENT ATTACK CONFIG: tooltip lines - the buff lists its attack element and its duration, the passive lists both of its elements")

	# ---- 写坏的技能: 每一处各报一条
	var hit := [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}]
	var icon := "res://icon.svg"
	_use_skills({"basic": {"ground": [{}], "air": {}}, "skills": [
		{"id": "v_bad", "name": "Bad", "type": "attack", "icon": icon, "pos": [0, 0], "element": ["fire", "wind", 5, []], "hits": hit},
		{"id": "v_empty", "name": "Empty", "type": "attack", "icon": icon, "pos": [1, 0], "element": [], "hits": hit},
		{"id": "v_on_attack", "name": "On Attack", "type": "attack", "icon": icon, "pos": [2, 0], "attack_element": "fire", "hits": hit},
		{"id": "v_pact_no_time", "name": "No Time", "type": "buff", "icon": icon, "pos": [3, 0], "attack_element": "fire"},
		{"id": "v_pact_bad", "name": "Bad Pact", "type": "buff", "icon": icon, "pos": [0, 1], "time": 5, "attack_element": "wind"},
		{"id": "v_affinity_bad", "name": "Bad Affinity", "type": "passive", "icon": icon, "pos": [1, 1], "attack_element": "nope"},
		{"id": "v_affinity_plain", "name": "Plain", "type": "passive", "icon": icon, "pos": [2, 1]},
		{"id": "v_buff_nothing", "name": "Nothing", "type": "buff", "icon": icon, "pos": [3, 1], "time": 3},
	]})
	var bad := SkillDB.errors
	_check(bad.size() == 10 and _reports(bad, "技能 'v_bad' 的 element 只能是 [\"fire\", \"ice\", \"light\", \"dark\"](不写 = 无属性): 'wind'") and _reports(bad, "技能 'v_bad' 的 element 只能是 [\"fire\", \"ice\", \"light\", \"dark\"](不写 = 无属性): '5'")
		and _reports(bad, "技能 'v_bad' 的 element 只能是 [\"fire\", \"ice\", \"light\", \"dark\"](不写 = 无属性): '[]'") and _reports(bad, "技能 'v_empty' 的 element 至少要写一种属性(不写 = 无属性): '[]'")
		and _reports(bad, "技能 'v_on_attack' 里有不认识的字段 'attack_element'") and _reports(bad, "技能 'v_pact_no_time' 的 time 在 1 级的值")
		and _reports(bad, "技能 'v_pact_bad' 的 attack_element 只能是 [\"fire\", \"ice\", \"light\", \"dark\"](不写 = 没有): 'wind'") and _reports(bad, "技能 'v_affinity_bad' 的 attack_element 只能是 [\"fire\", \"ice\", \"light\", \"dark\"](不写 = 没有): 'nope'")
		and _reports(bad, "技能 'v_affinity_plain' 的 stats 是空的") and _reports(bad, "技能 'v_buff_nothing': 增益技能要有 stats(一段时间内的属性加成)、heal(回血)、shield(护盾)或者 attack_element(属性攻击), 至少要一样"),
		"ELEMENT ATTACK VALIDATION: every broken element / attack element on a skill is reported once - an unknown id, a number, an empty array, an attack element on an attack skill, a buff without a time, a buff with nothing usable (%d)  %s" % [bad.size(), str(bad)])
	_check(SkillDB.skill("v_bad").elements == [FIRE] and SkillDB.skill("v_empty").elements.is_empty() and SkillDB.skill("v_on_attack").attack_elements.is_empty()
		and SkillDB.skill("v_pact_bad").attack_elements.is_empty() and SkillDB.skill("v_affinity_bad").attack_elements.is_empty() and SkillDB.skill("v_affinity_plain") != null,
		"ELEMENT ATTACK VALIDATION: what could be read is kept - one good id out of four; nothing usable reads as none")

	# ---- 怪物的一招: 几种属性; element_effects 要有属性可带
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "m_duo", "scene": "res://scenes/slime.tscn", "name": "M Duo", "hp": 10, "cost": 10,
			"attack": {"duration": 0.36, "active_to": 0.24, "box": [2, 0, 46, 26], "element": ["dark", "fire"], "element_effects": true},
			"skills": [{"name": "M Skill", "duration": 0.4, "cooldown": 3, "element": ["ice", "wind", "ice"],
				"hits": [{"kind": "shot", "from": 0.1, "speed": 300, "range": 300, "box": [0, 0, 50, 60], "damage": 5}]}]},
		{"id": "m_none", "scene": "res://scenes/slime.tscn", "name": "M None", "hp": 10, "cost": 10,
			"attack": {"duration": 0.36, "active_to": 0.24, "box": [2, 0, 46, 26], "element": [], "element_effects": true},
			"skills": [{"name": "M Skill", "duration": 0.4, "cooldown": 3, "element": ["nope"],
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 5}]}]},
	]})
	MonsterDB._loaded = true
	bad = MonsterDB.errors
	_check(bad.size() == 4 and _reports(bad, "怪物 'm_duo' 的 skills[0] 的 element 只能是 [\"fire\", \"ice\", \"light\", \"dark\"](不写 = 无属性): 'wind'")
		and _reports(bad, "怪物 'm_none' 的 attack 的 element 至少要写一种属性(不写 = 无属性): '[]'")
		and _reports(bad, "怪物 'm_none' 的 attack 写了 element_effects: true(自带属性的附加效果)却没写 element(属性): 没有属性可带, 当没写")
		and _reports(bad, "怪物 'm_none' 的 skills[0] 的 element 只能是 [\"fire\", \"ice\", \"light\", \"dark\"](不写 = 无属性): 'nope'"),
		"ELEMENT ATTACK VALIDATION: a monster's move reports a bad element inside an array, an empty array, a flag with no element to carry and a wholly unknown element (%d)  %s" % [bad.size(), str(bad)])
	_check(MonsterDB.monster("m_duo").attack.elements == [FIRE, DARK] and MonsterDB.monster("m_duo").attack.element_effects and MonsterDB.monster("m_duo").skills[0].attack.elements == [ICE]
		and MonsterDB.monster("m_none").attack.elements.is_empty() and not MonsterDB.monster("m_none").attack.element_effects and MonsterDB.monster("m_none").skills[0].attack.elements.is_empty(),
		"ELEMENT ATTACK VALIDATION: what could be read is kept - Fire and Dark in order, one Ice out of three; a move left with no element loses its flag too")

	# ---- 装备 / 增益药水: 属性攻击读得出来; 只带属性攻击的也行; 药水的说明里写一句
	_use_attack_gear()
	var edge: ItemDef = ItemDB.item("v_flame_edge")
	var blades: ItemDef = ItemDB.item("v_sun_moon")
	var draught: ItemDef = ItemDB.item("v_fire_draught")
	_check(ItemDB.errors.is_empty() and edge.attack_elements == [FIRE] and blades.attack_elements == [LIGHT, DARK] and blades.stats.is_empty()
		and ItemDB.describe_effect(draught.effect) == "Fire Attack for 10 s" and ItemDB.describe_effect(ItemDB.item("v_fire_tonic").effect) == "Strength +20 · Fire Attack for 60 s",
		"ELEMENT ATTACK CONFIG: gear reads its attack element (one, or two in order) and may carry nothing else; a potion's buff may carry nothing but one, and its text says so - after the stats  %s" % str(ItemDB.errors))
	_check(ItemDB.describe_effect({"buff": {"time": 3.0, "stats": {"str": 5}, "armor": true, "elements": [FIRE, DARK]}}) == "Strength +5 · Super Armor · Fire  ·  Dark Attack for 3 s",
		"ELEMENT ATTACK CONFIG: the potion's line names every element of its attack")
	# 写坏了的: 各报一条、不收; 药水的增益什么都没带的照旧报(话里多了 attack_element)
	var id: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	var items: Array = []
	for it: Dictionary in id["items"]:
		items.append(it)
	items.append({"id": "v_bad_edge", "name": "Bad Edge", "type": "equipment", "slot": "weapon", "level": 1, "rarity": "uncommon", "icon": "res://assets/icons/iron_sword.png",
		"stats": {"atk": 1}, "attack_element": ["fire", "wind"]})
	items.append({"id": "v_bad_draught", "name": "Bad Draught", "type": "consumable", "rarity": "common", "icon": "res://assets/icons/tonic_strength.png",
		"effect": {"buff": {"time": 10, "attack_element": "wind"}}})
	items.append({"id": "v_nothing", "name": "Nothing", "type": "consumable", "rarity": "common", "icon": "res://assets/icons/tonic_strength.png", "effect": {"buff": {"time": 10}}})
	id["items"] = items
	ItemDB._reset()
	ItemDB._parse(id)
	ItemDB._loaded = true
	var ibad := ItemDB.errors
	_check(ibad.size() == 3 and _reports(ibad, "道具 'v_bad_edge' 的 attack_element 只能是 [\"fire\", \"ice\", \"light\", \"dark\"](不写 = 没有): 'wind'")
		and _reports(ibad, "道具 'v_bad_draught' 的 effect.buff 的 attack_element 只能是 [\"fire\", \"ice\", \"light\", \"dark\"](不写 = 没有): 'wind'")
		and _reports(ibad, "道具 'v_nothing' 的 effect.buff 要有 stats(属性加成)、armor(霸体)、shield(护盾)或者 attack_element(属性攻击), 不然喝了什么也不发生"),
		"ELEMENT ATTACK VALIDATION: an unknown element on gear and in a potion's buff is reported once and left out; a potion's buff with nothing at all is still reported (%d)  %s" % [ibad.size(), str(ibad)])
	_check(ItemDB.item("v_bad_edge").attack_elements == [FIRE] and not ItemDB.item("v_bad_draught").effect.has("buff"),
		"ELEMENT ATTACK VALIDATION: the good id next to the bad one is kept; a buff with nothing usable is dropped as before")

	# ---- 特性: 和属性加成 / 强化 / 护盾都能一起写, 只带它的也行; 窗口那一行的后面接一句(技能表先读回真的: 特性的强化要查它; 怪物表也在它前头)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_use_traits(_element_attack_traits())
	var t_affinity: TraitDef = TraitDB.def("v_affinity")
	var t_pact: TraitDef = TraitDB.def("v_pact")
	_check(TraitDB.errors.is_empty() and t_affinity.attack_elements == [FIRE] and t_pact.attack_elements == [DARK] and t_pact.stats.is_empty() and not t_pact.has_reinforce()
		and TraitDB.effect_text(t_affinity, 1) == "Fire Strengthening +10  ·  Fire Attack" and TraitDB.effect_text(t_pact, 1) == "Dark Attack"
		and TraitDB.def("might").attack_elements.is_empty(), "ELEMENT ATTACK CONFIG: a trait reads its attack element next to a stat bonus or on its own; its line in the window appends it  %s" % str(TraitDB.errors))
	var td: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TraitDB.PATH))
	var tlist: Array = []
	for t: Dictionary in td["traits"]:
		tlist.append(t)
	tlist.append({"id": "v_bad_affinity", "name": "Bad Affinity", "points": "qp", "cost": 1, "attack_element": "wind"})
	tlist.append({"id": "v_nothing", "name": "Nothing", "points": "qp", "cost": 1})
	td["traits"] = tlist
	_use_traits(td)
	var tbad := TraitDB.errors
	_check(tbad.size() == 2 and _reports(tbad, "traits[7] 'v_bad_affinity' 的 attack_element 只能是 [\"fire\", \"ice\", \"light\", \"dark\"](不写 = 没有): 'wind'")
		and _reports(tbad, "traits[8] 'v_nothing' 要写 stats(属性加成)和 reinforce(强化一个技能)里的一种, 这一项不要了") and TraitDB.def("v_bad_affinity") != null and TraitDB.def("v_nothing") == null,
		"ELEMENT ATTACK VALIDATION: a bad element on a trait is reported and left out; a trait with nothing at all is dropped as before (%d)  %s" % [tbad.size(), str(tbad)])

	# ---- 重新读真的(怪物表先读: 技能表读完要查召唤物在不在怪物表里)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()
	ItemDB._reset()
	ItemDB.ensure_loaded()
	TraitDB._reset()
	TraitDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty() and ItemDB.errors.is_empty() and TraitDB.errors.is_empty() and SkillDB.skill("fire_ball").elements == [FIRE] and SkillDB.skill("flame_slash").elements.is_empty()
		and SkillDB.skill("v_duo") == null and ItemDB.item("v_flame_edge") == null and TraitDB.def("v_affinity") == null,
		"ELEMENT ATTACK VALIDATION: the real skill / item / trait / monster tables are back after the probe ones")

## 属性攻击 / 多属性的规则(任务 82): 带几种属性的攻击按(攻方属强 - 目标属抗)差值最高的那一种算属强(一样高按次序, 火在前), 防御 / 暴击的次序不变, 怪物的招也一样;
## 属性攻击(装备 / 被动 / 特性 / 增益, 含药水)让人物的每一个攻击带上属性——普攻和没写属性的技能吃属强, 自带属性的技能和它并在一起, 来源没了就没了, 重复的只算一个;
## 召唤物 / 怪物没有; 属性自带的附加效果几种都掷(暗的穿透也是); 多属性的技能每种得一枚纹章, 属性攻击带来的不得
func _test_element_attack_rules() -> void:
	var FIRE: int = AttackDef.Element.FIRE
	var ICE: int = AttackDef.Element.ICE
	var LIGHT: int = AttackDef.Element.LIGHT
	var DARK: int = AttackDef.Element.DARK
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	_pacify(main)
	var lane := 416.0
	player.global_position = _at(main, Vector2(300.0, lane))
	player.facing = 1
	player.mp_regen = 0.0
	await _step(3)
	var quiet := {"damage": 100, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0}
	var plain := AttackDef.make(quiet)
	var duo := AttackDef.make({"damage": 100, "elements": [ICE, FIRE], "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var fire_only := AttackDef.make({"damage": 100, "elements": [FIRE], "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var dummy := _spawn_monster(main, "ogre", Vector2(500.0, 560.0))
	var target := _spawn_monster(main, "slime", Vector2(900.0, lane))
	target.max_hp = 5000
	target.hp = 5000
	target.element_resist.clear()
	dummy.element_resist.clear()
	dummy.element_power.clear()
	var box := Hitbox.new(dummy, duo)
	_check(dummy.attack_power == 100 and _damage(dummy, target, duo) == 100 and box.elements() == [FIRE, ICE] and box.best_element_on(target) == FIRE
		and Hitbox.new(dummy, plain).elements() == [] and Hitbox.new(dummy, plain).best_element_on(target) == AttackDef.Element.NONE,
		"ELEMENT ATTACK RULES: a two-element hit with no Strengthening and no Resistance deals what a plain hit does; the hitbox lists its elements in order (Fire before Ice however they were written); a plain hit has none")
	dummy.element_power["fire"] = 22.0
	_check(_damage(dummy, target, duo) == 110 and _damage(dummy, target, fire_only) == 110 and _damage(dummy, target, plain) == 100,
		"ELEMENT ATTACK RULES: Fire +22 makes the two-element hit 10%% harder (110), the same as a fire-only hit; a plain hit is untouched")
	dummy.element_power["ice"] = 44.0
	_check(_damage(dummy, target, duo) == 120 and box.best_element_on(target) == ICE, "ELEMENT ATTACK RULES: Ice +44 beats Fire +22 - the hit goes by Ice (120)")
	target.element_resist["ice"] = 40.0
	_check(_damage(dummy, target, duo) == 110 and box.best_element_on(target) == FIRE,
		"ELEMENT ATTACK RULES: the target's Resistance counts in the difference - Ice 44 - 40 leaves Fire's 22 the better one (110)")
	dummy.element_power["fire"] = 0.0
	_check(_damage(dummy, target, duo) == 102 and box.best_element_on(target) == ICE, "ELEMENT ATTACK RULES: with Fire gone the 4 points of Ice are all there is (102)")
	dummy.element_power["ice"] = 0.0
	target.element_resist["ice"] = 20.0
	target.element_resist["fire"] = 30.0
	_check(_damage(dummy, target, duo) == 91 and box.best_element_on(target) == ICE,
		"ELEMENT ATTACK RULES: when every difference is negative the least bad one is used - Ice -20 over Fire -30 (91)")
	dummy.element_power["ice"] = 0.0
	target.element_resist["ice"] = 30.0
	_check(_damage(dummy, target, duo) == 86 and box.best_element_on(target) == FIRE, "ELEMENT ATTACK RULES: a tie goes to the first element in order - Fire, as DNF defaults to (86)")
	target.element_resist["fire"] = 10000.0
	target.element_resist["ice"] = 10000.0
	_check(_damage(dummy, target, duo) == 1, "ELEMENT ATTACK RULES: an elemental hit never drops under 1, whatever it goes by")
	dummy.element_power["fire"] = 0.0
	dummy.element_power["ice"] = 44.0
	target.element_resist.clear()
	target.element_resist["ice"] = 33.0
	target.defense = 200
	_check(_damage(dummy, target, plain) == 50 and _damage(dummy, target, duo) == 53 and target.damage_taken(Hitbox.new(dummy, duo), true) == 80,
		"ELEMENT ATTACK RULES: the order is unchanged - defense first (200: 100 -> 50), the element next (11 points: 50 -> 52.5 -> 53), the critical multiplier last (80)")
	# 怪物的招: 怪物没有属强, 几种属性的按人物属抗最低的那一种算
	target.defense = 0
	dummy.element_power["ice"] = 0.0
	player.element_resist.clear()
	player.element_resist["fire"] = 30.0
	var onto_player := player.damage_taken(Hitbox.new(dummy, plain))
	_check(player.damage_taken(Hitbox.new(dummy, duo)) == onto_player and Hitbox.new(dummy, duo).best_element_on(player) == ICE,
		"ELEMENT ATTACK RULES: a monster's two-element move goes by the element the player resists least (Ice, 0) - no softer than a plain hit")
	player.element_resist["ice"] = 30.0
	player.element_resist["fire"] = 0.0
	_check(player.damage_taken(Hitbox.new(dummy, duo)) == onto_player and Hitbox.new(dummy, duo).best_element_on(player) == FIRE, "ELEMENT ATTACK RULES: ...and by Fire when the player resists Ice instead")
	player.element_resist["fire"] = 30.0
	_check(player.damage_taken(Hitbox.new(dummy, duo)) == maxi(1, roundi(float(onto_player) * CharacterDB.element_scale(0.0, 30.0))), "ELEMENT ATTACK RULES: ...and softer by 30 when both are resisted")

	# ---- 属性攻击(装备): 普攻和没写属性的技能带上它, 因此吃属强; 磨损了 / 脱了就没了
	_use_attack_gear()
	_use_skills(_element_attack_skills())
	_use_traits(_element_attack_traits())
	_check(SkillDB.errors.is_empty() and ItemDB.errors.is_empty() and TraitDB.errors.is_empty(), "ELEMENT ATTACK RULES: setup - the probe tables read clean")
	dummy.element_power["fire"] = 0.0
	dummy.element_resist.clear()
	dummy.defense = 0
	dummy.max_hp = 5000
	dummy.hp = 5000
	_check(player.attack_elements == [] and Hitbox.new(player, plain).elements() == [] and Hitbox.new(player, player.basic_combo[0]).elements() == []
		and dummy.attack_elements == [] and Hitbox.new(dummy, plain).elements() == [],
		"ELEMENT ATTACK RULES: nobody starts with an attack element - not the player, not a monster; a monster has no source at all")
	_wear(player, "v_flame_edge")
	await _step(2)
	player.element_power["fire"] = 0.0
	var bare := _damage(player, dummy, plain)
	var rising := SkillDB.attack(SkillDB.skill("rising_slash"), 1)
	player.element_power["fire"] = 22.0
	var armed := Hitbox.new(player, plain)
	_check(player.attack_elements == [FIRE] and armed.elements() == [FIRE] and armed.best_element_on(dummy) == FIRE and Hitbox.new(player, player.basic_combo[0]).elements() == [FIRE]
		and Hitbox.new(player, rising).elements() == [FIRE] and _damage(player, dummy, plain) == roundi(float(bare) * 1.1),
		"ELEMENT ATTACK RULES: wearing the fire blade gives the player a Fire attack element - a plain hit, the basic combo and a skill without an element all go by Fire and hit 10%% harder with Fire +22 (%d -> %d)" % [bare, _damage(player, dummy, plain)])
	dummy.element_resist["fire"] = 22.0
	dummy.element_resist["ice"] = -22.0
	_check(_damage(player, dummy, plain) == bare, "ELEMENT ATTACK RULES: the target's Fire Resistance cancels it; a weakness to Ice does nothing for a hit that carries only Fire")
	dummy.element_resist.clear()
	# 后面那几下要能逐点对上: 不出暴击
	player.crit_rate = 0.0
	player.magic_crit_rate = 0.0
	_check(player.inventory.unequip("weapon") and player.attack_elements == [] and Hitbox.new(player, plain).elements() == [],
		"ELEMENT ATTACK RULES: taking the blade off takes the element with it")
	_wear(player, "v_flame_edge")
	await _step(2)
	var stack: ItemStack = player.inventory.stack_at(Inventory.Ref.equip("weapon"))
	stack.durability = 0.0
	player._refresh_stats()
	_check(player.attack_elements == [], "ELEMENT ATTACK RULES: a worn-out blade lends nothing - same as its stats")
	stack.durability = 10.0
	player._refresh_stats()
	_check(player.attack_elements == [FIRE], "ELEMENT ATTACK RULES: ...and mended it is back")

	# ---- 几种一起: 装备的两种、被动 / 特性给的并上去, 重复的只算一个; 0 级的不算
	_wear(player, "v_sun_moon")
	await _step(2)
	_check(player.attack_elements == [LIGHT, DARK] and Hitbox.new(player, plain).elements() == [LIGHT, DARK], "ELEMENT ATTACK RULES: a blade may lend two elements - listed in order")
	player.skills.add_sp(100)
	var learned := player.skills.learn("v_affinity", player.level)
	player._refresh_stats()
	_check(learned and player.attack_elements == [FIRE, ICE, LIGHT, DARK] and player.skills.passive_attack_elements() == [FIRE, ICE],
		"ELEMENT ATTACK RULES: a learned passive adds its two elements to the blade's - all four, in order")
	_wear(player, "v_flame_edge")
	await _step(2)
	_check(player.attack_elements == [FIRE, ICE], "ELEMENT ATTACK RULES: the same element from gear and from a passive counts once")
	player.skills.ranks["v_affinity"] = 0
	player._refresh_stats()
	_check(player.attack_elements == [FIRE], "ELEMENT ATTACK RULES: a passive at rank 0 lends nothing")
	player.skills.ranks["v_affinity"] = 1
	player._refresh_stats()
	_check(player.attack_elements == [FIRE, ICE], "ELEMENT ATTACK RULES: ...and back at rank 1 it lends again")
	player.traits.levels["v_pact"] = 0
	player._refresh_stats()
	_check(player.attack_elements == [FIRE, ICE] and player.traits.attack_elements() == [], "ELEMENT ATTACK RULES: a trait at rank 0 lends nothing either")
	player.traits.levels["v_pact"] = 1
	player._refresh_stats()
	_check(player.attack_elements == [FIRE, ICE, DARK] and player.traits.attack_elements() == [DARK], "ELEMENT ATTACK RULES: a learned trait lends its element - Dark next to Fire and Ice")
	player.skills.forget("v_affinity")
	player.traits.levels.erase("v_pact")
	player._refresh_stats()
	_check(player.attack_elements == [FIRE], "ELEMENT ATTACK RULES: forgotten again - only the blade's Fire is left")

	# ---- 增益(技能的 / 药水的): 在身上的时候带着, 到点就没了
	var pact: SkillDef = SkillDB.skill("v_pact")
	player._apply_buff(pact, 1)
	_check(player.attack_elements == [FIRE, DARK] and player.buffs()["v_pact"].get("elements", []) == [DARK], "ELEMENT ATTACK RULES: a buff with an attack element lends it while it is on")
	player._tick_buffs(7.0)
	_check(player.attack_elements == [FIRE] and not player.buffs().has("v_pact"), "ELEMENT ATTACK RULES: ...and takes it away when it runs out")
	var inv := player.inventory
	inv.add(ItemDB.item("v_fire_draught"))
	var used := player.use_consumable(_ref_of(inv, "v_fire_draught"))
	_check(used and player.attack_elements == [FIRE] and player.buffs()["v_fire_draught"].get("elements", []) == [FIRE],
		"ELEMENT ATTACK RULES: a fire draught puts the same Fire on - it is one element, not two")
	player.inventory.unequip("weapon")
	player._refresh_stats()
	_check(player.attack_elements == [FIRE] and Hitbox.new(player, plain).elements() == [FIRE], "ELEMENT ATTACK RULES: with the blade off the potion alone keeps lending Fire")
	player._tick_buffs(11.0)
	_check(player.attack_elements == [] and not player.buffs().has("v_fire_draught"), "ELEMENT ATTACK RULES: ...until the draught runs out")

	# ---- 自带属性的技能和属性攻击并在一起: 按差值最高的那一种算
	_wear(player, "v_flame_edge")
	player._apply_buff(pact, 1)
	await _step(2)
	var slash := SkillDB.attack(SkillDB.skill("v_ember_cut"), 1)
	var slash_box := Hitbox.new(player, slash)
	player.element_power.clear()
	var slash_bare := _damage(player, dummy, slash)
	player.element_power["dark"] = 44.0
	_check(slash_box.elements() == [FIRE, DARK] and slash_box.best_element_on(dummy) == DARK and _damage(player, dummy, slash) == roundi(float(slash_bare) * 1.2),
		"ELEMENT ATTACK RULES: Ember Cut probe (Fire) from a player with a Dark attack element carries both and goes by the better difference - Dark +44 (x1.2), Fire +0")
	player.element_power["dark"] = 0.0
	player.element_power["fire"] = 11.0
	_check(slash_box.best_element_on(dummy) == FIRE and _damage(player, dummy, slash) == roundi(float(slash_bare) * 1.05), "ELEMENT ATTACK RULES: ...and by Fire when Fire is the better one (x1.05)")
	player._tick_buffs(7.0)
	player.element_power["fire"] = 0.0
	_check(slash_box.elements() == [FIRE] and _damage(player, dummy, slash) == slash_bare, "ELEMENT ATTACK RULES: the buff gone, the skill is back to its own Fire alone")

	# ---- 属性自带的附加效果: 带几种属性的每一种都掷(人物的 / 写了 element_effects 的怪的招), 暗的穿透按每一种属性掷
	var kept := _element_effects().duplicate(true)
	var forced := _set_effect_chance(FIRE, "burn", 100.0) and _set_effect_chance(ICE, "frost", 100.0)
	forced = forced and _set_effect_chance(ICE, "freeze", 0.0) and _set_effect_chance(LIGHT, "stun", 100.0)
	_element_effects()["dark"]["pierce"] = 0.0
	_element_effects()["fire"]["burn_crit"] = 0.0
	_check(forced, "ELEMENT ATTACK RULES: setup - every ailment the elements roll is in the config (their chances are set to 0 / 100 for this test)")
	var applied: Array = []
	var listen := func(t: Entity, kind: String, _s: Entity) -> void:
		applied.append([t, kind])
	battle.ailment_applied.connect(listen)
	# 这一段人物身上什么来源都没有: 只考判定段自己的几种属性
	player.inventory.unequip("weapon")
	player.skills.forget("v_affinity")
	player.traits.levels.erase("v_pact")
	player._buffs.clear()
	player._refresh_stats()
	_check(player.attack_elements == [], "ELEMENT ATTACK RULES: setup - the player carries no attack element for this part")
	player.global_position = _at(main, Vector2(300.0, lane))
	player.facing = 1
	var both := _aim(100.0, {"magic": true, "elements": [ICE, FIRE]})
	var twin := _dummy(main, 100.0)
	var landed := await _land_hit(main, player, twin, both)
	_check(landed != null and twin.has_ailment("burn") and twin.has_ailment("frost") and not twin.has_ailment("freeze") and applied == [[twin, "burn"], [twin, "frost"]],
		"ELEMENT ATTACK RULES: a hit with two elements rolls both elements' own effects - Burn and Frost, in order; the small Freeze chance is 0 here  [%s]" % str(applied))
	twin.queue_free()
	await _step(2)
	var only_fire := _dummy(main, 100.0)
	applied.clear()
	landed = await _land_hit(main, player, only_fire, _aim(100.0, {"magic": true, "elements": [FIRE]}))
	_check(landed != null and only_fire.has_ailment("burn") and not only_fire.has_ailment("frost") and applied == [[only_fire, "burn"]],
		"ELEMENT ATTACK RULES: a hit with one element still rolls only that one's")
	# 带着属性攻击的人物: 没写属性的普攻那一下也掷
	_wear(player, "v_flame_edge")
	await _step(2)
	only_fire.queue_free()
	await _step(2)
	var lit := _dummy(main, 100.0)
	applied.clear()
	landed = await _land_hit(main, player, lit, _aim(100.0, {}))
	_check(landed != null and lit.has_ailment("burn") and applied == [[lit, "burn"]],
		"ELEMENT ATTACK RULES: with a Fire attack element even a plain physical hit of the player's rolls Fire's own effect")
	player.inventory.unequip("weapon")
	await _step(2)
	# 暗的穿透: 几种属性里有一种带着, 照样掷
	_element_effects()["dark"]["pierce"] = 100.0
	lit.queue_free()
	await _step(2)
	player.crit_rate = 0.0
	player.magic_crit_rate = 0.0
	var warded := _dummy(main, 100.0)
	warded.gain_shield(CharacterDB.Shield.MAGIC, 5.0, 100.0)
	var dark_cut := _aim(100.0, {"magic": true, "elements": [FIRE, DARK]})
	var shielded_before: int = warded.damage_taken(Hitbox.new(player, dark_cut))
	applied.clear()
	landed = await _land_hit(main, player, warded, dark_cut)
	_check(landed != null and warded.hp == 5000 - shielded_before and warded.shield_against(true, false) == CharacterDB.Shield.MAGIC and applied == [[warded, "burn"]],
		"ELEMENT ATTACK RULES: a two-element hit with Dark in it rolls Dark's shield-piercing - the whole hit goes past the magic shield to HP, and Fire's Burn still lands")
	_element_effects()["dark"]["pierce"] = 0.0
	warded.queue_free()
	await _step(2)
	var held := _dummy(main, 100.0)
	held.gain_shield(CharacterDB.Shield.MAGIC, 5.0, 100.0)
	landed = await _land_hit(main, player, held, dark_cut)
	_check(landed != null and held.hp == 5000, "ELEMENT ATTACK RULES: ...and with no piercing rolled the magic shield takes it all")
	# 穿透是按几率掷的(不是带了暗的就一定穿): 1% 的几率连打 20 下, 不会下下都穿过去(全穿的概率是一亿的四十次方分之一, 不靠种子)
	_element_effects()["dark"]["pierce"] = 1.0
	held.gain_shield(CharacterDB.Shield.MAGIC, 30.0, 100000.0)   # 盾值给足: 20 下都在盾里扣不完
	var through := 0
	for i in 20:
		var before: int = held.hp
		await _land_hit(main, player, held, dark_cut)
		await _step(10)   # 等上一个判定没了再打下一下
		if held.hp < before:
			through += 1
	_check(through < 20, ("ELEMENT ATTACK RULES: Dark's shield-piercing is a roll each hit - at a 1%% chance twenty hits are not all through (%d were)" % through))
	_element_effects()["dark"]["pierce"] = 0.0
	# 怪物的招: 写了 element_effects 的才掷, 几种都掷; 没写的什么都不掷
	player.max_hp = 5000
	player.hp = 5000
	player.ailment_resist = 0.0
	var bully := _spawn_monster(main, "slime", Vector2(200.0, lane))
	bully.facing = 1
	await _step(2)
	applied.clear()
	var hot := _aim(100.0, {"magic": true, "elements": [ICE, FIRE], "element_effects": true})
	landed = await _land_hit(main, bully, player, hot)
	_check(landed != null and player.has_ailment("burn") and player.has_ailment("frost") and applied == [[player, "burn"], [player, "frost"]],
		"ELEMENT ATTACK RULES: a monster's move with two elements and element_effects rolls both on the player  [%s]" % str(applied))
	player.cure_ailments("all")
	applied.clear()
	landed = await _land_hit(main, bully, player, _aim(100.0, {"magic": true, "elements": [ICE, FIRE]}))
	_check(landed != null and applied.is_empty() and not player.has_ailment("burn") and not player.has_ailment("frost"),
		"ELEMENT ATTACK RULES: the same move without the flag rolls nothing - as before")
	battle.ailment_applied.disconnect(listen)
	held.queue_free()
	bully.queue_free()
	await _step(2)
	_restore_element_effects(kept)
	await _drop(main)

	# ---- 纹章: 多属性的技能每种得一枚; 属性攻击带来的不得(那是人物的不是技能的)
	_use_skills(_element_attack_skills())
	var wpair := await _spawn_witch()
	var witch: Player = wpair[1]
	witch._skill_goes_off(SkillDB.skill("v_duo"), 1, {})
	var kinds: Array = []
	for s: Dictionary in witch.sigils():
		kinds.append(int(s["element"]))
	_check(kinds == [0, 1], "ELEMENT ATTACK RULES: a spell with two elements gives a sigil of each - Fire, then Ice  [%s]" % str(kinds))
	witch._skill_goes_off(SkillDB.skill("heavy_strike"), 1, {})
	_check(witch.sigil_count() == 2, "ELEMENT ATTACK RULES: a spell without an element gives none, as before")
	witch.inventory.add(ItemDB.item("v_flame_edge"))
	witch.inventory.equip_from(_ref_of(witch.inventory, "v_flame_edge"))
	await _step(2)
	witch._skill_goes_off(SkillDB.skill("heavy_strike"), 1, {})
	_check(witch.attack_elements == [FIRE] and witch.sigil_count() == 2,
		"ELEMENT ATTACK RULES: an attack element lent to the player does not make an element-less spell give a sigil - the sigil is the spell's own")
	await _drop(wpair[0])
	SkillDB._reset()
	SkillDB.ensure_loaded()
	ItemDB._reset()
	ItemDB.ensure_loaded()
	TraitDB._reset()
	TraitDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and ItemDB.errors.is_empty() and TraitDB.errors.is_empty(), "ELEMENT ATTACK RULES: the real skill / item / trait tables are back after the probe ones")

## 属性攻击 / 多属性的界面(任务 82): 技能提示框里带几种属性的技能的属性行 / 自带效果那几行 / 纹章那一行, 增益 / 被动技能的属性攻击那一行; 装备提示框里的属性攻击一行
## (只带它的也显示这一块); 药水的 Use 那一句; 特性窗口那一行; 中文
func _test_element_attack_ui() -> void:
	var FIRE: int = AttackDef.Element.FIRE
	var ICE: int = AttackDef.Element.ICE
	_use_skills(_element_attack_skills())
	_use_attack_gear()
	_use_traits(_element_attack_traits())
	_check(SkillDB.errors.is_empty() and ItemDB.errors.is_empty() and TraitDB.errors.is_empty(), "ELEMENT ATTACK UI: setup - the probe tables read clean")
	var pair := await _spawn_witch()
	var main: Node2D = pair[0]
	var player: Player = pair[1]
	var inv := player.inventory
	var book := player.skills
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var traits_ui: CanvasLayer = main.get_node("TraitUI")
	_pacify(main)
	await _mouse_move(OUTSIDE)
	player.max_hp = 5000
	player.hp = 5000
	var pairs := func(box: Control) -> Dictionary:
		var rows := {}
		var labels: Array = box.get_children()
		for i in range(0, labels.size() - 1, 2):
			rows[labels[i].text] = labels[i + 1].text
		return rows
	var at := func(ref: Inventory.Ref) -> Vector2:
		return items.slot_view(ref).get_global_rect().get_center()

	# ---- 技能提示框: 两种属性的攻击技能——属性行写着两种(普通的字色), 每一种的自带效果都列出来, 纹章那一行每种一枚
	book.add_sp(100)
	book.learn("v_duo", player.level)
	book.learn("v_pact", player.level)
	book.learn("v_affinity", player.level)
	player._refresh_stats()
	await _step(2)
	await _press("toggle_skills")
	await _step(2)
	skills_ui.reveal("v_duo")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("v_duo").get_global_rect().get_center())
	await _step(2)
	var rows := _tooltip_rows(skills_ui)
	_check(rows.get("Element", "") == "Fire  ·  Ice" and _tooltip_color(skills_ui, "Element") == UiKit.TEXT,
		"ELEMENT ATTACK UI: a two-element skill's tooltip names both elements in ordinary text - no one element's colour  [%s]" % str(rows.get("Element", "")))
	_check(rows.get("Burn", "") == "20%  ·  3 s  ·  6% / s" and rows.get("Critical vs. burning", "") == "+10%" and rows.get("Frost", "") == "30%  ·  4 s" and rows.get("Freeze", "") == "5%  ·  1.5 s"
		and rows.get("Sigil", "") == "Fire  ·  Ice" and _tooltip_color(skills_ui, "Sigil") == UiKit.TEXT,
		"ELEMENT ATTACK UI: ...and lists every element's own effects - Fire's Burn and its bonus against burning, Ice's Frost and Freeze - and a sigil of each  %s" % str(rows))
	skills_ui.reveal("v_ember_cut")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("v_ember_cut").get_global_rect().get_center())
	await _step(2)
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Element", "") == "Fire" and _tooltip_color(skills_ui, "Element") == ItemDB.ELEMENT_COLORS[0] and str(rows.get("Burn", "")).begins_with("50%")
		and rows.has("Critical vs. burning") and not rows.has("Frost") and rows.get("Sigil", "") == "Fire",
		"ELEMENT ATTACK UI: a one-element skill looks as before - its element in that element's colour, only its own Burn line (the element's second one is left out), one sigil")
	skills_ui.reveal("v_pact")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("v_pact").get_global_rect().get_center())
	await _step(2)
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Attack Element", "") == "Dark" and rows.get("Duration", "") == "6 s" and _tooltip_color(skills_ui, "Attack Element") == UiKit.GOOD and not rows.has("Element"),
		"ELEMENT ATTACK UI: the buff's tooltip lists its attack element and its duration  %s" % str(rows))
	skills_ui.reveal("v_affinity")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("v_affinity").get_global_rect().get_center())
	await _step(2)
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Attack Element", "") == "Fire  ·  Ice", "ELEMENT ATTACK UI: the passive's tooltip lists both of its elements  %s" % str(rows.get("Attack Element", "")))
	await _press("toggle_skills")
	await _mouse_move(OUTSIDE)
	await _step(2)

	# ---- 装备的提示框: 属性那一块里多一行; 只带属性攻击的也显示这一块
	_wear(player, "v_flame_edge")
	inv.add(ItemDB.item("v_sun_moon"))
	inv.add(ItemDB.item("v_fire_draught"))
	await _step(2)
	await _press("toggle_inventory")
	await _step(2)
	await _mouse_move(at.call(Inventory.Ref.equip("weapon")))
	await _step(2)
	var gear_rows: Dictionary = pairs.call(items._tt_stats)
	_check(items._tt_stats.visible and gear_rows == {"Physical Attack": "+10", "Attack Element": "Fire"}, "ELEMENT ATTACK UI: the worn blade's tooltip has the attack element's row under its stats  %s" % str(gear_rows))
	await _mouse_move(at.call(_ref_of(inv, "v_sun_moon")))
	await _step(2)
	gear_rows = pairs.call(items._tt_stats)
	_check(items._tt_stats.visible and gear_rows == {"Attack Element": "Light  ·  Dark"}, "ELEMENT ATTACK UI: a blade that carries nothing but two elements shows that line alone  %s" % str(gear_rows))
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())   # 消耗品那一页: 格子只在自己这一页显示着的时候才有
	await _step(2)
	await _mouse_move(at.call(_ref_of(inv, "v_fire_draught")))
	await _step(2)
	_check(items._tt_effect.visible and items._tt_effect.text == "Use: Fire Attack for 10 s", "ELEMENT ATTACK UI: the potion's Use line says what it lends and for how long  [%s]" % items._tt_effect.text)
	await _press("toggle_inventory")
	await _mouse_move(OUTSIDE)
	await _step(2)

	# ---- 特性窗口: 那一行后面接一句
	player.traits.levels["v_affinity"] = 1
	player.traits.changed.emit()
	player._refresh_stats()
	traits_ui.toggle_window()
	await _step(2)
	var row := -1
	for i in traits_ui.row_count():
		if traits_ui.row_id(i) == "v_affinity":
			row = i
	var row_text: String = traits_ui.row_effect_text(row) if row >= 0 else "(no row)"
	_check(traits_ui.is_open() and row >= 0 and row_text == "Fire Strengthening +10  ·  Fire Attack" and player.attack_elements == [FIRE, ICE],
		"ELEMENT ATTACK UI: the trait window's line for the trait appends its attack element after the stat bonus; the player now carries Fire and Ice  [%s]" % row_text)
	traits_ui.toggle_window()
	await _step(2)

	# ---- 中文
	await _press("toggle_skills")
	await _step(2)
	skills_ui.reveal("v_duo")
	await _step(2)
	await _press("switch_language")
	await _step(3)
	# 换了语言技能窗口重画一遍, 停在格子上的提示框不一定自己回来: 把鼠标挪开再停回去
	await _mouse_move(OUTSIDE)
	await _mouse_move(skills_ui.tree_slot("v_duo").get_global_rect().get_center())
	await _step(4)
	rows = _tooltip_rows(skills_ui)
	var zh_duo := str(rows)
	await _mouse_move(OUTSIDE)
	skills_ui.reveal("v_pact")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("v_pact").get_global_rect().get_center())
	await _step(2)
	var zh_pact: String = "%s|%s" % [str(_tooltip_rows(skills_ui).get("属性攻击", "")), str(_tooltip_rows(skills_ui).get("持续时间", ""))]
	await _press("toggle_skills")
	await _mouse_move(OUTSIDE)
	await _step(2)
	await _press("toggle_inventory")
	await _step(2)
	await _mouse_click(items._tab_buttons[0].get_global_rect().get_center())   # 装备那一页
	await _step(2)
	await _mouse_move(at.call(Inventory.Ref.equip("weapon")))
	await _step(2)
	var zh_blade: String = str(pairs.call(items._tt_stats))
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())   # 消耗品那一页
	await _step(2)
	await _mouse_move(at.call(_ref_of(inv, "v_fire_draught")))
	await _step(2)
	var zh_potion: String = items._tt_effect.text
	_check(I18n.current() == "zh_CN" and rows.get("属性", "") == "火  ·  冰" and rows.get("纹章", "") == "火  ·  冰" and rows.get("灼烧", "") == "20%  ·  3 秒  ·  6% / 秒" and zh_pact == "暗|6 秒"
		and zh_blade == '{ "物理攻击力": "+10", "属性攻击": "火" }' and zh_potion == "使用: 火属性攻击, 持续 10 秒",
		"ELEMENT ATTACK UI: after F2 the element rows, the attack element rows and the potion's line are in Chinese  [%s / %s / %s / %s]" % [zh_duo, zh_pact, zh_blade, zh_potion])
	await _press("switch_language")
	await _step(3)
	rows = _tooltip_rows(skills_ui)
	_check(I18n.current() == "en" and items._tt_effect.text == "Use: Fire Attack for 10 s", "ELEMENT ATTACK UI: ...and back in English  [%s]" % items._tt_effect.text)
	await _press("toggle_inventory")
	await _mouse_move(OUTSIDE)
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	ItemDB._reset()
	ItemDB.ensure_loaded()
	TraitDB._reset()
	TraitDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and ItemDB.errors.is_empty() and TraitDB.errors.is_empty(), "ELEMENT ATTACK UI: the real skill / item / trait tables are back after the probe ones")

	# ---- 截图脚本要能编译(同任务 80 / 81)
	var capture_broken: String = _capture_compiles()
	_check(capture_broken == "", "CAPTURE SCRIPT: tests/capture.gd, capture_base.gd and every file under tests/shots/ compile - the screenshot suite needs them (a merge that breaks one is caught here, not at the next capture)")

# ---------------------------------------------------------------- 异常状态的更多种类和叠加层数(任务 83): 探针
## 任务 83 用的异常状态(探针, 加在真的表后面, 只在内存里; 测完 AilmentDB._reset() 再 ensure_loaded() 读回真的)。数值都是探针:
##   k_stk    持续伤害(魔法), 最多叠 3 层          k_pile   持续伤害(魔法), 不限层数(stack 0)
##   k_melt   持续伤害(魔法), 写了 thaw 10、最多叠 2 层(解冻按层结算用)
##   k_hush   睡眠, 不回血                         k_snooze 睡眠, 每秒回 2.5%
##   k_dust   石化, 不带属性                       k_veil   失明, 不带属性
##   k_hex    诅咒, 只减力量 3                     k_crack  破甲, 减防 50
func _use_ailment_kinds() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AilmentDB.PATH))
	data["ailments"].append_array([
		{"id": "k_stk", "name": "Kindle", "type": "dot", "magic": true, "stack": 3},
		{"id": "k_pile", "name": "Pile", "type": "dot", "magic": true, "stack": 0},
		{"id": "k_melt", "name": "Melt", "type": "dot", "magic": true, "stack": 2, "thaw": 10},
		{"id": "k_hush", "name": "Hush", "type": "sleep"},
		{"id": "k_snooze", "name": "Snooze", "type": "sleep", "regen": 2.5},
		{"id": "k_dust", "name": "Dust", "type": "petrify"},
		{"id": "k_veil", "name": "Veil", "type": "blind"},
		{"id": "k_hex", "name": "Hex", "type": "curse", "stats": {"str": -3}},
		{"id": "k_crack", "name": "Crack", "type": "armor_break", "defense": 50},
	])
	AilmentDB._reset()
	AilmentDB._parse(data)
	AilmentDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件

## 任务 83 的提示框用的探针技能(加在真的技能表后面): 催眠曲(睡眠 / 失明 / 石化三段)、诅咒箭(诅咒 + 破甲 + 霜冻三段)
func _ailment_kinds_skills() -> Dictionary:
	var sd: Dictionary = preload("res://tests/skill_fixture.gd").with_probe_space()
	var list: Array = []
	for s: Dictionary in sd["skills"]:
		list.append(s)
	list.append({"id": "k_lullaby", "name": "Lullaby", "type": "attack", "icon": "res://assets/icons/skills/flame_slash.png", "pos": [3, 6], "cast": {"anim": "attack", "duration": 1.0},
		"desc": "A probe: sleep, blind and petrify.", "hits": [
			{"from": 0.1, "to": 0.2, "box": [0, 0, 197, 241], "damage": 20, "ailment": {"kind": "sleep", "chance": 50, "time": 2}},
			{"from": 0.3, "to": 0.4, "box": [0, 0, 197, 241], "damage": 10, "ailment": {"kind": "blind", "chance": 60, "time": 4}},
			{"from": 0.5, "to": 0.6, "box": [0, 0, 197, 241], "damage": 10, "ailment": {"kind": "petrify", "chance": 30, "time": 1.5}}]})
	list.append({"id": "k_hex_bolt", "name": "Hex Bolt", "type": "attack", "icon": "res://assets/icons/skills/basic_mastery.png", "pos": [4, 6], "cast": {"anim": "attack", "duration": 1.0},
		"desc": "A probe: a curse, an armor break and a chill.", "hits": [
			{"from": 0.1, "to": 0.2, "box": [0, 0, 197, 241], "damage": 80, "ailment": {"kind": "curse", "chance": 30, "time": 5}},
			{"from": 0.3, "to": 0.4, "box": [0, 0, 197, 241], "damage": 40, "ailment": {"kind": "armor_break", "chance": 40, "time": 3}},
			{"from": 0.5, "to": 0.6, "box": [0, 0, 197, 241], "damage": 40, "ailment": {"kind": "frost", "time": 3}}]})
	sd["skills"] = list
	return sd

## 异常状态的更多种类和叠加层数(任务 83)的配置: 种类表里六个新的 type 和 stack / thaw / regen / defense 的读法与校验、stats 放宽到石化 / 失明;
## 真的表里新的六种只是行(没有技能 / 怪物的招用它们, 没有哪种叠层); 提示框里异常状态那一行带着它改什么
func _test_ailment_kinds_config() -> void:
	AilmentDB.ensure_loaded()
	SkillDB.ensure_loaded()
	MonsterDB.ensure_loaded()

	# ---- 真的表: 14 种, 任务 83 的六种接在后面(数值是测试数据)
	var sleep: AilmentDef = AilmentDB.ailment("sleep")
	var petrify: AilmentDef = AilmentDB.ailment("petrify")
	var confuse: AilmentDef = AilmentDB.ailment("confuse")
	var blind: AilmentDef = AilmentDB.ailment("blind")
	var curse: AilmentDef = AilmentDB.ailment("curse")
	var crack: AilmentDef = AilmentDB.ailment("armor_break")
	var burn: AilmentDef = AilmentDB.ailment("burn")
	_check(AilmentDB.errors.is_empty() and sleep.type == AilmentDef.Type.SLEEP and petrify.type == AilmentDef.Type.PETRIFY and confuse.type == AilmentDef.Type.CONFUSE
		and blind.type == AilmentDef.Type.BLIND and curse.type == AilmentDef.Type.CURSE and crack.type == AilmentDef.Type.ARMOR_BREAK and AilmentDef.Type.size() == 11
		and AilmentDB.ids().size() == 14,
		"AILMENT KINDS CONFIG: the real table carries the six new kinds - sleep, petrify, confuse, blind, curse, armor break - one type each (11 types in all)  %s" % str(AilmentDB.errors))
	_check(sleep.controls() and sleep.stops() and sleep.halts() and not sleep.holds_still() and is_equal_approx(sleep.regen, 1.0) and sleep.defense == 0.0 and sleep.thaw < 0.0
		and sleep.stack == 1 and not sleep.stacks() and sleep.stack_cap() == 1 and sleep.stats.is_empty() and not sleep.alters_stats() and sleep.warded_blocks()
		and sleep.display_name == "Sleep" and AilmentDB.controls("sleep"),
		"AILMENT KINDS CONFIG: Sleep is a control that stops its target and halts what it was doing (its animation keeps going); the real row writes 1% HP a second of regeneration and nothing else")
	_check(petrify.controls() and petrify.stops() and petrify.halts() and petrify.holds_still() and petrify.stats == {"dmg_reduce": 10.0} and petrify.alters_stats()
		and not petrify.degrades() and not petrify.stacks() and petrify.regen == 0.0 and petrify.thaw < 0.0,
		"AILMENT KINDS CONFIG: Petrify is a control that holds the animation still; its stats are optional and the real row has them (damage taken -10%)")
	_check(confuse.controls() and not confuse.stops() and not confuse.halts() and not confuse.holds_still() and confuse.warded_blocks() and confuse.stats.is_empty()
		and not confuse.alters_stats() and confuse.regen == 0.0 and confuse.defense == 0.0,
		"AILMENT KINDS CONFIG: Confuse counts as a control (super armor and airborne targets shake it off, one control at a time, a magic shield wards it off) but stops nothing and halts no attack")
	_check(blind.type == AilmentDef.Type.BLIND and not blind.controls() and not blind.stops() and blind.degrades() and blind.warded_blocks()
		and blind.stats == {"hit": -50.0} and blind.alters_stats() and not blind.holds_still(),
		"AILMENT KINDS CONFIG: Blind is no control but a degrading ailment like Frost - warded off by a magic shield, taken under super armor; its stats are optional and the real row has them (hit rate -50)")
	_check(curse.degrades() and curse.warded_blocks() and not curse.controls() and not curse.stops() and curse.stats.size() == 6 and curse.alters_stats()
		and curse.stats == {"str": -10.0, "int": -10.0, "vit": -10.0, "spi": -10.0, "atk": -5.0, "matk": -5.0},
		"AILMENT KINDS CONFIG: Curse is a degrading ailment that must carry its stats - the real row lowers the four attributes and both attacks; no control")
	_check(crack.type == AilmentDef.Type.ARMOR_BREAK and is_equal_approx(crack.defense, 70.0) and crack.degrades() and crack.warded_blocks() and not crack.controls()
		and not crack.alters_stats() and crack.stats.is_empty(),
		"AILMENT KINDS CONFIG: Armor Break carries its defense cut (70% on the real row) - a degrading ailment with no stats of its own, no control")
	_check(is_equal_approx(burn.thaw, 5.0) and burn.stack == 1 and not burn.stacks() and AilmentDB.ailment("bleed").thaw < 0.0 and AilmentDB.ailment("poison").thaw < 0.0
		and AilmentDB.ailment("shock").thaw < 0.0 and AilmentDB.ailment("frost").thaw < 0.0,
		"AILMENT KINDS CONFIG: Burn is written with thaw 5 (the Burn x Freeze rule of DNF's 110 version); no damage-over-time ailment of the real table stacks (stack 1 = one copy, the old rule), the others have no thaw")
	_check(AilmentDB.ailment("stun").stack_cap() == 1 and AilmentDB.ailment("frost").stack_cap() == 1 and AilmentDB.controls("petrify") and AilmentDB.controls("confuse")
		and not AilmentDB.controls("blind") and not AilmentDB.controls("curse") and not AilmentDB.controls("armor_break"),
		"AILMENT KINDS CONFIG: a kind that is not damage over time never stacks; AilmentDB.controls knows the three new controls and not the three degrading ones")
	_check(sleep.warded_blocks() and petrify.warded_blocks() and blind.warded_blocks() and curse.warded_blocks() and crack.warded_blocks()
		and not burn.warded_blocks() and not AilmentDB.ailment("poison").warded_blocks(),
		"AILMENT KINDS CONFIG: every one of the six new kinds is warded off by the shield that blocks the hit it rode on; damage over time never is")

	# ---- 写法: 探针表(真的表 + 九种探针)
	_use_ailment_kinds()
	var probe_ok := AilmentDB.errors.is_empty()
	var stk: AilmentDef = AilmentDB.ailment("k_stk")
	var pile: AilmentDef = AilmentDB.ailment("k_pile")
	var melt: AilmentDef = AilmentDB.ailment("k_melt")
	_check(probe_ok and AilmentDB.ids().size() == 23 and stk.stack == 3 and stk.stacks() and stk.stack_cap() == 3 and stk.thaw < 0.0
		and pile.stack == 0 and pile.stacks() and pile.stack_cap() == 0 and melt.stack == 2 and is_equal_approx(melt.thaw, 10.0) and melt.stacks()
		and AilmentDB.ailment("k_dot") == null and AilmentDB.ailment("poison").stack == 1 and not AilmentDB.ailment("poison").stacks()
		and is_equal_approx(AilmentDB.ailment("k_snooze").regen, 2.5) and AilmentDB.ailment("k_snooze").stack_cap() == 1 and AilmentDB.ailment("k_hush").regen == 0.0
		and AilmentDB.ailment("k_dust").stats.is_empty() and not AilmentDB.ailment("k_dust").alters_stats() and AilmentDB.ailment("k_dust").holds_still()
		and AilmentDB.ailment("k_veil").stats.is_empty() and not AilmentDB.ailment("k_veil").alters_stats() and AilmentDB.ailment("k_veil").degrades()
		and is_equal_approx(AilmentDB.ailment("k_crack").defense, 50.0) and AilmentDB.ailment("k_hex").stats == {"str": -3.0} and AilmentDB.ailment("k_hex").degrades(),
		"AILMENT KINDS CONFIG: stack 3 / 0 (no cap) / 2 with thaw 10, a sleep's regeneration, petrify and blind without stats, armor break's defense and a curse's stats are read as written  %s" % str(AilmentDB.errors))

	# ---- 写坏的: 每一处各报一条, 坏值换成能用的
	AilmentDB._reset()
	AilmentDB._parse({"ailments": [
		{"id": "b_half", "name": "B1", "type": "dot", "stack": 2.5},
		{"id": "b_neg", "name": "B2", "type": "dot", "stack": -1},
		{"id": "b_word", "name": "B3", "type": "dot", "stack": "many"},
		{"id": "b_onstun", "name": "B4", "type": "stun", "stack": 2},
		{"id": "b_thawneg", "name": "B5", "type": "dot", "thaw": -5},
		{"id": "b_thawword", "name": "B6", "type": "dot", "thaw": "soon"},
		{"id": "b_thawonstun", "name": "B7", "type": "stun", "thaw": 5},
		{"id": "b_regen", "name": "B8", "type": "dot", "regen": 1},
		{"id": "b_regenneg", "name": "B9", "type": "sleep", "regen": -1},
		{"id": "b_def", "name": "B10", "type": "stun", "defense": 10},
		{"id": "b_defbig", "name": "B11", "type": "armor_break", "defense": 150},
		{"id": "b_defword", "name": "B12", "type": "armor_break", "defense": "lots"},
		{"id": "b_defnone", "name": "B13", "type": "armor_break"},
		{"id": "b_nocurse", "name": "B14", "type": "curse"},
		{"id": "b_stats", "name": "B15", "type": "confuse", "stats": {"atk": -5}},
		{"id": "b_nostone", "name": "B16", "type": "petrify", "stats": {}},
		{"id": "b_noveil", "name": "B17", "type": "blind", "stats": []},
	]})
	AilmentDB._loaded = true
	var bad := AilmentDB.errors
	_check(bad.size() == 17 and _reports(bad, "异常状态 'b_half' 的 stack 要是一个整数(最多叠几层): '2.5'") and _reports(bad, "异常状态 'b_neg' 的 stack 要是一个 >= 0 的数: '-1'")
		and _reports(bad, "异常状态 'b_word' 的 stack 要是一个 >= 0 的数: 'many'") and _reports(bad, "异常状态 'b_onstun': 只有持续伤害(type dot)的异常才写 stack(最多叠几层): '2'")
		and _reports(bad, "异常状态 'b_thawneg' 的 thaw 要是一个 >= 0 的数: '-5'") and _reports(bad, "异常状态 'b_thawword' 的 thaw 要是一个 >= 0 的数: 'soon'")
		and _reports(bad, "异常状态 'b_thawonstun': 只有持续伤害(type dot)的异常才写 thaw(和冰冻的联动): '5'")
		and _reports(bad, "异常状态 'b_regen': 只有睡眠(type sleep)的异常才写 regen(挂着的时候回血): '1'")
		and _reports(bad, "异常状态 'b_regenneg' 的 regen 要是一个 >= 0 的数: '-1'")
		and _reports(bad, "异常状态 'b_def': 只有破甲(type armor_break)的异常才写 defense(防御力降低百分之几): '10'")
		and _reports(bad, "异常状态 'b_defbig' 的 defense 不能超过 100(防御力按百分比降低): '150'")
		and _reports(bad, "异常状态 'b_defword' 的 defense 要是一个 >= 0 的数: 'lots'")
		and _reports(bad, "异常状态 'b_defnone': 破甲(type armor_break)的异常要写 defense(防御力降低百分之几, 0 ~ 100)")
		and _reports(bad, "异常状态 'b_nocurse': 诅咒(type curse)的异常要写 stats") and _reports(bad, "异常状态 'b_stats': 只有减速类(type slow) / 诅咒(type curse) / 失明(type blind) / 石化(type petrify)的异常才写 stats")
		and _reports(bad, "异常状态 'b_nostone': 石化(type petrify)的异常要写 stats(挂着的时候减哪些属性, 键见 ItemDB.STAT_INFO): '{  }'")
		and _reports(bad, "异常状态 'b_noveil': 失明(type blind)的异常要写 stats(挂着的时候减哪些属性, 键见 ItemDB.STAT_INFO): '[]'"),
		"AILMENT KINDS VALIDATION: a stack that is not a whole number / negative / not a number, stack or thaw on a kind that is not damage over time, a negative thaw or one that is no number, regeneration on another kind or a negative one, defense on another kind / over 100 / not a number / missing on armor break, a curse without stats, stats on a control, an empty stats object or a non-object on petrify / blind: each reported once, each kind named in its own words  [%d] %s" % [bad.size(), str(bad)])
	_check(AilmentDB.ids().size() == 17 and AilmentDB.ailment("b_half").stack == 1 and AilmentDB.ailment("b_neg").stack == 1 and AilmentDB.ailment("b_word").stack == 1
		and AilmentDB.ailment("b_onstun").stack == 1 and AilmentDB.ailment("b_thawneg").thaw < 0.0 and AilmentDB.ailment("b_thawonstun").thaw < 0.0
		and AilmentDB.ailment("b_regen").regen == 0.0 and AilmentDB.ailment("b_regenneg").regen == 0.0 and AilmentDB.ailment("b_def").defense == 0.0
		and AilmentDB.ailment("b_defbig").defense == 0.0 and AilmentDB.ailment("b_defword").defense == 0.0 and AilmentDB.ailment("b_defnone").defense == 0.0
		and AilmentDB.ailment("b_nocurse").stats.is_empty() and AilmentDB.ailment("b_stats").stats.is_empty() and AilmentDB.ailment("b_half").type == AilmentDef.Type.DOT,
		"AILMENT KINDS VALIDATION: ...and the broken values are replaced by usable ones - stack 1, no thaw, no regeneration, no defense cut, no stats - the kinds themselves stay")
	AilmentDB._reset()
	AilmentDB.ensure_loaded()
	_check(AilmentDB.errors.is_empty() and AilmentDB.ids().size() == 14, "AILMENT KINDS VALIDATION: the real table loads again after the broken ones")

	# ---- 只做机制: 真的技能表 / 怪物表 / 人物表里没有哪一招用新的六种; 真的异常表里只有灼烧写了 thaw, 没有谁写 stack
	var new_kinds: Array[String] = ["sleep", "petrify", "confuse", "blind", "curse", "armor_break"]
	var text := FileAccess.get_file_as_string(SkillDB.PATH) + FileAccess.get_file_as_string(MonsterDB.PATH) + FileAccess.get_file_as_string(CharacterDB.PATH)
	var used := 0
	for kind in new_kinds:
		used += text.count("\"kind\": \"%s\"" % kind) + text.count("\"kind\":\"%s\"" % kind)
	var raw := FileAccess.get_file_as_string(AilmentDB.PATH)
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty() and CharacterDB.errors.is_empty() and used == 0 and raw.count("\"thaw\"") == 1 and not raw.contains("\"stack\"")
		and raw.contains("\"thaw\": 5") and AilmentDB.ailment("frost").type == AilmentDef.Type.SLOW and AilmentDB.ailment("frost").stats.size() == 2,
		"AILMENT KINDS CONFIG: nothing in the real skill / monster / character tables uses one of the new kinds yet (which move carries them is content); Burn's thaw 5 is the only thaw written and nothing stacks - Frost is still the Frost of task 66")

	# ---- 提示框: 异常状态那一行带着这一种挂着的时候改什么(破甲的防御降低、带属性的几种照减益的写法)
	_use_skills(_ailment_kinds_skills())
	_check(SkillDB.errors.is_empty(), "AILMENT KINDS CONFIG: the probe skill table reads clean  %s" % str(SkillDB.errors))
	var lull := _rows_of(SkillDB.value_lines(SkillDB.skill("k_lullaby"), 1))
	var bolt := _rows_of(SkillDB.value_lines(SkillDB.skill("k_hex_bolt"), 1))
	var blades := _rows_of(SkillDB.value_lines(SkillDB.skill("ice_blades"), 1))
	_check(lull.get("Sleep", "") == "50%  ·  2 s" and lull.get("Blind", "") == "60%  ·  4 s  ·  Hit Rate -50%" and lull.get("Petrify", "") == "30%  ·  1.5 s  ·  Damage Reduction +10%",
		"AILMENT KINDS CONFIG: tooltip lines - a Sleep line as before (chance and time), Blind and Petrify add what they do while they last  [%s]" % str(lull))
	_check(bolt.get("Curse", "") == "30%  ·  5 s  ·  Physical Attack -5  ·  Magic Attack -5  ·  Strength -10  ·  Intelligence -10  ·  Vitality -10  ·  Spirit -10"
		and bolt.get("Armor Break", "") == "40%  ·  3 s  ·  Defense -70%",
		"AILMENT KINDS CONFIG: ...a Curse lists every stat it lowers in the order of the stat table, Armor Break its defense cut  [%s]" % str(bolt))
	_check(bolt.get("Frost", "") == "3 s  ·  Move Speed -30%  ·  Attack Speed -30%",
		"AILMENT KINDS CONFIG: ...a Frost written on a segment shows the two slows it has carried since task 66 (its 100%% chance is left out as before)  [%s]" % str(bolt.get("Frost", "")))
	_check(blades.size() == 3 and not blades.has("Frost") and not blades.has("Sleep") and not blades.has("Curse"),
		"AILMENT KINDS CONFIG: the real Ice Blades lists no Frost line - its chill is the Ice element's own effect, listed elsewhere - and nothing of the new kinds  [%s]" % str(blades.keys()))
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.ids().has("flame_slash") and not SkillDB.ids().has("k_lullaby"), "AILMENT KINDS CONFIG: the real skill table is back after the probe one")

## 异常状态的更多种类和叠加层数(任务 83)的规则: 叠层(每一层自己的钟 / 一跳多少, 满了顶掉剩的时间最短的; 不叠的照旧)、和冰冻的联动(两个方向、按层一次性结算、
## 走持续伤害那条路——不算打中 / 魔法护盾挡着的不掉血 / 打死了算人物的)、睡眠(动不了 / 作废手里的招 / 挨了一下就醒——打中和 Miss 都醒, 持续伤害的一跳和陷阱不醒 /
## 怪回血人物不回)、石化(动画停住、带着的减伤)、混乱(人物方向颠倒、冲刺反着冲、不作废手里的招; 怪物站着不出招)、失明(命中率减半)、诅咒(四维和攻击)、
## 破甲(打中 / 持续伤害 / 陷阱三处减防); 新的六种上不上得了的老规矩(霸体 / 浮空 / 被护盾挡着的那一下 / 免疫 / 同时只挂一种控制 / 按等级差放大)
func _test_ailment_kinds_rules() -> void:
	_use_ailment_kinds()
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	_pacify(main)
	await _mouse_move(OUTSIDE)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var dummy := _dummy(main, 300.0)
	await _step(2)
	var ticks: Array = []
	var applied: Array = []
	battle.ailment_ticked.connect(func(target: Entity, kind: String, source: Entity, dmg: int) -> void: ticks.append([target, kind, source, dmg, target.is_dead()]))
	battle.ailment_applied.connect(func(target: Entity, kind: String, source: Entity) -> void: applied.append([target, kind, source]))
	var near := func(a: float, b: float) -> bool:
		return absf(a - b) < 0.05
	var lefts := func(kind: String) -> Array:
		var out: Array = []
		for a: Dictionary in (dummy.ailments.get(kind, {}) as Dictionary).get("layers", []):
			out.append(snappedf(float(a["left"]), 0.01))
		return out
	var wipe := func() -> void:
		dummy.ailments.clear()
		dummy._on_ailments_changed()
		ticks.clear()
	var burn := {"kind": "burn", "chance": 100.0, "time": 3.0, "damage": 20.0}   # 魔法攻击力 100 → 每秒 20、一跳 10, 3 秒 6 跳
	var frost := {"kind": "freeze", "chance": 100.0, "time": 2.0}
	var poison := {"kind": "poison", "chance": 100.0, "time": 3.0, "damage": 20.0}

	# ---- 叠层(探针 k_stk: 最多 3 层): 每上一次多一层, 各走各的钟、各跳各的
	var kindle := {"kind": "k_stk", "chance": 100.0, "time": 3.0, "damage": 20.0}
	_check(dummy.apply_ailment(kindle, player) and (dummy.ailments["k_stk"]["layers"] as Array).size() == 1 and int(_layer(dummy, "k_stk")["per_tick"]) == 10
		and int(dummy.statuses()[0].get("stack", 0)) == 1,
		"AILMENT STACKS: the first copy of a stacking ailment is its first layer - 10 a tick")
	await _step(60)
	dummy.apply_ailment(kindle, player)
	await _step(30)
	dummy.apply_ailment(kindle, player)
	await _step(30)
	var stacked: Array = lefts.call("k_stk")
	_check(stacked.size() == 3 and near.call(float(stacked[0]), 1.0) and near.call(float(stacked[1]), 2.0) and near.call(float(stacked[2]), 2.5)
		and near.call(float(dummy.statuses()[0]["left"]), 2.5),
		"AILMENT STACKS: every time it lands again it adds a layer, each on its own clock - 2 s on: 1.0 / 2.0 / 2.5 s left; statuses() shows the longest clock, not the first layer's  [%s]" % str(stacked))
	dummy.apply_ailment(kindle, player)
	var topped: Array = lefts.call("k_stk")
	_check(topped.size() == 3 and near.call(float(topped[0]), 3.0) and near.call(float(topped[1]), 2.0) and near.call(float(topped[2]), 2.5)
		and int(dummy.statuses()[0]["stack"]) == 3 and near.call(float(dummy.statuses()[0]["left"]), 3.0),
		"AILMENT STACKS: at the cap another copy replaces the layer with the least time left - 3.0 / 2.0 / 2.5; statuses() counts the layers and shows the longest clock  [%s]" % str(topped))
	await _step(125)
	var mid: int = (dummy.ailments["k_stk"]["layers"] as Array).size()
	await _step(60)
	_check(mid == 2 and not dummy.has_ailment("k_stk") and (dummy.ailments.get("k_stk", {}) as Dictionary).is_empty(),
		"AILMENT STACKS: layers run out one by one - 2.1 s on only the two long ones are left, 3.1 s on the kind is gone")
	wipe.call()
	dummy.hp = 5000
	dummy.apply_ailment(kindle, player)
	await _step(30)
	dummy.apply_ailment(kindle, player)
	await _step(210)
	var own: bool = ticks.size() == 12 and dummy.hp == 5000 - 120 and not dummy.has_ailment("k_stk")
	for t: Array in ticks:
		own = own and t[0] == dummy and str(t[1]) == "k_stk" and t[2] == player and int(t[3]) == 10
	_check(own, "AILMENT STACKS: two layers tick on their own clocks - 6 + 6 ticks of 10 in 4 s, the kind gone with its last layer  [%d ticks / HP %d]" % [ticks.size(), dummy.hp])
	# 每一层的数不一样, 看得出顶掉的是哪一层、每一层跳的是不是自己的数
	var k20 := {"kind": "k_stk", "chance": 100.0, "time": 3.0, "damage": 40.0}   # 一跳 20
	var k30 := {"kind": "k_stk", "chance": 100.0, "time": 3.0, "damage": 60.0}   # 一跳 30
	var per := func() -> Array:
		var out: Array = []
		for a: Dictionary in (dummy.ailments.get("k_stk", {}) as Dictionary).get("layers", []):
			out.append(int(a["per_tick"]))
		return out
	wipe.call()
	dummy.hp = 5000
	dummy.apply_ailment(kindle, player)
	await _step(30)
	dummy.apply_ailment(k20, player)
	await _step(30)
	dummy.apply_ailment(k30, player)
	dummy.apply_ailment(k20, player)   # 满了: 顶掉剩 2.0 秒的那一层(一跳 10 的)
	dummy.apply_ailment(k30, player)   # 又满了: 顶掉剩 2.5 秒的那一层——不是头一层(刚换上, 剩 3.0 秒)
	var order: Array = per.call()
	_check(order == [20, 30, 30], "AILMENT STACKS: at the cap the copy with the least time left gives way - not simply the first layer: a 10 / 20 / 30 stack takes a 20 over the 10, then a 30 over the old 20  [%s]" % str(order))
	ticks.clear()   # 头两层在被顶掉之前已经跳过 3 下(10 + 10 + 20), 从这儿起只数换完之后的
	var hp0: int = dummy.hp
	await _step(185)
	var own_ticks: bool = ticks.size() == 18 and dummy.hp == hp0 - 480 and not dummy.has_ailment("k_stk")
	for i in range(0, ticks.size() - 2, 3):   # 每一跳的时刻三层各跳一下(层是从后往前数的, 不钉先后; 凑不满三下的那截不数, 条数另有断言)
		var trio: Array = [int(ticks[i][3]), int(ticks[i + 1][3]), int(ticks[i + 2][3])]
		trio.sort()
		own_ticks = own_ticks and trio == [20, 30, 30]
	_check(own_ticks, "AILMENT STACKS: every layer ticks on its own clock with the damage it wrote down - three layers of 20 / 30 / 30 tick together six times: 18 ticks, 480 HP in all  [%d ticks / HP %d -> %d]" % [ticks.size(), hp0, dummy.hp])
	wipe.call()
	for i in 6:
		dummy.apply_ailment({"kind": "k_pile", "chance": 100.0, "time": 1.0, "damage": 20.0}, player)
	_check((dummy.ailments["k_pile"]["layers"] as Array).size() == 6 and int(dummy.statuses()[0]["stack"]) == 6, "AILMENT STACKS: stack 0 is no cap - six copies are six layers")
	wipe.call()
	dummy.apply_ailment(poison, player)
	await _step(20)
	dummy.apply_ailment({"kind": "poison", "chance": 100.0, "time": 1.0, "damage": 40.0}, player)
	var one: Dictionary = _layer(dummy, "poison")
	_check((dummy.ailments["poison"]["layers"] as Array).size() == 1 and float(one["left"]) > 2.6 and int(one["per_tick"]) == 20 and int(dummy.statuses()[0].get("stack", 0)) == 1,
		"AILMENT STACKS: an ailment without stack keeps the old rule - one copy: the longer time left stays, the numbers are the latest ones")

	# ---- 和冰冻的联动(真的表: 灼烧写了 thaw 5)
	wipe.call()
	dummy.hp = 5000
	_check(dummy.apply_ailment(frost, player) and dummy.is_frozen() and dummy.apply_ailment(burn, player) and not dummy.has_ailment("burn") and not dummy.is_frozen() and not dummy.is_stunned()
		and dummy.ailments.is_empty() and dummy.anim.is_playing() and dummy.hp == 5000 - 63 and ticks == [[dummy, "burn", player, 63, false]],
		"AILMENT THAW: Burn landing on a frozen target thaws it - the Freeze comes off, the Burn is not put on; its whole damage (6 ticks x 10) plus 5%% is settled at once: 63, announced as a tick, not as a hit  [%s / HP %d]" % [str(ticks), dummy.hp])
	wipe.call()
	dummy.hp = 5000
	dummy.apply_ailment(frost, player)
	applied.clear()
	var thaw_hit := _aim(200.0, {"magic": true, "stun": 0.0, "ailment": burn})
	player.magic_crit_rate = 0.0
	var box := await _land_hit(main, player, dummy, thaw_hit)
	_check(box != null and not dummy.is_frozen() and not dummy.has_ailment("freeze") and not dummy.has_ailment("burn") and applied == [[dummy, "burn", player]]
		and dummy.hp == 5000 - _damage(player, dummy, thaw_hit) - 63,
		"AILMENT THAW: ...through a real hit too - the hit's damage, then the thaw's 63 once, announced as the Burn landing  [%s / HP %d]" % [str(applied), dummy.hp])
	wipe.call()
	dummy.hp = 5000
	dummy.apply_ailment(burn, player)
	await _step(60)
	var h0: int = dummy.hp
	ticks.clear()
	_check(h0 == 4980 and dummy.apply_ailment(frost, player) and dummy.is_frozen() and not dummy.has_ailment("burn") and dummy.hp == h0 - 42
		and ticks == [[dummy, "burn", player, 42, false]],
		"AILMENT THAW: Freeze landing on a burning target settles what is left of the Burn - two of its six ticks went by, the other four plus 5%% are 42 - then the Freeze goes on  [%s / HP %d]" % [str(ticks), dummy.hp])
	wipe.call()
	dummy.hp = 5000
	var melt := {"kind": "k_melt", "chance": 100.0, "time": 2.0, "damage": 20.0}   # 一跳 10, thaw 10, 最多 2 层
	dummy.apply_ailment(melt, player)
	await _step(60)
	dummy.apply_ailment(melt, player)
	var h1: int = dummy.hp
	ticks.clear()
	_check(h1 == 4980 and dummy.apply_ailment(frost, player) and dummy.is_frozen() and not dummy.has_ailment("k_melt") and dummy.hp == h1 - 66
		and ticks == [[dummy, "k_melt", player, 22, false], [dummy, "k_melt", player, 44, false]],
		"AILMENT THAW: stacked layers are settled one by one - the older layer with two ticks left and the fresh one with four, at 10 each plus 10%%: 22 + 44 = 66, one tick announcement per layer  [%s / HP %d]" % [str(ticks), dummy.hp])
	wipe.call()
	dummy.hp = 5000
	var dull: bool = dummy.apply_ailment(frost, player) and dummy.apply_ailment(poison, player) and dummy.is_frozen() and dummy.has_ailment("poison") and dummy.hp == 5000
	wipe.call()
	dull = dull and dummy.apply_ailment({"kind": "stun", "chance": 100.0, "time": 2.0}, player) and dummy.apply_ailment(burn, player) and dummy.is_stunned() \
		and not dummy.is_frozen() and dummy.has_ailment("burn") and dummy.hp == 5000
	wipe.call()
	dummy.hp = 5000
	ticks.clear()
	dull = dull and dummy.apply_ailment(poison, player) and dummy.apply_ailment(frost, player) and dummy.is_frozen() and dummy.has_ailment("poison") and dummy.hp == 5000 and ticks.is_empty()
	_check(dull, "AILMENT THAW: nothing thaws without the rule - a poison stays on a frozen target and is not settled when the Freeze lands on a poisoned one, and Burn stays on a stunned one (only the Freeze type and a written thaw are in on it)")
	wipe.call()
	dummy.hp = 5000
	dummy.gain_shield(CharacterDB.Shield.MAGIC, 30.0, 1000)
	var shod: bool = dummy.has_shield(CharacterDB.Shield.MAGIC) and dummy.apply_ailment(frost, player) and dummy.apply_ailment(burn, player)
	_check(shod and not dummy.is_frozen() and dummy.ailments.is_empty() and dummy.hp == 5000 and ticks.is_empty() and dummy.has_shield(CharacterDB.Shield.MAGIC),
		"AILMENT THAW: the settled damage is damage over time - a magic shield keeps it off (nothing lost, the shield untouched); the Freeze thaws all the same")

	# ---- 结算的那一下把怪打死: 走的是持续伤害那条路, 算人物杀的(经验照给、特殊能力条涨 kill)
	var weak := _spawn_monster(main, "slime", Vector2(500.0, lane))
	weak.max_hp = 5
	weak.hp = 5
	var exp0 := player.exp
	var gauge0: float = player.special
	ticks.clear()
	weak.apply_ailment(frost, player)
	var burst := weak.apply_ailment(burn, player)
	var killed: bool = weak.is_dead() and weak.ailments.is_empty() and ticks == [[weak, "burn", player, 63, true]]
	await _step(2)
	_check(burst and killed and player.exp == exp0 + CharacterDB.monster_exp(5, 1, 1) and is_equal_approx(player.special, gauge0 + float(player.special_gauge().gain["kill"])),
		"AILMENT THAW KILL: the thaw's settled damage kills the way a damage-over-time tick does - the monster is dead before the tick is announced, the exp is the player's, the special gauge gets its kill share  [%s / exp +%d]" % [str(ticks), player.exp - exp0])
	var weak2 := _spawn_monster(main, "slime", Vector2(540.0, lane))
	weak2.max_hp = 5
	weak2.hp = 5
	ticks.clear()
	weak2.apply_ailment(burn, player)
	var late := weak2.apply_ailment(frost, player)
	_check(not late and weak2.is_dead() and weak2.ailments.is_empty() and ticks.size() == 1 and int(ticks[0][3]) == 63 and bool(ticks[0][4]),
		"AILMENT THAW KILL: the other way round too - when settling the Burn kills the target, the Freeze that was landing is not put on (nothing left to freeze)")

	# ---- 睡眠(真的表: regen 1——挂着的怪每秒回 1%; 探针 k_hush 不回)
	var snooze := {"kind": "sleep", "chance": 100.0, "time": 10.0}
	wipe.call()
	dummy.hp = 2500
	_check(dummy.apply_ailment(snooze, player) and dummy.is_asleep() and dummy.is_stunned() and dummy.is_disabled() and dummy._control == "sleep" and not dummy.is_frozen()
		and not dummy.is_rooted() and dummy.anim.is_playing() and dummy._zzz != null and dummy._zzz.visible and (dummy._stars == null or not dummy._stars.visible),
		"AILMENT SLEEP: Sleep is a control that stops its target - stunned and disabled, its animation still playing, little z's above its head")
	await _step(61)
	var regen1: int = dummy.hp
	await _step(120)
	_check(regen1 == 2550 and dummy.hp == 2650 and dummy.is_asleep(),
		"AILMENT SLEEP REGEN: a sleeping monster recovers - 1%% of its 5000 HP a second: +50 after a second, +150 after three (the odd fraction is kept between frames)  [%d / %d]" % [regen1, dummy.hp])
	dummy.hp = 5000
	await _step(61)
	var capped: bool = dummy.hp == 5000
	dummy.hp = 2500
	wipe.call()
	dummy.apply_ailment({"kind": "k_hush", "chance": 100.0, "time": 10.0}, player)
	await _step(61)
	_check(capped and dummy.hp == 2500, "AILMENT SLEEP REGEN: ...never over its maximum; a sleep written without regeneration heals nothing")
	wipe.call()
	dummy.cancel_attack()
	dummy.start_attack(AttackDef.make({"duration": 2.0, "active_from": 1.0, "active_to": 1.1, "damage": 1}))
	var swinging: bool = dummy.state == Entity.State.ATTACK
	var slept: bool = dummy.apply_ailment({"kind": "sleep", "chance": 100.0, "time": 2.0}, player) and dummy.state == Entity.State.IDLE
	dummy.cancel_attack()
	dummy._enter_state(Entity.State.IDLE)
	wipe.call()
	dummy.start_attack(AttackDef.make({"duration": 2.0, "active_from": 1.0, "active_to": 1.1, "damage": 1}))
	var keeps: bool = dummy.state == Entity.State.ATTACK and dummy.apply_ailment({"kind": "confuse", "chance": 100.0, "time": 2.0}, player) and dummy.state == Entity.State.ATTACK and dummy.is_confused()
	dummy.cancel_attack()
	dummy._enter_state(Entity.State.IDLE)
	wipe.call()
	dummy.start_attack(AttackDef.make({"duration": 2.0, "active_from": 1.0, "active_to": 1.1, "damage": 1}))
	var turned: bool = dummy.state == Entity.State.ATTACK and dummy.apply_ailment({"kind": "petrify", "chance": 100.0, "time": 2.0}, player) and dummy.state == Entity.State.IDLE
	dummy.cancel_attack()
	dummy._enter_state(Entity.State.IDLE)
	wipe.call()
	_check(swinging and slept and keeps and turned, "AILMENT KINDS: a Sleep or a Petrify landing on a monster mid-swing drops the swing; a Confuse does not - it is a control that halts nothing")
	player.ailments.clear()
	player._on_ailments_changed()
	player.hp_regen = 0.0
	var low: int = player.max_hp - 50
	player.hp = low
	var px := player.global_position.x
	var py := player.global_position.y
	_check(player.apply_ailment(snooze, dummy) and player.is_asleep() and player._zzz != null and player._zzz.visible, "AILMENT SLEEP: the player can be put to sleep the same way")
	Input.action_press("move_right")
	await _step(20)
	Input.action_release("move_right")
	await _step(52)   # 一共 72 帧, 一秒多: 人物要是也回血(150 的 1%% 一秒是 1.5 点), 这会儿已经回了 1 点
	_check(player.hp == low and player.global_position.x == px and player.global_position.y == py and player.is_asleep(),
		"AILMENT SLEEP: a sleeping player cannot walk (the right key held for 20 frames moves nothing) and regenerates nothing even after a second and a bit - the 1%% a second is for monsters, as DNF writes")
	var waker := _spawn_monster(main, "slime", Vector2(380.0, lane))
	waker.facing = 1
	var poke := _aim(20.0, {"stun": 0.0})
	var box2 := await _land_hit(main, waker, player, poke)
	_check(box2 != null and not player.is_asleep() and not player.has_ailment("sleep") and (player._zzz == null or not player._zzz.visible),
		"AILMENT SLEEP: ...a hit wakes the sleeper - even one without any hurt reaction")
	player.apply_ailment(snooze, dummy)
	player.evasion = 1000.0
	var missed := await _land_hit(main, waker, player, poke)
	player.evasion = 0.0
	_check(missed == null and not player.is_asleep() and not player.has_ailment("sleep"),
		"AILMENT SLEEP: ...a missed swing wakes the sleeper too - in DNF any attack on a sleeping target wakes it")
	player.apply_ailment(snooze, waker)
	player.hp = low
	var php: int = player.hp
	player.apply_ailment({"kind": "burn", "chance": 100.0, "time": 2.0, "damage": 20.0}, waker)
	await _step(31)
	_check(player.hp < php and player.is_asleep(), "AILMENT SLEEP: a damage-over-time tick does not wake - burned in its sleep, the sleeper sleeps on  [HP %d of %d]" % [player.hp, php])
	php = player.hp
	var trap := _spawn_trap(main, "needle_trap")
	var tripped := await _until(func() -> bool: return player.hp < php, 150)
	await _step(5)
	_check(tripped and player.is_asleep() and player.has_ailment("sleep"), "AILMENT SLEEP: nor does a trap - the needle trap under the sleeper goes off, hurts it, and the sleep holds")
	trap.queue_free()
	player.apply_ailment({"kind": "stun", "chance": 100.0, "time": 2.0}, waker)
	var swapped: bool = player._control == "stun" and not player.is_asleep() and (player._zzz == null or not player._zzz.visible) and player._stars != null and player._stars.visible
	await _step(140)
	_check(swapped and not player.is_stunned() and player.ailments.is_empty(), "AILMENT SLEEP: another control takes the sleeper's place - a Stun replaces the Sleep (z's off, stars on); when it has run out nothing is left")

	# ---- 石化: 动画停在这一帧、受到的伤害少 10%(真的表里的 dmg_reduce); 不带属性的只定住
	player.hp = player.max_hp
	player.evasion = 0.0
	var rock := {"kind": "petrify", "chance": 100.0, "time": 2.0}
	var poke2 := AttackDef.make({"damage": 400, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var plain: int = _damage(dummy, player, poke2)
	var stoned := player.anim.is_playing() and plain > 0 and player.apply_ailment(rock, dummy) and player.is_petrified() and player.is_stunned() and not player.is_frozen() \
		and player.ailment_stats() == {"dmg_reduce": 10.0} and is_equal_approx(player.damage_reduction, 10.0) and _damage(dummy, player, poke2) == maxi(1, roundi(float(plain) * 0.9))
	await _step(2)
	_check(stoned and not player.anim.is_playing() and player._flash_mat != null and is_equal_approx(float(player._flash_mat.get_shader_parameter("ailment_mix")), 0.6)
		and player._flash_mat.get_shader_parameter("ailment_color") == AilmentDB.ailment("petrify").color and player.is_petrified(),
		"AILMENT PETRIFY: Petrify stops its target and holds its animation on the frame it was on (a Freeze in another colour, tinted as heavily); while it lasts the target takes 10%% less damage - %d -> %d  [playing %s / mix %s]" % [plain, maxi(1, roundi(float(plain) * 0.9)), player.anim.is_playing(), str(player._flash_mat.get_shader_parameter("ailment_mix")) if player._flash_mat != null else "no mat"])
	player.ailments.clear()
	player._on_ailments_changed()
	var bare := player.apply_ailment({"kind": "k_dust", "chance": 100.0, "time": 2.0}, dummy) and player.is_petrified() and player.damage_reduction == 0.0
	await _step(2)
	_check(bare and not player.anim.is_playing() and _damage(dummy, player, poke2) == plain, "AILMENT PETRIFY: a petrify written without stats only holds - no change to the damage taken")
	await _until(func() -> bool: return not player.is_petrified(), 150)
	_check(player.anim.is_playing() and not player.is_stunned(), "AILMENT PETRIFY: ...and when it has ended the animation plays on")

	# ---- 混乱: 人物上下左右颠倒(照样能走、能出手), 冲刺反着冲; 过了恢复
	var daze := {"kind": "confuse", "chance": 100.0, "time": 4.0}
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	await _step(2)
	var px0 := player.global_position.x
	var py0 := player.global_position.y
	var dazed: bool = player.apply_ailment(daze, dummy) and player.is_confused() and not player.is_stunned() and not player.is_rooted() and not player.is_disabled() \
		and player._control == "confuse" and player.anim.is_playing() and (player._zzz == null or not player._zzz.visible)
	Input.action_press("move_right")
	await _step(20)
	var leftwards: bool = player.global_position.x < px0 - 20.0 and player.facing == -1
	Input.action_release("move_right")
	await _step(2)
	Input.action_press("move_up")
	await _step(20)
	var downwards: bool = player.global_position.y > py0 + 10.0
	Input.action_release("move_up")
	await _step(2)
	var xd0 := player.global_position.x
	await _double_tap("move_right")
	await _step(10)
	var dashing: bool = player.is_dashing() and player._dash_dir() == -1 and player.facing == -1
	await _step(20)
	dashing = dashing and player.global_position.x < xd0 - 20.0
	Input.action_release("move_right")
	await _step(2)
	await _step(240)
	var px1 := player.global_position.x
	Input.action_press("move_right")
	await _step(20)
	var rightwards: bool = player.global_position.x > px1 + 20.0 and player.facing == 1
	Input.action_release("move_right")
	await _step(2)
	_check(dazed and leftwards and downwards and dashing, "AILMENT CONFUSE: a confused player's directions are turned around - the right key walks left (and faces left), the up key walks down, a double tap on right dashes left; nothing else is stopped")
	_check(not player.is_confused() and rightwards and player.ailments.is_empty(), "AILMENT CONFUSE: ...it wears off, and right is right again")

	# ---- 失明: 命中率减半(真的表里的 hit -50); 不是控制; 按类型认
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	var sure: float = player.hit_chance(dummy)
	_check(sure == 100.0 and player.apply_ailment({"kind": "blind", "chance": 100.0, "time": 2.0}, dummy) and player.is_blind() and not player.is_stunned() and not player.is_disabled()
		and player.accuracy == -50.0 and player.hit_chance(dummy) == 50.0 and player.ailment_stats() == {"hit": -50.0},
		"AILMENT BLIND: Blind halves the chance to hit - 100 -> 50 (hit rate -50 on the real row) - and is no control: the player still walks and fights")
	player.ailments.clear()
	player._on_ailments_changed()
	player.apply_ailment({"kind": "k_veil", "chance": 100.0, "time": 2.0}, dummy)
	var veiled: bool = player.is_blind() and player.accuracy == 0.0
	player.ailments.clear()
	player._on_ailments_changed()
	_check(veiled and player.accuracy == 0.0 and not player.is_blind(), "AILMENT BLIND: being blind goes by the type - any Blind-type ailment counts; one written without stats only blinds")

	# ---- 诅咒: 四维和两种攻击都减(真的表的六个数), 过了回来; 怪物中了只减攻击(怪物没有四维)
	var atk0: int = player.attack_power
	var matk0: int = player.magic_power
	var str0: int = player.strength
	var hpmax0: int = player.max_hp
	# 同样的六个数写成减益先量一遍(诅咒带着的属性和减益是同一套键、同一个算法), 再上诅咒: 数要一模一样
	player.apply_debuff({"name": "Probe Hex", "time": 60.0, "stats": {"str": -10, "int": -10, "vit": -10, "spi": -10, "atk": -5, "matk": -5}}, dummy)
	var debuff_atk: int = player.attack_power
	var debuff_matk: int = player.magic_power
	var debuff_max: int = player.max_hp
	player.debuffs.clear()
	player._on_debuffs_changed()
	var undone: bool = player.attack_power == atk0 and player.strength == str0 and player.max_hp == hpmax0
	var hexed := player.apply_ailment({"kind": "curse", "chance": 100.0, "time": 2.0}, dummy)
	_check(undone and hexed and not player.is_stunned() and not player.is_disabled() and player.strength == str0 - 10 and player.attack_power == debuff_atk and player.magic_power == debuff_matk
		and player.max_hp == debuff_max and player.attack_power < atk0 and player.magic_power < matk0 and player.max_hp < hpmax0,
		"AILMENT CURSE: Curse lowers the four attributes by 10 and through them both attacks and the HP maximum - attack %d -> %d, magic attack %d -> %d, HP MAX %d -> %d - exactly what a debuff with the same six numbers does  [undone %s / hexed %s / stunned %s]" % [atk0, player.attack_power, matk0, player.magic_power, hpmax0, player.max_hp, undone, hexed, player.is_stunned()])
	var matk_m: int = dummy.attack_power
	wipe.call()
	dummy.apply_ailment({"kind": "curse", "chance": 100.0, "time": 2.0}, player)
	var hexed_monster: bool = dummy.attack_power < matk_m and not dummy.is_stunned()
	wipe.call()
	_check(hexed_monster and dummy.attack_power == matk_m, "AILMENT CURSE: a cursed monster loses attack too (it has no four attributes to lose); wiped off, everything is back")
	await _step(130)
	_check(player.attack_power == atk0 and player.strength == str0 and player.max_hp == hpmax0 and not player.has_ailment("curse"), "AILMENT CURSE: ...and when the curse has run out it all comes back")

	# ---- 破甲: 打中的一下 / 持续伤害 / 陷阱三处的防御都按百分比减过
	dummy._base["def"] = 200.0
	dummy._refresh_stats()
	var slab := AttackDef.make({"damage": 1000, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var raw: int = Hitbox.new(player, slab).damage()
	var tough: int = _damage(player, dummy, slab)
	var guard0: float = dummy.guard_against(false)
	var mdef0: float = dummy.magic_defense
	var broken := dummy.apply_ailment({"kind": "armor_break", "chance": 100.0, "time": 2.0}, player)
	var after: int = _damage(player, dummy, slab)
	_check(guard0 == 200.0 and tough == maxi(1, roundi(float(raw) * 200.0 / (200.0 + guard0))) and broken and not dummy.is_stunned() and is_equal_approx(dummy.defense_cut(), 70.0)
		and is_equal_approx(dummy.defense, 200.0) and is_equal_approx(dummy.guard_against(false), 60.0) and is_equal_approx(dummy.guard_against(true), mdef0 * 0.3)
		and after == maxi(1, roundi(float(raw) * 200.0 / 260.0)),
		"AILMENT ARMOR BREAK: Armor Break cuts the defence by its 70%% - the stat itself is untouched (200), what every hit goes by is 60: %d -> %d damage  [raw %d / guard %s -> %s / %s -> %s]" % [tough, after, raw, guard0, dummy.guard_against(false), mdef0, dummy.guard_against(true)])
	wipe.call()
	dummy.apply_ailment(burn, player)
	var tick_plain: int = int(_layer(dummy, "burn")["per_tick"])
	dummy.apply_ailment({"kind": "armor_break", "chance": 100.0, "time": 2.0}, player)
	dummy.ailments.erase("burn")
	dummy._on_ailments_changed()
	dummy.apply_ailment(burn, player)
	var tick_soft: int = int(_layer(dummy, "burn")["per_tick"])
	_check(tick_plain == 7 and tick_soft == 9, "AILMENT ARMOR BREAK: ...so does each tick of a damage-over-time ailment landed meanwhile - against 200 / %d defence Burn ticks 7, under Armor Break 9" % int(mdef0))
	TrapDB._reset()
	TrapDB._parse({"traps": [{"id": "k_trap", "size": [40, 20], "damage": 100}]})
	TrapDB._loaded = true
	var trap2: Trap = TrapDB.spawn("k_trap")
	trap2.level = 1
	var trap_one: int = trap2.damage_on(dummy)
	dummy.apply_ailment({"kind": "k_crack", "chance": 100.0, "time": 2.0}, player)
	var trap_both: int = trap2.damage_on(dummy)
	var both: bool = is_equal_approx(dummy.defense_cut(), 100.0) and is_equal_approx(dummy.guard_against(false), 0.0) and is_equal_approx(dummy.guard_against(true), 0.0) and _damage(player, dummy, slab) == raw
	wipe.call()
	var trap_plain: int = trap2.damage_on(dummy)
	trap2.free()
	TrapDB._reset()
	TrapDB.ensure_loaded()
	_check(trap_plain == 50 and trap_one == 77 and trap_both == 100 and TrapDB.errors.is_empty(), "AILMENT ARMOR BREAK: traps strike by the cut defence too - 100 raw against 200 defence is 50, under Armor Break 77, under two of them (the cut capped at 100) 100")
	_check(both, "AILMENT ARMOR BREAK: two armor breaks add up (70 + 50), capped at 100 - no defence left, the raw damage goes straight through")

	# ---- 新的六种上不上得了: 控制类的(睡眠 / 石化 / 混乱)霸体、浮空的不上, 被护盾挡着的那一下不上; 减属性的三种(失明 / 诅咒 / 破甲)霸体、浮空的照上, 被魔法护盾挡着的那一下不上
	wipe.call()
	dummy._base["def"] = 0.0
	dummy._refresh_stats()
	dummy.cancel_attack()
	dummy.start_attack(AttackDef.make({"duration": 1.0, "super_armor": true}))
	var on_armor := true
	for kind in ["sleep", "petrify", "confuse"]:
		on_armor = on_armor and not dummy.can_take_ailment(AilmentDB.ailment(kind)) and not dummy.apply_ailment({"kind": kind, "chance": 100.0, "time": 2.0}, player)
	for kind in ["blind", "curse", "armor_break"]:
		on_armor = on_armor and dummy.can_take_ailment(AilmentDB.ailment(kind)) and dummy.apply_ailment({"kind": kind, "chance": 100.0, "time": 2.0}, player)
	_check(on_armor and dummy.ailments.size() == 3 and dummy.state == Entity.State.ATTACK, "AILMENT KINDS: under super armor the three new controls cannot land, the three degrading ones can - and the swing goes on")
	dummy.cancel_attack()
	dummy._enter_state(Entity.State.IDLE)
	wipe.call()
	dummy.height = 50.0
	var on_air := true
	for kind in ["sleep", "petrify", "confuse"]:
		on_air = on_air and not dummy.can_take_ailment(AilmentDB.ailment(kind)) and not dummy.apply_ailment({"kind": kind, "chance": 100.0, "time": 2.0}, player)
	for kind in ["blind", "curse", "armor_break"]:
		on_air = on_air and dummy.can_take_ailment(AilmentDB.ailment(kind))
	dummy.height = 0.0
	_check(on_air and dummy.ailments.is_empty(), "AILMENT KINDS: ...nor on a target in the air; the degrading ones land there all the same")
	player.ailments.clear()
	player._on_ailments_changed()
	var warded := true
	for kind in ["sleep", "petrify", "confuse", "blind", "curse", "armor_break"]:
		warded = warded and not player.try_ailment({"kind": kind, "chance": 100.0, "time": 2.0}, dummy, true)
	warded = warded and player.ailments.is_empty() and player.try_ailment(poison, dummy, true) and player.has_ailment("poison")
	_check(warded, "AILMENT KINDS: a hit kept off by a magic shield carries none of the six new kinds - damage over time always goes on")
	player.ailments.clear()
	player._on_ailments_changed()
	player.gain_ailment_immunity(5.0)
	var immune := true
	for kind in ["sleep", "petrify", "confuse", "blind", "curse", "armor_break"]:
		immune = immune and not player.apply_ailment({"kind": kind, "chance": 100.0, "time": 2.0}, dummy)
	player.ailment_immunity = 0.0
	_check(immune and player.ailments.is_empty(), "AILMENT KINDS: ...nor under ailment immunity (the prism's)")
	var slot := player.apply_ailment({"kind": "sleep", "chance": 100.0, "time": 2.0}, dummy) and player.apply_ailment({"kind": "petrify", "chance": 100.0, "time": 2.0}, dummy) \
		and player.ailments.size() == 1 and player.is_petrified() and not player.is_asleep()
	slot = slot and player.apply_ailment({"kind": "confuse", "chance": 100.0, "time": 2.0}, dummy) and player.ailments.size() == 1 and player.is_confused() \
		and player.apply_ailment({"kind": "stun", "chance": 100.0, "time": 2.0}, dummy) and player.ailments.size() == 1 and player._control == "stun"
	player.ailments.clear()
	player._on_ailments_changed()
	_check(slot, "AILMENT KINDS: the new controls share the one control slot with the old ones - Sleep gives way to Petrify, Petrify to Confuse, Confuse to Stun")
	var typed := player.apply_ailment({"kind": "root", "chance": 100.0, "time": 2.0}, dummy) and player.is_rooted() and not player.is_confused() and not player.is_asleep() and not player.is_petrified()
	player.apply_ailment({"kind": "stun", "chance": 100.0, "time": 2.0}, dummy)
	typed = typed and player.is_stunned() and not player.is_confused() and not player.is_asleep() and not player.is_petrified() and not player.is_frozen()
	player.ailments.clear()
	player._on_ailments_changed()
	_check(typed, "AILMENT KINDS: the old controls are none of the new ones - Rooted is not confused, Stunned is neither asleep, petrified nor confused")
	wipe.call()
	var scaled := dummy.apply_ailment({"kind": "sleep", "chance": 100.0, "time": 2.0, "level": 11}, player) and is_equal_approx(float(_layer(dummy, "sleep")["left"]), 2.2)
	wipe.call()
	scaled = scaled and dummy.apply_ailment({"kind": "blind", "chance": 100.0, "time": 2.0, "level": 11}, player) and is_equal_approx(float(_layer(dummy, "blind")["left"]), 2.0)
	_check(scaled, "AILMENT KINDS: a new control lasts by the level gap like the old ones (10 levels up: 2 s -> 2.2 s); the degrading ones keep their time")

	# ---- 混乱的怪物: 站在原地不出手, 过了照旧追
	player.global_position = _at(main, Vector2(400.0, lane))
	player.velocity = Vector2.ZERO
	var chaser := _spawn_monster(main, "slime", Vector2(700.0, 600.0))
	chaser.ai_enabled = true
	await _step(30)
	var cx: float = chaser.global_position.x
	var walked: bool = cx < _at(main, Vector2(700.0, 600.0)).x - 5.0
	chaser.apply_ailment({"kind": "confuse", "chance": 100.0, "time": 2.0}, player)
	await _step(90)
	var stood: bool = absf(chaser.global_position.x - cx) < 0.5 and chaser.state != Entity.State.ATTACK and chaser.is_confused()
	await _step(60)
	chaser.ai_enabled = false
	_check(walked and stood and not chaser.is_confused() and chaser.global_position.x < cx - 5.0,
		"AILMENT CONFUSE: a confused monster stands where it is - it neither walks nor strikes until the confusion has run out, then it hunts again")

	await _drop(main)
	AilmentDB._reset()
	AilmentDB.ensure_loaded()
	_check(AilmentDB.errors.is_empty() and AilmentDB.ids().size() == 14 and TrapDB.ids() == ["spike_trap", "needle_trap", "poison_pool", "lava_pool", "oil_slick", "burning_oil", "barrel_blast"], "AILMENT KINDS RULES: the real ailment / trap tables are back after the probes")

## 异常状态的更多种类和叠加层数(任务 83)的界面: 层数(怪物头顶的名字后面、人物状态条图标的角上、StatusIcons.layers_text)、人物的姿势一行多三种、中招飘名字、
## 失明的遮罩(垫在 HUD 最底下、跟着人物走)、提示框里异常状态那一行带着它改什么、中文
func _test_ailment_kinds_ui() -> void:
	_use_skills(_ailment_kinds_skills())
	_use_ailment_kinds()
	_check(SkillDB.errors.is_empty() and AilmentDB.errors.is_empty(), "AILMENT KINDS UI: setup - the probe tables read clean  %s %s" % [str(SkillDB.errors), str(AilmentDB.errors)])
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var hud: CanvasLayer = main.get_node("HUD")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	_pacify(main)
	await _mouse_move(OUTSIDE)
	var lane := 416.0
	player.global_position = _at(main, Vector2(400.0, lane))
	player.facing = 1
	await _step(3)
	var dummy := _spawn_monster(main, "slime", Vector2(600.0, lane))
	dummy.max_hp = 5000
	dummy.hp = 5000
	await _step(2)

	# ---- 层数: 怪物头顶的名字后面、人物状态条图标的左上角(StatusIcons.layers_text)
	var kindle := {"kind": "k_stk", "chance": 100.0, "time": 10.0, "damage": 20.0}
	dummy.apply_ailment(kindle, player)
	await _step(2)
	var one: Array = dummy.statuses()
	_check(dummy.tag.visible and dummy.tag.status_text() == "Kindle 10" and StatusIcons.layers_text(one[0]) == "" and int((one[0] as Dictionary).get("stack", 0)) == 1,
		"AILMENT KINDS UI: one layer of an ailment shows its name and seconds only - no layer count anywhere")
	dummy.apply_ailment(kindle, player)
	dummy.apply_ailment(kindle, player)
	await _step(2)
	var three: Array = dummy.statuses()
	_check(dummy.tag.status_text() == "Kindle 10 x3" and StatusIcons.layers_text(three[0]) == "3"
		and StatusIcons.layers_text({"name": "Magic Shield", "amount": 300, "amount_total": 300, "layers": 2, "layers_total": 2}) == "2"
		and StatusIcons.layers_text({"name": "Magic Shield", "amount": 300, "amount_total": 300, "layers": 1, "layers_total": 1}) == ""
		and StatusIcons.layers_text({"name": "Magic Shield", "amount": 300, "amount_total": 300, "layers": 2, "layers_total": 2, "stack": 5}) == "2"
		and StatusIcons.layers_text({"name": "Stun"}) == "" and StatusIcons.layers_text({"name": "Stun", "stack": 1}) == "",
		"AILMENT KINDS UI: three layers - the count follows the name above a monster ('Kindle 10 x3') and is what the player's status strip writes in an icon's top-left corner (StatusIcons.layers_text); shields keep their own count, anything with one layer shows none  [%s]" % dummy.tag.status_text())
	player.apply_ailment(kindle, dummy)
	player.apply_ailment(kindle, dummy)
	await _step(2)
	var strip: Array = skills_ui._buff_strip.statuses
	var stacked_row: Dictionary = {}
	for s: Dictionary in strip:
		if str(s["name"]) == "Kindle":
			stacked_row = s
	_check(strip.size() == 1 and int(stacked_row.get("stack", 0)) == 2 and StatusIcons.layers_text(stacked_row) == "2" and StatusIcons.corner_text(stacked_row) == "10",
		"AILMENT KINDS UI: the player's status strip carries the layer count in its rows - two layers: '2' in the corner, the longest clock as the seconds  [%s]" % str(stacked_row))

	# ---- 姿势一行: 睡眠 / 石化 / 混乱
	player.ailments.clear()
	player._on_ailments_changed()
	player.apply_ailment({"kind": "sleep", "chance": 100.0, "time": 30.0}, dummy)
	await _step(2)
	var asleep: bool = hud._stance() == "(asleep)" and str((hud._labels["height"] as Label).text).contains("(asleep)") and player._zzz != null and player._zzz.visible
	player.apply_ailment({"kind": "petrify", "chance": 100.0, "time": 30.0}, dummy)
	await _step(2)
	var stone: bool = hud._stance() == "(petrified)" and not player.anim.is_playing() and (player._zzz == null or not player._zzz.visible)
	player.apply_ailment({"kind": "confuse", "chance": 100.0, "time": 30.0}, dummy)
	await _step(2)
	var dazed: bool = hud._stance() == "(confused)" and player.anim.is_playing()
	var shown: Array = skills_ui._buff_strip.statuses
	_check(asleep and stone and dazed and shown.size() == 1 and str(shown[0]["name"]) == "Confuse" and bool(shown[0]["control"]),
		"AILMENT KINDS UI: the status panel's stance line names the new controls - (asleep), (petrified), (confused); petrified holds the animation, confused lets it play on; the strip lists the control")

	# ---- 中招飘名字: 这一种的颜色; 控制落在人物身上的字大、减属性的不大
	var lull := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 400.0, 80.0), "ailment": {"kind": "sleep", "chance": 100.0, "time": 2.0}})
	player.ailments.clear()
	player._on_ailments_changed()
	await _step(2)
	battle._resolve([Hitbox.new(player, lull)], player.arena, true)
	await _step(1)
	var name_text := _floating_node(main, "Sleep")
	_check(name_text != null and name_text.color == AilmentDB.ailment("sleep").color and name_text.font_size == 15, "AILMENT KINDS UI: a Sleep landing on a monster floats its name above it, in the ailment's colour")
	var waker := _spawn_monster(main, "slime", Vector2(380.0, lane))
	waker.facing = 1
	battle._resolve([Hitbox.new(waker, _aim(20.0, {"stun": 0.0, "ailment": {"kind": "petrify", "chance": 100.0, "time": 2.0}}))], waker.arena, true)
	await _step(1)
	var shout := _floating_node(main, "Petrify")
	var big: bool = shout != null and shout.font_size == 20 and shout.color == AilmentDB.ailment("petrify").color
	await _step(70)
	player.ailments.clear()
	player._on_ailments_changed()
	battle._resolve([Hitbox.new(waker, _aim(20.0, {"stun": 0.0, "ailment": {"kind": "curse", "chance": 100.0, "time": 2.0}}))], waker.arena, true)
	await _step(1)
	var murmur := _floating_node(main, "Curse")
	_check(big and murmur != null and murmur.font_size == 15 and murmur.color == AilmentDB.ailment("curse").color,
		"AILMENT KINDS UI: a new control landing on the player floats its name in the big letters (Petrify, 20); a degrading one keeps the ordinary size (Curse, 15)")

	# ---- 失明的遮罩: 垫在 HUD 的最底下, 人物失明才显示、圈心跟着人物; 怪失明不遮; 解了就收
	player.ailments.clear()
	player._on_ailments_changed()
	player.hp = player.max_hp
	var fold: Blindfold = hud._blindfold
	# 四条边要真的铺满一屏(只设 anchors 的那一个在进了树之后用, 偏移量会算成抵消的——控件 0 宽, 什么都画不出来; 第一遍单拍就是这样的)
	var bottom: bool = fold != null and fold.get_parent() == hud._root and fold.get_index() == 0 and hud._root.get_child_count() > 1 and not fold.visible \
		and fold.get_global_rect() == Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size) and fold.size.x > 0.0 and fold.size.y > 0.0
	dummy.ailments.clear()
	dummy._on_ailments_changed()
	dummy.apply_ailment({"kind": "blind", "chance": 100.0, "time": 30.0}, player)
	await _step(2)
	var monster_only: bool = not fold.visible
	player.apply_ailment({"kind": "blind", "chance": 100.0, "time": 30.0}, dummy)
	await _step(2)
	var mat := fold.material as ShaderMaterial
	# 圈心该在哪儿: 人物身子正中(包围盒的中心)过镜头变换、再换成这个控件里的坐标——自己算, 不拿被测的那个函数当答案
	var to_fold := func() -> Vector2:
		return fold.get_global_transform().affine_inverse() * (player.get_canvas_transform() * player.bounds.get_center())
	var feet: Vector2 = fold.get_global_transform().affine_inverse() * (player.get_canvas_transform() * player.global_position)
	# 圈心没设过的时候读出来是空的(遮罩没显示、或者显示了却没挪过圈心): 读成 -1, 让断言去红, 别在赋值那一行报错
	var center_of := func() -> Vector2:
		var v = mat.get_shader_parameter("center")
		return v if v is Vector2 else Vector2(-1.0, -1.0)
	var center: Vector2 = center_of.call()
	var want: Vector2 = to_fold.call()
	var blind: bool = fold.visible and center.is_equal_approx(want) and Rect2(0.0, 0.0, 1280.0, 720.0).has_point(center) and center.y < feet.y - 100.0 \
		and is_equal_approx(float(mat.get_shader_parameter("radius")), Blindfold.RADIUS) and is_equal_approx(float(mat.get_shader_parameter("soft")), Blindfold.SOFT) \
		and is_equal_approx(float(mat.get_shader_parameter("darkness")), Blindfold.DARKNESS)
	player.global_position = _at(main, Vector2(760.0, lane))
	await _step(40)
	var center2: Vector2 = center_of.call()
	var follows: bool = fold.visible and center2.is_equal_approx(to_fold.call())
	player.cure_ailments("all")
	await _step(2)
	_check(bottom and monster_only and blind and follows and not fold.visible,
		"AILMENT KINDS UI: a blinded player is covered by the blindfold - the lowest layer of the HUD, under every panel: a circle the size written in Blindfold, centred on the player and following him, gone when he is cured; a blinded monster covers nothing  [centre %s -> %s]" % [str(center), str(center2)])
	player.global_position = _at(main, Vector2(400.0, lane))
	await _step(2)

	# ---- 提示框: 异常状态那一行带着它改什么
	await _press("toggle_skills")
	await _step(2)
	skills_ui.reveal("k_lullaby")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("k_lullaby").get_global_rect().get_center())
	await _step(2)
	var rows := _tooltip_rows(skills_ui)
	_check(rows.get("Sleep", "") == "50%  ·  2 s" and rows.get("Blind", "") == "60%  ·  4 s  ·  Hit Rate -50%" and rows.get("Petrify", "") == "30%  ·  1.5 s  ·  Damage Reduction +10%",
		"AILMENT KINDS UI: the tooltip's ailment rows - Sleep as before (chance and time), Blind and Petrify with what they do while they last  [%s]" % str(rows))
	skills_ui.reveal("k_hex_bolt")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("k_hex_bolt").get_global_rect().get_center())
	await _step(2)
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Curse", "") == "30%  ·  5 s  ·  Physical Attack -5  ·  Magic Attack -5  ·  Strength -10  ·  Intelligence -10  ·  Vitality -10  ·  Spirit -10"
		and rows.get("Armor Break", "") == "40%  ·  3 s  ·  Defense -70%" and rows.get("Frost", "") == "3 s  ·  Move Speed -30%  ·  Attack Speed -30%",
		"AILMENT KINDS UI: ...a Curse lists every stat it lowers, Armor Break its defence cut, a Frost its two slows  [%s]" % str(rows))

	# ---- 中文: 名字、带着的属性、姿势一行、怪头顶
	await _press("switch_language")
	await _mouse_move(OUTSIDE)
	await _step(3)
	await _mouse_move(skills_ui.tree_slot("k_hex_bolt").get_global_rect().get_center())
	await _step(2)
	rows = _tooltip_rows(skills_ui)
	var zh_hex: Dictionary = rows.duplicate()
	skills_ui.reveal("k_lullaby")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("k_lullaby").get_global_rect().get_center())
	await _step(2)
	rows = _tooltip_rows(skills_ui)
	var zh_lull: Dictionary = rows.duplicate()
	await _press("toggle_skills")
	await _mouse_move(OUTSIDE)
	await _step(2)
	player.apply_ailment({"kind": "sleep", "chance": 100.0, "time": 30.0}, dummy)
	dummy.ailments.clear()
	dummy._on_ailments_changed()
	dummy.apply_ailment({"kind": "burn", "chance": 100.0, "time": 10.0, "damage": 20.0}, player)
	await _step(2)
	var zh_stance: String = hud._stance()
	var zh_tag: String = dummy.tag.status_text()
	var names_zh: bool = I18n.t("Sleep") == "睡眠" and I18n.t("Petrify") == "石化" and I18n.t("Confuse") == "混乱" and I18n.t("Blind") == "失明" and I18n.t("Curse") == "诅咒" and I18n.t("Armor Break") == "破甲"
	_check(I18n.current() == "zh_CN" and names_zh and zh_stance == "(睡眠)" and zh_tag == "灼烧 10"
		and zh_hex.get("诅咒", "") == "30%  ·  5 秒  ·  物理攻击力 -5  ·  魔法攻击力 -5  ·  力量 -10  ·  智力 -10  ·  体力 -10  ·  精神 -10" and zh_hex.get("破甲", "") == "40%  ·  3 秒  ·  防御 -70%"
		and zh_hex.get("霜冻", "") == "3 秒  ·  移动速度 -30%  ·  攻击速度 -30%" and zh_lull.get("睡眠", "") == "50%  ·  2 秒" and zh_lull.get("失明", "") == "60%  ·  4 秒  ·  命中率 -50%"
		and zh_lull.get("石化", "") == "30%  ·  1.5 秒  ·  伤害减免 +10%",
		"AILMENT KINDS UI: after F2 the six names, what they carry, the stance line and a monster's tag are in Chinese  [%s / %s / %s / %s]" % [zh_stance, zh_tag, str(zh_hex), str(zh_lull)])
	await _press("switch_language")
	await _step(3)
	_check(I18n.current() == "en" and hud._stance() == "(asleep)" and dummy.tag.status_text() == "Burn 10", "AILMENT KINDS UI: ...and back in English")
	player.ailments.clear()
	player._on_ailments_changed()
	await _drop(main)
	AilmentDB._reset()
	AilmentDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(AilmentDB.errors.is_empty() and SkillDB.errors.is_empty() and AilmentDB.ids().size() == 14 and not SkillDB.ids().has("k_lullaby"), "AILMENT KINDS UI: the real ailment / skill tables are back after the probes")

	# ---- 截图脚本要能编译(同任务 80 ~ 82)
	var capture_broken: String = _capture_compiles()
	_check(capture_broken == "", "CAPTURE SCRIPT: tests/capture.gd, capture_base.gd and every file under tests/shots/ compile - the screenshot suite needs them (a merge that breaks one is caught here, not at the next capture)")
