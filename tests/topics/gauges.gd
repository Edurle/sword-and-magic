extends "res://tests/harness.gd"
## 测试的主题之一: 三个职业的特殊能力条(温度 / 魔法纹章 / 战意)。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

# ---------------------------------------------------------------- 温度 / 过热(蒸汽师)
## 一条特殊能力条的档位写成 [[上沿, 伤害], ...](好比对)
func _bands_of(gauge: CharacterDB.Special) -> Array:
	var out: Array = []
	for band in gauge.bands:
		out.append([band.up_to, band.damage])
	return out

## 生成主场景并进单房间的地牢, 新人物是蒸汽师(和选人界面定职业走的是同一个口子: Game.new_class)
func _spawn_steamwright() -> Node2D:
	Game.new_class = "steamwright"
	return await _spawn_main()

## 把人物的特殊能力条摆到 x(过热先退了, 再从 0 涨上去: 衰减的计时也从这一刻起算)
func _set_gauge(player: Player, x: float) -> void:
	player._empty_special()
	player.gain_special(x)

## 这个人物打出去的伤害: 一段判定的 damage 乘攻击力、再乘倍率(算法同 Hitbox.damage, 倍率是测试给的)
func _scaled(player: Player, damage: int, scale: float) -> int:
	return roundi(float(damage) * float(player.attack_power) / 100.0 * scale)

## 人物站在 spot 左边 55 px 朝右砍一下连击的第一段, 返回打在 target 身上的那一下的伤害(-1 = 没打中)。
## 打完等这一段播完、连击也过了期, 下一下还是第一段
func _slash(main: Node2D, target: Monster, spot: Vector2) -> int:
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	player.global_position = _at(main, spot + Vector2(-55.0, 0.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	target.global_position = _at(main, spot)
	target.velocity = Vector2.ZERO
	target.knockback = Vector2.ZERO
	await _step(2)
	var got: Array = []
	var heard := func(_attacker: Entity, victim: Entity, _hitbox: Hitbox, damage: int) -> void:
		if victim == target:
			got.append(damage)
	battle.hit_landed.connect(heard)
	await _tap("attack")
	var landed := await _until(func() -> bool: return not got.is_empty(), 40)
	battle.hit_landed.disconnect(heard)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(30)   # combo_hold(0.4 秒)过了之后再按还是第一段
	return int(got[0]) if landed else -1

## 人物站在 spot 左边 360 px 朝右放一发蒸汽弹(技能栏第 0 格), 等它飞到 target 身上: 返回那一下的伤害(-1 = 没放出来 / 没打中)。
## to_cap = 它在飞的时候把温度直接写到上限(过热); mid >= 0 = 它在飞的时候把温度摆到 mid——都考"按打中那一刻的温度算"
func _bolt(main: Node2D, target: Monster, mid := -1.0, to_cap := false) -> int:
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var spot := Vector2(760.0, 416.0)
	player.global_position = _at(main, spot + Vector2(-360.0, 0.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	target.global_position = _at(main, spot)
	target.velocity = Vector2.ZERO
	target.knockback = Vector2.ZERO
	await _step(2)
	var got: Array = []
	var heard := func(_attacker: Entity, victim: Entity, _hitbox: Hitbox, damage: int) -> void:
		if victim == target:
			got.append(damage)
	battle.hit_landed.connect(heard)
	var cast := player.try_cast(0)
	await _step(10)   # 0.12 秒(第 8 帧)放出去: 它在飞了
	if to_cap:
		player.special = player.max_special
	elif mid >= 0.0:
		_set_gauge(player, mid)
	var landed := await _until(func() -> bool: return not got.is_empty(), 90)
	battle.hit_landed.disconnect(heard)
	await _step(66)   # 施放的动作播完、冷却(1 秒)也好得差不多了
	return int(got[0]) if cast and landed else -1

## 职业表 special 里的档位(bands)和过热(overheat): 读出来的值、按档位查伤害倍率的边界; 写坏了每一处都报出来、换成能用的;
## 没写的职业照旧(没有档位、不过热); 蒸汽师和它的两个占位技能(只有它看得到)
func _test_heat_config() -> void:
	JobDB.ensure_loaded()
	SkillDB.ensure_loaded()
	var heat := JobDB.special("steamwright")
	_check(JobDB.errors.is_empty() and SkillDB.errors.is_empty() and heat != null and heat.name == "Temperature" and heat.max == 100.0 and heat.color == Color("ff9a3c")
		and heat.gain == {"hit": 0.0, "kill": 0.0, "hurt": 0.0, "cast": 20.0, "per_second": 0.0, "basic": 0.0} and heat.decay_after == 4.0 and heat.decay_per_second == 10.0
		and _bands_of(heat) == [[50.0, 80.0], [80.0, 100.0], [100.0, 150.0]] and heat.overheat != null and heat.overheat.time == 5.0 and heat.overheat.damage == 200.0 and heat.overheat.cool_to == 0.0,
		"HEAT CONFIG: the steamwright's gauge loads - Temperature, 0 to 100, +20 a cast, draining 10 a second after 4 s; three bands (weak below 50, normal to 80, half again as hard to 100) and overheating for 5 s with basic attacks at 200%")
	var plain := true
	for id in ["swordsman", "blade_god", "berserker", "blood_lord", "archer", "hawk_eye"]:
		var one := JobDB.special(id)
		plain = plain and one != null and one.bands.is_empty() and one.overheat == null
	_check(plain and _class_ids(JobDB.base_classes()) == PackedStringArray(["swordsman", "archer", "steamwright", "sorceress", "warrioress"]) and JobDB.def("steamwright").portrait != null,
		"HEAT CONFIG: the other classes' gauges have neither bands nor overheating - nothing changes for them; the steamwright is a third base class offered at character creation, with a portrait")
	_check(SkillDB.skills_for("steamwright").size() == 10 and _shown("steamwright", ["steam_bolt", true, "steam_vent", true, "rising_slash", false, "saint_edge", false, "rage_swing", false, "god_blade", false, "blood_storm", false])
		and _shown("swordsman", ["steam_bolt", false, "steam_vent", false]) and _shown("archer", ["steam_bolt", false, "steam_vent", false]) and _shown("berserker", ["steam_vent", false])
		and SkillDB.skill("steam_bolt").owner_class == "steamwright" and SkillDB.skill("steam_vent").owner_class == "steamwright"
		and SkillDB.skill("steam_bolt").special.at(1) == 0.0 and SkillDB.skill("steam_vent").cooldown == 5.0,
		"HEAT CONFIG: the two placeholder skills of the steam weapon belong to the steamwright alone - it sees the common skills plus those two, nobody else sees them; they cost MP, not temperature")
	# 按档位查伤害: 边界(正好 50 是普通的一档, 正好 80 是加成的一档); 满着的是最高一档; 过热中普通攻击用强化的那一档、别的还是最高一档
	_check(heat.damage_scale(0.0, false, true) == 80.0 and heat.damage_scale(0.4999, false, false) == 80.0 and heat.damage_scale(0.5, false, true) == 100.0 and heat.damage_scale(0.7999, false, false) == 100.0
		and heat.damage_scale(0.8, false, true) == 150.0 and heat.damage_scale(0.9999, false, false) == 150.0 and heat.damage_scale(1.0, false, true) == 150.0 and heat.damage_scale(1.0, false, false) == 150.0,
		"HEAT SCALE: 80% of the damage below half, 100% from half up to 80%, 150% from 80% up - the edges belong to the band above them (exactly 50 is normal, exactly 80 is the bonus)")
	_check(heat.damage_scale(1.0, true, true) == 200.0 and heat.damage_scale(1.0, true, false) == 150.0,
		"HEAT SCALE: overheating doubles basic attacks and leaves everything else (a shot already in the air) at the top band")
	_use_class_special({"name": "Heat", "max": 100, "color": "#ffffff", "gain": {"hit": 1}, "bands": [{"up_to": 50, "damage": 80}, {"up_to": 100, "damage": 150}]})
	_check(JobDB.errors.is_empty() and JobDB.special("swordsman").damage_scale(1.0, true, true) == 150.0 and JobDB.special("swordsman").damage_scale(1.0, false, false) == 150.0,
		"HEAT SCALE: a gauge with bands but no overheating block has no enhanced band to offer - asked about an overheated basic attack it answers with the top band")
	JobDB._reset()
	JobDB.ensure_loaded()
	var marks: Array[float] = [0.5, 0.8]
	_check(heat.marks() == marks, "HEAT SCALE: the band edges for the HUD bar - half and 80%, the full mark itself is not one")
	_check(JobDB.special("archer").damage_scale(0.9, false, true) == 100.0 and JobDB.special("archer").marks().is_empty() and JobDB.special("archer").damage_scale(1.0, false, true) == 100.0,
		"HEAT SCALE: a gauge without bands never changes any damage, full or not")

	# --- 写坏了: 每一处都报出来; 有一处坏的档位整块不要
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "bands": "hot", "bandz": 1})
	var g := JobDB.special("swordsman")
	_check(JobDB.errors.size() == 2 and _reports(JobDB.errors, "的 special.bands 不是一个数组 [{up_to, damage}, ...]: 'hot'") and _reports(JobDB.errors, "的 special 里有不认识的字段 'bandz'")
		and g.bands.is_empty() and g.overheat == null, "HEAT VALIDATION: bands that are not an array are reported and count as no bands; a misspelt key next to them is reported too")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "bands": []})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.bands 至少要有一档") and JobDB.special("swordsman").bands.is_empty(), "HEAT VALIDATION: an empty band list is reported")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "bands": ["hot", {"up_to": 50, "damage": -1, "extra": 1}, {"up_to": 50}, {"up_to": 120, "damage": true}]})
	var gap := _missing(JobDB.errors, [
		"的 special.bands[0] 不是一个对象 {up_to, damage}: 'hot'", "的 special.bands[1] 里有不认识的字段 'extra'", "的 special.bands[1].damage 要是一个 >= 0 的数(这一档里人物的伤害是百分之几): '-1'",
		"的 special.bands[2].up_to 要一档比一档高(第一档要 > 0): '50'", "的 special.bands[3].damage 要是一个 >= 0 的数(这一档里人物的伤害是百分之几): 'true'", "的 special.bands 最后一档的 up_to 要正好是 100: '120'",
	])
	_check(JobDB.errors.size() == 6 and gap == "" and JobDB.special("swordsman").bands.is_empty(), "HEAT VALIDATION: every problem in the bands is reported (a band that is not an object, an unknown key, a negative / boolean damage, an edge that does not climb, a last edge short of or past 100) and the whole list is dropped  %s" % gap)
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "bands": [{"up_to": "80", "damage": 100}, {"up_to": 100}]})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.bands[0].up_to 要是一个数(这一档到上限的百分之几为止): '80'") and JobDB.special("swordsman").bands.is_empty(),
		"HEAT VALIDATION: an edge that is not a number is reported - and the list is dropped, a gap between bands would leave temperatures in no band")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "bands": [{"up_to": 90, "damage": 100}]})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.bands 最后一档的 up_to 要正好是 100: '90'") and JobDB.special("swordsman").bands.is_empty(), "HEAT VALIDATION: the last band has to end at the cap")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "bands": [{"up_to": 0, "damage": 100}, {"up_to": 100}]})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.bands[0].up_to 要一档比一档高(第一档要 > 0): '0'"), "HEAT VALIDATION: the first band has to start above zero")

	# --- 过热写坏了: time 是它的头一项, 写坏了整块不要; damage / cool_to 写坏了换成默认值
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "overheat": 5})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.overheat 不是一个对象 {time, damage, cool_to}: '5'") and JobDB.special("swordsman").overheat == null,
		"HEAT VALIDATION: an overheating block that is not an object is reported and counts as no overheating")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "overheat": {"time": 0, "extra": 1}})
	_check(JobDB.errors.size() == 2 and _reports(JobDB.errors, "的 special.overheat.time 要是一个 > 0 的数(过热几秒): '0'") and _reports(JobDB.errors, "的 special.overheat 里有不认识的字段 'extra'")
		and JobDB.special("swordsman").overheat == null, "HEAT VALIDATION: an overheating time of zero and an unknown key are each reported; without a time there is no overheating")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "overheat": {"time": true}})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.overheat.time 要是一个 > 0 的数(过热几秒): 'true'") and JobDB.special("swordsman").overheat == null,
		"HEAT VALIDATION: true is not a number for the overheating time either")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "overheat": {"time": -3}})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.overheat.time 要是一个 > 0 的数(过热几秒): '-3'") and JobDB.special("swordsman").overheat == null, "HEAT VALIDATION: a negative overheating time is reported")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "overheat": {"damage": 200, "cool_to": 20}})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.overheat.time 要是一个 > 0 的数(过热几秒): '0.0'") and JobDB.special("swordsman").overheat == null,
		"HEAT VALIDATION: an overheating block without a time is reported - how long is the one thing it cannot do without")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "overheat": {"time": 3}})
	g = JobDB.special("swordsman")
	_check(JobDB.errors.is_empty() and g.overheat != null and g.overheat.time == 3.0 and g.overheat.damage == 100.0 and g.overheat.cool_to == 0.0,
		"HEAT VALIDATION: a time alone is enough - the bonus damage is 100% (basic attacks unenhanced) and the temperature comes back to 0")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "overheat": {"time": INF}})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.overheat.time 要是一个 > 0 的数(过热几秒)") and JobDB.special("swordsman").overheat == null,
		"HEAT VALIDATION: a time that is not a finite number is reported")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "overheat": {"time": 2, "damage": -5, "cool_to": 100}})
	g = JobDB.special("swordsman")
	_check(JobDB.errors.size() == 2 and _reports(JobDB.errors, "的 special.overheat.damage 要是一个 >= 0 的数(过热期间普通攻击的伤害是百分之几): '-5'") and _reports(JobDB.errors, "的 special.overheat.cool_to 要是一个 >= 0、不到 100 的数")
		and g.overheat != null and g.overheat.time == 2.0 and g.overheat.damage == 100.0 and g.overheat.cool_to == 0.0,
		"HEAT VALIDATION: a negative bonus damage falls back to 100%%, a cool-down to 100%% (it would overheat again at once) to 0 - the good time is kept  %s" % str(JobDB.errors))
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "overheat": {"time": 2, "cool_to": -1}})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "cool_to 要是一个 >= 0、不到 100 的数(退热之后温度回到上限的百分之几; 是 100 的话刚退热又过热): '-1'") and JobDB.special("swordsman").overheat.cool_to == 0.0, "HEAT VALIDATION: a negative cool-down falls back to 0  %s" % str(JobDB.errors))
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "overheat": {"time": 2.5, "damage": 180, "cool_to": 40}})
	g = JobDB.special("swordsman")
	_check(JobDB.errors.is_empty() and g.overheat != null and g.overheat.time == 2.5 and g.overheat.damage == 180.0 and g.overheat.cool_to == 40.0 and g.bands.is_empty(),
		"HEAT VALIDATION: a well-formed overheating block loads with all three numbers - and works without bands")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "bands": [{"up_to": 50, "damage": 80}, {"up_to": 100, "damage": 150}]})
	g = JobDB.special("swordsman")
	_check(JobDB.errors.is_empty() and _bands_of(g) == [[50.0, 80.0], [100.0, 150.0]] and g.overheat == null, "HEAT VALIDATION: bands work without an overheating block")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "bands": [{"up_to": 100, "damage": 0}]})
	g = JobDB.special("swordsman")
	_check(JobDB.errors.is_empty() and _bands_of(g) == [[100.0, 0.0]] and g.damage_scale(1.0, false, false) == 0.0, "HEAT VALIDATION: one band with no damage at all is a legal list (0 is a number) - everything deals nothing")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "bands": [{"up_to": 50, "damage": 80}, {"up_to": 100, "damage": -1}]})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.bands[1].damage 要是一个 >= 0 的数(这一档里人物的伤害是百分之几): '-1'") and JobDB.special("swordsman").bands.is_empty(),
        "HEAT VALIDATION: a list whose only problem is one bad damage is dropped as a whole too - the other band is not kept on its own")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "bands": [{"up_to": 50, "damage": 80}, {"up_to": 100}]})
	g = JobDB.special("swordsman")
	_check(JobDB.errors.is_empty() and _bands_of(g) == [[50.0, 80.0], [100.0, 100.0]], "HEAT VALIDATION: a band that does not say a damage deals the usual 100%")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"hit": 1}, "bands": [{"up_to": 50, "damage": 80}, {"damage": 100}]})
	_check(JobDB.errors.size() == 2 and _reports(JobDB.errors, "的 special.bands[1].up_to 要是一个数(这一档到上限的百分之几为止): '<null>'") and _reports(JobDB.errors, "的 special.bands 最后一档的 up_to 要正好是 100: '50'")
		and JobDB.special("swordsman").bands.is_empty(),
		"HEAT VALIDATION: a band without an edge is reported - the edge is the one thing a band cannot do without (and the list then ends early, which is reported too)  %s" % str(JobDB.errors))
	# 档位的上沿是占上限的百分之几: 上限 200 的条也一样
	_use_class_special({"name": "Heat", "max": 200, "gain": {"hit": 1}, "bands": [{"up_to": 50, "damage": 80}, {"up_to": 100, "damage": 150}]})
	g = JobDB.special("swordsman")
	var half: Array[float] = [0.5]
	_check(JobDB.errors.is_empty() and g.damage_scale(0.4999, false, true) == 80.0 and g.damage_scale(0.5, false, true) == 150.0 and g.marks() == half,
		"HEAT SCALE: band edges are shares of the cap - half of a 200 cap is 100, and the bar gets the same mark")
	JobDB._reset()
	JobDB.ensure_loaded()

