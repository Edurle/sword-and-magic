class_name Entity
extends Node2D
## 人物 / 怪物的基类。
##
##  - 节点原点 = 脚底落点(地面平面上的位置), 受击圆的圆心在这里(见下一条); 调试绘制里的格号也按这里的 y 算
##  - 受击圆(任务 64): 圆心 = 脚底、半径 hurt_radius 的一个圆。别人的攻击 / 技能在地上的范围(HitArea)碰到它、并且高度够得着自己的身体,
##    才打得着(见 Hitbox.reaches / body_band)——老的"同一个纵深格才打得着"是它的简化
##  - Visual 子节点向上偏移 height 来表现跳跃; 碰撞体(包围盒)跟着实际显示的精灵(出招中冻在出招那一刻, 见下一条),
##    所以跳起来后低处的攻击会打空, 而受击圆的圆心(脚底)不动
##  - 画面不直接认识精灵图还是 Spine 骨骼动画: 都经 EntityAnim(anim)——播什么 / 快慢 / 停不停 / 朝向 / 闪白的材质, 见 EntityAnim 的文件头。
##    场景里的精灵图是 SpriteAnim, 配置里的 spine(monsters.json 的一行 / classes.json 的一档职业)是 SpineAnim(任务 53, 见 set_spine),
##    配置里的 picture(monsters.json 的一行, 一张图)是 PictureAnim(任务 65, 见 set_picture)
##  - 包围盒由 BoundsProvider 提供(精灵图 / Spine / 一张图都可以), 用于受击判定, 碰撞逻辑不关心具体来源。
##    出招中(攻击状态)包围盒不变: 冻在出招那一刻的身体, 攻击动作里挥出去的武器不算身体(见 _freeze_body / _update_bounds)——
##    攻击的判定区是另外放出去的一个东西, 不是包围盒的一部分
##  - 敌人被横向击退撞到易碎障碍时，先贴墙停下，再交给战场结算破坏。
##  - 人物 / 怪物之间不卡位; 只有地形(Obstacle)会卡位, 用脚底的一小块占地区域(footprint)判定
##  - 场地边缘按包围盒挡住; 只有 can_use_doors 的实体(玩家)可以从门槛进入下一间, 切换房间由 Dungeon 负责
##  - 霸体(和 DNF 一样): 处于霸体的实体挨打照样掉血, 但动作不停(不顿帧、不硬直、不击退、不击飞, 见 has_super_armor / take_hit)
##  - 护盾(任务 48 / 54 / 80): 物理护盾 / 魔法护盾各一份(shields), 每个有一段持续时间(怪物表里的没有时间限制), 可以分成几层(任务 80, 外层先用),
##    每一层有一份上限: 盾值(一共能吸收多少对得上的伤害)或者次数(挡几下, 每一下整个挡下)。对得上的那一下先让这一层挡, 这一层用完就碎、下一层从满的开始,
##    最后一层碎了护盾才没, 时间到了自己没(见 gain_shield / _absorb)。
##    物理护盾 = 霸体 + 挡物理伤害; 魔法护盾 = 挡魔法伤害 + 魔法那一下的受击反应 / 控制类异常状态 / 减益都无效
##    + 魔法的持续伤害不掉血(见 has_shield / take_hit / _unmoved_by / try_ailment / _dot_tick)
##  - 人物方打中普通怪或精英后的追击、动量和保护由 HitPhysics 按目标分别处理，首领保留原受击规则。
##  - 倒地 / 起身(和 DNF 一样): 被挑飞的落地之后倒地, 被击倒的当场倒下, 躺够了起来; 起身期间无敌(见 take_hit / _enter_down / is_invincible)
##  - 命中 / 暴击(和 DNF 一样): 地上的范围碰到了受击圆、高度也重合, 还要掷命中率(100 + 自己的命中率 - 目标的回避率 - 等级压制), 没打中就穿过去;
##    打中了再掷暴击(物理 / 魔法的暴击率分开), 暴击伤害是普通伤害的 1.5 倍起、物理和魔法都乘它, 乘数是伤害的最后一步
##    (基数 150% + 属性 crit_dmg 的加成, 见 hit_chance / crit_chance / crit_multiplier / damage_taken; 掷骰在 BattleSpace)
##    星蚀可将技能暴击的额外部分转成独立流血层，按已过防御的余额平摊。蔓星在定身被致死的直击或跳伤清除前传播一次。
##    蚀血石使佩戴者的直击与持续伤害都无法暴击。绑定技能打穿无盾目标时再按扣血量追加一层独立流血。
##   - 一次攻击的好几段里, 每一段有判定窗口的到了时刻由 _release 放出去一个东西(人物和怪物都会放): 近身判定(AttackDef.Kind.MELEE,
##     普攻 / 技能的普通判定段)是一个不动的 Strike(静止的弹幕: 放出去那一刻抄下脚底位置 / 朝向 / 离地高度, 之后不跟着人走);
##     飞行物 / 持续区域 / 召唤物是另外几种。实体自己身上不挂判定框
##   - 空中技能(和 DNF 一样, 配置里的 air): hover 的动作期间停在空中, land 的动作一开始就快速下落(见 start_attack / _tick_vertical)
##   - 减益(和 DNF 的减速 / 减防类技能一样): 打中了挂一段时间, 时间在这里往下走; 属性减成怎么并进能力由人物 / 怪物自己决定
##     (Player / Monster 的 _on_debuffs_changed)
##   - 属性强化 / 抗性(和 DNF 的属强 / 属抗一样): 带属性的攻击(AttackDef.elements, 可以有几种; 出招的人有属性攻击的也带上)减完防御之后、乘暴击之前
##     乘 (1 + (攻方属强 - 目标属抗) / 220), 带几种的按差值最高的那一种算(任务 82, 见 Hitbox.best_element_on); 属强 / 属抗在 element_power / element_resist
##     (见 damage_taken); 属性攻击在 attack_elements(任务 82, 见 Player._collect_attack_elements)
##   - 伤害减免(任务 79, 和 DNF 的"所受伤害减少"一样): 受到的伤害按百分比少掉——打中的一下(背击 / 浮空的后面、暴击的前面)、陷阱、持续伤害(上的时候算进每一跳)都乘
##     (1 - 减免 / 100), 各处加起来正的那一头最多减到 combat.damage_reduction.max(DNF 是 75), 负的 = 受到的伤害增加(见 damage_reduction / taken_scale / reduce_damage);
##     护盾吸收的是减免之后的数
##   - 伤害倍率(damage_scale): 打出去的伤害乘它。怪物 / 召唤物一直是 1; 人物的是特殊能力条按档位给的那一个(蒸汽师的温度, 见 Player.damage_scale)
##   - 异常状态(和 DNF 的灼烧 / 眩晕一样, 见 apply_ailment): 打中了掷发动几率, 上了挂在身上一段时间——持续伤害每隔 0.5 秒掉一跳,
##     眩晕 / 冰冻 / 睡眠 / 石化动不了(is_disabled)、束缚走不了、混乱颠倒人物的方向(怪物站着不出招); 霸体、浮空 / 倒地的不上控制,
##     被挑飞 / 击倒会解掉控制; 死了 / 重生清掉
##     任务 83: 写了 stack 的持续伤害一种叠几层(每一层自己的钟、自己的一跳多少); 写了 thaw 的持续伤害和冰冻不能共存——后上的那一种把先上的解掉、
##     剩下的持续伤害一次性结算(见 _settle_thawed); 睡眠挨了一下就醒(见 wake_up); 破甲按百分比减防御(见 guard_against)
##   - 读条(和 DNF 的读条技能一样, 任务 70): 一招写了读条时间(AttackDef.cast_time)的, 出招先站着读条这么久——动作还没开始、一段判定都没放、
##     不动不前冲, 读完了动作才从头开始(见 _tick_cast)。读条期间挨了一下有受击反应的(硬直 / 击飞 / 倒地)、或者被上了控制类异常状态, 读条就断了:
##     后面的动作和判定都没有了(发 cast_broken; 束缚也算——它本来就让手里的攻击作废); 霸体的不断(读条期间霸不霸体见 has_super_armor)。
##     死了 / 重生 / 被挑飞落地那种作废不算打断(不发)。人物的 MP / 冷却在出手那一刻就扣了 / 开始走了, 被打断不退(和 DNF 一样)。
##     界面: 人物和精英 / Boss 读条时 HUD 顶上报一条(hud.gd)
##
## 子类实现 _tick_behavior() 来决定移动、跳跃、攻击(只在站立 / 跑动 / 跳跃的时候跑)。

signal died(entity: Entity)
## 实扣 HP 时立即报告，覆盖直接伤害、陷阱和异常。完全吸收和属性上限变化不算。
signal injured
signal hit_taken(target: Entity, attacker: Entity, hitbox: Hitbox)
signal attack_started(entity: Entity, def: AttackDef)
signal attack_active(entity: Entity, hitbox: Hitbox)
## 一段判定放出去了(近身 / 飞行物 / 持续区域 / 召唤物都算, 见 _release): 这一段自己配了特效(AttackDef.fx)的话界面在这时放。
## 人物和怪物的都有, 由 BattleSpace 汇总成一个信号(BattleSpace.fx_released)
signal fx_released(entity: Entity, def: AttackDef)
## 时间轴上的事件到了(Spine 的动画里打的; 现在只有 sfx:<音效名> 一种, 见 Art 的文件头): 界面在这时放声音。
## 人物和怪物的都有, 由 BattleSpace 汇总成一个信号(BattleSpace.anim_event)
signal anim_event(entity: Entity, name: String)
## 护盾吸收了一下伤害的一部分 / 全部(见 _absorb): amount = 这一下吸收了多少。人物和怪物的都有, 由 BattleSpace 汇总(BattleSpace.shield_absorbed)
signal shield_absorbed(entity: Entity, kind: int, amount: int)
## 一个护盾碎了: 最后一层用完了(见 _absorb; 时间到了自己没的不发)。由 BattleSpace 汇总(BattleSpace.shield_broken)
signal shield_broken(entity: Entity, kind: int)
## 一个护盾的一层碎了、还有层在(任务 80, 见 _absorb): left = 还剩几层。最后一层碎了发的是 shield_broken。由 BattleSpace 汇总(BattleSpace.shield_layer_broken)
signal shield_layer_broken(entity: Entity, kind: int, left: int)
## 读条读完了, 动作从这一帧开始(任务 70, 见 _tick_cast)。人物的读条技能在这时才真的放出去(Player._on_cast_finished)
signal cast_finished(entity: Entity, def: AttackDef)
## 读条被打断了(读条期间挨了有受击反应的一下 / 被上了控制类异常状态, 见 _break_cast): 这一招后面的动作和判定都没有了。
## 死了 / 重生 / 被挑飞落地那种作废不算(不发)。由 BattleSpace 汇总(BattleSpace.cast_broken), 界面在施法条上报一声
signal cast_broken(entity: Entity, def: AttackDef)

enum Team { PLAYER, MONSTER }
## 状态: 受击(HURT)= 硬直(被挑飞的在空中); 倒地(DOWN)= 躺在地上; 起身(GET_UP)= 正在起来, 期间无敌
enum State { IDLE, MOVE, JUMP, ATTACK, HURT, DOWN, GET_UP, DEAD }

const GRAVITY := 4663.0
const KNOCKBACK_DECAY := 3840.0
## 贴到障碍边缘时留的缝隙, 避免浮点误差导致一直处于"重叠"状态
const CONTACT_GAP := 0.5
const FLASH_SHADER := preload("res://assets/shaders/hit_flash.gdshader")
## 霸体的颜色: 身上泛的黄光、挨打时闪的黄
const ARMOR_COLOR := Color(1.0, 0.84, 0.36)
## 霸体的黄光常驻有多亮(在它上下呼吸, 见 _process)
const ARMOR_GLOW := 0.2
## 影子的脚本(场景里没带 Shadow 的时候自己建, 见 _make_anim)
const SHADOW_SCRIPT := preload("res://scripts/shadow.gd")
## 倒地 / 起身的动作(精灵 / 骨架里要有)
const DOWN_ANIM := "down"
const GET_UP_ANIM := "get_up"
## 起身无敌时闪烁的透明度在它上下(见 _process)
const INVINCIBLE_ALPHA := 0.55
## 读条期间播的动作(任务 70): 场景里的精灵图 / 骨架做了它的播它, 一张图的怪物是程序动出来的(见 PictureAnim);
## 没做的定格在这一招动作的第一帧(起手的样子, 见 _play_cast)
const CAST_ANIM := &"cast"
## 读条剩下的不足这么多就算读完了: 每帧减 delta 的浮点误差会让正好落在帧边界上的读条多拖一帧
const CAST_EPS := 0.0001

@export var team: Team = Team.MONSTER
@export var display_name := "Entity"
@export var max_hp := 100
## 移动速度(像素 / 秒)。场景里的值只在没套表的时候用得上: 人物的基础值在人物表里(Player._ready 读 character.json 的 move_speed), 怪物的在怪物表里(Monster.apply_def)
@export var move_speed := 549.0
@export var jump_vz := 1646.0
@export var auto_free_on_death := true
@export var idle_animation := "idle"
@export var move_animation := "move"
## 脚底占地区域(宽 × 纵深), 只用于地形卡位(没写受击圆半径的, 受击圆的半径取它的宽度的一半, 见 circle_radius)
@export var footprint := Vector2(66, 33)
## 受击圆的半径(像素, 任务 64): 圆心 = 脚底。> 0 = 自己写的(怪物表的 hurt_radius; 人物读的是职业表的——职业链上一直没写才是人物表的 combat.area.hurt_radius,
## 见 Player._sync_hurt_radius); <= 0 = 没写, 取占地宽度的一半(Monster.apply_def 套怪物表的占地)。够不够得着看 circle_radius, 规则在 Hitbox.reaches
## (陷阱碰没碰到它也算踩上, 见 Trap)
var hurt_radius := -1.0
## 能否走进开着的门洞(穿过场地边缘)。只有玩家打开; 怪物始终被边缘挡住。
@export var can_use_doors := false

## 攻击力: 这个人的伤害按它放大, 100 = AttackDef.damage 写的原值(见 Hitbox.damage)。怪物固定 100, 玩家按装备和力量算
var attack_power := 100
## 魔法攻击力: 魔法伤害(AttackDef.magic)按它放大, 100 = 原值。怪物固定 100, 玩家按装备和智力算
var magic_power := 100
## 无视防御的那一部分物理 / 魔法攻击力(任务 84, DNF 的"无视防御的物理 / 魔法攻击力"): 已经算在 attack_power / magic_power 里,
## 伤害里出自这一部分的那一段不乘防御的减伤(见 Hitbox.ignore_damage / damage_taken; 持续伤害的每一跳见 _dot_layer)。
## 怪物 0; 人物是各处 ignore_atk / ignore_matk 的合计(Player._refresh_stats); 召唤物照抄人物的(Summon.inherit)
var ignore_attack := 0
var ignore_magic := 0
## 打出去的伤害是原来的几倍(见 Hitbox.damage): 怪物 / 召唤物一直是 1; 人物的按特殊能力条的档位算(覆写, 见 Player.damage_scale)
func damage_scale(_def: AttackDef) -> float:
	return 1.0

