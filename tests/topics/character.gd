extends "res://tests/harness.gd"
## 测试的主题之一: 人物成长 / 属性 / 人物窗口 / 底部状态条 / 怪物头顶的信息 / 通关结算。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

# ---------------------------------------------------------------- 人物成长的配置
## data/character.json 能读出来, 而且每一项都写得对(经验表盖满整个等级范围并且一级比一级多、基础属性按等级在涨);
## 公式 / 经验的算法 / 等级差是对的(怪物 1 级时的经验在怪物表里); 写错的地方 CharacterDB 会报出来
func _test_character_config() -> void:
	CharacterDB.ensure_loaded()
	_check(CharacterDB.errors.is_empty(), "CHARACTER CONFIG: character.json loads without errors  %s" % str(CharacterDB.errors))
	var top := CharacterDB.max_level()
	# 1 级 = 所有数值配的时候用的基准(攻击 100 / HP 100 / MP 80), 四维从 0 起
	var base_ok := CharacterDB.base_stat("hp", 1) == 100 and CharacterDB.base_stat("mp", 1) == 80
	base_ok = base_ok and CharacterDB.base_stat("attack", 1) == 100 and CharacterDB.base_stat("magic_attack", 1) == 100
	for key in ["str", "int", "vit", "spi"]:
		base_ok = base_ok and CharacterDB.base_stat(key, 1) == 0
	_check(top > WorldDB.dungeon("ancient_ruins").level and base_ok, "CHARACTER CONFIG: the cap (Lv.%d) is above the hardest dungeon; a Lv.1 character is exactly the base every number was tuned around (HP 100, MP 80, attack 100, no attributes)" % top)
	# 经验表
	var table_ok := CharacterDB.exp_to_next(1) == 60 and CharacterDB.exp_to_next(2) == 70 and CharacterDB.exp_to_next(top - 1) == 9890
	for level in range(1, top):
		table_ok = table_ok and CharacterDB.exp_to_next(level) >= 1 and (level == 1 or CharacterDB.exp_to_next(level) > CharacterDB.exp_to_next(level - 1))
	table_ok = table_ok and CharacterDB.exp_to_next(top) == 0 and CharacterDB.exp_to_next(top + 3) == 0 and CharacterDB.exp_to_next(0) == 0 and CharacterDB.exp_to_next(-2) == 0
	_check(table_ok, "CHARACTER CONFIG: the exp table rises at every level (60, 70 ... 9890) and ends at the cap")
	# 基础属性按等级长
	var growth_ok := CharacterDB.base_stat("hp", 10) == 235 and CharacterDB.base_stat("mp", 10) == 134 and CharacterDB.base_stat("str", 30) == 145
	growth_ok = growth_ok and CharacterDB.base_stat("int", 30) == 58 and CharacterDB.base_stat("vit", 30) == 87 and CharacterDB.base_stat("spi", 30) == 87
	for key in ["hp", "mp", "str", "int", "vit", "spi"]:
		growth_ok = growth_ok and CharacterDB.base_stat(key, 2) > CharacterDB.base_stat(key, 1)
	_check(growth_ok and CharacterDB.base_stat("attack", top) == 100 and CharacterDB.base_stat("magic_attack", top) == 100,
		"CHARACTER CONFIG: base stats grow with the level (HP 100 -> 235 at Lv.10, Strength 145 at Lv.30); attack does not, it grows through Strength")
	_check(CharacterDB.sp_per_level() == 100 and CharacterDB.restores_on_level_up() and is_equal_approx(CharacterDB.regen("hp", 1), 0.4) and is_equal_approx(CharacterDB.regen("mp", 1), 2.0)
		and is_equal_approx(CharacterDB.regen("mp", top), 4.9) and is_equal_approx(CharacterDB.regen("hp", top), 2.72),
		"CHARACTER CONFIG: a level-up hands out 100 SP and restores HP / MP; HP and MP regenerate and grow with the level (HP 0.4 -> 2.72, MP 2 -> 4.9 a second at the cap)")
	# 公式: 哪一项跟着哪个属性涨, 除数, 换算
	_check(CharacterDB.DERIVED == {"attack": "str", "magic_attack": "int", "hp": "vit", "mp": "spi", "defense": "vit", "magic_defense": "spi"},
		"CHARACTER CONFIG: Strength drives physical attack, Intelligence magic attack, Vitality HP MAX and physical defense, Spirit MP MAX and magic defense")
	var divisors_ok := true
	for key in CharacterDB.DERIVED:
		divisors_ok = divisors_ok and CharacterDB.divisor(key) == 250.0
	_check(divisors_ok and CharacterDB.scaled(100.0, 0.0, "attack") == 100 and CharacterDB.scaled(100.0, 250.0, "attack") == 200 and CharacterDB.scaled(115.0, 50.0, "attack") == 138
		and CharacterDB.scaled(0.0, 300.0, "defense") == 0, "CHARACTER CONFIG: value x (1 + attribute / 250) - 250 points double it, 50 add a fifth (115 -> 138), nothing stays nothing")
	# 怪物的经验: 数值写在怪物表里(exp), 这里只有规则: 按怪物等级涨, 按等级差打折
	_check(MonsterDB.monster("slime").exp == 5 and MonsterDB.monster("ogre").exp == 12 and MonsterDB.monster("ogre_boss").exp == 75
		and CharacterDB.monster_exp(0.0, 1, 1) == 0 and CharacterDB.monster_exp(-3.0, 1, 1) == 0,
		"EXP: the monsters carry their exp in the monster table; a monster whose exp is not above 0 gives nothing")
	_check(CharacterDB.monster_exp(5, 1, 1) == 5 and CharacterDB.monster_exp(5, 3, 3) == 10 and CharacterDB.monster_exp(12, 1, 1) == 12
		and CharacterDB.monster_exp(75, 3, 5) == 150 and CharacterDB.monster_exp(75, 26, 26) == 1013,
		"EXP: a monster gives its exp, +50% per monster level (slime 5 -> 10 at Lv.3, the boss 75 -> 150 -> 1013)")
	_check(CharacterDB.monster_exp(5, 1, 1) == 5 and CharacterDB.monster_exp(5, 1, 6) == 5 and CharacterDB.monster_exp(12, 10, 15) == 66
		and CharacterDB.monster_exp(12, 10, 3) == 66 and CharacterDB.exp_factor(5) == 1.0 and CharacterDB.exp_factor(-7) == 1.0,
		"EXP: up to 5 levels above the monster the exp is still full, and monsters above the character are never discounted")
	_check(CharacterDB.monster_exp(12, 1, 7) == 11 and CharacterDB.monster_exp(12, 1, 8) == 10 and CharacterDB.monster_exp(12, 1, 11) == 6
		and CharacterDB.monster_exp(12, 1, 14) == 2 and CharacterDB.monster_exp(12, 1, 15) == 1 and CharacterDB.monster_exp(12, 1, 60) == 1
		and is_equal_approx(CharacterDB.exp_factor(14), 0.1) and is_equal_approx(CharacterDB.exp_factor(15), 0.1),
		"EXP: every level further below costs 10% (12 -> 11 -> 10 -> 6 -> 2), and it never drops under 10% (1)")
	# 怪物表里的经验都不小于 0; 技能 / 装备的等级要求都在上限之内
	var monsters_ok := true
	for id in MonsterDB.ids():
		monsters_ok = monsters_ok and MonsterDB.monster(id).exp >= 0
	var reach_ok := true
	for id in SkillDB.ids():
		reach_ok = reach_ok and SkillDB.skill(id).req_level <= top
	for id in ItemDB.ids():
		var def := ItemDB.item(id)
		reach_ok = reach_ok and (def.type != ItemDef.Type.EQUIPMENT or def.level <= top)
	_check(monsters_ok and reach_ok, "CHARACTER CONFIG: every monster in the monster table has an exp of 0 or more; every skill's and every piece of gear's level is within the cap (so everything can be reached)")

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	CharacterDB._reset()
	CharacterDB._parse({
		"max_level": 0,
		"bonus": 1,
		"exp": {"to_next": [50, 0, 30.5, "x", 20, 10], "gap": {"free": -1, "per_level": 1.5, "floor": -0.5, "extra": 1}},
		"level_up": {"sp": -5, "restore": "yes"},
		"stats": {"hp": {"base": -1, "per_level": "two"}, "attack": {"base": 0, "per_level": 0}, "str": "strong", "luck": {"base": 1}},
		"regen": {"hp": {"base": -1, "per_level": -2, "extra": 1}, "mp": "no", "stamina": {"base": 1}},
		"divisors": {"attack": 0, "hp": -5, "mana": 250},
		"monster_exp_per_level": "half",
	})
	CharacterDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := CharacterDB.errors
	_check(bad.size() == 27 and str(bad).contains("max_level") and str(bad).contains("regen.hp.base") and str(bad).contains("regen.mp") and str(bad).contains("stamina") and str(bad).contains("exp.to_next 要有 max_level - 1") and str(bad).contains("exp.gap.per_level")
		and str(bad).contains("level_up.restore") and str(bad).contains("不能都是 0") and str(bad).contains("divisors.attack"),
		"CHARACTER VALIDATION: all %d problems in the broken config are reported (expected 27)  %s" % [bad.size(), str(bad)])
	_check(CharacterDB.max_level() == 1 and CharacterDB.exp_to_next(1) == 0 and CharacterDB.sp_per_level() == 0 and CharacterDB.restores_on_level_up()
		and CharacterDB.regen("hp", 1) == 0.0 and CharacterDB.regen("hp", 9) == 0.0 and CharacterDB.regen("mp", 5) == 0.0 and CharacterDB.regen("stamina", 1) == 0.0,
		"CHARACTER VALIDATION: a broken cap falls back to Lv.1, broken rewards and a broken regen block to nothing")
	_check(CharacterDB.base_stat("hp", 1) == 0 and CharacterDB.base_stat("hp", 5) == 0 and CharacterDB.base_stat("str", 3) == 0 and CharacterDB.base_stat("no_such", 3) == 0,
		"CHARACTER VALIDATION: broken growth falls back to 0 at every level (unknown keys too)")
	_check(is_equal_approx(CharacterDB.divisor("attack"), 250.0) and is_equal_approx(CharacterDB.divisor("hp"), 250.0) and is_equal_approx(CharacterDB.divisor("mp"), 250.0),
		"CHARACTER VALIDATION: a broken or missing divisor falls back to 250")
	_check(CharacterDB.monster_exp(5.0, 1, 1) == 5 and CharacterDB.monster_exp(5.0, 1, 50) == 5 and CharacterDB.monster_exp(0.0, 1, 1) == 0
		and CharacterDB.exp_factor(10) == 1.0 and CharacterDB.exp_factor(0) == 1.0,
		"CHARACTER VALIDATION: broken data still answers queries without crashing (no growth per level, no level gap discount, a monster with 0 exp gives nothing)")
	# 重新读真正的配置
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	_check(CharacterDB.errors.is_empty() and CharacterDB.max_level() == top and CharacterDB.exp_to_next(1) == 60, "CHARACTER VALIDATION: the real config loads again after the broken one")

# ---------------------------------------------------------------- 经验和等级
## 杀怪得经验、攒够升级、升级回满 HP / MP 并给 SP、剩下的经验留给下一级、等级差、满级、死亡不扣经验、直接改等级也刷新能力
func _test_character_levels() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var book := player.skills
	var events: Array = []
	player.exp_gained.connect(func(n: int) -> void: events.append(["exp", n]))
	player.leveled_up.connect(func(to: int, gained: int, sp: int) -> void: events.append(["up", to, gained, sp]))
	var sp0: int = book.sp_left()
	_check(player.level == 1 and player.exp == 0 and is_equal_approx(player.exp_ratio(), 0.0) and player.inventory.level == 1, "EXP: a new player starts at Lv.1 with no exp")
	## 在房间里放一只 level 级的史莱姆(ogre = true 时是食人魔), 让玩家一击打死
	var kill := func(level: int, ogre := false) -> void:
		var m := _spawn_monster(main, "ogre" if ogre else "slime", Vector2(760, 464))
		m.level = level
		m.take_hit(player, Hitbox.new(player, _lethal_def()))
	kill.call(1)
	_check(player.exp == 5 and player.level == 1 and events == [["exp", 5]], "EXP: killing a Lv.1 slime gives its 5 exp (a twelfth of the way to Lv.2)")
	player.gain_exp(0)
	player.gain_exp(-50)
	_check(player.exp == 5 and events.size() == 1, "EXP: nothing, or a negative amount, changes nothing")
	# 差 5 点到经验表的第一个数(60): 再杀一只就升级。升级: HP / MP 回满, 给 SP, 四维按配置长
	player.gain_exp(50)
	_check(player.level == 1 and player.exp == 55 and events.size() == 2, "EXP: exp that does not reach the next step is simply kept (55 of 60)")
	player.hp = 40
	player.mp = 5.0
	var hp_max0: int = player.max_hp
	var mp_max0: int = player.max_mp
	kill.call(1)
	_check(player.level == 2 and player.exp == 0 and events.slice(2) == [["exp", 5], ["up", 2, 1, 100]], "LEVELS: when the exp reaches the table's first step (60) the character levels up")
	_check(player.max_hp > hp_max0 and player.hp == player.max_hp and player.max_mp > mp_max0 and is_equal_approx(player.mp, float(player.max_mp)), "LEVELS: leveling up fills HP and MP to the new, higher maximum")
	_check(player.strength == 5 and player.intelligence == 2 and player.vitality == 3 and player.spirit == 3 and player.attack_power == 114 and player.max_hp == 167
		and player.max_mp == 87 and player.magic_power == 101 and player.inventory.level == 2,
		"LEVELS: Lv.2 stats come from the config (Strength 5, Intelligence 2, Vitality 3, Spirit 3): attack 112 -> 114, HP MAX 150 -> 167, MP MAX 80 -> 87, Magic Attack 100 -> 101")
	_check(book.sp_left() == sp0 + 100, "LEVELS: a level-up hands out the configured SP (100)")
	# 多的经验留给下一级; 一次够升两级就连着升: 2 -> 3 要 70, 3 -> 4 要 85
	player.gain_exp(200)
	_check(player.level == 4 and player.exp == 45 and events.slice(4) == [["exp", 200], ["up", 4, 2, 200]] and book.sp_left() == sp0 + 300,
		"LEVELS: exp left over carries into the next level; enough for two levels goes up twice at once (2 -> 4, 45 left, 200 SP)")
	# 怪物的等级: 3 级的史莱姆给 10
	kill.call(3)
	_check(player.exp == 55, "EXP: a Lv.3 slime gives 10 (a monster's level raises its exp)")
	# 等级差: 人物比怪高 5 级以内全额, 再每级少一成, 最低一成
	player.level = 11
	kill.call(3)
	_check(player.exp == 62, "EXP: eight levels above a monster it gives 70% (10 -> 7)")
	player.level = 12
	kill.call(3)
	_check(player.exp == 68, "EXP: one level further down it is 60% (10 -> 6)")
	player.level = 20
	kill.call(3)
	kill.call(3)
	_check(player.exp == 70, "EXP: the discount bottoms out at 10% (10 -> 1)")
	player.level = 10
	kill.call(10, true)
	_check(player.exp == 136, "EXP: a monster of the character's own level gives full exp (Lv.10 ogre: 66)")
	# 经验是 0 的怪不给经验
	var n := events.size()
	var stray := _spawn_monster(main, "ogre", Vector2(760, 464))
	stray.exp = 0
	stray.take_hit(player, Hitbox.new(player, _lethal_def()))
	_check(player.exp == 136 and events.size() == n, "EXP: a monster whose exp is 0 gives nothing")
	# 死了不扣经验; 死着的时候升级不回血(复活的时候才回满)。10 -> 11 要 310, 11 -> 12 要 370, 12 -> 13 要 445: 1136 点经验升到 13 级剩 11
	player.hp = 77
	player.die()
	player.gain_exp(1000)
	_check(player.is_dead() and player.level == 13 and player.exp == 11 and player.hp == 77, "EXP: dying costs no exp, and a level-up while dead does not heal")
	player.reset(_at(main, Vector2(640, 464)))
	_check(not player.is_dead() and player.hp == player.max_hp and player.exp == 11, "EXP: the respawn comes back with full HP")
	# 直接改等级(测试 / 截图里用)和升级走同一条路: 能力按新等级重算, 穿戴等级跟着放开
	player.level = 30
	_check(player.strength == 145 and player.attack_power == 177 and player.max_hp == 789 and player.defense == 38 and player.max_mp == 342 and player.magic_power == 123
		and player.inventory.level == 30,
		"LEVELS: setting the level directly recomputes everything (Lv.30 in the starter kit: Strength 145 -> attack 177, HP MAX 789, defense 38, MP MAX 342, Magic Attack 123)")
	player.level = 999
	player.level = -4
	_check(player.level == 1 and player.inventory.level == 1 and player.attack_power == 112, "LEVELS: the level stays within 1 ~ max_level")
	# 满级: 经验不再进来, 进度是满的
	n = events.size()
	player.level = CharacterDB.max_level()
	player.gain_exp(999999)
	kill.call(1)
	_check(player.exp == 0 and player.level == CharacterDB.max_level() and is_equal_approx(player.exp_ratio(), 1.0) and events.size() == n, "LEVELS: at the cap no more exp comes in; the progress reads full")
	# Boss 用自己的经验(和掉落表一样, 写在怪物表里)。跟班刷不刷得出来看 Boss 房多大: Boss 的怪物值 500, 起点房上面摆一个
	# 3 x 2 的 Boss 房(600), 剩下的 100 正好 5 只史莱姆
	var d := _dungeon(main)
	var boss_cell := Vector2i(0, -2)
	d.build(DungeonLayout.from_rooms([RoomDef.new(START), RoomDef.new(boss_cell, Vector2i(3, 2))], START, boss_cell))
	d.jump_to(boss_cell)
	var boss_room := _room(main)
	var tables_ok: bool = boss_room.monsters.size() == 6 and _ids_of(boss_room)[0] == "ogre_boss"
	for m in boss_room.monsters:
		tables_ok = tables_ok and m.exp == (75 if m.def.id == "ogre_boss" else 5)
	_check(tables_ok, "EXP: the boss in a dungeon carries the boss's exp, the five slimes drawn in behind it the slime's")
	await _step(105)   # 等 Game 的复活计时器到点(上面死过一次), 免得它等一会儿去碰已经释放的玩家
	await _drop(main)

