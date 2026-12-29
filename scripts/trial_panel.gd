class_name TrialPanel
extends Control
## A、B 两侧各选一份搭配。上排是下一次试打的选择，下排和图表永远标注上一笔完整实测。
const GOLD := RunePanel.GOLD
const SEA := RunePanel.GREEN
const PAPER := RunePanel.IVORY
const DIM := RunePanel.FAINT
const INK := RunePanel.INK
const EDGE := RunePanel.LINE
const RED := RunePanel.ROSE
const TONES := [GOLD,SEA]
const GRAPH := Rect2(130,361,465,166)
const PAGE := 9
var ui: TrainingUI
var h: TrainingGround
var b: TrialBench
var _starts: Array[Button] = []
var _align: Array[Button] = []
var _arrows: Array[Button] = []
var _lengths: Array[Button] = []
var _manage: Button
var _settings: Button
var _back: Button
var _stats: Button
var _sources: Button
var _changes: Button
var _prev: Button
var _next: Button
var _rows := []
var _problems := ["",""]
var _slots := [TrialBench.CURRENT]
var _seconds := 0
var _hover := -1
var _detail := 0
var _page := 0

func bind(host: TrainingUI) -> void:
	ui = host
	h = host.hall
	b = h.bench
	size = Vector2(1280,720)
	_settings = _button(Rect2(897,43,138,37),ui.open.bind(0))
	_back = _button(Rect2(1046,43,160,37),ui.close)
	_manage = _button(Rect2(1046,95,160,36),ui.manage_loadouts)
	for n in TrialBench.LENGTHS.size():
		_lengths.append(_button(Rect2(181+n*78,97,70,34),_duration.bind(TrialBench.LENGTHS[n])))
	for i in BattleKits.COUNT:
		if not h.p.kits.entry(i).is_empty():
			_slots.append(i)
	for i in 2:
		if b.choices[i] not in _slots:
			b.choices[i] = TrialBench.CURRENT
		var x := 62+i*584
		var left := _button(Rect2(x+60,161,36,38),_cycle.bind(i,-1))
		left.text = "‹"
		_arrows.append(left)
		var right := _button(Rect2(x+328,161,36,38),_cycle.bind(i,1))
		right.text = "›"
		_arrows.append(right)
		var play := _button(Rect2(x+378,160,166,40),_begin.bind(i))
		_starts.append(play)
		_align.append(_button(Rect2(x+413,208,131,29),_restore.bind(i)))
	_stats = _button(Rect2(649,276,121,34),_mode.bind(0))
	_sources = _button(Rect2(777,276,133,34),_mode.bind(1))
	_changes = _button(Rect2(917,276,140,34),_mode.bind(2))
	_prev = _button(Rect2(1068,276,37,34),_turn.bind(-1))
	_prev.text = "‹"
	_next = _button(Rect2(1169,276,37,34),_turn.bind(1))
	_next.text = "›"
	mouse_exited.connect(_point.bind(-1))
	retranslate()

func _button(r: Rect2, callback: Callable) -> Button:
	var button := ui._button(self,r,"",callback)
	button.add_theme_font_size_override("font_size",15)
	return button

func _duration(value: int) -> void:
	if b.side < 0:
		b.seconds = value
		retranslate()

func _cycle(index: int, step: int) -> void:
	b.choices[index] = _slots[posmod(_slots.find(b.choices[index])+step,_slots.size())]
	retranslate()

func _begin(index: int) -> void:
	if b.side == index:
		b.cancel("stop")
		retranslate()
	elif b.begin(h,index):
		ui.close()
	else:
		retranslate()

func _restore(index: int) -> void:
	if b.restore(h,index):
		ui.sync_opponent()
		retranslate()

func _mode(mode: int) -> void:
	_detail = mode
	_page = 0
	retranslate()

func _turn(step: int) -> void:
	_page = clampi(_page+step,0,maxi(0,ceili(_rows.size()/float(PAGE))-1))
	_prev.disabled = _page == 0
	_next.disabled = (_page+1)*PAGE >= _rows.size()
	queue_redraw()

