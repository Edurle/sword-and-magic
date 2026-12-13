class_name Monster
extends Entity
## 怪物 AI: 追踪玩家 -> 先在纵深上凑近(走到自己的招够得着玩家的受击圆为止, 见 _depth_reaches) -> 横向靠近 -> 出招(见 _pick_move)。
## 玩家不在附近时随机游走。
##
## 出招(和 DNF 的怪物一样, 按冷却和距离决定出哪一招): 普攻(attack)和技能(skills)是同一种东西, 都有各自的冷却和使用的距离;
## 玩家的受击圆在自己的纵深范围里时, 在"冷却好了、横向距离合适"的招里按权重抽一个(_pick_move)。attack_cooldown 是两次出手之间的间隔, 普攻和技能都算。
## 远程怪(怪物表的 keep_distance)追击的时候和目标保持距离, 被逼得太近就往后退(见 _tick_behavior)。
## 技能的判定段可以是近身判定 / 飞行物 / 持续区域 / 召小弟(kind), 到了时刻都由 Entity._release 放出去(近身判定放出去之后不动), 和人物的同一套规则;
## 召小弟那一段在 Monster._release 里放(队伍 = 怪的 Underling, 任务 72)。
## 读条(和 DNF 的读条技能一样, 任务 70): 一招写了 cast_time 的先站着读条(不动), 读完动作才开始; 读条期间挨了有受击反应的一下 / 被上了控制类异常状态就断
## (规则在 Entity, 冷却照走)。出的是技能就在读条开始的那一刻报 monster_skill; 精英 / Boss 读条时 HUD 顶上挂一条施法条(hud.gd), 普通怪只有姿势。
##
## 一种怪物是什么样(名字、数值、普攻、技能、掉落表、经验)在怪物表里(data/monsters.json, 见 MonsterDB)。
## 生成怪物用 MonsterDB.spawn(id): 实例化画面用的场景, 再用 apply_def 把表里的数据套上来;
## 场景里只有画面, 不要直接实例化它。死的时候按自己的掉落表掉东西、给出自己的经验(见 die 和 DropDB)。
##
## 头顶的信息(等级 / 名字 / 生命条)在 MonsterTag 里, 进场景树时挂上去; 身份(rank)决定它怎么画。
##
## 身上的减益(技能打的, 见 Entity.apply_debuff)在这里并进能力: 没有减益的时候各项是 _base 里的值(怪物表里的移速 / 命中 / 回避 / 防御,
## 攻击力 100), 减益的属性减成加在上面(_refresh_stats)。
## 属性抗性 / 异常抗性是怪物表的 res / ailment_resist(apply_def), 减益的 res_* / ailment_resist 加在上面(降抗的减益对怪有用);
## 怪物表的 immune 是对哪几种异常状态绝对免疫(is_immune_to)。中了束缚走不了, 眩晕 / 冰冻动不了(规则在 Entity)
## 怪物表的 shield 是一直带着的护盾(apply_def 里挂上, 没有时间限制; 规则在 Entity, 任务 54: 每个护盾有一份盾值, 对得上的伤害先从盾值里扣,
## 扣完护盾就碎; 物理护盾 = 霸体 + 吸收物理伤害, 魔法护盾 = 吸收魔法伤害 + 魔法那一下的控制 / 减益无效 + 魔法的持续伤害不掉血;
## 盾值是 1 级时的, 进了地牢跟着生命放大, 见 scale_shields)
## 召唤物(Summon)继承这一套: 同一份 AI, 换的是"追谁"(见 _foe / _idle_about), 也不留掉落和经验(_drop_rewards)。
## 怪物这边召出来的小弟(Underling)也是: 一样的追人、一样的按自己那一行给经验和掉落, 多了"主人 / 期限 / 算房间里的怪"(见 Summoned / Underling)。
## 会召小弟的怪(它的招里有 summon 段)把它们记在 _underlings 里: 同时最多带几只、死了带着一起走, 都从这份名单上数
## 触发条件(任务 73, 怪物表技能的 trigger): 写了的招要条件满足才出得了——自己的生命低于百分之几(狂暴)、同队里有谁缺血、目标在空中 / 倒在地上(追打)、
## 挨了对方一下之后(反击)、对方放了技能之后(无色感应那种)。条件满足又写了 priority(不写就是)的先出: 不和普攻 / 别的招抽签, 也不等两次出手之间的间隔(见 _pick_move)。
## 挨打的时刻记在 _hit_at、对方放技能的时刻记在 _cast_at(听 BattleSpace.foe_skill_cast), 都按自己的一只钟(_clock)算; 写了 chance 的按机会掷一次(见 _note_event / _roll_triggers)
## 增益段(kind = buff, 任务 73): 到了时刻给自己 / 周围的同队上增益(Monster._buffs, 属性并进 _refresh_stats)、回血(见 _release / _support)。
## 没有效果的(范围里没人回得了血、身上都带着这个增益了)这一招不出(见 _worth_it)
## 技能等级(任务 73): 一招写了 level 的按它算写成了对的数值, 没写按怪物的等级(Room.scale_monster 调 scale_level)

## 身份: 普通怪 / 精英 / Boss。不写在怪物表里, 由刷出它的房间定(Room._populate):
## 精英房里刷出来的都是精英, Boss 房里排最前面的那只是 Boss, 别的都是普通怪。
## 精英 / Boss 头顶的条更大、一直显示, 在 HUD 上还有一条大血条(hud.gd)
enum Rank { NORMAL, ELITE, BOSS }

## _pick_move 的返回值: 没有能出的招 / 出普攻(>= 0 是 skills 里的第几个技能)
const NO_MOVE := -2
const BASIC := -1
## 远程怪被逼到 keep_distance 的这么多倍以内就往后退(站在 0.6 ~ 1 倍之间不动, 免得一来一回地抖)
const KEEP_AWAY := 0.6

## 头顶的信息画在别的实体 / 摆设的上面, 但在特效(FX 层, 见 main.tscn)的下面
const TAG_Z_INDEX := 5

