class_name Player
extends Entity
## 首领房一键拾取与脚边逐件拾取共用入包和记账。装备变招与已充能的魔法石技能共用原招的安全取消点。
## 玩家: 键盘输入驱动。身上的装备、物品栏、快捷栏、技能、等级和经验都归它管(ItemUI / SkillUI / CharacterUI 是界面)。
##
## 训练场比较用 resource_paid 逐笔记录主动扣款，不把回复、受击或自然衰减混进费用。
## 星盘特殊星改变结算。血契只替换改型技能的 MP，露华承接直接治疗的溢出，随行只调整配置内持续区域。
## 沉锋和舍命只增强手动施放的攻击技能，舍命在扣款前与血契一起检查生命。
## 装备技能加级在起手时计入判定和施放事件，MP 与职业资源仍按技能书的学习等级扣除。
## 能力 = 按等级的基础值 + 装备 / 被动技能 / 增益的加成, 再按四维换算(见 _refresh_stats)。
## 攻速 / 施放速度(和 DNF 一样): 普攻和大部分技能的动作跟攻速, 写了 "speed": "cast" 的技能跟施放速度——动作的时间轴按它压缩、动画跟着快;
## 移动速度(和 DNF 一样) = 人物表的基础值(character.json 的 move_speed, 场景里不写) x (1 + 装备 / 被动 / 增益 / 减益的 move_speed %) x 渴战 / 虚弱的倍率(见 _refresh_stats)
## 暴击率(物理 / 魔法分开)、暴击伤害、命中率、回避率也是装备 / 被动 / 增益给的(规则在 Entity, 人物打等级比自己高的怪会被等级压制)。
## 物品栏 / 技能书任何改动、升级都会刷新一遍; 消耗品用 use_consumable(); 技能用 try_cast(技能栏的第几格);
## 经验用 gain_exp()(怪物死的时候调), 攒够了自动升级。
## 职业(和 DNF 一样, JobDB): 创建角色时选一个基础职业, 交了转职 / 觉醒任务才进到下一档(advance_to; 入口是任务的奖励, 见 QuestLog);
## 每一档有自己的属性成长(按等级算)和特殊能力条, 技能表里的技能可以写属于哪一档(职业链上有它才看得到、学得了, 见 SkillBook)
## 特殊能力条(和 DNF 的职业专属能量一样是一槽资源): 有没有、怎么涨怎么衰减在职业表 classes.json 每一档的 special(JobDB.special);
## 打中 / 打死 / 被打中 / 放技能 / 随时间涨(见 _tick_special / _on_hit_landed), 要消耗它的技能放的时候花(见 _cast_skill)。
## 特殊能力条还能按档位改伤害、涨满了过热(职业表那一块的 bands / overheat, 蒸汽师的温度): 条填了几成落在哪一档, 打出去的伤害就是那一档的百分之几——
## 按打中那一刻的温度算(见 damage_scale / Hitbox.damage); 涨满了就过热一段时间: 只可用紧急泄压、普通攻击强化、温度停在满的, 过完回到配置的位置
## (见 _check_overheat / _tick_special)。泄压攻击消耗全部温度，不回施放资源，不按命中瞬间的冷热档改伤害。
## 战意(女战士的特殊能力条)涨满了之后是两段: 渴战 -> 虚弱(职业表那一块的 bloodthirst)。条涨满了当场进渴战: 伤害 / 攻速 / 移速按配置放大、打中一下吸血,
## 技能照常放得出来; 时间走完战意归 0、进虚弱(伤害和速度按配置缩小), 再走完回正常(见 _check_bloodthirst / _tick_special)。
## 地面重击按住蓄力，松开出手。挑空和跳跃重击不参与。破韧后可提前输入一次地面重击追斩。
## 战意技的末击按起手阶段结算一次，必须命中时还在同一阶段。渴战时预留的时间只抵接下来一次虚弱。
## 涨战意靠战意技、迎击和普通攻击打中(special.gain 的 basic, 见 _on_hit_landed), 一段时间不涨就衰减(和别的条一个规矩)
## 魔法纹章(女巫师, 和 DNF 的职业专属状态一个意思): 职业表 classes.json 每一档的 sigils(JobDB.Sigils)——放出带属性的技能就得一枚这种属性的纹章,
## 每枚存在一段时间(见 gain_sigil / _tick_sigils); 身上每有一枚, 之后放的技能 MP 消耗就多百分之几(见 mp_cost);
## 强力法术(技能表里的 burst)把纹章全消耗掉、报出消耗掉的组合(见 _cast_skill / sigils_burst)
## 自然回复(和 DNF 一样): HP / MP 每秒回一点(按等级的基础值 x 体力 / 精神 x 回复量的加成, 见 _refresh_stats),
## 死了不回、回到上限为止(见 _tick_regen); 升级 / 通关 / 复活 / 读档的时候回满(见 restore)。
## 地上的物品(怪物掉的 / 自己扔的)走过来按 X 捡起来(try_pick_up); 从物品栏扔到地上用 drop_from_inventory，禁止丢弃收藏装备。
## 身上装备的耐久(和 DNF 一样): 打中一下武器磨、被打中一下防具磨, 磨到 0 属性失效(见 Inventory.wear / GearDB);
## 修理 / 强化 / 分解在商店里(ShopUI), 规则在 Inventory 和 GearDB。
## 捡起来的要是怪物掉的, 发 loot_picked(这一趟的结算把它记进战利品, 见 RunLog); 自己扔的再捡回来不算。
## 地上的金币走过去自动捡(不用按键, 见 _collect_gold), 发 gold_picked(这一趟的结算记金币)。
## 脚边没有可捡的东西时按 X 是和旁边的 NPC 说话(talk_requested: 店员开商店、有任务的 NPC 开任务窗口, 由 Game 决定);
## 旁边也没有 NPC 时是和奇遇房里的事件互动(interact_requested: 商人开商店、治疗 / 赌一把用一次, 见 RoomEvent)。宝箱是打的, 不用按
## 任务日志和成就在 quests(QuestLog): 打死了怪 / 通关了 / 捡了东西这些由 Game 记进去; 进存档。
## 存档(SaveDB): to_save 是人物的那一段(等级 / 经验 + 技能书 + 物品栏), apply_save 在开局套回来; 什么时候存由 Game 管。
## HP / MP、增益、特殊能力条、魔法纹章不存: 读档时回满 / 清掉(重生也一样, 见 reset); 冷却读档时清掉、重生时带着走(见 SkillBook)
##
## 普通攻击(和 DNF 一样): 连按攻击键打地面连击, 攻击中按下的键缓冲着, 当前段到了 cancel_from 就接下一段, 最后一段击倒;
## basic.styles 换职业或读档后按基础职业取，普攻首个有效命中回一次 basic；重击不回，定弦例外。
## 空中重击按下时保留横向惯性，锁住纵深并快速下落，落地才启动攻击判定。受击、锁输入、跨场地都会中断。
## 普攻可缓冲本职业起手技或地面重击。走射只允许纵移，强化重击在释放时付费，中断不扣。
## 一段播完 combo_hold 秒之内再按还能接着连。空中攻击只有一下。数据在 skills.json 的 basic 里(SkillDB)。
## 冲刺 / 跑攻(和 DNF 一样): 地面上双击并按住左 / 右方向键就冲刺(跑动状态 + 冲刺的速度, 纵深不能改), 松开 / 按反方向就停;
## 冲刺中按攻击键是跑攻(不看指令), 按跳跃键是前冲跳跃(冲刺不断)。出手 / 受击 / 锁输入都结束冲刺(见 _tick_dash)。
## 跑攻是连击之外的一段基本攻击: 连击归零, 能强制接技能, 它里面按的攻击键接着打连击的第一段(配置 basic.dash)
## 指令(搓招): 相邻两键不能超过 commands.window。一串步骤——点按方向键、再按攻击 / 跳跃 / 重击 / 技能栏的键, 键也能出现在中间(attack+attack+heavy_attack), 放出配了这条指令的技能
## (不用放上技能栏, 见 _try_command)。重击键(heavy_attack)优先匹配指令，否则按职业出重击。 按下的键对上了一半——既是重击、又是更长的指令的开头——的时候先等一步(_pending)。
## 搓出来的技能有奖励(和 DNF 一样): 扣完 MP 回消耗的百分之几(skills.json 的 commands.refund, 见 _cast_skill), 技能栏放的不回。
## 设置里能关掉指令输入(Settings 的 commands, 免得误触): 关着的时候指令对不上号, 那几个键退回原本的功能(见 _command_skill)
## 强制取消(和 DNF 的"强制"一样): 普攻的一段里按了能取消普攻的技能(技能栏的键 / 指令), 先缓冲着, 这一段到了 cancel_from
## 就作废普攻、同一帧换成那个技能(见 _queue_inputs / _use_queued)。强制是技能树里单独的一种技能(见 SkillBook.is_forced);
## 技能自己写了 cancel 的不用学强制就能取消(_can_cancel_into)。
## 末段直接打中敌人且实际扣血后，可在原取消点切普攻、跳跃、双击短冲或可强制的攻击技能。
## 预按按动作时钟计，技能栏的指定接技和装备接技优先，取消结果供训练场回看。见 CancelFlow。
## 技能接技：地面技能在取消点前 0.22 秒起能预按技能栏里的后续招式（白名单见 SkillDef.links），读条期间不能接。
## 以当前动作的实际时间为准，顿帧结束且最后一段判定放完才能出下一招。受击打断、换掉该栏或资源不足都会撤销预按。
## 后摇取消(和 DNF 一样, 任务 68): 普攻 / 技能的动作过了取消点(AttackDef.cancel_from: 地面连击的段 / 跑攻 = 可以接下一段的时刻, 空中攻击 / 技能 = 判定放完了的时刻,
## 见 SkillDB)之后按方向就走、双击就跑(见 _tick_recovery)。这次攻击开始之后按过方向键、到点了还按着才取消(一直按着的不算);
## 接下一段 / 强制接技能优先; 连击不归零(combo_hold 之内再按攻击键接着打下一段)。开关在 skills.json 的 basic.recovery_cancel
## 空中技能(和 DNF 一样逐个技能配, skills.json 的 air): 没配的只能在地面放; 配了 hover 的在空中放的时候停在空中, land 的很快落地,
## only 的只能在空中放(见 _cast_skill / Entity._tick_vertical)。
## 技能放出去的东西(飞行物 / 持续区域 / 召唤物, 判定段的 kind)到了时刻在这里放出去(见 _release): 飞行物和持续区域和怪物的一样
## (Entity._release: 换房间都跟着旧房间一起没了), 召唤物记在 _summons 里, 同时最多 max 只、换房间跟着走。
## 身上的减益(怪物的技能打的: 减速 / 降攻那种)和增益一个算法, 并进 _refresh_stats
## 属性强化 / 属性抗性 / 异常状态抗性也是属性的合计(装备 + 被动 + 增益 - 减益, 见 _refresh_stats); 带属性的技能按属强放大(Entity.damage_taken)。
## 身上的异常状态(怪物的招上的: 灼烧 / 冰冻 / 束缚那种)在 Entity.ailments: 眩晕 / 冰冻的时候 is_disabled(连击归零、按键不缓冲),
## 束缚的时候走不了(见 _tick_behavior / _tick_dash); 自己上的持续伤害把怪打死算一次 kill(见 _on_ailment_ticked)
## 消耗品(和 DNF 一样): 药水回 HP / MP, 增益药水挂一段时间(和技能的增益同一本账, 见 _buffs; 带护盾的一并挂上, 见 Entity.gain_shield), 解异常状态 / 免疫的药(见 Entity.cure_ailments),
## 常驻的护盾(任务 81): 穿着没磨损的装备 / 学了的被动技能 / 学了的特性配置里的 shield 也给护盾——来源生效就挂上, 规则在 _kept_shields 那一段(见 _sync_kept_shields);
## 和增益带的同一种护盾合成一份, 哪一边没了身上那一份都按还撑着的重摆(见 _rebuild_shield / _buffs_gone)
## 技能书加 SP / 学技能; 没效果不消耗(见 use_consumable)。重置技能要花钱(见 reset_skills)
## 技能锁(和 DNF 一样): 已学的技能右键锁上, 指令(搓招)就放不出它, 只能用技能栏的键(SkillBook.locked, 见 _command_skill)
## QP / TP(和 DNF 一样): 任务 / 成就的奖励给 QP(qp_total), 从某一级起升级还给 TP(按等级现算); 都花在个性技能 / 特性技能上(traits, 见 TraitBook)

## 用了一个消耗品。result 是实际发生了的: {"hp": 回了多少 HP, "mp": 回了多少 MP, "buff": 挂上了增益没, "cure": 解掉几种异常状态,
## "immunity": 挂上了免疫没, "expand": 开了物品栏的行没, "sp": 得了多少 SP, "learn": 学了的技能 id(没学是 "")}(飘字用)
signal item_used(def: ItemDef, result: Dictionary)
## 捡起了一堆东西: taken = 实际拿走几个, left = 物品栏放不下、留在地上的个数
signal item_picked(def: ItemDef, taken: int, left: int)
## 捡起来了一堆怪物掉的东西(这一趟的结算要记进战利品, 见 RunLog): count = 实际拿走几个。
## 自己从物品栏扔出去再捡回来的不发
signal loot_picked(def: ItemDef, count: int)
## 仅地牢掉落的装备入包时发送原实例，早于同一笔 loot_picked。
signal gear_looted(piece: ItemStack)
signal wish_picked(label: String, def: ItemDef)
## 捡起来了一堆金币(走过去自动捡的): amount = 实际拿走多少, at = 金币堆在哪(世界坐标, 飘字用)。
## 钱包满了拿不动的那部分留在地上
signal gold_picked(amount: int, at: Vector2)
## 和旁边的店员说了话(按了 X, 脚边没有可捡的东西): npc 是开店的那个 NPC 摆设。开不开商店由 Game 决定
signal talk_requested(npc: Prop)
## 和旁边的奇遇房里的事件互动了(按了 X, 脚边没有可捡的东西、旁边也没有能说话的 NPC): 商人开商店、别的用一次, 由 Game 决定
signal interact_requested(event: RoomEvent)
## 同一招可有多笔支付，按列相加。读条开始已扣的照计，返还另算。职业条只记点数，不混入阶段秒数。
signal resource_paid(mana: int, health: int, gauge: float, sigils: int)
signal star_paid(amount: int)
signal star_guarded(amount: int)
## 碎盾之心献祭的盾值和本次职业重击的增伤百分比。
signal ward_spent(amount: int, boost: int)
signal relic_triggered(id: String)
## 实际命中才通知训练场，接力还需至少推进一个技能的冷却。
signal bond_triggered(kind: String, value: int)
## 放出了一个技能: rank = 几级的, healed = 这个技能回了多少 HP(增益技能可能回血)
signal skill_cast(def: SkillDef, rank: int, healed: int)
## 想放技能没放出来(飘字用): reason 是原因
signal skill_failed(def: SkillDef, reason: String)
## 用指令放的技能回了一点 MP(飘字用): amount = 实际回了多少
signal mp_refunded(amount: int)
## 通用项链触发时的进度、接招提示或结果，已翻译。
signal necklace_triggered(text: String)
## 得到了 SP(升级的时候; 开局那一份不算)
signal sp_gained(amount: int)
## 得到了经验: amount = 实际加了多少(等级差已经算过)
signal exp_gained(amount: int)
## 升级了: to = 现在几级, gained = 这一下连升了几级, sp = 一共得了多少 SP
signal leveled_up(to: int, gained: int, sp: int)
## 穿不上一件装备(飘字用): 现在只有"等级不够"一种原因
signal item_blocked(def: ItemDef, reason: String)
## 转职 / 觉醒了(交了转职任务): id = 现在的职业, awakened = 这一档是不是觉醒(飘字 / 横幅用)
signal class_changed(id: String, awakened: bool)
## 得到了 QP(任务 / 成就的奖励; 飘字用)
signal qp_gained(amount: int)
## 特殊能力条涨满了、过热了(飘字用): time = 过热几秒
signal overheated(time: float)
## 过热时间走完、退热了(飘字用)
signal overheat_ended
## 放了一个强力法术(技能表里的 burst, 见 _cast_skill): 把身上的魔法纹章按爆发规则消耗。mix = 消耗掉的组合 {属性 id(ItemDB.ELEMENTS): 几枚},
## 只有用了的那几种。"不同的组合有不同的效果"是另行设计的, 到时候接这里
signal sigils_burst(def: SkillDef, mix: Dictionary)
## 战意涨满了、进渴战了(飘字用): time = 渴战几秒
signal bloodthirst_started(time: float)
## 渴战时间走完、进虚弱了(飘字用): time = 虚弱几秒
signal weakened(time: float)
## 虚弱时间走完、回正常了(飘字用)
signal weakness_ended
## 渴战中打中一下、吸回了 amount 点 HP(飘字用)
signal lifestealed(amount: int)
## 正面承伤后，最后一斧命中才结算。报出结算前的阶段和实际增减值。
signal countered(phase: Phase, amount: float)
## phase 按起手，reserve 是渴战中预先抵掉虚弱时长。
signal drive_landed(phase: Phase, amount: float, reserve: bool)
## 技能的冷却被重置了(写了 reset 的技能放成了, 任务 67; 飘字用): count = 刚才还有几个别的技能在冷却。重置冷却的道具走 item_used 的 result
signal cooldowns_reset(count: int)

## 拾取范围: 物品的落点离脚底横向 / 纵深各不超过多少(和 DNF 一样不要求严格同格)
const PICKUP_RANGE := Vector2(192.0, 110.0)
## 方向键的动作(指令里记的就是它们)
const DIR_ACTIONS := ["move_left", "move_right", "move_up", "move_down"]
## 优先匹配指令的键: 对上了一半的时候可以等一步, 见 _try_command。攻击 / 跳跃 / 技能栏的键有自己的功能, 不能延迟
const WAIT_COMMAND_KEYS := ["heavy_attack"]
const LINK_WINDOW := 0.22

## 战意涨满了之后的两段(职业表 special 的 bloodthirst): 渴战 -> 虚弱; NONE = 都不在。过热另有 _overheat_left 记, 和这一套互斥(配置里不能都写)
enum Phase { NONE, BLOODTHIRST, WEAKENED }

## 地面连击的每一段(basic_combo[0] 是第一下), 已经按攻速 / 普攻加成算过(_timed); 空中攻击 air_slash、跑攻 dash_attack 同理。
## 配置里的原版是 _basic_base / _air_base / _dash_base, 攻速 / 普攻加成变了会按原版重新算
var basic_combo: Array[AttackDef] = []
var air_slash: AttackDef = null
## 跑攻(冲刺中按攻击键, 见 _basic_attack); null = 人物不会冲刺(配置里没有 basic.dash)
var dash_attack: AttackDef = null

## 攻击速度的倍率(1.0 = 原速): 1 + 攻速加成 / 100。普攻和没写 "speed": "cast" 的技能的动作按它压缩(见 _timed / _cast_skill)
var attack_speed := 1.0
## 施放速度的倍率: 写了 "speed": "cast" 的技能的动作按它压缩(和 DNF 的读条技能一样)
var cast_speed := 1.0

## 人物等级(1 ~ 等级上限, 配置 character.json 的 max_level)。技能的等级要求、装备的穿戴等级要求、
## 经验的等级差、基础属性的成长都按它算。直接改它(测试 / 截图)和升级走的是同一条路: 改了就刷新能力
var level := 1:
	set(value):
		var new_level := clampi(value, 1, CharacterDB.max_level())
		if new_level == level:
			return
		level = new_level
		if level >= CharacterDB.max_level():
			exp = 0   # 满级: 经验不再有用
		if inventory != null:
			inventory.level = level
		if stars != null and stars.left(level) < 0:
			stars.apply_save(StarBook.sanitize(stars.to_save(),level,class_id,PackedStringArray()))
		if _stats_ready:
			_refresh_stats()
## 这一级已经攒了多少经验(升到下一级要多少见 CharacterDB.exp_to_next)
var exp := 0
var inventory: Inventory = null
## 角色单独保存关注条件，地面和仓库共用，不改变实际掉落。
var loot_filter := LootFilter.new()
var organizer := GearOrganizer.new()
## 结算详情临时接管键盘，沿用输入框的逐帧拦截，不覆盖房间切换的锁。
var reviewing_loot := false
## 技能: SP、每个技能的等级、技能栏、冷却
var skills: SkillBook = null
## 任务日志和成就(接了哪些任务、进度、完成过哪些、达成了哪些成就)
var quests: QuestLog = null
## 学了的特性(个性技能 QP / 特性技能 TP): 属性加成并进能力, 强化技能的倍率在 skill_damage_scale 里乘
var traits: TraitBook = null
## 星盘独立于装备和特性，形态只改本次施放的实例。
var stars: StarBook
var kits := BattleKits.new()
## 人物的名字(选人界面上起的; 新人物不写名字时是职业表 name.default)。存盘
var player_name := ""
## 现在是哪一档职业(JobDB 的 id; "" = 还没定, _ready 里换成职业表的第一个基础职业)。存盘
var class_id := ""
## 四维: 力量 / 智力 / 体力 / 精神 = 按等级的基础值 + 装备 / 被动 / 增益的加成(算法见 _refresh_stats)
var strength := 0
var intelligence := 0
var vitality := 0
var spirit := 0
## 身上装备 + 被动技能 + 增益的属性合计(键见 ItemDB.STAT_INFO), 界面上显示用
var stat_bonuses: Dictionary = {}
## 现在高亮着的那个地上的物品(拾取范围内最近的一件)
var _pick_target: GroundItem = null
## 现在高亮着的那个 NPC(能说话的、在说话范围内、脚边没有可捡的东西时): 它头顶显示 X 键帽
var _talk_target: Prop = null
## 现在高亮着的那个奇遇房里的事件(能用的、在互动范围内、脚边没有可捡的东西、旁边也没有 NPC 时): 它头顶显示 X 键帽
var _event_target: RoomEvent = null

## 人物表里的基础移速(character.json 的 move_speed, 进场景树的时候读, 在那之前是 0), 装备 / 被动 / 增益 / 减益的加成叠在这上面(见 _refresh_stats)
var _base_move_speed := 0.0
var max_mp := 0
var mp := 0.0
## 每秒自然回复多少 HP / MP: 按等级的基础值 x (1 + 体力 / 精神 / 除数) x (1 + 回复量的加成 / 100), 见 _refresh_stats
var hp_regen := 0.0
var mp_regen := 0.0
## HP 的回复先攒在这儿, 够 1 点才加到 HP 上(HP 是整数); HP 满了 / 回满的时候清零
var _regen_carry := 0.0
## 特殊能力条的上限; 0 = 现在这个职业没有特殊能力(职业链上哪一档都没写 special), 界面不显示那一条
var max_special := 0.0
## 特殊能力条现在有多少(0 ~ max_special)。写过了之后看一眼是不是到上限了: 到了、这一条配了过热 / 渴战的就进那一段(见 _check_overheat / _check_bloodthirst)
var special := 0.0:
	set(value):
		special = value
		_check_overheat()
		_check_bloodthirst()
