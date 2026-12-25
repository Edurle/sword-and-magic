class_name SkillTree
extends Control
## 技能树窗口里摆技能格子的区域: 按配置里的 pos 摆格子，职业技能在上、公共技能在下。跨组有前置的整树保留连线和原位, 在格子后面画"前置技能 -> 后面的技能"的连线。
## 摆哪些技能由 SkillUI 给(这个职业看得到的: 转职 / 觉醒之后多出来的也在它们自己的格子上, 和别的职业的技能不一起画)。
## 它有多大(用到几列 x 几行)是它自己的事; 窗口里露得出来的那一块多大在 SkillUI(比它大就在那儿滚)。
## 格子长什么样、能不能学由 SkillUI 设。

## 格子之间留多少(连线画在这里)。16: 5 列是 304 px, 加上 8 px 的滚动条正好放进技能窗口 320 宽的视口里(SkillUI.TREE_VIEW);
## 三个窗口一排把屏幕的宽度占满了, 窗口不能再宽
const GAP := 16.0
## 前置满足了 / 还没满足的连线颜色
const LINK_MET := UiKit.KEY
const LINK_OPEN := Color("4c5570")

## 这棵树画的是哪些技能(SkillUI 建的时候给的: 人物看得到的那些, 见 SkillDB.skills_for)
var defs: Array[SkillDef] = []
## 技能 id -> SkillSlot
var _slots: Dictionary = {}
## 连线: [{"from": 前置技能的 id, "to": 技能的 id, "met": 前置满足了}]
var _links: Array = []
## 分组时两段的标题各占 24 像素。技能之间有跨组连线时不拆开。
const HEADER := 24.0
var _divider := 0.0

## 按给的那批技能建格子(人物看得到的那些, SkillUI 按 SkillDB.skills_for 给; 空表就不显示技能)。
## 调用之前要先把界面上已有的格子清掉(SkillUI._rebuild_tree)
func build(p_defs: Array[SkillDef]) -> void:
	defs = p_defs
	_slots.clear()
	var own: Array[SkillDef] = []
	var shared: Array[SkillDef] = []
	var linked := false
	for def in defs:
		if def.owner_class.is_empty():
			shared.append(def)
		else:
			own.append(def)
		for req: Dictionary in def.requires:
			var prev := SkillDB.skill(req.id)
			if prev != null and prev.owner_class.is_empty() != def.owner_class.is_empty():
				linked = true
	if linked or own.is_empty() or shared.is_empty():
		_divider = 0.0
		var extent := Vector2i.ONE if defs.is_empty() else SkillDB.tree_size(defs)
		custom_minimum_size = Vector2(extent) * (ItemSlot.SIZE + GAP) - Vector2.ONE * GAP
		for def in defs:
			_add_slot(def, Vector2(def.pos) * (ItemSlot.SIZE + GAP))
	else:
		_divider = _section(own, HEADER) + GAP
		custom_minimum_size = Vector2(304, _section(shared, _divider + HEADER))
	queue_redraw()

## 空行、空列不占位置。无前置的六招按解锁顺序排两行，同级按 id 排序。
func _section(group: Array[SkillDef], top: float) -> float:
	var rows: Array[int] = []
	var cols: Array[int] = []
	var compact := group.size() <= SkillBook.SLOT_COUNT
	for def in group:
		compact = compact and def.requires.is_empty()
		if not rows.has(def.pos.y):
			rows.append(def.pos.y)
		if not cols.has(def.pos.x):
			cols.append(def.pos.x)
	rows.sort()
	cols.sort()
	var width := SkillDB.TREE_COLS
	if compact and group.size() > width:
		width = ceili(group.size() * 0.5)
		group.sort_custom(func(a: SkillDef, b: SkillDef) -> bool:
			return a.id < b.id if a.req_level == b.req_level else a.req_level < b.req_level)
	var stride := ItemSlot.SIZE + GAP
	for i in group.size():
		var def := group[i]
		var col := i % width if compact else cols.find(def.pos.x)
		var row := floori(float(i) / width) if compact else rows.find(def.pos.y)
		_add_slot(def, Vector2(col * stride, top + row * stride))
	var height := ceili(float(group.size()) / width) if compact else rows.size()
	return top + height * stride - GAP

func _add_slot(def: SkillDef, at: Vector2) -> void:
	var view := SkillSlot.new()
	view.skill = def
	view.position = at
	add_child(view)
	_slots[def.id] = view

func slot(id: String) -> SkillSlot:
	return _slots.get(id)

func all_slots() -> Array:
	return _slots.values()

## 换一批连线(前置满足了没有变了才重画)
func set_links(links: Array) -> void:
	if links == _links:
		return
	_links = links
	queue_redraw()

func _heading(y: float, title: String, tint: Color) -> void:
	var font := UiKit.font()
	draw_string(font, Vector2(0, y + 15), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, tint)
	var x := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 10
	draw_line(Vector2(x, y + 10), Vector2(size.x, y + 10), Color(tint, 0.35))

func _draw() -> void:
	if _divider > 0:
		_heading(0, I18n.t("Class skills"), UiKit.KEY)
		_heading(_divider, I18n.t("Shared skills"), UiKit.HINT)
	for link in _links:
		draw_line(_center(link["from"]), _center(link["to"]), LINK_MET if link["met"] else LINK_OPEN, 3.0)

## 某个格子的中心(连线画在两个格子的中心之间, 中段被不透明的格子盖住, 只露出格子之间的那一段)
func _center(id: String) -> Vector2:
	var view: SkillSlot = _slots.get(id)
	return view.position + Vector2.ONE * ItemSlot.SIZE * 0.5 if view != null else Vector2.ZERO
