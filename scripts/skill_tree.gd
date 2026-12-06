class_name SkillTree
extends Control
## 技能树窗口里摆技能格子的区域: 按配置里的 pos 摆格子, 在格子后面画"前置技能 -> 后面的技能"的连线。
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
## 用到几列 x 几行
var _extent := Vector2i.ONE

## 按给的那批技能建格子(人物看得到的那些, SkillUI 按 SkillDB.skills_for 给; 不传 = 全部技能)。
## 调用之前要先把界面上已有的格子清掉(SkillUI._rebuild_tree)
func build(p_defs: Array[SkillDef] = []) -> void:
	defs = p_defs if not p_defs.is_empty() else SkillDB.skills()
	_slots.clear()
	_extent = SkillDB.tree_size(defs)
	custom_minimum_size = Vector2(_extent) * ItemSlot.SIZE + Vector2(_extent - Vector2i.ONE) * GAP
	for def in defs:
		var slot := SkillSlot.new()
		slot.skill = def
		slot.position = Vector2(def.pos) * (ItemSlot.SIZE + GAP)
		add_child(slot)
		_slots[def.id] = slot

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

func _draw() -> void:
	for link in _links:
		draw_line(_center(link["from"]), _center(link["to"]), LINK_MET if link["met"] else LINK_OPEN, 3.0)

## 某个格子的中心(连线画在两个格子的中心之间, 中段被不透明的格子盖住, 只露出格子之间的那一段)
func _center(id: String) -> Vector2:
	var view: SkillSlot = _slots.get(id)
	return view.position + Vector2.ONE * ItemSlot.SIZE * 0.5 if view != null else Vector2.ZERO
