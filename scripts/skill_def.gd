class_name SkillDef
extends RefCounted
## 一个技能的定义(只读), 来自配置 data/skills.json(格式见 SkillDB)。
## 只放数据: 学 / 退 / 技能栏的规则在 SkillBook 里; 按技能等级算出来的攻击数据 / 增益 / 被动属性由 SkillDB 拼。

## 主动攻击 / 主动增益 / 被动 / 强制(学了它, skill 指向的那个技能就能取消普攻, 见 SkillBook.is_forced)
enum Type { ATTACK, BUFF, PASSIVE, FORCE }

## 主动技能的施放动作跟哪个速度(配置里的 speed): 攻击速度(SPEED_ATTACK, 普攻和大部分技能) / 施放速度(SPEED_CAST, 读条 / 法术类的)
const SPEED_ATTACK := "attack"
const SPEED_CAST := "cast"

## 空中技能(配置里的 air, 和 DNF 一样逐个技能配): 不写(AIR_NONE)= 只能在地面上放, 大部分技能是这样;
## AIR_CAST 空中也能放, 施放期间照常往下落; AIR_HOVER 空中也能放, 施放期间停在空中(滞空, DNF 的空中射击那种);
## AIR_LAND 空中也能放, 放的时候很快落地(DNF 的银光落刃那种); AIR_ONLY 只能在空中放(DNF 的空中连斩那种)。
## 见 Player._cast_skill / Entity._tick_vertical
const AIR_NONE := ""
const AIR_CAST := "cast"
const AIR_HOVER := "hover"
const AIR_LAND := "land"
const AIR_ONLY := "only"
const AIR_MODES := [AIR_CAST, AIR_HOVER, AIR_LAND, AIR_ONLY]

## 按技能等级线性变化的数值: rank 级的值 = base + step x (rank - 1)。
## 配置里写一个数(每级都一样)或者 [base, step]
class Scaled:
	var base := 0.0
	var step := 0.0

	func at(rank: int) -> float:
		return base + step * float(maxi(rank, 1) - 1)

	## 一共到 rank 级的总和(算 SP 花了多少)
	func total(rank: int) -> int:
		var n := maxi(rank, 0)
		return roundi(base * n + step * n * (n - 1) * 0.5)

var id := ""
var display_name := ""
var type := Type.PASSIVE
var icon := ""
var desc := ""
var attuned_desc := ""
## 最高几级
var max_rank := 1
## 学这个技能要的人物等级
var req_level := 1
## 每学一级要的 SP
var req_sp := Scaled.new()
## 前置技能: [{"id": 技能 id, "rank": 至少学到几级}], 全都要满足
var requires: Array[Dictionary] = []
## 技能树窗口里的格子(列, 行)
var pos := Vector2i.ZERO
## 属于哪一档职业(JobDB 的 id): 人物的职业链上有那一档才看得到、学得了(和 DNF 一样, 转职前的技能 15 级前看不到); "" = 通用
var owner_class := ""
## 天生具备: 进到 owner_class 那一档职业的时候学到 1 级(不花 SP、不看等级和前置, 见 Player.advance_to); 以后第 1 级自己学不了、也退不掉
var granted := false

## 这个技能对 class_id 的人物开不开(看得到、学得了): 通用的都开, 别的职业链上有它才开。
## 要消耗职业专属资源的只对有那种资源的职业开——特殊能力条(costs_special)/ 魔法纹章(强力法术, bursts_sigils): 没有的花不出去,
## 和 DNF 一样, 职业的专属资源只有有它的职业用得上
func open_to(class_id: String) -> bool:
	if not JobDB.owns(class_id, owner_class):
		return false
	if costs_special() and JobDB.special(class_id) == null:
		return false
	return not (bursts_sigils or spend_sigil) or JobDB.sigils(class_id) != null

## 这个主动技能要不要消耗特殊能力(1 级和最高级里大的那个 > 0)。被动 / 强制技能不读 special 这一项, 一直是 false
func costs_special() -> bool:
	return maxf(special.at(1), special.at(max_rank)) > 0.0

