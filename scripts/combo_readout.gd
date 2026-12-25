class_name ComboReadout
extends Control
## HUD 的零件: HUD._build_combo 建, _place_combo 每帧 sync() 一次、按宽度摆位置; 测试 / 截图从 HUD.combo_readout 拿到它
## 右上角的连击数(和 DNF 的 hit 计数一样, 数在 counter = BattleSpace.combo): 一块小面板, 里面一行——连击数是大号的数字,
## 单位(英文 hit / 中文 击, 见 I18n)贴在数字的右下; 整块贴着屏幕右边缘, 挂在右上角那块面板的底下(位置由 HUD 每帧摆, 见 HUD._place_combo)。
## 数字和单位都是数字字库的图(任务 59, data/digits.json, 见 DigitDB): 数字是 combo 那一套(0 ~ 9 一张张拼), 单位按语言用 units 里那张。
## 哪一样没配图, 哪一样就退回字体画(数字是白字黑边 NUMBER_SIZE 号, 单位是金字 UNIT_SIZE 号)——所以测试 / 截图从 count_text / unit_text 读字。
## 有连击才有大小(没有连击是 0 x 0): HUD 按 has_combo() 定显不显示、按宽度摆位置。底板是界面的面板样式(UiKit.panel_style, 换了皮肤跟着换), 留白也按它的来;
## 它是不透明的(别的面板是 0.86): 连击数挂的位置正好压着地面右边第一格的格号 Y0, 半透明的话格号会透出来。
## 弹一下(任务 59): 每打中了一下(ComboCounter.adds 变了; 一下打到好几只的算一下), 整块从 pop_from 倍大升到 pop_peak 倍、再落回 1 倍(DigitDB 的 pop_*, 一共 pop_time 秒),
## 绕着右边的中点缩放(贴着屏幕右边缘, 往左、往上往下长, 不伸出右边缘); 归零 / 变小不弹。现在放大几倍是 pop_scale()(测试读)。不接鼠标

## 退回字体画的时候: 数字 / 单位的字号
const NUMBER_SIZE := 44
const UNIT_SIZE := 18
## 数字看着有多高(字号的几成; 一般字体的数字是 0.7 上下): 退回字体画的时候面板按它的高留上下空白, 不按字体自己的行高(那样数字头上空出一大截)。
## 用数字的图画的时候数字就是 DigitDB.height(combo) 那么高(图占满)。皮肤换了字体、数字比这更高的, 多出来的先吃上留白, 再往外才是描边的那 6 像素
const DIGIT_HEIGHT := 0.72
## 数字和单位之间隔多宽
const GAP := 10.0
## 描边多粗(数字 / 单位), 退回字体画的时候用
const OUTLINE := 6
const UNIT_OUTLINE := 4
## 连击数的颜色: 怪物头顶的名字那种白(背景什么颜色都看得清, 靠黑边和底板), 退回字体画的时候用
const NUMBER_COLOR := MonsterTag.WHITE
## 弹一下的前几成用来从小升到最大, 后面的落回 1
const POP_RISE := 0.6

static var _style: StyleBox = null

## 数在谁身上(null = 还没上战斗空间; 没有连击的时候这块是 0 x 0)
var counter: ComboCounter = null
## 附加一行独立奖励提示，留出它的宽高参与 HUD 避让。上方的连击数仍按原来的大小弹动。
var _reward := ""
var _base_size := Vector2.ZERO
var _laid := ""
## 上一次摆的时候加过几回(ComboCounter.adds; 没有连击记 0): 变了就是又打中了, 弹一下
var _added := 0
## 弹一下还剩多久(秒; 0 = 没在弹)
var _pop_left := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

## 现在有没有连击可画(接上了数、连击数 > 0)
func has_combo() -> bool:
	return counter != null and counter.active()

## 画出来的连击数(没有连击是空串)。不过翻译
func count_text() -> String:
	return str(counter.count) if has_combo() else ""

## 数字后面跟着的单位(已翻译: 英文 hit / 中文 击); 配了图的语言画的是那张图, 这里读的还是字
func unit_text() -> String:
	return I18n.t("hit")

## 连击数 / 单位变了(打中了、归零了、换了语言)才重摆(大小按现在的字和面板样式的留白)、重画。返回有没有变。
	## 加过几回比上一次多了(打中了, 哪怕数没变——归零和 +1 撞在同一帧)就重新弹一下(见文件头)
