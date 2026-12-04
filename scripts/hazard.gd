class_name Hazard
extends Node2D
## 技能放出去、不挂在人物身上的东西(Strike 近身判定 / Projectile 飞行物 / Field 持续区域)的基类。
## 一次攻击的判定框都挂在放出去的东西上: 判定段到了时刻由 Entity._release 放一个出来, 人物和怪物共用
##
##   - 节点原点 = 它在地面上的投影(脚底), 挂在房间里的一个节点下面: 换房间 / 换地点的时候跟着房间一起没了
##   - 判定框挂在它自己身上(Hitbox.carrier), 但攻击者还是施放的那个人: 伤害、命中率、暴击、等级压制都按施放者算;
##     打中了让不让施放者顿帧看 freezes_caster
##   - 进场景树时登记进 BattleSpace.hazards, 离开时注销, 按登记的先后结算(BattleSpace._resolve_hits)
##   - 放出它的实体离开场景树(被释放 / 被挪进别的房间)时它跟着没了(Entity._exit_tree): 判定要按攻击者算, 攻击者不在了就没法结算

var caster: Entity = null
var arena: Arena = null
var facing := 1                     ## 1 朝右, -1 朝左
var height := 0.0                   ## 离地高度(在空中放出来的飞行物飞在空中)
var hitboxes: Array[Hitbox] = []
## 打中了让放出它的人顿帧: 近身判定(Strike)是——人就在跟前; 飞行物 / 持续区域不是(施放的人不在跟前)。
## 见 BattleSpace._resolve
var freezes_caster := false
## 放出它的那一段技能数据: 伤害 / 判定框 / 减益 / 特效的颜色和大小
var def: AttackDef = null
var battle: BattleSpace = null

func _enter_tree() -> void:
	battle = get_tree().get_first_node_in_group("battle_space") as BattleSpace
	if battle != null:
		battle.register_hazard(self)

func _exit_tree() -> void:
	if battle != null and is_instance_valid(battle):
		battle.unregister_hazard(self)
		battle = null

## 放进 parent 里, 站在施放者的位置上(朝向 / 离地高度也照抄)。子类在 add_child 之前设好 def / caster / arena, 之后挪到自己该在的位置。
## parent = 挂在哪个节点下面: 飞行物挂在房间的 World 里(和实体一起按纵深排序); 持续区域挂在场地(Arena)下面——
## 挂在 World 里的话, 要么盖在站在里面的实体上面, 要么(像以前那样 z_index = -1)被压到场地后面根本看不见
func _enter(parent: Node, p_arena: Arena, p_caster: Entity, p_def: AttackDef) -> void:
	def = p_def
	caster = p_caster
	arena = p_arena
	facing = p_caster.facing
	height = p_caster.height
	parent.add_child(self)
	global_position = p_caster.global_position

## 没了: 判定立刻撤掉, 节点到帧末释放。飞满了射程 / 出了地面 / 打中就炸的飞行物、到时间的持续区域、判定窗口到头 / 施放者的攻击作废的近身判定、
## 放出它的实体没了, 都走这里
func vanish() -> void:
	hitboxes.clear()
	queue_free()