# ---------------------------------------------------------------- 自然回复
## HP / MP 的自然回复(和 DNF 一样): 按等级的基础值 x 体力 / 精神 x 回复量的加成(装备 / 增益 / 减益), 死了不回、满了不回、
## HP 的小数先攒着; 升级 / 通关 / 复活 / 读档回满, 换房间带着当前的走; 人物窗口里的两行、换语言
func _test_regen() -> void:
	# --- 配置: 按等级长, 不认的键是 0
	_check(is_equal_approx(CharacterDB.regen("hp", 1), 0.4) and is_equal_approx(CharacterDB.regen("mp", 1), 2.0)
		and is_equal_approx(CharacterDB.regen("hp", 11), 1.2) and is_equal_approx(CharacterDB.regen("mp", 11), 3.0) and is_equal_approx(CharacterDB.regen("hp", 0), 0.4),
		"REGEN CONFIG: the regen rates grow with the level (HP 0.4 -> 1.2 and MP 2 -> 3 a second from Lv.1 to Lv.11; a level under 1 reads as Lv.1)")
	_check(is_equal_approx(CharacterDB.regen("stamina", 5), 0.0) and CharacterDB.REGEN == ["hp", "mp"], "REGEN CONFIG: an unknown key regenerates nothing")
	# 整块不写 = 都不自然回复; 只写一项 = 另一项是 0(每次解析把每个键都重写一遍: 不经 _reset 连着喂两份, 只认后一份)
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	cfg.erase("regen")
	CharacterDB._reset()
	CharacterDB._parse(cfg)
	CharacterDB._loaded = true
	_check(CharacterDB.errors.is_empty() and CharacterDB.regen("hp", 5) == 0.0 and CharacterDB.regen("mp", 5) == 0.0, "REGEN CONFIG: a config without the regen block regenerates nothing, and is not a mistake")
	cfg = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	cfg["regen"].erase("hp")
	CharacterDB._parse(cfg)
	_check(CharacterDB.errors.is_empty() and CharacterDB.regen("hp", 5) == 0.0 and CharacterDB.regen("mp", 5) > 0.0, "REGEN CONFIG: writing only mp leaves HP at 0, even fed straight after another config")
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	_check(CharacterDB.errors.is_empty() and is_equal_approx(CharacterDB.regen("hp", 1), 0.4) and is_equal_approx(CharacterDB.regen("mp", 1), 2.0), "REGEN CONFIG: the real config is back")
	_check(ItemDB.STAT_INFO.get("hp_regen", {}) == {"name": "HP Regen", "kind": "pct"} and ItemDB.STAT_INFO.get("mp_regen", {}) == {"name": "MP Regen", "kind": "pct"}
		and ItemDB.STAT_INFO.has("hp_regen") and ItemDB.STAT_INFO.has("mp_regen") and ItemDB.format_stat("hp_regen", 50.0) == "+50%"
		and ItemDB.stat_name("hp_regen") == "HP Regen" and ItemDB.stat_name("mp_regen") == "MP Regen",
		"REGEN CONFIG: hp_regen / mp_regen are percentage stats (HP Regen / MP Regen)")

	# --- 1 级(体力 / 精神都是 0): 就是配置里的数
	var main := await _spawn_main()
	var player := _player(main)
	_pacify(main)
	_check(is_equal_approx(player.hp_regen, 0.4) and is_equal_approx(player.mp_regen, 2.0), "REGEN: at Lv.1, with no Vitality or Spirit, the rates are the configured ones (HP 0.4, MP 2 a second)")
	# 体力 / 精神放大恢复量: 和 HP MAX / MP MAX 同一个除数(250)
	player.level = 11
	_check(player.vitality == 30 and player.spirit == 30 and is_equal_approx(player.hp_regen, 1.2 * 1.12) and is_equal_approx(player.mp_regen, 3.0 * 1.12),
		"REGEN: Vitality and Spirit speed up regeneration with the divisor of HP MAX / MP MAX (Lv.11: 30 points = +12%%)  [hp %.4f, mp %.4f]" % [player.hp_regen, player.mp_regen])
	# 除数读的是各自的那一个: 把配置里的两个除数临时分开(HP 500 / MP 125)
	cfg = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	cfg["divisors"]["hp"] = 500
	cfg["divisors"]["mp"] = 125
	CharacterDB._reset()
	CharacterDB._parse(cfg)
	CharacterDB._loaded = true
	player._refresh_stats()
	_check(is_equal_approx(player.hp_regen, 1.2 * 1.06) and is_equal_approx(player.mp_regen, 3.0 * 1.24),
		"REGEN: the HP rate reads divisors.hp and the MP rate divisors.mp - the very divisors of HP MAX / MP MAX (split 500 / 125 here: x1.06 / x1.24)")
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	player._refresh_stats()
	player.apply_debuff({"name": "Test Frail", "time": 30.0, "stats": {"vit": -30, "spi": -15}}, player)
	_check(is_equal_approx(player.hp_regen, 1.2) and is_equal_approx(player.mp_regen, 3.0 * 1.06), "REGEN: Vitality / Spirit lost to a debuff slow it back down (Vitality 30 -> 0 leaves the bare configured HP rate)")
	player.debuffs.clear()
	# HP 是整数: 每秒不到 1 点先攒着, 够 1 点才加; MP 是小数, 每帧都加
	player.level = 1
	player.hp = 50
	player.mp = 40.0
	await _step(60)
	_check(player.hp == 50 and absf(player.mp - 42.0) < 0.01, "REGEN: MP comes back continuously; HP under a point a second is saved up first (after 1 s HP is still 50, MP 40 -> 42)")
	await _step(60)
	_check(player.hp == 50 and absf(player.mp - 44.0) < 0.01, "REGEN: ...and still nothing at 2 s (0.8 saved up): a point only comes once the savings reach a whole one")
	await _step(60)
	_check(player.hp == 51 and absf(player.mp - 46.0) < 0.01, "REGEN: after 3 s the saved-up HP has made one point (3 x 0.4 = 1.2 -> +1), MP is up 6")
	await _step(300)
	_check(player.hp == 53 and absf(player.mp - 56.0) < 0.01, "REGEN: after 8 s HP is up 3 (8 x 0.4 = 3.2), MP up 16")
	# 动不了手(眩晕)的时候照回
	player.apply_ailment({"kind": "stun", "chance": 100.0, "time": 1.0}, player)
	await _step(30)
	_check(player.is_disabled() and player.hp == 53 and absf(player.mp - 57.0) < 0.01, "REGEN: regeneration does not pause while the character cannot act (stunned, 0.5 s -> MP +1)")
	player.ailments.clear()
	# 满了就不回了; 满的时候攒着的零头清掉
	player.hp = player.max_hp - 1
	player.mp = float(player.max_mp) - 0.5
	await _step(180)
	_check(player.hp == player.max_hp and player.mp == float(player.max_mp) and player._regen_carry == 0.0, "REGEN: regeneration stops at the maximum, and what was saved up is dropped once full")
	await _step(120)
	player.hp -= 1
	await _step(30)
	_check(player.hp == player.max_hp - 1, "REGEN: a point lost after standing at full HP takes the whole 2.5 s again (nothing was saved up while full)")
	# 攒下的零头一次涌出来再多, 也不会溢出上限
	player.hp = player.max_hp - 1
	player._regen_carry = 2.5
	await _step(2)
	_check(player.hp == player.max_hp and player._regen_carry == 0.0, "REGEN: saved-up points never push HP over the maximum (three at once onto max - 1)")
	# 死了不回; restore() 不救死人(复活是重生的事)
	player.hp = 10
	player.mp = 3.0
	player.die()
	await _step(30)
	_check(player.is_dead() and player.hp == 10 and is_equal_approx(player.mp, 3.0), "REGEN: a dead character regenerates nothing")
	player.restore()
	_check(player.is_dead() and player.hp == 10 and is_equal_approx(player.mp, 3.0), "REGEN: restore() leaves the dead alone - coming back is the respawn's job")
	await _until(func() -> bool: return not player.is_dead(), 150)
	_check(not player.is_dead() and player.hp == player.max_hp and player.mp == float(player.max_mp), "REGEN: the respawn brings the character back with full HP and MP")
	# 升级回满听配置(level_up.restore): 关掉的时候升级只长上限, 当前的 HP / MP 跟着上限变多少、不回满
	player.hp = 40
	player.mp = 4.0
	var max0: int = player.max_hp
	var max_mp0: int = player.max_mp
	cfg = JSON.parse_string(FileAccess.get_file_as_string(CharacterDB.PATH))
	cfg["level_up"]["restore"] = false
	CharacterDB._reset()
	CharacterDB._parse(cfg)
	CharacterDB._loaded = true
	player.gain_exp(CharacterDB.exp_to_next(player.level))
	_check(player.level == 2 and player.hp == 40 + (player.max_hp - max0) and is_equal_approx(player.mp, 4.0 + float(player.max_mp - max_mp0)),
		"REGEN: with level_up.restore off a level-up only raises the maximum - current HP / MP grow by as much and no more (hp %d / %d, mp %.1f / %d)" % [player.hp, player.max_hp, player.mp, player.max_mp])
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	player.gain_exp(CharacterDB.exp_to_next(player.level))
	_check(CharacterDB.errors.is_empty() and player.level == 3 and player.hp == player.max_hp and player.mp == float(player.max_mp), "REGEN: with the real config (restore on) the level-up refills HP / MP as before")
	# 换房间带着当前的 HP / MP 走; 读档回满(不变)
	player.hp = 30
	player.mp = 3.0
	_dungeon(main).jump_to(Vector2i(1, 0))
	await _step(5)
	_check(player.hp == 30 and player.mp > 3.0 and player.mp < 4.0, "REGEN: changing rooms keeps the current HP / MP (no refill, only the usual regeneration)")
	player.hp = 30
	player.mp = 3.0
	player._regen_carry = 0.5
	player.apply_save(player.to_save())
	_check(player.hp == player.max_hp and player.mp == float(player.max_mp) and player._regen_carry == 0.0, "REGEN: loading a save still refills HP / MP - and drops what was saved up")
	await _drop(main)

	# --- 装备 / 增益 / 减益的回复量加成(百分比): 一只只在内存里的测试戒指
	main = await _spawn()
	player = _player(main)
	var inv := player.inventory
	ItemDB._parse_item({"id": "t_regen_ring", "name": "Regen Ring", "type": "equipment", "slot": "ring", "level": 1, "rarity": "common", "icon": "res://icon.svg", "stats": {"hp_regen": 50}})
	_check(ItemDB.errors.is_empty() and ItemDB.has("t_regen_ring"), "REGEN GEAR: a piece of gear may carry hp_regen in its stats")
	inv.add(ItemDB.item("t_regen_ring"))
	inv.equip_from(_ref_of(inv, "t_regen_ring"))
	_check(is_equal_approx(player.hp_regen, 0.6) and is_equal_approx(player.mp_regen, 2.0) and is_equal_approx(float(player.stat_bonuses["hp_regen"]), 50.0),
		"REGEN GEAR: the ring's HP Regen +50% speeds up the HP rate only (0.4 -> 0.6)")
	player.apply_debuff({"name": "Test Dry", "time": 30.0, "stats": {"hp_regen": -50, "mp_regen": -50}}, player)
	_check(is_equal_approx(player.hp_regen, 0.4) and is_equal_approx(player.mp_regen, 1.0),
		"REGEN GEAR: bonuses add up before the rate is scaled once - the debuff's -50% cancels the ring's +50% (HP back to 0.4), MP 2 -> 1")
	player._buffs["t_regen_buff"] = {"left": 30.0, "total": 30.0, "stats": {"mp_regen": 150}, "icon": "", "name": "Test Flow", "armor": false}
	player._refresh_stats()
	_check(is_equal_approx(player.mp_regen, 4.0), "REGEN GEAR: a buff's MP Regen +150% counts as well, net of the debuff (2 x (1 + (150 - 50) / 100) = 4)")
	player.apply_debuff({"name": "Test Wither", "time": 30.0, "stats": {"hp_regen": -200, "mp_regen": -400}}, player)
	_check(player.hp_regen == 0.0 and player.mp_regen == 0.0, "REGEN GEAR: regeneration never drops under 0, however heavy the debuff")
	player.hp = 40
	player.mp = 40.0
	await _step(60)
	_check(player.hp == 40 and is_equal_approx(player.mp, 40.0), "REGEN GEAR: at 0 nothing comes back at all")
	player.debuffs.clear()
	player._refresh_stats()
	_check(is_equal_approx(player.hp_regen, 0.6) and is_equal_approx(player.mp_regen, 5.0), "REGEN GEAR: without the debuffs the rates are back (ring and buff)")
	inv.unequip("ring")
	player._buffs.clear()
	player._refresh_stats()
	_check(is_equal_approx(player.hp_regen, 0.4) and is_equal_approx(player.mp_regen, 2.0), "REGEN GEAR: taking the ring off and the buff ending return to the bare rates")

	# --- 人物窗口: HP Regen / MP Regen 两行, 写成每分钟的数, 括号里是回复量的加成
	var ui: CanvasLayer = main.get_node("CharacterUI")
	await _mouse_move(Vector2(-200.0, -200.0))
	await _press("toggle_character")
	await _step(2)
	_check(ui.is_open() and ui._rows["hp_regen"]["value_slot"] and ui._rows["hp_regen"]["bonus_slot"] and ui._rows["mp_regen"]["bonus_slot"]
		and ui._rows["hp_regen"]["value"] == "24/min" and ui._rows["hp_regen"]["bonus"] == "" and ui._rows["mp_regen"]["value"] == "120/min" and ui._rows["mp_regen"]["bonus"] == "",
		"REGEN UI: the character window lists HP Regen and MP Regen per minute, nothing in brackets without gear")
	player.level = 11
	inv.equip_from(_ref_of(inv, "t_regen_ring"))
	player.apply_debuff({"name": "Test Dry", "time": 30.0, "stats": {"mp_regen": -50}}, player)
	await _step(2)
	_check(ui._rows["hp_regen"]["value"] == "121/min" and ui._rows["hp_regen"]["bonus"] == "(+50%)" and ui._rows["hp_regen"]["color"] == UiKit.GOOD
		and ui._rows["mp_regen"]["value"] == "101/min" and ui._rows["mp_regen"]["bonus"] == "(-50%)" and ui._rows["mp_regen"]["color"] == UiKit.BAD,
		"REGEN UI: the rows show the final rate per minute (Lv.11 with the ring: HP 1.2 x 1.12 x 1.5 -> 121) and the gear / debuff bonus in coloured brackets  [%s %s / %s %s]"
			% [ui._rows["hp_regen"]["value"], ui._rows["hp_regen"]["bonus"], ui._rows["mp_regen"]["value"], ui._rows["mp_regen"]["bonus"]])
	await _press("switch_language")
	await _step(2)
	_check(I18n.current() == "zh_CN" and ui._rows["hp_regen"]["value"] == "121/分钟" and ui._rows["mp_regen"]["value"] == "101/分钟", "REGEN UI: in Chinese the unit reads per minute (121/分钟)")
	await _press("switch_language")
	await _step(2)
	_check(I18n.current() == "en" and ui._rows["hp_regen"]["value"] == "121/min", "REGEN UI: ...and back in English")
	await _press("toggle_character")
	ItemDB._items.erase("t_regen_ring")
	_check(not ItemDB.has("t_regen_ring") and ItemDB.errors.is_empty(), "REGEN GEAR: the test ring is gone again from the item table")
	await _drop(main)

	# --- 通关回满(没有升级掺在中间)
	main = await _spawn()
	var game := _game(main)
	player = _player(main)
	await game.enter_dungeon(_make_dungeon("t_regen_clear", "Regen Clear", 1, 3, Vector2i(6, 5)), DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	player.level = 10
	player.hp = 30
	player.mp = 3.0
	var ups := [0]
	player.leveled_up.connect(func(_to: int, _gained: int, _sp: int) -> void: ups[0] += 1)
	await _clear_boss_room(main)
	_check(game.cleared.has("t_regen_clear") and ups[0] == 0 and not player.is_dead() and player.hp == player.max_hp and player.mp == float(player.max_mp),
		"CLEAR: clearing the dungeon refills HP and MP, like in DNF (no level-up in between)  [hp %d / %d, mp %.1f / %d]" % [player.hp, player.max_hp, player.mp, player.max_mp])
	await _drop(main)

# ---------------------------------------------------------------- 人物属性
## 四维 -> 攻防 / HP MAX / MP MAX 的换算(装备的四维、增益的四维); 魔法伤害按魔法攻击力 / 魔法防御力; 穿戴等级
func _test_character_stats() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var inv := player.inventory
	var hundred := AttackDef.make({"damage": 100, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var spell := AttackDef.make({"damage": 100, "magic": true, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})

	# 穿戴等级: 开局礼包里 6 级的疾行之靴, 1 级穿不上(什么都没动), 报出原因; 到了 6 级就能穿; 脱下来不受限
	var boots := _ref_of(inv, "swift_boots")
	var blocked: Array = []
	player.item_blocked.connect(func(def: ItemDef, why: String) -> void: blocked.append([def.id, why]))
	_check(not inv.equip_from(boots) and inv.equipped["shoes"].def.id == "leather_boots" and inv.stack_at(boots).def.id == "swift_boots" and blocked == [["swift_boots", "Requires Lv.6"]]
		and not inv.transfer(boots, Inventory.Ref.equip("shoes")) and blocked.size() == 2, "EQUIP LEVEL: gear above the character's level cannot be equipped, nothing moves, and the reason is reported")
	player.level = 6
	_check(inv.equip_from(boots) and inv.equipped["shoes"].def.id == "swift_boots" and inv.stack_at(boots).def.id == "leather_boots", "EQUIP LEVEL: once the character reaches the gear's level it goes on (the old boots go back to the bag)")
	player.level = 1
	_check(inv.unequip("shoes") and not inv.equipped.has("shoes"), "EQUIP LEVEL: taking gear off is never blocked, even below its level")

	# 1 级裸装 = 配置里的原值
	for slot in inv.equipped.keys().duplicate():
		inv.unequip(slot)
	_check(player.strength == 0 and player.intelligence == 0 and player.vitality == 0 and player.spirit == 0 and player.attack_power == 100 and player.magic_power == 100
		and player.max_hp == 100 and player.max_mp == 80 and player.defense == 0 and player.magic_defense == 0,
		"STATS: a naked Lv.1 character is exactly the configured base (attack 100, HP 100, MP 80, no defense, no attributes)")
	# 装备的四维: 余烬之刃(攻击 30, 力量 8)+ 猎手背心(防御 12, HP 25, 体力 3)+ 银耳环(攻击 6, HP 20, 精神 3)
	var wear := func(id: String) -> void:
		inv.add(ItemDB.item(id))
		inv.equip_from(_ref_of(inv, id))
	wear.call("ember_blade")
	wear.call("hunter_vest")
	wear.call("silver_earring")
	_check(player.strength == 8 and player.intelligence == 0 and player.vitality == 3 and player.spirit == 3 and player.stat_bonuses.get("str") == 8.0,
		"STATS: gear's attributes are summed into the four attributes (Strength 8, Vitality 3, Spirit 3)")
	_check(player.attack_power == roundi(136.0 * 1.032) and player.attack_power > 136 and player.magic_power == 100 and player.max_hp == roundi(165.0 * 1.012)
		and player.max_mp == roundi(80.0 * 1.012) and player.defense == roundi(12.0 * 1.012) and player.magic_defense == 0,
		"STATS: attributes scale the stats they drive: attack (100 + 36) x 1.032 = 140, HP MAX (100 + 65) x 1.012 = 167, MP MAX 80 x 1.012 = 81, defense 12 x 1.012 = 12; nothing drives Magic Attack yet")
	# 换一把力量更高的武器(月影军刀: 攻击 40, 力量 12): 整个攻击力都按新的力量放大
	inv.unequip("weapon")
	wear.call("moonlit_sabre")
	_check(player.strength == 12 and player.attack_power == roundi(146.0 * 1.048) and player.attack_power > 146, "STATS: more Strength scales the whole attack, not only the weapon's own numbers ((100 + 46) x 1.048 = 153)")
	# 增益给的四维和装备的加在一起; 到时间消失
	var rage := SkillDef.new()
	rage.id = "test_rage"
	rage.display_name = "Test Rage"
	rage.type = SkillDef.Type.BUFF
	rage.buff_time.base = 10.0
	var plus := SkillDef.Scaled.new()
	plus.base = 38.0
	rage.stats = {"str": plus}
	player._apply_buff(rage, 1)
	_check(player.strength == 50 and player.attack_power == roundi(146.0 * 1.2) and player.buffs().has("test_rage"), "STATS: a buff's attribute adds to the gear's (Strength 12 + 38 = 50: attack 146 x 1.2 = 175)")
	player._tick_buffs(11.0)
	_check(player.strength == 12 and player.attack_power == roundi(146.0 * 1.048) and player.buffs().is_empty(), "STATS: when the buff runs out its attribute goes with it")
	# 魔法: 智力 -> 魔法攻击, 精神 -> MP MAX 和魔法防御。26 级, 再穿上星蓝宝石(攻击 40, HP 60, 智力 16, 精神 12)和精炼锁甲(防御 62, HP 130, 体力 16, 魔法防御 12)
	player.level = 26   # 这两件是 16 / 26 级的装备(穿戴等级的要求是真的)
	inv.unequip("top")
	wear.call("tempered_chain")
	wear.call("star_sapphire")
	var str26 := 1.0 + 137.0 / 250.0
	var int26 := 1.0 + 66.0 / 250.0
	var vit26 := 1.0 + 91.0 / 250.0
	var spi26 := 1.0 + 90.0 / 250.0
	_check(player.strength == 137 and player.intelligence == 66 and player.vitality == 91 and player.spirit == 90
		and player.attack_power == roundi(186.0 * str26) and player.magic_power == roundi(100.0 * int26) and player.max_hp == roundi(715.0 * vit26)
		and player.max_mp == roundi(230.0 * spi26) and player.defense == roundi(62.0 * vit26) and player.magic_defense == roundi(12.0 * spi26),
		"STATS: at Lv.26 in attribute gear: Strength 137 -> attack 288, Intelligence 66 -> Magic Attack 126, Vitality 91 -> HP MAX 974 and defense 85, Spirit 90 -> MP MAX 313 and Magic Defense 16")
	_check(Hitbox.new(player, spell).damage() == player.magic_power and Hitbox.new(player, hundred).damage() == player.attack_power, "DAMAGE: a magic hit is scaled by Magic Attack, a physical one by Attack")
	_check(player.damage_taken(Hitbox.new(player, spell)) == roundi(float(player.magic_power) * 200.0 / (200.0 + float(player.magic_defense)))
		and player.damage_taken(Hitbox.new(player, hundred)) == roundi(float(player.attack_power) * 200.0 / (200.0 + float(player.defense))),
		"DAMAGE: magic damage taken is reduced by Magic Defense, physical damage by Defense")
	# 魔法攻击打到怪身上: 怪物没有魔法防御, 伤害 = 百分比 x 魔法攻击力
	var ogre := _spawn_monster(main, "ogre", Vector2(720, 464))
	ogre.max_hp = 5000
	ogre.hp = 5000
	player.global_position = _at(main, Vector2(620, 464))
	player.facing = 1
	await _step(3)
	var hp0 := ogre.hp
	_check(ogre.magic_defense == 0 and ogre.magic_power == 100 and ogre.damage_taken(Hitbox.new(player, spell)) == player.magic_power, "DAMAGE: monsters have no Magic Defense")
	player.start_attack(AttackDef.make({"duration": 0.4, "active_from": 0.1, "active_to": 0.2, "box": Rect2(6, 14, 80, 92), "damage": 50, "magic": true, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0}))
	await _step(14)
	_check(ogre.hp == hp0 - roundi(50.0 * float(player.magic_power) / 100.0), "DAMAGE: a magic attack hits a monster for its %% of the caster's Magic Attack (%d)" % (hp0 - ogre.hp))
	await _step(30)
	ogre.free()
	await _drop(main)

# ---------------------------------------------------------------- 人物的界面
## 底部的经验条; P 开关人物属性窗口; 三个窗口并排不遮挡; 窗口里的等级 / 经验 / 四维 / 能力跟着变;
## 装备等级不够时的提示; 手里拿着物品点人物窗口不扔; Esc 一次关一个; 满级
func _test_character_ui() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var inv := player.inventory
	var ui: CanvasLayer = main.get_node("CharacterUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var hud: CanvasLayer = main.get_node("HUD")
	var tooltip: PanelContainer = items._tooltip
	# 经验条: 屏幕最底下通着的一条, 在底部那一排(快捷栏 / 状态条 / 技能栏)的下面, 不接鼠标
	var bar: Rect2 = ui.exp_bar().get_global_rect()
	var quick: Rect2 = items.quick_bar().get_global_rect()
	var skill_bar: Rect2 = skills_ui._hotbar.get_global_rect()
	var vitals: Rect2 = hud.vitals_panel().get_global_rect()
	_check(bar.position.y >= 700.0 and bar.end.y <= 720.0 and bar.size.x >= 1200.0 and bar.position.y >= quick.end.y and not bar.intersects(quick) and not bar.intersects(skill_bar) and not bar.intersects(vitals),
		"EXP BAR: a thin bar along the very bottom of the screen, below the whole bottom row  [%s]" % str(bar))
	_check(ui.exp_bar().mouse_filter == Control.MOUSE_FILTER_IGNORE, "EXP BAR: it never takes the mouse")
	_check(ui.exp_bar().level == 1 and ui.exp_bar().exp == 0 and ui.exp_bar().needed == CharacterDB.exp_to_next(1), "EXP BAR: it shows the level and the exp toward the next one")
	# 底部那一排在经验条上面, 离屏幕底 22
	_check(is_equal_approx(quick.end.y, 720.0 - UiKit.BOTTOM) and is_equal_approx(skill_bar.end.y, quick.end.y) and is_equal_approx(vitals.end.y, quick.end.y) and quick.end.y < bar.position.y,
		"EXP BAR: the bottom row sits right above it, 22 px above the screen's bottom edge")
	# 升级: 经验条跟着跳到下一级; 头上报升级和 SP
	player.gain_exp(CharacterDB.exp_to_next(1) + 5)
	await _step(2)
	_check(player.level == 2 and ui.exp_bar().level == 2 and ui.exp_bar().exp == 5 and ui.exp_bar().needed == CharacterDB.exp_to_next(2), "EXP BAR: on a level-up it moves on to the next level's exp")
	_check(_floating(main, "LEVEL UP!  Lv.2") and _floating(main, "SP +100"), "LEVEL UP: the level-up and the SP that came with it are announced above the player")
	# 窗口: 开局关着, P 打开
	_check(not ui.is_open(), "CHARACTER UI: the window starts closed")
	await _press("toggle_character")
	await _step(4)
	_check(ui.is_open() and ui._level_label.text == "Lv.2" and ui._exp_label.text == "5 / 70  ·  7.14%", "CHARACTER UI: P opens the window; it shows the level and the exp numbers")
	var win: Rect2 = ui._window.get_global_rect()
	_check(is_equal_approx(win.position.x, 372.0) and win.end.x <= 628.0 and win.size.x <= 260.0 and is_equal_approx(win.end.y, 720.0 - UiKit.WINDOW_BOTTOM),
		"CHARACTER UI: the window sits in the column between the skill window and the inventory window, bottom aligned with the skill window  [%s]" % str(win))
	_check(ui._rows["str"]["value"] == "5" and ui._rows["int"]["value"] == "2" and ui._rows["vit"]["value"] == "3" and ui._rows["spi"]["value"] == "3" and ui._rows["str"]["bonus"] == "",
		"CHARACTER UI: the four attributes show the character's values, with no bonus in brackets when nothing adds to them")
	_check(ui._rows["attack"]["value"] == str(player.attack_power) and ui._rows["magic_attack"]["value"] == str(player.magic_power) and ui._rows["defense"]["value"] == str(player.defense)
		and ui._rows["hp"]["value"] == str(player.max_hp) and ui._rows["mp"]["value"] == str(player.max_mp), "CHARACTER UI: the derived stats show what the player actually has")
	_check(ui._rows["move_speed"]["bonus"] == "+3%" and ui._rows["attack_speed"]["bonus"] == "+0%" and ui._rows["basic"]["bonus"] == "+0%", "CHARACTER UI: percentage bonuses are listed as +3% / +0% / +0%")
	# 三个窗口同时开着: 一列一个, 互不遮挡
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _step(4)
	var inv_win: Rect2 = items._window.get_global_rect()
	var skill_win: Rect2 = skills_ui._window.get_global_rect()
	_check(items.is_open() and skills_ui.is_open() and ui.is_open() and skill_win.end.x <= win.position.x and win.end.x <= inv_win.position.x
		and not win.intersects(skill_win) and not win.intersects(inv_win) and not skill_win.intersects(inv_win), "CHARACTER UI: the skill, character and inventory windows can be open together, one column each, without covering each other")
	# 装备的四维和增益的四维: 括号里是加成, 正的绿、负的红; 脱下来 / 到时间就没了
	var wear := func(id: String) -> void:
		inv.add(ItemDB.item(id))
		inv.equip_from(_ref_of(inv, id))
	wear.call("ember_blade")
	await _step(2)
	_check(ui._rows["str"]["value"] == "13" and ui._rows["str"]["bonus"] == "(+8)" and ui._rows["str"]["color"] == UiKit.GOOD,
		"CHARACTER UI: attribute gear shows up as a green bonus in brackets (5 (+8))")
	var rage := SkillDef.new()
	rage.id = "test_rage"
	rage.display_name = "Test Rage"
	rage.type = SkillDef.Type.BUFF
	rage.buff_time.base = 10.0
	var less := SkillDef.Scaled.new()
	less.base = -2.0
	rage.stats = {"vit": less}
	player._apply_buff(rage, 1)
	await _step(2)
	_check(ui._rows["vit"]["value"] == "1" and ui._rows["vit"]["bonus"] == "(-2)" and ui._rows["vit"]["color"] == UiKit.BAD,
		"CHARACTER UI: a negative bonus shows in red (3 (-2))")
	player._tick_buffs(11.0)
	inv.unequip("weapon")
	await _step(2)
	_check(ui._rows["str"]["value"] == "5" and ui._rows["str"]["bonus"] == "" and ui._rows["vit"]["value"] == "3" and ui._rows["vit"]["bonus"] == "",
		"CHARACTER UI: the rows follow the player live (gear off, buff expired)")
	# 装备等级不够: 提示框里红字写明要几级; 右键穿不上, 头上飘原因; 到了等级就能穿
	var at := func(ref: Inventory.Ref) -> Vector2:
		return items.slot_view(ref).get_global_rect().get_center()
	var boots := _ref_of(inv, "swift_boots")
	await _mouse_move(at.call(boots))
	_check(tooltip.visible and items._tt_req.visible and items._tt_req.text == "Requires character Lv.6  (you are Lv.2)"
		and items._tt_hint.text == "Too high a level to equip yet  ·  drag out of the window to drop", "EQUIP LEVEL: the tooltip of gear above the character's level says so in red")
	await _mouse_click(at.call(boots), MOUSE_BUTTON_RIGHT)
	_check(inv.equipped["shoes"].def.id == "leather_boots" and _floating(main, "Requires Lv.6") and items.hand() == null, "EQUIP LEVEL: right-clicking it does not equip it; the reason floats above the player")
	player.level = 6
	await _mouse_move(Vector2(640.0, 150.0))
	await _mouse_move(at.call(boots))
	_check(not items._tt_req.visible and items._tt_hint.text == "Right-click to equip  ·  drag out of the window to drop", "EQUIP LEVEL: once the character is high enough the warning is gone")
	await _mouse_click(at.call(boots), MOUSE_BUTTON_RIGHT)
	_check(inv.equipped["shoes"].def.id == "swift_boots", "EQUIP LEVEL: ...and the gear goes on")
	# 手里拿着物品点人物属性窗口: 不算点到窗口外面, 不扔
	var free := Inventory.Ref.bag("equipment", 1)
	await _mouse_click(at.call(free))
	await _mouse_click(Vector2(win.position.x + 20.0, win.end.y - 20.0))
	var ground: Array[GroundItem] = _ground(player.get_parent())
	_check(items.hand() != null and ground.is_empty(), "CHARACTER UI: holding an item and clicking the character window does not throw the item away")
	await _mouse_click(Vector2(640.0, 150.0), MOUSE_BUTTON_RIGHT)
	_check(items.hand() == null and inv.equipped["shoes"].def.id == "swift_boots", "CHARACTER UI: setup - the item is back in its slot")
	# Esc 一次只关一个窗口: 物品栏、技能窗口、人物窗口
	await _press("ui_cancel")
	await _step(2)
	_check(not items.is_open() and skills_ui.is_open() and ui.is_open(), "CHARACTER UI: Esc closes the inventory first")
	await _press("ui_cancel")
	await _step(2)
	_check(not items.is_open() and not skills_ui.is_open() and ui.is_open(), "CHARACTER UI: ...then the skill window")
	await _press("ui_cancel")
	await _step(2)
	_check(not ui.is_open(), "CHARACTER UI: ...then the character window")
	await _press("toggle_character")
	await _press("toggle_character")
	_check(not ui.is_open(), "CHARACTER UI: P toggles it closed as well")
	# 说明面板里写了 P
	var listed := false
	for child in hud._help.get_children():
		listed = listed or (child is Label and child.text.contains("P  character"))
	_check(listed, "CHARACTER UI: the help panel lists the P key")
	# 满级: 经验写 MAX, 条是满的
	player.level = CharacterDB.max_level()
	await _press("toggle_character")
	await _step(4)
	_check(ui.is_open() and ui._exp_label.text == "MAX level" and ui.exp_bar().needed == 0 and ui._level_label.text == "Lv.%d" % CharacterDB.max_level() \
		and ui.exp_bar().percent_text() == "MAX" and ui.exp_bar().count_text() == "", "CHARACTER UI: at the cap the exp reads MAX (in the window, and in the bar at the bottom of the screen)")
	await _drop(main)

# ---------------------------------------------------------------- 特殊能力的配置
## 职业表 classes.json 每一档的 special 和 skills.json 里技能的 special: 读出来的值; special 写坏了每一处都报出来、换成能用的值;
## 技能的消耗和职业的配置要对得上(有特殊能力条的职业消耗不能超过上限; 没有特殊能力条的职业看不到、学不了要消耗它的技能, 不算错——天生具备的除外), 被动技能不能写
func _test_special_config() -> void:
	var gauge := JobDB.special("swordsman")
	_check(JobDB.errors.is_empty() and gauge != null and gauge.name == "Battle Aura" and gauge.max == 100.0 and gauge.color == Color("7cf2d8")
		and gauge.gain == {"hit": 4.0, "kill": 12.0, "hurt": 0.0, "cast": 6.0, "per_second": 0.0, "basic": 0.0} and gauge.decay_after == 8.0 and gauge.decay_per_second == 5.0,
		"SPECIAL CONFIG: the first class's special ability loads (Battle Aura, cap 100, +4 a hit, +12 a kill, +6 a cast, drains 5 a second after 8 s without a gain)  %s" % str(JobDB.errors))
	var burst := SkillDB.skill("aura_burst")
	_check(burst.special.at(1) == 50.0 and burst.special.at(5) == 50.0 and SkillDB.skill("rising_slash").special.at(1) == 0.0 and SkillDB.errors.is_empty(),
		"SPECIAL CONFIG: a skill's special cost is read like its MP cost, rank by rank; a skill without one costs nothing")

	# special 写坏了: 每一处都报出来(9 处), 换成能用的值
	_use_class_special({"name": "", "max": 0, "color": "blue", "gain": "lots", "decay": {"after": -1, "per_second": "x", "soon": 1}, "extra": 1})
	var bad := JobDB.errors
	_check(bad.size() == 9 and _reports(bad, "的 special 要有 name") and _reports(bad, "的 special.max 要 > 0") and _reports(bad, "的 special.color 不是 #rrggbb")
		and _reports(bad, "的 special.gain 不是一个对象") and _reports(bad, "的 special.gain 里至少要有一项 > 0") and _reports(bad, "的 special.decay.after")
		and _reports(bad, "的 special.decay.per_second") and _reports(bad, "不认识的字段") and JobDB.special("blade_god") != null,
		"SPECIAL VALIDATION: all %d problems in a broken special are reported (expected 9)  %s" % [bad.size(), str(bad)])
	var fixed := JobDB.special("swordsman")
	var no_gain := true
	for amount in fixed.gain.values():
		no_gain = no_gain and float(amount) == 0.0
	_check(fixed.max == 100.0 and fixed.color == Color.WHITE and fixed.decay_after == 0.0 and fixed.decay_per_second == 0.0 and fixed.gain.size() == CharacterDB.GAIN_SOURCES.size() and no_gain,
		"SPECIAL VALIDATION: broken values fall back to usable ones (cap 100, white, nothing gained from any source, no decay)")
	_use_class_special({"name": "No Gain", "max": 10})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "至少要有一项 > 0"), "SPECIAL VALIDATION: a gauge that could never fill is reported")
	_use_class_special({"name": "Flags", "max": 100, "gain": {"hit": true}, "decay": {"after": false}})
	_check(JobDB.errors.size() == 3 and _reports(JobDB.errors, "的 special.gain.hit 要是一个 >= 0 的数: 'true'") and _reports(JobDB.errors, "的 special.decay.after 要是一个 >= 0 的数: 'false'")
		and _reports(JobDB.errors, "至少要有一项 > 0"),
		"SPECIAL VALIDATION: true / false are not numbers in a gauge (a gain, a decay delay) - and a gain of true leaves nothing to gain")
	_use_class_special("nope")
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special 不是一个对象") and JobDB.special("swordsman") == null and JobDB.special("blood_lord") == null,
		"SPECIAL VALIDATION: a special that is not an object counts as no special ability - for the whole line under it")
	JobDB._reset()
	JobDB.ensure_loaded()

	# 技能的 special: 超过上限 / 写成负数 / 写在被动技能上, 各报一处; 写对了的原样留着
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var hit := {"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 30}
	data["skills"] = [
		{"id": "pays", "name": "Pays", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "special": 50, "hits": [hit]},
		{"id": "ranks", "name": "Ranks", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0], "max_rank": 5, "special": [50, 20], "hits": [hit]},
		{"id": "negative", "name": "Negative", "type": "attack", "icon": "res://icon.svg", "pos": [2, 0], "special": -5, "hits": [hit]},
		{"id": "on_passive", "name": "On Passive", "type": "passive", "icon": "res://icon.svg", "pos": [3, 0], "special": 10, "stats": {"atk": 1}},
		{"id": "cheers", "name": "Cheers", "type": "buff", "icon": "res://icon.svg", "pos": [4, 0], "special": 30, "heal": 10},
	]
	CharacterDB._reset()
	CharacterDB.ensure_loaded()
	SkillDB._reset()
	SkillDB._parse(data)
	SkillDB._loaded = true
	var bad_skills := SkillDB.errors
	_check(bad_skills.size() == 2 and _reports(bad_skills, "技能 'ranks' 的 special(最多 130) 超过了职业")
		and _reports(bad_skills, "技能 'negative' 的 special 在 1 级的值 要是一个 >= 0 的数"),
		"SKILL VALIDATION: a cost above the gauge's cap (Ranks needs 130 at its top rank) and a negative cost are each reported  %s" % str(bad_skills))
	_check(SkillDB.skill("pays").special.at(1) == 50.0 and SkillDB.skill("ranks").special.at(5) == 130.0 and SkillDB.skill("cheers").special.at(1) == 30.0
		and SkillDB.skill("negative").special.at(1) == 0.0 and SkillDB.skill("on_passive").special.at(1) == 0.0,
		"SKILL VALIDATION: well-formed costs are kept as written (a negative one is reported and held at 0); like mp / cooldown, special on a passive is ignored and leaves no cost")
	# 哪一档职业都没有特殊能力条, 却有技能要消耗它: 那些技能永远放不出来, 一个技能报一处
	_use_class_special({}, true)
	SkillDB._reset()
	SkillDB._parse(data)
	SkillDB._loaded = true
	var no_gauge := 0
	for e in SkillDB.errors:
		no_gauge += 1 if e.contains("没有特殊能力条") else 0
	_check(SkillDB.errors.size() == 5 and _reports(SkillDB.errors, "basic.styles.archer.charged") and no_gauge == 3 and SkillDB.skill("pays").special.at(1) == 50.0,
		"SKILL VALIDATION: each cost (Pays, Ranks, Cheers and the charged arrow) is reported once when no class has a gauge  %s" % str(SkillDB.errors))
	# 只有某一档职业学得了的技能, 只拿那一档(和它路线上的)职业来查: 别的路线的职业上限再小也和它无关
	var small: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JobDB.PATH))
	for c in small["classes"]:
		if str(c["id"]) == "swordsman":
			c["special"] = {"name": "Small", "max": 20}
	JobDB._reset()
	JobDB._loaded = true   # 先标上再解析(和 ensure_loaded 一个顺序)
	JobDB._parse(small)
	data["skills"].append({"id": "only_archers", "name": "Only Archers", "type": "attack", "icon": "res://icon.svg", "pos": [0, 1], "class": "archer", "special": 50, "hits": [hit]})
	SkillDB._reset()
	SkillDB._parse(data)
	SkillDB._loaded = true
	_check(_reports(SkillDB.errors, "'pays' 的 special") and not _reports(SkillDB.errors, "only_archers"),
		"SKILL VALIDATION: a class skill is checked against the classes that can learn it - the swordsman's small gauge (cap 20) has nothing to do with a skill only archers learn  %s" % str(SkillDB.errors))
	# 有的职业有特殊能力条、有的没有(女巫师没有): 没有的看不到、学不了要消耗它的技能, 不算错; 有条的照样查上限
	JobDB._reset()
	JobDB.ensure_loaded()
	SkillDB._reset()
	SkillDB._parse(data)
	SkillDB._loaded = true
	var no_bar := 0
	for e in SkillDB.errors:
		no_bar += 1 if e.contains("没有特殊能力条") else 0
	_check(not SkillDB.skill("pays").open_to("sorceress") and SkillDB.skill("pays").open_to("swordsman") and SkillDB.skill("pays").open_to("archer") and SkillDB.skill("on_passive").open_to("sorceress")
		and not _shown("sorceress", ["pays", true, "ranks", true, "cheers", true]) and _shown("sorceress", ["on_passive", true]) and no_bar == 0 and SkillDB.errors.size() == 2 and _reports(SkillDB.errors, "技能 'ranks' 的 special(最多 130) 超过了职业"),
		"SKILL VALIDATION: with the real class table - the sorceress has no gauge, everybody else does - the skills that cost special are not open to her (she neither sees nor learns them) and that is no error; the cap is still checked for those who have a gauge  %s" % str(SkillDB.errors))
	# 消耗正好等于上限的(60 = 弓箭手那条的上限): 花得起, 不报
	data["skills"].append({"id": "exact", "name": "Exact", "type": "attack", "icon": "res://icon.svg", "pos": [1, 1], "special": 60, "hits": [hit]})
	SkillDB._reset()
	SkillDB._parse(data)
	SkillDB._loaded = true
	_check(SkillDB.errors.size() == 2 and not _reports(SkillDB.errors, "'exact'") and SkillDB.skill("exact").open_to("archer") and not SkillDB.skill("exact").open_to("sorceress"),
		"SKILL VALIDATION: a cost exactly equal to a gauge's cap (60 - the archer's) is affordable and not reported  %s" % str(SkillDB.errors))
	# 天生具备的技能要消耗特殊能力、那一档职业却没有条: 进到那一档就学会了, 却永远放不出来——报出来(只报这一处)
	var with_hexer: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JobDB.PATH))
	with_hexer["classes"].append({"id": "hexer", "name": "Hexer", "from": "sorceress", "level": 5})
	with_hexer["classes"].append({"id": "hex_master", "name": "Hex Master", "from": "hexer", "level": 10})
	JobDB._reset()
	JobDB._loaded = true   # 先标上再解析(和 ensure_loaded 一个顺序)
	JobDB._parse(with_hexer)
	data["skills"].append({"id": "hex_gift", "name": "Hex Gift", "type": "attack", "icon": "res://icon.svg", "pos": [2, 1], "class": "hexer", "granted": true, "special": 30, "hits": [hit]})
	SkillDB._reset()
	SkillDB._parse(data)
	SkillDB._loaded = true
	var stuck := 0
	for e in SkillDB.errors:
		stuck += 1 if e.contains("没有特殊能力条") else 0
	_check(stuck == 1 and _reports(SkillDB.errors, "技能 'hex_gift' 天生具备、又要消耗特殊能力, 可职业 hexer 没有特殊能力条: 进到那一档就学会了, 却永远放不出来")
		and _reports(SkillDB.errors, "可职业 hexer 没有特殊能力条: 进到那一档就学会了, 却永远放不出来") and not _reports(SkillDB.errors, "谁都看不到它、学不了")
		and not SkillDB.skill("hex_gift").open_to("hexer") and _shown("hexer", ["hex_gift", false]) and _shown("hex_master", ["hex_gift", false])
		and SkillDB.granted_skills("hexer") == ["hex_gift"] and SkillDB.granted_skills("hex_master").is_empty() and SkillDB.errors.size() == 3,
		"SKILL VALIDATION: a granted skill that costs special on a class without a gauge is reported once, naming the class that grants it (not the class above it, which inherits the same lack) - it would be learnt for free on advancement and never go off; meanwhile neither class does even see it  %s" % str(SkillDB.errors))
	# 先把职业表换回来, 再重读技能表(反过来读的话, 真正的技能表会对着"没有特殊能力的职业"报一遍)
	JobDB._reset()
	JobDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()

