class_name MonsterDB
extends RefCounted
## 怪物表(data/monsters.json)的读取、校验、查询和生成。只放数据, 不依赖场景节点。
##
## 一招可写 threat，限整招都是近身段。delay 延迟挥击，break 破防，grab 抓取。
## 前摇下限在实战出招时由 AttackTell 处理，数据表和后续各段的相对间隔保持原样。
## 加载完整配置后校验掉落表里反向引用的首领和补给来源，避免依赖成环。
## 配置文件的结构:
##   monsters  每种怪物一份字典(字段见下)。想加一种怪物: 往 monsters 里加一份;
##             画面另做一个场景(根节点带 Monster 脚本, 里面是影子 / 动画 / 包围盒), scene 不写时用 res://scenes/<id>.tscn
##   ai        可选(任务 74): 怪物走位的全局规矩(站位的排数 / 间隔、包抄、远程怪斜着退的开关), 写法见下面字段列表的末尾
##
##   id, name         name 写英文: 英文原文就是翻译键, 别的语言写在 data/i18n/monsters.csv(见 I18n), 显示的时候才翻译
##   scene            可选: 画面用的场景; 不写是 res://scenes/<id>.tscn
##   spine            可选(任务 53): Spine 骨骼动画, 一份骨架上切动作(写法见 Art 的文件头: file / atlas / anims / loop / scale / offset / flip / bounds)。
##                    写了它的怪可以不做场景(生成一个光杆节点); 做了场景的是退回去用的那一份。骨架里要有 idle / move、受击 / 死亡 / 倒地 / 起身 和每一招的 anim
##   picture          可选(任务 65): 一张透明底的图当这只怪的画面(生成出来的怪物图), 不用做场景、不用切序列帧——站 / 走 / 出招 / 受击 /
##                    倒地 / 起身 / 死亡都是程序动出来的(见 PictureAnim 的文件头)。一段路径, 或者一个对象(只有 image 必写):
##                    {"image": "res://assets/monsters/sylvana/spore_moth.png",      图(朝右画的全身, 底边中点 = 脚底; 透明底)
##                     "scale": 0.5,                          图是游戏里的几倍就写几分之一(2 倍的图写 0.5; 不写 1)
##                     "motion": "fly",                       怎么动: ground 在地上走 / fly 悬在半空 / plant 扎在地上(不写是 ground)
##                     "lift": 110,                           悬在半空的离地多高(像素 >= 0; 图的底边抬起来, 脚底 / 影子 / 受击圆还在地上)
##                     "offset": [0, 0], "flip": false,       画面挪多少像素(朝右时 x 向前)/ 图本来朝左
##                     "bounds": [-66, -219, 132, 219]}       受击框固定成这一块([x, y, 宽, 高], 脚底为原点、朝右时的样子; 不写 = 图里非透明的那一块)
##                    受击框不跟着画面的晃动走。写了它的怪可以不做场景(生成一个光杆节点); 做了场景的是退回去用的那一份。
##                    图不存在 / 写坏了: 报一条、当没写(退回占位精灵图); 和 spine 都写了只用 spine
##   ally             可选, true = 这种怪是召唤物: 站在人物这边替人物打, 由技能的 summon 段召出来(data/skills.json, 见 SkillDB / Summon)。
##                    这样的怪不刷在地牢里(地牢的刷怪表里写了报错), 不用写 cost, 场景的根节点带 Summon 脚本
##   underling        可选(任务 72), true = 这种怪是小弟: 站在怪物这边, 由别的怪的招里的 summon 段召出来(见下面 kind 的 summon 和 Underling)。
##                    和召唤物一样不刷在地牢里(刷怪表里写了报错, 也不能当 Boss), 不用写 cost, 场景的根节点带 Underling 脚本; ally 和 underling 只能写一个
##   hp               1 级时的生命(>= 1)。进了地牢再按地牢的等级和难度加强(见 Room._scale_monster)
##   cost             怪物值(>= 1 的整数): 这种怪占房间多少怪物值。房间的怪物值 = 每个单元的怪物值(地牢的 monster_budget, 不写 100)
##                    x 房间的单元数, 一个房间里刷几只按它算(见 GameData.DungeonDef.roll_room); 越强的怪占得越多。
##                    召唤物(ally)/ 小弟(underling)用不上, 可以不写
##   hp_bars          可选: 生命条分几层(>= 1 的整数), 不写是 1。生命很多的大怪一条画不下, 分成几层、一层一种颜色, 上面几层先掉
##                    (画法见 MonsterTag / HUD 的大血条, 每一层填了多少见 Monster.hp_row_fill)
##   move_speed       可选: 移动速度(像素 / 秒, >= 0), 不写是 0(挪不动)。要一种怪真的不走(扎在地上的植物那种: 不追 / 不游走 / 不占站位 / 不退)写下面 ai 的
##                    "walk": false, 别只把移速写成 0——那样的怪照样占着站位不去、远程的照样想退
##   def / mdef       可选: 物理防御 / 魔法防御(>= 0), 不写是 0。受到的物理 / 魔法伤害按它减免(见 Entity.damage_taken), 减防的减益加在这上面
##   armor            可选, true = 一直霸体: 被打中照样掉血, 但动作不停(不硬直、不击退、不击飞, 见 Entity.has_super_armor)。不写是 false
##   shield           可选, 这种怪一直带着的护盾(任务 48 / 54): "physical"(物理护盾: 吸收物理伤害、霸体)/ "magic"(魔法护盾: 吸收魔法伤害,
##                    魔法那一下的受击反应 / 控制类异常状态 / 减益对它无效, 魔法的持续伤害不掉血)/ 写成数组 ["physical", "magic"] 两种都有——
##                    这几种写法盾值用默认值(character.json 的 combat.shield); 带盾值的写成 {"kind": "physical", "amount": 300}(盾值 > 0, 1 级时的,
##                    进了地牢跟着生命放大)。按次数的盾(任务 80)写成 {"kind": "magic", "hits": 次数}(>= 1 的整数: 挡几下, 每一下整个挡下; amount 和 hits 只能写一个,
##                    次数不跟着放大); 多层的再加 "layers": 层数(>= 1 的整数, 不写 = 1)。最后一层用完护盾才碎, 规则见 Entity.gain_shield。写错了报错、那一种不收; 不写 = 没有护盾
##   res              可选: 属性抗性 {"fire": 20, "ice": -10, ...}(键见 ItemDB.ELEMENTS: fire / ice / light / dark): 挨的这一种属性的攻击按它减免
##                    (见 Entity.damage_taken), 负数 = 怕这一种属性。不写 = 全是 0; 减抗的减益(res_fire ...)加在这上面
##   ailment_resist   可选: 异常状态抗性(点数, 可以是负数), 不写是 0。别人给它上异常状态的几率、身上持续伤害每一跳的伤害按它减免; 到了 200 免疫
##                    (和 DNF 一样, 见 AilmentDB.chance)
##   immune            可选: ["freeze", "stun", ...] 对这几种异常状态绝对免疫(data/ailments.json 里的 id; 和 DNF 的某些怪物免疫冰冻一样)
##   footprint        可选: 脚底占地 [宽, 纵深](都要 > 0), 只用于地形卡位; 不写是 [66, 33]
##   hurt_radius      可选(任务 64): 受击圆的半径(像素, > 0), 圆心 = 脚底。别人的攻击 / 技能在地上的范围(下面判定段的 area)碰到它才打得着
##                    (见 HitArea / Hitbox.reaches); 不写是占地(footprint)宽度的一半
##   attack           可选: 普攻。不写 = 没有普攻, 只靠技能打架(两个都没有 = 这种怪不会攻击)。
##   skills           可选: 技能, 每个一份字典, 按配置里的顺序。普攻和技能是同一种东西(一招 = 动作 + 若干判定段), 下面的字段两边都能写:
##       anim             可选: 用哪个动画, 不写是 attack(场景里要有它, 还有 idle / move / hurt / dead / down / get_up)
##       duration         可选: 整个动作多长(秒, > 0), 不写是 0.4
##       lunge            可选: 判定生效期间的前冲速度(像素 / 秒, >= 0), 不写是 0
##       armor            可选, true = 出这一招的时候霸体(挥到一半挨打不丢动作); 不写是 false
##       magic            可选, true = 这一招是魔法伤害(魔法型的怪): 伤害按魔法攻击力算, 目标按魔法防御力减免; 不写是物理伤害
##       cast_time        可选(任务 70), 读条时间(秒, > 0): 出这一招先站着读条这么久, 读完动作才开始(判定的起止照旧从动作开始算); 不写 = 没有读条。
##                        按攻速算(中了霜冻读得慢, 见 Monster._compress)。读条期间挨了有受击反应的一下 / 被上了控制类异常状态就断: 这一招没出来, 冷却照走。
##                        精英 / Boss 读条的时候 HUD 顶上报一条"某某 正在施放 某技能"(普通怪只有姿势)
##       cast_armor       可选(任务 70), 读条期间霸不霸体, 要和 cast_time 一起写: true = 读条期间霸体(挨打不断)/ false = 读条期间不霸体
##                        (常驻霸体(armor)的 Boss 读条时也打得断)。不写 = 照这一招的 armor 和怪自己的 armor
##       element          可选: 这一招的伤害是什么属性: fire / ice / light / dark(和 DNF 的属性攻击一样), 不写 = 无属性; 任务 82 起能写几种(数组)。
##                        这一招的每一段都是这些属性, 伤害减完防御之后、乘暴击之前乘 (1 + (怪的属强 - 人物的属抗) / 220)(见 Entity.damage_taken)——
##                        几种属性的按差值最高的那一种算(DNF 的多属性攻击吃最高的属强)。写错了报错并按无属性算
##       element_effects  可选(任务 77), true = 这一招自带它的属性的附加效果(character.json 的 combat.element.effects: 火有几率灼烧 / 冰有几率霜冻、小几率冻结 / 光有几率眩晕 /
##                        暗有几率穿透魔法护盾; 打灼烧中的目标暴击率也加火的那几点): 和人物这一边的带属性攻击一个规矩, 每一段都带, 判定段上自己写了同一种异常状态的不再掷
##                        (见 BattleSpace._resolve)。不写 = 不自带, 异常状态照旧写在下面判定段的 ailment 上(真表里的招都是这样)。
##                        要和 element 一起写: 写了 true 却没有属性(没写 element / 写坏了)报一条、当没写。召唤物(ally)站在人物这边, 它的招本来就自带, 写不写都一样
##       sound            可选(任务 44): 出这一招的时候放的音效(一段 sound, 写法见 AudioDB 的文件头); 不写不放(人物的招才有 audio.json 的默认)
##       fx               可选: {color: 特效的颜色(#rrggbb), size: 特效的大小(> 0)}: 飞行物 / 持续区域照它画; 不写是白色、1。
##                        还能写两段特效(也可用 @名字 引用 fx.json，判定段的 fx 同理。任务 44; 一段特效 = 一个 visual, 写法见 Art 的文件头, 再能写 time / facing, 见 ArtFx):
##                        cast: 这一招的第一段判定放出去的时候在怪物身上放一次; hit: 这一招的每一段打中了, 在打中的地方放一次
##     普攻的判定段有两种写法(二选一):
##       单段(和原来一样): active_from / active_to(判定的起止时间, 秒, 0 <= from < to <= duration; 不写是 0.1 / 0.2)和下面 hits 里的
##                         box / area / damage / knockback / launch / down / hitstop / stun(意思一样, 就一段近身判定)
##       多段: hits         判定段的数组, 写法同人物的技能(data/skills.json 的 hits), 数值是普通的数(怪物的招没有等级)。
##                         写了 hits 就不能再写单段的那几个键(报错)
##     技能的判定段只能写 hits, 至少一段。判定段在时间上不能重叠(近身判定占着 from ~ to, 别的只占 from 那一瞬间)。每段是一个"打出去的东西":
##       kind             可选: "melee"(不写)不动的近身判定区(放出去就不跟着怪物走) / "shot" 飞行物 / "field" 持续区域 / "summon" 召小弟(任务 72, 字段见下面 summon) /
##                        "buff" 增益(任务 73, 字段见下面 buff)
##       from / to        from: 这一段什么时候生效(秒, 从动作开始算, <= duration); to: 近身判定没了的时刻(> from, <= duration), 别的只写 from
##       box              近身判定 / 飞行物的判定框, 必填: [向前距离, 离地高度, 向前长度, 高度](后两个 > 0), 相对怪物的脚底(飞行物的相对它自己)。
##                        高度那两个管打多高(要和目标身体的高度重合); 横向那两个在不写 area 时也是地上的范围的横向
##       area             可选(近身判定 / 飞行物; 任务 64): 这一段在地上的范围, 目标的受击圆(圆心 = 脚底)碰到它才打得着。三种写法挑一种:
##                        {"rect": [向前距离, 纵深偏移, 向前长度, 纵深]} 矩形 / {"circle": [向前距离, 纵深偏移, 半径]} 圆 /
##                        {"ellipse": [向前距离, 纵深偏移, 横向半径, 纵深半径]} 椭圆(相对脚底, x 向前、y 向屏幕下方为正; 长度 / 纵深 / 半径 > 0)。
##                        不写 = 矩形: 横向照 box, 纵深是人物表的 combat.area.depth(一格)、以脚底为中点。持续区域的范围就是它自己的 radius / reach(不能再写 area)
##       damage           可选: 伤害(100 攻击力时的整数, >= 0), 不写是 10; 也能写成 [1 级的值, 每级加多少](任务 73, 见下面"按等级写的数值")
##       knockback / launch / down / hitstop / stun   可选(>= 0), 不写取 AttackDef 的默认值(down 不写是 0: 击飞的落地后按默认时间倒地,
##                                    不击飞只写 down = 当场放倒, 见 AttackDef.down_time)
##       back / aerial    可选(任务 78, >= 0 的百分数): 背击 / 浮空的加成——这一段打中了背对着攻击来的方向的目标(判定框挂着的那个和目标的朝向相同)/
##                                    空中的目标时, 伤害再乘 (1 + (character.json 的 combat.bonus + 这个) / 100): 在属强的后面、暴击的前面(见 Hitbox.back_mult / aerial_mult)。
##                                    不写是 0。近身 / 飞行物 / 持续区域的段能写, 召小弟 / 增益的段不能
##       dot_crit         可选(任务 78): true = 这一段带的持续伤害会暴击——每一跳按上它的那一刻记下的暴击率 / 暴击伤害掷(见 Entity.apply_ailment / _dot_tick)。
##                                    不写 = 不暴击(陷阱 / 可破坏物没有这个开关, 永远不暴击)
##       debuff           可选(近身 / 飞行物 / 持续区域都行): 打中了给目标上的减益 {"name": 英文名(翻译键), "time": 持续几秒(> 0),
##                                    "stats": {属性: 数值}}, 属性键同增益(ItemDB.STAT_INFO), 一般是负数(-30 的移速 = 慢 30%);
##                                    同名的减益不叠加, 规则见 Entity.apply_debuff。人物的 _refresh_stats 会把它并进能力
##       ailment          可选(近身 / 飞行物 / 持续区域都行): 打中了再掷发动几率、上了就挂在目标身上的异常状态 {"kind": data/ailments.json 里的 id,
##                                    "chance": 发动几率(%), 不写 100, "time": 持续几秒(> 0), "damage": 持续伤害每秒掉攻击力的百分之几(持续伤害必填),
##                                    "level": 异常等级(不写 = 怪物自己的等级)}, 字段的意思和规则见 AilmentDB 的文件头
##     field 可选 targeted。true 时读条开始就锁定目标脚下，须为带读条招式的首段，不与 reach / follow 共用。
##     shot(飞行物, 见 Projectile): speed 飞多快(像素 / 秒, > 0) / range 最多飞多远(像素, > 0) / pierce 可选(false = 打中第一个目标就没; 不写 = 穿过去)
##                        spread 在 (0, 1] 内时额外发两枚侧弹，每前进一像素向前后排各偏这么多像素。同一轮只判一次。
##                        returning 为 true 时到射程或场地边缘折回，必须贯穿，不能与分路同时使用。
##     field(持续区域, 见 Field): time 持续几秒(> 0) / interval 可选: 每隔几秒结算一下(秒, > 0), 不写是 0.5 /
##                  radius [横向半径, 纵深半径](像素, 都 > 0) / reach 可选: 椭圆的中心在怪物前面多远(>= 0), 不写是 0(就在它脚下) / follow 可选: true = 跟着怪物走
##                  pull 可选(任务 66): 每一下打中了把目标往区域的中心吸多快(像素 / 秒, >= 0; 霸体 / 浮空的不吸, 倒在地上的照吸, 见 Entity.drag)
##     summon(小弟, 任务 72, 见 Underling): from 那一刻在怪物身边召出一只小弟, 替它打(队伍 = 怪: 打人物和人物的召唤物, 别的怪的招从它身上穿过去)。
##                  小弟的等级 / 难度跟主人, 按房间的规矩加强生命和攻击(Room.scale_monster); 算这个房间里的怪, 门要等它也没了才开;
##                  被打死按它自己在怪物表里的那一行给经验和掉落(多半写成不给: 会被反复召出来的东西不该是刷经验的地方, 和 DNF 一样)
##       monster         小弟的 id(怪物表里写了 "underling": true 的那一种), 必填
##       time            可选: 存在几秒(> 0), 不写 = 没有期限(到死 / 主人死了为止)
##       max             可选: 这个主人同时最多带几只这一种小弟(>= 1 的整数), 不写是 1; 满了这一段就什么都不召(死了一只才补, 不会把活着的换掉)
##       hp              可选: 生命是小弟在怪物表里的几倍(> 0), 不写是 1
##       stay            可选: true = 主人死了它留着(要打死它房间才算清); 不写 = 跟着主人一起消失(不算被打死, 什么都不留)
##       这一段没有伤害 / 判定框 / 减益 / 异常状态(小弟拿自己的攻击打), 也不用够得着人物(_move_reaches): 横向距离只看技能自己的 range
##     buff(增益, 任务 73, 见 Monster._support): from 那一刻给自己 / 周围的同队上增益、回血。这一段不打人, 不用够得着人物; 和别的段一样到了时刻放
##       target         可选: "self"(不写)只给自己 / "allies" 自己 + 脚底在自己周围那个地上的椭圆里的同队实体(同一个房间的、活着的; 别的怪和它们的小弟都算)。有难度战术时仅开启配合的难度支援同伴。
##       radius         可选(只有 allies 用得上): [横向半径, 纵深半径](像素, 都 > 0), 椭圆的中心在自己的脚底; 不写是 [438, 176]
##       buff           可选: 给目标上的增益 {"name": 英文名(翻译键, 落到目标身上时头顶飘一下), "time": 持续几秒(> 0),
##                                    "stats": {属性: 数值}, "armor": true = 这段时间霸体}。属性键同减益(ItemDB.STAT_INFO), 一般是正数:
##                                    攻击力 atk / matk(怪物是加减点数: +20 = 多打两成)、防御 def / mdef、移速 / 攻速 move_speed / attack_speed(百分比)、
##                                    命中 / 回避 hit / evasion、暴击 crit(物理 / 魔法都加)、属抗 / 异常抗性。同名的增益不叠加(再上一次时间取长的、属性换成新的)
##                 还能带 "shield"(任务 81): 给目标挂上的护盾, 写法同怪物条目的 shield("physical" / "magic" / 数组 / {"kind", "amount" 或 "hits", "layers"},
##                                    盾值是固定的数、进了地牢跟着生命放大), 持续 = 增益的 time; 只带护盾的增益也行(stats 可以不写)
##       heal           可选: 回目标最大生命的百分之几(> 0); 满血的不回
##       buff 和 heal 至少写一个。这一段没有伤害 / 判定框 / 减益 / 异常状态 / visual(写了报错), 可以带 fx。
##       怪物不会白放: 范围里没有一个目标回得了血 / 身上还没有这个增益 / 增益带的护盾被打掉过, 这一招就不出(带着的不再刷新, 到时间没了才再上; 见 Monster._worth_it)
##       按等级写的数值(任务 73): damage、ailment 的 damage、debuff / buff 的 stats 里的值可以不写普通的数, 写成 [1 级的值, 每级加多少]——
##                        进了地牢按这一招的等级算(1 级的值 + 每级加多少 x (等级 - 1)), 伤害类的不再乘地牢按等级加强的那个倍率(难度的倍率照乘),
##                        属性值不乘任何倍率。召唤物(ally)的招不能这么写(它的伤害照抄人物的攻击力, 报错)
##       fx               可选(写在 hits 的判定段上; 任务 44): 这一段放出去的那一刻在怪物身上放一次的特效(一段特效, 写法同上面 fx 的 cast)。
##                        普攻的单段写法里 fx 是一招的那个对象, 判定段的特效写在它的 cast 里
##       visual           可选(任务 66): 这一段放出去的东西(近身判定 / 飞行物 / 持续区域)自己的画面, 写法同人物的技能(data/skills.json 判定段的 visual,
##                        见 SkillDB 的文件头); 写了它那个东西不再画程序画的占位。普攻的单段写法里也能写(近身判定的画面正中对在地上的范围的中心、地面上)
##   技能另外有:
##       name             可选: 英文名(翻译键), 出招的时候头顶飘一下; 不写不飘
##       cooldown         可选: 冷却(秒, >= 0), 出了这一招之后至少过这么久才能再出; 不写是 5
##       range            可选: [最近, 最远](像素, 0 <= 最近 < 最远): 目标(人物)的横向距离在这个范围里才会用它; 不写是 [0, attack_range]
##                        (这种怪不写 attack_range 的, 按它最长的那一招算, 见下面 attack_range)——不打人的招(只有召小弟 / 增益段的)不写 = 不限距离
##       weight           可选: 和别的能出的招(普攻的权重是 1)一起抽签时的权重(> 0), 不写是 1
##       level            可选(任务 73): 这一招的等级(>= 1 的整数)。不写 = 跟怪物的等级(进了地牢就是地牢的等级); 写了几级就是几级。
##                        只对写成了对的数值有用(见上面"按等级写的数值"): 这一招写了等级的, 它的判定段上不写 level 的异常状态也按这一招的等级算。
##                        普攻也能写
##       trigger          可选(任务 73): 触发条件, 写了的招要条件满足才出得了(写了的几条要同时满足; 和 DNF 的狂暴 / 反击 / 追打 / 无色感应一个意思):
##          hp_below        自己的生命低于百分之几才出(狂暴): > 0 且不超过 100
##          ally_hp_below   自己或者同一个房间里的同队实体里有一只的生命低于百分之几才出(给同伴回血那种)
##          foe_airborne    true = 目标在空中才出(跳起来 / 被挑飞的都算; 追打)
##          foe_down        true = 目标倒在地上才出(追打; 起身无敌的不算)
##          on_hit          挨了对方一下之后这么多秒内才出(反击): 秒数(> 0)或者 true(= 1 秒)。进了硬直的, 硬直完了才出得了手——窗口要从挨打那一刻算够长
##          foe_cast        对方放了技能之后这么多秒内才出(无色感应那种: 人物的技能真放出去的那一刻算, 普攻不算): 秒数(> 0)或者 true(= 1 秒)
##          chance          条件满足的时候出的几率(%): > 0 且不超过 100, 不写 100。带事件的(写了 on_hit / foe_cast)每来一次事件掷一次,
##                          不带的在条件从不满足变成满足的那一刻掷一次(一直满足着不重复掷)
##          priority        true(不写)/ false: 条件满足的时候先出它——不和普攻 / 别的招抽签(几个都满足的按权重抽), 也不等两次出手之间的间隔
##                          (attack_cooldown); false = 只是多一个条件, 照旧抽签、照旧等间隔
##          触发的招照旧要冷却好了、横向距离合适; 打人的还照旧要够得着人物的受击圆。至少写一条
##     出招的规则(和 DNF 一样, 怪物按冷却和距离决定出哪一招)见 Monster._pick_move: 目标的受击圆在自己的纵深范围里(Monster._depth_reaches)、冷却好了、
##     横向距离合适的招里按权重抽一个; 不在纵深范围里先凑纵深(见 Monster._tick_behavior)。写了触发条件的招另看 trigger(条件满足又写了 priority 的先出)。
##     出不了手的空当怎么站(站位)见下面 ai 的"站位"
##   attack_range     可选: 普攻出的条件之一——目标离自己的横向距离不超过它(另外还要招够得着目标的受击圆, 见 Monster._move_reaches);
##                    站位的横向距离按它的 7 成半算, 技能不写 range 时的默认值也是它。不写 / 写坏了的(报一条)按自己最长的一招算(任务 75, 见 _longest_reach):
##                    每一招打人的头一段是近身判定的, 取它地上的范围的远端(矩形 / 圆 / 椭圆都认)里最大的, 加人物表的 combat.area.hurt_radius——
##                    也就是招够得着的最远脚距; 一招近身的都没有是 165(老的默认值)。写了的用写的
##   aggro_range      可选: 玩家横向距离小于它时追击, 不写是 1152
##   attack_cooldown  可选: 两次出手之间的间隔(秒, >= 0), 普攻和技能都算; 不写是 1.2
##   squad            可选，勇士起的队内分工。guard 守护正在瞄准的射手，medic 施救负伤的同伴。重型怪沿用 ram。
##   ram              可选，布尔值。冒险起可被引向裂墙和冰柱，默认关闭。
##   keep_distance    可选: 远程怪: 追击的时候走到离目标这么远(横向像素)就停下, 被逼到它的 6 成以内就往后退(见 Monster._tick_behavior);
##                    不写是 0(贴身打)。往后退是斜着退(横向 + 纵深一起让, 任务 74): 先往场地里纵深空得多的一边让, 让到自己的招够不着目标了(再让就打不着了)
##                    就只横向退; 贴到地面的边了也只横向退, 横向也退不了(被逼到角上)就顺着边往另一头让; 退开了再凑回目标的纵深上出手。
##                    只横向退(老的样子)把顶层的 ai.dodge 写成 false
##   ai               可选(任务 74): 这种怪的走位, 一个对象, 只能写下面三个开关(true / false)。前两个不写的跟怪物表顶层的 ai 块; 第三个不写 = 走:
##          posts     占不占站位(见下面顶层的 ai 和 Monster._claim_post): false = 不占, 照老样子直着冲到目标的行上(也不算进两侧的人数)
##          flank     去不去另一侧(绕到目标背后): false = 只站自己这一侧的站位, 这一站满了才过去
##          walk      可选(任务 76): false = 这种怪不走(扎在地上的植物那种, 和 DNF 里固定在地上出招的怪一个意思): 不追人、不游走、不占站位
##                    (也不算进两侧的人数)、远程的(keep_distance)也不往后退, 站在刷出来的地方朝着目标, 有一招够得着才出(见 Monster._tick_behavior)。
##                    出招的条件不变(冷却 / 距离 / 招够不够得着人物的受击圆), 所以它的招得自己够得着: 近身的写宽一点 / 深一点的 area, 要么带飞行物 / 持续区域。
##                    挨打的击退 / 击飞照旧(要它推不动的另写 armor); 招里写了 lunge 的出招时照旧往前冲。召唤物 / 小弟写了它的也不跟着主人 / 不追人。
##                    顶层的 ai 块没有这一项(全是默认会走的怪)
##   crit / hit / evasion   可选: 暴击率 / 命中率 / 回避率(%), 都不写是 0。怪物的暴击率物理 / 魔法共用(物理 / 魔法的招都会暴击),
##                    暴击伤害 = 配置的基数(150%, 乘在伤害的最后一步, character.json 的 combat.crit.damage)+ 下面的 crit_dmg。
##                    命中 / 回避怎么算见 Entity.hit_chance; 怪打人物不吃等级压制
##   crit_dmg         可选(任务 78): 暴击伤害的加成(%), 加在基数上(50 = 暴击是 2 倍)。不写是 0。减益 / 增益的 crit_dmg 加在这上面(Monster._refresh_stats)
##   crit_resist      可选(任务 78): 暴击抗性(%): 别人打自己的时候暴击率减这么多(掷暴击的地方扣, 见 BattleSpace._resolve), 可以是负的。
##                    不写是 0; 减益 / 增益的 crit_resist 加在这上面
##   dmg_reduce       可选(任务 79): 伤害减免(%): 受到的伤害按百分比少掉——打中它的那一下(背击 / 浮空的后面、暴击的前面, 见 Entity.damage_taken)、
##                    陷阱、人物给上的持续伤害(上的时候算进每一跳)都乘 (1 - 减免 / 100)。不写是 0, 可以是负的 = 受到的伤害增加; 减益 / 增益 / 减速类
##                    异常状态的 dmg_reduce(属性键同人物)加在这上面(Monster._refresh_stats)。各处合起来正的那一头最多减到
##                    character.json 的 combat.damage_reduction.max(和 DNF 一样是 75)。召唤物(ally)写的是它自己的, 不照抄人物的
##   scale            可选: 画面放大几倍(> 0)
##   tint             可选: 画面染成什么颜色(#rrggbb)。同一种怪的大号变色版(比如 Boss)不用另做场景
##   drop_table       可选: 掉落表的 id(data/drops.json 里 monsters 的 id); 不写 = 不掉东西
##   exp              可选: 1 级时的经验(>= 0 的整数), 不写是 0 = 不给经验。每高一级涨几成(character.json 的 monster_exp_per_level)、
##                    按和人物的等级差打折(exp.gap)是全游戏的规则, 见 CharacterDB.monster_exp
##
## ai   可选(任务 74): 怪物走位的全局规矩, 一个对象, 所有的怪共用(某种怪自己的 ai 块能改掉前两个开关)。不写 = 全是默认值。键:
##          posts     true(不写)/ false: 怪物占不占站位。开着 = 追同一个目标的怪一只一个站位, 互相不重叠(见下面"站位")
##          flank     true(不写)/ false: 后来的是不是去另一侧(包抄 / 绕后), 见下面"站位"的第 3 条
##          row_gap   站位的一排离目标的行(和上一排)多远(像素, > 0), 不写是 56
##          rows      目标的行上 / 下各几排站位(>= 1 的整数, 每一排左右两侧各一个), 不写是 2
##          dodge     true(不写)/ false: 远程怪被逼得太近的时候斜着退(见 keep_distance); false = 只横向退
##   站位(任务 74, 规则在 Monster._claim_post / _tick_behavior):
##     1. 第一个追上来的照老样子贴着目标的行打(算它占了"目标的行"这一个站位);
##     2. 从第二个起一只怪一个站位: 目标左右两侧、离目标的行上下各 1 ~ rows 排(每排隔 row_gap 像素)、横向站在自己的攻击距离上
##        (近身的 attack_range 的 7 成半 / 远程的 keep_distance)。去的时候先换到那一排、再沿着这一排凑过去(和目标拉开纵深再接近),
##        到了站位出得了手就出手; 招窄 / 招短、站在站位上没有一招够得着目标的, 出得了手的时候才离开站位凑过去, 出完手回站位;
##        同一排的上 / 下两个挑离这一侧已经站着的怪远的那个; 离这一侧已经站着的怪纵深上不到 40 像素的站位算挤(贴着目标那一行的怪多半停在
##        离目标的行 60 多的地方, 和头一排同一边的站位只差几像素), 排在所有不挤的后面——宁可站到远一排去(见 Monster._free_post);
##     3. 站哪一侧: 没开 flank 的站自己来的那一侧(这一侧满了才去另一侧); 开了的去人少的那一侧(一样多站自己这一侧)——
##        都从一边来的怪, 后来的一半就绕到目标的另一侧(背后) = 包抄 / 绕后;
##     4. 站的地方出了地面 / 压上了障碍就换一个站得下的空位; 没有空位了照老样子冲。不追了(死了 / 出了追击范围 / AI 关了)站位就让出来
##     没开的(posts = false)不占站位, 也不算进两侧的人数里
##
## 哪个地牢刷哪种怪不在这里: 在地牢自己的配置里(data/world.json 的 monsters / boss / boss_minions, 见 WorldDB)。
## 生成怪物用 spawn(id); 不要直接实例化场景, 场景里只有画面, 没有数值。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## 怪物条目里可以写的字段(ai: 这种怪的走位, 任务 74)
const KEYS := ["id", "name", "scene", "ally", "underling", "hp", "cost", "hp_bars", "move_speed", "def", "mdef", "armor", "footprint", "hurt_radius", "attack", "skills",
	"attack_range", "aggro_range", "attack_cooldown", "keep_distance", "ram", "squad", "crit", "crit_dmg", "crit_resist", "dmg_reduce", "hit", "evasion", "scale", "tint", "drop_table", "exp",
	"res", "ailment_resist", "immune", "shield", "spine", "picture", "ai"]
