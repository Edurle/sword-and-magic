class_name Prop
extends Obstacle
## 城镇里的摆设: 房子, 摊位, 树, 枯树, 岩石, 石柱, 木桶, 路灯, NPC。
## 节点原点 = 摆设在地面上的落脚点, 画面从这里往上长; 放在 World 里按 Y 排序, 和人物互相遮挡。
##
## 会挡路的摆设(房子, 摊位, 树干, 岩石 ...)同时也是一块地形: 脚底的占地区域不能穿过它, 登记方式和 Obstacle 一样;
## 路灯和 NPC 不挡路(人物之间本来就不卡位)。
## 开店的 NPC(写了 shop 的): 人物走到它旁边按 X 打开商店(见 Player.try_pick_up 和 Game.open_shop), 在旁边时头顶显示 X 键帽。
## 城镇配置(data/towns.json, 见 TownDB)里用字典描述摆设, 读进来之后 make() 把它翻译成节点。可以写的键见 KEYS, 例如:
##   {"kind": "tree", "at": Vector2(150, 440)}                 at = 树干根部
##   {"kind": "house", "at": Vector2(280, 500), "w": 400, "d": 100, "h": 330,
##    "wall": Color(...), "roof": Color(...)}                   房子 / 摊位: at = 前沿底边的中点, 往后(y 减小)延伸 d
##   {"kind": "npc", "at": Vector2(150, 440), "label": "Blacksmith", "tint": Color(...)}
##   {"kind": "npc", "at": Vector2(150, 440), "label": "Merchant", "tint": Color(...), "shop": "general_store"}   店员
##   {"kind": "npc", "at": Vector2(150, 440), "npc": "merchant", "label": "Merchant"}   写了 npc 的 NPC 能给任务(见 QuestDB / QuestLog)
##   {"kind": "lamp", "at": Vector2(440, 470), "glow": Color(...)}
##   {"kind": "pillar", "at": Vector2(280, 470), "h": 296}
##   {"kind": "prop", "at": Vector2(300, 470), "visual": "res://assets/props/signboard.png", "blocking": true, "w": 110, "d": 66}
##                 prop: 只有画面的摆设(装饰 / 建筑, 任务 44): 必写 visual; at 同房子 = 前沿底边的中点, w / d 是它的占地,
##                 blocking(不写 false)= 挡不挡路
## 画面(任务 44): 任何一种摆设都能写 visual(一段画面, 写法见 Art 的文件头): 有了就不再程序画, 占地 / 挡不挡路 / 能不能说话都不变;
## 没写 = 程序画的占位。名字 / X 键帽 / 任务记号照旧画在画面上面
## 每种摆设只读自己那几个键(见 make), 别的键写了也不起作用。

enum Kind { HOUSE, STALL, TREE, DEAD_TREE, ROCK, PILLAR, BARREL, LAMP, NPC, PROP }

## 描述一个摆设的字典里可以写的键(make() 读的就是这些); 读配置时按它认键(TownDB._check_keys)
const KEYS := ["kind", "at", "w", "d", "h", "wall", "roof", "tint", "glow", "label", "shop", "npc", "visual", "blocking"]
## kind 可以填的值, 和 Kind 一个顺序(kind_of 按它找; 不认识的名字当成树)
const KIND_NAMES := ["house", "stall", "tree", "dead_tree", "rock", "pillar", "barrel", "lamp", "npc", "prop"]
## prop(只有画面的摆设)不写 w / d 时的占地(宽 x 纵深)
const PROP_FOOTPRINT := Vector2(110.0, 66.0)

## 人物离 NPC 多近(横向 / 纵深, 像素)就能和它说话(按 X: 店员开商店, 有任务的开任务窗口)
const TALK_RANGE := Vector2(274.0, 219.0)
## 名字上面那个 X 键帽的大小
const BADGE := Rect2(-8.0, -114.0, 16.0, 16.0)   # 画的时候跟着占位画面一起放大(PLACEHOLDER_SCALE)

## 会挡路的摆设
const BLOCKING := [Kind.HOUSE, Kind.STALL, Kind.TREE, Kind.DEAD_TREE, Kind.ROCK, Kind.PILLAR, Kind.BARREL]
## 以落脚点为中心挡路的那种摆设, 挡路的范围(宽 x 纵深)
const FOOTPRINT := {
	Kind.TREE: Vector2(55, 27),
	Kind.DEAD_TREE: Vector2(55, 27),
	Kind.ROCK: Vector2(121, 66),
	Kind.PILLAR: Vector2(93, 49),
	Kind.BARREL: Vector2(60, 38),
}

