class_name AttackDef
extends Resource
## 一段攻击判定的数据。现在由配置生成(技能的判定段和人物的基本攻击见 SkillDB, 怪物的攻击见 MonsterDB);
## 以后可以改成由动画帧数据或 Spine 事件驱动。
##
## 一次攻击可以有好几段判定(多段技能): 第一段带着动画 / 时长, 后面几段放在 segments 里,
## 由 Entity.start_attack 按时间依次生效; 人物的普通攻击只有一段, 怪物的普攻和技能可以有好几段(MonsterDB)。
## 怪物的一招(普攻 / 技能)也是它: 怪物表的 hits 写法同技能(MonsterDB), 没有等级, 数值就是表里的数
##
## 每一段到了时刻由 Entity._release 放出去一个东西, 实体自己身上不挂判定框: 近身判定(Kind.MELEE, 普攻 / 技能的普通判定段)
## 是一个不动的 Strike(静止的弹幕: 放出去那一刻抄下脚底位置 / 朝向 / 离地高度, 之后不跟着人走, 活 to - from 秒);
## 飞行物(Kind.SHOT)/ 持续区域(Kind.FIELD)/ 召唤物(Kind.SUMMON)/ 增益(Kind.BUFF)的字段见下面"放出去的东西"(飞行物 / 持续区域人物和怪物都会放;
## 召唤物: 人物的技能放的是替人物打的召唤物 Summon, 见 Player._release, 怪物的招放的是替怪物打的小弟 Underling, 见 Monster._release;
## 增益段(任务 73)只有怪物的招有: 到了时刻给自己 / 周围的同队上增益、回血, 见 Monster._support);
## 放出它的实体离开场景树时它们跟着没了(Entity._exit_tree)

## 伤害的属性: 无 / 火 / 冰 / 光 / 暗。顺序和 ItemDB.ELEMENTS 一致(配置里的写法是那边的 id)
enum Element { NONE, FIRE, ICE, LIGHT, DARK }