# ---------------------------------------------------------------- 生命值 / 法力值 / 特殊能力条
## 底部一排的布局(物品快捷栏 | 状态条 | 技能栏, 整体居中), 三条状态条显示的值, 右上角的状态面板只在城里显示;
## 特殊能力条怎么涨(打中 / 打死 / 被打中 / 放技能 / 每秒)、怎么衰减、怎么花(技能的消耗), 没有特殊能力的角色没有那一条
func _test_vitals_hud() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var hud: CanvasLayer = main.get_node("HUD")
	var items: CanvasLayer = main.get_node("ItemUI")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var ch: CanvasLayer = main.get_node("CharacterUI")
	await _step(2)
	# 底部一排: 三块一样高、底边离屏幕底 22, 整排居中, 状态条在快捷栏和技能栏的正中间; 经验条在整排的下面
	var quick: Rect2 = items.quick_bar().get_global_rect()
	var vitals: Rect2 = hud.vitals_panel().get_global_rect()
	var bar: Rect2 = skills_ui._hotbar.get_global_rect()
	var exp: Rect2 = ch.exp_bar().get_global_rect()
	_check(quick.end.x < vitals.position.x and vitals.end.x < bar.position.x and is_equal_approx(vitals.position.x - quick.end.x, UiKit.ROW_GAP) and is_equal_approx(bar.position.x - vitals.end.x, UiKit.ROW_GAP),
		"VITALS: the vitals block sits between the item quick bar and the skill bar with equal gaps on both sides  [%s | %s | %s]" % [str(quick), str(vitals), str(bar)])
	_check(is_equal_approx(quick.position.y, vitals.position.y) and is_equal_approx(bar.position.y, quick.position.y) and is_equal_approx(quick.size.y, vitals.size.y)
		and is_equal_approx(bar.size.y, quick.size.y) and is_equal_approx(quick.size.y, UiKit.ROW_HEIGHT) and is_equal_approx(quick.end.y, 720.0 - UiKit.BOTTOM),
		"VITALS: the three blocks form one row of equal height, its bottom edge 22 px above the screen's bottom")
	_check(is_equal_approx((quick.position.x + bar.end.x) * 0.5, 640.0) and is_equal_approx(vitals.get_center().x, 640.0) and quick.position.x >= 16.0 and bar.end.x <= 1264.0,
		"VITALS: the row is centred on the screen with the vitals block dead in the middle, clear of both screen edges")
	_check(exp.position.y >= quick.end.y and not exp.intersects(quick) and not exp.intersects(vitals) and not exp.intersects(bar) and exp.end.y <= 720.0,
		"VITALS: the exp bar runs along under the whole row without touching it")
	# 三条: 生命值在上、法力值在中、特殊能力条在最下面, 一样宽、上下排着、在那一块里居中, 不接鼠标
	var hp = hud.hp_bar()
	var mp = hud.mp_bar()
	var sp = hud.special_bar()
	var r_hp: Rect2 = hp.get_global_rect()
	var r_mp: Rect2 = mp.get_global_rect()
	var r_sp: Rect2 = sp.get_global_rect()
	var inside := vitals.grow(-1.0)
	_check(sp != null and r_hp.end.y <= r_mp.position.y and r_mp.end.y <= r_sp.position.y and is_equal_approx(r_mp.position.y - r_hp.end.y, r_sp.position.y - r_mp.end.y)
		and r_hp.size.x == UiKit.VITALS_WIDTH and r_mp.size == r_hp.size and r_sp.size == r_hp.size and r_hp.position.x == r_mp.position.x and r_hp.position.x == r_sp.position.x
		and inside.encloses(r_hp) and inside.encloses(r_mp) and inside.encloses(r_sp) and is_equal_approx(r_hp.position.y - vitals.position.y, UiKit.PANEL_TOP) and is_equal_approx(vitals.end.y - r_sp.end.y, UiKit.PANEL_BOTTOM),
		"VITALS: HP on top, MP under it, the special ability bar at the bottom - equal width, stacked vertically, filling the block  [%s %s %s]" % [str(r_hp), str(r_mp), str(r_sp)])
	_check(hp.mouse_filter == Control.MOUSE_FILTER_IGNORE and mp.mouse_filter == Control.MOUSE_FILTER_IGNORE and sp.mouse_filter == Control.MOUSE_FILTER_IGNORE, "VITALS: the bars never take the mouse")
	_check(hp.caption == "HP" and not hp.translated and mp.caption == "MP" and not mp.translated and sp.caption == "Battle Aura" and sp.translated and sp.color == Color("7cf2d8"),
		"VITALS: HP / MP are plain abbreviations, the third bar carries the special ability's name (a translation key) and its colour")
	_check(hp.value == player.hp and hp.max_value == player.max_hp and hp.ratio() == 1.0 and mp.value == int(player.mp) and mp.max_value == player.max_mp
		and sp.value == 0 and sp.max_value == 100 and sp.ratio() == 0.0, "VITALS: the bars show what the player has - full HP / MP, the special ability empty at the start")
	_check(not hud.status_panel().visible, "VITALS: in town the top-right status panel (lane / hit stats, hit rule, minimap) is hidden")
	# 跟着人物走
	player.hp = 62
	player.mp = 10.5
	player.gain_special(60.0)
	await _step(2)
	_check(hp.value == 62 and is_equal_approx(hp.ratio(), 62.0 / float(player.max_hp)) and mp.value == 10 and sp.value == 60 and is_equal_approx(sp.ratio(), 0.6),
		"VITALS: the bars follow the player live (HP 62, MP shown as a whole number, the special ability at 60 / 100)")
	player.hp = -5
	await _step(2)
	_check(hp.value == 0 and hp.ratio() == 0.0, "VITALS: HP never shows below zero")
	player.hp = player.max_hp

	# 放一个技能 +6(测试数据)。斗气爆发要消耗 50: 不够时放不出来, 报原因, MP / 冷却都不动; 技能栏的格子变暗, 提示框写着消耗
	player.skills.add_sp(1000)
	player.level = 20
	for step: Array in [["rising_slash", 3], ["triple_slash", 3], ["charge_strike", 1], ["aura_burst", 1]]:
		for i in int(step[1]):
			player.skills.learn(step[0], player.level)
	player.skills.set_slot(0, "rising_slash")
	player.skills.set_slot(1, "aura_burst")
	var s0 := player.special
	var cast_ok := player.try_cast(0)
	_check(player.skills.is_learned("aura_burst") and cast_ok and is_equal_approx(player.special, s0 + 6.0), "SPECIAL: casting a skill raises the gauge by 6")
	await _step(40)
	var fails: Array = []
	player.skill_failed.connect(func(def: SkillDef, why: String) -> void: fails.append([def.id, why]))
	player.special = 0.0
	var mp0 := player.mp
	_check(not player.try_cast(1) and fails == [["aura_burst", "Not enough Battle Aura"]] and player.mp == mp0 and player.skills.cooldown_left("aura_burst") == 0.0
		and player.state != Entity.State.ATTACK, "SPECIAL COST: with an empty gauge the skill is not cast; MP and cooldown stay put, skill_failed names the gauge")
	player.special = 49.0
	_check(not player.try_cast(1) and fails.size() == 2 and player.special == 49.0, "SPECIAL COST: one point short is still not enough, and nothing is spent")
	await _step(1)
	_check(skills_ui.bar_slot(1).dimmed and not skills_ui.bar_slot(0).dimmed and _floating(main, "Not enough Battle Aura"), "SPECIAL COST: the bar slot dims while the gauge is too low, and the reason floats above the player")
	player.special = 50.0
	await _step(1)
	_check(not skills_ui.bar_slot(1).dimmed, "SPECIAL COST: ...and lights up again once the gauge can pay for it")
	mp0 = player.mp
	var before := player.special
	_check(player.try_cast(1) and player.state == Entity.State.ATTACK and player.skills.cooldown_left("aura_burst") > 11.0, "SPECIAL COST: with 50 in the gauge the skill goes off and starts its cooldown")
	_check(player.special == before - 50.0 + 6.0 and player.mp == mp0 - 5.0, "SPECIAL COST: the cast pays 50 from the gauge (the +6 for casting comes back at once: 50 -> 6) and 5 MP")
	await _drop(main)

	# 打中 +4、打死再 +12(测试数据): 一剑砍死一只史莱姆
	main = await _spawn_main()
	player = _player(main)
	hud = main.get_node("HUD")
	skills_ui = main.get_node("SkillUI")
	sp = hud.special_bar()
	var status: Rect2 = hud.status_panel().get_global_rect()
	var rule: Rect2 = hud._rule_label.get_global_rect()
	var minimap_column: Rect2 = hud._dungeon_column.get_global_rect()
	_check(hud.status_panel().visible and hud._rule_label.is_visible_in_tree() and status.encloses(rule) and not rule.intersects(minimap_column) and status.end.y <= 336.0,
		"VITALS: in a dungeon the status panel shows with the hit rule inside its left column, clear of the minimap column, ending above the ground (y <= 336)  [%s]" % str(status))
	var slime := _spawn_monster(main, "slime", Vector2(455, 416))
	player.global_position = _at(main, Vector2(400, 416))
	player.facing = 1
	slime.hp = 1
	await _step(2)
	await _tap("attack")
	var landed := await _until(func() -> bool: return slime.is_dead(), 30)
	await _step(1)   # 条每帧由 HUD 写: 等一帧再读
	_check(landed and is_equal_approx(player.special, 16.0) and sp.value == 16, "SPECIAL: landing a hit raises the gauge by 4, killing with it by another 12 (16)  [landed %s, special %.2f, bar %d, slime hp %d]" % [str(landed), player.special, sp.value, slime.hp])
	await _drop(main)

	# 每秒涨、到上限就停(换一份配置: 每秒 +10, 上限 50)
	_use_class_special({"name": "Test Gauge", "max": 50, "color": "#ffffff", "gain": {"per_second": 10}})
	_check(JobDB.errors.is_empty(), "SPECIAL: setup - the test gauges below are valid configs")
	main = await _spawn()
	player = _player(main)
	sp = main.get_node("HUD").special_bar()
	await _step(90)
	_check(sp != null and sp.caption == "Test Gauge" and player.max_special == 50.0 and absf(player.special - 15.0) < 0.2 and absi(sp.value - floori(player.special)) <= 1 and sp.max_value == 50,
		"SPECIAL: per_second adds to the gauge every second (15 after one and a half, give or take a frame), and the bar follows  [%.3f, bar %d]" % [player.special, sp.value])
	player.gain_special(1000.0)
	await _step(1)
	_check(is_equal_approx(player.special, 50.0) and player.special_ratio() == 1.0 and sp.value == 50 and sp.ratio() == 1.0, "SPECIAL: the gauge never goes past its cap")
	_check(not player.spend_special(60.0) and is_equal_approx(player.special, 50.0) and player.spend_special(50.0) and player.special == 0.0 and not player.spend_special(1.0) and player.spend_special(0.0),
		"SPECIAL: spending more than there is changes nothing and returns false; spending everything empties it; spending nothing is fine")
	await _drop(main)

	# 衰减(换一份配置: 1 秒不涨每秒掉 20)
	_use_class_special({"name": "Test Gauge", "max": 100, "color": "#ffffff", "gain": {"hit": 5}, "decay": {"after": 1.0, "per_second": 20}})
	main = await _spawn()
	player = _player(main)
	player.gain_special(30.0)
	await _step(30)
	_check(absf(player.special - 30.0) < 0.01, "SPECIAL: the gauge holds for the configured second after a gain")
	await _step(60)
	_check(absf(player.special - 20.0) < 0.5, "SPECIAL: after that it drains 20 a second (30 -> about 20 half a second later)")
	var drained: float = player.special
	player.gain_special(5.0)
	await _step(30)
	_check(absf(player.special - drained - 5.0) < 0.001, "SPECIAL: any gain restarts the decay timer (no drain for a second after it)")
	await _step(120)
	_check(player.special == 0.0 and player.special_ratio() == 0.0, "SPECIAL: it never drops below zero")
	# 重生清空
	player.gain_special(40.0)
	player.reset(player.global_position)
	_check(player.special == 0.0, "SPECIAL: respawning empties the gauge")
	await _drop(main)

	# 被打中 +3(换一份配置): 史莱姆砍中人物
	_use_class_special({"name": "Test Gauge", "max": 40, "color": "#ffffff", "gain": {"hurt": 3}})
	main = await _spawn_main()
	player = _player(main)
	slime = _spawn_monster(main, "slime", Vector2(455, 416))
	player.global_position = _at(main, Vector2(400, 416))
	slime.global_position = _at(main, Vector2(455, 416))
	slime.facing = -1
	await _step(2)
	var hp0: int = player.hp
	slime.start_attack(slime.attack)
	await _step(30)
	_check(player.hp < hp0 and is_equal_approx(player.special, 3.0), "SPECIAL: being hit raises the gauge by 3")
	await _drop(main)

	# 没有特殊能力的角色: 没有那一条, 生命值 / 法力值两条上下居中; 涨 / 花都不动
	_use_class_special({}, true)
	main = await _spawn()
	player = _player(main)
	hud = main.get_node("HUD")
	await _step(2)
	var block: Rect2 = hud.vitals_panel().get_global_rect()
	var only_hp: Rect2 = hud.hp_bar().get_global_rect()
	var only_mp: Rect2 = hud.mp_bar().get_global_rect()
	_check(JobDB.special(player.class_id) == null and not player.has_special() and player.max_special == 0.0 and hud.special_bar() == null,
		"VITALS: a character whose class has no special ability gets no third bar")
	_check(only_hp.end.y < only_mp.position.y and absf((only_hp.position.y - block.position.y - UiKit.PANEL_TOP) - (block.end.y - only_mp.end.y - UiKit.PANEL_BOTTOM)) <= 1.0
		and only_hp.position.y > block.position.y + UiKit.PANEL_TOP and hud.hp_bar().value == player.hp and hud.mp_bar().value == int(player.mp),
		"VITALS: ...and its HP and MP bars stack vertically, centred in the block  [%s %s]" % [str(only_hp), str(only_mp)])
	player.gain_special(30.0)
	_check(player.special == 0.0 and player.special_ratio() == 0.0 and not player.spend_special(1.0), "SPECIAL: a character without a special ability can neither gain nor spend any")
	await _drop(main)
	JobDB._reset()
	JobDB.ensure_loaded()

