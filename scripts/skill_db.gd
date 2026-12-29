class_name SkillDB
extends RefCounted
## 提示的判定数值包含装备加级，下一级预览仍取决于是否还能花 SP 学习。
## 技能配置(data/skills.json)的读取、校验和查询。只放数据, 不依赖场景节点。
##
## 配置文件的结构:
##   sp        SP 的规则: {"start": 开局有多少 SP}
##   reset     可选, 重置技能的花费(和 DNF 一样第一次免费、之后一次比一次贵): {"base": 第二次要多少金币, "step": 每多重置一次多多少, "cap": 最多多少}
##             第 n 次重置(已经重置过 n 次, n 从 0 数)要 base + step x (n - 1), 不超过 cap; step / cap 可选。不写 reset = 重置不要钱
##             (次数记在 SkillBook.resets, 花钱的入口是 Player.reset_skills)
##   commands  可选, 指令(搓招)的规则: {"window": 相邻两步最多隔几秒(> 0), 不写是 0.3;
##                                   "refund": 用指令放技能回这个技能 MP 消耗的百分之几(>= 0, 向下取整), 不写是 0 = 不回}
##   basic     人物的基本攻击(普攻), 必填: {"combo_hold", "ground", "air"}
##             styles      可选，按基础职业 id 替换整套 ground、air、dash（单段），转职继承。坏的一套整体回退。
##                         heavy 是没有指令时的地面重击，finisher 替代第二段后的重击，charged 为长按版本。
##                         air_heavy 是跳跃中按重击的快速下劈，落地才开始计时。只能用近战，from 写 0。
##                         每段可写 magic / pull（改成拉近）、color、strafe（上下走射，0~1）；
##                         shot={speed, range, targets=1, next=100, shape=arrow/rivet}，射速、距离、最多命中数、后续伤害百分比。
##                         axe 为蓄力重斧。blow 同地面重击，from 为蓄满时刻，hold 为蓄满后还能持斧多久。
##                         limits 按普通 / 精英 / 首领写韧性格数，reset 与 window 为重置、破韧窗口秒数。
##                         poise 是每段削韧格数。近战技的 rage 可在渴战施放时替换范围、力道、内勾和特效。
##                         heavy 的 steady 为站稳 0.3 秒后的额外回复，charged 的 cost 在射出时扣除。
##             combo_hold  可选: 连击的一段动作播完之后, 多久之内再按攻击键还能接着打下一段(秒, >= 0); 不写是 0
##             counter        主动打断。precise 精准命中提前量，flinch / stagger 硬直下限，normal / bonus 为追击加成百分比，
##                            brief / window 为追击时间，职业回馈与击返弹的伤害、速度、射程独立配置。未配时不启用。
##             defense        可选。格挡时长 guard、正面弹反 parry、承伤比例 chip，滑步时长 step、避击 evade、精准 perfect。
##                            speed 是移动速度，cooldown 是防御共用冷却，reply 是反击窗口，pause 是精准顿帧。
##                            buffer / tech 为受身的落地前 / 后窗口，roll / stand 为翻身时长和独立冷却，时间统一按秒。
##                            will / extend / recover、aim、cool / vent 是反击命中的职业资源和状态收益。
##             styles 下 riposte 按单段普攻写，每次出手只在首次造成伤害时获得职业收益。未配防御或反击的旧职业保持原操作。
##             aerial         可选，共用空战参数。boost 为追身首击与空中连击后两段的补升速度，buffer 是预按秒数，
##                            reach / depth 限制追身的横向距离和纵深偏差，stop 保留贴身距离，speed / duration 限制位移。
##             styles 下 air_chain 可接两段空中普攻，写法同 air。非战士的 air_heavy 需先在空中发动攻击。
## 攻击技能 air_form 属于单段 hover 招式，仅作用于空中施放。上钩写 reach_down / lift；飞行物写下倾斜率 slope，
## 再配 fan（扇射斜率）、recoil / slam（反冲速度 / 击倒秒数）或 pierce（最多贯穿目标数）中的一组。
##             confirm        可选，开启地面技能末段命中取消。buffer 为可提前输入的动作秒数，dash 为松手仍可短冲的秒数。
##                            两项均须大于零且不超过 0.3 秒。关闭 recovery_cancel 或省略 confirm 则不开放。
##             recovery_cancel  可选(任务 68): 后摇取消的开关。true(不写时的默认)= 普攻 / 技能的动作过了取消点(cancel_from)之后按方向就走、双击就跑
##                                   (见 Player._tick_recovery); false = 和以前一样, 动作必须播完
##             ground      地面连击的段, 按顺序, 至少一段。每一段的字段都可以不写(用 AttackDef 的默认值):
##                         anim          用哪个动画, 不写是 attack
##                         duration      整个动作多长(秒, > 0)
##                         from / to     判定生效的起止时间(秒, 0 <= from < to <= duration)
##                         box           可选: [向前距离, 离地高度, 向前长度, 高度](后两个 > 0), 和技能判定段的 box 一个意思
##                         area          可选(任务 64): 这一段在地上的范围, 写法同技能判定段的 area(见下面); 不写 = 矩形, 横向照 box、纵深一格
##                         damage        可选: 攻击力的百分比(>= 0 的数, 取整)
##                         knockback / launch / down / hitstop / stun / lunge   可选(>= 0)
##                         back / aerial 可选(任务 78, >= 0 的百分数): 背击 / 浮空的加成——这一段打中背对着自己的 / 空中的目标时伤害加这么多(同技能的判定段)
##                         down          可选: 这一段把目标放倒多久(秒); 不击飞只写 down = 当场放倒, 击飞的不写 = 落地后按默认时间倒地(见 AttackDef.down_time)
##                         cancel_from   可选: 取消点——最早什么时候可以接着打下一段(秒, >= to; 接早了会掐掉这一下的判定); 不写是 to。
##                                       也是后摇能用移动取消的最早时刻(任务 68)
##                         fx            可选(任务 44): 这一段的近身判定放出去的那一刻在人物身上放一次的特效(一段特效, 写法见下面"判定段的 fx")
##                         sound         可选(任务 44): 这一段放出去的时候放的音效(一段 sound); 不写 = audio.json 里 swing 那一段
##             air         空中攻击的一段, 字段同上(cancel_from 也管空中衔接, 不写是 to; anim 不写是 attack_air)
##             dash        可选, 冲刺 / 跑攻(和 DNF 一样: 地面上双击并按住左 / 右方向键 = 冲刺, 冲刺中按攻击键 = 跑攻, 见 Player);
##                         不写 = 人物不会冲刺。字段:
##                         speed         冲刺的速度是移速的几倍(> 0), 不写是 1.5
##                         window        双击的两下最多隔几秒(> 0), 不写是 0.3
##                         anim          冲刺的时候循环播的动画, 不写是 dash
##                         attack        跑攻的一段, 字段同 air(anim 不写是 attack_dash), cancel_from = 最早什么时候能接着打(接连击的第一段 / 强制接技能) / 后摇能用移动取消。
##                                       可以整个不写 = 用 AttackDef 的默认值
##   skills    技能, 每个一份字典(字段见下)。想加一个技能: 往 skills 里加一份, 图标放进 assets/icons/skills/
##             (MP MAX 的基础值和回复在 character.json 里: MP MAX 随等级长)
##
## 按技能等级变化的数值(下面写作 value)一律是: 一个数(每级都一样), 或者 [1 级的值, 每升一级加多少]
##
## 公共字段:
##   attuned_desc     装备改变贯穿、纹章顺序或升温规则时替代原说明（可选）。
##   id, name, desc   (name / desc 写英文: 英文原文就是翻译键, 别的语言写在 data/i18n/skills.csv, 见 I18n)
##   type       "attack"(主动攻击) / "buff"(主动增益) / "passive"(被动) / "force"(强制, 见下面)
##   icon       可选, 不写是 res://assets/icons/skills/<id>.png
##   max_rank   最高几级(>= 1)
##   starter_for  可选，选人界面创建这个基础职业时，用初始 SP 学一级并放在首格。须为 1 级可学攻击，前置限天生技能。
##   req_level  学它要的人物等级(>= 1)
##   req_sp     每学一级要的 SP(value)
##   requires   前置技能 [{id, rank}], 全都要满足; 可以不写
##   pos        技能树窗口里的格子 [列, 行], 窗口是 TREE_COLS x TREE_ROWS。同一个格子可以给两个"不会同时出现"的技能
##              (比如两条转职路线各一个): 一个人物看得到其中这一个就看不到另一个, 才算挤在一起
##   class      可选, 属于哪一档职业(职业表 classes.json 的 id): 人物的职业链上有那一档才看得到、学得了; 不写 = 通用。
##              写错了(职业表里没有)报错并当通用技能
##   granted    可选, true = 天生具备: 进到 class 那一档职业的时候学到 1 级(不花 SP、不看等级和前置, 见 Player.advance_to)。
##              第 1 级自己花 SP 学不了、也退不掉, 第 2 级起照常; 要写了 class 才能写。不写 false
## 主动技能(attack / buff):
##   mp         耗多少 MP(value), 不写是 0
##   special    可选, 耗多少特殊能力条的值(value), 不写是 0(特殊能力条是职业的东西: 职业表 classes.json 每一档的 special, 见 JobDB)。
##              学得了它的哪一档职业没有特殊能力条、或者某一等级的消耗超过那条的上限时报错: 那个职业永远放不出来它那几级
##   weaves     可选，仅限 burst 攻击。same 是同色，all 是四色，双色键按 fire+ice 等属性表顺序。
##              每种 {name, desc, hit} 用一个 field 替换原判定，共用原出手时间。没配的组合沿用原技能。
##   weave_bonus 可选，超过两枚后每多一枚给组合直击增加的百分比。不乘持续时间和控制。
##   burst      可选, true = 强力法术(魔法纹章是职业的东西: 职业表 classes.json 的 sigils, 见 JobDB.Sigils): 放它要把身上的魔法纹章全消耗掉,
##              至少攒够那一块的 burst_min 枚才放得出; MP 消耗照 mp, 不吃纹章的加价(见 Player._cast_skill)。
##              学得了它的每一档职业都得有 sigils(不然那些职业的人永远放不出来它), 读完了查
##   cooldown   冷却(秒), 不写是 0
##   cast       {anim: 用哪个动画, duration: 整个动作多长(秒)}; 不写、或者只写一项时, 另一项是 attack / 0.4 秒
##   speed      可选, 施放动作跟哪个速度: "attack"(攻击速度, 不写时的默认) / "cast"(施放速度, 读条 / 法术类的技能)。
##              整个动作的时间轴按那个速度压缩(判定跟着提前), 动画也跟着快(见 attack / Player._cast_skill); 普攻一直是攻击速度
##   cast_time  可选(任务 70), 读条时间(秒, > 0): 放它先站着读条这么久, 读完动作才开始; 不写 = 没有读条。读条时间跟着这个技能的速度算(speed)。
##              读条期间动不了, 挨了有受击反应的一下 / 被上了控制类异常状态就断: 技能没放出来, MP 和冷却照扣(和 DNF 的读条技能一样, 见 Entity)。
##              读条的技能读完了才真的放出去(发 Player.skill_cast、上增益); 人物读条时 HUD 顶上报一条"某某 正在施放 某技能"
##   cast_armor 可选(任务 70), 读条期间霸不霸体, 要和 cast_time 一起写: true = 读条期间霸体(挨打不断)/ false = 读条期间不霸体
##              (哪怕这一招自己写了 armor、身上挂着带霸体的增益)。不写 = 照这一招的 armor
##   air        可选, 空中技能(和 DNF 一样逐个技能配; 不写 = 只能在地面上放, 见 Player._cast_skill):
##              "cast"   空中也能放, 施放期间照常往下落
##              "hover"  空中也能放, 施放期间停在空中(滞空, DNF 的空中射击那种), 动作播完接着落
##              "land"   空中也能放, 放的时候很快落地(DNF 的银光落刃那种), 落地之后动作接着播完
##              "only"   只能在空中放(DNF 的空中连斩那种)
##   sound      可选(任务 44): 放这个技能的时候放的音效(一段 sound, 写法见 AudioDB 的文件头); 不写 = audio.json 里 cast 那一段
##   出手的 fx、技能 fx.cast / fx.hit 均可写 "@名字" 引用 data/fx.json 的 effects，亦可内联配置。
##   fx         {color: 特效的颜色(#rrggbb), size: 特效的大小}, 可选。还能写两段特效(任务 44; 一段特效 = 一个 visual——图 / 序列帧 /
##              Spine / 粒子场景, 写法见 Art 的文件头——再能写 time 活几秒 / facing 跟着朝向翻, 见 ArtFx):
##              cast   放这个技能的那一刻在人物脚底放一次(写了它, 近身判定放出去的时候不再放特效表的 swing)
##              hit    这个技能的每一段打中了, 在打中的地方放一次
##   armor      可选, true = 霸体: 攻击技能是施放的期间, 增益技能是增益生效的期间(所以要有 stats 和 time)。
##              霸体 = 挨打照样掉血, 但动作不停: 不硬直、不击退、不击飞(见 Entity.has_super_armor)。不写是 false
##   camera     可选(任务 120), 放这个技能的时候镜头的特写: "closeup" = 必杀技特写——镜头推近看人物(放大到 1.6 倍, 人物占画面高度的 64%),
##              停到技能放完再回到原来的倍数(见 CameraRig.closeup)。不写 / 写错了 = 镜头不动
##   command    可选, 指令(搓招, 任务 66 起是一串步骤): 用 + 隔开的每一步是 1 ~ 4 个箭头(← ↑ → ↓, 屏幕上的绝对方向), 或者一个键
##              (attack / jump / heavy_attack / skill_1 ~ skill_6), 最后一步必须是键。"↓→+attack" = 点按 ↓、→, 再按攻击键;
##              键也能出现在中间、开头就是键也行: "attack+attack+heavy_attack"(两下普攻接重击键 = 收招)/ "heavy_attack"(只有重击键)。
##              学了之后照着按就放这个技能, 不用放上技能栏(见 Player._try_command); 同一条指令不能配给两个技能; 被动 / 强制技能不能写。
##              最后两下是同一个左 / 右方向、按键又是 attack 的(→→+attack)也不行: 地面上那是跑攻(和 DNF 一样), 这条指令永远放不出来。
##              整条最多 6 步。按下的键对上了一条、同时还是另一条更长的指令的开头的时候: 只有 heavy_attack 会等一步(它自己没有别的功能,
##              见 Player._pending), 别的键照旧立刻出最长的那条
##   近战段 follow=true 时打击范围跟随实际脚点移动，保持出招的朝向，每个目标仍只打一次。
##   drive      战意技最后一次近战命中才结算。will 是点数，extend / reserve / recover 是秒数。
##              recover 技在虚弱中按平常攻速出手，伤害照常衰减。一次施放最多回报一次。
##   links      可选，攻击技能在地面可接出的同职业攻击技能 id 列表。到 cancel_from 才出下一招，见 Player.can_link。
##   cancel     可选, true = 不用学强制就能取消普攻: 和学了强制一样, 普攻 / 跑攻的一段里按了它的指令, 到了 cancel_from 就接出来(见 Player._queue_skill)。这类地面攻击也可接跳跃重击。
##              给收招用的指令写的(两下普攻接火球术那种); 别的技能照旧要学强制。不写 false
##   cancel_from  可选(任务 68): 后摇取消的取消点——动作开始多少秒之后, 按方向就走、双击就跑(见 Player._tick_recovery; 普攻的段有同名字段, 见上面 basic)。
##              主动技能能写。攻击技能: 不写 = 最后一段判定结束的时候(近身判定到 to、飞行物 / 持续区域 / 召唤物到 from 就放出去了); 写了不能早于它
##              (早了会掐掉判定: 报错并夹回去)、不能超过 cast.duration(动作播完之前都取消不了)。增益技能没有判定: 不写 = 后摇不能取消, 想能取消就写。
##              写 false = 这个技能的后摇不能用移动取消。动作跟攻速 / 施放速度走的时候它也除以速度
##   range      可选, 范围的档位: ranges(见下面)里一档的 id。写了提示框多一行 Range; 读的时候拿判定段量出来的最远距离核对——
##              近身判定 = 地上的范围横向伸到最远的地方, 飞行物 = 射程 + 它的判定框伸到前面的那一段, 持续区域 = reach + 横向半径, 召唤物不算——
##              和写的档对不上报错、这一行不写(见 _check_ranges)。增益 / 被动 / 强制技能不能写
##   ranges     可选, 范围的分档(任务 66), 从小到大一个数组, 每档 {id, name(英文, 翻译键), up_to: 最远是普通攻击范围的几倍以内}
##              或者 {id, name, "screen": true}(全屏 = 超大范围, 不看距离)。普通攻击的范围 = 地面连击第一段的判定伸到脚底前面多远。
##              不写 ranges = 技能写了 range 也报错(对不上档)。数值是暂定的, 以后在配置里调
##   reset     可选, true = 重置冷却的技能(任务 67): 放成了把别的技能的冷却全部重置, 自己的冷却照常开始(见 Player._cast_skill)。
##              冷却缩减 / 冷却恢复速度是人物的属性(装备 / 被动 / 增益的 cdr / cd_recovery, 见 ItemDB.STAT_INFO), 不写在技能上
## attack:
##   magic      可选, true = 魔法伤害: 伤害按魔法攻击力的百分比算(跟着智力), 目标按魔法防御力减免; 不写是物理伤害
##   element    可选, 这个技能的伤害是什么属性(和 DNF 的属性攻击一样): fire(火)/ ice(冰)/ light(光)/ dark(暗), 不写 = 无属性。
##              任务 82 起能写几种(数组, 比如写两三种 ["fire", "ice"]): 每一段都带着这几种属性, 伤害按"攻方属强 - 目标属抗"最高的那一种算(DNF 的多属性攻击
##              吃最高的属强), 属性自带的附加效果几种都掷, 放出去每种属性得一枚纹章。
##              整个技能的每一段都是这些属性(召唤物拿自己的攻击打, 不算): 伤害减完防御之后、乘暴击之前乘 (1 + (攻方属强 - 目标属抗) / 220),
##              属强 / 属抗是属性键 el_fire ... / res_fire ...(ItemDB.STAT_INFO, 规则见 CharacterDB 的 combat.element)。写错了报错并按无属性算。
##              有魔法纹章的职业(职业表的 sigils)放出带属性的技能还得一枚这种属性的纹章(见 Player.gain_sigil)
##   lunge      判定生效期间的水平速度(像素 / 秒，负数后撤), 不写是 0
##   aim_gain   单段近战或投射物首次对无盾敌人造成伤害时获得的凝神。每次施放只给一次。
##   heat       本招替代职业施放升温值，可为 0。quench 只可过热时施放，结束过热，两者不能同时设置。
##   spend_sigil 单枚施法，使用最早取得的纹章，所有段继承该属性。与 burst 和固定属性互斥。
##   discharge  可选。true 表示 special 是最低门槛，出手扣完整条，不回施放资源，弹头伤害不受资源档位影响。
##   hook       只写在近身判定段上。true 把击退改为内勾，距离、霸体和地形规则与普攻内勾相同。
##   hits     判定段, 至少一段, 时间上不能重叠(近身判定占着 from ~ to, 别的只占 from 那一瞬间)。每段是一个"打出去的东西",
##             kind 决定是哪一种(见下面), 不写是 melee。下面几段的 from 都是从动作开始算的秒数
##             melee / shot / field 共有: damage(value, 100 攻击力的百分比), knockback / launch / hitstop / stun(value, 不写取 AttackDef 的默认值),
##                                  down(value, 不写是 0: 击飞的落地后按默认时间倒地), debuff / ailment(可选, 见下面),
##                                  back / aerial(可选, 任务 78: 背击 / 浮空的加成 %, 能按级写成 value; 打中背对着自己的 / 空中的目标时伤害加这么多, 加在 character.json 的 combat.bonus 上,
##                                  在属强的后面、暴击的前面, 见 Hitbox.back_mult / aerial_mult), dot_crit(可选, 任务 78: true = 这一段带的持续伤害会暴击, 每一跳按上它的那一刻记下的暴击率 / 暴击伤害掷;
##                                  不写不暴击)。召唤物那一段这几个都不能写
##   melee(不写 kind): 近身判定, 到了 from 放出去一个不动的判定区(Strike, 静止的弹幕)。to = 它没了的时刻(秒, > from, <= cast.duration);
##             box = [向前距离, 离地高度, 向前长度, 高度](后两个 > 0), 相对人物的脚底。高度那两个管打多高(要和目标身体的高度重合);
##             横向那两个在不写 area 时也是地上的范围的横向
##   finish    可选，写在普通攻击技能的一段上。name 为触发时的浮字，mark 为本职业另一招施加的减益名，fx 为命中特效。
##             bonus（这一下增伤百分比）或 gain（获得多少职业资源）二选一。命中自己挂过标记的目标且没被对应护盾挡住才收印。
##   area(写在近身判定 / 飞行物的判定段上; 可选, 任务 64): 这一段在地上的范围——目标(怪物 / 人物)有一个受击圆(圆心 = 脚底, 半径 hurt_radius),
##             它碰到这个范围才打得着(规则见 HitArea / Hitbox.reaches)。三种写法挑一种:
##             {"rect": [向前距离, 纵深偏移, 向前长度, 纵深]} 矩形     {"circle": [向前距离, 纵深偏移, 半径]} 圆
##             {"ellipse": [向前距离, 纵深偏移, 横向半径, 纵深半径]} 椭圆
##             都相对人物的脚底(飞行物的相对它自己): x 向前, y 纵深(向屏幕下方 = 靠前为正), 可以是负的; 长度 / 纵深 / 半径 > 0。
##             不写 = 矩形: 横向照 box, 纵深是人物表的 combat.area.depth(一格)、以脚底为中点。持续区域的范围就是它自己的 radius / reach(不能再写 area)
##   shot:    飞行物(投射物, DNF 的子弹 / 剑气那种): from 那一刻飞出去, 朝人物的朝向直线飞(地上的范围跟着它走),
##            伤害 / 命中 / 暴击 / 等级压制都按施放者算(见 Projectile)
##            speed    飞多快(像素 / 秒, > 0)
##            range    最多飞多远(像素, > 0): 飞到头 / 出了地面就没
##            pierce   可选, false = 打中第一个目标就没; 不写 = 穿过去, 每个目标只吃一下(和 DNF 的子弹一样)
##            box      判定框, 相对飞行物自己(原点 = 它在地面上的投影); 在空中放出来的飞在空中
##   field:   持续区域(DNF 的阵 / 火海那种): from 那一刻在地上出现, time 秒内每隔 interval 秒对里面的目标结算一下
##            (每一下是一个新的判定, 各掷各的命中 / 暴击; 见 Field)
##            time     持续几秒(value, 每一级都要 > 0)
##            interval 可选: 每隔几秒结算一下(秒, > 0), 不写是 0.5
##            radius   [横向半径, 纵深半径](像素, 都 > 0): 地面上的一个椭圆, 受击圆碰到它的目标都算(不看高度)
##            reach    可选: 椭圆的中心在人物前面多远(像素, >= 0), 不写是 0(就在人物脚下)
##            pulse_only 可选，true = 每拍只在当帧结算，空拍不留到敌人走入。默认仍允许空拍补中。
##            follow   可选, true = 跟着人物走; 不写 = 出现之后不动
##   summon:  召唤物(DNF 的召唤兽 / 分身那种): from 那一刻在人物身边召出怪物表里的一种怪, 替人物打(见 Summon)。
##            伤害 / 暴击率 / 等级照抄施放那一下的人物; 到时间消失, 人物死了跟着消失, 换房间跟着走
##            monster  怪物表里的 id, 那一种要写 "ally": true(见 MonsterDB)
##            time     存在几秒(value, 每一级都要 > 0)
##            max      可选: 同时最多几只(>= 1 的整数), 不写是 1; 超过时最早的那只消失
##            hp       可选: 生命是怪物表里的几倍(value, 每一级都要 > 0), 不写是 1
##            这一段没有伤害 / 判定框 / 减益(它拿自己的攻击打)
##   fx(写在任何一种判定段上, 可选; 任务 44): 这一段放出去的那一刻在出招的人身上放一次的特效(一段特效: 写法同上面 fx 的 cast),
##            放完自己没; 召唤物那一段也能写(召出来的时候放)。近身判定那一段不写 fx、技能也没写 fx.cast 的, 放特效表(data/fx.json)里的 swing
##   visual(写在 melee / shot / field 段上, 可选; 任务 66): 这一段放出去的东西自己的画面(一段 visual: 图 / 序列帧 / 场景, 写法见 Art 的文件头),
##            挂在放出去的东西上、跟着它走、和它一起没; 写了它那个东西不再画程序画的占位。近身判定的在它地上的范围的中心(地面上; 要抬高 / 挪动在 visual 里写 offset),
##            飞行物的在判定框的中心, 这两种锚点是 center; 持续区域的在椭圆的中心, 锚点 bottom(画面立在它的原点上)。
##            场景那种的根节点带 SkillFx 的话, 宿主没了它自己收尾(见 SkillFx.release)。召唤物那一段不能写
##   pull(写在 field 段上, 可选; 任务 66): 每一下打中了把目标往区域的中心吸多快(像素 / 秒, value, >= 0): 给目标一个朝着中心的击退速度, 按击退的规矩衰减
##            (Entity.drag)。霸体 / 浮空的不吸(倒在地上的照吸)。别的段不能写
##   debuff(写在 melee / shot / field 段上, 可选): 打中了(命中率掷过了)再给目标上的减益, 和 DNF 的减速 / 减防类技能一样持续一段时间。
##            目标无敌 / 没打中 / 被这一下打死了的不上。人物的减益并进能力(和增益一个算法, 见 Player._refresh_stats), 怪物的见 Monster._refresh_stats
##            name   英文名(翻译键): 落在目标身上时头顶飘一下, 提示框里也写。同名的减益算一种: 再上一次重新计时, 不叠加
##            time   持续几秒(value, 每一级都要 > 0)
##            stats   {键: value}: 属性减成, 键见 ItemDB.STAT_INFO, 一般是负数(-30 的移速 = 慢 30%)
##   ailment(写在 melee / shot / field 段上, 可选): 打中了(命中率掷过了)再掷发动几率, 上了就挂在目标身上的异常状态, 和 DNF 的灼烧 / 眩晕一样。
##            种类在 data/ailments.json(AilmentDB): 持续伤害(dot)每隔 0.5 秒掉一次血, 眩晕 / 冰冻动不了, 束缚走不了(规则见 Entity.apply_ailment)。
##            几率 / 持续时间 / 每秒伤害都按等级线性(value); 异常抗性、等级压制的规则见 AilmentDB 的文件头
##            kind    必填: data/ailments.json 里的 id(burn / stun ...)
##            chance  可选: 发动几率(%), 不写是 100
##            time    持续几秒(value, 每一级都要 > 0); 控制类的按异常等级和目标等级的差放大 / 缩小
##            damage  持续伤害必填(value, 每一级都要 > 0): 每秒掉施放者攻击力的百分之几(magic 的那一种按魔法攻击力); 控制类不能写
##            level   可选: 异常等级(value), 不写 = 施放者当时的等级。每比目标高 / 低一级, 发动几率 + / - 2%
## buff:
##   stats      属性加成 {键: value}, 键见 ItemDB.STAT_INFO; 可以是负的(有代价的增益)
##   time       stats / shield / attack_element 生效几秒(value, 每一级都要 > 0); 只回血的增益不写
##   heal       可选, 立刻回 HP MAX 的百分之几(value)。stats / heal / shield / attack_element 至少要有一样
##   attack_element 可选(任务 82, 和 DNF 的属性契约 / 属性药水 / 别人给的"光之兵刃"一个意思): 属性攻击——"fire" 或者几种的数组(ItemDB.ELEMENTS 里的 id)。
##              增益在身上的时候人物的攻击都带上这些属性: 普攻和没写属性的技能因此吃属强, 自带属性的技能和它并在一起(见 Entity.attack_elements); 跟着 time 计时, 只带它的增益也行
##   shield     可选, 增益期间挂着的护盾(任务 48 / 54): "physical"(物理护盾: 吸收物理伤害、霸体)/ "magic"(魔法护盾: 吸收魔法伤害,
##              魔法那一下的控制 / 减益无效、魔法的持续伤害不掉血)/ 写成数组两种都有——这几种写法盾值用默认值(character.json 的 combat.shield);
##              带盾值的写成 {"kind": "physical", "amount": value}(盾值: 一共能吸收多少伤害, 每一级都要 > 0; 不写 amount 用默认值)。
##              按次数的盾(任务 80)写成 {"kind": "magic", "hits": value}: 挡几下, 每一下整个挡下(value 是 >= 1 的整数, 或者 [1 级的下数, 每级加几], 每一级都要是 >= 1 的整数);
##              amount 和 hits 只能写一个。多层的再加 "layers": value(层数, >= 1 的整数, 写法同 hits; 不写 = 1 层): 每一层一份上限, 外层先用。
##              最后一层用完护盾才碎, 规则见 Entity.gain_shield
## passive:
##   stats      属性加成 {键: value}
##   shield     可选(任务 81): 学了就一直生效的护盾(常驻的), 写法同增益的 shield(种类 / 盾值或次数 / 层数, 盾值和技能的一样能按级写成对);
##              对象里还能多写三个——time 持续几秒(不写 = 没有时间限制, 直到被打碎)/ cooldown 没了之后几秒内不再挂(不写 = 0)/ "on": "hit" 挨了一下才挂上
##              (不写 = 学会就挂、冷却一完再挂)。不写 cooldown 的没了之后不自己回来(升一级 / 重置了再学才是新的), 见 Player._kept_shields。
##   attack_element 可选(任务 82): 属性攻击, 写法同增益的——学了它, 人物的攻击都带上这些属性(职业天生的属性攻击用天生具备的被动技能给, 见 granted)。
##              stats / shield / attack_element 至少要有一样
## force(强制, 和 DNF 的"强制-XX"一样是技能树里单独的一个技能):
##   skill      被强制的主动技能(attack / buff)的 id: 学了这个技能, 那个技能就能在普攻的一段后面直接接出来, 取消普攻的动作
##              (见 SkillBook.is_forced / Player)。被强制的技能要写进 requires(至少 1 级), 一个技能只能有一个强制
##   max_rank   只能是 1。它自己放不出来: 不能放上技能栏, 不能配指令
##
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## 技能类型(SkillDef.Type 的顺序): 配置里的写法 / 界面上的叫法(英文原文, 翻译键; 见 type_name) / 提示框里名字的颜色
const TYPE_IDS := ["attack", "buff", "passive", "force"]
const TYPE_NAMES := ["Active Attack", "Active Buff", "Passive", "Force Cancel"]
const TYPE_COLORS := [Color("ffb347"), Color("8ee6a0"), Color("8ecbff"), Color("f6d96b")]
const PATH := "res://data/skills.json"
const ICON_DIR := "res://assets/icons/skills"
## 技能树窗口最多几列 x 几行(界面按它留位置; 配置里的 pos 不能超出)。宽度顶到了人物属性窗口, 要再放技能只能加行:
## 6 行里第 6 行只有女巫师自己的占位技能(别的人物看得到的那一棵树还是 5 行, 见 tree_size), 第 7 / 8 行是女巫师的技能(任务 66)
const TREE_COLS := 5
const TREE_ROWS := 8
## 施放动作 / 挥砍特效的默认值
const DEFAULT_ANIM := "attack"
const DEFAULT_DURATION := 0.4
## 判定段里数值的默认值(和 AttackDef 一致)
const DEFAULT_KNOCKBACK := 658.0
const DEFAULT_LAUNCH := 0.0
const DEFAULT_HITSTOP := 0.05
const DEFAULT_STUN := 0.25
## 玩家的动画: cast.anim 和基本攻击的 anim 要是其中之一
const PLAYER_FRAMES := "res://assets/sprites/player/player_frames.tres"

