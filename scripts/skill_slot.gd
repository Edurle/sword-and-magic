class_name SkillSlot
extends ItemSlot
## 技能格子(技能树窗口 / 技能栏): 画技能图标、等级、键帽、冷却; 指令锁着的技能(树里)左上角一把小锁。
## 有技能等级词缀时标为「已学+加级」，加减按钮仍按已学等级判断。
## 鼠标的按下 / 松开 / 悬停沿用 ItemSlot 的(clicked / released / hover_changed), 界面按它们做拖动。
## 格子里放什么、什么样子由 SkillUI 设; 点到 + / − 只报上去, 学不学由 SkillBook 决定。

## 点了格子右下角的 + / −(学一级 / 退一级)
signal plus_clicked(slot: SkillSlot)
signal minus_clicked(slot: SkillSlot)

## 格子的样子
enum Look {
	LEARNED,  ## 学了: 亮着, 左下角写等级
	READY,    ## 现在就能学(等级和前置都够): 亮着, 金色边框一闪一闪
	LOCKED,   ## 前置没到: 变暗, 中间一个 "?"
	LEVEL,    ## 人物等级不够: 变暗, 中间写着要几级
}

## + / − 按钮在格子里的位置: + 在右下角, − 在它上面
const PLUS := Rect2(29.0, 29.0, 19.0, 19.0)
const MINUS := Rect2(29.0, 8.0, 19.0, 19.0)
const BUTTON_OFF := Color(0.62, 0.66, 0.76, 0.55)
const LOCKED_ICON := 0.32

var skill: SkillDef = null:
	set(value):
		skill = value
		queue_redraw()
## 这个技能的等级
var rank := 0:
	set(value):
		if rank == value:
			return   # 界面每帧都设一遍: 没变不重画
		rank = value
		queue_redraw()
var gear_rank := 0:
	set(value):
		if gear_rank != value:
			gear_rank = value
			queue_redraw()
var look := Look.LEARNED:
	set(value):
		if look == value:
			return   # 界面每帧都设一遍: 没变不重画
		look = value
		queue_redraw()
## 右下角的 + / − 现在点了有没有用(没用时是灰的)
var can_plus := false:
	set(value):
		if can_plus == value:
			return   # 界面每帧都设一遍: 没变不重画
		can_plus = value
		queue_redraw()
var can_minus := false:
	set(value):
		if can_minus == value:
			return   # 界面每帧都设一遍: 没变不重画
		can_minus = value
		queue_redraw()
## 这个技能现在不能用(没学 / MP 不够): 图标变暗
var dimmed := false:
	set(value):
		if dimmed == value:
			return   # 界面每帧都设一遍: 没变不重画
		dimmed = value
		queue_redraw()
## 技能栏顶端双箭头为可接招，已按下的切为金色菱形。纹章预告保留在上方。
## 青色是指定 / 装备接技，橙色只在末段命中后出现，金色为已预按。
enum Link { NONE, OPEN, QUEUED, HIT, AIR }
## 渴战变招用两角的红金刻痕，保留外框给连招。
var raging := false:
	set(value):
		if raging != value:
			raging = value
			queue_redraw()

## 虚弱时的脱困技用蓝白刻痕与渴战区分。
var recovering := false:
	set(value):
		if recovering != value:
			recovering = value
			queue_redraw()

var link_state := Link.NONE:
	set(value):
		if link_state != value:
			link_state = value
			queue_redraw()
## 有生效装备战技的技能用一枚小菱形标在边沿。
var charge_left := 0.0:
	set(value):
		if value != charge_left:
			charge_left = value
			queue_redraw()
var rune := "":
	set(value):
		if rune != value:
			rune = value
			queue_redraw()
var attuned := false:
	set(value):
		if attuned != value:
			attuned = value
			queue_redraw()
## 显示本招的资源得失或要取走的纹章。悬浮时让出位置给等级。
var resource_hint := "":
	set(value):
		if resource_hint != value:
			resource_hint = value
			queue_redraw()

## 按键前告知纹章组合。资源不足时仍能看到组合，技能图标照常变暗。
var weave_label := "":
	set(value):
		if value != weave_label:
			weave_label = value
			queue_redraw()
## 能学的格子边框一闪一闪的相位(秒, 界面每帧设)
var pulse := 0.0:
	set(value):
		pulse = value
		queue_redraw()
## 画不画右下角的 + / −(技能树里的格子画, 技能栏里不画)
var show_buttons := false:
	set(value):
		if show_buttons == value:
			return   # 界面每帧都设一遍: 没变不重画
		show_buttons = value
		queue_redraw()
