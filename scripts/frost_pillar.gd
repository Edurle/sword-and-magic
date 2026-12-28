class_name FrostPillar
extends Breakable
## 施法临时生成的冰柱。只作这次攻击的掩体，不挤占通道。借用可破坏物的受击圆和
## BattleSpace 对同一击的去重，不掉落、不计任务、不让地面持续伤害或召唤物代拆。
const ICE := Color("5adfff")
const AMBER := Color("ffaf42")
var exposed := false
var duelist: Entity

func setup(player: Entity, stage: Arena, point: Vector2) -> void:
	duelist = player
	arena = stage
	var spec := BreakableDef.new()
	spec.shape = "spire"
	spec.blocking = false
	spec.height = 162
	spec.size = Vector2(98,62)
	apply_def(spec)
	position = point-size*0.5

func open(count: int) -> void:
	exposed = true
	left = count
	queue_redraw()

func strike(h: Hitbox) -> void:
	if not exposed or left <= 0 or h.attacker != duelist or is_queued_for_deletion():
		return
	if h.def.kind not in [AttackDef.Kind.MELEE,AttackDef.Kind.SHOT] or h.def.damage <= 0:
		return
	left -= 1
	FxDB.spawn(arena,arena.to_local(foot())-Vector2(0,76),"glint")
	queue_redraw()

## 容器爆炸和场景碰撞不计作玩家敲击。
func take_hit(_attacker: Entity, _strength := 1, _cause: Dictionary = {}) -> void:
	pass

func scatter(boss: Monster, reach: Vector2) -> void:
	var field := HitArea.ellipse(0,0,reach.x,reach.y)
	for e in _battle.entities:
		var m := e as Monster
		if m == null or m == boss or m.team != boss.team or m.arena != arena or m.rank == Monster.Rank.BOSS:
			continue
		if field.meets_circle(foot(),1,m.global_position,m.circle_radius()):
			m.try_ailment({"kind":"freeze","time":1.15,"chance":100.0,"level":m.combat_level()},duelist,m.has_shield(CharacterDB.Shield.MAGIC))

func _facet(base: Vector2, tip: Vector2, width: float, col: Color) -> void:
	var cross := (base-tip).normalized().orthogonal()*width
	var a := base.lerp(tip,0.66)+cross
	var b := base.lerp(tip,0.72)-cross
	var mid := base.lerp(tip,0.54)+cross*0.31
	var l := base+cross*0.83
	var r := base-cross*0.76
	var body := PackedVector2Array([tip,a,l,base+Vector2(0,8),r,b])
	draw_colored_polygon(body,col.darkened(0.4))
	draw_colored_polygon(PackedVector2Array([tip,a,mid,b]),col.lightened(0.67))
	draw_colored_polygon(PackedVector2Array([tip,mid,b]),col)
	draw_colored_polygon(PackedVector2Array([mid,l,a]),col.lightened(0.22))
	draw_colored_polygon(PackedVector2Array([mid,base+Vector2(0,8),r,b]),col.darkened(0.18))
	draw_polyline(PackedVector2Array([l,mid,b,tip]),Color.WHITE,2,true)
	body.append(tip)
	draw_polyline(body,MonsterRite.INK,5,true)
	draw_polyline(body,col.lightened(0.5),2,true)

func _draw() -> void:
	if left == 0:
		return
	var p := size*0.5
	var col := AMBER if exposed else ICE
	_facet(p-Vector2(16,4),p+Vector2(-54,-112),21,col)
	_facet(p+Vector2(15,0),p+Vector2(53,-98),18,col)
	_facet(p,p-Vector2(3,162),33,col)
	if exposed:
		draw_polyline(PackedVector2Array([p-Vector2(24,108),p-Vector2(-7,81),p-Vector2(9,65),p+Vector2(19,-39)]),MonsterRite.INK,5,true)
		for i in left:
			var dot := p+Vector2((i-(left-1)*0.5)*24,20)
			draw_circle(dot,10,MonsterRite.INK)
			draw_circle(dot,7,AMBER)