## 怪物表里的那一种怪(apply_def 套上来)
var def: MonsterDef = null
var rank := Rank.NORMAL
## 头顶的等级 / 名字 / 生命条
var tag: MonsterTag = null
## 普攻; null = 这种怪没有普攻(只靠技能打架, 两个都没有 = 不会攻击)
var attack: AttackDef = null
## 技能的动作和判定: 每只怪自己的一份(进了地牢按难度改伤害, 见 scale_damage), 和 def.skills 一一对应;
## 冷却 / 使用距离 / 权重 / 名字看 def.skills[i]。没有技能的怪是空的
var skills: Array[AttackDef] = []
## 玩家的受击圆在自己的纵深范围里、横向距离小于此值时出普攻
var attack_range := 165.0
## 玩家横向距离小于此值时追击
var aggro_range := 1152.0
## 两次出手之间的间隔(秒), 普攻和技能都算
var attack_cooldown := 1.2
## 远程怪: 追击的时候走到离目标这么远就停下, 被逼到它的 KEEP_AWAY 倍以内就往后退(怪物表的 keep_distance); 0 = 贴身打
var keep_distance := 0.0
@export var ai_enabled := true
@export var wander_speed_scale := 0.6
## 掉落表的 id(data/drops.json 里 monsters 的 id); 空 = 这种怪物不掉东西
var drop_table := ""
## 1 级时的经验(怪物表的 exp); 0 = 不给经验。按怪物等级涨、按等级差打折见 CharacterDB.monster_exp
var exp := 0

## 等级: 决定掉什么等级的装备(见 DropDB)、给多少经验(见 CharacterDB.monster_exp)。由 Room 按地牢这一档难度下的等级设置
var level := 1
## 所在地牢的难度: 死的时候经验和掉落率乘它给的倍率。由 Room 设置; null = 不加
var difficulty: GameData.DifficultyDef = null

## 普攻的冷却还剩几秒(两次出手之间的间隔, 见 _use_move)
var _cooldown := 0.0
## 每个技能的冷却还剩几秒(和 skills 一一对应)
var _skill_cooldowns: PackedFloat32Array = PackedFloat32Array()
var _wander_dir := Vector2.ZERO
var _wander_timer := 0.0
var _sidestep := Vector2.ZERO
var _sidestep_timer := 0.0
var _last_pos := Vector2.ZERO
var _stuck := 0.0
## 没有减益时的各项(apply_def 设, 见 _refresh_stats): 键同 ItemDB.STAT_INFO
var _base: Dictionary = {}
## 它的招召出来的小弟(Underling), 按召出来的先后。死了 / 没了的还留在里面, 用的时候跳过(见 underlings_of); 没召过的是空的
var _underlings: Array[Underling] = []
## 身上的增益(任务 73, 自己 / 别的怪的增益段给的): 名字 -> {"left": 还剩几秒, "total": 一共几秒, "stats": 属性加成(键 -> 数值), "armor": 霸不霸体, "source": 谁放的"}
var _buffs: Dictionary = {}
## 身上的增益里有没有带着霸体的(见 has_super_armor)
var _buff_armor := false
## 自己的一只钟(秒, 每个物理帧走, 顿帧 / 受击里也走): 挨打 / 对方放技能的时刻按它记
var _clock := 0.0
## 最近一次挨了对方一下 / 对方放了技能是在钟上的什么时候; -INF = 还没有过
var _hit_at := -INF
var _cast_at := -INF
## 每个技能一条(和 skills 一一对应): 写了 chance 的那一次掷过了没(_lucky, 1 = 过了);
## 上一次看的时候条件满足没(_was_on, 不带事件的触发: 从不满足变成满足的那一刻掷一次)
var _lucky := PackedByteArray()
var _was_on := PackedByteArray()
## 增益的名字 / 头顶状态图标用的颜色(任务 73; 减益是 AilmentDB.DEBUFF_COLOR 的紫)
const BUFF_COLOR := Color("a5ef7a")

## 攻击速度(倍率): 身上减速类的异常状态(霜冻, 任务 66)按属性 attack_speed 减它——别的减益怪物不吃(见 _refresh_stats)。
## 出招的时候按它把这一招的时间轴压一遍(见 _timed)
var attack_speed := 1.0

## 套上怪物表里的一种怪(MonsterDB.spawn 用): 名字、数值、普攻、技能、掉落表、经验都来自 def。
## 普攻和每个技能的动作数据都复制一份(每一段都是新的), 每只怪各改各的(地牢里按难度加强, 见 scale_damage)互不影响、不碰怪物表。
## 要在进场景树之前调用: hp 进场景树时才按 max_hp 设, 画面的放大 / 染色(visual_scale / tint)进场景树时才套到 Visual 上
func apply_def(p_def: MonsterDef) -> void:
	def = p_def
	display_name = def.display_name
	max_hp = def.hp
	footprint = def.footprint
	hurt_radius = def.hurt_radius
	attack = def.attack.copy_all() if def.attack != null else null
	skills.clear()
	for s in def.skills:
		skills.append(s.attack.copy_all())
	_skill_cooldowns.resize(skills.size())
	_skill_cooldowns.fill(0.0)
	super_armor = def.super_armor
	shields.clear()
	for s in def.shields:
		gain_shield(s.kind, SHIELD_FOREVER, s.amount.at(1))
	attack_range = def.attack_range
	aggro_range = def.aggro_range
	attack_cooldown = def.attack_cooldown
	keep_distance = def.keep_distance
	_lucky.resize(skills.size())
	_lucky.fill(0)
	_was_on.resize(skills.size())
	_was_on.fill(0)
	visual_scale = def.scale
	tint = def.tint
	drop_table = def.drop_table
	exp = def.exp
	# 没有减益时的各项: 怪物是怪物表里的值(防御不写是 0), 攻击力固定 100(召唤物的换成人物的, 见 Summon.inherit);
	# 异常抗性是怪物表的 ailment_resist, 属抗是怪物表的 res(没有的属性是 0)
	_base = {"move_speed": def.move_speed, "hit": def.accuracy, "evasion": def.evasion, "atk": 100.0, "matk": 100.0, "def": def.defense, "mdef": def.magic_defense,
		"ailment_resist": def.ailment_resist, "crit": def.crit, "mcrit": def.crit}
	for id in ItemDB.ELEMENTS:
		_base["res_" + id] = float(def.res.get(id, 0.0))
	_refresh_stats()

