class_name ConstellationUI
extends Control
## 已学技能按装备加级后的实战等级试算。未学技能仍预览原始 1 级。
## 技能窗口里的星盘。城镇免费调整，训练场借用全部星点；战斗时只在原技能提示里显示已选的改型。
const GOLD := Color("f1c784")
const PALE := Color("fff1d1")
const DIM := Color("bdb7cd")
const SEA := Color("86eddd")
const RED := Color("ffac96")
const LINE := Color("76604e")
const PANEL := Color("1c192c")
var chart := StarChart.new()
var host: Game
var p: Player
var book: StarBook
var selected := "echo"
var skill := ""
var _choices := []
var _tiles: Array[Button] = []
var _action: Button
var _refund: Button
var _reset: Button
var _close: Button
var _summary: Button
var _special: Button
var _chest: Button
var _gems := JewelPanel.new()
var _bond := BondPanel.new()
var _link: Button
var _seals: Array[Button] = []
var _explain: Label
var _context: Label
var _confirm := false
var _pause_at := 0
var _room := 0
var _dirty := false
var _route := []
var _remove := []
var _plan := {}
var _sample := ""
var _preview := ""
var _tip := ""
var _error := ""

func _init() -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(chart)
	chart.position = Vector2(58,106)
	chart.size = Vector2(684,553)
	chart.picked.connect(_chart_pick)
	_chest = _button(Rect2(75,120,134,36),_toggle_case)
	_chest.add_theme_font_size_override("font_size",16)
	_gems.position = Vector2(759,104)
	_gems.size = Vector2(463,557)
	_gems.picked.connect(_sync)
	_gems.edited.connect(_on_jewel)
	add_child(_gems)
	_reset = _button(Rect2(934,56,151,35),_ask_reset)
	_close = _button(Rect2(1094,56,119,35),close)
	_summary = _button(Rect2(74,612,124,34),_select.bind(ConstellationDB.CENTER))
	_special = _button(Rect2(563,612,160,34),_open_special)
	for i in ConstellationDB.data.get("special",[]).size():
		var id: String = ConstellationDB.data.special[i].id
		var seal := _button(Rect2(788+i*83,202,79,42),_select.bind(id))
		seal.add_theme_font_size_override("font_size",13)
		seal.clip_text = true
		_seals.append(seal)
	_action = _button(Rect2(788,588,412,46),_activate)
	QuestTrim.primary(_action)
	_refund = _button(Rect2(788,588,133,46),_return_stars)
	_explain = _label(Rect2(789,200,408,56),16,PALE)
	_context = _label(Rect2(789,476,407,78),15,DIM)
	for i in 4:
		var tile := _button(Rect2(788+(i%2)*210,262+(i/2)*57,202,49),_pick.bind(i))
		tile.add_theme_font_size_override("font_size",14)
		tile.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		tile.expand_icon = true
		tile.add_theme_constant_override("icon_max_width",30)
		_tiles.append(tile)
	_link = _button(Rect2(559,120,164,36),_toggle_bond)
	_link.add_theme_font_size_override("font_size",15)
	_bond.position = _gems.position
	_bond.size = _gems.size
	_bond.closed.connect(_toggle_bond)
	add_child(_bond)

func _button(rect: Rect2, callback: Callable) -> Button:
	var b := UiKit.button("")
	WardrobeTrim.button(b)
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(callback)
	add_child(b)
	return b

func _label(rect: Rect2, px: int, ink: Color) -> Label:
	var label := UiKit.label("",ink,px)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.position = rect.position
	label.size = rect.size
	label.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(label)
	return label

func open(game: Game) -> void:
	if game == null or game.transitioning or game.place is Dungeon or get_tree().paused:
		return
	host = game
	p = game.player
	book = p.stars
	chart.player = p
	_choices = ConstellationDB.skills(p.class_id)
	if _choices.is_empty() or StarMotion.rules().is_empty():
		return
	_pause_at = Engine.get_physics_frames()
	_room = host.place.room.get_instance_id() if host.place is TrainingGround else 0
	_dirty = false
	show()
	_bond.hide()
	get_tree().paused = true
	_select(selected if selected in ConstellationDB.stars else "echo")