## 温度怎么改伤害(按打中那一刻的温度)、什么时候过热、过热期间放不出技能 / 普通攻击翻倍 / 温度停在满的、退热回到 cool_to;
## 没写档位 / 过热的条照旧; 重生 / 换职业 / 读档 / 死了的时候
func _test_heat_rules() -> void:
	var spot := Vector2(455.0, 416.0)
	var main := await _spawn_steamwright()
	var player := _player(main)
	var slime := _spawn_monster(main, "slime", spot)
	slime.hp = 5000
	player.skills.add_sp(200)
	for id in ["steam_vent", "war_cry"]:
		player.skills.learn(id, player.level)
	player.skills.set_slot(0, "steam_bolt")
	player.skills.set_slot(1, "steam_vent")
	player.skills.set_slot(2, "war_cry")
	player.crit_rate = -1000.0   # 永不暴击(学技能会刷新能力, 所以放在后面)
	var started: Array = []
	var ended: Array = []
	player.overheated.connect(func(time: float) -> void: started.append(time))
	player.overheat_ended.connect(func() -> void: ended.append(1))
	_check(Game.new_class == "" and player.class_id == "steamwright" and player.special_gauge().name == "Temperature" and player.max_special == 100.0 and player.skills.is_learned("steam_bolt")
		and player.skills.is_learned("war_cry") and player.mp == float(player.max_mp) and not player.is_overheated() and player.overheat_left() == 0.0 and player.crit_rate < 0.0,
		"HEAT: a character created as a steamwright starts with the Temperature gauge empty and can learn its two placeholder skills and the common ones")

	# --- 普通攻击按打中那一刻的温度: 0 度八成、60 度照常、90 度多五成
	var cut: int = player.basic_combo[0].damage
	var hit0 := await _slash(main, slime, spot)
	_set_gauge(player, 60.0)
	var hit60 := await _slash(main, slime, spot)
	_set_gauge(player, 90.0)
	var hit90 := await _slash(main, slime, spot)
	_check(hit0 == _scaled(player, cut, 0.8) and hit60 == _scaled(player, cut, 1.0) and hit90 == _scaled(player, cut, 1.5),
		"HEAT DAMAGE: a basic attack deals 80%% at zero temperature, 100%% at 60 and 150%% at 90  [%d %d %d, expected %d %d %d]" % [hit0, hit60, hit90, _scaled(player, cut, 0.8), _scaled(player, cut, 1.0), _scaled(player, cut, 1.5)])
	var edges := player.basic_combo[0]
	_set_gauge(player, 49.99)
	var at_50 := player.damage_scale(edges)
	_set_gauge(player, 50.0)
	var on_50 := player.damage_scale(edges)
	_set_gauge(player, 79.99)
	var at_80 := player.damage_scale(edges)
	_set_gauge(player, 80.0)
	var on_80 := player.damage_scale(edges)
	_check(at_50 == 0.8 and on_50 == 1.0 and at_80 == 1.0 and on_80 == 1.5, "HEAT DAMAGE: the edges on the real character - 49.99 is weak and 50 normal, 79.99 normal and 80 the bonus  [%f %f %f %f]" % [at_50, on_50, at_80, on_80])

	# --- 技能(蒸汽弹)一样: 放的时候 +20, 按它打中那一刻的温度算——飞着的时候温度变了, 伤害跟着变
	_set_gauge(player, 0.0)
	var bolt_cold := await _bolt(main, slime)
	_set_gauge(player, 50.0)
	var bolt_warm := await _bolt(main, slime)
	_set_gauge(player, 70.0)
	var bolt_hot := await _bolt(main, slime)
	_check(bolt_cold == _scaled(player, 70, 0.8) and bolt_warm == _scaled(player, 70, 1.0) and bolt_hot == _scaled(player, 70, 1.5) and is_equal_approx(player.special, 90.0),
		"HEAT DAMAGE: a shot costs no temperature and adds 20 when cast, then hits for the band it lands in - cast at 0 it lands at 20 (80%%), at 50 -> 70 (100%%), at 70 -> 90 (150%%)  [%d %d %d]" % [bolt_cold, bolt_warm, bolt_hot])
	_set_gauge(player, 70.0)
	var cooled := await _bolt(main, slime, 60.0)
	_set_gauge(player, 50.0)
	var heated := await _bolt(main, slime, 90.0)
	_check(cooled == _scaled(player, 70, 1.0) and heated == _scaled(player, 70, 1.5),
		"HEAT DAMAGE: what counts is the temperature when the shot lands, not when it was cast - cooled to 60 while it flew it hits for 100%%, heated to 90 it hits for 150%%  [%d %d]" % [cooled, heated])

	# --- 第五发放完就满了: 当场过热, 一帧都不等
	_set_gauge(player, 80.0)
	var mp0 := player.mp
	var cast_ok := player.try_cast(0)
	_check(cast_ok and player.is_overheated() and is_equal_approx(player.overheat_left(), 5.0) and player.special == 100.0 and player.special_ratio() == 1.0 and started == [5.0] and ended.is_empty()
		and player.mp == mp0 - 6.0, "OVERHEAT: the shot that fills the gauge overheats at once (before the next frame starts) - 5 s, the gauge full, overheated reported once")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 40)   # 施放动作播完才能试别的技能
	var fails: Array = []
	player.skill_failed.connect(func(def: SkillDef, why: String) -> void: fails.append([def.id, why]))
	var mp_before := player.mp
	var vent_ok := player.try_cast(1)
	var cry_ok := player.try_cast(2)
	_check(not vent_ok and not cry_ok and fails == [["steam_vent", "Overheated"], ["war_cry", "Overheated"]] and player.mp == mp_before and player.skills.cooldown_left("steam_vent") == 0.0
		and player.skills.cooldown_left("war_cry") == 0.0 and player.state != Entity.State.ATTACK and not player._is_ready(SkillDB.skill("steam_vent")) and player._is_ready(SkillDB.skill("war_cry")) == false,
		"OVERHEAT: overheated, no skill goes off - not an attack, not a buff; MP and cooldowns stay put, skill_failed says Overheated, and a forced cancel is not even buffered")
	var hot_cut := await _slash(main, slime, spot)
	_check(hot_cut == _scaled(player, cut, 2.0) and player.is_overheated(), "OVERHEAT DAMAGE: while overheated a basic attack deals 200%%  [%d, expected %d]" % [hot_cut, _scaled(player, cut, 2.0)])
	_check(player.damage_scale(player.air_slash) == 2.0 and player.damage_scale(player.dash_attack) == 2.0 and player.damage_scale(player.basic_combo[2]) == 2.0
		and player.damage_scale(SkillDB.attack(SkillDB.skill("steam_bolt"), 1)) == 1.5, "OVERHEAT DAMAGE: the air attack and the dash attack count as basic attacks (200%); a skill's hit stays at the top band (150%)")
	var left0 := player.overheat_left()
	await _step(60)
	_check(player.is_overheated() and absf(player.overheat_left() - (left0 - 1.0)) < 0.02 and player.special == 100.0 and ended.is_empty(), "OVERHEAT: the time counts down by physics frames - a second later a second is gone, still overheated, the gauge still full")
	await _until(func() -> bool: return not player.is_overheated(), 400)
	_check(not player.is_overheated() and player.overheat_left() == 0.0 and player.special == 0.0 and ended.size() == 1 and started.size() == 1,
		"OVERHEAT: when the time is up it ends - reported once, the temperature back to 0 (the configured cool_to), and not overheating again")
	var cold_cut := await _slash(main, slime, spot)
	_check(cold_cut == _scaled(player, cut, 0.8) and player.mp >= mp_before, "OVERHEAT: after cooling down the character is down in the weak band again")
	player.mp = float(player.max_mp)
	var again := player.try_cast(1)
	_check(again and player.state == Entity.State.ATTACK and is_equal_approx(player.special, 20.0), "OVERHEAT: ...and skills go off again after cooling down (MP topped up first) - and raise the temperature by 20 as usual")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	# 已经放出去的蒸汽弹还在飞的时候过热了: 它那一下按最高一档算(150%), 不是普通攻击的 200%
	_set_gauge(player, 70.0)
	var in_flight := await _bolt(main, slime, -1.0, true)
	_check(in_flight == _scaled(player, 70, 1.5) and started.size() == 2, "OVERHEAT DAMAGE: a shot already in the air when the gauge fills hits for the top band, not for the basic attacks' 200%%  [%d]" % in_flight)
	await _until(func() -> bool: return not player.is_overheated(), 400)
	await _drop(main)

	# --- 换一份配置考其余的规则: 打中一下涨 40(三下过热)、不衰减、过热 2 秒、退热回到 40
	_use_class_special({"name": "Heat", "max": 100, "color": "#ffffff", "gain": {"hit": 40},
		"bands": [{"up_to": 50, "damage": 80}, {"up_to": 80, "damage": 100}, {"up_to": 100, "damage": 150}], "overheat": {"time": 2, "damage": 180, "cool_to": 40}})
	_check(JobDB.errors.is_empty(), "HEAT: setup - the test gauges below are valid configs")
	main = await _spawn_main()
	player = _player(main)
	slime = _spawn_monster(main, "slime", spot)
	slime.hp = 5000
	player.crit_rate = -1000.0
	started = []
	ended = []
	player.overheated.connect(func(time: float) -> void: started.append(time))
	player.overheat_ended.connect(func() -> void: ended.append(1))
	var battle: BattleSpace = main.get_node("Battle")
	var hot_at_hit: Array = []
	var probe := func(_a: Entity, _t: Entity, _h: Hitbox, _d: int) -> void: hot_at_hit.append(player.is_overheated())
	battle.hit_landed.connect(probe)
	cut = player.basic_combo[0].damage
	var first := await _slash(main, slime, spot)
	var second := await _slash(main, slime, spot)
	_check(first == _scaled(player, cut, 0.8) and second == _scaled(player, cut, 0.8) and is_equal_approx(player.special, 80.0) and hot_at_hit == [false, false] and not player.is_overheated(),
		"HEAT: with a gauge that rises by 40 on each hit (no decay) the first two hits land at 0 and at 40 - both still the weak band - and leave the gauge at 80  [%d %d]" % [first, second])
	var third := await _slash(main, slime, spot)
	battle.hit_landed.disconnect(probe)
	_check(third == _scaled(player, cut, 1.5) and player.is_overheated() and hot_at_hit == [false, false, true] and started.size() == 1 and player.overheat_left() > 1.0 and player.overheat_left() <= 2.0
		and player.special == 100.0,
		"OVERHEAT: the hit that fills the gauge is paid at the temperature before it (80 -> 150%%) and overheats during the hit's own resolution - no frame in which a skill could still go  [%d, %.2f s left]" % [third, player.overheat_left()])
	_check(player.damage_scale(player.basic_combo[0]) == 1.8 and player.damage_scale(SkillDB.attack(SkillDB.skill("steam_bolt"), 1)) == 1.5,
		"OVERHEAT DAMAGE: the enhanced basic attacks use the configured number (180%), other hits the top band")
	await _until(func() -> bool: return not player.is_overheated(), 300)
	await _step(60)
	_check(ended.size() == 1 and is_equal_approx(player.special, 40.0) and not player.is_overheated(), "OVERHEAT: cooling down leaves the temperature where cool_to says (40, and it stays there: this gauge does not decay), not at zero")
	await _drop(main)

	# --- 衰减的计时没有因为退热重新开始: 上一次涨是过热以前的事(早过了 0.5 秒), 所以退热之后剩下的温度接着往下掉
	_use_class_special({"name": "Heat", "max": 100, "color": "#ffffff", "gain": {"hit": 1}, "decay": {"after": 0.5, "per_second": 20}, "overheat": {"time": 2, "cool_to": 40}})
	_check(JobDB.errors.is_empty(), "HEAT: setup - a gauge that drains half a second after a gain")
	main = await _spawn_main()
	player = _player(main)
	player.gain_special(1000.0)
	await _until(func() -> bool: return not player.is_overheated(), 300)
	var at_cool: float = player.special
	await _step(15)
	_check(is_equal_approx(at_cool, 40.0) and absf(player.special - (40.0 - 20.0 * 15.0 / 60.0)) < 0.5,
				"OVERHEAT: the decay timer is not restarted by cooling down - the leftover temperature drains at once (40 -> about 35 a quarter of a second later)  [%.2f -> %.2f]" % [at_cool, player.special])
	await _drop(main)

	# --- 过热期间温度停在满的: 不涨、不衰减
	_use_class_special({"name": "Heat", "max": 100, "color": "#ffffff", "gain": {"hit": 40, "per_second": 60}, "decay": {"after": 0.0, "per_second": 30}, "overheat": {"time": 4}})
	_check(JobDB.errors.is_empty(), "HEAT: setup - a gauge that fills by itself and drains at once")
	main = await _spawn_main()
	player = _player(main)
	slime = _spawn_monster(main, "slime", spot)
	slime.hp = 5000
	player.crit_rate = -1000.0
	ended = []
	player.overheat_ended.connect(func() -> void: ended.append(1))
	var fill := await _until(func() -> bool: return player.is_overheated(), 300)   # 每秒净涨 30(涨 60、掉 30): 三秒多就满
	var full_left := player.overheat_left()
	await _step(60)
	_check(fill and is_equal_approx(player.special, 100.0) and absf(player.overheat_left() - (full_left - 1.0)) < 0.02 and ended.is_empty(),
		"OVERHEAT: while overheated the gauge stands full - it does not drain (30 a second here), only the time runs")
	var held := await _slash(main, slime, spot)
	_check(held > 0 and player.is_overheated() and player.special == 100.0 and ended.is_empty(), "OVERHEAT: a hit landed while overheated does not raise the gauge either - it is already full and stays exactly there")
	await _until(func() -> bool: return not player.is_overheated(), 300)
	_check(player.special < 2.0 and ended.size() == 1, "OVERHEAT: without cool_to the temperature is back at (about) zero when the overheating ends")
	await _drop(main)

	# --- 过热中打中一下不算"涨过": 衰减要 3 秒不涨才开始。过热 5 秒, 第 3 秒才打中那一下: 算涨过的话计时从那一刻起, 退热(第 5 秒)之后还得再等;
	#     不算的话上一次涨是 5 秒前的事, 退热之后剩下的温度立刻开始掉
	_use_class_special({"name": "Heat", "max": 100, "color": "#ffffff", "gain": {"hit": 40}, "decay": {"after": 3.0, "per_second": 20}, "overheat": {"time": 5, "cool_to": 40}})
	_check(JobDB.errors.is_empty(), "HEAT: setup - a slow decay, to tell a restarted timer from one left alone")
	main = await _spawn_main()
	player = _player(main)
	slime = _spawn_monster(main, "slime", spot)
	slime.hp = 5000
	player.crit_rate = -1000.0
	started = []
	player.overheated.connect(func(time: float) -> void: started.append(time))
	player.gain_special(1000.0)
	await _step(180)
	var during := await _slash(main, slime, spot)
	var hit_while_hot := player.is_overheated()   # _slash 回来的时候还在过热: 那一下是过热中打中的
	await _until(func() -> bool: return not player.is_overheated(), 300)
	var just_cooled: float = player.special
	await _step(60)
	_check(during > 0 and hit_while_hot and is_equal_approx(just_cooled, 40.0) and absf(player.special - 20.0) < 0.5 and started.size() == 1,
		"OVERHEAT: a hit landed while overheated is not a gain - the decay timer is not restarted by it, so the 40 left after cooling down drains at once (20 a second later), and the overheating is not started a second time by it  [%.2f -> %.2f]" % [just_cooled, player.special])
	await _drop(main)

	# --- 上限 200 的条: 退热回到上限的 40% = 80
	_use_class_special({"name": "Heat", "max": 200, "color": "#ffffff", "gain": {"hit": 1}, "overheat": {"time": 0.5, "cool_to": 40}})
	_check(JobDB.errors.is_empty(), "HEAT: setup - a 200 cap")
	main = await _spawn_main()
	player = _player(main)
	player.gain_special(1000.0)
	var was_hot := player.is_overheated()
	await _step(31)
	_check(was_hot and player.max_special == 200.0 and not player.is_overheated() and is_equal_approx(player.special, 80.0), "OVERHEAT: cool_to is a share of the cap - 40% of 200 is 80")

	# --- 重生 / 读档 / 换职业: 过热跟着条一起退了, 不报
	ended = []
	player.overheat_ended.connect(func() -> void: ended.append(1))
	player.reset(player.global_position)
	_check(not player.is_overheated() and player.special == 0.0 and player.overheat_left() == 0.0 and ended.is_empty(), "OVERHEAT: respawning ends overheating with the gauge, without a report")
	player.gain_special(1000.0)
	player.apply_save(player.to_save())
	_check(not player.is_overheated() and player.special == 0.0, "OVERHEAT: loading a save ends overheating with the gauge")
	player.gain_special(1000.0)
	var switched := player.set_base_class("archer")
	_check(switched and not player.is_overheated() and player.overheat_left() == 0.0 and player.special == 0.0 and not player.has_special() and ended.is_empty(), "OVERHEAT: choosing another base class ends overheating with the gauge - and none of the three reports it")
	await _drop(main)

	# --- 死了的时候时间不走(和条一样), 复活了过热也没了
	_use_class_special({"name": "Heat", "max": 100, "color": "#ffffff", "gain": {"hit": 1}, "overheat": {"time": 4}})
	main = await _spawn_main()
	player = _player(main)
	player.gain_special(1000.0)
	var died_left := player.overheat_left()
	player.die()
	await _step(30)
	var dead_left := player.overheat_left()
	var back := await _until(func() -> bool: return not player.is_dead(), 200)
	_check(is_equal_approx(dead_left, died_left) and back and not player.is_overheated() and player.special == 0.0,
		"OVERHEAT: while dead the overheating time stands still like the gauge itself, and the respawn clears it")
	await _drop(main)

	# --- 没写档位的 / 没写过热的: 各管各的
	_use_class_special({"name": "Heat", "max": 100, "color": "#ffffff", "gain": {"hit": 1}, "bands": [{"up_to": 50, "damage": 80}, {"up_to": 100, "damage": 150}]})
	main = await _spawn_main()
	player = _player(main)
	started = []
	player.overheated.connect(func(time: float) -> void: started.append(time))
	player.gain_special(1000.0)
	await _step(30)
	_check(not player.is_overheated() and started.is_empty() and player.damage_scale(player.basic_combo[0]) == 1.5 and player.damage_scale(player.air_slash) == 1.5
		and player.special == 100.0, "HEAT: bands without an overheating block - a full gauge just sits full at the top band, nothing locks")
	await _drop(main)
	_use_class_special({"name": "Heat", "max": 100, "color": "#ffffff", "gain": {"hit": 1}, "overheat": {"time": 1, "damage": 180}})
	main = await _spawn_main()
	player = _player(main)
	slime = _spawn_monster(main, "slime", spot)
	slime.hp = 5000
	player.crit_rate = -1000.0
	var plain_cut := await _slash(main, slime, spot)
	var plain_scale := player.damage_scale(SkillDB.attack(SkillDB.skill("steam_bolt"), 1))
	player.gain_special(1000.0)
	_check(plain_cut == _scaled(player, player.basic_combo[0].damage, 1.0) and plain_scale == 1.0 and player.is_overheated() and player.damage_scale(player.basic_combo[0]) == 1.8
		and player.damage_scale(SkillDB.attack(SkillDB.skill("steam_bolt"), 1)) == 1.0, "HEAT: overheating without bands - the damage is untouched until the gauge is full; then basic attacks use the overheating number and nothing else changes")
	await _drop(main)

	# --- 没有特殊能力条的: 伤害倍率一直是 1
	_use_class_special(null, true)
	main = await _spawn_main()
	player = _player(main)
	_check(not player.has_special() and player.damage_scale(player.basic_combo[0]) == 1.0 and player.damage_scale(player.air_slash) == 1.0,
		"HEAT: a class without any gauge keeps the damage scale at 1")
	await _drop(main)

	# --- 真表: 剑士的斗气没有档位、不过热; 怪物的伤害倍率一直是 1
	JobDB._reset()
	JobDB.ensure_loaded()
	main = await _spawn_main()
	player = _player(main)
	slime = _spawn_monster(main, "slime", spot)
	started = []
	player.overheated.connect(func(time: float) -> void: started.append(time))
	player.gain_special(1000.0)
	await _step(30)
	_check(player.special_gauge().name == "Battle Aura" and player.special == 100.0 and not player.is_overheated() and started.is_empty() and player.damage_scale(player.basic_combo[0]) == 1.0
		and Hitbox.new(player, player.basic_combo[0]).damage() == _scaled(player, player.basic_combo[0].damage, 1.0), "HEAT: the swordsman's own gauge is full and changes nothing - no bands, no overheating, the damage as before")
	_check(slime.damage_scale(slime.attack) == 1.0 and Hitbox.new(slime, slime.attack).damage() == roundi(float(slime.attack.damage) * 100.0 / 100.0), "HEAT: a monster's damage scale is 1")
	await _drop(main)
	JobDB._reset()
	JobDB.ensure_loaded()

