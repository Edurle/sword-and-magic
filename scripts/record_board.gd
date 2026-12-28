class_name RecordBoard
extends Control
## 地图上选择单项追踪。结算使用进入地下城时的最佳值快照，只读本趟数据。
signal chosen(key: String)
signal closed
const GOLD := Color("f1c075")
const PALE := Color("fff2d8")
const DIM := Color("b8adbf")
const TEAL := Color("7ae7d0")
const RED := Color("ff9f8d")
const EDGE := Color("846149")
const INK := Color("1a1522")
var previous := {}
var selected := ""
var tier := ""
var run: RunLog
var _hover := ""
var _back: Button

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(_leave)
	_back = UiKit.button("")
	WardrobeTrim.button(_back)
	_back.pressed.connect(func() -> void: closed.emit())
	_back.size = Vector2(114,30)
	add_child(_back)
	hide()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _back != null:
		_back.position = Vector2(size.x-132,11)

func preview(best: Dictionary, pin: String, difficulty: GameData.DifficultyDef) -> void:
	previous = best
	tier = I18n.t(difficulty.display_name)
	selected = pin
	_back.text = I18n.t("Back to map")
	queue_redraw()

func review(log: RunLog) -> void:
	run = log
	previous = log.previous
	selected = log.tracked
	_back.hide()
	custom_minimum_size.y = 354
	queue_redraw()

func _leave() -> void:
	_hover = ""
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	queue_redraw()

## 实际点选框与绘制共用坐标，切换难度时保留面板。
func area(key: String) -> Rect2:
	var large := run == null
	var margin := 18 if large else 12
	var y := 53 if large else 39
	var width := size.x-2*margin
	if key in PersonalRecords.STATS:
		var column := floorf((width-16)/3)
		return Rect2(margin+PersonalRecords.STATS.find(key)*(column+8), y, column, 79 if large else 77)
	var height := (size.y-y-(148 if large else 121))/4.0
	return Rect2(margin,y+(113 if large else 107)+height*PersonalRecords.FEATS.find(key),width,height-5)

func _gui_input(event: InputEvent) -> void:
	if run != null or not event is InputEventMouse:
		return
	var key := ""
	for id: String in PersonalRecords.STATS+PersonalRecords.FEATS:
		if area(id).has_point(event.position) and (id in PersonalRecords.FEATS or not previous.is_empty()):
			key = id
			break
	if _hover != key:
		_hover = key
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if key != "" else Control.CURSOR_ARROW
		queue_redraw()
	if key != "" and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		chosen.emit(key)