func close() -> void:
	if not visible:
		return
	hide()
	get_tree().paused = false
	if host.place is TrainingGround:
		var hall := host.place as TrainingGround
		hall.resume_round(_room,Engine.get_physics_frames()-_pause_at)
		if _dirty:
			hall.restart()

func _exit_tree() -> void:
	if visible:
		get_tree().paused = false

func _input(event: InputEvent) -> void:
	if not visible or event is InputEventMouse:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_skills"):
		if _bond.visible:
			_toggle_bond()
		elif _gems.visible and _gems.workshop.visible:
			_gems.workshop.leave()
		elif _gems.visible:
			_toggle_case()
		elif _confirm:
			_confirm = false
			_sync()
		else:
			close()
	elif event.is_action_pressed("switch_language"):
		I18n.next_locale()
	get_viewport().set_input_as_handled()

func retranslate() -> void:
	if visible:
		_sync()

func _open_special() -> void:
	_select(ConstellationDB.data.special[0].id)

func _chart_pick(id: String) -> void:
	if _gems.visible and id != ConstellationDB.CENTER:
		_gems.select_socket(JewelDB.socket_of(id))
	else:
		_select(id)

func _toggle_case() -> void:
	_bond.hide()
	if _gems.visible:
		_select(selected)
	else:
		_confirm = false
		_gems.open(p,selected)
		_sync()

func _toggle_bond() -> void:
	_bond.visible = not _bond.visible
	_sync()

func _sync_bond() -> void:
	_bond.sync(book,_gems)
	_link.visible = _gems.visible or not _bond.current.is_empty()
	_link.text = _bond.caption()
	_link.tooltip_text = I18n.t("Jewel bond")
	if not _bond.bond.is_empty():
		_link.tooltip_text += "\n"+BondText.effect(_bond.bond)+"\n"+BondText.hint(_bond.bond,book.bindings.size())
	_link.add_theme_color_override("font_color",BondText.COLORS.get(_bond.bond.get("kind",""),GOLD))
	chart.bond = _bond.bond
	chart.trial = _bond.preview != ""
	chart.queue_redraw()

func _on_jewel() -> void:
	_dirty = true
	_sync()

func _select(id: String) -> void:
	_bond.hide()
	_gems.hide()
	_confirm = false
	selected = id
	if _choices.is_empty():
		return
	var form: String = ConstellationDB.stars.get(id,{}).get("form","")
	skill = book.bindings.get(form,skill if skill in _choices else _choices[0])
	_sync()

func _pick(index: int) -> void:
	skill = _choices[index]
	_confirm = false
	_sync()

func _ask_reset() -> void:
	if _confirm:
		book.reset()
		_dirty = true
		_confirm = false
	else:
		_confirm = true
	_sync()

func _return_stars() -> void:
	if book.refund(selected):
		_dirty = true
	_select(selected)

func _activate() -> void:
	if selected == ConstellationDB.CENTER:
		_select("echo")
		return
	var form: String = ConstellationDB.stars[selected].get("form","")
	if not book.lit.has(selected):
		if not book.light(selected,p.level):
			return
		_dirty = true
	elif form == "":
		_return_stars()
		return
	if form != "":
		var target := "" if book.bindings.get(form) == skill else skill
		_dirty = book.assign(form,target,p.class_id) or _dirty
	_confirm = false
	_sync()