## 防御力: 受到的伤害按它减免(见 damage_taken)。怪物没有防御, 玩家按装备和体力算
var defense := 0
## 魔法防御力: 受到的魔法伤害按它减免。怪物没有防御, 玩家按装备和精神算
var magic_defense := 0
## 命中率(%): 加在自己"能不能打中"上(见 hit_chance)。怪物是怪物表的 hit, 人物按装备和被动 / 增益算
var accuracy := 0.0
## 回避率(%): 别人打自己时从命中率里扣掉(见 hit_chance)
var evasion := 0.0
## 暴击率(%): 打出的物理 / 魔法伤害有多大概率是暴击(见 crit_chance)。怪物的两个是同一个值(怪物表的 crit), 人物 = 配置的基础值 + 加成
var crit_rate := 0.0
var magic_crit_rate := 0.0
## 暴击伤害的加成(%): 加在配置的基数上(见 crit_multiplier)。人物 = 属性 crit_dmg 的合计, 怪物 = 怪物表的 crit_dmg + 减益 / 增益的(任务 78)
var crit_damage := 0.0
## 暴击抗性(%): 别人打自己的时候, 掷暴击用的暴击率减这么多(见 BattleSpace._resolve; 持续伤害的暴击那一掷也扣, 见 _dot_tick)。
## 人物 = 属性 crit_resist 的合计, 怪物 = 怪物表的 crit_resist + 减益 / 增益的(任务 78); 可以是负的(更容易被暴击)
var crit_resist := 0.0
## 伤害减免(%, 任务 79): 受到的伤害按百分比减少——打中的一下(背击 / 浮空的后面、暴击的前面, 见 damage_taken)、陷阱(Trap.damage_on)、持续伤害(上的时候算进每一跳, 见 apply_ailment)
## 都乘 (1 - 减免 / 100), 正的那一头最多减到 combat.damage_reduction.max(见 taken_scale); 负的 = 受到的伤害增加。
## 人物 = 属性 dmg_reduce 的合计, 怪物 = 怪物表的 dmg_reduce + 减益 / 增益 / 减速类异常状态的(Player / Monster 的 _refresh_stats); 召唤物不照抄人物的
var damage_reduction := 0.0
## 属性强化 / 属性抗性(键 = ItemDB.ELEMENTS 的 id; 没有这一项 = 0): 自己打出去的、挨的那一种属性的攻击按它放大 / 减免(见 damage_taken)。
## 怪物是怪物表的 res(见 Monster.apply_def), 人物按装备和被动 / 增益 / 减益算(Player._refresh_stats)
var element_power: Dictionary = {}
var element_resist: Dictionary = {}
## 属性攻击(任务 82, 和 DNF 的武器附魔 / 属性契约 / 属性药水一个意思): 自己打出去的攻击都带上这些属性(AttackDef.Element, 按次序)——普攻和没写属性的技能
## 因此吃自己的属强、目标按属抗减免, 自带属性的技能和它们并在一起(Hitbox.elements), 几种的按差值最高的那一种算(Hitbox.best_element_on)。
## 怪物 / 召唤物没有来源, 是空的; 人物的 = 穿着的装备 + 学了的被动技能 / 特性 + 身上的增益(Player._refresh_stats)
var attack_elements: Array[AttackDef.Element] = []
## 异常状态抗性(点): 别人给自己上异常状态的几率、身上持续伤害每一跳的伤害按它减免(见 AilmentDB.chance)。
## 怪物是怪物表的 ailment_resist, 人物是属性 ailment_resist 的合计
var ailment_resist := 0.0
## 画面(Visual)放大几倍 / 染成什么颜色: 进场景树和重生的时候套上去。怪物的配置里可以改(见 Monster.apply_def)
var visual_scale := 1.0
var tint := Color.WHITE
## 一直霸体(怪物表的 armor, 见 Monster.apply_def)。出招时的霸体在 AttackDef.super_armor, 人物的增益也能给(见 Player.has_super_armor);
## 带着物理护盾的时候也是霸体(见 has_super_armor)
var super_armor := false
## 身上的护盾: 种类(CharacterDB.Shield)-> {"left": 还剩几秒, "total": 一共几秒, "layers": 还剩几层, "layers_total": 一共几层, 再加上这一层的上限——
## 按盾值的 {"amount": 这一层还剩多少盾值, "amount_total": 每一层多少}; 按次数的 {"hits": 这一层还挡几下, "hits_total": 每一层几下}(任务 80), 两样只能有一样}。
## left / total < 0 = 没有时间限制(怪物表里的那种, 见 SHIELD_FOREVER)。对得上的那一下先让这一层挡, 用完就碎、下一层从满的开始, 最后一层碎了护盾才没(任务 54 / 80)。
## 同一种只有一份, 再挂一次时间 / 层数 / 每一层的上限都取大的(见 gain_shield); 增益技能 / 增益药水 / 怪物表给(看那三处), 定时的过段时间自己没(_tick_shields)
var shields: Dictionary = {}
## 护盾没有时间限制时 left / total 记的数
const SHIELD_FOREVER := -1.0

## 画面(Visual 子节点: 精灵图 Anim 或者 Spine 的节点, 外加量包围盒的节点)。进场景树的时候找, 场景里没带的自己建(见 _make_anim)
var visual: Node2D = null
var _still: Sprite2D
enum Rim { NONE, HERO, FOE, CAST, WARD }
var _rim := Rim.NONE
var _faces_left := false
var _pivot_offset := 0.0

## 静态美术只替换可见图层。保留原动作计时、事件与判定，正式骨架始终优先。
func _show_still(entry: Dictionary) -> bool:
	if visual == null:
		return false
	var tex := RealmArt.crop(entry) if _spine == null else null
	if tex == null:
		if _still != null:
			_flash_mat.set_shader_parameter("preserve_ink", false)
			_set_rim(Rim.NONE)
			_still.hide()
			visual.show()
		return false
	if _still == null:
		_still = Sprite2D.new()
		_still.name = "Illustration"
		_still.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(_still)
	_still.texture = tex
	_still.offset = Vector2(0, -tex.get_height() * 0.5)
	_pivot_offset = tex.get_width() * 0.5 - float(entry.get("pivot_x", tex.get_width() * 0.5))
	_still.scale = Vector2.ONE * float(entry.height) / tex.get_height()
	_still.material = _flash_mat
	_flash_mat.set_shader_parameter("preserve_ink", true)
	# 采样步长换算到整张图集。不同分辨率的角色在同一镜头下用相同的线宽。
	var atlas := tex.atlas.get_size()
	var uv := Rect2(tex.region.position / atlas, tex.region.size / atlas)
	_flash_mat.set_shader_parameter("ink_uv", Vector4(uv.position.x, uv.position.y, uv.end.x, uv.end.y))
	_flash_mat.set_shader_parameter("ink_step", Vector2.ONE / (atlas * _still.scale))
	_faces_left = entry.get("left", false)
	_still.show()
	visual.hide()
	_align_still()
	return true

func _align_still() -> void:
	if _still != null and _still.visible:
		# 静态图在同一落脚点上跟随悬空高度。倒地或被挑飞时由原来的判定层负责降低高度。
		_still.position = visual.position
		if _picture != null:
			_still.position.y -= _picture.lift_now() * visual.scale.y
		_still.flip_h = (facing < 0) != _faces_left
		_still.offset.x = _pivot_offset * (-1 if _still.flip_h else 1)
		_still.modulate.a = visual.modulate.a

## 画面: 精灵图(SpriteAnim)/ Spine 骨骼动画(SpineAnim)/ 一张图(PictureAnim), 规矩见 EntityAnim。进场景树的时候建(_make_anim), 人物换职业时换(set_spine)
var anim: EntityAnim = null
## 包围盒从哪儿量(精灵图的 SpriteBoundsProvider / Spine 的 SpineBoundsProvider): 进场景树的时候定, 换画面时跟着换
var bounds_provider: BoundsProvider = null
## 场景里那份精灵图 / 它的包围盒(Spine / 一张图顶替的时候留着, 换回来还用)和 Spine 那一份(null = 现在不是 Spine)
var _sprite_anim: SpriteAnim = null
var _sprite_bounds: BoundsProvider = null
var _spine: SpineAnim = null
## 一张图的那一份(PictureAnim, 任务 65); null = 现在不是
var _picture: PictureAnim = null

var hp := 100
var facing := 1                      ## 1 朝右, -1 朝左
var velocity := Vector2.ZERO         ## 地面平面上的速度 (x, 纵深), 由子类的行为决定
var knockback := Vector2.ZERO        ## 受击击退速度, 自动衰减
var vz := 0.0                        ## 垂直速度, 向上为正
var height := 0.0                    ## 离地高度
var state: State = State.IDLE
var bounds := Rect2()                ## 世界坐标包围盒 = 碰撞体
## 计算 bounds 时脚底所在的位置。包围盒相对脚底的偏移 = bounds - _bounds_feet,
## 瞬移(换房间 / 复活 / 重生)之后这个偏移依然正确, 不会拿旧位置的包围盒去卡位
var _bounds_feet := Vector2.ZERO
## 这次攻击的全部判定段, 按时间排好(多段技能有好几段; 普通攻击 / 怪物只有一段); _next_segment = 轮到第几段
var _segments: Array[AttackDef] = []
var _next_segment := 0
## 这一段的近身判定窗口开着(from ~ to): 判定生效期间的前冲只在这时有(空中没有)
var _lunging := false
## 出招那一刻冻住的身体(包围盒相对脚底的形状, 存成朝右的样子)和它是不是还冻着: 只在攻击状态里用(见 _freeze_body)
var _body := Rect2()
var _body_frozen := false
var hitstop := 0.0                   ## 顿帧剩余时间
## 状态还剩多久(秒): HURT = 硬直, DOWN = 躺着, GET_UP = 起身的动作
var hurt_timer := 0.0
## 挨了一下击倒的、还没倒: 在空中的落地之后倒地这么久(秒); 0 = 没有待倒地的
var _pending_down := 0.0
var _control_grace := 0.0
var _slam_pending := false
## 空中放的技能动作(hover, 滞空)期间不下落: 开始攻击的时候按"在不在空中"记下(见 start_attack / _tick_vertical)
var _hover := false
## 身上的减益: 名字 -> {"left": 还剩几秒, "total": 一共几秒, "stats": 属性减成(键 -> 数值), "source": 谁上的}
var debuffs: Dictionary = {}
## 身上的异常状态: 种类 id -> {"def": AilmentDef, "layers": [一层 {"left": 还剩几秒, "total": 一共几秒, "source": 谁上的,
## 持续伤害再多 "tick"(距下一跳几秒)和 "per_tick"(一跳掉多少, 上的时候算好的), 会暴击的多 "crit", 睡眠回血的多 "heal"(攒着的小数)}]}。
## 一般只有一层; 写了 stack 的持续伤害可以叠几层(任务 83, 见 apply_ailment), 每一层各走各的钟
var ailments: Dictionary = {}
## 免疫这一种"状态"的名字(英文原文, 翻译键)和颜色: 身上免疫着异常状态的时候 statuses() 里多出来的一项
const IMMUNITY_NAME := "Ailment Immunity"
const IMMUNITY_COLOR := Color("bfe6ff")
## 还免疫异常状态几秒(> 0 的时候哪种异常状态都上不了, 见 can_take_ailment; 消耗品给的, 见 Player.use_consumable)。
## 只拦新上的, 已经挂在身上的靠 cure_ailments; 死了 / 重生 / 读档清掉
var ailment_immunity := 0.0
## 这一段免疫一共几秒(状态图标按剩下的比例画)
var ailment_immunity_total := 0.0
## 身上挂着的那一种控制类异常(眩晕 / 冰冻 / 束缚 / 睡眠 / 石化 / 混乱的种类 id); "" = 没有。同时只挂一种(见 apply_ailment)
var _control := ""
## 倒地期间包围盒从脚底(地面)起至少这么高 = 倒下之前的身高 + 画面悬空的高度(见 _update_bounds / EntityAnim.hover_height)
var _down_height := 0.0
## 起身的无敌闪了多久(秒); 0 = 现在没有在闪
var _blink_time := 0.0
var attack_def: AttackDef = null
var attack_time := 0.0
## 读条还剩多久(秒; > 0 = 正在读条, 见 is_casting)、这一招的读条一共多久(按速度算过的 AttackDef.cast_time)。
## 两个数只在 start_attack 里定: 作废了的话 is_casting 先看 attack_def(已经是空的), 不用另外清
var _cast_left := 0.0
var _cast_total := 0.0
## 读条的姿势是"定格在这一招动作的第一帧"(画面里没有 cast 这个动作的那种, 见 _play_cast): 读条期间别处让动画接着播了(顿帧完了), 每帧按住(见 _tick_cast)
var _hold_cast := false
## true 时忽略行为输入(切换房间的过程中由 Dungeon 设置)
var input_locked := false

var _flash := 0.0
var _flash_mat: ShaderMaterial
## 霸体的黄光亮了多久了(秒); 0 = 现在没有亮着
var _glow_time := 0.0
## 眩晕的时候挂在头顶转星星的小节点; 中了眩晕才建, 眩晕过了藏起来(见 _sync_ailment_look)
var _stars: StunStars = null
## 睡眠的时候挂在头顶往上飘的三个小 z(任务 83); 中了睡眠才建, 睡眠过了藏起来(见 _sync_ailment_look)
var _zzz: SleepMarks = null
var arena: Arena = null
var battle: BattleSpace = null

func _enter_tree() -> void:
	# 换房间时 Dungeon 会把玩家 reparent 到新房间的 World(先离开再进入场景树), 这里重新登记
	if battle != null:
		battle.register_entity(self)

func _ready() -> void:
	# arena 一般由 Dungeon / Room 在 add_child 之前指定; 没指定就自己找(单独摆一块场地的用法)
	if arena == null:
		arena = get_tree().get_first_node_in_group("arena") as Arena
	battle = get_tree().get_first_node_in_group("battle_space") as BattleSpace
	if battle == null:
		push_warning("%s: 场景里缺少 BattleSpace 节点" % name)
	else:
		battle.register_entity(self)
	hp = max_hp
	_flash_mat = ShaderMaterial.new()
	_flash_mat.shader = FLASH_SHADER
	_make_anim()
	_enter_state(State.IDLE)
	_apply_look()
	_sync_visual()
	_update_bounds()

func _exit_tree() -> void:
	if battle != null and is_instance_valid(battle):
		battle.unregister_entity(self)
		# 它放出去的近身判定 / 飞行物 / 持续区域跟着没了: 判定按攻击者算(Hitbox.attacker), 这个实体一释放就没法结算了。
		# 换房间时它们本来就在旧房间里, 一起没了; 怪死了 1.3 秒后释放, 它留下的区域 / 还在飞的飞行物到那时候为止
		for h in battle.hazards:
			if h.caster == self:
				h.vanish(false)   # 此刻旧房间可能正忙于卸载，尾效随判定一起回收。

## 已经飞出来的控制招也要遵守保护期。对玩家按难度战术检查，对敌人只管正在脱离连段的怪。
func control_protected(source: Entity) -> bool:
	if self is Monster and (self as Monster).motion.guarded and source != null and source.team == Team.PLAYER:
		return true
	return self is Player and source is Monster and source.tactics != null and (_control_grace > 0.0 or _controlled())

func _controlled() -> bool:
	return _control != "" or _pending_down > 0.0 or state in [State.DOWN, State.GET_UP]

func _physics_process(delta: float) -> void:
	if self is Player:
		_control_grace = 0.8 if _controlled() else maxf(0.0, _control_grace - delta)
	_tick_debuffs(delta)
	_tick_ailments(delta)
	_tick_shields(delta)
	if hitstop > 0.0:
		hitstop -= delta
		# 整帧时间相减后可能还余下 10^-17 秒，不能多停一帧。
		if hitstop <= 0.000001:
			hitstop = 0.0
			anim.resume()
		return
	_tick_state(delta)
	# 冻住(冰冻 / 石化): 动画停在当前这一帧。状态一换 _enter_state 会重新播, 所以每帧都按住
	if _held_still() and anim.is_playing():
		anim.pause()
	_tick_vertical(delta)
	_move(delta)
	# 先同步显示位置, 再推进画面(Spine 是手动更新的: 顿帧 = 上面已经 return 了, 不走到这儿), 再计算包围盒,
	# 保证碰撞体与这一帧实际显示的画面一致
	_sync_visual()
	anim.step(delta)
	_update_bounds()

