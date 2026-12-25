class_name Projectile
extends Hazard
## 飞行物(技能判定段的 kind = shot 或职业普攻的 shot, 和 DNF 的子弹 / 剑气一样): 朝施放者的朝向直线飞, 地上的范围(HitArea)和判定框都跟着它走——
## 谁的受击圆碰到它、高度又够得着, 谁挨打(任务 64, 见 Hitbox.reaches)。
##
##   - 判定框跟着它走, 每个目标只结算一次(没掷中也是); 伤害 / 命中率 / 暴击 / 等级压制按施放者算(Hitbox.attacker)
##   - 职业普攻的 shot_targets 限制贯穿人数，未命中不计。
##   - pierce 不写 = 穿过去(每个目标吃一下, 飞到头才没), false = 第一次命中之后就没
##   - 人物放的飞行物也打得碎可破坏物(BattleSpace._resolve_breakable): 不穿透的打中一个就没了, 和打中人一样
##   - 飞满 range(像素), 或者脚底出了场地, 就没了; 放出它的实体被释放 / 挪走了也跟着没(Hazard)
##   - 在空中放出来的飞在空中(离地高度 = 起飞时施放者的), 所以能越过矮的怪、够得着高的
## shape 为 arrow / rivet 时使用箭矢或铆钉的静态外形，其他画面是占位的: 一个按技能特效颜色画的光点拖着一条尾迹。判定段写了自己的画面(AttackDef.visual, 任务 66)就换上它: 摆在判定框的中心、跟着它飞,
## 没了的时候留在原地自己收尾(SkillFx 的收尾)

var travelled := 0.0
var _box: Hitbox = null

## 从 caster 身上放一个。world = caster 所在的 World(房间的), arena = 那个房间的场地
static func launch(world: Node, arena: Arena, caster: Entity, def: AttackDef) -> Projectile:
	var p := Projectile.new()
	p._enter(world, arena, caster, def)
	return p

func _ready() -> void:
	_box = Hitbox.new(caster, def, self)
	hitboxes.append(_box)
	mount_visual(Vector2(0.0, _draw_y()))
	if battle != null:
		battle.hit_landed.connect(_on_hit_landed)
		battle.breakable_hit.connect(_on_breakable_hit)

func _physics_process(delta: float) -> void:
	var step := def.shot_speed * delta
	travelled += step
	global_position.x += float(facing) * step
	queue_redraw()
	if travelled >= def.range or not arena.ground_rect().has_point(global_position):
		vanish()

## 打中了人: 不穿透的到此为止(把自己的判定撤掉, BattleSpace 结算完这一下就不再拿它打别人)
func _on_hit_landed(_attacker: Entity, _target: Entity, hitbox: Hitbox, _damage: int) -> void:
	_consume(hitbox)

## 打中了可破坏物(见 BattleSpace._resolve_breakable): 不穿透的也到此为止
func _on_breakable_hit(_attacker: Entity, hitbox: Hitbox, _breakable: Breakable) -> void:
	_consume(hitbox)

## 不穿透的: 把自己的判定撤掉、没了。别人的判定框不理
func _consume(hitbox: Hitbox) -> void:
	if hitbox == _box and (not def.pierce or (def.shot_targets > 0 and hitbox.landed_count >= def.shot_targets)):
		hitboxes.erase(hitbox)
		release_visual()
		queue_free()

## 光点画在离节点原点多高(y 向上为负): 判定框的中心。节点原点是脚底, 在空中放出来的要再往上 height——
## 画面和判定框一样高, 不然空中放的刀看着是贴着地面飞的
func _draw_y() -> float:
	return -height - (def.box.position.y + def.box.size.y * 0.5)

func _draw() -> void:
	if not draws_placeholder():
		return
	var c := def.fx_color
	if def.shot_shape != "":
		draw_set_transform(Vector2(0, _draw_y()), 0, Vector2(facing, 1))
		var ink := Color("382336")
		var gold := Color("ffe6a2")
		if def.shot_shape == "arrow":
			var width := 10.0 if def.charge_cost > 0 else 6.0
			draw_line(Vector2(-82, 0), Vector2(10, 0), ink, 5, true)
			draw_line(Vector2(-82, 0), Vector2(10, 0), gold, 2, true)
			for side: int in [-1, 1]:
				var vane := PackedVector2Array([Vector2(-80, 0), Vector2(-90, side * width), Vector2(-69, side * width), Vector2(-55, 0)])
				draw_colored_polygon(vane, c)
				draw_polyline(vane, ink, 1.4, true)
			var head := PackedVector2Array([Vector2(29, 0), Vector2(-3, -width), Vector2(3, 0), Vector2(-3, width)])
			draw_colored_polygon(head, c)
			draw_polyline(head + PackedVector2Array([head[0]]), ink, 1.7, true)
			draw_line(Vector2(4, 0), Vector2(24, 0), Color.WHITE, 2, true)
		else:
			draw_line(Vector2(-43, 0), Vector2(-6, 0), Color(c, 0.55), 5, true)
			draw_rect(Rect2(-18, -7, 28, 14), ink)
			draw_rect(Rect2(-16, -5, 24, 10), c)
			draw_rect(Rect2(-18, -8, 6, 16), gold)
			draw_line(Vector2(-13, -3), Vector2(7, -3), Color.WHITE, 2, true)
		return
	draw_line(Vector2(-float(facing) * 46.0, _draw_y()), Vector2(0.0, _draw_y()), Color(c, 0.45), 5.0)
	draw_set_transform(Vector2(0.0, _draw_y()), 0.0, Vector2(1.7, 0.8))
	draw_circle(Vector2.ZERO, 13.0 * def.fx_size, Color(c, 0.9))
	draw_circle(Vector2.ZERO, 6.5 * def.fx_size, Color(1.0, 1.0, 1.0, 0.95))
