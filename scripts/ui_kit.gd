class_name UiKit
extends RefCounted
## 用代码搭界面时各个界面共用的几样: 颜色、面板样式、文字、按钮, 底部那一排的几何(bottom_row), 提示框跟着鼠标的摆法(place_tooltip),
## 没解锁的东西上画的小锁(draw_lock), NPC 头顶的任务记号(draw_quest_mark), 任务种类的颜色(quest_color)。窗口自己的位置(拖动、记住、提到最前)在 UiWindow。

const HINT := Color("9aa6bf")
const KEY := Color("ffd96a")
const TEXT := Color("e1e6f0")
const GOOD := Color("8ee6a0")
const BAD := Color("ff7a7a")
## 生命值条红、法力值条蓝(和 DNF 一样): HUD 的状态条和 "+N HP" / "+N MP" 的飘字共用
const HP_COLOR := Color("e5484d")
const MP_COLOR := Color("3e8ef7")

## 面板四周的留白(见 panel_style)
const PANEL_SIDE := 14.0
const PANEL_TOP := 10.0
const PANEL_BOTTOM := 12.0

## 底部那一排(和 DNF 一样, 整体居中): 左边物品快捷栏(ItemUI), 中间生命值 / 法力值 / 特殊能力条(HUD), 右边技能栏(SkillUI)。
## 三块是同一种面板、一样高(ROW_HEIGHT), 底边离屏幕底 BOTTOM; 它的下面贴着屏幕底是经验条(CharacterUI)。
## 每一块的横向位置由 bottom_row() 算, 各自 place_in_row() 摆上去
const BOTTOM := 22.0
## 三块之间的缝 / 中间那一块(三条状态条)里面多宽
const ROW_GAP := 8.0
const VITALS_WIDTH := 300.0
## 快捷栏 / 技能栏一排格子之间的缝
const SLOT_GAP := 4.0
## 底部那一排的面板多高: 一格(ItemSlot.SIZE)+ 面板上下的留白
const ROW_HEIGHT := ItemSlot.SIZE + PANEL_TOP + PANEL_BOTTOM
## 技能 / 人物 / 物品栏三个窗口的底边离屏幕底多远: 底部那一排的上面再留 12
const WINDOW_BOTTOM := BOTTOM + ROW_HEIGHT + 12.0

## 图标路径 -> 纹理
static var _icons: Dictionary = {}

## 道具图标的纹理, 按路径缓存(物品栏的格子和地上的物品共用)
static func icon(path: String) -> Texture2D:
	if not _icons.has(path):
		_icons[path] = load(path) if path != "" else null
	return _icons[path]

## 深色的圆角面板。border 的 alpha > 0 时加一圈这种颜色的细边
static func panel_style(border := Color.TRANSPARENT) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.1, 0.86)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = PANEL_SIDE
	sb.content_margin_right = PANEL_SIDE
	sb.content_margin_top = PANEL_TOP
	sb.content_margin_bottom = PANEL_BOTTOM
	if border.a > 0.0:
		sb.border_color = border
		sb.set_border_width_all(1)
	return sb

## 一排 count 个格子(之间隔 SLOT_GAP)连面板左右留白一起多宽: 底部那一排两头的两块
static func bar_width(count: int) -> float:
	return PANEL_SIDE * 2.0 + count * (ItemSlot.SIZE + SLOT_GAP) - SLOT_GAP

## 底部那一排每一块的横向位置: 相对屏幕正中的 x(负数在正中左边), 高度没有算(是 0)。
## 三块按 物品快捷栏 | 状态条 | 技能栏 从左到右挨着排, 整排居中: {"items": Rect2, "vitals": Rect2, "skills": Rect2}
static func bottom_row() -> Dictionary:
	var item_w := bar_width(Inventory.QUICK_SIZE)
	var vitals_w := PANEL_SIDE * 2.0 + VITALS_WIDTH
	var skill_w := bar_width(SkillBook.SLOT_COUNT)
	var left := -(item_w + vitals_w + skill_w + ROW_GAP * 2.0) * 0.5
	return {
		"items": Rect2(left, 0.0, item_w, 0.0),
		"vitals": Rect2(left + item_w + ROW_GAP, 0.0, vitals_w, 0.0),
		"skills": Rect2(left + item_w + ROW_GAP + vitals_w + ROW_GAP, 0.0, skill_w, 0.0),
	}

