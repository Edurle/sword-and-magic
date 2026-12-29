extends "res://tests/harness.gd"
## 用真实装备和完整孔序重算属性。直接调用底材结算，独立检验是否有实际收益，避免触发冷却掩盖空转。

func _support_scene() -> Node2D:
	var old := Game.new_class
	Game.new_class = "warrioress"
	var main := await _spawn()
	Game.new_class = old
	_player(main).level = 30
	_game(main).enter_training()
	return main

func _wear_support(p: Player, id: String, word: String) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	piece.quality = 100
	piece.sockets = RuneWords.order(word)
	p.inventory.equipped[piece.def.slot] = piece
	p.inventory.changed.emit()
	return piece

func _grant(p: Player, id: String, power: int, skill := "") -> bool:
	return BaseSupport.fire(p, BaseTraits.rule(ItemDB.item(id)), power, skill)

func _test_base_support_ward() -> void:
	var main := await _support_scene()
	var p := _player(main)
	_wear_support(p, "leather_coat", "cleave")
	_wear_support(p, "cloth_trousers", "pierce")
	_wear_support(p, "cloth_belt", "spring")
	var physical := CharacterDB.Shield.PHYSICAL
	var magic := CharacterDB.Shield.MAGIC
	var amount := ceili(p.max_hp * 0.06)
	_check(_grant(p, "leather_coat", 6) and p.shields.get(physical, {}).get("amount") == amount
		and p.shields[physical].left == 2.5 and not p.has_shield(magic), "BASE: coat grants a timed physical barrier based on maximum HP")
	_check(_grant(p, "cloth_trousers", 6) and p.shields.get(magic, {}).get("amount") == amount
		and p.shields[magic].left == 2.5, "BASE: trousers add a separate magic barrier")
	p._tick_shields(1.0)
	var saved := p.shields.duplicate(true)
	_wear_support(p, "ruin_raiment", "crush")
	_check(not _grant(p, "ruin_raiment", 10) and p.shields == saved, "BASE: changing armor preserves granted shields and shelter cannot refresh either")
	p._tick_shields(1.6)
	var shelter := ceili(p.max_hp * 0.1)
	_check(_grant(p, "ruin_raiment", 10) and p.shields.get(physical, {}).get("amount") == shelter
		and not p.has_shield(magic), "BASE: shelter starts with physical protection and grants only one shield")
	p.gain_shield(physical, 5, -1.0, 2)
	var hits: Dictionary = p.shields[physical].duplicate()
	_check(_grant(p, "ruin_raiment", 10) and p.shields.get(magic, {}).get("amount") == shelter
		and p.shields[physical] == hits, "BASE: shelter fills the missing type without replacing a hit-count barrier")
	_check(not _grant(p, "cloth_trousers", 9) and p.shields.get(magic, {}).get("amount") == shelter,
		"BASE: ordinary barriers cannot overwrite a protected slot either")
	p.mp = 1
	_check(_grant(p, "cloth_belt", 5) and p.mp == 1 + ceili(p.max_mp * 0.05), "BASE: belt restores a fraction of maximum MP")
	p.mp = p.max_mp - 0.2
	_check(_grant(p, "cloth_belt", 5) and p.mp == p.max_mp and not _grant(p, "cloth_belt", 5), "BASE: mana caps at full and further attempts fail")
	p.shields.clear()
	_wear_support(p, "bone_belt", "spring")
	p.hp = 1
	_check(_grant(p, "bone_belt", 4) and p.hp == 1 + ceili(p.max_hp * 0.04), "BASE: bone belt restores a fraction of maximum HP")
	p.hp = p.max_hp
	_check(not _grant(p, "bone_belt", 4) and p.shields.is_empty(), "BASE: full HP without ward gives no benefit")
	p.stars.light("ward", p.level)
	_check(_grant(p, "bone_belt", 4) and p.shields.get(physical, {}).get("overflow", false), "BASE: overhealing still works with the ward star")
	await _drop(main)