## 怪物表顶层的 ai 块里可以写的字段(走位的全局规矩, 任务 74) / 一种怪自己的 ai 块里可以写的(两个跟顶层的开关 + 任务 76 的 walk: 不走的怪)
const AI_KEYS := ["posts", "flank", "row_gap", "rows", "dodge"]
const MONSTER_AI_KEYS := ["posts", "flank", "walk"]
## ai 块不写时的值: 站位的一排离目标的行多远(像素)、上下各几排
const DEFAULT_AI_ROW_GAP := 56.0
const DEFAULT_AI_ROWS := 2
## 一招(普攻 / 技能)共有的字段(level: 这一招的等级, 任务 73)
const MOVE_KEYS := ["threat", "anim", "duration", "lunge", "armor", "magic", "element", "element_effects", "sound", "fx", "hits", "cast_time", "cast_armor", "level"]
## 普攻里除了共有的字段, 还能写单段判定的简写(和 hits 二选一)
const ATTACK_KEYS := MOVE_KEYS + ["active_from", "active_to", "box", "area", "damage", "knockback", "launch", "down", "hitstop", "stun", "back", "aerial", "dot_crit", "ailment", "visual"]
## 技能里可以写的字段(trigger: 触发条件, 任务 73)
const SKILL_KEYS := ["name", "cooldown", "range", "weight", "trigger"] + MOVE_KEYS
## 单段简写的键(写了 hits 就不能再写它们)
const SINGLE_HIT_KEYS := ["active_from", "active_to", "box", "area", "damage", "knockback", "launch", "down", "hitstop", "stun", "back", "aerial", "dot_crit", "ailment", "visual"]
## 判定段的 kind(配置里的写法 -> AttackDef.Kind, 不写是 melee)。召小弟(任务 72)的字段见 SUMMON_KEYS, 增益(任务 73)的见 HIT_BUFF_KEYS / BUFF_KEYS
const HIT_KINDS := ["melee", "shot", "field", "summon", "buff"]
## 判定段里近身判定 / 飞行物 / 持续区域都有的字段(kind 算在里面)。area(地上的范围, 任务 64)只有近身判定 / 飞行物能写: 持续区域的范围就是它自己的椭圆;
## back / aerial / dot_crit = 背击 / 浮空的加成(%)和"这一段带的持续伤害会暴击"(任务 78)
const HIT_COMMON_KEYS := ["kind", "from", "to", "box", "area", "damage", "knockback", "launch", "down", "hitstop", "stun", "back", "aerial", "dot_crit", "debuff", "ailment", "fx", "visual"]
const SHOT_KEYS := ["speed", "range", "pierce", "spread", "returning"]
const FIELD_KEYS := ["time", "interval", "radius", "reach", "follow", "pull", "targeted"]
## 小弟那一段只有这几个 + SUMMON_KEYS(小弟拿自己的攻击打, 没有伤害和判定框上的其它数值: 写了报错, 同人物的技能)
const HIT_SUMMON_KEYS := ["kind", "from", "fx"]
const SUMMON_KEYS := ["monster", "time", "max", "hp", "stay"]
## 增益那一段(任务 73)只有这几个: 它不打人, 没有伤害 / 判定框 / 减益 / 异常状态(写了报错); 要做的事写在 buff 里(键见 BUFF_KEYS)和 heal 里
const HIT_BUFF_KEYS := ["kind", "from", "fx", "target", "radius", "buff", "heal"]
const BUFF_KEYS := ["name", "time", "stats", "armor", "shield"]
## 技能的触发条件(trigger, 任务 73)里可以写的字段
const TRIGGER_KEYS := ["hp_below", "ally_hp_below", "foe_airborne", "foe_down", "on_hit", "foe_cast", "chance", "priority"]
## 触发条件里的 on_hit / foe_cast 写 true 时的窗口(秒)
const DEFAULT_REACTION := 1.0
## 增益段写了 allies、不写 radius 时的范围(地上的椭圆: 横向半径, 纵深半径)
const DEFAULT_BUFF_RADIUS := Vector2(438.0, 176.0)
## 减益(debuff)里可以写的字段 / fx(一招的特效)里可以写的字段: color / size 是程序画的那几个用的, cast / hit 是配了资源的特效(任务 44)
const DEBUFF_KEYS := ["name", "time", "stats"]
const FX_KEYS := ["color", "size", "cast", "hit"]
## 技能不写 cooldown 时的值
const DEFAULT_SKILL_COOLDOWN := 5.0
## 技能的 range 还没定(不写 / 写坏了的): 默认值 [0, attack_range] 要看这种怪的 attack_range——它可能要等招都读完才定得了, 所以在 _parse_monster 里回头填(见 _parse_range)
const RANGE_UNSET := Vector2(-1.0, -1.0)
## 飞行物 / 持续区域不写 speed / range / interval / radius 时的值
const DEFAULT_SHOT_SPEED := 823.0
const DEFAULT_SHOT_RANGE := 823.0
const DEFAULT_FIELD_INTERVAL := 0.5
const DEFAULT_FIELD_RADIUS := Vector2(219.0, 88.0)
## 场景里要有的动画: 站 / 走, 受击 / 死亡 / 倒地 / 起身(Entity 进对应的状态时播); 攻击用的动画看每一招的 anim
const IDLE_ANIM := "idle"
const MOVE_ANIM := "move"
const HURT_ANIMS := ["hurt", "dead", "down", "get_up"]
const DEFAULT_ATTACK_ANIM := "attack"
## 不写 footprint 时的占地(Entity 的默认值)
const DEFAULT_FOOTPRINT := Vector2(66, 33)
const PATH := "res://data/monsters.json"

