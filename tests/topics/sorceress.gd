extends "res://tests/harness.gd"
## 测试的主题之一: 女巫师的技能 / 技能特效。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

const SORCERESS_FX := "res://assets/fx/sorceress/"

## 七个特效场景各是哪一种样子(SkillFx.look): 场景文件名(不带 .tscn)-> 样子
const SORCERESS_LOOKS := {"heavy_strike": "impact", "fireball": "fireball", "fireball_hit": "explosion", "ice_pillar": "pillar", "thunder": "thunder", "void_rift": "rift", "magic_shield": "shield_ring"}

const FX_SHADER_DIR := "res://assets/shaders/fx/"

## 生成的图切好、对齐之后放的地方(原图 / 提示词 / 切的脚本在 Obsidian 附件/任务113-女巫师技能特效的生成图/)
const FX_PAINTED_DIR := "res://assets/fx/sorceress/painted/"

## 四份着色器(不带 .gdshader): 画好的一层 / 程序画的线和光 / 热浪 / 拼图粒子
const FX_SPRITE_SHADER := "fx_sprite"

const FX_MARKS_SHADER := "fx_marks"

const FX_HAZE_SHADER := "fx_haze"

const FX_ATLAS_SHADER := "fx_atlas"

## 程序画的线和光一共几种(kind 0 ~ 4: 光斑 / 冲击环 / 转着的弧 / 横闪 / 集中线)
const FX_MARK_KINDS := 5

## 粒子的拼图一格多高(火星 / 星 / 冰屑 / 碎片 72、暗紫光点 48、羽毛 96): 这么高的贴图一定挂着拼图粒子的材质; 别的(烟团 / 寒气 200)是单张
const FX_ATLAS_HEIGHTS := [72, 48, 96]

## node 底下挂着的 SkillFx(任务 66 的特效场景)各自是哪一种样子, 按挂上去的先后
func _fx_looks(node: Node) -> PackedStringArray:
	var out: PackedStringArray = []
	if node is SkillFx:
		out.append((node as SkillFx).look)
	for c in node.get_children():
		out.append_array(_fx_looks(c))
	return out

## node 底下挂着的 SkillFx 里第一处 look 这种样子的(没有是 null)
func _fx_of(node: Node, look: String) -> SkillFx:
	if node is SkillFx:
		return node if (node as SkillFx).look == look else null
	for c in node.get_children():
		var found := _fx_of(c, look)
		if found != null:
			return found
	return null

## 搓招写成按键序列、重击键、范围的分档、属性自带的附加效果、霜冻(新的异常状态种类)、判定段上的 pull / visual——配置和校验(任务 66)
func _test_sorceress_config() -> void:
	SkillDB.ensure_loaded()
	CharacterDB.ensure_loaded()
	AilmentDB.ensure_loaded()
	var real_ids := SkillDB.ids()
	var heavy := SkillDB.skill("heavy_strike")
	var fire := SkillDB.skill("fire_ball")
	var ice := SkillDB.skill("ice_blades")
	var thunder := SkillDB.skill("thunder_strike")
	var rift := SkillDB.skill("void_rift")
	var shield := SkillDB.skill("magic_shield")
	var mine := true
	for id in SORCERESS_SKILLS:
		mine = mine and SkillDB.has(id) and SkillDB.skill(id).owner_class == "sorceress" and SkillDB.skill(id).open_to("sorceress") and not SkillDB.skill(id).open_to("swordsman")
	_check(SkillDB.errors.is_empty() and real_ids.size() == 52 and mine and heavy.granted and not fire.granted, "SORCERESS CONFIG: skills.json loads without errors; the six task-66 spells belong to the sorceress alone, Heavy Strike granted at rank 1")

	# ---- 搓招: 一串步骤(command_steps), 最后一步是键(command_key), 紧挨着它的那串方向另记在 command_dirs(老的提示框 / 测试用它)
	var steps_ok := heavy.command_steps == PackedStringArray(["heavy_attack"]) and heavy.command_key == "heavy_attack" and heavy.command_dirs.is_empty()
	steps_ok = steps_ok and fire.command_steps == PackedStringArray(["attack", "attack", "heavy_attack"]) and fire.command_key == "heavy_attack" and fire.command_dirs.is_empty()
	steps_ok = steps_ok and ice.command_steps == PackedStringArray(["attack", "heavy_attack", "heavy_attack"]) and ice.command_key == "heavy_attack" and ice.command_dirs.is_empty()
	steps_ok = steps_ok and thunder.command_steps == PackedStringArray(["move_right", "skill_1"]) and thunder.command_key == "skill_1" and thunder.command_dirs == PackedStringArray(["move_right"])
	steps_ok = steps_ok and rift.command_steps == PackedStringArray(["move_left", "move_right", "move_right", "skill_1"]) and rift.command_dirs == PackedStringArray(["move_left", "move_right", "move_right"])
	steps_ok = steps_ok and shield.command_steps == PackedStringArray(["move_down", "move_up", "skill_2"]) and shield.command_dirs == PackedStringArray(["move_down", "move_up"])
	_check(steps_ok and SkillDB.skill("rising_slash").command_steps == PackedStringArray(["move_up", "attack"]) and not SkillDB.skill("triple_slash").has_command(),
		"SORCERESS CONFIG: a command is a sequence of steps - y / x x y / x y y / → + skill 1 / ← → → + skill 1 / ↓ ↑ + skill 2 - with the last key kept on its own (and the arrows right before it); an arrow + key command reads as before")
	_check(SkillDB.command_text(heavy) == "U" and SkillDB.command_text(fire) == "J + J + U" and SkillDB.command_text(ice) == "J + U + U" and SkillDB.command_text(thunder) == "→ + Q"
		and SkillDB.command_text(rift) == "← + → + → + Q" and SkillDB.command_text(shield) == "↓ + ↑ + E" and SkillDB.command_text(SkillDB.skill("execution")) == "↓→ + E",
		"SORCERESS CONFIG: a command is shown as its arrows and key caps, the parts joined by + (consecutive arrows are one part)")
	_check(InputMap.has_action("heavy_attack") and Settings.ACTIONS.has(["heavy_attack", "Heavy attack"]) and Settings.primary_key("heavy_attack") == KEY_U
		and SkillDB.action_key("heavy_attack") == "U" and SkillDB.COMMAND_KEYS == ["attack", "jump", "heavy_attack"] and Player.WAIT_COMMAND_KEYS == ["heavy_attack"],
		"SORCERESS CONFIG: the heavy attack is a key action of its own (U by default) among the rebindable ones, counts as a command key, and is the only key that waits a step")
	_check(heavy.free_cancel and fire.free_cancel and ice.free_cancel and not thunder.free_cancel and not rift.free_cancel and not shield.free_cancel
		and not SkillDB.skill("rising_slash").free_cancel, "SORCERESS CONFIG: Heavy Strike / Fireball / Ice Blades carry \"cancel\": true - they cancel the basic combo without a Force skill")

	# ---- 写坏了的指令: 每一种各报一条, 那个技能就没有指令(重复的两条都留着)
	var probe := func(id: String, pos: Array, extra: Dictionary, kind := "attack") -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "type": kind, "icon": "res://icon.svg", "pos": pos}
		if kind == "attack":
			raw["hits"] = [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}]
		else:
			raw["stats"] = {"atk": 1}
		for key in extra:
			raw[key] = extra[key]
		return raw
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	data["skills"] = [
		probe.call("k_jump", [0, 0], {"command": "jump"}),
		probe.call("k_mixed", [1, 0], {"command": "heavy_attack+→+attack"}),
		probe.call("k_six", [2, 0], {"command": "attack+jump+attack+jump+attack+heavy_attack"}),
		probe.call("k_seven", [3, 0], {"command": "attack+jump+attack+jump+attack+jump+heavy_attack"}),
		probe.call("k_arrows", [4, 0], {"command": "←↑→↓←+attack"}),
		probe.call("k_end_dir", [0, 1], {"command": "heavy_attack+→"}),
		probe.call("k_only_dir", [1, 1], {"command": "→"}),
		probe.call("k_unknown", [2, 1], {"command": "↓+kick"}),
		probe.call("k_empty", [3, 1], {"command": "+heavy_attack"}),
		probe.call("k_dup_a", [4, 1], {"command": "heavy_attack"}),
		probe.call("k_passive", [0, 2], {"command": "heavy_attack"}, "passive"),
		probe.call("k_dup_b", [1, 2], {"command": "heavy_attack"}),
		probe.call("k_cancel_passive", [2, 2], {"cancel": true}, "passive"),
		probe.call("k_cancel_buff", [3, 2], {"cancel": true, "shield": "magic", "time": 5}, "buff"),
	]
	_use_skills(data)
	var errs := SkillDB.errors
	var broken_ok := true
	for id in ["k_seven", "k_arrows", "k_end_dir", "k_only_dir", "k_unknown", "k_empty", "k_passive"]:
		broken_ok = broken_ok and SkillDB.has(id) and not SkillDB.skill(id).has_command()
	_check(errs.size() == 8 and _reports(errs, "技能 'k_seven' 的 command 一共最多 6 步") and _reports(errs, "技能 'k_arrows' 的 command 的方向最多 4 个")
		and _reports(errs, "技能 'k_end_dir' 的 command 的最后一步要是按键") and _reports(errs, "技能 'k_only_dir' 的 command 的最后一步要是按键")
		and _reports(errs, "技能 'k_unknown' 的 command 的方向只能是 ← ↑ → ↓, 按键只能是 [\"attack\", \"jump\", \"heavy_attack\"] / skill_1 ~ skill_6")
		and _reports(errs, "技能 'k_empty' 的 command 至少要有一个方向") and _reports(errs, "技能 'k_dup_b' 的指令 'heavy_attack' 和技能 'k_dup_a' 的重复了")
		and _reports(errs, "技能 'k_passive': 被动技能放不出来, 不能配指令") and broken_ok and not SkillDB.skill("k_cancel_passive").free_cancel,
		"SORCERESS CONFIG: a broken key sequence is reported like a broken arrow command - over 6 steps, over 4 arrows in one part, ending in a direction, an unknown key, an empty step, a duplicate, one on a passive - and leaves the skill without one; \"cancel\" on a passive is ignored like every active-only field  [%s]" % str(errs))
	_check(SkillDB.skill("k_jump").command_steps == PackedStringArray(["jump"]) and SkillDB.skill("k_mixed").command_steps == PackedStringArray(["heavy_attack", "move_right", "attack"])
		and SkillDB.skill("k_mixed").command_dirs == PackedStringArray(["move_right"]) and SkillDB.skill("k_mixed").command_key == "attack"
		and SkillDB.skill("k_six").command_steps == PackedStringArray(["attack", "jump", "attack", "jump", "attack", "heavy_attack"])
		and SkillDB.skill("k_dup_a").has_command() and SkillDB.skill("k_dup_b").command_key == "heavy_attack" and SkillDB.skill("k_cancel_buff").free_cancel,
		"SORCERESS CONFIG: ...while a bare key, a key followed by arrows and a key, a six-step sequence and both of a duplicate pair are kept; \"cancel\" on a buff is kept")
	SkillDB._reset()
	SkillDB.ensure_loaded()

	# ---- 范围的分档: 普通攻击的范围是量出来的(地面连击第一段的判定伸到脚底前面多远), 一档是它的几倍以内
	_check(SkillDB.range_tiers() == ["small", "medium", "medium_large", "large", "huge"] and SkillDB.range_name("medium_large") == "Medium-Large" and SkillDB.range_name("huge") == "Huge"
		and SkillDB.range_name("nope") == "" and is_equal_approx(SkillDB.basic_reach(), 235.0),
		"SORCERESS CONFIG: ranges lists its tiers from small to huge (huge = the whole screen); the basic attack's reach is measured - 16 + 219 = 235 px")
	_check(SkillDB.range_tier_of(235.0) == "small" and SkillDB.range_tier_of(352.5) == "small" and SkillDB.range_tier_of(352.6) == "medium" and SkillDB.range_tier_of(587.5) == "medium"
		and SkillDB.range_tier_of(700.0) == "medium_large" and SkillDB.range_tier_of(940.0) == "medium_large" and SkillDB.range_tier_of(1645.0) == "large" and SkillDB.range_tier_of(1646.0) == "",
		"SORCERESS CONFIG: a reach falls in the first tier whose cap (1.5 / 2.5 / 4 / 7 times the basic reach) takes it; beyond the last cap it is in none (huge is not a distance)")
	_check(is_equal_approx(SkillDB.skill_reach(heavy), 262.0) and is_equal_approx(SkillDB.skill_reach(fire), 329.0) and is_equal_approx(SkillDB.skill_reach(ice), 510.0)
		and is_equal_approx(SkillDB.skill_reach(thunder), 506.0) and is_equal_approx(SkillDB.skill_reach(rift), 664.0) and SkillDB.skill_reach(shield) == 0.0
		and SkillDB.skill_reach(SkillDB.skill("phantom_double")) == 0.0,
		"SORCERESS CONFIG: a skill's reach is its farthest hit - a strike's ground area (Heavy Strike 262, Thunder Strike 330 + 176), a shot's range plus its box (Fireball 274 + 55), a field's reach plus its radius (Void Rift 384 + 280), the farthest of three pillars (Ice Blades 400 + 110); a summon is not measured (Phantom Double 0)")
	_check(heavy.range_tier == "small" and fire.range_tier == "small" and ice.range_tier == "medium" and thunder.range_tier == "medium" and rift.range_tier == "medium_large"
		and shield.range_tier == "" and SkillDB.skill("rising_slash").range_tier == "" and SkillDB.errors.is_empty(),
		"SORCERESS CONFIG: the six spells declare Small / Small / Medium / Medium / Medium-Large / none for the buff, and the measured reaches agree")

	# ---- 档位写错了: 量出来不是这一档 / 不是表里的一档 / 增益写了 / 配置没写 ranges; 分档自己写坏了
	data = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	data["skills"] = [
		probe.call("r_short", [0, 0], {"command": "jump", "range": "medium"}),
		probe.call("r_unknown", [1, 0], {"range": "vast"}),
		probe.call("r_buff", [2, 0], {"range": "small", "shield": "magic", "time": 5}, "buff"),
		probe.call("r_huge", [3, 0], {"range": "huge"}),
		# 带召唤段的技能也能写 range: 召唤物不量(它没有 box), 量的是别的段
		probe.call("r_summon", [4, 0], {"range": "small", "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10},
			{"kind": "summon", "from": 0.3, "monster": "shadow_clone", "time": 5, "max": 1, "hp": 1}]}),
	]
	_use_skills(data)
	errs = SkillDB.errors
	_check(errs.size() == 3 and _reports(errs, "技能 'r_short' 的 range 'medium' 判定段量出来是 'small'(最远 50 像素 = 普通攻击范围的 0.2 倍), 当没写")
		and _reports(errs, "技能 'r_unknown' 的 range 'vast' 不是 ranges 里的一档(可以用的是 [\"small\", \"medium\", \"medium_large\", \"large\", \"huge\"]), 当没写")
		and _reports(errs, "技能 'r_buff' 里有不认识的字段 'range'") and SkillDB.skill("r_short").range_tier == "" and SkillDB.skill("r_unknown").range_tier == ""
		and SkillDB.skill("r_huge").range_tier == "huge",
		"SORCERESS CONFIG: a tier that is not the one measured, an unknown tier id and a tier on a buff are each reported and dropped; the huge tier is not measured  [%s]" % str(errs))
	_check(SkillDB.skill("r_summon").range_tier == "small" and is_equal_approx(SkillDB.skill_reach(SkillDB.skill("r_summon")), 50.0),
		"SORCERESS CONFIG: a skill with a summon segment may declare a range - the summon is left out of the measurement (it has no box to measure), the strike is not (50 px = small), and nothing is reported")
	_use_skills({"basic": {"ground": [{}], "air": {}}, "skills": [probe.call("r_no_table", [0, 0], {"range": "small"})]})
	var no_table := SkillDB.errors
	_use_skills({"ranges": [{"id": "a", "name": "A", "up_to": 3}, {"id": "b", "name": "B", "up_to": 2}], "basic": {"ground": [{}], "air": {}}, "skills": [probe.call("r_any", [0, 0], {})]})
	var unsorted := SkillDB.errors
	_use_skills({"ranges": [{"id": "a", "name": "A", "up_to": 3}, {"id": "a", "name": "Again", "up_to": 5}, {"id": "c", "name": "C"}, {"id": "d", "name": "D", "screen": "yes"}, 5], "basic": {"ground": [{}], "air": {}}, "skills": [probe.call("r_any", [0, 0], {})]})
	var junk := SkillDB.errors
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(no_table.size() == 1 and _reports(no_table, "技能 'r_no_table' 的 range 'small' 配置里没有写 ranges(范围的分档), 当没写")
		and _reports(unsorted, "ranges 要从小到大: 'b' 的 up_to(2) 不比 'a' 的(3)大")
		and _reports(junk, "ranges 里的 id 'a' 重复了") and _reports(junk, "ranges 里 'c' 的 up_to 要是 > 0 的数(最远是普通攻击范围的几倍以内), 要不就写 \"screen\": true")
		and _reports(junk, "ranges 里 'd' 的 screen 只能是 true / false(全屏的那一档): 'yes'") and _reports(junk, "ranges 里的一项不是一个对象: 5"),
		"SORCERESS CONFIG: a tier on a skill when the table has no ranges, a table out of order, a duplicate id, a tier with neither a cap nor \"screen\": true, a screen flag that is no flag and junk in the table are all reported  [%s / %s / %s]" % [str(no_table), str(unsorted), str(junk)])

	# ---- 属性自带的附加效果(character.json 的 combat.element.effects)
	var fire_effect := CharacterDB.element_effect(AttackDef.Element.FIRE)
	var ice_effect := CharacterDB.element_effect(AttackDef.Element.ICE)
	_check(fire_effect.get("ails", []) == [{"kind": "burn", "chance": 20.0, "time": 3.0, "damage": 6.0}] and is_equal_approx(float(fire_effect.get("pierce", -1.0)), 0.0)
		and is_equal_approx(float(fire_effect.get("burn_crit", -1.0)), 10.0) and is_equal_approx(CharacterDB.burn_crit(), 10.0),
		"SORCERESS CONFIG: Fire - 20% Burn for 3 s at 6% of the attack a second, and +10 critical against a burning target")
	_check(ice_effect.get("ails", []).size() == 2 and str(ice_effect["ails"][0]["kind"]) == "frost" and float(ice_effect["ails"][0]["chance"]) == 30.0
		and float(ice_effect["ails"][0]["time"]) == 4.0 and not ice_effect["ails"][0].has("damage")
		and str(ice_effect["ails"][1]["kind"]) == "freeze" and float(ice_effect["ails"][1]["chance"]) == 5.0 and float(ice_effect["ails"][1]["time"]) == 1.5,
		"SORCERESS CONFIG: Ice - 30% Frost for 4 s, and besides (\"also\") a small 5% chance to be Frozen for 1.5 s")
	var light_effect := CharacterDB.element_effect(AttackDef.Element.LIGHT)
	var dark_effect := CharacterDB.element_effect(AttackDef.Element.DARK)
	_check(light_effect.get("ails", []) == [{"kind": "stun", "chance": 10.0, "time": 1.0}] and float(light_effect.get("pierce", -1.0)) == 0.0
		and dark_effect.get("ails", [{}]).is_empty() and is_equal_approx(float(dark_effect.get("pierce", -1.0)), 10.0) and CharacterDB.element_effect(AttackDef.Element.NONE).is_empty(),
		"SORCERESS CONFIG: Light - 10% Stun for 1 s; Dark - a 10% chance to pierce a magic shield; an attack without an element has nothing")
	CharacterDB._reset()
	CharacterDB._parse({"combat": {"element": {"divisor": 220, "effects": {
		"fire": {"ailment": "nope", "chance": 50, "time": 3, "damage": 6},
		"ice": {"ailment": "burn", "chance": 50, "time": 0, "damage": 6},
		"light": {"ailment": "burn", "chance": 50, "time": 3},
		"dark": {"pierce": 150},
		"wind": {"pierce": 10},
	}}}})
	CharacterDB._loaded = true
	var bad := CharacterDB.errors
	var none := CharacterDB.element_effect(AttackDef.Element.DARK).is_empty() and CharacterDB.element_effect(AttackDef.Element.ICE).is_empty()
	CharacterDB._reset()
	CharacterDB._parse({"combat": {"element": {"effects": {"fire": {}, "ice": {"also": 5}}}}})
	CharacterDB._loaded = true
	var bare := CharacterDB.errors
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	_check(str(bad).count("combat.element.effects") == 5 and _reports(bad, "combat.element.effects.fire 的 ailment: 异常状态 'nope' 在 ailments.json 里不存在")
		and _reports(bad, "combat.element.effects.ice.time 要 > 0") and _reports(bad, "combat.element.effects.light 的 ailment: 持续伤害类('burn')的异常要写 damage")
		and _reports(bad, "combat.element.effects.dark.pierce 要 <= 100") and _reports(bad, "combat.element.effects 里有不认识的字段 'wind'") and none,
		"SORCERESS CONFIG: an element effect is checked against the ailment table - an unknown ailment, a time of 0, a damage-over-time ailment without its damage, a pierce over 100, an element that does not exist: each reported, none kept  [%s]" % str(bad))
	_check(str(bare).count("combat.element.effects") == 2 and _reports(bare, "combat.element.effects.fire 什么都没写") and _reports(bare, "combat.element.effects.ice.also 不是一个对象")
		and CharacterDB.errors.is_empty() and is_equal_approx(CharacterDB.burn_crit(), 10.0),
		"SORCERESS CONFIG: a block that says nothing and a broken \"also\" are reported; the real table loads again  [%s]" % str(bare))

	# ---- 霜冻: 新的一种异常状态(减速类), 挂着的时候按 stats 减属性; 不是控制, 被魔法护盾挡着的那一下上不了
	var frost := AilmentDB.ailment("frost")
	_check(AilmentDB.TYPE_IDS == ["dot", "stun", "freeze", "root", "slow", "sleep", "petrify", "confuse", "blind", "curse", "armor_break"] and AilmentDef.Type.SLOW == 4
		and frost.type == AilmentDef.Type.SLOW
		and frost.stats == {"move_speed": -30.0, "attack_speed": -30.0} and not frost.controls() and not frost.stops() and frost.warded_blocks() and frost.color == Color("bfe9ff")
		and AilmentDB.ailment("burn").stats.is_empty(),
		"SORCERESS CONFIG: slow is a fifth ailment type (six more came with task 83) - Frost slows movement and attacks by 30; it is no control (no stun; super armor and airborne targets take it) but a magic shield wards it off like one")
	_check(AilmentDB.ailment("stun").warded_blocks() and AilmentDB.ailment("freeze").warded_blocks() and AilmentDB.ailment("root").warded_blocks()
		and not AilmentDB.ailment("burn").warded_blocks() and not AilmentDB.ailment("poison").warded_blocks(),
		"SORCERESS CONFIG: ...the three control ailments are warded off too, damage over time never is")
	AilmentDB._reset()
	AilmentDB._parse({"ailments": [
		{"id": "bare", "name": "Bare", "type": "slow"},
		{"id": "luck", "name": "Luck", "type": "slow", "stats": {"luck": -5, "move_speed": "fast", "atk": -2}},
		{"id": "hot", "name": "Hot", "type": "dot", "stats": {"move_speed": -5}},
	]})
	AilmentDB._loaded = true
	var slow_bad := AilmentDB.errors
	var kept_stats: Dictionary = AilmentDB.ailment("luck").stats
	AilmentDB._reset()
	AilmentDB.ensure_loaded()
	_check(slow_bad.size() == 4 and _reports(slow_bad, "异常状态 'bare': 减速类(type slow)的异常要写 stats") and _reports(slow_bad, "异常状态 'luck' 的 stats 里有不认识的属性 'luck'")
		and _reports(slow_bad, "异常状态 'luck' 的 stats.move_speed 要是一个数") and _reports(slow_bad, "异常状态 'hot': 只有减速类(type slow) / 诅咒(type curse) / 失明(type blind) / 石化(type petrify)的异常才写 stats")
		and kept_stats == {"atk": -2.0} and AilmentDB.errors.is_empty() and AilmentDB.ids().size() == 14,
		"SORCERESS CONFIG: a slow without stats, an unknown stat key, a value that is no number, stats on another type: each reported; the good keys are kept  [%s]" % str(slow_bad))

	# ---- 判定段上的 pull / visual
	var h := SkillDB.attack(heavy, 1)
	var f := SkillDB.attack(fire, 1)
	var r := SkillDB.attack(rift, 3)
	var first := SkillDB.attack(ice, 1)
	_check(h.visual.get("kind", "") == "scene" and h.visual.get("path", "") == SORCERESS_FX + "heavy_strike.tscn" and h.visual.get("offset") == Vector2(0.0, -120.0)
		and h.visual.get("anchor") == "center" and f.visual.get("path", "") == SORCERESS_FX + "fireball.tscn" and f.visual.get("anchor") == "center"
		and r.visual.get("path", "") == SORCERESS_FX + "void_rift.tscn" and r.visual.get("anchor") == "bottom" and r.visual.get("scale") == Vector2(1.27, 1.27),
		"SORCERESS CONFIG: a hit segment may carry its own look - a scene here, with an offset (the heavy strike's burst) or a scale (the rift's); strikes and shots anchor it at the centre, a field at the ground")
	_check(is_equal_approx(r.pull, 1100.0) and is_equal_approx(h.pull, 0.0) and is_equal_approx(f.pull, 0.0) and SkillDB.attack(SkillDB.skill("rising_slash"), 1).visual.is_empty()
		and first.visual.get("path", "") == SORCERESS_FX + "ice_pillar.tscn" and is_equal_approx(first.visual.get("scale", Vector2.ZERO).x, 0.7)
		and is_equal_approx(first.segments[1].visual.get("scale", Vector2.ZERO).x, 1.2) and first.segments[0].pull == 0.0,
		"SORCERESS CONFIG: a field's pull reaches the attack it builds (Void Rift 1100 px/s); other segments carry no pull and other skills carry no look; Ice Blades' three pillars carry the same scene at 0.7 / 0.95 / 1.2")
	_check(SkillDB.errors.is_empty() and CharacterDB.errors.is_empty() and AilmentDB.errors.is_empty() and SkillDB.ids() == real_ids,
		"SORCERESS CONFIG: the real tables are back after the broken ones, without errors")
	# 七个场景各是哪一种样子(SkillFx.look): 场景文件名 -> 样子(场景里挂着什么见 _test_skill_fx_config)
	var scenes_ok := true
	for file: String in SORCERESS_LOOKS:
		var path := SORCERESS_FX + file + ".tscn"
		var made: Node = (load(path) as PackedScene).instantiate() if ResourceLoader.exists(path) else null
		scenes_ok = scenes_ok and made is SkillFx and (made as SkillFx).look == SORCERESS_LOOKS[file]
		if made != null:
			made.free()
	_check(scenes_ok, "SORCERESS CONFIG: the seven effect scenes exist and each one's root is a SkillFx of its look")

