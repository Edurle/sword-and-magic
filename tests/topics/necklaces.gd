extends "res://tests/harness.gd"
## 三条通用项链。用实战按键验证施放、命中与脚下爆震，其余边界复用同一命中入口，避开随机命中。

func _equip_chain(p: Player, id: String) -> bool:
	var ref := _ref_of(p.inventory, id)
	return ref != null and p.inventory.equip_from(ref)

func _chain_move(p: Player, id: String) -> AttackDef:
	var skill := SkillDB.skill(id)
	var move := SkillDB.attack(skill, 1)
	p.necklace.begin(p, skill, move)
	return move

func _test_necklaces() -> void:
	var original := Game.dev_mode
	Game.dev_mode = false
	Game.new_class = "warrioress"
	var main := await _spawn_main()
	await _clear_field(main)
	var p := _player(main)
	var book := p.skills
	p.level = 6
	p.inventory.add_gold(2000)
	var items := ["constellation_chain", "riposte_chain", "tremor_chain"]
	var goods := ShopDB.shop("forge").goods
	for i in items.size():
		var def := ItemDB.item(items[i])
		var slot := goods.size() - items.size() + i
		var prior := p.inventory.gold
		_check(def.slot == "necklace" and def.level <= 3 and def.attune.is_empty() and DropDB.gear_pool(2).has(def)
			and goods[slot].id == def.id and p.inventory.buy("forge", slot) == Inventory.Trade.OK and prior - p.inventory.gold == 320,
			"CHAIN: universal loot, sold at the forge for 320 - " + def.id)
	var before := ItemDB.errors.size()
	for bad: Dictionary in [{"kind": "stars", "window": 0, "cut": 6}, {"kind": "riposte", "mana": 101, "window": 4, "cut": 3},
			{"kind": "tremor", "cooldown": 4, "damage": 21, "radius": [165], "fx": "@brace"}, {"kind": "stars", "cut": 6, "window": 5, "cuts": 0}]:
		var n := ItemDB.errors.size()
		_check(ItemDB._necklace(bad, "probe").is_empty() and ItemDB.errors.size() > n, "CHAIN: malformed bonus rejected - " + str(bad))
	ItemDB.errors.resize(before)
	var start := _at(main, Vector2(480, 444))
	var m := _spawn_monster(main, "slime", Vector2.ZERO)
	m.max_hp = 12000
	m.reset(start + Vector2(46, 0))
	var messages: Array[String] = []
	var hits: Array[Hitbox] = []
	p.necklace_triggered.connect(func(msg: String) -> void: messages.append(msg))
	p.battle.hit_landed.connect(func(a: Entity, _t: Entity, h: Hitbox, _d: int) -> void:
		if a == p:
			hits.append(h))

	# 完整打一招双段回旋。第二段命中、无效伤害、友方和追击都不多记一颗星。
	_check(_equip_chain(p, items[0]), "CHAIN: wear constellation")
	p.reset(start)
	p.facing = 1
	p.accuracy = 100
	book.add_sp(120)
	book.learn("axe_wheel", p.level)
	book.set_slot(0, "axe_wheel")
	# 商店购买的项链能随机带冷却缩减，连携只减剩余时间，不能把出手时的总冷却重置成裸装值。
	var expected_total := book.cooldown_time(SkillDB.skill("axe_wheel"))
	_check(p.try_cast(0), "CHAIN: cast two-part wheel")
	await _step(58)
	_check(hits.size() == 2 and messages.size() == 1 and p.necklace._stars.size() == 1, "CHAIN: wheel connects twice but only one star")
	var second := _chain_move(p, "moon_hook")
	p.necklace.landed(p, m, second, 0)
	m.team = Entity.Team.PLAYER
	p.necklace.landed(p, m, second, 10)
	m.team = Entity.Team.MONSTER
	second.branch = true
	p.necklace.landed(p, m, second, 10)
	second.branch = false
	var common := AttackDef.make({"skill": "common"})
	p.necklace.begin(p, SkillDef.new(), common)
	p.necklace.landed(p, m, common, 10)
	_check(messages.size() == 1, "CHAIN: no stars for shields, allies, added attacks or common skills")
	p.necklace.landed(p, m, second, 10)
	p.necklace.landed(p, m, _chain_move(p, "moon_hook"), 10)
	_check(p.necklace._stars.size() == 2, "CHAIN: recasting the same skill cannot fill a new star")
	p.inventory.changed.emit()
	var left := book.cooldown_left("axe_wheel")
	p.necklace.landed(p, m, _chain_move(p, "flame_slash"), 10)
	_check(left > 6 and is_equal_approx(book.cooldown_left("axe_wheel"), left - 6) and is_equal_approx(book.cooldown_total("axe_wheel"),expected_total)
		and p.necklace._stars.is_empty(), "CHAIN: three distinct skills cut the first cooldown, inventory refresh keeps the combo")
	p.necklace.landed(p, m, _chain_move(p, "axe_wheel"), 10)
	await _step(301)
	p.necklace.landed(p, m, _chain_move(p, "moon_hook"), 10)
	p.necklace.landed(p, m, _chain_move(p, "flame_slash"), 10)
	_check(p.necklace._stars.size() == 2, "CHAIN: first skill expired just beyond five seconds")

	# 换装使飞行中的旧技能和待收尾的普攻失效。同一招后续的段数不能再给奖励。
	_check(_equip_chain(p, items[1]), "CHAIN: wear riposte")
	var first := _chain_move(p, "axe_wheel")
	p.necklace.landed(p, m, first, 10)
	book.set_cooldown("axe_wheel", 9.0, 8.0)
	p.mp = p.max_mp * 0.5
	var normal := AttackDef.new()
	p.necklace.landed(p, m, AttackDef.make({"heavy": true}), 10)
	p.necklace.landed(p, m, normal, 0)
	_check(is_equal_approx(p.mp, p.max_mp * 0.5), "CHAIN: heavy or absorbed basic misses the riposte")
	p.necklace.landed(p, m, normal, 10)
	p.necklace.landed(p, m, first.segments[0], 10)
	p.necklace.landed(p, m, normal, 10)
	_check(is_equal_approx(p.mp, p.max_mp * 0.6) and book.cooldown_left("axe_wheel") == 5.0,
		"CHAIN: one riposte per cast across segments, restores ten percent and cuts three seconds")
	p.necklace.landed(p, m, _chain_move(p, "axe_wheel"), 10)
	await _step(241)
	var mana := p.mp
	p.necklace.landed(p, m, normal, 10)
	_check(p.mp == mana, "CHAIN: riposte expired just beyond four seconds")
	var pending := _chain_move(p, "moon_hook")
	p.necklace.landed(p, m, _chain_move(p, "axe_wheel"), 10)
	_equip_chain(p, items[0])
	_equip_chain(p, items[1])
	p.mp = 1.0
	p.necklace.landed(p, m, pending, 10)
	p.necklace.landed(p, m, normal, 10)
	_check(p.mp == 1.0, "CHAIN: swapping away and back loses both pending and previously cast attacks")
	p.mp = p.max_mp - 1.0
	p.necklace.landed(p, m, _chain_move(p, "axe_wheel"), 10)
	p.necklace.landed(p, m, normal, 10)
	_check(p.mp == p.max_mp and book.cooldown_left("axe_wheel") == 0.0, "CHAIN: mana and cooldown stay inside bounds")

	# 把快捷栏的技能接到真实普攻，核对回蓝飘字和技能栏上的冷却。
	p.reset(start)
	p.facing = 1
	p.accuracy = 100
	p.mp = p.max_mp * 0.5
	m.reset(start + Vector2(88, 0))
	book.reset_cooldowns()
	book.set_slot(0, "flame_slash")
	var refunds: Array[int] = []
	p.mp_refunded.connect(func(amount: int) -> void: refunds.append(amount))
	var cast := p.try_cast(0)
	await _step(36)
	mana = p.mp
	await _tap("attack")
	await _step(18)
	_check(cast and refunds == [roundi(p.max_mp * 0.1)] and p.mp >= mana + p.max_mp * 0.1 - 0.01
		and book.cooldown_left("flame_slash") < 1.2, "CHAIN: a real basic follows the starter, mana signal and bar timer agree")

	# 第二只够不到斧柄，但在第一只脚底的爆震里。第三只同列不同纵深，完全够不到。
	_check(_equip_chain(p, items[2]), "CHAIN: wear tremor")
	p.reset(start)
	p.facing = 1
	p.accuracy = 100
	m.reset(start + Vector2(124, 0))
	var back := _spawn_monster(main, "slime", Vector2(738, 444))
	var side := _spawn_monster(main, "slime", Vector2(604, 600))
	var hp := back.hp
	var safe := side.hp
	book.reset_cooldowns()
	book.set_slot(0, "flame_slash")
	hits.clear()
	messages.clear()
	_check(p.try_cast(0), "CHAIN: cast the starter")
	await _step(18)
	p.attack_elements.append(AttackDef.Element.FIRE)
	var pulse := hits.back() as Hitbox if not hits.is_empty() else null
	var field := pulse.carrier as Field if pulse != null else null
	_check(field != null and field.shows_visual() and field.global_position.is_equal_approx(start + Vector2(124, 0))
		and pulse.def.branch and pulse.def.damage == 21 and pulse.elements().is_empty(), "CHAIN: visible neutral pulse at the first foe, no weapon element")
	_check(hits.size() == 3 and hits[1] == pulse and back.hp < hp and side.hp == safe and messages.size() == 1,
		"CHAIN: one short shockwave hits two foes without recursion")
	p.attack_elements.clear()
	_equip_chain(p, items[1])
	_equip_chain(p, items[2])
	var blocked := _chain_move(p, "axe_wheel")
	p.necklace.landed(p, m, blocked, 10)
	_check(messages.size() == 1, "CHAIN: swapping cannot bypass the four second lockout")
	await _step(245)
	p.necklace.landed(p, m, blocked.segments[0], 10)
	_check(messages.size() == 1 and not is_instance_valid(field) and hits.size() == 3, "CHAIN: field ended, blocked cast stays spent")
	p.necklace.landed(p, m, _chain_move(p, "flame_slash"), 10)
	_check(messages.size() == 2, "CHAIN: fresh cast triggers a shockwave after the lockout")
	await _drop(main)
	Game.dev_mode = original