static var _monsters: Dictionary = {}   ## id -> MonsterDef(顺序 = 配置里的顺序)
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false
## 怪物走位的全局规矩(配置文件顶层的 ai 块, 任务 74; 每次 _parse 开头换回默认值再读)
static var _ai_posts := true
static var _ai_flank := true
static var _ai_row_gap := DEFAULT_AI_ROW_GAP
static var _ai_rows := DEFAULT_AI_ROWS
static var _ai_dodge := true

## 怪物占不占站位(ai.posts; 某种怪自己的 ai 块里写了的用它, 见 Monster.uses_posts)
static func ai_posts() -> bool:
	ensure_loaded()
	return _ai_posts

## 后来的怪去不去另一侧(ai.flank, 包抄 / 绕后)
static func ai_flank() -> bool:
	ensure_loaded()
	return _ai_flank

## 站位的一排离目标的行(和上一排)多远(像素, ai.row_gap)
static func ai_row_gap() -> float:
	ensure_loaded()
	return _ai_row_gap

## 目标的行上 / 下各几排站位(ai.rows)
static func ai_rows() -> int:
	ensure_loaded()
	return _ai_rows

## 远程怪被逼得太近的时候斜不斜着退(ai.dodge)
static func ai_dodge() -> bool:
	ensure_loaded()
	return _ai_dodge

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	# 掉落表的 id 要对着掉落配置校验; 减益的属性键用道具的属性表
	DropDB.ensure_loaded()
	ItemDB.ensure_loaded()
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		_fail("读不到配置文件 %s" % PATH)
	else:
		var data = JSON.parse_string(f.get_as_text())
		if not (data is Dictionary):
			_fail("%s 不是一个 JSON 对象" % PATH)
		else:
			_parse(data)
			for id: String in DropDB.hunt_ids():
				var target: MonsterDef = _monsters.get(id)
				if target == null or target.ally or target.drop_table.is_empty():
					_fail("定向掉落引用的怪物 '%s' 不存在或没有敌方掉落表" % id)
	for e in errors:
		push_warning("MonsterDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_monsters.clear()
	errors = PackedStringArray()
	_loaded = false
	_ai_posts = true
	_ai_flank = true
	_ai_row_gap = DEFAULT_AI_ROW_GAP
	_ai_rows = DEFAULT_AI_ROWS
	_ai_dodge = true

# ---------------------------------------------------------------- 校验用的小工具
static func _pretty(x: float) -> String:
	return str(int(x)) if x == floorf(x) else str(x)

## v 是不是一个数(min_value 是 -INF 时), 或者 >= min_value 的数; 不是就记一条错误并返回 fallback
static func _number(v, where: String, min_value: float, fallback: float) -> float:
	if v is bool or not (v is int or v is float) or not is_finite(float(v)) or float(v) < min_value:
		_fail("%s 要是一个%s数: '%s'" % [where, "" if min_value == -INF else " >= %s 的" % _pretty(min_value), str(v)])
		return fallback
	return float(v)

## v 是不是一个 >= min_value 的整数; 不是就记一条错误并返回 fallback
static func _whole(v, where: String, min_value: int, fallback: int) -> int:
	if ItemDB.whole_number(v, min_value):
		return int(v)
	_fail("%s 要是一个 >= %d 的整数: '%s'" % [where, min_value, str(v)])
	return fallback

static func _positive(v: float, where: String) -> void:
	if v <= 0.0:
		_fail("%s 要 > 0: '%s'" % [where, _pretty(v)])

## 护盾的盾值(怪物条目 shield 里的 amount, 读法见 CharacterDB.parse_shields): > 0 的数, 每一级都一样(进了地牢跟着生命放大, 见 Monster.scale_shields)。
## 写坏了报错、返回 null = 这个护盾不收。次数 / 层数(hits / layers, 任务 80)走 CharacterDB.count_value(>= 1 的整数), 那里报错
static func _shield_amount(v, where: String) -> SkillDef.Scaled:
	if not _is_number(v) or float(v) <= 0.0:
		_fail("%s 的 amount 要是一个大于 0 的数(盾值: 护盾一共能吸收多少伤害): '%s'" % [where, str(v)])
		return null
	var s := SkillDef.Scaled.new()
	s.base = float(v)
	return s

## v 是不是 true / false; 别的就记一条错误并返回 false
static func _flag(v, where: String) -> bool:
	if v is bool:
		return v
	_fail("%s 只能是 true / false: '%s'" % [where, str(v)])
	return false

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

## data[key] 必须是一个数组, 否则记一条错误并返回空数组
static func _list(data: Dictionary, key: String) -> Array:
	var v = data.get(key)
	if not (v is Array):
		_fail("缺少 %s(应该是一个数组)" % key)
		return []
	return v

## [x, y] -> Vector2: 两项都要是 > 0 的数; 不是就记一条错误并返回 fallback
static func _size(v, where: String, fallback: Vector2) -> Vector2:
	if v is Array and v.size() == 2 and _is_positive(v[0]) and _is_positive(v[1]):
		return Vector2(float(v[0]), float(v[1]))
	_fail("%s 要是 [x, y], 两个都是 > 0 的数: '%s'" % [where, str(v)])
	return fallback

static func _is_positive(v) -> bool:
	return not (v is bool) and (v is int or v is float) and is_finite(float(v)) and float(v) > 0.0

static func _is_number(v) -> bool:
	return not (v is bool) and (v is int or v is float) and is_finite(float(v))

## 按等级写的数值(任务 73): 一个数(每级一样的)或者 [1 级的值, 每级加多少]。返回它的 Scaled(base = 1 级的值, step = 每级加多少, 普通的数是 0);
## 不是这两种、或者 1 级的值 < min_base、每级加多少 < min_step 的记一条错误、返回 null(调用的一方当没写)
static func _scaled(v, where: String, min_base := -INF, min_step := -INF) -> SkillDef.Scaled:
	var s := SkillDef.Scaled.new()
	if _is_number(v):
		s.base = float(v)
	elif v is Array and (v as Array).size() == 2 and _is_number(v[0]) and _is_number(v[1]):
		s.base = float(v[0])
		s.step = float(v[1])
	else:
		_fail("%s 要是一个数, 或者 [1 级的值, 每级加多少] 两个数: '%s'" % [where, str(v)])
		return null
	if s.base < min_base or s.step < min_step:
		_fail("%s: 1 级的值要 >= %s、每级加多少要 >= %s: '%s'" % [where, _pretty(min_base), _pretty(min_step), str(v)])
		return null
	return s

## 这一招里有没有按等级写的数值(任务 73): 召唤物(ally)的招不许这么写(它的伤害照抄人物的攻击力, 不走 Room.scale_monster)
static func _is_leveled(move: AttackDef) -> bool:
	for seg: AttackDef in [move] + move.segments:
		if seg.damage_step >= 0.0 or seg.ailment_step >= 0.0 or not seg.debuff_steps.is_empty() or not seg.buff_steps.is_empty():
			return true
	return false

## "#rrggbb" -> Color; 写的不像颜色就记一条错误并返回 fallback
static func _color(v, where: String, fallback: Color) -> Color:
	if v is String and Color.html_is_valid(v):
		return Color(v)
	_fail("%s 要是一个颜色(#rrggbb): '%s'" % [where, str(v)])
	return fallback

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["monsters", "ai"], "配置文件")
	_parse_ai(data.get("ai", null))
	_monsters.clear()
	for v in _list(data, "monsters"):
		if v is Dictionary:
			_parse_monster(v)
		else:
			_fail("monsters 里的一项不是一个对象: %s" % str(v))
	if _monsters.is_empty():
		_fail("monsters 里一种怪物都没有")
	_check_summons()

