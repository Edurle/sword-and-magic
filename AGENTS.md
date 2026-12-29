# sword_and_magic

Godot 4 的 2D 斜 45° 动作游戏 demo（DNF 式）。引擎锁定 4.7（现在是 4.7.2）。

## 现在的阶段

- **只做机制和系统，不做具体内容**：真表 `data/*.json` 都是测试数据——别调平衡、别扩充，**不往里加**；验证功能用探针（内存里临时塞、用完读回真的）。现有条目被测试和截图按 id 引用，别改名或删。
- **美术**：画风定为 **V3**（圣兽之王那一类，任务 111；人物换不换动漫画风还在比，115 / 116）；仓库里的图和声音是旧的试验图 + 程序画的占位——**不打磨、不重画、不替用户定内容**。用户定了的：游戏里不做蜘蛛（`web_weaver` 重做怪物时第一个换，之前别手改）；女性角色要性感但不能违规（成年，写款式不写部位）；人物窗口不再加行；数字字库和正式的 Spine 骨架由用户做。
- **出图**：方舟 `tools/ark_image.py`（花钱）和本机 `tools/anim_image.py` / `qwen_image.py`（占显卡）**都要用户另行下令**：一次一张、必须落盘（本机的排 `tools/image_queue.py` 的队列）；方舟的不超过 2K、key 只从 `ARK_API_KEY` 来，本机的 sd-cli 和模型只从 `SD_CLI` / `ANIM_MODEL` / `QWEN_MODEL_DIR` 来。出的图先落 Obsidian `附件/`，**用户审过才拷进仓库、改配置**（挑图、抠图用户自己做）。图不缩放（一屏的背景 2560 × 1440），立在地上的小物件是 2 倍的图、配 `"scale": 0.5`。
- **人物占画面高度的 40%**：`GameData.CHAR_TALL = 288`，长度 / 速度 / 距离都按 k = 288 / 105 放大（门内侧的留空和出生点离门的阶梯没按 k 放大）；`_test_scale_layout` 盯着。
- 任务按编号一次做一个，状态看 Obsidian 记录的标题。2026-12-23：机制的任务做到 85、120（86 ~ 107 待开始），在做美术（115 进行中，112 / 116 / 117 待反馈，114 暂停），养成系统只做了调研。

## 命令

```bash
godot --path . [-- --dev]  # 跑游戏；带 -- --dev 才有左上角的说明面板
python3 tools/run_tests.py  # 整套：972 个测试，约 35 秒
python3 tools/run_tests.py --affected [--dry-run]  # 改完只跑受影响的（依赖 tools/test_map.py）；--dry-run 只列不跑；--list 看次序；--only=a,b 点名；--alone 查能否单独跑
python3 tools/capture.py --out=目录 [--part=组]  # 截图 1684 张，藏起来拍（不弹窗、图不变）；--shown 带窗口
godot --headless --path . --import  # 新增 class_name 脚本、改了 data/i18n/*.csv 之后
python3 tools/<名字>_test.py  # 各脚本自己的测试（不调真的模型 / 接口）
```

基线：装了 Spine 运行库（`tools/install_spine.py`，不入库，没装照跑）11778 项、没装 11577 项，0 失败，日志里不该有 `SCRIPT ERROR` / `ERROR` / `WARNING`。没有 lint / format，以测试为准；加 / 减了测试就更新这两个数。

## 架构

不能破坏的规则；字段 / 默认值 / 校验 / 模块细则以各脚本文件头的 `##` 注释为准，**改了规则同步改文件头**。