func _tint(button: Button, chosen: bool, tone: Color = GOLD) -> void:
	button.add_theme_color_override("font_color",tone if chosen else DIM)
	if chosen:
		button.add_theme_stylebox_override("normal",button.get_theme_stylebox("pressed"))
	else:
		button.remove_theme_stylebox_override("normal")
		WardrobeTrim.button(button)

func retranslate() -> void:
	if h == null or not is_inside_tree() or is_queued_for_deletion():
		return
	_settings.text = I18n.t("Practice setup")
	_back.text = I18n.t("Back to practice")
	_manage.text = I18n.t("Manage loadouts")
	_manage.visible = not Game.dev_mode
	_manage.disabled = b.side >= 0
	_settings.disabled = b.side >= 0
	_stats.text = I18n.t("Performance")
	_sources.text = I18n.t("Damage sources")
	_changes.text = I18n.t("Loadout changes")
	_tint(_stats,_detail == 0)
	_tint(_sources,_detail == 1)
	_tint(_changes,_detail == 2)
	for n in _lengths.size():
		_lengths[n].text = str(TrialBench.LENGTHS[n])+" s"
		_lengths[n].disabled = b.side >= 0
		_tint(_lengths[n],TrialBench.LENGTHS[n] == b.seconds)
	for button: Button in _arrows:
		button.disabled = b.side >= 0 or _slots.size() == 1
	_seconds = 0
	for i in 2:
		var result := b.records[i]
		_seconds = maxi(_seconds,result.get("duration",0))
		_align[i].visible = b.side < 0 and not result.is_empty() and result.conditions != b.conditions(h)
		_align[i].text = I18n.t("Use conditions")
		_align[i].add_theme_font_size_override("font_size",13)
		_problems[i] = ""
		if b.choices[i] != TrialBench.CURRENT:
			var plan := h.p.kits.preview(h.game,b.choices[i])
			if not plan.ok:
				_problems[i] = I18n.f("Missing  ·  %s",[I18n.t(ItemDB.item(plan.item).display_name)]) if plan.reason == "missing" else I18n.t("Unavailable. Check the loadout.")
		var stop := b.side == i
		_starts[i].text = I18n.t("Stop trial") if stop else I18n.f("Test %s" if result.is_empty() else "Retest %s",["AB"[i]])
		_starts[i].disabled = not stop and (b.side >= 0 or _problems[i] != "")
		_tint(_starts[i],true,RED if stop else TONES[i])
	match _detail:
		0: _rows = TrialText.stats(b,h.p)
		1: _rows = TrialText.sources(b)
		2: _rows = TrialText.changes(b)
	_prev.visible = _rows.size() > PAGE
	_next.visible = _prev.visible
	_turn(0)

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	_point(floori((event.position.x-GRAPH.position.x)*_seconds/GRAPH.size.x) if GRAPH.has_point(event.position) and _seconds else -1)
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		_turn(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		accept_event()

func _point(index: int) -> void:
	if index != _hover:
		_hover = index
		queue_redraw()

func _plate(r: Rect2, bg: Color, edge: Color, width := 1.0) -> void:
	var rim := BattleTrim.bevel(r,8)
	draw_colored_polygon(rim,bg)
	BattleTrim.line(self,rim,edge,width)

func _text(x: float, y: float, w: float, value: String, px: int, ink: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(self,Rect2(x,y,w,28),value,px,ink,align)

func _draw() -> void:
	if b == null:
		return
	draw_rect(Rect2(Vector2.ZERO,size),Color("070511bb"))
	_plate(Rect2(35,26,1210,668),Color("171420"),GOLD,1.4)
	_plate(Rect2(40,31,1200,658),Color("181729"),Color("776045"))
	_text(69,47,226,I18n.t("Loadout trials"),25,GOLD)
	_text(290,47,580,TrialText.environment(ui,b.conditions(h)),16,PAPER)
	draw_line(Vector2(65,88),Vector2(1210,88),EDGE)
	_text(70,99,104,I18n.t("Trial length"),16,DIM)
	var tip := TrialText.live(b) if b.side >= 0 else I18n.t("First action starts the clock. Setup changes cancel the trial.")
	_text(439,99,591,tip,15,SEA if b.side >= 0 else DIM)
	for i in 2:
		_card(i)
	_plate(Rect2(62,261,558,365),INK,EDGE)
	_plate(Rect2(631,261,581,365),Color("1d1a2e"),EDGE)
	_graph()
	_table()
	var both := not b.records[0].is_empty() and not b.records[1].is_empty()
	var comment := I18n.t("Trials start fresh. Only completed runs replace a result.")
	if both:
		comment = I18n.t("Only matched conditions show a difference.") if not b.comparable() else I18n.t("Matched conditions  ·  Differences show B minus A.")
		if b.comparable() and b.records[0].setup == b.records[1].setup:
			comment = I18n.t("Same loadout and conditions  ·  Compare your execution.")
	_text(71,641,600,comment,15,PAPER)
	_text(665,641,539,I18n.t("Costs exclude refunds and passive drain. Results clear on exit."),14,DIM,HORIZONTAL_ALIGNMENT_RIGHT)

func _card(i: int) -> void:
	var x := 62+584*i
	var tone: Color = TONES[i]
	_plate(Rect2(x,146,566,102),Color("242133") if i == 0 else Color("172634"),tone,1.3)
	_text(x+14,165,38,"AB"[i],26,tone,HORIZONTAL_ALIGNMENT_CENTER)
	var slot: int = b.choices[i]
	var name := TrialText.label(slot,h.p.kits.entry(slot).get("name",""))
	_text(x+100,166,224,name,18,PAPER,HORIZONTAL_ALIGNMENT_CENTER)
	var r := b.records[i]
	var info: String = _problems[i]
	if info.is_empty():
		if r.is_empty():
			info = I18n.t("No result yet. Choose a loadout or use your current setup.")
		else:
			var desc := I18n.f("%s damage",[I18n.num(r.total)])
			info = I18n.f("Recorded  ·  %s   /   %d s   /   %s",[TrialText.label(r.slot,r.name),r.duration,desc])
			if _align[i].visible:
				var current := b.conditions(h)
				current.seconds = r.duration
				if r.conditions != current:
					info = str(r.duration)+" s   /   "+TrialText.environment(ui,r.conditions).replace("   ·   "," · ")
	_text(x+20,208,380 if _align[i].visible else 525,info,14,RED if _problems[i] else (tone if r else DIM))

func _graph() -> void:
	_text(83,279,235,I18n.t("Damage each second"),18,GOLD)
	_text(344,279,249,I18n.t("Shaded  ·  Opening 3 s"),14,DIM,HORIZONTAL_ALIGNMENT_RIGHT)
	var both := not b.records[0].is_empty() and not b.records[1].is_empty()
	_text(81,580,518,TrialText.summary(b),16,RED if both and not b.comparable() else SEA,HORIZONTAL_ALIGNMENT_CENTER)
	if _seconds == 0:
		var steps := [I18n.t("Choose A and B or try a manual setup."),I18n.t("Test A. Attack freely until the timer ends."),I18n.t("Return here and test B on the same target.")]
		for i in steps.size():
			var y := 360+i*62
			draw_circle(Vector2(112,y+14),17,Color("35304a"))
			_text(95,y,34,str(i+1),16,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
			_text(153,y,433,steps[i],16,PAPER)
		return
	var peak := 1
	var step := GRAPH.size.x/_seconds
	for row: Dictionary in b.records:
		if row:
			peak = maxi(peak,row.bins.max())
	draw_rect(Rect2(GRAPH.position,Vector2(step*TimedTrial.BURST,GRAPH.size.y)),Color("f4c17614"))
	for line in 3:
		var y := GRAPH.end.y-line*GRAPH.size.y*0.5
		draw_line(Vector2(GRAPH.position.x,y),Vector2(GRAPH.end.x,y),EDGE)
		_text(69,y-14,53,I18n.num(roundi(peak*line*0.5)),13,DIM,HORIZONTAL_ALIGNMENT_RIGHT)
	var legend := ["A   —","B   —"]
	for i in 2:
		var row := b.records[i]
		if not row.is_empty():
			legend[i] = "AB"[i]+"   "+TrialText.label(row.slot,row.name)
			if _hover >= 0:
				legend[i] = "AB"[i]+"   "+(I18n.f("Second %d  ·  %s",[_hover+1,I18n.num(row.bins[_hover])]) if _hover < row.duration else "—")
		_text(114+i*253,316,238,legend[i],15,TONES[i],HORIZONTAL_ALIGNMENT_CENTER)
	for n in _seconds:
		var x := GRAPH.position.x+n*step
		if n == _hover:
			draw_rect(Rect2(x,GRAPH.position.y,step,GRAPH.size.y),Color("ffffff20"))
		if n == 0 or (n+1)%(5 if _seconds > 15 else 1) == 0:
			_text(x+step*0.5-15,533,30,str(n+1),13,GOLD if n < 3 else DIM,HORIZONTAL_ALIGNMENT_CENTER)
		for i in 2:
			var row := b.records[i]
			if row.is_empty() or n >= row.duration or row.bins[n] == 0:
				continue
			var height := maxf(2.0,GRAPH.size.y*float(row.bins[n])/peak)
			var w := step*0.34
			draw_rect(Rect2(x+step*0.13+i*(w+step*0.05),GRAPH.end.y-height,w,height),TONES[i])

func _table() -> void:
	if _prev.visible:
		_text(1106,279,62,"%d / %d" % [_page+1,ceili(_rows.size()/float(PAGE))],14,PAPER,HORIZONTAL_ALIGNMENT_CENTER)
	if _detail == 2:
		_text(657,320,130,I18n.t("Changes"),15,DIM)
		_text(793,320,189,"A",16,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
		_text(993,320,198,"B",16,SEA,HORIZONTAL_ALIGNMENT_CENTER)
		if _rows.is_empty():
			var waiting := b.records[0].is_empty() or b.records[1].is_empty()
			_text(657,455,525,I18n.t("Finish both trials to compare results." if waiting else "Recorded loadouts match."),16,DIM,HORIZONTAL_ALIGNMENT_CENTER)
		for n in mini(PAGE,_rows.size()-_page*PAGE):
			var y := 351+29*n
			if n%2 == 0:
				draw_rect(Rect2(646,y,552,28),INK)
			var row: Array = _rows[_page*PAGE+n]
			_text(657,y,126,row[0],15,PAPER)
			_text(793,y,189,row[1],14,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
			_text(993,y,198,row[2],14,SEA,HORIZONTAL_ALIGNMENT_CENTER)
		return
	_text(657,320,180,I18n.t("Damage sources" if _detail == 1 else "Metric"),15,DIM)
	_text(828,320,106,"A",16,GOLD,HORIZONTAL_ALIGNMENT_RIGHT)
	_text(950,320,106,"B",16,SEA,HORIZONTAL_ALIGNMENT_RIGHT)
	_text(1075,320,112,"B − A",15,PAPER,HORIZONTAL_ALIGNMENT_RIGHT)
	if _rows.is_empty():
		_text(657,455,525,I18n.t("No damage recorded yet."),16,DIM,HORIZONTAL_ALIGNMENT_CENTER)
	for n in mini(PAGE,_rows.size()-_page*PAGE):
		var y := 351+29*n
		if n%2 == 0:
			draw_rect(Rect2(646,y,552,28),INK)
		var row: Array = _rows[_page*PAGE+n]
		_text(657,y,164,row[0],15,PAPER)
		for i in 2:
			var number := I18n.num(row[i+1],row[3]) if row[i+1] >= 0 else "—"
			_text(828+i*122,y,106,number,15,TONES[i],HORIZONTAL_ALIGNMENT_RIGHT)
		var diff := TrialText.change(row[1],row[2],row[3]) if b.comparable() else "—"
		_text(1075,y,112,diff,15,DIM if diff in ["0","—"] else PAPER,HORIZONTAL_ALIGNMENT_RIGHT)
