class_name Summon
extends Monster
## 召唤物: 技能里 kind 是 summon 的那一段(见 SkillDB / Player._release)召出来的怪, 站在人物这边(队伍 = 人物)。
##
##   - 怪物表里 ally 的那一种, 画面 / 攻击 / 生命用怪物表的数据(场景的根节点带这个脚本, 见 Monster.apply_def);
##     AI 和怪物是同一份(Monster._tick_behavior), 只是找的是最近的怪, 没有要打的就跟着人物
##   - 伤害 / 暴击率 / 暴击伤害 / 命中率 / 等级照抄施放那一下的人物(和 DNF 召唤兽"召唤时继承召唤师的属性"一样, 见 inherit),
##     之后人物加增益、换装备不回头改它。打怪吃和人物一样的等级压制, 打中了不涨人物的特殊能力条
##   - 有生命, 会被怪的攻击打中、会死; 死了 / 到时间都不留掉落和经验(打死怪的经验和掉落照常给人物), 头顶不挂信息
##   - 存在 skill 配的 time 秒(见 expire); 人物死了跟着消失; 换房间 / 换街区跟着人物过去。
##     同时最多几只由人物按 skill 的 max 管(Player._release)

## 没有要打的目标时, 离人物这么近就站着不动, 再远了跟上去
const FOLLOW_GAP := 247.0
## 召出来 / 跟着换房间的时候站在人物身后多远(向前多少像素, 往前多少纵深)
const STAND_BACK := Vector2(132.0, 33.0)
## 到时间之后淡出这么久
const FADE := 0.3

## 召它出来的人
var master: Player = null
## 还能存在几秒
var life := 0.0
## 是哪个技能召的(同时最多几只按它算)
var skill := ""
## 已经在消失了(到时间 / 人物死了)
var _gone := false

## 召一个。world = 人物所在的 World(房间的), arena = 那个房间的场地, def = 技能的 summon 段。
## 怪物表里没有这种怪 / 场景不对时 MonsterDB.spawn 已经报过警告, 这里返回 null
static func call_(world: Node, arena: Arena, p_master: Player, def: AttackDef) -> Summon:
	var s := MonsterDB.spawn(def.monster) as Summon
	if s == null:
		return null
	s.master = p_master
	s.skill = def.skill
	s.life = def.summon_time
	s.team = Entity.Team.PLAYER
	s.arena = arena
	s.level = p_master.level   # 等级压制、经验和掉落的等级差都按人物的等级算
	s.max_hp = maxi(1, roundi(float(s.max_hp) * def.summon_hp))
	s.inherit(p_master)
	world.add_child(s)
	s.global_position = p_master.global_position + Vector2(-float(p_master.facing) * STAND_BACK.x, STAND_BACK.y)
	return s

## 照抄施放那一下的人物的攻击力 / 暴击率 / 暴击伤害 / 命中率: 它打出的伤害 = 自己攻击的百分比 x 人物的攻击力。
## 之后人物加增益、换装备不回头改它; 它自己身上的减益照常叠在这份底子上(见 Monster._refresh_stats)
func inherit(from: Player) -> void:
	_base["atk"] = float(from.attack_power)
	_base["matk"] = float(from.magic_power)
	_base["hit"] = from.accuracy
	crit_rate = from.crit_rate
	magic_crit_rate = from.magic_crit_rate
	crit_damage = from.crit_damage
	_refresh_stats()

## 它追的是最近的怪(同一个场地里、活着的、不是人物这边的); 没有返回 null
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

## 没有要打的(或者离得太远): 跟着人物, 离得近就站着
func _idle_about(_delta: float) -> void:
	if not is_instance_valid(master):
		velocity = Vector2.ZERO
		return
	var to_master := master.global_position - global_position
	velocity = to_master.normalized() * move_speed if to_master.length() > FOLLOW_GAP else Vector2.ZERO

## 和人物一样吃等级压制(打等级比自己高的怪容易 Miss, 见 Entity.hit_chance)
func _suppression_against(target: Entity) -> float:
	return CharacterDB.hit_suppression(target.combat_level() - combat_level())

## 召唤物不留掉落和经验(见 Monster.die)
func _drop_rewards() -> void:
	pass

## 召唤物头顶不挂信息
func _make_tag() -> MonsterTag:
	return null

func _physics_process(delta: float) -> void:
	if _gone:
		return
	life -= delta
	if life <= 0.0 or not is_instance_valid(master) or master.is_dead():
		expire()
	elif master.get_parent() != get_parent():
		_follow_master()
	super(delta)

## 人物换了房间 / 街区(被挪进了别的 World): 跟过去, 站到他身后(和 DNF 的召唤兽一样跟着主人换房间)
func _follow_master() -> void:
	reparent(master.get_parent())
	global_position = master.global_position + Vector2(-float(master.facing) * STAND_BACK.x, STAND_BACK.y)
	arena = master.arena
	velocity = Vector2.ZERO
	knockback = Vector2.ZERO

## 到时间了 / 人物死了: 淡出之后消失。不算死(不发 died、什么都不留), 这以后也不再动手
func expire() -> void:
	if _gone:
		return
	_gone = true
	life = 0.0
	cancel_attack()
	velocity = Vector2.ZERO
	knockback = Vector2.ZERO
	var tw := create_tween()
	tw.tween_property(visual, "modulate:a", 0.0, FADE)
	tw.tween_callback(queue_free)

## 已经在消失了(到时间 / 人物死了): 不算"还活着"的
func is_gone() -> bool:
	return _gone