## 过热还剩几秒(0 = 没有过热): 特殊能力条涨满了开始的, 这期间只有紧急泄压可以出手、普通攻击强化、温度停在满的(见 _tick_special)
var _overheat_left := 0.0
## 战意涨满了之后现在在哪一段(见 Phase) / 这一段还剩几秒、一共几秒(底部那条在虚弱里画的是"还剩多久")
var _phase: Phase = Phase.NONE
var _phase_left := 0.0
var _phase_total := 0.0
## 本次施放独有的末段判定。攻击中断或换招，下一次同名技能也不能冒领。
var _counter_strike: AttackDef
var _drive_strike: AttackDef
var _drive_phase := Phase.NONE
var _reserved_recovery := 0.0
## 特殊能力条每种来源一次涨多少(键见 CharacterDB.GAIN_SOURCES) / 多少秒没涨之后每秒掉多少(0 = 不衰减)
var _special_gain: Dictionary = {}
var _special_decay_after := 0.0
var _special_decay_per_second := 0.0
## 上一次涨是什么时候(游戏时间, 秒): 衰减从这以后开始算
var _special_gained_at := -INF
## 生效中的增益: 技能 id -> {"left": 还剩几秒, "total": 一共几秒, "stats": 属性加成, "icon": 图标, "name": 名字, "armor": 带不带霸体}
var _buffs: Dictionary = {}
## 身上的魔法纹章, 按得的先后: {"element": 哪一种属性(ItemDB.ELEMENTS 的下标), "left": 还剩几秒, "total": 一共几秒}(见 gain_sigil / _tick_sigils)
var _sigils: Array[Dictionary] = []
## 战技随换装、损坏、修复、转职和读档刷新。已生成的判定和战意回报取出手时的状态。
var arts := GearArts.new()
## 稀有散件追加的原生攻击单独排队，不占人物动作和技能冷却。
var affix_strike := AffixStrike.new()
## 条件词缀的战斗窗口只驻留在当前房间，不写入存档。
var surge_dodge := SurgeDodge.new()
var surge_chain := SurgeChain.new()
var epic_marks := EpicMarks.new()
var word_strike := WordStrike.new()
var base_proc := BaseProc.new()
## 通用项链与职业战技分别判定，只认本次施放首次有效命中。
var necklace := Necklace.new()
var _drive_values: Dictionary = {}
## 召出来的召唤物, 按召出来的先后(Summon); 到时间 / 死了的留在里面, 用的时候跳过
var _summons: Array[Summon] = []
## 配置里基本攻击的原版: 地面连击的每一段 / 空中攻击 / 跑攻
var _style: SkillDB.Style
var flow := CancelFlow.new()
var aerial := AirCombat.new()
## 主动防御先收输入，再由 BattleSpace 按实际碰撞判定。
var reversal := ActiveDefense.new()
## 每次主动出手独用一份反制记录，不因武器或技能模板复用而串招。
var counter := Counterplay.new()
var _starter_move := ""
## 连按太快时只多留一个末段，避免第一段内的第三键吞掉第二段。
var _third_button := ""
var _heavy_queued := false
var _tap_shot: AttackDef
## 从起手到出斧，保留这一招的攻速和场地。提前松开沿用普通重击的时间轴。
var _axe_tap: AttackDef
var _axe_blow: AttackDef
var _axe_arena: Arena
var _axe_hold := 0.0
var _axe_link: AttackDef
var _break_from: AttackDef
## 下劈时记住起跳所在的场地。换房后不能在新场地补上前一间的落地判定。
var _plunge_arena: Arena
var _steady_time := 0.0
const STEADY_TIME := 0.30
var _basic_base: Array[AttackDef] = []
var _air_base: AttackDef = null
var _dash_base: AttackDef = null
## 普通攻击伤害的倍率(基础精通之类的加成)
var _basic_scale := 1.0
## _ready 里东西都建好了之后才是 true: 在那之前改等级不用(也没法)刷新能力
var _stats_ready := false
## 地面连击: 现在在 / 上一次打到第几段(-1 = 不在连击里: 被打断、放了技能、空中攻击 / 跑攻之后), 这一段的动作是不是还在播
var _combo_step := -1
var _combo_live := false
## 连击的一段动作是什么时候播完的(游戏时间, 秒): 接下来 combo_hold 秒之内再按攻击键接着打下一段
var _combo_ended_at := -INF
## 攻击键按下了、还没用掉(连击的缓冲)
var _attack_queued := false
## 普攻强制取消或技能接技预按的下一招，到了 cancel_from 才放。技能接技另记来源栏位，-1 = 普攻强制取消或没有预按。
var _queued_skill: SkillDef = null
var _link_slot := -1
## 缓冲的那个技能是不是对上了指令(搓出来强制接的也算指令放的, 放出来的时候回 MP, 见 _cast_skill); 只在 _queued_skill 不为空时有意义
var _queued_by_command := false
## 最近点按的输入(指令用, 任务 66 起方向和能当指令步骤的按键都在里面): [{"step": 动作名(方向 move_... / attack / jump / heavy_attack / skill_N), "time": 按下的时刻}]
var _presses: Array[Dictionary] = []
## 等一步的指令(任务 66): 重击键对上了一条完整的指令, 同时还是另一条更长的指令的开头(重击 和 普攻+重击+重击 = 冰刃)——先不放,
## 最多等 commands.window 秒: {"def": 对上的那个技能, "time": 按下的时刻}; 空 = 没有等着的(见 _try_command / _use_pending_command)
var _pending: Dictionary = {}
## 冲刺中按着的那个方向键(SkillDB.DASH_ACTIONS 里的一个); "" = 没在冲刺(见 _tick_dash)
var _dash_key := ""
## 正在打的是跑攻(它和连击的一段一样能强制接技能、接下一段, 见 _in_basic_step)
var _dash_hit := false
## 上一次点按的左 / 右方向键(起跑要双击): {"dir": 动作名, "time": 按下的时刻, "again": 这一下是不是双击的第二下}(见 _note_dash_taps / _tick_dash)。
## 能动手的时候和攻击动作里都记(任务 68: 后摇里双击要能直接跑), 受击 / 硬直里按的不算
var _dash_tap: Dictionary = {}
## 这次攻击开始之后按过方向键(后摇取消用, 任务 68; 顿帧里按的也算): 到了取消点还按着方向, 剩下的动作就不要了(见 _tick_recovery)。
## 中间接下一段 / 强制接技能不算新的攻击; 一离开攻击状态就清掉
var _recover_press := false
## 上一次套在人物的 Spine 骨架上的装备外观(穿在身上的装备的 spine, 见 _sync_spine_look): 一样就不重套
var _spine_looks: Array = []
## 读着条还没放出去的技能(任务 70): MP 和冷却在出手那一刻就扣了 / 开始走了, 读完才真的放出去(发 skill_cast、上增益, 见 _on_cast_finished);
## 读条被打断了就什么都不发(走不到 _on_cast_finished), 不退。_cast_rank 是出手那一刻的技能等级, _cast_mix 是强力法术已经拿走的纹章(读完才报组合)。
## 只在读条期间有意义: 下一次读条开始的时候重新记, 作废的不用清
var _cast_pending: SkillDef = null
var _cast_rank := 1
var _cast_mix: Dictionary = {}
## 职业符文以支付当时的选择与实际取出的颜色为准。只有读条成功才能结算出手奖励。
var _cast_rune: Dictionary = {}
var _cast_ink := 0

func _ready() -> void:
	add_to_group("player")
	SkillDB.ensure_loaded()
	CharacterDB.ensure_loaded()
	# 基础移速读人物表, 场景里不写它(要调快慢改 data/character.json 的 move_speed)
	_base_move_speed = CharacterDB.move_speed()
	_basic_base = SkillDB.basic_steps()
	_air_base = SkillDB.basic_air()
	_dash_base = SkillDB.basic_dash()
	# 能力刷新之前先用配置里的原版
	for base in _basic_base:
		basic_combo.append(base)
	air_slash = _air_base
	dash_attack = _dash_base
	inventory = Inventory.new()
	inventory.level = level
	inventory.changed.connect(_refresh_stats)
	inventory.changed.connect(_sync_spine_look)   # 换了装备: 人物的 Spine 跟着换手里的图 / 皮肤(见 _sync_spine_look)
	inventory.equip_refused.connect(_on_equip_refused)
	quests = QuestLog.new()
	# 技能书: 开局的那一份 SP 直接设上, 不算"得到了 SP"(不飘字)
	skills = SkillBook.new()
	skills.sp_total = SkillDB.start_sp()
	skills.changed.connect(_refresh_stats)
	skills.sp_gained.connect(sp_gained.emit)
	traits = TraitBook.new()
	traits.changed.connect(_refresh_stats)
	stars = StarBook.new()
	skills.stars = stars
	stars.changed.connect(_refresh_stats)
	# 职业没定过的是职业表的第一个基础职业(没经过选人界面的新人物; 名字和职业都是 Game 在 _load_progress 里写的, 名字那时一定有了);
	# 技能书按它判哪些技能学得了
	if class_id == "":
		class_id = JobDB.default_class()
	skills.class_id = class_id
	traits.class_id = class_id
	stars.jewels.use_class(class_id)
	_sync_hurt_radius()   # 受击圆的半径按职业来(任务 75): 下面 Entity._ready 之前就定好
	_sync_gauge()
	_stats_ready = true
	# 先发开局礼包再交给 Entity._ready: 那里按(已经加了装备的)最大 HP 满血
	inventory.apply_starter(ItemDB.starter())
	super()
	# 命中在 BattleSpace 里结算: 特殊能力条跟着"打中 / 被打中"涨
	if battle != null:
		battle.hit_landed.connect(_on_hit_landed)
		battle.ailment_ticked.connect(_on_ailment_ticked)
	# 读条的技能(任务 70): 读完了才真的放出去, 被打断了就不放(见 _cast_skill)
	cast_finished.connect(_on_cast_finished)
	attack_started.connect(flow.begin)
	attack_started.connect(counter.begin)
	reversal.perfect.connect(func(block: bool) -> void: surge_dodge.ready(self,block))
	surge_chain.fired.connect(func() -> void: note_surge("surge_chain"))
	# 常驻来源的护盾(任务 81, 见 _kept_shields): 挨了一下才挂的那种等 hit_taken, 碎了的那一下当场开始冷却
	hit_taken.connect(_on_hurt_shields)
	shield_broken.connect(_on_shield_gone)

## 在装备触发记录中保存当下的数值，避免换装或切换语言后读取到新装备。
func note_surge(key: String, skill := "") -> void:
	arts.triggered.emit("surge",{"key":key, "power":int(stat_bonuses[key]), "skill":skill})

func _physics_process(delta: float) -> void:
	# 按键在每一帧的开头记下来: 顿帧里、攻击动作里下面的行为函数不跑, 连按的键不能丢
	counter.tick(self,delta)
	affix_strike.advance(self, delta)
	surge_dodge.advance(self,delta)
	surge_chain.advance(self,delta)
	word_strike.advance(self,delta)
	base_proc.advance(self,delta)
	flow.validate(self)
	aerial.validate(self)
	# 搜索框接收文字时，暂借本帧的输入锁，跳过所有轮询路径。场景或房间已有的锁不解开。
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var editing := not input_locked and (reviewing_loot or (focus is LineEdit and focus.is_visible_in_tree()))
	if editing:
		input_locked = true
		_presses.clear()
		_dash_tap.clear()
	if not reversal.input(self, delta):
		_queue_inputs()
		_note_dash_taps()
	if state == State.ATTACK:
		_tick_recovery()   # 后摇取消(任务 68): 过了取消点、按着方向, 这一帧就把剩下的动作不要了
	else:
		_recover_press = false
	super(delta)
	# 冲刺只存在于能动手的状态里(站立 / 跑动 / 跳跃, 见 _tick_dash): 出手、受击、倒地、死了、锁输入都会让它结束——
	# 跑攻打完不会自己接着跑, 要跑得重新双击。落地的那一帧状态先变成站立, 所以站立不算(下一帧还按着就接着跑)
	if aerial.tracking:
		velocity = Vector2.ZERO   # 追身只借本帧的 _move，不把突进速度带进下一招
		aerial.tracking = false
	if _dash_key != "" and (input_locked or state == State.ATTACK or is_disabled() or is_dead()):
		_dash_key = ""
	_attack_over()
	flow.validate(self)
	aerial.validate(self)
	aerial.execute(self)
	flow.execute(self)
	_use_queued()
	_use_pending_command()
	if editing:
		input_locked = false
	_update_pick_target()
	_update_talk_target()
	_collect_gold()
	_tick_buffs(delta)
	_tick_kept_shields(delta)
	_tick_regen(delta)
	_tick_special(delta)
	_tick_sigils(delta)

## 行走与跑动才是出门意图，使用混乱、束缚和冲刺处理后的方向。击退与技能位移不算走路。
func exit_motion() -> Vector2:
	if not can_use_doors or input_locked or state != State.MOVE or hitstop > 0.0 or is_disabled():
		return Vector2.ZERO
	return velocity

func _tick_state(delta: float) -> void:
	if reversal.mode == ActiveDefense.Mode.FREE or is_dead() or is_stunned():
		super(delta)

func _enter_down(landed: bool) -> void:
	super(landed)
	reversal.down(self)

func _tick_behavior(delta: float) -> void:
	if input_locked:
		# 切换房间的过程中: 忽略输入, 原地站着
		velocity = Vector2.ZERO
		_set_state_if_changed(State.JUMP if is_airborne() else State.IDLE)
		return
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if is_confused():
		# 混乱(任务 83, 和 DNF 一样): 上下左右颠倒——照样能走能出手, 冲刺的方向跟着反(见 _dash_dir); 搓招读的是原始按键(_use_pending_command), 不受影响
		dir = -dir
	if is_rooted():
		# 束缚(和 DNF 一样): 走不了、跳不了, 照样能出手
		dir = Vector2.ZERO
	_tick_dash()
	flow.dash_left = maxf(0.0, flow.dash_left - delta) if is_dashing() else 0.0
	# 冲刺锁定纵深。撞墙时若仍在推斜向，松开冲刺让人物沿墙走，避免顶在门框旁跑空。
	if is_dashing() and arena != null and dir.y != 0.0:
		var side := float(_dash_dir())
		var next := _clamp_x(global_position.x + side, global_position.y)
		if (next - global_position.x) * side <= 0.0:
			_dash_key = ""
	velocity = dir * move_speed
	if is_dashing():
		# 冲刺(和 DNF 一样): 沿着起跑的方向直线冲, 纵深不能改(按着反方向的话冲刺已经在 _tick_dash 里结束了)
		velocity = Vector2(float(_dash_dir()) * move_speed * SkillDB.dash_speed(), 0.0)
		facing = _dash_dir()
	elif dir.x != 0.0:
		facing = 1 if dir.x > 0.0 else -1
	if Input.is_action_just_pressed("jump"):
		_use_button("jump")
	if Input.is_action_just_pressed("heavy_attack"):
		_use_button("heavy_attack")
	if Input.is_action_just_pressed("pick_up"):
		try_pick_up()
	if _attack_queued:
		_attack_queued = false
		_use_button("attack")
	for i in SkillBook.SLOT_COUNT:
		if Input.is_action_just_pressed("skill_%d" % (i + 1)):
			_use_button("skill_%d" % (i + 1), i)
	if state == State.ATTACK:
		# 普攻 / 放出去的技能进入攻击状态, 下面别再把状态设回站立 / 跑动
		return
	if is_airborne():
		_set_state_if_changed(State.JUMP)
	else:
		_set_state_if_changed(State.MOVE if dir != Vector2.ZERO else State.IDLE)
	_sync_dash_anim()

# ---------------------------------------------------------------- 能力
## 升级了 / 身上的装备 / 学的技能 / 增益变了: 重新算能力。
## 四维 = 按等级的基础值 + 装备 / 被动 / 增益的加成;
## 攻防和 HP MAX / MP MAX = (按等级的基础值 + 加成) x (1 + 对应的四维 / 除数)——力量 -> 物理攻击, 智力 -> 魔法攻击,
## 体力 -> HP MAX 和物理防御, 精神 -> MP MAX 和魔法防御(基础值和除数都在配置里, 见 CharacterDB)。
## HP MAX 变多少, 当前 HP 就跟着变多少(穿上有 HP 加成的装备等于回一点血; 脱下来不会低于 1); MP 同理。
func _refresh_stats() -> void:
	base_proc.rebuild(self)
	var s := inventory.stat_totals()
	arts.rebuild(inventory, class_id, s)
	necklace.refresh(inventory, class_id)
	_add_stats(s, skills.passive_stats())
	_add_stats(s, traits.stats())
	if stars != null:
		_add_stats(s,stars.stats())
	for b in _buffs.values():
		_add_stats(s, b["stats"])
	# 身上的减益: 和增益同一套键, 一般是负数(人物属性窗口里看得到)
	_add_stats(s, debuff_stats())
	# 身上减速类的异常状态(霜冻那种, 任务 66)给的属性减成: 也是这一套键(见 Entity.ailment_stats)
	_add_stats(s, ailment_stats())
	stat_bonuses = s
	surge_dodge.sync(self)
	surge_chain.sync(self)
	epic_marks.refresh(s)
	skills.stat_bonuses = s
	strength = CharacterDB.base_stat("str", level) + JobDB.growth(class_id, "str", level) + int(s.get("str", 0))
	intelligence = CharacterDB.base_stat("int", level) + JobDB.growth(class_id, "int", level) + int(s.get("int", 0))
	vitality = CharacterDB.base_stat("vit", level) + JobDB.growth(class_id, "vit", level) + int(s.get("vit", 0))
	spirit = CharacterDB.base_stat("spi", level) + JobDB.growth(class_id, "spi", level) + int(s.get("spi", 0))
	var new_max := maxi(1, CharacterDB.scaled(CharacterDB.base_stat("hp", level) + JobDB.growth(class_id, "hp", level) + int(s.get("hp", 0)), vitality, "hp"))
	if state != State.DEAD:
		hp = clampi(hp + (new_max - max_hp), 1, new_max)
	max_hp = new_max
	var new_max_mp := maxi(1, CharacterDB.scaled(CharacterDB.base_stat("mp", level) + JobDB.growth(class_id, "mp", level) + int(s.get("mp", 0)), spirit, "mp"))
	# 开局是 0 / 0 起步: MP MAX 变多少 MP 跟着变多少, 所以一开局就是满的
	mp = clampf(mp + float(new_max_mp - max_mp), 0.0, float(new_max_mp))
	max_mp = new_max_mp
	# 自然回复(和 DNF 一样): 体力 / 精神既放大上限也放大恢复量(同一个除数); 回复量的加成是百分比, 先加总再乘一次(装备 / 被动 / 增益 / 减益);
	# 减益把乘数压到 0 以下的时候整体按 0 算
	hp_regen = maxf(0.0, CharacterDB.regen("hp", level) * (1.0 + float(vitality) / CharacterDB.divisor("hp")) * (1.0 + float(s.get("hp_regen", 0.0)) / 100.0))
	mp_regen = maxf(0.0, CharacterDB.regen("mp", level) * (1.0 + float(spirit) / CharacterDB.divisor("mp")) * (1.0 + float(s.get("mp_regen", 0.0)) / 100.0))
	move_speed = _base_move_speed * (1.0 + float(s.get("move_speed", 0.0)) / 100.0) * _speed_scale(false)
	# 无视防御的物理 / 魔法攻击(任务 84): 固定值, 不乘力量 / 智力, 直接加在攻击力上; 伤害里出自它的那一段不乘防御的减伤(见 Hitbox.ignore_damage)。
	# 负的(减益)只从攻击力里扣, "无视的那一部分"不比 0 小
	attack_power = CharacterDB.scaled(CharacterDB.base_stat("attack", level) + JobDB.growth(class_id, "attack", level) + int(s.get("atk", 0)), strength, "attack") + int(s.get("ignore_atk", 0))
	magic_power = CharacterDB.scaled(CharacterDB.base_stat("magic_attack", level) + JobDB.growth(class_id, "magic_attack", level) + int(s.get("matk", 0)), intelligence, "magic_attack") + int(s.get("ignore_matk", 0))
	ignore_attack = maxi(0, int(s.get("ignore_atk", 0)))
	ignore_magic = maxi(0, int(s.get("ignore_matk", 0)))
	defense = maxi(0, CharacterDB.scaled(int(s.get("def", 0)), vitality, "defense"))
	magic_defense = maxi(0, CharacterDB.scaled(int(s.get("mdef", 0)), spirit, "magic_defense"))
	# 攻速 / 施放速度加成: 动作的时间轴整体变快变慢, 动画播放速度跟着(见 _timed / _cast_skill);
	# 普攻加成: 普通攻击的伤害放大。攻速和移速再乘上渴战 / 虚弱给的倍率(见 _speed_scale): 进 / 出那一段的时候重算一遍, 速度跟着变、变完回去
	attack_speed = maxf(0.2, (1.0 + float(s.get("attack_speed", 0.0)) / 100.0) * _speed_scale(true))
	cast_speed = maxf(0.2, 1.0 + float(s.get("cast_speed", 0.0)) / 100.0)
	_basic_scale = 1.0 + float(s.get("basic", 0.0)) / 100.0
	# 暴击率 = 配置的基础值 + 加成(物理 / 魔法分开); 暴击伤害的加成加在配置的基数上; 暴击抗性(任务 78)只有加成; 命中率 / 回避率只有加成;
	# 伤害减免(任务 79)也只有加成: 各处的 dmg_reduce 合起来, 可以是负的(受到的伤害增加), 上限在 Entity.taken_scale 里夹
	crit_rate = CharacterDB.base_crit() + float(s.get("crit", 0.0))
	magic_crit_rate = CharacterDB.base_crit(true) + float(s.get("mcrit", 0.0))
	if PactAffixes.steady(self) > 0:
		crit_rate = 0.0
		magic_crit_rate = 0.0
	crit_damage = float(s.get("crit_dmg", 0.0))
	crit_resist = float(s.get("crit_resist", 0.0))
	damage_reduction = float(s.get("dmg_reduce", 0.0))
	accuracy = float(s.get("hit", 0.0))
	evasion = float(s.get("evasion", 0.0))
	# 冷却缩减 / 冷却恢复速度(任务 67): 合成技能冷却的倍率记在技能书上, 出手那一刻用(见 SkillBook.cooldown_scale_of)
	if skills != null:
		skills.cooldown_scale = SkillBook.cooldown_scale_of(float(s.get("cdr", 0.0)), float(s.get("cd_recovery", 0.0)))
	# 属性强化 / 抗性、异常抗性: 属性的合计(装备 + 被动 + 增益 - 减益), 带属性的技能和怪物的招按它放大 / 减免(Entity.damage_taken)
	ailment_resist = float(s.get("ailment_resist", 0.0))
	element_power.clear()
	element_resist.clear()
	for i in ItemDB.ELEMENTS.size():
		element_power[ItemDB.ELEMENTS[i]] = ItemDB.element_stat(s, i)
		element_resist[ItemDB.ELEMENTS[i]] = ItemDB.element_stat(s, i, true)
	# 属性攻击(任务 82): 装备 / 被动 / 特性 / 增益给的, 打出去的攻击都带上它们(Hitbox.elements)
	attack_elements = _collect_attack_elements()
	_style = SkillDB.style(class_id)
	_basic_base = _style.ground if _style != null else SkillDB.basic_steps()
	_air_base = _style.air if _style != null else SkillDB.basic_air()
	_dash_base = _style.dash if _style != null and SkillDB.has_dash() else SkillDB.basic_dash()
	_starter_move = SkillDB.starter(JobDB.line(class_id)[0].id) if _style != null else ""
	basic_combo.clear()
	for base in _basic_base:
		basic_combo.append(_timed(base))
	air_slash = _timed(_air_base)
	dash_attack = _timed(_dash_base) if _dash_base != null else null
	# 常驻来源(装备 / 被动技能 / 特性)给的护盾(任务 81)对一遍: 穿上 / 脱下 / 磨损 / 学了都走这儿
	_sync_kept_shields()
	_trim_ward()

