class_name Player
extends Entity
## 玩家: 键盘输入驱动。身上的装备、物品栏、快捷栏、技能、等级和经验都归它管(ItemUI / SkillUI / CharacterUI 是界面)。
##
## 能力 = 按等级的基础值 + 装备 / 被动技能 / 增益的加成, 再按四维换算(见 _refresh_stats)。
## 物品栏 / 技能书任何改动、升级都会刷新一遍; 消耗品用 use_consumable(); 技能用 try_cast(技能栏的第几格);
## 经验用 gain_exp()(怪物死的时候调), 攒够了自动升级。
## 地上的物品(怪物掉的 / 自己扔的)走过来按 X 捡起来(try_pick_up); 从物品栏扔到地上用 drop_from_inventory。

## 用了一个消耗品, 实际回了 restored 点 HP(飘字用)
signal item_used(def: ItemDef, restored: int)
## 捡起了一堆东西: taken = 实际拿走几个, left = 物品栏放不下、留在地上的个数
signal item_picked(def: ItemDef, taken: int, left: int)
## 放出了一个技能: rank = 几级的, healed = 这个技能回了多少 HP(增益技能可能回血)
signal skill_cast(def: SkillDef, rank: int, healed: int)
## 想放技能没放出来(飘字用): reason 是原因
signal skill_failed(def: SkillDef, reason: String)
## 得到了 SP(升级的时候; 开局那一份不算)
signal sp_gained(amount: int)
## 得到了经验: amount = 实际加了多少(等级差已经算过)
signal exp_gained(amount: int)
## 升级了: to = 现在几级, gained = 这一下连升了几级, sp = 一共得了多少 SP
signal leveled_up(to: int, gained: int, sp: int)
## 穿不上一件装备(飘字用): 现在只有"等级不够"一种原因
signal item_blocked(def: ItemDef, reason: String)

## 拾取范围: 物品的落点离脚底横向 / 纵深各不超过多少(和 DNF 一样不要求严格同格)
const PICKUP_RANGE := Vector2(70.0, 40.0)

const GROUND_SLASH := {
	"anim": "attack",
	"duration": 0.42,
	"active_from": 0.1,
	"active_to": 0.22,
	# 向前 6~86 像素, 离地 14~106 像素: 覆盖身体高度, 但不含脚底
	"box": Rect2(6, 14, 80, 92),
	"damage": 12,
	"knockback": 260.0,
	"hitstop": 0.06,
	"stun": 0.3,
	"lunge": 60.0,
}
const AIR_SLASH := {
	"anim": "attack_air",
	"duration": 0.36,
	"active_from": 0.05,
	"active_to": 0.22,
	# 跟随身体高度, 并向下延伸 44 像素, 所以低空时也能砍到地面的矮怪
	"box": Rect2(4, -44, 74, 116),
	"damage": 10,
	"knockback": 200.0,
	"launch": 420.0,
	"hitstop": 0.06,
	"stun": 0.3,
}

## 现在用的两把攻击数据: 攻速 / 普攻加成变了会按原版重新算(_slash_*_base)
var ground_slash: AttackDef = AttackDef.make(GROUND_SLASH)
var air_slash: AttackDef = AttackDef.make(AIR_SLASH)

## 人物等级(1 ~ 等级上限, 配置 character.json 的 max_level)。技能的等级要求、装备的穿戴等级要求、
## 经验的等级差、基础属性的成长都按它算。直接改它(测试 / 截图)和升级走的是同一条路: 改了就刷新能力
var level := 1:
	set(value):
		var new_level := clampi(value, 1, CharacterDB.max_level())
		if new_level == level:
			return
		level = new_level
		if level >= CharacterDB.max_level():
			exp = 0   # 满级: 经验不再有用
		if inventory != null:
			inventory.level = level
		if _stats_ready:
			_refresh_stats()
