class_name BondPanel
extends Control
## 双珠共鸣详页只读。星图、详情和入口用同一份试算。关闭后仍要按原本的镶嵌或重铸按钮确认。
signal closed
const GOLD := Color("f1c784")
const PALE := Color("fff1d1")
const DIM := Color("bbb4ce")
const SEA := Color("86eddd")
const INK := Color("101124")
var current := {}
var bond := {}
var preview := ""
var _sockets := {}
var _count := 0
var _back: Button

func _init() -> void:
	hide()
	mouse_filter = MOUSE_FILTER_STOP
	_back = UiKit.button("")
	WardrobeTrim.button(_back)
	_back.position = Vector2(24,492)
	_back.size = Vector2(415,43)
	_back.pressed.connect(closed.emit)
	add_child(_back)

## 未拥有、星点不足或传奇冲突时，保持已生效值。选中已镶嵌的珠宝是查看当前状态。
func sync(book: StarBook, panel: JewelPanel) -> void:
	var plan := book
	current = book.bond()
	preview = ""
	_count = book.bindings.size()
	var box := book.jewels
	if panel.visible:
		var key := panel.id
		if panel.workshop.visible:
			if box.sockets.find_key(key) != null and not box.candidate(key).is_empty():
				plan = book.preview_copy()
				if plan.jewels.resolve(key,true):
					preview = "Reforge preview"
		elif not panel.just_removed and not panel._action.disabled and box.sockets.get(panel.root,"") != key:
			plan = book.preview_copy()
			plan.lit[panel.root] = true
			if plan.jewels.set_stone(panel.root,key,plan.lit):
				preview = "Socket preview"
	_sockets = plan.jewels.sockets.duplicate()
	bond = plan.bond()
	if current.is_empty() and bond.is_empty():
		preview = ""
		_sockets = box.sockets.duplicate()
	_back.text = I18n.t("Back to jewels" if panel.visible else "Back to stars")
	queue_redraw()

func caption() -> String:
	if preview != "":
		return I18n.f("Try  ·  %s",[BondText.label(bond)])
	if not bond.is_empty():
		return I18n.f("Bond  ·  %s",[BondText.label(bond)])
	return I18n.t("Jewel bond")

func _text(x: int, y: int, w: int, value: String, px: int, ink: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(self,Rect2(x,y,w,26),value,px,ink,align)

func _card(y: int, h: int, tone: Color, active: bool) -> void:
	var rim := BattleTrim.bevel(Rect2(22,y,419,h),9)
	draw_colored_polygon(rim,INK.lerp(tone,0.10 if active else 0.015))
	BattleTrim.line(self,rim,Color(tone,0.85 if active else 0.28),1.5 if active else 1.0)

func _diagram(c: Vector2, gap: int, tone: Color) -> void:
	var ring := PackedVector2Array()
	for i in 6:
		ring.append(c+Vector2.UP.rotated(i*PI/3.0)*17)
	draw_arc(c,17,0,TAU,48,Color(tone,0.35),1.0,true)
	draw_line(ring[0],ring[gap],tone,1.8,true)
	for i in 6:
		var lit := i == 0 or i == gap
		draw_circle(ring[i],4 if lit else 2.4,tone if lit else DIM)

func _stone(index: int, x: int) -> void:
	var roots: Array = bond.get("roots",_sockets.keys())
	if index >= roots.size():
		_text(x,71,165,I18n.t("Empty socket"),15,DIM,HORIZONTAL_ALIGNMENT_CENTER)
		return
	var root: String = roots[index]
	var id: String = _sockets[root]
	JewelPanel.paint(self,id,Vector2(x+19,85),19)
	_text(x+45,61,132,JewelDB.title(id),16,JewelDB.tone(id))
	_text(x+45,83,132,I18n.t(ConstellationDB.stars[root].name)+"  ·  "+BondText.category(id),14,DIM)

func _condition(y: int, key: String, met: bool) -> void:
	_text(31,y,24,"◆" if met else "◇",17,SEA if met else DIM)
	_text(58,y,371,I18n.t(key),15,PALE if met else DIM)

func _draw() -> void:
	draw_rect(Rect2(5,4,453,549),Color("1c192c"))
	_text(24,13,216,I18n.t("Jewel bond"),22,GOLD)
	_text(235,15,200,I18n.t("Live bond" if preview == "" else preview),15,SEA,HORIZONTAL_ALIGNMENT_RIGHT)
	var kind: String = bond.get("kind","")
	var tone: Color = BondText.COLORS.get(kind,GOLD)
	_card(48,97,tone,false)
	_stone(0,38)
	_stone(1,252)
	_text(206,72,48,"×",24,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	var heading := BondText.label(bond) if kind != "" else I18n.t("Socket two jewels on different paths.")
	if preview != "":
		heading = I18n.f("Bond  ·  %s  →  %s",[BondText.label(current),BondText.label(bond)])
	_text(34,111,394,heading,17,tone,HORIZONTAL_ALIGNMENT_CENTER)
	_text(24,149,411,I18n.t("Move a jewel to change its effect"),15,GOLD)
	for i in 3:
		var name: String = GemBond.KINDS[i]
		var rule := GemBond.effect(name,bond.get("tier",1))
		if rule.is_empty():
			continue
		var active := kind == name
		var ink: Color = BondText.COLORS[name] if active or kind == "" else DIM
		var y := 180+i*58
		_card(y,52,ink,active)
		_diagram(Vector2(54,y+26),i+1,ink)
		_text(85,y+1,340,I18n.t(BondText.SPACING[name])+"    ·    "+BondText.label(rule),15,ink)
		_text(85,y+23,340,BondText.effect(rule),14,PALE if active else DIM)
	_text(25,354,409,I18n.t("One tier per match"),15,GOLD)
	var rare := _sockets.values().any(func(id: String) -> bool: return LegendDB.has(id))
	_condition(381,"A legendary jewel and one of its ingredients" if rare else "One rewrite and one conversion jewel",bond.get("paired",false))
	_condition(405,"The ordinary jewel has a top-tier affix" if rare else "Same stat or form affix on both jewels",bond.get("matched",false))
	var hint := BondText.hint(bond,_count) if kind != "" else I18n.t("With a legend, match its recipe and a top-tier affix.")
	_text(26,436,411,hint,14,SEA)
	var footer := "Only bound skills use the bond."
	if preview != "":
		footer = "Changes only after you accept the new affixes." if preview == "Reforge preview" else "Changes only after you socket the jewel."
	_text(26,460,411,I18n.t(footer),14,DIM)