## 蒸汽师的那条状态条(档位的分界、过热时的样子)、头顶的飘字、技能栏的格子变暗、状态面板的姿势、换语言; 选人界面上的第三张职业卡片
func _test_heat_ui() -> void:
	var main := await _spawn_steamwright()
	var player := _player(main)
	var hud: CanvasLayer = main.get_node("HUD")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _step(2)
	var bar = hud.special_bar()
	var marks: Array[float] = [0.5, 0.8]
	_check(bar != null and bar.caption == "Temperature" and bar.translated and bar.color == Color("ff9a3c") and bar.marks == marks and bar.count_text() == "0 / 100"
		and bar.overheat_left == 0.0 and hud.hp_bar().marks.is_empty() and hud.mp_bar().marks.is_empty(),
		"HEAT UI: the steamwright's third bar is the temperature in its colour, with the band edges marked at half and at 80% - the HP / MP bars have no marks")
	player.skills.add_sp(200)
	for id in ["steam_vent", "war_cry"]:
		player.skills.learn(id, player.level)
	player.skills.set_slot(0, "steam_bolt")
	player.skills.set_slot(1, "steam_vent")
	player.skills.set_slot(2, "war_cry")
	player.mp = float(player.max_mp)
	_set_gauge(player, 80.0)
	await _step(2)
	_check(bar.count_text() == "80 / 100" and bar.caption_text() == "Temperature" and bar.ratio() == 0.8 and not skills_ui.bar_slot(0).dimmed and not skills_ui.bar_slot(1).dimmed and not skills_ui.bar_slot(2).dimmed,
		"HEAT UI: at 80 the bar shows it (80 / 100) and the skill slots are lit")
	player.try_cast(0)
	await _step(2)
	var shout: FloatingText = _floating_node(main, "Overheated")
	_check(player.is_overheated() and bar.caption_text() == "Overheated" and bar.count_text() == "5 s" and bar.ratio() == 1.0 and bar.overheat_left > 4.9
		and shout != null and shout.color == UiKit.OVERHEAT_COLOR and shout.font_size == 20 and skills_ui.bar_slot(0).dimmed and skills_ui.bar_slot(1).dimmed and skills_ui.bar_slot(2).dimmed
		and _hud_label(main, "height").ends_with("(overheated)"),
		"HEAT UI: overheated - the bar reads Overheated with the seconds left, Overheated floats overhead in the overheating colour, every skill slot dims, the status panel's stance says (overheated)")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 40)
	await _press("skill_2")   # 蒸汽喷发没有冷却(蒸汽弹自己还在冷却: 冷却里的键照旧什么都不报)
	var refused: FloatingText = _floating_newest(main, "Overheated")
	_check(refused != null and refused != shout and refused.color == UiKit.BAD and not player.is_queued_for_deletion(), "HEAT UI: pressing a skill key while overheated floats the reason in red")
	await _until(func() -> bool: return not player.is_overheated(), 400)
	await _step(2)
	var cooled: FloatingText = _floating_node(main, "Cooled down")
	_check(bar.caption_text() == "Temperature" and bar.count_text() == "0 / 100" and bar.overheat_left == 0.0 and cooled != null and cooled.color == UiKit.MP_COLOR
		and not skills_ui.bar_slot(0).dimmed and not _hud_label(main, "height").ends_with("(overheated)"),
		"HEAT UI: cooled down - the bar is the temperature again (0 / 100), Cooled down floats in blue, the slots light up, the stance line is back to normal")
	# 中文
	I18n.set_locale("zh_CN")
	_set_gauge(player, 100.0)
	await _step(2)
	var zh_float: FloatingText = _floating_newest(main, "过热")
	_check(bar.caption_text() == "过热" and bar.count_text() == "5 秒" and _hud_label(main, "height").ends_with("(过热)") and zh_float != null and player.class_title() == "蒸汽师",
		"HEAT UI: in Chinese the bar, the seconds, the stance line, the floating word and the class name follow")
	I18n.set_locale("en")
	await _until(func() -> bool: return not player.is_overheated(), 400)
	await _step(2)
	# 技能窗口里: 蒸汽师看得到自己的两个占位技能, 看不到别的路线的
	await _press("toggle_skills")
	await _step(2)
	_check(skills_ui.tree_ids().has("steam_bolt") and skills_ui.tree_ids().has("steam_vent") and not skills_ui.tree_ids().has("saint_edge") and not skills_ui.tree_ids().has("rage_swing")
		and not skills_ui.tree_ids().has("god_blade") and not skills_ui.tree_ids().has("rising_slash") and skills_ui.tree_slot("steam_bolt") != null,
		"HEAT UI: the steamwright's skill tree holds its two placeholder skills next to the common ones - and none of the other classes' skills")
	await _drop(main)

	# --- 选人界面: 第三张职业卡片是蒸汽师, 选它之后说明跟着换
	SaveDB.erase()
	var title := await _spawn_title()
	await _press("ui_accept")
	_check(title.create_open() and title.create_step() == 1, "HEAT UI: an empty slot opens the creation panel")
	title.name_edit().text_submitted.emit("Ada")
	var third_card: TextureRect = title.class_portrait(2)
	await _press("move_right")
	await _press("move_right")
	_check(title.create_step() == 2 and title.class_card_count() == 5 and title.class_name_at(2) == "Steamwright" and title.chosen_class() == 2
		and title.class_desc_text() == I18n.t(JobDB.def("steamwright").desc) and third_card != null and third_card.texture != null,
		"HEAT UI: the third class card is the Steamwright with its portrait; picking it shows its description (which spells out the temperature rules)")
	I18n.set_locale("zh_CN")
	await _step(2)
	_check(title.class_name_at(2) == "蒸汽师" and title.class_desc_text() == I18n.t(JobDB.def("steamwright").desc) and title.chosen_class() == 2, "HEAT UI: ...and in Chinese")
	I18n.set_locale("en")
	await _step(2)
	title.queue_free()
	await get_tree().process_frame

## 把职业表里 class_id 这一档的 sigils 换成传进来的那一块(别的档都去掉这一块; 传 null = 哪一档都不写), 重读一遍。
## 测魔法纹章写坏了 / 没有了 / 换了数的时候的样子。用完要 JobDB._reset() 再 ensure_loaded()
func _use_sigils(class_id: String, sigils: Variant) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JobDB.PATH))
	for c in data["classes"]:
		c.erase("sigils")
		if str(c["id"]) == class_id and sigils != null:
			c["sigils"] = sigils
	JobDB._reset()
	JobDB._loaded = true   # 先标上再解析(和 ensure_loaded 一个顺序): 解析中途的查询不会把真表读回来
	JobDB._parse(data)

## 身上的魔法纹章各是哪种属性(ItemDB.ELEMENTS 的下标), 按得的先后
func _sigil_elements(player: Player) -> Array:
	var out := []
	for s in player.sigils():
		out.append(int(s["element"]))
	return out

## 女巫师学了自己的五个占位技能和升龙斩, 技能栏依次是 火 / 冰 / 光 / 暗 / 强力法术 / 升龙斩, MP 回满、关掉自然回复(考 MP 扣了多少)。
## 学技能会刷新能力(MP MAX 跟着变、回复量算回来), 所以都放在后面
func _learn_witch(player: Player) -> void:
	player.skills.add_sp(200)
	var ids := ["ember_bolt", "frost_bolt", "spark_bolt", "shadow_bolt", "sigil_burst", "rising_slash"]
	for id in ids:
		player.skills.learn(id, player.level)
	for i in ids.size():
		player.skills.set_slot(i, ids[i])
	player.mp = float(player.max_mp)
	player.mp_regen = 0.0

## 职业表 classes.json 里一档职业的 sigils: 读出来的值、沿职业链继承、MP 消耗 / 上限 / 强力法术的三条小规则; 写坏了每一处都报出来、换成能用的;
## 没写的职业照旧(没有魔法纹章); 女巫师和它的五个占位技能(只有它看得到; 技能树的第 6 行); 要消耗职业专属资源的技能只对有那种资源的职业开;
## 技能表里的 burst 和读完之后的检查
func _test_sigils_config() -> void:
	JobDB.ensure_loaded()
	SkillDB.ensure_loaded()
	var rules := JobDB.sigils("sorceress")
	_check(JobDB.errors.is_empty() and SkillDB.errors.is_empty() and rules != null and rules.time == 10.0 and rules.cost_per == 10.0 and rules.max == 4 and rules.burst_min == 2
		and JobDB.def("sorceress").is_base() and JobDB.special("sorceress") == null and JobDB.def("sorceress").portrait != null and JobDB.def("sorceress").growth == {"int": 3.0, "mp": 4.0},
		"SIGIL CONFIG: the sorceress's sigils load - each lives 10 s, each makes spells cost 10%% more MP, at most 4 at a time, the powerful spell takes 2; she is a fourth base class with no gauge of her own, with a portrait  [%s / %s]" % [str(JobDB.errors), str(SkillDB.errors)])
	var plain := true
	for id in ["swordsman", "blade_god", "berserker", "blood_lord", "archer", "hawk_eye", "steamwright", "warrioress"]:
		plain = plain and JobDB.sigils(id) == null
	_check(plain and _class_ids(JobDB.base_classes()) == PackedStringArray(["swordsman", "archer", "steamwright", "sorceress", "warrioress"]),
		"SIGIL CONFIG: nobody else has sigils - the other four base classes and everything above them are as before")
	_check(rules.mp_cost(8.0, 0) == 8 and rules.mp_cost(8.0, 1) == 9 and rules.mp_cost(8.0, 2) == 10 and rules.mp_cost(8.0, 3) == 10 and rules.mp_cost(8.0, 4) == 11,
		"SIGIL RULES: each sigil adds 10% of the spell's own cost, rounded - 8 becomes 9 / 10 / 10 / 11 with one / two / three / four sigils")
	_check(rules.room_for(0) and rules.room_for(3) and not rules.room_for(4) and not rules.can_burst(0) and not rules.can_burst(1) and rules.can_burst(2) and rules.can_burst(5),
		"SIGIL RULES: room for a fourth sigil but not a fifth; the powerful spell will not go with fewer than two sigils, two or more will do")

	# --- 她的五个占位技能: 四发带属性的飞行物(魔法伤害、跟施放速度)在技能树的第 6 行, 强力法术在最右边; 别的人物看不到, 别人的清单不变
	var wanted := {"ember_bolt": "fire", "frost_bolt": "ice", "spark_bolt": "light", "shadow_bolt": "dark"}
	var bolts := true
	for id in wanted:
		var def := SkillDB.skill(id)
		bolts = bolts and def != null and def.owner_class == "sorceress" and def.magic and def.speed == SkillDef.SPEED_CAST and AttackDef.element_id(def.elements[0]) == str(wanted[id]) \
			and not def.bursts_sigils and not def.costs_special() and def.pos.y == 5 and def.req_level == 1 and def.requires.is_empty()
	var burst := SkillDB.skill("sigil_burst")
	_check(bolts and burst.bursts_sigils and burst.owner_class == "sorceress" and burst.elements.is_empty() and not burst.costs_special() and int(burst.mp.at(1)) == 60
		and burst.pos == Vector2i(4, 5) and SkillDB.skills_for("sorceress").size() == 19
		and _shown("sorceress", ["ember_bolt", true, "frost_bolt", true, "spark_bolt", true, "shadow_bolt", true, "sigil_burst", true, "rising_slash", false, "aura_burst", false, "saint_edge", false])
		and _shown("swordsman", ["ember_bolt", false, "sigil_burst", false]) and _shown("archer", ["sigil_burst", false]) and _shown("steamwright", ["frost_bolt", false]) and _shown("blade_god", ["sigil_burst", false])
		and SkillDB.skills_for("swordsman").size() == 19 and SkillDB.skills_for("archer").size() == 10 and SkillDB.skills_for("steamwright").size() == 10,
		"SIGIL CONFIG: the sorceress's five placeholder spells belong to her alone - four elemental bolts (fire / ice / light / dark, magic shots following casting speed) on the sixth row and the powerful spell at its right end; she sees the common skills plus those five and her six task-66 spells on rows 7 / 8, nobody else sees them and nobody else's list changes  [%d / %d / %d / %d]" % [SkillDB.skills_for("sorceress").size(), SkillDB.skills_for("swordsman").size(), SkillDB.skills_for("archer").size(), SkillDB.skills_for("steamwright").size()])

	# --- 要消耗职业专属资源的技能只对有那种资源的职业开: 女巫师没有特殊能力条, 看不到、学不了要消耗它的通用技能 Aura Burst; 别人也学不了强力法术
	var aura := SkillDB.skill("aura_burst")
	_check(aura.costs_special() and not aura.open_to("sorceress") and aura.open_to("swordsman") and not aura.open_to("archer") and not aura.open_to("steamwright")
		and not SkillDB.skill("rising_slash").open_to("sorceress") and not SkillDB.skill("basic_mastery").costs_special() and not SkillDB.skill("sigil_burst").open_to("swordsman") and SkillDB.skill("sigil_burst").open_to("sorceress"),
		"SIGIL CONFIG: a skill that spends a class resource is open only to classes that have it - Aura Burst (50 Battle Aura) requires the sword line even for other classes with gauges; the powerful spell is not open to anyone without sigils; a skill that spends nothing is open as before")
	var witch_book := SkillBook.new()
	witch_book.class_id = "sorceress"
	witch_book.add_sp(200)
	var sword_book := SkillBook.new()
	sword_book.class_id = "swordsman"
	sword_book.add_sp(200)
	_check(witch_book.why_not_learn("aura_burst", 1) == "Requires Swordsman" and not witch_book.learn("aura_burst", 1) and not witch_book.learn_free("aura_burst", 1) and not witch_book.is_learned("aura_burst")
		and witch_book.why_not_learn("ember_bolt", 1) == "" and witch_book.learn("ember_bolt", 1) and sword_book.why_not_learn("sigil_burst", 1) == "Requires Sorceress" and not sword_book.learn("sigil_burst", 1)
		and sword_book.why_not_learn("aura_burst", 1) == "Requires Lv.15",
		"SIGIL CONFIG: ...so such a skill cannot be learnt either way - the sorceress is told the required class (not by SP, not by a skill book) while her own spells learn fine; a swordsman learns Aura Burst as before (only the usual level requirement stands - the gauge is not what stops him)  [%s / %s / %s]" % [witch_book.why_not_learn("aura_burst", 1), sword_book.why_not_learn("sigil_burst", 1), sword_book.why_not_learn("aura_burst", 1)])
	_check(SkillDB.TREE_ROWS == 8 and SkillDB.tree_size() == Vector2i(5, 8) and SkillDB.tree_size(SkillDB.skills_for("sorceress")) == Vector2i(5, 8)
		and SkillDB.tree_size(SkillDB.skills_for("swordsman")) == Vector2i(5, 5) and SkillDB.tree_size(SkillDB.skills_for("steamwright")) == Vector2i(5, 5),
		"SIGIL CONFIG: the sixth row holds only the sorceress's own five skills and rows 7 / 8 her task-66 spells - her tree is 5 x 8, everyone else's stays 5 x 5")

	# --- 沿职业链继承: 自己没写的沿用上一档的, 自己写了的用自己的; 只写 time 也行(不加价、不限数、强力法术要 1 枚)
	_use_classes({"classes": [
		{"id": "mage", "name": "Mage", "sigils": {"time": 4}},
		{"id": "sage", "name": "Sage", "from": "mage", "level": 5},
		{"id": "saint", "name": "Saint", "from": "sage", "level": 10, "sigils": {"time": 9, "cost_per": 5}},
		{"id": "knight", "name": "Knight"},
	]})
	var lone := JobDB.sigils("mage")
	_check(JobDB.errors.is_empty() and lone != null and lone.time == 4.0 and lone.cost_per == 0.0 and lone.max == 0 and lone.burst_min == 1 and lone.room_for(99) and lone.mp_cost(8.0, 3) == 8
		and JobDB.sigils("sage") == lone and JobDB.sigils("saint") != lone and JobDB.sigils("saint").time == 9.0 and JobDB.sigils("saint").cost_per == 5.0 and JobDB.sigils("knight") == null,
		"SIGIL CONFIG: a time alone is enough - no surcharge, no cap, the powerful spell needs one sigil; sigils are handed down a class line unless a class brings its own; a class apart has none  [%s]" % str(JobDB.errors))

	# --- 写坏了: 不是一个对象 / time 写坏了的整块不要; 别的值写坏了换成能用的
	_use_sigils("sorceress", 5)
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 sigils 不是一个对象 {time, cost_per, max, burst_min}: '5'") and JobDB.sigils("sorceress") == null,
		"SIGIL VALIDATION: a sigils block that is not an object is reported and counts as no sigils  [%s]" % str(JobDB.errors))
	_use_sigils("sorceress", {"time": 0, "extra": 1})
	_check(JobDB.errors.size() == 2 and _reports(JobDB.errors, "的 sigils.time 要是一个 > 0 的数(一枚魔法纹章存在几秒): '0'") and _reports(JobDB.errors, "的 sigils 里有不认识的字段 'extra'")
		and JobDB.sigils("sorceress") == null, "SIGIL VALIDATION: a time of zero and an unknown key next to it are each reported; without a time there are no sigils  [%s]" % str(JobDB.errors))
	_use_sigils("sorceress", {"cost_per": 10, "max": 3, "burst_min": 2})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 sigils.time 要是一个 > 0 的数(一枚魔法纹章存在几秒)") and JobDB.sigils("sorceress") == null,
		"SIGIL VALIDATION: a block without a time is reported - how long a sigil lives is the one thing it cannot do without  [%s]" % str(JobDB.errors))
	for bad_time in [true, -3, "8", INF]:
		_use_sigils("sorceress", {"time": bad_time})
		_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 sigils.time 要是一个 > 0 的数(一枚魔法纹章存在几秒)") and JobDB.sigils("sorceress") == null,
			"SIGIL VALIDATION: a time that is %s is reported - and the block is dropped  [%s]" % [str(bad_time), str(JobDB.errors)])
	_use_sigils("sorceress", {"time": 8, "cost_per": -5, "max": 0, "burst_min": 0})
	var kept := JobDB.sigils("sorceress")
	_check(JobDB.errors.size() == 3 and _reports(JobDB.errors, "的 sigils.cost_per 要是一个 >= 0 的数(每枚魔法纹章让技能的 MP 消耗多百分之几): '-5'")
		and _reports(JobDB.errors, "的 sigils.max 要是一个 >= 1 的整数(同时最多攒几枚魔法纹章; 不写 = 不限): '0'") and _reports(JobDB.errors, "的 sigils.burst_min 要是一个 >= 1 的整数(强力法术至少攒了几枚才放得出; 不写 1): '0'")
		and kept != null and kept.time == 8.0 and kept.cost_per == 0.0 and kept.max == 0 and kept.burst_min == 1 and kept.room_for(99),
		"SIGIL VALIDATION: a negative surcharge, a cap of zero and a minimum of zero each fall back to what an omitted value means - no surcharge, no cap, one sigil - and the good time is kept  [%s]" % str(JobDB.errors))
	_use_sigils("sorceress", {"time": 8, "max": "four", "burst_min": 1.5, "cost_per": true})
	kept = JobDB.sigils("sorceress")
	_check(JobDB.errors.size() == 3 and _reports(JobDB.errors, "的 sigils.max 要是一个 >= 1 的整数(同时最多攒几枚魔法纹章; 不写 = 不限): 'four'")
		and _reports(JobDB.errors, "的 sigils.burst_min 要是一个 >= 1 的整数(强力法术至少攒了几枚才放得出; 不写 1): '1.5'") and _reports(JobDB.errors, "的 sigils.cost_per 要是一个 >= 0 的数(每枚魔法纹章让技能的 MP 消耗多百分之几): 'true'")
		and kept != null and kept.max == 0 and kept.burst_min == 1 and kept.cost_per == 0.0, "SIGIL VALIDATION: text, a fraction and true are none of them the numbers those three want  [%s]" % str(JobDB.errors))
	_use_sigils("sorceress", {"time": 8, "max": 2, "burst_min": 3})
	kept = JobDB.sigils("sorceress")
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 sigils.burst_min(3) 比 max(2) 还大: 强力法术永远攒不够, 先按 max 算")
		and kept != null and kept.burst_min == 2 and kept.max == 2 and kept.can_burst(2), "SIGIL VALIDATION: a minimum above the cap could never be met - reported, and brought down to the cap  [%s]" % str(JobDB.errors))
	_use_sigils("sorceress", {"time": 8, "max": 2, "burst_min": 2, "cost_per": 0})
	kept = JobDB.sigils("sorceress")
	_check(JobDB.errors.is_empty() and kept != null and kept.cost_per == 0.0 and kept.max == 2 and kept.burst_min == 2 and kept.mp_cost(8.0, 4) == 8 and not kept.room_for(2) and kept.can_burst(2),
		"SIGIL VALIDATION: a minimum equal to the cap is fine, and so is a surcharge written as zero - four sigils and an 8 MP spell still costs 8  [%s]" % str(JobDB.errors))
	_use_sigils("sorceress", {"time": 8, "burst_min": 30})
	kept = JobDB.sigils("sorceress")
	_check(JobDB.errors.is_empty() and kept != null and kept.burst_min == 30 and not kept.can_burst(29) and kept.can_burst(30), "SIGIL VALIDATION: without a cap any minimum is fine - thirty sigils before the spell goes off  [%s]" % str(JobDB.errors))
	_use_sigils("sorceress", {"time": 2.5, "cost_per": 12.5, "max": 7, "burst_min": 5})
	kept = JobDB.sigils("sorceress")
	_check(JobDB.errors.is_empty() and kept != null and kept.time == 2.5 and kept.cost_per == 12.5 and kept.max == 7 and kept.burst_min == 5 and kept.mp_cost(8.0, 4) == 12 and not kept.room_for(7),
		"SIGIL VALIDATION: a well-formed block loads with all four numbers - four sigils at 12.5%% make an 8 MP spell cost 12 (rounded), a seventh is refused  [%s]" % str(JobDB.errors))

	# --- 技能表里的 burst: 不是 true / false 的报出来、当没写; 写在被动技能上不用、不报(同别的主动技能字段); 通用的强力法术只有有魔法纹章的职业学得了(不算错)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var hit := {"from": 0.1, "to": 0.2, "box": [0, 0, 50, 60], "damage": 30}
	data["skills"] = [
		{"id": "finale", "name": "Finale", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "burst": true, "hits": [hit]},
		{"id": "yes_burst", "name": "Yes Burst", "type": "buff", "icon": "res://icon.svg", "pos": [1, 0], "burst": "yes", "heal": 10},
		{"id": "on_passive", "name": "On Passive", "type": "passive", "icon": "res://icon.svg", "pos": [2, 0], "burst": true, "stats": {"atk": 1}},
		{"id": "root", "name": "Root", "type": "attack", "icon": "res://icon.svg", "pos": [3, 0], "hits": [hit]},
		{"id": "later", "name": "Later", "type": "attack", "icon": "res://icon.svg", "pos": [4, 0], "max_rank": 3, "special": [0, 10], "hits": [hit]},
	]
	_use_skills(data)
	var plain_book := SkillBook.new()
	plain_book.class_id = "swordsman"
	plain_book.add_sp(200)
	var sigil_book := SkillBook.new()
	sigil_book.class_id = "sorceress"
	sigil_book.add_sp(200)
	_check(SkillDB.errors.size() == 1 and _reports(SkillDB.errors, "技能 'yes_burst' 的 burst 只能是 true / false: 'yes'") and not _reports(SkillDB.errors, "'on_passive'")
		and SkillDB.skill("later").costs_special() and not SkillDB.skill("later").open_to("sorceress") and SkillDB.skill("later").open_to("archer") and SkillDB.skill("later").special.at(3) == 20.0
		and SkillDB.skill("finale").bursts_sigils and not SkillDB.skill("yes_burst").bursts_sigils and not SkillDB.skill("on_passive").bursts_sigils and not SkillDB.skill("on_passive").costs_special()
		and SkillDB.skill("finale").open_to("sorceress") and not SkillDB.skill("finale").open_to("swordsman")
		and plain_book.why_not_learn("finale", 1) == "Needs sigils" and not plain_book.learn("finale", 1) and not plain_book.learn_free("finale", 1) and not plain_book.is_learned("finale")
		and plain_book.why_not_learn("root", 1) == "" and plain_book.learn("root", 1) and sigil_book.why_not_learn("finale", 1) == "" and sigil_book.learn("finale", 1),
		"SIGIL VALIDATION: burst on a buff that is not true / false is reported and counts as no; on a passive it is ignored like every other active-only field (a passive is never cast) and nothing is reported; a common powerful spell is open to the sorceress alone and that is no error, and so is a spell that costs no special at rank 1 but does later (Later: not open to the sorceress, open to the archer) - so the swordsman is told sigils are needed (neither SP nor a skill book gets it) while she learns it and he learns the plain spell next to it  [%s / %s / %s]" % [str(SkillDB.errors), plain_book.why_not_learn("finale", 1), sigil_book.why_not_learn("finale", 1)])
	# 第 8 行是底(第 6 ~ 8 行是女巫师自己的): 第 9 行报出来
	data["skills"].append({"id": "too_low", "name": "Too Low", "type": "attack", "icon": "res://icon.svg", "pos": [0, 8], "hits": [hit]})
	_use_skills(data)
	_check(SkillDB.errors.size() == 2 and _reports(SkillDB.errors, "技能 'too_low' 的 pos (0, 8) 超出了技能树窗口(5 列 x 8 行)"), "SIGIL VALIDATION: the eighth row is as far as the tree goes - a ninth is reported  [%s]" % str(SkillDB.errors))
	# 以下探针只保留自建的骑士和法师，不带四位真实职业的普攻定义。
	data.basic.erase("styles")
	# 天生具备的强力法术挂在一个没有魔法纹章的职业上: 进到那一档就学会了, 却永远放不出来
	data["skills"] = [
		{"id": "finale", "name": "Finale", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "burst": true, "hits": [hit]},
		{"id": "hex_gift", "name": "Hex Gift", "type": "attack", "icon": "res://icon.svg", "pos": [1, 0], "class": "knight", "granted": true, "burst": true, "hits": [hit]},
		{"id": "root", "name": "Root", "type": "attack", "icon": "res://icon.svg", "pos": [3, 0], "hits": [hit]},
	]
	_use_classes({"classes": [{"id": "mage", "name": "Mage", "sigils": {"time": 5}}, {"id": "knight", "name": "Knight"}]})
	_use_skills(data)
	_check(SkillDB.errors.size() == 1 and _reports(SkillDB.errors, "技能 'hex_gift' 天生具备、又是强力法术(要消耗魔法纹章), 可职业 knight 没有魔法纹章: 进到那一档就学会了, 却永远放不出来")
		and not SkillDB.skill("hex_gift").open_to("knight") and SkillDB.skill("finale").open_to("mage"), "SIGIL VALIDATION: a granted powerful spell on a class without sigils is reported - it would be learnt for free and never go off; meanwhile that class does not even see it  [%s]" % str(SkillDB.errors))
	# 谁都学不了的强力法术: 学得了它的职业全都没有魔法纹章
	data["skills"] = [
		{"id": "finale", "name": "Finale", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0], "burst": true, "hits": [hit]},
		{"id": "root", "name": "Root", "type": "attack", "icon": "res://icon.svg", "pos": [3, 0], "hits": [hit]},
	]
	_use_classes({"classes": [{"id": "knight", "name": "Knight"}]})
	_use_skills(data)
	_check(SkillDB.errors.size() == 1 and _reports(SkillDB.errors, "技能 'finale' 是强力法术(burst: 要消耗魔法纹章), 可学得了它的职业 knight 都没有魔法纹章(职业表里那一档和它上面都没写 sigils): 谁也看不到它、学不了")
		and not SkillDB.skill("finale").open_to("knight"), "SIGIL VALIDATION: a powerful spell that nobody can learn is reported - every class that owns it lacks sigils  [%s]" % str(SkillDB.errors))
	JobDB._reset()
	JobDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()

