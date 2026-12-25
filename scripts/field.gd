class_name Field
extends Hazard
## 持续区域(技能判定段的 kind = field, 和 DNF 的阵 / 火海一样): 地面上的一个椭圆。写了 pull 的(任务 66)还把打中的目标往中心吸。
##
##   - 出现的那一下先结算一次, 之后每隔 interval 秒一下: 受击圆碰到椭圆的目标都算(任务 64: 圆心 = 脚底, 脚底出了一点椭圆也挨打), 不看高度;
##     每一下是一个新的判定(各掷各的命中 / 暴击), 这一轮里够得着的目标挨个都结算, 然后撤(Hitbox.once, 见 BattleSpace._resolve);
##     pulse_only 为 true 时空拍直接结束。默认没人 / 全 Miss 的那一拍留着判定, 下一步走进来的当场挨一下
##   - 伤害 / 命中率 / 暴击 / 等级压制按施放者算(Hitbox.attacker); 段上的减益每一下打中了都重新上
##   - follow = true 的中心跟着施放者走(在他前面 reach 像素), 不写的出现之后不动
##   - 持续 field_time 秒, 最后 FADE 秒淡出
## 画面是占位的: 地上一块按技能特效颜色画的椭圆, 一明一暗地跳。挂在场地(Arena)下面: 画在地面的上面、实体和障碍的下面。
## 判定段写了自己的画面(AttackDef.visual, 任务 66)就换上它: 摆在椭圆的中心、地面上(画面立在这个原点上); 到时间了它留在原地自己收尾
## (SkillFx 的收尾——淡出也是它自己的事, 这里不再压一层透明度)。
## 每换一个节拍(出现之后, 每隔 interval 秒的那一下)叫画面的 SkillFx.beat() 一下(任务 113): 空间裂缝每一拍亮一下、当中斩出一道横闪;
## 出现的那一下不算(它正在裂开)
## pull(任务 66 的吸引)在 BattleSpace._resolve: 每一下打中了把目标往这个节点的原点吸

## 最后这么久淡出(秒)
const FADE := 0.4

var _left := 0.0
var _until_tick := 0.0
var _time := 0.0

## 在 caster 身上(前面 reach 像素)开一个。arena = caster 所在的那块场地: 区域就挂在它下面, 跟着它画在地面的上面
static func open(arena: Arena, caster: Entity, def: AttackDef) -> Field:
	var f := Field.new()
	f._enter(arena, arena, caster, def)
	f.global_position = caster.global_position + Vector2(float(caster.facing) * def.reach, 0.0)
	f._left = def.field_time
	f._until_tick = def.interval
	f._tick()
	f.mount_visual(Vector2.ZERO)
	return f

func _physics_process(delta: float) -> void:
	if def.follow and is_instance_valid(caster):
		global_position = caster.global_position + Vector2(float(caster.facing) * def.reach, 0.0)
	_left -= delta
	_until_tick -= delta
	_time += delta
	if _left <= delta * 0.5:
		# 到时间了(剩下的不足半帧): 最后那一下不再结算, 免得正好赶在结束的那一帧多打一下
		release_visual()
		queue_free()
		return
	queue_redraw()
	if _until_tick <= 0.0:
		_until_tick += def.interval
		_tick()
		beat_visual()

## 换一个新的节拍: 一个只结算一次的判定
func _tick() -> void:
	var box := Hitbox.new(caster, def, self)
	box.area = true
	box.once = true
	hitboxes.append(box)

func _draw() -> void:
	if not draws_placeholder():
		return
	var fade := clampf(_left / FADE, 0.0, 1.0)
	var c := def.fx_color
	var pulse := 0.5 + 0.5 * sin(_time * 10.0)
	_disc(def.radius, Color(c, (0.14 + 0.08 * pulse) * fade))
	_disc(def.radius * (0.55 + 0.12 * pulse), Color(c, 0.22 * fade))
	_ring(def.radius, Color(c, 0.85 * fade), 3.0)

func _outline(r: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 40:
		var a := TAU * float(i) / 40.0
		pts.append(Vector2(cos(a) * r.x, sin(a) * r.y))
	return pts

func _disc(r: Vector2, tint: Color) -> void:
	draw_colored_polygon(_outline(r), tint)

func _ring(r: Vector2, tint: Color, width: float) -> void:
	var pts := _outline(r)
	pts.append(pts[0])
	draw_polyline(pts, tint, width, true)
