class_name JobDef
extends RefCounted
## 职业表里的一档(data/classes.json, 格式见 JobDB): 创建角色时选的基础职业、转职的职业、觉醒之后的名字, 每一个都是一档。
## 只放数据; 转职的规则在 Player.advance_to, 人物的职业是 Player.class_id

var id := ""
## 名字(英文原文, 翻译键)
var display_name := ""
var desc := ""
## 上一档是谁; "" = 基础职业(创建角色时选的那种)
var from := ""
## 进到这一档要的人物等级(基础职业是 1)
var level := 1
## 这一档是不是觉醒
var awaken := false
## 头像(任务 44, 配置里的 portrait): 创建角色选基础职业时印在职业卡片上的; null = 没配(卡片上只有名字)
var portrait: Texture2D = null
## 这一档自己写的属性成长: 每升一级比人物表的基础值多长多少。键(CharacterDB.STATS) -> 每级的量; 没写的键沿用上一档的(见 JobDB.growth)
var growth: Dictionary = {}
## 这一档自己写的特殊能力条; null = 沿用上一档的(见 JobDB.special)
var special: CharacterDB.Special = null
## 这一档自己写的魔法纹章(女巫师的机制, 配置里的 sigils; 见 JobDB.Sigils); null = 沿用上一档的(见 JobDB.sigils)
var sigils: JobDB.Sigils = null
## 这一档自己写的人物的 Spine 骨架(配置里的 spine, 任务 53; Art.parse_body 整理过的); 空 = 沿用上一档的(见 JobDB.body), 一直没有 = 占位精灵图
var spine: Dictionary = {}
## 这一档自己写的受击圆的半径(像素, 任务 75, 配置里的 hurt_radius): 圆心 = 脚底, 别人的攻击 / 技能在地上的范围(HitArea)碰到它才打得着(见 Hitbox.reaches),
## 陷阱也是碰它才算踩上(Trap)。体型不同的职业写不同的数; <= 0 = 没写 / 写坏了, 沿用上一档的(见 JobDB.hurt_radius)
var hurt_radius := -1.0

## 基础职业(创建角色时选的那种): 上面没有别的档了
func is_base() -> bool:
	return from == ""

## 等级的文字: 基础职业不写, 别的写 "Lv.5"(进到这一档要的等级)
func level_text() -> String:
	return "" if is_base() else "Lv.%d" % level