func _test_base_support_buffs() -> void:
	var main := await _support_scene()
	var p := _player(main)
	var boots := _wear_support(p, "leather_boots", "cleave")
	_wear_support(p, "leather_pauldron", "pierce")
	_wear_support(p, "novice_medal", "spring")
	_wear_support(p, "plain_ring", "fork")
	var speed := p.move_speed
	var attack := p.attack_speed
	var casting := p.cast_speed
	var crit := p.crit_rate
	var magic := p.magic_crit_rate
	var scale := p.skills.cooldown_scale
	var expected := SkillBook.cooldown_scale_of(p.stat_bonuses.get("cdr", 0), p.stat_bonuses.get("cd_recovery", 0) + 15)
	p.skills.set_cooldown("moon_hook", 10, 6)
	_check(_grant(p, "leather_boots", 14) and is_equal_approx(p.move_speed, speed + p._base_move_speed * 0.14),
		"BASE: footwear increases movement speed only once")
	var badge: Dictionary = p.buffs().get("base/leather_boots", {})
	_check(badge.get("icon") == boots.def.icon and badge.get("total") == 2.4
		and badge.get("name") == BaseTraits.rule(boots.def).name and not _grant(p, "leather_boots", 14),
		"BASE: timed effect has a source icon and duration, no immediate duplicate")
	_check(_grant(p, "leather_pauldron", 10) and is_equal_approx(p.attack_speed, attack + 0.1)
		and is_equal_approx(p.cast_speed, casting + 0.1), "BASE: shoulder speeds both attacks and casting")
	p.stat_bonuses.pact_steady = 10
	_check(not _grant(p, "novice_medal", 6), "BASE: critical lockout suppresses the medal")
	p.stat_bonuses.erase("pact_steady")
	_check(_grant(p, "novice_medal", 6) and p.crit_rate == crit + 6 and p.magic_crit_rate == magic + 6,
		"BASE: medal affects both physical and magical critical rates")
	_check(_grant(p, "plain_ring", 15) and is_equal_approx(p.skills.cooldown_scale, expected)
		and p.skills.cooldown_total("moon_hook") == 10 and p.skills.cooldown_left("moon_hook") == 6,
		"BASE: tempo uses recovery speed without changing existing cooldowns")
	var next := SkillDB.skill("iron_rush")
	p.skills.start_cooldown(next)
	var snapshot := p.skills.cooldown_total(next.id)
	_check(is_equal_approx(snapshot, next.cooldown * expected) and expected < scale, "BASE: a skill cast during tempo snapshots the faster cooldown")
	p._tick_buffs(0.5)
	boots.sockets = RuneWords.order("briar")
	p.inventory.changed.emit()
	_check(not p.buffs().has("base/leather_boots") and p.move_speed == speed and p.crit_rate == crit + 6,
		"BASE: replacing the word removes its buff but preserves unrelated buffs")
	p._tick_buffs(1.71)
	_check(p.attack_speed == attack and p.cast_speed == casting and p.crit_rate == crit + 6,
		"BASE: haste expires at 2.2 seconds before the other effects")
	p._tick_buffs(0.3)
	_check(p.crit_rate == crit and p.magic_crit_rate == magic and is_equal_approx(p.skills.cooldown_scale, scale)
		and p.skills.cooldown_total(next.id) == snapshot, "BASE: tempo ends and medal expires without rewriting the cast")
	var shoulder := _wear_support(p, "stone_pauldron", "cleave")
	_check(not p.has_super_armor() and _grant(p, "stone_pauldron", 700) and p.has_super_armor(), "BASE: stone grants real super armor")
	p._tick_buffs(0.69)
	_check(p.has_super_armor(), "BASE: armor remains until the configured deadline")
	p._tick_buffs(0.02)
	_check(not p.has_super_armor() and _grant(p, "stone_pauldron", 770), "BASE: timed armor can be renewed after expiry")
	p._tick_buffs(0.73)
	_check(p.has_super_armor(), "BASE: armor uses the passed duration after quality scaling")
	p.inventory.equipped.erase(shoulder.def.slot)
	p.inventory.changed.emit()
	_check(not p.has_super_armor(), "BASE: unequipping immediately ends armor")
	await _drop(main)

func _test_base_support_cooldowns() -> void:
	var main := await _support_scene()
	var p := _player(main)
	_wear_support(p, "summit_greaves", "spring")
	_wear_support(p, "iron_bracer", "cleave")
	_wear_support(p, "plain_chain", "pierce")
	_wear_support(p, "plain_earring", "fork")
	var guard: float = SkillDB.defense_rules().cooldown
	p.reversal.cooldown = guard * 0.8
	p.reversal.recovery = 2.0
	_check(_grant(p, "summit_greaves", 25) and is_equal_approx(p.reversal.cooldown, guard * 0.55)
		and p.reversal.recovery == 2.0, "BASE: step reduces shared guard and evade cooldown, leaving recovery untouched")
	p.reversal.cooldown = 0.01
	_check(_grant(p, "summit_greaves", 25) and p.reversal.cooldown == 0 and not _grant(p, "summit_greaves", 25),
		"BASE: step stops at zero and does not trigger when ready")
	var book := p.skills
	var current := "moon_hook"
	var first := "iron_rush"
	var second := "parting_cut"
	var third := "bridge_breaker"
	var hidden := "sundering_dusk"
	var bar := [current, first, second, third]
	book.hotbar.fill("")
	for i in bar.size():
		book.grant(bar[i])
		book.set_slot(i, bar[i])
	book.grant(hidden)
	book.set_cooldown(current, 20, 11)
	book.set_cooldown(hidden, 40, 13)
	_check(not _grant(p, "plain_chain", 14, current) and not _grant(p, "plain_earring", 16, current),
		"BASE: neither accessory can choose the current skill, a ready skill or an off-bar skill")
	book.set_cooldown(first, 8, 6)
	book.set_cooldown(second, 20, 4)
	book.set_cooldown(third, 24, 5)
	_check(_grant(p, "plain_chain", 14, current) and is_equal_approx(book.cooldown_left(first), 4.88)
		and book.cooldown_left(current) == 11 and book.cooldown_left(hidden) == 13, "BASE: reserve picks the longest remaining time but refunds a share of total")
	_check(_grant(p, "iron_bracer", 12, current) and is_equal_approx(book.cooldown_left(current), 8.6)
		and book.cooldown_total(current) == 20, "BASE: bracer refunds the current cooldown snapshot")
	book.set_cooldown(current, 20, 0.2)
	book.set_cooldown(hidden, 40, 0.1)
	_check(_grant(p, "plain_earring", 16, current) and is_equal_approx(book.cooldown_left(second), 0.8)
		and is_equal_approx(book.cooldown_left(current), 0.2) and is_equal_approx(book.cooldown_left(hidden), 0.1)
		and book.cooldown_left(third) == 5, "BASE: clarity picks the shortest positive remaining time on another equipped slot")
	_check(_grant(p, "iron_bracer", 12, current) and not _grant(p, "iron_bracer", 12, current)
		and not _grant(p, "iron_bracer", 12), "BASE: bracer does not pay again after the skill is ready or on a basic hit")
	book.set_cooldown(first, 8, 5)
	_check(_grant(p, "plain_chain", 14, current) and is_equal_approx(book.cooldown_left(first), 3.88)
		and book.cooldown_left(third) == 5, "BASE: tied cooldowns favor the earliest hotbar slot")
	await _drop(main)