## 属性攻击的来源(任务 82): 穿着的装备(磨损了的不算)、学了的被动技能、学了的特性、身上的增益(技能的 / 药水的), 各处给的属性并在一起, 去重、按属性的次序。
## 召唤物不照抄(它拿自己的攻击打); 怪物没有来源
func _collect_attack_elements() -> Array[AttackDef.Element]:
	var out: Array[AttackDef.Element] = []
	AttackDef.add_elements(out, inventory.attack_elements())
	if skills != null:
		AttackDef.add_elements(out, skills.passive_attack_elements())
	if traits != null:
		AttackDef.add_elements(out, traits.attack_elements())
	for b in _buffs.values():
		AttackDef.add_elements(out, b.get("elements", []))
	out.sort()
	return out

## 自然回复: 每秒回 hp_regen / mp_regen。死了不回; 回到上限为止。HP 是整数, 小数攒够 1 点再加(_regen_carry), 满了的时候攒着的清掉;
## MP 本来就是小数, 直接加。受击 / 倒地 / 顿帧里都照回, 不飘字
func _tick_regen(delta: float) -> void:
	if is_dead():
		return
	if hp < max_hp:
		_regen_carry += hp_regen * delta
		var whole := floori(_regen_carry)
		if whole > 0:
			_regen_carry -= float(whole)
			hp = mini(hp + whole, max_hp)
	else:
		_regen_carry = 0.0
	mp = minf(mp + mp_regen * delta, float(max_mp))

## HP / MP 回满: 升级(gain_exp)、通关(Game)、复活(reset)、读档(apply_save)都走这里。死了不动——复活是 reset 的事
func restore() -> void:
	if is_dead():
		return
	hp = max_hp
	mp = float(max_mp)
	_regen_carry = 0.0

## 把 add 里的每一项加到 totals 上
static func _add_stats(totals: Dictionary, add: Dictionary) -> void:
	for key in add:
		totals[key] = float(totals.get(key, 0.0)) + float(add[key])

## 这个技能现在放出去冷却会是多长(秒): 技能表里的冷却 x 身上此刻的冷却缩减 / 冷却恢复速度合出来的倍率(见 SkillBook.cooldown_scale_of)。
## 技能提示框里写它; 真放出去的那一下记在技能书上(cooldown_total), 之后属性变了它也不变
func cooldown_time(def: SkillDef) -> float:
	return skills.cooldown_time(def)

## 最终冷却缩减(%): 冷却缩减 + 冷却恢复速度合起来、算过上限的数——技能的冷却比技能表短了百分之几(正的); 减益让它长了是负的。人物窗口里写它
func cooldown_reduction() -> float:
	return (1.0 - skills.cooldown_scale) * 100.0

## 按现在的攻速 / 普攻加成重算一段基本攻击: 时长、判定的起止时间和可以接下一段的时刻都除以攻速, 前冲速度乘攻速(冲的距离不变),
## 动画按攻速播(AttackDef.speed), 伤害乘上普攻加成, 其余不变
func _timed(base: AttackDef) -> AttackDef:
	var def := base.duplicate()
	def.duration = base.duration / attack_speed
	def.active_from = base.active_from / attack_speed
	def.active_to = base.active_to / attack_speed
	def.cancel_from = base.cancel_from / attack_speed
	def.lunge = base.lunge * attack_speed
	def.speed = attack_speed
	def.damage = roundi(base.damage * _basic_scale)
	if def.heavy:
		arts.ailments.prepare_basic(def, true)
	if axe_rules() != null and (base == _style.heavy or base == _style.finisher):
		def.finish = _style.axe.finish
	return def

## 打出去的伤害是原来的几倍(见 Hitbox.damage): 特殊能力条按档位给的那一个(条填了几成落在哪一档, 见 CharacterDB.Special.damage_scale),
## 按打中那一刻的温度算, 再乘上渴战 / 虚弱给的倍率(也按打中那一刻算, 见 _phase_damage)。普通攻击 = 不是技能的判定段(地面连击 / 空中攻击 / 跑攻的 skill 是空的),
## 过热中用它强化出来的那一档; 召唤物拿自己的攻击打、持续伤害不走这里, 都不吃。没有档位的条(剑士的斗气那些)一直是 1
func damage_scale(def: AttackDef) -> float:
	if AxeRelics.sundown(def):
		return 1.0
	var gauge := special_gauge()
	if gauge == null:
		return 1.0
	if def.discharge:
		return _phase_damage()
	return gauge.damage_scale(special_ratio(), is_overheated(), def.skill == "") / 100.0 * _phase_damage()

## 渴战 / 虚弱给人物伤害乘的倍率; 不在那一段里是 1
func _phase_damage() -> float:
	match _phase:
		Phase.BLOODTHIRST:
			var b := _bloodthirst()
			return b.damage / 100.0 if b != null else 1.0
		Phase.WEAKENED:
			var w := _weaken()
			return w.damage / 100.0 if w != null else 1.0
	return 1.0

## 渴战 / 虚弱给速度乘的倍率: attack = true 是攻击速度, 不然是移动速度。渴战两样各用各的, 虚弱两样同一个数; 不在那一段里是 1
func _speed_scale(attack: bool) -> float:
	match _phase:
		Phase.BLOODTHIRST:
			var b := _bloodthirst()
			return (b.attack_speed if attack else b.move_speed) / 100.0 if b != null else 1.0
		Phase.WEAKENED:
			var w := _weaken()
			return w.speed / 100.0 if w != null else 1.0
	return 1.0

## 人物窗口里攻击速度 / 移动速度那一行的加成, 除装备等给的之外渴战 / 虚弱补上的那一截(百分之几; 别的键、不在那一段里是 0)。
## 倍率是乘在 (1 + 装备等的加成) 上的, 所以补上的这一截也按乘的算: 两个数加起来正好是"合起来一共多了百分之几"。
## 不带上它, 窗口里写的就和人物实际的速度对不上
func speed_bonus(key: String) -> float:
	if key != "attack_speed" and key != "move_speed":
		return 0.0
	return (1.0 + float(stat_bonuses.get(key, 0.0)) / 100.0) * (_speed_scale(key == "attack_speed") - 1.0) * 100.0

## 等级压制按人物的等级算(见 Entity.hit_chance)
func combat_level() -> int:
	return level

## 等级压制(和 DNF 一样, 越级打怪容易 Miss): 打的怪比人物高出的等级要扣命中率, 扣多少在配置里(CharacterDB.hit_suppression)
func _suppression_against(target: Entity) -> float:
	return CharacterDB.hit_suppression(target.combat_level() - combat_level())

## 追击与回响自行构造动作，沿用未附加代价的基础倍率。
func cast_damage_scale(def: SkillDef) -> float:
	return skill_damage_scale(def.id) * (1.0 + PactAffixes.skill_bonus(stat_bonuses,def) / 100.0)

## 技能伤害的倍率(剑术大师之类的加成); 给了 skill_id 的, 再乘上特性里强化这个技能的加成(TraitBook.reinforce: 每一级多百分之几)
func skill_damage_scale(skill_id := "") -> float:
	var scale := 1.0 + float(stat_bonuses.get("skill", 0.0)) / 100.0
	if skill_id != "":
		scale *= 1.0 + traits.reinforce(skill_id) / 100.0
		scale *= 1.0 + arts.value(skill_id, "power") / 100.0
	return scale

# ---------------------------------------------------------------- 经验 / 等级
## 得到了 amount 点经验(怪物死的时候调)。攒够 CharacterDB.exp_to_next(等级) 就升一级, 多的留给下一级,
## 一次够升好几级就连着升。每升一级: 基础属性长一截(level 的 setter 刷新能力)、HP / MP 回满、得到 SP。
## 满级之后经验不再涨
func gain_exp(amount: int) -> void:
	if amount <= 0 or level >= CharacterDB.max_level():
		return
	exp += amount
	exp_gained.emit(amount)
	var gained := 0
	while level < CharacterDB.max_level():
		var need := CharacterDB.exp_to_next(level)
		if need <= 0 or exp < need:
			break
		exp -= need
		gained += 1
		level += 1   # 到了满级, setter 会把剩下的经验清掉
	if gained <= 0:
		return
	if CharacterDB.restores_on_level_up():
		restore()
	var sp := CharacterDB.sp_per_level() * gained
	skills.add_sp(sp)
	leveled_up.emit(level, gained, sp)

## 这一级升到下一级的进度: 0.0 ~ 1.0; 满级是 1.0
func exp_ratio() -> float:
	var need := CharacterDB.exp_to_next(level)
	return 1.0 if need <= 0 else clampf(float(exp) / float(need), 0.0, 1.0)

## 穿不上一件装备(等级不够): 报上去(飘字用)
func _on_equip_refused(def: ItemDef) -> void:
	item_blocked.emit(def, I18n.f("Requires Lv.%d", [def.level]))

# ---------------------------------------------------------------- 存档
## 存档里人物的那一段(SaveDB 的格式): 等级 / 经验 / 名字 / 职业, 技能书、物品栏、任务日志和特性的各自拼进来。
## HP / MP、增益、冷却、特殊能力条不存(见文件头); TP 按等级现算, 也不用存
func to_save() -> Dictionary:
	var data := {"level": level, "exp": exp, "name": player_name, "class": class_id, "skills": skills.to_save(), "inventory": inventory.to_save(), "quests": quests.to_save(),
		"traits": traits.to_save()}
	var rules := organizer.to_save()
	if not rules.is_empty():
		data["organizer"] = rules
	var wishes := loot_filter.wishes()
	if not wishes.is_empty():
		data.wishes = wishes
	var filters := loot_filter.to_save()
	if not filters.is_empty():
		data["loot_filter"] = filters
	if not stars.loan:
		var sets := kits.to_save()
		if not sets.is_empty():
			data["kits"] = sets
		var allocation := stars.to_save()
		if not allocation.is_empty():
			data["stars"] = allocation
	return data

## 把存档套上(SaveDB 已经校验过; data 是存档里的 player 那一段): 先技能和物品栏, 再等级(它的 setter 会刷新能力),
## 然后 HP / MP 回满、增益和特殊能力条清掉。开局(Player._ready 之后、进地点之前)由 Game 调
func apply_save(data: Dictionary) -> void:
	player_name = JobDB.clean_name(str(data.get("name", ""))) if str(data.get("name", "")) != "" else JobDB.default_name()
	class_id = JobDB.default_class() if not JobDB.has(str(data.get("class", ""))) else str(data["class"])
	skills.class_id = class_id
	traits.class_id = class_id
	stars.jewels.use_class(class_id)
	set_spine(JobDB.body(class_id))
	_sync_hurt_radius()   # 存档里的职业带着自己的受击圆(任务 75)
	skills.apply_save(data.get("skills", {}))
	inventory.apply_save(data.get("inventory", {}))
	quests.apply_save(data.get("quests", {}))
	traits.apply_save(data.get("traits", {}))
	_sync_gauge()
	level = int(data.get("level", 1))
	stars.apply_save(data.get("stars",{}))
	kits.apply_save(data.get("kits",{}))
	loot_filter.apply_save(data.get("loot_filter",{}))
	loot_filter.replace_wishes(GearSearch.sanitize(data.get("wishes",[]),class_id,PackedStringArray()))
	organizer.apply_save(data.get("organizer",{}))
	exp = int(data.get("exp", 0))
	_buffs.clear()
	debuffs.clear()
	ailments.clear()
	ailment_immunity = 0.0
	_on_ailments_changed()
	_refresh_stats()
	restore()
	_empty_special()

## 只有训练场暂存这些战斗状态。用剩余时间的增益、护盾和职业阶段在回城后续上。
## 冷却保留原始时间戳，照常随游戏时钟走。攻击动作、命中目标与跨招记录不跨场地。
func practice_state() -> Dictionary:
	return {"hp": hp, "mp": mp, "carry": _regen_carry, "special": special, "facing": facing,
		"phase": _phase, "left": _phase_left, "total": _phase_total, "heat": _overheat_left,
		"reserve": _reserved_recovery, "sigils": _sigils, "buffs": _buffs, "shields": shields,
		"kept": _kept_shields, "giver": _kept_giver, "debuffs": debuffs, "ailments": ailments,
		"immune": ailment_immunity, "immune_total": ailment_immunity_total,
		"skills": skills._cooldowns, "items": inventory._cooldowns, "trophies": arts.trophies._ready_at,
		"links": arts.links._ready, "reactions": arts.ailments._ready, "necklace": necklace._tremor_at}.duplicate(true)

func reset_practice(pos: Vector2) -> void:
	shields.clear()
	_kept_giver.clear()
	_kept_shields.clear()
	reset(pos)
	skills.reset_cooldowns()
	inventory._cooldowns.clear()
	arts.trophies._ready_at.clear()
	arts.links._ready = 0
	arts.ailments._ready.clear()
	necklace._tremor_at = -INF

func leave_practice(saved: Dictionary, entry: Dictionary) -> void:
	reset(global_position)
	apply_save(saved)
	_buffs = entry.buffs
	shields = entry.shields
	_kept_shields = entry.kept
	_kept_giver = entry.giver
	debuffs = entry.debuffs
	ailments = entry.ailments
	ailment_immunity = entry.immune
	ailment_immunity_total = entry.immune_total
	_on_ailments_changed()
	_phase = entry.phase
	_phase_left = entry.left
	_phase_total = entry.total
	_overheat_left = entry.heat
	_reserved_recovery = entry.reserve
	_sigils = entry.sigils
	special = entry.special
	skills._cooldowns = entry.skills
	inventory._cooldowns = entry.items
	arts.trophies._ready_at = entry.trophies
	arts.links._ready = entry.links
	arts.ailments._ready = entry.reactions
	necklace._tremor_at = entry.necklace
	inventory.changed.emit()
	skills.changed.emit()
	traits.changed.emit()
	hp = mini(max_hp, entry.hp)
	mp = minf(max_mp, entry.mp)
	_regen_carry = entry.carry
	facing = entry.facing

# ---------------------------------------------------------------- 技能
## 按了技能栏的第 index 格: 放这一格里的技能。返回放没放出来。
## 空格子 / 被动 / 没学时什么都不发生; 能不能放、放出去之后的事和指令共用 _cast_skill。
## 它是"现在放": 攻击动作里照样拒绝。普攻里强制接技能只走按键的缓冲(_queue_inputs / _use_queued)
func try_cast(index: int) -> bool:
	if is_dead() or input_locked:
		return false
	var id := skills.slot_skill(index)
	var def := SkillDB.skill(id) if id != "" else null
	if def == null or def.type == SkillDef.Type.PASSIVE or not skills.is_learned(id):
		return false
	return _cast_skill(def)

## 放一个学了的主动技能(技能栏和指令都走这里)。返回放没放出来。
## 现在动不了手(攻击动作里、受击硬直 / 倒地 / 起身中、在空中)、冷却中时不放, 什么都不报; MP 不够 / 特殊能力不够 / 过热中时不放, 发 skill_failed。
## MP 消耗按身上此刻的魔法纹章算(每枚多花一点, 见 mp_cost): 这一下自己得的纹章是放完才得的, 不算在里头。
## 强力法术(配置里的 burst): 身上的魔法纹章不够 burst_min 枚时不放, 发 skill_failed; 放成了把纹章全拿走(发 sigils_burst 报出组合), 它的 MP 消耗不加价。
## 单枚施法取最早的纹章，继承它的属性和颜色。双属性写入依次占空位，满格不挤掉旧纹章。
## 紧急泄压只在过热中可用，放成即退热；写了 heat 的技能以配置替换默认的施放升温。
## 放成了带属性的技能: 得一枚这种属性的魔法纹章(有魔法纹章规则的职业, 见 gain_sigil)
## by_command = 这一下是指令放的(直接搓出来的, 或者普攻 / 跑攻里按指令强制接的): 扣完 MP 回消耗的百分之几(向下取整, 不超过 MP 上限;
## 和 DNF 一样搓出来的有奖励), 回了的话发 mp_refunded。MP 够不够照全额消耗算: 指令不是用来救急的
## 空中技能(和 DNF 一样逐个技能配, 配置里的 air): 没配的和原来一样只能在地面上放; 配了 cast / hover / land 的空中也能放
## (hover 的动作期间停在空中, land 的一放就很快落地, 见 Entity.start_attack); "only" 的反过来, 只能在空中放。
## force = 普攻 / 跑攻强制取消或技能接技。到了 cancel_from 后同一帧接出下一招(见 _use_queued)。
## 放出去了: 扣 MP 和特殊能力、开始冷却, 连击归零; 攻击技能进入攻击状态(飞行物 / 持续区域 / 召唤物那几段到了时刻在 _release 放出去), 增益技能给自己上增益。
## 冷却 = 技能表里的冷却 x 身上此刻的冷却缩减 / 冷却恢复速度的倍率(任务 67, 见 cooldown_time); 写了 reset 的技能放成了把别的技能的冷却全部重置(自己的照常开始)
## 动作按技能跟的那个速度压缩(写了 "speed": "cast" 的跟施放速度, 别的跟攻速), 动画跟着快。
## 读条(任务 70, 配置里的 cast_time): 写了的技能按下之后先站着读条 cast_time ÷ 那个速度 这么久, 读完动作才开始。读条期间动不了, 挨了有受击反应的一下 /
## 被上了控制类异常状态就断: 技能没放出来, MP 和冷却照扣(和 DNF 的读条技能一样); 霸体的读条不断(见 has_super_armor)。读条期间 HUD 顶上报一条施法条。
## 读条的技能读完了才真的放出去(发 skill_cast、上增益, 见 _on_cast_finished)
func _cast_skill(def: SkillDef, force := false, by_command := false) -> bool:
	if reversal.mode != ActiveDefense.Mode.FREE:
		return false
	var canceling := force and ((_in_basic_step() and _can_cancel_into(def))
		or (aerial.ready(self) and BowRelics.air_allowed(self,def))
		or ((_link_ready(def) or flow.offers(self, def)) and attack_time >= attack_def.cancel_from and hitstop <= 0.0))
	if is_disabled() or is_dead() or (state == State.ATTACK and not canceling):
		return false
	if is_airborne() and not BowRelics.air_allowed(self,def):
		return false
	if not is_airborne() and def.air == SkillDef.AIR_ONLY:
		return false
	if skills.cooldown_left(def.id) > 0.0:
		return false
	if not SteamRelics.available(self,def):
		var burn := SteamRelics.burn(stars,def)
		if burn > 0:
			skill_failed.emit(def,I18n.f("Need over %s s of Overheat",[I18n.num(burn,2)]))
		else:
			skill_failed.emit(def, I18n.t("Overheat required") if def.quench else I18n.t("Overheated"))
		return false
	if def.spend_sigil and _sigils.is_empty():
		skill_failed.emit(def, I18n.n("Needs %d sigil", "Needs %d sigils", 1, [1]))
		return false
	if def.bursts_sigils and not burst_ready(def):
		# 强力法术: 身上的魔法纹章不够, 放不出来(MP 和冷却都不动)
		skill_failed.emit(def, I18n.n("Needs %d sigil", "Needs %d sigils", burst_need(def), [burst_need(def)]))
		return false
	var rank := skills.effective_rank(def.id)
	var cost := mp_cost(def)
	var life := hp_cost(def)
	if life > 0 and hp <= life:
		if PactAffixes.life(stat_bonuses,def,max_hp) > 0:
			skill_failed.emit(def,I18n.f("Lifeburn needs more than %d HP",[life]))
		else:
			skill_failed.emit(def,I18n.f("Blood pact needs more than %d HP",[life]))
		return false
	if mp < float(cost):
		skill_failed.emit(def, I18n.t("Not enough MP"))
		return false
	var base_cost := int(def.special.at(skills.rank(def.id)))
	var rule := skills.rune_rule(def)
	var special_cost := WeaponRunes.cost(self,def,base_cost,rule)
	if special < float(special_cost):
		var gauge := special_gauge()
		skill_failed.emit(def, I18n.f("Not enough %s", [I18n.t(gauge.name if gauge != null else "")]))
		return false
	var first := oldest_sigil() if arts.value(def.id, "echo") > 0 else AttackDef.Element.NONE
	var ink := int(oldest_sigil()) if def.bursts_sigils else 0
	var mix := _take_sigils() if def.bursts_sigils else {}
	mp -= float(cost)
	if life > 0:
		hp -= life
		star_paid.emit(life)
	if cost > 0 or life > 0:
		resource_paid.emit(cost, life, 0.0, 0)
	if first != AttackDef.Element.NONE and SkillDB.weave_key(mix) == "all":
		gain_sigil(first - 1)
	var heat_before := overheat_left()
	if def.quench:
		var before := special
		_end_overheat()
		_report_drain(before)
		gain_special(arts.value(def.id, "restart"))
	else:
		spend_special(special if def.discharge else float(special_cost))
	ArtisanRunes.after_spend(self,rule)
	var times := skills.timing(def)
	skills.start_cooldown(def,times.cooldown)
	if def.resets_cooldowns:
		# 重置冷却的技能(配置里的 reset): 别的技能的冷却全没了, 自己的开始走。真有技能被重置了才发信号(飘字)
		var reset := skills.reset_cooldowns_except(def.id)
		if reset > 0:
			cooldowns_reset.emit(reset)
	_combo_step = -1
	_dash_hit = false
	_attack_queued = false
	if by_command:
		var back := mini(floori(float(cost) * SkillDB.command_refund() / 100.0), maxi(max_mp - floori(mp), 0))
		if back > 0:
			mp += float(back)
			mp_refunded.emit(back)
	# 动作跟哪个速度(和 DNF 一样): 写了 "speed": "cast" 的跟施放速度, 别的跟攻速
	var speed := _speed_of(def)
	var motion: AttackDef
	var forsaken := false
	var spent := 0
	if def.type == SkillDef.Type.ATTACK:
		motion = SkillDB.attack(def, rank, cast_damage_scale(def), speed, mix, is_bloodthirsty())
		arts.apply(motion, is_bloodthirsty())
		if def.spend_sigil:
			var element := draw_sigil(def)
			ink = int(element)
			spent = SigilRelics.spend(self,def,element)
			if spent > 0:
				resource_paid.emit(0, 0, 0.0, spent)
			for segment: AttackDef in [motion] + motion.segments:
				segment.elements.append(element)
				if not segment.visual.is_empty():
					segment.visual = segment.visual.duplicate()
					segment.visual.tint = ItemDB.ELEMENT_COLORS[element - 1]
				if not segment.fx.is_empty():
					segment.fx = segment.fx.duplicate()
					segment.fx.tint = ItemDB.ELEMENT_COLORS[element - 1]
		arts.prepare(motion, self)
		aerial.prepare(self, def, motion)
		# 逆时砂沿用真实施法条，读完前不生成法印或放出判定。
		motion.cast_time += times.charge/speed
		StarMotion.drift(motion,stars.rule("drift"))
		# 按本次施放的装备和属性快照改型，共用一次消耗、冷却和职业机制结算。
		var form := stars.form_for(def.id)
		if form != "":
			StarMotion.apply(motion,form,stars.mods(stat_bonuses))
		# 符文改写已成形的技能。职业传奇可再分箭，双珠共鸣最后取实际末段。
		RuneMotion.inscribe(self,def,motion,rule,stars,true,form)
		match stars.jewels.job:
			"warrioress":
				var before := special
				forsaken = AxeRelics.cast(self,def,motion)
				if forsaken:
					_report_drain(before)
			"archer":
				BowRelics.cast(self,def,motion,base_cost,special_cost)
			"sorceress":
				SigilRelics.cast(self,def,motion,spent)
			"steamwright":
				SteamRelics.cast(self,def,motion,heat_before)
		if form != "" and not StarMotion.rules().is_empty():
			GemImpact.apply(motion,stars.bond())
		PactSplit.apply(self, motion)
		WordMotion.apply(self, motion)
		if SurgeArea.apply(self, motion):
			note_surge("surge_area",def.id)
		WeaponRunes.mark(motion,rule,special_cost)
		AffixStrike.arm(self, motion)
	else:
		# 增益: 只有一个施放动作, 没有判定(判定窗口是空的)。空中技能的 hover / land 对它一样管用; 取消点跟着技能的 cancel_from(不写 = INF, 后摇不能取消, 见 _tick_recovery);
		# 读条时间 / 读条期间霸不霸体同攻击技能(SkillDB.attack)
		motion = AttackDef.make({
			"anim": def.anim, "duration": def.duration / speed, "active_from": 0.0, "active_to": 0.0, "speed": speed,
			"hover": def.air == SkillDef.AIR_HOVER, "land": def.air == SkillDef.AIR_LAND, "cancel_from": def.cancel_from / speed,
			"cast_time": def.cast_time / speed, "cast_armor": def.cast_armor,
		})
	if def.type == SkillDef.Type.ATTACK:
		necklace.begin(self, def, motion)
	if canceling:
		# 强制: 普攻剩下的动作不要了(按着的左右方向决定技能朝哪边), 这一帧就换成技能的动作
		_face_input()
		chain_attack(motion)
	else:
		start_attack(motion)
	_drive_strike = null
	var drive := WeaponRunes.drive(self,def,rule) if not forsaken and _bloodthirst() != null else {}
	if not drive.is_empty():
		_drive_strike = _segments.back()
		_drive_phase = _phase
		_drive_values = drive
	if motion.cast_time > 0.0:
		# 读条的技能(任务 70): 现在只是在读条。读完了才真的放出去(_on_cast_finished -> _skill_goes_off), 被打断了就什么都不发——
		# MP 和冷却出手的那一刻就已经扣了 / 开始走了(上面), 和 DNF 一样不退
		_cast_pending = def
		_cast_rank = rank
		_cast_mix = mix
		_cast_rune = rule
		_cast_ink = ink
		return true
	_skill_goes_off(def, rank, mix, rule, ink)
	return true

