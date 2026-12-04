class_name MonsterDef
extends RefCounted
## 怪物表(data/monsters.json)里的一种怪物, 由 MonsterDB 读进来。只放数据, 不依赖场景节点。
##
## 这里的数值是 1 级时的; 生成到地牢里再按地牢的等级和难度加强(见 Room._scale_monster)。
## 画面在 scene 里(影子 / 动画 / 包围盒), 数据都在这里: 同一个场景配上不同的数值就是另一种怪(比如 Boss)。

var id := ""
var display_name := ""
## 这种怪是召唤物(配置里的 ally): 站在人物这边替人物打, 技能的 summon 段召出来的(见 Summon); 不刷在地牢里
var ally := false
## 画面用的场景(根节点带 Monster 脚本; 召唤物的是 Summon 脚本)
var scene := ""
## 1 级时的生命
var hp := 1
## 怪物值: 这种怪占房间多少怪物值(>= 1)。房间里刷几只按它算(见 GameData.DungeonDef.roll_room), 越强的怪占得越多
var cost := 1
## 生命条分几层(>= 1): 生命很多的大怪一条画不下, 分成几层、一层一种颜色, 上面几层先掉(见 Monster.hp_row_fill)
var hp_bars := 1
var move_speed := 0.0
## 一直霸体(配置里的 armor): 被打中不掉动作、不硬直、不击退、不击飞, 照样掉血(见 Entity.has_super_armor)。
## 只在出招的时候霸体写在 attack 里(AttackDef.super_armor)
var super_armor := false
## 脚底占地(宽 × 纵深), 只用于地形卡位
var footprint := Vector2(24, 12)
## 攻击; null = 这种怪不会攻击
var attack: AttackDef = null
## 暴击率 / 命中率 / 回避率(%), 怪物表里的 crit / hit / evasion, 不写是 0。怪物的暴击率物理 / 魔法共用, 暴击伤害是配置里的基数;
## 命中率怎么算见 Entity.hit_chance
var crit := 0.0
var accuracy := 0.0
var evasion := 0.0
## 与玩家同格且横向距离小于它时出手
var attack_range := 60.0
## 玩家横向距离小于它时追击
var aggro_range := 420.0
var attack_cooldown := 1.2
## 画面放大几倍 / 染成什么颜色
var scale := 1.0
var tint := Color.WHITE
## 掉落表 / 经验表的 id; 空 = 不掉东西 / 不给经验
var drop_table := ""
var exp_table := ""