## 得纹章(放带属性的技能)、纹章各走各的钟、攒满了不要、蓝耗加价(四舍五入、这一下自己得的不算)、强力法术(不够放不出、放成了全拿走 / 不加价 / 报出组合)、
## MP 不够按加过价的算、死了 / 重生 / 读档 / 换职业 / 转职、别的职业(没有魔法纹章的 / 又有条又有纹章的 / 指令放的回蓝 / 带属性的强力法术)
func _test_sigils_rules() -> void:
	_probe_moves(["rising_slash", "flame_slash"])
	var main := await _spawn_sorceress()
	var player := _player(main)
	_learn_witch(player)
	var ember := SkillDB.skill("ember_bolt")
	var blast := SkillDB.skill("sigil_burst")
	var bursts: Array = []
	var fails: Array = []
	player.sigils_burst.connect(func(def: SkillDef, mix: Dictionary) -> void: bursts.append([def.id, mix.duplicate(true)]))
	player.skill_failed.connect(func(def: SkillDef, why: String) -> void: fails.append([def.id, why]))
	var idle := func() -> bool: return player.state != Entity.State.ATTACK
	_check(Game.new_class == "" and player.class_id == "sorceress" and player.sigil_rules() != null and player.sigil_count() == 0 and player.sigils().is_empty() and not player.has_special()
		and player.mp_cost(ember) == 8 and player.mp_cost(blast) == 60 and player.burst_need() == 2 and not player.burst_ready() and player.mp == float(player.max_mp),
		"SIGILS: a character created as a sorceress starts without sigils - spells cost what the table says and the powerful spell is not ready  [max MP %d]" % player.max_mp)

	# --- MP 消耗按人物自己的技能等级算完再加价: 升龙斩学到 2 级要 9, 一枚纹章 10
	player.skills.learn("rising_slash", player.level)
	var rising := SkillDB.skill("rising_slash")
	player.gain_sigil(0)
	var rank_cost := player.mp_cost(rising)
	player._sigils.clear()
	player.mp = float(player.max_mp)
	player.mp_regen = 0.0
	_check(player.skills.rank("rising_slash") == 2 and player.mp_cost(rising) == 9 and rank_cost == 10,
		"SIGILS: the surcharge is laid on what the spell costs at the player's own rank - Rising Slash at rank 2 costs 9, 10 with one sigil  [%d / %d]" % [player.mp_cost(rising), rank_cost])

	# --- 放一个带属性的技能得一枚对应属性的纹章; 这一下自己得的不算在它的消耗里
	var mp0 := player.mp
	var cast := player.try_cast(0)
	_check(cast and _sigil_elements(player) == [0] and player.mp == mp0 - 8.0 and bursts.is_empty(),
		"SIGILS: casting the fire spell leaves a Fire sigil - the cast itself cost the plain 8 (its own sigil comes after the cost is paid)  [%s / %d]" % [str(_sigil_elements(player)), int(player.mp - mp0)])
	await _until(idle, 40)

	# --- 强力法术: 一枚不够
	mp0 = player.mp
	var refused := player.try_cast(4)
	_check(not refused and fails == [["sigil_burst", "Needs 2 sigils"]] and _sigil_elements(player) == [0] and player.mp == mp0 and player.skills.cooldown_left("sigil_burst") == 0.0
		and player.state != Entity.State.ATTACK and bursts.is_empty() and not player._is_ready(blast),
		"SIGIL BURST: with one sigil the powerful spell refuses - Needs 2 sigils, nothing is spent, the sigil stays, and a forced cancel would not even buffer it  [%s]" % str(fails))

	# --- 身上有一枚了: 下一个法术贵 10%(8 -> 9), 放完多一枚冰的
	mp0 = player.mp
	cast = player.try_cast(1)
	_check(cast and _sigil_elements(player) == [0, 1] and player.mp == mp0 - 9.0,
		"SIGILS: with one sigil held the next spell costs 10%% more (8 -> 9) and leaves an Ice sigil after it - two now, in the order gained  [%s / %d]" % [str(_sigil_elements(player)), int(mp0 - player.mp)])
	await _until(idle, 40)
	# --- 无属性的技能一样加价(2 级的升龙斩 9 -> 11), 但不得纹章; 普攻不加价也不得
	mp0 = player.mp
	cast = player.try_cast(5)
	_check(cast and _sigil_elements(player) == [0, 1] and player.mp == mp0 - 11.0,
		"SIGILS: a spell without an element pays the surcharge too (Rising Slash at rank 2: 9 -> 11 with two sigils) but leaves no sigil  [%d]" % int(mp0 - player.mp))
	await _until(idle, 60)
	mp0 = player.mp
	player._basic_attack()
	await _until(idle, 60)
	_check(_sigil_elements(player) == [0, 1] and player.mp == mp0, "SIGILS: a basic attack neither costs MP nor leaves a sigil")

	# --- 加价四舍五入: 三枚 8 -> 10, 四枚 8 -> 11; 攒满了(上限 4)第五枚不要; 强力法术照旧 60
	player.gain_sigil(2)
	var at_three := player.mp_cost(ember)
	var blast_at_three := player.mp_cost(blast)
	player.gain_sigil(3)
	var at_four := player.mp_cost(ember)
	player.gain_sigil(1)
	_check(at_three == 10 and at_four == 11 and blast_at_three == 60 and _sigil_elements(player) == [0, 1, 2, 3],
		"SIGILS: three sigils make 8 into 10 and four into 11 (rounded); the powerful spell stays at its plain 60 however many are held; a fifth sigil is refused - the cap is 4  [%d / %d]" % [at_three, at_four])

	# --- 强力法术放成了: 纹章全拿走(有两枚就够, 四枚也全拿), MP 照技能表(不加价), 进冷却, 报出组合
	player.mp = float(player.max_mp)
	mp0 = player.mp
	var went := player.try_cast(4)
	_check(went and _sigil_elements(player) == [] and player.mp == mp0 - 60.0 and player.skills.cooldown_left("sigil_burst") > 7.0
		and bursts == [["sigil_burst", {"fire": 1, "ice": 1, "light": 1, "dark": 1}]],
		"SIGIL BURST: with four sigils the powerful spell goes off - it takes all four (two would have done), costs its plain 60 with no surcharge, starts its cooldown and reports the mix  [%s / %s]" % [str(bursts), str(fails)])
	await _until(idle, 60)
	player.mp = float(player.max_mp)
	player.skills.reset_cooldowns()
	player.gain_sigil(0)
	player.gain_sigil(0)
	mp0 = player.mp
	var twice := player.try_cast(4)
	await _until(idle, 60)
	_check(twice and _sigil_elements(player) == [] and bursts.size() == 2 and bursts[1] == ["sigil_burst", {"fire": 2}] and player.mp == mp0 - 60.0,
		"SIGIL BURST: exactly two sigils are enough - two Fire sigils go off as one mix of Fire x2; the spell has no element of its own, so it leaves no sigil behind  [%s]" % str(bursts))

	# --- 每枚各走各的钟: 先得的先没
	player.gain_sigil(0)
	await _step(30)
	player.gain_sigil(1)
	await _step(562)   # 第一枚走了 592 帧(9.87 秒), 第二枚 562 帧(9.37 秒)
	var clock: Array = player.sigils()
	_check(_sigil_elements(player) == [0, 1] and absf(float(clock[0]["left"]) - (10.0 - 592.0 / 60.0)) < 0.05 and absf(float(clock[1]["left"]) - (10.0 - 562.0 / 60.0)) < 0.05,
		"SIGILS: each sigil keeps its own clock - 9.9 s on, the first has about 0.13 s left and the second 0.63 s  [%.2f / %.2f]" % [float(clock[0]["left"]), float(clock[1]["left"])])
	await _step(20)
	_check(_sigil_elements(player) == [1], "SIGILS: the first sigil laps after 10 s; the one gained half a second later stays")
	await _step(24)
	_check(player.sigil_count() == 0 and player.sigils().is_empty(), "SIGILS: ...and the second laps half a second after the first")

	# --- MP 不够(按加过价的消耗算): 什么都不扣、不得纹章、不进冷却; 纹章没了同样的 MP 就够
	player.gain_sigil(2)
	player.mp = 8.0
	var short := player.try_cast(0)
	_check(not short and fails.size() == 2 and fails[1] == ["ember_bolt", "Not enough MP"] and _sigil_elements(player) == [2] and player.mp == 8.0
		and player.skills.cooldown_left("ember_bolt") == 0.0 and player.mp_cost(ember) == 9 and not player._is_ready(ember),
		"SIGILS: MP is checked against the raised cost - 8 MP do not pay for a 9 MP spell: skill_failed says Not enough MP, nothing is spent, no sigil, no cooldown  [%s]" % str(fails))
	player._sigils.clear()
	_check(player.mp == 8.0 and player._is_ready(ember) and player.mp_cost(ember) == 8, "SIGILS: without sigils the same 8 MP do pay for it")

	# --- 死了的时候时间不走; 复活了纹章也没了
	player.gain_sigil(0)
	player.gain_sigil(3)
	var left0: float = player.sigils()[0]["left"]
	player.die()
	await _step(30)
	var held := _sigil_elements(player) == [0, 3] and absf(float(player.sigils()[0]["left"]) - left0) < 0.001
	player.reset(player.global_position)
	_check(held and not player.is_dead() and player.sigil_count() == 0 and player.sigils().is_empty(), "SIGILS: while dead the sigils' clocks stand still, and the respawn clears them")
	await _step(105)   # 等 Game 的复活计时器到点, 免得它等一会儿来碰已经站起来的人物

	# --- 读档 / 重生 / 换职业: 纹章一并清掉; 没有魔法纹章的职业什么也不得、蓝耗照旧
	player.gain_sigil(0)
	player.apply_save(player.to_save())
	var after_load := player.sigil_count() == 0
	player.gain_sigil(1)
	player.reset(player.global_position)
	var after_reset := player.sigil_count() == 0
	player.gain_sigil(2)
	player.gain_sigil(3)
	var switched := player.set_base_class("swordsman")
	var flame := SkillDB.skill("flame_slash")
	player.gain_sigil(0)
	player.skills.add_sp(50)
	var learned_flame := player.skills.learn("flame_slash", player.level)
	player.skills.set_slot(0, "flame_slash")
	player.mp_regen = 0.0   # 学技能刷新了能力, 回复量算回来了: 再关掉
	player.mp = float(player.max_mp)
	mp0 = player.mp
	var plain_cast := player.try_cast(0)
	_check(after_load and after_reset and switched and learned_flame and plain_cast and player.sigil_count() == 0 and player.sigil_rules() == null
		and player.mp == mp0 - float(int(flame.mp.at(1))) and player.mp_cost(flame) == int(flame.mp.at(1)) and player.burst_need() == 1 and not player.burst_ready(),
		"SIGILS: loading a save, respawning and choosing another class all clear the sigils; a swordsman casting the common Fire Slash gets no sigil and pays the table's MP - only classes with sigils gain them, and such a class can never have the powerful spell ready  [%d / %d]" % [int(mp0 - player.mp), int(flame.mp.at(1))])
	await _drop(main)

	# --- 指令放的回蓝按实际扣的算: 每枚加 25%, 一枚的时候 8 -> 10, 回 20% 是 2(照 8 算是 1)
	_use_sigils("sorceress", {"time": 10, "cost_per": 25})
	_check(JobDB.errors.is_empty(), "SIGILS: setup - sigils that make each spell 25%% dearer  [%s]" % str(JobDB.errors))
	main = await _spawn_sorceress()
	player = _player(main)
	player.skills.learn("ember_bolt", player.level)
	player.gain_sigil(0)
	var refunded: Array = []
	player.mp_refunded.connect(func(amount: int) -> void: refunded.append(amount))
	mp0 = player.mp
	var by_command := player._cast_skill(SkillDB.skill("ember_bolt"), false, true)
	_check(by_command and player.mp == mp0 - 10.0 + 2.0 and refunded == [2],
		"SIGILS: a spell cast by its command gives back a fifth of what it really cost - 10 with one sigil, so 2 back (the plain 8 would give 1)  [%d / %s]" % [int(mp0 - player.mp), str(refunded)])
	await _drop(main)

	# --- 又有特殊能力条、又有魔法纹章的职业: 两样各管各的
	_use_sigils("swordsman", {"time": 10, "cost_per": 10, "burst_min": 1})
	_check(JobDB.errors.is_empty(), "SIGILS: setup - a swordsman with sigils as well as his gauge  [%s]" % str(JobDB.errors))
	main = await _spawn_main()
	player = _player(main)
	player.skills.add_sp(50)
	player.skills.learn("flame_slash", player.level)
	player.skills.set_slot(0, "flame_slash")
	var both := player.try_cast(0)
	_check(both and _sigil_elements(player) == [0] and is_equal_approx(player.special, 6.0) and player.has_special() and player.sigil_rules() != null and player.burst_ready(),
		"SIGILS: a class can have a gauge and sigils at once - the common Fire Slash cast by a swordsman with sigils leaves a Fire sigil and still raises Battle Aura by the usual 6  [%s / %s]" % [str(_sigil_elements(player)), str(player.special)])
	await _drop(main)
	JobDB._reset()
	JobDB.ensure_loaded()

	# --- 带属性的强力法术: 先查纹章够不够、再查 MP; 放成了先把纹章全拿走, 再得它自己那一枚
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	data["skills"].append({"id": "finale", "name": "Finale", "type": "attack", "icon": "res://icon.svg", "pos": [1, 4], "class": "sorceress", "magic": true, "element": "ice", "burst": true, "mp": 70,
		"hits": [{"from": 0.1, "to": 0.2, "box": [6, 0, 110, 110], "damage": 200}]})
	_use_skills(data)
	_probe_moves(["rising_slash"])
	_check(SkillDB.errors.is_empty(), "SIGILS: setup - an elemental powerful spell costing 70 MP  [%s]" % str(SkillDB.errors))
	main = await _spawn_sorceress()
	player = _player(main)
	player.skills.add_sp(50)
	player.skills.learn("finale", player.level)
	player.skills.set_slot(0, "finale")
	player.mp_regen = 0.0
	fails = []
	var more: Array = []
	player.skill_failed.connect(func(def: SkillDef, why: String) -> void: fails.append([def.id, why]))
	player.sigils_burst.connect(func(def: SkillDef, mix: Dictionary) -> void: more.append([def.id, mix]))
	player.gain_sigil(0)
	player.mp = 10.0
	var lacking := player.try_cast(0)
	player.gain_sigil(1)
	var no_mp := player.try_cast(0)
	player.mp = 80.0
	var went_off := player.try_cast(0)
	_check(not lacking and not no_mp and went_off and fails == [["finale", "Needs 2 sigils"], ["finale", "Not enough MP"]] and _sigil_elements(player) == [1] and player.mp == 10.0
		and more == [["finale", {"fire": 1, "ice": 1}]],
		"SIGIL BURST: sigils are checked before MP (one sigil and no MP: Needs 2 sigils); an elemental powerful spell takes the mix first and then leaves its own sigil - one Ice after a Fire + Ice burst, 70 MP paid  [%s / %s]" % [str(fails), str(more)])
	await _drop(main)
	JobDB._reset()
	JobDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()

	# --- 转职也清掉; 下一档没写 sigils 的沿用上一档的
	_use_classes({"classes": [{"id": "mage", "name": "Mage", "sigils": {"time": 10}}, {"id": "sage", "name": "Sage", "from": "mage", "level": 1}]})
	Game.new_class = "mage"
	main = await _spawn_main()
	player = _player(main)
	_check(player.class_id == "mage" and player.sigil_rules() != null, "SIGILS: setup - a character created as the fixture class that has sigils, with an advancement above it  [%s]" % str(JobDB.errors))
	player.gain_sigil(0)
	var why := player.advance_to("sage")
	_check(why == "" and player.class_id == "sage" and player.sigil_count() == 0 and player.sigil_rules() != null and player.sigil_rules().time == 10.0,
		"SIGILS: advancing into the next class clears the sigils; the new class keeps the same sigil rules, handed down  [%s]" % why)
	await _drop(main)
	JobDB._reset()
	JobDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()

