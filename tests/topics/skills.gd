extends "res://tests/harness.gd"
## 测试的主题之一: 技能 / 连击 / 指令 / 冲刺 / 倒地 / 后摇取消 / 读条 / 冷却缩减。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

## 测试用的画面: 有 cast 这个动作的(场景里的精灵图 / 骨架里做了读条动作的那种)。记下最后一次 play 的动作和是不是从头播
class CastAnim extends EntityAnim:
	var restarted := false

	func play(action: StringName, restart := false) -> void:
		restarted = restart
		super(action, restart)

	func has_animation(action: StringName) -> bool:
		return action == &"cast"

# ---------------------------------------------------------------- 技能配置
## data/skills.json 能读出来, 而且每一项都写得对(技能树连通、前置在旁边的格子里、数值按等级在涨);
## 按等级拼出来的攻击数据 / 增益 / 提示框里的数值行是对的; 写错的地方 SkillDB 会报出来
func _test_skills_config() -> void:
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty(), "SKILL CONFIG: skills.json loads without errors  %s" % str(SkillDB.errors))
	var ids := SkillDB.ids()
	_check(ids.size() == 86, "SKILL CONFIG: the database holds the configured skills (%d)" % ids.size())
	var same := true
	var fields_ok := true
	var growth_ok := true
	var types_used := {}
	var cells := {}
	for id in ids:
		var def := SkillDB.skill(id)
		same = same and SkillDB.skill(def.id) == def
		fields_ok = fields_ok and def.display_name != "" and def.desc != "" and load(def.icon) is Texture2D
		fields_ok = fields_ok and def.max_rank >= 1 and def.req_level >= 1 and def.sp_cost(1) > 0
		for key in def.stats:
			fields_ok = fields_ok and ItemDB.STAT_INFO.has(key)
		match def.type:
			SkillDef.Type.ATTACK:
				fields_ok = fields_ok and not def.hits.is_empty() and def.mp.at(1) > 0.0 and def.cooldown > 0.0
				# 最后一段不比第一段轻; 伤害按等级在涨(召唤物那一段拿自己的攻击打, 没有伤害, 不算在内; 只召怪的技能也没有)
				var strikes: Array = def.hits.filter(func(h: Dictionary) -> bool: return h["kind"] != AttackDef.Kind.SUMMON)
				if strikes.is_empty():
					fields_ok = fields_ok and def.hits.size() == 1 and def.hits[0]["kind"] == AttackDef.Kind.SUMMON
				else:
					var first: SkillDef.Scaled = strikes[0]["damage"]
					var last: SkillDef.Scaled = strikes[strikes.size() - 1]["damage"]
					growth_ok = growth_ok and last.at(1) >= first.at(1) and last.at(def.max_rank) > last.at(1)
			SkillDef.Type.BUFF:
				fields_ok = fields_ok and (not def.stats.is_empty() or def.heals or not def.shields.is_empty())
			SkillDef.Type.PASSIVE:
				fields_ok = fields_ok and not def.stats.is_empty() and not def.heals
		types_used[def.type] = true
		cells[def.pos] = true
	_check(same, "SKILL CONFIG: skill ids are unique (an id always returns the same skill)")
	_check(fields_ok, "SKILL CONFIG: every skill has a name, a description, a loadable icon and the fields its type needs")
	_check(growth_ok, "SKILL CONFIG: attack skills hit harder with every rank")
	_check(types_used.size() == 4, "SKILL CONFIG: there are attack, buff, passive and force skills")
	# 不同职业互斥的技能共用格子: 一个人物永远只看得到其中一个(SkillDB._shown_together), 别的技能各占一格
	var shared_ok := true
	var pairs := 0
	for a: SkillDef in SkillDB.skills():
		for b: SkillDef in SkillDB.skills():
			if a == b or a.pos != b.pos:
				continue
			pairs += 1
			shared_ok = shared_ok and a.owner_class != "" and b.owner_class != "" and not SkillDB._shown_together(a, b)
	_check(cells.size() == 40 and pairs == 198 and shared_ok, "SKILL CONFIG: only mutually exclusive classes share cells (one pair, two groups of three, seven of four and five of five)")
	var size := SkillDB.tree_size()
	_check(size.x <= SkillDB.TREE_COLS and size.y <= SkillDB.TREE_ROWS, "SKILL CONFIG: the tree fits the skill window (%d x %d)" % [size.x, size.y])
	# 前置: 都在相邻的格子里(连线才看得清), 等级要求不比后面的技能高
	var links_ok := true
	for def in SkillDB.skills():
		for r in def.requires:
			var other := SkillDB.skill(str(r["id"]))
			var step := other.pos - def.pos
			links_ok = links_ok and absi(step.x) <= 1 and absi(step.y) <= 1 and other.req_level <= def.req_level
	_check(links_ok, "SKILL CONFIG: every prerequisite sits in a neighbouring cell and needs no higher level than the skill itself")
	_check(SkillDB.start_sp() >= SkillDB.skill("rising_slash").sp_cost(1) + SkillDB.skill("war_cry").sp_cost(1), "SKILL CONFIG: the starting SP buys one attack skill and one buff at rank 1")
	# 魔法技能: 百分比按魔法攻击力算
	var wave := SkillDB.skill("wave_slash")
	_check(wave.magic and not SkillDB.skill("rising_slash").magic and SkillDB.attack(wave, 2).magic and not SkillDB.attack(SkillDB.skill("rising_slash"), 2).magic,
		"SKILL CONFIG: a skill with \"magic\": true is flagged as magic damage on every hit; the others stay physical")

	# 按等级拼出来的数据
	var triple := SkillDB.skill("triple_slash")
	var a := SkillDB.attack(triple, 4, 1.5)
	_check(a.damage == 24 and a.segments.size() == 2 and a.segments[0].damage == 24 and a.segments[1].damage == 38, "SKILL CONFIG: attack() scales every hit with the rank and the damage bonus (rank 4 x 1.5: 24, 24, 38)")
	_check(is_equal_approx(a.active_to, 0.16) and is_equal_approx(a.segments[0].active_from, 0.2) and is_equal_approx(a.segments[1].active_to, 0.48) and is_equal_approx(a.duration, 0.5)
		and is_equal_approx(a.lunge, 384.0) and a.skill == "triple_slash" and a.segments[1].skill == "triple_slash", "SKILL CONFIG: the attack carries the hit windows, the cast's timing, the lunge and the skill id")
	_check(SkillDB.sp_spent(triple, 3) == 75 and SkillDB.sp_spent(SkillDB.skill("frenzy"), 3) == 105, "SKILL CONFIG: SP spent adds up rank by rank (30 + 35 + 40 = 105)")
	var cry := SkillDB.buff(SkillDB.skill("war_cry"), 2)
	_check(cry["time"] == 11.0 and cry["stats"] == {"atk": 20.0} and cry["heal"] == 0.0, "SKILL CONFIG: buff() gives the duration and the stat bonuses of a rank")
	var wind := SkillDB.buff(SkillDB.skill("second_wind"), 3)
	_check(wind["time"] == 0.0 and wind["heal"] == 36.0 and (wind["stats"] as Dictionary).is_empty(), "SKILL CONFIG: a heal-only buff has no duration and no stat bonuses")
	_check(SkillDB.passive_stats(SkillDB.skill("iron_body"), 4) == {"hp": 17.0, "def": 5.0}, "SKILL CONFIG: passive_stats() gives a passive's bonuses at a rank")
	_check(SkillDB.value_lines(SkillDB.skill("rising_slash"), 3) == [{"label": "Damage", "text": "38%  (43%)"}], "SKILL CONFIG: value lines show the current rank and the next one")
	_check(SkillDB.value_lines(SkillDB.skill("rising_slash"), 0)[0]["text"] == "28%  (33%)" and SkillDB.value_lines(SkillDB.skill("rising_slash"), 10)[0]["text"] == "73%",
		"SKILL CONFIG: an unlearned skill shows ranks 1 and 2, a maxed one only its value")
	_check(SkillDB.value_lines(SkillDB.skill("frenzy"), 1).size() == 4, "SKILL CONFIG: a buff lists its duration and every stat it changes")
	var keys_ok := true
	for i in SkillBook.SLOT_COUNT:
		keys_ok = keys_ok and InputMap.has_action("skill_%d" % (i + 1)) and SkillDB.slot_key(i) != ""
	for i in SkillBook.SLOT_COUNT - 1:
		keys_ok = keys_ok and SkillDB.slot_key(i) != SkillDB.slot_key(i + 1)
	_check(keys_ok, "SKILL CONFIG: every bar slot has a key of its own, read from the input map (%s)" % SkillDB.slot_key(0))

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	SkillDB._reset()
	SkillDB._parse({
		"sp": {"start": -5, "bonus": 1},
		"commands": {"window": 0, "extra": true},
		"basic": {
			"hold": 0.5,
			"combo_hold": -1,
			"ground": [
				{"anim": "moonwalk", "from": 0.3, "to": 0.2, "box": [1, 2, 0, 10], "damage": -5, "knockback": "far", "cancel_from": 0.1},
				"not a dict",
				{"from": 0.5, "to": 0.6},
				{"duration": 0, "cancel_from": -3},
				{},
			],
			"air": "nope",
		},
		"skills": [
			{"id": "ok_slash", "name": "OK Slash", "type": "attack", "icon": "res://icon.svg", "pos": [2, 0], "max_rank": 5, "req_sp": 10, "mp": 5, "cooldown": 2, "command": "↓→+attack",
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": [30, 5]}]},
			{"id": "ok_slash", "name": "Duplicate", "type": "passive", "icon": "res://icon.svg", "stats": {"atk": 1}},
			{"id": "", "name": "No Id", "type": "passive", "icon": "res://icon.svg", "stats": {"atk": 1}},
			{"id": "bad_type", "name": "Bad Type", "type": "spell", "icon": "res://icon.svg"},
			{"id": "no_icon", "name": "No Icon", "type": "passive", "pos": [0, 1], "stats": {"atk": 1}},
			{"id": "typo_field", "name": "Typo", "type": "passive", "icon": "res://icon.svg", "pos": [1, 1], "stats": {"atk": 1}, "colddown": 3},
			{"id": "bad_stats", "name": "Bad Stats", "type": "passive", "icon": "res://icon.svg", "pos": [2, 1], "stats": {"luck": 1}},
			{"id": "empty_stats", "name": "Empty Stats", "type": "passive", "icon": "res://icon.svg", "pos": [3, 1]},
			{"id": "bad_sp", "name": "Bad SP", "type": "passive", "icon": "res://icon.svg", "pos": [4, 1], "stats": {"atk": 1}, "max_rank": 5, "req_sp": [10, -4]},
			{"id": "bad_rank", "name": "Bad Rank", "type": "passive", "icon": "res://icon.svg", "pos": [0, 2], "stats": {"atk": 1}, "max_rank": 0, "req_level": 0},
			{"id": "bad_pos", "name": "Bad Pos", "type": "passive", "icon": "res://icon.svg", "stats": {"atk": 1}, "pos": [9, 1], "command": "↓+skill_1"},
			{"id": "no_hits", "name": "No Hits", "type": "attack", "icon": "res://icon.svg", "pos": [1, 2]},
			{"id": "bad_hits", "name": "Bad Hits", "type": "attack", "icon": "res://icon.svg", "pos": [2, 2], "mp": -3, "cooldown": -1, "command": "→↓+attack",
				"magic": "yes", "cast": {"anim": "moonwalk", "duration": 0}, "fx": {"color": "blue", "size": 0},
				"hits": [
					{"from": 0.3, "to": 0.2, "box": [0, 0, 50], "damage": [-5]},
					{"from": 0.2, "to": 0.6, "box": "nope", "damage": 10},
					{"from": 0.1, "to": 0.2, "damage": 10, "pow": 3},
					"not a dict",
				]},
			{"id": "bad_buff", "name": "Bad Buff", "type": "buff", "icon": "res://icon.svg", "pos": [3, 2], "time": 0, "command": "↑+jump"},
			{"id": "ok_heal", "name": "OK Heal", "type": "buff", "icon": "res://icon.svg", "pos": [4, 2], "heal": 20},
			{"id": "ok_cry", "name": "OK Cry", "type": "buff", "icon": "res://icon.svg", "pos": [0, 3], "time": 5, "stats": {"atk": 3}},
			{"id": "bad_req", "name": "Bad Req", "type": "passive", "icon": "res://icon.svg", "pos": [1, 3], "stats": {"atk": 1},
				"requires": [{"id": "no_such", "rank": 1}, {"id": "ok_cry", "rank": 9}, "nope"]},
			{"id": "self_req", "name": "Self Req", "type": "passive", "icon": "res://icon.svg", "pos": [2, 3], "stats": {"atk": 1}, "requires": [{"id": "self_req", "rank": 1}]},
			{"id": "loop_a", "name": "Loop A", "type": "passive", "icon": "res://icon.svg", "pos": [3, 3], "stats": {"atk": 1}, "requires": [{"id": "loop_b", "rank": 1}]},
			{"id": "loop_b", "name": "Loop B", "type": "passive", "icon": "res://icon.svg", "pos": [4, 3], "stats": {"atk": 1}, "requires": [{"id": "loop_a", "rank": 1}]},
			{"id": "upside", "name": "Upside", "type": "passive", "icon": "res://icon.svg", "stats": {"atk": 1}, "req_level": 3,
				"requires": [{"id": "ok_cry", "rank": 1, "level": 2}], "pos": [0, 0]},
			{"id": "crowded", "name": "Crowded", "type": "passive", "icon": "res://icon.svg", "stats": {"atk": 1}, "pos": [0, 0]},
			"not a dict",
		],
	})
	SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := SkillDB.errors
	_check(SkillDB.ids().size() == 19 and SkillDB.has("ok_slash") and SkillDB.has("ok_heal") and not SkillDB.has("bad_type"), "SKILL VALIDATION: a broken config is reported instead of crashing (%d skills kept)" % SkillDB.ids().size())
	_check(bad.size() == 56 and str(bad).contains("重复") and str(bad).contains("colddown") and str(bad).contains("绕成了一个圈") and str(bad).contains("moonwalk")
		and str(bad).contains("\\'crowded\\': pos (0, 0) 和技能 \\'upside\\'") and str(bad).contains("增益技能要有 stats") and str(bad).contains("magic 只能是 true / false")
		and str(bad).contains("cancel_from(0.10) 不能早于 to(0.30)") and str(bad).contains("basic.air 不是一个对象") and str(bad).contains("commands 里有不认识的字段 \\'extra\\")
		and str(bad).contains("被动技能放不出来, 不能配指令"),
		"SKILL VALIDATION: all %d problems in the broken config are reported (expected 56)  %s" % [bad.size(), str(bad)])
	_check(SkillDB.skill("bad_rank").max_rank == 1 and SkillDB.skill("bad_rank").req_level == 1 and is_equal_approx(SkillDB.skill("bad_sp").req_sp.at(5), 0.0)
		and is_equal_approx(SkillDB.skill("bad_sp").req_sp.at(1), 10.0) and is_equal_approx(SkillDB.skill("bad_sp").req_sp.at(3), 5.0) and str(bad).contains("req_sp 在 5 级的值 要是一个 >= 0 的数"),
		"SKILL VALIDATION: a rank count below 1 falls back to 1; a cost that goes negative at a higher rank is reported and held at 0 for that rank (rank 1 keeps its value)")
	# 普通攻击和指令写坏了: 段照样留着(坏值换成能用的), 没有指令的技能就是没有指令
	var junk_steps := SkillDB.basic_steps()
	_check(junk_steps.size() == 4 and is_equal_approx(junk_steps[0].active_to, 0.3) and junk_steps[0].damage == 10 and is_equal_approx(junk_steps[0].cancel_from, 0.3)
		and is_equal_approx(junk_steps[1].active_to, 0.4) and is_equal_approx(junk_steps[2].duration, 0.4) and SkillDB.basic_air() != null and SkillDB.basic_air().anim == "attack_air"
		and is_equal_approx(SkillDB.combo_hold(), 0.0) and is_equal_approx(SkillDB.command_window(), 0.3),
		"SKILL VALIDATION: broken basic attacks still produce usable steps (a closed hit window, the default damage, duration 0 -> 0.4), a bad window falls back to the default")
	_check(SkillDB.skill("ok_slash").command_dirs == PackedStringArray(["move_down", "move_right"]) and SkillDB.skill("ok_slash").command_key == "attack"
		and SkillDB.skill("bad_hits").command_dirs == PackedStringArray(["move_right", "move_down"]) and SkillDB.skill("bad_buff").command_key == "jump"
		and not SkillDB.skill("bad_pos").has_command(),
		"SKILL VALIDATION: a well-formed command is kept even on a broken skill; a passive keeps none")
	var junk_ok := true
	for id in SkillDB.ids():
		var def := SkillDB.skill(id)
		if def.type == SkillDef.Type.ATTACK and not def.hits.is_empty():
			junk_ok = junk_ok and SkillDB.attack(def, 1) != null
		elif def.type == SkillDef.Type.BUFF:
			junk_ok = junk_ok and SkillDB.buff(def, 1) != null
	_check(junk_ok and SkillDB.start_sp() == 0 and not SkillDB.skill("bad_hits").magic, "SKILL VALIDATION: broken skills still produce usable data; a broken sp block falls back to 0, a bad magic flag to false")
	# 重新读真正的配置
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.ids() == ids and SkillDB.basic_steps().size() == 3, "SKILL VALIDATION: the real config loads again after the broken one")

	# 指令写错了: 每一种写法各报一条, 写错的技能就没有指令; 重复的指令、被动技能上的指令也报
	var cmd_skill := func(id: String, pos: Array, command, kind := "attack") -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "type": kind, "icon": "res://icon.svg", "pos": pos}
		if command != null:
			raw["command"] = command
		if kind == "attack":
			raw["hits"] = [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}]
		else:
			raw["stats"] = {"atk": 1}
		return raw
	SkillDB._reset()
	SkillDB._parse({
		"basic": {"ground": [{}], "air": {}},
		"skills": [
			cmd_skill.call("c_no_plus", [0, 0], "↓attack"),
			cmd_skill.call("c_arrow", [1, 0], "x+attack"),
			cmd_skill.call("c_none", [2, 0], "+attack"),
			cmd_skill.call("c_long", [3, 0], "←↑→↓←+attack"),
			cmd_skill.call("c_key", [4, 0], "↓+kick"),
			cmd_skill.call("c_type", [0, 1], 5),
			cmd_skill.call("c_passive", [1, 1], "↓+attack", "passive"),
			cmd_skill.call("c_dup_a", [2, 1], "↓+skill_1"),
			cmd_skill.call("c_dup_b", [3, 1], "↓+skill_1"),
			cmd_skill.call("c_ok", [4, 1], "↓→+skill_2"),
			cmd_skill.call("c_same", [0, 2], "↑↑+attack"),
			cmd_skill.call("c_dash", [1, 2], "→→+attack"),
			cmd_skill.call("c_dash_left", [2, 2], "←←+attack"),
			cmd_skill.call("c_dash_jump", [3, 2], "→→+jump"),
		],
	})
	SkillDB._loaded = true
	var cmd_errors := SkillDB.errors
	var broken_ok := true
	for id in ["c_no_plus", "c_arrow", "c_none", "c_long", "c_key", "c_type", "c_passive"]:
		broken_ok = broken_ok and SkillDB.has(id) and not SkillDB.skill(id).has_command()
	_check(bad.size() == 56 and SkillDB.basic_steps().size() == 1 and SkillDB.basic_air() != null and SkillDB.basic_steps()[0].box == AttackDef.new().box,
		"SKILL VALIDATION: a basic step may leave every field out (then AttackDef's defaults apply)")
	_check(cmd_errors.size() == 10 and str(cmd_errors).contains("方向+按键") and str(cmd_errors).contains("只能是 ← ↑ → ↓") and str(cmd_errors).contains("至少要有一个方向")
		and str(cmd_errors).contains("最多 4 个") and str(cmd_errors).contains("kick") and str(cmd_errors).contains("不是一个字符串") and str(cmd_errors).contains("被动技能放不出来")
		and str(cmd_errors).contains("指令 \\'↓+skill_1\\' 和技能 \\'c_dup_a\\' 的重复了") and str(cmd_errors).count("攻击键是跑攻") == 2,
		"SKILL VALIDATION: every malformed command is reported (no +, unknown arrow, no direction, too long, unknown key, not a string), so is a duplicate, one on a passive, or a double left / right + attack (that is the dash attack) (%d)" % cmd_errors.size())
	_check(broken_ok and not SkillDB.skill("c_dash").has_command() and not SkillDB.skill("c_dash_left").has_command()
		and SkillDB.skill("c_dup_a").has_command() and SkillDB.skill("c_dup_b").command_key == "skill_1" and SkillDB.skill("c_ok").command_dirs == PackedStringArray(["move_down", "move_right"])
		and SkillDB.skill("c_same").command_dirs == PackedStringArray(["move_up", "move_up"])
		and SkillDB.skill("c_dash_jump").command_dirs == PackedStringArray(["move_right", "move_right"]) and SkillDB.skill("c_dash_jump").command_key == "jump"
		and SkillDB.command_text(SkillDB.skill("c_ok")) == "↓→ + E",
		"SKILL VALIDATION: a malformed command leaves its skill without one; well-formed ones (duplicates included, the same arrow twice, double right + jump) are kept")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.ids() == ids, "SKILL VALIDATION: the real config loads again after the broken commands")
	# 公开的函数自己读表(文件头的规矩): _reset() 之后直接问, 给的是真表里的, 不是空的
	SkillDB._reset()
	var lazy_granted: Array[String] = []
	for job in JobDB.classes():
		lazy_granted += SkillDB.granted_skills(job.id)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(not lazy_granted.is_empty() and SkillDB.errors.is_empty(), "SKILL VALIDATION: granted_skills loads the table itself - asked right after a reset it gives the real config's granted skills  [%s]" % str(lazy_granted))

# ---------------------------------------------------------------- 技能书的规则(纯数据)
## SkillBook 是纯数据: SP、学 / 退的条件、重置、技能栏、冷却, 不依赖场景
func _test_skill_book() -> void:
	var book := SkillBook.new()
	book.sp_total = 35
	_check(book.sp_left() == 35 and book.rank("rising_slash") == 0 and not book.is_learned("rising_slash") and book.hotbar.size() == SkillBook.SLOT_COUNT, "BOOK: a new book starts with its SP, nothing learned, an empty bar")
	_check(book.learn("rising_slash", 1) and book.rank("rising_slash") == 1 and book.sp_left() == 20, "BOOK: learning a rank spends its SP (35 -> 20)")
	_check(not book.learn("triple_slash", 1) and book.why_not_learn("triple_slash", 1) == "Requires Lv.5", "BOOK: a skill needs the character's level")
	_check(not book.learn("triple_slash", 5) and book.why_not_learn("triple_slash", 5) == "Requires Rising Slash Lv.3", "BOOK: ...and its prerequisites")
	_check(not book.learn("focus", 30) and book.why_not_learn("focus", 30) == "Requires Basic Mastery Lv.3", "BOOK: a passive is learned under the same rules")
	_check(book.learn("war_cry", 1) and book.sp_left() == 0, "BOOK: a buff is learned like an attack (35 -> 0)")
	_check(not book.learn("basic_mastery", 1) and book.why_not_learn("basic_mastery", 1) == "Not enough SP", "BOOK: no SP left -> no learning")
	_check(book.forget("war_cry") and book.sp_left() == 20 and not book.is_learned("war_cry"), "BOOK: forgetting the last rank refunds it")
	book.add_sp(200)
	_check(book.sp_left() == 220 and book.learn("rising_slash", 1) and book.learn("rising_slash", 1) and book.rank("rising_slash") == 3, "BOOK: add_sp raises the budget; Rising Slash goes to Lv.3")
	_check(book.learn("triple_slash", 5) and book.sp_left() == 165, "BOOK: with Rising Slash Lv.3, Triple Slash can be learned")
	# 退: 别的已学技能把它当前置时, 不能退到那个前置要求的等级以下
	_check(book.why_not_forget("rising_slash") == "Needed by Triple Slash" and not book.forget("rising_slash") and book.rank("rising_slash") == 3, "BOOK: a skill others depend on cannot be forgotten below their requirement")
	_check(book.forget("triple_slash") and not book.is_learned("triple_slash"), "BOOK: the dependent skill can be forgotten first")
	_check(book.forget("rising_slash") and book.rank("rising_slash") == 2, "BOOK: ...and then the prerequisite can come down")
	_check(book.why_not_forget("rising_slash") == "" and book.forget("rising_slash") and book.forget("rising_slash") and book.why_not_forget("rising_slash") == "Not learned" and not book.forget("rising_slash"),
		"BOOK: ranks come off one at a time down to 0; nothing to forget after that")
	# 满级
	for i in 12:
		book.learn("war_cry", 30)
	_check(book.rank("war_cry") == 10 and book.why_not_learn("war_cry", 30) == "Already at max rank" and not book.learn("war_cry", 30), "BOOK: a skill stops at its max rank")
	_check(book.sp_left() == book.sp_total - SkillDB.sp_spent(SkillDB.skill("war_cry"), 10), "BOOK: SP left = SP gained - what every learned rank cost")
	# 技能栏
	_check(book.set_slot(0, "rising_slash") and book.set_slot(2, "war_cry") and book.slot_skill(0) == "rising_slash" and book.slot_of("war_cry") == 2, "BAR: an active skill goes onto the bar")
	_check(not book.set_slot(1, "basic_mastery") and book.slot_skill(1) == "", "BAR: passives cannot go on the bar")
	_check(not book.set_slot(1, "no_such_skill") and not book.set_slot(99, "war_cry") and not book.set_slot(-1, "war_cry"), "BAR: unknown skills and slots are refused")
	_check(book.set_slot(3, "war_cry") and book.slot_of("war_cry") == 3 and book.slot_skill(2) == "", "BAR: a skill lives in one slot: putting it elsewhere moves it")
	book.set_slot(1, "rising_slash")
	_check(book.slot_skill(1) == "rising_slash" and book.slot_skill(0) == "", "BAR: putting a skill that is already on the bar moves it instead of duplicating it")
	book.swap_slots(0, 3)
	_check(book.slot_skill(0) == "war_cry" and book.slot_skill(3) == "", "BAR: swapping a filled slot with an empty one moves the skill")
	book.swap_slots(0, 0)
	_check(book.slot_skill(0) == "war_cry" and not book.set_slot(0, "war_cry") and book.set_slot(1, "") and book.slot_skill(1) == "" and book.slot_of("rising_slash") == -1, "BAR: clearing a slot, and putting the same skill back where it is changes nothing")
	# 重置: 全部退到 0 级, SP 回来, 技能栏不动
	book.set_slot(1, "rising_slash")
	var total: int = book.sp_total
	book.reset_all()
	_check(book.rank("war_cry") == 0 and book.rank("rising_slash") == 0 and book.sp_left() == total and book.slot_skill(0) == "war_cry" and book.slot_skill(1) == "rising_slash",
		"RESET: everything back to Lv.0, all SP refunded, the bar keeps its skills")
	# changed: 真的改了才发, 被拒绝的不发
	var changes := [0]
	book.changed.connect(func() -> void: changes[0] += 1)
	book.set_slot(0, "")
	book.learn("rising_slash", 1)
	book.forget("rising_slash")
	book.learn("triple_slash", 1)
	book.forget("war_cry")
	book.set_slot(1, "basic_mastery")
	book.add_sp(0)
	book.swap_slots(0, 0)
	_check(changes[0] == 3, "CHANGED: emitted once per real change, never for a refused one (%d)" % changes[0])
	# 被动的属性合计
	book.learn("basic_mastery", 1)
	book.learn("basic_mastery", 1)
	book.learn("iron_body", 1)
	_check(book.passive_stats() == {"basic": 5.0, "hp": 8.0, "def": 2.0}, "PASSIVE: the totals come from the learned passives at their rank")
	book.reset_all()
	_check(book.passive_stats().is_empty(), "PASSIVE: nothing learned -> no passive bonuses")
	# 冷却按技能记, 到时间就好了
	book.start_cooldown(SkillDB.skill("rising_slash"))
	_check(book.cooldown_left("rising_slash") > 3.8 and book.cooldown_left("war_cry") == 0.0, "COOLDOWN: tracked per skill")
	await _step(60 * 4 + 3)
	_check(book.cooldown_left("rising_slash") == 0.0, "COOLDOWN: it runs out")

# ---------------------------------------------------------------- 技能对人物的影响 / 施放
## 被动技能和增益叠进人物的能力; 放技能: 耗 MP、冷却、伤害按攻击力的百分比、击飞、多段; MP 回复; 什么时候不能放
func _test_skills_player() -> void:
	var main := await _spawn_main()
	var game := _game(main)
	var player := game.player
	var book := player.skills
	_check(book.sp_left() == SkillDB.start_sp() and player.level == 1 and player.max_mp == CharacterDB.base_stat("mp", 1) and is_equal_approx(player.mp, float(player.max_mp)),
		"SKILLS: a new player starts at Lv.1 with the starting SP (%d) and a full MP bar (%d)" % [book.sp_left(), player.max_mp])
	player.level = 30
	book.add_sp(1000)
	# 下面的期望值按 Lv.30 的四维(力量 145 / 体力 87 / 精神 87, 见 character.json)手算: 能力 = (基础值 + 加成) x (1 + 属性 / 250)
	var str30 := 1.0 + 145.0 / 250.0
	var vit30 := 1.0 + 87.0 / 250.0
	var spi30 := 1.0 + 87.0 / 250.0
	var power0: int = player.attack_power
	var def0: int = player.defense
	var hp_max0: int = player.max_hp
	var mp_max0: int = player.max_mp
	_check(power0 == roundi(112.0 * str30) and def0 == roundi(28.0 * vit30) and hp_max0 == roundi(585.0 * vit30) and mp_max0 == roundi(254.0 * spi30),
		"LEVELS: at Lv.30 the starter kit is scaled by the attributes (attack 112 -> %d, defense 28 -> %d, HP MAX 585 -> %d, MP MAX 254 -> %d)" % [power0, def0, hp_max0, mp_max0])
	_check(book.sp_left() == SkillDB.start_sp() + 1000, "SKILLS: add_sp raises the SP to spend")

	# 被动: 属性跟着变, 和装备的加成加在一起
	book.learn("basic_mastery", 30)
	book.learn("basic_mastery", 30)
	_check(player.basic_combo[0].damage == 13 and player.basic_combo[1].damage == 15 and player.basic_combo[2].damage == 19 and player.air_slash.damage == 11,
		"PASSIVE: Basic Mastery raises every hit of the basic combo (12 -> 13, 14 -> 15, 18 -> 19) and the air attack (10 -> 11) at +5%")
	book.learn("iron_body", 30)
	_check(player.max_hp == roundi(593.0 * vit30) and player.max_hp > hp_max0 and player.defense == roundi(30.0 * vit30) and player.defense > def0,
		"PASSIVE: Iron Body's HP MAX and Defense are added to the gear's, then scaled by Vitality (%d -> %d, %d -> %d)" % [hp_max0, player.max_hp, def0, player.defense])
	book.learn("swift_step", 30)
	book.learn("swift_step", 30)
	var gear_speed := float(player.inventory.stat_totals().get("move_speed", 0.0))
	_check(book.rank("swift_step") == 2 and is_equal_approx(player.move_speed, CharacterDB.move_speed() * (1.0 + (gear_speed + 1.0) / 100.0)), "PASSIVE: Swift Step adds its move speed bonus on top of the gear's")
	book.learn("clear_mind", 30)
	_check(player.max_mp == roundi(264.0 * spi30) and player.max_mp > mp_max0 and is_equal_approx(player.mp, float(player.max_mp)), "PASSIVE: Clear Mind raises MP MAX (scaled by Spirit), and MP fills the new part")
	_check(player.stat_bonuses.get("basic") == 5.0 and player.stat_bonuses.get("mp") == 10.0 and player.stat_bonuses.get("hp", 0.0) >= 58.0, "PASSIVE: passives are summed into the stat bonuses together with the gear")
	book.forget("clear_mind")
	_check(player.max_mp == mp_max0 and is_equal_approx(player.mp, float(player.max_mp)), "PASSIVE: forgetting one takes its bonus away")

	# 增益: 攻击力涨, 扣 MP, 播一个没有判定的动作; 冷却中不能再放
	book.learn("war_cry", 30)
	book.set_slot(0, "war_cry")
	_check(player.try_cast(0) and player.attack_power == roundi(127.0 * str30) and player.attack_power > power0 and player.buffs().has("war_cry") and is_equal_approx(player.mp, float(player.max_mp) - 15.0),
		"BUFF: War Cry adds its Attack bonus at once (15, scaled by Strength: %d -> %d) and costs 15 MP" % [power0, player.attack_power])
	var cast_def: AttackDef = player._segments[0]
	_check(player.state == Entity.State.ATTACK and cast_def.active_to <= cast_def.active_from, "BUFF: casting plays the cast motion, which has no hit segment")
	_check(not player.try_cast(0) and player.buffs().size() == 1 and is_equal_approx(player.mp, float(player.max_mp) - 15.0), "CAST: the same skill is blocked while it cools down")
	var opened := false   # 整个施放动作里有没有出过判定框
	for i in 40:
		await _step(1)
		opened = opened or not _strikes_of(player).is_empty()
	_check(not opened and player.state != Entity.State.ATTACK, "CAST: the cast motion ends by itself and never opens a hitbox")
	# 狂暴: 要战吼 5 级; 加攻加攻速, 防御往下掉
	for i in 4:
		book.learn("war_cry", 30)
	_check(book.rank("war_cry") == 5 and book.learn("frenzy", 30), "BUFF: Frenzy can be learned once War Cry is Lv.5")
	book.set_slot(1, "frenzy")
	var def1: int = player.defense
	_check(player.try_cast(1) and player.attack_power == roundi(167.0 * str30) and is_equal_approx(player.attack_speed, 1.06) and player.defense == roundi(25.0 * vit30) and player.defense < def1 and player.buffs().size() == 2,
		"BUFF: Frenzy adds Attack and Attack Speed but lowers Defense (scaled by Vitality: %d -> %d), and stacks with War Cry" % [def1, player.defense])
	# 等两个增益到时间(战吼 5 级 14 秒, 狂暴 8 秒): 属性回去
	await _step(60 * 14)
	_check(player.buffs().is_empty() and player.attack_power == power0 and player.defense == def1 and is_equal_approx(player.attack_speed, 1.0), "BUFF: when the time is up every bonus is gone")
	# 回血的增益
	for i in 2:
		book.learn("iron_body", 30)
	player.hp = 30
	var hp_max: int = player.max_hp
	book.set_slot(2, "second_wind")
	_check(book.learn("second_wind", 30) and player.try_cast(2) and player.hp == 30 + roundi(0.2 * hp_max) and player.buffs().is_empty(), "BUFF: Second Wind restores 20% of HP MAX at once and leaves nothing running")
	await _step(40)

	# 攻击技能: MP 不够 -> 不放, 不进冷却, 报原因; MP 自己回
	for i in 3:
		book.learn("rising_slash", 30)   # 3 级: 38%, 耗 10
	book.set_slot(1, "rising_slash")
	var reason: Array = []
	player.skill_failed.connect(func(def: SkillDef, why: String) -> void: reason.append([def.id, why]))
	player.mp = 0.0
	_check(not player.try_cast(1) and reason == [["rising_slash", "Not enough MP"]] and book.cooldown_left("rising_slash") == 0.0 and player.state != Entity.State.ATTACK,
		"CAST: not enough MP -> no cast, no cooldown, skill_failed says why")
	var before: float = player.mp
	await _step(60)
	_check(player.mp_regen > 6.0 and player.mp_regen < 7.0 and absf((player.mp - before) - player.mp_regen) < 0.01,
		"MP: regenerates over time at the character's own rate, grown with its level and Spirit (%.2f a second at Lv.30)" % (player.mp - before))
	# 放出去: 伤害 = 配置的百分比 x 攻击力, 击飞, 冷却, 耗蓝
	player.mp = float(player.max_mp)
	var slime := _spawn_monster(main, "slime", Vector2(700, 464))
	slime.max_hp = 500
	slime.hp = 500
	player.global_position = _at(main, Vector2(620, 464))
	player.facing = 1
	await _step(3)
	var hp0 := slime.hp
	var mp0: float = player.mp
	_check(player.try_cast(1) and player.state == Entity.State.ATTACK and player._segments.size() == 1 and player.battle.hazards.is_empty(), "CAST: Rising Slash starts the attack state with one hit segment (nothing released yet)")
	await _step(14)   # 判定窗口(0.12 ~ 0.24 秒)里, 已经命中
	var expected := roundi(38.0 * float(player.attack_power) / 100.0)
	_check(slime.hp == hp0 - expected and slime.height > 0.0 and slime.vz > 0.0, "CAST: Rising Slash deals its %% of the attack power (%d) and launches the target" % expected)
	_check(book.cooldown_left("rising_slash") > 3.0 and absf(player.mp - (mp0 - 10.0 + player.mp_regen * 14.0 / 60.0)) < 0.05,
		"CAST: the cooldown runs and MP went down by the skill's cost (10, plus the regeneration of these 14 frames)")
	await _step(60)
	_check(slime.hp == hp0 - expected and player.battle.hazards.is_empty(), "CAST: a one-segment skill hits a target once")
	slime.free()
	# 多段: 三连斩 3 段各命中一次; 判定生效期间前冲
	book.learn("triple_slash", 30)
	book.set_slot(2, "triple_slash")
	var ogre := _spawn_monster(main, "ogre", Vector2(705, 464))
	ogre.max_hp = 2000
	ogre.hp = 2000
	player.global_position = _at(main, Vector2(600, 464))
	await _step(3)
	hp0 = ogre.hp
	var x0 := player.global_position.x
	var hits := [0]
	ogre.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: hits[0] += 1)
	_check(player.try_cast(2) and player._segments.size() == 3, "CAST: Triple Slash queues three hit segments")
	await _step(90)
	var ap := float(player.attack_power)
	var each := roundi(10.0 * ap / 100.0)
	var last := roundi(16.0 * ap / 100.0)
	_check(hits[0] == 3 and ogre.hp == hp0 - (each * 2 + last), "CAST: a multi-hit skill hits once per segment (%d + %d + %d)" % [each, each, last])
	_check(player.global_position.x > x0 + 30.0 and player.state != Entity.State.ATTACK and player.battle.hazards.is_empty(), "CAST: the skill's lunge carries the player forward while the hits are active; then the attack ends")
	# 技能伤害加成: 剑术大师要剑刃风暴 5 级 + 专注 5 级(它们又各有前置); 之后的升龙斩多打 2%
	for i in 4:
		book.learn("triple_slash", 30)
	for i in 5:
		book.learn("shockwave", 30)
	for i in 5:
		book.learn("blade_storm", 30)
	for i in 3:
		book.learn("basic_mastery", 30)
	for i in 5:
		book.learn("focus", 30)
	_check(book.rank("blade_storm") == 5 and book.rank("focus") == 5 and book.learn("blade_master", 30) and is_equal_approx(player.skill_damage_scale(), 1.02),
		"PASSIVE: Blade Master (after its prerequisites) raises skill damage by 2%")
	await _step(60 * 4)
	var dummy := _spawn_monster(main, "ogre", Vector2(700, 464))
	dummy.max_hp = 2000
	dummy.hp = 2000
	hp0 = dummy.hp
	player.mp = float(player.max_mp)
	_check(player.try_cast(1), "CAST: setup - Rising Slash is off its cooldown")
	await _step(14)
	var boosted := roundi(38.0 * 1.02)
	_check(player._segments[0].damage == boosted and dummy.hp == hp0 - roundi(float(boosted) * float(player.attack_power) / 100.0) and roundi(float(boosted) * float(player.attack_power) / 100.0) != expected,
		"PASSIVE: the skill damage bonus is applied to the skill (38%% -> 39%%, so %d instead of %d)" % [roundi(float(boosted) * float(player.attack_power) / 100.0), expected])
	# 什么时候不能放: 空格子、被动、没学的; 锁输入; 空中; 攻击动作里; 死了
	await _step(60)
	var count: Array = []
	player.skill_cast.connect(func(_d: SkillDef, _r: int, _h: int) -> void: count.append(1))
	_check(not book.set_slot(3, "basic_mastery") and not player.try_cast(3) and not player.try_cast(5), "CAST: an empty slot does nothing, and a passive cannot be put on the bar")
	book.set_slot(3, "execution")
	_check(not player.try_cast(3) and count.is_empty(), "CAST: a skill on the bar that is not learned does nothing")
	player.input_locked = true
	_check(not player.try_cast(1) and count.is_empty(), "CAST: locked input blocks it")
	player.input_locked = false
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(3)
	_check(player.is_airborne() and not player.try_cast(1) and count.is_empty(), "CAST: skills cannot be used in the air")
	await _step(50)
	player.start_attack(player.basic_combo[0])
	_check(not player.try_cast(1) and count.is_empty(), "CAST: ...or in the middle of an attack")
	await _step(40)
	player.die()
	_check(not player.try_cast(1) and count.is_empty(), "CAST: ...or when dead")
	await _step(105)   # 等 Game 的复活计时器到点, 免得它等一会儿去碰已经释放的玩家
	await _drop(main)

# ---------------------------------------------------------------- 技能的界面
## 用鼠标和键盘走一遍: 技能栏的位置, K 开关窗口, 点 + / −, 提示框, 拖到技能栏 / 互换 / 拿下, Esc, 放技能时的冷却盖和变暗, 重置确认框
func _test_skills_ui() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var book := player.skills
	var ui: CanvasLayer = main.get_node("SkillUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var center := func(view: Control) -> Vector2:
		return view.get_global_rect().get_center()
	# 布局: 底部一排是 物品快捷栏 | 状态条 | 技能栏(整体居中, 见 _test_vitals_hud): 技能栏是最右边那一块, 和快捷栏同一排、一样大; 技能窗口关着
	var hud: CanvasLayer = main.get_node("HUD")
	var quick: Rect2 = items.quick_bar().get_global_rect()
	var bar: Rect2 = ui._hotbar.get_global_rect()
	var vitals: Rect2 = hud.vitals_panel().get_global_rect()
	_check(quick.end.x <= vitals.position.x and vitals.end.x <= bar.position.x and is_equal_approx(bar.position.y, quick.position.y) and is_equal_approx(bar.size.y, quick.size.y) and bar.size.x == quick.size.x,
		"SKILL UI: the skill bar is the right-hand block of the bottom row, right of the vitals block, same row and size as the item bar")
	_check(not ui.is_open() and ui.bar_slot(0).skill == null and ui.bar_slot(0).key_label == SkillDB.slot_key(0), "SKILL UI: the bar starts empty; the key caps come from the input map")
	_check(ui.tree_slot("rising_slash").look == SkillSlot.Look.READY and ui.tree_slot("triple_slash").look == SkillSlot.Look.LEVEL and ui.tree_slot("focus").look == SkillSlot.Look.LEVEL,
		"SKILL UI: at Lv.1 the root skills are ready to learn, the rest shows the level they need")
	var rs: SkillSlot = ui.tree_slot("rising_slash")
	var wc: SkillSlot = ui.tree_slot("war_cry")
	var bm: SkillSlot = ui.tree_slot("basic_mastery")
	_check(rs.can_plus and not rs.can_minus and rs.show_buttons, "SKILL UI: a ready skill offers + (and no −)")
	# K: 开窗口, 写着剩余 SP
	await _press("toggle_skills")
	await _step(4)
	_check(ui.is_open() and ui._sp_label.text == "SP %d" % book.sp_left(), "SKILL UI: K opens the window and shows the SP left")
	var win: Rect2 = ui._window.get_global_rect()
	_check(is_equal_approx(win.position.x, 16.0) and is_equal_approx(win.end.y, 720.0 - UiKit.WINDOW_BOTTOM) and win.end.x <= 400.0, "SKILL UI: the window sits at the left edge, above the bottom row, no wider than the help panel")
	_check(not win.intersects(quick) and not win.intersects(bar) and not win.intersects(vitals), "SKILL UI: the window stays clear of the whole bottom row")
	# 物品栏和技能窗口可以同时开着, 互不遮挡
	await _press("toggle_inventory")
	await _step(4)
	var inv: Rect2 = items._window.get_global_rect()
	_check(items.is_open() and ui.is_open() and not inv.intersects(win) and not inv.intersects(bar), "SKILL UI: the inventory window and the skill window can be open together without covering each other")
	await _press("toggle_inventory")
	await _step(4)
	_check(not items.is_open(), "SKILL UI: setup - the inventory is closed again")
	# 点 + 学升龙斩
	var plus := func(view: SkillSlot) -> Vector2:
		return view.get_global_rect().position + SkillSlot.PLUS.get_center()
	var minus := func(view: SkillSlot) -> Vector2:
		return view.get_global_rect().position + SkillSlot.MINUS.get_center()
	await _mouse_click(plus.call(rs))
	_check(book.rank("rising_slash") == 1 and book.sp_left() == 20 and rs.look == SkillSlot.Look.LEARNED and ui._sp_label.text == "SP 20" and rs.can_minus and rs.can_plus,
		"SKILL UI: clicking + learns a rank; the slot, the + / − and the SP label follow")
	await _mouse_click(plus.call(wc))
	_check(book.rank("war_cry") == 1 and book.sp_left() == 0, "SKILL UI: ...and the buff too (SP 0)")
	# SP 不够时点 +: 不学, 窗口下面写出原因, 过一会儿消失
	await _mouse_click(plus.call(bm))
	_check(book.rank("basic_mastery") == 0 and ui._hints[0].text == "Not enough SP", "SKILL UI: a refused + leaves the skill alone and says why")
	await _step(60 * 3)
	_check(ui._hints[0].text == ui._hint_texts[0], "SKILL UI: the reason goes away after a moment")
	# 提示框: 停在升龙斩上
	await _mouse_move(center.call(rs))
	_check(ui._tooltip.visible and ui._tt_name.text == "Rising Slash" and ui._tt_kind.text == "Swordsman · Active Attack · Lv.1/10", "SKILL UI: hovering a skill shows its tooltip")
	await _mouse_move(Vector2(900.0, 400.0))
	_check(not ui._tooltip.visible, "SKILL UI: ...and it goes away when the mouse leaves")
	# 拖到技能栏: 学了的主动技能能放上去; 没学的 / 被动不能
	await _mouse_drag(center.call(rs), center.call(ui.bar_slot(0)))
	_check(book.slot_skill(0) == "rising_slash" and ui.bar_slot(0).skill == rs.skill, "SKILL UI: dragging a learned skill onto the bar puts it there")
	await _mouse_drag(center.call(bm), center.call(ui.bar_slot(1)))
	_check(book.slot_skill(1) == "", "SKILL UI: a skill that is not learned cannot be dragged onto the bar")
	await _mouse_drag(center.call(wc), center.call(ui.bar_slot(1)))
	_check(book.slot_skill(1) == "war_cry", "SKILL UI: dragging the buff onto the second slot")
	# 技能栏里: 拖到另一格 = 互换; 右键 = 拿下; 拖出去 = 拿下
	await _mouse_drag(center.call(ui.bar_slot(0)), center.call(ui.bar_slot(1)))
	_check(book.slot_skill(0) == "war_cry" and book.slot_skill(1) == "rising_slash", "SKILL UI: dragging between two bar slots swaps them")
	await _mouse_click(center.call(ui.bar_slot(0)), MOUSE_BUTTON_RIGHT)
	_check(book.slot_skill(0) == "", "SKILL UI: right-click takes a skill off the bar")
	await _mouse_drag(center.call(ui.bar_slot(1)), center.call(rs))
	_check(book.slot_skill(1) == "", "SKILL UI: dragging out of the bar takes it off")
	book.set_slot(0, "rising_slash")
	# 点 − 退: 返还 SP
	await _mouse_click(minus.call(wc))
	_check(book.rank("war_cry") == 0 and book.sp_left() == 20 and not wc.can_minus, "SKILL UI: clicking − gives the rank back")
	# 前置保护: 升龙斩 3 级 + 三连斩 1 级之后, 升龙斩的 − 点了不退, 写出被谁用着
	player.level = 30
	book.add_sp(500)
	book.learn("rising_slash", 30)
	book.learn("rising_slash", 30)
	book.learn("triple_slash", 30)
	await _step(2)
	_check(rs.rank == 3 and not rs.can_minus and ui.tree_slot("triple_slash").look == SkillSlot.Look.LEARNED, "SKILL UI: setup - Triple Slash learned on top of Rising Slash Lv.3")
	await _mouse_click(minus.call(rs))
	_check(book.rank("rising_slash") == 3 and ui._hints[0].text == "Needed by Triple Slash", "SKILL UI: a − that would break a prerequisite is refused, and says who needs it")
	var links: Array = ui._tree._links
	_check(links.has({"from": "rising_slash", "to": "triple_slash", "met": true}) and links.has({"from": "war_cry", "to": "frenzy", "met": false}) and links.has({"from": "triple_slash", "to": "shockwave", "met": false}),
		"SKILL UI: the links are drawn gold where the prerequisite is met, grey where it is not")
	_check(ui.tree_slot("frenzy").look == SkillSlot.Look.LOCKED and ui.tree_slot("focus").look == SkillSlot.Look.LOCKED and ui.tree_slot("shockwave").look == SkillSlot.Look.LOCKED
		and ui.tree_slot("war_cry").look == SkillSlot.Look.READY,
		"SKILL UI: an unmet prerequisite shows ?, a skill whose prerequisites are met lights up")
	# Esc 一次只关一个窗口
	await _press("toggle_inventory")
	await _step(2)
	_check(items.is_open() and ui.is_open(), "SKILL UI: setup - both windows open")
	await _press("ui_cancel")
	await _step(2)
	_check(items.is_open() != ui.is_open(), "SKILL UI: Esc closes one window at a time")
	await _press("ui_cancel")
	await _step(2)
	_check(not items.is_open() and not ui.is_open(), "SKILL UI: ...and the second Esc closes the other")
	# 放技能: 按键 -> 进入攻击状态, 格子上盖着冷却; MP 不够时格子变暗
	book.set_slot(0, "rising_slash")
	player.mp = float(player.max_mp)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(2)
	_check(player.state == Entity.State.ATTACK and ui.bar_slot(0).cooldown > 3.0 and ui.bar_slot(0).rank == 3 and not ui.bar_slot(0).dimmed, "SKILL UI: the skill key casts the skill, the slot shows the cooldown")
	await _step(40)
	player.mp = 0.0
	await _step(2)
	_check(ui.bar_slot(0).dimmed, "SKILL UI: the slot dims when there is not enough MP for it")
	book.set_slot(1, "triple_slash")
	book.forget("triple_slash")
	await _step(2)   # 变暗是每帧按 MP / 等级算的
	_check(ui.bar_slot(1).rank == 0 and ui.bar_slot(1).dimmed and ui.bar_slot(1).skill == SkillDB.skill("triple_slash"), "SKILL UI: a skill taken off the book stays on its slot, greyed out")
	# 重置: Reset -> 确认框; 确认框开着时后面的格子点不动; Cancel 留着; Reset all 全退
	await _press("toggle_skills")
	await _step(4)
	await _mouse_click(_find_button(ui, "Reset").get_global_rect().get_center())
	await _step(2)
	_check(ui.confirm_open(), "SKILL UI: Reset asks first")
	var sp_before: int = book.sp_left()
	await _mouse_click(plus.call(bm))
	_check(book.rank("basic_mastery") == 0 and book.sp_left() == sp_before and ui.confirm_open(), "SKILL UI: while the confirm box is open nothing behind it responds")
	await _mouse_click(_find_button(ui, "Cancel").get_global_rect().get_center())
	_check(not ui.confirm_open() and book.rank("rising_slash") == 3, "SKILL UI: Cancel keeps every skill")
	await _mouse_click(_find_button(ui, "Reset").get_global_rect().get_center())
	await _press("ui_cancel")
	_check(not ui.confirm_open() and ui.is_open(), "SKILL UI: Esc dismisses the confirm box and leaves the window")
	await _mouse_click(_find_button(ui, "Reset").get_global_rect().get_center())
	await _mouse_click(_find_button(ui, "Reset all").get_global_rect().get_center())
	await _step(2)
	_check(not ui.confirm_open() and book.rank("rising_slash") == 0 and book.sp_left() == book.sp_total and ui._sp_label.text == "SP %d" % book.sp_total, "SKILL UI: Reset all puts every skill back to Lv.0 and refunds all SP")
	await _drop(main)

# ---------------------------------------------------------------- 指令的奖励和开关
## skills.json 的 commands.refund: 用指令放的技能(直接搓出来的、普攻里按指令强制接的)回 MP 消耗的百分之几, 技能栏放的不回, 不超过 MP 上限, 写坏了会被报出来;
## 设置里的开关 commands 关掉之后指令对不上号, 那几个键退回原本的功能
func _test_command_options() -> void:
	# ---- 配置(真正的表)
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and is_equal_approx(SkillDB.command_refund(), 20.0) and SkillDB.command_refund_text() == "20",
		"REFUND CONFIG: skills.json says a skill cast by its command gives back 20% of its MP cost")

	# ---- 写坏了会被报出来(直接喂数据, 不动真正的配置文件): 负数 / 不是数当成 0, 不认识的键报错; 带小数的照收; 不写 = 不回
	var ok_skill := {"id": "r_ok", "name": "Ok", "type": "passive", "icon": "res://icon.svg", "stats": {"atk": 1}}
	var fed := func(commands: Dictionary) -> void:
		SkillDB._reset()
		var data := {"basic": {"ground": [{}], "air": {}}, "skills": [ok_skill]}
		if not commands.is_empty():
			data["commands"] = commands
		SkillDB._parse(data)
		SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	fed.call({"refund": -5, "bonus": 1})
	var bad := SkillDB.errors
	_check(bad.size() == 2 and _reports(bad, "commands.refund 要是一个 >= 0 的数: '-5'") and _reports(bad, "commands 里有不认识的字段 'bonus'")
		and SkillDB.command_refund() == 0.0 and SkillDB.command_refund_text() == "0",
		"REFUND VALIDATION: a negative refund and an unknown key in commands are reported, and the refund is then 0 (%d problems)" % bad.size())
	fed.call({"refund": "20"})
	bad = SkillDB.errors
	_check(bad.size() == 1 and _reports(bad, "commands.refund 要是一个 >= 0 的数: '20'") and SkillDB.command_refund() == 0.0, "REFUND VALIDATION: a refund that is not a number is reported the same way")
	fed.call({"refund": 12.5})
	_check(SkillDB.errors.is_empty() and is_equal_approx(SkillDB.command_refund(), 12.5) and SkillDB.command_refund_text() == "12.5", "REFUND VALIDATION: a fraction is kept as it is and shown with its decimal")
	fed.call({"window": 0.3})
	_check(SkillDB.errors.is_empty() and is_equal_approx(SkillDB.command_window(), 0.3) and SkillDB.command_refund() == 0.0, "REFUND VALIDATION: a commands block without refund gives nothing back")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and is_equal_approx(SkillDB.command_refund(), 20.0), "REFUND VALIDATION: the real config loads again after the broken ones")

	# ---- 游戏里(真正的配置): 升龙斩 3 级要 10 MP, 震地波 3 级要 18。MP 回复关掉, 好一步一步对数
	var main := await _spawn_main()
	_pacify(main)
	var player := _player(main)
	var book := player.skills
	var up := SkillDB.skill("rising_slash")
	var wave := SkillDB.skill("shockwave")
	var up_cost := int(up.mp.at(3))
	var wave_cost := int(wave.mp.at(3))
	_check(up_cost == 10 and wave_cost == 18, "REFUND: setup - Rising Slash Lv.3 costs 10 MP, Shockwave Lv.3 costs 18")
	var casts: Array = []
	var fails: Array = []
	var refunds: Array = []
	player.skill_cast.connect(func(def: SkillDef, _r: int, _h: int) -> void: casts.append(def.id))
	player.skill_failed.connect(func(def: SkillDef, why: String) -> void: fails.append([def.id, why]))
	player.mp_refunded.connect(func(amount: int) -> void: refunds.append(amount))
	player.level = 30
	book.add_sp(1000)
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash",
			"shockwave", "shockwave", "shockwave"]:
		book.learn(id, player.level)
	book.set_slot(0, "rising_slash")
	book.set_slot(1, "shockwave")
	player.global_position = _at(main, Vector2(640, 464))
	player.facing = 1
	player.mp_regen = 0.0
	var full := float(player.max_mp)
	await _step(2)

	# 技能栏放的: 照常扣, 不回
	await _tap("skill_1")
	_check(casts == ["rising_slash"] and is_equal_approx(player.mp, full - float(up_cost)) and refunds.is_empty() and not _floating(main, "+2 MP"),
		"REFUND: a skill cast from the skill bar costs its full MP - nothing comes back")
	await _step(40)
	# 指令放的: 扣完回 20%(向下取整), 头上飘一行蓝字
	book._cooldowns.clear()
	player.mp = full
	casts.clear()
	await _command(["move_up"], "attack")
	var note := _floating_node(main, "+2 MP")
	_check(casts == ["rising_slash"] and is_equal_approx(player.mp, full - float(up_cost) + 2.0) and refunds == [2] and note != null and note.color == UiKit.MP_COLOR,
		"REFUND: the same skill cast by its command gives back 20% of its cost (10 -> 2), shown as a blue +2 MP over the player's head")
	await _step(40)
	# 消耗多的技能回得多
	player.mp = full
	casts.clear()
	await _command(["move_down"], "jump")
	_check(casts == ["shockwave"] and is_equal_approx(player.mp, full - float(wave_cost) + 3.0) and refunds == [2, 3] and _floating(main, "+3 MP"),
		"REFUND: a costlier skill gets more back (18 -> 3.6, rounded down to 3)")
	await _step(60)
	# MP 不够全额消耗: 回的那一点不能拿来垫, 照样放不出来
	book._cooldowns.clear()
	player.mp = float(up_cost - 1)
	casts.clear()
	fails.clear()
	refunds.clear()
	await _command(["move_up"], "attack")
	_check(casts.is_empty() and fails == [["rising_slash", "Not enough MP"]] and is_equal_approx(player.mp, float(up_cost - 1)) and refunds.is_empty()
		and player.state == Entity.State.ATTACK and player._segments[0].skill == "",
		"REFUND: the refund does not lower the bar - one MP short of the full cost the command fails as usual and the attack key does the basic attack")
	await _step(40)

	# 普攻里强制接出来的: 技能栏的键接的不回, 按指令接的回
	book.learn("force_shockwave", player.level)
	_check(book.is_forced("shockwave"), "REFUND: setup - Shockwave can now cancel a basic hit")
	player.mp_regen = 0.0   # 学技能刷新了能力, 回复量按等级 / 精神算了回来: 再关掉
	player.mp = full
	casts.clear()
	refunds.clear()
	await _tap("attack")                                  # 第 0 帧: 第一段开始
	Input.action_press("skill_2")                         # 第 2 帧: 还在挥, 先缓冲
	await _step(1)
	Input.action_release("skill_2")
	await _until(func() -> bool: return not casts.is_empty(), 60)
	_check(casts == ["shockwave"] and player._segments[0].skill == "shockwave" and refunds.is_empty() and is_equal_approx(player.mp, full - float(wave_cost)),
		"REFUND: a skill forced out of a basic hit by its skill-bar key is an ordinary cast - full cost")
	await _step(70)
	player.mp = full
	book._cooldowns.clear()
	casts.clear()
	await _tap("attack")
	await _tap("move_down")
	await _tap("jump")
	await _until(func() -> bool: return not casts.is_empty(), 60)
	_check(casts == ["shockwave"] and player._segments[0].skill == "shockwave" and refunds == [3] and is_equal_approx(player.mp, full - float(wave_cost) + 3.0),
		"REFUND: the same skill forced out of a basic hit by its command (down, then the jump key) counts as cast by the command - 3 MP back")
	await _step(70)

	# ---- 开关关掉: 指令对不上号, 那几个键退回原本的功能
	Settings.set_option("commands", false)
	book._cooldowns.clear()
	player.mp = full
	casts.clear()
	fails.clear()
	refunds.clear()
	await _command(["move_up"], "attack")
	var no_skill: bool = casts.is_empty() and fails.is_empty() and player.state == Entity.State.ATTACK and player._segments[0].skill == "" and player._combo_step == 0
	var help := _help_texts(main.get_node("HUD"))
	await _step(40)
	await _command(["move_right"], "jump")
	var jumps: bool = casts.is_empty() and player.is_airborne()
	await _step(60)
	book._cooldowns.clear()
	await _command(["move_down"], "skill_1")
	var bar_skill: bool = casts == ["rising_slash"]
	await _step(40)
	_check(no_skill and jumps and bar_skill and refunds.is_empty() and help.has("Command    commands are off  ·  Escape > Options turns them on"),
		"COMMAND SWITCH: with command input off nothing matches - direction + attack is the basic attack, direction + jump is a jump, direction + a skill key casts what is in that bar slot; the help panel says commands are off")
	book._cooldowns.clear()
	player.mp = full
	casts.clear()
	await _tap("attack")
	await _tap("move_down")
	await _tap("jump")
	await _step(80)
	_check(casts.is_empty() and is_equal_approx(player.mp, full) and refunds.is_empty(), "COMMAND SWITCH: a command cannot force its skill out of a basic hit either")
	# 开回去: 又能搓了
	Settings.set_option("commands", true)
	book._cooldowns.clear()
	await _command(["move_up"], "attack")
	_check(casts == ["rising_slash"] and refunds == [2]
		and _help_texts(main.get_node("HUD")).has("Command    tap a direction, then J / Space / Q / E: casts the skill, 20% MP back"),
		"COMMAND SWITCH: switched back on, the commands work again and the help panel explains them again")
	await _step(40)
	await _drop(main)

	# ---- 回的比消耗还多(refund 150): 不超过 MP 上限(扣完再回, 所以是"扣完之后离上限差的那一截")
	var skill := {"id": "r_big", "name": "Big", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "req_sp": 10, "mp": 10, "cooldown": 1, "command": "↑+attack",
		"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 30}]}
	SkillDB._reset()
	SkillDB._parse({"commands": {"refund": 150}, "basic": {"ground": [{}], "air": {}}, "skills": [skill]})
	SkillDB._loaded = true
	_check(SkillDB.errors.is_empty() and SkillDB.command_refund_text() == "150", "REFUND: setup - a config that gives back 150%% of the cost  [%s]" % str(SkillDB.errors))
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	book = player.skills
	book.sp_total = 100
	book.learn("r_big", 1)
	casts = []
	refunds = []
	player.skill_cast.connect(func(def: SkillDef, _r: int, _h: int) -> void: casts.append(def.id))
	player.mp_refunded.connect(func(amount: int) -> void: refunds.append(amount))
	player.mp_regen = 0.0
	full = float(player.max_mp)
	player.mp = full - 1.0
	await _command(["move_up"], "attack")
	_check(casts == ["r_big"] and refunds == [11] and is_equal_approx(player.mp, full) and _floating(main, "+11 MP"),
		"REFUND: the refund is capped at the MP maximum - starting 1 below it, a 10 MP skill with 150% back gives 11 and fills the bar exactly")
	await _step(40)
	book._cooldowns.clear()
	player.mp = full
	await _command(["move_up"], "attack")
	_check(casts == ["r_big", "r_big"] and refunds == [11, 10] and is_equal_approx(player.mp, full), "REFUND: from a full bar it ends full again (10 of the 15)")
	await _step(40)
	await _drop(main)

	# ---- 不写 refund: 指令放的也照常扣, 说明面板讲指令时不提奖励
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}}, "skills": [skill]})
	SkillDB._loaded = true
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	book = player.skills
	book.sp_total = 100
	book.learn("r_big", 1)
	casts = []
	refunds = []
	player.skill_cast.connect(func(def: SkillDef, _r: int, _h: int) -> void: casts.append(def.id))
	player.mp_refunded.connect(func(amount: int) -> void: refunds.append(amount))
	player.mp_regen = 0.0
	full = float(player.max_mp)
	player.mp = full
	await _command(["move_up"], "attack")
	_check(casts == ["r_big"] and refunds.is_empty() and is_equal_approx(player.mp, full - 10.0)
		and _help_texts(main.get_node("HUD")).has("Command    tap a direction, then J / Space / Q / E: casts the skill with that command")
		and (main.get_node("SystemUI") as SystemUI).description_text("commands") == "Tap a skill's command to cast it without using the skill bar.",
		"REFUND: a config without a refund gives nothing back, and the help panel / the options window explain the commands without the reward")
	await _step(40)
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

# ---------------------------------------------------------------- 技能的重置: 花金币
## 技能窗口的重置和 DNF 一样要花钱: 第一次免费、之后一次比一次贵、封顶(规则在 SkillDB.reset_cost, 次数记在 SkillBook.resets);
## 钱不够返回原因、什么都不改; 按钮上写着这一次的价钱、钱不够变灰点不动, 确认框里写着花多少; 重置之后下一次的价跟着变; 换语言
func _test_skill_reset() -> void:
	var main := await _spawn()
	var player := _player(main)
	var inv := player.inventory
	var book := player.skills
	var ui: CanvasLayer = main.get_node("SkillUI")   # SkillUI 没有 class_name: 取出来的值要写明类型
	book.learn("rising_slash", 1)
	book.learn("war_cry", 1)
	book.set_slot(0, "rising_slash")
	var gold0: int = inv.gold
	_check(book.resets == 0 and book.reset_cost() == 0 and player.reset_skills() == "" and book.rank("rising_slash") == 0 and book.rank("war_cry") == 0
		and book.sp_left() == SkillDB.start_sp() and book.resets == 1 and book.reset_cost() == 200 and inv.gold == gold0 and book.slot_skill(0) == "rising_slash",
		"RESET COST: the first reset is free - every skill back to Lv.0, all SP back, the skill bar untouched; the next one will cost 200 G")
	_check(player.reset_skills() == "Not enough gold  (200 G)" and inv.gold == gold0 and book.resets == 1 and book.reset_cost() == 200,
		"RESET COST: without the gold for it nothing happens - the reason says how much it would have cost (150 G on the character, 200 needed)")
	book.learn("rising_slash", 1)
	inv.gold = 450
	_check(player.reset_skills() == "" and inv.gold == 250 and book.resets == 2 and book.reset_cost() == 400 and book.rank("rising_slash") == 0,
		"RESET COST: the second reset costs 200 G")
	book.learn("war_cry", 1)
	inv.gold = 400
	_check(player.reset_skills() == "" and inv.gold == 0 and book.resets == 3 and book.reset_cost() == 600 and book.rank("war_cry") == 0
		and player.reset_skills() == "Not enough gold  (600 G)" and book.resets == 3, "RESET COST: the third 400 G; each one 200 G more")
	book.resets = 10
	var capped: bool = book.reset_cost() == 2000
	book.resets = 50
	_check(capped and book.reset_cost() == 2000, "RESET COST: the price stops at 2000 G")
	book.resets = 0
	book.ranks.clear()

	# ---- 界面
	book.learn("rising_slash", 1)
	inv.gold = 150
	await _press("toggle_skills")
	var button: Button = ui.reset_button()
	_check(ui.is_open() and button.text == "Reset" and not button.disabled and ui.confirm_hint_text().ends_with("This time it is free.") and not ui.confirm_open(),
		"RESET UI: while it is free the button just reads Reset; the confirm box says that this time it is free")
	await _mouse_click(button.get_global_rect().get_center())
	_check(ui.confirm_open() and ui.confirm_hint_text().contains("Every skill goes back to Lv.0"), "RESET UI: Reset asks first")
	await _mouse_click(_find_button(ui, "Reset all").get_global_rect().get_center())
	_check(not ui.confirm_open() and book.rank("rising_slash") == 0 and book.resets == 1 and inv.gold == 150 and button.text == "Reset  200 G" and button.disabled
		and ui.confirm_hint_text().ends_with("This time it costs 200 G."),
		"RESET UI: confirming resets for free; the button and the confirm box now show the next price (200 G), and with 150 G the button is greyed out")
	await _mouse_click(button.get_global_rect().get_center())
	ui._confirm_reset()
	_check(not ui.confirm_open(), "RESET UI: a greyed-out button cannot be pressed - not by a click, not through code")
	inv.add_gold(49)
	_check(button.disabled and inv.gold == 199, "RESET UI: one gold short of the price it stays greyed out")
	inv.add_gold(1)
	_check(not button.disabled and inv.gold == 200, "RESET UI: gold arriving un-greys it - with exactly the price in hand")
	book.learn("rising_slash", 1)
	await _mouse_click(button.get_global_rect().get_center())
	await _mouse_click(_find_button(ui, "Reset all").get_global_rect().get_center())
	_check(book.resets == 2 and inv.gold == 0 and book.rank("rising_slash") == 0 and button.text == "Reset  400 G" and button.disabled
		and ui._hints[0].text == "All skills reset. Your SP is back.",
		"RESET UI: confirming again pays the 200 G (exactly what was in hand), the status line says so, and the button shows 400 G (greyed out: nothing left)")
	inv.add_gold(450)
	book.learn("war_cry", 1)
	await _mouse_click(button.get_global_rect().get_center())
	_check(ui.confirm_open() and not button.disabled, "RESET UI: with 450 G the 400 G reset can be asked for")
	inv.spend_gold(400)   # 确认框开着的时候钱没了
	await _mouse_click(_find_button(ui, "Reset all").get_global_rect().get_center())
	_check(not ui.confirm_open() and book.resets == 2 and book.rank("war_cry") == 1 and inv.gold == 50 and button.disabled
		and ui._hints[0].text == "Not enough gold  (400 G)",
		"RESET UI: if the gold is gone by the time it is confirmed, nothing is reset and the reason is shown")
	I18n.set_locale("zh_CN")
	_check(button.text == "重置  400 G" and ui.confirm_hint_text().ends_with("这一次要花 400 G。"), "RESET UI: in Chinese the button and the confirm box show the price in Chinese")
	I18n.set_locale("en")
	_check(button.text == "Reset  400 G" and ui.confirm_hint_text().ends_with("This time it costs 400 G."), "RESET UI: switching back restores the English")
	await _drop(main)

# ---------------------------------------------------------------- 普通攻击连击
## 连按攻击键: 地面连击一段接一段(攻击中按下的键缓冲着, 到了 cancel_from 才接), 最后一段把目标挑飞;
## 一段播完之后 combo_hold 秒之内再按接着连, 超时从头来; 被打断 / 放技能 / 空中攻击之后连击归零; 技能动作里的按键不缓冲
func _test_combo() -> void:
	var steps := SkillDB.basic_steps()
	_check(steps.size() == 3 and steps[0].anim == "attack" and steps[1].anim == "attack_2" and steps[2].anim == "attack_3" and steps[2].launch > 0.0 and SkillDB.basic_air().anim == "attack_air",
		"COMBO: the basic attacks come from skills.json (%d ground steps, the last one launches, + the air attack)" % steps.size())
	_check(is_equal_approx(steps[0].cancel_from, steps[0].active_to) and is_equal_approx(steps[1].cancel_from, steps[1].active_to) and is_equal_approx(steps[2].cancel_from, 0.28)
		and is_equal_approx(SkillDB.combo_hold(), 0.4), "COMBO: a step may chain into the next one once its hit window has closed (cancel_from, default = to); combo_hold is configured")

	var main := await _spawn_main()
	_pacify(main)
	var player := _player(main)
	var ogre := _spawn_monster(main, "ogre", Vector2(450, 416))
	ogre.max_hp = 5000
	ogre.hp = 5000
	## 把靶子摆回玩家面前(每一段都会把它推开一点)
	var reset_dummy := func() -> void:
		ogre.global_position = _at(main, Vector2(450.0, 416.0))
		ogre.knockback = Vector2.ZERO
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	var combo: Array[AttackDef] = player.basic_combo
	var dmg := [_damage(player, ogre, combo[0]), _damage(player, ogre, combo[1]), _damage(player, ogre, combo[2])]

	# 一下: 第一段
	var hp0 := ogre.hp
	await _tap("attack")
	_check(player.state == Entity.State.ATTACK and player.anim.animation == "attack" and player._combo_step == 0, "COMBO: the first press plays the first hit")
	await _step(30)
	_check(ogre.hp == hp0 - dmg[0] and player.state != Entity.State.ATTACK and player._combo_step == 0, "COMBO: it lands, then the attack ends (hp %d -> %d)" % [hp0, ogre.hp])
	# 播完之后马上再按: 接着打下一段
	reset_dummy.call()
	hp0 = ogre.hp
	await _tap("attack")
	_check(player.state == Entity.State.ATTACK and player.anim.animation == "attack_2" and player._combo_step == 1, "COMBO: pressing again within combo_hold after a hit ended carries on with the next hit (attack_2)")
	await _step(40)
	_check(ogre.hp == hp0 - dmg[1] and player.state != Entity.State.ATTACK, "COMBO: the second hit deals its own damage (hp %d -> %d)" % [hp0, ogre.hp])
	# 隔久了再按: 从第一段重来
	await _step(30)
	reset_dummy.call()
	await _tap("attack")
	_check(player.anim.animation == "attack" and player._combo_step == 0, "COMBO: waiting longer than combo_hold starts over from the first hit")

	# 攻击中按下的键缓冲着: 到了 cancel_from 就接下一段, 中间不回到站立(先等上一段播完、连击也过了期)
	await _step(60)
	# 前面几下的前冲把人物带到了 450 开外: 人物和靶子都摆回去(任务 64 起按脚底上的受击圆算, 人物跑到了靶子右边、还朝右砍是够不着它的)
	player.global_position = _at(main, Vector2(400.0, 416.0))
	player.velocity = Vector2.ZERO
	ogre.global_position = _at(main, Vector2(440.0, 416.0))
	ogre.knockback = Vector2.ZERO
	hp0 = ogre.hp
	await _tap("attack")                # 第一段开始
	Input.action_press("attack")        # 判定还没结束就又按了一下: 先缓冲着
	await _step(1)
	Input.action_release("attack")
	var stayed := true
	for i in 60:
		await _step(1)
		stayed = stayed and player.state == Entity.State.ATTACK
		if player._combo_step == 1:
			break
	_check(player._combo_step == 1 and stayed and player.anim.animation == "attack_2" and player.attack_time < 0.05,
		"COMBO: a press during a hit is buffered and chains into the next hit at cancel_from, without ever leaving the attack state (attack_time %.3f)" % player.attack_time)
	await _step(40)
	_check(ogre.hp == hp0 - dmg[0] - dmg[1] and player.state != Entity.State.ATTACK, "COMBO: the chained hit lands too (hp %d -> %d)" % [hp0, ogre.hp])
	await _step(30)   # 等这一段播完、连击过期

	# 一直连按: 整套按顺序各出一下, 最后一下把靶子挑飞; 最后一段里按的不算新的一轮
	reset_dummy.call()
	hp0 = ogre.hp
	var order: Array = []
	var on_hit := func(_t: Entity, _a: Entity, h: Hitbox) -> void: order.append(h.def.anim)
	ogre.hit_taken.connect(on_hit)
	var launched := false
	for i in 14:   # 每 3 帧按一下(按到最后一段的中段), 不等动作播完
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		await _step(2)
		launched = launched or ogre.is_airborne()
	await _step(60)
	ogre.hit_taken.disconnect(on_hit)
	_check(order == ["attack", "attack_2", "attack_3"] and ogre.hp == hp0 - dmg[0] - dmg[1] - dmg[2],
		"COMBO: mashing the attack key plays the whole chain once, hit by hit (%s; hp %d -> %d)" % [str(order), hp0, ogre.hp])
	_check(launched and player.state != Entity.State.ATTACK and player._combo_step == 2, "COMBO: the last hit knocks the target down (launches it) and ends the chain - presses during it do not start a new one")

	# 接下一段的时候可以转身
	await _tap("attack")                # 第一段, 朝右
	Input.action_press("move_left")
	Input.action_press("attack")        # 按着左键再按攻击
	await _step(1)
	Input.action_release("attack")
	var chained := await _until(func() -> bool: return player._combo_step == 1, 60)
	var opened := await _until(func() -> bool: return not _strikes_of(player).is_empty(), 20)
	Input.action_release("move_left")
	var turned: Strike = _strikes_of(player)[0] if not _strikes_of(player).is_empty() else null
	_check(chained and opened and player.facing == -1 and turned != null and turned.facing == -1
		and turned.hitboxes[0].world_rect().end.x <= player.global_position.x,
		"COMBO: holding a direction while chaining turns the player around - the next hit opens on that side (facing %d)" % player.facing)
	await _step(60)

	# 被打断: 连击归零
	var weak := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0})
	await _tap("attack")
	player.take_hit(ogre, Hitbox.new(ogre, weak))
	await _step(1)   # 连击归零是在这一帧走完的时候记的(_attack_over)
	_check(player.state == Entity.State.HURT and player._combo_step == -1, "COMBO: getting hit interrupts the chain and resets it")
	await _step(20)
	await _tap("attack")
	_check(player.anim.animation == "attack" and player._combo_step == 0, "COMBO: ...so the next press starts over from the first hit")
	await _step(60)
	# 两段之间(上一段播完了、还在 combo_hold 里)被打中: 连击照样归零, 硬直里按的攻击键不留到恢复之后
	await _tap("attack")
	await _step(40)   # 播完了(还在 combo_hold 里)
	_check(player._combo_step == 0, "COMBO: setup - a hit ended and the chain is still alive (within combo_hold)")
	player.take_hit(ogre, Hitbox.new(ogre, weak))
	Input.action_press("attack")   # 硬直中按的
	await _step(1)
	Input.action_release("attack")
	await _step(30)   # 硬直(0.2 秒)早就过去了
	_check(player.state != Entity.State.ATTACK and player.anim.animation == "idle" and player._combo_step == -1, "COMBO: getting hit between two hits still kills the chain, and a press during the stun is not saved for after it")
	await _tap("attack")
	_check(player.anim.animation == "attack" and player._combo_step == 0, "COMBO: the next press after a stun starts from the first hit")
	await _step(40)

	# 空中攻击不算连击
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(3)
	await _tap("attack")
	_check(player.anim.animation == "attack_air" and player._combo_step == -1, "COMBO: the air attack is not part of the chain")
	await _step(70)
	await _tap("attack")
	_check(player.anim.animation == "attack" and player._combo_step == 0, "COMBO: after the air attack the next ground attack is the first hit again")
	await _step(40)

	# 放技能: 连击归零; 技能动作里按的攻击键不缓冲
	var book := player.skills
	book.learn("rising_slash", 1)
	book.set_slot(0, "rising_slash")
	await _tap("attack")                # 第一段
	await _step(40)                     # 播完了(还在 combo_hold 里)
	_check(player.try_cast(0) and player._segments[0].skill == "rising_slash" and player._combo_step == -1, "COMBO: casting a skill resets the chain")
	Input.action_press("attack")        # 技能动作里按攻击键
	await _step(1)
	Input.action_release("attack")
	await _step(80)
	_check(player.state != Entity.State.ATTACK and player.anim.animation == "idle" and player._combo_step == -1, "COMBO: a press during a skill is not buffered - nothing comes out by itself when the skill ends")
	await _tap("attack")
	_check(player.anim.animation == "attack" and player._combo_step == 0, "COMBO: after a skill the next ground attack is the first hit again")

	# 锁输入(切换房间)时什么都不缓冲; 重生把连击和缓冲清掉
	await _step(40)   # 等这一段播完
	player.input_locked = true
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	_check(not player._attack_queued and player.state != Entity.State.ATTACK, "COMBO: locked input (changing room) buffers nothing")
	player.input_locked = false
	await _tap("attack")
	player.reset(player.global_position)
	_check(player._combo_step == -1 and not player._attack_queued and player._presses.is_empty(), "COMBO: respawning clears the chain and the buffered inputs")
	await _drop(main)

# ---------------------------------------------------------------- 指令(搓招)
## 点按方向键、再按攻击 / 跳跃 / 技能栏的键 = 放出配了这条指令的技能(不用放上技能栏)。方向只认点按、有时限、是屏幕上的绝对方向;
## 没学 / 冷却中 / 没蓝 / 空中 / 攻击中的时候按键退回原本的功能; 几条都对得上取最长的
func _test_commands() -> void:
	var up := SkillDB.skill("rising_slash")
	_check(is_equal_approx(SkillDB.command_window(), 0.3) and up.command == "↑+attack" and up.command_dirs == PackedStringArray(["move_up"]) and up.command_key == "attack"
		and SkillDB.skill("charge_strike").command_dirs == PackedStringArray(["move_right"]) and SkillDB.skill("charge_strike").command_key == "jump"
		and SkillDB.skill("shockwave").command_dirs == PackedStringArray(["move_down"]) and SkillDB.skill("shockwave").command_key == "jump"
		and SkillDB.skill("blade_storm").command_dirs == PackedStringArray(["move_down"]) and SkillDB.skill("blade_storm").command_key == "skill_1"
		and SkillDB.skill("execution").command_dirs == PackedStringArray(["move_down", "move_right"]) and SkillDB.skill("execution").command_key == "skill_2"
		and not SkillDB.skill("triple_slash").has_command(),
		"COMMAND CONFIG: a skill's command is split into its direction taps and its final key (attack / jump / skill keys)")
	_check(SkillDB.command_text(up) == "↑ + J" and SkillDB.command_text(SkillDB.skill("execution")) == "↓→ + E" and SkillDB.command_text(SkillDB.skill("triple_slash")) == ""
		and SkillDB.action_key("attack") == "J" and SkillDB.action_key("jump") == "Space" and SkillDB.action_key("no_such_action") == "" and SkillDB.slot_key(1) == "E",
		"COMMAND CONFIG: a command is shown with its arrows and the key caps from the input map")

	var main := await _spawn_main()
	_pacify(main)
	var player := _player(main)
	var book := player.skills
	var casts: Array = []
	var fails: Array = []
	player.skill_cast.connect(func(def: SkillDef, _r: int, _h: int) -> void: casts.append(def.id))
	player.skill_failed.connect(func(def: SkillDef, why: String) -> void: fails.append([def.id, why]))
	player.global_position = _at(main, Vector2(640, 464))
	player.facing = 1
	await _step(2)

	# 没学的技能: 指令对得上也不放, 按键照原本的功能来
	await _command(["move_up"], "attack")
	_check(casts.is_empty() and player.state == Entity.State.ATTACK and player._combo_step == 0 and player._segments[0].skill == "", "COMMAND: a command only casts a learned skill - otherwise the key does its normal job (the basic attack)")
	await _step(40)
	var help := _help_texts(main.get_node("HUD"))
	_check(help.has("Combo      J x3: the last hit knocks down          Dash attack      J while dashing") and help.has("Command    tap a direction, then J / Space / Q / E: casts the skill, 20% MP back"),
		"COMMAND: the dungeon's help panel explains the combo and the commands (key caps read from the input map)")
	player.level = 30
	book.add_sp(1000)

	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash",
			"shockwave", "shockwave", "shockwave", "charge_strike", "charge_strike", "charge_strike", "blade_storm", "blade_storm", "blade_storm", "execution"]:
		book.learn(id, player.level)
	book.set_slot(0, "rising_slash")
	_check(book.is_learned("rising_slash") and book.is_learned("charge_strike") and book.is_learned("shockwave") and book.is_learned("blade_storm") and book.is_learned("execution"),
		"COMMAND: setup - the five skills with a command are learned (Rising Slash is in bar slot 1, the others are not on the bar)")

	# 方向 + 攻击键: 小技能
	var mp0: float = player.mp
	await _command(["move_up"], "attack")
	_check(casts == ["rising_slash"] and player.state == Entity.State.ATTACK and player._segments[0].skill == "rising_slash" and player._combo_step == -1 and player.mp < mp0,
		"COMMAND: tap up, then the attack key casts Rising Slash (direction + attack = a small skill), costs MP and starts the attack state")
	await _step(40)
	# 同一帧按下也算
	book._cooldowns.clear()
	casts.clear()
	Input.action_press("move_up")
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	Input.action_release("move_up")
	_check(casts == ["rising_slash"], "COMMAND: pressing the direction and the key in the same frame counts as well")
	await _step(40)
	# 时限: 隔 0.2 秒还行, 隔 0.33 秒就晚了
	book._cooldowns.clear()
	casts.clear()
	await _tap("move_up")
	await _step(10)
	await _tap("attack")
	_check(casts == ["rising_slash"], "COMMAND: the key may follow the direction tap by up to 0.3 s")
	await _step(40)
	book._cooldowns.clear()
	casts.clear()
	await _tap("move_up")
	await _step(20)
	await _tap("attack")
	_check(casts.is_empty() and player._segments[0].skill == "", "COMMAND: ...but not by 0.33 s - past the window the attack key does the basic attack")
	await _step(40)
	# 一直按着方向不算: 点按才算
	book._cooldowns.clear()
	casts.clear()
	Input.action_press("move_up")
	await _step(30)   # 按住 0.5 秒, 早过了时限
	await _tap("attack")
	Input.action_release("move_up")
	_check(casts.is_empty() and player._segments[0].skill == "", "COMMAND: holding a direction is not a command - after half a second the attack key still does the basic attack")
	await _step(40)

	# 方向 + 跳跃键: 小技能, 不是跳
	player.mp = float(player.max_mp)
	book._cooldowns.clear()
	casts.clear()
	await _command(["move_right"], "jump")
	_check(casts == ["charge_strike"] and player.state == Entity.State.ATTACK and not player.is_airborne(), "COMMAND: tap right, then the jump key casts Charge Strike instead of jumping (direction + jump = a small skill)")
	await _step(50)
	player.mp = float(player.max_mp)
	casts.clear()
	await _command(["move_down"], "jump")
	_check(casts == ["shockwave"] and not player.is_airborne(), "COMMAND: tap down, then the jump key casts Shockwave - another skill on the same key, another direction")
	await _step(50)
	# 方向是屏幕上的绝对方向: 左 + 跳跃不是"右 + 跳跃", 照常跳
	book._cooldowns.clear()
	casts.clear()
	await _command(["move_left"], "jump")
	_check(casts.is_empty() and player.is_airborne(), "COMMAND: directions are absolute - left + jump is not the right + jump command, so the player just jumps")
	await _step(60)
	# 冷却中: 不放、不报, 按键退回原本的功能
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	await _command(["move_right"], "jump")
	await _step(50)
	casts.clear()
	fails.clear()
	await _command(["move_right"], "jump")
	_check(casts.is_empty() and fails.is_empty() and player.is_airborne(), "COMMAND: while the skill cools down the key falls back to its normal job (a jump), without a message")
	await _step(60)
	# MP 不够: 报原因, 按键退回原本的功能
	book._cooldowns.clear()
	casts.clear()
	fails.clear()
	player.mp = 0.0
	await _command(["move_up"], "attack")
	_check(casts.is_empty() and fails == [["rising_slash", "Not enough MP"]] and player.state == Entity.State.ATTACK and player._segments[0].skill == "",
		"COMMAND: not enough MP -> skill_failed says why, and the attack key still does the basic attack")
	await _step(40)

	# 方向 + 技能键 1: 强力技能(不是技能栏第 1 格里的那个); 不带方向按还是技能栏那一格
	player.mp = float(player.max_mp)
	book._cooldowns.clear()
	casts.clear()
	await _command(["move_down"], "skill_1")
	_check(casts == ["blade_storm"] and player._segments.size() == 5, "COMMAND: tap down, then skill key 1 casts Blade Storm (direction + skill key = a powerful skill), not the skill in bar slot 1")
	await _step(70)
	await _tap("skill_1")
	_check(casts == ["blade_storm", "rising_slash"], "COMMAND: without a direction tap the same key still casts the skill in bar slot 1")
	await _step(40)
	# 方向 + 技能键 2: 两步的指令; 顺序反了不算
	player.mp = float(player.max_mp)
	book._cooldowns.clear()
	casts.clear()
	await _command(["move_down", "move_right"], "skill_2")
	_check(casts == ["execution"] and player.facing == 1, "COMMAND: tap down, then right, then skill key 2 casts Execution (a two-step command, facing the way it was entered)")
	await _step(60)
	casts.clear()
	await _command(["move_right", "move_down"], "skill_2")
	_check(casts.is_empty() and player.state != Entity.State.ATTACK, "COMMAND: the taps must come in the command's order (right, down is not down, right)")

	# 空中: 技能放不出来, 攻击键还是空中攻击(先等上一下点按的方向过了时限, 免得这一下跳被当成指令)
	await _step(20)
	book._cooldowns.clear()
	casts.clear()
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(5)
	await _command(["move_up"], "attack")
	_check(casts.is_empty() and player.anim.animation == "attack_air", "COMMAND: in the air the skill cannot come out - the attack key does the air attack")
	await _step(70)
	# 攻击动作里: 技能也放不出来, 缓冲的攻击键接着连击
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	casts.clear()
	await _tap("attack")
	await _command(["move_up"], "attack")
	var chained := await _until(func() -> bool: return player._combo_step == 1, 60)
	_check(chained and casts.is_empty(), "COMMAND: in the middle of an attack the skill cannot come out either - the buffered attack key carries the combo on instead")
	await _step(40)
	# 锁输入(切换房间): 什么都不记
	player.input_locked = true
	await _command(["move_up"], "attack")
	_check(casts.is_empty() and player.state != Entity.State.ATTACK and not player._attack_queued and player._presses.is_empty(), "COMMAND: locked input (changing room) takes no commands and buffers nothing")
	player.input_locked = false
	await _drop(main)

	# 几条指令都对得上时取最长的; 最长的那条放不出来时也不退而求其次, 按键退回原本的功能
	SkillDB._reset()
	SkillDB._parse({
		"commands": {"window": 0.3},
		"basic": {"ground": [{}], "air": {}},
		"skills": [
			{"id": "cmd_short", "name": "Short", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "req_sp": 10, "mp": 1, "cooldown": 1, "command": "→+attack",
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 30}]},
			{"id": "cmd_long", "name": "Long", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0], "req_sp": 10, "mp": 1, "cooldown": 1, "command": "↓→+attack",
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 60}]},
		],
	})
	SkillDB._loaded = true
	_check(SkillDB.errors.is_empty() and SkillDB.basic_steps().size() == 1 and SkillDB.basic_air() != null, "COMMAND: a config with two overlapping commands and nameless default basic attacks loads  [%s]" % str(SkillDB.errors))
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	book = player.skills
	book.sp_total = 100
	book.learn("cmd_short", 1)
	book.learn("cmd_long", 1)
	casts = []
	player.skill_cast.connect(func(def: SkillDef, _r: int, _h: int) -> void: casts.append(def.id))
	player.mp = float(player.max_mp)
	await _command(["move_right"], "attack")
	await _step(40)
	await _command(["move_down", "move_right"], "attack")
	await _step(40)
	book._cooldowns.clear()
	book.start_cooldown(SkillDB.skill("cmd_long"))
	await _command(["move_down", "move_right"], "attack")
	_check(casts == ["cmd_short", "cmd_long"] and player.state == Entity.State.ATTACK and player._segments[0].skill == "",
		"COMMAND: when two commands match the longer one wins (right -> Short, down-right -> Long); with Long cooling down nothing shorter is cast, the attack key does the basic attack")
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

	# 提示框里写着指令(跟着语言换); 说明面板讲连击和指令; 城镇里多出来的两行不压到门牌
	main = await _spawn()
	var hud: CanvasLayer = main.get_node("HUD")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var texts := _help_texts(hud)
	_check(texts.has("Move      WASD / ↑←↓→ (x2 = dash)        Jump  Space        Attack  J  (x3 = combo)") and texts.has("Command    tap a direction, then J / Space / Q / E: casts the skill, 20% MP back"),
		"COMMAND: the town's help panel mentions the combo and explains the commands too")
	await _press("toggle_skills")
	await _mouse_move(skills_ui.tree_slot("rising_slash").get_global_rect().get_center())
	var rows := _tooltip_rows(skills_ui)
	await _mouse_move(skills_ui.tree_slot("execution").get_global_rect().get_center())
	var rows2 := _tooltip_rows(skills_ui)
	await _mouse_move(skills_ui.tree_slot("triple_slash").get_global_rect().get_center())
	_check(rows.get("Command") == "↑ + J" and rows.get("Cooldown") == "4 s" and rows2.get("Command") == "↓→ + E" and not _tooltip_rows(skills_ui).has("Command"),
		"COMMAND: a skill's tooltip lists its command next to MP and cooldown; a skill without one lists none")
	I18n.set_locale("zh_CN")
	await _step(2)
	texts = _help_texts(hud)
	await _mouse_move(skills_ui.tree_slot("rising_slash").get_global_rect().get_center())
	rows = _tooltip_rows(skills_ui)
	_check(texts.has("移动      WASD / ↑←↓→ (连按 2 下 = 冲刺)        跳跃  空格        攻击  J  (连按 3 下 = 连击)") and texts.has("指令    点一下方向键, 再按 J / 空格 / Q / E: 放出配了这条指令的技能 (回复 20% MP)") and rows.get("指令") == "↑ + J",
		"COMMAND: the help lines and the tooltip's command row follow the language")
	I18n.set_locale("en")
	await _step(2)
	var panel: Control = hud._help.get_parent()
	_check(is_equal_approx(panel.global_position.x, 16.0) and panel.get_global_rect().end.y <= 256.0,
		"COMMAND: with the two extra lines the town's help panel still clears the gate signs (bottom y = %.0f)" % panel.get_global_rect().end.y)
	await _drop(main)

# ---------------------------------------------------------------- 冲刺 / 跑攻
## 双击并按住左 / 右方向键 = 冲刺(比走路快、纵深不能改); 冲刺中按攻击键 = 跑攻(连击之外的一段基本攻击, 能强制接技能), 按跳跃键 = 前冲跳跃;
## 出手 / 受击 / 锁输入结束冲刺。配置在 skills.json 的 basic.dash, 不写 = 人物不会冲刺
func _test_dash() -> void:
	# ---- 配置(真正的表)
	SkillDB.ensure_loaded()
	var dash := SkillDB.basic_dash()
	_check(SkillDB.errors.is_empty() and SkillDB.has_dash() and dash != null and dash.anim == "attack_dash" and dash.damage == 16 and is_equal_approx(dash.lunge, 1152.0)
		and is_equal_approx(dash.duration, 0.45) and is_equal_approx(dash.active_from, 0.08) and is_equal_approx(dash.active_to, 0.2) and is_equal_approx(dash.cancel_from, 0.2) and dash.skill == "",
		"DASH CONFIG: the dash attack is a basic attack of its own in skills.json (basic.dash.attack: its own animation, hit window, damage, lunge; cancel_from defaults to the end of the hit window)")
	_check(is_equal_approx(SkillDB.dash_speed(), 1.6) and is_equal_approx(SkillDB.dash_window(), 0.3) and SkillDB.dash_anim() == "dash"
		and SkillDB.DASH_ACTIONS == ["move_left", "move_right"],
		"DASH CONFIG: how much faster than walking a dash is, how close together the two taps must be, which keys dash, and the animation looped while dashing")
	var frames: SpriteFrames = load(SkillDB.PLAYER_FRAMES)
	_check(frames.has_animation("dash") and frames.get_animation_loop("dash") and frames.has_animation("attack_dash") and not frames.get_animation_loop("attack_dash"),
		"DASH CONFIG: the player has a looping dash animation and a non-looping dash attack animation")

	# ---- 写坏的 basic.dash 会被报出来, 坏值换成能用的(直接喂数据, 不动真正的配置文件)
	var ok_skill := {"id": "d_ok", "name": "Ok", "type": "passive", "icon": "res://icon.svg", "stats": {"atk": 1}}
	SkillDB._reset()
	SkillDB._parse({
		"basic": {"ground": [{}], "air": {}, "dash": {"speed": 0, "window": -1, "anim": "moonwalk", "bonus": 1, "attack": {"to": 0.9, "knockback": -5}}},
		"skills": [ok_skill],
	})
	SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := SkillDB.errors
	_check(bad.size() == 6 and _reports(bad, "basic.dash 里有不认识的字段 'bonus'") and _reports(bad, "basic.dash 的 speed 要 > 0") and _reports(bad, "basic.dash 的 window 要 > 0")
		and _reports(bad, "basic.dash 的 anim: 人物没有 'moonwalk' 这个动画") and _reports(bad, "basic.dash 的 attack: to(0.90) 超过了动作的时长")
		and _reports(bad, "basic.dash 的 attack 的 knockback 要是一个 >= 0 的数"),
		"DASH VALIDATION: every broken value in basic.dash is reported (an unknown key, a speed / window that is not > 0, a missing animation, a dash attack whose hit window outlasts its motion, a negative knockback) (%d)" % bad.size())
	var junk := SkillDB.basic_dash()
	_check(SkillDB.has_dash() and is_equal_approx(SkillDB.dash_speed(), SkillDB.DEFAULT_DASH_SPEED) and is_equal_approx(SkillDB.dash_window(), SkillDB.DEFAULT_DASH_WINDOW)
		and junk != null and junk.anim == "attack_dash" and is_equal_approx(junk.active_to, 0.4) and is_equal_approx(junk.knockback, 658.0) and is_equal_approx(junk.cancel_from, 0.4),
		"DASH VALIDATION: broken values fall back to usable ones (the default speed and tap window; the dash attack keeps its default knockback, its hit window is cut to the motion's length, cancel_from follows)")
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}, "dash": "run"}, "skills": [ok_skill]})
	SkillDB._loaded = true
	bad = SkillDB.errors
	_check(bad.size() == 1 and _reports(bad, "basic.dash 不是一个对象") and not SkillDB.has_dash() and SkillDB.basic_dash() == null,
		"DASH VALIDATION: basic.dash has to be an object - anything else means no dash")
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}}, "skills": [ok_skill]})
	SkillDB._loaded = true
	_check(SkillDB.errors.is_empty() and not SkillDB.has_dash() and SkillDB.basic_dash() == null and SkillDB.dash_anim() == "dash",
		"DASH VALIDATION: a config without basic.dash simply has no dash (nothing to report)")
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}, "dash": {}}, "skills": [ok_skill]})
	SkillDB._loaded = true
	junk = SkillDB.basic_dash()
	_check(SkillDB.errors.is_empty() and SkillDB.has_dash() and is_equal_approx(SkillDB.dash_speed(), 1.5) and is_equal_approx(SkillDB.dash_window(), 0.3) and junk != null
		and junk.anim == "attack_dash" and junk.box == AttackDef.new().box and junk.damage == AttackDef.new().damage and is_equal_approx(junk.cancel_from, junk.active_to),
		"DASH VALIDATION: an empty basic.dash switches the dash on with everything at its default (the dash attack is AttackDef's defaults with the attack_dash animation)")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.has_dash(), "DASH VALIDATION: the real config loads again after the broken ones")

	# ---- 游戏里: 冲刺
	var main := await _spawn_main()
	_pacify(main)
	var player := _player(main)
	player.global_position = _at(main, Vector2(400.0, 416.0))
	player.facing = 1
	await _step(2)
	_check(player.dash_attack != null and is_equal_approx(player.dash_attack.duration, 0.45) and player.dash_attack.anim == "attack_dash" and not player.is_dashing(),
		"DASH: setup - the player is able to dash and starts out standing still")
	var walk: float = player.move_speed
	var run: float = walk * SkillDB.dash_speed()

	# 只按住方向键: 走路
	Input.action_press("move_right")
	await _step(3)
	_check(not player.is_dashing() and player.state == Entity.State.MOVE and player.anim.animation == "move" and is_equal_approx(player.velocity.x, walk),
		"DASH: just holding a direction key is walking, not dashing")
	Input.action_release("move_right")
	await _step(2)
	# 隔得太久的两下: 也是走路
	await _tap("move_right")
	await _step(20)   # 0.33 秒 > window(0.3)
	Input.action_press("move_right")
	await _step(2)
	_check(not player.is_dashing() and player.anim.animation == "move", "DASH: two taps further apart than the window (0.33 s) are just walking")
	Input.action_release("move_right")
	await _step(2)
	# 双击上下: 不算
	for action in ["move_up", "move_down"]:
		await _double_tap(action)
		_check(not player.is_dashing() and player.anim.animation == "move", "DASH: double-tapping %s does not dash (only left / right dash)" % action)
		Input.action_release(action)
		await _step(2)
	player.global_position = _at(main, Vector2(400.0, 416.0))
	await _step(2)

	# 双击并按住右: 往右冲
	await _double_tap("move_right")
	var x0 := player.global_position.x
	var y0 := player.global_position.y
	var stayed := true
	for i in 10:
		stayed = stayed and player.is_dashing() and player.state == Entity.State.MOVE and player.anim.animation == "dash"
		await _step(1)
	var ran := player.global_position.x - x0
	_check(stayed and player.facing == 1 and is_equal_approx(player.velocity.x, run) and is_equal_approx(player.velocity.y, 0.0) and ran > walk * 10.0 / 60.0 * 1.4,
		"DASH: double-tapping a direction and holding it makes the player dash that way - still the MOVE state, but with the dash animation and faster than walking (%.0f px in 10 frames vs %.0f walking)" % [ran, walk * 10.0 / 60.0])
	var hud: CanvasLayer = main.get_node("HUD")
	var height_label: Label = hud._labels["height"]
	_check(height_label.text.ends_with(I18n.t("(dashing)")), "DASH: the status panel shows the stance as dashing (%s)" % height_label.text)
	# 冲刺中按上下: 纵深不变
	Input.action_press("move_up")
	await _step(5)
	var straight := is_equal_approx(player.global_position.y, y0)
	Input.action_release("move_up")
	_check(straight and player.is_dashing() and player.facing == 1, "DASH: holding up / down while dashing changes nothing - a dash runs in a straight line")
	# 松开: 冲刺结束
	Input.action_release("move_right")
	await _step(2)
	_check(not player.is_dashing() and player.state == Entity.State.IDLE and player.anim.animation == "idle", "DASH: releasing the key ends the dash")
	# 反方向
	await _double_tap("move_left")
	x0 = player.global_position.x
	await _step(6)
	_check(player.is_dashing() and player.facing == -1 and is_equal_approx(player.velocity.x, -run) and player.global_position.x < x0 - 40.0, "DASH: double-tapping the other direction dashes that way")
	Input.action_press("move_right")   # 冲刺中按了反方向
	await _step(2)
	_check(not player.is_dashing() and player.state == Entity.State.IDLE, "DASH: pressing the opposite direction ends the dash (both held: standing still)")
	Input.action_release("move_left")
	await _step(2)
	_check(not player.is_dashing() and player.state == Entity.State.MOVE and player.anim.animation == "move" and is_equal_approx(player.velocity.x, walk),
		"DASH: ...and still holding that one key afterwards is just walking - the dash does not come back by itself")
	# 冲刺中直接双击反方向: 第一下结束现在的冲刺, 第二下起跑; 旧的那个键还按着的话不冲(先松开)
	await _double_tap("move_right")
	await _double_tap("move_left")
	_check(not player.is_dashing(), "DASH: double-tapping the opposite way while the first key is still held does not dash - let go of the old key first")
	Input.action_release("move_right")
	await _double_tap("move_left")
	_check(player.is_dashing() and player.facing == -1, "DASH: ...with only the new key held the double-tap dashes that way")
	Input.action_release("move_left")
	await _step(2)
	player.global_position = _at(main, Vector2(300.0, 416.0))
	await _step(2)

	# 冲刺中按跳跃: 前冲跳跃, 冲刺不断
	await _double_tap("move_right")
	Input.action_press("jump")
	await _step(4)
	Input.action_release("jump")
	_check(player.is_airborne() and player.is_dashing() and player.state == Entity.State.JUMP and is_equal_approx(player.velocity.x, run),
		"DASH: the jump key while dashing is a running jump - airborne, still dashing at dash speed")
	var landed := await _until(func() -> bool: return not player.is_airborne(), 90)
	await _step(2)
	_check(landed and player.is_dashing() and player.state == Entity.State.MOVE and player.anim.animation == "dash" and is_equal_approx(player.velocity.x, run),
		"DASH: ...the dash survives the jump and carries on after landing while the key is held")
	# 前冲跳跃的空中按攻击: 还是空中攻击, 冲刺到此为止
	Input.action_press("jump")
	await _step(3)
	Input.action_release("jump")
	await _tap("attack")
	_check(player.anim.animation == "attack_air" and not player.is_dashing(), "DASH ATTACK: in the air, even while dashing, the attack key is the air attack - and it ends the dash")
	await _until(func() -> bool: return not player.is_airborne(), 90)
	Input.action_release("move_right")
	await _step(2)
	# 空中双击: 不起跑
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(3)
	await _double_tap("move_right")
	_check(player.is_airborne() and not player.is_dashing() and is_equal_approx(player.velocity.x, walk), "DASH: a double-tap in mid-air starts no dash")
	await _until(func() -> bool: return not player.is_airborne(), 90)
	Input.action_release("move_right")
	await _step(2)

	# ---- 跑攻
	player.global_position = _at(main, Vector2(400.0, 416.0))
	player.facing = 1
	var ogre := _spawn_monster(main, "ogre", Vector2(520, 416))
	ogre.max_hp = 5000
	ogre.hp = 5000
	await _step(2)
	var dmg := _damage(player, ogre, player.dash_attack)
	var hp0 := ogre.hp
	await _double_tap("move_right")
	var x_start := player.global_position.x
	await _tap("attack")
	_check(player.state == Entity.State.ATTACK and player.anim.animation == "attack_dash" and player._dash_hit and player._combo_step == -1 and not player.is_dashing() and player.battle.hazards.is_empty(),
		"DASH ATTACK: the attack key while dashing is the dash attack - its own animation, outside the combo, and the dash is over")
	var hit := await _until(func() -> bool: return ogre.hp < hp0, 20)
	_check(hit and ogre.hp == hp0 - dmg, "DASH ATTACK: it deals its own damage (hp %d -> %d)" % [hp0, ogre.hp])
	var over := await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _step(1)
	var lunged := player.global_position.x - x_start
	_check(over and player.state == Entity.State.MOVE and not player.is_dashing() and not player._dash_hit and player.anim.animation == "move" and is_equal_approx(player.velocity.x, walk)
		and lunged > 120.0 and lunged < 260.0,
		"DASH ATTACK: it lunges forward (%.0f px) and, once over, the player is merely walking although the key is still held - no new dash without a double-tap" % lunged)
	await _tap("attack")
	_check(player.anim.animation == "attack" and player._combo_step == 0 and not player._dash_hit, "DASH ATTACK: the next press after a dash attack starts the combo from hit 1 (the dash attack is not part of the chain)")
	await _step(40)
	Input.action_release("move_right")
	await _step(2)
	# 跑攻里按的攻击键: 缓冲着, 到了 cancel_from 从第一段打起(中间不回站立)
	player.global_position = _at(main, Vector2(400.0, 416.0))
	ogre.global_position = _at(main, Vector2(900.0, 416.0))   # 挪远: 这一下不挨打, 没有顿帧
	ogre.knockback = Vector2.ZERO
	await _step(2)
	await _double_tap("move_right")
	await _tap("attack")                 # 跑攻开始
	await _step(2)
	Input.action_press("attack")         # 跑攻还在播: 缓冲
	await _step(1)
	Input.action_release("attack")
	_check(player._attack_queued and player._dash_hit and player.state == Entity.State.ATTACK, "DASH ATTACK: an attack key pressed during the dash attack is buffered")
	var chained := await _until(func() -> bool: return player._combo_step == 0, 30)
	_check(chained and player.state == Entity.State.ATTACK and player.anim.animation == "attack" and not player._dash_hit and not player._attack_queued,
		"DASH ATTACK: ...and at cancel_from the combo starts from hit 1 without ever standing around")
	await _step(60)
	Input.action_release("move_right")
	await _step(2)

	# 跑攻里也能强制接技能
	var book := player.skills
	player.level = 30
	book.add_sp(600)
	var learned := true
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash",
			"shockwave", "shockwave", "shockwave", "force_shockwave"]:
		learned = learned and book.learn(id, player.level)
	book.set_slot(0, "shockwave")
	_check(learned and book.is_forced("shockwave"), "DASH ATTACK: setup - Shockwave is learned together with its Force skill (bar slot 1)")
	player.global_position = _at(main, Vector2(400.0, 416.0))
	player.facing = 1
	player.mp = float(player.max_mp)
	var casts: Array = []
	player.skill_cast.connect(func(def: SkillDef, _rank: int, _healed: int) -> void: casts.append(def.id))
	await _step(80)   # 等 "SP +600" 飘走、上一段播完
	await _double_tap("move_right")
	await _tap("attack")                 # 跑攻开始
	await _step(2)
	Input.action_press("skill_1")        # 跑攻里按技能键: 缓冲
	await _step(1)
	Input.action_release("skill_1")
	_check(player._queued_skill != null and player._queued_skill.id == "shockwave" and casts.is_empty(), "DASH ATTACK: a skill key with Force learned, pressed during the dash attack, is buffered just like in the combo")
	var forced := true
	var waited := 0
	while waited < 40 and casts.is_empty():
		await _step(1)
		waited += 1
		forced = forced and player.state == Entity.State.ATTACK
	_check(casts == ["shockwave"] and forced and player._segments[0].skill == "shockwave" and not player._dash_hit and player._combo_step == -1 and player._queued_skill == null,
		"DASH ATTACK: at cancel_from the dash attack is cut short and the forced skill starts in that same frame (came out after %d more frames)" % waited)
	await _step(70)
	Input.action_release("move_right")
	await _step(2)

	# 冲刺中按攻击键不看指令: 学了升龙斩(↑ + 攻击键), 冲刺中点 ↑ 再按 J 出来的还是跑攻
	player.global_position = _at(main, Vector2(400.0, 416.0))
	player.mp = float(player.max_mp)
	casts.clear()
	await _step(20)
	await _double_tap("move_right")
	await _tap("move_up")
	await _tap("attack")
	_check(player._dash_hit and player.anim.animation == "attack_dash" and casts.is_empty(),
		"DASH ATTACK: the attack key while dashing is always the dash attack - a matching command (up + attack = Rising Slash) is not even checked")
	await _step(50)
	Input.action_release("move_right")
	await _step(2)

	# 冲刺中按跳跃键: 照旧先对指令。学了冲锋斩(→ + 跳跃键): 双击之后马上按空格是冲锋斩, 不是前冲跳跃
	_check(book.learn("charge_strike", player.level), "DASH: setup - Charge Strike (right + the jump key) is learned")
	await _step(80)
	player.global_position = _at(main, Vector2(400.0, 416.0))
	player.mp = float(player.max_mp)
	book._cooldowns.clear()
	casts.clear()
	await _double_tap("move_right")
	await _tap("jump")
	_check(casts == ["charge_strike"] and not player.is_airborne(), "DASH: the jump key during a dash still checks commands first - tap right twice, then Space is Charge Strike, not a running jump")
	await _step(60)
	Input.action_release("move_right")
	await _step(2)
	book.start_cooldown(SkillDB.skill("charge_strike"))
	player.mp = float(player.max_mp)
	await _double_tap("move_right")
	Input.action_press("jump")
	await _step(4)
	Input.action_release("jump")
	_check(casts.size() == 1 and player.is_airborne() and player.is_dashing(), "DASH: ...with that skill cooling down the jump key falls back to its job during a dash: the running jump")
	await _until(func() -> bool: return not player.is_airborne(), 90)
	Input.action_release("move_right")
	await _step(2)

	# 冲刺中照常能放技能; 放完不再冲刺
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	casts.clear()
	await _step(70)
	await _double_tap("move_right")
	_check(player.try_cast(0) and casts == ["shockwave"], "DASH: a skill can be cast while dashing as while walking")
	await _step(1)
	_check(player.state == Entity.State.ATTACK and not player.is_dashing(), "DASH: ...and the dash ends with the skill")
	await _step(70)
	Input.action_release("move_right")
	await _step(2)

	# 被打中: 冲刺结束; 硬直过了还按着方向也只是走路
	var weak := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0})
	await _step(20)
	await _double_tap("move_right")
	player.take_hit(ogre, Hitbox.new(ogre, weak))
	await _step(1)
	_check(player.state == Entity.State.HURT and not player.is_dashing(), "DASH: getting hit ends the dash")
	await _step(20)   # 硬直 0.2 秒过去了
	_check(player.state == Entity.State.MOVE and not player.is_dashing() and is_equal_approx(player.velocity.x, walk), "DASH: ...and once the stun is over, the still-held key is just walking again")
	# 锁输入(切换房间): 冲刺结束
	await _double_tap("move_right")
	player.input_locked = true
	await _step(1)
	_check(not player.is_dashing() and player.state == Entity.State.IDLE, "DASH: locked input (changing room) ends the dash")
	player.input_locked = false
	Input.action_release("move_right")
	await _step(2)
	# 攻击动作里双击的也算(任务 68 的后摇取消): 到了取消点动作就完、当场起跑; 单按一下的只是走(细则见 _test_recovery_cancel)
	await _tap("attack")                 # 第一段开始
	await _step(2)
	Input.action_press("move_right")     # 动作里的第一下
	await _step(1)
	Input.action_release("move_right")
	await _step(1)
	Input.action_press("move_right")     # 第二下, 按住
	var cut := await _until(func() -> bool: return player.state != Entity.State.ATTACK, 40)
	await _step(2)
	_check(cut and player.state == Entity.State.MOVE and player.is_dashing() and player.anim.animation == "dash",
		"DASH: a double-tap made during an attack motion counts (the recovery cancel of task 68) - at the cancel point the rest of the motion is dropped and the dash is under way")
	Input.action_release("move_right")
	await _step(2)
	# 重生把冲刺清掉
	await _double_tap("move_right")
	player.reset(player.global_position)
	_check(not player.is_dashing() and player._dash_tap.is_empty() and not player._dash_hit and player.state == Entity.State.IDLE, "DASH: respawning clears the dash and the tap record")
	Input.action_release("move_right")
	await _step(2)

	# 跑攻跟攻速、吃普攻加成(和连击 / 空中攻击一样): 基础精通 3 级(+7%)、专注 2 级(+2% 攻速)
	var plain: AttackDef = player.dash_attack
	for i in 3:
		book.learn("basic_mastery", player.level)
	for i in 2:
		book.learn("focus", player.level)
	var boosted: AttackDef = player.dash_attack
	_check(plain.damage == 16 and boosted != plain and boosted.damage == 17 and is_equal_approx(boosted.duration, 0.45 / 1.02) and is_equal_approx(boosted.active_from, 0.08 / 1.02)
		and is_equal_approx(boosted.cancel_from, 0.2 / 1.02) and is_equal_approx(boosted.lunge, 1152.0 * 1.02) and is_equal_approx(boosted.speed, 1.02),
		"DASH ATTACK: like the other basic attacks the dash attack follows attack speed (a shorter motion, a faster lunge) and the basic attack bonus (damage %d -> %d)" % [plain.damage, boosted.damage])
	await _drop(main)

	# ---- 地牢里的说明面板: 跑攻并在连击那一行(不加行: 面板本来就已经挨到横幅了, 也不变宽)
	main = await _spawn_main()
	hud = main.get_node("HUD")
	var help := _help_texts(hud)
	var help_panel: Control = hud._help.get_parent()
	await _step(1)
	_check(help.has("Combo      J x3: the last hit knocks down          Dash attack      J while dashing") and help.size() == 11 and help_panel.get_global_rect().end.y <= 306.0
		and help_panel.get_global_rect().end.x <= 606.0,
		"DASH: the dungeon's help panel explains the dash attack on the combo line - title + subtitle + 9 lines as before, and no wider (bottom y %.0f, right x %.0f)" % [help_panel.get_global_rect().end.y, help_panel.get_global_rect().end.x])
	await _drop(main)

	# ---- 人物不会冲刺(配置里没有 basic.dash): 双击只是走路, 说明面板不提
	SkillDB._reset()
	SkillDB._parse({"basic": {"ground": [{}], "air": {}}, "skills": [ok_skill]})
	SkillDB._loaded = true
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	player.global_position = _at(main, Vector2(400.0, 416.0))
	await _step(2)
	await _double_tap("move_right")
	await _step(4)
	_check(player.dash_attack == null and not player.is_dashing() and player.anim.animation == "move" and is_equal_approx(player.velocity.x, player.move_speed),
		"DASH: with no basic.dash in the config a double-tap is just walking")
	Input.action_release("move_right")
	help = _help_texts(main.get_node("HUD"))
	_check(help.has("Combo      J x1: the last hit knocks down"), "DASH: ...and the help panel then says nothing about a dash attack")
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

	# ---- 城镇: 第一行写着连按两下 = 冲刺(中文也是), 面板还是 6 行、不压门牌、不变宽; 城镇里也能冲刺
	main = await _spawn()
	hud = main.get_node("HUD")
	player = _player(main)
	var texts := _help_texts(hud)
	var panel: Control = hud._help.get_parent()
	_check(texts.has("Move      WASD / ↑←↓→ (x2 = dash)        Jump  Space        Attack  J  (x3 = combo)") and texts.size() == 8, "DASH: the town's help panel mentions the dash on its first line and still has only 6 lines (title + subtitle + 6)")
	_check(is_equal_approx(panel.global_position.x, 16.0) and panel.get_global_rect().end.y <= 256.0 and panel.get_global_rect().end.x <= 612.0,
		"DASH: the town's help panel with the dash note still clears the gate signs and is no wider than before (bottom y %.0f, right x %.0f)" % [panel.get_global_rect().end.y, panel.get_global_rect().end.x])
	await _double_tap("move_right")
	await _step(3)
	_check(player.is_dashing() and player.anim.animation == "dash", "DASH: the player can dash in town as well (attacks work there too)")
	Input.action_release("move_right")
	I18n.set_locale("zh_CN")
	await _step(2)
	texts = _help_texts(hud)
	await _step(1)
	_check(texts.has("移动      WASD / ↑←↓→ (连按 2 下 = 冲刺)        跳跃  空格        攻击  J  (连按 3 下 = 连击)") and texts.size() == 8
		and panel.get_global_rect().end.y <= 256.0 and panel.get_global_rect().end.x <= 598.0,
		"DASH: the line follows the language (zh_CN: 连按 2 下 = 冲刺) and the panel still clears the gate signs (bottom y %.0f, right x %.0f)" % [panel.get_global_rect().end.y, panel.get_global_rect().end.x])
	I18n.set_locale("en")
	await _step(2)
	await _drop(main)

# ---------------------------------------------------------------- 强制取消 / 霸体
## 强制是技能树里的一种技能(type 是 force): 学了它, 被强制的技能就能在普攻的一段后面直接接出来(取消普攻);
## 霸体在技能表和怪物表里(armor): 挨打照样掉血, 但动作不停——不顿帧、不硬直、不击退、不击飞
func _test_cancel_armor() -> void:
	# ---- 配置(真正的表)
	SkillDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	var force := SkillDB.skill("force_shockwave")
	var wave := SkillDB.skill("shockwave")
	_check(SkillDB.errors.is_empty() and force != null and force.type == SkillDef.Type.FORCE and force.force_skill == "shockwave" and force.max_rank == 1
		and force.requires == [{"id": "shockwave", "rank": 3}] and SkillDB.force_of("shockwave") == force and SkillDB.force_of("rising_slash") == null
		and SkillDB.type_name(force) == "Force Cancel",
		"FORCE CONFIG: a force skill is a skill of its own in the tree: it names the skill it forces and requires that skill at a rank")
	_check(wave.super_armor and SkillDB.skill("war_cry").super_armor and not SkillDB.skill("rising_slash").super_armor and not SkillDB.skill("frenzy").super_armor
		and SkillDB.attack(wave, 1).super_armor and not SkillDB.attack(SkillDB.skill("rising_slash"), 1).super_armor,
		"ARMOR CONFIG: a skill's \"armor\": true reaches the skill and the attack built from it; the others carry none")
	_check(MonsterDB.errors.is_empty() and MonsterDB.monster("ogre_boss").super_armor and MonsterDB.monster("ogre").attack.super_armor
		and not MonsterDB.monster("ogre").super_armor and not MonsterDB.monster("ogre_boss").attack.super_armor and not MonsterDB.monster("slime").super_armor,
		"ARMOR CONFIG: a monster is armored for good with \"armor\" on its entry, or only while it swings with \"armor\" on its attack")

	# ---- 写坏的强制 / 霸体会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	var atk := func(id: String, pos: Array, extra := {}) -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "type": "attack", "icon": "res://icon.svg", "pos": pos,
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}]}
		for k in extra:
			raw[k] = extra[k]
		return raw
	var frc := func(id: String, pos: Array, extra := {}) -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "type": "force", "icon": "res://icon.svg", "pos": pos}
		for k in extra:
			raw[k] = extra[k]
		return raw
	SkillDB._reset()
	SkillDB._parse({
		"basic": {"ground": [{}], "air": {}},
		"skills": [
			atk.call("v_slash", [0, 0]),
			atk.call("v_badflag", [1, 0], {"armor": "yes"}),
			{"id": "v_cry", "name": "Cry", "type": "buff", "icon": "res://icon.svg", "pos": [2, 0], "time": 5, "stats": {"atk": 3}, "armor": true},
			{"id": "v_heal", "name": "Heal", "type": "buff", "icon": "res://icon.svg", "pos": [3, 0], "heal": 20, "armor": true},
			{"id": "v_iron", "name": "Iron", "type": "passive", "icon": "res://icon.svg", "pos": [4, 0], "stats": {"atk": 1}, "armor": true},
			frc.call("v_ok", [0, 1], {"skill": "v_slash", "requires": [{"id": "v_slash", "rank": 1}]}),
			frc.call("v_ok_buff", [1, 1], {"skill": "v_cry", "requires": [{"id": "v_cry", "rank": 1}]}),
			frc.call("v_nosuch", [2, 1], {"skill": "no_such"}),
			frc.call("v_nokey", [3, 1], {"requires": [{"id": "v_slash", "rank": 1}]}),
			frc.call("v_passive", [4, 1], {"skill": "v_iron", "requires": [{"id": "v_iron", "rank": 1}]}),
			frc.call("v_force", [0, 2], {"skill": "v_ok"}),
			frc.call("v_noreq", [1, 2], {"skill": "v_slash"}),
			frc.call("v_twice", [2, 2], {"skill": "v_slash", "max_rank": 2, "requires": [{"id": "v_slash", "rank": 1}], "command": "↓+attack"}),
		],
	})
	SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := SkillDB.errors
	# str(报错列表) 里的引号是转义过的, 带引号的字样要一条一条数
	var tally := func(fragment: String) -> int:
		var n := 0
		for e in bad:
			n += 1 if e.contains(fragment) else 0
		return n
	_check(bad.size() == 11 and _reports(bad, "v_badflag' 的 armor 只能是 true / false") and _reports(bad, "带 armor(霸体)的增益要有 stats 和 time") and not _reports(bad, "v_iron' 里有不认识的字段")
		and _reports(bad, "要强制的技能 'no_such' 不存在") and str(bad).count("强制技能要有 skill") == 1 and not _reports(bad, "要强制的技能 '' 不存在")
		and str(bad).count("只能强制主动技能") == 2 and _reports(bad, "强制技能要把 'v_slash' 写进 requires") and _reports(bad, "强制技能只有 1 级")
		and _reports(bad, "强制技能自己放不出来, 不能配指令") and tally.call("强制的是同一个技能 'v_slash'") == 2,
		"FORCE / ARMOR VALIDATION: every broken force skill is reported once (no skill named, unknown / non-active skill, not in its own prerequisites, more than one rank, a command, two sharing a skill), so is a bad armor flag (%d)" % bad.size())
	_check(not SkillDB.skill("v_badflag").super_armor and not SkillDB.skill("v_heal").super_armor and SkillDB.skill("v_cry").super_armor
		and SkillDB.skill("v_twice").max_rank == 1 and not SkillDB.skill("v_twice").has_command() and SkillDB.force_of("v_slash") != null
		and SkillDB.force_of("v_cry") != null and SkillDB.force_of("v_cry").id == "v_ok_buff",
		"FORCE / ARMOR VALIDATION: broken values fall back to usable ones (no armor, one rank, no command); well-formed force skills are kept")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.ids().has("force_shockwave"), "FORCE VALIDATION: the real config loads again after the broken one")
	force = SkillDB.skill("force_shockwave")   # 重读之后是新的对象
	wave = SkillDB.skill("shockwave")
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "m_ok", "name": "Ok", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "armor": true, "attack": {"box": [10, 0, 92, 150], "armor": true}},
		{"id": "m_bad", "name": "Bad", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "armor": "yes", "attack": {"box": [10, 0, 92, 150], "armor": 1}},
	]})
	MonsterDB._loaded = true
	var mbad := MonsterDB.errors
	_check(mbad.size() == 2 and _reports(mbad, "怪物 'm_bad' 的 armor 只能是 true / false") and _reports(mbad, "m_bad' 的 attack 的 armor 只能是 true / false")
		and not MonsterDB.monster("m_bad").super_armor and not MonsterDB.monster("m_bad").attack.super_armor
		and MonsterDB.monster("m_ok").super_armor and MonsterDB.monster("m_ok").attack.super_armor,
		"ARMOR VALIDATION: a monster's armor flags must be true / false (%d reported); good ones are kept" % mbad.size())
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and MonsterDB.ids().has("ogre_boss"), "ARMOR VALIDATION: the real table loads again after the broken one")

	# ---- 技能书: 强制技能和被动一样, 学了就生效、放不上技能栏
	var book := SkillBook.new()
	book.sp_total = 300
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "shockwave", "shockwave", "shockwave"]:
		book.learn(id, 30)
	_check(book.rank("shockwave") == 3 and not book.is_forced("shockwave") and not book.set_slot(0, "force_shockwave"),
		"FORCE BOOK: a force skill cannot go on the skill bar, and its skill is not forced until the force skill is learned")
	_check(not book.learn("force_shockwave", 9) and book.learn("force_shockwave", 10) and book.is_forced("shockwave") and not book.is_forced("rising_slash")
		and not book.learn("force_shockwave", 30) and book.why_not_learn("force_shockwave", 30) == "Already at max rank",
		"FORCE BOOK: learning it (it needs the character's level) makes its skill forced; it has a single rank")
	_check(book.why_not_forget("shockwave") == "Needed by Force - Shockwave" and not book.forget("shockwave"),
		"FORCE BOOK: while the force skill is learned, the forced skill cannot drop below its requirement")
	_check(book.forget("force_shockwave") and not book.is_forced("shockwave") and book.forget("shockwave") and book.rank("shockwave") == 2,
		"FORCE BOOK: forgetting the force skill gives that freedom back")

	# ---- 人物: 普攻的一段里按键 -> 到了 cancel_from 强制取消普攻、同一帧接出技能
	var main := await _spawn_main()
	_pacify(main)
	var player := _player(main)
	player.level = 30
	book = player.skills
	book.add_sp(600)
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "shockwave", "shockwave", "shockwave"]:
		book.learn(id, player.level)
	book.set_slot(0, "shockwave")
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	var casts: Array = []
	player.skill_cast.connect(func(def: SkillDef, _rank: int, _healed: int) -> void: casts.append(def.id))

	# 没学强制: 普攻里按技能键什么都不发生(老样子)
	await _tap("attack")                                  # 第 0 帧: 第一段开始
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(40)
	_check(casts.is_empty() and player.state != Entity.State.ATTACK and player._queued_skill == null,
		"FORCE: until the force skill is learned, a skill key pressed during a basic hit still does nothing")
	await _step(40)   # 等连击过期
	# 学了强制: 按下的键先缓冲, 这一段到了 cancel_from(0.22 秒 = 第 14 帧)同一帧换成技能
	book.learn("force_shockwave", player.level)
	player.mp = float(player.max_mp)
	var mp0: float = player.mp
	await _tap("attack")                                  # 第 0 帧: 第一段开始
	Input.action_press("skill_1")                         # 第 2 帧: 还在挥, 先缓冲
	await _step(1)
	Input.action_release("skill_1")
	_check(player._queued_skill == wave and not player._attack_queued and player._segments[0].skill == "" and casts.is_empty(),
		"FORCE: the skill key pressed mid-swing is buffered - nothing comes out yet")
	var stayed := true
	var frames := 0
	while frames < 60 and player._segments[0].skill == "":
		await _step(1)
		frames += 1
		stayed = stayed and player.state == Entity.State.ATTACK
	_check(casts == ["shockwave"] and stayed and frames == 12 and is_equal_approx(player.attack_time, 0.0) and player._queued_skill == null
		and player._combo_step == -1 and player.anim.sprite.frame == 0 and player.mp < mp0 and book.cooldown_left("shockwave") > 8.0,
		"FORCE: at cancel_from (0.22 s = the 14th frame) the basic hit is cut short and the skill starts in that same frame - never a frame of standing around, the motion restarts, MP and cooldown as usual (came out after %d more frames)" % frames)
	await _step(70)   # 震地波 0.55 秒
	# 面前有靶子: 普攻这一下先打中, 然后是技能; 连击的第二段不会出来
	var ogre := _spawn_monster(main, "ogre", Vector2(450, 416))
	ogre.max_hp = 3000
	ogre.hp = 3000
	var order: Array = []
	ogre.hit_taken.connect(func(_t: Entity, _a: Entity, h: Hitbox) -> void: order.append(h.def.skill))
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	await _step(3)
	var hp0 := ogre.hp
	var dmg0 := _damage(player, ogre, player.basic_combo[0])
	var dmg_wave := _damage(player, ogre, SkillDB.attack(wave, 3, player.skill_damage_scale()))
	await _tap("attack")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(120)
	_check(order == ["", "shockwave"] and casts == ["shockwave", "shockwave"] and ogre.hp == hp0 - dmg0 - dmg_wave,
		"FORCE: with a target in reach the basic hit lands first, then the skill follows - hit 2 of the combo never comes out (hp %d -> %d)" % [hp0, ogre.hp])
	# 技能在冷却: 不缓冲, 缓冲的攻击键照常接下一段
	book._cooldowns.clear()
	book.start_cooldown(wave)
	var n0 := casts.size()
	await _tap("attack")
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	_check(player._queued_skill == null and player._attack_queued, "FORCE: a skill that cannot come out right now (cooling down) is not buffered - the attack key keeps its normal job")
	var chained := await _until(func() -> bool: return player._combo_step == 1, 60)
	_check(chained and casts.size() == n0 and player.anim.animation == "attack_2", "FORCE: ...so the buffered attack key still chains into hit 2")
	await _step(90)
	# 最近的按下优先: 先按了技能又按攻击键 -> 接下一段
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	await _tap("attack")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	_check(player._queued_skill == null and player._attack_queued, "FORCE: the newest press wins - an attack key after the skill key replaces the buffered skill")
	chained = await _until(func() -> bool: return player._combo_step == 1, 60)
	_check(chained and casts.size() == n0, "FORCE: ...and the combo carries on with hit 2")
	await _step(90)
	# 指令 + 强制: 普攻里点 ↓ 再按跳跃键 = 震地波(平时普攻里按跳跃什么都不发生)
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	await _tap("attack")
	await _tap("move_down")
	await _tap("jump")
	var casted := await _until(func() -> bool: return casts.size() > n0, 60)
	_check(casted and casts.back() == "shockwave" and not player.is_airborne() and player._combo_step == -1,
		"FORCE: a command works the same way - tap down, then the jump key in the middle of a basic hit brings out Shockwave")
	await _step(70)
	# 连击的最后一段里也能接
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	var pressed := 0
	while player._combo_step < 2 and pressed < 20:
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		await _step(2)
		pressed += 1
	_check(player._combo_step == 2 and player.state == Entity.State.ATTACK and player.anim.animation == "attack_3", "FORCE: setup - the third hit of the combo is swinging")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	casted = await _until(func() -> bool: return casts.size() > n0, 60)
	_check(casted and player._segments[0].skill == "shockwave" and player._combo_step == -1, "FORCE: the last hit of the combo can be cut short the same way, at its own cancel_from")
	await _step(70)
	# 还没到 cancel_from 就被打中: 缓冲扔掉
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	var weak := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0})
	await _tap("attack")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	_check(player._queued_skill == wave, "FORCE: setup - the skill is buffered")
	player.take_hit(ogre, Hitbox.new(ogre, weak))
	await _step(1)
	_check(player.state == Entity.State.HURT and player._queued_skill == null, "FORCE: getting hit before the cancel moment throws the buffered skill away")
	await _step(40)
	_check(casts.size() == n0 and player.state != Entity.State.ATTACK, "FORCE: ...nothing comes out after the stun")
	# 锁输入 / 重生: 缓冲清掉
	await _tap("attack")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	player.input_locked = true
	await _step(1)
	var locked_clear: bool = player._queued_skill == null
	player.input_locked = false
	await _step(70)
	await _tap("attack")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	var buffered: bool = player._queued_skill == wave
	player.reset(player.global_position)
	_check(locked_clear and buffered and player._queued_skill == null and casts.size() == n0,
		"FORCE: locked input (changing room) and respawning both throw the buffered skill away (%d casts so far)" % casts.size())
	# 接技能的时候按着方向: 转过身再放
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	player.facing = 1
	await _tap("attack")
	Input.action_press("move_left")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	casted = await _until(func() -> bool: return casts.size() > n0, 60)
	Input.action_release("move_left")
	_check(casted and player.facing == -1, "FORCE: holding a direction when the skill comes out turns the player around first, like chaining does")
	await _step(70)
	# try_cast 还是"现在放": 攻击动作里照样拒绝; 技能自己的动作里按的键不缓冲
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	player.start_attack(player.basic_combo[0])
	_check(not player.try_cast(0) and player.state == Entity.State.ATTACK and player._segments[0].skill == "",
		"FORCE: try_cast() still means \"cast now\" - it refuses in the middle of an attack; only the buffered key press force-cancels")
	await _step(70)
	player.try_cast(0)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	_check(player._segments[0].skill == "shockwave" and not player._attack_queued and player._queued_skill == null,
		"FORCE: nothing is buffered during a skill's own motion - one skill does not cancel into another")
	await _step(80)
	_check(player.state != Entity.State.ATTACK and player.anim.animation == "idle" and casts.size() == n0 + 1, "FORCE: ...so nothing else comes out when the skill ends")
	await _drop(main)

	# ---- 指令的最后一键是攻击键(换一份配置): 没学强制 / 放不出来时退回"接下一段"
	SkillDB._reset()
	SkillDB._parse({
		"basic": {"ground": [{}, {}, {}], "air": {}},
		"skills": [
			{"id": "c_slash", "name": "Slash", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "mp": 1, "cooldown": 2, "command": "↑+attack",
				"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 30}]},
			{"id": "c_force", "name": "Force", "type": "force", "icon": "res://icon.svg", "pos": [1, 0], "req_sp": 1, "skill": "c_slash", "requires": [{"id": "c_slash", "rank": 1}]},
		],
	})
	SkillDB._loaded = true
	_check(SkillDB.errors.is_empty() and SkillDB.basic_steps().size() == 3, "FORCE: setup - a config with a skill whose command ends in the attack key, and a force skill for it  [%s]" % str(SkillDB.errors))
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	book = player.skills
	book.sp_total = 10
	book.learn("c_slash", 1)
	casts = []
	var fails: Array = []
	player.skill_cast.connect(func(def: SkillDef, _rank: int, _healed: int) -> void: casts.append(def.id))
	player.skill_failed.connect(func(def: SkillDef, why: String) -> void: fails.append([def.id, why]))
	# 没学强制: 普攻里 ↑ + 攻击键 = 接下一段
	await _tap("attack")
	await _tap("move_up")
	await _tap("attack")
	chained = await _until(func() -> bool: return player._combo_step == 1, 60)
	_check(chained and casts.is_empty(), "FORCE: without the force skill learned, up + attack during a basic hit just chains into hit 2 (the key keeps its normal job)")
	await _step(80)
	# 学了强制: 同样的输入 = 取消普攻接技能
	book.learn("c_force", 1)
	await _tap("attack")
	await _tap("move_up")
	await _tap("attack")
	casted = await _until(func() -> bool: return not casts.is_empty(), 60)
	_check(casted and casts == ["c_slash"] and player._segments[0].skill == "c_slash" and player._combo_step == -1,
		"FORCE: with it learned the same input cuts the basic hit short and brings out the skill")
	await _step(60)
	# 冷却中: 退回接下一段, 不报
	await _tap("attack")
	await _tap("move_up")
	await _tap("attack")
	chained = await _until(func() -> bool: return player._combo_step == 1, 60)
	_check(chained and casts == ["c_slash"] and fails.is_empty(), "FORCE: while the skill cools down the command key falls back to the combo chain, without a message")
	await _step(80)
	# MP 不够: 也一样
	player.mp = 0.0
	book._cooldowns.clear()
	await _tap("attack")
	await _tap("move_up")
	await _tap("attack")
	chained = await _until(func() -> bool: return player._combo_step == 1, 60)
	_check(chained and casts == ["c_slash"] and fails.is_empty(), "FORCE: without the MP for it the key falls back too - the basic hit is not cut short for nothing")
	await _step(60)
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	wave = SkillDB.skill("shockwave")

	# ---- 霸体: 怪物
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	var boss := _spawn_monster(main, "ogre_boss", Vector2(450, 416))
	boss.max_hp = 3000
	boss.hp = 3000
	boss.drop_table = ""
	boss.exp = 0
	await _step(3)
	var taken := [0]
	boss.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: taken[0] += 1)
	hp0 = boss.hp
	var x0 := boss.global_position.x
	var dmg := _damage(player, boss, player.basic_combo[2])   # 第三段, 平时把目标挑飞
	boss.take_hit(player, Hitbox.new(player, player.basic_combo[2]))
	_check(boss.has_super_armor() and boss.hp == hp0 - dmg and taken[0] == 1 and boss.state != Entity.State.HURT and boss.anim.animation != "hurt"
		and not boss.is_airborne() and boss.knockback == Vector2.ZERO and boss.hitstop == 0.0,
		"ARMOR: a super-armored monster (the boss) takes the launching hit's damage and reports it, but is not stunned, knocked back or launched")
	_check(boss._flash == 1.0 and boss._flash_mat.get_shader_parameter("flash_color") == Entity.ARMOR_COLOR and float(boss._flash_mat.get_shader_parameter("glow")) > 0.1,
		"ARMOR: it flashes yellow instead of white, and wears a yellow glow while armored")
	await _step(30)
	_check(is_equal_approx(boss.global_position.x, x0) and boss.state != Entity.State.HURT and taken[0] == 1, "ARMOR: ...and it does not budge afterwards")
	# 出招时才霸体的怪: 挥到一半挨打, 这一招照常打出来; 出完招就恢复成能被打断
	var swing := _spawn_monster(main, "ogre", Vector2(1000, 560))
	swing.max_hp = 3000
	swing.hp = 3000
	await _step(2)
	_check(not swing.has_super_armor() and swing.start_attack(swing.attack) and swing.has_super_armor(),
		"ARMOR: a monster whose attack carries armor is armored only while that attack is running")
	var hp1 := swing.hp
	var dmg1 := _damage(player, swing, player.basic_combo[0])
	swing.take_hit(player, Hitbox.new(player, player.basic_combo[0]))
	_check(swing.hp == hp1 - dmg1 and swing.state == Entity.State.ATTACK and swing.attack_def != null and swing.hitstop == 0.0 and swing.knockback == Vector2.ZERO,
		"ARMOR: a hit in the middle of its armored swing costs HP and nothing else")
	var opened := await _until(func() -> bool: return not _strikes_of(swing).is_empty(), 40)
	_check(opened and swing.state == Entity.State.ATTACK and float(swing._flash_mat.get_shader_parameter("glow")) > 0.1,
		"ARMOR: ...the swing goes on, its hitbox opens on time, and the glow shows while it lasts")
	await _step(50)   # 0.7 秒的动作播完
	_check(not swing.has_super_armor() and swing.state != Entity.State.ATTACK and float(swing._flash_mat.get_shader_parameter("glow")) == 0.0, "ARMOR: when the swing is over the armor and the glow go with it")
	swing.take_hit(player, Hitbox.new(player, player.basic_combo[0]))
	_check(swing.state == Entity.State.HURT and swing.knockback != Vector2.ZERO and swing.hitstop > 0.0 and swing._flash_mat.get_shader_parameter("flash_color") == Color.WHITE,
		"ARMOR: outside its attack the same hit stuns it again, with a white flash")
	await _step(30)
	# 霸体挡不住致命的一下
	boss.hp = 1
	boss.take_hit(player, Hitbox.new(player, _lethal_def()))
	_check(boss.is_dead(), "ARMOR: super armor does not save it from a killing blow")
	await _step(80)   # 等尸体淡掉

	# ---- 霸体: 人物(带霸体的技能 / 增益)
	book = player.skills
	player.level = 30
	book.add_sp(600)
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "shockwave", "shockwave", "shockwave", "war_cry"]:
		book.learn(id, player.level)
	book.set_slot(0, "shockwave")
	book.set_slot(1, "war_cry")
	var slime := _spawn_monster(main, "slime", Vector2(440, 416))
	slime.max_hp = 500
	slime.hp = 500
	slime.facing = -1
	var sturdy := AttackDef.make({"damage": 1, "hitstop": 0.05, "stun": 0.3, "knockback": 200, "launch": 300})
	var sdmg := _damage(slime, player, sturdy)
	player.mp = float(player.max_mp)
	var php := player.hp
	_check(not player.has_super_armor() and player.try_cast(0) and player.has_super_armor(), "ARMOR: casting a skill with armor arms the player for the cast")
	player.take_hit(slime, Hitbox.new(slime, sturdy))
	_check(player.state == Entity.State.ATTACK and player._segments[0].skill == "shockwave" and player.hp == php - sdmg and player.knockback == Vector2.ZERO
		and not player.is_airborne() and player.hitstop == 0.0 and player._flash_mat.get_shader_parameter("flash_color") == Entity.ARMOR_COLOR,
		"ARMOR: ...a hit during the cast costs HP and nothing else - no stun, no knockback, no launch, the skill is not cancelled")
	var shp := slime.hp
	await _step(40)
	_check(slime.hp == shp - _damage(player, slime, SkillDB.attack(wave, 3, player.skill_damage_scale())) and player.state != Entity.State.ATTACK and not player.has_super_armor(),
		"ARMOR: ...the skill still lands, and the armor is over with the cast")
	player.take_hit(slime, Hitbox.new(slime, sturdy))
	_check(player.state == Entity.State.HURT and player.knockback != Vector2.ZERO and player.is_airborne(), "ARMOR: outside the cast the same hit stuns and launches the player as before")
	# 被挑飞的落地之后要倒地、起身才恢复(见 _test_knockdown): 等他站起来
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 150)
	player.global_position = _at(main, Vector2(400, 416))
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	php = player.hp
	_check(player.try_cast(1) and player.buffs()["war_cry"]["armor"] == true and player.has_super_armor(), "ARMOR: a buff with armor arms the player as soon as it is cast")
	await _step(30)   # 施放动作播完
	_check(player.state != Entity.State.ATTACK and player.has_super_armor() and float(player._flash_mat.get_shader_parameter("glow")) > 0.1,
		"ARMOR: ...and keeps him armored, glowing, for as long as the buff runs")
	player.take_hit(slime, Hitbox.new(slime, sturdy))
	_check(player.state != Entity.State.HURT and player.hp == php - sdmg and player.knockback == Vector2.ZERO, "ARMOR: under the buff a hit costs HP and nothing else")
	# 霸体里挨打, 普攻连击不归零
	await _step(5)
	await _tap("attack")                                  # 第一段
	player.take_hit(slime, Hitbox.new(slime, sturdy))
	await _step(1)
	_check(player.state == Entity.State.ATTACK and player._combo_step == 0 and player.anim.animation == "attack",
		"ARMOR: a hit taken through super armor does not interrupt the basic combo or reset it")
	await _step(40)
	# 增益到时间: 霸体跟着没了
	player._buffs["war_cry"]["left"] = 0.05
	await _step(6)
	_check(player.buffs().is_empty() and not player.has_super_armor(), "ARMOR: when the buff runs out the armor goes with it")
	player.take_hit(slime, Hitbox.new(slime, sturdy))
	_check(player.state == Entity.State.HURT and player.knockback != Vector2.ZERO, "ARMOR: ...and the same hit stuns again")
	await _step(60)
	await _drop(main)

	# ---- 界面: 技能树里的强制技能、提示框里的强制和霸体
	main = await _spawn()
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	player = _player(main)
	player.level = 30
	book = player.skills
	book.add_sp(600)
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "shockwave", "shockwave", "shockwave", "war_cry"]:
		book.learn(id, player.level)
	await _press("toggle_skills")
	await _step(4)
	var fs: SkillSlot = skills_ui.tree_slot("force_shockwave")
	var center := func(view: Control) -> Vector2:
		return view.get_global_rect().get_center()
	_check(fs.look == SkillSlot.Look.READY and fs.can_plus, "FORCE UI: with its skill at the required rank the force skill lights up, ready to learn")
	await _mouse_move(center.call(skills_ui.tree_slot("shockwave")))
	var rows := _tooltip_rows(skills_ui)
	_check(rows.get("Force Cancel") == "Not learned" and rows.get("Super Armor") == "while casting" and skills_ui._tt_kind.text == "Swordsman · Active Attack · Lv.3/10",
		"FORCE UI: the forced skill's tooltip says whether its force skill is learned, and that it is armored while casting")
	await _mouse_click(fs.get_global_rect().position + SkillSlot.PLUS.get_center())
	await _mouse_move(center.call(skills_ui.tree_slot("shockwave")))
	rows = _tooltip_rows(skills_ui)
	_check(book.rank("force_shockwave") == 1 and book.is_forced("shockwave") and fs.look == SkillSlot.Look.LEARNED and not fs.can_plus
		and rows.get("Force Cancel") == "Learned" and skills_ui._tree._links.has({"from": "shockwave", "to": "force_shockwave", "met": true}),
		"FORCE UI: clicking + learns it (one rank, then MAX); the slot, the tooltip and the link to its skill follow")
	await _mouse_move(center.call(fs))
	rows = _tooltip_rows(skills_ui)
	_check(skills_ui._tt_name.text == "Force - Shockwave" and skills_ui._tt_kind.text == "Swordsman · Force Cancel · Lv.MAX" and rows.get("Cancels into") == "Shockwave"
		and skills_ui._tt_hint.text == "Force: works as soon as you learn it", "FORCE UI: the force skill's own tooltip names the skill it cancels into")
	await _mouse_drag(center.call(fs), center.call(skills_ui.bar_slot(5)))
	_check(book.slot_skill(5) == "", "FORCE UI: a force skill cannot be dragged onto the skill bar")
	await _mouse_move(center.call(skills_ui.tree_slot("war_cry")))
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Super Armor") == "while it lasts", "ARMOR UI: an armored buff's tooltip says the armor lasts as long as the buff")
	I18n.set_locale("zh_CN")
	await _step(2)
	await _mouse_move(center.call(fs))
	rows = _tooltip_rows(skills_ui)
	var kind_zh: String = skills_ui._tt_kind.text
	await _mouse_move(center.call(skills_ui.tree_slot("shockwave")))
	var rows_zh := _tooltip_rows(skills_ui)
	_check(kind_zh == "剑士 · 强制 · Lv.MAX" and rows.get("强制接出") == "震地波" and rows_zh.get("强制") == "已学" and rows_zh.get("霸体") == "施放期间",
		"FORCE / ARMOR UI: the tooltips follow the language")
	I18n.set_locale("en")
	await _step(2)
	await _drop(main)

# ---------------------------------------------------------------- 倒地 / 起身
## 被挑飞的落地之后倒地、被击倒的当场倒下(攻击段的 down; 击飞又没写 down 的按默认时间); 倒地时照样能被打, 挑飞的重新挑起;
## 躺够了起来, 起身期间无敌; 倒地 / 起身里动不了手; 配置的 down 会校验; HUD 和技能提示框写出来
func _test_knockdown() -> void:
	# ---- 配置(真正的表)
	SkillDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	var steps := SkillDB.basic_steps()
	var rising := SkillDB.skill("rising_slash")
	var exec := SkillDB.skill("execution")
	_check(is_equal_approx(AttackDef.DEFAULT_DOWN, 0.8) and steps[0].down == 0.0 and steps[0].down_time() == 0.0 and steps[1].down_time() == 0.0
		and is_equal_approx(steps[2].down, 0.8) and is_equal_approx(steps[2].down_time(), 0.8)
		and SkillDB.basic_air().down == 0.0 and is_equal_approx(SkillDB.basic_air().down_time(), AttackDef.DEFAULT_DOWN),
		"DOWN CONFIG: a hit's down time is configured per hit; a launching hit without one knocks down for the default time, a plain hit never knocks down")
	_check(SkillDB.attack(rising, 1).down == 0.0 and is_equal_approx(SkillDB.attack(rising, 1).down_time(), AttackDef.DEFAULT_DOWN)
		and SkillDB.attack(exec, 1).launch == 0.0 and is_equal_approx(SkillDB.attack(exec, 1).down, 1.2) and is_equal_approx(SkillDB.attack(exec, 1).down_time(), 1.2),
		"DOWN CONFIG: a skill's hit reaches the attack it builds: Rising Slash launches (default down time), Execution fells without launching")
	_check(is_equal_approx(MonsterDB.monster("ogre_boss").attack.down, 1.0) and MonsterDB.monster("ogre").attack.down == 0.0
		and is_equal_approx(MonsterDB.monster("ogre").attack.down_time(), AttackDef.DEFAULT_DOWN) and MonsterDB.monster("slime").attack.down_time() == 0.0,
		"DOWN CONFIG: a monster's attack carries a down time the same way")
	_check(SkillDB.knockdown_text(rising) == "Launches" and SkillDB.knockdown_text(exec) == "Knocks down"
		and SkillDB.knockdown_text(SkillDB.skill("triple_slash")) == "" and SkillDB.knockdown_text(SkillDB.skill("shockwave")) == "",
		"DOWN CONFIG: the tooltip's knockdown line says whether a skill launches or fells; one that does neither gets no line")

	# ---- 写坏的 down 会被报出来, 写对的留着(直接喂一份坏数据, 不动真正的配置文件)
	var hit := func(extra: Dictionary) -> Dictionary:
		var h := {"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}
		for k in extra:
			h[k] = extra[k]
		return h
	var atk := func(id: String, pos: Array, hits: Array, extra := {}) -> Dictionary:
		var raw := {"id": id, "name": id.capitalize(), "type": "attack", "icon": "res://icon.svg", "pos": pos, "hits": hits}
		for k in extra:
			raw[k] = extra[k]
		return raw
	SkillDB._reset()
	SkillDB._parse({
		"basic": {"ground": [{"down": "long"}, {"down": 0.5, "launch": 100}], "air": {"down": -1}},
		"skills": [
			atk.call("d_bad", [0, 0], [hit.call({"down": "x"})]),
			atk.call("d_neg", [1, 0], [hit.call({"down": [0.5, -1]})], {"max_rank": 3}),
			atk.call("d_ok", [2, 0], [hit.call({"down": [0.5, 0.25]})]),
			atk.call("d_zero", [3, 0], [hit.call({"down": -2})], {"max_rank": 2}),
			atk.call("d_none", [4, 0], ["junk", 5]),
			atk.call("d_empty", [0, 1], []),
		],
	})
	SkillDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := SkillDB.errors
	var ground := SkillDB.basic_steps()
	_check(bad.size() == 9 and _reports(bad, "basic.ground[0] 的 down 要是一个 >= 0 的数") and _reports(bad, "basic.air 的 down 要是一个 >= 0 的数")
		and _reports(bad, "技能 'd_bad' 的 hits[0] 的 down 要是一个数") and _reports(bad, "技能 'd_neg' 的 hits[0] 的 down 在 3 级的值 要是一个 >= 0 的数")
		and _reports(bad, "技能 'd_zero' 的 hits[0] 的 down 在 1 级的值 要是一个 >= 0 的数") and _reports(bad, "技能 'd_none' 的 hits[0] 不是一个对象")
		and _reports(bad, "技能 'd_none' 的 hits[1] 不是一个对象") and _reports(bad, "技能 'd_empty': 攻击技能至少要有一段判定 hits, 先按一段什么都没写的算"),
		"DOWN VALIDATION: a down time that is not a non-negative number is reported wherever it is written (basic steps, the air attack, skill hits, a value that is negative at rank 1 or goes negative at a higher rank), and so are hits that are not objects, a skill with no hit at all  [%d] %s" % [bad.size(), str(bad)])
	_check(ground.size() == 2 and ground[0].down == 0.0 and is_equal_approx(ground[1].down, 0.5) and is_equal_approx(ground[1].down_time(), 0.5)
		and SkillDB.basic_air().down == 0.0 and SkillDB.skill("d_bad").hits[0]["down"].at(1) == 0.0 and is_equal_approx(SkillDB.attack(SkillDB.skill("d_ok"), 3).down, 1.0),
		"DOWN VALIDATION: a broken down time falls back to 0, well-formed ones are kept (rank by rank too)")
	_check(is_equal_approx(SkillDB.skill("d_neg").hits[0]["down"].at(1), 0.5) and is_equal_approx(SkillDB.skill("d_neg").hits[0]["down"].at(2), 0.25)
		and SkillDB.skill("d_neg").hits[0]["down"].at(3) == 0.0 and SkillDB.skill("d_zero").hits[0]["down"].at(1) == 0.0 and SkillDB.skill("d_zero").hits[0]["down"].at(2) == 0.0,
		"DOWN VALIDATION: a value that goes negative at a higher rank is capped at 0 for the top rank (the ranks between follow the line), one that is negative at rank 1 is 0 at every rank")
	var none_def := SkillDB.skill("d_none")
	var empty_def := SkillDB.skill("d_empty")
	var none_attack: AttackDef = SkillDB.attack(none_def, 1) if none_def != null else null
	var empty_attack: AttackDef = SkillDB.attack(empty_def, 1) if empty_def != null else null
	_check(none_attack != null and empty_attack != null and none_def.hits.is_empty() and empty_def.hits.is_empty()
		and none_attack.kind == AttackDef.Kind.MELEE and none_attack.damage == 0 and none_attack.knockback == 0.0 and none_attack.anim == none_def.anim and none_attack.duration == none_def.duration
		and empty_attack.kind == AttackDef.Kind.MELEE and empty_attack.damage == 0 and empty_attack.segments.is_empty(),
		"DOWN VALIDATION: a skill whose hits are all broken, or that has none, still gets attack data - the action plays as configured, it just cannot hit anything (no damage, no knock-back)")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty(), "DOWN VALIDATION: the real config loads again after the broken one")
	exec = SkillDB.skill("execution")   # 重读之后是新的对象
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "m_down", "name": "Down", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "attack": {"box": [10, 0, 92, 150], "down": 0.75}},
		{"id": "m_bad", "name": "Bad", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "attack": {"box": [10, 0, 92, 150], "down": -0.5}},
	]})
	MonsterDB._loaded = true
	var mbad := MonsterDB.errors
	_check(mbad.size() == 1 and _reports(mbad, "怪物 'm_bad' 的 attack 的 down 要是一个 >= 0 的数") and is_equal_approx(MonsterDB.monster("m_down").attack.down, 0.75)
		and MonsterDB.monster("m_bad").attack.down == 0.0, "DOWN VALIDATION: so for a monster's attack  [%d] %s" % [mbad.size(), str(mbad)])
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "DOWN VALIDATION: the real monster table loads again after the broken one")
	# 怪物的场景要带着受击 / 死亡 / 倒地 / 起身的动画: 少了会报出来。现拼一个少了 get_up 的场景, 存到 user:// 下
	var frames := SpriteFrames.new()
	for animation in ["idle", "move", "attack", "hurt", "dead", "down"]:
		frames.add_animation(animation)
		frames.add_frame(animation, PlaceholderTexture2D.new())
	var root := Node2D.new()
	root.set_script(load("res://scripts/monster.gd"))
	var visual := Node2D.new()
	visual.name = "Visual"
	root.add_child(visual)
	visual.owner = root
	var sprite := AnimatedSprite2D.new()
	sprite.name = "Anim"
	sprite.sprite_frames = frames
	visual.add_child(sprite)
	sprite.owner = root
	var packed := PackedScene.new()
	packed.pack(root)
	root.free()
	var path := "user://tests_no_get_up.tscn"
	ResourceSaver.save(packed, path)
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [{"id": "m_scene", "name": "Scene", "scene": path, "hp": 10, "cost": 10}]})
	MonsterDB._loaded = true
	var mscene := MonsterDB.errors
	DirAccess.remove_absolute(path)
	_check(mscene.size() == 1 and _reports(mscene, "怪物 'm_scene': 场景 %s 里没有 'get_up' 这个动画" % path),
		"DOWN VALIDATION: a monster scene without the get-up animation is reported (hurt / dead / down are checked the same way)  [%d] %s" % [mscene.size(), str(mscene)])
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and MonsterDB.ids().has("ogre_boss"), "DOWN VALIDATION: the real monster table loads again after the broken scene")

	# ---- 击飞 -> 落地倒地 -> 起身(无敌) -> 站立
	var main := await _spawn_main()
	_pacify(main)
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var slime := _spawn_monster(main, "slime", Vector2(450, 416))
	slime.max_hp = 500
	slime.hp = 500
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	var taken := [0]
	slime.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: taken[0] += 1)
	var hp0 := slime.hp
	var dmg := _damage(player, slime, player.basic_combo[2])
	player.start_attack(player.basic_combo[2])            # 第三段(挑飞, 倒地 0.8 秒): 0.1 秒后判定生效
	var flew := await _until(func() -> bool: return slime.is_airborne(), 30)
	_check(flew and taken[0] == 1 and slime.hp == hp0 - dmg and slime.state == Entity.State.HURT and slime.anim.animation == "hurt"
		and is_equal_approx(slime._pending_down, 0.8) and not slime.is_invincible(),
		"DOWN: a launching hit sends the target flying (hurt in the air), remembering how long it will stay down")
	var lay := await _until(func() -> bool: return slime.state == Entity.State.DOWN, 90)
	_check(lay and not slime.is_airborne() and slime.anim.animation == "down" and is_equal_approx(slime.anim.progress(), 1.0)
		and slime.is_disabled() and not slime.is_invincible() and slime.hurt_timer <= 0.8 and slime.hurt_timer > 0.6 and slime.knockback == Vector2.ZERO,
		"DOWN: when it lands it lies down (straight on the lying frame) for its down time, instead of getting right back up")
	_check(slime.bounds.size.y > 25.0 and is_equal_approx(slime.bounds.position.y, slime.global_position.y - slime._down_height),
		"DOWN: the box of a downed target stays as tall as it was before it fell (a lying body is too low to be hit otherwise)  [box %.0f px, lying sprite 17 px]" % slime.bounds.size.y)
	var rise := await _until(func() -> bool: return slime.state == Entity.State.GET_UP, 90)
	var rise_time := slime.hurt_timer
	await _step(5)
	_check(rise and is_equal_approx(rise_time, 0.4) and slime.is_invincible() and slime.is_disabled() and slime.anim.animation == "get_up"
		and float(slime._flash_mat.get_shader_parameter("alpha")) < 1.0,
		"DOWN: after its down time it gets up - invincible for exactly the get-up animation (4 frames at 10 fps = 0.4 s), blinking")
	var stood := await _until(func() -> bool: return slime.state == Entity.State.IDLE, 60)
	await _step(1)
	_check(stood and not slime.is_invincible() and not slime.is_disabled() and slime.anim.animation == "idle"
		and float(slime._flash_mat.get_shader_parameter("alpha")) == 1.0 and slime._pending_down == 0.0 and taken[0] == 1,
		"DOWN: once it is up the target stands normally again - no invincibility, no blink")
	# 不挑飞也不击倒的一下: 老样子, 硬直完就恢复, 中途不会倒地
	slime.take_hit(player, Hitbox.new(player, player.basic_combo[0]))
	var lay_again := [false]
	var up2 := await _until(func() -> bool:
		lay_again[0] = lay_again[0] or slime.state == Entity.State.DOWN
		return slime.state == Entity.State.IDLE, 40)
	_check(slime.state != Entity.State.DOWN and up2 and not lay_again[0], "DOWN: a hit that neither launches nor fells never puts the target down - it just recovers from the stun")

	# ---- 不挑飞、直接击倒(处刑): 当场躺下
	var fell := SkillDB.attack(exec, 1)
	slime.global_position = _at(main, Vector2(450, 416))
	slime.knockback = Vector2.ZERO
	await _step(2)
	hp0 = slime.hp
	slime.take_hit(player, Hitbox.new(player, fell))
	_check(slime.hp == hp0 - _damage(player, slime, fell) and slime.state == Entity.State.DOWN and not slime.is_airborne()
		and slime.anim.animation == "down" and slime.anim.progress() == 0.0 and is_equal_approx(slime.hurt_timer, 1.2)
		and slime.knockback.length() > 0.0 and slime.hitstop > 0.0,
		"DOWN: a hit that fells without launching knocks the target down on the spot - the fall animation, its own down time, sliding with the knockback")
	# 倒地的目标照样能被打: 不挑飞的一下只掉血、在地上滑, 还躺着; 倒计时照走
	var n0: int = taken[0]
	await _step(8)   # 顿帧过去
	slime.global_position = _at(main, Vector2(450, 416))
	var left := slime.hurt_timer
	hp0 = slime.hp
	slime.take_hit(player, Hitbox.new(player, player.basic_combo[0]))
	_check(slime.state == Entity.State.DOWN and slime.hp == hp0 - _damage(player, slime, player.basic_combo[0]) and taken[0] == n0 + 1
		and slime.anim.animation == "down" and slime.knockback.length() > 0.0 and slime._flash_mat.get_shader_parameter("flash_color") == Color.WHITE,
		"DOWN: a plain hit on a downed target still deals damage, flashes white, reports the hit and slides it along the ground - but it stays down")
	await _step(8)   # 顿帧(4 帧)过去, 再走 4 帧
	_check(slime.state == Entity.State.DOWN and slime.hurt_timer <= left and slime.hurt_timer > left - 0.15,
		"DOWN: ...and the down timer keeps counting where it was (being hit does not restart it)  [%.2f -> %.2f]" % [left, slime.hurt_timer])
	# 躺定了(down 2 帧 @10fps, 播完了)再挨一下: 顿帧把画面按住, 松开的时候还躺在末帧上——精灵图的 play() 对播完的动作是从头再播,
	# resume() 不拦的话每挨一下就重新摔倒一遍
	var sheet: SpriteAnim = slime.anim as SpriteAnim
	await _step(8)
	var lay_frame := sheet.sprite.frame
	var lay_played_out := not sheet.sprite.is_playing()
	slime.take_hit(player, Hitbox.new(player, player.basic_combo[0]))
	var held := slime.hitstop > 0.0
	await _step(8)
	_check(lay_played_out and held and sheet.sprite.animation == "down" and not sheet.sprite.is_playing() and sheet.sprite.frame == lay_frame,
		"DOWN: a hit on a target whose fall animation has played out holds the frame for the hitstop and then leaves it lying there - the fall is not played over")
	var long_down := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0, "down": 2.5})
	var short_down := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0, "down": 0.3})
	slime.take_hit(player, Hitbox.new(player, long_down))
	var extended := is_equal_approx(slime.hurt_timer, 2.5) and slime.state == Entity.State.DOWN
	slime.take_hit(player, Hitbox.new(player, short_down))
	_check(extended and is_equal_approx(slime.hurt_timer, 2.5), "DOWN: a hit that fells for longer than the time left keeps the target down that long; one that fells for less does not shorten it")
	# 挑飞的一下: 倒地的目标重新被挑起, 落地再倒地
	slime.global_position = _at(main, Vector2(450, 416))
	slime.knockback = Vector2.ZERO
	await _step(2)
	slime.take_hit(player, Hitbox.new(player, player.basic_combo[2]))
	var picked_up := slime.state == Entity.State.HURT and slime.is_airborne() and slime.vz > 0.0 and is_equal_approx(slime._pending_down, 0.8)
	lay = await _until(func() -> bool: return slime.state == Entity.State.DOWN, 90)
	_check(picked_up and lay and slime.hurt_timer <= 0.8 and slime.hurt_timer > 0.6, "DOWN: a launching hit picks a downed target up again - it flies, lands and lies down for the full down time")
	# 倒地的史莱姆只有十几像素高, 普攻第一段的判定框从离地 14 像素开始: 包围盒不缩, 真打出去照样打得中
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	hp0 = slime.hp
	var dealt0 := battle.hits_dealt
	player.start_attack(player.basic_combo[0])
	var lying_hit := await _until(func() -> bool: return slime.hp < hp0, 30)
	_check(lying_hit and battle.hits_dealt == dealt0 + 1 and slime.state == Entity.State.DOWN, "DOWN: the player's real attack lands on a downed slime - its box is still tall enough to reach")
	# 起身期间无敌: 判定框正好压在它身上也打不着(血不掉、不算命中、不发 hit_taken), 致命的一下也穿过去
	n0 = taken[0]
	hp0 = slime.hp
	dealt0 = battle.hits_dealt
	var soon := await _until(func() -> bool: return slime.state == Entity.State.DOWN and slime.hurt_timer <= 0.1, 90)   # 还有 6 帧起身
	player.global_position = _at(main, Vector2(400, 416))
	await _step(1)
	player.start_attack(player.basic_combo[0])
	var opening := await _until(func() -> bool: return slime.state == Entity.State.GET_UP, 20)
	var open := await _until(func() -> bool: return not _strikes_of(player).is_empty(), 20)
	var ghost := slime.take_hit(player, Hitbox.new(player, _lethal_def()))
	var safe := ghost == 0 and slime.hp == hp0 and not slime.is_dead() and slime.is_invincible()
	var over := await _until(func() -> bool: return slime.state == Entity.State.IDLE, 60)
	_check(soon and opening and open and safe and over and slime.hp == hp0 and battle.hits_dealt == dealt0 and taken[0] == n0,
		"DOWN: while it gets up nothing hits it - an attack passing right through it deals no damage, is not counted and reports no hit, not even a killing blow")
	hp0 = slime.hp
	player.global_position = _at(main, Vector2(slime.global_position.x - 50.0, 416))
	await _step(40)   # 等上一段普攻播完
	player.start_attack(player.basic_combo[0])
	var hit_again := await _until(func() -> bool: return slime.hp < hp0, 30)
	_check(hit_again, "DOWN: once it is back on its feet it can be hit again")
	up2 = await _until(func() -> bool: return slime.state == Entity.State.IDLE, 60)
	# 浮空: 半空中又挨了一下不挑飞的, 落地照样倒地
	_check(up2, "DOWN: setup - the slime is back on its feet")
	slime.global_position = _at(main, Vector2(450, 416))
	slime.knockback = Vector2.ZERO
	await _step(2)
	slime.take_hit(player, Hitbox.new(player, player.basic_combo[2]))
	await _step(8)
	var midair := slime.is_airborne() and slime.state == Entity.State.HURT
	slime.take_hit(player, Hitbox.new(player, player.basic_combo[0]))
	var kept := midair and slime.is_airborne() and slime.state == Entity.State.HURT and is_equal_approx(slime._pending_down, 0.8)
	lay = await _until(func() -> bool: return slime.state == Entity.State.DOWN, 90)
	_check(kept and lay, "DOWN: a plain hit on a target that is already flying does not cancel the knockdown - it still lands and lies down")
	# 霸体不会被击倒, 击倒的一下也不行
	var boss := _spawn_monster(main, "ogre_boss", Vector2(1000, 560))
	boss.take_hit(player, Hitbox.new(player, player.basic_combo[2]))
	boss.take_hit(player, Hitbox.new(player, fell))
	var boss_hp := boss.hp
	boss.take_hit(player, Hitbox.new(player, player.basic_combo[2]))
	boss.take_hit(player, Hitbox.new(player, fell))
	_check(boss.hp < boss_hp and boss.state != Entity.State.DOWN and not boss.is_airborne() and boss._pending_down == 0.0 and boss.hitstop == 0.0,
		"DOWN: super armor cannot be knocked down, not by a felling hit either")
	await _step(80)   # 等 Boss 的顿帧过去

	# ---- 人物: 跳在半空挨了一下击倒的, 落地之后才倒
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	await _step(2)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(3)
	var sweep := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.3, "knockback": 100, "down": 0.5})
	player.take_hit(slime, Hitbox.new(slime, sweep))
	var swept := player.state == Entity.State.HURT and player.is_airborne() and is_equal_approx(player._pending_down, 0.5)
	var p_lay := await _until(func() -> bool: return player.state == Entity.State.DOWN, 120)
	_check(swept and p_lay and is_equal_approx(player.hurt_timer, 0.5) and player.anim.animation == "down", "PLAYER DOWN: felled while still in the air (from a jump), the player goes down after landing")
	var p_up := await _until(func() -> bool: return player.state == Entity.State.IDLE, 90)
	# ---- 人物被食人魔打倒: 倒地 / 起身里动不了手, 按键不留到起来之后; 起身无敌; HUD 写着
	_check(p_up, "PLAYER DOWN: setup - the player is up again")
	var book := player.skills
	book.learn("rising_slash", 30)
	book.set_slot(0, "rising_slash")
	var ogre := _spawn_monster(main, "ogre", Vector2(1000, 560))
	ogre.max_hp = 3000
	ogre.hp = 3000
	await _step(2)
	player.global_position = _at(main, Vector2(640, 416))
	player.facing = 1
	ogre.global_position = _at(main, Vector2(720, 416))
	ogre.facing = -1
	await _step(2)
	var php := player.hp
	var pdmg := _damage(ogre, player, ogre.attack)
	ogre.start_attack(ogre.attack)                     # 食人魔的棒子: 挑飞, 没写 down -> 默认 0.8 秒
	var hit_player := await _until(func() -> bool: return player.is_airborne(), 40)
	p_lay = await _until(func() -> bool: return player.state == Entity.State.DOWN, 90)
	_check(hit_player and player.hp == php - pdmg and p_lay and player.anim.animation == "down" and player.is_disabled()
		and player.hurt_timer <= 0.8 and player.hurt_timer > 0.6, "PLAYER DOWN: the ogre's launching smash sends the player flying and then lying for the default down time")
	var px := player.global_position
	await _tap("attack")
	await _tap("jump")
	await _press("skill_1")
	Input.action_press("move_right")
	await _step(5)
	Input.action_release("move_right")
	_check(player.state == Entity.State.DOWN and player._combo_step == -1 and not player._attack_queued and player._queued_skill == null
		and not player.is_airborne() and player.global_position.distance_to(px) < 0.01,
		"PLAYER DOWN: while down the player cannot attack, jump, cast or move - and the presses are not saved for later")
	_check(not player.try_cast(0) and not player.start_attack(player.basic_combo[0]) and player.state == Entity.State.DOWN,
		"PLAYER DOWN: try_cast() / start_attack() refuse while down as well")
	_check(_hud_label(main, "height") == "Height above ground   0 px (downed)", "PLAYER DOWN: the status panel says the player is down  [%s]" % _hud_label(main, "height"))
	var p_rise := await _until(func() -> bool: return player.state == Entity.State.GET_UP, 90)
	await _step(3)
	ghost = player.take_hit(ogre, Hitbox.new(ogre, _lethal_def()))
	_check(p_rise and player.is_invincible() and ghost == 0 and not player.is_dead() and float(player._flash_mat.get_shader_parameter("alpha")) < 1.0
		and _hud_label(main, "height") == "Height above ground   0 px (getting up · invincible)",
		"PLAYER DOWN: getting up is invincible - the player blinks, the panel says so, a killing blow does nothing")
	p_up = await _until(func() -> bool: return player.state == Entity.State.IDLE, 60)
	await _step(1)
	_check(p_up and player.anim.animation == "idle" and not player._attack_queued and float(player._flash_mat.get_shader_parameter("alpha")) == 1.0
		and _hud_label(main, "height").ends_with("(grounded)"), "PLAYER DOWN: back on the feet the player stands normally, and nothing pressed while down comes out by itself")
	await _tap("attack")
	_check(player.state == Entity.State.ATTACK and player.anim.animation == "attack", "PLAYER DOWN: ...and the next press attacks as usual")
	await _step(30)
	# 普攻打到一半被打倒: 连击归零; 起来之后再按从第一段打起(人物被棒子打退到了左边, 先摆回食人魔面前)
	player.global_position = _at(main, Vector2(600, 416))
	player.facing = 1
	ogre.global_position = _at(main, Vector2(720, 416))
	ogre.facing = -1
	await _step(2)
	await _tap("attack")
	ogre.start_attack(ogre.attack)
	var combo_broken := await _until(func() -> bool: return player.state == Entity.State.HURT, 40)
	await _step(1)
	_check(combo_broken and player._combo_step == -1 and player._segments.is_empty(), "PLAYER DOWN: being knocked down mid-combo resets the chain")
	p_up = await _until(func() -> bool: return player.state == Entity.State.IDLE, 150)
	await _step(1)
	await _tap("attack")
	_check(p_up and player._combo_step == 0 and player.anim.animation == "attack", "PLAYER DOWN: after getting up the next press starts the combo over from hit 1")
	await _step(30)
	# 倒地里被打死照样死; 重生把倒地的记录清掉
	var low := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.3, "knockback": 0.0, "down": 5.0})
	player.take_hit(ogre, Hitbox.new(ogre, low))
	var down_long := player.state == Entity.State.DOWN and player._down_height > 0.0
	player.hp = 1
	player.take_hit(ogre, Hitbox.new(ogre, low))
	var died_down := player.is_dead() and player.anim.animation == "dead" and player._pending_down == 0.0
	player.reset(player.global_position)
	await _step(1)
	_check(down_long and died_down and not player.is_dead() and player.state == Entity.State.IDLE and player._down_height == 0.0 and not player.is_invincible()
		and float(player._flash_mat.get_shader_parameter("alpha")) == 1.0 and player.bounds.size.y > 80.0,
		"PLAYER DOWN: a hit that runs the HP out while down still kills; resetting while downed clears the knockdown - standing, opaque, the normal box")
	# 换了语言, 面板跟着换
	I18n.set_locale("zh_CN")
	player.take_hit(ogre, Hitbox.new(ogre, sweep))
	await _step(2)
	var zh_down := _hud_label(main, "height")
	var zh_rise := await _until(func() -> bool: return player.state == Entity.State.GET_UP, 90)
	await _step(2)
	var zh_up := _hud_label(main, "height")
	I18n.set_locale("en")
	_check(zh_down == "离地高度   0 px (倒地)" and zh_rise and zh_up == "离地高度   0 px (起身中 · 无敌)", "PLAYER DOWN: the panel follows the language  [%s / %s]" % [zh_down, zh_up])
	# 怪被打倒: 躺着的时候不动, 起来之后接着追
	var chasing := _spawn_monster(main, "ogre", Vector2(470, 416))
	chasing.max_hp = 3000
	chasing.hp = 3000
	chasing.take_hit(player, Hitbox.new(player, player.basic_combo[2]))
	var m_lay := await _until(func() -> bool: return chasing.state == Entity.State.DOWN, 90)
	chasing.ai_enabled = true
	var cx := chasing.global_position
	await _step(6)
	var still := chasing.state == Entity.State.DOWN and chasing.velocity == Vector2.ZERO and chasing.global_position.distance_to(cx) < 0.01
	var resumes := await _until(func() -> bool: return chasing.state == Entity.State.MOVE or chasing.state == Entity.State.ATTACK, 150)
	_check(m_lay and still and resumes, "MONSTER DOWN: a downed monster does not act; once it is up it goes back to chasing")
	await _drop(main)

	# ---- 界面: 技能提示框里的"击倒"
	main = await _spawn()
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	var center := func(view: Control) -> Vector2:
		return view.get_global_rect().get_center()
	await _mouse_move(center.call(skills_ui.tree_slot("rising_slash")))
	var rows := _tooltip_rows(skills_ui)
	var launch_row: String = rows.get("Knockdown", "<no row>")
	await _mouse_move(center.call(skills_ui.tree_slot("execution")))
	rows = _tooltip_rows(skills_ui)
	var fell_row: String = rows.get("Knockdown", "<no row>")
	await _mouse_move(center.call(skills_ui.tree_slot("triple_slash")))
	rows = _tooltip_rows(skills_ui)
	_check(launch_row == "Launches" and fell_row == "Knocks down" and not rows.has("Knockdown"),
		"DOWN UI: a launching skill's tooltip says so, a felling skill's too; one that does neither gets no knockdown row  [%s / %s]" % [launch_row, fell_row])
	I18n.set_locale("zh_CN")
	await _step(2)
	await _mouse_move(center.call(skills_ui.tree_slot("rising_slash")))
	rows = _tooltip_rows(skills_ui)
	var zh_launch: String = rows.get("击倒", "<no row>")
	await _mouse_move(center.call(skills_ui.tree_slot("execution")))
	rows = _tooltip_rows(skills_ui)
	_check(zh_launch == "击飞" and rows.get("击倒", "<no row>") == "放倒", "DOWN UI: the row follows the language")
	I18n.set_locale("en")
	await _step(2)
	await _drop(main)

# ---------------------------------------------------------------- 冷却缩减 / 冷却恢复速度 / 重置冷却(任务 67)
## 一份改过的技能表(重置冷却的规则 / 界面测试用, 真表里没有写了 reset 的技能): 只回血的 Second Wind 换成一个写了 reset 的增益 v_reset
## (冷却 12 秒, 放成了别的技能的冷却全部重置; 它的格子空出来给它)。用完 SkillDB._reset() 再 ensure_loaded() 读回真的
func _reset_skills() -> Dictionary:
	var sd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var list: Array = []
	for s: Dictionary in sd["skills"]:
		if str(s["id"]) == "second_wind":
			list.append({"id": "v_reset", "name": "V Reset", "type": "buff", "icon": "res://icon.svg", "pos": [4, 1], "mp": 5, "time": 5, "stats": {"atk": 5}, "cooldown": 12, "reset": true})
			continue
		list.append(s)
	sd["skills"] = list
	return sd

## 冷却缩减 / 冷却恢复速度的属性键和翻译、配置里的上限(character.json 的 combat.cooldown.max_reduction)、倍率的算法
## (缩减乘 (1 - 缩减%)、恢复速度除以 (1 + 速度%)、两种合起来最多缩 70%、减益让冷却变长)、道具的 reset_cooldowns 和技能的 reset 的写法和校验
func _test_cooldown_reduction_config() -> void:
	CharacterDB.ensure_loaded()
	ItemDB.ensure_loaded()
	SkillDB.ensure_loaded()
	# 属性的两个键: 都是百分比, 和别的属性一样有翻译、能写在装备 / 被动 / 增益 / 减益的 stats 里。
	# 表先赋给一个变量再取: 直接写 ItemDB.STAT_INFO["cdr"] 解析脚本的时候就取好了, 键没了这一份测试自己读不出来(只剩一个解析错误)
	var stats: Dictionary = ItemDB.STAT_INFO
	_check(stats.has("cdr") and stats.has("cd_recovery") and str(stats["cdr"]["kind"]) == "pct" and str(stats["cd_recovery"]["kind"]) == "pct"
		and ItemDB.stat_name("cdr") == "Cooldown Reduction" and ItemDB.stat_name("cd_recovery") == "Cooldown Recovery Speed" and ItemDB.format_stat("cdr", 12.0) == "+12%",
		"CDR CONFIG: cdr / cd_recovery are percent stats like the others (+12%% reads as written)  [%s]" % str(stats.keys()))
	_check(ItemDB.stat_name("cdr") == "Cooldown Reduction" and ItemDB.format_stat("cd_recovery", 25.0) == "+25%",
		"CDR CONFIG: the recovery speed reads as a percent too")
	I18n.set_locale("zh_CN")
	var zh := "%s / %s / %s / %s / %s / %s / %s" % [ItemDB.stat_name("cdr"), ItemDB.stat_name("cd_recovery"), ItemDB.describe_effect({"reset_cooldowns": true}),
		I18n.f("%.1f s  (%.0f s)", [3.2, 4.0]), I18n.t("Cooldowns reset"), I18n.t("Cooldown Reset"), I18n.t("All other skills")]
	I18n.set_locale("en")
	_check(zh == "冷却时间缩减 / 冷却恢复速度 / 重置所有技能的冷却 / 3.2 秒（4 秒） / 冷却已重置 / 冷却重置 / 其它所有技能",
		"CDR CONFIG: the two stat names, the reset item's sentence, the tooltip's cooldown line, the floating line and the reset row are translated (Chinese here)  [%s]" % zh)
	_check(ItemDB.describe_effect({"reset_cooldowns": true}) == "Resets all skill cooldowns" and ItemDB.describe_effect({"reset_cooldowns": true, "hp_pct": 30.0}) == "Restores 30% of HP MAX · Resets all skill cooldowns"
		and not ItemDB.describe_effect({}).contains("cooldowns") and not ItemDB.describe_effect({"reset_cooldowns": false}).contains("cooldowns"),
		"CDR CONFIG: the reset item's sentence says what it does and joins its other effects with a dot; nothing written (or a false) says nothing")

	# 配置里的上限: character.json 的 combat.cooldown.max_reduction = 70(和 DNF 一样); 不写 / 写坏了用 70
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	var combat: Dictionary = data["combat"]
	_check(CharacterDB.errors.is_empty() and is_equal_approx(CharacterDB.cooldown_cap(), 70.0) and combat.has("cooldown")
		and combat["cooldown"].size() == 1 and is_equal_approx(float(combat["cooldown"]["max_reduction"]), 70.0),
		"CDR CONFIG: combat.cooldown.max_reduction in character.json is 70 - like DNF, a cooldown never shrinks under 30%% of the table  %s" % str(CharacterDB.errors))
	# 把人物表喂给 CharacterDB: 先清掉、标上"读过了"(解析中途的查询不会把真表读回来), 再解析
	var feed := func() -> void:
		CharacterDB._reset()
		CharacterDB._loaded = true
		CharacterDB._parse(data)
	# 报的都是同一句解释(负的 / 100 以上: 0 ~ 100 之间; 不是数的: 和别的数值字段同一句), 各报一次、换回 70
	var cap_ok := true
	for bad: Variant in [-5, 100, 150, "lots", true]:
		combat["cooldown"] = {"max_reduction": bad}
		feed.call()
		var line_ok: bool = CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat.cooldown.max_reduction") \
			and _reports(CharacterDB.errors, "0 ~ 100" if (bad is float or bad is int) else "要是一个数")
		cap_ok = cap_ok and line_ok and CharacterDB.cooldown_cap() == 70.0
	_check(cap_ok, "CDR VALIDATION (character): a negative / 100 or more / non-numeric cap is each reported once (one explanation for the range) and falls back to 70")
	combat["cooldown"] = {"max_reduction": 50, "luck": 1}
	feed.call()
	var kept: bool = CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "combat.cooldown 里有不认识的字段 'luck'") and CharacterDB.cooldown_cap() == 50.0
	# 标成"没读过"再问上限: 它自己把真的配置读回来(和别的查询函数一样), 不留着手里这份 50(读的时候报错列表里已有的那一条会被当成警告再报一遍, 先清掉)
	CharacterDB.errors = PackedStringArray()
	CharacterDB._loaded = false
	var reread: bool = is_equal_approx(CharacterDB.cooldown_cap(), 70.0) and CharacterDB._loaded
	# 不先清空、直接再读一遍(解析自己会把数换回默认的; 报错列表是手清的——_parse 不清它)
	combat["cooldown"] = 50
	CharacterDB.errors = PackedStringArray()
	CharacterDB._parse(data)
	var not_block: bool = CharacterDB.errors.size() == 1 and _reports(CharacterDB.errors, "缺少 cooldown") and CharacterDB.cooldown_cap() == 70.0
	combat["cooldown"] = {"max_reduction": 0}   # 上限 0 = 一点也缩不了, 合法
	feed.call()
	var zero_ok: bool = CharacterDB.errors.is_empty() and CharacterDB.cooldown_cap() == 0.0 and is_equal_approx(SkillBook.cooldown_scale_of(50.0, 50.0), 1.0)
	# 整块 combat 都没了、不先清空再读一遍: 上限回到 70, 不留着上一份的 0
	var bare: Dictionary = data.duplicate(true)
	bare.erase("combat")
	CharacterDB.errors = PackedStringArray()
	CharacterDB._parse(bare)
	var back_to_default: bool = CharacterDB.cooldown_cap() == 70.0
	combat.erase("cooldown")
	feed.call()
	var left_out: bool = CharacterDB.errors.is_empty() and CharacterDB.cooldown_cap() == 70.0
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	_check(kept and reread and not_block and zero_ok and back_to_default and left_out and CharacterDB.errors.is_empty() and CharacterDB.cooldown_cap() == 70.0,
		"CDR VALIDATION (character): an unknown key next to the cap is reported and the cap kept; asked while unloaded it reads the file again; a block that is not an object falls back to 70; 0 is a legal cap (then nothing shrinks at all); a table without combat / without the block is back at 70")

	# 倍率: 冷却缩减乘 (1 - 缩减%), 冷却恢复速度除以 (1 + 速度%), 两种合起来最多缩到 30%; 减益让冷却变长, 没有上限
	var f := func(r: float, s: float) -> float: return SkillBook.cooldown_scale_of(r, s)
	var sc: Array = [f.call(0.0, 0.0), f.call(20.0, 0.0), f.call(0.0, 25.0), f.call(20.0, 25.0), f.call(70.0, 0.0), f.call(0.0, 233.3333333)]
	_check(is_equal_approx(float(sc[0]), 1.0) and is_equal_approx(float(sc[1]), 0.8) and is_equal_approx(float(sc[2]), 0.8)
		and is_equal_approx(float(sc[3]), 0.64) and is_equal_approx(float(sc[4]), 0.3) and is_equal_approx(float(sc[5]), 0.3),
		"CDR SCALE: reduction multiplies by (1 - x): 20%% -> 0.8; recovery speed divides by (1 + x): +25%% -> 0.8 (the same as a 20%% reduction, as in DNF); both together 0.64; 70%% sits exactly on the cap  %s" % str(sc))
	var sc2: Array = [f.call(80.0, 0.0), f.call(60.0, 50.0), f.call(100.0, 1000.0)]
	_check(is_equal_approx(float(sc2[0]), 0.3) and is_equal_approx(float(sc2[1]), 0.3) and is_equal_approx(float(sc2[2]), 0.3),
		"CDR SCALE: both kinds share one cap - past 70%% of shrinking together the cooldown stays at 30%% of the table  %s" % str(sc2))
	var sc3: Array = [f.call(-20.0, 0.0), f.call(0.0, -20.0), f.call(-50.0, -50.0), f.call(0.0, -95.0)]
	_check(is_equal_approx(float(sc3[0]), 1.2) and is_equal_approx(float(sc3[1]), 1.25) and is_equal_approx(float(sc3[2]), 3.0) and is_equal_approx(float(sc3[3]), 5.0),
		"CDR SCALE: a debuff (negative reduction / recovery speed) stretches the cooldown with no cap (x1.2 / x1.25 / x3); recovery speed stops at -80%% (the divisor never under 0.2)  %s" % str(sc3))

	# 道具: 重置冷却写成 reset_cooldowns: true(false = 当没写); 写错了报一条、当没写; cdr / cd_recovery 在装备上是普通的属性
	ItemDB._parse_item({"id": "r_reset", "name": "R Reset", "type": "consumable", "rarity": "common", "icon": "res://icon.svg", "effect": {"reset_cooldowns": true}})
	ItemDB._parse_item({"id": "r_off", "name": "R Off", "type": "consumable", "rarity": "common", "icon": "res://icon.svg", "effect": {"hp": 10, "reset_cooldowns": false}})
	ItemDB._parse_item({"id": "r_text", "name": "R Text", "type": "consumable", "rarity": "common", "icon": "res://icon.svg", "effect": {"reset_cooldowns": "yes"}})
	ItemDB._parse_item({"id": "r_ring", "name": "R Ring", "type": "equipment", "slot": "ring", "level": 1, "rarity": "common", "icon": "res://icon.svg", "stats": {"cdr": 10, "cd_recovery": 25}})
	ItemDB._parse_item({"id": "r_unknown", "name": "R Unknown", "type": "consumable", "rarity": "common", "icon": "res://icon.svg", "effect": {"nope": 1}})
	var bad := ItemDB.errors
	var read_ok := (ItemDB.item("r_reset").effect == {"reset_cooldowns": true} and ItemDB.item("r_off").effect == {"hp": 10.0}
		and ItemDB.item("r_text").effect == {} and ItemDB.item("r_ring").stats == {"cdr": 10.0, "cd_recovery": 25.0})
	ItemDB._reset()
	ItemDB.ensure_loaded()
	_check(bad.size() == 2 and _reports(bad, "道具 'r_text' 的 effect.reset_cooldowns 只能是 true") and read_ok and ItemDB.errors.is_empty(),
		"CDR VALIDATION (items): reset_cooldowns is read as written and a false counts as not written; text is reported once and left out; cdr / cd_recovery are ordinary stats on gear  %s" % str(bad))
	_check(bad.size() == 2 and _reports(bad, "道具 'r_unknown' 的 effect 里有不认识的效果 'nope'(可以用的是 [\"hp\", \"hp_pct\", \"mp\", \"mp_pct\", \"expand\", \"buff\", \"cure\", \"immunity\", \"sp\", \"learn\", \"reset_cooldowns\", \"amplify\"])"),
		"CDR VALIDATION (items): an unknown effect is reported with the list of the usable ones, reset_cooldowns among them  %s" % str(bad))

	# 技能: 主动技能写 reset: true = 放成了重置别的技能的冷却(增益 / 攻击技能都行); 写错了报一条、当没写; 被动的 stats 里也能写 cdr
	_use_skills({"basic": {"ground": [{}], "air": {}}, "skills": [
		{"id": "s_reset_buff", "name": "S Reset Buff", "type": "buff", "icon": "res://icon.svg", "pos": [0, 0], "mp": 5, "time": 5, "stats": {"atk": 5}, "cooldown": 12, "reset": true},
		{"id": "s_reset_hit", "name": "S Reset Hit", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0], "mp": 5, "cooldown": 6, "reset": true,
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 100, 50], "damage": 100}]},
		{"id": "s_reset_bad", "name": "S Reset Bad", "type": "buff", "icon": "res://icon.svg", "pos": [2, 0], "time": 5, "stats": {"atk": 5}, "reset": "yes"},
		{"id": "s_hasty", "name": "S Hasty", "type": "passive", "icon": "res://icon.svg", "pos": [3, 0], "stats": {"cdr": 10}},
	]})
	var sbad := SkillDB.errors
	var s_ok: bool = (SkillDB.skill("s_reset_buff").resets_cooldowns and SkillDB.skill("s_reset_hit").resets_cooldowns and not SkillDB.skill("s_reset_bad").resets_cooldowns
		and SkillDB.skill("s_hasty").stats.has("cdr") and SkillDB.skill("s_reset_buff").cooldown == 12.0)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(sbad.size() == 1 and _reports(sbad, "技能 's_reset_bad' 的 reset 只能是 true / false: 'yes'") and s_ok and SkillDB.errors.is_empty(),
		"CDR VALIDATION (skills): reset: true reads on a buff and on an attack skill alike; text is reported once and reads as not written; a passive may carry cdr  %s" % str(sbad))
	# 现在只做机制: 真的技能表 / 道具表里还没有写了 reset / cdr / cd_recovery 的条目
	var none := true
	for def in SkillDB.skills():
		none = none and not def.resets_cooldowns
	for id in ItemDB.ids():
		var d := ItemDB.item(id)
		none = none and not d.effect.has("reset_cooldowns") and not d.stats.has("cdr") and not d.stats.has("cd_recovery")
	_check(none, "CDR CONFIG: mechanism only so far - no skill or item in the real tables uses reset / cdr / cd_recovery yet")

## 人物身上的冷却缩减 / 冷却恢复速度(装备 / 增益 / 减益 / 药水的 buff)合成技能书的倍率, 出手那一刻取一次; 两种合起来最多缩 70%;
## 消耗品自己的冷却不吃它; 重置冷却的道具(没技能在冷却 = 没效果、不白白消耗)和写了 reset 的技能(自己的冷却照常开始, 真重置了才报一声)
func _test_cooldown_reduction_rules() -> void:
	# ---- 技能书自己: 倍率、这一下的总长、重置的计数(纯数据, 不依赖人物)
	var book := SkillBook.new()
	var slash := SkillDB.skill("rising_slash")   # 冷却 4 秒
	var cry := SkillDB.skill("war_cry")   # 冷却 20 秒
	_check(book.cooldown_scale == 1.0 and is_equal_approx(book.cooldown_time(slash), 4.0) and book.cooldown_total("rising_slash") == 0.0,
		"CDR RULES: a book on its own cools as the table says (scale 1); a skill that never went off has no cooldown total")
	book.cooldown_scale = 0.5
	book.start_cooldown(slash)
	var left: float = book.cooldown_left("rising_slash")
	_check(left > 1.9 and left <= 2.0 and is_equal_approx(book.cooldown_total("rising_slash"), 2.0),
		"CDR RULES: the cooldown starts at the table's time x the scale (4 s x 0.5 = 2 s), and the total the slot shades by is that same 2 s")
	book.cooldown_scale = 1.0   # 冷却中倍率变了: 走着的这一下不变
	await _step(30)
	_check(book.cooldown_left("rising_slash") < left and book.cooldown_left("rising_slash") > 1.4 and is_equal_approx(book.cooldown_total("rising_slash"), 2.0),
		"CDR RULES: the scale is taken when the skill goes off - changing it mid-cooldown leaves the running cooldown and its total alone")
	book.cooldown_scale = 0.5
	book.start_cooldown(cry)
	book.set_cooldown("frost_sting", 8.0, -1.0)   # 走完了(到点一秒了)、还没被清掉的
	_check(book.reset_cooldowns_except("rising_slash") == 1 and book.cooldown_left("rising_slash") > 0.0 and book.cooldown_left("war_cry") == 0.0
		and book.cooldown_total("war_cry") == 0.0 and book.cooldown_left("frost_sting") == 0.0,
		"CDR RULES: reset_cooldowns_except keeps its own skill's cooldown, clears every other running one and does not count one that already ran out")
	_check(book.reset_cooldowns_except("rising_slash") == 0 and book.cooldown_left("rising_slash") > 0.0 and book.reset_cooldowns() == 1 and book._cooldowns.is_empty()
		and book.reset_cooldowns() == 0,
		"CDR RULES: with nothing else cooling it reports 0 and touches nothing; reset_cooldowns reports how many were cooling (1) and empties the table")

	# ---- 人物: 装备 / 增益 / 减益 / 药水的 cdr、cd_recovery 合成倍率; 出手那一刻取一次; 消耗品自己的冷却不吃
	var main := await _spawn_main()
	var player := _player(main)
	await _clear_field(main)
	book = player.skills
	var inv := player.inventory
	var source := _spawn_monster(main, "slime", Vector2(1100.0, 380.0))   # 减益的来源(AI 关着, 不参战)
	book.learn("rising_slash", 1)
	book.set_slot(0, "rising_slash")
	book.learn("war_cry", 1)
	book.set_slot(1, "war_cry")
	_check(is_equal_approx(book.cooldown_scale, 1.0) and is_equal_approx(player.cooldown_time(slash), 4.0),
		"CDR RULES: a new character with the starter kit on has no cooldown reduction (scale 1)")
	var ring := ItemDef.new()
	ring.id = "t_cdr_ring"
	ring.display_name = "T Cdr Ring"
	ring.type = ItemDef.Type.EQUIPMENT
	ring.slot = "ring"
	ring.level = 1
	ring.rarity = "common"
	ring.stats = {"cdr": 10.0, "cd_recovery": 25.0}
	inv.add(ring)
	_check(inv.equip_from(_ref_of(inv, "t_cdr_ring")) and is_equal_approx(book.cooldown_scale, 0.72) and is_equal_approx(player.cooldown_time(slash), 2.88)
		and is_equal_approx(player.cooldown_reduction(), 28.0),
		"CDR RULES: gear with cdr 10 and cd_recovery 25 makes the scale (1 - 0.10) / (1 + 0.25) = 0.72, so Rising Slash's 4 s become 2.88 s and the final reduction reads 28%")
	inv.unequip("ring")
	var twenty := SkillDef.Scaled.new()
	twenty.base = 20.0
	player._apply_buff(_test_buff("test_haste", {"cdr": twenty}), 1)
	var with_buff := is_equal_approx(book.cooldown_scale, 0.8)
	player.apply_debuff({"name": "Test Dragging Time", "time": 5.0, "stats": {"cdr": -20.0}}, source)
	var with_debuff := is_equal_approx(book.cooldown_scale, 1.0)   # 20 - 20 = 0
	player._tick_buffs(11.0)   # 增益到点: 只剩减益的 -20
	var after_buff := is_equal_approx(book.cooldown_scale, 1.2) and is_equal_approx(player.cooldown_reduction(), -20.0)   # 减益让冷却长了 20%: 最终冷却缩减是负的
	player._tick_debuffs(6.0)
	_check(with_buff and with_debuff and after_buff and is_equal_approx(book.cooldown_scale, 1.0) and is_equal_approx(player.cooldown_reduction(), 0.0),
		"CDR RULES: a buff's cdr (+20) makes the scale 0.8, a debuff's (-20) on top cancels it (1.0), the buff running out leaves cooldowns 20% longer, the debuff running out is back to 1")
	var potion := _make_potion("t_cdr_potion", {"buff": {"name": "T Cdr Potion", "time": 30.0, "stats": {"cdr": 15.0}, "armor": false}})
	inv.add(potion, 2)
	_check(player.use_consumable(_ref_of(inv, "t_cdr_potion")) and is_equal_approx(book.cooldown_scale, 0.85) and is_equal_approx(player.cooldown_reduction(), 15.0),
		"CDR RULES: a potion's buff with cdr 15 makes the scale 0.85 while it lasts, so the final reduction reads 15%")
	# 出手: 这一下的总长按出手那一刻的倍率
	player.mp = float(player.max_mp)
	var casted := player.try_cast(0)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	left = book.cooldown_left("rising_slash")
	_check(casted and is_equal_approx(book.cooldown_total("rising_slash"), 3.4) and left < 3.4 and left > 2.8,
		"CDR RULES: a skill goes off with the cooldown of that moment - 4 s x 0.85 = 3.4 s, already running while the cast plays  [%.2f / %.2f]" % [book.cooldown_total("rising_slash"), left])
	# 消耗品自己的冷却不吃冷却缩减
	player.hp = 10
	var hp_before := player.hp
	_check(player.use_consumable(Inventory.Ref.quick(0)) and player.hp > hp_before and inv.cooldown_left("potion_hp_small") > 4.9,
		"CDR RULES: the reduction is for skills only - a potion's own cooldown (5 s) is as long as ever")
	player._tick_buffs(31.0)   # 药水的增益到点: 倍率回到 1
	await _step(30)
	_check(is_equal_approx(book.cooldown_scale, 1.0) and is_equal_approx(book.cooldown_total("rising_slash"), 3.4) and book.cooldown_left("rising_slash") < left and book.cooldown_left("rising_slash") > 2.0,
		"CDR RULES: the reduction running out does not stretch a cooldown already going - it keeps its 3.4 s")
	# 两种合起来最多缩 70%: 缩减 90 + 恢复速度 100 -> 0.1 / 2 = 0.05, 还是 30%
	var ninety := SkillDef.Scaled.new()
	ninety.base = 90.0
	player._apply_buff(_test_buff("test_all_out", {"cdr": ninety}), 1)
	var hundred := SkillDef.Scaled.new()
	hundred.base = 100.0
	player._apply_buff(_test_buff("test_rush", {"cd_recovery": hundred}), 1)
	_check(is_equal_approx(book.cooldown_scale, 0.3) and is_equal_approx(player.cooldown_reduction(), 70.0),
		"CDR RULES: cdr 90 with cd_recovery 100 would be 5% - the cap holds it at 30% of the table, like DNF, so the final reduction reads 70%")
	book.reset_cooldowns()
	player.mp = float(player.max_mp)
	player.try_cast(0)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	_check(is_equal_approx(book.cooldown_total("rising_slash"), 1.2), "CDR RULES: at the cap Rising Slash's 4 s come down to 1.2 s")
	player._tick_buffs(11.0)

	# ---- 重置冷却的道具: 技能的冷却全没(同通关那一下); 一个都没在冷却 = 没效果、不白白消耗
	book.reset_cooldowns()
	player.mp = float(player.max_mp)
	player.try_cast(1)   # 战吼: 20 秒
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	player.try_cast(0)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	_check(book.cooldown_left("war_cry") > 0.0 and book.cooldown_left("rising_slash") > 0.0, "CDR RESET ITEM: setup - two skills are cooling down")
	var reset_potion := _make_potion("t_reset_potion", {"reset_cooldowns": true})
	inv.add(reset_potion, 2)
	var used := []
	player.item_used.connect(func(def: ItemDef, result: Dictionary) -> void: used.append([def.id, result]))
	var used_ok := player.use_consumable(_ref_of(inv, "t_reset_potion"))
	_check(used_ok and used.back() == ["t_reset_potion", {"reset_cooldowns": 2}] and inv.count_of("t_reset_potion") == 1 and book.cooldown_left("rising_slash") == 0.0
		and book.cooldown_left("war_cry") == 0.0 and book.cooldown_total("rising_slash") == 0.0 and _floating(main, "Cooldowns reset"),
		"CDR RESET ITEM: a reset potion clears every skill's cooldown like a clear does, is used up, reports how many it reset through item_used and says so over the character")
	var used_n := used.size()
	_check(not player.use_consumable(_ref_of(inv, "t_reset_potion")) and inv.count_of("t_reset_potion") == 1 and used.size() == used_n,
		"CDR RESET ITEM: with no skill cooling down it does nothing - not used up, nothing reported")
	book.set_cooldown("frost_sting", 8.0, -1.0)   # 走完了(到点一秒了)、还没被清掉的一条: 不算在冷却
	var stale_ok := not player.use_consumable(_ref_of(inv, "t_reset_potion")) and inv.count_of("t_reset_potion") == 1 and used.size() == used_n
	book._cooldowns.erase("frost_sting")
	_check(stale_ok, "CDR RESET ITEM: a cooldown that already ran out does not count as cooling - still nothing to reset, not used up")
	# 和别的效果写在一起: 别的做得成照样算(回了血), 没有冷却在走的就不报重置; 一样都做不成 = 没效果
	var mixed := _make_potion("t_reset_mix", {"hp": 30, "reset_cooldowns": true})
	inv.add(mixed, 2)
	player.hp = 10
	var had := player.hp
	_check(player.use_consumable(_ref_of(inv, "t_reset_mix")) and used.back() == ["t_reset_mix", {"hp": player.hp - had}] and inv.count_of("t_reset_mix") == 1,
		"CDR RESET ITEM: written next to another effect it resets what is cooling and the rest still counts - HP was restored, only that is reported")
	player.hp = player.max_hp
	_check(not player.use_consumable(_ref_of(inv, "t_reset_mix")) and inv.count_of("t_reset_mix") == 1 and used.size() == used_n + 1,
		"CDR RESET ITEM: HP full and nothing cooling - nothing to do, so it is not used up")

	# ---- 写了 reset 的技能(探针: 换掉只回血的 Second Wind): 放成了别的技能的冷却全没了, 自己的照常开始; 真重置了才报一声
	await _drop(main)
	_use_skills(_reset_skills())
	_check(SkillDB.errors.is_empty(), "CDR RESET SKILL: setup - the skill table with a reset skill reads without complaints  %s" % str(SkillDB.errors))
	main = await _spawn_main()
	player = _player(main)
	await _clear_field(main)
	book = player.skills
	book.add_sp(1000)
	book.learn("rising_slash", 1)
	book.set_slot(0, "rising_slash")
	book.learn("war_cry", 1)
	book.set_slot(1, "war_cry")
	book.learn("v_reset", 1)
	book.set_slot(2, "v_reset")
	var heard := []
	player.cooldowns_reset.connect(func(count: int) -> void: heard.append(count))
	player.mp = float(player.max_mp)
	player.try_cast(1)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	player.try_cast(0)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	_check(book.cooldown_left("war_cry") > 0.0 and book.cooldown_left("rising_slash") > 0.0,
		"CDR RESET SKILL: setup - two skills are cooling down (an ordinary skill cast after another does not reset it)")
	_check(player.try_cast(2) and heard == [2] and book.cooldown_left("rising_slash") == 0.0 and book.cooldown_left("war_cry") == 0.0 and book.cooldown_left("v_reset") > 11.5
		and _floating(main, "Cooldowns reset"),
		"CDR RESET SKILL: casting the reset skill clears every other skill's cooldown, starts its own as usual and says so over the character")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	book._cooldowns.erase("v_reset")
	heard.clear()
	_check(player.try_cast(2) and heard.is_empty() and book.cooldown_left("v_reset") > 11.5,
		"CDR RESET SKILL: with no other skill cooling it still goes off and stays quiet - nothing was reset")
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

## 技能栏的遮罩按这一下冷却的总长从满往空退(原来不知道总长, 最后一秒之前一直是满的); 技能提示框的冷却一行写实际的冷却、括号里是技能表的数
## (短了绿、长了红), 重置冷却的技能多一行; 人物窗口多两行(冷却缩减 / 冷却恢复速度); 重置冷却的道具在物品栏的提示框里写出来; 中文
func _test_cooldown_reduction_ui() -> void:
	_use_skills(_reset_skills())
	var main := await _spawn_main()
	var player := _player(main)
	_pacify(main)
	var book := player.skills
	var inv := player.inventory
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var char_ui: CanvasLayer = main.get_node("CharacterUI")
	book.add_sp(1000)
	book.learn("rising_slash", 1)
	book.set_slot(0, "rising_slash")
	book.learn("v_reset", 1)
	book.set_slot(2, "v_reset")
	player.mp = float(player.max_mp)
	await _mouse_move(Vector2(-200.0, -200.0))

	# ---- 技能栏的遮罩: 按这一下冷却的总长退(升龙斩 4 秒)
	player.try_cast(0)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(20)
	var slot: SkillSlot = skills_ui.bar_slot(0)
	_check(is_equal_approx(slot.cooldown_total, 4.0) and slot.cooldown > 2.0 and slot.cooldown < 3.5 and slot.cooldown / slot.cooldown_total < 0.9,
		"CDR UI: the skill slot knows its cooldown's full length - with more than 2 s of the 4 s left the cover is already under 90%% (it used to stay full until the last second)  [%.2f / %.2f]" % [slot.cooldown, slot.cooldown_total])
	var twenty := SkillDef.Scaled.new()
	twenty.base = 20.0
	player._apply_buff(_test_buff("test_haste", {"cdr": twenty}), 1)
	book.reset_cooldowns()
	player.mp = float(player.max_mp)
	player.try_cast(0)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(2)
	slot = skills_ui.bar_slot(0)
	_check(is_equal_approx(slot.cooldown_total, 3.2) and slot.cooldown < 3.2 and slot.cooldown > 2.6 and slot.cooldown / slot.cooldown_total > 0.8,
		"CDR UI: with cdr 20 the same slot counts down from 3.2 s - the cover follows the shortened cooldown  [%.2f / %.2f]" % [slot.cooldown, slot.cooldown_total])

	# ---- 技能提示框的冷却一行: 实际的冷却 + 括号里技能表的数(短了绿、长了红); 都没有就是原来的一行
	await _press("toggle_skills")
	await _step(4)
	var center := func(i: int) -> Vector2: return skills_ui.bar_slot(i).get_global_rect().get_center()
	await _mouse_move(center.call(0))
	_check(_tooltip_rows(skills_ui).get("Cooldown") == "3.2 s  (4 s)" and _tooltip_color(skills_ui, "Cooldown") == UiKit.GOOD,
		"CDR UI: the tooltip's cooldown line shows the real cooldown with the table's number in brackets, in green (3.2 s from 4 s at cdr 20)")
	var source := _spawn_monster(main, "slime", Vector2(1100.0, 380.0))   # 减益的来源(AI 关着, 不参战)
	player._tick_buffs(11.0)
	player.apply_debuff({"name": "Test Dragging Time", "time": 5.0, "stats": {"cdr": -20.0}}, source)
	await _mouse_move(Vector2(-200.0, -200.0))
	await _mouse_move(center.call(0))
	_check(_tooltip_rows(skills_ui).get("Cooldown") == "4.8 s  (4 s)" and _tooltip_color(skills_ui, "Cooldown") == UiKit.BAD,
		"CDR UI: a debuff stretches it - 4.8 s (4 s) in red")
	player._tick_debuffs(6.0)
	await _mouse_move(Vector2(-200.0, -200.0))
	await _mouse_move(center.call(0))
	_check(_tooltip_rows(skills_ui).get("Cooldown") == "4 s" and _tooltip_color(skills_ui, "Cooldown") == UiKit.TEXT,
		"CDR UI: with neither on, the line is the plain 4 s")
	await _mouse_move(center.call(2))
	_check(_tooltip_rows(skills_ui).get("Cooldown") == "12 s" and _tooltip_rows(skills_ui).get("Cooldown Reset") == "All other skills",
		"CDR UI: a reset skill's tooltip has its own cooldown (buffs show their cooldown line too since task 67) and a line saying it resets every other skill's")

	# ---- 人物窗口: 冷却缩减 / 冷却恢复速度两行(只有加成), 括号里的数和颜色跟着装备 / 减益走
	await _mouse_move(Vector2(-200.0, -200.0))
	await _press("ui_cancel")
	await _press("toggle_character")
	await _step(2)
	var rows: Dictionary = char_ui._rows
	_check(rows.has("cdr") and not rows.has("cd_recovery") and rows["cdr"]["bonus"] == "+0%" and is_equal_approx(_win_rect("character").size.y, 540.0),
		"CDR UI: the character window has one more row, Final Cooldown Reduction - +0% with nothing on (one row: the window has no room for a second)")
	player.apply_debuff({"name": "Test Dragging Time", "time": 5.0, "stats": {"cdr": -40.0}}, source)
	await _step(2)   # 窗口每帧自己刷新
	rows = char_ui._rows
	var slowed: bool = rows["cdr"]["bonus"] == "-40%" and rows["cdr"]["color"] == UiKit.BAD
	var ring := ItemDef.new()
	ring.id = "t_cdr_ring"
	ring.display_name = "T Cdr Ring"
	ring.type = ItemDef.Type.EQUIPMENT
	ring.slot = "ring"
	ring.level = 1
	ring.rarity = "common"
	ring.stats = {"cdr": 10.0, "cd_recovery": 25.0}
	inv.add(ring)
	inv.equip_from(_ref_of(inv, "t_cdr_ring"))
	await _step(2)
	rows = char_ui._rows
	_check(slowed and rows["cdr"]["bonus"] == "-4%" and rows["cdr"]["color"] == UiKit.BAD,
		"CDR UI: a -40 debuff shows as -40% in red; with a ring of cdr 10 / cd_recovery 25 on top the final value is -4% in red (1.30 / 1.25)")
	player._tick_debuffs(6.0)
	await _step(2)
	rows = char_ui._rows
	_check(rows["cdr"]["bonus"] == "+28%" and rows["cdr"]["color"] == UiKit.GOOD,
		"CDR UI: the debuff gone, the ring alone reads +28% in green - cdr 10 and recovery speed 25 folded together (0.90 / 1.25), not the ring's +10% alone")

	# ---- 物品栏: 重置冷却的道具, 提示框里写出来
	inv.add(_make_potion("t_reset_potion", {"reset_cooldowns": true}))
	await _press("ui_cancel")
	await _press("toggle_inventory")
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())   # 消耗品那一页: 格子只在自己这一页显示着的时候才有
	await _mouse_move(items.slot_view(_ref_of(inv, "t_reset_potion")).get_global_rect().get_center())
	_check(items._tooltip.visible and items._tt_effect.text == "Use: Resets all skill cooldowns",
		"CDR UI: hovering a reset potion in the inventory says what it does")

	# ---- 中文: 技能提示框的冷却一行和重置那一行、道具提示框的那一句
	I18n.set_locale("zh_CN")
	await _mouse_move(Vector2(-200.0, -200.0))
	await _step(2)
	await _mouse_move(items.slot_view(_ref_of(inv, "t_reset_potion")).get_global_rect().get_center())
	var zh_item: String = items._tt_effect.text
	await _mouse_move(Vector2(-200.0, -200.0))
	player._apply_buff(_test_buff("test_haste", {"cdr": twenty}), 1)   # 冷却那一行要看缩短后的数: 增益再挂上
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(center.call(0))
	var zrows := _tooltip_rows(skills_ui)
	var zh_skill: bool = zrows.get("冷却") == "2.2 秒（4 秒）"   # 戒指(cdr 10 / cd_recovery 25) + 增益 20: 4 x 0.56 = 2.24
	await _mouse_move(center.call(2))
	zrows = _tooltip_rows(skills_ui)
	I18n.set_locale("en")
	await _step(2)
	_check(zh_item == "使用: 重置所有技能的冷却" and zh_skill and zrows.get("冷却重置") == "其它所有技能",
		"CDR UI: in Chinese the potion's line, the tooltip's cooldown line and the reset row are translated  [%s / %s / %s]" % [zh_item, str(zrows.get("冷却")), str(zrows.get("冷却重置"))])
	await _mouse_move(Vector2(-200.0, -200.0))
	await _press("ui_cancel")
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

## 后摇取消规则用的探针技能, 加在真的技能表后面(借用星图师的四个格子: 第 7 / 8 行的右两列):
##   v_slow   攻击技能: 动作 0.8 秒、判定 0.1 ~ 0.2 秒、cancel_from 0.6——后摇很长、很晚才能取消(考"双击隔了太久就不算")
##   v_lock   攻击技能: cancel_from 写了 false(后摇不能用移动取消)
##   v_shout  增益技能: 没写 cancel_from(没有判定, 默认不能取消)
##   v_haste  增益技能: cancel_from 0.21
func _recovery_skills() -> Array:
	var hit := {"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 30}
	return [
		{"id": "v_slow", "name": "Slow", "type": "attack", "icon": "res://icon.svg", "pos": [3, 6], "req_sp": 10, "mp": 1, "cast": {"anim": "attack_3", "duration": 0.8}, "hits": [hit], "cancel_from": 0.6},
		{"id": "v_lock", "name": "Lock", "type": "attack", "icon": "res://icon.svg", "pos": [4, 6], "req_sp": 10, "mp": 1, "cast": {"anim": "attack", "duration": 0.5}, "hits": [hit], "cancel_from": false},
		{"id": "v_shout", "name": "Shout", "type": "buff", "icon": "res://icon.svg", "pos": [3, 7], "req_sp": 10, "mp": 1, "cast": {"anim": "attack", "duration": 0.4}, "time": 5, "stats": {"atk": 3}},
		{"id": "v_haste", "name": "Haste", "type": "buff", "icon": "res://icon.svg", "pos": [4, 7], "req_sp": 10, "mp": 1, "cast": {"anim": "attack", "duration": 0.4}, "time": 5, "stats": {"atk": 3}, "cancel_from": 0.21},
	]

## 一份带探针技能的技能表(真的表 + _recovery_skills()): switch = 后摇取消的开关(basic.recovery_cancel), dash = 人物会不会冲刺(写不写 basic.dash)。
## 喂给 _use_skills 之后要重新生成主场景(人物的基本攻击 / 跑攻是 _ready 的时候读的)
func _recovery_table(switch := true, dash := true) -> Dictionary:
	var data: Dictionary = preload("res://tests/skill_fixture.gd").with_probe_space()
	var basic: Dictionary = data["basic"]
	basic["recovery_cancel"] = switch
	if not dash:
		basic.erase("dash")
	data["skills"] = data["skills"] + _recovery_skills()
	return data

# ---------------------------------------------------------------- 后摇取消: 配置
## 取消点的读法(skills.json 的 cancel_from): 普攻的段 / 跑攻 / 空中攻击 = 判定窗口的结束, 攻击技能 = 最后一段判定结束的时候, 增益技能默认不能取消;
## 写 false = 不能取消; 写坏了的报错和兜底; SkillDB.attack 把取消点带到每一段上并按速度压; 全局的开关 basic.recovery_cancel
func _test_recovery_cancel_config() -> void:
	SkillDB.ensure_loaded()
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var written: Dictionary = raw["basic"]
	_check(SkillDB.errors.is_empty() and SkillDB.recovery_cancel() and written.get("recovery_cancel") == true,
		"RECOVERY CONFIG: skills.json switches recovery cancel on in so many words (basic.recovery_cancel: true) and loads clean")
	var steps := SkillDB.basic_steps()
	var air := SkillDB.basic_air()
	var dash := SkillDB.basic_dash()
	_check(steps.size() == 3 and air != null and dash != null and is_equal_approx(steps[0].cancel_from, steps[0].active_to) and is_equal_approx(steps[1].cancel_from, steps[1].active_to)
		and is_equal_approx(steps[2].cancel_from, 0.28) and is_equal_approx(air.cancel_from, air.active_to) and is_equal_approx(air.active_to, 0.22) and is_equal_approx(dash.cancel_from, dash.active_to),
		"RECOVERY CONFIG: every basic attack has a cancel point - the ground steps and the dash attack where they may chain (the end of the hit window, the last ground step at 0.28 s), and the air attack at the end of its window too")
	# 攻击技能: 不写 cancel_from = 最后一段判定结束的时候(近身判定到 to, 飞行物 / 持续区域 / 召唤物到 from)
	var ends := {"rising_slash": 0.24, "triple_slash": 0.48, "blade_storm": 0.72, "execution": 0.42, "steam_vent": 0.38, "ice_blades": 0.48,
		"flying_blade": 0.14, "searing_ground": 0.2, "phantom_double": 0.2, "void_rift": 0.18,
		"mountain_fall": 0.47, "axe_wheel": 0.57, "sundering_dusk": 0.94, "canopy_rain": 0.28, "rivet_salvo": 0.46,
		"reed_step": 0.19, "pin_feather": 0.115, "twin_fang": 0.29, "hawk_rise": 0.23, "wind_hunt": 0.16, "wild_hunt": 0.68,
		"stoke": 0.39, "bleed_step": 0.21, "arc_welder": 0.13, "piston_lift": 0.31, "flywheel": 0.15, "emergency_brake": 0.25,
		"rune_lance": 0.13, "ink_skip": 0.18, "rimefire": 0.53, "eclipse_pair": 0.39}
	var points_ok := true
	for id: String in ends:
		var def := SkillDB.skill(id)
		points_ok = points_ok and def != null and is_equal_approx(def.cancel_from, float(ends[id]))
	var rest_ok := true
	var attacks := 0
	var others := 0
	for def in SkillDB.skills():
		if def.type == SkillDef.Type.ATTACK:
			attacks += 1
			rest_ok = rest_ok and def.cancel_from >= 0.0 and def.cancel_from < def.duration
		else:
			others += 1
			rest_ok = rest_ok and def.cancel_from == INF
	_check(points_ok and attacks == 75 and others == 11, "RECOVERY CONFIG: an attack skill that does not write cancel_from gets the moment its last hit is over - the close of a melee hit, the release of a projectile / field / summon (%d attack skills)" % attacks)
	_check(rest_ok, "RECOVERY CONFIG: no attack skill's cancel point is negative or past its own motion, and buffs, passives and force skills cannot be cancelled at all (INF) unless a buff says so (%d of them)" % others)
	# SkillDB.attack: 取消点带在第一段和后面每一段上, 按速度压
	var triple := SkillDB.skill("triple_slash")
	var motion := SkillDB.attack(triple, 1)
	var fast := SkillDB.attack(triple, 1, 1.0, 1.25)
	var carried := is_equal_approx(motion.cancel_from, 0.48) and is_equal_approx(fast.cancel_from, 0.48 / 1.25) and motion.segments.size() == 2 and fast.segments.size() == 2
	for seg in motion.segments:
		carried = carried and is_equal_approx((seg as AttackDef).cancel_from, 0.48)
	for seg in fast.segments:
		carried = carried and is_equal_approx((seg as AttackDef).cancel_from, 0.48 / 1.25)
	_check(carried and is_equal_approx(triple.cancel_from, 0.48), "RECOVERY CONFIG: attack() puts the cancel point on the first segment and on every later one (the current segment is what the player reads while casting) and squeezes it with the rest of the timeline")

	# 写坏了的报出来、换成能用的(直接喂数据, 不动真的配置文件)
	var hit := {"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 30}
	var late_hit := {"from": 0.3, "to": 0.4, "box": [0, 0, 50, 60], "damage": 30}
	_use_skills({"basic": {"ground": [{}], "air": {"to": 0.3, "cancel_from": 0.1}, "recovery_cancel": "yes"}, "skills": [
		{"id": "early", "name": "Early", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "hits": [hit, late_hit], "cancel_from": 0.25},
		{"id": "late", "name": "Late", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0], "cast": {"duration": 0.5}, "hits": [hit], "cancel_from": 0.6},
		{"id": "locked", "name": "Locked", "type": "attack", "icon": "res://icon.svg", "pos": [2, 0], "hits": [hit], "cancel_from": false},
		{"id": "yes", "name": "Yes", "type": "attack", "icon": "res://icon.svg", "pos": [3, 0], "hits": [hit], "cancel_from": true},
		{"id": "soon", "name": "Soon", "type": "attack", "icon": "res://icon.svg", "pos": [4, 0], "hits": [hit], "cancel_from": "soon"},
		{"id": "under", "name": "Under", "type": "attack", "icon": "res://icon.svg", "pos": [0, 1], "hits": [hit], "cancel_from": -1},
		# 最后一段是飞行物(它的 from = to): 取消点是它放出去的时刻, 不是前面近身判定的 to
		{"id": "mixed", "name": "Mixed", "type": "attack", "icon": "res://icon.svg", "pos": [1, 1], "cast": {"duration": 0.8},
			"hits": [hit, {"kind": "shot", "from": 0.4, "box": [0, 0, 50, 60], "damage": 30, "speed": 900, "range": 500}]},
	]})
	var bad := SkillDB.errors
	var shape := "的 cancel_from 要是一个 >= 0 的数(动作开始多少秒之后), 或者 false(后摇不能用移动取消): "
	_check(bad.size() == 7 and _reports(bad, "basic.recovery_cancel 只能是 true / false: 'yes'")
		and _reports(bad, "basic.air 的 cancel_from(0.10) 不能早于 to(0.30): 接下一段 / 取消后摇会掐掉这一下的判定")
		and _reports(bad, "技能 'early' 的 cancel_from(0.25) 不能早于最后一段判定结束的时刻(0.40): 取消了会掐掉判定")
		and _reports(bad, "技能 'late' 的 cancel_from(0.60) 超过了动作的时长 cast.duration(0.50): 动作播完之前都取消不了")
		and _reports(bad, "技能 'yes' " + shape + "'true'(不写就是默认的取消点)") and _reports(bad, "技能 'soon' " + shape + "'soon'") and _reports(bad, "技能 'under' " + shape + "'-1'")
		and not _reports(bad, "'locked'"),
		"RECOVERY VALIDATION: every broken way to write it is reported once - a switch that is not true / false, an air attack that could be cancelled before its hit window closed, a skill's cancel point before its last hit is over or past its motion, true / a word / a negative number instead of a moment - while cancel_from: false is a legal way to say \"no\"  (%d)  %s" % [bad.size(), str(bad)])
	var early := SkillDB.skill("early")
	var late := SkillDB.skill("late")
	var locked := SkillDB.skill("locked")
	var yes := SkillDB.skill("yes")
	var soon := SkillDB.skill("soon")
	var under := SkillDB.skill("under")
	var mixed := SkillDB.skill("mixed")
	_check(SkillDB.recovery_cancel() and SkillDB.basic_air() != null and is_equal_approx(SkillDB.basic_air().cancel_from, 0.3)
		and early != null and is_equal_approx(early.cancel_from, 0.4) and late != null and is_equal_approx(late.cancel_from, 0.5)
		and locked != null and locked.cancel_from == INF and yes != null and yes.cancel_from == INF and soon != null and is_equal_approx(soon.cancel_from, 0.2) and under != null and is_equal_approx(under.cancel_from, 0.2)
		and mixed != null and is_equal_approx(mixed.cancel_from, 0.4),
		"RECOVERY VALIDATION: broken values fall back to usable ones - the switch stays on, the air attack's cancel point follows its hit window, a skill's cancel point is clamped to its last hit / to the length of its motion, junk means the default; false and a mistaken true both mean \"cannot be cancelled\"")
	# 增益技能: 没有判定, 不写 = 不能取消; 写了数就能; 写在被动上不用、不报
	_use_skills({"basic": {"ground": [{}], "air": {}, "recovery_cancel": false}, "skills": [
		{"id": "shout", "name": "Shout", "type": "buff", "icon": "res://icon.svg", "pos": [0, 0], "heal": 10},
		{"id": "haste", "name": "Haste", "type": "buff", "icon": "res://icon.svg", "pos": [1, 0], "heal": 10, "cancel_from": 0.2},
		{"id": "shout_lock", "name": "Shout Lock", "type": "buff", "icon": "res://icon.svg", "pos": [2, 0], "heal": 10, "cancel_from": false},
		{"id": "haste_late", "name": "Haste Late", "type": "buff", "icon": "res://icon.svg", "pos": [3, 0], "heal": 10, "cancel_from": 0.6},
		{"id": "on_passive", "name": "On Passive", "type": "passive", "icon": "res://icon.svg", "pos": [4, 0], "stats": {"atk": 1}, "cancel_from": 0.1},
	]})
	bad = SkillDB.errors
	var shout := SkillDB.skill("shout")
	var haste := SkillDB.skill("haste")
	var shout_lock := SkillDB.skill("shout_lock")
	var haste_late := SkillDB.skill("haste_late")
	var on_passive := SkillDB.skill("on_passive")
	_check(bad.size() == 1 and _reports(bad, "技能 'haste_late' 的 cancel_from(0.60) 超过了动作的时长 cast.duration(0.40): 动作播完之前都取消不了")
		and not SkillDB.recovery_cancel() and shout != null and shout.cancel_from == INF and haste != null and is_equal_approx(haste.cancel_from, 0.2)
		and shout_lock != null and shout_lock.cancel_from == INF and haste_late != null and is_equal_approx(haste_late.cancel_from, 0.4) and on_passive != null and on_passive.cancel_from == INF,
		"RECOVERY VALIDATION: a buff has no hit, so without cancel_from its recovery cannot be cancelled and false says the same; a number makes it cancellable (clamped to the motion's length if it is past it); on a passive the field is ignored without a report, like every other active-only field; recovery_cancel: false switches the whole thing off  [%s]" % str(bad))
	# 配置里连 basic 都没有: 兜底的那几段的取消点跟着判定窗口的结束(是 0 的话, 缓冲的按键会立刻接出去、把判定掐掉)
	_use_skills({"skills": [{"id": "root", "name": "Root", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "hits": [hit]}]})
	bad = SkillDB.errors
	var fallback := SkillDB.basic_steps()
	_check(bad.size() == 1 and _reports(bad, "缺少 basic") and SkillDB.recovery_cancel() and fallback.size() == 1 and is_equal_approx(fallback[0].cancel_from, fallback[0].active_to)
		and SkillDB.basic_air() != null and is_equal_approx(SkillDB.basic_air().cancel_from, SkillDB.basic_air().active_to),
		"RECOVERY VALIDATION: with no basic block at all the fallback attacks get a cancel point at the end of their hit window, and the switch is back on  [%s]" % str(bad))
	# basic 里一个字不提 recovery_cancel(任务 68 之前的写法): 开着的
	_use_skills({"basic": {"ground": [{}], "air": {}}, "skills": [{"id": "root", "name": "Root", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "hits": [hit]}]})
	_check(SkillDB.errors.is_empty() and SkillDB.recovery_cancel(), "RECOVERY VALIDATION: a basic block that does not mention recovery_cancel at all leaves the switch on (the way tables were written before task 68)")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.recovery_cancel(), "RECOVERY VALIDATION: the real config loads again after the broken ones")

## 后摇取消的规则测试里用的: 键都松开, 等上一下播完 / 落地、连击过期(combo_hold 0.4 秒)
func _rest() -> void:
	_release_all()
	await _step(50)

## 把人物摆回 (400, 416) 朝右、站着
func _park(main: Node2D, player: Player) -> void:
	player.global_position = _at(main, Vector2(400.0, 416.0))
	player.velocity = Vector2.ZERO
	player.facing = 1

# ---------------------------------------------------------------- 后摇取消: 规则
## 普攻 / 技能的动作过了取消点、这次攻击开始之后按过方向键、现在还按着 -> 剩下的动作不要了(按方向就走), 后摇里双击就跑;
## 一直按着的不算、接下一段 / 强制接技能优先、连击不归零、束缚 / 锁输入 / 关着的时候不取消、增益技能和写了 false 的不能取消、受击 / 束缚 / 锁输入里点的不算双击的前一半。
## 帧数都从出手那一帧的后一帧数起(第 k 帧 = 出手之后走了 k 帧: 攻击时间 k / 60 秒; 取消点到了之后的下一帧开头取消)
func _test_recovery_cancel() -> void:
	_probe_moves(["flying_blade"])
	var main := await _spawn_main()
	_pacify(main)
	var player := _player(main)
	var book := player.skills
	var walk: float = player.move_speed
	var run: float = walk * SkillDB.dash_speed()
	var casts: Array = []
	player.skill_cast.connect(func(def: SkillDef, _rank: int, _healed: int) -> void: casts.append(def.id))
	_park(main, player)
	await _step(2)

	# ---- 没按方向: 照旧播完
	await _tap("attack")                                        # 第 1 帧: 第一段在播
	await _step(13)                                             # 第 14 帧: 取消点(0.22 秒)到了
	var reached: bool = player.state == Entity.State.ATTACK and player._combo_step == 0 and player.attack_time >= player.basic_combo[0].cancel_from
	await _step(11)                                             # 第 25 帧: 0.4167 秒
	var playing: bool = player.state == Entity.State.ATTACK
	await _step(1)                                              # 第 26 帧: 0.42 秒, 播完
	_check(reached and playing and player.state != Entity.State.ATTACK and player.anim.animation == "idle",
		"RECOVERY: with no direction held nothing changes - the first hit swings past its cancel point (0.22 s) and plays out to its full 0.42 s")
	await _rest()

	# ---- 攻击开始之后按住方向: 过了取消点的下一帧就走, 连击不归零
	await _tap("attack")                                        # 第 1 帧
	Input.action_press("move_right")                            # 攻击开始之后才按的
	await _step(13)                                             # 第 14 帧: 还在播
	var before: bool = player.state == Entity.State.ATTACK
	await _step(1)                                              # 第 15 帧: 开头取消
	var x1 := player.global_position.x
	var now: bool = (player.state == Entity.State.MOVE and player.anim.animation == "move" and is_equal_approx(player.velocity.x, walk) and player.velocity.y == 0.0
		and not player.is_dashing() and player.facing == 1 and player._combo_step == 0 and not player._combo_live and player.attack_def == null and not player._body_frozen)
	await _step(1)
	_check(before and now and is_equal_approx(player.global_position.x - x1, walk / 60.0),
		"RECOVERY: hold a direction pressed after the hit began and the rest of the motion is dropped on the frame after the cancel point - walking right away, at walking speed (%.0f px/s), the chain still alive" % player.velocity.x)
	await _tap("attack")
	_check(player.state == Entity.State.ATTACK and player._combo_step == 1 and player.anim.animation == "attack_2",
		"RECOVERY: the cancelled hit counts as played, not as dropped - a press within combo_hold carries the combo on with hit 2")
	Input.action_release("move_right")
	await _rest()

	# ---- 面前有靶子: 这一下先打中(顿帧 2 帧, 取消点跟着往后挪), 然后才走
	var ogre := _spawn_monster(main, "ogre", Vector2(450.0, 416.0))
	ogre.max_hp = 5000
	ogre.hp = 5000
	_park(main, player)
	await _step(2)
	var hp0: int = ogre.hp
	var dmg0 := _damage(player, ogre, player.basic_combo[0])
	await _tap("attack")
	Input.action_press("move_right")
	await _step(7)                                              # 第 8 帧: 打中了, 顿帧里(第 8 ~ 9 帧计时不走), 攻击时间才 0.1 秒
	var landed: bool = player.state == Entity.State.ATTACK and player.hitstop > 0.0 and ogre.hp == hp0 - dmg0 and player.attack_time < player.basic_combo[0].cancel_from
	await _step(8)                                              # 第 16 帧: 0.2333 秒, 取消点到了
	var thawed: bool = player.state == Entity.State.ATTACK
	await _step(1)                                              # 第 17 帧: 取消
	_check(landed and thawed and player.state == Entity.State.MOVE and is_equal_approx(player.velocity.x, walk),
		"RECOVERY: with a target in reach the hit lands first (hp %d -> %d); the hitstop freezes the motion for 2 frames and the cancel point moves back with it - no walking until it is really over" % [hp0, ogre.hp])
	Input.action_release("move_right")
	await _rest()
	ogre.global_position = _at(main, Vector2(1150.0, 560.0))    # 靶子挪远: 下面不要它挨打
	ogre.knockback = Vector2.ZERO
	_park(main, player)
	await _step(2)

	# ---- 从攻击开始之前就一直按着的方向不算
	Input.action_press("move_right")
	await _step(3)                                              # 先走着
	Input.action_press("attack")                                # 按着方向出的手
	await _step(1)
	Input.action_release("attack")
	await _step(25)                                             # 第 25 帧: 0.4167 秒
	var held_all: bool = player.state == Entity.State.ATTACK
	await _step(1)                                              # 第 26 帧: 播完
	var over: bool = player.state != Entity.State.ATTACK and not player.is_dashing()
	await _step(1)
	_check(held_all and over and player.state == Entity.State.MOVE and not player.is_dashing(),
		"RECOVERY: a direction held since before the attack started cancels nothing - the hit plays out in full and only then does the walking go on (press the key again to cancel)")
	Input.action_release("move_right")
	await _rest()

	# ---- 按了、但取消点之前就松开的不算
	await _tap("attack")
	Input.action_press("move_up")
	await _step(3)
	Input.action_release("move_up")
	await _step(11)                                             # 第 15 帧: 取消点过了, 手里没有按着的方向
	var kept: bool = player.state == Entity.State.ATTACK
	await _step(10)                                             # 第 25 帧
	kept = kept and player.state == Entity.State.ATTACK
	await _step(1)
	_check(kept and player.state != Entity.State.ATTACK and player.anim.animation == "idle",
		"RECOVERY: a direction tapped during the swing but let go before the cancel point does not cancel - nothing is held when the point is reached")
	await _rest()
	_park(main, player)
	await _step(2)

	# ---- 上下也算; 按反方向是转身走
	await _tap("attack")
	Input.action_press("move_down")
	await _step(14)                                             # 第 15 帧
	_check(player.state == Entity.State.MOVE and is_equal_approx(player.velocity.y, walk) and is_equal_approx(player.velocity.x, 0.0) and player.facing == 1,
		"RECOVERY: any direction does - holding down ends the hit into walking in depth, still facing right")
	Input.action_release("move_down")
	await _rest()
	_park(main, player)
	await _step(2)
	await _tap("attack")
	Input.action_press("move_left")
	await _step(14)
	_check(player.state == Entity.State.MOVE and player.facing == -1 and is_equal_approx(player.velocity.x, -walk),
		"RECOVERY: holding the other way turns the player around as it ends the hit")
	Input.action_release("move_left")
	await _rest()
	_park(main, player)
	await _step(2)

	# ---- 取消的那一帧按的键不丢: 攻击键当场打下一段; 接下一段不算新的攻击(按过的方向还管用)
	await _tap("attack")
	Input.action_press("move_right")
	await _step(13)                                             # 第 14 帧: 取消点到了
	Input.action_press("attack")                                # 第 15 帧(取消的那一帧)按攻击键
	await _step(1)
	Input.action_release("attack")
	var at_once: bool = player.state == Entity.State.ATTACK and player._combo_step == 1 and player.anim.animation == "attack_2" and is_equal_approx(player.attack_time, 0.0)
	await _step(11)                                             # 第 2 段的第 11 帧: 它的取消点(0.18 秒)到了
	var second: bool = player.state == Entity.State.ATTACK and player._combo_step == 1
	await _step(1)                                              # 第 2 段的第 12 帧: 后摇取消
	_check(at_once and second and player.state == Entity.State.MOVE and is_equal_approx(player.velocity.x, walk) and player._combo_step == 1,
		"RECOVERY: a key pressed on the very frame of the cancel is not lost - the attack key starts hit 2 at once; chaining into the next hit is not a new attack, so the direction still held ends hit 2's recovery too")
	Input.action_release("move_right")
	await _rest()

	# ---- 接下一段优先: 攻击键先缓冲了, 到了取消点照旧接第二段(中间没有一帧在走), 然后从第二段的后摇里走掉
	await _tap("attack")
	Input.action_press("move_right")
	Input.action_press("attack")                                # 还在挥就又按了一下: 缓冲
	await _step(1)
	Input.action_release("attack")
	var always: bool = true
	var waited := 0
	while waited < 40 and player._combo_step == 0:
		await _step(1)
		waited += 1
		always = always and player.state == Entity.State.ATTACK
	_check(player._combo_step == 1 and always and waited == 12 and player.anim.animation == "attack_2",
		"RECOVERY: chaining still has priority - with the attack key buffered, hit 2 comes out at cancel_from exactly as before, never a frame of walking (after %d frames)" % waited)
	await _step(13)                                             # 第 2 段的第 13 帧: 后摇取消过一帧了
	_check(player.state == Entity.State.MOVE and is_equal_approx(player.velocity.x, walk) and player._combo_step == 1,
		"RECOVERY: ...and once hit 2's own hit is over, the direction still held ends its recovery")
	Input.action_release("move_right")
	await _rest()

	# ---- 强制接技能优先: 缓冲的震地波照旧接出来, 它的后摇一样能取消
	player.level = 30
	book.add_sp(600)
	var learned := true
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash",
			"shockwave", "shockwave", "shockwave", "force_shockwave", "flying_blade", "war_cry"]:
		learned = learned and book.learn(id, player.level)
	book.set_slot(0, "shockwave")
	book.set_slot(1, "triple_slash")
	book.set_slot(2, "flying_blade")
	book.set_slot(3, "war_cry")
	_check(learned and book.is_forced("shockwave"), "RECOVERY: setup - Shockwave with its Force skill, Triple Slash, Flying Blade and War Cry are learned (bar slots 1 ~ 4)")
	await _rest()
	_park(main, player)
	await _step(2)
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	var n0 := casts.size()
	await _tap("attack")
	Input.action_press("move_right")
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	always = true
	waited = 0
	while waited < 40 and casts.size() == n0:
		await _step(1)
		waited += 1
		always = always and player.state == Entity.State.ATTACK
	var waved: bool = casts.size() == n0 + 1 and casts.back() == "shockwave" and always and waited == 12 and player._segments[0].skill == "shockwave" and not player.is_dashing()
	await _step(20)                                             # 震地波的第 20 帧: 0.3333 秒, 最后一段判定刚结束
	var casting: bool = player.state == Entity.State.ATTACK and player._segments[0].skill == "shockwave"
	await _step(1)                                              # 第 21 帧: 后摇取消
	_check(waved and casting and player.state == Entity.State.MOVE and is_equal_approx(player.velocity.x, walk),
		"RECOVERY: a forced skill still has priority - buffered during hit 1, Shockwave comes out at cancel_from instead of the walking (after %d frames); the skill it chained into follows the same rule: its 0.55 s motion is dropped once its hit (0.32 s) is over" % waited)
	Input.action_release("move_right")
	await _rest()

	# ---- 技能栏放的技能: 判定放完了就能走
	_park(main, player)
	await _step(2)
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	_check(player.try_cast(0) and casts.size() == n0 + 1 and is_equal_approx(player.attack_def.cancel_from, SkillDB.skill("shockwave").cancel_from),
		"RECOVERY: setup - Shockwave cast from the bar; its motion carries the skill's cancel point")
	Input.action_press("move_right")
	await _step(19)                                             # 第 19 帧: 0.3167 秒, 最后一段判定(0.32 秒)还没完
	var mid: bool = player.state == Entity.State.ATTACK and player.attack_time < 0.32
	await _step(2)                                              # 第 20 帧判定完了(0.3333 秒), 第 21 帧开头后摇取消
	_check(mid and player.state == Entity.State.MOVE and is_equal_approx(player.velocity.x, walk) and player.attack_def == null and not player.is_dashing(),
		"RECOVERY: a skill's recovery is cancelled the same way - Shockwave's motion is 0.55 s long, the player walks again right after its hit (0.32 s)")
	Input.action_release("move_right")
	await _rest()

	# ---- 多段的技能要等最后一段判定结束: 三段都打中了才走
	_park(main, player)
	ogre.global_position = _at(main, Vector2(450.0, 416.0))
	ogre.knockback = Vector2.ZERO
	await _step(2)
	var order: Array = []
	var on_hit := func(_t: Entity, _a: Entity, h: Hitbox) -> void: order.append(h.def.skill)
	ogre.hit_taken.connect(on_hit)
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	_check(player.try_cast(1) and casts.size() == n0 + 1, "RECOVERY: setup - Triple Slash cast at a target (three hits, the last one over at 0.48 s)")
	Input.action_press("move_right")
	var all_three := await _until(func() -> bool: return order.size() == 3, 90)
	var still: bool = player.state == Entity.State.ATTACK
	var out := await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	ogre.hit_taken.disconnect(on_hit)
	_check(all_three and still and out and player.state == Entity.State.MOVE and order == ["triple_slash", "triple_slash", "triple_slash"],
		"RECOVERY: a multi-hit skill cannot be cancelled between its hits - all three land while the direction is held, and only after the last one is over does the player walk (%d hits)" % order.size())
	Input.action_release("move_right")
	await _rest()
	ogre.global_position = _at(main, Vector2(1150.0, 560.0))    # 靶子挪远: 下面不要它挨打
	ogre.knockback = Vector2.ZERO
	_park(main, player)
	await _step(2)

	# ---- 飞行物: 放出去那一刻就能走, 飞行物自己接着飞
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	_check(player.try_cast(2) and casts.size() == n0 + 1, "RECOVERY: setup - Flying Blade cast")
	var battle: BattleSpace = main.get_node("Battle")
	Input.action_press("move_right")
	await _step(9)                                              # 第 9 帧: 刀刚放出去(0.14 秒), 人还在放
	var flying: bool = player.state == Entity.State.ATTACK and not battle.hazards.is_empty()
	await _step(1)                                              # 第 10 帧: 下一帧后摇取消, 人走了
	var gone: bool = player.state == Entity.State.MOVE and is_equal_approx(player.velocity.x, walk) and not battle.hazards.is_empty()
	await _step(3)
	_check(flying and gone and not battle.hazards.is_empty(),
		"RECOVERY: a projectile is released at 0.14 s and the caster can walk from the next frame - the blade itself keeps flying")
	Input.action_release("move_right")
	await _until(func() -> bool: return battle.hazards.is_empty(), 90)
	await _rest()
	_park(main, player)
	await _step(2)

	# ---- 增益技能(没有判定): 后摇不能取消
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	_check(player.try_cast(3) and casts.size() == n0 + 1 and player.attack_def.cancel_from == INF, "RECOVERY: setup - War Cry cast; its motion cannot be cancelled")
	Input.action_press("move_right")
	await _step(22)                                             # 第 22 帧: 0.3667 秒, 还在放
	var shouting: bool = player.state == Entity.State.ATTACK
	var f0 := Engine.get_physics_frames()
	var cried_out := await _until(func() -> bool: return player.state != Entity.State.ATTACK, 6)   # 0.4 秒到了自己播完(正好落在帧边界上, 不数死帧数)
	var took := Engine.get_physics_frames() - f0
	var played: bool = cried_out and took >= 3 and took <= 4 and player.state == Entity.State.IDLE and player.buffs().has("war_cry")
	await _step(1)
	_check(shouting and played and player.state == Entity.State.MOVE,
		"RECOVERY: a buff has no hit to wait for, so its cast motion is not cancelled by a direction - it plays out (0.4 s), the buff is up, and only then does the player walk")
	Input.action_release("move_right")
	await _rest()
	await _drop(main)

	# ---- 探针: 写了 cancel_from 的技能(后摇很长 / 很晚才能取消)、写了 false 的、写了 cancel_from 的增益
	_use_skills(_recovery_table())
	_check(SkillDB.errors.is_empty() and SkillDB.skill("v_slow").cancel_from == 0.6, "RECOVERY: setup - the real table plus four probe skills loads clean")
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	book = player.skills
	player.skill_cast.connect(func(def: SkillDef, _rank: int, _healed: int) -> void: casts.append(def.id))
	book.add_sp(200)
	var probes := true
	var probe_ids := ["v_slow", "v_lock", "v_shout", "v_haste"]
	for i in probe_ids.size():
		probes = probes and book.learn(probe_ids[i], 1)
		book.set_slot(i, probe_ids[i])
	_check(probes and book.is_learned("v_haste"), "RECOVERY: setup - a fresh character with the four probe skills on the bar")
	_park(main, player)
	await _step(2)
	player.mp = float(player.max_mp)

	# 双击就跑: 两下都在取消点之前——到了取消点, 动作一完当场起跑
	await _tap("attack")                                        # 第 1 帧
	await _step(6)                                              # 第 7 帧
	Input.action_press("move_right")                            # 第 8 帧: 双击的第一下
	await _step(1)
	Input.action_release("move_right")
	await _step(3)                                              # 第 12 帧
	Input.action_press("move_right")                            # 第二下, 按住
	await _step(3)                                              # 第 14 帧: 取消点刚到
	var not_yet: bool = player.state == Entity.State.ATTACK and not player.is_dashing()
	await _step(1)                                              # 第 15 帧: 取消 + 起跑
	_check(not_yet and player.state == Entity.State.MOVE and player.is_dashing() and player.anim.animation == "dash" and is_equal_approx(player.velocity.x, run) and player.facing == 1,
		"RECOVERY: double-tap during the recovery and the player runs off - both taps before the cancel point still count: on the frame after it the rest of the hit is dropped and the dash is under way (%.0f px/s)" % player.velocity.x)
	Input.action_release("move_right")
	await _rest()

	# 两下都在取消点之后: 第一下取消成走, 第二下起跑
	_park(main, player)
	await _step(2)
	await _tap("attack")
	await _step(14)                                             # 第 15 帧: 还没按方向, 照旧在播
	Input.action_press("move_right")                            # 第 16 帧: 点一下 -> 取消, 走
	await _step(1)
	var stepped: bool = player.state == Entity.State.MOVE and not player.is_dashing() and player.anim.animation == "move"
	Input.action_release("move_right")
	await _step(1)                                              # 第 18 帧
	Input.action_press("move_right")                            # 第二下
	await _step(1)                                              # 第 19 帧
	_check(stepped and player.state == Entity.State.MOVE and player.is_dashing() and player.anim.animation == "dash" and is_equal_approx(player.velocity.x, run),
		"RECOVERY: ...with both taps after the cancel point the first one ends the hit into walking and the second starts the dash")
	Input.action_release("move_right")
	await _rest()

	# 隔得太久的双击不算: 后摇很长的探针技能(动作 0.8 秒、取消点 0.6 秒), 开头双击的到了取消点只是走
	_park(main, player)
	await _step(2)
	n0 = casts.size()
	_check(player.try_cast(0) and casts.size() == n0 + 1 and player._segments[0].skill == "v_slow", "RECOVERY: setup - the long-recovery probe skill is cast (cancel point at 0.6 s)")
	Input.action_press("move_right")                            # 第 1 帧: 双击的第一下
	await _step(1)
	Input.action_release("move_right")
	await _step(2)                                              # 第 4 帧
	Input.action_press("move_right")                            # 一直按着
	await _step(31)                                             # 第 35 帧: 0.5667 秒, 快到取消点了
	var waiting: bool = player.state == Entity.State.ATTACK and not player.is_dashing()
	var cut := await _until(func() -> bool: return player.state != Entity.State.ATTACK, 6)   # 取消点(第 37 / 38 帧)一到就完
	_check(waiting and cut and player.state == Entity.State.MOVE and not player.is_dashing() and player.anim.animation == "move" and is_equal_approx(player.velocity.x, walk),
		"RECOVERY: a double-tap made 0.55 s before the cancel point is stale (more than the 0.3 s tap window) - the recovery still ends into walking, not into a dash")
	Input.action_release("move_right")
	await _rest()

	# 隔得近的算: 同一个技能, 0.4 秒处双击 -> 取消点(0.6 秒)上起跑
	_park(main, player)
	await _step(2)
	_check(player.try_cast(0), "RECOVERY: setup - cast again")
	await _step(20)                                             # 第 21 帧
	Input.action_press("move_right")                            # 第 22 帧: 双击
	await _step(1)
	Input.action_release("move_right")
	await _step(2)                                              # 第 25 帧
	Input.action_press("move_right")
	await _step(8)                                              # 第 34 帧: 0.55 秒
	waiting = player.state == Entity.State.ATTACK and not player.is_dashing()
	cut = await _until(func() -> bool: return player.state != Entity.State.ATTACK, 6)
	_check(waiting and cut and player.state == Entity.State.MOVE and player.is_dashing() and player.anim.animation == "dash" and is_equal_approx(player.velocity.x, run),
		"RECOVERY: ...but one made 0.18 s before the cancel point is still fresh - the long recovery ends straight into a dash")
	Input.action_release("move_right")
	await _rest()

	# 双击完在取消点之前松手: 没有按着的方向, 什么都不取消
	_park(main, player)
	await _step(2)
	await _tap("attack")
	await _double_tap("move_right")
	Input.action_release("move_right")
	await _step(11)                                             # 第 15 帧: 取消点过了, 手里没有方向
	var uncut: bool = player.state == Entity.State.ATTACK
	await _step(10)
	uncut = uncut and player.state == Entity.State.ATTACK
	await _step(1)                                              # 第 26 帧: 播完
	_check(uncut and player.state == Entity.State.IDLE and not player.is_dashing(),
		"RECOVERY: a double-tap whose key is let go before the cancel point cancels nothing - the hit plays out in full and the player is left standing")
	await _rest()

	# 双击的是 ←, 松开之后手里只剩攻击开始之前就按着的 →(它自己不算"按过"): 到了取消点往右走, 不起跑——
	# 起跑只认"刚双击了的、现在还按着的那个方向", 别的按着的方向不算
	_park(main, player)
	await _step(2)
	Input.action_press("move_right")                            # 攻击开始之前就按着
	await _tap("attack")
	await _double_tap("move_left")                              # 攻击开始之后双击 ←
	Input.action_release("move_left")                           # 手里只剩 →
	await _step(11)                                             # 第 16 帧: 取消点过了
	_check(player.state == Entity.State.MOVE and not player.is_dashing() and player.anim.animation == "move" and is_equal_approx(player.velocity.x, walk) and player.facing == 1,
		"RECOVERY: a double-tap on the other side is nobody's dash - double-tap ←, let go of it, and the → held since before the attack only walks right at the cancel point")
	Input.action_release("move_right")
	await _rest()
	# 双击 ← 并按住: 往左跑
	_park(main, player)
	await _step(2)
	await _tap("attack")
	await _double_tap("move_left")
	await _step(11)                                             # 第 16 帧
	_check(player.state == Entity.State.MOVE and player.is_dashing() and player.anim.animation == "dash" and is_equal_approx(player.velocity.x, -run) and player.facing == -1,
		"RECOVERY: ...while a double-tap on ← that is still held runs off to the left at the cancel point")
	Input.action_release("move_left")
	await _rest()

	# 跑攻的后摇里再双击: 到了取消点(0.2 秒)接着跑, 不用等动作播完
	_park(main, player)
	await _step(2)
	await _double_tap("move_right")                             # 冲刺
	await _tap("attack")                                        # 第 1 帧: 跑攻
	_check(player.state == Entity.State.ATTACK and player._dash_hit and not player.is_dashing(), "RECOVERY: setup - the dash attack is swinging")
	Input.action_release("move_right")
	await _step(2)                                              # 第 3 帧
	Input.action_press("move_right")                            # 第 4 帧: 跑攻开始之后双击的第一下
	await _step(1)
	Input.action_release("move_right")
	await _step(1)                                              # 第 6 帧
	Input.action_press("move_right")                            # 第 7 帧: 第二下, 按住
	await _step(4)                                              # 第 11 帧: 0.15 秒, 还没到取消点(0.2 秒)
	var lunging: bool = player.state == Entity.State.ATTACK and not player.is_dashing()
	await _step(5)                                              # 第 16 帧: 取消点(0.2 秒)过了(0.2 秒落在帧边界上, 晚一帧), 起跑
	_check(lunging and player.state == Entity.State.MOVE and player.is_dashing() and player.anim.animation == "dash" and not player._dash_hit and is_equal_approx(player.velocity.x, run),
		"RECOVERY: the dash attack can be run out of the same way - a fresh double-tap during it starts the dash again at its cancel point instead of waiting for the whole motion")
	Input.action_release("move_right")
	await _rest()

	# 空中攻击: 判定完了按方向就接着在空中挪(空中不能起跑)
	_park(main, player)
	await _step(2)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(3)
	await _tap("attack")                                        # 空中攻击
	_check(player.state == Entity.State.ATTACK and player.anim.animation == "attack_air" and player.is_airborne(), "RECOVERY: setup - the air attack is swinging")
	await _double_tap("move_left")
	await _step(11)                                             # 第 15 帧: 取消点(0.22 秒)过了
	_check(player.state == Entity.State.JUMP and player.is_airborne() and not player.is_dashing() and is_equal_approx(player.velocity.x, -walk),
		"RECOVERY: in the air the attack's recovery gives air control back - holding a direction after its hit steers the jump; no dash can start up there")
	Input.action_release("move_left")
	await _until(func() -> bool: return not player.is_airborne(), 90)
	await _rest()

	# 写了 cancel_from: false 的技能: 后摇不能用移动取消(判定 0.2 秒就完了, 按着方向也要播满 0.5 秒)
	_park(main, player)
	await _step(2)
	_check(player.try_cast(1) and player.attack_def.cancel_from == INF, "RECOVERY: setup - the skill that says cancel_from: false is cast")
	Input.action_press("move_right")
	await _step(29)                                             # 第 30 帧: 0.4833 秒
	var locked: bool = player.state == Entity.State.ATTACK
	var played_out := await _until(func() -> bool: return player.state != Entity.State.ATTACK, 5)   # 0.5 秒到了, 自己播完
	var ended: bool = played_out and not player.is_dashing()
	await _step(1)
	_check(locked and ended and player.state == Entity.State.MOVE and not player.is_dashing(),
		"RECOVERY: a skill with cancel_from: false keeps its whole motion although a direction is held - it ends by itself at 0.5 s, then the player walks")
	Input.action_release("move_right")
	await _rest()

	# 增益技能写了 cancel_from 的能取消
	_park(main, player)
	await _step(2)
	n0 = casts.size()
	_check(player.try_cast(3) and casts.size() == n0 + 1 and player.buffs().has("v_haste") and is_equal_approx(player.attack_def.cancel_from, 0.21), "RECOVERY: setup - the buff with cancel_from: 0.21 is cast and its buff is up")
	Input.action_press("move_right")
	await _step(12)                                             # 第 12 帧: 0.2 秒, 还没到取消点(0.21 秒)
	var buffing: bool = player.state == Entity.State.ATTACK
	await _step(2)                                              # 第 14 帧: 0.2167 秒过了取消点, 开头后摇取消
	_check(buffing and player.state == Entity.State.MOVE and is_equal_approx(player.velocity.x, walk) and player.buffs().has("v_haste"),
		"RECOVERY: a buff that names a cancel point can be moved out of - the cast motion (0.4 s) ends at 0.21 s, the buff stays")
	Input.action_release("move_right")
	await _rest()
	# ...没写的不能
	_park(main, player)
	await _step(2)
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	_check(player.try_cast(2) and player.attack_def.cancel_from == INF, "RECOVERY: setup - the buff without cancel_from is cast")
	Input.action_press("move_right")
	await _step(22)                                             # 第 22 帧: 0.3667 秒, 还在放
	var plain: bool = player.state == Entity.State.ATTACK
	f0 = Engine.get_physics_frames()
	var shout_over := await _until(func() -> bool: return player.state != Entity.State.ATTACK, 6)   # 0.4 秒到了自己播完
	took = Engine.get_physics_frames() - f0
	await _step(1)
	_check(plain and shout_over and took >= 3 and took <= 4 and player.state == Entity.State.MOVE and player.buffs().has("v_shout"), "RECOVERY: ...while the buff without one plays its whole cast motion")
	Input.action_release("move_right")
	await _rest()

	# 受击硬直里点的还不算(同以前): 硬直过了还按着也只是走路; 它也不是双击的前一半
	var weak := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.2, "knockback": 0.0})
	player.take_hit(player, Hitbox.new(player, weak))
	Input.action_press("move_right")
	await _step(1)
	Input.action_release("move_right")
	await _step(1)
	Input.action_press("move_right")
	_check(player.state == Entity.State.HURT, "RECOVERY: setup - the player is stunned by a hit")
	await _until(func() -> bool: return player.state != Entity.State.HURT, 60)
	await _step(1)
	_check(player.state == Entity.State.MOVE and not player.is_dashing(),
		"RECOVERY: taps made while stunned still count for nothing - once the stun is over the held key is merely walking, as before")
	Input.action_release("move_right")
	await _rest()
	player.take_hit(player, Hitbox.new(player, weak))
	Input.action_press("move_right")                            # 硬直里点一下
	await _step(1)
	Input.action_release("move_right")
	await _step(1)
	var stunned: bool = player.state == Entity.State.HURT
	await _until(func() -> bool: return player.state != Entity.State.HURT, 60)
	Input.action_press("move_right")                            # 硬直刚过(0.2 秒, 不到双击的 0.3 秒)再点一下, 按住
	await _step(1)
	_check(stunned and player.state == Entity.State.MOVE and not player.is_dashing(),
		"RECOVERY: a tap made while stunned is not the first half of a double-tap - tapping again the moment the stun is over merely walks")
	Input.action_release("move_right")
	await _rest()
	# 束缚: 照样能出手, 走不了, 后摇也取消不了
	_check(player.apply_ailment({"kind": "root", "time": 3.0}, player) and player.is_rooted(), "RECOVERY: setup - the player is rooted")
	await _tap("attack")
	Input.action_press("move_right")
	await _step(24)                                             # 第 25 帧
	var rooted: bool = player.state == Entity.State.ATTACK
	await _step(1)                                              # 第 26 帧: 播完
	_check(rooted and player.state != Entity.State.ATTACK and not player.is_dashing() and is_equal_approx(player.velocity.x, 0.0),
		"RECOVERY: rooted the player can still attack but cannot walk, so the recovery is not cancelled either - the hit plays out and the player stays put")
	Input.action_release("move_right")
	player.cure_ailments()
	await _rest()
	# 束缚着点的那一下也不是双击的前一半
	_check(player.apply_ailment({"kind": "root", "time": 3.0}, player) and player.is_rooted(), "RECOVERY: setup - the player is rooted again")
	Input.action_press("move_right")
	await _step(1)
	Input.action_release("move_right")
	await _step(1)
	player.cure_ailments()
	Input.action_press("move_right")
	await _step(1)
	_check(not player.is_rooted() and player.state == Entity.State.MOVE and not player.is_dashing(),
		"RECOVERY: ...nor is a tap made while rooted - the tap right after the root is gone merely walks")
	Input.action_release("move_right")
	await _rest()
	# 锁输入(换房间)
	await _tap("attack")
	Input.action_press("move_right")
	player.input_locked = true
	await _step(24)                                             # 第 25 帧
	var sealed: bool = player.state == Entity.State.ATTACK
	await _step(1)                                              # 第 26 帧: 播完
	player.input_locked = false
	_check(sealed and player.state != Entity.State.ATTACK and not player.is_dashing(), "RECOVERY: while the input is locked (changing room) a held direction cancels nothing - the hit plays out")
	Input.action_release("move_right")
	await _rest()
	# 锁输入里点的那一下也不是双击的前一半
	_park(main, player)
	player.input_locked = true
	Input.action_press("move_right")
	await _step(1)
	Input.action_release("move_right")
	await _step(1)
	player.input_locked = false
	Input.action_press("move_right")
	await _step(1)
	_check(player.state == Entity.State.MOVE and not player.is_dashing(),
		"RECOVERY: ...nor is a tap made while the input was locked")
	Input.action_release("move_right")
	await _rest()

	# 同一帧按的别的键也照常: 跳跃 / 技能
	await _tap("attack")
	Input.action_press("move_right")
	await _step(13)                                             # 第 14 帧
	Input.action_press("jump")                                  # 第 15 帧(取消的那一帧)按跳跃
	await _step(1)
	Input.action_release("jump")
	var jumped: bool = player.is_airborne() and player.state == Entity.State.JUMP
	await _until(func() -> bool: return not player.is_airborne(), 90)
	Input.action_release("move_right")
	await _rest()
	_park(main, player)
	await _step(2)
	book._cooldowns.clear()
	player.mp = float(player.max_mp)
	n0 = casts.size()
	await _tap("attack")
	Input.action_press("move_right")
	await _step(13)                                             # 第 14 帧
	Input.action_press("skill_1")                               # 第 15 帧(取消的那一帧)按技能键
	await _step(1)
	Input.action_release("skill_1")
	var casted: bool = casts.size() == n0 + 1 and casts.back() == "v_slow" and player.state == Entity.State.ATTACK and player._segments[0].skill == "v_slow"
	Input.action_release("move_right")
	_check(jumped and casted, "RECOVERY: on the frame of the cancel the player can act again - the jump key jumps and a skill key casts right then, without waiting another frame")
	await _rest()

	# 重生把"这次攻击里按过方向"的记号清掉
	await _tap("attack")
	Input.action_press("move_right")
	await _step(2)
	player.reset(player.global_position)
	_check(player.state != Entity.State.ATTACK and not player._recover_press and player._dash_tap.is_empty(), "RECOVERY: respawning clears the note that a direction was pressed during the attack")
	Input.action_release("move_right")
	await _rest()
	await _drop(main)

	# ---- 人物不会冲刺(配置里没有 basic.dash): 后摇里双击也只是走
	_use_skills(_recovery_table(true, false))
	_check(SkillDB.errors.is_empty() and not SkillDB.has_dash(), "RECOVERY: setup - the same table without basic.dash")
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	_park(main, player)
	await _step(2)
	_check(player.dash_attack == null, "RECOVERY: setup - this player cannot dash")
	await _tap("attack")
	await _step(6)                                              # 第 7 帧
	Input.action_press("move_right")                            # 双击
	await _step(1)
	Input.action_release("move_right")
	await _step(3)
	Input.action_press("move_right")
	await _step(5)                                              # 第 17 帧: 取消点(第 15 帧)过了
	_check(player.state == Entity.State.MOVE and not player.is_dashing() and player.anim.animation == "move" and is_equal_approx(player.velocity.x, player.move_speed),
		"RECOVERY: for a character without a dash a double-tap in the recovery is just the direction - the hit ends into walking")
	Input.action_release("move_right")
	await _rest()
	await _drop(main)

	# ---- 开关关着(basic.recovery_cancel: false): 和以前一样, 动作必须播完
	_use_skills(_recovery_table(false))
	_check(SkillDB.errors.is_empty() and not SkillDB.recovery_cancel() and SkillDB.has_dash(), "RECOVERY: setup - the same table with recovery cancel switched off")
	main = await _spawn_main()
	_pacify(main)
	player = _player(main)
	book = player.skills
	casts = []
	player.skill_cast.connect(func(def: SkillDef, _rank: int, _healed: int) -> void: casts.append(def.id))
	book.add_sp(200)
	book.learn("v_slow", 1)
	book.set_slot(0, "v_slow")
	_park(main, player)
	await _step(2)
	player.mp = float(player.max_mp)
	await _tap("attack")                                        # 普攻: 双击 + 按着
	await _step(6)                                              # 第 7 帧
	Input.action_press("move_right")
	await _step(1)
	Input.action_release("move_right")
	await _step(3)
	Input.action_press("move_right")
	await _step(10)                                             # 第 22 帧: 取消点早过了
	var off: bool = player.state == Entity.State.ATTACK
	await _step(3)                                              # 第 25 帧: 0.4 秒
	off = off and player.state == Entity.State.ATTACK
	await _step(2)                                              # 第 27 帧: 0.42 秒到了, 播完
	off = off and player.state == Entity.State.IDLE and not player.is_dashing()
	await _step(1)
	_check(off and player.state == Entity.State.MOVE and not player.is_dashing() and player.anim.animation == "move",
		"RECOVERY: with the switch off a direction pressed during the hit (double-tapped even) changes nothing - the motion plays out in full and the held key is just walking afterwards, exactly as before task 68")
	Input.action_release("move_right")
	await _rest()
	n0 = casts.size()
	_check(player.try_cast(0) and casts.size() == n0 + 1, "RECOVERY: setup - a skill with the switch off")
	Input.action_press("move_right")
	await _step(35)                                             # 第 36 帧: 0.5833 秒
	var off_skill: bool = player.state == Entity.State.ATTACK
	await _step(11)                                             # 第 47 帧: 0.7667 秒, 本来该在 0.6 秒取消的
	off_skill = off_skill and player.state == Entity.State.ATTACK
	var played_all := await _until(func() -> bool: return player.state != Entity.State.ATTACK, 6)   # 0.8 秒播完
	await _step(1)
	_check(off_skill and played_all and player.state == Entity.State.MOVE and is_equal_approx(player.velocity.x, walk),
		"RECOVERY: ...and neither is a skill's recovery cut (the probe skill runs to its full 0.8 s)")
	Input.action_release("move_right")
	await _rest()
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and SkillDB.recovery_cancel(), "RECOVERY: the real config is back")

# ---------------------------------------------------------------- 读条: 探针
## 读条的规则 / 界面测试用的怪物(探针, 加在真的怪物表后面, 只在内存里): 普攻带读条的食人魔——三种带读条的技能: 普通的 / 这一招自己霸体的 / 写了读条期间霸体的;
## 常驻霸体的大块头——普通的读条 / 写了 cast_armor: false 的读条; 一张图的怪(读条的姿势是程序动出来的)。都不掉东西、不给经验
func _cast_probes() -> Array:
	var hit := {"from": 0.21, "to": 0.3, "box": [0, 0, 220, 240], "damage": 10}
	var scene := "res://scenes/ogre.tscn"
	return [
		{"id": "t_chanter", "name": "T Chanter", "scene": scene, "hp": 300, "cost": 10, "attack_range": 300,
			"attack": {"box": [0, 0, 220, 240], "cast_time": 0.6},
			"skills": [
				{"name": "T Wind-Up", "duration": 0.6, "cast_time": 1.0, "cooldown": 5, "hits": [hit]},
				{"name": "T Plate Wind-Up", "duration": 0.6, "cast_time": 1.0, "armor": true, "hits": [hit]},
				{"name": "T Guarded Wind-Up", "duration": 0.6, "cast_time": 1.0, "cast_armor": true, "hits": [hit]}]},
		{"id": "t_chant_lord", "name": "T Chant Lord", "scene": scene, "hp": 600, "cost": 10, "armor": true, "attack_range": 300,
			"skills": [
				{"name": "T Hard Wind-Up", "duration": 0.6, "cast_time": 1.0, "hits": [hit]},
				{"name": "T Cracking Wind-Up", "duration": 0.6, "cast_time": 1.0, "cast_armor": false, "hits": [hit]}]},
		{"id": "t_pic_chanter", "name": "T Pic Chanter", "hp": 100, "cost": 10,
			"picture": {"image": "res://assets/monsters/sylvana/spore_moth.png", "scale": 0.5},
			"skills": [{"name": "T Moth Wind-Up", "duration": 0.6, "cast_time": 1.0, "hits": [hit]}]},
	]

## 真的怪物表 + 读条的探针(只在内存里, 不写盘)。用完 MonsterDB._reset() 再 ensure_loaded()
func _use_cast_probes() -> void:
	MonsterDB.ensure_loaded()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	data["monsters"].append_array(_cast_probes())
	MonsterDB._reset()
	MonsterDB._parse(data)
	MonsterDB._loaded = true

## 读条的规则 / 界面测试用的技能(探针, 加在真的技能表后面, 借用星图师的四格):
## 带读条的攻击技能(跟施放速度; 火属性)、带读条的增益(回血 + 属性)、自己霸体的带读条的攻击技能、自己霸体但写了读条期间不霸体的增益
func _cast_skill_probes() -> Array:
	var hit := {"from": 0.21, "to": 0.3, "box": [0, 0, 220, 240], "damage": 40}
	return [
		{"id": "v_chant", "name": "V Chant", "type": "attack", "icon": "res://icon.svg", "pos": [3, 7], "mp": 10, "cooldown": 6, "speed": "cast", "cast_time": 1.0,
			"element": "fire", "cast": {"anim": "attack", "duration": 0.5}, "hits": [hit, {"from": 0.31, "to": 0.4, "box": [0, 0, 220, 240], "damage": 40}]},
		{"id": "v_hymn", "name": "V Hymn", "type": "buff", "icon": "res://icon.svg", "pos": [4, 7], "mp": 5, "cooldown": 10, "cast_time": 1.0, "time": 5, "heal": 20, "stats": {"atk": 5}},
		{"id": "v_plate_chant", "name": "V Plate Chant", "type": "attack", "icon": "res://icon.svg", "pos": [4, 6], "mp": 10, "cooldown": 6, "cast_time": 1.0, "armor": true,
			"cast": {"anim": "attack", "duration": 0.5}, "hits": [hit]},
		{"id": "v_soft_hymn", "name": "V Soft Hymn", "type": "buff", "icon": "res://icon.svg", "pos": [3, 6], "mp": 5, "cooldown": 10, "cast_time": 1.0, "armor": true, "cast_armor": false, "cancel_from": 0,
			"time": 5, "stats": {"atk": 3}},
	]

## 真的技能表 + 读条的探针(只在内存里, 不写盘)。用完 SkillDB._reset() 再 ensure_loaded()
func _use_cast_skills() -> void:
	var data: Dictionary = preload("res://tests/skill_fixture.gd").with_probe_space()
	data["skills"].append_array(_cast_skill_probes())
	_use_skills(data)

# ---------------------------------------------------------------- 读条: 配置
## 读条的配置(任务 70): 技能表 / 怪物表的 cast_time(读条几秒)和 cast_armor(读条期间霸不霸体)的读法和校验——不写 = 没有读条;
## 写坏了每一处报一条、当没写; cast_armor 要和 cast_time 一起写; 被动技能上的不用、不报; 两个字段跟着每一段判定走(SkillDB.attack 里除上速度)
func _test_cast_config() -> void:
	SkillDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty(), "CAST CONFIG: the real tables load clean")
	# 玩家断桥和希尔瓦娜部分怪物有读条。默认 0 / -1 = 没有读条 / 读条期间霸不霸体照旧
	var cast_skills := 0
	for id: String in SkillDB._skills:
		var d: SkillDef = SkillDB._skills[id]
		if d.cast_time > 0.0 or d.cast_armor >= 0:
			cast_skills += 1
	var cast_moves := {}
	for id: String in MonsterDB.ids():
		for move in _moves_of(MonsterDB.monster(id)):
			if move.cast_time > 0.0 or move.cast_armor >= 0:
				cast_moves[id] = int(cast_moves.get(id, 0)) + 1
	var cry: SkillDef = SkillDB.skill("war_cry")
	var slash_motion := SkillDB.attack(SkillDB.skill("rising_slash"), 1)
	var bare := AttackDef.make({"damage": 10})
	_check(cast_skills == 1 and is_equal_approx(SkillDB.skill("bridge_breaker").cast_time, 0.28) \
		and cast_moves == {"spindle_cap": 1, "briar_maw": 1, "needle_wasp": 1, "bark_cantor": 1, "bog_mauler": 1, "spore_moth": 1, "snare_vine": 1, "strangler": 1, "steelrender": 1, "coilroot": 1} \
		and cry != null and cry.cast_time == 0.0 and cry.cast_armor == -1
		and slash_motion.cast_time == 0.0 and slash_motion.cast_armor == -1 and bare.cast_time == 0.0 and bare.cast_armor == -1,
		"CAST CONFIG: Bridgebreaker and ten Sylvana moves have a windup, other skills read cast_time 0 / cast_armor -1 (no cast, armour as usual), and so does its motion and a plain AttackDef")

	# ---- 技能表: 读了; SkillDB.attack 把读条时间除上这个技能跟的速度, 每一段判定上都带着
	_use_cast_skills()
	var chant: SkillDef = SkillDB.skill("v_chant")
	var hymn: SkillDef = SkillDB.skill("v_hymn")
	var soft: SkillDef = SkillDB.skill("v_soft_hymn")
	_check(SkillDB.errors.is_empty() and chant != null and is_equal_approx(chant.cast_time, 1.0) and chant.cast_armor == -1 and chant.speed == SkillDef.SPEED_CAST
		and hymn != null and is_equal_approx(hymn.cast_time, 1.0) and hymn.cast_armor == -1 and hymn.speed == SkillDef.SPEED_ATTACK
		and soft != null and is_equal_approx(soft.cast_time, 1.0) and soft.cast_armor == 0 and soft.super_armor,
		"CAST CONFIG: a skill's cast_time / cast_armor read in - a 1 s cast following the cast speed with armour as usual, a buff's cast following the attack speed, and one that says cast_armor: false although the skill itself is armoured  %s" % str(SkillDB.errors))
	var plain := SkillDB.attack(chant, 1)
	var quick := SkillDB.attack(chant, 1, 1.0, 1.25)
	_check(plain.cast_time == 1.0 and plain.segments.size() == 1 and plain.segments[0].cast_time == 1.0 and plain.cast_armor == -1 and plain.segments[0].cast_armor == -1
		and is_equal_approx(quick.cast_time, 0.8) and is_equal_approx(quick.segments[0].cast_time, 0.8),
		"CAST CONFIG: the motion carries the cast on every hit segment, divided by the speed it is played at (1 s at 1.25x speed = 0.8 s)")

	# ---- 技能表: 写坏了的每一处报一条、当没写; cast_armor 要和 cast_time 一起写; 被动技能上的不用也不报
	var tap := {"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 10}
	SkillDB._reset()
	SkillDB._loaded = true
	SkillDB._parse({"basic": {"ground": [{}], "air": {}}, "skills": [
		{"id": "v_minus", "name": "V Minus", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "cast_time": -1, "hits": [tap]},
		{"id": "v_word", "name": "V Word", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0], "cast_time": "soon", "hits": [tap]},
		{"id": "v_zero", "name": "V Zero", "type": "buff", "icon": "res://icon.svg", "pos": [2, 0], "cast_time": 0, "time": 5, "stats": {"atk": 3}},
		{"id": "v_lonely", "name": "V Lonely", "type": "buff", "icon": "res://icon.svg", "pos": [3, 0], "cast_armor": true, "time": 5, "stats": {"atk": 3}},
		{"id": "v_maybe", "name": "V Maybe", "type": "buff", "icon": "res://icon.svg", "pos": [4, 0], "cast_time": 1, "cast_armor": "yes", "time": 5, "stats": {"atk": 3}},
		{"id": "v_passive", "name": "V Passive", "type": "passive", "icon": "res://icon.svg", "pos": [0, 1], "cast_time": 3, "stats": {"atk": 1}},
		{"id": "v_walled", "name": "V Walled", "type": "attack", "icon": "res://icon.svg", "pos": [1, 1], "cast_time": 1, "cast_armor": true, "hits": [tap]},
	]})
	_check(SkillDB.errors.size() == 5 and _reports(SkillDB.errors, "技能 'v_minus' 的 cast_time 要是一个 > 0 的数(读条几秒): '-1'")
		and _reports(SkillDB.errors, "技能 'v_word' 的 cast_time 要是一个 > 0 的数(读条几秒): 'soon'")
		and _reports(SkillDB.errors, "技能 'v_zero' 的 cast_time 要是一个 > 0 的数(读条几秒): '0'")
		and _reports(SkillDB.errors, "技能 'v_lonely' 的 cast_armor 要和 cast_time 一起写(没有读条的技能没有读条期间)")
		and _reports(SkillDB.errors, "技能 'v_maybe' 的 cast_armor 只能是 true / false(读条期间霸不霸体): 'yes'"),
		"CAST CONFIG: a cast_time that is not a positive number is one report per skill and reads as no cast; cast_armor without a cast_time, or not a true / false, is reported too  %s" % str(SkillDB.errors))
	var walled := SkillDB.attack(SkillDB.skill("v_walled"), 1)
	_check(walled != null and walled.cast_time == 1.0 and walled.cast_armor == 1,
		"CAST CONFIG: an attack skill's cast_armor: true reaches its motion too (armoured while casting although the move itself is not)")
	_check(SkillDB.skill("v_minus").cast_time == 0.0 and SkillDB.skill("v_word").cast_time == 0.0 and SkillDB.skill("v_zero").cast_time == 0.0
		and SkillDB.skill("v_lonely").cast_armor == -1 and SkillDB.skill("v_maybe").cast_armor == -1 and is_equal_approx(SkillDB.skill("v_maybe").cast_time, 1.0)
		and SkillDB.skill("v_passive").cast_time == 0.0,
		"CAST CONFIG: the broken values fall back to no cast / armour as usual (the good half of a pair is kept), and a passive ignores cast_time without a word")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	_check(SkillDB.errors.is_empty(), "CAST CONFIG: the real skill table is back")

	# ---- 怪物表: 普攻和技能的招上都能写(同 _parse_move); 读出来的数照写, 不在这里除速度(怪物出手的时候按自己的攻速压, 见 Monster._timed)
	MonsterDB._reset()
	MonsterDB._parse({"monsters": _cast_probes()})
	MonsterDB._loaded = true
	var chanter := MonsterDB.monster("t_chanter")
	var lord := MonsterDB.monster("t_chant_lord")
	_check(MonsterDB.errors.is_empty() and chanter != null and is_equal_approx(chanter.attack.cast_time, 0.6) and chanter.attack.cast_armor == -1
		and is_equal_approx(chanter.skills[0].attack.cast_time, 1.0) and chanter.skills[0].attack.cast_armor == -1
		and is_equal_approx(chanter.skills[1].attack.cast_time, 1.0) and chanter.skills[1].attack.cast_armor == -1 and chanter.skills[1].attack.super_armor
		and is_equal_approx(chanter.skills[2].attack.cast_time, 1.0) and chanter.skills[2].attack.cast_armor == 1 and not chanter.skills[2].attack.super_armor
		and is_equal_approx(lord.skills[0].attack.cast_time, 1.0) and lord.skills[0].attack.cast_armor == -1
		and is_equal_approx(lord.skills[1].attack.cast_time, 1.0) and lord.skills[1].attack.cast_armor == 0,
		"CAST CONFIG: a monster's basic attack and its skills take cast_time / cast_armor the same way - a 0.6 s cast on the basic, 1 s on the skills: plain, armoured by the move itself, or armoured only while casting  %s" % str(MonsterDB.errors))
	var spawned := MonsterDB.spawn("t_chanter")
	_check(spawned.skills[0].cast_time == 1.0 and spawned.skills[2].cast_armor == 1 and spawned.attack.cast_time == 0.6,
		"CAST CONFIG: a spawned monster's own copy of the moves carries them too")
	spawned.free()

	# ---- 怪物表: 写坏了的每一处报一条、当没写
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "c_minus", "name": "C Minus", "scene": "res://scenes/slime.tscn", "hp": 10, "cost": 10, "attack": {"box": [0, 0, 50, 60], "cast_time": -1}},
		{"id": "c_word", "name": "C Word", "scene": "res://scenes/slime.tscn", "hp": 10, "cost": 10, "skills": [{"name": "C W", "cast_time": "soon", "hits": [tap]}]},
		{"id": "c_lonely", "name": "C Lonely", "scene": "res://scenes/slime.tscn", "hp": 10, "cost": 10, "skills": [{"name": "C L", "cast_armor": true, "hits": [tap]}]},
		{"id": "c_maybe", "name": "C Maybe", "scene": "res://scenes/slime.tscn", "hp": 10, "cost": 10, "skills": [{"name": "C M", "cast_time": 1, "cast_armor": 1, "hits": [tap]}]},
	]})
	MonsterDB._loaded = true
	_check(MonsterDB.errors.size() == 4 and _reports(MonsterDB.errors, "怪物 'c_minus' 的 attack 的 cast_time 要是一个 > 0 的数(读条几秒): '-1'")
		and _reports(MonsterDB.errors, "怪物 'c_word' 的 skills[0] 的 cast_time 要是一个 > 0 的数(读条几秒): 'soon'")
		and _reports(MonsterDB.errors, "怪物 'c_lonely' 的 skills[0] 的 cast_armor 要和 cast_time 一起写(没有读条的招没有读条期间)")
		and _reports(MonsterDB.errors, "怪物 'c_maybe' 的 skills[0] 的 cast_armor 只能是 true / false(读条期间霸不霸体): '1'"),
		"CAST CONFIG: a monster move's broken cast_time / cast_armor is reported the same way, one line each  %s" % str(MonsterDB.errors))
	_check(MonsterDB.monster("c_minus").attack.cast_time == 0.0 and MonsterDB.monster("c_word").skills[0].attack.cast_time == 0.0
		and MonsterDB.monster("c_lonely").skills[0].attack.cast_armor == -1 and MonsterDB.monster("c_maybe").skills[0].attack.cast_armor == -1,
		"CAST CONFIG: the monster's broken values fall back the same way")
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "CAST CONFIG: the real monster table is back")

# ---------------------------------------------------------------- 读条: 规则
## 读条的规则(任务 70, 和 DNF 的读条技能一样)。帧数都从出招那一帧的后一帧数起(同后摇取消):
## 出招先站着读条——动作没开始、一段判定都没放; 读完了动作从头开始(发 cast_finished), 判定的起止从那一刻算;
## 读条期间挨了有受击反应的一下 / 被上了控制类异常状态(束缚也算, 它本来就让手里的攻击作废)就断(发 cast_broken, 后面的动作和判定都没有了); 死了 / 重生不算打断;
## 霸体的读条不断(这一招自己霸体 / cast_armor: true / 常驻霸体), 写了 cast_armor: false 的常驻霸体 / 物理护盾也罩不住; 顿帧里读条的钟也停;
## 怪物: 出招那一刻就报技能名, 冷却和出手的间隔都加上读条的时间, 攻速压读条, 一张图的怪物读条时往后仰;
## 人物: 按下就开始读条(动不了), MP / 冷却出手那一刻就扣, 读完才真的放出去(发 skill_cast、上增益、得纹章), 读条时间跟着技能跟的那个速度
func _test_cast_rules() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	_use_cast_probes()
	_check(MonsterDB.errors.is_empty(), "CAST RULES: the probe monsters load clean  %s" % str(MonsterDB.errors))
	_pacify(main)
	player.max_hp = 5000
	player.hp = 5000
	var lane := 416.0
	var broken: Array = []
	var finished: Array = []
	battle.cast_broken.connect(func(e: Entity, d: AttackDef) -> void: broken.append([e, d]))
	var hit_def := AttackDef.make({"damage": 5, "hitstop": 0.0, "stun": 0.3, "knockback": 0.0, "launch": 0.0})
	var stun_spec := {"kind": "stun", "time": 1.0}
	var root_spec := {"kind": "root", "time": 1.0}

	# ---- 没写读条的招照旧: 出招就是动作; 这种招被打断不算读条被打断(不发 cast_broken)
	var plain_m := _spawn_monster(main, "slime", Vector2(300.0, 300.0))
	_check(plain_m.start_attack(plain_m.attack) and not plain_m.is_casting() and plain_m.cast_total() == 0.0 and plain_m.cast_left() == 0.0
		and plain_m.cast_progress() == 0.0 and plain_m.state == Entity.State.ATTACK,
		"CAST: a move without cast_time starts its motion at once - no cast, no bar")
	await _step(3)
	_check(plain_m.attack_time > 0.0, "CAST: ...its clock is already running")
	plain_m.take_hit(player, Hitbox.new(player, hit_def))
	_check(broken.is_empty() and plain_m.state == Entity.State.HURT, "CAST: a plain move broken by a hit is not a broken cast - nothing is reported")
	await _step(30)
	plain_m.reset(plain_m.global_position)
	plain_m.start_attack(plain_m.attack)
	await _step(3)
	plain_m.apply_ailment(stun_spec, player)
	_check(broken.is_empty() and plain_m.is_stunned(), "CAST: ...nor is a plain move cancelled by a control ailment")
	plain_m.reset(plain_m.global_position)
	plain_m.queue_free()
	await _step(1)

	# ---- 读条: 站着不动、动作还没开始、一段判定都没放; 读完动作才开始
	var ogre := _spawn_monster(main, "t_chanter", Vector2(700.0, lane))
	var wind: AttackDef = ogre.skills[0]
	var at := ogre.global_position
	ogre.facing = -1
	ogre.cast_finished.connect(func(e: Entity, d: AttackDef) -> void: finished.append([e, d]))
	_check(ogre.start_attack(wind) and ogre.is_casting() and ogre.state == Entity.State.ATTACK and is_equal_approx(ogre.cast_left(), 1.0)
		and is_equal_approx(ogre.cast_total(), 1.0) and ogre.cast_progress() == 0.0 and ogre.attack_time == 0.0 and _strikes_of(ogre).is_empty(),
		"CAST: a move written with cast_time starts as a cast - the attack state with the bar at 0, the motion not begun (its clock reads 0), nothing released")
	var pose := ogre.anim as SpriteAnim
	_check(pose.animation == &"attack" and not pose.is_playing() and pose.sprite.frame == 0,
		"CAST: a visual without a cast action holds the first frame of the move's animation")
	await _step(20)
	_check(ogre.is_casting() and absf(ogre.cast_left() - 2.0 / 3.0) < 0.02 and absf(ogre.cast_progress() - 1.0 / 3.0) < 0.02 and ogre.global_position.distance_to(at) < 0.5
		and ogre.velocity == Vector2.ZERO and ogre.attack_time == 0.0 and _strikes_of(ogre).is_empty() and pose.sprite.frame == 0,
		"CAST: 20 frames into a 1 s cast the monster has not moved, the bar is a third full, the motion has still not begun and the pose is the held first frame")
	var ticks := 0
	while ogre.is_casting() and ticks < 90:
		await _step(1)
		ticks += 1
	_check(ticks >= 37 and ticks <= 42 and not ogre.is_casting() and ogre.state == Entity.State.ATTACK and ogre.attack_time < 0.05 and pose.is_playing()
		and finished == [[ogre, wind]] and broken.is_empty(),
		"CAST: the cast ends after its second - the motion starts from its first frame, the pose plays again, and cast_finished is reported once  [%d more frames]" % ticks)
	var opened := await _until(func() -> bool: return not _strikes_of(ogre).is_empty(), 30)
	_check(opened and ogre.attack_time >= wind.active_from, "CAST: the hit window opens 0.21 s after the motion began - 0.21 s after the cast, not after the move started")
	await _until(func() -> bool: return ogre.state != Entity.State.ATTACK, 90)

	# ---- 读条被打断: 挨了有受击反应的一下 / 被上了控制类异常状态 -> 断, 后面的动作和判定都没有
	finished.clear()
	ogre.start_attack(wind)
	await _step(10)
	var hp0 := ogre.hp
	ogre.take_hit(player, Hitbox.new(player, hit_def))
	_check(broken == [[ogre, wind]] and not ogre.is_casting() and ogre.cast_left() == 0.0 and ogre.cast_progress() == 0.0 and ogre.state == Entity.State.HURT
		and ogre.attack_def == null and ogre.hp < hp0,
		"CAST: a hit with a hurt reaction during the cast breaks it - cast_broken is reported, the move is gone, the hit still hurts")
	await _step(90)
	_check(finished.is_empty() and _strikes_of(ogre).is_empty() and ogre.state == Entity.State.IDLE,
		"CAST: nothing more comes of a broken move - no cast_finished and no hit, ever")
	ogre.start_attack(wind)
	await _step(10)
	_check(ogre.apply_ailment(stun_spec, player) and broken.size() == 2 and not ogre.is_casting() and ogre.is_stunned() and ogre.attack_def == null,
		"CAST: a control ailment landing during the cast stuns the caster and breaks the cast on the spot")
	await _until(func() -> bool: return not ogre.is_stunned(), 120)
	await _step(90)
	_check(finished.is_empty(), "CAST: the stunned caster's move is gone too")
	finished.clear()
	broken.clear()
	ogre.start_attack(wind)
	await _step(10)
	_check(ogre.apply_ailment(root_spec, player) and ogre.is_rooted() and broken == [[ogre, wind]] and not ogre.is_casting() and ogre.state == Entity.State.IDLE,
		"CAST: being rooted during the cast breaks it as well - a root has always cancelled the attack in hand")
	ogre.cure_ailments("root")

	# ---- 死了 / 重生作废的不算打断
	broken.clear()
	ogre.start_attack(wind)
	await _step(5)
	ogre.reset(at)
	_check(broken.is_empty() and not ogre.is_casting() and ogre.state == Entity.State.IDLE, "CAST: a respawn cancels the cast without reporting it as broken")
	ogre.start_attack(wind)
	await _step(5)
	ogre.die()
	_check(broken.is_empty() and ogre.is_dead() and not ogre.is_casting(), "CAST: dying mid-cast is not a broken cast either")

	# ---- 霸体的读条打不断: 这一招自己霸体 / 写了 cast_armor: true / 常驻霸体的怪。顿帧里读条的钟也停、定格的姿势还按着
	await _clear_field(main)
	var plate := _spawn_monster(main, "t_chanter", Vector2(700.0, lane))
	var plate_wind: AttackDef = plate.skills[1]
	plate.cast_finished.connect(func(e: Entity, d: AttackDef) -> void: finished.append([e, d]))
	finished.clear()
	broken.clear()
	plate.start_attack(plate_wind)
	await _step(10)
	plate.take_hit(player, Hitbox.new(player, hit_def))
	_check(plate.is_casting() and plate.state == Entity.State.ATTACK and plate.has_super_armor() and plate.hitstop == 0.0 and broken.is_empty(),
		"CAST: a hit does not break the cast of an armoured move - super armour holds through the bar, and as ever an armoured hit only costs HP")
	# 顿帧: 打出这一下的人挨的(它先前放出去的持续区域 / 召唤物这时候打中了谁, 见 BattleSpace)。读条的钟跟着停, 定格的姿势顿帧完了还按着
	plate.apply_hitstop(0.1)
	var left := plate.cast_left()
	await _step(3)
	_check(absf(plate.cast_left() - left) < 0.001 and plate.hitstop > 0.0, "CAST: the cast's clock stands still during the hitstop")
	var stopped := await _until(func() -> bool: return plate.hitstop <= 0.0, 20)
	await _step(3)
	var pose2 := plate.anim as SpriteAnim
	_check(stopped and plate.is_casting() and plate.cast_left() < left and not pose2.is_playing() and pose2.sprite.frame == 0,
		"CAST: once the hitstop is over the bar goes on from where it stood, the pose still held")
	await _until(func() -> bool: return not plate.is_casting(), 120)
	_check(finished == [[plate, plate_wind]] and broken.is_empty(), "CAST: ...and the armoured move still goes off when the bar is full")
	plate.reset(plate.global_position)
	finished.clear()
	plate.start_attack(plate_wind)
	await _step(5)
	_check(not plate.apply_ailment(stun_spec, player) and plate.is_casting() and not plate.is_stunned(), "CAST: a control ailment cannot land on an armoured cast")
	plate.reset(plate.global_position)
	var guarded: AttackDef = plate.skills[2]
	finished.clear()
	broken.clear()
	plate.start_attack(guarded)
	await _step(10)
	_check(plate.has_super_armor() and not guarded.super_armor, "CAST: cast_armor: true makes the bar armoured although the move itself is not")
	plate.take_hit(player, Hitbox.new(player, hit_def))
	_check(plate.is_casting() and plate.state == Entity.State.ATTACK and broken.is_empty(), "CAST: ...so the hit does not break it")
	plate.reset(plate.global_position)

	# ---- 常驻霸体的怪: 普通的读条打不断; 写了 cast_armor: false 的读条打得断(挨打 / 被上控制), 物理护盾的霸体也罩不住它
	var lord := _spawn_monster(main, "t_chant_lord", Vector2(700.0, lane))
	var hard: AttackDef = lord.skills[0]
	var crack: AttackDef = lord.skills[1]
	lord.start_attack(hard)
	await _step(10)
	lord.take_hit(player, Hitbox.new(player, hit_def))
	_check(lord.is_casting() and lord.state == Entity.State.ATTACK and broken.is_empty(), "CAST: a monster in permanent super armour casts through hits")
	lord.reset(lord.global_position)
	lord.start_attack(crack)
	await _step(10)
	_check(not lord.has_super_armor() and lord.apply_ailment(stun_spec, player) and broken == [[lord, crack]] and lord.is_stunned() and not lord.is_casting(),
		"CAST: cast_armor: false opens the bar of even a permanently armoured boss - a stun lands and breaks the cast")
	await _until(func() -> bool: return not lord.is_stunned(), 120)
	lord.reset(lord.global_position)
	broken.clear()
	lord.start_attack(crack)
	await _step(10)
	lord.take_hit(player, Hitbox.new(player, hit_def))
	_check(broken == [[lord, crack]] and lord.state == Entity.State.HURT and not lord.is_casting(), "CAST: ...and a hit with a hurt reaction breaks it too")
	lord.reset(lord.global_position)
	lord.gain_shield(CharacterDB.Shield.PHYSICAL, -1.0, 100)
	broken.clear()
	lord.start_attack(crack)
	await _step(10)
	var lord_hp := lord.hp
	lord.take_hit(player, Hitbox.new(player, hit_def))
	_check(lord.hp == lord_hp and broken == [[lord, crack]] and not lord.is_casting(),
		"CAST: a physical shield's armour does not cover a cast that says cast_armor: false - the hit is swallowed by the shield, the cast still breaks")
	lord.shields.clear()
	lord.reset(lord.global_position)

	# ---- 攻速: 怪物的读条时间跟着攻速压(中了霜冻读得慢); 压的是自己的一份, 表里那份不动
	lord.attack_speed = 0.5
	var slow: AttackDef = lord._timed(hard)
	_check(hard.cast_time == 1.0 and is_equal_approx(slow.cast_time, 2.0) and is_equal_approx(slow.duration, 1.2) and slow.cast_armor == -1,
		"CAST: the monster's attack speed squeezes the cast with the rest of the timeline (half speed: 1 s of casting takes 2 s) without touching the table's copy")
	lord.attack_speed = 1.0

	# ---- 怪物真的出招(AI): 读条开始的那一刻就报技能名(头顶飘)、冷却和两次出手的间隔都加上读条的时间; 普攻的读条不算技能
	await _clear_field(main)
	var chanter := _spawn_monster(main, "t_chanter", Vector2(640.0, lane))
	var casts: Array = []
	battle.monster_skill.connect(func(m: Monster, s: MonsterDef.Skill) -> void: casts.append([m, s.display_name]))
	player.reset(_at(main, Vector2(600.0, lane)))
	chanter.attack_range = 0.0   # 普攻够不着了: 能出的只有技能
	chanter._skill_cooldowns = PackedFloat32Array([0.0, 99.0, 99.0, 99.0])
	chanter.velocity = Vector2(200.0, 0.0)   # 出手前还带着走路的速度
	var cx := chanter.global_position
	chanter.ai_enabled = true
	await _step(1)
	_check(chanter.is_casting() and chanter.velocity == Vector2.ZERO and chanter.global_position == cx and chanter.casting_skill() == chanter.def.skills[0]
		and casts == [[chanter, "T Wind-Up"]] and _floating(main, "T Wind-Up")
		and absf(chanter._skill_cooldowns[0] - 6.6) < 0.02 and absf(chanter._cooldown - (chanter.attack_cooldown + 1.6)) < 0.02,
		"MONSTER CAST: the AI starts a cast-time skill - the name floats at the moment the cast begins, and both the skill's cooldown and the gap between moves start with the cast's second added")
	chanter.ai_enabled = false
	await _until(func() -> bool: return not chanter.is_casting(), 120)
	_check(chanter.state == Entity.State.ATTACK and chanter.casting_skill() == null, "MONSTER CAST: once the cast is over the move itself is on, and nothing is called a cast any more")
	await _until(func() -> bool: return chanter.state != Entity.State.ATTACK, 120)
	chanter._cooldown = 0.0
	chanter._skill_cooldowns.fill(99.0)
	chanter.attack_range = 300.0
	casts.clear()
	chanter.ai_enabled = true
	await _step(1)
	_check(chanter.is_casting() and is_equal_approx(chanter.attack_def.cast_time, 0.6) and chanter.casting_skill() == null and casts.is_empty(),
		"MONSTER CAST: a basic attack written with cast_time casts too - 0.6 s - but it is not a skill: nothing is announced")
	chanter.ai_enabled = false
	await _until(func() -> bool: return chanter.state != Entity.State.ATTACK, 120)
	chanter.attack_speed = 0.5
	chanter._cooldown = 0.0
	chanter.ai_enabled = true
	await _step(1)
	_check(chanter.is_casting() and is_equal_approx(chanter.attack_def.cast_time, 1.2), "MONSTER CAST: at half attack speed the AI's cast is twice as long")
	chanter.ai_enabled = false
	await _until(func() -> bool: return chanter.state != Entity.State.ATTACK, 150)
	chanter._cooldown = 0.0
	chanter._skill_cooldowns = PackedFloat32Array([0.0, 99.0, 99.0, 99.0])
	chanter.attack_range = 0.0
	chanter.ai_enabled = true
	await _step(1)
	_check(chanter.is_casting() and is_equal_approx(chanter.attack_def.cast_time, 2.0) and chanter.casting_skill() == chanter.def.skills[0],
		"MONSTER CAST: a skill cast at half speed (the move on hand is a squeezed copy) is still named on the bar")
	chanter.ai_enabled = false
	await _until(func() -> bool: return chanter.state != Entity.State.ATTACK, 200)

	# ---- 读条的姿势: 一张图的怪物是程序动出来的(往后仰着蓄力, 走完正好是读完的那一刻; 攻速慢的时候条长了、动画也慢, 还是正好走完)
	await _clear_field(main)
	var moth := _spawn_monster(main, "t_pic_chanter", Vector2(700.0, lane))
	var moth_wind: AttackDef = moth.skills[0]
	moth.start_attack(moth_wind)
	var pic := moth.anim as PictureAnim
	_check(pic.animation == &"cast" and pic.is_playing() and is_equal_approx(pic.length("cast"), 1.0) and pic.progress() == 0.0 and pic.pose.rotation == 0.0,
		"CAST POSE: a picture's monster plays a cast action while the bar runs - as long as the cast")
	await _until(func() -> bool: return pic.progress() >= 0.5, 90)
	_check(moth.is_casting() and pic.pose.rotation < -deg_to_rad(7.0) and pic.pose.scale.x > 1.0 and pic.pose.scale.y < 1.0,
		"CAST POSE: half-way the picture leans back and crouches a little, charging")
	var late := await _until(func() -> bool: return pic.progress() >= 0.9, 90)
	_check(late and moth.is_casting() and pic.pose.rotation < -deg_to_rad(13.5) and absf(pic.progress() - moth.cast_progress()) < 0.02,
		"CAST POSE: the pose and the bar run together - nine tenths of the way it leans almost all the way back")
	await _until(func() -> bool: return not moth.is_casting(), 30)
	_check(pic.animation == &"attack", "CAST POSE: the move's animation starts when the cast ends")
	await _until(func() -> bool: return moth.state != Entity.State.ATTACK, 120)
	moth.attack_speed = 0.5
	moth.start_attack(moth._timed(moth_wind))
	_check(is_equal_approx(moth.cast_total(), 2.0) and is_equal_approx(pic.length("cast"), 1.0),
		"CAST POSE: at half attack speed the cast is 2 s and the cast action plays at half speed - it still ends with the bar")
	var waited := 0
	while pic.progress() < 0.5 and waited < 120:
		await _step(1)
		waited += 1
	_check(moth.is_casting() and waited > 50 and absf(moth.cast_progress() - 0.5) < 0.04 and pic.pose.rotation < -deg_to_rad(7.0),
		"CAST POSE: ...half-way through the slowed cast (after a whole second) the pose is half-way too  [%d frames]" % waited)
	await _until(func() -> bool: return not moth.is_casting(), 90)

	# ---- 画面里有 cast 这个动作的(骨架 / 精灵图里做了的)播它, 读完了动作才从头播
	var ghost := Entity.new()
	_room(main).world.add_child(ghost)
	var fake := CastAnim.new()
	ghost.anim = fake
	ghost.start_attack(AttackDef.make({"cast_time": 0.25, "duration": 0.3}))
	_check(fake.animation == &"cast" and fake.is_playing() and fake.restarted and not ghost.anim.is_paused() and is_equal_approx(ghost.cast_total(), 0.25),
		"CAST POSE: a visual that has a cast action plays it during the bar - a short cast stays short (0.25 s)")
	await _until(func() -> bool: return not ghost.is_casting(), 60)
	_check(fake.animation == &"attack" and fake.restarted, "CAST POSE: ...and the move itself starts from its head once the cast is over")
	ghost.queue_free()

	# ---- 人物的读条技能: 按下去就开始读条(动不了、后摇取消管不着、再按技能没反应), MP 和冷却出手那一刻就扣; 读完才真的放出去(发 skill_cast)
	await _clear_field(main)
	_use_cast_skills()
	_check(SkillDB.errors.is_empty(), "CAST RULES: the probe skills load clean  %s" % str(SkillDB.errors))
	player.reset(_at(main, Vector2(400.0, lane)))
	var book := player.skills
	book.add_sp(1000)
	var slots := ["v_chant", "v_hymn", "v_plate_chant", "v_soft_hymn", "war_cry", "rising_slash"]
	for i in slots.size():
		book.learn(slots[i], player.level)
		book.set_slot(i, slots[i])
	player.mp_regen = 0.0   # 学技能会刷新能力(回复量算回来): 关自然回复放在它后面
	var went: Array = []
	player.skill_cast.connect(func(def: SkillDef, _rank: int, _healed: int) -> void: went.append(def.id))
	player.cast_finished.connect(func(_e: Entity, d: AttackDef) -> void: finished.append(d))
	finished.clear()
	broken.clear()
	var chant_def := SkillDB.skill("v_chant")
	var hymn_def := SkillDB.skill("v_hymn")
	var pp := player.anim as SpriteAnim
	var mp0 := float(player.max_mp)
	player.mp = mp0
	_check(player.try_cast(0) and player.is_casting() and is_equal_approx(player.cast_left(), 1.0) and is_equal_approx(player.mp, mp0 - 10.0)
		and book.cooldown_left("v_chant") > 5.9 and went.is_empty() and player.state == Entity.State.ATTACK and not pp.is_playing() and pp.animation == &"attack",
		"PLAYER CAST: pressing a cast-time skill starts the bar at once - MP is paid and the cooldown starts, but the skill has not gone off; the pose is the held first frame of its motion")
	var px := player.global_position.x
	Input.action_press("move_right")
	await _step(20)
	_check(player.is_casting() and absf(player.global_position.x - px) < 0.5 and went.is_empty() and is_equal_approx(player.mp, mp0 - 10.0)
		and not player.try_cast(1) and book.cooldown_left("v_hymn") == 0.0,
		"PLAYER CAST: holding a direction neither moves the caster nor cuts the cast short, and another skill key does nothing while the bar runs")
	await _until(func() -> bool: return not player.is_casting(), 90)
	_check(went == ["v_chant"] and finished.size() == 1 and player.state == Entity.State.ATTACK and pp.is_playing(),
		"PLAYER CAST: when the bar is full the skill goes off - skill_cast fires once and the motion plays")
	Input.action_release("move_right")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)

	# ---- 被打断了: 技能不放出来, MP 和冷却照扣
	var foe := _spawn_monster(main, "t_chanter", Vector2(1000.0, 380.0))   # 挨的那一下的来源(AI 关着, 不参战)
	player.reset(_at(main, Vector2(400.0, lane)))
	player.mp_regen = 0.0
	book.reset_cooldowns()
	player.mp = mp0
	went.clear()
	finished.clear()
	broken.clear()
	player.try_cast(0)
	await _step(10)
	player.take_hit(foe, Hitbox.new(foe, hit_def))
	_check(broken.size() == 1 and broken[0][0] == player and not player.is_casting() and player.state == Entity.State.HURT and went.is_empty()
		and is_equal_approx(player.mp, mp0 - 10.0) and book.cooldown_left("v_chant") > 3.0,
		"PLAYER CAST: a hit during the bar breaks the cast - cast_broken is reported for the player, the skill never goes off, and the MP and the cooldown stay spent")
	await _step(120)
	_check(went.is_empty() and finished.is_empty(), "PLAYER CAST: nothing comes of the broken skill afterwards")

	# ---- 增益技能: 读条期间还没上、没回血; 读完才上; 打断了就永远不上
	var half := player.max_hp * 0.5
	player.reset(_at(main, Vector2(400.0, lane)))
	player.mp_regen = 0.0
	book.reset_cooldowns()
	player.hp = half
	player.mp = mp0
	went.clear()
	finished.clear()
	broken.clear()
	_check(player.try_cast(1) and player.is_casting() and player.buffs().is_empty() and player.hp == half,
		"PLAYER CAST: a cast-time buff is not on and has not healed while the bar runs")
	await _until(func() -> bool: return not player.is_casting(), 90)
	_check(went == ["v_hymn"] and player.buffs().has("v_hymn") and is_equal_approx(player.hp - half, roundf(player.max_hp * 0.2)),
		"PLAYER CAST: the buff lands and heals when the bar is full")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	player._tick_buffs(11.0)   # 重生不丢增益: 让上一首到期
	player.reset(_at(main, Vector2(400.0, lane)))
	player.mp_regen = 0.0
	book.reset_cooldowns()
	player.hp = half
	player.mp = mp0
	went.clear()
	broken.clear()
	player.try_cast(1)
	await _step(10)
	var hp_b := player.hp
	player.take_hit(foe, Hitbox.new(foe, hit_def))
	_check(not player.is_casting() and player.buffs().is_empty() and player.hp < hp_b and player.hp >= hp_b - 10.0 and went.is_empty() and broken.size() == 1,
		"PLAYER CAST: a buff whose cast is broken never lands and never heals - only the hit is felt")
	await _step(120)
	_check(went.is_empty() and player.buffs().is_empty() and player.hp <= hp_b, "PLAYER CAST: ...and it does not land later either")

	# ---- 霸体的读条技能: 挨打不断; 写了 cast_armor: false 的读条期间不霸体——哪怕技能自己霸体、身上还挂着霸体的增益
	player.reset(_at(main, Vector2(400.0, lane)))
	player.mp_regen = 0.0
	book.reset_cooldowns()
	player.mp = mp0
	broken.clear()
	player.try_cast(2)
	await _step(10)
	player.take_hit(foe, Hitbox.new(foe, hit_def))
	_check(player.is_casting() and player.state == Entity.State.ATTACK and broken.is_empty() and player.has_super_armor(),
		"PLAYER CAST: an armoured cast-time skill casts through hits - super armour holds for the whole bar")
	await _until(func() -> bool: return not player.is_casting(), 90)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	player.reset(_at(main, Vector2(400.0, lane)))
	player.mp_regen = 0.0
	book.reset_cooldowns()
	player.mp = mp0
	player.try_cast(4)   # 战吼: 带霸体的增益
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	_check(player.has_super_armor() and not player.is_casting(), "PLAYER CAST: for a start the player is armoured by a buff")
	book.reset_cooldowns()
	player.mp = mp0
	broken.clear()
	var sx := player.global_position.x
	_check(player.try_cast(3) and player.is_casting() and not player.has_super_armor(),
		"PLAYER CAST: cast_armor: false takes the armour off the bar even though the skill says armor and an armour buff is on")
	await _step(5)
	Input.action_press("move_right")   # 这个技能的取消点是 0: 读条没完, 按着方向也取消不了
	await _step(20)
	_check(player.is_casting() and absf(player.global_position.x - sx) < 0.5 and not player.has_super_armor(),
		"PLAYER CAST: a cast-time skill whose cancel point is 0 cannot be cut short by a direction while the bar runs - its motion has not begun")
	Input.action_release("move_right")
	await _step(5)
	player.take_hit(foe, Hitbox.new(foe, hit_def))
	_check(not player.is_casting() and broken.size() == 1 and player.state == Entity.State.HURT and player.has_super_armor(),
		"PLAYER CAST: ...so the hit breaks it; once the cast is over the buff's armour is back")
	player._tick_buffs(11.0)   # 战吼到期

	# ---- 速度: 读条时间跟着这个技能跟的那个速度(写了 speed: cast 的跟施放速度, 别的跟攻速), 条按这个长走
	player.reset(_at(main, Vector2(400.0, lane)))
	player.mp_regen = 0.0
	book.reset_cooldowns()
	player.mp = mp0
	player.cast_speed = 1.6
	player.attack_speed = 1.25
	var rising := SkillDB.skill("rising_slash")
	_check(is_equal_approx(player.cast_time(chant_def), 0.625) and is_equal_approx(player.cast_time(hymn_def), 0.8) and player.cast_time(rising) == 0.0,
		"PLAYER CAST: the bar's length is the table's cast_time divided by the speed the skill follows - the cast speed for one written speed: cast, the attack speed for the rest")
	went.clear()
	player.try_cast(0)
	_check(player.is_casting() and is_equal_approx(player.cast_total(), 0.625) and is_equal_approx(player.mp, mp0 - 10.0), "PLAYER CAST: the bar that runs is that long")
	var short_left := player.cast_left()
	await _step(10)
	_check(absf(player.cast_left() - (short_left - 10.0 / 60.0)) < 0.02, "PLAYER CAST: ...and it runs down in real time")
	await _until(func() -> bool: return not player.is_casting(), 90)
	_check(went == ["v_chant"], "PLAYER CAST: the skill goes off at the end of the shortened bar")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	book.reset_cooldowns()
	player.mp = mp0
	player.try_cast(1)
	_check(player.is_casting() and is_equal_approx(player.cast_total(), 0.8), "PLAYER CAST: a buff's bar follows the attack speed (1 s at 1.25x = 0.8 s)")
	await _until(func() -> bool: return not player.is_casting(), 90)
	_check(went == ["v_chant", "v_hymn"], "PLAYER CAST: ...and the buff goes off at its end")
	player.cast_speed = 1.0
	player.attack_speed = 1.0
	await _drop(main)

	# ---- 带属性的读条技能: 纹章也是读完才得(女巫师)
	var witch_main := await _spawn_sorceress()
	var witch := _player(witch_main)
	_pacify(witch_main)
	witch.skills.add_sp(200)
	witch.skills.learn("v_chant", witch.level)
	witch.skills.set_slot(0, "v_chant")
	witch.mp = float(witch.max_mp)
	witch.mp_regen = 0.0
	_check(witch.try_cast(0) and witch.is_casting() and witch.sigil_count() == 0,
		"PLAYER CAST: a cast-time spell with an element earns its sigil when it goes off - none while the bar runs")
	await _until(func() -> bool: return not witch.is_casting(), 90)
	_check(witch.sigil_count() == 1, "PLAYER CAST: ...and one Fire sigil once it has gone off")
	await _drop(witch_main)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty(), "CAST RULES: the real tables are back")

# ---------------------------------------------------------------- 读条: 界面
## 施法条(和 DNF 顶上的"某某 正在施放 某技能"一样): 人物在读条、这个房间里有精英 / Boss 在读条时挂在屏幕上方——名字 / is casting / 技能名 + 进度;
## 人物优先、再 Boss、再精英; 普通怪的不报; 被打断的报一声(Cast interrupted, 停在断的那一刻, 留 1.2 秒); 读条期间霸体的描金边;
## 摆的位置不压面板; 被开着的窗口压到 / 面板收起来的时候不显示; 技能提示框的施放时间一行; 状态面板的姿势一行; 中文
func _test_cast_ui() -> void:
	_use_cast_skills()
	_use_cast_probes()
	var main := await _spawn_main()
	var player := _player(main)
	var hud: CanvasLayer = main.get_node("HUD")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var battle: BattleSpace = main.get_node("Battle")
	var bar: Control = hud.cast_bar()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty() and bar != null and not bar.visible and bar.caster == null and bar.text() == "" and bar.phrase() == "is casting",
		"CAST UI: there is one cast bar, hidden while nobody is casting")
	_pacify(main)
	player.max_hp = 5000
	player.hp = 5000
	var lane := 416.0
	var hit_def := AttackDef.make({"damage": 5, "hitstop": 0.0, "stun": 0.3, "knockback": 0.0, "launch": 0.0})
	var book := player.skills
	book.add_sp(1000)
	var slots := ["v_chant", "v_hymn", "v_plate_chant", "v_soft_hymn", "war_cry", "rising_slash"]
	for i in slots.size():
		book.learn(slots[i], player.level)
		book.set_slot(i, slots[i])
	player.mp_regen = 0.0
	var clear_of_panels := func() -> bool:
		var r: Rect2 = bar.get_global_rect()
		if bar.get_global_rect().intersects(hud._help.get_global_rect()):
			return false
		for panel in [hud._status, hud._town_panel]:
			if panel.visible and r.intersects(panel.get_global_rect()):
				return false
		if hud._banner.modulate.a > 0.0 and r.intersects(hud._banner.get_global_rect()):
			return false
		return r.position.x >= 0.0 and r.position.y >= 0.0 and r.end.x <= 1280.0 and r.end.y <= 720.0
	await _mouse_move(Vector2(-200.0, -200.0))

	# ---- 人物在读条: 名字(不翻译) + is casting + 技能名, 条按读的进度走; 摆在屏幕里、不压着两边的面板
	var who: String = hud.player_name()
	player.mp = float(player.max_mp)
	hud.show_banner("Test Room", Color.WHITE, 8.0)   # 横幅挂着的时候也不压它
	player.try_cast(0)
	await _step(12)
	var mid: float = bar.progress
	_check(bar.visible and bar.caster == player and bar.text() == "%s  is casting  V Chant" % who and bar.skill == "V Chant" and bar.color == UiKit.MP_COLOR
		and not bar.broken and not bar.armored and mid > 0.1 and mid < 0.3 and absf(mid - player.cast_progress()) < 0.03 and clear_of_panels.call() and not bar.get_global_rect().intersects(hud._combo.get_global_rect()),
		"CAST UI: the player casting shows the bar - name, is casting, the skill's name - a quarter full a moment into the cast, placed inside the screen over neither panel nor the combo readout  [%.2f]" % mid)
	await _step(30)
	_check(bar.progress > mid + 0.3 and bar.progress <= 1.0 and absf(bar.progress - player.cast_progress()) < 0.03, "CAST UI: the bar fills as the cast goes on")
	_check(_hud_label(main, "height").ends_with("(casting)"), "CAST UI: the status panel's stance line says (casting) while the bar runs")
	await _until(func() -> bool: return not player.is_casting(), 90)
	await _step(2)
	_check(not bar.visible and not _hud_label(main, "height").ends_with("(casting)"), "CAST UI: the cast over, the bar goes and the stance line is back to normal")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)

	# ---- 被打断了: 同一条位置上报一声——名字 + Cast interrupted(红字), 条停在断的那一刻(灰的), 留 1.2 秒; 这期间又有谁读条就换成那一条
	var foe := _spawn_monster(main, "t_chanter", Vector2(1000.0, 380.0))   # 挨的那一下的来源(AI 关着)
	player.mp = float(player.max_mp)
	book.reset_cooldowns()
	player.try_cast(0)
	await _step(30)
	player.take_hit(foe, Hitbox.new(foe, hit_def))
	await _step(2)
	var froze: float = bar.progress
	_check(bar.visible and bar.broken and bar.caster == player and bar.text() == "%s  Cast interrupted" % who and bar.phrase() == "Cast interrupted" and froze > 0.3 and froze < 0.6,
		"CAST UI: a broken cast is reported in the same place - the name and Cast interrupted, the bar stopped where it broke  [%.2f]" % froze)
	await _step(40)
	_check(bar.visible and bar.broken and bar.progress == froze, "CAST UI: the report stays a while with the bar frozen")
	await _step(50)
	_check(not bar.visible and bar.caster == null, "CAST UI: ...for 1.2 s, then the bar goes")
	player.mp = float(player.max_mp)
	book.reset_cooldowns()
	player.try_cast(0)
	await _step(30)
	player.take_hit(foe, Hitbox.new(foe, hit_def))
	await _step(2)
	var was_broken: bool = bar.broken
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 60)   # 硬直过了(报信还留着)
	player.mp = float(player.max_mp)
	book.reset_cooldowns()
	player.try_cast(0)
	await _step(12)
	_check(was_broken and not bar.broken and bar.caster == player and bar.text() == "%s  is casting  V Chant" % who and bar.progress < 0.3,
		"CAST UI: a new cast takes the bar back from the report at once")
	await _until(func() -> bool: return not player.is_casting(), 90)
	await _step(2)
	_check(not bar.visible, "CAST UI: ...and when that cast is over the old report does not come back")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)

	# ---- 怪物: 精英 / Boss 的读条挂在条上(名字 = 头顶的那个, 精英绿 / Boss 橙), 出的是普攻写"普通攻击"; 普通怪的读条只有姿势
	var elite := _spawn_monster(main, "t_chanter", Vector2(900.0, lane))
	elite.rank = Monster.Rank.ELITE
	var wind: AttackDef = elite.skills[0]
	elite.start_attack(wind)
	await _step(6)
	_check(bar.visible and bar.caster == elite and bar.text() == "T Chanter  is casting  T Wind-Up" and bar.skill == "T Wind-Up"
		and bar.color == MonsterTag.rank_color(Monster.Rank.ELITE) and not bar.armored and absf(bar.progress - elite.cast_progress()) < 0.03,
		"CAST UI: an elite's cast is on the bar - its name, is casting and the move's name, in the elite colour")
	elite.reset(elite.global_position)
	elite.start_attack(elite.attack)
	await _step(6)
	_check(bar.caster == elite and bar.text() == "T Chanter  is casting  its attack", "CAST UI: a basic attack with a cast names no skill - the bar says its attack")
	elite.reset(elite.global_position)
	var normal := _spawn_monster(main, "t_chanter", Vector2(1000.0, 300.0))
	normal.start_attack(normal.skills[0])
	await _step(6)
	_check(normal.is_casting() and not bar.visible and bar.caster == null, "CAST UI: a normal monster's cast gets no bar - only the pose")
	normal.reset(normal.global_position)
	var plate_m := _spawn_monster(main, "t_chanter", Vector2(700.0, 300.0))
	plate_m.rank = Monster.Rank.ELITE
	plate_m.start_attack(plate_m.skills[1])
	await _step(6)
	_check(bar.caster == plate_m and bar.armored, "CAST UI: an armoured cast is marked - gold edge on the bar")
	plate_m.reset(plate_m.global_position)
	var boss := _spawn_monster(main, "t_chant_lord", Vector2(800.0, 360.0))
	boss.rank = Monster.Rank.BOSS
	var elite2 := _spawn_monster(main, "t_chanter", Vector2(950.0, 480.0))
	elite2.rank = Monster.Rank.ELITE
	elite.reset(elite.global_position)
	elite.start_attack(wind)   # 先登记的那只精英
	elite2.start_attack(elite2.skills[0])
	boss.start_attack(boss.skills[0])
	await _step(6)
	_check(bar.caster == boss and bar.text() == "T Chant Lord  is casting  T Hard Wind-Up" and bar.color == MonsterTag.rank_color(Monster.Rank.BOSS) and bar.armored
		and elite.is_casting() and elite2.is_casting(),
		"CAST UI: with elites and a boss all casting the bar follows the boss, registered before them or after")
	boss.reset(boss.global_position)
	await _step(2)
	_check(bar.caster != boss and bar.caster != null and bar.color == MonsterTag.rank_color(Monster.Rank.ELITE), "CAST UI: the boss done, an elite that is still casting gets the bar")
	elite.reset(elite.global_position)
	elite2.reset(elite2.global_position)
	player.cast_speed = 2.0   # 人物的读条缩成 0.5 秒
	player.mp = float(player.max_mp)
	book.reset_cooldowns()
	player.try_cast(0)
	await _step(6)
	boss.start_attack(boss.skills[0])   # 人物读到一半时 Boss 开始读条
	await _step(6)
	_check(bar.caster == player and boss.is_casting(), "CAST UI: ...but the player's own cast comes first")
	await _until(func() -> bool: return not player.is_casting(), 90)
	await _step(1)
	_check(bar.caster == boss and boss.is_casting(), "CAST UI: the player's cast over, the bar goes to the boss that is still casting")
	player.cast_speed = 1.0
	boss.reset(boss.global_position)
	boss.start_attack(boss.skills[1])
	await _step(6)
	_check(bar.caster == boss and not bar.armored, "CAST UI: the boss's cast written cast_armor: false is not marked armoured")
	boss.reset(boss.global_position)
	elite2.reset(elite2.global_position)
	elite2.start_attack(elite2.skills[0])
	await _step(6)
	var shown2 := bar.visible
	elite2.arena = null   # 不在人物这个房间里的
	await _step(2)
	_check(shown2 and elite2.is_casting() and not bar.visible, "CAST UI: a caster that is not in the player's room is not on the bar")
	elite2.arena = player.arena
	elite2.reset(elite2.global_position)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	# 精英的读条被打断: 也报一声(普通怪的不报)
	elite.start_attack(wind)
	await _step(30)
	elite.take_hit(player, Hitbox.new(player, hit_def))
	await _step(2)
	_check(bar.visible and bar.broken and bar.caster == elite and bar.text() == "T Chanter  Cast interrupted" and bar.color == MonsterTag.rank_color(Monster.Rank.ELITE),
		"CAST UI: an elite's broken cast is reported too - its name and the colour")
	await _step(80)
	normal.start_attack(normal.skills[0])
	await _step(10)
	normal.take_hit(player, Hitbox.new(player, hit_def))
	await _step(2)
	_check(not bar.visible, "CAST UI: a normal monster's broken cast is not reported")
	normal.reset(normal.global_position)

	# ---- 面板收起来(截图 / 真正玩的时候关着) / 被开着的窗口压到: 不显示
	elite.start_attack(wind)
	await _step(6)
	var shown := bar.visible
	hud.set_panels_hidden(true)
	await _step(2)
	_check(shown and bar.visible and elite.is_casting() and bar.get_global_rect().position.is_equal_approx(Vector2(440.0, 16.0)),
		"CAST UI: with every panel stowed (as the capture script does for the real-play look) the cast bar stays - dead centre at the top")
	hud.set_panels_hidden(false)
	await _step(2)
	_check(bar.visible and not bar.get_global_rect().position.is_equal_approx(Vector2(440.0, 16.0)), "CAST UI: ...and back under the panels with them")
	# ---- 两边的面板都没有的时候(真正玩的时候: 没有说明面板、状态面板关着、没有追踪的任务): 正中, 顶在屏幕上沿(和 DNF 一样)
	Game.dev_mode = false
	hud._status_wanted = false
	await _step(2)
	_check(bar.visible and not hud._help.is_visible_in_tree() and not hud._status.is_visible_in_tree()
		and bar.get_global_rect().position.is_equal_approx(Vector2(440.0, 16.0)),
		"CAST UI: with neither panel on the bar sits centred at the very top of the screen, as in DNF  [%s]" % str(bar.get_global_rect()))
	Game.dev_mode = true
	hud._status_wanted = true
	await _step(2)
	_check(bar.visible and not bar.get_global_rect().position.is_equal_approx(Vector2(440.0, 16.0)), "CAST UI: the panels back, the bar goes back below the help panel")
	var rect: Rect2 = bar.get_global_rect()
	await _press("toggle_skills")
	await _step(6)
	var covers := false
	for r in UiWindow.open_rects():
		covers = covers or rect.intersects(r)
	_check(bar.visible == (not covers), "CAST UI: a window over the bar hides it (the skill window %s)" % ("covers it here" if covers else "misses it here"))
	await _press("ui_cancel")
	await _step(6)
	_check(bar.visible, "CAST UI: the window closed, the bar is back")

	# ---- 技能提示框的施放时间: 读条时间(跟着速度变了的话括号里是技能表的数——短了绿、长了红); 没有读条的技能没有这一行
	await _press("toggle_skills")
	await _step(6)
	var center := func(i: int) -> Vector2: return skills_ui.bar_slot(i).get_global_rect().get_center()
	await _mouse_move(center.call(0))
	_check(_tooltip_rows(skills_ui).get("Cast Time") == "1.0 s", "CAST UI: the tooltip of a cast-time skill has a Cast Time line")
	await _mouse_move(center.call(5))
	_check(not _tooltip_rows(skills_ui).has("Cast Time"), "CAST UI: a skill without a cast has no such line")
	player.cast_speed = 2.0
	await _mouse_move(Vector2(-200.0, -200.0))
	await _mouse_move(center.call(0))
	_check(_tooltip_rows(skills_ui).get("Cast Time") == "0.5 s  (1.0 s)" and _tooltip_color(skills_ui, "Cast Time") == UiKit.GOOD,
		"CAST UI: with cast speed 20 the line reads 0.5 s with the table's 1.0 s in brackets, in green")
	await _mouse_move(center.call(1))
	_check(_tooltip_rows(skills_ui).get("Cast Time") == "1.0 s", "CAST UI: a skill that follows the attack speed is not moved by the cast speed")
	player.cast_speed = 0.5
	await _mouse_move(Vector2(-200.0, -200.0))
	await _mouse_move(center.call(0))
	_check(_tooltip_rows(skills_ui).get("Cast Time") == "2.0 s  (1.0 s)" and _tooltip_color(skills_ui, "Cast Time") == UiKit.BAD,
		"CAST UI: cast speed halved - 2.0 s (1.0 s) in red")
	player.cast_speed = 1.0
	await _mouse_move(Vector2(-200.0, -200.0))
	await _press("ui_cancel")
	await _step(6)

	# ---- 中文
	TranslationServer.set_locale("zh_CN")
	await _step(2)
	player.mp = float(player.max_mp)
	book.reset_cooldowns()
	player.try_cast(0)
	await _step(12)
	_check(bar.text() == "%s  正在施放  V Chant" % who and bar.phrase() == "正在施放" and _hud_label(main, "height").ends_with("(读条)"),
		"CAST UI: in Chinese the bar reads 名字 正在施放 技能名, and the stance line (读条)")
	player.take_hit(foe, Hitbox.new(foe, hit_def))
	await _step(2)
	_check(bar.text() == "%s  施放被打断" % who, "CAST UI: the broken report says 施放被打断")
	elite.reset(elite.global_position)
	elite.start_attack(elite.attack)
	await _step(6)
	_check(bar.text() == "T Chanter  正在施放  普通攻击", "CAST UI: an unnamed move reads 普通攻击")
	elite.reset(elite.global_position)
	await _press("toggle_skills")
	await _step(6)
	await _mouse_move(center.call(0))
	_check(_tooltip_rows(skills_ui).get("施放时间") == "1.0 秒", "CAST UI: the tooltip line is 施放时间 / 秒")
	player.cast_speed = 2.0
	await _mouse_move(Vector2(-200.0, -200.0))
	await _mouse_move(center.call(0))
	_check(_tooltip_rows(skills_ui).get("施放时间") == "0.5 秒（1.0 秒）", "CAST UI: ...with the brackets in the Chinese way")
	player.cast_speed = 1.0
	await _mouse_move(Vector2(-200.0, -200.0))
	TranslationServer.set_locale("en")
	await _press("ui_cancel")
	await _step(2)
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(SkillDB.errors.is_empty() and MonsterDB.errors.is_empty() and I18n.t("is casting") == "is casting", "CAST UI: the real tables and the language are back")

## 用真按键和飞行时间检查职业差异，木桩只关掉 AI，受到的伤害、击退与浮空用实战结算。
func _kit_room(job: String) -> Node2D:
	Game.new_class = job
	var main := await _spawn_main()
	_pacify(main)
	var p := _player(main)
	p.global_position = _at(main, Vector2(220, 460))
	p.facing = 1
	p.accuracy = 100
	p.crit_rate = 0
	p.magic_crit_rate = 0
	return main

func _kit_target(main: Node2D, distance: int, depth := 0) -> Monster:
	var m := _spawn_monster(main, "slime", Vector2(220 + distance, 460 + depth))
	m.facing = -1
	m.max_hp = 5000
	m.hp = m.max_hp
	return m

func _test_professions() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _kit_room("archer")
	var p := _player(main)
	var far := _kit_target(main, 515)
	var mid := _kit_target(main, 392)
	var near := _kit_target(main, 260)
	var side := _kit_target(main, 168, 108)
	var casts: Array[String] = []
	p.skill_cast.connect(func(def: SkillDef, _rank: int, _heal: int) -> void: casts.append(def.id))
	var hits: Array[int] = []
	var battle: BattleSpace = main.get_node("Battle")
	battle.hit_landed.connect(func(_a: Entity, _t: Entity, _h: Hitbox, damage: int) -> void: hits.append(damage))
	_check(p.basic_combo.size() == 3 and p.basic_combo[0].shot_shape == "arrow" and p.dash_attack.kind == AttackDef.Kind.SHOT and p.air_slash.kind == AttackDef.Kind.SHOT and SkillDB.style("hawk_eye") == SkillDB.style("archer") and SkillDB.style("swordsman") == null, "KIT: ranged basics on ground, dash and jump, inherited by Hawk Eye only")
	var bar: VitalsBar = main.get_node("HUD")._special_bar
	_check(bar != null and bar.marks.size() == 2 and is_equal_approx(bar.marks[0], 1.0 / 3.0) and is_equal_approx(bar.marks[1], 2.0 / 3.0) and FirstChapter.opening_hint(1, false, false, p).contains(SkillDB.action_key("heavy_attack")), "KIT: two Aim thresholds and a bound heavy key in the nursery")
	await _tap("attack")
	await _step(4)
	_check(hits.is_empty() and is_zero_approx(p.special), "KIT: an arrow must travel before it can hit, waiting gives no Aim")
	await _tap("attack")
	await _tap("attack")
	await _step(51)
	_check(hits.size() == 4 and near.hp < 5000 and mid.hp < 5000 and far.hp == 5000 and side.hp == 5000 and is_equal_approx(p.special, 15), "KIT: the third arrow hits two in a line, never a third or the next lane, +5 only once per arrow  %s %s" % [hits, p.special])
	_check(hits.size() == 4 and hits[3] < hits[2] and absi(hits[3] - roundi(hits[2] * 0.7)) <= 1, "KIT: second victim takes 70 percent")
	await _tap("heavy_attack")
	await _step(43)
	_check(is_equal_approx(p.special, 30) and hits.size() == 5 and bar.caption_text().contains(SkillDB.action_key("heavy_attack")), "KIT: a planted tap earns fifteen and shows the current heavy key  %s" % p.special)
	Input.action_press("heavy_attack")
	await _step(30)
	_check(is_equal_approx(p.special, 30) and hits.size() == 5, "KIT: drawing past the tap time does not pay early")
	await _step(18)
	Input.action_release("heavy_attack")
	await _step(20)
	_check(is_equal_approx(p.special, 10) and hits.size() == 8 and far.hp < 5000 and side.hp == 5000 and hits[5] > hits[4], "KIT: fully drawn shot spends twenty once, reaches three and cannot refund itself  %s %s" % [hits, p.special])
	p.gain_special(10)
	Input.action_press("heavy_attack")
	await _step(20)
	p.take_hit(near, Hitbox.new(near, AttackDef.new()))
	Input.action_release("heavy_attack")
	await _step(52)
	_check(is_equal_approx(p.special, 20) and hits.size() == 8, "KIT: interruption before release costs nothing")
	p.global_position = _at(main, Vector2(220, 460))
	p.facing = 1
	await _tap("heavy_attack")
	Input.action_press("move_down")
	await _step(10)
	Input.action_release("move_down")
	await _step(36)
	_check(is_equal_approx(p.special, 25) and hits.size() == 9, "KIT: releasing a charged draw early while moving fires the tap with no steady bonus  %s" % p.special)
	var start := p.global_position
	await _tap("attack")
	await _step(5)
	Input.action_press("move_up")
	await _step(11)
	Input.action_release("move_up")
	_check(start.y - p.global_position.y > 40 and p.state == Entity.State.ATTACK and hits.size() == 10, "KIT: sidestepping does not cancel a bow shot or bend its flight")
	await _tap("skill_1")
	await _step(38)
	_check(casts == ["flying_blade"] and p.special == 30.0, "KIT: chain the starting skill without extra Aim from casting or skill hits")
	await _drop(main)
	main = await _kit_room("warrioress")
	p = _player(main)
	near = _kit_target(main, 146)
	mid = _kit_target(main, 170)
	await _tap("attack")
	await _tap("attack")
	await _tap("heavy_attack")
	await _step(27)
	_check(near.global_position.x < _at(main, Vector2(366, 460)).x and p.special == 20 and mid.hp < 5000, "KIT: second axe hit hooks, both enemies together award only ten Will per swing")
	await _step(17)
	_check(near.is_airborne() and p.special == 20 and p.attack_def != null and p.attack_def.heavy, "KIT: axe heavy buffered after the hook launches and awards no Will")
	await _step(80)
	await _tap("heavy_attack")
	_check(p.attack_def != null and p.attack_def.heavy and p.attack_def.launch == 0, "KIT: raw heavy does not get the launch")
	await _drop(main)
	main = await _kit_room("steamwright")
	p = _player(main)
	near = _kit_target(main, 375)
	await _tap("attack")
	await _tap("attack")
	await _step(14)
	await _tap("attack")
	await _step(38)
	var fired := 5000 - near.hp
	_check(fired > 0 and p.special == 0 and p.basic_combo[0].shot_shape == "rivet" and p.basic_combo[1].kind == AttackDef.Kind.SHOT and p.basic_combo[2].kind == AttackDef.Kind.MELEE, "KIT: two ranged rivets, third hit stays close, no heat")
	await _step(29)
	p.global_position = near.global_position - Vector2(100, 0)
	await _tap("attack")
	await _tap("attack")
	await _step(14)
	await _tap("attack")
	await _step(40)
	_check(5000 - near.hp > 2 * fired and p.special == 0, "KIT: the mechanical punch rewards closing in")
	await _step(16)
	await _tap("attack")
	await _tap("skill_1")
	await _step(23)
	_check(p.special == 20, "KIT: a buffered opening Steam Bolt raises temperature once")
	await _drop(main)
	main = await _kit_room("sorceress")
	p = _player(main)
	_check(p.basic_combo[0].magic and p.basic_combo[1].magic and p.basic_combo[2].magic and p.air_slash.magic and p.air_slash.kind == AttackDef.Kind.SHOT and p.dash_attack.magic, "KIT: staff combo and airborne star use magic")
	await _tap("attack")
	await _step(10)
	_check(p.sigil_count() == 0, "KIT: a staff beat does not create a sigil")
	await _tap("attack")
	await _step(10)  # 相邻各 0.2 秒，总计 0.4 秒
	await _tap("heavy_attack")
	await _step(27)
	_check(p.sigil_count() == 1 and p.skills.is_learned("fire_ball"), "KIT: two 0.2s intervals still chain a fireball and one sigil")
	_check(p.skills.forget("fire_ball") and FirstChapter.opening_hint(1, false, false, p) == FirstChapter.opening_hint(1, false, false), "KIT: forgetting Fireball restores the ordinary room hint")
	await _drop(main)
	main = await _kit_room("sorceress")
	p = _player(main)
	await _tap("attack")
	await _tap("attack")
	await _tap("heavy_attack")
	await _tap("heavy_attack")
	await _step(24)
	_check(p.sigil_count() == 1, "KIT: an extra tap on the last key cannot demote a buffered Fireball to Heavy Strike")
	await _drop(main)
	var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	rows.basic.styles.archer.ground[0].shot.speed = -1
	rows.basic.styles.archer.ground[1].strafe = 2
	rows.basic.styles.archer.charged.cost = 61
	rows.basic.styles.archer.mistyped = {}
	SkillDB._reset()
	SkillDB._parse(rows)
	_check(SkillDB._styles.has("warrioress") and not SkillDB._styles.has("archer") and _reports(SkillDB.errors, ".shot.speed") and _reports(SkillDB.errors, ".strafe") and _reports(SkillDB.errors, ".charged") and _reports(SkillDB.errors, "mistyped"), "KIT: malformed projectile, draw, strafe and key reject only the affected style")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	Game.dev_mode = dev

## 真表按职业逐一核对，不能用技能表自身的 class 字段生成期望名单。
func _test_skill_roster() -> void:
	var shared := ["basic_mastery", "swift_step", "war_cry", "iron_body", "focus", "clear_mind", "frenzy", "second_wind"]
	var own := {
		"archer": ["flying_blade", "frost_sting", "wind_snare", "whistling_arrow", "canopy_rain", "sunshaft",
			"reed_step", "pin_feather", "twin_fang", "hawk_rise", "wind_hunt", "wild_hunt", "gale_nock", "talon_dive"],
		"warrioress": ["flame_slash", "searing_ground", "iron_rush", "moon_hook", "parting_cut", "bridge_breaker", "sundering_dusk", "shoulder_check", "axe_wheel", "sky_splitter", "plant_axe", "mountain_fall", "bell_cleave", "rampart_crash"],
		"steamwright": ["steam_bolt", "steam_vent", "boiler_ram", "magnet_core", "rivet_salvo", "pressure_cannon",
			"stoke", "bleed_step", "arc_welder", "piston_lift", "flywheel", "emergency_brake", "turbine_shot", "piston_dump"],
		"sorceress": ["ember_bolt", "frost_bolt", "spark_bolt", "shadow_bolt", "sigil_burst", "heavy_strike", "fire_ball", "ice_blades", "thunder_strike", "void_rift", "magic_shield", "frost_step", "falling_sun", "thunder_orbit", "moon_eater",
			"rune_lance", "ink_skip", "rimefire", "eclipse_pair", "astral_seed", "astral_collapse"],
		"swordsman": ["rising_slash", "triple_slash", "blade_master", "blade_storm", "shockwave", "charge_strike", "wave_slash", "execution", "aura_burst", "force_shockwave", "phantom_double"],
	}
	var main := await _spawn()
	var p := _player(main)
	var ui: CanvasLayer = main.get_node("SkillUI")
	var book := p.skills
	await _press("toggle_skills")
	for job: String in own:
		p.set_base_class(job)
		await _step(2)
		var expected: Array = shared + own[job]
		var shown: PackedStringArray = ui.tree_ids()
		var correct: bool = shown.size() == expected.size() and ui._job_label.text == p.class_title()
		for id: String in expected:
			var def := SkillDB.skill(id)
			correct = correct and shown.has(id) and ui.tree_slot(id) != null and def.owner_class == ("" if id in shared else job)
			for requirement: Dictionary in def.requires:
				correct = correct and shown.has(requirement.id)
		_check(correct, "ROSTER: own and shared skills with visible prerequisites for " + job)
		var foreign := "flying_blade" if job == "swordsman" else "rising_slash"
		book.add_sp(200)
		_check(not book.learn(foreign, 30) and not book.learn_free(foreign, 30) and not book.grant(foreign) and not book.set_slot(0, foreign),
			"ROSTER: no foreign SP, book, grant or shortcut for " + job)
	var old := p.to_save()
	old.skills = {"sp": 300, "resets": 2, "ranks": {"war_cry": 1, "rising_slash": 2, "flame_slash": 1},
		"hotbar": ["flame_slash", "war_cry", "rising_slash"], "locked": ["flame_slash", "rising_slash"]}
	old.traits = {"qp": 6, "levels": {"might": 1, "reinforce_rising_slash": 1}}
	p.apply_save(old)
	_check(book.rank("rising_slash") == 2 and book.rank("flame_slash") == 0 and not book.is_locked("flame_slash") and book.is_locked("rising_slash")
		and book.slot_skill(0) == "" and book.slot_skill(2) == "rising_slash" and book.resets == 2 and book.sp_left() == 300 - SkillDB.sp_spent(SkillDB.skill("rising_slash"), 2) - SkillDB.sp_spent(SkillDB.skill("war_cry"), 1),
		"ROSTER: old save refunds only the foreign ranks and clears only their shortcuts and locks")
	book.set_cooldown("rising_slash", 9.0, 7.0)
	p.set_base_class("archer")
	_check(book.slot_skill(1) == "war_cry" and book.slot_skill(2) == "" and book.rank("rising_slash") == 0 and book.cooldown_left("rising_slash") == 0 and not book.is_locked("rising_slash")
		and p.traits.rank("might") == 1 and p.traits.rank("reinforce_rising_slash") == 0, "ROSTER: changing class clears foreign ranks, cooldowns and traits, retaining shared ones")
	old["class"] = "archer"
	p.apply_save(old)
	_check(p.traits.rank("reinforce_rising_slash") == 0 and not p.traits.learn("reinforce_rising_slash", 12, 30)
		and not p.traits.available(TraitDB.def("reinforce_aura_burst")) and p.traits.rank("might") == 1, "ROSTER: a foreign TP upgrade cannot load or be purchased")
	var tree := SkillTree.new()
	tree.build([])
	_check(tree.all_slots().is_empty(), "ROSTER: an empty selection cannot fall back to all classes")
	tree.free()
	await _drop(main)

## 三职业各四招。走技能书与实际命中流程，检查每段、资源门槛和出手后的战场。
func _test_skill_expansion() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var kits := {
		"warrioress": {"moon_hook": 2, "parting_cut": 4, "bridge_breaker": 5, "sundering_dusk": 6},
		"archer": {"wind_snare": 2, "whistling_arrow": 3, "canopy_rain": 4, "sunshaft": 5},
		"steamwright": {"boiler_ram": 2, "magnet_core": 3, "rivet_salvo": 4, "pressure_cannon": 5},
	}
	var icons := {}
	var loops := {}
	for job: String in kits:
		var main := await _kit_room(job)
		var p := _player(main)
		p.level = 6
		p.skills.add_sp(100)
		var starter := p.skills.slot_skill(0)
		var spells: Dictionary = kits[job]
		var learned := true
		var mapped := true
		var slot := 1
		for id: String in spells:
			var level: int = spells[id]
			var def := SkillDB.skill(id)
			learned = learned and def.owner_class == job and not p.skills.learn(id, level - 1)
			learned = learned and p.skills.learn(id, level) and p.skills.set_slot(slot, id)
			slot += 1
			icons[def.icon] = true
			var hit := SkillDB.attack(def, 1)
			var icon := load(def.icon) as AtlasTexture
			var hud := RealmArt.skill_icon(id, "") as AtlasTexture
			mapped = mapped and icon != null and hud != null and icon.atlas == hud.atlas and icon.region == hud.region
			for part: AttackDef in [hit] + hit.segments:
				mapped = mapped and not part.fx.is_empty() and Art.is_one_shot(part.fx) and str(part.fx.get("path", "")).contains("/arclight/")
				if part.kind != AttackDef.Kind.MELEE:
					mapped = mapped and part.visual.get("loop", false)
					mapped = mapped and part.visual.get("anchor") == "center"
					loops[part.visual.get("path", "")] = true
		_check(learned and p.skills.slot_skill(0) == starter and starter != "", "EXPAND: level gates, SP and starter slot for " + job)
		_check(mapped, "EXPAND: every segment has a release and moving effects follow their carrier for " + job)
		p.mp = float(p.max_mp)
		p.accuracy = 100
		p.crit_rate = -100
		var battle: BattleSpace = main.get_node("Battle")
		var hits: Array[String] = []
		battle.hit_landed.connect(func(_a: Entity, _t: Entity, h: Hitbox, _damage: int) -> void: hits.append(h.def.skill))
		var at := p.global_position
		var foe := _kit_target(main, 235)
		if job == "warrioress":
			# 给折返斩留出一步退路，避开入口处的地形。
			at.x += 245
			p.global_position = at
			foe.global_position = at + Vector2(235, 0)
		if job == "warrioress":
			p.try_cast(1)
			await _step(40)
			_check(foe.global_position.x < at.x + 140 and foe.global_position.x > at.x and p.special == 0, "EXPAND: hook pulls a light target into melee without building Will")
			p.try_cast(2)
			await _step(42)
			_check(absf(at.x - p.global_position.x - 110) < 12 and hits.count("parting_cut") == 1, "EXPAND: the parting cut lands and retreats  %s %s" % [at.x - p.global_position.x, hits])
			p.global_position = at
			foe.global_position = at + Vector2(172, 0)
			p.try_cast(3)
			_check(p.has_super_armor() and foe.debuffs.is_empty(), "EXPAND: windup has armor before the fracture")
			await _step(64)
			_check(foe.debuff_stats().get("def", 0) == -12, "EXPAND: slam reduces defense")
			p.try_cast(4)
			await _step(87)
			_check(hits.count("sundering_dusk") == 3 and foe.state == Entity.State.DOWN, "EXPAND: all three cuts land and the last knocks down")
		elif job == "archer":
			foe.global_position.y += 59
			p.try_cast(1)
			await _step(89)
			_check(foe.global_position.x > at.x + 300 and absf(foe.global_position.y - at.y) < 55 and hits.count("wind_snare") == 3, "EXPAND: three pulls group an off-lane enemy")
			foe.global_position = at + Vector2(361, 0)
			p.try_cast(3)
			await _step(35)
			p.global_position.y += 125
			await _step(77)
			_check(hits.count("canopy_rain") == 3 and foe.debuff_stats().get("move_speed", 0) == -25, "EXPAND: three volleys stay in the original lane after the archer moves")
			p.global_position = at
			var far := _kit_target(main, 540)
			p.try_cast(2)
			await _step(49)
			_check(foe.debuffs.has("Whistle Mark") and far.hp == 5000 and p.special == 0, "EXPAND: only the front enemy receives a mark, no Aim from skills")
			p.special = 39
			var mp := p.mp
			_check(not p.try_cast(4) and p.mp == mp and p.special == 39 and p.skills.cooldown_left("sunshaft") == 0, "EXPAND: insufficient Aim costs nothing")
			p.gain_special(21)
			_check(p._is_ready(SkillDB.skill("sunshaft")) and SkillDB.skill("sunshaft").special.at(1) == 40, "EXPAND: Sunshaft costs exactly 40 Aim")
			p.try_cast(4)
			await _step(60)
			_check(hits.count("sunshaft") == 2 and far.hp < 5000 and p.special == 20, "EXPAND: one light arrow pierces two enemies for exactly 40 Aim  %s %s %s" % [p.special, hits, far.hp])
		else:
			p.try_cast(1)
			await _step(41)
			_check(p.global_position.x > at.x + 110 and hits.count("boiler_ram") == 1 and p.special == 20, "EXPAND: ram advances and heats once")
			p.global_position = at
			foe.global_position = at + Vector2(420, 0)
			p.try_cast(2)
			await _step(109)
			_check(foe.global_position.x < at.x + 355 and hits.count("magnet_core") == 4 and p.special == 40, "EXPAND: a magnetic core pulls four times and heats once")
			p.try_cast(3)
			await _step(60)
			_check(hits.count("rivet_salvo") == 3 and p.special == 60, "EXPAND: three rivets heat the boiler once")
			p.special = 59
			var mp := p.mp
			_check(not p.try_cast(4) and p.mp == mp and p.special == 59 and p.skills.cooldown_left("pressure_cannon") == 0, "EXPAND: insufficient pressure costs nothing")
			p.gain_special(1)
			_check(p._is_ready(SkillDB.skill("pressure_cannon")), "EXPAND: cannon available at exactly 60 heat")
			p.gain_special(27)
			var far := _kit_target(main, 560)
			var shell := SkillDB.attack(SkillDB.skill("pressure_cannon"), 1)
			_check(p.damage_scale(shell) == 1 and p.try_cast(4) and p.special == 0 and p.damage_scale(shell) == 1 and p.damage_scale(p.basic_combo[0]) < 1, "EXPAND: cannon dumps all heat with no refund, only the shell ignores heat bands")
			await _step(62)
			_check(hits.count("pressure_cannon") == 2 and far.hp < 5000 and p.special == 0, "EXPAND: pressure shot pierces even after cooling")
		await _drop(main)
	_check(icons.size() == 12 and loops.size() == 7, "EXPAND: twelve unique icons and seven looping carrier effects")
	var bad: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	for row: Dictionary in bad.skills:
		if row.id == "pressure_cannon":
			row.special = [60, -15]
		if row.id == "moon_hook":
			row.hits[0].hook = "yes"
	_use_skills(bad)
	_check(SkillDB.errors.size() == 2 and _reports(SkillDB.errors, "discharge") and _reports(SkillDB.errors, "hook") and not SkillDB.skill("pressure_cannon").discharge and not SkillDB.attack(SkillDB.skill("moon_hook"), 1).hook,
		"EXPAND: broken hooks and zero-cost discharges fall back safely")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	Game.dev_mode = dev

## 星图师的组合取决于出手前的纹章。覆盖平手、溢出倍率、换线、界面预告和真的命中。
func _test_star_map() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _kit_room("sorceress")
	var p := _player(main)
	var ui: CanvasLayer = main.get_node("SkillUI")
	p.level = 6
	p.skills.add_sp(150)
	var moves := ["frost_step", "falling_sun", "thunder_orbit", "moon_eater"]
	var icons := {}
	var ready := true
	for i in moves.size():
		var id: String = moves[i]
		var def := SkillDB.skill(id)
		var icon := load(def.icon) as AtlasTexture
		var hud := RealmArt.skill_icon(id, "") as AtlasTexture
		icons[icon.region] = true
		ready = ready and not p.skills.learn(id, i + 1) and p.skills.learn(id, i + 2) and p.skills.set_slot(i, id)
		ready = ready and def.speed == SkillDef.SPEED_CAST and def.magic and hud.region == icon.region and hud.atlas == icon.atlas
	_check(icons.size() == 4 and ready, "STAR: four magic spells unlock at levels 2 to 5 with matching atlas regions")
	var sheets := {}
	for id: String in ["ember_bolt", "frost_bolt", "spark_bolt", "shadow_bolt"]:
		var shot := SkillDB.attack(SkillDB.skill(id), 1)
		if shot.kind == AttackDef.Kind.SHOT and shot.visual.get("loop", false):
			sheets[shot.visual.path] = true
	_check(sheets.size() == 4, "STAR: four different moving bolt effects")
	var burst := SkillDB.skill("sigil_burst")
	p.skills.learn(burst.id, p.level)
	p.skills.set_slot(4, burst.id)
	var combos := [
		[{"ice": 2}, "same", "echo", 158], [{"ice": 1, "fire": 1}, "fire+ice", "steam", 220],
		[{"light": 1, "fire": 1}, "fire+light", "noon", 328], [{"dark": 1, "fire": 1}, "fire+dark", "shock", 78],
		[{"light": 1, "ice": 1}, "ice+light", "glacier", 236], [{"dark": 1, "ice": 1}, "ice+dark", "midnight", 221],
		[{"dark": 1, "light": 1}, "light+dark", "plasma", 94], [{"fire": 1, "dark": 1, "light": 1, "ice": 1}, "all", "polaris", 442],
	]
	for row: Array in combos:
		var def := SkillDB.attack(burst, 1, 1, 1, row[0])
		_check(SkillDB.weave_key(row[0]) == row[1] and def.fx == FxDB.effect(row[2]) and def.damage == row[3] and def.magic and is_equal_approx(def.active_from, 0.2)
			and def.elements.size() == row[0].size(), "STAR: one timed elemental release for " + str(row[1]))
	_check(SkillDB.weave_key({"dark": 1, "ice": 1, "fire": 1}) == "fire+ice" and SkillDB.weave_key({"light": 2, "ice": 1, "fire": 1}) == "fire+light"
		and SkillDB.weave_key({"dark": 2, "fire": 1, "ice": 1}) == "fire+dark", "STAR: repeated color wins, ties use table order")
	var pair := {"fire": 1, "ice": 1}
	var triple := {"fire": 1, "ice": 2}
	_check(SkillDB.attack(burst, 1, 1, 1, triple).damage == 253 and SkillDB.attack(burst, 1, 1, 1, pair).damage == 220
		and SkillDB.attack(burst, 2, 1, 1, pair).damage == 252 and SkillDB.attack(burst, 1, 1, 1, {"dark": 4}).damage == 205,
		"STAR: three and four sigil bonuses do not leak into another cast or rank")
	_check(SkillDB.knockdown_text(burst, SkillDB.weave(burst, pair)) == "" and SkillDB.knockdown_text(burst, SkillDB.weave(burst, {"light": 1, "ice": 1})) == "Launches"
		and SkillDB.attack(burst, 1, 1, 1, pair).knockback > 900, "STAR: steam pushes, only the prism tooltip shows launch")
	var at := p.global_position + Vector2(205, 0)
	p.global_position = at
	p.accuracy = 100
	p.magic_crit_rate = -100
	p.mp = float(p.max_mp)
	var m := _kit_target(main, 365)
	var hits: Array[String] = []
	var battle: BattleSpace = main.get_node("Battle")
	battle.hit_landed.connect(func(_a: Entity, _t: Entity, h: Hitbox, _damage: int) -> void: hits.append(h.def.skill))
	p.try_cast(0)
	await _step(36)
	_check(absf(p.global_position.x - at.x + 120) < 13 and m.debuff_stats().get("move_speed", 0) == -35 and p.sigil_mix() == {"ice": 1},
		"STAR: ice retreats, slows and prints one Ice sigil")
	m.reset(p.global_position + Vector2(352, 0))
	p.try_cast(1)
	await _step(32)
	_check(hits.count("falling_sun") == 1 and m.is_airborne() and p.sigil_mix() == pair, "STAR: fire detonates ahead and launches")
	await _step(14)
	_check(ui.bar_slot(4).weave_label == "Steam Halo" and p.sigil_count() == 2, "STAR: the live preview takes no sigils")
	m.reset(p.global_position + Vector2(113, 0))
	p.try_cast(2)
	await _step(24)
	p.global_position.y += 163
	await _step(29)
	p.global_position.y -= 163
	await _step(79)
	_check(hits.count("thunder_orbit") == 3 and p.sigil_count() == 3 and p.sigil_mix().get("light", 0) == 1, "STAR: a moving orbit misses one pulse off lane and prints Light only once  %s %s" % [hits, p.sigil_mix()])
	m.reset(p.global_position + Vector2(290, 0))
	var far := _kit_target(main, 586)
	p.try_cast(3)
	await _step(55)
	_check(hits.count("moon_eater") == 2 and m.debuff_stats().get("mdef", 0) == -14 and far.debuff_stats().get("mdef", 0) == -14, "STAR: dark moon reduces magic defense along its path")
	_check(ui.bar_slot(4).weave_label == "Eighth Star" and p.sigil_count() == 4, "STAR: four spells light up the final star")
	p.mp = 59
	_check(not p.try_cast(4) and p.sigil_count() == 4 and p.skills.cooldown_left(burst.id) == 0, "STAR: failed burst does not spend sigils or start cooldown")
	p.mp = 60
	m.reset(p.global_position + Vector2(180, 0))
	far.reset(p.global_position + Vector2(309, 0))
	_check(p.try_cast(4) and p.mp == 0 and p.sigil_count() == 0 and p.attack_def.fx == FxDB.effect("polaris") and p.attack_def.damage == 442,
		"STAR: a cast snapshots the mix before consuming it for exactly 60 MP")
	await _step(55)
	_check(hits.count("sigil_burst") == 2 and ui.bar_slot(4).weave_label == "" and p.sigil_count() == 0, "STAR: one strike per enemy and no free new sigils")
	await _drop(main)
	var bad: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	for row: Dictionary in bad.skills:
		if row.id == "sigil_burst":
			row.weaves["same"].hit.kind = "shot"
			row.weaves["all"].hit["from"] = 0.9
			row.weaves["ice+fire"] = row.weaves["fire+ice"]
			row.weaves["light+dark"].hit.radius = [-1, 0]
	_use_skills(bad)
	var rejected := SkillDB.skill("sigil_burst").weaves
	_check(_reports(SkillDB.errors, "ice+fire") and _reports(SkillDB.errors, "same") and _reports(SkillDB.errors, "all") and _reports(SkillDB.errors, "radius")
		and rejected.size() == 5 and not rejected.has("light+dark"), "STAR: reject unknown keys, non-fields, timing overrides and invalid hit data")
	SkillDB._reset()
	SkillDB.ensure_loaded()
	Game.dev_mode = dev

## 手动按键走完整条路线。飞行物、区域、收招仍在战斗空间里判定，不能用伤害预览冒充实际命中。
func _test_finishers() -> void:
	SkillDB.ensure_loaded()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var routes := [
		["warrioress", 231, ["moon_hook", "bridge_breaker", "sundering_dusk"], "Shatter", 0],
		["archer", 350, ["whistling_arrow", "sunshaft"], "Bullseye", 40],
		["archer", 350, ["whistling_arrow", "flying_blade"], "Draw Again", 0],
		["steamwright", 340, ["steam_bolt", "magnet_core", "rivet_salvo", "pressure_cannon"], "Cookoff", 0],
		["sorceress", 166, ["frost_step", "falling_sun", "sigil_burst"], "Thaw", 0],
		["swordsman", 136, ["rising_slash", "triple_slash"], "", 0],
	]
	for row: Array in routes:
		var main := await _kit_room(row[0])
		var p := _player(main)
		var ui: CanvasLayer = main.get_node("SkillUI")
		var battle: BattleSpace = main.get_node("Battle")
		var foe := _kit_target(main, row[1])
		p.global_position.x += 200
		foe.global_position.x += 200
		p.level = 6
		p.skills.add_sp(500)
		p.mp = float(p.max_mp)
		p.gain_special(row[4])
		var moves: Array = row[2]
		var casts: Array[String] = []
		var strikes: Array[String] = []
		var finishers: Array[String] = []
		var air: Array[float] = []
		for i in moves.size():
			var id: String = moves[i]
			if not p.skills.is_learned(id):
				p.skills.learn(id, p.level)
			if id == "rising_slash":
				while p.skills.rank(id) < 3 and p.skills.learn(id, p.level):
					pass
			p.skills.set_slot(i, id)
		if row[0] == "archer":
			var rear := _kit_target(main, 691)
			rear.global_position.x += 200
		p.skill_cast.connect(func(d: SkillDef, _r: int, _h: int) -> void: casts.append(d.id))
		battle.hit_landed.connect(func(a: Entity, target: Entity, box: Hitbox, _d: int) -> void:
			if a == p:
				strikes.append(box.def.skill)
				if box.finishes.has(target):
					finishers.append(box.def.finish.name if target == foe else "wrong target")
				if box.def.skill == "triple_slash" and target.is_airborne():
					air.append(box.def.aerial))
		await _tap("skill_1")
		var lights := true
		for i in range(1, moves.size()):
			await _until(func() -> bool: return p.can_link(SkillDB.skill(moves[i])), 60)
			await _step(2)
			lights = lights and ui.bar_slot(i).link_state == SkillSlot.Link.OPEN
			await _tap("skill_%d" % (i + 1))
			if p.link_queued(SkillDB.skill(moves[i])):
				lights = lights and ui.bar_slot(i).link_state == SkillSlot.Link.QUEUED
		await _step(72)
		if row[3] != "":
			var display: ComboReadout = main.get_node("HUD").combo_readout()
			_check(display._reward.begins_with(row[3]) and display.size.y > display._base_size.y, "FINISH: readable reward below hit count for " + str(row[3]))
		await _step(26)
		_check(lights and casts == moves and ui.bar_slot(1).link_state == SkillSlot.Link.NONE, "FINISH: slot cues and real casts for %s %s %s" % [row[0], casts, lights])
		if row[3] != "":
			_check(finishers == [row[3]], "FINISH: only the intended hit triggers %s %s %s" % [row[3], finishers, strikes])
		if row[0] == "archer":
			_check(strikes.count(moves[1]) == 2 and p.special == (15 if row[4] == 0 else 0) and not foe.debuffs.has("Whistle Mark"), "FINISH: only the marked front enemy pays out, one arrow through two enemies")
		elif row[0] == "warrioress":
			_check(strikes.count("sundering_dusk") == 3 and not foe.debuffs.has("Cracked Plate"), "FINISH: final cut spends armor break after two opening hits")
		elif row[0] == "steamwright":
			_check(p.special == 0 and strikes.count("rivet_salvo") == 3 and not foe.debuffs.has("Hot Rivet"), "FINISH: cold start to discharge, no stolen rivets and no extra heat")
		elif row[0] == "sorceress":
			_check(p.sigil_count() == 0 and not foe.debuffs.has("Moonfrost"), "FINISH: thaw uses the target mark without stealing the player's sigils")
		else:
			_check(air.has(30.0) and strikes.count("triple_slash") == 3, "FINISH: the last strike connects on a launched enemy %s %s" % [air, strikes])
		await _drop(main)
	Game.dev_mode = dev

	# 独立检查预览无副作用、重复消费、同名异源、盾、时限和暴击顺序。
	var main := await _kit_room("archer")
	var p := _player(main)
	var foe := _kit_target(main, 181)
	var other := _kit_target(main, 473)
	var mark := SkillDB.attack(SkillDB.skill("whistling_arrow"), 1).debuff
	var shot := SkillDB.attack(SkillDB.skill("sunshaft"), 1)
	var box := Hitbox.new(p, shot)
	foe.apply_debuff(mark, other)
	var plain := foe.damage_taken(box)
	_check(plain > 0 and foe.take_hit(p, box) == plain and foe.debuffs.has("Whistle Mark") and box.finishes.is_empty(), "FINISH: same mark from a different source has no bonus")
	foe.apply_debuff(mark, p)
	var boosted := roundi(float(plain) * 1.35)
	_check(foe.damage_taken(box) == boosted and foe.debuffs.has("Whistle Mark") and box.finishes.is_empty(), "FINISH: preview uses the reduced defense and bonus without spending")
	foe.gain_shield(CharacterDB.Shield.PHYSICAL, 5, -1, 1)
	_check(foe.take_hit(p, box) == 0 and foe.debuffs.has("Whistle Mark") and box.finishes.is_empty(), "FINISH: shield-breaking strike preserves the mark")
	foe.gain_shield(CharacterDB.Shield.PHYSICAL, 5, 1)
	_check(foe.take_hit(p, box) == plain - 1 and foe.debuffs.has("Whistle Mark") and box.finishes.is_empty(), "FINISH: a single point of shield stops the bonus even with overflow damage")
	var landed := Hitbox.new(p, shot)
	_check(foe.take_hit(p, landed, true) == roundi(boosted * p.crit_multiplier()) and landed.finishes.has(foe) and not foe.debuffs.has("Whistle Mark"), "FINISH: actual cost and damage are applied once, before the critical multiplier")
	var again := Hitbox.new(p, shot)
	_check(foe.take_hit(p, again) <= plain and again.finishes.is_empty(), "FINISH: spent marks leave no residual damage bonus")
	foe.apply_debuff(mark, p)
	foe._tick_debuffs(4.1)
	_check(foe.take_hit(p, again) <= plain and again.finishes.is_empty(), "FINISH: expired marks cannot trigger a delayed shot")
	var ui: CanvasLayer = main.get_node("SkillUI")
	p.special = 56
	var blade := SkillDB.attack(SkillDB.skill("flying_blade"), 1)
	var rebate := Hitbox.new(p, blade)
	foe.apply_debuff(mark, p)
	foe.take_hit(p, rebate)
	_check(p.special == 60 and rebate.finishes.get(foe, {}).get("gain") == 4 and blade.finish.get("gain") == 15, "FINISH: record the actual Aim recovered at the cap without modifying the template")
	p.skills.set_slot(3, "sunshaft")
	ui._show_tooltip(ui.tree_slot("whistling_arrow"))
	var captions := PackedStringArray()
	for label in ui._tt_rows.get_children():
		captions.append(label.text)
	_check(captions.has("[" + SkillDB.slot_key(3) + "] Sunshaft") and captions.has("Chain into"), "FINISH: the route uses the actual assigned key and destination")
	ui._show_tooltip(ui.tree_slot("flying_blade"))
	_check(_tooltip_rows(ui).get("Spend Whistle Mark", "") == "Draw Again  +15 Steady Aim", "FINISH: skill book shows the low-resource route and reward")
	await _drop(main)

	var record := ComboCounter.new()
	record.add()
	record.note_finish(shot.finish)
	record.tick(1.2)
	record.add()
	var live := not record.finish.is_empty()
	record.tick(0.21)
	_check(live and record.finish.is_empty() and record.active(), "FINISH: ordinary hits extend the combo, not the reward")
	record.note_finish(shot.finish)
	record.reset()
	_check(record.finish.is_empty(), "FINISH: room reset drops the payout immediately")

	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var edge_counts := {}
	for row: Dictionary in table.skills:
		var parsed := SkillDB.skill(row.id)
		if not parsed.links.is_empty():
			edge_counts[parsed.owner_class] = edge_counts.get(parsed.owner_class, 0) + parsed.links.size()
		match row.id:
			"moon_hook": row.links = ["moon_hook", "sunshaft", "unknown", "flame_slash", "flame_slash", 1]
			"wind_snare": row.links = "canopy_rain"
			"moon_eater": row.cancel_from = false
			"pressure_cannon": row.hits[0].finish.mark = "Whistle Mark"
			"sunshaft": row.hits[0].finish.gain = 10
			"flying_blade": row.hits[0].finish.gain = -1
			"falling_sun": row.hits[0].finish.fx = "@unknown"
			"sundering_dusk": row.hits[2].finish.name = ""
	_check(edge_counts == {"swordsman": 2, "warrioress": 27, "archer": 24, "steamwright": 37, "sorceress": 33}
		and SkillDB.skill("bridge_breaker").links.has("parting_cut") and SkillDB.skill("wind_snare").links.has("canopy_rain"),
		"FINISH: all 123 legal follow-ups by class, including retreat and area control  %s" % str(edge_counts))
	_use_skills(table)
	_check(SkillDB.skill("moon_hook").links == ["flame_slash"] and SkillDB.skill("wind_snare").links.is_empty() and SkillDB.skill("moon_eater").links.is_empty() and _reports(SkillDB.errors, "links"), "FINISH: bad routes, duplicate edges and locked recovery removed")
	var rejected := 0
	for id: String in ["pressure_cannon", "sunshaft", "flying_blade", "falling_sun", "sundering_dusk"]:
		if not SkillDB.skill(id).hits.back().has("finish"):
			rejected += 1
	_check(rejected == 5 and _reports(SkillDB.errors, "finish.mark") and _reports(SkillDB.errors, "finish.gain") and _reports(SkillDB.errors, "@unknown"), "FINISH: invalid finishers rejected without losing the attack")
	SkillDB._reset()
	SkillDB.ensure_loaded()