## 搓招的规则(任务 66): 重击键、x x y / x y y 这种按键序列、对上了一半先等一步、不用学强制就能取消普攻、取最长的、没学 / 锁了 / 冷却中的、改键
func _test_sorceress_commands() -> void:
	var main := await _spawn_sorceress()
	_pacify(main)
	var player := _player(main)
	var book := player.skills
	player.mp_regen = 0.0
	var casts: Array = []
	player.skill_cast.connect(func(def: SkillDef, _rank: int, _healed: int) -> void: casts.append(def.id))
	var idle := func() -> bool: return player.state != Entity.State.ATTACK
	var fresh := func() -> void:
		casts.clear()
		book._cooldowns.clear()
		player._sigils.clear()   # 带着纹章技能要多花 MP: 每一段都从没有纹章开始
		player.mp = float(player.max_mp)
	var MAGIC: int = CharacterDB.Shield.MAGIC
	# 退回初始快捷技能，再测没有学会指令时的重击。
	var removed := book.slot_skill(0) == "fire_ball" and book.forget("fire_ball") and book.set_slot(0, "")
	player.mp_regen = 0.0
	_check(removed and player.class_id == "sorceress" and book.rank("heavy_strike") == 1 and not book.is_learned("fire_ball") and not book.is_learned("ice_blades")
		and Settings.primary_key("heavy_attack") == KEY_U, "COMMAND KEY: a new sorceress starts with Heavy Strike at rank 1 (granted) and the heavy attack on U")
	await _command(["move_right"], "skill_1")
	await _tap("heavy_attack")
	_check(casts == ["heavy_strike"] and player.state == Entity.State.ATTACK and player._segments[0].skill == "heavy_strike" and player.mp == float(player.max_mp - 5),
		"COMMAND KEY: a command not learned casts nothing; the heavy key tapped on its own casts Heavy Strike as a command (6 MP, 1 back)  [mp %s / %s]" % [player.mp, player.max_mp])
	await _until(idle, 60)
	_learn_sorceress(player)
	player.mp_regen = 0.0

	# ---- x x y: 两下普攻接重击键 = 火球术, 从普攻里接出来(不用学强制)
	await fresh.call()
	await _tap("attack")
	await _tap("attack")
	await _tap("heavy_attack")
	var came := await _until(func() -> bool: return not casts.is_empty(), 40)
	_check(came and casts == ["fire_ball"] and not book.is_forced("fire_ball") and player._combo_step == -1 and player._segments.size() == 1
		and player._segments[0].kind == AttackDef.Kind.SHOT and player.mp == float(player.max_mp - 8),
		"COMMAND KEY: x x y - two attack taps and the heavy key cast Fireball out of the basic combo with no Force skill learned (\"cancel\": true; 10 MP, 2 back)")
	await _until(idle, 60)
	await _clear_field(main)

	# ---- x y y: 普攻、重击 = 重击对上了一半(也是冰刃的开头), 先等一步; 接着再按一下重击 = 冰刃
	await fresh.call()
	await _tap("attack")
	await _tap("heavy_attack")
	await _step(1)
	var waiting: bool = casts.is_empty() and not player._pending.is_empty() and (player._pending["def"] as SkillDef).id == "heavy_strike"
	await _tap("heavy_attack")
	came = await _until(func() -> bool: return not casts.is_empty(), 40)
	_check(waiting and came and casts == ["ice_blades"], "COMMAND KEY: x y - the heavy key matches Heavy Strike but is also the start of Ice Blades, so it waits one step; a second heavy tap casts Ice Blades, not Heavy Strike")
	await _until(idle, 90)
	await _clear_field(main)

	# ---- x y 之后不再按: 过了 window(0.3 秒)重击放出来(那一刻还在普攻的一段里 = 到 cancel_from 接出来)
	await fresh.call()
	await _tap("attack")
	await _tap("heavy_attack")
	await _step(12)
	var held: bool = casts.is_empty()
	came = await _until(func() -> bool: return not casts.is_empty(), 30)
	_check(held and came and casts == ["heavy_strike"] and player._combo_step == -1 and player._segments[0].skill == "heavy_strike" and player.mp == float(player.max_mp - 5),
		"COMMAND KEY: x y and then nothing - once the 0.3 s window is over the waiting Heavy Strike comes out (cancelled out of the basic hit like a fresh heavy tap would be)")
	await _until(idle, 60)
	await _clear_field(main)

	# ---- x y 之后按了别的: 攻击键有自己的功能(接着打下一段普攻), 等着的作废; 点一下方向, 到时间时最近按的已经不是它, 也不放
	await fresh.call()
	await _tap("attack")
	await _tap("heavy_attack")
	await _tap("attack")
	await _step(40)
	_check(casts.is_empty() and player._pending.is_empty() and player._combo_step == 1, "COMMAND KEY: x y x - the attack key has a job of its own (the next basic hit) and drops the wait: no Heavy Strike")
	await _until(idle, 60)
	await _clear_field(main)
	await fresh.call()
	await _tap("attack")
	await _tap("heavy_attack")
	await _tap("move_right")
	await _step(40)
	_check(casts.is_empty() and player._pending.is_empty(), "COMMAND KEY: x y and then a direction - at the end of the window the last inputs no longer read as the command, so nothing comes out")
	await _until(idle, 60)
	await _clear_field(main)

	# ---- 冰刃冷却中: x y 的重击不必等(长的放不出来), 直接出重击(按下那一帧就放, 不等 window)
	await fresh.call()
	book.start_cooldown(SkillDB.skill("ice_blades"))
	await _tap("attack")
	await _tap("heavy_attack")
	# 普攻的一段里: 不等 window, 当场就当强制取消缓冲下来(到了 cancel_from 接出来——按下之后 13 帧左右, 等一步的话要 19 帧以后)
	var queued_now: bool = casts.is_empty() and player._pending.is_empty() and player._queued_skill != null and player._queued_skill.id == "heavy_strike"
	await _step(11)
	_check(queued_now and casts == ["heavy_strike"], "COMMAND KEY: x y while Ice Blades cools down - there is no longer command to wait for, the heavy key is Heavy Strike at once (queued as a cancel, not held for the window)")
	await _until(idle, 60)
	await _clear_field(main)

	# ---- 取最长的; 最长的那条放不出来时也不退而求其次
	await fresh.call()
	await _command(["move_right"], "skill_1")
	_check(casts == ["thunder_strike"], "COMMAND KEY: → + skill key 1 casts Thunder Strike")
	await _until(idle, 60)
	await _clear_field(main)
	await fresh.call()
	await _command(["move_left", "move_right", "move_right"], "skill_1")
	_check(casts == ["void_rift"], "COMMAND KEY: ← → → + skill key 1 casts Void Rift - of the commands that match, the longest wins")
	await _until(idle, 60)
	await _clear_field(main)
	await fresh.call()
	book.start_cooldown(SkillDB.skill("void_rift"))
	await _command(["move_left", "move_right", "move_right"], "skill_1")
	await _step(10)
	_check(casts.is_empty(), "COMMAND KEY: ...and when the longest one cannot come out (cooling down) the key does not fall back to the shorter one")
	await _until(idle, 30)
	await _clear_field(main)

	# ---- ↓ ↑ + 技能键2 = 魔法护盾
	await fresh.call()
	await _command(["move_down", "move_up"], "skill_2")
	_check(casts == ["magic_shield"] and player.has_shield(MAGIC) and int(player.shields[MAGIC]["amount"]) == 200,
		"COMMAND KEY: ↓ ↑ + skill key 2 casts Magic Shield - the player wears a magic shield of 200")
	await _until(idle, 60)

	# ---- 锁了指令的: 搓不出来, 重击键没有别的功能, 就是什么都不出
	await fresh.call()
	book.toggle_lock("heavy_strike")
	await _tap("heavy_attack")
	await _step(4)
	_check(casts.is_empty() and player.state != Entity.State.ATTACK and book.is_locked("heavy_strike") and book.is_learned("heavy_strike"), "COMMAND KEY: a skill whose command is locked (right-clicked in the skill window) cannot be tapped - the heavy key then does nothing at all (not even a basic attack)")
	book.toggle_lock("heavy_strike")

	# ---- 改键: 重击键换成 Z, 提示里的键帽和真的按键都跟着换
	await fresh.call()
	var swap: Dictionary = Settings.bind("heavy_attack", 0, KEY_Z)
	var caps: bool = swap == {"ok": true, "taken": ""} and SkillDB.action_key("heavy_attack") == "Z" and SkillDB.command_text(SkillDB.skill("fire_ball")) == "J + J + Z"
	await _tap_key(KEY_U, "u")
	await _step(4)
	var stale: bool = casts.is_empty()
	await _tap_key(KEY_Z, "z")
	came = await _until(func() -> bool: return not casts.is_empty(), 20)
	_check(caps and stale and came and casts == ["heavy_strike"], "COMMAND KEY: rebinding the heavy key (U -> Z) changes the key caps the tooltips show - and the command follows the new key: U casts nothing now, Z casts Heavy Strike")
	Settings.reset_keys()

	# ---- 等着的这一下到时间时放不出来了(MP 不够了): 不放
	await _until(idle, 60)
	await fresh.call()
	await _tap("attack")
	await _tap("heavy_attack")
	player.mp = 0.0
	var refused: Array = []
	player.skill_failed.connect(func(_def: SkillDef, why: String) -> void: refused.append(why))
	await _step(24)
	_check(casts.is_empty() and player._pending.is_empty() and refused == ["Not enough MP"], "COMMAND KEY: x y and the MP runs dry before the window is over - the waiting Heavy Strike comes out like a press that cannot pay: refused with Not enough MP, not cast")
	await _until(idle, 60)

	# ---- 换基础职业(SkillBook.set_base: 建角色选职业 / 读档的时候走): 原来那一档天生给的收回去, 新的那一档天生给的发下来
	var other := SkillBook.new()
	other.set_base("swordsman")
	other.set_class("blade_god")
	var godly: bool = other.rank("god_blade") == 1
	other.set_base("sorceress")
	_check(godly and other.class_id == "sorceress" and other.rank("heavy_strike") == 1 and not other.is_learned("god_blade"),
		"COMMAND KEY: switching the base class hands out the new class's granted skill (Heavy Strike) and takes back the old class's (God Blade is the Blade God's own)")
	await _drop(main)