## 这个技能的动作跟哪个速度(倍率): 写了 "speed": "cast" 的跟施放速度, 别的跟攻速(见 _cast_skill / cast_time)
func _speed_of(def: SkillDef, rune_override := "@") -> float:
	if is_weakened() and WeaponRunes.recover(def,skills.rune_rule(def,rune_override)) and def.speed != SkillDef.SPEED_CAST:
		# 只抵消虚弱本身的减速，装备和其它减速仍生效。
		return maxf(0.2, 1.0 + float(stat_bonuses.get("attack_speed", 0.0)) / 100.0)
	return cast_speed if def.speed == SkillDef.SPEED_CAST else attack_speed

## 这个技能现在放出去要读多久的条(秒): 基础读条和逆时砂追加时间之和 ÷ 它跟的速度。技能提示框里写它; 没有读条的技能是 0
func cast_time(def: SkillDef) -> float:
	return (def.cast_time + skills.timing(def).charge) / _speed_of(def)

## 这个技能从开始读条到动作放完一共多长(秒): 读条时间 + 按它跟的速度算过的动作时长。镜头的必杀技特写停这么久(见 Game._on_skill_cast_camera)
func skill_length(def: SkillDef) -> float:
	return cast_time(def) + def.duration / _speed_of(def)

## 成功施放获得的资源。温度可由技能覆盖，预览与实战读同一个值。
func special_cost_for(def: SkillDef, rank: int) -> int:
	return WeaponRunes.cost(self,def,int(def.special.at(rank)),skills.rune_rule(def))

func cast_gain(def: SkillDef, rune_override := "@") -> float:
	return _heat_gain(def,skills.rune_rule(def,rune_override))

func _heat_gain(def: SkillDef, rule: Dictionary) -> float:
	var base := float(def.heat) if def.heat >= 0 else float(_special_gain.get("cast", 0.0))
	return ArtisanRunes.heat(def,rule,maxf(0.0, base + arts.value(def.id, "heat")))

## 技能真的放出去了(没有读条的: 出手那一刻; 读条的: 读完那一刻): 增益给自己上增益、发 skill_cast(声音 / 脚下的光环 / 回血的飘字, 见 main.gd)、
## 强力法术报出纹章的组合、放技能涨特殊能力、带属性的每种得一枚纹章(任务 82 起能带几种; 属性攻击带来的不算——那是人物的不是技能的)。读条被打断的技能走不到这里
func _skill_goes_off(def: SkillDef, rank: int, mix: Dictionary, rule := {}, ink := 0) -> void:
	var healed := 0
	if def.type != SkillDef.Type.ATTACK:
		healed = _apply_buff(def, rank)
	skill_cast.emit(def, rank, healed)
	if battle != null:
		battle.note_skill_cast(self)   # 怪物听着反应: 触发条件里写了 foe_cast 的招在这之后的一段窗口里出得了(无色感应那种, 任务 73)
	if def.bursts_sigils:
		sigils_burst.emit(def, mix)
	gain_special(_heat_gain(def,rule))
	for e in def.elements:
		gain_sigil(e - 1)
	SigilRelics.extra(self,def)
	ArtisanRunes.release(self,def,rule,ink)

## 读条读完了(任务 70): 读着条的那个技能这时才真的放出去
func _on_cast_finished(_entity: Entity, _def: AttackDef) -> void:
	if _cast_pending == null:
		return
	var def := _cast_pending
	var rank := _cast_rank
	var mix := _cast_mix
	_cast_pending = null
	_skill_goes_off(def, rank, mix, _cast_rune, _cast_ink)

# ---------------------------------------------------------------- 技能放出去的东西
## 职业重击的落地、蓄力和普通出手都在 _release 交出本次 _timed 的副本。
## 只在出手时献祭一次，按当前层剩余盾值算，不发受伤或吸收信号。平手先选物理。
func _shatter_ward(move: AttackDef) -> void:
	if shields.is_empty() or not move.skill.is_empty() or move.branch or move.returned:
		return
	var rule := stars.legend("shatter")
	if rule.is_empty():
		return
	var kind := -1
	var amount := 0
	for k: int in [CharacterDB.Shield.PHYSICAL, CharacterDB.Shield.MAGIC]:
		var layer: Dictionary = shields.get(k, {})
		var value := int(layer.get("amount", 0))
		if value > amount:
			kind = k
			amount = value
	if kind < 0:
		return
	var ratio := minf(1.0, amount * 100.0 / (max_hp * rule.cap))
	var boost := roundi(rule.percent * ratio)
	move.damage = roundi(move.damage * (100 + boost) / 100.0)
	var left := _spend_layer(kind, shields[kind])
	if left > 0:
		shield_layer_broken.emit(self, kind, left)
	else:
		shield_broken.emit(self, kind)
	ward_spent.emit(amount, boost)

## 技能和近身、远程普攻在判定出现时由 Entity._tick_attack 交到这里。
## 飞行物 / 持续区域和怪物的一样, 在基类里放(Entity._release: 飞行物挂在所在的 World 里和实体一起按纵深排序,
## 持续区域挂在那块场地的 Arena 下面画在地面上面、实体下面); 召唤物记在 _summons 里:
## 同一个技能同时最多 max 只, 超过时最早召的那只消失(见 Summon)
func _release(seg: AttackDef) -> void:
	if seg.heavy:
		if input_locked or not spend_special(seg.charge_cost):
			return
		_shatter_ward(seg)
		AxeRelics.release(self,seg)
		if seg.steady > 0:
			# 每次出手单独记下回复量；飞行途中走动不影响这一箭。
			seg = seg.duplicate()
			seg.steady = int(_special_gain.get("basic", 0)) + (seg.steady if _steady_time >= STEADY_TIME else 0)
	if seg.kind != AttackDef.Kind.SUMMON:
		super(seg)   # 飞行物 / 持续区域
		if seg.affix_echo != null:
			affix_strike.queue(self, seg.affix_echo)
			seg.affix_echo = null
		if not seg.afterwave.is_empty():
			BuildMotion.release(self, seg)
		return
	var world := get_parent()
	if world == null:
		return
	fx_released.emit(self, seg)   # 召唤物这一段: 召出来的时候放它自己配的特效 / 声音(别的段在 Entity._release 里发)
	var living := summons_of(seg.skill)
	while living.size() >= seg.summon_max:
		(living.pop_front() as Summon).expire()
	var s := Summon.call_(world, arena, self, seg)
	if s != null:
		_summons.append(s)

## 某个技能召出来的、还活着的召唤物, 按召出来的先后(到时间 / 死了 / 正在消失的不算)。顺手把 _summons 里已经没了的清掉
func summons_of(skill_id: String) -> Array[Summon]:
	var living: Array[Summon] = []
	var kept: Array[Summon] = []
	for s in _summons:
		if not is_instance_valid(s) or s.is_queued_for_deletion():
			continue
		kept.append(s)
		if s.skill == skill_id and not s.is_gone() and not s.is_dead():
			living.append(s)
	_summons = kept
	return living

func _enter_tree() -> void:
	super()   # 重新登记进 BattleSpace(见 Entity._enter_tree): 漏了这一句, 人物就不在登记表里、谁都打不着谁
	# 被挪进了别的 World(换房间 / 换街区, 见 Dungeon._place_player): 活着的召唤物跟着过来, 见 _gather_summons
	call_deferred("_gather_summons")

## 人物被挪进了别的 World 之后: 活着的召唤物跟着过来。约在那一帧的末尾跑(消息队列排在释放队列的前面):
## 那时人物的位置 / 场地都摆好了, 旧房间还没释放——旧房间一到帧末就没了, 等召唤物自己的下一帧再来不及。
## 换地点时旧地点已经移出场景树, 留在那里的召唤物跟着它一起没了(和 DNF 一样, 出了图召唤兽不在了)
func _gather_summons() -> void:
	for s in _summons:
		if not is_instance_valid(s) or s.is_queued_for_deletion() or s.is_gone() or not s.is_inside_tree():
			continue
		if s.get_parent() != get_parent():
			s._follow_master()

# ---------------------------------------------------------------- 职业
## 画面是 Spine 还是精灵图看职业(职业链上最近的一档写的, 见 JobDB.body; Entity 进场景树 / 换职业的时候问)
func _spine_spec() -> Dictionary:
	return JobDB.body(class_id)

## 换了一份骨架(Entity.set_spine): 穿在身上的装备要重新套一遍(上一副骨架上换的图 / 皮肤不带过来)
func set_spine(spec: Dictionary) -> bool:
	var was := _spine
	var now := super(spec)
	_show_still(RealmArt.find("actors", class_id))
	if now and was != _spine:
		_spine_looks = []
		_sync_spine_look()
	return now

## 受击圆的半径(圆心 = 脚底, 任务 64)按现在的职业来(任务 75): 职业链上最近的一档写了 hurt_radius 的用它, 一直没有 = 人物表的 combat.area.hurt_radius
## (JobDB.hurt_radius)。职业一换就得跟着换, 所以和特殊能力条(_sync_gauge)/ 骨架(set_spine)在同样四处同步: _ready(职业定下之后)、
## 读档(apply_save)、选基础职业(set_base_class)、转职 / 觉醒(advance_to)。别的都读 Entity.circle_radius, 不用知道职业
func _sync_hurt_radius() -> void:
	hurt_radius = JobDB.hurt_radius(class_id)

## 人物的 Spine 跟着穿在身上的装备换图 / 换皮肤(装备的 spine, 见 ItemDB 的文件头): 物品栏一变就看一下, 和上一次套上去的一样就不动。
## 骨架里没有这个槽位 / 图 / 皮肤的什么都不换(见 SpineAnim.pin / set_skin); 人物是精灵图的时候什么都不做
func _sync_spine_look() -> void:
	if _spine == null:
		return
	var looks: Array = []
	for slot in inventory.equipped:
		var stack: ItemStack = inventory.equipped[slot]
		if stack != null and stack.def != null and not stack.def.spine.is_empty():
			looks.append(stack.def.spine)
	if looks == _spine_looks:
		return
	_spine_looks = looks.duplicate(true)
	_spine.clear_looks()
	for look in looks:
		_spine.set_skin(str(look.get("skin", "")))
		_spine.pin(str(look.get("slot", "")), str(look.get("attachment", "")))

## 现在是哪一档职业(职业表里的那一份数据)。表里没有这个 id(配置改过)时按第一个基础职业算
func class_def() -> JobDef:
	var d := JobDB.def(class_id)
	return d if d != null else JobDB.def(JobDB.default_class())

## 创建角色的时候定下基础职业(选人界面上选的那种; 转职走 advance_to): 只收基础职业, 而且人物自己还得是基础职业——转过了的不能再换。
## 返回行不行; 行的话属性和特殊能力条按它重来(条清零)
func set_base_class(id: String) -> bool:
	var d := JobDB.def(id)
	var now := class_def()
	if d == null or not d.is_base() or now == null or not now.is_base():
		return false
	class_id = id
	stars.set_class(class_id)
	traits.set_class(class_id)
	kits.keep_class(id)
	loot_filter.replace_wishes(GearSearch.sanitize(loot_filter.wishes(),id,PackedStringArray()))
	skills.set_base(id)   # 这一档天生具备的技能(技能表的 granted, 任务 66 起基础职业也有)一进来就有, 原来那一档给的收回去
	set_spine(JobDB.body(class_id))   # 这一档有自己的人物的骨架时就换上
	_sync_hurt_radius()   # 这一档的受击圆(任务 75)
	if _stats_ready:
		_refresh_stats()
	_sync_gauge()
	_empty_special()
	return true

## 现在的职业名(已翻译): 人物窗口 / 选人界面用(class_name 是关键字, 所以叫这个)
func class_title() -> String:
	return I18n.t(class_def().display_name) if class_def() != null else ""

## 转职 / 觉醒: 转成 target 这一档。等级不够 / 不是当前职业的下一档 / 已经转过了, 返回原因(已翻译)、什么都不改;
## 成了: 换职业, 技能表里标了 granted 的技能天生具备(学到 1 级、不花 SP、不看等级和前置), 属性和特殊能力条按新职业重来(条清零),
## 发 class_changed。入口是任务的奖励(QuestLog.complete 里的 advance); 返回 "" = 转成了
func advance_to(target: String) -> String:
	var why := JobDB.can_advance(class_id, level, target)
	if why != "":
		return why
	var awakened := JobDB.def(target).awaken
	class_id = target
	stars.set_class(class_id)
	traits.set_class(class_id)
	skills.set_class(target)   # 它一定发 changed: 人物的能力跟着按新职业的成长重算一遍(见 _ready 里的连线)
	set_spine(JobDB.body(class_id))   # 转职 / 觉醒换了一副身板的(那一档写了 spine)在这里换骨架
	_sync_hurt_radius()   # 转职 / 觉醒换了受击圆的(那一档写了 hurt_radius, 任务 75)
	_sync_gauge()
	_empty_special()
	class_changed.emit(target, awakened)
	return ""

# ---------------------------------------------------------------- 特殊能力条
## 现在这个职业的特殊能力条(职业链上最近的一档写的那一块); null = 没有
func special_gauge() -> CharacterDB.Special:
	return JobDB.special(class_id)

## 按现在这个职业的特殊能力条设上限 / 怎么涨 / 怎么衰减(_ready 和转职的时候调)
func _sync_gauge() -> void:
	var gauge := special_gauge()
	max_special = gauge.max if gauge != null else 0.0
	_special_gain = gauge.gain if gauge != null else {}
	_special_decay_after = gauge.decay_after if gauge != null else 0.0
	_special_decay_per_second = gauge.decay_per_second if gauge != null else 0.0

## 特殊能力条清零(重生 / 换职业 / 读档): 过热 / 渴战 / 虚弱也一并退了, 不报; 魔法纹章也一并清掉。渴战 / 虚弱改过的攻速 / 移速跟着回去
func _empty_special() -> void:
	arts.clear_chain()
	var in_phase := _phase != Phase.NONE
	_overheat_left = 0.0
	_phase = Phase.NONE
	_phase_left = 0.0
	_reserved_recovery = 0.0
	_drive_strike = null
	special = 0.0
	_sigils.clear()
	if in_phase and _stats_ready:
		_refresh_stats()

## 是不是过热中(特殊能力条涨满了, 这一条配了过热的才有过热; 见 _tick_special)
func is_overheated() -> bool:
	return _overheat_left > 0.0

## 过热还剩几秒(0 = 没有过热)
func overheat_left() -> float:
	return _overheat_left

## 特殊能力条写过了之后看一眼: 涨到了上限、这一条配了过热的, 就过热(时间走完退热, 见 _tick_special)。
## 怎么到上限的都算, 也不等下一帧: 打中涨的那一下是在 BattleSpace 里结算的(人物的帧走完之后), 下一帧开头人物就能出手了
func _check_overheat() -> void:
	var gauge := special_gauge()
	if gauge != null and gauge.overheat != null and special >= gauge.max:
		_overheat_left = gauge.overheat.time
		overheated.emit(_overheat_left)

## 过热时间走完: 退热, 温度回到 cool_to(配置的不到 100, 刚退热不会再过热——条的上限就是这一块自己的 max)。衰减的计时不动: 上一次涨是过热以前的事, 照原来的规矩算
func _end_overheat() -> void:
	_overheat_left = 0.0
	special = max_special * special_gauge().overheat.cool_to / 100.0
	overheat_ended.emit()

## 这个职业有没有特殊能力
func has_special() -> bool:
	return max_special > 0.0

# ---------------------------------------------------------------- 战意: 渴战 -> 虚弱
## 现在这个职业的渴战那一块(职业链上最近的一档写的 special 里的); null = 这一条涨满了什么都不进
func _bloodthirst() -> CharacterDB.Special.Bloodthirst:
	var gauge := special_gauge()
	return gauge.bloodthirst if gauge != null else null

## 带霸体的近战技：单段用蓄力接招，多段用起手扛招。技能提示也走这个判断。
func counter_for(def: SkillDef) -> CharacterDB.Special.Counter:
	if def == null or not def.super_armor or def.type != SkillDef.Type.ATTACK or def.hits.is_empty():
		return null
	if def.hits[0].kind != AttackDef.Kind.MELEE or def.hits.back().kind != AttackDef.Kind.MELEE:
		return null
	if def.cast_time <= 0.0 and def.hits.size() < 2:
		return null
	var b := _bloodthirst()
	return b.counter if b != null else null

func _brace(attacker: Entity, hit: Hitbox) -> void:
	if attack_def == null or AxeRelics.sundown(attack_def) or not attack_def.super_armor or not has_super_armor() or input_locked or is_dead():
		return
	if hit.area or attacker.team == team or hit.def.kind not in [AttackDef.Kind.MELEE, AttackDef.Kind.SHOT]:
		return
	# 沿用背击的判定。贴身穿过怪物后，留在身后的挥击也不算正面迎击。
	if hit.is_back_attack(self):
		return
	if hit.def.kind == AttackDef.Kind.MELEE and (hit.carrier.global_position.x - global_position.x) * facing < 0.0:
		return
	if _segments.is_empty() or attack_def != _segments[0] or attack_def.skill == "":
		return
	if attack_def.cast_time > 0.0:
		if not is_casting():
			return
	elif attack_time >= attack_def.active_to:
		return
	if counter_for(SkillDB.skill(attack_def.skill)) != null:
		_counter_strike = _segments.back()

## 同一斧扫到多个目标也只结算一次。按斧刃命中时的阶段给回报，触发渴战的这一击不吸血。
func _finish_counter(hit: Hitbox) -> void:
	if hit.def != _counter_strike or attack_def != _counter_strike or input_locked or is_dead():
		return
	_counter_strike = null
	var reward := counter_for(SkillDB.skill(hit.def.skill))
	if reward == null:
		return
	var phase := _phase
	var amount := _apply_drive(reward.will, reward.extend, reward.recover)
	countered.emit(phase, amount)