## 女巫师没有第三条状态条; 物品栏上方那一排里的纹章图标; 技能栏的格子按加过价的 MP 消耗 / 纹章够不够变暗; 提示框里的 MP / 纹章那几行;
## 头顶的飘字(强力法术报组合、放不出报原因); 技能窗口里女巫师自己的技能在第 6 行、看不到 Aura Burst; 换语言; 选人界面上的第四张职业卡片
func _test_sigils_ui() -> void:
	var main := await _spawn_sorceress()
	var player := _player(main)
	var hud: CanvasLayer = main.get_node("HUD")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _step(2)
	_check(hud.special_bar() == null and hud._vitals_box.get_child_count() == 2, "SIGIL UI: the sorceress has no third bar - the bottom panel holds HP and MP only")
	_learn_witch(player)
	await _mouse_move(Vector2(-200.0, -200.0))   # 鼠标别停在技能栏上
	var strip = skills_ui._buff_strip

	# --- 纹章的图标: 按得的先后, 属性的颜色和名字、还剩几秒
	player.gain_sigil(0)
	player.gain_sigil(1)
	await _step(2)
	var icons: Array = strip.sigils
	_check(icons.size() == 2 and icons[0]["name"] == "Fire" and icons[0]["color"] == ItemDB.ELEMENT_COLORS[0] and icons[0]["left"] > 9.8 and icons[0]["left"] <= 10.0 and icons[0]["total"] == 10.0
		and icons[1]["name"] == "Ice" and icons[1]["color"] == ItemDB.ELEMENT_COLORS[1] and not icons[0]["control"] and strip.statuses.is_empty() and strip.buffs.is_empty(),
		"SIGIL UI: the strip above the item bar lists the sigils in the order gained - Fire then Ice, each in its element's colour with about 10 s left  [%s]" % str(icons))
	await _step(120)
	_check(strip.sigils.size() == 2 and float(strip.sigils[0]["left"]) < 8.0, "SIGIL UI: the icons' seconds count down  [%.2f]" % float(strip.sigils[0]["left"]))

	# --- 技能栏: 按加过价的消耗变暗(一枚纹章: 火弹要 9, MP 9 亮 / 8 暗); 强力法术纹章不够的时候暗
	player._sigils.clear()
	player.gain_sigil(0)
	player.mp = 9.0
	await _step(2)
	_check(not skills_ui.bar_slot(0).dimmed and skills_ui.bar_slot(4).dimmed,
		"SIGIL UI: with one sigil the fire bolt costs 9 - 9 MP keep its slot lit; the powerful spell's slot is dim (it takes two)")
	# MP 是满的也暗: 这一下暗只是因为纹章不够
	player.mp = float(player.max_mp)
	await _step(2)
	_check(skills_ui.bar_slot(4).dimmed and not skills_ui.bar_slot(0).dimmed,
		"SIGIL UI: with full MP and one sigil the powerful spell's slot is still dim - it takes two")
	player.mp = 8.0
	await _step(2)
	_check(skills_ui.bar_slot(0).dimmed, "SIGIL UI: 8 MP - enough by the table, not enough with the surcharge - and the slot dims")
	player._sigils.clear()
	await _step(2)
	_check(not skills_ui.bar_slot(0).dimmed, "SIGIL UI: with no sigil the same 8 MP light it again")
	player.gain_sigil(0)
	player.gain_sigil(1)
	player.mp = float(player.max_mp)
	await _step(2)
	_check(not skills_ui.bar_slot(4).dimmed, "SIGIL UI: two sigils and full MP - the powerful spell's slot lights up")

	# --- 提示框: MP 那一行写着现在的消耗和加价(红字); 带属性的技能多一行纹章(属性的颜色)
	player._sigils.clear()
	player.gain_sigil(0)
	await _step(2)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	var rows := _tooltip_rows(skills_ui)
	_check(rows.get("MP", "") == "9  (+1)" and _tooltip_color(skills_ui, "MP") == UiKit.BAD and rows.get("Sigil", "") == "Fire" and _tooltip_color(skills_ui, "Sigil") == ItemDB.ELEMENT_COLORS[0]
		and rows.get("Element", "") == "Fire" and not rows.has("Sigils"),
		"SIGIL UI: the fire bolt's tooltip with one sigil - MP  9 (+1) in red, a Sigil row naming Fire in the fire colour, and no row for the powerful spell  [%s / %s]" % [str(rows), str(_tooltip_color(skills_ui, "MP"))])
	# --- 冰霜弹: 纹章那一行是冰的名字、冰的颜色
	await _mouse_move(skills_ui.bar_slot(1).get_global_rect().get_center())
	await _step(2)
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Sigil", "") == "Ice" and _tooltip_color(skills_ui, "Sigil") == ItemDB.ELEMENT_COLORS[1] and rows.get("Element", "") == "Ice",
		"SIGIL UI: the frost bolt's Sigil row names Ice in the ice colour  [%s]" % str(rows))
	# --- 强力法术: 不够的时候红字, 够了绿字; 它的 MP 不加价、没有纹章那一行
	await _mouse_move(Vector2(-200.0, -200.0))
	await _step(2)
	await _mouse_move(skills_ui.bar_slot(4).get_global_rect().get_center())
	await _step(2)
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Sigils", "") == "Needs 2 sigils  ·  1 held" and _tooltip_color(skills_ui, "Sigils") == UiKit.BAD and rows.get("MP", "") == "60" and _tooltip_color(skills_ui, "MP") == UiKit.TEXT and not rows.has("Sigil"),
		"SIGIL UI: the powerful spell's tooltip with one sigil - Needs 2 sigils  ·  1 held in red, MP at its plain 60 in the usual colour, no Sigil row (it has no element)  [%s / %s]" % [str(rows), str(_tooltip_color(skills_ui, "Sigils"))])
	player.gain_sigil(3)
	await _step(2)
	await _mouse_move(Vector2(-200.0, -200.0))
	await _step(2)
	await _mouse_move(skills_ui.bar_slot(4).get_global_rect().get_center())
	await _step(2)
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Sigils", "") == "All sigils  ·  2 held" and _tooltip_color(skills_ui, "Sigils") == UiKit.GOOD, "SIGIL UI: ...with two - All sigils  ·  2 held in green  [%s]" % str(rows))
	await _mouse_move(Vector2(-200.0, -200.0))
	await _step(2)

	# --- 强力法术放出来: 头顶报组合, 那一排清空
	var went := player.try_cast(4)
	await _step(2)
	var burst_text: FloatingText = _floating_node(main, "Sigil burst  ·  Fire  ·  Dark")
	_check(went and burst_text != null and burst_text.color == UiKit.KEY and burst_text.font_size == 18 and strip.sigils.is_empty(),
		"SIGIL UI: the powerful spell floats the mix it spent - Sigil burst  ·  Fire  ·  Dark in gold - and the strip is empty again  [%s / %d]" % [str(went), int(player.mp)])
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	# --- 纹章不够按了: 红字
	player.skills.reset_cooldowns()
	await _press("skill_5")
	await _step(2)
	var refused_text: FloatingText = _floating_node(main, "Needs 2 sigils")
	_check(refused_text != null and refused_text.color == UiKit.BAD and not player.is_queued_for_deletion(), "SIGIL UI: pressing the powerful spell's key with no sigil floats the reason in red")

	# --- 技能窗口: 她自己的五个在第 6 行(304 x 368), 看不到 Aura Burst; 第 6 行要滚才看得到
	await _mouse_move(Vector2(1000.0, 150.0))
	await _press("toggle_skills")
	await _step(2)
	_check(skills_ui.tree_ids().has("sigil_burst") and skills_ui.tree_ids().has("spark_bolt") and skills_ui.tree_slot("aura_burst") == null and skills_ui.tree_slot("ember_bolt") != null
		and skills_ui._tree.custom_minimum_size == Vector2(304.0, 352.0), "SIGIL UI: her skill tree holds the five placeholder spells and her six task-66 spells on three compact rows (304 x 352) and no Aura Burst  [%s]" % str(skills_ui._tree.custom_minimum_size))
	skills_ui.reveal("sigil_burst")
	await _step(2)
	_check(skills_ui._tree_scroll.scroll_vertical == 0, "SIGIL UI: after removing empty rows the powerful spell is in view without scrolling")
	await _mouse_move(skills_ui.tree_slot("ember_bolt").get_global_rect().get_center())
	await _step(2)
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Sigil", "") == "Fire" and rows.get("MP", "") == "8", "SIGIL UI: the tooltip in the tree tells the same - the fire bolt leaves a Fire sigil and costs its plain 8 with none held  [%s]" % str(rows))

	# --- 中文: 提示框 / 飘字 / 职业名跟着换
	I18n.set_locale("zh_CN")
	await _mouse_move(Vector2(-200.0, -200.0))
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("ember_bolt").get_global_rect().get_center())
	await _step(2)
	rows = _tooltip_rows(skills_ui)
	var zh_tip: bool = rows.get("纹章", "") == "火" and rows.get("属性", "") == "火" and rows.get("MP", "") == "8" and not rows.has("Sigil")
	player.skills.reset_cooldowns()
	player.mp = float(player.max_mp)
	player.gain_sigil(0)
	player.gain_sigil(0)
	var zh_cast := player.try_cast(4)
	await _step(2)
	_check(zh_tip and zh_cast and _floating_node(main, "纹章爆发  ·  火 x2") != null and player.class_title() == "女巫师",
		"SIGIL UI: in Chinese the tooltip's Sigil row, the floating mix (two of a kind: the count stays x2) and the class name follow  [%s / %d]" % [str(rows), int(zh_cast)])
	I18n.set_locale("en")
	await _step(2)
	await _drop(main)

	# --- 没有魔法纹章的职业(剑士): 提示框里没有纹章那几行, MP 就是技能表里的数
	main = await _spawn_main()
	player = _player(main)
	skills_ui = main.get_node("SkillUI")
	player.set_base_class("warrioress")
	player.skills.add_sp(50)
	player.skills.learn("flame_slash", player.level)
	player.skills.set_slot(0, "flame_slash")
	await _step(2)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	rows = _tooltip_rows(skills_ui)
	_check(rows.get("Element", "") == "Fire" and rows.get("MP", "") == "12" and not rows.has("Sigil") and not rows.has("Sigils") and skills_ui._buff_strip.sigils.is_empty(),
		"SIGIL UI: a warrioress's tooltip for Fire Slash has the Element row but no Sigil row - his class has no sigils - and MP at the table's 12  [%s]" % str(rows))
	await _drop(main)

	# --- 选人界面: 第四张职业卡片是女巫师, 选它之后说明跟着换
	SaveDB.erase()
	var title := await _spawn_title()
	await _press("ui_accept")
	_check(title.create_open() and title.create_step() == 1, "SIGIL UI: an empty slot opens the creation panel")
	title.name_edit().text_submitted.emit("Ada")
	var fourth_card: TextureRect = title.class_portrait(3)
	await _press("move_right")
	await _press("move_right")
	await _press("move_right")
	await _step(2)
	var card_rect: Rect2 = fourth_card.get_parent().get_parent().get_parent().get_global_rect()
	var desc_rect: Rect2 = title._class_desc.get_global_rect()
	var fits := true
	for i in title.class_card_count():
		var picture: TextureRect = title.class_portrait(i)
		var frame: Rect2 = picture.get_parent().get_parent().get_parent().get_global_rect()
		fits = fits and frame.encloses(picture.get_global_rect()) and frame.size.x == TitleScreen._class_card_width(title.class_card_count()) and frame.end.y <= desc_rect.position.y
	_check(title.create_step() == 2 and title.class_card_count() == 5 and title.class_name_at(3) == "Sorceress" and title.chosen_class() == 3
		and title.class_desc_text() == I18n.t(JobDB.def("sorceress").desc) and fourth_card != null and fourth_card.texture != null,
		"SIGIL UI: the fourth class card is the Sorceress with its portrait; picking it shows its description (which spells out the sigil rules)")
	_check(fits and card_rect.size.y > 46.0 and desc_rect.position.y >= card_rect.end.y,
		"SIGIL UI: a class card is as tall as its name plus its portrait - the pictures sit inside their cards, above the description (they used to spill over it)  [%s / %s]" % [str(card_rect), str(desc_rect)])
	I18n.set_locale("zh_CN")
	await _step(2)
	_check(title.class_name_at(3) == "女巫师" and title.class_desc_text() == I18n.t(JobDB.def("sorceress").desc) and title.chosen_class() == 3, "SIGIL UI: ...and in Chinese")
	I18n.set_locale("en")
	await _step(2)
	title.queue_free()
	await get_tree().process_frame