## 属性自带的附加效果(任务 66): 火 = 灼烧 + 打灼烧中的目标加暴击率, 冰 = 霜冻(减速) + 小几率冻结, 光 = 眩晕, 暗 = 穿透魔法护盾;
## 人物这一边打出去的都自带(怪物的招写了 element_effects 的才自带, 任务 77, 见 _test_move_effects_rules); 段上自己写了同一种异常状态的不再掷; 霜冻并进人物和怪物的能力(怪物的攻速也认)
func _test_sorceress_elements() -> void:
	var kept := _element_effects().duplicate(true)
	var main := await _spawn_sorceress()
	_pacify(main)
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	player.global_position = _at(main, Vector2(300.0, 416.0))
	player.facing = 1
	player.mp_regen = 0.0
	await _step(3)
	var applied: Array = []
	battle.ailment_applied.connect(func(t: Entity, kind: String, _s: Entity) -> void: applied.append([t, kind]))
	# 一段用过的木桩和还开着的判定都清掉(放出去的近身判定在施放者顿帧的时候不走, 烈焰斩那一块的窗口还在: 后面放进去的木桩会被它打中), 下一段的判定只罩着它自己的那几只
	var sweep := func() -> void:
		applied.clear()
		for h in battle.hazards:
			h.queue_free()
		for e in battle.entities:
			if e is Monster:
				e.queue_free()
		await _step(2)
	# 几率改成 0 / 100, 结果是定的(真表里的几率不靠运气测)
	var forced := _set_effect_chance(AttackDef.Element.FIRE, "burn", 100.0) and _set_effect_chance(AttackDef.Element.ICE, "frost", 100.0)
	forced = forced and _set_effect_chance(AttackDef.Element.ICE, "freeze", 0.0) and _set_effect_chance(AttackDef.Element.LIGHT, "stun", 100.0)
	_element_effects()["dark"]["pierce"] = 0.0
	_element_effects()["fire"]["burn_crit"] = 100.0
	_check(forced, "ELEMENT EFFECT: setup - every ailment the four elements roll is in the config (their chances are set to 0 / 100 for this test)")

	# ---- 火: 人物的火属性攻击打中了, 掷火的附加效果: 灼烧(每秒掉施放者魔法攻击力的 6%: 100 的攻击力是 6, 半秒一跳 3), 报一声
	var fire := _aim(100.0, {"magic": true, "elements": [AttackDef.Element.FIRE]})
	var burned := _dummy(main, 100.0)
	var box := await _land_hit(main, player, burned, fire)
	var burn: Dictionary = _layer(burned, "burn")
	_check(box != null and burned.has_ailment("burn") and applied == [[burned, "burn"]] and int(burn.get("per_tick", -1)) == 3
		and float(burn.get("left", 0.0)) > 2.8 and float(burn.get("left", 0.0)) <= 3.0 and burned.hp == 5000 - _damage(player, burned, fire),
		"ELEMENT EFFECT: a Fire hit by the player rolls the element's own effect - Burn for 3 s (6%% of 100 magic attack a second = 3 a tick), announced once  [%s]" % str(applied))
	var plain_target := _dummy(main, 240.0)
	var plain_hit := _aim(240.0, {})
	var plain_hurt := _damage(player, plain_target, plain_hit)
	await _land_hit(main, player, plain_target, plain_hit)
	var proof := _dummy(main, 380.0)
	proof._base["ailment_resist"] = 200.0
	proof._refresh_stats()
	await _land_hit(main, player, proof, _aim(380.0, {"magic": true, "elements": [AttackDef.Element.FIRE]}))
	_check(plain_target.hp == 5000 - plain_hurt and not plain_target.has_ailment("burn") and proof.hp < 5000 and not proof.has_ailment("burn") and applied.size() == 1,
		"ELEMENT EFFECT: a hit without an element rolls nothing; the usual ailment rules still hold - a monster with 200 ailment resistance never burns, be the chance 100")
	var slash := SkillDB.skill("flame_slash")
	var own: Dictionary = slash.hits[0]["ailment"]
	var own_chance: SkillDef.Scaled = own["chance"]
	var zero := SkillDef.Scaled.new()
	own["chance"] = zero
	var cut := _dummy(main, 150.0)   # 烈焰斩够得着的地方
	box = await _land_hit(main, player, cut, SkillDB.attack(slash, 1))
	own["chance"] = own_chance
	_check(box != null and cut.hp < 5000 and not cut.has_ailment("burn"), "ELEMENT EFFECT: Flame Slash carries a Burn of its own - the element does not roll a second Burn of that kind (with the skill's own chance at 0 it never burns, the element's being 100)")
	await sweep.call()

	# ---- 打灼烧中的目标: 人物的任何一下(物理的普攻也算)暴击率 + burn_crit
	player.crit_rate = 0.0
	player.magic_crit_rate = 0.0
	var plain := _aim(100.0, {})
	var marked := _dummy(main, 100.0)
	marked.apply_ailment({"kind": "burn", "chance": 100.0, "time": 30.0, "damage": 0.0}, player)
	var full := marked.damage_taken(Hitbox.new(player, plain))
	var crit_full := marked.damage_taken(Hitbox.new(player, plain), true)
	box = await _land_hit(main, player, marked, plain)
	_check(box != null and crit_full > full and box.crits.has(marked) and marked.hp == 5000 - crit_full and not box.def.magic,
		"BURN CRIT: a physical hit of the player's on a burning target adds the element's burn_crit to its critical rate (100 here) - it crits for %d instead of %d" % [crit_full, full])
	var clean := _dummy(main, 240.0)
	box = await _land_hit(main, player, clean, _aim(240.0, {}))
	_check(box != null and not box.crits.has(clean) and clean.hp == 5000 - full, "BURN CRIT: the same hit on a target that is not burning does not crit (the player's rates are 0)")
	await sweep.call()

	# ---- 冰: 霜冻(移速 / 攻速 -30%), 不是控制; 冻结另有小几率; 到点了速度回来
	var ice := _aim(100.0, {"magic": true, "elements": [AttackDef.Element.ICE]})
	var chilled := _dummy(main, 100.0)
	var speed := chilled.move_speed
	box = await _land_hit(main, player, chilled, ice)
	_check(box != null and chilled.has_ailment("frost") and not chilled.has_ailment("freeze") and is_equal_approx(chilled.move_speed, speed * 0.7) and is_equal_approx(chilled.attack_speed, 0.7)
		and chilled._control == "" and not chilled.is_stunned() and applied == [[chilled, "frost"]] and float(_layer(chilled, "frost")["left"]) > 3.8,
		"ELEMENT EFFECT: an Ice hit chills - Frost for 4 s: the monster moves and attacks 30% slower; it is no control (nothing is stunned: only the hit's own flinch is on)")
	_set_effect_chance(AttackDef.Element.ICE, "freeze", 100.0)
	var frozen := _dummy(main, 240.0)
	box = await _land_hit(main, player, frozen, _aim(240.0, {"magic": true, "elements": [AttackDef.Element.ICE]}))
	_set_effect_chance(AttackDef.Element.ICE, "freeze", 0.0)
	_check(box != null and frozen._control == "freeze" and frozen.is_frozen() and frozen.has_ailment("frost"), "ELEMENT EFFECT: ...and when Freeze's small chance is met the target is frozen solid as well")
	var thawed := await _until(func() -> bool: return not chilled.has_ailment("frost"), 300)
	_check(thawed and is_equal_approx(chilled.move_speed, speed) and is_equal_approx(chilled.attack_speed, 1.0), "ELEMENT EFFECT: when the Frost is over the monster is back to its own speed")
	await sweep.call()
	# 出手用的那份动作: 没中霜冻的怪用的就是它自己那一份(表里的拷贝, 不另外再拷); 中了的按攻速压出一份新的——两段普攻的怪两段都压
	var spawn := func(id: String) -> Monster:
		var m := _spawn_monster(main, id, Vector2(300.0, 416.0))
		m.max_hp = 5000
		m.hp = 5000
		return m
	var plain_fighter: Monster = spawn.call("blade_slime")
	plain_fighter.ai_enabled = true
	var plain_swung := await _until(func() -> bool: return plain_fighter.state == Entity.State.ATTACK, 150)
	var own_move: bool = plain_swung and plain_fighter.attack_def == plain_fighter.attack and is_equal_approx(plain_fighter.attack_def.speed, 1.0)
	plain_fighter.ai_enabled = false
	await sweep.call()
	var fighter: Monster = spawn.call("blade_slime")
	fighter.apply_ailment({"kind": "frost", "chance": 100.0, "time": 8.0}, player)
	fighter.ai_enabled = true
	var swung := await _until(func() -> bool: return fighter.state == Entity.State.ATTACK, 150)
	var mine: AttackDef = fighter.attack_def if swung else null
	var squeezed: bool = mine != null and mine != fighter.attack and is_equal_approx(fighter.attack.duration, 0.7) and is_equal_approx(mine.duration, 0.7 / 0.7)
	squeezed = squeezed and is_equal_approx(mine.active_from, fighter.attack.active_from / 0.7) and is_equal_approx(mine.active_to, fighter.attack.active_to / 0.7)
	squeezed = squeezed and is_equal_approx(mine.speed, 0.7) and is_equal_approx(mine.lunge, fighter.attack.lunge * 0.7) and mine.segments.size() == fighter.attack.segments.size() and fighter.attack.segments.size() == 1
	for i in (mine.segments.size() if mine != null else 0):
		var was: AttackDef = fighter.attack.segments[i]
		var now: AttackDef = mine.segments[i]
		squeezed = squeezed and is_equal_approx(now.active_from, was.active_from / 0.7) and is_equal_approx(now.active_to, was.active_to / 0.7) and is_equal_approx(now.speed, 0.7)
	_check(own_move, "ELEMENT EFFECT: a monster that is not slowed swings its own move as it is - no copy, speed 1")
	_check(squeezed and is_equal_approx(fighter.attack.speed, 1.0) and is_equal_approx(fighter.attack.duration, 0.7) and is_equal_approx(fighter.attack.segments[0].active_to, 0.44),
		"ELEMENT EFFECT: a chilled monster swings slower - its two-hit basic attack goes out as a copy stretched by attack speed 0.7 (0.70 s to 1.00 s: both strike windows with it, the lunge shorter); its own move is untouched")
	fighter.ai_enabled = false
	await sweep.call()
	player.hp = player.max_hp

	# 人物中了霜冻(怪的冰属性招上写的): 移速 x 0.7、攻速少 30 个点, 普攻的动作跟着拉长; 霸体挡不住它(不是控制); 身上的状态里列出来
	var walk := player.move_speed
	var quick := player.attack_speed
	player.super_armor = true
	var took := player.apply_ailment({"kind": "frost", "chance": 100.0, "time": 5.0}, player)
	var names: Array = player.statuses().map(func(s: Dictionary) -> String: return str(s["name"]))
	_check(took and player.has_ailment("frost") and is_equal_approx(player.move_speed, walk - CharacterDB.move_speed() * 0.3) and is_equal_approx(player.attack_speed, quick - 0.3)
		and is_equal_approx(player.basic_combo[0].duration, SkillDB.style("sorceress").ground[0].duration / (quick - 0.3)) and not player.is_disabled() and names.has("Frost"),
		"ELEMENT EFFECT: Frost on the player - 30% slower, 30 points less attack speed, the basic attacks stretch with it; super armor does not keep it out, and it is listed among the statuses")
	player.super_armor = false
	player.cure_ailments("frost")
	_check(is_equal_approx(player.move_speed, walk) and is_equal_approx(player.attack_speed, quick), "ELEMENT EFFECT: ...curing it puts the player's speeds back")

	# ---- 光: 眩晕; 霸体的不上控制, 霜冻照样上
	var light := _aim(100.0, {"magic": true, "elements": [AttackDef.Element.LIGHT]})
	var zapped := _dummy(main, 100.0)
	box = await _land_hit(main, player, zapped, light)
	_check(box != null and zapped._control == "stun" and zapped.is_stunned() and applied == [[zapped, "stun"]], "ELEMENT EFFECT: a Light hit may stun - here it does")
	var armored := _dummy(main, 240.0)
	armored.super_armor = true
	box = await _land_hit(main, player, armored, _aim(240.0, {"magic": true, "elements": [AttackDef.Element.LIGHT]}))
	var stunned: bool = armored._control == "stun"
	box = await _land_hit(main, player, armored, _aim(240.0, {"magic": true, "elements": [AttackDef.Element.ICE]}))
	_check(box != null and not stunned and armored.hp < 5000 and armored.has_ailment("frost") and applied == [[zapped, "stun"], [armored, "frost"]],
		"ELEMENT EFFECT: a super-armored monster cannot be stunned (a control) but takes the Frost - it is no control")
	await sweep.call()

	# ---- 暗: 掷中了穿透, 这一下整个无视魔法护盾——不掉盾值、照常有受击反应、它带的减益照上; 没掷中和普通魔法那一下一样被盾吸收
	var stab := _aim(100.0, {"magic": true, "elements": [AttackDef.Element.DARK], "stun": 0.3, "debuff": {"name": "Probe Slow", "time": 3.0, "stats": {"move_speed": -50.0}}})
	var warded := _dummy(main, 100.0)
	warded.gain_shield(CharacterDB.Shield.MAGIC, 30.0, 1000)
	var through := warded.damage_taken(Hitbox.new(player, stab))
	box = await _land_hit(main, player, warded, stab)
	_check(box != null and through > 0 and warded.hp == 5000 and int(_shield_stat(warded, CharacterDB.Shield.MAGIC, "amount")) == 1000 - through
		and warded.state == Entity.State.IDLE and not warded.debuffs.has("Probe Slow"), "PIERCE: without the roll a Dark hit is absorbed by a magic shield like any magic hit - no HP lost, no flinch, no debuff")
	_element_effects()["dark"]["pierce"] = 100.0
	box = await _land_hit(main, player, warded, stab)
	_check(box != null and warded.hp == 5000 - through and int(_shield_stat(warded, CharacterDB.Shield.MAGIC, "amount")) == 1000 - through
		and warded.state == Entity.State.HURT and warded.debuffs.has("Probe Slow") and warded.has_shield(CharacterDB.Shield.MAGIC),
		"PIERCE: with the roll made the hit goes straight through the magic shield - full HP damage, the shield's amount untouched, the target flinches and takes the debuff; the shield itself stays")
	box = await _land_hit(main, player, warded, _aim(100.0, {"magic": true, "elements": [AttackDef.Element.ICE]}))
	_check(box != null and not warded.has_ailment("frost"), "ELEMENT EFFECT: a hit a magic shield is holding off cannot chill either (Frost is warded off like a control)")
	await sweep.call()

	# ---- 没写开关的招照旧只管人物这一边(任务 77: 怪的招写了 element_effects 才自带, 见 _test_move_effects_rules): 怪的火属性攻击不掷附加效果; 怪打灼烧中的人物, 暴击率不加
	var bully := _spawn_monster(main, "slime", Vector2(200.0, 416.0))   # 人物左边 100 像素, 朝右打: 判定正好罩着人物
	bully.max_hp = 5000
	bully.hp = 5000
	bully.crit_rate = 0.0
	bully.magic_crit_rate = 0.0
	bully.facing = 1
	player.apply_ailment({"kind": "burn", "chance": 100.0, "time": 30.0, "damage": 0.0}, player)
	box = await _land_hit(main, bully, player, _aim(100.0, {"magic": true, "elements": [AttackDef.Element.FIRE]}))
	_check(box != null and not box.crits.has(player) and applied.is_empty() and player.has_ailment("burn"),
		"ELEMENT EFFECT: ...the player's side rolls element effects on its own - a monster's Fire hit carries none unless its move says so (task 77): nobody burns by the element here, and a monster hitting a burning player gets no critical bonus")
	_restore_element_effects(kept)
	_check(is_equal_approx(CharacterDB.burn_crit(), 10.0) and float(CharacterDB.element_effect(AttackDef.Element.DARK)["pierce"]) == 10.0
		and float(CharacterDB.element_effect(AttackDef.Element.FIRE)["ails"][0]["chance"]) == 20.0, "ELEMENT EFFECT: the real element effects are back afterwards")
	await _drop(main)