## 按地牢的等级 / 难度把这一只的伤害乘 k(四舍五入): 普攻和每个技能的每一段都乘(Room._scale_monster)。
## 动作数据是自己的一份(见 apply_def), 不碰怪物表
func scale_damage(k: float) -> void:
	if attack != null:
		attack.scale_damage(k)
	for s in skills:
		s.scale_damage(k)

## 按地牢的等级 / 难度把这一只的护盾盾值乘 k(四舍五入, 至少 1): 怪物表的盾值是 1 级时的, 和生命用同一个倍率(Room._scale_monster)——
## 不跟着放大, 高级地牢里那点盾值等于没有。动作数据 / 盾值都是这一只自己的(见 apply_def), 不碰怪物表
func scale_shields(k: float) -> void:
	for kind in shields:
		var s: Dictionary = shields[kind]
		s["amount"] = maxi(1, roundi(float(int(s["amount"])) * k))
		s["amount_total"] = maxi(1, roundi(float(int(s["amount_total"])) * k))

## 按地牢的等级把这一只的招按等级算一遍(任务 73): 写成了对的数值(AttackDef.damage_step / ailment_step / debuff_steps / buff_steps)按这一招的等级算出来——
## 一招写了 level 的用它, 没写用怪物的等级 p_level; 伤害类的再乘 k(难度的倍率; 地牢按等级加强的那一份它们不吃, 见 Room.scale_monster)。
## 这一招写了等级的, 它的异常状态没写 level 的也按这一招的等级算(写了自己 level 的不动)。算过的再算一遍不会叠上去(见 AttackDef.apply_level)
func scale_level(p_level: int, k := 1.0) -> void:
	for move in [attack] + skills:
		if move == null:
			continue
		var lv: int = move.skill_level if move.skill_level > 0 else p_level
		for seg: AttackDef in [move] + move.segments:
			seg.apply_level(lv, k)
			if move.skill_level > 0 and not seg.ailment.is_empty() and not seg.ailment.has("level"):
				seg.ailment = seg.ailment.duplicate()
				seg.ailment["level"] = lv

## 按没有减益时的各项(_base)和身上减益 / 增益的属性加成重算能力: 移速 / 攻速按百分比, 攻击力 / 防御是加减点数, 命中 / 回避 / 暴击是加百分点。
## 防御不写的怪 def、mdef 是 0, 减防对它没有用; 别的属性减成(四维 / 攻速那些)怪物不吃。
## 属抗 / 异常抗性 = 怪物表的 res / ailment_resist + 减益的 res_* / ailment_resist(降抗的减益对怪有用, 和 DNF 的挑衅 / 绿阵一样);
## 属强只有减益能给(怪物表里没有属强, 它的伤害是每一招自己的百分比)。
## 身上减速类的异常状态(霜冻那种, 任务 66, 见 Entity.ailment_stats)的属性减成和减益并在一起算; 攻速也认了(attack_speed, 减益的和霜冻的都算):
## 人物的霜冻打到怪身上, 怪出招就慢下来(见 _timed)
func _refresh_stats() -> void:
	if _base.is_empty():
		return
	var s := debuff_stats()
	var gains := buff_stats()
	for key in gains:
		s[key] = float(s.get(key, 0.0)) + float(gains[key])
	for key in ailment_stats():
		s[key] = float(s.get(key, 0.0)) + float(ailment_stats()[key])
	attack_speed = maxf(0.2, 1.0 + float(s.get("attack_speed", 0.0)) / 100.0)
	move_speed = maxf(0.0, float(_base["move_speed"]) * (1.0 + float(s.get("move_speed", 0.0)) / 100.0))
	attack_power = maxi(1, roundi(float(_base["atk"]) + float(s.get("atk", 0.0))))
	magic_power = maxi(1, roundi(float(_base["matk"]) + float(s.get("matk", 0.0))))
	defense = maxi(0, roundi(float(_base["def"]) + float(s.get("def", 0.0))))
	magic_defense = maxi(0, roundi(float(_base["mdef"]) + float(s.get("mdef", 0.0))))
	accuracy = float(_base["hit"]) + float(s.get("hit", 0.0))
	evasion = maxf(0.0, float(_base["evasion"]) + float(s.get("evasion", 0.0)))
	ailment_resist = float(_base.get("ailment_resist", 0.0)) + float(s.get("ailment_resist", 0.0))
	# 暴击(任务 73): 怪物的暴击率物理 / 魔法共用, 所以 crit 两个都加; mcrit 只加魔法的那一个。夹在 0 以上
	crit_rate = maxf(0.0, float(_base["crit"]) + float(s.get("crit", 0.0)))
	magic_crit_rate = maxf(0.0, float(_base["mcrit"]) + float(s.get("crit", 0.0)) + float(s.get("mcrit", 0.0)))
	element_power.clear()
	element_resist.clear()
	for i in ItemDB.ELEMENTS.size():
		var id: String = ItemDB.ELEMENTS[i]
		element_power[id] = ItemDB.element_stat(s, i)
		element_resist[id] = float(_base.get("res_" + id, 0.0)) + ItemDB.element_stat(s, i, true)

func _on_debuffs_changed() -> void:
	_refresh_stats()

