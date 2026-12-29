class_name Monster
extends Entity
## 受击物理跟随怪物实例。死亡、重置和脱离受击时清除，不进入存档。
## Room 传入 hunt_dungeon，HuntDB 据此选择实际怪物掉落和定向猎物。首领位额外按 BossTrophyDB 单独抽专属件，覆盖或禁用掉落表时全部跳过。
## 怪物 AI: 追踪玩家 -> 先在纵深上凑近(走到自己的招够得着玩家的受击圆为止, 见 _depth_reaches) -> 横向靠近 -> 出招(见 _pick_move)。
## 玩家不在附近时随机游走。勇士起，满足条件时改用现有弹道射击环境物件，目标与预警锁在同一点。
##
## 实战前摇由 AttackTell 补足。近身、弹道和场地逐段预告，放出后预告下一拍，使用攻击时钟。
## 出招(和 DNF 的怪物一样, 按冷却和距离决定出哪一招): 普攻(attack)和技能(skills)是同一种东西, 都有各自的冷却和使用的距离;
## 玩家的受击圆在自己的纵深范围里时, 在"冷却好了、横向距离合适"的招里按权重抽一个(_pick_move)。attack_cooldown 是两次出手之间的间隔, 普攻和技能都算。
##
## 地牢配置了难度战术时，MonsterTactics 在追击过程中控制进场等待、同时出招的数量和第一击的错峰。
## 普通与冒险不抢位。勇士起近战可以预告短冲，射手借近战作掩护，贴近后只能有限斜退。王者精英可以号令同伴。
## 玩家方召唤物和未配置战术的怪仍走下列原始规则。
##
## 走位 / 站位(任务 74, 数值在怪物表顶层的 ai 块, 写法见 MonsterDB 的文件头): 追同一个目标(人物 / 最近的敌人)的怪一只一个站位, 不叠在一起——
## 第一个到的照老样子贴着目标的行打; 从第二个起站到目标左右两侧、离目标的行上下几排的位置上(_claim_post), 去的时候先换到那一排再沿着排凑过去
## (和目标拉开纵深再接近, _toward_post), 到了站位够得着就出手(招窄 / 招短够不着的, 出得了手才凑过去, 出完手回站位, _closing)。
## 挑站位: 离目标的行近的一排优先, 离这一侧已经站着的怪太近(纵深上不到 POST_SEPARATION)的算挤、排在不挤的后面(_free_post)。
## 开了包抄的后来的人去人少的一侧——都从一边来的, 后来的一半绕到目标的背后。
## 远程怪(怪物表的 keep_distance)追击的时候和目标保持距离, 被逼得太近就斜着往后退(横向 + 纵深一起让, 见 _tick_behavior / _dodge_dir):
## 纵深只让到自己的招还够得着目标为止, 之后只横向退; 贴到地面的边就只横向退, 被逼到角上顺着墙往另一头让。
## 不走的怪(任务 76, 怪物表自己的 ai.walk = false: 扎在地上的植物那种): 不追、不游走、不占站位、不退, 站在刷出来的地方朝着目标, 有一招够得着才出(见 walks / _tick_behavior)。
## 技能的判定段可以是近身判定 / 飞行物 / 持续区域 / 召小弟(kind), 到了时刻都由 Entity._release 放出去(近身判定放出去之后不动), 和人物的同一套规则;
## 召小弟那一段在 Monster._release 里放(队伍 = 怪的 Underling, 任务 72)。
## 读条(和 DNF 的读条技能一样, 任务 70): 一招写了 cast_time 的先站着读条(不动), 读完动作才开始; 读条期间挨了有受击反应的一下 / 被上了控制类异常状态就断
## (规则在 Entity, 冷却照走)。出的是技能就在读条开始的那一刻报 monster_skill; 精英 / Boss 读条时 HUD 顶上挂一条施法条(hud.gd), 普通怪只有姿势。
##
## 一种怪物是什么样(名字、数值、普攻、技能、掉落表、经验)在怪物表里(data/monsters.json, 见 MonsterDB)。
## 生成怪物用 MonsterDB.spawn(id): 实例化画面用的场景, 再用 apply_def 把表里的数据套上来;
## 场景里只有画面, 不要直接实例化它。死的时候按自己的掉落表掉东西、给出自己的经验(见 die 和 DropDB)。
##
## 额外掉落按怪物定义 id 与房间身份在 DropDB 查询，首领装备按人物职业选，补给按普通怪 / 精英分别掷点。
## 头顶的信息(等级 / 名字 / 生命条)在 MonsterTag 里, 进场景树时挂上去; 身份(rank)决定它怎么画。
##
## 身上的减益(技能打的, 见 Entity.apply_debuff)在这里并进能力: 没有减益的时候各项是 _base 里的值(怪物表里的移速 / 命中 / 回避 / 防御,
## 攻击力 100), 减益的属性减成加在上面(_refresh_stats)。
## 属性抗性 / 异常抗性是怪物表的 res / ailment_resist(apply_def), 减益的 res_* / ailment_resist 加在上面(降抗的减益对怪有用);
## 怪物表的 immune 是对哪几种异常状态绝对免疫(is_immune_to)。中了束缚走不了, 眩晕 / 冰冻 / 睡眠 / 石化动不了, 混乱站着不出招(规则在 Entity)
## 怪物表的 shield 是一直带着的护盾(apply_def 里挂上, 没有时间限制; 规则在 Entity, 任务 54: 每个护盾有一份上限——盾值(对得上的伤害先从盾值里扣)
## 或者挡几下(任务 80, 每一下整个挡下), 可以分成几层, 最后一层用完护盾才碎; 物理护盾 = 霸体 + 吸收物理伤害, 魔法护盾 = 吸收魔法伤害 + 魔法那一下的控制 / 减益无效
## + 魔法的持续伤害不掉血; 盾值是 1 级时的, 进了地牢跟着生命放大, 见 scale_shields, 次数 / 层数不放大)
## 召唤物(Summon)继承这一套: 同一份 AI, 换的是"追谁"(见 _foe / _idle_about), 也不留掉落和经验(_drop_rewards)。
## 怪物这边召出来的小弟(Underling)也是: 一样的追人、一样的按自己那一行给经验和掉落, 多了"主人 / 期限 / 算房间里的怪"(见 Summoned / Underling)。
## 会召小弟的怪(它的招里有 summon 段)把它们记在 _underlings 里: 同时最多带几只、死了带着一起走, 都从这份名单上数。
## 首领是例外，先让 Room 在 died 时逐只击杀同房敌人，再遣散未参与结算的小弟。
## 触发条件(任务 73, 怪物表技能的 trigger): 写了的招要条件满足才出得了——自己的生命低于百分之几(狂暴)、同队里有谁缺血、目标在空中 / 倒在地上(追打)、
## 挨了对方一下之后(反击)、对方放了技能之后(无色感应那种)。条件满足又写了 priority(不写就是)的先出: 不和普攻 / 别的招抽签, 也不等两次出手之间的间隔(见 _pick_move)。
## 挨打的时刻记在 _hit_at、对方放技能的时刻记在 _cast_at(听 BattleSpace.foe_skill_cast), 都按自己的一只钟(_clock)算; 写了 chance 的按机会掷一次(见 _note_event / _roll_triggers)
## 增益段(kind = buff, 任务 73): 到了时刻给自己 / 周围的同队上增益(Monster._buffs, 属性并进 _refresh_stats)、回血(见 _release / _support)。
## 增益还能带护盾(buff 里的 shield, 任务 81): 跟着增益的时间挂到目标身上(见 _support), 盾值进了地牢跟着生命放大(见 scale_shields)
## 没有效果的(范围里没人回得了血、身上都带着这个增益了 / 增益带的护盾都还是满的)这一招不出(见 _worth_it)
## 技能等级(任务 73): 写成了对的数值按等级算出来——一招写了 level 的用它, 没写按怪物的等级(Room.scale_monster 调 scale_level)

