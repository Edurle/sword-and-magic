class_name RatingPlaque
extends Control
## 只读战斗记录。小徽章出现在连击数下方；结算与训练场共用六项明细，切换语言时重新排字。
signal inspected(axis: int)
const GUIDES := ["Hit with separate attacks before the streak expires.","Chain two skills or connect an attack after a cancel.",
	"Follow a launch with an air attack or a dive.","Guard or dodge at the last moment and counterattack.",
	"Interrupt an attack, intercept a shot or follow up on an opening.","Drive enemies into walls or each other, or set off a trap."]
const GOLD := Color("f5c97c")
const PALE := Color("fff0cd")
const MINT := Color("81dfce")
const DIM := Color("b8abc1")
const INK := Color("1c1525")
const HEIGHT := 116.0
var card: CombatRating
var compact := false
var heading := "Combat rating"
var _signature := ""
var selected := -1

func enable_inspection() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(func() -> void: inspected.emit(-1))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		for i in RatingDB.AXES.size():
			if section(i).has_point(event.position):
				inspected.emit(i)
				return
		inspected.emit(-1)

func section(i: int) -> Rect2:
	var width := floorf((size.x-140.0)/3.0)
	return Rect2(100+(width+12)*(i%3),34+25*floorf(i/3.0),width,21)

func detail() -> String:
	if selected < 0:
		return I18n.t(card.advice())
	var lines := PackedStringArray()
	for key: String in card.earned:
		if RatingDB.GROUPS[key] == selected:
			lines.append("%s +%d" % [I18n.t(CombatRating.TITLES[key]),card.earned[key]])
	return I18n.t(GUIDES[selected]) if lines.is_empty() else "    ·    ".join(lines)

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func show_card(value: CombatRating, title := "Combat rating") -> void:
	heading = title
	card = value
	custom_minimum_size.y = HEIGHT
	queue_redraw()

func sync(judge: CombatJudge, anchor: Vector2, covers: Array[Rect2], hidden: bool) -> void:
	card = judge.card if judge != null else null
	visible = false
	if hidden or card == null or card.sealed or judge.flash <= 0.0 or card.latest.is_empty():
		return
	compact = true
	size = Vector2(196,57)
	position = (anchor-Vector2(size.x,0)).round()
	for r in covers:
		if r.intersects(get_global_rect()):
			return
	visible = true
	modulate.a = minf(1.0,judge.flash*4.0)
	var sig := "%s/%d/%s/%d" % [I18n.current(),card.score,card.latest,card.gain]
	if sig != _signature:
		_signature = sig
		queue_redraw()

func _draw() -> void:
	if card == null or RatingDB.rules().is_empty():
		return
	var accent := GOLD if card.rank_index() >= 4 else MINT
	var plate := BattleTrim.bevel(Rect2(2,2,size.x-4,size.y-4),9)
	draw_colored_polygon(plate,Color("1a1424f2"))
	BattleTrim.line(self,plate,Color(GOLD,0.64),1.4)
	if compact:
		_emblem(Vector2(31,28),23,accent)
		var event := I18n.t(CombatRating.TITLES[card.latest])
		BattleTrim.text(self,Rect2(60,5,91,24),event,16,PALE,HORIZONTAL_ALIGNMENT_LEFT)
		BattleTrim.text(self,Rect2(150,5,36,24),"+%d" % card.gain,17,GOLD,HORIZONTAL_ALIGNMENT_RIGHT)
		_meter(Rect2(61,37,81,4),_progress(),accent)
		BattleTrim.text(self,Rect2(146,28,40,20),str(card.score),14,accent)
		return
	if heading == "Last round" and not card.started():
		BattleTrim.text(self,Rect2(20,20,size.x-40,32),I18n.t("Last round"),18,GOLD)
		BattleTrim.text(self,Rect2(20,55,size.x-40,34),I18n.t("Reset after practicing to compare two rounds."),15,DIM)
		return
	_emblem(Vector2(50,57),38,accent)
	var left := 100.0
	var space := size.x-left-16
	BattleTrim.text(self,Rect2(left,5,137,27),I18n.t(heading),17,GOLD,HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(self,Rect2(left+141,5,91,27),"%d / 100" % card.score,16,PALE,HORIZONTAL_ALIGNMENT_LEFT)
	var step := card.remaining()
	var next := I18n.t("Top rank reached") if step == 0 else I18n.f("%d to %s",[step,RatingDB.RANKS[card.rank_index()+1]])
	BattleTrim.text(self,Rect2(left+space-168,5,168,27),next,14,accent,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in RatingDB.AXES.size():
		var box := section(i)
		var x := box.position.x
		var y := box.position.y
		var width := box.size.x
		if i == selected:
			draw_rect(box.grow(2),Color(GOLD,0.18))
			draw_rect(box.grow(2),GOLD,false,1.0)
		var amount := card.points[i]
		var shade := accent if amount > 0 else DIM
		BattleTrim.text(self,Rect2(x,y,65,21),I18n.t(RatingDB.AXES[i]),14,PALE if amount else DIM,HORIZONTAL_ALIGNMENT_LEFT)
		_meter(Rect2(x+68,y+8,width-97,4),float(amount)/RatingDB.rules().limit,shade)
		BattleTrim.text(self,Rect2(x+width-27,y,27,21),str(amount),14,shade,HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(Vector2(left,84),Vector2(size.x-16,84),Color(GOLD,0.28),1)
	BattleTrim.text(self,Rect2(left,86,space,24),detail(),14,GOLD if selected >= 0 else PALE,HORIZONTAL_ALIGNMENT_LEFT)

func _progress() -> float:
	var low: int = RatingDB.rules().levels[card.rank_index()]
	return 1.0 if card.remaining() == 0 else float(card.score-low)/(card.score+card.remaining()-low)

func _meter(rect: Rect2, amount: float, color: Color) -> void:
	draw_rect(rect,Color("534054"))
	if amount > 0:
		rect.size.x = roundf(rect.size.x*amount)
		draw_rect(rect,color)
		draw_line(rect.position,Vector2(rect.end.x,rect.position.y),Color(PALE,0.72),1)

func _emblem(c: Vector2, radius: float, accent: Color) -> void:
	var frame := PackedVector2Array()
	for i in 8:
		var v := Vector2.UP.rotated(i*PI/4.0)
		frame.append(c+v*radius*(1.0 if i%2 == 0 else 0.78))
	draw_colored_polygon(frame,Color("463044") if card.rank_index() >= 4 else Color("1f3441"))
	BattleTrim.line(self,frame,GOLD,1.8)
	for i in 4:
		var n := Vector2.UP.rotated(i*PI/2.0)
		var tip := c+n*radius
		var mid := tip-n*radius*0.22
		var wing := n.orthogonal()*radius*0.16
		draw_colored_polygon(PackedVector2Array([tip+n*2,mid+wing,mid-n*1.5,mid-wing]),accent)
	BattleTrim.text(self,Rect2(c-Vector2(radius*0.82,radius*0.6),Vector2(radius*1.64,radius*1.2)),card.grade(),int(radius*1.13),PALE)