- **节点**：`Main` 只做连线，界面只显示、发请求（规则和状态在 `Player` / `Inventory` / `SkillBook` / `QuestLog` / `TraitBook`）；`Game` 是流程中心（地点切换、解锁、通关、存档、商店）；`Dungeon`↔`Room` 和 `PlaceMap`↔`Place` 同构（`Arena` + `World`），一个房间 1 ~ 9 个单元（`DungeonLayout.UNIT` = 一屏）；玩家全局唯一，进地点时 reparent。
- **镜头** `CameraRig`：推拉、死区、画面不出房间 / 街区、特写的规则都在它这儿；`Dungeon` / `PlaceMap` 每帧只报范围、人物、局面；手写的多层背景（`bg.layers` 的 `depth`）仍由 `Arena` 优先绘制。`realm_art.json` 的场景用 `StageScroll` 连续画出建筑和栏杆（`background_parallax` 控制横向视差），`StageFloor` 按房间尺寸一次铺砖，不改可走区。冰原、炉区、森林各用独立的瓦片表和着色器，按 `paving` 里的配置选择。翠郁大陆用地牢的 `scroll.annex` 和 `pier` 延伸长房间，首领地面可配 `crest` 镶纹。`surface` 指定房间铺地和边沿散落物，摆件按 `props.base` 的底座像素行对齐。地牢内开立绘轮廓，`Obstacle` 只对挡住人物或伤害预警的图集摆件局部淡化，`AttackTell` 在实战和训练场补足起手时间，`CastMark` 逐段共用出招的范围与计时，`ThreatCue` 只读攻击、场地机制和飞行物，不参与命中。
- **战斗不用 Godot 物理引擎**：规则全在 `BattleSpace`，只有地形 `Obstacle` 卡脚底。战斗评价由 `CombatJudge` 监听命中与操作，规则在 `data/combat_rating.json`。地牢与训练场各有一份独立的 `CombatRating`。个人纪录由 `PersonalRecords` 在有战斗的首领房通关时按角色、地牢、难度结算。训练与中途离场不入档。`Entity` 是 Player / Monster 的基类，命中在 `BattleSpace` 里结算；够不够得着只有一处（`Hitbox.reaches`）；判定框只在放出去的东西上（`Hazard`）。**规则不看画面**：`Entity` 只跟 `Entity.anim` 打交道，包围盒走 `BoundsProvider`。
- **数据层**：每张表一个 DB（`ItemDB` / `SkillDB` / `MonsterDB` …），static、公开函数先 `ensure_loaded()` 懒加载，校验时依赖单向无环。唯一的 autoload 是 `Sound`。
- **星盘** `StarBook` 按角色保存连通的节点和技能绑定。`ConstellationDB` 读取 `data/constellations.json`，星点按等级计算。训练场临时借到上限，退出恢复。属性并入人物，转化读取施放时的总加成。`StarMotion` 在装备与空中修正之后按 `data/star_motion.json` 改写本次直击，技能提示和星盘预览共用 `StarText`。菱形特殊星从 `StarBook.rule` 取得规则。血契、露华走玩家的资源结算，随行走原有区域跟随，星蚀和蔓星在 `StarImpact` 中复用异常层和来源。
- **星盘珠宝** `JewelDB` 读取 `data/star_jewels.json`，按关卡 ID 查首领珠宝。结算直接发到角色的 `StarBook.jewels`，`RunLog.jewel` 只存本趟收据。镶孔使用星路起点 ID，转化只读同路原始星点属性，改写通过 `rule` 和 `mods` 应用到本次技能。训练场借满阶，离场还原。退星只回收镶孔，保留珠宝匣。
- **传奇珠宝** `LegendDB` 从 `data/legend_jewels.json` 校验锻造条件和规则。锻造只扣星尘，收集进度记 1，和普通珠宝共用两个镶孔，最多一颗传奇。星路点亮数决定收益，`StarBook.legend` 提供生效值。蚀血石按实际扣血叠层，碎盾之心在重击出手时耗盾，逆时砂用 `SkillBook.timing` 按实际节省的冷却增加读条。
- **职业传奇** `RelicDB` 读取 `data/job_relics.json`，按职业链起点划分配方，和通用传奇共享限额。换职业保留收藏，卸下不匹配的珠宝。施放前用相同的职业规则判定费用与门槛。四个职业的 `*Relics` 脚本在技能改型后修改本次施放或在重击出手、命中时结算。训练场按触发时的规则记录效果。
- **普通珠宝词缀** `GemTraits` 读取 `data/gem_traits.json` 的属性、改型和费用。真实首领结算调用 `JewelCase.earn(id,amount,true)`，首次鉴定，后续抵扣同种珠宝的一次基础重铸。随机流独立于战斗。`roll` 生成候选时付费，`resolve` 决定是否换上。版本 11 的 `stars.jewels.facets` 存当前词缀、候选和抵扣次数。只计算已点亮镶孔上的当前词缀，重铸页另建临时星盘预览。
- **双珠共鸣** `GemBond` 按两枚已点亮镶孔的环形距离、珠宝类型或配方、已采用词缀推导三档效果，数值在 `data/gem_bonds.json`。星盘与重铸预览用 `StarBook.preview_copy`，共鸣本身不写存档。技能改型、职业传奇处理后，`GemImpact` 只对绑定技能的原生直击生效。牵引或重创看末段，接力共享本次施放的首次无盾扣血标记。训练场只记录实际触发的效果。
- **技能符文** `RuneDB` 读取 `data/skill_runes.json`。正式技能窗在城镇和训练场开放，`SkillBook` 每个已学攻击技能可选一种，存档 v12 的 `player.skills.runes` 只记非空选择。训练沿用入场快照。费用先算职业与装备，再算符文，最后转血契。冷却与逆时砂共用下限。`RuneMotion` 在星盘改型之后、职业传奇及双珠共鸣之前改写本次攻击。`StarText.project` 试算常态装备和符文，不消耗临时蓄势。
- **职业专属符文** `RuneDB` 独立校验 `data/job_runes.json`，和通用符文共用每招唯一的刻印位及 v12 存档。`WeaponRunes` 接入战意末击、渴战计时与凝神消耗，命中返还按每次施放共用一份记录，由 `BattleSpace` 确认击前无盾并扣血。`ArtisanRunes` 处理余温、出手升降温和纹章，读条前记录符文与实际消耗的颜色，读条成功后才发放回报。引爆只改所选技能的门槛，留白页仍以职业原始门槛限制消耗数量。
- **战斗配置方案** 正式技能窗的 `KitPanel` 入口在城镇与训练场开放。存档 v13 的 `player.kits` 每人六格，空格不写。`BattleKits` 预览与切换分别调用 `KitGear`、`KitSkills`、`KitChart` 试算，三项通过后一次安装，最后发信号。装备只引用 id 和首次登记生成的 uid，回购保留标识，重号清除。技能方案不存 SP、重置次数、冷却，星盘不存收藏、词缀与材料。训练场只改临时方案，离场随入场快照还原。
- **训练场方案对比** 每次入场的 `TrialBench` 只留两侧最近一次完整实测。选方案先过整套校验并重建房间，首招、首次支出或首次有效伤害启动 `TimedTrial`，前 3 秒单算爆发。伤害来自 `TrainingReport.scored`，资源和实际削韧来自 `Player.resource_paid` 与 `Monster.poise_eroded`。中途编辑、更换对练条件、重开或死亡不覆盖记录。`TrialPanel` 只在条件一致时计算差值，搭配回看使用开局快照。实测不入档。
- **装备图鉴与定向刷取** 正式世界地图上的 `CatalogPanel` 与掉落栏共用入口。`GearCatalog` 按职业索引原件，`CatalogInfo` 读取技能改型、词条区间和城镇来源。`GearRoutes` 按地牢、难度和身份反查击杀掉落，随机池与专属独立抽取时按至少一件的概率合并。同一地牢不同难度可能跨出装备等级窗。追踪沿用地图解锁和纹章兑换校验。v14 可选 `goals` 保存收藏与一条在刷路线，`GearGoals` 分别记录实际首领结算、拾取和成功兑换。
- **散件随机属性** `gear.json` 的 `affix.variable` 为非史诗、非套装装备设置行数权重、前后缀名称和额外词条池。新件通过 `GearDB.generate` 生成，原有定向首条保底只改第一条。商店、掉落和奖励发放时掷点，预览、穿脱、回购和读档不重掷。v15 装备实例的 `quality` 只浮动基础正整数，战斗与比较均读取 `ItemStack.base_stats()`。无词条的蓝色及以上可变散件可在转换页付费开词条。常规重铸保留品质、行数及锁定行。套装沿用原渠道与词条规则。
- **散件秘技** `gear.json` 配置四个低权重加级前缀与回响、追技两个后缀。沿用 v15 词条格式。`ArtAffixes` 按 `data/art_affixes.json` 的基础职业绑定解释属性，整套穿戴封顶。学级和费用用 `SkillBook.rank`，实战与试算用 `effective_rank`。`AffixStrike` 在首段放出或其他招式直击无盾目标暴击扣血后排队，按原生攻击的等级、节奏和倍率发出衍生判定。追加不占用施放资源，不能再触发秘技，训练场重置清空待发项。图鉴按本职业搜秘技、技能和修饰名。
- **代价词缀** `gear.json` 的 `affix.variable.pacts` 配置代价和弹道斜率，四条散件属性在同一随机池中抽取与锁定，沿用 v15。`Inventory` 每种取最高值，同件随机行避开定心和暴击类互斥组合。`PactAffixes` 处理加伤、生命消耗、额外冷却和禁暴判定。沉锋与舍命在手动攻击施放时合计加成，血契替代魔力后另计舍命。`PactSplit` 在星盘、符文和职业分段后只改变仍为单路的技能弹道。`PactText` 展示收益、代价与换装冲突。
- **条件词缀** `gear.json` 的 `affix.variable.surges` 配置触发时间、计数和生命阈值。散件同名取最高，沿用 v15。`SurgeDodge` 由精准闪避启动，实际无盾直击扣血后才消耗。`SurgeArea` 以施放付费后生命判定纵深，星盘和符文试配预扣候选费用。`SurgeChain` 按单段命中表去重，锁定末击落点，下一拍放中性爆震。训练记录只留触发时的数值，读档和训练重置不会恢复任何待发攻击。
- **装备分级** `GearDB.generate` 统一处理实掉、购买和奖励。白色散件的 `lines.common` 为空，`WhiteSockets` 按 `white_sockets.json` 生成 3～5 孔与相邻组合，Shift + 右键镶入或收回材料。蓝装走独立池，3～5 条，上限 T2。紫装 2～3 条，普通抽取和重铸保底一条机制。等级按属性值和完整区间计算，蓝装展示及保底用裁剪后的 `roll_range`。
- **史诗印记** `gear.json` 的 `affix.epic_pairs` 按部位固定两条可重铸的数值。另按原件 id 从 `epic_marks.json` 读唯一触发组合，独立冷却，改刻不转移。训练架试穿取下限。v16 单件存 `sockets` 或 `epic_roll`，已有随机词条的旧白、蓝、史诗保留 `legacy_roll`，不混用新孔位或重铸。
- **符文之语** `RuneWords` 按 `rune_words.json` 和白色散件完整孔序匹配，可与普通组合共存。v17 的 `inventory.words` 只存角色已发现的配方，旧档按实际持有的成品补录。复刻按材料净差额结算，先验退料空间。仅穿戴完好装备生效，同名取一次。技能实战和预览都在散射后走 `WordMotion`，直接命中的条件由 `WordStrike` 取命中前快照，训练场记录实际触发。
- **稀有镶材** `HeartDB` 从 `socket_hearts.json` 读材料加成、每章两个限定关卡与四档掉率。首领按副本、怪物和首领位核对后额外独立掉落。地图、材料说明与工坊复用此表。含稀有材料的完整孔序归入进阶页，沿用 v17 的材料、孔序与发现记录。
- **装备底材** `BaseTraits` 按 `base_traits.json` 把白色散件和特性绑定，品质 90～110 调整强度。同词只取完好的最高品质，平手按装备栏顺序。`WordMotion` 只给改型段写一次性命中记录，`WordStrike` 从实际生效的词派发。`BaseProc` 按物品和词分别计冷却，`BaseAttack` 与 `BaseSupport` 处理追击和辅助收益。工坊、图鉴与战斗共用解析，沿用 v17。
- **底材加工** `BaseForge` 按 `base_forge.json` 和实际目标品质逐点报价，确认时重新核验原件、孔序与费用。`ForgePreview` 只试算副本，背包和铁匠铺强化页共用 `BaseForgePanel`。v18 仅当封孔时保存 `socket_capacity`，未封孔的容量就是 `sockets` 的长度；封孔只能从最末空孔开始，封孔与恢复、原孔材料重排均免费。
- **蓝紫装备加工** 铁匠铺转换页 Shift + 左键打开 `AffixForgePanel`。`AffixForge` 按 `affix_forge.json` 报价并在确认时重验。蓝装可定向换一条或追加至五条，新词取下限，单条精炼逐点计价且不越 T2。紫装只能从背包消耗无锁定、无强化增幅且未被战斗方案引用的完好散件提炼，按角色在 v19 的 `inventory.etchings` 保存每枚秘纹的来源、词条与数值。移植消耗一枚，按目标池、互斥和原值检查。
- **掉落筛选与共享仓库** 每个角色独立保存 `LootFilter`，只对怪物和宝箱装备应用隐藏，隐藏物仍随房间保存。`BagIndex` 按物品栏修订号和语言、职业、规则刷新，搜索返回实际格号。背包和共享箱按需增页，每页 24 格，旧扩容字段只兼容存读。可堆叠物品超过 JSON 安全整数时用十进制字符串，单格达到 int64 上限后另开一格。v20 `SharedChest` 只允许城镇存取，和角色档同目录，成对暂存、发布标记、再改名。所有角色档读写和删除要先恢复未完成的交易，坏仓或版本冲突时保留原文件。
- **装备收藏与仓库标签** v21 的 `ItemStack.favorite` 只跟随装备实例。Ctrl + 右键切换收藏，锁定阻止消耗和碎装风险，允许穿脱、跨角色存取及安全加工。`BatchSalvage` 把选中实物、状态和材料区间放进报价，复核后重验，逐件按单拆规则掷骰、一次通知。`VaultTabs` 在 v2 共享仓库里按原格记录归属，v1 未分类。材料只在同一标签内合堆。标签整理独立原子保存，删除标签保留物品。
- **存档** `SaveDB`：每样东西自己的 `to_save()` / `apply_save()`；尺度是"修到能玩"；结构变了 `VERSION` 加一、在 `_upgrade` 里写升级。