# ---------------------------------------------------------------- 增益(任务 73)
## 给自己上增益 b({"name", "time", "stats", "armor"}, 见 MonsterDB 的文件头), source = 谁放的(自己的增益段 / 别的怪的)。和减益一个规矩:
## 同名的算一种、不叠加——再上一次剩下的时间取长的、属性换成新的。死了 / 正在消失的(召唤物 / 小弟到时间了)不上。返回上没上
func apply_buff(b: Dictionary, source: Entity) -> bool:
	if is_dead() or is_gone():
		return false
	var name := str(b["name"])
	var old: Dictionary = _buffs.get(name, {})
	_buffs[name] = {
		"left": maxf(float(b["time"]), float(old.get("left", 0.0))),
		"total": maxf(float(b["time"]), float(old.get("total", 0.0))),
		"stats": b["stats"], "armor": bool(b.get("armor", false)), "source": source,
	}
	_on_buffs_changed()
	return true

## 增益的时间往下走, 到点的去掉。每帧都走(顿帧 / 受击里也走)
func _tick_buffs(delta: float) -> void:
	if _buffs.is_empty():
		return
	var expired := false
	for name in _buffs:
		_buffs[name]["left"] = float(_buffs[name]["left"]) - delta
		expired = expired or float(_buffs[name]["left"]) <= 0.0
	if not expired:
		return
	for name in _buffs.keys():
		if float(_buffs[name]["left"]) <= 0.0:
			_buffs.erase(name)
	_on_buffs_changed()

## 身上增益的属性合计: 键 -> 数值(和减益 / 人物的增益是同一套键, 见 ItemDB.STAT_INFO)
func buff_stats() -> Dictionary:
	var totals := {}
	for b in _buffs.values():
		for key in b["stats"]:
			totals[key] = float(totals.get(key, 0.0)) + float(b["stats"][key])
	return totals

## 身上挂没挂着叫这个名字的增益
func has_buff(name: String) -> bool:
	return _buffs.has(name)

## 这个增益还剩几秒(没有的是 0)
func buff_left(name: String) -> float:
	return float((_buffs[name] as Dictionary).get("left", 0.0)) if _buffs.has(name) else 0.0

## 身上的增益变了(上了 / 到点了 / 死了清掉): 有没有带霸体的重认, 能力重算
func _on_buffs_changed() -> void:
	_buff_armor = false
	for b in _buffs.values():
		if bool(b["armor"]):
			_buff_armor = true
	_refresh_stats()

## 增益里带了 armor 的, 这段时间霸体(人物 buff 的 armor 一样, 见 Player.has_super_armor)
func has_super_armor() -> bool:
	return super() or _buff_armor

## 身上的状态多出增益那一截(排在减益后面; 头顶的状态图标 / 悬停时写的那一列字都读它, 见 MonsterTag)
func statuses() -> Array[Dictionary]:
	var result := super()
	for name in _buffs:
		var b: Dictionary = _buffs[name]
		result.append({"name": str(name), "color": BUFF_COLOR, "left": float(b["left"]), "total": float(b["total"]), "control": false})
	return result

## 同一个房间里、同队的、活着的怪(召唤物 / 小弟也看队伍), 不含自己; 正在消失的不算
func _teammates() -> Array[Monster]:
	var result: Array[Monster] = []
	if battle == null:
		return result
	for e in battle.entities:
		var m := e as Monster
		if m == null or m == self or m.team != team or m.arena != arena or m.is_dead() or m.is_gone():
			continue
		result.append(m)
	return result

## 怪物表里写了对哪几种异常状态绝对免疫(immune); 召唤物也是怪物表里的一种, 一样看
func is_immune_to(kind: String) -> bool:
	return def != null and def.immune.has(kind)

## 画面是 Spine 还是精灵图看怪物表(见 MonsterDef.spine; Entity 进场景树的时候问)
func _spine_spec() -> Dictionary:
	return def.spine if def != null else {}

## 画面是不是一张图看怪物表(见 MonsterDef.picture; 没有 Spine 的时候 Entity 进场景树时问)
func _picture_spec() -> Dictionary:
	return def.picture if def != null else {}

func _ready() -> void:
	super()
	# 头顶的等级 / 名字 / 生命条是自己画的, 所以不在场景里(场景里只有画面); 被打中之后显示一会儿(召唤物没有)
	tag = _make_tag()
	if tag != null:
		add_child(tag)
	hit_taken.connect(_on_hit_taken)
	# 对方(人物这一边)放了技能: 触发条件里写了 foe_cast 的招听它(任务 73)。这个节点没了连接自己断
	if battle != null and not battle.foe_skill_cast.is_connected(_on_foe_cast):
		battle.foe_skill_cast.connect(_on_foe_cast)

## 每个物理帧: 自己的钟走一步, 身上增益的时间往下走(顿帧 / 受击里也走), 再走 Entity 的; 最后看一眼不带事件的触发条件有没有"从不满足变成满足"(写了 chance 的在这一刻掷)
func _physics_process(delta: float) -> void:
	_clock += delta
	_tick_buffs(delta)
	super(delta)
	_roll_triggers()

## 头顶的信息: 普通怪有一个, 召唤物没有(返回 null)
func _make_tag() -> MonsterTag:
	var t := MonsterTag.new()
	t.z_index = TAG_Z_INDEX
	return t

## 挨了一下(人物这一边打的才算, 陷阱 / 自己这边的不发 hit_taken): 记下挨打的时刻——触发条件里写了 on_hit 的招在这之后的一段窗口里出得了(反击, 任务 73)
func _on_hit_taken(_target: Entity, attacker: Entity, _hitbox: Hitbox) -> void:
	if tag != null:
		tag.poke()
	if attacker.team != team:
		_hit_at = _clock
		_note_event("on_hit")

## 对方放了一个技能(人物的 skill_cast, 见 BattleSpace.foe_skill_cast): 记下时刻——写了 foe_cast 的招在这之后的一段窗口里出得了(任务 73)
func _on_foe_cast(caster: Entity) -> void:
	if caster.team != team:
		_cast_at = _clock
		_note_event("foe_cast")