## 过门后逻辑位置已在对面。原街区只留一张静态立绘，随旧场景一起隐去，不复制实体和判定。
func departure_image() -> Sprite2D:
	if _still == null or not _still.visible:
		return null
	var image := _still.duplicate(0) as Sprite2D
	get_parent().add_child(image)
	image.global_transform = _still.global_transform
	return image

## 只取当前画面的身体，左右留掉披风和武器的空隙。没有立绘的角色用现有世界包围盒。
func cover_body() -> Rect2:
	if _still == null or not _still.visible:
		return bounds
	var body := _still.global_transform * _still.get_rect()
	var width := minf(body.size.x * 0.78, body.size.y * 0.78)
	body.position.x += (body.size.x - width) * 0.5
	body.size.x = width
	return body

func _set_rim(value: Rim) -> void:
	if value != _rim:
		_rim = value
		_flash_mat.set_shader_parameter("rim", value)

func _process(delta: float) -> void:
	if _still != null and _still.visible:
		if not is_instance_valid(arena) or not arena.get_parent() is Room or is_dead():
			_set_rim(Rim.NONE)
		elif team == Team.PLAYER:
			_set_rim(Rim.HERO)
		elif is_casting():
			_set_rim(Rim.WARD if attack_def.kind == AttackDef.Kind.BUFF else Rim.CAST)
		else:
			_set_rim(Rim.FOE)
	if _flash > 0.0 and hitstop <= 0.0:
		_flash = move_toward(_flash, 0.0, delta * 5.0)
		_flash_mat.set_shader_parameter("flash", _flash)
	# 霸体的黄光 / 魔法护盾的光: 呼吸似的一明一暗(两个都有的时候只用霸体的黄)。都没有了 / 死了就灭掉
	if (has_super_armor() or has_shield(CharacterDB.Shield.MAGIC)) and not is_dead():
		_glow_time += delta
		var color: Color = ARMOR_COLOR if has_super_armor() else CharacterDB.SHIELD_COLORS[CharacterDB.Shield.MAGIC]
		_flash_mat.set_shader_parameter("glow_color", color)
		_flash_mat.set_shader_parameter("glow", ARMOR_GLOW + 0.07 * sin(_glow_time * 5.0))
	elif _glow_time != 0.0:
		_glow_time = 0.0
		_flash_mat.set_shader_parameter("glow", 0.0)
	# 起身无敌: 半透明地一闪一闪; 不无敌了就恢复不透明
	if is_invincible():
		_blink_time += delta
		_flash_mat.set_shader_parameter("alpha", INVINCIBLE_ALPHA + 0.25 * sin(_blink_time * 24.0))
	elif _blink_time != 0.0:
		_blink_time = 0.0
		_flash_mat.set_shader_parameter("alpha", 1.0)

func is_airborne() -> bool:
	return height > 0.0 or vz != 0.0

func is_dead() -> bool:
	return state == State.DEAD

## 现在是不是无敌(起身期间, 和 DNF 的起身无敌一样): 攻击直接穿过, 不掉血、不发 hit_taken
## (见 BattleSpace._resolve_hits / take_hit)
func is_invincible() -> bool:
	return state == State.GET_UP

## 现在是不是动不了手: 受击硬直 / 倒地 / 起身, 或者中了眩晕 / 冰冻(见 is_stunned)。
## 这几种状态下不能移动、跳跃、攻击、放技能
func is_disabled() -> bool:
	return state == State.HURT or state == State.DOWN or state == State.GET_UP or is_stunned()

## 现在是不是霸体: 一直霸体的(怪物表的 armor), 正在出一招带霸体的攻击 / 技能(AttackDef.super_armor), 或者身上带着物理护盾(盾值还没扣完的)。
## 人物的增益也能给霸体, Player 在这上面加。霸体 = 挨打照样掉血, 但动作不停(见 take_hit); 控制类的异常状态也上不了(见 can_take_ailment)。
## 读条期间(任务 70)这一招写了 cast_armor 的听它的: 读条期间不霸体的, 常驻霸体的怪 / 带物理护盾的也打得断; 读条期间霸体的, 这一招自己不霸体也不断
func has_super_armor() -> bool:
	if is_casting() and attack_def.cast_armor >= 0:
		return attack_def.cast_armor == 1
	return super_armor or has_shield(CharacterDB.Shield.PHYSICAL) or (state == State.ATTACK and attack_def != null and attack_def.super_armor)

# ---------------------------------------------------------------- 护盾
## 挂上 kind 这种护盾(CharacterDB.Shield), 持续 seconds 秒, 一共 layers 层(至少 1, 不写 = 1), 每一层的上限是 amount 点盾值(任务 54)或者 hits 下(任务 80:
## 不问伤害多大, 每一下整个挡下)。hits > 0 = 按次数的盾(这时候不看 amount); 不然是按盾值的, amount 负数 / 不写 = 用配置里的默认盾值(combat.shield)。
## seconds 负数 = 没有时间限制(怪物表里一直带着, 见 Monster.apply_def)。盾值取整之后 <= 0 的挂不上(吸收不了伤害的护盾不算护盾)。
## 同一种护盾只有一份、不叠加: 再挂一次剩下的时间和剩下的层数各取"原来的"和"新给的"里大的(一直有的不会被定时的改掉); 每一层的上限同一种类的
## (都是按盾值 / 都是按次数)也取大的——被吃掉一部分之后再挂 = 补回满的; 换了种类的(一个按盾值一个按次数)上限整份换成新给的那一种(层数照旧取大的)。
## 人物的来源是增益技能 / 增益药水(Player._apply_buff / _use_effect: 跟着增益的持续时间), 死了 / 重生不丢(增益现在就是带着走的)
func gain_shield(kind: int, seconds: float, amount := -1.0, hits := -1, layers := 1) -> void:
	var by_hits := hits > 0
	var size := maxi(hits, 1) if by_hits else roundi(CharacterDB.shield_amount(kind) if amount < 0.0 else amount)
	if size <= 0:
		return
	layers = maxi(layers, 1)
	var old: Dictionary = shields.get(kind, {})
	var was := float(old.get("left", 0.0))
	if seconds < 0.0 or was < 0.0:
		shields[kind] = {"left": SHIELD_FOREVER, "total": SHIELD_FOREVER}
	else:
		shields[kind] = {"left": maxf(seconds, was), "total": maxf(seconds, float(old.get("total", 0.0)))}
	var s: Dictionary = shields[kind]
	s["layers"] = layers if old.is_empty() else maxi(layers, int(old.get("layers", 1)))
	s["layers_total"] = layers if old.is_empty() else maxi(layers, int(old.get("layers_total", 1)))
	# 每一层的上限取大的。第一次挂、换了种类(按盾值 <-> 按次数)的时候老的那份里没有这一个键, 取出来是 0——上限整份就是新给的, 不用另外判
	var key := "hits" if by_hits else "amount"
	s[key] = maxi(size, int(old.get(key, 0)))
	s[key + "_total"] = maxi(size, int(old.get(key + "_total", 0)))

## 挂上配置里的一个护盾(ShieldSpec, 读法见 CharacterDB.parse_shields): 每一层的上限按 rank 级算, 持续 seconds 秒。三处来源(增益技能 / 增益药水 / 怪物表)都用它
func gain_shield_spec(spec: CharacterDB.ShieldSpec, seconds: float, rank := 1) -> void:
	var size := spec.size_at(rank)
	gain_shield(spec.kind, seconds, -1.0 if spec.by_hits() else float(size), size if spec.by_hits() else -1, spec.layers_at(rank))

## 身上 kind 这种护盾比"layers 层、每一层 amount 盾值 / hits 下"(参数同 gain_shield: hits > 0 是按次数的, 不然 amount 负数 = 默认盾值)给的少:
## 身上没有这种护盾 / 种类不一样(一个按盾值一个按次数)/ 剩的层数少 / 这一层剩的上限少——都是"再挂一次有用"。增益药水"没效果不消耗"看它(Player._use_effect)
func shield_run_down(kind: int, amount := -1.0, hits := -1, layers := 1) -> bool:
	var s: Dictionary = shields.get(kind, {})
	if s.is_empty() or int(s.get("layers", 1)) < layers:
		return true
	# 换了种类(一个按盾值一个按次数)的身上没有问的那一个键, 取出来是 0、一定比给的少——不用另外判
	var size := maxi(hits, 1) if hits > 0 else roundi(CharacterDB.shield_amount(kind) if amount < 0.0 else amount)
	return int(s.get("hits" if hits > 0 else "amount", 0)) < size

## 身上的护盾比配置里这一个(ShieldSpec, 按 rank 级)给的少(见 shield_run_down)
func shield_spec_run_down(spec: CharacterDB.ShieldSpec, rank := 1) -> bool:
	var size := spec.size_at(rank)
	return shield_run_down(spec.kind, -1.0 if spec.by_hits() else float(size), size if spec.by_hits() else -1, spec.layers_at(rank))

## 身上有没有 kind 这种护盾
func has_shield(kind: int) -> bool:
	return shields.has(kind)

## 这一下(magic = 魔法伤害)要对得上的那种护盾在不在身上: 在 = 它的种类(CharacterDB.Shield), 不在 = -1。
## 物理护盾只管物理那一下, 魔法护盾只管魔法那一下。pierce = 这一下无视魔法护盾(暗属性的附加效果, 任务 66): 魔法的那一下当作没有魔法护盾
func shield_against(magic: bool, pierce := false) -> int:
	var kind := CharacterDB.Shield.MAGIC if magic else CharacterDB.Shield.PHYSICAL
	return kind if shields.has(kind) and not (pierce and magic) else -1

## 这一下(magic = 魔法伤害)的伤害 damage 先让对得上的护盾挡(任务 54 / 80), 返回实际要掉多少 HP(全被挡下是 0); 没有对得上的护盾原样返回。
## 按次数的盾: 这一下整个挡下, 这一层还剩的次数减 1, 次数到 0 这一层碎。
## 按盾值的盾: 吸收 = 伤害和这一层剩余盾值里小的那个, 盾值扣掉它; 这一层扣完就碎, 多出来的伤害落到下一层上接着扣——最后一层多出来的部分才掉血。
## 一层碎了下一层从满的开始(见 _spend_layer); 最后一层碎了护盾当场拿掉(霸体 / 免控 / 身上的光跟着没, 不等时间到)。
## 吸收了一点就发 shield_absorbed(按次数的发这一下的伤害); 碎了一层还有层在的发 shield_layer_broken, 最后一层碎了发 shield_broken——一下打穿好几层的只报最后的结果。
## pierce = 无视魔法护盾(见 shield_against): 伤害不扣盾值直接掉血。
## 持续伤害不走这里(魔法护盾下魔法的持续伤害不掉血、也不扣盾值 / 次数, 见 _dot_tick)
func _absorb(magic: bool, damage: int, pierce := false) -> int:
	var kind := shield_against(magic, pierce)
	if kind < 0 or damage <= 0:
		return damage
	var s: Dictionary = shields[kind]
	var taken := 0
	var rest := damage
	var left := -1   # 这一下碎了一层之后还剩几层(-1 = 没碎)
	if s.has("hits"):
		s["hits"] = int(s["hits"]) - 1
		taken = damage
		if int(s["hits"]) <= 0:
			left = _spend_layer(kind, s)
	else:
		while true:
			var bite := mini(rest, int(s["amount"]))
			s["amount"] = int(s["amount"]) - bite
			rest -= bite
			taken += bite
			if int(s["amount"]) > 0:
				break
			left = _spend_layer(kind, s)
			if left <= 0 or rest <= 0:
				break
	shield_absorbed.emit(self, kind, taken)
	if left > 0:
		shield_layer_broken.emit(self, kind, left)
	elif left == 0:
		shield_broken.emit(self, kind)
	return damage - taken

## 护盾的这一层用完了(盾值扣完 / 次数用完): 还有层在 = 去掉这一层, 下一层从满的开始(盾值 / 次数回到每一层的数), 返回还剩几层;
## 最后一层 = 护盾当场拿掉, 返回 0。报信由调用的一方做(_absorb)
func _spend_layer(kind: int, s: Dictionary) -> int:
	var left := int(s.get("layers", 1)) - 1
	if left <= 0:
		shields.erase(kind)
		return 0
	s["layers"] = left
	if s.has("hits"):
		s["hits"] = int(s.get("hits_total", 1))
	else:
		s["amount"] = int(s.get("amount_total", 0))
	return left

## 身上 kind 这种护盾擦掉, 只按还挂着的增益(buffs: 人物的 Player._buffs / 怪物的 Monster._buffs, 带护盾的那几条里有 "shield" = CharacterDB.ShieldSpec 的列表,
## 技能的还有 "rank")里带的同一种挂回去——每一条按它剩下的时间; 挂回来的不比擦掉之前剩的多(层数 / 这一层剩的盾值或次数, 见 _cap_shield)。
## 一个带护盾的增益到点没了(它那一份跟着没)、人物的常驻来源换了的时候用(Player._rebuild_shield / Monster._tick_buffs): 增益的盾被吃过之后不能借机补满。
## 返回擦掉之前的那一份(空的 = 身上本来没有)
func _rebuild_buff_shields(kind: int, buffs: Dictionary) -> Dictionary:
	var old: Dictionary = (shields.get(kind, {}) as Dictionary).duplicate()
	shields.erase(kind)
	for b: Dictionary in buffs.values():
		for s: CharacterDB.ShieldSpec in b.get("shield", []):
			if s.kind == kind:
				gain_shield_spec(s, float(b["left"]), int(b.get("rank", 1)))
	_cap_shield(kind, old)
	return old

## 身上 kind 这种护盾不比 old(擦掉 / 没之前的那一份)剩的多: 层数、这一层的盾值 / 次数(两份都有的才比; 身上已经没有了的什么都不做)
func _cap_shield(kind: int, old: Dictionary) -> void:
	var now: Dictionary = shields.get(kind, {})
	if old.is_empty() or now.is_empty():
		return
	for key in ["layers", "layers_total"]:
		now[key] = mini(int(now.get(key, 1)), int(old.get(key, 1)))
	for key in ["amount", "amount_total", "hits", "hits_total"]:
		if now.has(key) and old.has(key):
			now[key] = mini(int(now[key]), int(old[key]))

## 护盾的时间往下走(顿帧里也走), 到点的去掉。一直有的(怪物表里的)不走
func _tick_shields(delta: float) -> void:
	if shields.is_empty():
		return
	var expired := false
	for kind in shields:
		var left := float(shields[kind]["left"])
		if left < 0.0:
			continue
		left -= delta
		shields[kind]["left"] = left
		expired = expired or left <= 0.0
	if not expired:
		return
	for kind in shields.keys():
		# 定时的(total >= 0)走完了才去掉; 一直有的 total 也是负数, 永远不走
		if float(shields[kind]["total"]) >= 0.0 and float(shields[kind]["left"]) <= 0.0:
			shields.erase(kind)

