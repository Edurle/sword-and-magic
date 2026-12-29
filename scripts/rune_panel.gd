class_name RunePanel
extends Control
## 已学技能按装备加级后的实战等级试算。未学技能仍预览原始 1 级。
## 技能页的刻印面板。选中只试算，确认时才写 SkillBook。练习借用原有角色快照。
const GOLD := Color("edc388")
const IVORY := Color("fff0d0")
const GREEN := Color("89f1db")
const FAINT := Color("b6b2c9")
const INK := Color("111225")
const LINE := Color("514660")
const ROSE := Color("ffad96")
const COLUMNS := 4
const PAGE := 20
var _host: Game
var _p: Player
var _pause_at := 0
var _room := 0
var _changed := false
var roster: Array[SkillDef] = []
var selected: SkillDef
var choices: Array[String] = []
var common_count := 0
var compare_resource := false
var candidate := ""
var active := ""
var current := {}
var preview := {}
var _over := ""
var _apply: Button
var _clear: Button
var _back: Button

func _init() -> void:
	hide()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_back = _button(Rect2(1054,53,161,36),close)
	_clear = _button(Rect2(824,594,144,45),_commit.bind(true))
	_apply = _button(Rect2(980,594,218,45),_commit.bind(false))
	QuestTrim.primary(_apply)
	mouse_exited.connect(_hover.bind(""))

func _button(rect: Rect2, action: Callable) -> Button:
	var b := UiKit.button("")
	WardrobeTrim.button(b)
	b.position = rect.position
	b.size = rect.size
	b.add_theme_font_size_override("font_size",16)
	b.pressed.connect(action)
	add_child(b)
	return b

func open(game: Game) -> void:
	if game == null or game.transitioning or game.place is Dungeon or get_tree().paused:
		return
	_host = game
	_p = game.player
	roster = RuneDB.roster(_p.class_id)
	if roster.is_empty():
		return
	_pause_at = Engine.get_physics_frames()
	_room = game.place.room.get_instance_id() if game.place is TrainingGround else 0
	_changed = false
	var first := roster[0]
	for def: SkillDef in roster:
		if _p.skills.is_learned(def.id) and not _p.skills.is_learned(first.id):
			first = def
		var slot := _p.skills.slot_of(def.id)
		if slot >= 0 and _p.skills.is_learned(def.id) and (_p.skills.slot_of(first.id) < 0 or slot < _p.skills.slot_of(first.id)):
			first = def
	show()
	get_tree().paused = true
	_pick(first)

func close() -> void:
	if not visible:
		return
	hide()
	get_tree().paused = false
	if _host.place is TrainingGround:
		var hall := _host.place as TrainingGround
		hall.resume_round(_room,Engine.get_physics_frames()-_pause_at)
		if _changed:
			hall.restart()

func _exit_tree() -> void:
	if visible:
		get_tree().paused = false

func _input(event: InputEvent) -> void:
	if not visible or event is InputEventMouse:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_skills"):
		close()
	elif event.is_action_pressed("switch_language"):
		I18n.next_locale()
	get_viewport().set_input_as_handled()

func _pick(def: SkillDef) -> void:
	selected = def
	choices = RuneDB.choices(def)
	common_count = RuneDB.common(def).size()
	candidate = _p.skills.rune_for(def.id)
	if candidate.is_empty() and not choices.is_empty():
		candidate = choices[0]
	sync()

func _commit(clear: bool) -> void:
	if not visible or _host.transitioning or _host.place is Dungeon or _p != _host.player:
		return
	if _p.skills.inscribe(selected.id,"" if clear else candidate):
		_changed = true
		sync()

func sync() -> void:
	if not visible:
		return
	active = _p.skills.rune_for(selected.id)
	var learned := _p.skills.is_learned(selected.id)
	current = RuneText.sample(_p,selected,active)
	preview = RuneText.sample(_p,selected,candidate)
	compare_resource = RuneDB.JOBS.has(candidate) or RuneDB.JOBS.has(active)
	if compare_resource:
		var key := candidate if RuneDB.JOBS.has(candidate) else active
		current.resource = JobRuneText.resource(_p,selected,active,key)
		preview.resource = JobRuneText.resource(_p,selected,candidate,key)
	_back.text = I18n.t("Back to skills")
	_clear.text = I18n.t("Remove rune")
	_clear.disabled = active.is_empty()
	_apply.disabled = not learned or active == candidate
	if not learned:
		_apply.text = I18n.t("Learn to inscribe")
	elif active == candidate:
		_apply.text = I18n.t("Rune equipped")
	else:
		_apply.text = I18n.f("Inscribe %s" if active.is_empty() else "Replace with %s",[RuneDB.title(candidate)])
	queue_redraw()