const COMMON_KEYS := ["id", "name", "type", "icon", "desc", "attuned_desc", "max_rank", "req_level", "req_sp", "requires", "pos", "class", "granted", "starter_for"]
const ACTIVE_KEYS := ["mp", "special", "cooldown", "cast", "speed", "cast_time", "cast_armor", "sound", "fx", "armor", "camera", "command", "air", "burst", "cancel", "reset", "cancel_from"]
## 判定段的 kind(配置里的写法 -> AttackDef.Kind, 不写是 melee) / 每一种可以写的字段
const HIT_KINDS := ["melee", "shot", "field", "summon"]
## 判定段里近身判定 / 飞行物 / 持续区域都有的字段(kind 算在里面)。area(地上的范围, 任务 64)只有近身判定 / 飞行物能写: 持续区域的范围就是它自己的椭圆;
## visual = 这一段放出去的东西自己的画面(任务 66); back / aerial / dot_crit = 背击 / 浮空的加成(% 能按级写成成对的)和"这一段带的持续伤害会暴击"(任务 78)
const HIT_COMMON_KEYS := ["impact", "finish", "kind", "from", "box", "area", "damage", "knockback", "launch", "down", "hitstop", "stun", "back", "aerial", "dot_crit", "debuff", "ailment", "fx", "visual"]
## 召唤物那一段只有这几个(它拿自己的攻击打, 没有伤害和判定框上的其它数值: 写了报错)
const HIT_SUMMON_KEYS := ["kind", "from", "fx"]
## 近身判定(占着 from ~ to)/ 飞行物 / 持续区域 / 召唤物各自多出来的字段(pull = 持续区域的吸引, 任务 66)
const MELEE_KEYS := ["to", "hook", "poise", "rage", "follow"]
const SHOT_KEYS := ["speed", "range", "pierce"]
const FIELD_KEYS := ["time", "interval", "radius", "reach", "follow", "pull", "pulse_only"]
const SUMMON_KEYS := ["monster", "time", "max", "hp"]
const KIND_KEYS := [MELEE_KEYS, SHOT_KEYS, FIELD_KEYS, SUMMON_KEYS]
## 减益(debuff)里可以写的字段
const DEBUFF_KEYS := ["name", "time", "stats"]
## 持续区域不写 interval / radius 时的值
const DEFAULT_FIELD_INTERVAL := 0.5
const DEFAULT_FIELD_RADIUS := Vector2(219.0, 88.0)
## 基本攻击的一段里可以写的字段(cancel_from 接下一段 / 强制接技能 / 后摇取消共用; 空中攻击只有后摇取消用得上)
const BASIC_KEYS := ["poise", "impact", "shot", "strafe", "magic", "pull", "color", "steady", "cost", "anim", "duration", "from", "to", "box", "area", "damage", "knockback", "launch", "down", "hitstop", "stun", "back", "aerial", "lunge", "cancel_from", "fx", "sound"]
## 基本攻击的段不写 anim 时的动画: 地面的 / 空中的 / 跑攻的
const DEFAULT_AIR_ANIM := "attack_air"
const DEFAULT_DASH_ATTACK_ANIM := "attack_dash"
## basic.dash 里可以写的字段 / 不写时的默认值(见文件头)
const DASH_KEYS := ["speed", "window", "anim", "attack"]
const DEFAULT_DASH_SPEED := 1.5
const DEFAULT_DASH_WINDOW := 0.3
const DEFAULT_DASH_ANIM := "dash"
## 冲刺是双击哪个方向键(动作名): 只有左 / 右
const DASH_ACTIONS := ["move_left", "move_right"]
## 指令里的方向箭头 -> 移动的按键动作(屏幕上的绝对方向)
const DIR_ARROWS := {"←": "move_left", "↑": "move_up", "→": "move_right", "↓": "move_down"}
## 一条指令最多几个方向
const MAX_COMMAND_STEPS := 4
## 指令里相邻两步(最后一个方向到按键也算)最多隔几秒
const DEFAULT_COMMAND_WINDOW := 0.3
## 指令里能当步骤的键(技能栏的 skill_N 也行, 另算): 攻击 / 跳跃 / 重击。重击是任务 66 加的第二个攻击键(手柄的习惯: x 轻攻击、y 重攻击),
## 重击先匹配指令，对上一半时能等一步(见 Player._pending)，无指令时可出职业重击
const COMMAND_KEYS := ["attack", "jump", "heavy_attack"]
## 一条指令一共最多几步(方向一步算一个)
const MAX_COMMAND_SEQUENCE := 6
## 范围分档里每一档可以写的字段
const RANGE_KEYS := ["id", "name", "up_to", "screen"]

static var _skills: Dictionary = {}   ## id -> SkillDef(顺序 = 配置里的顺序)
static var _starter: Dictionary = {}
static var _start_sp := 0
## 人物的基本攻击: 地面连击的每一段(配置里的顺序)和空中攻击; 连击的一段播完之后多久之内还能接着连
class Style:
	var ground: Array[AttackDef] = []
	var air: AttackDef
	var air_chain: Array[AttackDef] = []
	var air_heavy: AttackDef
	var riposte: AttackDef
	var dash: AttackDef
	var heavy: AttackDef
	var finisher: AttackDef
	var charged: AttackDef
	var axe: Axe

## 破韧复用同一来源的连招标记，只有命中该目标才会消耗。
class Axe:
	const MARK := "Guard Break"
	var blow: AttackDef
	var limits: Array[int] = []
	var hold := 0.0
	var reset := 0.0
	var window := 0.0
	var stagger := 0.0
	var finish: Dictionary = {}

