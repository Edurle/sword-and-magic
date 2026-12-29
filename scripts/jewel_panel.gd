class_name JewelPanel
extends Control
## 珠宝匣与星图共用一个选中镶孔。点选只更新预览，只有操作按钮能改变星点和收集进度。
signal edited
signal picked
const GOLD := Color("f1c784")
const PALE := Color("fff1d1")
const SEA := Color("86eddd")
const DIM := Color("bdb7cd")
const RED := Color("ffac96")
const SKY := Color("0d1021")
var root := ""
var id := ""
var book: StarBook
var _case: JewelCase
var _player: Player
var _level := 0
var _action: Button
var _polish: Button
var _switch: Button
var _forge: Button
var workshop := GemWorkshop.new()
var _legend := ""
var _ordinary := ""
var _stars := 0
var _ask := false
var _hover := ""
var _amount := ""
var _effect := ""
var _hint := ""
var _cost := 0
var _point_at := ""
## 卸下后保持真实空孔，直到重新选珠宝或星路。
var just_removed := false
var _source := PackedStringArray()

func _init() -> void:
	hide()
	mouse_exited.connect(_leave)
	_switch = _button(Rect2(134,10,102,35),_switch_group)
	_switch.add_theme_color_override("font_color",GOLD)
	_action = _button(Rect2(23,491,246,44),_set_jewel)
	QuestTrim.primary(_action)
	_polish = _button(Rect2(278,491,162,44),_buy)
	_forge = _button(Rect2(305,227,134,37),_open_workshop)
	workshop.size = Vector2(463,557)
	workshop.closed.connect(picked.emit)
	workshop.edited.connect(edited.emit)
	add_child(workshop)

func _open_workshop() -> void:
	_ask = false
	workshop.open(_player,id)
	picked.emit()

func _button(rect: Rect2, callback: Callable) -> Button:
	var b := UiKit.button("")
	WardrobeTrim.button(b)
	b.add_theme_font_size_override("font_size",15)
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(callback)
	add_child(b)
	return b

func open(p: Player, star: String) -> void:
	just_removed = false
	workshop.hide()
	_player = p
	book = p.stars
	_case = book.jewels
	_level = p.level
	root = JewelDB.socket_of(star)
	if root == "":
		root = ConstellationDB.data.paths[0].nodes[0].id
	id = _case.sockets.get(root,JewelDB.catalog.keys()[0])
	if not _case.sockets.has(root):
		for key: String in JewelDB.catalog:
			if _case.rank(key) > 0:
				id = key
				break
	_legend = ""
	_ordinary = ""
	_ask = false
	_leave()
	show()

func _switch_group() -> void:
	var to_normal := LegendDB.has(id)
	var options := JewelDB.catalog if to_normal else LegendDB.catalog
	var value := _ordinary if to_normal else _legend
	if value == "":
		value = options.keys()[0]
		for key: String in options:
			if _case.sockets.get(root) == key or (_case.count(key) > 0 and _case.count(value) == 0):
				value = key
	_choose(value)

func _choose(key: String) -> void:
	just_removed = false
	if LegendDB.has(id):
		_legend = id
	else:
		_ordinary = id
	id = key
	_ask = false
	_leave()
	picked.emit()

func select_socket(key: String) -> void:
	just_removed = false
	root = key
	_ask = false
	picked.emit()

static func cell(index: int) -> Rect2:
	return Rect2(25+index%7*60,55+index/7*57,53,50)

