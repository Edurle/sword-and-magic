class_name TrainingUI
extends CanvasLayer
## 评分页对照本轮和上一轮非空成绩，使用地牢同一套判定与分值。
## 普通对练的顶栏短暂显示可用取消、已预按和执行结果，不遮首领阶段血条。
## 墙边与双靶站位共用正式物理。追击时在异常监看下提示追击次数和再挑机会。
## 首领训练保留原有阶段和读条。悬浮条追踪最近受击目标，回看可查看本轮和上轮时间轴。
## 城里只露入口。练习中的小表不遮脚下，展开设置和回看时暂停对练，物品说明复用背包提示框。
## 右上角对比页用独立限时成绩，暂停和重开仍复用训练场的时钟与房间管理。
const GOLD := WardrobeTrim.LIGHT
const SEA := Color("83e4d5")
const DIM := WardrobeTrim.MUTED
const PAPER := WardrobeTrim.TEXT
const PAGE := 12
const ROWS := 6
const LINES := 7
const RED := Color("ff9075")
var _region := 0
var _duel := 0
var _tier := 0
var _phase := 1
var _filter := 0
var _older := false
var _hp: ColorRect
var _live: Control
var _title: Label
var _motion: Label
var _states: Array[Label] = []
var _times: Array[ColorRect] = []
var _keys := ""
var _pause_at := 0
var _pause_room := 0
var game: Game
var hall: TrainingGround
var items: CanvasLayer
var _entry: Button
var _bar: Control
var _summary: Label
var _value: Label
var _compare: Button
var _rating: Button
var _counts: Label
var _sheet: ColorRect
var _page: Control
var _tab := 0
var _slot := "weapon"
var _index := 0
var _detail := 0
var _locale := ""

func bind_game(host: Game, bag: CanvasLayer) -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	game = host
	items = bag
	game.transition_started.connect(close)
	game.place_changed.connect(_arrive)
	_arrive(game.place)

func _arrive(place: Node) -> void:
	hall = place as TrainingGround
	_tab = 0
	_index = 0
	_region = 0
	_duel = 0
	_tier = 0
	_phase = 1
	_filter = 0
	_older = false
	_slot = str(ItemDB.slots()[0].id)
	_build()

func _build() -> void:
	_locale = I18n.current()
	if _entry != null:
		_entry.queue_free()
		_bar.queue_free()
	_entry = _button(self, Rect2(1038, 560, 148, 42), I18n.t("Training Hall"), game.enter_training)
	_entry.name = "Practice"
	_entry.add_theme_font_size_override("font_size", 17)
	_entry.add_theme_color_override("font_color", GOLD)
	_bar = Control.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	_entry.hide()
	_bar.hide()
	if hall == null:
		return
	_panel(_bar, Rect2(388, 14, 554, 86))
	var names := [I18n.t("Setup"), I18n.t("Gear"), I18n.t("Damage"), I18n.t("Boss"), I18n.t("Log")]
	_keys = SkillDB.action_key("reset") + SkillDB.action_key("back_to_town")
	names.append(SkillDB.action_key("reset") + " " + I18n.t("Reset"))
	names.append(SkillDB.action_key("back_to_town") + " " + I18n.t("Town"))
	for i in names.size():
		var action := open.bind(i) if i < 5 else (hall.restart if i == 5 else game.enter_town)
		var button := _button(_bar, Rect2(398 + 76*i, 25, 72, 34), names[i], action)
		button.add_theme_font_size_override("font_size", 13)
	_hp = _rect(_bar, Rect2(402, 86, 526, 4), RED)
	_watch_panel()
	_summary = _label(_bar, Rect2(400, 62, 530, 24), "", Color.WHITE)
	_panel(_bar, Rect2(965, 14, 298, 86))
	_value = _label(_bar, Rect2(971, 23, 192, 33), "", GOLD, 18)
	_rating = _button(_bar,Rect2(1166,23,84,33),"",open.bind(5))
	_rating.add_theme_font_size_override("font_size",13)
	_compare = _button(_bar,Rect2(1166,59,84,30),I18n.t("Compare"),open.bind(6))
	_compare.add_theme_font_size_override("font_size",14)
	_compare.add_theme_color_override("font_color",SEA)
	_counts = _label(_bar, Rect2(971, 59, 192, 27), "", SEA,13)
	_refresh()

func _process(_delta: float) -> void:
	if hall == null and not game.place is PlaceMap:
		return
	if _locale != I18n.current() or (hall != null and _keys != SkillDB.action_key("reset") + SkillDB.action_key("back_to_town")):
		_build()
	var free := _sheet == null and not game.transitioning and not game.world_map_open and not game.menu_open and game.shop == null and game.dialog_npc == null and UiWindow.open_rects().is_empty()
	_entry.visible = free and game.place is PlaceMap and game.can_open_shop()
	_bar.visible = free and hall != null
	if _bar.visible:
		_refresh()
	if _sheet != null and items._external != null:
		items._place_tooltip()

