extends CanvasLayer
## 人物的界面: 屏幕最底下的经验条(等级 + 这一级攒了多少)和人物属性窗口(P)。
## 等级 / 经验 / 四维 / 能力都在 Player 里, 这里只显示。
##
##   P / Esc   开关人物属性窗口(Esc 一次只关一个窗口: 物品栏、技能窗口各按一次才轮到这里)
## 窗口开着游戏不停: 键盘照常操作人物。
## 图层: 在 HUD 上面、ItemUI(物品栏界面)下面, 和技能界面同一层, 排在它前面——物品栏的丢弃确认框要能挡住这一层
## 文字都过 I18n.t / I18n.f(见 i18n.gd): 窗口开着的时候每帧刷新; 属性表和经验条自己画字, 画的时候翻译;
## 写死的两个标题由 retranslate() 在换语言的时候重写

## 经验条: 离屏幕底多远 / 多高 / 两头离屏幕边多远 / 左端写等级的那一块多宽
const EXP_BOTTOM := 3.0
const EXP_HEIGHT := 14.0
const EXP_SIDE := 16.0
## 人物属性窗口: 摆在技能窗口和物品栏窗口之间的那一列, 三个窗口能同时开着互不遮挡。
## 左边离屏幕 372(技能窗口最多 364 宽, 再留 8), 宽 248, 右边离物品栏窗口(从 628 起)8;
## 底边和技能窗口对齐(左下角的规则说明高 76, 它离屏幕底 UiKit.BOTTOM, 中间留 6), 往上长。
## 高度约 330: 地牢里说明面板的底边是 260, 窗口顶在 285 左右, 不压着(属性那一段自己画、行距 17, 用 Label 的话行高是 22, 就顶到说明面板里了)
const WINDOW_LEFT := 372.0
const WINDOW_WIDTH := 248.0
const WINDOW_BOTTOM := 76.0 + UiKit.BOTTOM + 6.0

## 玩家的等级 / 经验 / 属性; 设好之后界面跟着它走
var player: Player = null:
	set(value):
		player = value
		if is_node_ready():
			_refresh_window()

var _exp_bar: ExpBar
var _window: PanelContainer
var _level_label: Label
var _exp_label: Label
var _exp_mini: ExpBar
var _table: StatTable
## 写死了文字的两个标题(换语言的时候重写, 见 retranslate)
var _title: Label
var _exp_title: Label
## 属性表的每一行现在写的字(测试也读它): 键 -> {"value": 数值的字, "bonus": 括号里加成的字, "color": 加成的颜色}
var _rows: Dictionary = {}

func _ready() -> void:
	_build_exp_bar()
	_build_window()
	if player != null:
		_refresh_window()

# ---------------------------------------------------------------- 输入
func _process(_delta: float) -> void:
	if player == null:
		return
	# 经验条一直更新; 窗口开着才刷新里面的行(增益到时间属性会变, 没有信号可听, 干脆每帧写一遍, 文字没变时 Label 自己会跳过)
	var need := CharacterDB.exp_to_next(player.level)
	_exp_bar.set_stats(player.level, player.exp, need)
	if _window.visible:
		_refresh_window()

func _unhandled_input(event: InputEvent) -> void:
	if player == null:
		return
	if event.is_action_pressed("toggle_character") or (event.is_action_pressed("ui_cancel") and _window.visible):
		toggle_window()
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()

func toggle_window() -> void:
	_window.visible = not _window.visible
	if _window.visible:
		_refresh_window()

func is_open() -> bool:
	return _window.visible

## 物品栏界面判断"鼠标是不是在窗口里面"要用: 手里拿着物品点到这个窗口上, 不算点到窗口外面, 不会扔
func panels() -> Array[Control]:
	return [_window]

## 底部的经验条(测试 / 截图用)
func exp_bar() -> Control:
	return _exp_bar

# ---------------------------------------------------------------- 刷新
func _refresh_window() -> void:
	if player == null:
		return
	_level_label.text = "Lv.%d" % player.level
	var need := CharacterDB.exp_to_next(player.level)
	if need <= 0:
		_exp_label.text = I18n.t("MAX level")
	else:
		_exp_label.text = "%d / %d  ·  %.2f%%" % [player.exp, need, player.exp_ratio() * 100.0]
	_exp_mini.set_stats(player.level, player.exp, need)
	# 四维: 总数, 括号里是装备 / 技能给的加成(正的绿、负的红)
	var b := player.stat_bonuses
	_set_row("str", str(player.strength), int(b.get("str", 0)))
	_set_row("int", str(player.intelligence), int(b.get("int", 0)))
	_set_row("vit", str(player.vitality), int(b.get("vit", 0)))
	_set_row("spi", str(player.spirit), int(b.get("spi", 0)))
	_set_row("attack", str(player.attack_power))
	_set_row("magic_attack", str(player.magic_power))
	_set_row("defense", str(player.defense))
	_set_row("magic_defense", str(player.magic_defense))
	_set_row("hp", str(player.max_hp))
	_set_row("mp", str(player.max_mp))
	# 百分比类的只有加成, 没有基础值: 加成那一格写 +12%
	for key in ["attack_speed", "move_speed", "basic", "skill"]:
		_set_row(key, "", int(roundf(float(b.get(key, 0.0)))))
	_table.queue_redraw()