## 怪物走位的全局规矩(配置文件顶层的 ai 块, 任务 74): 先全换回默认值(上一次读的那份不带进来——测试里喂过一份带 ai 的再读真的就是这样),
## 再一项一项读。写坏了的每处报一条、那一项用默认值; 不是对象的报一条、全用默认值
static func _parse_ai(v) -> void:
	_ai_posts = true
	_ai_flank = true
	_ai_row_gap = DEFAULT_AI_ROW_GAP
	_ai_rows = DEFAULT_AI_ROWS
	_ai_dodge = true
	if v == null:
		return
	if not (v is Dictionary):
		_fail("ai 不是一个对象: '%s'" % str(v))
		return
	_check_keys(v, AI_KEYS, "ai")
	_ai_posts = _ai_flag(v, "posts")
	_ai_flank = _ai_flag(v, "flank")
	_ai_dodge = _ai_flag(v, "dodge")
	_ai_row_gap = _number(v.get("row_gap", DEFAULT_AI_ROW_GAP), "ai 的 row_gap", 0.0, DEFAULT_AI_ROW_GAP)
	_positive(_ai_row_gap, "ai 的 row_gap")
	if _ai_row_gap <= 0.0:
		_ai_row_gap = DEFAULT_AI_ROW_GAP
	_ai_rows = _whole(v.get("rows", DEFAULT_AI_ROWS), "ai 的 rows", 1, DEFAULT_AI_ROWS)

## ai 块里的一个开关(posts / flank / dodge): 不写是开; 只能是 true / false, 写坏了报一条、当没写(还是开)
static func _ai_flag(v: Dictionary, key: String) -> bool:
	if not v.has(key):
		return true
	if v[key] is bool:
		return v[key]
	_fail("ai 的 %s 只能是 true / false: '%s'" % [key, str(v[key])])
	return true

## 一种怪自己的走位(怪物条目的 ai 块, 任务 74 / 76): 三个开关各自 -1(不写, 跟顶层的 ai; walk 的 -1 和 1 都是走)/ 0(关)/ 1(开), 记在 def.posts / def.flank / def.walk 上。
## 不是对象的报一条、三个都当没写; 写坏了的那个报一条、当没写; 不认识的键报一条
static func _parse_monster_ai(v, where: String, def: MonsterDef) -> void:
	if not (v is Dictionary):
		_fail("%s 的 ai 不是一个对象: '%s'" % [where, str(v)])
		return
	_check_keys(v, MONSTER_AI_KEYS, "%s 的 ai" % where)
	if v.has("posts"):
		if v["posts"] is bool:
			def.posts = 1 if v["posts"] else 0
		else:
			_fail("%s 的 ai.posts 只能是 true / false: '%s'" % [where, str(v["posts"])])
	if v.has("flank"):
		if v["flank"] is bool:
			def.flank = 1 if v["flank"] else 0
		else:
			_fail("%s 的 ai.flank 只能是 true / false: '%s'" % [where, str(v["flank"])])
	if v.has("walk"):
		if v["walk"] is bool:
			def.walk = 1 if v["walk"] else 0
		else:
			_fail("%s 的 ai.walk 只能是 true / false: '%s'" % [where, str(v["walk"])])

## 读完之后检查小弟: 普攻 / 技能里 kind 是 summon 的判定段指向怪物表里写了 underling 的那一种(读完再查: 召小弟的那一种可以排在被召的那一种后面)
static func _check_summons() -> void:
	for id in _monsters:
		var def: MonsterDef = _monsters[id]
		var moves: Array[AttackDef] = []
		if def.attack != null:
			moves.append(def.attack)
		for s in def.skills:
			moves.append(s.attack)
		for move in moves:
			for seg: AttackDef in [move] + move.segments:
				if seg.kind != AttackDef.Kind.SUMMON or seg.monster == "":
					continue   # 没写 monster 的读那一段的时候已经报过了
				var target: MonsterDef = _monsters.get(seg.monster)
				if target == null:
					_fail("怪物 '%s' 的招里召的小弟 '%s' 在怪物表里不存在" % [id, seg.monster])
				elif not target.underling:
					_fail("怪物 '%s' 的招里召的 '%s' 在怪物表里没有写 \"underling\": true(小弟站在怪物这边, 不刷在地牢里)" % [id, seg.monster])

