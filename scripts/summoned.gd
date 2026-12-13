class_name Summoned
extends Monster
## 召出来的怪: 召唤物 Summon(人物这边, 技能的 summon 段召的)和小弟 Underling(怪物这边, 怪物的招的 summon 段召的, 任务 72)的基类。
## 两种共用的都在这里, 不一样的那几处由子类覆写:
##   - 记着是谁召的(master)、还能存在多久(life): 到时间了、主人没了, 就淡出消失(expire: 不算死——不发 died、什么都不留, 这以后也不再动手)
##   - 追的是同一个场地里离自己最近的敌人(_foe: 队伍和自己不一样的活着的实体), 没有要打的就跟着主人走(_idle_about)
##   - 人物换了房间 / 街区(被挪进了别的 World): 人物的召唤物跟过去, 站到它身后(_follow_master; 人物那一边在换房间的那一帧末尾由 Player._gather_summons 调——
##     等召唤物自己的下一帧, 旧房间已经没了; 怪不换房间, 小弟用不上)
##   - 主人死了走不走由子类说(_leaves_with_master): 召唤物跟着人物一起没, 小弟看招里写没写 stay
## 刷出来的怪(Monster)没有这些: 没有主人、没有期限、追的是人物

## 没有要打的目标时, 离主人这么近就站着不动, 再远了跟上去
const FOLLOW_GAP := 247.0
## 召出来 / 跟着换房间的时候站在主人身后多远(向后多少像素, 向前多少纵深)
const STAND_BACK := Vector2(132.0, 33.0)
## 到时间之后淡出这么久
const FADE := 0.3

## 召它出来的那一个(人物的召唤物是人物 Player, 小弟是怪 Monster)
var master: Entity = null
## 还能存在几秒; INF = 没有期限(小弟的招里没写 time)
var life := INF
## 已经在消失了(到时间 / 主人没了)
var _gone := false

## 它追的是离自己最近的敌人: 同一个场地里、活着的、不是自己这边的; 没有返回 null
func _foe() -> Entity:
	if battle == null:
		return null
	var best: Entity = null
	var best_d := INF
	for e in battle.entities:
		if e.team == team or e.is_dead() or e.arena != arena:
			continue
		var d := absf(e.global_position.x - global_position.x)
		if d < best_d:
			best_d = d
			best = e
	return best

## 没有要打的(或者离得太远): 跟着主人, 离得近就站着。主人已经没了的站住不动(留下来的小弟换成游走, 见 Underling)
func _idle_about(_delta: float) -> void:
	if not is_instance_valid(master):
		velocity = Vector2.ZERO
		return
	var to_master := master.global_position - global_position
	velocity = to_master.normalized() * move_speed if to_master.length() > FOLLOW_GAP else Vector2.ZERO

## 主人已经没了(死了 / 释放了)
func _lost_master() -> bool:
	return not is_instance_valid(master) or master.is_dead()

## 主人死了它走不走: 基类是走。小弟的招里写了 stay 的留下来(Underling 覆写)
func _leaves_with_master() -> bool:
	return true

## 主人换了房间 / 街区(被挪进了别的 World): 跟过去, 站到它身后(和 DNF 的召唤兽一样跟着主人换房间)。由主人那一方在那一帧里调
## (Player._gather_summons): 这里自己不在物理帧里追——旧房间一到帧末就没了, 等到下一帧来不及
func _follow_master() -> void:
	reparent(master.get_parent())
	global_position = master.global_position + Vector2(-float(master.facing) * STAND_BACK.x, STAND_BACK.y)
	arena = master.arena
	velocity = Vector2.ZERO
	knockback = Vector2.ZERO

## 到时间了 / 主人没了: 淡出之后消失(FADE 秒, 按物理帧走, 见 _physics_process)。不算死(不发 died、什么都不留), 这以后也不再动手——手里的攻击 / 读条一起作废
func expire() -> void:
	if _gone:
		return
	_gone = true
	life = 0.0
	cancel_attack()
	if state == State.ATTACK:
		_enter_state(State.IDLE)   # cancel_attack 不换状态: 拨回站立, 不然这一帧接着走状态机会去读已经作废的那一招
	velocity = Vector2.ZERO
	knockback = Vector2.ZERO
	_fade_left = FADE

## 已经在消失了(到时间 / 主人没了): 不算"还活着"的
func is_gone() -> bool:
	return _gone

## 正在消失的: 淡出还要多久, 每个物理帧往下走, 走完释放。按物理帧走、不用补间——补间按真实时间走, 两遍拍出来不一样
var _fade_left := 0.0

func _physics_process(delta: float) -> void:
	if _gone:
		_fade_left -= delta
		visual.modulate.a = maxf(_fade_left, 0.0) / FADE
		if _fade_left <= 0.0:
			queue_free()
		return
	life -= delta
	var lost := _lost_master()
	if life <= 0.0 or (lost and _leaves_with_master()):
		expire()
		return   # 消失的这一帧也不再动手(敌人就在身边的话, 下面的 AI 还会起手一个走不下去的攻击)
	super(delta)