## 六个技能各自的规则(任务 66): 重击击倒(霸体的不倒)、火球是打中就没的飞行物、冰刃三根由近及远由小及大、雷击打前方的圆、空间裂缝吸人、魔法护盾;
## 判定段自己的画面挂在放出去的东西上; 怪物表里的判定段也能写 pull / visual
func _test_sorceress_skills() -> void:
	var pair := await _spawn_witch()
	var main: Node2D = pair[0]
	var player: Player = pair[1]
	var battle: BattleSpace = main.get_node("Battle")
	var MAGIC: int = CharacterDB.Shield.MAGIC
	var idle := func() -> bool: return player.state != Entity.State.ATTACK
	var heavy := SkillDB.skill("heavy_strike")
	var h := SkillDB.attack(heavy, 1)

	# ---- 重击: 魔法伤害的一下, 当场击倒(不击飞); 霸体的只掉血
	_check(h.magic and h.elements.is_empty() and h.kind == AttackDef.Kind.MELEE and h.area != null and h.area.shape == HitArea.Shape.CIRCLE
		and h.area.offset == Vector2(131.0, 0.0) and h.area.size == Vector2(131.0, 131.0) and is_equal_approx(h.down, 1.2) and is_equal_approx(h.launch, 0.0) and h.damage == 140,
		"HEAVY STRIKE: one magic strike without an element - a circle of radius 131 about a point 131 px ahead, 140% damage, it knocks down (down 1.2 s, no launch)")
	var fallen := _dummy(main, 150.0)
	var hurt := _damage(player, fallen, h)
	await _cast_now(main, h)
	var went_down := await _until(func() -> bool: return fallen.state == Entity.State.DOWN, 40)
	_check(went_down and fallen.hp == 5000 - hurt and fallen.height == 0.0, "HEAVY STRIKE: a monster in the circle loses %d HP and is knocked down on the spot (it is not launched)" % hurt)
	var tough := _dummy(main, 150.0)
	tough.super_armor = true
	await _until(idle, 90)
	var tough_hurt := _damage(player, tough, h)
	await _cast_now(main, SkillDB.attack(heavy, 1))
	_check(tough.hp == 5000 - tough_hurt and tough.state == Entity.State.IDLE and tough.hurt_timer == 0.0, "HEAVY STRIKE: a super-armored monster loses the HP but keeps its feet")
	await _until(idle, 90)
	await _clear_field(main)

	# ---- 火球术: 飞行物带着自己的画面飞, 不穿透(打中一个就没), 打中的地方炸一下; 前面什么都没有时飞满射程就没
	var fire := SkillDB.skill("fire_ball")
	var side_a := _dummy(main, 200.0)
	var side_b := _dummy(main, 210.0)
	await _cast_now(main, SkillDB.attack(fire, 1))
	var flying := await _until(func() -> bool: return not battle.hazards.is_empty() and battle.hazards[0] is Projectile, 20)
	var shot: Projectile = battle.hazards[0] if flying else null
	_check(flying and shot.def.pierce == false and shot.shows_visual() and _fx_looks(shot) == PackedStringArray(["fireball"]) and shot.get_parent() == _room(main).world
		and shot._visual.position.is_equal_approx(Vector2(0.0, -77.0)) and not shot.draws_placeholder(),
		"FIREBALL: the shot wears its own look - the fireball scene at the centre of its hit box - instead of the drawn dot (the placeholder is not drawn under the look), flying in the room's World")
	var gone := false
	var fading := false
	if shot != null:
		gone = await _until_freed(shot, 60)
		fading = _fx_looks(main).has("fireball")   # 飞行物没了的那一刻: 它的画面被放开在原地, 正收尾
	var hurt_count := int(side_a.hp < 5000) + int(side_b.hp < 5000)
	_check(gone and fading and hurt_count == 1 and _fx_looks(main.get_node("FX")).has("explosion"),
		"FIREBALL: it is spent on the first monster it hits (one of two standing together), the blast effect plays where it hit, and the shot's own look is left behind to fade instead of vanishing with it")
	await _until(idle, 60)
	await _clear_field(main)
	var quiet := await _until(func() -> bool: return not _fx_looks(main).has("explosion") and not _fx_looks(main).has("fireball"), 90)
	var hits := [0]
	var count := func(_a: Entity, _t: Entity, _b: Hitbox, _d: int) -> void: hits[0] += 1
	battle.hit_landed.connect(count)
	await _cast_now(main, SkillDB.attack(fire, 1))
	var spent := await _until(func() -> bool: return not battle.hazards.is_empty() and battle.hazards[0] is Projectile, 20)
	if spent:
		spent = await _until(func() -> bool: return battle.hazards.is_empty(), 60)
	battle.hit_landed.disconnect(count)
	var look_gone := await _until(func() -> bool: return not _fx_looks(main).has("fireball"), 60)
	_check(quiet and spent and look_gone and hits[0] == 0 and not _fx_looks(main).has("explosion"),
		"FIREBALL: with the way clear it flies its 274 px range and is gone - no blast, nothing hit, and the look it dropped fades out")

	# ---- 冰刃: 三根冰柱由近及远、由小及大, 一根接一根(110 / 240 / 400 像素处, 半径 66 / 88 / 110), 各自罩着的那只怪挨一下, 外面的不挨
	var pillars: Array = []
	# 近身判定放下之后窗口很短(还让施放者顿帧), 等三根都出来的时候头两根的节点已经没了: 放出来的那一刻就把它记下来
	var seen := func(a: Entity, box: Hitbox) -> void:
		if a == player:
			var s: Strike = box.carrier
			pillars.append({"ahead": s.def.area.offset.x, "radius": s.def.area.size.x, "at": s._visual.position.x if s._visual != null else -1.0,
				"shows": s.shows_visual(), "looks": _fx_looks(s),
				"scale": (s._visual.get_child(0) as Node2D).scale.x if s._visual != null and s._visual.get_child_count() > 0 else -1.0})
	battle.attack_active.connect(seen)
	var near := _dummy(main, 110.0)
	var middle := _dummy(main, 240.0)
	var far := _dummy(main, 400.0)
	var outside := _dummy(main, 600.0)
	await _cast_now(main, SkillDB.attack(SkillDB.skill("ice_blades"), 1))
	var all_out := await _until(func() -> bool: return pillars.size() == 3, 90)
	battle.attack_active.disconnect(seen)
	var spots := [110.0, 240.0, 400.0]
	var radii := [66.0, 88.0, 110.0]
	var scales := [0.7, 0.95, 1.2]
	var laid := all_out
	for i in mini(3, pillars.size()):
		var s: Dictionary = pillars[i]
		# 判定的节点在施放者脚下, 地上的范围带着向前的偏移; 画面挂在这一块范围的正中
		laid = laid and is_equal_approx(float(s["ahead"]), spots[i]) and is_equal_approx(float(s["radius"]), radii[i]) and is_equal_approx(float(s["at"]), spots[i])
		laid = laid and bool(s["shows"]) and s["looks"] == PackedStringArray(["pillar"]) and is_equal_approx(float(s["scale"]), scales[i])
	_check(laid and near.hp < 5000 and middle.hp < 5000 and far.hp < 5000 and outside.hp == 5000,
		"ICE BLADES: three strikes come out one after another, each farther out and larger (110 / 240 / 400 px ahead, radii 66 / 88 / 110), each wearing the ice pillar scene scaled to its circle; the monster inside each circle is hit, the one beyond the last is not")
	# 判定都过去了, 冰柱还立在地上: 三根都还在, 立着化一阵才没
	var struck := await _until(func() -> bool: return battle.hazards.is_empty(), 90)
	var standing := _fx_looks(main).count("pillar")
	var melted := await _until(func() -> bool: return not _fx_looks(main).has("pillar"), 150)
	var rested := await _until(idle, 90)
	_check(struck and standing == 3 and melted and rested, "ICE BLADES: the three pillars outlive their strikes (still standing when the last strike window is over) and melt away on their own soon after")
	await _clear_field(main)

	# ---- 雷击: 一道闪电打在前面 330 像素处、半径 176 的圆里(判定框从天上到地上); 圆外的、横向差得远的不挨
	var close := _dummy(main, 100.0)
	var centre := _dummy(main, 330.0)
	var rim := _dummy(main, 500.0)
	var away := _dummy(main, 620.0)
	var bolts: Array = []
	var seen_bolt := func(a: Entity, box: Hitbox) -> void:
		if a == player:
			var s: Strike = box.carrier
			bolts.append({"offset": s.def.area.offset, "radius": s.def.area.size.x, "box": s.def.box.size, "shows": s.shows_visual(), "looks": _fx_looks(s),
				"scale": (s._visual.get_child(0) as Node2D).scale.x if s._visual != null and s._visual.get_child_count() > 0 else -1.0})
	battle.attack_active.connect(seen_bolt)
	await _cast_now(main, SkillDB.attack(SkillDB.skill("thunder_strike"), 1))
	var bolted := await _until(func() -> bool: return not bolts.is_empty(), 60)
	await _step(8)
	battle.attack_active.disconnect(seen_bolt)
	var bolt: Dictionary = bolts[0] if bolted else {}
	_check(bolted and bolts.size() == 1 and bolt["offset"] == Vector2(330.0, 0.0) and bolt["radius"] == 176.0 and (bolt["box"] as Vector2).y >= 700.0
		and bool(bolt["shows"]) and bolt["looks"] == PackedStringArray(["thunder"]) and float(bolt["scale"]) > 1.0,
		"THUNDER STRIKE: one strike - a circle of radius 176 about a point 330 px ahead, with a hit box reaching from the sky to the ground - wearing the lightning scene, enlarged")
	_check(centre.hp < 5000 and rim.hp < 5000 and close.hp == 5000 and away.hp == 5000, "THUNDER STRIKE: the monsters 330 and 500 px ahead are struck, the one 100 px ahead and the one 620 px ahead are not")
	await _until(idle, 90)
	await _clear_field(main)

	# ---- 空间裂缝: 前方 384 像素开一块持续 3 秒的区域, 每半秒一下; 每一下把不霸体、不浮空的怪往中心吸; 画面是裂缝场景, 区域没了它自己收走
	var rift := SkillDB.skill("void_rift")
	var dragged := _dummy(main, 584.0)
	var steady := _dummy(main, 184.0)
	steady.super_armor = true
	var from := dragged.global_position.x
	var taken := [0]
	dragged.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: taken[0] += 1)
	await _cast_now(main, SkillDB.attack(rift, 1))
	var opened := await _until(func() -> bool: return not battle.hazards.is_empty() and battle.hazards[0] is Field, 30)
	var field: Field = battle.hazards[0] if opened else null
	var crack: SkillFx = _fx_of(field, "rift") if field != null else null
	_check(opened and field.def.pull == 1100.0 and field.def.radius == Vector2(280.0, 112.0) and is_equal_approx(field.def.reach, 384.0) and is_equal_approx(field.def.field_time, 3.0) and is_equal_approx(field.def.interval, 0.5)
		and field.global_position == player.global_position + Vector2(384.0, 0.0) and field.get_parent() == _room(main).arena and field.shows_visual() and crack != null,
		"VOID RIFT: a field opens 384 px ahead - an ellipse 280 by 112, 3 s on a 0.5 s beat, pulling at 1100 px/s - under the arena, wearing the rift scene")
	await _step(20)
	_check(dragged.global_position.x < from - 100.0 and dragged.global_position.x > field.global_position.x and is_equal_approx(steady.global_position.x, player.global_position.x + 184.0),
		"VOID RIFT: a monster 200 px off the rift's centre is dragged towards it by the beat (it does not overshoot); a super-armored one is left alone")
	var lifted := _dummy(main, 300.0)
	lifted.height = 60.0
	_check(not lifted.drag(lifted.global_position + Vector2(50.0, 0.0), 500.0) and not steady.drag(steady.global_position + Vector2(50.0, 0.0), 500.0)
		and lifted.knockback == Vector2.ZERO and steady.knockback == Vector2.ZERO, "VOID RIFT: pull uses Entity.drag - an airborne or a super-armored target is not moved")
	lifted.queue_free()
	var closed := await _until(func() -> bool: return battle.hazards.is_empty(), 240)
	var faded := false
	if crack != null:
		faded = await _until_freed(crack, 40)
	_check(closed and taken[0] == 6 and faded, "VOID RIFT: 3 s on the beat is six strikes, then the field is gone - and the rift it left behind closes by itself  [%d strikes]" % taken[0])
	await _until(idle, 90)

	# ---- 魔法护盾: 放了身上挂魔法护盾(1 级 200、2 级 240), 怪的魔法攻击被它吸收; 放的时候脚下一圈光环
	var book := player.skills
	book.set_slot(0, "magic_shield")
	var casted := player.try_cast(0)
	var ring := _fx_looks(main.get_node("FX")).has("shield_ring")
	_check(casted and player.has_shield(MAGIC) and int(_shield_stat(player, MAGIC, "amount")) == 200 and is_equal_approx(_shield_stat(player, MAGIC, "left"), 10.0) and ring,
		"MAGIC SHIELD: casting it at rank 1 puts up a magic shield worth 200 for 10 s, and the ring effect plays under the player")
	var hp0 := player.hp
	var bully := _dummy(main, 700.0)
	var spell := AttackDef.make({"damage": 20, "magic": true, "knockback": 100.0, "hitstop": 0.0, "stun": 0.3})
	var lost := player.take_hit(bully, Hitbox.new(bully, spell))
	_check(lost == 0 and player.hp == hp0 and int(_shield_stat(player, MAGIC, "amount")) == 200 - int(_damage(bully, player, spell)), "MAGIC SHIELD: a monster's magic hit is absorbed by it")
	book.learn("magic_shield", player.level)
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	await _until(idle, 60)
	_check(player.try_cast(0) and int(_shield_stat(player, MAGIC, "amount")) == 240, "MAGIC SHIELD: at rank 2 the shield is worth 240 (200 + 40 a rank)")
	await _until(idle, 60)
	await _clear_field(main)

	# ---- 特效场景自己(不挂在判定上): 一次性的(炸开 0.5 秒, 不留痕迹)播完就藏起来、不再走时间; 一直播的(冰柱)自己不结束, 等宿主放开
	var boom_fx: Node = (load(SORCERESS_FX + "fireball_hit.tscn") as PackedScene).instantiate()
	var pillar_fx: Node = (load(SORCERESS_FX + "ice_pillar.tscn") as PackedScene).instantiate()
	main.add_child(boom_fx)
	main.add_child(pillar_fx)
	await _step(45)
	_check((boom_fx as SkillFx).visible == false and not boom_fx.is_physics_processing() and (pillar_fx as SkillFx).visible and pillar_fx.is_physics_processing()
		and (boom_fx as SkillFx).look == "explosion" and (pillar_fx as SkillFx).look == "pillar",
		"SKILL FX: a one-shot look (the explosion) hides and stops once its 0.5 s are over; a looping one (the pillar) keeps going until its host lets go")
	boom_fx.queue_free()
	pillar_fx.queue_free()
	# 放开之后特效自己会没: 不挂在 ArtNode 下面的(没人替它放)留完自己那一段就自己放掉
	var lone_fx: Node = (load(SORCERESS_FX + "ice_pillar.tscn") as PackedScene).instantiate()
	main.add_child(lone_fx)
	await _step(2)
	(lone_fx as SkillFx).release()
	await _step(2)
	var lingering: bool = is_instance_valid(lone_fx) and not lone_fx.is_queued_for_deletion()
	await _step(41)
	_check(lingering and not is_instance_valid(lone_fx), "SKILL FX: a released effect that hangs under no ArtNode (nothing else would free it) lingers its 0.6 s, then frees itself")
	# 没写 visual 的判定不挂画面(一个 ArtNode 都不建), 照旧画程序画的占位
	var bare := Strike.open(_room(main).world, _room(main).arena, player, AttackDef.make({"duration": 0.3, "active_from": 0.1, "active_to": 0.2,
		"box": Rect2(0.0, 0.0, 50.0, 50.0), "damage": 1}))
	await _step(1)
	_check(bare._visual == null and bare.get_child_count() == 0 and bare.draws_placeholder(), "VISUAL: a hit with no look of its own mounts nothing (no empty ArtNode) and goes on drawing the placeholder")
	bare.queue_free()
	await _step(1)
	# 一次性的画面播完了、判定还没完(重击那一下的冲击环 0.34 秒, 窗口 0.6 秒): 占位回来
	var late := Strike.open(_room(main).world, _room(main).arena, player, AttackDef.make({"duration": 0.6, "active_from": 0.0, "active_to": 0.6,
		"box": Rect2(0.0, 0.0, 50.0, 50.0), "damage": 1, "visual": Art.parse({"scene": SORCERESS_FX + "heavy_strike.tscn"}, "probe visual", func(_m: String) -> void: pass, [], "center")}))
	await _step(2)
	var looked: bool = late.shows_visual() and not late.draws_placeholder()
	await _step(22)
	_check(looked and late.is_inside_tree() and not late.shows_visual() and late.draws_placeholder(), "VISUAL: a one-shot look that has played out while its hit is still up hands the drawing back - the placeholder shows again")
	late.queue_free()
	await _step(1)

	# ---- 怪物表里的判定段也能写 pull / visual(写法同技能的 hits); 写错了报出来、当没写
	var mdata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	var slime_row: Dictionary = {}
	for row in mdata["monsters"]:
		if str((row as Dictionary).get("id", "")) == "slime":
			slime_row = (row as Dictionary).duplicate(true)
	var probe_monster: Dictionary = slime_row.duplicate(true)
	probe_monster["id"] = "probe_rift"
	probe_monster["name"] = "Probe Rift"
	(probe_monster["attack"] as Dictionary)["visual"] = "res://assets/fx/glow.png"
	probe_monster["skills"] = [
		{"name": "Probe Pull", "duration": 0.5, "hits": [{"kind": "field", "from": 0.1, "time": 2, "radius": [100, 40], "reach": 50, "pull": 300, "damage": 5,
			"visual": {"scene": SORCERESS_FX + "void_rift.tscn", "scale": 0.5}}]},
		{"name": "Probe Bad", "duration": 0.5, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 5, "pull": 300, "visual": {"scene": "res://no_such.tscn"}}]},
	]
	mdata["monsters"] = [probe_monster]
	MonsterDB._reset()
	MonsterDB._loaded = true
	MonsterDB._parse(mdata)
	var merrs := MonsterDB.errors
	var md := MonsterDB.monster("probe_rift")
	var md_ok: bool = md != null and md.attack.visual.get("kind", "") == "image" and md.attack.visual.get("anchor", "") == "center"
	if md != null and md.skills.size() == 2:
		md_ok = md_ok and md.skills[0].attack.pull == 300.0 and md.skills[0].attack.visual.get("path", "") == SORCERESS_FX + "void_rift.tscn"
		md_ok = md_ok and md.skills[0].attack.visual.get("anchor", "") == "bottom" and md.skills[0].attack.visual.get("scale") == Vector2(0.5, 0.5)
		md_ok = md_ok and md.skills[1].attack.pull == 0.0 and md.skills[1].attack.visual.is_empty()
	else:
		md_ok = false
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(merrs.size() == 2 and _reports(merrs, "怪物 'probe_rift' 的 skills[1] 的 hits[0] 里有不认识的字段 'pull'")
		and _reports(merrs, "怪物 'probe_rift' 的 skills[1] 的 hits[0] 的 visual 的 scene 要是一段存在的路径: 'res://no_such.tscn'") and md_ok
		and MonsterDB.errors.is_empty() and not MonsterDB.has("probe_rift"),
		"MONSTER HITS: a monster's hits take the same pull / visual - a field pulls, its look anchored at the ground; pull on a strike is an unknown field and a look whose file is missing is reported and dropped; the real table loads again  [%s]" % str(merrs))
	await _drop(main)

