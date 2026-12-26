class_name Trap
extends Node2D
## 地牢房间里的陷阱(和 DNF 的地刺一样, 任务 44): 到了时候(periodic)/ 被人物踩上去(pressure)弹出来, 伤了站在它范围里的人物这一边的实体。
## 表在 data/traps.json(TrapDB / TrapDef), 哪个地牢摆哪些在地牢的配置里(WorldDB), 摆在哪儿由 Room 决定。生成走 TrapDB.spawn(id)。
##
##   - 节点原点 = 伤人范围的后沿中点: 范围是地面上的一块宽 x 纵深(def.size), 从原点往纵深变大的方向铺开(area)。
##     原点放在后沿上是为了按纵深排序: 平铺在地上的一块铁板画在站在它上面的东西后面(要让尖刺画在人物前面, 给画面写 z)
##   - 计时由 BattleSpace 驱动(tick, 排在实体走完自己那一帧之后, 和别的命中结算同一个时候); 房间每次进来都是重建的, 从头计时
##     (Room 给每个陷阱一个随机的起始相位 phase, 同一个房间里的不会一起弹)
##   - 状态: ARMED 待机 -> WARN 要弹了(先亮 def.warn 秒, 给人物一个信号)-> FIRE 弹着(def.active 秒, 伤人)-> 待机。
##     periodic 的一个周期是 def.interval 秒(待机 = interval - warn - active); pressure 的待机到有人踩上来为止, 弹完之后隔 interval 秒才重新待机
##   - 写有 environment 的由 EnvironmentTrap 处理，伤害双方。其余只伤人物这一边的实体(人物 / 召唤物), 脚底的受击圆碰到范围里就算(任务 75: 圆心 = 脚底、半径 Entity.circle_radius, 踩到一点点边也算;
##     规则和攻击的判定是同一处——范围拼成一块 HitArea, 见 ground / _touches)、不看格、不看高度(陷阱是地上的东西); 怪不踩陷阱(和 DNF 一样)。
##     伤人的那一下是 Entity.take_trap_hit: 不掷命中、不暴击, 伤害按地牢的等级 / 难度算、按目标的物理防御减免, 物理护盾先从盾值里吸收(任务 54);
##     死了 / 起身无敌的不算, 霸体的只掉血。一次弹出里每个目标只伤一下
##   - 不算"打中": 不发 hit_taken / hit_landed、不进命中统计、特殊能力条不涨; 发 BattleSpace.trap_triggered / trap_hit
##   - 画面: 配了 visual 的按状态换(待机 / 要弹了 / 弹着, 见 TrapDef); 没配 = 程序画的一块铁板, 弹着的时候从里面伸出尖刺

enum State { ARMED, WARN, FIRE, COOLDOWN }
## 状态的名字(调试绘制写着它)
const STATE_NAMES := ["armed", "warn", "fire", "cooldown"]
## 程序画的铁板: 板面 / 板边 / 尖刺 / 尖刺的口
const PLATE := Color("2b2f3b")
const EDGE := Color("596073")
const SPIKE := Color(0.8, 0.82, 0.88)
const SLOT := Color("14161d")
## 要弹了的时候一闪一闪的框
const WARN_COLOR := Color(1.0, 0.62, 0.2)

var def: TrapDef = null
## 地牢的等级(推荐等级 + 难度加的几级; 伤害按它涨)
var level := 1
## 这一档难度(伤害的倍率); null = 不乘
var difficulty: GameData.DifficultyDef = null
var arena: Arena = null
var state: State = State.ARMED
## 起始相位(秒): periodic 的陷阱一建出来就当已经待了这么久; Room 摆的时候给的
var phase := 0.0

## 进到现在这个状态多久了(秒)
var _t := 0.0
var _art: ArtNode = null
## 这一次弹出里已经伤过的实体(Entity -> true)
var _struck: Dictionary = {}
var _battle: BattleSpace = null

func _enter_tree() -> void:
	_battle = get_tree().get_first_node_in_group("battle_space") as BattleSpace
	if _battle != null:
		_battle.register_trap(self)

## 场景文件里排在 BattleSpace 前面的(测试手摆的): 进场景树时还找不到它, 整棵树就绪后再找一次
func _ready() -> void:
	if _battle == null:
		_battle = get_tree().get_first_node_in_group("battle_space") as BattleSpace
		if _battle != null:
			_battle.register_trap(self)
	_t = clampf(phase, 0.0, maxf(def.interval - 0.01, 0.0)) if def != null else 0.0
	if def != null and not def.visual.is_empty():
		var states: Dictionary = {}
		for s in TrapDef.STATES:
			if def.visual.has(s):
				states[s] = def.visual[s]
		_art = ArtNode.new()
		_art.position = Vector2(0.0, def.size.y)   # 画面的底边中点对在范围的前沿中点上
		add_child(_art)
		_art.setup(states)
		_show()

func _exit_tree() -> void:
	if _battle != null and is_instance_valid(_battle):
		_battle.unregister_trap(self)

## 伤人的范围(世界坐标): 宽 x 纵深的一块地面, 从原点往前铺开
func area() -> Rect2:
	if def == null:
		return Rect2()
	return Rect2(global_position + Vector2(-def.size.x * 0.5, 0.0), def.size)

## 伤人的范围当成地上的范围(HitArea, 任务 75; 和攻击 / 技能在地上的范围是同一种东西): 以原点(范围的后沿中点)为脚底、朝右摆的一块矩形。
## 碰不碰到谁的受击圆用 HitArea.meets_circle 判(见 _touches)——"地上的范围碰到受击圆才算"这条规矩和攻击的判定共用一处(Hitbox.reaches 也走它)
func ground() -> HitArea:
	return HitArea.rect(-def.size.x * 0.5, 0.0, def.size.x, def.size.y)