## 写一行的字: value 是数值。加成: 四维的行 bonus 不为 0 时写在括号里(正的绿、负的红), 为 0 什么都不写;
## 百分比类的行没有基础值, 加成那一格总是写出来(0 也写 +0%), 不然整行只剩一个名字
func _set_row(key: String, value: String, bonus := 0) -> void:
	var row: Dictionary = _rows[key]
	if row["value_slot"]:
		row["value"] = value
	var text := ""
	if not row["value_slot"]:
		text = ItemDB.format_stat(key, float(bonus))
	elif bonus != 0:
		text = "(%+d)" % bonus
	row["bonus"] = text
	row["color"] = UiKit.BAD if bonus < 0 else UiKit.GOOD

## 换了语言(I18n 换了语言之后会在场景树里找有这个方法的节点): 重写两个标题, 窗口里的行再刷新一遍。
## 属性表和经验条自己画字, I18n 会让它们重画
func retranslate() -> void:
	if _title == null:
		return
	_title.text = I18n.t("CHARACTER")
	_refresh_window()

# ---------------------------------------------------------------- 构建
## 屏幕最底下的经验条: 不接鼠标(那一条在场地外面, 点不到东西)
func _build_exp_bar() -> void:
	_exp_bar = ExpBar.new()
	_exp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exp_bar.anchor_left = 0.0
	_exp_bar.anchor_right = 1.0
	_exp_bar.anchor_top = 1.0
	_exp_bar.anchor_bottom = 1.0
	_exp_bar.offset_left = EXP_SIDE
	_exp_bar.offset_right = -EXP_SIDE
	_exp_bar.offset_top = -(EXP_BOTTOM + EXP_HEIGHT)
	_exp_bar.offset_bottom = -EXP_BOTTOM
	add_child(_exp_bar)

func _build_window() -> void:
	_window = PanelContainer.new()
	_window.add_theme_stylebox_override("panel", UiKit.panel_style())
	_window.anchor_left = 0.0
	_window.anchor_right = 0.0
	_window.anchor_top = 1.0
	_window.anchor_bottom = 1.0
	_window.offset_left = WINDOW_LEFT
	_window.offset_bottom = -WINDOW_BOTTOM
	_window.custom_minimum_size.x = WINDOW_WIDTH
	_window.grow_horizontal = Control.GROW_DIRECTION_END
	_window.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_window.visible = false
	add_child(_window)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_window.add_child(box)

	var head := HBoxContainer.new()
	box.add_child(head)
	_title = UiKit.label(I18n.t("CHARACTER"), UiKit.KEY, 18, head)
	_spring(head)
	_level_label = UiKit.label("Lv.1", UiKit.TEXT, 16, head)
	var exp_row := HBoxContainer.new()
	box.add_child(exp_row)
	_exp_title = UiKit.label("EXP", UiKit.HINT, 13, exp_row)
	_spring(exp_row)
	_exp_label = UiKit.label("", UiKit.TEXT, 13, exp_row)
	_exp_mini = ExpBar.new()
	_exp_mini.compact = true
	_exp_mini.custom_minimum_size = Vector2(0, 8)
	box.add_child(_exp_mini)

	# 属性表: 先四维(带括号里的加成), 再换算出来的能力
	_table = StatTable.new([
		["str", "Strength", true, true],
		["int", "Intelligence", true, true],
		["vit", "Vitality", true, true],
		["spi", "Spirit", true, true],
		["attack", "Physical Attack", true, false],
		["magic_attack", "Magic Attack", true, false],
		["defense", "Physical Defense", true, false],
		["magic_defense", "Magic Defense", true, false],
		["hp", "HP MAX", true, false],
		["mp", "MP MAX", true, false],
		["attack_speed", "Attack Speed", false, true],
		["move_speed", "Move Speed", false, true],
		["basic", "Basic Attack Damage", false, true],
		["skill", "Skill Damage", false, true],
	])
	box.add_child(_table)
	_rows = _table.rows

func _spring(parent: Container) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(c)


