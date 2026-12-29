class_name LegendPage
extends RefCounted
## 传奇页复用珠宝匣的镶嵌、材料查询与二次确认。预览包含尚未点亮的起点，数值来自实战规则。
const PALE := Color("fff1d1")
const GOLD := Color("f1c784")
const DIM := Color("c0b9d2")
const SEA := Color("86eddd")
const RED := Color("ffab95")
const SKY := Color("0e0f21")

static func cell(i: int) -> Rect2:
	return Rect2(22+i*143,86,133,89)

static func tab(i: int) -> Rect2:
	return Rect2(22+i*212,49,207,30)

static func _group(id: String) -> Dictionary:
	return RelicDB.groups[RelicDB.catalog[id].job] if RelicDB.catalog.has(id) else LegendDB.catalog

static func ingredient(i: int) -> Rect2:
	return Rect2(22+i*215,382,204,59)

static func choice(id: String, pos: Vector2) -> String:
	var group := _group(id)
	for i in group.size():
		if cell(i).has_point(pos):
			return group.keys()[i]
	for i in 2:
		if ingredient(i).has_point(pos):
			return LegendDB.entry(id).pair[i]
	return ""

## 金色底座与三种切面，缩到星盘孔位后仍有独立外轮廓。
static func emblem(c: CanvasItem, key: String, at: Vector2, r: float, dim: bool) -> void:
	var ink := JewelDB.tone(key)
	if dim:
		ink = ink.lerp(Color("675876"),0.38)
	var n := int([5,6,4][_group(key).keys().find(key)])
	var edge := GOLD.darkened(0.25) if dim else GOLD
	for i in n:
		var a := TAU*i/n-PI*0.5
		var v := Vector2.from_angle(a)
		var w := Vector2.from_angle(a+PI/n)
		var u := Vector2.from_angle(a+TAU/n)
		c.draw_colored_polygon(PackedVector2Array([at+v*r,at+w*r*0.54,at+u*r,at+w*r*0.91]),edge)
		c.draw_colored_polygon(PackedVector2Array([at,at+v*r,at+w*r*0.66]),ink.darkened(0.52 if i%2 else 0.18))
		c.draw_colored_polygon(PackedVector2Array([at,at+w*r*0.66,at+u*r]),ink.lightened(0.27 if i%2 else 0.05))
		c.draw_circle(at+v*r,0.075*r,edge.lightened(0.42))
	var core := PackedVector2Array()
	for i in 8:
		core.append(at+Vector2.from_angle(TAU*i/8)*r*(0.52 if i%2 == 0 else 0.16))
	c.draw_colored_polygon(core,Color("fff7e5"))
	c.draw_circle(at,r*0.12,ink.darkened(0.37))

static func description(id: String, rule: Dictionary) -> Array:
	match id:
		"gore":
			return [
				I18n.f("Bleed  ·  %d%% over %d s",[rule.percent,rule.seconds]),
				I18n.t("Each direct hit from a bound skill adds a separate bleed."),
				I18n.t("Scales with HP lost. Shields and ailment resistance apply."),
				I18n.t("Your hits and damage over time cannot crit. No Star blight.")]
		"shatter":
			return [
				I18n.f("Heavy damage  ·  up to +%d%%",[rule.percent]),
				I18n.f("A shield worth %d%% max HP gives the full bonus.",[rule.cap]),
				I18n.t("Works on charged and aerial heavies. Hit-count shields stay."),
				I18n.t("Spend the strongest shield layer on release, even on a miss.")]
		"hour":
			return [
				I18n.f("Bound skill cooldown  ·  −%d%%",[rule.percent]),
				I18n.f("Charge for %d%% of time saved, up to %s s before speed.",[rule.ratio,I18n.num(rule.limit_ms/1000.0,1)]),
				I18n.t("Respects the cooldown cap. Attack or cast speed shortens charge."),
				I18n.t("Charge in place. Interruptions still cost resources and cooldown.")]
	return RelicText.description(id,rule)

static func _label(c: CanvasItem, y: int, value: String, size: int, ink: Color) -> void:
	BattleTrim.text(c,Rect2(36,y,389,26),value,size,ink,HORIZONTAL_ALIGNMENT_LEFT)