## 身份: 普通怪 / 精英 / Boss。不写在怪物表里, 由刷出它的房间定(Room._populate):
## 精英房里刷出来的都是精英, Boss 房里排最前面的那只是 Boss, 别的都是普通怪。
## 精英 / Boss 头顶的条更大、一直显示, 在 HUD 上还有一条大血条(hud.gd)
enum Rank { NORMAL, ELITE, BOSS }

## _pick_move 的返回值: 没有能出的招 / 出普攻(>= 0 是 skills 里的第几个技能)
const NO_MOVE := -2
const BASIC := -1
## 远程怪被逼到 keep_distance 的这么多倍以内就往后退(站在 0.6 ~ 1 倍之间不动, 免得一来一回地抖)
const KEEP_AWAY := 0.6

## 站位(任务 74): 没占站位 / 占了"目标的行"那一个(第一个追上来的, 照老样子贴着目标的行打)。偏掉的站位从 1 起编号, 在哪儿见 post_offset
const NO_POST := -1
const ON_ROW := 0
## 去站位的时候离站位点不到这么多像素(横 / 纵深各算各的)算走到了
const POST_SLACK := 2.0
## 站位离这一侧已经站着的怪(纵深上)不到这么多像素就算挤(见 _free_post): 贴着目标那一行的怪多半停在离目标的行 60 上下(它的招够得着就不往前凑了),
## 和头一排同一边的站位(离目标的行 row_gap = 56)只差几像素——这种站位排在不挤的后面, 这一侧实在没有别的了才给它
const POST_SEPARATION := 40.0
## 贴着目标那一行的怪离目标的行最多停这么远(它往目标的行凑, 招够得着就不往前凑了: 普通的招纵深是一格 +-32, 人物的受击圆 32)。算别人挤不挤的时候
## 还在路上的那种按这个算, 不按它此刻站的地方(见 _post_depth)
const LINE_REACH := 64.0

## 头顶的信息画在别的实体 / 摆设的上面, 但在特效(FX 层, 见 main.tscn)的下面
const TAG_Z_INDEX := 5

## 怪物表里的那一种怪(apply_def 套上来)
var def: MonsterDef = null
var rank := Rank.NORMAL
var motion := HitPhysics.new()
## 头顶的等级 / 名字 / 生命条
var tag: MonsterTag = null
## 普攻; null = 这种怪没有普攻(只靠技能打架, 两个都没有 = 不会攻击)
var attack: AttackDef = null
## 技能的动作和判定: 每只怪自己的一份(进了地牢按难度改伤害, 见 scale_damage), 和 def.skills 一一对应;
## 冷却 / 使用距离 / 权重 / 名字看 def.skills[i]。没有技能的怪是空的
var skills: Array[AttackDef] = []
## 普攻出的条件之一: 目标的横向距离不超过它(另外还要招够得着目标的受击圆, 见 _pick_move / _move_reaches); 站位的横向距离按它的 7 成半算。
## 怪物表里写了 attack_range 用写的, 不写的按自己最长的那一招算(MonsterDB._longest_reach, 任务 75)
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
var hunt_dungeon := ""
## 非空时由地牢统一给清房经验。本体和随从不再给单怪经验，装备按身份调整。
var room_rewards: Dictionary = {}
## 1 级时的经验(怪物表的 exp); 0 = 不给经验。按怪物等级涨、按等级差打折见 CharacterDB.monster_exp
var exp := 0

## 等级: 决定掉什么等级的装备(见 DropDB)、给多少经验(见 CharacterDB.monster_exp)。由 Room 按地牢这一档难度下的等级设置
var level := 1
## 所在地牢的难度: 死的时候经验和掉落率乘它给的倍率。由 Room 设置; null = 不加
var difficulty: GameData.DifficultyDef = null:
	set(value):
		difficulty = value
		tactics = MonsterTactics.new(self, value.tactics) if team == Team.MONSTER and value != null and not value.tactics.is_empty() else null

var tactics: MonsterTactics