var kind := Kind.TREE
## false = 只参与画面; true = 同时是一块地形
var blocking := false
## 挡路的范围的中心相对落脚点的偏移(房子 / 摊位往后延伸); 范围的大小用 size
var footprint_offset := Vector2.ZERO
## 房子 / 摊位的宽, 房子 / 石柱的高, 房子 / 摊位往后延伸的纵深
var width := 0.0
var height := 0.0
var depth := 0.0
var wall_color := Color("b5a48a")
var roof_color := Color("8a3b32")
## NPC 的袍子 / 路灯的光的颜色
var tint := Color(0.6, 0.65, 0.8)
var glow := Color("ffe6a3")
var label := ""
## 这个 NPC 开的商店(ShopDB 里的 id); 空 = 不是店员(和它说话没反应)。只有 NPC 有
var shop := ""
## 这个 NPC 的 id(towns.json 里的 npc): 任务表里 giver / turn_in 指它。空 = 没有名字的 NPC(任务指不到它)。只有 NPC 有
var npc := ""
## 头顶的任务记号(QuestLog.Mark): 0 没有 / 1 有能接的任务(!)/ 2 有能交的任务(?)/ 3 接着但还没够(灰的 ?)。
## 由 Game 在城镇里每帧按人物的任务日志刷(见 Game._update_npc_marks)
var quest_mark := 0:
	set(value):
		if quest_mark != value:
			quest_mark = value
			queue_redraw()
## 人物在旁边按 X 有没有反应: 它是店员, 或者有任务上的事(能接 / 能交 / 接着没够)。由 Game 刷(同上);
## Player.nearest_npc 只找得到它的
var talkable := false
## 人物在旁边、能和它说话: 名字上面显示 X 键帽
var highlighted := false:
	set(value):
		if highlighted != value:
			highlighted = value
			queue_redraw()

## 按字典里的描述生成一个摆设(格式见文件开头)
static func make(p: Dictionary) -> Prop:
	var prop := Prop.new()
	prop.kind = kind_of(p.get("kind", "tree"))
	prop.position = p["at"]
	prop.blocking = BLOCKING.has(prop.kind)
	match prop.kind:
		Kind.PROP:
			# 只有画面的摆设: 落脚点同房子(前沿底边的中点, 占地往后延伸 d); 挡不挡路自己写(不写不挡)
			prop.width = p.get("w", PROP_FOOTPRINT.x)
			prop.depth = p.get("d", PROP_FOOTPRINT.y)
			prop.size = Vector2(prop.width, prop.depth)
			prop.footprint_offset = Vector2(0.0, -prop.depth * 0.5)
			prop.blocking = p.get("blocking", false)
		Kind.HOUSE, Kind.STALL:
			# 落脚点 = 前沿的中点, 挡路的范围从落脚点往后延伸 depth
			prop.width = p.get("w", 329.0)
			prop.depth = p.get("d", 154.0)
			prop.height = p.get("h", 357.0)
			prop.size = Vector2(prop.width, prop.depth)
			prop.footprint_offset = Vector2(0.0, -prop.depth * 0.5)
			prop.wall_color = p.get("wall", prop.wall_color)
			prop.roof_color = p.get("roof", prop.roof_color)
		Kind.PILLAR:
			prop.height = p.get("h", 263.0)
			prop.size = FOOTPRINT[Kind.PILLAR]
		Kind.TREE, Kind.DEAD_TREE, Kind.ROCK, Kind.BARREL:
			prop.size = FOOTPRINT[prop.kind]
		Kind.LAMP:
			prop.glow = p.get("glow", prop.glow)
		Kind.NPC:
			prop.tint = p.get("tint", prop.tint)
			prop.shop = str(p.get("shop", ""))
			prop.npc = str(p.get("npc", ""))
	prop.label = p.get("label", "")
	if p.has("visual"):
		prop.visual = p["visual"]
	return prop

## 这个 NPC 是不是店员(开着一家配置里有的商店)
func is_keeper() -> bool:
	return kind == Kind.NPC and shop != "" and ShopDB.has(shop)

## 人物的脚底(世界坐标)在不在和这个 NPC 说话的范围里(横向 / 纵深各不超过 TALK_RANGE)
func in_talk_range(feet: Vector2) -> bool:
	var d := feet - global_position
	return absf(d.x) <= TALK_RANGE.x and absf(d.y) <= TALK_RANGE.y

