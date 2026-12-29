class_name ItemSlot
extends Control
## 物品栏 / 纸娃娃 / 快捷栏上的一格: 画图标、数量、稀有度边框, 鼠标悬停时高亮, 冷却中盖一层暗色。
## 普通模式的装备格保留稀有度和各类角标，图集从 RealmArt 读取。
## 只负责显示和把鼠标事件报上去; 格子里有什么、能不能放由 ItemUI 问 Inventory, 这里不决定。
## 角上的强化等级: 普通的 +3 是金色, 增幅的(打了红字的装备, 任务 84)是红色——DNF 的"红字装备"; 增幅书选装备的时候能打的格子描一圈红框(targetable)。
## 带随机词条的装备左上角画小圆点，筛选关注标记在左下角，收藏锁在右下角。大堆叠简写，完整数量在提示框里。

## Alt + 右键请求试穿，背包外不触发常规操作。
signal insight_requested(slot: ItemSlot)
## Ctrl + 右键单独上报，避免触发普通穿脱或使用。
signal favorite_requested(slot: ItemSlot)
## 按下。mouse_button = 左键 / 右键, shift = 按着 Shift
signal clicked(slot: ItemSlot, mouse_button: MouseButton, shift: bool)
## 松开。按下时鼠标被这个格子抓住, 所以即使鼠标已经移到别的格子上, 松开还是这里报
signal released(slot: ItemSlot, mouse_button: MouseButton)
## 鼠标移进来 / 移出去
signal hover_changed(slot: ItemSlot, over: bool)

## 格子的边长(界面按它排)
const SIZE := 48.0
## 图标在格子里占多大
const ICON := 40.0
## 空格里的灰字(部位名)的字号 / 颜色
const CAPTION_SIZE := 10
const CAPTION_COLOR := Color(0.62, 0.66, 0.76, 0.8)

var stack: ItemStack = null:
	set(value):
		stack = value
		queue_redraw()
## 空格时写在格子中间的灰字: 部位名的英文原文(翻译键), 画的时候才翻译
var caption := ""
## 左上角的小字(快捷栏的数字键)
var key_label := ""
## 只在游玩时的常驻药品和技能栏绘制铜框，物品栏、技能树、拖动影子保持原来的交互矩形。
var combat_slot := false
var wardrobe_slot := false
var tracked := false
var reason := "":
	set(value):
		if reason != value:
			reason = value
			queue_redraw()
## 正被拿在手里(来源格): 图标画成半透明
var held := false:
	set(value):
		held = value
		queue_redraw()
## 还要冷却多久(秒), > 0 时盖一层暗色并显示秒数
var cooldown := 0.0:
	set(value):
		# 差一点点不重画; 但"还有没有冷却"变了一定要跟上: 冷却到点的那一帧 end - now 会剩一个 1e-13 那样的浮点残差(按施放那一帧的帧数算, 约两成),
		# 下一帧才是真正的 0——0 和残差约等于相等, 只看约等的话这一格就一直画着"1 秒"、直到下次再用(任务 55 查出来的)
		if not is_equal_approx(value, cooldown) or (value > 0.0) != (cooldown > 0.0):
			cooldown = value
			queue_redraw()
## 冷却一共多久(秒), 决定暗色盖住多大一块
var cooldown_total := 1.0
## 可复用的锁定外观，普通背包不使用锁格
var locked := false:
	set(value):
		if value != locked:
			locked = value
			queue_redraw()
## 增幅书正选着装备、这一格能打上红字(任务 84): 描一圈红框
var targetable := false:
	set(value):
		if value != targetable:
			targetable = value
			queue_redraw()
## 增幅的装备角上的强化等级 / 选装备时的红框的颜色
const RED_LETTER := Color("ff6a6a")

var _over := false
const OPEN_BG := Color(0.10, 0.11, 0.16, 0.95)       ## 开着的格子的底色
const LOCKED_BG := Color(0.045, 0.05, 0.085, 0.92)   ## 锁着的格子的底色(暗一截)
var _bg := StyleBoxFlat.new()
## 锁定时使用独立底色，避免影响普通格子
var _locked_bg := StyleBoxFlat.new()
var _frame := StyleBoxFlat.new()
var _shade := StyleBoxFlat.new()

func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bg.set_corner_radius_all(5)
	_bg.bg_color = OPEN_BG
	_locked_bg.set_corner_radius_all(5)
	_locked_bg.bg_color = LOCKED_BG
	_frame.set_corner_radius_all(5)
	_frame.set_border_width_all(1)
	_shade.set_corner_radius_all(5)
	_shade.bg_color = Color(0.0, 0.0, 0.0, 0.62)

