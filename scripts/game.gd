class_name Game
extends Node2D
## 游戏流程: 城镇 -> 区域 -> 地牢, 以及回到城镇。
## 玩家、镜头和当前所在的地点都挂在本节点下面; 切换地点时黑屏, 把旧的地点整个换掉。
##
##   城镇(PlaceMap): 安全区, 由几个街区组成。走到场地的边缘换到相邻的街区(PlaceMap 自己管);
##                   后墙脚下的门通向各个区域
##   区域(PlaceMap): 安全区。后墙脚下的门通向这个区域的地牢; 从前门走下去回到城镇
##   地牢(Dungeon):  规则见 dungeon.gd。通关后按 R 再来一次(新的布局), 任何时候按 B 回城
##
## 切换地点(渐隐 -> 换地点 -> 渐显)期间 transitioning = true: 玩家输入锁定, 门不再触发。
## 开局在城镇, 画面从全黑渐显。

signal place_changed(place: Node)
signal transition_started
signal transition_finished

## 黑屏渐隐 / 渐显的时间(秒)
@export_range(0.0, 2.0, 0.01, "suffix:s") var fade_time := 0.25
## 全黑的时候停留多久, 给人看清要去的地方
@export_range(0.0, 3.0, 0.01, "suffix:s") var fade_hold := 0.45

@export var map_scene: PackedScene
@export var dungeon_scene: PackedScene

@onready var camera: Camera2D = $Camera
@onready var player: Player = $Player

## 当前所在的地点: PlaceMap(城镇 / 区域)或 Dungeon
var place: Node = null
## 最近一次进入的区域。从区域 / 地牢回城时, 玩家站在城镇里通往这个区域的那扇门前
var area: GameData.AreaDef = null
## 正在(或最近一次)挑战的地牢
var current_dungeon: GameData.DungeonDef = null
## 通关过的地牢 id -> true
var cleared: Dictionary = {}
var transitioning := false

var _fade: ColorRect
var _fade_title: Label
var _fade_sub: Label

func _ready() -> void:
	camera.make_current()
	player.died.connect(_on_player_died)
	_build_fade()
	# 开局在城镇: 画面从全黑渐显。不等待: 渐显完成之前 transitioning 一直是 true
	var def := GameData.town()
	_swap(_make_map(def, def.layout.start_cell), _town_spawn)
	_fade_to(0.0, def.display_name, "TOWN")

func _physics_process(_delta: float) -> void:
	if transitioning or not (place is PlaceMap):
		return
	# 走进一扇门 -> 它通向的地点(场地边缘上的出口由 PlaceMap 自己处理)
	for portal in (place as PlaceMap).current.portals:
		if portal.player_entering(player):
			_use_portal(portal)
			return

func _unhandled_input(event: InputEvent) -> void:
	if transitioning or not (place is Dungeon):
		return   # R / B 只在地牢里有用
	if (place as Dungeon).transitioning:
		return   # 正在切换房间
	if event.is_action_pressed("reset") and current_dungeon != null:
		retry_dungeon()
	elif event.is_action_pressed("back_to_town"):
		enter_town()

# ---------------------------------------------------------------- 去哪里
## 回到城镇。从区域 / 地牢回来时站在城镇里通往当前区域的那扇门前(那扇门所在的街区);
## 没有当前区域(刚开局)时站在城镇开局的街区。
func enter_town() -> void:
	var def := GameData.town()
	_go(_make_map.bind(def, _town_arrival_cell(def)), _town_spawn, def.display_name, "TOWN")

func enter_area(id: String) -> void:
	var a := GameData.area(id)
	if a == null:
		push_warning("GameData 里没有区域 %s" % id)
		return
	area = a
	var def := GameData.place_of(a)
	# 从前门走进来
	_go(_make_map.bind(def, def.layout.start_cell), _front_door_spawn, def.display_name, def.tag)

## 开始一个地牢。layout = null 时按地牢的定义随机生成布局。
func enter_dungeon(def: GameData.DungeonDef, layout: DungeonLayout = null) -> void:
	_go(_make_dungeon.bind(def, layout), Callable(), def.display_name, "DUNGEON  ·  " + def.describe())

## 再挑战一次当前的地牢(新的布局)
func retry_dungeon() -> void:
	if current_dungeon != null:
		enter_dungeon(current_dungeon)

func _use_portal(portal: Portal) -> void:
	if portal.target == Portal.Target.AREA:
		enter_area(portal.target_id)
		return
	var def := GameData.dungeon(portal.target_id)
	if def == null:
		push_warning("GameData 里没有地牢 %s" % portal.target_id)
		return
	enter_dungeon(def)

## 回城时开局的街区: 通往当前区域的那扇门所在的街区; 没有当前区域(刚开局)时是城镇开局的街区
func _town_arrival_cell(def: GameData.MapDef) -> Vector2i:
	if area != null:
		var p := def.place_of_portal(area.id)
		if p != null:
			return p.cell
	return def.layout.start_cell

## 回城时的落点: 通往当前区域的那扇门的前面; 没有当前区域时是所在街区的开局位置
func _town_spawn(m: PlaceMap) -> Vector2:
	if area != null:
		var p := m.def.place_of_portal(area.id)
		if p != null:
			return m.place_at(p.cell).arrival_at_portal(area.id)
	return m.current.spawn_point()