static func draw(c: Control, box: JewelCase, root: String, id: String, hover: String, count: int) -> void:
	var spec: Dictionary = LegendDB.entry(id)
	var tone := JewelDB.tone(id)
	var index := 0
	if not box.class_group().is_empty():
		for i in 2:
			var active := RelicDB.catalog.has(id) == (i == 1)
			var area := tab(i)
			c.draw_colored_polygon(BattleTrim.bevel(area,5),Color("382c37") if active else SKY)
			if active:
				c.draw_line(area.position+Vector2(6,29),area.end-Vector2(6,1),GOLD,2)
			BattleTrim.text(c,area,I18n.t("Class legends" if i else "Shared legends"),16,GOLD if active else DIM)
	for stone: String in _group(id):
		var rect := cell(index)
		var outline := BattleTrim.bevel(rect,9)
		var chosen := id == stone
		var owned := box.count(stone) > 0
		var worn := box.sockets.find_key(stone) != null
		var color := JewelDB.tone(stone)
		c.draw_colored_polygon(outline,SKY.lerp(color,0.19 if chosen else 0.05))
		BattleTrim.line(c,outline,color if chosen else GOLD if hover == stone else Color("57495d"),2 if chosen else 1)
		var at := rect.get_center()-Vector2(0,17)
		c.draw_arc(at,22,0,TAU,40,Color(color,0.52),1,true)
		emblem(c,stone,at,20,not owned)
		var state := I18n.t("Socketed" if worn else "In case" if owned else "Ready to forge" if box.can_forge(stone) else "Not collected")
		BattleTrim.text(c,Rect2(rect.position+Vector2(4,47),Vector2(125,24)),JewelDB.title(stone),16,color)
		BattleTrim.text(c,Rect2(rect.position+Vector2(4,68),Vector2(125,19)),state,12,SEA if worn else GOLD if owned or box.can_forge(stone) else DIM)
		index += 1
	var body := BattleTrim.bevel(Rect2(21,183,420,156),10)
	c.draw_colored_polygon(body,SKY)
	BattleTrim.line(c,body,Color(tone,0.5))
	var line := I18n.f("%s   ·   %d stars   ·   +%d%% per star",[I18n.t(ConstellationDB.stars[root].name),count,int(spec.step)])
	if id == "twins":
		line = I18n.f("%s   ·   %d stars   ·   −%d%% MP per star",[I18n.t(ConstellationDB.stars[root].name),count,-int(spec.step)])
	elif id == "thirst":
		line = I18n.f("%s   ·   %d stars   ·   +%s s per star",[I18n.t(ConstellationDB.stars[root].name),count,I18n.num(spec.step/100.0,2)])
	var parts := description(id,LegendDB.effect(id,count))
	_label(c,187,line,14,DIM)
	_label(c,211,parts[0],20,tone)
	_label(c,238,parts[1],15,PALE)
	_label(c,262,parts[2],14,PALE)
	c.draw_line(Vector2(36,293),Vector2(425,293),Color("473b55"))
	_label(c,301,parts[3],14,RED)
	var recipe := I18n.f("Rank %d required  ·  Keep both jewels",[LegendDB.rank_needed])
	BattleTrim.text(c,Rect2(24,346,307,30),recipe,14,GOLD,HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(c,Rect2(337,346,100,30),I18n.t("View sources"),13,DIM,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 2:
		var key: String = spec.pair[i]
		var rect := ingredient(i)
		var edge := BattleTrim.bevel(rect,7)
		var rank := box.rank(key)
		var ok := rank >= LegendDB.rank_needed
		c.draw_colored_polygon(edge,SKY.lerp(JewelDB.tone(key),0.08))
		BattleTrim.line(c,edge,GOLD if key == hover else Color("57495d"))
		JewelPanel.paint(c,key,rect.position+Vector2(26,29),18,not ok)
		var value := I18n.f("Rank %d",[rank]) if rank else I18n.t("Not collected")
		BattleTrim.text(c,Rect2(rect.position+Vector2(51,4),Vector2(142,26)),JewelDB.title(key)+"   →",15,PALE,HORIZONTAL_ALIGNMENT_LEFT)
		BattleTrim.text(c,Rect2(rect.position+Vector2(51,29),Vector2(142,23)),value,13,SEA if ok else RED,HORIZONTAL_ALIGNMENT_LEFT)