## 一次事件来了(挨了一下 / 对方放了技能): 触发条件里写了这一条、又写了 chance 的技能, 每一次事件掷一次几率(窗口按"距这一次事件多久"看, 见 _trigger_met)
func _note_event(key: String) -> void:
	for i in skills.size():
		var t: MonsterDef.Trigger = def.skills[i].trigger
		if t == null or t.chance >= 100.0 or float(t.get(key)) <= 0.0:
			continue
		_lucky[i] = 1 if randf() * 100.0 < t.chance else 0

## 每帧看一眼不带事件的触发条件(狂暴 / 追打 / 同队缺血那种): 写了 chance 的, 条件从不满足变成满足的那一刻掷一次, 一直满足着不重复掷
func _roll_triggers() -> void:
	var foe := _foe()
	for i in skills.size():
		var t: MonsterDef.Trigger = def.skills[i].trigger
		if t == null or t.by_event() or t.chance >= 100.0:
			continue
		var met := _state_met(t, foe)
		if met and not bool(_was_on[i]):
			_lucky[i] = 1 if randf() * 100.0 < t.chance else 0
		_was_on[i] = 1 if met else 0

## 触发条件里跟事件无关的那几条现在满足没: 自己的生命 / 同队里有没有谁缺血、目标在不在空中 / 倒没倒在地上。没写的几条不看
func _state_met(t: MonsterDef.Trigger, foe: Entity) -> bool:
	if t.hp_below < 100.0 and float(hp) * 100.0 >= float(max_hp) * t.hp_below:
		return false
	if t.ally_hp_below < 100.0 and not _ally_hurt(t.ally_hp_below):
		return false
	if foe != null:
		if t.foe_airborne and not foe.is_airborne():
			return false
		if t.foe_down and foe.state != State.DOWN:
			return false
	return true

## 自己或者同一个房间里的同队实体里, 有没有一只的生命低于百分之几
func _ally_hurt(pct: float) -> bool:
	if float(hp) * 100.0 < float(max_hp) * pct:
		return true
	for m in _teammates():
		if float(m.hp) * 100.0 < float(m.max_hp) * pct:
			return true
	return false

## 技能 i 的触发条件现在满足没(没写 trigger 的恒满足; 出招条件之外的另一道门, 见 _pick_move)。
## 写了的几条要同时满足: 跟事件无关的那几条看现在(_state_met); on_hit / foe_cast 看距上一次事件过了多久(窗口内才算);
## 写了 chance 的还要那一次掷过了(带事件的每来一次事件掷一次, 见 _note_event; 不带的在条件从不满足变成满足的那一刻掷一次, 见 _roll_triggers)。
## 没给目标(离线查 _pick_move 的距离)时, 跟目标有关的那几条不算
func _trigger_met(i: int, foe: Entity) -> bool:
	var t: MonsterDef.Trigger = def.skills[i].trigger
	if t == null:
		return true
	if not _state_met(t, foe):
		return false
	if t.on_hit > 0.0 and _clock - _hit_at > t.on_hit:
		return false
	if t.foe_cast > 0.0 and _clock - _cast_at > t.foe_cast:
		return false
	return t.chance >= 100.0 or bool(_lucky[i])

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

## 它现在追谁: 普通的怪追人物。召唤物换成最近的怪(Summon)。没有目标返回 null
func _foe() -> Entity:
	return get_tree().get_first_node_in_group("player") as Entity

## 没有目标(或者离得太远)的时候做什么: 普通的怪随机游走, 召唤物跟着人物(Summon)
func _idle_about(delta: float) -> void:
	_wander(delta)

func _tick_behavior(delta: float) -> void:
	_cooldown -= delta
	for i in _skill_cooldowns.size():
		if _skill_cooldowns[i] > 0.0:
			_skill_cooldowns[i] -= delta
	if not ai_enabled:
		velocity = Vector2.ZERO
		_set_state_if_changed(State.IDLE)
		return

	var foe := _foe()
	var chasing := foe != null and not foe.is_dead()

	# 被地形挡住(想动却没动)时先换个方向绕一下
	var moved := global_position - _last_pos
	_last_pos = global_position
	if velocity.length() > 1.0 and moved.length() < 0.05:
		_stuck += delta
	else:
		_stuck = 0.0
	if _stuck > 0.3 and _sidestep_timer <= 0.0:
		_stuck = 0.0
		var away := signf(global_position.x - foe.global_position.x) if chasing else (1.0 if randf() < 0.5 else -1.0)
		_sidestep = Vector2(away, 1.0 if randf() < 0.5 else -1.0).normalized()
		_sidestep_timer = 0.6
	if _sidestep_timer > 0.0:
		_sidestep_timer -= delta
		velocity = _sidestep * move_speed
		_apply_velocity()
		return

	if not chasing:
		_idle_about(delta)
		_apply_velocity()
		return

	var to_foe := foe.global_position - global_position
	var dist_x := absf(to_foe.x)
	if dist_x > aggro_range:
		_idle_about(delta)
		_apply_velocity()
		return

	# 站位: 走到离目标 hold 这么远就停下(下面第一条: 没有招够得着的除外)。普通怪是攻击距离的 7 成半(实体之间不卡位, 站太近了堆在一起), 远程怪是 keep_distance
	var hold := keep_distance if keep_distance > 0.0 else attack_range * 0.75
	var aligned := _depth_reaches(foe)
	# 出招不先问"纵深对没对上": 打人的招够不够得着按每一招自己看(_pick_move 里的 _move_reaches, 横向和纵深都在里头);
	# 不打人的招(召小弟 / 增益, 任务 72 / 73)站在哪儿都出得了——狂暴 / 反击那种不该因为它还没凑到人物的纵深就憋着(任务 73)
	if _use_move(foe):
		return
	var want := Vector2.ZERO
	if aligned:
		# 够近了(进了 hold), 可是没有一招够得着它的受击圆(招短、attack_range 配得长): 接着走近, 别站在那儿干等
		if dist_x > hold or not _any_move_reaches(foe):
			want.x = signf(to_foe.x)
		elif keep_distance > 0.0 and dist_x < keep_distance * KEEP_AWAY:
			want.x = -signf(to_foe.x)   # 远程怪被逼得太近: 往后拉开
	else:
		want.y = signf(to_foe.y)          # 先在纵深上凑近: 走到自己的招够得着目标的受击圆为止
		if dist_x > hold:
			want.x = signf(to_foe.x)
	velocity = want.normalized() * move_speed if want != Vector2.ZERO else Vector2.ZERO
	_apply_velocity()
	if keep_distance > 0.0:
		facing = 1 if to_foe.x >= 0.0 else -1   # 远程怪退着走的时候也朝着目标