func _draw() -> void:
	if tactics != null:
		tactics.draw_warning()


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
## 占着的站位(任务 74): NO_POST = 没占, ON_ROW = 目标的行, >= 1 = 偏掉的站位(见 post_offset)。追着目标的时候才有(_update_post), 不追了就让出来
var _post := NO_POST
## 这个站位是对着谁占的(换了追的目标——召唤物 / 小弟找的是最近的敌人——原来的站位就不算了, 见 _update_post)
var _post_foe: Entity = null
## 这个站位走到过没有(任务 74): 走到过之后人物朝它走过来 / 从它身边跑过去了, 近身的怪不往后退到站位上去(见 _toward_post); 占新站位的时候清掉
var _post_reached := false
## 占着偏掉的站位、正在往目标的行上凑(任务 74): 站到站位上了、出得了手, 却没有一招够得着(招窄 / 招短), 就离开站位按老规矩凑过去, 一直凑到出得了手;
## 出完手(冷却来了)或者有一招够得着了就结束, 回站位上去(见 _tick_behavior)。不记着这一条的话, 凑过去的头一步还没走完, 下一帧"回站位"又把它拉回去, 一来一回地抖;
## 让站位 / 重新占的时候一起清掉(见 _drop_post / _claim_post)
var _closing := false
## 远程怪往后退的时候往纵深哪边让(任务 74): -1 上 / 1 下, 退开的头一帧挑定、一段退让里不变(见 _dodge_dir); 0 = 还没挑过。_backing = 上一帧正在退
var _dodge := 0
var _backing := false
## 这一段退让里已经被逼进角落了(纵深让不了、横向也被墙挡住, 正顺着墙往另一头让, 见 _dodge_dir)。记下来, 退完这一段才清:
## 包围盒一帧宽一帧窄(占位精灵图的动画会压扁 / 弹起), 贴着墙的那一步走出去之后"横向被挡住"下一帧可能又不成立了, 不记的话它在角落里一步上一笔地下, 原地踏步
var _cornered := false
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

## 单只怪物自己的韧性。脱战清空已削的格数，破韧后交给减益计时，不允许补刀刷新处决时间。
## 观察本次实际削掉的韧性，不累计超过上限的部分。只有成功施加破韧才算击破。
signal poise_eroded(amount: int, broken: bool)
var _wear := 0
var _wear_until := 0.0
var _wear_source: Player
var poise_limit := 0
## 每只敌人单独保留首领装备接招机会，给 MonsterTag 和战斗共用。
var gear_window := {}

func poise_lost() -> int:
	return _wear if _clock < _wear_until and is_instance_valid(_wear_source) else 0

func break_left() -> float:
	return debuffs.get(SkillDB.Axe.MARK, {}).get("left", 0.0)

func erode_poise(source: Player, move: AttackDef, extra := 0) -> void:
	var axe := source.axe_rules()
	if axe == null or move.poise <= 0 or is_dead() or break_left() > 0.0 or team == source.team:
		return
	poise_limit = axe.limits[rank]
	var before := poise_lost() if _wear_source == source else 0
	_wear = before + move.poise + extra
	var spent := mini(_wear,poise_limit)-before
	_wear_source = source
	_wear_until = _clock + axe.reset
	if _wear < poise_limit:
		source.note_poise_hit(move, false)
		poise_eroded.emit(spent,false)
		return
	_wear = 0
	if not apply_debuff({"name": SkillDB.Axe.MARK, "time": axe.window, "stats": {}}, source):
		return
	source.note_poise_hit(move, true)
	poise_eroded.emit(spent,true)
	# 只延长已经产生的地面硬直，首领、霸体、浮空和倒地仍服从各自的受击规则。
	if rank != Rank.BOSS and state == State.HURT and not motion.guarded and not has_super_armor() and not is_airborne():
		hurt_timer = maxf(hurt_timer, axe.stagger)
		knockback = Vector2.ZERO

func reset(pos: Vector2) -> void:
	if battle != null:
		for e in battle.entities:
			if e is Player:
				e.counter.windows.erase(self)
	motion.clear()
	super(pos)
	_wear_source = null
	_wear = 0
	poise_limit = 0
	gear_window = {}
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
		gain_shield_spec(s, SHIELD_FOREVER)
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
		"ailment_resist": def.ailment_resist, "crit": def.crit, "mcrit": def.crit, "crit_dmg": def.crit_damage, "crit_resist": def.crit_resist,
		"dmg_reduce": def.damage_reduction}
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
## 不跟着放大, 高级地牢里那点盾值等于没有。动作数据 / 盾值都是这一只自己的(见 apply_def), 不碰怪物表。
## 按次数的盾(任务 80)没有盾值, 不动: 挡几下就是几下
func scale_shields(k: float) -> void:
	for kind in shields:
		var s: Dictionary = shields[kind]
		if s.has("amount"):
			s["amount"] = maxi(1, roundi(float(int(s["amount"])) * k))
			s["amount_total"] = maxi(1, roundi(float(int(s["amount_total"])) * k))
	# 招里增益段带的护盾(任务 81)也一样放大
	for move: AttackDef in [attack] + skills:
		if move != null:
			move.scale_shields(k)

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
## 人物的霜冻打到怪身上, 怪出招就慢下来(见 _timed)。
## 伤害减免(任务 79)= 怪物表的 dmg_reduce + 减益 / 增益 / 减速类异常状态的 dmg_reduce(可以是负的 = 受到的伤害增加); 暴击伤害 / 暴击抗性同理(任务 78)
func _refresh_stats() -> void:
	if _base.is_empty():
		return
	var s := debuff_stats()
	var gains := buff_stats()
	for key in gains:
		s[key] = float(s.get(key, 0.0)) + float(gains[key])
	var ailment := ailment_stats()
	for key in ailment:
		s[key] = float(s.get(key, 0.0)) + float(ailment[key])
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
	# 暴击伤害的加成 / 暴击抗性(任务 78): 怪物表的 + 减益 / 增益 / 减速类异常状态的合计(暴击伤害 = 配置的基数 + 这个加成, 见 Entity.crit_multiplier;
	# 抗性在掷暴击的地方扣, 见 BattleSpace._resolve)。召唤物的 crit_dmg 是照抄人物的(Summon.inherit 记在 _base 里)
	crit_damage = float(_base.get("crit_dmg", 0.0)) + float(s.get("crit_dmg", 0.0))
	crit_resist = float(_base.get("crit_resist", 0.0)) + float(s.get("crit_resist", 0.0))
	# 伤害减免(任务 79): 怪物表的 + 减益 / 增益 / 减速类异常状态的合计, 可以是负的(受到的伤害增加); 上限在 Entity.taken_scale 里夹。
	# 召唤物不照抄人物的(和暴击抗性一样): 它是自己怪物表那一行的 + 身上的减益 / 增益
	damage_reduction = float(_base.get("dmg_reduce", 0.0)) + float(s.get("dmg_reduce", 0.0))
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
		"shield": b.get("shield", []),   # 它带的护盾(任务 81): 增益到点的时候按还挂着的重摆(见 _tick_buffs)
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
	# 到点的增益里带着护盾的(任务 81): 增益没了它挂的那一份跟着没, 身上同一种的护盾按还挂着的别的增益重摆(见 Entity._rebuild_buff_shields)——先把种类记下来
	var gone: Array = []
	for b: Dictionary in _buffs.values():
		if float(b["left"]) > 0.0:
			continue
		for s: CharacterDB.ShieldSpec in b.get("shield", []):
			if not gone.has(s.kind):
				gone.append(s.kind)
	for name in _buffs.keys():
		if float(_buffs[name]["left"]) <= 0.0:
			_buffs.erase(name)
	for kind in gone:
		_rebuild_buff_shields(kind, _buffs)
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