## 配置里 kind 的名字 -> 摆设的种类; 不认识的名字当成树
static func kind_of(p_name: String) -> Kind:
	var k := Kind.TREE
	var i := KIND_NAMES.find(p_name)
	if i >= 0:
		k = i as Kind
	return k

# ---------------------------------------------------------------- 登记为地形
## 只有挡路的摆设才登记到碰撞管理器(和 Obstacle 一样)
func _enter_tree() -> void:
	if blocking:
		super._enter_tree()

func _ready() -> void:
	talkable = is_keeper()   # 之后由 Game 在城镇里每帧按人物的任务日志刷(见 Game._update_npc_marks)
	if blocking:
		super._ready()   # 登记成地形 + 挂画面(Obstacle 的)
	else:
		_add_visual()

## 摆设的画面挂在落脚点上(Obstacle 的是占地区域底边的中点): 摆设的原点本来就是落脚点 / 前沿底边的中点
func _visual_anchor() -> Vector2:
	return Vector2.ZERO

## 占地区域(世界坐标): 以"落脚点 + 偏移"为中心的 size 大小的矩形。Obstacle 的原点在矩形的左上角, 这里的原点在落脚点。
func footprint() -> Rect2:
	return Rect2(global_position + footprint_offset - size * 0.5, size)

# ---------------------------------------------------------------- 绘制
## 程序画的占位; 配了画面(visual)的只画名字 / 键帽 / 任务记号(画面是 ArtNode 画的, 挂在下面)
var route_target := false:
	set(value):
		if route_target != value:
			route_target = value
			queue_redraw()

func _draw() -> void:
	_draw_footing()
	if visual.is_empty() and kind == Kind.NPC:
		var person := RealmArt.crop(RealmArt.find("props", label))
		if person != null:
			var h := 237.0
			var w := h * person.get_width() / person.get_height()
			RealmArt.draw_contact(self, Vector2.ZERO, 98, 0.42)
			draw_texture_rect(person, Rect2(-w * 0.5, -h, w, h), false)
			_draw_over(h)
			return
	if visual.is_empty():
		# 程序画的占位画面是按人物 105 高的时候写的: 整体放大(GameData.PLACEHOLDER_SCALE, 人物现在 288 高),
		# 配置里的宽 / 高是场地坐标, 先换回那一套坐标
		var k := GameData.PLACEHOLDER_SCALE
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
		match kind:
			Kind.HOUSE: _draw_house(width / k, height / k)
			Kind.STALL: _draw_stall(width / k)
			Kind.TREE: _draw_tree()
			Kind.DEAD_TREE: _draw_dead_tree()
			Kind.ROCK: _draw_rock()
			Kind.PILLAR: _draw_pillar(height / k)
			Kind.BARREL: _draw_barrel()
			Kind.LAMP: _draw_lamp()
			Kind.NPC: _draw_npc()
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_over()

## 房子: 前墙(木框架 + 门窗) + 人字形的屋顶。原点 = 前墙底边的中点。w / h = 宽 / 墙高, 按占位画面那一套坐标(见 _draw)
func _draw_house(w: float, h: float) -> void:
	var left := -w * 0.5
	# 墙 + 木框架
	draw_rect(Rect2(left, -h, w, h), wall_color)
	var beam := wall_color.darkened(0.45)
	var bays := maxi(2, int(w / 52.0))
	for i in bays + 1:
		var x := left + w * float(i) / float(bays)
		draw_line(Vector2(x, -h), Vector2(x, 0.0), beam, 3.0)
	draw_line(Vector2(left, -h * 0.5), Vector2(-left, -h * 0.5), beam, 3.0)
	# 门窗
	var door := Rect2(-16.0, -58.0, 32.0, 58.0)
	draw_rect(door, Color("2a1c12"))
	draw_rect(Rect2(door.position - Vector2(3.0, 3.0), door.size + Vector2(6.0, 3.0)), beam, false, 2.0)
	for side: float in [-1.0, 1.0]:
		var wx := side * w * 0.3 - 15.0
		draw_rect(Rect2(wx, -h + 18.0, 30.0, 24.0), Color("ffd98a"))
		draw_rect(Rect2(wx, -h + 18.0, 30.0, 24.0), beam, false, 2.0)
		draw_line(Vector2(wx + 15.0, -h + 18.0), Vector2(wx + 15.0, -h + 42.0), beam, 1.5)
	# 屋顶: 比墙宽一点的人字形, 屋檐下有一条影子
	var ridge_y := -h - minf(54.0, w * 0.38)
	draw_polygon(PackedVector2Array([Vector2(left - 12.0, -h), Vector2(-left + 12.0, -h), Vector2(0.0, ridge_y)]), PackedColorArray([roof_color]))
	draw_line(Vector2(left - 12.0, -h), Vector2(-left + 12.0, -h), roof_color.darkened(0.35), 6.0)
	draw_rect(Rect2(left, -h, w, 8.0), Color(0, 0, 0, 0.22))

