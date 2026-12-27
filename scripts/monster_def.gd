class_name MonsterDef
extends RefCounted
## 怪物表(data/monsters.json)里的一种怪物, 由 MonsterDB 读进来。只放数据, 不依赖场景节点。
##
## 这里的数值是 1 级时的; 生成到地牢里再按地牢的等级和难度加强(见 Room._scale_monster)。
## 画面在 scene 里(影子 / 动画 / 包围盒), 数据都在这里: 同一个场景配上不同的数值就是另一种怪(比如 Boss)。

## 怪物的一个技能(怪物表的 skills 里的一项)。普攻不在 skills 里(它是 MonsterDef.attack), 但两者是同一种东西:
## 一招 = 动作(anim / duration)+ 若干判定段(AttackDef, segments), 技能只是多了冷却、使用距离和抽签的权重(见 Monster._pick_move)
class Skill:
	## 名字(英文原文, 翻译键; 显示的时候才翻译): 出招时头顶飘一下。可以是空的(不飘)
	var display_name := ""
	## 这一招的动作和判定段(第一段带着动画 / 时长, 后面几段在 segments 里)
	var attack: AttackDef = null
	## 冷却(秒): 出了这一招之后, 至少过这么久才能再出
	var cooldown := 5.0
	## 目标(人物)的横向距离在 x ~ y 之间才会用它(像素)
	var range := Vector2.ZERO
	## 和别的能出的招一起抽签时的权重(> 0): 越大越常出
	var weight := 1.0
	## 触发条件(配置里的 trigger, 任务 73): 写了它的招要条件满足才出得了。null = 没写, 照旧只看冷却 / 距离 / 够不够得着
	var trigger: Trigger = null

## 技能的触发条件(怪物表 skills 里的 trigger, 任务 73; 和 DNF 的狂暴 / 反击 / 追打 / 无色感应一个意思)。
## 写了的几条要同时满足(都是"不写 = 不看这一条")
class Trigger:
	## 自己的生命低于百分之几才出(狂暴); 100 = 不看
	var hp_below := 100.0
	## 自己或者同一个房间里的同队实体里有一只的生命低于百分之几才出(给同伴回血那种); 100 = 不看
	var ally_hp_below := 100.0
	## 目标在空中(跳起来 / 被挑飞)才出(追打)
	var foe_airborne := false
	## 目标倒在地上才出(追打); 起身无敌的不算
	var foe_down := false
	## 挨了对方一下之后这么多秒内才出(反击); 0 = 不看
	var on_hit := 0.0
	## 对方放了技能之后这么多秒内才出(无色感应那种); 0 = 不看
	var foe_cast := 0.0
	## 条件满足的时候出的几率(%): 带事件的(写了 on_hit / foe_cast)每来一次事件掷一次, 不带的在条件从不满足变成满足的那一刻掷一次; 一直满足着不重复掷
	var chance := 100.0
	## 条件满足的时候先出它: 不和普攻 / 别的招抽签, 也不等两次出手之间的间隔(见 Monster._pick_move); false = 只是多一个条件, 照旧抽签
	var priority := true

	## 是不是按事件触发的(挨打 / 对方放技能): 这种的几率每来一次事件掷一次, 不是按"从不满足变成满足"掷
	func by_event() -> bool:
		return on_hit > 0.0 or foe_cast > 0.0