static var _impacts: Dictionary[String, Dictionary] = {}
static var _styles: Dictionary[String, Style] = {}
static var _basic_ground: Array[AttackDef] = []
static var _basic_air: AttackDef = null
static var _combo_hold := 0.0
## 后摇取消(任务 68)开不开: 开着 = 普攻 / 技能的动作过了取消点之后按方向就走、双击就跑(见 Player._tick_recovery)
static var _recovery_cancel := true
static var _confirm := {}
static var _aerial := {}
static var _defense := {}
static var _counter := {}
## 冲刺 / 跑攻(basic.dash): 有没有、速度是移速的几倍、双击的两下最多隔几秒、冲刺时循环的动画、跑攻的一段(没有按攻速 / 普攻加成算过)
static var _has_dash := false
static var _dash_speed := DEFAULT_DASH_SPEED
static var _dash_window := DEFAULT_DASH_WINDOW
static var _dash_anim := DEFAULT_DASH_ANIM
static var _basic_dash: AttackDef = null
static var _command_window := DEFAULT_COMMAND_WINDOW
## 用指令放技能回 MP 消耗的百分之几(和 DNF 一样, 指令放的有奖励); 0 = 不回
static var _command_refund := 0.0
## 范围分档(配置里的 ranges), 从小到大: 每一档 {"id", "name"(英文, 翻译键), "up_to"(最远是普通攻击范围的几倍以内), "screen"(全屏的不看距离)}; 空 = 没写
static var _ranges: Array[Dictionary] = []
## 重置技能的花费 {"base", "step", "cap"}(cap 不写 = 不封顶); 空 = 重置不要钱
static var _reset_rule: Dictionary = {}
## 读取时发现的配置错误
static var errors: PackedStringArray = []
## 读的时候不 push_warning(问题照样记进 errors): 测试里对着写坏的道具表读真的配置, 不让日志里出现预期之中的警告
static var quiet := false
static var _loaded := false

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	# 属性加成的键要用到道具的属性表; 召唤物(summon 段)指向怪物表里的那一种; 技能的 class / 特殊能力条的上限指职业表
	ItemDB.ensure_loaded()
	MonsterDB.ensure_loaded()
	JobDB.ensure_loaded()
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		_fail("读不到配置文件 %s" % PATH)
	else:
		var data = JSON.parse_string(f.get_as_text())
		if not (data is Dictionary):
			_fail("%s 不是一个 JSON 对象" % PATH)
		else:
			_parse(data)
	for e in book_errors():
		_fail(e)
	if not quiet:
		for e in errors:
			push_warning("SkillDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_impacts.clear()
	_skills.clear()
	_starter.clear()
	_styles.clear()
	_start_sp = 0
	_reset_rule = {}
	_basic_ground.clear()
	_basic_air = null
	_combo_hold = 0.0
	_recovery_cancel = true
	_aerial = {}
	_defense = {}
	_counter = {}
	_confirm = {}
	_has_dash = false
	_basic_dash = null
	_command_window = DEFAULT_COMMAND_WINDOW
	_command_refund = 0.0
	_ranges.clear()
	errors = PackedStringArray()
	_loaded = false

## 重置技能的花费(格式见文件头): 不写 = 不要钱; 写了要 base(>= 0 的整数), step / cap 可选。写坏了当没写
static func _parse_reset(v) -> void:
	if v == null:
		return
	if not (v is Dictionary):
		_fail("reset 不是一个对象")
		return
	_check_keys(v, ["base", "step", "cap"], "reset")
	if not v.has("base") or not ItemDB.whole_number(v["base"], 0):
		_fail("reset 要有 base(>= 0 的整数): '%s'" % str(v.get("base")))
		return
	_reset_rule = {"base": int(v["base"]), "step": 0, "cap": -1}
	for key in ["step", "cap"]:
		if v.has(key):
			if ItemDB.whole_number(v[key], 0):
				_reset_rule[key] = int(v[key])
			else:
				_fail("reset.%s 要是一个 >= 0 的整数: '%s'" % [key, str(v[key])])

## 道具表里要对着技能表查的几条, 技能表读完之后查(读配置的时候记进 errors; 返回发现的问题, 空 = 没问题)。
## 道具表在依赖的最底下, 读的时候不能反过来问技能表(会转一圈), 所以放在这里:
##   - 技能书(items.json 里消耗品的 effect.learn)要教的技能要在表里
##   - 带增益的药水的 id 不能和技能重名: 它的增益和技能的增益记在同一本账上(Player._buffs, 键是 id), 重名会互相顶掉
static func book_errors() -> PackedStringArray:
	var out: PackedStringArray = []
	for id in ItemDB.ids():
		var def := ItemDB.item(str(id))
		if def == null or def.type != ItemDef.Type.CONSUMABLE:
			continue
		if def.effect.has("learn") and not _skills.has(str(def.effect["learn"])):
			out.append("道具 '%s' 是技能书, 可 skills.json 里没有它要教的技能 '%s'" % [def.id, str(def.effect["learn"])])
		if def.effect.has("buff") and _skills.has(def.id):
			out.append("带增益的药水 '%s' 和一个技能重名: 两边的增益记在同一本账上, 会互相顶掉" % def.id)
	return out

# ---------------------------------------------------------------- 校验用的小工具
## v 是不是一个 >= min_value 的数(min_value 是 -INF 时只要是个数); 不是就记一条错误并返回 0
static func _number(v, where: String, min_value: float) -> float:
	if v is bool or not (v is int or v is float) or not is_finite(float(v)) or float(v) < min_value:
		_fail("%s 要是一个%s数: '%s'" % [where, "" if min_value == -INF else " >= %s 的" % _pretty(min_value), str(v)])
		return 0.0
	return float(v)

static func _pretty(x: float) -> String:
	return str(int(x)) if x == floorf(x) else str(x)

## v 是不是一个 > 0 的数; 不是就记一条错误
static func _positive(v: float, where: String) -> void:
	if v <= 0.0:
		_fail("%s 要 > 0: '%s'" % [where, _pretty(v)])

## v 是不是一个 >= min_value 的整数; 不是就记一条错误并返回 min_value
static func _whole(v, where: String, min_value: int) -> int:
	if ItemDB.whole_number(v, min_value):
		return int(v)
	_fail("%s 要是一个 >= %d 的整数: '%s'" % [where, min_value, str(v)])
	return min_value

## v 是不是 true / false; 别的就记一条错误并返回 false
static func _flag(v, where: String) -> bool:
	if v is bool:
		return v
	_fail("%s 只能是 true / false: '%s'" % [where, str(v)])
	return false

## 一个 value(按等级变化的数值): 数, 或者 [base, step]。strictly = true 时每一级的值都要 > 0, 否则只要 >= min_value。
## 不 strictly 的写坏了(低于下限)报过之后夹回下限: 1 级的值低于下限的抬到下限, 最高级的值低于下限的把每级增量压到刚好够(中间级就都在范围内)——
## 不夹的话伤害 < 0 成了回血、击退 < 0 成了往前拽。strictly 的只报(要 > 0 的没有合适的下限)
static func _scaled(v, where: String, max_rank: int, min_value: float, strictly := false) -> SkillDef.Scaled:
	var s := SkillDef.Scaled.new()
	var two: bool = v is Array and v.size() == 2 and not (v[0] is bool or v[1] is bool) and (v[0] is int or v[0] is float) and (v[1] is int or v[1] is float)
	if two:
		s.base = _number(v[0], "%s 的 1 级的值" % where, -INF)
		s.step = _number(v[1], "%s 的每级增量" % where, -INF)
	elif v is Array:
		_fail("%s 要是一个数, 或者 [1 级的值, 每级加多少]: '%s'" % [where, str(v)])
	else:
		s.base = _number(v, where, -INF)
	# 线性的: 1 级和最高级都在范围内, 中间就都在
	var first := "%s 在 1 级的值" % where
	var last := "%s 在 %d 级的值" % [where, max_rank]
	var top := s.base + s.step * float(max_rank - 1)
	if strictly:
		_positive(s.base, first)
		if max_rank > 1:
			_positive(top, last)
	else:
		_number(s.base, first, min_value)
		if max_rank > 1:
			_number(top, last, min_value)
		if s.base < min_value:
			s.base = min_value
		if max_rank > 1 and top < min_value:
			s.step = (min_value - s.base) / float(max_rank - 1)
	return s

## 判定段的背击 / 浮空的加成(任务 78): 同 _scaled(数, 或者 [1 级的值, 每级加多少]), 但写坏了的(负的 / 不是数: _scaled 已经报了)当没写——加成不当负的用
static func _bonus(v, where: String, max_rank: int) -> SkillDef.Scaled:
	var before := errors.size()
	var s := _scaled(v, where, max_rank, 0.0)
	if errors.size() > before:
		s = SkillDef.Scaled.new()
	return s

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

# ---------------------------------------------------------------- 读取
static func _parse_starter(job: String, d: SkillDef) -> void:
	if JobDB.stage(job) != 1 or not d.open_to(job) or d.type != SkillDef.Type.ATTACK or d.req_level > 1 or d.sp_cost(1) > _start_sp:
		_fail("技能 '%s' 的 starter_for 需要可用此招的基础职业与足够的初始 SP" % d.id)
		return
	if _starter.has(job):
		_fail("职业 '%s' 指定了多次 starter_for" % job)
		return
	for req in d.requires:
		var parent: SkillDef = _skills.get(str(req["id"]))
		if parent == null or not parent.granted or int(req["rank"]) > 1 or not parent.open_to(job):
			_fail("技能 '%s' 不能用于开局，前置尚未学会" % d.id)
			return
	_starter[job] = d.id

## impacts: 普攻和技能的每个伤害段可选一档 impact。frames 按 60 Hz 换算秒，
## 段上显式的 hitstop 仍优先（如持续区域写 0）。kick 为屏幕像素，return_frames 为回弹帧数。
static func _parse_impacts(rows: Variant) -> void:
	_impacts.clear()
	if not rows is Dictionary:
		_fail("impacts 需要对象")
		return
	for id in rows:
		var label := "impacts.%s" % str(id)
		var row = rows[id]
		if id not in ["light", "heavy", "finisher"] or not row is Dictionary:
			_fail(label + " 需要合法档名和对象")
			continue
		var before := errors.size()
		_check_keys(row, ["frames", "flash", "kick", "return_frames", "sound", "fx"], label)
		var frames := _whole(row.get("frames"), label + ".frames", 0)
		var flash := _number(row.get("flash"), label + ".flash", 0)
		var kick := _number(row.get("kick", 0), label + ".kick", 0)
		var decay := _whole(row.get("return_frames", 0), label + ".return_frames", 0)
		var sound = row.get("sound")
		if frames > 15 or flash > 1 or kick > 12 or decay > 30 or (kick > 0 and decay == 0):
			_fail(label + " 的顿帧、闪光或镜头幅度 / 回弹时间越界")
			continue
		if not sound is String or not AudioDB.has_sound(sound):
			_fail(label + " 的 sound 不在音效表中")
			continue
		var fx := FxDB.resolve(row.get("fx"), label + ".fx", _fail)
		if errors.size() == before and not fx.is_empty():
			_impacts[id] = {"id": id, "stop": frames / 60.0, "flash": flash, "kick": kick,
				"decay": decay / 60.0, "sound": sound, "fx": fx}

static func _impact(raw: Dictionary, where: String) -> Dictionary:
	if not raw.has("impact"):
		return {}
	var id = raw.impact
	if not id is String or not _impacts.has(id):
		_fail(where + ".impact 没有对应的命中档")
		return {}
	return _impacts[id]

static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["sp", "skills", "basic", "commands", "reset", "ranges", "impacts"], "配置文件")
	var sp = data.get("sp", {})
	if not (sp is Dictionary):
		_fail("缺少 sp(SP 的规则, 应该是一个对象)")
		sp = {}
	_check_keys(sp, ["start"], "sp")
	_start_sp = _whole(sp.get("start", 0), "sp.start", 0)
	_parse_reset(data.get("reset", null))

	var frames: SpriteFrames = load(PLAYER_FRAMES)
	_parse_commands(data.get("commands", null))
	_parse_impacts(data.get("impacts", {}))
	_parse_basic(data.get("basic", null), frames)
	_parse_ranges(data.get("ranges", null))
	var list = data.get("skills", [])
	if not (list is Array):
		_fail("缺少 skills(技能, 应该是一个数组)")
		list = []
	var starters := {}
	var used_pos := {}
	for v in list:
		if not (v is Dictionary):
			_fail("skills 里的一项不是一个对象: %s" % str(v))
			continue
		var def := _parse_skill(v, frames)
		if def == null:
			continue
		var clash := ""
		for other: SkillDef in _skills.values():
			if other.pos == def.pos and _shown_together(other, def):
				clash = other.id
		if clash != "":
			_fail("技能 '%s': pos %s 和技能 '%s' 挤在同一个格子里(同一个人物看得到它们两个)" % [def.id, str(def.pos), clash])
		_skills[def.id] = def
		if v.has("starter_for"):
			starters[def.id] = str(v["starter_for"])
	_check_links()
	_check_commands()
	_check_ranges()
	_check_special_costs()
	_check_sigil_bursts()
	_check_force()
	_check_summons()
	for id: String in starters:
		_parse_starter(starters[id], _skills[id])
	_check_player_bodies()
	# 整棵树要有一个通用的、1 级、没有前置的技能, 不然新人物(哪个职业都一样)什么都学不了
	var root := false
	for id in _skills:
		var d: SkillDef = _skills[id]
		root = root or (d.requires.is_empty() and d.req_level <= 1 and d.owner_class == "")
	if _skills.is_empty():
		_fail("skills 里一个技能都没有")
	elif not root:
		_fail("至少要有一个通用的(不写 class)、req_level 1、没有前置的技能(不然新人物什么都学不了)")

## 人物的骨架是 Spine 的职业(职业表里的 spine, 见 JobDB.body): 这个人物用得上的动作——地面连击 / 空中攻击 / 跑攻 / 冲刺, 和他学得了的
## 主动技能(攻击 / 增益)的施放动作——都要在骨架里。精灵图的人物是上面拿着 PLAYER_FRAMES 查的, 这里按职业各查各的(任务 53)
static func _check_player_bodies() -> void:
	var wanted: Dictionary = {}
	for step in _basic_ground:
		wanted[step.anim] = true
	if _basic_air != null:
		wanted[_basic_air.anim] = true
	if _has_dash:
		wanted[_dash_anim] = true
		if _basic_dash != null:
			wanted[_basic_dash.anim] = true
	for job in JobDB.classes():
		var body := JobDB.body(job.id)
		if body.is_empty():
			continue
		var mine: Dictionary = wanted.duplicate()
		for d in _skills.values():
			if d.type != SkillDef.Type.PASSIVE and d.type != SkillDef.Type.FORCE and d.open_to(job.id):
				mine[d.anim] = true
		var missing: PackedStringArray = []
		for action in mine:
			if not Art.body_has(body, str(action)):
				missing.append(str(action))
		if not missing.is_empty():
			_fail("职业 '%s' 的 Spine 骨架里没有这些动画(这个职业的人物用得上): %s" % [job.id, ", ".join(missing)])

## 两个技能会不会同时出现在一个人物的技能树里: 有一个是通用的就会; 都写了职业的, 一个的职业在另一个的职业链上才会
## (转职路线不同的两个技能永远不会一起出现, 可以画在同一个格子里)
static func _shown_together(a: SkillDef, b: SkillDef) -> bool:
	return JobDB.owns(a.owner_class, b.owner_class) or JobDB.owns(b.owner_class, a.owner_class)

## 读完一个技能; 没有 id / name、id 重复、type 不对时返回 null(后面的字段没法校验)
static func _parse_skill(raw: Dictionary, frames: SpriteFrames) -> SkillDef:
	var def := SkillDef.new()
	def.id = str(raw.get("id", ""))
	def.display_name = str(raw.get("name", ""))
	var where := "技能 '%s'" % (def.id if def.id != "" else str(raw))
	if def.id == "" or def.display_name == "":
		_fail("%s: 要有 id 和 name" % where)
		return null
	if _skills.has(def.id):
		_fail("%s: id 重复了" % where)
		return null
	var type_index := TYPE_IDS.find(str(raw.get("type", "")))
	if type_index < 0:
		_fail("%s: type 只能是 %s: '%s'" % [where, str(TYPE_IDS), str(raw.get("type"))])
		return null
	def.type = type_index as SkillDef.Type
	var keys := COMMON_KEYS + ACTIVE_KEYS
	match def.type:
		SkillDef.Type.ATTACK:
			keys += ["air_form", "links", "drive", "aim_gain", "heat", "quench", "spend_sigil", "magic", "lunge", "discharge", "weaves", "weave_bonus", "element", "hits", "range"]
		SkillDef.Type.BUFF:
			keys += ["time", "stats", "heal", "shield", "attack_element"]
		SkillDef.Type.PASSIVE:
			keys += ["stats", "shield", "attack_element"]
			# 被动技能放不出来, 指令对它没有意义(别的主动技能字段写在被动上只是不用, 不报)
			if raw.has("command"):
				_fail("%s: 被动技能放不出来, 不能配指令 command" % where)
		SkillDef.Type.FORCE:
			keys += ["skill"]
	_check_keys(raw, keys, where)

	def.desc = str(raw.get("desc", ""))
	def.attuned_desc = str(raw.get("attuned_desc", ""))
	def.icon = str(raw.get("icon", "%s/%s.png" % [ICON_DIR, def.id]))
	if not ResourceLoader.exists(def.icon):
		_fail("%s: 图标不存在: '%s'" % [where, def.icon])
	def.max_rank = _whole(raw.get("max_rank", 1), "%s 的 max_rank" % where, 1)
	if def.type == SkillDef.Type.FORCE and def.max_rank != 1:
		_fail("%s: 强制技能只有 1 级(max_rank 只能是 1): '%s'" % [where, str(raw.get("max_rank"))])
		def.max_rank = 1
	def.req_level = _whole(raw.get("req_level", 1), "%s 的 req_level" % where, 1)
	def.req_sp = _scaled(raw.get("req_sp", 0), "%s 的 req_sp" % where, def.max_rank, 0.0)
	_parse_requires(raw.get("requires", []), def, where)
	_parse_pos(raw.get("pos", [0, 0]), def, where)
	def.owner_class = str(raw.get("class", ""))
	if raw.has("class") and not JobDB.has(def.owner_class):
		_fail("%s: class 要是职业表里的 id: '%s', 当通用技能" % [where, str(raw["class"])])
		def.owner_class = ""
	var granted = raw.get("granted", false)
	if granted is bool:
		def.granted = granted
	else:
		_fail("%s: granted 只能是 true / false: '%s'" % [where, str(granted)])
	if def.granted and def.owner_class == "":
		_fail("%s: 天生具备的技能要写 class(进到哪一档职业的时候学会)" % where)
		def.granted = false
	match def.type:
		SkillDef.Type.ATTACK:
			_parse_active(raw, def, where, frames)
			def.elements = AttackDef.parse_elements(raw.get("element"), where, _fail)
			var before_hits := errors.size()
			_parse_attack(raw, def, where)
			# 空中变招依赖已经解析好的基础判定。基础判定出错时沿用原报错和回退。
			if raw.has("air_form") and errors.size() == before_hits:
				def.air_form = _air_form(raw.air_form, def, where)
			_parse_class_costs(raw, def, where)
			if raw.has("drive"):
				def.drive = _parse_drive(raw.drive, def, where + ".drive")
			if raw.has("weaves") or raw.has("weave_bonus"):
				_parse_weaves(raw, def, where)
			# 后摇取消的取消点(任务 68): 默认是最后一段判定结束的时候
			_parse_cancel_from(raw, def, where, _last_hit_end(def))
			if raw.has("links"):
				if not raw.links is Array or not is_finite(def.cancel_from):
					_fail("%s 的 links 需要可取消的攻击和技能 id 数组" % where)
				else:
					for next: Variant in raw.links:
						if not next is String or next.is_empty() or next in def.links:
							_fail("%s 的 links 里要填不重复的技能 id" % where)
						else:
							def.links.append(next)
			# 范围的档位(任务 66): 先记下, 全部读完再拿判定段量出来的距离核对(_check_ranges)
			def.range_tier = str(raw["range"]) if raw.has("range") else ""
		SkillDef.Type.BUFF:
			_parse_active(raw, def, where, frames)
			_parse_buff(raw, def, where)
			# 增益技能没有判定, 没有默认的取消点: 不写 cancel_from = 后摇不能取消
			_parse_cancel_from(raw, def, where, -1.0)
		SkillDef.Type.PASSIVE:
			_parse_passive(raw, def, where)
		SkillDef.Type.FORCE:
			_parse_force(raw, def, where)
	return def

static func _parse_requires(v, def: SkillDef, where: String) -> void:
	if not (v is Array):
		_fail("%s 的 requires 不是一个数组: '%s'" % [where, str(v)])
		return
	for e in v:
		if not (e is Dictionary):
			_fail("%s 的 requires 里的一项不是一个对象: %s" % [where, str(e)])
			continue
		_check_keys(e, ["id", "rank"], "%s 的 requires 里的一项" % where)
		var rid := str(e.get("id", ""))
		if rid == "":
			_fail("%s 的 requires 里的一项没有 id: %s" % [where, str(e)])
			continue
		def.requires.append({"id": rid, "rank": _whole(e.get("rank", 1), "%s 的 requires 里 %s 的 rank" % [where, rid], 1)})

static func _parse_pos(v, def: SkillDef, where: String) -> void:
	var ok: bool = v is Array and v.size() == 2 and ItemDB.whole_number(v[0], 0) and ItemDB.whole_number(v[1], 0)
	if not ok:
		_fail("%s 的 pos 要是 [列, 行] 两个 >= 0 的整数: '%s'" % [where, str(v)])
		return
	def.pos = Vector2i(int(v[0]), int(v[1]))
	if def.pos.x >= TREE_COLS or def.pos.y >= TREE_ROWS:
		_fail("%s 的 pos %s 超出了技能树窗口(%d 列 x %d 行)" % [where, str(def.pos), TREE_COLS, TREE_ROWS])