## 女巫师技能的界面(任务 66): 提示框里的属性效果 / 范围 / 指令文字 / 不用学强制, 技能树多了两行, 说明面板里的重击键, 改键页里的重击键, 中文
func _test_sorceress_ui() -> void:
	var pair := await _spawn_witch()
	var main: Node2D = pair[0]
	var player: Player = pair[1]
	var book := player.skills
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var hud: CanvasLayer = main.get_node("HUD")
	var bar := ["fire_ball", "void_rift", "thunder_strike", "heavy_strike", "ice_blades", "magic_shield"]
	for i in bar.size():
		book.set_slot(i, bar[i])
	# 说明面板讲指令的那一行: 学了用重击键的指令才多出重击键
	var line := ""
	for text in _help_texts(hud):
		if text.begins_with("Command"):
			line = text
	_check(line == "Command    tap a direction, then J / Space / Q / E / U: casts the skill, 20% MP back", "SORCERESS UI: the help panel's command line names the heavy key (U) once a learned command uses it  [%s]" % line)
	await _press("toggle_skills")
	await _step(4)
	var center := func(i: int) -> Vector2: return skills_ui.bar_slot(i).get_global_rect().get_center()
	await _mouse_move(center.call(0))
	var rows := _tooltip_rows(skills_ui)
	_check(rows.get("Element") == "Fire" and rows.get("Burn") == "20%  ·  3 s  ·  6% / s" and rows.get("Critical vs. burning") == "+10%" and rows.get("Range") == "Small"
		and rows.get("Command") == "J + J + U" and rows.get("Force Cancel") == "cancels basic attacks without the Force skill" and str(rows.get("Damage", "")).begins_with("180%")
		and _tooltip_color(skills_ui, "Critical vs. burning") == UiKit.GOOD and _tooltip_color(skills_ui, "Burn") == UiKit.TEXT,
		"SORCERESS UI: Fireball's tooltip - its element with the element's own effects (Burn 20% / 3 s / 6% a second, and +10% critical against a burning target in green), its range tier, its key command, and that it cancels the basic combo without a Force skill")
	await _mouse_move(center.call(1))
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Element") == "Dark" and rows.get("Magic Shield") == "10% chance to pierce" and rows.get("Range") == "Medium-Large" and rows.get("Command") == "← + → + → + Q"
		and not rows.has("Burn") and not rows.has("Force Cancel"), "SORCERESS UI: Void Rift's tooltip - Dark with its chance to pierce a magic shield, Medium-Large, ← → → + Q; no Force Cancel line (it has no \"cancel\")")
	await _mouse_move(center.call(2))
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Element") == "Light" and rows.get("Stun") == "10%  ·  1 s" and rows.get("Range") == "Medium" and rows.get("Command") == "→ + Q", "SORCERESS UI: Thunder Strike's tooltip - Light with its 10% Stun, Medium, → + Q")
	await _mouse_move(center.call(3))
	rows = _tooltip_rows(skills_ui)
	_check(not rows.has("Element") and not rows.has("Burn") and rows.get("Range") == "Small" and rows.get("Command") == "U" and rows.has("Knockdown"),
		"SORCERESS UI: Heavy Strike's tooltip - no element (so no element effects), Small, U, and its knockdown line")
	await _mouse_move(center.call(4))
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Frost") == "30%  ·  4 s" and rows.get("Freeze") == "5%  ·  1.5 s" and rows.get("Range") == "Medium" and rows.get("Command") == "J + U + U", "SORCERESS UI: Ice Blades' tooltip - Frost 30% / 4 s, Freeze 5% / 1.5 s, Medium, J + U + U")
	await _mouse_move(center.call(5))
	rows = _tooltip_rows(skills_ui)
	_check(not rows.has("Range") and not rows.has("Element") and rows.get("Command") == "↓ + ↑ + E", "SORCERESS UI: Magic Shield's tooltip - the buff has no range tier or element, its command is ↓ + ↑ + E")

	# ---- 技能树: 女巫师的那一棵是 5 x 5, 六个技能都在, 学了的亮着
	var drawn: PackedStringArray = skills_ui.tree_ids()
	var learned: bool = SkillDB.tree_size(SkillDB.skills_for("sorceress")) == Vector2i(5, 8) and skills_ui._tree.custom_minimum_size == Vector2(304.0, 352.0) and drawn.size() == 19
	for id in SORCERESS_SKILLS:
		var slot: SkillSlot = skills_ui.tree_slot(id)
		learned = learned and drawn.has(id) and slot != null and slot.look == SkillSlot.Look.LEARNED
	_check(learned, "SORCERESS UI: the sorceress's skill tree is 5 x 5 with empty rows removed (19 skills in all), the new ones lit as learned  [%s]" % str(drawn.size()))

	# ---- 改键页: 多了 Heavy attack 一行(挨着 Attack), 点一下换成别的键, 提示里的键帽跟着换; 这一页还装得下
	var sys: CanvasLayer = main.get_node("SystemUI")
	var at := func(c: Control) -> Vector2: return c.get_global_rect().get_center()
	await _press("ui_cancel")
	await _press("ui_cancel")
	await _mouse_click(at.call(sys.menu_button(0)))
	await _mouse_click(at.call(sys.tab_button(1)))
	var listed: bool = Settings.ACTIONS.any(func(a: Array) -> bool: return a[0] == "heavy_attack")   # 不在表里就没有这一行: 后面不碰它的按钮
	var kb: Button = sys.key_button("heavy_attack", 0) if listed else null
	var fits: bool = kb != null and sys.key_button("attack", 0).get_global_rect().position.y == kb.get_global_rect().position.y \
		and kb.get_global_rect().position.x > sys.key_button("attack", 0).get_global_rect().end.x \
		and sys.options_rect().encloses(sys.key_button("toggle_status_panel", 1).get_global_rect())
	_check(sys.page() == 1 and fits and sys.key_label_text("heavy_attack") == "Heavy attack" and kb.text == "U",
		"SORCERESS UI: the Keys page lists the heavy attack next to Attack (U), and the page still fits its window")
	if kb != null:
		await _mouse_click(at.call(kb))
		await _key_tap(KEY_Z)
		await _step(2)
	_check(listed and Settings.primary_key("heavy_attack") == KEY_Z and kb.text == "Z" and SkillDB.command_text(SkillDB.skill("heavy_strike")) == "Z",
		"SORCERESS UI: clicking it and pressing another key rebinds the heavy attack (U -> Z) - the tooltip's command follows")
	await _mouse_click(at.call(sys.back_button()))
	Settings.reset_keys()
	await _press("ui_cancel")
	await _step(2)

	# ---- 中文
	I18n.set_locale("zh_CN")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(center.call(0))
	rows = _tooltip_rows(skills_ui)
	var zh: bool = rows.get("属性") == "火" and rows.get("灼烧") == "20%  ·  3 秒  ·  6% / 秒" and rows.get("打灼烧中的目标") == "+10%" and rows.get("范围") == "小范围" \
		and rows.get("指令") == "J + J + U" and rows.get("强制") == "不用学强制就能取消普攻"
	await _mouse_move(center.call(1))
	rows = _tooltip_rows(skills_ui)
	zh = zh and rows.get("魔法护盾") == "有 10% 的几率穿透" and rows.get("范围") == "中大范围" and rows.get("指令") == "← + → + → + Q"
	for text in _help_texts(hud):
		if text.begins_with("指令"):
			line = text
	_check(zh and line.begins_with("指令") and line.contains("Q / E / U:"), "SORCERESS UI: ...and in Chinese - the element effect lines, the range tier, the commands, the cancel line and the help panel's key cap  [%s]" % line)
	I18n.set_locale("en")
	# ---- 烈焰斩(占位的老技能)自己带灼烧: 提示框里只有它那一行灼烧(50%), 属性自带的同一种(20%)不再列一行
	player.set_base_class("warrioress")
	skills_ui.reveal("flame_slash")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("flame_slash").get_global_rect().get_center())
	await _step(2)
	var burn_rows := 0
	var burn_text := ""
	var cells: Array = skills_ui._tt_rows.get_children()
	for i in range(0, cells.size() - 1, 2):
		if not cells[i].is_queued_for_deletion() and cells[i].text == "Burn":
			burn_rows += 1
			burn_text = cells[i + 1].text
	_check(_tooltip_rows(skills_ui).get("Element") == "Fire" and burn_rows == 1 and burn_text.begins_with("50%") and _tooltip_rows(skills_ui).get("Critical vs. burning") == "+10%",
		"SORCERESS UI: Flame Slash carries a Burn of its own - its tooltip lists that one line (50%%), not a second Burn from the element; the +10%% against burning is still there  [%d / %s]" % [burn_rows, burn_text])
	await _mouse_move(Vector2(640.0, 640.0))

	I18n.set_locale("en")
	await _drop(main)

	# ---- 别的职业: 说明面板不提重击键, 技能树里没有这六个
	main = await _spawn_main()
	_pacify(main)
	line = ""
	for text in _help_texts(main.get_node("HUD")):
		if text.begins_with("Command"):
			line = text
	await _press("toggle_skills")
	await _step(4)
	var sword_skills: CanvasLayer = main.get_node("SkillUI")
	var others: PackedStringArray = sword_skills.tree_ids()
	var clean := line == "Command    tap a direction, then J / Space / Q / E: casts the skill, 20% MP back" and SkillDB.tree_size(SkillDB.skills_for("swordsman")) == Vector2i(5, 5)
	for id in SORCERESS_SKILLS:
		clean = clean and not others.has(id)
	_check(clean, "SORCERESS UI: a swordsman's help panel names no heavy key and his skill tree shows none of the six (his tree is still 5 x 5)")
	await _drop(main)

