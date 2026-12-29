extends CanvasLayer
## 人物的界面: 右下角的经验进度(开发模式在底边同时显示等级)和人物属性窗口(P)。
## 普通模式按属性类别分区，元素强化和抗性分别对齐。原有行数与开发模式一致。
## 等级 / 经验 / 职业 / 四维 / 能力都在 Player 里, 这里只显示; 窗口的标题是人物的名字(玩家起的名字不过翻译)。
##
##   P / Esc   开关人物属性窗口(Esc 一次只关一个窗口: 物品栏、技能窗口各按一次才轮到这里)
##   拖标题那一行   把窗口拖走(位置记在设置文件里; 右键点标题回默认的地方, 见 UiWindow)
## 窗口开着游戏不停: 键盘照常操作人物。
## 图层: 在 HUD 上面、ItemUI(物品栏界面)下面, 和技能界面同一层, 排在它前面——物品栏的丢弃确认框要能挡住这一层。
## 被点 / 被打开的时候提到最前(图层是会换的, 见 UiWindow)
## 文字都过 I18n.t / I18n.f(见 i18n.gd): 窗口开着的时候每帧刷新; 属性表和经验条自己画字, 画的时候翻译;
## 写死的两个标题由 retranslate() 在换语言的时候重写

## 经验条: 离屏幕底多远 / 多高 / 两头离屏幕边多远 / 左端写等级的那一块多宽
const EXP_BOTTOM := 3.0
const EXP_HEIGHT := 14.0
const EXP_SIDE := 16.0
## 人物属性窗口: 摆在技能窗口和物品栏窗口之间的那一列, 三个窗口能同时开着互不遮挡。
## 左边离屏幕 372(技能窗口 348 宽, 再留 8), 宽 248, 右边和物品栏窗口(从 622 起)隔着 2——三个窗口一排正好占满屏幕的宽度;
## 底边和技能窗口对齐(底部那一排的上面再留 12, 见 UiKit.WINDOW_BOTTOM), 往上长。
## 高度约 525: 24 行属性表(第一行是职业; 12 号字、行距 15; 用 Label 的话一行 20 像素)+ 属强 / 属抗 5 行(列标题 + 四种属性, 见 ElementTable)。
## 顶在 y ≈ 91: 窗口带里只有 311 px 高, 这扇窗口摆在哪儿都压进左上角的说明面板(躲不开, 量过); 说明面板按行让位——
## 被它压到的那些行先收起来, 窗口关了再出来(HUD._yield_to_windows): 默认摆法下城镇里 6 行、地牢里 9 行说明全被压到,
## 只剩标题和地名 / 等级那一行。不想让它压着什么, 抓着标题拖走就是
const WINDOW_LEFT := 372.0
const WINDOW_WIDTH := 248.0
const WINDOW_BOTTOM := UiKit.WINDOW_BOTTOM
## 标题(人物的名字)最多这么宽: 名字比它宽的后面省略号(鼠标停在标题上看全名), 不把窗口撑宽、压到旁边的物品栏窗口上
const NAME_WIDTH := 170.0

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
## 属强 / 属抗那一块(主表下面): 第一行是列标题, 四种属性各一行
var _elements: ElementTable
## 写死了文字的两个标题(换语言的时候重写, 见 retranslate)
var _title: Label
var _exp_title: Label
## 属性表的每一行现在写的字(测试也读它): 键 -> {"value": 数值的字, "bonus": 括号里加成的字, "color": 加成的颜色}。
## 主表和属强 / 属抗那一块的行都在里面(行是同一份, 改了这边那边也变)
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
	_write_title()
	_level_label.text = "Lv.%d" % player.level
	var need := CharacterDB.exp_to_next(player.level)
	if need <= 0:
		_exp_label.text = I18n.t("MAX level")
	else:
		_exp_label.text = "%s / %s  ·  %s%%" % [I18n.num(player.exp), I18n.num(need), I18n.num(player.exp_ratio() * 100.0, 2)]
	_exp_mini.set_stats(player.level, player.exp, need)
	# 第一行是职业(职业表里的名字, 已翻译; 转职 / 觉醒之后跟着换)
	_set_row("class", player.class_title())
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
	# HP / MP 的恢复量: 每秒的回复量写成每分钟的(和 DNF 一样), 括号里是回复量的加成(百分数)
	_set_row("hp_regen", _per_min(player.hp_regen), int(roundf(float(b.get("hp_regen", 0.0)))))
	_set_row("mp_regen", _per_min(player.mp_regen), int(roundf(float(b.get("mp_regen", 0.0)))))
	# 暴击率 / 命中率 / 回避率: 总数, 括号里是装备 / 技能给的加成(同四维); 暴击伤害 = 配置的基数 + 加成
	var sealed := PactAffixes.steady(player) > 0
	_set_row("crit", _pct(player.crit_rate), 0 if sealed else int(roundf(float(b.get("crit", 0.0)))))
	_set_row("mcrit", _pct(player.magic_crit_rate), 0 if sealed else int(roundf(float(b.get("mcrit", 0.0)))))
	_set_row("crit_dmg", _pct(CharacterDB.crit_damage() + player.crit_damage), int(roundf(float(b.get("crit_dmg", 0.0)))))
	_set_row("hit", _pct(player.accuracy), int(roundf(float(b.get("hit", 0.0)))))
	_set_row("evasion", _pct(player.evasion), int(roundf(float(b.get("evasion", 0.0)))))
	# 异常状态抗性、每种属性的强化 / 抗性: 总数, 括号里是装备 / 技能给的加成(同四维)
	_set_row("ailment_resist", str(roundi(player.ailment_resist)), int(roundf(float(b.get("ailment_resist", 0.0)))))
	for id in ItemDB.ELEMENTS:
		_set_row("el_" + id, str(roundi(float(player.element_power.get(id, 0.0)))), int(roundf(float(b.get("el_" + id, 0.0)))))
		_set_row("res_" + id, str(roundi(float(player.element_resist.get(id, 0.0)))), int(roundf(float(b.get("res_" + id, 0.0)))))
	# 百分比类的只有加成, 没有基础值: 加成那一格写 +12%。攻速 / 移速两行算上渴战 / 虚弱给的那一截(见 Player.speed_bonus), 不然窗口里的数和实际的速度对不上
	for key in ["attack_speed", "cast_speed", "move_speed", "basic", "skill"]:
		_set_row(key, "", int(roundf(float(b.get(key, 0.0)) + player.speed_bonus(key))))
	# 最终冷却缩减(任务 67): 冷却缩减 + 冷却恢复速度合起来、算过 70% 上限的数——技能的冷却短了百分之几(负的 = 减益让它长了)。
	# 窗口只放得下这一行(再高就压着说明面板的街区那一行了), 冷却恢复速度单独的数在道具 / 增益的提示框里看
	_set_row("cdr", "", int(roundf(player.cooldown_reduction())))
	_table.queue_redraw()
	_elements.queue_redraw()