## 进区域时的落点: 前门里
func _front_door_spawn(m: PlaceMap) -> Vector2:
	return m.current.front_arrival()

# ---------------------------------------------------------------- 切换地点
## 切换地点的主流程: 渐隐 -> 换地点 -> 渐显。
## build 返回新的地点节点; spawn_at 在新的地点生成之后算出玩家站的位置(地牢的落点由 Dungeon 自己决定, 传空的 Callable)。
func _go(build: Callable, spawn_at: Callable, title: String, sub: String) -> void:
	if transitioning:
		return   # 上一次切换还没结束
	transition_started.emit()
	await _fade_to(1.0, title, sub)
	_swap(build.call(), spawn_at)
	await _fade_to(0.0)

## 换地点: 玩家先回到 Game 下面, 旧的地点整个换掉, 再把新的加进来。
func _swap(new_place: Node, spawn_at: Callable) -> void:
	# 玩家可能还在旧地点的某个场地的 World 里
	if player.get_parent() != self:
		player.reparent(self)
	if place != null:
		# 旧地点立刻移出场景树(不是只 queue_free): 它里面的节点马上从 BattleSpace 注销,
		# 不会和新地点的节点(屏幕坐标是重叠的)同时留在登记表里
		place.queue_free()
		remove_child(place)
	place = new_place
	add_child(place)
	if place is Dungeon:
		var d := place as Dungeon
		d.dungeon_cleared.connect(_on_dungeon_cleared)
		current_dungeon = d.def
		if player.is_dead():
			player.reset(d.player_entry)   # 死着换地点(再来一次): 过来时满血复活
	else:
		var m := place as PlaceMap
		m.left_to_town.connect(enter_town)
		for p in m.places:
			for portal in p.portals:
				if portal.target == Portal.Target.DUNGEON:
					portal.cleared = cleared.has(portal.target_id)
		if spawn_at.is_valid():
			_place_player(m.current, spawn_at.call(m))
	place_changed.emit(place)

## 把玩家挪进场地(参与 Y 排序), 更新它所在的场地, 镜头对准场地中央
func _place_player(target: Place, pos: Vector2) -> void:
	if player.get_parent() != target.world:
		player.reparent(target.world)
	player.arena = target.arena
	if player.is_dead():
		player.reset(pos)   # 死着换了地点(比如回城): 过来时满血复活
	else:
		player.global_position = pos
		player.velocity = Vector2.ZERO
		player.knockback = Vector2.ZERO
	camera.global_position = target.center

func _make_map(def: GameData.MapDef, start: Vector2i) -> PlaceMap:
	var m: PlaceMap = map_scene.instantiate()
	m.def = def
	m.start_cell = start
	m.player = player
	m.camera = camera
	return m

func _make_dungeon(def: GameData.DungeonDef, layout: DungeonLayout) -> Dungeon:
	var d: Dungeon = dungeon_scene.instantiate()
	d.player = player
	d.camera = camera
	d.def = def
	d.initial_layout = layout
	d.room_count = def.room_count
	d.grid_size = def.grid_size
	return d

func _on_dungeon_cleared() -> void:
	if current_dungeon != null:
		cleared[current_dungeon.id] = true

## 玩家死亡: 1.6 秒后在进入这个房间时的位置复活。期间换了地点(比如回城)就不再在这里复活。
func _on_player_died(_entity: Entity) -> void:
	await get_tree().create_timer(1.6).timeout
	if not player.is_dead():
		return
	var d := place as Dungeon
	if d != null:
		player.reset(d.player_entry)

# ---------------------------------------------------------------- 黑屏过渡
## 黑屏过渡。target = 1: 淡到黑, 全黑时中间显示要去的地方并停留 fade_hold 秒; target = 0: 从黑屏淡回来。
## 结束之前 transitioning 一直是 true, 玩家输入锁定。
func _fade_to(target: float, title := "", sub := "") -> void:
	transitioning = true
	player.input_locked = true
	_fade_title.text = title
	_fade_sub.text = sub
	if fade_time > 0.0:
		var tw := create_tween()
		tw.tween_property(_fade, "modulate:a", target, fade_time)
		await tw.finished
		if target >= 1.0 and fade_hold > 0.0:
			await get_tree().create_timer(fade_hold).timeout
	else:
		_fade.modulate.a = target
	if target <= 0.0:
		transitioning = false
		player.input_locked = false
		transition_finished.emit()

## 黑屏过渡用的一层: 盖在所有画面(包括 HUD)上面, 全黑时中间显示要去的地方
func _build_fade() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.modulate.a = 1.0
	layer.add_child(_fade)
	# 这一层渐显之后一直留在场景树里(只是变透明): 里面的东西都必须忽略鼠标, 否则屏幕正中的一块会一直吃掉点击
	var card := CenterContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.add_child(card)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)
	_fade_title = Label.new()
	_fade_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fade_title.add_theme_font_size_override("font_size", 40)
	_fade_title.add_theme_color_override("font_color", Color("ffd96a"))
	_fade_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_fade_title.add_theme_constant_override("outline_size", 6)
	box.add_child(_fade_title)
	_fade_sub = Label.new()
	_fade_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fade_sub.add_theme_font_size_override("font_size", 16)
	_fade_sub.add_theme_color_override("font_color", Color("c8d0e0"))
	box.add_child(_fade_sub)