## 同一次挥斧先结算同帧所有敌人，再切阶段。连续碰到新目标只结算一次。
func finish_drive(move: AttackDef) -> void:
	if move != _drive_strike or move != attack_def or input_locked or is_dead():
		return
	_drive_strike = null
	if _phase != _drive_phase:
		return
	var drive := _drive_values
	var reserve := is_bloodthirsty() and drive.has("reserve")
	var amount := 0.0
	if reserve:
		var w := _weaken()
		if w != null:
			# 同一轮渴战只留最好的那一次，不能靠刷新冷却叠到免虚弱。
			var next := minf(w.time, drive.reserve)
			amount = maxf(0.0, next - _reserved_recovery)
			_reserved_recovery += amount
	else:
		amount = _apply_drive(drive.get("will", 0.0), drive.get("extend", 0.0), drive.get("recover", 0.0))
	if amount > 0.0:
		drive_landed.emit(_drive_phase, amount, reserve)

## 迎击和主动招式走同一套上限，回报实际生效的数值。
func _apply_drive(will: float, extend: float, recover: float) -> float:
	var amount := 0.0
	match _phase:
		Phase.BLOODTHIRST:
			amount = minf(extend, _phase_total - _phase_left)
			_phase_left += amount
		Phase.WEAKENED:
			amount = minf(recover, _phase_left)
			_phase_left -= amount
			if _phase_left <= 0.0:
				_end_weakness()
		_:
			amount = minf(will, max_special - special)
			gain_special(amount)
	return amount

## 职业反击和打中破绽各自决定何时结算、发多少，共用相同的职业状态规则。
func reward_counter(rule: Dictionary, element: AttackDef.Element) -> void:
	if axe_rules() != null:
		_apply_drive(rule.will, rule.extend, rule.recover)
	elif sigil_rules() != null:
		gain_sigil(int(AttackDef.Element.LIGHT if element == AttackDef.Element.NONE else element) - 1)
	elif special_gauge() != null and special_gauge().overheat != null:
		if is_overheated():
			_overheat_left -= rule.vent
			if _overheat_left <= 0.0:
				_end_overheat()
		else:
			special = maxf(0.0, special - rule.cool)
	else:
		gain_special(rule.aim)

## 职业表里的虚弱配置。
func _weaken() -> CharacterDB.Special.Weaken:
	var b := _bloodthirst()
	return b.weaken if b != null else null

## 是不是渴战中(战意涨满了之后的强化, 见 _check_bloodthirst)
func is_bloodthirsty() -> bool:
	return _phase == Phase.BLOODTHIRST

## 是不是虚弱中(渴战之后的那一段)
func is_weakened() -> bool:
	return _phase == Phase.WEAKENED

## 渴战还剩几秒(0 = 现在不渴战)
func bloodthirst_left() -> float:
	return _phase_left if _phase == Phase.BLOODTHIRST else 0.0

## 虚弱还剩几秒 / 一共几秒(不在虚弱里都是 0): 底部那条在虚弱里画的是"还剩多久"
func weakened_left() -> float:
	return _phase_left if _phase == Phase.WEAKENED else 0.0

func weakened_total() -> float:
	return _phase_total if _phase == Phase.WEAKENED else 0.0

## 现在打中一下回百分之几的 HP(吸血): 只有渴战中有, 别的时候是 0
func lifesteal() -> float:
	if AxeRelics.suppresses(self):
		return 0.0
	var b := _bloodthirst()
	return b.lifesteal if _phase == Phase.BLOODTHIRST and b != null else 0.0

## 特殊能力条写过了之后看一眼: 涨到了上限、这一条配了渴战的, 就进渴战(时间走完进虚弱 / 回正常, 见 _tick_special)。
## 怎么到上限的都算, 也不等下一帧(同过热): 把条打满的那一刀是在 BattleSpace 里结算的, 下一刀打中的时候就已经是渴战的伤害了。
## 已经在渴战 / 虚弱里的不会被再触发一次: 那两段里战意不涨(gain_special)、只会往下走, 退出去的时候条先归 0
func _check_bloodthirst() -> void:
	var b := _bloodthirst()
	if b == null or special < max_special:
		return
	_phase = Phase.BLOODTHIRST
	_phase_left = b.time
	_phase_total = b.time
	bloodthirst_started.emit(_phase_left)
	if _stats_ready:
		_refresh_stats()

## 渴战时间走完: 战意归 0(用光了); 配了虚弱的进虚弱(发 weakened), 没配的回正常。能力重算一遍: 攻速 / 移速跟着变
func _end_bloodthirst() -> void:
	special = 0.0
	var w := _weaken()
	var duration := w.time - _reserved_recovery if w != null else 0.0
	_reserved_recovery = 0.0
	if duration > 0.0:
		_phase = Phase.WEAKENED
		_phase_left = duration
		_phase_total = duration
		weakened.emit(_phase_left)
	else:
		_phase = Phase.NONE
		_phase_left = 0.0
	_refresh_stats()

## 虚弱时间走完: 回正常(发 weakness_ended), 攻速 / 移速回去。战意本来就是 0, 从头攒
func _end_weakness() -> void:
	_phase = Phase.NONE
	_phase_left = 0.0
	weakness_ended.emit()
	_refresh_stats()

## 渴战中的吸血: 自己打中一下回目标实际掉的 HP 的 lifesteal%(四舍五入), 不超过 HP 上限; 回了才发 lifestealed(飘字用)。
## 排在涨战意之前(见 _on_hit_landed): 把条打满的那一下自己不吸——它的伤害也没被渴战放大, 两样都按打中之前的状态算
func _drink(damage: int) -> void:
	var pct := lifesteal()
	if pct <= 0.0 or damage <= 0 or is_dead():
		return
	var healed := int(recover(roundi(float(damage) * pct / 100.0)).get("hp",0))
	if healed > 0:
		lifestealed.emit(healed)

## 这个角色现在是不是霸体: 出着带霸体的技能(Entity 那边算), 或者身上挂着带霸体的增益(配置里的 armor)。
## 读条的技能写了 cast_armor: false(读条期间不霸体, 任务 70)的, 增益给的霸体也罩不住它——和怪物那边一个规矩, 读条期间霸不霸体由这一招说了算
func has_super_armor() -> bool:
	if is_casting() and attack_def != null and attack_def.cast_armor == 0:
		return false
	if super():
		return true
	for b in _buffs.values():
		if b["armor"]:
			return true
	return false

## 身上的减益变了(上了 / 到点了): 重新算能力(减益的属性减成并进 stat_bonuses, 见 _refresh_stats)
func _on_debuffs_changed() -> void:
	if _stats_ready:
		_refresh_stats()

## 特殊能力条填了几成: 0.0 ~ 1.0; 没有特殊能力的角色是 0
func special_ratio() -> float:
	return clampf(special / max_special, 0.0, 1.0) if has_special() else 0.0

## 特殊能力条涨 amount(夹到上限里), 从此重新开始算衰减的时间。没有特殊能力 / amount <= 0 / 过热中 / 渴战或虚弱中的时候什么都不做
## (过热中温度停在满的; 渴战 / 虚弱里战意不涨——虚弱里砍几下又能立刻进渴战的话, 虚弱就成了摆设)
func gain_special(amount: float) -> void:
	if not has_special() or amount <= 0.0 or _overheat_left > 0.0 or _phase != Phase.NONE:
		return
	special = clampf(special + amount, 0.0, max_special)
	_special_gained_at = _now()

## 用掉 amount 点特殊能力。不够就什么都不改、返回 false(所以放技能以前要先查够不够, 不然得报原因)
func spend_special(amount: float) -> bool:
	if amount <= 0.0:
		return true
	if not has_special() or special < amount:
		return false
	special -= amount
	resource_paid.emit(0, 0, amount, 0)
	return true

## 主动结束过热或渴战会直接改写条值，按实际扣除的点数入账，装备或符文补回的部分另算。
func _report_drain(before: float) -> void:
	if special < before:
		resource_paid.emit(0, 0, before - special, 0)

## 特殊能力条随时间走: 配了 per_second 的每秒涨; 太久没涨过就往下掉(配了 decay 才掉)。死了不动。
## 过热中不涨不落(温度停在满的), 只走时间, 走完退热(见 _end_overheat)。渴战 / 虚弱里也一样只走时间, 战意不动, 走完进下一段 / 回正常
func _tick_special(delta: float) -> void:
	if not has_special() or is_dead():
		return
	if _overheat_left > 0.0:
		_overheat_left -= delta
		if _overheat_left <= 0.0:
			_end_overheat()
		return
	if _phase != Phase.NONE:
		_phase_left -= delta
		if _phase_left <= 0.0:
			if _phase == Phase.BLOODTHIRST:
				_end_bloodthirst()
			else:
				_end_weakness()
		return
	if float(_special_gain.get("per_second", 0.0)) > 0.0:
		gain_special(float(_special_gain["per_second"]) * delta)
		if _overheat_left > 0.0 or _phase != Phase.NONE:
			return   # 这一下满了、过热了 / 进渴战了: 条停在满的, 下面的衰减不再跑
	if _special_decay_per_second > 0.0 and _since(_special_gained_at) >= _special_decay_after:
		special = maxf(special - _special_decay_per_second * delta, 0.0)

## 命中结算完(BattleSpace 发的): 打中一下涨 hit, 这一下把怪打死再涨 kill; 被打中一下涨 hurt。
## 打中的是普通攻击(地面连击 / 空中攻击 / 跑攻: 判定段不是技能的)再涨 basic——战意靠这个; 技能打中的只涨 hit 那些原有的项。
## 渴战中先吸血(见 _drink): 把条打满的那一下自己不吸。
## 也是装备磨损的时候(和 DNF 一样): 自己打中一下(召唤物打中的不算)武器磨, 自己被打中一下防具磨(见 Inventory.wear);
## 没有特殊能力条的人物照样磨
func _on_hit_landed(attacker: Entity, target: Entity, hitbox: Hitbox, damage: int) -> void:
	if attacker == self:
		if hitbox.def.returned or hitbox.def.affix_hit:
			return
		flow.contact(self, target, hitbox.def, damage)
		aerial.contact(self, target, hitbox.def, damage)
		reversal.landed(self, target, hitbox, damage)
		if arena == null or not arena.training:
			inventory.wear("attack")
		necklace.landed(self, target, hitbox.def, damage)
		# 肩撞贴着人起手时刹住，不穿到身后。远处碰到的目标仍会被推着往前。
		if attack_def == hitbox.def and attack_def.kind == AttackDef.Kind.MELEE and attack_def.follow and not attack_def.gear_cast.get("rush", false):
			if (target.global_position.x - global_position.x) * facing < attack_def.box.end.x:
				_lunging = false
		_drink(damage)
		if _counter_strike != null and damage > 0 and target.team != team:
			_finish_counter(hitbox)
	elif target == self:
		if arena == null or not arena.training:
			inventory.wear("hit")
		if damage > 0:
			_brace(attacker, hitbox)
	if not has_special():
		return
	if attacker == self:
		if damage > 0:
			AxeRelics.landed(self,hitbox)
		gain_special(float(_special_gain.get("hit", 0.0)))
		if hitbox.def.skill == "" and not hitbox.def.riposte and hitbox.landed_count <= 1:
			if not hitbox.def.heavy:
				gain_special(float(_special_gain.get("basic", 0.0)))
			elif hitbox.def.steady > 0:
				gain_special(hitbox.def.steady)
		if target != self and target.is_dead():
			gain_special(float(_special_gain.get("kill", 0.0)))
	elif target == self:
		gain_special(float(_special_gain.get("hurt", 0.0)))

## 持续伤害掉了一跳(BattleSpace 发的): 自己上的持续伤害把怪打死的时候涨 kill(和打中一下打死的一样)。
## 一跳本身不算"打中"(不涨 hit), 挨的持续伤害也不算"被打中"(不涨 hurt)
func _on_ailment_ticked(target: Entity, _kind: String, source: Entity, _damage: int) -> void:
	if not has_special() or source != self or target == self or not target.is_dead():
		return
	gain_special(float(_special_gain.get("kill", 0.0)))

## 首领装备联动沿用各职业的资源上限。战意走现有阶段规则，蒸汽师向高温档靠拢，
## 女巫优先补接招的第一种元素，满纹章或无属性时回蓝。
func link_reward(move: AttackDef) -> String:
	var spec := GearLinkDB.rule("resources")
	if spec.is_empty() or is_dead():
		return ""
	if axe_rules() != null:
		var before := _phase
		var gained := _apply_drive(spec.will, spec.extend, spec.recover)
		if gained <= 0:
			return ""
		if before == Phase.BLOODTHIRST:
			return I18n.f("Bloodthirst +%s s", [I18n.num(gained, 1)])
		if before == Phase.WEAKENED:
			return I18n.f("Weakness -%s s", [I18n.num(gained, 1)])
		return I18n.f("Will +%s", [I18n.num(gained)])
	if sigil_rules() != null:
		if not move.elements.is_empty() and move.elements[0] != AttackDef.Element.NONE and sigil_rules().room_for(sigil_count()):
			gain_sigil(move.elements[0] - 1)
			return I18n.t("Sigil +1")
		var mana := minf(max_mp - mp, ceilf(max_mp * spec.mana / 100.0))
		if mana > 0:
			mp += mana
			return I18n.f("MP +%s", [I18n.num(mana)])
		return ""
	var start := special
	var gauge := special_gauge()
	if gauge != null and gauge.overheat != null:
		if move.discharge:
			return ""
		if is_overheated():
			var extra := minf(spec.extend, gauge.overheat.time - _overheat_left)
			if extra > 0:
				_overheat_left += extra
				return I18n.f("Overheat +%s s", [I18n.num(extra, 1)])
		elif start < spec.steady:
			gain_special(minf(spec.heat, spec.steady - start))
			return I18n.f("Heat +%s", [I18n.num(special - start)])
		elif start > spec.steady:
			spend_special(minf(spec.heat, start - spec.steady))
			return I18n.f("Heat -%s", [I18n.num(start - special)])
	elif JobDB.owns(class_id, "archer"):
		gain_special(spec.aim)
		if special > start:
			return I18n.f("Aim +%s", [I18n.num(special - start)])
	return ""

# ---------------------------------------------------------------- 魔法纹章
## 现在这个职业的魔法纹章规则(职业链上最近的一档写的那一块, 见 JobDB.Sigils); null = 这个职业没有魔法纹章
func sigil_rules() -> JobDB.Sigils:
	return JobDB.sigils(class_id)

## 身上现在有几枚魔法纹章
func sigil_count() -> int:
	return _sigils.size()

## 强力法术至少要几枚魔法纹章才放得出(职业表的 burst_min)。这个职业没有魔法纹章规则的时候是 1: 一枚也攒不到(这种职业看不到、学不了强力法术, 见 SkillDef.open_to; 这里只是给个能用的数)
## 无参数取职业表下限，留档珠宝的取用上限不受引爆影响。
func burst_need(def: SkillDef = null) -> int:
	if def != null:
		return ArtisanRunes.need(self,skills.rune_rule(def))
	var rules := sigil_rules()
	return rules.burst_min if rules != null else 1

## 强力法术现在放不放得出: 身上的魔法纹章够不够 burst_need
func burst_ready(def: SkillDef = null) -> bool:
	return _sigils.size() >= burst_need(def)

## 放出了一个带属性的技能: 得一枚这种属性的魔法纹章(element 是 ItemDB.ELEMENTS 的下标), 存在 time 秒(见 _tick_sigils)。
## 没有魔法纹章规则的职业 / 攒满了上限的什么都不得
func gain_sigil(element: int) -> void:
	var rules := sigil_rules()
	if rules == null or not rules.room_for(_sigils.size()):
		return
	_sigils.append({"element": element, "left": rules.time, "total": rules.time})

## 取下一枚将被单枚法术消耗的属性，空栏返回无属性。只读，不刷新计时。
func oldest_sigil() -> AttackDef.Element:
	return AttackDef.Element.NONE if _sigils.is_empty() else (int(_sigils[0].element) + 1) as AttackDef.Element

## 镜墨套装只改变单枚消费方向，不重排队列，也不改其余纹章的计时。
func _draw_index(def: SkillDef) -> int:
	return _sigils.size() - 1 if arts.value(def.id, "newest") > 0 else 0

func draw_sigil(def: SkillDef) -> AttackDef.Element:
	if _sigils.is_empty():
		return AttackDef.Element.NONE
	return (int(_sigils[_draw_index(def)].element) + 1) as AttackDef.Element

## 按本次爆发规则取走纹章(放强力法术, 见 _cast_skill)。返回拿走的组合: {属性 id(ItemDB.ELEMENTS): 几枚}, 只有用了的那几种
func _take_sigils() -> Dictionary:
	var mix := sigil_mix()
	var taken := SigilRelics.keep(self)
	_sigils = _sigils.slice(taken)
	if taken > 0:
		resource_paid.emit(0, 0, 0.0, taken)
	return mix

## 预览只统计还留在书中的纹章，不扣资源，不改剩余时间。
func sigil_mix() -> Dictionary:
	var mix := {}
	if _sigils.is_empty():
		return mix
	for i in SigilRelics.keep(self):
		var s := _sigils[i]
		var id := str(ItemDB.ELEMENTS[int(s["element"])])
		mix[id] = int(mix.get(id, 0)) + 1
	return mix

## 身上的魔法纹章给界面画(物品栏上方那一排, 同 Entity.statuses 的样子, 多一项 element), 按得的先后
func sigils() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in _sigils:
		var e := int(s["element"])
		out.append({"element": e, "name": ItemDB.ELEMENT_NAMES[e], "color": ItemDB.ELEMENT_COLORS[e], "left": float(s["left"]), "total": float(s["total"]), "control": false})
	return out

## 魔法纹章的时间往下走: 每一枚各走各的钟, 到点的去掉。死了不走(和特殊能力条一样, 见 _tick_special; 复活的时候清掉)
func _tick_sigils(delta: float) -> void:
	if is_dead():
		return
	var kept: Array[Dictionary] = []
	for s in _sigils:
		s["left"] = float(s["left"]) - delta
		if float(s["left"]) > 0.0:
			kept.append(s)
	_sigils = kept

## 这个技能现在要多少 MP: 技能自己写的消耗(按人物的技能等级), 身上每有一枚魔法纹章再多 cost_per%(见 JobDB.Sigils.mp_cost)。
## 强力法术(它把纹章全消耗掉)和没有魔法纹章规则的职业就是技能自己写的
## 增幅在装备、职业减耗之后向上取整，血契再将这个价格换成生命。预览可指定候选。
func mana_price(def: SkillDef, rune_override := "@") -> int:
	var base := float(int(def.mp.at(maxi(1,skills.rank(def.id)))))
	var rules := sigil_rules()
	var cost := int(base) if def.bursts_sigils or rules == null else rules.mp_cost(base, _sigils.size())
	var amount := SigilRelics.price(self,def,maxi(0, cost - arts.value(def.id, "mana")))
	var rune := skills.rune_for(def.id) if rune_override == "@" else rune_override
	return ceili(amount*float(RuneDB.rule(rune).get("mana",100))/100.0) if not rune.is_empty() else amount


## 血契用的是装备减耗、纹章加费后的价格。职业资源仍另付，指令只返还实际支出的 MP。
func _paid_in_blood(id: String) -> bool:
	return not stars.rule("blood").is_empty() and not stars.form_for(id).is_empty()

func mp_cost(def: SkillDef, rune_override := "@") -> int:
	return 0 if _paid_in_blood(def.id) else mana_price(def,rune_override)

func hp_cost(def: SkillDef, rune_override := "@") -> int:
	var blood := ceili(mana_price(def,rune_override)*stars.rule("blood").percent/100.0) if _paid_in_blood(def.id) else 0
	return blood + PactAffixes.life(stat_bonuses,def,max_hp)

func can_pay(def: SkillDef) -> bool:
	return hp > hp_cost(def) and mp >= float(mp_cost(def))

## 直接治疗先补血，剩余量转为限时物理盾。返回实际收益，满盾时不白白消耗药品或装备冷却。
## 不从被动再生、复活或训练重置生成护盾。已有常驻、增益、次数盾时保留原盾。
func recover(amount: int) -> Dictionary:
	var result := {}
	if amount <= 0 or is_dead():
		return result
	var restored := restore_hp(amount)
	if restored > 0:
		result.hp = restored
	var rule := stars.rule("ward")
	if amount <= restored or rule.is_empty():
		return result
	var kind := CharacterDB.Shield.MAGIC if rule.has("magic") else CharacterDB.Shield.PHYSICAL
	var shield: Dictionary = shields.get(kind,{})
	if not shield.is_empty() and not shield.has("overflow"):
		return result
	var before := int(shield.get("amount",0))
	var extra := mini(floori(max_hp*rule.cap/100.0)-before, floori((amount-restored)*rule.percent/100.0))
	if extra > 0:
		gain_shield(kind,rule.seconds,before+extra)
		shields[kind].overflow = true
		result.ward = extra
		star_guarded.emit(extra)
	return result

## 常规盾接管时整份清除露华，防止把限时余量并入常驻装备或多层护盾。
func gain_shield(kind: int, seconds: float, amount := -1.0, hits := -1, layers := 1) -> void:
	if shields.get(kind,{}).has("overflow") and (hits > 0 or amount < 0 or roundi(amount) > 0):
		shields.erase(kind)
	super(kind,seconds,amount,hits,layers)

func _trim_ward() -> void:
	var rule := stars.rule("ward")
	var accepts := CharacterDB.Shield.MAGIC if rule.has("magic") else CharacterDB.Shield.PHYSICAL
	var cap := floori(max_hp*float(rule.get("cap",0))/100.0)
	for kind in [CharacterDB.Shield.PHYSICAL,CharacterDB.Shield.MAGIC]:
		var ward: Dictionary = shields.get(kind,{})
		if not ward.has("overflow"):
			continue
		if cap <= 0 or kind != accepts:
			shields.erase(kind)
		else:
			ward.amount = mini(ward.amount,cap)
			ward.amount_total = mini(ward.amount_total,cap)

## 给自己上 rank 级的这个增益(同一个增益再放一次 = 刷新时间)。返回回了多少 HP。
## 增益带护盾的(配置里的 shield)一并挂上, 持续 = 增益的时间、每一层的上限和层数按这一级算(被吃掉过的再放一次补回满的, 见 Entity.gain_shield_spec)
func _apply_buff(def: SkillDef, rank: int) -> int:
	var b := SkillDB.buff(def, rank)
	var restored := 0
	if float(b["heal"]) > 0.0:
		restored = int(recover(roundi(float(b["heal"]) * max_hp / 100.0)).get("hp",0))
	# 有属性加成的才挂着计时(到时间消失); 只回血的放完就完了
	if float(b["time"]) > 0.0:
		_buffs[def.id] = {
			"left": float(b["time"]), "total": float(b["time"]), "stats": b["stats"],
			"icon": def.icon, "name": def.display_name, "armor": def.super_armor, "shield": def.shields, "rank": rank,
			"elements": b.get("elements", []),   # 属性攻击(任务 82)
		}
		for s in def.shields:
			gain_shield_spec(s, float(b["time"]), rank)
	_refresh_stats()
	return restored