func _refresh() -> void:
	var r := hall.report
	_hp.visible = false
	if hall.boss_id.is_empty():
		_summary.text = "   ·   ".join([_monster_name(hall.target), _formations()[hall.formation], _modes()[_behavior()], I18n.t("Practice changes are reverted on exit.")])
	else:
		var m := hall.boss()
		if m == null:
			_summary.text = I18n.t("Boss defeated. Reset to retry this phase.")
		else:
			_hp.visible = true
			_hp.size.x = 526.0 * m.hp / m.max_hp
			var phase := MonsterRite.stage_of(m) if m.tactics != null else 1
			_summary.text = "   ·   ".join([I18n.t(m.display_name), I18n.t(hall.room.difficulty.display_name), I18n.f("Phase %d", [phase]), I18n.num(m.hp) + " / " + I18n.num(m.max_hp)])
	_refresh_watch()
	_refresh_cancel()
	_rating.text = I18n.t("Rating") + "  " + r.rating.grade()
	_value.text = I18n.f("Damage  %s", [I18n.num(r.total)])
	_counts.text = I18n.f("%s DPS   ·   ×%s", [I18n.num(r.dps()), I18n.num(r.best)])
	var cue := TrialText.live(hall.bench)
	if not cue.is_empty():
		_summary.text = cue
		_summary.modulate = SEA if hall.bench.side != 0 else GOLD

func _refresh_cancel() -> void:
	_summary.modulate = DIM
	if not hall.boss_id.is_empty():
		return
	var p := hall.p
	var d := p.reversal
	if d.reply > 0.0:
		var key := SkillDB.action_key("attack")
		_summary.text = "%s    ·    [%s]  %s" % [I18n.t(d.cue), key, I18n.t(ActiveDefense.name_for(p))]
		_summary.modulate = GOLD
		return
	if d.can_recover(p) or d.flash > 0 or d.mode == ActiveDefense.Mode.BLOCK:
		_summary.text = I18n.t(d.cue) if d.flash > 0.0 else I18n.t("Guarding")
		if d.can_recover(p):
			var key := SkillDB.action_key("defend")
			_summary.text = "[%s]  %s" % [key, I18n.t("Quick recovery")]
		_summary.modulate = SEA
		return
	if hall.active and d.enabled(p):
		_summary.text = ActiveDefense.help()
		if hall.volley:
			_summary.text = I18n.f("[%s] Cut  ·  Heavy to return", [SkillDB.action_key("attack")])
		elif hall.drill and not SkillDB.counter_rules().is_empty():
			_summary.text = I18n.f("Interrupt in the last %s ms", [roundi(SkillDB.counter_rules().precise*1000)])
		if not p.counter.windows.is_empty():
			_summary.text = I18n.t("Opening · Strike again!")
			_summary.modulate = GOLD
	if p.is_airborne() and p.aerial.enabled(p) and not p.is_disabled() and not p.input_locked and not p.is_dead():
		if p.attack_def != null and p.state == Entity.State.ATTACK and p.attack_def.plunge:
			_summary.text = I18n.t("Dive")
			_summary.modulate = GOLD
		elif not p.aerial.pending.is_empty():
			var action := p.aerial.pending
			var title := I18n.t("Pursuit") if action == "jump" else I18n.t("Dive")
			if p.aerial.slot >= 0:
				title = TrainingReport.title("skill/" + action)
			elif action == "attack":
				title = I18n.f("Air combo %d", [p.aerial.count + 1])
			_summary.text = I18n.f("Queued  ·  %s", [title])
			_summary.modulate = GOLD
		else:
			var hints := [I18n.f("Air %d/%d", [p.aerial.count, p.aerial.limit(p)])]
			if p.aerial.can_chase(p):
				hints.append(SkillDB.action_key("jump") + " " + I18n.t("Pursuit"))
			if p._can_heavy():
				hints.append(SkillDB.action_key("heavy_attack") + " " + I18n.t("Dive"))
			_summary.text = "    ·    ".join(hints)
			_summary.modulate = _ink("air")
		return
	var flow := p.flow
	if not flow.pending.is_empty():
		_summary.text = I18n.f("Queued  ·  %s", [TrainingJournal.destination(flow.pending)])
		_summary.modulate = GOLD
	elif flow.confirmed and flow.window(p):
		var key := SkillDB.action_key("attack")
		_summary.text = I18n.f("Hit  ·  %s Strike", [key]) if p.is_rooted() else I18n.f("Hit  ·  %s Strike    %s Jump    Double-tap to dash", [key, SkillDB.action_key("jump")])
		_summary.modulate = Color("ffba83")
	else:
		var j := hall.report.journal
		for i in range(j.events.size()-1, -1, -1):
			var row := j.events[i]
			if j.clock - row.time > 0.85:
				break
			if row.kind == "cancel":
				var parts := TrainingJournal.describe(row)
				_summary.text = parts[0] + "   ·   " + parts[2]
				_summary.modulate = RED if row.info.mode == "miss" else SEA
				break

func _input(event: InputEvent) -> void:
	if hall == null:
		return
	if _sheet == null:
		# 关好背包或技能编辑窗口再重置、退出，别让拿在手上的临时物品跨场地。
		var leaving := event.is_action_pressed("back_to_town") or event.is_action_pressed("reset")
		if event.is_action_pressed("toggle_quests") or (leaving and not UiWindow.open_rects().is_empty()):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse:
		items._mouse = event.position
	if _tab == 6 and event.is_action_pressed("switch_language"):
		I18n.next_locale()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _exit_tree() -> void:
	if _sheet != null:
		get_tree().paused = false