func _ready() -> void:
	mouse_entered.connect(_set_over.bind(true))
	mouse_exited.connect(_set_over.bind(false))

func _set_over(over: bool) -> void:
	_over = over
	queue_redraw()
	hover_changed.emit(self, over)

func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
		return
	accept_event()
	if mb.pressed and mb.alt_pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		insight_requested.emit(self)
	elif mb.pressed and mb.ctrl_pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		favorite_requested.emit(self)
	elif mb.pressed:
		clicked.emit(self, mb.button_index, mb.shift_pressed)
	else:
		released.emit(self, mb.button_index)

## 这一格的底色(锁着的暗一截)。无头模式跑不到 _draw, 所以从这里问
func _background() -> StyleBoxFlat:
	return _locked_bg if locked else _bg

## 全程整数运算，避免 64 位堆叠在缩写时被舍入到更高一档。
@warning_ignore("integer_division")
static func compact_count(n: int) -> String:
	if n < 10000:
		return str(n)
	var chinese := I18n.current().begins_with("zh")
	var unit := 10000 if chinese else 1000
	var suffix := ["", "万", "亿", "兆", "京"] if chinese else ["", "K", "M", "B", "T", "Qa", "Qi"]
	var i := 0
	var tenth := 0
	while n >= unit:
		tenth = (n % unit) / (unit / 10)
		n /= unit
		i += 1
	return ("%d.%d" % [n, tenth] if n < 10 and tenth > 0 else str(n)) + suffix[i]

