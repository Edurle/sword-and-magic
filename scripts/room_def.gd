class_name RoomDef
extends RefCounted
## 布局里的一个房间(DungeonLayout 里的一份纯数据): 占单元网格上的一个矩形, 有一个类型。
## 不依赖场景节点; 地牢里由 Room 按它建出真正的房间(地面的大小、门、刷什么怪)。
##
##   cell   房间的 id: 左上角那个单元的格子(地牢的 visited / cleared 也按它记)
##   size   几个单元宽 x 几个单元深。1 ~ 9 个单元, 每边最多 3 个, 都是矩形(不是 L 形, 中间也不掏空)
##   kind   类型: 普通房 / 起点房 / 精英房 / 奇遇房 / Boss 房
##   anchor 锚格: 这个房间在小地图上的那一格(相对左上角的偏移), 也是它和别的房间连接的地方——门只开在锚格相邻的两个房间之间
##          (DungeonLayout._link), 所以小地图上相通的房间边对着边、连线横平竖直。生成的地城里房间是从锚格长出来的, 房间有多大
##          小地图上都是这一格(DungeonLayout.map_bounds / Minimap)
## 一个单元 = 一屏(DungeonLayout.UNIT)。Boss 房固定 3 x 2, 奇遇房固定 1 x 1(见 DungeonLayout)。
## 起点 / Boss 房同时也是起点房或 Boss 房这件事看 DungeonLayout.start_cell / boss_cell: 只有一个房间的地城里两个是同一个。

enum Kind { NORMAL, START, ELITE, EVENT, BOSS }
## 类型在配置里的写法, 和 Kind 一个顺序(地牢的 bg / bgm 按它挑, 见 Art.parse_room_choice)
const KIND_NAMES := ["normal", "start", "elite", "event", "boss"]

## 首访编排。没有指定时沿用地牢的随机表。
var sequence := -1
var lineup: Array[String] = []
var event_id := ""
var cell := Vector2i.ZERO
var size := Vector2i.ONE
var kind := Kind.NORMAL
var anchor := Vector2i.ZERO

## p_anchor 不写(-1, -1)= 房间里最居中的那个单元(手摆的布局用: 一格的房间就是它自己)
func _init(p_cell := Vector2i.ZERO, p_size := Vector2i.ONE, p_kind := Kind.NORMAL, p_anchor := Vector2i(-1, -1)) -> void:
	cell = p_cell
	size = p_size.max(Vector2i.ONE)
	kind = p_kind
	anchor = p_anchor if p_anchor.x >= 0 and p_anchor.y >= 0 else centre_offset(size)

## 房间里最居中的那个单元相对左上角的偏移(偶数的长短取靠左 / 靠上的那个)
static func centre_offset(p_size: Vector2i) -> Vector2i:
	return (p_size.max(Vector2i.ONE) - Vector2i.ONE) / 2

## 锚格在网格上的格子
func anchor_cell() -> Vector2i:
	return cell + anchor

## 房间占的那几个单元(含端点)
func rect() -> Rect2i:
	return Rect2i(cell, size)

## 几个单元
func units() -> int:
	return size.x * size.y

## 单元格子 c 是不是在这个房间里
func contains(c: Vector2i) -> bool:
	return rect().has_point(c)

## 字符图(to_ascii)上的记号。小地图上只用颜色, 不写它
func marker() -> String:
	match kind:
		Kind.START: return "S"
		Kind.BOSS: return "B"
		Kind.ELITE: return "E"
		Kind.EVENT: return "!"
	return "#"

## 类型在配置里的写法(normal / start / elite / event / boss)
func kind_id() -> String:
	return KIND_NAMES[kind]

## 类型在界面上的名字(已翻译)
func kind_name() -> String:
	match kind:
		Kind.START: return I18n.t("START")
		Kind.ELITE: return I18n.t("ELITE")
		Kind.EVENT: return I18n.t("EVENT")
		Kind.BOSS: return I18n.t("BOSS")
	return I18n.t("NORMAL")
