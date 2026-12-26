class_name CharacterDB
extends RefCounted
## 人物成长的配置(data/character.json)的读取、校验和查询。只放数据, 不依赖场景节点。
##
## 配置文件的结构:
##   max_level              等级上限(>= 1)
##   move_speed             人物的基础移动速度(像素 / 秒, > 0)。装备 / 被动 / 增益 / 减益的 move_speed(百分之几)加在它上面(见 Player._refresh_stats),
##                          冲刺的速度 = 它 x basic.dash.speed; 怪物的移速在怪物表里(data/monsters.json 每种怪的 move_speed)
##   exp.to_next            经验表: 第 i 项是从 i+1 级升到 i+2 级要的经验(>= 1), 一共 max_level - 1 项
##   exp.gap                怪物等级比人物低多少开始少给经验: {"free": 低这么多级以内给全额,
##                          "per_level": 再每低一级少几成(0 ~ 1), "floor": 最低给几成(0 ~ 1)}
##   level_up               {"sp": 每升一级给多少 SP, "restore": 升级时 HP / MP 回不回满}
##   level_up.tp            可选, 特性技能的点数(和 DNF 的 TP 一样): {"from_level": 从这一级起每次升级给, "per_level": 每升一级给几点}
##                          不写 = 升级不给 TP。一共拿到过多少按等级现算(CharacterDB.tp_total), 不进存档; 花在个性技能 / 特性技能上(见 TraitDB)
##   stats                  人物的基础属性: {键: {"base": 1 级的值, "per_level": 每升一级加多少}}, 键见 STATS
##   regen                  自然回复(可选): {键: {"base": 1 级时每秒回多少, "per_level": 每升一级每秒多回多少}}, 键见 REGEN(hp / mp)。
##                          整块不写 = 都不自然回复, 某一项不写 = 那一项是 0; 乘上体力 / 精神和回复量加成的整个算法见下面
##   (特殊能力条不在这里了: 它是职业的东西, 写在职业表 data/classes.json 的每一档职业上, 见 JobDB; 这里只留解析那一块的 parse_special)
##   divisors               换算公式里的除数: 换算出来的那一项 x (1 + 属性 / 除数), 键见 DERIVED
##   monster_exp_per_level  怪物每高一级, 经验多几成。怪物 1 级时的经验写在怪物表里(data/monsters.json 的 exp): 这里的 exp.gap 和它是全游戏的规则
##   combat                 可选, 暴击和命中的规则, 不写的项取默认值:
##                          crit: {"physical": 物理暴击率的基础值(%), "magic": 魔法暴击率的基础值(%), "damage": 暴击伤害的基数(%, > 0; 150 = 1.5 倍)}
##                                人物的暴击率 = 基础值 + 加成(crit / mcrit, 见 ItemDB.STAT_INFO), 物理和魔法分开;
##                                暴击伤害 = 减完防御(带属性的再乘完属强、背击 / 浮空的加成)的伤害 x (基数 + 加成 crit_dmg) / 100, 物理 / 魔法的暴击都乘它、
##                                乘在伤害的最后一步(怪物打出的暴击也是基数 + 怪物表的 crit_dmg + 它身上减益 / 增益的 crit_dmg, 任务 78)
##                          bonus: 背击 / 浮空的加成(任务 78, DNF 手游公式里的"背击伤害 1.1 / 浮空伤害 1.1"; 端游没有自带的加成, 所以不写是 0):
##                                {"back": 打中背对着自己的目标时伤害 +%, "aerial": 打中空中的目标时伤害 +%}。判定段自己写的 back / aerial 加在这上面(AttackDef.back / aerial),
##                                乘在属强的后面、暴击的前面(见 Hitbox.back_mult / aerial_mult、Entity.damage_taken)
##                          accuracy.gap: 等级压制(和 DNF 一样, 越级打怪容易 Miss): {"free": 怪物高出这么多级以内不扣命中,
##                                "per_level": 再每高一级扣几点命中(%), "max": 最多扣几点}
##                                只算在人物打怪上; 命中率的整个算法见 Entity.hit_chance
##                          element: 属性强化 / 属性抗性的规则(和 DNF 的属强 / 属抗一样): {"divisor": (属强 - 属抗) 每多少点, 带属性的攻击伤害 ±100%;
##                                220 = 22 点 10%}。带属性的攻击减完防御之后、乘暴击之前再乘 (1 + 差值 / divisor), 见 Entity.damage_taken。
##                                effects(任务 66): 属性自带的附加效果, 每种属性一块, 管人物这一边打出去的带属性攻击(怪物的招写了 element_effects 的才自带, 任务 77):
##                                  fire  {"ailment": "burn", "chance", "time", "damage"(每秒掉攻击力的百分之几), "burn_crit"(打灼烧中的目标暴击率加几点)}
##                                  ice   {"ailment": "frost", "chance", "time", "also": {"ailment": "freeze", "chance", "time"}}(also = 小几率再上的一种)
##                                  light {"ailment": "stun", "chance", "time"}
##                                  dark  {"pierce": 有百分之几的几率无视目标的魔法护盾}
##                                ailment / also 的写法同判定段上的 ailment(kind / chance / time / damage, 见 AilmentDB); 几率照异常状态的规则(看抗性和等级)。
##                                规则在 BattleSpace._resolve, 提示框的行见 element_effect_lines
##                          ailment: 异常状态的规则(和 DNF 一样, 见 AilmentDB): {"immune": 异常抗性到了它就免疫(> 0),
##                                "level_chance": 异常等级每比目标高 / 低一级, 发动几率加 / 减几个百分点(>= 0),
##                                "immune_gap": 目标比异常等级高出这么多级及以上就免疫(>= 1 的整数), "level_time": 控制类的持续时间每差一级 ±几个百分点(>= 0)}
##                          shield: 没写盾值的护盾默认吸收多少伤害(任务 54): {"physical": 物理护盾的盾值, "magic": 魔法护盾的盾值}(> 0, 不写 100)。
##                                盾值 = 这一层一共能吸收多少对得上的伤害, 扣完这一层就碎。只写了种类的 / 没写盾值的走这里; 按次数的盾(写了 hits 的)不用它(任务 80)。
##                                护盾是什么、从哪儿来、还管什么见下面的 Shield 和 Entity.has_shield
##                          combo: {"timeout": 连击数的窗口(秒, > 0; 不写 3)}——最后一下打中之后这么多秒不再打中, 连击数就归零(和 DNF 右上角的
##                                hit 计数一样, 规则在 ComboCounter / BattleSpace, 界面在 HUD)
##                          area(任务 64, 纵轴判定的两个数): {"hurt_radius": 人物的受击圆的半径的默认值(像素, > 0, 不写 32; 职业表里职业链上写了 hurt_radius 的职业用职业表的,
##                                任务 75, 见 JobDB.hurt_radius; 怪物表里不写 attack_range 的怪按最长的一招算距离时加的也是它),
##                                "depth": 判定段没写自己的范围时在地上的纵深(像素, > 0, 不写 64 = 一格)}
##                                人物 / 怪物的攻击和技能在地面上有一块范围(HitArea: 矩形 / 圆 / 椭圆, 技能表 / 怪物表的判定段写 area), 目标有一个
##                                受击圆(圆心 = 脚底): 两者重合、并且高度上也重合, 才打得着(规则在 Hitbox.reaches / BattleSpace._resolve)。
##                                受击圆的半径: 人物用职业表的(职业链上最近的一档写的, 见 JobDB.hurt_radius), 职业链上一直没写才是这里的 hurt_radius;
##                                怪物 / 可破坏物用自己表里的 hurt_radius, 不写 = 占地宽度的一半(见 Entity.circle_radius / Breakable.circle_radius)。
##                                depth 是近身判定 / 飞行物不写 area 时的纵深(横向照 box, 以脚底为中点)——不写就是一格, 和老规则"同格才打得着"一样宽
##                          cooldown(任务 67): {"max_reduction": 冷却缩减的上限(%, 0 ~ 100 之间; 不写 70)}——冷却缩减(cdr)和冷却恢复速度(cd_recovery, 都是
##                                ItemDB.STAT_INFO 里的属性)合起来, 技能的冷却最短缩到技能表的 (1 - 它%), 和 DNF 一样(出处记在任务 67 的记录里)。
##                                倍率在 SkillBook.cooldown_scale_of 算: 冷却 x (1 - cdr / 100) / (1 + cd_recovery / 100), 出手那一刻取一次
##                          damage_reduction(任务 79): {"max": 伤害减免的上限(%, 0 ~ 100 之间; 不写 75)}——受到的伤害按百分比减少的属性(ItemDB.STAT_INFO 的 dmg_reduce:
##                                装备 / 被动 / 特性 / 增益 / 减益的 stats, 怪物表的 dmg_reduce; 各处加起来算, 和 DNF 一样)正的那一头最多减到这么多, 负的(受到的伤害增加)不夹。
##                                规则在 Entity.taken_scale / reduce_damage: 打中的一下(背击 / 浮空的后面、暴击的前面)、陷阱、持续伤害(上的时候算进每一跳)都乘 (1 - 减免 / 100)
##
## 能力的算法(见 Player._refresh_stats):
##   四维 = 基础属性(按等级) + 装备 / 被动 / 增益的加成
##   物理攻击 = (基础攻击 + atk) x (1 + 力量 / 除数)       魔法攻击 = (基础魔法攻击 + matk) x (1 + 智力 / 除数)
##   HP MAX   = (基础 HP + hp) x (1 + 体力 / 除数)         MP MAX   = (基础 MP + mp) x (1 + 精神 / 除数)
##   物理防御 = def x (1 + 体力 / 除数)                    魔法防御 = mdef x (1 + 精神 / 除数)
##   HP 每秒回复 = regen.hp(按等级) x (1 + 体力 / 除数) x (1 + hp_regen / 100)    MP 每秒回复 = regen.mp(按等级) x (1 + 精神 / 除数) x (1 + mp_regen / 100)
##                          (和 DNF 一样: 体力 / 精神既放大上限也放大恢复量, 用同一个除数; hp_regen / mp_regen 是回复量的百分比加成, 见 ItemDB.STAT_INFO)
##   攻击速度 / 施放速度 = 1 + 加成 / 100: 普攻和大部分技能的动作跟攻速, 写了 "speed": "cast" 的技能跟施放速度(见 Player._cast_skill)
##   移动速度 = move_speed x (1 + move_speed 加成 / 100) x 渴战 / 虚弱的倍率
##   技能的冷却 = 技能表里的冷却 x (1 - cdr / 100) / (1 + cd_recovery / 100), 最短是技能表的 (1 - combat.cooldown.max_reduction / 100)(见 SkillBook.cooldown_scale_of)
##
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## 护盾的种类(配置里的写法见 SHIELD_IDS / parse_shields)。人物和怪物都能带, 规则在 Entity(gain_shield / _absorb / take_hit / _dot_tick), 这里只有种类、
## 默认的盾值和显示的文字。每个护盾有一份上限: 盾值(一共能吸收多少伤害, 任务 54)或者次数(挡几下, 任务 80), 用完护盾就碎; 可以分成几层(任务 80, 外层先用):
##   PHYSICAL  物理护盾: 物理伤害先从盾值里扣 / 挡下物理的那几下, 并且霸体(挨打只掉血, 控制类的异常状态上不了)
##   MAGIC     魔法护盾: 魔法伤害先从盾值里扣 / 挡下魔法的那几下; 魔法那一下的受击反应、它带的控制类异常状态 / 减益都无效, 魔法的持续伤害不掉血
## 来源: 增益技能 / 增益药水的 shield(跟着增益的持续时间)、怪物表的 shield(一直带着)、怪物招里增益段的 buff.shield(跟着增益的时间, 任务 81)、
## 装备 / 被动技能 / 特性的 shield(常驻的: 来源生效就挂着, 任务 81, 见 ShieldSpec 的 time / cooldown / on_hit 和 Player._sync_kept_shields), 见 Entity.gain_shield
enum Shield { PHYSICAL, MAGIC }
## 配置里写护盾种类的写法 / 名字(英文原文, 翻译键: 状态图标、提示框) / 状态图标和身上的光的颜色, 和 Shield 一一对应。
## 物理护盾是霸体那一种暖黄, 魔法护盾是粉色: 和异常状态 / 减益 / 免疫 / 特殊能力条的颜色都不重, 混进蓝灰色的人物、绿色和棕色的怪身上两成多也看得出来
const SHIELD_IDS := ["physical", "magic"]
const SHIELD_NAMES := ["Physical Shield", "Magic Shield"]
const SHIELD_COLORS := [Color("ffb347"), Color("ff7ad9")]