## 这一级已经攒了多少经验(升到下一级要多少见 CharacterDB.exp_to_next)
var exp := 0
var inventory: Inventory = null
## 技能: SP、每个技能的等级、技能栏、冷却
var skills: SkillBook = null
## 四维: 力量 / 智力 / 体力 / 精神 = 按等级的基础值 + 装备 / 被动 / 增益的加成(算法见 _refresh_stats)
var strength := 0
var intelligence := 0
var vitality := 0
var spirit := 0
## 身上装备 + 被动技能 + 增益的属性合计(键见 ItemDB.STAT_INFO), 界面上显示用
var stat_bonuses: Dictionary = {}
## 现在高亮着的那个地上的物品(拾取范围内最近的一件)
var _pick_target: GroundItem = null

## 场景里设置的移速, 装备的加成叠在这上面
var _base_move_speed := 200.0
var max_mp := 0
var mp := 0.0
## 每秒回多少 MP(配置 character.json 的 mp_regen)
var mp_regen := 0.0
## 生效中的增益: 技能 id -> {"left": 还剩几秒, "total": 一共几秒, "stats": 属性加成, "icon": 图标, "name": 名字}
var _buffs: Dictionary = {}
var _slash_ground_base: AttackDef
var _slash_air_base: AttackDef
## 普通攻击伤害的倍率(基础精通之类的加成)
var _basic_scale := 1.0
## _ready 里东西都建好了之后才是 true: 在那之前改等级不用(也没法)刷新能力
var _stats_ready := false

func _ready() -> void:
	add_to_group("player")
	SkillDB.ensure_loaded()
	CharacterDB.ensure_loaded()
	_base_move_speed = move_speed
	_slash_ground_base = ground_slash
	_slash_air_base = air_slash
	inventory = Inventory.new()
	inventory.level = level
	inventory.changed.connect(_refresh_stats)
	inventory.equip_refused.connect(_on_equip_refused)
	# 技能书: 开局的那一份 SP 直接设上, 不算"得到了 SP"(不飘字)
	skills = SkillBook.new()
	skills.sp_total = SkillDB.start_sp()
	skills.changed.connect(_refresh_stats)
	skills.sp_gained.connect(sp_gained.emit)
	mp_regen = CharacterDB.mp_regen()
	_stats_ready = true
	# 先发开局礼包再交给 Entity._ready: 那里按(已经加了装备的)最大 HP 满血
	inventory.apply_starter(ItemDB.starter())
	super()

func _physics_process(delta: float) -> void:
	super(delta)
	_update_pick_target()
	_tick_buffs(delta)
	if not is_dead() and mp < float(max_mp):
		mp = minf(mp + mp_regen * delta, float(max_mp))

func _tick_behavior(_delta: float) -> void:
	if input_locked:
		# 切换房间的过程中: 忽略输入, 原地站着
		velocity = Vector2.ZERO
		_set_state_if_changed(State.JUMP if is_airborne() else State.IDLE)
		return
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = dir * move_speed
	if dir.x != 0.0:
		facing = 1 if dir.x > 0.0 else -1
	if Input.is_action_just_pressed("jump"):
		jump()
	if Input.is_action_just_pressed("pick_up"):
		try_pick_up()
	if Input.is_action_just_pressed("attack"):
		start_attack(air_slash if is_airborne() else ground_slash)
		return
	for i in SkillBook.SLOT_COUNT:
		# 放出技能了就进入攻击状态, 下面别再把状态设回站立 / 跑动
		if Input.is_action_just_pressed("skill_%d" % (i + 1)) and try_cast(i):
			return
	if is_airborne():
		_set_state_if_changed(State.JUMP)
	else:
		_set_state_if_changed(State.MOVE if dir != Vector2.ZERO else State.IDLE)