## 目标的受击圆在不在自己的招的纵深范围里(任务 64, "和目标同不同格"的换代): 普攻 / 技能里有一招的地上的范围在纵深上够得着它就是。
## 只看纵深——横向够不够得到, 走近了再说(见 _pick_move)。
## 按打人的那几招看: 只有召小弟的段的招不打人、不参与(_blow_of 是 null 的跳过)——不然混着召小弟的怪永远算对着了, 不会去凑人物的纵深(任务 72)。
## 什么招都没有的怪看自己站没站进它的受击圆; 只会召小弟的怪不打人, 站在哪儿都算对着(它用不着追人物的纵深)
func _depth_reaches(foe: Entity) -> bool:
	var gap := foe.global_position.y - global_position.y
	var r := foe.circle_radius()
	var has_blow := false
	for move in [attack] + skills:
		if move == null:
			continue
		var blow := _blow_of(move)
		if blow == null:
			continue
		has_blow = true
		if blow.ground_area().depth_reaches(gap, r):
			return true
	if attack == null and skills.is_empty():
		return absf(gap) <= r
	return not has_blow

## 这一招里打人的那一段(近身判定 / 飞行物 / 持续区域里排最前面的那段): 够不够得着人物按它看。
## 只有召小弟的段(kind = summon, 任务 72)/ 增益段的(kind = buff, 任务 73)的招是 null——那种招不打人, 站在哪儿都出得了
static func _blow_of(move: AttackDef) -> AttackDef:
	for seg: AttackDef in [move] + move.segments:
		if seg.kind != AttackDef.Kind.SUMMON and seg.kind != AttackDef.Kind.BUFF:
			return seg
	return null

## 这一招现在够不够得着 foe(给了目标才问, 出招条件的一半): 近身判定是放在自己脚底上的一块, 出手的那一刻够不着就是够不着——
## 所以横向和纵深一起看(地上的范围碰没碰到它的受击圆, 朝向按"朝着它"); 飞行物 / 持续区域放出去之后还在飞 / 开在前面,
## 横向够不够由它们自己的 range 管, 这里只看纵深(_depth_reaches 的同一条)。只有召小弟 / 增益段的招不打人, 算够得着(距离只看技能自己的 range)
func _move_reaches(move: AttackDef, foe: Entity) -> bool:
	var blow := _blow_of(move)
	if blow == null:
		return true
	if blow.kind == AttackDef.Kind.MELEE:
		var dir := 1 if foe.global_position.x >= global_position.x else -1
		return blow.ground_area().meets_circle(global_position, dir, foe.global_position, foe.circle_radius())
	return blow.ground_area().depth_reaches(foe.global_position.y - global_position.y, foe.circle_radius())

## 自己有没有哪一招(不看冷却)现在够得着 foe 的受击圆。什么招都没有的怪算够得着(站进它的受击圆就行了, 同 _depth_reaches)
func _any_move_reaches(foe: Entity) -> bool:
	if attack != null and _move_reaches(attack, foe):
		return true
	for s in skills:
		if _move_reaches(s, foe):
			return true
	return attack == null and skills.is_empty()

## 出招: 在能出的招里抽一个(_pick_move), 朝着目标出。返回出没出(没有能出的招 = false, 接着走位)。
## attack_cooldown 是两次出手之间的间隔, 普攻和技能都算; 技能另有自己的冷却。冷却都从出招算起、加上动作的时长
## (出招的过程中 _tick_behavior 不跑, 冷却不走); 这一招有读条(AttackDef.cast_time, 任务 70)的读条那一段时间也算在里头。
## 出的是技能就报 monster_skill: 头顶飘技能名; 读条的招在读条开始的那一刻就报(精英 / Boss 的施法条也从这时挂出来)
func _use_move(foe: Entity) -> bool:
	var pick := _pick_move(absf(foe.global_position.x - global_position.x), foe)
	if pick == NO_MOVE:
		return false
	var move := _timed(attack if pick == BASIC else skills[pick])
	facing = 1 if foe.global_position.x >= global_position.x else -1
	if not start_attack(move):
		return false
	if move.cast_time > 0.0 and pick != BASIC:
		_cast_move = move   # 读条的招: 施法条靠这一对写技能的名字(见 casting_skill)
		_cast_skill = def.skills[pick]
	_cooldown = attack_cooldown + move.duration + move.cast_time
	if pick != BASIC:
		_skill_cooldowns[pick] = def.skills[pick].cooldown + move.duration + move.cast_time
		if battle != null:
			battle.monster_skill.emit(self, def.skills[pick])   # 出的是技能: 界面在它头顶报技能名
	return true

## _use_move 出的读条的招和它是哪个技能(按攻速压过的一份和表里那一招不是同一个对象, 所以记下来)
var _cast_move: AttackDef = null
var _cast_skill: MonsterDef.Skill = null

## 这一招现在读条的时候顶上该写的技能(怪物表 skills 里的那一个), HUD 的施法条拿它写技能的名字。
## _use_move 出的招有记; 别的地方直接 start_attack 的, 看手上的这一招是不是表里的哪个技能。出的是普攻、没在读条 = null
func casting_skill() -> MonsterDef.Skill:
	if not is_casting() or attack_def == null:
		return null
	if attack_def == _cast_move and _cast_skill != null:
		return _cast_skill
	for i in skills.size():
		if skills[i] == attack_def:
			return def.skills[i]
	return null