## 实体 e 站在陷阱上没: 不看脚底那一点在不在范围里, 看它脚底的受击圆(圆心 = 脚底, 半径 Entity.circle_radius)碰没碰到这一块地——
## 脚底落在范围外、圆还压着范围的边也算踩上了(任务 75; 以前要脚底那一点落在范围里)。人物这一边的实体各有各的圆: 人物是职业表的, 召唤物是自己怪物表那一行的
func _touches(e: Entity) -> bool:
	return def != null and ground().meets_circle(global_position, 1, e.global_position, e.circle_radius())

## 伤了 target 这一下它该掉多少血(护盾之前的): 减免之前按地牢的等级 / 难度算(TrapDef.base_damage), 再按它的物理防御(破甲减过, 任务 83)走 200 / (200 + 防御)
## (同怪打人, 见 Entity.damage_taken), 再按它的伤害减免乘 (1 - 减免 / 100)(任务 79, 见 Entity.reduce_damage); 各自四舍五入、至少 1。
## damage 配成 0 的是 0(不伤人)。物理护盾的吸收不在这里算, 扣 HP 之前先从盾值里扣(Entity.take_trap_hit)
func damage_on(target: Entity) -> int:
	if def == null:
		return 0
	var raw := def.base_damage(level, difficulty.damage if difficulty != null else 1.0)
	if raw <= 0.0:
		return 0
	return target.reduce_damage(maxi(1, roundi(raw * 200.0 / (200.0 + maxf(target.guard_against(false), 0.0)))))

## 走一步(秒)。BattleSpace 每个物理帧调一次, 排在实体自己走完之后
func tick(delta: float) -> void:
	if def == null:
		return
	_t += delta
	match state:
		State.ARMED:
			if def.trigger == TrapDef.Trigger.PERIODIC:
				if _t >= def.interval - def.warn - def.active:
					_enter(State.WARN)
			elif _pressed():
				_enter(State.WARN)
		State.WARN:
			if _t >= def.warn:
				_enter(State.FIRE)
		State.FIRE:
			_strike()
			if _t >= def.active:
				_enter(State.COOLDOWN if def.trigger == TrapDef.Trigger.PRESSURE else State.ARMED)
		State.COOLDOWN:
			if _t >= def.interval:
				_enter(State.ARMED)
	# 程序画的"要弹了"一闪一闪, 得重画; 有画面的 ArtNode 自己换状态
	if state == State.WARN and _art == null:
		queue_redraw()

func _enter(next: State) -> void:
	state = next
	_t = 0.0
	_struck.clear()
	if next == State.FIRE and _battle != null:
		_battle.trap_triggered.emit(self)
	_show()
	queue_redraw()

## 有没有人物这一边的实体踩在范围上(pressure 的触发): 受击圆碰到范围的就算(见 _touches)
func _pressed() -> bool:
	if _battle == null:
		return false
	for e in _battle.entities:
		if e.team == Entity.Team.PLAYER and not e.is_dead() and e.arena == arena and _touches(e):
			return true
	return false

## 弹着的时候伤人: 同一块场地上、受击圆碰到范围的人物这一边的实体, 一次弹出里每个只伤一下(死了 / 起身无敌的伤不到, 见 Entity.take_trap_hit)
func _strike() -> void:
	if _battle == null:
		return
	for e in _battle.entities:
		if _struck.has(e) or e.team != Entity.Team.PLAYER or e.is_dead() or e.arena != arena:
			continue
		if not _touches(e):
			continue
		_struck[e] = true
		var damage := e.take_trap_hit(self)
		if damage > 0:
			_battle.trap_hit.emit(e, self, damage)

## 有画面的时候换成现在这个状态的(没写这个状态的用待机那个)
func _show() -> void:
	if _art == null:
		return
	var name: String = STATE_NAMES[state]
	if name == "cooldown":
		name = "armed"
	if not _art.show_state(name):
		_art.show_state("armed")

func _draw() -> void:
	if def == null or _art != null:
		return   # 没有定义(不该出现)或者有画面: ArtNode 画的, 铁板不画了
	# 程序画的占位画面是按人物 105 高的时候写的: 整体放大(GameData.PLACEHOLDER_SCALE), 范围先换回那一套坐标
	var k := GameData.PLACEHOLDER_SCALE
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	var plate := Rect2(Vector2(-def.size.x / k * 0.5, 0.0), def.size / k)
	draw_rect(plate, PLATE)
	draw_rect(plate, EDGE, false, 2.0)
	# 尖刺的口: 板子中间一排细缝
	var slots := maxi(2, int(plate.size.x / 18.0))
	var mid := plate.size.y * 0.5
	for i in slots:
		var x := plate.position.x + plate.size.x * (i + 0.5) / slots
		draw_rect(Rect2(x - 3.0, mid - 2.0, 6.0, 4.0), SLOT)
	match state:
		State.WARN:
			if fmod(_t, 0.2) < 0.1:
				draw_rect(plate.grow(3.0), WARN_COLOR, false, 2.0)
		State.FIRE:
			# 尖刺从缝里伸出来
			var rise := minf(30.0, plate.size.y + 18.0)
			for i in slots:
				var x := plate.position.x + plate.size.x * (i + 0.5) / slots
				draw_polygon(PackedVector2Array([Vector2(x - 5.0, mid + 1.0), Vector2(x + 5.0, mid + 1.0), Vector2(x, mid - rise)]), PackedColorArray([SPIKE]))