@export var anim := "attack"
## 整个攻击动作的时长(秒)
@export var duration := 0.4
## 这一段判定生效的时间窗口(秒, 从攻击开始算)
@export var active_from := 0.1
@export var active_to := 0.2
## 判定框, 相对脚底原点: position.x = 向前距离, position.y = 离地高度(向上为正), size = (向前长度, 高度)。
## 高度(离地多高 ~ 多高)管打多高(见 Hitbox.height_band); 横向和纵深能不能打到看地上的范围 area(任务 64, 见下一条)——不写 area 时横向照这里
@export var box := Rect2(22, 44, 197, 241)
## 这一段在地上的范围(任务 64, 见 HitArea): 矩形 / 圆 / 椭圆, 人物技能的判定段 / 基本攻击的段、怪物的一招在配置里写 area。
## 目标有自己的受击圆(圆心 = 脚底), 这一块和它重合才打得着。null = 没写: 横向照 box 的 [向前距离, 向前长度], 纵深是人物表的
## combat.area.depth、以脚底为中点(见 ground_area)。持续区域(field)不用它: 它的范围就是自己的椭圆(radius / reach), 写了报错; 召唤物没有判定
@export var area: HitArea = null
## 跳跃时判定框是否跟随身体高度(空中攻击为 true, 地面冲击类为 false)
@export var follow_height := true
## 这一段的伤害: 100 攻击力时的数值(见 Hitbox.damage)
@export var damage := 10
## 这一段是不是魔法伤害: 伤害按攻击者的魔法攻击力放大, 目标按魔法防御力减免(见 Hitbox.damage / Entity.damage_taken)
@export var magic := false
## 这一段的伤害是什么属性(和 DNF 的火 / 冰 / 光 / 暗一样, 配置里技能 / 怪物的一招的 element; 任务 82 起可以写几种): 按属性的次序(火 / 冰 / 光 / 暗)去重存着。
## 攻方的属强、目标的属抗按它算, 伤害减完防御之后、乘暴击之前再乘 (1 + (属强 - 属抗) / 220)(见 Entity.damage_taken); 带几种属性的取差值最高的那一种
## (DNF 的多属性攻击吃最高的属强, 见 Hitbox.best_element_on)。无属性的攻击(没写 element 的)不吃属强;
## 出招的人有属性攻击的(见 Entity.attack_elements), 打出去的时候并上它(见 Hitbox.elements)
@export var elements: Array[Element] = []
## 这一招自不自带它那个属性的附加效果(任务 77; 配置里怪物的一招的 element_effects, 普攻 / 技能都能写, 每一段都带着): 人物这一边的攻击不用写、带属性就自带;
## 怪物这一边(怪 / 小弟)的招写了才自带——打中了掷 combat.element.effects 里这种属性的那一块(火的灼烧 / 冰的霜冻和冻结 / 光的眩晕 / 暗的穿透魔法护盾,
## 段上自己写了同一种异常状态的不再掷, 见 BattleSpace._resolve)。不写 = 不自带, 异常状态照旧写在判定段的 ailment 上
@export var element_effects := false
## 背击 / 浮空的加成(%, 任务 78; 配置里判定段的 back / aerial, 技能和怪物的招的判定段都能写): 这一段打中了背对着攻击来的方向的目标(Hitbox.is_back_attack)/
## 空中的目标时, 伤害再乘 (1 + (character.json 的 combat.bonus + 这个) / 100)——在属强的后面、暴击的前面(见 Entity.damage_taken)。0 = 这一段自己不加
@export var back := 0.0
@export var aerial := 0.0
## 这一段带的持续伤害会暴击(任务 78; 配置里判定段的 dot_crit): 上了之后每一跳按上它的那一刻记下的暴击率 / 暴击伤害掷(见 Entity.apply_ailment / _dot_tick)。
## 不写 = 不暴击(和 DNF 老版本的异常状态一样)。只有持续伤害类的异常状态看它
@export var dot_crit := false
@export var knockback := 658.0
## > 0 时把目标击飞到空中
@export var launch := 0.0
## 这一下把目标放倒多久(秒, 见 down_time): 0 = 没写。写了 launch(击飞)又没写 down 的, 落地之后按 DEFAULT_DOWN 倒地
@export var down := 0.0
@export var hitstop := 0.05
## 技能表整理好的命中表现。同一段的所有目标共用，只读；空表沿用原来的白闪和命中声。
@export var impact: Dictionary = {}
## 目标受击硬直时间
@export var stun := 0.25
## 泄压技消耗整条资源，伤害不取当前温度档。
@export var discharge := false
## 单段近战 / 飞行物首次打穿无盾目标时获得的凝神。
@export var aim_gain := 0
## 追空专用凝神。命中已浮空的无盾目标才结算，使用单次脉冲的 aim_paid 去重。
var air_aim := 0
## 同一施放的原始各段共用的项链触发记录，换装失效，不存入资源模板。
var necklace_cast: Dictionary = {}
## 双珠共鸣的命中记录。接力跨段共享，牵引和增伤只记在末段。
var bond_cast: Dictionary = {}
## 衍生震波不参与项链与装备连携。原招同一施放的所有判定共用一次连携机会。
var branch := false
## 散件附带的原生回响只存于首段。衍生的近战与飞行物另记 affix_hit，不再给职业资源。
var affix_echo: AttackDef
var affix_hit := false
## 截下的飞行物由玩家击返，独立结算，不触发二次拦截。
var returned := false
var pull_to_owner := false
## 符文之语改型段的底材命中凭据，只随本次实战施放流转。
var base_words: Dictionary = {}
var gear_cast: Dictionary = {}
## 原生首领附伤的开窗信息。只记来源和命中过的目标，联动追加段永远为空。
var link_seed: Dictionary = {}
## 地面普攻和重击每次出手独用，贯穿或散射共用一次收招。
var reaction: Dictionary = {}
var afterwave: Dictionary = {}
## 判定生效期间的水平速度，负数后撤
@export var lunge := 0.0
## 出这一下的时候是不是霸体(配置里的 armor): 打到一半挨打不丢动作、不硬直、不击退(见 Entity.has_super_armor / take_hit)。
## 技能的每一段都带着, 怪物的攻击也可以带
@export var super_armor := false
## 取消点: 这一段开始后最早什么时候可以被取消(秒)。地面连击的段 / 跑攻(>= active_to, 不写 = active_to, 见 SkillDB._parse_step): 到了它才能接下一段 / 强制接技能,
## 也是后摇能用移动取消的最早时刻; 空中攻击 / 技能的动作只有后一种(SkillDB.attack: 技能不写 = 最后一段判定结束的时候)。
## INF = 这个动作的后摇不能取消(增益技能没写 cancel_from 的、写了 false 的技能, 见 SkillDef.cancel_from)。怪物的攻击不用它(0)。见 Player._tick_recovery
@export var cancel_from := 0.0
## 后面几段判定(多段技能)。每一段只看它自己的 active_from / active_to / box / damage ..., 动画和时长沿用第一段的。
## 故意不写成 Array[AttackDef]: 脚本里拿"自己这个类型的数组"当默认值, 脚本和这个数组就互相引用了, 4.7 退出时会报泄漏(4.3 不报)
@export var segments: Array = []
## 这一段来自哪个技能("" = 普通攻击 / 怪物的攻击)
@export var skill := ""
## 挥砍特效的颜色和大小(见 SlashFx)
@export var fx_color := Color(1.0, 0.97, 0.85)
@export var fx_size := 1.0
## 这一段放出去的那一刻放的特效(任务 44; ArtFx.parse 整理过的): 配置里判定段的 fx / 普攻那一段的 fx / 怪物一招的 fx.cast。
## 放在出招的人身上(跟着朝向翻), 由界面放(main.gd 听 Entity.fx_released)。空 = 这一段不自己放
@export var fx: Dictionary = {}
## 这一段打中了放的特效(技能 / 怪物一招的 fx.hit, 同一份的每一段都带着): 放在打中的地方。空 = data/fx.json 的 hit / crit
@export var fx_hit: Dictionary = {}
## 这一段放出去的时候放的音效(AudioDB.parse_sound 整理过的): 配置里普攻那一段的 sound / 怪物一招的 sound(只跟着第一段)。
## 空 = 人物的近身判定走 audio.json 的 swing, 别的不放
@export var sound: Dictionary = {}
## 这份动作数据的时间轴按它压缩过(> 1 = 更快), 动画也按它播(Entity._enter_state): 人物的动作按攻速 / 施放速度算,
## 时长、判定的起止都除以了它, 前冲速度乘了它(冲的距离不变)。怪物表里的攻击和没按速度算过的是 1
@export var speed := 1.0