# ---------------------------------------------------------------- 战意: 渴战 -> 虚弱(女战士)
## 生成主场景并进单房间的地牢, 新人物是女战士(和选人界面定职业走的是同一个口子: Game.new_class)
func _spawn_warrioress() -> Node2D:
	Game.new_class = "warrioress"
	return await _spawn_main()

## 人物站在 spot 左边 55 px 朝右放技能栏第 slot 格的技能, 等它打在 target 身上: 返回那一下的伤害(-1 = 没放出来 / 没打中)。
## 打完等施放的动作播完
func _skill_hit(main: Node2D, slot: int, target: Monster, spot: Vector2) -> int:
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	player.global_position = _at(main, spot + Vector2(-55.0, 0.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	target.global_position = _at(main, spot)
	target.velocity = Vector2.ZERO
	target.knockback = Vector2.ZERO
	await _step(2)
	var got: Array = []
	var heard := func(_attacker: Entity, victim: Entity, _hitbox: Hitbox, damage: int) -> void:
		if victim == target:
			got.append(damage)
	battle.hit_landed.connect(heard)
	var cast := player.try_cast(slot)
	var landed := await _until(func() -> bool: return not got.is_empty(), 90)
	battle.hit_landed.disconnect(heard)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	return int(got[0]) if cast and landed else -1

## 给人物学测试要用的通用技能(飞刃: 打一下、不挑飞; 斗气爆发: 要 50 点特殊能力), 技能栏第 0 / 1 格; 永不暴击
func _learn_will_skills(player: Player) -> void:
	player.skills.add_sp(600)
	for id in ["flying_blade", "rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "charge_strike", "aura_burst"]:
		player.skills.learn(id, 15)   # 等级直接给够: 斗气爆发的前置是冲撞斩, 它的前置是三连斩 3 级, 再往前是升龙斩 3 级
	player.skills.set_slot(0, "flying_blade")
	player.skills.set_slot(1, "aura_burst")
	player.crit_rate = -1000.0   # 永不暴击(学技能会刷新能力, 所以放在后面)

## 装备等的加成合在速度倍率里的那一个因子(1 + 加成 / 100): 人物窗口里攻速 / 移速写的那一截按它放大(见 Player.speed_bonus)
func _gear_factor(player: Player, key: String) -> float:
	return 1.0 + float(player.stat_bonuses.get(key, 0.0)) / 100.0

## 把人物的四个信号记进 started(进渴战)/ weakened(进虚弱)/ ended(虚弱结束)/ drunk(吸血)里
func _hear_will(player: Player, started: Array, weakened: Array, ended: Array, drunk: Array) -> void:
	player.bloodthirst_started.connect(func(time: float) -> void: started.append(time))
	player.weakened.connect(func(time: float) -> void: weakened.append(time))
	player.weakness_ended.connect(func() -> void: ended.append(1))
	player.lifestealed.connect(func(amount: int) -> void: drunk.append(amount))

## 职业表 special 里的渴战(bloodthirst) / 虚弱(weaken)和普攻打中才涨的那一项(gain.basic): 读出来的值; 写坏了每一处都报出来、换成能用的;
## 没写的职业照旧; 和过热互斥; 沿职业链继承; 女战士是第五个基础职业, 没有自己的占位技能(这套机制不靠技能)
func _test_will_config() -> void:
	JobDB.ensure_loaded()
	SkillDB.ensure_loaded()
	var will := JobDB.special("warrioress")
	var b: CharacterDB.Special.Bloodthirst = will.bloodthirst if will != null else null
	var w: CharacterDB.Special.Weaken = b.weaken if b != null else null
	_check(JobDB.errors.is_empty() and SkillDB.errors.is_empty() and will != null and will.name == "Battle Will" and will.max == 100.0 and will.color == Color("ff4f7e")
		and will.gain == {"hit": 0.0, "kill": 0.0, "hurt": 0.0, "cast": 0.0, "per_second": 0.0, "basic": 10.0} and will.decay_after == 5.0 and will.decay_per_second == 8.0
		and will.bands.is_empty() and will.overheat == null and b != null and b.time == 8.0 and b.damage == 150.0 and b.attack_speed == 130.0 and b.move_speed == 130.0
		and b.lifesteal == 10.0 and w != null and w.time == 5.0 and w.damage == 50.0 and w.speed == 50.0,
		"WILL CONFIG: the warrioress's gauge loads - Battle Will, 0 to 100, +10 for every basic attack that lands, draining 8 a second 5 s after the last one; full -> bloodthirst for 8 s (150% damage, 130% attack and move speed, 10% lifesteal), then weakened for 5 s at half damage and speed")
	_check(CharacterDB.GAIN_SOURCES.has("basic") and CharacterDB.GAIN_SOURCES.has("hit") and CharacterDB.GAIN_SOURCES.has("per_second"),
		"WILL CONFIG: basic is one of the things a gauge can rise on, next to hit and the rest")
	var plain := true
	for id in ["swordsman", "blade_god", "berserker", "blood_lord", "archer", "hawk_eye", "steamwright"]:
		var one := JobDB.special(id)
		plain = plain and one != null and one.bloodthirst == null and float(one.gain["basic"]) == (5.0 if id in ["archer", "hawk_eye"] else 0.0)
	_check(plain and JobDB.special("sorceress") == null and JobDB.sigils("sorceress") != null,
		"WILL CONFIG: other gauges have no bloodthirst and only the archer line gains five Aim from basics (the sorceress still has no gauge at all, only sigils)")
	var job := JobDB.def("warrioress")
	_check(job != null and job.is_base() and job.display_name == "Warrioress" and job.desc != "" and job.portrait != null and job.growth == {"str": 2.0, "vit": 1.0}
		and _class_ids(JobDB.base_classes()) == PackedStringArray(["swordsman", "archer", "steamwright", "sorceress", "warrioress"]) and JobDB.next("warrioress").is_empty(),
		"WILL CONFIG: the warrioress is the fifth base class offered at character creation, with a portrait and a growth toward Strength; no class comes after it yet")
	_check(SkillDB.skills_for("warrioress").size() == 10 and SkillDB.skills_for("swordsman").size() == 19
		and _shown("warrioress", ["aura_burst", false, "rising_slash", false, "war_cry", true, "steam_bolt", false, "ember_bolt", false, "sigil_burst", false, "saint_edge", false, "rage_swing", false])
		and _shown("sorceress", ["aura_burst", false]) and _shown("steamwright", ["aura_burst", false]),
		"WILL CONFIG: the warrioress gets her own two attacks, shared abilities and no sword moves")

	# --- 写坏了: time 是它的头一项, 写坏了整块不要; 别的百分之几写坏了换成默认值
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": 5})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.bloodthirst 不是一个对象 {time, damage, attack_speed, move_speed, lifesteal, weaken}: '5'") and JobDB.special("swordsman").bloodthirst == null,
		"WILL VALIDATION: a bloodthirst block that is not an object is reported and counts as none")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": 0, "extra": 1}})
	_check(JobDB.errors.size() == 2 and _reports(JobDB.errors, "的 special.bloodthirst.time 要是一个 > 0 的数(渴战几秒): '0'") and _reports(JobDB.errors, "的 special.bloodthirst 里有不认识的字段 'extra'")
		and JobDB.special("swordsman").bloodthirst == null, "WILL VALIDATION: a bloodthirst time of zero and an unknown key are each reported; without a time there is no bloodthirst")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": true}})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.bloodthirst.time 要是一个 > 0 的数(渴战几秒): 'true'") and JobDB.special("swordsman").bloodthirst == null,
		"WILL VALIDATION: true is not a number for the bloodthirst time either")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": -3}})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.bloodthirst.time 要是一个 > 0 的数(渴战几秒): '-3'") and JobDB.special("swordsman").bloodthirst == null,
		"WILL VALIDATION: a negative bloodthirst time is reported")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"damage": 150, "lifesteal": 10}})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.bloodthirst.time 要是一个 > 0 的数(渴战几秒): '0.0'") and JobDB.special("swordsman").bloodthirst == null,
		"WILL VALIDATION: a bloodthirst block without a time is reported - how long is the one thing it cannot do without")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": INF}})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.bloodthirst.time 要是一个 > 0 的数(渴战几秒)") and JobDB.special("swordsman").bloodthirst == null,
		"WILL VALIDATION: a bloodthirst time that is not a finite number is reported")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": 2}})
	b = JobDB.special("swordsman").bloodthirst
	_check(JobDB.errors.is_empty() and b != null and b.time == 2.0 and b.damage == 100.0 and b.attack_speed == 100.0 and b.move_speed == 100.0 and b.lifesteal == 0.0 and b.weaken == null,
		"WILL VALIDATION: a time alone is enough - damage and both speeds unchanged (100), no lifesteal, and no weakness afterwards")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": 2, "damage": -5, "attack_speed": true, "move_speed": "fast", "lifesteal": -1}})
	b = JobDB.special("swordsman").bloodthirst
	var bad := _missing(JobDB.errors, ["的 special.bloodthirst.damage 要是一个 >= 0 的数(渴战中人物的伤害是百分之几): '-5'",
		"的 special.bloodthirst.attack_speed 要是一个 >= 0 的数(渴战中人物的攻击速度是百分之几): 'true'",
		"的 special.bloodthirst.move_speed 要是一个 >= 0 的数(渴战中人物的移动速度是百分之几): 'fast'",
		"的 special.bloodthirst.lifesteal 要是一个 >= 0 的数(渴战中打中一下回实际伤害的百分之几(吸血)): '-1'"])
	_check(JobDB.errors.size() == 4 and bad == "" and b != null and b.time == 2.0 and b.damage == 100.0 and b.attack_speed == 100.0 and b.move_speed == 100.0 and b.lifesteal == 0.0,
		"WILL VALIDATION: a negative damage, a boolean attack speed, a word for the move speed and a negative lifesteal are each reported and fall back to 100 / 100 / 100 / 0 - the good time is kept  %s" % bad)
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": 2, "damage": 0, "attack_speed": 0.5, "move_speed": 200, "lifesteal": 0}})
	b = JobDB.special("swordsman").bloodthirst
	_check(JobDB.errors.is_empty() and b != null and b.damage == 0.0 and b.attack_speed == 0.5 and b.move_speed == 200.0 and b.lifesteal == 0.0,
		"WILL VALIDATION: zero and fractions are numbers too - no damage at all, half speed, double speed and no lifesteal are all legal")

	# --- 虚弱: 可不写; 写了 time 是它的头一项(写坏了这一块不要, 渴战留着), damage / speed 写坏了换成 100
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": 2, "weaken": 3}})
	b = JobDB.special("swordsman").bloodthirst
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.bloodthirst.weaken 不是一个对象 {time, damage, speed}: '3'") and b != null and b.time == 2.0 and b.weaken == null,
		"WILL VALIDATION: a weakening block that is not an object is reported and counts as no weakness - the bloodthirst is kept")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": 2, "weaken": {}}})
	b = JobDB.special("swordsman").bloodthirst
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.bloodthirst.weaken.time 要是一个 > 0 的数(虚弱几秒): '0.0'") and b != null and b.weaken == null,
		"WILL VALIDATION: a weakening block without a time is reported and counts as none")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": 2, "weaken": {"time": "soon"}}})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.bloodthirst.weaken.time 要是一个 > 0 的数(虚弱几秒): 'soon'") and JobDB.special("swordsman").bloodthirst.weaken == null,
		"WILL VALIDATION: a weakening time that is not a number is reported")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": 2, "weaken": {"time": 2.5, "damage": -1, "speed": 0, "extra": 1}}})
	b = JobDB.special("swordsman").bloodthirst
	_check(JobDB.errors.size() == 2 and _reports(JobDB.errors, "的 special.bloodthirst.weaken.damage 要是一个 >= 0 的数(虚弱中人物的伤害是百分之几): '-1'")
		and _reports(JobDB.errors, "的 special.bloodthirst.weaken 里有不认识的字段 'extra'") and b != null and b.weaken != null and b.weaken.time == 2.5 and b.weaken.damage == 100.0 and b.weaken.speed == 0.0,
		"WILL VALIDATION: a negative weakening damage falls back to 100 and an unknown key is reported; a weakening speed of zero is a legal number (paralysed) - the good time is kept")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": 2, "weaken": {"time": 1.5, "speed": 50}}})
	b = JobDB.special("swordsman").bloodthirst
	_check(JobDB.errors.is_empty() and b.weaken != null and b.weaken.time == 1.5 and b.weaken.damage == 100.0 and b.weaken.speed == 50.0,
		"WILL VALIDATION: a weakening block that does not say a damage leaves the damage as it was (100)")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": 2, "weaken": {"time": 1.5, "damage": 40}}})
	b = JobDB.special("swordsman").bloodthirst
	_check(JobDB.errors.is_empty() and b.weaken != null and b.weaken.damage == 40.0 and b.weaken.speed == 100.0,
		"WILL VALIDATION: ...and one that does not say a speed leaves both speeds as they were (100)")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": 2, "weaken": {"time": 1.5, "damage": 40, "speed": "slow"}}})
	b = JobDB.special("swordsman").bloodthirst
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special.bloodthirst.weaken.speed 要是一个 >= 0 的数(虚弱中人物的攻击速度和移动速度是百分之几): 'slow'") \
		and b.weaken != null and b.weaken.damage == 40.0 and b.weaken.speed == 100.0,
		"WILL VALIDATION: a weakening speed that is not a number is reported and falls back to 100 - the good damage is kept")

	# --- 和过热不能都写: 过热是先有的规矩, 留着它; 和档位可以同写
	_use_class_special({"name": "Heat", "max": 100, "gain": {"basic": 1}, "overheat": {"time": 2}, "bloodthirst": {"time": 3}})
	var both := JobDB.special("swordsman")
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special 里 overheat 和 bloodthirst 不能都写(条涨满了只进一种状态): bloodthirst 先当没写")
		and both.overheat != null and both.overheat.time == 2.0 and both.bloodthirst == null, "WILL VALIDATION: overheating and bloodthirst cannot both be written - reported, the overheating stays and the bloodthirst is dropped")
	_use_class_special({"name": "Heat", "max": 100, "gain": {"basic": 1}, "bands": [{"up_to": 50, "damage": 80}, {"up_to": 100, "damage": 120}], "bloodthirst": {"time": 3, "damage": 150}})
	both = JobDB.special("swordsman")
	_check(JobDB.errors.is_empty() and both.bands.size() == 2 and both.bloodthirst != null and both.bloodthirst.damage == 150.0, "WILL VALIDATION: bands and bloodthirst go together - each keeps its own numbers")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 1}, "bloodthirst": {"time": 1}, "bloodthirsts": 1})
	_check(JobDB.errors.size() == 1 and _reports(JobDB.errors, "的 special 里有不认识的字段 'bloodthirsts'(可以用的是 [name, max, color, gain, decay, bands, overheat, bloodthirst])"),
		"WILL VALIDATION: a misspelt block next to it is reported, listing what is allowed")

	# --- gain.basic: 普攻打中才涨的那一项; 写坏了和别的项一样报出来
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": 7}, "bloodthirst": {"time": 1.5}})
	var only := JobDB.special("swordsman")
	_check(JobDB.errors.is_empty() and only.gain["basic"] == 7.0 and float(only.gain["hit"]) == 0.0 and JobDB.special("blade_god").bloodthirst.time == 1.5,
		"WILL VALIDATION: a gauge can rise on basic attacks alone; the whole block is inherited down the class line, bloodthirst included")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basic": -1}})
	_check(JobDB.errors.size() == 2 and _reports(JobDB.errors, "的 special.gain.basic 要是一个 >= 0 的数: '-1'") and _reports(JobDB.errors, "的 special.gain 里至少要有一项 > 0")
		and float(JobDB.special("swordsman").gain["basic"]) == 0.0, "WILL VALIDATION: a negative basic gain is reported and counts as 0 - which leaves the gauge with nothing to rise on, said in a second message")
	_use_class_special({"name": "Will", "max": 100, "gain": {"basick": 1}})
	_check(JobDB.errors.size() == 2 and _reports(JobDB.errors, "的 special.gain 里有不认识的字段 'basick'") and _reports(JobDB.errors, "的 special.gain 里至少要有一项 > 0"),
		"WILL VALIDATION: a misspelt gain is reported - and a gauge that can rise on nothing is told so")
	JobDB._reset()
	JobDB.ensure_loaded()
	_check(JobDB.errors.is_empty() and _class_ids(JobDB.classes()).size() == 10 and JobDB.special("warrioress").bloodthirst.time == 8.0, "WILL VALIDATION: the real table loads again afterwards")