## 市集摊位: 柜台 + 两根柱子撑着的条纹雨棚。原点 = 柜台前沿底边的中点。w = 宽, 按占位画面那一套坐标(见 _draw)
func _draw_stall(w: float) -> void:
	var left := -w * 0.5
	var top := -80.0
	for x: float in [left + 4.0, -left - 4.0]:
		draw_line(Vector2(x, top), Vector2(x, 0.0), Color("4a3826"), 4.0)
	var stripes := maxi(3, int(w / 20.0))
	for i in stripes:
		var x0 := left - 8.0 + (w + 16.0) * float(i) / float(stripes)
		var x1 := left - 8.0 + (w + 16.0) * float(i + 1) / float(stripes)
		var colors := PackedColorArray([roof_color if i % 2 == 0 else Color("f2ecdc")])
		draw_polygon(PackedVector2Array([Vector2(x0, top), Vector2(x1, top), Vector2(x1, top + 18.0), Vector2(x0, top + 22.0)]), colors)
	# 柜台和货物
	draw_rect(Rect2(left, -34.0, w, 34.0), wall_color)
	draw_rect(Rect2(left, -34.0, w, 5.0), wall_color.lightened(0.25))
	var goods := [Color("e05a4a"), Color("f0c04a"), Color("6ab04a")]
	for i in 3:
		draw_circle(Vector2(left + w * (0.25 + 0.25 * float(i)), -38.0), 7.0, goods[i])

func _draw_tree() -> void:
	_shadow(34.0)
	draw_rect(Rect2(-6.0, -46.0, 12.0, 46.0), Color("5a3f2a"))
	var dark := Color("2f6b3a")
	draw_circle(Vector2(-16.0, -64.0), 24.0, dark)
	draw_circle(Vector2(16.0, -66.0), 22.0, dark)
	draw_circle(Vector2(0.0, -86.0), 28.0, dark)
	draw_circle(Vector2(-7.0, -92.0), 15.0, Color("449553"))

func _draw_dead_tree() -> void:
	_shadow(22.0)
	var wood := Color("4a4048")
	draw_polygon(PackedVector2Array([Vector2(-7.0, 0.0), Vector2(-4.0, -62.0), Vector2(5.0, -72.0), Vector2(7.0, 0.0)]), PackedColorArray([wood]))
	draw_line(Vector2(-3.0, -42.0), Vector2(-26.0, -72.0), wood, 4.0)
	draw_line(Vector2(2.0, -54.0), Vector2(24.0, -88.0), wood, 4.0)
	draw_line(Vector2(-24.0, -68.0), Vector2(-34.0, -82.0), wood, 2.5)
	draw_line(Vector2(22.0, -84.0), Vector2(30.0, -98.0), wood, 2.5)

func _draw_rock() -> void:
	_shadow(54.0)
	var stone := Color("6f7686")
	draw_polygon(PackedVector2Array([
		Vector2(-24.0, 0.0), Vector2(-20.0, -18.0), Vector2(-6.0, -30.0), Vector2(12.0, -26.0), Vector2(24.0, -10.0), Vector2(20.0, 0.0),
	]), PackedColorArray([stone]))
	draw_polygon(PackedVector2Array([Vector2(-20.0, -18.0), Vector2(-6.0, -30.0), Vector2(12.0, -26.0), Vector2(2.0, -16.0)]), PackedColorArray([stone.lightened(0.18)]))

## h = 石柱的高, 按占位画面那一套坐标(见 _draw)
func _draw_pillar(h: float) -> void:
	_shadow(46.0)
	var stone := Color("9aa0b0")
	draw_rect(Rect2(-14.0, -h, 28.0, h - 8.0), stone)
	for i in 3:
		var x := -7.0 + 7.0 * float(i)
		draw_line(Vector2(x, -h + 10.0), Vector2(x, -10.0), stone.darkened(0.18), 2.0)
	draw_rect(Rect2(-20.0, -h - 10.0, 40.0, 10.0), stone.lightened(0.12))
	draw_rect(Rect2(-20.0, -8.0, 40.0, 8.0), stone.darkened(0.2))

