class_name Monster
extends Entity
## 怪物 AI: 追踪玩家 -> 先在纵深上对齐到玩家所在的格 -> 横向靠近 -> 同格且进入攻击距离后攻击。
## 玩家不在附近时随机游走。
##
## 一种怪物是什么样(名字、数值、攻击、掉落 / 经验表)在怪物表里(data/monsters.json, 见 MonsterDB)。
## 生成怪物用 MonsterDB.spawn(id): 实例化画面用的场景, 再用 apply_def 把表里的数据套上来;
## 场景里只有画面, 不要直接实例化它。死的时候按自己的掉落表掉东西(见 die 和 DropDB)。
##
## 头顶的信息(等级 / 名字 / 生命条)在 MonsterTag 里, 进场景树时挂上去; 身份(rank)决定它怎么画。

## 身份: 普通怪 / 精英 / Boss。不写在怪物表里, 由刷出它的房间定(Room._populate):
## 精英房里刷出来的都是精英, Boss 房里排最前面的那只是 Boss, 别的都是普通怪。
## 精英 / Boss 头顶的条更大、一直显示, 在 HUD 上还有一条大血条(hud.gd)
enum Rank { NORMAL, ELITE, BOSS }

## 头顶的信息画在别的实体 / 摆设的上面, 但在特效(FX 层, 见 main.tscn)的下面
const TAG_Z_INDEX := 5

## 怪物表里的那一种怪(apply_def 套上来)
var def: MonsterDef = null
var rank := Rank.NORMAL
## 头顶的等级 / 名字 / 生命条
var tag: MonsterTag = null
## 攻击; null = 这种怪不会攻击
var attack: AttackDef = null
## 与玩家同格且横向距离小于此值时发动攻击
var attack_range := 60.0
## 玩家横向距离小于此值时追击
var aggro_range := 420.0
var attack_cooldown := 1.2
@export var ai_enabled := true
@export var wander_speed_scale := 0.6
## 掉落表的 id(data/drops.json 里 monsters 的 id); 空 = 这种怪物不掉东西
var drop_table := ""
## 经验表的 id(data/character.json 里 monsters 的 id); 空 = 这种怪物不给经验
var exp_table := ""

## 等级: 决定掉什么等级的装备(见 DropDB)、给多少经验(见 CharacterDB.monster_exp)。由 Room 按地牢这一档难度下的等级设置
var level := 1
## 所在地牢的难度: 死的时候经验和掉落率乘它给的倍率。由 Room 设置; null = 不加
var difficulty: GameData.DifficultyDef = null

var _cooldown := 0.0
var _wander_dir := Vector2.ZERO
var _wander_timer := 0.0
var _sidestep := Vector2.ZERO
var _sidestep_timer := 0.0
var _last_pos := Vector2.ZERO
var _stuck := 0.0

## 套上怪物表里的一种怪(MonsterDB.spawn 用): 名字、数值、掉落 / 经验表都来自 def。
## 攻击数据复制一份, 每只怪各改各的(地牢里按难度加强)互不影响。要在进场景树之前调用: hp 进场景树时才按 max_hp 设,
## 画面的放大 / 染色(visual_scale / tint)进场景树时才套到 Visual 上
func apply_def(p_def: MonsterDef) -> void:
	def = p_def
	display_name = def.display_name
	max_hp = def.hp
	move_speed = def.move_speed
	footprint = def.footprint
	attack = def.attack.duplicate() if def.attack != null else null
	super_armor = def.super_armor
	attack_range = def.attack_range
	aggro_range = def.aggro_range
	attack_cooldown = def.attack_cooldown
	# 怪物的暴击率物理 / 魔法共用
	crit_rate = def.crit
	magic_crit_rate = def.crit
	accuracy = def.accuracy
	evasion = def.evasion
	visual_scale = def.scale
	tint = def.tint
	drop_table = def.drop_table
	exp_table = def.exp_table

func _ready() -> void:
	super()
	# 头顶的等级 / 名字 / 生命条是自己画的, 所以不在场景里(场景里只有画面); 被打中之后显示一会儿
	tag = MonsterTag.new()
	tag.z_index = TAG_Z_INDEX
	add_child(tag)
	hit_taken.connect(_on_hit_taken)

func _on_hit_taken(_target: Entity, _attacker: Entity, _hitbox: Hitbox) -> void:
	tag.poke()

## 等级压制按自己的等级算(见 Entity.hit_chance)
func combat_level() -> int:
	return level

## 生命条分几层(怪物表的 hp_bars; 没有表里的数据时是 1)
func hp_bars() -> int:
	return def.hp_bars if def != null else 1