## 混乱着站着不动、不出招(任务 83, 和 DNF 的怪物一样; 人物中了是方向颠倒, 见 Entity._confused_still)
func _confused_still() -> bool:
	return is_confused()

## 画面是 Spine 还是精灵图看怪物表(见 MonsterDef.spine; Entity 进场景树的时候问)
func _spine_spec() -> Dictionary:
	return def.spine if def != null else {}

## 画面是不是一张图看怪物表(见 MonsterDef.picture; 没有 Spine 的时候 Entity 进场景树时问)
func _picture_spec() -> Dictionary:
	return def.picture if def != null else {}

var illustration: Dictionary = {}

func _ready() -> void:
	super()
	if _show_still(illustration):
		display_name = illustration.get("name", display_name)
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
	if tactics != null:
		tactics.tick()
	super(delta)
	motion.advance(self, delta)
	if tactics != null and is_instance_valid(tactics.rite):
		tactics.rite.advance()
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
		_drop_post()   # AI 关着的(测试 / 截图里摆着不动的)不占站位
		_set_state_if_changed(State.IDLE)
		return

	var foe := _foe()
	var chasing := foe != null and not foe.is_dead()
	if tactics != null:
		tactics.observe(foe if chasing else null, delta)
		if chasing and tactics.conduct(foe):
			return
		if chasing and tactics.try_special(foe):
			return
		if chasing and tactics.squad != null and tactics.squad.try_rescue():
			return
	if not walks():
		# 不走的(任务 76, 怪物表自己的 ai.walk = false: 扎在地上的植物那种): 不追、不游走、不占站位、不退。目标在追击范围里就朝着它,
		# 有一招够得着才出(出招的条件同别的怪: 冷却 / 距离 / 招碰得到它的受击圆, 见 _pick_move), 出不了手就站着
		velocity = Vector2.ZERO
		_drop_post()
		if chasing and absf(foe.global_position.x - global_position.x) <= aggro_range:
			if _use_move(foe):
				return
			facing = 1 if foe.global_position.x >= global_position.x else -1
		_apply_velocity()
		return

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
		_drop_post()   # 没有要追的: 站位让出来
		_idle_about(delta)
		_apply_velocity()
		return

	var to_foe := foe.global_position - global_position
	var dist_x := absf(to_foe.x)
	if dist_x > aggro_range:
		_drop_post()   # 出了追击的范围: 站位也让出来, 回头来追的时候重新占
		_idle_about(delta)
		_apply_velocity()
		return

	# 站位: 走到离目标 hold 这么远就停下(下面第一条: 没有招够得着的除外)。普通怪是攻击距离的 7 成半(实体之间不卡位, 站太近了堆在一起), 远程怪是 keep_distance
	var hold := keep_distance if keep_distance > 0.0 else attack_range * 0.75
	if tactics != null and tactics.maneuver(foe, delta):
		return
	_update_post(foe, hold)
	var aligned := _depth_reaches(foe)
	# 出招不先问"纵深对没对上": 打人的招够不够得着按每一招自己看(_pick_move 里的 _move_reaches, 横向和纵深都在里头);
	# 不打人的招(召小弟 / 增益, 任务 72 / 73)站在哪儿都出得了——狂暴 / 反击那种不该因为它还没凑到人物的纵深就憋着(任务 73)
	if _use_move(foe):
		return
	# 远程怪被逼得太近(离目标的横向不到 keep_distance 的 6 成): 斜着往后拉开。开头要站着有招够得着(reaching, 那也就是和目标对着纵深);
	# 退开了之后(纵深上让得自己的招够不着了)这一段还没完, 接着只横向退到 6 成以外(_backing)——不然让出了够得着的范围就停, 凑回来够得着了又退, 在纵深上一下一下地抖
	var reaching := _any_move_reaches(foe)
	var crowded := tactics == null and keep_distance > 0.0 and dist_x < keep_distance * KEEP_AWAY and (reaching or _backing)
	var want := Vector2.ZERO
	var to_post := _post > ON_ROW and arena != null
	if _closing and not _ready_to_strike():
		_closing = false   # 出完手了(冷却来了): 凑到头了, 回站位上去
	if to_post:
		# 占着偏掉的站位: 先去站位(和目标拉开纵深再接近, 任务 74)。正在往目标的行上凑的那一会儿(_closing)算出来的不算数, 下面按老规矩走
		want = _toward_post(post_spot(foe), foe)
		if want == Vector2.ZERO:
			_post_reached = true
			# 走到站位了(或者横 / 纵深都被场地的边夹住了): 站在站位的排上等出手。招短 / 招窄、站在排上没有一招够得着目标的受击圆的, 出得了手的时候
			# 才离开站位凑过去(下面按老规矩走, 出完手再退回排上, 见 _closing)——冷却没好就凑过去, 出不了手干站着, 不像话
			if _ready_to_strike() and not reaching:
				_closing = true
	if not to_post or _closing:
		if aligned:
			# 够近了(进了 hold), 可是没有一招够得着它的受击圆(招短、attack_range 配得长): 接着走近, 别站在那儿干等
			if dist_x > hold or not reaching:
				want.x = signf(to_foe.x)
		else:
			want.y = signf(to_foe.y)          # 先在纵深上凑近: 走到自己的招够得着目标的受击圆为止
			if dist_x > hold:
				want.x = signf(to_foe.x)
	if tactics != null:
		want = tactics.steer(foe, want)
	if crowded:
		var away := -signf(to_foe.x)   # 横向往哪边退
		# 横向 + 纵深一起让(任务 74, 见 _dodge_dir); 还和目标对着纵深才让纵深——再让自己的招就够不着它了, 那之后只横向退
		want = Vector2(away, _dodge_dir(away) if aligned else 0.0)
		_backing = true
	else:
		_backing = false   # 没在退的时候清掉: 下一段退让开头重新挑往哪边让(见 _dodge_dir)
	velocity = want.normalized() * move_speed if want != Vector2.ZERO else Vector2.ZERO
	_apply_velocity()
	if keep_distance > 0.0 or (to_post and absf(velocity.x) <= 1.0):
		facing = 1 if to_foe.x >= 0.0 else -1   # 远程怪退着走的时候也朝着目标; 换排 / 站在偏掉的站位上不出手的时候也朝着目标