# ---------------------------------------------------------------- 读条(任务 70)
## 读条时间(秒): > 0 = 这一招先站着读条这么久, 读完了动作才从头开始(判定的起止都从动作开始算, 不变)。按速度算过的秒数
## (人物在 SkillDB.attack / Player._cast_skill 里除以技能跟的那个速度, 怪物在 Monster._compress 里除以攻速)。0 = 没有读条。
## 配置里的 cast_time(人物的技能 / 怪物的一招都能写)。读条期间动不了, 挨了有受击反应的一下 / 被上控制类异常状态就断(见 Entity._tick_attack)
@export var cast_time := 0.0
## 读条期间霸不霸体(配置里的 cast_armor): -1 = 没写, 照旧(这一招的 armor、怪物自己的 super_armor、物理护盾); 0 = 读条期间不霸体(常驻霸体的怪也打得断);
## 1 = 读条期间霸体。读了条就不看了(动作期间照旧)。见 Entity.has_super_armor
@export var cast_armor := -1

# ---------------------------------------------------------------- 放出去的东西(技能的判定段 kind, 见 SkillDB)
## 这一段放出去的是什么: 不动的近身判定 Strike(普攻 / 技能的普通判定段), 飞行物, 持续区域, 召唤物, 还是增益(任务 73, 只有怪物的招有)。
## 都到了时刻交给 _release 放出去(Entity._release; 召唤物那一种人物在 Player._release 里放、怪物在 Monster._release 里放; 增益在 Monster._release 里放)
enum Kind { MELEE, SHOT, FIELD, SUMMON, BUFF }
@export var kind := Kind.MELEE
## 飞行物(shot): 飞多快(像素 / 秒)、最多飞多远(像素)、打中了穿不穿透(不穿 = 第一次命中之后就没)
## 怪物飞行物。spread 为两翼的纵深偏移 / 水平路程。returning 让单发在最远处折返一次。
@export var spread := 0.0
@export var returning := false
@export var shot_speed := 0.0
## 空中弹道每前进一像素降低多少高度。纵深斜率仍只由 spread 决定。
@export var descent := 0.0
@export var air_recoil := 0.0
@export var range := 0.0
@export var pierce := true
## 职业普攻。飞行物的命中上限和后续伤害百分比，0 个 = 原版按 pierce 判断。
@export var shot_shape := ""
@export var shot_targets := 0
@export var next_damage := 100
## 上下走射的移速比例、拉回代替推开、独立重击及定弦的资源规则（SkillDB.basic.styles）
@export var strafe := 0.0
@export var hook := false
@export var heavy := false
@export var riposte := false
## 本段近战命中实际扣血时削几格韧性，0 不参与。
@export var poise := 0
@export var steady := 0
@export var charge_cost := 0
## 持续区域(field): 持续几秒、每隔几秒结算一下、地面上的椭圆有多大(横向半径, 纵深半径)、中心在人物前面多远、跟不跟着人物走
@export var field_time := 0.0
@export var interval := 0.5
@export var radius := Vector2(219.0, 88.0)
## 怪物瞄准地面时，落点在施法开始时确定，保存在施法者一侧。
@export var targeted := false
@export var reach := 0.0
## 持续区域跟着施放者走。近战可选同样的规则，例如用肩膀撞人，原挥砍仍留在出手位置。
@export var follow := false
## 区域的判定只保留一个结算帧。空拍不随施法者带到下一条线。
@export var pulse_only := false
## 近身读招。空字符串是普通出招，delay 为延迟挥击，break 和 grab 不能格挡。
@export var threat := ""