## 主动技能共有的: 耗蓝、冷却、施放动作、特效、霸体、指令
static func _parse_active(raw: Dictionary, def: SkillDef, where: String, frames: SpriteFrames) -> void:
	def.mp = _scaled(raw.get("mp", 0), "%s 的 mp" % where, def.max_rank, 0.0)
	def.special = _scaled(raw.get("special", 0), "%s 的 special" % where, def.max_rank, 0.0)
	def.bursts_sigils = _flag(raw.get("burst", false), "%s 的 burst" % where)
	def.cooldown = _number(raw.get("cooldown", 0.0), "%s 的 cooldown" % where, 0.0)
	def.super_armor = _flag(raw.get("armor", false), "%s 的 armor" % where)
	var cast = raw.get("cast", {})
	if not (cast is Dictionary):
		_fail("%s 的 cast 不是一个对象: '%s'" % [where, str(cast)])
		cast = {}
	_check_keys(cast, ["anim", "duration"], "%s 的 cast" % where)
	def.anim = str(cast.get("anim", DEFAULT_ANIM))
	def.duration = _number(cast.get("duration", DEFAULT_DURATION), "%s 的 cast.duration" % where, -INF)
	_positive(def.duration, "%s 的 cast.duration" % where)
	if frames != null and not frames.has_animation(def.anim):
		_fail("%s 的 cast.anim: 人物没有 '%s' 这个动画" % [where, def.anim])
	var fx = raw.get("fx", {})
	if not (fx is Dictionary):
		_fail("%s 的 fx 不是一个对象: '%s'" % [where, str(fx)])
		fx = {}
	# 放技能的音效(任务 44): 不写 = audio.json 里 cast 那一段
	def.sound = AudioDB.parse_sound(raw["sound"], "%s 的 sound" % where, _fail) if raw.has("sound") else {}
	_check_keys(fx, ["color", "size", "cast", "hit"], "%s 的 fx" % where)
	# 特效(任务 44): cast 放技能的时候 / hit 打中了的时候
	var cast_fx: Dictionary = FxDB.resolve(fx["cast"], "%s 的 fx.cast" % where, _fail) if fx.has("cast") else {}
	def.fx_cast = cast_fx
	var hit_fx: Dictionary = FxDB.resolve(fx["hit"], "%s 的 fx.hit" % where, _fail) if fx.has("hit") else {}
	def.fx_hit = hit_fx
	var hex := str(fx.get("color", "#ffffff"))
	if Color.html_is_valid(hex):
		def.fx_color = Color(hex)
	else:
		_fail("%s 的 fx.color 不是 #rrggbb: '%s'" % [where, hex])
	def.fx_size = _number(fx.get("size", 1.0), "%s 的 fx.size" % where, -INF)
	_positive(def.fx_size, "%s 的 fx.size" % where)
	var speed := str(raw.get("speed", SkillDef.SPEED_ATTACK))
	if speed != SkillDef.SPEED_ATTACK and speed != SkillDef.SPEED_CAST:
		_fail("%s 的 speed 只能是 attack(跟攻击速度) / cast(跟施放速度): '%s'" % [where, str(raw.get("speed"))])
		speed = SkillDef.SPEED_ATTACK
	def.speed = speed
	# 镜头的特写(任务 120): 不写 / 写错了 = 没有特写
	def.camera = str(raw["camera"]) if raw.has("camera") and SkillDef.CAMERAS.has(str(raw["camera"])) else ""
	if raw.has("camera") and def.camera == "":
		_fail("%s 的 camera 只能是 %s(必杀技特写: 推近看人物): '%s', 当没写" % [where, str(SkillDef.CAMERAS), str(raw["camera"])])
	# 读条(任务 70): cast_time 读条几秒(不写 / 写坏了 = 没有读条); cast_armor 读条期间霸不霸体, 要和 cast_time 一起写才有意义(不然报错、当没写)
	def.cast_time = 0.0
	if raw.has("cast_time"):
		var t = raw["cast_time"]
		if t is bool or not (t is int or t is float) or not is_finite(float(t)) or float(t) <= 0.0:
			_fail("%s 的 cast_time 要是一个 > 0 的数(读条几秒): '%s'" % [where, str(t)])
		else:
			def.cast_time = float(t)
	if raw.has("cast_armor"):
		if not (raw["cast_armor"] is bool):
			_fail("%s 的 cast_armor 只能是 true / false(读条期间霸不霸体): '%s'" % [where, str(raw["cast_armor"])])
		elif def.cast_time <= 0.0:
			_fail("%s 的 cast_armor 要和 cast_time 一起写(没有读条的技能没有读条期间)" % where)
		else:
			def.cast_armor = 1 if raw["cast_armor"] else 0
	# 空中技能: 写错了按"只能在地面上放"算
	def.air = str(raw.get("air", SkillDef.AIR_NONE))
	if def.air != SkillDef.AIR_NONE and not SkillDef.AIR_MODES.has(def.air):
		_fail("%s 的 air 只能是 cast / hover / land / only(不写 = 只能在地面上放): '%s'" % [where, str(raw.get("air"))])
		def.air = SkillDef.AIR_NONE
	_parse_command(raw.get("command", null), def, where)
	def.free_cancel = _flag(raw.get("cancel", false), "%s 的 cancel" % where)
	def.resets_cooldowns = _flag(raw.get("reset", false), "%s 的 reset" % where)

## 强制技能: 强制哪个技能。它自己放不出来, 所以不能配指令。
## 指向的技能存不存在、是不是主动技能、有没有写进前置, 等全部读完再看(_check_force)
static func _parse_force(raw: Dictionary, def: SkillDef, where: String) -> void:
	def.force_skill = str(raw.get("skill", ""))
	if def.force_skill == "":
		_fail("%s: 强制技能要有 skill(被强制的技能的 id)" % where)
	if raw.has("command"):
		_fail("%s: 强制技能自己放不出来, 不能配指令 command" % where)

# ---------------------------------------------------------------- 指令 / 基本攻击
## 指令的规则(commands 段, 可以不写): window = 相邻两步最多隔几秒, refund = 用指令放技能回 MP 消耗的百分之几(见文件头)
static func _parse_commands(v) -> void:
	_command_window = DEFAULT_COMMAND_WINDOW
	if v == null:
		return
	if not (v is Dictionary):
		_fail("commands 不是一个对象: '%s'" % str(v))
		return
	_check_keys(v, ["window", "refund"], "commands")
	_command_window = _number(v.get("window", DEFAULT_COMMAND_WINDOW), "commands.window", 0.0)
	_positive(_command_window, "commands.window")
	if _command_window <= 0.0:
		_command_window = DEFAULT_COMMAND_WINDOW
	_command_refund = _number(v.get("refund", 0.0), "commands.refund", 0.0)

## 这个键能不能当指令的一步: 攻击 / 跳跃 / 重击 / 技能栏的键, 而且输入映射里要有这个动作
static func _is_command_key(key: String) -> bool:
	if COMMAND_KEYS.has(key):
		return InputMap.has_action(key)
	if key.begins_with("skill_") and key.substr(6).is_valid_int() and int(key.substr(6)) >= 1 and int(key.substr(6)) <= SkillBook.SLOT_COUNT:
		return InputMap.has_action(key)
	return false

## 一个步骤是不是方向(指令里的箭头)
static func _is_command_dir(step: String) -> bool:
	return DIR_ARROWS.values().has(step)

## 技能的指令 "↓→+attack" / "attack+attack+heavy_attack" / "heavy_attack": 拆成一串步骤记在 def 上(command_steps), 最后一键和它前面那一串方向
## 另记在 command_key / command_dirs。写错了(空的步骤、不认识的箭头 / 按键、最后一步不是键、太长)就不给这个技能指令, 错误已经记下了
static func _parse_command(v, def: SkillDef, where: String) -> void:
	if v == null:
		return
	var label := "%s 的 command" % where
	if not (v is String):
		_fail("%s 不是一个字符串: '%s'" % [label, str(v)])
		return
	def.command = v
	var steps := PackedStringArray()
	var broken := false
	for part in String(v).split("+"):
		if part.is_empty():
			_fail("%s 至少要有一个方向: '%s'(用 + 隔开的每一步不能是空的)" % [label, v])
			broken = true
			break
		var arrows := true
		for c in part:
			if not DIR_ARROWS.has(c):
				arrows = false
				break
		if arrows:
			if part.length() > MAX_COMMAND_STEPS:
				_fail("%s 的方向最多 %d 个: '%s'" % [label, MAX_COMMAND_STEPS, v])
				broken = true
				break
			for c in part:
				steps.append(DIR_ARROWS[c])
		elif _is_command_key(part):
			steps.append(part)
		else:
			if part.contains("←") or part.contains("↑") or part.contains("→") or part.contains("↓"):
				_fail("%s 要写成 方向+按键, 比如 \"↓→+attack\": '%s'" % [label, v])
			else:
				_fail("%s 的方向只能是 ← ↑ → ↓, 按键只能是 %s / skill_1 ~ skill_%d(输入映射里要有这个动作): '%s'" % [label, str(COMMAND_KEYS), SkillBook.SLOT_COUNT, v])
			broken = true
			break
	if broken or steps.is_empty():
		_drop_command(def)
		return
	var key := steps[steps.size() - 1]
	if _is_command_dir(key):
		_fail("%s 的最后一步要是按键(%s / skill_1 ~ skill_%d): '%s'" % [label, str(COMMAND_KEYS), SkillBook.SLOT_COUNT, v])
		return   # 步骤没记上去(command_key 还是空的): 这条指令等于没有
	if steps.size() > MAX_COMMAND_SEQUENCE:
		_fail("%s 一共最多 %d 步: '%s'" % [label, MAX_COMMAND_SEQUENCE, v])
		_drop_command(def)
		return
	def.command_steps = steps
	def.command_key = key
	var dirs := PackedStringArray()
	for i in range(steps.size() - 2, -1, -1):
		if not _is_command_dir(steps[i]):
			break
		dirs.append(steps[i])
	dirs.reverse()
	def.command_dirs = dirs
	# →→+attack 在地面上是跑攻(和 DNF 一样, 冲刺中按攻击键不看指令): 这样配的指令永远轮不到, 读了就报
	if key == "attack" and dirs.size() >= 2 and dirs[-1] == dirs[-2] and DASH_ACTIONS.has(dirs[-1]):
		_fail("%s: 最后两下是同一个左 / 右方向的时候攻击键是跑攻(和 DNF 一样), 这条指令在地面上永远放不出来: '%s'" % [label, v])
		_drop_command(def)

## 指令写坏了: 这个技能当没有指令
static func _drop_command(def: SkillDef) -> void:
	def.command = ""
	def.command_steps = PackedStringArray()
	def.command_dirs = PackedStringArray()
	def.command_key = ""

## 读完之后: 同一条指令(拆开之后一模一样的步骤)不能配给两个技能(按下按键的时候不知道该放哪个)
static func _check_commands() -> void:
	var seen := {}
	for id in _skills:
		var def: SkillDef = _skills[id]
		if not def.has_command():
			continue
		var steps := " + ".join(def.command_steps)
		if seen.has(steps):
			_fail("技能 '%s' 的指令 '%s' 和技能 '%s' 的重复了" % [id, def.command, seen[steps]])
		else:
			seen[steps] = id

# ---------------------------------------------------------------- 范围的分档
## 范围的分档(ranges 段, 可以不写; 任务 66): 从小到大, 每档 {id, name, up_to} 或者 {id, name, "screen": true}。写坏了的那一档不收
static func _parse_ranges(v) -> void:
	_ranges.clear()
	if v == null:
		return
	if not (v is Array):
		_fail("ranges 不是一个数组(范围的分档, 从小到大): '%s'" % str(v))
		return
	for item in v:
		if not (item is Dictionary):
			_fail("ranges 里的一项不是一个对象: %s" % str(item))
			continue
		_check_keys(item, RANGE_KEYS, "ranges 里的一项")
		var tier := {"id": str(item.get("id", "")), "name": str(item.get("name", "")), "up_to": 0.0, "screen": false}
		if tier.id == "" or tier.name == "":
			_fail("ranges 里的一档要有 id 和 name: %s" % str(item))
			continue
		var screen = item.get("screen", false)
		if not (screen is bool):
			_fail("ranges 里 '%s' 的 screen 只能是 true / false(全屏的那一档): '%s'" % [tier.id, str(screen)])
			continue
		elif screen:
			tier.screen = true
		else:
			tier.up_to = _number(item.get("up_to", 0.0), "ranges 里 '%s' 的 up_to" % tier.id, 0.0)
			if tier.up_to <= 0.0:
				_fail("ranges 里 '%s' 的 up_to 要是 > 0 的数(最远是普通攻击范围的几倍以内), 要不就写 \"screen\": true" % tier.id)
				continue
		for other in _ranges:
			if other.id == tier.id:
				_fail("ranges 里的 id '%s' 重复了" % tier.id)
			elif not tier.screen and not other.screen and float(other.up_to) >= float(tier.up_to):
				_fail("ranges 要从小到大: '%s' 的 up_to(%s) 不比 '%s' 的(%s)大" % [tier.id, _pretty(float(tier.up_to)), other.id, _pretty(float(other.up_to))])
		_ranges.append(tier)

## 普通攻击的范围(像素): 地面连击第一段的判定横向伸到脚底前面多远(写了地上的范围 area 按它算)
static func basic_reach() -> float:
	ensure_loaded()
	return _basic_reach()

## 同上, 给读配置的时候用: 那时还没读完, 不能走 ensure_loaded(会在读到一半时把配置重读一遍)
static func _basic_reach() -> float:
	if _basic_ground.is_empty():
		return 0.0
	return hit_reach(_basic_ground[0].kind, _basic_ground[0].ground_area(), 0.0)

## 一个判定段最远伸到出招的人前面多远(像素): 近身判定 / 飞行物按地上的范围横向靠前的那一头(飞行物再加上射程),
## 持续区域 = 中心在前面多远(travel)+ 横向半径; 召唤物和没有判定的段是 0
static func hit_reach(kind: AttackDef.Kind, ground: HitArea, travel := 0.0) -> float:
	if kind == AttackDef.Kind.SUMMON:
		return 0.0
	if kind == AttackDef.Kind.FIELD:
		return travel + ground.size.x
	return travel + maxf(ground.x_span(1).y, 0.0)

## 配置里一个判定段在地上的范围: 写了 area 用它; 没写的按 AttackDef.ground_area 的规矩现拼(近身判定 / 飞行物 = 照 box 的矩形, 持续区域 = 它的椭圆)
static func _hit_ground(hit: Dictionary) -> HitArea:
	if hit.has("area"):
		return hit["area"]
	if hit["kind"] == AttackDef.Kind.FIELD:
		var r: Vector2 = hit["radius"]
		return HitArea.ellipse(0.0, 0.0, r.x, r.y)
	var box: Rect2 = hit["box"]
	var depth := CharacterDB.hit_depth()
	return HitArea.rect(box.position.x, -depth * 0.5, box.size.x, depth)

## 一个主动攻击技能最远打得到前面多远(像素): 它的判定段里最远的那个(飞行物 = 射程 + 判定伸到前面的那一段, 持续区域 = reach + 横向半径)
static func skill_reach(def: SkillDef) -> float:
	ensure_loaded()
	return _skill_reach(def)

## 同上, 读配置的时候用(不走 ensure_loaded, 见 _basic_reach)
static func _skill_reach(def: SkillDef) -> float:
	var most := 0.0
	for hit in def.hits:
		var kind: AttackDef.Kind = hit["kind"]
		if kind == AttackDef.Kind.SUMMON:
			continue   # 召唤物拿自己的攻击打, 这一段不算这个技能够得着多远(同 value_lines / knockdown_text); 它也没有 box / area 可量
		var travel := float(hit["range"]) if kind == AttackDef.Kind.SHOT else (float(hit["reach"]) if kind == AttackDef.Kind.FIELD else 0.0)
		most = maxf(most, hit_reach(kind, _hit_ground(hit), travel))
	return most

## 一个距离(出招的人前面多远, 像素)落在哪一档(范围的分档里 id 的一档); 哪档都不是(比分档里最大的还远、又没写全屏那档)返回 ""
static func range_tier_of(reach: float) -> String:
	ensure_loaded()
	return _range_tier_of(reach)

## 同上, 读配置的时候用(不走 ensure_loaded, 见 _basic_reach)
static func _range_tier_of(reach: float) -> String:
	var unit := _basic_reach()
	if unit <= 0.0:
		return ""
	for tier in _ranges:
		if tier.screen:
			continue
		if reach <= float(tier.up_to) * unit:
			return str(tier.id)
	return ""

## 读完之后: 技能写了范围的档位(range)的, 拿它的判定段量出来的最远距离核对——对不上(没写分档 / 不认识的档 / 和量的不是一档)报错, 这个技能当没写。
## 全屏的那档(screen)不看距离。这样"小范围 = 普通攻击的范围"是量出来的, 不是写着的(任务 66)
static func _check_ranges() -> void:
	for id in _skills:
		var def: SkillDef = _skills[id]
		if def.range_tier == "":
			continue
		var tier := {}
		for t in _ranges:
			if str(t.id) == def.range_tier:
				tier = t
		var reason := ""
		if _ranges.is_empty():
			reason = "配置里没有写 ranges(范围的分档)"
		elif tier.is_empty():
			reason = "不是 ranges 里的一档(可以用的是 %s)" % str(_range_ids())
		elif not bool(tier.screen):
			var reach := _skill_reach(def)
			var measured := _range_tier_of(reach)
			if measured != def.range_tier:
				reason = "判定段量出来是 %s(最远 %d 像素 = 普通攻击范围的 %.1f 倍)" % [("'%s'" % measured) if measured != "" else "哪一档都不是", roundi(reach),
					reach / _basic_reach()]
		if reason != "":
			_fail("技能 '%s' 的 range '%s' %s, 当没写" % [id, def.range_tier, reason])
			def.range_tier = ""

static func _range_ids() -> Array:
	var ids: Array = []
	for tier in _ranges:
		ids.append(str(tier.id))
	return ids

## 范围分档里每一档的 id(从小到大; 配置里没写是空的)
static func range_tiers() -> Array:
	ensure_loaded()
	return _range_ids()

## 一档的名字(英文原文, 没有这一档 / 没写分档是 "")
static func range_name(tier_id: String) -> String:
	ensure_loaded()
	for tier in _ranges:
		if str(tier.id) == tier_id:
			return str(tier.name)
	return ""

## 人物的基本攻击: 地面连击(至少一段)和空中攻击(一段)。缺了 / 写坏了的换成能用的(AttackDef 的默认值), 游戏还能跑
static func _parse_basic(v, frames: SpriteFrames) -> void:
	_basic_ground.clear()
	if not (v is Dictionary):
		_fail("缺少 basic(人物的基本攻击, 应该是一个对象)")
		_basic_ground.append(_default_step(DEFAULT_ANIM))
		_basic_air = _default_step(DEFAULT_AIR_ANIM)
		_parse_dash(null, frames)
		return
	_check_keys(v, ["combo_hold", "ground", "air", "dash", "recovery_cancel", "styles", "confirm", "aerial", "defense", "counter"], "basic")
	_combo_hold = _number(v.get("combo_hold", 0.0), "basic.combo_hold", 0.0)
	if _combo_hold < 0.0:
		_combo_hold = 0.0
	# 后摇取消的开关(任务 68): 不写是开着的
	var flag = v.get("recovery_cancel", true)
	if flag is bool:
		_recovery_cancel = flag
	else:
		_fail("basic.recovery_cancel 只能是 true / false: '%s'" % str(flag))
	if v.has("counter"):
		_parse_counter(v.counter)
	if v.has("defense"):
		_parse_defense(v.defense)
	if v.has("aerial"):
		_parse_aerial(v.aerial)
	if v.has("confirm"):
		_parse_confirm(v.confirm)
	var ground = v.get("ground", [])
	if not (ground is Array):
		_fail("basic.ground 不是一个数组: '%s'" % str(ground))
		ground = []
	if (ground as Array).is_empty():
		_fail("basic.ground 里一段都没有(地面连击至少要有一段)")
	for i in (ground as Array).size():
		var where := "basic.ground[%d]" % i
		if ground[i] is Dictionary:
			_basic_ground.append(_parse_step(ground[i], where, DEFAULT_ANIM, frames))
		else:
			_fail("%s 不是一个对象: %s" % [where, str(ground[i])])
	if _basic_ground.is_empty():
		_basic_ground.append(_default_step(DEFAULT_ANIM))
	var air = v.get("air", null)
	if air is Dictionary:
		_basic_air = _parse_step(air, "basic.air", DEFAULT_AIR_ANIM, frames)
	else:
		if air == null:
			_fail("缺少 basic.air(空中攻击, 应该是一个对象)")
		else:
			_fail("basic.air 不是一个对象: '%s'" % str(air))
		_basic_air = _default_step(DEFAULT_AIR_ANIM)
	_parse_dash(v.get("dash", null), frames)
	_parse_styles(v.get("styles", {}), frames)

## 数值项均为必填正数。只有键和上限都匹配才采用整段规则。
static func _bounded_numbers(raw: Variant, limits: Dictionary, where: String) -> Dictionary:
	if not raw is Dictionary or raw.size() != limits.size() or not raw.has_all(limits.keys()):
		_fail(where + " 参数缺项或出现未知字段")
		return {}
	for key: String in limits:
		var value: Variant = raw[key]
		if not (value is float or value is int) or not is_finite(value) or value <= 0 or value > limits[key]:
			_fail(where + "." + key + " 须为范围内的正数")
			return {}
	return raw.duplicate()

static func _parse_counter(raw: Variant) -> void:
	_counter = _bounded_numbers(raw,{
		"precise":0.35,"flinch":0.5,"stagger":0.8,"normal":60,"bonus":100,"brief":2.5,"window":3,
		"pause":0.15,"will":40,"extend":2,"recover":3,"aim":50,"cool":70,"vent":3,
		"return_damage":120,"return_speed":3000,"return_range":2000,
	},"basic.counter")
	var r := _counter
	if not r.is_empty() and (r.bonus < r.normal or r.window < r.brief or r.stagger < r.flinch \
			or r.normal != floorf(r.normal) or r.bonus != floorf(r.bonus) or r.return_damage != floorf(r.return_damage)):
		_fail("basic.counter 精准收益不得低于普通收益，伤害和百分比需要整数")
		_counter = {}

static func counter_rules() -> Dictionary:
	ensure_loaded()
	return _counter

