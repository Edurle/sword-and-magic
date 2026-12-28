class_name ThreatCue
extends Control
## 地上范围保留全部，文字只给眼下最紧迫的两招。箭出手时撤下发射条，接近玩家再提示抵达。
## 手绘盾、断盾、钩爪与向外箭头。颜色之外也能区分，遮挡或失明期间不会揭示视野外的敌人。
const INK := Color("201726")
const MILK := Color("fff2cd")
const OPENING := -1
const APPROACH := 0.38
var rows: Array[Dictionary] = []
var _cam: Transform2D
var _reserved := Rect2()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func sync(p: Player, battle: BattleSpace) -> void:
	rows.clear()
	visible = false
	if p.arena == null or p.input_locked or p.is_dead() or p.is_blind():
		return
	_cam = p.get_canvas_transform()
	var screen := Rect2(Vector2.ZERO,size)
	_reserved = Rect2()
	var d := p.reversal
	if d.mode != ActiveDefense.Mode.FREE or d.flash > 0.0 or d.reply > 0.0 or d.cooldown > 0.0 or d.can_recover(p):
		var feet := _cam * p.global_position
		var center := Vector2(clampf(feet.x,120.0,size.x-120.0),minf(feet.y+28,size.y-118))
		_reserved = Rect2(center-Vector2(112,16),Vector2(224,32))
	for entity in battle.entities:
		var m := entity as Monster
		if m == null or m.arena != p.arena or m.team == p.team or m.is_dead() or not m.is_visible_in_tree():
			continue
		var mark := m._warning
		if is_instance_valid(mark) and mark.live() and mark.type != AttackTell.Kind.ALLY and not mark.scenery():
			var aimed := mark.aimed_at(p)
			var pos := _cam * m.global_position
			if not screen.has_point(pos):
				if not aimed:
					continue
				pos = _cam * mark.danger_rect().get_center()
			var text := AttackTell.instruction(mark.type,m.global_position,m.facing,p,mark._move)
			if not aimed and mark.type != AttackTell.Kind.SHOT:
				text = "Clear of zone" if mark.type == AttackTell.Kind.LEAVE else "Out of reach"
			_add(pos,mark.type,text,mark.left(),mark.progress(),mark.beat,m._segments.size(),aimed)
		elif m.tactics != null and is_instance_valid(m.tactics.rite):
			var rite := m.tactics.rite
			if not rite.is_queued_for_deletion() and rite._next < rite._beats.size() and not rite.warnings().is_empty():
				_add(_cam*m.global_position,AttackTell.Kind.LEAVE,"Move to safety",
					rite._beats[rite._next]-rite._time,rite.progress(),rite._next,rite._beats.size(),true)
		elif p.counter.windows.has(m) and screen.has_point(_cam*m.global_position):
			var win: Dictionary = p.counter.windows[m]
			_add(_cam*m.global_position,OPENING,win.key,win.left,win.left/win.total,0,1,false)
			rows.back().bonus = win.bonus
		elif m.tactics != null and m.tactics.squad != null:
			_flank(m.tactics.squad,p)
	for hazard in battle.hazards:
		var arrow := hazard as Projectile
		if arrow == null or arrow.arena != p.arena or not is_instance_valid(arrow.caster) or arrow.caster.team == p.team:
			continue
		var eta := incoming(arrow,p)
		if eta < INF:
			var text := "Turn to guard" if p.facing == arrow.facing else "Guard shot"
			if p.facing != arrow.facing and ShotClash.can_cut(arrow,p):
				text = "Guard or cut"
			_add(_cam*arrow.global_position,AttackTell.Kind.GUARD,text,eta,1.0-eta/APPROACH,0,1,true)
	rows.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.priority < b.priority)
	if rows.size() > 2:
		rows.resize(2)
	visible = not rows.is_empty()
	if visible:
		queue_redraw()

func _flank(squad: MonsterSquad, p: Player) -> void:
	var move := squad.flank()
	if move == null:
		return
	var origin := squad.flank_origin()
	var aimed := move.ground_area().meets_circle(origin,squad._face,p.global_position,p.circle_radius())
	var type := AttackTell.kind(move)
	var text := AttackTell.instruction(type,origin,squad._face,p,move) if aimed else "Flank lane"
	var left := squad.flank_left()
	_add(_cam*origin,type,text,left,1.0-left/squad._lead,0,1,aimed)

## 只看当前这条弹道。按物理帧预估静止目标的第一次接触，回旋转向后按新判定重新计算。
static func incoming(arrow: Projectile, p: Player) -> float:
	if arrow.is_queued_for_deletion() or arrow.hitboxes.is_empty() or arrow.scenery != null:
		return INF
	var box := arrow.hitboxes[0]
	var move := box.def
	if box.victims.has(p) or move.shot_speed <= 0 or not box.overlaps_height(p.body_band()):
		return INF
	var left := move.range - arrow.travelled
	if move.returning:
		left = arrow._turn * (2 if arrow._back else 1) - arrow.travelled
	var radius := p.circle_radius()
	var gap := (p.global_position.x-arrow.global_position.x)*arrow.facing - radius - box.ground.x_span(1).y
	if gap > minf(left, APPROACH*move.shot_speed):
		return INF
	var fps := Engine.physics_ticks_per_second
	var stride := move.shot_speed/fps
	for i in range(maxi(0,floori(gap/stride)),floori(APPROACH*fps)+1):
		var distance := stride*i
		var at := arrow.global_position + Vector2(arrow.facing,arrow._slope)*distance
		if distance >= left or not arrow.arena.ground_rect().has_point(at):
			break
		if box.ground.meets_circle(at,arrow.facing,p.global_position,radius):
			return float(i)/fps
	return INF

