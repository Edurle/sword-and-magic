class_name QuestTrim
extends RefCounted
## 榆渡城的对话和手册。只读取任务状态，目标和物品奖励沿用日志的计数与格式。
## 店主和柜台共用美术，其他人用所在街区与人物的原立绘。都没有时仍然能看见姓名、地名和委托。

const GOLD := BattleTrim.GOLD
const LIGHT := BattleTrim.BRIGHT
const TEXT := WardrobeTrim.TEXT
const MUTED := CounterTrim.MUTED
const GREEN := CounterTrim.SAGE
const ROW := 42.0
const TALK_SIZE := Vector2(CounterTrim.WIDTH, 464)
const BOOK_SIZE := Vector2(736, 488)

class Speaker extends Control:
	var banner: AtlasTexture
	var scenery: AtlasTexture
	var portrait: AtlasTexture
	var person := ""
	var place := ""

	func _init() -> void:
		custom_minimum_size.y = 98
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func show_person(npc: Prop, title: String) -> void:
		person = title
		var district := TownDB.npc_place(npc.npc)
		place = I18n.t(district.display_name) if district != null else ""
		banner = RealmArt.crop(RealmArt.find("counters", npc.shop)) if npc.is_keeper() else null
		scenery = null
		portrait = null
		if banner == null:
			portrait = RealmArt.crop(RealmArt.find("props", npc.label))
			if district != null:
				scenery = RealmArt.crop(RealmArt.find("town", district.id))
		queue_redraw()

	func _draw() -> void:
		if size.x < 20 or size.y < 20:
			return
		var rect := Rect2(Vector2.ZERO, size)
		var rim := BattleTrim.bevel(rect, 8)
		draw_colored_polygon(rim, Color("1f1825"))
		if banner != null:
			BattleTrim.picture(self, banner, rect, rim)
		else:
			if scenery != null:
				var h := size.x * scenery.get_height() / scenery.get_width()
				BattleTrim.picture(self, scenery, Rect2(0, -h * 0.16, size.x, h), rim, Color("c2ac9e"))
				var shades := PackedColorArray()
				for p in rim:
					shades.append(Color("1a1623", clampf(1.15 - 1.38 * p.x / size.x, 0.07, 0.94)))
				draw_polygon(rim, shades)
			var mid := Vector2(size.x * 0.74, size.y * 0.5)
			for r in [42, 46]:
				draw_arc(mid, r, 0, TAU, 80, QuestTrim.GOLD, 1.0, true)
			UiKit.draw_compass(self, mid, 36, QuestTrim.LIGHT)
			if portrait != null:
				var crop := portrait.region
				crop.size.y = minf(crop.size.y, crop.size.x * 0.65)
				var w := size.y * crop.size.x / crop.size.y
				draw_texture_rect_region(portrait.atlas, Rect2(mid.x - w / 2, 0, w, size.y), crop)
		BattleTrim.line(self, rim, Color("b48251"))
		BattleTrim.text(self, Rect2(19, 11, 234, 39), person, 25, QuestTrim.LIGHT, HORIZONTAL_ALIGNMENT_LEFT)
		draw_line(Vector2(19, 54), Vector2(166, 54), QuestTrim.GOLD, 1.0)
		UiKit.draw_compass(self, Vector2(168, 54), 5, QuestTrim.LIGHT)
		UiKit.draw_compass(self, Vector2(25, 73), 6, QuestTrim.GOLD)
		BattleTrim.text(self, Rect2(38, 59, 210, 27), place, 15, QuestTrim.TEXT, HORIZONTAL_ALIGNMENT_LEFT)

