class_name Breakable
extends Obstacle
## 地牢房间里的可破坏物(和 DNF 的木桶 / 罐子一样): 人物这一边的攻击打中会碎, 碎了可能掉东西。
## 同时是一块地形(继承 Obstacle): 没碎的时候挡路, 登记方式和 Obstacle 一样(BattleSpace.obstacles);
## 另外登记在 BattleSpace.breakables 里, 判定框按它结算(见 BattleSpace._resolve_breakable)。
##
##   - 节点原点 = 占地区域的左上角(和 Obstacle 一样)
##   - 受击圆(任务 64): 圆心 = 占地区域的中心(foot)、半径 hurt_radius 的一个圆; 身体的高度 = 占地区域往上长 def.height 那么高(body_band)。
##     人物这一边的判定框在地上的范围碰到圆、高度够得着, 才算打中(见 Hitbox.reaches / BattleSpace._resolve_breakable)
##   - 打几下碎(def.hits): 常规命中 left 减 1、闪一下白, 没碎的身上留一道裂纹;
##     碎了当场不挡路、掷掉落、发信号(界面放碎片, 排在最后)、到帧末释放(见 _break)
##   - spill 容器碎时在脚下洒一滩环境机关。爆炸还能引燃范围内的油桶及相邻的一只爆炸桶。
##   - 裂墙、冰柱吃破韧值和横向击退碰撞，火能击碎冰柱。悬钟断链后有独立的落点预警。
##   - 重型怪的冲撞、射手和火系怪的定点射击也能引发机关。守钟者的第一锤砸碎箱桶、震落悬钟，普通怪物招式穿过容器。
##     不掷命中、不算"打中"(规则在 BattleSpace)
## 一种可破坏物是什么样在表里(data/breakables.json, 见 BreakableDB): 生成用 BreakableDB.spawn(id)。
## 哪个地牢摆哪些在 world.json(见 WorldDB), 摆在房间的哪儿由 Room 决定。
## 画面: 表里配了 visual(def.visual, 任务 44)的就是它——待机 / 挨过打两个状态(ArtNode 换), 碎的时候的特效由界面放(main.gd);
## 没配 = 程序画的影子 + 几种形状(shape)。规则不依赖画面

## 占位的形状(配置里的 shape 可以填的值, 见 _draw)。宝箱(chest)是奇遇房里的事件用的(见 EventDB), 别的房间里也能配
const SHAPES := ["barrel", "pot", "crate", "rock", "chest", "bell", "spire", "wall"]
## 挨了一下闪多久的白(秒)
const FLASH_TIME := 0.08
## 挨打的那一下画面提亮几倍(往白里提)
const FLASH_BRIGHTNESS := 3.0
## 裂纹的颜色
const CRACK_COLOR := Color(0.1, 0.08, 0.06, 0.85)

## 表里的那一种(spawn 的时候套上来)
var def: BreakableDef = null
## 还能挨几下; 到 0 就碎了
var left := 1
## 房间的等级 / 所在地牢的难度: 碎了掉的东西按它算(和怪物一样, 由 Room 在 add_child 之前设置)
var level := 1
var difficulty: GameData.DifficultyDef = null
## 所在房间的场地: 判定框只在同一块场地上结算(由 Room 设置)
var arena: Arena = null

var _flash := 0.0
var disarmed := false   ## 已清场的桶打碎也不再洒出危险物
var secondary := false   ## 被冲击波带动的机关，不能再引出第三次重击
## 画面节点(待机 / 挨过打两个状态); 没配画面 / 没进场景树时是 null
var _art: ArtNode = null

## 套上表里的一种(spawn 用): 占地、打几下碎。要在进场景树之前调用
func apply_def(p_def: BreakableDef) -> void:
	def = p_def
	size = p_def.size
	left = p_def.hits
	visual = p_def.visual_state(false)   # Obstacle 靠它知道有没有画面(空 = 程序画)

# ---------------------------------------------------------------- 登记为地形 / 可破坏物
## 进了场景树就登记(离开时注销, 登记表里不留已经释放的节点, 见 BattleSpace)。
## 所有的都登记进可破坏物的登记表; 挡路的(def.blocking)再登记成地形, 和 Obstacle 一样
func _enter_tree() -> void:
	# 运行时生成的: 这时 BattleSpace 已经在场景树里
	_battle = get_tree().get_first_node_in_group("battle_space") as BattleSpace
	_register()

## 场景文件里排在 BattleSpace 前面的: 进场景树时还找不到它, 整棵树就绪后再找一次
func _ready() -> void:
	if _battle == null:
		_battle = get_tree().get_first_node_in_group("battle_space") as BattleSpace
	_register()
	_add_visual()