# ---------------------------------------------------------------- 能力
## 升级了 / 身上的装备 / 学的技能 / 增益变了: 重新算能力。
## 四维 = 按等级的基础值 + 装备 / 被动 / 增益的加成;
## 攻防和 HP MAX / MP MAX = (按等级的基础值 + 加成) x (1 + 对应的四维 / 除数)——力量 -> 物理攻击, 智力 -> 魔法攻击,
## 体力 -> HP MAX 和物理防御, 精神 -> MP MAX 和魔法防御(基础值和除数都在配置里, 见 CharacterDB)。
## HP MAX 变多少, 当前 HP 就跟着变多少(穿上有 HP 加成的装备等于回一点血; 脱下来不会低于 1); MP 同理。
func _refresh_stats() -> void:
	var s := inventory.stat_totals()
	_add_stats(s, skills.passive_stats())
	for b in _buffs.values():
		_add_stats(s, b["stats"])
	stat_bonuses = s
	strength = CharacterDB.base_stat("str", level) + int(s.get("str", 0))
	intelligence = CharacterDB.base_stat("int", level) + int(s.get("int", 0))
	vitality = CharacterDB.base_stat("vit", level) + int(s.get("vit", 0))
	spirit = CharacterDB.base_stat("spi", level) + int(s.get("spi", 0))
	var new_max := maxi(1, CharacterDB.scaled(CharacterDB.base_stat("hp", level) + int(s.get("hp", 0)), vitality, "hp"))
	if state != State.DEAD:
		hp = clampi(hp + (new_max - max_hp), 1, new_max)
	max_hp = new_max
	var new_max_mp := maxi(1, CharacterDB.scaled(CharacterDB.base_stat("mp", level) + int(s.get("mp", 0)), spirit, "mp"))
	# 开局是 0 / 0 起步: MP MAX 变多少 MP 跟着变多少, 所以一开局就是满的
	mp = clampf(mp + float(new_max_mp - max_mp), 0.0, float(new_max_mp))
	max_mp = new_max_mp
	move_speed = _base_move_speed * (1.0 + float(s.get("move_speed", 0.0)) / 100.0)
	attack_power = CharacterDB.scaled(CharacterDB.base_stat("attack", level) + int(s.get("atk", 0)), strength, "attack")
	magic_power = CharacterDB.scaled(CharacterDB.base_stat("magic_attack", level) + int(s.get("matk", 0)), intelligence, "magic_attack")
	defense = maxi(0, CharacterDB.scaled(int(s.get("def", 0)), vitality, "defense"))
	magic_defense = maxi(0, CharacterDB.scaled(int(s.get("mdef", 0)), spirit, "magic_defense"))
	# 攻速加成: 动作的时间轴整体变快变慢, 动画播放速度跟着(Entity._enter_state);
	# 普攻加成: 普通攻击的伤害放大
	attack_speed = maxf(0.2, 1.0 + float(s.get("attack_speed", 0.0)) / 100.0)
	_basic_scale = 1.0 + float(s.get("basic", 0.0)) / 100.0
	ground_slash = _timed(_slash_ground_base)
	air_slash = _timed(_slash_air_base)

## 把 add 里的每一项加到 totals 上
static func _add_stats(totals: Dictionary, add: Dictionary) -> void:
	for key in add:
		totals[key] = float(totals.get(key, 0.0)) + float(add[key])

## 按现在的攻速 / 普攻加成重算一份攻击数据: 时长和判定的起止时间都除以攻速, 伤害乘上普攻加成, 其余不变
func _timed(base: AttackDef) -> AttackDef:
	var def := base.duplicate()
	def.duration = base.duration / attack_speed
	def.active_from = base.active_from / attack_speed
	def.active_to = base.active_to / attack_speed
	def.damage = roundi(base.damage * _basic_scale)
	return def

## 技能伤害的倍率(剑术大师之类的加成)
func skill_damage_scale() -> float:
	return 1.0 + float(stat_bonuses.get("skill", 0.0)) / 100.0