## 清单行共用徽记和状态色。手册较窄，把地点、种类放在第二行。
static func row(c: Control, title: String, note: String, right: String, tint: Color, sub: Color, state: Color, selected: bool, over: bool) -> void:
	var w := c.size.x
	var h := c.size.y
	var side := w > 355
	var edge := BattleTrim.bevel(Rect2(1, 1, w - 2, h - 2), 6)
	c.draw_colored_polygon(edge, Color("493338") if selected else (Color("363040") if over else Color("252333")))
	BattleTrim.line(c, edge, GOLD if selected else Color("665244" if over else "423747"))
	var pin := Vector2(20, h / 2)
	c.draw_colored_polygon(PackedVector2Array([pin + Vector2(0,-11), pin + Vector2(9,0), pin + Vector2(0,11), pin + Vector2(-9,0)]), Color("171522"))
	UiKit.draw_compass(c, pin, 9 if selected else 6, tint)
	if selected:
		UiKit.draw_compass(c, pin, 4, LIGHT)
	var span := 0.0 if right.is_empty() else (137.0 if side else 69.0)
	var line := side or note == ""
	var start := 35.0
	if side:
		BattleTrim.text(c, Rect2(start, 0, 109, h), note, 14, tint, HORIZONTAL_ALIGNMENT_LEFT)
		c.draw_line(Vector2(151, 11), Vector2(151, h - 11), WardrobeTrim.EDGE)
		start = 164
	elif not line:
		BattleTrim.text(c, Rect2(start, 21, w - start - 10, 18), note, 12, sub, HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(c, Rect2(start, 0, w - start - span - 14, h if line else 25), title, 17 if side else 15, LIGHT if selected else TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	if right != "":
		BattleTrim.text(c, Rect2(w - span - 14, 0, span, h if line else 25), right, 14, state, HORIZONTAL_ALIGNMENT_RIGHT)

static func scroll_box(parent: Container, child: VBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	CounterTrim.scrollbar(scroll)
	parent.add_child(scroll)
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	child.size_flags_vertical = Control.SIZE_EXPAND_FILL
	child.add_theme_constant_override("separation", 6)
	scroll.add_child(child)

static func primary(b: Button) -> void:
	WardrobeTrim.button(b)
	b.custom_minimum_size = Vector2(134, 34)
	for key: String in ["normal", "hover", "pressed"]:
		var face := b.get_theme_stylebox(key) as StyleBoxFlat
		face.bg_color = Color("884630") if key == "normal" else (Color("ac6037") if key == "hover" else Color("603039"))
		face.border_color = GOLD if key == "normal" else LIGHT
		face.border_width_bottom = 2
	b.add_theme_color_override("font_color", LIGHT)
	b.add_theme_font_size_override("font_size", 16)

static func _line(box: Container, value: String, color: Color, px := 14) -> Label:
	var label := UiKit.label(value, color, px, box)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

## 一条目标的实际进度，下沿细线只画进度，不取代文字计数。
static func goal(box: Container, g: QuestGoal, now: int) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	box.add_child(line)
	var tint := GREEN if now >= g.need() else LIGHT
	if g.type == QuestGoal.Type.COLLECT:
		line.add_child(_icon(g.id))
	var title := _line(line, g.text(), tint if now >= g.need() else TEXT, 15)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.label("%d / %d" % [now, g.need()], tint, 15, line)
	var meter := ColorRect.new()
	meter.custom_minimum_size.y = 3
	meter.color = Color("4c3f44")
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(meter)
	var fill := ColorRect.new()
	fill.color = tint
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.anchor_right = clampf(float(now) / g.need(), 0.0, 1.0)
	fill.anchor_bottom = 1.0
	meter.add_child(fill)

static func _icon(id: String) -> TextureRect:
	var icon := WardrobeTrim.badge_box(id)
	var def := ItemDB.item(id)
	if def != null:
		icon.texture = RealmArt.item_icon(def)
		icon.visible = icon.texture != null
	return icon

static func _reward(box: Container, label: String, key: String, tone: Color) -> void:
	var chip := PanelContainer.new()
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("171521")
	bg.border_color = Color(tone, 0.33)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(4)
	bg.corner_detail = 1
	bg.set_content_margin_all(2)
	bg.content_margin_left = 9
	bg.content_margin_right = 9
	chip.add_theme_stylebox_override("panel", bg)
	box.add_child(chip)
	var row_box := HBoxContainer.new()
	chip.add_child(row_box)
	row_box.custom_minimum_size.y = 25
	if key == "gold":
		row_box.add_child(WardrobeTrim.badge_box("_coins"))
	elif key.begins_with("item:"):
		row_box.add_child(_icon(key.trim_prefix("item:")))
	UiKit.label(label, tone, 14, row_box).vertical_alignment = VERTICAL_ALIGNMENT_CENTER

static func rewards(box: Container, data: Dictionary, advance: String, claimed: bool) -> void:
	var lines := QuestDB.reward_lines(data, false, advance)
	if lines.is_empty():
		return
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 7)
	flow.add_theme_constant_override("v_separation", 4)
	box.add_child(flow)
	var label := UiKit.label(I18n.t("Collected") if claimed else I18n.t("Rewards"), GOLD, 14, flow)
	label.custom_minimum_size = Vector2(44, 29)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var at := 0
	for key: String in ["exp", "gold", "qp"]:
		if int(data.get(key, 0)) > 0:
			var color := Color("a8d5ff") if key == "exp" else (LIGHT if key == "gold" else Color("d3baff"))
			_reward(flow, lines[at], key, color)
			at += 1
	if JobDB.def(advance) != null:
		_reward(flow, lines[at], "advance", GREEN)
		at += 1
	for item: Dictionary in data.get("items", []):
		_reward(flow, lines[at], "item:" + str(item.id), TEXT)
		at += 1

## 没配台词（包括等级豁免）退回任务原文。跨区委托，接待人和委托人分开说话。
static func speech(q: QuestDef, npc: Prop, player: Player) -> String:
	var log := player.quests
	var key := "offer"
	if log.waives_goals(q, player):
		return I18n.t("Level exemption · No objectives or items required")
	if log.is_ready(q, player):
		key = "ready"
	elif log.active.has(q.id):
		key = "receiver" if npc.npc != q.giver else "active"
	if key != "ready" and q.id == "trail_report" and npc.npc == q.giver and log.progress_of(q, 0, player) > 0:
		key = "found"
	var lines := RealmArt.find("quest_lines", q.id)
	return I18n.t(str(lines.get(key, q.desc)))

static func points_text(ach: AchievementDef) -> String:
	return I18n.n("+%d point", "+%d points", ach.points, [ach.points])

static func detail(box: VBoxContainer, player: Player, quest: QuestDef, ach: AchievementDef, npc: Prop, history: bool) -> void:
	var log := player.quests
	if ach != null:
		var got := log.achieved.has(ach.id)
		_line(box, I18n.t(ach.display_name), LIGHT, 20)
		_line(box, I18n.t(ach.category) if ach.category != "" else I18n.t("Achievement"), MUTED)
		_line(box, I18n.t(ach.desc), TEXT, 15)
		if got:
			_line(box, I18n.t("Completed"), GREEN)
		else:
			goal(box, ach.goal, log.achievement_progress(ach, player))
		_line(box, points_text(ach), GOLD, 15)
		rewards(box, ach.rewards, "", got)
		return
	var past := log.waives_goals(quest, player)
	if npc != null:
		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 33)
		margin.add_theme_constant_override("margin_right", 10)
		box.add_child(margin)
		margin.draw.connect(_quotation.bind(margin))
		var quote := _line(margin, speech(quest, npc, player), TEXT, 17)
		quote.custom_minimum_size.y = 62
		quote.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		quote.add_theme_constant_override("line_spacing", 1)
	else:
		_line(box, I18n.t(quest.display_name), LIGHT, 20)
		var origin := I18n.t(QuestDef.KIND_TEXTS[quest.kind])
		if quest.giver != "":
			origin += "  ·  " + TownDB.npc_where(quest.giver)
		_line(box, origin, MUTED)
		_line(box, I18n.t(quest.desc), TEXT, 15)
	if history:
		_line(box, I18n.t("Completed") + "  × %d" % log.times_done(quest.id), GREEN, 16)
	elif past:
		if npc == null:
			_line(box, I18n.t("Level exemption · No objectives or items required"), GREEN)
	else:
		var due := PackedStringArray()
		for i in quest.goals.size():
			var g := quest.goals[i]
			goal(box, g, log.progress_of(quest, i, player))
			if g.type == QuestGoal.Type.COLLECT and not g.keep:
				due.append("%s × %d" % [g.target(), g.count])
		if not due.is_empty():
			_line(box, I18n.t("Items due") + "   " + "  ·  ".join(due), CounterTrim.AMBER)
	if not history:
		if quest.auto:
			_line(box, I18n.t("Settled automatically"), MUTED)
		elif quest.turn_in != "":
			var returning := npc == null or quest.turn_in != npc.npc
			var remind := not log.is_ready(quest, player) and quest.advance == "" and quest.goals.size() == 1
			if returning or (remind and quest.goals[0].type != QuestGoal.Type.COLLECT):
				_line(box, I18n.f("Report to %s", [TownDB.npc_where(quest.turn_in)]), GREEN)
		if quest.advance != "":
			_line(box, I18n.t("Choose your path at hand-in."), CounterTrim.AMBER)
	if npc != null:
		var gap := Control.new()
		gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gap.draw.connect(_flourish.bind(gap))
		box.add_child(gap)
	rewards(box, quest.rewards, "" if history else quest.advance, history)

## 简短的委托保留和长委托相同的结算位置，留白处画一道罗盘花纹。
static func _flourish(c: Control) -> void:
	if c.size.y < 36:
		return
	var center := (c.size / 2).round()
	UiKit.draw_compass(c, center, 12, Color(GOLD, 0.62))
	UiKit.draw_compass(c, center, 6, LIGHT)
	for sign_x in [-1, 1]:
		var v := Vector2(sign_x, 0)
		c.draw_line(center + v * 14, center + v * 116, Color(GOLD, 0.4), 1)
		UiKit.draw_compass(c, center + v * 85, 4, Color(GOLD, 0.8))

## 左边的双引号用两枚金色的笔触画，避免不同语言的引号基线不一样。
static func _quotation(c: Control) -> void:
	var v := c.size.y / 2 - 6
	for x in [8, 17]:
		var p := Vector2(x, v)
		c.draw_circle(p, 3.25, GOLD)
		c.draw_polyline(PackedVector2Array([p + Vector2(-2,0), p + Vector2(-1,-5), p + Vector2(3,-9)]), GOLD, 2, true)

## 城镇交付时用一块不接鼠标的小牌子收拢本次报酬、升级和解锁。金额按余额差额显示。
class Receipt extends PanelContainer:
	var title: Label
	var gains: Label
	var extra: Label
	var left := 0.0
	var before_level := 0
	var before_gold := 0
	var before_qp := 0
	var before_sp := 0
	var unlocks := PackedStringArray()

	func _init() -> void:
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_theme_stylebox_override("panel", BattleTrim.empty_panel(14, 9, 14, 9))
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 4)
		add_child(box)
		title = UiKit.label("", QuestTrim.LIGHT, 17, box)
		gains = UiKit.label("", QuestTrim.TEXT, 15, box)
		extra = UiKit.label("", QuestTrim.GREEN, 14, box)
		for line: Label in [title, gains, extra]:
			line.custom_minimum_size.x = 382
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if size.x < 32 or size.y < 20:
			return
		var rim := BattleTrim.bevel(Rect2(Vector2.ZERO, size), 10)
		draw_colored_polygon(rim, Color("221d2bf5"))
		BattleTrim.line(self, rim, QuestTrim.GOLD, 1.5)
		for x in [0.0, size.x]:
			UiKit.draw_compass(self, Vector2(x, size.y / 2), 6.0, QuestTrim.LIGHT)

	func begin(p: Player) -> void:
		unlocks.clear()
		before_level = p.level
		before_gold = p.inventory.gold
		before_qp = p.traits.qp_total
		before_sp = p.skills.sp_total
		hide()

	func finish(p: Player, quest: QuestDef, talk_left: bool) -> void:
		var earned := quest.rewards.duplicate()
		earned.gold = mini(int(earned.get("gold", 0)), p.inventory.gold - before_gold)
		earned.qp = mini(int(earned.get("qp", 0)), p.traits.qp_total - before_qp)
		if before_level >= CharacterDB.max_level():
			earned.exp = 0
		title.text = I18n.f("Completed  ·  %s", [I18n.t(quest.display_name)])
		var first := QuestDB.reward_lines(earned, true)
		gains.text = "    ".join(first)
		gains.visible = not first.is_empty()
		var news := PackedStringArray()
		if p.level > before_level:
			news.append("Lv.%d → Lv.%d" % [before_level, p.level])
			if p.skills.sp_total > before_sp:
				news.append("SP +%d" % (p.skills.sp_total - before_sp))
			var tp := CharacterDB.tp_total(p.level) - CharacterDB.tp_total(before_level)
			if tp > 0:
				news.append("TP +%d" % tp)
			# 只提示刚达到等级的攻击技能。前置、加点和是否装栏交给技能页。
			if FirstChapter.includes(quest):
				for skill in SkillDB.skills_for(p.class_id):
					if skill.type == SkillDef.Type.ATTACK and before_level < skill.req_level and skill.req_level <= p.level and not p.skills.is_learned(skill.id):
						news.append("%s · %s · %s" % [SkillDB.action_key("toggle_skills"), I18n.t("Skills"), I18n.t(skill.display_name)])
						break
		extra.text = "    ".join(news)
		if not unlocks.is_empty():
			extra.text += ("\n" if not news.is_empty() else "") + "    ".join(unlocks)
		extra.visible = extra.text != ""
		size = Vector2(410, 0)
		reset_size.call_deferred()
		position = Vector2(606 if talk_left else 263, 157)
		left = 3.4
		show()