## 每秒的回复量写成每分钟的(DNF 的 HP恢复量 / MP恢复量 就是每分钟回多少)
static func _per_min(rate: float) -> String:
	return I18n.f("%s/min", [I18n.num(roundi(rate * 60.0))])

## 一个百分数写成的数值: 12.5 -> "13%"
static func _pct(value: float) -> String:
	return "%d%%" % roundi(value)

## 写一行的字: value 是数值。加成: 四维的行 bonus 不为 0 时写在括号里(正的绿、负的红), 为 0 什么都不写;
## 百分比类的行没有基础值, 加成那一格总是写出来(0 也写 +0%), 不然整行只剩一个名字;
## 有基础值的百分比行(暴击率 / 命中率 ...)括号里也是百分数
func _set_row(key: String, value: String, bonus := 0) -> void:
	var row: Dictionary = _rows[key]
	if row["value_slot"]:
		row["value"] = value
	var text := ""
	if not row["value_slot"]:
		text = ItemDB.format_stat(key, float(bonus))
	elif bonus != 0:
		text = "(%+d%s)" % [bonus, "%" if ItemDB.STAT_INFO[key]["kind"] == "pct" else ""]
	row["bonus"] = text
	row["color"] = UiKit.BAD if bonus < 0 else UiKit.GOOD