## 配置里写的一个护盾(增益技能 / 增益药水的 buff / 怪物条目 / 怪物招里增益段的 buff / 装备 / 被动技能 / 特性的 shield, 读法见 parse_shields):
## 种类 + 每一层的上限 + 层数。每一层的上限是盾值 amount(一共能吸收多少对得上的伤害, 任务 54)或者次数 hits(挡几下, 任务 80), 两样只能有一样;
## 都是 Scaled: 技能 / 特性的可以按等级线性(配置里写 [base, step]), 药水 / 怪物的每一级都一样(只有 base)。
## 层数 layers(任务 80)读进来总有: 不写 = 1 层。
## 常驻来源(装备 / 被动技能 / 特性, 任务 81)还能写 time / cooldown / on(别的来源是 0 / 0 / false: 时间跟着增益): 怎么来、待多久见下面三项和 Player._kept_shields
class ShieldSpec:
	var kind: int = Shield.PHYSICAL
	## 每一层的盾值; 按次数的盾是 null
	var amount: SkillDef.Scaled = null
	## 每一层挡几下; 按盾值的盾是 null
	var hits: SkillDef.Scaled = null
	## 层数; 测试里现搭的没写就是 null = 1 层
	var layers: SkillDef.Scaled = null

	## 是不是按次数的盾(挡 N 下的那种)
	func by_hits() -> bool:
		return hits != null

	## 每一层的上限在 rank 级是多少点(盾值 / 次数), 取整
	func size_at(rank: int) -> int:
		if hits != null:
			return maxi(1, roundi(hits.at(rank)))
		return maxi(1, roundi(amount.at(rank))) if amount != null else 0

	## rank 级有几层(至少 1)
	func layers_at(rank: int) -> int:
		return maxi(1, roundi(layers.at(rank))) if layers != null else 1

	## 层数的 Scaled: 现搭的没写 = 固定的 1 层(提示框按等级写括号里的下一级用)
	func layer_count() -> SkillDef.Scaled:
		return layers if layers != null else CharacterDB._fixed(1.0)

	## 挂上去持续几秒(常驻来源的护盾, 任务 81, 配置里的 time): 0 = 没有时间限制, 直到被打碎。
	## 别的来源不用它(时间由挂它的人给: 增益技能 / 药水 / 怪物招里增益的时间, 怪物条目的一直有)
	var time := 0.0
	## 护盾没了之后(被打碎 / 到时间)几秒内不再挂(常驻来源的护盾, 任务 81, 配置里的 cooldown): 不写 = 0
	var cooldown := 0.0
	## 要挨了一下才挂(常驻来源的护盾, 任务 81, 配置里的 on: "hit"); false = 来源生效 / 冷却一完就挂
	var on_hit := false

	## 复制一份, 每一层的上限换成 new_amount(new_amount 是 null 的照抄原来的盾值): 怪物招里的盾值放大的时候换成新的一份, 不碰怪物表里的那一个(见 AttackDef.scale_shields)
	func copy(new_amount: SkillDef.Scaled = null) -> ShieldSpec:
		var s := ShieldSpec.new()
		s.kind = kind
		s.amount = new_amount if new_amount != null else _same(amount)
		s.hits = _same(hits)
		s.layers = _same(layers)
		s.time = time
		s.cooldown = cooldown
		s.on_hit = on_hit
		return s

	static func _same(v: SkillDef.Scaled) -> SkillDef.Scaled:
		if v == null:
			return null
		var c := SkillDef.Scaled.new()
		c.base = v.base
		c.step = v.step
		return c

## 护盾写成对象时里面能写的字段(见 parse_shields)
const SHIELD_SPEC_KEYS := ["kind", "amount", "hits", "layers"]
## 常驻来源(装备 / 被动技能 / 特性, 任务 81)的护盾写成对象时还能写的三个(别的来源写了是"不认识的字段")
const SHIELD_LASTING_KEYS := ["time", "cooldown", "on"]

## 属性自带的附加效果(combat.element.effects)里一块能写的字段 / also(小几率再上的一种异常)里能写的
const ELEMENT_EFFECT_KEYS := ["ailment", "chance", "time", "damage", "also", "pierce", "burn_crit"]
const ELEMENT_ALSO_KEYS := ["ailment", "chance", "time", "damage"]

## 特殊能力条(职业表 classes.json 里每一档职业的 special 那一块, 见 JobDB)。和 DNF 的职业专属能量一样是一槽资源:
## 打中 / 打死 / 被打中 / 放技能 / 随时间涨, 一段时间不涨就衰减, 要消耗它的技能放的时候花。规则在 Player, 这里只有数据。
## 涨满了之后可以有一段状态: 过热(overheat, 机器过载)或者渴战 -> 虚弱(bloodthirst, 越打越猛、猛完脱力), 两种不能都有
class Special:
	## 名字(英文原文, 翻译键)
	var name := ""
	## 上限
	var max := 0.0
	## 条的颜色
	var color := Color.WHITE
	## 每种来源一次涨多少: GAIN_SOURCES 里的键 -> 数值
	var gain: Dictionary = {}
	## 多少秒没有涨过之后开始往下掉 / 每秒掉多少。decay_per_second 是 0 就不衰减
	var decay_after := 0.0
	var decay_per_second := 0.0
	## 档位, 从低到高(配置里的 bands): 条填了几成落在哪一档, 人物的伤害就是那一档的百分之几。空的 = 不按档位改伤害
	var bands: Array[Band] = []
	## 涨满了之后的过热(配置里的 overheat); null = 涨满了也不过热
	var overheat: Overheat = null
	## 涨满了之后的渴战 -> 虚弱(配置里的 bloodthirst, 女战士的战意); null = 涨满了什么都不进。和过热不能都有(条涨满了只进一种状态)
	var bloodthirst: Bloodthirst = null

	## 人物打出去的伤害是原来的百分之几: 按条填了几成(ratio, 0.0 ~ 1.0)落在哪一档; 条满着的时候是最高一档。
	## 过热中的普通攻击用 overheat 的 damage(放不出技能了, 只剩普通攻击, 见 Player.damage_scale)。没有档位的一直是 100
	func damage_scale(ratio: float, overheated: bool, basic: bool) -> float:
		if basic and overheated and overheat != null:
			return overheat.damage
		for band in bands:
			if ratio * 100.0 < band.up_to:
				return band.damage
		return bands[bands.size() - 1].damage if not bands.is_empty() else 100.0

	## 档位的分界(条的 0.0 ~ 1.0; 最后一档的上沿就是满了, 不算): 界面在条上画出来
	func marks() -> Array[float]:
		var out: Array[float] = []
		for band in bands.slice(0, bands.size() - 1):
			out.append(band.up_to / 100.0)
		return out

	## 一档: 条从上一档的上沿填到上限的 up_to% 为止(不含)时, 人物的伤害是 damage%
	class Band:
		var up_to := 100.0
		var damage := 100.0

	## 过热(和 DNF 的职业专属状态一样是条满了之后的一段): 条涨满了就过热 time 秒, 这期间放不出技能、普通攻击的伤害是 damage%;
	## 过完温度回到上限的 cool_to%。规则在 Player(_check_overheat / _tick_special), 这里只有数据
	class Overheat:
		var time := 0.0
		var damage := 100.0
		var cool_to := 0.0

	## 渴战(条涨满了之后的一段, 和 DNF 里职业的"爆发 -> 疲劳"一个意思): 条涨满了就渴战 time 秒, 这期间人物的伤害是 damage%、
	## 攻击速度 attack_speed%、移动速度 move_speed%, 打中一下回实际伤害的 lifesteal%(吸血); 时间走完战意归 0、进 weaken(写了的话)。
	## 技能照常放得出来(过热才放不出)。规则在 Player(_check_bloodthirst / _tick_special), 这里只有数据
	class Bloodthirst:
		var time := 0.0
		var damage := 100.0
		var attack_speed := 100.0
		var move_speed := 100.0
		var lifesteal := 0.0
		## 渴战完了的虚弱; null = 渴战完了直接回正常
		var weaken: Weaken = null
		## 正面迎击的回报。未配置时，霸体仍然生效。
		var counter: Counter = null

	class Counter:
		var will := 0.0
		var extend := 0.0
		var recover := 0.0

	## 虚弱(渴战之后的一段): 持续 time 秒, 这期间人物的伤害是 damage%、攻击速度和移动速度都是 speed%
	class Weaken:
		var time := 0.0
		var damage := 100.0
		var speed := 100.0

