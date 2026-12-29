class_name SurgeCue
extends Control
## 生命条下方的短提示。只显示已生效的条件，计时读战斗状态而非界面动画时间。
const COLORS := {"surge_dodge":Color("86ecff"),"surge_area":Color("ffab91"),"surge_chain":Color("ffdc87")}
var rows: Array[Dictionary] = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(284,24)
	position = Vector2(91,86)
	hide()

func sync(p: Player, hidden: bool) -> void:
	rows.clear()
	if not hidden and p.arena != null and not p.input_locked and not p.is_dead():
		if p.surge_dodge.left > 0.0:
			var time := p.surge_dodge.left
			_add("surge_dodge", I18n.f("%s s",[I18n.num(ceilf(time*10)*0.1,1)]), time*1000/GearDB.surge_rule("dodge_ms"))
		var depth := int(p.stat_bonuses.get("surge_area",0))
		if depth > 0 and p.hp * 100 <= p.max_hp * GearDB.surge_rule("hp_pct"):
			_add("surge_area", "+%d%%" % depth, 1.0)
		if p.surge_chain.count > 0:
			var progress := "%d/%d" % [p.surge_chain.count,GearDB.surge_rule("hits")]
			_add("surge_chain", progress, p.surge_chain.left*1000/GearDB.surge_rule("chain_ms"))
	visible = not rows.is_empty()
	if visible:
		queue_redraw()

func _add(key: String, value: String, fraction: float) -> void:
	rows.append({"key":key, "label":ItemDB.stat_name(key)+" "+value, "fraction":clampf(fraction,0.0,1.0)})

func _draw() -> void:
	var x := 0.0
	var limit := floorf((size.x+4)/maxi(1,rows.size()))-4
	for row in rows:
		var color: Color = COLORS[row.key]
		var width := minf(limit, ceili(UiKit.font().get_string_size(row.label,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x)+24)
		var rect := Rect2(x,0,width,23)
		var edge := BattleTrim.bevel(rect,5)
		draw_colored_polygon(edge,Color("201927f5"))
		BattleTrim.line(self,edge,Color(color,0.72),1.1)
		BattleTrim.text(self,rect.grow_individual(-5,-1,-5,-3),row.label,14,color)
		draw_rect(Rect2(x+6,21,(width-12)*row.fraction,2),color)
		x += width+4