# ---------------------------------------------------------------- 经验 / 等级
## 得到了 amount 点经验(怪物死的时候调)。攒够 CharacterDB.exp_to_next(等级) 就升一级, 多的留给下一级,
## 一次够升好几级就连着升。每升一级: 基础属性长一截(level 的 setter 刷新能力)、HP / MP 回满、得到 SP。
## 满级之后经验不再涨
func gain_exp(amount: int) -> void:
	if amount <= 0 or level >= CharacterDB.max_level():
		return
	exp += amount
	exp_gained.emit(amount)
	var gained := 0
	while level < CharacterDB.max_level():
		var need := CharacterDB.exp_to_next(level)
		if need <= 0 or exp < need:
			break
		exp -= need
		gained += 1
		level += 1   # 到了满级, setter 会把剩下的经验清掉
	if gained <= 0:
		return
	if CharacterDB.restores_on_level_up() and not is_dead():
		hp = max_hp
		mp = float(max_mp)
	var sp := CharacterDB.sp_per_level() * gained
	skills.add_sp(sp)
	leveled_up.emit(level, gained, sp)

## 这一级升到下一级的进度: 0.0 ~ 1.0; 满级是 1.0
func exp_ratio() -> float:
	var need := CharacterDB.exp_to_next(level)
	return 1.0 if need <= 0 else clampf(float(exp) / float(need), 0.0, 1.0)

## 穿不上一件装备(等级不够): 报上去(飘字用)
func _on_equip_refused(def: ItemDef) -> void:
	item_blocked.emit(def, I18n.f("Requires Lv.%d", [def.level]))

# ---------------------------------------------------------------- 技能
## 按了技能栏的第 index 格: 放这一格里的技能。返回放没放出来。
## 空格子 / 被动 / 没学 / 冷却中 / 现在动不了手(锁输入、攻击或受击动作里、在空中)时什么都不发生;
## MP 不够时不放, 发 skill_failed。放出去了: 扣 MP、开始冷却; 攻击技能进入攻击状态, 增益技能给自己上增益
func try_cast(index: int) -> bool:
	if is_dead() or input_locked:
		return false
	var id := skills.slot_skill(index)
	var def := SkillDB.skill(id) if id != "" else null
	if def == null or def.type == SkillDef.Type.PASSIVE or not skills.is_learned(id):
		return false
	if state == State.ATTACK or state == State.HURT or is_airborne():
		return false
	if skills.cooldown_left(id) > 0.0:
		return false
	var rank := skills.rank(id)
	var cost := int(def.mp.at(rank))
	if mp < float(cost):
		skill_failed.emit(def, I18n.t("Not enough MP"))
		return false
	mp -= float(cost)
	skills.start_cooldown(def)
	var healed := 0
	if def.type == SkillDef.Type.ATTACK:
		start_attack(SkillDB.attack(def, rank, skill_damage_scale()))
	else:
		# 增益: 只有一个施放动作, 没有判定(判定窗口是空的)
		start_attack(AttackDef.make({"anim": def.anim, "duration": def.duration, "active_from": 0.0, "active_to": 0.0}))
		healed = _apply_buff(def, rank)
	skill_cast.emit(def, rank, healed)
	return true

## 给自己上 rank 级的这个增益(同一个增益再放一次 = 刷新时间)。返回回了多少 HP
func _apply_buff(def: SkillDef, rank: int) -> int:
	var b := SkillDB.buff(def, rank)
	var restored := 0
	if float(b["heal"]) > 0.0:
		restored = mini(roundi(float(b["heal"]) * max_hp / 100.0), max_hp - hp)
		hp += restored
	# 有属性加成的才挂着计时(到时间消失); 只回血的放完就完了
	if float(b["time"]) > 0.0:
		_buffs[def.id] = {
			"left": float(b["time"]), "total": float(b["time"]), "stats": b["stats"],
			"icon": def.icon, "name": def.display_name,
		}
	_refresh_stats()
	return restored