func _leave() -> void:
	_hover = ""
	mouse_default_cursor_shape = CURSOR_ARROW
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if workshop.visible or not event is InputEventMouse:
		return
	if LegendDB.has(id):
		var options := _case.class_group()
		if not options.is_empty():
			for i in 2:
				if not LegendPage.tab(i).has_point(event.position):
					continue
				_hover = ""
				mouse_default_cursor_shape = CURSOR_POINTING_HAND
				queue_redraw()
				if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
					accept_event()
					var group := options if i == 1 else LegendDB.catalog
					if not group.has(id):
						var worn: String = _case.sockets.get(root,"")
						_choose(worn if group.has(worn) else _legend if group.has(_legend) else group.keys()[0])
				return
		_hover = LegendPage.choice(id,event.position)
		mouse_default_cursor_shape = CURSOR_ARROW if _hover == "" else CURSOR_POINTING_HAND
		queue_redraw()
		if _hover != "" and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			accept_event()
			_choose(_hover)
		return
	if _point_at != "" and Rect2(30,327,405,66).has_point(event.position):
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			accept_event()
			select_socket(_point_at)
		return
	var keys := JewelDB.catalog.keys()
	for i in keys.size():
		if not cell(i).has_point(event.position):
			continue
		_hover = keys[i]
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		queue_redraw()
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			accept_event()
			_choose(_hover)
		return
	_leave()

func _set_jewel() -> void:
	if _action.disabled:
		return
	if not book.lit.has(root) and not book.light(root,_level):
		return
	var remove: bool = _case.sockets.get(root) == id
	if _case.set_stone(root,"" if remove else id,book.lit):
		just_removed = remove
		_ask = false
		edited.emit()

func _buy() -> void:
	if _polish.disabled:
		return
	if not _ask:
		_ask = true
		sync()
		return
	_ask = false
	var success := _case.forge(id) if LegendDB.has(id) else _case.polish(id)
	if success:
		edited.emit()

func sync() -> void:
	var rare := LegendDB.has(id)
	_action.visible = not workshop.visible
	_polish.visible = not workshop.visible
	_forge.visible = not workshop.visible and not rare and _case.count(id) > 0
	if workshop.visible:
		_switch.hide()
		workshop.sync()
		queue_redraw()
		return
	if _forge.visible:
		var pending := not _case.candidate(id).is_empty()
		var free := _case.credits(id)
		_forge.text = I18n.t("Compare roll" if pending else "Identify free" if _case.lines(id).is_empty() else "Reforge affixes")
		if free and not pending and not book.loan:
			_forge.text = I18n.f("Reforge  ·  %s free",[I18n.num(free)])
		_forge.add_theme_color_override("font_color",GOLD if pending else SEA)
		_forge.add_theme_font_size_override("font_size",13 if _forge.text.length() > 14 else 15)
	_switch.visible = not LegendDB.catalog.is_empty()
	_switch.text = I18n.t("Jewel case" if rare else "Legends")
	var level := _case.rank(id)
	var index := maxi(0,level-1)
	var old: String = _case.sockets.get(root,"")
	var remove := old == id
	var move := _case.sockets.find_key(id) != null
	var plan := book.lit.duplicate()
	plan[root] = true
	_cost = book.cost(book.path(root))
	var enough := _cost <= book.left(_level)
	var allowed := _case.can_set(root,"" if remove else id,plan)
	_action.disabled = not allowed or not enough
	_action.text = I18n.t("Unsocket" if remove else "Replace jewel" if old != "" else "Move jewel" if move else "Socket jewel")
	if _cost:
		_action.text = I18n.f("Light & socket  ·  %d",[_cost])
	if rare:
		_stars = JewelCase.scale(root,LegendDB.entry(id),plan)
		_sync_legend(old,move,enough,allowed)
		queue_redraw()
		return
	var j: Dictionary = JewelDB.catalog[id]
	var price := int(JewelDB.settings.price)
	_polish.disabled = book.loan or _case.dust < price or level == 0 or level == j.gain.size()
	_polish.text = I18n.f("Spend %d dust?" if _ask else "+1 for %d dust",[price])
	if book.loan or level == j.gain.size():
		_polish.text = I18n.t("Maximum rank")
	_hint = I18n.t("Pick a path on the left. Moving and removing jewels is free.")
	if level == 0:
		_hint = I18n.t("Preview at rank 1. Defeat a listed boss to collect this jewel.")
	elif not allowed:
		_hint = I18n.t("Sockets full. Select an occupied path to replace its jewel.")
	elif not enough:
		_hint = I18n.f("Need %d more points",[_cost-book.left(_level)])
	elif old != "" and not remove:
		_hint = I18n.f("Returns %s to your case.",[JewelDB.title(old)])
	elif move and not remove:
		_hint = I18n.f("Moves here from %s.",[_star(_case.sockets.find_key(id))])
	if _ask:
		_hint = I18n.t("Spend stardust permanently for one point of jewel progress?")
	_point_at = JewelDB.socket_of(j.get("target",""))
	if _point_at == root:
		_point_at = ""
	_polish.tooltip_text = I18n.t("Excess copies at max rank grant stardust. Each polish adds one point.")
	if level > 0 and level < j.gain.size():
		_polish.tooltip_text += "\n"+I18n.f("Next rank  ·  %s",[_stat(j,int(j.gain[level]))])
		if j.has("target"):
			_polish.tooltip_text += "\n"+_rule_text(j,level)
	_source.clear()
	for stage: String in j.stages:
		var dungeon := WorldDB.dungeon(stage)
		if dungeon != null:
			_source.append(I18n.t(dungeon.display_name))
	var scale := JewelCase.scale(root,j,plan)
	_amount = _stat(j,int(j.gain[index])*scale)
	_effect = _rule_text(j,index)
	queue_redraw()