# ---------------------------------------------------------------- 主动技能
## 耗多少 MP
var mp := Scaled.new()
## 耗多少特殊能力条的值(人物的特殊能力见 CharacterDB.special); 0 = 不消耗
var special := Scaled.new()
## 强力法术(配置里的 burst, 只有主动技能能写): 放它要把身上的魔法纹章全消耗掉, 至少攒够职业表 sigils.burst_min 枚才放得出(见 Player._cast_skill);
## 它的 MP 消耗照 mp, 不吃纹章的加价。魔法纹章是职业的东西(JobDB.Sigils)
var bursts_sigils := false
## 单枚施法消耗最早的纹章，动态继承属性，不重新写回。
var spend_sigil := false
## 命中返还凝神。heat 未配置时按职业默认升温，0 表示不加热。quench 只允许过热中退热。
var aim_gain := 0
var heat := -1
var quench := false
## 纹章爆发可替换的判定。形态和每多一枚的增幅见 SkillDB.weave。
var weaves := {}
var weave_bonus := 0.0
## 用过之后多久才能再用(秒)
var cooldown := 0.0
## 施放动作: 用哪个动画, 整个动作多长(秒)
var anim := "attack"
var duration := 0.4
## 施放动作跟哪个速度: SPEED_ATTACK(攻击速度, 不写时的默认) / SPEED_CAST(施放速度)。见 Player._cast_skill
var speed := SPEED_ATTACK
## 读条时间(配置里的 cast_time, 任务 70; 没按速度算的秒数): > 0 = 放它先站着读条这么久, 读完动作才开始; 读条期间挨了有受击反应的一下 /
## 被上了控制类异常状态就断(MP 和冷却照扣, 和 DNF 一样, 见 Entity.is_casting)。跟着这个技能的那个速度算(SkillDB.attack / Player._cast_skill)。
## 不写是 0 = 没有读条
var cast_time := 0.0
## 读条期间霸不霸体(配置里的 cast_armor): -1 = 没写, 照这一招的 super_armor; 0 = 读条期间不霸体(身上的增益给的霸体也罩不住);
## 1 = 读条期间霸体(见 AttackDef.cast_armor)。要写了 cast_time 才有意义
var cast_armor := -1
## 空中技能的写法(AIR_ 里的一个); 主动技能之外的都是 AIR_NONE
var air := AIR_NONE
## 仅改本次空中出手的判定，冷却、资源和装备与地面版共享。
var air_form := {}
## 带不带霸体(配置里的 armor): 攻击技能是施放期间霸体, 增益是增益生效期间霸体
var super_armor := false
## 指令(搓招): 配置里写的原文, 比如 "↓→+attack"; "" = 这个技能没有指令
var command := ""
## 指令拆开的一串步骤(任务 66: 用 + 隔开的每一步——方向动作 move_left / move_up / move_right / move_down, 或者键 attack / jump / heavy_attack / skill_N),
## 按点按的先后。老写法 "↓→+attack" 是 方向 + 方向 + 键; 新写法里键可以出现在中间(attack+attack+heavy_attack), 也可以整条只有一个键(heavy_attack)
var command_steps: PackedStringArray = PackedStringArray()
## 指令里紧挨着最后一键的那一串方向(move_left / move_up / move_right / move_down)和最后一步(键)。
## 老写法(只有方向 + 最后一键)里 command_dirs 就是前面全部的方向; 键的前面还有键的(attack+attack+heavy_attack)是空的
var command_dirs: PackedStringArray = PackedStringArray()
var command_key := ""
## 不用学强制就能取消普攻(配置里的 cancel): 和学了强制一样, 普攻 / 跑攻的一段里按了它的指令, 到了 cancel_from 就接出来(见 Player._queue_skill / _cast_skill)
var free_cancel := false
## 地面技能栏接技。当前招式最后一段生效后，允许直接接其中一招，仍需学会且付清消耗。
var links: Array[String] = []
## 近战末击的战意收益。will 攒战意、extend 续渴战、reserve 抵下次虚弱、recover 在虚弱期抢回时间。
var drive: Dictionary = {}
## 放成了把别的技能的冷却全部重置(配置里的 reset, 任务 67): 自己的冷却照常开始(见 Player._cast_skill / SkillBook.reset_cooldowns_except)。
## 冷却缩减 / 冷却恢复速度不写在技能上, 是人物的属性(ItemDB.STAT_INFO 的 cdr / cd_recovery)
var resets_cooldowns := false
## 后摇取消的取消点(任务 68): 动作开始多少秒之后按方向就走、双击就跑(见 Player._tick_recovery), 没按速度算过的秒数(按速度算在 SkillDB.attack / Player._cast_skill)。
## 主动技能才用: 攻击技能不写 cancel_from = 最后一段判定结束的时候; 增益技能没有判定, 不写 = 不能取消; 写了 false = 不能取消。
## INF = 这个技能的后摇不能用移动取消(见 SkillDB._parse_cancel_from)。被动 / 强制技能是 INF(放不出来)
var cancel_from := INF
## 范围的档位(配置里的 range: skills.json 的 ranges 里一档的 id, 比如 "small"); "" = 没写(提示框里不写这一行)。
## 读的时候拿判定段量出来的最远距离核对过(见 SkillDB._check_ranges)
var range_tier := ""