## 着色器的代码里 source_color 的颜色写成纯白的那些(RGB 都在 0.995 以上): V3 的画风防过曝光, 最亮的地方也留着颜色
func _pure_whites(code: String) -> PackedStringArray:
	var out := PackedStringArray()
	var re := RegEx.new()
	re.compile("uniform\\s+vec4\\s+(\\w+)\\s*:\\s*source_color\\s*=\\s*vec4\\(\\s*([0-9.]+)\\s*,\\s*([0-9.]+)\\s*,\\s*([0-9.]+)")
	for m in re.search_all(code):
		if float(m.get_string(2)) >= 0.995 and float(m.get_string(3)) >= 0.995 and float(m.get_string(4)) >= 0.995:
			out.append(m.get_string(1))
	return out

## 材质里一个 float 参数现在的值(还没写进去过是 NAN——变异了之后红在断言上, 不是红在 float(null) 的脚本报错上)
func _uniform_now(mat: ShaderMaterial, name: String) -> float:
	var v: Variant = mat.get_shader_parameter(name)
	return float(v) if v is float else NAN

## 一份特效里第一块程序画的线和光(MeshInstance2D + ShaderMaterial)的材质; 没有是 null
func _body_material(fx: Node) -> ShaderMaterial:
	for c in fx.get_children():
		if c is MeshInstance2D and (c as MeshInstance2D).material is ShaderMaterial:
			return (c as MeshInstance2D).material as ShaderMaterial
	return null

## 这块材质是不是 named 那份特效着色器的
func _is_fx_shader(material: Material, named: String) -> bool:
	var sm := material as ShaderMaterial
	return sm != null and sm.shader != null and sm.shader.resource_path == FX_SHADER_DIR + named + ".gdshader"

## node 底下挂着的某一类东西(连着挂在空节点下面的也算——法阵压扁用的那个空节点下面): layer / marks / haze / quad / emitter
func _fx_all(node: Node, kind: String) -> Array:
	var out := []
	if node is FxLayer and kind == "layer":
		out.append(node)
	elif node is MeshInstance2D and kind == "quad":
		out.append(node)
	elif node is MeshInstance2D and kind == "marks" and _is_fx_shader((node as MeshInstance2D).material, FX_MARKS_SHADER):
		out.append(node)
	elif node is MeshInstance2D and kind == "haze" and _is_fx_shader((node as MeshInstance2D).material, FX_HAZE_SHADER):
		out.append(node)
	elif node is CPUParticles2D and kind == "emitter":
		out.append(node)
	for c in node.get_children():
		out += _fx_all(c, kind)
	return out

## 同一个节点下面的孩子不重名(重了的后加的那个会被引擎改名——退出的时候还泄漏); 一路往下都查
func _fx_names_unique(node: Node) -> bool:
	var seen := {}
	for c in node.get_children():
		if seen.has(c.name):
			return false
		seen[c.name] = true
	for c in node.get_children():
		if not _fx_names_unique(c):
			return false
	return true

## 一个数组里的整数加起来
func _sum_ints(items: Array) -> int:
	var total := 0
	for v in items:
		total += int(v)
	return total

## 这张图是 painted/ 下的、和第一张一样大的(切的时候一段序列垫成了同一个画布); 记进 used
func _fx_picture_ok(frame: Variant, first: Variant, used: Dictionary) -> bool:
	if not (frame is Texture2D) or not (first is Texture2D):
		return false
	var tex := frame as Texture2D
	used[tex.resource_path] = true
	return str(tex.resource_path).begins_with(FX_PAINTED_DIR) and tex.get_size() == (first as Texture2D).get_size()

## 七个场景和四份着色器(任务 113 第三轮): 每个场景 = SkillFx 的根 + 一层或多层画好的形状(FxLayer: 挂着 fx_sprite、几帧都是 painted/ 下一样大的图)
## + 一块或多块程序画的线和光(MeshInstance2D + QuadMesh + fx_marks, kind 0 ~ 4)+ 热浪(fx_haze, 四边形是 size 的两倍)+ 一路或多路粒子(种子写死、贴 painted/ 的小图;
## 拼图高度的贴图一定挂着 fx_atlas 的材质, 格数 x 格子 = 贴图的大小; 一次性的里只有喷一回的)。换帧的三种写法只挑一种; 留着的痕迹只在留了一会儿的一次性里;
## 放开时换一段的只在一直播的里、那一段的帧也是 painted/ 下一样大的图。painted/ 里没有哪个场景都不用的图。
## 四份着色器都带着共用的 common.gdshaderinc; 认 SkillFx.UNIFORMS 里的哪几个(层和线和光 t / k / since_beat, 热浪 t / k, 拼图粒子一个都不认);
## 一次性的那几种里每一块线和光的 life 和 SkillFx.LIFETIMES 是同一个数、一直播的没有 life; 颜色都不写纯白(着色器里的、粒子的渐变里的)
func _test_skill_fx_config() -> void:
	var structure := true
	var shaders_ok := true
	var whites: Array = []
	var used := {}
	for file: String in SORCERESS_LOOKS:
		var look := str(SORCERESS_LOOKS[file])
		var made: Node = (load(SORCERESS_FX + file + ".tscn") as PackedScene).instantiate()
		structure = structure and made is SkillFx
		if made is SkillFx:
			var fx := made as SkillFx
			var life := float(SkillFx.LIFETIMES.get(look, 0.0))
			var layers := _fx_all(fx, "layer")
			var marks := _fx_all(fx, "marks")
			var hazes := _fx_all(fx, "haze")
			var quads := _fx_all(fx, "quad")
			var emitters := _fx_all(fx, "emitter")
			structure = structure and fx.look == look and layers.size() >= 1 and marks.size() >= 1 and emitters.size() >= 1
			structure = structure and quads.size() == marks.size() + hazes.size() and _fx_names_unique(fx)
			structure = structure and fx.linger >= 0.0 and (fx.linger == 0.0 or life > 0.0)
			for c in layers:
				var layer := c as FxLayer
				structure = structure and _is_fx_shader(layer.material, FX_SPRITE_SHADER) and layer.texture != null
				if layer.release_frames.is_empty() and layer.on_release == FxLayer.PLAY:
					structure = false
				# 没写 frames 的那一层就是 texture 这一张(进了场景树 FxLayer 才把它放进 frames, 这里还没进)
				var pics: Array = layer.frames if not layer.frames.is_empty() else [layer.texture]
				for frame in pics:
					structure = structure and _fx_picture_ok(frame, pics[0], used)
				structure = structure and (layer.holds.is_empty() or layer.steps == "") and layer.holds.size() <= pics.size()
				for h in layer.holds:
					structure = structure and h is int and int(h) >= 1
				for i in layer.steps.length():
					var ch := layer.steps[i]
					structure = structure and (ch == "-" or (ch >= "0" and ch <= "9" and int(ch) < pics.size())
						or (ch >= "a" and ch <= "z" and ch.unicode_at(0) - 97 < pics.size()))
				structure = structure and layer.on_release >= FxLayer.KEEP and layer.on_release <= FxLayer.PLAY
				structure = structure and (not layer.linger or fx.linger > 0.0)
				if layer.on_release == FxLayer.PLAY:
					structure = structure and life <= 0.0 and layer.release_frames.size() >= 1
					for frame in layer.release_frames:
						if not layer.release_frames.is_empty():
							structure = structure and _fx_picture_ok(frame, layer.release_frames[0], used)
					structure = structure and layer.holds_on_release.size() <= layer.release_frames.size()
			for c in quads:
				structure = structure and (c as MeshInstance2D).mesh is QuadMesh
			for c in marks:
				var mm := (c as MeshInstance2D).material as ShaderMaterial
				var kind: Variant = mm.get_shader_parameter("kind")
				structure = structure and kind is int and int(kind) >= 0 and int(kind) < FX_MARK_KINDS
				# 一次性的: 每一块的 life 和 LIFETIMES 是同一个数; 一直播的: 没写(读出来是 null)
				var ml: Variant = mm.get_shader_parameter("life")
				shaders_ok = shaders_ok and ((life > 0.0 and ml is float and is_equal_approx(float(ml), life)) or (life <= 0.0 and ml == null))
			for c in hazes:
				var hm := (c as MeshInstance2D).material as ShaderMaterial
				var size: Variant = hm.get_shader_parameter("size")
				structure = structure and size is Vector2 and ((c as MeshInstance2D).mesh as QuadMesh).size == (size as Vector2) * 2.0
			for c in emitters:
				var p := c as CPUParticles2D
				structure = structure and p.use_fixed_seed and p.texture != null and str(p.texture.resource_path).begins_with(FX_PAINTED_DIR)
				if p.texture != null:
					used[p.texture.resource_path] = true
				for col: Color in p.color_ramp.colors:
					if col.r >= 0.995 and col.g >= 0.995 and col.b >= 0.995:
						whites.append("%s/%s" % [file, c.name])
				var pm := p.material as ShaderMaterial
				if FX_ATLAS_HEIGHTS.has(p.texture.get_height() if p.texture != null else 0):
					var count: Variant = pm.get_shader_parameter("frames") if pm != null else null
					var cell: Variant = pm.get_shader_parameter("cell") if pm != null else null
					structure = structure and _is_fx_shader(pm, FX_ATLAS_SHADER) and count is int and int(count) >= 2 and cell is float
					if count is int and cell is float and p.texture != null:
						structure = structure and is_equal_approx(float(p.texture.get_width()), float(count) * float(cell)) and is_equal_approx(float(p.texture.get_height()), float(cell))
				else:
					structure = structure and pm == null
				structure = structure and (life <= 0.0 or p.one_shot)
		made.free()
	# painted/ 里只有场景用着的图
	var on_disk: Array = []
	for f in DirAccess.get_files_at(FX_PAINTED_DIR):
		if f.ends_with(".png"):
			on_disk.append(FX_PAINTED_DIR + f)
	structure = structure and on_disk.size() == used.size()
	for path in on_disk:
		structure = structure and used.has(path)
	var sprite: Shader = load(FX_SHADER_DIR + FX_SPRITE_SHADER + ".gdshader")
	var mark_sh: Shader = load(FX_SHADER_DIR + FX_MARKS_SHADER + ".gdshader")
	var haze: Shader = load(FX_SHADER_DIR + FX_HAZE_SHADER + ".gdshader")
	var atlas: Shader = load(FX_SHADER_DIR + FX_ATLAS_SHADER + ".gdshader")
	var full := ["t", "k", "since_beat"]
	shaders_ok = shaders_ok and SkillFx._taken(sprite) == full and SkillFx._taken(mark_sh) == full
	shaders_ok = shaders_ok and SkillFx._taken(haze) == ["t", "k"] and SkillFx._taken(atlas).is_empty()
	for sh: Shader in [sprite, mark_sh, haze, atlas]:
		shaders_ok = shaders_ok and sh.code.contains("#include \"common.gdshaderinc\"")
		for w in _pure_whites(sh.code):
			whites.append("%s:%s" % [sh.resource_path.get_file(), w])
	var shared: ShaderInclude = load(FX_SHADER_DIR + "common.gdshaderinc")
	var helpers := true
	for h in ["hash11", "hash21", "vnoise", "fbm", "tri", "ease_out", "ease_back", "ramp4", "grain", "over", "soft_dot", "ellipse_d"]:
		helpers = helpers and shared.code.contains(h + "(")
	_check(structure, "SKILL FX CONFIG: each of the seven scenes is a SkillFx of its look holding painted layers (FxLayer with the sprite shader; every frame a same-sized picture under painted/), one or more quads with the marks shader (kind 0 ~ %d), optional haze quads (fx_haze, the quad twice its size) and fixed-seed emitters on painted pictures (an atlas-height picture must carry the atlas material with frames x cell = its size; one-shot looks only have one-shot emitters); one frame-timing method per layer, a lingering layer only in a lingering one-shot, a release sequence only in a looping look; no two siblings alike in name; nothing under painted/ that no scene uses  [%d pictures]" % [FX_MARK_KINDS - 1, on_disk.size()])
	_check(shaders_ok and helpers, "SKILL FX CONFIG: the four shaders include common.gdshaderinc; the sprite and marks shaders take t, k and since_beat from SkillFx, the haze t and k, the atlas none; every marks quad of a one-shot look has life equal to SkillFx.LIFETIMES and a looping look's quads declare none")
	_check(whites.is_empty(), "SKILL FX CONFIG: no colour is pure white - neither a shader's source_color defaults nor an emitter's gradient (the V3 look keeps colour in its brightest spots)  [%s]" % str(whites))

## 一个数组里的数是不是都 >= 1 的整数、加起来正好是 total
func _fx_holds_fill(items: Array, total: int) -> bool:
	if items.is_empty():
		return false
	for v in items:
		if not (v is int) or int(v) < 1:
			return false
	return _sum_ints(items) == total