# ---------------------------------------------------------------- 状态
func _tick_state(delta: float) -> void:
	match state:
		State.ATTACK:
			_tick_attack(delta)
		State.HURT:
			hurt_timer -= delta
			velocity = Vector2.ZERO
			# 被挑飞的等落地(落地的时候 _tick_vertical 让它倒地)
			if hurt_timer <= 0.0 and not is_airborne():
				_enter_state(State.IDLE)
		State.DOWN:
			# 躺够了起来; 顿帧里不走(见 _physics_process), 所以倒地时挨打只多躺顿帧那一会儿
			hurt_timer -= delta
			velocity = Vector2.ZERO
			if hurt_timer <= 0.0:
				_enter_get_up()
		State.GET_UP:
			hurt_timer -= delta
			velocity = Vector2.ZERO
			if hurt_timer <= 0.0:
				_enter_state(State.IDLE)
		State.DEAD:
			velocity = Vector2.ZERO
		_:
			if is_stunned() or _confused_still():
				# 眩晕 / 冰冻 / 睡眠 / 石化(和混乱着的怪物, 任务 83): 原地什么都不做(在空中 / 受击硬直里的不走这里); 控制过了下一帧照旧
				velocity = Vector2.ZERO
				_set_state_if_changed(State.IDLE)
			else:
				_tick_behavior(delta)

## 混乱着要不要站着不动、不出招(任务 83): 基类不要——人物中了混乱照样能动手, 只是方向颠倒(见 Player._tick_behavior); 怪物要(见 Monster)
func _confused_still() -> bool:
	return false

## 子类实现: 此时处于 IDLE / MOVE / JUMP 状态(站着能动手的时候), 设置 velocity、调用 jump() / start_attack()
func _tick_behavior(_delta: float) -> void:
	pass

func _set_state_if_changed(new_state: State) -> void:
	if state != new_state:
		_enter_state(new_state)

func _enter_state(new_state: State) -> void:
	if new_state == State.ATTACK:
		_freeze_body()
	else:
		_body_frozen = false   # 出招完了: 包围盒照旧跟着画面走
	state = new_state
	# 攻击动作按它自己的速度播(AttackDef.speed: 人物的动作是按攻速 / 施放速度压缩过的时间轴), 其它动作都是原速
	anim.speed_scale = attack_def.speed if state == State.ATTACK and attack_def != null else 1.0
	_play_state()

## 按现在的状态播对应的动作(进状态的时候; 换了一份骨架之后也按它重播, 见 set_spine)
func _play_state() -> void:
	match state:
		State.IDLE:
			anim.play(idle_animation)
		State.MOVE:
			anim.play(move_animation)
		State.JUMP:
			anim.play(&"jump" if vz > 0.0 else &"fall")
		State.ATTACK:
			anim.play(attack_def.anim)
		State.HURT:
			anim.play(&"hurt")
		State.DOWN:
			anim.play(DOWN_ANIM)
		State.GET_UP:
			anim.play(GET_UP_ANIM)
		State.DEAD:
			anim.play(&"dead")

# ---------------------------------------------------------------- 跳跃
func jump() -> void:
	if is_airborne() or is_dead() or is_disabled() or is_rooted():
		return
	vz = jump_vz
	height = 0.01
	_enter_state(State.JUMP)

func _tick_vertical(delta: float) -> void:
	if not is_airborne():
		return
	if _hover and state == State.ATTACK:
		# 滞空(空中技能的 hover): 这一下动作播完之前停在空中, 掉不下去; 挨了一下(进了受击状态)照常掉
		vz = 0.0
		return
	vz -= GRAVITY * delta
	height += vz * delta
	if height <= 0.0:
		height = 0.0
		vz = 0.0
		if state == State.JUMP:
			_enter_state(State.IDLE)
		elif state == State.HURT and _pending_down > 0.0:
			_enter_down(true)   # 被挑飞的落地了: 倒地

# ---------------------------------------------------------------- 攻击
## 开始一次攻击。def 是第一段判定(带着动画 / 时长), 多段技能的后面几段在 def.segments 里。
## 空中技能(配置里的 air): 在空中放的时候, hover 的这段时间停在空中(见 _tick_vertical), land 的一开始就很快往下掉(落了地动作接着播)。
## 这一招写了读条时间(AttackDef.cast_time, 任务 70)的先读条: 站着不动摆读条的姿势, 读完了动作才开始(见 _tick_cast)
func start_attack(def: AttackDef) -> bool:
	if state == State.ATTACK or is_dead() or is_disabled():
		return false
	attack_def = def
	attack_time = 0.0
	_cast_left = maxf(def.cast_time, 0.0)
	_cast_total = _cast_left
	_segments.clear()
	_segments.append(def)
	for seg in def.segments:
		_segments.append(seg)
	_next_segment = 0
	_hover = def.hover and is_airborne()
	if def.land and is_airborne():
		vz = -AttackDef.LAND_SPEED
	_enter_state(State.ATTACK)
	if is_casting():
		velocity = Vector2.ZERO   # 读条: 站着不动(出手前还带着走路的速度; 读条期间没有谁再给它速度)
		_play_cast()
	attack_started.emit(self, def)
	return true

## 现在是不是在读条(出了带读条时间的一招、还没读完): 动作没开始、站着不动, 挨控制就断(见 cast_broken)
func is_casting() -> bool:
	return state == State.ATTACK and attack_def != null and _cast_left > 0.0

## 读条还剩多久(秒); 没在读条是 0
func cast_left() -> float:
	return _cast_left if is_casting() else 0.0

## 这一招的读条一共多久(秒, 按速度算过的); 没在读条是 0
func cast_total() -> float:
	return _cast_total if is_casting() else 0.0

## 读条读了几成: 0.0 ~ 1.0(没在读条是 0)
func cast_progress() -> float:
	return clampf(1.0 - _cast_left / _cast_total, 0.0, 1.0) if is_casting() and _cast_total > 0.0 else 0.0

## 读条的姿势(任务 70): 画面里有 cast 这个动作的播它(场景里的精灵图 / 骨架里做了的; 一张图的怪物是程序动出来的, 见 PictureAnim);
## 没做的定格在这一招动作的第一帧(起手的样子), 读条期间每帧按住(见 _tick_cast)
func _play_cast() -> void:
	_hold_cast = not anim.has_animation(CAST_ANIM)
	if _hold_cast:
		anim.play(attack_def.anim, true)
		anim.pause()
	else:
		anim.play(CAST_ANIM, true)

## 读条的一帧: 读条的时间往下走; 读完了动作从头开始(发 cast_finished)。返回之后还在读(is_casting)= 这一帧只有读条
func _tick_cast(delta: float) -> void:
	_cast_left -= delta
	if _hold_cast and anim.is_playing():
		anim.pause()   # 定格在起手的那一帧: 顿帧完了 / 别处让动画接着播的时候这里按住
	if _cast_left > CAST_EPS:
		return
	_cast_left = 0.0   # 读完了: 动作从这一帧开始(attack_time 本来就还是 0)
	anim.play(attack_def.anim, true)
	cast_finished.emit(self, attack_def)

## 读条被打断了(读条期间挨了有受击反应的一下 / 被上了控制类异常状态): 发 cast_broken。调用的一方接着作废这一招(cancel_attack)。
## 死了 / 重生 / 读条之外的作废不发
func _break_cast() -> void:
	if is_casting():
		cast_broken.emit(self, attack_def)

## 作废现在的攻击: 还没放出去的判定段不要了, 已经放出去的近身判定当场没(飞行物 / 持续区域留着: 放出去就不归这一招管了)。
## 不换状态, 调用它的人自己拨状态(受击 / 倒地 / 死亡 / 重生)或者接着打下一段(chain_attack)
func cancel_attack() -> void:
	if battle != null and is_instance_valid(battle):
		for h in battle.hazards:
			if h is Strike and h.caster == self:
				h.vanish()
	attack_def = null
	_segments.clear()
	_next_segment = 0
	_hover = false
	_lunging = false

## 强制取消: 现在的攻击立刻作废(判定框、还没生效的判定段都不要了), 同一帧接着打 def。
## 连击里接下一段、普攻里强制接技能都走这里: start_attack 在攻击状态里不放行, 所以先把状态拨回站立。
## 中间不经过别的状态(_enter_state): 身上冻住的那块包围盒(见 _freeze_body)留给下一段, 不重新量
func chain_attack(def: AttackDef) -> void:
	cancel_attack()
	# start_attack 只在站着 / 跑动 / 跳跃的时候放行; 它马上就把状态换成攻击, 中间不会画出站立的那一帧
	state = State.IDLE
	start_attack(def)
	# 同一个动作接着播同一个动作时 play 不会从头播(普攻和技能多半都用 attack): 这里统一从头播。读条的那一招摆的是读条的姿势, 不动它
	if not is_casting():
		anim.play(attack_def.anim, true)

func _tick_attack(delta: float) -> void:
	if _cast_left > 0.0:
		_tick_cast(delta)
		if _cast_left > 0.0:
			return
	attack_time += delta
	if _lunging and attack_time >= attack_def.active_to:
		_lunging = false
	# 下一段轮到了(单段攻击只有一段; 上一段的近身判定窗口关了才轮得到)。飞行物 / 持续区域 / 召唤物到了时刻交给 _release 放出去;
	# 近身判定窗口是空的(to <= from)就只播动作, 不然放出 Strike（默认静止，贴身碰撞技跟随脚点）——多段技能对同一个目标每一段各命中一次
	if not _lunging and _next_segment < _segments.size() and attack_time >= _segments[_next_segment].active_from:
		attack_def = _segments[_next_segment]
		_next_segment += 1
		if attack_def.kind != AttackDef.Kind.MELEE:
			_release(attack_def)
		elif attack_def.active_to > attack_def.active_from:
			_release(attack_def)
			_lunging = true
	if not is_airborne():
		velocity = Vector2(attack_def.lunge * facing, 0.0) if _lunging else Vector2.ZERO
	if attack_time >= attack_def.duration:
		attack_def = null
		_hover = false
		_lunging = false
		_enter_state(State.JUMP if is_airborne() else State.IDLE)

## 攻击的一段到了时刻, 在这里放出去(人物和怪物共用)。近身判定 / 飞行物挂在所在的 World 里(和实体一起按纵深排序),
## 持续区域挂在那块场地(Arena)下面——换房间都跟着旧房间一起没了; 攻击者是放它的这个实体, 伤害 / 命中 / 暴击按它算。
## 近身判定(Strike)打中了让它顿帧, 别的不让(见 Hazard)。
## 召唤物那一段(kind = summon)不在这里放: 人物的技能在 Player._release 里放替人物打的召唤物, 怪物的招在 Monster._release 里放小弟(Underling)。
## 这个实体离开场景树时, 它放出去的东西跟着没了(见 _exit_tree)
func _release(seg: AttackDef) -> void:
	var world := get_parent()
	if world == null:
		return
	fx_released.emit(self, seg)
	match seg.kind:
		AttackDef.Kind.MELEE:
			var strike := Strike.open(world, arena, self, seg)
			attack_active.emit(self, strike.hitboxes[0])
		AttackDef.Kind.SHOT:
			Projectile.launch(world, arena, self, seg)
		AttackDef.Kind.FIELD:
			Field.open(arena, self, seg)
		_:
			pass

## 顿帧: 暂停移动与动画
func apply_hitstop(duration: float) -> void:
	if duration <= 0.0:
		return
	hitstop = maxf(hitstop, duration)
	anim.pause()

# ---------------------------------------------------------------- 减益
## 给自己上减益 d({"name", "time", "stats"}, 见 SkillDB.debuff), source = 谁上的; warded = 这一下被魔法护盾挡着(BattleSpace 结算时在打之前记下,
## 把护盾打碎的那一下也算; 直接调它不写就是必上的)。
## 和 DNF 的减速 / 减防类技能一样持续一段时间: 同名的减益算一种, 不叠加——再上一次重新计时(剩下的时间取长的), 属性换成这一次的。
## 死了 / 无敌的(起身期间)不上; 魔法护盾挡着的魔法那一下带的也不上(魔法伤害的减益无效)。返回上没上
func apply_debuff(d: Dictionary, source: Entity, warded := false) -> bool:
	if is_dead() or is_invincible():
		return false
	if warded:
		return false
	var name := str(d["name"])
	var old: Dictionary = debuffs.get(name, {})
	debuffs[name] = {
		"left": maxf(float(d["time"]), float(old.get("left", 0.0))),
		"total": maxf(float(d["time"]), float(old.get("total", 0.0))),
		"stats": d["stats"], "source": source,
	}
	_on_debuffs_changed()
	return true

## 减益的时间往下走, 到点的去掉。每帧都走(顿帧里也走)
func _tick_debuffs(delta: float) -> void:
	if debuffs.is_empty():
		return
	var expired := false
	for name in debuffs:
		debuffs[name]["left"] = float(debuffs[name]["left"]) - delta
		expired = expired or float(debuffs[name]["left"]) <= 0.0
	if not expired:
		return
	for name in debuffs.keys():
		if float(debuffs[name]["left"]) <= 0.0:
			debuffs.erase(name)
	_on_debuffs_changed()

## 身上减益的属性合计: 键 -> 数值(和增益的 stats 是同一种键, 见 ItemDB.STAT_INFO)
func debuff_stats() -> Dictionary:
	var totals := {}
	for d in debuffs.values():
		for key in d["stats"]:
			totals[key] = float(totals.get(key, 0.0)) + float(d["stats"][key])
	return totals

## 身上的减益变了(上了 / 到点了 / 清掉了): 人物和怪物在这里重新算能力(Player / Monster)
func _on_debuffs_changed() -> void:
	pass

# ---------------------------------------------------------------- 属性强化 / 异常状态
## 自己第 e 种属性(AttackDef.Element)的属强(resist = false)/ 属抗(true): 各项合计, 没有这一项是 0
func element_stat(e: AttackDef.Element, resist := false) -> float:
	return float((element_resist if resist else element_power).get(AttackDef.element_id(e), 0.0))

## 身上挂着的那一种控制类的定义; 没有控制是 null
func _control_def() -> AilmentDef:
	return AilmentDB.ailment(_control) if _control != "" else null

## 现在是不是动不了(眩晕 / 冰冻 / 睡眠 / 石化挂着): 和受击硬直 / 倒地 / 起身一样算 is_disabled
func is_stunned() -> bool:
	var def := _control_def()
	return def != null and def.stops()

## 现在是不是走不了(束缚挂着): 能攻击 / 放技能, 不能移动 / 跳跃 / 冲刺
func is_rooted() -> bool:
	var def := _control_def()
	return def != null and def.type == AilmentDef.Type.ROOT

## 现在是不是冻住了(冰冻): 动画停在这一帧、染冰蓝色
func is_frozen() -> bool:
	var def := _control_def()
	return def != null and def.type == AilmentDef.Type.FREEZE

## 现在是不是睡着了(睡眠, 任务 83): 动不了, 挨了一下就醒(见 wake_up)
func is_asleep() -> bool:
	var def := _control_def()
	return def != null and def.type == AilmentDef.Type.SLEEP

## 现在是不是石化了(石化, 任务 83): 动不了, 动画停在这一帧
func is_petrified() -> bool:
	var def := _control_def()
	return def != null and def.type == AilmentDef.Type.PETRIFY

## 现在是不是混乱着(混乱, 任务 83): 人物方向颠倒(见 Player._tick_behavior), 怪物站着不出招(见 _confused_still)
func is_confused() -> bool:
	var def := _control_def()
	return def != null and def.type == AilmentDef.Type.CONFUSE

## 挂着的这一种控制要不要把动画按住(冰冻 / 石化): 停在当前这一帧、染得重
func _held_still() -> bool:
	var def := _control_def()
	return def != null and def.holds_still()

## 身上是不是挂着某一种类型的异常(任务 83: 解冻按类型找冰冻、失明的遮罩按类型找失明)
func has_ailment_type(t: AilmentDef.Type) -> bool:
	for a in ailments.values():
		if (a["def"] as AilmentDef).type == t:
			return true
	return false

## 现在是不是失明了(任务 83): 画面上只剩身边一圈看得见(见 Blindfold)
func is_blind() -> bool:
	return has_ailment_type(AilmentDef.Type.BLIND)