## 人物的基础属性(配置里 stats 的键): 成长 / 界面 / 四维的加成都用这一套写法。
## 四维的加成和装备属性用同一个键(ItemDB.STAT_INFO)
const STATS := ["hp", "mp", "attack", "magic_attack", "str", "int", "vit", "spi"]
## 自然回复的键(配置里 regen 的键): 和 DERIVED 里的 hp / mp 同名, 所以跟着的属性(体力 / 精神)和除数也是同一套
const REGEN := ["hp", "mp"]
## 换算出来的几项 -> 它跟着哪个属性涨(力量 -> 物理攻击, 体力 -> HP MAX 和物理防御 ...)
const DERIVED := {
	"attack": "str",
	"magic_attack": "int",
	"hp": "vit",
	"mp": "spi",
	"defense": "vit",
	"magic_defense": "spi",
}
## 除数的兜底值: 配置里缺了 / 写坏了用它
const DEFAULT_DIVISOR := 250.0
## 暴击伤害的基数的兜底值(%): 配置里缺了 / 写坏了用它。150 = 暴击是普通伤害的 1.5 倍
const DEFAULT_CRIT_DAMAGE := 150.0
## 背击 / 浮空的全局加成的兜底值(%): 配置里缺了 / 写坏了用它。0 = 和 DNF 端游一样没有自带的加成(任务 78)
const DEFAULT_BACK_BONUS := 0.0
const DEFAULT_AERIAL_BONUS := 0.0
## 属强的除数的兜底值: 配置里缺了 / 写坏了用它。220 = 22 点属强 10%
const DEFAULT_ELEMENT_DIVISOR := 220.0
## 异常状态的几条规则的兜底值: 配置里缺了 / 写坏了用它们(和 DNF 一样: 200 抗性免疫、每级 2%、高 50 级免疫、控制时间每级 1%)
const DEFAULT_AILMENT_IMMUNE := 200.0
const DEFAULT_AILMENT_CHANCE := 2.0
const DEFAULT_AILMENT_GAP := 50
const DEFAULT_AILMENT_TIME := 1.0
## 护盾默认盾值的兜底值: 配置里缺了 / 写坏了用它。只写了种类、没写盾值的护盾, 物理 / 魔法的盾值各是这么多
const DEFAULT_SHIELD_AMOUNT := 100.0
## 连击数的窗口的兜底值(秒): 配置里缺了 / 写坏了用它。最后一下打中之后 3 秒不再打中, 连击数就归零
const DEFAULT_COMBO_TIMEOUT := 3.0
## 受击圆的默认半径(像素)和判定段在地上的默认纵深(像素)的兜底值(任务 64): 配置里缺了 / 写坏了用它。
## 半径是半格, 纵深是一格: 加起来正好一格——以前同格打得着的现在都还打得着
const DEFAULT_HURT_RADIUS := 32.0
const DEFAULT_HIT_DEPTH := 64.0
## 冷却缩减的上限的兜底值(%): 配置里缺了 / 写坏了用它。冷却缩减 + 冷却恢复速度合起来, 冷却最短缩到技能表的 30%(和 DNF 一样, 见 SkillBook.cooldown_scale_of)
const DEFAULT_COOLDOWN_CAP := 70.0
## 伤害减免的上限的兜底值(%): 配置里缺了 / 写坏了用它。受到的伤害最多减少 75%(和 DNF 一样, 出处记在任务 79 的记录里; 任务 79)
const DEFAULT_REDUCTION_CAP := 75.0
## combat.damage_reduction 里可以写的字段
const REDUCTION_KEYS := ["max"]
## 人物基础移动速度的兜底值(像素 / 秒): 配置里缺了 / 写坏了用它(任务 61 起移速减半: 905 -> 452.5)
const DEFAULT_MOVE_SPEED := 452.5
const PATH := "res://data/character.json"
## 特殊能力条靠什么涨(职业表里 special.gain 的键)。hit 是任何一下打中(普攻和技能都算); basic 只有普通攻击打中才另涨这一项(地面连击 / 空中攻击 / 跑攻,
## 女战士的战意靠它), 技能打中的不算
const GAIN_SOURCES := ["hit", "kill", "hurt", "cast", "per_second", "basic"]
## 特殊能力条那一块里可以写的字段
const SPECIAL_KEYS := ["name", "max", "color", "gain", "decay", "bands", "overheat", "bloodthirst"]
## 渴战那一块里可以写的字段
const BLOODTHIRST_KEYS := ["time", "damage", "attack_speed", "move_speed", "lifesteal", "weaken", "counter"]
const COUNTER_KEYS := ["will", "extend", "recover"]

static var _max_level := 1
## 经验表: 第 i 项 = 从 i+1 级升到 i+2 级要的经验
static var _exp_table: PackedInt32Array = []
static var _gap_free := 0
static var _gap_per_level := 0.0
static var _gap_floor := 0.0
static var _level_sp := 0
static var _level_restore := true
## STATS 里的键 -> {"base": 1 级的值, "per_level": 每升一级加多少}
static var _stats: Dictionary = {}
## REGEN 里的键 -> {"base": 1 级时每秒回多少, "per_level": 每升一级每秒多回多少}
static var _regen: Dictionary = {}
## 特性技能的点数(TP): 从 tp_from 级起每升一级给 tp_per_level 点; tp_from 是 0 = 不给
static var _tp_from := 0
static var _tp_per_level := 0
## DERIVED 里的键 -> 除数
static var _divisors: Dictionary = {}
## 怪物每高一级, 经验多几成(怪物 1 级时的经验在怪物表里, 见 MonsterDef.exp)
static var _monster_exp_per_level := 0.0
## 人物的基础暴击率(%), 物理 / 魔法分开; 暴击伤害的基数(%)
static var _crit_physical := 0.0
static var _crit_magic := 0.0
static var _crit_damage := DEFAULT_CRIT_DAMAGE
## 背击 / 浮空的全局加成(%): 打中背对着自己的 / 空中的目标时伤害加这么多, 判定段自己写的加在这上面(见 back_bonus / aerial_bonus; 任务 78)
static var _back_bonus := DEFAULT_BACK_BONUS
static var _aerial_bonus := DEFAULT_AERIAL_BONUS
## 等级压制: 高出 _supp_free 级以内不扣命中, 再每级扣 _supp_per_level, 最多扣 _supp_max(经验表的等级差是另一组, 见 exp.gap)
static var _supp_free := 0
static var _supp_per_level := 0.0
static var _supp_max := 0.0
## (属强 - 属抗) 每多少点, 带属性的攻击伤害 ±100%
static var _element_divisor := DEFAULT_ELEMENT_DIVISOR
## 属性自带的附加效果(任务 66): 属性的 id(fire / ice / light / dark)-> {"ails": [要掷的异常状态, 写法同判定段上的 ailment], "pierce": 几率, "burn_crit": 加几点暴击率};
## 没写的属性不在里面(见 element_effect)。人物这一边带属性的攻击都自带; 怪物这一边的招写了 element_effects 的才自带(任务 77)
static var _element_effects: Dictionary = {}
## 异常状态: 抗性到了它就免疫 / 异常等级每差一级, 发动几率差几个百分点 / 目标比异常等级高出这么多级就免疫 / 控制类的持续时间每差一级差几个百分点
static var _ailment_immune := DEFAULT_AILMENT_IMMUNE
static var _ailment_chance := DEFAULT_AILMENT_CHANCE
static var _ailment_gap := DEFAULT_AILMENT_GAP
static var _ailment_time := DEFAULT_AILMENT_TIME
## 护盾的默认盾值: SHIELD_IDS 里的键 -> 没写盾值的这种护盾一共能吸收多少对得上的伤害
static var _shield_amount: Dictionary = {}
## 连击数的窗口(秒): 最后一下打中之后这么久不再打中就归零
static var _combo_timeout := DEFAULT_COMBO_TIMEOUT
## 受击圆的半径的默认值(像素, 任务 64): 职业链上没写 hurt_radius 的职业的人物用的(任务 75, 见 JobDB.hurt_radius; 怪物 / 可破坏物用自己表里的 hurt_radius,
## 不写取占地宽度的一半, 不看这里; 怪物表不写 attack_range 的怪算最长的一招时加的也是它, 见 MonsterDB._longest_reach); 判定段不写 area 时在地上的默认纵深(像素)
static var _hurt_radius := DEFAULT_HURT_RADIUS
static var _hit_depth := DEFAULT_HIT_DEPTH
## 冷却缩减的上限(%): 冷却缩减 + 冷却恢复速度合起来最多缩掉这么多(任务 67)
static var _cooldown_cap := DEFAULT_COOLDOWN_CAP
## 伤害减免的上限(%): 各处的 dmg_reduce 加起来最多减掉这么多(负的不夹; 任务 79)
static var _reduction_cap := DEFAULT_REDUCTION_CAP
## 人物的基础移动速度(像素 / 秒)
static var _move_speed := DEFAULT_MOVE_SPEED
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		_fail("读不到配置文件 %s" % PATH)
	else:
		var data = JSON.parse_string(f.get_as_text())
		if not (data is Dictionary):
			_fail("%s 不是一个 JSON 对象" % PATH)
		else:
			_parse(data)
	for e in errors:
		push_warning("CharacterDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_max_level = 1
	_exp_table = PackedInt32Array()
	_gap_free = 0
	_gap_per_level = 0.0
	_gap_floor = 0.0
	_level_sp = 0
	_level_restore = true
	_stats.clear()
	_regen.clear()
	_tp_from = 0
	_tp_per_level = 0
	_divisors.clear()
	_monster_exp_per_level = 0.0
	_crit_physical = 0.0
	_crit_magic = 0.0
	_crit_damage = DEFAULT_CRIT_DAMAGE
	_back_bonus = DEFAULT_BACK_BONUS
	_aerial_bonus = DEFAULT_AERIAL_BONUS
	_supp_free = 0
	_supp_per_level = 0.0
	_supp_max = 0.0
	_element_divisor = DEFAULT_ELEMENT_DIVISOR
	_element_effects.clear()
	_ailment_immune = DEFAULT_AILMENT_IMMUNE
	_ailment_chance = DEFAULT_AILMENT_CHANCE
	_ailment_gap = DEFAULT_AILMENT_GAP
	_ailment_time = DEFAULT_AILMENT_TIME
	_shield_amount.clear()
	_combo_timeout = DEFAULT_COMBO_TIMEOUT
	_hurt_radius = DEFAULT_HURT_RADIUS
	_hit_depth = DEFAULT_HIT_DEPTH
	_move_speed = DEFAULT_MOVE_SPEED
	_reduction_cap = DEFAULT_REDUCTION_CAP
	errors = PackedStringArray()
	_loaded = false

# ---------------------------------------------------------------- 校验用的小工具
static func _pretty(x: float) -> String:
	return str(int(x)) if x == floorf(x) else str(x)

## v 是不是一个数(min_value 是 -INF 时), 或者 >= min_value 的数; 不是就记一条错误并返回 fallback
static func _number(v, where: String, min_value: float, fallback: float) -> float:
	if v is bool or not (v is int or v is float) or not is_finite(float(v)) or float(v) < min_value:
		_fail("%s 要是一个%s数: '%s'" % [where, "" if min_value == -INF else " >= %s 的" % _pretty(min_value), str(v)])
		return fallback
	return float(v)

## v 是不是 0 ~ 1 之间的数; 不是就记一条错误并返回 fallback
static func _fraction(v, where: String, fallback: float) -> float:
	if v is bool or not (v is int or v is float) or not is_finite(float(v)) or float(v) < 0.0 or float(v) > 1.0:
		_fail("%s 要是 0 ~ 1 的数: '%s'" % [where, str(v)])
		return fallback
	return float(v)

## v 是不是一个 >= min_value 的整数; 不是就记一条错误并返回 fallback
static func _whole(v, where: String, min_value: int, fallback: int) -> int:
	if ItemDB.whole_number(v, min_value):
		return int(v)
	_fail("%s 要是一个 >= %d 的整数: '%s'" % [where, min_value, str(v)])
	return fallback

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

## 某一块配置是不是一个对象; 不是就记一条错误并返回空字典
static func _block(data: Dictionary, key: String) -> Dictionary:
	var v = data.get(key, {})
	if not (v is Dictionary):
		_fail("缺少 %s(应该是一个对象)" % key)
		return {}
	return v

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["max_level", "move_speed", "exp", "level_up", "stats", "regen", "divisors", "monster_exp_per_level", "combat", "special"], "配置文件")   # special 有它自己的一条
	if data.has("special"):
		_fail("special(特殊能力条)不写在人物表里了: 它是职业的东西, 写在职业表 classes.json 的每一档职业上(见 JobDB)")
	_max_level = _whole(data.get("max_level", 1), "max_level", 1, 1)
	_move_speed = _number(data.get("move_speed", DEFAULT_MOVE_SPEED), "move_speed", -INF, DEFAULT_MOVE_SPEED)
	if _move_speed <= 0.0:
		_fail("move_speed 要 > 0(人物的基础移动速度, 像素 / 秒): '%s'" % str(data.get("move_speed")))
		_move_speed = DEFAULT_MOVE_SPEED

	var exp := _block(data, "exp")
	_check_keys(exp, ["to_next", "gap"], "exp")
	var table = exp.get("to_next", [])
	if not (table is Array):
		_fail("缺少 exp.to_next(经验表, 应该是一个数组)")
		table = []
	_exp_table = PackedInt32Array()
	for i in table.size():
		if ItemDB.whole_number(table[i], 1):
			_exp_table.append(int(table[i]))
		else:
			_fail("exp.to_next[%d] 要是一个 >= 1 的整数: '%s'" % [i, str(table[i])])
			_exp_table.append(1)
	if _exp_table.size() != _max_level - 1:
		_fail("exp.to_next 要有 max_level - 1 = %d 项(现在 %d 项): 第 i 项是从 i+1 级升到 i+2 级要的经验" % [_max_level - 1, _exp_table.size()])
		# 多出来的截掉; 不够的补上最后一项的值, 升级才走得下去
		while _exp_table.size() > _max_level - 1:
			_exp_table.remove_at(_exp_table.size() - 1)
		while _exp_table.size() < _max_level - 1:
			_exp_table.append(_exp_table[_exp_table.size() - 1] if not _exp_table.is_empty() else 1)
	var gap := _block(exp, "gap")
	_check_keys(gap, ["free", "per_level", "floor"], "exp.gap")
	_gap_free = _whole(gap.get("free", 0), "exp.gap.free", 0, 0)
	_gap_per_level = _fraction(gap.get("per_level", 0.0), "exp.gap.per_level", 0.0)
	_gap_floor = _fraction(gap.get("floor", 1.0), "exp.gap.floor", 1.0)

	var level_up := _block(data, "level_up")
	_check_keys(level_up, ["sp", "restore", "tp"], "level_up")
	_level_sp = _whole(level_up.get("sp", 0), "level_up.sp", 0, 0)
	var restore = level_up.get("restore", true)
	if restore is bool:
		_level_restore = restore
	else:
		_fail("level_up.restore 只能是 true / false: '%s'" % str(restore))
	_tp_from = 0
	_tp_per_level = 0
	if level_up.has("tp"):
		var tp = level_up["tp"]
		if tp is Dictionary:
			_check_keys(tp, ["from_level", "per_level"], "level_up.tp")
			_tp_from = _whole(tp.get("from_level", 1), "level_up.tp.from_level", 1, 1)
			_tp_per_level = _whole(tp.get("per_level", 1), "level_up.tp.per_level", 0, 0)
		else:
			_fail("level_up.tp 要是一个对象 {from_level, per_level}: '%s'" % str(tp))

	_stats.clear()
	var stats := _block(data, "stats")
	_check_keys(stats, STATS, "stats")
	for key in STATS:
		var raw = stats.get(key, {})
		if not (raw is Dictionary):
			if stats.has(key):
				_fail("stats.%s 不是一个对象: '%s'" % [key, str(raw)])
			raw = {}
		_check_keys(raw, ["base", "per_level"], "stats.%s" % key)
		_stats[key] = {
			"base": _number(raw.get("base", 0.0), "stats.%s.base" % key, 0.0, 0.0),
			"per_level": _number(raw.get("per_level", 0.0), "stats.%s.per_level" % key, 0.0, 0.0),
		}
	# 人物的攻击力和 HP MAX 不能是 0
	if float(_stats["attack"]["base"]) + float(_stats["attack"]["per_level"]) <= 0.0:
		_fail("stats.attack 的 base 和 per_level 不能都是 0(人物得有攻击力)")
	if float(_stats["hp"]["base"]) + float(_stats["hp"]["per_level"]) <= 0.0:
		_fail("stats.hp 的 base 和 per_level 不能都是 0(人物得有 HP)")
	var regen := _block(data, "regen")
	_check_keys(regen, REGEN, "regen")
	for key in REGEN:
		var raw = regen.get(key, {})
		if not (raw is Dictionary):
			if regen.has(key):
				_fail("regen.%s 不是一个对象: '%s'" % [key, str(raw)])
			raw = {}
		_check_keys(raw, ["base", "per_level"], "regen.%s" % key)
		_regen[key] = {
			"base": _number(raw.get("base", 0.0), "regen.%s.base" % key, 0.0, 0.0),
			"per_level": _number(raw.get("per_level", 0.0), "regen.%s.per_level" % key, 0.0, 0.0),
		}
	_divisors.clear()
	var divisors := _block(data, "divisors")
	_check_keys(divisors, DERIVED.keys(), "divisors")
	for key in DERIVED:
		var d := _number(divisors.get(key, DEFAULT_DIVISOR), "divisors.%s" % key, -INF, DEFAULT_DIVISOR)
		if d <= 0.0:
			_fail("divisors.%s 要 > 0: '%s'" % [key, str(divisors.get(key))])
			d = DEFAULT_DIVISOR
		_divisors[key] = d

	_monster_exp_per_level = _number(data.get("monster_exp_per_level", 0.0), "monster_exp_per_level", 0.0, 0.0)
	_parse_combat(data.get("combat", null))