static func _parse_defense(raw: Variant) -> void:
	_defense = _bounded_numbers(raw, {
		"guard":1.5, "parry":0.3, "chip":1.0, "step":0.5, "evade":0.35, "perfect":0.25,
		"speed":1800, "cooldown":4, "reply":1.5, "pause":0.18, "buffer":0.3, "tech":0.4,
		"roll":0.6, "stand":10, "will":50, "extend":3, "recover":3, "aim":60, "cool":80, "vent":3,
	}, "basic.defense")
	var d := _defense
	if not d.is_empty() and (d.parry > d.guard or d.perfect > d.evade or d.evade > d.step \
			or d.cooldown < maxf(d.guard, d.step) or d.stand < d.roll):
		_fail("basic.defense 精准窗口不得长于防御，冷却不得短于动作")
		_defense = {}

static func defense_rules() -> Dictionary:
	ensure_loaded()
	return _defense

## 追身按世界坐标移动，持续时间、预输入单位秒，速度与补挑速度为像素每秒，其余为像素。
static func _parse_aerial(raw: Variant) -> void:
	_aerial = _bounded_numbers(raw, {"buffer":0.3, "boost":800, "reach":900, "depth":135, "speed":3400, "stop":260, "duration":0.45}, "basic.aerial")
	if not _aerial.is_empty() and _aerial.stop >= _aerial.reach:
		_fail("basic.aerial.stop 需要小于追身距离")
		_aerial = {}

static func aerial() -> Dictionary:
	ensure_loaded()
	return _aerial

static func _air_form(raw: Variant, def: SkillDef, where: String) -> Dictionary:
	if not raw is Dictionary or def.air != SkillDef.AIR_HOVER or def.hits.size() != 1:
		_fail(where + ".air_form 只支持单段滞空攻击")
		return {}
	var path := where + ".air_form"
	var hit := def.hits[0]
	if hit.kind == AttackDef.Kind.MELEE and hit.hook:
		return _bounded_numbers(raw, {"reach_down":300, "lift":1400}, path)
	if hit.kind == AttackDef.Kind.SHOT:
		if raw.has("fan"):
			return _bounded_numbers(raw, {"slope":1.5, "fan":0.5}, path)
		if raw.has("recoil"):
			return _bounded_numbers(raw, {"slope":1.5, "recoil":720, "slam":1.5}, path)
		if raw.has("pierce") and ItemDB.whole_number(raw.pierce, 2):
			return _bounded_numbers(raw, {"slope":1.5, "pierce":10}, path)
	_fail(path + " 需要上钩、扇射、反冲或贯穿参数")
	return {}

static func _parse_styles(rows: Variant, frames: SpriteFrames) -> void:
	_styles.clear()
	if not rows is Dictionary:
		_fail("basic.styles 必须按基础职业配置")
		return
	for id: String in rows:
		var where := "basic.styles." + id
		if JobDB.stage(id) != 1 or not rows[id] is Dictionary:
			_fail(where + " 需要基础职业和招式表")
			continue
		var before := errors.size()
		var raw: Dictionary = rows[id]
		_check_keys(raw, ["ground", "air", "dash", "heavy", "air_heavy", "finisher", "charged", "axe", "air_chain", "riposte"], where)
		var kit := Style.new()
		var ground: Variant = raw.get("ground")
		if not ground is Array or ground.is_empty():
			_fail(where + ".ground 需要至少一段")
			continue
		for i in ground.size():
			if ground[i] is Dictionary:
				kit.ground.append(_parse_step(ground[i], "%s.ground[%d]" % [where, i], DEFAULT_ANIM, frames))
			else:
				_fail(where + ".ground 需要招式对象")
		for slot: String in ["air", "dash", "heavy", "air_heavy", "finisher", "charged"]:
			var heavy := slot not in ["air", "dash"]
			if heavy and not raw.has(slot):
				continue
			var path := where + "." + slot
			if not raw.get(slot) is Dictionary:
				_fail(path + " 需要招式对象")
				continue
			var anim := DEFAULT_DASH_ATTACK_ANIM if slot == "dash" else DEFAULT_ANIM
			if slot in ["air", "air_heavy"]:
				anim = DEFAULT_AIR_ANIM
			var move := _parse_step(raw[slot], path, anim, frames)
			move.heavy = heavy
			if slot == "air_heavy":
				if move.kind != AttackDef.Kind.MELEE or move.active_from != 0.0:
					_fail(path + " 需要落地立即出手的近战判定（from = 0）")
				move.land = true
				move.plunge = true
			kit.set(slot, move)
		if raw.has("riposte"):
			if raw.riposte is Dictionary:
				kit.riposte = _parse_step(raw.riposte, where + ".riposte", DEFAULT_ANIM, frames)
				kit.riposte.riposte = true
			else:
				_fail(where + ".riposte 需要一段反击")
		if raw.has("air_chain"):
			if not raw.air_chain is Array or raw.air_chain.size() != 2:
				_fail(where + ".air_chain 需要第二、三击")
			else:
				for step: Variant in raw.air_chain:
					if step is Dictionary:
						kit.air_chain.append(_parse_step(step, where + ".air_chain", DEFAULT_AIR_ANIM, frames))
					else:
						_fail(where + ".air_chain 的每一段须为招式对象")
		if kit.finisher != null and (kit.heavy == null or kit.ground.size() < 2):
			_fail(where + ".finisher 需要第二段与重击")
		if kit.charged != null:
			var bar := JobDB.special(id)
			if kit.heavy == null or kit.charged.active_from <= kit.heavy.active_from or kit.charged.charge_cost <= 0 or bar == null or kit.charged.charge_cost > bar.max:
				_fail(where + ".charged 需要更晚出手且消耗在能力条范围内")
		if raw.has("axe"):
			kit.axe = _parse_axe(raw.axe, kit, where + ".axe", frames)
		if errors.size() == before:
			_styles[id] = kit

static func _parse_axe(v: Variant, kit: Style, where: String, frames: SpriteFrames) -> Axe:
	if not v is Dictionary or not v.get("blow") is Dictionary or kit.heavy == null or kit.charged != null:
		_fail(where + " 需要 heavy 和 blow，不能与 charged 共用重击键")
		return null
	var before := errors.size()
	_check_keys(v, ["blow", "limits", "hold", "reset", "window", "stagger", "bonus", "fx", "impact"], where)
	var axe := Axe.new()
	axe.blow = _parse_step(v.blow, where + ".blow", DEFAULT_ANIM, frames)
	axe.blow.heavy = true
	if axe.blow.kind != AttackDef.Kind.MELEE or kit.heavy.kind != AttackDef.Kind.MELEE or axe.blow.active_from <= kit.heavy.active_from or axe.blow.poise <= 0:
		_fail(where + ".blow 必须是能削韧、晚于普通重击的近战")
	if not v.get("limits") is Array or v.limits.size() != 3:
		_fail(where + ".limits 需要普通、精英、首领三档")
		return null
	for value in v.limits:
		var count := _whole(value, where + ".limits", 1)
		if count > 24:
			_fail(where + ".limits 每档最多 24 格")
		axe.limits.append(count)
	for k: String in ["hold", "reset", "window", "stagger"]:
		var time := _number(v.get(k), where + "." + k, 0.0)
		_positive(time, where + "." + k)
		axe.set(k, time)
	var fx := FxDB.resolve(v.get("fx"), where + ".fx", _fail)
	var impact := _impact(v, where)
	if fx.is_empty() or impact.is_empty():
		_fail(where + " 需要处决的 fx 和 impact")
	axe.finish = {"name": "Execution", "mark": Axe.MARK, "bonus": _whole(v.get("bonus"), where + ".bonus", 1),
		"gain": 0, "gauge": "", "fx": fx, "impact": impact}
	return axe if errors.size() == before else null

static func _parse_class_costs(raw: Dictionary, def: SkillDef, where: String) -> void:
	if raw.has("aim_gain"):
		var before := errors.size()
		var value := _whole(raw.aim_gain, where + ".aim_gain", 1)
		var gauge := JobDB.special(def.owner_class)
		var basic_gain: bool = gauge != null and gauge.gain.get("basic", 0) > 0
		if not basic_gain or gauge.overheat != null or gauge.bloodthirst != null or value > gauge.max \
				or def.hits.size() != 1 or def.hits[0].kind not in [AttackDef.Kind.MELEE, AttackDef.Kind.SHOT]:
			_fail(where + ".aim_gain 需要凝神条和单段近战或飞行物")
		elif errors.size() == before:
			def.aim_gain = value
	if raw.has("heat") or raw.has("quench"):
		var gauge := JobDB.special(def.owner_class)
		var before := errors.size()
		var vent := _flag(raw.get("quench", false), where + ".quench")
		var amount := _whole(raw.heat, where + ".heat", 0) if raw.has("heat") else -1
		if gauge == null or gauge.overheat == null or def.discharge or amount > gauge.max or (vent and (raw.has("heat") or def.costs_special() or def.cast_time > 0.0)):
			_fail(where + ".heat / quench 需要温度条，不能与泄压重炮冲突，退热技能不能升温、耗温或读条")
		elif errors.size() == before:
			def.heat = amount
			def.quench = vent
	if _flag(raw.get("spend_sigil", false), where + ".spend_sigil"):
		if JobDB.sigils(def.owner_class) == null or def.bursts_sigils or not def.elements.is_empty() or not def.magic:
			_fail(where + ".spend_sigil 需要纹章职业的无固定属性魔法攻击，不能同时消耗所有纹章")
		else:
			def.spend_sigil = true

static func _parse_drive(raw: Variant, def: SkillDef, where: String) -> Dictionary:
	if not raw is Dictionary or raw.is_empty() or def.hits.is_empty() or def.hits.back().kind != AttackDef.Kind.MELEE:
		_fail(where + " 需要非空对象且末段必须是近战")
		return {}
	var before := errors.size()
	_check_keys(raw, ["will", "extend", "recover", "reserve"], where)
	if raw.has("extend") and raw.has("reserve"):
		_fail(where + " 渴战中只能选延时或抵消虚弱")
	var values := {}
	for key: String in raw:
		var amount := _number(raw[key], where + "." + key, 0.0)
		_positive(amount, where + "." + key)
		values[key] = amount
	return values if errors.size() == before else {}

static func _parse_rage(v: Variant, where: String) -> Dictionary:
	if not v is Dictionary:
		_fail(where + " 需要近战强化对象")
		return {}
	var before := errors.size()
	_check_keys(v, ["area", "poise", "hook", "knockback", "fx"], where)
	var area := HitArea.parse(v.get("area"), where + ".area", _fail)
	var fx := FxDB.resolve(v.get("fx"), where + ".fx", _fail)
	if area == null or fx.is_empty():
		_fail(where + " 需要强化后的范围和特效")
	var out := {"area": area, "fx": fx, "poise": _whole(v.get("poise"), where + ".poise", 1)}
	if v.has("hook"):
		out.hook = _flag(v.hook, where + ".hook")
	if v.has("knockback"):
		out.knockback = _non_negative(v.knockback, where + ".knockback", 0.0)
	return out if errors.size() == before else {}

static func style(id: String) -> Style:
	ensure_loaded()
	var jobs := JobDB.line(id)
	return _styles.get(jobs[0].id) if not jobs.is_empty() else null

## 冲刺 / 跑攻(basic.dash, 可以不写 = 人物不会冲刺): 不写、或者不是一个对象时没有冲刺;
## 写了就是个开关, 里面写坏的值换成能用的(跑攻的动作缺了 / 写坏了用 AttackDef 的默认值), 游戏还能跑
static func _parse_dash(v, frames: SpriteFrames) -> void:
	_has_dash = false
	_basic_dash = null
	_dash_speed = DEFAULT_DASH_SPEED
	_dash_window = DEFAULT_DASH_WINDOW
	_dash_anim = DEFAULT_DASH_ANIM
	if v == null:
		return
	if not (v is Dictionary):
		_fail("basic.dash 不是一个对象: '%s'" % str(v))
		return
	_check_keys(v, DASH_KEYS, "basic.dash")
	_has_dash = true
	_dash_speed = _number(v.get("speed", DEFAULT_DASH_SPEED), "basic.dash 的 speed", -INF)
	_positive(_dash_speed, "basic.dash 的 speed")
	if _dash_speed <= 0.0:
		_dash_speed = DEFAULT_DASH_SPEED
	_dash_window = _number(v.get("window", DEFAULT_DASH_WINDOW), "basic.dash 的 window", -INF)
	_positive(_dash_window, "basic.dash 的 window")
	if _dash_window <= 0.0:
		_dash_window = DEFAULT_DASH_WINDOW
	_dash_anim = str(v.get("anim", DEFAULT_DASH_ANIM))
	if frames != null and not frames.has_animation(_dash_anim):
		_fail("basic.dash 的 anim: 人物没有 '%s' 这个动画" % _dash_anim)
	var attack = v.get("attack", null)
	if attack is Dictionary:
		_basic_dash = _parse_step(attack, "basic.dash 的 attack", DEFAULT_DASH_ATTACK_ANIM, frames)
	elif attack != null:
		_fail("basic.dash 的 attack 不是一个对象: '%s'" % str(attack))
	else:
		# 没写: AttackDef 的默认值(和写了一个空对象一样, cancel_from 跟着判定窗口的结束)
		_basic_dash = _parse_step({}, "basic.dash 的 attack", DEFAULT_DASH_ATTACK_ANIM, frames)

## 一段基本攻击(地面连击的一段 / 空中攻击 / 跑攻)。默认值都取 AttackDef 自己的, 不在这里另抄一份。
## cancel_from = 取消点, 不写 = to(判定窗口关了的时刻): 地面的段 / 跑攻到了它才能接下一段 / 强制接技能, 三种都是后摇能用移动取消的最早时刻(任务 68)。
## 写坏了的值换成能用的: 判定窗口空了就只播动作、不出判定
static func _parse_step(raw: Dictionary, where: String, default_anim: String, frames: SpriteFrames) -> AttackDef:
	_check_keys(raw, BASIC_KEYS, where)
	var a := AttackDef.new()
	a.anim = str(raw.get("anim", default_anim))
	if frames != null and not frames.has_animation(a.anim):
		_fail("%s 的 anim: 人物没有 '%s' 这个动画" % [where, a.anim])
	a.duration = _number(raw.get("duration", a.duration), "%s 的 duration" % where, -INF)
	_positive(a.duration, "%s 的 duration" % where)
	if a.duration <= 0.0:
		a.duration = DEFAULT_DURATION
	a.active_from = _number(raw.get("from", a.active_from), "%s 的 from" % where, 0.0)
	a.active_to = _number(raw.get("to", a.active_to), "%s 的 to" % where, 0.0)
	if a.active_to <= a.active_from:
		_fail("%s: to 要大于 from(判定的起止时间)" % where)
		a.active_to = a.active_from
	elif a.active_to > a.duration:
		# 动作播完攻击就结束了, 判定不能比动作还长
		_fail("%s: to(%.2f) 超过了动作的时长 duration(%.2f)" % [where, a.active_to, a.duration])
		a.active_to = a.duration
	var b = raw.get("box", null)
	# box 不写就用 AttackDef 默认的那个(配置整段缺了的时候也靠它兜底)
	var box_ok: bool = b == null or (b is Array and b.size() == 4)
	if box_ok and b != null:
		for k in 4:
			box_ok = box_ok and not (b[k] is bool) and (b[k] is int or b[k] is float) and is_finite(float(b[k]))
	if not box_ok:
		_fail("%s 的 box 要是 [向前距离, 离地高度, 向前长度, 高度] 四个数: '%s'" % [where, str(b)])
	elif b != null and (float(b[2]) <= 0.0 or float(b[3]) <= 0.0):
		_fail("%s 的 box: 向前长度和高度要 > 0: %s" % [where, str(b)])
	elif b != null:
		a.box = Rect2(float(b[0]), float(b[1]), float(b[2]), float(b[3]))
	a.area = HitArea.parse(raw.get("area", null), "%s 的 area" % where, _fail)
	a.damage = roundi(_non_negative(raw.get("damage", a.damage), "%s 的 damage" % where, float(a.damage)))
	a.poise = _whole(raw.get("poise", 0), where + ".poise", 0)
	a.impact = _impact(raw, where)
	a.hitstop = a.impact.get("stop", a.hitstop)
	for key in ["knockback", "launch", "down", "hitstop", "stun", "lunge", "back", "aerial"]:
		a.set(key, _non_negative(raw.get(key, a.get(key)), "%s 的 %s" % [where, key], float(a.get(key))))
	if raw.has("fx"):
		a.fx = FxDB.resolve(raw["fx"], "%s 的 fx" % where, _fail)
	if raw.has("sound"):
		a.sound = AudioDB.parse_sound(raw["sound"], "%s 的 sound" % where, _fail)
	a.magic = _flag(raw.get("magic", false), where + ".magic")
	a.hook = _flag(raw.get("pull", false), where + ".pull")
	a.strafe = _number(raw.get("strafe", 0), where + ".strafe", 0)
	if a.strafe > 1.0:
		_fail(where + ".strafe 超过 1")
		a.strafe = 0.0
	if raw.has("color"):
		if raw.color is String and raw.color.is_valid_html_color():
			a.fx_color = Color(raw.color)
		else:
			_fail(where + ".color 需要颜色")
	if raw.has("shot"):
		_parse_basic_shot(a, raw.shot, where + ".shot")
	if raw.has("steady") or raw.has("cost"):
		if (raw.has("cost") and not where.ends_with(".charged")) or (raw.has("steady") and not where.ends_with(".heavy")):
			_fail(where + " 只有 heavy 可写 steady、charged 可写 cost")
		a.steady = _whole(raw.get("steady", 0), where + ".steady", 0)
		a.charge_cost = _whole(raw.get("cost", 0), where + ".cost", 0)
	# 取消点: 不能比判定窗口关得早(接下一段 / 取消后摇都会掐掉这一段的判定)
	a.cancel_from = _non_negative(raw.get("cancel_from", a.active_to), "%s 的 cancel_from" % where, a.active_to)
	if a.cancel_from < a.active_to:
		_fail("%s 的 cancel_from(%.2f) 不能早于 to(%.2f): 接下一段 / 取消后摇会掐掉这一下的判定" % [where, a.cancel_from, a.active_to])
		a.cancel_from = a.active_to
	return a

static func _parse_basic_shot(a: AttackDef, shot: Variant, where: String) -> void:
	if not shot is Dictionary:
		_fail(where + " 需要飞行物配置")
		return
	_check_keys(shot, ["speed", "range", "targets", "next", "shape"], where)
	if shot.has("shape"):
		if shot.shape in ["arrow", "rivet"]:
			a.shot_shape = shot.shape
		else:
			_fail(where + ".shape 需要 arrow 或 rivet")
	var speed := _number(shot.get("speed"), where + ".speed", 0)
	var reach := _number(shot.get("range"), where + ".range", 0)
	if speed <= 0.0 or reach <= 0.0:
		_fail(where + " 的射速和射程必须大于零")
		return
	a.kind = AttackDef.Kind.SHOT
	a.shot_speed = speed
	a.range = reach
	a.shot_targets = _whole(shot.get("targets", 1), where + ".targets", 1)
	a.next_damage = _whole(shot.get("next", 100), where + ".next", 0)
	a.pierce = a.shot_targets > 1

## v 是不是一个 >= 0 的数(bool 不算); 不是就记一条错误并返回 fallback
static func _non_negative(v, where: String, fallback: float) -> float:
	if not (v is bool) and (v is int or v is float) and is_finite(float(v)) and float(v) >= 0.0:
		return float(v)
	_fail("%s 要是一个 >= 0 的数: '%s'" % [where, str(v)])
	return fallback

## 什么都没写的一段基本攻击(配置缺了的时候兜底): AttackDef 的默认值 + 指定的动画 + 取消点跟着判定窗口的结束(不设的话是 0, 缓冲的按键会立刻接出去、把判定掐掉)
static func _default_step(anim: String) -> AttackDef:
	var a := AttackDef.new()
	a.anim = anim
	a.cancel_from = a.active_to
	return a