func _sync_legend(old: String, move: bool, enough: bool, allowed: bool) -> void:
	var owned := _case.count(id) > 0
	_polish.disabled = not _case.can_forge(id)
	_polish.text = I18n.f("Spend %d dust?" if _ask else "Forge  ·  %d dust",[LegendDB.price])
	_polish.tooltip_text = I18n.t("Excess copies at max rank grant stardust. Each polish adds one point.")
	var conflict := _case.conflict(root,id)
	_hint = I18n.t("One legendary jewel per character. Moving it is free.")
	if _ask:
		_hint = I18n.t("Use stardust to forge permanently? Both jewels are kept.")
	elif not owned:
		_action.text = I18n.t("Not collected")
		_hint = I18n.t("Tap either jewel above to see where it drops.")
		if _case._ingredients(id):
			_hint = I18n.t("Excess copies at max rank grant stardust.") if _polish.disabled else I18n.t("Ready to forge. Only stardust will be spent.")
	elif conflict != "":
		_hint = I18n.f("Only one legendary. Replace the one on %s.",[_star(conflict)])
	elif not allowed:
		_hint = I18n.t("Sockets full. Select an occupied path to replace its jewel.")
	elif not enough:
		_hint = I18n.f("Need %d more points",[_cost-book.left(_level)])
	elif old != "" and old != id:
		_hint = I18n.f("Returns %s to your case.",[JewelDB.title(old)])
	elif move and old != id:
		_hint = I18n.f("Moves here from %s.",[_star(_case.sockets.find_key(id))])
	if owned:
		_polish.text = I18n.t("Practice loan" if book.loan else "In case")
		_polish.tooltip_text = ""

func _star(key: String) -> String:
	return I18n.t(ConstellationDB.stars[key].name)

func _stat(j: Dictionary, value: int) -> String:
	return ItemDB.stat_name(j.stat)+" "+ItemDB.format_stat(j.stat,value)

func _rule_text(j: Dictionary, n: int) -> String:
	if j.has("from"):
		if id == "starfall":
			return I18n.f("Per %d %s",[int(j.step),"HP + MP"])
		var sources := {"amber":"Elemental resists","blizzard":"Element power","gale":"Attack + cast speed","abyss":"STR + INT","sand":"VIT + SPI"}
		return I18n.f("Per %d %s",[int(j.step),I18n.t(sources[id])])
	var e: Dictionary = j.edits
	match j.target:
		"ward": return I18n.f("Magic shield, cap %d%% HP",[int(e.cap[n])])
		"blood": return I18n.f("HP cost drops to %d%% of MP",[int(e.percent[n])])
		"wound": return I18n.f("Bleed for %d%% of crit bonus in %d s",[int(e.percent[n]),int(e.seconds[n])])
		"drift": return I18n.f("%d%% power, %d%% tick interval",[int(e.percent[n]),int(e.cadence[n])])
		"relay": return I18n.f("Root up to %d foes for %s s",[int(e.targets[n]),I18n.num(e.time_ms[n]/1000.0,1)])
		"echo": return I18n.f("Single %d × %d%%  ·  Multi %d × %d%% per hit",[int(e.beats[n]),int(e.echo[n]),int(e.double[n]),int(e.split[n])])
		"focus": return I18n.f("%d%% power, windup +%d ms",[int(e.focus[n]),int(e.focus_delay_ms[n])])
		"bind": return I18n.f("%d%% power, root for %s s",[int(e.bind[n]),I18n.num(e.root_ms[n]/1000.0,1)])
	return ""