## 这个技能有没有配指令
func has_command() -> bool:
	return command_key != ""

## 空中能不能放(配置里的 air 写了 cast / hover / land / only)
func usable_in_air() -> bool:
	return air != AIR_NONE

# ---------------------------------------------------------------- 强制
## 强制技能(type 是 force)强制的那个技能的 id; 别的类型是 ""
var force_skill := ""

# ---------------------------------------------------------------- 攻击技能
## 这个技能是不是魔法伤害: 伤害的百分比是魔法攻击力的(跟着智力), 目标按魔法防御力减免; 不然是物理的(攻击力 / 防御力)
var magic := false
## 泄压技消耗整条资源，伤害不取当前温度档。
var discharge := false
## 判定生效期间的水平速度，负数后撤
var lunge := 0.0
## 这个技能的伤害是什么属性(配置里的 element, 任务 82 起能写几种: fire / ice / light / dark; 读进来去重、按次序): 每一段都带着它们(AttackDef.elements),
## 伤害减完防御之后、乘暴击之前按攻方属强、目标属抗放大——几种的取差值最高的那一种(见 Entity.damage_taken)。召唤物那一段拿自己的攻击打, 不算
var elements: Array[AttackDef.Element] = []
## 判定段, 按时间排好。每段: {"from", "to"(秒), "box": Rect2, "damage", "knockback", "launch", "down", "hitstop", "stun"(后几个是 Scaled),
## 可选 "debuff" / "ailment": 见 SkillDB.debuff / SkillDB.ailment}
var hits: Array[Dictionary] = []
## 挥砍特效的颜色和大小
var fx_color := Color(1.0, 0.97, 0.85)
var fx_size := 1.0
## 放这个技能的时候放的音效(任务 44, 配置里的 sound; AudioDB.parse_sound 整理过的); 空 = audio.json 里 cast 那一段
var sound: Dictionary = {}
## 技能表的 camera 能写的几个(任务 120): closeup = 必杀技特写, 放的时候镜头推近看人物(见 CameraRig.closeup)
const CAMERAS := ["closeup"]
const CAMERA_CLOSEUP := "closeup"
## 放这个技能的时候镜头的特写(配置里的 camera; CAMERAS 里的一个): "" = 没有
var camera := ""
## 特效(任务 44, 配置里 fx 的 cast / hit; ArtFx.parse 整理过的): cast = 放这个技能的那一刻在人物脚底放的; hit = 这个技能的每一段打中了在打中的地方放的
## (写进了每一段的 AttackDef.fx_hit)。都是空 = 特效表 data/fx.json 里同名的(cast / hit), 那也没有就程序画的
var fx_cast: Dictionary = {}
var fx_hit: Dictionary = {}

# ---------------------------------------------------------------- 增益 / 被动
## 增益持续多久
var buff_time := Scaled.new()
## 增益是不是还回血(heal = 回 HP MAX 的百分之几)
var heals := false
var heal := Scaled.new()
## 属性加成(被动一直生效, 增益有时限): 键(ItemDB.STAT_INFO) -> Scaled
var stats: Dictionary = {}
## 增益 / 被动技能带的护盾(配置里 buff / passive 的 shield: 种类 + 每一层的上限(盾值 / 挡几下)+ 层数, 见 CharacterDB.ShieldSpec; 别的类型的技能是空的)。
## 增益的放的时候挂到人物身上, 持续 = 增益的时间、每一层的上限和层数按技能等级算(见 Player._apply_buff / Entity.gain_shield_spec);
## 被动的(任务 81)是常驻的: 学了就生效, 对象里还能写 time / cooldown / on(读进 ShieldSpec 的 time / cooldown / on_hit), 规则在 Player._kept_shields
var shields: Array[CharacterDB.ShieldSpec] = []
## 属性攻击(任务 82, 配置里增益 / 被动技能的 attack_element; 能写几种): 增益在人物身上的时候 / 被动技能学了, 人物的攻击都带上这些属性(Entity.attack_elements)——
## 普攻和没写属性的技能因此吃属强。攻击 / 强制技能不能写(报不认识的字段), 是空的
var attack_elements: Array[AttackDef.Element] = []

## 等级的文字: 没学 "0/10", 学了 "3/10", 满级 "MAX"
func rank_text(rank: int) -> String:
	return "MAX" if rank >= max_rank else "%d/%d" % [rank, max_rank]

## 学到第 rank 级(这一级本身)要的 SP
func sp_cost(rank: int) -> int:
	return roundi(req_sp.at(rank))