# ---------------------------------------------------------------- 站位(任务 74)
## 现在出得了手没: 两次出手之间的间隔到了, 普攻 / 有的技能的冷却也好了(两个都没有 = 出不了)。站在偏掉的站位上的怪靠它决定要不要为了够得着凑回目标的行上
func _ready_to_strike() -> bool:
	if _cooldown > 0.0:
		return false
	if attack != null:
		return true
	for c in _skill_cooldowns:
		if c <= 0.0:
			return true
	return false

## 这一种怪占不占站位(自己的 ai.posts, 不写看怪物表顶层的 ai.posts, 见 MonsterDB 的文件头)
func uses_posts() -> bool:
	if tactics != null and (not tactics.rules.team or keep_distance > 0.0):
		return false
	return MonsterDB.ai_posts() if def == null or def.posts < 0 else def.posts == 1

## 这一种怪去不去另一侧(自己的 ai.flank, 不写看顶层的): 包抄 / 绕后
func uses_flank() -> bool:
	if tactics != null and (not tactics.rules.team or keep_distance > 0.0):
		return false
	return MonsterDB.ai_flank() if def == null or def.flank < 0 else def.flank == 1

## 这一种怪走不走(任务 76, 自己的 ai.walk; 不写 / true = 走): 不走的(扎在地上的植物那种)不追人、不游走、不占站位、不退, 站在原地朝着目标出招
## (见 _tick_behavior)。挨打的击退 / 击飞照旧
func walks() -> bool:
	return def == null or def.walk != 0

## 偏掉的站位一共几个(不含"目标的行"那一个): 目标的行上 / 下各 ai.rows 排, 每一排左右两侧各一个
static func post_count() -> int:
	return 4 * MonsterDB.ai_rows()

## 站位 id(>= 1)在哪儿: x = 目标的哪一侧(+1 右 / -1 左), y = 离目标脚底的纵深(屏幕下方为正, 单位是 ai.row_gap)。
## 头四个是第一排(右下 / 右上 / 左下 / 左上), 再往下是第二排……同距离的时候序号小的在屏幕下方
static func post_offset(id: int) -> Vector2:
	var n := id - 1
	return Vector2(1.0 if (n & 2) == 0 else -1.0, MonsterDB.ai_row_gap() * float((n >> 2) + 1) * (1.0 if (n & 1) == 0 else -1.0))

## 自己占着的偏掉的站位在地上的哪一点: 目标 foe 的脚底 + 站位的偏移(横向是自己站位的距离——近身的是 attack_range 的 7 成半、远程的是 keep_distance,
## 纵深是 post_offset 的 y)。走位(_toward_post)和调试绘制(debug_overlay.gd)都从这里取; 没占偏掉的站位(NO_POST / 贴着目标的行)是 Vector2.INF
func post_spot(foe: Entity) -> Vector2:
	if _post <= ON_ROW:
		return Vector2.INF
	var off := post_offset(_post)
	return foe.global_position + Vector2(off.x * (keep_distance if keep_distance > 0.0 else attack_range * 0.75), off.y)

## 每帧看一眼自己的站位(追着 foe 的时候, 见 _tick_behavior): 不占站位的怪、换了追的目标的先把原来的放掉, 没占的现在占一个(_claim_post);
## 占着的偏掉的站位的地方出了地面 / 压上了障碍(目标走到边上去了)就换一个站得下的空位——不然同一侧的几个站位会被地面的边夹到同一个点上
func _update_post(foe: Entity, hold: float) -> void:
	if _post != NO_POST and _post_foe != foe:
		_drop_post()
	if not uses_posts():
		_drop_post()
	elif _post == NO_POST:
		_claim_post(foe, hold)
	elif _post != ON_ROW and not _post_fits(foe, post_offset(_post), hold):
		_claim_post(foe, hold)

## 把站位让出来(不追了 / 换了追的目标 / 不占站位的 / 死了, 见 _tick_behavior / die): 正在往目标的行上凑的也一起停
func _drop_post() -> void:
	_post = NO_POST
	_closing = false