## 可破坏物的画面挂在占地区域的中心上(程序画的身体就立在那儿); Obstacle 的是占地区域底边的中点
func _visual_anchor() -> Vector2:
	return size * 0.5

## 画面节点: 待机 / 挨过打两个状态(表里写了 hit 才有第二个)
func _make_art() -> ArtNode:
	if def == null:
		return null
	var states: Dictionary = {}
	for s in ["idle", "hit"]:
		if def.visual.has(s):
			states[s] = def.visual[s]
	_art = ArtNode.new()
	_art.setup(states)
	return _art

func _register() -> void:
	if _battle == null:
		return
	_battle.register_breakable(self)
	if def.blocking:
		_battle.register_obstacle(self)

func _exit_tree() -> void:
	if _battle != null and is_instance_valid(_battle):
		_battle.unregister_breakable(self)
	super()

# ---------------------------------------------------------------- 受击
## 落脚点(占地区域的中心, 世界坐标): 受击圆的圆心在这里(见 circle_radius)
func foot() -> Vector2:
	return footprint().get_center()

## 受击框(世界坐标): 占地区域往上长 def.height 那么高。只给调试绘制用; 命不命中看下面的受击圆和身体的高度(Hitbox.reaches)
func hurt_box() -> Rect2:
	var fp := footprint()
	return Rect2(fp.position.x, fp.position.y - def.height, fp.size.x, fp.size.y + def.height)

## 受击圆的半径(像素, 任务 64): 圆心 = 落脚点。表里写了 hurt_radius 用它, 没写是占地宽度的一半(它站在哪儿, 哪儿就是它的身子)
func circle_radius() -> float:
	if def != null and def.hurt_radius > 0.0:
		return def.hurt_radius
	return size.x * 0.5

## 身体的高度范围(相对落脚点, 向上为正): 占地区域的下沿 ~ 占地区域往上长 def.height(和受击框是同一块)。
## 判定的高度范围(Hitbox.height_band)和它重合才打得碎
func body_band() -> Vector2:
	var fp := footprint()
	return Vector2(foot().y - fp.end.y, foot().y - fp.position.y + (def.height if def != null else 0.0))

## 碎了没有
func is_broken() -> bool:
	return left <= 0

## 只有实体障碍能被击退的敌人撞穿。破韧招式按段削耐久，普通箱罐仍按次数算。
func brittle() -> bool:
	return def.blocking and def.spill != null and def.spill.environment in ["rubble", "shards"]

func strike(h: Hitbox) -> void:
	var strength := 1
	if brittle():
		strength = maxi(1, h.def.poise)
		if def.spill.environment == "shards" and AttackDef.Element.FIRE in h.elements():
			strength = left
	take_hit(h.attacker, strength, h.action)

## 挨了一下(attacker = 打它的人这一边的实体; 谁打得动它在 BattleSpace._resolve_breakable)。
## 还能挨: 闪一下白, 身上留一道裂纹; 挨够了: 碎(见 _break)
func take_hit(attacker: Entity, strength := 1, cause: Dictionary = {}) -> void:
	if is_broken():
		return
	left = maxi(0, left - strength)
	_flash = FLASH_TIME
	queue_redraw()
	# 挨过打还没碎: 配了"挨过打"的画面的换成它(裂纹只画在程序画的上)
	if _art != null and not is_broken() and _art.has_state("hit"):
		_art.show_state("hit")
	if is_broken():
		_break(attacker,cause)

## 碎了: 先从两份登记表里注销(它立刻不挡路了, 掉下来的东西挑落点时也不用绕开它)→ 掉东西 → 到帧末释放 → 最后发信号。
## 信号放在最后: 听到的人(界面放碎片)看到的是收拾完的样子。节点到帧末才真的释放, 那之前还能读它的位置和种类
func _break(attacker: Entity, cause: Dictionary) -> void:
	if _battle != null and is_instance_valid(_battle):
		_battle.unregister_obstacle(self)
		_battle.unregister_breakable(self)
	if def.spill != null and not disarmed and arena != null:
		EnvironmentTrap.spill(self,cause)
	_drop_rewards()
	queue_free()
	if _battle != null and is_instance_valid(_battle):
		_battle.breakable_broken.emit(self, attacker)