var id := ""
var display_name := ""
## 这种怪是召唤物(配置里的 ally): 站在人物这边替人物打, 技能的 summon 段召出来的(见 Summon); 不刷在地牢里
var ally := false
## 这种怪是小弟(配置里的 underling, 任务 72): 站在怪物这边, 别的怪的招里的 summon 段召出来的(见 Underling); 不刷在地牢里。和 ally 只能写一个
var underling := false
## 画面用的场景(根节点带 Monster 脚本; 召唤物的是 Summon 脚本, 小弟的是 Underling 脚本); "" = 不用做场景(写了 Spine / picture 的怪, 见 spine / picture)
var scene := ""
## Spine 骨骼动画(怪物表的 spine, 任务 53; Art.parse_body 整理过的, 写法见 Art 的文件头): 空 = 画面是场景里的占位精灵图。
## 写了它的怪可以不做场景(生成一个光杆节点, 见 MonsterDB.spawn); 做了场景的是退回去用的那一份
var spine: Dictionary = {}
## 一张图当画面(怪物表的 picture, 任务 65; PictureAnim.parse 整理过的, 写法见 MonsterDB 的文件头): 空 = 画面是场景里的占位精灵图。
## 和 Spine 一样可以不做场景; 两种都写了只用 Spine(读配置时报一条)
var picture: Dictionary = {}
## 1 级时的生命
var hp := 1
## 怪物值: 这种怪占房间多少怪物值(>= 1)。房间里刷几只按它算(见 GameData.DungeonDef.roll_room), 越强的怪占得越多。
## 召唤物 / 小弟不刷在房间里, 用不上
var cost := 1
## 生命条分几层(>= 1): 生命很多的大怪一条画不下, 分成几层、一层一种颜色, 上面几层先掉(见 Monster.hp_row_fill)
var hp_bars := 1
var move_speed := 0.0
## 物理防御 / 魔法防御(配置里的 def / mdef, 不写是 0): 受到的伤害按它减免(见 Entity.damage_taken), 减防的减益加在这上面
var defense := 0.0
var magic_defense := 0.0
## 一直霸体(配置里的 armor): 被打中不掉动作、不硬直、不击退、不击飞, 照样掉血(见 Entity.has_super_armor)。
## 只在出招的时候霸体写在 attack 里(AttackDef.super_armor)
var super_armor := false
## 一直带着的护盾(怪物表的 shield, 见 CharacterDB.ShieldSpec / Entity.gain_shield): 种类 + 每一层的上限(盾值, 或者挡几下——任务 80)+ 层数; 空 = 没有护盾。
## 物理护盾 = 霸体 + 吸收物理伤害; 魔法护盾 = 吸收魔法伤害, 魔法那一下的控制 / 减益和魔法的持续伤害对它无效。
## 盾值是 1 级时的: 进了地牢跟着生命一起放大(Monster.scale_shields; 次数 / 层数不放大), 最后一层被用完就碎
var shields: Array[CharacterDB.ShieldSpec] = []
## 属性抗性(怪物表的 res: {属性 id: 点数}): 挨的这一种属性的攻击按它减免(见 Entity.damage_taken)。减抗的减益加在这上面(Monster._refresh_stats)
var res: Dictionary = {}
## 异常状态抗性(怪物表的 ailment_resist, 不写 0; 到了 200 = 免疫): 别人给自己上异常状态的几率、身上持续伤害每一跳的伤害按它减免(见 AilmentDB.chance)
var ailment_resist := 0.0
## 对这几种异常状态绝对免疫(怪物表的 immune: data/ailments.json 里的 id)
var immune: PackedStringArray = []
## 脚底占地(宽 × 纵深), 只用于地形卡位
var footprint := Vector2(66, 33)
## 受击圆的半径(像素, 任务 64; 配置里的 hurt_radius): 圆心 = 脚底, 别人的攻击 / 技能在地上的范围(HitArea)碰到它才打得着(见 Hitbox.reaches)。
## <= 0 = 没写, 取占地(footprint)宽度的一半
var hurt_radius := -1.0
## 普攻; null = 这种怪没有普攻(只靠技能打架, 见 skills)
var attack: AttackDef = null
## 技能, 按配置里的顺序; 空 = 只有普攻(或者不会攻击)
var skills: Array[Skill] = []
## 暴击率 / 命中率 / 回避率(%), 怪物表里的 crit / hit / evasion, 不写是 0。怪物的暴击率物理 / 魔法共用; 命中率怎么算见 Entity.hit_chance
var crit := 0.0
## 暴击伤害的加成(%, 怪物表里的 crit_dmg, 不写是 0; 任务 78): 加在配置的基数上(CharacterDB.crit_damage, 150%);
## 减益 / 增益的 crit_dmg 加在这上面(Monster._refresh_stats → Entity.crit_damage)
var crit_damage := 0.0
## 暴击抗性(%, 怪物表里的 crit_resist, 不写是 0, 可以是负的; 任务 78): 别人打自己的时候暴击率减这么多(见 BattleSpace._resolve);
## 减益 / 增益的 crit_resist 加在这上面(→ Entity.crit_resist)
var crit_resist := 0.0
## 伤害减免(%, 怪物表里的 dmg_reduce, 不写是 0, 可以是负的 = 受到的伤害增加; 任务 79): 受到的伤害按百分比少掉(见 Entity.damage_reduction);
## 减益 / 增益的 dmg_reduce 加在这上面(Monster._refresh_stats)。正的那一头最多减到 combat.damage_reduction.max
var damage_reduction := 0.0
var accuracy := 0.0
var evasion := 0.0
## 普攻出的条件之一(任务 64, 见 Monster._pick_move): 目标离自己的横向距离不超过它(另外还要招够得着目标的受击圆, 见 Monster._move_reaches);
## 站位的横向距离按它的 7 成半算, 技能不写 range 时的默认值也是它。怪物表里写了 attack_range 用写的; 不写 / 写坏了的读表的时候按自己最长的那一招算
## (MonsterDB._longest_reach, 任务 75)。这里的 165 是一招近身的都没有时的值
var attack_range := 165.0
## 玩家横向距离小于它时追击
var aggro_range := 1152.0
## 两次出手之间的间隔(秒), 普攻和技能都算
var attack_cooldown := 1.2
## 远程怪(配置里的 keep_distance, 不写是 0 = 贴身): 追击的时候走到离目标这么远(横向像素)就停下, 被逼到它的 KEEP_AWAY 倍以内就往后退——
## 斜着退(横向 + 纵深; 纵深让到地面的边就只横向退, 横向也被墙挡住就顺着墙往回让, 见 Monster._dodge_dir; 开关在怪物表顶层的 ai.dodge)。见 Monster._tick_behavior
var keep_distance := 0.0
## 重型前排会沿已锁定的方向冲撞玩家身旁的易碎地形。
var ram := false
## 勇士起可选分工。留空沿用单体决策，能冲撞的前排还可参与夹击。
var squad := ""
## 走位(任务 74, 配置里这种怪的 ai 块): 占不占站位 / 去不去另一侧(绕到目标背后)。-1 = 不写, 跟怪物表顶层的 ai 块(见 MonsterDB); 0 = 关; 1 = 开。
## 查的时候用 Monster.uses_posts / uses_flank
var posts := -1
var flank := -1
## 走不走(任务 76, 配置里这种怪的 ai 块的 walk): 0 = 不走(扎在地上的植物那种: 不追 / 不游走 / 不占站位 / 不退, 只在原地出招, 见 Monster.walks);
## -1 / 1 = 走。没有顶层的默认值可跟(全游戏的怪默认都会走)
var walk := -1
## 画面放大几倍 / 染成什么颜色
var scale := 1.0
var tint := Color.WHITE
## 掉落表的 id; 空 = 不掉东西
var drop_table := ""
## 1 级时的经验(配置里的 exp); 0 = 不给经验。每高一级涨几成、按和人物的等级差打折是全游戏的规则(见 CharacterDB.monster_exp)
var exp := 0
