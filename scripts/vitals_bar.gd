class_name VitalsBar
extends Control
## HUD 的零件: HUD._build_vitals / _sync_special_bar 建(HP / MP / 特殊能力三条), HUD._process 每帧改数; 测试 / 截图从 HUD 的 hp_bar / mp_bar / special_bar 拿到它
## 游玩时在头像右边，开发布局在底部居中。每一条状态条: 深色的槽, 左边写它是什么(HP / MP / 特殊能力的名字), 彩色的填充, 右边写 "现在 / 上限"。
## 特殊能力条还能带着档位的分界(marks: 条填到哪儿换一档, 画成细线); 过热的时候整条填满、换成过热的颜色, 左边写 Overheated、右边写还剩几秒
## (见 Player.is_overheated); 渴战 / 虚弱的时候(见 Player.is_bloodthirsty / is_weakened)也是左边写状态、右边写还剩几秒: 渴战换成渴战的颜色、
## 条还是战意(花掉了就看得出少了一截), 虚弱换成灰蓝、条从满往空退(画的是虚弱还剩多久——战意本身是空的, 不然只是一根空槽)。
## 文字自己画(条才 14 像素高, 摆 Label 放不下)。caption 是翻译键时画的时候才翻译, 所以换语言后 I18n 让它重画就够了;
## 画出来的字测试 / 截图从 caption_text / count_text 读

const HEIGHT := 14.0
## 和下一条之间隔多少
const GAP := 3
const TEXT_SIZE := 11
## 左右两头的字离边多远
const PAD := 7.0

## 左边的字: HP / MP, 或者特殊能力名字的英文原文
## 职业条达到一箭的花费时提示当前重击键。
var shot_cost := 0
var caption := ""
## caption 是不是翻译键
var translated := false
## 填充的颜色
var color := Color.WHITE:
	set(value):
		if value != color:
			color = value
			queue_redraw()
## 这一条是哪条(界面的皮肤 bars 里的键: hp / mp; 特殊能力条是 "")——配了填充图的用图, 见 UiKit.draw_fill
var skin_key := ""
## 攒满的时候描一圈亮边(特殊能力条: 攒够了才放得出要消耗它的技能)
var glow_when_full := false
## 档位的分界(条的 0.0 ~ 1.0; 特殊能力条按档位改伤害的那种才有, 见 CharacterDB.Special.marks)
var marks: Array[float] = []:
	set(value):
		if value != marks:
			marks = value.duplicate()
			queue_redraw()
## 过热还剩几秒(> 0 = 过热中, 见 Player.overheat_left)
var overheat_left := 0.0:
	set(value):
		if value != overheat_left:
			overheat_left = value
			queue_redraw()
## 渴战还剩几秒(> 0 = 渴战中, 见 Player.bloodthirst_left)
var thirst_left := 0.0:
	set(value):
		if value != thirst_left:
			thirst_left = value
			queue_redraw()
## 虚弱还剩几秒 / 一共几秒(> 0 = 虚弱中, 见 Player.weakened_left): 条按它俩的比从满往空退
var weak_left := 0.0:
	set(value):
		if value != weak_left:
			weak_left = value
			queue_redraw()
var weak_total := 0.0:
	set(value):
		if value != weak_total:
			weak_total = value
			queue_redraw()
var value := 0:
	set(v):
		if v != value:
			value = v
			queue_redraw()
## 上限; <= 0 时条是空的(比如法力值上限还没算出来)
var max_value := 0:
	set(v):
		if v != max_value:
			max_value = v
			queue_redraw()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(UiKit.VITALS_WIDTH, HEIGHT)

func set_stats(p_value: int, p_max: int) -> void:
	value = p_value
	max_value = p_max

## 填了几成: 0.0 ~ 1.0
func ratio() -> float:
	return 0.0 if max_value <= 0 else clampf(float(value) / float(max_value), 0.0, 1.0)

## 左边的字: HP / MP, 或者特殊能力的名字(过热 / 渴战 / 虚弱中写那一段的名字)
func caption_text() -> String:
	if overheat_left > 0.0:
		return I18n.t("Overheated")
	if thirst_left > 0.0:
		return I18n.t("Bloodthirst")
	if weak_left > 0.0:
		return I18n.t("Weakened")
	if shot_cost > 0 and value >= shot_cost:
		return I18n.f("Hold %s · Pierce", [SkillDB.action_key("heavy_attack")])
	return I18n.t(caption) if translated else caption