## 睡醒(任务 83): 身上挂着睡眠就解掉, 返回解没解。挨了一下就调它——打中的(take_hit)和没打中的(结算里 Miss 的那一下, 见 BattleSpace._resolve)都醒;
## 持续伤害的一跳 / 陷阱不算攻击, 不调它
func wake_up() -> bool:
	if not is_asleep():
		return false
	ailments.erase(_control)
	_on_ailments_changed()
	return true

## 身上的破甲一共减掉百分之几的防御力(任务 83): 几种同时挂着的加起来, 最多 100
func defense_cut() -> float:
	var cut := 0.0
	for a in ailments.values():
		var def: AilmentDef = a["def"]
		if def.type == AilmentDef.Type.ARMOR_BREAK:
			cut += def.defense
	return minf(cut, 100.0)

## 自己现在的防御力(破甲按百分比减过, 任务 83; magic = false 是物理防御, true 是魔法防御)。打中的一下(damage_taken)、持续伤害的每一跳(apply_ailment)、
## 陷阱(Trap.damage_on)三处都走它: 防御是加减点数的(defense / magic_defense), 破甲是它上面的百分比
func guard_against(magic: bool) -> float:
	return float(magic_defense if magic else defense) * (1.0 - defense_cut() / 100.0)

## 对 kind 这一种异常是不是绝对免疫: 怪物看怪物表的 immune(Monster), 别的实体都不免疫
func is_immune_to(_kind: String) -> bool:
	return false

## 这一种异常现在上不上得了: 免疫着的(ailment_immunity > 0)哪种都上不了; 控制类(眩晕 / 冰冻 / 束缚)不上霸体的
## (和 DNF 一样, 霸体免疫控制类异常)和浮空 / 倒地的(它们已经动不了, 站起来才算"站着中招");
## 持续伤害不受后两条限制(DNF 里霸体的怪照样能中毒)
func can_take_ailment(def: AilmentDef) -> bool:
	if ailment_immunity > 0.0:
		return false
	if not def.controls():
		return true
	return not has_super_armor() and not is_airborne() and state != State.DOWN

## 掷一次发动几率(见 AilmentDB.chance), 掷过了才 apply_ailment。BattleSpace 结算"打中了一下"之后调它, 返回有没有上。
## 死了 / 起身无敌的、这一种现在上不了的(见 can_take_ailment)不掷; warded = 这一下被对得上的护盾挡着(BattleSpace 在打之前记下, 把护盾打碎的那一下也算)——
## 它带的控制类也不掷(物理护盾 = 霸体不上控制, 魔法护盾下魔法伤害的控制效果无效), 减速类的(霜冻那种减属性的)也一样(见 AilmentDef.warded_blocks)
func try_ailment(spec: Dictionary, source: Entity, warded := false, can_crit := false) -> bool:
	var def := AilmentDB.ailment(str(spec["kind"]))
	if def == null or is_dead() or is_invincible() or not can_take_ailment(def):
		return false
	if (warded and def.warded_blocks()) or (def.controls() and control_protected(source)):
		return false
	var level := AilmentDB.level_of(spec, source.combat_level())
	if not AilmentDB.roll(spec, level, ailment_resist, combat_level(), is_immune_to(def.id)):
		return false
	return apply_ailment(spec, source, can_crit)

## 给自己上 spec 这一种异常状态(不掷几率: BattleSpace 掷过了才调它, 直接调是必中的), source = 谁上的。返回上没上。
## 和 DNF 的灼烧 / 眩晕一样持续 spec.time 秒(控制类的按异常等级和自己等级的差放大 / 缩小, 见 AilmentDB.duration)。
## 一般的同一种不叠加: 再上一次剩下的时间取长的、这一种的数值换成这一次的; 不同种的各走各的钟。
## 叠层(任务 83, 写了 stack 的持续伤害): 每上一次多一层——每一层自己的钟、自己的一跳多少(第一跳从上上去起过一个节拍); 到了上限顶掉剩的时间最短的那一层, 0 = 不限。
## 控制类的同时只挂一种, 再上一种就换掉原来的; 上上去的这一下手里的攻击作废、当场定住(混乱不算, 它不打断动作; 受击硬直里的照旧走完它, 控制的钟已经在走了)。
## 持续伤害每一跳的伤害按 source 此刻的攻击力、自己此刻的防御(破甲减过)、异常抗性和伤害减免算好, 之后不变(source 变强 / 死了 / 自己换了装备都不回头改)。
## can_crit(任务 78, 判定段的 dot_crit): 这一种持续伤害会暴击——把 source 此刻的暴击率(物理 / 魔法按这种异常状态的 magic)和暴击伤害也记下来, 每一跳按它掷(见 _dot_tick);
## 不写 = 不暴击。再上一次换成这一次这一段写的。
## 和冰冻的联动(任务 83, 写了 thaw 的持续伤害): 见 _settle_thawed——落在冰冻中的目标身上 / 冰冻落在带着它的目标身上, 冰冻解除、它还没跳的伤害一次性结算, 两种同时消失
## 死了 / 无敌的(起身期间)不上, 控制类的还有 can_take_ailment 那几条
func apply_ailment(spec: Dictionary, source: Entity, can_crit := false) -> bool:
	var def := AilmentDB.ailment(str(spec["kind"]))
	if def == null or is_dead() or is_invincible() or not can_take_ailment(def):
		return false
	var level := AilmentDB.level_of(spec, source.combat_level())
	if def.controls() and control_protected(source):
		return false
	var time := AilmentDB.duration(spec, level, combat_level())
	# 和冰冻的联动(任务 83): 这一种(写了 thaw 的持续伤害)落在冰冻中的目标身上——这一次的和身上原有的一起结算, 冰冻解掉, 这一种不上
	if def.type == AilmentDef.Type.DOT and def.thaw >= 0.0 and has_ailment_type(AilmentDef.Type.FREEZE):
		_settle_thawed(def.id, _dot_layer(def, spec, source, time, can_crit), def.thaw)
		_drop_ailment_type(AilmentDef.Type.FREEZE)
		_on_ailments_changed()
		return true
	# 反过来: 冰冻落在带着写了 thaw 的持续伤害的目标身上——身上那几种先结算掉, 冰冻照常上
	if def.type == AilmentDef.Type.FREEZE:
		for kind in ailments.keys():
			var other: AilmentDef = ailments[kind]["def"]
			if other.thaw >= 0.0:
				_settle_thawed(str(kind), {}, other.thaw)
		if is_dead():
			return false   # 一次性结算的那一下把目标打死了: 冰冻不用上了
	if not ailments.has(def.id):
		ailments[def.id] = {"def": def, "layers": []}
	var layers: Array = ailments[def.id]["layers"]
	var layer: Dictionary
	if def.type == AilmentDef.Type.DOT:
		layer = _dot_layer(def, spec, source, time, can_crit)
	else:
		layer = {"left": time, "total": time, "source": source}
		if def.regen > 0.0:
			layer["heal"] = 0.0   # 睡眠回血(任务 83): 这一帧该回的先攒在小数里(见 _regen)
	# 星蚀与蚀血石的流血逐段独立结算。普通流血仍占首层，重上只刷新普通层。
	if layers.is_empty() or layer.has("wound"):
		layers.append(layer)
	elif layers[0].has("wound"):
		layers.push_front(layer)
	elif def.stacks():
		# 叠层: 层数不到上限就再加一层; 到了上限顶掉剩的时间最短的那一层
		if def.stack == 0 or layers.size() < def.stack:
			layers.append(layer)
		else:
			layers[_least_left(layers)] = layer
	else:
		# 只有一份的: 不叠加——剩下的时间取长的, 数值换成这一次的; 再上一次不重新等第一跳(原来的节拍照走)
		var old: Dictionary = layers[0]
		layer["left"] = maxf(time, float(old["left"]))
		layer["total"] = maxf(time, float(old["total"]))
		if old.has("tick"):
			layer["tick"] = old["tick"]
		layers[0] = layer
	if def.controls():
		for other_kind in ailments.keys():
			if other_kind != def.id and (ailments[other_kind]["def"] as AilmentDef).controls():
				ailments.erase(other_kind)
	if def.halts() and state == State.ATTACK:
		# 手里的攻击作废: cancel_attack 不换状态, 这里当场拨回站立(浮空的不上控制, 所以一定站着)。读条中招就是读条被打断(任务 70)
		_break_cast()
		cancel_attack()
		_enter_state(State.IDLE)
	_on_ailments_changed()
	return true

## 持续伤害的一层刚上上去的样子(见 apply_ailment): 每一跳掉多少按 source 此刻的攻击力、自己此刻的防御(物防和魔防的平均, 破甲减过)、异常抗性和伤害减免
## (任务 79)算好, 之后不变; 第一跳从上上去起过一个节拍。写了 dot_crit 的把 source 此刻的暴击率和暴击伤害也记下来(每一跳按它掷, 见 _dot_tick)。
## source 的攻击力里无视防御的那一部分(任务 84, 见 ignore_attack)在这一跳里也不乘防御的减伤(AilmentDB.tick_damage)
func _dot_layer(def: AilmentDef, spec: Dictionary, source: Entity, time: float, can_crit: bool) -> Dictionary:
	if def.id == "bleed" and spec.has("wound"):
		# 转化值已经过防御与减伤，挂上后不再次乘防御或掷暴击。迸血直接取未跳完的余额。
		return {"left":time, "total":time, "source":source, "tick":AilmentDB.interval(),
			"wound":spec.wound, "per_tick":ceili(float(spec.wound) / AilmentDB.tick_count(time))}
	var power := float(source.magic_power if def.magic else source.attack_power)
	var layer := {
		"left": time, "total": time, "source": source,
		"per_tick": reduce_damage(AilmentDB.tick_damage(float(spec.get("damage", 0.0)), power, (guard_against(false) + guard_against(true)) * 0.5, ailment_resist,
			float(source.ignore_magic if def.magic else source.ignore_attack))),
		"tick": AilmentDB.interval(),
	}
	if can_crit and PactAffixes.allows_crit(source):
		layer["crit"] = {"chance": source.magic_crit_rate if def.magic else source.crit_rate, "mult": source.crit_multiplier()}
	return layer

## 几层里剩的时间最短的是第几层(叠满了再上就顶掉它, 见 apply_ailment)
func _least_left(layers: Array) -> int:
	var best := 0
	for i in range(1, layers.size()):
		if float((layers[i] as Dictionary)["left"]) < float((layers[best] as Dictionary)["left"]):
			best = i
	return best

## 和冰冻的联动(任务 83): 把 kind 这一种(写了 thaw 的持续伤害)身上原有的各层 + 刚上的 fresh 这一层(没有就传空的)还没跳的伤害一次性结算掉——
## 每一层剩下的跳数 x 每跳, 加 thaw%(DNF 是 5%)。走持续伤害那条路(_take_ailment_damage: 不算打中、魔法护盾挡着的不掉血、打死了算上它的人的),
## 不掷暴击。结算完这一种从身上拿掉(调用的一方再解冰冻、重认控制)
func _settle_thawed(kind: String, fresh: Dictionary, thaw: float) -> void:
	if not ailments.has(kind) and fresh.is_empty():
		return
	var def: AilmentDef = ailments[kind]["def"] if ailments.has(kind) else AilmentDB.ailment(kind)
	var layers: Array = (ailments[kind]["layers"] as Array).duplicate() if ailments.has(kind) else []
	if not fresh.is_empty():
		layers.append(fresh)
	for a in layers:
		_take_ailment_damage(kind, def, a, roundi(float(ticks_left(a as Dictionary)) * float((a as Dictionary)["per_tick"]) * (1.0 + thaw / 100.0)))
		if is_dead():
			break   # 这一层就把目标打死了: die() 已经把身上的都清掉了
	ailments.erase(kind)

## 一层持续伤害还剩几跳没跳(解冻的一次性结算按它算): 距下一跳 tick 秒、还能持续 left 秒——从下一跳起每 interval 一跳
func ticks_left(a: Dictionary) -> int:
	return maxi(0, floori((float(a["left"]) - float(a["tick"])) / AilmentDB.interval() + 1.0 + AilmentDB.EPS))

## 仅取走本次命中记录的那一层。重击自带的击飞可能已经解除了冰冻。
func consume_layer(kind: String, layer: Dictionary) -> bool:
	if not ailments.has(kind):
		return false
	var layers: Array = ailments[kind].layers
	for i in layers.size():
		if is_same(layers[i],layer):
			layers.remove_at(i)
			if layers.is_empty():
				ailments.erase(kind)
			_on_ailments_changed()
			return true
	return false

## 迸血与普通跳伤共用归属和击杀。只结算未来的跳数，不回算已跳的部分。
func settle_bleed(layer: Dictionary, bonus: float) -> bool:
	var left := float(layer.get("wound",ticks_left(layer) * float(layer.per_tick)))
	var amount := roundi(left * (1.0 + bonus / 100.0))
	if amount <= 0 or not consume_layer("bleed",layer):
		return false
	_take_ailment_damage("bleed",AilmentDB.ailment("bleed"),layer,amount)
	return true

## 把身上某一种类型的异常全拿掉(解冻的时候拿掉冰冻; 调用的一方接着 _on_ailments_changed)
func _drop_ailment_type(t: AilmentDef.Type) -> void:
	for kind in ailments.keys():
		if (ailments[kind]["def"] as AilmentDef).type == t:
			ailments.erase(kind)

## 解掉身上的异常状态(消耗品的 cure, 见 Player.use_consumable): kind = "all" 是所有的, 不然只解这一种。
## 控制解了星星 / 染色 / 定住跟着变(_on_ailments_changed)。返回解掉几种
func cure_ailments(kind := "all") -> int:
	var gone := 0
	for k in ailments.keys():
		if kind == "all" or str(k) == kind:
			ailments.erase(k)
			gone += 1
	if gone > 0:
		_on_ailments_changed()
	return gone

## 免疫异常状态 seconds 秒(消耗品的 immunity): 再用一瓶取长的
func gain_ailment_immunity(seconds: float) -> void:
	ailment_immunity = maxf(ailment_immunity, seconds)
	ailment_immunity_total = ailment_immunity

## 异常状态的钟, 每帧往下走(顿帧里也走): 免疫到时间结束, 持续伤害到了节拍掉一跳(叠了几层的各跳各的, 任务 83), 到点的那一层去掉、
## 一种的层全没了这一种才没
func _tick_ailments(delta: float) -> void:
	if ailment_immunity > 0.0:
		ailment_immunity = maxf(ailment_immunity - delta, 0.0)
	if ailments.is_empty():
		return
	var expired := false
	for kind in ailments:
		var def: AilmentDef = ailments[kind]["def"]
		var layers: Array = ailments[kind]["layers"]
		for i in range(layers.size() - 1, -1, -1):
			var a: Dictionary = layers[i]
			a["left"] = float(a["left"]) - delta
			if a.has("tick"):
				a["tick"] = float(a["tick"]) - delta
				if float(a["tick"]) <= AilmentDB.EPS:
					a["tick"] = float(a["tick"]) + AilmentDB.interval()
					_dot_tick(str(kind), def, a)
					if is_dead():
						return   # 这一跳打死了自己: die() 已经把身上的都清掉了
			if a.has("heal"):
				_regen(a, def.regen * delta)
			if float(a["left"]) <= AilmentDB.EPS:
				layers.remove_at(i)
				expired = true
	if not expired:
		return
	for kind in ailments.keys():
		if (ailments[kind]["layers"] as Array).is_empty():
			ailments.erase(kind)
	_on_ailments_changed()