## 逐帧的节奏(任务 113 第三轮): 一次性的那几种里, 主形状那一段的 holds 正好填满它活的时间(物理帧), 落雷的 steps 也是; 冰柱碎掉的那一段正好填满收尾的 0.6 秒;
## 剪影帧最多 3 个物理帧(重的那一下头一两帧整张压成一种颜色, 多了就成了贴纸); 集中线比它的 life 散得快
func _test_skill_fx_timing() -> void:
	var fps := int(Engine.physics_ticks_per_second)
	var fills := true
	# (场景, 层, 活几秒 / 收尾几秒)
	for probe: Array in [["heavy_strike", "Burst", 0.34], ["fireball_hit", "Burst", 0.5], ["heavy_strike", "Arc", 0.34], ["heavy_strike", "Dust", 0.34]]:
		var made: Node = (load(SORCERESS_FX + str(probe[0]) + ".tscn") as PackedScene).instantiate()
		var layer := made.get_node_or_null(str(probe[1])) as FxLayer
		fills = fills and layer != null and not layer.loop and _fx_holds_fill(layer.holds, int(round(float(probe[2]) * fps)))
		made.free()
	var made_boom: Node = (load(SORCERESS_FX + "fireball_hit.tscn") as PackedScene).instantiate()
	var embers := made_boom.get_node_or_null("Embers") as CPUParticles2D
	# 火星喷一回、活得比火团久(火团没了它还在飞)
	fills = fills and embers != null and embers.one_shot and embers.lifetime > 0.5
	made_boom.free()
	var thunder: Node = (load(SORCERESS_FX + "thunder.tscn") as PackedScene).instantiate()
	var bolt := thunder.get_node("Bolt") as FxLayer
	fills = fills and bolt.steps.length() == int(round(0.5 * fps)) and bolt.holds.is_empty()
	var lines := 0
	for c in _fx_all(thunder, "marks"):
		var mm := (c as MeshInstance2D).material as ShaderMaterial
		if int(mm.get_shader_parameter("kind")) == 4:
			lines += 1
			fills = fills and float(mm.get_shader_parameter("span")) < float(mm.get_shader_parameter("life")) * 0.5
	fills = fills and lines >= 1
	for c in _fx_all(thunder, "layer"):
		var sil: Variant = ((c as FxLayer).material as ShaderMaterial).get_shader_parameter("sil_time")
		fills = fills and (not (sil is float) or float(sil) <= 3.0 / fps + 0.001)
	thunder.free()
	var pillar: Node = (load(SORCERESS_FX + "ice_pillar.tscn") as PackedScene).instantiate()
	var body := pillar.get_node("Pillar") as FxLayer
	fills = fills and body.on_release == FxLayer.PLAY and _fx_holds_fill(body.holds_on_release, int(round(float(SkillFx.RELEASE_TIMES.get("pillar", 0.0)) * fps)))
	pillar.free()
	_check(fills, "SKILL FX TIMING: a one-shot's main sequence fills its life in physics frames (heavy strike's burst and arc 20, its dust 20, the explosion's burst 30), its embers outlive the burst, the bolt's frame script is 30 long, every speed-line quad fades in under half its life, no silhouette flash lasts over 3 frames, and the pillar's shatter sequence fills its 0.6 s release")

## 挂在 host 下的一层 FxLayer(贴 painted/ 的图; 摆在 (100, 200)、横向是 2 倍、染 (0.8, 0.6, 0.4, 0.5)), props 里的先设好再进场景树(进树的时候它记下摆的位置 / 大小 / 颜色)
func _fx_layer(host: Node, props: Dictionary) -> FxLayer:
	var layer := FxLayer.new()
	layer.texture = load(FX_PAINTED_DIR + "fireball_0.png")
	layer.position = Vector2(100.0, 200.0)
	layer.scale = Vector2(2.0, 1.0)
	layer.modulate = Color(0.8, 0.6, 0.4, 0.5)
	for key: String in props:
		layer.set(key, props[key])
	host.add_child(layer)
	return layer

## FxLayer 自己的规则(任务 113 第三轮; 不挂在 SkillFx 下面, 直接叫 tick): 出场(头 appear 秒从 from_scale 长到原大、中途过了头再回来; 之后每秒长大 grow 倍)、
## 呼吸 / 漂移 / 转圈、淡进 / 淡出 / 后半程往另一个颜色走、晚出来(delay)、闪一下就没了(flicker)、隔几帧左右翻(mirror)、按 fps 换帧(循环的 / 不循环的)、
## 宿主放开之后的四种收法(缩没 / 压扁 / 横着合上 / 淡掉; 不收的照旧)、抖动按帧号算(同一帧永远挪到同一个地方, 过了时限回原位)
func _test_skill_fx_layer() -> void:
	var host := Node2D.new()
	get_tree().root.add_child(host)
	# ---- 出场: 头 0.2 秒从一半长到原大(0.14 秒的时候过了头: 1.05 倍), 长成之后每秒长大 0.6 倍(再过 0.5 秒是 1.3 倍)
	var born := _fx_layer(host, {"appear": 0.2, "from_scale": 0.5, "overshoot": 0.12, "grow": 0.6})
	born.tick(0.0, 1.0, -1.0)
	var s0 := born.scale.x / 2.0
	born.tick(0.14, 1.0, -1.0)
	var s7 := born.scale.x / 2.0
	born.tick(0.2, 1.0, -1.0)
	var s1 := born.scale.x / 2.0
	born.tick(0.7, 1.0, -1.0)
	var s2 := born.scale.x / 2.0
	_check(absf(s0 - 0.5) < 0.001 and s7 > 1.03 and s7 < 1.08 and absf(s1 - 1.0) < 0.001 and absf(s2 - 1.3) < 0.001 and absf(born.scale.y - s2) < 0.001,
		"SKILL FX LAYER: a layer is born at from_scale (half size), overshoots on the way (1.05 at 70%% of its 0.2 s), lands on its full size and then grows 0.6 per second (1.3 after another 0.5 s)  [%.3f / %.3f / %.3f / %.3f]" % [s0, s7, s1, s2])
	# ---- 呼吸(两个方向各浮多少、一秒几次)、漂移(每秒挪多少)、转圈(度 / 秒): 0.25 秒的时候
	var moved := _fx_layer(host, {"breathe_x": 0.1, "breathe_y": 0.1, "breathe_hz": 1.0, "drift": Vector2(700.0, -40.0), "spin": 90.0})
	moved.tick(0.25, 1.0, -1.0)
	_check(absf(moved.scale.x - 2.0 * 1.1) < 0.001 and absf(moved.scale.y - 1.07648) < 0.001 and moved.position.distance_to(Vector2(275.0, 190.0)) < 0.001
		and absf(moved.rotation - deg_to_rad(22.5)) < 0.0001,
		"SKILL FX LAYER: breathing scales x by +10%% at the crest and y by the same wave 0.7 rad late, drift moves the picture 700 px right and 40 up per second, spin turns it 22.5 deg in a quarter of a second  [%s / %s / %.1f deg]" % [moved.scale, moved.position, rad_to_deg(moved.rotation)])
	# ---- 淡进(头 0.2 秒)、后半程往另一个颜色走(0.2 ~ 0.6 秒)、淡出(0.4 ~ 0.8 秒); 染色的透明度 0.5 一直乘在上头
	var tinted := _fx_layer(host, {"fade_in": 0.2, "fade_out": Vector2(0.4, 0.8), "late": Vector2(0.2, 0.6), "late_color": Color(0.2, 0.2, 0.2, 1.0)})
	tinted.tick(0.1, 1.0, -1.0)
	var young := tinted.modulate
	tinted.tick(0.4, 1.0, -1.0)
	var midway := tinted.modulate
	tinted.tick(0.6, 1.0, -1.0)
	var aged := tinted.modulate
	_check(absf(young.a - 0.25) < 0.001 and young.r > 0.79 and absf(midway.a - 0.5) < 0.001 and absf(midway.r - 0.5) < 0.001 and absf(midway.g - 0.4) < 0.001
		and absf(aged.a - 0.25) < 0.001 and aged.r < 0.21 and absf(aged.g - 0.2) < 0.001,
		"SKILL FX LAYER: fade-in reaches half alpha at 0.1 s of 0.2, the late colour takes over halfway (0.5 / 0.4 / 0.3 at 0.4 s) and fully by 0.6 s, fade-out halves the alpha between 0.4 and 0.8 s - the tint's own 0.5 alpha multiplies all of it  [%s / %s / %s]" % [young, midway, aged])
	# ---- 晚出来: delay 0.1 秒, 它自己的时间从出来那一刻数(0.2 秒的时候淡进了一半); 到了 hide_at 就藏(炸开的火团淡完了不再画)
	var late_born := _fx_layer(host, {"delay": 0.1, "fade_in": 0.2, "hide_at": 0.3})
	late_born.tick(0.05, 1.0, -1.0)
	var hidden := late_born.visible
	late_born.tick(0.2, 1.0, -1.0)
	var half := late_born.visible and absf(late_born.modulate.a - 0.25) < 0.001
	late_born.tick(0.4, 1.0, -1.0)
	var gone := not late_born.visible
	_check(hidden == false and half and gone,
		"SKILL FX LAYER: a delayed layer stays hidden until its delay is over and then starts its own timeline (half faded-in 0.1 s after it appears); hide_at counts on that same timeline (hidden again from 0.3 s of it, 0.4 s after birth)")
	# ---- 闪一下就没了(flicker 一帧一个字: 第 0 / 2 帧画、第 1 帧不画、写到期之后都不画)、隔几帧左右翻(mirror)、按 fps 换帧(循环的回到第一张、不循环的停在最后一张)
	var pics: Array = [load(FX_PAINTED_DIR + "fireball_0.png"), load(FX_PAINTED_DIR + "fireball_1.png"), load(FX_PAINTED_DIR + "fireball_2.png")]
	var flick := _fx_layer(host, {"flicker": "101"})
	var shown := []
	for n in 4:
		flick.tick(float(n) / 60.0, 1.0, -1.0)
		shown.append(flick.visible)
	var flip := _fx_layer(host, {"mirror": 2})
	var faces := []
	for n in 5:
		flip.tick(float(n) / 60.0, 1.0, -1.0)
		faces.append(flip.flip_h)
	var cyc := _fx_layer(host, {"frames": pics, "fps": 10.0})
	var order := []
	for t: float in [0.05, 0.15, 0.35]:
		cyc.tick(t, 1.0, -1.0)
		order.append(pics.find(cyc.texture))
	var once := _fx_layer(host, {"frames": pics, "fps": 10.0, "loop": false})
	once.tick(0.35, 1.0, -1.0)
	_check(shown == [true, false, true, false] and faces == [false, false, true, true, false] and order == [0, 1, 0] and once.texture == pics[2],
		"SKILL FX LAYER: flicker '101' shows on frames 0 and 2 and never after its last character; mirror = 2 flips every other pair of frames; a 3-picture list at 10 fps goes 0 / 1 / 0 when it loops and stops on its last picture when it does not  [%s / %s / %s]" % [shown, faces, order])
	# ---- 宿主放开之后: 缩没(两个方向都乘 k)/ 压扁(只有纵向)/ 横着合上(只有横向)/ 淡掉 / 不收
	var closed := _fx_layer(host, {"on_release": FxLayer.SHRINK})
	closed.tick(0.3, 0.5, -1.0)
	var flat := _fx_layer(host, {"on_release": FxLayer.SQUASH})
	flat.tick(0.3, 0.5, -1.0)
	var shut := _fx_layer(host, {"on_release": FxLayer.CLOSE})
	shut.tick(0.3, 0.5, -1.0)
	var paled := _fx_layer(host, {"on_release": FxLayer.FADE})
	paled.tick(0.3, 0.5, -1.0)
	var kept := _fx_layer(host, {})
	kept.tick(0.3, 0.5, -1.0)
	_check(closed.scale.is_equal_approx(Vector2(1.0, 0.5)) and flat.scale.is_equal_approx(Vector2(2.0, 0.5)) and shut.scale.is_equal_approx(Vector2(1.0, 1.0))
		and absf(paled.modulate.a - 0.25) < 0.001 and paled.scale.is_equal_approx(Vector2(2.0, 1.0)) and kept.scale.is_equal_approx(Vector2(2.0, 1.0)) and absf(kept.modulate.a - 0.5) < 0.001,
		"SKILL FX LAYER: with k at 0.5 a layer shrinks on both axes, squashes on y only, closes on x only, fades to half, or - left alone - keeps its size and alpha  [%s / %s / %s / %.2f / %s]" % [closed.scale, flat.scale, shut.scale, paled.modulate.a, kept.scale])
	# ---- 抖: 头 0.2 秒里每个物理帧挪到一个按帧号算出来的地方(同一帧永远一样), 过了时限回原位
	var shook := _fx_layer(host, {"shake": 5.0, "shake_until": 0.2})
	var shakes := true
	for n in 4:
		shook.tick(float(n) / 60.0, 1.0, -1.0)
		var want := Vector2(FxLayer._jitter(n, 1.7) - 0.5, FxLayer._jitter(n, 9.1) - 0.5) * 2.0 * 5.0
		shakes = shakes and shook.position.distance_to(Vector2(100.0, 200.0) + want) < 0.001 and want.length() > 2.0
	shook.tick(0.25, 1.0, -1.0)
	var back_home := shook.position == Vector2(100.0, 200.0)
	shook.tick(0.05, 1.0, -1.0)
	var same_spot := shook.position.distance_to(Vector2(100.0, 200.0) + Vector2(FxLayer._jitter(3, 1.7) - 0.5, FxLayer._jitter(3, 9.1) - 0.5) * 2.0 * 5.0) < 0.001
	_check(shakes and back_home and same_spot, "SKILL FX LAYER: while it shakes each physics frame sits at its own hash-derived offset (over 2 px away with shake 5), it is back home once the time limit passes, and the same frame always lands on the same spot")
	host.queue_free()