# ---------------------------------------------------------------- 怪物头顶的信息 / 大血条
## 怪物表里的 hp_bars(生命条分几层)读得对、写坏了报得出来; 生命分层的算法; 名字按等级差上色的规则; 房间刷怪时定下身份(普通 / 精英 / Boss);
## 头顶的等级 / 名字 / 生命条: 什么时候显示、画什么字、跟着包围盒走; HUD 上精英 / Boss 的大血条和进房间的出场提示; 换了语言跟着换
func _test_monster_tags() -> void:
	# 配置: 真正的表
	MonsterDB.ensure_loaded()
	var slime_def := MonsterDB.monster("slime")
	var boss_def := MonsterDB.monster("ogre_boss")
	_check(MonsterDB.errors.is_empty() and slime_def.hp_bars == 1 and MonsterDB.monster("ogre").hp_bars == 1 and boss_def.hp_bars == 3,
		"TAG CONFIG: hp_bars is read from the monster table - the test boss has three layers, a monster without the field has one")
	var lone := MonsterDB.spawn("ogre_boss")
	var small := MonsterDB.spawn("slime")
	var spawned: bool = lone != null and small != null and lone.hp_bars() == 3 and small.hp_bars() == 1
	if lone != null:
		lone.free()
	if small != null:
		small.free()
	_check(spawned, "TAG CONFIG: a spawned monster knows how many layers its HP bar has")

	# 写坏的 hp_bars: 每处都报出来, 换成 1; 旁边的未知字段照样报
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "slime", "name": "Slime", "hp": 30, "cost": 20, "hp_bars": 0},
		{"id": "ogre", "name": "Ogre", "hp": 100, "cost": 50, "hp_bars": 2.5},
		{"id": "ogre_boss", "name": "Ogre Boss", "scene": "res://scenes/ogre.tscn", "hp": 320, "cost": 500, "hp_bars": "three"},
		{"id": "ghost", "name": "Ghost", "scene": "res://scenes/slime.tscn", "hp": 10, "cost": 10, "hp_bars": 4, "hp_layers": 2},
	]})
	MonsterDB._loaded = true
	var bad := MonsterDB.errors
	var bar_errors := 0
	var unknown := false
	for e in bad:
		bar_errors += 1 if e.contains("的 hp_bars 要是") else 0
		unknown = unknown or e.contains("不认识的字段 'hp_layers'")
	_check(bad.size() == 4 and bar_errors == 3 and unknown
		and MonsterDB.monster("slime").hp_bars == 1 and MonsterDB.monster("ogre").hp_bars == 1 and MonsterDB.monster("ogre_boss").hp_bars == 1 and MonsterDB.monster("ghost").hp_bars == 4,
		"TAG VALIDATION: a zero / fractional / non-numeric hp_bars is reported and falls back to one layer, an unknown field beside it is still reported  [%d errors]" % bad.size())
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and MonsterDB.ids().has("ogre_boss"), "TAG VALIDATION: the real table loads again after the broken one")

	# 生命分几层: 每层 上限 / 层数, 上面几层先掉
	var probe := MonsterDB.spawn("ogre_boss")
	var layers_ok := probe != null
	if probe != null:
		var fills := func() -> Array:
			return [probe.hp_row_fill(0), probe.hp_row_fill(1), probe.hp_row_fill(2)]
		probe.max_hp = 300
		probe.hp = 300
		layers_ok = fills.call() == [1.0, 1.0, 1.0]
		probe.hp = 200
		layers_ok = layers_ok and fills.call() == [1.0, 1.0, 0.0]
		probe.hp = 150
		layers_ok = layers_ok and fills.call() == [1.0, 0.5, 0.0]
		probe.hp = 100
		layers_ok = layers_ok and fills.call() == [1.0, 0.0, 0.0]
		probe.hp = 1
		layers_ok = layers_ok and is_equal_approx(probe.hp_row_fill(0), 0.01) and fills.call().slice(1) == [0.0, 0.0]
		probe.hp = -20
		layers_ok = layers_ok and fills.call() == [0.0, 0.0, 0.0]
		# 上限不是层数的整数倍(300 / 3 = 100 一层; 这里 320 / 3)和上限比分层还小: 都按比例算
		probe.max_hp = 320
		probe.hp = 320
		layers_ok = layers_ok and fills.call() == [1.0, 1.0, 1.0]
		probe.hp = 100
		layers_ok = layers_ok and is_equal_approx(probe.hp_row_fill(0), 100.0 / 320.0 * 3.0) and fills.call().slice(1) == [0.0, 0.0]
		probe.max_hp = 2
		probe.hp = 1
		layers_ok = layers_ok and is_equal_approx(probe.hp_row_fill(0), 1.0) and is_equal_approx(probe.hp_row_fill(1), 0.5) and probe.hp_row_fill(2) == 0.0
		probe.free()
	_check(layers_ok, "TAG LAYERS: each layer holds max HP / layers and the top layers drain first (300 HP in 3 layers: 200 left = full / full / empty, 150 = full / half / empty, 1 = a sliver of the bottom one; 320 splits by ratio)")

	# 名字按和人物的等级差上色(真正的经验配置: 比人物低 5 级以内经验不打折)
	_check(MonsterTag.name_color(10, 10) == MonsterTag.WHITE and MonsterTag.name_color(13, 10) == MonsterTag.WHITE and MonsterTag.name_color(14, 10) == MonsterTag.YELLOW
		and MonsterTag.name_color(19, 10) == MonsterTag.YELLOW and MonsterTag.name_color(20, 10) == MonsterTag.RED and MonsterTag.name_color(40, 10) == MonsterTag.RED
		and MonsterTag.name_color(5, 10) == MonsterTag.WHITE and MonsterTag.name_color(4, 10) == MonsterTag.GRAY and MonsterTag.name_color(1, 10) == MonsterTag.GRAY
		and MonsterTag.rank_color(Monster.Rank.ELITE) == MonsterTag.ELITE and MonsterTag.rank_color(Monster.Rank.BOSS) == MonsterTag.BOSS,
		"TAG COLOUR: a monster's name is white within 3 levels either way, yellow from 4 levels above, red from 10 above, grey once it is low enough for reduced exp; elites and bosses have their own colours")
	_check(MonsterTag.BAR_WIDTH[Monster.Rank.ELITE] > MonsterTag.BAR_WIDTH[Monster.Rank.NORMAL] and MonsterTag.BAR_WIDTH[Monster.Rank.BOSS] > MonsterTag.BAR_WIDTH[Monster.Rank.ELITE]
		and MonsterTag.bar_height(Monster.Rank.NORMAL, 1) < MonsterTag.bar_height(Monster.Rank.ELITE, 1) and MonsterTag.bar_height(Monster.Rank.BOSS, 3) > MonsterTag.bar_height(Monster.Rank.BOSS, 1),
		"TAG SIZE: elites and bosses get a wider bar than normal monsters, and every extra HP layer makes it taller")

	# 进一个手工摆的地牢: 起点 -> 普通房(5 只史莱姆) -> 精英房(2 只食人魔) -> 3 x 2 的 Boss 房(Boss 500 + 5 只史莱姆跟班)
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var hud: CanvasLayer = main.get_node("HUD")
	var def := _make_dungeon("tags", "Tags", 1)
	def.elites = [_allow("ogre")]
	# Boss 房的锚格写在左上角(RoomDef 的第四个参数): 门只开在锚格相邻的房间之间, 精英房在它左边, 锚格得挨着精英房
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(START), RoomDef.new(Vector2i(1, 0)), RoomDef.new(Vector2i(2, 0), Vector2i.ONE, RoomDef.Kind.ELITE),
		RoomDef.new(Vector2i(3, 0), Vector2i(3, 2), RoomDef.Kind.BOSS, Vector2i.ZERO)], START, Vector2i(3, 0))
	await game.enter_dungeon(def, layout)
	await _settle(main)
	var d := _dungeon(main)
	var bar: Control = hud.big_bar()
	await _step(2)
	_check(not bar.visible and not hud._banner.text.begins_with("BOSS") and not hud._banner.text.begins_with("ELITE") and bar.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"BIG BAR: the start room shows neither a big bar nor an entry banner, and the bar never takes the mouse")
	_check((main.get_node("Battle") as BattleSpace).hit_landed.is_connected(hud._on_hit_landed) and main.get_node("FX").z_index > Monster.TAG_Z_INDEX,
		"TAG: the HUD listens to landed hits for the big bar, and the effects layer draws above the tags")

	# 普通房: 都是普通怪; 鼠标停在屏幕上方(不在任何怪身上)
	d.jump_to(Vector2i(1, 0))
	await _step(2)
	_pacify(main)
	await _mouse_move(Vector2(640.0, 40.0))
	var room := d.room
	_check(room.monsters.size() == 5 and room.monsters.all(func(m: Monster) -> bool: return m.rank == Monster.Rank.NORMAL and m.tag != null and m.tag.get_parent() == m),
		"TAG RANK: every monster of a normal room is a normal monster, each carrying its own tag  [%d monsters]" % room.monsters.size())
	_check(room.monsters.all(func(m: Monster) -> bool: return not m.tag.visible) and not bar.visible
		and not hud._banner.text.begins_with("ELITE") and not hud._banner.text.begins_with("BOSS"),
		"TAG: a normal monster's name and HP bar stay hidden until it is hit or hovered, and a normal room shows no big bar or banner")
	var slime := _spawn_monster(main, "slime", Vector2(560, 464))
	player.global_position = _at(main, Vector2(400, 464))
	player.facing = 1
	await _step(3)
	_check(slime.tag != null and not slime.tag.visible and slime.tag.text() == "Lv.1  Slime" and slime.tag.color_of(slime) == MonsterTag.WHITE,
		"TAG: a normal monster's tag reads out its level and translated name, white at the player's own level  [%s]" % (slime.tag.text() if slime.tag != null else "no tag"))
	slime.level = player.level + 4
	var yellow: bool = slime.tag.text() == "Lv.5  Slime" and slime.tag.color_of(slime) == MonsterTag.YELLOW
	slime.level = player.level + 10
	var red: bool = slime.tag.color_of(slime) == MonsterTag.RED
	slime.level = player.level
	_check(yellow and red and slime.tag.color_of(slime) == MonsterTag.WHITE, "TAG: four levels above the player the same monster's name turns yellow, ten above red, back to white in between")
	_check(slime.tag.global_position.y <= slime.bounds.position.y and absf(slime.tag.global_position.x - slime.bounds.get_center().x) <= 1.0
		and MonsterTag.hovered(slime, slime.bounds.get_center()) and not MonsterTag.hovered(slime, slime.bounds.get_center() + Vector2(400.0, 300.0)),
		"TAG: the tag floats above the sprite's bounding box, centred on it; the hover test is the bounding box grown a little")
	# 鼠标停在它身上: 显示; 挪开: 收起
	await _mouse_move(get_viewport().get_canvas_transform() * slime.bounds.get_center())
	var hovered: bool = slime.tag.visible
	await _mouse_move(Vector2(640.0, 40.0))
	_check(hovered and not slime.tag.visible, "TAG: hovering a monster shows its name and HP bar; moving the mouse away hides it again")
	# 被打中: 显示 LINGER 秒
	var weak := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	slime.take_hit(player, Hitbox.new(player, weak))
	await _step(1)
	var shown: bool = slime.tag.visible and slime.tag.linger() > MonsterTag.LINGER - 0.1
	await _step(60)
	_check(shown and slime.tag.visible and absf(slime.tag.linger() - (MonsterTag.LINGER - 1.0)) < 0.1, "TAG: being hit shows the tag for LINGER seconds (about 4 left after one second)  [%.2f]" % slime.tag.linger())
	await _step(300)
	_check(not slime.tag.visible, "TAG: ...and once that time has passed without another hit it hides again")
	slime.take_hit(player, Hitbox.new(player, weak))
	slime.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(1)
	_check(slime.is_dead() and is_instance_valid(slime.tag) and not slime.tag.visible, "TAG: a dead monster's tag goes away at once")

	# 精英房(地牢配了 elites): 固定 1 只精英排最前面(elite_count 不写 1), 绿名、头顶的信息一直显示; 后面是照普通房间取的小怪(白名)。
	# 大血条要打中一只精英才出来, 进房间时报一下精英的名字
	d.jump_to(Vector2i(2, 0))
	await _step(2)
	_pacify(main)
	await _mouse_move(Vector2(640.0, 40.0))
	room = d.room
	var ogre: Monster = room.monsters[0] if not room.monsters.is_empty() else null
	_check(room.monsters.size() >= 3 and room.monsters[0].rank == Monster.Rank.ELITE and room.monsters[0].def.id == "ogre" and room.monsters[0].tag.visible \
		and room.monsters[0].tag.color_of(room.monsters[0]) == MonsterTag.ELITE and room.monsters.slice(1).all(func(m: Monster) -> bool: return m.rank == Monster.Rank.NORMAL and not m.tag.visible),
		"TAG RANK: an elite room leads with its fixed elite - a green name, always shown - and fills the rest with normal monsters  [%d monsters]" % room.monsters.size())
	_check(hud._banner.text == "ELITE   ·   Ogre" and not bar.visible, "BIG BAR: entering the elite room announces its elites, but the big bar waits until one is hit  [%s]" % hud._banner.text)
	# 打中一只精英: 大血条跟着它
	player.global_position = _at(main, Vector2(460, 464))
	player.facing = 1
	ogre.global_position = _at(main, Vector2(560, 464))
	ogre.hp = ogre.max_hp - 40
	await _step(3)
	await _tap("attack")
	var landed := await _until(func() -> bool: return hud._elite == ogre, 40)
	await _step(1)
	_check(landed and bar.visible and bar.monster == ogre and bar.label() == "ELITE" and bar.title() == "  Lv.1  Ogre" and bar.count_text() == "%d / %d" % [ogre.hp, ogre.max_hp],
		"BIG BAR: hitting an elite puts it in the big bar - rank, level, name and HP numbers  [%s%s  %s]" % [bar.label(), bar.title(), bar.count_text()])
	_check(bar.get_global_rect().size.y == BigBar.height(1), "BIG BAR: an elite with a single HP layer gets the one-layer bar")
	ogre.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	_check(ogre.is_dead() and not bar.visible, "BIG BAR: when that elite dies the bar goes away until another one is hit")

	# Boss 房(3 x 2): 排最前面的是 Boss, 跟班是普通怪; 大血条一进房间就跟着 Boss, 横幅报 Boss
	d.jump_to(Vector2i(3, 0))
	await _step(2)
	_pacify(main)
	room = d.room
	var boss: Monster = room.monsters[0] if not room.monsters.is_empty() else null
	_check(boss != null and boss.rank == Monster.Rank.BOSS and boss.def.id == "ogre_boss" and boss.tag.visible and boss.tag.color_of(boss) == MonsterTag.BOSS and room.monsters.size() == 6
		and room.monsters.slice(1).all(func(m: Monster) -> bool: return m.rank == Monster.Rank.NORMAL and not m.tag.visible),
		"TAG RANK: in the boss room the first monster is the boss (orange name, always shown), the minions behind it are normal monsters  [%d monsters]" % room.monsters.size())
	var rect: Rect2 = bar.get_global_rect()
	var bottom_row: Rect2 = hud.vitals_panel().get_global_rect()
	_check(bar.visible and bar.monster == boss and bar.label() == "BOSS" and bar.title() == "  Lv.1  Ogre Boss" and bar.count_text() == "320 / 320" and hud._banner.text == "BOSS   ·   Ogre Boss",
		"BIG BAR: entering the boss room shows the boss in the big bar right away and announces it  [%s%s  %s]" % [bar.label(), bar.title(), bar.count_text()])
	_check(is_equal_approx(rect.get_center().x, 640.0) and is_equal_approx(rect.size.x, bar.WIDTH) and is_equal_approx(rect.end.y, bottom_row.position.y - bar.GAP_ABOVE_ROW)
		and is_equal_approx(rect.size.y, bar.height(3)) and not rect.intersects(bottom_row),
		"BIG BAR: the bar is centred above the bottom row, as tall as three HP layers, clear of the row  [%s]" % str(rect))
	boss.hp = 100
	await _step(2)
	_check(bar.count_text() == "100 / 320" and is_equal_approx(boss.hp_row_fill(0), 100.0 / 320.0 * 3.0) and boss.hp_row_fill(1) == 0.0 and boss.hp_row_fill(2) == 0.0,
		"BIG BAR: the bar follows the boss's HP - 100 of 320 is most of the bottom layer, the two above it empty  [%s]" % bar.count_text())
	boss.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	_check(boss.is_dead() and not bar.visible and not boss.tag.visible, "BIG BAR: when the boss dies its bar and its tag go away")
	d.jump_to(Vector2i(1, 0))
	await _step(2)
	_check(not bar.visible, "BIG BAR: leaving a room puts the bar away")

	# 没配 elites 的地牢: 精英房按普通房间刷, 刷出来的也是普通怪, 也不报精英
	d.def = _make_dungeon("plain", "Plain", 1)
	d.build(layout)
	d.jump_to(Vector2i(2, 0))
	await _step(2)
	_pacify(main)
	room = d.room
	_check(not room.monsters.is_empty() and room.monsters.all(func(m: Monster) -> bool: return m.rank == Monster.Rank.NORMAL and not m.tag.visible)
		and not hud._banner.text.begins_with("ELITE") and not bar.visible,
		"TAG RANK: in a dungeon without elite spawns the elite room is filled like a normal room - normal monsters, no elite banner  [%d monsters]" % room.monsters.size())

	# 换语言: 头顶的字和大血条里的字画的时候才翻译, 当场跟着换
	d.def = def
	d.build(layout)
	d.jump_to(Vector2i(3, 0))
	await _step(2)
	_pacify(main)
	boss = d.room.monsters[0]
	I18n.set_locale("zh_CN")
	var zh_boss: bool = boss.tag.text() == "Lv.1  食人魔首领" and bar.title() == "  Lv.1  食人魔首领" and bar.label() == "BOSS"
	d.jump_to(Vector2i(2, 0))
	await _step(2)
	_pacify(main)
	var zh_elite: bool = hud._banner.text == "精英   ·   食人魔" and d.room.monsters[0].tag.text() == "Lv.1  食人魔"
	I18n.set_locale("en")
	# 头顶的字每帧重画, 当场换回来; 已经报出来的横幅留着原来的字, 下一次进房间才用新语言
	var back: bool = d.room.monsters[0].tag.text() == "Lv.1  Ogre"
	d.jump_to(Vector2i(1, 0))
	await _step(2)
	d.jump_to(Vector2i(2, 0))
	await _step(2)
	_pacify(main)
	_check(zh_boss and zh_elite and back and hud._banner.text == "ELITE   ·   Ogre",
		"TAG I18N: switching the language renames the monsters on the spot (tags, the big bar, the next entry banner)")
	await _drop(main)