## 配置驱动

所有内容和画面 / 声音都走 `data/*.json`，**不硬编码**（没配的退回程序画的 / 不出声，游戏照跑）。要加什么 → 去哪儿改、字段怎么写：看对应 `*DB` 的文件头。读的时候校验：出错 `push_warning` + 记进 `errors`、这一段当没写；**不认识的键会报错**，新增字段要同时改 DB 里的允许键列表。

## 代码约定

- GDScript，Tab 缩进，函数签名和变量都带类型；注释和文件头用中文。
- **玩家可见的文字用英文写，英文原文就是翻译键**：`I18n.t` / `I18n.f`（带占位符）/ `I18n.n`（复数），金币 / 经验 / 小数先过 `I18n.num`；翻译在 `data/i18n/*.csv`。HP / MP / `Lv.` / 键帽 / 伤害数字 / 人名不翻译；测试里的检查描述用英文。
- 按键动作定义在 `project.godot` 的 `[input]`，别判断物理键；加按键 = 加动作 + `Settings.ACTIONS` 加一行 + 同步 `hud.gd` 的说明面板（键帽用 `SkillDB.action_key` 取，不写死）。
- 目录：`scenes/`（入口 `title.tscn`）、`scripts/`（GDScript 平铺）、`data/`、`assets/`、`tests/`、`tools/`（Python）。新测试写进 `tests/topics/`、新的一组镜头写进 `tests/shots/`（各登记进入口的 `SUITE` / `PARTS`，摆法看文件头）。`.import` / `.gd.uid` 跟着资源入库。
- 提交信息是中文一行：「功能名（DNF 式）：要点、要点」。直接提在 `main`；**每轮改完并验证后，只提交本轮负责的改动到本地。推送等用户另行要求**。

