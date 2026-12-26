extends "res://tests/capture_base.gd"

## 普通房、长走廊、首领房后排与中央地面各一张。沿用真实首领与角色尺寸，移开路障和跟班便于对照。
func _capture_sylvana_stages() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	Game.dev_mode = false
	for def: GameData.DungeonDef in WorldDB.area("sylvana").dungeons:
		seed(147)
		Game.new_class = "warrioress"
		var main := await _spawn(true)
		var game := _game(main)
		(main.get_node("Battle") as BattleSpace).debug_draw = false
		I18n.set_locale("zh_CN")
		await _mouse_move(Vector2(1202, 650))
		var layout := _art_layout()
		for x in [1, 2]:
			layout.room(Vector2i(x, 0)).lineup.append(def.monsters[0].id)
		var d := await _enter_dungeon(main, def, layout)
		d.camera.pin(1.0)
		for cell: Vector2i in [Vector2i(1, 0), Vector2i(2, 0), layout.boss_cell]:
			var boss := cell == layout.boss_cell
			var side := cell == Vector2i(2, 0)
			d.jump_to(cell)
			_pacify(main)
			_hold_still(main)
			main.get_node("HUD").hide()
			var room := d.room
			for node in room.world.get_children():
				if node is Obstacle:
					node.position = Vector2(-2300, -1400)
			for other in room.monsters.slice(1):
				other.hide()
			var foe := room.monsters[0]
			foe.tag.hide()
			foe.tag.set_process(false)
			foe.facing = -1
			var p := game.player
			p.facing = 1
			var front := room.to_global(Vector2(680.0 if side else room.frame().size.x * 0.5, 510))
			p.reset(front + Vector2(-339, 26))
			foe.reset(front + Vector2(308, -10))
			await _step(135)
			main.get_node("HUD").hide_banner()
			d.focus_on(front - Vector2(0, 150))
			await _step(2)
			await _shot("124_%s_%s" % [def.id, "boss" if boss else ("side" if side else "path")])
			if not boss and not side:
				foe.hide()
				p.reset(front + Vector2(0, 16))
				await _stage_props(room, def)
			if boss:
				p.reset(room.center + Vector2(-210, 32))
				foe.reset(room.center + (Vector2(337, 159) if def.id == "elder_canopy" else Vector2(276, 4)))
				d.focus_on(room.center)
				await _step(6)
				await _shot("124_%s_floor" % def.id)
		await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = dev

## 道具排开只为比对美术和大小，不改变实际生成逻辑。
func _stage_props(room: Room, def: GameData.DungeonDef) -> void:
	var blocks: Array = room.arena.painting.get("blocks", [])
	for i in mini(blocks.size(), 2):
		var prop := Obstacle.new()
		prop.size = Vector2(280, 106)
		prop.position = Vector2(174 + 653 * i, 374)
		prop.set_masonry(blocks[i])
		room.world.add_child(prop)
	for i in mini(def.breakables.size(), 2):
		var item := BreakableDB.spawn(def.breakables[i].id)
		item.arena = room.arena
		item.position = Vector2(423 + 434 * i, 561) - item.size * 0.5
		room.world.add_child(item)
	await _step(2)
	await _shot("125_%s_props" % def.id)
