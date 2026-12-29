extends "res://tests/capture_base.gd"
## 固定两枚属性词缀，真实点击星路切换距离。重铸、传奇页面另用可复现的候选和配方。
func _capture_gem_bonds() -> void:
	_real_spawns()
	var dev := Game.dev_mode
	var job := Game.new_class
	var lang := I18n.current()
	Game.dev_mode = false
	Game.new_class = "sorceress"
	I18n.set_locale("zh_CN")
	seed(198)
	var main := await _spawn(true)
	var p := _game(main).player
	var book := p.stars
	var c := book.jewels
	p.level = 30
	p.skills.grant("thunder_strike")
	p.skills.grant("spark_bolt")
	p.skills.set_slot(0,"thunder_strike")
	p.skills.set_slot(1,"spark_bolt")
	book.light("echo",30)
	book.light("focus",30)
	book.assign("echo","thunder_strike",p.class_id)
	book.assign("focus","spark_bolt",p.class_id)
	c.earn("chime",20)
	c.earn("gale",10)
	c.earn("dew",4)
	c.earn("flare",2)
	c.earn("ruby",3)
	c.facets.chime = {"active":[{"key":"hp","tier":2},{"key":"stun","tier":3}]}
	c.facets.gale = {"active":[{"key":"hp","tier":3},{"key":"bind","tier":1}]}
	c.set_stone("pulse","chime",book.lit)
	var ui: CanvasLayer = main.get_node("SkillUI")
	var atlas: ConstellationUI = ui._atlas
	main.get_node("Battle").debug_draw = false
	await _step(192)
	await _press("toggle_skills")
	await _step(5)
	await _click(ui._sky)
	await _click(atlas._chest)
	var box := atlas._gems
	await _click(atlas._link)
	await _snap("start")
	await _click(atlas._bond._back)
	await _mouse_click(box.global_position+JewelPanel.cell(JewelDB.catalog.keys().find("gale")).get_center())
	await _path(atlas,"shell")
	await _snap("insert")
	await _click(box._action)
	await _click(atlas._link)
	await _snap("pull")
	await _path(atlas,"iron")
	await _snap("move")
	await _click(atlas._bond._back)
	await _click(box._action)
	await _click(atlas._link)
	await _snap("relay")
	await _path(atlas,"wind")
	await _click(atlas._bond._back)
	await _click(box._action)
	await _click(atlas._link)
	await _snap("burst")
	I18n.set_locale("en")
	await _snap("burst_en")
	I18n.set_locale("zh_CN")
	await _click(atlas._bond._back)
	await _click(atlas._chest)
	await _snap("spell")
	await _click(atlas._chest)
	c.facets.chime.pending = [{"key":"int","tier":3},{"key":"stun","tier":3}]
	await _path(atlas,"pulse")
	await _click(box._forge)
	await _snap("reforge")
	await _click(atlas._link)
	await _snap("drop")
	await _click(atlas._bond._back)
	await _click(box.workshop._keep)
	await _click(box.workshop._back)
	c.forge("hour")
	await _path(atlas,"wind")
	box._choose("hour")
	await _click(box._action)
	await _snap("legend")
	await _click(atlas._link)
	await _snap("recipe")
	if book.bond().get("tier") != 3 or not book.bond().get("rare",false):
		push_error("Expected the legendary pair")
	await _click(atlas._close)
	await _drop(main)
	Game.dev_mode = dev
	Game.new_class = job
	I18n.set_locale(lang)

func _path(atlas: ConstellationUI, root: String) -> void:
	await _mouse_click(atlas.chart.global_position+atlas.chart.point(root))
	await _step(4)

func _snap(id: String) -> void:
	await _mouse_move(Vector2(1210,668))
	await _step(6)
	await _shot("198_"+id)

func _click(button: Control) -> void:
	await _mouse_click(button.get_global_rect().get_center())
	await _step(4)
