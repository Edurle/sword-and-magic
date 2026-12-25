class_name BigBar
extends Control
## HUD 的零件: HUD._build_big_bar 建, _update_big_bar 每帧换跟着的怪; 测试 / 截图从 HUD.big_bar 拿到它
## 精英 / Boss 的大血条: 游玩时顶部居中，开发时位于底部三栏上方。一次只跟着一只怪: 上面一行左边是身份 + 等级 + 名字,
## 右边是"现在 / 上限"; 下面是它的生命条, 分几层、一层一种颜色都和头顶的条是同一个画法(MonsterTag.draw_hp_bar)。
## 文字和条都是画的, 画的时候才翻译: 换了语言 I18n 让它重画。不接鼠标

const WIDTH := 460.0
## 底边离底部那一排的顶多远
const GAP_ABOVE_ROW := 8.0
## 生命条每一层多高 / 层与层之间隔多少; 上面文字那一行多高, 它和条之间隔多少
const ROW := 10.0
const ROW_GAP := 2.0
const TEXT_ROW := 20.0
const TEXT_SIZE := 14
## 字和条离面板的边多远
const PAD := 12.0

static var _style: StyleBox = null

## 跟着哪只怪; null / 已经释放了 = 收起来
var monster: Monster = null

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	_layout()
	visible = false

## 换成跟着 value(null = 收起来)。还是同一只时只重画(生命每帧都可能变), 换了才重新摆
func set_monster(value: Monster) -> void:
	if not is_instance_valid(value) and not is_instance_valid(monster):
		return   # 一直没有跟着的怪(整条收着): 界面每帧都设一遍, 不用重新摆
	var same := is_instance_valid(value) and is_instance_valid(monster) and monster == value
	monster = value
	visible = is_instance_valid(monster)
	if not same:
		_layout()
	queue_redraw()

## 画出来的三段字(已翻译, 画的时候现拼): 身份(BOSS / ELITE)、"  Lv.等级  名字"、"现在 / 上限"。没有跟着的怪时都是空串
func label() -> String:
	if not is_instance_valid(monster):
		return ""
	return I18n.t("BOSS") if monster.rank == Monster.Rank.BOSS else I18n.t("ELITE")

func title() -> String:
	if not is_instance_valid(monster):
		return ""
	return "  Lv.%d  %s" % [monster.level, I18n.t(monster.display_name)]

func count_text() -> String:
	if not is_instance_valid(monster):
		return ""
	return "%d / %d" % [maxi(monster.hp, 0), monster.max_hp]

## 面板多高: 上面留白 + 文字那一行 + 条(几层)+ 下面留白
static func height(bars: int) -> float:
	var rows := float(maxi(bars, 1))
	return UiKit.PANEL_TOP + TEXT_ROW + 4.0 + rows * ROW + (rows - 1.0) * ROW_GAP + UiKit.PANEL_BOTTOM

## 底边贴在底部那一排的上面, 往上长到跟着的怪的生命有几层那么高
func _layout() -> void:
	if not Game.dev_mode:
		anchor_top = 0.0
		anchor_bottom = 0.0
		var rows := maxi(monster.hp_bars(), 1) if is_instance_valid(monster) else 1
		offset_top = 9.0
		offset_bottom = offset_top + 26 + rows * 6
		return
	offset_bottom = -(UiKit.BOTTOM + UiKit.ROW_HEIGHT + GAP_ABOVE_ROW)
	offset_top = offset_bottom - height(monster.hp_bars() if is_instance_valid(monster) else 1)

func _draw() -> void:
	if not Game.dev_mode:
		if is_instance_valid(monster):
			_draw_boss()
		return
	if _style == null:
		_style = UiKit.panel_style()
	draw_style_box(_style, Rect2(Vector2.ZERO, size))
	if not is_instance_valid(monster):
		return
	var font := UiKit.font()
	# 基线: 14 号字的大写高约 10 像素, 让它在 20 像素高的那一行里上下居中
	var baseline := Vector2(PAD, UiKit.PANEL_TOP + 15.0)
	var rank := label()
	_text(font, baseline, rank, MonsterTag.rank_color(monster.rank))
	var w := font.get_string_size(rank, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
	var name := title()
	_text(font, baseline + Vector2(w, 0.0), name, MonsterTag.WHITE)
	var count := count_text()
	var cw := font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
	_text(font, Vector2(size.x - PAD - cw, baseline.y), count, UiKit.TEXT)
	var rows := maxi(monster.hp_bars(), 1)
	var bar := Rect2(PAD, UiKit.PANEL_TOP + TEXT_ROW + 4.0, size.x - PAD * 2.0, float(rows) * ROW + float(rows - 1) * ROW_GAP)
	MonsterTag.draw_hp_bar(self, bar, monster, ROW_GAP)

## 带黑边的一行字
func _text(font: Font, at: Vector2, text: String, color: Color) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, 3, Color(0, 0, 0, 0.9))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, color)

## 保留每一层的血量比例，顶部窄条给脚下预警腾出空间。
func _draw_boss() -> void:
	var bar := Rect2(PAD, 22, size.x - PAD * 2, size.y - 24)
	var backing := BattleTrim.bevel(Rect2(0, 0, size.x, size.y), 10)
	draw_colored_polygon(backing, Color("201420", 0.9))
	BattleTrim.line(self, backing, BattleTrim.GOLD, 1.4)
	var rank := label()
	var count := count_text()
	var rw := UiKit.font().get_string_size(rank, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var cw := UiKit.font().get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 3
	BattleTrim.text(self, Rect2(PAD, 1, rw + 1, 21), rank, 13, MonsterTag.rank_color(monster.rank))
	BattleTrim.text(self, Rect2(PAD + rw + 4, 1, bar.size.x - rw - cw - 8, 21), title(), 14, BattleTrim.BRIGHT, HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(self, Rect2(bar.end.x - cw, 1, cw, 21), count, 13, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	MonsterTag.draw_hp_bar(self, bar, monster, 1.0)
	for x in [1.0, size.x - 1.0]:
		var center := Vector2(x, size.y * 0.5)
		UiKit.draw_compass(self, center, 12, BattleTrim.INK)
		UiKit.draw_compass(self, center, 10, BattleTrim.BRIGHT)
		UiKit.draw_compass(self, center, 6, BattleTrim.BRONZE)