func bypass_guard() -> bool:
	return threat in ["break", "grab"]
## 持续区域(field)的吸引(任务 66, 空间裂缝那一种): 每一下打中了把目标往区域的中心吸——给他一个朝着中心的击退速度(像素 / 秒), 按击退的规矩衰减;
## 霸体 / 浮空的不吸(倒在地上的照吸, 见 Entity.drag)。0 = 不吸
@export var pull := 0.0
## 这一段放出去的东西(近身判定 / 飞行物 / 持续区域)自己的画面(任务 66; Art.parse 整理过的: 图 / 序列帧 / 场景): 放出去的时候挂在它身上、跟着它走、
## 和它一起没, 近身判定的画面摆在它地上的范围的中心。空 = 各自程序画的占位(Hazard 子类的 _draw)。见 Hazard.mount_visual
@export var visual: Dictionary = {}
## 召唤物(summon): 召出来的是怪物表里的哪一种(人物的技能: 写了 ally 的召唤物; 怪物的招: 写了 underling 的小弟)、存在几秒
## (人物的那一种一定有期限; 小弟的 0 = 没有期限)、同时最多几只(人物的按技能算、超了最早的消失; 小弟按主人 + 这一种小弟算, 满了不补)、
## 生命是怪物表里的几倍
@export var monster := ""
@export var summon_time := 0.0
@export var summon_max := 1
@export var summon_hp := 1.0
## 小弟(怪物的招的 summon 段, 任务 72)主人死了留不留下: false = 跟着主人消失(不写), true = 留着, 要打死它房间才算清。人物的召唤物不看它
@export var summon_stay := false