## 不引入贴图。不同切面与色相用于区分珠宝；镶孔和匣内共用轮廓。
static func paint(c: CanvasItem, key: String, at: Vector2, r: float, dim := false) -> void:
	if LegendDB.has(key):
		LegendPage.emblem(c,key,at,r,dim)
		return
	var tone := JewelDB.tone(key)
	if dim:
		tone = tone.lerp(Color("4a4961"),0.54)
	var sides := 4+JewelDB.catalog.keys().find(key)%4
	var inner := PackedVector2Array()
	var outer := PackedVector2Array()
	for i in sides:
		var v := Vector2.from_angle(TAU*i/sides-PI*0.5)*Vector2(0.88,1)*r
		outer.append(at+v)
		inner.append(at+v*0.54+Vector2(-0.07,-0.12)*r)
	c.draw_colored_polygon(outer,tone.darkened(0.52))
	for i in sides:
		var k := (i+1)%sides
		var ink := tone.lightened(0.47) if i == sides-1 else tone.darkened(0.13+0.17*(i%3))
		c.draw_colored_polygon(PackedVector2Array([outer[i],outer[k],inner[k],inner[i]]),ink)
		c.draw_colored_polygon(PackedVector2Array([inner[i],inner[k],outer[i]]),ink.lerp(tone,0.58))
	c.draw_colored_polygon(inner,tone)
	BattleTrim.line(c,outer,tone.lightened(0.58),1.1)
	c.draw_circle(at-Vector2(0.23,0.25)*r,r*0.115,Color.WHITE)

func _line(y: int, value: String, px := 15, tone := PALE) -> void:
	BattleTrim.text(self,Rect2(24,y,415,26),value,px,tone,HORIZONTAL_ALIGNMENT_LEFT)

func _right(y: int, value: String, tone := SEA) -> void:
	BattleTrim.text(self,Rect2(242,y,196,26),value,15,tone,HORIZONTAL_ALIGNMENT_RIGHT)

