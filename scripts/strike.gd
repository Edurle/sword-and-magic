class_name Strike
extends Hazard
## 近身判定(普攻 / 技能 / 怪物的招的普通判定段, AttackDef.Kind.MELEE): 默认在出手位置判定，碰撞技可配置 follow 跟随脚点。
##
##   - 普通挥砍出现的那一刻抄下施放者的脚底位置 / 朝向 / 离地高度, 之后不动: 人往前冲、转身、往下落, 它都留在原地。
##     地上的范围(HitArea, 任务 64)= 放出它那一刻施放者脚底上的那一块, 按他当时的朝向
##   - 活 active_to - active_from 秒(判定窗口), 到点自己没; 每个目标只结算一次(多段技能的每一段是各放各的)
##   - 伤害 / 命中率 / 暴击 / 等级压制 / 减益 / 异常状态按施放者算(Hitbox.attacker); 打中了让施放者顿帧(Hazard.freezes_caster)——人就在跟前
##   - 施放者的攻击作废(被打中 / 死了 / 中了控制 / 连击接下一段)、施放者离开场景树, 它当场没(Entity.cancel_attack / _exit_tree)
##   - 放它的人在顿帧时它也停着: 判定窗口是施放者动作时间轴上的一段
## 人物的挥击由 Main 显示，方框只留给调试和没有画面的敌招。占位的判定框按技能特效颜色画出来, 窗口里渐渐淡掉。挂在房间 / 街区的 World 里, 和实体一起按纵深排序。
## 判定段写了自己的画面(AttackDef.visual, 任务 66)就换上它: 摆在它地上的范围的中心、地面上(要抬高 / 挪动在 visual 里写 offset);
## 窗口到了它留在原地自己播完(SkillFx 的收尾)

var _left := 0.0                     ## 判定窗口还剩几秒
var _total := 0.0                    ## 判定窗口一共几秒

## 在 caster 所在的位置放一个: world = caster 所在的 World(房间的), arena = 那个房间的场地。
## 判定框挂在它自己身上, 攻击者还是 caster
static func open(world: Node, arena: Arena, caster: Entity, seg: AttackDef) -> Strike:
	var s := Strike.new()
	s.freezes_caster = true
	s._enter(world, arena, caster, seg)
	s._total = seg.active_to - seg.active_from
	s._left = s._total
	s.hitboxes.append(Hitbox.new(caster, seg, s))
	# 画面摆在地上的范围的中心(HitArea.world_rect 的正中; 圆 / 椭圆就是圆心)
	var ground := seg.ground_area().world_rect(s.global_position, s.facing)
	s.mount_visual(ground.get_center() - s.global_position + Vector2(0.0, -s.height))
	return s

## 由 BattleSpace 在实体移动完成、统一结算命中之前同步，首帧也使用前冲后的脚点。
func sync_contact() -> void:
	if def.follow and is_instance_valid(caster) and caster.arena == arena:
		global_position = caster.global_position
		height = caster.height

func _physics_process(delta: float) -> void:
	if is_instance_valid(caster) and caster.hitstop > 0.0:
		return   # 放它的人在顿帧: 动作时间不走, 判定窗口跟着停
	_left -= delta
	queue_redraw()
	if _left <= 0.0:
		vanish()

## 画面上的四个角(节点的坐标: 原点 = 放它的人当时的脚底, x 向右, y 向上为负)。相对脚点每帧画的是同一块
func _corners() -> PackedVector2Array:
	var dir := float(facing)
	var b := def.box
	var near := b.position.x * dir                     # 离脚底多远(向前)
	var far := (b.position.x + b.size.x) * dir
	var top := -height - b.position.y - b.size.y
	var bottom := -height - b.position.y
	return PackedVector2Array([Vector2(near, top), Vector2(far, top), Vector2(far, bottom), Vector2(near, bottom)])

func _draw() -> void:
	if not draws_placeholder() or (caster is Player and battle != null and not battle.debug_draw):
		return
	var k := clampf(_left / _total, 0.0, 1.0)         # 窗口还剩几成: 刚放出来是 1, 越剩越淡
	var c := def.fx_color
	var corners := _corners()
	var top := corners[0].y
	var bottom := corners[3].y
	var width := absf(corners[1].x - corners[0].x)
	# 这一块就是判定区: 淡淡铺一层、描一圈边
	draw_colored_polygon(corners, Color(c, 0.14 + 0.10 * k))
	var outline := corners.duplicate()
	outline.append(corners[0])
	draw_polyline(outline, Color(c, 0.5 + 0.45 * k), 2.0 * def.fx_size, true)
	# 里头三道斜着的刀光(从后上往前下), 越靠前越亮
	for i in 3:
		var t := float(i) / 2.0
		var head := width * (0.18 + 0.82 * t)          # 上端在判定区里的横向位置(0 = 后沿)
		var tail := head - width * 0.35                # 下端往后错开
		var band := PackedVector2Array()
		for p in [Vector2(head, top), Vector2(minf(head + width * 0.3, width), top),
				Vector2(minf(tail + width * 0.3, width), bottom), Vector2(tail, bottom)]:
			band.append(Vector2(corners[0].x + p.x * signf(corners[1].x - corners[0].x), p.y))
		draw_colored_polygon(band, Color(1.0, 1.0, 1.0, (0.12 + 0.22 * t) * (0.35 + 0.65 * k)))