## 工作流

- 设计稿、计划、任务记录都放 Obsidian 的 `sword_and_magic/`（过程和决定记在 `任务N-xxx（状态）.md`，世界设定在 `大陆设定.md`），代码目录只放代码；**这里只写现行的规矩**。
- 改代码：`--affected --dry-run` 看波及，改完 `--affected`，**收尾跑整套**。改了画面的拍截图和基线（上一个任务定稿的新树）比：稳定的差只有"该变的"，不稳的都该是基线自己两遍也对不上，新加的几遍逐字节一样；一次只拍一份，机器空着拍。
- **新规则写完做一遍变异检查**：在仓库的拷贝上（放 `~/.cache/` 下，别放 `/tmp`）把关键规则逐条改坏一处、只跑点名的测试、带超时，跑完按字节还原。解析错误、脚本报错、没跑出汇总行都不算干净的红；全绿的先分清是规则写多了（删 / 并代码）、测试没摆到（补断言）还是等价（认下、记下理由）。
- 测试和变异检查前台跑、输出写进日志。接手做到一半的任务先核对现场（仓库为什么变了、后台的任务还活着没、`~/.cache/sam_t<任务号>/` 里留下了什么）并跑一遍整套；被打断的那一轮重跑整轮。
- **仓库是公开的**：别把本机的路径、密钥写进仓库（脚本里的路径只从参数或环境变量来），提交前 `git grep -n "/home/"` 一遍。