## 第 k 层生命条(从下往上数, 0 是最下面 = 最后才掉的那一层)填了几成: 0.0 ~ 1.0。
## 每一层是 上限 / 层数 的生命, 上面几层先掉: 满血时每层都是满的, 掉到某一层时它上面的层都空了、下面的都还满着
func hp_row_fill(k: int) -> float:
	if hp >= max_hp:
		return 1.0
	var per := float(max_hp) / float(hp_bars())
	return clampf((float(hp) - per * float(k)) / per, 0.0, 1.0)

func _tick_behavior(delta: float) -> void:
	_cooldown -= delta
	if not ai_enabled:
		velocity = Vector2.ZERO
		_set_state_if_changed(State.IDLE)
		return

	var player := get_tree().get_first_node_in_group("player") as Entity
	var chasing := player != null and not player.is_dead()

	# 被地形挡住(想动却没动)时先换个方向绕一下
	var moved := global_position - _last_pos
	_last_pos = global_position
	if velocity.length() > 1.0 and moved.length() < 0.05:
		_stuck += delta
	else:
		_stuck = 0.0
	if _stuck > 0.3 and _sidestep_timer <= 0.0:
		_stuck = 0.0
		var away := signf(global_position.x - player.global_position.x) if chasing else (1.0 if randf() < 0.5 else -1.0)
		_sidestep = Vector2(away, 1.0 if randf() < 0.5 else -1.0).normalized()
		_sidestep_timer = 0.6
	if _sidestep_timer > 0.0:
		_sidestep_timer -= delta
		velocity = _sidestep * move_speed
		_apply_velocity()
		return

	if not chasing:
		_wander(delta)
		_apply_velocity()
		return

	var to_player := player.global_position - global_position
	var dist_x := absf(to_player.x)
	if dist_x > aggro_range:
		_wander(delta)
		_apply_velocity()
		return

	var want := Vector2.ZERO
	if arena.same_lane(self, player):
		if attack != null and dist_x <= attack_range and _cooldown <= 0.0:
			facing = 1 if to_player.x >= 0.0 else -1
			if start_attack(attack):
				_cooldown = attack_cooldown + attack.duration
				return
		# 人物与怪物之间不卡位, 所以走到攻击距离的 7 成半就停下, 等冷却
		if dist_x > attack_range * 0.75:
			want.x = signf(to_player.x)
	else:
		want.y = signf(to_player.y)       # 先在纵深上对齐到玩家所在的格
		if dist_x > attack_range * 0.75:
			want.x = signf(to_player.x)
	velocity = want.normalized() * move_speed if want != Vector2.ZERO else Vector2.ZERO
	_apply_velocity()

func _apply_velocity() -> void:
	if absf(velocity.x) > 1.0:
		facing = 1 if velocity.x > 0.0 else -1
	_set_state_if_changed(State.MOVE if velocity != Vector2.ZERO else State.IDLE)

## 死的时候: 掷掉落、给经验, 进入死亡状态。没有掉落表 / 什么都不掉就什么都不出。
## 经验 = 自己的经验表按怪物等级算, 再按和人物的等级差打折(见 CharacterDB.monster_exp), 给玩家(玩家升级在那边)。
## 经验和掉落率再乘上地牢难度的倍率(见 GameData.DifficultyDef)。
## 金币(和 DNF 一样): 按掉落表的金币规则和自己的等级掷一堆(见 DropDB.roll_gold), 精英 / Boss 乘身份的倍率、难度再乘它的 gold;
## 撒在地上走过去自动捡(见 GroundGold)
func die() -> void:
	if is_dead():
		return
	var bonus := 1.0 if difficulty == null else difficulty.drops
	var loot := DropDB.roll(drop_table, level, null, bonus)
	var gold_scale := DropDB.gold_scale(rank) * (1.0 if difficulty == null else difficulty.gold)
	var gold := DropDB.roll_gold(drop_table, level, gold_scale, null, bonus)
	var player := get_tree().get_first_node_in_group("player") as Player if is_inside_tree() else null
	var exp := CharacterDB.monster_exp(exp_table, level, player.level if player != null else level)
	if difficulty != null:
		exp = roundi(exp * difficulty.exp)
	super()
	if not loot.is_empty():
		GroundItem.scatter(get_parent(), arena, global_position, loot)
	if gold > 0:
		GroundGold.scatter(get_parent(), arena, global_position, gold)
	if exp > 0 and player != null:
		player.gain_exp(exp)

func _wander(delta: float) -> void:
	_wander_timer -= delta
	if _wander_timer <= 0.0:
		_wander_timer = randf_range(0.8, 2.2)
		_wander_dir = Vector2.ZERO if randf() < 0.35 else Vector2.from_angle(randf_range(0.0, TAU))
	velocity = _wander_dir * move_speed * wander_speed_scale