## combat 那一块(可选): 基础暴击率、暴击伤害的基数、等级压制、属强、异常状态、护盾的默认盾值、连击数的窗口、纵轴判定的默认值(任务 64)、冷却缩减的上限(任务 67)、
## 伤害减免的上限(任务 79)。整个不写 = 基础暴击 0、暴击伤害 150%、不压制、属强 22 点 10%、异常状态用 DNF 的默认值、两种护盾的默认盾值都是 100、连击数 3 秒归零、
## 受击圆的半径 32 / 判定段的默认纵深 64、冷却最多缩减 70%、伤害最多减免 75%; 里面的值写坏了换成能用的
static func _parse_combat(v) -> void:
	_crit_physical = 0.0
	_crit_magic = 0.0
	_crit_damage = DEFAULT_CRIT_DAMAGE
	_back_bonus = DEFAULT_BACK_BONUS
	_aerial_bonus = DEFAULT_AERIAL_BONUS
	_supp_free = 0
	_supp_per_level = 0.0
	_supp_max = 0.0
	_element_divisor = DEFAULT_ELEMENT_DIVISOR
	_ailment_immune = DEFAULT_AILMENT_IMMUNE
	_ailment_chance = DEFAULT_AILMENT_CHANCE
	_ailment_gap = DEFAULT_AILMENT_GAP
	_ailment_time = DEFAULT_AILMENT_TIME
	_combo_timeout = DEFAULT_COMBO_TIMEOUT
	_hurt_radius = DEFAULT_HURT_RADIUS
	_hit_depth = DEFAULT_HIT_DEPTH
	_cooldown_cap = DEFAULT_COOLDOWN_CAP
	_reduction_cap = DEFAULT_REDUCTION_CAP
	if v == null:
		return
	if not (v is Dictionary):
		_fail("combat 不是一个对象: '%s'" % str(v))
		return
	_check_keys(v, ["crit", "accuracy", "element", "ailment", "shield", "combo", "area", "cooldown", "bonus", "damage_reduction"], "combat")
	var crit := _block(v, "crit")
	_check_keys(crit, ["physical", "magic", "damage"], "combat.crit")
	_crit_physical = _number(crit.get("physical", 0.0), "combat.crit.physical", 0.0, 0.0)
	_crit_magic = _number(crit.get("magic", 0.0), "combat.crit.magic", 0.0, 0.0)
	_crit_damage = _number(crit.get("damage", DEFAULT_CRIT_DAMAGE), "combat.crit.damage", -INF, DEFAULT_CRIT_DAMAGE)
	if _crit_damage <= 0.0:
		_fail("combat.crit.damage 要 > 0(暴击伤害的基数, 150 = 1.5 倍): '%s'" % str(crit.get("damage")))
		_crit_damage = DEFAULT_CRIT_DAMAGE
	# 背击 / 浮空的全局加成(任务 78): 不写 / 写坏了是 0(端游那样没有自带的加成); 写负的也当没写
	var bonus := _block(v, "bonus")
	_check_keys(bonus, ["back", "aerial"], "combat.bonus")
	_back_bonus = _number(bonus.get("back", DEFAULT_BACK_BONUS), "combat.bonus.back", 0.0, DEFAULT_BACK_BONUS)
	_aerial_bonus = _number(bonus.get("aerial", DEFAULT_AERIAL_BONUS), "combat.bonus.aerial", 0.0, DEFAULT_AERIAL_BONUS)
	var accuracy := _block(v, "accuracy")
	_check_keys(accuracy, ["gap"], "combat.accuracy")
	var gap := _block(accuracy, "gap")
	_check_keys(gap, ["free", "per_level", "max"], "combat.accuracy.gap")
	_supp_free = _whole(gap.get("free", 0), "combat.accuracy.gap.free", 0, 0)
	_supp_per_level = _number(gap.get("per_level", 0.0), "combat.accuracy.gap.per_level", 0.0, 0.0)
	_supp_max = _number(gap.get("max", 0.0), "combat.accuracy.gap.max", 0.0, 0.0)
	var element := _block(v, "element")
	_check_keys(element, ["divisor", "effects"], "combat.element")
	_element_divisor = _number(element.get("divisor", DEFAULT_ELEMENT_DIVISOR), "combat.element.divisor", -INF, DEFAULT_ELEMENT_DIVISOR)
	if _element_divisor <= 0.0:
		_fail("combat.element.divisor 要 > 0(属强 - 属抗每多少点伤害 ±100%%, 220 = 22 点 10%%): '%s'" % str(element.get("divisor")))
		_element_divisor = DEFAULT_ELEMENT_DIVISOR
	_parse_element_effects(element.get("effects", null))
	var ailment := _block(v, "ailment")
	_check_keys(ailment, ["immune", "level_chance", "immune_gap", "level_time"], "combat.ailment")
	_ailment_immune = _number(ailment.get("immune", DEFAULT_AILMENT_IMMUNE), "combat.ailment.immune", -INF, DEFAULT_AILMENT_IMMUNE)
	if _ailment_immune <= 0.0:
		_fail("combat.ailment.immune 要 > 0(异常抗性到了它就免疫): '%s'" % str(ailment.get("immune")))
		_ailment_immune = DEFAULT_AILMENT_IMMUNE
	_ailment_chance = _number(ailment.get("level_chance", DEFAULT_AILMENT_CHANCE), "combat.ailment.level_chance", 0.0, DEFAULT_AILMENT_CHANCE)
	_ailment_gap = _whole(ailment.get("immune_gap", DEFAULT_AILMENT_GAP), "combat.ailment.immune_gap", 1, DEFAULT_AILMENT_GAP)
	_ailment_time = _number(ailment.get("level_time", DEFAULT_AILMENT_TIME), "combat.ailment.level_time", 0.0, DEFAULT_AILMENT_TIME)
	_shield_amount.clear()
	var shield := _block(v, "shield")
	_check_keys(shield, SHIELD_IDS, "combat.shield")
	for id in SHIELD_IDS:
		var amount := _number(shield.get(id, DEFAULT_SHIELD_AMOUNT), "combat.shield.%s" % id, 0.0, DEFAULT_SHIELD_AMOUNT)
		if amount <= 0.0:
			_fail("combat.shield.%s 要 > 0(没写盾值的这种护盾一共能吸收多少伤害): '%s'" % [id, str(shield.get(id))])
			amount = DEFAULT_SHIELD_AMOUNT
		_shield_amount[id] = amount
	var combo := _block(v, "combo")
	_check_keys(combo, ["timeout"], "combat.combo")
	_combo_timeout = _number(combo.get("timeout", DEFAULT_COMBO_TIMEOUT), "combat.combo.timeout", -INF, DEFAULT_COMBO_TIMEOUT)
	if _combo_timeout <= 0.0:
		_fail("combat.combo.timeout 要 > 0(最后一下打中之后这么多秒不再打中, 连击数就归零): '%s'" % str(combo.get("timeout")))
		_combo_timeout = DEFAULT_COMBO_TIMEOUT
	var area := _block(v, "area")
	_check_keys(area, ["hurt_radius", "depth"], "combat.area")
	_hurt_radius = _number(area.get("hurt_radius", DEFAULT_HURT_RADIUS), "combat.area.hurt_radius", -INF, DEFAULT_HURT_RADIUS)
	if _hurt_radius <= 0.0:
		_fail("combat.area.hurt_radius 要 > 0(受击圆的半径, 像素): '%s'" % str(area.get("hurt_radius")))
		_hurt_radius = DEFAULT_HURT_RADIUS
	_hit_depth = _number(area.get("depth", DEFAULT_HIT_DEPTH), "combat.area.depth", -INF, DEFAULT_HIT_DEPTH)
	if _hit_depth <= 0.0:
		_fail("combat.area.depth 要 > 0(判定段在地上的默认纵深, 像素): '%s'" % str(area.get("depth")))
		_hit_depth = DEFAULT_HIT_DEPTH
	var cooldown := _block(v, "cooldown")
	_check_keys(cooldown, ["max_reduction"], "combat.cooldown")
	_cooldown_cap = _number(cooldown.get("max_reduction", DEFAULT_COOLDOWN_CAP), "combat.cooldown.max_reduction", -INF, DEFAULT_COOLDOWN_CAP)
	if _cooldown_cap < 0.0 or _cooldown_cap >= 100.0:
		_fail("combat.cooldown.max_reduction 要在 0 ~ 100 之间(冷却缩减 + 冷却恢复速度合起来最多缩掉百分之几, DNF 是 70): '%s'" % str(cooldown.get("max_reduction")))
		_cooldown_cap = DEFAULT_COOLDOWN_CAP
	# 伤害减免的上限(任务 79): 不写 75(和 DNF 一样); 写坏了(不是数 / 不在 0 ~ 100 之间)换成 75
	var reduction := _block(v, "damage_reduction")
	_check_keys(reduction, REDUCTION_KEYS, "combat.damage_reduction")
	_reduction_cap = _number(reduction.get("max", DEFAULT_REDUCTION_CAP), "combat.damage_reduction.max", -INF, DEFAULT_REDUCTION_CAP)
	if _reduction_cap < 0.0 or _reduction_cap >= 100.0:
		_fail("combat.damage_reduction.max 要在 0 ~ 100 之间(伤害减免合起来最多减掉百分之几, DNF 是 75): '%s'" % str(reduction.get("max")))
		_reduction_cap = DEFAULT_REDUCTION_CAP

