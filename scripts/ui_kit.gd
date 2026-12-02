class_name UiKit
extends RefCounted
## 用代码搭界面时 HUD 和 ItemUI 共用的几样: 颜色、面板样式、文字、按钮。

const HINT := Color("9aa6bf")
const KEY := Color("ffd96a")
const TEXT := Color("e1e6f0")
const GOOD := Color("8ee6a0")
const BAD := Color("ff7a7a")

## 底部那一排(物品快捷栏 / 技能栏 / 左下角的规则说明)离屏幕底多远。它的下面贴着屏幕底是一条经验条(CharacterUI)
const BOTTOM := 22.0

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
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	if border.a > 0.0:
		sb.border_color = border
		sb.set_border_width_all(1)
	return sb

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