func _hover(key: String) -> void:
	if _over != key:
		_over = key
		mouse_default_cursor_shape = CURSOR_ARROW if key.is_empty() else CURSOR_POINTING_HAND
		queue_redraw()

func cell(index: int) -> Rect2:
	return Rect2(75+index%COLUMNS*102,163+floori(index/float(COLUMNS))*94,94,85)

func tab(index: int) -> Rect2:
	if index >= common_count:
		var width := 548.0/maxi(1,choices.size()-common_count)
		return Rect2(659+(index-common_count)*width,275,width-9,49)
	var step := 668.0/maxi(1,common_count)
	return Rect2(539+index*step,190,step-9,76)

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	for i in mini(roster.size(),PAGE):
		if cell(i).has_point(event.position):
			_hover(roster[i].id)
			if click:
				accept_event()
				_pick(roster[i])
			return
	for i in choices.size():
		if tab(i).has_point(event.position):
			_hover(choices[i])
			if click:
				accept_event()
				candidate = choices[i]
				sync()
			return
	_hover("")

func _plate(r: Rect2, bg: Color, edge: Color, width := 1.0) -> void:
	var rim := BattleTrim.bevel(r,8)
	draw_colored_polygon(rim,bg)
	BattleTrim.line(self,rim,edge,width)