## 配置里写的护盾(技能 / 药水的 buff 里的 shield、怪物条目的 shield), 读成 ShieldSpec 的列表(按配置里的顺序、种类不重复):
##   "physical" / "magic"                       只写种类: 盾值用默认值(combat.shield), 1 层
##   ["magic", "physical"]                      两种都有, 盾值都是默认值
##   {"kind": "physical", "amount": 200}        带盾值; kind 也可以是数组, amount 不写用默认值
##   {"kind": "magic", "hits": 3}               按次数的盾(任务 80): 挡 3 下, 每一下整个挡下
##   {"kind": "physical", "layers": 3, "amount": 200} / {"kind": "magic", "layers": 2, "hits": 3}   多层(任务 80): 每一层一份上限, 外层先用
## 盾值交给 amount_of(raw, where) 去读(返回 Scaled): 技能 / 特性的按等级线性、药水 / 怪物的是固定的数, 规则各在各自的表里(SkillDB / ItemDB / MonsterDB / TraitDB)。
## 次数 / 层数交给 count_of(raw, where) 去读(返回 Scaled, 写坏了是 null): 各表拿 count_value 绑上自己的最高等级(技能 / 特性能按级写, 别的不能), 见下面。
## amount 和 hits 只能写一个(两种护盾: 按盾值的 / 按次数的), 写了两个报错、这一个不收。
## lasting = 常驻来源的护盾(装备 / 被动技能 / 特性, 任务 81): 对象里还能写 time / cooldown / on(见 _shield_life), 读进 ShieldSpec 的 time / cooldown / on_hit;
## 别的来源传 false(不写), 写了这三个是"不认识的字段"。
## 种类写错了 / 对象里少了 kind 交给 fail 报, 那一种不收。发现的配置问题交给 fail 去报——这是哪个表的东西就记进哪个表的 errors, 这里不记 CharacterDB 的
static func parse_shields(v, where: String, fail: Callable, amount_of: Callable, count_of: Callable, lasting := false) -> Array[ShieldSpec]:
	var raw = v
	var raw_amount = null
	var raw_hits = null
	var raw_layers = null
	var life := {"time": 0.0, "cooldown": 0.0, "on_hit": false}
	if v is Dictionary:
		var keys: Array = SHIELD_SPEC_KEYS + SHIELD_LASTING_KEYS if lasting else SHIELD_SPEC_KEYS
		for k in v:
			if not keys.has(k):
				fail.call("%s 里有不认识的字段 '%s'(可以用的是 [%s])" % [where, str(k), ", ".join(keys)])
		if lasting:
			life = _shield_life(v, where, fail)
		raw = v.get("kind", null)
		raw_amount = v.get("amount", null)
		raw_hits = v.get("hits", null)
		raw_layers = v.get("layers", null)
		if raw == null:
			fail.call("%s 要有 kind(护盾的种类)" % where)
			return []
		if raw_amount != null and raw_hits != null:
			fail.call("%s 的 amount(盾值)和 hits(次数)只能写一个: 按盾值的盾写 amount, 按次数的盾写 hits" % where)
			return []
	var list: Array = raw if raw is Array else [raw]
	var out: Array[ShieldSpec] = []
	for e in list:
		if e is Dictionary:
			# 数组里也能混着写对象(任务 81): 每一个对象照上面的读法读, 同一种的还是只有一份
			for one: ShieldSpec in parse_shields(e, where, fail, amount_of, count_of, lasting):
				if not _has_shield_kind(out, one.kind):
					out.append(one)
			continue
		if not SHIELD_IDS.has(e):
			fail.call("%s 只能是 %s 里的一个(护盾的种类, 也可以写成数组): '%s'" % [where if not (v is Dictionary) else "%s 的 kind" % where, " / ".join(SHIELD_IDS), str(e)])
			continue
		var kind := SHIELD_IDS.find(e)
		if _has_shield_kind(out, kind):
			continue   # 同一种护盾只有一份
		var by_hits := raw_hits != null
		var hits: SkillDef.Scaled = count_of.call(raw_hits, "%s 的 hits" % where) if by_hits else null
		var amount: SkillDef.Scaled = null if by_hits else amount_of.call(raw_amount if raw_amount != null else shield_amount(kind), where)
		var layers: SkillDef.Scaled = count_of.call(raw_layers, "%s 的 layers" % where) if raw_layers != null else _fixed(1.0)
		if (hits == null and amount == null) or layers == null:
			continue   # 盾值 / 次数 / 层数写坏了(读的那一方已经报过): 这个护盾不收
		var spec := ShieldSpec.new()
		spec.kind = kind
		spec.amount = amount
		spec.hits = hits
		spec.layers = layers
		spec.time = float(life["time"])
		spec.cooldown = float(life["cooldown"])
		spec.on_hit = bool(life["on_hit"])
		out.append(spec)
	return out

## 常驻来源的护盾(任务 81)多写的三个数(对象里的 time / cooldown / on, 读法见 parse_shields): time 持续几秒(> 0; 不写 = 没有时间限制)、
## cooldown 没了之后几秒内不再挂(>= 0; 不写 = 0)、on 写 "hit" = 挨了一下才挂(不写 = 来源生效 / 冷却一完就挂)。写坏了交给 fail 报、那一个当没写
static func _shield_life(v: Dictionary, where: String, fail: Callable) -> Dictionary:
	var life := {"time": 0.0, "cooldown": 0.0, "on_hit": false}
	if v.has("time"):
		if ItemDB._positive(v["time"]):
			life["time"] = float(v["time"])
		else:
			fail.call("%s 的 time 要是一个大于 0 的数(护盾挂上之后持续几秒; 不写 = 没有时间限制): '%s'" % [where, _shown(v["time"])])
	if v.has("cooldown"):
		var c = v["cooldown"]
		if not (c is bool) and (c is int or c is float) and is_finite(float(c)) and float(c) >= 0.0:
			life["cooldown"] = float(c)
		else:
			fail.call("%s 的 cooldown 要是一个 >= 0 的数(护盾没了之后几秒内不再挂; 不写 = 0): '%s'" % [where, _shown(c)])
	if v.has("on"):
		if v["on"] is String and v["on"] == "hit":
			life["on_hit"] = true
		else:
			fail.call("%s 的 on 只能是 hit(挨了一下才挂上; 不写 = 来源生效 / 冷却一完就挂): '%s'" % [where, str(v["on"])])
	return life

## 一个每一级都一样的数(药水 / 怪物表的盾值、没写 layers 时的 1 层)
static func _fixed(value: float) -> SkillDef.Scaled:
	var s := SkillDef.Scaled.new()
	s.base = value
	return s

## 护盾的次数 / 层数(配置里的 hits / layers, 读法见 parse_shields): >= 1 的整数。max_rank > 1 的是技能的 value——数, 或者 [1 级的值, 每级加多少],
## 每一级都要是 >= 1 的整数, 每级加的是 >= 0 的整数(挡的下数 / 层数只增不减)。写坏了交给 fail 报(记进那个表的 errors), 返回 null = 这个数不收。
## 技能表拿它 bind 上技能的最高等级, 药水 / 怪物表直接用(max_rank 是 1: 只收一个数)
static func count_value(v, where: String, fail: Callable, max_rank := 1) -> SkillDef.Scaled:
	var base = v
	var step = 0
	if v is Array:
		if max_rank <= 1:
			fail.call("%s 要是一个 >= 1 的整数: '%s'" % [where, str(v)])
			return null   # 只有技能的能写成对(最高等级 > 1), 药水 / 怪物表的只收一个数
		if v.size() != 2:
			fail.call("%s 要是一个数, 或者 [1 级的值, 每级加多少]: '%s'" % [where, str(v)])
			return null
		base = v[0]
		step = v[1]
	if not ItemDB.whole_number(base, 1):
		fail.call("%s 在 1 级的值 要是一个 >= 1 的整数: '%s'" % [where, _shown(base)])
		return null
	if not ItemDB.whole_number(step, 0):
		fail.call("%s 的每级增量 要是一个 >= 0 的整数: '%s'" % [where, _shown(step)])
		return null
	# 1 级的值 >= 1、每级加的是 >= 0 的整数, 每一级就都是 >= 1 的整数(最高级那一级不用再查)
	var s := SkillDef.Scaled.new()
	s.base = float(base)
	s.step = float(step)
	return s

