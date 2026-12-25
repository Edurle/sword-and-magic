extends "res://tests/capture_base.gd"

## 游玩模式 HUD。只在截图用的临时角色上配满技能，正常开局不配点、不改快捷栏。
func _equip_bar(player: Player, ids: Array) -> void:
	for i in ids.size():
		player.skills.ranks[ids[i]] = 1
		player.skills.set_slot(i, ids[i])
	player.skills.changed.emit()

func _capture_battle_hud() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	var main := await _spawn()
	var game := _game(main)
	var player := game.player
	I18n.set_locale("zh_CN")
	player.set_base_class("warrioress")
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	Input.warp_mouse(_to_window(Vector2(35, 440)))
	await _step(172)
	await _shot("104_start")
	player.skills.sp_total = 200
	_equip_bar(player, ["rising_slash", "triple_slash", "shockwave", "blade_storm", "frost_sting", "second_wind"])
	player.exp = 37
	await _step(5)
	await _shot("104_ready")
	await _press("toggle_skills")
	await _step(5)
	await _shot("104_tree")
	await _press("toggle_skills")
	var d := await _enter_dungeon(main, WorldDB.dungeon("echo_gorge"), _art_layout())
	await _step(165)
	d.jump_to(Vector2i(0, 1))
	_pacify(main)
	_hold_still(main)
	var room := d.room
	var origin := Vector2(1280, 0)
	player.global_position = room.to_global(origin + Vector2(406, 519))
	player.facing = 1
	var positions := [Vector2(801, 517), Vector2(1042, 429), Vector2(1165, 590)]
	var boss: Monster
	for i in room.monsters.size():
		var m: Monster = room.monsters[i]
		var at := Vector2(128 + (i - 3) * 165, 1020)
		if i < positions.size():
			at = origin + positions[i]
		m.global_position = room.to_global(at)
		m.facing = -1
		if m.rank == Monster.Rank.BOSS:
			boss = m
	game.camera.focus_on(room.to_global(origin + Vector2(640, 360)))
	await _step(162)
	player.gain_special(72.0)
	await _step(4)
	await _shot("104_boss")
	player._apply_buff(SkillDB.skill("war_cry"), 1)
	player.hp = 41
	player.mp = 22.0
	player.skills.set_cooldown("rising_slash", 4.0, 3.4)
	player.skills.set_cooldown("triple_slash", 4.0, 0.8)
	player.skills.set_cooldown("blade_storm", 10.0, 4.3)
	boss.hp = roundi(boss.max_hp * 0.62)
	# 只为本次普攻加读条，start_attack 记下时长就还原。
	var was := boss.attack.cast_time
	boss.attack.cast_time = 1.2
	boss.start_attack(boss.attack)
	boss.attack.cast_time = was
	(main.get_node("Battle") as BattleSpace).combo.add(7)
	await _step(21)
	await _shot("104_hurt")
	await _step(280)
	player.hp = player.max_hp
	player.mp = player.max_mp
	player.set_base_class("sorceress")
	_equip_bar(player, ["spark_bolt", "ember_bolt", "fire_ball", "void_rift", "ice_blades", "magic_shield"])
	await _step(12)
	await _shot("104_magic")
	player.set_base_class("archer")
	_equip_bar(player, ["charge_strike", "flying_blade", "searing_ground", "war_cry", "phantom_double", "frost_sting"])
	await _step(12)
	await _shot("104_archer")
	player.set_base_class("steamwright")
	_equip_bar(player, ["steam_bolt", "steam_vent", "flame_slash", "searing_ground", "charge_strike", "war_cry"])
	player.gain_special(player.max_special)
	await _step(24)
	await _shot("104_steam")
	I18n.set_locale("en")
	await _step(6)
	await _shot("104_en")
	await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev
