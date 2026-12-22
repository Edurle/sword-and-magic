extends Node2D
## 调试绘制(F1 开关):
##   青色 / 黄绿色矩形 = 精灵包围盒(出招中冻在出招那一刻; 高度按它算)   红色矩形 = 生效中的攻击判定框 box(近身判定 / 飞行物 / 持续区域, 都在放出去的东西身上;
##       画在出手的人那一行: 它的高度要和目标包围盒的高度重合)   黄色粗框(套在包围盒外面) = 霸体
##   白色粗框(套在包围盒外面) = 无敌(起身期间, 打不到)
##   白色小矩形 = 脚底占地区域(只用于地形卡位)   白色十字 = 脚底落点   白色圆 = 受击圆(圆心 = 脚底, 任务 64)
##   橙色的轮廓(矩形 / 圆 / 椭圆, 铺在地上) = 生效中的判定在地上的范围(HitArea): 它碰到谁的受击圆、高度又重合, 谁才挨打
##   橙色矩形 = 地形障碍的占地区域               "L3" = 所在的格(只是参照, 命中不看格)
##   粉色矩形 = 还没碎的可破坏物的受击框(占地区域往上长这么高; 挡路的那些的占地区域在上面那一圈里), 粉白色的圆 = 它的受击圆, "B2" = 还能挨几下
##   橙红色矩形 = 陷阱伤人的范围, 旁边写着名字和现在的状态(armed / warn / fire / cooldown, 见 Trap)
##   灰色叉 + "Y MISS" = 判定横向和高度都够得着, 只是地上的范围没碰到它的受击圆(纵深上隔开了);  灰色叉 + "MISS" = 地上碰到了, 但命中率没掷过(回避 / 等级压制)
##   玩家所在房间 / 场地的门洞(城镇里开放的边缘也是一整条带): 绿色 = 开着, 红色 = 上锁; 门洞里的小横线 / 竖线 = 走到这里切换房间
##   城镇里的门: 青色矩形 = 走进来就打开世界地图的触发区, 青色圆点 = 从别处过来时的落点
##   玩家脚边的黄色细框 = 拾取范围(站在框里的地上的物品按 X 捡起来)
##   玩家所在房间里怪物的堆(两个单元以上的房间一个单元一堆): 淡蓝色的框 = 这堆怪出生时站的范围(见 Room._make_packs)
##   玩家所在房间里每扇门内侧的留空: 淡紫色的框 = 不准放障碍的地方, 大房间里按房间的大小放大(见 Room._door_keep_out)
##   镜头的死区(一屏以上的房间里画): 洋红色的虚线框, 以镜头中心为原点的一块——人物的脚底在里面走动时镜头不动(见 Dungeon.dead_zone / CameraRig);
##   框上写着现在推拉的档和倍数(explore x1.2 那种)。洋红色的横线 = 画面最多越过房间上沿的地方(CameraRig.TOP_BLEED, 跳起来镜头往上跟的时候)
##   追着目标的怪占着的偏掉的站位(任务 74): 蓝色的小圆 = 它要去的那一点, 一条蓝色的细线从它的脚底连过去(见 Monster._claim_post / post_marks)

const PLAYER_COLOR := Color(0.3, 0.9, 1.0)
const MONSTER_COLOR := Color(0.75, 1.0, 0.35)
const HITBOX_COLOR := Color(1.0, 0.3, 0.25)
const MISS_COLOR := Color(0.85, 0.85, 0.9)
const OBSTACLE_COLOR := Color(1.0, 0.62, 0.2)
const PORTAL_COLOR := Color(0.3, 0.95, 0.85)
const PACK_COLOR := Color(0.55, 0.8, 1.0)
const KEEP_OUT_COLOR := Color(0.9, 0.6, 0.95)
const BREAK_COLOR := Color(1.0, 0.5, 0.78)
const TRAP_COLOR := Color(1.0, 0.36, 0.16)
const DEAD_ZONE_COLOR := Color(1.0, 0.25, 0.85)
## 怪物的站位(任务 74)的圆和线
const POST_COLOR := Color(0.35, 0.6, 1.0)
## 判定在地上的范围(HitArea)的轮廓 / 受击圆的轮廓
const GROUND_COLOR := Color(1.0, 0.52, 0.0)
const HURT_COLOR := Color(1.0, 1.0, 1.0)
const CIRCLE_STEPS := 48