## 技能的指令锁着(已学、配了指令的技能在技能树里右键锁 / 解锁, 见 SkillBook.toggle_lock): 格子左上角画一把小锁
var command_locked := false:
	set(value):
		if command_locked == value:
			return   # 界面每帧都设一遍: 没变不重画
		command_locked = value
		queue_redraw()
## 整体的不透明度(跟着鼠标走的那个"影子格子"是半透明的)
var alpha := 1.0:
	set(value):
		if alpha == value:
			return   # 界面每帧都设一遍: 没变不重画
		alpha = value
		queue_redraw()

## 按下时点的是 + / −: 这一次按下不算拖动, 松开也不报
var _on_button := false

func _init() -> void:
	super()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null:
		return
	if mb.pressed and show_buttons and mb.button_index == MOUSE_BUTTON_LEFT:
		if PLUS.has_point(mb.position):
			accept_event()
			_on_button = true
			plus_clicked.emit(self)
			return
		if MINUS.has_point(mb.position):
			accept_event()
			_on_button = true
			minus_clicked.emit(self)
			return
	if _on_button:
		_on_button = false
		accept_event()
		return
	super(event)

## 技能格就绪时显示原画，资源不足变暗，未学会的保留锁，剩余冷却在最上层。
func _combat_skill() -> void:
	var inner := BattleTrim.slot(self, skill != null, _over, false)
	if skill != null:
		var icon := RealmArt.skill_icon(skill.id, skill.icon)
		var ink := Color("716576") if dimmed else Color.WHITE
		ink.a = 0.32 if held else 1.0
		BattleTrim.picture(self, icon, Rect2(Vector2.ZERO, size).grow(-2.5), inner, ink)
		if rank == 0:
			UiKit.draw_lock(self, size * 0.5 + Vector2(0, 3), BattleTrim.BRIGHT, 1.45)
		elif _over:
			BattleTrim.text(self, Rect2(5, 2, 34, 16), rank_label(), 12, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
		# 紧凑的资源标记，留出接招箭头和按键位置。纹章爆发使用较宽的组合名。
		elif resource_hint != "" and cooldown <= 0 and weave_label == "":
			var hint := Rect2(5, 4, size.x - 10, 15)
			draw_rect(hint, Color("151322de"))
			BattleTrim.text(self, hint, resource_hint, 12, Color("a9f4d1") if resource_hint.begins_with("+") else BattleTrim.BRIGHT)
		if weave_label != "":
			var badge := Rect2(-18, -23, size.x + 36, 20)
			draw_rect(badge, Color("201637eb"))
			BattleTrim.text(self, badge, weave_label, 14, BattleTrim.BRIGHT)
		BattleTrim.shade(self, inner, cooldown, cooldown_total)
		if raging or recovering:
			for edge: float in [0.0, size.x]:
				var sign_x := 1 if edge == 0 else -1
				var corner := PackedVector2Array([Vector2(edge, 23), Vector2(edge, 10), Vector2(edge + 10 * sign_x, 0), Vector2(edge + 19 * sign_x, 0)])
				draw_polyline(corner, Color("216bda" if recovering else "d52918"), 6, true)
				draw_polyline(corner, Color("bdeaff" if recovering else "ffcd62"), 2, true)
		if link_state != Link.NONE:
			var queued := link_state == Link.QUEUED
			var ink_edge := Color("ffe699") if queued else (Color("ff995b") if link_state == Link.HIT else Color("7affdf"))
			var rim := BattleTrim.bevel(Rect2(Vector2.ZERO, size), 10)
			if link_state == Link.AIR:
				ink_edge = Color("82caff")
			BattleTrim.line(self, rim, Color(ink_edge, 0.25), 6.0)
			BattleTrim.line(self, rim, ink_edge, 2.4)
			var center := Vector2(size.x * 0.5, 4)
			draw_colored_polygon(BattleTrim.bevel(Rect2(center - Vector2(13, 6), Vector2(26, 12)), 4), BattleTrim.INK)
			if queued:
				draw_colored_polygon(PackedVector2Array([center + Vector2(-6, 0), center + Vector2(0, -5), center + Vector2(6, 0), center + Vector2(0, 5)]), ink_edge)
			else:
				for x: float in [-6.0, 1.0]:
					draw_polyline(PackedVector2Array([center + Vector2(x, -4), center + Vector2(x + 5, 0), center + Vector2(x, 4)]), ink_edge, 2.0, true)
	elif _over:
		BattleTrim.text(self, Rect2(1, 0, size.x - 2, size.y - 5), I18n.t("SKILLS"), 13, BattleTrim.BRIGHT)
	if _over:
		BattleTrim.line(self, inner, Color.WHITE, 1.5)
	BattleTrim.key(self, key_label, false, skill != null or _over)

func rank_label() -> String:
	return "%d+%d" % [rank, gear_rank] if gear_rank > 0 else skill.rank_text(rank)

func _draw() -> void:
	_draw_skill()
	if combat_slot and charge_left > 0.0 and skill != null:
		var ink := Color("eab2ff")
		var start := Vector2(5, size.y + 4)
		draw_line(start, start + Vector2(size.x - 10, 0), Color("221625"), 6, true)
		draw_line(start, start + Vector2((size.x - 10) * charge_left, 0), ink, 4, true)
		BattleTrim.line(self, BattleTrim.bevel(Rect2(Vector2.ZERO, size), 10), ink, 2.1)
	elif attuned and skill != null:
		var at := Vector2(size.x - 5, size.y - 14) if combat_slot else Vector2(5, 6)
		var gem := PackedVector2Array([at + Vector2.UP * 6, at + Vector2.RIGHT * 5, at + Vector2.DOWN * 6, at + Vector2.LEFT * 5])
		draw_colored_polygon(gem, Color("ffcd73"))
		BattleTrim.line(self, gem, Color("473024"), 1.5)
		draw_circle(at, 2.2, Color("18635b"))

	if skill != null and not rune.is_empty():
		RuneGlyph.paint(self,rune,Vector2(8, size.y-9) if combat_slot else Vector2(14,4),0.23)

func _draw_skill() -> void:
	if combat_slot:
		_combat_skill()
		return
	var rect := Rect2(Vector2.ZERO, size)
	draw_style_box(_bg, rect)
	var font := UiKit.font()
	var has := skill != null
	if has:
		var dark := dimmed or look == Look.LOCKED or look == Look.LEVEL
		# 边框: 学了的用类型色, 能学的金色(一闪一闪), 其余灰
		var tint := Color(0.62, 0.66, 0.76, 0.6)
		if look == Look.LEARNED:
			tint = SkillDB.type_color(skill)
		elif look == Look.READY:
			tint = Color(UiKit.KEY, 0.55 + 0.4 * sin(pulse * 5.0)) if can_plus else Color(0.62, 0.66, 0.76, 0.6)
		_frame.bg_color = Color(tint, 0.10)
		_frame.border_color = tint
		draw_style_box(_frame, rect)
		var tex := RealmArt.skill_icon(skill.id, skill.icon)
		if tex != null:
			var k := minf(ICON / tex.get_width(), ICON / tex.get_height())
			var icon_size := tex.get_size() * k
			draw_texture_rect(tex, Rect2((Vector2(size) - icon_size) * 0.5, icon_size), false, Color(1.0, 1.0, 1.0, (LOCKED_ICON if dark else 1.0) * alpha * (0.3 if held else 1.0)))
		match look:
			Look.LOCKED:
				_center_text(font, "?", 20, UiKit.TEXT)
			Look.LEVEL:
				_center_text(font, "Lv.%d" % skill.req_level, 12, UiKit.TEXT)
			Look.LEARNED:
				var text := rank_label()
				var color := UiKit.KEY if gear_rank > 0 or rank >= skill.max_rank else UiKit.TEXT
				draw_string_outline(font, Vector2(4.0, size.y - 5.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0, 0, 0, 0.9))
				draw_string(font, Vector2(4.0, size.y - 5.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(color, alpha))
		if show_buttons and (look == Look.LEARNED or look == Look.READY):
			if rank < skill.max_rank:
				_draw_button(font, PLUS, "+", can_plus)
			if rank > 0:
				_draw_button(font, MINUS, "−", can_minus)
	if command_locked:
		UiKit.draw_lock(self, Vector2(9.0, 13.0), UiKit.KEY)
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
	if _over:
		draw_rect(rect.grow(-0.75), Color(1.0, 1.0, 1.0, 0.55), false, 1.5)

func _center_text(font: Font, text: String, size_px: int, color: Color) -> void:
	draw_string_outline(font, Vector2(0.0, size.y * 0.5 + 7.0), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, size_px, 4, Color(0, 0, 0, 0.9))
	draw_string(font, Vector2(0.0, size.y * 0.5 + 7.0), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, size_px, color)

## 右下角的 + / −: 亮着 = 点了有用, 灰着 = 现在不能用
func _draw_button(font: Font, at: Rect2, text: String, on: bool) -> void:
	var color := UiKit.KEY if on else BUTTON_OFF
	draw_rect(at, Color(0.07, 0.08, 0.12, 0.95))
	draw_rect(at, Color(color, 0.9), false, 1.0)
	draw_string(font, at.position + Vector2(0.0, 14.0), text, HORIZONTAL_ALIGNMENT_CENTER, at.size.x, 14, color)