func _add(pos: Vector2, type: int, text: String, left: float, fill: float, beat: int, total: int, aimed: bool) -> void:
	if not Rect2(Vector2.ZERO,size).has_point(pos):
		return
	rows.append({"pos":pos,"type":type,"text":text,"left":left,"fill":clampf(fill,0,1),
		"beat":beat,"total":total,"aimed":aimed,"priority":left + (0.0 if aimed else 0.85)})

## 贴身格挡时给反击键让位。第二个标记也不能盖住第一招。
func place(base: Rect2, first: Rect2) -> Rect2:
	for offset: int in [0,-46,46,-92,92,-138,138]:
		var test := base
		test.position.y += offset
		if test.position.y < 108 or test.end.y > size.y-89:
			continue
		if _reserved.has_area() and _reserved.grow(6).intersects(test):
			continue
		if first.has_area() and first.grow(6).intersects(test):
			continue
		return test
	return base

func _draw() -> void:
	var first := Rect2()
	for row in rows:
		var label := I18n.t(row.text)
		if row.type == OPENING:
			label += "  +%d%%" % row.bonus
		var extra := 39.0 if row.total > 1 else 0.0
		var w := clampf(UiKit.font().get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+67+extra,135,240)
		var center := Vector2(clampf(row.pos.x,w/2+10,size.x-w/2-10),clampf(row.pos.y+38,144,size.y-111))
		var rect := Rect2((center-Vector2(w/2,19)).round(),Vector2(w,38))
		rect = place(rect,first)
		first = rect
		var color := AttackTell.tint(row.type) if row.aimed or row.type == AttackTell.Kind.SHOT else Color("acc0bd")
		if row.type == OPENING:
			color = Color("ffcf71")
		var soon: bool = row.aimed and row.left <= (SkillDB.defense_rules().get("parry",0.14) if row.type == AttackTell.Kind.GUARD else 0.1)
		var edge := BattleTrim.bevel(rect,8)
		draw_colored_polygon(edge, Color(INK,0.95))
		BattleTrim.line(self,edge,MILK if soon else color,2.5 if soon else 1.4)
		var c := rect.position+Vector2(21,17)
		_glyph(c,row.type,MILK if soon else color)
		BattleTrim.text(self,Rect2(rect.position+Vector2(37,0),Vector2(w-48-extra,31)),label,16,MILK if soon else color)
		if row.total > 1:
			var count := "%d/%d" % [row.beat+1,row.total]
			BattleTrim.text(self,Rect2(rect.end-Vector2(45,38),Vector2(37,31)),count,15,MILK)
		var mid := Vector2(rect.get_center().x,rect.end.y-5)
		var side := Vector2(w/2-12,0)
		draw_line(mid-side,mid+side,Color("5e5062"),3.0)
		for dir in [-1,1]:
			draw_line(mid+side*dir,mid+side*dir*(1.0-row.fill),MILK if soon else color,3.0)
		draw_line(mid-Vector2(0,3),mid+Vector2(0,3),MILK,2.0)

func _glyph(c: Vector2, type: int, color: Color) -> void:
	match type:
		OPENING:
			for dir in [-1,1]:
				var v := Vector2(dir,0)
				draw_polyline(PackedVector2Array([c+v*3-Vector2(0,8),c+v*11,c+v*3+Vector2(0,8)]),color,2.5,true)
			draw_line(c+Vector2(-5,11),c+Vector2(5,-11),color,3,true)
		AttackTell.Kind.GUARD, AttackTell.Kind.BREAK:
			var shield := PackedVector2Array([c+Vector2(0,-11),c+Vector2(10,-7),c+Vector2(8,5),c+Vector2(0,12),c+Vector2(-8,5),c+Vector2(-10,-7)])
			draw_colored_polygon(shield,Color(color,0.24))
			BattleTrim.line(self,shield,color,2.0)
			if type == AttackTell.Kind.BREAK:
				var cut := PackedVector2Array([c+Vector2(6,-12),c+Vector2(-2,1),c+Vector2(3,0),c+Vector2(-6,12)])
				draw_polyline(cut,INK,6,true)
				draw_polyline(cut,color,2.5,true)
			else:
				draw_line(c-Vector2(0,7),c+Vector2(0,7),color,2.5,true)
		AttackTell.Kind.GRAB:
			for side in [-1,1]:
				var x: int = 10*side
				draw_polyline(PackedVector2Array([c+Vector2(x,-9),c+Vector2(x,5),c+Vector2(5*side,9),c+Vector2(2*side,3)]),color,3,true)
		AttackTell.Kind.SHOT:
			draw_line(c+Vector2(-9,9),c+Vector2(8,-8),color,3,true)
			draw_polyline(PackedVector2Array([c+Vector2(-3,-9),c+Vector2(9,-9),c+Vector2(9,3)]),color,3,true)
		_:
			for i in 4:
				var v := Vector2.RIGHT.rotated(PI*i/2)
				var tip := c+v*12
				draw_polyline(PackedVector2Array([tip-v*5-v.orthogonal()*4,tip,tip-v*5+v.orthogonal()*4]),color,2.5,true)
