class_name Summon
extends Summoned
## 召唤物: 技能里 kind 是 summon 的那一段(见 SkillDB / Player._release)召出来的怪, 站在人物这边(队伍 = 人物)。
##
##   - 怪物表里 ally 的那一种, 画面 / 攻击 / 生命用怪物表的数据(场景的根节点带这个脚本, 见 Monster.apply_def);
##     AI 和怪物是同一份(Monster._tick_behavior), 只是找的是最近的怪, 没有要打的就跟着人物走(见 Summoned)
##   - 伤害 / 暴击率 / 暴击伤害 / 命中率 / 等级照抄施放那一下的人物(和 DNF 召唤兽"召唤时继承召唤师的属性"一样, 见 inherit),
##     之后人物加增益、换装备不回头改它。打怪吃和人物一样的等级压制, 打中了不涨人物的特殊能力条。
##     挨打的那一头不照抄(暴击抗性 / 伤害减免): 自己怪物表那一行的 + 身上的减益 / 增益(见 Monster._refresh_stats)
##   - 有生命, 会被怪的攻击打中、会死; 死了 / 到时间都不留掉落和经验(打死怪的经验和掉落照常给人物), 头顶不挂信息
##   - 存在 skill 配的 time 秒(见 expire); 人物死了跟着消失; 换房间 / 换街区跟着人物过去(Summoned._follow_master)。
##     同时最多几只由人物按 skill 的 max 管(Player._release)
## 怪物这边召出来的那一种(小弟)是 Underling, 和这一种共用 Summoned 里跟主人 / 到时间 / 找敌人的那几条

## 是哪个技能召的(同时最多几只按它算)
var skill := ""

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
	# 无视防御的攻击(任务 84)也照抄: 召唤物打出的伤害里出自它的那一段同样不乘防御的减伤(它自己身上的减益不改这两个数, 不用记进 _base)
	ignore_attack = from.ignore_attack
	ignore_magic = from.ignore_magic
	_base["hit"] = from.accuracy
	# 暴击率也从 _base 里算(Monster._refresh_stats), 所以记在那儿: 物理的照抄人物的物理暴击率, 魔法的照抄人物的魔法暴击率
	_base["crit"] = from.crit_rate
	_base["mcrit"] = from.magic_crit_rate
	_base["crit_dmg"] = from.crit_damage   # 暴击伤害也是从 _base 里算的(任务 78): 自己身上的减益照常叠在这份底子上
	_refresh_stats()

## 和人物一样吃等级压制(打等级比自己高的怪容易 Miss, 见 Entity.hit_chance)
func _suppression_against(target: Entity) -> float:
	return CharacterDB.hit_suppression(target.combat_level() - combat_level())

## 召唤物不留掉落和经验(见 Monster.die)
func _drop_rewards() -> void:
	pass

## 召唤物头顶不挂信息
func _make_tag() -> MonsterTag:
	return null