## 增益的剩余时间往下走, 到点的去掉
func _tick_buffs(delta: float) -> void:
	var expired := false
	for id in _buffs:
		_buffs[id]["left"] = float(_buffs[id]["left"]) - delta
		if float(_buffs[id]["left"]) <= 0.0:
			expired = true
	if not expired:
		return
	# 到点的增益里带着护盾的(任务 81): 增益没了它挂的那一份跟着没, 身上同一种的护盾重摆(见 _buffs_gone)——先把种类记下来, 增益删了就查不到了
	var gone: Array = []
	for id in _buffs:
		if float(_buffs[id]["left"]) > 0.0:
			continue
		for s: CharacterDB.ShieldSpec in _buffs[id].get("shield", []):
			if not gone.has(s.kind):
				gone.append(s.kind)
	for id in _buffs.keys():
		if float(_buffs[id]["left"]) <= 0.0:
			_buffs.erase(id)
	for kind in gone:
		_buffs_gone(kind)
	_refresh_stats()

## 生效中的增益: 技能 id -> {"left": 还剩几秒, "total": 一共几秒, "stats", "icon", "name"}
func buffs() -> Dictionary:
	return _buffs

# ---------------------------------------------------------------- 普通攻击连击 / 指令
## 每帧开头: 记下刚按下的输入(指令用: 方向键和能当指令步骤的按键——攻击 / 跳跃 / 重击 / 技能栏的键)、攻击键(连击的缓冲)和普攻的一段里按下的能接技能的键(强制取消的缓冲)。
## 锁输入 / 死了的时候什么都不记, 缓冲着的也扔掉
func _queue_inputs() -> void:
	# 上一帧的战斗结算可能中断了动作。先丢掉失效的接技，避免受击恢复后自行出招。
	if _link_slot >= 0 and not link_queued(_queued_skill):
		_queued_skill = null
		_link_slot = -1
	if input_locked or is_dead():
		_attack_queued = false
		_queued_skill = null
		_heavy_queued = false
		_pending = {}
		return
	var t := _now()
	# 窗口按相邻两次按键算。第三下落在 0.3 秒以外，只要每一拍都跟上就能接。
	if not _presses.is_empty() and _since(float(_presses.back()["time"])) > SkillDB.command_window():
		_presses.clear()
	var before := _presses.size()
	for action in DIR_ACTIONS:
		if Input.is_action_just_pressed(action):
			_presses.append({"step": action, "time": t})
	for i in SkillBook.SLOT_COUNT:
		if Input.is_action_just_pressed("skill_%d" % (i + 1)):
			_presses.append({"step": "skill_%d" % (i + 1), "time": t})
	for key in SkillDB.COMMAND_KEYS:
		if Input.is_action_just_pressed(key):
			_presses.append({"step": key, "time": t})
	if _presses.size() != before:
		# 这一阵有新按下的: 之前等着的那个不等了——接着按的键在下面 / _use_button 里重新对指令, 点一下方向的到时间也不要了(见 _use_pending_command)
		_pending = {}
	# 连续输入只保留最长指令所需的按键。
	while _presses.size() > SkillDB.MAX_COMMAND_SEQUENCE:
		_presses.pop_front()
	if aerial.active(self):
		aerial.collect(self)
		return
	if state == State.ATTACK:
		# 技能接技只看技能栏按键。跳跃、重击和普攻沿用原来的普攻取消路径。
		for i in SkillBook.SLOT_COUNT:
			if Input.is_action_just_pressed("skill_%d" % (i + 1)):
				_queue_skill("skill_%d" % (i + 1), i)
		if Input.is_action_just_pressed("jump"):
			flow.request(self, "jump")
	if can_pursue() and Input.is_action_just_pressed("heavy_attack"):
		_queued_skill = null
		_link_slot = -1
		_attack_queued = false
		_heavy_queued = true
	if _in_basic_step():
		if Input.is_action_just_pressed("jump"):
			_queue_skill("jump")
		if Input.is_action_just_pressed("heavy_attack"):
			if not _queue_skill("heavy_attack") and _can_heavy():
				if _style.finisher != null and _combo_step == 0 and _attack_queued:
					_third_button = "heavy_attack"
					return
				_attack_queued = false
				_queued_skill = null
				_heavy_queued = true
	if Input.is_action_just_pressed("attack"):
		if flow.request(self, "attack"):
			return
		# 普攻 / 跑攻的一段里, 攻击键对上了学了强制的技能的指令 -> 缓冲那个技能; 不然(一直是这样)缓冲成接着打
		if not (_in_basic_step() and _queue_skill("attack")):
			if _style != null and _in_basic_step() and _combo_step == 0 and _attack_queued:
				_third_button = "attack"
			_attack_queued = true
			_queued_skill = null
			_heavy_queued = false

## 现在是不是一段基本攻击还在播: 地面连击的一段, 或者跑攻(技能的动作、空中攻击不算): 这一段里缓冲的按键到了 cancel_from 才接
func _in_basic_step() -> bool:
	return state == State.ATTACK and (_combo_step >= 0 or _dash_hit)

## 起手技随基础职业，换栏不丢失，其他职业学同一技能不获益。
func can_chain_starter(def: SkillDef) -> bool:
	return _starter_move != "" and def.id == _starter_move

## 空中重击着地后能接自带强制的地面攻击。快落时可提前选招，震地判定结束前不扣费、不截断。
func follows_plunge(def: SkillDef) -> bool:
	return _style != null and _style.air_heavy != null and def.free_cancel and def.type == SkillDef.Type.ATTACK and def.air != SkillDef.AIR_ONLY

## 使用攻速 / 施放速度调整后的取消点和攻击时钟，不含读条与顿帧。
func _link_ready(def: SkillDef) -> bool:
	if def == null or state != State.ATTACK or attack_def == null:
		return false
	if input_locked or is_disabled() or is_casting() or def.air == SkillDef.AIR_ONLY:
		return false
	if attack_def.plunge:
		return arena == _plunge_arena and follows_plunge(def) and skills.is_learned(def.id) and _is_ready(def)
	if is_airborne() or attack_def.skill == "" or attack_time + LINK_WINDOW < attack_def.cancel_from:
		return false
	var source := SkillDB.skill(attack_def.skill)
	return source != null and (def.id in source.links or arts.can_link(attack_def, def.id, self)) and skills.is_learned(source.id) and skills.is_learned(def.id) and _is_ready(def)

## 快捷栏的接技提示。指令可放栏外技能，按键放的则始终核对原栏位。
func can_link(def: SkillDef) -> bool:
	return (_link_ready(def) or flow.offers(self, def)) and skills.slot_of(def.id) >= 0

func link_queued(def: SkillDef) -> bool:
	if flow.queued(self, def):
		return true
	if _link_slot < 0 or _queued_skill != def or not _link_ready(def):
		return false
	if _queued_by_command:
		return Settings.option("commands") and not skills.is_locked(def.id)
	return skills.slot_skill(_link_slot) == def.id

## 这个技能能不能从普攻 / 跑攻的一段里强制接出来: 学了它的强制, 或者它自己写了 cancel(不用学强制, 任务 66: 收招用的指令)
func _can_cancel_into(def: SkillDef) -> bool:
	return can_chain_starter(def) or skills.is_forced(def.id) or def.free_cancel

## 攻击中按下了按键 button(技能栏第 slot 格 / jump / heavy_attack / attack): 先看它对不对得上一条指令, 再看技能栏那一格。
## 是能取消普攻的技能(学了强制 / 自己写了 cancel)、现在又放得出来(冷却好了、MP 和特殊能力够)就缓冲它, 替换掉之前缓冲的按键(最近的按下优先)。
## 对上了指令的记下来: 放出来的时候算指令放的(回 MP, 见 _cast_skill)。重复末键不会用短指令覆盖长指令。
## 重击键对上了一半(还是更长的指令的开头)的先等一步(见 _pending), 不缓冲。
## 返回有没有缓冲 / 在等; 没有的话这个键照它原本的功能来
func _queue_skill(button: String, slot := -1) -> bool:
	_pending = {}   # 后按的顶掉先按的
	var def := _command_skill(button)
	var by_command := def != null
	if def == null and slot >= 0:
		var id := skills.slot_skill(slot)
		def = SkillDB.skill(id) if id != "" and skills.is_learned(id) else null
	# 顿帧中多点一下相同的收尾键，已完整输入的长指令优先于较短指令。
	if by_command and _queued_skill != null and _queued_by_command and button == _queued_skill.command_key:
		if def.command_steps.size() < _queued_skill.command_steps.size():
			return true
	if def != null and _command_waits(button, def):
		_pending = {"def": def, "time": _now()}
		_attack_queued = false
		return true
	if _in_basic_step():
		if def == null or not _can_cancel_into(def) or not _is_ready(def):
			return false
	elif slot < 0 or not _link_ready(def):
		return slot >= 0 and not by_command and flow.request(self, button, slot, def)
	else:
		_link_slot = slot
	flow.discard()
	_attack_queued = false
	_heavy_queued = false
	_queued_skill = def
	_queued_by_command = by_command
	return true

## 接技预按和快捷栏共用职业门槛，消耗要等实际出手时再验一次。
func class_ready(def: SkillDef) -> bool:
	return SteamRelics.available(self,def) and (not def.spend_sigil or not _sigils.is_empty()) and (not def.bursts_sigils or burst_ready(def))

## 这个技能现在放得出来吗, 只看冷却 / 过热 / 强力法术的纹章够不够 / MP(按身上的魔法纹章加过价) / 特殊能力(人物此刻的状态不算)
func _is_ready(def: SkillDef) -> bool:
	if skills.cooldown_left(def.id) > 0.0 or not class_ready(def):
		return false
	var rank := skills.rank(def.id)
	return can_pay(def) and special >= float(special_cost_for(def,rank))

## 每帧走完之后用掉缓冲着的按键。普攻的一段里接下一段 / 强制接技能都要等这一段到了 cancel_from(顿帧里攻击计时不走, 缓冲留着)。
## 离开攻击状态之后: 缓冲的技能马上放出来(这一段先播完了); 缓冲的攻击键看连击还在不在——
## 受击 / 倒地 / 死亡的时候连击归零(哪怕是两段之间被打中, 硬直 / 倒地里按的攻击键也不留给恢复之后)。
## 按现在的状态查, 不在状态切换的当时处理: 怪物打中人物是在 BattleSpace 里结算的(同一帧、人物自己的帧之后), 那一刻人物收不到通知
func _use_queued() -> void:
	if _heavy_queued:
		if (_in_basic_step() or can_pursue()) and (hitstop > 0.0 or attack_time < attack_def.cancel_from):
			return
		_heavy_queued = false
		if _in_basic_step() or can_pursue() or state in [State.IDLE, State.MOVE]:
			_start_heavy()
		return
	if _queued_skill != null:
		var skill := _queued_skill
		var by_command := _queued_by_command
		if state == State.ATTACK and (hitstop > 0.0 or attack_time < attack_def.cancel_from):
			return
		_queued_skill = null
		_link_slot = -1
		if not is_disabled() and not is_dead() and not input_locked:
			var source := attack_def.skill if state == State.ATTACK else ""
			var saved := maxf(0.0, attack_def.duration - attack_time) if not source.is_empty() else 0.0
			if _cast_skill(skill, state == State.ATTACK, by_command) and not source.is_empty():
				flow.resolved.emit(source, "skill/" + skill.id, saved, "link")
		return
	if _attack_queued:
		if state == State.ATTACK:
			_tick_combo()
		elif input_locked or _combo_step < 0:
			# 用不掉了。连击的一段正好在这一帧播完的那种留到下一帧, 接着打下一段
			_attack_queued = false

## 每帧走完之后看一眼连击。一段播完了: 记下时刻, 接下来 combo_hold 秒之内再按攻击键接着打下一段;
## 受击 / 倒地 / 死亡的时候连击归零(哪怕是两段之间被打中, 硬直 / 倒地里按的攻击键也不留给恢复之后)。
## 按现在的状态查, 不在状态切换的当时处理: 怪物打中人物是在 BattleSpace 里结算的(同一帧、人物自己的帧之后), 那一刻人物收不到通知
func _attack_over() -> void:
	if attack_def == null:
		_counter_strike = null
		_drive_strike = null
		_axe_tap = null
		_axe_blow = null
		_axe_link = null
		_break_from = null
	if not _in_basic_step() or not _attack_queued or _queued_skill != null:
		_third_button = ""
	if is_disabled() or is_dead():
		_combo_step = -1
		_combo_live = false
		_pending = {}   # 动不了手了, 等着的指令不等了
	elif _combo_live and state != State.ATTACK:
		_combo_live = false
		_combo_ended_at = _now()
	if _dash_hit and state != State.ATTACK:
		_dash_hit = false   # 跑攻打完了

## 攻击动作里缓冲了一下攻击键。是地面连击的一段、后面还有段: 到了 cancel_from 就接着打下一段;
## 是跑攻: 到了 cancel_from 从连击的第一段打起(跑攻不接第二、三段);
## 别的攻击(技能、空中攻击、连击的最后一段)不放行, 缓冲扔掉(技能放完人物不该自己接着砍一下)
func _tick_combo() -> void:
	if hitstop > 0.0:
		return   # 顿帧里攻击计时不走, 缓冲留着
	if _dash_hit:
		if attack_time >= attack_def.cancel_from:
			_attack_queued = false
			_start_step(0)
		return
	if _combo_step < 0 or _combo_step + 1 >= basic_combo.size():
		_attack_queued = false
		return
	if attack_time < attack_def.cancel_from:
		return
	_attack_queued = false
	_start_step(_combo_step + 1)
	_attack_queued = _third_button == "attack"
	_heavy_queued = _third_button == "heavy_attack"
	_third_button = ""

## 按了攻击键(不是指令): 冲刺中打跑攻, 地面上打连击, 空中砍一下(空中攻击 / 跑攻都不算连击)。
## 上一次是连击的一段、它播完不到 combo_hold 秒、后面还有段: 接着打下一段; 不然从第一段打起
func _basic_attack() -> void:
	_dash_hit = false
	if is_airborne():
		_combo_step = -1
		aerial.start_basic(self)
		return
	if is_dashing() and dash_attack != null:
		# 跑攻(和 DNF 一样): 冲刺中按攻击键。连击归零; 冲刺到这一下为止(攻击状态里没有冲刺, 见 _physics_process)
		_face_input()
		_combo_step = -1
		_combo_live = false
		_dash_hit = true
		start_attack(dash_attack)
		return
	var step := 0
	if _combo_step >= 0 and _combo_step + 1 < basic_combo.size() and _since(_combo_ended_at) <= SkillDB.combo_hold():
		step = _combo_step + 1
	_start_step(step)

## 打地面连击的第 step 段。接在上一段后面时上一段还没播完(Entity.start_attack 在攻击状态里不放行), 走 chain_attack
## (动画从头播也在那边)
func _start_step(step: int) -> void:
	_face_input()
	_combo_step = step
	_combo_live = true
	_dash_hit = false
	# 飞行物可能在下一次出手之后才打中；每一发独用一次反应记录，不能写回普攻模板。
	var move := basic_combo[step]
	if not arts.ailments.active.is_empty():
		move = move.duplicate()
		arts.ailments.prepare_basic(move, step == basic_combo.size() - 1)
	if state == State.ATTACK:
		chain_attack(move)
	else:
		start_attack(move)

func axe_rules() -> SkillDB.Axe:
	return _style.axe if _style != null else null

## 削韧技能的末段命中可以接蓄力。破韧时可预按普通重击，仍走每名目标自己的距离与标记。
func note_poise_hit(move: AttackDef, broken: bool) -> void:
	if attack_def != move or _next_segment < _segments.size():
		return
	if broken or move.skill != "":
		_axe_link = move
	if broken:
		_break_from = move

func can_pursue() -> bool:
	return _axe_link != null and attack_def == _axe_link and state == State.ATTACK and not is_airborne() and not input_locked and not is_disabled()

## -1 表示没有蓄力，满蓄等待松手时固定在 1。
func axe_charge() -> float:
	if _axe_tap == null or (attack_def != _axe_tap and attack_def != _axe_blow) or input_locked:
		return -1.0
	return clampf(attack_time / _axe_blow.active_from, 0.0, 1.0)

func _can_heavy() -> bool:
	if _style == null or is_overheated() or input_locked:
		return false
	return aerial.can_dive(self) if is_airborne() else _style.heavy != null

## 重击走原有出手、打断与判定。第二段后的专属收招也受连击保留时间限制。
func _start_heavy() -> void:
	var pursuit := can_pursue()
	if not _can_heavy() or (state == State.ATTACK and not _in_basic_step() and not pursuit and not aerial.ready(self)):
		return
	var execute := pursuit and attack_def == _break_from
	var move := _style.heavy
	_axe_link = null
	_axe_tap = null
	_axe_blow = null
	_break_from = null
	_tap_shot = null
	if is_airborne():
		move = _style.air_heavy
		_plunge_arena = arena
		velocity.y = 0.0   # 锁住纵深，保留按下重击这一刻的横向速度
	else:
		if _style.finisher != null and _combo_step == 1 and (_combo_live or _since(_combo_ended_at) <= SkillDB.combo_hold()):
			move = _style.finisher
		if _style.charged != null and special >= _style.charged.charge_cost and Input.is_action_pressed("heavy_attack"):
			_tap_shot = _timed(move)
			move = _style.charged
	_steady_time = 0.0
	_combo_step = -1
	_combo_live = false
	_dash_hit = false
	_attack_queued = false
	_face_input()
	var swing := _timed(move)
	if move == _style.heavy and axe_rules() != null and not execute and Input.is_action_pressed("heavy_attack"):
		_axe_tap = swing
		_axe_blow = _timed(_style.axe.blow)
		_axe_arena = arena
		_axe_hold = 0.0
	if state == State.ATTACK:
		chain_attack(swing)
	else:
		start_attack(swing)

## 满蓄前松手不丢已经过的时间；满蓄后短暂持斧可以转身，超时自动劈下。
## 返回 true 只暂停攻击时钟。受击、死亡和垂直运动仍由 Entity 处理。
func _hold_axe(delta: float) -> bool:
	if input_locked or arena != _axe_arena or axe_rules() == null:
		cancel_attack()
		velocity = Vector2.ZERO
		_enter_state(State.JUMP if is_airborne() else State.IDLE)
		return true
	var held := Input.is_action_pressed("heavy_attack")
	if not held and attack_time < _axe_blow.active_from:
		attack_def = _axe_tap
		_segments[0] = attack_def
		attack_time = minf(attack_time, attack_def.active_from)
		_axe_tap = null
		return false
	attack_def = _axe_blow
	_segments[0] = attack_def
	_face_input()
	if attack_time + delta < attack_def.active_from:
		return false
	if held and _axe_hold < _style.axe.hold:
		attack_time = attack_def.active_from
		_axe_hold += delta
		velocity = Vector2.ZERO
		return true
	_axe_tap = null
	return false

## 转身不改变已离手的射线。松开重击或凝神跌破门槛时改为普通箭，保留已经拉弓的时间。
func _tick_vertical(delta: float) -> void:
	if not aerial.track(self, delta):
		super(delta)

func _tick_attack(delta: float) -> void:
	# 最后一帧才按的收招，也要在父类清空动作前结算。
	if attack_time + delta >= attack_def.duration and aerial.execute(self):
		return
	if attack_time + delta >= attack_def.duration and flow.execute(self, true):
		return
	if _axe_tap != null and (attack_def == _axe_tap or attack_def == _axe_blow) and _hold_axe(delta):
		return
	# 快落期间只走实体的垂直运动和地形碰撞。脚底真正着地后，再从零开始这次挥击。
	if attack_def.plunge and _next_segment == 0:
		if input_locked or arena != _plunge_arena:
			cancel_attack()
			velocity = Vector2.ZERO
			_enter_state(State.JUMP if is_airborne() else State.IDLE)
			return
		if is_airborne():
			return
	if _next_segment == 0 and attack_def.charge_cost > 0 and _tap_shot != null:
		if not Input.is_action_pressed("heavy_attack") or special < attack_def.charge_cost:
			var elapsed := minf(attack_time, _tap_shot.active_from)
			attack_def = _tap_shot
			_segments[0] = attack_def
			attack_time = elapsed
			_tap_shot = null
	var side := 0.0
	if attack_def.strafe > 0 and not input_locked and not is_rooted() and not is_airborne():
		side = Input.get_axis("move_up", "move_down") * move_speed * attack_def.strafe
		if is_confused():
			side = -side
	if attack_def.heavy and _next_segment == 0:
		_steady_time = _steady_time + delta if is_zero_approx(side) and knockback.is_zero_approx() else 0.0
	super(delta)
	if state == State.ATTACK and is_airborne() and _next_segment > 0 and attack_def.air_recoil > 0:
		velocity.x = -facing * attack_def.air_recoil if not is_rooted() else 0.0
	if state == State.ATTACK and not is_airborne():
		velocity.y = side
		if attack_def.kind == AttackDef.Kind.SHOT and attack_def.lunge > 0 and attack_time >= attack_def.active_from and attack_time < attack_def.active_to:
			velocity.x = attack_def.lunge * facing

## 按着的左右方向转身: 连击的下一段 / 强制接出的技能可以换个方向打(和 DNF 一样)
func _face_input() -> void:
	var x := Input.get_axis("move_left", "move_right")
	if x != 0.0:
		facing = 1 if x > 0.0 else -1

## 按下了按键 button(attack / jump / heavy_attack / skill_N): 冲刺中的攻击键直接是跑攻(不看指令); 别的先看是不是某个学了的技能的指令, 是就放那个技能;
## 不是指令、或者指令没放出来(冷却中 / 现在动不了手), 这个键照它原本的功能来: 普攻 / 跳 / 技能栏第 slot 格。重击键没有指令时看职业
func _use_button(button: String, slot := -1) -> void:
	if button == "attack" and is_dashing() and not is_airborne():
		# 冲刺中按攻击键一定是跑攻(和 DNF 一样, →→+X 留给了跑攻): 不看指令
		_basic_attack()
		return
	if _try_command(button):
		return
	match button:
		"attack":
			_basic_attack()
		"jump":
			if is_airborne():
				aerial.pursue(self)
			else:
				jump()
		"heavy_attack":
			_start_heavy()
		_:
			try_cast(slot)