func close() -> void:
	if _sheet != null:
		items.hide_item_tooltip()
		hall.resume_round(_pause_room, Engine.get_physics_frames() - _pause_at)
		_sheet.queue_free()
		_sheet = null
		_page = null
		get_tree().paused = false

func open(tab: int) -> void:
	if hall == null or game.transitioning or game.menu_open:
		return
	_tab = tab
	_detail = 0
	if _sheet == null:
		if get_tree().paused:
			return
		_pause_at = Engine.get_physics_frames()
		_pause_room = hall.room.get_instance_id()
		_sheet = ColorRect.new()
		_sheet.color = Color(0.06, 0.04, 0.12, 0.65)
		_sheet.size = Vector2(1280, 720)
		add_child(_sheet)
		get_tree().paused = true
	_redraw()

func _redraw() -> void:
	items.hide_item_tooltip()
	if _page != null:
		_page.hide()
		_page.queue_free()
	if _tab == 6:
		var trials := TrialPanel.new()
		_page = trials
		_sheet.add_child(trials)
		trials.bind(self)
		return
	_page = Control.new()
	_page.position = Vector2(191, 92)
	_page.size = Vector2(898, 536)
	_sheet.add_child(_page)
	_panel(_page, Rect2(Vector2.ZERO, _page.size))
	_label(_page, Rect2(30, 18, 209, 42), I18n.t("Combat rating" if _tab == 5 else "Training Hall"), GOLD, 23, HORIZONTAL_ALIGNMENT_LEFT)
	var tabs := _tabs()
	for i in tabs.size():
		_button(_page, Rect2(244 + 119*i, 22, 112, 36), tabs[i], open.bind(i), i == _tab)
	_button(_page, Rect2(837, 22, 44, 36), "×", close)
	_line(75)
	match _tab:
		0: _settings()
		1: _rack()
		2: _details()
		3: _duels()
		4: _history()
		5: _ratings()

func manage_loadouts() -> void:
	if hall != null and hall.bench.side < 0 and not Game.dev_mode:
		close()
		var skills: CanvasLayer = get_parent().skills_ui
		skills.toggle_window()
		skills._open_kits()

func sync_opponent() -> void:
	if hall.boss_id.is_empty():
		return
	_tier = hall.tier
	_phase = hall.phase
	var areas := WorldDB.areas()
	for i in areas.size():
		for j in areas[i].dungeons.size():
			if areas[i].dungeons[j].id == hall.boss_id:
				_region = i
				_duel = j
				return

func _tabs() -> Array:
	return [I18n.t("Practice setup"), I18n.t("Try gear"), I18n.t("Breakdown"), I18n.t("Boss practice"), I18n.t("Combat log")]

func _monster_name(i: int) -> String:
	var id: String = hall.cfg.targets[i]
	return I18n.t(RealmArt.enemy(hall.room._art_area, id, "").get("name", MonsterDB.monster(id).display_name))

func _formations() -> Array:
	return [I18n.t("Single foe"), I18n.t("Row of 3"), I18n.t("Staggered 3"), I18n.t("Group of 5"), I18n.t("Wall drill"), I18n.t("Collision drill")]

func _modes() -> Array:
	return [I18n.t("Stand still"), I18n.t("Fight back"), I18n.t("Read attacks"), I18n.t("Intercept shots")]

func _behavior() -> int:
	return 3 if hall.volley else (2 if hall.drill else int(hall.active))

func _settings() -> void:
	if not hall.boss_id.is_empty():
		_duel_settings()
		_lending_button()
		return
	var names := []
	for i in hall.cfg.targets.size():
		names.append(_monster_name(i))
	_choices(97, I18n.t("Opponent"), names, hall.target, "target")
	_choices(195, I18n.t("Formation"), _formations(), hall.formation, "formation")
	_choices(247, I18n.t("Behavior"), _modes(), _behavior(), "active")
	_choices(299, I18n.t("Hit reaction"), [I18n.t("Can flinch"), I18n.t("Super armor")], int(hall.armor), "armor")
	_choices(351, I18n.t("Target HP"), [I18n.t("Normal HP"), I18n.f("%s HP", [I18n.num(hall.cfg.endurance)])], int(hall.durable), "durable")
	_line(413)
	var hint := I18n.f("Lv.%s foes respawn in %ss. Changes restart practice. No loot or XP.", [I18n.num(hall.p.level), I18n.num(hall.cfg.respawn, 1)])
	if hall.volley:
		hint = I18n.t("Strike to cut. Heavy blows return shots. Try a row of three to hit the front foe with a rear shot.")
	elif hall.drill:
		hint = I18n.t("First foe cycles through guard / delay / chain / break / grab / zone. Others stand still.")
	elif not hall.armor and hall.formation == TrainingDB.WALL:
		hint = I18n.t("Launch the downed foe once. Heavy blows bounce off the wall.")
	elif not hall.armor and hall.formation == TrainingDB.PAIR:
		hint = I18n.t("Drive the front target into the next with a strong knockback.")
	_label(_page, Rect2(35, 423, 828, 32), hint, DIM, 15)
	_lending_button()

