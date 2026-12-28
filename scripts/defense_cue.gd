class_name DefenseCue
extends Control
## 只在防御动作和反击窗口内显示。弧线指向格挡面，金色计时条显示还能反击多久。
const ICE := Color("89efff")
const GOLD := Color("ffdc87")
const INK := Color("211623", 0.91)
var _p: Player

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func sync(p: Player) -> void:
	_p = p
	var d := p.reversal
	visible = not p.input_locked and not p.is_dead() and d.enabled(p) and (d.mode != ActiveDefense.Mode.FREE \
		or d.reply > 0 or d.flash > 0 or d.can_recover(p) or d.cooldown > 0)
	if visible:
		queue_redraw()

func _draw() -> void:
	if not is_instance_valid(_p):
		return
	var d := _p.reversal
	var rule := SkillDB.defense_rules()
	if rule.is_empty():
		return
	var cam := _p.get_canvas_transform()
	var feet := cam * _p.global_position
	var gold := d.reply > 0.0
	var color := GOLD if gold else ICE
	if d.mode == ActiveDefense.Mode.BLOCK:
		_shield(feet, cam.get_scale().x, color, d.age < rule.parry or gold)
	elif d.mode in [ActiveDefense.Mode.STEP, ActiveDefense.Mode.ROLL]:
		_tracks(feet, d.direction, color)
	if gold and d.flash > 0:
		var at := feet + Vector2(92 * _p.facing, -139) * cam.get_scale()
		_spark(at, d.flash / 0.32)
	var title := ""
	var fraction := 0.0
	if gold:
		title = "[%s]  %s" % [SkillDB.action_key("attack"), I18n.t(ActiveDefense.name_for(_p))]
		fraction = d.reply / rule.reply
	elif d.can_recover(_p):
		title = "[%s]  %s" % [SkillDB.action_key("defend"), I18n.t("Quick recovery")]
		fraction = 1.0 - d.down_age / rule.tech
	elif d.flash > 0:
		title = I18n.t(d.cue)
	elif d.mode == ActiveDefense.Mode.BLOCK:
		title = I18n.t("Guarding")
		fraction = 1.0 - d.age / rule.guard
	var y := minf(feet.y + 28, size.y - 118)
	var x := clampf(feet.x, 120.0, size.x - 120.0)
	if not title.is_empty():
		var w := clampf(UiKit.font().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 42, 106, 224)
		var rect := Rect2(x-w/2.0,y-16,w,32)
		var outline := BattleTrim.bevel(rect, 9)
		draw_colored_polygon(outline, INK)
		BattleTrim.line(self, outline, Color(color, 0.83), 1.3)
		BattleTrim.text(self, rect.grow(-3), title, 16, color)
		if fraction > 0.0:
			draw_rect(Rect2(rect.position.x+10,y+14, (w-20)*fraction, 3), color)
	elif d.cooldown > 0:
		draw_line(Vector2(x-25,y), Vector2(x+25,y), INK, 5.0)
		draw_line(Vector2(x-24,y), Vector2(x-24+48*(1.0-d.cooldown/rule.cooldown),y), ICE, 2.5)

func _shield(feet: Vector2, scale_x: float, color: Color, bright: bool) -> void:
	var center := feet - Vector2(0,141) * scale_x
	var side := _p.facing
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 31:
		var t := float(i) / 30 * 2.0 - 1.0
		var bulge := 1.0 - t*t
		outer.append(center + Vector2(side * (41 + 60*bulge), 125*t) * scale_x)
		inner.append(center + Vector2(side * (41 + 37*bulge), 125*t) * scale_x)
	var rim := outer.duplicate()
	inner.reverse()
	rim.append_array(inner)
	draw_colored_polygon(rim, Color(color, 0.32 if bright else 0.18))
	draw_polyline(outer, Color("194967", 0.52), 9.0, true)
	draw_polyline(outer, color, 4.0, true)
	draw_polyline(inner, Color(color, 0.78), 1.8, true)
	if bright:
		draw_polyline(outer, Color.WHITE, 1.6, true)
	var c := outer[15]
	var diamond := PackedVector2Array([c+Vector2(0,-25),c+Vector2(10,0),c+Vector2(0,25),c-Vector2(10,0)])
	draw_colored_polygon(diamond, INK)
	BattleTrim.line(self, diamond, color, 2.0)
	draw_circle(c, 4.0, Color.WHITE)

func _spark(c: Vector2, k: float) -> void:
	for i in 8:
		var v := Vector2.from_angle(float(i)*PI/4+0.22)
		var n := v.orthogonal() * 6*k
		var tip := c + v * (92 if i%2 == 0 else 55) * k
		draw_colored_polygon(PackedVector2Array([c, c+v*13+n, tip, c+v*13-n]), Color(GOLD,k))
	draw_circle(c, 11.0*k, Color.WHITE)

func _tracks(feet: Vector2, axis: Vector2, color: Color) -> void:
	for i in 3:
		var c := feet - axis*(38+23*i) - Vector2(0, 9+i*11)
		var n := axis.orthogonal()*9
		var points := PackedVector2Array([c+n, c+axis*20, c-n])
		draw_polyline(points, Color(INK,0.5), 6, true)
		draw_polyline(points, Color(color,1.0-i*0.21), 3, true)