var battle: BattleSpace = null
var game: Game = null
## 上一帧画没画(调试绘制开着): 关掉的那一帧还要再画一次空的, 把上一帧的擦掉
var _was_on := false

func _process(_delta: float) -> void:
	var on := battle != null and battle.debug_draw
	if on or _was_on:
		queue_redraw()
	_was_on = on

## 追着目标的怪占着的偏掉的站位(任务 74): 每一项是 [怪 Monster, 它的站位在地上的那一点 Vector2]。调试绘制画的就是这一份——
## 画哪些不在这里的 _draw 里另算(无头模式跑不到 _draw, 规则要从 _draw 里拿出来, 见 AGENTS.md「已知的坑」)。
## 只列偏掉的站位: 贴着目标那一行的 / 没占的不画(它们没有要去的点; 死了的在 die 里已经把站位让了); 目标已经没了的(释放了)也跳过
func post_marks() -> Array:
	var result: Array = []
	if battle == null:
		return result
	for e in battle.entities:
		var m := e as Monster
		if m == null or m._post <= Monster.ON_ROW or m.arena == null or not is_instance_valid(m._post_foe):
			continue
		result.append([m, m.post_spot(m._post_foe)])
	return result

func _draw() -> void:
	if battle == null or not battle.debug_draw:
		return
	var font := ThemeDB.fallback_font
	# 怪物占着的偏掉的站位(任务 74): 小圆 = 要去的那一点, 细线从怪的脚底连过去
	for mark in post_marks():
		var spot: Vector2 = mark[1]
		draw_line((mark[0] as Node2D).global_position, spot, POST_COLOR, 1.0)
		_ring(spot, 5.0, POST_COLOR)
	# 地形障碍的占地区域
	for obstacle in battle.obstacles:
		var r := obstacle.footprint()
		draw_rect(r, Color(OBSTACLE_COLOR, 0.08), true)
		draw_rect(r, OBSTACLE_COLOR, false, 1.5)
	# 还没碎的可破坏物: 受击框 + 还能挨几下 + 受击圆
	for b in battle.breakables:
		var box := b.hurt_box()
		draw_rect(box, Color(BREAK_COLOR, 0.10), true)
		draw_rect(box, BREAK_COLOR, false, 1.5)
		draw_string(font, box.position + Vector2(3.0, 13.0), "B%d" % b.left, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, BREAK_COLOR)
		_ring(b.foot(), b.circle_radius(), BREAK_COLOR)
	# 陷阱: 伤人的范围 + 名字和状态
	for t in battle.traps:
		if t.def == null:
			continue
		var area := t.area()
		var hot := t.state == Trap.State.FIRE
		draw_rect(area, Color(TRAP_COLOR, 0.22 if hot else 0.08), true)
		draw_rect(area, TRAP_COLOR, false, 2.0 if hot else 1.5)
		draw_string(font, area.position + Vector2(3.0, 13.0), "%s %s" % [I18n.t(t.def.display_name), Trap.STATE_NAMES[t.state]], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TRAP_COLOR)
	for e in battle.entities:
		if e.is_dead():
			continue
		var color := PLAYER_COLOR if e.team == Entity.Team.PLAYER else MONSTER_COLOR
		# 包围盒
		draw_rect(e.bounds, Color(color, 0.10), true)
		draw_rect(e.bounds, color, false, 1.5)
		# 霸体: 包围盒外面再套一圈黄框
		if e.has_super_armor():
			draw_rect(e.bounds.grow(4.0), Entity.ARMOR_COLOR, false, 2.0)
		# 无敌(起身期间): 包围盒外面再套一圈白框
		if e.is_invincible():
			draw_rect(e.bounds.grow(8.0), Color.WHITE, false, 2.0)
		# 脚底占地区域 + 脚底落点 + 受击圆(圆心 = 脚底, 任务 64: 判定在地上的范围碰到它才打得着)
		draw_rect(e.footprint_at(e.global_position), Color(1, 1, 1, 0.85), false, 1.0)
		var foot := e.global_position
		draw_line(foot + Vector2(-5, 0), foot + Vector2(5, 0), Color.WHITE, 1.5)
		draw_line(foot + Vector2(0, -5), foot + Vector2(0, 5), Color.WHITE, 1.5)
		_ring(foot, e.circle_radius(), HURT_COLOR)
		if e.height > 0.5:
			draw_line(foot, foot + Vector2(0, -e.height), Color(color, 0.8), 1.0)
			draw_string(font, foot + Vector2(10, -e.height * 0.5), "h=%d" % roundi(e.height), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)
		# 所在的格(按这个实体所在房间的分格算; 户外场地没有分格)
		if e.arena != null and not e.arena.outdoor:
			var lane: int = e.arena.lane_of(foot.y)
			draw_string(font, foot + Vector2(8, 14), "L%d" % lane, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)
		# 血条
		var bw := maxf(e.bounds.size.x, 30.0)
		var bar := Rect2(e.bounds.get_center().x - bw * 0.5, e.bounds.position.y - 10.0, bw, 4.0)
		draw_rect(bar, Color(0, 0, 0, 0.6))
		draw_rect(Rect2(bar.position, Vector2(bw * clampf(float(e.hp) / e.max_hp, 0.0, 1.0), bar.size.y)), Color(0.3, 0.95, 0.4) if e.team == Entity.Team.PLAYER else Color(1.0, 0.5, 0.3))
	# 攻击判定框(都在放出去的东西身上, 见下面 hazards 那一圈)
	# 技能放出去的东西(近身判定的 Strike / 飞行物 / 持续区域): 红色矩形 = 判定框 box(高度那一段); 橙色的轮廓 = 它在地上的范围(HitArea, 任务 64)——
	# 矩形 / 圆 / 椭圆, 按放它的人当时的朝向镜像, 碰到谁的受击圆谁挨打
	for h in battle.hazards:
		for hb in h.hitboxes:
			var hit_rect := hb.world_rect()
			draw_rect(hit_rect, Color(HITBOX_COLOR, 0.28), true)
			draw_rect(hit_rect, HITBOX_COLOR, false, 2.0)
			var pts := hb.ground.outline(hb.carrier.global_position, hb.carrier.facing)
			draw_colored_polygon(pts, Color(GROUND_COLOR, 0.10))
			pts.append(pts[0])
			draw_polyline(pts, GROUND_COLOR, 2.0, true)
	# 玩家所在房间的门洞
	var player: Node2D = get_tree().get_first_node_in_group("player")
	if player != null and is_instance_valid(player):
		var p := player as Player
		var reach := Rect2(p.global_position - Player.PICKUP_RANGE, Player.PICKUP_RANGE * 2.0)
		draw_rect(reach, Color(1.0, 0.9, 0.4, 0.08), true)
		draw_rect(reach, Color(1.0, 0.9, 0.4, 0.7), false, 1.0)
		# 所在地牢的这个房间里怪物的堆
		var dungeon := game.place as Dungeon if game != null else null
		if dungeon != null and dungeon.room != null:
			var origin: Vector2 = dungeon.room.global_position   # 堆的范围是房间内坐标
			for area in dungeon.room.packs:
				draw_rect(Rect2(origin + area.position, area.size), Color(PACK_COLOR, 0.06), true)
				draw_rect(Rect2(origin + area.position, area.size), PACK_COLOR, false, 1.0)
			# 这个房间里每扇门内侧的留空(不准放障碍的地方)
			for area in dungeon.room.door_keep_outs():
				draw_rect(Rect2(origin + area.position, area.size), Color(KEEP_OUT_COLOR, 0.08), true)
				draw_rect(Rect2(origin + area.position, area.size), KEEP_OUT_COLOR, false, 1.0)
			# 镜头的死区(只在一屏以上的房间里镜头才跟着人走): 以镜头中心为原点的一块, 人物的脚底在里面走动时镜头不动(见 Dungeon.dead_zone / follow_target)
			if dungeon.room.frame().size != Dungeon.ROOM_SIZE:
				# 四条边画成虚线(实线的细框是门内侧的留空那些, 颜色也挨得近); 框按镜头现在的倍数缩过(CameraRig.zone_at)
				var rig := dungeon.camera
				var dead: Rect2 = rig.zone_at(dungeon.dead_zone)
				var f: Rect2 = dungeon.room.frame()
				draw_rect(dead, Color(DEAD_ZONE_COLOR, 0.05), true)
				draw_dashed_line(dead.position, dead.position + Vector2(dead.size.x, 0.0), DEAD_ZONE_COLOR, 2.0, 10.0)
				draw_dashed_line(dead.position + Vector2(0.0, dead.size.y), dead.end, DEAD_ZONE_COLOR, 2.0, 10.0)
				draw_dashed_line(dead.position, dead.position + Vector2(0.0, dead.size.y), DEAD_ZONE_COLOR, 2.0, 10.0)
				draw_dashed_line(dead.position + Vector2(dead.size.x, 0.0), dead.end, DEAD_ZONE_COLOR, 2.0, 10.0)
				var label := "%s x%.2f" % [CameraRig.MODE_NAMES[rig.mode], rig.zoom.x]
				draw_string(font, dead.position + Vector2(6.0, 16.0), "DEAD ZONE  " + label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DEAD_ZONE_COLOR)
				# 画面最多越过房间上沿的地方
				var bleed_y := f.position.y + CameraRig.UNIT.y * 0.5 / rig.zoom.y - CameraRig.TOP_BLEED
				draw_dashed_line(Vector2(f.position.x, bleed_y), Vector2(f.end.x, bleed_y), DEAD_ZONE_COLOR, 1.0, 6.0)
				draw_string(font, Vector2(f.position.x + 6.0, bleed_y - 4.0), "TOP BLEED", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DEAD_ZONE_COLOR)
		var arena: Arena = p.arena
		if arena != null:
			for dir: int in DungeonLayout.DIRS:
				if not arena.has_door(dir):
					continue
				var c := Color(0.4, 1.0, 0.5, 0.9) if arena.door_open(dir) else Color(1.0, 0.3, 0.25, 0.9)
				# 一条边上可能有好几扇门, 每扇各画自己的门洞
				for i in arena.door_count(dir):
					var zone := arena.door_zone(dir, i)
					draw_rect(zone, Color(c, 0.12), true)
					draw_rect(zone, c, false, 1.5)
					# 触发线: 脚底越过它就切换房间
					var trigger := zone.grow(-arena.door_trigger)
					draw_rect(trigger, c, false, 1.0)
	# 城镇里当前这块场地上的门
	if game != null and game.place is PlaceMap:
		for portal in (game.place as PlaceMap).current.portals:
			var zone := portal.trigger_rect()
			draw_rect(zone, Color(PORTAL_COLOR, 0.18), true)
			draw_rect(zone, PORTAL_COLOR, false, 1.5)
			draw_circle(portal.arrival(), 4.0, PORTAL_COLOR)
	# 纵深上没碰到 / 没打中(MISS)的标记
	for m in battle.depth_misses:
		var k: float = clampf(m["ttl"] / 0.7, 0.0, 1.0)
		var pos: Vector2 = m["pos"] + Vector2(0, -(1.0 - k) * 24.0)
		var c := Color(MISS_COLOR, k)
		draw_line(pos + Vector2(-8, -8), pos + Vector2(8, 8), c, 3.0)
		draw_line(pos + Vector2(-8, 8), pos + Vector2(8, -8), c, 3.0)
		draw_string_outline(font, pos + Vector2(-60, 30), m["text"], HORIZONTAL_ALIGNMENT_CENTER, 120, 17, 5, Color(0, 0, 0, k))
		draw_string(font, pos + Vector2(-60, 30), m["text"], HORIZONTAL_ALIGNMENT_CENTER, 120, 17, c)

## 一个圆: 铺一层淡的 + 描一圈边(受击圆)
func _ring(centre: Vector2, radius: float, color: Color) -> void:
	draw_circle(centre, radius, Color(color, 0.07))
	draw_arc(centre, radius, 0.0, TAU, CIRCLE_STEPS, Color(color, 0.95), 1.5)