## 战意怎么涨(只有普攻打中才涨、打空不涨、不打了慢慢掉)、什么时候进渴战、渴战期间的伤害 / 攻速 / 移速 / 吸血、渴战完了进虚弱、虚弱完了回正常;
## 期间战意不涨、技能照常放得出来也照常能花战意; 和档位相乘; 重生 / 换职业 / 读档 / 死了的时候; 没写渴战的条照旧
func _test_will_rules() -> void:
	_probe_moves(["flying_blade", "rising_slash", "triple_slash", "charge_strike", "aura_burst"])
	var spot := Vector2(455.0, 416.0)
	var main := await _spawn_warrioress()
	var player := _player(main)
	var slime := _spawn_monster(main, "slime", spot)
	slime.hp = 5000
	var started: Array = []
	var weakened: Array = []
	var ended: Array = []
	var drunk: Array = []
	_hear_will(player, started, weakened, ended, drunk)
	_check(Game.new_class == "" and player.class_id == "warrioress" and player.special_gauge().name == "Battle Will" and player.max_special == 100.0
		and not player.is_bloodthirsty() and not player.is_weakened() and player.bloodthirst_left() == 0.0 and player.weakened_left() == 0.0 and player.weakened_total() == 0.0
		and player.lifesteal() == 0.0 and is_equal_approx(player.speed_bonus("attack_speed"), 0.0) and is_equal_approx(player.speed_bonus("move_speed"), 0.0) and is_equal_approx(player.speed_bonus("cast_speed"), 0.0) and started.is_empty(),
		"WILL: a character created as a warrioress starts with Battle Will empty - no bloodthirst, no weakness, no lifesteal, ordinary speeds")
	var base_as := player.attack_speed
	var base_ms := player.move_speed
	var base_cs := player.cast_speed

	# --- 只有普通攻击打中才涨: 连击的一段 +10; 技能打中的不涨; 空中攻击 / 跑攻也算普攻; 打空了不涨
	var cut: int = player.basic_combo[0].damage
	var hit0 := await _slash(main, slime, spot)
	_check(hit0 == _scaled(player, cut, 1.0) and is_equal_approx(player.special, 10.0) and player.damage_scale(player.basic_combo[0]) == 1.0 and drunk.is_empty(),
		"WILL GAIN: a basic attack that lands raises Battle Will by 10 - and hits for the ordinary damage")
	_learn_will_skills(player)
	var blade := await _skill_hit(main, 0, slime, spot)
	_check(blade == _scaled(player, 45, 1.0) and is_equal_approx(player.special, 10.0), "WILL GAIN: a skill that lands does not raise Battle Will - only basic attacks do")
	player._on_hit_landed(player, slime, Hitbox.new(player, player.air_slash), 5)
	player._on_hit_landed(player, slime, Hitbox.new(player, player.dash_attack), 5)
	player._on_hit_landed(player, slime, Hitbox.new(player, SkillDB.attack(SkillDB.skill("flying_blade"), 1)), 5)
	player._on_hit_landed(slime, slime, Hitbox.new(player, player.basic_combo[0]), 5)
	_check(is_equal_approx(player.special, 30.0) and drunk.is_empty(), "WILL GAIN: the air attack and the dash attack count as basic attacks too (+10 each); a skill's hit and somebody else's hit add nothing")
	slime.evasion = 1000.0
	var missed := await _slash(main, slime, spot)
	slime.evasion = 0.0
	_check(missed == -1 and is_equal_approx(player.special, 30.0), "WILL GAIN: a basic attack that misses adds nothing")

	# --- 停止攻击一段时间后战意逐渐减少: 5 秒没涨之后每秒掉 8; 再打中一下, 计时从那一下重新开始
	_set_gauge(player, 80.0)
	await _step(270)
	var held: float = player.special
	await _step(90)
	_check(is_equal_approx(held, 80.0) and absf(player.special - 72.0) < 1.0, "WILL DECAY: nothing happens for 5 s after the last gain, then the will drains 8 a second (80 -> about 72 a second later)  [%.2f -> %.2f]" % [held, player.special])
	var draining: float = player.special
	var again := await _slash(main, slime, spot)
	var after_hit: float = player.special
	await _step(120)
	_check(again > 0 and after_hit > draining + 5.0 and after_hit <= draining + 10.0 + 0.01 and absf(player.special - after_hit) < 0.01,
		"WILL DECAY: a basic attack that lands adds its 10 on top of what is left (it kept draining until the hit) and starts the 5 s all over again - 2 s on nothing and not a point is gone  [%.2f -> %.2f -> %.2f]" % [draining, after_hit, player.special])

	# --- 真表: 战意到了 100 当场进渴战(8 秒, 150% / 130% / 130% / 吸血 10%), 完了虚弱 5 秒(50% / 50%), 完了回正常
	_set_gauge(player, 90.0)
	player.hp = 50
	var full := await _slash(main, slime, spot)
	_check(full == _scaled(player, cut, 1.0) and player.is_bloodthirsty() and not player.is_weakened() and started == [8.0] and weakened.is_empty() and player.special == 100.0
		and player.bloodthirst_left() > 6.5 and player.bloodthirst_left() <= 8.0 and drunk.is_empty() and player.hp - 50 <= 1,
		"BLOODTHIRST: the basic attack that fills the gauge starts the bloodthirst on the spot - that hit itself is still paid at the old damage and drinks nothing; announced once, 8 s")
	_check(is_equal_approx(player.attack_speed / base_as, 1.3) and is_equal_approx(player.move_speed / base_ms, 1.3) and player.cast_speed == base_cs
		and is_equal_approx(player.speed_bonus("attack_speed"), 30.0 * _gear_factor(player, "attack_speed")) and is_equal_approx(player.speed_bonus("move_speed"), 30.0 * _gear_factor(player, "move_speed")) and is_equal_approx(player.speed_bonus("cast_speed"), 0.0)
		and is_equal_approx(player.basic_combo[0].duration, player._basic_base[0].duration / player.attack_speed) and is_equal_approx(player.air_slash.duration, player._air_base.duration / player.attack_speed)
		and is_equal_approx(player.dash_attack.duration, player._dash_base.duration / player.attack_speed) and player.lifesteal() == 10.0,
		"BLOODTHIRST: while bloodthirsty the character attacks and moves 30% faster - the basic attacks' timings are scaled to match - and casts at the usual speed; 10% lifesteal")
	player.hp_regen = 0.0
	var hp_before := player.hp
	var hot := await _slash(main, slime, spot)
	_check(hot == _scaled(player, cut, 1.5) and drunk == [mini(roundi(float(hot) * 0.1), player.max_hp - hp_before)] and player.hp == hp_before + int(drunk[0])
		and player.special == 100.0 and player.is_bloodthirsty(), "BLOODTHIRST: the next basic attack hits for 150% and drinks 10% of the damage dealt back; the gauge does not move while bloodthirsty")
	_check(player.damage_scale(player.air_slash) == 1.5 and player.damage_scale(player.dash_attack) == 1.5 and player.damage_scale(SkillDB.attack(SkillDB.skill("flying_blade"), 1)) == 1.5,
		"BLOODTHIRST: the air attack, the dash attack and skills are all at 150% - it is not a basic-attacks-only bonus like overheating")
	var left0 := player.bloodthirst_left()
	await _step(60)
	_check(player.is_bloodthirsty() and absf(player.bloodthirst_left() - (left0 - 1.0)) < 0.02 and player.special == 100.0 and weakened.is_empty(),
		"BLOODTHIRST: the time counts down by physics frames - a second later a second is gone, still bloodthirsty, the gauge still full")
	await _until(func() -> bool: return not player.is_bloodthirsty(), 600)
	_check(player.is_weakened() and weakened == [5.0] and started == [8.0] and ended.is_empty() and player.special == 0.0 and player.weakened_total() == 5.0
		and player.weakened_left() > 4.9 and player.weakened_left() <= 5.0 and is_equal_approx(player.attack_speed / base_as, 0.5) and is_equal_approx(player.move_speed / base_ms, 0.5)
		and player.cast_speed == base_cs and is_equal_approx(player.speed_bonus("attack_speed"), -50.0 * _gear_factor(player, "attack_speed")) and is_equal_approx(player.speed_bonus("move_speed"), -50.0 * _gear_factor(player, "move_speed")) and player.lifesteal() == 0.0,
		"WEAKENED: when the bloodthirst is over the gauge is spent (0) and the weakness begins - announced once, 5 s at half damage and half speed, no lifesteal, casting speed untouched")
	player.hp_regen = 0.0   # 进 / 出状态的那一下会重算能力, 自然回复也跟着重算: 量血之前再关一次
	hp_before = player.hp
	var weak := await _slash(main, slime, spot)
	_check(weak == _scaled(player, cut, 0.5) and drunk.size() == 1 and player.hp == hp_before and player.special == 0.0 and player.is_weakened()
		and player.damage_scale(SkillDB.attack(SkillDB.skill("flying_blade"), 1)) == 0.5, "WEAKENED: while weakened a basic attack deals half, drinks nothing, and raises nothing")
	await _until(func() -> bool: return not player.is_weakened(), 400)
	_check(ended == [1] and not player.is_bloodthirsty() and player.weakened_left() == 0.0 and player.weakened_total() == 0.0 and player.attack_speed == base_as and player.move_speed == base_ms
		and player.special == 0.0 and weakened == [5.0], "WEAKENED: when the time is up everything is back to normal - announced once, speeds restored, the gauge empty")
	var free := await _slash(main, slime, spot)
	_check(free == _scaled(player, cut, 1.0) and is_equal_approx(player.special, 10.0) and is_equal_approx(player.speed_bonus("attack_speed"), 0.0) and is_equal_approx(player.speed_bonus("move_speed"), 0.0),
		"WEAKENED: ...and basic attacks build Battle Will again from zero, at the ordinary speed")
	await _drop(main)

	# --- 换一份配置考其余的规则: 普攻一下 +40、技能打中 +5、不衰减; 渴战 8 秒(伤害 180%、攻速 150%、移速 80%、吸血 25%), 虚弱 4 秒(伤害 0、速度 200%)
	_use_class_special({"name": "Will", "max": 100, "color": "#ffffff", "gain": {"basic": 40, "hit": 5},
		"bloodthirst": {"time": 8, "damage": 180, "attack_speed": 150, "move_speed": 80, "lifesteal": 25, "weaken": {"time": 4, "damage": 0, "speed": 200}}})
	_check(JobDB.errors.is_empty(), "WILL: setup - the test gauges below are valid configs")
	main = await _spawn_main()
	player = _player(main)
	slime = _spawn_monster(main, "slime", spot)
	slime.hp = 5000
	_learn_will_skills(player)
	started = []
	weakened = []
	ended = []
	drunk = []
	_hear_will(player, started, weakened, ended, drunk)
	base_as = player.attack_speed
	base_ms = player.move_speed
	cut = player.basic_combo[0].damage
	var first := await _slash(main, slime, spot)
	var second := await _slash(main, slime, spot)
	_check(first == _scaled(player, cut, 1.0) and second == _scaled(player, cut, 1.0) and is_equal_approx(player.special, 90.0) and not player.is_bloodthirsty(),
		"WILL: with basic 40 and hit 5 a basic attack raises the gauge by 45 - after two the gauge is at 90 and nothing has happened yet")
	var third := await _slash(main, slime, spot)
	_check(third == _scaled(player, cut, 1.0) and player.is_bloodthirsty() and started == [8.0] and player.special == 100.0,
		"BLOODTHIRST: the third basic attack fills the gauge (90 -> 100) and starts the bloodthirst during that hit's own resolution")
	_check(player.damage_scale(player.basic_combo[0]) == 1.8 and player.damage_scale(SkillDB.attack(SkillDB.skill("flying_blade"), 1)) == 1.8 and is_equal_approx(player.attack_speed / base_as, 1.5)
		and is_equal_approx(player.move_speed / base_ms, 0.8) and player.lifesteal() == 25.0 and is_equal_approx(player.speed_bonus("move_speed"), -20.0 * _gear_factor(player, "move_speed")),
		"BLOODTHIRST: the bloodthirst uses the configured numbers - 180% on every hit, 150% attack speed, 80% move speed (slower than usual is allowed), 25% lifesteal")
	player.hp = 50
	player.hp_regen = 0.0
	var held_hit := await _slash(main, slime, spot)
	_check(held_hit == _scaled(player, cut, 1.8) and player.special == 100.0 and drunk == [roundi(float(held_hit) * 0.25)] and player.hp == 50 + int(drunk[0]),
		"BLOODTHIRST: hits landed while bloodthirsty deal 180%, drink a quarter of it, and leave the gauge exactly full")
	var skill_hot := await _skill_hit(main, 0, slime, spot)
	_check(skill_hot == _scaled(player, 45, 1.8) and drunk.size() == 2 and int(drunk[1]) == roundi(float(skill_hot) * 0.25) and player.special == 100.0 and player.is_bloodthirsty(),
		"BLOODTHIRST: skills still go off while bloodthirsty (it is not overheating) - they hit for 180% and drink too, and raise nothing")
	var spent := await _skill_hit(main, 1, slime, spot)
	_check(spent == _scaled(player, 110, 1.8) and is_equal_approx(player.special, 50.0) and player.is_bloodthirsty() and player.weakened_left() == 0.0 and player.weakened_total() == 0.0,
		"BLOODTHIRST: a skill that spends the gauge can still be cast while bloodthirsty - Aura Burst takes its 50 and the bloodthirst goes on (it runs on time, not on the gauge)")
	var after_spend := await _slash(main, slime, spot)
	_check(after_spend == _scaled(player, cut, 1.8) and is_equal_approx(player.special, 50.0) and started.size() == 1 and drunk.size() == 4
		and int(drunk[3]) == roundi(float(after_spend) * 0.25),
		"BLOODTHIRST: with the gauge down to 50 it stays there - nothing raises it until the bloodthirst is over, and nothing starts a second one")
	await _until(func() -> bool: return not player.is_bloodthirsty(), 600)
	_check(player.is_weakened() and weakened == [4.0] and player.special == 0.0 and player.damage_scale(player.basic_combo[0]) == 0.0
		and is_equal_approx(player.speed_bonus("attack_speed"), 100.0 * _gear_factor(player, "attack_speed")) and is_equal_approx(player.move_speed / base_ms, 2.0) and player.lifesteal() == 0.0 and ended.is_empty(),
		"WEAKENED: the weakness uses its own numbers too - here nothing but speed: 0% damage, 200% attack and move speed; the 50 left on the gauge are gone")
	player.hp_regen = 0.0
	hp_before = player.hp
	var nothing := await _slash(main, slime, spot)
	_check(nothing == 0 and drunk.size() == 4 and player.special == 0.0 and player.hp == hp_before,
		"WEAKENED: a basic attack lands for nothing, drinks nothing, and still raises nothing - the weakness cannot be cut short by building the gauge")
	var skill_weak := await _skill_hit(main, 0, slime, spot)
	_check(skill_weak == 0 and player.is_weakened() and drunk.size() == 4 and player.special == 0.0, "WEAKENED: skills go off while weakened as well - for no damage here, and the gauge stays empty")
	await _until(func() -> bool: return not player.is_weakened(), 400)
	_check(ended == [1] and player.attack_speed == base_as and player.move_speed == base_ms and player.damage_scale(player.basic_combo[0]) == 1.0 and player.special == 0.0 and started == [8.0] and weakened == [4.0],
		"WEAKENED: over - speeds and damage back, each of the three moments announced exactly once")
	await _drop(main)

	# --- 不写虚弱的: 渴战完了直接回正常, 不报进虚弱。直接把条写满也算到上限
	_use_class_special({"name": "Will", "max": 100, "color": "#ffffff", "gain": {"basic": 100}, "bloodthirst": {"time": 0.5}})
	main = await _spawn_main()
	player = _player(main)
	started = []
	weakened = []
	ended = []
	drunk = []
	_hear_will(player, started, weakened, ended, drunk)
	player.special = 100.0
	_check(player.is_bloodthirsty() and started == [0.5], "BLOODTHIRST: writing the gauge to its cap by hand starts the bloodthirst at once too - however the cap is reached")
	await _step(28)
	_check(player.is_bloodthirsty() and player.bloodthirst_left() > 0.0 and player.bloodthirst_left() <= 0.04,
		"BLOODTHIRST: half a second is 30 physics frames - 28 frames in it is still going, with a few hundredths left  [%.3f s]" % player.bloodthirst_left())
	await _step(6)
	_check(not player.is_bloodthirsty() and not player.is_weakened() and player.special == 0.0 and weakened.is_empty() and ended.is_empty() and is_equal_approx(player.speed_bonus("attack_speed"), 0.0),
		"BLOODTHIRST: without a weakening block the bloodthirst simply ends - back to normal, the gauge empty, no weakness announced")
	await _drop(main)

	# --- 每秒自己涨的条涨满了也进; 渴战里条停在满的: 不涨、不衰减
	_use_class_special({"name": "Will", "max": 100, "color": "#ffffff", "gain": {"per_second": 60}, "decay": {"after": 0.0, "per_second": 30}, "bloodthirst": {"time": 3}})
	main = await _spawn_main()
	player = _player(main)
	started = []
	weakened = []
	ended = []
	drunk = []
	_hear_will(player, started, weakened, ended, drunk)
	var filled := await _until(func() -> bool: return player.is_bloodthirsty(), 300)   # 每秒净涨 30(涨 60、掉 30): 三秒多就满
	await _step(60)
	_check(filled and started == [3.0] and player.special == 100.0 and weakened.is_empty(), "BLOODTHIRST: a gauge that fills by itself starts the bloodthirst too, and the gauge stands full - neither gaining nor draining moves it")
	await _drop(main)

	# --- 衰减早就到点了也一样: 渴战里战意停在满的、虚弱里停在空的, 时间走完才换段(衰减到了点不接着往下走)
	_use_class_special({"name": "Will", "max": 100, "color": "#ffffff", "gain": {"basic": 100}, "decay": {"after": 0.0, "per_second": 30}, "bloodthirst": {"time": 1, "weaken": {"time": 0.5}}})
	main = await _spawn_main()
	player = _player(main)
	started = []
	weakened = []
	ended = []
	drunk = []
	_hear_will(player, started, weakened, ended, drunk)
	player.special = 100.0
	await _step(36)
	var held_full := player.special
	await _until(func() -> bool: return player.is_weakened(), 90)
	await _step(18)
	_check(held_full == 100.0 and player.is_weakened() and player.special == 0.0 and started == [1.0] and weakened == [0.5] and ended.is_empty(),
		"BLOODTHIRST: with the decay due all along (no delay at all) the gauge still stands where the phase put it - full all through the bloodthirst, empty all through the weakness  [%.1f / %.1f]" % [held_full, player.special])
	await _until(func() -> bool: return not player.is_weakened(), 90)
	_check(ended == [1] and player.special == 0.0, "BLOODTHIRST: ...and only the clock ends the weakness")
	await _drop(main)

	# --- 和档位同写: 各管各的、相乘。倍率按打中那一刻算: 同一个判定框, 渴战前 / 渴战中 / 虚弱里算出来的伤害各不相同
	_use_class_special({"name": "Will", "max": 100, "color": "#ffffff", "gain": {"hit": 1}, "bands": [{"up_to": 50, "damage": 80}, {"up_to": 100, "damage": 120}],
		"bloodthirst": {"time": 1, "damage": 150, "weaken": {"time": 1, "damage": 50}}})
	main = await _spawn_main()
	player = _player(main)
	var rising := SkillDB.attack(SkillDB.skill("flying_blade"), 1)
	var box := Hitbox.new(player, rising)
	player.gain_special(75.0)
	var in_band := box.damage()
	player.gain_special(25.0)
	var in_thirst := box.damage()
	await _until(func() -> bool: return player.is_weakened(), 200)
	var in_weak := box.damage()
	_check(in_band == _scaled(player, 45, 1.2) and in_thirst == _scaled(player, 45, 1.8) and in_weak == _scaled(player, 45, 0.4),
		"WILL + BANDS: bands and bloodthirst multiply - 120%% in the top band, 120 x 150%% while bloodthirsty, 80 x 50%% while weakened; one and the same hitbox reads its damage at the moment it lands  [%d %d %d]" % [in_band, in_thirst, in_weak])
	await _drop(main)

	# --- 重生 / 读档 / 换职业: 渴战、虚弱都跟着条一起退了, 不报, 速度回去
	_use_class_special({"name": "Will", "max": 100, "color": "#ffffff", "gain": {"hit": 1}, "bloodthirst": {"time": 30, "attack_speed": 140, "move_speed": 120, "weaken": {"time": 30, "speed": 50}}})
	main = await _spawn_main()
	player = _player(main)
	started = []
	weakened = []
	ended = []
	drunk = []
	_hear_will(player, started, weakened, ended, drunk)
	base_as = player.attack_speed
	base_ms = player.move_speed
	player.gain_special(1000.0)
	_check(player.is_bloodthirsty() and is_equal_approx(player.attack_speed / base_as, 1.4) and is_equal_approx(player.move_speed / base_ms, 1.2), "WILL: setup - bloodthirsty, 140% attack speed and 120% move speed")
	player.reset(player.global_position)
	_check(not player.is_bloodthirsty() and not player.is_weakened() and player.special == 0.0 and player.attack_speed == base_as and player.move_speed == base_ms and ended.is_empty() and weakened.is_empty(),
		"WILL: respawning ends the bloodthirst with the gauge - speeds back, nothing announced")
	player.gain_special(1000.0)
	player.apply_save(player.to_save())
	_check(not player.is_bloodthirsty() and not player.is_weakened() and player.special == 0.0 and player.attack_speed == base_as and player.move_speed == base_ms and ended.is_empty() and weakened.is_empty(),
		"WILL: loading a save ends the bloodthirst the same way")
	player.gain_special(1000.0)
	var switched := player.set_base_class("archer")
	_check(switched and not player.is_bloodthirsty() and not player.is_weakened() and player.special == 0.0 and is_equal_approx(player.speed_bonus("attack_speed"), 0.0) and is_equal_approx(player.speed_bonus("move_speed"), 0.0)
		and ended.is_empty() and weakened.is_empty(), "WILL: choosing another base class ends it too - and none of the three reports anything")
	await _drop(main)
	_use_class_special({"name": "Will", "max": 100, "color": "#ffffff", "gain": {"hit": 1}, "bloodthirst": {"time": 1, "move_speed": 120, "weaken": {"time": 30, "speed": 50}}})
	main = await _spawn_main()
	player = _player(main)
	ended = []
	player.weakness_ended.connect(func() -> void: ended.append(1))
	base_as = player.attack_speed
	base_ms = player.move_speed
	player.gain_special(1000.0)
	await _until(func() -> bool: return player.is_weakened(), 120)
	_check(player.is_weakened() and player.weakened_left() > 29.0 and is_equal_approx(player.attack_speed / base_as, 0.5) and is_equal_approx(player.move_speed / base_ms, 0.5), "WEAKENED: setup - weakened for 30 s, half speed")
	player.reset(player.global_position)
	_check(not player.is_weakened() and player.weakened_left() == 0.0 and player.move_speed == base_ms and player.special == 0.0 and ended.is_empty(), "WEAKENED: respawning ends the weakness as well - nothing announced")
	player.gain_special(1000.0)
	await _until(func() -> bool: return player.is_weakened(), 120)
	player.apply_save(player.to_save())
	_check(not player.is_weakened() and player.move_speed == base_ms and ended.is_empty(), "WEAKENED: so does loading a save")
	await _drop(main)

	# --- 死了的时候时间不走(和条一样), 复活了也没了
	_use_class_special({"name": "Will", "max": 100, "color": "#ffffff", "gain": {"hit": 1}, "bloodthirst": {"time": 4}})
	main = await _spawn_main()
	player = _player(main)
	player.gain_special(1000.0)
	var died_left := player.bloodthirst_left()
	player.die()
	await _step(30)
	var dead_left := player.bloodthirst_left()
	var back := await _until(func() -> bool: return not player.is_dead(), 200)
	_check(is_equal_approx(dead_left, died_left) and back and not player.is_bloodthirsty() and not player.is_weakened() and player.special == 0.0,
		"BLOODTHIRST: while dead the time stands still like the gauge itself, and the respawn clears it")
	await _drop(main)

	# --- 吸血的几条小规则: 不渴战不吸、伤害是 0 不吸、四舍五入、不超过上限、死了不吸; 持续伤害的一跳和召唤物打中的不算人物打中
	_use_class_special({"name": "Will", "max": 100, "color": "#ffffff", "gain": {"hit": 1}, "bloodthirst": {"time": 30, "lifesteal": 50}})
	main = await _spawn_main()
	player = _player(main)
	slime = _spawn_monster(main, "slime", spot)
	drunk = []
	player.lifestealed.connect(func(amount: int) -> void: drunk.append(amount))
	var hb := Hitbox.new(player, player.basic_combo[0])
	player._on_hit_landed(player, slime, hb, 20)
	_check(drunk.is_empty() and player.lifesteal() == 0.0, "LIFESTEAL: no bloodthirst, no drinking")
	player.gain_special(1000.0)
	player.hp = 50
	player.hp_regen = 0.0
	player._on_hit_landed(player, slime, hb, 20)
	player._on_hit_landed(player, slime, hb, 0)
	player._on_hit_landed(player, slime, hb, -3)
	_check(drunk == [10] and player.hp == 60, "LIFESTEAL: half the damage comes back (50% lifesteal); nothing for no damage")
	player._on_hit_landed(player, slime, hb, 7)
	_check(drunk == [10, 4] and player.hp == 64, "LIFESTEAL: ...rounded to the nearest point (3.5 -> 4)")
	player.hp = player.max_hp - 2
	player._on_hit_landed(player, slime, hb, 20)
	_check(player.hp == player.max_hp and drunk == [10, 4, 2], "LIFESTEAL: never past full - only what was missing is drunk, and that is what gets reported")
	player._on_hit_landed(player, slime, hb, 20)
	player._on_ailment_ticked(slime, "burn", player, 20)
	player._on_hit_landed(slime, slime, hb, 20)
	_check(drunk.size() == 3 and player.hp == player.max_hp and player.special == 100.0,
		"LIFESTEAL: at full HP nothing is drunk; a damage-over-time tick and somebody else's hit are not the character's own hits - they never drink")
	player.hp = 80
	player._on_hit_landed(slime, player, hb, 20)
	_check(drunk.size() == 3 and player.hp == 80, "LIFESTEAL: getting hit while bloodthirsty drinks nothing either - only her own landed hits do")
	player.state = Entity.State.DEAD
	player.hp = 50
	player._on_hit_landed(player, slime, hb, 20)
	player.state = Entity.State.IDLE
	_check(drunk.size() == 3 and player.hp == 50, "LIFESTEAL: a dead character does not drink its way back up - 50 HP missing or not")
	await _drop(main)

	# --- 没写渴战的条: 满了就是满了, 什么都不进(真表: 剑士的斗气; 怪物的伤害倍率一直是 1)
	JobDB._reset()
	JobDB.ensure_loaded()
	main = await _spawn_main()
	player = _player(main)
	slime = _spawn_monster(main, "slime", spot)
	started = []
	player.bloodthirst_started.connect(func(time: float) -> void: started.append(time))
	base_as = player.attack_speed
	player.gain_special(1000.0)
	await _step(30)
	_check(player.special_gauge().name == "Battle Aura" and player.special == 100.0 and not player.is_bloodthirsty() and not player.is_weakened() and started.is_empty()
		and is_equal_approx(player.speed_bonus("attack_speed"), 0.0) and player.attack_speed == base_as and player.damage_scale(player.basic_combo[0]) == 1.0 and player.lifesteal() == 0.0,
		"WILL: the swordsman's own gauge fills and nothing happens - no bloodthirst, speeds, damage and lifesteal as before")
	_check(slime.damage_scale(slime.attack) == 1.0, "WILL: a monster's damage scale is 1, bloodthirst or not")
	await _drop(main)

	# --- 两块都写了(读配置时报了错、渴战当没写): 涨满了过热, 不进渴战
	_use_class_special({"name": "Heat", "max": 100, "color": "#ffffff", "gain": {"basic": 50}, "overheat": {"time": 1}, "bloodthirst": {"time": 9}})
	_check(JobDB.errors.size() == 1, "WILL: setup - a gauge with both blocks, reported once")
	main = await _spawn_main()
	player = _player(main)
	started = []
	player.bloodthirst_started.connect(func(time: float) -> void: started.append(time))
	player.gain_special(1000.0)
	_check(player.is_overheated() and not player.is_bloodthirsty() and started.is_empty() and is_equal_approx(player.speed_bonus("attack_speed"), 0.0),
		"WILL: a gauge with both blocks keeps its overheating - the bloodthirst was dropped, as the config error said")
	await _drop(main)
	JobDB._reset()
	JobDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()