## 属性表: 一列"名字 ...... 数值 (加成)"。自己画而不是摆 Label: Label 的高度是字号的 1.7 倍(13 号字一行 22 像素),
## 自己画行距可以收到 17, 14 行省出 70 像素——窗口才塞得进技能窗口和物品栏之间那一列、不压到说明面板。
## 每一行: {"label": 属性名的英文原文(翻译键, 画的时候翻译), "value": 数值的字, "bonus": 加成的字, "color": 加成的颜色,
##        "value_slot": 有没有数值这一格, "bonus_slot": 有没有加成这一格}
## (四维两样都有; 换算出来的能力只有数值; 百分比类的只有加成)
class StatTable extends Control:
	const SIZE := 13
	## 行距
	const PITCH := 17.0
	## 最右边写括号里加成的那一列多宽
	const BONUS_WIDTH := 50.0
	const GAP := 6.0
	## 基线离这一行顶多远
	const ASCENT := 13.0

	var rows: Dictionary = {}

	## p_rows: [[键, 名字, 有没有数值, 有没有加成], ...]
	func _init(p_rows: Array) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for r in p_rows:
			rows[r[0]] = {"label": r[1], "value": "", "bonus": "", "color": UiKit.GOOD, "value_slot": r[2], "bonus_slot": r[3]}
		custom_minimum_size = Vector2(0.0, PITCH * p_rows.size())

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var y := 0.0
		for key in rows:
			var r: Dictionary = rows[key]
			draw_string(font, Vector2(0.0, y + ASCENT), I18n.t(r["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, UiKit.HINT)
			var right := size.x
			if r["bonus_slot"]:
				if r["bonus"] != "":
					draw_string(font, Vector2(right - BONUS_WIDTH, y + ASCENT), r["bonus"], HORIZONTAL_ALIGNMENT_RIGHT, BONUS_WIDTH, SIZE, r["color"])
				right -= BONUS_WIDTH + GAP
			if r["value_slot"] and r["value"] != "":
				draw_string(font, Vector2(right - 120.0, y + ASCENT), r["value"], HORIZONTAL_ALIGNMENT_RIGHT, 120.0, SIZE, UiKit.TEXT)
			y += PITCH


## 经验条: 深色的槽, 金色的填充。compact = false(屏幕底下那一条)时左端写等级、中间写百分比、右边写"这一级已有的 / 这一级要的";
## compact = true(人物属性窗口里那条细的)只有槽和填充
class ExpBar extends Control:
	const CAP := 52.0
	const FILL := Color("ffd96a")
	const FILL_TOP := Color("fff1b8")

	var level := 1:
		set(value):
			if value != level:
				level = value
				queue_redraw()
	var exp := 0:
		set(value):
			if value != exp:
				exp = value
				queue_redraw()
	## 升到下一级一共要多少; <= 0 = 已经是最高级(条填满, 写 MAX)
	var needed := 0:
		set(value):
			if value != needed:
				needed = value
				queue_redraw()
	var compact := false:
		set(value):
			if value != compact:
				compact = value
				queue_redraw()

	func set_stats(p_level: int, p_exp: int, p_needed: int) -> void:
		level = p_level
		exp = p_exp
		needed = p_needed

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.05, 0.06, 0.1, 0.86))
		var slot := Rect2(0.0 if compact else CAP, 1.0, r.size.x - (0.0 if compact else CAP) - 1.0, r.size.y - 2.0)
		draw_rect(slot, Color(0.10, 0.11, 0.16, 0.95))
		var k := 1.0 if needed <= 0 else clampf(float(exp) / float(needed), 0.0, 1.0)
		if k > 0.0:
			var fill := Rect2(slot.position, Vector2(maxf(slot.size.x * k, 2.0), slot.size.y))
			draw_rect(fill, FILL)
			draw_rect(Rect2(fill.position, Vector2(fill.size.x, 1.0)), FILL_TOP)
		if compact:
			return
		var font := ThemeDB.fallback_font
		var baseline := Vector2(0.0, (r.size.y + 11.0) * 0.5 - 3.0)
		_outline_text(font, baseline + Vector2(0.0, 0.0), "Lv.%d" % level, HORIZONTAL_ALIGNMENT_CENTER, CAP, UiKit.KEY)
		if needed <= 0:
			_outline_text(font, baseline + Vector2(slot.position.x, 0.0), "MAX", HORIZONTAL_ALIGNMENT_CENTER, slot.size.x, UiKit.TEXT)
			return
		var pct := "%.2f%%" % (k * 100.0)
		_outline_text(font, baseline + Vector2(slot.position.x, 0.0), pct, HORIZONTAL_ALIGNMENT_CENTER, slot.size.x, UiKit.TEXT)
		var count := "%d / %d" % [exp, needed]
		var w := font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		_outline_text(font, baseline + Vector2(slot.end.x - w - 6.0, 0.0), count, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.HINT)

	func _outline_text(font: Font, at: Vector2, text: String, align: int, width: float, color: Color) -> void:
		draw_string_outline(font, at, text, align, width, 11, 3, Color(0, 0, 0, 0.9))
		draw_string(font, at, text, align, width, 11, color)