func _lending_button() -> void:
	_label(_page, Rect2(35, 465, 540, 39), I18n.t("Borrow all unlearned active skills at Lv.1 until you leave."), SEA, 15, HORIZONTAL_ALIGNMENT_LEFT)
	_button(_page, Rect2(624, 465, 239, 39), I18n.t("Borrow skills and assign"), _lend)

func _lend() -> void:
	hall.lend_skills()
	close()
	get_parent().skills_ui.toggle_window()

func _choices(y: int, title: String, options: Array, selected: int, key: String) -> void:
	_label(_page, Rect2(37, y, 138, 38), title, GOLD, 17, HORIZONTAL_ALIGNMENT_LEFT)
	var cols := options.size() if key == "formation" else mini(4, options.size())
	var w := floori(688.0 / cols)
	for i in options.size():
		var area := Rect2(183 + i%cols*w, y + floori(float(i)/cols)*46, w-8, 38)
		_button(_page, area, options[i], _set_choice.bind(key, i), i == selected)

func _set_choice(key: String, i: int) -> void:
	if key == "active":
		if i == _behavior():
			return
		hall.active = i != 0
		hall.drill = i == 2
		hall.volley = i == 3
	elif int(hall.get(key)) == i:
		return
	elif key in ["formation", "target"]:
		hall.set(key, i)
	else:
		hall.set(key, bool(i))
	hall.restart()
	_redraw()

func _rack() -> void:
	var slots := ItemDB.slots()
	for i in slots.size():
		var id: String = slots[i].id
		var area := Rect2(34 + i%7*120, 92 + floori(i/7.0)*37, 112, 32)
		_button(_page, area, I18n.t(ItemDB.slot_name(id)), _select.bind(id, 0), _slot == id)
	var gear := hall.rack(_slot)
	var current: ItemStack = hall.p.inventory.equipped.get(_slot)
	var pages := maxi(1, ceili(float(gear.size()) / PAGE))
	for i in mini(PAGE, gear.size() - _index*PAGE):
		var def := gear[_index*PAGE + i]
		var area := Rect2(34 + i%3*280, 181 + floori(i/3.0)*55, 272, 48)
		var worn := current != null and current.def == def
		var b := _button(_page, area, I18n.t(def.display_name), _wear.bind(def), worn)
		b.icon = RealmArt.item_icon(def)
		b.expand_icon = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.mouse_entered.connect(_inspect.bind(def))
		b.mouse_exited.connect(items.hide_item_tooltip)
	if gear.is_empty():
		_label(_page, Rect2(36, 249, 826, 54), I18n.t("No compatible gear in this slot."), DIM)
	_button(_page, Rect2(34, 411, 191, 36), I18n.t("Restore inventory"), _restore)
	_pager(410, _index, pages, _select.bind(_slot, _index-1), _select.bind(_slot, _index+1))
	_line(462)
	_label(_page, Rect2(36, 475, 826, 34), I18n.t("Hover for effects. Click to try base gear at any level. Your original inventory returns on exit."), SEA, 15)

func _select(id: String, page: int) -> void:
	_slot = id
	_index = page
	_redraw()

func _inspect(def: ItemDef) -> void:
	items.show_item_tooltip(def, "", "", GearDB.sample(def), PackedStringArray(), false, layer)

func _wear(def: ItemDef) -> void:
	hall.try_on(_slot, def)
	_redraw()

func _restore() -> void:
	hall.restore_gear()
	_redraw()

func _inspect_rating(axis: int) -> void:
	if _tab != 5 or not is_instance_valid(_page):
		return
	for c in _page.get_children():
		if c is RatingPlaque and c.selected != axis:
			c.selected = axis
			c.queue_redraw()

func _ratings() -> void:
	var current := hall.report.rating
	var previous := hall.previous.rating
	for i in 2:
		var card := current if i == 0 else previous
		var plaque := RatingPlaque.new()
		_page.add_child(plaque)
		plaque.position = Vector2(32,90+149*i)
		plaque.size = Vector2(834,RatingPlaque.HEIGHT)
		plaque.show_card(card,"This round" if i == 0 else "Last round")
		plaque.enable_inspection()
		plaque.inspected.connect(_inspect_rating)
		var caption := I18n.f("Longest streak  %d actions",[card.best])
		if not card.started():
			caption = I18n.t("No attempts recorded")
		_label(_page,Rect2(49,205+149*i,640,27),caption,DIM,14,HORIZONTAL_ALIGNMENT_LEFT)
		if i == 0 and previous.started() and current.started():
			var gap := current.score-previous.score
			_label(_page,Rect2(639,205,209,27),I18n.f("Change  %+d",[gap]),SEA if gap >= 0 else RED,14,HORIZONTAL_ALIGNMENT_RIGHT)
	_line(393)
	var rules := RatingDB.rules()
	if rules.is_empty():
		return
	var lines := [
		I18n.f("Pressure counts separate actions within %s s. Taking damage breaks the streak.",[I18n.num(rules.interval,1)]),
		I18n.f("Up to %d per category. Repeating moves earns less. Hover over a category to compare points.",[int(rules.limit)]),
	]
	for i in lines.size():
		_label(_page,Rect2(42,403+28*i,816,27),lines[i],PAPER,14,HORIZONTAL_ALIGNMENT_LEFT)
	for i in RatingDB.RANKS.size():
		_label(_page,Rect2(38+118*i,471,114,36),"%s   %d" % [RatingDB.RANKS[i],rules.levels[i]],GOLD if i == current.rank_index() else DIM,17)

