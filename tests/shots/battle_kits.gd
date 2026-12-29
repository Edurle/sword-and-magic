extends "res://tests/capture_base.gd"
## 以同一位女巫师的实际装备切换，覆盖对比、借用、找不到原件和误删保护。
func _capture_battle_kits() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "sorceress"
	I18n.set_locale("zh_CN")
	seed(201)
	var main := await _spawn(true)
	var g := _game(main)
	var p := g.player
	main.get_node("Battle").debug_draw = false
	var ui: CanvasLayer = main.get_node("SkillUI")
	var page: KitPanel = ui._kits
	await _step(180)
	p.level = 30
	p.inventory.level = 30
	p.skills.sp_total = 120
	p.kits.record(g,1,"出城时的搭配")
	for id: String in ["swift_boots","moonlit_sabre","chain_mail","cloth_trousers","leather_pauldron","cloth_belt","amber_pendant","iron_bracer","ruby_ring","scout_badge","flame_stone","silver_earring"]:
		var def := ItemDB.item(id)
		if p.inventory.equipped.has(def.slot):
			p.inventory.unequip(def.slot)
		p.inventory.equipped[def.slot] = ItemStack.new(def)
	p.inventory.equipped.weapon.plus = 7
	p.inventory.changed.emit()
	var ids := ["thunder_strike","spark_bolt","rune_lance","frost_step","astral_collapse","moon_eater"]
	for i in ids.size():
		var id: String = ids[i]
		p.skills.grant(id)
		p.skills.set_slot(i,id)
		p.skills.inscribe(id,["spectrum","haste","surge","tempo","cycle","twin"][i])
	p.stars.light("echo",30)
	p.stars.assign("echo","thunder_strike",p.class_id)
	p.stars.light("wind",30)
	var c := p.stars.jewels
	c.earn("chime",10)
	c.earn("gale",10)
	c.set_stone("pulse","chime",p.stars.lit)
	c.set_stone("wind","gale",p.stars.lit)
	await _press("toggle_skills")
	await _step(5)
	await _snap("entry")
	await _click(ui._kit_button)
	await _select(page,0)
	await _snap("empty")
	page._edit.text = "落雷试配"
	await _click(page._apply)
	if not p.kits.matches(p,0):
		push_error("First loadout was not saved")
	await _snap("saved")
	await _select(page,1)
	await _click(page._toggle)
	await _snap("changes")
	await _click(page._next)
	await _snap("more")
	await _click(page._apply)
	await _select(page,0)
	await _snap("preview")
	I18n.set_locale("en")
	await _snap("english")
	I18n.set_locale("zh_CN")
	await _click(page._write)
	await _snap("overwrite")
	await _click(page._erase)
	await _click(page._erase)
	await _snap("delete")
	await _click(page._erase)
	await _click(page._apply)
	if not p.kits.matches(p,0):
		push_error("Loadout application failed")
	await _snap("applied")
	await _click(page._back)
	await _press("toggle_skills")
	var lost: ItemStack = p.inventory.equipped.weapon
	p.inventory.equipped.erase("weapon")
	p.inventory.changed.emit()
	await _press("toggle_skills")
	await _click(ui._kit_button)
	await _select(page,0)
	await _snap("missing")
	await _click(page._back)
	await _press("toggle_skills")
	p.inventory.equipped["weapon"] = lost
	p.inventory.changed.emit()
	g.enter_training()
	await _settle(main)
	(g.place as TrainingGround).lend_skills()
	await _press("toggle_skills")
	await _click(ui._kit_button)
	await _select(page,2)
	page._edit.text = "练习记录"
	await _click(page._apply)
	await _snap("practice")
	await _select(page,1)
	await _snap("practice_switch")
	await _click(page._back)
	await _press("toggle_skills")
	await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _select(page: KitPanel, index: int) -> void:
	await _mouse_click(page.global_position+page.cell(index).get_center())
	await _step(4)

func _snap(id: String) -> void:
	await _mouse_move(Vector2(1210,668))
	await _step(5)
	await _shot("201_"+id)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)