func _sync() -> void:
	var chest := _gems.visible
	_chest.text = I18n.t("Back to stars" if chest else "Jewel case")
	_chest.disabled = JewelDB.catalog.is_empty()
	_chest.add_theme_color_override("font_color",GOLD if chest else SEA)
	chart.socket_root = _gems.root if chest else ""
	chart.sync(book,"" if chest else selected)
	_action.visible = not chest
	_explain.visible = not chest
	_context.visible = not chest
	_close.text = I18n.t("Back to skills")
	_summary.text = I18n.t("Total effects")
	_reset.disabled = chest or book.lit.is_empty()
	_reset.text = I18n.t("Confirm refund" if _confirm else "Refund all")
	_reset.add_theme_color_override("font_color",RED if _confirm else GOLD)
	_route = book.path(selected)
	_remove = book.lost(selected)
	var star: Dictionary = ConstellationDB.stars.get(selected,{})
	var form: String = star.get("form","")
	var active := book.lit.has(selected)
	var price := book.cost(_route)
	var remain := book.left(p.level)
	_error = ""
	_context.text = ""
	_explain.text = ""
	_sample = ""
	_preview = ""
	_tip = ""
	var projected := book.preview_copy()
	var total := p.stat_bonuses.duplicate()
	var original := book.stats()
	for key: String in original:
		total[key] = total.get(key,0)-original[key]
	for id: String in _route:
		projected.lit[id] = true
	StarBook._sum(total,projected.stats())
	_plan = projected.mods(total)
	var special := star.has("rule")
	var count := 0
	for i in _seals.size():
		var entry: Dictionary = ConstellationDB.data.special[i]
		var lit := book.lit.has(entry.id)
		count += int(lit)
		var tab := _seals[i]
		tab.visible = special and not chest
		tab.text = I18n.t(entry.name)
		if tab.get_theme_font("font").get_string_size(tab.text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x > 65:
			tab.add_theme_font_size_override("font_size",10)
		else:
			tab.add_theme_font_size_override("font_size",13)
		tab.add_theme_color_override("font_color",SEA if selected == entry.id else GOLD if lit else DIM)
	_special.text = I18n.t("Special stars")+"   %d / %d"%[count,_seals.size()]
	_special.add_theme_color_override("font_color",GOLD if count else SEA)
	_explain.position.y = 263 if special else 200
	_explain.size.y = 96 if special else 56
	for i in _tiles.size():
		var button := _tiles[i]
		button.visible = form != "" and not chest
		if not button.visible:
			continue
		var def := SkillDB.skill(_choices[i])
		var current := book.form_for(def.id)
		button.text = I18n.t(def.display_name)
		if current != "":
			button.text += "  ◆"
		button.icon = RealmArt.skill_icon(def.id,def.icon)
		button.add_theme_color_override("font_color",SEA if skill == def.id else PALE if p.skills.is_learned(def.id) else DIM)
		button.modulate = Color.WHITE if skill == def.id else Color("b8b4c4")
	_refund.visible = form != "" and active and not chest
	if chest:
		_gems.sync()
		_sync_bond()
		queue_redraw()
		return
	_sync_bond()
	_action.position.x = 931 if _refund.visible else 788
	_action.size.x = 269 if _refund.visible else 412
	_action.disabled = remain < price
	_refund.text = I18n.f("Refund %d",[book.cost(_remove)])
	if selected == ConstellationDB.CENTER:
		_explain.text = I18n.t("Each special star works automatically. Support and conversion effects apply to bound skills.")
		_action.text = I18n.t("View strike forms")
	else:
		_action.text = _refund.text if active else I18n.f("Light path  ·  %d",[price])
		if form != "":
			_form_info(form,active,price,projected)
		elif special:
			_special_info(star,projected.rule(selected))
		else:
			_passive_info(star,total)
		if _action.disabled:
			_error = I18n.f("Need %d more points",[price-remain])
		elif active and _remove.size() > 1:
			_error = I18n.f("Refund disconnects %d other stars",[_remove.size()-1])
	queue_redraw()

func _form_info(form: String, active: bool, price: int, projected: StarBook) -> void:
	var def := SkillDB.skill(skill)
	var learned := p.skills.is_learned(skill)
	var other := book.form_for(skill)
	var replacing: String = book.bindings.get(form,"")
	_explain.text = StarText.form_text(form,def,p,_plan)
	_sample = I18n.t(def.display_name)+"   ·   "+("Lv.%d" % p.skills.effective_rank(skill) if learned else I18n.t("Lv.1 preview"))
	projected.assign(form,skill,p.class_id)
	_preview = StarText.preview(p,def,form,_plan,projected)
	if not active:
		_action.text = I18n.f("Light and bind  ·  %d" if learned else "Light and preset  ·  %d",[price])
	elif other == form:
		_action.text = I18n.t("Unbind skill")
	else:
		_action.text = I18n.t("Bind skill" if learned else "Preset skill")
	var legend := StarText.legend(p,def,projected)
	if legend != "":
		_sample += "   ·   "+legend
	var effects := StarText.mods(_plan,p)
	var notes := PackedStringArray()
	if not effects.is_empty():
		notes.append("    ".join(effects))
	if not learned:
		notes.append(I18n.f("Preset only. Learn this skill at Lv.%d or later.",[def.req_level]))
	if other != "" and other != form:
		notes.append(I18n.f("Replaces %s on this skill.",[I18n.t(ConstellationDB.stars[other].name)]))
	if replacing != "" and replacing != skill:
		notes.append(I18n.f("Releases %s.",[I18n.t(SkillDB.skill(replacing).display_name)]))
	if notes.is_empty():
		notes.append(I18n.t("Link support stars to add damage or shock to each hit."))
	_context.text = "\n".join(notes)
	_tip = I18n.t("Original ailments and roots take priority.") if _plan.has("afflict") else I18n.t("Attack ratios before defense. Resource costs stay the same.")

	if not book.rule("blood").is_empty():
		_tip = I18n.f("Cost with Blood pact  ·  %d HP",[ceili(p.mana_price(def)*book.rule("blood").percent/100.0) + PactAffixes.life(p.stat_bonuses,def,p.max_hp)])

## 展示实际职业能用的技能与当前属性的换算，不为预览触发任何装备效果。
func _special_info(star: Dictionary, rule: Dictionary) -> void:
	match star.id:
		"blood":
			_explain.text = I18n.f("Bound skills cost HP instead of MP. Pay %d%% of the final MP cost, rounded up.",[int(rule.percent)])
			_context.text = I18n.t("Keep at least 1 HP. No MP refund from commands. Other resources and cooldowns still apply.")
			var def := SkillDB.skill(skill if book.form_for(skill) != "" or book.bindings.is_empty() else book.bindings.values()[0])
			var cost := p.mana_price(def)
			_sample = I18n.f("Cost preview  ·  %s",[I18n.t(def.display_name)])
			_preview = "%d MP    →    %d HP" % [cost,ceili(cost*rule.percent/100.0)]
		"ward":
			_explain.text = I18n.f("%d%% of excess healing becomes a physical shield for %d s, capped at %d%% of max HP.",[int(rule.percent),int(rule.seconds),int(rule.cap)])
			_context.text = I18n.t("Works with potions, skills, gear and life steal. Excludes passive regeneration and never overwrites another physical shield.")
			if rule.has("magic"):
				_explain.text = I18n.f("%d%% of excess healing becomes a magic shield for %d s, capped at %d%% of max HP.",[int(rule.percent),int(rule.seconds),int(rule.cap)])
				_context.text = I18n.t("Excludes passive regeneration. Never overwrites other magic shields.")
			_sample = I18n.t("Shield cap at current max HP")
			_preview = "%d HP    →    %d" % [p.max_hp,floori(p.max_hp*rule.cap/100.0)]
		"wound":
			_explain.text = I18n.f("On a direct skill critical, turn the bonus into bleed dealing %d%% of that bonus over %d s.",[int(rule.percent),int(rule.seconds)])
			_context.text = I18n.t("Each hit adds a separate bleed. The base hit stays immediate. Keep the original crit if the bleed fails.")
			if not book.legend("gore").is_empty():
				_error = I18n.t("No critical hits with Hemlock garnet. This star cannot trigger.")
			_sample = I18n.t("Example  ·  100 bonus crit damage")
			_preview = I18n.f("%d bleed damage",[int(rule.percent)])
		"drift":
			_explain.text = I18n.f("Move stationary fields to your feet. They follow you at %d%% power and keep their tick rate and duration.",[int(rule.percent)])
			_context.text = I18n.t("Close in to keep enemies inside the field. Existing mobile fields, summons and extra equipment waves are unchanged.")
			if rule.has("cadence"):
				_explain.text = I18n.f("Fields follow you at %d%% power. Time between hits falls to %d%%.",[int(rule.percent),int(rule.cadence)])
			_sample = I18n.t("Fields for this class")
			var names := PackedStringArray()
			for id: String in rule.skills:
				var field := SkillDB.skill(id)
				if field.open_to(p.class_id):
					names.append(I18n.t(field.display_name))
			_preview = "   ·   ".join(names)
		"relay":
			_explain.text = I18n.f("When you kill a foe you rooted, root up to %d nearby enemies for %s s.",[int(rule.targets),I18n.num(rule.time_ms/1000.0,1)])
			_context.text = I18n.t("Nearest first. Skips shields and existing control. Resistances apply and a spread root cannot spread again.")
			_sample = I18n.t("Spread radius")
			_preview = I18n.f("%d px   ·   %s",[int(rule.radius),I18n.t(ConstellationDB.stars.bind.name)])
	var path := PackedStringArray()
	for id: String in _route:
		path.append(I18n.t(ConstellationDB.stars[id].name))
	_tip = I18n.t("Applies without binding to a skill.") if path.is_empty() else I18n.f("Path  ·  %s",[" → ".join(path)])

func _passive_info(star: Dictionary, total: Dictionary) -> void:
	if star.has("stats"):
		_explain.text = "     ".join(StarText.stats(star.stats))
		_context.text = I18n.t("Stacks with equipment, traits and buffs. Changing a skill binding keeps these stats.")
	elif star.has("mods"):
		_explain.text = "     ".join(StarText.mods(star.mods,p))
		_context.text = I18n.t("Support applies to every bound skill. Natural ailments and roots take priority over shock.")
	else:
		var rule: Dictionary = star.convert
		_explain.text = I18n.f("%s  ·  every %d",[StarText.source(rule),int(rule.step)])+"\n"+I18n.f(StarText.TERMS[rule["yield"]],[int(rule.amount)])+"    "+I18n.f("Limit %d",[int(rule.max)])
		_context.text = I18n.t("At cast time, convert the combined bonuses from stars, equipment and buffs. The original stats remain.")
		_tip = I18n.t("Conversion")+"   "+I18n.f(StarText.TERMS[rule["yield"]],[StarBook.amount(rule,total)])

func _plate(rect: Rect2, ink: Color, edge: Color) -> void:
	var outline := BattleTrim.bevel(rect,9)
	draw_colored_polygon(outline,ink)
	BattleTrim.line(self,outline,edge,1.35)

func _text(x: float,y: float,w: float,h: float,s: String,px: int,ink: Color,align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	BattleTrim.text(self,Rect2(x,y,w,h),s,px,ink,align)

func _draw() -> void:
	if book == null:
		return
	draw_rect(Rect2(Vector2.ZERO,size),Color("080612d4"))
	_plate(Rect2(35,35,1210,650),Color("171420"),GOLD)
	_plate(Rect2(40,40,1200,640),Color("191827"),LINE)
	_plate(Rect2(56,104,688,557),StarChart.SKY,LINE)
	_plate(Rect2(759,104,463,557),PANEL,LINE)
	_text(63,49,184,42,I18n.t("Constellations"),25,GOLD)
	_text(255,52,169,37,p.class_title()+"   Lv.%d"%p.level,16,PALE)
	var points := I18n.f("Star points  %d / %d",[book.left(p.level),ConstellationDB.budget(p.level,book.loan)])
	_text(417,50,204,42,points,20,SEA,HORIZONTAL_ALIGNMENT_RIGHT)
	var next := ConstellationDB.next_level(p.level)
	var source := I18n.f("Next point at Lv.%d",[next]) if next > 0 else I18n.t("All points earned")
	if book.loan:
		source = I18n.t("Practice loan  ·  Reverts on exit")
	_text(640,53,277,35,source,15,DIM)
	if _gems.visible:
		return
	var center := selected == ConstellationDB.CENTER
	var star: Dictionary = ConstellationDB.stars.get(selected,{})
	var tone: Color = star.get("tone",GOLD)
	var active := book.lit.has(selected)
	var kind := "Special star" if star.has("rule") else "Skill form" if star.has("form") else "Conversion" if star.has("convert") else "Support star" if star.has("mods") else "Attribute star"
	var title := I18n.t("Total effects") if center else I18n.t(star.name)
	_text(789,120,268,30,I18n.t("Constellations" if center else kind),15,tone)
	_text(789,149,340,39,title,27,PALE)
	if not center:
		var state := I18n.t("Lit") if active else I18n.f("Path cost  %d",[book.cost(_route)])
		_text(1050,121,149,27,state,15,GOLD if active else DIM,HORIZONTAL_ALIGNMENT_RIGHT)
	if star.has("form") or star.has("rule"):
		for i in _seals.size():
			if star.has("rule") and selected == ConstellationDB.data.special[i].id:
				BattleTrim.line(self,BattleTrim.bevel(_seals[i].get_rect().grow(2),6),SEA,2)
		for i in _tiles.size():
			if _tiles[i].visible and skill == _choices[i]:
				BattleTrim.line(self,BattleTrim.bevel(_tiles[i].get_rect().grow(3),6),SEA,2)
		_plate(Rect2(787,385,413,78),StarChart.SKY,Color(tone,0.55))
		_text(799,391,390,25,_sample,14,DIM,HORIZONTAL_ALIGNMENT_CENTER)
		_text(797,418,393,36,_preview,21,SEA,HORIZONTAL_ALIGNMENT_CENTER)
	elif center:
		_draw_total()
	else:
		_draw_path()
	if _error != "" or _confirm:
		var warn := I18n.t("Refund every star and remove all bindings?") if _confirm else _error
		_text(789,551,411,27,warn,14,RED)
	else:
		_text(789,551,411,27,_tip,14,SEA)

func _draw_path() -> void:
	var active := book.lit.has(selected)
	var keys := _remove if active else _route
	var label := I18n.t("Refund preview" if active else "Path preview")
	_text(789,256,409,32,label,16,GOLD)
	var y := 296
	for i in mini(keys.size(),4):
		var node: Dictionary = ConstellationDB.stars[keys[i]]
		var details := "   ".join(StarText.stats(node.stats)) if node.has("stats") else "   ".join(StarText.mods(node.mods,p)) if node.has("mods") else I18n.t("Special star" if node.has("rule") else "Skill form" if node.has("form") else "Conversion")
		_text(791,y,150,31,I18n.t(node.name),15,node.tone)
		_text(950,y,247,31,details,14,PALE,HORIZONTAL_ALIGNMENT_RIGHT)
		draw_line(Vector2(789,y+32),Vector2(1197,y+32),Color("514356"))
		y += 38
	if keys.size() > 4:
		_text(789,442,410,25,I18n.f("And %d more",[keys.size()-4]),13,DIM)

func _draw_total() -> void:
	var active := PackedStringArray()
	for entry: Dictionary in ConstellationDB.data.special:
		if book.lit.has(entry.id):
			active.append(I18n.t(entry.name))
	if not active.is_empty() and not _confirm:
		_text(789,551,412,27,I18n.f("Active  ·  %s",["  ·  ".join(active)]),13,SEA)
	var y := 265
	var all := StarText.stats(book.stats())
	all.append_array(StarText.mods(_plan,p))
	if all.is_empty():
		_text(789,y,405,36,I18n.t("Select a star on the left to preview its path."),16,GOLD)
	for i in all.size():
		_text(789+208*(i%2),y+21*(i/2),201,21,all[i],14,SEA if i >= book.stats().size() else PALE)
	for i in ConstellationDB.FORMS.size():
		var id: String = ConstellationDB.FORMS[i]
		var link: String = book.bindings.get(id,"")
		var name := I18n.t(SkillDB.skill(link).display_name) if link != "" else "—"
		_text(789,488+i*26,179,25,I18n.t(ConstellationDB.stars[id].name),15,GOLD)
		_text(988,488+i*26,208,25,name,15,SEA,HORIZONTAL_ALIGNMENT_RIGHT)