# ---------------------------------------------------------------- 增益段(任务 73)
## 这一段放出去的是增益(kind = buff): 不打人, 到了时刻给自己(target 不写 / "self")或者脚底在自己周围这个地上的椭圆里的同队实体("allies", 自己也算)上增益 / 回血。
## 半径是 [横向, 纵深](像素), 椭圆的中心在自己的脚底
@export var buff_allies := false
@export var buff_radius := Vector2(438.0, 176.0)
## 给目标上的增益 {"name", "time": 持续几秒, "stats": {属性键: 数值}(键同减益 / 人物的增益, 见 ItemDB.STAT_INFO), "armor": 这段时间霸不霸体,
## "shield": 给目标挂上的护盾(任务 81, CharacterDB.ShieldSpec 的列表, 写法 / 盾值同怪物条目的 shield; 持续 = time, 盾值跟着生命放大见 scale_shields)};
## 空的 = 这一段只回血
@export var buff: Dictionary = {}
## 回目标最大生命的百分之几(> 0); 0 = 不回血
@export var heal := 0.0

# ---------------------------------------------------------------- 技能等级(任务 73)
## 这一招的等级(配置里的 level): > 0 = 写了几级就是几级, 0 = 不写, 跟怪物的等级。只记在第一段上(anim / duration 那些一样是整招的)
@export var skill_level := 0
## 按等级写的数值(配置里写成 [1 级的值, 每级加多少]): 没写成对的 damage / 持续伤害的每秒百分之几记 -1, 写了的记"每级加多少"(>= 0);
## 减益 / 增益的 stats 里写成了对的键记在 *_steps 里(键 -> 每级加多少, 可以是负数: 减益越高级越狠)。
## 进了地牢由 Monster.scale_level 按这一招的等级算出来、算完清掉(那以后就是普通的数); 没算之前 scale_damage 不动它们(它们不乘地牢的整体倍率)
@export var damage_step := -1.0
@export var ailment_step := -1.0
@export var debuff_steps: Dictionary = {}
@export var buff_steps: Dictionary = {}
## 打中了再给目标上的减益(几级的技能就是几级的值): {"name", "time", "stats": {键: 数值}}; 空的 = 这一段没有减益
@export var debuff: Dictionary = {}
## 这段命中可消费的减益与对应效果，按目标独立判定，绝不向技能原表回写（见 Entity.take_hit）。
@export var finish: Dictionary = {}
## 打中了再掷发动几率、上了就挂在目标身上的异常状态(几级的技能就是几级的值): {"kind", "chance"(百分数), "time"(秒), "damage"(每秒掉攻击力的百分之几, 持续伤害才有),
## "level"(异常等级, 不写 = 施放者当时的等级)}; 空的 = 这一段没有异常状态(见 SkillDB.ailment / MonsterDB / Entity.apply_ailment)
@export var ailment: Dictionary = {}
## 空中技能(配置里的 air): 在空中放的时候动作期间停在空中(hover, 滞空) / 很快落地(land)
@export var hover := false
@export var land := false
## 空中重击：沿用 land 下落，判定时间轴从落地算起（见 Player._tick_attack）。
@export var plunge := false
## 在空中放 land 的动作时往下落的速度(像素 / 秒)
const LAND_SPEED := 4114.0

## 配置里写的属性(ItemDB.ELEMENTS 的 id: fire / ice / light / dark) -> Element; 不认识的是 NONE
static func element_of(id: String) -> Element:
	var i := ItemDB.element_index(id)
	return (i + 1) as Element if i >= 0 else Element.NONE