## 占一个站位: "目标的行"那一个空着就占它(第一个追上来的, 照老样子贴着目标的行打); 不然在自己要去的这一侧的空位里挑一个(_free_post:
## 离目标的行近的一排优先, 同一排挑离这一侧已经占着位的怪远的; 站的地方要还在地面上、不压障碍, 见 _post_fits), 这一侧没有了才去另一侧;
## 都没有 = 不占(NO_POST, 照老样子冲)。
## 去哪一侧: 开了包抄(uses_flank)的去人少的那一侧(一样多站自己来的这一侧)——都从一边来的怪, 后来的一半绕到目标的另一侧(背后);
## 没开的站自己来的这一侧。两侧的人数按现在占着站位、追的是同一个目标的同队实体算(_post_rivals), 贴着目标那一行的按它此刻站在哪一侧算
func _claim_post(foe: Entity, hold: float) -> void:
	_post = NO_POST
	_closing = false
	_post_reached = false
	_post_foe = foe
	if arena == null:
		return
	var taken := PackedByteArray()
	taken.resize(post_count() + 1)
	var right := 0
	var left := 0
	var rivals := _post_rivals(foe)
	for m in rivals:
		taken[m._post] = 1
		if m._post_side(foe) > 0.0:
			right += 1
		else:
			left += 1
	if not taken[ON_ROW] and (tactics == null or not tactics.yield_lane(foe)):
		_post = ON_ROW
		return
	var near := 1.0 if global_position.x >= foe.global_position.x else -1.0   # 自己在目标的哪一侧
	var mine := right if near > 0.0 else left
	var theirs := left if near > 0.0 else right
	var first := -near if uses_flank() and theirs < mine else near
	_post = _free_post(taken, first, foe, hold, rivals)
	if _post == NO_POST:
		_post = _free_post(taken, -first, foe, hold, rivals)

## 占着站位、追的也是 foe 的实体(同一个场地里、还活着的; 不含自己)。死了的不用看——die 里已经把站位让了; 正在消失的(Summoned.expire)不走行为函数、
## 站位还挂在身上, 所以要把它们筛掉。不用看队伍: 追同一个目标的必然是同一边的(人物这边的召唤物只打怪, 怪和小弟只打人物这边)
func _post_rivals(foe: Entity) -> Array[Monster]:
	var result: Array[Monster] = []
	if battle == null:
		return result
	for e in battle.entities:
		var m := e as Monster
		if m == null or m == self or m.arena != arena or m.is_gone() or m._post == NO_POST or m._post > post_count() or m._post_foe != foe:
			continue
		result.append(m)
	return result

## 它占的站位在目标 foe 的哪一侧(+1 右 / -1 左): 偏掉的站位看站位自己, 贴着目标那一行的看它此刻站在哪一侧
func _post_side(foe: Entity) -> float:
	if _post > ON_ROW:
		return post_offset(_post).x
	return 1.0 if global_position.x >= foe.global_position.x else -1.0

## 它占的站位在纵深上的哪儿(离目标 foe 的脚底多远, 屏幕下方为正): 偏掉的站位看站位自己; 贴着目标那一行的看它会停在哪一行——
## 已经在够得着的范围里(离目标的行不到 LINE_REACH)的就是它此刻这一行, 还在路上的按 LINE_REACH 算(它走到招够得着就不往前凑了)。
## 不这样算的话, 后来的怪在它还没走到的时候挑站位, 会把它当成站在半路上的那一点
func _post_depth(foe: Entity) -> float:
	if _post > ON_ROW:
		return post_offset(_post).y
	return clampf(global_position.y - foe.global_position.y, -LINE_REACH, LINE_REACH)

## side 这一侧空着的、站得下的站位里挑一个(没有返回 NO_POST)。先挑不挤的(离这一侧已经站着的怪至少 POST_SEPARATION), 再挑离目标的行近的一排;
## 同一排的上 / 下两个挑离这一侧已经占着位的怪远的——贴着目标那一行的怪要是停在目标行的下边, 同一侧头一个偏掉的站位就站到上边去;
## 一样远的挑离自己近的(按纵深), 再一样取序号小的。已经占着位的、站着的都算"这一侧的": rivals 里站在这一侧的, 纵深按它们的站位算(见 _post_depth)
func _free_post(taken: PackedByteArray, side: float, foe: Entity, hold: float, rivals: Array[Monster]) -> int:
	var best := NO_POST
	var best_rank: Array = []   # 挤不挤(0 不挤 / 1 挤), 排在第几排(0 起), 离这一侧占着位的怪多近(取负: 远的在前), 离自己多远; 逐项比
	for id in range(1, taken.size()):
		var off := post_offset(id)
		if taken[id] != 0 or off.x != side or not _post_fits(foe, off, hold):
			continue
		var crowd := INF
		for m in rivals:
			if m._post_side(foe) == side:
				crowd = minf(crowd, absf(off.y - m._post_depth(foe)))
		var rank := [1 if crowd < POST_SEPARATION else 0, (id - 1) >> 2, -crowd, absf(off.y - (global_position.y - foe.global_position.y))]
		if best == NO_POST or rank < best_rank:
			best = id
			best_rank = rank
	return best

## 站在这个站位上站不站得下: 脚底还在地面的纵深里(横向出了地面没关系, 会被夹在边上, 左右两侧的站位靠纵深分得开)、脚底的占地不压障碍。
## "目标的行"那一个不用问(目标自己就站在那儿)
func _post_fits(foe: Entity, off: Vector2, hold: float) -> bool:
	if arena == null:
		return false
	var at := foe.global_position + Vector2(off.x * hold, off.y)
	var ground := arena.ground_rect()
	if at.y < ground.position.y or at.y > ground.end.y:
		return false
	return battle == null or battle.first_obstacle(footprint_at(at)) == null