func _quick_item() -> void:
	var has := stack != null and stack.def != null
	var inner := BattleTrim.slot(self, has, _over, true)
	if has:
		var icon := RealmArt.item_icon(stack.def)
		if icon != null:
			var k := (size.x - 7.0) / maxf(icon.get_width(), icon.get_height())
			var extent := icon.get_size() * k
			draw_texture_rect(icon, Rect2((size - extent) * 0.5, extent), false, Color(Color.WHITE, 0.3 if held else 1.0))
		BattleTrim.shade(self, inner, cooldown, cooldown_total)
		if stack.count > 1:
			BattleTrim.text(self, Rect2(-1, size.y - 18, size.x, 15), compact_count(stack.count), 12, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	BattleTrim.key(self, key_label, true, has or _over)

func _draw() -> void:
	if combat_slot and not locked:
		_quick_item()
		return
	var rect := Rect2(Vector2.ZERO, size)
	var has := stack != null and stack.def != null
	if wardrobe_slot:
		var rarity := ItemDB.rarity_color(stack.def.rarity) if has else Color.TRANSPARENT
		WardrobeTrim.well(self, locked, not caption.is_empty(), rarity, _over)
		if locked:
			return
	elif locked:
		draw_style_box(_locked_bg, rect)
		UiKit.draw_lock(self, Vector2(size.x * 0.5, size.y * 0.5 + 12.0), Color(0.62, 0.66, 0.76, 0.6), 2.4)
		if _over:
			draw_rect(rect.grow(-0.75), Color(1.0, 1.0, 1.0, 0.25), false, 1.5)
		return
	else:
		draw_style_box(_bg, rect)
	if has and not wardrobe_slot:
		var tint := ItemDB.rarity_color(stack.def.rarity)
		_frame.bg_color = Color(tint, 0.10)
		_frame.border_color = Color(tint, 0.85)
		draw_style_box(_frame, rect)
	var font := UiKit.font()
	if has:
		var tex := RealmArt.item_icon(stack.def) if wardrobe_slot else UiKit.icon(stack.def.icon)
		if tex != null:
			var extent := size.x - 6 if wardrobe_slot else ICON
			var k := extent / maxf(tex.get_width(), tex.get_height())
			var icon_size := tex.get_size() * k
			# 磨损了(耐久 0)的装备图标泛红
			var color := Color(1.0, 0.6, 0.6) if stack.is_broken() else Color.WHITE
			var area := Rect2((size - icon_size) * 0.5, icon_size)
			var opacity := Color(color, 0.3 if held else 1.0)
			if wardrobe_slot and tex is AtlasTexture:
				BattleTrim.picture(self, tex, area, BattleTrim.bevel(area, 4.5), opacity)
			else:
				draw_texture_rect(tex, area, false, opacity)
		if stack.count > 1:
			BattleTrim.text(self, Rect2(0, size.y - 19, size.x - 4, 17), compact_count(stack.count), 14, UiKit.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
		if not reason.is_empty():
			var pin := Vector2(10, size.y - 10)
			draw_circle(pin, 8, Color("191423", 0.93))
			UiKit.draw_compass(self, pin, 6.5, LootFilter.TRACK_COLOR if tracked else WardrobeTrim.LIGHT)
		if shows_favorite():
			draw_favorite(self, size - Vector2(10, 10))
		if stack.plus > 0:
			# 强化等级(和 DNF 一样写在图标的角上); 增幅的装备是红字(任务 84)
			draw_string_outline(font, Vector2(0.0, 15.0), plus_text(), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 4.0, 13, 4, Color(0, 0, 0, 0.9))
			draw_string(font, Vector2(0.0, 15.0), plus_text(), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 4.0, 13, RED_LETTER if stack.amplified() else UiKit.KEY)
		if stack.amplified() and stack.plus <= 0:
			# 刚打了红字还没增幅: 角上一个红点
			draw_circle(Vector2(size.x - 7.0, 7.0), 3.0, RED_LETTER)
		if shows_affixes():
			# 带随机词条的装备(任务 85): 左上角一个小圆点
			draw_circle(Vector2(7.0, 7.0), 3.0, UiKit.AFFIX)
	elif caption != "":
		_draw_caption(font)
	if key_label != "":
		draw_string_outline(font, Vector2(5.0, 15.0), key_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0, 0, 0, 0.9))
		draw_string(font, Vector2(5.0, 15.0), key_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiKit.KEY)
	if cooldown > 0.0:
		# 暗色从下往上退去: 剩得越多盖得越多
		var k := clampf(cooldown / maxf(cooldown_total, 0.01), 0.0, 1.0)
		draw_style_box(_shade, Rect2(Vector2(0.0, size.y * (1.0 - k)), Vector2(size.x, size.y * k)))
		var text := "%d" % ceili(cooldown)
		draw_string_outline(font, Vector2(0.0, size.y * 0.5 + 7.0), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, 4, Color(0, 0, 0, 0.9))
		draw_string(font, Vector2(0.0, size.y * 0.5 + 7.0), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, Color.WHITE)
	if targetable:
		draw_rect(rect.grow(-1.25), RED_LETTER, false, 2.5)   # 增幅书选装备: 能打的格子(任务 84)
	if _over and not wardrobe_slot:
		draw_rect(rect.grow(-0.75), Color(1.0, 1.0, 1.0, 0.55), false, 1.5)

func shows_favorite() -> bool:
	return stack != null and stack.favorite

## 仓库和背包使用同一枚青色锁。at 为中心，直径 16。
static func draw_favorite(c: CanvasItem, at: Vector2) -> void:
	c.draw_circle(at, 8, Color("10202c", 0.98))
	UiKit.draw_lock(c, at + Vector2(0, 5), Color("81f6df"))
	c.draw_circle(at + Vector2(0, 1.5), 1.15, Color("10202c"))

## 右上角的强化等级("+3"); 没强化是空串(测试 / 截图用)
func plus_text() -> String:
	return "+%d" % stack.plus if stack != null and stack.plus > 0 else ""

## 这一格的装备带随机词条吗(任务 85): 带的左上角画一个小圆点。测试靠它查"该不该画"
func shows_affixes() -> bool:
	return stack != null and not stack.affixes.is_empty()

## 空格里的灰字(按当前语言翻译)。一格放不下的(比如 "Magic Stone")在最后一个空格处拆成两行
func _draw_caption(font: Font) -> void:
	var text := I18n.t(caption)
	var too_long := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, CAPTION_SIZE).x > size.x - 8.0
	if not too_long or not text.contains(" "):
		draw_string(font, Vector2(0.0, size.y * 0.5 + 4.0), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, CAPTION_SIZE, CAPTION_COLOR)
		return
	var cut := text.rfind(" ")
	draw_string(font, Vector2(0.0, size.y * 0.5 - 3.0), text.substr(0, cut), HORIZONTAL_ALIGNMENT_CENTER, size.x, CAPTION_SIZE, CAPTION_COLOR)
	draw_string(font, Vector2(0.0, size.y * 0.5 + 10.0), text.substr(cut + 1), HORIZONTAL_ALIGNMENT_CENTER, size.x, CAPTION_SIZE, CAPTION_COLOR)
