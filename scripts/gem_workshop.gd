class_name GemWorkshop
extends Control
## 珠宝匣的词缀页。只有锁定选择和扣费确认留在界面，候选归角色所有。
signal edited
signal closed
const GOLD := Color("f1c784")
const SEA := Color("86eddd")
const LIGHT := Color("fff1d1")
const DIM := Color("c0bbd2")
const RED := Color("ffab95")
const INK := Color("0c0e22")
const RARITY := [Color("9bd0ef"),Color("c4a1ff"),Color("ffd480")]
var _book: StarBook
var _player: Player
var _comparison := ""
var _bond_change := ""
var _weaker := false
var _case: JewelCase
var _id := ""
var _lock := -1
var _confirm := false
var _back: Button
var _roll: Button
var _keep: Button
var _take: Button
var _locks: Array[Button] = []

func _button(rect: Rect2, callback: Callable) -> Button:
	var button := UiKit.button("")
	WardrobeTrim.button(button)
	button.position = rect.position
	button.size = rect.size
	button.add_theme_font_size_override("font_size",15)
	button.pressed.connect(callback)
	add_child(button)
	return button

func _init() -> void:
	hide()
	mouse_filter = MOUSE_FILTER_STOP
	_back = _button(Rect2(22,11,98,34),leave)
	for i in 2:
		_locks.append(_button(Rect2(335,166+43*i,89,33),_choose_lock.bind(i)))
	_roll = _button(Rect2(22,492,419,43),_roll_pressed)
	_keep = _button(Rect2(22,492,197,43),_resolve.bind(false))
	_take = _button(Rect2(232,492,209,43),_resolve.bind(true))
	QuestTrim.primary(_roll)
	QuestTrim.primary(_take)

func open(player: Player, id: String) -> void:
	var book := player.stars
	if not JewelDB.catalog.has(id) or book.jewels.count(id) == 0:
		return
	_player = player
	_book = book
	_case = book.jewels
	_id = id
	_lock = -1
	_confirm = false
	show()
	sync()

func leave() -> void:
	hide()
	_confirm = false
	closed.emit()

func _choose_lock(index: int) -> void:
	if _case.lines(_id).is_empty() or not _case.candidate(_id).is_empty():
		return
	_confirm = false
	_lock = -1 if _lock == index else index
	sync()

func _roll_pressed() -> void:
	if not _case.can_roll(_id,_lock):
		return
	if not _confirm and not _book.loan and not _case.lines(_id).is_empty():
		_confirm = true
		sync()
		return
	_confirm = false
	if _case.roll(_id,_lock):
		_lock = -1
		edited.emit()

func _resolve(accept: bool) -> void:
	if _case.resolve(_id,accept):
		_lock = -1
		_confirm = false
		edited.emit()

func sync() -> void:
	var blank := _case.lines(_id).is_empty()
	var waiting := not _case.candidate(_id).is_empty()
	_bond_change = ""
	_weaker = false
	_comparison = _compare() if waiting else ""
	_back.text = "‹  "+I18n.t("Jewel case")
	for i in 2:
		var b := _locks[i]
		b.visible = not waiting and not blank
		b.text = I18n.t("Lock on" if _lock == i else "Lock")
		b.add_theme_color_override("font_color",GOLD if _lock == i else DIM)
	_roll.visible = not waiting
	_roll.disabled = not _case.can_roll(_id,_lock)
	_keep.visible = waiting
	_take.visible = waiting
	_keep.text = I18n.t("Keep current")
	_take.text = I18n.t("Apply new roll")
	if blank:
		_roll.text = I18n.t("Identify both affixes  ·  Free")
	elif _book.loan:
		_roll.text = I18n.t("Practice reforge  ·  Free")
	else:
		var dust := _case.price(_id,_lock)
		var fee := I18n.f("%d stardust",[dust])
		if _case.credits(_id) > 0:
			fee = I18n.t("1 free roll") + (" + "+fee if dust else "")
		_roll.text = I18n.f("Confirm  ·  %s" if _confirm else "Reforge  ·  %s",[fee])
	queue_redraw()