## 去站位 spot 的这一帧往哪走(任务 74): 每一帧只走一轴。离目标比站位近的(在凑过去, 包括绕到目标的另一侧)先换到站位那一排(纵深),
## 换到了再沿着这一排横向凑——和目标拉开纵深再接近, 从目标身边绕过去的时候不踩在目标那一行上; 离目标比站位远的(远程怪被逼退了、
## 要退回自己的站位)反过来: 先横向退够, 再换排。某一轴离 spot 不到 POST_SLACK、或者再走一步就被场地的边夹回原地(走不动了,
## 见 Entity._clamp_x / _clamp_y)算走到了。近身的怪到过站位之后, 目标朝它走过来 / 从它身边跑了过去(它离目标已经不比站位远)就不往后
## 退到站位上去, 只管换排——老规矩是站在原地等出手, 不该人物一走近它就退。两轴都走到了返回零向量(调用的一方换成在站位的排上等 /
## 凑回目标的行上出手)
func _toward_post(spot: Vector2, foe: Entity) -> Vector2:
	var dx := spot.x - global_position.x
	var dy := spot.y - global_position.y
	var x_done := _leg_done(global_position.x, spot.x, _clamp_x(global_position.x + signf(dx), global_position.y))
	if _post_reached and keep_distance <= 0.0 and absf(global_position.x - foe.global_position.x) <= absf(spot.x - foe.global_position.x) + POST_SLACK:
		x_done = true
	var y_done := _leg_done(global_position.y, spot.y, _clamp_y(global_position.x, global_position.y + signf(dy)))
	var v := Vector2.ZERO
	if absf(spot.x - foe.global_position.x) < absf(global_position.x - foe.global_position.x):
		if not y_done:
			v.y = signf(dy)
		elif not x_done:
			v.x = signf(dx)
	elif not x_done:
		v.x = signf(dx)
	elif not y_done:
		v.y = signf(dy)
	return v

## 去站位的一轴走完了没: 离站位点不到 POST_SLACK, 或者 next(再走一步会被夹到哪儿)就是原地——这一轴走不动了
static func _leg_done(at: float, to: float, next: float) -> bool:
	return absf(to - at) <= POST_SLACK or _pinned(at, next)

## 再走一步会被夹回到原地(这一步走不动了)。按容差比、不比相等: 坐标是 32 位浮点(591.99 存下来是 591.99000549), 场地的边算出来是双精度的 591.99——
## 比相等永远不等, 贴着边的怪会一直以为这一步走得动(任务 74: 远程怪贴着地面的下沿还在往纵深里挤, 挤不动又触发了"卡住就绕一下")
static func _pinned(at: float, next: float) -> bool:
	return absf(next - at) < 0.001

## 远程怪往后退的时候往纵深哪边让(任务 74): -1 上 / 1 下 / 0 不让(只横向退)。away_x = 横向往哪边退(+1 / -1)。
## 一段退让里挑的方向不变: 退开的头一帧(_backing 还是 false)挑场地里纵深空得多的一边(_dodge); 这一边让得了就往这边让;
## 贴到地面的边了(再走一步就被夹回原地)横向还退得了就只横向退——贴着边退; 横向也退不了(被逼到角上)就顺着边往另一头让,
## 进了角落这一段退让里就顺着墙走(见 _cornered)。开关在怪物表顶层的 ai.dodge(关着 = 老的样子, 只横向退)
func _dodge_dir(away_x: float) -> float:
	if not MonsterDB.ai_dodge() or arena == null:
		return 0.0
	if not _backing:
		var ground := arena.ground_rect()
		_dodge = 1 if ground.end.y - global_position.y >= global_position.y - ground.position.y else -1
		_cornered = false
	if not _cornered:
		if _depth_free(float(_dodge)):
			return float(_dodge)
		if not _pinned(global_position.x, _clamp_x(global_position.x + away_x, global_position.y)):
			return 0.0
		_cornered = true
	return float(-_dodge) if _depth_free(float(-_dodge)) else 0.0

## 往纵深 dir(-1 / 1)这一边让得了么(再走一步不会被场地的边夹回原地, 见 Entity._clamp_y)
func _depth_free(dir: float) -> bool:
	return not _pinned(global_position.y, _clamp_y(global_position.x, global_position.y + dir))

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
	if move.kind != AttackDef.Kind.SUMMON and move.kind != AttackDef.Kind.BUFF:
		return move
	for seg: AttackDef in move.segments:
		if seg.kind != AttackDef.Kind.SUMMON and seg.kind != AttackDef.Kind.BUFF:
			return seg
	return null

## 这一招现在够不够得着 foe(给了目标才问, 出招条件的一半): 近身判定是放在自己脚底上的一块, 出手的那一刻够不着就是够不着——
## 所以横向和纵深一起看(地上的范围碰没碰到它的受击圆, 朝向按"朝着它"); 飞行物 / 持续区域放出去之后还在飞 / 开在前面,
## 横向够不够由它们自己的 range 管, 这里只看纵深(_depth_reaches 的同一条)。只有召小弟 / 增益段的招不打人, 算够得着(距离只看技能自己的 range)。
## 前冲(AttackDef.lunge)不算进去(任务 75): 近身判定放出去之后就不动(Strike), 头一段永远落在出手那一刻的站位上, 冲的是后面的身子;
## 多段招的后几段是冲了一段之后才放出去的、够得更远——按头一段够得着才出手, 头一下不空挥, 后几下只会更够得着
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
	if tactics != null and not tactics.ready():
		return false
	var plan: SceneryShot
	if tactics != null and tactics.rules.team and tactics.rules.get("environment", false):
		plan = SceneryShot.choose(self, foe)
	var pick := plan.pick if plan != null else _pick_move(absf(foe.global_position.x - global_position.x), foe)
	if pick == NO_MOVE:
		return false
	var move := _timed(attack if pick == BASIC else skills[pick])
	if plan != null:
		move = move.copy_all()
		move.cast_time += maxf(0.0, SceneryShot.WINDUP - move.cast_time - move.active_from)
	if tactics != null or (arena != null and arena.training):
		move = AttackTell.prepare(move)
	if tactics != null and not tactics.permit(foe, move, plan):
		return false
	var aim := plan.point if plan != null else foe.global_position
	facing = 1 if aim.x >= global_position.x else -1
	if not start_attack(move):
		return false
	if move.targeted:
		_landing = foe.global_position
	_warn_next()
	if move.cast_time > 0.0 and pick != BASIC:
		_cast_move = move   # 读条的招: 施法条靠这一对写技能的名字(见 casting_skill)
		_cast_skill = def.skills[pick]
	var rest := attack_cooldown
	if tactics != null:
		tactics.committed(foe, move, plan)
		rest *= float(tactics.rules.recovery)
	_cooldown = rest + move.duration + move.cast_time
	if pick != BASIC:
		_skill_cooldowns[pick] = def.skills[pick].cooldown + move.duration + move.cast_time
		if battle != null:
			battle.monster_skill.emit(self, def.skills[pick])   # 出的是技能: 界面在它头顶报技能名
	return true