## button 是不是一条指令的最后一键: 是就放那个技能(算指令放的, 回 MP)。返回放没放出来 / 是不是在等(见 _command_waits)
func _try_command(button: String) -> bool:
	_pending = {}   # 后按的顶掉先按的
	var best := _command_skill(button)
	if best != null and _command_waits(button, best):
		_pending = {"def": best, "time": _now()}
		return true
	return best != null and _cast_skill(best, false, true)

## 按下的 button 对上了指令 def(几条都对上时最长的那个), 要不要先等一步(任务 66): 这个键自己没有别的功能(WAIT_COMMAND_KEYS),
## 而且最近按的这几步还是另一条更长、现在又放得出来的指令的开头(重击 heavy_attack 和 普攻+重击+重击: 按了 普攻、重击 之后不知道会不会再按一下重击)。
## 等一步最多 commands.window 秒(见 _use_pending_command); 别的键不等(攻击 / 跳跃 / 技能栏的键不能延迟), 立刻放 def
func _command_waits(button: String, def: SkillDef) -> bool:
	if not WAIT_COMMAND_KEYS.has(button) or not _is_ready(def):
		return false
	for id in skills.ranks:
		var other := SkillDB.skill(id)
		if other == null or other.command_steps.size() <= def.command_steps.size():
			continue
		if other.type == SkillDef.Type.PASSIVE or other.type == SkillDef.Type.FORCE or skills.is_locked(id) or not _is_ready(other):
			continue
		if _command_prefix(other, def.command_steps.size()):
			return true
	return false

## 最近按的这几步是不是 other 这条指令的开头: 它的前 k 步(k 至少是 at_least, 而且 k 步还没把它按完)正好是历史末尾的 k 步。等一步的时候用(见 _command_waits)
func _command_prefix(other: SkillDef, at_least: int) -> bool:
	if at_least < 1:
		return false
	var most := mini(_presses.size(), other.command_steps.size() - 1)
	for k in range(most, at_least - 1, -1):
		if k >= 1 and _command_matches(other, k):
			return true
	return false

## 等着的那个指令到时间了(按下去之后过了 commands.window 秒, 中间没有接上更长的): 和那一刻新按下它的键一样放出来——
## 站着能动手就直接放; 普攻 / 跑攻的一段里就当强制取消缓冲(到了 cancel_from 接出来, 见 _use_queued)。放不放得出来由 _cast_skill 照常查(MP 不够的一样报 Not enough MP);
## 这期间按过别的键 / 动不了手的早就丢了(见 _queue_inputs / _attack_over)
func _use_pending_command() -> void:
	if _pending.is_empty() or _since(float(_pending["time"])) < SkillDB.command_window():
		return
	var def: SkillDef = _pending["def"]
	_pending = {}
	if _in_basic_step():
		if _can_cancel_into(def):
			_attack_queued = false
			_queued_skill = def
			_queued_by_command = true
	elif not is_disabled():
		_cast_skill(def, false, true)

## 对得上 button 的指令的那个技能: 在学了、配了指令的主动技能里找(最近的几下输入和它的步骤一致,
## 而且每一步都在 window 秒内接上; 几个都对得上取最长的)。没有返回 null。
## 设置里关了指令输入(Settings 的 commands, 免得误触)的时候永远对不上: 这个键照它原本的功能来, 普攻里按指令强制接技能也一起关。
## 锁了指令的技能(SkillBook.locked, 技能窗口里右键锁的)也对不上: 它只能用技能栏的键放
func _command_skill(button: String) -> SkillDef:
	if not Settings.option("commands"):
		return null
	var best: SkillDef = null
	for id in skills.ranks:
		var def := SkillDB.skill(id)
		if def == null or def.type == SkillDef.Type.PASSIVE or def.type == SkillDef.Type.FORCE or def.command_key != button or skills.is_locked(id):
			continue
		if _command_matches(def) and (best == null or def.command_steps.size() > best.command_steps.size()):
			best = def
	return best

## 最近点按的输入正好是 def 的指令: 数量、顺序都要对上, 相邻两步(方向到按键、按键到按键都算)都不超过 window 秒(太旧的按下已经不在 _presses 里, 见 _queue_inputs)。
## 按住不放不算: 只看按下那一刻。upto = 只对它的前 upto 步(等一步的时候看"是不是另一条更长的指令的开头", 见 _command_waits)
func _command_matches(def: SkillDef, upto := 0) -> bool:
	var n := upto if upto > 0 else def.command_steps.size()
	if n <= 0 or _presses.size() < n:
		return false
	# 每一步都在 window 秒内由 _queue_inputs 保证(太旧的按下每帧开头就从 _presses 里扔掉了), 这里只比数量和顺序
	for i in n:
		var press: Dictionary = _presses[_presses.size() - 1 - i]
		if str(press["step"]) != def.command_steps[n - 1 - i]:
			return false
	return true

## 游戏时间: 第几个物理帧(整数, 存成 float), 和技能冷却一个钟。时刻都按帧数记, "过了多久"用 _since / _span(相减之后才除成秒):
## 各自除成秒再相减的话两个商各自舍入, 正好卡在边界上的那一帧(连击窗口刚过期、双击的第二下刚超时)会差一丁点, 差到哪一边看起点是第几帧——
## 测试按次序跑的时候起点固定、一直没露馅, 单独跑 / 并行跑的时候起点不一定(RunLog 那一把钟就是这么红的: 120 帧读成 1.9999999999999964 秒)
static func _now() -> float:
	return float(Engine.get_physics_frames())

## 从 t0 到现在过了几秒(t0 是帧数)
static func _since(t0: float) -> float:
	return _span(t0, _now())

## 从 t0 到 t1 过了几秒(两个都是帧数)
static func _span(t0: float, t1: float) -> float:
	return (t1 - t0) / float(Engine.physics_ticks_per_second)

# ---------------------------------------------------------------- 冲刺 / 跑攻
## 现在是不是在冲刺中(和 DNF 一样: 双击并按住左 / 右方向键, 见 _tick_dash)。状态还是跑动 / 跳跃, 只是速度、画面不一样
func is_dashing() -> bool:
	return _dash_key != ""

## 冲刺的方向: 1 朝右, -1 朝左(混乱着的时候反着冲, 任务 83)
func _dash_dir() -> int:
	return (1 if _dash_key == "move_right" else -1) * (-1 if is_confused() else 1)

## 冲刺(和 DNF 一样): 站在地上、dash_window 秒之内同一个左 / 右方向键按下两次(第二次按着)就起跑; 按住才跑,
## 松开那个键 / 按了反方向就结束(还按着方向就是走路)。只认左 / 右, 上下双击不算; 空中不能起跑; 冲刺中按上下不改纵深。
## 点按是 _note_dash_taps 每帧开头记的(攻击动作里也记, 任务 68), 这里只管起跑: 这一帧刚点按、又是双击的第二下才起跑。
## 冲刺什么时候被别的事打断见 _physics_process(出手 / 受击 / 锁输入)
func _tick_dash() -> void:
	if is_rooted():
		_dash_key = ""   # 束缚着: 冲刺起不了, 正在冲的也断了
		return
	for action: String in SkillDB.DASH_ACTIONS:
		if Input.is_action_just_pressed(action) and str(_dash_tap.get("dir", "")) == action and bool(_dash_tap.get("again", false)) \
				and dash_attack != null and not is_airborne():
			_dash_key = action
	if not is_dashing():
		return
	var held := Input.is_action_pressed(_dash_key)
	var other := Input.is_action_pressed("move_left" if _dash_key == "move_right" else "move_right")
	if other or (not held and flow.dash_left <= 0.0):
		_dash_key = ""

## 每帧开头记下左右方向键的点按(起跑要双击, 见 _tick_dash; 后摇取消里"双击就跑"也看它, 见 _tick_recovery):
## 能动手的时候和攻击动作里都记——攻击动作里 _tick_behavior 不跑, 任务 68 之前那里双击的不算, 后摇里双击跑不起来。
## 受击 / 倒地 / 眩晕 / 束缚 / 锁输入的时候按的不算(死了按的无所谓: 重生的时候 reset 会把它清掉)
func _note_dash_taps() -> void:
	if input_locked or is_disabled() or is_rooted():
		return
	var t := _now()
	for action: String in SkillDB.DASH_ACTIONS:
		if not Input.is_action_just_pressed(action):
			continue
		var again: bool = str(_dash_tap.get("dir", "")) == action and _span(float(_dash_tap.get("time", -INF)), t) <= SkillDB.dash_window()
		_dash_tap = {"dir": action, "time": t, "again": again}
		if again and _queued_skill == null and flow.pending in ["", "dash"]:
			flow.request(self, action)

## 后摇取消(和 DNF 一样, 任务 68): 攻击动作里每帧开头看一眼(_tick_behavior 在攻击状态里不跑, 动作本来只能播完)——
##   1. 这次攻击开始之后按过方向键吗(顿帧里按的也算; 从攻击开始之前就一直按着的不算, 见 _recover_press)
##   2. 过了取消点吗(attack_def.cancel_from: 这一下的判定都放完了; INF = 这个动作的后摇不能取消)
##   3. 现在还按着方向吗
## 三样都对了: 剩下的动作不要了, 回到站立 / 跳跃; 这一帧接下来的行为函数照常跑——按着的方向就走, 同一帧按的攻击 / 跳跃 / 技能键照常。
## 接下一段 / 强制接技能优先(不是另写的规则, 是先后顺序): 它们在 super 之后看这一帧走完的攻击时间(_use_queued), 这里在 super 之前看这一帧开头的——
## 同一个取消点它们早一帧到, 这里从下一帧开头才轮得到。
## 双击就跑: 点按是 _dash_tap 记的——刚双击了现在按着的那个方向(两下相隔不超过 dash.window, 取消点前后都行)、在地上、人物会冲刺, 取消的这一刻直接起跑。
## 不取消的: 束缚(走不了; 束缚着照样能出手, 见 _tick_behavior)、锁输入(换房间); 配置里关着(basic.recovery_cancel)。
## 顿帧不用单独挡: 顿帧里攻击计时不走, 自己的近身判定打中的那一刻又总在取消点之前(from < to <= cancel_from), 顿帧里到不了取消点
## 连击不归零: 算这一段播完了(combo_hold 之内再按攻击键接着打下一段)
func _tick_recovery() -> void:
	for action in DIR_ACTIONS:
		if Input.is_action_just_pressed(action):
			_recover_press = true
	if not aerial.pending.is_empty() or not flow.pending.is_empty() or (_link_slot >= 0 and _queued_skill != null) or (_heavy_queued and can_pursue()):
		return   # 这帧新按了合法接技，留给 _use_queued，左右键决定接招朝向
	if attack_def != null and attack_def.strafe > 0.0 and is_zero_approx(Input.get_axis("move_left", "move_right")):
		return   # 上下慢移本身不打断走射
	if not _recover_press or not SkillDB.recovery_cancel() or input_locked or is_rooted():
		return
	if attack_def == null or is_casting() or attack_time < attack_def.cancel_from or not _dir_held():
		return   # 读条中(任务 70)动作还没开始: 更谈不上取消点
	var run := ""
	if not is_airborne() and dash_attack != null:
		# 双击就跑(同 _tick_dash 的起跑条件: 地上、人物会冲刺)
		for action: String in SkillDB.DASH_ACTIONS:
			if Input.is_action_pressed(action) and _fresh_double(action):
				run = action
	if _combo_live:
		# 算这一段播完了。_attack_over 是 super 之后才看的, 这里先记下: 同一帧就按了攻击键的话 _basic_attack 靠它认出"接着打下一段"
		_combo_live = false
		_combo_ended_at = _now()
	if not run.is_empty() and not attack_def.skill.is_empty():
		flow.resolved.emit(attack_def.skill, "dash", maxf(0.0, attack_def.duration - attack_time), "link")
	cancel_attack()
	_enter_state(State.JUMP if is_airborne() else State.IDLE)
	_dash_key = run

## 现在有没有按着方向键(四个里任何一个)
func _dir_held() -> bool:
	for action in DIR_ACTIONS:
		if Input.is_action_pressed(action):
			return true
	return false

## 刚才是不是双击了 action: _dash_tap 记的最新一下是同一个方向、是双击的第二下、距现在不超过 dash.window(后摇取消的那一刻起跑用, 见 _tick_recovery)
func _fresh_double(action: String) -> bool:
	return bool(_dash_tap.get("again", false)) and str(_dash_tap.get("dir", "")) == action \
		and _since(float(_dash_tap.get("time", -INF))) <= SkillDB.dash_window()

## 冲刺的时候(在地上)播冲刺的循环: 状态还是跑动, Entity._enter_state 播的是跑动的动画, 这里换掉;
## 冲刺一结束、人还在跑 / 站着的话换回原来的(状态没变, Entity 不会自己重播)
func _sync_dash_anim() -> void:
	var running: bool = is_dashing() and not is_airborne()
	if running:
		if anim.animation != SkillDB.dash_anim():
			anim.play(SkillDB.dash_anim())
	elif anim.animation == SkillDB.dash_anim():
		anim.play(move_animation if state == State.MOVE else idle_animation)

func _clear_combat_input() -> void:
	flow.clear()
	_combo_step = -1
	_combo_live = false
	_attack_queued = false
	_queued_skill = null
	_link_slot = -1
	_third_button = ""
	_heavy_queued = false
	_tap_shot = null
	_steady_time = 0.0
	_presses.clear()
	_pending = {}
	_dash_key = ""
	_dash_tap = {}
	_dash_hit = false
	_recover_press = false

## 重生: 连击、缓冲着的按键(连击的 / 强制接技能的)、指令的方向记录、冲刺和"这次攻击里按过方向"的记号一并清掉, 特殊能力条也空了;
## 身上的增益 / 减益清掉(同读档, 冷却除外: 那个带着走, 见 SkillBook)、能力跟着回去(召唤物不动, 它们跟着人物走)。HP / MP 回满(和 DNF 的复活币一样)
func reset(pos: Vector2) -> void:
	affix_strike.clear()
	surge_dodge.clear()
	surge_chain.clear()
	epic_marks.clear()
	word_strike.clear()
	base_proc.clear()
	aerial.reset()
	necklace.clear_links()
	_axe_tap = null
	_axe_blow = null
	_axe_link = null
	_break_from = null
	_counter_strike = null
	_clear_combat_input()
	reversal.reset()
	counter.clear()
	_empty_special()
	# 增益带着护盾的(任务 81): 增益清了它挂的那一份跟着收走(同 _tick_buffs 到点的做法; 常驻来源的照 _buffs_gone 的规矩)
	var shielded: Array = []
	for id in _buffs:
		for s: CharacterDB.ShieldSpec in _buffs[id].get("shield", []):
			if not shielded.has(s.kind):
				shielded.append(s.kind)
	_buffs.clear()
	for kind in shielded:
		_buffs_gone(kind)
	debuffs.clear()
	if _stats_ready:
		_refresh_stats()
	super(pos)
	restore()

# ---------------------------------------------------------------- 消耗品
## 使用 ref(物品栏 / 快捷栏)里的一格消耗品, 用掉一个。
## 要有效果、不在冷却中、人活着且能操作(切换地点 / 房间的时候不行); 不满足就什么都不改, 返回 false。
## 效果有哪几种、写法见 ItemDB 的文件头。"没效果" = 一样都没做成(HP / MP 满了、增益 / 免疫还剩的时间不比新的短(带护盾的增益还要盾值没被打掉过)、身上没有能解的异常状态、
## 物品栏的行都开满了、技能书学不了、没有技能在冷却), 和 DNF 一样不白白消耗。被控制着(眩晕 / 冰冻 / 束缚)照样能用: 解异常状态的药就是留着这时候用的。
## 增幅书(任务 84)不在这里: 它要先选一件装备(见 use_amplify_book), 从这里用等于没效果、不消耗
func use_consumable(ref: Inventory.Ref) -> bool:
	if is_dead() or input_locked:
		return false
	var stack := inventory.stack_at(ref)
	if stack == null or stack.def.type != ItemDef.Type.CONSUMABLE:
		return false
	var def := stack.def
	if inventory.cooldown_left(def.id) > 0.0:
		return false
	var result := _use_effect(def)
	if result.is_empty():
		return false
	inventory.consume(ref)
	if def.cooldown > 0.0:
		inventory.start_cooldown(def)
	item_used.emit(def, result)
	return true

## 把这个消耗品的效果用出去, 每一样只在做得成的时候才做(见 use_consumable)。返回实际发生了的(item_used 的那一份); 一样都没做成是空字典
func _use_effect(def: ItemDef) -> Dictionary:
	var e := def.effect
	var amount := int(e.get("hp", 0)) + roundi(float(e.get("hp_pct", 0.0)) * max_hp / 100.0)
	var result := recover(amount)
	var back := minf(float(int(e.get("mp", 0)) + roundi(float(e.get("mp_pct", 0.0)) * max_mp / 100.0)), float(max_mp) - mp)
	if back > 0.0:
		mp += back
		result["mp"] = roundi(back)
	if e.has("expand") and inventory.can_expand():
		inventory.expand_rows(int(e["expand"]))
		result["expand"] = true
	if e.has("buff"):
		# 和技能的增益同一本账, 键是道具的 id: 再喝一瓶, 剩下的时间比这一瓶短才刷新; 别的药水各挂各的
		var b: Dictionary = e["buff"]
		# 增益还在、剩下的时间不比这一瓶短, 而且它带的护盾(层数 / 这一层剩的盾值或次数)也不比这一瓶少(盾被打掉过再喝一瓶会把盾补回来)——都满足才是"没效果"
		if not _buffs.has(def.id) or float(_buffs[def.id]["left"]) < float(b["time"]) or _shield_run_down(b):
			_buffs[def.id] = {"left": float(b["time"]), "total": float(b["time"]), "stats": b["stats"], "icon": def.icon, "name": b["name"], "armor": bool(b["armor"]), "shield": b.get("shield", []), "elements": b.get("elements", [])}
			for s in b.get("shield", []):
				gain_shield_spec(s, float(b["time"]))   # 带护盾的药水: 护盾跟着增益的时间
			_refresh_stats()
			result["buff"] = true
	if e.has("cure"):
		var gone := cure_ailments(str(e["cure"]))
		if gone > 0:
			result["cure"] = gone
	if e.has("immunity") and ailment_immunity < float(e["immunity"]):
		gain_ailment_immunity(float(e["immunity"]))
		result["immunity"] = true
	if int(e.get("sp", 0)) > 0:
		skills.add_sp(int(e["sp"]))   # 它会发 sp_gained, 头上飘 SP +N
		result["sp"] = int(e["sp"])
	if e.has("learn") and skills.learn_free(str(e["learn"]), level):
		result["learn"] = str(e["learn"])
	if e.get("reset_cooldowns", false):
		# 重置冷却的道具(任务 67): 技能的冷却全部重置(同通关那一下); 一个都没在冷却的不算效果, 不白白消耗
		var reset := skills.reset_cooldowns()
		if reset > 0:
			result["reset_cooldowns"] = reset
	return result

## 增幅书(任务 84): 把 ref 那一格里的书用在 target 那一格的装备上, 给它打上红字(书的效果 amplify 写的是哪一种四维; 规则见 Inventory.give_amplify——
## 是能强化的装备、还没有红字或者红字是别的属性才行)。书不对 / 目标不行 / 人死了 / 锁着输入, 什么都不改, 返回 false。
## 打上了书用掉一本, 发 item_used(result 的 "amplify" = 红字的属性, 头顶飘一句见 main.gd)
func use_amplify_book(ref: Inventory.Ref, target: Inventory.Ref) -> bool:
	if is_dead() or input_locked:
		return false
	var book: ItemStack = inventory.stack_at(ref)
	if book == null or book.def.type != ItemDef.Type.CONSUMABLE or not book.def.effect.has("amplify"):
		return false
	var kind := str(book.def.effect["amplify"])
	if not inventory.give_amplify(target, kind):
		return false
	inventory.consume(ref)
	item_used.emit(book.def, {"amplify": kind})
	return true

## 这一瓶的增益 b 里带着的护盾, 身上的是不是已经比它给的少了(层数 / 这一层剩的盾值或次数被打掉过, 或者身上根本没有, 见 Entity.shield_spec_run_down):
## 是 = 这一瓶喝下去有用(把盾补回来)。不带护盾的增益是 false(只看时间)
func _shield_run_down(b: Dictionary) -> bool:
	for s in b.get("shield", []):
		if shield_spec_run_down(s):
			return true
	return false

# ---------------------------------------------------------------- 常驻的护盾(任务 81)
## 常驻来源(穿着没磨损的装备 / 学了的被动技能 / 学了的特性, 它们配置里的 shield)给的护盾。每个来源一份记号, 键是谁(见 _kept_wants): "物品:<道具 id>" / "技能:<技能 id>@<等级>" /
## "特性:<特性 id>@<等级>"。同一个来源的盾是同一面盾: 被吃过的剩多少记着, 碎过的记着(冷却照走), 穿回来 / 修好 / 同一级重新学都不借机补一个满的;
## 升了一级(等级在键里)/ 换了别的东西才是新的一面(退到 0 级再学也是, 那是重置)。记号里的项:
##   kind 种类 / by_hits 按次数的还是按盾值的 / size 每一层的上限 / layers 层数 / time 持续几秒(0 = 没有时间限制)/ cooldown 没了之后几秒内不再挂 / on_hit 挨了一下才挂
##   on 这个来源现在生效着 / up 它这一份现在挂在身上 / wait 还要等几秒才挂得上 / hold 这一份自己的时间还剩几秒(0 = 没有时间限制)
##   left_amount / left_layers / left_layers_total / left_hold: 来源没了那一刻身上还剩多少(盾值或次数 / 层数 / 一共几层 / 时间), 来源回来的时候挂回去、不比这多
## 同一种护盾几个来源都给的只出一个: 按次数的盖过按盾值的, 同一种里每一层的上限最大的那一个的(时间 / 冷却 / 挨打才挂也跟它; 一样大的先来的), 现在是谁在给见 _kept_giver。
## 每次重算能力对一遍(见 _sync_kept_shields), 每帧走(见 _tick_kept_shields)。不存盘: 开局 / 读档都是新的一面
var _kept_shields: Dictionary = {}
## 每一种护盾现在是哪个来源在给(_kept_shields 里的键): 种类 -> 键
var _kept_giver: Dictionary = {}