func _label(x: int, y: int, w: int, value: String, px: int, tone: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(self,Rect2(x,y,w,26),value,px,tone,align)

func _plate(y: int, height: int, tone: Color) -> void:
	var outline := BattleTrim.bevel(Rect2(21,y,421,height),10)
	draw_colored_polygon(outline,INK.lerp(tone,0.045))
	BattleTrim.line(self,outline,Color(tone,0.4))

func _row(y: int, index: int, line: Dictionary, previous: Dictionary = {}) -> void:
	var prefix := index == 0
	var tier := int(line.tier)
	var color: Color = RARITY[tier-1]
	_label(37,y,63,I18n.t("Stat" if prefix else "Form"),14,DIM)
	# 明示三档品质，星盘和珠宝本体的阶数使用另外的标记。
	for i in 3:
		var at := Vector2(102+i*12,y+13)
		var dx := Vector2(4,0)
		var dy := Vector2(0,6)
		draw_colored_polygon(PackedVector2Array([at-dy,at+dx,at+dy,at-dx]),color if i < tier else Color("453958"))
	_label(145,y,182,GemTraits.describe(line),16,color)
	if previous.is_empty():
		return
	var delta := tier-int(previous.tier)
	var caption := I18n.t("Changed")
	var ink := SEA
	if previous.key == line.key:
		if delta == 0:
			caption = I18n.t("Kept")
			ink = DIM
		else:
			caption = ("▲ " if delta > 0 else "▼ ")+str(absi(delta))
			ink = SEA if delta > 0 else RED
	_label(334,y,88,caption,14,ink,HORIZONTAL_ALIGNMENT_CENTER)

## 穿戴中才对照。用一份临时星盘替换候选，重新计算前缀引起的属性转化。
## 展示第一个有变化的绑定技能，若只改控制或面板属性则继续显示词缀适用范围。
func _compare() -> String:
	if _case.sockets.find_key(_id) == null:
		return ""
	var projected := _book.preview_copy()
	if not projected.jewels.resolve(_id,true):
		return ""
	var live_bond := _book.bond()
	var new_bond := projected.bond()
	if live_bond.get("tier") != new_bond.get("tier"):
		_weaker = new_bond.get("tier",0) < live_bond.get("tier",0)
		_bond_change = I18n.f("Bond changes  ·  %s  →  %s",[BondText.label(live_bond),BondText.label(new_bond)])
	if _book.bindings.is_empty():
		return ""
	var total := _player.stat_bonuses.duplicate()
	var original := _book.stats()
	for key: String in original:
		total[key] = total.get(key,0)-original[key]
	StarBook._sum(total,projected.stats())
	var before := _book.mods(_player.stat_bonuses)
	var after := projected.mods(total)
	for form: String in _book.bindings:
		var def := SkillDB.skill(_book.bindings[form])
		var live := StarText.estimate(_player,def,form,before)[1]
		var proposed := StarText.estimate(_player,def,form,after,projected)[1]
		if live != proposed:
			return I18n.t(def.display_name)+"    ·    "+live+"    →    "+proposed
	return ""

func _targets(lines: Array) -> String:
	var form: String = lines[1].key
	var names := PackedStringArray()
	for key: String in _book.bindings:
		if form in ConstellationDB.FORMS and key != form:
			continue
		var def := SkillDB.skill(_book.bindings[key])
		names.append(I18n.t(def.display_name))
	if names.is_empty():
		return I18n.t("No matching skill bound yet")
	return I18n.f("Matching skills  ·  %s",[" / ".join(names)])

func _draw() -> void:
	if _case == null:
		return
	var owned := _case.lines(_id)
	var offered := _case.candidate(_id)
	var hue := JewelDB.tone(_id)
	_label(132,15,183,I18n.t("Jewel reforging"),21,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	_label(312,15,126,I18n.f("Dust %s",[I18n.num(_case.dust)]),15,GOLD,HORIZONTAL_ALIGNMENT_RIGHT)
	var at := Vector2(65,89)
	draw_circle(at,33,Color(hue,0.085))
	draw_arc(at,33,0,TAU,48,Color(hue,0.56),1.0,true)
	JewelPanel.paint(self,_id,at,26)
	_label(115,61,190,JewelDB.title(_id),22,hue)
	var state := I18n.t("Socketed" if _case.sockets.find_key(_id) != null else "In case")
	_label(115,91,185,I18n.f("Rank %d",[_case.rank(_id)])+"   ·   "+state,15,DIM)
	var credits := I18n.t("Practice loan") if _book.loan else I18n.f("Free rolls  %s",[I18n.num(_case.credits(_id))])
	_label(280,78,149,credits,16,SEA,HORIZONTAL_ALIGNMENT_RIGHT)
	_plate(128,125,GOLD)
	_label(37,134,323,I18n.t("Current affixes"),16,GOLD)
	if owned.is_empty():
		_label(37,170,378,I18n.t("This jewel has not been identified."),17,LIGHT)
		_label(37,205,378,I18n.t("Keep its rank, socket and resonance."),15,DIM)
	else:
		for i in 2:
			_row(169+43*i,i,owned[i])
			if not offered.is_empty() and owned[i] == offered[i]:
				_label(334,169+43*i,88,I18n.t("Lock on"),14,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	if not offered.is_empty():
		_plate(265,125,SEA)
		_label(37,271,330,I18n.t("New roll  ·  Not yet applied"),16,SEA)
		for i in 2:
			_row(306+43*i,i,offered[i],owned[i])
		_label(25,397,413,_comparison if _comparison != "" else _targets(offered),15,LIGHT)
		_label(25,429,413,I18n.t("Choose the entire pair. Keeping the old roll gives no refund."),14,DIM)
		var hold := I18n.t("Clears on leaving practice." if _book.loan else "You can decide later. This roll stays in the case.")
		_label(25,454,413,hold if _bond_change.is_empty() else _bond_change,14,RED if _weaker else SEA)
		return
	_plate(265,125,SEA)
	_label(37,273,380,I18n.t("How affixes work"),16,SEA)
	_label(37,302,380,I18n.t("Stats apply while socketed. Form bonuses need a bound skill."),15,LIGHT)
	_label(37,329,380,I18n.t("Three diamonds mark the highest tier for each affix."),15,DIM)
	var tip := I18n.t("Identify to reveal one stat and one form bonus.") if owned.is_empty() else _targets(owned)
	_label(37,355,380,tip,15,SEA)
	var fees := I18n.f("Base %d dust  ·  Lock one affix for %d extra",[GemTraits.cost(),GemTraits.lock_cost()])
	_label(24,400,414,fees,15,GOLD)
	var hint := I18n.t("Each repeat boss drop grants one free base roll.")
	var note := I18n.t("Compare before replacing. The cost is paid on rolling.")
	if _book.loan:
		hint = I18n.t("Practice uses no dust or free rolls.")
		note = I18n.t("Clears on leaving practice.")
	elif _confirm:
		hint = I18n.t("Confirm to pay now. Keeping the old roll gives no refund.")
		note = I18n.t("Change a lock or go back to cancel.")
	elif _roll.disabled:
		note = I18n.t("Not enough stardust. Extra copies at max rank give dust.")
	_label(24,428,414,hint,14,RED if _confirm else DIM)
	_label(24,454,414,note,14,RED if _roll.disabled else DIM)
