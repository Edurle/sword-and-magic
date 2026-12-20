class_name TraitDef
extends RefCounted
## 特性表里的一项(data/traits.json 的一份, 见 TraitDB): 和 DNF 的个性技能 / 特性技能一样, 是"花一种点数学的被动"。
## 花 QP 的(个性技能)用任务给的点数, 花 TP 的(特性技能)用升级给的点数; 效果二选一——属性加成, 或者强化一个技能; 另外都能带上护盾(shields, 任务 81)、
## 属性攻击(attack_elements, 任务 82), 只带护盾 / 属性攻击的也行

## 花哪种点数
enum Points { QP, TP }

## 配置里 points 的写法 / 界面上的叫法, 和 Points 一一对应
const POINTS_NAMES := ["qp", "tp"]
const POINTS_TEXTS := ["QP", "TP"]

var id := ""
## 英文原文, 翻译键
var display_name := ""
var desc := ""
var points: Points = Points.QP
## 最高几级
var max_rank := 1
## 学它要的人物等级
var req_level := 1
## 每学一级要几点(按等级线性, 写法同技能的 req_sp)
var cost := SkillDef.Scaled.new()
## 属性加成: 键(ItemDB.STAT_INFO) -> 按等级变化的数值
var stats: Dictionary = {}
## 这一项带的护盾(任务 81, 配置里一项的 shield; 读法见 CharacterDB.parse_shields, 盾值 / 次数 / 层数都按等级线性, 对象里还能写 time / cooldown / on):
## 学了就生效(常驻的), 规则在 Player._kept_shields。和 stats / reinforce 都能一起写, 没有的是空的
var shields: Array[CharacterDB.ShieldSpec] = []
## 属性攻击(任务 82, 配置里一项的 attack_element; 能写几种): 学了就生效(常驻的), 人物的攻击都带上这些属性(见 Entity.attack_elements)。和 stats / reinforce / shield 都能一起写
var attack_elements: Array[AttackDef.Element] = []
## 强化的是哪个技能 / 每一级让它的伤害多百分之几(reinforce_skill 是 "" = 这一项是属性加成)
var reinforce_skill := ""
var reinforce_per := 0.0

## 这一项是不是强化技能
func has_reinforce() -> bool:
	return reinforce_skill != ""

## 再学一级(从 rank 级到 rank + 1 级)要几点: cost 是 [1 级的值, 每级加多少], 第 n 级自己的价钱是 at(n)——同技能的 sp_cost(rank + 1)
func cost_at(rank: int) -> int:
	return maxi(0, roundi(cost.at(rank + 1)))

## rank 级的时候属性 key 加多少
func stat_at(key: String, rank: int) -> float:
	return (stats[key] as SkillDef.Scaled).at(rank)

## 点数的叫法(QP / TP)
func points_text() -> String:
	return POINTS_TEXTS[points]