## 常驻来源现在给的护盾: 种类 -> {who, kind, by_hits, size, layers, time, cooldown, on_hit}(前七项同 _kept_shields 的记号)。装备(穿着、没磨损的)+ 学了的被动技能 + 学了的特性, 每一层的上限 / 层数按等级算
func _kept_wants() -> Dictionary:
	var wants: Dictionary = {}
	for stack: ItemStack in inventory.equipped.values():
		if not stack.is_broken():
			_take_want(wants, stack.def.shields, 1, "item:" + stack.def.id)
	for id in skills.ranks:
		var def := SkillDB.skill(str(id))
		if def != null and def.type == SkillDef.Type.PASSIVE and int(skills.ranks[id]) > 0:
			_take_want(wants, def.shields, int(skills.ranks[id]), "skill:%s@%d" % [str(id), int(skills.ranks[id])])
	for id in traits.levels:
		var def := TraitDB.def(str(id))
		if def != null and int(traits.levels[id]) > 0:
			_take_want(wants, def.shields, int(traits.levels[id]), "trait:%s@%d" % [str(id), int(traits.levels[id])])
	return wants

## 把一个来源(rank 级)的几个护盾记进 wants: 这一种还没有的记上; 已经有的, 按次数的盖过按盾值的(挡几下和吸收多少点没法比大小), 同一种的上限更大的换上(一样大的先来的留着)
func _take_want(wants: Dictionary, specs: Array, rank: int, who: String) -> void:
	for s: CharacterDB.ShieldSpec in specs:
		var want := {"who": who, "kind": s.kind, "by_hits": s.by_hits(), "size": s.size_at(rank), "layers": s.layers_at(rank), "time": s.time, "cooldown": s.cooldown, "on_hit": s.on_hit}
		var old: Dictionary = wants.get(s.kind, {})
		if old.is_empty() or (bool(want["by_hits"]) and not bool(old["by_hits"])) or (bool(want["by_hits"]) == bool(old["by_hits"]) and int(want["size"]) > int(old["size"])):
			wants[s.kind] = want

## 常驻来源给的护盾对一遍(每次重算能力之后): 哪一种现在是谁在给变了(穿上 / 脱下 / 磨损 / 修好 / 学了 / 忘了 / 升了一级)就把那一种重摆——
## 不再给的来源: 身上那一份擦掉, 还挂着的增益(技能的 / 药水的)带的同一种护盾按各自剩下的时间挂回去、不比擦掉之前剩的多(见 _kept_off / _rebuild_shield), 它剩多少记着;
## 新来给的来源按 _resume_kept: 从没挂过的当场挂上满的(挨打才挂的等挨打), 挂过的还是原来那一面。在给的没变的不动
func _sync_kept_shields() -> void:
	var wants := _kept_wants()
	for kind in CharacterDB.SHIELD_IDS.size():
		var want: Dictionary = wants.get(kind, {})
		var who := str(want.get("who", ""))
		var was := str(_kept_giver.get(kind, ""))
		if who == was:
			continue
		if not was.is_empty():
			_kept_off(kind, _kept_shields[was])
		_kept_giver.erase(kind)
		if who.is_empty():
			continue
		var k: Dictionary = _kept_shields.get(who, {})
		if k.is_empty():
			k = want.duplicate(true)
			k.merge({"on": false, "up": false, "wait": 0.0, "hold": 0.0, "broken": false})
			_kept_shields[who] = k
		k["on"] = true
		_kept_giver[kind] = who
		_resume_kept(k)
	# 退到 0 级的被动技能 / 特性(重置掉了)的记号不要了: 重新学是新的一面(重置在城里做、花金币, 同 DNF); 脱下来的装备的记号留着。
	# 放在对完来源之后: 一次忘光(3 级 → 0, 中间没重算)的时候老来源的记号还要留着给它下线用(上面 _kept_off), 清早了就找不着
	for key in _kept_shields.keys():
		var who := str(key)
		var colon := who.find(":")
		var at := who.find("@")
		if colon < 0 or at < colon:
			continue
		var id := who.substr(colon + 1, at - colon - 1)
		var gone := (who.begins_with("skill:") and int(skills.ranks.get(id, 0)) <= 0) or (who.begins_with("trait:") and int(traits.levels.get(id, 0)) <= 0)
		if gone:
			_kept_shields.erase(who)

## 来源 k 不再给 kind 这一种了(脱了 / 磨损了 / 忘了 / 被更大的来源盖过): 身上这一份里它的部分擦掉(还挂着的增益带的同一种挂回去, 见 _rebuild_shield);
## 挂在身上的那一刻还剩多少(盾值或次数 / 层数 / 自己的时间)记进 left_amount / left_layers / left_hold, 它回来的时候挂回去。
## 身上已经没了的(别的代码擦掉的)同 _tick_kept_shields: 算它碎了, 开始冷却
func _kept_off(kind: int, k: Dictionary) -> void:
	var body: Dictionary = shields.get(kind, {})
	if bool(k["up"]):
		if body.is_empty():
			_kept_down(k)   # 身上已经没了(别的代码擦掉的): 算它碎了
		elif float(k["time"]) > 0.0 and float(k["hold"]) <= 0.0:
			_kept_down(k, false)   # 它自己的时间到了
		else:
			k["left_amount"] = int(body["hits"]) if body.has("hits") else int(body.get("amount", 0))
			k["left_layers"] = int(body.get("layers", 1))
			k["left_layers_total"] = int(body.get("layers_total", 1))
			k["left_hold"] = float(k["hold"])
	k["on"] = false
	k["up"] = false
	_rebuild_shield(kind)

## 来源 k 又成了 kind 这一种的来源(穿回来 / 修好 / 同一级重新学): 还是它原来那一面——碎过的等冷却走完(不写冷却的不回来, 要升一级 / 换一个来源)、
## 被吃过的按剩下的挂回去(不白补); 从没挂过的(刚穿上 / 刚学的)挂上满的, 挨打才挂的等挨打
func _resume_kept(k: Dictionary) -> void:
	if float(k["wait"]) > 0.0:
		return
	if bool(k.get("broken", false)) and float(k["cooldown"]) <= 0.0:
		return   # 被打碎过、又没写冷却的: 这个来源不再给(要升一级 / 换一个来源); 到时间没的 / 冷却走完了的不算
	var kind := int(k["kind"])
	if k.has("left_amount"):
		var left := {"layers": int(k["left_layers"]), "layers_total": int(k["left_layers_total"])}
		var key := "hits" if bool(k["by_hits"]) else "amount"
		left[key] = int(k["left_amount"])
		left[key + "_total"] = int(k["size"])
		var hold := float(k["left_hold"])
		k.erase("left_amount")
		k.erase("left_layers")
		k.erase("left_layers_total")
		k.erase("left_hold")
		if not bool(k["on_hit"]) or hold > 0.0:
			_bring_up_shield(k)
			k["hold"] = hold
			var body: Dictionary = shields.get(kind, {})
			if not body.is_empty() and float(body["left"]) >= 0.0:
				body["left"] = minf(float(body["left"]), hold)   # 它自己的时间接着走(脱下来那会儿不重新计时)
			_cap_shield(kind, left)
	elif not bool(k["on_hit"]):
		_bring_up_shield(k)

## 这一种护盾现在在给的来源的记号(没有在给的 / 它不挂在身上的是空的)
func _kept_up(kind: int) -> Dictionary:
	var k: Dictionary = _kept_shields.get(str(_kept_giver.get(kind, "")), {})
	return k if not k.is_empty() and bool(k["on"]) and bool(k["up"]) else {}

## 身上 kind 这种护盾擦掉, 把还挂着的增益(技能的 / 药水的)带的同一种护盾按各自剩下的时间挂回去;
## 挂回来的不比擦掉之前剩的多(层数 / 这一层剩的盾值或次数): 增益的盾被吃过之后再换一件带盾的装备, 不能借机把它补满
## (算法在 Entity._rebuild_buff_shields)。返回擦掉之前的那一份
func _rebuild_shield(kind: int) -> Dictionary:
	return _rebuild_buff_shields(kind, _buffs)

## 常驻来源 k 的那一份护盾挂上: 持续 = time(0 = 没有时间限制), 每一层的上限 / 层数按它给的。身上已经有这一种的(增益带的)取大的, 同 Entity.gain_shield
func _bring_up_shield(k: Dictionary) -> void:
	var kind := int(k["kind"])
	k["up"] = true
	k["wait"] = 0.0
	k["broken"] = false
	k["hold"] = float(k["time"])
	var by_hits := bool(k["by_hits"])
	var size := int(k["size"])
	gain_shield(kind, float(k["time"]) if float(k["time"]) > 0.0 else SHIELD_FOREVER, -1.0 if by_hits else float(size), size if by_hits else -1, int(k["layers"]))

## 常驻来源的那一份没了(被打碎 / 自己那份的时间到了, 见 _tick_kept_shields / _on_shield_gone): 不再挂在身上, 开始等 cooldown 秒;
## 冷却 0 的——写了 on: "hit" 的下一次挨打就挂(见 _on_hurt_shields), 没写的不再自己回来(要等来源重新生效成新的一面, 见 _resume_kept)
func _kept_down(k: Dictionary, broken := true) -> void:
	k["up"] = false
	k["wait"] = float(k["cooldown"])
	k["broken"] = broken

## 常驻来源给的护盾每帧走: 生效着、挂着的那份自己有时间限制的到时间就算没了(身上这一种只剩还挂着的增益带的, 没有就没了);
## 等着的把冷却走完(来源不在身上也走), 冷却完了、生效着、不用挨打才挂的当场挂上。挂着却已经不在身上了(别的代码擦掉的)也算没了
func _tick_kept_shields(delta: float) -> void:
	for who in _kept_shields:
		var k: Dictionary = _kept_shields[who]
		if bool(k["up"]):
			var kind := int(k["kind"])
			var hold := float(k["hold"])
			if hold > 0.0 and hold - delta <= 0.0:
				# 先看它自己的时间到了没有: 身上那一份多半已经被 _tick_shields 收走了, 后看的话会被当成"身上没了"算它碎
				k["hold"] = hold - delta
				_kept_down(k, false)
				_rebuild_shield(kind)   # 常驻的这一份到时间: 身上这一种只剩还挂着的增益带的(按它们剩下的时间; 没有就没了), 剩的不比之前多
			elif not has_shield(kind):
				_kept_down(k)
			elif hold > 0.0:
				k["hold"] = hold - delta
		elif float(k["wait"]) > 0.0:
			k["wait"] = maxf(0.0, float(k["wait"]) - delta)
			if float(k["wait"]) <= 0.0 and bool(k["on"]) and not bool(k["on_hit"]):
				_bring_up_shield(k)

## 自己的一种护盾碎了(最后一层用完了, 见 Entity._absorb): 在给的来源挂着的那一份当场算没了、开始冷却——不等下一帧才看见,
## 同一帧里增益药水再挂上同一种的也不会把它错当成"还挂着"
func _on_shield_gone(entity: Entity, kind: int) -> void:
	if entity != self:
		return
	var k := _kept_up(kind)
	if not k.is_empty():
		_kept_down(k)

## 挨了一下(怪物的招 / 别的实体打中了: hit_taken, 被护盾挡着的也算; Miss 了 / 起身无敌的不发这个信号): 生效着的来源里写了 on: "hit" 的护盾、
## 冷却好了的挂上(DNF 手游那一种"被攻击时生成护盾", 出处记在任务 81 的记录里)。这一下自己的伤害照常, 护盾从下一下起才挡; 死了不挂
func _on_hurt_shields(_target: Entity, _attacker: Entity, _hitbox: Hitbox) -> void:
	if is_dead() or hp <= 0:
		return
	for who in _kept_shields:
		var k: Dictionary = _kept_shields[who]
		if bool(k["on"]) and not bool(k["up"]) and bool(k["on_hit"]) and float(k["wait"]) <= 0.0:
			_bring_up_shield(k)

## 一个带着护盾的增益到点没了(_tick_buffs): 它挂的那一份跟着没——身上 kind 这种护盾按还挂着的别的增益重摆(见 _rebuild_shield, 不比之前剩的多);
## 常驻来源挂着的再接上它那一份, 同样不比没之前剩的多(见 Entity._cap_shield): 增益的大盾不留给常驻的小盾, 常驻的小盾也不借增益到点补满。
## 常驻的挂着、身上这一份却已经没了的(别的代码擦掉的), 同 _tick_kept_shields: 算它碎了(开始冷却), 不借机补一个满的
func _buffs_gone(kind: int) -> void:
	var k := _kept_up(kind)
	if k.is_empty():
		_rebuild_shield(kind)
		return
	if not has_shield(kind):
		_kept_down(k)
		return
	var old := _rebuild_shield(kind)
	var hold := float(k["hold"])
	_bring_up_shield(k)
	k["hold"] = hold   # 常驻的那一份自己还有多长时间照旧(不借增益到点重新算)
	_cap_shield(kind, old)

## 身上的状态(Entity.statuses)里, 常驻来源挂着、自己有时间限制、又没有哪个增益替它计时的那种护盾标上 "timed": 状态条在它的图标左上角写还剩几秒
## (BuffStrip)。增益带的护盾秒数在增益自己的图标上, 没有时间限制的常驻护盾 / 怪物表里的没有秒数——都不标
func statuses() -> Array[Dictionary]:
	var result := super()
	for row in result:
		if not (row.has("amount") or row.has("hits")) or float(row["left"]) < 0.0:
			continue
		var kind := CharacterDB.SHIELD_NAMES.find(str(row["name"]))
		var k := _kept_up(kind)
		if k.is_empty() or float(k["time"]) <= 0.0:
			continue
		var carried := false   # 有增益带着同一种护盾的, 秒数看它的图标
		for b: Dictionary in _buffs.values():
			for s: CharacterDB.ShieldSpec in b.get("shield", []):
				carried = carried or s.kind == kind
		if not carried:
			row["timed"] = true
	return result

# ---------------------------------------------------------------- 特性(个性技能 / 特性技能)
## 一共拿到了多少 TP(特性技能的点数): 按等级现算(character.json 的 level_up.tp: 从某一级起每升一级给几点), 不存。不给 TP 的配置里是 0
func tp_total() -> int:
	return CharacterDB.tp_total(level)

## 还剩多少 TP(升级给的减去花在特性上的)
func tp_left() -> int:
	return maxi(0, tp_total() - traits.spent(TraitDef.Points.TP))

## 还剩多少 QP(任务 / 成就给的花在个性技能上的)
func qp_left() -> int:
	return maxi(0, traits.qp_total - traits.spent(TraitDef.Points.QP))

## 得到了 QP(任务 / 成就的奖励): 记下一共拿到过多少, 记上了才发 qp_gained(飘字用)
func gain_qp(amount: int) -> void:
	if traits.add_qp(amount):
		qp_gained.emit(amount)

## 学一级特性(特性窗口点一下): 点数够、人物等级够才学。返回有没有学成
func learn_trait(id: String) -> bool:
	return traits.learn(id, tp_total(), level)

## 特性窗口的"重置"(规则同技能的重置, 见 TraitDB.reset_cost): 全部退回 0 级、点数全部返还(TraitBook.reset_all)。
## 钱不够返回原因(已翻译), 什么都不改; 成了返回空串
func reset_traits() -> String:
	var cost := traits.reset_cost()
	if cost > 0 and not inventory.spend_gold(cost):
		return I18n.f("Not enough gold  (%s G)", [I18n.num(cost)])
	traits.reset_all()
	return ""

## 技能窗口的"重置"(和 DNF 一样要花钱: 第一次免费、之后一次比一次贵, 见 SkillDB.reset_cost): 所有技能退回 0 级、SP 全部返还,
## 技能栏不动(SkillBook.reset_all)。钱不够返回原因(已翻译), 什么都不改; 成了返回空串
func reset_skills() -> String:
	var cost := skills.reset_cost()
	if cost > 0 and not inventory.spend_gold(cost):
		return I18n.f("Not enough gold  (%s G)", [I18n.num(cost)])
	skills.reset_all()
	return ""

# ---------------------------------------------------------------- 地上的物品
## 脚边(拾取范围内)最近的、已经落地的一件物品; 没有返回 null。
## 只找和自己在同一个 World 里的(同一个房间 / 场地), 相邻房间里屏幕外的不会隔着墙捡到
func nearest_item() -> GroundItem:
	var world := get_parent()
	if world == null:
		return null
	var best: GroundItem = null
	var best_d := INF
	for node in world.get_children():
		var item := node as GroundItem
		if item == null or not item.settled or item.is_queued_for_deletion():
			continue
		var d := item.global_position - global_position
		if absf(d.x) > PICKUP_RANGE.x or absf(d.y) > PICKUP_RANGE.y:
			continue
		if item.filtered_out(self):
			continue
		var dist := d.length()
		if dist < best_d:
			best_d = dist
			best = item
	return best

## 按了 X: 捡起脚边最近的一件。物品栏放不下的部分留在地上。返回有没有捡到东西。
## 只要脚边有东西就会发一次 item_picked(哪怕一个都放不下, 界面要提示"物品栏满");
## 捡起来的是怪物掉的东西时再发一次 loot_picked(实际拿走的个数, 结算画面记战利用)。
## 脚边没有可捡的东西时是和旁边的 NPC 说话(见 talk_requested), 再没有是和奇遇房里的事件互动(见 interact_requested), 这时返回 false
func try_pick_up() -> bool:
	if is_dead():
		return false
	var item := nearest_item()
	if item == null:
		var npc := nearest_npc()
		if npc != null:
			talk_requested.emit(npc)
			return false
		var event := nearest_event()
		if event != null:
			interact_requested.emit(event)
		return false
	return _store_drop(item)

## 手动拾取和结算领取都搬原实例，保留强化、词条、数量与任务记账。
func _store_drop(item: GroundItem) -> bool:
	if item.filtered_out(self):
		return false
	var def := item.stack.def
	var count: int = item.stack.count
	# 原样进物品栏: 装备带着自己的强化等级 / 耐久(见 Inventory.add_stack)。全部放下了 = 这一格的对象可能就是物品栏里那一格(不能再在它上面减个数),
	# 只把地上的节点收走; 放下了一部分的才从这一堆里拿
	# 在物品栏发出变动信号前设置收藏。自己扔到地上的装备不算新战利品。
	var wish := item.wish_name if item.dropped else ""
	var locked := item.dropped and organizer.protect_pickup(self,item.stack)
	if locked:
		item.stack.favorite = true
	var taken := inventory.add_stack(item.stack)
	if taken > 0:
		if item.dropped and def.type == ItemDef.Type.EQUIPMENT:
			gear_looted.emit(item.stack)
		organizer.remember(item.stack,item.dropped)
	elif locked:
		item.stack.favorite = false
	var left := count - taken
	item_picked.emit(def, taken, left)
	if taken > 0:
		if left > 0:
			item.take(taken)
		else:
			item.remove()
		if item.dropped:
			loot_picked.emit(def, taken)
			if not wish.is_empty():
				wish_picked.emit(wish,def)
	return taken > 0

## 最近的可拾取的物品变了: 脚下的高亮跟着换
func _update_pick_target() -> void:
	var target := null if is_dead() else nearest_item()
	if target == _pick_target:
		return
	if is_instance_valid(_pick_target):
		_pick_target.highlighted = false
	_pick_target = target
	if _pick_target != null:
		_pick_target.highlighted = true

## 把 ref 这一格里的东西整个扔到地上, 落在脚前。空格和已收藏装备返回 false。
func drop_from_inventory(ref: Inventory.Ref) -> bool:
	var stack := inventory.stack_at(ref)
	if stack == null or stack.favorite:
		return false
	inventory.take(ref)
	GroundItem.toss(get_parent(), arena, global_position, facing, stack)
	return true

# ---------------------------------------------------------------- 地上的金币 / 店员
## 脚边(拾取范围内)最近的、已经落地的一堆金币; 没有返回 null。只找和自己在同一个 World 里的
func nearest_gold() -> GroundGold:
	var world := get_parent()
	if world == null:
		return null
	var best: GroundGold = null
	var best_d := INF
	for node in world.get_children():
		var pile := node as GroundGold
		if pile == null or not pile.settled or pile.is_queued_for_deletion():
			continue
		var d := pile.global_position - global_position
		if absf(d.x) > PICKUP_RANGE.x or absf(d.y) > PICKUP_RANGE.y:
			continue
		var dist := d.length()
		if dist < best_d:
			best_d = dist
			best = pile
	return best

## 和 DNF 一样金币走过去就捡(不用按 X): 脚边最近的一堆金币进钱包, 发 gold_picked。
## 死了不捡; 钱包满了(见 Inventory.add_gold)捡不动的那部分留在地上
func _collect_gold() -> void:
	if is_dead():
		return
	var pile := nearest_gold()
	if pile == null:
		return
	_store_gold(pile)

func _store_gold(pile: GroundGold) -> void:
	var got := inventory.add_gold(pile.amount)
	if got <= 0:
		return
	pile.take(got)
	gold_picked.emit(got, pile.landing_point())

## 说话范围内(Prop.TALK_RANGE)离自己最近的、能说话的 NPC(Prop.talkable: 店员, 或者有任务上的事的); 没有返回 null
func nearest_npc() -> Prop:
	var world := get_parent()
	if world == null:
		return null
	var best: Prop = null
	var best_d := INF
	for node in world.get_children():
		var npc := node as Prop
		if npc == null or not npc.talkable or not npc.in_talk_range(global_position):
			continue
		var dist := npc.global_position.distance_to(global_position)
		if dist < best_d:
			best_d = dist
			best = npc
	return best

## 互动范围内(RoomEvent.TALK_RANGE)离自己最近的、还能用的奇遇房里的事件(商人 / 治疗 / 赌一把; 宝箱是打的, 不算); 没有返回 null。
## 只找和自己在同一个 World 里的
func nearest_event() -> RoomEvent:
	var world := get_parent()
	if world == null:
		return null
	var best: RoomEvent = null
	var best_d := INF
	for node in world.get_children():
		var event := node as RoomEvent
		if event == null or not event.usable() or not event.in_range(global_position):
			continue
		var dist := event.global_position.distance_to(global_position)
		if dist < best_d:
			best_d = dist
			best = event
	return best

## 能说话的 NPC / 能互动的事件变了(走近 / 走开 / 脚边有了可捡的东西): 头顶的 X 键帽跟着换。
## 脚边有可捡的东西时 X 是捡东西, 这时不提示说话 / 互动; 旁边有能说话的 NPC 时先说话, 再轮到事件
func _update_talk_target() -> void:
	var npc: Prop = null
	var event: RoomEvent = null
	if not is_dead() and _pick_target == null:
		npc = nearest_npc()
		if npc == null:
			event = nearest_event()
	if not is_instance_valid(_talk_target) or _talk_target != npc:
		if is_instance_valid(_talk_target):
			_talk_target.highlighted = false
		_talk_target = npc
		if _talk_target != null:
			_talk_target.highlighted = true
	if not is_instance_valid(_event_target) or _event_target != event:
		if is_instance_valid(_event_target):
			_event_target.highlighted = false
		_event_target = event
		if _event_target != null:
			_event_target.highlighted = true