func _text(x: float, y: float, w: float, value: String, px: int, ink: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(self,Rect2(x,y,w,28),value,px,ink,align)

func _icon(def: SkillDef, r: Rect2, known: bool) -> void:
	var icon := RealmArt.skill_icon(def.id,def.icon)
	if icon != null:
		draw_texture_rect(icon,r,false,Color.WHITE if known else Color("847f99"))
	else:
		_text(r.position.x,r.get_center().y-14,r.size.x,I18n.t(def.display_name).left(1),21,GOLD,HORIZONTAL_ALIGNMENT_CENTER)

func _draw() -> void:
	if selected == null:
		return
	draw_rect(Rect2(Vector2.ZERO,size),Color("070511de"))
	_plate(Rect2(35,35,1210,650),Color("171420"),GOLD,1.4)
	_plate(Rect2(40,40,1200,640),Color("181729"),Color("776045"))
	_plate(Rect2(56,104,438,555),INK,LINE)
	_plate(Rect2(511,104,711,555),Color("1d1a2e"),LINE)
	_text(69,56,233,I18n.t("Skill runes"),25,GOLD)
	_text(306,56,661,I18n.t("One rune per skill. Reuse it freely."),16,FAINT)
	_text(76,119,208,_p.class_title()+"   ·   "+I18n.t("Combat skills"),18,IVORY)
	_text(289,119,178,I18n.f("Inscribed  %d",[_p.skills.runes.size()]),16,GREEN,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in mini(PAGE,roster.size()):
		var def := roster[i]
		var r := cell(i)
		var on := selected == def
		var known := _p.skills.is_learned(def.id)
		var rune := _p.skills.rune_for(def.id)
		var edge := GOLD if on else GREEN if def.id == _over else LINE
		_plate(r,Color("35293a") if on else Color("212139") if known else Color("18192b"),edge,2.0 if on else 1.0)
		_icon(def,Rect2(r.position+Vector2(24,8),46*Vector2.ONE),known)
		if not rune.is_empty():
			RuneGlyph.paint(self,rune,r.position+Vector2(76,16),0.38)
		_text(r.position.x+3,r.end.y-30,r.size.x-6,I18n.t(def.display_name),14,IVORY if known else FAINT,HORIZONTAL_ALIGNMENT_CENTER)
	_details()

func _details() -> void:
	_icon(selected,Rect2(540,121,64,64),true)
	var level := _p.skills.effective_rank(selected.id)
	var form := _p.stars.form_for(selected.id)
	var label := I18n.t(selected.display_name)+"    Lv."+str(maxi(1,level))
	_text(621,121,334,label,22,IVORY)
	var tag := I18n.t("No rune") if active.is_empty() else I18n.f("Inscribed  ·  %s",[RuneDB.title(active)])
	_text(621,154,301,tag,16,RuneDB.tone(active))
	var meta := ""
	if not form.is_empty():
		meta = I18n.t(ConstellationDB.stars[form].name)
		if not _p.stars.bond().is_empty():
			meta += "    ·    "+BondText.label(_p.stars.bond())
	_text(920,136,275,meta,17,GOLD,HORIZONTAL_ALIGNMENT_RIGHT)
	if choices.size() > common_count:
		_text(539,285,110,I18n.t("Class runes"),16,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
		draw_line(Vector2(643,290),Vector2(643,310),LINE)
	for i in choices.size():
		var key := choices[i]
		var r := tab(i)
		var tint := RuneDB.tone(key)
		var chosen := key == candidate
		_plate(r,INK.lerp(tint,0.17 if chosen else 0.045),tint if chosen or key == _over else LINE,2 if chosen else 1)
		if i < common_count:
			RuneGlyph.paint(self,key,r.get_center()-Vector2(0,12),0.82)
			_text(r.position.x+2,r.end.y-30,r.size.x-4,RuneDB.title(key),16,tint if chosen else IVORY,HORIZONTAL_ALIGNMENT_CENTER)
		else:
			var inset := (r.size.x-minf(146,r.size.x-22))*0.5
			RuneGlyph.paint(self,key,Vector2(r.position.x+inset+22,r.get_center().y),0.74)
			_text(r.position.x+inset+45,285,r.size.x-2*inset-45,RuneDB.title(key),17,tint,HORIZONTAL_ALIGNMENT_CENTER)
		if key == active:
			draw_circle(r.position+Vector2(r.size.x-14,14),5,GREEN)
	var desc := RuneText.lines(candidate)
	if desc.is_empty():
		return
	_text(541,331,651,desc[0],17,RuneDB.tone(candidate))
	if candidate == "pursuit" or active == "pursuit":
		desc[1] += "     "+I18n.f("First hit vs airborne targets  ×%s → ×%s",[current.air,preview.air])
	_text(541,355,651,desc[1],15,ROSE)
	_plate(Rect2(538,389,660,191),INK,LINE)
	_text(717,392,229,I18n.t("Before"),15,FAINT,HORIZONTAL_ALIGNMENT_CENTER)
	_text(973,392,219,I18n.t("After"),15,GREEN,HORIZONTAL_ALIGNMENT_CENTER)
	var field: bool = selected.hits[0].kind == AttackDef.Kind.FIELD
	var shot: bool = selected.hits[0].kind == AttackDef.Kind.SHOT
	var labels := ["Pulse ratios" if field else "Hit ratios","Skill cost","Cooldown / Cast" if current.charge or preview.charge else "Cooldown","Lanes / Range" if shot else "Area / Interval" if preview.interval else "Width × Depth"]
	var keys := ["power","cost","timing","reach"]
	if compare_resource:
		keys.insert(1,"resource")
		labels.insert(1,{"archer":"Steady Aim","steamwright":"Temperature","sorceress":"Sigils"}.get(selected.owner_class,"Class effect"))
	for i in keys.size():
		var key: String = keys[i]
		var y := 424+i*(30 if compare_resource else 38)
		var changed: bool = current[key] != preview[key]
		draw_line(Vector2(557,y-2),Vector2(1179,y-2),Color("363148"))
		_text(558,y,161,I18n.t(labels[i]),15,GOLD)
		_text(717,y,229,current[key],16,FAINT,HORIZONTAL_ALIGNMENT_CENTER)
		_text(947,y,22,"→" if changed else "·",17,GOLD if changed else FAINT)
		_text(973,y,219,preview[key],16,GREEN if changed else IVORY,HORIZONTAL_ALIGNMENT_CENTER)
	var info := "Leaving practice restores your original runes." if _p.stars.loan else "Free changes in town and practice."
	_text(539,602,275,I18n.t(info if level else "Learn the skill first. Showing rank 1."),15,FAINT if level else ROSE)