# ---------------------------------------------------------------- 通关结算画面
## 这一趟的记录(RunLog)和通关结算画面: 进地牢开一份, 记经验和捡起来的怪物掉落; 通关时弹出来(不锁人物, 之后接着捡的也记进去);
## 三个去向(再打一次 / 选择地下城 / 回城); 通关以后地牢里能开大地图; Esc 的次序; 没打过的地牢不弹; 换语言跟着换
func _test_clear_screen() -> void:
	# 测试用的地牢要有一个以上的房间: 再打一次(R)是按地牢的定义随机生成布局的, 只有一个房间的地牢一进来就通关, 不会弹结算
	var def := _make_dungeon("t_results", "Results Dungeon", 1, 3, Vector2i(6, 5))
	var expert := WorldDB.difficulty(1)
	var log := RunLog.new(def, expert, 3)
	var changes := [0]
	log.changed.connect(func() -> void: changes[0] += 1)
	_check(log.def == def and log.difficulty == expert and log.level_from == 3 and log.exp == 0 and log.loot_ids().is_empty() and not log.finished() and changes[0] == 0,
		"RUN: a new run is empty (no exp, no loot, not finished) and remembers its dungeon, its difficulty and the level it began at")
	await _step(120)
	_check(is_equal_approx(log.seconds(), 2.0) and log.time_text() == "0:02", "RUN: the clock starts when the run begins  [%s]" % log.time_text())
	log.add_exp(0)
	log.add_loot("slime_jelly", 0)
	_check(log.exp == 0 and log.loot_ids().is_empty() and changes[0] == 0, "RUN: gaining nothing changes nothing")
	log.add_exp(12)
	log.add_loot("slime_jelly", 2)
	log.add_loot("iron_scrap", 1)
	log.add_loot("slime_jelly", 3)
	_check(log.exp == 12 and log.loot_ids() == ["slime_jelly", "iron_scrap"] and log.loot_count("slime_jelly") == 5 and log.loot_count("iron_scrap") == 1 and log.loot_count("no_such_item") == 0 and changes[0] == 4,
		"RUN: exp adds up; loot of one kind merges into one line, the lines keep the order of first picking")
	_check(log.finish() and log.finished() and not log.finish(), "RUN: the clear finishes a run once")
	var frozen: float = log.seconds()
	await _step(60)
	log.add_exp(5)
	log.add_loot("iron_scrap", 1)
	_check(is_equal_approx(log.seconds(), frozen) and log.exp == 17 and log.loot_count("iron_scrap") == 2,
		"RUN: after the clear the clock has stopped, but exp and loot gained later are still recorded")

	# --- 进地牢开一份; 没通关什么都不弹, 大地图也开不了
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	var hud: CanvasLayer = main.get_node("HUD")
	var items: CanvasLayer = main.get_node("ItemUI")
	var map := _world_map(main)
	var clear_ui: ClearUI = main.get_node("ClearUI")
	_check(game.run == null and not clear_ui.is_open(), "RESULTS: in town there is no run and no results window")
	var results := [0]
	game.dungeon_results.connect(func(_run: RunLog) -> void: results[0] += 1)
	await game.enter_dungeon(def, DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	var run := game.run
	_check(run != null and run.def == def and run.difficulty == null and run.level_from == player.level and run.exp == 0 and run.loot_ids().is_empty() and not run.finished()
		and not clear_ui.is_open() and results[0] == 0,
		"RESULTS: entering a dungeon starts a run (the dungeon, the level the player came in at, nothing gained yet); nothing pops up")
	await _press("toggle_world_map")
	_check(not map.is_open() and not game.world_map_open and not clear_ui.is_open(), "RESULTS: before the clear the world map still cannot be opened inside a dungeon")

	# --- 经验和战利品: 怪死了, 得到的经验(等级差 / 难度算完之后的数)记进去; 它掉的东西捡起来才算战利品
	var gained := [0]
	player.exp_gained.connect(func(amount: int) -> void: gained[0] += amount)
	var loot_events: Array = []
	player.loot_picked.connect(func(d: ItemDef, n: int) -> void: loot_events.append([d.id, n]))
	DropDB._reset()
	DropDB._parse({
		"gear": {"chance": 1.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"monsters": [{"id": "t_results", "gear_chance": 1.0, "drops": [{"item": "slime_jelly", "chance": 1.0}]}],
	})
	DropDB._loaded = true
	var monsters := await _monsters_with(main, "slime")
	_check(not monsters.is_empty() and game.run == run, "RESULTS: setup - in a room with slimes, still the same run")
	var slime: Monster = null
	for m in monsters:
		if m.def != null and m.def.id == "slime":
			slime = m
	slime.drop_table = "t_results"
	slime.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(45)
	var world: Node2D = _room(main).world
	var lying := _ground(world)
	_check(run.exp == gained[0] and gained[0] > 0 and run.loot_ids().is_empty() and loot_events.is_empty() and lying.size() == 2
		and lying.all(func(g: GroundItem) -> bool: return g.dropped),
		"RESULTS: the killed monster's exp goes into the run; its two drops lie on the ground as monster drops but are not loot until picked up")
	## 等地上的东西落稳, 走到 item 旁边按 X 捡起来。返回捡没捡到。
	## 按 X 捡的是脚边最近的一件: 两件掉得近的时候站在它左边 30 px, 比它近的可能是另一件(偶发: 捡走的是另一件, 这一件还在)。
	## 所以挑一个站过去 item 最近的位置
	var pick := func(item: GroundItem) -> bool:
		await _step(2)
		if not is_instance_valid(item):
			return false
		player.velocity = Vector2.ZERO
		var beside := false
		for offset: Vector2 in [Vector2(-30.0, 0.0), Vector2(30.0, 0.0), Vector2(0.0, 30.0), Vector2(0.0, -30.0), Vector2(-55.0, 0.0), Vector2(55.0, 0.0), Vector2.ZERO]:
			player.global_position = item.landing_point() + offset
			if player.nearest_item() == item:
				beside = true
				break
		await _step(2)
		await _press("pick_up")
		return beside and not is_instance_valid(item)
	var gear: GroundItem = null
	var jelly: GroundItem = null
	for g in lying:
		if g.stack.def.id == "slime_jelly":
			jelly = g
		else:
			gear = g
	var gear_id: String = gear.stack.def.id if gear != null else ""
	var picked_gear: bool = await pick.call(gear)
	var picked_jelly: bool = await pick.call(jelly)
	_check(picked_gear and picked_jelly and loot_events == [[gear_id, 1], ["slime_jelly", 1]] and run.loot_ids() == [gear_id, "slime_jelly"],
		"RESULTS: picking up a monster's drops records them as loot, in the order picked")
	# 自己从物品栏扔出去的: 不是怪物掉的, 捡回来不记
	var jelly_before: int = run.loot_count("slime_jelly")
	var events_before: int = loot_events.size()
	player.drop_from_inventory(_ref_of(player.inventory, "slime_jelly"))
	await _step(45)
	var tossed := _ground(world)
	var tossed_ok := tossed.size() == 1 and not tossed[0].dropped
	var picked_tossed: bool = await pick.call(tossed[0])
	_check(tossed_ok and picked_tossed and loot_events.size() == events_before and run.loot_count("slime_jelly") == jelly_before and _ground(world).is_empty(),
		"RESULTS: an item thrown out of the inventory is not a monster drop; picking it back up is not loot")
	# 留在房间里的掉落, 换房间时收走、回来再放回: 还是怪物掉的, 那时捡起来照样算
	var cell: Vector2i = _dungeon(main).cell
	GroundItem.scatter(world, _room(main).arena, player.global_position, [ItemStack.new(ItemDB.item("slime_jelly"))])
	await _step(45)
	_dungeon(main).jump_to(START)
	await _step(2)
	_dungeon(main).jump_to(cell)
	_pacify(main)
	await _step(2)
	var back := _ground(_room(main).world)
	var back_ok := back.size() == 1 and back[0].dropped
	jelly_before = run.loot_count("slime_jelly")
	events_before = loot_events.size()
	var picked_back: bool = await pick.call(back[0])
	_check(back_ok and picked_back and loot_events.size() == events_before + 1 and run.loot_count("slime_jelly") == jelly_before + 1,
		"RESULTS: a drop left behind in a room is still a monster drop when the room is re-entered; picking it up then counts")
	DropDB._reset()
	DropDB.ensure_loaded()
	_check(DropDB.errors.is_empty(), "RESULTS: the real drop config is back in place")

	# --- 通关: 这一份记录收尾, 结算画面弹出来, 写的是这一趟的数
	await _clear_boss_room(main)
	_check(results[0] == 1 and clear_ui.is_open() and clear_ui.run() == run and run.finished() and _dungeon(main).is_cleared(),
		"RESULTS: clearing the boss room finishes the run and pops up the results window showing it")
	_check(hud._banner.text == "DUNGEON CLEAR", "RESULTS: the banner at that moment only says DUNGEON CLEAR - the ways out are on the results window")
	_check(clear_ui.title_text() == "DUNGEON CLEAR" and clear_ui.subtitle_text() == "Results Dungeon  ·  " + def.describe(),
		"RESULTS: the title names the clear, the line under it the dungeon  [%s]" % clear_ui.subtitle_text())
	var rows := clear_ui.rows()
	var level_line := "Lv.%d" % player.level if player.level == run.level_from else "Lv.%d  ->  Lv.%d" % [run.level_from, player.level]
	_check(rows["Time"] == run.time_text() and rows["EXP gained"] == "+%d" % gained[0] and run.exp == gained[0] and rows["Level"] == level_line,
		"RESULTS: the three lines show this run's time, exp and level  [%s | %s | %s]" % [rows["Time"], rows["EXP gained"], rows["Level"]])
	var first := clear_ui.loot_row(0)
	var second := clear_ui.loot_row(1)
	_check(clear_ui.loot_rows() == 2 and first["id"] == gear_id and first["name"] == ItemDB.item(gear_id).display_name and first["count"] == ""
		and second["id"] == "slime_jelly" and second["name"] == "Slime Jelly" and second["count"] == "x2" and second["color"] == ItemDB.rarity_color("common") and clear_ui.empty_text() == "",
		"RESULTS: the loot list shows what was picked up: the name in its rarity colour, the count when there is more than one")
	_check(clear_ui.retry_button().text == "R  play again" and clear_ui.choose_button().text == "Choose dungeon" and clear_ui.town_button().text == "B  back to town",
		"RESULTS: the buttons are the three ways out, with their keys read from the input map")
	_check(SkillDB.action_key("ui_cancel") == "Escape" and SkillDB.action_key("reset") == "R" and SkillDB.action_key("toggle_world_map") == "N"
		and clear_ui.hint_text() == "Escape  close      N  world map",
		"RESULTS: the hint line names the Esc key too - a built-in action (ui_cancel) only stores a key code, a project action a physical one  [%s]" % clear_ui.hint_text())
	_check(not player.input_locked and not game.transitioning, "RESULTS: the results window does not lock the player")
	var stood: Vector2 = player.global_position
	Input.action_press("move_right")
	await _step(10)
	Input.action_release("move_right")
	_check(player.global_position.x > stood.x + 20.0 and clear_ui.is_open(), "RESULTS: the player keeps walking while it is open")
	# 通关以后接着捡的也记进去, 画面跟着变(Boss 房里本来就有 Boss 掉的东西, 所以认准自己摆的那一件)
	var extra: GroundItem = GroundItem.scatter(_room(main).world, _room(main).arena, player.global_position, [ItemStack.new(ItemDB.item("iron_scrap"))])[0]
	await _step(45)
	var picked_more: bool = await pick.call(extra)
	_check(picked_more and clear_ui.is_open() and clear_ui.loot_rows() == 3 and clear_ui.loot_row(2)["name"] == "Iron Scrap" and run.loot_count("iron_scrap") == 1,
		"RESULTS: loot picked up after the clear joins the list while the window is open  [picked %s, %d rows, loot %s]" % [picked_more, clear_ui.loot_rows(), str(run.loot_ids())])
	await _step(60 * 3)
	_check(hud._banner.modulate.a < 0.01 and clear_ui.is_open(), "RESULTS: the banner fades after a moment; the results window stays")

	# --- Esc 一次只关一个窗口: 结算画面排在最后, 别的窗口开着时先关那些
	await _press("toggle_inventory")
	await _press("ui_cancel")
	_check(not items.is_open() and clear_ui.is_open(), "RESULTS: with the inventory open, Esc closes that first")
	await _press("ui_cancel")
	_check(not clear_ui.is_open() and clear_ui.run() == null and game.run == run and run.finished() and not game.menu_open, "RESULTS: the next Esc closes the results window (and does not open the system menu behind it); the finished run itself is still there")

	# --- 通关以后地牢里能开大地图(N); 关掉恢复控制
	await _press("toggle_world_map")
	_check(map.is_open() and game.world_map_open and player.input_locked and game.place is Dungeon and not game.transitioning, "RESULTS: after the clear N opens the world map inside the dungeon")
	await _press("ui_cancel")
	_check(not map.is_open() and not player.input_locked and game.run == run and not clear_ui.is_open(), "RESULTS: closing the map gives control back; no results window comes back")

	# --- R / 再打一次: 新的一趟, 记录从零开始; 结算画面开着的时候 R 照样管用(画面当场收起来)。
	# 这一段的黑屏过渡是 0(_spawn), 切换地点当场就做完了, 所以看的是结果
	var old: RunLog = run
	await _press("reset")
	await _settle(main)
	run = game.run
	_check(run != null and run != old and run.def == def and run.exp == 0 and run.loot_ids().is_empty() and not run.finished() and not clear_ui.is_open(),
		"RESULTS: the new run starts from zero, for the same dungeon")
	await _clear_boss_room(main)
	_check(clear_ui.is_open(), "RESULTS: setup - cleared again after R, the window is up (a random multi-room layout)")
	old = run
	await _press("reset")
	_check(not clear_ui.is_open() and game.run != old and game.run.exp == 0, "RESULTS: R works with the results window open: the window goes away and a new run starts from zero")
	await _settle(main)
	_check(not clear_ui.is_open() and not game.transitioning and not player.input_locked, "RESULTS: setup - the new run has settled, no window up")

	# --- 选择地下城: 结算画面上的按钮在地牢里打开大地图; Esc 关掉大地图, 结算画面还在; 再开一次, Enter 进另一个地牢
	await _clear_boss_room(main)
	run = game.run
	var here := _dungeon(main)
	await _mouse_click(clear_ui.choose_button().get_global_rect().get_center())
	_check(map.is_open() and game.world_map_open and player.input_locked and game.place == here and not game.transitioning and clear_ui.is_open(),
		"RESULTS: Choose dungeon opens the world map right inside the dungeon, input locked meanwhile")
	var target: GameData.DungeonDef = map.selected_dungeon()
	await _press("ui_cancel")
	_check(not map.is_open() and not player.input_locked and clear_ui.is_open() and game.run == run, "RESULTS: Esc closes the map; the results window is still up underneath")
	await _mouse_click(clear_ui.choose_button().get_global_rect().get_center())
	_check(map.is_open() and map.selected_dungeon() == target, "RESULTS: it opens again, still on the dungeon it had selected")
	await _mouse_click(map.enter_button().get_global_rect().get_center())
	await _settle(main)
	var next := _dungeon(main)
	_check(not map.is_open() and not clear_ui.is_open(), "RESULTS: Enter dungeon: the map and the results window are gone")
	_check(next != here and next.def == target and game.run != null and game.run.def == target and game.run.exp == 0 and game.area == WorldDB.area_of(target.id),
		"RESULTS: it goes straight into the chosen dungeon, with a new run for it")

	# --- 回城: 结算画面上的按钮 = B; 回到城镇, 这一带的记录不要了
	await _clear_boss_room(main)
	_check(clear_ui.is_open() and game.run != null and game.run.def == target, "RESULTS: setup - the chosen dungeon is cleared, its own results are up")
	await _mouse_click(clear_ui.town_button().get_global_rect().get_center())
	await _settle(main)
	_check(game.place is PlaceMap and not player.input_locked and not clear_ui.is_open() and game.run == null, "RESULTS: Back to town brings the player to town; the window and the run are gone")
	await game.enter_dungeon(target, null, WorldDB.difficulty(0))
	await _settle(main)
	await _press("back_to_town")
	await _settle(main)
	_check(game.place is PlaceMap and game.run == null, "RESULTS: B after a clear still works too")

	# --- 没打过的地牢不弹结算: 只有一个房间的布局一进来就通关(Boss 房里没刷过怪), 横幅照旧
	await _drop(main)
	main = await _spawn_main()
	game = _game(main)
	player = _player(main)
	hud = main.get_node("HUD")
	items = main.get_node("ItemUI")
	clear_ui = main.get_node("ClearUI")
	_check(_dungeon(main).is_cleared() and hud._banner.text == "DUNGEON CLEAR" and not clear_ui.is_open() and game.run != null and not game.run.finished(),
		"RESULTS: a dungeon that is cleared the moment it is entered (no monsters ever in the boss room) gets the banner but no results window")
	# 地牢原地重新 build = 新的一趟: 记录从零开始
	run = game.run
	run.add_exp(7)
	_dungeon(main).build(DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	_check(game.run != run and game.run.exp == 0 and not clear_ui.is_open(), "RESULTS: rebuilding the dungeon in place starts a fresh run")

	# --- 手里拿着物品点结算画面: 不算点到窗口外面, 不扔
	await _clear_boss_room(main)
	_check(clear_ui.is_open(), "RESULTS: setup - the results window is up")
	await _press("toggle_inventory")
	var free := Inventory.Ref.bag("equipment", 1)
	await _mouse_click(items.slot_view(free).get_global_rect().get_center())
	var panel: Control = clear_ui.panels()[0]
	var r := panel.get_global_rect()
	var lying_before: int = _ground(player.get_parent()).size()
	await _mouse_click(Vector2(r.position.x + 40.0, r.position.y + 30.0))
	var lying_after: Array[GroundItem] = _ground(player.get_parent())
	_check(items.hand() != null and lying_after.size() == lying_before and not items.confirm_open(),
		"RESULTS: holding an item and clicking the results window does not throw the item away  [%d -> %d on the ground]" % [lying_before, lying_after.size()])
	await _mouse_click(items.slot_view(free).get_global_rect().get_center())
	_check(items.hand() == null and items.is_open(), "RESULTS: setup - the item is back in its slot")

	# --- 换语言: 开着的结算画面跟着换
	I18n.set_locale("zh_CN")
	await _step(2)
	var zh_rows := clear_ui.rows()
	var zh: bool = clear_ui.title_text() == "地下城通关" and zh_rows.has("获得经验") and zh_rows["获得经验"] == "+%d" % game.run.exp and clear_ui.empty_text() == "没有捡到东西"
	zh = zh and clear_ui.retry_button().text == "%s  再打一次" % SkillDB.action_key("reset") and clear_ui.choose_button().text == "选择地下城" and clear_ui.town_button().text == "%s  回城" % SkillDB.action_key("back_to_town")
	I18n.set_locale("en")
	await _step(2)
	_check(zh and clear_ui.title_text() == "DUNGEON CLEAR" and clear_ui.empty_text() == "Nothing picked up" and clear_ui.choose_button().text == "Choose dungeon",
		"RESULTS: the open results window follows a language switch, and back")
	await _drop(main)

# ---------------------------------------------------------------- 通关重置技能冷却
## 和 DNF 一样, 通关地下城之后技能冷却重置: SkillBook.reset_cooldowns 只清冷却(不发 changed, 别的不动); 清空 Boss 房那一下冷却全没、当场能再放,
## 技能栏的遮罩跟着没了, HP / MP 回满(老规矩)而增益和消耗品的冷却是带着走的; 换房间 / 重打(R) / 回城 / 进另一个地牢 / 复活都不重置;
## 一进来就通关的单房间地牢也算通关
func _test_cooldown_reset() -> void:
	# --- SkillBook.reset_cooldowns: 冷却全清, 只清冷却
	var book := SkillBook.new()
	book.add_sp(100)
	book.learn("rising_slash", 1)
	book.set_slot(0, "rising_slash")
	book.learn("war_cry", 1)
	book.set_slot(1, "war_cry")
	book.toggle_lock("rising_slash")   # 升龙斩配了指令: 锁上
	book.start_cooldown(SkillDB.skill("rising_slash"))
	book.start_cooldown(SkillDB.skill("war_cry"))
	book.start_cooldown(SkillDB.skill("frost_sting"))   # 没学的技能也记着冷却: 按 id 记, 谁的都清
	var changes := [0]
	book.changed.connect(func() -> void: changes[0] += 1)
	var saved: Dictionary = book.to_save()
	_check(book.cooldown_left("rising_slash") > 3.9 and book.cooldown_left("war_cry") > 19.9 and book.cooldown_left("frost_sting") > 7.9,
		"COOLDOWN RESET: setup - two learned skills and one that is not learned are cooling down")
	book.reset_cooldowns()
	_check(book.cooldown_left("rising_slash") == 0.0 and book.cooldown_left("war_cry") == 0.0 and book.cooldown_left("frost_sting") == 0.0 and book._cooldowns.is_empty(),
		"COOLDOWN RESET: reset_cooldowns clears every skill's cooldown")
	_check(changes[0] == 0 and book.to_save() == saved,
		"COOLDOWN RESET: it touches nothing else - ranks, hot bar, SP and the command lock are as they were, and changed is not emitted")
	book.reset_cooldowns()
	_check(book._cooldowns.is_empty() and changes[0] == 0, "COOLDOWN RESET: calling it with nothing cooling down does nothing")
	book.start_cooldown(SkillDB.skill("rising_slash"))
	_check(book.cooldown_left("rising_slash") > 3.9, "COOLDOWN RESET: a cooldown started afterwards runs as usual")

	# --- 通关: 起点房里放一个攻击技能和一个增益技能, 换到 Boss 房喝一瓶药, 清空
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	book = player.skills
	var inv := player.inventory
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var items: CanvasLayer = main.get_node("ItemUI")
	book.learn("rising_slash", 1)
	book.set_slot(0, "rising_slash")
	book.learn("war_cry", 1)
	book.set_slot(1, "war_cry")
	var def := _make_dungeon("t_cd_clear", "Cooldown Clear", 1, 3, Vector2i(6, 5))
	await game.enter_dungeon(def, DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(2)
	_pacify(main)
	var casted: bool = player.try_cast(1)   # 战吼: 冷却 20 秒, 身上留着增益
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	casted = casted and player.try_cast(0)   # 升龙斩: 冷却 4 秒
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	book.start_cooldown(SkillDB.skill("frost_sting"))   # 不在技能栏上的
	var in_start := Vector3(book.cooldown_left("rising_slash"), book.cooldown_left("war_cry"), book.cooldown_left("frost_sting"))
	_check(casted and in_start.x > 3.0 and in_start.x < 4.0 and in_start.y > 18.5 and in_start.y < 20.0 and in_start.z > 7.9,
		"COOLDOWN RESET: setup - an attack skill, a buff skill and a third one are cooling down in the start room  [%.1f / %.1f / %.1f]" % [in_start.x, in_start.y, in_start.z])
	_dungeon(main).jump_to(BOSS)
	await _step(2)
	var after_room := Vector3(book.cooldown_left("rising_slash"), book.cooldown_left("war_cry"), book.cooldown_left("frost_sting"))
	_check(after_room.x > 0.0 and after_room.x < in_start.x and after_room.y < in_start.y and after_room.z < in_start.z,
		"COOLDOWN RESET: changing rooms keeps the cooldowns running - they only tick down")
	player.hp = 40
	_check(player.use_consumable(Inventory.Ref.quick(0)) and inv.cooldown_left("potion_hp_small") > 4.5,
		"COOLDOWN RESET: setup - a potion was used just before the clear, its cooldown is running")
	await _step(1)   # 技能栏 / 快捷栏每帧读冷却: 界面的 _process 跑过再读
	var slash_slot: SkillSlot = skills_ui.bar_slot(0)
	var cry_slot: SkillSlot = skills_ui.bar_slot(1)
	var potion_slot: ItemSlot = items.slot_view(Inventory.Ref.quick(0))
	_check(slash_slot.cooldown > 0.0 and cry_slot.cooldown > 0.0 and potion_slot.cooldown > 0.0,
		"COOLDOWN RESET: setup - the two skill slots and the potion's slot are covered while they cool down")
	await _clear_boss_room(main)
	var potion_left: float = inv.cooldown_left("potion_hp_small")
	_check(game.cleared.has("t_cd_clear") and _dungeon(main).is_cleared() and player.buffs().has("war_cry"), "COOLDOWN RESET: setup - the boss room is cleared, the buff is still on")
	_check(book.cooldown_left("rising_slash") == 0.0 and book.cooldown_left("war_cry") == 0.0 and book.cooldown_left("frost_sting") == 0.0 and book._cooldowns.is_empty(),
		"COOLDOWN RESET: clearing the dungeon resets every skill's cooldown, like in DNF - the attack skill, the buff skill and the one not on the hot bar")
	_check(potion_left > 4.0, "COOLDOWN RESET: ...but a potion's cooldown is not touched (the rule names skill cooldowns only)  [%.1f s left]" % potion_left)
	_check(player.hp == player.max_hp and player.mp == float(player.max_mp), "COOLDOWN RESET: ...while HP / MP are refilled, as before")
	await _step(1)
	_check(skills_ui.bar_slot(0).cooldown == 0.0 and skills_ui.bar_slot(1).cooldown == 0.0 and items.slot_view(Inventory.Ref.quick(0)).cooldown > 4.0,
		"COOLDOWN RESET: the bars follow - the covers on the two skill slots are gone, the potion's slot on the quick bar is still covered")

	# --- 冷却到点那一帧的浮点残差不能把格子卡在"还剩 1 秒"(任务 55 查出来的老问题): 冷却按物理帧数算(SkillBook._now), 到点那一帧
	#     "什么时候能再用 - 现在"会剩一个 1e-13 那样的正数, 下一帧才是真正的 0; 格子的 cooldown 拿 is_equal_approx 当"没变就不重画"的守卫,
	#     0 和残差约等于相等——只看约等的话这一格就一直画着 1 秒(没有遮罩), 直到下次再用这个技能
	var probe := ItemSlot.new()
	probe.cooldown = 1.0 / 60.0
	probe.cooldown = 1e-13   # 到点那一帧读到的
	var took_residue: bool = probe.cooldown == 1e-13
	probe.cooldown = 0.0     # 下一帧: 和残差约等于相等
	var took_zero: bool = probe.cooldown == 0.0
	probe.cooldown = 2.0     # 对照: 差得多的照旧换掉
	var probe_ok := took_residue and took_zero and probe.cooldown == 2.0
	probe.free()
	_check(probe_ok, "COOLDOWN: a slot takes the 0 that follows the float residue at the end of a cooldown - with only the about-equal guard the seconds would stay at 1 on it until the skill is used again")
	# 技能栏跟着技能书每帧读冷却的那条路: 人造一个 6 帧之后到点、到点那一帧剩残差的冷却, 一帧一帧看格子上的数
	var residue: float = maxf(1e-13, book._now() * 2.5e-15)   # 十来个最小精度单位: 比"到点那一帧的舍入误差"大, 又远在约等的范围里
	book.set_cooldown("rising_slash", SkillDB.skill("rising_slash").cooldown, 0.1 + residue)
	var saw_cover := false
	var saw_residue := false
	var residue_slot: SkillSlot = skills_ui.bar_slot(0)
	for i in 12:
		await _step(1)
		var shown: float = residue_slot.cooldown
		if shown > 1e-9:
			saw_cover = true      # 还在冷却
		elif shown > 0.0:
			saw_residue = true    # 到点那一帧的残差(取整是 1 秒)
	var slot_clear: bool = residue_slot.cooldown == 0.0
	book._cooldowns.erase("rising_slash")
	_check(saw_cover and saw_residue and slot_clear,
		"COOLDOWN: on the hot bar the residue shows for the one frame it exists and the slot is clear again on the next frames - it no longer keeps showing 1 second on a skill that is ready  [covered %s / residue %s]" % [str(saw_cover), str(saw_residue)])

	_check(player.try_cast(0) and player.state == Entity.State.ATTACK and book.cooldown_left("rising_slash") > 3.0 and player.mp < float(player.max_mp),
		"COOLDOWN RESET: the skill goes off again right after the clear")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	casted = player.try_cast(1)   # 再放一次战吼: 接下来的几条路看它的 20 秒冷却
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	var cry: float = book.cooldown_left("war_cry")

	# --- 带着走: 通关之后再放的技能, 重打(R, 中间没有通关)/ 回城 / 进另一个地牢都不重置——只有通关那一下重置
	await _press("reset")
	await _settle(main)
	var after_retry: float = book.cooldown_left("war_cry")
	_check(casted and cry > 19.0 and game.run != null and game.run.def == def and not _dungeon(main).is_cleared() and after_retry > 17.0 and after_retry < cry,
		"COOLDOWN RESET: R starts a new run with no clear in between - the cooldown just keeps running (entering a dungeon does not reset)  [%.1f -> %.1f]" % [cry, after_retry])
	await _press("back_to_town")
	await _settle(main)
	var after_town: float = book.cooldown_left("war_cry")
	_check(game.place is PlaceMap and after_town > 16.0 and after_town < after_retry, "COOLDOWN RESET: going back to town keeps it running too  [%.1f]" % after_town)
	var other := _make_dungeon("t_cd_other", "Cooldown Other", 1, 3, Vector2i(6, 5))
	await game.enter_dungeon(other, DungeonLayout.from_cells(CROSS, START, BOSS))
	await _step(3)
	var after_enter: float = book.cooldown_left("war_cry")
	_check(_dungeon(main).def == other and not _dungeon(main).is_cleared() and after_enter > 15.0 and after_enter < after_town,
		"COOLDOWN RESET: entering another dungeon does not reset it either - only the clear does  [%.1f]" % after_enter)
	await _drop(main)

	# --- 一进来就通关的地牢(Boss 房没刷怪)也算通关: 在城镇里放的技能, 进去那一下冷却就没了
	main = await _spawn()
	game = _game(main)
	player = _player(main)
	book = player.skills
	book.learn("war_cry", 1)
	book.set_slot(0, "war_cry")
	casted = player.try_cast(0)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	_check(casted and book.cooldown_left("war_cry") > 19.0, "COOLDOWN RESET: setup - a skill cast in town is cooling down")
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	await _step(3)
	_check(_dungeon(main).is_cleared() and not _dungeon(main).room.had_monsters and book.cooldown_left("war_cry") == 0.0,
		"COOLDOWN RESET: a dungeon that is cleared the moment it is entered (nothing ever spawned in the boss room) resets the cooldowns as well")

	# --- 复活不是通关: 冷却照走(免费的自动复活重置冷却等于死了反而赚; 复活币另算)
	casted = player.try_cast(0)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	var before_death: float = book.cooldown_left("war_cry")
	player.die()
	await _until(func() -> bool: return not player.is_dead(), 150)
	var after_respawn: float = book.cooldown_left("war_cry")
	_check(casted and before_death > 19.0 and not player.is_dead() and after_respawn > 16.5 and after_respawn < before_death,
		"COOLDOWN RESET: coming back from death is not a clear - the cooldown keeps running through the respawn  [%.1f -> %.1f]" % [before_death, after_respawn])
	await _drop(main)

## 正常游玩和 --dev 的布局分别验。真实输入从空技能栏进入，走完学习、拖放和卸下。
func _test_battle_hud() -> void:
	var cuts := {}
	var complete := true
	for id in SkillDB.ids():
		var icon := RealmArt.skill_icon(id, "") as AtlasTexture
		if icon == null or icon.atlas == null or not Rect2(Vector2.ZERO, icon.atlas.get_size()).encloses(icon.region):
			complete = false
			continue
		cuts[[icon.atlas, icon.region]] = true
	_check(complete and cuts.size() == SkillDB.ids().size(), "BATTLE HUD: every skill has a distinct, valid atlas region")
	var fallback := SkillDB.skill("rising_slash").icon
	_check(RealmArt.skill_icon("_no_art", fallback) == UiKit.icon(fallback), "BATTLE HUD: an unmapped skill keeps its configured icon")
	_check(BattleTrim.cooldown_label(0.0) == "" and BattleTrim.cooldown_label(0.01) == "0.1"
		and BattleTrim.cooldown_label(0.32) == "0.4" and BattleTrim.cooldown_label(2.2) == "3", "BATTLE HUD: round up to tenths in the last second, clear only at zero")
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	var hud: CanvasLayer = main.get_node("HUD")
	var items: CanvasLayer = main.get_node("ItemUI")
	var ui: CanvasLayer = main.get_node("SkillUI")
	var ch: CanvasLayer = main.get_node("CharacterUI")
	await _step(4)
	var quick: Rect2 = items.quick_bar().get_global_rect()
	var vitals: Rect2 = hud.vitals_panel().get_global_rect()
	var bar: Rect2 = ui._hotbar.get_global_rect()
	var exp: Rect2 = ch.exp_bar().get_global_rect()
	var badge: BattleTrim.Medallion = hud._medallion
	_check(vitals.end.y <= 110 and vitals.end.x < 390 and badge.get_global_rect().intersects(vitals)
		and badge.mouse_filter == Control.MOUSE_FILTER_IGNORE, "BATTLE HUD: the portrait overlaps only the root of the top-left ribbons")
	_check(quick.end.x < bar.position.x and bar.end.x < exp.position.x and bar.position.y > 625
		and absf(bar.get_center().x - 640.0) <= 1 and quick.end.y <= 701 and exp.end.y <= 701, "BATTLE HUD: centered skills clear both consumables and XP")
	var empty := true
	for i in SkillBook.SLOT_COUNT:
		var view: SkillSlot = ui.bar_slot(i)
		empty = empty and view.combat_slot and view.size == Vector2.ONE * 56 and view.key_label == SkillDB.slot_key(i) and view.skill == null
	_check(empty, "BATTLE HUD: six empty, full-size slots keep the mapped keys without spending SP")
	var slot: SkillSlot = ui.bar_slot(0)
	var target := slot.get_global_rect().get_center()
	var sp := player.skills.sp_left()
	await _mouse_click(target)
	await _step(4)
	_check(ui.is_open() and sp == player.skills.sp_left(), "BATTLE HUD: clicking an empty slot opens the tree without learning anything")
	if not ui.is_open():
		await _press("toggle_skills")
		await _step(4)
	var rs: SkillSlot = ui.tree_slot("rising_slash")
	await _mouse_click(rs.get_global_rect().position + SkillSlot.PLUS.get_center())
	await _mouse_drag(rs.get_global_rect().get_center(), target)
	_check(slot.skill == rs.skill and slot.rank == 1 and player.skills.slot_skill(0) == "rising_slash", "BATTLE HUD: learn and drag a skill from the tree")
	await _press("toggle_skills")
	player.skills.set_cooldown("rising_slash", 4.0, 1.8)
	player.mp = 0.0
	player.hp = 37
	await _step(3)
	_check(hud.hp_bar().value == 37 and hud.mp_bar().value == 0 and slot.dimmed and slot.cooldown > 1 and slot.cooldown_total == 4.0,
		"BATTLE HUD: HP, MP, insufficient resource and the cooldown use live values")
	await _mouse_click(target, MOUSE_BUTTON_RIGHT)
	await _step(2)
	_check(slot.skill == null and not slot.dimmed and slot.cooldown == 0 and not ui.is_open(), "BATTLE HUD: removing a cooling skill clears the overlay")
	player.mp = player.max_mp
	player.skills.set_slot(0, "rising_slash")
	await _step(120)
	_check(not slot.dimmed and slot.cooldown == 0 and slot.rank == 1, "BATTLE HUD: a replenished skill is ready once the timer expires")
	var follows := true
	for id in ["archer", "sorceress", "warrioress", "steamwright"]:
		player.set_base_class(id)
		await _step(2)
		var gauge := player.special_gauge()
		follows = follows and badge.face == JobDB.def(id).portrait and badge.level == player.level and badge.frame.size.x > 72.0
		follows = follows and ((gauge == null and hud.special_bar() == null) or (gauge != null and hud.special_bar() != null and hud.special_bar().caption == gauge.name))
	_check(follows, "BATTLE HUD: all four base changes refresh portrait and gauge, including the class without one")
	player.skills.learn("steam_bolt", player.level)
	player.skills.set_slot(0, "steam_bolt")
	player.gain_special(player.max_special)
	await _step(3)
	_check(slot.dimmed and hud.special_bar().overheat_left > 0, "BATTLE HUD: heat locks skills and starts the visible countdown")
	await game.enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells(SINGLE, START, START))
	_pacify(main)
	var boss := _spawn_monster(main, "ogre", Vector2(960, 418))
	boss.rank = Monster.Rank.BOSS
	_room(main).monsters.append(boss)
	var duration := boss.attack.cast_time
	boss.attack.cast_time = 1.0
	boss.start_attack(boss.attack)
	boss.attack.cast_time = duration
	(main.get_node("Battle") as BattleSpace).combo.add(7)
	await _step(6)
	var hp: Rect2 = hud.big_bar().get_global_rect()
	var cast: Rect2 = hud.cast_bar().get_global_rect()
	var panel: Rect2 = hud.status_panel().get_global_rect()
	var combo: Rect2 = hud._combo.get_global_rect()
	_check(hud.big_bar().visible and hud.cast_bar().visible and vitals.end.x < hp.position.x and hp.end.y < cast.position.y and cast.end.y < 140,
		"BATTLE HUD: the boss and active cast fit between portrait and playfield")
	_check(hud.status_panel().visible and panel.position.x > hp.end.x and panel.end.y <= 115 and hud._combo.visible and combo.position.y > panel.end.y,
		"BATTLE HUD: map and combo stay clear of the boss bar")
	await _drop(main)
	Game.dev_mode = dev