## 换了语言(I18n 换了语言之后会在场景树里找有这个方法的节点): 重写两个标题, 窗口里的行再刷新一遍。
## 属性表和经验条自己画字, I18n 会让它们重画
func retranslate() -> void:
	if _title == null:
		return
	_refresh_window()

## 人物的名字(窗口的标题; 还没接上人物的时候是职业表里的默认名)
func player_name() -> String:
	return player.player_name if player != null and is_instance_valid(player) else JobDB.default_name()

## 标题写人物的名字(不过翻译: 玩家起的名字原样显示); 名字太长、标题里放不下的, 鼠标停在标题上看全名
func _write_title() -> void:
	_title.text = player_name()
	_title.tooltip_text = player_name() if _name_trimmed() else ""

## 名字在标题那一格里放不下(比 NAME_WIDTH 宽, 后面省略了)
func _name_trimmed() -> bool:
	return _title.get_theme_font("font").get_string_size(player_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, _title.get_theme_font_size("font_size")).x > _title.size.x

# ---------------------------------------------------------------- 构建
## 右下角的经验条(开发时铺满底边): 不接鼠标(那一条在场地外面, 点不到东西)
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
	if not Game.dev_mode:
		_exp_bar.anchor_left = 1.0
		_exp_bar.offset_left = -240.0
		_exp_bar.offset_right = -BattleTrim.MARGIN
		_exp_bar.offset_top = -UiKit.BOTTOM - 31.0
		_exp_bar.offset_bottom = -UiKit.BOTTOM
	add_child(_exp_bar)

func _build_window() -> void:
	_window = PanelContainer.new()
	if Game.dev_mode:
		_window.add_theme_stylebox_override("panel", UiKit.panel_style())
	else:
		WardrobeTrim.panel(_window)
	_window.anchor_left = 0.0
	_window.anchor_right = 0.0
	_window.anchor_top = 1.0
	_window.anchor_bottom = 1.0
	_window.offset_left = WINDOW_LEFT
	_window.offset_bottom = -WINDOW_BOTTOM - (0 if Game.dev_mode else 9)
	_window.custom_minimum_size.x = WINDOW_WIDTH
	_window.grow_horizontal = Control.GROW_DIRECTION_END
	_window.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_window.visible = false
	add_child(_window)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4 if Game.dev_mode else 2)
	_window.add_child(box)

	var head := HBoxContainer.new()
	# 标题这一行是把整个窗口拖走的把手, 自己接鼠标; 里面的文字和弹簧不接鼠标, 按下才到得了这一行
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_child(head)
	_title = UiKit.label("", UiKit.KEY, 18, head)
	# 名字最多占 NAME_WIDTH 宽: 再长的后面省略号, 窗口不被它撑宽
	_title.custom_minimum_size = Vector2(NAME_WIDTH if Game.dev_mode else 145.0, 0.0)
	if not Game.dev_mode:
		_title.add_theme_color_override("font_color", WardrobeTrim.LIGHT)
		head.custom_minimum_size.y = 31
		_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if Game.dev_mode:
		_spring(head)
	_level_label = UiKit.label("Lv.1", UiKit.TEXT, 16, head)
	if not Game.dev_mode:
		_level_label.add_theme_color_override("font_color", WardrobeTrim.LIGHT)
		_level_label.add_theme_font_size_override("font_size", 14)
	var exp_row := HBoxContainer.new()
	box.add_child(exp_row)
	_exp_title = UiKit.label("EXP", UiKit.HINT, 13, exp_row)
	_spring(exp_row)
	_exp_label = UiKit.label("", UiKit.TEXT, 13, exp_row)
	_exp_mini = ExpBar.new()
	_exp_mini.compact = true
	_exp_mini.custom_minimum_size = Vector2(0, 8 if Game.dev_mode else 5)
	box.add_child(_exp_mini)

	# 属性表: 第一行是职业; 先四维(带括号里的加成), 再换算出来的能力; 最后是百分比类的几项: 攻速 / 施放速度 / 移速 / 普攻伤害 / 技能伤害只有加成,
	# 暴击率(物理 / 魔法)、暴击伤害、命中率、回避率、异常状态抗性是总数 + 括号里的加成; HP / MP 的恢复量也是(数值是每分钟的);
	# 最终冷却缩减(任务 67)只有加成
	_table = StatTable.new([
		["class", "Class", true, false],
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
		["hp_regen", "HP Regen", true, true],
		["mp_regen", "MP Regen", true, true],
		["attack_speed", "Attack Speed", false, true],
		["cast_speed", "Casting Speed", false, true],
		["move_speed", "Move Speed", false, true],
		["basic", "Basic Attack Damage", false, true],
		["skill", "Skill Damage", false, true],
		["crit", "Physical Critical Rate", true, true],
		["mcrit", "Magic Critical Rate", true, true],
		["crit_dmg", "Critical Damage", true, true],
		["hit", "Hit Rate", true, true],
		["evasion", "Evasion Rate", true, true],
		["cdr", "Final Cooldown Reduction", false, true],
		["ailment_resist", "Status Ailment Resistance", true, true],
	])
	box.add_child(_table)
	# 属强 / 属抗(任务 25): 四种属性各一行, 属强、属抗两列并排, 第一行是列标题。两块的行合在一起, _set_row 不用管行在哪一块
	_elements = ElementTable.new()
	box.add_child(_elements)
	_rows = _table.rows.duplicate()
	for key in _elements.rows:
		_rows[key] = _elements.rows[key]
	UiWindow.attach(self, _window, head, "character")