## 这个属性的 id(ItemDB.ELEMENTS 里的一个); 无属性的是 ""
static func element_id(e: Element) -> String:
	return "" if e == Element.NONE else str(ItemDB.ELEMENTS[e - 1])

## 几种属性并进 out(已经在里面的不重复加)。out 和 more 都是 Element 的数组; 并完各自再 sort() 一次才是属性的次序(见 Hitbox.elements / Player._collect_attack_elements)
static func add_elements(out: Array[Element], more: Array) -> void:
	for e in more:
		if not out.has(e):
			out.append(e)

## 配置里的 element(技能 / 怪物的一招: 这一招是什么属性)/ attack_element(属性攻击的来源——装备 / 被动技能 / 特性 / 增益, 任务 82), 都是可选的:
## 一种写成 "fire", 几种写成 ["fire", "ice"](ItemDB.ELEMENTS 里的 id)。不写(v 是 null)= 没有; 写错了的各报一条(fail)、不收——不认识的属性、
## 不是文字的项、空的数组(至少要写一种)。不是数组 / 文字的也当成一种报(写错了的招照老话报)。收到的去重、按属性的次序排。
## none 是"不写的时候是什么"的说法, 报错里带着(招的属性不写是"无属性", 来源不写是"没有")
static func parse_elements(v, where: String, fail: Callable, key := "element", none := "不写 = 无属性") -> Array[Element]:
	var out: Array[Element] = []
	if v == null:
		return out
	var list: Array = v if v is Array else [v]
	if list.is_empty():
		fail.call("%s 的 %s 至少要写一种属性(%s): '[]'" % [where, key, none])
	for item in list:
		var e := element_of(str(item)) if item is String else Element.NONE
		if e == Element.NONE:
			fail.call("%s 的 %s 只能是 %s(%s): '%s'" % [where, key, str(ItemDB.ELEMENTS), none, str(item)])
		elif not out.has(e):
			out.append(e)
	out.sort()
	return out

## 被挑飞(launch > 0)、又没写 down 的一下: 目标落地之后倒地这么久(秒)。被挑飞的总要落地躺一会儿(和 DNF 一样)
const DEFAULT_DOWN := 0.8

## 这一下让目标倒地多久(秒): 0 = 不倒地。写了 down 用它; 没写、但是击飞的按 DEFAULT_DOWN(落地之后才倒, 见 Entity.take_hit)
func down_time() -> float:
	if down > 0.0:
		return down
	return DEFAULT_DOWN if launch > 0.0 else 0.0

## 这一段在地上的范围(任务 64, 见 HitArea): 配置里写了 area 用它; 持续区域 = 它自己的椭圆(中心就在它身上, 见 Field);
## 近身判定 / 飞行物没写 = 矩形, 横向照 box 的 [向前距离, 向前长度], 纵深是人物表的 combat.area.depth、以脚底为中点。
## 没写的那块每次新拼, 所以判定框第一次问到的时候取一次留着(Hitbox.ground)
func ground_area() -> HitArea:
	if area != null:
		return area
	if kind == Kind.FIELD:
		return HitArea.ellipse(0.0, 0.0, radius.x, radius.y)
	var depth := CharacterDB.hit_depth()
	return HitArea.rect(box.position.x, -depth * 0.5, box.size.x, depth)

## 按一份属性表新建一段(测试 / 普攻的动作 / 陷阱用): 键 -> 值。数组类型的字段(elements 这些有类型的数组)要往它自己那份里并——set() 塞一个普通数组进有类型的数组是塞不进去的
static func make(props: Dictionary) -> AttackDef:
	var def := AttackDef.new()
	for key in props:
		var own = def.get(key)
		if own is Array and props[key] is Array:
			own.assign(props[key])
		else:
			def.set(key, props[key])
	return def

