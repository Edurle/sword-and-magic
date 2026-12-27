class_name TrapDef
extends RefCounted
## 陷阱表(data/traps.json)里的一种, 由 TrapDB 读进来。只放数据, 不依赖场景节点; 怎么弹、怎么伤人在 Trap(节点)。

## 怎么触发: PERIODIC 到时候就弹(一个周期: 待机 -> 要弹了 -> 弹着); PRESSURE 人物这一边的实体踩上去才弹(弹完之后隔 interval 秒才重新待机)
enum Trigger { PERIODIC, PRESSURE }
## trigger 在配置里的写法, 和 Trigger 一个顺序
const TRIGGER_NAMES := ["periodic", "pressure"]
## 画面的三个状态(配置里 visual 的键): armed 待机 / warn 要弹了 / fire 弹着
const STATES := ["armed", "warn", "fire"]

## 环境机关使用同一套摆位与注册，占地由 size 决定，命中双方。
const TERRAIN := ["briar", "steam", "relay", "ice", "wind", "vortex", "sand"]
const COLLAPSES := ["bell", "shards", "rubble"]   ## 场景破坏的一次性落点
const ELEMENTS := ["poison", "lava", "oil", "burn", "blast"] + TERRAIN + COLLAPSES
var hint := ""   ## 选关时说明地形与应对方式
var environment := ""
var pulse := 0.0   ## 间隔秒数；0 只在发作时判定一次
var enemy_hp := 0.0   ## 对小怪每跳扣最大生命的百分之几
var slow := 0.0   ## 地面最大减速比例
var ignites := ""   ## 油迹点着之后换成的机关

var id := ""
## 名字(英文原文, 翻译键; 调试绘制里写着它), 不写 = id
var display_name := ""
var trigger: Trigger = Trigger.PERIODIC
## periodic: 一个周期多长; pressure: 弹完之后多久才重新待机
var interval := 3.0
## 弹出来之前先亮几秒(不弹出来, 只是给人物一个信号)
var warn := 0.5
## 弹出来伤人持续几秒
var active := 0.5
## 伤人的范围(宽 × 纵深, 像素): 节点原点在它的中心
var size := Vector2(175, 66)
## 1 级的地牢里伤多少血(减免之前)
var damage := 10.0
## 地牢每比 1 级高一级多伤几点
var per_level := 0.0
## 伤了那一下: 击飞多高(> 0 才飞)/ 倒地几秒 / 硬直几秒
var launch := 0.0
var down := 0.0
var stun := 0.3
## 按状态的画面(STATES 里的名字 -> visual); 空的状态用待机那个, 待机也没有 = 程序画的
var visual: Dictionary = {}
## 弹出来时的音效(AudioDB.parse_sound 整理过的); 空 = 用 audio.json 里 trap_fire 那一段
var sound: Dictionary = {}
## 伤人那一下的动作数据: 陷阱只拿它的击飞 / 倒地 / 硬直(伤害另算, 见 base_damage), 读表的时候拼好
var hit: AttackDef = null

## 这一下伤多少血(减免之前): 地牢等级每比 1 级高一级多 per_level, 再乘难度的 damage 倍率(怪物的攻击也是乘它)
func base_damage(level: int, scale: float) -> float:
	return (damage + per_level * float(maxi(level - 1, 0))) * scale