## SkillFx 的时间(任务 113): 每份材质每个实例各一份(两道裂缝各走各的岁数)、每个物理帧把 t / k / since_beat 写进材质(热浪那块也是); beat() 记下节拍、放开之后不再记;
## release() 停掉一直喷的粒子、k 从 1 退到 0(先慢后快)、收完自己没。
## FxLayer 跟着这三个数动: 逐帧的节奏(holds: 火球四帧一循环、炸开六格 2-3-4-5-7-9; steps: 落雷四道形状噼啪地跳、余辉压到四成再淡完)、播完了藏起来(留着的痕迹除外, 留完也藏)、
## 剪影帧只是着色器的事、抖动按帧号算出来且过了时限就停、冰柱放开的那一刻换成碎掉的那一段(放大 1.3)、法阵压扁在空节点上(转的是图、压的是外层)、
## 残影比本体晚两帧、ArtFx 放的一次性活到 total_time。持续区域每换一个节拍叫它 beat() 一下——出现的哪一下不算, 之后和每一下打在同一帧
func _test_skill_fx_rules() -> void:
	var got := await _spawn_witch()
	var main: Node2D = got[0]
	var battle: BattleSpace = main.get_node("Battle")

	# ---- 每份材质每个实例各一份, 岁数各走各的; 热浪的四边形也走岁数
	var scene: PackedScene = load(SORCERESS_FX + "void_rift.tscn")
	var a: SkillFx = scene.instantiate()
	var b: SkillFx = scene.instantiate()
	var raw: SkillFx = scene.instantiate()
	var mr := _body_material(raw)
	raw.free()
	main.add_child(a)
	await _step(6)
	main.add_child(b)
	await _step(6)
	var ma := _body_material(a)
	var mb := _body_material(b)
	var ta := _uniform_now(ma, "t")
	var tb := _uniform_now(mb, "t")
	_check(ma != mb and ma != mr and mb != mr and absf(ta - 0.2) < 0.02 and absf(tb - 0.1) < 0.02 and ta - tb > 0.08
		and _uniform_now(ma, "k") == 1.0 and _uniform_now(ma, "since_beat") == -1.0 and a.since_beat() == -1.0,
		"SKILL FX: each effect owns its materials - two rifts never share one, so each keeps its own age (0.20 s and 0.10 s after 12 and 6 frames); k is 1 and since_beat -1 while nobody has let go or struck")
	# 热浪那块四边形也一样: 材质每个实例一份, 岁数和 k 写进去
	var haze_scene: PackedScene = load(SORCERESS_FX + "fireball.tscn")
	var haze_raw: SkillFx = haze_scene.instantiate()
	var haze_shared := (haze_raw.get_node("Haze") as MeshInstance2D).material
	haze_raw.free()
	var haze_fx: SkillFx = haze_scene.instantiate()
	main.add_child(haze_fx)
	var haze := haze_fx.get_node("Haze") as MeshInstance2D
	await _step(5)
	var hm := haze.material as ShaderMaterial
	_check(hm != haze_shared and absf(_uniform_now(hm, "t") - 5.0 / 60.0) < 0.02 and _uniform_now(hm, "k") == 1.0,
		"SKILL FX: the fireball's haze quad gets its own copy of the material and is told the age (0.083 s after 5 frames) and k")
	haze_fx.queue_free()
	await _step(1)

	# ---- 节拍: beat() 记下这一刻, since_beat 从那儿往上数、写进材质; 没叫过的是 -1; 放开之后叫了不算
	a.beat()
	await _step(3)
	var sa := a.since_beat()
	_check(sa > 0.03 and sa < 0.07 and is_equal_approx(_uniform_now(ma, "since_beat"), sa) and b.since_beat() == -1.0,
		"SKILL FX: a beat marks the moment - since_beat counts up from it (0.05 s after 3 frames) and reaches the shader; an effect never beaten keeps -1")
	var motes := b.get_node("Motes0") as CPUParticles2D
	b.release()
	b.beat()
	await _step(2)
	var kb := _uniform_now(mb, "k")
	_check(b.since_beat() == -1.0 and not motes.emitting and absf(kb - 0.99093) < 0.002 and is_equal_approx(_uniform_now(mb, "since_beat"), -1.0),
		"SKILL FX: letting go stops the looping emitters and starts the shrink (k 0.991 after 2 frames of the rift's 0.35 s - the square curve) and a beat after that is ignored")
	a.release()
	var gone_a := await _until_freed(a, 30)
	var gone_b := (not is_instance_valid(b)) or (await _until_freed(b, 30))   # 它先放开两帧, 多半已经没了
	_check(gone_a and gone_b, "SKILL FX: a rift that was let go closes and frees itself within its 0.35 s")
	await _step(2)

	# ---- 火球: 四帧一循环(每帧停 4 个物理帧, 第 16 帧回到第一张); 残影比本体晚 2 帧(第 1 帧还没出来、第 3 帧出来了, 画的是循环里晚两帧的那一张); 放开之后缩没
	var fly: SkillFx = (load(SORCERESS_FX + "fireball.tscn") as PackedScene).instantiate()
	main.add_child(fly)
	var body := fly.get_node("Body") as FxLayer
	var ghost := fly.get_node("Ghost2") as FxLayer
	var seen := {}
	for i in 20:
		if [0, 3, 4, 5, 7, 8, 15, 16, 19].has(i):
			seen[i] = body.frames.find(body.texture)
		if i == 1:
			seen["ghost1"] = ghost.visible
		if i == 5:
			# 本体第 5 帧画第 2 张, 残影才活了 3 帧: 还在第 1 张; 摆在后面、压暗
			seen["ghost5"] = ghost.visible and ghost.texture == body.frames[0] and body.texture == body.frames[1] and ghost.position.x < body.position.x and ghost.modulate.a < 0.7
		await _step(1)
	fly.release()
	await _step(9)
	var k_fly := fly._shrink()
	var breathe := 1.0 + body.breathe_x * sin(TAU * body.breathe_hz * fly._t)
	_check(seen[0] == 0 and seen[3] == 0 and seen[4] == 1 and seen[7] == 1 and seen[8] == 2 and seen[15] == 3 and seen[16] == 0 and seen[19] == 0
		and seen[5] == 1 and seen["ghost1"] == false and seen["ghost5"] == true and body.visible and k_fly < 0.7 and body.scale.x < body._scale0.x * 0.75
		and absf(body.scale.x - body._scale0.x * breathe * k_fly) < 0.001,
		"SKILL FX: the fireball's painted head cycles four pictures four physics frames each (0 / 0 / 1 / 1 / 2 / 3 / 0 / 0 at frames 0 ~ 19), its after-image sits two frames behind (not yet born at frame 1; at frame 5 the head is on its 2nd picture while the after-image is still on the 1st, drawn behind and dimmer) and, once let go, the head shrinks with k (a quarter gone 9 frames into its 0.25 s)  [%s]" % str(seen))
	fly.queue_free()
	await _step(1)

	# ---- 炸开: 六格按 2-3-4-5-7-9 停(第 0 / 2 / 5 / 9 / 14 / 21 帧各换一格, 之间不换), 活满 0.5 秒(第 30 帧)就藏起来、不走时间了
	var boom: SkillFx = (load(SORCERESS_FX + "fireball_hit.tscn") as PackedScene).instantiate()
	main.add_child(boom)
	var burst := boom.get_node("Burst") as FxLayer
	var order := {}
	for i in 33:
		if [0, 1, 2, 4, 5, 8, 9, 13, 14, 20, 21, 29].has(i):
			order[i] = burst.frames.find(burst.texture)
		if i == 29:
			order["shown"] = burst.visible and boom.visible
		if i == 31:
			order["hidden"] = (not burst.visible) and (not boom.visible) and not boom.is_physics_processing()
		await _step(1)
	_check(order[0] == 0 and order[1] == 0 and order[2] == 1 and order[4] == 1 and order[5] == 2 and order[8] == 2 and order[9] == 3 and order[13] == 3
		and order[14] == 4 and order[20] == 4 and order[21] == 5 and order[29] == 5 and order["shown"] == true and order["hidden"] == true,
		"SKILL FX: the explosion's painted burst steps through its six pictures on 2-3-4-5-7-9 physics frames and, its 0.5 s over, hides and stops ticking  [%s]" % str(order))
	boom.queue_free()
	await _step(1)

	# ---- 落雷: 四道形状噼啪地跳(0 ~ 2 第 1 道、第 3 帧不画、4 ~ 7 第 2 道、8 ~ 11 第 3 道、13 起第 4 道、18 起第 4 道压到四成亮), 播完就藏;
	#      地上的劈痕留着(linger 3 秒, 这段时间里根节点还在走时间), 留完也藏、停; 这之后再放开它, 一收尾的工夫就没了
	var thunder: SkillFx = (load(SORCERESS_FX + "thunder.tscn") as PackedScene).instantiate()
	main.add_child(thunder)
	var bolt := thunder.get_node("Bolt") as FxLayer
	var decal := thunder.get_node("Decal") as FxLayer
	var thunder_rune := thunder.get_node("RuneFlat/Rune") as FxLayer
	var forks := {}
	for i in 200:
		if [0, 2, 3, 4, 8, 13, 18, 29].has(i):
			forks[i] = [bolt.frames.find(bolt.texture) if bolt.visible else -1, bolt.modulate.a]
		if i == 31:
			# 播完了: 留着的劈痕还在, 别的不留的层都藏了(法阵也是——它淡完了还得藏起来)
			forks["after"] = thunder.visible and thunder.is_physics_processing() and decal.visible and not bolt.visible and not thunder_rune.visible and decal.modulate.a > 0.99
		if i == 135:
			# 2.25 秒: 劈痕从 1.7 秒起淡到 3 秒(这时候还剩六成上下), 别的早就没了
			forks["lingered"] = decal.visible and decal.modulate.a > 0.4 and decal.modulate.a < 0.7 and thunder.visible and not bolt.visible
		await _step(1)
	_check(forks[0][0] == 0 and forks[2][0] == 0 and forks[3][0] == -1 and forks[4][0] == 1 and forks[8][0] == 2 and forks[13][0] == 3 and forks[18][0] == 3
		and absf(forks[0][1] - 1.0) < 0.001 and absf(forks[18][1] - 0.4 * (1.0 - (0.3 - 0.27) / (0.49 - 0.27))) < 0.005 and forks[29][0] == 3 and forks[29][1] < 0.05
		and forks["after"] == true and forks["lingered"] == true,
		"SKILL FX: the bolt flickers frame by frame (picture 1 on frames 0 ~ 2, off on 3, picture 2 on 4, 3 on 8, 4 from 13, dimmed to 40%% from 18 - on top of the fade that starts at 0.27 s - and all but gone by 29); once its 0.5 s is over the bolt and the rune are hidden while the effect keeps ticking for the ground mark it leaves  [%s]" % str(forks))
	await _step(20)
	var done := (not thunder.visible) and (not thunder.is_physics_processing())
	thunder.release()
	var gone_thunder := (not is_instance_valid(thunder)) or (await _until_freed(thunder, 30))
	_check(done and gone_thunder, "SKILL FX: when the 3 s of lingering is over the thunder hides and stops, and letting it go after that frees it within the usual 0.25 s")

	# ---- ArtFx 放的(技能的 fx.hit / fx.cast 就是这么放的): 活到 total_time(播完 + 留着的 + 粒子的尾巴 0.45 秒)才没——痕迹还在的时候它不会先把场景放掉
	var layer_node := Node2D.new()
	main.add_child(layer_node)
	var wrapped := ArtFx.spawn(layer_node, Vector2.ZERO, ArtFx.parse({"scene": SORCERESS_FX + "thunder.tscn"}, "probe", _quiet()))
	var inner: SkillFx = _fx_of(wrapped, "thunder") if wrapped != null else null
	var total_time := inner.total_time() if inner != null else -1.0
	for i in 60:
		await _step(1)
	var still := is_instance_valid(wrapped) and inner != null and is_instance_valid(inner) and inner.visible
	var gone := (not still) or (await _until_freed(wrapped, int(total_time * 60.0) + 30))
	_check(total_time > 3.9 and total_time < 4.0 and still and gone,
		"SKILL FX: a one-shot effect spawned by ArtFx lives its total time (0.5 + 3.0 lingering + 0.45 tail = 3.95 s), not the 1 s a plain scene gets - at 1 s the mark is still there, then the wrapper frees it")
	if is_instance_valid(layer_node):
		layer_node.queue_free()

	# ---- 冰柱: 三个阶段按 3-4 帧升出来、长成就不换了; 头 0.2 秒画面在抖(同一帧永远挪到同一个地方, 过了时限回到原位); 法阵压在外层的空节点上
	var pillar: SkillFx = (load(SORCERESS_FX + "ice_pillar.tscn") as PackedScene).instantiate()
	main.add_child(pillar)
	var crystal := pillar.get_node("Pillar") as FxLayer
	var rune_node := pillar.get_node("RuneFlat") as Node2D
	var rune := pillar.get_node("RuneFlat/Rune") as FxLayer
	var rise := {}
	for i in 16:
		if [0, 2, 3, 6, 7, 15].has(i):
			rise[i] = crystal.frames.find(crystal.texture)
		if i == 4:
			var n := i
			rise["shake"] = not crystal.position.is_equal_approx(crystal._home) and (crystal.position - crystal._home).distance_to(Vector2(FxLayer._jitter(n, 1.7) - 0.5, FxLayer._jitter(n, 9.1) - 0.5) * 2.0 * crystal.shake) < 0.001
		if i == 15:
			rise["still"] = crystal.position == crystal._home
		await _step(1)
	_check(rise[0] == 0 and rise[2] == 0 and rise[3] == 1 and rise[6] == 1 and rise[7] == 2 and rise[15] == 2 and rise["shake"] == true and rise["still"] == true
		and rune.get_parent() == rune_node and rune_node.scale.y < 0.5 and rune_node.scale.x == 1.0 and absf(rune.scale.x - rune.scale.y) < 0.001,
		"SKILL FX: the pillar rises in three stages (3 then 4 physics frames) and then holds; it shakes for its first 0.2 s by a per-frame offset and is back home after; its rune spins as a round picture inside a flattened parent")
	# 放开: 下一帧就换成碎掉的那一段、放大 1.3(宽度跟 1.3 倍): 塌成残根停 2 帧、炸开停 3 帧、第 6 帧起是散开的那一格; 法阵跟着 k 淡(收 0.6 秒, k 按平方退);
	# 0.33 秒的时候还在(散开的那一格、法阵淡了三成), 0.6 秒之后没
	var rune_alpha := rune.modulate.a
	var width := crystal.scale.x
	pillar.release()
	await _step(1)
	var stump := crystal.release_frames.find(crystal.texture) == 0 and absf(crystal.scale.x / width - 1.3) < 0.01
	await _step(2)
	var blown := crystal.release_frames.find(crystal.texture) == 1
	await _step(3)
	var scattered := crystal.release_frames.find(crystal.texture) == 2
	var k_p := pillar._shrink()
	var faded := absf(rune.modulate.a / rune_alpha - k_p) < 0.001
	await _step(14)
	var kept := is_instance_valid(pillar) and pillar.visible and crystal.release_frames.find(crystal.texture) == 2 and pillar._shrink() < 0.75
	var gone_pillar := (not is_instance_valid(pillar)) or (await _until_freed(pillar, 25))
	_check(stump and blown and scattered and faded and kept and absf(k_p - 0.972) < 0.002 and gone_pillar,
		"SKILL FX: a pillar that was let go swaps to its shatter sequence at once (1.3 times wide): the collapsed stump for 2 physics frames, the bursting picture for 3, the scattered one from the 6th; its rune fades with k (0.972 at 0.1 s, under 0.75 at 0.33 s - it takes the pillar's 0.6 s, not the usual 0.25 s) and the whole thing frees itself once that is over  [%s / %s / %s / %s / %s / %.3f / %s, texture %s, scale %.3f, rune %.3f]" % [stump, blown, scattered, faded, kept, k_p, gone_pillar, crystal.texture.resource_path.get_file() if is_instance_valid(crystal) else "-", crystal.scale.x / width if is_instance_valid(crystal) else -1.0, rune.modulate.a / rune_alpha if is_instance_valid(rune) else -1.0])

	# ---- 持续区域每换一个节拍叫画面 beat() 一下: 空间裂缝每半秒打一下, 第二、第三下的那一帧 since_beat 归零(出现的那一下不算)
	var rift := SkillDB.skill("void_rift")
	var target := _dummy(main, 584.0)
	var taken := [0]
	target.hit_taken.connect(func(_t: Entity, _atk: Entity, _h: Hitbox) -> void: taken[0] += 1)
	await _cast_now(main, SkillDB.attack(rift, 1))
	var opened := await _until(func() -> bool: return not battle.hazards.is_empty() and battle.hazards[0] is Field, 30)
	var field: Field = battle.hazards[0] if opened else null
	var crack: SkillFx = _fx_of(field, "rift") if field != null else null
	var at_open := crack.since_beat() if crack != null else -2.0
	var first_at := -1
	var wraps := 0
	var hits_at_beats: Array = []
	var last := -1.0
	for i in 75:
		await _step(1)
		if crack == null or not is_instance_valid(crack):
			break
		var s := crack.since_beat()
		if last < 0.0 and s >= 0.0:
			first_at = i
			hits_at_beats.append(taken[0])
		elif last >= 0.0 and s < last:
			wraps += 1
			hits_at_beats.append(taken[0])
		last = s
	_check(opened and crack != null and at_open == -1.0 and first_at >= 27 and first_at <= 33 and wraps == 1 and hits_at_beats == [2, 3] and taken[0] == 3,
		"FIELD BEAT: the rift's field beats its effect on every strike but the first - since_beat is -1 when it opens, first reads 0 on the frame of the 2nd strike (half a second in) and drops back on the 3rd;  [first at %d, wraps %d, hits %s]" % [first_at, wraps, str(hits_at_beats)])
	await _clear_field(main)
	await _drop(main)
