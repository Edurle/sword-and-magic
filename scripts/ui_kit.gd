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
## 过热(特殊能力条涨满了, 见 Player.is_overheated): 那条状态条换成它、头顶报的那一句也是它。比生命值的红更橙, 满条的时候一眼看得出是过热了不是别的原因
const OVERHEAT_COLOR := Color("ff5a36")
## 渴战 / 虚弱(战意涨满了之后的两段, 见 Player.is_bloodthirsty / is_weakened): 那条状态条换成它们、头顶报的句子也是。
## 渴战是比战意的玫瑰红更深的绯红(和过热的橙红、生命值的红分得开), 虚弱是灰蓝(一条没有力气的颜色)
const BLOODTHIRST_COLOR := Color("ff1f5a")
const WEAKENED_COLOR := Color("9aa3b8")
## 随机词条(任务 85, DNF 的魔法封印 / 自定义词条): 提示框里词条的那几行、格子角上的小记号、商店转换页里每一条的字。
## 薄荷绿: 和装备自带的属性值那个绿(GOOD)分得开——看得出这几行是随机出来的
const AFFIX := Color("7be8d4")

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
## 图标的纹理(物品栏的格子 / 地上的物品 / 技能栏 / 商店共用; 按路径缓存, 见 Art.icon): 普通的路径 = 那张图;
## 带 # 的键 = 从道具的掉落图上裁出来的那一块(任务 44)
static func icon(path: String) -> Texture2D:
	return Art.icon(path)

## 面板的底。界面的皮肤(data/ui_skin.json, 任务 44)里配了 panel 的九宫格底图、又没要描边的(border 的 alpha <= 0), 用它
## (StyleBoxTexture, 留白和程序画的一样, 窗口的大小不变); 不然是深色的圆角面板, border 的 alpha > 0 时加一圈这种颜色的细边。
## opaque = true 不透明(确认框 / 压暗层上面的那些); see_through = 底板的透明度再乘几(左上角的说明面板是半透明的, 见 HUD._build_help)
static func panel_style(border := Color.TRANSPARENT, opaque := false, see_through := 1.0) -> StyleBox:
	var patch := SkinDB.patch("panel")
	if border.a <= 0.0 and not patch.is_empty():
		var tex := Art.texture(str(patch.image))
		if tex != null:
			var sb := StyleBoxTexture.new()
			sb.texture = tex
			var m := float(patch.margin)
			sb.texture_margin_left = m
			sb.texture_margin_top = m
			sb.texture_margin_right = m
			sb.texture_margin_bottom = m
			sb.content_margin_left = PANEL_SIDE
			sb.content_margin_right = PANEL_SIDE
			sb.content_margin_top = PANEL_TOP
			sb.content_margin_bottom = PANEL_BOTTOM
			sb.modulate_color = Color(1.0, 1.0, 1.0, (1.0 if opaque else 0.86) * see_through)
			return sb
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color("101f2e", (1.0 if opaque else 0.91) * see_through)
	flat.set_corner_radius_all(5)
	flat.border_color = Color("b49664", 0.8 * see_through)
	flat.set_border_width_all(1)
	flat.shadow_color = Color("070d17", 0.46 * see_through)
	flat.shadow_size = 5
	flat.shadow_offset = Vector2(0, 2)
	flat.content_margin_left = PANEL_SIDE
	flat.content_margin_right = PANEL_SIDE
	flat.content_margin_top = PANEL_TOP
	flat.content_margin_bottom = PANEL_BOTTOM
	if border.a > 0.0:
		flat.border_color = border
		flat.set_border_width_all(1)
	return flat

# ---------------------------------------------------------------- 界面的皮肤(任务 44, data/ui_skin.json; 见 SkinDB)
## 皮肤的主题(字体 + 按钮的九宫格底图), 套在每个最外层的控件上; null = 还没装 / 皮肤里没有要套的
static var _theme: Theme = null
static var _installed := false
## 左上角的说明面板这一帧在屏幕上占的那一块(HUD 每帧写, 见 HUD._yield_to_windows; 面板收起来的时候是空的)。
## 世界里的东西画之前看一眼, 别压在它上面: 城镇里晶门的门牌(Portal.sign_rect)
static var help_rect := Rect2()

## 界面上的字用的字体: 皮肤里配了的用它, 不然引擎默认的。画字的地方都用它(换皮肤才换得干净);
## 世界的装饰字(门牌 / 格号 / 调试绘制)还是引擎默认的
static func font() -> Font:
	var f := SkinDB.font()
	return f if f != null else ThemeDB.fallback_font