## 增益的剩余时间往下走, 到点的去掉
func _tick_buffs(delta: float) -> void:
	var expired := false
	for id in _buffs:
		_buffs[id]["left"] = float(_buffs[id]["left"]) - delta
		if float(_buffs[id]["left"]) <= 0.0:
			expired = true
	if not expired:
		return
	for id in _buffs.keys():
		if float(_buffs[id]["left"]) <= 0.0:
			_buffs.erase(id)
	_refresh_stats()

## 生效中的增益: 技能 id -> {"left": 还剩几秒, "total": 一共几秒, "stats", "icon", "name"}
func buffs() -> Dictionary:
	return _buffs

# ---------------------------------------------------------------- 消耗品
## 使用 ref(物品栏 / 快捷栏)里的一格消耗品, 用掉一个。
## 要有效果(HP 满了喝药不算)、不在冷却中、人活着且能操作(切换房间的时候不行); 不满足就什么都不改, 返回 false。
func use_consumable(ref: Inventory.Ref) -> bool:
	if is_dead() or input_locked:
		return false
	var stack := inventory.stack_at(ref)
	if stack == null or stack.def.type != ItemDef.Type.CONSUMABLE:
		return false
	var def := stack.def
	if inventory.cooldown_left(def.id) > 0.0:
		return false
	var restored := _apply_effect(def.effect)
	if restored <= 0:
		return false
	inventory.consume(ref)
	if def.cooldown > 0.0:
		inventory.start_cooldown(def)
	item_used.emit(def, restored)
	return true

## 使用消耗品的效果, 返回实际回了多少 HP(0 = 没有效果)
func _apply_effect(effect: Dictionary) -> int:
	var amount := int(effect.get("hp", 0)) + roundi(float(effect.get("hp_pct", 0.0)) * max_hp / 100.0)
	var restored := mini(amount, max_hp - hp)
	if restored > 0:
		hp += restored
	return restored

# ---------------------------------------------------------------- 地上的物品
## 脚边(拾取范围内)最近的、已经落地的一件物品; 没有返回 null。
## 只找和自己在同一个 World 里的(同一个房间 / 场地), 相邻房间里屏幕外的不会隔着墙捡到
func nearest_item() -> GroundItem:
	var world := get_parent()
	if world == null:
		return null
	var best: GroundItem = null
	var best_d := INF
	for node in world.get_children():
		var item := node as GroundItem
		if item == null or not item.settled or item.is_queued_for_deletion():
			continue
		var d := item.global_position - global_position
		if absf(d.x) > PICKUP_RANGE.x or absf(d.y) > PICKUP_RANGE.y:
			continue
		var dist := d.length()
		if dist < best_d:
			best_d = dist
			best = item
	return best

## 按了 X: 捡起脚边最近的一件。物品栏放不下的部分留在地上。返回有没有捡到东西。
## 只要脚边有东西就会发一次 item_picked(哪怕一个都放不下, 界面要提示"物品栏满")
func try_pick_up() -> bool:
	if is_dead():
		return false
	var item := nearest_item()
	if item == null:
		return false
	var def := item.stack.def
	var count: int = item.stack.count
	var left := inventory.add(def, count)
	var taken := count - left
	item_picked.emit(def, taken, left)
	if taken > 0:
		item.take(taken)
	return taken > 0

## 最近的可拾取的物品变了: 脚下的高亮跟着换
func _update_pick_target() -> void:
	var target := null if is_dead() else nearest_item()
	if target == _pick_target:
		return
	if is_instance_valid(_pick_target):
		_pick_target.highlighted = false
	_pick_target = target
	if _pick_target != null:
		_pick_target.highlighted = true

## 把 ref 这一格里的东西整个扔到地上, 落在脚前。返回有没有扔(空格返回 false)
func drop_from_inventory(ref: Inventory.Ref) -> bool:
	var stack := inventory.take(ref)
	if stack == null:
		return false
	GroundItem.toss(get_parent(), arena, global_position, facing, stack)
	return true
