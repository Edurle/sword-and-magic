class_name ChapterPlaque
extends Control
## 日志、房间、结算共用的静态铜联。场上提示不遮住出招区，不抢键盘。
const INK := Color("201923f5")
const BRASS := Color("d9ad68")
const PAPER := Color("fff2d8")
const MINT := Color("8aefdc")
const WIDTH := 492.0

var action: Button
var heading := ""
var body := ""
var number := 0
var total := 0
var illustration: Texture2D
var target := ""
var compact := false
var _hint: Label
var _game: Game
var _dismissed := ""

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, 77)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_hint = Label.new()
	_hint.add_theme_color_override("font_color", PAPER)
	_hint.add_theme_font_size_override("font_size", 14)
	add_child(_hint)
	_hint.position = Vector2(12, 34)
	_hint.custom_minimum_size.x = 200
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.hide()
	action = UiKit.button("")
	WardrobeTrim.button(action)
	action.add_theme_color_override("font_color", MINT)
	action.pressed.connect(_activate)
	add_child(action)
	action.hide()
	hide()

func _activate() -> void:
	if target == "ledger":
		var d := _game.place as Dungeon
		if d != null and d.room.plan.sequence == 4 and _game.run != null:
			_game.run.read_ledger = true
			update_field(_game)
	elif target == "home":
		_dismissed = target
		hide()
	elif target != "":
		_game.open_quest_map(target)

func _put(title: String, text: String, index: int, count: int, portrait: Texture2D = null, button := "") -> void:
	_hint.visible = compact
	if compact:
		_hint.text = text
		_hint.size = Vector2(200, 0)
	custom_minimum_size = Vector2(224, maxf(91, _hint.get_combined_minimum_size().y + 47)) if compact else Vector2(WIDTH, 77)
	size = custom_minimum_size
	heading = title
	body = text
	number = index
	total = count
	illustration = portrait
	action.visible = button != ""
	if action.visible:
		action.text = button
		action.position = Vector2(WIDTH - 147, 23)
		action.size = Vector2(132, 31)
	show()
	queue_redraw()

func update_field(game: Game) -> void:
	_game = game
	compact = false
	target = ""
	hide()
	var log := game.player.quests
	if game.place is PlaceMap:
		var town := game.place as PlaceMap
		if game.guide != null:
			return
		if log.is_done("tower_pass") and log.count("clear:root_labyrinth") > 0 and town.current != null and town.current.def == TownDB.npc_place("north_guard") and _dismissed != "home":
			target = "home"
			_put(I18n.t("Chapter I   ·   Home at last"), I18n.t("An eighth bell is stamped on the back of the pass."), 4, 4, null, I18n.t("Put away"))
			return
		var q := FirstChapter.next_offer(game.player)
		if q == null:
			return
		target = q.id
		var portrait := RealmArt.crop(RealmArt.find("props", TownDB.npc_label(q.giver)))
		_put(I18n.t("Chapter I   ·   The Late Shadow"), FirstChapter.lead(q, game.player), FirstChapter.QUESTS.find(q.id) + 1, 4, portrait, I18n.t(TownDB.npc_place(q.giver).display_name))
		return
	var d := game.place as Dungeon
	if d == null or d.is_cleared() or d.room == null:
		return
	compact = d.room.had_monsters and not d.cleared.has(d.cell) and d.room.plan.kind in [RoomDef.Kind.ELITE, RoomDef.Kind.BOSS]
	var i := d.room.plan.sequence
	var id := d.def.id
	if i >= 0:
		var read := game.run != null and game.run.read_ledger
		if i == 4 and not read:
			target = "ledger"
		_put(FirstChapter.room_title(i), FirstChapter.opening_hint(i, d.cleared.has(d.cell), read, game.player), i + 1, 6, null, I18n.t("Read ledger") if target == "ledger" else "")
	elif id in FirstChapter.STOPS and game.guide != null and game.guide.dungeon == d.def and d.cell in [d.layout.start_cell, d.layout.boss_cell]:
		var boss := MonsterDB.monster(d.def.boss)
		if boss == null:
			return
		var hint := I18n.t("Watch both sickles. Move up or down before they cross.") if id == "thunder_ruins" else I18n.t("The roots are cradles. Break Coilroot's hold on the sleepers.")
		if id == "forest_trail":
			hint = FirstChapter.opening_hint(5, false, false)
		_put(I18n.t(boss.display_name), hint, FirstChapter.STOPS.find(id) + 1, 3, RealmArt.crop(RealmArt.enemy("sylvana", d.def.boss)))

func results(run: RunLog, game: Game) -> void:
	hide()
	var id := run.def.id
	if id not in FirstChapter.STOPS or game.player.quests.is_done("tower_pass"):
		return
	if game.player.quests.count("clear:" + id) > 1:
		return
	var boss := MonsterDB.monster(run.def.boss)
	if boss != null:
		_put(I18n.t("Chapter I   ·   The Late Shadow") + "    /    " + I18n.t(boss.display_name), FirstChapter.finding(id, run.read_ledger), FirstChapter.STOPS.find(id) + 1, 3, RealmArt.crop(RealmArt.enemy("sylvana", boss.id)))

func _draw() -> void:
	var box := Rect2(Vector2.ONE, size - 2 * Vector2.ONE)
	var rim := BattleTrim.bevel(box, 9)
	draw_colored_polygon(rim, INK)
	BattleTrim.line(self, rim, BRASS, 1.3)
	BattleTrim.line(self, BattleTrim.bevel(box.grow(-4), 6), Color("624739"), 1)
	if compact:
		QuestChart.pin(self, Vector2(20, 21), 8)
		BattleTrim.text(self, Rect2(36, 8, size.x - 47, 24), heading, 16, BattleTrim.BRIGHT, HORIZONTAL_ALIGNMENT_LEFT)
		return
	var at := Vector2(41, 38)
	draw_circle(at, 28, Color("412c33"))
	draw_arc(at, 29, 0, TAU, 56, BRASS, 1.4, true)
	draw_arc(at, 24, 0, TAU, 50, Color("9d7549"), 1.0, true)
	if illustration != null:
		var dims := illustration.get_size()
		var extent := dims * (63.0 / maxf(dims.x, dims.y))
		draw_texture_rect(illustration, Rect2(at - extent * 0.5, extent), false)
	else:
		UiKit.draw_compass(self, at, 21, Color("87603f"))
		BattleTrim.text(self, Rect2(14, 20, 54, 35), "17" if target == "home" else "%02d" % number, 22, PAPER)
	var right := size.x - (160 if action.visible else 20)
	var row := Rect2(82, 10, right - 82, 24)
	BattleTrim.text(self, row, heading, 17, BattleTrim.BRIGHT, HORIZONTAL_ALIGNMENT_LEFT)
	row.position.y = 34
	BattleTrim.text(self, row, body, 14, PAPER, HORIZONTAL_ALIGNMENT_LEFT)
	var start := 86.0
	draw_line(Vector2(start, 62), Vector2(right, 62), Color("655042"))
	for i in total:
		var x := start + i * 17
		var pos := Vector2(x, 62)
		var color := MINT if i == number - 1 else (BRASS if i < number else Color("856551"))
		var r := 5.0 if i == number - 1 else 3.5
		draw_colored_polygon(PackedVector2Array([pos + Vector2.UP * r, pos + Vector2.RIGHT * r, pos + Vector2.DOWN * r, pos + Vector2.LEFT * r]), color)
