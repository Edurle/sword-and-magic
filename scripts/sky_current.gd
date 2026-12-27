class_name SkyCurrent
extends RegionalTerrain
## 首领招式的定向风带。只改变目标主动行走和跳跃的步速，不推待机、击退或技能位移。
## 父招式计时并负责回收，所有步速仍由 BattleSpace.floor_velocity 结算。

var rider: Entity
var flow := Vector2.ZERO

static func place(r: MonsterRite, start: Vector2, end: Vector2, reverse := false) -> SkyCurrent:
	var t := SkyCurrent.new()
	t.def = TrapDef.new()
	t.def.environment = "wind"
	t.def.size = (end-start).abs() + Vector2(194,109)
	t.rider = r.target
	t.arena = r.arena
	t.position = (start+end)*0.5 - Vector2(0,t.def.size.y*0.5)
	t.flow = start.direction_to(end) * (-1.0 if reverse else 1.0)
	r.add_child(t)
	t.state = State.FIRE
	return t

func tick(_delta: float) -> void:
	pass

func adjust_walk(e: Entity, walk: Vector2, _delta: float) -> Vector2:
	if e != rider or e.state not in [Entity.State.MOVE,Entity.State.JUMP] or e.is_rooted() or e.is_disabled():
		return walk
	if not area().has_point(e.global_position):
		return walk
	var speed := walk.dot(flow)
	return walk + flow * (speed*0.38 if speed > 0 else -speed*0.32)

func _draw() -> void:
	# 两侧留出中央的落点和脚底。
	var span := def.size - Vector2(194,109)
	var length := span.length()
	if length < 10:
		return
	var mid := Vector2(0,def.size.y*0.5)
	for side: int in [-1,1]:
		var origin := mid + flow.orthogonal()*side*42.0
		for i in 4:
			var tip := origin + flow*((i - 1.5)*length*0.25+9.0)
			var a := tip-flow*17
			var b := flow.orthogonal()*8
			var points := PackedVector2Array([a-b,tip,a+b])
			draw_polyline(points,MonsterRite.INK,7,true)
			draw_polyline(points,MonsterRite.MINT,3,true)