## 把 control 摆到底部那一排里 rect 那一块的位置(bottom_row() 里的一项): 横向跟着屏幕正中, 底边离屏幕底 BOTTOM, 往上长
static func place_in_row(control: Control, rect: Rect2) -> void:
	control.anchor_left = 0.5
	control.anchor_right = 0.5
	control.anchor_top = 1.0
	control.anchor_bottom = 1.0
	control.offset_left = rect.position.x
	control.offset_right = rect.end.x
	control.offset_bottom = -BOTTOM
	control.grow_vertical = Control.GROW_DIRECTION_BEGIN

## 一行文字。parent 不为空就加进去
static func label(text: String, color := TEXT, size := 14, parent: Container = null) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if parent != null:
		parent.add_child(label)
	return label

## 一个不抢键盘焦点的按钮: 焦点留在游戏上, 空格 / 回车不会被按钮吃掉
static func button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	return b

## 提示框跟着鼠标走(物品栏 / 技能 / 商店借去的那个): 默认摆在鼠标右下 18 px 处, 右边放不下翻到左边。
## 下面放不放得下按窗口带的底边算(616, 见 WINDOW_BOTTOM), 不按屏幕底: 放不下就翻到鼠标上面——
## 提示框不去压窗口最下面的操作提示和底部那一排(商店货单最下面几行的提示框以前翻在下面, 盖住了它们)
static func place_tooltip(tooltip: Control, mouse: Vector2) -> void:
	var view := tooltip.get_viewport_rect().size
	var pos := mouse + Vector2(18.0, 18.0)
	if pos.x + tooltip.size.x > view.x:
		pos.x = mouse.x - tooltip.size.x - 18.0
	if pos.y + tooltip.size.y > view.y - WINDOW_BOTTOM:
		pos.y = mouse.y - tooltip.size.y - 18.0
	tooltip.position = pos

## 一个键帽(深底 + 细边 + 键名), 画在 canvas 上: 地上的物品 / 开店的 NPC 头顶那个"按 X"的提示。
## r = 键帽的矩形(canvas 的局部坐标), key = 键名(从输入映射里读, 见 SkillDB.action_key)
static func draw_key_badge(canvas: CanvasItem, r: Rect2, key: String) -> void:
	canvas.draw_rect(r, Color(0.07, 0.08, 0.12, 0.92))
	canvas.draw_rect(r, KEY, false, 1.0)
	canvas.draw_string(ThemeDB.fallback_font, Vector2(r.position.x, r.position.y + 12.0), key, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, KEY)

## NPC 头顶的任务记号(和 DNF 一样, 有任务的 NPC 头上有标): 一个小圆里一个字——能接的是金色的 !, 能在这儿交的是金色的 ?,
## 接着但还没够的是灰的 ?(mark 是 QuestLog.Mark)。at = 圆心(canvas 的局部坐标)。小地图上那个大一点的也用它画
static func draw_quest_mark(canvas: CanvasItem, at: Vector2, mark: int, k := 1.0) -> void:
	var color := Color("8a90a2") if mark == QuestLog.Mark.PROGRESS else KEY
	canvas.draw_circle(at, 8.0 * k, Color(0.07, 0.08, 0.12, 0.92))
	canvas.draw_arc(at, 8.0 * k, 0.0, TAU, 20, color, 1.5 * k)
	var text := "!" if mark == QuestLog.Mark.AVAILABLE else "?"
	var font := ThemeDB.fallback_font
	var size := int(13.0 * k)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	canvas.draw_string(font, at + Vector2(-w * 0.5, 4.5 * k), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

## 任务种类的颜色(QuestDef.Kind): 主线金色(和键帽 / 标题一个颜色)、支线白色、每日蓝色、可重复的绿色。任务窗口 / 追踪栏里任务的名字用它
static func quest_color(kind: int) -> Color:
	match kind:
		QuestDef.Kind.MAIN:
			return KEY
		QuestDef.Kind.DAILY:
			return Color("7cb8ff")
		QuestDef.Kind.REPEAT:
			return GOOD
	return TEXT

## 一把小锁(9 x 10 像素的 k 倍): 世界地图上没解锁的难度 / 区域 / 地牢上画的, 物品栏里锁着的格子中间也画它。
## at = 锁底边的正中(canvas 的局部坐标), k = 放大几倍
static func draw_lock(canvas: CanvasItem, at: Vector2, color: Color, k := 1.0) -> void:
	canvas.draw_rect(Rect2(at.x - 4.5 * k, at.y - 7.0 * k, 9.0 * k, 7.0 * k), color)
	canvas.draw_arc(at + Vector2(0.0, -7.0 * k), 3.0 * k, PI, TAU, 12, color, 1.5 * k, true)