## 按这一只现在的攻速把一招的时间轴压一遍(同 Player._timed): 每一段的时长、判定的起止都除以攻速, 前冲速度乘攻速(冲的距离不变),
## 读条时间也除以攻速(中了霜冻读得慢, 任务 70), 动画按攻速播(AttackDef.speed)。攻速是 1 的时候就是原来那一份; 压过的是自己复制的一份, 不碰 MonsterDB 里那一招
func _timed(move: AttackDef) -> AttackDef:
	if is_equal_approx(attack_speed, 1.0):
		return move
	var def := move.copy_all()
	_compress(def)
	for seg in def.segments:
		_compress(seg)
	return def

func _compress(def: AttackDef) -> void:
	def.duration = def.duration / attack_speed
	def.active_from = def.active_from / attack_speed
	def.active_to = def.active_to / attack_speed
	def.cancel_from = def.cancel_from / attack_speed
	def.cast_time = def.cast_time / attack_speed
	def.lunge = def.lunge * attack_speed
	def.speed = attack_speed

## 现在出哪一招(和 DNF 的怪物一样, 按冷却和距离决定): 目标在横向 dist_x 处。能出的招 = 冷却好了、距离合适、触发条件满足(任务 73)、放了有效果的招里,
## 普攻(权重 1, 距离 0 ~ attack_range)和每个技能(自己的冷却和 range, 见 MonsterDef.Skill)按权重抽一个。
## 两次出手之间的间隔(_cooldown)没到的时候, 普攻和普通的招都不出; 触发条件满足、又写了 priority 的招(不写就是)不等它——
## 也不和别的抽签: 有这样的就只在它们里头按权重抽(反击 / 狂暴那种"条件一到马上出", 任务 73)。
## 给了 foe 的, 打人的招还要现在够得着它的受击圆(_move_reaches: 近身的横向和纵深都看, 飞行物 / 持续区域只看纵深); 不给 foe 只看横向(离线查用, 跟目标有关的触发条件也不看)
## 一个都出不了返回 NO_MOVE; 出普攻返回 BASIC; 不然返回 skills 里的序号
func _pick_move(dist_x: float, foe: Entity = null) -> int:
	var pool: Array[int] = []   # 间隔到了才出的: 普攻 + 普通的招(和没写 priority 的触发的招)
	var hot: Array[int] = []    # 触发条件满足了、写了 priority 的招: 先出
	if _cooldown <= 0.0 and attack != null and dist_x <= attack_range and (foe == null or _move_reaches(attack, foe)):
		pool.append(BASIC)
	for i in skills.size():
		var s: MonsterDef.Skill = def.skills[i]
		if _skill_cooldowns[i] > 0.0 or dist_x < s.range.x or dist_x > s.range.y:
			continue
		if foe != null and not _move_reaches(skills[i], foe):
			continue
		if not _trigger_met(i, foe) or not _worth_it(skills[i]):
			continue
		if s.trigger != null and s.trigger.priority:
			hot.append(i)
			if _cooldown > 0.0:
				continue
		if _cooldown > 0.0:
			continue
		pool.append(i)
	return _weighted_pick(hot if not hot.is_empty() else pool)

## 在 pool(普攻 BASIC / 技能的序号)里按权重抽一个; 空的是 NO_MOVE。(不叫 _draw: 那是 CanvasItem 画画的那一个, 签名对不上是解析错)
func _weighted_pick(pool: Array[int]) -> int:
	if pool.is_empty():
		return NO_MOVE
	var total := 0.0
	for i in pool:
		total += 1.0 if i == BASIC else def.skills[i].weight
	var roll := randf() * total
	for i in pool:
		roll -= 1.0 if i == BASIC else def.skills[i].weight
		if roll <= 0.0:
			return i
	return pool[pool.size() - 1]

## 这一招现在放了有没有效果(出招条件的另一道门, 任务 73): 带打人的段(近身判定 / 飞行物 / 持续区域)或者召小弟的段的照旧算有——
## 只带增益段的招(给自己 / 同队上增益、回血)要看范围里有没有目标回得了血、或者身上还没有这个增益(带着的不再刷新, 到时间没了才再上)。怪物不白放
func _worth_it(move: AttackDef) -> bool:
	for seg: AttackDef in [move] + move.segments:
		if seg.kind != AttackDef.Kind.BUFF:
			return true
	for seg: AttackDef in [move] + move.segments:
		for m in _support_targets(seg):
			if _support_works(seg, m):
				return true
	return false

## 增益段 seg 放在 m 身上有没有效果: 回得了血(没满血), 或者这个增益 m 身上还没有
func _support_works(seg: AttackDef, m: Monster) -> bool:
	if seg.heal > 0.0 and m.hp < m.max_hp:
		return true
	return not seg.buff.is_empty() and not m.has_buff(str(seg.buff["name"]))

## 增益段 seg 的目标: 只给自己的就是自己; allies 的是自己 + 脚底的受击圆落在它周围那个地上的椭圆里的同队实体
func _support_targets(seg: AttackDef) -> Array[Monster]:
	var result: Array[Monster] = [self]
	if not seg.buff_allies:
		return result
	var area := HitArea.ellipse(0.0, 0.0, seg.buff_radius.x, seg.buff_radius.y)
	for m in _teammates():
		if area.meets_circle(global_position, 1, m.global_position, m.circle_radius()):
			result.append(m)
	return result

func _apply_velocity() -> void:
	if is_rooted():
		velocity = Vector2.ZERO   # 束缚(和 DNF 一样): 走不了, 照样能出手(出招在 _use_move 里, 不看速度)
	if absf(velocity.x) > 1.0:
		facing = 1 if velocity.x > 0.0 else -1
	_set_state_if_changed(State.MOVE if velocity != Vector2.ZERO else State.IDLE)