## 攻击技能的判定段。每段先看 kind 是哪一种(不写 = melee), 再按那一种能写的字段校验。
## 写坏了的值换成能用的, 游戏还能跑; 某一段都没读出来(不是一个对象)就跳过
static func _parse_attack(raw: Dictionary, def: SkillDef, where: String) -> void:
	def.magic = _flag(raw.get("magic", false), "%s 的 magic" % where)
	def.lunge = _number(raw.get("lunge", 0.0), "%s 的 lunge" % where, -INF)
	def.discharge = _flag(raw.get("discharge", false), "%s 的 discharge" % where)
	if def.discharge and minf(def.special.at(1), def.special.at(def.max_rank)) < 1.0:
		_fail("%s 的 discharge 每一级都需要正数 special" % where)
		def.discharge = false
	var hits = raw.get("hits", [])
	if not (hits is Array):
		_fail("%s 的 hits 不是一个数组" % where)
		hits = []
	if hits.is_empty():
		_fail("%s: 攻击技能至少要有一段判定 hits, 先按一段什么都没写的算" % where)
	# 上一段"占着"的时间到哪儿: 近身判定占着 from ~ to, 别的只占 from 那一瞬间
	var last_to := 0.0
	for i in hits.size():
		var e = hits[i]
		var label := "%s 的 hits[%d]" % [where, i]
		if not (e is Dictionary):
			_fail("%s 不是一个对象: %s" % [label, str(e)])
			continue
		var kind := HIT_KINDS.find(str(e.get("kind", "melee")))
		if kind < 0:
			_fail("%s 的 kind 只能是 %s(不写是 melee): '%s'" % [label, str(HIT_KINDS), str(e.get("kind"))])
			kind = 0
		var keys: Array = HIT_SUMMON_KEYS if kind == AttackDef.Kind.SUMMON else HIT_COMMON_KEYS
		_check_keys(e, keys + KIND_KEYS[kind], label)
		var from := _number(e.get("from", 0.0), "%s 的 from" % label, 0.0)
		var to := from
		if kind == AttackDef.Kind.MELEE:
			to = _number(e.get("to", 0.0), "%s 的 to" % label, 0.0)
			if to <= from:
				_fail("%s: to 要大于 from(判定的起止时间)" % label)
				to = from
			if def.duration > 0.0 and to > def.duration:
				_fail("%s: to(%.2f) 超过了动作的时长 cast.duration(%.2f)" % [label, to, def.duration])
		elif def.duration > 0.0 and from > def.duration:
			# 放出去的东西在 from 那一刻才放: 动作都播完了它还没轮到
			_fail("%s: from(%.2f) 超过了动作的时长 cast.duration(%.2f), 这一段永远放不出来" % [label, from, def.duration])
		if from < last_to:
			_fail("%s: 和上一段判定在时间上重叠了(上一段到 %.2f 才结束)" % [label, last_to])
		last_to = to
		var hit := {"kind": kind as AttackDef.Kind, "from": from, "to": to}
		if e.has("fx"):
			hit["fx"] = FxDB.resolve(e["fx"], "%s 的 fx" % label, _fail)
		if e.has("visual"):
			# 这一段放出去的东西自己的画面: 持续区域的立在它的原点上(锚点 bottom), 别的正中对在摆放的位置上
			hit["visual"] = Art.parse(e["visual"], "%s 的 visual" % label, _fail, [], "bottom" if kind == AttackDef.Kind.FIELD else "center")
		match kind:
			AttackDef.Kind.MELEE, AttackDef.Kind.SHOT:
				if kind == AttackDef.Kind.MELEE:
					hit["follow"] = _flag(e.get("follow", false), label + ".follow")
					hit["poise"] = _whole(e.get("poise", 0), label + ".poise", 0)
					if e.has("rage"):
						hit["rage"] = _parse_rage(e.rage, label + ".rage")
					hit["hook"] = _flag(e.get("hook", false), label + ".hook")
				hit["box"] = _parse_box(e.get("box", []), label)
				var area := HitArea.parse(e.get("area", null), "%s 的 area" % label, _fail)
				if area != null:
					hit["area"] = area
			AttackDef.Kind.FIELD:
				_parse_field(e, def, hit, label)
				if e.has("area"):
					_fail("%s: 持续区域的范围就是它自己的 radius / reach(地上的一个椭圆), 不用再写 area" % label)
			AttackDef.Kind.SUMMON:
				_parse_summon(e, def, hit, label)
		if kind != AttackDef.Kind.SUMMON:
			# 召唤物拿自己的攻击打, 这一段没有伤害和判定框上的其它数值
			hit["damage"] = _scaled(e.get("damage", 0), "%s 的 damage" % label, def.max_rank, 0.0)
			hit["knockback"] = _scaled(e.get("knockback", DEFAULT_KNOCKBACK), "%s 的 knockback" % label, def.max_rank, 0.0)
			hit["launch"] = _scaled(e.get("launch", DEFAULT_LAUNCH), "%s 的 launch" % label, def.max_rank, 0.0)
			hit["down"] = _scaled(e.get("down", 0.0), "%s 的 down" % label, def.max_rank, 0.0)
			var impact := _impact(e, label)
			hit["impact"] = impact
			hit["hitstop"] = _scaled(e.get("hitstop", impact.get("stop", DEFAULT_HITSTOP)), "%s 的 hitstop" % label, def.max_rank, 0.0)
			hit["stun"] = _scaled(e.get("stun", DEFAULT_STUN), "%s 的 stun" % label, def.max_rank, 0.0)
			# 背击 / 浮空的加成(任务 78, >= 0, 能按级写成成对的)和"这一段带的持续伤害会暴击"(不写 = 不暴击)
			hit["back"] = _bonus(e.get("back", 0), "%s 的 back(背击的加成)" % label, def.max_rank)
			hit["aerial"] = _bonus(e.get("aerial", 0), "%s 的 aerial(浮空的加成)" % label, def.max_rank)
			hit["dot_crit"] = _flag(e.get("dot_crit", false), "%s 的 dot_crit(持续伤害会暴击)" % label)
			if e.has("finish"):
				_parse_finish(e.finish, def, hit, label)
			var debuff := _parse_debuff(e.get("debuff", null), def.max_rank, label)
			if not debuff.is_empty():
				hit["debuff"] = debuff
			var ailment := _parse_ailment(e.get("ailment", null), def.max_rank, label)
			if not ailment.is_empty():
				hit["ailment"] = ailment
		if kind == AttackDef.Kind.SHOT:
			var speed := _number(e.get("speed", 0.0), "%s 的 speed" % label, 0.0)
			_positive(speed, "%s 的 speed" % label)
			hit["speed"] = speed if speed > 0.0 else 300.0
			var reach := _number(e.get("range", 0.0), "%s 的 range" % label, 0.0)
			_positive(reach, "%s 的 range" % label)
			hit["range"] = reach if reach > 0.0 else 300.0
			hit["pierce"] = e.get("pierce", true)
			if not (hit["pierce"] is bool):
				_fail("%s 的 pierce 只能是 true / false: '%s'" % [label, str(hit["pierce"])])
				hit["pierce"] = true
		def.hits.append(hit)

## 组合只改变判定，不另起技能或再次扣蓝、攒印。复用攻击段的配置检查。
static func _parse_weaves(raw: Dictionary, def: SkillDef, where: String) -> void:
	var entries: Variant = raw.get("weaves")
	if not def.bursts_sigils or not entries is Dictionary or entries.is_empty() or def.hits.size() != 1 or def.hits[0].kind != AttackDef.Kind.FIELD:
		_fail("%s 的 weaves 需要非空对象和单段区域爆发" % where)
		return
	def.weave_bonus = _number(raw.get("weave_bonus", 0.0), where + ".weave_bonus", 0.0)
	var keys := ["same", "all"]
	for i in ItemDB.ELEMENTS.size():
		for j in range(i + 1, ItemDB.ELEMENTS.size()):
			keys.append(ItemDB.ELEMENTS[i] + "+" + ItemDB.ELEMENTS[j])
	_check_keys(entries, keys, where + ".weaves")
	for key: String in keys:
		if not entries.has(key):
			continue
		var entry: Variant = entries[key]
		var label := where + ".weaves." + key
		if not entry is Dictionary or not entry.get("name") is String or entry.name.is_empty() or not entry.get("desc") is String or entry.desc.is_empty():
			_fail("%s 要有 name 和 desc" % label)
			continue
		_check_keys(entry, ["name", "desc", "hit"], label)
		if not entry.get("hit") is Dictionary or entry.hit.get("kind") != "field":
			_fail("%s 的 hit 必须是 field" % label)
			continue
		var variant := SkillDef.new()
		var before := errors.size()
		var hit: Dictionary = entry.hit.duplicate()
		if hit.has("from"):
			_fail("%s 的 hit 沿用原判定的 from，不能另写" % label)
			continue
		hit["from"] = def.hits[0].from
		variant.max_rank = def.max_rank
		variant.duration = def.duration
		_parse_attack({"hits": [hit]}, variant, label)
		if errors.size() == before:
			def.weaves[key] = {"name": entry.name, "desc": entry.desc, "hit": variant.hits[0]}

## 先看四色，再取数量最多的两种。平手取属性表中靠前的，与施放次序无关。
static func weave_key(mix: Dictionary) -> String:
	var colors: Array[String] = []
	for e: String in ItemDB.ELEMENTS:
		if int(mix.get(e, 0)) > 0:
			colors.append(e)
	if colors.is_empty():
		return ""
	if colors.size() == ItemDB.ELEMENTS.size():
		return "all"
	if colors.size() == 1:
		return "same" if mix[colors[0]] >= 2 else ""
	if colors.size() == 3:
		var least := 2
		for i in [1, 0]:
			if mix[colors[i]] < mix[colors[least]]:
				least = i
		colors.remove_at(least)
	return "+".join(colors)

## 施放和悬停面板共用这份快照。只复制会改变的伤害数值，绝不回写技能表。
static func weave(def: SkillDef, mix: Dictionary) -> Dictionary:
	if def.weaves.is_empty() or mix.is_empty():
		return {}
	var key := weave_key(mix)
	if not def.weaves.has(key):
		return {}
	var entry: Dictionary = def.weaves[key]
	var hit: Dictionary = entry.hit.duplicate()
	var elements: Array[AttackDef.Element] = []
	var count := 0
	for e: String in ItemDB.ELEMENTS:
		count += int(mix.get(e, 0))
		if mix.has(e) and (key in ["same", "all"] or e in key.split("+")):
			elements.append(AttackDef.element_of(e))
	var factor := 1.0 + maxi(count - 2, 0) * def.weave_bonus / 100.0
	var base: SkillDef.Scaled = hit.damage
	var scaled := SkillDef.Scaled.new()
	scaled.base = base.base * factor
	scaled.step = base.step * factor
	hit.damage = scaled
	var hits: Array[Dictionary] = [hit]
	return {"name": entry.name, "desc": entry.desc, "hits": hits, "elements": elements}

## 一个攻击技能最后一段判定什么时候结束(秒): 近身判定到 to 才关, 别的(飞行物 / 持续区域 / 召唤物)到 from 就放出去了、之后不归动作管——
## 读配置的时候它们的 to 就是 from(_parse_attack), 所以取最后一段的 to; 判定段不许在时间上重叠, 最后一段的结束最晚。
## 这是后摇取消默认的取消点(任务 68, 见 _parse_cancel_from)。一段判定都没读出来的(已经报过错)是 0
static func _last_hit_end(def: SkillDef) -> float:
	return float(def.hits.back()["to"]) if not def.hits.is_empty() else 0.0

## 后摇取消的取消点(配置里主动技能的 cancel_from, 任务 68)。floor >= 0 是默认的取消点(攻击技能最后一段判定结束的时刻, 见 _last_hit_end);
## floor < 0 = 没有默认的(增益技能没有判定)。
## 不写 = 默认的取消点, 没有默认的就是不能取消(INF); 写 false = 不能取消; 写了数: 不能早于默认的取消点(早了会掐掉判定: 报错并夹回去)、
## 不能超过 cast.duration(动作播完之前都取消不了: 报错并夹到 duration = 取消不了); 别的写法报错, 用默认的取消点
static func _parse_cancel_from(raw: Dictionary, def: SkillDef, where: String, floor: float) -> void:
	def.cancel_from = floor if floor >= 0.0 else INF
	if not raw.has("cancel_from"):
		return
	var v = raw["cancel_from"]
	var shape := "%s 的 cancel_from 要是一个 >= 0 的数(动作开始多少秒之后), 或者 false(后摇不能用移动取消): " % where
	if v is bool:
		if v:
			_fail("%s'true'(不写就是默认的取消点)" % shape)
		def.cancel_from = INF   # false = 不能取消; true 写坏了也当不能取消
		return
	if not (v is int or v is float) or not is_finite(float(v)) or float(v) < 0.0:
		_fail("%s'%s'" % [shape, str(v)])
		return
	var t := float(v)
	if t < floor:
		_fail("%s 的 cancel_from(%.2f) 不能早于最后一段判定结束的时刻(%.2f): 取消了会掐掉判定" % [where, t, floor])
		t = floor
	elif t > def.duration:
		_fail("%s 的 cancel_from(%.2f) 超过了动作的时长 cast.duration(%.2f): 动作播完之前都取消不了" % [where, t, def.duration])
		t = def.duration
	def.cancel_from = t

## 判定框 [向前距离, 离地高度, 向前长度, 高度]: 必须写, 后两个 > 0。写错了报出来, 换成 AttackDef 的默认值
static func _parse_box(v, label: String) -> Rect2:
	if not (v is Array and (v as Array).size() == 4):
		_fail("%s 的 box 要是 [向前距离, 离地高度, 向前长度, 高度] 四个数: '%s'" % [label, str(v)])
		return AttackDef.new().box
	var box := [0.0, 0.0, 0.0, 0.0]
	for k in 4:
		box[k] = _number(v[k], "%s 的 box[%d]" % [label, k], -INF)
	if box[2] <= 0.0 or box[3] <= 0.0:
		_fail("%s 的 box: 向前长度和高度要 > 0: %s" % [label, str(v)])
		return AttackDef.new().box
	return Rect2(box[0], box[1], box[2], box[3])

## 持续区域那一段(field)自己的字段: time / interval / radius / reach / follow。写坏了的换成能用的
static func _parse_field(e: Dictionary, def: SkillDef, hit: Dictionary, label: String) -> void:
	hit["time"] = _scaled(e.get("time", 0), "%s 的 time" % label, def.max_rank, 0.0, true)
	var interval := _number(e.get("interval", DEFAULT_FIELD_INTERVAL), "%s 的 interval" % label, -INF)
	_positive(interval, "%s 的 interval" % label)
	hit["interval"] = interval if interval > 0.0 else DEFAULT_FIELD_INTERVAL
	var r = e.get("radius", [DEFAULT_FIELD_RADIUS.x, DEFAULT_FIELD_RADIUS.y])
	var ok: bool = r is Array and (r as Array).size() == 2
	if ok:
		for k in 2:
			ok = ok and not (r[k] is bool) and (r[k] is int or r[k] is float) and is_finite(float(r[k])) and float(r[k]) > 0.0
	if ok:
		hit["radius"] = Vector2(float(r[0]), float(r[1]))
	else:
		_fail("%s 的 radius 要是 [横向半径, 纵深半径], 两个都是 > 0 的数: '%s'" % [label, str(r)])
		hit["radius"] = DEFAULT_FIELD_RADIUS
	var reach := _number(e.get("reach", 0.0), "%s 的 reach" % label, 0.0)
	hit["reach"] = reach if reach > 0.0 else 0.0
	hit["pulse_only"] = _flag(e.get("pulse_only", false), "%s 的 pulse_only" % label)
	hit["follow"] = _flag(e.get("follow", false), "%s 的 follow" % label)
	# 吸引(任务 66): 每一下打中了把目标往区域的中心吸多快
	hit["pull"] = _scaled(e.get("pull", 0.0), "%s 的 pull" % label, def.max_rank, 0.0)

## 召唤物那一段(summon)自己的字段: monster / time / max / hp。写坏了的换成能用的
static func _parse_summon(e: Dictionary, def: SkillDef, hit: Dictionary, label: String) -> void:
	hit["monster"] = str(e.get("monster", ""))
	if hit["monster"] == "":
		_fail("%s: 召唤物那一段要有 monster(怪物表里的 id, 那一种要写 \"ally\": true)" % label)
	hit["time"] = _scaled(e.get("time", 0), "%s 的 time" % label, def.max_rank, 0.0, true)
	hit["max"] = _whole(e.get("max", 1), "%s 的 max" % label, 1)
	hit["hp"] = _scaled(e.get("hp", 1), "%s 的 hp" % label, def.max_rank, 0.0, true)

## 打中了再给目标上的减益(判定段的 debuff): {name, time(Scaled), stats: {键: Scaled}}。
## 没写、或者名字 / 属性没读出来的是空字典(时间写坏了照样留着: 报错已经记下了, 换成能用的 1 秒)
static func _parse_debuff(v, max_rank: int, label: String) -> Dictionary:
	if v == null:
		return {}
	var where := "%s 的 debuff" % label
	if not (v is Dictionary):
		_fail("%s 不是一个对象: '%s'" % [where, str(v)])
		return {}
	_check_keys(v, DEBUFF_KEYS, where)
	var name := str(v.get("name", ""))
	if name == "":
		_fail("%s: 减益要有 name(英文名, 显示在目标头顶和提示框里)" % where)
	var stats := _parse_stats(v.get("stats", {}), max_rank, where)
	if name == "" or stats.is_empty():
		return {}
	var time: SkillDef.Scaled = _scaled(v.get("time", 0), "%s 的 time" % where, max_rank, 0.0, true)
	if time.at(1) <= 0.0:
		time = SkillDef.Scaled.new()
		time.base = 1.0
	return {"name": name, "time": time, "stats": stats}

## 先校验结构，标记是否由同职业的技能施加在整张表读完后再查。
static func _parse_finish(v: Variant, def: SkillDef, hit: Dictionary, label: String) -> void:
	var where := label + ".finish"
	if not v is Dictionary or not v.get("name") is String or v.name.strip_edges().is_empty() or not v.get("mark") is String or v.mark.strip_edges().is_empty():
		_fail("%s 需要 name 和 mark" % where)
		return
	if def.id.is_empty() or v.has("bonus") == v.has("gain") or (v.has("gain") and JobDB.special(def.owner_class) == null):
		_fail("%s 只用于普通技能，需指定 bonus 或该职业的 gain" % where)
		return
	var before := errors.size()
	_check_keys(v, ["name", "mark", "bonus", "gain", "fx"], where)
	var bonus := _whole(v.bonus, where + ".bonus", 1) if v.has("bonus") else 0
	var gain := _whole(v.gain, where + ".gain", 1) if v.has("gain") else 0
	var fx := FxDB.resolve(v.get("fx"), where + ".fx", _fail)
	if fx.is_empty() and errors.size() == before:
		_fail("%s 需要命中特效 fx" % where)
	if errors.size() == before:
		var gauge := JobDB.special(def.owner_class).name if gain > 0 else ""
		hit.finish = {"name": v.name, "mark": v.mark, "bonus": bonus, "gain": gain, "gauge": gauge, "fx": fx}

## 技能页和连击数下方共用，语言切换时重新翻译。
static func finish_text(effect: Dictionary) -> String:
	if effect.is_empty():
		return ""
	var reward := "+%d%%" % effect.bonus
	if effect.gauge != "":
		reward = "+%d %s" % [effect.gain, I18n.t(effect.gauge)]
	return I18n.t(effect.name) + "  " + reward

static func _has_mark_source(def: SkillDef, mark: String) -> bool:
	for source: SkillDef in _skills.values():
		if source == def or source.owner_class != def.owner_class:
			continue
		for hit in source.hits:
			if hit.get("debuff", {}).get("name") == mark:
				return true
	return false

## 判定段上的异常状态(ailment): {kind, chance: Scaled, time: Scaled, damage: Scaled, level: Scaled(不写就没有这一项)}, 见 AilmentDB 的文件头。
## 没写、读不出来的(kind 不是表里的一种 / 持续伤害没写伤害)是空字典。写坏了的值换成能用的: 几率 100%、持续 1 秒
static func _parse_ailment(v, max_rank: int, label: String) -> Dictionary:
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
	var chance := _scaled(v.get("chance", 100), "%s 的 chance" % where, max_rank, 0.0)
	# 按等级线性, 1 级和最高级里大的那个超了就是超了: 发动几率是百分数, 最高 100
	if maxf(chance.at(1), chance.at(max_rank)) > 100.0:
		_fail("%s 的 chance 不能超过 100(发动几率是百分数): '%s'" % [where, str(v.get("chance"))])
		chance = SkillDef.Scaled.new()
		chance.base = 100.0
	var time := _scaled(v.get("time", 0), "%s 的 time" % where, max_rank, 0.0, true)
	if time.at(1) <= 0.0 or time.at(max_rank) <= 0.0:
		time = SkillDef.Scaled.new()
		time.base = 1.0
	# damage 只在写了的时候记上: 控制类的写了要报出来(见 AilmentDB.check_spec), 持续伤害的必须写
	var spec := {"kind": kind, "chance": chance, "time": time}
	if v.has("damage"):
		spec["damage"] = _scaled(v.get("damage"), "%s 的 damage" % where, max_rank, 0.0)
	if v.has("level"):
		spec["level"] = _scaled(v.get("level"), "%s 的 level" % where, max_rank, 0.0)
	var problems: Array = []
	var ok := AilmentDB.check_spec(spec, max_rank, label, problems)
	for problem in problems:
		_fail(str(problem))
	return spec if ok else {}