## 睡眠回血(任务 83, 种类表里的 regen): 这一帧该回多少(最大生命的百分之几 x 这一帧的秒数)先攒在小数里, 攒够 1 点加 1 点、不超过上限(满着的时候
## 攒出来的点数不要了); 死了的不回。只怪物回——DNF 写的是"睡眠时每秒回复怪物 1% HP"
func _regen(a: Dictionary, amount: float) -> void:
	if team != Team.MONSTER or is_dead() or hp >= max_hp:
		a["heal"] = 0.0
		return
	a["heal"] = float(a["heal"]) + float(max_hp) * amount / 100.0
	var whole := floorf(float(a["heal"]))
	if whole >= 1.0:
		hp = mini(hp + int(whole), max_hp)
		a["heal"] = float(a["heal"]) - whole

## 持续伤害的一跳: 掉 per_tick(上的时候算好的), 不掷命中、不顿帧、不击退, 不算"被打中"(发的是 BattleSpace.ailment_ticked, 不是 hit_taken)。
## 打死了就走 die(); 信号排在 die() 的后面发, 听的人看到的目标已经是死的(自己上的持续伤害把怪打死 = 一次 kill, 见 Player._on_ailment_ticked)
func _dot_tick(kind: String, def: AilmentDef, a: Dictionary) -> void:
	var damage := int(a["per_tick"])
	if a.has("wound"):
		# tick 已移到下一跳。余数平摊到剩余次数，最后一次结清，避免每跳取整损失。
		damage = roundi(float(a.wound) / (ticks_left(a) + 1))
		a.wound -= damage
	if damage <= 0:
		return
	# 会暴击的持续伤害(任务 78: 判定段写了 dot_crit, 上的时候记下了攻方的暴击率和暴击伤害, 见 apply_ailment): 每一跳掷一次, 暴击率里扣掉自己此刻的暴击抗性;
	# 暴击的一跳 = 每跳的伤害 x 记下的暴击伤害(至少 2)。没写开关的段没有这一块, 照旧每跳一样多、不暴击
	# 即使换上蚀血石或定心时已有能暴击的异常层，也不能在佩戴期间掷出暴击。
	if a.has("crit") and PactAffixes.allows_crit(a.source) and randf() * 100.0 < crit_roll_chance(float((a["crit"] as Dictionary)["chance"]), crit_resist):
		damage = maxi(2, roundi(float(damage) * float((a["crit"] as Dictionary)["mult"])))
	_take_ailment_damage(kind, def, a, damage)

## 持续伤害掉血(一跳 / 解冻的一次性结算共用): 掉 damage, 不算"被打中"(发的是 BattleSpace.ailment_ticked, 不是 hit_taken)。
## 魔法护盾: 魔法的持续伤害(ailments.json 里 magic 的那几种: 中毒 / 灼烧 / 感电)不掉血——这一次什么都不发生, 护盾没了接着跳。
## 打死了就走 die(); 信号排在 die() 的后面发, 听的人看到的目标已经是死的(自己上的持续伤害把怪打死 = 一次 kill, 见 Player._on_ailment_ticked)
func _take_ailment_damage(kind: String, def: AilmentDef, a: Dictionary, damage: int) -> void:
	if damage <= 0:
		return
	if def.magic and has_shield(CharacterDB.Shield.MAGIC):
		return
	# 上它的那个可能已经没了(烧着人物的怪死了、节点放掉了): 先看还在不在——被放掉的实例赋给有类型的变量会报错, 这一跳就哑了(任务 77 顺手修的)
	var source: Entity = a["source"] if is_instance_valid(a["source"]) else null
	var space := battle
	hp -= damage
	injured.emit()
	if hp <= 0:
		if is_rooted() and self is Monster and is_instance_valid(source) and source is Player:
			StarImpact.relay(source,self)
		die()
	if space != null:
		space.ailment_ticked.emit(self, kind, source if is_instance_valid(source) else null, damage)

## 被挑飞 / 击倒: 身上的控制解掉(倒地顶替了控制, 起来就自由了)。持续伤害留着
func _drop_control() -> void:
	var had := false
	for kind in ailments.keys():
		if (ailments[kind]["def"] as AilmentDef).controls():
			ailments.erase(kind)
			had = true
	if had:
		_on_ailments_changed()

## 身上的异常状态变了(上了 / 到点了 / 清掉了): 重新认挂在身上的那一种控制, 染色 / 星星 / zzz 跟着换;
## 化冻 / 石化结束了把按住的动画放开。持续伤害 / 控制不改属性; 带着属性的(霜冻那种, 任务 66; 石化 / 失明 / 诅咒, 任务 83)改——它们上了 / 没了要重新算能力
## (和减益变了同一处, 见 _on_debuffs_changed)
func _on_ailments_changed() -> void:
	# 停动画看的是 _control(它只在这个函数里重认, 函数开头还是上一回的那种); 带属性的异常身上没有这样记着的地方, 是上一回记在 _alters 里的
	var was_still := _held_still()
	var had_alter := _alters
	_control = ""
	for kind in ailments:
		if (ailments[kind]["def"] as AilmentDef).controls():
			_control = str(kind)
	_alters = _has_altering()
	_sync_ailment_look()
	if was_still and not _held_still() and hitstop <= 0.0:
		anim.resume()
	if had_alter != _alters:
		_on_debuffs_changed()

## 上一回认的时候身上有没有带着属性的异常状态(见 ailment_stats): 它上了 / 没了要重算能力, 见 _on_ailments_changed
var _alters := false

## 身上有没有挂着的时候改属性的异常状态(写了 stats 的: 霜冻 / 石化 / 失明 / 诅咒那种, 见 ailment_stats)
func _has_altering() -> bool:
	for a in ailments.values():
		if (a["def"] as AilmentDef).alters_stats():
			return true
	return false

## 身上的异常状态在画面上的样子(占位的, 以后换成真正的特效): 冰冻 / 石化染得重, 眩晕在头顶转星星, 睡眠头顶飘 zzz(任务 83), 束缚和别的染一层它的颜色。
## 身上有好几种时控制类的优先, 不然取最早上的那一种
func _sync_ailment_look() -> void:
	var def: AilmentDef = null
	if _control != "":
		def = AilmentDB.ailment(_control)
	elif not ailments.is_empty():
		def = ailments.values()[0]["def"]
	var color := Color.WHITE
	var mix := 0.0
	if def != null:
		color = def.color
		mix = 0.6 if def.holds_still() else (0.2 if def.type == AilmentDef.Type.STUN else 0.3)
	if _flash_mat != null:
		_flash_mat.set_shader_parameter("ailment_color", color)
		_flash_mat.set_shader_parameter("ailment_mix", mix)
	if def != null and def.type == AilmentDef.Type.STUN:
		if _stars == null:
			_stars = StunStars.new()
			add_child(_stars)
		_stars.visible = true
	elif _stars != null:
		_stars.visible = false
	if def != null and def.type == AilmentDef.Type.SLEEP:
		if _zzz == null:
			_zzz = SleepMarks.new()
			add_child(_zzz)
		_zzz.visible = true
	elif _zzz != null:
		_zzz.visible = false

## 身上的状态, 界面画状态图标 / 列表用: 异常状态在前、免疫和护盾接着、减益在后, 各按挂上去的先后。
## 每一项 {"name": 英文原名(翻译键), "color", "left": 还剩几秒, "total": 一共几秒, "control": 是不是控制类, "stack": 叠了几层(任务 83, 一般是 1;
## 叠了几层的时候 left / total 是剩得最久的那一层的)};
## 护盾再多 "layers": 还剩几层, "layers_total": 一共几层, 和这一层的上限——按盾值的 "amount": 还剩多少盾值, "amount_total": 每一层多少;
## 按次数的(任务 80) "hits": 这一层还挡几下, "hits_total": 每一层几下(图标按它填、角上写它, 多层的角上再写层数, 见 StatusIcons)。
## 一直有的护盾(怪物表里的)left / total 是负数
func statuses() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for kind in ailments:
		var entry: Dictionary = ailments[kind]
		var def: AilmentDef = entry["def"]
		var layers: Array = entry["layers"]
		var longest: Dictionary = layers[0]
		for a in layers:
			if float((a as Dictionary)["left"]) > float(longest["left"]):
				longest = a
		result.append({"name": def.display_name, "color": def.color, "left": float(longest["left"]), "total": float(longest["total"]), "control": def.controls(), "stack": layers.size()})
	if ailment_immunity > 0.0:
		result.append({"name": IMMUNITY_NAME, "color": IMMUNITY_COLOR, "left": ailment_immunity, "total": ailment_immunity_total, "control": false})
	for kind in shields:
		var s: Dictionary = shields[kind]
		var row := {"name": CharacterDB.SHIELD_NAMES[kind], "color": CharacterDB.SHIELD_COLORS[kind], "left": float(s["left"]), "total": float(s["total"]), "control": false,
			"layers": int(s.get("layers", 1)), "layers_total": int(s.get("layers_total", 1))}
		if s.has("hits"):
			row["hits"] = int(s["hits"])
			row["hits_total"] = int(s["hits_total"])
		else:
			row["amount"] = int(s["amount"])
			row["amount_total"] = int(s["amount_total"])
		result.append(row)
	for name in debuffs:
		var d: Dictionary = debuffs[name]
		result.append({"name": str(name), "color": AilmentDB.DEBUFF_COLOR, "left": float(d["left"]), "total": float(d["total"]), "control": false})
	return result


# ---------------------------------------------------------------- 命中 / 暴击
## 等级(等级压制用, 见 hit_chance): 人物 / 怪物各自有; 没有等级的实体按 1 级算
func combat_level() -> int:
	return 1

## 这一下打不打得中 target(命中率, %): 100 + 自己的命中率 - 目标的回避率 - 等级压制(见 _suppression_against), 夹在 0 ~ 100。
## 掷骰在 BattleSpace.roll_hit
func hit_chance(target: Entity) -> float:
	return clampf(100.0 + accuracy - target.evasion - _suppression_against(target), 0.0, 100.0)

## 等级压制: 打等级比自己高的目标要扣几点命中。基类不吃(怪打人物不压制, 和 DNF 一样: 躲开怪的攻击靠的是回避率); 人物的见 Player
func _suppression_against(_target: Entity) -> float:
	return 0.0

## 定心禁用直击和持续伤害暴击，普通与技能直击在目标减伤前取得稳定加成。
## hitbox 这一下的暴击率(%): 魔法伤害看魔法暴击率, 别的看物理暴击率。掷骰在 BattleSpace._resolve_hits
func crit_chance(hitbox: Hitbox) -> float:
	return magic_crit_rate if hitbox.def.magic else crit_rate

## 掷暴击用的暴击率(%): 攻方的暴击率(加上火的附加效果那几点之后)减去目标的暴击抗性, 夹在 0 以上(任务 78)。
## 打中一下的(BattleSpace._resolve)和会暴击的持续伤害的一跳(_dot_tick)都走它
static func crit_roll_chance(chance: float, resist: float) -> float:
	return maxf(0.0, chance - resist)

## 自己打出去的暴击伤害是普通伤害的百分之多少: 配置里的基数(CharacterDB.crit_damage, 150 = 1.5 倍)加上自己的暴击伤害加成(crit_dmg)。
## 物理 / 魔法的暴击都乘它, 乘在伤害的最后一步(打中别人时按这个放大, 见 damage_taken)
func crit_multiplier() -> float:
	return (CharacterDB.crit_damage() + crit_damage) / 100.0

# ---------------------------------------------------------------- 受击
## 受到的伤害是原来的几倍(任务 79): 1 - 伤害减免 / 100。减免是各处加起来的数(见 damage_reduction), 正的那一头最多减到 combat.damage_reduction.max
## (DNF 是 75: 再多也留着两成半), 负的(受到的伤害增加)不夹。static: 传进来一个减免就算, 人物 / 怪 / 陷阱 / 持续伤害都走它
static func taken_scale(reduction: float) -> float:
	return 1.0 - minf(reduction, CharacterDB.reduction_cap()) / 100.0

## damage 这一下按自己的伤害减免少掉百分之几(任务 79, 见 taken_scale): 四舍五入, 至少 1(免不了的伤害总是有一点)。
## 进来是 0 的出来还是 0(持续伤害"每秒算出来是 0 的不跳"那一条不动)。打中的一下在 damage_taken 里、陷阱在 Trap.damage_on 里、持续伤害在 apply_ailment 里乘
func reduce_damage(damage: int) -> int:
	if damage <= 0:
		return 0
	return maxi(1, roundi(float(damage) * taken_scale(damage_reduction)))

## 不同来源的同名减益不能代用。对应的护盾连破盾那一下也挡住，正常穿盾仍有效。
func _can_finish(hitbox: Hitbox, pierce: bool) -> bool:
	var effect := hitbox.def.finish
	if effect.is_empty() or shield_against(hitbox.def.magic, pierce) >= 0:
		return false
	var d: Dictionary = debuffs.get(effect.mark, {})
	return d.get("source") == hitbox.attacker and float(d.get("left", 0.0)) > 0.0

## hitbox 这一下实际打在自己身上的伤害, 一步一个数(每一步各自四舍五入): 先按攻击者的攻击力放大(Hitbox.damage; 魔法伤害按魔法攻击力),
## 再按自己的防御力减免(魔法伤害按魔法防御力)——攻方攻击力里无视防御的那一部分(任务 84, 见 Hitbox.ignore_damage)出自的那一段不乘防御的减伤,
## 两段加起来接着往下算(属强 / 背击 / 浮空 / 伤害减免 / 暴击都乘在整个数上);
## 带属性的攻击(和 DNF 的属强 / 属抗一样)再乘 (1 + (攻方属强 - 自己的属抗) / 220), 见 CharacterDB.element_scale
## (带几种属性的按差值最高的那一种算, 任务 82; 出招的人有属性攻击的也并上, 见 Hitbox.elements / best_element_on);
## 打中的是自己的背面 / 自己在空中的, 再各乘背击 / 浮空的加成(任务 78, 见 Hitbox.back_mult / aerial_mult);
## 再按自己的伤害减免乘 (1 - 减免 / 100)(任务 79, 见 reduce_damage);
## 是暴击(crit)的话最后乘攻击者的暴击伤害(见 crit_multiplier)——暴击的乘数是最后一个乘数, 之后不再乘任何东西(任务 55)。
## 这是不管护盾的伤害: 护盾的吸收不在这一步里算, 扣 HP 之前先从盾值里扣(见 _absorb; 盾吸收的是减免之后的数)
## 防御的减伤是递减的: 200 防御减一半, 再多也不会完全免疫(至少掉 1 点, 暴击至少 2 点); 伤害减免也一样(最多减到配置的上限, 不到 100%)
func damage_taken(hitbox: Hitbox, crit := false) -> int:
	var damage := _hit_damage(hitbox, _can_finish(hitbox, false), SurgeDodge.bonus(self,hitbox,false))
	return _critical_damage(hitbox,damage) if crit and PactAffixes.allows_crit(hitbox.attacker) else damage

func _critical_damage(hitbox: Hitbox, base: int) -> int:
	return maxi(2, roundi(float(base) * hitbox.attacker.crit_multiplier())) if base > 0 else 0