func _draw_barrel() -> void:
	_shadow(28.0)
	draw_rect(Rect2(-11.0, -30.0, 22.0, 30.0), Color("7a5a36"))
	for y: float in [-24.0, -8.0]:
		draw_line(Vector2(-11.0, y), Vector2(11.0, y), Color("3a3f4c"), 3.0)
	_ellipse(Vector2(0.0, -30.0), Vector2(11.0, 4.0), Color("a07a4c"))

func _draw_lamp() -> void:
	_shadow(16.0)
	var iron := Color("2c2f3a")
	draw_line(Vector2(0.0, 0.0), Vector2(0.0, -78.0), iron, 5.0)
	draw_line(Vector2(-8.0, 0.0), Vector2(8.0, 0.0), iron, 4.0)
	draw_circle(Vector2(0.0, -84.0), 24.0, Color(glow, 0.16))
	draw_circle(Vector2(0.0, -84.0), 8.0, glow)
	draw_arc(Vector2(0.0, -84.0), 11.0, 0.0, TAU, 16, iron, 2.0)

func _draw_npc() -> void:
	_shadow(30.0)
	draw_rect(Rect2(-12.0, -42.0, 24.0, 42.0), tint)
	draw_rect(Rect2(-12.0, -42.0, 24.0, 6.0), tint.darkened(0.3))
	draw_circle(Vector2(0.0, -52.0), 9.0, Color("f0cfae"))
	draw_rect(Rect2(-9.0, -61.0, 18.0, 6.0), tint.darkened(0.45))

## 画在画面上面的东西: NPC 的名字、能说话时的 X 键帽、任务记号(有画面的摆设也要画)。
## 名字用自己的字号写(字放大了会糊); 键帽和记号跟着占位的 NPC 一起放大(那一套坐标: NPC 的头顶在 -64)
func _draw_over(standing_height := 0.0) -> void:
	if kind != Kind.NPC:
		return
	var k := GameData.PLACEHOLDER_SCALE
	if standing_height > 0:
		var font := UiKit.font()
		var text := I18n.t(label)
		var span := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 18
		var badge := Rect2(-span / 2, -standing_height - 32, span, 23)
		UiKit.draw_nameplate(self, badge, QuestChart.SEA if route_target else Color("f5ce87"))
		if route_target:
			QuestChart.pin(self, Vector2(-span * 0.5 - 15, badge.get_center().y), 12)
		draw_string(font, badge.position + Vector2(0, 17), text, HORIZONTAL_ALIGNMENT_CENTER, span, 15, Color("ffedcb"))
		if highlighted and talkable:
			UiKit.draw_key_badge(self, Rect2(-11, badge.position.y - 27, 22, 22), SkillDB.action_key("pick_up"))
		if quest_mark != QuestLog.Mark.NONE:
			UiKit.draw_quest_mark(self, Vector2(span * 0.5 + 12, badge.get_center().y), quest_mark)
		return
	if label != "":
		var font := UiKit.font()
		var text := I18n.t(label)
		draw_string_outline(font, Vector2(-110.0, -72.0 * k), text, HORIZONTAL_ALIGNMENT_CENTER, 220, 26, 7, Color(0, 0, 0, 0.8))
		draw_string(font, Vector2(-110.0, -72.0 * k), text, HORIZONTAL_ALIGNMENT_CENTER, 220, 26, Color("f2ead6"))
	# 人物在旁边: 名字上面一个 X 键帽(和它说话 = 打开它的商店 / 任务窗口); 有任务上的事: 头顶一个记号(能接的金色的 ! / 能交的 ? / 接着还没够的灰的 ?)
	if highlighted and talkable or quest_mark != QuestLog.Mark.NONE:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
		if highlighted and talkable:
			UiKit.draw_key_badge(self, BADGE, SkillDB.action_key("pick_up"))
		if quest_mark != QuestLog.Mark.NONE:
			UiKit.draw_quest_mark(self, Vector2(22.0, -84.0), quest_mark)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## 脚下的椭圆阴影, 让摆设看起来站在地上
func _shadow(w: float) -> void:
	_ellipse(Vector2.ZERO, Vector2(w * 0.5, w * 0.2), Color(0, 0, 0, 0.25))

func _ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * float(i) / 20.0
		pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	draw_colored_polygon(pts, color)