func _details() -> void:
	var r := hall.report
	var prev := hall.previous
	var titles := [I18n.t("Total damage"), I18n.t("Damage / sec"), I18n.t("Direct hits"), I18n.t("Best combo"), I18n.t("Seconds")]
	for i in titles.size():
		_label(_page, Rect2(176 + 136*i, 89, 136, 24), titles[i], DIM)
	_metrics(117, I18n.t("This round"), r, GOLD)
	_metrics(154, I18n.t("Last round"), prev, SEA)
	_line(200)
	_label(_page, Rect2(36, 210, 826, 26), I18n.t("Damage sources"), GOLD, 16, HORIZONTAL_ALIGNMENT_LEFT)
	_button(_page,Rect2(221,205,158,35),I18n.t("Combat rating"),open.bind(5))
	_button(_page,Rect2(390,205,141,35),I18n.t("Loadout trials"),open.bind(6))
	var keys := r.ordered()
	for key: String in prev.ordered():
		if not r.sources.has(key):
			keys.append(key)
	var pages := maxi(1, ceili(float(keys.size()) / ROWS))
	if pages > 1:
		_pager(205, _detail, pages, _show_detail.bind(_detail-1), _show_detail.bind(_detail+1))
	if keys.is_empty():
		_label(_page, Rect2(36, 302, 826, 58), I18n.t("Strike a foe to record damage. Reset to keep the result for comparison."), PAPER, 17)
	for i in mini(ROWS, keys.size()-_detail*ROWS):
		var key: String = keys[_detail*ROWS + i]
		var damage := int(r.sources.get(key, 0))
		var old := int(prev.sources.get(key, 0))
		var y := 249 + 34*i
		var share := float(damage) / maxi(1, r.total)
		_label(_page, Rect2(36, y, 182, 26), TrainingReport.title(key), PAPER, 15, HORIZONTAL_ALIGNMENT_LEFT)
		_strip(Rect2(222, y+9, 296, 9), Color("3e3643"))
		_strip(Rect2(222, y+9, share*296, 9), WardrobeTrim.GOLD)
		_label(_page, Rect2(522, y, 84, 26), I18n.num(share*100, 1) + "%", DIM)
		_label(_page, Rect2(606, y, 112, 26), I18n.num(damage), GOLD, 15, HORIZONTAL_ALIGNMENT_RIGHT)
		_label(_page, Rect2(733, y, 127, 26), I18n.num(old), SEA, 15, HORIZONTAL_ALIGNMENT_RIGHT)
	_line(462)
	_label(_page, Rect2(36, 475, 826, 34), I18n.t("DPS spans first to last hit, minimum 1s. Gold is current damage. Green is the last nonempty round."), DIM, 14)

func _metrics(y: int, title: String, r: TrainingReport, color: Color) -> void:
	_label(_page, Rect2(36, y, 135, 32), title, color, 16, HORIZONTAL_ALIGNMENT_LEFT)
	var stats := [r.total, r.dps(), r.hits, r.best, r.elapsed]
	for i in stats.size():
		_label(_page, Rect2(176 + 136*i, y, 136, 32), I18n.num(stats[i], 1 if i == 4 else 0), color, 19)

func _show_detail(page: int) -> void:
	_detail = page
	_redraw()

func _pager(y: int, page: int, pages: int, back: Callable, forward: Callable) -> void:
	_button(_page, Rect2(648, y, 54, 36), "‹", back).disabled = page == 0
	_label(_page, Rect2(704, y, 104, 36), "%d  /  %d" % [page+1, pages], GOLD, 16)
	_button(_page, Rect2(810, y, 54, 36), "›", forward).disabled = page+1 == pages

func _panel(parent: Node, rect: Rect2) -> void:
	var c := PanelContainer.new()
	c.position = rect.position
	c.size = rect.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WardrobeTrim.panel(c)
	parent.add_child(c)

func _line(y: int) -> void:
	_strip(Rect2(33, y, 832, 1), WardrobeTrim.EDGE)

func _strip(rect: Rect2, tint: Color) -> void:
	_rect(_page, rect, tint)

func _rect(parent: Control, rect: Rect2, tint: Color) -> ColorRect:
	var c := ColorRect.new()
	c.color = tint
	c.position = rect.position
	c.size = rect.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c