## 仅成功出手后记世界坐标。每次放出一段就撤旧标记，后续段不能继承第一段的锁定点。
var _landing := Vector2.INF
var _warning: CastMark

func _warn_next() -> void:
	if arena == null or _next_segment >= _segments.size() or team != Team.MONSTER:
		return
	var move := _segments[_next_segment] as AttackDef
	if not AttackTell.preview(move, _next_segment):
		return
	_warning = CastMark.show_move(self, move, _landing)

func _clear_mark() -> void:
	_landing = Vector2.INF
	if is_instance_valid(_warning):
		_warning.queue_free()
		_warning = null

func cancel_attack() -> void:
	if tactics != null and is_instance_valid(tactics.rite):
		tactics.rite.stop()
	_clear_mark()
	super()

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
	if seg.buff.is_empty() or (m.has_buff(str(seg.buff["name"])) and not _shield_run_down(seg, m)):
		return false   # 身上带着这个增益、它带的护盾也还是满的(或者本来就没带): 再放没用
	return true

## 增益段 seg 的 buff 里带着的护盾, m 身上的有没有一种比它给的少(层数 / 这一层剩的盾值或次数被打掉过, 或者身上根本没有, 见 Entity.shield_spec_run_down)
func _shield_run_down(seg: AttackDef, m: Monster) -> bool:
	for s: CharacterDB.ShieldSpec in seg.buff.get("shield", []):
		if m.shield_spec_run_down(s):
			return true
	return false

## 增益段 seg 的目标: 只给自己的就是自己; allies 的是自己 + 脚底的受击圆落在它周围那个地上的椭圆里的同队实体
## 配了难度战术的怪物在允许配合时才支援同伴。无难度规则的技能和召唤物按原始配置。
func shares_buff(seg: AttackDef) -> bool:
	return seg.buff_allies and (tactics == null or tactics.rules.get("team", true))

func _support_targets(seg: AttackDef) -> Array[Monster]:
	if tactics != null and tactics.squad != null and tactics.squad.chant == seg:
		return tactics.squad.rescue_targets()
	var result: Array[Monster] = [self]
	if not shares_buff(seg):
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
## 普通怪和精英在发 died 之前先遣散不留下的小弟，首领等同房敌人全部完成击杀结算后再遣散。
func die() -> void:
	motion.clear()
	if is_dead():
		return
	_drop_post()   # 站位让出来(别的怪接着占; 死了的本来也不算进人数里, 见 _post_rivals)
	_buffs.clear()   # 死了身上的增益也不要了(同减益; 头顶的状态 / 霸体跟着没了)
	_buff_armor = false
	if rank != Rank.BOSS:
		_dismiss_underlings()
	_drop_rewards()
	super()
	if rank == Rank.BOSS:
		_dismiss_underlings()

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
	var landing := _landing
	_clear_mark()
	_warn_next()
	if tactics != null and tactics.shot != null and seg == tactics._aim:
		var plan := tactics.shot
		if plan.live(arena):
			fx_released.emit(self, seg)
			Projectile.launch(get_parent(), arena, self, seg, plan)
		return
	if seg.targeted and landing.is_finite():
		fx_released.emit(self, seg)
		Field.open(arena, self, seg, landing)
		return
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
## 上 seg.buff 这个增益(Monster.apply_buff: 同名的不叠加、时间取长的; 发 buff_applied——界面飘它的名字), 增益带的护盾(任务 81)跟着它的时间挂上。
## 目标见 _support_targets
func _support(seg: AttackDef) -> void:
	for m in _support_targets(seg):
		if seg.heal > 0.0:
			var restored := m.restore_hp(roundi(seg.heal * float(m.max_hp) / 100.0))
			if restored > 0 and battle != null:
				if tactics != null and tactics.squad != null and tactics.squad.chant == seg:
					m.tactics.squad.rescued = true
				battle.entity_healed.emit(m, restored, self)
		if not seg.buff.is_empty() and m.apply_buff(seg.buff, self):
			for s: CharacterDB.ShieldSpec in seg.buff.get("shield", []):
				m.gain_shield_spec(s, float(seg.buff["time"]))   # 增益带的护盾(任务 81): 跟着增益的时间
			if battle != null:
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
	if arena != null and arena.training:
		return
	var bonus := 1.0 if difficulty == null else difficulty.drops
	var gear_factor := 1.0 if rank == Rank.BOSS else float(room_rewards.get("gear", 1.0))
	var limit := int(room_rewards.get("boss_rolls", -1)) if rank == Rank.BOSS else -1
	var table := drop_table
	if def != null and table == def.drop_table:
		table = HuntDB.base_table(hunt_dungeon, def.id, table)
	var loot := DropDB.roll(table, level, null, bonus, gear_factor, limit)
	var gold_scale := DropDB.gold_scale(rank) * (1.0 if difficulty == null else difficulty.gold)
	var gold := DropDB.roll_gold(table, level, gold_scale, null, bonus)
	var player := get_tree().get_first_node_in_group("player") as Player if is_inside_tree() else null
	# 只给使用原掉落表的怪物追加。禁用掉落或替换掉落表时，不从原身份旁路出物品。
	if def != null and not drop_table.is_empty() and drop_table == def.drop_table and DropDB.has_table(drop_table):
		var job := player.class_id if player != null else ""
		loot.append_array(DropDB.roll_hunt(def.id, job, rank, null, bonus))
		if hunt_dungeon != "":
			loot.append_array(HuntDB.roll(hunt_dungeon, job, rank, difficulty))
			var trophy := BossTrophyDB.roll(hunt_dungeon, def.id, rank, difficulty.index if difficulty != null else 0)
			if trophy != null:
				loot.append(trophy)
			var heart := HeartDB.roll(hunt_dungeon, def.id, rank, difficulty.index if difficulty != null else 0)
			if heart != null:
				loot.append(heart)
	var gained := CharacterDB.monster_exp(exp, level, player.level if player != null else level) if room_rewards.is_empty() else 0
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