## 读完一种怪物; 没有 id / name、id 重复时不收(后面的字段没法校验)。
## 别的写坏的值换成能用的, 这一种怪物照样收下(游戏还能跑; 错误已经记下了)
static func _parse_monster(raw: Dictionary) -> void:
	var def := MonsterDef.new()
	def.id = str(raw.get("id", ""))
	var where := "怪物 '%s'" % (def.id if def.id != "" else str(raw))
	_check_keys(raw, KEYS, where)
	def.display_name = str(raw.get("name", ""))
	if def.id == "" or def.display_name == "":
		_fail("%s: 要有 id 和 name" % where)
		return
	if _monsters.has(def.id):
		_fail("%s: id 重复了" % where)
		return
	var has_scene := raw.has("scene")
	def.scene = str(raw.get("scene", "res://scenes/%s.tscn" % def.id))
	def.ally = _flag(raw.get("ally", false), "%s 的 ally" % where)
	def.underling = _flag(raw.get("underling", false), "%s 的 underling" % where)
	if def.ally and def.underling:
		_fail("%s: ally 和 underling 只能写一个(替人物打的是召唤物, 替怪物打的是小弟)" % where)
		def.underling = false
	if ItemDB.whole_number(raw.get("hp"), 1):
		def.hp = int(raw["hp"])
	else:
		_fail("%s: 怪物要有 hp(1 级时的生命, 至少是 1): '%s'" % [where, str(raw.get("hp"))])
		def.hp = 1
	if ItemDB.whole_number(raw.get("cost"), 1):
		def.cost = int(raw["cost"])
	elif def.ally or def.underling:
		def.cost = 1   # 召唤物 / 小弟不刷在房间里, 怪物值用不上
	else:
		_fail("%s: 怪物要有 cost(怪物值, 至少是 1 的整数): '%s'" % [where, str(raw.get("cost"))])
		def.cost = 1
	def.hp_bars = _whole(raw.get("hp_bars", 1), "%s 的 hp_bars" % where, 1, 1)
	def.move_speed = _number(raw.get("move_speed", 0.0), "%s 的 move_speed" % where, 0.0, 0.0)
	def.defense = _number(raw.get("def", 0.0), "%s 的 def(物理防御)" % where, 0.0, 0.0)
	def.magic_defense = _number(raw.get("mdef", 0.0), "%s 的 mdef(魔法防御)" % where, 0.0, 0.0)
	def.super_armor = _flag(raw.get("armor", false), "%s 的 armor" % where)
	if raw.has("shield"):
		def.shields = CharacterDB.parse_shields(raw["shield"], "%s 的 shield" % where, _fail, _shield_amount, CharacterDB.count_value.bind(_fail))
	def.footprint = _size(raw.get("footprint", [DEFAULT_FOOTPRINT.x, DEFAULT_FOOTPRINT.y]), "%s 的 footprint" % where, DEFAULT_FOOTPRINT)
	# 受击圆的半径(任务 64): 不写 / 写坏了 = -1, 用占地宽度的一半(见 Entity.circle_radius)。写坏了只报一条
	def.hurt_radius = -1.0
	if raw.has("hurt_radius") and _is_number(raw["hurt_radius"]) and float(raw["hurt_radius"]) > 0.0:
		def.hurt_radius = float(raw["hurt_radius"])
	elif raw.has("hurt_radius"):
		_fail("%s 的 hurt_radius 要是一个大于 0 的数(受击圆的半径, 像素): '%s', 先按占地宽度的一半算" % [where, str(raw["hurt_radius"])])
	# 攻击距离(任务 75): 写了的用写的; 不写 / 写坏了的(报一条)按自己最长的那一招算——要等普攻和技能都读完,
	# 技能不写 range 时的默认值 [0, attack_range] 又要用它, 所以那儿先记成 RANGE_UNSET, 这一段的末尾一起算、一起填
	var own_range := -1.0
	if raw.has("attack_range"):
		own_range = _number(raw["attack_range"], "%s 的 attack_range" % where, 0.0, -1.0)
	if raw.has("attack"):
		if raw["attack"] is Dictionary:
			def.attack = _parse_move(raw["attack"], "%s 的 attack" % where, ATTACK_KEYS)
		else:
			_fail("%s 的 attack 不是一个对象: '%s'" % [where, str(raw["attack"])])
	def.skills = _parse_skills(raw.get("skills", null), where)
	def.attack_range = own_range if own_range >= 0.0 else _longest_reach(def)
	for s in def.skills:
		if s.range.x < 0.0:   # 没写 range / 写坏了的: 打人的招 = [0, attack_range], 不打人的招 = 不限距离
			s.range = Vector2(0.0, INF) if Monster._blow_of(s.attack) == null else Vector2(0.0, def.attack_range)
	# 召唤物(ally)的招不按等级算(它的伤害照抄人物的攻击力, 不走 Room.scale_monster, 任务 73): level 和写成了对的数值都不许写
	if def.ally:
		var moves: Array[AttackDef] = []
		if def.attack != null:
			moves.append(def.attack)
		for s in def.skills:
			moves.append(s.attack)
		for move in moves:
			if move.skill_level > 0 or _is_leveled(move):
				_fail("%s: 召唤物(ally)的招不按等级算(它的伤害照抄人物的攻击力), 不能写 level、数值也不能写成 [1 级的值, 每级加多少]" % where)
				break
	def.aggro_range = _number(raw.get("aggro_range", def.aggro_range), "%s 的 aggro_range" % where, 0.0, def.aggro_range)
	def.attack_cooldown = _number(raw.get("attack_cooldown", def.attack_cooldown), "%s 的 attack_cooldown" % where, 0.0, def.attack_cooldown)
	def.ram = _flag(raw.get("ram", false), "%s 的 ram" % where)
	if raw.has("squad"):
		if raw.squad is String and raw.squad in ["guard", "medic"]:
			def.squad = raw.squad
		else:
			_fail("%s 的 squad 只能写 guard 或 medic" % where)
	def.keep_distance = _number(raw.get("keep_distance", 0.0), "%s 的 keep_distance" % where, 0.0, 0.0)
	if raw.has("ai"):
		_parse_monster_ai(raw["ai"], where, def)   # 这种怪自己的走位(任务 74): 不写的两个开关都是 -1(跟顶层的 ai)
	def.crit = _number(raw.get("crit", 0.0), "%s 的 crit(暴击率)" % where, 0.0, 0.0)
	# 暴击伤害的加成 / 暴击抗性(任务 78): 加成写得比 -100 还小的(暴击的乘数要压到 0 以下)当没写; 抗性可以是负的
	def.crit_damage = _number(raw.get("crit_dmg", 0.0), "%s 的 crit_dmg(暴击伤害的加成)" % where, -100.0, 0.0)
	def.crit_resist = _number(raw.get("crit_resist", 0.0), "%s 的 crit_resist(暴击抗性)" % where, -INF, 0.0)
	# 伤害减免(任务 79): 可以是负的(受到的伤害增加); 上限在 Entity.taken_scale 里夹
	def.damage_reduction = _number(raw.get("dmg_reduce", 0.0), "%s 的 dmg_reduce(伤害减免)" % where, -INF, 0.0)
	def.accuracy = _number(raw.get("hit", 0.0), "%s 的 hit(命中率)" % where, 0.0, 0.0)
	def.evasion = _number(raw.get("evasion", 0.0), "%s 的 evasion(回避率)" % where, 0.0, 0.0)
	def.scale = _number(raw.get("scale", 1.0), "%s 的 scale" % where, -INF, 1.0)
	_positive(def.scale, "%s 的 scale" % where)
	if def.scale <= 0.0:
		def.scale = 1.0
	def.tint = _color(raw.get("tint", "#ffffff"), "%s 的 tint" % where, Color.WHITE)
	def.drop_table = str(raw.get("drop_table", ""))
	if def.drop_table != "" and not DropDB.has_table(def.drop_table):
		_fail("%s: 没有掉落表 '%s'" % [where, def.drop_table])
	def.exp = _whole(raw.get("exp", 0), "%s 的 exp(1 级时的经验)" % where, 0, 0)
	def.res = _parse_res(raw.get("res", null), where)
	def.ailment_resist = _number(raw.get("ailment_resist", 0.0), "%s 的 ailment_resist(异常抗性)" % where, 0.0, 0.0)
	def.immune = _parse_immune(raw.get("immune", []), where)
	if raw.has("spine"):
		# 骨架里要有的动作和精灵图的场景一个要求: 站 / 走、受击 / 死亡 / 倒地 / 起身, 和每一招的 anim(任务 53, 见 Art.parse_body)
		var wanted: Array = [IDLE_ANIM, MOVE_ANIM] + HURT_ANIMS
		wanted.append(def.attack.anim if def.attack != null else DEFAULT_ATTACK_ANIM)
		for s in def.skills:
			wanted.append(s.attack.anim)
		def.spine = Art.parse_body(raw["spine"], "%s 的 spine" % where, _fail, wanted, AudioDB.has_sound)
		# 写了 Spine 的怪不用做场景: 没写 scene、默认路径上也没有文件时就建一个光杆节点(写了的场景是退回精灵图用的那一份)
		if not has_scene and not def.spine.is_empty() and not ResourceLoader.exists(def.scene):
			def.scene = ""
	if raw.has("picture"):
		# 一张图当画面(任务 65, 见 PictureAnim.parse): 和 Spine 一样不用做场景
		def.picture = PictureAnim.parse(raw["picture"], "%s 的 picture" % where, _fail)
		if not has_scene and not def.picture.is_empty() and not ResourceLoader.exists(def.scene):
			def.scene = ""
		if not def.picture.is_empty() and not def.spine.is_empty():
			_fail("%s: spine 和 picture 都写了, 画面只用 spine(picture 当没写)" % where)
			def.picture = {}
	_check_scene(def)
	_monsters[def.id] = def

# ---------------------------------------------------------------- 一招: 动作 + 判定段
## 怪物的一招(普攻 attack / 技能 skills[i]): anim / duration / lunge / armor / magic / fx 和判定段(hits)。
## keys 是这一招里能写的字段(普攻的 ATTACK_KEYS 带单段的简写, 技能的 SKILL_KEYS 不带)。
## 普攻不写 hits 时按单段的简写读(active_from / active_to / box / damage ...); 技能必须写 hits。
## 返回第一段(带着动画 / 时长, 后面几段在 segments 里, 每一段都带着 anim / duration / lunge / armor / magic / fx);
## 一段判定都没读出来返回 null(这一招不算, 错误已经记下了)。
## checked = true 时这一招的字段已经查过了(技能在 _parse_skills 里查), 不再查一遍
static func _parse_move(v, label: String, keys: Array, checked := false) -> AttackDef:
	if not (v is Dictionary):
		_fail("%s 不是一个对象: '%s'" % [label, str(v)])
		return null
	var e: Dictionary = v
	if not checked:
		_check_keys(e, keys, label)
	# 这一招的等级(任务 73): 不写 / 写坏了 = 0(跟怪物的等级)
	var level := 0
	if e.has("level"):
		level = _whole(e["level"], "%s 的 level(这一招的等级)" % label, 1, 0)
	# 默认值都取 AttackDef 自己的, 不在这里另抄一份
	var move := AttackDef.new()
	move.anim = str(e.get("anim", DEFAULT_ATTACK_ANIM))
	move.duration = _number(e.get("duration", move.duration), "%s 的 duration" % label, -INF, move.duration)
	_positive(move.duration, "%s 的 duration" % label)
	if move.duration <= 0.0:
		move.duration = 0.4
	move.lunge = _number(e.get("lunge", 0.0), "%s 的 lunge" % label, 0.0, 0.0)
	move.super_armor = _flag(e.get("armor", false), "%s 的 armor" % label)
	# 读条(任务 70): cast_time 读条几秒(不写 / 写坏了 = 没有读条); cast_armor 读条期间霸不霸体, 要和 cast_time 一起写才有意义(不然报错、当没写)
	move.cast_time = 0.0
	if e.has("cast_time"):
		if not _is_number(e["cast_time"]) or float(e["cast_time"]) <= 0.0:
			_fail("%s 的 cast_time 要是一个 > 0 的数(读条几秒): '%s'" % [label, str(e["cast_time"])])
		else:
			move.cast_time = float(e["cast_time"])
	if e.has("cast_armor"):
		if not (e["cast_armor"] is bool):
			_fail("%s 的 cast_armor 只能是 true / false(读条期间霸不霸体): '%s'" % [label, str(e["cast_armor"])])
		elif move.cast_time <= 0.0:
			_fail("%s 的 cast_armor 要和 cast_time 一起写(没有读条的招没有读条期间)" % label)
		else:
			move.cast_armor = 1 if e["cast_armor"] else 0
	move.magic = _flag(e.get("magic", false), "%s 的 magic" % label)
	move.elements = AttackDef.parse_elements(e.get("element"), label, _fail)
	# 自带属性的附加效果(任务 77): 写了 element_effects: true 的招才掷 combat.element.effects(人物这一边的招不用写、都自带)。
	# 写了 true 却没有属性可带的(没写 element / 写坏了): 报一条、当没写
	move.element_effects = _flag(e.get("element_effects", false), "%s 的 element_effects(自带属性的附加效果)" % label)
	if move.element_effects and move.elements.is_empty():
		_fail("%s 写了 element_effects: true(自带属性的附加效果)却没写 element(属性): 没有属性可带, 当没写" % label)
		move.element_effects = false
	move.sound = AudioDB.parse_sound(e["sound"], "%s 的 sound" % label, _fail) if e.has("sound") else {}
	var fx = e.get("fx", null)
	if fx != null:
		if not (fx is Dictionary):
			_fail("%s 的 fx 不是一个对象: '%s'" % [label, str(fx)])
		else:
			_check_keys(fx, FX_KEYS, "%s 的 fx" % label)
			move.fx_color = _color(fx.get("color", "#ffffff"), "%s 的 fx.color" % label, AttackDef.new().fx_color)
			move.fx_size = _number(fx.get("size", 1.0), "%s 的 fx.size" % label, -INF, 1.0)
			_positive(move.fx_size, "%s 的 fx.size" % label)
			if move.fx_size <= 0.0:
				move.fx_size = 1.0
			move.fx = FxDB.resolve(fx["cast"], "%s 的 fx.cast" % label, _fail) if fx.has("cast") else {}
			move.fx_hit = FxDB.resolve(fx["hit"], "%s 的 fx.hit" % label, _fail) if fx.has("hit") else {}
	var hits: Array = []
	var raw_hits = e.get("hits", null)
	if raw_hits == null:
		if not keys.has("active_from"):
			_fail("%s: 技能的判定段要写在 hits 里(写法同 skills.json 的 hits)" % label)
		else:
			hits.append(_single_hit(e, label, move.duration))
	else:
		for key in SINGLE_HIT_KEYS:
			if e.has(key) and keys.has(key):
				_fail("%s: 写了 hits(多段判定)就不能再写单段的 %s, 判定段的数值写在 hits 的每一段里" % [label, key])
		if not (raw_hits is Array):
			_fail("%s 的 hits 不是一个数组: '%s'" % [label, str(raw_hits)])
		elif (raw_hits as Array).is_empty():
			_fail("%s 的 hits 里一段判定都没有" % label)
		else:
			var last_to := 0.0
			for i in (raw_hits as Array).size():
				var hit := _parse_hit(raw_hits[i], "%s 的 hits[%d]" % [label, i], move.duration, last_to)
				if not hit.is_empty():
					hits.append(hit)
					last_to = float(hit["to"])
	if hits.is_empty():
		return null
	if e.has("threat"):
		if e.threat is String and e.threat in ["delay", "break", "grab"] and hits.all(func(h: Dictionary) -> bool: return h.kind == AttackDef.Kind.MELEE):
			move.threat = e.threat
		else:
			_fail("%s 的 threat 仅适用于近身招式，可选 delay / break / grab" % label)
	var first: AttackDef = null
	for hit in hits:
		var seg := _segment(hit, move)
		if seg.targeted and (first != null or move.cast_time <= 0.0 or seg.reach != 0.0 or seg.follow):
			_fail("%s 的 targeted 只能用于带读条的第一段，不能跟随或前移" % label)
			seg.targeted = false
		if first == null:
			first = seg
			first.skill_level = level   # 等级是整招的, 只记在第一段上
			# 一招的 fx.cast / sound 只跟着第一段放(第一段自己写了 fx 的用它的)
			if first.fx.is_empty():
				first.fx = move.fx
			if first.sound.is_empty():
				first.sound = move.sound
		else:
			first.segments.append(seg)
	return first

