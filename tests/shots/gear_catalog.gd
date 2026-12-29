extends "res://tests/capture_base.gd"
## 地图入口与图鉴反查。追踪进度通过原有纹章兑换推进。
func _capture_gear_catalog() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "warrioress"
	I18n.set_locale("zh_CN")
	seed(203)
	var main := await _spawn(true)
	var g := _game(main)
	var ui := main.get_node("WorldMapUI") as WorldMapUI
	main.get_node("Battle").debug_draw = false
	await _step(185)
	g.player.inventory.add(ItemDB.item(HuntDB.SEAL), 8)
	g.open_world_map()
	await _snap("entry")
	await _tap(ui._catalog_button)
	var c := ui._catalog
	await _snap("catalog")
	await _tap(c._star)
	await _tap(c._tabs[1])
	await _tap(c._tiers[3])
	await _snap("affix")
	await _tap(c._go)
	await _tap(ui._hunt_row.get_child(0))
	await _tap(c._star)
	await _tap(c._track)
	await _snap("target")
	await _tap(c._go)
	await _snap("route")
	await _tap(ui._redeem)
	await _tap(ui._redeem)
	await _tap(ui._catalog_button)
	await _tap(c._modes[1])
	await _tap(c._resume)
	await _tap(c._tabs[2])
	await _snap("redeemed")
	await _tap(c._modes[1])
	await _snap("favorites")
	c._reset("training_sword")
	await _snap("town")
	c._reset("iron_sword","forest_trail")
	await _tap(c._tabs[2])
	await _snap("pool")
	c._reset("trophy_ashen_plain")
	await _snap("locked")
	ui.close()
	_unlock_all(main)
	g.cleared["forest_trail"] = 4
	g.open_world_map("sylvana")
	await _tap(ui._catalog_button)
	c._reset("thorn_ring", "forest_trail", 3)
	await _tap(c._tabs[2])
	await _snap("relic")
	I18n.set_locale("en")
	await _snap("english")
	I18n.set_locale("zh_CN")
	c._reset("fault_focus")
	var move: Dictionary = GearMoveDB.moves("fault_focus")[0]
	c._search.text = I18n.t(SkillDB.skill(move.skill).display_name)
	c._filter(ItemDB.item("fault_focus"))
	await _snap("skill")
	ui.close()
	await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _tap(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)

func _snap(id: String) -> void:
	await _mouse_move(Vector2(1220,664))
	await _step(6)
	await _shot("203_"+id)