## 死的时候: 掷掉落、给经验, 进入死亡状态。没有掉落表 / 什么都不掉就什么都不出。
## 经验 = 怪物表里自己的经验(exp)按怪物等级算, 再按和人物的等级差打折(见 CharacterDB.monster_exp), 给玩家(玩家升级在那边)。
## 经验和掉落率再乘上地牢难度的倍率(见 GameData.DifficultyDef)。
## 金币(和 DNF 一样): 按掉落表的金币规则和自己的等级掷一堆(见 DropDB.roll_gold), 精英 / Boss 乘身份的倍率、难度再乘它的 gold;
## 撒在地上走过去自动捡(见 GroundGold)。召唤物什么都不留(Summon 把 _drop_rewards 换成空的)。
## 它召的小弟里不留下的先跟着消失(_dismiss_underlings, 任务 72): 发 died 之前就办, 那一刻数这个房间还剩几只怪就是对的
func die() -> void:
	if is_dead():
		return
	_buffs.clear()   # 死了身上的增益也不要了(同减益; 头顶的状态 / 霸体跟着没了)
	_buff_armor = false
	_dismiss_underlings()
	_drop_rewards()
	super()

# ---------------------------------------------------------------- 小弟(任务 72)
## 正在消失(召出来的那两种——召唤物 / 小弟——到了时间 / 主人没了, 见 Summoned.expire): 已经不出手、不算活着的了, 但不是死。
## 刷出来的怪永远是 false
func is_gone() -> bool:
	return false

## 一段判定到了时刻(人物和怪物共用的那一份在 Entity._release: 近身判定 / 飞行物 / 持续区域)。怪物的招里 kind 是 summon 的那一段
## 是召小弟: 在自己身边召出一只(Underling.call_), 记进 _underlings。同一个主人同时最多带 summon_max 只这一种小弟——
## 已经带满了这一段就什么都不召(死了一只才补, 不把活着的换掉; 人物的召唤物是超了最早的消失, 见 Player._release)。
## kind 是 buff 的那一段是增益(任务 73): 给目标上增益 / 回血(_support)
func _release(seg: AttackDef) -> void:
	if seg.kind == AttackDef.Kind.BUFF:
		fx_released.emit(self, seg)   # 这一段自己配的特效 / 声音照放(别的段在 Entity._release 里发)
		_support(seg)
		return
	if seg.kind != AttackDef.Kind.SUMMON:
		super(seg)
		return
	var world := get_parent()
	if world == null:
		return
	fx_released.emit(self, seg)   # 召出来的时候放这一段自己配的特效 / 声音(别的段在 Entity._release 里发)
	if underlings_of(seg.monster).size() >= seg.summon_max:
		return
	var u := Underling.call_(world, arena, self, seg)
	if u != null:
		_underlings.append(u)

## 增益段到了时刻(任务 73): 每个目标回 seg.heal 百分比的最大生命(满了的不回, 回了多少发 entity_healed——界面在它头顶报 +N HP)、
## 上 seg.buff 这个增益(Monster.apply_buff: 同名的不叠加、时间取长的; 发 buff_applied——界面飘它的名字)。目标见 _support_targets
func _support(seg: AttackDef) -> void:
	for m in _support_targets(seg):
		if seg.heal > 0.0:
			var restored := m.restore_hp(roundi(seg.heal * float(m.max_hp) / 100.0))
			if restored > 0 and battle != null:
				battle.entity_healed.emit(m, restored, self)
		if not seg.buff.is_empty() and m.apply_buff(seg.buff, self) and battle != null:
			battle.buff_applied.emit(m, seg.buff, self)

## 它现在还带着的小弟(不分哪一种), 按召出来的先后; 正在消失的 / 死了的不算。顺手把 _underlings 里已经没了的清掉
func living_underlings() -> Array[Underling]:
	var living: Array[Underling] = []
	var kept: Array[Underling] = []
	for u in _underlings:
		if not is_instance_valid(u) or u.is_queued_for_deletion():
			continue
		kept.append(u)
		if not u.is_gone() and not u.is_dead():
			living.append(u)
	_underlings = kept
	return living

## 其中某一种的(kind = 怪物表里的 id)
func underlings_of(kind: String) -> Array[Underling]:
	return living_underlings().filter(func(u: Underling) -> bool: return u.kind == kind)

## 它死了: 带着的小弟里招没写 stay 的跟着消失(不算被打死, 什么都不留, 见 Underling.expire); 写了 stay 的留下来, 已经死了的不碰
func _dismiss_underlings() -> void:
	for u in _underlings:
		if is_instance_valid(u) and not u.is_dead() and not u.stay:
			u.expire()

## 死了留下什么(见 die): 掉落、经验、金币
func _drop_rewards() -> void:
	var bonus := 1.0 if difficulty == null else difficulty.drops
	var loot := DropDB.roll(drop_table, level, null, bonus)
	var gold_scale := DropDB.gold_scale(rank) * (1.0 if difficulty == null else difficulty.gold)
	var gold := DropDB.roll_gold(drop_table, level, gold_scale, null, bonus)
	var player := get_tree().get_first_node_in_group("player") as Player if is_inside_tree() else null
	var gained := CharacterDB.monster_exp(exp, level, player.level if player != null else level)
	if difficulty != null:
		gained = roundi(gained * difficulty.exp)
	if not loot.is_empty():
		GroundItem.scatter(get_parent(), arena, global_position, loot)
	if gold > 0:
		GroundGold.scatter(get_parent(), arena, global_position, gold)
	if gained > 0 and player != null:
		player.gain_exp(gained)

func _wander(delta: float) -> void:
	_wander_timer -= delta
	if _wander_timer <= 0.0:
		_wander_timer = randf_range(0.8, 2.2)
		_wander_dir = Vector2.ZERO if randf() < 0.35 else Vector2.from_angle(randf_range(0.0, TAU))
	velocity = _wander_dir * move_speed * wander_speed_scale