## 把皮肤套到界面上(进场景树的时候调一次: 选人界面和主场景都调, 装过了只换主题)。主题给每个最外层的控件:
## 主题只沿着控件树往下传, 不穿 CanvasLayer, 所以之后每加进来一个"上面不是控件"的控件(node_added)都给它套上。
## 鼠标指针换成皮肤里的。皮肤里什么都没配 = 引擎的默认样子
static func install_skin(tree: SceneTree) -> void:
	_theme = _make_theme()
	if not _installed:
		_installed = true
		tree.node_added.connect(_skin_node)
	_skin_tree(tree.root)
	var path := SkinDB.cursor()
	if path != "":
		var tex := Art.texture(path)
		if tex != null:
			Input.set_custom_mouse_cursor(tex, Input.CURSOR_ARROW, SkinDB.cursor_hotspot())

## 鼠标指针换回引擎默认的: 退出之前调(Sound.quit)。换成皮肤里那张图之后引擎一直替我们拿着它, 退出时不放开, 日志里会报这一张纹理泄漏
static func drop_cursor() -> void:
	Input.set_custom_mouse_cursor(null)

## 刚加进场景树的节点: 上面不是控件的控件, 套上皮肤的主题
static func _skin_node(node: Node) -> void:
	if _theme != null and node is Control and not (node.get_parent() is Control):
		(node as Control).theme = _theme

## 已经在场景树里的也套上(装皮肤的时候界面可能已经建好了)
static func _skin_tree(root: Node) -> void:
	if _theme == null:
		return
	for node in root.get_children():
		_skin_node(node)
		_skin_tree(node)

## 皮肤的主题: 字体(和默认的字号)、按钮的九宫格底图(平时比原图暗一点、指上去原样、按下去暗一点、点不动的更暗; 留白照引擎默认的按钮,
## 按钮的大小不变)。皮肤里两样都没配返回 null(界面用引擎的默认主题)
static func _make_theme() -> Theme:
	var f := SkinDB.font()
	var patch := SkinDB.patch("button")
	var tex: Texture2D = Art.texture(str(patch.image)) if not patch.is_empty() else null
	if f == null and tex == null:
		return null
	var t := Theme.new()
	if f != null:
		t.default_font = f
		t.default_font_size = SkinDB.font_size()
	if tex != null:
		var defaults := ThemeDB.get_default_theme()
		# 平时比原图暗一点(和面板的 0.86 一致), 指上去才是原图的亮度(图乘不出比 1 更亮的颜色)
		var states := {"normal": 0.86, "hover": 1.0, "pressed": 0.7, "disabled": 0.5}
		for state: String in states:
			var sb := StyleBoxTexture.new()
			sb.texture = tex
			var m := float(patch.margin)
			sb.texture_margin_left = m
			sb.texture_margin_top = m
			sb.texture_margin_right = m
			sb.texture_margin_bottom = m
			# 留白照引擎默认的按钮: 换了皮肤按钮还是那么大
			var d := defaults.get_stylebox(state, "Button")
			sb.content_margin_left = d.content_margin_left
			sb.content_margin_right = d.content_margin_right
			sb.content_margin_top = d.content_margin_top
			sb.content_margin_bottom = d.content_margin_bottom
			sb.modulate_color = Color(states[state], states[state], states[state])
			t.set_stylebox(state, "Button", sb)
		t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	return t

## 状态条的填充(生命值 / 法力值 / 经验条共用): 皮肤里配了这条的填充图(SkinDB 的 bars)就画图——按条的高矮拉伸、按长度平铺;
## 不然画色块, 上面再一道亮边。key 是 hp / mp / exp(特殊能力条按职业配色, 传 "" 总是色块)
static func draw_fill(canvas: CanvasItem, key: String, rect: Rect2, color: Color) -> void:
	var tex := SkinDB.bar(key)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	if tex != null:
		canvas.draw_texture_rect(tex, rect, true)
	else:
		canvas.draw_rect(rect, color)
		canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x, 1.0)), color.lightened(0.4))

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
## 按钮。点下去放一声(audio.json 的 ui_click, 任务 44): 界面上的按钮都是它建的
static func button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if SkinDB.patch("button").is_empty():
		var palette := {"normal":"1e3546", "hover":"375466", "pressed":"604127", "disabled":"192633"}
		for state: String in palette:
			var face := StyleBoxFlat.new()
			face.bg_color = Color(palette[state])
			face.border_color = Color("daba7b") if state in ["hover", "pressed"] else Color("766449" if state == "normal" else "39434b")
			face.set_border_width_all(1)
			face.set_corner_radius_all(4)
			var original := ThemeDB.get_default_theme().get_stylebox(state, "Button")
			for side in [SIDE_TOP, SIDE_BOTTOM, SIDE_LEFT, SIDE_RIGHT]:
				face.set_content_margin(side, original.get_margin(side))
			b.add_theme_stylebox_override(state, face)
		b.add_theme_color_override("font_color", Color("f4e9ce"))
		b.add_theme_color_override("font_hover_color", Color("ffe09a"))
	b.pressed.connect(_click)
	return b

