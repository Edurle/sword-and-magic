class_name CastBar
extends Control
## HUD 的零件: HUD._build_cast_bar 建, _update_cast_bar 每帧换跟着的那一条、摆位置; 测试 / 截图从 HUD.cast_bar 拿到它
## 施法条(和 DNF 顶上的"某某 正在施放 某技能"一样, 任务 70): 人物在读条、或者这个房间里有精英 / Boss 的怪在读条时挂在屏幕上方——
## 上面一行: 名字(人物蓝 / 精英绿 / Boss 橙)、is casting、技能名, 整行居中; 下面是读条的进度(填充是名字的颜色)。
## 一次只跟一条(谁优先见 HUD._casting_now)。读条被打断的那一条留一会儿(见 HUD._update_cast_bar): 字换成 Cast interrupted(红字)、条换成灰的、停在断的那一刻。
## 读条期间霸体的(打不断)进度条外描一圈霸体的黄。文字和条都是画的, 画的时候才翻译: 换了语言 I18n 让它重画。不接鼠标。
## 首领的回响与失衡用提示模式，只显示名字、应对提示和进度。
## 显示不显示、摆在哪儿都由 HUD 每帧定(HUD._update_cast_bar)

const WIDTH := 400.0
## 上面文字那一行多高 / 进度条多高; 字和条离面板的边多远
const TEXT_ROW := 20.0
const BAR_HEIGHT := 10.0
const PAD := 12.0
const TEXT_SIZE := 14
## 名字 / 中间那一句 / 技能名之间隔多宽
const GAP := 8.0
## 被打断的那一条的条换成这个灰
const BROKEN_COLOR := Color("9aa3b8")

static var _style: StyleBox = null

## 现在跟着的(在读条的那一个, 或者读条刚被打断的那一个); null = 收起来
var caster: Entity = null
## 读条的叫什么(已翻译)、它在条上的颜色、放的这一招叫什么(已翻译; 被打断的那一条不带技能名)
var name_text := ""
var color := Color.WHITE
var skill := ""
## 读了几成: 0.0 ~ 1.0(被打断的那一条停在断的那一刻)
var progress := 0.0
## 读条期间是不是霸体(打不断): 进度条外描一圈霸体的黄
var armored := false
## 这一条是不是"被打断了"的报信
var broken := false
var notice := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(WIDTH, UiKit.PANEL_TOP + TEXT_ROW + 4.0 + BAR_HEIGHT + UiKit.PANEL_BOTTOM)
	visible = false

## 跟着 p_caster 的读条: p_name 是它叫什么(已翻译)、p_color 它的颜色、p_skill 这一招叫什么(已翻译)、p_progress 读了几成、p_armored 读条期间霸体
func show_cast(p_caster: Entity, p_name: String, p_color: Color, p_skill: String, p_progress: float, p_armored: bool, p_notice := false) -> void:
	notice = p_notice
	caster = p_caster
	name_text = p_name
	color = p_color
	skill = p_skill
	progress = clampf(p_progress, 0.0, 1.0)
	armored = p_armored
	broken = false
	visible = true
	queue_redraw()

## 被打断的那一条: 名字还是它, 中间那一句换成 Cast interrupted, 条停在 progress 这里、换成灰的(见 BROKEN_COLOR)
func show_broken(p_caster: Entity, p_name: String, p_color: Color) -> void:
	caster = p_caster
	name_text = p_name
	color = p_color
	notice = false
	broken = true
	visible = true
	queue_redraw()

## 收起来
func hide_cast() -> void:
	notice = false
	caster = null
	visible = false

## 中间那一句(已翻译): 读条的时候是 is casting, 被打断的那一条是 Cast interrupted
func phrase() -> String:
	if notice:
		return ""
	return I18n.t("Cast interrupted") if broken else I18n.t("is casting")

## 这一行画出来的字(已翻译): "名字  is casting  技能名" / "名字  Cast interrupted"(技能没起名字的只有前两段)。收起来的时候是空串
func text() -> String:
	if caster == null:
		return ""
	if notice:
		return "%s  %s" % [name_text, skill]
	if broken or skill == "":
		return "%s  %s" % [name_text, phrase()]
	return "%s  %s  %s" % [name_text, phrase(), skill]

func _draw() -> void:
	if _style == null:
		_style = UiKit.panel_style()
	if Game.dev_mode:
		draw_style_box(_style, Rect2(Vector2.ZERO, size))
	else:
		BattleTrim.plate(self)
	if caster == null:
		return
	var font := UiKit.font()
	var parts: Array = [[name_text, color]]
	if not notice:
		parts.append([phrase(), UiKit.BAD if broken else UiKit.HINT])
	if not broken and skill != "":
		parts.append([skill, MonsterTag.WHITE])
	var widths: Array[float] = []
	var total := GAP * float(parts.size() - 1)
	for part: Array in parts:
		widths.append(font.get_string_size(part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x)
		total += widths[widths.size() - 1]
	# 整行居中; 基线: 14 号字的大写高约 10 像素, 让它在 20 像素高的那一行里上下居中
	var x := (size.x - total) * 0.5
	for i in parts.size():
		_text(font, Vector2(x, UiKit.PANEL_TOP + 15.0), parts[i][0], parts[i][1])
		x += widths[i] + GAP
	var r := Rect2(PAD, UiKit.PANEL_TOP + TEXT_ROW + 4.0, size.x - PAD * 2.0, BAR_HEIGHT)
	draw_rect(r, Color(0.10, 0.11, 0.16, 0.95))
	if progress > 0.0:
		var fill := Rect2(r.position + Vector2(1.0, 1.0), Vector2(maxf((r.size.x - 2.0) * progress, 2.0), r.size.y - 2.0))
		draw_rect(fill, BROKEN_COLOR if broken else color)
	if armored:
		draw_rect(r.grow(-0.5), Entity.ARMOR_COLOR, false, 1.0)

## 带黑边的一行字
func _text(font: Font, at: Vector2, text: String, color: Color) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, 3, Color(0, 0, 0, 0.9))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, color)