## 普攻不写 hits 时的那一段: active_from / active_to / box / damage ... 换成一段近身判定的写法(键名同 hits 里的)。
## 写坏了的值换成能用的: 判定窗口空了就只播动作、不出判定
static func _single_hit(e: Dictionary, label: String, duration: float) -> Dictionary:
	# 默认值都取 AttackDef 自己的
	var d := AttackDef.new()
	var from := _number(e.get("active_from", d.active_from), "%s 的 active_from" % label, 0.0, d.active_from)
	var to := _number(e.get("active_to", d.active_to), "%s 的 active_to" % label, 0.0, d.active_to)
	var hit := {
		"kind": AttackDef.Kind.MELEE, "from": from, "to": to,
		# 判定框必须写: 默认的那个人物挥砍的大框套在怪物身上多半不对
		"box": _parse_box(e.get("box", null), "%s 的 box" % label),
		"damage": _whole(e.get("damage", d.damage), "%s 的 damage" % label, 0, d.damage),
	}
	for key in ["knockback", "launch", "down", "hitstop", "stun"]:
		hit[key] = _number(e.get(key, d.get(key)), "%s 的 %s" % [label, key], 0.0, float(d.get(key)))
	_parse_bonuses(e, hit, label)
	var area := HitArea.parse(e.get("area", null), "%s 的 area" % label, _fail)
	if area != null:
		hit["area"] = area
	_check_window(hit, "%s 的 active_to" % label, "active_from", duration)
	var ailment := _parse_ailment(e.get("ailment", null), label)
	if not ailment.is_empty():
		hit["ailment"] = ailment
	if e.has("visual"):
		hit["visual"] = Art.parse(e["visual"], "%s 的 visual" % label, _fail, [], "center")
	return hit

## 判定段的背击 / 浮空的加成(%, 任务 78)和"这一段带的持续伤害会暴击"的开关(dot_crit): 不写是 0 / 不暴击, 写坏了的报一条、当没写。
## 普攻的单段简写和 hits 里的每一段都走它
static func _parse_bonuses(e: Dictionary, hit: Dictionary, label: String) -> void:
	for pair: Array in [["back", "背击的加成"], ["aerial", "浮空的加成"]]:
		hit[pair[0]] = _number(e.get(pair[0], 0.0), "%s 的 %s(%s)" % [label, pair[0], pair[1]], 0.0, 0.0)
	hit["dot_crit"] = _flag(e.get("dot_crit", false), "%s 的 dot_crit(持续伤害会暴击)" % label)

## hits 里的判定段。写坏了的值换成能用的; 整段都不是一个对象的是空字典(跳过这一段)。
## last_to = 上一段占到什么时候(近身判定占着 from ~ to, 别的只占 from 那一瞬间), 和它在时间上重叠了报错
static func _parse_hit(v, label: String, duration: float, last_to: float) -> Dictionary:
	if not (v is Dictionary):
		_fail("%s 不是一个对象: %s" % [label, str(v)])
		return {}
	var e: Dictionary = v
	var kind := HIT_KINDS.find(str(e.get("kind", "melee")))
	if kind < 0:
		_fail("%s 的 kind 只能是 %s(不写是 melee): '%s'" % [label, str(HIT_KINDS), str(e.get("kind"))])
		return {}
	if kind == AttackDef.Kind.SUMMON:
		# 召小弟的那一段(任务 72): 小弟拿自己的攻击打, 这一段只有 kind / from / fx 和它自己的几个字段
		_check_keys(e, HIT_SUMMON_KEYS + SUMMON_KEYS, label)
	elif kind == AttackDef.Kind.BUFF:
		# 增益那一段(任务 73): 不打人, 只有 kind / from / fx 和它自己的几个字段(要做的事写在 buff / heal 里)
		_check_keys(e, HIT_BUFF_KEYS, label)
	else:
		var extra: Array = [] if kind == AttackDef.Kind.MELEE else [SHOT_KEYS, FIELD_KEYS][kind - 1]   # melee 没有多出来的字段
		_check_keys(e, HIT_COMMON_KEYS + extra, label)
	var from := _number(e.get("from", 0.0), "%s 的 from" % label, 0.0, 0.0)
	var to := from
	if kind == AttackDef.Kind.MELEE:
		to = _number(e.get("to", 0.0), "%s 的 to" % label, 0.0, 0.0)
	var hit := {"kind": kind as AttackDef.Kind, "from": from, "to": to}
	if kind == AttackDef.Kind.MELEE:
		_check_window(hit, "%s 的 to" % label, "from", duration)
	elif from > duration:
		# 放出去的东西在 from 那一刻才放: 动作都播完了它还没轮到
		_fail("%s: from(%.2f) 超过了动作的时长 duration(%.2f), 这一段永远放不出来" % [label, from, duration])
		hit["from"] = duration
		hit["to"] = duration
	if from < last_to:
		_fail("%s: 和上一段判定在时间上重叠了(上一段到 %.2f 才结束)" % [label, last_to])
	match kind:
		AttackDef.Kind.MELEE, AttackDef.Kind.SHOT:
			hit["box"] = _parse_box(e.get("box", null), "%s 的 box" % label)
			var area := HitArea.parse(e.get("area", null), "%s 的 area" % label, _fail)
			if area != null:
				hit["area"] = area
		AttackDef.Kind.FIELD:
			_parse_field(e, hit, label)
			if e.has("area"):
				_fail("%s: 持续区域的范围就是它自己的 radius / reach(地上的一个椭圆), 不用再写 area" % label)
		AttackDef.Kind.SUMMON:
			_parse_summon(e, hit, label)
		AttackDef.Kind.BUFF:
			if not _parse_support(e, hit, label):
				return {}   # 什么都不做的一段(既没有增益也不回血): 不收
	if kind != AttackDef.Kind.SUMMON and kind != AttackDef.Kind.BUFF:
		var d := AttackDef.new()
		if e.get("damage", null) is Array:
			# 按等级写的伤害(任务 73): [1 级的值, 每级加多少]; 1 级的值取整(每级加多少可以是小数, 算的时候一起取整)
			var dmg := _scaled(e["damage"], "%s 的 damage" % label, 0.0, 0.0)
			hit["damage"] = int(dmg.base) if dmg != null else d.damage
			hit["damage_step"] = dmg.step if dmg != null else -1.0
		else:
			hit["damage"] = _whole(e.get("damage", d.damage), "%s 的 damage" % label, 0, d.damage)
		for key in ["knockback", "launch", "down", "hitstop", "stun"]:
			hit[key] = _number(e.get(key, d.get(key)), "%s 的 %s" % [label, key], 0.0, float(d.get(key)))
		_parse_bonuses(e, hit, label)
	if kind == AttackDef.Kind.SHOT:
		var speed := _number(e.get("speed", 0.0), "%s 的 speed" % label, 0.0, 0.0)
		_positive(speed, "%s 的 speed" % label)
		hit["speed"] = speed if speed > 0.0 else DEFAULT_SHOT_SPEED
		var reach := _number(e.get("range", 0.0), "%s 的 range" % label, 0.0, 0.0)
		_positive(reach, "%s 的 range" % label)
		hit["range"] = reach if reach > 0.0 else DEFAULT_SHOT_RANGE
		hit["pierce"] = e.get("pierce", true)
		if not (hit["pierce"] is bool):
			_fail("%s 的 pierce 只能是 true / false: '%s'" % [label, str(hit["pierce"])])
			hit["pierce"] = true
		hit["spread"] = 0.0
		if e.has("spread"):
			if _is_number(e.spread) and e.spread > 0 and e.spread <= 1:
				hit["spread"] = e.spread
			else:
				_fail("%s 的 spread 要大于 0 且不超过 1" % label)
		hit["returning"] = _flag(e.get("returning", false), "%s 的 returning" % label)
		if hit.returning and (hit.spread > 0.0 or not hit.pierce):
			_fail("%s 的 returning 仅支持贯穿的单发飞行物" % label)
			hit["returning"] = false
	if kind != AttackDef.Kind.BUFF:
		var mod := _parse_modifier(e.get("debuff", null), "%s 的 debuff" % label, "debuff", DEBUFF_KEYS)
		if not (mod[0] as Dictionary).is_empty():
			hit["debuff"] = mod[0]
			hit["debuff_steps"] = mod[1]
		var ailment := _parse_ailment(e.get("ailment", null), label, true)
		var ailment_step := -1.0   # 持续伤害的每秒百分之几写成了对的: 每级加多少(-1 = 普通的数)
		if not ailment.is_empty():
			ailment_step = float(ailment.get("damage_step", -1.0))
			ailment.erase("damage_step")
			hit["ailment"] = ailment
			hit["ailment_step"] = ailment_step
	if e.has("fx"):
		hit["fx"] = FxDB.resolve(e["fx"], "%s 的 fx" % label, _fail)
	# 这一段放出去的东西自己的画面(任务 66): 持续区域的立在它的原点上(锚点 bottom), 别的正中对在摆放的位置上; 召小弟 / 增益那一段不能写
	if e.has("visual") and kind != AttackDef.Kind.SUMMON and kind != AttackDef.Kind.BUFF:
		hit["visual"] = Art.parse(e["visual"], "%s 的 visual" % label, _fail, [], "bottom" if kind == AttackDef.Kind.FIELD else "center")
	return hit

## 增益那一段(buff, 任务 73)自己的字段: target / radius / buff / heal。写坏了的换成能用的;
## 既没有增益也不回血的(什么都不做)返回 false, 这一段不收(错误已经记下了)
static func _parse_support(e: Dictionary, hit: Dictionary, label: String) -> bool:
	var target := str(e.get("target", "self"))
	if target != "self" and target != "allies":
		_fail("%s 的 target 只能是 self(不写: 只给自己)/ allies(自己 + 周围的同队): '%s'" % [label, str(e.get("target"))])
		target = "self"
	hit["allies"] = target == "allies"
	var radius := DEFAULT_BUFF_RADIUS
	if e.has("radius"):
		radius = _size(e.get("radius"), "%s 的 radius" % label, DEFAULT_BUFF_RADIUS)
	hit["radius"] = radius
	var buff := {}
	var steps := {}
	if e.has("buff"):
		var mod := _parse_modifier(e["buff"], "%s 的 buff" % label, "buff", BUFF_KEYS)
		buff = mod[0]
		steps = mod[1]
	hit["buff"] = buff
	hit["buff_steps"] = steps
	var heal := 0.0
	if e.has("heal"):
		var h := _number(e.get("heal"), "%s 的 heal" % label, -INF, 0.0)
		_positive(h, "%s 的 heal" % label)
		heal = h if h > 0.0 else 0.0
	hit["heal"] = heal
	if (buff as Dictionary).is_empty() and heal <= 0.0:
		_fail("%s: 增益的那一段要写 buff(给目标上的增益)或者 heal(回目标最大生命的百分之几), 不然什么都不做" % label)
		return false
	return true

## 近身判定的窗口(写法的坑): to 要大于 from; 动作播完这一招就结束了, to 不能比动作还长。
## where_to / where_from 是报错时这两个键的名字(普攻的单段简写叫 active_to / active_from, hits 里叫 to / from)
static func _check_window(hit: Dictionary, where_to: String, where_from: String, duration: float) -> void:
	var to := float(hit["to"])
	if to <= float(hit["from"]):
		_fail("%s 要大于 %s(判定的起止时间)" % [where_to, where_from])
		hit["to"] = hit["from"]
	elif to > duration:
		_fail("%s(%.2f) 超过了动作的时长 duration(%.2f)" % [where_to, to, duration])
		hit["to"] = duration