func _hit_damage(hitbox: Hitbox, finish: bool, slip := 0) -> int:
	var raw := hitbox.damage()
	if raw <= 0:
		return 0
	var guard := guard_against(hitbox.def.magic)   # 破甲按百分比减过(任务 83, 见 guard_against)
	# 无视防御的攻击(任务 84): 伤害里出自它的那一段(free)不乘防御的减伤, 其余的照旧减(那一段 > 0 的时候至少 1); free 是 0 就是原来的式子
	var free := hitbox.ignore_damage()
	var damage := (maxi(1, roundi(float(raw - free) * 200.0 / (200.0 + guard))) if raw > free else 0) + free
	# 属性强化 / 抗性(和 DNF 一样): 带属性的攻击乘 (1 + (攻方属强 - 自己的属抗) / 220); 无属性的不动。
	# 带几种属性的(技能自己的几种 / 并上了出招的人的属性攻击, 任务 82)按差值最高的那一种算(见 Hitbox.best_element_on)
	var e := hitbox.best_element_on(self)
	if e != AttackDef.Element.NONE:
		damage = maxi(1, roundi(float(damage) * CharacterDB.element_scale(hitbox.attacker.element_stat(e), element_stat(e, true))))
	# 背击 / 浮空的加成(任务 78): 成立的才乘(乘数是 1 的那一步不动伤害), 各自四舍五入、至少 1; 在属强的后面、暴击的前面
	damage = maxi(1, roundi(float(damage) * hitbox.back_mult(self)))
	damage = maxi(1, roundi(float(damage) * hitbox.aerial_mult(self)))
	# 先吃到减防，结算完再移除标记。额外倍率在减伤和暴击之前只乘一次。
	if finish and hitbox.def.finish.bonus > 0:
		damage = maxi(1, roundi(float(damage) * (1.0 + hitbox.def.finish.bonus / 100.0)))
	# 目标身上的破绽只加给下一次直接命中。与同一段的其他受击者分开。
	if hitbox.counters.has(self) and hitbox.counters[self].bonus > 0:
		damage = maxi(1,roundi(damage*(1.0+hitbox.counters[self].bonus/100.0)))
	damage = PactAffixes.direct(hitbox, damage)
	if slip > 0:
		damage = roundi(damage * (100 + slip) / 100.0)
	# 伤害减免(任务 79): 自己的减免乘上去, 在背击 / 浮空的后面、暴击的前面(减免 0 的时候乘数是 1, 数不变)
	return reduce_damage(damage)

## 被打中一下。返回实际掉了多少 HP(护盾吸收掉的不算, 全被吸收是 0)。crit = 这一下是暴击(掷过了才调到这里, 见 BattleSpace._resolve_hits); 伤害按暴击伤害放大,
## 其余的和普通的一下一样。命中率的掷骰不在这里: 直接调它是必中的
## 护盾(任务 54 / 80): 对得上的护盾先挡(见 _absorb; 按次数的整个挡下), 多出来的才掉血; 最后一层用完护盾当场碎。
## 护盾还在的那一下(包括把它打碎的那一下)整个都算护盾挡着的: 霸体的时候(见 has_super_armor)只掉血: 不顿帧、不击退、不击飞、不进受击状态, 手里的攻击照常;
## 魔法护盾在身上、这一下又是魔法伤害的也一样(魔法伤害的控制效果无效, 见 _unmoved_by)。闪的是黄色。
## 无敌的时候(起身期间)什么都不发生。
## 击倒(和 DNF 一样): 这一下让目标倒地 def.down_time() 秒——被挑飞的落地之后倒, 在地上的当场倒;
## 已经倒地的再挨一下不挑飞的, 照样掉血、在地上滑一段, 还躺着(见 _enter_down)。
## pierce = 这一下无视身上的魔法护盾(暗属性的附加效果掷中了, 见 BattleSpace._resolve): 伤害不扣盾值, 魔法护盾的"没有受击反应"也不算;
## 物理护盾(= 霸体)不归它管
func take_hit(attacker: Entity, hitbox: Hitbox, crit := false, pierce := false) -> int:
	if is_dead() or is_invincible():
		return 0
	wake_up()   # 睡着的挨了一下就醒(任务 83, 见 wake_up)
	var def := hitbox.def
	var finish := _can_finish(hitbox, pierce)
	# 同个判定可以击中多人。只在结算命中的路径消耗掠影，伤害预览、护盾和落空保留。
	var slip := SurgeDodge.bonus(self,hitbox,pierce)
	var damage := _hit_damage(hitbox, finish, slip)
	var stone := StarImpact.bloodstone(attacker)
	var wounded := false
	if crit and stone.is_empty() and PactAffixes.steady(attacker) == 0:
		var critical := _critical_damage(hitbox,damage)
		if attacker is Player and self is Monster:
			wounded = StarImpact.wound(attacker,self,def,damage,critical-damage,pierce)
		if not wounded:
			damage = critical
	# 受击反应在扣盾之前判: 护盾还在的那一下(包括把它打碎的那一下)没有受击反应
	var shielded := _unmoved_by(def, pierce) or (control_protected(attacker) and (def.down_time() > 0.0 or AilmentDB.controls(def.ailment.get("kind", ""))))
	# 仅当前招式的霸体可被精准重击打断，不改变怪物配置或别的受击者。
	if hitbox.counters.has(self) and hitbox.counters[self].key == "Armor interrupt":
		shielded = false
	# 正面格挡先减伤再扣护盾，保留元素效果和异常，阻止挑飞与硬直。
	if self is Player and (self as Player).reversal.blocks(self, hitbox):
		damage = (self as Player).reversal.mitigated(damage)
		shielded = true
	var lost := _absorb(def.magic, damage, pierce)
	hp -= lost
	if lost > 0:
		if slip > 0:
			(hitbox.attacker as Player).surge_dodge.clear()
			(hitbox.attacker as Player).note_surge("surge_dodge",def.skill)
		injured.emit()
		# 破盾当次即使有溢出伤害也不叠层。成功穿透魔盾则按未受阻的直击计算。
		if not stone.is_empty() and hp > 0 and lost == damage and attacker is Player and self is Monster:
			wounded = StarImpact.gore(attacker,self,def,lost,stone)
		if wounded and battle != null:
			battle.ailment_applied.emit(self,"bleed",attacker)
		if hp <= 0 and is_rooted() and self is Monster and attacker is Player:
			StarImpact.relay(attacker,self)
	if finish and lost > 0:
		debuffs.erase(def.finish.mark)
		_on_debuffs_changed()
		var result := def.finish
		if result.gain > 0 and attacker is Player:
			# 接近上限时只展示实际回复量，不回写飞行物或技能模板。
			var player := attacker as Player
			var before := player.special
			if not player.is_dead():
				player.gain_special(result.gain)
			result = result.duplicate()
			result.gain = roundi(player.special - before)
		hitbox.finishes[self] = result
	if shielded:
		_flash_hit(ARMOR_COLOR)
		hit_taken.emit(self, attacker, hitbox)
		if hp <= 0:
			die()
		return lost
	var dir := signf(global_position.x - attacker.global_position.x)
	if dir == 0.0:
		dir = attacker.facing
	# 内勾走与推开相同的地形、霸体、硬直规则。已贴身时不拉到身后。
	if def.hook:
		var gap := maxf(0.0, absf(global_position.x - attacker.global_position.x) - circle_radius())
		dir *= -minf(1.0, sqrt(2.0 * KNOCKBACK_DECAY * gap) / maxf(def.knockback, 1.0))
	# 装备的自动挑飞不打碎由自己保留的冰冻。只对这一名冻住的怪省去位移，
	# 不改共享的判定段，旁边未冻的目标仍会被挑飞。主动重击照常结算。
	if def.branch and is_frozen() and attacker is Player and attacker.arts.ailments.holds_ice(attacker,self):
		apply_hitstop(def.hitstop)
		_flash_hit(Color.WHITE, def.impact.get("flash",1.0))
	elif self is Monster and team == Team.MONSTER and attacker.team == Team.PLAYER \
			and (self as Monster).rank != Monster.Rank.BOSS and lost > 0 and hp > 0 and not ImpactDB.config().is_empty():
		var motion := (self as Monster).motion
		if motion.guarded:
			_flash_hit(Color.WHITE)
		else:
			motion.cause = hitbox.action
			motion.strike(self, def, dir, ImpactDB.config())
	else:
		apply_hitstop(def.hitstop)
		_being_struck(def, dir)
	hit_taken.emit(self, attacker, hitbox)
	if hp <= 0:
		die()
	return lost

## 这一下会不会不给自己受击反应(只掉血): 霸体的不会(见 has_super_armor); 魔法护盾在身上时魔法的那一下也不会——
## 魔法伤害的控制效果无效(顿帧 / 硬直 / 击退 / 击飞 / 倒地都没有), 物理的那一下照常。take_hit 在扣盾之前调它: 把护盾打碎的那一下也没有受击反应。
## pierce = 无视魔法护盾的那一下(见 take_hit)
func _unmoved_by(def: AttackDef, pierce := false) -> bool:
	return has_super_armor() or (def.magic and not pierce and has_shield(CharacterDB.Shield.MAGIC))

## 现在身上挂没挂着 kind 这一种异常状态(任务 66: 打灼烧中的目标加暴击率, 见 BattleSpace._resolve)
func has_ailment(kind: String) -> bool:
	return ailments.has(kind)

## 身上带着属性的异常状态(霜冻 / 石化 / 失明 / 诅咒那种, 写了 stats 的, 见 AilmentDef.stats)给的属性减成合计: 键 -> 数值(和减益 / 增益是同一套键,
## 见 ItemDB.STAT_INFO)。别的类型(持续伤害 / 控制 / 破甲)不改属性, 不在里面; 叠了几层的也只算一份(属性是这一种的, 不是每一层的)
func ailment_stats() -> Dictionary:
	var totals := {}
	for a in ailments.values():
		for key in (a["def"] as AilmentDef).stats:
			totals[key] = float(totals.get(key, 0.0)) + float((a["def"] as AilmentDef).stats[key])
	return totals

## 被往 to 的方向吸过去(持续区域的 pull, 任务 66: 空间裂缝): 活着、不霸体、不在空中的才挪。
## 走的是击退那条路(knockback 的速度, 自己衰减、卡地形, 见 _move), 不进受击状态、不打断手里的动作。返回挪没挪
func drag(to: Vector2, speed: float) -> bool:
	if is_dead() or is_airborne() or has_super_armor():
		return false
	var away := to - global_position
	if away.length() < 1.0:
		return false
	if self is Monster:
		(self as Monster).motion.pushing = false
	knockback = away.normalized() * speed
	return true

## 被陷阱伤了一下(见 Trap): 不掷命中、不暴击, 伤害按陷阱的算(Trap.damage_on: 按物理防御减免); 死了 / 起身无敌的不算。
## 陷阱伤的是物理伤害: 物理护盾先挡它(见 _absorb: 按盾值的扣盾值, 按次数的耗一次), 魔法护盾不管它。击飞 / 倒地 / 硬直同挨了一下(用陷阱自己的那份动作数据),
## 霸体的只掉血(带物理护盾的也算霸体, 见 has_super_armor)。
## 不算"打中": 不发 hit_taken(特殊能力条的 hurt 不涨), 发信号的是 Trap 那边(BattleSpace.trap_hit)。返回掉了多少 HP(0 = 没伤到, 全被护盾吸收的也是 0)
func take_trap_hit(trap: Trap) -> int:
	if is_dead() or is_invincible():
		return 0
	var damage := trap.damage_on(self)
	if damage <= 0:
		return 0
	var shielded := has_super_armor()
	var lost := _absorb(false, damage)
	hp -= lost
	if lost > 0:
		injured.emit()
	if shielded:
		_flash_hit(ARMOR_COLOR)
	elif trap.def.environment != "" and (trap.def.pulse > 0.0 or (self is Monster and (self as Monster).rank != Monster.Rank.NORMAL)):
		# 连续灼伤和中毒不让人反复硬直，也不断招。爆炸只把普通怪/人物炸飞。
		_flash_hit(Color.WHITE, 0.45)
	else:
		if self is Monster:
			(self as Monster).motion.pushing = false
		_being_struck(trap.def.hit, 0.0)   # 陷阱的那一下不击退(dir 用不上)
	if hp <= 0:
		die()
	return lost

## 回 amount 点 HP, 不超过上限。死了的不回。返回实际回了多少(满血的是 0)。怪物的增益段用(任务 73, 见 Monster._support);
## 人物吃药 / 增益技能回血在 Player 那边(顺带记飘字用的数)
func restore_hp(amount: int) -> int:
	if is_dead() or amount <= 0:
		return 0
	var restored := mini(amount, max_hp - hp)
	hp += restored
	return restored

## 挨了一下的反应(take_hit / take_trap_hit 共用): 击退、击飞、倒地、硬直、进受击状态; 霸体的不进这里(只掉血)。
## dir = 被推开的方向(1 右 / -1 左, 0 = 不推); def = 这一下的动作数据。发 hit_taken / 判死由调用的一方做
func _being_struck(def: AttackDef, dir: float) -> void:
	knockback = Vector2(dir * def.knockback, 0.0)
	if state == State.DOWN and def.launch <= 0.0:
		# 倒地的目标挨了一下不挑飞的(和 DNF 一样, 倒地了照样能打): 倒计时照走, 不因为挨打重新计;
		# 只有这一下自己击倒(down)、躺的时间比剩下的还长时才续到它的时间
		hurt_timer = maxf(hurt_timer, def.down)
		_flash_hit(Color.WHITE, def.impact.get("flash", 1.0))
		return
	if def.launch > 0.0:
		# 击飞: 空中再被击飞会重新弹起(浮空连)
		_slam_pending = not def.impact.is_empty()
		vz = def.launch
		height = maxf(height, 0.01)
		_drop_control()   # 被挑飞: 身上的控制解了
	var down := def.down_time()
	if down > 0.0:
		# 半空中又挨了一下不击倒的: 之前那一下把它挑飞时记下的倒地时间还在
		_pending_down = maxf(_pending_down if is_airborne() else 0.0, down)
	if state == State.ATTACK:
		_break_cast()   # 读条中挨的: 读条被打断(任务 70)
		cancel_attack()
	hurt_timer = def.stun
	_enter_state(State.HURT)
	if _pending_down > 0.0 and not is_airborne():
		_enter_down(false)   # 在地上挨的击倒: 当场倒下
	_flash_hit(Color.WHITE, def.impact.get("flash", 1.0))

## 倒地(见 take_hit)。landed = true 是被挑飞之后落地的: 身体已经摔下来过了, 直接从躺着的那一帧开始; 不然播倒下的动作。
## 倒了控制就解了(倒地顶替了控制), 持续伤害留着
## 倒地期间包围盒从地面起、高度不低于倒下之前的(见 _update_bounds): 身高 + 画面悬空的高度(一张图的 fly 悬着的那些, 任务 76——
## 它们的画面掉到地上去了, 受击框从地面盖到悬空时的上沿, 站着够得着的躺着照样够得着)
func _enter_down(landed: bool) -> void:
	var slam := landed and _slam_pending
	_drop_control()   # 倒地顶替了控制
	hurt_timer = _pending_down
	_pending_down = 0.0
	_slam_pending = false
	_down_height = bounds.size.y + anim.hover_height()
	_enter_state(State.DOWN)
	if landed:
		anim.set_progress(1.0)   # 直接躺在地上(动作的末尾)
		if slam and is_instance_valid(battle):
			battle.slam_landed.emit(self)

## 起身: 播起身的动作, 这期间无敌(见 is_invincible); 播完回站立
func _enter_get_up() -> void:
	_blink_time = 0.0
	_enter_state(State.GET_UP)
	hurt_timer = anim.length(GET_UP_ANIM)   # 一个动作按原速播完要多久(秒); 画面里没有它时是 0

## 挨了一下: 闪成 color(平时白, 霸体黄), 之后慢慢退掉(见 _process)
func _flash_hit(color: Color, strength := 1.0) -> void:
	_flash = strength
	_flash_mat.set_shader_parameter("flash", strength)
	_flash_mat.set_shader_parameter("flash_color", color)