func _spring(parent: Container) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE   # 标题行里的弹簧: 不接鼠标, 按下留给把手
	parent.add_child(c)


## 属性表: 一列"名字 ...... 数值 (加成)"。自己画而不是摆 Label: Label 的高度是字号的 1.7 倍(12 号字一行 20 像素),
## 自己画行距可以收到 15, 20 行省出 100 像素。
## 每一行: {"label": 属性名的英文原文(翻译键, 画的时候翻译), "value": 数值的字, "bonus": 加成的字, "color": 加成的颜色,
##        "value_slot": 有没有数值这一格, "bonus_slot": 有没有加成这一格}
## (四维两样都有; 换算出来的能力只有数值; 攻速那些只有加成; 暴击率 / 命中率 / 回避率两样都有)
class StatTable extends Control:
	const SIZE := 12
	## 行距
	const PITCH := 15.0
	## 最右边写括号里加成的那一列多宽
	const BONUS_WIDTH := 50.0
	const GAP := 6.0
	## 基线离这一行顶多远
	const ASCENT := 12.0

	var rows: Dictionary = {}

	## p_rows: [[键, 名字, 有没有数值, 有没有加成], ...]
	func _init(p_rows: Array) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for r in p_rows:
			rows[r[0]] = {"label": r[1], "value": "", "bonus": "", "color": UiKit.GOOD, "value_slot": r[2], "bonus_slot": r[3]}
		custom_minimum_size = Vector2(0.0, PITCH * p_rows.size() if Game.dev_mode else 14 * p_rows.size() + 8)

	func _draw() -> void:
		var font := UiKit.font()
		var y := 0.0
		for key in rows:
			if not Game.dev_mode:
				if key in ["attack", "hp", "attack_speed", "crit"]:
					draw_line(Vector2(0, y + 1), Vector2(size.x, y + 1), Color(WardrobeTrim.GOLD, 0.42))
					y += 2
				_draw_stat(key, y)
				y += 14
				continue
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


	## 优先保留数值与加成的宽度，长名字单独适配。零加成不强调。
	func _draw_stat(key: String, y: float) -> void:
		var r: Dictionary = rows[key]
		var value: String = r.value
		var bonus: String = r.bonus
		var left := size.x
		if key == "class":
			draw_rect(Rect2(-4, y, size.x + 8, 14.0), Color(WardrobeTrim.GOLD, 0.14))
		elif rows.keys().find(key) % 2 == 1:
			draw_rect(Rect2(-4, y, size.x + 8, 14.0), Color(1, 1, 1, 0.033))
		if bonus != "":
			var w := maxf(43, UiKit.font().get_string_size(bonus, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x)
			left -= w
			WardrobeTrim.cell(self, Rect2(left, y, w, 14.0), bonus, WardrobeTrim.MUTED if bonus == "+0%" else r.color)
			left -= 3
		if value != "":
			var w := maxf(24, UiKit.font().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x)
			left -= w
			WardrobeTrim.cell(self, Rect2(left, y, w, 14.0), value, WardrobeTrim.LIGHT if key == "class" else WardrobeTrim.TEXT)
		WardrobeTrim.cell(self, Rect2(0, y, left - 4, 14.0), I18n.t(r.label), WardrobeTrim.MUTED, HORIZONTAL_ALIGNMENT_LEFT)


## 属强 / 属抗那一块(和 DNF 的属强 / 属抗一样): 第一行是两个列标题(Strengthening / Resistance), 下面四种属性各一行——
## "属性名   属强 (加成)   属抗 (加成)"。和 StatTable 一样自己画字(换语言的时候 I18n 让它重画);
## 行的键(el_fire / res_fire ...)和 _set_row 用的一样, 每一行的字段同 StatTable
class ElementTable extends Control:
	const SIZE := 12
	const PITCH := 15.0
	## 基线离这一行顶多远
	const ASCENT := 12.0
	## 最左边属性名那一列多宽; 剩下的宽度属强 / 属抗两列平分
	const NAME_WIDTH := 44.0
	## 每一列最右边写括号里加成的那一块多宽
	const BONUS_WIDTH := 44.0
	const GAP := 4.0

	var rows: Dictionary = {}

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for i in ItemDB.ELEMENTS.size():
			var id: String = ItemDB.ELEMENTS[i]
			for prefix in ["el_", "res_"]:
				rows[prefix + id] = {"label": ItemDB.ELEMENT_NAMES[i], "value": "", "bonus": "", "color": UiKit.GOOD, "value_slot": true, "bonus_slot": true}
		custom_minimum_size = Vector2(0.0, PITCH * float(ItemDB.ELEMENTS.size() + 1))

	func _draw() -> void:
		var font := UiKit.font()
		var col := (size.x - NAME_WIDTH) * 0.5
		if not Game.dev_mode:
			draw_rect(Rect2(-4, 0, size.x + 8, PITCH), Color(WardrobeTrim.GOLD, 0.14))
			for i in ItemDB.ELEMENTS.size():
				var shade := [Color("ff9770"), Color("84d6ff"), Color("ffe18a"), Color("c29aff")]
				UiKit.draw_compass(self, Vector2(5, (i + 1.5) * PITCH), 5, shade[i])
		draw_string(font, Vector2(NAME_WIDTH, ASCENT), I18n.t("Strengthening"), HORIZONTAL_ALIGNMENT_RIGHT, col, SIZE, UiKit.HINT)
		draw_string(font, Vector2(NAME_WIDTH + col, ASCENT), I18n.t("Resistance"), HORIZONTAL_ALIGNMENT_RIGHT, col, SIZE, UiKit.HINT)
		var y := PITCH
		for id in ItemDB.ELEMENTS:
			var start := 0 if Game.dev_mode else 14
			draw_string(font, Vector2(start, y + ASCENT), I18n.t(rows["el_" + id]["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, UiKit.HINT)
			_cell(font, Vector2(NAME_WIDTH, y), col, rows["el_" + id])
			_cell(font, Vector2(NAME_WIDTH + col, y), col, rows["res_" + id])
			y += PITCH

	## 一格: 数值靠右(加成那一块的左边), 括号里的加成写在这一列的最右边(没有加成不写)
	func _cell(font: Font, at: Vector2, col: float, r: Dictionary) -> void:
		if r["value"] != "":
			draw_string(font, at + Vector2(col - BONUS_WIDTH - GAP - 40.0, ASCENT), r["value"], HORIZONTAL_ALIGNMENT_RIGHT, 40.0, SIZE, UiKit.TEXT)
		if r["bonus"] != "":
			draw_string(font, at + Vector2(col - BONUS_WIDTH, ASCENT), r["bonus"], HORIZONTAL_ALIGNMENT_RIGHT, BONUS_WIDTH, SIZE, r["color"])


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

	## 填了多少(0 ~ 1); 已经是最高级(needed <= 0)是满的
	func ratio() -> float:
		return 1.0 if needed <= 0 else clampf(float(exp) / float(needed), 0.0, 1.0)

	## 画出来的两段字(测试 / 截图用): 中间的百分比、右边的"这一级已有的 / 这一级要的", 数按当前语言的写法(I18n.num)。
	## 已经是最高级时百分比写 MAX, 右边什么都不写
	func percent_text() -> String:
		return "MAX" if needed <= 0 else I18n.num(ratio() * 100.0, 2) + "%"

	func count_text() -> String:
		return "" if needed <= 0 else "%s / %s" % [I18n.num(exp), I18n.num(needed)]

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if not compact and not Game.dev_mode:
			var track := Rect2(0, 21, size.x, 6)
			var edge := BattleTrim.bevel(track.grow(1.0), 3.0)
			draw_colored_polygon(edge, BattleTrim.INK)
			BattleTrim.line(self, edge, BattleTrim.GOLD)
			if ratio() > 0.0:
				UiKit.draw_fill(self, "exp", Rect2(1, 22, (size.x - 2) * ratio(), 4), FILL)
			BattleTrim.text(self, Rect2(0, 0, 98, 20), "EXP  " + percent_text(), 12, BattleTrim.BRIGHT, HORIZONTAL_ALIGNMENT_LEFT)
			BattleTrim.text(self, Rect2(98, 0, size.x - 98, 20), count_text(), 12, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
			return
		draw_rect(r, Color(0.05, 0.06, 0.1, 0.86))
		var slot := Rect2(0.0 if compact else CAP, 1.0, r.size.x - (0.0 if compact else CAP) - 1.0, r.size.y - 2.0)
		draw_rect(slot, Color(0.10, 0.11, 0.16, 0.95))
		var k := ratio()
		if k > 0.0:
			var fill := Rect2(slot.position, Vector2(maxf(slot.size.x * k, 2.0), slot.size.y))
			UiKit.draw_fill(self, "exp", fill, FILL)
		if compact:
			return
		var font := UiKit.font()
		var baseline := Vector2(0.0, (r.size.y + 11.0) * 0.5 - 3.0)
		_outline_text(font, baseline + Vector2(0.0, 0.0), "Lv.%d" % level, HORIZONTAL_ALIGNMENT_CENTER, CAP, UiKit.KEY)
		_outline_text(font, baseline + Vector2(slot.position.x, 0.0), percent_text(), HORIZONTAL_ALIGNMENT_CENTER, slot.size.x, UiKit.TEXT)
		var count := count_text()
		if count == "":
			return
		var w := font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		_outline_text(font, baseline + Vector2(slot.end.x - w - 6.0, 0.0), count, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.HINT)

	func _outline_text(font: Font, at: Vector2, text: String, align: int, width: float, color: Color) -> void:
		draw_string_outline(font, at, text, align, width, 11, 3, Color(0, 0, 0, 0.9))
		draw_string(font, at, text, align, width, 11, color)