## 已知的坑

- 测试的入口 / 底座编译不过进程不退出：跑测试套 `timeout`。测试成片红，往上找第一个 `SCRIPT ERROR`（报错就地中断、连累后面的）。
- 遍历实体 / 障碍用 `BattleSpace.entities` / `obstacles` 登记表；`queue_free()` 的节点到帧末才释放，拿着的节点先 `is_instance_valid`。
- JSON 的数字读进来都是 float：校验用 `ItemDB.whole_number()` / 各 DB 的 `_number()`。DB 是 static：测试里喂过探针要 `_reset()` 再 `ensure_loaded()`，重读之前取出的 Def 对象就是旧的了。
- **每个测试都要能单独跑**：靠前面的局面自己开头先摆出来；直接开 `main.tscn` 的入口都先清存档，存档 / 设置换成测试自己的文件（别动玩家真正的 `user://`）；重新 `_spawn()` 之前先把前一个场景 `_drop` 掉；几份并行跑的各用自己的 `XDG_DATA_HOME`。
- 人物每帧开头轮询按键：`Input.action_press` + `_step(1)`；算帧要把顿帧算进去；界面每帧写的值等 `_process` 跑过再读。
- **带返回类型的函数中途报脚本错误，调用方拿到的是默认值**、断言抓不住：测试里先判空再取（`.get` / `has()`）；失败数 0 不代表日志干净。
- `Label` 的自动翻译是关着的（别去掉）；翻译好的文字别存进长命的数据。
- **无头模式跑不到 `_draw`，画不画的规则要从 `_draw` 里拿出来**；着色器错误只在有窗口的运行里报，每遍截图的日志都要 `grep "SHADER ERROR"`。
- 按原文替换多行代码时别照 `Read` 的输出抄缩进（行号后面那个 Tab 是分隔符）；改完 `--check-only`，再看 `git diff`。
- 测试 / 截图里镜头钉在 x1（`CameraRig.test_mode`）；外面直接改 `camera.zoom` 的按老规矩夹、不往上跟；往上跟取整到整像素。地面镜位以短缓动跟随死区边缘，过门在全遮挡时直接切换。镜头在角色完成物理移动后按头顶留白决定抬升，回落限速并减速。
- 落地之前先 `git fetch`，`main` 往前走了就 `git rebase main`、在新基线上重跑整套；工作区里有别的会话没提交的改动时，提交只暂存自己的。