## 死亡: 进入 DEAD 状态并发 died(怪物的掉落在 Monster.die 里掷)。已经死了就什么都不做, died 只发一次
func die() -> void:
	if state == State.DEAD:
		return
	cancel_attack()
	velocity = Vector2.ZERO
	knockback = Vector2.ZERO
	_pending_down = 0.0
	_slam_pending = false
	debuffs.clear()   # 死了身上的减益就不要了
	ailments.clear()   # 异常状态也一样: 控制、染色、星星一并没了
	ailment_immunity = 0.0   # 免疫也一样
	_on_ailments_changed()
	_enter_state(State.DEAD)
	died.emit(self)
	if auto_free_on_death:
		var tw := create_tween()
		tw.tween_interval(0.8)
		tw.tween_property(visual, "modulate:a", 0.0, 0.5)
		tw.tween_callback(queue_free)

## 玩家重生
func reset(pos: Vector2) -> void:
	_control_grace = 0.0
	global_position = pos
	hp = max_hp
	height = 0.0
	vz = 0.0
	velocity = Vector2.ZERO
	knockback = Vector2.ZERO
	hitstop = 0.0
	hurt_timer = 0.0
	_pending_down = 0.0
	_slam_pending = false
	_down_height = 0.0
	_blink_time = 0.0
	_flash = 0.0
	_flash_mat.set_shader_parameter("flash", 0.0)
	_flash_mat.set_shader_parameter("flash_color", Color.WHITE)
	_flash_mat.set_shader_parameter("alpha", 1.0)
	_apply_look()
	cancel_attack()
	debuffs.clear()   # 重生: 和增益一样清掉(能力怎么跟着回去见各家的 reset)
	ailments.clear()   # 异常状态也一样: 控制、染色、星星一并没了
	ailment_immunity = 0.0   # 免疫也一样
	_on_ailments_changed()
	anim.resume()
	_enter_state(State.IDLE)
	_sync_visual()
	_update_bounds()

## 把画面放大 visual_scale 倍、染成 tint(死亡淡出改的是透明度, 重生时连它一起恢复)
func _apply_look() -> void:
	visual.scale = Vector2(visual_scale, visual_scale)
	visual.modulate = tint

# ---------------------------------------------------------------- 画面: 精灵图 / Spine
## 这个人物 / 怪物的 Spine 骨架(配置里的 spine, Art.parse_body 整理过的); {} = 不用骨架。
## 人物按职业(JobDB.body)、怪物按怪物表(MonsterDef.spine), 各自说
func _spine_spec() -> Dictionary:
	return {}

## 这个人物 / 怪物当画面的那一张图(配置里的 picture, PictureAnim.parse 整理过的); {} = 不用。
## 怪物按怪物表(MonsterDef.picture); 人物没有(职业的画面是精灵图 / 骨架)
func _picture_spec() -> Dictionary:
	return {}

## 进场景树的时候搭画面(规矩见 EntityAnim 的文件头): 场景里没带 Visual / 精灵图 / 包围盒 / 影子的自己建
## (写了 Spine / picture 的怪物不用做场景, 见 MonsterDB.spawn); 精灵图那一层是 SpriteAnim, 配置里有 Spine 的换成 SpineAnim、
## 有 picture 的换成 PictureAnim(换不成退回精灵图)
func _make_anim() -> void:
	visual = get_node_or_null("Visual") as Node2D
	if visual == null:
		visual = Node2D.new()
		visual.name = "Visual"
		add_child(visual)
	if not has_node("Shadow"):
		var shadow := Node2D.new()
		shadow.name = "Shadow"
		shadow.set_script(SHADOW_SCRIPT)
		add_child(shadow)
		move_child(shadow, 0)   # 画在画面的前面(影子在地上)
	var sprite := visual.get_node_or_null("Anim") as AnimatedSprite2D
	if sprite == null:
		sprite = AnimatedSprite2D.new()
		sprite.name = "Anim"
		visual.add_child(sprite)
	_sprite_anim = SpriteAnim.new(sprite)
	_sprite_bounds = visual.get_node_or_null("Bounds") as BoundsProvider
	if _sprite_bounds == null:
		_sprite_bounds = BoundsProvider.new()
		_sprite_bounds.name = "Bounds"
		visual.add_child(_sprite_bounds)
	anim = _sprite_anim
	bounds_provider = _sprite_bounds
	if not set_spine(_spine_spec()) and not set_picture(_picture_spec()):
		sprite.visible = true
	_sprite_anim.set_flash_material(_flash_mat)   # 精灵图那一层自己带着(生下来就是 Spine 的以后退回精灵图, 闪白 / 染色照旧); Spine 那一幅是 set_spine 里给的

## 换成这份 Spine 骨架(Art.parse_body 整理过的; 空 = 换回精灵图): 人物转职 / 读档换了职业的时候调(Monster 在进场景树时按怪物表定, 见 _make_anim)。
## 和现在用的是同一份就什么都不动; 建不出节点(没装运行库)退回精灵图、记一条警告。返回现在是不是 Spine
func set_spine(spec: Dictionary) -> bool:
	if _spine != null and _spine.spec == spec:
		return true   # 同一份配置(动作的对法 / 循环 / 放大 / 受击框都一样): 什么都不动
	if _spine == null and spec.is_empty():
		return false  # 本来就是精灵图
	if _spine != null:
		_spine.dispose()
		_spine = null
	if _picture != null and not spec.is_empty():
		_picture.dispose()   # 换成骨架: 那一张图让位
		_picture = null
	anim = _sprite_anim
	bounds_provider = _sprite_bounds
	_sprite_anim.sprite.visible = true
	if not spec.is_empty():
		var made := SpineAnim.create(visual, spec)
		if made == null:
			push_warning("%s: Spine 的骨架 '%s' 建不出来(没装运行库? python3 tools/install_spine.py), 退回占位精灵图" % [name, str(spec.get("path", ""))])
		else:
			_spine = made
			anim = made
			bounds_provider = made.bounds
			_sprite_anim.sprite.visible = false
			made.event.connect(_on_anim_event)
			made.set_flash_material(_flash_mat)
			made.set_debug_bones(battle != null and battle.debug_draw)   # 调试绘制(F1)开着的时候新来的也画骨架
	# 画面换了: 现在的状态从头播(上一幅画面播到哪儿不带过去)
	anim.speed_scale = attack_def.speed if state == State.ATTACK and attack_def != null else 1.0
	_play_state()
	anim.set_facing(facing)
	return _spine != null

## 换成这一张图当画面(picture, PictureAnim.parse 整理过的; 空 = 换回精灵图): Monster 在进场景树时按怪物表定(见 _make_anim)。
## 和现在用的是同一张就什么都不动; 图读不出来退回精灵图、记一条警告; 现在是 Spine 的不换(骨架优先)。
## 返回现在是不是一张图的画面
func set_picture(p_spec: Dictionary) -> bool:
	if _picture != null and _picture.spec == p_spec:
		return true   # 同一张图: 什么都不动
	if _picture == null and p_spec.is_empty():
		return false  # 本来就不是
	if _spine != null:
		return false
	if _picture != null:
		_picture.dispose()
		_picture = null
	anim = _sprite_anim
	bounds_provider = _sprite_bounds
	_sprite_anim.sprite.visible = true
	if not p_spec.is_empty():
		var made := PictureAnim.create(visual, p_spec)
		if made == null:
			push_warning("%s: 画面 '%s' 这张图建不出来, 退回占位精灵图" % [name, str(p_spec.get("path", ""))])
		else:
			_picture = made
			made.owner_entity = self
			anim = made
			bounds_provider = made.bounds
			_sprite_anim.sprite.visible = false
			made.set_flash_material(_flash_mat)
	# 画面换了: 现在的状态从头播
	anim.speed_scale = attack_def.speed if state == State.ATTACK and attack_def != null else 1.0
	_play_state()
	anim.set_facing(facing)
	return _picture != null

func _on_anim_event(name: String) -> void:
	anim_event.emit(self, name)

## 调试绘制(F1)开着的时候 Spine 的实体画出骨架(运行库的 set_debug_bones, 见 SpineAnim.set_debug_bones)
func set_debug_bones(on: bool) -> void:
	if _spine != null:
		_spine.set_debug_bones(on)

# ---------------------------------------------------------------- 移动: 只有地形卡位
## 分轴移动, 被地形挡住时贴到障碍边缘(斜着撞上去会沿着边缘滑动)。
## 只阻止"新产生"的重叠: 如果一开始就站在障碍里(出生点 / 被击退进来), 允许移动出去。
func _move(delta: float) -> void:
	var walk := battle.floor_velocity(self, delta) if battle != null else velocity
	var impact_x := knockback.x
	var step := (walk + knockback) * delta
	knockback = knockback.move_toward(Vector2.ZERO, KNOCKBACK_DECAY * delta)
	if arena == null:
		return
	var start := global_position
	var pos := start
	# 用同精度的标量比较，写入 Vector2 后的微小舍入不是触墙。
	var desired_x := start.x + step.x
	var limit_x := _clamp_x(desired_x, start.y)
	pos.x = limit_x
	var wall := false
	var pushed := self is Monster and (self as Monster).motion.pushing and step.x * impact_x > 0
	if pushed and (desired_x - limit_x) * impact_x > 0:
		wall = not arena.door_passes(DungeonLayout.Dir.RIGHT if impact_x > 0 else DungeonLayout.Dir.LEFT, start.y, 0.0)
	if step.x != 0.0 and _blocked(pos) and not _blocked(start):
		# 木桶和可破坏墙沿用原来的撞碎结算，不在碎片上再反弹一次。
		if pushed:
			wall = not battle.first_obstacle(footprint_at(pos)) is Breakable
		pos.x = _contact_x(start, pos.x, impact_x)
	pos.y = _clamp_y(pos.x, start.y + step.y)
	if step.y != 0.0 and _blocked(pos) and not _blocked(Vector2(pos.x, start.y)):
		pos.y = _contact_y(Vector2(pos.x, start.y), pos.y)
	global_position = pos
	if pushed:
		(self as Monster).motion.travel(self, start, impact_x, wall)

## 脚底占地区域(世界坐标)
func footprint_at(pos: Vector2) -> Rect2:
	return Rect2(pos - footprint * 0.5, footprint)

func _blocked(at: Vector2) -> bool:
	return battle != null and battle.first_obstacle(footprint_at(at)) != null

## 沿 x 轴移动被挡住时, 贴到障碍的左 / 右边缘
func _contact_x(from: Vector2, to_x: float, impact_x: float) -> float:
	var obstacle := battle.first_obstacle(footprint_at(Vector2(to_x, from.y)))
	if obstacle == null:
		return to_x
	var r := obstacle.footprint()
	var x := r.position.x - footprint.x * 0.5 - CONTACT_GAP if to_x > from.x else r.end.x + footprint.x * 0.5 + CONTACT_GAP
	if obstacle is Breakable and battle.crash_into(self, obstacle, impact_x * (to_x - from.x) > 0.0):
		knockback.x = 0.0
	if _blocked(Vector2(x, from.y)):
		x = from.x
	return x

## 沿纵深移动被挡住时, 贴到障碍的后 / 前边缘
func _contact_y(from: Vector2, to_y: float) -> float:
	var obstacle := battle.first_obstacle(footprint_at(Vector2(from.x, to_y)))
	if obstacle == null:
		return to_y
	var r := obstacle.footprint()
	var y := r.position.y - footprint.y * 0.5 - CONTACT_GAP if to_y > from.y else r.end.y + footprint.y * 0.5 + CONTACT_GAP
	if _blocked(Vector2(from.x, y)):
		y = from.y
	return y

## 连通的墙是平的。门开着时按固定脚点贴边，不再让角色先进入狭窄的门槽。
## 封门、实墙和怪物仍按身体包围盒挡住。
func _clamp_x(x: float, _y: float) -> float:
	var r := arena.ground_rect()
	var left := Arena.SIDE_INSET if can_use_doors and arena.door_open(DungeonLayout.Dir.LEFT) else _bbox_left_gap()
	var right := Arena.SIDE_INSET if can_use_doors and arena.door_open(DungeonLayout.Dir.RIGHT) else _bbox_right_gap()
	return clampf(x, r.position.x + left, r.end.x - right)

# ---------------------------------------------------------------- 受击圆 / 身体的高度(任务 64)
## 受击圆的半径(像素): 圆心 = 脚底。自己写了(怪物表的 hurt_radius / 职业表的 hurt_radius, 没写才是人物表的 combat.area.hurt_radius)用它;
## 没写的是占地宽度的一半——站在哪儿, 哪儿就是它的身子(怪物表的占地 footprint, 大个子的圆跟着大)
func circle_radius() -> float:
	return hurt_radius if hurt_radius > 0.0 else footprint.x * 0.5

## 身体的高度范围(相对自己的脚底, 向上为正): [下沿, 上沿], 按包围盒算。判定的高度范围(Hitbox.height_band)和它重合才打得着——
## 跳起来整段往上挪(Visual 抬高、包围盒跟着), 低处的攻击就打空; 倒地的不会比倒下之前矮(见 _update_bounds)
func body_band() -> Vector2:
	return Vector2(global_position.y - bounds.end.y, global_position.y - bounds.position.y)

## 无论横向是否正对门口，都可沿着边线自由滑动。
func _clamp_y(_x: float, y: float) -> float:
	var r := arena.ground_rect()
	return clampf(y, r.position.y, r.end.y - 0.01)

# ---------------------------------------------------------------- 包围盒 / 显示同步
func _update_bounds() -> void:
	if bounds_provider != null:
		bounds = bounds_provider.get_world_rect()
		# 出招中(见 _freeze_body): 包围盒是出招那一刻冻住的身体, 跟着脚底走、人转身就镜像。攻击动作里挥出去的武器不算身体:
		# 受击框、头顶的血条、贴墙能站多近都不因为出招变
		if _body_frozen:
			var offset := _body.position if facing > 0 else Vector2(-_body.end.x, _body.position.y)
			bounds = Rect2(global_position + offset, _body.size)
		# 倒地: 躺着的身体又矮又宽。包围盒从地面起、高度不比倒下之前矮(宽度还是按躺着的身体): 站着能打到的, 躺着也打得到。
		# 悬空的怪(一张图的 fly, 任务 76)倒下之后掉到了地上, 它的那一块从地面一直盖到悬空时的上沿(_down_height 里带着悬空的高度):
		# 悬着的时候够得着它的照旧够得着, 只扫脚边的矮招现在也够得着了。起身是无敌的, 不用管
		if state == State.DOWN and _down_height > 0.0:
			bounds = bounds.merge(Rect2(bounds.position.x, global_position.y - _down_height, bounds.size.x, _down_height))
	_bounds_feet = global_position

## 进攻击状态的时候把身体冻住: 记下这一刻的包围盒相对脚底的形状, 整招里包围盒都是它(见 _update_bounds)。
## 存成朝右的样子, 用的时候按朝向镜像。接在上一段后面的(连击接下一段 / 强制取消, 见 chain_attack)身上冻着的还是上一段的, 沿用:
## 那一刻画面已经是攻击动作了, 量的不是身体
func _freeze_body() -> void:
	if _body_frozen:
		return
	var local := Rect2(bounds.position - _bounds_feet, bounds.size)
	_body = local if facing > 0 else Rect2(-local.end.x, local.position.y, local.size.x, local.size.y)
	_body_frozen = true

## 包围盒左边缘到脚底的水平距离(身体向前伸出去的部分算在 facing 那一侧)
func _bbox_left_gap() -> float:
	return _bounds_feet.x - bounds.position.x

func _bbox_right_gap() -> float:
	return bounds.end.x - _bounds_feet.x

func _sync_visual() -> void:
	visual.position = Vector2(0.0, -height)
	_align_still()
	anim.set_facing(facing)
	if state == State.JUMP:
		var want := &"jump" if vz > 0.0 else &"fall"
		if anim.animation != want:
			anim.play(want)
