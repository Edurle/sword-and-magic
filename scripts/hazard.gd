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
##   - 这一段自己的画面(AttackDef.visual, 任务 66): 放出去的时候挂在自己身上(mount_visual), 写了就不再画程序画的占位(shows_visual);
##     宿主没了的时候, 根节点带 SkillFx 的场景留在原地自己收尾(release_visual), 别的跟着宿主一起没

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
## 这一段自己的画面(AttackDef.visual): 没写 / 还没挂是 null
var _visual: ArtNode = null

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
## 施放者离树时不能向正卸载的房间添加子节点。保留画面在宿主下，一起释放。
func vanish(leave_tail := true) -> void:
	hitboxes.clear()
	if leave_tail:
		release_visual()
	queue_free()

## 把这一段自己的画面(AttackDef.visual)挂在 at 上(节点的坐标), 跟着朝向翻。没写 visual 的什么都不做。
## 子类放进了场景树之后调(节点的 ready 在进场景树的时候建画面), 画不画占位看 shows_visual
func mount_visual(at: Vector2) -> void:
	if def == null or def.visual.is_empty():
		return
	var node := ArtNode.one(def.visual)
	node.position = at
	add_child(node)
	node.set_facing(facing)
	_visual = node

## 现在是不是画着自己配置的画面(写了 visual、节点也建出来了): 是的就不画程序画的占位
func shows_visual() -> bool:
	return _visual != null and _visual.is_showing()

## 程序画的占位画不画: 这一段自己的画面正在播就不画(Strike / Projectile / Field 的 _draw 开头都问它)——不然占位的框 / 光点 / 圈压在特效底下
func draws_placeholder() -> bool:
	return not shows_visual()

## 宿主要没了: 画面是场景、根节点带 SkillFx 的放开它——留在原地自己收尾(播完的自己没, 一直播的收一下再没, 见 SkillFx.release);
## 别的画面跟着宿主一起没。宿主已经不在场景树里(房间整个没了)的时候不放开
func release_visual() -> void:
	if _visual == null:
		return
	var node := _visual.get_child(0) if _visual.get_child_count() > 0 else null
	var host := get_parent()
	if node is SkillFx and is_inside_tree() and host != null and host.is_inside_tree():
		_visual.reparent(host)
		(node as SkillFx).release()
	_visual = null

## 宿主换了一个节拍(持续区域每一下结算的时候, 见 Field): 画面是根节点带 SkillFx 的场景, 叫它的 beat()——画面里跟着节拍闪的东西
## (空间裂缝每打一下亮一下、斩出一道横闪)从那以后的 since_beat 读。没挂画面 / 没写 visual 的什么都不做
func beat_visual() -> void:
	if _visual == null or _visual.get_child_count() == 0:
		return
	var node := _visual.get_child(0)
	if node is SkillFx:
		(node as SkillFx).beat()