## 碎了留下什么: 按自己的掉落表掷(DropDB.roll / roll_gold), 掉落率和金币吃地牢难度的倍率(见 GameData.DifficultyDef;
## 它不是精英 / Boss, 没有身份的倍率)。没有掉落表 / 什么都不掉就什么都不出。
## 撒出来的东西算怪物掉的(GroundItem.dropped): 捡起来记进这一趟的战利品(见 Player.loot_picked)
func _drop_rewards() -> void:
	if def.drop_table == "" or not is_inside_tree():
		return
	var bonus := 1.0 if difficulty == null else difficulty.drops
	var gold_scale := 1.0 if difficulty == null else difficulty.gold
	var loot := DropDB.roll(def.drop_table, level, null, bonus)
	var gold := DropDB.roll_gold(def.drop_table, level, gold_scale, null, bonus)
	var world := get_parent()
	var at := foot()
	if not loot.is_empty():
		GroundItem.scatter(world, arena, at, loot)
	if gold > 0:
		GroundGold.scatter(world, arena, at, gold)

func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash -= delta
		modulate = Color(FLASH_BRIGHTNESS, FLASH_BRIGHTNESS, FLASH_BRIGHTNESS) if _flash > 0.0 else Color.WHITE

# ---------------------------------------------------------------- 绘制(占位)
## 影子 + 一种形状; 挨过打、还没碎的身上有一道裂纹。身体立在占地区域的中心线上, 往上长 def.height。
## 配了画面的什么都不画(ArtNode 画的)
func _draw() -> void:
	if def == null or not visual.is_empty():
		return
	if def.shape in ["wall", "spire", "bell"]:
		CollapseArt.intact(self)
		return
	# 程序画的占位画面是按人物 105 高的时候写的: 整体放大(GameData.PLACEHOLDER_SCALE), 占地和高度先换回那一套坐标
	var k := GameData.PLACEHOLDER_SCALE
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	var w := size.x / k
	var h := def.height / k
	var base := size.y / k * 0.5
	_ellipse(Vector2(w * 0.5, base), Vector2(w * 0.6, maxf(base * 0.43, 2.0)), Color(0, 0, 0, 0.25))
	var skins: Dictionary = arena.painting.get("breakables", {}) if arena != null else {}
	var still := RealmArt.crop(RealmArt.find("props", skins.get(def.shape, def.shape)))
	if def.spill != null:
		_draw_container(w, base, h, still)
		return
	if still != null:
		# 房间专属物件保持原画比例，底沿落在判定圆中心，受击高度仍由 def 控制。
		var body_h := minf(h, w * still.get_height() / still.get_width()) if skins.has(def.shape) else h
		draw_texture_rect(still, Rect2(0, base - body_h, w, body_h), false)
		if left < def.hits:
			_draw_crack(w, base, body_h)
		return
	match def.shape:
		"barrel":
			_draw_barrel(w, base, h)
		"pot":
			_draw_pot(w, base, h)
		"crate":
			_draw_crate(w, base, h)
		"chest":
			_draw_chest(w, base, h)
		_:
			_draw_rock(w, base, h)
	if left < def.hits:
		_draw_crack(w, base, h)

## 木桶: 桶身 + 两道箍 + 顶面
func _draw_barrel(w: float, base: float, h: float) -> void:
	draw_rect(Rect2(0.0, base - h, w, h), def.body)
	for k: float in [0.22, 0.78]:
		draw_line(Vector2(0.0, base - h * k), Vector2(w, base - h * k), def.accent, 3.0)
	_ellipse(Vector2(w * 0.5, base - h), Vector2(w * 0.5, w * 0.2), def.body.lightened(0.25))
	draw_rect(Rect2(0.0, base - h, w, h), def.accent, false, 1.5)

## 罐子: 鼓起来的肚子 + 颈 + 罐口
func _draw_pot(w: float, base: float, h: float) -> void:
	var r := w * 0.5
	draw_rect(Rect2(r * 0.55, base - h, r * 0.9, h - r * 0.6), def.body)
	draw_circle(Vector2(r, base - r), r, def.body)
	draw_circle(Vector2(r, base - r), r, def.accent, false, 1.5)
	_ellipse(Vector2(r, base - h), Vector2(r * 0.55, r * 0.22), def.accent)

## 木箱: 方块 + 边框 + 交叉的两条板
func _draw_crate(w: float, base: float, h: float) -> void:
	draw_rect(Rect2(0.0, base - h, w, h), def.body)
	draw_rect(Rect2(0.0, base - h, w, h), def.accent, false, 2.0)
	draw_line(Vector2(0.0, base - h), Vector2(w, base), def.accent, 2.0)
	draw_line(Vector2(w, base - h), Vector2(0.0, base), def.accent, 2.0)