## 读完之后检查召唤物: kind 是 summon 的判定段指向怪物表里 ally 的那一种
static func _check_summons() -> void:
	for id in _skills:
		var def: SkillDef = _skills[id]
		for hit in def.hits:
			if hit["kind"] != AttackDef.Kind.SUMMON:
				continue
			var target: MonsterDef = MonsterDB.monster(str(hit["monster"]))
			if target == null:
				_fail("技能 '%s': 召唤的怪物 '%s' 在怪物表里不存在" % [id, hit["monster"]])
			elif not target.ally:
				_fail("技能 '%s': 召唤的怪物 '%s' 在怪物表里没有写 \"ally\": true(召唤物站在人物这边, 不刷在地牢里)" % [id, hit["monster"]])

## 属性加成 {键: value}。may_be_empty = true 时可以是空的(只回血的增益)
static func _parse_stats(v, max_rank: int, where: String, may_be_empty := false) -> Dictionary:
	var result := {}
	if not (v is Dictionary):
		_fail("%s 的 stats 不是一个对象: '%s'" % [where, str(v)])
		return result
	if v.is_empty() and not may_be_empty:
		_fail("%s 的 stats 是空的(至少要有一项属性加成)" % where)
	for k in v:
		var key := str(k)
		if not ItemDB.STAT_INFO.has(key):
			_fail("%s 的 stats 里有不认识的属性 '%s'(可以用的是 %s)" % [where, key, str(ItemDB.STAT_INFO.keys())])
			continue
		result[key] = _scaled(v[k], "%s 的 stats.%s" % [where, key], max_rank, -INF)
	return result

## 被动技能: stats(一直生效的属性加成)、shield(常驻的护盾, 任务 81)、attack_element(属性攻击, 任务 82)至少要有一样, 都写了也行。护盾的盾值按级(同增益的),
## 对象里还能写 time / cooldown / on(CharacterDB._shield_life)。没写 shield / attack_element 的, stats 空了由 _parse_stats 报; 写了的 stats 可以不写;
## 写坏了的护盾 / 属性 parse_shields / parse_elements 已经报过——不再多报一句"一样都没有"
static func _parse_passive(raw: Dictionary, def: SkillDef, where: String) -> void:
	def.stats = _parse_stats(raw.get("stats", {}), def.max_rank, where, raw.has("shield") or raw.has("attack_element"))
	if raw.has("shield"):
		def.shields = CharacterDB.parse_shields(raw["shield"], "%s 的 shield" % where, _fail, _shield_amount.bind(def.max_rank), CharacterDB.count_value.bind(_fail, def.max_rank), true)
	# 属性攻击(任务 82): 学了就一直生效(见 Player._collect_attack_elements)
	if raw.has("attack_element"):
		def.attack_elements = AttackDef.parse_elements(raw["attack_element"], where, _fail, "attack_element", "不写 = 没有")

## 增益技能: stats(一段时间内生效的属性加成)、heal(立刻回血)、shield(护盾)、attack_element(属性攻击, 任务 82)至少要有一样。
## 有 stats / shield / attack_element 就要写 time(持续几秒, 每一级都要 > 0); 只回血的没有持续时间
static func _parse_buff(raw: Dictionary, def: SkillDef, where: String) -> void:
	var raw_stats = raw.get("stats", {})
	# 写了 stats / shield(哪怕里面全是写错的)就只报它们里面的错; 没写又是空的才报"一样都没有"
	def.stats = _parse_stats(raw_stats, def.max_rank, where, true)
	if raw.has("heal"):
		def.heals = true
		def.heal = _scaled(raw.get("heal"), "%s 的 heal" % where, def.max_rank, 0.0)
	if raw.has("shield"):
		def.shields = CharacterDB.parse_shields(raw["shield"], "%s 的 shield" % where, _fail, _shield_amount.bind(def.max_rank), CharacterDB.count_value.bind(_fail, def.max_rank))
	# 属性攻击(任务 82, DNF 的属性契约 / 属性药水那种): 增益在身上的时候人物的攻击带上这些属性, 跟着 time 计时;
	# 写了它(哪怕写坏了, 错上面已经报过)就不再说"一样都没有"
	if raw.has("attack_element"):
		def.attack_elements = AttackDef.parse_elements(raw["attack_element"], where, _fail, "attack_element", "不写 = 没有")
	if def.stats.is_empty() and not def.heals and not (raw_stats is Dictionary and not raw_stats.is_empty()) and not raw.has("shield") and not raw.has("attack_element"):
		_fail("%s: 增益技能要有 stats(一段时间内的属性加成)、heal(回血)、shield(护盾)或者 attack_element(属性攻击), 至少要一样" % where)
	# 有持续时间的东西(属性加成 / 护盾 / 属性攻击)跟着 time 计时; 只回血的放完就完了
	if def.stats.is_empty() and def.shields.is_empty() and def.attack_elements.is_empty():
		if def.heals and def.super_armor:
			# 霸体跟着增益的持续时间: 只回血的增益没有时间, 没得跟
			_fail("%s: 带 armor(霸体)的增益要有 stats 和 time(霸体跟着增益的持续时间)" % where)
			def.super_armor = false
	else:
		def.buff_time = _scaled(raw.get("time", 0), "%s 的 time" % where, def.max_rank, 0.0, true)

## 护盾的盾值(增益技能 shield 里的 amount, 读法见 CharacterDB.parse_shields): 一个 value(数, 或者 [1 级的值, 每级加多少]), 每一级都要 > 0。
## 写坏了报错(见 _scaled), 返回 null = 这个护盾不收。max_rank 在最后: 它是用 bind 接上去的(见 _parse_buff)。
## 次数 / 层数(hits / layers, 任务 80)走 CharacterDB.count_value(同样的 value, 每一级都要是 >= 1 的整数), 那里报错
static func _shield_amount(v, where: String, max_rank: int) -> SkillDef.Scaled:
	var s := _scaled(v, "%s 的 amount" % where, max_rank, 0.0, true)
	if s.at(1) <= 0.0 or s.at(max_rank) <= 0.0:
		return null
	return s

## 读完之后检查强制技能: 指向的技能要存在、是主动技能, 而且写进了自己的前置(至少 1 级); 一个技能只能有一个强制
static func _check_force() -> void:
	var seen := {}
	for id in _skills:
		var def: SkillDef = _skills[id]
		if def.type != SkillDef.Type.FORCE:
			continue
		if def.force_skill == "":
			continue   # 没有 skill 上面已经报过
		var target: SkillDef = _skills.get(def.force_skill)
		if target == null:
			_fail("技能 '%s': 要强制的技能 '%s' 不存在" % [id, def.force_skill])
			continue
		if target.type != SkillDef.Type.ATTACK and target.type != SkillDef.Type.BUFF:
			_fail("技能 '%s': 只能强制主动技能, '%s' 不是" % [id, target.id])
			continue
		if not _requires_at_least(def, target.id, 1):
			_fail("技能 '%s': 强制技能要把 '%s' 写进 requires(至少 1 级)" % [id, target.id])
		if seen.has(target.id):
			_fail("技能 '%s' 和技能 '%s' 强制的是同一个技能 '%s'" % [seen[target.id], id, target.id])
		else:
			seen[target.id] = id

## def 的前置里有没有把 skill_id 学到至少 rank 级
static func _requires_at_least(def: SkillDef, skill_id: String, rank: int) -> bool:
	for r in def.requires:
		if str(r["id"]) == skill_id and int(r["rank"]) >= rank:
			return true
	return false

## 前置关系都读完之后: 引用的技能要存在、不能是自己、等级要求不能倒挂、不能绕成一圈
static func _check_links() -> void:
	for id in _skills:
		var def: SkillDef = _skills[id]
		for hit in def.hits:
			if hit.has("finish") and not _has_mark_source(def, hit.finish.mark):
				_fail("技能 '%s' 的 finish.mark 没有对应的同职业减益 '%s'" % [id, hit.finish.mark])
				hit.erase("finish")
		# 接技与学习前置分开。表读完再查目标，坏的边不进入战斗和提示。
		for next: String in def.links.duplicate():
			var follow: SkillDef = _skills.get(next)
			if follow == null or follow == def or follow.type != SkillDef.Type.ATTACK or follow.owner_class != def.owner_class:
				_fail("技能 '%s' 的 links 指向无效的后续招式 '%s'" % [id, next])
				def.links.erase(next)
		for r in def.requires:
			var other: SkillDef = _skills.get(r["id"])
			if other == null:
				_fail("技能 '%s' 的前置引用了不存在的技能 '%s'" % [id, r["id"]])
			elif other == def:
				_fail("技能 '%s' 把自己当前置了" % id)
			elif int(r["rank"]) > other.max_rank:
				_fail("技能 '%s' 要求 '%s' 学到 %d 级, 可它最高 %d 级" % [id, other.id, int(r["rank"]), other.max_rank])
			elif other.req_level > def.req_level:
				_fail("技能 '%s' 要 %d 级才能学, 它的前置 '%s' 却要 %d 级" % [id, def.req_level, other.id, other.req_level])
	# 绕成一圈(A 要 B, B 要 A)的技能永远学不了: 从每个技能顺着全部前置走一遍, 走回自己就是有圈
	for id in _skills:
		if _has_cycle(_skills[id], {}):
			_fail("技能 '%s' 的前置绕成了一个圈" % id)

static func _has_cycle(def: SkillDef, path: Dictionary) -> bool:
	if path.has(def.id):
		return true
	path[def.id] = true
	for r in def.requires:
		var other: SkillDef = _skills.get(r["id"])
		# 自己当前置的上面已经报过, 不再算成一个圈
		if other != null and other != def and _has_cycle(other, path):
			return true
	path.erase(def.id)
	return false

## 要消耗特殊能力的技能: 读完了对着职业表查(见 _check_resource)
static func _check_special_costs() -> void:
	for id in _skills:
		var def: SkillDef = _skills[id]
		# 按等级线性变化, 所以 1 级和最高级里大的那个就是最贵的
		var most := maxf(def.special.at(1), def.special.at(def.max_rank))
		if most > 0.0:
			_check_resource(def, false, most)

## 强力法术(burst: 要消耗魔法纹章): 同上, 资源换成魔法纹章(没有"花多少", 只有有没有)
static func _check_sigil_bursts() -> void:
	for id in _skills:
		var def: SkillDef = _skills[id]
		if def.bursts_sigils:
			_check_resource(def, true, 0.0)

## def 要消耗职业的一种资源: sigils = false 是特殊能力条(任何一级最多花 most), true 是魔法纹章(强力法术)。
## 学得了它的每一档职业都得有这种资源——没有的看不到、学不了它(SkillDef.open_to), 不算在内。一个技能各报一处:
##   谁都学不了的(学得了它的职业全都没有这种资源)、天生具备却花不出去的(进到那一档就学会了, 不看学不学得了)、
##   特殊能力的消耗超过那条上限的(那一档的那几级永远放不出来)
static func _check_resource(def: SkillDef, sigils: bool, most: float) -> void:
	var blind: PackedStringArray = PackedStringArray()   # 学得了它、却没有这种资源的职业: 看不到它
	var stuck: PackedStringArray = PackedStringArray()   # 天生具备、那一档却没有这种资源的
	var short: PackedStringArray = PackedStringArray()   # 有特殊能力条、上限却不够的
	var any := false                                     # 有没有哪一档职业学得了它、又有这种资源
	for d in JobDB.classes():
		if not JobDB.owns(d.id, def.owner_class):
			continue   # 这一档职业的人学不了它(还没转到 / 不是这条路线的)
		var gauge := JobDB.special(d.id)
		var has := JobDB.sigils(d.id) != null if sigils else gauge != null
		any = any or has
		if not has:
			blind.append(d.id)
			if def.granted and def.owner_class == d.id:
				stuck.append(d.id)
				any = true   # 这一处报的是下面"天生具备却花不出去", 不再算进"谁都学不了"
		elif not sigils and most > gauge.max:
			short.append("%s(上限 %d)" % [d.id, roundi(gauge.max)])
	if not any and not blind.is_empty():
		if sigils:
			_fail("技能 '%s' 是强力法术(burst: 要消耗魔法纹章), 可学得了它的职业 %s 都没有魔法纹章(职业表里那一档和它上面都没写 sigils): 谁也看不到它、学不了" % [def.id, ", ".join(blind)])
		else:
			_fail("技能 '%s' 要消耗特殊能力, 可学得了它的职业 %s 都没有特殊能力条(职业表里那一档和它上面都没写 special): 谁也看不到它、学不了" % [def.id, ", ".join(blind)])
	if not stuck.is_empty():
		if sigils:
			_fail("技能 '%s' 天生具备、又是强力法术(要消耗魔法纹章), 可职业 %s 没有魔法纹章: 进到那一档就学会了, 却永远放不出来" % [def.id, ", ".join(stuck)])
		else:
			_fail("技能 '%s' 天生具备、又要消耗特殊能力, 可职业 %s 没有特殊能力条: 进到那一档就学会了, 却永远放不出来" % [def.id, ", ".join(stuck)])
	if not short.is_empty():
		_fail("技能 '%s' 的 special(最多 %d) 超过了职业 %s 的特殊能力条的上限, 那些职业的那几级永远放不出来" % [def.id, roundi(most), ", ".join(short)])

## 进到 class_id 这一档职业的时候天生具备的技能(技能表里 granted: true、class 是它的), 按配置里的顺序
static func granted_skills(class_id: String) -> Array[String]:
	ensure_loaded()
	var out: Array[String] = []
	for id in _skills:
		var def: SkillDef = _skills[id]
		if def.granted and def.owner_class == class_id:
			out.append(def.id)
	return out

## class_id 的人物看得到的技能(通用的 + 职业链上的), 按配置里的顺序: 技能树窗口只画这些(和 DNF 一样, 还没转到的职业的技能看不到)
static func skills_for(class_id: String) -> Array[SkillDef]:
	ensure_loaded()
	var out: Array[SkillDef] = []
	for id in _skills:
		var def: SkillDef = _skills[id]
		if def.open_to(class_id):
			out.append(def)
	return out

# ---------------------------------------------------------------- 查询
static func skill(id: String) -> SkillDef:
	ensure_loaded()
	return _skills.get(id)

static func has(id: String) -> bool:
	ensure_loaded()
	return _skills.has(id)

## 强制 id 这个技能的那个技能(类型是 force、skill 指向它的); 没有返回 null
static func force_of(id: String) -> SkillDef:
	ensure_loaded()
	for other in _skills:
		var def: SkillDef = _skills[other]
		if def.type == SkillDef.Type.FORCE and def.force_skill == id:
			return def
	return null

## 全部技能的 id(配置里的顺序)
static func ids() -> Array:
	ensure_loaded()
	return _skills.keys()

## 全部技能(配置里的顺序)
static func skills() -> Array[SkillDef]:
	ensure_loaded()
	var result: Array[SkillDef] = []
	for id in _skills:
		result.append(_skills[id])
	return result

## 新建基础职业时预配的第一招。旧档和玩家已清空的快捷栏不套用。
static func starter(job: String) -> String:
	ensure_loaded()
	return _starter.get(job, "")

## 开局有多少 SP
static func start_sp() -> int:
	ensure_loaded()
	return _start_sp

## 已经重置过 done 次之后再重置一次要多少金币(和 DNF 一样第一次免费, 之后一次比一次贵, 封顶; 规则在 skills.json 的 reset)。
## 不写 reset = 不要钱
static func reset_cost(done: int) -> int:
	ensure_loaded()
	if _reset_rule.is_empty() or done <= 0:
		return 0
	var cost := int(_reset_rule["base"]) + int(_reset_rule["step"]) * (done - 1)
	return mini(cost, int(_reset_rule["cap"])) if int(_reset_rule["cap"]) >= 0 else cost

## 技能树实际用到几列 x 几行(至少 1 x 1)。defs = 只算这一批技能的(技能窗口按人物的职业只画这些); 不传 = 全部技能
static func tree_size(defs: Array[SkillDef] = []) -> Vector2i:
	var size := Vector2i.ONE
	for def in (defs if not defs.is_empty() else skills()):
		size = size.max(def.pos + Vector2i.ONE)
	return size

## 技能类型的显示名(已翻译)
static func type_name(def: SkillDef) -> String:
	return I18n.t(TYPE_NAMES[def.type])

static func type_color(def: SkillDef) -> Color:
	return TYPE_COLORS[def.type]

## 从 1 级学到 rank 级一共花了多少 SP
static func sp_spent(def: SkillDef, rank: int) -> int:
	return def.req_sp.total(rank)

# ---------------------------------------------------------------- 基本攻击 / 指令
## 地面连击的每一段(配置里的顺序, 至少一段; 没有按攻速 / 普攻加成算过, 那是 Player 的事)
static func basic_steps() -> Array[AttackDef]:
	ensure_loaded()
	return _basic_ground

## 空中攻击的一段(同上)
static func basic_air() -> AttackDef:
	ensure_loaded()
	return _basic_air

## 人物会不会冲刺 / 跑攻(配置里写了 basic.dash); 不会的话下面几个都是默认值
static func has_dash() -> bool:
	ensure_loaded()
	return _has_dash

## 跑攻的一段(同 basic_steps: 配置里的原版, 没有按攻速 / 普攻加成算过); 人物不会冲刺时是 null
static func basic_dash() -> AttackDef:
	ensure_loaded()
	return _basic_dash

## 冲刺的速度是移速的几倍
static func dash_speed() -> float:
	ensure_loaded()
	return _dash_speed

## 双击方向键起跑: 两下最多隔几秒
static func dash_window() -> float:
	ensure_loaded()
	return _dash_window

## 冲刺的时候循环播的动画
static func dash_anim() -> String:
	ensure_loaded()
	return _dash_anim

## 连击的一段动作播完之后, 多久之内再按攻击键还能接着打下一段(秒)
static func combo_hold() -> float:
	ensure_loaded()
	return _combo_hold

## 后摇取消开不开(配置里 basic.recovery_cancel, 任务 68): 开着 = 普攻 / 技能的动作过了取消点之后按方向就走、双击就跑(见 Player._tick_recovery)
static func recovery_cancel() -> bool:
	ensure_loaded()
	return _recovery_cancel

static func confirm_rules() -> Dictionary:
	ensure_loaded()
	return _confirm if _recovery_cancel else {}

static func _parse_confirm(raw: Variant) -> void:
	_confirm = {}
	if not raw is Dictionary or raw.size() != 2 or not raw.has_all(["buffer", "dash"]):
		_fail("basic.confirm 须且只须指定 buffer 和 dash")
		return
	for k: String in ["buffer", "dash"]:
		var value: Variant = raw[k]
		if not (value is int or value is float) or not is_finite(value) or value <= 0 or value > 0.3:
			_fail("basic.confirm.%s 须大于零且不超过 0.3 秒" % k)
			return
	_confirm = raw.duplicate()

## 一条指令里相邻两步最多隔几秒
static func command_window() -> float:
	ensure_loaded()
	return _command_window

## 用指令放技能回这个技能 MP 消耗的百分之几(和 DNF 一样, 搓出来的技能有奖励; 见 Player._cast_skill); 0 = 不回
static func command_refund() -> float:
	ensure_loaded()
	return _command_refund

## 上面那个数写给人看的样子("20" / "12.5"): 说明面板和设置窗口用
static func command_refund_text() -> String:
	var refund := command_refund()
	return str(int(refund)) if refund == floorf(refund) else str(refund)

## 提示框里"击倒"那一行的文字(已翻译): 这个技能的判定把目标挑飞(落地之后倒地)是 Launches, 只放倒是 Knocks down;
## 都不会让目标倒地的是 ""。按等级线性变化的值, 1 级和最高级里只要有一级会就行
static func knockdown_text(def: SkillDef, form: Dictionary = {}) -> String:
	var fells := false
	var hits: Array[Dictionary] = form.get("hits", def.hits)
	for hit in hits:
		if hit["kind"] == AttackDef.Kind.SUMMON:
			continue   # 召唤物拿自己的攻击打, 击不击倒看怪物表
		var launch := hit["launch"] as SkillDef.Scaled
		if maxf(launch.at(1), launch.at(def.max_rank)) > 0.0:
			return I18n.t("Launches")
		var down := hit["down"] as SkillDef.Scaled
		fells = fells or maxf(down.at(1), down.at(def.max_rank)) > 0.0
	return I18n.t("Knocks down") if fells else ""