func _draw() -> void:
	if _case == null or workshop.visible:
		return
	var rare := LegendDB.has(id)
	BattleTrim.text(self,Rect2(24,15,104,26),I18n.t("Legends" if rare else "Jewel case"),22,GOLD,HORIZONTAL_ALIGNMENT_LEFT)
	_right(15,I18n.f("Sockets %d/%d   ·   Dust %s",[_case.sockets.size(),int(JewelDB.settings.sockets),I18n.num(_case.dust)]),GOLD)
	if rare:
		LegendPage.draw(self,_case,root,id,_hover,_stars)
		_line(451,_hint,14,RED if _ask or (_polish.disabled and _action.disabled) else DIM)
		return
	var j: Dictionary = JewelDB.catalog[id]
	var grade := _case.rank(id)
	var n := maxi(grade-1,0)
	var tone := JewelDB.tone(id)
	var index := 0
	for key: String in JewelDB.catalog:
		var rect := cell(index)
		var edge := SEA if key == id else GOLD if key == _hover else Color("50455a")
		var rim := BattleTrim.bevel(rect,7)
		draw_colored_polygon(rim,SKY.lerp(JewelDB.tone(key),0.22 if key == id else 0.045))
		BattleTrim.line(self,rim,edge,2 if key == id else 1)
		var level := _case.rank(key)
		var center := rect.get_center()
		paint(self,key,center-Vector2(0,3),17,level == 0)
		for k in 3:
			draw_circle(center+Vector2((k-1)*8,18),2.15,GOLD if k < level else Color("574b61"))
		if not _case.candidate(key).is_empty():
			draw_circle(center+Vector2(-18,-16),4,GOLD)
		if _case.sockets.find_key(key) != null:
			draw_circle(center+Vector2(18,-16),4,SEA)
		index += 1
	BattleTrim.text(self,Rect2(24,177,205,26),JewelDB.title(id)+"   ·   "+BondText.category(id),19,tone,HORIZONTAL_ALIGNMENT_LEFT)
	var state := I18n.t("Not collected") if grade == 0 else I18n.f("Rank %d",[grade])
	if grade < j.gain.size():
		state += "    %d / %d"%[_case.count(id),int(JewelDB.settings.tiers[grade])]
	_right(177,state,PALE)
	var bar := Rect2(25,211,412,4)
	draw_rect(bar,SKY)
	bar.size.x *= float(_case.count(id))/JewelDB.settings.tiers[mini(grade,2)]
	draw_rect(bar,tone)
	var width := 273 if _forge.visible else 410
	BattleTrim.text(self,Rect2(25,222,width,24),I18n.t("Boss drops")+"    "+"   ·   ".join(_source.slice(0,2)),14,GOLD,HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(self,Rect2(25,244,width,24),"   ·   ".join(_source.slice(2)),14,DIM,HORIZONTAL_ALIGNMENT_LEFT)
	var path := BattleTrim.bevel(Rect2(21,274,420,168),10)
	draw_colored_polygon(path,SKY)
	BattleTrim.line(self,path,Color("60506a"))
	var held: String = _case.sockets.get(root,"")
	var head := I18n.f("Path  ·  %s",[_star(root)])
	if held != "":
		head += "  /  "+JewelDB.title(held)
	BattleTrim.text(self,Rect2(36,277,228,27),head,16,GOLD,HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(self,Rect2(266,277,160,27),_amount,16,SEA,HORIZONTAL_ALIGNMENT_RIGHT)
	var mode := _effect if j.has("from") else I18n.t("Per lit star on this path")
	BattleTrim.text(self,Rect2(36,303,388,26),mode+"    "+_stat(j,int(j.gain[n])),15,PALE,HORIZONTAL_ALIGNMENT_LEFT)
	draw_line(Vector2(36,332),Vector2(425,332),Color("473b55"))
	var title := I18n.t("Only original path stats count. Keep the originals.")
	var desc := I18n.t("Equipment and jewel bonuses are excluded.")
	var color := DIM
	if j.has("target"):
		var target: String = j.target
		var fits := JewelDB.socket_of(target) == root
		var on := fits and book.lit.has(target)
		color = SEA if on else GOLD
		title = I18n.f("Resonance  ·  %s" if on else "Light %s on this path" if fits else "Needs %s on the %s path",[_star(target)] if fits else [_star(target),_star(JewelDB.socket_of(target))])
		if not fits:
			title += "    →"
		desc = _effect
	BattleTrim.text(self,Rect2(36,335,388,29),title,15,color,HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(self,Rect2(36,362,388,30),desc,16,PALE,HORIZONTAL_ALIGNMENT_LEFT)
	draw_line(Vector2(36,396),Vector2(425,396),Color("473b55"))
	var lines := _case.lines(id)
	var text := I18n.t("Identify this jewel to reveal its affixes." if grade else "Boss drops come with two random affixes.")
	if not lines.is_empty():
		text = GemTraits.describe(lines[0])+"    /    "+GemTraits.describe(lines[1])
	BattleTrim.text(self,Rect2(36,401,388,31),text,15,SEA if not lines.is_empty() else DIM,HORIZONTAL_ALIGNMENT_LEFT)
	_line(451,_hint,14,RED if _ask or _action.disabled else DIM)