func _label(parent: Node, rect: Rect2, value: String, color: Color, px := 14, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := UiKit.label(value, color, px)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = rect.position
	l.size = rect.size
	parent.add_child(l)
	return l

func _button(parent: Node, rect: Rect2, value: String, action: Callable, selected := false) -> Button:
	var b := UiKit.button(value)
	WardrobeTrim.button(b)
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.position = rect.position
	b.size = rect.size
	if selected:
		b.add_theme_stylebox_override("normal", b.get_theme_stylebox("pressed"))
		b.add_theme_color_override("font_color", GOLD)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

## 顶栏显示正式血条的阶段和剩余生命。异常只在目标有状态时出现，不压住上方读条。
func _watch_panel() -> void:
	_live = Control.new()
	_live.position = Vector2(17, 112)
	_live.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(_live)
	_states.clear()
	_times.clear()
	_panel(_live, Rect2(0, 0, 310, 123))
	_motion = _label(_live, Rect2(14, 34, 282, 21), "", SEA, 14, HORIZONTAL_ALIGNMENT_LEFT)
	_title = _label(_live, Rect2(14, 9, 282, 22), "", GOLD, 14, HORIZONTAL_ALIGNMENT_LEFT)
	for i in 3:
		_states.append(_label(_live, Rect2(14, 34 + 26*i, 282, 20), "", PAPER, 14, HORIZONTAL_ALIGNMENT_LEFT))
		_times.append(_rect(_live, Rect2(14, 55 + 26*i, 282, 2), SEA))

func _refresh_watch() -> void:
	var target := hall.watched(true)
	var rows := TrainingJournal.statuses(hall.p, target)
	_motion.visible = target != null and target.motion.tracking(target)
	_live.visible = not rows.is_empty() or _motion.visible
	if not _live.visible:
		return
	var count := mini(rows.size(), _states.size())
	_live.get_child(0).size.y = 42 + 26 * (count + int(_motion.visible))
	if _motion.visible:
		var motion := target.motion
		_motion.position.y = 34 + 26 * count
		var state := I18n.t("Pickup spent") if motion.picked else I18n.t("Can relaunch")
		_motion.text = HitPhysics.title(HitPhysics.Event.GUARD) if motion.guarded else I18n.f("Air %s/%s  ·  %s", [I18n.num(motion.air_hits), I18n.num(ImpactDB.config().max_air_hits), state])
	_title.text = I18n.t(target.display_name) + "   ·   " + (I18n.t("Hit reaction") if rows.is_empty() else I18n.t("Status watch"))
	if rows.size() > count:
		_title.text += "   +" + I18n.num(rows.size() - count)
	for i in _states.size():
		_states[i].visible = i < count
		_times[i].visible = i < count
		if i < count:
			var row := rows[i]
			var effect := AilmentDB.ailment(row.key)
			var text := I18n.t(effect.display_name) + " ×" + I18n.num(row.count) + "   " + I18n.num(row.left, 1) + "s"
			if row.ready != "":
				text += "    " + I18n.f("Ready · %s", [GearAilmentDB.title(row.ready)])
				if row.charge >= 0:
					text += " +" + I18n.num(row.charge)
			_states[i].text = text
			_times[i].size.x = 282 * clampf(float(row.left) / maxf(row.total, 0.01), 0, 1)
			_times[i].color = effect.color

func _pick_duel(field: String, index: int) -> void:
	match field:
		"region":
			_region = index
			_duel = 0
		"boss": _duel = index
		"tier": _tier = index
		"phase": _phase = index
	_redraw()

func _begin_duel() -> void:
	var d := WorldDB.areas()[_region].dungeons[_duel]
	if hall.duel(d.id, _tier, _phase):
		close()

func _ordinary() -> void:
	hall.end_duel()
	open(0)

func _duels() -> void:
	var areas := WorldDB.areas()
	for i in areas.size():
		_button(_page, Rect2(34 + 119*i, 91, 112, 33), I18n.t(areas[i].display_name), _pick_duel.bind("region", i), i == _region)
	var area := areas[_region]
	for i in area.dungeons.size():
		var d := area.dungeons[i]
		var art := RealmArt.enemy(area.id, d.boss, d.id)
		var title := I18n.t(art.get("name", MonsterDB.monster(d.boss).display_name))
		var b := _button(_page, Rect2(34 + 209*(i%4), 138 + 90*floori(i/4.0), 201, 81), "", _pick_duel.bind("boss", i), i == _duel)
		var portrait := TextureRect.new()
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture = RealmArt.crop(art)
		portrait.position = Vector2(4, 4)
		portrait.size = Vector2(80, 73)
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(portrait)
		_label(b, Rect2(82, 11, 115, 27), title, GOLD if i == _duel else PAPER, 15)
		_label(b, Rect2(82, 42, 115, 23), I18n.t(d.display_name), DIM, 13)
		b.tooltip_text = title + "   ·   " + I18n.t(d.display_name)
	_label(_page, Rect2(36, 322, 139, 36), I18n.t("Difficulty"), GOLD, 16, HORIZONTAL_ALIGNMENT_LEFT)
	for i in WorldDB.difficulty_count():
		_button(_page, Rect2(180 + 173*i, 322, 165, 36), I18n.t(WorldDB.difficulty(i).display_name), _pick_duel.bind("tier", i), i == _tier)
	_label(_page, Rect2(36, 369, 139, 36), I18n.t("Start phase"), GOLD, 16, HORIZONTAL_ALIGNMENT_LEFT)
	for i in 3:
		var label: String = I18n.f("Phase %d", [i+1]) + "   ·   " + ["100%", "2/3 HP", "1/3 HP"][i]
		_button(_page, Rect2(180 + 231*i, 369, 222, 36), label, _pick_duel.bind("phase", i+1), i+1 == _phase)
	_line(420)
	var chosen := area.dungeons[_duel]
	var level := chosen.monster_level(WorldDB.difficulty(_tier))
	_label(_page, Rect2(36, 428, 825, 29), I18n.f("Lv.%s solo duel. Dungeon scaling and boss moves apply. No room traps, escorts or rewards.", [I18n.num(level)]), DIM, 14)
	if not hall.boss_id.is_empty():
		_button(_page, Rect2(34, 467, 216, 40), I18n.t("Return to targets"), _ordinary)
	_button(_page, Rect2(604, 467, 260, 40), I18n.t("Start boss practice"), _begin_duel, true)

func _duel_settings() -> void:
	var j := hall.report.journal
	_label(_page, Rect2(34, 107, 830, 34), I18n.t(j.opponent) + "   ·   " + I18n.t(hall.room.difficulty.display_name) + "   ·   " + I18n.f("Phase %d", [j.phase]), GOLD, 20)
	var portrait := TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture = RealmArt.crop(RealmArt.enemy(hall.room._art_area, hall.room.def.boss, hall.boss_id))
	portrait.position = Vector2(295, 151)
	portrait.size = Vector2(308, 176)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(portrait)
	_button(_page, Rect2(156, 353, 274, 40), I18n.t("Return to targets"), _ordinary)
	_button(_page, Rect2(468, 353, 274, 40), I18n.t("Boss practice"), open.bind(3))

## 两轮各自保存战斗事件。第三页始终读取已经暂停的现场，可查到浮条未展开的其余状态。
func _set_log(filter: int, older: bool) -> void:
	_filter = filter
	_older = older
	_show_detail(0)

func _history() -> void:
	var tabs := [I18n.t("Combo timeline"), I18n.t("Gear triggers"), I18n.t("Live ailments"), I18n.t("Skill cancels")]
	for i in tabs.size():
		_button(_page, Rect2(34 + 141*i, 91, 134, 35), tabs[i], _set_log.bind(i, _older and i != 2), i == _filter)
	if _filter == 2:
		_status_table()
		return
	_button(_page, Rect2(610, 91, 124, 35), I18n.t("This round"), _set_log.bind(_filter, false), not _older)
	_button(_page, Rect2(741, 91, 123, 35), I18n.t("Last round"), _set_log.bind(_filter, true), _older)
	var j := hall.previous.journal if _older else hall.report.journal
	var rows := j.gear if _filter == 1 else j.events
	if _filter == 3:
		rows = j.transitions()
	var title := I18n.t(j.opponent)
	if not j.stage.is_empty():
		title += "  ·  " + I18n.t(WorldDB.difficulty(j.tier).display_name) + "  ·  " + I18n.f("Phase %d", [j.phase])
	if _filter == 3:
		title += "    /    " + I18n.f("Transitions  %s", [I18n.num(rows.size())])
	elif not j.events.is_empty():
		title += "    /    " + I18n.f("Gear triggers  %s", [I18n.num(j.gear_count)])
	_label(_page, Rect2(36, 135, 580, 33), title, GOLD, 15, HORIZONTAL_ALIGNMENT_LEFT)
	_log_pager(rows.size())
	if rows.is_empty():
		var hint := I18n.t("Trigger a gear effect to see its source here.") if _filter == 1 else I18n.t("Start a combo or open the log after a reset.")
		if _filter == 3:
			hint = I18n.t("Cancel into a basic strike or jump after landing the last hit of a ground skill.")
		_label(_page, Rect2(34, 261, 830, 46), hint, DIM, 16)
	var shown := mini(LINES, rows.size()-_detail*LINES)
	if shown > 0:
		_strip(Rect2(122, 196, 2, 40*(shown-1)), WardrobeTrim.EDGE)
	for i in shown:
		var row: Dictionary = rows[rows.size()-1 - _detail*LINES-i]
		var y := 177 + 40*i
		var text := TrainingJournal.describe(row)
		var accent := _ink(row.kind)
		_strip(Rect2(119, y+15, 8, 8), accent)
		_label(_page, Rect2(26, y, 80, 38), I18n.num(row.time, 2) + "s", DIM, 14, HORIZONTAL_ALIGNMENT_RIGHT)
		_label(_page, Rect2(131, y, 114, 38), text[0], accent, 14)
		if row.kind == "gear" and row.info.has("cooldown"):
			var skill := I18n.t(SkillDB.skill(row.info.skill).display_name) if SkillDB.has(row.info.skill) else ""
			var extra := I18n.f("%s  ·  CD %ss", [skill, I18n.num(row.info.cooldown, 1)])
			_label(_page, Rect2(252, y, 182, 20), text[1], PAPER, 15, HORIZONTAL_ALIGNMENT_LEFT)
			_label(_page, Rect2(252, y+20, 182, 18), extra, SEA, 12, HORIZONTAL_ALIGNMENT_LEFT)
		else:
			_cell(252, y, 182, text[1], PAPER)
		_cell(438, y, 424, text[2], accent if row.kind in ["hit","tick"] else DIM)
	if rows.size() >= 2 and rows.front().time < rows.back().time:
		_timeline(rows)
	else:
		_line(463)
	var limit := TrainingJournal.GEAR_LIMIT if _filter == 1 else TrainingJournal.LIMIT
	var note := I18n.f("Newest first · last %d rows. Time starts at the first action. Simultaneous hits are grouped.", [limit])
	if _filter == 3:
		note = I18n.t("Teal · skill link     Orange · on hit     Gold · queued     Time saved excludes hitstop.")
	_label(_page, Rect2(34, 474, 830, 36), note, DIM)

func _timeline(rows: Array[Dictionary]) -> void:
	var axis := Control.new()
	axis.name = "Timeline"
	axis.position = Vector2(37, 457)
	axis.size = Vector2(824, 19)
	axis.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	axis.tooltip_text = I18n.t("Click a time on the strip to jump there.")
	_page.add_child(axis)
	axis.draw.connect(_draw_times.bind(axis, rows))
	axis.gui_input.connect(_seek.bind(axis, rows))

func _draw_times(axis: Control, rows: Array[Dictionary]) -> void:
	axis.draw_line(Vector2(0, 9), Vector2(axis.size.x, 9), WardrobeTrim.EDGE, 1)
	var end := rows.size() - _detail*LINES
	for i in rows.size():
		var x := inverse_lerp(rows.front().time, rows.back().time, rows[i].time)*axis.size.x
		var selected := i < end and i >= end-LINES
		var tint := _ink(rows[i].kind)
		var length := 14 if selected else 7
		axis.draw_rect(Rect2(roundf(x)-1, 9-length*0.5, 3, length), tint if selected else tint.darkened(0.5))

func _seek(event: InputEvent, axis: Control, rows: Array[Dictionary]) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var index := TrainingJournal.nearest(rows, event.position.x/axis.size.x)
		var page := floori(float(rows.size()-1-index) / LINES)
		if page != _detail:
			_show_detail(page)

func _ink(kind: String) -> Color:
	match kind:
		"defense", "counter": return Color("ffdd85")
		"air": return Color("82caff")
		"cancel": return Color("ffcc79")
		"motion": return Color("ffb682")
		"gear", "relic", "bond": return GOLD
		"cast", "hit": return SEA
		"status", "tick": return Color("ccb1fc")
		"boss", "break": return RED
	return PAPER

func _cell(x: int, y: int, w: int, value: String, color: Color) -> void:
	var label := _label(_page, Rect2(x, y, w, 38), value, color, 15, HORIZONTAL_ALIGNMENT_LEFT)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.tooltip_text = value

func _log_pager(count: int) -> void:
	var pages := maxi(1, ceili(count / float(LINES)))
	if pages > 1:
		_pager(135, _detail, pages, _show_detail.bind(_detail-1), _show_detail.bind(_detail+1))

func _status_table() -> void:
	var rows: Array[Dictionary] = []
	for i in hall.room.monsters.size():
		var m := hall.room.monsters[i]
		for status in TrainingJournal.statuses(hall.p, m):
			status.target = I18n.t(m.display_name) + "  #" + I18n.num(i+1)
			rows.append(status)
	_cell(36, 132, 169, I18n.t("Target"), GOLD)
	_cell(212, 132, 106, I18n.t("Ailment"), GOLD)
	_cell(321, 132, 65, I18n.t("Stacks"), GOLD)
	_cell(386, 132, 220, I18n.t("Remaining time"), GOLD)
	_log_pager(rows.size())
	if rows.is_empty():
		_label(_page, Rect2(34, 261, 830, 46), I18n.t("No active ailments. Apply one before opening the log."), DIM, 16)
	for i in mini(LINES, rows.size()-_detail*LINES):
		var row := rows[_detail*LINES+i]
		var def := AilmentDB.ailment(row.key)
		var y := 177 + 40*i
		_cell(36, y, 169, row.target, PAPER)
		_cell(212, y, 106, I18n.t(def.display_name), PAPER)
		_cell(321, y, 55, "×" + I18n.num(row.count), SEA)
		_strip(Rect2(386, y+16, 155, 7), Color("433948"))
		_strip(Rect2(386, y+16, 155*clampf(row.left/maxf(row.total, 0.01), 0.0, 1.0), 7), def.color)
		_cell(554, y, 80, I18n.num(row.left, 1) + "s", PAPER)
		if not row.ready.is_empty():
			var hint := I18n.f("Ready · %s", [GearAilmentDB.title(row.ready)])
			if row.charge >= 0:
				hint += " +" + I18n.num(row.charge)
			_cell(634, y, 230, hint, GOLD)
	_line(463)
	_label(_page, Rect2(34, 474, 830, 36), I18n.t("Paused. Longest layer shown. Use a heavy attack or the last basic strike for a ready reaction."), DIM)