func _draw() -> void:
	var map := run == null
	var x := 18 if map else 12
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	var rim := BattleTrim.bevel(Rect2(1,1,size.x-2,size.y-2),8)
	BattleTrim.line(self,rim,EDGE,1.5)
	var title := I18n.t("Personal records")
	if map:
		title += "    ·    "+tier
	var total := int(previous.get("clears",0))+(0 if map else 1)
	BattleTrim.text(self,Rect2(x,4,332,42 if map else 32),title,19,GOLD,HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(self,Rect2(size.x-355 if map else size.x-232,6,208,38 if map else 27),
		I18n.f("Recorded clears  %s",[I18n.num(total)]),14,DIM,HORIZONTAL_ALIGNMENT_RIGHT)
	for key: String in PersonalRecords.STATS:
		_stat(key)
	var y := area("flawless").position.y-28
	BattleTrim.text(self,Rect2(x,y,200,25),I18n.t("Combat challenges"),15,GOLD,HORIZONTAL_ALIGNMENT_LEFT)
	var note := I18n.t("Every challenge counts") if map else I18n.f("This clear  %d / %d",[run.medals.size(),PersonalRecords.FEATS.size()])
	BattleTrim.text(self,Rect2(size.x-x-290,y,290,25),note,14,TEAL,HORIZONTAL_ALIGNMENT_RIGHT)
	for key: String in PersonalRecords.FEATS:
		_feat(key)
	if map:
		var tip := I18n.t("Select a goal to track it during combat. Select it again to stop.")
		if selected != "":
			tip = I18n.f("Tracking %s. Select it again to stop.",[I18n.t(PersonalRecords.TITLES[selected])])
		BattleTrim.text(self,Rect2(x,size.y-36,size.x-2*x,27),tip,14,TEAL if selected != "" else DIM)

func _frame(key: String) -> Rect2:
	var r := area(key)
	var pin := key == selected
	var poly := BattleTrim.bevel(r,6)
	draw_colored_polygon(poly,Color("213339") if pin else Color("40323b") if key == _hover else Color("2a2231"))
	BattleTrim.line(self,poly,TEAL if pin else GOLD if key == _hover else Color("594353"),1.5 if pin else 1.0)
	if pin:
		draw_rect(Rect2(r.position+Vector2(1,7),Vector2(3,r.size.y-14)),TEAL)
	return r

func comparison(key: String) -> String:
	if run == null:
		if previous.is_empty():
			return I18n.t("Set on first clear")
		return I18n.t("Tracking") if key == selected else I18n.t("Track")
	if previous.is_empty():
		return I18n.t("First record")
	var diff := PersonalRecords.delta(run,key)
	if diff == 0:
		return I18n.t("Tied best")
	var old := PersonalRecords.display(key,previous[key])
	var change := "%+d" % diff
	if key == "time":
		change = ("−" if diff > 0 else "+")+PersonalRecords.clock(absi(diff))
	return I18n.f("Best %s  /  %s",[old,change])

func _stat(key: String) -> void:
	var r := _frame(key)
	var row := run.result if run != null else previous
	var value := PersonalRecords.display(key,row[key]) if row.has(key) else "—"
	var improved := run != null and PersonalRecords.delta(run,key) > 0
	var title := I18n.t(PersonalRecords.TITLES[key])
	if run != null:
		title = I18n.t({"time":"Clear time","score":"Combat rating","combo":"Peak combo"}[key])
		if improved:
			title += "   ·   "+I18n.t("New best")
	var line := Rect2(r.position+Vector2(6,2),Vector2(r.size.x-12,21))
	BattleTrim.text(self,line,title,14,GOLD if improved else DIM)
	line.position.y += 20
	line.size.y = 29
	BattleTrim.text(self,line,value,22,GOLD if improved else PALE)
	line.position.y += 28
	line.size.y = 23
	BattleTrim.text(self,line,comparison(key),13,TEAL if improved or selected == key else DIM)

func _feat(key: String) -> void:
	var r := _frame(key)
	var count := int(previous.get("medals",{}).get(key,0))
	var success := count > 0 if run == null else key in run.medals
	var tint := GOLD if success else DIM
	var spot := Vector2(r.position.x+23,r.get_center().y)
	var seal := BattleTrim.bevel(Rect2(spot-Vector2(11,11),Vector2(22,22)),6)
	draw_colored_polygon(seal,Color("684329") if success else INK)
	BattleTrim.line(self,seal,tint,1.3)
	if success:
		draw_polyline(PackedVector2Array([spot+Vector2(-5,0),spot+Vector2(-1,4),spot+Vector2(6,-5)]),PALE,2.2,true)
	var name_width := 130 if run == null else 117
	var start := r.position+Vector2(42,0)
	var h := r.size.y
	BattleTrim.text(self,Rect2(start,Vector2(name_width,h)),I18n.t(PersonalRecords.TITLES[key]),16,PALE,HORIZONTAL_ALIGNMENT_LEFT)
	start.x += name_width+6
	var right := 100 if run == null else 88
	BattleTrim.text(self,Rect2(start,Vector2(r.end.x-start.x-right-12,h)),PersonalRecords.guide(key),14,DIM,HORIZONTAL_ALIGNMENT_LEFT)
	var state := I18n.f("Won ×%s",[I18n.num(count)]) if success else I18n.t("Unclaimed")
	if run != null:
		state = I18n.t("First win" if count == 0 else "Complete") if success else PersonalRecords.progress(run,key)
		if key == "sky" and not success:
			state = I18n.t("Unclaimed")
	elif selected == key and not success:
		state = I18n.t("Tracking")
	BattleTrim.text(self,Rect2(r.end.x-right-10,r.position.y,right,h),state,14,TEAL if key == selected else tint,HORIZONTAL_ALIGNMENT_RIGHT)