## 指令写在提示框里的样子: 箭头照配置里的写法、按键换成输入映射里的键帽, 段和段之间是 " + "(任务 66):
## "↓→ + J"、"J + J + U"(attack+attack+heavy_attack)、"U"(heavy_attack)。没有指令的是 ""
static func command_text(def: SkillDef) -> String:
	if not def.has_command():
		return ""
	# 照配置里的分段(连着写的几个箭头是一段, "←+→+→" 是三段), 段里的按键换成键帽, 段和段之间是 " + "
	var parts: PackedStringArray = []
	for part in String(def.command).split("+"):
		parts.append(part if _is_command_arrows(part) else action_key(part))
	return " + ".join(parts)

## 指令里的一段是不是全是方向箭头
static func _is_command_arrows(part: String) -> bool:
	if part == "":
		return false
	for c in part:
		if not DIR_ARROWS.has(c):
			return false
	return true


## 一个按键动作在键盘上是哪个键, 显示用的名字(改了按键、换了语言, 说明都跟着变); 没有这个动作 / 没绑键盘键时是空串。
## 能改键的动作问 Settings(玩家改过的按键在那儿, 见 Settings.key_text), 引擎内置的动作(ui_cancel 的 Esc)现问 InputMap
static func action_key(action: String) -> String:
	return Settings.key_text(Settings.primary_key(action))

## 学了的技能里有没有哪一条指令用到了 action 这个键(说明面板里要不要写它: 重击键只有用到它的职业才提, 见 HUD._command_line)
static func command_uses(book: SkillBook, action: String) -> bool:
	ensure_loaded()
	for id in book.ranks:
		var def := skill(id)
		if def != null and def.has_command() and def.command_steps.has(action):
			return true
	return false

## 技能栏第 index 格的键帽(输入映射里的 skill_N); 没有这个动作时是空串
static func slot_key(index: int) -> String:
	return action_key("skill_%d" % (index + 1))

## rank 级的攻击数据: 第一段(带着动画 / 时长 / 前冲)和后面几段(AttackDef.segments), 由 Entity.start_attack 依次生效。
## damage_scale 乘在每一段的伤害上(技能伤害加成); 魔法技能的每一段标成魔法伤害(AttackDef.magic), 带属性的标上属性(AttackDef.elements, 各是各的一份),
## 段上的异常状态按这一级算好(AttackDef.ailment)。
## speed 是这个技能跟的那个速度的倍率(攻速 / 施放速度, 见 Player._cast_skill): 整个动作的时间轴除以它(判定跟着提前),
## 前冲速度乘它(冲的距离不变), AttackDef.speed 记着它、动画按它播。不写是原速。
## 取消点(任务 68, 后摇取消)每一段都带着(SkillDef.cancel_from / speed, INF = 不能取消): 出招中 attack_def 是当前那一段, Player._tick_recovery 直接读它的。
## 读条(任务 70)也一样带着(SkillDef.cast_time / speed、cast_armor): 出招的时候读的是第一段上的。
## 一段判定都没读出来的技能(没写 hits / 都不是对象: 读的时候已经报过)给一段打不出东西的: 动作照常播, 伤害 / 击退都是 0
static func attack(def: SkillDef, rank: int, damage_scale := 1.0, speed := 1.0, mix: Dictionary = {}, raging := false) -> AttackDef:
	# 时间轴要除以它, 不能是 0(人物的速度夹在 0.2 以上, 这里只是兜底)
	speed = maxf(speed, 0.01)
	var segments: Array[AttackDef] = []
	var form := weave(def, mix)
	var hits: Array[Dictionary] = form.get("hits", def.hits)
	var elements: Array[AttackDef.Element] = form.get("elements", def.elements)
	for hit in hits:
		var a := AttackDef.new()
		a.kind = hit["kind"] as AttackDef.Kind
		a.anim = def.anim
		a.duration = def.duration / speed
		a.cancel_from = def.cancel_from / speed
		a.cast_time = def.cast_time / speed
		a.cast_armor = def.cast_armor
		a.lunge = def.lunge * speed
		a.speed = speed
		a.active_from = float(hit["from"]) / speed
		a.active_to = float(hit["to"]) / speed
		a.hover = def.air == SkillDef.AIR_HOVER
		a.land = def.air == SkillDef.AIR_LAND
		match a.kind:
			AttackDef.Kind.SUMMON:
				# 召唤物拿自己的攻击打: 这一段没有伤害和判定框上的其它数值
				a.damage = 0
				a.knockback = 0.0
				a.hitstop = 0.0
				a.stun = 0.0
				a.monster = str(hit["monster"])
				a.summon_time = (hit["time"] as SkillDef.Scaled).at(rank)
				a.summon_max = int(hit["max"])
				a.summon_hp = (hit["hp"] as SkillDef.Scaled).at(rank)
			_:
				if a.kind != AttackDef.Kind.FIELD:
					a.box = hit["box"]
					a.area = hit.get("area")   # 地上的范围(任务 64): 没写的是 null, 用的时候按 box 和默认纵深拼(见 AttackDef.ground_area)
				else:
					a.field_time = (hit["time"] as SkillDef.Scaled).at(rank)
					a.interval = float(hit["interval"])
					a.radius = hit["radius"]
					a.reach = float(hit["reach"])
					a.pulse_only = bool(hit["pulse_only"])
					a.pull = (hit["pull"] as SkillDef.Scaled).at(rank)
				if a.kind == AttackDef.Kind.SHOT:
					a.shot_speed = float(hit["speed"])
					a.range = float(hit["range"])
					a.pierce = bool(hit["pierce"])
				a.follow = bool(hit.get("follow", false))
				a.hook = bool(hit.get("hook", false))
				a.discharge = def.discharge
				a.visual = hit.get("visual", {})   # 放出去的东西自己的画面(任务 66): 没写是空的, 用程序画的占位
				a.damage = roundi((hit["damage"] as SkillDef.Scaled).at(rank) * damage_scale)
				a.knockback = (hit["knockback"] as SkillDef.Scaled).at(rank)
				a.launch = (hit["launch"] as SkillDef.Scaled).at(rank)
				a.down = (hit["down"] as SkillDef.Scaled).at(rank)
				a.impact = hit.get("impact", {})
				a.hitstop = (hit["hitstop"] as SkillDef.Scaled).at(rank)
				a.stun = (hit["stun"] as SkillDef.Scaled).at(rank)
				a.back = (hit["back"] as SkillDef.Scaled).at(rank)   # 背击 / 浮空的加成、这一段带的持续伤害会暴击(任务 78)
				a.aerial = (hit["aerial"] as SkillDef.Scaled).at(rank)
				a.dot_crit = bool(hit["dot_crit"])
				a.finish = hit.get("finish", {})
				a.debuff = debuff(hit, rank)
				a.ailment = ailment(hit, rank)
		a.aim_gain = def.aim_gain
		a.skill = def.id
		a.magic = def.magic
		a.elements = elements.duplicate()
		a.super_armor = def.super_armor
		a.fx_color = def.fx_color
		a.fx_size = def.fx_size
		a.fx = hit.get("fx", {})
		a.fx_hit = def.fx_hit
		a.poise = hit.get("poise", 0)
		# 按下技能时决定整套判定，不改技能表，也不让读条中途切阶段改掉已经选好的打法。
		if raging and not hit.get("rage", {}).is_empty():
			var rage: Dictionary = hit.rage
			a.area = rage.area
			a.fx = rage.fx
			a.poise = rage.poise
			a.hook = rage.get("hook", a.hook)
			a.knockback = rage.get("knockback", a.knockback)
		segments.append(a)
	if segments.is_empty():
		# 一段判定都没读出来(没写 / 都不是对象: 读的时候已经报过): 动作照常播, 判定段不留 AttackDef 的默认数值(伤害 / 击退归零, 这一招打不出东西)
		var a := AttackDef.new()
		a.anim = def.anim
		a.duration = def.duration / speed
		a.cancel_from = def.cancel_from / speed
		a.cast_time = def.cast_time / speed
		a.cast_armor = def.cast_armor
		a.lunge = def.lunge * speed
		a.speed = speed
		a.damage = 0
		a.knockback = 0.0
		a.launch = 0.0
		a.down = 0.0
		a.hitstop = 0.0
		a.stun = 0.0
		a.skill = def.id
		a.magic = def.magic
		a.elements = elements.duplicate()
		a.super_armor = def.super_armor
		segments.append(a)
	var first: AttackDef = segments[0]
	for i in range(1, segments.size()):
		first.segments.append(segments[i])
	return first

## 判定段在 rank 级上的减益: {"name", "time": 持续几秒, "stats": {键: 数值}}; 这一段没有减益的是空字典
static func debuff(hit: Dictionary, rank: int) -> Dictionary:
	if not hit.has("debuff"):
		return {}
	var d: Dictionary = hit["debuff"]
	return {"name": str(d["name"]), "time": (d["time"] as SkillDef.Scaled).at(rank), "stats": _stats_at(d["stats"], rank)}

## 判定段在 rank 级上的异常状态: {"kind", "chance": 发动几率(%), "time": 持续几秒, "damage": 每秒掉攻击力的百分之几, "level": 异常等级(不写就没有)};
## 这一段没有异常状态的是空字典
static func ailment(hit: Dictionary, rank: int) -> Dictionary:
	if not hit.has("ailment"):
		return {}
	var a: Dictionary = hit["ailment"]
	var result := {
		"kind": str(a["kind"]),
		"chance": (a["chance"] as SkillDef.Scaled).at(rank),
		"time": (a["time"] as SkillDef.Scaled).at(rank)
	}
	if a.has("damage"):
		result["damage"] = (a["damage"] as SkillDef.Scaled).at(rank)
	if a.has("level"):
		result["level"] = (a["level"] as SkillDef.Scaled).at(rank)
	return result

## rank 级的增益: {"time": 持续几秒, "stats": 属性加成(键 -> 数值), "heal": 回 HP MAX 的百分之几, "elements": 增益带的属性攻击(任务 82, 没写是空的)}
static func buff(def: SkillDef, rank: int) -> Dictionary:
	return {
		"time": def.buff_time.at(rank),
		"stats": passive_stats(def, rank),
		"heal": def.heal.at(rank) if def.heals else 0.0,
		"elements": def.attack_elements,   # 属性攻击(任务 82): 带属性攻击的增益才不是空的
	}

## 被动技能(或增益)在 rank 级的属性加成: 键 -> 数值(四舍五入到整数以外的也保留, 用的时候再取整)
static func passive_stats(def: SkillDef, rank: int) -> Dictionary:
	return _stats_at(def.stats, rank)

## {键: Scaled} 在 rank 级上的数值: 键 -> 数值(四舍五入到整数以外的也保留, 用的时候再取整)
static func _stats_at(stats: Dictionary, rank: int) -> Dictionary:
	var result := {}
	for key in stats:
		result[key] = (stats[key] as SkillDef.Scaled).at(rank)
	return result

## 提示框里的数值, 每项 {label, text}(都已翻译): 现在是 rank 级的值, 括号里是下一级。
## 没学的(rank 0)显示 1 级和 2 级; 满级只有当前的值。
## 攻击技能按判定段来: 近身判定 / 飞行物列伤害, 持续区域再加持续时间和节拍, 召唤物列召唤的是谁、存在多久、同时几只;
## 带减益 / 异常状态的再各列一行
static func value_lines(def: SkillDef, rank: int, form: Dictionary = {}, gear_rank := 0) -> Array:
	var hits: Array[Dictionary] = form.get("hits", def.hits)
	var lines: Array = []
	var now := maxi(rank, 1)
	if def.type == SkillDef.Type.ATTACK:
		now += gear_rank
		var cap := def.max_rank + gear_rank
		var striking := 0
		for hit in hits:
			if hit["kind"] != AttackDef.Kind.SUMMON:
				striking += 1
		for i in hits.size():
			var hit: Dictionary = hits[i]
			if hit["kind"] == AttackDef.Kind.SUMMON:
				var target: MonsterDef = MonsterDB.monster(str(hit["monster"]))
				lines.append({"label": I18n.t("Summons"), "text": I18n.t(target.display_name) if target != null else str(hit["monster"])})
				lines.append({"label": I18n.t("Duration"), "text": _pair_secs(hit["time"], now, cap)})
				if int(hit["max"]) > 1:
					lines.append({"label": I18n.t("At most"), "text": I18n.f("%d at once", [int(hit["max"])])})
				continue
			var dmg: SkillDef.Scaled = hit["damage"]
			var label := I18n.t("Damage") if striking == 1 else I18n.f("Hit %d damage", [i + 1])
			lines.append({"label": label, "text": _pair(dmg, now, cap, "%d%%")})
			if hit["kind"] == AttackDef.Kind.FIELD and (form.is_empty() or hit.time.at(now) > hit.interval):
				lines.append({"label": I18n.t("Duration"), "text": _pair_secs(hit["time"], now, cap)})
				lines.append({"label": I18n.t("Interval"), "text": I18n.f("%s s", [I18n.num(float(hit["interval"]), 1)])})
			if hit.has("finish"):
				var ender: Dictionary = hit.finish
				lines.append({"label": I18n.f("Spend %s", [I18n.t(ender.mark)]), "text": finish_text(ender)})
			if hit.has("debuff"):
				lines.append({"label": I18n.t("Debuff"), "text": _debuff_text(hit["debuff"], now, cap)})
			if hit.has("ailment"):
				var text := _ailment_text(hit["ailment"], now, cap)
				if bool(hit["dot_crit"]):   # 这一段带的持续伤害会暴击(任务 78): 那一行末尾写上
					text += "  ·  " + I18n.t("can crit")
				lines.append({"label": I18n.t(AilmentDB.ailment(str(hit["ailment"]["kind"])).display_name), "text": text})
			# 背击 / 浮空的加成(任务 78): 写了的(这一级或者下一级不是 0)各列一行
			for pair: Array in [["back", "Back attack"], ["aerial", "Aerial"]]:
				var bonus: SkillDef.Scaled = hit[pair[0]]
				if bonus.at(now) != 0.0 or (now < cap and bonus.at(now + 1) != 0.0):
					lines.append({"label": I18n.t(pair[1]), "text": _pair(bonus, now, cap, "+%d%%")})
	elif def.type == SkillDef.Type.BUFF or def.type == SkillDef.Type.PASSIVE:
		if def.type == SkillDef.Type.BUFF:
			# 持续时间: 有属性加成 / 护盾 / 属性攻击(任务 82)的才有时限(只回血的放完就完了)
			if not def.stats.is_empty() or not def.shields.is_empty() or not def.attack_elements.is_empty():
				lines.append({"label": I18n.t("Duration"), "text": _pair(def.buff_time, now, def.max_rank, "%.0f s")})
			if def.heals:
				lines.append({"label": I18n.t("Restore"), "text": _pair(def.heal, now, def.max_rank, "%d%% of HP MAX")})
		# 护盾(增益的 / 被动的, 任务 81): 按盾值的写吸收多少, 按次数的(任务 80)写挡几下; 多层的再写层数(括号里都是下一级的);
		# 那一行怎么拼在 CharacterDB.shield_rank_text(常驻的接着写怎么来、待多久)
		for s in def.shields:
			lines.append({"label": I18n.t(CharacterDB.SHIELD_NAMES[s.kind]), "text": CharacterDB.shield_rank_text(s, now, def.max_rank)})
	# 属性攻击(任务 82): 增益在身上的时候 / 被动技能学了的时候, 人物的攻击带上这些属性
	if not def.attack_elements.is_empty():
		lines.append({"label": I18n.t("Attack Element"), "text": ItemDB.element_names(def.attack_elements)})
	for key in ItemDB.STAT_INFO:
		if def.stats.has(key):
			lines.append({"label": ItemDB.stat_name(key), "text": pair_stat(def.stats[key], now, def.max_rank, key)})
	return lines

## 减益在提示框里的那一行(已翻译): "名字: 属性 数值 (下一级), ...  ·  持续几秒 (下一级)"
static func _debuff_text(d: Dictionary, now: int, max_rank: int) -> String:
	var parts: PackedStringArray = []
	for key in ItemDB.STAT_INFO:
		if (d["stats"] as Dictionary).has(key):
			parts.append("%s %s" % [ItemDB.stat_name(key), pair_stat(d["stats"][key], now, max_rank, key)])
	return "%s: %s  ·  %s" % [I18n.t(str(d["name"])), ", ".join(parts), _pair_secs(d["time"], now, max_rank)]

## 异常状态在提示框里的那一行(已翻译): "几率  ·  持续几秒  ·  每秒百分之几"(括号里是下一级)。
## 几率是 100% 的不写(和 DNF 一样, 不写几率的 = 强制触发); 控制类的没有每秒伤害
static func _ailment_text(a: Dictionary, now: int, max_rank: int) -> String:
	var parts: PackedStringArray = []
	var chance: SkillDef.Scaled = a["chance"]
	if chance.at(now) < 100.0:
		parts.append(_pair(chance, now, max_rank, "%d%%"))
	parts.append(_pair_secs(a["time"], now, max_rank))
	if a.has("damage"):   # 只有持续伤害带每秒伤害
		parts.append(_pair(a["damage"], now, max_rank, "%d%% / s"))
	# 这一种异常挂着的时候改什么(任务 83): 破甲的防御降低、霜冻 / 石化 / 失明 / 诅咒带着的属性(和减益那一行同一个写法)
	var kind := AilmentDB.ailment(str(a["kind"]))
	if kind.defense > 0.0:
		parts.append(I18n.f("Defense -%d%%", [roundi(kind.defense)]))
	for key in ItemDB.STAT_INFO:
		if kind.stats.has(key):
			parts.append("%s %s" % [ItemDB.stat_name(key), ItemDB.format_stat(key, float(kind.stats[key]))])
	return "  ·  ".join(parts)

## 空中技能在提示框里的那一行(已翻译; 没有配 air 的技能是空数组): 地上放的技能和别的一样, 不写这一行
static func air_line(def: SkillDef) -> Array:
	if not def.usable_in_air():
		return []
	if def.air == SkillDef.AIR_ONLY:
		return [{"label": I18n.t("Only usable in the air"), "text": I18n.t("cannot be cast on the ground")}]
	if not def.air_form.is_empty():
		var text := I18n.t("Hover and hook foes upward")
		if def.air_form.has("fan"):
			text = I18n.t("Hover and fire a descending fan")
		elif def.air_form.has("recoil"):
			text = I18n.t("Recoil and spike foes down")
		elif def.air_form.has("pierce"):
			text = I18n.f("Dive through up to %d foes", [int(def.air_form.pierce)])
		return [{"label": I18n.t("Aerial form"), "text": text}]
	var how := I18n.t("falls as usual while casting")
	if def.air == SkillDef.AIR_HOVER:
		how = I18n.t("hangs in the air while casting")
	elif def.air == SkillDef.AIR_LAND:
		how = I18n.t("drops to the ground while casting")
	return [{"label": I18n.t("Usable in the air"), "text": how}]

## 一个数值的 "现在 (下一级)"。fmt 是带一个占位符的显示文字(翻译键; 纯数字的不用翻译)
static func _pair(s: SkillDef.Scaled, now: int, max_rank: int, fmt: String) -> String:
	var text := I18n.f(fmt, [s.at(now)])
	if now < max_rank:
		text += "  (%s)" % I18n.f(fmt, [s.at(now + 1)])
	return text

## 持续几秒的 "现在 (下一级)": 每个值各自看, 整秒写整数, 带小数的写到小数点后一位(每级只涨零点几秒的减益, 不然括号里外看着一样)
static func _pair_secs(s: SkillDef.Scaled, now: int, max_rank: int) -> String:
	var text := _secs(s.at(now))
	if now < max_rank:
		text += "  (%s)" % _secs(s.at(now + 1))
	return text

static func _secs(v: float) -> String:
	return I18n.f("%s s", [I18n.num(v, 0 if v == floorf(v) else 1)])

## 一项属性加成的 "现在 (下一级)"(按属性的写法, 见 ItemDB.format_stat); 到顶了只有现在的。特性表的效果(TraitDB.effect_text)也用它
static func pair_stat(s: SkillDef.Scaled, now: int, max_rank: int, key: String) -> String:
	var text := ItemDB.format_stat(key, s.at(now))
	if now < max_rank:
		text += "  (%s)" % ItemDB.format_stat(key, s.at(now + 1))
	return text