## 石头: 一块多边形 + 亮一点的顶面
func _draw_rock(w: float, base: float, h: float) -> void:
	draw_polygon(PackedVector2Array([
		Vector2(0.0, base), Vector2(w * 0.08, base - h * 0.6), Vector2(w * 0.35, base - h), Vector2(w * 0.75, base - h * 0.9),
		Vector2(w, base - h * 0.35), Vector2(w * 0.92, base),
	]), PackedColorArray([def.body]))
	draw_polygon(PackedVector2Array([
		Vector2(w * 0.08, base - h * 0.6), Vector2(w * 0.35, base - h), Vector2(w * 0.75, base - h * 0.9), Vector2(w * 0.5, base - h * 0.6),
	]), PackedColorArray([def.body.lightened(0.18)]))

## 宝箱: 箱身 + 一条宽一点的盖子 + 正面一把锁
func _draw_chest(w: float, base: float, h: float) -> void:
	draw_rect(Rect2(0.0, base - h * 0.62, w, h * 0.62), def.body)
	draw_rect(Rect2(0.0, base - h * 0.62, w, h * 0.62), def.accent, false, 1.5)
	draw_rect(Rect2(-2.0, base - h, w + 4.0, h * 0.38), def.body.lightened(0.22))
	draw_rect(Rect2(-2.0, base - h, w + 4.0, h * 0.38), def.accent, false, 1.5)
	draw_rect(Rect2(w * 0.5 - 4.0, base - h * 0.7, 8.0, 10.0), def.accent)

## 裂纹(挨过打、还没碎): 从顶上往下的一道折线
func _draw_crack(w: float, base: float, h: float) -> void:
	draw_polyline(PackedVector2Array([
		Vector2(w * 0.45, base - h * 0.95), Vector2(w * 0.6, base - h * 0.6), Vector2(w * 0.4, base - h * 0.4), Vector2(w * 0.55, base - h * 0.08),
	]), CRACK_COLOR, 1.5, true)

func _ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * float(i) / 16.0
		pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	draw_colored_polygon(pts, color)

## 沿用当前场景的罐/桶，下沿标出两道铜箍。菌泡、油滴和引信各有轮廓，颜色以配置为准。
func _draw_container(w: float, bottom: float, h: float, still: Texture2D) -> void:
	var x := w * 0.5
	var y := bottom - h * 0.49
	var ink := Color("331920")
	var accent := def.accent
	if still != null:
		draw_texture_rect(still, Rect2(0, bottom - h, w, h), false, def.body.lightened(0.33))
	elif def.shape == "pot":
		_draw_pot(w, bottom, h)
	else:
		_draw_barrel(w, bottom, h)
	for offset: float in [-0.21, 0.22]:
		var span := w * (0.35 if def.shape == "pot" else 0.47)
		var line := PackedVector2Array([Vector2(x - span, y + offset*h), Vector2(x, y + offset*h + 2), Vector2(x + span, y + offset*h)])
		draw_polyline(line, ink, 3.1, true)
		draw_polyline(line, accent.darkened(0.22), 1.8, true)
	draw_circle(Vector2(x, y), 10.0, ink)
	draw_circle(Vector2(x, y), 9.1, accent, false, 1.0, true)
	match def.spill.environment:
		"blast":
			draw_circle(Vector2(x, y + 1.4), 4.7, accent)
			draw_line(Vector2(x + 2, y), Vector2(x + 5, y - 5), accent, 1.7)
			draw_circle(Vector2(x + 5, y - 5), 1.4, Color.WHITE)
			draw_polyline(PackedVector2Array([Vector2(x, bottom - h), Vector2(x + 4, bottom - h - 6), Vector2(x + 9, bottom - h - 5)]), ink, 2.0)
			draw_circle(Vector2(x + 9, bottom - h - 5), 3.0, def.body)
			draw_circle(Vector2(x + 9, bottom - h - 5), 1.8, accent)
		"oil":
			draw_colored_polygon(PackedVector2Array([Vector2(x, y - 7), Vector2(x - 4.5, y + 1), Vector2(x + 4.5, y + 1)]), accent)
			draw_circle(Vector2(x, y + 1.6), 4.5, accent)
			draw_circle(Vector2(x + 1.7, y + 2), 1.1, ink)
		_:
			for offset: Vector2 in [Vector2(-4, 1), Vector2(1, -4), Vector2(3, 3)]:
				draw_circle(Vector2(x, y) + offset, 2.8, accent)
				draw_circle(Vector2(x, y) + offset - Vector2.ONE, 1.0, Color.WHITE)