## 这一段和后面几段一起复制一份(每一段都是新的对象): 改这一份不碰原数据。
## Resource.duplicate() 只复制自己, segments 里的那几段不保证是新的; 怪物生成时用它(Monster.apply_def), 进地牢才好按难度改每一段
func copy_all() -> AttackDef:
	var first := duplicate() as AttackDef
	first.segments = []
	for seg in segments:
		first.segments.append((seg as AttackDef).duplicate())
	return first

## 这一段和后面几段的伤害都乘 k(四舍五入): 地牢按等级 / 难度加强怪物用(Room._scale_monster)。
## 段上持续伤害的每秒百分之几也乘 k(百分数不取整, 取整会把小数值抹成 0)。
## 写成了对的数值(任务 73)不动: 它们按自己这一招的等级算(apply_level), 不乘这个整体的倍率
func scale_damage(k: float) -> void:
	if damage_step < 0.0:
		damage = roundi(damage * k)
	if ailment_step < 0.0 and not ailment.is_empty() and ailment.has("damage"):
		ailment = ailment.duplicate()
		ailment["damage"] = float(ailment["damage"]) * k
	for seg in segments:
		(seg as AttackDef).scale_damage(k)

## 按等级 lv 把写成了对的数值算出来(任务 73, Room.scale_monster 调): 1 级的值 + 每级加多少 x (lv - 1)。
## 伤害 / 持续伤害的每秒百分之几算出来再乘 k(难度的倍率——地牢按等级加强的那一份它们不吃, 见 scale_damage); 减益 / 增益的属性值不乘。
## 算完就清掉"写成了对的"的记号: 再算一遍不会叠上去
func apply_level(lv: int, k := 1.0) -> void:
	var n := float(maxi(lv, 1) - 1)
	if damage_step >= 0.0:
		damage = maxi(0, roundi((float(damage) + damage_step * n) * k))
		damage_step = -1.0
	if ailment_step >= 0.0 and not ailment.is_empty() and ailment.has("damage"):
		ailment = ailment.duplicate()
		ailment["damage"] = (float(ailment["damage"]) + ailment_step * n) * k
		ailment_step = -1.0
	if not debuff.is_empty() and not debuff_steps.is_empty():
		debuff = _at_level(debuff, debuff_steps, n)
		debuff_steps = {}
	if not buff.is_empty() and not buff_steps.is_empty():
		buff = _at_level(buff, buff_steps, n)
		buff_steps = {}

## 这一段增益带的护盾(任务 81)的盾值乘 k(四舍五入, 至少 1): 和怪物条的盾值一样, 进了地牢跟着生命放大(Room.scale_monster → Monster.scale_shields)。
## 按次数的盾没有盾值, 不动; 后面几段的也乘。换成新的一份(整块的副本 + 每个护盾的副本), 不碰怪物表里的那一个。
## 会叠上去: 和 scale_damage 一样, 一只怪刷出来的时候只调一次
func scale_shields(k: float) -> void:
	for seg: AttackDef in [self] + segments:
		if seg.kind != Kind.BUFF or seg.buff.is_empty() or not seg.buff.has("shield"):
			continue
		var grown: Dictionary = seg.buff.duplicate()
		var copies: Array[CharacterDB.ShieldSpec] = []
		for s: CharacterDB.ShieldSpec in seg.buff["shield"]:
			var amount: SkillDef.Scaled = null
			if s.amount != null:
				amount = CharacterDB._fixed(float(maxi(1, roundi(s.amount.at(1) * k))))
			copies.append(s.copy(amount))
		grown["shield"] = copies
		seg.buff = grown
## 减益 / 增益的那一块在 n 级之后的样式(apply_level 用): stats 里写成了对的键加上 每级加多少 x n, 别的照抄
static func _at_level(block: Dictionary, steps: Dictionary, n: float) -> Dictionary:
	var grown := block.duplicate()
	var stats: Dictionary = (block["stats"] as Dictionary).duplicate()
	for key in steps:
		stats[key] = float(stats.get(key, 0.0)) + float(steps[key]) * n
	grown["stats"] = stats
	return grown