## 报错里印一个数(写坏了的可能是别的类型): 整数不带 ".0"(JSON 读出来的 3 是 3.0), 别的类型照 str
static func _shown(x) -> String:
	if not (x is int or x is float) or not is_finite(float(x)):
		return str(x)
	return str(int(x)) if float(x) == floorf(float(x)) else str(x)

static func _has_shield_kind(list: Array[ShieldSpec], kind: int) -> bool:
	for s in list:
		if s.kind == kind:
			return true
	return false

## 特殊能力条那一块(职业表里每一档职业的 special, 见 JobDB; 报错的时候写 where)。where = "classes[3] 'berserker' 的 special" 这种。
## 发现的配置问题交给 fail(一条文字)去报——这是哪个表的东西就记进哪个表的 errors, 这里不记 CharacterDB 的。
## 不是一个对象时当作没有特殊能力(返回 null); 里面的值写坏了换成能用的(上限换成 100, 颜色换成白色)
static func parse_special(v, where: String, fail: Callable) -> Special:
	if not (v is Dictionary):
		fail.call("%s 不是一个对象: '%s'" % [where, str(v)])
		return null
	for k in v:
		if not SPECIAL_KEYS.has(k):
			fail.call("%s 里有不认识的字段 '%s'(可以用的是 [%s])" % [where, str(k), ", ".join(SPECIAL_KEYS)])
	var s := Special.new()
	s.name = str(v.get("name", ""))
	if s.name == "":
		fail.call("%s 要有 name(特殊能力的名字, 写英文)" % where)
	var max_value := _special_number(v.get("max", 0.0), "%s.max" % where, fail)
	if max_value <= 0.0:
		fail.call("%s.max 要 > 0: '%s'" % [where, str(v.get("max"))])
		max_value = 100.0
	s.max = max_value
	var hex := str(v.get("color", "#ffffff"))
	if Color.html_is_valid(hex):
		s.color = Color(hex)
	else:
		fail.call("%s.color 不是 #rrggbb: '%s'" % [where, hex])
	var gain = v.get("gain", {})
	if not (gain is Dictionary):
		fail.call("%s.gain 不是一个对象: '%s'" % [where, str(gain)])
		gain = {}
	for k in gain:
		if not GAIN_SOURCES.has(k):
			fail.call("%s.gain 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(GAIN_SOURCES)])
	var any := false
	for key in GAIN_SOURCES:
		var amount := _special_number(gain.get(key, 0.0), "%s.gain.%s" % [where, key], fail)
		s.gain[key] = amount
		any = any or amount > 0.0
	if not any:
		fail.call("%s.gain 里至少要有一项 > 0(不然这条永远是空的)" % where)
	var decay = v.get("decay", {})
	if not (decay is Dictionary):
		fail.call("%s.decay 不是一个对象: '%s'" % [where, str(decay)])
		decay = {}
	for k in decay:
		if not ["after", "per_second"].has(k):
			fail.call("%s.decay 里有不认识的字段 '%s'(可以用的是 [after, per_second])" % [where, str(k)])
	s.decay_after = _special_number(decay.get("after", 0.0), "%s.decay.after" % where, fail)
	s.decay_per_second = _special_number(decay.get("per_second", 0.0), "%s.decay.per_second" % where, fail)
	if v.has("bands"):
		s.bands = _parse_bands(v["bands"], "%s.bands" % where, fail)
	if v.has("overheat"):
		s.overheat = _parse_overheat(v["overheat"], "%s.overheat" % where, fail)
	if v.has("bloodthirst"):
		s.bloodthirst = _parse_bloodthirst(v["bloodthirst"], "%s.bloodthirst" % where, fail)
	if s.overheat != null and s.bloodthirst != null:
		# 条涨满了只进一种状态: 过热是先有的规矩, 留着它; 两块都写是写错了
		fail.call("%s 里 overheat 和 bloodthirst 不能都写(条涨满了只进一种状态): bloodthirst 先当没写" % where)
		s.bloodthirst = null
	return s

## 特殊能力条的档位(职业表里 special.bands): [{up_to, damage}, ...], 从低到高(见 Special.Band)。
## up_to 一档要比一档高(第一档 > 0), 最后一档正好是 100——不然有的温度落在哪一档都不是: 哪一处写坏了都报出来,
## 有一处坏的整块不要(返回空的 = 不按档位改伤害)
static func _parse_bands(v, where: String, fail: Callable) -> Array[Special.Band]:
	if not (v is Array):
		fail.call("%s 不是一个数组 [{up_to, damage}, ...]: '%s'" % [where, str(v)])
		return []
	if v.is_empty():
		fail.call("%s 至少要有一档" % where)
		return []
	var out: Array[Special.Band] = []
	var ok := true
	var top := 0.0
	var last_written = null   # 最后一档(读得懂的那几档里最后一个)的 up_to 在配置里写的原样, 报错的时候印它
	for i in v.size():
		var raw = v[i]
		var at := "%s[%d]" % [where, i]
		if not (raw is Dictionary):
			fail.call("%s 不是一个对象 {up_to, damage}: '%s'" % [at, str(raw)])
			ok = false
			continue
		for k in raw:
			if not ["up_to", "damage"].has(k):
				fail.call("%s 里有不认识的字段 '%s'(可以用的是 [up_to, damage])" % [at, str(k)])
		var band := Special.Band.new()
		var damage = raw.get("damage", 100.0)
		if not _is_num(damage) or float(damage) < 0.0:
			fail.call("%s.damage 要是一个 >= 0 的数(这一档里人物的伤害是百分之几): '%s'" % [at, str(damage)])
			ok = false
		else:
			band.damage = float(damage)
		var up_to = raw.get("up_to")
		if not _is_num(up_to):
			fail.call("%s.up_to 要是一个数(这一档到上限的百分之几为止): '%s'" % [at, str(up_to)])
			ok = false
			continue
		band.up_to = float(up_to)
		if band.up_to <= top:
			fail.call("%s.up_to 要一档比一档高(第一档要 > 0): '%s'" % [at, str(up_to)])
			ok = false
		top = band.up_to
		last_written = up_to
		out.append(band)
	if not out.is_empty() and out[out.size() - 1].up_to != 100.0:
		fail.call("%s 最后一档的 up_to 要正好是 100: '%s'" % [where, str(last_written)])
		ok = false
	if not ok:
		out.clear()
	return out

## 过热那一块(职业表里 special.overheat): {time, damage, cool_to}(见 Special.Overheat)。
## 不是一个对象 / time 写坏了的整块不要(返回 null = 涨满了也不过热): 过热多久是它的头一项; damage / cool_to 写坏了换成默认值
static func _parse_overheat(v, where: String, fail: Callable) -> Special.Overheat:
	if not (v is Dictionary):
		fail.call("%s 不是一个对象 {time, damage, cool_to}: '%s'" % [where, str(v)])
		return null
	for k in v:
		if not ["time", "damage", "cool_to"].has(k):
			fail.call("%s 里有不认识的字段 '%s'(可以用的是 [time, damage, cool_to])" % [where, str(k)])
	var time = v.get("time", 0.0)
	if not _is_num(time) or float(time) <= 0.0:
		fail.call("%s.time 要是一个 > 0 的数(过热几秒): '%s'" % [where, str(time)])
		return null
	var o := Special.Overheat.new()
	o.time = float(time)
	var damage = v.get("damage", 100.0)
	if not _is_num(damage) or float(damage) < 0.0:
		fail.call("%s.damage 要是一个 >= 0 的数(过热期间普通攻击的伤害是百分之几): '%s'" % [where, str(damage)])
	else:
		o.damage = float(damage)
	var cool = v.get("cool_to", 0.0)
	if not _is_num(cool) or float(cool) < 0.0 or float(cool) >= 100.0:
		fail.call("%s.cool_to 要是一个 >= 0、不到 100 的数(退热之后温度回到上限的百分之几; 是 100 的话刚退热又过热): '%s'" % [where, str(cool)])
	else:
		o.cool_to = float(cool)
	return o

## 渴战那一块(职业表里 special.bloodthirst): {time, damage, attack_speed, move_speed, lifesteal, weaken, counter}(见 Special.Bloodthirst)。
## 不是一个对象 / time 写坏了的整块不要(返回 null = 涨满了什么都不进): 渴战多久是它的头一项; 别的百分之几写坏了换成默认值(100 = 不变, 不吸)
static func _parse_bloodthirst(v, where: String, fail: Callable) -> Special.Bloodthirst:
	if not (v is Dictionary):
		fail.call("%s 不是一个对象 {time, damage, attack_speed, move_speed, lifesteal, weaken}: '%s'" % [where, str(v)])
		return null
	for k in v:
		if not BLOODTHIRST_KEYS.has(k):
			fail.call("%s 里有不认识的字段 '%s'(可以用的是 [%s])" % [where, str(k), ", ".join(BLOODTHIRST_KEYS)])
	var time = v.get("time", 0.0)
	if not _is_num(time) or float(time) <= 0.0:
		fail.call("%s.time 要是一个 > 0 的数(渴战几秒): '%s'" % [where, str(time)])
		return null
	var b := Special.Bloodthirst.new()
	b.time = float(time)
	b.damage = _percent(v.get("damage", 100.0), "%s.damage" % where, "渴战中人物的伤害是百分之几", 100.0, fail)
	b.attack_speed = _percent(v.get("attack_speed", 100.0), "%s.attack_speed" % where, "渴战中人物的攻击速度是百分之几", 100.0, fail)
	b.move_speed = _percent(v.get("move_speed", 100.0), "%s.move_speed" % where, "渴战中人物的移动速度是百分之几", 100.0, fail)
	b.lifesteal = _percent(v.get("lifesteal", 0.0), "%s.lifesteal" % where, "渴战中打中一下回实际伤害的百分之几(吸血)", 0.0, fail)
	if v.has("weaken"):
		b.weaken = _parse_weaken(v["weaken"], "%s.weaken" % where, fail)
	if v.has("counter"):
		b.counter = _parse_counter(v["counter"], "%s.counter" % where, fail)
	return b

## 迎击分别给战意点数、延长渴战秒数、缩短虚弱秒数。三档必须齐全。
static func _parse_counter(v, where: String, fail: Callable) -> Special.Counter:
	if not v is Dictionary:
		fail.call("%s 要是一个对象" % where)
		return null
	for key in v:
		if not COUNTER_KEYS.has(key):
			fail.call("%s 里有不认识的字段 '%s'" % [where, str(key)])
			return null
	for key in COUNTER_KEYS:
		var n = v.get(key)
		if not _is_num(n) or float(n) <= 0.0:
			fail.call("%s.%s 要是一个 > 0 的数" % [where, key])
			return null
	var counter := Special.Counter.new()
	counter.will = float(v.will)
	counter.extend = float(v.extend)
	counter.recover = float(v.recover)
	return counter

## 虚弱那一块(职业表里 special.bloodthirst.weaken): {time, damage, speed}(见 Special.Weaken)。
## 不是一个对象 / time 写坏了的整块不要(返回 null = 渴战完了直接回正常); damage / speed 写坏了换成 100
static func _parse_weaken(v, where: String, fail: Callable) -> Special.Weaken:
	if not (v is Dictionary):
		fail.call("%s 不是一个对象 {time, damage, speed}: '%s'" % [where, str(v)])
		return null
	for k in v:
		if not ["time", "damage", "speed"].has(k):
			fail.call("%s 里有不认识的字段 '%s'(可以用的是 [time, damage, speed])" % [where, str(k)])
	var time = v.get("time", 0.0)
	if not _is_num(time) or float(time) <= 0.0:
		fail.call("%s.time 要是一个 > 0 的数(虚弱几秒): '%s'" % [where, str(time)])
		return null
	var w := Special.Weaken.new()
	w.time = float(time)
	w.damage = _percent(v.get("damage", 100.0), "%s.damage" % where, "虚弱中人物的伤害是百分之几", 100.0, fail)
	w.speed = _percent(v.get("speed", 100.0), "%s.speed" % where, "虚弱中人物的攻击速度和移动速度是百分之几", 100.0, fail)
	return w

## 渴战 / 虚弱那一块里的一个百分之几: 不写用 fallback; 写了就要是有限的数、>= 0, 不然交给 fail 报、也用 fallback。
## what 接在报错的那句话里(这一项是什么)
static func _percent(v, where: String, what: String, fallback: float, fail: Callable) -> float:
	if not _is_num(v) or float(v) < 0.0:
		fail.call("%s 要是一个 >= 0 的数(%s): '%s'" % [where, what, str(v)])
		return fallback
	return float(v)

## 是不是一个有限的数(true / false 不算)
static func _is_num(v) -> bool:
	return (v is int or v is float) and is_finite(float(v))

## 特殊能力条那一块里的一个 >= 0 的数; 写坏了交给 fail 报, 当 0
static func _special_number(v, where: String, fail: Callable) -> float:
	if v is bool or not (v is int or v is float) or not is_finite(float(v)) or float(v) < 0.0:
		fail.call("%s 要是一个 >= 0 的数: '%s'" % [where, str(v)])
		return 0.0
	return float(v)

# ---------------------------------------------------------------- 查询
## 等级上限
static func max_level() -> int:
	ensure_loaded()
	return _max_level

## level 级的人物一共拿到过多少 TP(特性技能的点数): 从 tp_from 级起每级给 tp_per_level 点; 不给 TP 的配置里 / 等级不到是 0
static func tp_total(level: int) -> int:
	ensure_loaded()
	if level < _tp_from:
		return 0
	return _tp_per_level * (level - _tp_from + 1)

## TP 从几级起给(0 = 不给)
static func tp_from_level() -> int:
	ensure_loaded()
	return _tp_from

## 从 level 级升到 level+1 级要多少经验; 已经是最高级(或超出)时是 0
static func exp_to_next(level: int) -> int:
	ensure_loaded()
	if level < 1 or level > _exp_table.size():
		return 0
	return _exp_table[level - 1]

## 等级 level 时某一项基础属性的值(STATS 里的键): 1 级是 base, 每升一级加 per_level, 四舍五入到整数
static func base_stat(key: String, level: int) -> int:
	ensure_loaded()
	var g: Dictionary = _stats.get(key, {"base": 0.0, "per_level": 0.0})
	return roundi(float(g["base"]) + float(g["per_level"]) * float(maxi(level, 1) - 1))

## 每升一级给多少 SP
static func sp_per_level() -> int:
	ensure_loaded()
	return _level_sp

## 升级的时候 HP / MP 回不回满
static func restores_on_level_up() -> bool:
	ensure_loaded()
	return _level_restore

## 等级 level 时每秒自然回复多少(REGEN 里的键): 1 级是 base, 每升一级加 per_level, 不取整。
## 这只是按等级的那一部分, 人物真正的每秒回复量还要乘上体力 / 精神和回复量的加成(见 Player._refresh_stats)
static func regen(key: String, level: int) -> float:
	ensure_loaded()
	var g: Dictionary = _regen.get(key, {"base": 0.0, "per_level": 0.0})
	return float(g["base"]) + float(g["per_level"]) * float(maxi(level, 1) - 1)

## 换算公式里的除数(DERIVED 里的键)
static func divisor(key: String) -> float:
	ensure_loaded()
	return float(_divisors.get(key, DEFAULT_DIVISOR))

## 换算: value x (1 + attribute / 除数), 四舍五入。key 是 DERIVED 里的键(它跟着哪个属性涨见 DERIVED)
static func scaled(value: float, attribute: float, key: String) -> int:
	return roundi(value * (1.0 + attribute / divisor(key)))

## 怪物等级比人物低 gap 级时, 经验打几折
static func exp_factor(gap: int) -> float:
	ensure_loaded()
	if gap <= _gap_free:
		return 1.0
	return maxf(_gap_floor, 1.0 - _gap_per_level * float(gap - _gap_free))

## 一只怪在 monster_level 级时, 打死它的人(player_level 级)得多少经验: base_exp 是它在怪物表里 1 级时的经验(MonsterDef.exp),
## 每高一级多几成(monster_exp_per_level), 再按和人物的等级差打折(exp_factor)。base_exp <= 0 的怪不给经验
static func monster_exp(base_exp: float, monster_level: int, player_level: int) -> int:
	ensure_loaded()
	if base_exp <= 0.0:
		return 0
	var value := base_exp * (1.0 + _monster_exp_per_level * float(maxi(monster_level, 1) - 1))
	return roundi(value * exp_factor(player_level - monster_level))

# ---------------------------------------------------------------- 暴击 / 命中
## 人物的基础暴击率(%): magic = true 是魔法的, 不然是物理的。装备 / 被动 / 增益的加成另算(见 Player._refresh_stats)
static func base_crit(magic := false) -> float:
	ensure_loaded()
	return _crit_magic if magic else _crit_physical

## 暴击伤害的基数(%): 150 = 暴击是普通伤害的 1.5 倍。加成(crit_dmg)加在它上面; 物理 / 魔法的暴击都用它, 乘在伤害的最后一步;
## 怪物打出的暴击也是基数 + 自己的加成(怪物表的 crit_dmg + 减益 / 增益的, 任务 78; 见 Entity.crit_multiplier)
static func crit_damage() -> float:
	ensure_loaded()
	return _crit_damage

## 背击 / 浮空的全局加成(%): 打中背对着自己的 / 空中的目标时伤害加这么多(任务 78; 判定段自己写的 back / aerial 加在这上面, 见 Hitbox.back_mult / aerial_mult)。
## 不写是 0 = 和 DNF 端游一样没有自带的加成; DNF 手游的公式里是背击 1.1 / 浮空 1.1(配 10 / 10)
static func back_bonus() -> float:
	ensure_loaded()
	return _back_bonus

static func aerial_bonus() -> float:
	ensure_loaded()
	return _aerial_bonus

## 冷却缩减的上限(%): 冷却缩减 + 冷却恢复速度合起来, 冷却最短缩到技能表的 (1 - 它%)(任务 67; 倍率在 SkillBook.cooldown_scale_of 算)
static func cooldown_cap() -> float:
	ensure_loaded()
	return _cooldown_cap

## 伤害减免的上限(%): 各处的伤害减免(属性 dmg_reduce / 怪物表的 dmg_reduce)合起来, 受到的伤害最多减掉这么多——负的(受到的伤害增加)不夹(任务 79; 倍率在 Entity.taken_scale 算)。
## 不写 75 = 和 DNF 一样
static func reduction_cap() -> float:
	ensure_loaded()
	return _reduction_cap

## 等级压制: 人物打的怪比人物高 gap 级时, 命中率要扣几点(%)。高出 free 级以内不扣, 再每高一级扣 per_level, 最多扣 max。
## 怪不比人物高时是 0
static func hit_suppression(gap: int) -> float:
	ensure_loaded()
	if gap <= _supp_free:
		return 0.0
	return minf(float(gap - _supp_free) * _supp_per_level, _supp_max)


# ---------------------------------------------------------------- 属性强化 / 异常状态
## (属强 - 属抗) 每多少点, 带属性的攻击伤害 ±100%: 220 = 22 点 10%
static func element_divisor() -> float:
	ensure_loaded()
	return _element_divisor

## 带属性的攻击的伤害倍率: (攻方这一种属性的属强 - 目标这一种属性的属抗)每 divisor 点 ±100%(DNF 的 22 点属强 10%)
static func element_scale(power: float, resist: float) -> float:
	return 1.0 + (power - resist) / element_divisor()

# ---------------------------------------------------------------- 属性自带的附加效果(任务 66)
## combat.element.effects: 每种属性一块(写法见文件头)。一块里 ails = 要掷的异常状态(写法同判定段上的 ailment, 值是普通的数), pierce = 有百分之几的几率
## 无视目标的魔法护盾, burn_crit = 打灼烧中的目标暴击率加几点。一块里什么都没写 / 写坏了的当没写
static func _parse_element_effects(v) -> void:
	_element_effects.clear()
	if v == null:
		return
	if not (v is Dictionary):
		_fail("combat.element.effects 不是一个对象(每种属性一块): '%s'" % str(v))
		return
	_check_keys(v, ItemDB.ELEMENTS, "combat.element.effects")
	for id in ItemDB.ELEMENTS:
		if not v.has(id):
			continue
		var raw = v[id]
		var where := "combat.element.effects.%s" % id
		if not (raw is Dictionary):
			_fail("%s 不是一个对象: '%s'" % [where, str(raw)])
			continue
		_check_keys(raw, ELEMENT_EFFECT_KEYS, where)
		var effect := {"ails": [], "pierce": 0.0, "burn_crit": 0.0}
		var broken: bool = raw.has("ailment") and not _add_element_ailment(raw, where, effect)   # 有写坏了的: 原因已经报过了
		if raw.has("also"):
			var also = raw["also"]
			if not (also is Dictionary):
				_fail("%s.also 不是一个对象(小几率再上的一种异常, 写法同 ailment): '%s'" % [where, str(also)])
				broken = true
			else:
				_check_keys(also, ELEMENT_ALSO_KEYS, where + ".also")
				broken = not _add_element_ailment(also, where + ".also", effect) or broken
		effect["pierce"] = _number(raw.get("pierce", 0.0), where + ".pierce", 0.0, 0.0)
		if float(effect["pierce"]) > 100.0:
			_fail("%s.pierce 要 <= 100(有百分之几的几率无视魔法护盾): '%s'" % [where, str(raw.get("pierce"))])
			effect["pierce"] = 0.0
			broken = true
		effect["burn_crit"] = _number(raw.get("burn_crit", 0.0), where + ".burn_crit", 0.0, 0.0)
		# 一样都没有的(写了、全写坏了的也算)当没写; 写坏了的原因上面已经报过, 不再多报一句"什么都没写"
		var empty: bool = (effect["ails"] as Array).is_empty() and float(effect["pierce"]) <= 0.0 and float(effect["burn_crit"]) <= 0.0
		if empty and not broken:
			_fail("%s 什么都没写(ailment / also / pierce / burn_crit 至少写一样), 当没写" % where)
		if empty:
			continue
		_element_effects[id] = effect

## raw 里的一块异常状态(ailment 那几个字段)读成判定段上的 ailment 的样子({"kind", "chance", "time", "damage"}), 查过表(AilmentDB.check_spec)才收。
## 返回收没收到(没收到的原因已经记进 errors)
static func _add_element_ailment(raw: Dictionary, where: String, effect: Dictionary) -> bool:
	var spec := {
		"kind": str(raw.get("ailment", "")),
		"chance": _number(raw.get("chance", 100.0), where + ".chance", 0.0, 100.0),
		"time": _number(raw.get("time", 0.0), where + ".time", -INF, 0.0),
	}
	if raw.has("damage"):
		spec["damage"] = _number(raw["damage"], where + ".damage", -INF, 0.0)
	var problems: Array = []
	if float(spec["time"]) <= 0.0:
		problems.append("%s.time 要 > 0(持续几秒): '%s'" % [where, str(raw.get("time"))])
	if AilmentDB.check_spec(spec, 1, where, problems) and problems.is_empty():
		(effect["ails"] as Array).append(spec)
		return true
	for p in problems:
		_fail(str(p))
	return false

## e 这种属性自带的附加效果(见 _parse_element_effects): {"ails", "pierce", "burn_crit"}; 没有的是 {}
static func element_effect(e: AttackDef.Element) -> Dictionary:
	ensure_loaded()
	return _element_effects.get(AttackDef.element_id(e), {})

## "目标是灼烧状态的时候"看的是哪一种异常(异常表的 id)
const BURN_ID := "burn"

## 火的附加效果: 打灼烧中的目标, 人物的任何一下暴击率加几点(这条效果原文就归火, 只看火那一块); 没写是 0
static func burn_crit() -> float:
	ensure_loaded()
	return float(_element_effects.get(ItemDB.ELEMENTS[AttackDef.Element.FIRE - 1], {}).get("burn_crit", 0.0))

## 提示框里属性的附加效果那几行(已翻译): 每种要掷的异常状态一行(名字  ·  几率  ·  持续几秒  ·  每秒百分之几), 火的再一行打灼烧中的目标加多少暴击率,
## 暗的一行有百分之几的几率穿透魔法护盾。每一项 {"label", "text", "kind"(这一行是哪一种异常状态, 别的两行是 ""), "tone"}:
## tone 是 "good" 的用 UiKit.GOOD 画, 别的用 UiKit.TEXT(见 SkillUI._show_tooltip)
static func element_effect_lines(e: AttackDef.Element) -> Array:
	var effect := element_effect(e)
	var lines: Array = []
	for spec: Dictionary in effect.get("ails", []):
		var def := AilmentDB.ailment(str(spec["kind"]))
		if def == null:
			continue
		var parts: PackedStringArray = []
		if float(spec["chance"]) < 100.0:
			parts.append(I18n.f("%d%%", [float(spec["chance"])]))
		parts.append(I18n.f("%s s", [I18n.num(float(spec["time"]), 0 if float(spec["time"]) == floorf(float(spec["time"])) else 1)]))
		if spec.has("damage"):
			parts.append(I18n.f("%d%% / s", [float(spec["damage"])]))
		lines.append({"label": I18n.t(def.display_name), "text": "  ·  ".join(parts), "kind": str(spec["kind"]), "tone": ""})
	if float(effect.get("burn_crit", 0.0)) > 0.0:
		lines.append({"label": I18n.t("Critical vs. burning"), "text": "+%d%%" % roundi(float(effect["burn_crit"])), "kind": "", "tone": "good"})
	if float(effect.get("pierce", 0.0)) > 0.0:
		lines.append({"label": I18n.t(SHIELD_NAMES[Shield.MAGIC]), "text": I18n.f("%d%% chance to pierce", [roundi(float(effect["pierce"]))]), "kind": "", "tone": ""})
	return lines

## 异常抗性到了它就免疫(和 DNF 一样是 200)
static func ailment_immune_resist() -> float:
	ensure_loaded()
	return _ailment_immune

## 异常等级每比目标高 / 低一级, 发动几率加 / 减几个百分点(DNF 是 2)
static func ailment_chance_per_level() -> float:
	ensure_loaded()
	return _ailment_chance

## 目标比异常等级高出这么多级及以上就免疫(DNF 是 50)
static func ailment_immune_gap() -> int:
	ensure_loaded()
	return _ailment_gap

## 控制类的持续时间每差一级 ±几个百分点(DNF 是 1)
static func ailment_time_per_level() -> float:
	ensure_loaded()
	return _ailment_time

# ---------------------------------------------------------------- 护盾
## kind 这种护盾(Shield)的默认盾值: 只写了种类、没写盾值的护盾一共能吸收多少对得上的伤害(combat.shield)。
## 身上有没有护盾、吸收怎么算在 Entity(见 Entity.gain_shield / _absorb)
static func shield_amount(kind: int) -> float:
	ensure_loaded()
	return float(_shield_amount.get(SHIELD_IDS[kind], DEFAULT_SHIELD_AMOUNT))

# ---------------------------------------------------------------- 纵轴判定(任务 64)
## 人物的受击圆的半径的默认值(像素, 任务 64): 圆心 = 脚底, 别人的攻击 / 技能在地上的范围(HitArea)和它重合才打得着。
## 职业链上一直没写 hurt_radius 的职业的人物用它(职业表写了的用职业表的: 人物读的是 JobDB.hurt_radius, 见 Player._sync_hurt_radius, 任务 75;
## 这里给的是它兜底的那一个); 怪物 / 可破坏物用自己表里的 hurt_radius, 不写 = 占地宽度的一半(Entity.circle_radius / Breakable.circle_radius);
## 怪物表不写 attack_range 的怪算最长的一招时加的也是它(MonsterDB._longest_reach)。规则在 Hitbox.reaches
static func hurt_radius() -> float:
	ensure_loaded()
	return _hurt_radius

## 判定段没写自己的范围(area)时在地上的纵深(像素): 横向照 box, 以脚底为中点(AttackDef.ground_area)。不写是 64 = 一格
static func hit_depth() -> float:
	ensure_loaded()
	return _hit_depth

# ---------------------------------------------------------------- 连击数
## 连击数的窗口(秒): 最后一下打中之后这么久不再打中, 连击数就归零(和 DNF 右上角的 hit 计数一样)。数在 BattleSpace.combo(ComboCounter)
static func combo_timeout() -> float:
	ensure_loaded()
	return _combo_timeout

## 人物的基础移动速度(像素 / 秒): 装备 / 被动 / 增益 / 减益的百分比加成叠在它上面(Player._refresh_stats)
static func move_speed() -> float:
	ensure_loaded()
	return _move_speed

## kind 这种护盾在提示框里的一句(已翻译)。amount / hits 是已经按语言写好的每一层的数(I18n.num; 技能的带括号里的下一级), 按盾值的给 amount、按次数的给 hits;
## layers 是层数(同上), "1" = 只有一层, 不写层数。按盾值的写吸收多少伤害, 按次数的写挡几下; 多层的再写一段层数; 最后是它还做什么
static func shield_text(kind: int, amount: String = "", hits: String = "", layers: String = "1") -> String:
	ensure_loaded()
	var parts: PackedStringArray = []
	if hits != "":
		if kind == Shield.MAGIC:
			parts.append(I18n.f("Blocks %s magic hits", [hits]))
		else:
			parts.append(I18n.f("Blocks %s physical hits", [hits]))
	elif kind == Shield.MAGIC:
		parts.append(I18n.f("Absorbs %s magic damage", [amount]))
	else:
		parts.append(I18n.f("Absorbs %s physical damage", [amount]))
	if layers != "1":
		parts.append(I18n.f("%s layers", [layers]))
	if kind == Shield.MAGIC:
		parts.append(I18n.t("no control / debuff from magic hits  ·  no magic damage over time"))
	else:
		parts.append(I18n.t("Super Armor"))
	return "  ·  ".join(parts)

## kind 这种护盾的短写(已翻译): 名字 + 每一层的数 + 层数——"Magic Shield 300" / "Magic Shield 3 hits x2"(中文: 魔法护盾 3 次 ×2)。
## amount / hits / layers 同 shield_text(给的是按语言写好的数; layers 是 "1" 时不写层数)。药水的提示框、怪物头顶悬停共用
static func shield_label(kind: int, amount: String, hits: String, layers: String) -> String:
	ensure_loaded()
	var what := I18n.f("%s hits", [hits]) if hits != "" else amount
	var text := I18n.f("%s %s", [I18n.t(SHIELD_NAMES[kind]), what])
	if layers != "1":
		text += " " + I18n.f("x%s", [layers])
	return text

## 常驻来源的护盾(装备 / 被动技能 / 特性, 任务 81)怎么来、待多久, 接在 shield_text 的后面(已翻译): "  ·  3 s  ·  cooldown 30 s  ·  when hit"
## (持续几秒 / 没了之后冷却几秒 / 挨了一下才挂); 三样都没写的是空串(来源生效就挂上、一直带着, 没了不自己回来)。三处的提示框共用
static func shield_life_text(s: ShieldSpec) -> String:
	var parts: PackedStringArray = []
	if s.time > 0.0:
		parts.append(I18n.f("%s s", [I18n.num(s.time, 0 if s.time == floorf(s.time) else 1)]))
	if s.cooldown > 0.0:
		parts.append(I18n.f("cooldown %s s", [I18n.num(s.cooldown, 0 if s.cooldown == floorf(s.cooldown) else 1)]))
	if s.on_hit:
		parts.append(I18n.t("when hit"))
	return "" if parts.is_empty() else "  ·  " + "  ·  ".join(parts)

## 提示框里一个护盾那一行的内容(已翻译): shield_text(每一层的上限和层数按 rank 级写, max_rank 比 rank 大的带括号里的下一级——盾值 / 次数 / 层数都是)
## + shield_life_text(常驻的接着写怎么来、待多久; 增益的是空串)。增益 / 被动技能和特性的提示框共用(SkillDB.value_lines / TraitDB.effect_text)
static func shield_rank_text(s: ShieldSpec, rank: int, max_rank: int) -> String:
	var size := _pair_num(s.hits, rank, max_rank) if s.by_hits() else _pair_num(s.amount, rank, max_rank)
	# 层数每一级都是 1 的不写(和原来一样); 每级都一样的写那个数; 按级涨的写 "现在 (下一级)"
	var count := s.layer_count()
	var layer_text := "1"
	if count.step != 0.0:
		layer_text = _pair_num(count, rank, max_rank)
	elif count.base != 1.0:
		layer_text = I18n.num(count.base)
	return shield_text(s.kind, "" if s.by_hits() else size, size if s.by_hits() else "", layer_text) + shield_life_text(s)

## 一个点数的 "现在 (下一级)"(盾值那种不带单位的数, 按语言写好小数点和千分位, 见 I18n.num)
static func _pair_num(s: SkillDef.Scaled, now: int, max_rank: int) -> String:
	var text := I18n.num(s.at(now))
	if now < max_rank:
		text += "  (%s)" % I18n.num(s.at(now + 1))
	return text
