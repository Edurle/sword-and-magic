extends Node
## 截图脚本(需要显示环境), 用于人工检查画面:
##   godot --path . --fixed-fps 60 --disable-vsync res://tests/capture.tscn -- --out=/tmp/sam_shots
## (--disable-vsync: 窗口被遮挡时垂直同步会阻塞主循环, 导致截图卡住)
## 只拍某一组的时候加 -- --part=quests(任务和成就)/ jobs(职业和特性)/ clear(通关重置技能冷却)/ events(奇遇房的事件)/ resources(资源接入)/ world(大陆地图和城镇的九个街区)/ shields(护盾)/ heat(温度 / 过热)/ sigils(魔法纹章)/ will(战意)/ art(生成的美术)/ look(人物占画面高度的 40%)/ spine(Spine 骨骼动画)/ combo(连击数和暴击的伤害数字)/ town(任务 57 生成的城镇: 九个街区都换上生成的图)/ digits(数字字库: 伤害数字和连击数用 0 ~ 9 的图拼)/ panel(右上角状态面板的开关: 地牢里按 F3 收起来 / 放回来、选项窗口里的开关)/ camera(镜头的死区: 大房间里人物在镜头中心周围的死区里走动时镜头不动)/ minimap(地城小地图: 一个房间一个方块紧挨着排, 相通的直角相连, Boss 房红 / 精英房橙)/ area(纵轴判定: 攻击 / 技能在地上的范围碰到人物 / 怪物脚底的受击圆才打得着)/ ai(怪物的走位: 站位、包抄 / 绕后、远程怪斜着退、招窄的凑回去出手)/
## reach(纵轴判定的收尾: 陷阱碰到受击圆就算、职业表的受击圆)/ still(一张图的怪物的两条规则: 悬空的怪被打倒 / 死了掉到地上、不走的怪)
## 会依次摆好几个场景并各截一张图, 然后自动退出。
##
## 1~5 是城镇的几个街区(广场 / 西巷 / 北区 / 南街, 纵深各不相同; 右上角是城镇小地图), 2b 是城镇小地图(鼠标停在西巷的方块上:
## 白边, 面板下面写着它的名字、通向的大陆和商店), 6~7 是换街区途中镜头滑动
## (去一样深的东门 / 去更浅的西巷), 8~9 是大地图(世界地图 -> 点一个大陆放大成它的大陆地图 -> 点地牢的图片; 刚开局什么都没通关 / 通关过几档之后),
## 10 是从大地图进地牢时的黑屏过渡(写着地牢和难度),
## 12b 是怪物头顶的信息(等级 + 名字 + 生命条: 被打过 / 鼠标停在上面才显示, 名字按等级差上色, 精英绿名),
## 15c 是 Boss 的大血条(三层, 上面几层先掉), 15d 是精英房(绿名、出场横幅、打中之后的大血条),
## 11~16 是地城(固定种子, 布局可复现; 11b / 11c 是最大的那个房间里镜头跟着人走(清版 / 调试绘制), 11d 是走过几个房间之后的小地图,
## 11e / 11f 是最大的地牢里怪最多的大房间(按房间大小刷怪; 清版 / 调试绘制),
## 15b 是 3 x 2 的 Boss 房缩小镜头看全貌; 16 是通关: 通关横幅(只报 2 秒多)和结算画面(这一趟的用时 / 经验 / 金币 / 升级 / 捡起来的战利品,
## 再打一次 / 选择地下城 / 回城; 16b 是通关以后开着物品栏窗口: 结算画面压在它上面), 17~23 是碰撞规则的场景(单房间布局, 没有门; 17b / 17c 是普通攻击连击的第二、三段, 17d 是强制取消: 普攻第一段之后接震地波,
## 17e 是霸体: 挑飞打在一直霸体的 Boss 身上, 它不飞、闪黄、身上泛黄光),
## 17f 是倒地: 连击第三段把食人魔挑飞, 落地之后它躺在地上; 17g 是人物被食人魔打倒(状态面板写着 downed),
## 17h 是起身无敌: 人物躺着起来的时候半透明地闪、棒子从身上穿过去(调试绘制: 包围盒外套着白框),
## 17i 是暴击(数字变红、放大——32 号, 任务 56 之前是更橙的 28 号; 上面一行 CRITICAL), 17j 是 Miss(剑扫过回避率拉满的幻影史莱姆却落空, 调试绘制里有灰色的叉; 状态面板记着 Missed 1),
## 17k 是人物的回避(史莱姆咬了个空, 绿色的 Miss, dodged 1),
## 17l 是冲刺(双击并按住方向键: 冲刺的循环动画, 状态面板写着 dashing), 17m 是跑攻(冲刺中按 J: 往前一记斩), 17n 是前冲跳跃(冲刺中按空格, 人还在空中),
## 17o ~ 17t 是近身判定 = 放出去的一个不动的判定区(Strike): 人物的普攻打在食人魔身上(清版 / 开着调试绘制: 青色的包围盒是出招那一刻冻住的身体, 剑伸到框外, 红色 = 判定区)、
## 跑攻时判定区留在起手的地方(人冲到了它前头)、食人魔的普攻(清版 / 调试绘制: 它的包围盒不跟着狼牙棒变)、空中攻击(判定区停在放出来那一刻的高度, 人在往下落),
## 24~27 是物品栏 / 纸娃娃 / 快捷栏(城镇), 24b 是底部那一排(快捷栏 | 生命值 / 法力值 / 特殊能力条 | 技能栏),
## 24c 是特殊能力不够时技能栏的格子变暗 + 提示框里的消耗 + 头上飘着原因, 24d 是没有特殊能力的职业(职业表里去掉每一档的 special, 只有两
## 24e ~ 24j 是商店(南街的商人旁边按 X——新人物在这儿有任务能接, 先开出说话的面板, 点它的 Shop——开杂货铺: "买"的一页 / "卖"的一页(货单用滚轮滚、鼠标停在一行上的提示框)/ 卖稀有装备的确认框 / "回购"的一页,
## 西巷铁匠开的铁匠铺(货多), 从物品栏窗口里把东西拖到商店窗口上, 24k 是鼠标停在货单最后一行上: 提示框翻到鼠标上面(往下放会压到窗口带的底边)),
## 28~29 是地城里关着 / 开着物品栏(和 HUD 的位置关系),
## 30~32 是掉落(清场后地上的东西散开、走到旁边的高亮和 X 键帽、Boss 房里史诗 / 传说的光柱; 30b / 30c 是地上的金币堆和走过去捡起来时飘的 +N G;
## 30d ~ 30i 是可破坏物(单房间: 木箱 / 罐子 / 木桶 / 石头站成一排、木箱挨过一下的裂纹、不挡路的骨堆, 人物一招扫过去碎片飞起来 + 掉落弹出来,
## 落定之后地上的东西、开着调试绘制看剩下的石头的受击框(粉色, 写着还剩几下); 30h / 30i 是按地牢的配置摆的: forest_trail 的一个房间缩小了拍, 让开门口和怪物的堆,
## 30i 开着调试绘制)),
## 33~34 是把稀有装备拖出物品栏时的丢弃确认框、城镇里扔在地上的东西,
## 技能 / 人物属性 / 物品栏 / 商店 / 结算画面的窗口都能抓着标题拖(UiWindow): 松开时贴到最近的屏幕角、位置记进设置文件, 按在哪个窗口上哪个就提到最前;
## 左上角的说明面板和右上的两块面板(地牢的状态面板 / 城镇小地图)被开着的窗口压到哪一行, 那一行就先收起来(HUD._yield_to_windows; 一行都不剩的时候整块面板收起来);
## 屏幕中央的横幅夹在左上角的面板和结算画面之间(308 ~ 364), 画在所有窗口的上面、提示框的下面; 11g ~ 11l 那几张缩小镜头拍整个房间的用 HUD.set_panels_hidden 把三块面板整个收起来;
## 59 之前的老镜头里成就像早就达成过一样(_attain_all): 那些镜头不是拍成就的, 成就的飘字 / 横幅只会挡着要拍的东西
## 35~36 是技能树窗口(城镇里刚开局 / 地牢里等级高、学了大半; 窗口里只露 4 行(320 x 240 的视口), 第 5 行要滚才看得到——35b 是滚到第 5 行, 右边是滚动条; 36b 是技能树里的强制技能和它的提示框, 36c 是提示框里的"击倒"一行, 36d 是提示框里的"速度"一行(波动斩跟施放速度),
## 36e ~ 36g 是放出去的东西的提示框: 持续区域(每一下的伤害 / 持续时间 / 间隔 / 减益)、召唤物(谁 / 多久 / 同时几只)、空中技能(多一行 Usable in the air)、带属性和异常状态的技能(36h / 36i: 多一行属性、异常状态的几率 / 持续几秒 / 每秒百分之几)), 37 是放攻击技能(技能栏的冷却、MP 条、特效),
## 37b 是用指令放技能(点一下方向键再按攻击键; 提示框里的"指令"一行在 35 / 53 里), 37c 是施放带霸体的技能(挨了一下照样放完),
## 38 是增益技能(放的时候脚下的光环、物品栏上方的增益图标和提示框), 39 是重置确认框, 40 是多段技能开着调试绘制(判定框),
## 40b ~ 40f 是技能放出去的东西(单房间): 飞行物飞到半路、持续区域和它留在怪头顶的减益、两只召唤物自己上去打怪、空中技能(人悬在空中出招)、开着调试绘制的飞行物和区域,
## 40g ~ 40l 是怪物的招(单房间): 两段的普攻、首领出旋风斩(头顶飘技能名)、远程怪吐孢子弹、脚下的孢子爆发和留在人物身上的减益、魔法型的怪留下的减速、
## 开着调试绘制的旋风斩判定框 / 飞行中的石头 / 震地的区域,
## 40m ~ 40q 是属性强化 / 抗性、异常状态(单房间): 怪物头顶的状态图标和中招的名字(鼠标停在上面写出名字和还剩几秒)、人物中了眩晕 / 冰冻 / 束缚 + 灼烧、
## 火属性的技能打在抗火和不抗火的两种怪身上, 41b 是人物属性窗口里的属强 / 属抗 / 异常抗性(城镇), 44c 是带属强 / 属抗的装备(星蓝宝石)的提示框,
## 11g ~ 11i 是刷怪的进阶(测试用的地牢里的 3 x 2 大房间): 怪按单元分堆(缩小镜头看全貌)、开着调试绘制看每一堆的范围(淡蓝色的框)、
## 近看一堆(远程的孢子史莱姆站在后半边), 15e 是精英房 = 固定 2 只精英 + 一群小怪(地牢的 elite_count); 右上角状态面板的右列多了一行怪物值(用了的 / 房间的),
## 11j 是 3 个房间的地城(8 x 6 的网格: 以前常常兜底, 现在是起点房 → 中间的房间 → Boss 房, 从网格的这一头走到那一头; 右上角的小地图里 S 和 B 在两头),
## 11k / 11l 是上下左右都挨着别的房间的 3 x 3 大房间缩小了拍: 障碍按地面的面积算(比按单元数多一倍)、先定怪物的堆再摆障碍、
## 门口的留空按房间的大小放大(11l 开着调试绘制: 淡紫色的框 = 每扇门内侧的留空, 淡蓝色的框 = 怪物的堆, 障碍都不在这两种框里),
## 41 是人物属性窗口(城镇, 穿着带四维的装备; 它压着左上角说明面板的后几行 -> 那几行收起来), 41c 是城镇里三个窗口都开着,
## 41d 是抓着人物属性窗口的标题把它拖到右上角(压到城镇小地图的面板 -> 面板里的内容收起来),
## 42 是地牢里技能 / 人物 / 物品栏三个窗口同时开着, 42b 是技能窗口被拖到另外两个窗口上面(提到最前, 压着它们; 两块角上的面板让位), 43 是升级的瞬间(光环、飘字、经验条),
## 44 是装备等级不够时物品提示框里的红字, 44b 是带暴击 / 命中 / 回避 / 施放速度的装备(猎鹰之戒)的提示框, 45 是从西巷的翠门走进去时打开的大地图(直接开在翠郁大陆的大陆地图上; 点了没解锁的难度, 红字提示),
## 46 是大陆地图上鼠标停在一个地牢的图片上(白框)、选中的是另一个(金框), 47 是王者难度的地牢(说明面板里写着难度),
## 48~53 是按一下 F2 换成简体中文之后的几个场景(广场、西巷的门牌、大地图、地牢、Boss 房的头顶信息和大血条(51b)、通关结算画面(51c)、中了异常状态的人物和怪物头顶的图标(51d)、物品栏的提示框、技能 / 人物窗口、
## 技能窗口里持续区域 / 召唤物的提示框(53b / 53c)、带属性和异常状态的提示框(53d)、人物属性窗口里的属强 / 属抗(53e)、商店(52b)):
## 检查中文能显示、没有漏翻的地方。
## 54 ~ 54e 是选人界面(游戏的主场景): 有一个角色(一排四个角色栏里选中的那一栏写着名字 / 职业 / 等级 / 经验 / 通关过几个地牢, 选中的按钮是 GAME START)、
## 删除角色的确认框、没有角色(一排空的角色栏, 选中的那一栏写着怎么开始), 和中文的这两张(54d / 54e)。
## 55 ~ 55k 是系统菜单(Esc)和选项窗口: 菜单(选项 / 返回角色选择 / 退出游戏)、选项的 Game 页(语言、技能指令输入、卖稀有及以上先确认、状态面板——任务 60 起的第三个开关, 窗口也为了它从 450 高加到 512)、Keys 页(每个动作两格键位)、
## 点一格键位等着按键、把 I 绑到攻击之后(和物品栏的键交换, 状态行写着)、地牢里返回角色选择的确认框(多一句"这一趟不要了")、用指令放技能时头上飘的 +N MP、
## 改了键之后说明面板里的键帽; 中文的是 55i ~ 55k(菜单、两页)。
## 55l 是选人界面只通关过一个地牢(单数: 1 dungeon cleared; 20 级的经验上了四位数, 带千分位),
## 55m ~ 55o 是数字的写法跟着语言走(只是拍这三张: 把简体中文的 numbers 临时换成千分位 . 小数点 ,; 拍完恢复真正的语言列表):
## 人物窗口的经验行和屏幕底下的经验条(55m)、技能提示框里的秒数(55n)、商店窗口的金币(55o)。
## 屏幕最底下那条经验条在每一张图里都有(选人界面的除外: 那里还没有游戏)。
## 56 ~ 56c 是人物窗口里多出来的 HP Regen / MP Regen 两行(没有加成 / 戴着一只加回复量的戒指 / 中文)。
## 57 ~ 57k 是装备的进阶: 物品栏窗口里锁着的第 4 行和它的提示框(57, 中文 57j)、强化过的装备的提示框(名字前带等级、强化的加成、耐久; 57b)、套装的那一块(57c)、
## 磨损了的装备(57d)、用了扩充券之后(57e)、铁匠铺多出来的三个页——修理(57f)、强化(57g, 中文 57k)、可能损坏的那一步的确认框(57h)、分解(57i)。
## 58 ~ 58j 是消耗品的效果和花金币重置技能: 杂货铺多卖的蓝药 / 解异常的药 / 三种药水 / 两本书(58, 鼠标停在小瓶蓝药上; 58b 滚到下面停在力量药水上)、
## 物品栏窗口里铁皮药水的提示框(58c)、喝了三种药水和免疫棱镜之后物品栏上面的状态条和人物泛着的霸体黄光(58d)、用了升龙斩秘籍(58e)、
## 技能窗口的重置——第一次免费的确认框(58f)、重置过一次之后按钮上的价钱(钱不够是灰的; 58g)、要花钱的那一次的确认框(58h)、中文的杂货铺里的免疫棱镜(58i)和重置的确认框(58j)。
## 1~47 用英文拍(上面的说明是按英文写的): 开头把语言定成英文, 不跟着上次玩的时候选的语言变; 最后几张再换成中文。
## 11b / 11c / 11d / 11e / 11f / 12b / 15b / 15c / 15d / 17b / 17c / 17d / 17e / 17f / 17g / 17h / 17i / 17j / 17k / 17l / 17m / 17n / 24b / 24c / 24d / 24e / 24f / 24g / 24h / 24i / 24j / 30b / 30c / 36b / 36c / 36d / 36e / 36f / 36g / 36h / 36i
## / 11g / 11h / 11i / 15e / 17o / 17p / 17q / 17r / 17s / 17t / 37b / 37c / 38b / 40b / 40c / 40d / 40e / 40f / 40g / 40h / 40i / 40j / 40k / 40l / 40m / 40n / 40o / 40p / 40q / 41b / 44b / 44c / 51b / 51c / 51d / 52b / 53b / 53c / 53d / 53e
## / 11j / 11k / 11l / 54b / 54c / 54d / 54e / 2b / 30d / 30e / 30f / 30g / 30h / 30i
## / 35b / 41c / 41d / 42b / 16b / 24k / 55b / 55c / 55d / 55e / 55f / 55g / 55h / 55i / 55j / 55k / 55l / 55m / 55n / 55o
## / 8b / 8c / 8d / 8e / 56b / 56c / 57 / 57b / 57c / 57d / 57e / 57f / 57g / 57h / 57i / 57j / 57k
## / 58 / 58b / 58c / 58d / 58e / 58f / 58g / 58h / 58i / 58j
## / 59 / 59b / 59c / 59d / 59e / 59f / 59g / 59h / 59i / 59j / 59k / 59l / 59m / 59n / 59o / 59p / 59q / 59r / 59s / 59t
## / 60 / 60b / 60c / 60d / 60e / 60f / 60g / 60h / 60i / 60j / 60k / 60l / 60m / 60n / 60o
## 59 ~ 59t 是任务和成就: 南街的商人头顶的感叹号和身边的说话键(59)、说话面板(接任务 59b / 交任务 59h)、左上角的追踪栏(59c 城镇里 / 59g 地牢里)、
## 任务手册的三页(进行中 59d / 可接 59e / 成就 59f, 达成了几个之后 59l)、交了任务之后头顶的飘字(59i)、达成成就的飘字(59j: 任务的两句 + 得的 SP + 升级, 一句一行)
## 和换称号的横幅(59k)、放弃任务的确认框(59m)、过了等级的主线的"完成过去的任务"按钮(59n)、点了之后(59o)和那一串飘字(59t, 收起手册拍);
## 大地图上因为任务锁着的区域(59p); 59q ~ 59s 是中文的(任务手册 + 追踪栏、和卫兵说话的面板、大地图上的锁因)。
## 60 ~ 60o 是职业和特性: 选人界面一排四个角色栏(三个有角色: 名字 / 职业 / 等级 / 经验 / 通关, 一个空着; 60)、创建角色(起名 60b / 选基础职业 60c)、
## 中文的选人界面和创建角色(60d / 60e)、人物窗口(标题是人物的名字, 第一行是职业; 60f)、任务手册里转职任务的奖励(多一段"转职为 ...", 标题旁多了 Traits; 60j)、
## 特性窗口(点一行学一级: 名字 / 等级 / 效果 / 这一级要几点; 60h)和它的重置确认框(60i)、交了转职任务之后头顶的飘字(60k)、觉醒的横幅(60l)、
## 觉醒之后的技能树(天生具备的技能 1 级、指令锁着的小锁和提示框里多出来的一行; 60g)、升级带的 TP(60m); 60n / 60o 是中文的特性窗口和技能提示框里的那一行。
## / 61 / 61b / 72 / 72b / 72c / 72d / 72e / 72f
## 61 / 61b 是通关重置技能冷却: Boss 房里刚放了两个技能(技能栏的两格盖着冷却的遮罩和秒数、法力值条少了一截; 61),
## 清空之后(通关横幅 + 结算画面, 遮罩没了、法力值条满了; 61b)。
## 62 ~ 62k 是奇遇房的事件(只拍这一段: 命令后面加 -- --part=events; 用的是只允许一种事件的测试地牢, 每间奇遇房抽到的一定是那一件; 清版):
## 歇脚点的商人(柜台 + 头顶的名字 + 人物站在旁边时的 X 键帽, 进房间时的横幅写着 EVENT · Rest Stop; 62)、地牢里按 X 开的商店(旅行补给, 62b)、
## 奇遇房正中的宝箱(62c)、两招打碎之后掉一地的东西和金币(62d)、治疗之泉用了一次之后(头顶飘 +N HP / +N MP, 泉暗下去; 62e)、
## 赌一把的幸运罐(横幅 + X 键帽, 62f)和它的三种结果(赢: 东西和金币撒在罐子脚边、头顶飘花掉的 -N G, 62g; 输: -N G 和上面的 -N HP, 62h;
## 什么都没有: -N G 和上面一句 Nothing happened..., 62i)、中文的商人和治疗之泉(62j / 62k)。
## 63 ~ 63v 是资源接入(只拍这一段: 命令后面加 -- --part=resources)。前半是配置里真的写着的: 城镇北区的背景图(任务 57 生成的)和一块带画面的木牌(三块面板收起来; 63)、
## 东门通往 Absus 的门(区域自己配的画面——任务 57 起七个大陆都配了生成的图; 人物站在门跟前; 63b)、毒沼泽的背景图(普通房间 63c / Boss 房 63d)、女巫实验室里带画面的石柱(63e)、
## 补给箱(没挨过 63f / 挨了一下换成裂开的图 63g)、尖刺陷阱(待机 63h, 旁边是没有画面的针陷阱 / 弹着的时候人物站在上面挨了一下 63i)、
## 特效表里的五种(打中 63j / 暴击 63k / 落空 63l / 死了 63m / 升级 63n)、地上的掉落图和金币堆(63o)、从掉落图上裁出来的图标和提示框(63p)、
## 选项窗口里的三条音量(63q, 中文 63r)。后半是真的配置里没写、探针临时塞进去拍完读回的: 特效表里的 swing(挥砍换成表里那一段, 63s)、
## 整套皮肤——字体 / 面板和按钮的九宫格图 / 状态条的填充图(开着物品栏窗口 63t, 选项窗口 63u; 字体是占位的, 字是方块)、世界地图的底图(63v)。
## 64 ~ 64n 是大陆地图和城镇的九个街区(只拍这一段: 命令后面加 -- --part=world)。榆渡城九个街区: 广场在正中, 四条街通向四方, 四个角上是四座门坊, 每个大陆一扇晶门;
## 世界地图上七个大陆围着城镇, 点一个放大成它的大陆地图(底图 + 每个地牢一张图片 + 左上角的 World map)。翠郁大陆的大陆地图(新人物: 第一个地牢选着, 其余的锁着;
## 底图和八张图片是任务 52 生成的, 别的六个大陆还是程序画的; 64)、
## 点了还没到等级的焦热大陆(每张图片上都是锁, 下面红字写还差几级; 64b)、满级人物的 Strum 大陆地图(通关过的边框是那一档难度的颜色, 在地图上点了最后一个, 列表滚到底; 64c)、
## 点了 World map 回到世界地图(选中的大陆还选着, 七个大陆都开着; 64d)、从霜门坊的霜门进来(直接开在凛冬大陆的大陆地图上; 64e)、
## 探针临时塞进去的图(大陆地图的底图 64f, 地牢的图片 64g——拿道具的图标顶替; 拍完读回真的)、城镇小地图(九个方块, 鼠标停在霜门坊上; 64h)、
## 东门(通往 Absus 的晶门; 64i)、四座门坊(霜门 64j / 天门 64k / 烬门 64l / 荒门 64m)、中文的城镇小地图(64n)。
## 九个街区都是任务 57 生成的背景和摆设(和 73 那一组是同一套画面, 这里三块面板开着、人物站在开局的落点上); 晶门的画面是生成的拱门(2 倍的图写 scale 0.5), 画面的底下是程序画的门洞: 门洞里的光和门牌的边是通向的那个大陆的颜色; 人物 288 高之后连最浅的西巷的门牌也探进左上角的说明面板, 所以四扇都整块往右挪到面板外面(Portal.sign_rect 按压没压到现算)。
## / 64 / 64b / 64c / 64d / 64e / 64f / 64g / 64h / 64i / 64j / 64k / 64l / 64m / 64n / 75 / 75b / 75c / 75d / 75e / 75f / 75g / 75h
## 65 ~ 65k 是护盾(只拍这一段: 命令后面加 -- --part=shields; 任务 54 起是盾值固定的吸收盾——挨打先从盾值里扣, 扣完就碎; 拍场面的那几张把三块面板收起来——人物 288 高之后头顶的飘字和怪物头顶的图标都在右上面板的后面)。前半的护盾是直接挂上去的:
## 人物带着物理护盾挨食人魔的狼牙棒(不硬直不击飞、闪霸体的黄、身上泛黄光, 伤害全被盾吸收——HP 不掉、头顶飘护盾颜色的 -N, 状态条上的护盾图标被吃掉一截、角上是剩下的盾值; 65)、
## 带着魔法护盾挨诅咒史莱姆的魔法攻击(人物并没有霸体, 这一下照样不硬直, 身上泛魔法护盾那种颜色的光, 同样全被吸收; 65b)、
## 一排带着护盾的怪(一直有的图标填满、没有秒数 / 定时的挨过一下、图标被吃掉一截 / 两种都带着, 鼠标停在最后一只上写出名字、盾值和秒数; 65c);
## 后半是探针临时塞进配置、拍完读回真的(只做机制, 真的配置里没有带护盾的技能 / 道具): 技能窗口里带物理护盾的战吼学到 5 级的提示框(多一行 Physical Shield, 括号里是下一级的盾值; 65d)、
## 只有魔法护盾的增益的提示框(持续时间和护盾两行; 65e)和中文的它(65f)、一瓶带魔法护盾的药水的提示框(护盾的名字和盾值; 65g)、放完这两个增益(状态条上两个增益图标 + 两个护盾图标, 角上是盾值; 65h)、
## 中文的一排带护盾的怪(65i); 末尾两张是新加的: 物理护盾被狼牙棒打碎(头顶飘 Physical Shield broken 和被吸收的数字, 溢出去的是伤害数字, 状态条上那个图标没了; 65j)、
## 怪物的盾挨了人物一下(伤害全被吸收, 头顶飘护盾颜色的数字, 鼠标停在它身上写出剩下的盾值; 65k)。
## 66 ~ 66i 是温度 / 过热(蒸汽师的特殊能力条, 只拍这一段: 命令后面加 -- --part=heat): 加成区(90 度: 底部第三条是温度, 条上两道细线是档位的分界,
## 一刀砍在史莱姆身上是 ×1.5 的伤害; 66)、过热(温度到了 100: 头顶飘 Overheated, 那条填满、换成过热的红橙色, 左边写 Overheated 右边写还剩几秒,
## 技能栏三格都暗了, 姿势一行写着 (overheated), 蒸汽弹还在飞; 66b)、过热中的普通攻击(×2 的伤害; 66c)、过热中按技能键(放不出来, 头顶红字 Overheated; 66d)、
## 退热(头顶飘 Cooled down, 那条换回温度的样子; 66e)、选人界面的创建角色(三张职业卡片, 选中的是蒸汽师和它的说明; 66f)和中文的它(66g)、
## 技能窗口里蒸汽弹的提示框(66h)、中文的过热(66i)。
## 67 ~ 67j 是魔法纹章(女巫师的职业机制, 只拍这一段: 命令后面加 -- --part=sigils; 人物是女巫师, 纹章是直接给的): 带着两枚纹章(火 / 光)放冰霜弹
## (飞行物在飞, 物品栏上方那一排多了第三枚——冰的; 底部只有生命值 / 法力值两条, 技能栏是她自己的五个占位技能 + 升龙斩; 67)、三枚纹章时火弹的提示框
## (MP 10 (+2), 加价是红字; 多一行 Sigil  Fire; 67b)、只有一枚时强力法术的提示框(Sigils  Needs 2 sigils · 1 held 红字, 技能栏那一格暗着; 67c)、
## 纹章不够按了强力法术(放不出来, 头顶红字 Needs 2 sigils; 67d)、强力法术放出来(身上的三枚全消耗: 头顶飘 Sigil burst · Fire · Ice · Light,
## 开着它的持续区域(以人物为中心的椭圆), 那一排空了; 67e)、技能窗口滚到第 6 行(女巫师自己的五个技能 + 强力法术的提示框: All sigils · 2 held 绿字; 67f)、
## 选人界面的创建角色(四张职业卡片, 选中的是女巫师; 67g)、中文的火弹的提示框和那一排的图标(67h)、中文的强力法术(两枚火: 纹章爆发 · 火 x2; 67i)、
## 中文的选人界面(67j)。
## 68 ~ 68k 是战意 / 渴战 / 虚弱(女战士的职业机制, 只拍这一段: 命令后面加 -- --part=will; 人物是女战士, 战意是直接给到那么高的):
## 战意 70(底部第三条是战意, 玫瑰红; 砍在史莱姆身上涨了 10; 68)、把条打满的那一刀当场进渴战(那条换成深红, 左边写 Bloodthirst 右边写还剩几秒,
## 头顶飘 Bloodthirst, 姿势一行写着 (bloodthirsty); 68b)、渴战中再砍一下(×1.5 的伤害数字、人物头顶 +N HP 的吸血; 68c)、渴战中的人物窗口
## (攻击速度 / 移动速度两行多出渴战的加成, 绿字; 68d)、渴战结束进虚弱(那条换成灰蓝、从满往空退, 左边写 Weakened, 头顶飘 Weakened, 姿势 (weakened); 68e)、
## 虚弱中砍一下(×0.5 的伤害数字, 那条退了一截; 68f)、虚弱结束(头顶飘 Recovered, 那条换回 Battle Will 0 / 100; 68g)、选人界面的创建角色
## (五个基础职业, 卡片变窄了、一排还是那么宽, 选中的是女战士; 68h)和中文的它(68i)、中文的渴战 / 虚弱(68j / 68k)。
## 69 ~ 69k 是生成的美术(任务 52 的试验, 只拍这一段: 命令后面加 -- --part=art; 配置里真的写着的): 集市广场(69)和西巷的民房(69b)——
## 这两张的城镇画面任务 57 重出过了(和 73 那一组是同一套, 九个街区挨个看用 --part=town), 69 ~ 69k 留着是为了后面那几张地牢里的: 孢子温室 / 毒沼泽的背景和三种可破坏物(三块面板收起来; 69 ~ 69b 也收起来)、满级人物看翠郁大陆的大陆地图(通关过的边框是那一档难度的颜色, 鼠标停在静谧之湖上; 69c)和中文的它(69d)、
## 孢子温室一屏大的房间(生成的背景图, 地上摆着这个大陆的三种可破坏物: 陶花盆 / 玻璃培养罐 / 缠藤的木箱; 面板开着 69e、收起来 69f)、
## 镜头放大 3 倍近看木箱(面板收起来; 左边一个没挨过打的作对照, 人物右边那个挨两下: 都还没挨过 69g、挨了一下换成挨过打的图 69h、第二下打碎——碎的特效 69i)、
## 毒沼泽一屏大的房间(生成的背景图; 69j)、
## 孢子温室两屏宽的房间(这种大小还没有背景图, 仍是程序画的; 69k)。
## 是后来加的, 跟在编号相近的那张后面, 原有截图的编号不变。
## 70 ~ 70d 是人物占画面高度的 40%(只拍这一段: 命令后面加 -- --part=look): 拿 assets/sprites/magic_girl/magic_main.png 这张立绘顶替人物(高 288, 画面高度的 40%), 看它和房间 / 城镇 / 怪的比例——
## 70 是集市广场(任务 57 生成的背景和摆设, 人物站在开局的落点上、导师和守卫中间)、70b 是收起全部面板和说明面板的同一个画面(真正玩的时候的样子)、
## 70c 是孢子温室一屏大的房间(生成的背景; 左边培养罐 / 木箱两个可破坏物, 右前方一只史莱姆, 右边食人魔首领)、70d 是开着调试绘制的同一个房间(格线 / 包围盒 / 门洞)。
## 71 ~ 71l 是人物 / 怪物的画面换成 Spine 骨骼动画(任务 53; 只拍这一段: 命令后面加 -- --part=spine; 要装着 Spine 的运行库, 没装时这一组跳过)。
## 真的配置里没有写 Spine(占位精灵图照旧): 这里临时把剑士和史莱姆换成 tools/gen_placeholder_spine.py 生成的两份占位骨架(人物是 288 高的方块小人、
## 手里一把剑; 史莱姆是会压扁 / 弹起的软块), 拍完读回真的。71 是集市广场(Spine 的剑士站在生成的摊位 / 榆树 / 路灯中间)、
## 71b 是单房间(Spine 的剑士朝右站着、左边 Spine 的史莱姆、右边精灵图的食人魔作对照)、71c 是朝左跑(画面的节点 scale.x 取负)、
## 71d 是连击第三段挥到一半(动画给 weapon 槽位打了换图的帧: 这一刻手里是矛)、71e / 71f 是装备的外观(镜头放大 1.5 倍: 穿上写 spine 的铁剑——手里的图钉成斧 / 整套皮肤换成矛)、
## 71g 是调试绘制(画出骨架和量出来的受击框; 运行库只在场景树开着"显示碰撞形状"时才画骨架, F1 一起开关)、71h 是倒地(人物躺在 down 的末尾, 史莱姆被挑飞后躺成一片; 受击框不比倒下之前矮)、71i 是冰冻(停在这一帧、染冰蓝色, 状态条上有图标)、
## 71j 是不用做场景的怪(带着场景的 / 不做场景的 / 不做场景的召唤物, 和人物站一排)、71k 是物品栏窗口(人物是 Spine 时纸娃娃不画: 装备格子中间空着)、
## 71l 是转职换骨架(那一档写了自己的骨架就当场换: 探针给剑神配了史莱姆的骨架)。
## 72 ~ 72f 是连击数和暴击的伤害数字(任务 56; 只拍这一段: 命令后面加 -- --part=combo)。72 是单房间、面板都开着: 人物朝右对最前面一格里的史莱姆连按三下 J,
## 第三下打中之后右上角状态面板的底下贴着右边缘挂着 "3 hit"(任务 59 起数字和单位都是数字字库的图: 数字 60 px、单位 hit 28 px, 垫着一块不透明的面板样式的底板——正好盖住地面右边第一格的格号 Y0;
## 史莱姆身上升着伤害数字, 它被最后一下打倒在地)、
## 72b 是中文的它(单位是 击)、72c 是三位数(探针: 直接把连击数记成 128, 看它往左长);
## 72d / 72e 是同一个机位(三块面板收起来)的普通一下(任务 59 起是红的一套数字图, 48 px)和暴击(同一套 72 px, 上面一行 CRITICAL; 挨打的白光退了一大半、数字还浓的时候拍);
## 72f 是城镇里(探针: 城镇里没有战斗, 直接记一下)——挂在城镇小地图面板的底下。
## 73 ~ 73k 是榆渡城的九个街区都换上生成的图(任务 57 的试验; 只拍这一段: 命令后面加 -- --part=town; 拿立绘顶替人物看比例, 三块面板和说明面板都收起来, 人物站在 (640, 560)):
## 73 是集市广场(老榆树 / 金顶的摊位 / 带飘带的水池 / 路灯 / 菜篮子, 守卫和导师在中线两旁)、73b 是西巷(民房 / 翠门 / 铁匠和他的铁砧 / 木桶 / 麻袋 / 路灯)、73c 是东门(城墙和城门楼, 渊门两旁的路灯 / 断柱 / 陶罐 / 木箱 / 木桶)、
## 73d 是北区(带避雷针的城墙, 雷门两旁是蓝紫的路灯, 木牌 / 卫兵 / 水槽)、73e 是南街(带雨棚的小店, 金篷 / 蓝篷两个摊位, 商人站在蓝篷摊位旁边, 两头的路灯)、
## 73f ~ 73i 是四座门坊(霜门 73f: 雪顶的民房 / 冰蓝的路灯 / 岩石 / 兽皮 / 火盆; 天门 73g: 蓝顶的民房 / 飞艇 / 锅炉 / 调节塔; 烬门 73h: 红顶的民房 / 暖橙的路灯 / 火罐 / 炭堆; 荒门 73i: 枯树 / 沙袋 / 锅炉 / 灰白的路灯),
## 73j 是集市广场开发时的样子(三块面板和左上角的说明面板都开着, 人物站在开局的落点上), 73k 是中文的霜门坊。
## 75 ~ 75h 是右上角状态面板的开关(任务 60; 只拍这一段: 命令后面加 -- --part=panel; 单房间): 地牢里右上角那块面板(分格 / 命中统计 / 命中规则 / 小地图)默认开着,
## 按 F3 整块收起来、再按放回来(设置里的 status_panel, 记进设置文件), 连击数跟着挪: 75 是默认开着(开发时的样子: 说明面板的快捷栏那一行写着 F3 status panel, 人物对史莱姆连按三下 J,
## 连击数挂在状态面板的底下)、75b 是按了 F3(面板没了, 连击数挪到右上角)、75c / 75d 是真正玩的时候的样子(没有说明面板)面板开着 / 关着、
## 75e 是选项窗口 Game 页的第三个开关 Status panel(OFF, 另两个 ON; 下面一行说明写着热键)、75f 是 Keys 页的最后一行(Language | Status panel, F3)、75g / 75h 是中文的(面板关着的地牢、选项窗口的开关"关")。
## 选项窗口加高之后, 拍菜单那几张时鼠标的落脚点从 (640, 200) 挪到 MENU_IDLE(页签那一行的右边): 原来那一点现在落在第一行的按钮上, 会拍出悬停的样子。
## 这一组的九个街区里, 没有出口的左右边不再画程序画的矮墙(背景图换掉了天空, Arena.draws_edge_wall); 上下门洞 / 晶门的门牌 / 开放边缘的箭头照旧是程序画的。
## 老镜头里打中之后 3 秒内拍的、面板开着的, 面板底下现在也挂着连击数(哪几张见 AGENTS.md 的截图说明)。
## 76 ~ 76e 是镜头的死区(任务 61; 只拍这一段: 命令后面加 -- --part=camera; 3 x 2 的大房间, 三块面板和说明面板都收起来): 地牢里比一屏大的房间镜头跟着人走,
## 但人物在镜头中心周围的死区里(横向 ±240、竖向上 40 下 216, dungeon.tscn 的 dead_zone)走动时镜头不动, 走出了才跟。76 是人物站在房间正中(开着调试绘制: 洋红色的框 = 死区)、
## 76b 是往右下走了 200 / 150: 还在框里, 画面没挪、76c 是接着往右走出了框: 镜头跟过来, 人物骑在框的右边上、76d 是它的清版(人物在屏幕 x = 880)、
## 76e 是往下走出了框的下沿: 镜头往下跟, 脚底落在屏幕 y = 576。F1 的调试绘制里, 一屏以上的房间里都画着这个框。
## 78 ~ 78i 是纵轴判定(任务 64; 只拍这一段: 命令后面加 -- --part=area; 单房间): 打不打得着 = 攻击 / 技能在地上的范围(矩形 / 圆 / 椭圆)碰到目标脚底的受击圆 + 高度重合,
## 原来按纵深格判是它的简化。开着调试绘制: 白色的圆 = 受击圆, 橙色的轮廓 = 判定在地上的范围。每张说的是什么见 _capture_area 的文件头。F1 的调试绘制里处处都是这两个

## 固定布局种子, 这样每次截图的地城都一样
const SEED := 2024
const DIR_ACTION := {
	DungeonLayout.Dir.LEFT: "move_left",
	DungeonLayout.Dir.RIGHT: "move_right",
	DungeonLayout.Dir.UP: "move_up",
	DungeonLayout.Dir.DOWN: "move_down",
}
## 物品栏窗口(右下角)外面的一个点
const OUTSIDE := Vector2(400.0, 250.0)
## 任务 65 起翠郁大陆的八个地牢刷的是生成的怪物(怪物表的 picture, 见 _capture_monsters)。78 之前的老镜头是按史莱姆 / 食人魔那一套摆的
## (站位 / 几刀打死 / 出手的时刻), 所以开局先把八个地牢的刷怪表换回老的(_classic_rosters: 只在内存里, 不写盘; 房间是走进去才刷怪的, 进地牢之前换好就行),
## --part=monsters 那一组拍之前读回真的(_real_spawns)。写法同 data/world.json 的 monsters / elites / boss / boss_minions(任务 65 之前的样子)
const OLD_ROSTERS := {
	"forest_trail": [[{"id": "slime"}, {"id": "ogre", "from": 0.35}], [{"id": "ogre"}], "ogre_boss", [{"id": "slime"}]],
	"bloomway": [[{"id": "spore_slime"}, {"id": "ogre", "from": 0.35}], [{"id": "ogre"}], "ogre_boss", [{"id": "slime"}]],
	"elder_canopy": [[{"id": "spore_slime"}, {"id": "ogre", "from": 0.35}], [{"id": "ogre"}], "ogre_boss", [{"id": "slime"}]],
	"thunder_ruins": [[{"id": "slime", "weight": 2}, {"id": "ogre", "from": 0.35, "max": 2}], [{"id": "ogre"}], "ogre_boss", [{"id": "slime"}]],
	"crystal_roots": [[{"id": "spore_slime"}, {"id": "ogre", "from": 0.35}], [{"id": "ogre"}], "ogre_boss", [{"id": "slime"}]],
	"still_lake": [[{"id": "spore_slime"}, {"id": "ogre", "from": 0.35}], [{"id": "ogre"}], "ogre_boss", [{"id": "slime"}]],
	"root_labyrinth": [[{"id": "spore_slime"}, {"id": "ogre", "from": 0.35}], [{"id": "ogre"}], "ogre_warlord", [{"id": "slime"}]],
	"poison_marsh": [[{"id": "slime"}, {"id": "ogre", "from": 0.35}], [{"id": "ogre"}], "ogre_boss", [{"id": "slime"}]],
}
## 换回老的之前记下的真刷怪表: 地牢 id -> [monsters, elites, boss, boss_minions]
var _saved_rosters := {}
## 希尔瓦娜八个地牢各自的三种普通怪(79b ~ 79i 的图鉴, 从小到大)和那几张 / Boss 房那几张的文件名
const SYLVANA_KINDS := [["forest_trail", "spore_moth", "sporeling", "snare_vine"], ["bloomway", "pollen_wisp", "petal_assassin", "bloom_maw"],
	["elder_canopy", "orchid_drake", "wind_hawk", "canopy_ape"], ["thunder_ruins", "blast_beetle", "web_weaver", "scythe_mantis"],
	["crystal_roots", "crystal_mite", "crystal_scorpion", "root_lurker"], ["still_lake", "marsh_toad", "lily_snake", "lake_wraith"],
	["root_labyrinth", "glow_beetle", "myconid", "root_guard"], ["poison_marsh", "mud_eel", "mud_sludge", "marsh_croc"]]
const KIND_SHOTS := ["79b_greenhouse_kinds", "79c_bloomway_kinds", "79d_canopy_kinds", "79e_hive_kinds", "79f_crystal_kinds", "79g_lake_kinds", "79h_labyrinth_kinds", "79i_marsh_kinds"]
const BOSS_SHOTS := ["79j_greenhouse_boss", "79k_bloomway_boss", "79l_canopy_boss", "79m_hive_boss", "79n_crystal_boss", "79o_lake_boss", "79p_labyrinth_boss", "79q_marsh_boss"]
## 图鉴那一行: 怪站在地面的最前排(最高的 380 也不出屏幕上沿, 头顶的名字还放得下)
const LINEUP_Y := 584.0

## 80 那一组的六个技能(任务 66, 女巫师搓招放的): 顺序 = 技能栏上的格子
const SORCERESS_SKILLS := ["heavy_strike", "fire_ball", "ice_blades", "thunder_strike", "void_rift", "magic_shield"]

## 拍系统菜单 / 选项窗口的时候鼠标放的地方: 窗口里不在任何按钮上的一点(页签那一行的右边)。
## 以前用的是 (640, 200): 选项窗口加高到 512 之后(任务 60 多了一个开关)那一点落在 Game 页第一行的语言按钮上, 会拍出悬停的样子
const MENU_IDLE := Vector2(640.0, 163.0)

var _out := "/tmp/sam_shots"
## 79 ~ 79s 是希尔瓦娜的怪物(任务 65; 只拍这一段: 命令后面加 -- --part=monsters): 生成的 32 张图接成了怪物表的 picture——一张图当画面, 不用做场景、
## 不用切序列帧, 站 / 走 / 出招 / 受击 / 倒地 / 起身 / 死亡都是程序动的(见 PictureAnim)。这一组用的是真的刷怪表(别处的老镜头都换回了史莱姆 / 食人魔, 见 _classic_rosters):
## 79 是孢子温室的第一个普通房间(游戏自己刷出来的: 这一遍刷到的是四只毒粉蝶, 面板都开着——新人物进游戏看到的第一间)、
## 79b ~ 79i 是八个地牢各一张图鉴(每个地牢的三种普通怪站成一排, 朝右 = 图本来的朝向, 人物站在最右边; 头顶写着等级和名字; 三块面板和说明面板都收起来;
## 有生成背景的那两个地牢——孢子温室 / 毒沼泽——用自己的背景, 别的是程序画的地面)、79j ~ 79q 是八个地牢的 Boss 房(各自的头目和跟班, 游戏自己刷出来的,
## 一进房就关掉 AI——都站在刷出来的地方; 镜头缩到一半、对着头目, 同 15b; 人物挪到头目的右下角、进 Boss 房的横幅收起来, 不挡着看头目)、
## 79r 是姿势和调试绘制(单房间, 三块面板和说明面板都收起来, 人物站到最右边): 悬空的毒粉蝶(受击框抬起来了、受击圆(白)和影子还在脚底)、
## 出招往前扑的孢子小妖(橙色的框 = 它这一招在地上的范围), 先往后甩再往前抽的捕人藤、被打倒躺在地上的花灵刺客(受击框还是站着的那一块); 79s 是中文的一张图鉴。
## 80 ~ 80q 是女巫师的技能(任务 66; 只拍这一段: 命令后面加 -- --part=sorceress; 单房间, 人物是女巫师——20 级、六个技能都学了、技能栏就是这六个; 人物还是占位的精灵图, 女巫师没有自己的图):
## 80 / 80b 是技能窗口里火球术 / 空间裂缝的提示框(属性和属性自带的附加效果: 灼烧的三样、打灼烧中的目标加暴击率是绿字、暗的穿透魔法护盾; 范围的档位; 按键那一栏写的是指令——J + J + U / ← + → + → + Q, 不用学强制的取消),
## 80c 是技能树多出来的第 7 / 8 行(滚到底: 六个新技能都学了、亮着), 80d 是魔法护盾的提示框(增益的提示框里也有指令: ↓ + ↑ + E; 从技能栏那一格看, 左边的技能树还看得见), 80e 是选项窗口的 Keys 页(Heavy attack U 挨着 Attack, 多了这一行),
## 80f 是重击(按重击键 U; 面板都收起来): 人物前面一个圆, 打中的怪当场倒地, 命中处炸开一圈冲击环 + 法力碎屑, 80g / 80h 是火球术(普攻里接出来 J J U): 火球带着自己的画面在飞 / 打中第一只怪就炸开、怪被灼烧(头顶的状态图标; 这几张的几率定成必中, 拍完读回去),
## 80i / 80j 是冰刃(J U U): 三根冰柱由近及远、由小及大, 各自罩着的怪挨一下(80j 是近看), 80k 是雷击(→ + 技能键1): 一道闪电劈在前面、落点一圈光环, 80l 是空间裂缝(← → → + 技能键1): 前方一道发紫光的裂缝持续砍、把怪往中心吸,
## 80m 是魔法护盾(↓ ↑ + 技能键2): 脚下一圈光环、人物泛着护盾颜色的光、状态条上多了护盾的图标, 80n 是打灼烧中的目标出暴击(火属性的打灼烧暴击率定成 100: 物理的普通攻击也是暴击, 上面一行 CRITICAL), 80o 是霜冻(冰属性的冰霜弹打中了: 怪染上霜蓝色、头顶霜冻的图标),
## 80p / 80q 是中文的火球术提示框 / 面板都开着放冰刃(说明面板里指令那一行多了重击键 U)。特效是 assets/fx/sorceress/ 里的场景(任务 66: 程序画的 Godot 特效, 见 SkillFx), 没有配画的招式照旧是程序画的圈 / 线。
## 81 ~ 81k 是冷却缩减 / 冷却恢复速度 / 重置冷却的道具和技能(任务 67; 只拍这一段: 命令后面加 -- --part=cooldown; 单房间, 人物是剑士, 升龙斩 / 战吼 / Time Recall 放在技能栏的前三格;
## 用的都是探针——真的配置里还没有带这些的装备 / 药水 / 技能, 只做机制):
## 81 是刚放完战吼和升龙斩一秒钟(技能栏的两格盖着冷却的遮罩: 按这一下冷却的总长从满往空退——任务 67 之前最后一秒之前一直是满的)、
## 81b 是挂着减益(冷却缩减 -40)时升龙斩的提示框(冷却 5.6 s 括号里是 4 s, 红字)、81c 是戴着 Hourglass Ring(冷却缩减 10 / 冷却恢复速度 25)的它(2.9 s, 绿字)、
## 81d 是 Time Recall 的提示框(写了 reset 的增益: 冷却 8.6 s 括号里是 12 s, 多一行 Cooldown Reset)、81e 是人物窗口多出的一行(Final Cooldown Reduction +28%)、
## 81f / 81g 是物品栏窗口里 Hourglass Ring 的提示框(冷却缩减 / 冷却恢复速度两行)/ 消耗品那一页 Clear-Mind Tonic 的提示框(Use: Resets all skill cooldowns)、
## 81h / 81i 是中文的升龙斩提示框 / 人物窗口、81j 是两个技能在冷却时喝下 Clear-Mind Tonic(遮罩没了, 头顶飘 Cooldowns reset)、81k 是放 Time Recall(前两格的遮罩没了、第 3 格盖上了, 头顶飘 Cooldowns reset)。
## 82 ~ 82g 是后摇取消(任务 68; 只拍这一段: 命令后面加 -- --part=recovery; 单房间, 人物是剑士——震地波 / 战吼放在技能栏的前两格; 这一组没有新界面, 拍的是"取消点过了之后"人物的姿势):
## 82 是普攻第一段打在史莱姆身上、之后按住 → 的人已经在走(伤害数字还在史莱姆身上、右上角挂着 1 hit)、82b 是没按方向的同一时刻(还在收招, 姿势还是攻击)、
## 82c 是震地波(动作 0.55 秒)的判定(0.32 秒)放完了按住方向就走(技能栏那一格盖着冷却、脚下的光环还没散)、82d 是技能的后摇里双击直接跑起来(姿势是冲刺, 状态面板写着 dashing)、82e 是收起面板的它(真正玩的时候的样子)、
## 82f 是空中攻击(收起面板)的判定完了按 ← 接着在空中挪(姿势回到跳跃、影子在脚底下很远)、82g 是增益技能(战吼)的后摇不能取消: 按着方向也还在施放的动作里(身上已经有战吼的图标)。
## 83 ~ 83o 是读条 / 施法条(任务 70; 只拍这一段: 命令后面加 -- --part=cast; 单房间, 人物是剑士——四个带读条的技能放在技能栏的前四格; 真的配置里还没有带读条的技能 / 招, 这一组用的都是探针, 拍完读回真的):
## 83 是人物在读条(Focused Strike, 读 1 秒; 面板开着 = 开发时的样子: 说明面板的下面挂着施法条——PLAYER  is casting  Focused Strike, 蓝色的条走了一半, 人定格在出招的第一帧, 状态面板的姿势一行写着 (casting))、
## 83b 是食人魔首领(Boss)在读条(同一条位置上换成它的: 橙色的名字、条走了一小半, 外面一圈霸体的金——它常驻霸体, 这条打不断)、83c 是施法条的近看(放大 2 倍)、
## 83d 起是真正玩的时候的样子(没有说明面板; 状态面板开着, 条摆在屏幕左沿和状态面板之间那一带的正中): 精英(食人魔)在读条(绿色的条、没有金边), 右边一只普通史莱姆也在读条——普通怪的读条只有姿势、不挂条、
## 83e 是一刀砍在读条的精英身上(同一条位置上换成红字 Cast interrupted, 条停在断的那一刻, 灰的)、83f 是人物的读条被打断(PLAYER  Cast interrupted; 技能栏那一格还盖着冷却)、83g 是人物读 Iron Chant(技能自己霸体)的条(描着一圈金)、
## 83h / 83i 是一张图的怪(食人花, 这里当 Boss)读条: 往后仰着蓄力的姿势(左边一只站着的作对照; 83i 是放大 2 倍的近看)、83j / 83k 是技能提示框的施放时间一行(1.0 s / 施放速度翻倍: 0.5 s 括号里 1.0 s 绿字)、
## 83l 是真正玩的时候 Boss 在读条、83m 是状态面板也关了(F3: 条挪到屏幕正中, 顶在上沿, 和 DNF 一样)、83n / 83o 是中文的(食人魔首领 正在施放 裂地一击 / 提示框里的施放时间)。
## 84 ~ 84h 是怪物的技能召小弟(任务 72; 只拍这一段: 命令后面加 -- --part=underlings; 人物是剑士; 真的配置里还没有小弟和召小弟的招, 这一组用的都是探针——
## 会召的 Herder、两种小弟 Hatchling / Brood Keeper 和 84f 里房间自己的 Drone, 都拿一张图的怪物(毒粉蝶 / 孢子小妖 / 花灵刺客 / 花粉精)当画面——拍完读回真的):
## 84 是 Herder 刚召出三只小弟(面板开着 = 开发时的样子: 两只在它身后一排、一只在另一侧, 都朝着人物, 状态面板的怪物数是 4)、84b 是近看(放大 2 倍: 鼠标停在一只小弟身上, 头顶挂着等级和名字、一层血条; 大血条不跟它)、
## 84c 起是真正玩的时候的样子(没有说明面板; 状态面板开着): 一只小弟贴着人物咬中了(人物头顶红色的伤害数字), 另外两只在半路上、主人站在后头、
## 84d 是到时间了(半透明地淡出, 不算被打死; 怪物数是 3)、84e 是主人被打死了(尸体留着; 没写 stay 的两只跟着淡出, 写了 stay 的 Brood Keeper 留着; 怪物数是 1)、
## 84f 是两间房的地牢里门还锁着(原来在屋里的 Drone 都死了、召小弟的主人也死了, 两只写了 stay 的小弟还活着——要打死它们房间才算清)、
## 84g 是首领召出一窝(拿 Herder 当 Boss: 六只小弟围着它, 底下挂着 Boss 的大血条)、84h 是中文的近看(Lv.1  幼崽)。
## 85 ~ 85i 是怪物的技能的触发条件和增益技能(任务 73; 只拍这一段: 命令后面加 -- --part=triggers; 人物是剑士(10 级, 技能栏第 1 格放了火焰斩); 真的配置里还没有带触发条件的招和增益段, 这一组用的都是探针——
## Berserker(五招各带一种触发条件: 狂暴 / 反击 / 对空 / 追打 / 感应技能)、Shaman(两招增益段: 给同队回血 / 给同队上增益)和挨打的配角 Grunt, 都拿一张图的怪物(沼泽巨鳄 / 菌人 / 孢子小妖)当画面——拍完读回真的):
## 85 是狂暴(面板开着 = 开发时的样子: Berserker 的生命掉到 50% 以下, 自己出了 Berserk——头顶飘技能名和增益的名字 Berserker's Fury, 头顶的信息里挂着增益的图标)、85b 是近看(放大 2 倍: 鼠标停在它身上, 增益的图标下面写着名字和还剩几秒)、
## 85c 起是真正玩的时候的样子(没有说明面板; 状态面板开着): 85c 是反击(人物一刀砍在 Berserker 身上, 它当场回一记 Counter Slash——不等两次出手之间的间隔; 人物挨了这一下)、
## 85d 是对空(人物跳在半空, Berserker 出 Sky Spear 把他往上挑)、85e 是追打(人物躺在地上, Berserker 接一记 Ground Pound——倒地的照样挨打, 伤害数字落在躺着的人物身上)、
## 85f 是感应技能(人物放了火焰斩, 隔着 260 像素的 Berserker 当场出 Void Burst: 人物脚边开出一块持续区域)、
## 85g 是回血(两只 Grunt 缺着血, Shaman 出 Mending Chant: 头顶各飘 +N HP; 鼠标停在左边那只身上, 头顶的信息里生命条回到六成)、85h 是上增益(Shaman 出 Ward Drums: 它和两只 Grunt 头顶都飘增益的名字,
## 各自头顶的信息里挂着增益的图标)、85i 是中文的近看(Grunt 头顶的 战鼓庇护)。
## 86 ~ 86k 是怪物的走位 / 站位(任务 74; 只拍这一段: 命令后面加 -- --part=ai; 单房间, 人物是剑士, 站在 AI_P = (380, 464)——场地的横向偏左、纵深的正中;
## 真的怪物表里没有专门为走位写的怪(站位是所有怪共用的规矩, 数值在怪物表顶层的 ai 块), 这一组除了 86k 用的都是探针——近身的五种(Grunt 孢子小妖 / Stalker 花灵刺客 / Hawk 风鹰 /
## Wisp 花粉精 / Toad 沼泽蟾蜍)、远程的 Archer(毒粉蝶: keep_distance 300, 只有飞行物 Bolt)、招窄的 Fencer(沼泽蟾蜍: 普攻在地上的范围纵深只有 +-8, 站在排上够不着, 出得了手才凑回人物的行上),
## 都拿一张图的怪物当画面, 两次出手的间隔先拉满(这一组拍的是走位, 要它出手的自己把冷却归零); 开着调试绘制的几张三块面板都收起来, 拍完读回真的):
## 86 是站位(调试绘制开着): 五只近身怪都从右边一只一只地来——第一只贴着人物的行(招够得着就不再往前凑, 停在人物的行下面 60 多), 后来的两侧均衡: 左上(花灵刺客)/ 右上(沼泽蟾蜍)/
## 左下(花粉精), 最后一只(风鹰)去右边第二排的上面(这一侧头一排的下面那个离贴着人物行的那只只有几像素, 算挤)——没有两只挤在同一行上; 偏掉的站位离人物的行各 56 / 112, 横向站在自己攻击距离的 7 成半;
## 每个站位点上一个小蓝圆(都站在点上), 白色的圆是受击圆、86b 是近看(放大 2 倍: 人物和左边那一侧的两个站位——人物的行上面 56 一个、下面 56 一个; 蓝圆是站位点, 白圆是受击圆, 青框是包围盒)、
## 86c 是真正玩的时候的样子(没有说明面板、不开调试绘制; 状态面板开着): 同样五只站定——背后(左边)两只、右边三只、86d 是中文的它(潜行者 / 沼泽蟾蜍 / 花粉精 / 小兵 / 风鹰)、
## 86e 是绕后的路上(调试绘制开着): 第一只贴着人物的行站着; 第二只(花粉精)从右边来, 先换到人物行下面 56 的那一排(横向一步不动), 再沿着这一排往左、从人物身边绕过去——
## 拍的是它走到人物正下方的那一刻(蓝线连到左边那个还没到的站位点)、
## 86f 是远程怪斜着退(调试绘制开着): Archer 本来和人物同一行、离人物 300; 人物贴到 100 以内、只在横向上追——它横向 + 纵深一起让(往下面让: 下面的纵深空得多), 让到自己的飞行物只差一点够不着人物为止
## (离人物的行 65), 之后只横向退; 拍的是退开 26 帧的时候、86g 是被逼到角上: 人物一路贴着它追, 它斜着退到地面的下沿, 贴着下沿只横向退, 到了右下角被墙挡住就顺着墙往上让(人物停在角上那一行不再跟纵深;
## 拍的是它贴着右墙让出 56 的时候)、
## 86h ~ 86j 是招窄的(Fencer 沼泽蟾蜍; 近看, 放大 2 倍): 和上面一样从右边来, 绕到左边、站到人物行下面 56 的那一排上——够不着人物, 出不了手, 就站在排上等(86h; 蓝圆是它的站位点)、
## 间隔到了它离开站位朝人物的行凑过去(只走纵深; 86i 是凑到一半, 蓝圆是它让出来的那个站位点)、凑到够得着(离人物的行 36)就出手(86j: 橙色的轮廓是它这一招在地上的范围——薄薄一条, 碰到人物的受击圆, 人物挨了一下)、
## 86k 是真的刷怪表(真正玩的时候的样子): 孢子温室的第一个普通房间里游戏自己刷出来的怪(这一遍刷到 12 只: 毒粉蝶 / 孢子小妖 / 史莱姆), 人物站到这块场地的正中——它们各站各的站位围着人物
## (左右两列、一列里隔着 56 一只; 只走位不出手; 站位一共 9 个, 多出来的 3 只照老规矩贴着人物的行)。地上的可破坏物先清掉(挨着人物的那一个会挡住照老规矩直着走的怪, 撞上去"卡住就绕一下"的方向是随机的,
## 这一帧就定不下来); 怪先定住, 等人物站好了再走。坐标是这块场地的(房间按格子摆在世界里, 不能直接当屏幕坐标用: 加上房间的位置)。这一组开头把鼠标挪到屏幕底下(鼠标停在怪的包围盒里它的名字会冒出来, 看运气)。

## 87 ~ 87i 是纵轴判定的收尾(任务 75; 只拍这一段: 命令后面加 -- --part=reach; 单房间, 人物站在 REACH_P = (520, 480)。真的职业表 10 档一档都没写受击圆, 这一组用的探针是——
## 基础职业 Bulwark(职业表的 hurt_radius 64)、不写 attack_range 的怪 Prowler(孢子小妖的画面), 拍完读回真的; 陷阱是真的尖刺陷阱):
## 87 是陷阱碰到受击圆就算(说明面板开着 = 开发时的样子, 调试绘制开着): 人物站在尖刺陷阱的边上, 脚底在范围的左沿外 26 像素——受击圆 32 压着边(白圈和橙红色的框交叉),
## 弹着的时候照样挨了一下(任务 75 之前要脚底落在范围里才算)、87b 是近看(放大 2 倍)、87c 是真正玩的时候的样子(没有说明面板、不开调试绘制: 站在铁板边上没踩进去, 尖刺弹着的时候挨了一下)、
## 87d 是中文的近看(调试绘制里写着陷阱的名字)、87e / 87f 是职业的受击圆(调试绘制开着, 近看放大 2 倍): 同一个地方, 剑士(职业链上没写 hurt_radius: 人物表的 32)/ Bulwark(写了 64: 圆大了一倍)、
## 87g 是圆大了怪隔着纵深也打得到(调试绘制开着, 近看): Prowler 站在人物右下——横向 150、隔着人物的行 90, 它的普攻纵深只有 +-32, 对着 32 的圆要凑到 64 以内才够得着, 对着 64 的圆够到 96——
## 当场出手、纵深一步没挪(橙色的轮廓是它这一招在地上的范围, 碰到人物的大白圈)、87h 是真正玩的时候的样子、87i 是中文的它。
## 这一组的表在 _reach_tables 里(怪物表 / 职业表的探针), 开头把鼠标挪到屏幕底下。

## 88 ~ 88i 是一张图的怪物的两条规则(任务 76; 只拍这一段: 命令后面加 -- --part=still; 单房间, 人物站在 STILL_P = (260, 480), 怪在人物右边 200 像素)。
## 前六张是悬空的怪掉到地上(毒粉蝶是真的那一行, 悬 110; 打它的两下和人物扫脚边的那一招是探针), 后三张是不走的怪(探针: 两种都拿捕人藤的图——Rooted 写了 ai.walk = false、
## Creeper 没写; 拍完读回真的)。开着调试绘制的几张三块面板都收起来(悬空的怪受击框的顶探进面板后面, 同 86 那一组):
## 88 是毒粉蝶悬在半空(调试绘制开着: 黄绿色的框 = 受击框悬在离地 110 ~ 245, 白圈 / 影子在脚底)、88b 是打倒了掉到一半(近看放大 2 倍: 姿势转到一半、画面离地还有一截,
## 受击框已经从地面盖到悬空时的上沿)、88c 是躺在地上(近看放大 2 倍: 画面躺在地面上, 受击框从地面到 245)、88d 是真正玩的时候的样子(没有说明面板、不开调试绘制:
## 人物扫脚边的一下打在躺着的它身上——悬着的时候这一下从它底下过去)、88e 是被挑飞(调试绘制开着: 在半空翻滚着就不悬了, 受击框贴着画面、白圈 / 影子照旧在脚底)、
## 88f 是死了也掉在地上(真正玩的时候的样子, 近看放大 2 倍)、88g 是不走的怪(调试绘制开着: 右下那只站在刷出来的地方不动、朝着人物, 会走的同一张图从右上过来贴着人物的行站定)、
## 88h 是真正玩的时候的样子(人物站进它够得着的地方, 它站在原地抽过去)、88i 是中文的它。这一组的表在 _still_tables 里, 开头把鼠标挪到屏幕底下。

## 只拍哪一组(-- --part=...); "" = 从头拍到尾
var _part := ""
var _lethal: AttackDef = null
## 80 那一组拍过几个场景了(每换一个场景随机数换一个定死的种子)
var _sorceress_scenes := 0

## 59 ~ 59t. 任务和成就。只重拍这一组的时候在命令后面加 -- --part=quests(调新加的镜头不用等前面的都拍完)。每张说的是什么见文件开头
func _capture_quests() -> void:
	var main: Node2D
	var game: Game
	var player: Player
	var d: Dungeon
	main = await _spawn(true)
	game = _game(main)
	player = game.player
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	var c_quests: QuestLog = player.quests
	var c_hud: CanvasLayer = main.get_node("HUD")
	var c_quest_ui: QuestUI = main.get_node("QuestUI")
	var c_neutral := Vector2(1000.0, 150.0)   # 鼠标停的地方: 哪个面板 / 窗口都不在
	var c_town: PlaceMap = game.place as PlaceMap
	var c_south: Place = c_town.place_at(Vector2i(0, 1))
	c_town.jump_to(c_south.cell)
	await _step(130)   # 等地名横幅淡掉
	var c_merchant := _npc_of(c_south, "Merchant")
	player.global_position = c_merchant.global_position + Vector2(-70.0, 50.0)
	player.facing = 1
	await _mouse_move(c_neutral)
	await _step(6)
	await _shot("59_town_quest_npc")
	# 59b / 59c. 说话面板: 接任务; 走开之后面板收起, 追踪栏出来了
	await _press("pick_up")
	await _step(4)
	await _shot("59b_talk_accept")
	await _mouse_click(c_quest_ui.talk_action(0).get_global_rect().get_center())
	await _step(4)
	await _mouse_move(c_neutral)
	player.global_position = c_merchant.global_position + Vector2(-320.0, 30.0)
	await _step(90)   # 等"接了任务"的飘字淡掉, 好看清商人头顶灰色的问号
	await _shot("59c_tracker_progress")
	# 59d ~ 59f. 任务手册的三页
	await _press("toggle_quests")
	await _step(4)
	await _shot("59d_journal_in_progress")
	await _mouse_click(c_quest_ui.tab_button(1).get_global_rect().get_center())
	await _step(2)
	await _shot("59e_journal_available")
	await _mouse_click(c_quest_ui.tab_button(3).get_global_rect().get_center())
	await _step(2)
	await _mouse_click(c_quest_ui.row(3).get_global_rect().get_center())
	await _mouse_move(c_neutral)
	await _step(2)
	await _shot("59f_journal_achievements")
	await _press("toggle_quests")
	# 59g. 地牢里的追踪栏: 接了每日的打碎任务(追踪上), 在普通房里清一遍怪(史莱姆讨伐的目标就够了), 再打碎两个
	c_quests.accept(QuestDB.quest("smash_crates"), player.level)
	c_quests.track("smash_crates", true)
	# (固定种子的布局: 这个房间里有几只怪每次都一样, 59j 那张才对得上)
	d = await _enter_dungeon(main, WorldDB.dungeon("forest_trail"), _layout(WorldDB.dungeon("forest_trail")))
	d.jump_to(_monster_room(d))
	await _step(4)
	_pacify(main)
	_kill_all(main)
	await _step(30)
	if c_quests.count("kill:slime") < 3:
		c_quests.note_all(["kill:", "kill:slime"], 3 - c_quests.count("kill:slime"), player)   # 这个房间里史莱姆不够 3 只
	c_quests.note_all(["break:", "break:barrel"], 2, player)
	await _step(150)   # 等"清空房间"的横幅和经验 / 升级的飘字淡掉
	c_hud.hide_banner()
	_move_to(d, d.room.center + Vector2(0.0, 30.0))
	player.velocity = Vector2.ZERO
	await _step(10)
	await _shot("59g_dungeon_tracker")
	# 59h / 59i. 回商人那儿交任务: 面板里是 Complete; 交了之后走开(面板收起), 头顶飘着"完成了任务"和奖励
	# (回城 = 换了一个地点: 旧的街区连同里面的摆设都释放了, 商人要重新找)
	await game.enter_town()
	await _settle(main)
	c_town = game.place as PlaceMap
	c_south = c_town.place_at(Vector2i(0, 1))
	c_town.jump_to(c_south.cell)
	await _step(150)   # 等回城 / 换街区的地名横幅淡掉
	c_hud.hide_banner()
	c_merchant = _npc_of(c_south, "Merchant")
	player.global_position = c_merchant.global_position + Vector2(-70.0, 50.0)
	player.facing = 1
	await _step(6)
	await _press("pick_up")
	await _step(4)
	await _shot("59h_talk_complete")
	await _mouse_click(c_quest_ui.talk_action(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(c_neutral)
	player.global_position = c_merchant.global_position + Vector2(-320.0, 30.0)
	await _step(8)   # 走出了说话的范围: 面板收起, 飘字没被它挡着
	await _shot("59i_turned_in_floats")
	await _step(80)   # 等飘字淡掉
	# 回去把下一个任务接上(面板里留着的那一行)
	player.global_position = c_merchant.global_position + Vector2(-70.0, 50.0)
	await _step(6)
	await _press("pick_up")
	await _step(4)
	if c_quest_ui.talk_open() and c_quest_ui.talk_row_count() > 0 and c_quest_ui.talk_action(0) != null:
		await _mouse_click(c_quest_ui.talk_action(0).get_global_rect().get_center())
		await _step(4)
	await _mouse_move(c_neutral)
	# 站到商人左上一点: 59j 那一串飘字有五句, 最高的一句在 -274, 站得靠左会被左上角的说明面板挡住
	player.global_position = c_merchant.global_position + Vector2(-100.0, 30.0)
	await _step(80)
	# 59j / 59k. 成就: 补够一个还没达成的 -> 成就的飘字(打够 10 只怪; 地牢里那一房间已经打够了的话就是打碎 20 个东西的);
	# 再打够 3 只 Boss -> 又一个, 成就点过了第一档 -> 换称号的横幅
	if c_quests.count("kill:") < 10:
		c_quests.note("kill:", 10 - c_quests.count("kill:"), player)
	else:
		c_quests.note("break:", 20 - c_quests.count("break:"), player)
	await _step(14)
	await _shot("59j_achievement_float")
	await _step(100)
	c_quests.note("kill_rank:boss", 3 - c_quests.count("kill_rank:boss"), player)
	await _step(14)
	await _shot("59k_stage_banner")
	# 59l. 成就那一页: 达成了的是金的, 称号换了一档
	await _step(170)   # 等横幅和飘字淡掉
	c_hud.hide_banner()
	await _press("toggle_quests")
	await _step(4)
	await _mouse_click(c_quest_ui.tab_button(3).get_global_rect().get_center())
	await _step(2)
	await _mouse_click(c_quest_ui.row(3).get_global_rect().get_center())
	await _mouse_move(c_neutral)
	await _step(2)
	await _shot("59l_journal_achievements_unlocked")
	# 59m. 放弃任务的确认框(接着的"去回报"那个主线)
	await _mouse_click(c_quest_ui.tab_button(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_click(c_quest_ui.row(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_click(c_quest_ui.abandon_button().get_global_rect().get_center())
	await _step(4)
	await _shot("59m_abandon_confirm")
	await _mouse_click(c_quest_ui.confirm_yes().get_global_rect().get_center())
	await _step(4)
	# 59n / 59o. 过了等级的主线(地牢里升到了 3 级以上, 刚放弃的那个主线就算过了): 标题旁多出"完成过去的任务"的按钮; 点了它就完成掉
	if player.level < 3:
		player.gain_exp(CharacterDB.exp_to_next(player.level) - player.exp)
		await _step(60)
		c_hud.hide_banner()
	await _mouse_move(c_neutral)
	await _step(2)
	await _shot("59n_past_quests_button")
	await _mouse_click(c_quest_ui.past_button().get_global_rect().get_center())
	await _step(14)
	await _shot("59o_past_quests_done")
	await _press("toggle_quests")
	await _step(80)
	# 59p. 大地图: 等级够了、要完成的任务没完成 -> 锁着, 下面写着差哪个任务(拍完把等级改回来)
	var c_level := player.level
	player.level = 10
	game._rescan_unlocks()
	game.open_world_map("strum")
	await _step(6)
	await _mouse_move(c_neutral)
	await _shot("59p_world_map_quest_lock")
	await _press("toggle_world_map")
	player.level = c_level
	game._rescan_unlocks()
	# 59q ~ 59s. 中文: 任务手册 + 追踪栏(接了废墟那个主线)、和卫兵说话的面板、大地图上的锁因
	c_quests.accept(QuestDB.quest("ruins_sweep"), player.level)
	await _press("switch_language")
	await _step(200)   # 等"Language: ..." 的横幅淡没
	c_hud.hide_banner()
	await _press("toggle_quests")
	await _step(6)
	await _shot("59q_journal_tracker_zh")
	await _press("toggle_quests")
	var c_square: Place = c_town.place_at(Vector2i.ZERO)
	c_town.jump_to(c_square.cell)
	await _step(130)
	c_hud.hide_banner()
	var c_guard := _npc_of(c_square, "Guard")
	player.global_position = c_guard.global_position + Vector2(-60.0, 15.0)   # 广场能走的纵深只到 590 左右: 再往下是南门
	player.facing = 1
	await _step(6)
	await _press("pick_up")
	await _step(4)
	await _mouse_move(c_neutral)
	await _shot("59r_talk_zh")
	game.close_dialog()
	player.level = 10
	game._rescan_unlocks()
	game.open_world_map("strum")
	await _step(6)
	await _mouse_move(c_neutral)
	await _shot("59s_world_map_quest_lock_zh")
	await _press("toggle_world_map")
	player.level = c_level
	game._rescan_unlocks()
	await _press("switch_language")
	# 59t. 完成过去的任务之后头顶的一串飘字: 又升了两级, 后面两个主线都过了等级(手册里点一次都完成掉)。
	# 手册收起来拍: 它开在屏幕正中, 飘字在它后面看不清; 人物站在右边空地上, 这一串也不被左上角的说明面板挡着
	for i in 2:
		player.gain_exp(CharacterDB.exp_to_next(player.level) - player.exp)
	await _step(60 * 2)   # 等升级的飘字淡掉
	c_hud.hide_banner()
	player.global_position = c_guard.global_position + Vector2(60.0, 15.0)
	player.velocity = Vector2.ZERO
	await _press("toggle_quests")
	await _step(4)
	await _step(4)
	await _mouse_click(c_quest_ui.past_button().get_global_rect().get_center())
	await _press("toggle_quests")
	await _mouse_move(c_neutral)
	await _step(12)
	await _shot("59t_past_quests_floats")
	await _drop(main)

## 60 ~ 60o. 职业和特性。只重拍这一组的时候在命令后面加 -- --part=jobs(调新加的镜头不用等前面的都拍完)。每张说的是什么见文件开头
func _capture_jobs() -> void:
	# 60 ~ 60e. 选人界面: 一排四个角色栏——前三个有角色(名字 / 职业 / 等级 / 经验 / 通关), 最后一个空着; 选中的是第一个(GAME START 金字金边)。
	# 60b / 60c. 选中的是空的那一栏、按了 Enter: 创建角色——起名(输入框里打着名字)/ 选基础职业(两张职业卡片, 下面是选中的那个的说明);
	# 60d / 60e. 中文的选人界面(名字不翻、职业翻)和创建角色的选职业那一步
	var ada := _capture_save()
	ada["player"]["name"] = "Ada"
	ada["player"]["class"] = "blade_saint"
	var kite := _capture_save()
	kite["player"]["name"] = "Kite"
	kite["player"]["level"] = 3
	kite["player"]["exp"] = 40
	kite["cleared"] = {}
	var robin := _capture_save()
	robin["player"]["name"] = "Robin"
	robin["player"]["class"] = "archer"
	robin["player"]["level"] = 20
	robin["player"]["exp"] = 1234
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	SaveDB.write(ada)
	SaveDB.slot = "2"
	SaveDB.write(kite)
	SaveDB.slot = "3"
	SaveDB.write(robin)
	SaveDB.slot = "1"
	var select: TitleScreen = load("res://scenes/title.tscn").instantiate()
	select.launches = false   # 只拍画面, 不真的进游戏
	get_tree().root.add_child(select)
	Input.warp_mouse(_to_window(Vector2(30.0, 700.0)))   # 鼠标别停在按钮上
	await _step(4)
	await _shot("60_title_slots")
	for i in JobDB.slots() - 1:
		await _press("move_right")
	await _press("ui_accept")
	await _step(4)
	select.name_edit().text = "Aran"
	select.name_edit().caret_column = 4
	await _step(4)
	await _shot("60b_create_name")
	await _press("ui_accept")
	await _step(2)
	await _press("move_right")
	await _step(4)
	await _shot("60c_create_class")
	await _press("ui_cancel")
	await _press("ui_cancel")
	I18n.set_locale("zh_CN")
	select.refresh()
	for i in JobDB.slots() - 1:
		await _press("move_left")
	await _step(4)
	await _shot("60d_title_slots_zh")
	for i in JobDB.slots() - 1:
		await _press("move_right")
	await _press("ui_accept")
	await _step(2)
	await _press("ui_accept")
	await _press("move_left")
	await _step(4)
	await _shot("60e_create_class_zh")
	await _press("ui_cancel")
	await _press("ui_cancel")
	select.queue_free()
	await get_tree().process_frame
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	I18n.set_locale("en")

	# 60f. 人物窗口: 标题是人物的名字(创建角色的时候起的, 不过翻译), 第一行是职业
	Game.new_name = "Ada"
	var main: Node2D = await _spawn(true)
	var game := _game(main)
	var player := game.player
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	var hud: CanvasLayer = main.get_node("HUD")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var quest_ui: QuestUI = main.get_node("QuestUI")
	var traits_ui: CanvasLayer = main.get_node("TraitUI")
	var quests := player.quests
	var neutral := Vector2(1000.0, 150.0)   # 鼠标停的地方: 哪个窗口都不在
	player.level = 20
	await _step(150)   # 等地名横幅淡掉
	await _press("toggle_character")
	await _step(6)
	await _shot("60f_character_class_row")
	await _press("toggle_character")
	# 60j. 任务手册的可接那一页: 转职任务的奖励里多一段"转职为 <职业名>"; 标题旁多了 Traits
	await _press("toggle_quests")
	await _step(4)
	await _mouse_click(quest_ui.tab_button(1).get_global_rect().get_center())
	await _step(2)
	for i in quest_ui.row_count():
		if quest_ui.row(i).title_text() == "Path of the Blade":
			await _mouse_click(quest_ui.row(i).get_global_rect().get_center())
	await _mouse_move(neutral)
	await _step(4)
	await _shot("60j_quest_advance_reward")
	# 60h. 特性窗口(任务手册标题旁的 Traits 开它; 这里把手册收起来, 不然两个窗口叠在一起): 标题旁是 QP / TP 各剩多少;
	# 一列特性——能学的金字金点数、到顶了的 MAX, 第二行是效果
	await _mouse_click(quest_ui.traits_button().get_global_rect().get_center())
	await _press("toggle_quests")
	await _step(4)
	player.gain_qp(3)
	await _step(2)
	for id in ["might", "might", "iron_skin", "iron_skin", "iron_skin", "keen_eye", "keen_eye"]:
		for i in traits_ui.row_count():
			if traits_ui.row_id(i) == id:
				await _mouse_click(traits_ui.row_button(i).get_global_rect().get_center())
				await _step(2)
	await _mouse_move(neutral)
	await _step(4)
	await _shot("60h_traits_window")
	# 60i. 重置的确认框(第一次免费)
	await _mouse_click(traits_ui.reset_button().get_global_rect().get_center())
	await _step(4)
	await _shot("60i_traits_reset_confirm")
	await _mouse_click(traits_ui.confirm_cancel().get_global_rect().get_center())
	await _step(2)
	traits_ui.toggle_window()
	await _step(4)

	# 60k. 交了转职任务: 头顶的飘字——任务完成、得了什么(经验 / QP)、"转职为 ..."一句一行
	quests.accept(QuestDB.quest("path_of_the_blade"), player.level)
	quests.note("clear:forest_trail", 1, player)
	await _step(100)   # 等"接了任务" / 成就的飘字淡掉: 拍的那一帧只有交任务的几句
	hud.hide_banner()
	quests.complete("path_of_the_blade", player)
	await _step(10)
	await _shot("60k_advanced_floats")
	await _step(100)
	# 60l. 觉醒: 屏幕中央的横幅(和成就换档的横幅一起排着队, 等它轮到再拍)
	quests.accept(QuestDB.quest("awakening_blade"), player.level, player.class_id)
	quests.note("kill_rank:boss", 2, player)
	await _step(100)
	hud.hide_banner()
	quests.complete("awakening_blade", player)
	var want := I18n.f("AWAKENED   ·   %s", [I18n.t(JobDB.def("blade_god").display_name)])
	await _until(func() -> bool: return hud._banner.text == want, 600)
	await _step(12)
	await _shot("60l_awakened_banner")
	await _step(200)
	hud.hide_banner()

	# 60g. 技能树(觉醒之后): 多出来的 Saint Edge 和天生具备的 God Blade(1 级); Charge Strike 的指令锁着——格子左上角一把小锁,
	# 鼠标停在它上面: 提示框里多一行"锁着"(树滚到最下面, 露着第 2 ~ 5 行)
	player.skills.add_sp(400)
	_learn(player, "rising_slash", 3)
	_learn(player, "triple_slash", 3)
	_learn(player, "charge_strike", 1)
	player.skills.toggle_lock("charge_strike")
	await _step(80)   # 等 "SP +400" 的飘字淡掉
	await _press("toggle_skills")
	await _step(4)
	skills_ui.reveal("god_blade")
	await _step(4)
	var strike: SkillSlot = skills_ui.tree_slot("charge_strike")
	await _mouse_move(strike.get_global_rect().get_center())
	await _step(4)
	await _shot("60g_skill_tree_awakened_lock")
	await _mouse_move(OUTSIDE)
	await _press("toggle_skills")
	# 60m. 升级(10 级起每级得一点 TP): 升级那一句的上面多一行 TP +1
	await _step(20)
	player.gain_exp(CharacterDB.exp_to_next(player.level))
	await _step(12)
	await _shot("60m_tp_level_up")
	await _step(100)

	# 60n / 60o. 中文的特性窗口(任务手册开着, 标题旁的按钮)和技能提示框里的"锁着"那一行
	await _press("switch_language")
	await _step(200)   # 等 "Language: ..." 的横幅淡没
	await _press("toggle_quests")
	await _step(4)
	await _mouse_click(quest_ui.traits_button().get_global_rect().get_center())
	await _press("toggle_quests")
	await _step(4)
	await _mouse_move(neutral)
	await _shot("60n_traits_window_zh")
	traits_ui.toggle_window()
	await _press("toggle_skills")
	await _step(4)
	skills_ui.reveal("god_blade")
	await _step(4)
	strike = skills_ui.tree_slot("charge_strike")
	await _mouse_move(strike.get_global_rect().get_center())
	await _step(4)
	await _shot("60o_skill_lock_zh")
	await _press("switch_language")
	await _step(2)
	await _drop(main)

## 61 / 61b. 通关重置技能冷却。只重拍这一组的时候在命令后面加 -- --part=clear。每张说的是什么见文件开头
func _capture_cooldown() -> void:
	# 61. Boss 房里刚放了战吼和升龙斩: 技能栏的两格盖着冷却(暗色的遮罩 + 剩几秒), 法力值条少了一截
	var main: Node2D = await _spawn()
	var game := _game(main)
	var player := game.player
	player.level = 10   # 清完这一房不升级: 通关做的事里不掺着升级
	var d := await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(d.layout.boss_cell)
	# 进房就先关 AI 再等: 等 40 帧的这段时间里怪在游走(方向是没设种子的随机数), 等完再关它们停在哪每遍不一样——
	# 房里那只史莱姆有的那一遍游走到升龙斩够得着的地方(Hits dealt 1、连击数那块挂着 1 hit)、有的那一遍够不着(Hits dealt 0), 61 两遍拍出来不一样。
	# 现在它停在刷出来的位置, 这一刀够不着: Hits dealt 0, 连击数那块不显示
	_pacify(main)
	await _step(40)
	# 和 15c 一样的站位: Boss 在人物斜前方的一格(不同格, 升龙斩够不着它), 它头顶的信息不被右上的面板挡住
	var boss_mon: Monster = d.room.monsters[0]
	var mid: Vector2 = d.room.center
	boss_mon.global_position = mid + Vector2(-80.0, 165.0)
	_move_to(d, mid + Vector2(-290.0, 0.0))
	player.facing = 1
	player.skills.learn("war_cry", 1)
	player.skills.set_slot(0, "war_cry")
	player.skills.learn("rising_slash", 1)
	player.skills.set_slot(1, "rising_slash")
	main.get_node("Battle").debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(170)   # 等出场横幅淡掉
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(30)   # 战吼的施放动作播完
	Input.action_press("skill_2")
	await _step(1)
	Input.action_release("skill_2")
	await _step(12)   # 升龙斩的判定生效中: 橙色的弧光刚出来
	await _shot("61_cooldown_running")
	# 61b. 清空 Boss 房 = 通关: 通关横幅和结算画面, 技能栏两格的遮罩没了, 法力值条满了(通关回满)
	_kill_all(main)
	await _step(40)
	await _shot("61b_cooldown_reset_on_clear")
	await _drop(main)

## 一个只允许一种事件的测试地牢(拍奇遇房用): 名字 / 等级 / 房间数照 like, 奇遇房抽到的一定是 event 这一种。
## 不直接改配置里的地牢: 房间里是哪一件事件由房间自己的种子定, 真正的地牢里三种轮着来
func _event_dungeon(like: GameData.DungeonDef, event: String) -> GameData.DungeonDef:
	var def := GameData.DungeonDef.new(like.id, like.display_name, like.level, like.room_count, like.grid_size)
	var one := GameData.SpawnDef.new()
	one.id = event
	def.events.append(one)
	return def

## 62 ~ 62k. 奇遇房的事件。只重拍这一组的时候在命令后面加 -- --part=events。每张说的是什么见文件开头
func _capture_events() -> void:
	var main: Node2D = await _spawn()
	var player: Player = _game(main).player
	main.get_node("Battle").debug_draw = false   # 这一组拍的是事件和飘字, 不要调试绘制
	# 起点房在原点, Boss 房在它上面(锚格在左下角, 挨着起点房), 左 / 右 / 下各一个奇遇房(都只挨着起点房); 拍的都是右边那一间
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i.ZERO), RoomDef.new(Vector2i(0, -1), Vector2i(3, 2), RoomDef.Kind.BOSS, Vector2i.ZERO),
		RoomDef.new(Vector2i(-1, 0), Vector2i.ONE, RoomDef.Kind.EVENT), RoomDef.new(Vector2i(1, 0), Vector2i.ONE, RoomDef.Kind.EVENT),
		RoomDef.new(Vector2i(0, 1), Vector2i.ONE, RoomDef.Kind.EVENT)], Vector2i.ZERO, Vector2i(0, -1))
	var trail := WorldDB.dungeon("forest_trail")
	# 进右边那间奇遇房; 等多少帧: banner = 进房间时的横幅还在(2 秒多)的时候拍, 不然等它淡掉再拍飘字
	var enter_event_room = func(show_banner: bool) -> Dungeon:
		var here: Dungeon = _dungeon(main)
		here.jump_to(Vector2i(1, 0))
		await _step(30 if show_banner else 170)
		return here
	# 62. 歇脚点(商人): 人物站在旁边(不挡着名字), 头顶的 X 键帽, 进房间时的横幅
	var d := await _enter_dungeon(main, _event_dungeon(trail, "rest_stop"), layout)
	d = await enter_event_room.call(true)
	player.global_position = d.room.center + Vector2(96.0, 48.0)
	player.velocity = Vector2.ZERO
	player.facing = -1
	await _step(12)
	await _shot("62_event_merchant")
	# 62b. 按 X 开的商店(地牢里)
	await _press("pick_up")
	await _step(12)
	await _shot("62b_event_shop")
	await _press("ui_cancel")
	await _step(4)
	# 62c. 宝箱: 奇遇房的正中
	d = await _enter_dungeon(main, _event_dungeon(trail, "buried_chest"), layout)
	d = await enter_event_room.call(true)
	player.global_position = d.room.center + Vector2(-150.0, 30.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(12)
	await _shot("62c_event_chest")
	# 62d. 两招打碎 = 开了: 碎片、掉一地的东西和金币
	var smash := AttackDef.make({"damage": 1, "duration": 0.6, "active_from": 0.05, "active_to": 0.1, "box": Rect2(-300.0, 0.0, 600.0, 60.0),
		"hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "lunge": 0.0})
	player.start_attack(smash)
	await _step(45)
	seed(5)   # 宝箱掉什么、掉在哪儿是随机的: 固定种子, 每次拍到的一样
	player.start_attack(smash)
	await _step(34)
	await _shot("62d_event_chest_opened")
	# 62e. 治疗之泉: 人物缺着一截血和蓝, 按 X: 头顶飘 +N HP / +N MP, 泉暗下去(这一趟用过了)
	d = await _enter_dungeon(main, _event_dungeon(trail, "healing_spring"), layout)
	d = await enter_event_room.call(false)
	player.global_position = d.room.center + Vector2(-96.0, 48.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	player.hp = int(player.max_hp * 0.3)
	player.mp = player.max_mp * 0.2
	await _step(12)
	await _press("pick_up")
	await _step(10)
	await _shot("62e_event_spring")
	# 62f ~ 62i. 赌一把(幸运罐): 62f 是它自己(横幅 + X 键帽); 结果本来是按权重抽的, 这里把这一个罐子的事件换成只有一种结果的
	d = await _enter_dungeon(main, _event_dungeon(trail, "lucky_pot"), layout)
	d = await enter_event_room.call(true)
	var pot := d.room.event_object as RoomEvent
	player.global_position = d.room.center + Vector2(-96.0, 48.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	player.inventory.gold = 500
	await _step(12)
	await _shot("62f_event_gamble")
	var only = func(outcome: Dictionary) -> void:
		var one := EventDef.new()
		one.id = pot.def.id
		one.display_name = pot.def.display_name
		one.kind = EventDef.Kind.GAMBLE
		one.price = pot.def.price
		one.per_level = pot.def.per_level
		one.uses = 0   # 不限次(EventDef 的默认是 1: 不写的话赌一次就不能再赌了)
		one.outcomes = [outcome]
		pot.def = one
	only.call({"weight": 1.0, "drop_table": "lucky_pot"})   # 62g. 赢: 掉落表里的东西和金币撒在脚边, 头顶飘花掉的(-N G)
	await _step(135)   # 等横幅淡掉
	seed(3)   # 掉什么、撒在哪儿是随机的: 固定种子, 每次拍到的一样
	await _press("pick_up")
	await _step(18)
	await _shot("62g_event_gamble_loot")
	for g in _ground(main):   # 赢来的东西就在脚边: 不收走的话下一次按 X 是捡东西
		g.remove()
	for pile in _piles(main):
		pile.take(pile.amount)
	await _step(6)
	only.call({"weight": 1.0, "damage_pct": 15.0})   # 62h. 输: 掉了最大 HP 的 15%
	await _press("pick_up")
	await _step(10)
	await _shot("62h_event_gamble_damage")
	only.call({"weight": 1.0})   # 62i. 什么都没有
	await _step(40)   # 等上一句飘字没了
	await _press("pick_up")
	await _step(10)
	await _shot("62i_event_gamble_nothing")
	# 62j / 62k. 中文: 商人(横幅 + 名字 + X 键帽)、用了之后的治疗之泉
	I18n.set_locale("zh_CN")
	d = await _enter_dungeon(main, _event_dungeon(trail, "rest_stop"), layout)
	d = await enter_event_room.call(true)
	player.global_position = d.room.center + Vector2(96.0, 48.0)
	player.velocity = Vector2.ZERO
	player.facing = -1
	await _step(12)
	await _shot("62j_event_merchant_zh")
	d = await _enter_dungeon(main, _event_dungeon(trail, "healing_spring"), layout)
	d = await enter_event_room.call(false)
	player.global_position = d.room.center + Vector2(-96.0, 48.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	player.hp = int(player.max_hp * 0.3)
	player.mp = player.max_mp * 0.2
	await _step(12)
	await _press("pick_up")
	await _step(10)
	await _shot("62k_event_spring_zh")
	I18n.set_locale("en")
	await _step(2)
	await _drop(main)

## 63 ~ 63v. 资源接入: 背景图 / 摆设和门的画面 / 障碍物表 / 陷阱 / 可破坏物的画面 / 特效表 / 掉落图和图标 / 选项窗口的音量 / 界面皮肤 / 大地图的底图。
## 只重拍这一组的时候在命令后面加 -- --part=resources。前半用的是配置里真的写着的(城镇北区的背景图和木牌、毒沼泽的背景图、女巫实验室的石柱、
## 尖刺陷阱、补给箱、特效表、炉火之刃的掉落图), 后半有几样真的配置里没写、是探针临时塞进去的(特效表里的 swing、整套皮肤、大地图的底图), 拍完都读回真的。
## 每张说的是什么见文件开头
func _capture_resources() -> void:
	var quiet := func(_m: String) -> void: pass
	# 63 ~ 63d. 这四张把三块面板收起来, 好看清背景图。63. 北区: 这条街自己的背景图(任务 57 生成的; 铺满, 不再画程序画的地面和分格)和一块带画面的木牌(挡路), 人物站在街上
	var main: Node2D = await _spawn()
	var game := _game(main)
	var player: Player = game.player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	var hud: CanvasLayer = main.get_node("HUD")
	hud.set_panels_hidden(true)   # 三块面板整个收起来: 背景图露出来(显不显示 HUD 每帧都在定, 不能从这儿直接改 visible)
	var town: PlaceMap = game.place
	var north := town.def.place_of_portal("strum")
	town.jump_to(north.cell)
	await _step(130)   # 等镜头滑过去、街区名的横幅淡掉
	var place: Place = town.current
	player.global_position = place.to_global(Vector2(640.0, 560.0))   # 开局那一排: 木牌在左前(400, 588), 卫兵在它右边(560, 592)
	player.velocity = Vector2.ZERO
	player.facing = -1
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着。别挪到 (200, 640): 那是快捷栏第 2 格的角上, 这一下移动系统送回来了就在那一格画出悬停的白框、
	# 没送到就不画——同一份代码两遍拍出来不一样(任务 65 查出来的: 63 ~ 63i 有一遍多了框; 基线自己两遍里 76 ~ 78 那 10 张不稳, 也只差它)
	await _step(4)
	await _shot("63_town_backdrop")
	# 63b. 东门通往 Absus 的门: 区域自己配的画面(任务 57 起七个大陆都配了生成的图)
	var east := town.def.place_of_portal("absus")
	town.jump_to(east.cell)
	await _step(130)   # 等镜头滑过去、街区名的横幅淡掉
	place = town.current
	player.global_position = place.arrival_at_portal("absus") + Vector2(60.0, -40.0)   # 站在门跟前偏右一点, 不挡着门洞; 左边是陶罐 / 木桶, 右边是卫兵
	player.facing = 1
	await _step(4)
	await _shot("63b_gate_picture")
	await _drop(main)

	# 63c / 63d. 毒沼泽(配置里写了背景图和配乐): 普通房间是沼泽大厅, Boss 房是另一张
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)   # 同上
	var marsh := WorldDB.dungeon("poison_marsh")
	var d := await _enter_dungeon(main, marsh, _layout(marsh))
	d.jump_to(_monster_room(d))
	await _step(170)
	_pacify(main)
	_move_to(d, d.room.center)
	player.velocity = Vector2.ZERO
	await _step(10)
	await _shot("63c_dungeon_backdrop")
	d.jump_to(d.layout.boss_cell)
	await _step(170)   # 等 Boss 房的出场横幅淡掉
	_pacify(main)
	_move_to(d, d.room.center)
	player.velocity = Vector2.ZERO
	await _step(10)
	await _shot("63d_boss_backdrop")
	await _drop(main)

	# 63e. 女巫实验室: 障碍是障碍物表里的种类——带画面的石柱和程序画的石块。找一个摆着石柱的普通房间
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	var lab := WorldDB.dungeon("witch_lab")
	d = await _enter_dungeon(main, lab, _layout(lab))
	var pillar: Obstacle = null
	for c in d.layout.cells:
		if d.layout.room(c).kind != RoomDef.Kind.NORMAL:
			continue
		d.jump_to(c)
		for node in _dungeon(main).room.world.get_children():
			if node is Obstacle and not (node is Breakable) and not (node as Obstacle).visual.is_empty():
				pillar = node
		if pillar != null:
			break
	if pillar == null:   # 这一趟的普通房间都抽到了石块: 自己摆一根
		d.jump_to(_monster_room(d))
		pillar = ObstacleDB.spawn("ruin_pillar")
		pillar.position = Vector2(604.0, 450.0)
		_dungeon(main).room.world.add_child(pillar)
	await _step(40)
	_pacify(main)
	_move_to(d, pillar.to_global(Vector2(pillar.size.x * 0.5, pillar.size.y)) + Vector2(-96.0, 24.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(10)
	# 石柱抽在了房间的上面一行、让左上 / 右上那两块面板压住了(面板不让位: 这张截图就不看着它了): 挪到人物右下、面板的下面
	var corner := pillar.get_global_transform_with_canvas().origin
	if corner.y - pillar.block_height < 345.0:
		pillar.global_position = player.global_position + Vector2(132.0 - pillar.size.x * 0.5, 110.0 - pillar.size.y)
		await _step(2)
	await _shot("63e_obstacle_table")
	await _drop(main)

	# 63f / 63g. 补给箱(可破坏物表里带画面的): 63f 没挨过(3 帧的图轮着播), 63g 挨了一下(换成裂开的图; 它要两下才碎)
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	var crate := _put_breakable(main, "supply_crate", Vector2(640.0, 500.0))
	player.global_position = Vector2(560.0, 500.0)
	player.facing = 1
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	await _step(4)
	await _shot("63f_crate_idle")
	var jab := AttackDef.make({"damage": 1, "duration": 0.4, "active_from": 0.05, "active_to": 0.1, "box": Rect2(10.0, -50.0, 150.0, 90.0), \
		"hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "lunge": 0.0})
	player.start_attack(jab)
	await _until(func() -> bool: return not is_instance_valid(crate) or crate.left < crate.def.hits, 40)
	await _step(16)   # 等挨打的那一下白光没了、动作播完
	await _shot("63g_crate_hit")
	await _drop(main)

	# 63h / 63i. 尖刺陷阱(陷阱表里带画面的: 待机 / 要弹了 / 弹着各一张图)和没有画面、程序画成铁板的针陷阱:
	# 63h 都待机, 63i 尖刺弹着——人物站在上面挨了一下
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	var spikes := _put_trap(main, "spike_trap", Vector2(640.0, 464.0))
	_put_trap(main, "needle_trap", Vector2(820.0, 464.0))
	player.global_position = Vector2(520.0, 480.0)
	player.facing = 1
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	await _step(4)
	await _shot("63h_trap_armed")
	player.global_position = spikes.area().get_center() + Vector2(0.0, 6.0)
	await _until(func() -> bool: return spikes.state == Trap.State.FIRE, 240)
	await _step(4)
	await _shot("63i_trap_fire")
	await _drop(main)

	# 63j ~ 63n. 特效表里的五种(配置里写了 hit / crit / miss / die / level_up; 没写的 swing 还是程序画的挥砍), 都在单房间里一剑砍出来
	var strike = func(shot_name: String, id: String, hp: int, at: Vector2, stands: Vector2, crit: float, evade: float, level_up: bool) -> void:
		var one: Node2D = await _spawn_single()
		var who: Player = _game(one).player
		one.get_node("Battle").debug_draw = false
		var target: Monster = _spawn_monster_at(one, id, at, hp)
		target.evasion = evade
		who.global_position = stands
		who.facing = 1
		who.crit_rate = crit
		if level_up:
			who.exp = CharacterDB.exp_to_next(1) - CharacterDB.monster_exp(5, 1, 1)
		await _step(6)
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		await _step(11)   # 第 6 ~ 7 帧那一下已经落了, 再等几帧飘字升起来
		await _shot(shot_name)
		await _step(40)
		await _drop(one)
	await strike.call("63j_fx_hit", "slime", 500, Vector2(720, 464), Vector2(620, 464), 0.0, 0.0, false)
	await strike.call("63k_fx_crit", "slime", 500, Vector2(720, 464), Vector2(620, 464), 100.0, 0.0, false)
	await strike.call("63l_fx_miss", "mirage_slime", 0, Vector2(470, 416), Vector2(400, 416), 0.0, 1000.0, false)
	await strike.call("63m_fx_die", "slime", 13, Vector2(720, 464), Vector2(620, 464), 0.0, 0.0, false)
	await strike.call("63n_fx_level_up", "slime", 13, Vector2(720, 464), Vector2(620, 464), 0.0, 0.0, true)

	# 63o. 地上的东西: 带掉落图的装备躺在地上是那张图(炉火之刃), 没写的是图标(铁剑), 金币堆也是一张图
	main = await _spawn_single()
	player = _game(main).player
	main.get_node("Battle").debug_draw = false
	var room: Room = _dungeon(main).room
	var spot: Vector2 = room.world.to_local(Vector2(540.0, 500.0))
	GroundItem.place(room.world, room.arena, spot, ItemStack.new(ItemDB.item("drop_art_blade")))
	GroundItem.place(room.world, room.arena, spot + Vector2(110.0, 0.0), ItemStack.new(ItemDB.item("iron_sword")))
	GroundGold.place(room.world, room.arena, spot + Vector2(220.0, 0.0), 25)
	player.global_position = Vector2(400.0, 520.0)
	player.facing = 1
	await _step(50)   # 等弹出来落定
	await _shot("63o_drop_pictures")
	await _drop(main)

	# 63p. 物品栏窗口里停在带掉落图的装备上: 格子里和提示框里的图标是从掉落图上裁出来的一块
	main = await _spawn()
	player = _game(main).player
	var items: CanvasLayer = main.get_node("ItemUI")
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.inventory.add(ItemDB.item("drop_art_blade"))
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(items.slot_view(_ref_of(player.inventory, "drop_art_blade")).get_global_rect().get_center())
	await _step(2)
	await _shot("63p_icon_from_drop")
	await _mouse_move(OUTSIDE)
	await _press("toggle_inventory")
	await _step(2)

	# 63q / 63r. 选项窗口 Game 页下面的三条音量(音乐 / 音效 / 配音): 拖到别的数, 旁边的数跟着变; 63r 中文
	var sys: SystemUI = main.get_node("SystemUI")
	await _press("ui_cancel")
	await _step(2)
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _step(2)
	sys.volume_slider("bgm").value = 40.0
	sys.volume_slider("sfx").value = 75.0
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("63q_options_volume")
	I18n.set_locale("zh_CN")
	await _step(4)
	await _mouse_move(MENU_IDLE)
	await _shot("63r_options_volume_zh")
	I18n.set_locale("en")
	await _step(4)
	Settings.reset_options()
	Sound.apply_volumes()
	await _drop(main)

	# 63s. 特效表里配了 swing 的时候(探针: 真的表里没有): 挥砍不画程序画的弧光, 放表里那一段(跟着朝向翻); 打中那一下还是表里的 hit
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	FxDB._reset()
	FxDB._parse({"effects": {"hit": {"sheet": "res://assets/fx/spark.png", "frame": [48, 48], "fps": 20}, \
		"swing": {"image": "res://assets/fx/glow.png", "time": 0.3, "facing": true}}})
	FxDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var slime: Monster = _spawn_monster_at(main, "slime", Vector2(720, 464), 500)
	player.global_position = Vector2(600, 464)
	player.facing = 1
	await _step(6)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(9)
	await _shot("63s_table_swing")
	await _step(40)
	await _drop(main)
	FxDB._reset()
	FxDB.ensure_loaded()

	# 63t / 63u. 整套皮肤(探针: 真的皮肤表里只写了鼠标和选人界面的背景图): 字体、面板和按钮的九宫格图、三条状态条的填充图。
	# 63t 城镇里开着物品栏窗口, 63u 系统菜单里打开的选项窗口
	SkinDB._reset()
	SkinDB._parse({"font": "res://assets/fonts/placeholder.fnt", "font_size": 18, "cursor": "res://assets/ui/skin/cursor.png", \
		"title_bg": "res://assets/ui/title_bg.png", "panel": {"image": "res://assets/ui/skin/panel.png", "margin": 10}, \
		"button": {"image": "res://assets/ui/skin/button.png"}, \
		"bars": {"hp": "res://assets/ui/skin/hp_fill.png", "mp": "res://assets/ui/skin/mp_fill.png", "exp": "res://assets/ui/skin/exp_fill.png"}})
	SkinDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	main = await _spawn()
	items = main.get_node("ItemUI")
	sys = main.get_node("SystemUI")
	battle = main.get_node("Battle")
	battle.debug_draw = false
	await _step(170)
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(OUTSIDE)
	await _shot("63t_skin")
	await _press("toggle_inventory")
	await _press("ui_cancel")
	await _step(2)
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("63u_skin_options")
	await _drop(main)
	SkinDB._reset()
	SkinDB.ensure_loaded()
	UiKit.install_skin(get_tree())

	# 63v. 世界地图的底图(探针: world.json 顶上的 map, 真的配置里没写): 换掉程序画的海, 陆地 / 路 / 名字照旧画在它上面
	main = await _spawn()
	battle = main.get_node("Battle")
	battle.debug_draw = false
	WorldDB._map = Art.parse_backdrop("res://assets/ui/world_map_test.png", "probe", quiet)
	await _step(170)
	await _press("toggle_world_map")
	await _step(6)
	await _shot("63v_world_map_backdrop")
	WorldDB._map = {}
	await _drop(main)

## 64 ~ 64n. 大陆地图和城镇的九个街区。只重拍这一组的时候在命令后面加 -- --part=world。每张说的是什么见文件开头
func _capture_world() -> void:
	# 64. 新人物的大地图: 点了世界地图上的 Sylvana, 放大成它的大陆地图。底是按大陆的颜色程序铺的一块, 一条虚线的路按顺序串起 8 个地牢,
	#     每个地牢一张程序画的占位图片(没配图的样子: 左上角推荐等级, 下面一条名字), 左上角多了 World map; 第一个地牢选着(金框),
	#     其余的没到等级: 图片上是锁、边框是暗的。右边: 大陆的名字 / 等级范围 / 一句介绍, 地牢的列表(一次露 4 行, 多的滚动), 选中的地牢和难度
	var main: Node2D = await _spawn()
	var game := _game(main)
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	var world_map: WorldMapUI = main.get_node("WorldMapUI")
	Input.warp_mouse(_to_window(Vector2(640.0, 690.0)))   # 鼠标别停在小地图上
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_world_map")
	await _step(6)
	await _mouse_click(world_map.area_center(WorldDB.area("sylvana")))
	await _step(6)
	await _shot("64_continent_map")
	# 64b. 点了还没到等级的大陆(Ignis 要 Lv.6): 照样放大, 每张图片上都是锁, 列表每一行都是灰的, 难度块全锁着、Enter 是灰的, 下面红字写还差几级
	await _mouse_click(world_map.back_button().get_global_rect().get_center())
	await _mouse_click(world_map.area_center(WorldDB.area("ignis")))
	await _step(6)
	await _shot("64b_continent_map_locked")
	await _drop(main)

	# 64c / 64d. 满级的人物看 Strum 的大陆地图: 通关过的地牢, 图片的边框是已经通关的最高一档难度的颜色(Normal 灰白 / Expert 蓝 / Master 紫 / King 金), 列表里也一样;
	#     在地图上点了最后一个地牢(Skyvault Gallery)的图片: 列表一次只露 4 行, 它那一行滚到看得见(滚动条跟着下去); 鼠标停在 Static Ruins 上(白框)。
	#     点了左上角的 World map: 回到世界地图, 选中的大陆还选着(陆地描金边); 等级 / 任务 / 通关记录都给上, 七个大陆都开着(没有暗色和锁)
	main = await _spawn()
	game = _game(main)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	world_map = main.get_node("WorldMapUI")
	await _step(170)
	game.player.level = 30
	game.cleared = {"tower_base": 4, "arc_plain": 3, "thunder_gorge": 2, "stormsand_sea": 1, "sealed_hall": 4, "rail_graveyard": 3, "static_ruins": 2}
	_finish_all_quests(main)
	game._rescan_unlocks()
	await _press("toggle_world_map")
	await _step(2)
	await _mouse_click(world_map.area_center(WorldDB.area("strum")))
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("tower_summit")))
	await _mouse_move(world_map.marker_center(WorldDB.dungeon("static_ruins")))
	await _step(4)
	await _shot("64c_continent_map_cleared")
	game.cleared["tower_summit"] = 1
	game.cleared["storm_eye"] = 1
	game.cleared["ancient_ruins"] = 1
	game._rescan_unlocks()
	await _mouse_click(world_map.back_button().get_global_rect().get_center())
	await _mouse_move(world_map.back_button().get_global_rect().position + Vector2(4.0, 440.0))   # 海面上: 哪块陆地都不停
	await _step(4)
	await _shot("64d_world_map_all_open")
	await _drop(main)

	# 64e. 从霜门坊的霜门走进去(Lv.15, Generator Core 通关过: Nordheim 开着): 门还开在身后(压暗了), 大地图直接开在 Nordheim 的大陆地图上、选中它的第一个地牢
	main = await _spawn()
	game = _game(main)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	var town := game.place as PlaceMap
	var frost := _district_of_gate(town, "nordheim")
	town.jump_to(frost.cell)
	await _step(130)
	game.player.level = 15
	game.cleared = {"sealed_hall": 1}
	_finish_all_quests(main)
	game.player.global_position = frost.arrival_at_portal("nordheim")
	game.player.facing = -1
	await _step(4)
	game.open_world_map("nordheim")
	await _step(6)
	await _shot("64e_continent_map_from_gate")
	await _drop(main)

	# 64f / 64g. 探针(真的配置里没写、拍完读回真的): 配了图的样子, 满级的人物看 Sylvana 的大陆地图。
	#     64f: 区域的 map(大陆地图的底图)——换掉程序铺的那一块, 虚线的路和地牢的图片照旧画在上面;
	#     64g: 再给每个地牢配 picture(图片; 这里拿道具的图标顶替, 真的要另画)——换掉程序画的占位
	main = await _spawn()
	game = _game(main)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	world_map = main.get_node("WorldMapUI")
	await _step(170)
	game.player.level = 30
	_finish_all_quests(main)
	game._rescan_unlocks()
	var quiet := func(_m: String) -> void: pass
	var sylvana := WorldDB.area("sylvana")
	var real_map: Dictionary = sylvana.map_bg   # 翠郁大陆真的配了底图和图片(任务 52): 探针拍完要读回它们, 不是清空
	var real_pictures := {}
	for d in sylvana.dungeons:
		real_pictures[d.id] = d.picture
	sylvana.map_bg = Art.parse_backdrop("res://assets/backgrounds/marsh_hall.png", "probe", quiet)
	await _press("toggle_world_map")
	await _step(2)
	await _mouse_click(world_map.area_center(sylvana))
	await _step(6)
	await _shot("64f_continent_map_backdrop")
	var pictures := {"forest_trail": "slime_jelly", "bloomway": "potion_cure", "elder_canopy": "hunting_sword", "thunder_ruins": "ogre_tusk",
		"crystal_roots": "element_shard", "still_lake": "potion_mp_large", "root_labyrinth": "barkskin_belt", "poison_marsh": "potion_antidote"}
	for d in sylvana.dungeons:
		d.picture = Art.parse_backdrop("res://assets/icons/%s.png" % pictures[d.id], "probe", quiet)
	await _step(6)
	await _shot("64g_continent_map_pictures")
	sylvana.map_bg = real_map
	for d in sylvana.dungeons:
		d.picture = real_pictures[d.id]
	await _drop(main)

	# 64h. 城镇小地图: 九个街区——广场在正中(金色的方块: 人物在这儿), 四条街通向四方, 四个角上是四座门坊; 鼠标停在左上角的霜门坊上(白边),
	#      面板下面写着它的名字和通向的大陆。方块里只画有用的记号: 上沿朝上的箭头 = 通向大陆的晶门(颜色 = 那个大陆的颜色), 下沿的金币 = 开店的 NPC;
	#      线 = 走得通(粗的是开放的街道, 细的是门洞)
	main = await _spawn()
	game = _game(main)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	town = game.place as PlaceMap
	var town_hud: CanvasLayer = main.get_node("HUD")
	var town_map: TownMap = town_hud.town_map()
	Input.warp_mouse(_to_window(Vector2(640.0, 660.0)))
	await _step(170)   # 等地名横幅淡掉
	Input.warp_mouse(_to_window(town_map.global_position + town_map.cell_rect(Vector2i(-1, -1)).get_center()))
	await _step(4)
	await _shot("64h_town_map_nine")
	Input.warp_mouse(_to_window(Vector2(640.0, 660.0)))   # 鼠标别停在小地图上
	# 64i. 东门(和广场一样深): 通向 Absus 的晶门(生成的画面, 任务 57), 门洞里的光是大陆的颜色; 门牌往右挪开说明面板
	await _shoot_district(main, town.def.place_of_portal("absus").cell, "64i_town_east_gate")
	# 64j ~ 64m. 四个角上的门坊(纵深 224): 霜门(蓝)/ 天门(浅蓝)/ 烬门(红)/ 荒门(黄), 门洞里的光和门牌的边是通向的那个大陆的颜色; 门牌往右挪开说明面板
	for ward: Array in [["nordheim", "64j_town_frost_gate"], ["zephyr", "64k_town_sky_gate"], ["ignis", "64l_town_ember_gate"], ["terra", "64m_town_barren_gate"]]:
		await _shoot_district(main, town.def.place_of_portal(str(ward[0])).cell, str(ward[1]))
	# 64n. 中文的城镇小地图(人物回到广场, 鼠标停在霜门坊上)
	town.jump_to(Vector2i.ZERO)
	await _step(130)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	I18n.set_locale("zh_CN")
	await _step(4)
	Input.warp_mouse(_to_window(town_map.global_position + town_map.cell_rect(Vector2i(-1, -1)).get_center()))
	await _step(4)
	await _shot("64n_town_map_zh")
	I18n.set_locale("en")
	await _step(4)
	await _drop(main)

## 69 ~ 69k. 生成的美术(任务 52 的试验)。只重拍这一组的时候在命令后面加 -- --part=art。都是配置里真的写着的。每张说的是什么见文件开头
func _capture_art() -> void:
	# 69. 集市广场: 任务 57 重出的背景图(墙脚线在 47% 那条线上、前立面在 82%; 门洞 / 台阶 / 人物 / 水池照旧画在上面)和带着生成画面的榆树 / 摊位 / 水池 / 路灯 / 菜篮子。
	#     三块面板收起来, 好看清背景图(任务 52 那一版是两个摊位 / 两棵榆树 / 两盏路灯)
	var main: Node2D = await _spawn()
	var game := _game(main)
	var player: Player = game.player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	Input.warp_mouse(_to_window(Vector2(640.0, 150.0)))   # 天上, 底下哪个格子也没停着(停在快捷栏上会画出悬停的框)
	await _step(170)   # 等地名横幅淡掉
	player.global_position = Vector2(610.0, 486.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(4)
	await _shot("69_town_square_art")
	# 69b. 西巷: 这条街的第一间民房带着生成的画面(任务 57 重出的; 占地 / 挡路不变); 人物站在民房和翠门之间
	var town: PlaceMap = game.place
	town.jump_to(Vector2i(-1, 0))
	await _step(130)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	var lane: Place = town.current
	player.global_position = lane.to_global(Vector2(500.0, 500.0))   # 民房的占地到 x 460, 翠门的触发区从 x 540 起: 站在两者之间
	player.velocity = Vector2.ZERO
	player.facing = -1
	await _step(4)
	await _shot("69b_west_lane_house")
	await _drop(main)

	# 69c / 69d. 满级的人物看翠郁大陆的大陆地图(生成的底图 + 八张生成的图片): 通关过的边框是已经通关的最高一档难度的颜色, 没通关过的是灰的;
	#     点了虫巢废墟的图片(列表滚到看得见), 鼠标停在静谧之湖上(白框)。69d 是中文的
	main = await _spawn()
	game = _game(main)
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	var world_map: WorldMapUI = main.get_node("WorldMapUI")
	await _step(170)
	game.player.level = 30
	game.cleared = {"forest_trail": 4, "bloomway": 3, "elder_canopy": 2, "thunder_ruins": 1, "crystal_roots": 4, "still_lake": 3, "root_labyrinth": 2}
	_finish_all_quests(main)
	game._rescan_unlocks()
	await _press("toggle_world_map")
	await _step(2)
	await _mouse_click(world_map.area_center(WorldDB.area("sylvana")))
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("thunder_ruins")))
	await _mouse_move(world_map.marker_center(WorldDB.dungeon("still_lake")))
	await _step(4)
	await _shot("69c_continent_map_art")
	I18n.set_locale("zh_CN")
	await _step(4)
	await _shot("69d_continent_map_art_zh")
	I18n.set_locale("en")
	await _step(4)
	await _drop(main)

	# 69e ~ 69i. 孢子温室(手摆的布局: 起点房和一间普通房是一屏大, 一间普通房两屏宽, Boss 房 3 x 2)。一屏大的房间用生成的背景图。
	#     房间里自己掷出来的可破坏物收掉, 摆上这个大陆的三种: 陶花盆 / 玻璃培养罐 / 缠藤的木箱(两个, 一个挨打用)
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	var greenhouse := WorldDB.dungeon("forest_trail")
	var d := await _enter_dungeon(main, greenhouse, _art_layout())
	d.jump_to(Vector2i(1, 0))
	_pacify(main)        # 先定住再推帧: 怪要站在刷出来的那一刻的位置上
	_hold_still(main)    # 待机的动画停在第一帧: 两遍拍出来才一样
	await _step(170)   # 等换房间的横幅淡掉
	var world: Node2D = d.room.world
	for node in world.get_children():
		if node is Breakable:
			node.queue_free()
	await _step(1)
	_put_breakable(main, "syl_flowerpot", Vector2(596.0, 446.0))     # 人物左边(这一间掷出来的障碍物在左下和右中, 让开)
	_put_breakable(main, "syl_jar", Vector2(520.0, 398.0))
	_put_breakable(main, "syl_crate", Vector2(1040.0, 410.0))
	var crate: Breakable = _put_breakable(main, "syl_crate", Vector2(1010.0, 500.0))
	player.global_position = d.room.to_global(Vector2(680.0, 480.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	Input.warp_mouse(_to_window(Vector2(620.0, 420.0)))   # 两块面板之间的空地上, 什么都不悬停
	await _step(6)
	await _shot("69e_greenhouse_room")
	# 69f. 同一间房, 三块面板收起来
	main.get_node("HUD").set_panels_hidden(true)
	await _step(4)
	await _shot("69f_greenhouse_room_clear")
	main.get_node("HUD").set_panels_hidden(false)
	# 69g ~ 69i. 木箱的三个样子, 镜头放大 3 倍近看: 一屏大的房间镜头对着房间正中, 放大后看得见的是正中的 427 x 240。面板收起来。
	#     69e 摆的那几个收掉(花盆就站在这一拳的判定框里, 会被顺手打碎、撒一地金币); 怪(AI 关着)挪到左边镜头外面——收掉的话这一间就算清空了,
	#     会弹出 ROOM CLEARED 的横幅; 左边一个没挨过打的木箱作对照, 人物右边那个挨两下(这一拳的判定框够不着左边那个)
	main.get_node("HUD").set_panels_hidden(true)
	d.camera.zoom = Vector2(3.0, 3.0)
	for node in world.get_children():
		if node is Breakable:
			node.queue_free()
	var out_of_view: Array[Vector2] = [Vector2(150.0, 440.0), Vector2(100.0, 560.0), Vector2(40.0, 520.0)]
	for i in range(d.room.monsters.size()):
		(d.room.monsters[i] as Node2D).global_position = d.room.to_global(out_of_view[i % out_of_view.size()])
	await _step(1)
	_put_breakable(main, "syl_crate", Vector2(500.0, 430.0))
	crate = _put_breakable(main, "syl_crate", Vector2(720.0, 436.0))
	player.global_position = d.room.to_global(Vector2(580.0, 436.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(8)
	await _shot("69g_crate_idle_art")
	# 69h. 挨了一下: 换成挨过打的图(木板裂开、掉了一块), 旁边那个没挨过
	var jab := AttackDef.make({"damage": 1, "duration": 0.4, "active_from": 0.05, "active_to": 0.1, "box": Rect2(10.0, -50.0, 150.0, 90.0), \
		"hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "lunge": 0.0})
	player.start_attack(jab)
	var hit := await _until(func() -> bool: return crate.left < crate.def.hits, 40)
	await _step(22)   # 等挨打的那一下白光没了、动作播完
	await _shot("69h_crate_hit_art")
	# 69i. 第二下打碎: 碎的特效(一张图, 半秒)在它站的地方放一次。等它没了要隔着弱引用等: lambda 捕获的节点被释放之后再调用它会报错。
	#     掉出来的东西收掉: 撒在哪儿是随机的, 留着两遍拍出来不一样
	var left: WeakRef = weakref(crate)
	player.start_attack(jab)
	var broke := await _until(func() -> bool: return left.get_ref() == null, 40)
	for node in world.get_children():
		if node is GroundDrop:    # 东西和金币堆都是 GroundDrop
			node.queue_free()
	await _step(5)
	await _shot("69i_crate_break_art")
	if not hit or not broke:
		push_error("69h / 69i: the crate was not hit / not broken (hit %s, broke %s)" % [hit, broke])
	await _drop(main)

	# 69j. 毒沼泽一屏大的房间: 生成的背景图(后墙是雾里的枯树林, 下面是木板路和前立面)
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	var marsh := WorldDB.dungeon("poison_marsh")
	d = await _enter_dungeon(main, marsh, _art_layout())
	d.jump_to(Vector2i(1, 0))
	_pacify(main)
	_hold_still(main)
	await _step(170)
	player.global_position = d.room.to_global(Vector2(640.0, 480.0))
	player.velocity = Vector2.ZERO
	await _step(10)
	await _shot("69j_marsh_room_art")
	await _drop(main)

	# 69k. 孢子温室两屏宽的房间: 这种大小还没有背景图(任务 52 只出了一屏大的那一张), 还是程序画的地面和后墙
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	d = await _enter_dungeon(main, WorldDB.dungeon("forest_trail"), _art_layout())
	d.jump_to(Vector2i(2, 0))
	_pacify(main)
	_hold_still(main)
	await _step(170)
	_move_to(d, d.room.to_global(Vector2(1280.0, 480.0)))
	player.velocity = Vector2.ZERO
	await _step(10)
	await _shot("69k_greenhouse_wide_room")
	await _drop(main)

## 69 那一组用的布局(手摆的): 起点房 (0, 0) 一屏大, 普通房 (1, 0) 一屏大, 普通房 (2, 0) 两屏宽, Boss 房 (0, 1) 起 3 x 2。
## 门按锚格算: 起点 → (1, 0) → (2, 0) → Boss 房(Boss 房的锚格写在左上角, 挨着两屏宽的那间的锚格)
func _art_layout() -> DungeonLayout:
	return DungeonLayout.from_rooms([RoomDef.new(Vector2i.ZERO), RoomDef.new(Vector2i(1, 0)), RoomDef.new(Vector2i(2, 0), Vector2i(2, 1)),
		RoomDef.new(Vector2i(0, 1), Vector2i(3, 2), RoomDef.Kind.BOSS, Vector2i.ZERO)], Vector2i.ZERO, Vector2i(0, 1))

## ---------------------------------------------------------------- 主角的立绘顶替人物(70 ~ 70d)
## 用户给的立绘: 1584 x 2816 的透明底图(人物 1027 x 2775, 约九头身)。这一组让它顶替人物, 看人物(画面高度的 40%)和街区 / 房间 / 怪的比例
const LOOK_PICTURE := "res://assets/sprites/magic_girl/magic_main.png"
## 人物站着多高(场地坐标) = 画面高度的 40%: 1080p 的窗口里 432 像素。和占位的人物一样高
const LOOK_TALL := 288.0
## 立绘先缩成屏幕上这么多倍大的一张图, 画的时候再缩回去(见 _look)
const LOOK_TIMES := 2.0
## 立绘读过一次之后的结果: [整张图(人物框以外抹成透明), 人物框, 脚底那一点]。空 = 文件不在
static var _look_source_cache: Array = []

## 一列 / 一行里有没有不透明度过半的像素(给 _look_source 找人物的边用)
static func _opaque_in(img: Image, fixed: int, from: int, to: int, column: bool) -> bool:
	for other in range(maxi(from, 0), mini(to, img.get_height() if column else img.get_width()), 2):
		var a := img.get_pixel(fixed, other).a if column else img.get_pixel(other, fixed).a
		if a > 0.5:
			return true
	return false

## 立绘的原图: 读进来, 量出人物(不透明度过半的像素)的边框和两脚之间的那一点, 人物框以外抹成透明的。
## 要抹: 右下角有一块"AI生成"的标识(不透明度最大 46 / 255), 人物四周还有一圈很淡的杂点,
## 不抹的话边框一直拉到画面的边上。只读一次、量一次。量不到返回 []
static func _look_source() -> Array:
	if not _look_source_cache.is_empty():
		return _look_source_cache
	if not ResourceLoader.exists(LOOK_PICTURE):
		push_error("70: 找不到立绘 %s" % LOOK_PICTURE)
		return []
	var img: Image = (load(LOOK_PICTURE) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	# 先隔着 4 个像素粗量一个框(一定在人物里面), 四条边再往外出到头
	var x0 := img.get_width()
	var y0 := img.get_height()
	var x1 := -1
	var y1 := -1
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			if img.get_pixel(x, y).a > 0.5:
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
	while x0 > 0 and _opaque_in(img, x0 - 1, y0 - 4, y1 + 5, true):
		x0 -= 1
	while x1 < img.get_width() - 1 and _opaque_in(img, x1 + 1, y0 - 4, y1 + 5, true):
		x1 += 1
	while y0 > 0 and _opaque_in(img, y0 - 1, x0, x1 + 1, false):
		y0 -= 1
	while y1 < img.get_height() - 1 and _opaque_in(img, y1 + 1, x0, x1 + 1, false):
		y1 += 1
	var box := Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)
	# 脚底那一点: 两只靴子(最下面 7% 那一段)的横向正中、最下面一行(这张图是两脚分开站的, 取两脚之间; 右脚的鞋底最低)
	var fx0 := box.end.x
	var fx1 := box.position.x
	for y in range(maxi(box.position.y, box.end.y - int(ceil(box.size.y * 0.07))), box.end.y, 2):
		for x in range(box.position.x, box.end.x, 2):
			if img.get_pixel(x, y).a > 0.5:
				fx0 = mini(fx0, x)
				fx1 = maxi(fx1, x)
	var foot := Vector2((fx0 + fx1) * 0.5, box.end.y - 1)
	img.fill_rect(Rect2i(0, 0, img.get_width(), box.position.y), Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(0, box.end.y, img.get_width(), img.get_height() - box.end.y), Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(0, box.position.y, box.position.x, box.size.y), Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(box.end.x, box.position.y, img.get_width() - box.end.x, box.size.y), Color(0, 0, 0, 0))
	_look_source_cache = [img, box, foot]
	return _look_source_cache

## 人物在场地上 LOOK_TALL 高的一套帧: 人物的每一套动画都只有这一帧(动作不比, 只比大小 / 比例)。
## 图先用 Lanczos 缩成 LOOK_TIMES 倍大的、画的时候缩回去: 2775 像素高的原图直接交给显卡缩(默认导入的图不带 mipmap), 帽檐和发丝缩成一行一行的碎点。
## 返回 {frames, foot(图上脚底那一点), scale(图上的像素 -> 场地像素)}, 空 = 没有立绘
static func _look() -> Dictionary:
	var src := _look_source()
	if src.is_empty():
		return {}
	var box: Rect2i = src[1]
	var crop := box.grow(2)
	var s := LOOK_TIMES * LOOK_TALL / float(box.size.y)
	var img: Image = (src[0] as Image).get_region(crop)
	img.resize(maxi(1, roundi(crop.size.x * s)), maxi(1, roundi(crop.size.y * s)), Image.INTERPOLATE_LANCZOS)
	var base: SpriteFrames = load("res://assets/sprites/player/player_frames.tres")
	var frames := SpriteFrames.new()
	for anim in base.get_animation_names():
		if not frames.has_animation(anim):
			frames.add_animation(anim)
		frames.set_animation_speed(anim, base.get_animation_speed(anim))
		frames.set_animation_loop(anim, base.get_animation_loop(anim))
		frames.add_frame(anim, ImageTexture.create_from_image(img))
	return {"frames": frames, "foot": (src[2] as Vector2 - Vector2(crop.position)) * s, "scale": 1.0 / LOOK_TIMES}

## 让人物自己顶着一帧立绘站着, 脚底那一点对在人物的脚底上, 转身的时候围着它镜像。
## player.tscn 里 Anim 自己垫高半个帧(帧的底边对在人物的脚底), 换成立绘要归零, 不然人物悬在影子上面。
## 待机的动画停在第一帧(两遍拍出来才一样); 镜头 / 别的东西再让它播起来的时候再调一次
func _wear_look(player: Player) -> void:
	_look_apply(player.anim.sprite, _look())
	player.anim.sprite.position = Vector2.ZERO
	player.anim.pause()
	player.anim.sprite.frame = 0

static func _look_apply(sprite: AnimatedSprite2D, look: Dictionary) -> void:
	sprite.sprite_frames = look.frames
	sprite.centered = false
	sprite.offset = -look.foot
	sprite.scale = Vector2(look.scale, look.scale)
	sprite.animation = &"idle"
	sprite.stop()
	sprite.frame = 0

## 70 ~ 70d. 主角的立绘顶替人物(画面高度的 40%), 看它和街区 / 房间 / 怪的比例。只重拍这一组的时候在命令后面加 -- --part=look。每张说的是什么见文件开头
func _capture_look() -> void:
	if _look_source().is_empty():
		return
	# 70 / 70b. 集市广场: 人物站在开局的落点上, 导师和守卫在两旁(说明面板是开发时才有的, 这里不开; 70b 把右上的面板也收起来)
	Game.dev_mode = false
	var main: Node2D = await _spawn()
	var game := _game(main)
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 40.0)))
	await _step(170)   # 等地名横幅淡掉
	_wear_look(game.player)
	game.player.global_position = game.place.current.to_global(game.place.current.def.spawn)
	game.player.velocity = Vector2.ZERO
	game.player.facing = 1
	await _step(4)
	_wear_look(game.player)
	await _shot("70_town_player_40")
	main.get_node("HUD").set_panels_hidden(true)
	await _step(2)
	await _shot("70b_town_player_40_nohud")
	await _drop(main)

	# 70c / 70d. 孢子温室一屏大的房间: 人物(立绘)右边站着食人魔首领, 右前方一只史莱姆, 左边两个可破坏物。70d 开着调试绘制(格线 / 包围盒), 面板收起来
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	battle.debug_draw = false
	var d := await _enter_dungeon(main, WorldDB.dungeon("forest_trail"), _art_layout())
	d.jump_to(Vector2i(1, 0))
	_pacify(main)
	_hold_still(main)
	await _step(170)   # 等换房间的横幅淡掉
	# 这一间自己刷的怪和障碍物收掉(收怪会弹 ROOM CLEARED 的横幅, 等它淡掉再拍), 换成摆好的几只
	for node in d.room.world.get_children():
		if node is Monster or node is Obstacle:
			node.queue_free()
	await _step(170)
	# _spawn_monster_at 给的是地牢节点上的坐标, 这一间在第 (1, 0) 格: 生成以后改成这一间的场地坐标
	var slime := _spawn_monster_at(main, "slime", Vector2(720.0, 560.0))
	var boss := _spawn_monster_at(main, "ogre_boss", Vector2(970.0, 430.0))
	slime.global_position = d.room.to_global(Vector2(720.0, 560.0))
	boss.global_position = d.room.to_global(Vector2(970.0, 430.0))
	boss.facing = -1
	for m in [slime, boss]:
		m.anim.pause()
		m.anim.sprite.frame = 0
	_put_breakable(main, "syl_jar", Vector2(400.0, 440.0))
	_put_breakable(main, "syl_crate", Vector2(380.0, 570.0))
	_wear_look(game.player)
	game.player.global_position = d.room.to_global(Vector2(560.0, 480.0))
	game.player.velocity = Vector2.ZERO
	game.player.facing = 1
	await _step(4)
	_wear_look(game.player)
	await _shot("70c_dungeon_player_40")
	main.get_node("HUD").set_panels_hidden(true)
	battle.debug_draw = true
	await _step(2)
	await _shot("70d_dungeon_player_40_debug")
	await _drop(main)
	Game.dev_mode = true

## 65 ~ 65k. 护盾(任务 48 / 54: 盾值固定的吸收盾)。只重拍这一组的时候在命令后面加 -- --part=shields。每张说的是什么见文件开头
func _capture_shields() -> void:
	var lane := 580.0
	# 65. 物理护盾(人物直接挂上去的, 盾值 40): 食人魔的狼牙棒打在带着物理护盾的人物身上——不硬直、不击飞, 闪霸体的黄、身上泛黄光;
	#      这一下的伤害全被盾吸收(HP 不掉、没有伤害数字), 头顶飘护盾颜色的 -N; 物品栏上方的状态条上是物理护盾的图标(橙色, 被吃掉一截)和剩下的盾值。
	#      这一组拍头顶的飘字和怪物头顶的图标: 人物 288 高之后它们都在右上面板的后面, 拍场面人物的这几张把三块面板收起来
	var main := await _spawn_single()
	var player := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(760.0, lane)   # 站在食人魔身体的右边(狼牙棒够得着), 头和飘字不被它挡着
	var ogre := _spawn_monster_at(main, "ogre", Vector2(600.0, lane), 5000)
	ogre.facing = 1
	await _step(2)   # 包围盒要等一帧才跟到新位置
	player.gain_shield(CharacterDB.Shield.PHYSICAL, 30.0, 40.0)
	await _step(30)   # 身上的光亮起来
	_land_on_player(battle, player, ogre, ogre.attack)
	await _step(6)
	await _shot("65_physical_shield")
	await _step(40)
	await _drop(main)

	# 65b. 魔法护盾(人物直接挂上去的, 盾值 20): 诅咒史莱姆的魔法攻击打在带着魔法护盾的人物身上——人物并没有霸体, 但这一下不硬直、不击退, 闪霸体的黄,
	#      身上泛魔法护盾那种颜色的光(粉色), 伤害全被盾吸收, 头顶飘护盾颜色的 -N; 状态条上是魔法护盾的图标(粉色, 写着 M)和剩下的盾值
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(662.0, lane)
	var hex := _spawn_monster_at(main, "hex_slime", Vector2(620.0, lane), 5000)
	hex.facing = 1
	await _step(2)
	player.gain_shield(CharacterDB.Shield.MAGIC, 30.0, 20.0)
	await _step(80)
	_land_on_player(battle, player, hex, hex.attack)
	await _step(14)   # 挨打那一下的黄色闪光刚退(0.2 秒), 光正亮到最亮(呼吸的周期 1.26 秒, 从挂上护盾起 1.57 秒): 看得出身上泛的是魔法护盾那种颜色的光, 吸收的数字还在
	await _shot("65b_magic_shield")
	await _step(40)
	await _drop(main)

	# 65c. 怪物身上的护盾(一直有的是怪物表里那种, 这里直接挂上去): 一排三只——一直有的物理护盾(图标填满, 没有秒数)、
	#      定时的魔法护盾(挨过一下, 图标被吃掉一截)、两种都带着 + 束缚; 鼠标停在最后一只上, 图标下面写出名字、盾值和还剩几秒。面板收起来, 中间那只的头顶信息露出来
	main = await _spawn_single()
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	await _shield_row(main)   # 它里面有 await: 不等它就往下走, 它会在人物所在的场景收掉之后还去生成怪(脚本错误, 第三只没生成)
	await _step(26)
	await _shot("65c_monster_shields")
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _drop(main)

	# 65d ~ 65h 的技能 / 道具是探针(真的配置里没有带护盾的技能和药水——只做机制; 拍完读回真的):
	#     战吼带一个物理护盾(盾值按等级涨), 回气换成只有魔法护盾的增益(占它的格子), 多一瓶带魔法护盾的药水
	var probe := _shield_skill_table()
	SkillDB._reset()
	SkillDB._parse(probe)
	SkillDB._loaded = true
	# 65d / 65e / 65f. 技能窗口里的提示框: 带物理护盾的战吼学到 5 级(多一行 Physical Shield, 写着这一级吸收多少、括号里是下一级、霸体)、
	#     只有魔法护盾的增益(持续时间和护盾两行, 没有属性)、中文的后一个
	main = await _spawn()
	player = _game(main).player
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	player.level = 30
	player.skills.add_sp(1000)
	_learn(player, "war_cry", 5)
	_learn(player, "v_ward", 1)
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_skills")
	await _step(6)
	await _mouse_move(skills_ui.tree_slot("war_cry").get_global_rect().get_center())
	await _step(2)
	await _shot("65d_buff_shield_tooltip")
	await _mouse_move(skills_ui.tree_slot("v_ward").get_global_rect().get_center())
	await _step(2)
	await _shot("65e_shield_only_tooltip")
	I18n.set_locale("zh_CN")
	await _step(4)
	await _shot("65f_shield_only_tooltip_zh")
	I18n.set_locale("en")
	await _step(4)
	await _drop(main)

	# 65g. 一瓶带魔法护盾的药水的提示框: Use 一句里是 Magic Shield 和它的盾值、持续几秒
	var items_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	items_data["items"].append({"id": "v_ward_tonic", "name": "Ward Tonic", "type": "consumable", "rarity": "rare", "icon": "res://assets/icons/tonic_ironhide.png",
		"effect": {"buff": {"time": 30, "shield": {"kind": "magic", "amount": 300}}}, "cooldown": 30, "desc": "A magic shield for thirty seconds.", "price": 300})
	ItemDB._reset()
	ItemDB._parse(items_data)
	ItemDB._loaded = true
	main = await _spawn()
	player = _game(main).player
	var items: CanvasLayer = main.get_node("ItemUI")
	await _step(170)   # 等地名横幅淡掉
	player.inventory.add(ItemDB.item("v_ward_tonic"))
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	await _step(2)
	await _mouse_move(items.slot_view(_ref_of(player.inventory, "v_ward_tonic")).get_global_rect().get_center())
	await _step(2)
	await _shot("65g_shield_tonic_tooltip")
	await _drop(main)

	# 65h. 放完战吼(带物理护盾)和只有魔法护盾的增益: 状态条上两个增益图标 + 两个护盾图标(角上是各自的盾值), 人物泛着霸体的黄光
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.skills.learn("war_cry", player.level)
	player.skills.set_slot(0, "war_cry")
	player.skills.learn("v_ward", player.level)
	player.skills.set_slot(1, "v_ward")
	player.mp = float(player.max_mp)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(10)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(60)   # 战吼的施放动作播完、脚下的光环散了
	Input.action_press("skill_2")
	await _step(1)
	Input.action_release("skill_2")
	await _step(60)
	await _shot("65h_buff_shields_strip")
	await _drop(main)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	ItemDB._reset()
	ItemDB.ensure_loaded()

	# 65i. 中文的一排带护盾的怪(同 65c)
	I18n.set_locale("zh_CN")
	main = await _spawn_single()
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	await _shield_row(main)   # 同上: 要等它
	await _step(26)
	await _shot("65i_monster_shields_zh")
	I18n.set_locale("en")
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _drop(main)

	# 65j. 护盾碎了: 人物带着一层魔法护盾和一个只剩 10 点盾值的物理护盾, 食人魔的狼牙棒把物理护盾打碎——
	#      头顶飘 Physical Shield broken(物理护盾的橙色)和这一下被吸收的 -10, 溢出去的伤害是红色的伤害数字;
	#      状态条上物理护盾的图标没了、魔法护盾的还在; 人物身上没了霸体的黄光, 泛魔法护盾的粉色
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(760.0, lane)
	ogre = _spawn_monster_at(main, "ogre", Vector2(600.0, lane), 5000)
	ogre.facing = 1
	await _step(2)
	player.gain_shield(CharacterDB.Shield.MAGIC, 30.0, 300.0)
	player.gain_shield(CharacterDB.Shield.PHYSICAL, 30.0, 10.0)
	await _step(30)
	_land_on_player(battle, player, ogre, ogre.attack)
	await _step(24)   # 挨打那一下的黄色闪光和打中的火花都退了(溢出去的伤害数字压在火花里看不清), 飘字还在
	await _shot("65j_shield_broken")
	await _step(40)
	await _drop(main)

	# 65k. 怪物的盾挨了一下: 一只一直带着物理护盾的史莱姆(盾值 20)挨了人物一下——伤害全被盾吸收(生命条不动), 头顶飘护盾颜色的 -N;
	#      鼠标停在它身上, 生命条下面的图标被吃掉一截, 写着剩下的盾值
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	main.get_node("HUD").set_panels_hidden(true)
	player.global_position = Vector2(400.0, lane)
	player.facing = 1
	var warded := _spawn_monster_at(main, "slime", Vector2(640.0, lane), 5000)
	warded.gain_shield(CharacterDB.Shield.PHYSICAL, Entity.SHIELD_FOREVER, 20.0)
	await _step(4)
	var jab := AttackDef.make({"damage": 12, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0, "box": Rect2(0.0, 0.0, 400.0, 80.0)})
	battle._resolve([Hitbox.new(player, jab)], warded.arena, true)
	Input.warp_mouse(_to_window(Vector2(warded.global_position.x, warded.global_position.y - 10.0)))
	await _step(8)   # 系统把这次移动送回来要一两帧; 吸收的飘字还在
	await _shot("65k_monster_shield_hit")
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(20)
	await _drop(main)

## 一排带着护盾的怪(65c / 65i): 只有一直有的物理护盾 / 定时的魔法护盾(先挨了人物一下魔法, 盾值被吃掉一截、飘字散了) / 两种都带着 + 束缚,
## 鼠标停在最后一只上(图标下面写出名字、盾值和还剩几秒)
func _shield_row(main: Node2D) -> void:
	var player := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	var lane := 580.0
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(540.0, 400.0)
	var a: Monster = _spawn_monster_at(main, "slime", Vector2(200.0, lane), 5000)   # 一排往左挪 100: 最后一只头顶悬停的那一串字很宽, 挪之前贴着屏幕右沿
	a.gain_shield(CharacterDB.Shield.PHYSICAL, Entity.SHIELD_FOREVER, 200.0)
	var b: Monster = _spawn_monster_at(main, "ogre", Vector2(540.0, lane), 5000)
	b.gain_shield(CharacterDB.Shield.MAGIC, 8.0, 40.0)
	b.take_hit(player, Hitbox.new(player, AttackDef.make({"damage": 8, "magic": true, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})))   # 吃掉几格盾值(魔法那一下: 没有受击反应)
	await _step(50)   # 吸收的飘字散掉
	var c: Monster = _spawn_monster_at(main, "frost_slime", Vector2(880.0, lane), 5000)
	c.gain_shield(CharacterDB.Shield.PHYSICAL, Entity.SHIELD_FOREVER, 200.0)
	c.gain_shield(CharacterDB.Shield.MAGIC, 8.0, 60.0)
	c.apply_ailment({"kind": "root", "chance": 100.0, "time": 8.0}, player)
	battle.ailment_applied.emit(c, "root", player)   # 直接上的不走结算: 补发一次, 头顶飘中招的名字
	await _step(20)
	Input.warp_mouse(_to_window(Vector2(c.global_position.x, c.global_position.y - 10.0)))
	await _step(6)   # 系统把这次移动送回来要一两帧

## 护盾那几张用的临时技能表(探针, 见 _capture_shields): 真的表照抄, 战吼带一个物理护盾(盾值每级 +40), 回气换成只有魔法护盾的增益(盾值 150)。拍完 SkillDB 读回真的
func _shield_skill_table() -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var list: Array = []
	for s: Dictionary in data["skills"]:
		if str(s["id"]) == "second_wind":
			list.append({"id": "v_ward", "name": "Ward", "type": "buff", "desc": "A magic shield for a while.", "icon": "res://assets/icons/skills/second_wind.png",
				"pos": [4, 1], "mp": 5, "time": 8, "shield": {"kind": "magic", "amount": 150}})
			continue
		if str(s["id"]) == "war_cry":
			s["shield"] = {"kind": "physical", "amount": [300, 40]}
		list.append(s)
	data["skills"] = list
	return data

## 66 ~ 66i. 温度 / 过热(蒸汽师)。只重拍这一组的时候在命令后面加 -- --part=heat。每张说的是什么见文件开头
func _capture_heat() -> void:
	# 66. 加成区(90 度): 底部第三条是温度(橙色), 条上两道细线是 50 / 80 的档位分界; 人物一刀砍在史莱姆身上, 伤害数字是 ×1.5 的
	Game.new_name = "Ada"
	Game.new_class = "steamwright"
	var main := await _spawn_single()
	var player := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.skills.add_sp(200)
	_learn(player, "steam_bolt", 1)
	_learn(player, "steam_vent", 1)
	_learn(player, "war_cry", 1)
	player.skills.set_slot(0, "steam_bolt")
	player.skills.set_slot(1, "steam_vent")
	player.skills.set_slot(2, "war_cry")
	player.mp = float(player.max_mp)
	var lane := 500.0
	# 史莱姆的帧停了(不会还手、不会游走): 先站在远处, 砍它之前挪到人物跟前; 它的帧停了包围盒不会自己跟着挪, 每挪一次手动更新一次
	var slime := _spawn_monster_at(main, "slime", Vector2(1150.0, lane), 5000)
	slime.set_physics_process(false)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	player.global_position = Vector2(680.0, lane)
	player.facing = 1
	player.gain_special(90.0)
	await _step(30)
	slime.global_position = Vector2(735.0, lane)
	slime._update_bounds()
	await _step(2)
	var hp0 := slime.hp
	Input.action_press("attack")
	await _until(func() -> bool: return slime.hp < hp0, 30)
	Input.action_release("attack")
	await _step(20)   # 让伤害数字升到史莱姆头顶的名字上面
	await _shot("66_heat_bonus_band")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _step(40)

	# 66b. 放完这一下温度到了 100: 过热——头顶飘 Overheated, 那条填满、换成过热的红橙色, 左边写 Overheated、右边写还剩几秒,
	#      技能栏三格都暗了, 状态面板的姿势一行写着 (overheated); 蒸汽弹还在飞
	player.special = 80.0
	slime.global_position = Vector2(1000.0, lane)
	slime._update_bounds()
	await _step(2)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(14)
	await _shot("66b_overheated")

	# 66c. 过热中的普通攻击: 砍在史莱姆身上是 ×2 的伤害
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _step(30)   # 蒸汽弹飞完
	slime.global_position = Vector2(735.0, lane)
	slime._update_bounds()
	await _step(2)
	player.facing = 1
	hp0 = slime.hp
	Input.action_press("attack")
	await _until(func() -> bool: return slime.hp < hp0, 30)
	Input.action_release("attack")
	await _step(20)
	await _shot("66c_overheated_basic_attack")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)

	# 66d. 过热中按技能键: 放不出来, 头顶红字 Overheated
	await _press("skill_2")
	await _step(4)
	await _shot("66d_overheated_skill_refused")

	# 66e. 过热时间走完: 头顶飘 Cooled down, 那条换回温度的样子(0 / 100), 技能栏亮了
	await _until(func() -> bool: return not player.is_overheated(), 400)
	await _step(6)
	await _shot("66e_cooled_down")
	await _drop(main)

	# 66f / 66g. 选人界面的创建角色: 三张职业卡片, 选中的是蒸汽师, 下面是它的说明(中文的后一张)
	Game.new_class = ""
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	var select: TitleScreen = load("res://scenes/title.tscn").instantiate()
	select.launches = false   # 只拍画面, 不真的进游戏
	get_tree().root.add_child(select)
	Input.warp_mouse(_to_window(Vector2(30.0, 700.0)))   # 鼠标别停在按钮上
	await _step(4)
	await _press("ui_accept")
	await _step(4)
	select.name_edit().text = "Aran"
	select.name_edit().caret_column = 4
	await _press("ui_accept")
	await _step(2)
	await _press("move_right")
	await _press("move_right")
	await _step(4)
	await _shot("66f_create_class_steamwright")
	I18n.set_locale("zh_CN")
	select.refresh()
	await _step(4)
	await _shot("66g_create_class_steamwright_zh")
	select.queue_free()
	await get_tree().process_frame
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	I18n.set_locale("en")

	# 66h. 技能窗口: 蒸汽师自己的占位技能(蒸汽弹; 它和两条转职路线的技能画在同一个格子里, 蒸汽师只看得到自己的)和它的提示框
	Game.new_name = "Ada"
	Game.new_class = "steamwright"
	main = await _spawn()
	player = _game(main).player
	(main.get_node("Battle") as BattleSpace).debug_draw = false
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	_learn(player, "steam_bolt", 1)
	_learn(player, "steam_vent", 1)
	player.skills.set_slot(0, "steam_bolt")
	player.skills.set_slot(1, "steam_vent")
	Input.warp_mouse(_to_window(Vector2(1000.0, 150.0)))   # 鼠标别停在技能栏上
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_skills")
	await _step(4)
	skills_ui.reveal("steam_bolt")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("steam_bolt").get_global_rect().get_center())
	await _step(2)
	await _shot("66h_steam_bolt_tooltip")
	await _drop(main)

	# 66i. 中文的过热(同 66b): 头顶"过热", 那条左边写过热、右边写还剩几秒, 姿势一行"(过热)"
	Game.new_class = "steamwright"
	I18n.set_locale("zh_CN")
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	_learn(player, "steam_bolt", 1)
	_learn(player, "steam_vent", 1)
	_learn(player, "war_cry", 1)
	player.skills.set_slot(0, "steam_bolt")
	player.skills.set_slot(1, "steam_vent")
	player.skills.set_slot(2, "war_cry")
	player.mp = float(player.max_mp)
	player.global_position = Vector2(640.0, lane)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(4)
	player.gain_special(100.0)
	await _step(14)
	await _shot("66i_overheated_zh")
	I18n.set_locale("en")
	await _drop(main)
	Game.new_class = ""
	Game.new_name = ""

## 魔法纹章那一组用的场景(67 ~ 67i): 女巫师 Ada 在单房间的地牢里, 学了自己的五个占位技能和升龙斩(技能栏依次是 火 / 冰 / 光 / 暗 / 强力法术 / 升龙斩),
## 站在 680, 跟前(1000)一只不会还手的史莱姆
func _witch_scene() -> Node2D:
	Game.new_name = "Ada"
	Game.new_class = "sorceress"
	var main := await _spawn_single()
	var player := _game(main).player
	main.get_node("Battle").debug_draw = false
	player.skills.add_sp(200)
	var ids := ["ember_bolt", "frost_bolt", "spark_bolt", "shadow_bolt", "sigil_burst", "rising_slash"]
	for id in ids:
		_learn(player, id, 1)
	for i in ids.size():
		player.skills.set_slot(i, ids[i])
	player.mp = float(player.max_mp)
	var slime := _spawn_monster_at(main, "slime", Vector2(1000.0, 500.0), 5000)
	slime.set_physics_process(false)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	player.global_position = Vector2(680.0, 500.0)
	player.facing = 1
	return main

## 67 ~ 67j. 魔法纹章(女巫师)。只重拍这一组的时候在命令后面加 -- --part=sigils。每张说的是什么见文件开头
func _capture_sigils() -> void:
	var main := await _witch_scene()
	var player := _game(main).player
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	_pin_random(6700)   # 冰霜弹(冰)打中史莱姆要掷霜冻 / 冰冻, 见 _pin_random

	# 67. 带着两枚纹章(火 / 光)放冰霜弹: 飞行物在飞, 物品栏上方那一排多了一枚冰的(三个图标: 属性的颜色、名字的第一个字、还剩几秒);
	#     底部只有生命值 / 法力值两条(她没有特殊能力条), 技能栏是她自己的五个占位技能 + 升龙斩
	player.gain_sigil(0)
	player.gain_sigil(2)
	await _step(30)
	Input.action_press("skill_2")
	await _step(1)
	Input.action_release("skill_2")
	await _step(14)
	await _shot("67_sigils_frost_bolt")

	# 67b. 三枚纹章时火弹的提示框: MP 10 (+2)(加价是红字), 多一行 Sigil  Fire
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _step(50)   # 冰霜弹飞完、冷却过了
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("67b_fire_bolt_tooltip")

	# 67c. 只有一枚时强力法术的提示框: Sigils  Needs 2 sigils · 1 held(红字), 技能栏那一格暗着
	await _mouse_move(Vector2(640.0, 640.0))
	player._sigils.clear()
	player.gain_sigil(0)
	player.mp = float(player.max_mp)
	await _step(2)
	await _mouse_move(skills_ui.bar_slot(4).get_global_rect().get_center())
	await _step(2)
	await _shot("67c_sigil_burst_tooltip_short")

	# 67d. 纹章不够按了强力法术: 放不出来, 头顶红字 Needs 2 sigils
	await _mouse_move(Vector2(640.0, 640.0))
	await _step(2)
	await _press("skill_5")
	await _step(4)
	await _shot("67d_sigil_burst_refused")

	# 67e. 强力法术放出来: 身上的三枚(火 / 冰 / 光)全消耗, 头顶飘 Sigil burst · Fire · Ice · Light, 开着它的持续区域(以人物为中心的椭圆), 那一排空了
	player._sigils.clear()
	player.gain_sigil(0)
	player.gain_sigil(1)
	player.gain_sigil(2)
	player.mp = float(player.max_mp)
	await _step(30)   # 红字淡掉
	Input.action_press("skill_5")
	await _step(1)
	Input.action_release("skill_5")
	await _step(20)
	await _shot("67e_sigil_burst")

	# 67f. 技能窗口滚到第 6 行: 女巫师自己的五个技能(别的人物看得到的那一棵树只有 5 行)和强力法术的提示框(All sigils · 2 held, 绿字)
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _step(70)   # 持续区域没了
	Input.warp_mouse(_to_window(Vector2(1000.0, 150.0)))
	await _press("toggle_skills")
	await _step(4)
	skills_ui.reveal("sigil_burst")
	await _step(2)
	player._sigils.clear()
	player.gain_sigil(0)
	player.gain_sigil(3)
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("sigil_burst").get_global_rect().get_center())
	await _step(2)
	await _shot("67f_skill_tree_row_six")
	await _drop(main)

	# 67g / 67j. 选人界面的创建角色: 四张职业卡片, 选中的是女巫师, 下面是它的说明(中文的后一张)
	Game.new_class = ""
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	var select: TitleScreen = load("res://scenes/title.tscn").instantiate()
	select.launches = false   # 只拍画面, 不真的进游戏
	get_tree().root.add_child(select)
	Input.warp_mouse(_to_window(Vector2(30.0, 700.0)))   # 鼠标别停在按钮上
	await _step(4)
	await _press("ui_accept")
	await _step(4)
	select.name_edit().text = "Aran"
	select.name_edit().caret_column = 4
	await _press("ui_accept")
	await _step(2)
	await _press("move_right")
	await _press("move_right")
	await _press("move_right")
	await _step(4)
	await _shot("67g_create_class_sorceress")
	I18n.set_locale("zh_CN")
	select.refresh()
	await _step(4)
	await _shot("67j_create_class_sorceress_zh")
	select.queue_free()
	await get_tree().process_frame
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	I18n.set_locale("en")

	# 67h / 67i. 中文的: 带着两枚纹章(火 / 冰)时火弹的提示框(MP 10 (+2)、纹章 火)和那一排的图标; 两枚火纹章放强力法术(头顶"纹章爆发 · 火 x2")
	I18n.set_locale("zh_CN")
	main = await _witch_scene()
	player = _game(main).player
	skills_ui = main.get_node("SkillUI")
	player.gain_sigil(0)
	player.gain_sigil(1)
	await _step(60)   # 开场得的 SP 飘字淡掉
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("67h_fire_bolt_tooltip_zh")
	await _mouse_move(Vector2(640.0, 640.0))
	player._sigils.clear()
	player.gain_sigil(0)
	player.gain_sigil(0)
	await _step(2)
	Input.action_press("skill_5")
	await _step(1)
	Input.action_release("skill_5")
	await _step(20)
	await _shot("67i_sigil_burst_zh")
	await _drop(main)
	I18n.set_locale("en")
	Game.new_class = ""
	Game.new_name = ""

## 人物朝右砍一下连击的第一段, 等它砍在 slime 身上(砍之前把 slime 挪到人物跟前); 返回那一下掉了多少 HP(0 = 没砍中)
func _cut(main: Node2D, player: Player, slime: Monster, lane: float) -> int:
	slime.global_position = Vector2(player.global_position.x + 55.0, lane)
	slime._update_bounds()
	await _step(2)
	var hp0 := slime.hp
	Input.action_press("attack")
	var landed := await _until(func() -> bool: return slime.hp < hp0, 40)
	Input.action_release("attack")
	return hp0 - slime.hp if landed else 0

## 68 ~ 68k. 战意 / 渴战 / 虚弱(女战士)。只重拍这一组的时候在命令后面加 -- --part=will。每张说的是什么见文件开头
func _capture_will() -> void:
	# 68. 战意 70: 底部第三条是战意(玫瑰红); 人物一刀砍在史莱姆身上(普通的伤害), 砍中涨了 10
	Game.new_name = "Ada"
	Game.new_class = "warrioress"
	var main := await _spawn_single()
	var player := _game(main).player
	main.get_node("Battle").debug_draw = false
	player.skills.add_sp(60)
	_learn(player, "rising_slash", 1)
	player.skills.set_slot(0, "rising_slash")
	player.crit_rate = -1000.0
	var lane := 500.0
	# 史莱姆的帧停了(不会还手、不会游走): 先站在远处, 砍它之前挪到人物跟前; 它的帧停了包围盒不会自己跟着挪, 每挪一次手动更新一次
	var slime := _spawn_monster_at(main, "slime", Vector2(1150.0, lane), 5000)
	slime.set_physics_process(false)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	player.global_position = Vector2(680.0, lane)
	player.facing = 1
	await _step(30)
	player.gain_special(60.0)
	await _step(20)
	await _cut(main, player, slime, lane)
	await _step(20)   # 让伤害数字升到史莱姆头顶的名字上面
	await _shot("68_will_rising")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(40)

	# 68b. 把条打满的那一刀: 当场渴战——头顶飘 Bloodthirst, 那条换成深红、左边写 Bloodthirst 右边写还剩几秒, 姿势一行写着 (bloodthirsty)
	player.gain_special(20.0)   # 70 + 20 = 90: 再砍一下就满
	await _cut(main, player, slime, lane)
	await _step(12)
	await _shot("68b_bloodthirst")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(40)

	# 68c. 渴战中再砍一下: ×1.5 的伤害数字, 人物头顶 +N HP(吸血), 技能栏亮着(渴战里技能照常放)
	player.hp = 40
	await _cut(main, player, slime, lane)
	await _step(12)
	await _shot("68c_bloodthirst_lifesteal")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(50)   # 吸血的那句和伤害数字淡掉

	# 68d. 渴战中的人物窗口: 攻速 / 移速两行多出渴战的加成(绿字)
	Input.warp_mouse(_to_window(Vector2(1000.0, 150.0)))
	await _press("toggle_character")
	await _step(6)
	await _shot("68d_bloodthirst_character_window")
	await _press("toggle_character")
	await _step(4)

	# 68e. 渴战时间走完: 进虚弱——头顶飘 Weakened, 那条换成灰蓝、从满往空退, 左边写 Weakened 右边写还剩几秒, 姿势一行写着 (weakened)
	await _until(func() -> bool: return not player.is_bloodthirsty(), 600)
	await _step(14)
	await _shot("68e_weakened")

	# 68f. 虚弱中砍一下: ×0.5 的伤害数字, 那条退了一截
	await _cut(main, player, slime, lane)
	await _step(20)
	await _shot("68f_weakened_cut")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 120)

	# 68g. 虚弱时间走完: 头顶飘 Recovered, 那条换回战意的样子(0 / 100)
	await _until(func() -> bool: return not player.is_weakened(), 400)
	await _step(6)
	await _shot("68g_recovered")
	await _drop(main)

	# 68h / 68i. 选人界面的创建角色: 五张职业卡片(卡片变窄了, 一排还是那么宽), 选中的是女战士, 下面是它的说明(中文的后一张)
	Game.new_class = ""
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	var select: TitleScreen = load("res://scenes/title.tscn").instantiate()
	select.launches = false   # 只拍画面, 不真的进游戏
	get_tree().root.add_child(select)
	Input.warp_mouse(_to_window(Vector2(30.0, 700.0)))   # 鼠标别停在按钮上
	await _step(4)
	await _press("ui_accept")
	await _step(4)
	select.name_edit().text = "Aran"
	select.name_edit().caret_column = 4
	await _press("ui_accept")
	await _step(2)
	await _press("move_right")
	await _press("move_right")
	await _press("move_right")
	await _press("move_right")
	await _step(4)
	await _shot("68h_create_class_warrioress")
	I18n.set_locale("zh_CN")
	select.refresh()
	await _step(4)
	await _shot("68i_create_class_warrioress_zh")
	select.queue_free()
	await get_tree().process_frame
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	I18n.set_locale("en")

	# 68j / 68k. 中文的渴战、虚弱(同 68b / 68e)
	Game.new_class = "warrioress"
	I18n.set_locale("zh_CN")
	main = await _spawn_single()
	player = _game(main).player
	main.get_node("Battle").debug_draw = false
	_learn(player, "rising_slash", 1)
	player.skills.set_slot(0, "rising_slash")
	player.global_position = Vector2(680.0, lane)
	player.facing = 1
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(30)
	player.gain_special(1000.0)
	await _step(14)
	await _shot("68j_bloodthirst_zh")
	await _until(func() -> bool: return not player.is_bloodthirsty(), 600)
	await _step(14)
	await _shot("68k_weakened_zh")
	I18n.set_locale("en")
	await _drop(main)
	Game.new_class = ""
	Game.new_name = ""

## 两份占位的 Spine 骨架(tools/gen_placeholder_spine.py 生成的, 测试数据): 人物的替身 / 史莱姆的替身
const SPINE_HERO := "res://assets/spine/hero/hero.spine-json"
const SPINE_SLIME := "res://assets/spine/slime/slime.spine-json"

## 职业表重读一遍: rows = {职业 id: spine 那一块}。真的配置里没有写 Spine(占位精灵图照旧), 这里临时换上占位的骨架; 别的职业都不写。
## 拍完 _real_tables() 读回真的
func _use_class_spines(rows: Dictionary) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JobDB.PATH))
	for c in data["classes"]:
		c.erase("spine")
		if rows.has(c["id"]):
			c["spine"] = rows[c["id"]]
	JobDB._reset()
	JobDB._loaded = true   # 先标上再解析(和 ensure_loaded 一个顺序): 解析中途的查询不会把真表读回来
	JobDB._parse(data)
	SkillDB._reset()
	SkillDB.ensure_loaded()   # 技能表要对着职业表查人物的攻击动作(见 SkillDB._check_player_bodies)

## 怪物表重读一遍: rows = {怪物 id: spine 那一块}; adds = 追加的几种怪(抄史莱姆那一行改 id / 名字, 并上它里面的 spine / ally / scene,
## no_scene = 不做场景)。拍完 _real_tables() 读回真的
func _use_monster_spines(rows: Dictionary, adds: Array = []) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	var slime_row: Dictionary = {}
	for m in data["monsters"]:
		m.erase("spine")
		if rows.has(m["id"]):
			m["spine"] = rows[m["id"]]
		if m["id"] == "slime":
			slime_row = m
	for add in adds:
		var row: Dictionary = slime_row.duplicate(true)
		row["id"] = add["id"]
		row["name"] = add.get("name", "Spine Slime")
		for key in ["spine", "ally", "scene"]:
			if add.has(key):
				row[key] = add[key]
		if add.get("no_scene", false):
			row.erase("scene")
		data["monsters"].append(row)
	MonsterDB._reset()
	MonsterDB._loaded = true
	MonsterDB._parse(data)

## 上面两个临时改过的表读回真的配置
func _real_tables() -> void:
	JobDB._reset()
	JobDB.ensure_loaded()
	SkillDB._reset()
	SkillDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()

## 现在这个实体的骨架上, 槽位 slot 挂的是哪张图(没挂是 <none>; 不是 Spine 的实体是 <not spine>)
func _spine_attachment(e: Entity, slot: String) -> String:
	if not e.anim.is_spine():
		return "<not spine>"
	var pose = e._spine._skeleton().call("find_slot", slot).call("get_pose")
	var a = pose.call("get_attachment")
	return str(a.call("get_attachment_name")) if a != null else "<none>"

## 71 ~ 71l. 人物 / 怪物的画面换成 Spine 骨骼动画(任务 53)。只重拍这一组的时候在命令后面加 -- --part=spine。每张说的是什么见文件开头
func _capture_spine() -> void:
	if not Art.spine_available():
		print("=== 71 ~ 71l skipped: the Spine runtime is not installed (python3 tools/install_spine.py) ===")
		return
	# 71. 集市广场: 剑士换成占位的骨架(288 高的方块小人, 手里一把剑), 站在生成的摊位 / 榆树 / 路灯中间(守卫右边、右边那个摊位前面)
	_use_class_spines({"swordsman": {"file": SPINE_HERO}})
	Game.new_class = "swordsman"
	var main: Node2D = await _spawn()
	var game := _game(main)
	var player: Player = game.player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	var hud: CanvasLayer = main.get_node("HUD")
	hud.set_panels_hidden(true)
	Input.warp_mouse(_to_window(Vector2(640.0, 150.0)))
	await _step(170)   # 等地名横幅淡掉
	player.global_position = game.place.current.to_global(Vector2(632.0, 592.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(20)
	await _shot("71_town_spine")
	await _drop(main)

	# 71b ~ 71i. 单房间: 剑士(朝右)和史莱姆都是 Spine(史莱姆自己的场景还在, Spine 顶替了里面的精灵图), 右边一只精灵图的食人魔作对照
	#      (它站得远: 下面那几刀的判定框够不着它)
	_use_monster_spines({"slime": {"file": SPINE_SLIME}})
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	hud = main.get_node("HUD")
	hud.set_panels_hidden(true)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(停在快捷栏上会画出悬停的框)
	var slime := _spawn_monster_at(main, "slime", Vector2(330.0, 500.0), 5000)
	var ogre := _spawn_monster_at(main, "ogre", Vector2(1120.0, 470.0), 5000)
	ogre.set_physics_process(false)   # 精灵图的食人魔帧停在第一帧(和别的组一样); 两只 Spine 的照常播
	ogre.anim.pause()
	ogre.anim.sprite.frame = 0
	player.global_position = Vector2(680.0, 480.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(30)
	await _shot("71b_spine_characters")

	# 71c. 朝左跑: 骨架本身不翻, 画面的节点 scale.x 取负(受击框围着脚底跟着镜像); 跑步的动作 0.6 秒一圈, 起跑 0.3 秒那一刻步子迈到最大
	player.global_position = Vector2(900.0, 480.0)
	await _step(2)
	Input.action_press("move_left")
	await _step(19)
	await _shot("71c_spine_run_left")
	Input.action_release("move_left")
	await _step(30)
	player.global_position = Vector2(680.0, 480.0)
	player.facing = 1
	await _step(20)

	# 71d. 连击的第三段挥到一半: 动画自己给 weapon 槽位打了换图的帧(这一刻手里是矛, 挥完换回皮肤里的那张)。
	#      攻速把动作的时间轴压缩过, 等到槽位上真的换成了矛再拍
	player.chain_attack(player.basic_combo[2])
	var speared := await _until(func() -> bool: return _spine_attachment(player, "weapon") == "spear", 40)
	await _step(2)
	await _shot("71d_spine_third_hit")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 120)
	await _step(30)
	print("      (71d: 第三段里武器槽位换成矛 %s)" % ("拍到了" if speared else "没等到"))

	# 71e / 71f. 装备的外观(镜头放大 1.5 倍近看; 两只怪先藏起来): 穿上带 spine 的铁剑——{"slot": "weapon", "attachment": "axe"} 手里的图钉成斧;
	#           换成 {"skin": "spear"} 是整套皮肤一起换(武器那一块换成了矛, 举得比剑高)
	var d: Dungeon = _dungeon(main)
	d.camera.zoom = Vector2(1.5, 1.5)
	slime.visible = false
	ogre.visible = false
	player.global_position = Vector2(640.0, 520.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	var iron := ItemDB.item("iron_sword")
	iron.spine = {"slot": "weapon", "attachment": "axe"}
	_wear(player, "iron_sword")
	await _step(20)
	await _shot("71e_spine_weapon_axe")
	iron.spine = {"skin": "spear"}
	player.inventory.unequip("weapon")
	player.inventory.equip_from(_ref_of(player.inventory, "iron_sword"))
	await _step(20)
	await _shot("71f_spine_skin_spear")
	iron.spine = {}
	player.inventory.unequip("weapon")   # 外观清掉了: 重新穿一遍, 骨架回到它自己的样子(手里的剑)
	player.inventory.equip_from(_ref_of(player.inventory, "iron_sword"))
	d.camera.zoom = Vector2.ONE
	slime.visible = true
	ogre.visible = true

	# 71g. 调试绘制(F1): Spine 的实体画出骨架(运行库自带的 debug_bones; 运行库只在场景树开着"显示碰撞形状"时才画, F1 一起开关), 外面是量出来的受击框
	#      (跟着骨架上挂着的图走: 举着矛的那一格比身体高)
	player.global_position = Vector2(680.0, 480.0)
	await _step(20)
	await _press("toggle_debug")
	await _step(2)
	await _shot("71g_spine_debug_bones")

	# 71h. 倒地(调试绘制开着): 人物被挑飞之后落地, 直接躺在 down 这个动作的末尾——骨架的外包矩形躺成又宽又扁的一条,
	#       受击框照旧不比倒下之前矮(青色的框还是站着那么高); 左边的史莱姆挨了同一记挑飞, 躺下压成一片(它的框也拉到站着那么高)
	var launch := AttackDef.new()
	launch.damage = 1
	launch.launch = 900.0
	launch.down = 3.0
	launch.stun = 0.3
	slime.take_hit(player, Hitbox.new(player, launch))
	player._pending_down = 3.0
	player._enter_down(true)
	await _until(func() -> bool: return slime.state == Entity.State.DOWN, 120)
	await _step(2)
	await _shot("71h_spine_down_debug")
	player._enter_get_up()
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 90)
	await _until(func() -> bool: return slime.state == Entity.State.IDLE, 400)
	await _step(170)   # 等史莱姆头顶的名字 / 血条收回去、挨打的那一下白光退净

	# 71i. 冰冻: 画面停在这一帧、染成冰蓝色(染色走的是 Spine 节点画图用的那份材质), 物品栏上面的状态条上是冰冻的图标
	await _press("toggle_debug")
	player.apply_ailment({"kind": "freeze", "chance": 100.0, "time": 3.0, "damage": 0.0}, player)
	await _step(6)
	await _shot("71i_spine_frozen")
	player.cure_ailments("all")
	await _step(4)
	await _drop(main)

	# 71j. 不用做场景的怪: 怪物表里写了 spine、没做场景的, 生成一个光杆节点, 进场景树时自己建画面——
	#       左边是带着场景的史莱姆(Spine 顶替了里面的精灵图), 中间是不做场景的史莱姆(出招的动作对到骨架的 cast 上, 正抻到最高的那一刻),
	#       右边是不做场景的召唤物(站人物这边的那一种, 用的是人物的骨架), 最右是人物(朝左)
	_use_monster_spines({"slime": {"file": SPINE_SLIME}}, [
		{"id": "spine_slime", "spine": {"file": SPINE_SLIME, "anims": {"attack": "cast"}}, "no_scene": true},
		{"id": "spine_clone", "name": "Spine Clone", "spine": {"file": SPINE_HERO}, "no_scene": true, "ally": true},
	])
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	hud = main.get_node("HUD")
	hud.set_panels_hidden(true)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	_spawn_monster_at(main, "slime", Vector2(260.0, 500.0), 5000)
	var bare := _spawn_monster_at(main, "spine_slime", Vector2(560.0, 500.0))
	var clone := _spawn_monster_at(main, "spine_clone", Vector2(880.0, 500.0))
	# 召唤物站人物这边、跟着人物、还有存在的时长(真的召出来的时候由 Summon.call_ 给, 见 Player._release; 不给的话它当场就淡掉了)
	clone.team = Entity.Team.PLAYER
	clone.master = player
	clone.life = 600.0
	clone.facing = 1
	player.global_position = Vector2(1070.0, 480.0)
	player.velocity = Vector2.ZERO
	player.facing = -1
	await _step(10)
	bare.start_attack(bare.attack)
	await _step(20)
	await _shot("71j_spine_sceneless_monsters")

	# 71k. 物品栏窗口(上面的面板收起来, 好看见人物): 人物是 Spine 的时候纸娃娃不画(装备格子中间那一块空着; 活的骨架以后再做)
	player.global_position = Vector2(400.0, 520.0)
	player.facing = -1
	Input.warp_mouse(_to_window(Vector2(640.0, 150.0)))
	await _press("toggle_inventory")
	await _step(6)
	await _shot("71k_spine_inventory_doll")
	await _press("toggle_inventory")
	await _step(4)

	# 71l. 转职换骨架: 那一档职业写了自己的骨架就当场换(探针: 给剑神这一档配了史莱姆的骨架, 人物转过去画面跟着换;
	#       剑圣那一档没写, 沿用——转过去的时候画面不动)。等转职的横幅 / 飘字淡掉再拍
	player.level = 99
	player.advance_to("blade_saint")
	JobDB.def("blade_god").spine = Art.parse_body({"file": SPINE_SLIME}, "x", func(_msg: String) -> void: pass, [], AudioDB.has_sound)
	player.advance_to("blade_god")
	await _step(170)
	await _shot("71l_spine_advanced")
	await _drop(main)
	_real_tables()
	Game.new_class = ""

## 72 ~ 72f. 连击数和暴击的伤害数字(任务 56)。只重拍这一组的时候在命令后面加 -- --part=combo
func _capture_combo() -> void:
	# 72 ~ 72c. 单房间, 面板都开着: 人物朝右对着史莱姆(站在最前面一格里、面板的下面, 伤害数字落得到看得见的地方)连按三下 J(普攻的三段),
	#      第三下打中之后右上角状态面板的底下贴着右边缘挂着 "3 hit"
	var main: Node2D = await _spawn_single()
	var game := _game(main)
	var player: Player = game.player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	var hud: CanvasLayer = main.get_node("HUD")
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(停在快捷栏上会画出悬停的框)
	var slime := _spawn_monster_at(main, "slime", Vector2(715.0, 528.0), 5000)
	player.global_position = Vector2(625.0, 528.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(20)
	for gap in [4, 18]:   # 同 17b / 17c: 第二下缓冲着接到第二段, 第三下接挑击
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		await _step(gap)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _until(func() -> bool: return battle.combo.count >= 3, 90)   # 第三段的判定打中了
	await _step(10)   # 伤害数字升起来一点: 第三下的还浓, 第一下的已经淡上去了
	await _shot("72_combo_counter")

	# 72b. 中文: 单位是 击
	I18n.set_locale("zh_CN")
	await _step(3)
	await _shot("72b_combo_counter_zh")
	I18n.set_locale("en")
	await _step(2)

	# 72c. 三位数(探针: 直接把连击数记成 128), 看它往左长
	battle.combo.reset()
	battle.combo.add(128)
	await _step(4)
	await _shot("72c_combo_counter_128")
	battle.combo.reset()

	# 72d / 72e. 同一个机位(三块面板收起来, 好看见数字): 普通的一下是 20 号黄字; 暴击变红、放大(32 号), 上面一行 CRITICAL
	hud.set_panels_hidden(true)
	slime.queue_free()   # 被打倒的那只先收走, 这两张里只有食人魔
	await _step(20)
	# 食人魔个子高, 名字和血条在头顶上(离数字远): 数字落在它胸口; 挨打的白光退了一大半、数字还浓的时候拍
	var ogre := _spawn_monster_at(main, "ogre", Vector2(640.0, 528.0), 4000)
	for crit in [false, true]:
		ogre.global_position = Vector2(640.0, 528.0)
		ogre.hp = ogre.max_hp
		player.global_position = Vector2(560.0, 528.0)
		player.velocity = Vector2.ZERO
		player.facing = 1
		player.crit_rate = 100.0 if crit else 0.0
		await _step(10)
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		await _step(16)   # 第 7 帧命中, 顿帧 4 帧; 再过几帧白光退了一大半、数字升起来还浓(八成)
		await _shot("72e_critical_red" if crit else "72d_hit_normal")
		await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
		await _step(60)
	await _drop(main)

	# 72f. 城镇里(探针: 城镇里没有战斗, 直接记一下): 挂在城镇小地图面板的底下
	main = await _spawn()
	battle = main.get_node("Battle")
	battle.debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(170)   # 等地名横幅淡掉
	battle.combo.add(3)
	await _step(4)
	await _shot("72f_combo_town")
	await _drop(main)

## 74 ~ 74h. 数字字库(任务 59): 伤害数字和连击数用 0 ~ 9 的图拼(data/digits.json, 占位的图是 tools/gen_placeholder_digits.py 生成的)。
## 只重拍这一组的时候在命令后面加 -- --part=digits
func _capture_digits() -> void:
	# 74 ~ 74c. 单房间, 三块面板收起来; 食人魔个子高、名字和血条在头顶上(离数字远): 数字落在它胸口(同 72d / 72e)。
	#     74 物理的一下(红的一套, 48 px)、74b 魔法的一下(橙的一套)、74c 人物带着护盾挨食人魔的一下(被盾吸收的在人物头顶上飘白的一套)
	var main: Node2D = await _spawn_single()
	var game := _game(main)
	var player: Player = game.player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	var hud: CanvasLayer = main.get_node("HUD")
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(停在快捷栏上会画出悬停的框)
	hud.set_panels_hidden(true)
	var ogre := _spawn_monster_at(main, "ogre", Vector2(660.0, 528.0), 4000)
	await _step(20)
	var plain := AttackDef.make({"duration": 0.4, "active_from": 0.1, "active_to": 0.2, "box": Rect2(4, 0, 300, 400), "damage": 12, "hitstop": 0.05, "stun": 0.3, "knockback": 0.0})
	var spell := AttackDef.make({"duration": 0.4, "active_from": 0.1, "active_to": 0.2, "box": Rect2(4, 0, 300, 400), "damage": 40, "magic": true, "hitstop": 0.05, "stun": 0.3, "knockback": 0.0})
	for pair in [[plain, "74_hit_physical"], [spell, "74b_hit_magic"]]:
		var def: AttackDef = pair[0]
		var shot_name: String = pair[1]
		ogre.global_position = Vector2(660.0, 528.0)
		ogre.hp = ogre.max_hp
		player.global_position = Vector2(560.0, 528.0)
		player.velocity = Vector2.ZERO
		player.facing = 1
		await _step(60)   # 等上一个数字飘没
		player.start_attack(def)
		await _step(16)   # 第 7 帧命中, 顿帧 4 帧; 再过几帧白光退了一大半、数字升起来还浓
		await _shot(shot_name)
		await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)

	# 74c. 人物带着护盾(100 点)挨食人魔一下: 被盾吸收的在人物头顶上飘白的一套; 人物不掉血、不硬直(物理护盾 = 霸体), 身上泛黄光
	player.global_position = Vector2(880.0, 528.0)
	player.velocity = Vector2.ZERO
	player.hp = player.max_hp
	player.gain_shield(CharacterDB.Shield.PHYSICAL, Entity.SHIELD_FOREVER, 100)
	ogre.global_position = Vector2(600.0, 528.0)   # 食人魔站左边朝右打, 隔开一点(举着狼牙棒的那一边名字条更宽): 人物头顶的白字不压它头顶的名字条
	ogre.facing = 1
	await _step(60)
	ogre.start_attack(plain)
	await _step(16)
	await _shot("74c_shield_white")
	await _until(func() -> bool: return ogre.state != Entity.State.ATTACK, 90)
	player.shields.clear()

	# 74d ~ 74f. 连击数每多打中一下弹一下(探针: 直接记一下): 面板开着, 镜头不动。弹一下 0.22 秒 = 13 帧多一点——
	#     74d 刚弹起(约六成大)、74e 弹到最大(1.2 倍)、74f 落回原大
	hud.set_panels_hidden(false)
	battle.combo.reset()
	await _step(70)   # 等头顶的白字和前面的数字都飘没
	battle.combo.add()
	await _step(2)
	await _shot("74d_combo_pop_start")
	await _step(5)
	await _shot("74e_combo_pop_peak")
	await _step(12)
	await _shot("74f_combo_pop_settled")

	# 74g. 镜头放大 2 倍近看暴击的数字(红的一套 72 px + 上面一行 CRITICAL); 面板收起来。一屏大的房间镜头对着正中, 放大后看得见的是正中的 640 x 360
	hud.set_panels_hidden(true)
	var d: Dungeon = _dungeon(main)
	d.camera.zoom = Vector2(2.0, 2.0)
	ogre.global_position = Vector2(660.0, 528.0)
	ogre.hp = ogre.max_hp
	player.global_position = Vector2(560.0, 528.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	player.crit_rate = 100.0
	await _step(10)
	player.start_attack(plain)
	await _step(16)
	await _shot("74g_critical_zoom")
	player.crit_rate = 0.0
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	d.camera.zoom = Vector2.ONE

	# 74h. 没配数字的图的时候(探针: 把数字字库换成空的): 伤害数字退回字体画(没写 color 的那一套是白字)、连击数的数字和单位也用字体画。
	#     面板开着; 拍完读回真的
	DigitDB._reset()
	DigitDB._parse({})
	DigitDB._loaded = true
	hud.set_panels_hidden(false)
	ogre.global_position = Vector2(660.0, 528.0)
	ogre.hp = ogre.max_hp
	player.global_position = Vector2(560.0, 528.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(70)
	player.start_attack(plain)
	await _step(16)
	await _shot("74h_no_pictures_font")
	DigitDB._reset()
	DigitDB.ensure_loaded()
	await _drop(main)

## 75 ~ 75h. 右上角状态面板的开关(任务 60): 地牢里那块面板(分格 / 命中统计 / 命中规则 / 小地图)按 F3 收起来 / 放回来(设置里的 status_panel,
## 记进设置文件), 连击数跟着挪; 选项窗口 Game 页的第三个开关和 Keys 页的那一行。只重拍这一组的时候在命令后面加 -- --part=panel
func _capture_panel() -> void:
	# 75. 默认开着(开发时的样子): 说明面板的快捷栏那一行写着 F3 status panel; 人物朝右对史莱姆连按三下 J(同 72), 连击数挂在状态面板的底下
	var main: Node2D = await _spawn_single()
	var game := _game(main)
	var player: Player = game.player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(停在快捷栏上会画出悬停的框)
	_spawn_monster_at(main, "slime", Vector2(715.0, 528.0), 5000)
	player.global_position = Vector2(625.0, 528.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(20)
	for gap in [4, 18]:   # 同 72: 第二下缓冲着接到第二段, 第三下接挑击
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		await _step(gap)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _until(func() -> bool: return battle.combo.count >= 3, 90)   # 第三段的判定打中了
	await _step(10)
	await _shot("75_status_panel_on")

	# 75b. 按 F3: 面板整块收起来, 连击数挪到右上角(两块角上的面板都没显示时从 16 起)
	await _press("toggle_status_panel")
	await _step(4)
	await _shot("75b_status_panel_off")

	# 75c / 75d. 真正玩的时候的样子(没有说明面板): 面板开着 / 关着。等伤害数字飘完、连击数归零
	battle.combo.reset()
	await _step(80)
	Game.dev_mode = false
	await _press("toggle_status_panel")   # 开回来
	await _step(4)
	await _shot("75c_status_panel_on_play")
	await _press("toggle_status_panel")
	await _step(4)
	await _shot("75d_status_panel_off_play")
	Game.dev_mode = true
	await _step(2)

	# 75e. 选项窗口的 Game 页: 第三个开关 Status panel 是 OFF(另两个 ON), 下面一行说明写着热键
	var sys: SystemUI = main.get_node("SystemUI")
	await _press("ui_cancel")
	await _step(2)
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("75e_options_status_panel_off")
	# 75f. Keys 页: 最后一行是 Language | Status panel(F3, 第二格空着)
	await _mouse_click(sys.tab_button(1).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("75f_options_keys_status_panel")
	await _press("ui_cancel")
	await _press("ui_cancel")
	await _step(4)

	# 75g. 中文: 面板关着, 说明面板的快捷栏那一行写的是 F3 状态面板
	I18n.set_locale("zh_CN")
	await _step(4)
	await _shot("75g_status_panel_off_zh")
	# 75h. 中文的选项窗口: Game 页(上一次停在 Keys 页, 先点回 Game), 开关是"关"
	await _press("ui_cancel")
	await _step(2)
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_click(sys.tab_button(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("75h_options_status_panel_zh")
	I18n.set_locale("en")
	Settings.set_option("status_panel", true)   # 开关回到默认(整套拍到这里也就完了)
	await _drop(main)

## 73 ~ 73k. 榆渡城的九个街区都换上生成的图(任务 57 的试验; 只拍这一段: 命令后面加 -- --part=town)。
## 73 ~ 73i 是九个街区各一张: 拿立绘顶替人物(高 288, 画面高度的 40%)站在街心, 三块面板和说明面板都收起来(真正玩的时候的样子)——
## 73 集市广场(背景 + 老榆树 / 摊位 / 告示板 / 路灯 / 静晶喷泉)、73b 西巷(民房 + 铁匠铺门口的家什 + 翠门)、73c 东门(城墙和城门楼 + 渊门)、
## 73d 北区(雷云 + 雷门)、73e 南街(一排小店 + 两个摊位)、73f 霜门坊(雪后 + 霜门 + 锅炉 / 稳压管 / 皮货 / 火盆)、73g 天门坊(系留气囊 + 天门)、
## 73h 烬门坊(烬门 + 隔热陶罐 / 炭堆)、73i 荒门坊(日蚀 + 荒门 + 枯树 / 沙袋);
## 73j 是开发时的集市广场(三块面板和说明面板都开着, 人物站在开局的落点上), 73k 是中文的霜门坊(晶门的门牌、守卫的名字)。
## 76 ~ 76e. 镜头的死区(任务 61; 只拍这一段: 命令后面加 -- --part=camera; 3 x 2 的大房间, 三块面板和说明面板都收起来)。
## 地牢里比一屏大的房间镜头跟着人走, 但人物在镜头中心周围的死区(dungeon.tscn 的 dead_zone: 横向 ±240、竖向上 40 下 216)里走动时镜头不动:
## 76 是人物站在房间正中、镜头对着他(开着调试绘制: 洋红色的框 = 死区——人物的脚底在框里走, 画面不挪)、
## 76b 是人物往右下走了 200 / 150: 还在框里, 画面和 76 一模一样, 只有人物挪了、
## 76c 是接着往右走出了框: 镜头跟过来, 人物骑在框的右边上; 76d 是关掉调试绘制的同一个画面(真正玩的时候的样子: 人物在屏幕 x = 880)、
## 76e 是人物往下走出了框的下沿: 镜头往下跟, 脚底落在屏幕 y = 576(上沿只有 40: 再高人物的头就出屏幕了)
## 77 ~ 77g 是地城小地图(任务 62; 只拍这一段: 命令后面加 -- --part=minimap; 用的都是 thunder_ruins, 9 个房间): 一个房间一个一样大的方块, 按格子紧挨着排,
## 相通的房间边对着边(连线横平竖直, 不出斜线), Boss 房红、精英房橙、奇遇房紫, 走过的白、相通但没去过的暗、没发现的不画, 当前房间描金边, 方块里不写字——
## 77 是刚进地牢(地图上只有起点房、走得通的几间和 Boss 房)、77b 是走了一半、77c 是全都走过、77d 是近看 77c 的小地图(放大 3 倍)、
## 77e 是人物站在 Boss 房里(红底金边, 近看)、77f 是 25 个房间的 ancient_ruins 全都走过(方块缩小才装得下, 近看)、77g 是真正玩的时候的样子(没有说明面板; 走了一半)
func _capture_camera() -> void:
	Game.dev_mode = false
	var main: Node2D = await _spawn()
	var game := _game(main)
	var battle: BattleSpace = main.get_node("Battle")
	var hud: CanvasLayer = main.get_node("HUD")
	hud.set_panels_hidden(true)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	# 3 x 2 的起点房 + 右边 1 x 2 的房间 + 下面 2 x 1 的房间(和测试的 _wide_layout 一样: 门按锚格算, 下面那间的右门是手工加的); 起点房不刷怪
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i(0, 0), Vector2i(3, 2), RoomDef.Kind.NORMAL, Vector2i(2, 1)),
		RoomDef.new(Vector2i(3, 1), Vector2i(1, 2), RoomDef.Kind.NORMAL),
		RoomDef.new(Vector2i(1, 2), Vector2i(2, 1), RoomDef.Kind.NORMAL, Vector2i(1, 0)),
	], Vector2i(0, 0), Vector2i(3, 1))
	layout.add_door(Vector2i(1, 2), DungeonLayout.Dir.RIGHT, Vector2i(3, 1), 2.0 + 464.0 / 720.0)
	var def := GameData.DungeonDef.new("capture_dz", "Camera", 1, 3, Vector2i(5, 5))
	var d := await _enter_dungeon(main, def, layout)
	var player := game.player
	await _step(170)   # 等地牢名的横幅淡掉
	_move_to(d, d.room.center)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(4)
	await _shot("76_dead_zone_centre")
	# 往右下走 200 / 150: 还在死区里, 镜头不动(帧数 = 距离 / 每帧走的路)
	var px: float = player.move_speed / 60.0
	await _walk_held("move_right", int(round(200.0 / px)))
	await _walk_held("move_down", int(round(150.0 / px)))
	player.facing = 1
	await _step(2)
	await _shot("76b_dead_zone_inside")
	# 接着往右走出死区: 镜头跟过来, 人物在框的右边上
	await _walk_held("move_right", int(round(200.0 / px)))
	await _step(2)
	await _shot("76c_dead_zone_follow")
	battle.debug_draw = false
	await _step(2)
	await _shot("76d_dead_zone_follow_clean")
	battle.debug_draw = true
	# 往下走出死区: 镜头往下跟, 人物的脚底在框的下沿上
	await _walk_held("move_down", int(round(300.0 / px)))
	await _step(2)
	await _shot("76e_dead_zone_down")
	await _drop(main)
	Game.dev_mode = true

## 77 ~ 77g. 地城小地图(任务 62; 只拍这一段: 命令后面加 -- --part=minimap)。一个房间一个一样大的方块, 按格子紧挨着排,
## 相通的房间边对着边(连线横平竖直, 不出斜线); Boss 房红、精英房橙、奇遇房紫, 走过的白、相通但没去过的暗、没发现的不画,
## 当前房间描金边(普通房当前时涂金); 方块里不写字。用的都是 thunder_ruins(9 个房间, 种子 2024):
## 77 是刚进地牢(地图上只有起点房、走得通的几间和 Boss 房)、77b 是走了一半(从起点数深度到一半的房间都走过)、
## 77c 是全都走过、77d 是近看 77c 的小地图(放大 3 倍)、77e 是人物站在 Boss 房里(红底金边, 近看)、
## 77f 是 25 个房间的 ancient_ruins 全都走过(方块缩小才装得下, 近看)、77g 是真正玩的时候的样子(没有说明面板; 走了一半)
func _capture_minimap() -> void:
	var thunder := WorldDB.dungeon("thunder_ruins")
	var main: Node2D = await _spawn()
	var hud: CanvasLayer = main.get_node("HUD")
	main.get_node("Battle").debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	var d := await _enter_dungeon(main, thunder, _layout(thunder))
	await _step(170)   # 等地牢名的横幅淡掉
	_pacify(main)
	await _shot("77_minimap_start")
	# 走了一半: 从起点房数, 深度不超过一半的房间都走过(每个房间都进去一趟), 人物最后站在半道上的那间里
	var depth: Dictionary = d.layout.distances_from(d.layout.start_cell)
	var deepest := 0
	for c in d.layout.cells:
		deepest = maxi(deepest, int(depth.get(c, 0)))
	var order: Array[Vector2i] = []
	order.assign(d.layout.cells)
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return int(depth.get(a, 0)) < int(depth.get(b, 0)))
	var halfway: Array[Vector2i] = []
	for c in order:
		if int(depth.get(c, 0)) <= deepest / 2:
			halfway.append(c)
	for c in halfway:
		d.jump_to(c)
		await _step(2)
		_pacify(main)
	d.jump_to(halfway[halfway.size() - 1])
	await _step(170)   # 等进房间的横幅淡掉
	_pacify(main)
	await _shot("77b_minimap_halfway")
	for c in order:
		d.jump_to(c)
		await _step(2)
		_pacify(main)
	d.jump_to(d.layout.start_cell)
	await _step(170)
	_pacify(main)
	await _shot("77c_minimap_explored")
	await _shot_zoom("77d_minimap_zoom", (hud._dungeon_column.get_global_rect() as Rect2).grow(12.0), 3)
	# 人物在 Boss 房里: 红底金边
	d.jump_to(d.layout.boss_cell)
	await _step(170)
	_pacify(main)
	await _shot_zoom("77e_minimap_boss_room", (hud._dungeon_column.get_global_rect() as Rect2).grow(12.0), 3)
	await _drop(main)

	# 25 个房间的地牢: 方块缩小才装得下
	var ruins := WorldDB.dungeon("ancient_ruins")
	main = await _spawn()
	hud = main.get_node("HUD")
	main.get_node("Battle").debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	d = await _enter_dungeon(main, ruins, _layout(ruins))
	await _step(170)
	for c in d.layout.cells:
		d.jump_to(c)
		await _step(2)
		_pacify(main)
	d.jump_to(d.layout.start_cell)
	await _step(170)
	_pacify(main)
	await _shot_zoom("77f_minimap_big_dungeon", (hud._dungeon_column.get_global_rect() as Rect2).grow(12.0), 3)
	await _drop(main)

	# 真正玩的时候的样子: 没有说明面板; 走了一半
	Game.dev_mode = false
	main = await _spawn()
	hud = main.get_node("HUD")
	main.get_node("Battle").debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	d = await _enter_dungeon(main, thunder, _layout(thunder))
	await _step(170)
	depth = d.layout.distances_from(d.layout.start_cell)
	deepest = 0
	for c in d.layout.cells:
		deepest = maxi(deepest, int(depth.get(c, 0)))
	for c in order:
		if int(depth.get(c, 0)) <= deepest / 2:
			d.jump_to(c)
			await _step(2)
			_pacify(main)
	d.jump_to(d.layout.start_cell)
	await _step(170)
	_pacify(main)
	await _shot("77g_minimap_play")
	await _drop(main)
	Game.dev_mode = true

## 79 ~ 79s. 希尔瓦娜的怪物(任务 65: 生成的 32 张图, 怪物表的 picture——一张图当画面, 站 / 走 / 出招 / 受击 / 倒地 / 起身 / 死亡都是程序动的)。
## 只重拍这一组的时候在命令后面加 -- --part=monsters(这一组用的是真的刷怪表, 别的老镜头都换回了史莱姆 / 食人魔, 见 _classic_rosters)。每张说的是什么见文件开头
func _capture_monsters() -> void:
	_real_spawns()
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	# 79. 孢子温室的第一个普通房间: 游戏自己刷出来的
	var trail := WorldDB.dungeon("forest_trail")
	var main: Node2D = await _spawn()
	var d := await _enter_dungeon(main, trail, _layout(trail))
	main.get_node("HUD").hide_banner()
	d.jump_to(_monster_room(d))
	_pacify(main)   # 一进房就关 AI: 怪站在刷出来的那一刻的位置上(推过帧它们就各走各的了)
	await _step(6)
	_hold_still(main)
	for m in d.room.monsters:
		m.tag.poke()   # 普通怪的名字平时不显示(打了才出来几秒): 这里都叫出来
	await _step(1)
	await _shot("79_greenhouse_room")
	await _drop(main)

	# 79b ~ 79i. 八个地牢各一张图鉴: 三种普通怪从左往右站成一排(朝右 = 图本来的朝向), 人物站在最右边。
	# 用地牢自己的配置、只留一间起点房(不刷怪), 有生成背景的那两个地牢就用自己的背景; 怪是手摆的
	var hud: CanvasLayer
	var player: Player
	for i in SYLVANA_KINDS.size():
		var row: Array = SYLVANA_KINDS[i]
		main = await _spawn()
		var def := WorldDB.dungeon(row[0])
		d = await _enter_dungeon(main, def, DungeonLayout.from_cells([Vector2i.ZERO], Vector2i.ZERO, Vector2i.ZERO))
		hud = main.get_node("HUD")
		hud.hide_banner()
		hud.set_panels_hidden(true)
		Game.dev_mode = false
		main.get_node("Battle").debug_draw = false
		var x := 150.0
		for j in range(1, row.size()):
			var m := _spawn_monster_at(main, row[j], Vector2.ZERO)
			var w := (m.anim as PictureAnim).rest_bounds().size.x
			m.position = d.to_global(Vector2(x + w * 0.5, LINEUP_Y))
			m.facing = 1
			m.tag.poke()
			x += w + 60.0
		player = _game(main).player
		player.global_position = d.to_global(Vector2(1110.0, LINEUP_Y))
		player.facing = -1
		player.velocity = Vector2.ZERO
		await _step(6)
		_hold_still(main)
		for m in d.room.monsters:
			m.tag.poke()
		await _step(1)
		await _shot(KIND_SHOTS[i])
		await _drop(main)
	Game.dev_mode = true

	# 79j ~ 79q. 八个地牢的 Boss 房: 各自的头目和跟班(游戏自己刷出来的, 一进房就关 AI——都站在刷出来的地方)。3 x 2 的房间一屏看不全, 镜头缩到一半、对着头目(同 15b)
	for i in SYLVANA_KINDS.size():
		var def := WorldDB.dungeon(SYLVANA_KINDS[i][0])
		main = await _spawn()
		d = await _enter_dungeon(main, def, _layout(def))
		hud = main.get_node("HUD")
		hud.hide_banner()
		hud.set_panels_hidden(true)
		Game.dev_mode = false
		main.get_node("Battle").debug_draw = false
		d.jump_to(d.layout.boss_cell)
		_pacify(main)   # 一进房就关 AI: 怪站定在刷出来的地方(头目见人就出手、跟班会乱走, 那是随机的——两遍拍出来就不一样了)
		await _step(6)
		var boss: Monster = null
		for m in d.room.monsters:
			if is_instance_valid(m) and m.rank == Monster.Rank.BOSS:
				boss = m
		d.camera.zoom = Vector2(0.5, 0.5)
		# 镜头对着头目(它站在房间的哪儿都看得全); 人物挪到头目的右下方, 不挡着它; 进 Boss 房的横幅再收一次(跳过来的时候又出来了)
		_move_to(d, boss.global_position if boss != null else d.room.center)
		_game(main).player.global_position += Vector2(340.0, 130.0)
		hud.hide_banner()
		await _step(4)
		_hold_still(main)
		for m in d.room.monsters:
			m.tag.poke()
		await _step(1)
		await _shot(BOSS_SHOTS[i])
		await _drop(main)
	Game.dev_mode = true

	# 79r. 姿势和调试绘制(单房间, 三块面板和说明面板都收起来——不然挡着怪; 调试绘制开着): 悬空的毒粉蝶 / 出招往前扑的孢子小妖 /
	# 先往后甩、再往前抽的捕人藤 / 被打倒躺在地上的花灵刺客。
	# 调试绘制: 白色的圆 = 受击圆(圆心 = 脚底), 描出来的框 = 包围盒——毒粉蝶的受击框悬在半空, 受击圆和影子还在脚底
	main = await _spawn_single()
	main.get_node("HUD").set_panels_hidden(true)
	Game.dev_mode = false
	player = _game(main).player
	player.global_position = Vector2(1180.0, LINEUP_Y)   # 人物站到最右边, 不挡着怪
	player.facing = -1
	var moth: Monster = _spawn_monster_at(main, "spore_moth", Vector2(120.0, LINEUP_Y))
	var sporeling: Monster = _spawn_monster_at(main, "sporeling", Vector2(370.0, LINEUP_Y))
	var vine: Monster = _spawn_monster_at(main, "snare_vine", Vector2(620.0, LINEUP_Y))
	var assassin: Monster = _spawn_monster_at(main, "petal_assassin", Vector2(1000.0, LINEUP_Y))
	var four: Array = [moth, sporeling, vine, assassin]
	for m: Monster in four:
		m.facing = 1
	assassin._pending_down = 2.0                # 当场被打倒(倒地 2 秒): 先让它躺完(倒地的动作 0.5 秒)
	assassin._enter_down(false)
	await _step(34)
	sporeling.start_attack(sporeling.attack)   # 往前一扑(ground: 向前 + 前倾, 中间最猛)
	vine.start_attack(vine.attack)              # plant: 起手先往后甩
	await _step(9)
	for m: Monster in four:
		m.tag.poke()
	await _step(1)
	await _shot("79r_poses_debug")
	await _drop(main)   # 不散场的话这四只的名字牌(画在界面层上)会留到下一张里
	Game.dev_mode = true

	# 79s. 中文的图鉴
	I18n.set_locale("zh_CN")
	main = await _spawn()
	var first: Array = SYLVANA_KINDS[0]
	d = await _enter_dungeon(main, WorldDB.dungeon(first[0]), DungeonLayout.from_cells([Vector2i.ZERO], Vector2i.ZERO, Vector2i.ZERO))
	hud = main.get_node("HUD")
	hud.hide_banner()
	hud.set_panels_hidden(true)
	Game.dev_mode = false
	main.get_node("Battle").debug_draw = false
	var x := 150.0
	for j in range(1, first.size()):
		var m := _spawn_monster_at(main, first[j], Vector2.ZERO)
		var w := (m.anim as PictureAnim).rest_bounds().size.x
		m.position = d.to_global(Vector2(x + w * 0.5, LINEUP_Y))
		m.facing = 1
		m.tag.poke()
		x += w + 60.0
	player = _game(main).player
	player.global_position = d.to_global(Vector2(1110.0, LINEUP_Y))
	player.facing = -1
	await _step(6)
	_hold_still(main)
	for m in d.room.monsters:
		m.tag.poke()
	await _step(1)
	await _shot("79s_kinds_zh")
	await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = true

## 78 ~ 78i. 纵轴判定(任务 64; 只拍这一段: 命令后面加 -- --part=area; 单房间)。打不打得着 = 攻击 / 技能在地上的范围(HitArea: 矩形 / 圆 / 椭圆)碰到目标脚底的受击圆 + 高度重合,
## 原来按纵深格判是它的简化。开着调试绘制: 白色的圆 = 受击圆(圆心 = 脚底), 橙色的轮廓 = 判定在地上的范围(铺在地上), 灰色的叉 + Y MISS = 横向和高度都够得着、只差纵深。
## 78 是第一刀砍在同一行的史莱姆身上(刀的范围: 横向照判定框、纵深半格, 以人物那一行为中点)、78b 是它的近看(放大 2 倍)、
## 78c 是食人魔隔着格线 54 像素(老规则不同格打不着; 现在它的受击圆碰到刀的范围: 打中了)、78d 是关掉调试绘制的同一个画面(白光退了大半);
## 78e / 78f / 78g 是探针技能的三种范围(真的配置里还没有写了 area 的技能——只做机制; 拍完读回真的): 圆(圆心在前面一点, 斜前方 156 像素外的也够得到)、
## 扁矩形(纵深只有 +-8: 隔 64 像素的标 Y MISS)、椭圆(隔着格线的够得到, 出了椭圆够不着);
## 78h 是持续区域(灼烧地面, 三块面板收起来): 脚底出了椭圆、受击圆还碰到一点的也挨打; 78i 是可破坏物的受击圆(木箱隔 70 像素, 刀够得着)
func _capture_area() -> void:
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	var lane := 416.0
	# 78 / 78b. 第一刀砍在同一行的史莱姆身上
	var main: Node2D = await _spawn_single()
	var player: Player = _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	player.global_position = Vector2(400.0, lane)
	player.facing = 1
	var slime: Monster = _spawn_monster_at(main, "slime", Vector2(470.0, lane), 5000)
	slime.facing = -1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)   # 剑伸出去的那一帧, 判定生效中, 已经命中
	await _shot("78_range_and_circles")
	await _shot_zoom("78b_range_zoom", Rect2(300.0, 200.0, 480.0, 330.0), 2)
	await _drop(main)

	# 78c / 78d. 食人魔隔着格线 54 像素(人物在 Y1, 它的脚在 Y2): 它的受击圆(半径 60.5)碰到刀在地上的范围(半格 32) -> 打中了。78d 是关掉调试绘制的同一个画面
	for clean: bool in [false, true]:
		main = await _spawn_single()
		player = _game(main).player
		battle = main.get_node("Battle")
		battle.debug_draw = not clean
		player.global_position = Vector2(400.0, lane)
		player.facing = 1
		var ogre: Monster = _spawn_monster_at(main, "ogre", Vector2(560.0, lane + 54.0), 5000)
		ogre.facing = -1
		await _step(4)
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		if clean:
			await _step(22)   # 判定框已经没了; 挨打的白光退了一大半、数字还浓
		else:
			await _step(10)
		await _shot("78d_across_line_hit_clean" if clean else "78c_across_line_hit")
		await _drop(main)

	# 78e ~ 78g. 探针技能的三种地上的范围(占三个真的技能的格子, 见 _area_skill_table)
	var probe := _area_skill_table()
	SkillDB._reset()
	SkillDB._parse(probe)
	SkillDB._loaded = true
	# 78e. 圆: 圆心在人物前面 220、半径 200——同一行的和斜前方 156 像素外的都够得到(老规则要同格), 圆心外 280 像素的不挨打
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	player.global_position = Vector2(400.0, lane)
	player.facing = 1
	for spot: Vector2 in [Vector2(560.0, lane), Vector2(560.0, 560.0), Vector2(900.0, lane)]:
		_spawn_monster_at(main, "slime", spot, 5000).facing = -1
	await _cast_probe(player, "p_burst")
	await _shot("78e_circle_skill")
	await _drop(main)
	# 78f. 扁矩形: 纵深只有 +-8, 隔 64 像素的那只横向和高度都够得着、只差纵深 -> Y MISS
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	player.global_position = Vector2(400.0, lane)
	player.facing = 1
	for spot: Vector2 in [Vector2(560.0, lane), Vector2(640.0, lane + 64.0)]:
		_spawn_monster_at(main, "slime", spot, 5000).facing = -1
	await _cast_probe(player, "p_line")
	await _shot("78f_flat_skill")
	await _drop(main)
	# 78g. 椭圆: 中心在前面 200, 横 220 纵 60——同一行的、斜前方(中心左 80 下 74)的够得到, 斜着出了椭圆的(中心右 200 下 84)够不着 -> Y MISS
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	player.global_position = Vector2(400.0, lane)
	player.facing = 1
	for spot: Vector2 in [Vector2(560.0, lane), Vector2(520.0, lane + 74.0), Vector2(800.0, lane + 84.0)]:
		_spawn_monster_at(main, "slime", spot, 5000).facing = -1
	_pin_random(7807)
	await _cast_probe(player, "p_wave")
	await _shot("78g_ellipse_skill")
	await _drop(main)
	# 78h. 持续区域(灼烧地面: 横 274 纵 110 的椭圆, 中心在前面 329): 正中的食人魔、脚底出了椭圆 12 像素的史莱姆(受击圆还碰到一点)都挨打, 出了 55 像素的没事
	#      任务 66 起火属性的攻击有几率灼烧: 这一张只拍判定, 灼烧的几率先定成 0(这个场景的随机数没定住, 掷中掷不中两遍拍出来不一样), 拍完读回去
	var burn_chance := float((CharacterDB.element_effect(AttackDef.Element.FIRE)["ails"][0] as Dictionary)["chance"])
	_force_effect(AttackDef.Element.FIRE, "burn", 0.0)
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	main.get_node("HUD").set_panels_hidden(true)   # 右上角的面板正好盖着食人魔的上半身
	player.level = 20   # 这个技能要 15 级才学得了
	player.global_position = Vector2(400.0, lane)
	player.facing = 1
	_spawn_monster_at(main, "ogre", Vector2(729.0, lane), 5000).facing = -1
	_spawn_monster_at(main, "slime", Vector2(700.0, lane + 122.0), 5000).facing = -1
	_spawn_monster_at(main, "slime", Vector2(620.0, lane + 156.0), 5000).facing = -1
	await _cast_probe(player, "searing_ground", 16)
	await _shot("78h_field_circles")
	await _drop(main)
	_force_effect(AttackDef.Element.FIRE, "burn", burn_chance)
	SkillDB._reset()
	SkillDB.ensure_loaded()

	# 78i. 可破坏物一个规矩: 木箱(占地 110 x 71)的受击圆半径是占地宽度的一半 55, 隔 70 像素也挨得到这一刀(半格 32 + 55 = 87 以内)
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	player.global_position = Vector2(400.0, lane)
	player.facing = 1
	_put_breakable(main, "crate", Vector2(600.0, lane + 70.0))
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)
	await _shot("78i_breakable_circle")
	await _drop(main)


## 78e ~ 78g 用的探针技能(真的配置里还没有写了 area 的技能——只做机制; 拍完读回真的): 圆 / 扁矩形 / 椭圆三种地上的范围, 各是一个近身判定。
## 占三个真的技能的格子(没有别的技能要求它们): second_wind / frenzy / blade_master
func _area_skill_table() -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var probes := {
		"second_wind": {"id": "p_burst", "name": "Nova", "desc": "A burst around a point ahead.", "icon": "res://assets/icons/skills/aura_burst.png",
			"hits": [{"from": 0.1, "to": 0.2, "box": [20, 0, 400, 300], "area": {"circle": [220, 0, 200]}, "damage": 20, "knockback": 0, "hitstop": 0.0, "stun": 0.2}]},
		"frenzy": {"id": "p_line", "name": "Needle", "desc": "A thrust that only reaches its own row.", "icon": "res://assets/icons/skills/charge_strike.png",
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 60, 400, 200], "area": {"rect": [0, -8, 400, 16]}, "damage": 20, "knockback": 0, "hitstop": 0.0, "stun": 0.2}]},
		"blade_master": {"id": "p_wave", "name": "Crescent", "desc": "A crescent ahead.", "icon": "res://assets/icons/skills/wave_slash.png",
			"hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 420, 300], "area": {"ellipse": [200, 0, 220, 60]}, "damage": 20, "knockback": 0, "hitstop": 0.0, "stun": 0.2}]},
	}
	var list: Array = []
	for s: Dictionary in data["skills"]:
		var id := str(s["id"])
		if probes.has(id):
			var probe: Dictionary = probes[id]
			probe["type"] = "attack"
			probe["pos"] = s["pos"]
			probe["mp"] = 5
			probe["cooldown"] = 1.0
			probe["cast"] = {"anim": "attack_2", "duration": 0.5}
			list.append(probe)
		else:
			list.append(s)
	data["skills"] = list
	return data


## 学一个技能、放进技能栏的第一格、按一下 1 放出来, 再走 frames 帧(判定从 0.1 秒起生效: 默认走到打中了、判定还画着的那几帧)
func _cast_probe(player: Player, id: String, frames := 9) -> void:
	player.skills.learn(id, player.level)
	player.skills.set_slot(0, id)
	player.mp = float(player.max_mp)
	await _step(2)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(frames)

## 近看界面上的某一块: 把这一帧画面里 rect(界面的坐标)那一块裁出来, 放大 times 倍另存(最近邻, 看得出像素)。记得 await 它
func _shot_zoom(shot_name: String, rect: Rect2, times: int) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var k := float(img.get_width()) / get_viewport().get_visible_rect().size.x
	var region := Rect2i((rect.position * k).floor(), (rect.size * k).ceil())
	region = region.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop := img.get_region(region)
	crop.resize(crop.get_width() * times, crop.get_height() * times, Image.INTERPOLATE_NEAREST)
	crop.save_png("%s/%s.png" % [_out, shot_name])
	print("saved ", shot_name)

## 按住 action 走 frames 帧, 松开再走一帧(76 那一组量着走多远用的)
func _walk_held(action: String, frames: int) -> void:
	Input.action_press(action)
	await _step(frames)
	Input.action_release(action)
	await _step(1)

## node 底下挂着的特效场景(SkillFx)里样子是 look 的有几个
func _fx_count(node: Node, look: String) -> int:
	var n := 1 if node is SkillFx and (node as SkillFx).look == look else 0
	for c in node.get_children():
		n += _fx_count(c, look)
	return n

## 80 那一组用的女巫师(单房间): 人物 20 级、六个技能都学了、技能栏就是这六个, 站在 at 朝右。三块面板 / 说明面板 / 调试绘制先都开着, 要收的镜头自己收(见 _clear_view)。
## 每换一个场景把随机数重新定住: 伤害数字的浮动 / 暴击这些两遍拍出来一样(粒子之外; 粒子的种子写死在场景里)。
## 学技能花的是加进来的 SP, 头上会飘一句 SP +200: 等它淡掉
func _sorceress_scene(at: Vector2) -> Node2D:
	Game.new_name = "Ada"
	Game.new_class = "sorceress"
	Game.dev_mode = true
	var main := await _spawn_single()
	seed(6600 + _sorceress_scenes)
	_sorceress_scenes += 1
	var player := _game(main).player
	player.level = 20
	player.skills.add_sp(200)
	for id in SORCERESS_SKILLS:
		_learn(player, id, 1)
	for i in SORCERESS_SKILLS.size():
		player.skills.set_slot(i, SORCERESS_SKILLS[i])
	player.mp = float(player.max_mp)
	main.get_node("Battle").debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	player.global_position = (_game(main).place as Node2D).to_global(at)
	player.facing = 1
	await _step(100)
	return main

## 收掉右上角的三块面板和左上角的说明面板(真正玩的时候的样子), 调试绘制关着; 多走几帧让说明面板收干净
func _clear_view(main: Node2D) -> void:
	main.get_node("HUD").set_panels_hidden(true)
	Game.dev_mode = false
	main.get_node("Battle").debug_draw = false
	await _step(4)

## 点一下动作键(按下走一帧, 松开再走一帧): 搓招用
func _tap_action(action: String) -> void:
	Input.action_press(action)
	await _step(1)
	Input.action_release(action)
	await _step(1)

## 定住全局的随机数(任务 66): 人物带着属性的攻击打中怪, 结算时要掷属性自带的附加效果(火有几率灼烧、冰有几率霜冻……)。前面的场景受真实时间影响,
## 两遍消耗的随机数不一样多, 这几个老场景里掷中掷不中会变——场景建好、马上要出手之前定一下, 这一张才两遍拍得一样。别处的老镜头要么没有这一掷,
## 要么本来就不稳(有会走的怪 / 掉落的位置 / 世界地图的呼吸框), 不用管
func _pin_random(tag: int) -> void:
	seed(tag)

## 一种属性的附加效果里叫 kind 的那种异常状态, 发动几率改成 chance(80 那一组要结果一定: 拍完把 _capture_sorceress 开头记下的那份读回去)
func _force_effect(element: AttackDef.Element, kind: String, chance: float) -> void:
	for spec: Dictionary in CharacterDB.element_effect(element).get("ails", []):
		if str(spec["kind"]) == kind:
			spec["chance"] = chance

## 80 ~ 80q. 女巫师的技能(任务 66; 只拍这一段: 命令后面加 -- --part=sorceress; 单房间, 人物是女巫师、六个技能都学了)。每张说的是什么见文件开头
func _capture_sorceress() -> void:
	CharacterDB.ensure_loaded()   # 只拍这一段的时候人物表还没读过: 记下的要是真的那一份, 不是空的
	var kept: Dictionary = CharacterDB._element_effects.duplicate(true)
	var lane := 432.0
	var hud: CanvasLayer
	var player: Player
	var battle: BattleSpace
	var slime: Monster

	# 80 / 80b. 技能窗口里火球术 / 空间裂缝的提示框: 属性和属性自带的附加效果(灼烧三样、打灼烧中的目标加暴击率是绿字; 暗的穿透魔法护盾)、范围的档位、
	#      按键写的指令(J + J + U / ← + → + → + Q)、不用学强制的取消
	var main := await _sorceress_scene(Vector2(380.0, lane))
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(1).get_global_rect().get_center())
	await _step(2)
	await _shot("80_fireball_tooltip")
	await _mouse_move(skills_ui.bar_slot(4).get_global_rect().get_center())
	await _step(2)
	await _shot("80b_void_rift_tooltip")
	# 80c. 技能树多出来的第 7 / 8 行(滚到底: 六个新技能都学了、亮着)
	skills_ui.reveal("magic_shield")
	await _mouse_move(Vector2(640.0, 640.0))
	await _step(3)
	await _shot("80c_skill_tree_new_rows")
	# 80d. 魔法护盾的提示框(从技能栏那一格看: 不挡着左边的技能树): 增益的提示框里也有指令(↓ + ↑ + E)
	await _mouse_move(skills_ui.bar_slot(5).get_global_rect().get_center())
	await _step(2)
	await _shot("80d_magic_shield_tooltip")
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_skills")
	await _step(2)
	# 80e. 选项窗口的 Keys 页: Heavy attack 挨着 Attack(U), 换键点它
	var sys: CanvasLayer = main.get_node("SystemUI")
	await _press("ui_cancel")
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _mouse_click(sys.tab_button(1).get_global_rect().get_center())
	await _shot("80e_keys_page_heavy_attack")
	await _press("ui_cancel")
	await _press("ui_cancel")
	await _drop(main)

	# 80f. 重击(按重击键 U): 人物前面一个圆, 打中的怪当场倒地(不击飞), 命中处炸开一圈冲击环 + 法力碎屑(特效场景 heavy_strike)
	main = await _sorceress_scene(Vector2(380.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	slime = _spawn_monster_at(main, "slime", Vector2(500.0, lane + 20.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(3)
	await _tap_action("heavy_attack")
	await _until(func() -> bool: return _fx_count(main, "impact") > 0, 40)
	await _step(8)
	await _shot("80f_heavy_strike")
	await _drop(main)

	# 80g / 80h. 火球术(两下普攻接重击键 J J U): 从普攻里接出来, 火球带着自己的画面飞(特效场景 fireball);
	#      打中第一只怪就没, 打中的地方炸开(fireball_hit), 怪被灼烧(这里把几率定成必中): 头顶的状态图标
	_force_effect(AttackDef.Element.FIRE, "burn", 100.0)
	main = await _sorceress_scene(Vector2(380.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	slime = _spawn_monster_at(main, "slime", Vector2(650.0, lane + 20.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(3)
	await _tap_action("attack")
	await _tap_action("attack")
	await _tap_action("heavy_attack")
	await _until(func() -> bool: return not battle.hazards.is_empty() and battle.hazards[0] is Projectile, 40)
	await _step(9)
	await _shot("80g_fireball_command")
	await _until(func() -> bool: return battle.hazards.is_empty(), 60)
	await _step(4)
	await _shot("80h_fireball_hit_burn")
	await _drop(main)

	# 80i / 80j. 冰刃(普攻接两下重击键 J U U): 三根冰柱由近及远、由小及大(110 / 240 / 400 像素处, 半径 66 / 88 / 110), 各自罩着的怪挨一下; 80j 是近看
	main = await _sorceress_scene(Vector2(380.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	for x: float in [490.0, 620.0, 780.0, 980.0]:
		var mark := _spawn_monster_at(main, "slime", Vector2(x, lane + 96.0), 5000)
		mark.facing = -1
		mark.tag.poke()
	await _step(3)
	await _tap_action("attack")
	await _tap_action("heavy_attack")
	await _tap_action("heavy_attack")
	await _until(func() -> bool: return _fx_count(main, "pillar") >= 3, 90)
	await _step(8)
	await _shot("80i_ice_blades")
	await _shot_zoom("80j_ice_blades_zoom", Rect2(330.0, 100.0, 700.0, 430.0), 2)
	await _drop(main)

	# 80k. 雷击(→ + 技能键1): 一道闪电从天上劈在前面 330 像素处(半径 176 的圆里), 落点一圈光环(特效场景 thunder)
	main = await _sorceress_scene(Vector2(380.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	slime = _spawn_monster_at(main, "slime", Vector2(710.0, lane + 20.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(3)
	await _tap_action("move_right")
	await _tap_action("skill_1")
	await _until(func() -> bool: return _fx_count(main, "thunder") > 0, 40)
	await _step(3)
	await _shot("80k_thunder_strike")
	await _drop(main)

	# 80l. 空间裂缝(← → → + 技能键1): 前方开一块持续区域(特效场景 void_rift: 地上一道发紫光的裂缝), 每半秒一下、把不霸体的怪往中心吸
	main = await _sorceress_scene(Vector2(380.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	for spot: Vector2 in [Vector2(620.0, lane - 50.0), Vector2(880.0, lane + 70.0)]:
		var pulled := _spawn_monster_at(main, "slime", spot, 5000)
		pulled.facing = -1
		pulled.tag.poke()
	await _step(3)
	await _tap_action("move_left")
	await _tap_action("move_right")
	await _tap_action("move_right")
	await _tap_action("skill_1")
	await _until(func() -> bool: return not battle.hazards.is_empty() and battle.hazards[0] is Field, 40)
	await _step(42)
	await _shot("80l_void_rift")
	await _drop(main)

	# 80m. 魔法护盾(↓ ↑ + 技能键2): 放的时候脚下一圈光环(特效场景 magic_shield), 人物泛着护盾颜色的光, 底部状态条上多了护盾的图标
	main = await _sorceress_scene(Vector2(640.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	await _step(3)
	await _tap_action("move_down")
	await _tap_action("move_up")
	await _tap_action("skill_2")
	await _until(func() -> bool: return _fx_count(main, "shield_ring") > 0, 40)
	await _step(9)
	await _shot("80m_magic_shield")
	await _drop(main)

	# 80n. 打灼烧中的目标: 人物的任何一下暴击率 + 火属性的 burn_crit(这里定成 100, 人物自己的暴击率是 0)——普通攻击(物理)打在灼烧的史莱姆身上也是暴击
	CharacterDB._element_effects[ItemDB.ELEMENTS[AttackDef.Element.FIRE - 1]]["burn_crit"] = 100.0
	main = await _sorceress_scene(Vector2(380.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	player = _game(main).player
	slime = _spawn_monster_at(main, "slime", Vector2(560.0, lane + 20.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	player.crit_rate = 0.0
	player.magic_crit_rate = 0.0
	await _step(2)
	slime.apply_ailment({"kind": "burn", "chance": 100.0, "time": 30.0, "damage": 6.0}, player)
	await _step(14)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)
	await _shot("80n_burn_critical_hit")
	await _drop(main)

	# 80o. 霜冻: 冰属性的攻击打中了, 怪染上霜蓝色、移速 / 攻速 -30%(头顶的状态图标)。用的是冰霜弹(冰属性的占位技能), 几率定成必中
	_force_effect(AttackDef.Element.ICE, "frost", 100.0)
	_force_effect(AttackDef.Element.ICE, "freeze", 0.0)
	main = await _sorceress_scene(Vector2(380.0, lane))
	hud = main.get_node("HUD")
	battle = main.get_node("Battle")
	await _clear_view(main)
	player = _game(main).player
	_learn(player, "frost_bolt", 1)
	player.skills.set_slot(0, "frost_bolt")
	slime = _spawn_monster_at(main, "slime", Vector2(560.0, lane + 20.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(3)
	await _press("skill_1")
	await _until(func() -> bool: return slime.has_ailment("frost"), 90)
	await _step(8)
	await _shot("80o_frost")
	await _drop(main)
	# 前面为了结果一定改过的几率(灼烧 / 霜冻必中、打灼烧的暴击率 100)读回去: 80p 的提示框写的是真的数
	CharacterDB._element_effects = kept.duplicate(true)

	# 80p / 80q. 中文: 火球术的提示框(属性效果 / 范围 / 指令 / 强制那几行); 面板都开着放冰刃(说明面板里指令那一行多了重击键 U)
	I18n.set_locale("zh_CN")
	main = await _sorceress_scene(Vector2(380.0, lane))
	skills_ui = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(1).get_global_rect().get_center())
	await _step(2)
	await _shot("80p_zh_fireball_tooltip")
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_skills")
	await _step(2)
	await _drop(main)
	main = await _sorceress_scene(Vector2(380.0, lane))
	battle = main.get_node("Battle")
	slime = _spawn_monster_at(main, "slime", Vector2(620.0, lane + 96.0), 5000)
	slime.facing = -1
	slime.tag.poke()
	await _step(3)
	await _tap_action("attack")
	await _tap_action("heavy_attack")
	await _tap_action("heavy_attack")
	await _until(func() -> bool: return _fx_count(main, "pillar") >= 3, 90)
	await _step(8)
	await _shot("80q_zh_ice_blades")
	await _drop(main)
	I18n.set_locale("en")
	CharacterDB._element_effects = kept
	Game.dev_mode = true
	await _step(2)

## 81 那一组用的技能表(探针): 只回血的 Second Wind 换成一个写了 reset 的增益 v_reset(冷却 12 秒; 放成了别的技能的冷却全部重置), 占它的格子。
## 真的配置里没有写了 reset 的技能——只做机制, 拍完读回真的
func _reset_skill_table() -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	var list: Array = []
	for s: Dictionary in data["skills"]:
		if str(s["id"]) == "second_wind":
			list.append({"id": "v_reset", "name": "Time Recall", "type": "buff", "desc": "Every other skill is ready again at once.", "icon": "res://assets/icons/skills/second_wind.png",
				"pos": [4, 1], "mp": 5, "time": 5, "stats": {"atk": 5}, "cooldown": 12, "reset": true})
			continue
		list.append(s)
	data["skills"] = list
	return data

## 81 那一组的一个场景: 单房间、剑士, 升龙斩 / 战吼 / Time Recall(冷却 4 / 20 / 12 秒)放在技能栏的前三格, 站在开局的位置上。
## clear = 收起三块面板和说明面板(真正玩的样子: 拍头顶的飘字)
func _cdr_scene(clear: bool) -> Node2D:
	Game.dev_mode = not clear
	var main := await _spawn_single()
	var player := _game(main).player
	player.level = 10
	player.skills.add_sp(200)
	for i in 3:
		var id: String = ["rising_slash", "war_cry", "v_reset"][i]
		player.skills.learn(id, player.level)
		player.skills.set_slot(i, id)
	player.mp = float(player.max_mp)
	main.get_node("Battle").debug_draw = false
	if clear:
		main.get_node("HUD").set_panels_hidden(true)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(100)   # 加 SP 的飘字落掉
	return main

## 81 ~ 81k. 冷却缩减 / 冷却恢复速度 / 重置冷却的道具和技能(任务 67)。只重拍这一组的时候在命令后面加 -- --part=cooldown。每张说的是什么见文件开头。
## 真的配置里还没有带冷却缩减 / 冷却恢复速度的装备、重置冷却的药水和技能(只做机制): 这一组用的都是探针——技能表里的 Time Recall(写了 reset)、
## 多一件 Hourglass Ring(冷却缩减 10 / 冷却恢复速度 25)和一瓶 Clear-Mind Tonic(用了所有技能的冷却重置), 拍完读回真的
func _capture_cooldown_reduction() -> void:
	SkillDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	ItemDB.ensure_loaded()
	SkillDB._reset()
	SkillDB._parse(_reset_skill_table())
	SkillDB._loaded = true
	var items_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ItemDB.PATH))
	items_data["items"].append({"id": "v_hourglass_ring", "name": "Hourglass Ring", "type": "equipment", "slot": "ring", "level": 1, "rarity": "rare",
		"icon": "res://assets/icons/falcon_ring.png", "monster_drop": false, "stats": {"cdr": 10, "cd_recovery": 25}, "desc": "The sand runs the way you want.", "price": 600})
	items_data["items"].append({"id": "v_reset_tonic", "name": "Clear-Mind Tonic", "type": "consumable", "rarity": "rare", "icon": "res://assets/icons/potion_cure.png",
		"effect": {"reset_cooldowns": true}, "cooldown": 30, "desc": "Every skill is ready again at once.", "price": 300})
	ItemDB._reset()
	ItemDB._parse(items_data)
	ItemDB._loaded = true

	# 81. 刚放完战吼(第 2 格, 冷却 20 秒)和升龙斩(第 1 格, 冷却 4 秒)一秒钟: 技能栏的两格盖着冷却的遮罩——遮罩按这一下冷却的总长从满往空退
	#     (升龙斩的退了四分之一, 战吼的才退了一点; 任务 67 之前遮罩不知道总长, 最后一秒之前一直是满的)
	var main := await _cdr_scene(false)
	var player := _game(main).player
	await _press("skill_2")
	await _step(30)   # 战吼的施放动作播完
	await _press("skill_1")
	await _step(56)
	await _shot("81_cooldown_cover_drains")
	# 81b. 身上挂着减益(冷却缩减 -40): 技能提示框的冷却一行写拖长了的 5.6 秒, 括号里是技能表的 4 秒, 红字
	player.apply_debuff({"name": "Time Drag", "time": 300.0, "stats": {"cdr": -40.0}}, null)
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("81b_tooltip_stretched")
	# 81c. 减益没了、戴上 Hourglass Ring(冷却缩减 10 / 冷却恢复速度 25): 冷却 2.9 秒, 括号里是 4 秒, 绿字
	player.debuffs.clear()
	player._on_debuffs_changed()
	_wear(player, "v_hourglass_ring")
	# 提示框只在鼠标挪到格子上 / 技能书变了的时候重写(身上的冷却缩减变了它自己不刷新): 挪开再停回来
	await _mouse_move(Vector2(640.0, 640.0))
	await _step(2)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("81c_tooltip_reduced")
	# 81d. Time Recall 的提示框: 冷却 8.6 秒(12 秒), 多一行 Cooldown Reset
	await _mouse_move(skills_ui.bar_slot(2).get_global_rect().get_center())
	await _step(2)
	await _shot("81d_reset_skill_tooltip")
	# 81e. 人物窗口多出的一行: Final Cooldown Reduction +28%(绿字)
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_skills")
	await _press("toggle_character")
	await _step(6)
	await _shot("81e_character_window")
	# 81f / 81g. 物品栏里的提示框: 戴在手上的 Hourglass Ring(冷却缩减 +10% / 冷却恢复速度 +25%)、消耗品那一页的 Clear-Mind Tonic(Use: Resets all skill cooldowns)
	await _press("toggle_character")
	await _press("toggle_inventory")
	await _step(4)
	var items: CanvasLayer = main.get_node("ItemUI")
	await _mouse_move(items.slot_view(Inventory.Ref.equip("ring")).get_global_rect().get_center())
	await _step(2)
	await _shot("81f_ring_tooltip")
	player.inventory.add(ItemDB.item("v_reset_tonic"))
	await _step(2)
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	await _step(2)
	await _mouse_move(items.slot_view(_ref_of(player.inventory, "v_reset_tonic")).get_global_rect().get_center())
	await _step(2)
	await _shot("81g_reset_tonic_tooltip")
	# 81h / 81i. 中文: 升龙斩的提示框(2.9 秒（4 秒）)、人物窗口(最终冷却缩减 +28%)
	I18n.set_locale("zh_CN")
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("81h_zh_tooltip_reduced")
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_skills")
	await _press("toggle_character")
	await _step(6)
	await _shot("81i_zh_character_window")
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_character")
	await _step(2)
	await _drop(main)
	I18n.set_locale("en")

	# 81j. 两个技能都在冷却(技能栏的前两格盖着遮罩), 喝下 Clear-Mind Tonic: 遮罩没了, 头顶飘 Cooldowns reset(面板收起来)
	main = await _cdr_scene(true)
	player = _game(main).player
	player.inventory.add(ItemDB.item("v_reset_tonic"))
	await _press("skill_2")
	await _step(30)
	await _press("skill_1")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _step(10)
	player.use_consumable(_ref_of(player.inventory, "v_reset_tonic"))
	await _step(12)
	await _shot("81j_reset_tonic")
	await _drop(main)

	# 81k. 同样两个技能在冷却, 放 Time Recall(第 3 格): 别的技能的冷却全没了、它自己的冷却开始走(第 3 格盖着遮罩), 头顶飘 Cooldowns reset
	main = await _cdr_scene(true)
	player = _game(main).player
	await _press("skill_2")
	await _step(30)
	await _press("skill_1")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	await _press("skill_3")
	await _step(14)
	await _shot("81k_reset_skill")
	await _drop(main)
	# 读回真的技能表和道具表
	SkillDB._reset()
	SkillDB.ensure_loaded()
	ItemDB._reset()
	ItemDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)

## 82 那一组的一个场景: 单房间、剑士(Lv.10), Triple Slash 学到 5 级(震地波的前置), 震地波 / 战吼放在技能栏的前两格。
## clear = 收起三块面板和说明面板(真正玩的样子)
func _recovery_scene(clear: bool) -> Node2D:
	Game.dev_mode = not clear
	var main := await _spawn_single()
	var player := _game(main).player
	player.level = 10
	player.skills.add_sp(600)
	# 震地波的前置链: 升龙斩 3 级 -> Triple Slash 5 级 -> 震地波
	var learned := true
	for id in ["rising_slash", "rising_slash", "rising_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "triple_slash", "shockwave", "war_cry"]:
		learned = learned and player.skills.learn(id, player.level)
	if not learned:
		push_error("82 那一组: 震地波 / 战吼没学成(前置 / SP / 等级不对), 下面放不出技能")
	player.skills.set_slot(0, "shockwave")
	player.skills.set_slot(1, "war_cry")
	player.crit_rate = 0.0
	main.get_node("Battle").debug_draw = false
	if clear:
		main.get_node("HUD").set_panels_hidden(true)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(120)   # 升级 / 加 SP 的飘字落掉
	return main

## 人物摆回 (420, 464) 朝右, 停下, 技能都就绪
func _recovery_park(player: Player) -> void:
	for action in ["move_left", "move_right", "move_up", "move_down", "attack", "jump"]:
		Input.action_release(action)
	player.global_position = Vector2(420.0, 464.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	player.skills._cooldowns.clear()
	player.mp = float(player.max_mp)
	await _step(4)

## 82 ~ 82g. 后摇取消(任务 68)。只重拍这一组的时候在命令后面加 -- --part=recovery。每张说的是什么见文件开头。
## 后摇取消没有自己的画面(动作过了取消点之后按方向就走、双击就跑), 拍的是那一时刻人物的姿势——同一机位按了方向的 / 没按的各一张作对照
func _capture_recovery() -> void:
	# 82 / 82b. 普攻第一段打在史莱姆身上: 这一下先打中(顿帧 4 帧, 取消点跟着往后挪), 判定完了——按住 → 的人已经在走;
	#      没按方向的同一时刻还在收招。两张各用一个新场景(连击数 / 打中了几下都从头算, 面板上都是 1)
	var main: Node2D
	var player: Player
	for held in [true, false]:
		if not held:
			await _drop(main)
		main = await _recovery_scene(false)
		player = _game(main).player
		var slime := _spawn_monster_at(main, "slime", Vector2(560.0, 464.0), 5000)
		await _recovery_park(player)
		await _step(20)
		Input.action_press("attack")
		await _step(1)
		Input.action_release("attack")
		await _step(1)
		if held:
			Input.action_press("move_right")   # 攻击开始之后才按的
		await _step(19)
		await _shot("82_recovery_walk" if held else "82b_recovery_stay")
		if held:
			Input.action_release("move_right")
		slime.queue_free()
		await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
		await _step(60)   # 伤害数字 / 连击数落掉
		main.get_node("Battle").combo.reset()

	# 82c. 震地波(动作 0.55 秒, 判定 0.2 ~ 0.32 秒): 判定放完了, 按住方向就走——身前的挥砍特效还没散
	await _recovery_park(player)
	await _press("skill_1")
	Input.action_press("move_right")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)   # 0.32 秒一过就走了(动作还有 0.2 秒没收)
	await _step(1)
	await _shot("82c_skill_walk")
	Input.action_release("move_right")
	await _step(30)

	# 82d. 技能的后摇里双击: 取消的那一刻直接起跑(姿势是冲刺, 状态面板写着 dashing)
	await _recovery_park(player)
	await _press("skill_1")
	await _step(13)
	Input.action_press("move_right")
	await _step(1)
	Input.action_release("move_right")
	await _step(1)
	Input.action_press("move_right")   # 第二下, 按住
	await _until(func() -> bool: return player.is_dashing(), 60)
	await _step(3)
	await _shot("82d_skill_dash")
	Input.action_release("move_right")
	await _step(30)
	await _drop(main)

	# 82e. 同一个镜头收起面板(真正玩的时候的样子)
	main = await _recovery_scene(true)
	player = _game(main).player
	await _recovery_park(player)
	await _press("skill_1")
	await _step(13)
	Input.action_press("move_right")
	await _step(1)
	Input.action_release("move_right")
	await _step(1)
	Input.action_press("move_right")
	await _until(func() -> bool: return player.is_dashing(), 60)
	await _step(3)
	await _shot("82e_skill_dash_clean")
	Input.action_release("move_right")
	await _step(30)
	await _drop(main)

	# 82f. 空中攻击(收起面板: 跳到高处人会上面板后面): 上升的后半段砍一下, 判定(0.22 秒)完了按着 ← 就接着在空中挪——
	#      姿势回到跳跃、人离地 250 像素左右(影子在脚底下很远), 往左偏了(空中不能起跑)。站在最前面一排: 最高点的时候头还在画面里
	main = await _recovery_scene(true)
	player = _game(main).player
	await _recovery_park(player)
	player.global_position = Vector2(640.0, 584.0)
	await _step(2)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(12)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	Input.action_press("move_left")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _step(2)
	await _shot("82f_air_attack_steered")
	Input.action_release("move_left")
	await _until(func() -> bool: return not player.is_airborne(), 120)
	await _step(10)
	await _drop(main)
	main = await _recovery_scene(false)
	player = _game(main).player

	# 82g. 增益技能(战吼, 动作 0.4 秒)的后摇不能取消: 按着方向也还在施放的动作里(身上已经有战吼的图标)
	await _recovery_park(player)
	await _press("skill_2")
	Input.action_press("move_right")
	await _step(20)
	await _shot("82g_buff_stays")
	Input.action_release("move_right")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 60)
	await _step(4)
	await _drop(main)
	Game.dev_mode = true

## 83 那一组用的表(探针, 只在内存里): 技能表加四个带读条的技能(空着的四格: 第 7 行和第 6 行的右两格), 怪物表给食人魔首领 / 食人魔 / 史莱姆 / 食人花各加一招带读条的。
## 真的配置里还没有带读条的技能 / 招(只做机制), 拍完读回真的。返回给中文那几张用的翻译(探针的名字翻译表里没有, 临时挂上; 拍完摘掉)
func _cast_tables() -> Translation:
	SkillDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	MonsterDB.ensure_loaded()
	var sd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SkillDB.PATH))
	sd["skills"].append_array([
		{"id": "v_chant", "name": "Focused Strike", "type": "attack", "desc": "A cut that takes a moment to line up: the bar at the top of the screen has to fill before it lands.",
			"icon": "res://assets/icons/skills/execution.png", "pos": [3, 7], "mp": 10, "cooldown": 6, "speed": "cast", "cast_time": 1.0,
			"cast": {"anim": "attack", "duration": 0.5}, "fx": {"color": "#9fd0ff", "size": 1.2},
			"hits": [{"from": 0.21, "to": 0.3, "box": [11, 0, 285, 340], "damage": 60, "knockback": 329}]},
		{"id": "v_hymn", "name": "Battle Hymn", "type": "buff", "desc": "A slow verse: restores Health and raises Physical Attack for a while.",
			"icon": "res://assets/icons/skills/second_wind.png", "pos": [4, 7], "mp": 15, "cooldown": 10, "cast_time": 1.0, "time": 10, "heal": 20, "stats": {"atk": 10}},
		{"id": "v_plate_chant", "name": "Iron Chant", "type": "attack", "desc": "An armoured cut with a cast time: hits do not break its bar.",
			"icon": "res://assets/icons/skills/iron_body.png", "pos": [4, 6], "mp": 10, "cooldown": 6, "cast_time": 1.0, "armor": true,
			"cast": {"anim": "attack", "duration": 0.5}, "hits": [{"from": 0.21, "to": 0.3, "box": [11, 0, 285, 340], "damage": 60, "knockback": 329}]},
		{"id": "v_soft_hymn", "name": "Open Chant", "type": "buff", "desc": "An armoured verse whose cast can be broken all the same.",
			"icon": "res://assets/icons/skills/focus.png", "pos": [3, 6], "mp": 15, "cooldown": 10, "cast_time": 1.0, "armor": true, "cast_armor": false, "cancel_from": 0,
			"time": 10, "stats": {"atk": 10}},
	])
	SkillDB._reset()
	SkillDB._parse(sd)
	SkillDB._loaded = true
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	for m: Dictionary in md["monsters"]:
		match str(m["id"]):
			"ogre_boss":
				m["skills"] = [{"name": "Ground Breaker", "duration": 0.8, "cast_time": 2.5, "cooldown": 10,
					"hits": [{"from": 0.3, "to": 0.5, "box": [33, 0, 315, 516], "damage": 30, "knockback": 1042, "launch": 1262, "down": 1.0, "hitstop": 0.08, "stun": 0.35}]}]
			"ogre":
				m["skills"] = [{"name": "Heavy Swing", "duration": 0.7, "cast_time": 2.0, "cooldown": 8,
					"hits": [{"from": 0.26, "to": 0.42, "box": [27, 0, 252, 411], "damage": 18, "knockback": 933, "launch": 1042, "hitstop": 0.08, "stun": 0.35}]}]
			"slime":
				m["skills"] = [{"name": "Slow Bounce", "duration": 0.5, "cast_time": 2.0, "cooldown": 6,
					"hits": [{"from": 0.15, "to": 0.3, "box": [5, 0, 126, 71], "damage": 6, "knockback": 439, "hitstop": 0.05, "stun": 0.25, "lunge": 247}]}]
			"bloom_maw":
				m["skills"].append({"name": "Pollen Burst", "duration": 0.6, "cast_time": 1.5, "cooldown": 7,
					"hits": [{"from": 0.22, "to": 0.34, "box": [25, 0, 250, 280], "damage": 16, "knockback": 500, "hitstop": 0.06, "stun": 0.3}]})
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair: Array in [["Ground Breaker", "裂地一击"], ["Focused Strike", "凝神一击"], ["Iron Chant", "铁咏"], ["Open Chant", "敞开的咏唱"], ["Battle Hymn", "战歌"],
			["A cut that takes a moment to line up: the bar at the top of the screen has to fill before it lands.", "蓄一下力再砍: 屏幕顶上那条读条走完了才落下来。"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

## 83 那一组的一个场景: 单房间、剑士(Lv.10), 四个带读条的技能放在技能栏的前四格(Focused Strike / Battle Hymn / Iron Chant / Open Chant)。
## play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧)
func _cast_scene(play: bool) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	var player := _game(main).player
	player.level = 10
	player.skills.add_sp(200)
	for i in 4:
		var id: String = ["v_chant", "v_hymn", "v_plate_chant", "v_soft_hymn"][i]
		player.skills.learn(id, player.level)
		player.skills.set_slot(i, id)
	player.crit_rate = 0.0
	main.get_node("Battle").debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(100)   # 加 SP 的飘字落掉
	return main

## 人物摆到 at 朝右, 停下, 技能都就绪, 生命值 / 法力值回满、关掉自然回复(读条被打断之后看得出法力值照扣)
func _cast_park(player: Player, at: Vector2) -> void:
	for action in ["move_left", "move_right", "move_up", "move_down", "attack", "jump"]:
		Input.action_release(action)
	player.reset(at)
	player.skills.reset_cooldowns()
	player.mp_regen = 0.0
	await _step(4)

## 83 ~ 83o. 读条 / 施法条(任务 70)。只重拍这一组的时候在命令后面加 -- --part=cast。每张说的是什么见文件开头。
func _capture_cast() -> void:
	var zh := _cast_tables()
	var main: Node2D = await _cast_scene(false)
	var player: Player = _game(main).player
	var battle: BattleSpace = main.get_node("Battle")

	# 83. 人物在读条(Focused Strike, 读 1 秒; 面板开着 = 开发时的样子): 施法条挂在说明面板的下面——PLAYER  is casting  Focused Strike, 蓝色的条走了一半;
	#      人定格在出招的第一帧, 状态面板的姿势一行写着 (casting), 技能栏那一格盖着冷却
	await _cast_park(player, Vector2(620.0, 480.0))
	await _press("skill_1")
	await _until(func() -> bool: return player.cast_progress() >= 0.5, 90)
	await _shot("83_cast_player")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)

	# 83b / 83c. 食人魔首领(Boss)在读条: 同一条位置上换成它的——名字是橙色的, 条走了一小半, 外面一圈霸体的金(它常驻霸体, 这条打不断); 怪物定格在出招的第一帧。
	#      83c 是条的近看
	var boss := _spawn_monster_at(main, "ogre_boss", Vector2(900.0, 576.0), 5000)
	boss.rank = Monster.Rank.BOSS
	boss.facing = -1
	boss.start_attack(boss.skills[0])
	await _until(func() -> bool: return boss.cast_progress() >= 0.45, 200)
	await _shot("83b_cast_boss")
	await _shot_zoom("83c_cast_bar_zoom", Rect2(110.0, 350.0, 460.0, 92.0), 2)
	await _drop(main)

	# 83d 起: 真正玩的时候的样子(没有说明面板; 状态面板开着, 条摆在屏幕左沿和状态面板之间那一带的正中)
	main = await _cast_scene(true)
	player = _game(main).player
	battle = main.get_node("Battle")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")

	# 83d. 精英(食人魔)在读条: 绿色的条、没有金边(它不霸体, 读条打得断); 右边一只普通史莱姆也在读条——普通怪的读条只有姿势, 不挂条
	var elite := _spawn_monster_at(main, "ogre", Vector2(540.0, 560.0), 5000)
	elite.rank = Monster.Rank.ELITE
	elite.facing = -1
	elite.start_attack(elite.skills[0])
	var slime := _spawn_monster_at(main, "slime", Vector2(940.0, 576.0), 5000)
	slime.facing = -1
	slime.start_attack(slime.skills[0])
	await _cast_park(player, Vector2(260.0, 560.0))
	await _until(func() -> bool: return elite.cast_progress() >= 0.5, 200)
	await _shot("83d_cast_elite_and_normal")

	# 83e. 读条被打断: 人物一刀砍在读条的精英身上——同一条位置上换成红字 Cast interrupted, 条停在断的那一刻(灰的); 精英挨了打
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _until(func() -> bool: return battle.combo.count >= 1, 90)
	await _step(6)
	await _shot("83e_cast_interrupted")
	battle.combo.reset()
	elite.queue_free()
	slime.queue_free()
	await _step(80)   # 伤害数字 / 连击数落掉

	# 83f. 人物的读条被打断: 身旁的食人魔(不出招, 直接给它一下)砍在读条的人物身上——条换成 PLAYER  Cast interrupted;
	#      技能没放出来, 法力值和冷却照扣(技能栏那一格还盖着)
	var foe := _spawn_monster_at(main, "ogre", Vector2(480.0, 560.0), 5000)
	foe.facing = -1
	await _cast_park(player, Vector2(240.0, 560.0))
	await _press("skill_1")
	await _step(40)
	player.take_hit(foe, Hitbox.new(foe, AttackDef.make({"damage": 12, "hitstop": 0.0, "stun": 0.4, "knockback": 400.0})))
	await _step(8)
	await _shot("83f_cast_player_broken")
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 90)

	# 83g. 人物读 Iron Chant(技能自己霸体)的条: 条的外面描着一圈霸体的金——这条打不断
	await _cast_park(player, Vector2(240.0, 560.0))
	await _press("skill_3")
	await _until(func() -> bool: return player.cast_progress() >= 0.5, 90)
	await _shot("83g_cast_player_armoured")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 90)
	foe.queue_free()   # 这一刀落在它身上了
	battle.combo.reset()
	await _step(80)

	# 83h / 83i. 一张图的怪(食人花, 这里当 Boss)读条: 姿势是程序动出来的——往后仰着蓄力(左边一只站着的作对照); 83i 是近看(放大 2 倍)
	player.global_position = Vector2(120.0, 560.0)
	var maw := _spawn_monster_at(main, "bloom_maw", Vector2(560.0, 590.0), 5000)
	maw.rank = Monster.Rank.BOSS
	maw.facing = -1
	maw.start_attack(maw.skills[1])   # 表里那一招的后面加的
	var still := _spawn_monster_at(main, "bloom_maw", Vector2(330.0, 410.0), 5000)
	still.facing = -1
	await _until(func() -> bool: return maw.cast_progress() >= 0.6, 200)
	await _shot("83h_cast_picture_pose")
	await _shot_zoom("83i_cast_picture_zoom", Rect2(400.0, 270.0, 270.0, 330.0), 2)
	maw.queue_free()
	still.queue_free()

	# 83j / 83k. 技能提示框的施放时间一行: 1.0 s; 施放速度翻倍是 0.5 s, 括号里是技能表的 1.0 s, 绿字
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("83j_tooltip_cast_time")
	player.cast_speed = 2.0
	# 提示框只在鼠标挪到格子上 / 技能书变了的时候重写: 挪开再停回来
	await _mouse_move(Vector2(640.0, 640.0))
	await _step(2)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("83k_tooltip_cast_time_fast")
	player.cast_speed = 1.0
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_skills")
	await _step(4)

	# 83l. Boss 在读条: 条在屏幕左沿和状态面板之间那一带的正中, 顶在上沿
	player.reset(Vector2(240.0, 480.0))
	boss = _spawn_monster_at(main, "ogre_boss", Vector2(660.0, 584.0), 5000)
	boss.rank = Monster.Rank.BOSS
	boss.facing = -1
	boss.start_attack(boss.skills[0])
	await _until(func() -> bool: return boss.cast_progress() >= 0.45, 200)
	await _shot("83l_cast_boss_play")
	# 83m. 状态面板也关了(F3): 屏幕正中, 顶在上沿(和 DNF 一样)。Boss 挪到右边去, 它头顶的血条别压着这一条
	boss.global_position = Vector2(1060.0, 584.0)
	await _press("toggle_status_panel")
	await _step(4)
	await _shot("83m_cast_boss_centre")
	await _press("toggle_status_panel")   # 开回来
	boss.global_position = Vector2(660.0, 584.0)
	await _step(4)
	# 83n. 中文: 食人魔首领 正在施放 裂地一击
	I18n.set_locale("zh_CN")
	await _step(4)
	await _shot("83n_cast_boss_zh")
	# 83o. 中文的技能提示框(施放时间 1.0 秒)
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_skills")
	await _step(4)
	await _mouse_move(skills_ui.bar_slot(0).get_global_rect().get_center())
	await _step(2)
	await _shot("83o_tooltip_cast_zh")
	await _mouse_move(Vector2(640.0, 640.0))
	await _press("toggle_skills")
	await _step(4)
	await _drop(main)
	I18n.set_locale("en")
	TranslationServer.remove_translation(zh)
	SkillDB._reset()
	SkillDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)

## 84 那一组用的表(探针, 只在内存里): 怪物表加三种——Herder(会召小弟的怪: 拿一张图的怪物当画面, 个子矮, 面板挡不着)和两种小弟
## (写了 underling 的 Hatchling / Brood Keeper, 也是一张图的怪物, 不用做场景), 另有一种 Drone 当 84f 那个房间自己的怪。Herder 三招: 呼小弟(最多 3 只)/ 呼守巢者(写了 stay 的, 最多 2 只)/ 呼一窝(最多 6 只)。
## 真的配置里还没有小弟和召小弟的招(只做机制), 拍完读回真的。返回给中文那一张用的翻译(探针的名字翻译表里没有, 临时挂上; 拍完摘掉)
func _underling_tables() -> Translation:
	MonsterDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	var bite := {"active_from": 0.1, "active_to": 0.2, "box": [5, 0, 126, 71], "damage": 4, "knockback": 200}
	md["monsters"].append_array([
		{"id": "v_herder", "name": "Herder", "hp": 600, "cost": 10, "move_speed": 180, "attack_range": 150, "attack": bite,
			"picture": {"image": "res://assets/monsters/sylvana/spore_moth.png", "scale": 0.5},
			"skills": [
				{"name": "Call for Help", "duration": 0.5, "cooldown": 8, "range": [0, 1200],
					"hits": [{"kind": "summon", "from": 0.2, "monster": "v_hatchling", "time": 20, "max": 3, "hp": 0.5}]},
				{"name": "Call the Keeper", "duration": 0.5, "cooldown": 8, "range": [0, 1200],
					"hits": [{"kind": "summon", "from": 0.2, "monster": "v_keeper", "max": 2, "stay": true}]},
				{"name": "Rouse the Nest", "duration": 0.5, "cooldown": 8, "range": [0, 1200],
					"hits": [{"kind": "summon", "from": 0.2, "monster": "v_hatchling", "time": 20, "max": 6, "hp": 0.5}]},
			]},
		{"id": "v_drone", "name": "Drone", "hp": 30, "cost": 5, "picture": {"image": "res://assets/monsters/sylvana/pollen_wisp.png", "scale": 0.5}},   # 84f: 房间原来的怪(不给经验、不掉东西)
		{"id": "v_hatchling", "name": "Hatchling", "underling": true, "hp": 40, "move_speed": 260, "attack_range": 150, "attack": bite,
			"picture": {"image": "res://assets/monsters/sylvana/sporeling.png", "scale": 0.38}},
		{"id": "v_keeper", "name": "Brood Keeper", "underling": true, "hp": 120, "move_speed": 200, "attack_range": 170, "attack": bite,
			"picture": {"image": "res://assets/monsters/sylvana/petal_assassin.png", "scale": 0.4}},
	])
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair: Array in [["Hatchling", "幼崽"], ["Brood Keeper", "守巢者"], ["Herder", "牧兽者"], ["Drone", "傀儡虫"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

## 84 那一组的一个场景: 单房间、剑士。play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧)
func _underling_scene(play: bool) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	_game(main).player.hp_regen = 0.0   # 84c 里挨了小弟一下, 看得出生命值少了一截
	main.get_node("Battle").debug_draw = false
	await _step(2)
	return main

## 84 那一组的主人: 一只 Herder 摆在 local、朝 facing(1 右 / -1 左), 当它是这个房间刷出来的(手摆的不登记, 状态面板的怪物数就数不到它)
func _underling_lord(main: Node2D, local: Vector2, facing: int) -> Monster:
	var lord := _spawn_monster_at(main, "v_herder", local, 600)
	var room: Room = _dungeon(main).room
	room.monsters.append(lord)
	room.pack_of.append(-1)
	lord.facing = facing
	return lord

## 小弟不出手、站着不动(这一组拍的都是摆好的阵形)
func _underling_hold(pack: Array) -> void:
	for s in pack:
		s.ai_enabled = false
		s.anim.play(s.anim.animation, true)   # 一张图的画面: 姿势按动作的进度算, 从头播起马上停住(同 _hold_still)
		s.anim.pause()

## 正在淡出的小弟停在半透明(淡出按物理帧走, 见 Summoned._physics_process): 关掉它的物理帧, 定成 alpha
func _hold_fading(u: Underling, alpha: float) -> void:
	u.set_physics_process(false)
	u.visual.modulate.a = alpha

## 鼠标真的挪开(怪物头顶的悬停看的是鼠标的真实位置): 挪到两块状态条之间什么都没有的地方, 等系统把这次移动送回来
func _mouse_away() -> void:
	Input.warp_mouse(_to_window(Vector2(640.0, 650.0)))
	await _step(6)

## 84 ~ 84h. 怪物的技能召小弟(任务 72)。只重拍这一组的时候在命令后面加 -- --part=underlings。每张说的是什么见文件开头。
func _capture_underlings() -> void:
	var zh := _underling_tables()
	var lethal := AttackDef.make({"damage": 9999, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var main: Node2D = await _underling_scene(false)
	var player: Player = _game(main).player
	var room: Room = _dungeon(main).room

	# 84. Herder 刚召出三只小弟(面板开着 = 开发时的样子): 两只站在它身后(左边)一排、一只在另一侧, 都朝着人物; 右上角状态面板的怪物数是 4
	await _cast_park(player, Vector2(700.0, 572.0))
	var lord := _underling_lord(main, Vector2(400.0, 520.0), 1)
	for i in 3:
		lord._release(lord.skills[0])
	var pack := lord.underlings_of("v_hatchling")
	_underling_hold(pack)
	_hold_still(main)
	await _mouse_away()
	await _shot("84_underling_pack")

	# 84b. 近看(放大 2 倍): 鼠标停在一只小弟身上——头顶挂着它的等级和名字、一层血条(和普通怪一样, 平时不显示); 精英 / Boss 的大血条不跟它
	var u: Underling = pack[1]
	Input.warp_mouse(_to_window(u.global_position + Vector2(30.0, -40.0)))   # 停在它身上、别碰到主人(主人挨得近, 停在中间两个都算)
	await _step(6)
	await _shot_zoom("84b_underling_tag_zoom", Rect2(230.0, 300.0, 430.0, 300.0), 2)
	await _mouse_away()
	await _drop(main)

	# 84c 起: 真正玩的时候的样子(没有说明面板; 状态面板开着)
	main = await _underling_scene(true)
	player = _game(main).player
	room = _dungeon(main).room

	# 84c. 小弟扑上来咬人物: 一只贴着人物、咬中了(人物头顶红色的伤害数字), 另外两只在半路上, 主人站在后头
	lord = _underling_lord(main, Vector2(980.0, 520.0), -1)
	for i in 3:
		lord._release(lord.skills[0])
	pack = lord.underlings_of("v_hatchling")
	_underling_hold(pack)
	await _cast_park(player, Vector2(300.0, 480.0))
	pack[0].global_position = player.global_position + Vector2(110.0, 6.0)
	pack[1].global_position = Vector2(560.0, 440.0)
	pack[2].global_position = Vector2(760.0, 540.0)
	for s in pack:
		s.facing = -1
	var hp0 := player.hp
	pack[0].start_attack(pack[0].attack)
	await _until(func() -> bool: return player.hp < hp0, 40)
	await _step(5)
	await _mouse_away()
	await _shot("84c_underling_fight")
	await _until(func() -> bool: return player.state == Entity.State.IDLE, 120)
	await _step(80)   # 伤害数字落掉

	# 84d. 到时间了: 半路上那只小弟淡出(半透明; 不算被打死——头顶不挂信息、什么都不掉), 别的照旧; 怪物数是 3
	pack[1].life = 0.05
	await _step(4)
	_hold_fading(pack[1], 0.45)
	await _shot("84d_underling_fading")
	await _drop(main)

	# 84e. 主人被打死了(尸体留着): 没写 stay 的两只跟着淡出(半透明, 不算被打死、什么都不掉), 写了 stay 的 Brood Keeper 留着; 怪物数是 1
	main = await _underling_scene(true)
	player = _game(main).player
	room = _dungeon(main).room
	await _cast_park(player, Vector2(180.0, 570.0))
	lord = _underling_lord(main, Vector2(450.0, 520.0), -1)
	lord.auto_free_on_death = false
	for i in 2:
		lord._release(lord.skills[0])
	lord._release(lord.skills[1])
	pack = lord.underlings_of("v_hatchling")
	var keeper: Underling = lord.underlings_of("v_keeper")[0]
	_underling_hold(pack)
	_underling_hold([keeper])
	lord.take_hit(player, Hitbox.new(player, lethal))
	await _step(4)
	for s in pack:
		_hold_fading(s, 0.45)
	await _step(50)   # 主人倒下(一张图的画面按物理帧走), 白光退掉
	lord.anim.pause()
	await _mouse_away()
	await _shot("84e_underling_master_dies")
	await _drop(main)

	# 84f. 两间房的地牢(右边是 Boss 房, 里面原有三只 Drone): 原来的怪都死了(尸体留着)、召小弟的主人也死了, 门还锁着——
	#      两只写了 stay 的小弟还活着, 要打死它们房间才算清
	main = await _spawn()
	Game.dev_mode = false
	var two := GameData.DungeonDef.new("capture", "Capture", 1, 2)
	two.boss = "v_drone"   # 头目 + 两只跟班: 都是这个房间自己的怪(不给经验、不掉东西)
	two.boss_minions = [GameData.SpawnDef.new(), GameData.SpawnDef.new()]
	for minion: GameData.SpawnDef in two.boss_minions:
		minion.id = "v_drone"
	await _enter_dungeon(main, two, DungeonLayout.from_cells([Vector2i.ZERO, Vector2i.RIGHT], Vector2i.ZERO, Vector2i.RIGHT))
	main.get_node("Battle").debug_draw = false
	var d := _dungeon(main)
	d.jump_to(Vector2i.RIGHT)
	room = d.room
	for m in room.monsters:
		m.auto_free_on_death = false
	_kill_all(main)   # 原来的怪死在这一帧里; 赶在房间数怪之前(下一帧)把会召的摆进去
	player = _game(main).player
	player.hp_regen = 0.0
	lord = _underling_lord(main, Vector2(700.0, 520.0), -1)
	lord.auto_free_on_death = false
	for i in 2:
		lord._release(lord.skills[1])
	var guards := lord.underlings_of("v_keeper")
	_underling_hold(guards)
	lord.take_hit(player, Hitbox.new(player, lethal))
	await _step(50)
	lord.anim.pause()
	await _mouse_away()
	await _shot("84f_underling_room_locked")
	await _drop(main)

	# 84g. 首领召出一窝(这里拿 Herder 当 Boss; 真正玩的时候的样子): 六只小弟围着它, 底下挂着 Boss 的大血条, 状态面板的怪物数是 7
	main = await _underling_scene(true)
	player = _game(main).player
	room = _dungeon(main).room
	await _cast_park(player, Vector2(900.0, 520.0))
	var boss := _spawn_monster_at(main, "v_herder", Vector2(400.0, 470.0), 5000)
	boss.rank = Monster.Rank.BOSS
	room.monsters.append(boss)
	room.pack_of.append(-1)
	boss.facing = 1
	for i in 6:
		boss._release(boss.skills[2])
	var nest := boss.underlings_of("v_hatchling")
	_underling_hold(nest)
	_hold_still(main)
	await _mouse_away()
	await _shot("84g_underling_boss")

	# 84h. 中文的近看(放大 2 倍): 鼠标停在一只小弟身上——Lv.1  幼崽
	I18n.set_locale("zh_CN")
	u = nest[0]
	Input.warp_mouse(_to_window(u.global_position + Vector2(0.0, -50.0)))
	await _step(6)
	await _shot_zoom("84h_underling_tag_zoom_zh", Rect2(190.0, 190.0, 420.0, 400.0), 2)
	await _mouse_away()
	await _drop(main)
	I18n.set_locale("en")
	TranslationServer.remove_translation(zh)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)

## 85 那一组用的表(探针, 只在内存里): 怪物表加三种——Berserker(五招各带一种触发条件: Berserk 狂暴——生命低于一半才出、给自己上增益;
## Counter Slash 反击——挨了打的一秒内才出; Sky Spear 对空——目标在空中才出; Ground Pound 追打——目标倒地才出; Void Burst 感应技能——对方放了技能的一秒内才出)、
## Shaman(两招增益段: Mending Chant 给同队回血——同队里有人缺血才出; Ward Drums 给同队上增益)和挨打的配角 Grunt。
## 真的配置里还没有带触发条件的招和增益段(只做机制), 拍完读回真的。返回给中文那一张用的翻译(探针的名字翻译表里没有, 临时挂上; 拍完摘掉)
func _trigger_tables() -> Translation:
	MonsterDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	var bite := {"active_from": 0.1, "active_to": 0.2, "box": [5, 0, 126, 71], "damage": 4, "knockback": 200}
	var pound := {"from": 0.1, "to": 0.18, "box": [5, 0, 230, 240], "damage": 40, "knockback": 300}   # 横向够到 235 + 受击圆: 反击 / 追打离人物 250 以内都够得着
	md["monsters"].append_array([
		{"id": "v_berserker", "name": "Berserker", "hp": 900, "cost": 10, "move_speed": 170, "attack_range": 150, "attack": bite.duplicate(true),
			"picture": {"image": "res://assets/monsters/sylvana/marsh_croc.png", "scale": 0.4},   # 个子矮: 头顶的飘字和标签落在面板的下面
			"skills": [
				{"name": "Berserk", "duration": 0.6, "cooldown": 12, "trigger": {"hp_below": 50}, "hits": [{"kind": "buff", "from": 0.2,
					"buff": {"name": "Berserker's Fury", "time": 10.0, "stats": {"atk": 30.0, "attack_speed": 30.0, "move_speed": 30.0}, "armor": true}}]},
				{"name": "Counter Slash", "duration": 0.4, "cooldown": 6, "range": [0, 220], "trigger": {"on_hit": 1.0}, "hits": [pound.duplicate(true)]},
				{"name": "Sky Spear", "duration": 0.4, "cooldown": 6, "range": [0, 220], "trigger": {"foe_airborne": true},
					"hits": [{"from": 0.1, "to": 0.18, "box": [5, 0, 176, 460], "damage": 50, "launch": 900.0}]},
				{"name": "Ground Pound", "duration": 0.5, "cooldown": 6, "range": [0, 220], "trigger": {"foe_down": true}, "hits": [pound.duplicate(true)]},
				{"name": "Void Burst", "duration": 0.5, "cooldown": 6, "range": [0, 900], "trigger": {"foe_cast": 1.0},
					"hits": [{"kind": "field", "from": 0.15, "reach": 260, "time": 2.0, "interval": 0.5, "radius": [260, 104], "damage": 24, "knockback": 0, "hitstop": 0.0}]},
			]},
		{"id": "v_shaman", "name": "Shaman", "hp": 600, "cost": 10, "move_speed": 150, "attack_range": 150, "attack": bite.duplicate(true),
			"picture": {"image": "res://assets/monsters/sylvana/myconid.png", "scale": 0.5},
			"skills": [
				{"name": "Mending Chant", "duration": 0.6, "cooldown": 8, "trigger": {"ally_hp_below": 90},
					"hits": [{"kind": "buff", "from": 0.2, "target": "allies", "radius": [520, 240], "heal": 20}]},
				{"name": "Ward Drums", "duration": 0.6, "cooldown": 12, "hits": [{"kind": "buff", "from": 0.2, "target": "allies", "radius": [520, 240],
					"buff": {"name": "Ward Drums", "time": 12.0, "stats": {"atk": 20.0, "def": 30.0}, "armor": true}}]},
			]},
		{"id": "v_grunt", "name": "Grunt", "hp": 200, "cost": 5, "move_speed": 150, "attack_range": 150, "attack": bite.duplicate(true),
			"picture": {"image": "res://assets/monsters/sylvana/sporeling.png", "scale": 0.5}},
	])
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair: Array in [["Berserker", "狂战士"], ["Shaman", "萨满"], ["Grunt", "小兵"], ["Berserk", "狂暴"], ["Berserker's Fury", "狂怒"], ["Counter Slash", "反击斩"],
			["Sky Spear", "穿云枪"], ["Ground Pound", "震地锤"], ["Void Burst", "虚空爆裂"], ["Mending Chant", "安抚之歌"], ["Ward Drums", "战鼓庇护"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

## 85 那一组的一个场景: 单房间、剑士(10 级, 技能栏第 1 格放了火焰斩: 85f 里人物放技能, 怪物感应它)。play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧)
func _trigger_scene(play: bool) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	var player := _game(main).player
	player.hp_regen = 0.0   # 挨了打看得出生命值少了一截
	player.level = 10
	player.skills.add_sp(50)
	player.skills.learn("flame_slash", player.level)
	player.skills.set_slot(0, "flame_slash")
	player.crit_rate = 0.0
	main.get_node("Battle").debug_draw = false
	await _step(100)   # 加 SP 的飘字落掉
	return main

## 85 那一组的怪: 摆在 local、生命是 max_hp、AI 开着, 当它是这个房间刷出来的(手摆的不登记, 状态面板的怪物数就数不到它)
func _trigger_spawn(main: Node2D, id: String, local: Vector2, max_hp: int) -> Monster:
	var m := _spawn_monster_at(main, id, local, max_hp)
	m.ai_enabled = true
	var room: Room = _dungeon(main).room
	room.monsters.append(m)
	room.pack_of.append(-1)
	return m

## 85 ~ 85i. 怪物的技能的触发条件和增益技能(任务 73)。只重拍这一组的时候在命令后面加 -- --part=triggers。每张说的是什么见文件开头。
func _capture_triggers() -> void:
	var zh := _trigger_tables()
	var main: Node2D = await _trigger_scene(false)
	var player: Player = _game(main).player
	var hp0 := 0

	# 85. 狂暴(面板开着 = 开发时的样子): Berserker 的生命掉到 50% 以下, 自己出了 Berserk——头顶飘技能名(橙色)和增益的名字(绿色),
	#      头顶的信息里挂着增益的图标(攻击 / 攻速 / 移速 +30, 这段时间霸体); 人物站在右边
	await _cast_park(player, Vector2(940.0, 585.0))
	await _mouse_away()
	var berserker := _trigger_spawn(main, "v_berserker", Vector2(420.0, 580.0), 900)
	berserker.hp = 400   # 44%: 过了 hp_below 50 那道线
	await _until(func() -> bool: return berserker.has_buff("Berserker's Fury"), 90)
	await _step(3)
	berserker.set_physics_process(false)   # 姿势和动作停在这一刻
	await _shot("85_trigger_berserk")

	# 85b. 近看(放大 2 倍): 鼠标停在 Berserker 身上——头顶的信息里挂着增益的图标, 下面写名字和还剩几秒
	Input.warp_mouse(_to_window(berserker.global_position + Vector2(0.0, -50.0)))
	await _step(6)
	await _shot_zoom("85b_trigger_berserk_zoom", Rect2(150.0, 270.0, 540.0, 350.0), 2)
	await _mouse_away()
	await _drop(main)

	# 85c 起: 真正玩的时候的样子(没有说明面板; 状态面板开着)

	# 85c. 反击: 人物一刀砍在 Berserker 身上, 它当场回一记 Counter Slash(反击不等两次出手之间的间隔: 它的普攻还在间隔里);
	#      人物挨了这一下(头顶红色的伤害数字、挨打的白光), Berserker 头顶飘技能名, 右上角挂着 1 hit
	main = await _trigger_scene(true)
	player = _game(main).player
	await _cast_park(player, Vector2(240.0, 560.0))
	player.facing = 1
	berserker = _trigger_spawn(main, "v_berserker", Vector2(480.0, 560.0), 900)   # 同一行, 隔 240: 反击的那一招够得着人物, 头顶的名字不压着伤害数字
	berserker._cooldown = 9.0
	await _step(2)
	hp0 = player.hp
	await _press("attack")
	await _until(func() -> bool: return berserker.attack_def == berserker.skills[1] and berserker.attack_time >= 0.12, 90)
	await _until(func() -> bool: return player.hp < hp0, 30)
	await _step(4)
	await _shot("85c_trigger_counter")
	await _drop(main)

	# 85d. 对空: 人物跳起来还在半空, Berserker 出 Sky Spear(判定框 460 高, 够得着空中的人)把他再往上挑——头顶飘技能名, 人物头顶红色的伤害数字
	main = await _trigger_scene(true)
	player = _game(main).player
	await _cast_park(player, Vector2(330.0, 560.0))
	player.facing = 1
	berserker = _trigger_spawn(main, "v_berserker", Vector2(470.0, 560.0), 900)
	berserker._cooldown = 9.0
	await _step(2)
	hp0 = player.hp
	await _press("jump")
	await _until(func() -> bool: return berserker.attack_def == berserker.skills[2] and player.hp < hp0, 90)
	await _step(6)
	await _shot("85d_trigger_antiair")
	await _drop(main)

	# 85e. 追打: 人物躺在地上, Berserker 接一记 Ground Pound——倒地的照样挨打, 伤害数字落在躺着的人物身上
	main = await _trigger_scene(true)
	player = _game(main).player
	await _cast_park(player, Vector2(330.0, 560.0))
	berserker = _trigger_spawn(main, "v_berserker", Vector2(470.0, 560.0), 900)
	berserker._cooldown = 9.0
	player._pending_down = 3.0
	player._enter_down(true)
	hp0 = player.hp
	await _until(func() -> bool: return berserker.attack_def == berserker.skills[3] and player.hp < hp0, 90)
	await _step(6)
	await _shot("85e_trigger_pound")
	await _drop(main)

	# 85f. 感应技能(无色那种): 人物放了火焰斩, 隔着 260 像素的 Berserker 当场出 Void Burst——人物脚边开出一块持续区域(两秒里每半秒砍一下),
	#      人物头顶红色的伤害数字; Berserker 头顶飘技能名
	main = await _trigger_scene(true)
	player = _game(main).player
	await _cast_park(player, Vector2(600.0, 560.0))
	player.facing = 1
	berserker = _trigger_spawn(main, "v_berserker", Vector2(340.0, 575.0), 900)
	berserker._cooldown = 9.0
	await _step(2)
	hp0 = player.hp
	await _press("skill_1")
	await _until(func() -> bool: return berserker.attack_def == berserker.skills[4] and player.hp < hp0, 120)
	await _step(4)
	await _shot("85f_trigger_cube_sense")
	await _drop(main)

	# 85g. 回血: 两只 Grunt 缺着血(一只剩 40%、一只剩 60%), Shaman 出 Mending Chant(触发条件: 同队里有人缺血)——范围里的同队各回 20% 的最大生命:
	#      头顶飘 +N HP; 鼠标停在左边那只身上, 头顶的信息里生命条回到六成
	main = await _trigger_scene(true)
	player = _game(main).player
	await _cast_park(player, Vector2(1100.0, 600.0))
	var shaman := _trigger_spawn(main, "v_shaman", Vector2(400.0, 585.0), 600)
	var grunts: Array[Monster] = [_trigger_spawn(main, "v_grunt", Vector2(170.0, 450.0), 200), _trigger_spawn(main, "v_grunt", Vector2(590.0, 410.0), 300)]   # 左边那只 200 血, 右边那只 300 血
	grunts[0].hp = 80
	grunts[1].hp = 180
	_underling_hold(grunts)   # 站在原地不出手(84 那一组的同一个帮手)
	await _until(func() -> bool: return grunts[1].hp == 240, 90)
	await _step(5)
	shaman.set_physics_process(false)   # 姿势和动作停在这一刻
	Input.warp_mouse(_to_window(grunts[0].global_position + Vector2(0.0, -40.0)))
	await _step(6)
	await _shot("85g_trigger_mending")
	await _drop(main)

	# 85h. 上增益: 三只都满血, Shaman 出 Ward Drums——它和范围里的两只 Grunt 头顶都飘增益的名字(绿色), 各自头顶的信息里挂着增益的图标
	#      (攻击 +20、防御 +30, 这段时间霸体; 身上挂着增益的怪, 头顶的信息不用挨打、不用鼠标停着也显示)
	main = await _trigger_scene(true)
	player = _game(main).player
	await _cast_park(player, Vector2(1100.0, 600.0))
	shaman = _trigger_spawn(main, "v_shaman", Vector2(400.0, 585.0), 600)
	grunts = [_trigger_spawn(main, "v_grunt", Vector2(170.0, 450.0), 200), _trigger_spawn(main, "v_grunt", Vector2(590.0, 410.0), 300)]
	_underling_hold(grunts)
	await _until(func() -> bool: return grunts[1].has_buff("Ward Drums"), 90)
	await _step(8)
	shaman.set_physics_process(false)
	await _mouse_away()
	await _shot("85h_trigger_ward")

	# 85i. 中文的近看(放大 2 倍; 飘字落掉之后): 鼠标停在左边那只 Grunt 身上——头顶挂着增益的图标, 下面写 战鼓庇护 和还剩几秒
	await _step(60)
	I18n.set_locale("zh_CN")
	Input.warp_mouse(_to_window(grunts[0].global_position + Vector2(0.0, -50.0)))
	await _step(6)
	await _shot_zoom("85i_trigger_tag_zoom_zh", Rect2(0.0, 170.0, 300.0, 340.0), 2)
	await _mouse_away()
	await _drop(main)
	I18n.set_locale("en")
	TranslationServer.remove_translation(zh)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)

## 86 那一组用的表(探针, 只在内存里; 在真的那一份上加七种, 拍完读回真的): 都拿一张图的怪物当画面, 走位的规矩用真表顶层的 ai 块
## (排离人物的行 56、上下各两排、包抄开着、远程怪斜着退)——近身的四种(Grunt 孢子小妖: 第一个到的, 贴着人物的行; Stalker 花灵刺客、Hawk 风鹰、Wisp 花粉精:
## 后来的, 各站一个站位; 另有 Toad 沼泽蟾蜍, 和小兵一样是近身的)、远程的 Archer(毒粉蝶: keep_distance 300, 只有飞行物 Bolt)、招窄的 Fencer(沼泽蟾蜍: 普攻在地上的范围纵深只有 +-8, 站在排上够不着,
## 出得了手才凑回人物的行上)。真的怪物表里没有专门为走位写的怪(站位是所有怪共用的规矩)。
## 返回给中文那几张用的翻译(探针的名字翻译表里没有, 临时挂上; 拍完摘掉)
func _ai_tables() -> Translation:
	MonsterDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	var slash := {"active_from": 0.15, "active_to": 0.25, "box": [0, 0, 160, 80], "damage": 4, "knockback": 0}
	var pic := func(name: String, extra := {}) -> Dictionary:
		var d := {"image": "res://assets/monsters/sylvana/%s.png" % name, "scale": 0.5}
		d.merge(extra)
		return d
	var melee := func(id: String, name: String, picture: Dictionary) -> Dictionary:
		return {"id": id, "name": name, "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 220, "attack": slash.duplicate(true), "picture": picture}
	md["monsters"].append_array([
		melee.call("v_grunt", "Grunt", pic.call("sporeling")),
		melee.call("v_stalker", "Stalker", pic.call("petal_assassin")),
		melee.call("v_hawk", "Hawk", pic.call("wind_hawk", {"motion": "fly", "lift": 130})),
		melee.call("v_wisp", "Wisp", pic.call("pollen_wisp", {"motion": "fly", "lift": 110})),
		melee.call("v_toad", "Toad", pic.call("marsh_toad")),
		{"id": "v_archer", "name": "Archer", "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 300, "keep_distance": 300, "picture": pic.call("spore_moth", {"motion": "fly", "lift": 110}),
			"skills": [{"name": "Bolt", "cooldown": 5, "range": [0, 900], "weight": 5, "hits": [{"kind": "shot", "from": 0.1, "speed": 600, "range": 900, "box": [0, 0, 50, 60], "damage": 3}]}]},
		{"id": "v_fencer", "name": "Fencer", "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 220, "picture": pic.call("marsh_toad"),
			"attack": {"active_from": 0.15, "active_to": 0.25, "box": [0, 0, 160, 80], "area": {"rect": [0, -4, 160, 8]}, "damage": 4, "knockback": 0}}])
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair in [["Stalker", "潜行者"], ["Grunt", "小兵"], ["Archer", "射手"], ["Fencer", "剑客"], ["Hawk", "风鹰"], ["Wisp", "花粉精"], ["Toad", "沼泽蟾蜍"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

## 86 那一组的一个场景: 单房间、剑士站在 AI_P(偏左、场地纵深的正中——右边留出两个站位的宽度还躲得开右上角的状态面板)。
## play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧); debug = 开着调试绘制(受击圆 / 判定在地上的范围 / 站位的蓝线和蓝圆),
## 开着调试绘制的几张三块面板都收起来(个头大的怪站在上面那一排, 头都藏在面板后面)
const AI_P := Vector2(380.0, 464.0)
func _ai_scene(play: bool, debug: bool) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	var player := _game(main).player
	await _cast_park(player, AI_P)
	player.hp_regen = 0.0
	main.get_node("Battle").debug_draw = debug
	if debug:
		main.get_node("HUD").set_panels_hidden(true)
	return main

## 86 那一组的怪: 摆在 local, AI 开着, 两次出手的间隔和技能的冷却先拉满(这一组拍的是走位; 要它出手的自己把冷却归零);
## 当它是这个房间刷出来的(状态面板的怪物数数得到它)
func _ai_spawn(main: Node2D, id: String, local: Vector2) -> Monster:
	var m := _spawn_monster_at(main, id, local, 300)
	m.ai_enabled = true
	m._cooldown = 99.0
	for i in m._skill_cooldowns.size():
		m._skill_cooldowns[i] = 99.0
	var room: Room = _dungeon(main).room
	room.monsters.append(m)
	room.pack_of.append(-1)
	return m

## 等这一只站定(速度是零; 最多 max_frames 帧), 返回有没有等到。放下去的头两帧它可能还没动, 先走两帧再等
func _ai_settled(m: Monster, max_frames := 320) -> bool:
	await _step(2)
	return await _until(func() -> bool: return m.velocity == Vector2.ZERO, max_frames)

## 把人物摆到 at 站着(每帧都摆: 人物"追着"怪走)
func _ai_park(player: Player, at: Vector2) -> void:
	player.global_position = at
	player.knockback = Vector2.ZERO
	player.velocity = Vector2.ZERO
	player._enter_state(Entity.State.IDLE)

## 86 那一组的阵形: 五只近身怪都从右边一只一只地来(等上一只站定了再放), 站定之后各自把名字叫出来——第一只贴着人物的行,
## 后来的两侧均衡: 左上(花灵刺客)/ 右上(沼泽蟾蜍)/ 左下(花粉精), 最后一只去右边第二排的上面(风鹰)。
## 头一排的上下两个挑离自己近的(按放进来的纵深), 所以花灵刺客放在人物行的上面一点: 个子小的花粉精排在前面这一排才不被它挡着; 会飞的风鹰排在后排也不挡着前排
func _ai_formation(main: Node2D) -> Array[Monster]:
	var pack: Array[Monster] = []
	var ids := ["v_grunt", "v_stalker", "v_toad", "v_wisp", "v_hawk"]
	var spots := [Vector2(360.0, 100.0), Vector2(410.0, -16.0), Vector2(360.0, -16.0), Vector2(420.0, -16.0), Vector2(480.0, -16.0)]
	for i in ids.size():
		var m := _ai_spawn(main, ids[i], AI_P + (spots[i] as Vector2))
		pack.append(m)
		await _ai_settled(m)
	for m in pack:
		m.tag.poke()   # 普通怪的名字平时不显示(打了才出来几秒): 这里都叫出来
	await _step(1)
	return pack

## 86 ~ 86k. 怪物的走位 / 站位(任务 74)。只重拍这一组的时候在命令后面加 -- --part=ai(这一组和 monsters 一样用真的刷怪表: 86k 拍的是游戏自己刷出来的怪)。每张说的是什么见文件开头。
func _capture_ai() -> void:
	var zh := _ai_tables()
	var p := AI_P
	# 鼠标挪到屏幕最底下(生命值 / 法力值条那一带, 没有怪): 鼠标停在怪的包围盒(放宽 22)里它的名字就冒出来——窗口正中(640, 360)正好在 86e 那只小兵的边上,
	# 引擎还没收到过鼠标事件之前算不算悬停看运气(同一棵树两遍拍得不一样)
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)

	# 86. 站位(调试绘制开着、三块面板收起来): 五只近身怪都从右边来——第一只贴着人物的行(它的招够得着就不再往前凑, 停在人物的行下面 60 多),
	#      后来的两侧均衡: 左上 / 右上 / 左下, 最后一只去右边第二排的上面(这一侧头一排的下面那个离贴着人物行的那只只有几像素, 算挤; 远一排的上 / 下两个里挑离它远的);
	#      偏掉的站位离人物的行各 56 / 112, 横向站在自己攻击距离的 7 成半 = 165; 每个站位点上有一个蓝圆(都站在点上), 白色的圆是受击圆
	var main: Node2D = await _ai_scene(false, true)
	var player: Player = _game(main).player
	await _ai_formation(main)
	await _shot("86_ai_posts")

	# 86b. 近看(放大 2 倍): 人物和左边那一侧的两个站位——人物的行上面 56 一个(花灵刺客)、下面 56 一个(花粉精); 蓝圆是站位点, 白圆是受击圆, 青框是包围盒
	await _shot_zoom("86b_ai_posts_zoom", Rect2(100.0, 150.0, 440.0, 450.0), 2)
	await _drop(main)

	# 86c. 真正玩的时候的样子(没有说明面板、不开调试绘制; 状态面板开着): 同样五只站定——背后(左边)两只、右边三只, 没有两只站在同一行上
	main = await _ai_scene(true, false)
	player = _game(main).player
	await _ai_formation(main)
	await _shot("86c_ai_posts_play")

	# 86d. 中文的它
	I18n.set_locale("zh_CN")
	await _step(6)
	await _shot("86d_ai_posts_play_zh")
	I18n.set_locale("en")
	await _drop(main)

	# 86e. 绕后的路上(调试绘制开着): 第一只贴着人物的行站着; 第二只(花粉精, 个子小, 不挡着人物)从右边来, 先换到人物行下面 56 的那一排(横向一步不动),
	#      再沿着这一排往左、从人物身边绕过去。拍的是它走到人物正下方的那一刻(蓝线连到左边那个还没到的站位点)
	main = await _ai_scene(false, true)
	player = _game(main).player
	var first := _ai_spawn(main, "v_grunt", p + Vector2(360.0, 100.0))
	await _ai_settled(first)
	var flanker := _ai_spawn(main, "v_wisp", p + Vector2(410.0, 16.0))
	await _until(func() -> bool: return absf(flanker.global_position.x - p.x) <= 4.01, 320)
	flanker.set_physics_process(false)   # 姿势和动作停在这一刻
	flanker.tag.poke()
	await _step(1)
	await _shot("86e_ai_flank_way")
	await _drop(main)

	# 86f. 远程怪斜着退(调试绘制开着): Archer(毒粉蝶)本来和人物同一行、离人物 300; 人物贴到 100 以内、只在横向上追(一直在原来那一行)——
	#      它横向 + 纵深一起让(往下面让: 下面的纵深空得多), 让到自己的飞行物只差一点够不着人物为止(离人物的行 65), 之后只横向退。拍的是退开 26 帧的时候
	main = await _ai_scene(false, true)
	player = _game(main).player
	var archer := _ai_spawn(main, "v_archer", p + Vector2(300.0, 0.0))
	await _ai_settled(archer)
	for i in 26:
		_ai_park(player, Vector2(archer.global_position.x - 100.0, p.y))
		await _step(1)
	archer.tag.poke()
	await _step(1)
	await _shot("86f_ai_ranger_retreat")
	await _drop(main)

	# 86g. 被逼到角上: 人物一路贴着它追(横向和纵深都跟), 它斜着退到地面的下沿, 贴着下沿只横向退, 到了右下角被墙挡住就顺着墙往上让——
	#      人物跟着走到角上那一行就停住不再跟纵深(每帧都摆在它的行上就看不出它往上让了), 拍的是它贴着右墙让出小半格的时候
	main = await _ai_scene(false, true)
	player = _game(main).player
	archer = _ai_spawn(main, "v_archer", p + Vector2(300.0, 0.0))
	await _ai_settled(archer)
	var corner_y := 0.0   # 人物把它逼到角上的那一行
	var climbing := false
	for i in 600:
		_ai_park(player, Vector2(archer.global_position.x - 100.0, corner_y) if climbing else archer.global_position + Vector2(-100.0, 0.0))
		await _step(1)
		if not climbing:
			if archer._cornered and archer.velocity.y < -1.0:
				climbing = true
				corner_y = player.global_position.y
		elif archer.global_position.y < corner_y - 56.0 or archer.velocity.y > -1.0:
			break
	if not climbing:
		print("86g: 没等到贴着右墙往上让 ", archer.global_position, " ", archer.velocity)
	archer.tag.poke()
	archer.set_physics_process(false)   # 姿势和动作停在这一刻
	await _step(1)
	await _shot("86g_ai_ranger_corner")
	await _drop(main)

	# 86h. 招窄的(Fencer 沼泽蟾蜍: 普攻在地上的范围纵深只有 +-8): 和上面一样从右边来, 绕到左边、站到人物行下面 56 的那一排上——够不着人物, 出不了手,
	#      就站在排上等(两次出手的间隔没到)。近看(放大 2 倍): 蓝圆是它的站位点(它站在上面)
	main = await _ai_scene(false, true)
	player = _game(main).player
	first = _ai_spawn(main, "v_grunt", p + Vector2(360.0, 100.0))
	await _ai_settled(first)
	var fencer := _ai_spawn(main, "v_fencer", p + Vector2(410.0, 16.0))
	var fencer_settled := await _ai_settled(fencer)
	var fencer_post := fencer._post
	fencer.tag.poke()
	await _step(1)
	await _shot_zoom("86h_ai_narrow_wait", Rect2(100.0, 150.0, 440.0, 450.0), 2)
	if not fencer_settled or fencer_post != 3:
		print("86h: 站位 ", fencer_post, " 站定 ", fencer_settled)

	# 86i. 间隔到了: 它离开站位朝人物的行凑过去(只走纵深, 横向一步不动)。拍的是凑到一半
	fencer._cooldown = 0.0
	var closing := await _until(func() -> bool: return absf(fencer.global_position.y - (p.y + 36.0)) <= 4.5, 40)
	if not closing:
		print("86i: 没等到它凑回来 ", fencer.global_position)
	fencer.set_physics_process(false)
	await _step(1)
	await _shot_zoom("86i_ai_narrow_close", Rect2(100.0, 150.0, 440.0, 450.0), 2)

	# 86j. 凑到够得着(离人物的行 36)就出手: 橙色的轮廓是它这一招在地上的范围(薄薄一条), 碰到人物的受击圆(白)
	fencer.set_physics_process(true)
	var struck := await _until(func() -> bool: return fencer.state == Entity.State.ATTACK and fencer.attack_time >= 0.15, 60)
	if not struck:
		print("86j: 没等到它出手 ", fencer.global_position, " ", fencer.state)
	await _step(3)
	await _shot_zoom("86j_ai_narrow_strike", Rect2(100.0, 150.0, 440.0, 450.0), 2)
	await _drop(main)

	# 86k. 真的刷怪表: 孢子温室的第一个普通房间里游戏自己刷出来的怪, 人物站到这块场地的正中——它们各站各的站位围着人物(只走位不出手); 站位只有 9 个(人物的行 + 8 个偏掉的),
	#      这个房间刷到 12 只, 多出来的照老规矩贴着人物的行; 真正玩的时候的样子。坐标是这块场地的(房间按格子摆在世界里, 不能直接当屏幕坐标用: 加上房间的位置)
	TranslationServer.remove_translation(zh)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_real_spawns()
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	var trail := WorldDB.dungeon("forest_trail")
	main = await _spawn()
	var d := await _enter_dungeon(main, trail, _layout(trail))
	main.get_node("HUD").hide_banner()
	d.jump_to(_monster_room(d))
	# 地上的可破坏物先清掉(这一组拍的是走位): 挨着人物的那一个会挡住没占到站位、照老规矩直着朝人物走的怪——撞上去"卡住就绕一下"往哪边绕是随机的, 这一帧就定不下来。
	# 怪也先定住, 等可破坏物没了、人物站好了再走(不然头几帧它们朝着门口的落点走)
	for b in d.room.breakables:
		b.queue_free()
	for m in d.room.monsters:
		m.set_physics_process(false)
	Game.dev_mode = false
	main.get_node("Battle").debug_draw = false
	await _step(4)
	player = _game(main).player
	var at := d.room.global_position + Vector2(d.room.frame().size.x * 0.5, 464.0)
	await _cast_park(player, at)
	player.hp_regen = 0.0
	d.focus_on(at + Vector2(310.0, 0.0))   # 镜头对准人物右边 310: 人物落在屏幕 x = 400(再往左出了镜头的死区它又跟过来), 右边那一列站位上的怪躲得开右上角的状态面板
	for m in d.room.monsters:
		m._cooldown = 99.0
		for i in m._skill_cooldowns.size():
			m._skill_cooldowns[i] = 99.0
		m.set_physics_process(true)
	# 放开了先走一阵再等(它们刚放开的时候都还没动, 一查"都站着"当场就成立——拍到的是刷出来的原样); 之后等它们都站定(速度是零), 最多 600 帧。
	# 出了追击范围的那种不追人、在原地游走(老规矩), 不等它们
	await _step(30)
	var hunting: Array[Monster] = d.room.monsters.filter(func(m: Monster) -> bool: return absf(m.global_position.x - player.global_position.x) <= m.aggro_range)
	var all_still := await _until(func() -> bool: return hunting.all(func(m: Monster) -> bool: return m.velocity == Vector2.ZERO), 600)
	if not all_still:
		print("86k: 没都站定 ", hunting.map(func(m: Monster) -> String: return "%s %s post %d %s" % [m.def.id, m.global_position - d.room.global_position, m._post, m.velocity]))
	for m in d.room.monsters:
		m.tag.poke()   # 普通怪的名字平时不显示(打了才出来几秒): 这里都叫出来
	await _step(1)
	await _shot("86k_ai_real_room")
	await _drop(main)
	Game.dev_mode = true
	await _step(2)

## 87 那一组的表(任务 75; 只在内存里, 拍完读回真的): 怪物表加一种不写 attack_range 的探针 Prowler(孢子小妖的画面; 按最长的一招算, 它的 attack_range 是 160 + 32 = 192)、
## 职业表加一档基础职业 Bulwark(受击圆 64; 真的职业表 10 档一档都没写)。返回给中文那几张用的翻译(拍完摘掉)
func _reach_tables() -> Translation:
	MonsterDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	JobDB.ensure_loaded()
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	md["monsters"].append({"id": "v_prowler", "name": "Prowler", "hp": 300, "cost": 10, "move_speed": 240,
		"attack": {"active_from": 0.15, "active_to": 0.25, "box": [0, 0, 160, 80], "damage": 4, "knockback": 0},
		"picture": {"image": "res://assets/monsters/sylvana/sporeling.png", "scale": 0.5}})
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var jd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JobDB.PATH))
	jd["classes"].append({"id": "v_bulwark", "name": "Bulwark", "hurt_radius": 64})
	JobDB._reset()
	JobDB._loaded = true
	JobDB._parse(jd)
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair in [["Bulwark", "壁垒"], ["Prowler", "游猎者"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

## 87 那一组的一个场景: 单房间、人物站在 REACH_P。play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧); debug = 开着调试绘制
## (受击圆是白圈、陷阱的范围是橙红色的框)
const REACH_P := Vector2(520.0, 480.0)
func _reach_scene(play: bool, debug: bool) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	var player := _game(main).player
	await _cast_park(player, REACH_P)
	player.hp_regen = 0.0
	main.get_node("Battle").debug_draw = debug
	_pin_random(7500)   # 定住随机数: 这几张两遍拍得一样
	await _step(2)
	return main

## 87 那一组的尖刺陷阱(陷阱表里带画面的那一种): 摆在人物右边, 伤人的范围的左沿离人物的脚底 off 像素(圆 32: off < 32 就压着边)
func _reach_trap(main: Node2D, off: float) -> Trap:
	return _put_trap(main, "spike_trap", REACH_P + Vector2(off + TrapDB.trap("spike_trap").size.x * 0.5, 0.0))

## 等陷阱弹着、人物挨了那一下、伤害数字冒出来(弹着的第一帧结算, 再走两帧数字最浓)
func _reach_fired(trap: Trap) -> bool:
	var fired := await _until(func() -> bool: return trap.state == Trap.State.FIRE, 260)
	await _step(3)
	return fired

## 87 ~ 87i. 纵轴判定的收尾(任务 75)。只重拍这一组的时候在命令后面加 -- --part=reach。每张说的是什么见文件开头
func _capture_reach() -> void:
	var zh := _reach_tables()
	# 鼠标挪到屏幕最底下(同 86 那一组): 鼠标停在怪的包围盒里它的名字会冒出来, 看运气
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)
	var edge := Rect2(REACH_P.x - 200.0, REACH_P.y - 150.0, 460.0, 300.0)

	# 87. 陷阱碰到受击圆就算(说明面板开着 = 开发时的样子, 调试绘制开着): 人物站在尖刺陷阱的边上, 脚底在范围的左沿外 26 像素——
	#      受击圆 32 压着边(白圈和橙红色的框交叉), 陷阱弹着的时候照样挨了一下(任务 75 之前要脚底落在范围里才算)
	var main: Node2D = await _reach_scene(false, true)
	var player: Player = _game(main).player
	var trap := _reach_trap(main, 26.0)
	if not await _reach_fired(trap):
		print("87: 没等到陷阱弹着 ", trap.state)
	await _shot("87_trap_circle")
	# 87b. 近看(放大 2 倍): 白圈(受击圆, 圆心 = 脚底)压进橙红色的框 6 像素
	await _shot_zoom("87b_trap_circle_zoom", edge, 2)
	await _drop(main)

	# 87c. 真正玩的时候的样子(没有说明面板、不开调试绘制): 人物站在铁板边上没踩进去, 尖刺弹着的时候挨了一下
	main = await _reach_scene(true, false)
	player = _game(main).player
	trap = _reach_trap(main, 26.0)
	if not await _reach_fired(trap):
		print("87c: 没等到陷阱弹着 ", trap.state)
	await _shot("87c_trap_circle_play")
	# 87d. 中文的近看(调试绘制里写着陷阱的名字)
	I18n.set_locale("zh_CN")
	main.get_node("Battle").debug_draw = true
	await _step(6)
	await _shot_zoom("87d_trap_circle_zoom_zh", edge, 2)
	I18n.set_locale("en")
	await _drop(main)

	# 87e / 87f. 职业的受击圆(调试绘制开着, 近看放大 2 倍): 同一个地方, 剑士(职业链上没写 hurt_radius: 人物表的 32)/ 探针职业 Bulwark(职业表写了 64: 圆大了一倍)
	main = await _reach_scene(false, true)
	player = _game(main).player
	await _shot_zoom("87e_job_circle_default", edge, 2)
	player.set_base_class("v_bulwark")
	await _step(2)
	await _shot_zoom("87f_job_circle_bulwark", edge, 2)

	# 87g. 圆大了, 怪隔着纵深也打得到(调试绘制开着, 近看): Prowler(不写 attack_range, 按最长的一招算)站在人物右下——横向 150、隔着人物的行 90;
	#      它的普攻纵深只有 +-32, 对着 32 的圆要凑到 64 以内才够得着; 对着 Bulwark 的 64 够到 96——当场出手, 纵深一步没挪。
	#      橙色的轮廓是它这一招在地上的范围, 碰到人物的大白圈; 伤害数字落在人物身上
	var prowler := _ai_spawn(main, "v_prowler", REACH_P + Vector2(150.0, 90.0))
	prowler._cooldown = 0.0
	var struck := await _until(func() -> bool: return prowler.state == Entity.State.ATTACK and prowler.attack_time >= 0.18, 30)
	if not struck:
		print("87g: 没等到它出手 ", prowler.global_position, " ", prowler.state, " ", prowler.attack_range)
	await _step(3)
	await _shot_zoom("87g_job_circle_hit", Rect2(REACH_P.x - 160.0, REACH_P.y - 150.0, 520.0, 360.0), 2)
	await _drop(main)

	# 87h. 真正玩的时候的样子(没有说明面板、不开调试绘制): 同样的一下
	main = await _reach_scene(true, false)
	player = _game(main).player
	player.set_base_class("v_bulwark")
	prowler = _ai_spawn(main, "v_prowler", REACH_P + Vector2(150.0, 90.0))
	prowler._cooldown = 0.0
	struck = await _until(func() -> bool: return prowler.state == Entity.State.ATTACK and prowler.attack_time >= 0.18, 30)
	if not struck:
		print("87h: 没等到它出手 ", prowler.global_position, " ", prowler.state)
	await _step(3)
	await _shot("87h_job_circle_hit_play")
	# 87i. 中文的它
	I18n.set_locale("zh_CN")
	await _step(6)
	await _shot("87i_job_circle_hit_play_zh")
	I18n.set_locale("en")
	await _drop(main)

	TranslationServer.remove_translation(zh)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	JobDB._reset()
	JobDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)

## 88 那一组的表(任务 76; 只在内存里, 拍完读回真的): 怪物表加两种探针, 都拿捕人藤的图(motion = plant, 扎在地上的样子)——
## Rooted 不走(ai.walk = false)、Creeper 会走(对照)。毒粉蝶是真的那一行(悬 110)。返回给中文那张用的翻译(拍完摘掉)
func _still_tables() -> Translation:
	MonsterDB.ensure_loaded()   # 只拍这一段的时候表还没读过: 下面换进去的探针是在真的那一份上改的
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	var vine := func(walks: bool) -> Dictionary:
		var row := {"id": "v_creeper" if walks else "v_rooted", "name": "Creeper" if walks else "Rooted", "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 200,
			"picture": {"image": "res://assets/monsters/sylvana/snare_vine.png", "scale": 0.5, "motion": "plant"},
			"attack": {"active_from": 0.2, "active_to": 0.3, "duration": 0.6, "box": [0, 0, 160, 120], "damage": 4, "knockback": 0}}
		if not walks:
			row["ai"] = {"walk": false}
		return row
	md["monsters"].append_array([vine.call(false), vine.call(true)])
	MonsterDB._reset()
	MonsterDB._parse(md)
	MonsterDB._loaded = true
	var zh := Translation.new()
	zh.locale = "zh_CN"
	for pair in [["Rooted", "不走的"], ["Creeper", "会走的"]]:
		zh.add_message(pair[0], pair[1])
	TranslationServer.add_translation(zh)
	return zh

## 88 那一组的一个场景: 单房间、人物站在 STILL_P(场地纵深的正中、横向偏左: 右边留出一只怪; 真正玩的时候右上角的状态面板从 x = 667 起,
## 怪和它头顶的信息要躲开它)。
## play = 真正玩的时候的样子(没有说明面板; 右上角的状态面板照旧); debug = 开着调试绘制(受击框是黄绿色的框、受击圆是白圈), 三块面板收起来
## (悬空的怪受击框的顶在离地 245, 站在纵深的正中就探进左边的说明面板和右上角的状态面板后面, 同 86 那一组)
const STILL_P := Vector2(260.0, 480.0)
func _still_scene(play: bool, debug: bool) -> Node2D:
	Game.dev_mode = not play
	var main := await _spawn_single()
	var player := _game(main).player
	await _cast_park(player, STILL_P)
	player.facing = 1
	player.hp_regen = 0.0
	main.get_node("Battle").debug_draw = debug
	if debug:
		main.get_node("HUD").set_panels_hidden(true)
	_pin_random(760176)   # 定住随机数: 这几张几遍拍得一样
	await _step(2)
	return main

## 88 那一组打的两下(直接 take_hit): 不挑飞、躺 4 秒的打倒 / 挑到半空(落地躺 0.8 秒)
func _still_knock(launch: float) -> AttackDef:
	return AttackDef.make({"damage": 3, "launch": launch, "down": 0.8 if launch > 0.0 else 4.0, "stun": 0.2, "knockback": 0.0, "hitstop": 0.0})

## 88 那一组扫脚边的那一招(人物直接 start_attack): 0 ~ 60 高, 悬着的怪够不着、躺在地上的够得着
func _still_sweep() -> AttackDef:
	return AttackDef.make({"box": Rect2(0.0, 0.0, 340.0, 60.0), "active_from": 0.05, "active_to": 0.15, "duration": 0.3, "damage": 7, "knockback": 0.0, "launch": 0.0, "down": 0.0, "hitstop": 0.0, "stun": 0.0})

## 88 ~ 88i. 一张图的怪物的两条规则(任务 76): 悬空的怪被打倒 / 死了掉到地上、不走的怪。只重拍这一组的时候在命令后面加 -- --part=still。每张说的是什么见文件开头
func _capture_still() -> void:
	var zh := _still_tables()
	# 鼠标挪到屏幕最底下(同 86 / 87 那两组): 鼠标停在怪的包围盒里它的名字会冒出来, 看运气
	Input.warp_mouse(_to_window(Vector2(640.0, 700.0)))
	await _step(4)
	var near := Rect2(STILL_P.x - 10.0, STILL_P.y - 300.0, 420.0, 340.0)   # 近看的那一块: 人物右边那只怪 + 它脚下的地

	# 88. 毒粉蝶悬在半空(调试绘制开着, 三块面板收起来): 黄绿色的框 = 受击框, 悬在离地 110 ~ 245; 白圈(受击圆)/ 影子在脚底
	var main: Node2D = await _still_scene(false, true)
	var player: Player = _game(main).player
	var moth := _spawn_monster_at(main, "spore_moth", STILL_P + Vector2(200.0, 0.0), 500)
	await _step(3)
	await _shot("88_flyer_hovering")
	# 88b. 打倒了(不挑飞), 掉到一半(近看放大 2 倍): 姿势转到一半、画面离地还有一截; 受击框已经从地面盖到悬空时的上沿
	moth.take_hit(player, Hitbox.new(player, _still_knock(0.0)))
	await _step(10)
	await _shot_zoom("88b_flyer_dropping_zoom", near, 2)
	# 88c. 躺在地上(近看放大 2 倍): 画面躺在地面上(底角不沉到地面以下), 受击框从地面到 245——悬着时够得着它的照旧, 只扫脚边的矮招也够得着了
	await _step(32)
	await _shot_zoom("88c_flyer_down_zoom", near, 2)
	await _drop(main)

	# 88d. 真正玩的时候的样子(没有说明面板、不开调试绘制): 躺在地上的毒粉蝶挨了人物扫脚边的一下(悬着的时候这一下从它底下过去)
	main = await _still_scene(true, false)
	player = _game(main).player
	moth = _spawn_monster_at(main, "spore_moth", STILL_P + Vector2(200.0, 0.0), 500)
	await _step(3)
	moth.take_hit(player, Hitbox.new(player, _still_knock(0.0)))
	await _step(42)
	var hits: Array = []
	main.get_node("Battle").hit_landed.connect(func(_a: Entity, t: Entity, _h: Hitbox, _n: int) -> void: hits.append(t))
	player.start_attack(_still_sweep())
	await _until(func() -> bool: return hits.size() > 0, 30)
	await _step(3)
	await _shot("88d_flyer_down_sweep_play")
	await _drop(main)

	# 88e. 被挑飞(调试绘制开着, 三块面板收起来): 在半空翻滚着的时候就不悬了——挑上去 24 帧(还在半空), 画面离脚底的高度就是身子被挑起来的高度,
	#      受击框贴着画面; 白圈 / 影子照旧在脚底
	main = await _still_scene(false, true)
	player = _game(main).player
	moth = _spawn_monster_at(main, "spore_moth", STILL_P + Vector2(200.0, 0.0), 500)
	await _step(3)
	moth.take_hit(player, Hitbox.new(player, _still_knock(1646.0)))
	await _step(24)
	await _shot("88e_flyer_thrown")
	await _drop(main)

	# 88f. 死了也掉在地上(真正玩的时候的样子, 近看放大 2 倍): 死亡动作走完了, 画面躺在地上(它掉的金币在旁边); 人物先站到场地最左边
	main = await _still_scene(true, false)
	player = _game(main).player
	moth = _spawn_monster_at(main, "spore_moth", STILL_P + Vector2(200.0, 0.0), 500)
	await _cast_park(player, Vector2(130.0, 480.0))   # 人物站远一点: 它掉的金币不在脚边, 头顶不冒 X 的键帽
	moth.die()
	await _step(40)
	await _shot_zoom("88f_flyer_dead_play_zoom", near, 2)
	await _drop(main)

	# 88g. 不走的怪(调试绘制开着, 三块面板收起来): 右下那只(Rooted, 探针)站在刷出来的地方不动、朝着人物, 没有站位的蓝圆;
	#      会走的同一张图(Creeper)从右上过来, 贴着人物的行站定
	main = await _still_scene(false, true)
	player = _game(main).player
	player.max_hp = 5000
	player.hp = 5000
	var rooted := _ai_spawn(main, "v_rooted", STILL_P + Vector2(300.0, 60.0))
	var creeper := _ai_spawn(main, "v_creeper", STILL_P + Vector2(300.0, -110.0))
	await _ai_settled(creeper)
	await _step(3)
	await _shot("88g_rooted_plant")
	await _drop(main)

	# 88h. 真正玩的时候的样子: 人物站进它的招够得着的地方(它的左上: 横向 150、纵深 60), 它站在原地抽过来
	main = await _still_scene(true, false)
	player = _game(main).player
	player.max_hp = 5000
	player.hp = 5000
	rooted = _ai_spawn(main, "v_rooted", STILL_P + Vector2(300.0, 60.0))
	await _step(2)
	_ai_park(player, STILL_P + Vector2(150.0, 0.0))
	rooted._cooldown = 0.0
	var lashing := await _until(func() -> bool: return rooted.state == Entity.State.ATTACK and rooted.attack_time >= 0.4, 30)
	if not lashing:
		print("88h: 没等到它出手 ", rooted.global_position, " ", rooted.state)
	await _step(3)
	await _shot("88h_rooted_plant_play")
	# 88i. 中文的它
	I18n.set_locale("zh_CN")
	await _step(6)
	await _shot("88i_rooted_plant_play_zh")
	I18n.set_locale("en")
	await _drop(main)

	TranslationServer.remove_translation(zh)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	Game.dev_mode = true
	await _step(2)

func _capture_town() -> void:
	if _look_source().is_empty():
		return
	Game.dev_mode = false
	var main: Node2D = await _spawn()
	var game := _game(main)
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 40.0)))
	var town := game.place as PlaceMap
	var hud: CanvasLayer = main.get_node("HUD")
	hud.set_panels_hidden(true)
	var shots := [
		[Vector2i(0, 0), "73_town_art_market_square"], [Vector2i(-1, 0), "73b_town_art_west_lane"], [Vector2i(1, 0), "73c_town_art_east_gate"],
		[Vector2i(0, -1), "73d_town_art_north_quarter"], [Vector2i(0, 1), "73e_town_art_south_street"],
		[Vector2i(-1, -1), "73f_town_art_frost_gate"], [Vector2i(1, -1), "73g_town_art_sky_gate"],
		[Vector2i(-1, 1), "73h_town_art_ember_gate"], [Vector2i(1, 1), "73i_town_art_barren_gate"]]
	for s: Array in shots:
		town.jump_to(s[0])
		await _step(170)   # 等地名横幅淡掉
		_wear_look(game.player)
		game.player.global_position = town.current.to_global(Vector2(640.0, 560.0))
		game.player.velocity = Vector2.ZERO
		game.player.facing = 1
		await _step(4)
		_wear_look(game.player)
		await _shot(s[1])
	# 73j. 集市广场, 面板都开着(开发时的样子): 人物站在开局的落点上, 导师和守卫在两旁
	town.jump_to(Vector2i.ZERO)
	await _step(130)
	Game.dev_mode = true
	hud.set_panels_hidden(false)
	_wear_look(game.player)
	game.player.global_position = town.current.to_global(town.current.def.spawn)
	game.player.velocity = Vector2.ZERO
	game.player.facing = 1
	await _step(4)
	_wear_look(game.player)
	await _step(170)   # 等地名横幅淡掉
	await _shot("73j_town_art_market_square_hud")
	# 73k. 中文的霜门坊
	hud.set_panels_hidden(true)
	town.jump_to(Vector2i(-1, -1))
	await _step(130)
	I18n.set_locale("zh_CN")
	_wear_look(game.player)
	game.player.global_position = town.current.to_global(Vector2(640.0, 570.0))
	game.player.velocity = Vector2.ZERO
	await _step(4)
	_wear_look(game.player)
	await _step(170)
	await _shot("73k_town_art_frost_gate_zh")
	I18n.set_locale("en")
	await _step(4)
	await _drop(main)
	Game.dev_mode = true

func _ready() -> void:
	# 语言定成英文, 存档换成截图脚本自己的文件(不动玩家真正的设置); 中文的那几张在最后。
	# 游戏的存档同理: 截图里升级 / 捡东西都会存盘, 不能写进玩家真正的存档
	I18n.save_path = "user://capture_settings.cfg"
	I18n._reset()
	I18n.set_locale("en")
	SaveDB.dir = "user://capture_save"
	SaveDB.slot = "1"
	SaveDB.erase()
	# 窗口的位置也记在设置文件里(UiWindow): 同样换成截图脚本自己的, 上次拍的时候拖过的位置不带进来
	UiWindow.save_path = "user://capture_window.cfg"
	if FileAccess.file_exists(UiWindow.save_path):
		DirAccess.remove_absolute(UiWindow.save_path)
	# 设置的开关和按键(Settings)同理: 上次拍的时候改过的不带进来
	Settings.save_path = "user://capture_options.cfg"
	Settings._reset()
	if FileAccess.file_exists(Settings.save_path):
		DirAccess.remove_absolute(Settings.save_path)
	# 左上角的说明面板是开发时才有的(Game.dev_mode, 真正玩的时候没有): 截图是开发, 默认开着; 拍"真正玩的时候的样子"那几张自己关(70 那一组)
	Game.dev_mode = true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
		elif arg.begins_with("--part="):
			_part = arg.substr(7)   # 只拍某一组: quests / jobs / clear / events / resources / world / shields / heat / sigils / will / art / look / spine / combo / town / digits / panel / camera / minimap / area / monsters / sorceress / cooldown / recovery / cast / underlings / triggers / ai / reach / still
	DirAccess.make_dir_recursive_absolute(_out)
	if _part == "monsters" or _part == "ai":
		_real_spawns()   # 这两组用真的刷怪表(monsters 拍的是生成的怪物; ai 的 86k 拍的是游戏自己刷出来的怪怎么站位)
	else:
		_classic_rosters()   # 老镜头是按史莱姆 / 食人魔摆的
	if _part == "":
		_run.call_deferred()
	else:
		_run_part.call_deferred()

## 翠郁大陆的八个地牢换回任务 65 之前的刷怪表(史莱姆 / 食人魔; OLD_ROSTERS), 只在内存里。真的先记在 _saved_rosters 里(只在内存里: 进程退出就没了)
func _classic_rosters() -> void:
	WorldDB.ensure_loaded()
	if _saved_rosters.is_empty():
		for id in OLD_ROSTERS:
			var def := WorldDB.dungeon(id)
			_saved_rosters[id] = [def.monsters, def.elites, def.boss, def.boss_minions]
	for id in OLD_ROSTERS:
		var old: Array = OLD_ROSTERS[id]
		var def := WorldDB.dungeon(id)
		def.monsters = WorldDB._parse_spawns(old[0], "截图用的老阵容")
		def.elites = WorldDB._parse_spawns(old[1], "截图用的老阵容")
		def.boss = str(old[2])
		def.boss_minions = WorldDB._parse_spawns(old[3], "截图用的老阵容")

## 八个地牢读回真的刷怪表(_classic_rosters 之前记下的; 没换过就什么都不动)
func _real_spawns() -> void:
	WorldDB.ensure_loaded()
	for id in _saved_rosters:
		var def := WorldDB.dungeon(id)
		var real: Array = _saved_rosters[id]
		def.monsters = real[0]
		def.elites = real[1]
		def.boss = str(real[2])
		def.boss_minions = real[3]
	_saved_rosters.clear()

## 只拍一组(-- --part=...): 拍完退出
func _run_part() -> void:
	match _part:
		"quests":
			await _capture_quests()
		"jobs":
			await _capture_jobs()
		"clear":
			await _capture_cooldown()
		"events":
			await _capture_events()
		"resources":
			await _capture_resources()
		"world":
			await _capture_world()
		"shields":
			await _capture_shields()
		"heat":
			await _capture_heat()
		"sigils":
			await _capture_sigils()
		"will":
			await _capture_will()
		"art":
			await _capture_art()
		"look":
			await _capture_look()
		"spine":
			await _capture_spine()
		"combo":
			await _capture_combo()
		"town":
			await _capture_town()
		"digits":
			await _capture_digits()
		"panel":
			await _capture_panel()
		"camera":
			await _capture_camera()
		"minimap":
			await _capture_minimap()
		"area":
			await _capture_area()
		"monsters":
			await _capture_monsters()
		"sorceress":
			await _capture_sorceress()
		"cooldown":
			await _capture_cooldown_reduction()
		"recovery":
			await _capture_recovery()
		"cast":
			await _capture_cast()
		"underlings":
			await _capture_underlings()
		"triggers":
			await _capture_triggers()
		"ai":
			await _capture_ai()
		"reach":
			await _capture_reach()
		"still":
			await _capture_still()
		_:
			push_error("不认识的 --part=%s(现在只有 quests / jobs / clear / events / resources / world / shields / heat / sigils / will / art / look / spine / combo / town / digits / panel / camera / minimap / area / monsters / sorceress / cooldown / recovery / cast / underlings / triggers / ai / reach / still)" % _part)
	await Sound.quit(get_tree(), 0)   # 先把声音停了再退(退出时不报音频对象泄漏)

func _step(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
	await get_tree().process_frame

## 一帧一帧地走, 直到 cond 为真(最多 max_frames 帧)。返回有没有等到
func _until(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await _step(1)
	return cond.call()

func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, shot_name])
	print("saved ", shot_name)

# ---------------------------------------------------------------- 场景辅助
## 生成主场景: 开局在城镇, 等黑屏过渡结束。每次都是新人物: 先清掉上一个场景留下的存档
## (它可能记着测试地牢的通关记录, 读的时候会被当成坏数据报出来)。
## fresh = false(拍老镜头): 成就都算早就达成了(见 _attain_all); 拍任务和成就的那一组传 true, 从头开始
func _spawn(fresh: bool = false) -> Node2D:
	SaveDB.erase()
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	await get_tree().process_frame
	await _settle(main)
	if not fresh:
		_attain_all(main)
	return main

## 成就都算早就达成了(不发信号: 不飘字、称号不换、不出横幅)。老镜头里人物的等级 / 装备 / 击杀是脚本直接给的, 一换装备、一打中,
## "达到 Lv.10"这类成就就会在拍的那一刻冒出来, 横幅正好盖在画面中央(8d 的解锁飘字被它挡住); 老镜头不是拍成就的, 成就在 59 那一组里看
func _attain_all(main: Node2D) -> void:
	var quests: QuestLog = _game(main).player.quests
	for a in AchievementDB.achievements():
		if not quests.achieved.has(a.id):
			quests.achieved[a.id] = true
			quests.points += a.points

## 等黑屏过渡结束, 再多走 2 帧
func _settle(main: Node2D) -> void:
	var game := _game(main)
	for i in 300:
		if not game.transitioning:
			break
		await _step(1)
	await _step(2)

## 进入一个地牢并等过渡结束。layout = null 时按定义随机生成。
## 配置里锁着的地牢(没到等级 / 要通关的地牢还没通关, 见 Game.dungeon_unlocked)新人物进不去: 进去的那一下临时把人物的等级和通关记录
## 给够, 进去之后改回来——这里要拍的是地牢里的画面, 人物还是原来的等级(怪物头顶名字的颜色是按等级差画的)
func _enter_dungeon(main: Node2D, def: GameData.DungeonDef, layout: DungeonLayout = null) -> Dungeon:
	var game := _game(main)
	var locked := not game.dungeon_unlocked(def)
	var level := game.player.level
	var cleared := game.cleared.duplicate()
	var done: Dictionary = game.player.quests.done.duplicate()
	if locked:
		_unlock_all(main)
	await game.enter_dungeon(def, layout)
	if locked:
		game.player.level = level
		game.cleared = cleared
		game.player.quests.done = done
		game.player.quests.changed.emit()
	await _settle(main)
	return _dungeon(main)

## 让配置里的地牢现在都能进: 人物满级、每个地牢都算通关过、每个任务都算完成过(拍镜头前临时用, 见 _enter_dungeon)
func _unlock_all(main: Node2D) -> void:
	var game := _game(main)
	game.player.level = CharacterDB.max_level()
	game.cleared = {}
	for a in WorldDB.areas():
		for d in a.dungeons:
			game.cleared[d.id] = 1
	# 区域 / 地牢的条件里要完成的任务(unlock.quests)也一样
	_finish_all_quests(main)

## 配置里的任务全都算完成过(拍"全都开了"的大地图用: 区域 / 地牢的条件里可以要完成的任务, 见 world.json 的 unlock.quests)
func _finish_all_quests(main: Node2D) -> void:
	for q in QuestDB.quests():
		_game(main).player.quests.done[q.id] = 1
	_game(main).player.quests.changed.emit()

## 按地牢的定义生成布局(固定种子): 房间数 / 网格 / 精英房和奇遇房的个数都读配置
func _layout(def: GameData.DungeonDef) -> DungeonLayout:
	return DungeonLayout.generate(def.room_count, def.grid_size, SEED, def.elite_rooms, def.event_rooms)

## 从起点房沿着门走, 碰到的第一个普通房间(有怪物的)。起点房旁边可能就是奇遇房(里面没有怪), 不能直接拿隔壁
func _monster_room(d: Dungeon) -> Vector2i:
	var first := d.layout.start_cell
	var queue: Array[Vector2i] = [first]
	var seen := {first: true}
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if d.layout.room(c).kind == RoomDef.Kind.NORMAL:
			return c
		for n in d.layout.neighbors(c):
			if not seen.has(n):
				seen[n] = true
				queue.append(n)
	return first

## 单元数最多的普通房间(不是起点 / Boss / 精英 / 奇遇房): 用来拍"房间越大怪越多"。没有普通房间时返回起点房
func _crowded_room(d: Dungeon) -> Vector2i:
	var best := d.layout.start_cell
	for c in d.layout.cells:
		if d.layout.room(c).kind == RoomDef.Kind.NORMAL and (best == d.layout.start_cell or d.layout.room(c).units() > d.layout.room(best).units()):
			best = c
	return best

## 单房间布局(没有门), 用来拍碰撞规则的场景。
## 单房间里起点就是 Boss 房, 一进来就会弹出通关横幅, 这里把它收掉。
func _spawn_single() -> Node2D:
	var main := await _spawn()
	await _enter_dungeon(main, GameData.DungeonDef.new("capture", "Capture", 1, 1), DungeonLayout.from_cells([Vector2i.ZERO], Vector2i.ZERO, Vector2i.ZERO))
	main.get_node("HUD").hide_banner()
	await _step(1)
	return main

func _drop(main: Node2D) -> void:
	for action in DIR_ACTION.values():
		Input.action_release(action)
	Input.action_release("attack")
	Input.action_release("jump")
	main.queue_free()
	await get_tree().process_frame

func _game(main: Node2D) -> Game:
	return main.get_node("Game")

func _dungeon(main: Node2D) -> Dungeon:
	return _game(main).place as Dungeon

## 在当前房间里放一只怪物(AI 关闭), id 是怪物表里的 id
func _spawn_monster(main: Node2D, id: String, local: Vector2) -> Monster:
	var m: Monster = MonsterDB.spawn(id)
	m.position = (_game(main).place as Node2D).to_global(local)
	m.ai_enabled = false
	_dungeon(main).room.world.add_child(m)
	return m

## 在店员旁边按 X 开它的商店(拍商店的那几张用)。这个人物在这儿有任务上的事的话(新人物在商人那儿总是这样), 按下 X 先开出的是说话的面板:
## 点面板里的 Shop 进商店(和玩家一样); 没有就直接是商店
func _open_shop_by_talk(main: Node2D) -> void:
	var quest_ui: QuestUI = main.get_node("QuestUI")
	await _press("pick_up")
	await _step(4)
	if quest_ui.talk_open():
		await _mouse_click(quest_ui.talk_shop_button().get_global_rect().get_center())
		await _step(4)

## 按一下某个按键动作, 再走 2 帧
func _press(action: String) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	Input.parse_input_event(down)
	await _step(1)
	var up := InputEventAction.new()
	up.action = action
	Input.parse_input_event(up)
	await _step(1)

## 按一下键盘上的 code 这个键(和测试里的同名函数一样): 真的按键事件, 键码和物理键码都写上, 再走 2 帧
func _key_tap(code: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = code
	down.physical_keycode = code
	down.pressed = true
	Input.parse_input_event(down)
	await _step(1)
	var up: InputEventKey = down.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await _step(1)

## 冲刺的输入(和测试里的同名函数一样): 双击 action(两下之间松开一帧), 第二下按住不放
func _double_tap(action: String) -> void:
	Input.action_press(action)
	await _step(1)
	Input.action_release(action)
	await _step(1)
	Input.action_press(action)
	await _step(1)

## 界面坐标 -> 窗口坐标(输入事件按窗口坐标发; 窗口大小和视口不一样时会被拉伸变换)
func _to_window(pos: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * pos

## 把鼠标挪到界面坐标 pos 处
func _mouse_move(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	Input.parse_input_event(ev)
	await _step(1)

## 在界面坐标 pos 处点一下鼠标
func _mouse_click(pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	await _mouse_move(pos)
	var down := InputEventMouseButton.new()
	down.position = _to_window(pos)
	down.global_position = down.position
	down.button_index = button
	down.pressed = true
	down.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	Input.parse_input_event(down)
	await _step(1)
	var up := InputEventMouseButton.new()
	up.position = down.position
	up.global_position = down.position
	up.button_index = button
	Input.parse_input_event(up)
	await _step(1)

## 按下鼠标左键不松开(从物品栏里往外拖东西)
func _mouse_down(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(ev)
	await _step(1)

## 松开鼠标左键
func _mouse_up(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	ev.button_index = MOUSE_BUTTON_LEFT
	Input.parse_input_event(ev)
	await _step(1)

## 在界面坐标 pos 处滚一下鼠标滚轮(down = 往下)。按下、松开发一对: 只发按下的话引擎认为那个键一直按着, 后面的点击会交给滚轮时鼠标下面的那个控件
func _mouse_wheel(pos: Vector2, down := true) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = _to_window(pos)
	ev.global_position = ev.position
	ev.button_index = MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP
	ev.pressed = true
	Input.parse_input_event(ev)
	await _step(1)
	var up: InputEventMouseButton = ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await _step(1)

## 抓着窗口的标题(grab = 标题上的一个点)拖过 by 这么远。先把真实指针挪到抓取点: 合成事件按下之后, 真实指针要是在窗口外面,
## X11 会把它当前的位置当移动事件送进来(每跑一次窗口被摆在屏幕上的地方还不一样), 窗口就跟着它跑了
func _drag_window(grab: Vector2, by: Vector2) -> void:
	Input.warp_mouse(_to_window(grab))
	await _step(3)
	await _mouse_move(grab)
	await _mouse_down(grab)
	await _mouse_move(grab + by)
	await _mouse_up(grab + by)

## 某个街区里 label 这个 NPC(摆设)
func _npc_of(place: Place, label: String) -> Prop:
	for node in place.world.get_children():
		var npc := node as Prop
		if npc != null and npc.kind == Prop.Kind.NPC and npc.label == label:
			return npc
	return null

## 用滚轮把商店货单的第 i 行滚进可见范围(已经在里面就不动)
func _scroll_shop_row(shop_ui: ShopUI, i: int) -> void:
	var list := shop_ui._scroll.get_global_rect()
	for n in 12:
		if list.encloses(shop_ui.row(i).get_global_rect()):
			break
		await _mouse_wheel(list.get_center(), shop_ui.row(i).get_global_rect().position.y >= list.position.y)

## 当前房间的 World 里地上的金币堆
func _piles(main: Node2D) -> Array[GroundGold]:
	var result: Array[GroundGold] = []
	for node in _dungeon(main).room.world.get_children():
		if node is GroundGold:
			result.append(node)
	return result

func _kill_all(main: Node2D) -> void:
	if _lethal == null:
		_lethal = AttackDef.make({"damage": 9999, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})
	var player: Player = _game(main).player
	for m in _dungeon(main).room.monsters:
		if is_instance_valid(m) and not m.is_dead():
			m.take_hit(player, Hitbox.new(player, _lethal))

## 在当前房间里放一个可破坏物(和房间摆的一样: 等级 / 难度 / 场地都套上), 落脚点给的是房间内坐标
func _put_breakable(main: Node2D, id: String, local: Vector2) -> Breakable:
	var room: Room = _dungeon(main).room
	var b: Breakable = BreakableDB.spawn(id)
	b.position = local - b.size * 0.5
	b.arena = room.arena
	b.level = room.level
	b.difficulty = room.difficulty
	room.world.add_child(b)
	return b

## 在当前房间里摆一个陷阱: 伤人范围的中心摆在 local(这个房间的位置)上。id 是陷阱表里的
func _put_trap(main: Node2D, id: String, local: Vector2) -> Trap:
	var t: Trap = TrapDB.spawn(id)
	var room: Room = _dungeon(main).room
	t.position = local + Vector2(0.0, -t.def.size.y * 0.5)   # 陷阱的原点 = 范围的后沿中点(见 Trap)
	t.arena = room.arena
	t.level = room.level
	t.difficulty = room.difficulty
	room.world.add_child(t)
	return t

## 关掉当前房间里所有怪物的 AI
func _pacify(main: Node2D) -> void:
	for m in _dungeon(main).room.monsters:
		m.ai_enabled = false

## 当前房间里的怪待机的动画停在第一帧(动画按真实时间走, 不停住两遍拍出来不一样)。要先用 _pacify 关掉 AI: 它们一换状态动画就重新播了
func _hold_still(main: Node2D) -> void:
	for m in _dungeon(main).room.monsters:
		if m.anim.is_picture():
			# 一张图的画面(PictureAnim, 任务 65): 姿势是按动作的进度算的——从这个动作的开头播起、马上停住, 两遍拍出来一样
			m.anim.play(m.anim.animation, true)
			m.anim.pause()
			continue
		var anim: AnimatedSprite2D = m.anim.sprite
		anim.pause()
		anim.frame = 0

## 当前房间的 World 里地上的物品
func _ground(main: Node2D) -> Array[GroundItem]:
	var result: Array[GroundItem] = []
	for node in _dungeon(main).room.world.get_children():
		if node is GroundItem:
			result.append(node)
	return result

## 把当前房间地上已经落地的东西挨个捡起来(结算画面的战利品 / 金币那一行里要有数): 走到每一件旁边按 X; 金币堆走过去就自动捡
func _pick_up_loot(main: Node2D) -> void:
	var player: Player = _game(main).player
	for pile in _piles(main):
		if not is_instance_valid(pile) or not pile.settled:
			continue
		player.global_position = pile.landing_point()
		player.velocity = Vector2.ZERO
		_dungeon(main).focus_on(player.global_position)   # 镜头跟过来(同 _move_to)
		await _step(2)
	for item in _ground(main):
		if not is_instance_valid(item) or not item.settled:
			continue
		player.global_position = item.landing_point() + Vector2(-30.0, 0.0)
		player.velocity = Vector2.ZERO
		_dungeon(main).focus_on(player.global_position)   # 镜头跟过来(同 _move_to)
		await _step(2)
		await _press("pick_up")
	await _step(2)

## 把人物直接挪到房间里的 at, 镜头跟着对过去(截图脚本自己挪人物的地方用)。任务 61 起人物被挪到近处的时候镜头只挪到把他框回死区的边上
## (Dungeon.follow_target), 不一定对着他——这些镜头原来都是按"镜头对着人物"拍的。一屏大的房间 / 城镇的街区里镜头固定在正中, 调不调一样
func _move_to(d: Dungeon, at: Vector2) -> void:
	d.player.global_position = at
	d.focus_on(at)

## 按文字找一个按钮
func _find_button(node: Node, text: String) -> Button:
	if node is Button and node.text == text:
		return node
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null

## 学 n 级技能(截图里把等级和 SP 调高之后用)
func _learn(player: Player, id: String, n: int) -> void:
	for i in n:
		player.skills.learn(id, player.level)

## 一份"玩了一会儿"的存档(SaveDB 的格式): 7 级、学了几个技能、带了一套装备, 通关过两个地牢。选人界面的截图用
func _capture_save() -> Dictionary:
	var ranks := {"basic_mastery": 3, "rising_slash": 4, "war_cry": 2, "triple_slash": 1}
	var spent := 0
	for id in ranks:
		spent += SkillDB.sp_spent(SkillDB.skill(id), int(ranks[id]))
	return {
		"version": 1, "created": 1761300000, "saved": 1761900000,
		"player": {
			"level": 7, "exp": 96,
			"skills": {"sp": spent + 150, "ranks": ranks, "hotbar": ["rising_slash", "war_cry", "triple_slash", "", "", ""]},
			"inventory": {
				"gold": 2470,
				"bag": {
					"equipment": [{"id": "iron_sword"}, {"id": "hunter_vest"}, {"id": "swift_boots"}, {"id": "falcon_ring"}, {"id": "scout_badge"}],
					"consumable": [{"id": "potion_hp_small", "count": 5}, {"id": "potion_hp_large", "count": 2}],
					"material": [{"id": "slime_jelly", "count": 12}, {"id": "ogre_tusk", "count": 3}],
				},
				"equipped": {"weapon": {"id": "knight_blade", "count": 1}, "top": {"id": "chain_mail", "count": 1}, "bottom": {"id": "cloth_trousers", "count": 1},
					"shoulder": {"id": "stone_pauldron", "count": 1}, "belt": {"id": "cloth_belt", "count": 1}, "shoes": {"id": "leather_boots", "count": 1},
					"necklace": {"id": "amber_pendant", "count": 1}, "bracelet": {"id": "iron_bracer", "count": 1}, "ring": {"id": "copper_ring", "count": 1}},
				"quick": [{"id": "potion_hp_small", "count": 5}, {"id": "potion_hp_large", "count": 2}],
				"buyback": {},
			},
		},
		"cleared": {"forest_trail": 2, "thunder_ruins": 1},
	}

## 物品栏里放着 id 这个物品的第一个格子
func _ref_of(inv: Inventory, id: String) -> Inventory.Ref:
	for tab in inv.bag:
		for i in inv.bag[tab].size():
			var s: ItemStack = inv.bag[tab][i]
			if s != null and s.def.id == id:
				return Inventory.Ref.bag(tab, i)
	return null

## 往物品栏里放一件装备并穿上
func _wear(player: Player, id: String) -> void:
	player.inventory.add(ItemDB.item(id))
	player.inventory.equip_from(_ref_of(player.inventory, id))

## 在当前房间里放一只怪物(AI 关闭), 返回它
func _spawn_monster_at(main: Node2D, id: String, local: Vector2, max_hp := 0) -> Monster:
	var m := _spawn_monster(main, id, local)
	if max_hp > 0:
		m.max_hp = max_hp
		m.hp = max_hp
	return m

## 拍掉落用的掉落表: 每种怪物必掉几样东西(其中夹着稀有 / 史诗 / 传说), 这样每张图里地上的东西都一样;
## 可破坏物的那几张(30d ~ 30f)也用它: 木桶 / 罐子 / 木箱各有必掉的东西
func _capture_drop_tables() -> void:
	DropDB._reset()
	DropDB._parse({
		"gold": {"chance": 1.0, "amount": [3, 7], "per_level": 2, "elite": 4.0, "boss": 12.0},   # 和真正的配置一样(不写 = 不掉金币)
		"gear": {"chance": 1.0, "level_window": 2, "rarities": [{"rarity": "common", "weight": 1}]},
		"monsters": [
			{"id": "slime", "gear_chance": 0.0, "drops": [
				{"item": "slime_jelly", "chance": 1.0, "count": 2},
				{"item": "hunting_sword", "chance": 1.0},
			]},
			{"id": "ogre", "gear_chance": 0.0, "drops": [
				{"item": "ogre_tusk", "chance": 1.0},
				{"item": "sky_cloak", "chance": 1.0},
				{"item": "knight_blade", "chance": 1.0},
			]},
			{"id": "ogre_boss", "gear_chance": 0.0, "drops": [
				{"item": "ogre_tusk", "chance": 1.0, "count": 2},
				{"item": "potion_hp_large", "chance": 1.0},
				{"item": "ember_blade", "chance": 1.0},
				{"item": "moonlit_sabre", "chance": 1.0},
				{"item": "wolf_fang_dagger", "chance": 1.0},
			]},
			{"id": "pot", "gear_chance": 0.0, "drops": [{"item": "slime_jelly", "chance": 1.0}], "gold": {"chance": 1.0, "amount": [3, 7], "per_level": 2}},
			{"id": "barrel", "gear_chance": 0.0, "drops": [{"item": "iron_scrap", "chance": 1.0, "count": 2}]},
			{"id": "crate", "gear_chance": 0.0, "drops": [{"item": "potion_hp_small", "chance": 1.0}]},
		],
	})
	DropDB._loaded = true

## 城镇里通往 target_id(区域 / 地牢的 id)的那扇门所在的街区
func _district_of_gate(m: PlaceMap, target_id: String) -> Place:
	return m.place_at(m.def.place_of_portal(target_id).cell)

## 拍一个街区: 跳过去, 等街区名的横幅淡掉, 关掉调试绘制
func _shoot_district(main: Node2D, cell: Vector2i, shot_name: String) -> void:
	var town := _game(main).place as PlaceMap
	var battle: BattleSpace = main.get_node("Battle")
	town.jump_to(cell)
	await _step(130)
	battle.debug_draw = false
	await _step(2)
	await _shot(shot_name)
	battle.debug_draw = true

## 从开局的广场朝 action 方向走出屏幕边, 镜头滑到一半时截图(关掉调试绘制), 然后等滑动结束
func _slide_shot(main: Node2D, town: PlaceMap, action: String, shot_name: String) -> void:
	var battle: BattleSpace = main.get_node("Battle")
	var player := _game(main).player
	town.jump_to(Vector2i.ZERO)
	await _step(130)
	player.global_position = town.current.to_global(Vector2(1200.0 if action == "move_right" else 80.0, 450.0))
	Input.action_press(action)
	for i in 60:
		await _step(1)
		if town.transitioning:
			break
	await _step(4)
	battle.debug_draw = false
	await _shot(shot_name)
	battle.debug_draw = true
	Input.action_release(action)
	for i in 60:
		if not town.transitioning:
			break
		await _step(1)
	await _step(2)

func _run() -> void:
	var main: Node2D
	var game: Game
	var d: Dungeon
	var player: Player
	var slime: Monster
	var ogre: Monster
	var battle: BattleSpace
	var town: PlaceMap
	var skills_ui: CanvasLayer
	var character_ui: CanvasLayer
	var world_map: WorldMapUI

	# 1. 开局: 城镇的广场。左右是开放的街道(边上三个箭头), 北门是拱门, 南边下台阶; 右上角是城镇小地图(面板下面写着当前街区的名字)。
	#    鼠标先挪到地面上: 停在小地图上的话它描写着悬停的街区(见 2b)
	main = await _spawn()
	game = _game(main)
	town = game.place as PlaceMap
	battle = main.get_node("Battle")
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(20)   # 等地名的横幅显示出来
	await _shot("1_town_debug")
	# 2. 广场, 关掉调试绘制
	battle.debug_draw = false
	await _step(2)
	await _shot("2_town_square")
	# 2b. 城镇小地图: 鼠标停在西巷的方块上(描一圈白边), 面板下面换成写西巷的名字和里面有什么(通向 Sylvana 的翠门、铁匠开的铁匠铺);
	#     人物还站在广场(金色的方块)。方块里的记号: 上沿朝上的箭头 = 通向区域的门(颜色 = 那个区域在世界地图上的颜色), 下沿的金币 = 开店的 NPC;
	#     方块之间的线 = 走得通(粗的是开放的街道, 细的是门洞 / 台阶)
	var town_hud: CanvasLayer = main.get_node("HUD")
	var town_map: TownMap = town_hud.town_map()
	Input.warp_mouse(_to_window(town_map.global_position + town_map.cell_rect(Vector2i(-1, 0)).get_center()))
	await _step(4)
	await _shot("2b_town_map_hover")
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(2)
	battle.debug_draw = true
	# 3. 西巷(纵深 192): 站在通往 Sylvana 的翠门前
	var west := _district_of_gate(town, "sylvana")
	town.jump_to(west.cell)
	await _step(130)
	game.player.global_position = west.arrival_at_portal("sylvana")
	game.player.facing = -1
	battle.debug_draw = false
	await _step(4)
	await _shot("3_town_west_lane")
	battle.debug_draw = true
	# 4. 北区(纵深 256, 仅次于广场): 雷门——门牌探进左上角的说明面板, 整块往右挪到面板外面(Portal.sign_rect)
	await _shoot_district(main, town.def.place_of_portal("strum").cell, "4_town_north_quarter")
	# 5. 南街(纵深 224, 最浅的一块)
	await _shoot_district(main, Vector2i(0, 1), "5_town_south_street")
	# 6. 换街区途中(去东门, 和广场一样深): 镜头朝行进方向滑动, 两个街区各占半屏, 远山接得上
	await _slide_shot(main, town, "move_right", "6_district_slide")
	# 7. 换街区途中(去西巷, 比广场浅): 交界处两边各自落到自己的地平线
	await _slide_shot(main, town, "move_left", "7_district_slide_depth")
	await _drop(main)

	# 8. 大地图(广场里按 N): 刚开局, 什么都没通关过, 开在世界地图上。左边: 城镇在正中, 七个大陆各一块陆地(名字、等级范围、名字两边按地形画的景物), 地牢不画在这里;
	#    第一个大陆 Sylvana 选着(描金边); 没到等级的其余六个大陆蒙着一层暗色、名字和等级是灰的、等级前面一把锁。
	#    右边: 选中的大陆和它的第一个地牢, 难度只有 Normal 能选, 其余三档锁着
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	battle.debug_draw = false
	world_map = main.get_node("WorldMapUI")
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_world_map")
	await _step(6)
	await _shot("8_world_map")
	# 8b. 点了世界地图上的 Strum: 放大成它的大陆地图(底图上每个地牢一张图片, 左上角多了 World map 按钮), 选中它的第一个地牢;
	#     再点锁着的 Generator Core(大陆要 Lv.10, 它自己还要通关 Cloudpiercer): 选得中, 行和图片都是灰的带锁,
	#     难度块全锁着, Enter 是灰的, 面板下面红字写着各差什么; 鼠标停在 Skyvault Gallery 的图片上(白框)
	await _mouse_click(world_map.area_center(WorldDB.area("strum")))
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("sealed_hall")))
	await _mouse_move(world_map.marker_center(WorldDB.dungeon("tower_summit")))
	await _step(2)
	await _shot("8b_world_map_locked")
	# 8c. 中文的同一张
	I18n.set_locale("zh_CN")
	await _step(4)
	await _shot("8c_world_map_locked_zh")
	I18n.set_locale("en")
	await _step(4)
	await _drop(main)

	# 8d. 升级开出了东西: 从 Lv.9 升到 Lv.10 的那一下, 翠郁大陆里到了等级才开的三个地牢(晶根溶洞 / 静谧之湖要 Lv.3, 毒沼泽地要 Lv.5)和两个大陆
	#     (焦热要 Lv.6, 雷霆要 Lv.10——还要交掉登塔通行证: 任务先都算交过了)一起开了, 头顶一行一行往上叠着报(三句 "<地牢> unlocked"、两句 "<大陆> unlocked" 在 "TP +1" / "LEVEL UP!" 上面)
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	battle.debug_draw = false
	await _step(170)   # 等地名横幅淡掉
	_finish_all_quests(main)
	game.player.level = 9
	game.player.gain_exp(CharacterDB.exp_to_next(9))
	await _step(8)
	await _shot("8d_unlock_floating")
	await _drop(main)

	# 8e. 满级、通关过几个的任务也都完成过的大地图, 放大到 Abyss(世界地图上七个大陆都开着, 见 64d): Forgotten Prison 通关到 King(金框),
	#     鼠标停在 Abyssal Altar 上(白框)
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	battle.debug_draw = false
	world_map = main.get_node("WorldMapUI")
	await _step(170)
	game.player.level = 30
	game.cleared = {"forest_trail": 1, "tower_base": 2, "sealed_hall": 1, "tower_summit": 2, "storm_eye": 1, "sunken_crypt": 4, "witch_lab": 1, "ancient_ruins": 4}
	_finish_all_quests(main)
	await _press("toggle_world_map")
	await _step(2)
	await _mouse_click(world_map.area_center(WorldDB.area("absus")))
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("ancient_ruins")))
	await _mouse_move(world_map.marker_center(WorldDB.dungeon("witch_lab")))
	await _step(2)
	await _shot("8e_world_map_unlocked")
	await _drop(main)

	# 9. 大陆地图(新人物, 放大到 Sylvana): 通关过几档之后。Spore Greenhouse 通关了 Normal, Hive Ruins 通关到 Master(默认选的是新解锁的 Master, King 还锁着),
	#    选中的地牢比人物等级高(等级是红的, 下面提一句); 鼠标停在地图上 Venom Marsh 的图片上(白框; 它要到 Lv.5 才开, 图片上是锁)
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	battle.debug_draw = false
	world_map = main.get_node("WorldMapUI")
	await _step(170)   # 等地名横幅淡掉
	game.cleared["forest_trail"] = 1
	game.cleared["thunder_ruins"] = 2
	game.cleared["sunken_crypt"] = 4
	await _press("toggle_world_map")
	await _step(2)
	await _mouse_click(world_map.area_center(WorldDB.area("sylvana")))
	await _mouse_click(world_map.row(3).get_global_rect().get_center())
	await _mouse_move(world_map.marker_center(WorldDB.dungeon("poison_marsh")))
	await _step(2)
	await _shot("9_world_map_cleared")

	# 10. 从大地图进地牢: 黑屏, 中间写着要去的地牢和这一档难度。过渡进行到全黑停留的那一段时截图
	await _mouse_click(world_map.enter_button().get_global_rect().get_center())
	await _step(20)
	await _shot("10_travel")
	await _settle(main)
	await _drop(main)

	# 11. 地城起点房: 四周有门(都开着), 右上角是小地图
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	await _step(6)
	await _shot("11_dungeon_overview")
	await _drop(main)

	# 12~13. 有怪物的房间: 门上锁(红色栅栏 + 锁), 怪物朝玩家过来
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(_monster_room(d))
	await _step(70)
	main.get_node("Battle").debug_draw = false
	await _shot("12_locked_room_clean")
	main.get_node("Battle").debug_draw = true
	await _step(1)
	await _shot("13_locked_room_debug")
	await _drop(main)

	# 12b. 怪物头顶的信息(和 DNF 一样): 被打过 / 鼠标停在上面的怪显示"等级 + 名字"和生命条, 没碰过的不显示。
	#      10 级的人物看怪: 同级白名、高 4 级黄名、高 10 级红名、低到经验开始打折灰名; 精英绿名、条更大、一直显示。
	#      最下面那只史莱姆没被打过, 鼠标停在它身上才显示
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	main.get_node("Battle").debug_draw = false
	player.level = 10
	# (食人魔个子高: 脚底要在 y = 520 以下, 头顶的信息才落在左上 / 右上那两块面板的下面)
	player.global_position = Vector2(640.0, 430.0)
	var same_lv := _spawn_monster_at(main, "slime", Vector2(380.0, 400.0), 60)   # 白名, 掉了一截血
	var tough := _spawn_monster_at(main, "ogre", Vector2(470.0, 520.0))          # 黄名(14 级)
	var deadly := _spawn_monster_at(main, "ogre", Vector2(900.0, 575.0))         # 红名(20 级)
	var weak := _spawn_monster_at(main, "slime", Vector2(1060.0, 430.0))         # 灰名(4 级)
	var vip := _spawn_monster_at(main, "ogre", Vector2(250.0, 575.0))            # 精英
	var fresh := _spawn_monster_at(main, "slime", Vector2(760.0, 560.0))         # 没碰过
	same_lv.level = 10
	tough.level = 14
	deadly.level = 20
	weak.level = 4
	vip.rank = Monster.Rank.ELITE
	same_lv.hp = 38
	for m in [same_lv, tough, deadly, weak]:
		m.tag.poke()
	await _step(6)
	Input.warp_mouse(_to_window(Vector2(760.0, 540.0)))   # 鼠标停在没碰过的那只史莱姆身上
	await _step(4)
	await _shot("12b_monster_tags")
	await _step(10)
	await _drop(main)

	# 11b~11d. 大小不一的房间: 最大的那个房间里镜头跟着人走(清版 / 调试绘制, 调试图里看得出格数按房间深度变多),
	# 走过所有房间之后回到起点房的小地图(任务 62: 一格一个房间, 方块紧挨着、相通的直角相连, Boss 房红 / 精英房橙 / 奇遇房紫, 不写字;
	# 近看用 --part=minimap 的 77 那一组), HUD 上写着房间的大小和类型
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	var biggest := d.layout.start_cell
	for c in d.layout.cells:
		if d.layout.room(c).units() > d.layout.room(biggest).units():
			biggest = c
	d.jump_to(biggest)
	await _step(70)
	_pacify(main)
	# 人物站到房间靠前、靠右的地方: 镜头跟过来, 停在房间的边上
	var ground: Rect2 = d.room.arena.ground_rect()
	_move_to(d, ground.position + Vector2(ground.size.x - 200.0, ground.size.y - 60.0))
	battle.debug_draw = false
	await _step(4)
	await _shot("11b_big_room")
	battle.debug_draw = true
	await _step(1)
	await _shot("11c_big_room_debug")
	# 小地图: 每个房间都去过一遍, 再回到起点房
	for c in d.layout.cells:
		d.jump_to(c)
		await _step(2)
	d.jump_to(d.layout.start_cell)
	battle.debug_draw = false
	await _step(4)
	await _shot("11d_minimap_explored")
	await _drop(main)

	# 11e~11f. 按房间大小刷怪: 最大的地牢里单元数最多的普通房间。房间的怪物值 = 100 x 单元数, 所以大房间里的怪比小房间多得多
	# (清版 / 调试绘制: 看得出怪都不挤在门的落点上)
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	var largest := WorldDB.dungeon("ancient_ruins")
	d = await _enter_dungeon(main, largest, _layout(largest))
	d.jump_to(_crowded_room(d))
	await _step(70)
	_pacify(main)
	# 房间比一屏大: 人物站到房间正中, 镜头缩到正好装下整个房间, 怪一起拍全
	_move_to(d, d.room.center)
	d.camera.zoom = Vector2.ONE / float(maxi(d.room.plan.size.x, d.room.plan.size.y))
	battle.debug_draw = false
	await _step(4)
	await _shot("11e_big_room_crowd")
	battle.debug_draw = true
	await _step(1)
	await _shot("11f_big_room_crowd_debug")
	d.camera.zoom = Vector2.ONE
	await _drop(main)

	# 14. 切换房间途中: 镜头朝行进方向滑动, 两个房间各占半屏
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	game = _game(main)
	player = game.player
	var start := d.layout.start_cell
	var dir := -1
	for cand: int in DungeonLayout.DIRS:
		if dir < 0 and d.layout.has_door(start, cand):
			dir = cand
	# 玩家站在这扇门的落点上, 朝门里走
	player.global_position = d.room.arena.door_arrival(dir)
	Input.action_press(DIR_ACTION[dir])
	for i in 60:
		await _step(1)
		if d.transitioning:
			break
	await _step(4)
	await _shot("14_room_slide")
	Input.action_release(DIR_ACTION[dir])
	await _step(30)
	await _drop(main)

	# 15. Boss 房
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(d.layout.boss_cell)
	await _step(40)
	await _shot("15_boss_room")
	# Boss 房 3 x 2(3840 x 1440), 一屏看不全: 镜头缩到一半, 人物站在房间正中
	d.camera.zoom = Vector2(0.5, 0.5)
	_move_to(d, d.room.center)
	await _step(4)
	await _shot("15b_boss_room_whole")
	d.camera.zoom = Vector2.ONE
	# 15c. Boss 的大血条: 出场横幅淡掉之后, 底部一排的上面是 Boss 的生命条(怪物表的 hp_bars = 3 层, 一层一种颜色, 上面几层先掉;
	#      剩 240 / 480: 最下面一层满、中间一层一半、最上面一层空)。Boss 头顶也有它的名字和条
	_pacify(main)
	var boss_mon: Monster = d.room.monsters[0]
	boss_mon.hp = 240
	# 人物站在房间正中, Boss 在人物斜前方的一格: Boss 个子高, 和人物同格的话它的头顶的信息会被右上的面板挡住
	var mid: Vector2 = d.room.center
	boss_mon.global_position = mid + Vector2(-80.0, 165.0)
	_move_to(d, mid + Vector2(-290.0, 0.0))
	_game(main).player.facing = 1
	main.get_node("Battle").debug_draw = false
	await _step(170)   # 等出场横幅淡掉
	await _shot("15c_boss_bar")
	main.get_node("Battle").debug_draw = true
	# 16. 通关: 清空 Boss 房 -> 通关横幅(只报 2 秒多)和结算画面(这一趟的用时 / 经验 / 升了几级 / 捡起来的战利品, 再打一次 / 选择地下城 / 回城)。
	#      用拍掉落用的掉落表(Boss 必掉几样, 见 _capture_drop_tables), 再把地上的东西捡起来, 战利品列表里才有东西
	_capture_drop_tables()
	_kill_all(main)
	await _step(40)   # 等掉落物落地
	_pick_up_loot(main)
	await _step(46)   # 等捡东西时报的名字飘走(横幅还在)
	await _shot("16_dungeon_clear")
	# 16b. 通关以后再开着物品栏窗口: 结算画面压在它上面(弹出来的时候提到最前)
	await _press("toggle_inventory")
	await _mouse_move(Vector2(200.0, 40.0))
	await _step(6)
	await _shot("16b_results_over_windows")
	DropDB._reset()
	DropDB.ensure_loaded()
	await _drop(main)

	# 15d. 精英房: 固定 1 只精英排最前面(绿名、更大的条, 一直显示; thunder_ruins 没写 elite_count), 后面是照普通房间取的小怪(白名),
	#      进房间时屏幕中央报一下精英的名字; 人物砍中它, 底部的大血条跟着它(ELITE / 等级 / 名字 / 现在 / 上限)。
	#      两个精英的精英房见 15e(_capture_spawn_layout)
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	var elite_cell := d.layout.start_cell
	for c in d.layout.cells:
		if d.layout.room(c).kind == RoomDef.Kind.ELITE:
			elite_cell = c
	d.jump_to(elite_cell)
	await _step(2)
	_pacify(main)
	var elite_mon: Monster = d.room.monsters[0]
	# 两个并排站在靠近后墙的一格上(同 15c): 头顶的名字落在横幅的下面
	var e_top: float = d.room.frame().position.y
	_move_to(d, Vector2(d.room.center.x - 110.0, e_top + 560.0))
	_game(main).player.facing = 1
	elite_mon.global_position = Vector2(d.room.center.x + 10.0, e_top + 560.0)
	main.get_node("Battle").debug_draw = false
	await _step(3)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(14)   # 判定生效, 食人魔挨了一下: 伤害飘字 + 大血条
	await _shot("15d_elite_room")
	await _step(60)
	await _drop(main)

	# 17. 地上的范围碰到受击圆(任务 64 之前是"同格"): 判定框 + 包围盒 + 伤害飘字
	main = await _spawn_single()
	player = _game(main).player
	slime = _spawn_monster(main, "slime", Vector2(470, 416))
	player.global_position = Vector2(400, 416)
	player.facing = 1
	slime.facing = -1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)   # 剑伸出去的那一帧, 判定框生效中, 已经命中
	await _shot("17_same_lane_hit")
	await _drop(main)

	# 17b~17c. 普通攻击连击: 连按 J, 攻击中按下的键缓冲着, 判定一结束就接下一段。
	#     17b 是第二段(反手斩), 17c 是第三段(挑击, 食人魔被挑飞); 左上角的说明里多了连击和指令两行
	main = await _spawn_single()
	player = _game(main).player
	main.get_node("Battle").debug_draw = false
	ogre = _spawn_monster_at(main, "ogre", Vector2(470, 416), 2000)
	player.global_position = Vector2(400, 416)
	player.facing = 1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(4)
	Input.action_press("attack")   # 第一段还没播完: 缓冲着, 到了 cancel_from(0.22 秒)接第二段
	await _step(1)
	Input.action_release("attack")
	# 第一段第 6 帧命中, 顿帧 4 帧, 第 18 帧接第二段; 再过 7 帧是第二段的判定生效中
	await _step(18)
	await _shot("17b_combo_hit2")
	Input.action_press("attack")   # 同样接着第三段
	await _step(1)
	Input.action_release("attack")
	# 第二段第 34 帧开始, 第 40 帧命中并把食人魔挑飞, 顿帧 5 帧; 到第 56 帧它已经离地四五十像素
	await _step(30)
	await _shot("17c_combo_hit3")
	await _step(60)
	await _drop(main)

	# 17d. 强制取消(DNF 的"强制"): 震地波学了强制(技能树里的 force_shockwave), 普攻第一段还在挥的时候按了技能键,
	#     先缓冲着; 这一段的判定一结束(cancel_from)就作废剩下的动作、同一帧换成震地波。技能栏 Q 格盖着冷却
	main = await _spawn_single()
	player = _game(main).player
	skills_ui = main.get_node("SkillUI")
	main.get_node("Battle").debug_draw = false
	player.level = 30
	player.skills.add_sp(600)   # 升龙斩 3 级 + 三连斩 5 级 + 震地波 3 级 + 强制: 一共 290 SP
	for id in ["rising_slash", "triple_slash", "shockwave"]:
		_learn(player, id, 5 if id == "triple_slash" else 3)
	player.skills.learn("force_shockwave", player.level)
	player.skills.set_slot(0, "shockwave")
	player.mp = float(player.max_mp)
	_spawn_monster_at(main, "ogre", Vector2(480, 416), 2000)
	player.global_position = Vector2(400, 416)
	player.facing = 1
	await _step(76)   # 等 "SP +600" 飘走
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(4)
	Input.action_press("skill_1")   # 第一段还在挥: 缓冲
	await _step(1)
	Input.action_release("skill_1")
	# 第一段第 6 帧命中, 顿帧 4 帧, 第 18 帧接震地波; 震地波的判定在 0.20 ~ 0.32 秒, 第 30 帧打到食人魔, 顿帧 5 帧。第 36 帧拍
	await _step(29)
	await _shot("17d_force_cancel")
	await _step(80)
	await _drop(main)

	# 17e. 霸体: 食人魔首领一直霸体(怪物表的 armor)。连击第三段的挑飞打在它身上: 照样掉血, 但它不飞、不退、不进受击状态,
	#     闪的是黄色(平时闪白), 身上泛着一层黄光。开着调试绘制: 包围盒外面套着一圈黄框
	main = await _spawn_single()
	player = _game(main).player
	# Boss 个子高(头顶的信息在脚底上方约 260 像素): 两个都站在最前面的一格, 信息才落在左上说明面板的下面
	boss_mon = _spawn_monster_at(main, "ogre_boss", Vector2(480, 575), 2000)
	player.global_position = Vector2(400, 575)
	player.facing = 1
	await _step(4)
	player.start_attack(player.basic_combo[2])   # 直接打第三段(挑飞): 0.1 秒后判定生效
	await _step(9)                               # 命中后第 3 帧: 人物顿帧着(挑击的姿势), Boss 正闪着黄
	await _shot("17e_super_armor_boss")
	await _step(80)
	await _drop(main)

	# 17f. 倒地(和 DNF 一样): 连击第三段把食人魔挑飞, 落地之后它躺在地上(倒地动画), 躺够 0.8 秒才起身
	main = await _spawn_single()
	player = _game(main).player
	main.get_node("Battle").debug_draw = false
	ogre = _spawn_monster_at(main, "ogre", Vector2(630, 416), 2000)
	player.global_position = Vector2(560, 416)
	player.facing = 1
	await _step(4)
	player.start_attack(player.basic_combo[2])   # 直接打第三段(挑飞): 飞约 0.5 秒后落地
	await _until(func() -> bool: return ogre.state == Entity.State.DOWN, 120)
	await _step(12)                              # 躺了一小会儿, 顿帧也过去了
	await _shot("17f_knockdown")
	await _step(60)
	await _drop(main)

	# 17g~17h. 人物被打倒 / 起身无敌: 食人魔的棒子把人物挑飞, 落地之后躺在地上, 右上角的状态面板写着 (downed);
	#     躺够了起身, 这期间无敌: 人物半透明地闪、包围盒外面套着白框(调试绘制), 食人魔的棒子正好压在身上也不算命中
	main = await _spawn_single()
	player = _game(main).player
	ogre = _spawn_monster(main, "ogre", Vector2(720, 416))      # 这个房间的障碍在左半边(调试绘制里那两块), 摆在右边
	ogre.facing = -1
	player.global_position = Vector2(640, 416)
	player.facing = 1
	await _step(4)
	ogre.start_attack(ogre.attack)
	await _until(func() -> bool: return player.state == Entity.State.DOWN, 120)
	await _step(10)
	await _shot("17g_player_down")
	# 还有 13 帧起身: 棒子的判定在第 16 ~ 25 帧生效, 人物已经开始起来了(起身一共 24 帧)。人物被推开了, 先把食人魔挪回它面前
	await _until(func() -> bool: return player.hurt_timer <= 0.22, 60)
	ogre.global_position = Vector2(player.global_position.x + 80.0, 416)
	ogre.facing = -1
	ogre.start_attack(ogre.attack)
	await _until(func() -> bool: return player.state == Entity.State.GET_UP, 40)
	await _step(4)
	await _shot("17h_get_up_invincible")
	await _step(60)
	await _drop(main)

	# 17i~17k. 暴击 / Miss / 回避(和 DNF 一样):
	#     17i 暴击: 人物的物理暴击率拉满, 一剑砍在食人魔身上——数字更大更橙, 上面一行 CRITICAL
	#     17j Miss: 幻影史莱姆的回避率拉满, 剑扫过它身上却落空(灰色的 Miss, 状态面板记着 Missed 1; 调试绘制: 灰色的叉 + MISS)
	#     17k 回避: 人物的回避率拉满, 史莱姆咬了个空(绿色的 Miss, dodged 1)
	main = await _spawn_single()
	player = _game(main).player
	main.get_node("Battle").debug_draw = false
	ogre = _spawn_monster_at(main, "ogre", Vector2(470, 480), 2000)   # 站在靠前的一格: 飘字落在说明面板的下面
	player.global_position = Vector2(400, 480)
	player.facing = 1
	player.crit_rate = 100.0
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	# 第 7 帧命中(必是暴击), 顿帧 4 帧; 再过几帧飘字升起来的时候截图
	await _step(11)
	await _shot("17i_critical")
	await _step(40)
	await _drop(main)

	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	slime = _spawn_monster(main, "mirage_slime", Vector2(470, 416))
	slime.evasion = 1000.0
	player.global_position = Vector2(400, 416)
	player.facing = 1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(11)   # 判定已经碰到它, 落空了
	await _shot("17j_miss")
	await _step(40)
	await _drop(main)

	main = await _spawn_single()
	player = _game(main).player
	main.get_node("Battle").debug_draw = false
	slime = _spawn_monster(main, "slime", Vector2(455, 416))
	slime.facing = -1
	player.global_position = Vector2(400, 416)
	player.evasion = 1000.0
	await _step(4)
	slime.start_attack(slime.attack)
	await _step(9)    # 第 6 帧判定生效: 人物躲开了
	await _shot("17k_dodge")
	await _step(30)
	await _drop(main)

	# 17l~17n. 冲刺 / 跑攻(和 DNF 一样): 地面上双击并按住方向键 = 冲刺, 冲刺中按攻击键 = 跑攻, 按跳跃键 = 前冲跳跃。
	#     17l 冲刺: 人物跑起来(冲刺的循环动画), 右上角的状态面板写着 (dashing), 左上角说明的连击那一行后面写着跑攻(开着调试绘制)
	#     17m 跑攻: 冲刺中按 J, 往前一记斩打在食人魔身上(伤害飘字)
	#     17n 前冲跳跃: 冲刺中按空格, 人在空中(调试绘制: 脚底到身体的连线写着高度), 落地还按着就接着跑
	#       (站在靠前的格子上: 冲刺的姿势 / 飘字落在左上说明面板的下面, 前冲跳跃跳到空中也不被上面两块面板挡住)
	main = await _spawn_single()
	player = _game(main).player
	player.global_position = Vector2(360, 448)
	player.facing = 1
	await _step(4)
	await _double_tap("move_right")
	await _step(7)    # 冲刺中: 大步子的一帧
	await _shot("17l_dash")
	Input.action_release("move_right")
	await _step(4)
	# 17n: 双击起跑之后按空格: 前冲跳跃, 人在空中(离地 95 像素)
	player.global_position = Vector2(700, 576)
	player.facing = 1
	await _step(2)
	await _double_tap("move_right")
	Input.action_press("jump")
	await _step(14)
	Input.action_release("jump")
	await _shot("17n_dash_jump")
	await _step(70)
	await _drop(main)

	# 17m: 跑攻
	main = await _spawn_single()
	player = _game(main).player
	main.get_node("Battle").debug_draw = false
	ogre = _spawn_monster_at(main, "ogre", Vector2(520, 480), 2000)
	player.global_position = Vector2(400, 480)
	player.facing = 1
	await _step(4)
	await _double_tap("move_right")
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	# 跑攻第 6 帧命中, 顿帧 4 帧; 再过几帧剑抡到身前(动作第 2 帧), 飘字刚升起来的时候截图
	await _step(10)
	await _shot("17m_dash_attack")
	await _step(70)
	await _drop(main)

	# 17o ~ 17t. 近身判定 = 放出去的一个不动的判定区(Strike), 出招中身体的包围盒不变
	await _capture_strike()

	# 18. 跳跃躲开低位攻击: 包围盒随精灵升高, 史莱姆的咬击打空
	main = await _spawn_single()
	player = _game(main).player
	slime = _spawn_monster(main, "slime", Vector2(455, 416))
	player.global_position = Vector2(400, 416)
	slime.facing = -1
	await _step(4)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(9)
	slime.start_attack(slime.attack)
	await _step(7)
	await _shot("18_jump_over_low_attack")
	await _drop(main)

	# 19. 纵深上够不着: 剑扫过食人魔的精灵, 但它的受击圆(半径 60.5)没碰到刀在地上的范围(半格 32) -> 不命中(灰色标记 Y MISS)。
	#     任务 64 之前是"异格穿透"(隔一格就不打); 现在隔着格线 54 像素也打得着(78c), 要隔到 92.5 以外(这里 96)
	main = await _spawn_single()
	player = _game(main).player
	ogre = _spawn_monster(main, "ogre", Vector2(470, 512))   # 隔 96 像素
	player.global_position = Vector2(400, 416)
	player.facing = 1
	ogre.facing = -1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)
	await _shot("19_other_lane_miss")
	await _drop(main)

	# 20. 关闭调试绘制的正常画面, 玩家朝左(检查翻转后包围盒仍然贴着精灵)
	main = await _spawn_single()
	player = _game(main).player
	slime = _spawn_monster(main, "slime", Vector2(760, 480))
	_spawn_monster(main, "ogre", Vector2(900, 560))
	_spawn_monster(main, "ogre", Vector2(1100, 576))
	player.global_position = Vector2(640, 480)
	slime.facing = -1
	main.get_node("Battle").debug_draw = false
	await _step(4)
	Input.action_press("move_left")
	await _step(12)
	Input.action_release("move_left")
	await _shot("20_clean_facing_left")
	main.get_node("Battle").debug_draw = true
	await _step(1)
	await _shot("21_debug_facing_left")
	await _drop(main)

	# 22. 地形卡位: 斜着撞向石块, 纵深那一轴被挡住, 横向那一轴沿边缘继续滑动
	main = await _spawn_single()
	player = _game(main).player
	var block := Obstacle.new()
	block.size = Vector2(96, 48)
	block.block_height = 56.0
	block.position = Vector2(584, 520)
	_dungeon(main).room.world.add_child(block)
	player.global_position = Vector2(620, 470)
	await _step(4)
	Input.action_press("move_right")
	Input.action_press("move_down")
	await _step(14)
	Input.action_release("move_right")
	Input.action_release("move_down")
	await _shot("22_terrain_slide")
	await _drop(main)

	# 23. 分格方式: 按固定格高 64px -> 自动分成 4 格
	main = await _spawn_single()
	main.get_node("Battle").debug_draw = false
	var arena: Arena = _dungeon(main).room.arena
	arena.lane_mode = Arena.LaneMode.FIXED_HEIGHT
	arena.lane_height = 64.0
	await _step(4)
	await _shot("23_lanes_by_size")
	await _drop(main)

	# 24. 城镇, 物品栏关着: 底部一排是 快捷栏(左) | 生命值 / 法力值 / 特殊能力条(中) | 技能栏(右), 第 1 格放着小 HP 药水, 说明里写着 I 和数字键
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	player = game.player
	var items = main.get_node("ItemUI")
	var ui_at := func(ref: Inventory.Ref) -> Vector2:
		return items.slot_view(ref).get_global_rect().get_center()
	battle.debug_draw = false
	await _step(130)   # 等地名横幅淡掉
	await _shot("24_quick_bar")
	# 25. 物品栏开着, 鼠标停在铁剑上: 纸娃娃(部位格围着人物)、物品栏的分页和格子、提示框
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(ui_at.call(Inventory.Ref.bag("equipment", 0)))
	await _shot("25_inventory_tooltip")
	# 26. 左键拿起铁剑, 鼠标移到武器格上还没点: 手里的物品跟着鼠标走, 来源格变暗
	await _mouse_click(ui_at.call(Inventory.Ref.bag("equipment", 0)))
	await _mouse_move(ui_at.call(Inventory.Ref.equip("weapon")))
	await _shot("26_inventory_held")
	await _mouse_click(ui_at.call(Inventory.Ref.bag("equipment", 0)))   # 点回来源格: 收回
	# 27. 消耗品页 + 快捷栏的冷却: 掉了一半血, 按 1 喝药
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	player.hp = 50
	await _press("quick_1")
	await _mouse_move(ui_at.call(Inventory.Ref.quick(0)))
	await _shot("27_inventory_consumables")
	await _drop(main)

	# 24b. 底部一排(和 DNF 一样): 快捷栏 | 生命值 / 法力值 / 斗气 | 技能栏。掉了一截血、用掉一截蓝, 斗气攒到 60:
	#      技能栏上放着斗气爆发(要 50 斗气), 攒够了是亮的
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	skills_ui = main.get_node("SkillUI")
	battle.debug_draw = false
	player.level = 20
	player.skills.add_sp(1000)
	for step: Array in [["rising_slash", 3], ["triple_slash", 3], ["charge_strike", 1], ["war_cry", 1], ["aura_burst", 1]]:
		_learn(player, step[0], int(step[1]))
	var in_row := ["rising_slash", "triple_slash", "charge_strike", "war_cry", "aura_burst"]
	for i in in_row.size():
		player.skills.set_slot(i, in_row[i])
	player.hp = int(player.max_hp * 0.55)
	player.mp = float(player.max_mp) * 0.4
	player.gain_special(60.0)
	player.global_position = Vector2(430.0, 500.0)   # 站偏左一点: 24c 里头上的飘字不被提示框盖住
	await _step(130)   # 等地名横幅淡掉
	await _shot("24b_bottom_row")
	# 24c. 斗气只剩 20: 斗气爆发的格子变暗, 按 G 放不出来(头上飘着原因); 鼠标停在它上面, 提示框里写着斗气的消耗
	player.special = 20.0
	await _press("skill_5")
	await _mouse_move(skills_ui.bar_slot(4).get_global_rect().get_center())
	await _shot("24c_special_cost")
	await _drop(main)
	# 24d. 没有特殊能力的职业(职业表里把每一档的 special 去掉): 底部正中只有生命值 / 法力值两条
	var no_special: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JobDB.PATH))
	for job: Dictionary in no_special["classes"]:
		job.erase("special")
	JobDB._reset()
	JobDB._parse(no_special)
	JobDB._loaded = true
	main = await _spawn()
	main.get_node("Battle").debug_draw = false
	await _step(130)
	await _shot("24d_no_special")
	JobDB._reset()
	JobDB.ensure_loaded()
	await _drop(main)

	# 24e. 商店(和 DNF 的 NPC 物品店一样): 南街的商人旁边(头顶亮着 X 键帽)按 X 打开杂货铺 -> "买"的一页: 货物一行一件(图标 / 名字 / 单价),
	#      标题右边是身上的金币; 人物没锁, 说明面板里写着 X 也能开商店
	# 24f. "卖"的一页: 物品栏 / 快捷栏里的东西一行一格(整堆能卖多少, 穿在身上的不列); 货单比窗口长, 用滚轮滚下来一截;
	#      鼠标停在史莱姆果冻上 -> 提示框里是它的说明、在这里的卖价和操作
	# 24g. 卖稀有及以上的东西先问一句(确认框压在窗口上)
	# 24h. "回购"的一页: 刚卖出去的东西按卖出去时的价钱买回来, 状态行还写着上一笔
	# 24i. 西巷的铁匠开的是铁匠铺(货多, 一次只露 6 行)
	# 24j. 从物品栏窗口里把一件东西拖到商店窗口上(还没松开): 松开 = 卖给这家商店
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	items = main.get_node("ItemUI")
	var shop_ui: ShopUI = main.get_node("ShopUI")
	battle.debug_draw = false
	town = game.place as PlaceMap
	var south: Place = town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(130)   # 等地名横幅淡掉
	var merchant := _npc_of(south, "Merchant")
	player.inventory.add_gold(2345)
	player.inventory.add(ItemDB.item("slime_jelly"), 12)
	player.inventory.add(ItemDB.item("ogre_tusk"), 3)
	player.global_position = merchant.global_position + Vector2(-70.0, 40.0)
	player.facing = 1
	await _step(6)
	await _open_shop_by_talk(main)   # 在店员旁边按 X 开杂货铺
	await _shot("24e_shop_buy")
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(2)
	var jelly := 0
	for i in shop_ui.row_count():
		if shop_ui.row(i).def.id == "slime_jelly":
			jelly = i
	await _scroll_shop_row(shop_ui, jelly)
	await _step(2)
	await _mouse_move(shop_ui.row(jelly).get_global_rect().get_center())
	await _step(2)
	await _shot("24f_shop_sell")
	# 24k. 鼠标停在货单露出来的最后一行上: 提示框往下放会压到窗口带的底边(616), 翻到鼠标上面
	var last_row := 0
	for i in shop_ui.row_count():
		if shop_ui._scroll.get_global_rect().encloses(shop_ui.row(i).get_global_rect()):
			last_row = i
	await _mouse_move(shop_ui.row(last_row).get_global_rect().get_center())
	await _step(2)
	await _shot("24k_shop_tooltip_above")
	await _mouse_click(shop_ui.row(jelly).get_global_rect().get_center())   # 果冻是普通的: 直接卖掉
	await _step(2)
	var boots := 0
	for i in shop_ui.row_count():
		if shop_ui.row(i).def.id == "swift_boots":
			boots = i
	await _scroll_shop_row(shop_ui, boots)
	await _mouse_click(shop_ui.row(boots).get_global_rect().get_center())   # 稀有的靴子: 先问一句
	await _step(2)
	await _shot("24g_shop_sell_confirm")
	await _mouse_click(shop_ui.confirm_yes().get_global_rect().get_center())
	await _mouse_click(shop_ui.tab_button(2).get_global_rect().get_center())
	await _step(2)
	await _shot("24h_shop_buyback")
	await _mouse_click(shop_ui.tab_button(0).get_global_rect().get_center())
	await _press("toggle_inventory")
	await _step(4)
	# 从物品栏里拿起铁剑(按下不松开), 拖到商店窗口上
	var over: Vector2 = shop_ui.window().get_global_rect().position + Vector2(240.0, 90.0)
	var sword_at: Vector2 = items.slot_view(Inventory.Ref.bag("equipment", 0)).get_global_rect().get_center()
	await _mouse_move(sword_at)
	await _mouse_down(sword_at)
	await _mouse_move(over)
	await _shot("24j_shop_drag")
	await _mouse_up(over)
	await _drop(main)
	# 24i. 西巷: 铁匠开的铁匠铺
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	town = game.place as PlaceMap
	shop_ui = main.get_node("ShopUI")
	battle.debug_draw = false
	var lane: Place = town.place_at(Vector2i(-1, 0))
	town.jump_to(lane.cell)
	await _step(130)   # 等地名横幅淡掉
	var smith := _npc_of(lane, "Blacksmith")
	player.global_position = smith.global_position + Vector2(60.0, 45.0)
	player.facing = -1
	await _step(6)
	await _open_shop_by_talk(main)
	await _shot("24i_forge")
	await _drop(main)

	# 28. 地城里关着物品栏: 右上角是状态面板(分格 / 命中统计 / 命中规则 + 小地图), 底部是那一排
	# 29. 地城里开着物品栏: 和左上角的说明面板、底部的一排互不遮挡(游戏不停, 怪照常过来)
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(_monster_room(d))
	await _step(70)
	main.get_node("Battle").debug_draw = false
	await _shot("28_dungeon_quick_bar")
	items = main.get_node("ItemUI")
	await _press("toggle_inventory")
	await _step(4)
	# 上面的 ui_at 还指着上一场(已经释放)的界面, 这里直接量
	await _mouse_move(items.slot_view(Inventory.Ref.equip("top")).get_global_rect().get_center())
	await _shot("29_dungeon_inventory")
	await _drop(main)

	# 30. 掉落: 清空一个有怪物的房间, 掉落物从怪物脚底弹出来、散开, 名字是稀有度的颜色(刚落地不久)
	# 31. 走到一件掉落物旁边: 脚下高亮 + 头顶的 X 键帽
	_capture_drop_tables()
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(_monster_room(d))
	await _step(70)
	_pacify(main)
	battle.debug_draw = false
	_kill_all(main)
	await _step(12)
	await _shot("30_loot_scatter")
	await _step(45)
	var lying := _ground(main)
	_move_to(d, lying[0].global_position + Vector2(-30.0, 0.0))
	player.facing = 1
	await _step(4)
	await _shot("31_loot_highlight")
	# 30b. 怪物掉的金币: 地上是一小堆金币, 写着多少; 走过去(不用按键)自动捡
	# 30c. 捡起来的那一刻金币堆的位置飘 "+N G"
	await _step(90)   # 上一张站在掉落物旁边时顺手捡过一堆, 等那声 "+N G" 飘走
	var gold_room: Room = _dungeon(main).room
	var piles := _piles(main)
	if piles.is_empty():
		# 怪掉的金币在这几张里还是全局随机数(30d 拍完、30e 之前才固定种子): 一朵都不掉、或者仅有的那一堆又被上一张站在掉落物旁边的人物顺手捡了的时候补摆一堆。
		# 不补的话下面 piles[0] 越界, 协程就地断掉、进程也不退出(要等到超时)
		GroundGold.place(gold_room.world, gold_room.arena, player.global_position + Vector2(80.0, 0.0), 25)
		piles = _piles(main)
	# 站在离堆 240 的地方(堆在哪半边就站它的另一边): 金币是走进拾取范围(Player.PICKUP_RANGE, 192 x 110)自动捡的, 站 80 处的话这 4 帧里就顺手捡了,
	# 30b 拍不到"地上是一小堆金币"(范围是按人物 288 高放大过的, 以前站 80 还在外面——那之后这张一直是捡起来的样子)
	var pile_at: Vector2 = piles[0].landing_point()
	var from_left := pile_at.x >= gold_room.to_global(Vector2(640.0, 0.0)).x
	var step_key := "move_right" if from_left else "move_left"
	_move_to(d, pile_at + Vector2(-240.0 if from_left else 240.0, 0.0))
	player.velocity = Vector2.ZERO
	player.facing = 1 if from_left else -1
	await _step(4)
	await _shot("30b_gold_ground")
	Input.action_press(step_key)
	for i in 60:
		await _step(1)
		if not is_instance_valid(piles[0]) or piles[0].is_queued_for_deletion():
			break
	Input.action_release(step_key)
	await _step(3)
	await _shot("30c_gold_pickup")
	await _drop(main)

	# 30d. 可破坏物(单房间): 木箱 / 罐子 / 木桶 / 石头站成一排, 木箱挨过一下、还没碎(身上一道裂纹); 骨堆不挡路、摊在地上
	# 30e. 人物一招扫过去(判定框比普攻长): 罐子 / 木桶 / 木箱碎了 - 碎片飞起来、掉落从它们脚底弹出来; 石头要 3 下, 挨了一下只剩裂纹
	# 30f. 落定之后: 地上掉的东西(金币堆 / 果冻 / 铁块 / 药水)
	# 30g. 开着调试绘制: 剩下的石头的受击框(粉色, 写着还剩几下)
	# 30h / 30i. 按地牢的配置摆的(forest_trail 的一个普通房间, 缩小镜头看全貌): 和障碍一样让开门口和怪物的堆(30i 开着调试绘制:
	#       粉色的框 = 可破坏物的受击框, 写着还剩几下)
	_capture_drop_tables()
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.global_position = _dungeon(main).room.to_global(Vector2(420.0, 416.0))
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(4)
	var crate := _put_breakable(main, "crate", Vector2(480.0, 416.0))
	_put_breakable(main, "pot", Vector2(540.0, 416.0))
	_put_breakable(main, "barrel", Vector2(600.0, 416.0))
	_put_breakable(main, "boulder", Vector2(700.0, 416.0))
	_put_breakable(main, "bone_pile", Vector2(520.0, 520.0))
	_put_breakable(main, "pot", Vector2(610.0, 500.0))
	await _step(2)
	crate.take_hit(player)   # 挨过一下: 只裂不碎
	await _step(8)            # 闪的那一下过去
	await _shot("30d_breakables")
	seed(2024)                # 掉落在哪儿是全局随机数: 从这里起固定下来
	player.start_attack(AttackDef.make({"damage": 1, "duration": 0.5, "active_from": 0.05, "active_to": 0.1, "box": Rect2(0.0, 0.0, 330.0, 60.0),
		"hitstop": 0.06, "stun": 0.0, "knockback": 0.0, "lunge": 0.0}))
	await _step(6)            # 第 3 帧判定: 碎片还在飞、掉落刚弹出来
	await _shot("30e_breakables_smashed")
	await _step(90)
	await _shot("30f_breakables_loot")
	battle.debug_draw = true
	await _step(2)
	await _shot("30g_breakables_debug")
	DropDB._reset()
	DropDB.ensure_loaded()
	await _drop(main)
	# 地牢的配置说摆哪些(forest_trail): 取普通房间里摆得最多的那一间
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	var woods := WorldDB.dungeon("forest_trail")
	d = await _enter_dungeon(main, woods, _layout(woods))
	var best_cell := d.layout.start_cell
	var best_n := -1
	for c in d.layout.cells:
		if d.layout.room(c).kind == RoomDef.Kind.NORMAL:
			d.jump_to(c)
			await _step(2)
			if d.room.breakables.size() > best_n:
				best_n = d.room.breakables.size()
				best_cell = c
	d.jump_to(best_cell)
	_pin_random(7430)   # 任务 74 起怪去站位的路上会撞到地上的可破坏物(右上那只史莱姆顶着陶花盆的角), "卡住就绕一下"往哪边绕是随机的: 从这里起固定下来, 这两张才两遍拍得一样
	await _step(130)   # 等进门时的横幅淡掉
	_pacify(main)
	# 房间可能比一屏大: 人物站到房间正中, 镜头缩到正好装下整个房间(和 11e 一样)
	player = game.player
	_move_to(d, d.room.center)
	d.camera.zoom = Vector2.ONE / float(maxi(d.room.plan.size.x, d.room.plan.size.y))
	battle.debug_draw = false
	await _step(4)
	await _shot("30h_breakables_room")
	battle.debug_draw = true
	await _step(1)
	await _shot("30i_breakables_room_debug")
	d.camera.zoom = Vector2.ONE
	await _drop(main)

	# 32. Boss 房清场: 史诗 / 传说掉落物脚下的光柱(DNF 的"闪光")
	main = await _spawn()
	battle = main.get_node("Battle")
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(d.layout.boss_cell)
	await _step(40)
	_pacify(main)
	battle.debug_draw = false
	# Boss 挪到人物斜下方再杀: 掉落物散在它脚下, 光柱(往上 210 像素)不会被底部那一排挡住
	d.room.monsters[0].global_position = _game(main).player.global_position + Vector2(-40.0, 190.0)
	_kill_all(main)
	await _step(70)
	main.get_node("HUD").hide_banner()
	main.get_node("ClearUI").hide_results()   # 这一张只看地上的光柱
	await _shot("32_loot_beam")
	DropDB._reset()
	DropDB.ensure_loaded()
	await _drop(main)

	# 33. 丢弃确认框: 物品栏开着, 把疾行之靴(稀有)拖出窗口 -> 先问一句
	# 34. 点 Drop: 靴子落在脚前的地上(名字是稀有的紫色), 走过去高亮 + X 键帽
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	items = main.get_node("ItemUI")
	battle.debug_draw = false
	await _step(130)   # 等地名横幅淡掉
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_click(items.slot_view(Inventory.Ref.bag("equipment", 1)).get_global_rect().get_center())
	await _mouse_click(OUTSIDE)
	await _step(2)
	await _shot("33_drop_confirm")
	await _mouse_click(_find_button(items, "Drop").get_global_rect().get_center())
	await _press("toggle_inventory")   # 关上窗口, 不然会挡住站在下面的玩家
	await _step(45)
	for node in player.get_parent().get_children():
		if node is GroundItem:
			player.global_position = node.global_position + Vector2(-30.0, 0.0)
	await _step(4)
	await _shot("34_town_dropped")
	await _drop(main)

	# 35. 技能窗口(城镇): 开局的 35 SP 学了升龙斩和战吼, 放进技能栏前两格; 鼠标停在升龙斩上:
	#     提示框里是 1 级的数值和括号里 2 级的; 树里能学的(基础精通)闪金边, 等级不够的写着 Lv.5 / Lv.15
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	skills_ui = main.get_node("SkillUI")
	battle.debug_draw = false
	await _step(130)   # 等地名横幅淡掉
	player.skills.learn("rising_slash", 1)
	player.skills.learn("war_cry", 1)
	player.skills.set_slot(0, "rising_slash")
	player.skills.set_slot(1, "war_cry")
	await _press("toggle_skills")
	await _step(6)
	await _mouse_move(skills_ui.tree_slot("rising_slash").get_global_rect().get_center())
	await _shot("35_skill_window_town")
	# 35b. 技能树往下滚: 窗口里只露 4 行(320 x 240 的视口), 第 5 行要滚才看得到(滚动条在右边); 滚进来之后鼠标停在幻影分身上
	skills_ui.reveal("phantom_double")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("phantom_double").get_global_rect().get_center())
	await _step(2)
	await _shot("35b_skill_tree_scrolled")
	await _drop(main)

	# 36. 地牢里等级 30、SP 很多: 技能树里学了的亮着(右下角写等级和 + / −)、能学的闪、前置没到的是 "?";
	#     鼠标停在剑术大师上(前置剑刃风暴 5 级到了是灰的, 专注没学标红)。物品栏窗口也开着: 两个窗口互不遮挡
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	skills_ui = main.get_node("SkillUI")
	player.level = 30
	player.skills.add_sp(1000)   # 下面这些一共要 720 SP: 给少了后面的学不了, 画面就不对了
	for id in ["rising_slash", "triple_slash", "shockwave", "war_cry"]:
		_learn(player, id, 5)
	_learn(player, "basic_mastery", 3)
	_learn(player, "blade_storm", 5)
	var on_bar := ["rising_slash", "triple_slash", "shockwave", "war_cry", "blade_storm"]
	for i in on_bar.size():
		player.skills.set_slot(i, on_bar[i])
	_pacify(main)
	battle.debug_draw = false
	await _step(70)   # 等 "SP +400" 飘走
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _step(6)
	await _mouse_move(skills_ui.tree_slot("blade_master").get_global_rect().get_center())
	await _shot("36_skill_tree_dungeon")
	# 36b. 技能树里的强制技能(震地波学到 3 级就能学): 鼠标停在它上面, 提示框里是它的类型、强制接出的是哪个技能
	player.skills.learn("force_shockwave", player.level)
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("force_shockwave").get_global_rect().get_center())
	await _shot("36b_force_skill")
	# 36c. 提示框里的"击倒"一行: 处刑不挑飞, 直接把目标放倒(挑飞的技能写的是 Launches)
	await _mouse_move(skills_ui.tree_slot("execution").get_global_rect().get_center())
	await _shot("36c_knockdown_tooltip")
	# 36d. 提示框里的"速度"一行: 波动斩写的是 "speed": "cast", 跟施放速度; 别的技能(36c 的处刑)写的是攻击速度
	await _mouse_move(skills_ui.tree_slot("wave_slash").get_global_rect().get_center())
	await _shot("36d_cast_speed_tooltip")
	# 36e. 提示框里的持续区域(灼光斩): 每一下的伤害、持续时间、间隔, 减益一行(名字、属性、持续几秒; 括号里是下一级)
	await _mouse_move(skills_ui.tree_slot("searing_ground").get_global_rect().get_center())
	await _shot("36e_field_tooltip")
	# 36f. 提示框里的召唤物(幻影分身): 召唤的是谁、存在多久、同时最多几只(没有伤害和击倒)
	skills_ui.reveal("phantom_double")   # 第 5 行在视口外面: 先滚进来
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("phantom_double").get_global_rect().get_center())
	await _shot("36f_summon_tooltip")
	# 36g. 空中技能(飞刃)的提示框: 多一行 Usable in the air(hangs in the air while casting)
	await _mouse_move(skills_ui.tree_slot("flying_blade").get_global_rect().get_center())
	await _shot("36g_air_tooltip")
	# 36h / 36i. 带属性和异常状态的提示框(火焰斩: 多一行 Element, 打中了一半几率灼烧(几率 / 持续几秒 / 每秒百分之几, 括号里是下一级);
	#      霜刺: 冰冻的几率和持续几秒都随等级涨)
	skills_ui.reveal("flame_slash")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("flame_slash").get_global_rect().get_center())
	await _shot("36h_element_tooltip")
	await _mouse_move(skills_ui.tree_slot("frost_sting").get_global_rect().get_center())
	await _shot("36i_freeze_tooltip")
	await _drop(main)

	# 37. 放升龙斩: 橙色的弧光、史莱姆被挑飞、技能栏第 1 格盖着冷却、底部的法力值条少了一截, 斗气(打中 +4、放技能 +6)涨到 10
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	skills_ui = main.get_node("SkillUI")
	main.get_node("Battle").debug_draw = false
	player.skills.learn("rising_slash", 1)
	player.skills.set_slot(0, "rising_slash")
	_spawn_monster_at(main, "slime", Vector2(720, 464), 500)
	_spawn_monster_at(main, "ogre", Vector2(760, 520), 500)
	player.global_position = Vector2(620, 464)
	player.facing = 1
	await _step(6)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(12)   # 判定生效中: 弧光刚出来, 史莱姆已经被挑起来
	await _shot("37_cast_rising_slash")
	await _step(80)

	# 38. 增益: 战吼刚放完(脚下还有一圈光环), 物品快捷栏上方多出一个增益图标和剩余秒数;
	#     再放狂暴(战吼学到 5 级才学得了): 两个增益图标; 技能窗口开着, 鼠标停在技能栏的狂暴上(两个增益叠着的数值)
	player.level = 30
	player.skills.add_sp(300)
	_learn(player, "war_cry", 5)
	_learn(player, "frenzy", 1)
	player.skills.set_slot(1, "war_cry")
	player.skills.set_slot(2, "frenzy")
	player.mp = float(player.max_mp)
	Input.action_press("skill_2")
	await _step(1)
	Input.action_release("skill_2")
	await _step(13)   # 施放动作(0.4 秒)进行到一半: 光环还在往外扩
	await _shot("38_buff_cast")
	await _step(14)
	Input.action_press("skill_3")
	await _step(1)
	Input.action_release("skill_3")
	await _step(34)
	await _press("toggle_skills")
	await _step(6)
	await _mouse_move(skills_ui.bar_slot(2).get_global_rect().get_center())
	await _shot("38b_buff_tooltip")
	await _press("toggle_skills")
	await _drop(main)

	# 37b. 指令(搓招): 点一下 ↑ 再按 J = 升龙斩(它的指令是 ↑+attack, 技能栏上没放也能放); 左上角的说明里写着怎么搓
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	main.get_node("Battle").debug_draw = false
	player.skills.learn("rising_slash", 1)
	_spawn_monster_at(main, "slime", Vector2(720, 464), 500)
	player.global_position = Vector2(620, 464)
	player.facing = 1
	await _step(6)
	Input.action_press("move_up")
	await _step(1)
	Input.action_release("move_up")
	await _step(1)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(12)   # 同 37: 判定生效中, 史莱姆被挑起来
	await _shot("37b_command_cast")
	await _step(80)
	await _drop(main)

	# 37c. 带霸体的技能(震地波, 技能表的 armor): 施放期间人物也是霸体。身后的史莱姆咬中他一下: 照样掉血, 但闪的是黄色、
	#     不硬直, 技能照常放完(震地波往两侧炸开, 史莱姆被击退)
	main = await _spawn_single()
	player = _game(main).player
	skills_ui = main.get_node("SkillUI")
	main.get_node("Battle").debug_draw = false
	player.level = 30
	player.skills.add_sp(600)
	for id in ["rising_slash", "triple_slash", "shockwave"]:
		_learn(player, id, 5 if id == "triple_slash" else 3)
	player.skills.set_slot(0, "shockwave")
	player.mp = float(player.max_mp)
	slime = _spawn_monster_at(main, "slime", Vector2(352, 416), 500)   # 人物左边, 朝右咬
	player.global_position = Vector2(400, 416)
	player.facing = 1
	await _step(76)   # 等 "SP +600" 飘走
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(3)
	slime.facing = 1
	slime.start_attack(slime.attack)   # 史莱姆的判定 0.1 ~ 0.24 秒: 第 13 帧咬中人物(闪黄, 照常施放); 震地波第 12 帧打到它
	await _step(10)
	await _shot("37c_super_armor_cast")
	await _step(80)
	await _drop(main)

	# 39. 重置确认框: 技能窗口里点了 Reset
	main = await _spawn()
	skills_ui = main.get_node("SkillUI")
	main.get_node("Battle").debug_draw = false
	await _step(130)
	await _press("toggle_skills")
	await _step(6)
	await _mouse_click(_find_button(skills_ui, "Reset").get_global_rect().get_center())
	await _step(2)
	await _shot("39_reset_confirm")
	await _drop(main)

	# 40. 多段技能(剑刃风暴)开着调试绘制: 身前身后一大块判定框(红色), 最后一段生效中, 怪物已经挨了 4 下; Q 格子在冷却
	main = await _spawn_single()
	player = _game(main).player
	player.level = 30
	player.skills.add_sp(800)   # 这几个技能的前置加剑刃风暴一共要 385 SP
	for id in ["rising_slash", "triple_slash", "shockwave"]:
		_learn(player, id, 5)
	_learn(player, "blade_storm", 1)
	player.skills.set_slot(0, "blade_storm")
	_spawn_monster_at(main, "ogre", Vector2(700, 464), 2000)
	player.global_position = Vector2(600, 464)
	player.facing = 1
	await _step(6)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	# 剑刃风暴 5 段: 0.10 / 0.22 / 0.34 / 0.46 / 0.58 秒起各生效一下, 每命中一下攻击者顿帧 0.05 秒(攻击计时不走)。
	# 按下之后第 57 帧(= 下面的 1 + 56)是第 5 段生效中、顿帧已经过去: 红色判定框画着, 怪物已经挨了 5 下。
	# (段与段之间有 2 ~ 3 帧空档, 取在空档上就看不到判定框)
	await _step(56)
	await _shot("40_blade_storm_debug")
	await _step(90)
	await _drop(main)
	await _capture_objects()
	await _capture_monster_moves()
	await _capture_ailments()

	# 41. 人物属性窗口(城镇): 3 级、经验过半; 穿着带四维的装备(余烬之刃 +8 力量、猎手背心 +3 体力、银耳环 +3 精神)和猎鹰之戒
	#     (暴击 5 / 魔法暴击 3 / 暴击伤害 10 / 命中 4 / 回避 2 / 施放速度 5), 括号里是装备给的加成; 屏幕最底下是经验条(Lv.3, 约 60%)
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	character_ui = main.get_node("CharacterUI")
	battle.debug_draw = false
	player.level = 3
	player.exp = 52
	for id in ["ember_blade", "hunter_vest", "silver_earring", "falcon_ring"]:
		_wear(player, id)
	await _step(170)   # 等地名横幅淡掉(它淡到一半时会透在人物属性窗口后面)
	await _press("toggle_character")
	await _step(6)
	await _shot("41_character_window_town")
	# 41c. 城镇里三个窗口都开着: 人物属性窗口压着左上角说明面板的后几行 -> 这几行收起来, 面板跟着变矮;
	#      技能窗口(上沿 277)和物品栏窗口(上沿 294)都不挨着左上角的面板, 右上角的城镇小地图也没被压到
	await _press("toggle_skills")
	await _press("toggle_inventory")
	await _step(6)
	await _mouse_move(Vector2(800.0, 200.0))
	await _shot("41c_three_windows_town")
	# 41d. 抓着人物属性窗口的标题把它拖到右上角: 压到了城镇小地图的面板 -> 面板里的内容收起来; 松开之后它贴着右上角(内容变长时往下长)
	var grab: Vector2 = UiWindow.find("character").handle.get_global_rect().position + Vector2(30.0, 12.0)
	await _drag_window(grab, Vector2(560.0, -100.0))
	Input.warp_mouse(_to_window(Vector2(800.0, 200.0)))   # 真实指针跟着挪开(别停在窗口的标题上)
	await _mouse_move(Vector2(800.0, 200.0))
	await _step(4)
	await _shot("41d_window_dragged_town")
	# 右键点标题 = 回到默认摆法(记在设置文件里的那一条也抹掉, 不带进后面几张)
	await _mouse_click(UiWindow.find("character").handle.get_global_rect().position + Vector2(30.0, 12.0), MOUSE_BUTTON_RIGHT)
	await _drop(main)

	# 42. 地牢里三个窗口同时开着: 技能窗口(左, 同 36)、人物属性窗口(中: 30 级, 四维按等级长了, 穿着带四维的装备, 狂暴开着 -> 防御一行的负数是红的)、
	#      物品栏(右); 互不遮挡。鼠标停在剑术大师上(提示框盖在最上面)
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	skills_ui = main.get_node("SkillUI")
	character_ui = main.get_node("CharacterUI")
	player.level = 30
	player.exp = 1234
	player.skills.add_sp(1300)   # 36 那几个技能要 720 SP, 狂暴另要战吼 5 级(已在) + 30
	for id in ["rising_slash", "triple_slash", "shockwave", "war_cry"]:
		_learn(player, id, 5)
	_learn(player, "basic_mastery", 3)
	_learn(player, "blade_storm", 5)
	_learn(player, "frenzy", 1)
	for id in ["zephyr_blade", "sky_cloak", "windfire_earring"]:
		_wear(player, id)
	on_bar = ["rising_slash", "triple_slash", "shockwave", "war_cry", "blade_storm"]
	for i in on_bar.size():
		player.skills.set_slot(i, on_bar[i])
	player.skills.set_slot(5, "frenzy")
	_pacify(main)
	battle.debug_draw = false
	player.mp = float(player.max_mp)
	Input.action_press("skill_6")   # 放狂暴: 8 秒, 防御 -5
	await _step(1)
	Input.action_release("skill_6")
	await _step(70)   # 等施放动作和 "SP +N" 飘字过去
	await _press("toggle_inventory")
	await _press("toggle_skills")
	await _press("toggle_character")
	await _step(6)
	await _mouse_move(skills_ui.tree_slot("blade_master").get_global_rect().get_center())
	await _shot("42_three_windows_dungeon")
	# 42b. 抓着技能窗口的标题把它拖到另外两个窗口上面: 按在哪个窗口上哪个就提到最前(它压着另外两个);
	#      它压到了左上角说明面板的后几行和右上角状态面板的左下角 -> 那几行收起来
	await _mouse_move(Vector2(200.0, 40.0))
	var skills_win: UiWindow = UiWindow.find("skills")
	grab = skills_win.handle.get_global_rect().position + Vector2(30.0, 12.0)
	await _drag_window(grab, Vector2(400.0, -120.0))
	Input.warp_mouse(_to_window(Vector2(200.0, 40.0)))
	await _mouse_move(Vector2(200.0, 40.0))
	await _step(4)
	await _shot("42b_window_dragged_dungeon")
	await _mouse_click(skills_win.handle.get_global_rect().position + Vector2(30.0, 12.0), MOUSE_BUTTON_RIGHT)
	await _drop(main)

	# 43. 升级的瞬间: 1 级差 5 点经验, 一剑砍死一只史莱姆(1 级的史莱姆给 5 点经验) -> 2 级: 脚下金色的光环、头顶 LEVEL UP 和 SP +100,
	#     经验条从 Lv.1 跳到 Lv.2 (下一级要 70)
	main = await _spawn_single()
	game = _game(main)
	player = game.player
	main.get_node("Battle").debug_draw = false
	player.exp = CharacterDB.exp_to_next(1) - CharacterDB.monster_exp(5, 1, 1)
	_spawn_monster_at(main, "slime", Vector2(720, 464), 13)
	player.global_position = Vector2(620, 464)
	player.facing = 1
	await _step(6)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	# 普通攻击 0.1 秒(第 6 帧)起判定生效: 这一剑砍中, 史莱姆死了, 经验到手。再过几帧光环扩开、飘字升起来的时候截图
	await _step(11)
	await _shot("43_level_up")
	await _step(60)
	await _drop(main)

	# 44. 装备等级不够: 1 级的人物把鼠标停在 6 级的疾行之靴上, 提示框里红字写明要 6 级、怎么操作
	main = await _spawn()
	main.get_node("Battle").debug_draw = false
	items = main.get_node("ItemUI")
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(items.slot_view(Inventory.Ref.bag("equipment", 1)).get_global_rect().get_center())
	await _shot("44_equip_level_tooltip")
	await _drop(main)

	# 44b. 猎鹰之戒(测试装备, 怪物不掉)的提示框: 施放速度 / 物理暴击率 / 魔法暴击率 / 暴击伤害 / 命中率 / 回避率
	main = await _spawn()
	main.get_node("Battle").debug_draw = false
	items = main.get_node("ItemUI")
	_game(main).player.inventory.add(ItemDB.item("falcon_ring"))
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(items.slot_view(_ref_of(_game(main).player.inventory, "falcon_ring")).get_global_rect().get_center())
	await _shot("44b_crit_ring_tooltip")
	await _drop(main)

	# 45. 从西巷的翠门走进去: 门还开在身后(压暗了), 大地图直接开在它通向的 Sylvana 的大陆地图上(选中它的第一个地牢);
	#     点了还没解锁的 Expert: 选不过去, 面板下面红字写要先通关 Normal
	main = await _spawn()
	game = _game(main)
	main.get_node("Battle").debug_draw = false
	world_map = main.get_node("WorldMapUI")
	town = game.place as PlaceMap
	west = _district_of_gate(town, "sylvana")
	town.jump_to(west.cell)
	await _step(130)
	game.player.global_position = west.arrival_at_portal("sylvana")
	game.player.facing = -1
	await _step(4)
	game.open_world_map("sylvana")
	await _step(4)
	await _mouse_click(world_map.chip(1).get_global_rect().get_center())
	await _shot("45_world_map_from_gate")
	await _drop(main)

	# 46. 大陆地图(Lv.15 的人物, 放大到 Strum): Skyvault Gallery 通关到勇士(图片的边框是紫的), 默认选中的是新解锁的王者(金色的难度块), 选中的是它(金框); 鼠标停在 Generator Core 的图片上(白框)。
	#     它自己要 Lv.15 并通关 Generator Core、大陆要 Lv.10 并完成过通塔的那个任务才开: 等级正好够、前面的通关记录和任务给上(世界地图上再往外的 Nordheim 还锁着)
	main = await _spawn()
	game = _game(main)
	main.get_node("Battle").debug_draw = false
	world_map = main.get_node("WorldMapUI")
	await _step(170)   # 等地名横幅淡掉
	game.player.level = 15
	game.cleared = {"tower_base": 1, "sealed_hall": 1, "tower_summit": 3}
	_finish_all_quests(main)
	await _press("toggle_world_map")
	await _step(2)
	await _mouse_click(world_map.area_center(WorldDB.area("strum")))
	await _mouse_click(world_map.marker_center(WorldDB.dungeon("tower_summit")))
	await _mouse_move(world_map.marker_center(WorldDB.dungeon("sealed_hall")))
	await _step(2)
	await _shot("46_world_map_hover")
	await _drop(main)

	# 47. 王者难度的 Tower Summit(16 个房间): 说明面板里名字下面写着难度; Boss 房(怪物 22 级)。
	#     它在配置里是锁着的(要 Lv.15 并通关 Sealed Hall): 和 _enter_dungeon 一样, 进去的那一下临时给够, 进去就改回来
	main = await _spawn()
	game = _game(main)
	battle = main.get_node("Battle")
	_unlock_all(main)
	await game.enter_dungeon(WorldDB.dungeon("tower_summit"), _layout(WorldDB.dungeon("tower_summit")), WorldDB.difficulty(3))
	game.player.level = 1
	game.cleared = {}
	await _settle(main)
	d = _dungeon(main)
	d.jump_to(d.layout.boss_cell)
	await _step(2)
	_pacify(main)
	battle.debug_draw = false
	await _step(2)
	await _shot("47_dungeon_king")
	await _drop(main)

	# 11g ~ 11i / 15e. 刷怪的进阶: 大房间按单元分堆、远程怪站后半边、精英房 = 2 只精英 + 小怪
	await _capture_spawn_layout()

	# 11j ~ 11l. 地城生成的改进: 小地城不再兜底、大房间里的障碍 / 留空 / 堆
	await _capture_dungeon_generation()

	# 55 ~ 55h. 系统菜单和选项窗口(Esc; 中文的三张在 _capture_zh 里)
	await _capture_menu()

	# 48~53. 中文
	await _capture_zh()

	await Sound.quit(get_tree(), 0)   # 先把声音停了再退(退出时不报音频对象泄漏)

## 40b ~ 40f. 技能放出去的东西(单房间布局): 飞行物 / 持续区域和它留下的减益 / 召唤物 / 空中技能, 最后一张开着调试绘制
## 17o ~ 17t. 近身判定(普攻 / 技能 / 怪物的招的普通判定段)= 放出去的一个不动的判定区(Strike, 静止的弹幕): 判定窗口一到, 在施放者脚边出现一块
## 按技能特效颜色画的判定区, 活到窗口结束, 期间不跟着人走(前冲 / 下落都不跟); 出招中身体的包围盒冻在出招那一刻, 挥出去的武器不算。
## 单房间布局
func _capture_strike() -> void:
	var lane := 416.0
	# 17o. 人物的第一段普攻打在食人魔身上: 判定区画在人物脚前(不开调试绘制; 挥砍的弧光照旧)
	var main := await _spawn_single()
	var player := _game(main).player
	main.get_node("Battle").debug_draw = false
	_spawn_monster_at(main, "ogre", Vector2(470, lane), 2000)
	player.global_position = Vector2(400, lane)
	player.facing = 1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(11)   # 判定区放出来、已经命中, 人物在顿帧里
	await _shot("17o_strike")
	await _step(40)
	await _drop(main)

	# 17p. 同一个镜头开着调试绘制: 青色的包围盒是出招那一刻冻住的身体(剑伸到框外去了), 红色 = 判定区
	main = await _spawn_single()
	player = _game(main).player
	_spawn_monster_at(main, "ogre", Vector2(470, lane), 2000)
	player.global_position = Vector2(400, lane)
	player.facing = 1
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(15)   # 命中之后的顿帧里判定区还在; 剑抡到身前, 伸出了包围盒
	await _shot("17p_strike_debug")
	await _step(40)
	await _drop(main)

	# 17q. 跑攻(前冲 420 px/s): 判定区留在起手的地方, 人已经冲到它前头(开着调试绘制)
	main = await _spawn_single()
	player = _game(main).player
	_spawn_monster_at(main, "ogre", Vector2(540, lane), 2000)
	player.global_position = Vector2(400, lane)
	player.facing = 1
	await _step(4)
	await _double_tap("move_right")
	await _step(4)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(8)
	Input.action_release("move_right")
	await _shot("17q_strike_dash_debug")
	await _step(70)
	await _drop(main)

	# 17r / 17s. 怪物(食人魔)的普攻也是它: 判定区画在它脚前(17r 清版); 17s 开着调试绘制: 绿色的包围盒是出招那一刻冻住的, 狼牙棒抡到了框外
	for debug in [false, true]:
		main = await _spawn_single()
		player = _game(main).player
		main.get_node("Battle").debug_draw = debug
		player.max_hp = 5000
		player.hp = 5000
		var ogre := _spawn_monster_at(main, "ogre", Vector2(600, lane), 2000)
		player.global_position = Vector2(520, lane)
		player.facing = 1
		await _step(4)
		ogre.facing = -1
		ogre.start_attack(ogre.attack)
		await _step(20)   # 0.26 秒判定区放出来、打中人物, 怪物在顿帧里
		await _shot("17s_strike_monster_debug" if debug else "17r_strike_monster")
		await _step(60)
		await _drop(main)

	# 17t. 空中攻击: 判定区停在放出来那一刻的高度, 人往下落(开着调试绘制; 站在靠前的格子上, 跳起来也不被上面两块面板挡住)
	main = await _spawn_single()
	player = _game(main).player
	player.global_position = Vector2(400, 560)
	player.facing = 1
	await _step(4)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(21)   # 过了最高点
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(6)
	await _shot("17t_strike_air_debug")
	await _step(70)
	await _drop(main)

func _capture_objects() -> void:
	# 40b. 飞行物(飞刃): 刀已经离手、拖着尾迹飞到半路, 前面一排怪; Q 格子在冷却
	var main := await _spawn_single()
	var player := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	player.level = 30
	player.skills.add_sp(100)
	player.skills.learn("flying_blade", player.level)
	player.skills.set_slot(0, "flying_blade")
	_spawn_monster_at(main, "slime", Vector2(780, 464), 500)
	_spawn_monster_at(main, "ogre", Vector2(840, 520), 500)
	player.global_position = Vector2(420, 464)
	player.facing = 1
	await _step(76)   # 等 "SP +100" 飘走
	_pin_random(4002)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	# 0.14 秒那一下放出来(第 9 帧), 再飞 8 帧: 刀在人物和怪之间
	await _step(17)
	await _shot("40b_projectile")
	await _step(60)
	await _drop(main)

	# 40c. 持续区域(灼光斩): 人物前面的地上一块烧着的椭圆, 刚结算了第一下: 里面的史莱姆被烫得直闪, 头顶飘着减益的名字
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.level = 30
	player.skills.add_sp(100)
	player.skills.learn("searing_ground", player.level)
	player.skills.set_slot(0, "searing_ground")
	_spawn_monster_at(main, "slime", Vector2(545, 470), 500)
	_spawn_monster_at(main, "slime", Vector2(500, 440), 500)
	player.global_position = Vector2(400, 464)
	player.facing = 1
	await _step(76)   # 等 "SP +100" 飘走
	_pin_random(4003)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(15)   # 0.2 秒那一下开出来并结算(第 12 帧), 再走两帧: 减益的名字刚飘起来
	await _shot("40c_field_debuff")
	await _step(60)
	await _drop(main)

	# 40d. 召唤物(幻影分身): 两只分身站在人物这边, 各自上去打一只怪(右边那只正对着食人魔出手, 左边那只奔史莱姆去); 头顶不挂信息
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.level = 30
	player.skills.add_sp(100)
	player.skills.learn("phantom_double", player.level)
	player.skills.set_slot(0, "phantom_double")
	_spawn_monster_at(main, "ogre", Vector2(720, 464), 3000)
	player.global_position = Vector2(540, 464)
	player.facing = 1
	await _step(76)   # 等 "SP +100" 飘走
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(46)   # 0.2 秒那一下召出来(第 12 帧), 它走到食人魔跟前(两只都是朝着最近的怪去, 所以第二只要等它走开再放)
	_spawn_monster_at(main, "slime", Vector2(400, 464), 500)   # 人物左边: 对第二只分身来说这是最近的
	player.skills._cooldowns.clear()   # 冷却没过, 第二只直接从技能数据里召
	player._release(SkillDB.attack(SkillDB.skill("phantom_double"), 1))
	await _step(16)
	await _shot("40d_summons")
	await _drop(main)

	# 40e. 空中技能(飞刃, hover): 跳到半空放的, 人物停在空中出招, 刀贴着他脚底的高度飞出去
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.level = 30
	player.skills.add_sp(100)
	player.skills.learn("flying_blade", player.level)
	player.skills.set_slot(0, "flying_blade")
	_spawn_monster_at(main, "ogre", Vector2(800, 464), 500)
	player.global_position = Vector2(420, 464)
	player.facing = 1
	await _step(76)   # 等 "SP +100" 飘走
	_pin_random(4005)
	Input.action_press("jump")
	await _step(1)
	Input.action_release("jump")
	await _step(9)
	Input.action_press("skill_1")
	await _step(1)
	Input.action_release("skill_1")
	await _step(12)   # 放出来(第 9 帧)之后再飞 3 帧: 刀在人物前面一点, 人还悬着
	await _shot("40e_air_cast")
	await _step(90)
	await _drop(main)

	# 40f. 调试绘制: 飞行物的判定框(跟着它走)、持续区域的椭圆(虚线)和它每一下的判定(外接矩形)
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	player.level = 30
	_spawn_monster_at(main, "slime", Vector2(545, 470), 500)
	_spawn_monster_at(main, "slime", Vector2(500, 440), 500)
	player.global_position = Vector2(400, 464)
	player.facing = 1
	await _step(4)
	_pin_random(4006)
	player._release(SkillDB.attack(SkillDB.skill("flying_blade"), 1))
	player._release(SkillDB.attack(SkillDB.skill("searing_ground"), 1))
	await _step(5)
	await _shot("40f_objects_debug")
	await _step(40)
	await _drop(main)

## 40g ~ 40l. 怪物的招(单房间布局): 两段的普攻、首领按距离 / 冷却出的技能(头顶飘技能名)、远程怪吐飞行物、脚下的持续区域和留在人物身上的减益、
## 魔法型的怪留下的减速, 最后一张开着调试绘制(旋风斩的判定框、飞行中的石头、震地的区域)
func _capture_monster_moves() -> void:
	# 人物头顶的飘字从头顶上方 36 px 往上飘: 站在上面几格会被左上 / 右上两个面板挡住, 这几张都摆在最下面两条格上
	var lane := 580.0
	# 40g. 两段的普攻(利刃史莱姆): 一招先后两下, 第二下刚落在人物身上
	var main := await _spawn_single()
	var player := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(660.0, lane)
	var blade := _spawn_monster_at(main, "blade_slime", Vector2(700.0, lane))
	blade.facing = -1
	var strikes := [0]
	player.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: strikes[0] += 1)
	blade.start_attack(blade.attack)
	await _until(func() -> bool: return strikes[0] >= 2, 90)
	await _step(3)
	await _shot("40g_monster_multihit")
	await _step(60)
	await _drop(main)

	# 40h. 首领(战争领主)出旋风斩: 人物在跟前, 别的招压着冷却; 第一下落在人物身上, 头顶飘着技能名。
	# 它太高了(画面 235 px), 技能名飘在屏幕上面两个面板之间那一条里, 所以站在 x = 634、最下面一条格上
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(564.0, 588.0)
	var lord := _spawn_monster_at(main, "ogre_warlord", Vector2(634.0, 588.0))
	lord.rank = Monster.Rank.BOSS
	lord.attack_range = 0.0
	lord._skill_cooldowns = PackedFloat32Array([0.0, 99.0, 99.0])
	strikes = [0]
	player.hit_taken.connect(func(_t: Entity, _a: Entity, _h: Hitbox) -> void: strikes[0] += 1)
	lord.ai_enabled = true
	await _until(func() -> bool: return strikes[0] >= 1, 60)
	await _shot("40h_monster_whirlwind")
	await _step(120)
	await _drop(main)

	# 40i. 远程怪(孢子史莱姆): 人物在 400 px 外, 它吐出一颗孢子弹, 飞到半路
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(400.0, lane)
	var spore := _spawn_monster_at(main, "spore_slime", Vector2(800.0, lane))
	spore.ai_enabled = true
	await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	await _step(14)
	await _shot("40i_monster_shot")
	await _step(90)
	await _drop(main)

	# 40j. 孢子爆发: 人物贴着它, 它在脚下开一片区域; 人物被孢子缠身(攻击力下降), 头顶飘着减益的名字。
	# 开出来那一下就结算, 减益的名字刚开始往上飘: 早几帧拍, 不然飘到面板后面去了
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(760.0, lane)
	spore = _spawn_monster_at(main, "spore_slime", Vector2(860.0, lane))
	spore._skill_cooldowns = PackedFloat32Array([99.0, 0.0])
	spore.ai_enabled = true
	await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	await _step(12)
	await _shot("40j_monster_field")
	await _step(60)
	await _drop(main)

	# 40k. 魔法型的怪(咒术史莱姆): 咒术弹打中人物, 留下 4 秒的减速(头顶飘 Hexed)
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(700.0, lane)
	var hex_ := _spawn_monster_at(main, "hex_slime", Vector2(850.0, lane))
	hex_.attack_range = 0.0
	hex_.ai_enabled = true
	await _until(func() -> bool: return player.debuffs.has("Hexed"), 120)
	await _step(4)
	await _shot("40k_monster_hex")
	await _step(60)
	await _drop(main)

	# 40l. 调试绘制: 旋风斩的判定框(怪物身上, 0.15 秒起生效)、飞行中的石头、震地开出来的区域(椭圆)。
	# 人物站远一点: 石头飞到半路(第 11 帧), 还没打着他, 也不在震地区域的里头
	main = await _spawn_single()
	player = _game(main).player
	player.global_position = Vector2(480.0, lane)
	lord = _spawn_monster_at(main, "ogre_warlord", Vector2(760.0, lane))
	lord.facing = -1
	lord._release(lord.skills[2])
	lord._release(lord.skills[1])
	lord.start_attack(lord.skills[0])
	await _step(9)
	await _shot("40l_monster_debug")
	await _step(60)
	await _drop(main)

## 40m ~ 40q / 41b / 44c. 属性强化 / 抗性、异常状态(单房间布局): 怪物头顶的状态图标和名字、人物中了眩晕 / 冰冻 / 束缚 + 灼烧、
## 火属性的技能打在两种带属性的怪身上; 人物属性窗口里的属强 / 属抗 / 异常抗性; 带属强的装备的提示框
func _capture_ailments() -> void:
	# 人物头顶的飘字从头顶上方 36 px 往上飘: 站在上面几格会被左上 / 右上两个面板挡住, 这几张都摆在最下面两条格上
	var lane := 580.0
	# 40m. 怪物头顶的状态图标: 一排五只怪分别带着灼烧 / 中毒 / 出血 / 眩晕 / 束缚 + 减益, 身上染着那一种异常的颜色, 头顶飘着中招的名字;
	#      持续伤害的每一跳飘一个它颜色的小数字(刚掉了一跳); 鼠标停在最后一只上, 图标下面写出名字和还剩几秒
	var main := await _spawn_single()
	var player := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	await _ailment_row(main)
	await _shot("40m_status_icons")
	Input.warp_mouse(_to_window(Vector2(760.0, 540.0)))   # 鼠标挪回去(12b 之后它一直停在这儿)
	await _drop(main)

	# 40n. 人物中了眩晕(余烬史莱姆的烈焰冲撞): 受击硬直过了、人站着动不了, 头顶转着星星、飘着大号的 Stun, 右上角的状态面板写着 stunned,
	#      物品栏上方的状态条上多了一个状态图标(还剩几秒)
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(660.0, lane)
	var ember := _spawn_monster_at(main, "ember_slime", Vector2(620.0, lane))
	ember.facing = 1
	await _step(2)   # 包围盒要等一帧才跟到新位置
	_land_on_player(battle, player, ember, ember.skills[1])
	await _step(24)
	await _shot("40n_player_stunned")
	await _step(90)
	await _drop(main)

	# 40o. 人物被冰冻(霜冻史莱姆的冰冻弹): 动画停在站立的那一帧、染成冰蓝色, 状态面板写着 frozen, 状态条上是冰冻的图标
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(660.0, lane)
	var frost := _spawn_monster_at(main, "frost_slime", Vector2(632.0, lane))
	frost.facing = 1
	await _step(2)   # 包围盒要等一帧才跟到新位置
	_land_on_player(battle, player, frost, frost.skills[0])
	await _step(24)
	await _shot("40o_player_frozen")
	await _step(90)
	await _drop(main)

	# 40p. 人物被束缚 + 灼烧: 余烬史莱姆的普攻留下灼烧(每一跳掉血、飘一个小数字), 霜冻史莱姆的寒冰束缚把人定在原地(紫色, 站着、手能动);
	#      状态面板写着 rooted, 状态条上两个图标(还剩几秒)
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(660.0, lane)
	ember = _spawn_monster_at(main, "ember_slime", Vector2(620.0, lane))
	ember.facing = 1
	await _step(2)   # 包围盒要等一帧才跟到新位置
	_land_on_player(battle, player, ember, ember.attack)
	# 束缚是霜冻史莱姆的招上的: 它站在旁边(场地只有 8 格, 再往后站会被挤回最后一格)
	frost = _spawn_monster_at(main, "frost_slime", Vector2(560.0, 584.0))
	frost.facing = 1
	await _step(20)
	player.apply_ailment({"kind": "root", "chance": 100.0, "time": 2.5}, frost)   # 寒冰束缚是持续区域(没有判定框): 直接上, 补发一次中招的信号
	battle.ailment_applied.emit(player, "root", frost)
	await _step(14)   # 灼烧的第一跳刚掉
	await _shot("40p_player_rooted_burning")
	await _step(90)
	await _drop(main)

	# 40q. 火属性的技能(火焰斩): 26 级的人物穿着加火属强的装备(火属强 25), 一记火焰斩打在抗火的余烬史莱姆和不抗火的霜冻史莱姆身上;
	#      伤害数字、火色的斩击特效, 史莱姆身上还挂着一半几率上的灼烧
	main = await _spawn_single()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.level = 26
	for id in ["ember_blade", "flame_stone", "relic_band"]:
		_wear(player, id)
	# 两只怪都要和人物同格(脚底的 y 在 528 ~ 591 之间, 格高 64)、都在判定框里(人物前面 5 ~ 230 px); 一前一后(差 52)、一左一右(差 140):
	# 头顶的名字、伤害数字才不叠在一起。人物站在说明面板的右边(人物 288 高, 站在它后面的话头整个被盖住)
	player.global_position = Vector2(640.0, lane)
	player.facing = 1
	ember = _spawn_monster_at(main, "ember_slime", Vector2(750.0, 588.0), 5000)
	frost = _spawn_monster_at(main, "frost_slime", Vector2(890.0, 536.0), 5000)
	await _step(2)
	player.start_attack(SkillDB.attack(SkillDB.skill("flame_slash"), 1))
	await _step(28)   # 判定从 0.16 秒起; 顿帧 3 帧、受击的闪白再退 0.2 秒: 这时候闪白刚过(看得到灼烧的染色), 伤害数字和名字还在
	await _shot("40q_flame_slash")
	await _step(60)
	await _drop(main)

	# 41b. 人物属性窗口里的属强 / 属抗 / 异常抗性(城镇): 26 级, 穿着余烬之刃(火属强 +10)、星蓝宝石(冰属强 +12、火抗 +10)、风火耳环(光属强 +8)、
	#      女巫挂坠(暗属强 +10、光抗 +10)、精炼锁甲(冰抗 +15)、墓穴长裤(暗抗 +10)、遗迹护腕(异常抗性 +20):
	#      主表最后多一行异常抗性, 下面是属强 / 属抗两列(四种属性各一行, 括号里是加成)。窗口比原来高了约 100, 上沿压进左上角的说明面板
	main = await _spawn()
	player = _game(main).player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.level = 26
	for id in ["ember_blade", "star_sapphire", "windfire_earring", "witch_pendant", "tempered_chain", "grave_trousers", "relic_band"]:
		_wear(player, id)
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_character")
	await _step(6)
	await _shot("41b_character_elements")
	await _drop(main)

	# 44c. 带属强 / 属抗的装备(星蓝宝石)的提示框: 冰属性强化 +12、火属性抗性 +10
	main = await _spawn()
	main.get_node("Battle").debug_draw = false
	var items: CanvasLayer = main.get_node("ItemUI")
	player = _game(main).player
	player.inventory.add(ItemDB.item("star_sapphire"))
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(items.slot_view(_ref_of(player.inventory, "star_sapphire")).get_global_rect().get_center())
	await _shot("44c_element_gear_tooltip")
	await _drop(main)

## 一排带着异常状态的怪(40m / 51d): 灼烧 / 中毒 / 出血 / 眩晕 / 束缚 + 减益, 鼠标停在最后一只上。hurt_player = true 时人物也中一记眩晕
## (右上角的状态面板跟着写出来)。飘字和图标都是每帧画的: 摆好之后当场拍
func _ailment_row(main: Node2D, hurt_player := false) -> void:
	var player := _game(main).player
	var battle: BattleSpace = main.get_node("Battle")
	var lane := 580.0
	player.max_hp = 5000
	player.hp = 5000
	player.global_position = Vector2(640.0, 400.0)
	var row := [
		["ember_slime", 150.0, {"kind": "burn", "chance": 100.0, "time": 8.0, "damage": 10.0}],
		["slime", 380.0, {"kind": "poison", "chance": 100.0, "time": 8.0, "damage": 10.0}],
		["ogre", 610.0, {"kind": "bleed", "chance": 100.0, "time": 8.0, "damage": 10.0}],
		["slime", 840.0, {"kind": "stun", "chance": 100.0, "time": 8.0}],
		["frost_slime", 1070.0, {"kind": "root", "chance": 100.0, "time": 8.0}],
	]
	var last: Monster = null
	for s in row:
		var m := _spawn_monster_at(main, s[0], Vector2(s[1], lane), 5000)
		m.apply_ailment(s[2], player)
		if s[2]["kind"] == "root":
			m.apply_debuff({"name": "Hexed", "time": 8.0, "stats": {"move_speed": -30.0}}, player)
			last = m
		battle.ailment_applied.emit(m, str(s[2]["kind"]), player)   # 直接上的不走结算: 补发一次, 头顶飘中招的名字
	await _step(26)
	if hurt_player:
		var ember := _spawn_monster_at(main, "ember_slime", Vector2(700.0, 400.0))
		ember.facing = -1
		_land_on_player(battle, player, ember, ember.skills[1])
	await _step(6)   # 到了持续伤害的第一跳(0.5 秒): 头顶飘着它颜色的小数字; 怪物中招时飘的名字已经淡得快没了(鼠标停上去看名字)
	# 怪物头顶的悬停看的是鼠标的真实位置(get_global_mouse_position), 合成的移动事件不算: 把鼠标真的挪过去(同 12b)
	Input.warp_mouse(_to_window(Vector2(last.global_position.x, last.global_position.y - 10.0)))
	await _step(6)   # 系统把这次移动送回来要一两帧

## monster 的一招(直接拿它的判定框结算一次, 不走出招的动作)打在人物身上, 人物不被击退
func _land_on_player(battle: BattleSpace, player: Player, monster: Monster, move: AttackDef) -> void:
	var boxes: Array[Hitbox] = [Hitbox.new(monster, move)]
	battle._resolve(boxes, monster.arena, true)
	player.knockback = Vector2.ZERO


## 11g ~ 11i / 15e. 刷怪的进阶: 一个测试用的地牢(起点(0, 0), 右边是 3 x 2 的大房间、上面是一格的精英房、左边是 3 x 2 的 Boss 房——
## 门按锚格算(任务 62), 3 x 2 的大房间挨着两头的门长不宽, 所以 Boss 房挨着起点房: 起点 ↔ 大房间、起点 ↔ 精英房、起点 ↔ Boss 房),
## 每个单元 200 怪物值。大房间里怪按单元分堆(一个单元一堆; 11g / 11h 缩小了拍整个房间, 两个面板先藏起来);
## 远程怪站在自己那一堆的后半边(11i 近看下面一排的一堆, 开着调试绘制); 精英房固定 2 只精英 + 照普通房间取的小怪(15e)
func _capture_spawn_layout() -> void:
	var allow := func(id: String, from := 0.0) -> GameData.SpawnDef:
		var s := GameData.SpawnDef.new()
		s.id = id
		s.from = from
		return s
	var def := GameData.DungeonDef.new("capture_packs", "Capture Packs", 1, 3)
	def.monsters = [allow.call("slime"), allow.call("spore_slime"), allow.call("ogre", 0.35)]
	def.elites = [allow.call("ogre")]
	def.elite_count = Vector2i(2, 2)
	def.monster_budget = 200
	def.boss = "ogre_boss"
	def.boss_minions = [allow.call("slime")]
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i.ZERO), RoomDef.new(Vector2i(1, 0), Vector2i(3, 2), RoomDef.Kind.NORMAL, Vector2i.ZERO),
		RoomDef.new(Vector2i(-3, -1), Vector2i(3, 2), RoomDef.Kind.BOSS, Vector2i(2, 0)),
		RoomDef.new(Vector2i(0, -1), Vector2i.ONE, RoomDef.Kind.ELITE),
	], Vector2i.ZERO, Vector2i(-3, -1))
	layout.rng_seed = 3
	var main := await _spawn()
	var game := _game(main)
	var battle := main.get_node("Battle")
	var hud: CanvasLayer = main.get_node("HUD")
	var d := await _enter_dungeon(main, def, layout)
	# 11g. 3 x 2 的大房间: 怪一进来就定住(AI 关掉), 还站在出生的地方 —— 一个单元一堆。镜头缩到正好装下整个房间;
	#      左上 / 右上两个面板先藏起来(不然盖住上面一排单元), 拍完 11h 再放回来
	d.jump_to(Vector2i(2, 0))
	_pacify(main)   # 先定住再推帧: 怪要站在刷出来的那一刻的位置上(推过帧它们已经按随机方向逛开几像素了)
	await _step(2)
	_move_to(d, d.room.center)
	d.camera.zoom = Vector2.ONE / 3.0
	battle.debug_draw = false
	hud.set_panels_hidden(true)   # 三块面板整个收起来(显不显示 HUD 每帧都在定, 不能从这儿直接改 visible)
	await _step(4)
	await _shot("11g_room_packs")
	# 11h. 开着调试绘制: 淡蓝色的框是每一堆的范围
	battle.debug_draw = true
	await _step(1)
	await _shot("11h_room_packs_debug")
	d.camera.zoom = Vector2.ONE
	hud.set_panels_hidden(false)
	# 11i. 近看下面一排里的一堆(上面一排的那几堆在镜头里被两个面板盖着): 有远程的孢子史莱姆的堆里站得最靠下的那一堆。
	# 淡蓝色的框(调试绘制)是这一堆的范围: 远程的孢子史莱姆站在框的上一半(靠后墙), 史莱姆 / 食人魔前后都有。
	# 人物站在这一堆右边的空地上, 镜头跟过来
	var best := -1
	var best_key := Vector3i(-1, -1, -1)
	for i in d.room.packs.size():
		var mine: Rect2 = d.room.packs[i]
		if mine.get_center().y < d.room.center.y:
			continue   # 只看下面一排
		var n := 0
		var ranged := 0
		for k in d.room.pack_of.size():
			if d.room.pack_of[k] == i:
				n += 1
				ranged += 1 if d.room.monsters[k].def.id == "spore_slime" else 0
		var key := Vector3i(ranged, int(mine.get_center().y), n)   # 先比远程怪几只, 再比站得低不低, 最后比怪多不多
		if key > best_key:
			best_key = key
			best = i
	var pack: Rect2 = d.room.packs[best]
	var ground: Rect2 = d.room.arena.ground_rect()
	var stand := Vector2(pack.end.x + 90.0, pack.get_center().y + 40.0)
	stand.x = clampf(stand.x, ground.position.x + 80.0, ground.end.x - 80.0)
	stand.y = clampf(stand.y, ground.position.y + 40.0, ground.end.y - 40.0)
	_move_to(d, d.room.to_global(stand))
	game.player.facing = -1
	await _step(4)
	await _shot("11i_pack_ranged")
	await _drop(main)

	# 15e. 精英房 = 固定 2 只精英(地牢的 elite_count: 2)+ 照普通房间取的小怪(房间的怪物值全给小怪: 200 = 10 只史莱姆)。
	#      两只精英绿名、一直显示, 进房间时报一下名字; 右上角的怪物值比房间的多出两只精英的 100
	var plain := GameData.DungeonDef.new("capture_elite_pair", "Capture Elite Pair", 1, 3)
	plain.monsters = [allow.call("slime")]
	plain.elites = [allow.call("ogre")]
	plain.elite_count = Vector2i(2, 2)
	plain.monster_budget = 200
	main = await _spawn()
	layout.rng_seed = 14   # 这个种子下两只精英都站在房间的下半截, 头顶的绿名不被上面两个面板挡住
	d = await _enter_dungeon(main, plain, layout)
	d.jump_to(Vector2i(0, -1))
	_pacify(main)
	await _step(2)
	main.get_node("Battle").debug_draw = false
	await _step(4)
	await _shot("15e_elite_room_pair")
	await _drop(main)

## 11j ~ 11l. 地城生成的改进。
## 11j. 3 个房间的地城, 8 x 6 的网格: 以前有一成多退回兜底的长法(起点房 / Boss 房不一定只有一扇门), 现在是
##      起点房 → 中间的房间 → Boss 房, 贴着网格相对的两条边(日志里印着布局)
func _capture_dungeon_generation() -> void:
	var allow := func(id: String, from := 0.0) -> GameData.SpawnDef:
		var s := GameData.SpawnDef.new()
		s.id = id
		s.from = from
		return s
	var small := GameData.DungeonDef.new("capture_small", "Capture Small", 1, 3, Vector2i(8, 6))
	small.monsters = [allow.call("slime"), allow.call("ogre", 0.35)]
	small.boss = "ogre_boss"
	small.boss_minions = [allow.call("slime")]
	var main := await _spawn()
	var d := await _enter_dungeon(main, small, _layout(small))
	await _step(4)
	await _shot("11j_small_dungeon")
	await _drop(main)

	#   S333.    起点(0, 0), 右边是 3 x 3 的大房间(上下都挨着一格的房间), 再往右一格是去 Boss 房的过道
	#    333      门按锚格算(任务 62): 大房间的锚格在左上角, 门是起点房那一扇和上面那一排的中间一扇(过道 / Boss 房 / 精英房是另拍的, 这儿只拍大房间)
	#   E333BBB
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i.ZERO), RoomDef.new(Vector2i(1, 0), Vector2i(3, 3), RoomDef.Kind.NORMAL, Vector2i.ZERO), RoomDef.new(Vector2i(5, 2), Vector2i(3, 2), RoomDef.Kind.BOSS),
		RoomDef.new(Vector2i(0, 2), Vector2i.ONE, RoomDef.Kind.ELITE), RoomDef.new(Vector2i(4, 1)), RoomDef.new(Vector2i(4, 2)),
	], Vector2i.ZERO, Vector2i(5, 2))
	for x in range(1, 4):
		layout.add_room(RoomDef.new(Vector2i(x, -1)))
		layout.add_room(RoomDef.new(Vector2i(x, 3)))
	layout.rng_seed = 3
	var def := GameData.DungeonDef.new("capture_big", "Capture Big", 1, 6)
	def.monsters = [allow.call("slime"), allow.call("spore_slime"), allow.call("ogre", 0.35)]
	def.elites = [allow.call("ogre")]
	def.boss = "ogre_boss"
	def.boss_minions = [allow.call("slime")]
	main = await _spawn()
	var game := _game(main)
	var battle := main.get_node("Battle")
	var hud: CanvasLayer = main.get_node("HUD")
	d = await _enter_dungeon(main, def, layout)
	# 11k / 11l. 3 x 3 的大房间: 镜头缩到正好装下整个房间, 左上 / 右上两个面板先藏起来(不然盖住上面一排单元)。
	#      怪一进来就定住(AI 关掉), 还站在出生的地方
	d.jump_to(Vector2i(2, 0))
	_pacify(main)   # 先定住再推帧: 怪要站在刷出来的那一刻的位置上
	await _step(2)
	_move_to(d, d.room.center)
	d.camera.zoom = Vector2.ONE / 3.0
	battle.debug_draw = false
	hud.set_panels_hidden(true)   # 三块面板整个收起来(显不显示 HUD 每帧都在定, 不能从这儿直接改 visible)
	await _step(4)
	await _shot("11k_big_room_obstacles")
	# 11l. 开着调试绘制: 淡紫色的框 = 每扇门内侧的留空(按房间的大小放大), 淡蓝色的框 = 怪物的堆, 橙色 = 障碍
	battle.debug_draw = true
	await _step(1)
	await _shot("11l_big_room_keep_outs")
	print("big room: %d obstacles, %d packs, %d monsters" % [_obstacles_of(d.room), d.room.packs.size(), d.room.monsters.size()])
	await _drop(main)

## 这个房间里摆了几块障碍
func _obstacles_of(room: Room) -> int:
	var n := 0
	for node in room.world.get_children():
		if node is Obstacle:
			n += 1
	return n

## 55 ~ 55h. 系统菜单(Esc)和选项窗口: 菜单、两页、改键(等着按键 / 冲突交换)、地牢里返回角色选择的确认框、指令放技能回的 MP、改了键之后的键帽。
## 中文的三张(55i ~ 55k)在 _capture_zh 里
func _capture_menu() -> void:
	# 55. 城镇的广场里按 Esc: 系统菜单(压暗, 人物锁着)
	var main := await _spawn()
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 鼠标别停在小地图上
	await _step(130)   # 等地名横幅淡掉
	var sys: SystemUI = main.get_node("SystemUI")
	await _press("ui_cancel")
	await _step(2)
	await _mouse_move(MENU_IDLE)   # 别停在按钮上
	await _shot("55_system_menu")
	# 55b. 选项的 Game 页: 语言(当前的金字)、两个开关和它们下面的说明
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("55b_options_game")
	# 55c. Keys 页: 每个动作两格键位, 空格位是 —
	await _mouse_click(sys.tab_button(1).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("55c_options_keys")
	# 55d. 点了攻击的第一格: 等着按键(那一格写 ..., 状态行写着按哪个键取消)
	await _mouse_click(sys.key_button("attack", 0).get_global_rect().get_center())
	await _mouse_move(MENU_IDLE)
	await _shot("55d_key_capture")
	# 55e. 按 I: 攻击和物品栏的键交换(物品栏那一格换成 J), 状态行写着和谁交换了
	await _key_tap(KEY_I)
	await _step(2)
	await _shot("55e_key_swapped")
	# 55h. 关掉菜单: 说明面板里的键帽跟着换(攻击 I、物品栏 J); 拍完恢复默认, 后面的截图还是默认的键
	await _press("ui_cancel")
	await _press("ui_cancel")
	await _step(4)
	await _shot("55h_rebound_help")
	Settings.reset_keys()
	await _drop(main)
	# 55f. 地牢里返回角色选择: 先确认(多一句"现在这一趟不要了")
	main = await _spawn()
	battle = main.get_node("Battle")
	await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	battle.debug_draw = false
	sys = main.get_node("SystemUI")
	await _step(130)   # 等地名横幅淡掉
	await _press("ui_cancel")
	await _step(2)
	await _mouse_click(sys.menu_button(1).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("55f_leave_dungeon")
	await _drop(main)
	# 55g. 用指令放技能(点一下 ↑ 再按 J = 升龙斩): 头上飘 +2 MP(3 级的升龙斩要 10 MP, 回 20%)
	main = await _spawn_single()
	var player: Player = _game(main).player
	main.get_node("Battle").debug_draw = false
	player.level = 12
	player.skills.sp_total += 50   # 不走 add_sp: 那样头上会飘一行 SP +50, 压住要拍的 +2 MP
	_learn(player, "rising_slash", 3)
	_spawn_monster_at(main, "slime", Vector2(720, 464), 500)
	player.global_position = Vector2(620, 464)
	player.facing = 1
	player.mp = float(player.max_mp) - 12.0
	await _step(6)
	Input.action_press("move_up")
	await _step(1)
	Input.action_release("move_up")
	await _step(1)
	Input.action_press("attack")
	await _step(1)
	Input.action_release("attack")
	await _step(10)
	await _shot("55g_command_refund")
	await _step(80)
	await _drop(main)

## 48~53. 按 F2 换成简体中文之后的几个场景: 检查中文能显示、没有漏翻的地方。拍完换回英文
func _capture_zh() -> void:
	# 48. 城镇的广场: 按 F2 的那一刻, 屏幕中央的横幅报出新语言; 说明面板 / 状态面板已经是中文
	var main := await _spawn()
	var game := _game(main)
	var town := game.place as PlaceMap
	var battle: BattleSpace = main.get_node("Battle")
	battle.debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 鼠标别停在小地图上(前面的截图把它挪到哪儿它就还在哪儿)
	await _step(130)   # 等地名横幅淡掉
	await _press("switch_language")
	await _step(8)
	await _shot("48_zh_town_square")
	# 49. 西巷: 城门上的门牌(区域名 + 等级范围), NPC 头顶的名字; 小地图的面板里是中文的街区名和"城门 / 商店"两行
	var west := _district_of_gate(town, "sylvana")
	town.jump_to(west.cell)
	await _step(130)
	game.player.global_position = west.arrival_at_portal("sylvana")
	game.player.facing = -1
	await _step(4)
	await _shot("49_zh_town_west_lane")
	# 50. 大地图(放大到翠郁大陆): 孢子温室通关过普通, 点了还没解锁的勇士 -> 红字提示
	var world_map: WorldMapUI = main.get_node("WorldMapUI")
	game.cleared["forest_trail"] = 1
	await _press("toggle_world_map")
	await _step(4)
	await _mouse_click(world_map.area_center(WorldDB.area("sylvana")))
	await _step(4)
	await _mouse_click(world_map.chip(2).get_global_rect().get_center())
	await _shot("50_zh_world_map")
	await _drop(main)
	# 51. 地牢: 左上的说明、右上的状态面板(分格 / 命中统计 / 小地图)、左下的命中规则
	main = await _spawn()
	battle = main.get_node("Battle")
	await _enter_dungeon(main, WorldDB.dungeon("forest_trail"), _layout(WorldDB.dungeon("forest_trail")))
	battle.debug_draw = false
	await _step(4)
	await _shot("51_zh_dungeon")
	await _drop(main)
	# 51b. 中文的 Boss 房: 出场横幅、大血条、Boss 头顶的名字和条
	main = await _spawn()
	battle = main.get_node("Battle")
	var d := await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(d.layout.boss_cell)
	await _step(2)
	_pacify(main)
	battle.debug_draw = false
	d.room.monsters[0].hp = 240
	# Boss 站在人物斜前方的一格(同 15c)
	d.room.monsters[0].global_position = d.room.center + Vector2(-80.0, 165.0)
	game = _game(main)
	_move_to(d, d.room.center + Vector2(-290.0, 0.0))
	game.player.facing = 1
	for m in d.room.monsters.slice(1):
		m.tag.poke()
	await _step(20)
	await _shot("51b_zh_boss_room")
	await _drop(main)
	# 51c. 中文的通关结算画面: 标题 / 用时 / 经验 / 等级 / 战利品(空着的那一句)/ 三个按钮
	main = await _spawn()
	battle = main.get_node("Battle")
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), _layout(WorldDB.dungeon("thunder_ruins")))
	d.jump_to(d.layout.boss_cell)
	await _step(2)
	_pacify(main)
	battle.debug_draw = false
	_capture_drop_tables()
	_kill_all(main)
	await _step(40)
	_pick_up_loot(main)
	await _step(60)
	await _shot("51c_zh_clear_results")
	DropDB._reset()
	DropDB.ensure_loaded()
	await _drop(main)
	# 51d. 中文的异常状态: 人物中了眩晕(头顶飘着名字、转着星星, 状态面板写着(眩晕), 状态条上的图标和它还剩几秒),
	#      一排怪物带着灼烧 / 中毒 / 出血 / 眩晕 / 束缚 + 减益(鼠标停在最后一只上: 图标下面写着名字和还剩几秒)
	# (不用 _spawn_single: 那是测试地牢, 名字不在翻译表里; 这里用雷鸣废墟的单房间布局, Boss 房里刷出来的怪清掉)
	main = await _spawn()
	d = await _enter_dungeon(main, WorldDB.dungeon("thunder_ruins"), DungeonLayout.from_cells([Vector2i.ZERO], Vector2i.ZERO, Vector2i.ZERO))
	for m in d.room.monsters:
		m.queue_free()
	await _step(4)   # 清空之后会报通关的横幅, 等它出来再收掉
	main.get_node("HUD").hide_banner()
	await _step(2)
	battle = main.get_node("Battle")
	battle.debug_draw = false
	await _ailment_row(main, true)
	await _shot("51d_zh_status_icons")
	Input.warp_mouse(_to_window(Vector2(760.0, 540.0)))   # 鼠标挪回去(12b 之后它一直停在这儿)
	await _step(90)
	await _drop(main)
	# 52. 物品栏, 鼠标停在铁剑上: 纸娃娃里的部位名、分页、提示框(名字 / 稀有度 / 属性 / 说明 / 操作提示)
	main = await _spawn()
	game = _game(main)
	var player := game.player
	var items = main.get_node("ItemUI")
	battle = main.get_node("Battle")
	battle.debug_draw = false
	await _step(130)   # 等地名横幅淡掉
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(items.slot_view(Inventory.Ref.bag("equipment", 0)).get_global_rect().get_center())
	await _shot("52_zh_inventory_tooltip")
	# 53. 技能窗口 + 人物属性窗口(物品栏还开着): 学了升龙斩和战吼, 鼠标停在升龙斩上(提示框)
	_learn(player, "rising_slash", 1)
	_learn(player, "war_cry", 1)
	await _press("toggle_skills")
	await _press("toggle_character")
	await _step(6)
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	await _mouse_move(skills_ui.tree_slot("rising_slash").get_global_rect().get_center())
	await _shot("53_zh_skill_character")
	# 53b / 53c. 中文技能窗口里放出去的东西: 灼光斩(每一下的伤害 / 持续时间 / 间隔 / 减益一行)、幻影分身(召唤的是谁 / 存在多久 / 同时几只)
	await _mouse_move(skills_ui.tree_slot("searing_ground").get_global_rect().get_center())
	await _shot("53b_zh_field_tooltip")
	skills_ui.reveal("phantom_double")
	await _step(2)
	await _mouse_move(skills_ui.tree_slot("phantom_double").get_global_rect().get_center())
	await _shot("53c_zh_summon_tooltip")
	# 53d / 53e. 中文技能窗口里带属性和异常状态的提示框(火焰斩: 属性一行、灼烧的几率 / 持续几秒 / 每秒百分之几);
	#      人物属性窗口里的属强 / 属抗 / 异常抗性(26 级, 穿着一身带属强 / 属抗的装备, 括号里是加成)
	await _mouse_move(skills_ui.tree_slot("flame_slash").get_global_rect().get_center())
	await _shot("53d_zh_element_tooltip")
	await _press("toggle_skills")
	await _press("toggle_inventory")
	player.level = 26
	for id in ["ember_blade", "star_sapphire", "windfire_earring", "witch_pendant", "tempered_chain", "grave_trousers", "relic_band"]:
		_wear(player, id)
	await _step(6)
	await _mouse_move(Vector2(-200.0, -200.0))
	await _shot("53e_zh_character_elements")
	await _drop(main)
	# 52b. 中文的商店: 南街的商人, "卖"的一页, 鼠标停在第一行上(提示框里的卖价和操作提示)
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	town = game.place as PlaceMap
	var south: Place = town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(130)   # 等地名横幅淡掉
	var merchant := _npc_of(south, "Merchant")
	player.inventory.add_gold(2345)
	player.global_position = merchant.global_position + Vector2(-70.0, 40.0)
	player.facing = 1
	await _step(6)
	await _open_shop_by_talk(main)
	var shop_ui: ShopUI = main.get_node("ShopUI")
	await _mouse_click(shop_ui.tab_button(1).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(shop_ui.row(0).get_global_rect().get_center())
	await _step(2)
	await _shot("52b_zh_shop")
	await _drop(main)
	# 55i ~ 55k. 中文的系统菜单、选项的 Game 页、Keys 页
	main = await _spawn()
	battle = main.get_node("Battle")
	battle.debug_draw = false
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))
	await _step(130)   # 等地名横幅淡掉
	var sys: SystemUI = main.get_node("SystemUI")
	await _press("ui_cancel")
	await _step(2)
	await _mouse_move(MENU_IDLE)
	await _shot("55i_zh_system_menu")
	await _mouse_click(sys.menu_button(0).get_global_rect().get_center())
	await _mouse_move(MENU_IDLE)
	await _shot("55j_zh_options_game")
	await _mouse_click(sys.tab_button(1).get_global_rect().get_center())
	await _mouse_move(MENU_IDLE)
	await _shot("55k_zh_options_keys")
	await _drop(main)
	I18n.set_locale("en")

	# 54. 选人界面(游戏的主场景): 有一个角色——等级 / 经验 / 通关过几个地牢, 选中的是 GAME START(金字金边)
	# 54b. 删除角色的确认框(压暗, 写着是谁、删了找不回来); 54c. 没有角色: 空的角色栏, 按钮是 CREATE CHARACTER
	# 54d / 54e. 中文的选人界面和确认框
	SaveDB.write(_capture_save())
	var select: TitleScreen = load("res://scenes/title.tscn").instantiate()
	select.launches = false   # 只拍画面, 不真的进游戏
	get_tree().root.add_child(select)
	Input.warp_mouse(_to_window(Vector2(30.0, 700.0)))   # 鼠标别停在按钮上
	await _step(4)
	await _shot("54_character_select")
	await _press("move_down")
	await _press("ui_accept")
	await _step(2)
	await _shot("54b_delete_character")
	select.queue_free()
	await get_tree().process_frame
	SaveDB.erase()
	select = load("res://scenes/title.tscn").instantiate()
	select.launches = false
	get_tree().root.add_child(select)
	await _step(4)
	await _shot("54c_character_select_empty")
	I18n.set_locale("zh_CN")
	SaveDB.write(_capture_save())
	select.refresh()
	await _step(2)
	await _shot("54d_zh_character_select")
	await _press("move_down")
	await _press("ui_accept")
	await _step(2)
	await _shot("54e_zh_delete_character")
	select.queue_free()
	await get_tree().process_frame
	SaveDB.erase()
	I18n.set_locale("en")

	# 55l. 选人界面: 20 级、1234 点经验(升到 21 级要 1915), 只通关过一个地牢——经验的数带千分位, 通关数是单数(1 dungeon cleared)
	var played := _capture_save()
	played["player"]["level"] = 20
	played["player"]["exp"] = 1234
	played["cleared"] = {"forest_trail": 1}
	SaveDB.write(played)
	select = load("res://scenes/title.tscn").instantiate()
	select.launches = false
	get_tree().root.add_child(select)
	Input.warp_mouse(_to_window(Vector2(30.0, 700.0)))
	await _step(4)
	await _shot("55l_one_dungeon_cleared")
	select.queue_free()
	await get_tree().process_frame
	SaveDB.erase()

	# 55m ~ 55o. 数字的写法跟着语言走: 把简体中文的 numbers 临时换成千分位 . 小数点 , (只是拍这三张, 拍完恢复真正的语言列表)。
	# 55m: 20 级 1234 点经验的人物窗口(经验行)和屏幕底下的经验条; 55n: 鼠标停在灼热之地上(间隔 0,5 秒、
	# 持续时间和减益的"现在 (下一级)"); 55o: 商店窗口右上角的金币(鼠标别停在货单上, 提示框会盖住它)
	I18n._reset()
	I18n._parse([{"id": "en", "name": "English"}, {"id": "zh_CN", "name": "简体中文", "numbers": {"group": ".", "decimal": ","}}])
	I18n._loaded = true
	I18n.set_locale("zh_CN")
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	battle.debug_draw = false
	player.level = 20
	player.exp = 1234
	player.inventory.add_gold(1234567)
	await _step(170)   # 等地名横幅淡掉
	await _press("toggle_character")
	await _step(6)
	await _mouse_move(Vector2(800.0, 150.0))
	await _shot("55m_numbers_zh_character")
	await _press("toggle_character")
	await _press("toggle_skills")
	await _step(6)
	skills_ui = main.get_node("SkillUI")
	await _mouse_move(skills_ui.tree_slot("searing_ground").get_global_rect().get_center())
	await _shot("55n_numbers_zh_skill_tooltip")
	await _press("toggle_skills")
	await _step(6)
	town = game.place as PlaceMap
	south = town.place_at(Vector2i(0, 1))
	town.jump_to(south.cell)
	await _step(130)
	merchant = _npc_of(south, "Merchant")
	player.global_position = merchant.global_position + Vector2(-70.0, 40.0)
	player.facing = 1
	await _step(6)
	await _open_shop_by_talk(main)
	await _mouse_move(Vector2(900.0, 150.0))
	await _step(2)
	await _shot("55o_numbers_zh_shop")
	await _drop(main)
	# 恢复真正的语言列表, 不把喂进去的那一份留给后面
	I18n._reset()
	I18n.ensure_loaded()
	I18n.set_locale("en")

	# 56 ~ 56c. 自然回复: 人物窗口里多出来的 HP Regen / MP Regen 两行(照 DNF 写成每分钟的数)。56: 城镇里 11 级的人物、没有加成;
	# 56b: 戴上一只只在内存里配的戒指(HP Regen +50%): 数值跟着涨、括号里是绿色的加成; 56c: 中文(单位是 /分钟, 等换语言的横幅没了再拍)。
	# 窗口比任务 35 的时候高了 30(上沿 136 -> 106): 默认摆法下说明面板的 6 行说明全让它压到了, 只剩标题和街区那一行
	main = await _spawn()
	game = _game(main)
	player = game.player
	player.level = 11
	await _step(170)   # 等地名横幅淡掉
	Input.warp_mouse(_to_window(Vector2(800.0, 150.0)))
	await _press("toggle_character")
	await _step(6)
	await _shot("56_regen_rows")
	ItemDB._parse_item({"id": "capture_regen_ring", "name": "Capture Regen Ring", "type": "equipment", "slot": "ring", "level": 1, "rarity": "common", "icon": "res://icon.svg", "stats": {"hp_regen": 50}})
	player.inventory.add(ItemDB.item("capture_regen_ring"))
	for tab in player.inventory.bag:
		for i in player.inventory.bag[tab].size():
			var stack: ItemStack = player.inventory.bag[tab][i]
			if stack != null and stack.def.id == "capture_regen_ring":
				player.inventory.equip_from(Inventory.Ref.bag(tab, i))
	await _step(6)
	await _shot("56b_regen_rows_bonus")
	await _press("switch_language")
	await _step(200)   # 等"Language: ..."的横幅淡没了(显示 1.5 秒 + 淡出), 不然它压在表上
	await _shot("56c_regen_rows_zh")
	await _press("switch_language")
	await _step(2)
	await _press("toggle_character")
	await _step(2)
	ItemDB._items.erase("capture_regen_ring")
	await _drop(main)

	# 57 ~ 57k. 装备的进阶(和 DNF 一样)。57: 物品栏窗口的第 4 行锁着(暗一截、中间一把小锁), 鼠标停在锁着的格子上: 提示框写怎么开; 铁剑强化过, 格子的角上写着 +3;
	# 57b: 停在 +3 的铁剑上: 名字前面带等级, 多出强化的加成和耐久两行; 57c: 套装(斥候套装穿齐 2 件: 提示框里套装那一块, 生效的那一档是绿的, 穿在身上的两件是金字);
	# 57d: 武器磨损了(耐久 0): 提示框里红字写着属性失效, 格子里的图标泛红; 57e: 用了扩充券之后第 4 行开了(头上飘着 Inventory expanded);
	# 57f: 铁匠铺的"修理"页(每行是耐久和修理费, 右下是 Repair all 和总价; 鼠标停在一行上的提示框), 57g: "强化"页(强化过的名字前带等级, 右边是下一级的成功率和花费,
	# 提示框里多出成功率和失败的后果), 57h: 强化可能损坏的那一步先确认(+12 的武器 -> +13, 成功率 25%), 57i: "分解"页(右边写能拆出什么, 提示框的价钱行也是);
	# 57j / 57k: 中文的(物品栏里锁着的行、强化页和它的提示框——失败掉 3 级)
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	items = main.get_node("ItemUI")
	battle.debug_draw = false
	var g_inv := player.inventory
	var g_sword: ItemStack = g_inv.stack_at(Inventory.Ref.bag("equipment", 0))
	g_sword.plus = 3
	g_sword.durability = 17.0
	g_inv.changed.emit()
	await _step(130)   # 等地名横幅淡掉
	var g_slot := func(ref: Inventory.Ref) -> Vector2:
		return items.slot_view(ref).get_global_rect().get_center()
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(g_slot.call(Inventory.Ref.bag("equipment", 18)))
	await _shot("57_inventory_locked")
	await _mouse_move(g_slot.call(Inventory.Ref.bag("equipment", 0)))
	await _shot("57b_gear_tooltip")
	# 57c. 套装: 20 级的人物穿上斥候外套和斥候徽章(徽章要 11 级), 鼠标停在徽章上
	player.level = 20
	g_inv.level = 20
	g_inv.add(ItemDB.item("scout_jacket"))
	g_inv.add(ItemDB.item("scout_badge"))
	g_inv.equip_from(_ref_of(g_inv, "scout_jacket"))
	g_inv.equip_from(_ref_of(g_inv, "scout_badge"))
	await _step(4)
	await _mouse_move(g_slot.call(Inventory.Ref.equip("support")))
	await _shot("57c_set_tooltip")
	# 57d. 武器磨损了
	var g_weapon: ItemStack = g_inv.stack_at(Inventory.Ref.equip("weapon"))
	g_weapon.durability = 0.0
	g_inv.changed.emit()
	await _step(2)
	await _mouse_move(g_slot.call(Inventory.Ref.equip("weapon")))
	await _shot("57d_gear_worn_out")
	g_weapon.durability = 24.0
	g_inv.changed.emit()
	# 57e. 扩充券: 放到快捷栏的第 2 格, 按 2 -> 每一页的第 4 行都开了, 头上飘一句
	await _mouse_move(OUTSIDE)
	g_inv.add(ItemDB.item("bag_ticket"))
	g_inv.transfer(_ref_of(g_inv, "bag_ticket"), Inventory.Ref.quick(1))
	await _step(4)
	await _press("quick_2")
	await _step(10)
	await _shot("57e_inventory_expanded")
	await _press("toggle_inventory")
	# 57f. 铁匠铺: "修理"页。挨了两下、武器磨到 0
	var g_town := game.place as PlaceMap
	var g_west: Place = g_town.place_at(Vector2i(-1, 0))
	g_town.jump_to(g_west.cell)
	await _step(130)   # 等地名横幅淡掉
	var g_smith := _npc_of(g_west, "Blacksmith")
	player.global_position = g_smith.global_position + Vector2(60.0, 45.0)
	player.facing = -1
	await _step(6)
	g_inv.add_gold(5000)
	for i in 2:
		g_inv.wear("hit")
	g_inv.stack_at(Inventory.Ref.equip("weapon")).durability = 0.0
	g_inv.changed.emit()
	await _open_shop_by_talk(main)
	shop_ui = main.get_node("ShopUI")
	await _mouse_click(shop_ui.tab_button(3).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(shop_ui.row(0).get_global_rect().get_center())
	await _step(2)
	await _shot("57f_shop_repair")
	# 57g. "强化"页: 鼠标停在 +3 的铁剑上
	await _mouse_click(shop_ui.tab_button(4).get_global_rect().get_center())
	await _step(2)
	var g_row := 0
	for i in shop_ui.row_count():
		if shop_ui.row(i).def.id == "iron_sword":
			g_row = i
	await _scroll_shop_row(shop_ui, g_row)
	await _mouse_move(shop_ui.row(g_row).get_global_rect().get_center())
	await _step(2)
	await _shot("57g_shop_reinforce")
	# 57h. +12 的武器 -> +13: 可能损坏, 先确认
	g_weapon.plus = 12
	g_inv.add(ItemDB.item("iron_scrap"), 9)
	g_inv.changed.emit()
	await _step(2)
	await _scroll_shop_row(shop_ui, 0)
	await _mouse_click(shop_ui.row(0).get_global_rect().get_center())
	await _step(2)
	await _shot("57h_shop_reinforce_confirm")
	await _mouse_click(shop_ui.confirm_cancel().get_global_rect().get_center())
	# 57i. "分解"页
	await _mouse_move(OUTSIDE)
	await _mouse_click(shop_ui.tab_button(5).get_global_rect().get_center())
	await _step(2)
	for i in shop_ui.row_count():
		if shop_ui.row(i).def.id == "iron_sword":
			g_row = i
	await _scroll_shop_row(shop_ui, g_row)
	await _mouse_move(shop_ui.row(g_row).get_global_rect().get_center())
	await _step(2)
	await _shot("57i_shop_disassemble")
	# 57j / 57k. 中文
	await _press("switch_language")
	await _step(200)   # 等 "Language: ..." 的横幅淡没
	game.close_shop()
	g_inv.open_rows = 3   # 物品栏退回只开着 3 行的样子
	g_inv.changed.emit()
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_move(g_slot.call(Inventory.Ref.bag("equipment", 18)))
	await _shot("57j_inventory_locked_zh")
	await _press("toggle_inventory")
	g_weapon.plus = 10   # 10 -> 11 失败掉 3 级
	g_inv.changed.emit()
	await _step(4)
	game.open_shop("forge")
	await _step(4)
	await _mouse_click(shop_ui.tab_button(4).get_global_rect().get_center())
	await _step(2)
	await _mouse_move(shop_ui.row(0).get_global_rect().get_center())
	await _step(2)
	await _shot("57k_shop_reinforce_zh")
	await _press("switch_language")
	await _step(2)
	await _drop(main)

	# 58 ~ 58j. 消耗品的效果和花金币重置技能(和 DNF 一样)。58: 杂货铺的买页多了蓝药 / 解异常的药 / 三种药水 / 两本书(13 件货, 一次露 6 行), 鼠标停在小瓶蓝药上;
	# 58b: 滚到下面, 停在力量药水上(提示框里是属性加成和持续几秒); 58c: 物品栏窗口里停在铁皮药水上(防御 + 霸体);
	# 58d: 喝了三种药水和免疫棱镜: 物品栏上面的状态条里三个增益图标 + 免疫的状态图标, 人物泛着霸体的黄光, 人物属性窗口里带着加成;
	# 58e: 回了蓝又用了升龙斩秘籍: 头上飘 +24 MP 和 Learned Rising Slash;
	# 58f: 技能窗口的重置确认框(第一次: This time it is free); 58g: 重置过一次: 按钮写着 Reset  200 G, 身上只有 150 G 所以是灰的, 状态行写着重置成功;
	# 58h: 钱够了之后的确认框(This time it costs 200 G); 58i / 58j: 中文的(杂货铺里免疫棱镜的提示框、重置的确认框)
	main = await _spawn()
	game = _game(main)
	player = game.player
	battle = main.get_node("Battle")
	items = main.get_node("ItemUI")
	battle.debug_draw = false
	var c_inv := player.inventory
	skills_ui = main.get_node("SkillUI")
	var c_slot := func(ref: Inventory.Ref) -> Vector2:
		return items.slot_view(ref).get_global_rect().get_center()
	# 58 / 58b. 杂货铺: 先到南街、站到商人身边(离店员远了他的商店会自动关)
	var c_town := game.place as PlaceMap
	var c_south: Place = c_town.place_at(Vector2i(0, 1))
	c_town.jump_to(c_south.cell)
	await _step(130)   # 等地名横幅淡掉
	var c_merchant := _npc_of(c_south, "Merchant")
	player.global_position = c_merchant.global_position + Vector2(60.0, 45.0)
	player.facing = -1
	await _step(6)
	game.open_shop("general_store")
	await _step(4)
	shop_ui = main.get_node("ShopUI")
	await _mouse_move(shop_ui.row(0).get_global_rect().get_center())
	await _step(2)
	await _shot("58_shop_potions")
	await _scroll_shop_row(shop_ui, shop_ui.row_count() - 1)
	await _mouse_move(shop_ui.row(8).get_global_rect().get_center())
	await _step(2)
	await _shot("58b_shop_tonic_tooltip")
	game.close_shop()
	# 58c. 物品栏窗口里停在铁皮药水上
	c_inv.add(ItemDB.item("tonic_ironhide"))
	await _press("toggle_inventory")
	await _step(4)
	await _mouse_click(items._tab_buttons[1].get_global_rect().get_center())
	await _step(2)
	await _mouse_move(c_slot.call(_ref_of(c_inv, "tonic_ironhide")))
	await _step(2)
	await _shot("58c_tonic_tooltip")
	# 58d. 喝三种药水和免疫棱镜
	for id in ["tonic_strength", "tonic_keen", "tonic_ironhide", "prism_immunity"]:
		c_inv.add(ItemDB.item(id))
		player.use_consumable(_ref_of(c_inv, id))
	await _mouse_move(OUTSIDE)
	await _press("toggle_inventory")
	await _press("toggle_character")
	await _step(10)
	await _shot("58d_buff_strip")
	await _press("toggle_character")
	# 58e. 回蓝 + 技能书: 放到快捷栏的第 3 / 4 格(第 1 格是开局的小瓶红药), 先把蓝用到快空
	c_inv.add(ItemDB.item("potion_mp_small"))
	c_inv.transfer(_ref_of(c_inv, "potion_mp_small"), Inventory.Ref.quick(2))
	c_inv.add(ItemDB.item("book_rising"))
	c_inv.transfer(_ref_of(c_inv, "book_rising"), Inventory.Ref.quick(3))
	player.mp = 10.0
	await _step(4)
	await _press("quick_3")
	await _step(14)
	await _press("quick_4")
	await _step(10)
	await _shot("58e_manual_learned")
	# 58f. 重置的确认框: 第一次免费
	await _press("toggle_skills")
	await _step(4)
	await _mouse_click(skills_ui.reset_button().get_global_rect().get_center())
	await _step(4)
	await _shot("58f_skill_reset_free")
	# 58g. 重置过一次: 按钮上写着 200 G, 150 G 不够 -> 灰的; 状态行写着重置成功
	await _mouse_click(skills_ui.confirm_yes().get_global_rect().get_center())
	await _step(4)
	await _shot("58g_skill_reset_price")
	# 58h. 钱够了: 按钮亮了, 确认框里写着这一次花多少
	c_inv.add_gold(100)
	await _step(4)
	await _mouse_click(skills_ui.reset_button().get_global_rect().get_center())
	await _step(4)
	await _shot("58h_skill_reset_confirm_price")
	await _mouse_click(skills_ui.confirm_no().get_global_rect().get_center())
	# 58i / 58j. 中文
	await _press("switch_language")
	await _step(200)   # 等 "Language: ..." 的横幅淡没
	game.open_shop("general_store")
	await _step(4)
	var c_row := 0
	for i in shop_ui.row_count():
		if shop_ui.row(i).def.id == "prism_immunity":
			c_row = i
	await _scroll_shop_row(shop_ui, c_row)
	await _mouse_move(shop_ui.row(c_row).get_global_rect().get_center())
	await _step(2)
	await _shot("58i_shop_prism_zh")
	game.close_shop()
	await _mouse_move(OUTSIDE)
	await _step(2)
	await _mouse_click(skills_ui.reset_button().get_global_rect().get_center())
	await _step(4)
	await _shot("58j_skill_reset_zh")
	await _mouse_click(skills_ui.confirm_no().get_global_rect().get_center())
	await _press("switch_language")
	await _step(2)
	await _drop(main)
	await _capture_quests()
	await _capture_jobs()
	await _capture_cooldown()
	await _capture_events()
	await _capture_resources()
	await _capture_world()
	await _capture_shields()
	await _capture_heat()
	await _capture_sigils()
	await _capture_will()
	await _capture_art()
	await _capture_look()
	await _capture_spine()   # 71 ~ 71l(要装着 Spine 的运行库, 没装时跳过)
	await _capture_combo()   # 72 ~ 72f
	await _capture_town()    # 73 ~ 73k
	await _capture_digits()   # 74 ~ 74h
	await _capture_panel()   # 75 ~ 75h
	await _capture_camera()   # 76 ~ 76e
	await _capture_minimap()   # 77 ~ 77g
	await _capture_area()   # 78 ~ 78i
	await _capture_monsters()   # 79 ~ 79s
	await _capture_sorceress()   # 80 ~ 80q
	await _capture_cooldown_reduction()   # 81 ~ 81k
	await _capture_recovery()   # 82 ~ 82g
	await _capture_cast()   # 83 ~ 83o
	await _capture_underlings()   # 84 ~ 84h
	await _capture_triggers()    # 85 ~ 85i
	await _capture_ai()          # 86 ~ 86k
	await _capture_reach()       # 87 ~ 87i
	await _capture_still()       # 88 ~ 88i