static func _click() -> void:
	Sound.play("ui_click")

## 提示框跟着鼠标走(物品栏 / 技能 / 商店借去的那个): 默认摆在鼠标右下 18 px 处, 右边放不下翻到左边。
## 下面放不放得下按窗口带的底边算(616, 见 WINDOW_BOTTOM), 不按屏幕底: 放不下就翻到鼠标上面——
## 提示框不去压窗口最下面的操作提示和底部那一排(商店货单最下面几行的提示框以前翻在下面, 盖住了它们)
static func place_tooltip(tooltip: Control, mouse: Vector2) -> void:
	var view := tooltip.get_viewport_rect().size
	var pos := mouse + Vector2(18.0, 18.0)
	if pos.x + tooltip.size.x > view.x:
		pos.x = mouse.x - tooltip.size.x - 18.0
	if pos.y + tooltip.size.y > view.y - WINDOW_BOTTOM:
		# 技能有多段判定和接技说明时，上下两侧都可能放不下。保留横向避让，让标题留在屏幕内。
		pos.y = maxf(6.0, mouse.y - tooltip.size.y - 18.0)
	tooltip.position = pos

## 一个键帽(深底 + 细边 + 键名), 画在 canvas 上: 地上的物品 / 开店的 NPC 头顶那个"按 X"的提示。
## r = 键帽的矩形(canvas 的局部坐标), key = 键名(从输入映射里读, 见 SkillDB.action_key)。
## 字和边跟着矩形的大小走: 16 x 16 是原来的样子(界面的), 世界里的键帽跟着人物放大(人物 288 高)
static func draw_key_badge(canvas: CanvasItem, r: Rect2, key: String) -> void:
	var k := r.size.x / 16.0
	canvas.draw_rect(r, Color(0.07, 0.08, 0.12, 0.92))
	canvas.draw_rect(r, KEY, false, maxf(1.0, k))
	canvas.draw_string(UiKit.font(), Vector2(r.position.x, r.position.y + 12.0 * k), key, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, maxi(8, int(12.0 * k)), KEY)

## NPC 头顶的任务记号(和 DNF 一样, 有任务的 NPC 头上有标): 一个小圆里一个字——能接的是金色的 !, 能在这儿交的是金色的 ?,
## 接着但还没够的是灰的 ?(mark 是 QuestLog.Mark)。at = 圆心(canvas 的局部坐标)。小地图上那个大一点的也用它画
static func draw_quest_mark(canvas: CanvasItem, at: Vector2, mark: int, k := 1.0) -> void:
	var color := Color("8a90a2") if mark == QuestLog.Mark.PROGRESS else KEY
	canvas.draw_circle(at, 8.0 * k, Color(0.07, 0.08, 0.12, 0.92))
	canvas.draw_arc(at, 8.0 * k, 0.0, TAU, 20, color, 1.5 * k)
	var text := "!" if mark == QuestLog.Mark.AVAILABLE else "?"
	var font := UiKit.font()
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

## 城门和人物共用削角铭牌。输入的 r 是文字区，左右各让出尖端。
static func draw_nameplate(canvas: CanvasItem, r: Rect2, edge: Color) -> void:
	var mid := r.get_center()
	var tip := Vector2(r.size.x * 0.5 + 10.0, 0)
	var sign := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), mid + tip, r.end, Vector2(r.position.x, r.end.y), mid - tip])
	canvas.draw_colored_polygon(sign, Color("241e28", 0.92))
	sign.append(sign[0])
	canvas.draw_polyline(sign, edge, 1.3, true)

## 榆渡城八芒星，地图上只在足够大的格子里画。
static func draw_compass(canvas: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 16:
		var r := 1.0 if i % 4 == 0 else (0.64 if i % 2 == 0 else 0.29)
		points.append(at + Vector2.from_angle(TAU * i / 16.0) * radius * r)
	canvas.draw_colored_polygon(points, color)