## 判定框 [向前距离, 离地高度, 向前长度, 高度]: 必须写, 后两个 > 0。写错了报出来, 换成 AttackDef 的默认值
static func _parse_box(v, where: String) -> Rect2:
	var b = v
	var ok: bool = b is Array and (b as Array).size() == 4
	if ok:
		for k in 4:
			ok = ok and _is_number(b[k])
	if not ok:
		_fail("%s 要是 [向前距离, 离地高度, 向前长度, 高度] 四个数: '%s'" % [where, str(b)])
		return AttackDef.new().box
	if float(b[2]) <= 0.0 or float(b[3]) <= 0.0:
		_fail("%s: 向前长度和高度要 > 0: %s" % [where, str(b)])
		return AttackDef.new().box
	return Rect2(float(b[0]), float(b[1]), float(b[2]), float(b[3]))

## 持续区域那一段(field)自己的字段: time / interval / radius / reach / follow。写坏了的换成能用的
static func _parse_field(e: Dictionary, hit: Dictionary, label: String) -> void:
	var time := _number(e.get("time", 0.0), "%s 的 time" % label, -INF, 0.0)
	_positive(time, "%s 的 time" % label)
	hit["time"] = time if time > 0.0 else 1.0
	var interval := _number(e.get("interval", DEFAULT_FIELD_INTERVAL), "%s 的 interval" % label, -INF, DEFAULT_FIELD_INTERVAL)
	_positive(interval, "%s 的 interval" % label)
	hit["interval"] = interval if interval > 0.0 else DEFAULT_FIELD_INTERVAL
	hit["radius"] = _size(e.get("radius", [DEFAULT_FIELD_RADIUS.x, DEFAULT_FIELD_RADIUS.y]), "%s 的 radius" % label, DEFAULT_FIELD_RADIUS)
	var reach := _number(e.get("reach", 0.0), "%s 的 reach" % label, 0.0, 0.0)
	hit["reach"] = reach if reach > 0.0 else 0.0
	hit["targeted"] = _flag(e.get("targeted", false), "%s 的 targeted" % label)
	hit["follow"] = _flag(e.get("follow", false), "%s 的 follow" % label)
	# 吸引(任务 66): 每一下打中了把目标往区域的中心吸多快
	hit["pull"] = _number(e.get("pull", 0.0), "%s 的 pull" % label, 0.0, 0.0)

## 召小弟的那一段(summon, 任务 72)自己的字段: monster / time / max / hp / stay。写坏了的换成能用的;
## 召的是哪一种要读完整个表才查得了(见 _check_summons)
static func _parse_summon(e: Dictionary, hit: Dictionary, label: String) -> void:
	hit["monster"] = str(e.get("monster", ""))
	if hit["monster"] == "":
		_fail("%s: 召小弟的那一段要有 monster(怪物表里的 id, 那一种要写 \"underling\": true)" % label)
	# 不写 time = 没有期限(到死 / 主人死了为止); 写了要是 > 0 的数, 写坏了报一条、也当没有期限
	hit["time"] = 0.0
	if e.has("time"):
		var time := _number(e.get("time"), "%s 的 time" % label, -INF, 0.0)
		_positive(time, "%s 的 time" % label)
		hit["time"] = time if time > 0.0 else 0.0
	hit["max"] = _whole(e.get("max", 1), "%s 的 max" % label, 1, 1)
	var hp := _number(e.get("hp", 1.0), "%s 的 hp" % label, -INF, 1.0)
	_positive(hp, "%s 的 hp" % label)
	hit["hp"] = hp if hp > 0.0 else 1.0
	hit["stay"] = _flag(e.get("stay", false), "%s 的 stay" % label)

## 怪物的属性抗性(配置里的 res, 可选): {属性 id: 点数}。不是一个对象时是空的; 不认识的属性、不是数的值各报一条、不收
static func _parse_res(v, where: String) -> Dictionary:
	var result := {}
	if v == null:
		return result
	if not (v is Dictionary):
		_fail("%s 的 res 不是一个对象(应该写成 {\"fire\": 20, ...})" % where)
		return result
	for k in v:
		var id := str(k)
		if ItemDB.element_index(id) < 0:
			_fail("%s 的 res 里有不认识的属性 '%s'(可以用的是 %s)" % [where, id, str(ItemDB.ELEMENTS)])
		elif _is_number(v[k]):
			result[id] = float(v[k])
		else:
			_fail("%s 的 res.%s 要是一个数(负数 = 怕这一种属性): '%s'" % [where, id, str(v[k])])
	return result

## 对哪几种异常状态绝对免疫(配置里的 immune, 可选): ailments.json 里的 id。不是一个数组时是空的; 不认识的种类报一条、不收
static func _parse_immune(v, where: String) -> PackedStringArray:
	var result := PackedStringArray()
	if not (v is Array):
		_fail("%s 的 immune 不是一个数组(应该写成 [\"freeze\", ...])" % where)
		return result
	for e in v:
		var kind := str(e)
		if not AilmentDB.has(kind):
			_fail("%s 的 immune 里有不认识的异常状态 '%s'(可以用的是 %s)" % [where, kind, str(AilmentDB.ids())])
		elif not result.has(kind):
			result.append(kind)
	return result

## 判定段上的异常状态(ailment): {kind, chance: 发动几率(%), time: 持续几秒, damage: 每秒掉攻击力的百分之几(持续伤害才有), level: 异常等级(不写就没有)}。
## 数值是普通的数(怪物的招没有等级), 字段的意思和规则见 AilmentDB 的文件头。没写、读不出来的(kind 不是表里的一种 / 持续伤害没写伤害)是空字典;
## 写坏了的值换成能用的(几率 100、持续 1 秒、超过 100 的几率夹到 100)。
## leveled = 这一段在 hits 里(任务 73): 持续伤害的 damage 可以写成 [1 级的值, 每级加多少], 读出来的字典里多一个 "damage_step"(调用的一方取走);
## 普攻的单段简写不认这种写法
static func _parse_ailment(v, label: String, leveled := false) -> Dictionary:
	if v == null:
		return {}
	var where := "%s 的 ailment" % label
	if not (v is Dictionary):
		_fail("%s 不是一个对象: '%s'" % [where, str(v)])
		return {}
	_check_keys(v, AilmentDB.SPEC_KEYS, where)
	var kind := str(v.get("kind", ""))
	if kind == "":
		_fail("%s: 异常状态要有 kind(data/ailments.json 里的 id)" % where)
		return {}
	var chance := _number(v.get("chance", 100.0), "%s 的 chance" % where, 0.0, 100.0)
	if chance > 100.0:
		_fail("%s 的 chance 不能超过 100(发动几率是百分数): '%s'" % [where, str(v.get("chance"))])
		chance = 100.0
	var time := _number(v.get("time", 0.0), "%s 的 time" % where, -INF, 0.0)
	_positive(time, "%s 的 time" % where)
	# damage 只在写了的时候记上: 控制类的写了要报出来(见 AilmentDB.check_spec), 持续伤害的必须写
	var spec := {"kind": kind, "chance": chance, "time": time if time > 0.0 else 1.0}
	if v.has("damage"):
		if leveled and v.get("damage") is Array:
			# 按等级写的(任务 73): [1 级的值, 每级加多少]; 读不出来的不记 damage, 下面 check_spec 会报"持续伤害要写 damage"
			var dmg := _scaled(v["damage"], "%s 的 damage" % where, 0.0, 0.0)
			if dmg != null:
				spec["damage"] = dmg.base
				spec["damage_step"] = dmg.step
		else:
			spec["damage"] = _number(v.get("damage"), "%s 的 damage" % where, 0.0, 0.0)
	if v.has("level"):
		spec["level"] = _number(v.get("level"), "%s 的 level" % where, 0.0, 0.0)
	var problems: Array = []
	var ok := AilmentDB.check_spec(spec, 1, label, problems)
	for problem in problems:
		_fail(str(problem))
	return spec if ok else {}

## 打中了给目标上的减益(判定段的 debuff)/ 增益段给目标上的增益(buff, 任务 73): {name, time: 秒, stats: {属性: 数值}}。
## 属性的值是普通的数, 也能写成 [1 级的值, 每级加多少](任务 73, 按这一招的等级算; 减益的每级加多少可以是负数——越高级越狠)。
## 返回 [那一块, 写成了对的键 -> 每级加多少]; 没写、名字 / 属性没读出来的是 [{}, {}](时间写坏了换成能用的 1 秒)。
## key 是配置里这个字段的名字(debuff / buff), 报错的时候用; keys 是这一块里可以写的字段
static func _parse_modifier(v, where: String, key: String, keys: Array) -> Array:
	if v == null:
		return [{}, {}]
	if not (v is Dictionary):
		_fail("%s 不是一个对象: '%s'" % [where, str(v)])
		return [{}, {}]
	_check_keys(v, keys, where)
	var name := str(v.get("name", ""))
	if name == "":
		_fail("%s: %s要有 name(英文名, 显示在目标头顶)" % [where, "增益" if key == "buff" else "减益"])
	var raw = v.get("stats", {})
	if not (raw is Dictionary):
		_fail("%s 的 stats 不是一个对象: '%s'" % [where, str(raw)])
		raw = {}
	var stats := {}
	var steps := {}
	for k in raw:
		var skey := str(k)
		if not ItemDB.STAT_INFO.has(skey):
			_fail("%s 的 stats 里有不认识的属性 '%s'(可以用的是 %s)" % [where, skey, str(ItemDB.STAT_INFO.keys())])
			continue
		var value := _scaled(raw[k], "%s 的 stats.%s" % [where, skey])
		if value == null:
			continue
		stats[skey] = value.base
		if value.step != 0.0:
			steps[skey] = value.step
	# 增益还能写 armor(这段时间霸不霸体): 先读它, 写坏了报一条——哪怕这一块因为没名字 / 没属性被丢掉
	var armor := _flag(v.get("armor", false), "%s 的 armor" % where) if key == "buff" else false
	# 增益带的护盾(任务 81): 写法 / 盾值同怪物条目的 shield(固定的数, 盾值 > 0; 次数 / 层数是 >= 1 的整数), 挂上去跟着增益的时间
	var shields: Array[CharacterDB.ShieldSpec] = []
	if key == "buff" and v.has("shield"):
		shields = CharacterDB.parse_shields(v["shield"], "%s 的 shield" % where, _fail, _shield_amount, CharacterDB.count_value.bind(_fail))
	if name == "" or (stats.is_empty() and shields.is_empty()):
		return [{}, {}]
	var block := {"name": name}
	var time := _number(v.get("time", 0.0), "%s 的 time" % where, -INF, 0.0)
	_positive(time, "%s 的 time" % where)
	block["time"] = time if time > 0.0 else 1.0
	block["stats"] = stats
	if key == "buff":
		block["armor"] = armor
		if not shields.is_empty():
			block["shield"] = shields   # 带护盾的才有这一项
	return [block, steps]