## 女战士的那条状态条(渴战 / 虚弱时的样子)、头顶的飘字(进渴战 / 进虚弱 / 回正常 / 吸血)、人物窗口里攻速 / 移速的加成、状态面板的姿势、
## 技能栏的格子不变暗、换语言; 选人界面上的第五张职业卡片
func _test_will_ui() -> void:
	_probe_moves(["rising_slash"])
	var spot := Vector2(455.0, 416.0)
	var main := await _spawn_warrioress()
	var player := _player(main)
	var hud: CanvasLayer = main.get_node("HUD")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var ui: CanvasLayer = main.get_node("CharacterUI")
	await _step(2)
	var bar = hud.special_bar()
	_check(bar != null and bar.caption == "Battle Will" and bar.translated and bar.color == Color("ff4f7e") and bar.count_text() == "0 / 100" and bar.caption_text() == "Battle Will"
		and bar.overheat_left == 0.0 and bar.thirst_left == 0.0 and bar.weak_left == 0.0 and bar.marks.is_empty(), "WILL UI: the warrioress's third bar is Battle Will in its colour, with no band marks")
	player.skills.add_sp(200)
	player.skills.learn("rising_slash", player.level)
	player.skills.set_slot(0, "rising_slash")
	_set_gauge(player, 60.0)
	await _step(2)
	_check(bar.count_text() == "60 / 100" and bar.ratio() == 0.6 and not skills_ui.bar_slot(0).dimmed, "WILL UI: at 60 the bar shows it (60 / 100) and the skill slot is lit")
	player.gain_special(1000.0)
	await _step(2)
	var shout: FloatingText = _floating_node(main, "Bloodthirst")
	_check(player.is_bloodthirsty() and bar.caption_text() == "Bloodthirst" and bar.count_text() == "8 s" and bar.thirst_left > 7.9 and bar.weak_left == 0.0 and bar.weak_total == 0.0
		and shout != null and shout.color == UiKit.BLOODTHIRST_COLOR and shout.font_size == 20 and not skills_ui.bar_slot(0).dimmed and _hud_label(main, "height").ends_with("(bloodthirsty)"),
		"WILL UI: bloodthirst - the bar reads Bloodthirst with the seconds left, Bloodthirst floats overhead in its colour, the skill slot stays lit (skills go off), the stance line says (bloodthirsty)")
	await _press("toggle_character")
	await _step(3)
	# 人物窗口里攻速 / 移速两行的加成 = 装备等给的合上渴战 / 虚弱给的(开着的初始装备带着移速 +3%: 1.03 x 1.3 合起来是 +34%)
	var gear_as := int(roundf(float(player.stat_bonuses.get("attack_speed", 0.0))))
	var gear_cs := int(roundf(float(player.stat_bonuses.get("cast_speed", 0.0))))
	_check(ui.is_open() and ui._rows["attack_speed"]["bonus"] == "+%d%%" % (gear_as + 30) and ui._rows["attack_speed"]["color"] == UiKit.GOOD
		and ui._rows["move_speed"]["bonus"] == "+34%" and ui._rows["move_speed"]["color"] == UiKit.GOOD and ui._rows["cast_speed"]["bonus"] == "+%d%%" % gear_cs,
		"WILL UI: the character window counts the bloodthirst into the speed rows - its 30% on top of what the gear gives (Move Speed: 3 from the boots x 1.3 = +34%), in green; Casting Speed is untouched")
	await _press("toggle_character")
	await _step(2)
	var slime := _spawn_monster(main, "slime", spot)
	slime.hp = 5000
	player.crit_rate = -1000.0
	player.hp = 50
	# 飘字只活 0.75 秒: 打中的那一下之后马上找(_slash 回来的时候早就没了)
	player.global_position = _at(main, spot + Vector2(-55.0, 0.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	slime.global_position = _at(main, spot)
	await _step(2)
	var slime_hp := slime.hp
	Input.action_press("attack")
	var landed := await _until(func() -> bool: return slime.hp < slime_hp, 30)
	Input.action_release("attack")
	await _step(3)
	var sip_text: FloatingText = null
	for f in main.get_node("FX").get_children():
		if f is FloatingText and (f as FloatingText).text.ends_with(" HP"):
			sip_text = f
	var dealt := slime_hp - slime.hp
	_check(landed and dealt == _scaled(player, player.basic_combo[0].damage, 1.5) and sip_text != null and sip_text.text == "+%d HP" % roundi(float(dealt) * 0.1)
		and sip_text.color == Color("7cf29a") and sip_text.font_size == 16 and bar.caption_text() == "Bloodthirst",
		"WILL UI: the hit lands for 150% and the HP drunk from it floats overhead at once - +N HP in the healing green, a size smaller than a potion's")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _until(func() -> bool: return not player.is_bloodthirsty(), 600)
	await _step(2)
	var low: FloatingText = _floating_node(main, "Weakened")
	_check(player.is_weakened() and bar.caption_text() == "Weakened" and bar.count_text() == "5 s" and bar.weak_left > 4.9 and bar.weak_total == 5.0 and bar.thirst_left == 0.0
		and low != null and low.color == UiKit.WEAKENED_COLOR and low.font_size == 18 and _hud_label(main, "height").ends_with("(weakened)") and not skills_ui.bar_slot(0).dimmed,
		"WILL UI: weakened - the bar reads Weakened with the seconds left, Weakened floats overhead in its colour, the stance line says (weakened), the skill slot stays lit")
	await _press("toggle_character")
	await _step(3)
	_check(ui.is_open() and ui._rows["attack_speed"]["bonus"] == "-50%" and ui._rows["attack_speed"]["color"] == UiKit.BAD and ui._rows["move_speed"]["bonus"] == "-49%"
		and ui._rows["move_speed"]["color"] == UiKit.BAD, "WILL UI: in the character window both speed rows read minus fifty in red while weakened (Move Speed: 3 from the boots x 0.5 = -48.5, shown as -49)")
	await _press("toggle_character")
	await _until(func() -> bool: return not player.is_weakened(), 400)
	await _step(2)
	var back: FloatingText = _floating_node(main, "Recovered")
	_check(bar.caption_text() == "Battle Will" and bar.count_text() == "0 / 100" and bar.weak_left == 0.0 and back != null and back.color == UiKit.MP_COLOR
		and not _hud_label(main, "height").ends_with("(weakened)"), "WILL UI: recovered - the bar is Battle Will again (0 / 100), Recovered floats in blue, the stance line is back to normal")
	await _press("toggle_character")
	await _step(3)
	_check(ui.is_open() and ui._rows["attack_speed"]["bonus"] == "+0%" and ui._rows["move_speed"]["bonus"] == "+3%" and ui._rows["attack_speed"]["color"] == UiKit.GOOD,
		"WILL UI: ...and the character window's speed rows with it (the boots' 3% again)")
	await _press("toggle_character")
	await _step(3)
	_check(not ui.is_open(), "WILL UI: the character window is closed again")

	# 中文
	I18n.set_locale("zh_CN")
	_set_gauge(player, 100.0)
	await _step(2)
	var zh: FloatingText = _floating_newest(main, "渴战")
	_check(bar.caption_text() == "渴战" and bar.count_text() == "8 秒" and _hud_label(main, "height").ends_with("(渴战中)") and zh != null and player.class_title() == "女战士",
		"WILL UI: in Chinese the bar, the seconds, the stance line, the floating word and the class name follow")
	await _until(func() -> bool: return not player.is_bloodthirsty(), 600)
	await _step(2)
	var zh_weak: FloatingText = _floating_node(main, "虚弱")
	_check(bar.caption_text() == "虚弱" and bar.count_text() == "5 秒" and _hud_label(main, "height").ends_with("(虚弱中)") and zh_weak != null and zh_weak.color == UiKit.WEAKENED_COLOR,
		"WILL UI: ...and the weakness too")
	await _until(func() -> bool: return not player.is_weakened(), 400)
	await _step(2)
	_check(bar.caption_text() == "战意" and bar.count_text() == "0 / 100" and _floating_node(main, "缓过来了") != null, "WILL UI: ...and back to normal")
	I18n.set_locale("en")
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()

	# --- 选人界面: 第五张职业卡片是女战士, 选它之后说明跟着换
	SaveDB.erase()
	var title := await _spawn_title()
	await _press("ui_accept")
	_check(title.create_open() and title.create_step() == 1, "WILL UI: an empty slot opens the creation panel")
	title.name_edit().text_submitted.emit("Ada")
	var fifth_card: TextureRect = title.class_portrait(4)
	await _press("move_right")
	await _press("move_right")
	await _press("move_right")
	await _press("move_right")
	_check(title.create_step() == 2 and title.class_card_count() == 5 and title.class_name_at(4) == "Warrioress" and title.chosen_class() == 4
		and title.class_desc_text() == I18n.t(JobDB.def("warrioress").desc) and fifth_card != null and fifth_card.texture != null,
		"WILL UI: the fifth class card is the Warrioress with its portrait; picking it shows its description (which spells out the bloodthirst rules)")
	# 五张卡片放不下一排(四张 236 宽的已经占满面板): 一起变窄, 一排还是那么宽, 离屏幕两边都还远
	var last: Control = title.class_card(4)
	var lead: Control = title.class_card(0)
	var row: Rect2 = last.get_global_rect() if last != null else Rect2()
	var head: Rect2 = lead.get_global_rect() if lead != null else Rect2()
	_check(TitleScreen._class_card_width(5) == 187.0 and TitleScreen._class_card_width(4) == 236.0 and TitleScreen._class_card_width(3) == 236.0 and TitleScreen._class_card_width(1) == 236.0
		and is_equal_approx(row.size.x, 187.0) and is_equal_approx(head.size.x, 187.0) and absf(row.end.x - head.position.x - TitleScreen.CLASS_ROW_WIDTH) <= float(TitleScreen.CLASS_CARD_GAP)
		and head.position.x > 100.0 and row.end.x < 1180.0 and title.class_card(5) == null,
		"WILL UI: with five base classes the class cards narrow to 187 px so the row keeps its 968 (less a pixel or two lost to the floor) and stays clear of both screen edges (four or fewer keep 236)  [%.0f..%.0f]" % [head.position.x, row.end.x])
	I18n.set_locale("zh_CN")
	await _step(2)
	_check(title.class_name_at(4) == "女战士" and title.class_desc_text() == I18n.t(JobDB.def("warrioress").desc) and title.chosen_class() == 4, "WILL UI: ...and in Chinese")
	I18n.set_locale("en")
	await _step(2)
	title.queue_free()
	await get_tree().process_frame

	# --- 变窄不看头像: 没配头像的职业一样变窄; 六个基础职业每个 154 宽, 一排还是那么宽
	_use_classes({"classes": [{"id": "a", "name": "Alpha"}, {"id": "b", "name": "Beta"}, {"id": "c", "name": "Gamma"}, {"id": "d", "name": "Delta"}, {"id": "e", "name": "Epsilon"}, {"id": "f", "name": "Zeta"}]})
	var six: TitleScreen = await _spawn_title()
	await _press("ui_accept")
	six.name_edit().text_submitted.emit("Ada")
	await _step(2)   # 卡片建好了要等容器排一帧
	var first6: Control = six.class_card(0)
	var last6: Control = six.class_card(5)
	var row6: Rect2 = first6.get_global_rect() if first6 != null else Rect2()
	var tail6: Rect2 = last6.get_global_rect() if last6 != null else Rect2()
	_check(six.create_step() == 2 and six.class_card_count() == 6 and six.class_portrait(0) == null and first6 != null and last6 != null
		and is_equal_approx(row6.size.x, 154.0) and is_equal_approx(tail6.size.x, 154.0) and absf(tail6.end.x - row6.position.x - TitleScreen.CLASS_ROW_WIDTH) <= 12.0 and six.class_card(6) == null,
		"WILL UI: six base classes narrow the cards further (154 px) - a class without a portrait narrows like any other and the row is still 968 give or take  [%.0f..%.0f]" % [row6.position.x, tail6.end.x])
	six.queue_free()
	await get_tree().process_frame
	JobDB._reset()
	JobDB.ensure_loaded()