func sync() -> bool:
	var added := counter.adds if has_combo() else 0   # 没有连击(归零了)记 0: 下面才认得出"归零了"
	if added != _added:
		_pop_left = DigitDB.pop_time() if added != 0 else 0.0   # 打中了: 从头弹; 归零了: 弹到一半的钟也收掉(它反正不显示)
		queue_redraw()
	_added = added
	_reward = SkillDB.finish_text(counter.finish) if has_combo() else ""
	var text := count_text() + unit_text() + _reward
	if text == _laid:
		return false
	_laid = text
	if _style == null:
		_style = UiKit.panel_style(Color.TRANSPARENT, true)   # 不透明: 盖住底下的格号(半透明的话 Y0 会透出来)
	if not has_combo():
		size = Vector2.ZERO
	else:
		size = Vector2(_style.content_margin_left + _number_width() + GAP + _unit_width() + _style.content_margin_right,
			_style.content_margin_top + _number_height() + _style.content_margin_bottom)
		_base_size = size
		if _reward != "":
			var width := UiKit.font().get_string_size(_reward, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 32
			size = Vector2(maxf(width, size.x), size.y + 36)
	queue_redraw()
	return true

## 弹一下的钟: 每帧走一点, 走完再画一遍(落回 1 倍的样子)
func _process(delta: float) -> void:
	if _pop_left <= 0.0:
		return
	_pop_left = maxf(_pop_left - delta, 0.0)
	queue_redraw()

## 现在整块放大几倍(没在弹是 1): 前 POP_RISE 那一段从 pop_from 匀滑地升到 pop_peak, 后面的落回 1
func pop_scale() -> float:
	var t := 1.0 - _pop_left / DigitDB.pop_time()   # 0 -> 1(没在弹正好是 1, 后一段算出来就是 1)
	if t < POP_RISE:
		return lerpf(DigitDB.pop_from(), DigitDB.pop_peak(), smoothstep(0.0, 1.0, t / POP_RISE))
	return lerpf(DigitDB.pop_peak(), 1.0, smoothstep(0.0, 1.0, (t - POP_RISE) / (1.0 - POP_RISE)))

## 弹一下还剩多久(秒; 没在弹是 0)
func pop_left() -> float:
	return _pop_left

## 数字是不是用数字字库的图画(这一套配了图; 没配退回字体画)
func _number_art() -> bool:
	return DigitDB.drawable(count_text(), DigitDB.COMBO)

## 数字 / 单位是不是用的数字字库的图(测试读)
func number_is_art() -> bool:
	return _number_art()

func unit_is_art() -> bool:
	return DigitDB.unit_image() != null

## 数字的高: 用图画是 DigitDB.height(combo), 字体画是字号 x DIGIT_HEIGHT(数字看着的高); 面板的内容就是这么高, 单位的底边对在数字的底边上
func _number_height() -> float:
	return DigitDB.height(DigitDB.COMBO) if _number_art() else NUMBER_SIZE * DIGIT_HEIGHT

## 数字这一段多宽 / 单位这一段多宽
func _number_width() -> float:
	if _number_art():
		return DigitDB.width(count_text(), DigitDB.COMBO, DigitDB.height(DigitDB.COMBO))
	return UiKit.font().get_string_size(count_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE).x

func _unit_width() -> float:
	var tex := DigitDB.unit_image()
	if tex != null:
		return float(tex.get_width()) * DigitDB.unit_height() / float(maxi(tex.get_height(), 1))
	return UiKit.font().get_string_size(unit_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_SIZE).x

## 内容的底边(上留白 + 数字的高): 数字坐在它上面, 单位的底边也对在它上面; 单位从数字的右沿 + GAP 起画
func _baseline() -> Vector2:
	return Vector2(_style.content_margin_left, _style.content_margin_top + _number_height())

func _draw() -> void:
	if not has_combo() or _style == null:
		return
	# 奖励不随每次命中缩放。让数字右端固定，额外宽度向左展开，浮字不会遮住目标。
	if _reward != "":
		var bar := Rect2(0, _base_size.y + 8, size.x, 28)
		draw_colored_polygon(BattleTrim.bevel(bar, 7), Color("241725ed"))
		draw_line(bar.position + Vector2(8, 0), Vector2(bar.end.x - 8, bar.position.y), BattleTrim.GOLD, 1.5)
		BattleTrim.text(self, bar, _reward, 18, BattleTrim.BRIGHT)
	var k := pop_scale()
	var pivot := Vector2(_base_size.x, _base_size.y * 0.5)
	draw_set_transform(Vector2(size.x - _base_size.x, 0) + pivot * (1.0 - k), 0.0, Vector2(k, k))
	if Game.dev_mode:
		draw_style_box(_style, Rect2(Vector2.ZERO, _base_size))
	else:
		var a := Vector2(2, _base_size.y - 2)
		var b := Vector2(_base_size.x, _base_size.y - 10)
		draw_line(a, b, BattleTrim.INK, 4, true)
		draw_line(a, b, BattleTrim.GOLD, 2, true)
		UiKit.draw_compass(self, a.lerp(b, 0.22), 7, BattleTrim.BRIGHT)
	var font := UiKit.font()
	var baseline := _baseline()
	var edge := Color(0, 0, 0, 0.9)
	var unit_at := baseline + Vector2(_number_width() + GAP, 0.0)
	var unit_tex := DigitDB.unit_image()
	if unit_tex != null:
		var unit_h := DigitDB.unit_height()
		draw_texture_rect(unit_tex, Rect2(unit_at.x, baseline.y - unit_h, _unit_width(), unit_h), false)
	else:
		draw_string_outline(font, unit_at, unit_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_SIZE, UNIT_OUTLINE, edge)
		draw_string(font, unit_at, unit_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_SIZE, UiKit.KEY)
	# 数字: 数字字库的图(从左留白起、底边对在内容的底边上); 没配图退回白字黑边
	var art_h := DigitDB.height(DigitDB.COMBO)
	if not DigitDB.draw(self, count_text(), DigitDB.COMBO, art_h, Vector2(baseline.x, baseline.y - art_h * 0.5), 1, 1.0):
		draw_string_outline(font, baseline, count_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE, OUTLINE, edge)
		draw_string(font, baseline, count_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE, NUMBER_COLOR if Game.dev_mode else BattleTrim.BRIGHT)