## 一段判定(上面读出来的字典)拼成 AttackDef: 动作的那些字段(anim / duration / lunge / armor / magic / fx)每一份都带着,
## Entity 出招的时候当前是哪一段就用哪一段的
static func _segment(hit: Dictionary, move: AttackDef) -> AttackDef:
	var a := AttackDef.new()
	a.threat = move.threat
	a.anim = move.anim
	a.duration = move.duration
	a.lunge = move.lunge
	a.super_armor = move.super_armor
	a.magic = move.magic
	a.elements = move.elements.duplicate()
	a.element_effects = move.element_effects   # 自带属性的附加效果(任务 77): 和属性一样是整招的, 每一段都带
	a.back = float(hit.get("back", 0.0))   # 背击 / 浮空的加成、这一段带的持续伤害会暴击(任务 78): 召小弟 / 增益的段没有这三样
	a.aerial = float(hit.get("aerial", 0.0))
	a.dot_crit = bool(hit.get("dot_crit", false))
	a.cast_time = move.cast_time   # 读条(任务 70): 出招的时候读的是第一段上的
	a.cast_armor = move.cast_armor
	a.fx_color = move.fx_color
	a.fx_size = move.fx_size
	a.fx = hit.get("fx", {})   # 这一段自己的特效; 一招的 cast 在 _parse_move 里只给了第一段
	a.fx_hit = move.fx_hit
	a.kind = hit["kind"] as AttackDef.Kind
	a.active_from = float(hit["from"])
	a.active_to = float(hit["to"])
	if hit.has("area"):
		a.area = hit["area"]   # 地上的范围(任务 64): 没写的是 null, 用的时候按 box 和默认纵深拼(见 AttackDef.ground_area)
	match a.kind:
		AttackDef.Kind.MELEE, AttackDef.Kind.SHOT:
			a.box = hit["box"]
		AttackDef.Kind.FIELD:
			a.field_time = float(hit["time"])
			a.interval = float(hit["interval"])
			a.radius = hit["radius"]
			a.reach = float(hit["reach"])
			a.targeted = bool(hit["targeted"])
			a.follow = bool(hit["follow"])
			a.pull = float(hit["pull"])
		AttackDef.Kind.SUMMON:
			# 召小弟的那一段(任务 72): 召的是哪一种、存在几秒(0 = 没有期限)、同时最多几只、生命是几倍、主人死了留不留
			a.monster = str(hit["monster"])
			a.summon_time = float(hit["time"])
			a.summon_max = int(hit["max"])
			a.summon_hp = float(hit["hp"])
			a.summon_stay = bool(hit["stay"])
		AttackDef.Kind.BUFF:
			# 增益的那一段(任务 73): 给自己还是周围的同队、地上的椭圆多大、上什么增益(写成了对的属性值记在 buff_steps 里)、回百分之几的血
			a.buff_allies = bool(hit["allies"])
			a.buff_radius = hit["radius"]
			a.buff = hit.get("buff", {})
			a.buff_steps = hit.get("buff_steps", {})
			a.heal = float(hit["heal"])
	if a.kind == AttackDef.Kind.SHOT:
		a.spread = float(hit["spread"])
		a.returning = bool(hit["returning"])
		a.shot_speed = float(hit["speed"])
		a.range = float(hit["range"])
		a.pierce = bool(hit["pierce"])
	a.visual = hit.get("visual", {})   # 放出去的东西自己的画面(任务 66): 没写是空的, 用程序画的占位
	if a.kind == AttackDef.Kind.SUMMON or a.kind == AttackDef.Kind.BUFF:
		a.damage = 0   # 小弟拿自己的攻击打 / 增益不打人: 这一段没有伤害和判定框上的其它数值
		a.knockback = 0.0
		a.launch = 0.0
		a.down = 0.0
		a.hitstop = 0.0
		a.stun = 0.0
	else:
		a.damage = int(hit["damage"])
		a.damage_step = float(hit.get("damage_step", -1.0))   # 按等级写的伤害(任务 73): 每级加多少; -1 = 普通的数
		a.knockback = float(hit["knockback"])
		a.launch = float(hit["launch"])
		a.down = float(hit["down"])
		a.hitstop = float(hit["hitstop"])
		a.stun = float(hit["stun"])
		if hit.has("debuff"):
			a.debuff = hit["debuff"]
			a.debuff_steps = hit.get("debuff_steps", {})
		if hit.has("ailment"):
			a.ailment = hit["ailment"]
			a.ailment_step = float(hit.get("ailment_step", -1.0))
	return a

# ---------------------------------------------------------------- 技能
## 怪物的技能(skills): 每个一份字典, 见文件头。不是对象 / 没有判定段的技能不收(错误已经记下了)。
## 不写 range / range 写坏了的先记成 RANGE_UNSET: 默认值要看 attack_range, 它可能要等普攻和技能都读完才定得了(不写 attack_range 的怪按最长的一招算),
## 由 _parse_monster 回头填
static func _parse_skills(v, where: String) -> Array[MonsterDef.Skill]:
	var result: Array[MonsterDef.Skill] = []
	if v == null:
		return result
	if not (v is Array):
		_fail("%s 的 skills 不是一个数组: '%s'" % [where, str(v)])
		return result
	for i in (v as Array).size():
		var label := "%s 的 skills[%d]" % [where, i]
		if not (v[i] is Dictionary):
			_fail("%s 不是一个对象: %s" % [label, str(v[i])])
			continue
		var e: Dictionary = v[i]
		_check_keys(e, SKILL_KEYS, label)
		var s := MonsterDef.Skill.new()
		s.display_name = str(e.get("name", ""))
		s.cooldown = _number(e.get("cooldown", DEFAULT_SKILL_COOLDOWN), "%s 的 cooldown" % label, 0.0, DEFAULT_SKILL_COOLDOWN)
		s.range = _parse_range(e.get("range", null), label)
		s.weight = _number(e.get("weight", 1.0), "%s 的 weight" % label, -INF, 1.0)
		_positive(s.weight, "%s 的 weight" % label)
		if s.weight <= 0.0:
			s.weight = 1.0
		s.trigger = _parse_trigger(e.get("trigger", null), label)
		s.attack = _parse_move(e, label, SKILL_KEYS, true)
		if s.attack != null:
			# 不写 range 的默认值在 _parse_monster 里填: 打人的招 = [0, attack_range]; 不打人的招(只有召小弟 / 增益段的, 任务 72 / 73) = 不限距离
			# (它们不朝人物打, 站在哪儿都出得了)
			result.append(s)
	return result

## 技能的触发条件(trigger, 任务 73): 见文件头。写坏了的值换成能用的(那一条当没写); 一条条件都没写 / 不是一个对象 / 写了的几条全都坏了的是 null
## (当没写)。一个条件键都没写时记一条错误; 写了但全坏了的不重复报(每一处已经各报了一条)
static func _parse_trigger(v, label: String) -> MonsterDef.Trigger:
	if v == null:
		return null
	var where := "%s 的 trigger" % label
	if not (v is Dictionary):
		_fail("%s 不是一个对象: '%s'" % [where, str(v)])
		return null
	_check_keys(v, TRIGGER_KEYS, where)
	var t := MonsterDef.Trigger.new()
	var any := false       # 有没有一条条件是真的写上了的(写成了 false / 100 / 0 的等于没写)
	var written := false   # 有没有写过条件键(HP / 目标的状态 / 两个窗口)
	for key in ["hp_below", "ally_hp_below"]:
		if v.has(key):
			written = true
			var pct := _number(v[key], "%s 的 %s" % [where, key], -INF, 100.0)
			if pct <= 0.0 or pct > 100.0:
				_fail("%s 的 %s 要是一个 > 0 且不超过 100 的数(百分之几): '%s'" % [where, key, str(v[key])])
				pct = 100.0
			t.set(key, pct)
			any = any or pct < 100.0
	for key in ["foe_airborne", "foe_down", "priority"]:
		if v.has(key):
			var flag := _flag(v[key], "%s 的 %s" % [where, key])
			t.set(key, flag)
			if key != "priority":
				written = true
				any = any or flag   # priority 不算条件
	for key in ["on_hit", "foe_cast"]:
		if v.has(key):
			written = true
			var w = v[key]
			if w is bool:
				if w:
					t.set(key, DEFAULT_REACTION)   # true = 用默认的窗口; false = 这一条不要
					any = true
			elif _is_number(w) and float(w) > 0.0:
				t.set(key, float(w))
				any = true
			else:
				_fail("%s 的 %s 要是一个 > 0 的数(秒), 或者 true(= %s 秒): '%s'" % [where, key, _pretty(DEFAULT_REACTION), str(w)])
	if v.has("chance"):
		var chance := _number(v["chance"], "%s 的 chance" % where, -INF, 100.0)
		if chance <= 0.0 or chance > 100.0:
			_fail("%s 的 chance 要是一个 > 0 且不超过 100 的数(条件满足的时候出的几率, 百分数): '%s'" % [where, str(v["chance"])])
			chance = 100.0
		t.chance = chance
	if not any:
		if not written:
			_fail("%s 里一条触发条件都没写(可以用的是 %s)" % [where, str(TRIGGER_KEYS)])
		return null
	return t

## 技能的使用距离 [最近, 最远]: 两个都是 >= 0 的数、最近 < 最远。不写、写坏了的(报一条)是 RANGE_UNSET——用默认的 [0, attack_range](贴身才会用),
## 打人的和不打人的招各是哪一种在 _parse_monster 里定
static func _parse_range(v, label: String) -> Vector2:
	if v == null:
		return RANGE_UNSET
	var r = v
	var ok: bool = r is Array and (r as Array).size() == 2
	if ok:
		ok = _is_number(r[0]) and _is_number(r[1]) and float(r[0]) >= 0.0 and float(r[0]) < float(r[1])
	if not ok:
		_fail("%s 的 range 要是 [最近, 最远] 两个数(0 <= 最近 < 最远): '%s'" % [label, str(v)])
		return RANGE_UNSET
	return Vector2(float(r[0]), float(r[1]))

## 不写 attack_range 的怪按自己最长的那一招算(任务 75): 每一招打人的头一段(Monster._blow_of)是近身判定的, 取它地上的范围的远端(HitArea.x_span——
## 矩形 / 圆 / 椭圆都认; 判定框往后伸的——box 的向前距离是负的——远端照样是离脚底最远的那一头)里最大的, 加人物表的受击圆的半径(CharacterDB.hurt_radius):
## 也就是这一招够得着目标的最远脚距(和目标对着纵深的时候)。近身判定放出去就不动(Strike), 所以前冲不用管(出招按头一段够不够得着, 见 Monster._move_reaches)。
## 飞行物 / 持续区域 / 只有召小弟 / 增益段的招不算(前两种的横向由它们自己的 range 管, 后两种不打人); 一招近身的都没有 = MonsterDef 的默认值(165)
static func _longest_reach(def: MonsterDef) -> float:
	var moves: Array[AttackDef] = []
	if def.attack != null:
		moves.append(def.attack)
	for s in def.skills:
		moves.append(s.attack)
	var far := -INF
	for move in moves:
		var blow := Monster._blow_of(move)
		if blow != null and blow.kind == AttackDef.Kind.MELEE:   # 只有召小弟 / 增益段的招不打人(blow 是 null)
			far = maxf(far, blow.ground_area().x_span(1).y)
	return MonsterDef.new().attack_range if far == -INF else far + CharacterDB.hurt_radius()

## 场景读得出来、根节点带 Monster 脚本, 并且有 idle / move、受击 / 死亡 / 倒地 / 起身 和每一招用的动画。
## 读一次场景而已: 实例化一个看一眼就释放, 不加进场景树。没有场景的(写了 Spine 的怪, scene 是空的)不用查
static func _check_scene(def: MonsterDef) -> void:
	if def.scene == "":
		return
	if not ResourceLoader.exists(def.scene):
		_fail("怪物 '%s': 场景不存在: '%s'" % [def.id, def.scene])
		return
	var packed = load(def.scene)
	if not (packed is PackedScene):
		_fail("怪物 '%s': %s 不是一个场景" % [def.id, def.scene])
		return
	var node := (packed as PackedScene).instantiate()
	if not (node is Monster):
		_fail("怪物 '%s': 场景 %s 的根节点要带 Monster 脚本" % [def.id, def.scene])
	elif def.ally and not (node is Summon):
		_fail("怪物 '%s': 召唤物(ally)的场景 %s 的根节点要带 Summon 脚本(替人物打的才是召唤物)" % [def.id, def.scene])
	elif def.underling and not (node is Underling):
		_fail("怪物 '%s': 小弟(underling)的场景 %s 的根节点要带 Underling 脚本(替怪物打的才是小弟)" % [def.id, def.scene])
	else:
		var anim := node.get_node_or_null("Visual/Anim") as AnimatedSprite2D
		if anim != null and anim.sprite_frames != null:
			var wanted: Array = [IDLE_ANIM, MOVE_ANIM] + HURT_ANIMS
			if def.attack != null:
				wanted.append(def.attack.anim)
			else:
				wanted.append(DEFAULT_ATTACK_ANIM)
			for s in def.skills:
				wanted.append(s.attack.anim)
			for animation in wanted:
				if not anim.sprite_frames.has_animation(animation):
					_fail("怪物 '%s': 场景 %s 里没有 '%s' 这个动画" % [def.id, def.scene, animation])
	node.free()

# ---------------------------------------------------------------- 查询
## 按 id 找怪物; 没有返回 null
static func monster(id: String) -> MonsterDef:
	ensure_loaded()
	return _monsters.get(id)

static func has(id: String) -> bool:
	ensure_loaded()
	return _monsters.has(id)

## 全部怪物的 id(配置里的顺序)
static func ids() -> Array:
	ensure_loaded()
	return _monsters.keys()

## 生成一只 id 这种怪: 按 scene 实例化, 再把表里的数据套上去(Monster.apply_def)。写了 Spine / picture、没做场景的(scene 是空的)建一个光杆节点
## (画面 / 影子 / 包围盒由 Entity 进场景树时自己建, 见 Entity._make_anim); 召唤物(ally)带 Summon 脚本、小弟(underling)带 Underling 脚本。
## 是 1 级的数值, 地牢里由 Room 按等级和难度加强。没有这种怪、场景不对时记一条警告并返回 null
static func spawn(id: String) -> Monster:
	ensure_loaded()
	var def: MonsterDef = _monsters.get(id)
	if def == null:
		push_warning("MonsterDB: 怪物表里没有 '%s'" % id)
		return null
	var node: Node = null
	if def.scene == "":
		node = Summon.new() if def.ally else (Underling.new() if def.underling else Monster.new())
	else:
		if not ResourceLoader.exists(def.scene):
			push_warning("MonsterDB: 怪物 '%s' 的场景不存在: %s" % [id, def.scene])
			return null
		node = load(def.scene).instantiate()
		if not (node is Monster):
			push_warning("MonsterDB: 怪物 '%s' 的场景 %s 的根节点要带 Monster 脚本" % [id, def.scene])
			node.free()
			return null
	var m := node as Monster
	m.apply_def(def)
	return m