## 右边的 "现在 / 上限"(过热 / 渴战 / 虚弱中写还剩几秒)
func count_text() -> String:
	if overheat_left > 0.0 or thirst_left > 0.0 or weak_left > 0.0:
		return I18n.f("%d s", [ceili(maxf(overheat_left, maxf(thirst_left, weak_left)))])
	return "%d / %d" % [value, max_value]

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if Game.dev_mode:
		draw_rect(r, Color(0.10, 0.11, 0.16, 0.95))
	var paint := color
	var k := ratio()
	if overheat_left > 0.0:
		# 过热: 温度停在满的, 整条填满、换成过热的颜色
		paint = UiKit.OVERHEAT_COLOR
		k = 1.0
	elif thirst_left > 0.0:
		# 渴战: 换成渴战的颜色, 条还是战意(满的, 渴战里花掉了就少一截)
		paint = UiKit.BLOODTHIRST_COLOR
	elif weak_left > 0.0:
		# 虚弱: 战意是空的, 条画的是虚弱还剩多久(从满往空退)
		paint = UiKit.WEAKENED_COLOR
		k = clampf(weak_left / weak_total, 0.0, 1.0) if weak_total > 0.0 else 0.0
	if not Game.dev_mode:
		_draw_ribbon(r, k, paint)
		return
	if k > 0.0:
		var fill := Rect2(1.0, 1.0, maxf((r.size.x - 2.0) * k, 2.0), r.size.y - 2.0)
		UiKit.draw_fill(self, skin_key, fill, paint)
		draw_rect(Rect2(fill.position, Vector2(fill.size.x, fill.size.y * 0.32)), Color(1, 1, 1, 0.17))
		draw_line(Vector2(1, fill.end.y - 1), fill.end - Vector2(0,1), Color(0, 0, 0, 0.23), 2)
	draw_rect(r.grow(-0.5), Color("bc9b64", 0.8), false, 1)
	# 档位的分界: 每一档的上沿一道细线(画在填充的上面)
	for mark in marks:
		var x := 1.0 + (r.size.x - 2.0) * mark
		draw_line(Vector2(x, 1.0), Vector2(x, r.size.y - 1.0), Color(0.0, 0.0, 0.0, 0.6), 1.0)
	if glow_when_full and max_value > 0 and value >= max_value:
		draw_rect(r.grow(-0.5), paint.lightened(0.3), false, 1.0)
	var font := UiKit.font()
	# 基线: 11 号字的大写高约 8 像素, 让它在 14 像素高的条里上下居中
	var baseline := Vector2(PAD, (r.size.y + 8.0) * 0.5)
	_text(font, baseline, caption_text(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, UiKit.TEXT)
	var count := count_text()
	var w := font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
	_text(font, Vector2(r.end.x - PAD - w, baseline.y), count, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UiKit.TEXT)

## 带黑边的一行小字
func _text(font: Font, at: Vector2, text: String, align: int, width: float, color: Color) -> void:
	draw_string_outline(font, at, text, align, width, TEXT_SIZE, 3, Color(0, 0, 0, 0.9))
	draw_string(font, at, text, align, width, TEXT_SIZE, color)

## 头像后方伸出的金属槽。填充只使用矩形段，尖端是固定装饰，零值时不留彩色残段。
func _draw_ribbon(r: Rect2, k: float, paint: Color) -> void:
	var mid := r.size.y * 0.5
	var w := r.size.x - mid
	var outline := PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(r.size.x, mid), Vector2(w, r.size.y), Vector2(0, r.size.y)])
	draw_colored_polygon(outline, Color("231825", 0.97))
	BattleTrim.line(self, outline, BattleTrim.INK, 4.0)
	BattleTrim.line(self, outline, paint.lightened(0.5) if glow_when_full and k >= 1.0 else BattleTrim.GOLD, 1.7)
	var start := 15.0
	var width := w - start
	if k > 0.0:
		var fill := Rect2(start, 2, width * k, r.size.y - 4)
		UiKit.draw_fill(self, skin_key, fill, paint)
		draw_rect(Rect2(fill.position, Vector2(fill.size.x, fill.size.y * 0.28)), Color(1,1,1,0.25))
		draw_rect(Rect2(start, fill.end.y - 3, fill.size.x, 3), Color("3c1032", 0.32))
		draw_line(Vector2(fill.end.x, 2), fill.end, paint.lightened(0.65), 1.3)
	for mark in marks:
		var x := start + mark * width
		draw_line(Vector2(x, 1), Vector2(x, r.size.y - 1), BattleTrim.INK, 2)
		draw_line(Vector2(x + 1, 1), Vector2(x + 1, 5), BattleTrim.BRIGHT, 1)
	var jewel := Vector2(w + mid * 0.3, mid)
	draw_circle(jewel, 1.8, BattleTrim.BRIGHT)
	var px := 12 if skin_key == "hp" else 11
	BattleTrim.text(self, Rect2(start + 6, 0, width * 0.52, r.size.y), caption_text(), px, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(self, Rect2(start + width * 0.52, 0, width * 0.48 - 5, r.size.y), count_text(), px, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
