# sword_and_magic

Godot 4 的 2D 斜 45° 动作游戏 demo（DNF 式）：纵深分格碰撞、房间制地牢、多街区城镇（右上角有城镇小地图）、道具 / 装备 / 掉落 / 技能树 / 等级、装备的进阶（强化 / 分解 / 修理 / 耐久 / 套装 / 物品栏扩充）、大地图选地牢和难度（区域 / 地牢到了等级、通关了前面的才开）、普攻连击和指令（搓招）、冲刺 / 跑攻（双击方向键冲刺，冲刺中按攻击键）、强制取消（普攻里接技能）、飞行物 / 持续区域 / 召唤物、减益、属性强化 / 抗性、异常状态（持续伤害 / 眩晕 / 冰冻 / 束缚）、空中技能、霸体、倒地 / 起身（击飞落地倒地、起身无敌）、暴击 / 命中 / 回避（Miss、等级压制）、攻击速度 / 施放速度、生命值 / 法力值 / 特殊能力条的 HUD、怪物头顶的等级 / 名字 / 分层血条和精英 / Boss 的大血条、通关结算画面（经验 / 金币 / 战利品 / 用时，通关后在地牢里直接选下一个地牢）、金币和 NPC 商店（买 / 卖 / 回购，配置了服务的还有修理 / 强化 / 分解）、地牢里的可破坏物（打碎了掉东西）、存档（改动自动存、开局读档，关了游戏进度还在）和选人界面（游戏开始 / 创建角色 / 删除角色）。
设计方向：**照搬 DNF 的机制，不搬具体内容**；数值都放进配置，之后再调。

## 当前阶段：基础功能开发

现在只做**机制和系统**——碰撞、房间、物品栏、技能、等级、大地图这类规则。**不做具体内容**：某一个具体的物品、某一个具体的技能、某一种怪物这类数据内容，都先不设计。

- `data/*.json` 里现有的条目和占位美术都是为了验证功能放的**测试数据**，不是正式内容：不要花时间去起名、写描述、调平衡或扩充数量。
- 为了验证功能对不对，可以加测试用的物品 / 技能 / 怪物，够用就行。现有的条目被测试和截图脚本按 id 引用（如 `swift_boots`、`basic_mastery`、`ogre_boss`、`falcon_ring`、`mirage_slime`、`flying_blade`、`searing_ground`、`phantom_double`、`shadow_clone`、`flame_slash`、`frost_sting`、`ember_slime`、`frost_slime`、可破坏物的 `barrel` / `pot` / `crate` / `boulder` / `bone_pile`、消耗品的 `potion_mp_small` / `potion_mp_large` / `potion_cure` / `potion_antidote` / `tonic_strength` / `tonic_keen` / `tonic_ironhide` / `prism_immunity` / `book_sp` / `book_rising`），不要随手改名或删除。
- 加一种测试怪物只要在怪物表 `data/monsters.json` 里加一行；画面可以复用 `slime.tscn` / `ogre.tscn`（不写 `scene` 时用 `res://scenes/<id>.tscn`），数值都写在表里，场景只有画面。它在哪个地牢出现，改 `world.json` 里那个地牢的 `monsters` / `elites` / `boss`。掉落在 `drops.json` 里加表，再用 `drop_table` 指过去（不配就不掉东西）；经验直接写 `exp`（不写 0 = 不给经验）。普攻可以写多段、技能（冷却 / 距离 / 权重）、魔法型、防御、远程怪都在这一行里，格式见 `MonsterDB` 的文件头。生成怪物走 `MonsterDB.spawn(id)`，不要直接实例化场景。**刷几只不用配**：怪物表里的 `cost`（怪物值）决定一种怪占房间多少怪物值，房间按自己的怪物值（100 × 单元数）从允许的怪里按权重（那一条的 `weight`）一只一只取，每种最多几只（那一条的 `max`），直到放不下。
- 加一种可破坏物只要在 `data/breakables.json` 里加一行（形状复用 `barrel` / `pot` / `crate` / `rock` 四种占位画法），再到 `world.json` 里那个地牢的 `breakables` 允许它；它没有场景文件，生成走 `BreakableDB.spawn(id)`，不要直接实例化。
- 画面都是临时的：角色和怪物以后要接入 **Spine 骨骼动画**，场景物品、背景、UI 等以后要换成**图片**。所以现在不要打磨程序画出来的占位画面（`arena.gd` / `prop.gd` / `breakable.gd` / `debris_fx.gd` 的 `_draw`、`UiKit` 的面板）。碰撞和规则不要依赖画面是怎么画的——包围盒走 `BoundsProvider` 就是为了换成 Spine 时不用动规则（出招中冻在出招那一刻也是同一条规矩，`Entity._freeze_body`）——但也不用提前做接入。

## 命令

**引擎锁定 Godot 4.7**（现在是 4.7.2）：命令行 `godot` 和编辑器是同一个二进制 `~/app/Godot_v4.7.2-stable_linux.x86_64`（`~/.local/bin/godot` 是指向它的软链）。不用兼容 4.3 及更早的版本，4.4 以后的 API 可以直接用。

```bash
# 跑游戏（开局是选人界面 title.tscn：有存档是 GAME START / DELETE CHARACTER，没有存档是 CREATE CHARACTER；Enter 或 J 进游戏）
godot --path .

# 全部测试（自研测试，没有 GUT / gdUnit；约 32 秒，退出码 0 / 1，末行 "=== N checks, M failures ==="）
godot --headless --path . --fixed-fps 60 res://tests/run_tests.tscn

# 只跑点名的几个（调试的时候不用等整套；名字拼错的只在日志里报一句 ERROR，看 "=== only … ===" 行核对跑没跑）：
godot --headless --path . --fixed-fps 60 res://tests/run_tests.tscn -- --only=_test_quests_config,_test_quests_rules

# 截图（需要显示环境）：按编号输出 218 张 PNG，供人工检查画面（2b 是城镇小地图（鼠标停在一个街区上），8b ~ 8e 是大地图上锁着的区域 / 地牢（8c 中文）、升级开出区域时的飘字、满级全开的大地图（48~53 是按 F2 换成中文之后的，54 ~ 54e 是选人界面，55 ~ 55k 是系统菜单和选项窗口（55i ~ 55k 是中文的）；
# 55l 是选人界面只通关过一个地牢（单数的 1 dungeon cleared、经验带千分位），55m ~ 55o 是数字的写法跟着语言走（临时把简体中文配成千分位 . 小数点 ,：人物窗口和经验条 / 技能提示框里的秒数 / 商店的金币）；
# 56 ~ 56c 是人物窗口里多出来的 HP Regen / MP Regen 两行（56b 戴着一只加回复量的戒指、括号里是绿色的加成，56c 中文）；
# 57 ~ 57k 是装备的进阶：57 是物品栏窗口（第 4 行锁着，鼠标停在一个锁着的格子上）、57b 是 +3 铁剑的提示框（强化加的属性 / 耐久）、57c 是套装的提示框（斥候外套 + 斥候徽章，够着的 2 件那一档是金的）、57d 是武器磨损了（提示框里变红的耐久、格子泛红的图标）、57e 是用了扩充券之后（4 行全开、头上飘一句）、57f ~ 57i 是铁匠铺的修理 / 强化 / 强化前的确认框（+12 → +13，可能损坏）/ 分解页，57j / 57k 是中文的锁着的物品栏 / 强化页；
# 58 ~ 58j 是消耗品的效果和花金币重置技能：58 是杂货铺的买页（多了蓝药 / 解异常的药 / 三种药水 / 两本书，鼠标停在小瓶蓝药上）、58b 是滚到下面停在力量药水上（提示框：Strength +20 for 60 s）、58c 是物品栏窗口里铁皮药水的提示框（防御 + 霸体）、
# 58d 是喝了三种药水和免疫棱镜（物品栏上面的状态条：三个增益图标 + 免疫的状态图标，人物泛着霸体的黄光）、58e 是回了蓝又用了技能书（头上飘 +24 MP 和 Learned Rising Slash）、
# 58f 是技能窗口第一次重置的确认框（This time it is free）、58g 是重置过一次（按钮写着 Reset  200 G，钱不够是灰的）、58h 是要花钱的那一次的确认框，58i / 58j 是中文的（杂货铺里免疫棱镜的提示框、重置的确认框）；
# 59 ~ 59t 是任务和成就（只拍这一段：命令后面加 -- --part=quests）：59 是城镇南街（商人头顶金色的 !、右上角城镇小地图方块中间的 ! 和下面 Quest Merchant 一行）、59b 是和商人说话的面板（一行 Slime Hunt + Accept 按钮，下面是它的说明，最下面 Shop）、
# 59c 是接了之后（说话面板收起、左上角说明面板下面多出任务追踪栏 TRACKED / Slime Hunt / Defeat Slime 0 / 3）、59d / 59e / 59f 是任务手册的进行中（右边说明 + Untrack / Abandon）/ 可接（from Merchant · South Street）/ 成就三页（按种类分组，右上角 Unranked · 0 / 30 points）、
# 59g 是地牢里的追踪栏（接着每日的打碎任务和一个够上了的主线）、59h 是回商人那儿交任务（Complete）、59i 是交了之后（面板收起，头顶飘 Quest completed 和奖励各一行）、59j 是达成成就的飘字（Achievement · …，和任务完成 / 升级 / SP 叠成一串）、
# 59k 是称号换档的横幅（ACHIEVEMENT · Adventurer）、59l 是成就页里达成了的（金字、右边 +10）、59m 是放弃任务的确认框、59n 是手册标题旁的 Finish past quests x2（过了等级的主线）、59o 是点了它之后（都完成了）；
# 59p 是大地图上因为任务锁着的天空之塔（下面红字多一句 finish A Pass for the Tower first），59q / 59r / 59s 是中文的（任务手册 + 追踪栏、说话面板、大地图的锁因），59t 是完成过去的任务时头顶的一串飘字（任务完成 / 奖励 / 成就 / 解锁 / 升级 / SP，一句压不着一句）；
# 全跑一遍的耗时看显示环境：以前要十来分钟，2026-12-04 这台机器上只用了半分钟——窗口被遮挡时不受垂直同步的限制、帧跑得飞快；后台跑）；
# 后加的跟在编号相近的那张后面：11b / 11c / 11d / 11e / 11f / 11g / 11h / 11i / 11j / 11k / 11l / 12b / 15b / 15c / 15d / 15e / 17b / 17c / 17d / 17e / 17f / 17g / 17h / 17i / 17j / 17k / 17l / 17m / 17n / 17o / 17p / 17q / 17r / 17s / 17t /
# 24b / 24c / 24d / 24e / 24f / 24g / 24h / 24i / 24j / 30b / 30c / 36b / 36c / 36d / 36e / 36f / 36g / 36h / 36i / 37b / 37c / 38b / 40b / 40c / 40d / 40e / 40f / 40g / 40h / 40i / 40j / 40k / 40l / 40m / 40n / 40o / 40p / 40q / 41b / 44b / 44c / 51b / 51c / 51d / 52b / 53b / 53c / 53d / 53e / 54b / 54c / 54d / 54e / 2b / 30d / 30e / 30f / 30g / 30h / 30i / 35b / 41c / 41d / 42b / 16b / 24k / 55b / 55c / 55d / 55e / 55f / 55g / 55h / 55i / 55j / 55k / 55l / 55m / 55n / 55o / 8b / 8c / 8d / 8e / 56b / 56c / 57 / 57b / 57c / 57d / 57e / 57f / 57g / 57h / 57i / 57j / 57k / 58 / 58b / 58c / 58d / 58e / 58f / 58g / 58h / 58i / 58j
godot --path . --fixed-fps 60 --disable-vsync res://tests/capture.tscn -- --out=/tmp/sam_shots

# 占位美术（Python + Pillow）
python3 tools/gen_placeholder_sprites.py   # assets/sprites/ 和 *_frames.tres
python3 tools/gen_item_icons.py            # assets/icons/
python3 tools/gen_skill_icons.py           # assets/icons/skills/

# 让编辑器重新扫描。新增了带 class_name 的脚本之后跑一次（注册新类、生成 .gd.uid），改了 data/i18n/*.csv 之后也跑一次
# （重新生成翻译资源）；无头运行不会自己扫描。新加一份翻译 CSV：先导入，再去 project.godot 的 [internationalization]
# 登记生成的 .translation（无头导入不会自己登记）
godot --headless --path . --import
```

没有 lint / format 工具，也没有 `.editorconfig`：改完代码以测试运行为准，日志里出现 `SCRIPT ERROR` 就是脚本解析或运行错误。
基线（2026-12-06，任务 40 之后）：2416 checks, 0 failures（Godot 4.7.2，约 32 秒）；日志末尾不该有 `SCRIPT ERROR` / `ERROR` / `WARNING`（测试失败中断时会多出几行"泄漏"的警告）。

## 目录

- `scenes/`：`title.tscn` 是入口（`project.godot` 的主场景：选人界面 `TitleScreen`），进游戏换到 `main.tscn`（Game + FX + DebugOverlay + Battle + 各界面的 CanvasLayer，系统菜单 `SystemUI` 排在最后；FX 层的 `z_index` 是 10，比怪物头顶的信息高，特效和伤害数字画在它们上面）；`game.tscn`（Camera + Player）；地牢 `dungeon` / `room`、城镇 `place_map` / `place`；`player` / `slime` / `ogre` / `summon`（怪物场景里只有画面，数值在怪物表；`summon.tscn` 的根节点带 `Summon` 脚本，是召唤物的画面）。
- `scripts/`：全部 GDScript，平铺一个目录，多数有 `class_name`（`main.gd` / `hud.gd` / `item_ui.gd` / `skill_ui.gd` / `character_ui.gd` / `debug_overlay.gd` / `shadow.gd` 没有：测试里 `var hud := main.get_node("HUD")` 拿到的节点没有类型，从它们身上取出来的值要写明类型，见「已知的坑」）。
- `data/`：JSON 配置——`items` / `skills` / `drops` / `character` / `monsters` / `ailments` / `breakables` / `world` / `towns` / `shops` / `gear` / `quests` / `achievements`；`data/i18n/` 是多语言：语言列表 `languages.json`（每种语言一行：代码、它自己的叫法、数字的写法 `numbers`）、翻译表 `ui` / `items` / `skills` / `world` / `monsters` / `quests` 六份 CSV（第一列 `en` 是英文原文，也是键；后面每种语言一列；`world` / `ui` 两份的表头还多一列 `?plural`——复数的句子，见下面 `I18n`），旁边是导入生成的 `*.zh_CN.translation`。
- `assets/`：`sprites/`（player / slime / ogre 和 `*_frames.tres`）、`icons/`（技能图标在 `icons/skills/`）、`shaders/`。
- `tests/`：`run_tests.gd`（测试）、`capture.gd`（截图）。
- `tools/`：占位美术的 Python 生成器，目录里有 `.gdignore`（Godot 不导入它）。
- `.import`、`.gd.uid` 跟着资源入库，不要删。

## 架构

**节点层**

- `Main`（`main.gd`）只做连线：把 Game / Player 的信号接到飘字（`FloatingText`）和特效（`SlashFx` / `RingFx`），都生成到 `FX` 层。
- `Game` 拥有玩家、镜头和当前地点 `place`，是流程中心（城镇 ⇄ 大地图 ⇄ 地牢、通关记录 `cleared`、难度解锁 `is_unlocked`、区域 / 地牢的解锁 `area_unlocked` / `dungeon_unlocked`、这一趟的记录 `run`）。切换地点 = 渐隐 → `_swap()` → 渐显，期间 `transitioning = true` 并锁输入。**大地图**城镇里随时能开（N / 走进某扇门），地牢里要通关之后（`can_open_world_map`：结算画面上的「选择地下城」或 N）。开局读档、进度改了自动存也在它这里（见下面「存档 / 选人界面」）。**系统菜单**（和 DNF 一样按 Esc）：没有别的窗口要这一下 Esc 的时候它说开（`open_system_menu`，见下面「系统菜单 / 选项窗口」），里面是选项 / 返回角色选择（`return_to_title`：先存盘再换回 `title.tscn`）/ 退出游戏（`quit_game`：先存盘再退出）。
- **区域 / 地牢的解锁（和 DNF 一样，任务 35）**：区域和地牢不是一开始就全开的——配置里各写一块 `unlock`（`WorldDB`，数据类 `GameData.UnlockDef`）：`level`（人物至少几级）、`cleared`（通关过哪些地牢，任意一档），不写 = 一开始就开着。**地牢开没开 = 所属区域开着 + 它自己的条件也满足**（等级取高的、要通关的并起来，`UnlockDef.merge`）。开没开由人物的等级和通关记录**现算**（所以存档不用多存），规则在 `Game`：`area_unlocked` / `dungeon_unlocked` / `unlock_state`（还差什么：`level` 是还不到的等级（够了是 0）、`missing` 是还没通关的地牢）；`enter_dungeon` 对锁着的地牢不进（返回 false；测试 / 截图自己拼的、不在配置里的地牢没有条件）。**开了的报一声**：`Game` 记着上一回哪些区域 / 地牢开着（`_open_areas` / `_open_dungeons`），人物升级（`leveled_up`）、通关记录变了之后重算（`_announce_unlocks`）——区域第一次开报区域（它里面跟着开的地牢不单独报），区域早就开着、里面的地牢到这时才开报地牢——发 `unlocks_announced(区域列表, 地牢列表)`，`main.gd` 在人物头顶一行一行往上叠着飘 `Sky Tower unlocked`（比 `LEVEL UP!` / 新难度的飘字高一截）；开局读档只对快照、不报。**大地图上锁着的照样画着、选得中**（为了看它还差什么）：地图上区域蒙一层暗色、名字和等级变灰、等级前面一把锁，地牢标记里写等级的地方是一把锁；右边的地牢行变灰、小圆换成锁；面板下面一直红字写着原因（只差等级 `Locked  ·  reach Lv.10` / 只差通关 `Locked  ·  clear X first` / 两样都差都写），难度块全是锁着的样子、没有选中的，`Enter dungeon` 灰着。城镇里通往锁着区域的门照样打开大地图并选中那个区域（门牌和城镇小地图不动）。小锁的画法是 `UiKit.draw_lock`（难度块 / 地图 / 地牢行共用）。没有条件的、已经开了的地牢和原来一样（比人物等级高只提一句，不拦）。校验：`unlock` 写坏了当没写并报错；`cleared` 里不认识的地牢丢一条并报错（全部区域读完再查）；**互相等着的报错**（A 要通关 B、B 所在的区域又要通关 A：按"只看通关条件"一轮一轮地扩，扩不动了还开不了的就是成了一圈）。`unlock` 里还可以写 `quests`（要完成过哪些任务，任务 40）：并进同一份条件（`UnlockDef.merge` 也把它们并起来），`unlock_state` 的 `quests` 列出还差的；**交了任务之后也重算**（`quest_completed` → `_announce_unlocks`）。读配置时 `WorldDB` 不认识任务表那边有没有这个 id：它每读完一份配置就把解锁条件交给 `QuestDB.drop_unknown_quests` 查（那时任务表还没读完就先不查，任务表读完了再对着整个世界地图查一遍，见「已知的坑」里『两个 DB 互相要对方的数据』那一条）。
- **通关结算（和 DNF 一样）**：清空 Boss 房 = 通关。进地牢时 `Game` 开一份 `RunLog`（这一趟的经验之和、捡起来的怪物掉落、从进来到通关的用时），通关时 `run.finish()` 停表、发 `dungeon_results`，`ClearUI` 弹出结算画面：用时 / 经验 / 升了几级、战利品列表（图标 + 名字 + 个数，多了滚动）、三个去向——再打一次（= R）/ 选择地下城 / 回城（= B）。它**不锁人物**：通关以后还能接着捡东西，记录接着记、画面跟着变；Esc 收起（排在所有窗口的最后，别的窗口开着时先关那些）。**只给真的打过的地牢弹**：Boss 房里没刷过怪的（一进来就通关的单房间布局）只有横幅。战利品只算**捡起来的怪物掉落**（`GroundItem.dropped`：`scatter` 的是、人物 `toss` 出来的不是，换房间收走再放回也不变），`Player` 捡到时发 `loot_picked`。
- `Dungeon`↔`Room` 和 `PlaceMap`↔`Place` 是同构的两套：按格子摆在 `cell * SIZE`。城镇的一个街区正好一屏（1280×720）；**地牢的一个房间占整数个单元（一个单元 = 一屏，`DungeonLayout.UNIT`），1 ~ 9 个、每边最多 3 个、都是矩形**：几个单元合并成一块地面，拆掉中间的墙（四周的留白不变、格高 32 px 不变），所以房间有大有小。镜头在大房间里跟着人物走、夹在房间的范围里（`Dungeon.camera_target`），一屏大的房间就是固定在正中；换房间时镜头滑过去。里面都有 `Arena`（地面、分格、门，`@tool`）和 `World`（障碍、怪物、玩家，按 Y 排序）。
- 门：两个房间**共着一条单元边**就在那段公共边的正中间开一扇门，**落在两边的地面上**（左右门在地面纵深的中段，一排单元里是 y = 464），所以大房间的一条边上可以有好几扇门，通向不同的房间。`Arena` 按 `door_centers`（方向 → 各扇门的世界坐标）记，查询都带"第几扇 / 离哪个坐标最近"（`door_center / door_range / door_passes / clamp_to_range / door_arrival`），只带方向的旧用法 = 第一扇（城镇不受影响）。
- 玩家和镜头全局唯一，进地点时被 reparent 进那个地点的 `World`。

**战斗**：不用 Godot 物理引擎，规则全在 `BattleSpace`。命中 = 同一分格 且 判定框与目标包围盒相交，**之后还要掷命中率**（见下面「命中 / 回避」）；只有地形（`Obstacle`）卡脚底 `footprint`，实体之间不卡位。`Entity` 是 Player / Monster 的基类：节点原点 = 脚底，`Visual` 按离地高度 `height` 上移，包围盒由 `BoundsProvider` 提供。**出招中（攻击状态）包围盒不变**：进攻击状态那一刻把身体冻住（`Entity._freeze_body`：相对脚底的形状，存成朝右的样子，用的时候按朝向镜像、跟着脚底走；连击接下一段 / 强制取消时沿用上一段的那块），攻击动作里挥出去的武器不算身体，出招完了照旧跟着画面走。
坐标：x 横向，y 纵深（越小越远），height 离地高度；`Arena` 不要旋转 / 缩放。
攻击是一次 `start_attack(AttackDef)`（多段的后面几段在 `segments` 里）；连击里接下一段、普攻里强制接技能都用 `chain_attack`（作废现在的攻击、同一帧开始下一下：攻击状态里 `start_attack` 不放行）。
**命中在 `BattleSpace` 里结算，排在实体自己的 `_physics_process` 之后**：被打中的人物是在自己那一帧走完之后才进入受击状态的。

**普通攻击连击 / 指令（搓招）**：规则在 `Player`，数据在 `skills.json`（`SkillDB`）。

- 地面普攻是一串段（`basic.ground`），空中攻击单独一份。攻击中再按攻击键是缓冲，当前段到了 `cancel_from` 就接下一段；一段播完后 `combo_hold` 秒之内再按还能接着连。被打中、放技能、空中攻击 / 跑攻之后连击归零。
- 主动技能可以配一条指令 `"command": "↓→+attack"`：依次**点按**方向键（屏幕上的绝对方向，按住不放不算），再按攻击 / 跳跃 / 技能栏的键，相邻两步不超过 `commands.window` 秒。只对学了 / 配了指令的技能生效，几条都对得上取最长的；指令没放出来（冷却 / 不能动手）时按键退回原本的功能。指令放技能和技能栏共用 `Player._cast_skill`。最后两下是同一个左 / 右方向、按键又是 `attack` 的（`→→+attack`）配了会报错：地面上那是跑攻（见下面「冲刺 / 跑攻」）。
- **指令的奖励和开关**（和 DNF 一样，任务 33）：用指令放的技能回一点 MP——`commands.refund`（回这个技能 MP 消耗的百分之几，`SkillDB.command_refund()`）；直接搓出来的、普攻 / 跑攻里按指令强制接的都算（`Player._queue_skill` 记下对上的是不是指令），技能栏的键放的不回。写法是**扣完再回**：`floor(消耗 × refund / 100)`、不超过 MP 上限；MP 够不够照全额消耗算（指令不是用来救急的）。回了的发 `mp_refunded`，头顶飘 `+N MP`（法力条的蓝色）。设置里能把指令输入关掉（`Settings.option("commands")`，免得误触）：`Player._command_skill` 直接返回 null——指令对不上号，那几个键退回原本的功能，普攻里按指令强制接也一起关（只有技能栏的键能强制）。说明面板 `Command` 那一行按情况写：回了百分之几 / 不回 / 关着（去选项里打开）。
- **强制取消**（DNF 的"强制"）：强制是技能树里单独的一种技能（`type: "force"`，`skill` 指向被强制的主动技能、`requires` 里写着它），学了之后那个技能就能取消普攻。地面连击的任何一段 / 跑攻里按了技能栏的键 / 对上了指令：技能学了强制又放得出来就**缓冲**（`_queued_skill`），这一下到了 `cancel_from` 作废剩下的动作、同一帧换成技能（`_use_queued` → `_cast_skill(def, force)` → `chain_attack`）。放不出来的不缓冲，按键退回原本的功能；最近的按下优先；被打中 / 锁输入 / 重生清掉。`try_cast` 还是"现在放"，攻击状态里照样拒绝。
- **冲刺 / 跑攻**（DNF 的前冲和前冲攻击）：数据在 `basic.dash`（`SkillDB.has_dash()` 为 false = 人物不会冲刺，`Player.dash_attack` 是 null，说明面板也不提）。地面上双击并按住 ← / → 就冲刺（`Player._tick_dash`，两下最多隔 `basic.dash.window` 秒；只认左右，空中不能起跑）：**不新增实体的状态**，还是跑动 / 跳跃状态，只是横向速度 = 移速 × `basic.dash.speed`、纵深不能改、画面换成冲刺的循环（`_sync_dash_anim`），状态面板写着 `(dashing)`。松开那个键 / 按了反方向就结束；出手（跑攻 / 普攻 / 空中攻击 / 技能）、被打中、锁输入也都结束冲刺（`_physics_process` 末尾按"哪些状态里不能有冲刺"查），所以跑攻打完不会自己接着跑，要跑得重新双击。冲刺中按**攻击键是跑攻**（不看指令——DNF 把 `→→+X` 留给了跑攻）：连击之外的一段基本攻击（连击归零、`_timed` 吃攻速和普攻加成，`_dash_hit` 标着它），能强制接技能，它里面按的攻击键到了 `cancel_from` 接连击的第一段（跑攻不接第二、三段）。冲刺中按跳跃键是**前冲跳跃**：照旧先对指令，对不上就跳，冲刺不断（空中也是冲刺的速度，落地还按着就接着跑）；技能栏的键照常放技能。
- **霸体**：`Entity.has_super_armor()`——怪物表的 `armor`（一直霸体）、攻击 / 技能的 `armor`（出这一招的时候霸体）、人物身上带 `armor` 的增益。霸体时挨打照样掉血、闪一下（黄色）、照发 `hit_taken`，但不顿帧、不硬直、不击退、不击飞，手里的攻击不作废。霸体的实体泛一层呼吸的黄光（`hit_flash.gdshader` 的 `glow`）。
- **倒地 / 起身**：攻击段的 `down` 是倒地时间（`AttackDef.down_time()`：写了用它；没写但击飞 [`launch > 0`] 的落地之后按默认 0.8 秒倒地；`launch` 为 0 只写 `down` = 当场放倒）。`Entity.State` 有 `DOWN`（躺着）和 `GET_UP`（起身）：被挑飞的落地 → `DOWN`，躺够 → `GET_UP`（时间 = 起身动画的长度）→ 站立。**起身期间无敌**（`is_invincible()`）：`BattleSpace` 和跳过死了的目标一样跳过无敌的，不掉血、不发 `hit_taken` / `hit_landed`，这一下对它也不算"打过了"。**倒地的目标照样能打**：不挑飞的一下只掉血、在地上滑一段，还躺着，倒计时照走（只有这一下自己的 `down` 更长才续到它的时间）；挑飞的一下把它重新挑起。倒地期间包围盒的高度不缩（`_update_bounds` 并上倒下之前的身高：躺着的史莱姆太矮，不然普攻打不到）。受击硬直 / 倒地 / 起身都算动不了手（`Entity.is_disabled()`）：不能移动、跳跃、攻击、放技能，人物的连击归零、按键不缓冲。霸体不会被击倒。
- **命中 / 回避**（DNF 的 Miss）：判定框碰到目标之后在 `BattleSpace._resolve_hits` 里掷命中率 = 100 + 攻方命中率 − 目标回避率 − 等级压制（`Entity.hit_chance`），夹在 0 ~ 100。没掷过 = Miss：不掉血、不顿帧、不发 `hit_taken` / `hit_landed`（特殊能力条不涨），发 `hit_missed`、目标身上飘 `Miss`。**一个判定框对一个目标只掷一次**（先记进 `victims` 再掷），多段技能每段是新判定框、各掷各的；直接调 `take_hit` 不掷骰，必中。等级压制只算人物打等级比自己高的怪（`Player._suppression_against` → `CharacterDB.hit_suppression`），怪打人物不吃。
- **暴击**：打中了再掷攻方的暴击率（`Entity.crit_chance`：物理伤害看 `crit_rate`、魔法伤害看 `magic_crit_rate`），暴击伤害 = 减完防御的伤害 ×（配置的基数 150% + 攻方的暴击伤害加成）/ 100（`Entity.crit_multiplier`，在目标的 `damage_taken` 里乘）。这一下是不是暴击记在判定框上（`Hitbox.is_crit(target)`），听 `hit_landed` / `hit_taken` 的人自己查。飘字：暴击的数字更大更橙（怪打人物是更亮的红）、上面一行 `CRITICAL`。
- **攻击速度 / 施放速度**：普攻和没写 `speed` 的技能跟**攻击速度**，写了 `"speed": "cast"` 的技能（读条 / 法术类）跟**施放速度**。规则是同一套：动作的时长、判定的起止都除以速度，前冲速度乘速度（冲的距离不变），`AttackDef.speed` 记着它、动画按它播（`Entity._enter_state`）。普攻在 `Player._timed` 里算，技能在 `Player._cast_skill` 里按技能跟的那个速度拼（`SkillDB.attack` 的 `speed`）。冷却、硬直、击退不受速度影响。

**技能放出去的东西（DNF 的飞行道具 / 阵 / 召唤兽）**：技能判定段的 `kind`——不写是近身判定（`melee`），`shot` 飞行物 / `field` 持续区域 / `summon` 召唤物；每一种到了时刻（`from`）都由 `Entity._tick_attack` 交给 `_release` 放出去（近身判定 / 飞行物 / 区域在基类 `Entity._release`，人物和怪物共用；召唤物只有人物的 `Player._release` 放）。**判定框只存在于放出去的东西身上（`Hazard`，登记在 `BattleSpace.hazards`），实体自己身上没有判定框**；施放、耗蓝、冷却、指令、强制取消、霸体都和别的技能一样（它们只是 `type: "attack"` 技能里的一种判定段）。

- 近身判定 `Strike`（**静止的弹幕**）：判定窗口（`from` ~ `to`）一到就在施放者**当时**的脚底位置放出来（抄下位置 / 朝向 / 离地高度），之后**不跟着人走**——前冲、转身、换格、往下落，它都留在原地；格 = 放出它那一刻施放者的那一格。活 `to − from` 秒，到点自己没；每个目标只结算一次（多段技能的每一段各放各的）。打中了**让施放者顿帧**（`Hazard.freezes_caster`：近身判定是，飞行物 / 持续区域不是）。施放者的攻击作废（挨打 / 死了 / 中了控制 / 连击接下一段 / 强制取消 → `Entity.cancel_attack`）或离开场景树，它当场没；施放者顿帧期间它也停着（判定窗口是施放者动作时间轴上的一段）。判定生效期间的前冲照旧（`Entity._lunging`），只是判定区不跟着冲。挂在房间的 `World` 里（按纵深排序），自己画自己：判定框那一块按技能特效颜色（`fx_color`）画的半透明方块 + 几道斜线，窗口里渐渐淡掉；F1 的调试绘制照旧在上面描红框。普攻 / 技能 / 怪物的招的普通判定段都是它。
- 飞行物 `Projectile`：朝施放者的朝向直线飞（`speed` 像素 / 秒），格 = 起飞时施放者的那一格，每个目标只结算一次（Miss 了也算），`pierce`（不写 true）= 穿过去、false = 第一次命中之后就没；飞满 `range` 像素或脚底出了地面就没。在空中放出来的飞在空中（离地高度 = 起飞时施放者的，画面也画在那么高），能越过矮的怪、够得着高的。
- 持续区域 `Field`：在人物前面 `reach` 像素开一个地面上的椭圆（`radius` 横向 / 纵深半径），**开出来先结算一次，之后每隔 `interval` 秒一下**（最后那一帧不再结算），持续 `time` 秒；每一下是一个只结算一次的新判定框，脚底在椭圆里的都算、**不看格**；`follow` = 中心跟着施放者走。伤害是每一下的，`knockback` / `hitstop` / `stun` 照常读（一般配成 0，让怪站着挨烧）。
- 两种都是 `Hazard`（`BattleSpace.hazards` 登记表），挂在房间里面、换房间跟着旧房间一起没了；判定框挂在它们自己身上（`Hitbox.carrier`）但**攻击者还是施放者**（伤害 / 命中 / 暴击 / 等级压制 / 特殊能力条都按人物算），打中了**不让人物顿帧**（他不在跟前）。结算排在实体之后（`BattleSpace._resolve_hits`）。飞行物挂在房间的 `World` 里（和实体一起按纵深排序），持续区域挂在 `Arena` 下面（画在地面的上面、实体和障碍的下面）。**放出它的实体离开场景树时它们跟着没了**（`Entity._exit_tree` → `Hazard.vanish`：怪死了 1.3 秒后释放，它留下的区域 / 还在飞的飞行物到那时候为止——判定按攻击者算，攻击者释放了就没法结算）。调试绘制（F1）画出它们的判定框和椭圆。
- 召唤物 `Summon`（继承 `Monster`）：怪物表里 `ally: true` 的那一种（不刷在地牢里，场景的根节点带 `Summon` 脚本），`Summon.call_` 召出来站在人物这边（`team` = 人物）；AI 和怪是同一份（`Monster._tick_behavior`），只是找最近的怪、没有目标就跟着人物走。**照抄召出来那一下的人物的攻击力 / 暴击率 / 暴击伤害 / 命中率 / 等级**（DNF 的召唤兽继承召唤师属性），之后人物变强不回头改它；打怪吃和人物一样的等级压制，打中 / 打死**不涨人物的特殊能力条**，打死怪的经验和掉落照常给人物。自己有生命（怪物表的 `hp` × 技能的 `hp` 倍率）、会被怪打中、会死，死了 / 到时间都不留东西，头顶不挂信息。存在 `time` 秒，同一个技能同时最多 `max` 只（超了最早的消失），人物死了跟着消失，换房间 / 换街区跟着人物过去（`Player._gather_summons`：人物被挪进新的 World 时约到那一帧的末尾带过去——旧房间到帧末就释放，等召唤物自己的下一帧就来不及了），换地点则跟着旧地点一起没了。记在 `Player._summons`，`summons_of(技能 id)` 查还活着的。
- **减益**（DNF 的减速 / 减防类）：判定段上的 `debuff`（`name` / `time` / `stats`，属性键和增益是同一套 `ItemDB.STAT_INFO`，一般是负数），打中了才上（Miss 不上；霸体的照样上），目标死了 / 起身无敌的上不了。规则在 `Entity.apply_debuff`：同名的算一种、**不叠加**——再上一次剩下的时间取长的、属性换成新的；不同名的各走各的钟。怪和人物一个算法：并进 `_refresh_stats`（`debuff_stats()`），到时间回去，死了 / 重生清掉。目标头顶飘减益的名字（`BattleSpace.debuff_applied` → `main.gd`）。人物的技能给怪上、怪物的技能给人物上（任务 23）。减益只是属性减成：持续伤害 / 眩晕 / 冰冻 / 束缚是另一套「异常状态」，见下面。
- **属性强化 / 抗性（和 DNF 的属强 / 属抗一样，任务 25）**：火 / 冰 / 光 / 暗四种（`ItemDB.ELEMENTS`）。技能（`skills.json`）和怪物的一招（`monsters.json`）可以写 `"element"`——整个技能 / 这一招的每一段都是这个属性（召唤物拿自己的攻击打，不算），普攻不带。带属性的攻击在 `Entity.damage_taken` 的**最后一步**（减完防御、乘完暴击）再 `×（1 +（攻方属强 − 目标属抗）/ 220）`（除数是 `character.json` 的 `combat.element.divisor`，`CharacterDB.element_scale`），四舍五入、至少 1；属抗比属强高就减伤，无属性的不乘。属强 / 属抗是属性键 `el_fire` … / `res_fire` …（`ItemDB.STAT_INFO`，装备 / 被动 / 增益 / 减益都能给）：人物是各项合计（`Player._refresh_stats` → `element_power` / `element_resist`，**按属性 id 存**），怪物只有属抗（怪物表的 `res` + 减益的 `res_*`，`Monster._refresh_stats`；怪物表里没有属强，它的伤害是每一招自己的百分比）。只做"22 点 = 10%"一条直线，不做属强 88 以上的收益递减。
- **异常状态**（DNF 的灼烧 / 眩晕那一类，任务 25）：种类在 `data/ailments.json`（`AilmentDB` / `AilmentDef`）——持续伤害 `dot`（出血 / 中毒 / 灼烧 / 感电）、`stun` / `freeze`（动不了）、`root`（束缚：走不了、打得动），行为只有这四种，名字 / 颜色 / 按哪个攻击力算是数据。判定段（近身 / 飞行物 / 持续区域都行，技能和怪物的一招都有）写 `ailment`：`{"kind", "chance", "time", "damage", "level"}`（技能里的数值按等级线性，怪物表里是普通的数）。
  - **发动**：打中了（命中率掷过了）才掷发动几率（`BattleSpace._resolve` → `Entity.try_ailment`）——Miss 不上，目标死了 / 起身无敌的不上。`几率 = chance ×（1 − 目标异抗 / 200）×（1 +（异常等级 − 目标等级）× 2%）`，夹在 0 ~ 100（`AilmentDB.chance`）；异抗 >= 200、目标比异常等级高 50 级及以上、怪物表里 `immune` 了这一种（`Monster.is_immune_to`）的几率是 0。异常等级 = 段上写的 `level`，不写 = 施放者当时的等级。持续区域的每个节拍、多段的每一段各掷各的。
  - **挂上去**（`Entity.apply_ailment`，直接调它不掷骰）：`Entity.ailments` 里一种一份——同一种**不叠加**：剩下的时间取长的、持续伤害的数值换成新算的；不同种的各走各的钟。控制类的同时只挂一种（`Entity._control`），再上一种就换掉原来的；上上去的那一下目标手里正出着的攻击作废、当场定住。
  - **持续伤害**：每一跳的伤害**上的时候算好、之后不变**——每秒 = `damage% × 施放者当时的攻击力`（`magic` 的那一种按魔法攻击力），每一跳 = 每秒 × 0.5 秒（表头的 `interval`），按目标的（物防 + 魔防）/ 2 走 `200 / (200 + 防御)` 的曲线、再 `×（1 − 异抗 / 200）`，至少 1（`AilmentDB.tick_damage`）；一共 `floor(time / 0.5)` 跳。一跳**不算打中**（发的是 `BattleSpace.ailment_ticked`，不是 `hit_taken` / `hit_landed`）：不掷命中、不暴击、不顿帧、不进命中统计、特殊能力条的 hit / hurt 都不涨；把怪打死了算施放者的 kill（`Player._on_ailment_ticked`）。放出它的人死了照样跳完。人物和怪一个算法。
  - **控制**：眩晕 / 冰冻 = 动不了手（并进 `Entity.is_disabled()`：不能移动 / 跳跃 / 攻击 / 放技能，人物的连击归零、按键不缓冲）；冰冻还把动画停在这一帧、染成冰蓝色（`hit_flash.gdshader` 的 `ailment_color` / `ailment_mix`），眩晕在头顶转星星（`StunStars`）。束缚只拦移动 / 跳跃 / 冲刺（`Entity.is_rooted()`），照样能出手。控制类的持续时间 `×（1 +（异常等级 − 目标等级）× 1%）`（`AilmentDB.duration`）。**不加新的状态**：`Entity.State` 还是原来那几个，控制是挂在身上的一层。
  - **霸体、浮空 / 倒地的目标不上控制**（`Entity.can_take_ailment`），持续伤害照样上；被挑飞 / 击倒会解掉身上的控制（`_drop_control`）。死了 / 重生 / 读档清掉（和减益一样）；异常状态的钟顿帧里也照走。**免疫着的哪种都上不了**（`Entity.ailment_immunity > 0`，消耗品给的，见下面「消耗品的效果」）；`Entity.cure_ailments(kind)` 解掉身上所有的（`"all"`）或这一种，控制解了星星 / 染色跟着收（`_on_ailments_changed`）——它只管解，`_drop_control` 是被挑飞 / 击倒时只解控制的那一条。
  - **异常抗性**：人物是属性键 `ailment_resist` 的合计，怪物是怪物表的 `ailment_resist` + 减益的 `ailment_resist`（降异抗的减益对怪有用）。
  - **界面**：中招时目标头顶飘这一种异常的名字（它的颜色；人物中了控制类的字更大），持续伤害每一跳飘一个它颜色的小数字（`BattleSpace.ailment_applied` / `ailment_ticked` → `main.gd`）。怪物头顶的生命条下面一排状态图标（`MonsterTag`，`StatusIcons` 画的：这一种状态的颜色、填充按剩余时间缩短、写着名字的第一个字；减益是紫色），鼠标停在怪身上时图标下面写出名字和还剩几秒；身上有状态的普通怪也一直显示头顶信息。人物的状态条（`SkillUI.BuffStrip`，物品栏上方的增益图标那一排）接着画身上的异常状态、免疫和减益。右上角状态面板的那一行姿势多写 `(stunned)` / `(frozen)` / `(rooted)`。身上的状态列成表是 `Entity.statuses()`（异常状态在前、免疫接着、减益在后，每项 `name` / `color` / `left` / `total` / `control`），界面只读它。
- **空中技能**（和 DNF 一样逐个技能配，`skills.json` 的 `air`）：不写 = 只能在地面上放（和原来一样）；`hover`（滞空）= 空中能放、动作播完之前**停在空中**（`Entity._tick_vertical` 里 `vz` 归零），播完接着落，挨了一下（进受击状态）也照常掉；`land`（落地）= 空中能放、一放就以很快的速度落地（`AttackDef.LAND_SPEED`），落地之后动作接着播完；`cast`（施放）= 空中能放、照常跟着跳跃的弧线；`only` = 只能在空中放，地面上不放（不扣蓝、不进冷却）。增益技能的施放动作也吃 hover / land。规则在 `Player._cast_skill` / `Entity.start_attack`，提示框多一行（`SkillDB.air_line`）。
- **怪物的招**（DNF 的怪物普攻和技能，任务 23）：普攻和技能是同一种数据——一招 = 动作（`anim` / `duration` / `lunge` / `armor` / `magic` / `fx`）+ 若干判定段（`AttackDef` + `segments`，写法同 `skills.json` 的 `hits`：近身 / `shot` / `field` + `debuff`，数值是普通的数），怪物表里普攻保留单段的简写、多段写 `hits`，技能（`skills`）多了 `cooldown` / `range` / `weight` / `name`。出招在 `Monster._pick_move`：和目标**同格**时，先看两次出手之间的间隔（`attack_cooldown`，普攻和技能都算），再在"冷却好了、横向距离合适"的招里**按权重抽**一个（普攻权重 1、距离 0 ~ `attack_range`；技能各记各的冷却 `_skill_cooldowns`，冷却和间隔都从出招算起、加上动作的时长）；没有普攻只有技能的怪靠技能打架，两个都没有的不出手。出了技能发 `BattleSpace.monster_skill`，头顶飘技能名。远程怪（`keep_distance`）追击时走到那么远就停、被逼到 6 成以内（`KEEP_AWAY`）往后退、退的时候也朝着目标。魔法型（`magic`）的一招按魔法攻击力算、目标按魔法防御力减免；怪物表的 `def` / `mdef` 并进 `_base`（减防的减益对它有用）。地牢按等级 / 难度加强时普攻和每个技能的**每一段**伤害都乘（`Monster.scale_damage`），动作数据是每只怪自己的一份（`AttackDef.copy_all`）。经验写在怪物表（`exp`），`CharacterDB.monster_exp(基础经验, 怪物等级, 人物等级)` 只管规则。
- 提示框里的数值行（`SkillDB.value_lines`）：飞行物和近身判定一样列伤害；持续区域多出 `Duration` / `Interval` / `Debuff`（名字、属性、持续几秒，括号里是下一级）；召唤物列 `Summons` / `Duration` / `At most`（max > 1 才列），没有伤害和击倒。带属性的技能多一行 `Element`；判定段带异常状态的再列一行它的名字（几率 / 持续几秒 / 每秒百分之几，括号里是下一级；几率是 100% 的不写几率——和 DNF 一样，不写几率的 = 强制触发）。持续几秒每个值各自看：整秒写整数，带小数的写到小数点后一位（`_pair_secs`）。

**数据层**（`RefCounted` + static，不依赖场景节点）

- `ItemDB` / `SkillDB` / `DropDB` / `CharacterDB` / `MonsterDB` / `WorldDB` / `TownDB` / `ShopDB` / `AilmentDB` / `BreakableDB` / `GearDB` / `QuestDB` / `AchievementDB`：读 `data/*.json`。公开的查询函数都先 `ensure_loaded()`（懒加载）；下划线开头的 `_find_*` 只查已读入的数据。校验时的依赖方向是 `WorldDB → MonsterDB → DropDB / CharacterDB → ItemDB`、`ShopDB → ItemDB` / `GearDB`（服务的名字）、`GearDB → ItemDB`、`TownDB → WorldDB` / `ShopDB`、`BreakableDB → DropDB`、`WorldDB → BreakableDB`、`QuestDB → TownDB` / `WorldDB` / `MonsterDB` / `ItemDB` / `BreakableDB` / `CharacterDB`、`AchievementDB → QuestDB`，没有环。消耗品的 `cure` 在 `ItemDB` 里对着 `AilmentDB` 查（`ItemDB → AilmentDB`，`AilmentDB` 不依赖道具表）；`learn` 指的技能在不在、带增益的药水跟技能重不重名要对着技能表查，放在 `SkillDB` 读完之后（`SkillDB.book_errors`，读配置时记进它的 `errors`；`SkillDB.quiet` 给测试用：对着故意写坏的道具表读真的配置时不往日志里打警告）。
- `SaveDB`：存档文件（一个角色一份 JSON，`user://saves/character_<角色栏>.json`）。只管文件和格式：`read()`（读 + 校验 `sanitize`）、`write()`（先写临时文件再改名）、`exists()` / `erase()` / `summary()`（给选人界面看的摘要）。存什么由 `Player` / `Inventory` / `SkillBook` / `Game` 的 `to_save()` 拼、`apply_save()` 套回去（见下面「存档 / 选人界面」）。
- `I18n`：多语言，也是 static。**英文原文就是翻译键**：`I18n.t("...")` 翻译一句，`I18n.f("... %d", [...])` 翻译带占位符的句子再填数；配置里的 `name` / `desc` 显示时过一遍 `I18n.t`。查找靠引擎的 `TranslationServer`（翻译资源登记在 `project.godot` 的 `[internationalization]`）。**可数的句子用 `I18n.n(单数原文, 复数原文, 数量, [...])`**（任务 34）：用哪一式由引擎按这种语言的复数规则挑（英文 1 是单数、其余是复数；中文只有一种形式；规则引擎自带，gettext 的 `nplurals=…; plural=…`），表里写成 `?plural` 的复数块；"标签 + 数"的行和单位是缩写的（`1 s` / `1 G`）不分单复数，照旧用 `f`。**数字的写法用 `I18n.num(值, 小数位 = 0)`**（任务 34）：千分位 / 小数点读 `languages.json` 里这种语言的 `numbers`（不写 = `,` 和 `.`），数字的字形交给引擎的 `TranslationServer.format_number`（en / zh_CN 不换）；金币、经验、带小数的数（技能的秒数、难度倍率、经验的百分比）先用它写好再当 `%s` 填进模板；伤害数字 / 生命值 / 属性值 / 计数 / 等级不走它（不分组）。开局语言 = 上次选的 → 系统语言里最接近的 → 英文；F2 轮换，记进 `user://settings.cfg`。`I18n.refresh_texts()` 让场景树里的界面把文字重写一遍（换语言、改设置都走它）。
- `Settings`：玩家的设置（和 DNF 的游戏设置一样），也是 static、懒加载：开关 `[options]`（`commands` 技能指令输入、`confirm_sell` 卖稀有及以上先确认，默认都开）和按键 `[keys]`（能改键的动作 = `Settings.ACTIONS` = `project.godot` 里自己的 28 个动作，引擎内置的 `ui_*` 不算——Esc 一直是系统菜单；每个动作两格键位，存物理键码）。和 `[locale]`、`[windows]` 是同一个 `settings.cfg`，按安装记。默认的按键 = 第一次加载时从 `InputMap` 记下的 `project.godot` 那一套（只记一次）；玩家改过的套回 `InputMap`（`action_erase_events` + `action_add_event`），所以 `Input.is_action_...`、界面的 `_unhandled_input`、`SkillDB.action_key` 读到的都是改过之后的。改键的规则：**冲突 = 交换**（同一个动作的两格对调）、**每个动作至少留一个键**（清掉最后一个、把别的动作仅剩的键绑到空格位上都不做）。改了任何一项都写盘并 `I18n.refresh_texts()`（键帽写在文字里）。读的时候写坏的当没写（尺度同存档，不打警告）。查询：`option` / `set_option` / `keys_of` / `primary_key` / `key_text` / `valid_code` / `bind` / `clear_slot` / `reset_keys` / `reset_options`。
- `GameData`：只放 Def 数据类（`MapDef` / `PlaceDef` / `DungeonDef` / `SpawnDef` / `DifficultyDef` / `UnlockDef` / `AreaDef`），自己不读配置、不认识任何具体的城镇 / 地牢（布局数据外置成了配置，任务 28）。测试 / 固定关卡可以用这些类手摆一张地图交给 `PlaceMap.build`。`MapDef.can_walk` 是"这两块场地之间走得通"的唯一出处（那边得有场地、两边的场地都有对着的出口）：`PlaceMap.can_walk`（小地图连线）和读城镇配置时的检查都问它。
- `TownDB`：城镇配置 `data/towns.json`，读进来还是 `GameData.MapDef` / `PlaceDef`。`towns()` 是全部城镇（按配置里的顺序），`town(id)` / `has(id)` 按 id 找，`start_town()` 是**排最前面的那一个** = 开局和回城的城镇（`Game`、`PlaceMap` 没给定义的时候、世界地图正中的名字都问它；游戏现在只用这一个）。校验：不认识的键报错；没有 id / id 重复 / 格子重复的街区、通向 `world.json` 里没有的区域的门不要；`cell` / `depth` / `spawn` 写坏了换成默认值，摆设的 `kind` 不认识 / 没有 `at` 的不要、别的可选字段写坏了当没写（`Prop.make` 用它自己的默认值），店员的 `shop` 在 `shops.json` 里没有就不算店员。读完再检查出口（只报错）：那一边得有街区、两边的街区都有对着的出口（只有一边有的话人物走得过去、走不回来），从开局的街区沿着走得通的路走得到每一块街区。一个合格的城镇都没有时补一块空场地（游戏还能跑）。测试里手摆的探针地图不经过它，照旧可以只有一边有出口（任务 27 的小地图靠它考"连线 = 走得通"）。格式的每一项见 `town_db.gd` 的文件头。
- `AilmentDB` / `AilmentDef`：异常状态的种类表 `data/ailments.json` 和它的全游戏规则（发动几率、控制类的持续时间、持续伤害每一跳的伤害；几个数在 `CharacterDB` 的 `combat.ailment`）。判定段上 `ailment` 那一块的检查是 `AilmentDB.check_spec`，`SkillDB` / `MonsterDB` 各自把数值读进来之后调它（技能里是 `Scaled`，怪物表里是普通的数）。校验时的依赖：`SkillDB` / `MonsterDB` → `AilmentDB` → `CharacterDB`。
- `DungeonLayout`：房间布局，纯数据。单元网格上的一组矩形房间（`RoomDef`：左上角的格子是它的 **id**，`cells` 里存的就是 id；`size` 几个单元；`kind` 普通房 / 起点房 / 精英房 / 奇遇房 / Boss 房）和它们之间的门（`Door`：`from` / `to` / `dir` / `at`，`at` 是沿墙方向的**单元坐标、按网格算**）。门由 `_link()` 按房间占的单元自动算出来。
  生成（`generate(房间数, 网格, 种子, 精英房数, 奇遇房数)`，任务 26 改成带着回溯的搜索）：**开局** = 起点房（1 格）贴着网格随机一条边 + 留给 Boss 房（3 x 2）的位置，随机挑、不要够不着的（`_sample_opening`：中间的房间得接得上两头——`_reach` / `_in_reach`，从挨着已有房间的一格算起，普通房间（最大 3 x 3）在链的中间一步最多让隔着的单元数缩短 5 个、沿一条轴 3 个，轮到它接目标的时候只有 3 个 / 沿一条轴 2 个（目标得贴着它的一整条边），奇遇房是 1 x 1：中间 1 / 1、接目标 0 / 0，两个方向加起来的间隔和每条轴上的都不能超过；三个房间以上时它也不挨着起点房，不然两头都不是尽头）。先是 Boss 房贴着对面那条边的开局（地城从这一头走到那一头；这种开局只有沿一条轴的那条上限用得上，够不着的不用试）；跨不到对面那条边的地城（两三个房间的地城在 8 x 6 以上的网格里都是）再试网格里别处够得着的位置。**退一步重长**（`_extend`）：别的房间从起点房往 Boss 房那边长（必须挨着已有的房间，所以一定连通；形状 9 种里随机挑，放不下换小的；奇遇房 1 格；越空的地方、离 Boss 房越近的地方越容易被选中），第一个长出来的房间只会挨着起点房（那时能长的地方都在它旁边），之后的都不许挨着它（`_grow_one` 的 `guard`），留给 Boss 房的位置只许最后一个名额的房间挨着（`must_spot`）——两头都是尽头。往下长不完就撤掉刚放的房间、换一个没试过的摆法再长（每步最多 `BACKTRACK` 个摆法，能长的地方每个试一次）；每一步先剪枝：留给 Boss 房的位置够不着了（周围没有空单元、或者剩下的名额都接不上）就不长。**最后一个名额的房间必须是离起点房最深的那一间**（Boss 房只有它这一扇门），所以 Boss 房比别的每一间都深；不是的话同样退一步重长。预算：一种开局最多长 `OPENING_NODES`（60）次、每档 `OPENINGS`（12）个开局、总共 `SEARCH_NODES`（400）次；用完退回 `_grow_free`（`fell_back == true`，只有怎么都长不出来的配置才会：9 个房间的 2 x 2 这种）。城镇的街区也用它（`from_cells`，每个格子一个 1 x 1 的房间）。
- `Room` 按地牢定义和房间类型取怪物组成（`DungeonDef.roll_room` / `roll_elites` / `roll_boss_room` / `roll_event_room`），再用 `MonsterDB.spawn` 生成，自己不认识任何具体的怪物。怪物表里 `ally: true` 的召唤物不能写进刷怪表（`WorldDB` 读配置时报错、那一条不收）。**刷几只按怪物值算**：房间的怪物值 = 每个单元 100（地牢的 `monster_budget`）× 房间的单元数，从这个房间允许的怪里**按权重**（那一条的 `weight`，不写 1）一只一只取、扣掉它的怪物值（怪物表的 `cost`），一种怪到了它在一个房间里的上限（那一条的 `max`，按怪物 id 数）就不再出，直到一条候选都不剩——所以房间越大怪越多，怪越强只数越少。**精英房 = 固定几只精英 + 小怪**（和 DNF 的绿名房一样，任务 24）：先从 `elites` 里按权重抽 `elite_count` 只（一个数或 `[最少, 最多]`，不写 1；不看怪物值，排最前面），小怪照普通房间的规则取、用房间的全部怪物值（精英是另加的）；没配 `elites` 的地牢精英房按普通房间刷。Boss 房 = Boss（一定有，排最前面）+ 扣掉 Boss 的怪物值以后取得下的 `boss_minions`，奇遇房不刷怪、门不上锁（里面放什么事件以后再做）；没刷怪的房间门从一开始就是开的。刷出来的怪在这里定下身份 `Monster.rank`：精英房里排在前面的那几只是精英，Boss 房里排最前面的是 Boss，其余是普通怪。`Room.points_used` 记这个房间用了多少怪物值（精英 / Boss 算在内），`Dungeon._points` 按房间记着——清空以后再进来 HUD 上还看得到，重打清掉。
- **房间里怪怎么站（任务 24）**：出生点按"离门落点 170 → 150 → 120 → 0、怪物之间 64 → 48 → 0"一步步放宽，始终不压障碍。**两个单元以上的房间按单元分堆**（`Room._make_packs`，`Room.packs` / `pack_of`）：一个单元一堆，堆心在这个单元的地面里（16 个候选里挑离门落点最远的），一堆是堆心周围 `PACK_SPREAD`（340 x 140）的一块；怪按取出来的顺序轮流分给各堆（每堆的只数相差不超过 1），先在自己那一堆里找、不行再在整个房间里找。一个单元的房间不分堆（均匀散开）。**远程怪**（怪物表的 `keep_distance`）站在自己那一堆的后半边（靠后墙，y 小；没有堆 = 房间的后半边），而且不刷在门边上：不给它们放宽到"不管离门多近"的那一档，三档都不行就挑一个离门落点最远的点（`Room._farthest`）。**障碍在堆定下来之后才摆**（`Room._populate` 的顺序：门内侧的留空 → 堆 → 障碍 → 怪物，任务 26）：堆的范围四周再留 `PACK_CLEAR`（16 px）并进"不准放障碍"的区域，一堆怪不会被障碍拆开、堆心也不会为了躲障碍被挤到单元的一角。**障碍的数量按地面的面积算**（`_obstacle_budget`：每一"屏的地面"最多 `MAX_OBSTACLES` 块，和一屏的房间一个密度；3 x 2 的房间最多 24 块、3 x 3 的 42 块，一屏的房间照旧 2 块）。**门内侧的留空按房间的大小放大**（`_door_keep_out` / `_keep_scale`）：一屏的房间是 240 x 200（左右门）/ 240 x 128（上下门），房间在某个方向上每多一个单元、这个方向上的尺寸放大一半（3 个单元宽的房间里左右门往里 480、上下门沿墙 480 宽）。调试绘制（F1）用淡蓝色的框画出当前房间每一堆的范围、淡紫色的框画出每扇门内侧的留空。HUD 右上角状态面板的右列有一行 `Points  用了的 / 房间的怪物值`（精英房会超出房间的：精英是另加的）。

**状态与界面**：规则和数据在 `Player`（等级、经验、`_refresh_stats`、特殊能力条）、`Inventory`（物品栏、金币、买卖和回购）、`SkillBook`（`RefCounted`，用 `changed` 等信号通知）、`RunLog`（这一趟地牢的记录，通关结算用）、`QuestLog`（任务日志和成就，挂在 `Player.quests`，见下面「任务 / 成就」）。`HUD` / `ItemUI` / `SkillUI` / `CharacterUI` / `QuestUI` / `WorldMapUI` / `ClearUI` / `ShopUI` / `SystemUI` 都是 `CanvasLayer`，没有 .tscn，用 `UiKit` 的 panel / label / button 在代码里搭；它们只读状态、发信号，不写规则。`SystemUI` 在树里排最后、`WorldMapUI` 倒数第二（开着的那个排在输入链的最前面、先截住按键；关着的什么都不做），`ItemUI` 的 layer 是 2、`ShopUI` 是 3（物品栏窗口的上面、它的提示框那一层 [10] 的下面），`SystemUI` 是 15，Game 的黑屏过渡层是 100。**提到最前换的就是这个 layer**（`UiWindow`，见下面「界面窗口」）；横幅自己一层（5）。Esc 的次序跟着树里的先后：大地图 → 商店 → 物品栏 → 技能 → 人物 → 任务 → 结算画面 → `Game`（没人要 = 开系统菜单）。`ClearUI`（通关结算画面）排在 HUD 的前面，所有窗口里 Esc 最后才轮到它；它的面板和技能 / 人物窗口一样登记在 `ItemUI.extra_areas` 里（手里拿着物品点上去不算扔）。界面里的文字都显式过 `I18n`（`main.gd` 关掉了引擎对 Label 的自动翻译）；换语言后 `I18n` 遍历场景树，调各界面的 `retranslate()` 重写写死的文字，自绘控件在 `_draw` 里翻译、被重画一遍。选人界面 `TitleScreen`（`title.tscn`）是单独的场景、项目的入口，见下面「存档 / 选人界面」。

**可破坏物（和 DNF 地牢里的木桶 / 罐子一样，任务 29）**：地牢房间里的东西，人物这一边的攻击打中会碎，碎了可能掉东西。它不是怪物：没有名字和血条、不计入清房、不被击退、不吃状态。

- **数据**：种类在 `data/breakables.json`（`BreakableDB` / `BreakableDef`，格式见配置表）；哪个地牢摆哪些在 `world.json` 的 `breakables` / `breakable_count`（`WorldDB`，写法同刷怪表：`[{id, weight}]`；没配种类 = 这个地牢没有）。`DungeonDef.roll_breakables(单元数, rng)`：**每个单元（一屏）掷一次 `[最少, 最多]` 个**，每个按权重抽种类，不看怪物值。
- **节点** `Breakable extends Obstacle`（`scripts/breakable.gd`，生成走 `BreakableDB.spawn(id)`，不写场景）：没碎的时候是一块地形（挡路的那些登记进 `BattleSpace.obstacles`），另外登记在 `BattleSpace.breakables`。节点原点 = 占地区域的左上角；**落脚点** = 占地区域的中心（`foot()`），**它的格按落脚点算**；**受击框** = 占地区域往上长 `height`（`hurt_box()`），由 `size` / `height` 算出来、不依赖画法。挨一下 `left` 减 1、闪一下白，没碎的身上留一道裂纹；挨够了 `_break`：先从两份登记表里注销（立刻不挡路，掉下来的东西挑落点时不用绕开它）→ 掉东西 → `queue_free()` → 最后发 `breakable_broken`（`main.gd` 在它站的地方放一滩碎片 `DebrisFx`，挂在 FX 层）。
- **摆放**（`Room._place_breakables`，`_populate` 里排在障碍之后、怪物落点之前）：位置和障碍同一条规矩（`_pick_rect`：让开每扇门内侧的留空、怪物的堆、已有的障碍和先摆的可破坏物）；占地区域并进 `blocks`，**怪不刷在它里面**。用**另一条随机数流**（种子 `hash([rng.seed, "breakables"])`）：摆不摆它，怪和障碍的位置一样。起点房 / 奇遇房不摆；没清空的房间再进来是重建的（打碎的也回来了），清空过的再进来是空的（和障碍一样）。城镇里不摆。
- **结算**（`BattleSpace._resolve_breakable`）：在 `_resolve` 里**排在实体之前**——一个判定框先碰可破坏物、再碰人。只有**人物这一边**（`Entity.Team.PLAYER`：人物、召唤物、他们的飞行物 / 持续区域）的判定框打得碎，怪物的招从它身上穿过去。碰得到 = 没碎、在同一块场地、这个判定框没碰过它（`victims`，多段的每一段各算一下），并且：持续区域 = 它的落脚点在椭圆里（不看格），近身 / 飞行物 = 判定框和受击框相交 **且同格**。**不掷命中（必中）、不暴击、不顿帧、不算"打中"**（没有 `hit_landed`、不进命中统计、特殊能力条不涨），只发 `breakable_hit(attacker, hitbox, breakable)`。不穿透的飞行物打中它就没（`Projectile` 听 `breakable_hit`，和它听 `hit_landed` 一样）：挤在它跟前的怪不挨这一下；穿透的、近身的照旧两样都打。
- **掉落**（`Breakable._drop_rewards`）：按它自己的掉落表掷（`DropDB.roll` / `roll_gold`，和怪物共用 `drops.json` 的表），按房间的等级、吃地牢难度的 `drops` / `gold` 倍率，没有精英 / Boss 的身份倍率。撒出来的东西算怪物掉的（`GroundItem.dropped`）：捡起来记进这一趟的战利品。
- 调试绘制（F1）：粉色的框 = 受击框，写着 `B` + 还剩几下。截图 30d ~ 30i。

**底部一排（和 DNF 一样，整体居中）**：物品快捷栏（`ItemUI`）| 生命值条 / 法力值条 / 特殊能力条（`HUD`）| 技能栏（`SkillUI`），三块是同一种面板、一样高，贴在经验条（`CharacterUI`）上面。横向位置都由 `UiKit.bottom_row()` 算，各自 `UiKit.place_in_row()` 摆；技能 / 人物 / 物品栏三个窗口的底边是 `UiKit.WINDOW_BOTTOM`（底部一排的上面再留 12）。技能树是 5 列 × 5 行（`SkillDB.TREE_COLS / TREE_ROWS`），技能窗口里只露 4 行（320 × 240 的视口，多出来的行要滚，见下面「界面窗口」）：窗口 348 × 339、上沿 277，城镇里正好在说明面板（到 236）的下面，地牢里压着说明面板的最后一行（那一行让位）。人物属性窗口（`CharacterUI`）高约 510：23 行属性表（多了异常抗性和 HP / MP 的恢复量）+ 属强 / 属抗那一块（`ElementTable`：列标题一行 + 四种属性各一行，属强、属抗两列并排，括号里是加成；两块的行合在 `_rows` 里），上沿在 y ≈ 106，压进左上角的说明面板（默认摆法下城镇里 6 行、地牢里 9 行说明全被压到，只剩标题和地名 / 等级那一行）——被它压到的行收起来（让位），不想让它压着什么就把窗口拖走。三条状态条（`HUD.VitalsBar`，自己画）生命值在上、法力值在下、特殊能力条在法力值下面。物品栏窗口上方的增益图标那一排（`SkillUI.BuffStrip`）接着画人物身上的减益和异常状态（同一种状态图标 + 还剩几秒）。右上角在地牢里是状态面板（分格、命中 / 打空 / 回避的统计、异格穿透、命中规则 + 小地图），在城镇里是城镇小地图（见下面「城镇小地图」），两块面板贴着同一个角、互斥。

**城镇小地图（和 DNF 一样，任务 27）**：城镇里右上角是 `HUD._town_panel`（220 宽，底边在 280，不压右下角的物品栏窗口），面板从上到下：标题（城镇的名字）、`TownMap`（自己画的控件）、焦点街区的名字和它里面有什么。小地图上每个街区一个方块（最大 36 px，和地城小地图一样大；3 行的城镇 124 高），按它在地图上的格子摆、整个城镇居中，城镇比小地图大时方块缩小。**没有战争迷雾**（城镇是安全区，一开始全画出来；走过的才亮 / `?` 是地城小地图 `Minimap` 的规矩），当前的街区涂金色。**连线 = 走得通**（`PlaceMap.can_walk`：那边得有街区，而且两边的场地上都有这个方向的出口——城镇布局 `DungeonLayout.from_cells` 上的相邻是纯几何的，只有一边有出口的走不过去），开放的街道（左右两头）粗线、门洞 / 台阶（上下）细线。**街区里有什么**只列有用途的（`TownMap.entries(place)` 是唯一出处，记号和文字都读它）：通向区域的门（`Place.portals` → `WorldDB.area`；世界地图里没有的区域不列）画在方块的上沿（门立在后墙脚下），朝上的箭头、颜色 = 那个区域在世界地图上的颜色；开店的 NPC（`Place.keepers()`：摆设里 `shop` 指向配置里有的商店的，`Prop.is_keeper()`）画在方块的下沿，深色的圆 + 金色的 `$`；头顶带着任务记号的 NPC（`Prop.quest_mark`，任务 40）把记号画在方块的正中（小一号，`UiKit.draw_quest_mark`），面板下面多一行 `Quest   <NPC>`（能接 / 能交的金色，接着还没够的灰色）。记号的横向位置和它在街区里的真实位置成比例。**悬停**：不接鼠标，每帧轮询（和 `MonsterTag` 一个做法）；鼠标停在哪个街区上，那个方块描一圈白边；**焦点**（停着的那个街区，没停 = 人物所在的街区）变了就发 `focus_changed`，面板下面写焦点街区的名字和它里面有什么（一样一行：`Gate   Grand Woods` / `Shop   Forge`；至少留 3 行的高度，面板不跟着鼠标跳）。换街区时焦点当场就换（镜头还在滑）；换地点时 HUD 把新的 `PlaceMap` 接给小地图（`Game` 每次进城都整个换掉它），进地牢时断开。测试 / 截图读 `town_panel()` / `town_map()` / `town_info_texts()`。面板被开着的窗口压到的行收起来（让位，见下面「界面窗口」）；小地图自己藏着的时候鼠标停在它原来在的地方不算悬停（`TownMap._process` 看 `is_visible_in_tree()`）。

**界面窗口：拖动 / 记住 / 提到最前 / 面板让位（和 DNF 一样，任务 32）**：技能 / 人物属性 / 物品栏 / 任务手册 / 商店 / 结算画面六个窗口各挂着一个 `UiWindow`（`scripts/ui_window.gd`）：界面建好窗口之后调一次 `UiWindow.attach(self, _window, 标题那一行, "skills")`。大地图不挂（它压暗全屏、排在输入链的最前面）。

- **位置就是 Control 自己的锚点 + 偏移**，不另造格式。默认摆法 = 界面建窗口时写的那一套（`UiWindow._home`，attach 时记下：各界面都用偏移把位置和大小写死，排版前后一个样），"回家"就是把它套回去。
- **拖动**：标题那一行是把子（`mouse_filter = STOP`，里面的 Label / 弹簧 IGNORE），按下左键挪过 `UiWindow.DRAG_MIN`（4 px）才算拖；拖的时候整扇窗口跟着鼠标（按下那一刻鼠标指着窗口上的哪一点，拖的时候还指着它——`_grab` 按**按下事件的坐标**算），始终留在屏幕里。按下就松开 / 手只抖两三像素 = 只是点了一下，什么都不变。
- **松开时贴到最近的屏幕角**（窗口的中心在哪两个半边，`_nearest_corner`）：四条边的锚点都是 0 / 1，之后窗口内容变长（商店的货单多了几行）朝着**离开那个角**的方向长（`grow_horizontal / vertical`），不会自己去压底部那一排。结算画面的默认摆法是底部正中（锚点 0.5，两头长）。
- **记住**：`settings.cfg` 的 `[windows]` 一段，一个窗口一项 `[锚点 l, t, r, b, 偏移 l, t, r, b]`（`UiWindow.save_path`，和语言选择是同一个文件；测试 / 截图脚本换成自己的）。拖完就写盘；读的时候写坏的（不是 8 个有限的数、锚点不贴着一个角）当没写；读进来之后 / 窗口内容变了大小，跑到屏幕外面的那一截挪回来（`_clamp`）。**右键点标题 = 回默认摆法**并抹掉那一条。按安装记，不按角色记。
- **提到最前**换的是各界面的 `CanvasLayer.layer`：提上去的那个在 `UiWindow.TOP_LAYER`（4），上一个被提的回到自己原来的图层（`base_layer`）；同一个图层里叠着的两个窗口，按下去提的是场景树里排在后面的那个（它画在上面、真正收到这一下）。提的时机：**窗口显示出来的时候**（打开、结算画面弹出）和**鼠标按在开着的窗口上的时候**（`UiWindow._input` → `raise_at`，在窗口自己收到这一下之前）；关着的窗口不算。横幅在它上面（5），提示框（10 / 11）、技能的重置确认框（12）、大地图（20）、黑屏过渡（100）更上面；Esc 的次序跟着场景树的先后，和图层无关。
- **钉在最前面**（`UiWindow.pin`）：界面在自己那一层里放了必须盖住所有窗口的东西时把自己钉上——物品栏界面手里拿着物品（铺满屏幕、接"点到窗口外面"的背板）或丢弃确认框开着、商店界面的确认框开着。钉着的界面在 TOP_LAYER，别的窗口提不上去（不然物品栏窗口里的格子会抢走确认框按钮上的那一下）。`ItemUI._sync_pin` / `ShopUI._sync_pin` 在状态变了的地方调（物品栏的在 `_refresh` 里）。
- **面板让位**（`HUD._yield_to_windows`，每帧）：左上角的说明面板、它下面的任务追踪栏、右上角的状态面板 / 城镇小地图面板，**被开着的窗口压到哪一行，那一行就先收起来**（开着的窗口的矩形问 `UiWindow.open_rects()`；任务窗口的说话面板不是窗口、也压得面板让位：`UiWindow.watch_panel`；嵌在 BoxContainer 里的一列一行一行看），面板跟着变矮，不会出现半行字被窗口压着；一行都不剩的时候整块面板连底板收起来。三块面板显不显示 = 按地点该不该显示（`_status_wanted` / `_town_wanted`）and 还有没被压掉的行，每帧在这里定，**外面不能直接改它们的 `visible`**（截图脚本缩小镜头拍整个房间用 `HUD.set_panels_hidden`）。
- **横幅**（`HUD.BANNER_TOP`，308 ~ 364，自己一层 `HUD.BANNER_LAYER` = 5）：夹在左上角的说明面板（地牢里 9 行，到 305）和结算画面（顶在 368）之间。以前顶在 296（字坐在说明面板的底边上）；340 的话通关时被结算画面切掉下半截。小地图高的布局里状态面板的底边到 332，和横幅的上面二十来像素叠着（那一块是面板底上的留白）。开着的窗口压不住它。
- **默认摆法**：技能窗口 348 × 339、上沿 277（树只露 4 行），人物属性窗口 248 × 510、顶在 106，物品栏窗口顶在 294，三个正好占满一屏的宽度（16 + 348 + 8 + 248 + 2 + 642 + 16）。人物属性窗口摆在窗口带的哪儿都压进说明面板（躲不开，量过），靠让位。
- **提示框**（`UiKit.place_tooltip`，物品栏 / 技能 / 商店共用）：鼠标右下 18 px，右边放不下翻到左边；**下面放不放得下按窗口带的底边算**（`WINDOW_BOTTOM` 616），放不下翻到鼠标上面——不去压窗口最下面的操作提示和底部那一排。
- **技能树滚动**：树放在 `SkillUI.TREE_VIEW`（320 × 240）的 `ScrollContainer` 里（`SkillTree.GAP` 16：5 列 304 px，加 8 px 的滚动条正好 320），比它高就滚（滚轮 / 滚动条），窗口的高度不跟着树的行数长。只露出来一截 / 滚出视口的格子不算露着（`SkillUI._shown`，`_slot_at` 不认）；`SkillUI.reveal(id)` 把一个技能滚进视口——截图 / 测试里要停在第 5 行的技能上先 `reveal`。

**系统菜单 / 选项窗口（和 DNF 一样按 Esc，任务 33）**：`SystemUI`（`scripts/system_ui.gd`，layer 15，节点在 `main.tscn` 里排在最后）只显示、发请求，开 / 关由 `Game` 说了算。

- **谁开**：Esc 在输入链上走到 `Game` 都没人要（大地图 / 商店 / 物品栏 / 技能 / 人物 / 结算画面开着的话照旧先一个一个关）= 没有窗口开着 → `Game._unhandled_input` → `open_system_menu()`（`can_open_system_menu`：人物没被锁着输入——切换地点 / 换街区 / 换房间、大地图和菜单自己开着的时候人物都锁着，所以只看这一条）→ `menu_open = true`（人物锁输入，`Game._physics_process` 每帧再锁一遍：流程收尾的时候会把输入解开）→ 发 `system_menu_requested`。开着的时候 `SystemUI` 排在输入链的最前面：Esc 逐级退回（确认框 → 设置窗口 → 系统菜单 → 回到游戏），别的按键都截住（R / B / N / I / K / P / 技能键到不了别的界面和 `Game`），只有换语言的键照旧放过去（和大地图一样）；改键等着按键的时候按键在 `_input` 里就收下（`set_input_as_handled`：不会传给有焦点的按钮，不然刚绑完又等着按键）。**模态**：铺满屏幕的一层压暗并挡住鼠标；打开时把物品栏 / 技能界面的提示框收掉（它们开着的话会留在压暗层的上面）；别的窗口不关，开在它后面。
- **系统菜单**（屏幕正中）：`SYSTEM` + Options / Character Select / Quit Game，鼠标点（没有键盘导航）。Character Select / Quit Game 先弹确认框（地牢里返回角色选择多一句 "The current dungeon run is left behind."；菜单先藏起来，确认框比它小），确认了 `close()` 再 `Game.return_to_title()`（`save_game()` → 换回 `title.tscn`）/ `Game.quit_game()`（`save_game()` → 退出）——**都先把没写的存盘**。测试里 `Game.leaves = false`：只发 `returning_to_title` / `quitting`，不真的换场景 / 退出（会掐掉测试进程本身，见「已知的坑」）；这两条路用探针单独验过。
- **选项窗口**（屏幕正中的对话框，不挂 `UiWindow`：不可拖、不记位置）：标题 + `Back`（回系统菜单，和 Esc 一样）+ 页签 `Game` / `Keys`，最下面一行状态（刚做了什么 / 为什么没做成，换页 / 回菜单时清空）和 `Reset to defaults`（开关和按键都回默认）。**Game 页**：语言（每种一个按钮，当前的金字）、`Skill command input`、`Confirm selling rare or better` 两个开关（`UiKit.button` 写 ON / OFF，点一下换一下；下面一行灰字说明，回了 MP 的话写回百分之几）。**Keys 页**：`Settings.ACTIONS` 排成 3 列，每个动作名字 + 两格键位（空格位是 `—`）。点一格 = 等着按键（那一格写 `...`，状态行写着 Esc 取消；单按 Shift / Ctrl / Alt 不算，Esc 取消），按下的键交给 `Settings.bind`：交换了写 `Swapped with X`，没换成写 `Every action keeps at least one key.`；右键一格 = 清掉（等着按键的时候右键 = 取消这次改键）。
- **键帽都从输入映射读**（任务 21 的那条）：入口还是 `SkillDB.action_key(动作)`（问 `Settings.primary_key`：第一格的键，空着是第二格；`Settings.key_text` 把方向键写成 ↑ ↓ ← →，别的键名过 `I18n.t`——表里有 `Space` / `Enter` / `Escape` 的中文，单字母 / 数字 / F1 ~ F12 不用翻；引擎内置的 `ui_cancel` 现问 `InputMap`），`SkillDB.slot_key(i)` 是技能栏第 i 格。说明面板的每一行都是带 `%s` 的模板（方向键按"每套键一组"写：`WASD / ↑←↓→`），快捷栏 / 技能栏格子的键帽在各自界面的 `retranslate()` 里重写，大地图的提示、扔东西的确认框、选人界面的提示也都读它。改了按键 / 开关 → `Settings._changed()` → `I18n.refresh_texts()`，和换语言走同一套。玩家把几个动作改成长键名（`Page Up` 这类）的时候说明面板会跟着变宽（探针量过：三个长键名，中文的城镇面板右沿到 630，压到门牌；默认的键最宽 594，不压）——面板的宽度是被最长的一行撑出来的，默认的键不会变宽；要让它在任何键名下都不变宽得给面板定上限（任务 33 的后续可做）。

**特殊能力条**（DNF 的职业专属能量）：角色有没有特殊能力、怎么涨怎么衰减在 `character.json` 的 `special`（`CharacterDB.special()`，null = 没有 → HUD 不显示那一条）。规则在 `Player`：打中 / 打死 / 被打中 / 放技能 / 每秒按配置涨（`_tick_special`、`_on_hit_landed` 听 `BattleSpace.hit_landed`），一段时间没涨就衰减；技能的 `special` 消耗在 `_cast_skill` 里扣，不够时放不出来、发 `skill_failed`，MP 和冷却都不动；重生清零。自己上的持续伤害把怪打死算一次 kill（`_on_ailment_ticked`），一跳本身不算打中、不涨 hit / hurt。

**自然回复（和 DNF 一样，任务 36）**：HP / MP 每秒各回一点——`每秒回复量 = CharacterDB.regen(键, 等级) ×（1 + 体力 / 精神 ÷ 除数）×（1 + 回复量的加成 / 100）`。`character.json` 的 `regen`（`hp` / `mp` 各一份 `{base, per_level}`，单位是每秒，整块不写 = 都不自然回复）是按等级的那一部分；体力 / 精神放大恢复量和放大 HP MAX / MP MAX 用**同一个除数**（DNF：体力 / 精神每 250 点恢复量 +100%）；回复量的加成是属性键 `hp_regen` / `mp_regen`（%，装备 / 被动 / 增益 / 减益都能给，DNF 的「HP恢复量 +15%」，**先加总再乘一次**）；整体夹到 >= 0。规则在 `Player._tick_regen`（`_physics_process` 的末尾）：死了不回、回到上限为止，受击 / 倒地 / 顿帧里照回，不飘字；HP 是整数，小数先攒在 `_regen_carry` 里够 1 点再加，满了的时候攒着的清掉。**什么时候回满**（`Player.restore()`）：升级（听 `level_up.restore`）、通关（`Game._on_dungeon_cleared`：普通地下城通关之后 HP / MP 重置）、复活（`reset`）、读档（`apply_save`）；进地牢 / 回城 / 换街区 / 换房间带着当前的走。人物属性窗口里 `HP Regen` / `MP Regen` 两行照 DNF 写成每分钟的整数（`%s/min`），括号里是回复量的加成。

**消耗品的效果（DNF 的药水 / 药剂 / 世界仪 / 技能书，任务 38）**：一个消耗品可以带几种效果，都写在 `items.json` 那个道具的 `effect` 里（键见配置表和 `ItemDB` 的文件头），规则只在 `Player.use_consumable` 一处。数值都是测试数据。

- **什么时候能用**：人活着、没被锁输入（切换地点 / 房间）、这一种不在冷却中；**被控制着（眩晕 / 冰冻 / 束缚）照样能用**——快捷栏的数字键走 `ItemUI._unhandled_input`，不看人物的状态，解异常的药就是留着这时候用的。
- **没效果不消耗**（和 DNF 的满血不喝药一样，管所有效果）：先一样一样看做不做得成（`Player._use_effect`）——回了多少 HP / MP（回到上限为止）、增益挂不挂得上、解掉了几种、免疫挂不挂得上、行开不开得了、学不学得了；一样都没成就什么都不改、不进冷却、不发信号（加 SP 总是有效）。做成了才扣一个（`Inventory.consume`）、进冷却（`cooldown` > 0 的）、发 `item_used(def, result)`——`result` 是实际发生了的（`hp` / `mp` 回了多少、`buff` / `immunity` / `expand` 挂上了没、`cure` 几种、`sp` 多少、`learn` 技能 id），`main.gd` 按它在头顶飘 `+N HP` / `+N MP` / `Inventory expanded` / `Learned <技能名>`（同时几句一句一句往上叠，一句 26 px）；增益 / 解异常 / 免疫不飘字（状态条里看得到）。
- **回 HP / MP**：`hp` / `mp` 固定值、`hp_pct` / `mp_pct` 最大值的百分比，可以同时带（雷米援助那种）。不吃体力 / 精神（没核实到）。
- **增益药水**（`buff`：`time` 秒、`stats` 属性加成、`armor` 霸体，`name` 不写 = 道具自己的名字）：和技能的增益同一本账（`Player._buffs`，键是道具的 id），属性进 `_refresh_stats`、`armor` 让 `has_super_armor()` 为真，到时间 `_tick_buffs` 去掉。**同一种再喝：身上那个剩下的时间比这一瓶的短才刷新**（不叠），否则没效果；不同的药水各挂各的。带增益的药水不能和技能重名（`SkillDB.book_errors` 报错：两边的增益记在同一本账上会互相顶掉）。
- **解除 / 免疫**（`cure` / `immunity`）：`cure` 是 `"all"` 或一种异常的 id，身上有能解的才算有效（`Entity.cure_ailments`）；`immunity` 是这之后的几秒里新的异常状态上不了（`Entity.ailment_immunity`，`can_take_ailment` 先看它——持续伤害也上不了），剩下的时间比这一瓶的短才刷新；`statuses()` 里当一项状态列出来（淡蓝色、写着 `A`，人物的状态条里看得到），死了 / 重生 / 读档清掉。只拦新上的：已经挂在身上的靠 `cure`。
- **技能书**：`sp` = 得多少 SP（走 `SkillBook.add_sp`，头上飘 `SP +N`）；`learn` = 一个技能 id，**只教还没学的**（学到 1 级、不花 SP，`SkillBook.learn_free`：已经学了的不算效果，人物等级 / 前置照 `why_not_learn` 的那几条查；SP 的账上这一级照样算花掉了，等于白得这一级的 SP）。`learn` 指的技能在不在由 `SkillDB` 读完了查（道具表在依赖的最底下，读的时候不能反过来问技能表）。
- **配置校验**（`ItemDB._parse_effect` / `_parse_buff`）：写坏了的每一样报一条、不收，别的一样照收。界面：提示框的 `Use: …` 是 `ItemDB.describe_effect` 拼的（`Restores 30% of MP MAX · Removes all ailments` 这种，圆点分开；增益写 `Strength +20 · Super Armor for 60 s`），物品栏 / 商店共用。

**技能的重置（和 DNF 一样花金币，任务 38）**：规则在 `skills.json` 的 `reset`（`SkillDB.reset_cost(已经重置过几次)`：第一次 0，之后 `base + step × (n − 1)`、不超过 `cap`；不写 = 不要钱）。次数记在 `SkillBook.resets`（`reset_all` 自己加一，进存档）。花钱的入口是 `Player.reset_skills() -> String`：钱不够返回原因（`Not enough gold  (200 G)`，已翻译）、什么都不改；够了扣钱（`Inventory.spend_gold`）再 `reset_all`。技能窗口标题旁的按钮写着 `Reset`（免费）/ `Reset  200 G`，钱不够变灰、点不动（`_confirm_reset` 里再拦一道）；确认框的说明最后一句是这一次花多少（`This time it is free.` / `This time it costs 200 G.`）；金币变了（听 `gold_changed`）、重置过、换语言都重写（`SkillUI._sync_reset_button`）。

**任务 / 成就（和 DNF 的任务手册 / 成就系统一样，任务 40）**：数据在 `data/quests.json`（`QuestDB` / `QuestDef`）和 `data/achievements.json`（`AchievementDB` / `AchievementDef`），格式见两个 DB 的文件头；目标和成就的条件是同一套词汇 `QuestGoal`（`kill` / `collect` / `clear` / `talk` / `level` / `break`，成就多 `loot` / `quest`、没有 `collect` / `talk`）。规则和状态在 `QuestLog`（`RefCounted`，挂在 `Player.quests`），界面是 `QuestUI`。表里的任务 / 成就和 NPC 都是测试数据。

- **终身计数**：任务日志里记着一辈子的几笔 `counters`（键见 `QuestGoal.key()`：`kill:` 任意怪 / `kill:slime` 某一种 / `kill_rank:boss` 某一种身份，`clear:` / `break:` / `loot:` / `item:slime_jelly` / `talk:guard` / `quest:` / `quest:main` 同理），成就看的就是它。事件由 `Game` 记进去（`_bind_quests`）：怪死了（`BattleSpace.entity_died`；召唤物不算；不管是谁打死的都算人物的，和经验一样）一次记三笔、可破坏物碎了（只有人物这一边打碎的）、通关了（真的打过怪的房间才算，和结算画面同一个条件）、捡了东西（`Player.item_picked`，买来的不算）、和 NPC 说了话、交了任务。物品栏变了、升级了、读档之后让它再看一遍（`check`）。记 0 笔不算记。
- **进度 = 接了之后的差**：接任务的时候每个目标把它看的那一笔计数抄一份（`active[id].since`），接之前打的不算（和 DNF 一样）；`collect` 看现在的物品栏、`level` 看现在的等级，这两种不看计数。进度夹在 0 ~ 要多少（`progress_of`）。
- **接**（`can_accept` / `accept`）：等级够、`requires` 都完成过、一次性的（`main`）没完成过、每日的今天（`daily_reset_hour` 点换一天）没完成过、同时接着的没到 `max_active`（非主线的没到 `max_side_active`）。主线接上就追踪（追踪着的没到 `track_max`）。
- **交**（`complete`）：目标都够了才交得成；主线过了等级（人物等级 ≥ 任务等级 + `past_after`，`is_past`）的不看目标就能交。`auto` 的目标够了当场交并发奖（`_settle`，交成了一个再从头看），别的回 `turn_in` 那个 NPC 那儿交。交成了：拿走 `collect` 的东西（`keep` 的不拿；快捷栏里的先拿，`Inventory.take_items`）、发奖（经验可能连着升级 / 金币 / 道具）、记一笔 `quest` 计数、发 `quest_completed` / `changed`。东西不够、奖励的道具物品栏放不下：什么都不改，返回原因（已翻译）。先把它记成"不算接着的"再拿东西发奖——发奖会让人物升级，任务日志在交到一半的时候再看一遍，不能把它再交一遍。
- **完成过去的任务**（`catch_up`，和 DNF 一样）：过了等级、还没完成的主线（`past_quests`，按等级、配置里的顺序）一个一个完成掉，接没接着都算、奖励照发；奖励放不下就停在那一个，返回交成了几个。
- **成就**（`_check_achievements`）：还没达成、条件够了的成就达成——加分、发奖、发 `achievement_unlocked`；总分到了更高的一档发 `stage_changed`（`main.gd` 用横幅报，排在正显示着的横幅后面：`HUD.queue_banner`）。发奖升了级再看一遍。成就点不存，读档时按达成了的重算。
- **NPC**：`towns.json` 里 NPC 摆设多写一个 `npc`（这个 NPC 的 id，一个城镇里不能重；`TownDB.has_npc` / `npc_name` / `npc_where`）。头顶的记号 `QuestLog.npc_mark`：有在这儿交的（金色的 ?）最要紧，然后是有能接的（金色的 !），最后是接着还没够的（灰色的 ?）。`Game._update_npc_marks` 每帧刷，同时定它能不能说话（店员，或者有任务上的事）。人物走到它旁边按 X（`Player.nearest_npc` 只认 `talkable` 的）：`Game._on_talk_requested` 先记一笔 `talk:`，它有任务上的事就发 `npc_talk_requested`（`QuestUI` 开说话的面板），不然是店员就开商店。说话的面板不锁人物，走出 `Game.SHOP_RANGE`、换地点、开大地图时 `Game.close_dialog()`。
- **界面**（`QuestUI`，图层 1，在 `main.tscn` 里排在 `CharacterUI` 前面，所以 Esc 先关人物窗口再关它）：**任务手册**（L 开关，能拖的窗口，`UiWindow` 的名字是 `"quests"`；默认在屏幕正中、560 × 418、顶在 90）四页——进行中 / 可接 / 已完成 / 成就，左边一列清单、右边是选中的那一个的说明（名字、种类、找谁接 / 找谁交、说明、每个目标的进度、奖励）；进行中的能追踪 / 不追踪（`track_max` 满了按钮是灰的）、放弃（先确认）；可接的 / 已完成的只看——接 / 交任务要回 NPC 那儿。标题旁的 `Finish past quests  xN` 是 `catch_up`。**说话的面板**（屏幕正中，不可拖）：能交的、能接的在前，接着还没够的在后面（灰色，右边写几个目标够了），每行右边是 `Complete` / `Accept`，点一行下面写它的说明，店员的话最下面还有 `Shop`。接上 / 交成了、这个 NPC 没别的事了就收起（每帧在 `QuestUI._process` 里让 `Game` 关）。**任务追踪栏**（`HUD`，说明面板的正下方，隔 8）：追踪着的任务各一段（名字按种类上色，下面每个目标一行"做什么 对象 现在的 / 要多少"，够了的绿色），没有追踪的就不显示；它和说明面板在同一个 `VBoxContainer`（`HUD._left`）里。**头顶的飘字**（`main.gd`）：接了 / 交了任务（交了的把得了什么再飘一行）、达成了成就在低处（−110、−136，第三句起跳到那一排的上面）；`SP +N`、升级 / 新难度、区域 / 地牢开了是另一排——没有任务提示时和原来一样（SP −110、升级 −142、解锁 −170 起一行一句），上面有任务提示就让路（第二句在 −136，升级那一排往下让一行，下面有 SP 再让一行）；**这一帧只有解锁的报信、没有升级 / SP 的**（交任务开出的区域）解锁的头一行排在升级的位置上，和第二句任务提示隔一行；同一帧里升了几次 / 得了几次 SP 并成一句（`LEVEL UP!  x2  ·  Lv.3`）；排布只认这一帧里已经飘出来的句子（`_process` 的开头清空）。
- **存档**：`SaveDB.VERSION` 4，人物那一段多一块 `quests`（接着的任务、每个目标接的时候的计数、追踪没、完成过几次、每日任务的重置日、终身计数、达成了的成就），3 版的照读（什么都没接着）。尺度同存档（修到能玩）：不认识的任务 / 成就丢掉，计数只认 `_counter_known` 认得的那几种键。

**怪物头顶的信息 / 大血条（和 DNF 一样）**：每只怪物进场景树时挂一个 `MonsterTag`（自己画，不在场景里）：一行「Lv.等级 + 名字」，下面是生命条，跟着包围盒的顶边走。身份（`Monster.rank`，由 `Room._populate` 在刷怪时定）决定怎么画：普通怪被打中之后显示 5 秒（`LINGER`）、鼠标停在它身上时也显示、身上带着异常状态 / 减益时也一直显示；精英和 Boss 一直显示，名字是绿 / 橙色，条更大。普通怪的名字按和人物的等级差上色（`MonsterTag.name_color`：高 10 级红、高 4 级黄、相近白、低到经验开始打折灰）。生命条分几层在怪物表的 `hp_bars`：一层一种颜色、上面几层先掉（`Monster.hp_row_fill`），头顶的条和 HUD 的大血条共用 `MonsterTag.draw_hp_bar`。HUD 的大血条（`HUD.BigBar`）在底部那一排的上面、屏幕正中，一次只跟一只：房间里有活着的 Boss 就一直跟 Boss，否则跟最近打中的一只精英（听 `BattleSpace.hit_landed`），怪死了 / 换房间就收起来。进了有 Boss / 精英的房间，屏幕中央的横幅报一下它们的名字。精英的掉落 / 经验不用另做：精英就是怪物表里它自己那一行，要和普通的不一样就另写一种怪放进 `elites`。生命条下面一排状态图标（身上有异常状态 / 减益时，`StatusIcons`），鼠标停在怪身上时图标下面写出名字和还剩几秒（`tag.status_text()`，测试读它）。

**装备的进阶（和 DNF 一样，任务 37）**：规则在 `GearDB`（`data/gear.json`：怎么磨、修理单价、强化的成功率 / 后果 / 花费 / 加成、分解的产物），钱和物品的改动在 `Inventory`，界面是商店窗口多出来的三个页（`ShopUI`）和物品栏窗口（`ItemUI`）。数值都是测试数据。

- **装备记实例**：一件装备是 `ItemStack` 上的一份自己的数据——强化等级 `plus`、耐久 `durability`（小数；显示用 `durability_shown()` 向上取整，`durability_lost()` = 掉了几点）。装备强制一件一格（`max_stack == 1`，数据才有地方放），拖动 / 整理 / 扔在地上 / 卖进回购都整件地挪、数据跟着走（`ItemStack.split` 也带着）；新建的都是新的（没强化、满耐久）。名字前面的等级是 `ItemStack.prefix()`（`+3 Iron Sword`：格子、地上的物品、货单、提示框、飘字共用）。
- **耐久**：部位的默认值在 `items.json` 的 `slots`（`durability` 最多多少、`wear` 什么时候磨：`attack` = 人物打中一下（武器）/ `hit` = 人物被打中一下（防具五件）），道具可以自己写 `durability` 盖掉；都不写 = 不磨损（称号、首饰、特殊装备）。一下磨多少在 `gear.json` 的 `wear`。`Player._on_hit_landed` 里打中了调 `Inventory.wear("attack")`、被打中了 `wear("hit")`：身上会这样磨的每件各磨一点（对齐到千分之一、最低 0），已经磨损的不再磨。磨了发 **`worn`**（耐久是要存盘的数据：`Game` 听它记一笔要存；开着的提示框重写耐久那一行）——**不发 `changed`**，格子里的东西没挪、属性没变；刚磨到 0 的发 `gear_worn_out`（`main.gd` 在头顶飘红字 `<名字> worn out`）再发一次 `changed`。**磨损了 = 这一件的属性、强化的加成、套装的件数都不算**（`Inventory.stat_totals` / `set_counts` 跳过它），修好就回来；不耽误穿着、不拦出手。格子的图标泛红，提示框里耐久那一行变红、后面写 `worn out, its stats are off`。
- **修理**：`修理费 = 掉了几点 × 单价`，`单价 = ceil((base + per_level × (装备等级 − 1)) × 稀有度倍率)`（`GearDB.repair_cost`）。`Inventory.repair(ref)` 修一件、`repair_all()` 全修（钱不够全都修就什么都不动）。商店的修理页列身上和物品栏里磨损了的（现在的耐久 / 上限、多少钱），`Repair all` 一个按钮。
- **强化**：`Inventory.enhance(ref, rng)`。能强化 = 装备 + 部位在 `enhance.stats` 里配了加成（`GearDB.can_enhance`；称号没配）+ 没到顶（表的长度：武器 +13、别的部位 +11）。`enhance.levels` 每个部位一张表（没写的部位用 `default`），第 n 项 = 从 +(n−1) 到 +n 的那一步：`chance`（一个数，或按稀有度的表）、`fail`（`none` / `drop` 降 `by` 级（默认 1，降到 0 为止）/ `reset` 归 0 / `break` 装备损坏）。测试数据照官方的说法：+1 ~ +3 必成，往后 95 / 90 / 80 / 70 / 60 / 50 / 45；武器 10 → 11、11 → 12 失败降到 +7 / +8，12 → 13 失败损坏；别的部位 10 → 11 失败就损坏。**花费（金币 + 材料）成了失败了都要花**，每一项 `= ceil((base + per_level × (装备等级 − 1)) × (1 + per_plus × (目标等级 − 1)) × 稀有度倍率)`，材料写 `from`（从强化到几起才要）；钱不够 `NO_GOLD`、材料不够 `NO_MATERIAL`，什么都不动（材料只能在物品栏里）。返回 `{"result": Forge, "plus", "chance"}`。加成 = `per_level × (n + ramp × n(n−1)/2)` 四舍五入（`ItemStack.enhance_stats`）。强化页一行一件（强化到几、成功率和花费；付不起的行是买不起的样子，`Inventory.can_afford` 金币和材料都看），左键强化一次，**可能损坏的那一步先弹确认框**。
- **分解**：`Inventory.disassemble(ref)`——只收**物品栏装备页里**的装备（身上的先脱下来）、稀有度在 `disassemble` 里配了产物表的（`GearDB.can_disassemble`）；每一条产物各掷一次个数（`[最少, 最多]`，每高一级两头各涨 `per_level`）。**物品栏放不下每一种产物"最多个数"就不拆**（`NO_ROOM`）。分解页一行一件、右边写能拆出什么，稀有及以上先弹确认框。
- **套装**：`items.json` 的 `sets`（`ItemDB.ItemSet`：`bonuses` 是 `[{pieces, stats}]`，一档一档往上涨、累加），道具用 `set` 指过去。身上穿着的、没磨损的部件到了几件，够得着的那几档都生效（`Inventory.set_counts` / `ItemSet.active`）。提示框里写 `Set · 套装名 (穿着的件数/属于它的道具数)`、每一档的效果（够着的是金色）和属于它的道具的名字（穿在身上的亮着）。凑不齐的套装（一件道具都没有、最高一档比它的道具还多）读配置时报错。
- **物品栏扩充**：每一页 6 × 4 格（`Inventory.TAB_GRID`），一开始开着几行在 `items.json` 的 `inventory.open_rows`（测试数据 3），后面的行**锁着**——`is_open` / `accepts` 都不认：放不进去、拖不过去、整理只排在开着的格里；读档时锁着的行上有东西的挪到开着的空格里、放不下的丢掉，都报出来。扩展券是消耗品：`effect` 里的 `expand` = 每一页多开几行（`Player.use_consumable` → `Inventory.expand_rows`；都开满了用不算、不消耗）。开了几行记在存档里。锁着的格子画得暗一截、中间一把锁，鼠标停上去提示框只写一句怎么开，不接鼠标（`ItemSlot.locked`、`ItemUI._slot_at` 不认）。
- **界面**：`ShopUI.Tab` 多了 `REPAIR` / `ENHANCE` / `DISASSEMBLE`，哪家商店有哪页写在 `shops.json` 的 `services`（测试数据：杂货铺能修理，铁匠铺三样都有）；没配的商店只有买卖三页。确认框多两种事（`ASK_REINFORCE` / `ASK_DISASSEMBLE`），和卖东西共用 `_confirm_go`：**确认的时候那一格里还是记下来的那一件才办**（开着的时候被拿走了 / 换进了别的东西就不办）。鼠标停在行上借物品栏的提示框，`ItemUI.show_item_tooltip(def, hint, price, stack, extra)` 多带一块（成功率、失败的后果）。

**金币 / 商店（和 DNF 的 NPC 物品店一样）**

- 金币是人物身上的一个数（`Inventory.gold`，上限 `ShopDB.gold_max()`），不是道具。**怪物掉金币**：`drops.json` 顶上的 `gold`（概率、1 级时掉多少、每高一级涨多少），精英 × `elite`、Boss × `boss`（按 `Monster.rank`），再乘难度的 `gold` 倍率（`DropDB.roll_gold` / `gold_scale`）。怪物死时 `GroundGold.scatter` 把一堆金币撒在地上（和掉落物一样飞出去、落地、散开：`GroundDrop` 是 `GroundItem` / `GroundGold` 共同的基类，管飞行和找空地），**走过去自动捡**、不用按键（`Player._collect_gold`），捡到时在金币堆的位置飘 `+N G`（`Player.gold_picked`）。换房间时和掉落物一起收走再放回（`Dungeon._stash / _put_back`）。这一趟捡了多少记在 `RunLog.gold`，结算画面有一行；大地图的奖励那一行写着难度的金币倍率。
- **商店**卖什么在 `shops.json`（`ShopDB`），哪个 NPC 开哪家店写在城镇配置里那个 NPC 摆设的 `shop` 上（`data/towns.json`，读配置时查 `ShopDB`；测试数据里是南街的商人和西巷的铁匠）。人物走到店员伸手够得着的地方（`Prop.TALK_RANGE`，店员头顶亮起 X 键帽）按 X——脚边有东西可捡时先捡东西——`Player.talk_requested` → `Game.open_shop` 发 `shop_requested` → `ShopUI.open`。**不锁人物**：开着照样走动、开别的窗口；走出 `Game.SHOP_RANGE`、换地点、开大地图时 `Game` 自动关掉它（`shop_closed`），Esc / 关闭按钮也关。
- `ShopUI` 买卖的三个页（配置了服务的商店还有修理 / 强化 / 分解，见上面「装备的进阶」）：**买**（店里的货，点一下买 1 个、Shift + 点买 10 个；钱不够 / 物品栏放不下时什么都不卖，状态行写原因）、**卖**（物品栏和快捷栏里的东西，穿在身上的不列；点一下整堆卖出，得 定价 × `sell_ratio`、向下取整；定价 0 的商店不收）、**回购**（在这家店卖出去的东西按卖价整条买回：`Inventory.buyback` 按商店记、最后卖的在前、一家最多 `buyback_max` 条；跟着存档走）。卖稀有及以上先弹确认框。把物品从物品栏窗口拖到商店窗口上松开也是卖（`ItemUI.sell_target`）；手里拿着物品点商店窗口不算扔（`extra_areas`）。鼠标停在货单的一行上，借物品栏界面的提示框显示它的说明（`ItemUI.show_item_tooltip`）：最下面一行是在这里怎么操作，价钱那一行是它在这里的价钱。窗口在左下角（不和右下角的物品栏窗口重叠），货单一次只露 6 行、多了用滚轮滚；带千分位的数用 `I18n.num`（跟着语言的写法，见 `I18n`）。

**存档 / 选人界面（和 DNF 一样进度一直在：DNF 记在服务器上，这里是 `user://` 下的一个文件）**

- **存什么**：一个角色一份 JSON（`SaveDB`，文件头注释里是格式）：等级 / 经验、技能（SP、每个技能的等级、技能栏、重置过几次 `resets`）、物品栏（每一页、身上的装备、快捷栏、金币、回购列表、开了几行 `expanded`）、任务日志（接着的任务、完成过几次、终身计数、达成了的成就，版本 4）、通关记录 `Game.cleared`（难度的解锁由它来）。物品只记道具的 id 和个数；强化过 / 磨损过的装备再带 `plus` / `durability`（不是默认值的才写）。每样东西自己知道怎么存 / 怎么读：`Inventory` / `SkillBook` / `Player` 各有 `to_save()` / `apply_save()`，`Game.progress()` 把人物的那一段和通关记录拼成一份。**不存**：走到哪儿（读了档的人站在城镇的开局位置）、HP / MP（读档时回满；升级 / 通关 / 复活也回满，见「自然回复」）、增益 / 冷却 / 特殊能力条 / 异常状态 / 免疫（读档时都清掉；重生只清异常状态、减益、免疫和特殊能力条，增益和技能冷却带着走——DNF 里死一次增益还在不在没核实，记在任务 38 的「后续可做」）、这一趟的记录 `RunLog`。语言、开关、按键这些设置照旧在 `settings.cfg`（`I18n` / `Settings`），窗口位置也在那儿（`UiWindow`）。
- **什么时候存、什么时候读**（都在 `Game`）：开局 `SaveDB.read()`——有存档就套上，没有（或者整份坏了）就新建人物并**立刻存一份**。之后人物的等级 / 经验 / 技能 / 物品栏 / 金币任何一样改了（`exp_gained`、`skills.changed`、`inventory.changed`、`gold_changed`）、清空了 Boss 房，就记一笔"要存"（`_touch_save`），**这一帧的末尾写一次盘**（`_process` → `save_game()`；一步里发好几个信号的只写一次）；窗口被关掉时还有没写的先写（`NOTIFICATION_WM_CLOSE_REQUEST`）。没有"存档"按键。
- **写**是原子的：先写 `.tmp` 再改名，写到一半断电 / 被杀，上一份还在。**读的尺度是"修到能玩"**（存档是玩家的数据，不是配置，和各 DB 不一样）：整份坏了（不是 JSON / 版本不认识）当作没有存档；个别字段坏了只丢那一点、其余照常读——不认识的道具 / 技能 / 地牢 / 商店丢掉，道具不在自己那一页 / 部位不对的丢掉，个数超出堆叠上限的夹回来，等级 / 经验 / SP / 金币越界的夹回来，强化等级超过部位上限的夹回来、耐久不是 0 ~ 上限的数按满的算、不能强化的部位上写了强化等级的归 0，还锁着的行上的东西挪到开着的空格里（放不下的丢掉），技能栏上的被动 / 强制清掉。问题记进 `SaveDB.errors` 并 `push_warning`。以后改了存档的结构：`SaveDB.VERSION` 加一，在 `_upgrade` 里给老版本写升级（1 → 2：装备的实例数据、物品栏开了几行；2 → 3：技能多了重置过几次；缺的都是默认值）。
- **选人界面** `TitleScreen`（`title.tscn`，项目的入口场景）：一个角色栏，有角色时写着 `PLAYER` / `Lv.N` / `EXP` / 通关过几个地牢，下面是 GAME START（换到 `main.tscn`，那边开局读档）/ DELETE CHARACTER（先弹确认框——删了就找不回来，DNF 也是）/ QUIT；没有角色时是 CREATE CHARACTER（换到 `main.tscn`，那边新建并存档）/ QUIT。按键：↑ ↓（W S 也行）选，Enter / J 确认，Esc 退出（确认框开着时是取消），F2 换语言；鼠标也能点。它只看 `SaveDB.summary()`，读档 / 新建的规则在 `Game` 里，所以测试和截图照旧直接开 `main.tscn`。游戏里选「返回角色选择」（系统菜单）也换回它（`Game.return_to_title`，先存盘）；它的提示里的键帽读输入映射（`Settings` 懒加载，开局就套上玩家改过的按键）。

## 配置驱动

道具 / 装备、掉落表、技能、人物成长、特殊能力条、怪物、区域 / 地牢 / 难度、城镇和它的街区都走 `data/*.json`，**不硬编码**（GDScript 里没有写死的配置数据了）。每个文件的格式以对应 `*DB` 的文件头注释为准，改格式时同步更新。

| 要加什么 | 改哪里 |
| --- | --- |
| 道具 / 装备 | `data/items.json` 的 `items`，图标放 `assets/icons/` |
| 装备的耐久（最多多少、什么时候磨） | 部位表的 `slots`：`durability`（这个部位的装备最多多少耐久，不写 0 = 不磨损）/ `wear`（`attack` 打中一下磨 / `hit` 被打中一下磨，不写 = 不磨）；道具自己写 `durability` 盖掉部位的。一下磨多少在 `gear.json` 的 `wear` |
| 修理费 | `gear.json` 的 `repair`：`base`（1 级装备修 1 点的单价）/ `per_level`（每高一级涨多少）/ `rarity`（各稀有度的倍率，没写的稀有度 1） |
| 强化（成功率 / 失败的后果 / 最多到几） | `gear.json` 的 `enhance.levels`：每个部位一张表（没写的部位用 `default`），第 n 项 = 从 +(n−1) 到 +n：`chance`（一个数，或 `{"default": 90, "legendary": 80}`）/ `fail`（`none` / `drop` / `reset` / `break`）/ `by`（降几级，不写 1）。表的长度 = 这个部位最多强化到几 |
| 强化加什么属性 | `enhance.stats`：部位 → `{"per_level": {属性: 每级加多少}, "ramp": 越高涨得越快(不写 0)}`；+n 一共加 `per_level × (n + ramp × n(n−1)/2)`，四舍五入。**没写的部位不能强化**（称号） |
| 强化的花费 | `enhance.cost`：`gold`（`base` / `per_level` / `per_plus`）/ `materials`（`[{id, base, per_level, per_plus, from}]`，`from` = 从强化到几起才要）/ `rarity`（倍率）。成了失败了都要花 |
| 分解出什么 | `gear.json` 的 `disassemble`：稀有度 → `[{id, count: [最少, 最多], per_level}]`；**没写的稀有度不能分解** |
| 套装 | `items.json` 的 `sets`：`{"id", "name", "bonuses": [{"pieces": 穿够几件, "stats": {...}}]}`（一档一档往上涨、累加），道具用 `set` 指过去 |
| 物品栏一开始开着几行 / 扩充 | `items.json` 的 `inventory.open_rows`（每一页开头的几行，不写 = 行全开着，最多 `Inventory.TAB_GRID.y` = 4）；扩展券是 `effect` 里写 `"expand": 多开几行` 的消耗品 |
| 消耗品回 MP / 一段时间的增益 / 解除异常状态 / 免疫 / SP 书 / 技能书 | `items.json` 里那个消耗品的 `effect`（可以带几种）：`"mp"` / `"mp_pct"`（固定值 / 最大 MP 的百分比，同 `hp`）、`"buff": {"time": 秒, "stats": {属性: 数值}, "armor": true 可选, "name": 可选(不写 = 道具自己的名字)}`、`"cure": "all" 或一种异常状态的 id`、`"immunity": 这之后的几秒`、`"sp": 得多少`、`"learn": 技能的 id`（只教还没学的）。写坏了的每一样报错、不收 |
| 哪家商店能修理 / 强化 / 分解 | `shops.json` 里那家商店的 `services`（`repair` / `enhance` / `disassemble`，不写 = 只买卖）；不认识的 / 写了两遍的报错、不收 |
| 技能 | `data/skills.json`，图标默认 `assets/icons/skills/<id>.png` |
| 重置技能的花费 | `skills.json` 顶上的 `"reset": {"base": 第二次要多少金币, "step": 每多重置一次多多少, "cap": 最多多少}`：第一次免费，之后 `base + step × (n − 1)`、不超过 `cap`；`step` / `cap` 可选（不写 0 / 不封顶），整块不写 = 不要钱 |
| 技能的指令（搓招） | `skills.json` 里那个技能的 `command`（`"↓→+attack"`：方向键 1 ~ 4 个 + `attack` / `jump` / `skill_N`）；相邻两步的时限在 `commands.window`。`→→+attack` 这种（最后两下是同一个左 / 右方向 + 攻击键）是跑攻，配了报错 |
| 用指令放技能回 MP | `skills.json` 的 `commands.refund`：回这个技能 MP 消耗的百分之几（>= 0，向下取整；不写 0 = 不回）。直接搓出来的、普攻里按指令强制接的都算，技能栏放的不回 |
| 玩家的设置（开关 / 按键） | 不用配，玩家在选项窗口里改，记在 `user://settings.cfg` 的 `[options]` / `[keys]`（`Settings`，按安装记）。能改键的动作 = `project.godot` 的 `[input]` 里自己的动作 = `Settings.ACTIONS`（两边要一致，测试会比对） |
| 技能消耗特殊能力条 | `skills.json` 里那个主动技能的 `special`（按等级线性，同 `mp`，不写 0）；人物没有特殊能力、或者某一级的消耗超过条的上限时读配置会报错 |
| 技能带霸体 | `skills.json` 里那个主动技能的 `armor`：攻击技能是施放期间霸体，增益是生效期间霸体（要有 `stats` 和 `time`） |
| 攻击把目标击倒 | `skills.json` 里那个判定段的 `down`（秒，按等级线性）：只写 `down` = 不挑飞、当场放倒；击飞（`launch`）的不写 = 落地后按默认 0.8 秒倒地。普攻的段、怪物表 `attack` 里的 `down` 同理（一个数）。技能提示框的 `Knockdown` 一行由它和 `launch` 来 |
| 技能放出飞行物 | `skills.json` 里那个判定段写 `"kind": "shot"` + `speed`（像素 / 秒，要 > 0）/ `range`（最多飞多远，像素）/ `pierce`（不写 true = 穿透，false = 第一次命中之后就没）；判定框 `box` 和伤害照常写；`from` 是放出去的时刻（不能超过 `cast.duration`），这一段只占那一瞬间、不写 `to`。空中放出来的飞在空中（配合技能的 `air`） |
| 技能放出持续区域 | 那个判定段写 `"kind": "field"` + `time`（持续几秒，按等级线性）/ `interval`（每隔几秒一下，不写 0.5）/ `radius`（`[横向半径, 纵深半径]`，不写 `[80, 32]`）/ `reach`（中心在人物前面多远，不写 0）/ `follow`（跟着人物走，不写 false）；没有 `box`，伤害是每一下的，不看格 |
| 技能召唤 | 那个判定段写 `"kind": "summon"` + `monster`（怪物表里 `ally: true` 的那一种）/ `time`（存在几秒，按等级线性）/ `max`（同时最多几只，不写 1）/ `hp`（生命是怪物表的几倍，不写 1）；这一段没有伤害和别的判定数值（写了报错） |
| 召唤物这种怪 | `monsters.json` 里加一行：`"ally": true`，场景的根节点要带 `Summon` 脚本（默认 `res://scenes/<id>.tscn`），不用写 `cost`，不写掉落表和 `exp`（它自己死了不留东西、不给经验）；不能写进地牢的 `monsters` / `elites` / `boss` / `boss_minions`（报错） |
| 打中了上减益 | 判定段（近身 / 飞行物 / 持续区域都行）的 `debuff`：`{"name": 英文名(翻译键), "time": 秒(按等级线性), "stats": {属性: 数值(按等级线性)}}`，属性键同增益的 `stats`（`move_speed: -40` = 慢 40%，`atk: -10` = 物理攻击力 -10）。同名的减益不叠加，名字飘在目标头顶、提示框里有 `Debuff` 一行 |
| 技能带属性 | `skills.json` 里那个攻击技能的 `element`：`"fire"` / `"ice"` / `"light"` / `"dark"`，不写 = 无属性；整个技能的每一段都是它（召唤物不算）。伤害的最后一步乘（1 +（攻方属强 − 目标属抗）/ 220），提示框多一行 `Element` |
| 打中了上异常状态 | 判定段（近身 / 飞行物 / 持续区域都行）的 `ailment`：`{"kind": ailments.json 里的 id, "chance": 发动几率 %, "time": 秒, "damage": 每秒掉施放者攻击力的 %, "level": 异常等级}`（都按等级线性；`chance` 不写 100、`level` 不写 = 施放者当时的等级；持续伤害必写 `damage`、控制类不能写）。打中了才掷几率，提示框里是它的名字那一行 |
| 加一种异常状态 | `data/ailments.json` 的 `ailments` 里加一行：`id` / `name`（英文，翻译键）/ `type`（`dot` / `stun` / `freeze` / `root`）/ 可选 `magic`（持续伤害按魔法攻击力算）/ `color`（图标、飘字、染色的颜色）。行为只有四种，睡眠 / 石化 = 再加一个 `stun` 类型的种类；名字的翻译在 `ui.csv` |
| 属强 / 属抗 / 异常抗性 | `stats` 里的 `el_fire` / `el_ice` / `el_light` / `el_dark`（属强）、`res_fire` …（属抗）、`ailment_resist`（异常抗性），装备 / 被动 / 增益 / 减益都能给，同别的属性键 |
| 属强、异常状态的规则 | `character.json` 的 `combat.element`（`divisor`：属强 − 属抗每多少点 ± 100%，不写 220）和 `combat.ailment`（`immune` 异抗多少免疫、`level_chance` 每级 ± 几个百分点、`immune_gap` 目标高出多少级免疫、`level_time` 控制时间每级 ± 几个百分点；不写依次是 200 / 2 / 50 / 1） |
| 怪物的属抗 / 异抗 / 免疫 | `monsters.json` 里那个怪物的 `res`（`{"fire": 30, "light": -20}`，负数 = 怕这一种）/ `ailment_resist`（到了 200 免疫）/ `immune`（`["freeze", "stun"]`，绝对免疫的几种） |
| 怪物的一招带属性 / 异常状态 | 那一招（普攻或技能）的 `element`；判定段的 `ailment`（写法同技能，数值是普通的数，`level` 不写 = 怪物自己的等级） |
| 持续伤害几秒跳一下 | `ailments.json` 顶上的 `interval`（不写 0.5） |
| 空中技能 | 那个主动技能的 `air`：`"hover"`（停在空中）/ `"land"`（很快落地）/ `"cast"`（照常跟着跳跃）/ `"only"`（只能在空中放）；写错了报错并按不能在空中放算。提示框多一行 |
| 技能树的行列数 | `SkillDB.TREE_COLS / TREE_ROWS`（代码里，现在 5 × 5）；技能的 `pos` 超出时报错。行数加一行只是树长高、滚得更多，窗口不变高（见下一行） |
| 强制（普攻里接技能） | `skills.json` 里加一个 `type: "force"` 的技能：`skill` 指向被强制的主动技能，`requires` 里写着它（至少 1 级），只有 1 级、不能配指令、放不上技能栏 |
| 技能跟攻速还是施放速度 | `skills.json` 里那个主动技能的 `speed`：`"attack"`（不写，跟攻击速度）/ `"cast"`（跟施放速度）。动作的时间轴按那个速度压缩，提示框的 `Speed` 一行由它来 |
| 暴击 / 命中的规则 | `character.json` 的 `combat`（不写的项取默认）：`crit` 的 `physical` / `magic` 是基础暴击率（%）、`damage` 是暴击伤害的基数（%，150 = 1.5 倍）；`accuracy.gap` 是等级压制：`free` 级以内不扣命中、再每级 `per_level`、最多 `max` |
| 装备 / 被动 / 增益给暴击率、命中率、回避率、施放速度 | `stats` 里的 `crit` / `mcrit`（物理 / 魔法暴击率）、`crit_dmg`（暴击伤害）、`hit`（命中率）、`evasion`（回避率）、`cast_speed`（施放速度），都是 %，同 `attack_speed` |
| 怪物的暴击率 / 命中率 / 回避率 | `monsters.json` 里那个怪物的 `crit` / `hit` / `evasion`（%，不写 0）；怪物的暴击率物理 / 魔法共用，暴击伤害是配置里的基数 |
| 普通攻击连击 | `skills.json` 的 `basic`：`ground` 是地面的几段（每段的动画 / 时长 / 判定 / 伤害 / `cancel_from`），`air` 是空中攻击，`combo_hold` 是播完后多久之内还能接着连 |
| 冲刺 / 跑攻 | `skills.json` 的 `basic.dash`：`speed`（冲刺是移速的几倍，不写 1.5）/ `window`（双击的两下最多隔几秒，不写 0.3）/ `anim`（冲刺时循环的动画，不写 `dash`）/ `attack`（跑攻的一段，字段同 `air`，`anim` 不写 `attack_dash`，可以整个不写）；**不写 `dash` = 人物不会冲刺** |
| 人物的属性 / 经验 | `data/character.json`：`stats`（基础属性按等级长）、`exp`、`level_up`、`divisors` |
| HP / MP 的自然回复 | `character.json` 的 `regen`：`{"hp": {"base": 0.4, "per_level": 0.08}, "mp": {"base": 2.0, "per_level": 0.1}}`，单位是每秒，`base` 是 1 级的、`per_level` 每升一级多回多少（>= 0 的数）；整块不写 = 都不自然回复，某一项不写 = 那一项是 0。这只是按等级的那一部分，乘上体力 / 精神和回复量的加成才是人物真正的每秒回复量（`Player._refresh_stats`，除数复用 `divisors` 的 `hp` / `mp`） |
| 装备 / 被动 / 增益 / 减益改 HP / MP 的恢复量 | `stats` 里的 `hp_regen` / `mp_regen`（%，DNF 的「HP恢复量 +15%」）：每秒的自然回复按它放大（先加总再乘一次）；人物窗口的两行括号里就是它 |
| 特殊能力条 | `character.json` 的 `special`（**不写 = 没有特殊能力**，HUD 不显示那一条）：`name`（英文，翻译键）/ `max` / `color` / `gain`（`hit` / `kill` / `hurt` / `cast` / `per_second` 各一次涨多少，至少一项 > 0）/ `decay`（`after` 秒没涨之后每秒掉 `per_second`，可不写） |
| 怪物 | `data/monsters.json` 的 `monsters`，画面场景默认 `res://scenes/<id>.tscn`；`cost` 是怪物值（>= 1 的整数，必填） |
| 怪物霸体 | 那个怪物的 `armor`（一直霸体）/ 它的 `attack` 或某个技能里的 `armor`（出这一招的时候霸体） |
| 怪物的多段普攻 | 那个怪物的 `attack` 里写 `hits`（判定段的数组，写法同技能的 `hits`）；和单段的简写（`active_from` / `active_to` / `box` / `damage` …）二选一 |
| 怪物的技能 | 那个怪物的 `skills` 里加一份：`hits`（必填）/ `cooldown`（秒，不写 5）/ `range`（`[最近, 最远]`，不写 `[0, attack_range]`）/ `weight`（抽签的权重，不写 1）/ `name`（英文，出招时头顶飘一下，不写不飘）；动作字段同普攻。判定段可以是近身 / `shot` / `field`，可以带 `debuff`（打中了给人物上）；不能放召唤物（报错） |
| 魔法型的怪 | 那一招（普攻或技能）写 `"magic": true`：伤害按魔法攻击力算、目标按魔法防御力减免（人物的魔法防御从此有用） |
| 怪物的防御 | 那个怪物的 `def` / `mdef`（不写 0）：受到的物理 / 魔法伤害按它减免，减防的减益加在这上面 |
| 远程怪 | 那个怪物的 `keep_distance`（走到离目标这么远就停下，6 成以内往后退；不写 0 = 贴身打） |
| 怪物出招的特效颜色 | 那一招的 `fx: {color, size}`（飞行物 / 持续区域照它画） |
| 怪物的生命条分几层 | 那个怪物的 `hp_bars`（>= 1 的整数，不写 1）：生命很多的大怪一条画不下，分成几层、一层一种颜色，上面几层先掉 |
| 某个地牢刷什么怪 | `data/world.json` 里那个地牢的 `monsters`（允许哪些怪、从多深起；刷几只不用配，按怪物值算）、`elites`（精英房的精英从哪些怪里抽，可不配）、`boss`、`boss_minions` |
| 某种怪多常出 / 一个房间里最多几只 | 刷怪表（`monsters` / `elites` / `boss_minions`）里那一条的 `weight`（抽签的权重，> 0 的数，不写 1；同一种怪写两遍还是两倍）/ `max`（这种怪一个房间里最多几只，>= 1 的整数，不写 = 不限；上限不是保底）。小怪、跟班、精英都管用 |
| 精英房里几只精英 | 那个地牢的 `elite_count`：一个 >= 1 的整数，或 `[最少, 最多]`，不写 1。精英从 `elites` 里按权重抽、不看怪物值；小怪照普通房间的规则取（用房间的全部怪物值） |
| 每个单元的怪物值 | 那个地牢的 `monster_budget`（不写 100）：房间的怪物值 = 它 × 房间的单元数。`monsters` 里 `from` 最小的那几种怪中最便宜的一种要比它便宜，不然读配置时报错（那种深度上一格的普通房间会是空的、门开着）；更深的段不用管（只是多出几种候选），`from` 是 1 的也不算（只有 Boss 房深到那儿） |
| 精英房 / 奇遇房的个数 | 那个地牢的 `elite_rooms` / `event_rooms`（不写 0；两个加起来不能超过 `rooms - 2`） |
| 地牢的网格 | 那个地牢的 `grid`，**按单元算**（一个单元 = 一屏，不写 8 x 6）；房间占 1 ~ 9 个单元，网格要比房间数大不少 |
| 掉落 | `data/drops.json`，由怪物表或可破坏物表里的 `drop_table` 指过去（不配就不掉东西） |
| 可破坏物（地牢里的木桶 / 罐子这类，打碎了可能掉东西） | `data/breakables.json` 的 `breakables`：`id` 必写；`shape`（`barrel` / `pot` / `crate` / `rock`，占位的画法，不写 `pot`）/ `hits`（打几下碎，不写 1）/ `size`（脚底占地 `[宽, 纵深]`，不写 `[26, 18]`）/ `height`（身体离地多高，受击框 = 占地区域往上长这么高，不写 40）/ `blocking`（不写 true = 没碎的时候挡路）/ `body` / `accent`（`#rrggbb`）/ `drop_table`（`drops.json` 里的 id，不写 = 不掉东西）。生成走 `BreakableDB.spawn(id)` |
| 哪个地牢摆可破坏物、每个房间摆几个 | `data/world.json` 里那个地牢的 `breakables`（`[{id, weight}]`，不写 = 这个地牢没有）和 `breakable_count`（每个单元 `[最少, 最多]` 个，不写 `[0, 2]`）。摆在哪儿不用配：和障碍一样让开门口 / 怪物的堆 / 别的障碍（`Room._place_breakables`） |
| 怪物的经验 | 怪物表里的 `exp`（1 级时的经验，不写 0 = 不给经验）；每高一级涨几成、按等级差打折是 `character.json` 的 `monster_exp_per_level` / `exp.gap`（怪物经验表不在这里了） |
| 地牢 | `data/world.json` 里所属区域的 `dungeons` |
| 区域 / 地牢到了等级才开 | 那个区域 / 地牢的 `unlock`：`{"level": 10}`（>= 1 的整数）。地牢开没开 = 所属区域开着 + 它自己的条件也满足（等级取高的）；地牢不写 = 所属区域开着就能进，区域不写 = 一开始就开着 |
| 通关了某个地牢才开 | 同一块 `unlock` 里的 `cleared`：`["tower_base"]`（地牢 id 的数组，任意一档难度通关过就算，可以指别的区域里的地牢）；互相等着（成了一圈）的读配置时报错 |
| 任务 | `data/quests.json`（格式见 `quest_db.gd` 的文件头）：顶上几个数（`max_active` / `max_side_active` / `past_after` / `daily_reset_hour` / `track_max`，都不用写）和 `quests`；一个任务：`id` / `name` / `desc` / `kind`（`main` / `side` / `daily` / `repeat`，不写 side）/ `giver`（`towns.json` 里 NPC 的 id，必写）/ `turn_in`（不写 = giver）/ `level`（接任务要求的等级）/ `requires`（要先完成的任务的 id）/ `auto`（目标够了当场交）/ `objectives` / `rewards`（`exp` / `gold` / `items: [{id, count}]`） |
| 任务的目标 / 成就的条件 | `objectives` 里每一项（成就的 `goal` 是一项）：`{"type": "kill", "monster": "slime", "count": 3}`（`monster` 某一种 / `rank` normal / elite / boss 某一种身份，都不写 = 任意怪）、`collect`（`item`，`keep: true` = 交任务的时候不拿走）、`clear`（`dungeon`）、`talk`（`npc`：走到它旁边按 X 就算）、`level`（`"level": 4`：到了几级）、`break`（`breakable`）、`loot`（`item`，只有成就用：捡起来几件）、`quest`（`kind`，只有成就用：完成了几个任务）；`count` 不写 1 |
| 成就 / 称号的档 | `data/achievements.json`：`stages`（称号的档：`points` 升序、第一档 0 点，没写第一档会补一档 Unranked）和 `achievements`（`id` / `category` 分组的小标题 / `name` / `desc` / `points` 成就点 / `goal` / `rewards`） |
| 一个 NPC（给任务 / 交任务 / 说一句话） | `towns.json` 里 NPC 摆设的 `npc`（这个 NPC 的 id，只有 `kind: "npc"` 的摆设能写、一个城镇里不能重）；任务表的 `giver` / `turn_in`、`talk` 目标的 `npc`、`talk:` 计数都指它 |
| 完成了任务才开 | 同一块 `unlock` 里的 `quests`：`["tower_pass"]`（任务 id 的数组） |
| 商店（卖什么、卖多少钱） | `data/shops.json` 的 `shops`（一件货不写 `price` = 道具自己的定价），再到 `data/towns.json` 里给一个 NPC 摆设写上它的 id |
| 卖给商店得几成 / 一家商店记几条回购 / 金币的名字、颜色、上限 | `shops.json` 的 `sell_ratio` / `buyback_max` / `gold` |
| 怪物掉金币 | `drops.json` 顶上的 `gold`（`chance` / `amount` / `per_level` / `elite` / `boss`）；一张掉落表可以用自己的 `gold` 覆盖其中几项，顶上不写 = 谁都不掉 |
| 难度的金币倍率 | `world.json` 里那一档难度的 `gold`（不写 1） |
| 开局带多少钱 | `items.json` 的 `starter.gold`（不写 0） |
| 区域 | `world.json` 的 `regions`，再到 `towns.json` 的某个街区里给它一扇门（`portals`） |
| 城镇 | `data/towns.json` 的 `towns`：一个城镇一份（`id` / `name` / `start` 开局的街区，不写 = 第一个 / `palette` 配色，可以只写一部分）。排最前面的那个是开局和回城的城镇 |
| 城镇的街区 | 那个城镇的 `places`：`id` / `name` / `cell`（在地图上的格子，不写 `[0, 0]`）/ `depth`（地面的纵深，不写 256）/ `spawn`（开局站在哪儿，不写 `[640, 548]`）。一块场地正好一屏宽，宽度不用写 |
| 街区的出口 | 那个街区的 `exits`：方向 `left` / `right` / `up` / `down`（不写样式时左右是开放的边缘、上下是门洞），或者 `{"dir": "up", "style": "open"}`。**两边的街区都要写**：只有一边有的读配置时报错（人物走得过去、走不回来）；出口那一边没有街区、从开局的街区走不到的街区也报错 |
| 通向区域的门 | 那个街区的 `portals`：区域的 id 的列表，按从左到右的顺序写（有几扇就在后墙脚下均匀排开，不用写位置） |
| 街区里的大方块 / 摆设 | 那个街区的 `blocks`（`rect` `[x, y, 宽, 纵深]` / `height` / `top` / `front`，四项都要写）/ `props`（`kind` + `at` 必写，`w` / `d` / `h`、颜色、`label` / `shop` 按种类可选，键见 `Prop.make`）。坐标是场地局部坐标（一屏 1280 x 720，地面前沿在 y = 592），颜色写 `#rrggbb` |
| 城镇小地图上的连线 / 门 / 商店的记号 | 不用单独配：连线跟着 `PlaceDef.exits`（两边都有的才连，`MapDef.can_walk`），门 = `PlaceDef.portals`，商店 = 开店的 NPC 摆设里的 `shop` |
| 存档里多存一样东西 | 这样东西所在的那个类（`Inventory` / `SkillBook` / `Player` / `Game`）加进它的 `to_save()` / `apply_save()`，再在 `SaveDB.sanitize` 里加校验。存档不是配置：格式写在 `save_db.gd` 的文件头，改结构就把 `SaveDB.VERSION` 加一 |
| 存档放在哪 | `SaveDB.dir` / `SaveDB.slot`（代码里的，默认 `user://saves` 的 1 号角色栏）。测试和截图脚本把它换成自己的目录，不动玩家真正的存档 |
| 窗口的位置 / 能不能拖 | 不用配：技能 / 人物属性 / 物品栏 / 商店 / 结算画面建好窗口之后各挂一个 `UiWindow`。玩家拖过的摆法记在 `settings.cfg` 的 `[windows]`（`UiWindow.save_path`，和语言选择同一个文件；测试 / 截图换成自己的文件） |
| 技能窗口里露几行 | `SkillUI.TREE_VIEW`（320 × 240 = 4 行；树 304 高，多出来的行要滚） |
| 界面文字的翻译 | `data/i18n/ui.csv`：代码里写 `I18n.t("英文原文")`，表里给这句一行翻译 |
| 道具 / 技能 / 怪物 / 区域 / 地牢的名字和说明的翻译 | 同上，在 `items` / `skills` / `monsters` / `world` 那几份里；键就是配置里的英文 `name` / `desc` |
| 可数的句子（1 room / 2 rooms） | 代码里写 `I18n.n("... room", "... rooms", n, [...])`（两份原文写在同一行）。翻译表里（`ui` / `world` 的表头有一列 `?plural`）：单数那一行的 `?plural` 格写复数原文，各语言这一行的格子是第 1 种形式；有多种形式的语言在下面第一格空着的行里补第 2、3 … 种（按这种语言复数规则的下标），不需要的留空。每种语言要给满它的种数（少了引擎报错、退回英文的复数）。别把单数、复数拆成两行普通的行。规则引擎自带；表里没有的语言加一行 `?pluralrule,<规则>,` 覆盖 |
| 数字的写法（千分位 / 小数点） | `data/i18n/languages.json` 里那种语言的 `numbers`：`{"group": ",", "decimal": "."}`（不写 = 英文的写法；`group` 写空串 = 不分组）。给人看的金币 / 经验 / 小数都用 `I18n.num` 写好、当 `%s` 填进模板 |
| 加一种语言 | 每份 CSV 加一列、`data/i18n/languages.json` 加一行（数字的写法写在它的 `numbers` 里）、`--import`、把生成的 `.translation` 登记进 `project.godot`；这种语言有多种复数形式的，复数的句子要把几种形式都补上 |

DB 读取时会校验：出错就 `push_warning` 并记进 `errors`，测试断言 `errors` 为空。**不认识的键会被报错**，所以新增字段时要同时改 DB 里的允许键列表。`SaveDB` 的尺度不一样（修到能玩，见上面「存档 / 选人界面」）。
翻译表由测试检查：每种语言都翻了、占位符和原文一致、复数的句子每种语言给满它复数规则里的种数、代码里 `I18n.t / f / n` 的键都在表里（`I18n.n` 的两份原文还得是表里的一对）、没有哪句界面文字忘了过 `I18n`（扫描 Label / 按钮 / `draw_string` / 横幅 / 飘字的文字参数）、配置里的文字都在表里、导入的资源和 CSV 一致（复数的句子连各种形式一起比）。

## 代码约定

- GDScript，Tab 缩进，函数签名和变量都带类型。
- 注释和 `##` 文档注释用中文，文件头写职责和规则；玩家可见的文字用英文写——英文原文就是翻译键，中文等翻译放 `data/i18n/`：代码里的句子包在 `I18n.t("...")` 里，带数字的用 `I18n.f("... %d", [...])`（先翻译再填数，别先 `%` 再翻译），名词跟着数量变的用 `I18n.n("... room", "... rooms", n, [...])`，金币 / 经验 / 小数先用 `I18n.num` 写好、当 `%s` 填进模板（模板里别写 `%d` / `%.1f`：小数点和千分位要跟语言），配置里的 `name` / `desc` 不用改。HP / MP / SP / EXP / `Lv.` / MAX、键帽、伤害数字不翻译。测试里的检查描述用英文。
- 按键动作都定义在 `project.godot` 的 `[input]`（J 攻击、空格跳跃、Q E F G H C 技能栏、I 物品栏、K 技能、P 人物、L 任务手册、N 大地图、X 拾取 / 在 NPC 旁边说话（有任务的 NPC 开说话的面板，店员开商店）、B 回城、R 重打、F1 调试绘制、F2 切换语言）。加新按键时加动作（`project.godot`）、不要判断物理键，再到 `Settings.ACTIONS` 加一行（名字是英文原文，翻译键；顺序就是选项窗口里按键那一页的顺序），并同步 `hud.gd` 的说明面板（城镇里最多 6 行：再长就压到门牌；地牢里也别再加行——9 行的底边已经挨着屏幕中央的横幅了：新的说明并进已有的行里，先量一下宽度，别让面板变宽）。说明面板里**不写死键帽**：每一行是带 `%s` 的模板，键帽用 `SkillDB.action_key(动作)` 填（界面里也一样，别手敲；引擎内置的动作也行：`ui_cancel` 取出来是 `Escape`，中文是 `Esc`）。玩家可见的文字里带 `%` 的（"20% MP back"）在格式串里写 `%%`。选人界面用的都是现成的动作（`move_up` / `move_down`、`ui_accept`、`attack`、`ui_cancel`、`switch_language`），没有另加。
- 提交信息是中文一行：「功能名（DNF 式）：要点、要点」（见 `git log`）。

## 已知的坑

- **引擎锁定 4.7**：命令行和编辑器都是 4.7.2，不要为 4.3 做兼容。旧的 4.3 二进制留在 `~/.local/bin/godot4.3`，本项目不用它（别的工程可能还要）。以后接 Spine 的官方 GDExtension 包也只有 4.6 / 4.7 的构建。
- 新加 `class_name` 的脚本后，无头运行不会自己扫描，要等编辑器重新扫描才认得这个类（报 `Could not find type` / `Identifier not declared`）：跑一次上面那条 `--import`。
- 测试脚本有解析错误时进程不会自己退出：跑测试时加 `timeout 150`，别干等。
- 遍历实体 / 障碍用 `BattleSpace.entities` / `obstacles` 登记表（`_enter_tree` / `_exit_tree` 登记），不要每帧用分组扫全部节点：`queue_free()` 的节点到帧末才释放，扫出来的快照里会有已释放的节点。
- 换地点时旧地点 `queue_free()` 后立刻 `remove_child`，让它里面的节点先注销再挂新地点（两者屏幕坐标重叠）。切换期间不要去拿旧房间 / 街区里的节点。
- JSON 的数字读进来都是 float：校验用 `ItemDB.whole_number()` 或各 DB 的 `_number()` / `_whole()`，bool 不算数。
- DB 是 static，测试里往 `_parse()` 喂过坏数据后要 `_reset()` 再 `ensure_loaded()`，否则污染后面的测试。
- 测试用 `Input.action_press` 和合成的鼠标 / 按键事件驱动，`_step(n)` 推进物理帧。鼠标坐标要先过 `_to_window()`；鼠标移动事件攒到下一帧才发，要等两帧。新测试写进对应的 `_test_*`，并在 `_run()` 里登记。
- **人物每帧开头轮询按键**（攻击键和方向键的按下都记在 `Player._queue_inputs`，顿帧 / 攻击中也记）。测试里两种驱动都能到人物：`Input.action_press` + `_step(1)`（`_tap`）只改轮询的状态；`_press` 发的 `InputEventAction` 除了轮询，还会走界面窗口的 `_unhandled_input`（开着的窗口会截住它）。
- **算帧要把顿帧算进去**：命中一下攻击者的动作停 `hitstop`（0.06 秒 = 4 帧），之后的时间点都往后挪。写连击的测试时每个子测试开头先等上一段播完、连击也过了期（`combo_hold`），不然"按一下"接的是下一段。
- `AnimatedSprite2D.play()` 对正在播的同名动画不会从头播：连击里两段共用一个动画、普攻强制接的技能和普攻共用 `attack` 时都要先 `stop()`（`Entity.chain_attack` 里做了）。
- 各 DB 的小工具签名不一样：`SkillDB._number` / `_whole` 只有 3 个参数（出错返回 0 / 最小值），`MonsterDB` 的多一个 fallback 参数。照着别的 DB 抄调用之前先看一眼。
- 无头测试要 `--fixed-fps 60`；截图要 `--disable-vsync`（窗口被遮挡时垂直同步会卡住主循环）。
- **Label 的自动翻译是关着的**（`main.gd` 的 `_enter_tree`）：`Label.text` 就是屏幕上的字。别去掉那一行——引擎默认会把 `text` 当键自动翻译，读回来的 `.text` 就和屏幕上不一样了，按文字比对的一堆测试和截图脚本都会错。
- **改了翻译表要 `--import`**：否则运行时用的还是旧的 `.translation`（测试里"导入的翻译资源和 CSV 一致"那项会报）。不要手动删 `*.csv.import`：编辑器自己的缓存会记着旧的 UID，再导入就报 UID duplicate（我踩过；要清 `.godot/uid_cache.bin` 和 `.godot/editor/filesystem_cache*` 里的旧条目才恢复）。
- **换语言后自绘控件要重画**：`TranslationServer.set_locale()` 不会让 `_draw` 里画字的控件重画。`I18n` 换语言后会遍历场景树调 `queue_redraw()`，所以新加的自绘控件只要在 `_draw` 里用 `I18n.t()` 就行；写死了文字的 Label / Button 要在所在界面的 `retranslate()` 里重写。
- **翻译好的文字不要存进长命的数据里**，存原文、显示时翻译。门牌上的字原来存在 `PortalDef` 里（城镇只建一次），切了语言就不跟着换了，现在改成 `Portal` 画的时候按区域现拼。
- **导入后的翻译资源大多是压缩的**（`OptimizedTranslation`，`items` / `skills` / `monsters`）：运行时拿不到键列表，测试要查表就直接读 CSV。表里用了复数（`?plural`）的那两份（`ui` / `world`）导入器不压缩，是普通的 `Translation`（带 `messages` 字典）；测试的 `_read_table` 认得 `?plural` 列：复数的句子连同后面第一格空着的行并成一行（`plural` / `forms`）。
- **中文靠系统字体回退**：默认字体没有汉字，引擎会自动找系统里的中文字体；没装 CJK 字体的机器上中文会是方块（正式 UI 时再打包一款字体）。
- **测试和截图脚本开头把语言定成英文，设置和存档换成它们自己的文件**：断言都是英文，不能跟着系统语言或上次玩时选的语言变，也不能动玩家真正的 `user://settings.cfg` 和 `user://saves/`（`I18n.save_path`、`SaveDB.dir`）。
- `TranslationServer.compare_locales` 是**分数越高越像**（10 = 一样，0 = 完全不像），别写反。
- **复数的句子要写成 `?plural` 的复数块，别拆成单数、复数两行普通的行**（任务 34）：引擎不把两行当成一组——`translate_plural` 找不到复数的形式时，有多种形式的语言（德语这种）打出 `ERROR: Plural index returned or number of plural translations is not valid.`、句子退回单数那一行的译文；只有一种形式的中文**不报错**，静默给单数那一行——只拿中文测发现不了。每种语言要给满它复数规则的种数（测试查了）；数量是负数引擎也会报错。
- **引擎的 `%` 格式化不看语言**（小数点一定是 `.`，没有千分位）；`TranslationServer.format_number(字, locale)` 只换数字的字形（阿拉伯文 / 天城文那些；en / zh_CN 不在它的表里，原样返回），而且把 `,` 和 `.` 都当成小数点换掉（`"1,234.56"` → `١٫٢٣٤٫٥٦`）：所以 `I18n.num` 只对还没插千分位的数字调它。
- **`%.0f` 把负的小数取整到 0 时是 `-0`**（`"%.0f" % -0.2` → `"-0"`）：`I18n.num` 自己去掉了负号，别的地方直接 `%` 要当心。
- **`String.strip_edges` 的两个参数是 bool**（去不去左 / 右两头的空白），不是字符集（任务 34 写错过）。
- **资源里 `Translation.messages` 的键是 `[StringName, StringName]`、值是 `StringName` 的数组**：`"a" == &"a"` 是真的，但装在数组里就不认了（`["a"] == [&"a"]` 是 false；拿 `[&"", &"键"]` 当键的字典用 `["", "键"]` 查是 null），要比 / 查先把两边变成同一种（测试的 `_same_text`）。
- **门的位置按网格坐标记**（`DungeonLayout.Door.at`，单元坐标，可以是负的 / 小数）：两个房间的左上角不在同一行 / 同一列时，按各自的原点算会对不齐。`Room.door_along(door)` 换算成世界坐标；左右门要落在地面上（一排单元里后墙 336、前立面 128，所以是 y = 464），不是单元的正中。
- **`Arena` 的分格在 `room.tscn` 里是"按固定格高"（32 px）**，别改回固定格数：房间的纵深不一样了，一屏的房间两种方式结果相同。
- 生成布局的网格要够大（9 个房间大约要 8 x 6）。网格太小、怎么都长不出来时生成器会退回 `_grow_free`，那时的起点房 / Boss 房不一定只有一扇门（`fell_back == true`），测试里别拿它当正常样本。小地城不再兜底（任务 26）：2 ~ 9 个房间的地城在 5 x 5 以上的网格里一个都不兜底，跨不到对面那条边的（两三个房间的地城在 8 x 6 以上）把 Boss 房的位置挪到够得着的地方；只有 9 个房间的 2 x 2 / 3 x 3 这种才 `fell_back`。
- 测试里 `_at(main, p)` 和 `_walk_into_door(main, 方向, p)` 在地牢里给的是**世界坐标**（地牢节点在原点），只有当前房间在原点时才等于房间内坐标；别的房间里的位置要自己加上 `room.position`。
- 把人物直接挪到房间外面（不在任何门洞里）**不会换房间**（`Dungeon._travel` 要求人在那扇门的门洞范围内）：写镜头测试时把人物挪在地面范围之内，不然会误触换房间、后面的步骤全乱。
- 打死、`queue_free()` 掉的怪物还在 `Room.monsters` 里：遍历时先 `is_instance_valid`。
- **测试里别写死一个房间刷几只**：它是按怪物值取出来的，有随机（同一个房间可能是 5 只史莱姆，也可能是 2 只食人魔）。要拿到某种怪，用 `_monsters_with(main, id)` 找一个有它的房间；要换一个房间的内容，改 `layout.rng_seed` 再 `build()`（`from_cells` 摆的布局种子是 0，房间内容是固定的）。`from_cells` 的 Boss 房只有一个单元（100），放不下 Boss（500）以外的怪：要测 Boss 的跟班，用 `from_rooms` 摆一个 3 x 2 的 Boss 房。
- 测试脚本里已经有一个 `_spawn()`（生成主场景）：新加的辅助函数别叫这个名字（撞上了会解析失败，进程不退出）。
- `str(PackedStringArray)` 里的引号是转义过的（`'count'` 会印成 `\'count\'`）：要在报错列表里找带引号的字样，一条一条 `contains()`，别对整体的 `str()` 做。
- `SkillDB` 校验技能的 `special` 消耗时要看人物有没有特殊能力（查 `CharacterDB`）：测试里把 `CharacterDB` 换成别的配置之后，要先恢复它再重读技能表，不然真正的技能表会对着"没有特殊能力的人物"报一遍。
- 主动技能的字段（`mp` / `cooldown` / `special` …）写在被动技能上**不报错**、只是不用（只有 `command` 会报）：别指望靠校验拦住。
- `draw_string` 的 `width` 传 -1 时对齐方式不生效（文字从起点往右画）；`width` 比字窄时两头会被裁掉。右对齐要自己量字的宽度；飘字（`FloatingText`）按字的实际宽度画。
- **界面每帧写的值要等界面的 `_process` 跑过再读**（HUD 的状态条、技能栏的变暗）：`_step` 和 `_until` 都是在那一帧的 `_process` 之前恢复的，`_until` 一满足就返回时界面还停在上一帧，要再 `_step(1)`。
- 截图脚本的 `_run()` 是一个很长的函数，前面声明过的变量名（`player`、`on_bar` …）后面不能再 `var` 一遍：改完先 `--check-only`，不然解析错误时进程不退出，看起来像是截图卡死。
- 面板上下留白不一样（`UiKit.PANEL_TOP` 10、`PANEL_BOTTOM` 12）：量"在面板里居中"要扣掉留白再比，上下会差 1 像素（容器把奇数像素分给下面）。
- **怪物头顶的信息和大血条里的字是画的，不是 Label**：测试读 `tag.text()` / `bar.label()` / `title()` / `count_text()`（画的时候用同样的函数现拼），每帧重画所以换了语言当场跟着换；横幅是 Label，它的字要等下一次报的时候才是新语言。头顶的信息里，普通怪没被打过时要先确认鼠标没停在它身上（见下一条）。
- **无头运行里鼠标位置可以用合成的移动事件摆出来**（`_mouse_move`），不摆的话它在屏幕左上角的外面（世界坐标 y 是负的，压不到地面上的怪）；别的测试点过界面之后鼠标会停在那个位置，可能正好悬停在某只怪上面。窗口模式下要让鼠标停在某处用 `Input.warp_mouse(_to_window(屏幕坐标))`（截图里用）。
- **按原文替换多行代码时别照着 `Read` 的输出抄缩进**：行号后面那一个 Tab 是分隔符，不是缩进。我把 `hud.gd` 末尾一个内部类的四行多缩进了一层，解析报的是一句不相干的 `Standalone lambdas cannot be accessed`。改完脚本先 `--check-only`。**更阴的一种：多缩进的两行正好接在 `return` 后面**——`--check-only` 和运行都不报错，那几行成了 `if` 体里 `return` 之后永远走不到的代码。我把 `Game._on_player_died` 末尾三行多缩进了两层，表现是"人物死了不再复活"（测试里 RESPAWN 两项失败）。替换完用 `git diff` 看一眼新增行的缩进。
- **测试里重读配置（`_reset()` + `ensure_loaded()`）之后，之前取出的 Def 对象就是旧的了**：`SkillDB.skill(id)` 每次重读都是新的对象，拿旧的和 `player._queued_skill` 这类字段比相等永远是 false。重读之后再取一遍。
- **着色器上的霸体黄光 / 受击闪的颜色是在 `Entity._process` 里写的**：`start_attack` / `take_hit` 之后要 `_step(1)` 再去读 `get_shader_parameter("glow")`；`take_hit` 当场写的 `flash_color` 可以直接读。
- **用新函数替换掉一段"注释 + 函数"的时候，新内容里要把原来的函数带上**：我把 `Player._attack_over` 的注释和函数体当成插入点整段换成了别的函数，调用还在、定义没了。改完 grep 一遍新写 / 改过的函数名，调用和定义要对得上。
- `Monster.hp_row_fill` 只有满血时正好是 1.0，其余按比例算：测试里比这类数用 `is_equal_approx`（320 的生命分 3 层，一层不是整数点）。
- **被挑飞的落地之后要倒地、起身才恢复**（默认 0.8 秒 + 起身 0.4 秒）：测试里把人 / 怪挑飞了，要等它起来再摆下一段（`_until(func() -> bool: return x.state == Entity.State.IDLE, 150)`），`_step(60)` 不够；它起身的那 0.4 秒里打不着，别在这时候断言命中。
- **击退 / 击飞把目标推离攻击者**：写站位时先想好人物被打飞之后落在哪一边（我按"往右退"摆的站位，人物其实在食人魔左边、被推到了左边，下一招就够不着了）。
- **现拼一个 PackedScene 存盘做测试**（`PackedScene.new().pack(root)`，存到 `user://` 下）：子节点的 `owner` 要在 `add_child` **之后**设，之前设会报 `Invalid owner`；用完把文件删掉。
- **倒地的目标包围盒比躺着的身体高**（并上了倒下之前的身高）：别拿 `bounds.size.y` 判断"是不是躺下了"，看 `state`。
- **测试里要"必中 / 必不中 / 必暴击"就把概率拉到头**（`evasion = 1000.0`、`crit_rate = 100.0`）：身上穿着带回避 / 暴击的测试装备（`falcon_ring`）时别留 1 ~ 2% 的尾巴——我留了戒指的 2% 回避，连跑到第 4 遍怪的那一刀落空了、后面两项跟着错。人物每刷新一次能力（升级 / 换装备 / 增益）都会把直接赋给它的命中率 / 回避率盖回装备算出来的值。
- **掷骰只在 `BattleSpace._resolve_hits` 里**：测试里直接调 `take_hit`（一击必杀那种）永远是必中的，想验证 Miss / 暴击要让判定框真的生效。
- **技能的动作现在跟速度走了**：人物身上有攻速 / 施放速度加成（专注、狂暴、带攻速的装备、`falcon_ring` 的施放速度）时，按帧数等技能的判定 / 结束要按压缩后的时间算；`player._segments[0].duration` 就是压过的。
- **`CharacterDB` 里有两组成对的"等级差"变量**：经验的 `_gap_free / _gap_per_level / _gap_floor` 和命中的 `_supp_free / _supp_per_level / _supp_max`。新加的 static 变量跟旧的重名，解析直接失败（`Variable "_gap_free" has the same name as a previously declared variable`），而 `--import` 的日志里最先看到的是一串 `Could not resolve class "CharacterDB"`——根因要么翻到日志后面，要么单独 `--check-only` 那个脚本。
- **结算画面只给 Boss 房里刷过怪的地牢弹**：单房间布局（`_spawn_main()` / `_spawn_single()`）一进来就通关，没有结算画面，只有一条 `DUNGEON CLEAR` 的横幅。要在截图里拍结算画面，得真打一遍 Boss 房；只看地上光柱的那类截图要自己 `ClearUI.hide_results()`。
- **只有一个房间的测试地牢按 R 重打，随机生成的布局也只有 Boss 房**：进去就通关，`_clear_boss_room` 不会弹出结算。要测重打之后再通关，地牢定义得多于一个房间（`_make_dungeon(id, name, level, 3, ...)`）。
- **`_spawn()` 把黑屏过渡设成 0 之后，切换地点当场就做完**：R / Enter / 回城之后不能断言 `game.transitioning`（`_test_flow` 用的是真的过渡才这么查），要看结果（新地牢 / `game.run` 换了 / 结算画面收起来）。
- **重新 `_spawn()` 之前先把前一个场景 `_drop` 掉**：两个 Main 同时活着时，F2 这种全局按键会被处理两遍（语言切过去又切回来），表现是八竿子打不着的 i18n 测试失败。日志里根节点下多了一个 `@Node2D@…` 就是它（重名的节点被引擎自动改了名）。
- **通关以后地上的东西比想象的多**：清 Boss 房时 Boss 和跟班按真实的掉落表掉了东西，"地上为空"不能拿来判断"没有扔东西"，要比点之前之后的数量；要捡某一件就认准 `GroundItem.scatter` 返回的那个节点，别拿 `_ground()[0]`。
- **截图里的掉落落在哪是随机的**（`GroundItem.scatter` 不传 rng 用的是全局随机数，`main.gd` 开局 `randomize()`）：想要"掉落在镜头里、光柱不被底部那一排挡住"，先把要杀的怪挪到人物附近再杀（见 `capture.gd` 的 32）。

- **合成的滚轮事件要按下 + 松开发一对**（测试里的 `_mouse_wheel`）：只发按下的话引擎认为那个键一直按着（`Input.is_mouse_button_pressed(WHEEL_DOWN)` 为真），之后鼠标下面的控件会抓住后面的按键——点在这一行上、收到点击的是滚轮时鼠标下面的那一行，表现是"卖掉的不是点的那一件"。
- **没进场景树的节点用完要自己 `free()`**：测试里 `Prop.make()` 造出来只为了读几个字段，没释放，进程退出时报一串 `… were leaked`（`--verbose` 能看到是哪个脚本的实例）。
- **界面跟着信号重画，数据要先改完再发信号**：`Inventory.buy_back` / `sell` 里对回购列表的改动要在 `add` / `spend_gold` / `take` 之前做完——它们会发信号让商店窗口重建货单，那时候列表还是旧的，货单就多 / 少一行。
- **`game.open_shop(id)` 要人在店员的 `SHOP_RANGE` 里**：站在南街去开西巷铁匠的店，`open_shop` 返回 true、窗口也开了，但下一个物理帧 `Game` 发现人不在店员旁边就把它关了。测试里换一家商店要先把人物挪过去（`town.jump_to(cell)` 之后再摆位置）。
- **商店货单只露 `ShopUI.ROWS_SHOWN` 行**：比这多的时候看不见的行悬停没反应、点不到，要先用滚轮把它滚进可见范围；前面的测试把物品栏塞满过（一格一个的药水）的话卖的那一页会多出很多行，用完记得收拾。
- **`ShopDB` 的货只存道具 id**（`Shop.item(index)` 现问 `ItemDB`）：存 `ItemDef` 对象的话，测试里重读道具表之后拿到的还是旧对象（`max_stack` 之类的字段对不上）。
- **手里的物品画在 `ItemUI` 的提示框那一层（10）**：放在物品栏自己那一层（2）的话，拖到商店窗口（3）上时被它盖住，看不见手里拿着的是什么。
- **截图脚本的 `_capture_drop_tables()` 是从一份完整的字典重新 `_parse` 的**：不写 `gold` 就谁都不掉金币（和真正的配置一样：顶上没有 `gold` = 不掉）。
- **接信号的函数，参数不能比信号带的少**：`exp_gained(多少)` 接到 `_touch_save()`（不收参数）上，`connect` 不报错，每次发信号都打一行 `Method expected 0 argument(s), but called with 1`。几个参数个数不同的信号（`changed` 不带、`exp_gained` / `gold_changed` 带 1 个）接到同一个函数上，给它一个可有可无的参数（`func _touch_save(_amount := 0)`）。
- **直接开 `main.tscn` 的每个入口都要先清存档**（测试里的 `_wipe_save()`、截图里的 `SaveDB.erase()`）：`Game._ready` 开局会读档，上一个场景留下的存档会被读进来——测试地牢的通关记录（`cleared` 里有 `"test"` / `"capture"` 这种不在 `world.json` 里的地牢）读的时候会被当成坏数据报出来，日志里一串 `WARNING`；测试里还会把上一个测试的等级 / 物品带进下一个。不走 `_spawn()`、自己 `instantiate` 的地方（`_test_flow`）要记得清。要测"带着存档开局"用 `_spawn_saved()`。读坏存档是测试里故意干的：`SaveDB.quiet = true`，不让预期之中的警告进日志。
- **`JSON.parse_string()` 解析失败时引擎自己会打一行 `ERROR: Parse JSON failed`**：要读可能坏掉的文件（存档）用 `JSON.new().parse()`，它只返回错误码、不打日志（`get_error_message()` 拿原因）。
- **改了界面里控件的显示 / 隐藏、或者刚弹出一个窗口，要等容器排完版（下一帧）再量它的位置**：选人界面 `refresh()` 让 DELETE CHARACTER 显示出来之后当场读 `get_global_rect()`，QUIT 拿到的还是它原来的位置，合成鼠标移过去选中的是别的按钮、点删除点了个空。测试里等一帧再 `get_global_rect()`。
- **漏翻扫描连 `.text = xxx.get("level", 1)` 这种也会抓**：`.text =` 右边的字面量里只要有个英文单词不在白名单里就算漏翻（键名也算）。先把值取到一个变量里，再写 `.text = ... % 变量`。
- **`--check-only` 解析错误时退出码是 1**（输出里也有 `Parse Error`）；别把它接在管道后面看 `$?`（那是管道末尾那个命令的退出码），用 `${PIPESTATUS[0]}` 或者不接管道。
- **仓库外的临时探针只要会实例化 `main.tscn`（或者别的会读档的入口），开头也要像测试 / 截图脚本那样把 `I18n.save_path` / `SaveDB.dir` 换成自己的、用完清掉**：`Game._ready` 开局会读档 / 建号存盘，直接跑等于动玩家真正的 `user://saves/`。我写探针看房间里障碍的位置时忘了，它在玩家真正的存档目录下建了一份新人物（靠目录的创建时间和存档里的建号时间确认是探针建的，整目录挪到 /tmp 后恢复原状）。只量字体、只喂输入事件的探针不碰这些，不用管。
- **测试里的 `_help_texts()` 把标题和副标题也算进去**：地牢的说明面板是 11 项（标题 + 副标题 + 9 行），城镇是 8 项（+ 6 行）。
- **按住方向键时系统的按键重复（echo）不会让 `Input.is_action_just_pressed` 再为真**（4.7.2 上用探针试过）：同一个动作两次"刚按下"中间一定松开过，双击检测直接数它就行，不用自己记松开。
- **子类覆盖 `Entity` 的生命周期函数（`_enter_tree` / `_exit_tree` / `_ready`）时第一行先调 `super()`**：`Entity._enter_tree` 负责把实体（重新）登记进 `BattleSpace`。我给 `Player` 加 `_enter_tree`（带召唤物换房间）时漏了 `super()`，人物不在登记表里——谁都打不着谁，全套测试从第一项起成片地红（`REGISTRY: the player … are listed` 这类最先红）。
- **换房间时旧房间到帧末才释放**：挂在它里面的东西等不到自己的下一帧。要跟着人物走的（召唤物），在人物被挪进新的 World 时由人物带过去（`Player._gather_summons`，`call_deferred` 到那一帧的末尾：消息队列排在释放队列前面，那时人物的位置 / 场地都摆好了）。换地点（`Game._swap`）时旧地点立刻 `remove_child`，召唤物跟着它没了。
- **`SkillBook.learn(id, n)` 的 `n` 是人物等级**，不是学到几级——每调一次学一级（`_learn(player, id, 5)` 就是调 5 次）。
- **满级（30）的人物拿不到经验**（`gain_exp` 到了上限直接返回）：要测"打怪给经验"用低一点的等级。
- **测试函数中途出了 `SCRIPT ERROR` 会就地中断**：后面的步骤（包括末尾的 `_drop(main)`）都不跑，旧场景留在树里，之后的测试成片地失败（经验给了旧人物、飞行物登记到旧的 `BattleSpace`……）。不相干的测试突然成片红，先在日志里往上找第一个 `SCRIPT ERROR`，再看根节点下有没有 `@Node2D@…`。
- **lambda 捕住的节点被释放之后，每次调用都会报一行 `ERROR: Lambda capture at index 0 was freed`**：`_until(func() -> bool: return not is_instance_valid(s), n)` 这种写法等是等到了，日志却不干净。用 `_until_freed(node, max_frames)`（它把节点包在数组里，只拿去问 `is_instance_valid`）。
- **飞行物的判定框要够得着矮的怪**：史莱姆的包围盒只有 31 px 高，判定框写在离地 34 ~ 60 的话只有它蹦到最高的那一帧才相交——测试时灵时不灵（一排三只里两只挨打、一只没有）。贴着地面的飞行物判定框从离地 8 px 开始写。考"分格对飞行物也管用"时隔一格要放高个子（食人魔）：矮的本来就从刀底下过，考不到分格。
- **跳跃的弧线**：起跳 600、重力 1700，最高点约 106 px（约 21 帧），落地约 43 帧。空中技能的测试里"正在往下掉"要过了最高点再放（起跳后 `_step(22)` 以后），刚起跳那十几帧高度还在涨；hover 的第一帧 `vz` 才归零，放出来的同一帧就挨打的话会带着原来的上升速度继续飞。
- **`_until` 在条件成立的那一帧就返回**：刚放出来的飞行物还在人物脚底（下一帧才挪），别断言它已经在人物前面；持续区域开出来那一帧减益的 `left` 正好是整数，过两帧就不是了（比的时候留容差）。
- **持续区域别用 `z_index = -1` 压到实体下面**：`Room` 里 `Arena` 排在 `World` 前面，`-1` 把它压到了场地后面，画面上根本看不见（调试绘制里椭圆是对的，所以一时看不出来）。要"地面上面、实体下面"就把它挂在 `Arena` 下面。`Hazard` 自己不按纵深排序，离地高度也不会自动上移画面：在空中放出来的飞行物要自己把画面往上挪 `height`。
- **持续区域到时间的最后那一帧别再结算**：`_left` 每帧减 `delta`，3 秒 / 0.5 秒的节拍正好在第 180 帧又轮到一下。减完之后先判"剩下的不足半帧就收"，再判节拍，不然多打一下。
- **怪物的 `_refresh_stats` 会重跑**（减益上了 / 掉了的时候），直接赋给它的 `evasion` / `accuracy` / `crit_rate` 会被盖回表里的值：测试里"必 Miss"的怪别同时挨带减益的打（Miss 的一下不上减益，单测 Miss 没事）。
- **新规则写完做一遍变异检查**：逐个把关键规则改坏一处（默认值、分支条件、少调一个函数……），跑全套看有没有红，再按字节还原（改之前留副本、还原后比对内容）。任务 22 的 20 处变异里有一处没红——考分格的测试摆的是矮史莱姆——补强之后 20 / 20 都红。任务 24 的 42 处里有 3 处没红，补完之后 41 处红：一处是测试没补到（重打时清掉各房间的怪物值，补了一项）；一处是**规则写多了**——"放不放得下"的校验逐个深度段查，而测试只考得出最靠前的一段（后面的段只是多出几种候选），把规则简化到测试考得到的程度、再补一种配置；最后一处是无头测试考不到的（调试绘制 F1，只靠截图）。任务 43 的 24 处里有 3 处没红，都是测试摆得不够刁：考"格是放出判定区那一刻的"时，目标在判定区放出来的那一帧就已经挨了打（人物是那之后才挪的，等于没考到）；考"冻住的包围盒存成朝右的样子"时用的怪（史莱姆）左右对称、镜像了也看不出来，人物又只朝右出招过；考"出招完了包围盒跟着画面走"时，站立的动画恰好停在和出招前同一帧的形状上（4 帧里 2 帧一样）。补强之后 24 / 24 都红。测试全绿不等于考到了。任务 33：变异检查两轮：第一轮 157 处里 143 红、14 绿——4 处是规则写多了（删了：读按键时"两格都空着"单独判的一条，"两格是同一个键"已经管了它；`Settings._reset` 里清空的那两句，下一次加载本来就重建；`can_open_system_menu` 里"大地图没开""菜单自己没开"两个条件，这几种时候人物本来就锁着输入，四个条件并成一个"人物没被锁着"），5 处是测试没直接考（补了：只重置开关也要刷新窗口、清掉的键要真的从 `InputMap` 里拿掉、空格位写 `—`、确认框开着时把菜单藏起来、`commands` 里不写 `refund` 是 0；"切换地点时开不了菜单"改成走一次真的渐隐，以前是手动把 `transitioning` 置 true），1 处是测试的摆法考不着（开菜单时收快捷栏的提示框：鼠标要停在快捷栏上再按 Esc），4 处是到不了的分支 / 懒加载的等价写法，认下来了（记在任务记录里）。第二轮 152 处里 147 红、5 绿：4 处是认下来的那几处，1 处是上一轮改测试摆法时弄丢的（见下面"改了测试的摆法"那条），补回来之后红。 任务 26 做了三轮：第一轮 39 处里 5 处没红——"不因最深的分支不在 Boss 房旁边作废整个开局"（量过没用，删了）、"够得着的距离按 3 算"（拆成两条上限、加了单元检查）、"退回来不重算状态"（状态改成按层传的参数）、"障碍压进堆里 40 px"（测试辅助函数拿世界坐标的占地区域去比房间内坐标的堆，断言是空的；修了，并加了一条写死数字的断言）、搜索里的剪枝（只省时间，认下来）；第二轮 61 处里 8 处没红——并列也不要（补"并列的地城很常见"）、不查挨着已有房间（规则写多了，删）、预算和"Boss 房的位置周围有没有空单元"（只省时间，认下来）、位置 / 起点房 / 摆法总挑第一个（补"200 个种子 60 多种布局"；摆法的随机认下来）；最后 61 处里 57 处红，没红的 4 处都是认下来的（剪枝、空单元、预算：只省时间；摆法的随机）。 任务 27 的 59 处里 52 处红（M59 只靠日志里的 `SCRIPT ERROR` 算红：bool 函数出了错返回的还是 false，检查本身照常过），没红的 7 处都认下来了：4 处只影响画面（当前街区的金色、连线的粗细、记号、悬停的白边：无头考不到，只靠截图 2b / 49）、1 处是防御性的守卫（`PlaceMap.can_walk` 不看那边有没有街区：配置对的时候那边一定有街区，考它要一份会往日志里打警告的坏配置）、1 处是等价变异（进地牢时不显式把小地图和旧城镇断开：旧城镇已经释放，`== null` 是真的）、1 处是外观常数（面板下面至少留 2 行还是 3 行）。 任务 28 的 126 处里 125 处红，没红的 1 处是等价变异（`_is_number` 里"布尔不算数"那一半条件：GDScript 的 bool 本来就不是 int / float，和别的 DB 的同一个写法，留着）。过程里补了两轮：规划变异的时候发现配色写错颜色 / 不认识的键、纵深过大、不是默认值的落点、上下方向写成开放的边缘这四种写错没考到，补进测试——配色那条当场抓到一个真 bug（不认识的键报了错还是收进了 `palette`）；第二轮里"`towns()` 不自己读配置"是绿的，查出来是新写的断言空的（见下面"查询函数给的是 DB 自己的那份列表"），把个数先记成 int 之后红。任务 29 的 103 处里 99 处红，没红的 4 处都认下来了：3 处是防御性的守卫（可破坏物没写掉落表也去掷、没配种类时不提前返回、判定框和可破坏物不在同一块场地——一次只有一个房间活着，走不到），1 处只换位置（另一条随机数流的种子）。第一轮 94 红 / 9 绿，补了四处：判定框被可破坏物用掉之后不再打人、先碰可破坏物再碰人的顺序（都只在飞行物同一帧同时够着两样时看得出来：放一个速度为 0 的飞行物，让受击框和怪的包围盒从第一帧起都在它的判定框里）、摆放让开门口 / 障碍（一个单元摆 8 个、换 8 个种子、加上 3 x 2 的房间）、掉落率吃难度倍率（掷骰之前 `seed()`）；另有一处绿是驱动脚本的错（见下面"一条变异改同一个文件的两处"）。任务 32 做了两轮：第一轮 101 处里 91 处红，没红的 10 处——4 处是**规则写多了**，删了（默认摆法在窗口排版之后再记一遍，两处：各界面都用偏移把位置和大小写死，attach 时记下的就是最后的；确认框弹出来时单独钉一次：调用它的地方随后就 `_refresh`；换地点时马上套一次面板的显示：`_process` 每帧都套），5 处补了断言（同一个图层里叠着的两个窗口提哪一个、`reveal` 把上面露不出来的往回滚、提示框右边放不下翻到左边、按在关着的窗口所在的地方什么也不提、`windows()` 不算已经释放的），1 处是**断言空的**（"横幅的底不压结算画面的顶"拿的是没显示过的结算画面，矩形是收起来的，恒成立；挪到显示之后再量）。第二轮 97 处全红。任务 34 做了两轮：第一轮 55 处里 41 处红，没红的 14 处——1 处是**等价变异**（`I18n.num` 里 `decimals <= 0` 改成 `< 0`：`decimals == 0` 时另一条分支拼出来的格式串一样是 `%.0f`），13 处是测试没读到的数：自己画出来的字（经验条的百分比和右边的数、地上金币堆的数）测试读不到，给它们开了入口（`ExpBar.percent_text()` / `count_text()`、`GroundGold.text()`、`ItemUI.gold_text()`）并补了断言；`number_format(语言)` 不切语言去问别的语言没断言；商店里的数测试原先用的都是三位以下（`str` 和 `I18n.num` 写出来一样），喂了一家测试商店上七位数（货单一行的价钱、买 / 卖 / 回购三页的提示框、状态行、确认框、金币）。第二轮 17 处里 15 处红，没红的 2 处是那处等价变异和又漏的一个（卖页里单件物品的提示框），补完重跑红。两条经验：**考数字写法的断言要用上了千分位的数**（小数分不出 `str` 和 `num`）；**画出来的字只能从入口读**，"画的时候绕开入口"这类变异按设计不会红，不列（画面靠截图比）。任务 35 做了两轮：第一轮 68 处里 57 处红，没红的 11 处——8 处是灰的：7 处是**测试自己撞了空值**（改坏之后 `unlock` / 所属的区域成了 null，测试直接取 `.level` / `.id`，脚本一出错后面的检查就断了、判不出红；都加了判空，或者先摆出要考的那种情况再考），1 处是变异清单自己写坏了（`merge` 不跳过空的那一份：替换后的那一行少了一个 Tab，解析不过）；3 处是绿的：1 处是测试摆得不对（开局读档时不记快照照样过：测试在第一次升级之前手动调了一次 `_rescan_unlocks()`，替它把那一步做了；删掉那一句），2 处只影响画面（大地图上锁着的区域不蒙暗色、地牢标记不画锁：无头考不到，只靠截图 8b / 8e），认下来了。第二轮 68 处里 65 处红，没红的 3 处 = 那处灰（清单修好之后单独重跑，红）+ 那 2 处只影响画面的。任务 36 做了三轮：第一轮 69 处里 58 处红，没红的 11 处——6 处是绿的：负的 `per_level` 没摆过、`_parse` 开头的清空（其实是**多余的规则**：紧跟的循环把每个键都重写一遍，清不清都一样，删掉）、`_reset` 里的清空（只有配置文件读不到时才用得到，和 `_stats` 一个写法，认下来）、HP / MP 互换除数 2 处（配置里两个除数都是 250，等价——喂一份 500 / 125 的配置才分得开）、HP 的累加改成四舍五入（采样点 1 / 3 / 8 秒正好是两种取整结果一样的时刻，加了一个 2 秒的才红）；2 处是灰的：测试里对`ItemDB.STAT_INFO` 直接取下标，键删掉之后测试脚本解析不过、一项都没跑；3 处是清单的原文不唯一没应用上。补完之后第二轮 67 处红，没红的 2 处 = 那句多余的清空（删了）+ `_reset` 的清空；删掉之后第三轮 68 处里 67 处红。三条经验：**考"读的是哪一个"，两个数在配置里相等时要临时把它们分开**；**采样点要挑两种算法分得开的时刻**（先用一段小脚本把两种算法各时刻的结果打出来对一眼）；**`_parse` 开头的清空后面紧跟一个把每个键都重写的循环 = 多余**。任务 37 做了两轮：第一轮 194 处里 172 处红，没红的 22 处——5 处是**清单自己写坏了**（缩进多一层 / 替换成空的循环体 → 解析错误，判灰；改对写法之后 4 处第二轮红，另 1 处"套装一档的 `pieces` 下限 1 → 0"改对也是等价的——和"一档比一档多（前一档是 0）"是同一条规则，所以删了代码里多余的下限、这一条从清单里去掉）；17 处绿的里 2 处是**多余的规则**（`transfer` 里再查一遍目标格子开没开——`accepts` 已经查了；显示耐久时的 `- 0.0001`——磨损时已经对齐到千分之一了），都删了；1 处是**等价变异**（修理费的规则里没有随目标等级变的项），认下来；其余 14 处是测试没考到的，补了 13 条断言（其中一条盖住两处）：按稀有度写的成功率（真正的配置里没这么写，喂一份小的）、分解的个数两头都掷得到（掷 300 次取最小 / 最大）、不认识的部位报了错就不读、耐久不会掉到 0 以下、成功率不到 5% 的不是一定成（喂一份成功率 0 的表掷 200 次）、钱够材料不够时行是买不起的样子（`can_afford`）、读档时耐久 0 还是 0、套装一档里不认识的键、`open_rows` 写 0、分解页不列没配产物表的稀有度、确认框开着时那一格里换进了别的东西不拆它、提示框里的耐久向上取整、提示框额外的那一块要真的显示出来。第二轮 190 处全红。三条经验：**当前配置里分不出来的规则（最低成功率 45%、每种稀有度都有产物表）要喂一份小的配置去考**；**"列表里不列某一种"要在真有那一种的时候考**；**灰的不算红，清单开跑前先过一遍每条原文正好出现一次**。任务 38 做了两轮：第一轮 93 处里 91 处红，没红的 2 处——1 处是**清单写坏了**（"重置的花费写负数也收下"把下限从 0 改成 −1，可 −1 的下限还是拦着 −5，等价；改成 −100 之后第二轮红），1 处是测试没考到（挂上增益之后的 `_refresh_stats()`：扣一个的时候 `inventory.consume` 发 `changed`，人物跟着又算了一遍——补了一条直接调 `_use_effect` 的断言）。第二轮 93 处全红。两条经验：**"把下限改小"要真的小到放得过那个值**；**函数里的一步如果别的路径会替它再做一遍，要么删掉、要么单独考这个函数**（这次留着——`_use_effect` 自己就该把能力算好，不能指望调用它的人之后恰好发一次 `changed`）。 任务 40 做了两轮，另补跑一轮：第一轮 374 处里 283 红、91 绿——多数是测试没考到（补了 37 项检查，2379 → 2416），5 处是**规则写多了**，删了（`_on_item_picked` 里的 `taken > 0`——`note_all` 本来就不记 0；可破坏物那儿的队伍检查——`BattleSpace._resolve` 只让人物这一边的判定框进 `_resolve_breakable`；`_on_town_focus_changed` 里多记的一份记号摘要——每帧自己重算；`toggle_window` 里收确认框 / 还原图层两句——L 被开着的确认框截住，到不了；`_relayout` 里"这一排一句都没飘"的分支——和 `_quest_notice` 里的 `minf` 重复），另有 5 条的代码已经删掉或本身等价，从清单里去掉。第二轮 372 处里 363 红、9 绿：1 处是**等价变异**（`TYPE_NAMES.find(type_name) if type_name is String else -1`：`find` 对不是文字的值本来就找不到，守卫删了），1 处是**规则写多了**（交成了、NPC 没别的事时单独把说话的面板关一次：清单空了每帧的 `_process` 本来就会关，删了），6 处是测试没考到或摆得不对（每日任务的重置日没卡在 6 点前后；重复的任务只交过一次；发奖升级之后自己再看一遍成就；没人物时交任务；放弃的确认；第三句提示让三行解锁），1 处只影响画面（X 键帽画不画在非店员的 NPC 头上：截图 59r），认下来。补完之后那 6 处单独重跑全红。四条经验：**函数里调的规则函数，别拿同一个函数去比**（`today() == QuestDB.reset_day(now())` 恒成立——`today()` 自己就这么算的），要拨到边界两边（5:59 / 6:00）才分得开；**信号会把想单独考的那一步替它做了**（发奖升级后日志自己再看一遍成就，可升级的信号让 `Game` 又调了一遍 `check`），只考规则类的时候把信号断开；**守卫和后面的检查给出同一个结果时分不开**（没人物时交任务：`collect` 的目标没人物读 0，和守卫一样返回"目标没够"，换计数型的目标才看得出守卫）；**"取两者里靠上的"那条 `minf` 会让下限先起作用**（升级 + 一行解锁时第三句提示落在下限 −274 上，改那一截 28 看不出来），考另一个操作数要摆到下限以上（升级 + 三行解锁）。
- **放出去的东西不能比放出它的实体活得久**：`Hitbox.attacker` 是实体本身，怪物被释放之后它的区域 / 飞行物再去结算就是"拿着已经释放的对象"（任务 23 补的 `Entity._exit_tree` → `Hazard.vanish`）。怪物死后尸体淡出 1.3 秒才释放，比它短的招看不出来。
- **`Resource.duplicate()` 不保证把 `segments` 里的那几段也换成新的**：复制一招要用 `AttackDef.copy_all()`（后面几段一个个复制）。怪物生成时每一招都走它，改一只怪的伤害才不碰怪物表。
- **怪物的普攻和技能共用 `_parse_move`，技能的字段在 `_parse_skills` 里已经查过一遍**：再调 `_parse_move` 要传 `checked = true`，不然同一个不认识的字段报两遍。
- **人物的攻击力和魔法攻击力不是一回事**：算魔法那一下的原始伤害要用 `magic_power`（`Hitbox.damage()` 按伤害类型挑），测试里拿 `attack_power` 去推魔法伤害的期望会差一截；1 级人物的精神是 0，`mdef` 加成乘不出零头。
- **测试里断言冷却"归零"别用 `<= 0.0`**：每帧减 `delta` 的浮点误差会剩下 1e-8 这样的正数，写 `< 0.01`。
- **随机抽签的断言要留够标准差**：按权重抽 400 次的那个检查，每一档留了 4.5 个标准差以上（权重 2 的那档 200 ± 45，其余 100 ± 40）。
- **截图里头顶的飘字会被左上 / 右上两个面板挡住**：飘字从头顶上方 36 px 往上飘（90 px/s，0.75 秒），站在上面几格的人物 / 高个子的怪，飘字进了面板后面。拍飘字的镜头摆在最下面两条格上（y = 580 左右）；像首领那样 235 px 高的，技能名只能落在两个面板之间 60 px 宽的那一条里。
- **`_shot()` 自己还要等下一帧画完**：和击中 / 飞行中的判定框差一两帧的镜头，余量要留够（石头差一帧就打中人了）。
- **写测试先想清楚状态在哪一帧变**：前冲跳跃落地的那一帧状态先是站立、下一帧才回到跑动，"冲刺只在跑动 / 跳跃里存在"会在那一帧把冲刺误结束。按"哪些状态里不能有它"（攻击 / 受击 / 倒地 / 起身 / 死亡 / 锁输入）写就没事。
- **三元表达式两边是数组字面量时，拼出来的是不带类型的 `Array`**：`var a: Array[Rect2] = [x, y] if c else [y]` 解析不报错（`--check-only` 是绿的），运行到那一行才报 `Trying to assign an array of type "Array" to a variable of typed "Array[Rect2]"`，函数就地中断。要带类型的数组就 `var a: Array[Rect2] = []` 再 `append`。
- **配置加一个新键有三处要一起改**：解析（读出来）、允许键表（`_check_keys` 的那个数组）、校验。任务 24 漏了地牢的允许键表，`--check-only` 和只读旧配置的测试都是绿的，真正的配置一加载就是两条"不认识的字段"。
- **上限不是保底**："这种怪一个房间最多 n 只"只管上限，抽不到就一只都没有（别的怪把怪物值用完）。测试里断言 `<= n` 加上"n 只的样子出现过"，别写 `== n`。
- **审计房间组成时逐只核对上限，数里要去掉正在核对的那一只**：抽第 2 只食人魔的时候房间里只有 1 只，是合法的；拿最终的只数（2）去比上限（2）会把它判成违规。写 `room_for(count - 1)`。
- **鼠标挪到屏幕上沿 (640, 40) 不一定安全**：两行的大房间里镜头停在下面一半时，屏幕上沿也是地面，白名怪可能正好悬在鼠标下面（它的头顶信息显示出来）。要"没有怪被悬停"就把鼠标挪到屏幕外面（`_mouse_move(Vector2(-200, -200))`）。
- **`Edit` 工具匹配原文时缩进是宽松的**：`world.json` 里 tower_base / sealed_hall 两个字段的缩进比别的地牢少一个 Tab，照着别的条目的缩进替换之后 diff 多出十几行。改完看一眼 `git diff`，缩进跟原来不一样就改回去。任务 35 改 `world_map_ui.gd` 时踩得更重：多行的块匹配是宽松的，换进去的那一段按我写的缩进落地，整段函数体多了一层 Tab（`--check-only` 才发现）。多行的块别用 Edit，用脚本做精确的字符串替换（原文先断言正好出现一次）；改完对改过的文件跑一遍"同一行文字的缩进层数和 HEAD 里比"的检查（`git show HEAD:文件` 里这一行文字的缩进集合，和现在的比）。
- **变异检查的脚本先核对每条原文正好出现一次再跑**：模式串里的缩进要和文件里的一字不差（这次 5 条因为多写 / 少写了一个 Tab 对不上）。对不上的变异不会跑，也不能算"红过"。替换完也别留下空的循环体 / 少一个 Tab：那种是解析错误（进程不退出、等到超时），算灰不算红，要按对的写法重跑。
- **比出生点 / 站位的测试要先按住怪再推帧**：怪一进场景树就按全局随机数（`main.gd` 开局 `randomize()`）挑个方向游走，`await _step(2)` 之后才 `_pacify` 已经挪出几像素；断言"站在堆的后半边""离门落点 >= 120"这种贴着边界的，同一个种子连跑两遍一遍红一遍绿。`jump_to` / `build` 当场就把房间建好了，紧接着 `_pacify(main)` 再 `_step`。
- **缩小了拍整个大房间时，左上 / 右上两个面板盖住上面一排单元**：要看全房间（11g / 11h）先把两个面板藏起来再拍——说明面板要藏 `hud._help.get_parent()`（`_help` 是面板里那一栏，只藏它剩一条空壳），状态面板藏 `hud._status`；近拍某一堆（11i）只能挑下面一排的，上面一排的堆在镜头里永远在面板后面（镜头夹在房间范围里，抬不上去）。

- **按"插在某一行的后面"改代码，插进去的那一段要看它落进了哪个块**：我用脚本把"异常状态那一段"插在 `# 减益` 那一行的后面，落进了减益那个 `if` 的体里（`battle_space.gd` 一处、`skill_db.gd` 两处、`monster_db.gd` 两处，异常状态成了减益的子条件）；`skill_ui.gd` 里一行 `x += …` 插在循环体的末尾（下面本来还有一行同样的，横坐标一步走两格）。`--check-only` 全绿、测试只红了几项。插完用 `git diff` 逐行看缩进，尤其是只有一个语句的 `if` 后面。
- **GDScript 的续行要把 `and` / `or` 留在上一行的末尾**（或者用括号包起来）：写在下一行开头的解析不过。
- **要用 `% [...]` 填数的字符串里，百分号写成 `%%`**：`"%d% 的几率" % [n]` 运行时报 `String formatting error`，`push_warning` 的文案也一样（`character_db.gd` 那条就是这样）。用正则批量补的时候别把已经是 `%%` 的再补一遍。
- **`PackedStringArray` 和数组字面量不能直接比相等**（`psa == ["a"]` 解析不过）：`PackedStringArray([...]) == psa`，或者比 `str()`。
- **测试里把 `CharacterDB` 换成精简的配置时，它的校验按"人物属性表缺键"报错**（`stats` 的每一级都要写全套属性键）：数 `errors` 的期望要把这几条算进去，或者喂一份完整的。
- **直接往某个 DB 的 `_parse()` 喂了数据，要顺手把它的 `_loaded` 置真**（`AilmentDB._loaded = true`）：不然下一次查询又去读真正的文件，喂进去的坏数据被冲掉、报不出错。
- **重读配置有次序**：`SkillDB` 校验召唤物要问 `MonsterDB`，`SkillDB` / `MonsterDB` 校验 `ailment` 要问 `AilmentDB`（它又问 `CharacterDB`）。`_reset()` 之后按 `CharacterDB` → `ItemDB` → `AilmentDB` → `MonsterDB` → `DropDB` → `SkillDB` 的次序 `ensure_loaded()`。
- **属强 / 属抗的字典按属性 id 存**（`element_power["fire"]`），属性表的键是 `el_fire`：别拿键名去查字典（`get("el_fire")` 永远是 0，属强乘不上去——全套测试照样是绿的，探针量伤害才发现；现在变异检查里有这一条）。
- **人物的攻击带前冲**：量"打完了人站在哪"要按攻击之后的位置算，别拿按下之前的位置推。
- **人物属性窗口"括号里的加成"把减益也算进去了**（`stat_bonuses` 的合计含减益）：人物身上带着减益时窗口里的加成和颜色跟着变，断言之前先看人物干不干净。
- **测试技能不写 `max_rank` 就是只有 1 级**：提示框里"括号里是下一级"只对 `max_rank > 1` 的技能出现，断言里找不找得到括号要分清。
- **怪物表的普攻简写有自己的一张允许键表**（`MonsterDB.ATTACK_KEYS`）：给判定段加字段时 `HIT_COMMON_KEYS` / `ATTACK_KEYS` / `SINGLE_HIT_KEYS` 几张都要加，不然只有写 `hits` 的那些招认得，`--check-only` 和只读旧配置的测试都是绿的。
- **探针也要管收尾**：探针半路 `SCRIPT ERROR` 中断时，开头换到 `user://` 下的临时存档 / 设置文件会留在那里（这次留了 `probe_save/` 和 `probe_settings.cfg`），跑完看一眼 `user://`、挪到 `/tmp`。写探针前先 grep 要调的函数在不在（`Inventory` 没有 `refs()`）。
- **变异检查的判定不能只看失败数**：测试函数中途出了 `SCRIPT ERROR` 会就地中断——失败数是 0、检查数却少了（1628 → 1612），只看失败数会把"抓到了"记成绿（任务 25 的 S5"`attack()` 不带异常状态"：测试在读 `ailment["chance"]` 时中断）。判定写成"失败数 > 0、出现 `SCRIPT ERROR`、检查数比干净的那份少"都算红；测试里取字典的键之前先判 `is_empty()` / `has()`，坏的时候是一项干净的红，也看得懂。
- **变异自己会写错**：任务 25 的 S7 想改坏"技能的属性不校验"，却只换了函数最后一行的 `return`，校验在上面那个 `if` 里没动——改完和没改一样。改"不校验"要把那个 `if` 的条件改掉；绿了的先看变异本身是不是等价，再看测试。
- **变异检查里的"等价变异"是绿的**：`if e != AttackDef.Element.NONE:` 改成 `if true:` 没有一项变红——无属性时 `element_id` 是 `""`，字典里查不到、差值是 0，乘不乘结果一样。留着这个分支是为了"无属性的不进属强公式"读起来明白，不算测试没考到；遇到这种要么把规则简化到测试考得到的程度，要么认下来记在任务的记录里。
- **`hit_flash.gdshader` 里要从传进来的 `COLOR` 开始算**（`vec4 c = COLOR;`，别直接取贴图）：`COLOR` 进来的时候已经是 贴图 × 画面的 `modulate`，怪物表的 `tint`、死亡 / 召唤物到时间的淡出（改的都是 `visual.modulate`）全在它里面。以前直接取贴图，`tint` 从来没生效过（幻影史莱姆、首领的变色版在画面上都是原色），淡出也看不见——任务 25 拍截图时才发现。`tint` 是乘上去的：绿色的史莱姆乘橙色只会变暗，不会变橙。
- **变异检查在后台跑的时候别改仓库里的文件**：脚本每条跑完按字节还原，中途的修改会被还原盖掉；要读代码就从 `git` 取，或者先拷一份快照、把正在改坏的那一处按原文还原回去再看。
- **等后台的变异检查结束，别用 `pgrep -f mutate_par.py r2` 这种写法轮询**：等待命令自己的命令行里也有这串字，`pgrep -f` 会匹配到自己，永远等不到。看它的输出文件末尾有没有 `=== <轮次>: N mutations … ===` 那一行。
- **近身判定是放出去的东西（`Strike`），实体身上没有判定框**：测试里要知道"判定窗口开没开"，看 `battle.hazards` 里有没有这个实体的 `Strike`（`_strikes_of(caster)`），别找 `entity.hitboxes`（已经没了）。`vanish()` 之后的节点要到帧末才从登记表里注销：判断"还放着没有"要看它的 `hitboxes` 空没空，不能只看它在不在登记表上。
- **"判定窗口是空的（`to <= from`）就只播动作、不放判定"只对近身判定成立**：飞行物 / 持续区域 / 召唤物只写 `from` 不写 `to`，`Entity._tick_attack` 对它们不看窗口、到了 `from` 就放。我把"窗口非空才放"套到了所有 kind 上，飞行物 / 区域 / 召唤物全没放出来——88 个失败 + 2 个 `SCRIPT ERROR`（召唤物没放出来，后面取了空对象），成片的红是同一个根因。
- **量包围盒有没有变，要量它相对脚底的形状**：出招中的前冲带着脚底（和冻住的包围盒）往前走，拿"离出发点多远"去比会把前冲算成"变宽"。
- **判定区抄的是"放出那一刻"的位置 / 高度**，比"按下攻击键那一刻"晚几帧（空中攻击那几帧人已经在往下掉）：断言别拿按键时的值当基准。
- **测试里从 `_strikes_of(...)` 的结果取 `[0]` 也要先判空**：实现坏了的时候它可能是空的，直接取下标是 `SCRIPT ERROR`（测试就地中断），不是一项看得懂的红。
- **`PackedVector2Array` 不能和数组字面量相加**（`corners + [corners[0]]` 解析不过）：先 `duplicate()` 再 `append`。
- **回溯搜索里"这一步筛什么"按层算好、当参数传下去，别放在递归里改的成员变量**：`_extend` 原来把"还许不许挨着起点房 / 这一步要不要挨着 Boss 房的位置"存在成员变量里，往下一层改过、退回来要重算——变异检查把"不重算"改出来是全绿的（搜索的形状让它几乎看不出来）。现在是 `_grow_one(..., guard, must_spot, ...)`：第一个长出来的房间只会挨着起点房（那时能长的地方都在它旁边），之后的都不许（`slot > 0`）；最后一个名额必须挨着留给 Boss 房的位置。没有可以过期的状态，那种变异也就没有了。
- **规则动过之后先跑一遍不变量探针**：我把守卫写成 `slot > 1`（下标从 0 起，第二个房间也能挨着起点房），全套测试还没跑，纯数据的探针（22 种规格 × 200 个种子的"两头各一扇门、连通、Boss 房最深"）当场报 66 个坏布局。这种探针十几秒跑完，比等全套 / 变异检查快。
- **"兜底率高"先分清是运气还是结构性的**：3 个房间的地城兜底 16%，看着像"多重来几次就行"；量出来是留给 Boss 房的位置随机挑、大多够不着（8 x 6 里左右方向隔 4 列，中间一个房间谁也接不上）——加重试只是把概率压低，要改的是挑开局的规则（够得着的才要）。
- **"够得着"是推出来的上界，分两条**（`_reach` / `_in_reach`）：两个方向加起来的间隔（斜着走用得上，普通房间在链的中间一步 5 个）和每条轴上的（一条直线走过去是紧的，3 个；接目标的那一间 3 / 2）。只按加起来算的时候，贴着对面那条边的小地城明摆着够不着也要搜到预算用完（4 个房间的地城在 14 x 10 里平均 12 毫秒）；每条轴再卡一条，0.5 毫秒、挑出来的开局一个样。上界的数值有单元检查钉着（`_reach` / `_in_reach` 的几组值），常量改坏一条就红。
- **测试里比矩形先对坐标系**：障碍的 `footprint()` 是**世界坐标**，堆的范围、门内侧的留空是**房间内坐标**。我直接拿它们 `intersects`，房间不在原点时永远不相交——"障碍让开了堆和留空"的断言是空的（变异"障碍压进堆里 40 px"全绿）。发现它是因为新加的断言把"最近多远"打进了描述里：是 0。
- **断言规则里的数，别从被测的常量里取**：`fp.intersects(p.grow(Room.PACK_CLEAR))` 跟着常量走，常量改成 −40 它也过。写死的数（"至少 12 px"）再加一条见证（"确实有障碍摆在堆边上 40 px 以内"），证明这条不是空的。
- **新规则的每一条分支都要有一项测试"出现过"**：任务 35 的"开了的报一声"第一版测试只摆了"地牢开"，"区域第一次开 → 只报区域"（靠等级开 / 靠通关开）是规划变异清单的时候才发现没摆。规则写完先对着分支列一遍"这一条哪个测试摆过"，再写变异清单。
- **考"点了之后写的是哪一种原因"要挑分得出来的那一下**：锁着的地牢上点难度块，点第一档时变异"不看地牢锁没锁"之后闪的那一句（难度没解锁的原因碰巧和状态行的一样）照样让断言过；要点难度上也没解锁的那一档。
- **区域 id 和地牢 id 是两张表**：测试里 `WorldDB.dungeon("b")`（`b` 是区域的 id）是 null，`.unlock` 就地报错、后面的测试成片红。拿不准的一段配置用 `--script` 探针单独跑一遍，一眼就看得出。
- **截图脚本里往一张旧截图后面插新场景，先看下一条旧截图是不是接着它的场景拍的**：任务 35 在 8 后面插了 8b ~ 8e（各自 `_spawn` / `_drop`），第 9 张原来是接着 8 的场景拍的——`game` 随旧场景释放了（`previously freed`，进程还不退出）。给第 9 张补上自己的场景。
- **新加一条"进不去"的规则，截图脚本里直接进地牢的地方要跟着看**：`Game.enter_dungeon` 开始拦锁着的地牢之后，截图脚本里让新人物直接进古代遗迹的十几处全卡住了。现在 `_enter_dungeon` 在地牢锁着的时候进去的那一下临时把等级 / 通关记录给够、进去就改回来（`_unlock_all`）——镜头要的是地牢里的画面，人物还是原来的等级（怪物名字的颜色按等级差画，不改回来十几张截图都要变）。
- **并列的也要留见证**："最后一个名额的房间不比现在最深的那一间浅"里"并列可以"是有意的（Boss 房比它再深一步），变异成"并列也不要"是绿的——补一条"Boss 房的邻居和别的房间并列的地城很常见（900 个里一半以上）"才红。规则里每一个"可以"都要有一项"出现过"。
- **变异检查可以在仓库的拷贝上跑**（`rsync` 一份到 `/tmp`，不带 `.git`），拷贝上改坏 / 还原不影响正在改的仓库。拷贝和真仓库的测试共用 `user://tests_save`，两边别同时跑测试（截图用 `capture_save`，可以并行）。
- **`--script` 探针（`extends SceneTree`）的几条**：`_init()` 里还没有 `root`，要在 `_initialize()` 里 `call_deferred` 一个协程；`@onready` 变量要等一帧；没有 `get_tree()`（用 `root`）；怪物进场景树要有 `BattleSpace` 节点；开 `main.tscn` 的探针先把过渡时间设成 0（不然还在城镇里）；成员变量不能和函数重名；`DungeonDef` 没有 `rooms`（是 `room_count`）。`SCRIPT ERROR` 之后进程不退出，外面套 `timeout`。
- **按种子摆出来的场景要固定 `rng_seed`**：摆放的顺序一变（先定堆再摆障碍），随机数的消耗跟着变，原来"正好有 2 块障碍"的种子可能是 0 块。
- **规则写多了，变异检查会替你找出来**（任务 26 删了五处）：门内侧留空的上限 `KEEP_MAX`（每边最多 3 个单元、每多一个放大 0.5，正好 2，永远碰不到）；"最后一个名额里挑不出最深的就作废整个开局"（量过成功率相近、还慢一些）；最后一个名额的形状预筛（只省时间，量不出差别）；"退回来重算挨不挨起点房"（第一个房间的能长的地方都在起点房旁边，这条筛选用不上）；放房间时再查一遍"挨没挨着已有的房间"（能长的地方本来就挨着已有房间的某个单元，包着它又没压着它的矩形一定和那间房间共边）。
- **只省时间的规则考不到，认下来记在任务记录里**：搜索里的剪枝（`_spot_in_reach`：Boss 房的位置够不着了就不长）和预算（`OPENING_NODES` / `SEARCH_NODES`：去掉之后测试照样全绿，只是慢一倍多）去掉之后布局照样都正常，只是白烧时间。"摆法随机挑"（同一个单元里的几种摆法挑哪个）也考不到——最后的样子上量不出来。
- **随机性的规则各有各的考法**：`_order` 按权重排次序（池子里一个单元重复几次就是权重几）用 1000 次抽样考"权重 3 对 1 的排前面的占七成五左右"；留给 Boss 房的位置 / 起点房随机挑考"3 个房间的地城 200 个种子 60 多种不同的布局"（总挑第一个是 15 / 6 种）；形状随机挑考"9 种大小都有、3 x 3 的比 1 x 1 的少"（总挑最大的话 3 x 3 占三成）。
- **测试偶发的红先看是不是测试自己依赖了随机**：`_test_clear_screen` 捡东西时固定站在物品左边 30 px 按 X，捡的是脚边**最近**的一件——两件掉得近的时候捡走的是另一件，后面拿已经释放的那一件报 `SCRIPT ERROR`（约六次里有一次）。改成挑一个"站过去它最近"的位置。
- **GDScript**：局部变量和函数参数重名（`var events :=` 对参数 `events`）是解析错误；`Vector2` 没有 `get_area()`（那是 `Rect2` 的）。
- **截图探针 / 裁剪出来的文件要分两步读**：生成文件的命令和读它的工具调用有先后依赖，放在同一个块里是并发执行的，会读到还没生成的文件。
- **`Strike` 的寿命和老的判定窗口不逐帧对齐**：它按自己的钟倒数 `to − from`（施放者顿帧时停），和老实现（判定窗口挂在施放者的 `attack_time` 上）比，窗口尾部差 ±1 帧（浮点向上取整、顿帧结束的那一帧施放者不走而它走了）。只影响很晚才走进判定区的目标，测试和手感上看不出来，没有为它加规则。
- **`hud.gd` / `item_ui.gd` / `skill_ui.gd` / `character_ui.gd` 没有 `class_name`**：测试里 `var hud := main.get_node("HUD")` 拿到的节点没有类型，`var tm := hud.town_map()` 推不出类型（`Cannot infer the type`），拿它算出来的数也跟着报一串不相干的错（`Cannot pass a value of type "Vector2" as "float"`）。从这类节点身上取值要写明类型（`var tm: TownMap = hud.town_map()`、`var rs: Rect2 = tm.cell_rect(...)`）。
- **`is_equal_approx(a, b)` 只比 float**：`Vector2` / `Rect2` 用 `a.is_equal_approx(b)`。
- **用脚本替换多行代码时，模式串的第一行少一个 Tab 也会"正好出现一次"**：它是从第二个 Tab 起匹配上的，替换回去那一行多一层缩进（这次是 `retranslate()` 里的一行，`hud.gd` 解析失败，全套测试成片地红）。替换完先对改过的脚本 `--check-only` 再跑测试，别拿一次全套去发现缩进；模式串每一行的 Tab 数照 `cat -A`（`^I`）数。
- **城镇布局上的相邻是纯几何的**：`DungeonLayout.from_cells` 的 `neighbors` / `doors_from` 只看格子，和能不能走过去无关（那要看两边的 `PlaceDef.exits`，`PlaceMap.can_walk`）。`_check_exits` 只在"那边没有街区"时警告，一边有出口另一边没有的不报。测试用的城镇里每对相邻的街区都通，要考"走不过去"得另摆一张地图（`PlaceMap.build(def, cell)` 原地重建）。
- **`PlaceMap.build()` 原地重建之后旧场地的节点就释放了**：测试里先存下来的 `Place` 不能再用（`square.def` 是访问已经释放的对象），要定义就用 `TownDB.start_town().place_at(...)`。`build()` 的最后发 `place_changed`，HUD 里跟着它换的东西（小地图面板的标题）这时才会更新。
- **城镇的截图 / 测试要先把鼠标挪开**：城镇小地图每帧轮询鼠标，停在面板上就描写着悬停的街区。截图脚本在 1~7、48~53 之前 `Input.warp_mouse` 到地面上，拍 2b 再挪到方块上；测试里先 `_mouse_move(Vector2(-200, -200))`。
- **被调函数里出了运行时的脚本错误，调用它的测试不停：拿到的是返回类型的默认值**（`-> bool` 是 false、`-> int` 是 0、`Variant` 是 null；探针量过）。所以 `_check(not can_walk(...))` 这种断言在规则坏到报错时反而过，只有日志里的 `SCRIPT ERROR` 看得出来——全套的"日志必须干净"和变异检查的"出现 SCRIPT ERROR 算红"就是为这个。出错的是测试函数自己的语句时才会就地中断（见上面那几条）。
- **已经释放的对象 `== null` 是真的**（4.7.2 上探针量过）："进地牢时不把小地图和旧城镇断开"这种变异考不出来（旧城镇已经释放，`map != null` 照样是假）。`HUD._town_map.map = null` 留着是为了状态明确（和 `dungeon = place as Dungeon` 一样），不是一条考得到的规则。
- **量面板的高度要看默认字体的行高**：fallback 字体 13 / 14 / 18 号字的行高是 18 / 20 / 26 px（`font.get_height(size)`），上下留白 `UiKit.PANEL_TOP` 10 / `PANEL_BOTTOM` 12，容器里每行隔 3。第一版小地图的方块 44 px，面板底边在 304，压到了物品栏窗口（顶在 294）；方块收到 36 才到 280。新加面板先拿探针量 `get_global_rect()`。
- **不带括号的多行条件要套括号**：GDScript 只在括号 / 方括号 / 反斜杠里续行，`if a or b` 换一行再写 `or c`、`var ok := a` 换一行再写 `and b` 都是解析错误（`Expected ":" after "if" condition` / `Expected statement, found "Indent"`）。套上括号以后 `:=` 推不出类型（`Cannot infer the type`），要写明 `var ok: bool = (…)`。
- **把 `for … in …:` 那一行换成别的语句时，循环体那一行要一起带走**：任务 28 把多语言测试里的 `for text in [...]:` 换成了 `texts.append(...)`，下一行 `texts.append(text)` 留成了多一层缩进的孤行，`run_tests.gd` 解析失败、进程不退出。
- **直接调 `TownDB._parse()` 之后要 `TownDB._loaded = true`**（别的 DB 一样），不然第一次查询会把真正的配置重新读进来。探针里忘了这一行：取出来是 null、脚本错误、`quit()` 执行不到，进程挂到被 `timeout` 杀掉。
- **测试里的坏配置自己得先是对的**：想让一份 fixture"合格"，它的街区之间要有对着的出口、每一块都要走得到，不然会多出"出口那一边没有街区""走不到"的错。期望的条数和实际不一样时把列表打印出来逐条看：任务 28 多出来的三条都是 fixture 自己的问题，少一条的那一处（配色里不认识的键报了错还是收了进去）才是真 bug。校验的测试照 `_town_errors` + `_missing(errors, [每句话的片段])` + `e.size()` 的写法：报了几条、每一条都在。
- **"不认识的键报错了"不等于"没收它"**：`_check_keys` 只负责报，自己遍历的时候要跳过不认识的键。每一条"写坏了就丢 / 不收"的规则都要配一条"结果里确实没有它"的断言。
- **读配置的时候最容易漏"算出来了没存回去"**：格子校验、查重都做了，就是忘了 `p.cell = cell`，五个街区全叠在 (0, 0)，每个出口都报"没有相邻的街区"、后面的测试成片地红。`_test_town_config` 的 `_town_mismatch` 把 `towns.json` 原样读一遍、逐字段和读出来的 Def 比（不写死内容，文件改了照样成立），这一类漏掉的字段都过不了它。
- **`TownDB` 重读之后旧的 `MapDef` / `PlaceDef` 对象就是旧的了**（和 `SkillDB` 一样）：测试里重读之后要重新取。
- **并行跑多份拷贝的测试要各给自己的 `user://`**（给每个进程设 `XDG_DATA_HOME`，指到不同的目录）：不然它们共用同一个测试存档目录，互相踩，没改过的干净拷贝都会红。变异检查分 6 片并行时踩过。
- **变异检查开跑之前先把每条原文对一遍**（原文在文件里要正好出现一次）：任务 28 的 108 条里有 7 条缩进差一层。
- **查询函数给的是 DB 自己的那份列表**（`TownDB.towns()`、`WorldDB.areas()` …都是 `return _xxx`）：测试里先存下来的那一份，在别处 `_reset()` 之后跟着被清空。我写"`TownDB.towns().size() == towns.size()`"考懒加载，两边是同一份（已经空了的）列表，`0 == 0` 恒真，变异是绿的。个数要先记成一个 int。
- **看变异结果时别用会同时匹配新旧日志的通配符**（`mut_s*.log` 同时匹配 `mut_s1.log` 和早就作废的 `mut_stdout_s1.log`）：我把第一轮作废的那一份里的"灰"当成了这一轮的，白查了一阵。每轮的日志放不同的目录。
- **往现成的循环里插代码时别照着里面某一行的缩进对齐**：`BattleSpace._resolve` 里那个"once 就撤"在实体循环的**里面**（持续区域的一个节拍是打中了人才撤的），我照它的缩进把可破坏物的结算也放了进去——登记表里只有人物时循环体一步都不走，可破坏物谁都打不着，十几项测试成片地红。探针逐帧打印才看出来。插之前先看那一行在哪一层循环里。
- **默认值不要喂给只认 JSON 写法的校验小工具**：`BreakableDef` 的默认占地是 `Vector2`、默认颜色是 `Color`，`_size()` / `_color()` 只认 JSON 数组和 `"#rrggbb"`——键没写的时候拿默认值去查，报的是"size 写错了"。不写的键跳过校验（`_size(raw["size"]) if raw.has("size") else d.size`）。`WorldDB` 同一个坑：地牢不写 `breakable_count` 时把默认的 `Vector2i` 喂给了 `_count_range`，每个地牢都报错——`if raw.has(...)` 再读。任务 35 的 `unlock.level` 又是它：不写时拿默认的 0 去过 `>= 1` 的校验，每个只写 `cleared` 的地牢都报错。
- **测试里 lambda 别直接读可能已经碎了的可破坏物**：`_until(func() -> bool: return crate.left == 1)` 在它碎了的那一帧之后访问已释放的对象，测试函数就地中断、后面的成片失败。用 `_left_is(b, n)`（先 `is_instance_valid`）。参数别写成 `Breakable` 类型：已释放的对象传给带类型的参数自己就会报错。
- **再摆下一批可破坏物之前先等场上没东西**（`_idle_field`）：`_until` 一满足就返回时上一招的判定框还在场上（活 3 帧，横向 +-300），会打到新摆的；动作也没播完（36 帧），下一下 `start_attack` 放不出来。被打飞到判定框边上的怪也要先清场。
- **贴着侧墙刷的怪第一帧会被自己的画面包围盒推离墙**（`Entity._clamp_x`，按精灵的宽度夹，旧规矩，普通障碍一样会碰上）：推完可能正好站在一个不挡路的摆设上。考"怪刷在哪儿"要在 `jump_to` 之后、走物理帧之前查。
- **边遍历边删的登记表要拿副本走**：`for b in battle.breakables: b.take_hit(player)`——碎一个就从表里去掉一个，循环跳过下一个，三个箱子只碎了两个。
- **测试里换掉 `DropDB` 的表之后，重读 `BreakableDB` 之前先把 `DropDB` 换回真正的**：可破坏物表校验掉落表，`barrel` 的掉落表不在了就报一串"没有掉落表"。另外 `DropDB._parse()` 不清上一份的稀有度权重（`_weighted` / `_weight_total`）：要干净的规则就 `_reset()` 再 `_parse()`。
- **数地上的金币堆之前，让掉的东西离人物远一点**：落在脚边（`Player.PICKUP_RANGE`）的金币走过去自动捡，六堆数出来只有五堆。
- **截图和基线比不是逐像素确定的**：基线提交自己跑两遍也有 30 张对不上（史莱姆的待机帧、传送门的光晕、世界地图标记的呼吸这类和真实时间有关的动画）。能说的是"差的是不是同一批"；逐张看过去都是动画相位才算是没变。
- **一条变异改同一个文件的两处时要叠在一起**：驱动脚本第二处从原文件重新读、再整个写回去，把第一处盖掉了，等于只改了一处（任务 29 的"顺序反了"因此是绿的）。每一处从上一处的结果上接着改。
- **有显示的时候 `Control.get_local_mouse_position()` 读的是真实指针的位置**（`Viewport.get_mouse_position()` 走 `DisplayServer::mouse_get_position()`），不是最近那个事件的位置；无头模式下它跟着合成事件走，所以无头测试里是对的、窗口里才错。"按下那一刻鼠标指着控件上的哪一点"要按事件自己的坐标算（`panel.get_global_transform_with_canvas().affine_inverse() * mb.global_position`）。别用 `Control.make_input_local()`：给它的已经是 `_gui_input` 换算过的事件，它会把 `position` 再乘一遍父控件的逆变换。
- **合成事件按住鼠标的同时真实指针在窗口外面，X11 会把真实指针的位置当移动事件送进来**（窗口被摆在屏幕上的哪儿每次还不一样）：窗口模式下截图 / 探针要拖东西，先把真实指针挪过去（`Input.warp_mouse(_to_window(抓取点))`），拖完再挪开。
- **图层次序一变，"谁在上面"不再等于场景树的先后**：物品栏界面被提到最前（4）时，商店界面那一层（3）里的确认框就盖不住它窗口里的格子——卖稀有装备的确认框开着时点 Cancel，点中的是格子。于是有了 `UiWindow.pin`：有必须盖住所有窗口的东西（确认框 / 手里的物品）的界面自己钉在最前面，别的窗口提不上去。
- **HUD 的三块面板每帧重设显示**：从外面直接改 `visible` 会被下一帧盖回去（截图脚本原来就这么藏面板），用 `HUD.set_panels_hidden`。
- **没显示过的窗口量不出它摆出来的矩形**：结算画面没弹出来过的时候是收起来的（320, 598 起、22 高），"横幅的底不压结算画面的顶"拿它去比恒成立——变异检查里"横幅在 340"是绿的才发现。量之前先让它显示出来。
- **`UiWindow.windows()` 只算还活着的**：界面随场景释放之后，登记表里留着的是已经释放的对象，而**已经释放的对象 `== null` 是真的**（探针量过：`typeof` 还是 24、`is_instance_valid` 为假）。测试开头先断言"`windows()` 是空的"再往下摆，不然这条守卫坏了也没人知道。
- **Pillow 的 `ImageChops.difference(...).getbbox()` 对 RGBA 图默认只看 alpha 通道**：截图的 alpha 两边都是 255，差值的 alpha 全是 0，`getbbox()` 返回 None——比对脚本把 149 张全判成"一致"（md5 明明不一样）。先 `convert("RGB")` 再比。
- **横幅挪位置要同时看两头**：上面是面板的底边（305 / 332），下面是结算画面的顶（368），只顾一头就压另一头（296 坐在面板底边上，340 被结算画面切掉下半截）。
- **`pkill -f` 的模式别写进自己的命令行**：`pkill -f "run_all.sh"` 把正在执行这条命令的 shell 自己也杀了（它的命令行里就有这串字），后面的步骤全没跑、也没有任何输出。要杀按 PID（`pgrep -f "run_all[.]sh"`，方括号让模式不匹配自己）。
- **同一个函数里后声明的变量，前面插的测试用不了**（`g` 在后面的拖动那段才声明）：新加的断言里另起一个名字。
- **断言"关着的窗口按下去什么也不提"时别拿 `UiWindow.top()` 比**：关掉了也还是它（下一个被提上去的才换），比图层。
- **探针 / 测试动 `Settings` 之前先换掉 `save_path`**：`Settings.bind` / `set_option` 会写盘，默认的 `save_path` 是玩家真正的 `user://settings.cfg`。我有一个探针没换就调了 `bind`，往真文件里写了一段 `[keys]`（按原样还原了：原来只有 `[locale]`）。最稳的做法是给探针进程设 `XDG_DATA_HOME`——整个 `user://` 都落在 /tmp 里；至少也要在第一次写之前 `Settings.save_path = "user://probe_xxx.cfg"`。跑完看一眼真文件的修改时间。
- **`ConfigFile.get_value` 的默认值别给 `null`**：引擎把 `null` 当成"没给默认值"，键不在时报一条 `ERROR: Couldn't find the given section ... and no default was given`（`Settings._read_options / _read_keys` 踩了：只改过一个开关，下一次加载另一个开关不在文件里，日志一下多出二十几行 ERROR）。给一个不会和合法值混淆的哨兵（`""`），或者先 `has_section_key`（`UiWindow.saved()` 是只遍历已有的键）。
- **GDScript 里压缩数组是按引用传的**：`var b: PackedInt32Array = dict[key]` 之后 `b.append(...)`，`dict[key]` 也跟着变——测试里给 project.godot 的键补空格位，把拿来对照的那一份也改了（"InputMap 里的键和 project.godot 的一致"怎么比都是假）。要改先 `duplicate()`（`Settings.keys_of` 返回的就是副本）。
- **赋值语句不能靠换行续写**：`var x: bool = A and\n\t\tand B` 是解析错误（`Expected statement, found "Indent"`），换行续写只在小括号 / 方括号 / 调用的参数列表里行得通；`--check-only` 一次只报第一处。多行的布尔赋值整个包在 `()` 里。
- **没有 `class_name` 的脚本不能 `as ItemUI`**（`Could not find type "ItemUI"`）：`item_ui.gd` / `skill_ui.gd` / `hud.gd` / `main.gd` 的节点只能用没类型的变量接（`var items_now = main.get_node("ItemUI")`）。解析错误时进程不退出——跑测试 / 探针都套 `timeout`。
- **`InputMap` 里自己的动作按物理键码绑，内置的 `ui_cancel` 按键码绑**：合成的按键事件（`InputEventKey`）要同时写 `keycode` 和 `physical_keycode` 才两边都对得上（测试里的 `_key_tap`）；只写一个的话另一类动作不认。`Settings` 存的、套回 `InputMap` 的都是物理键码（按的是键的位置）。
- **"返回选人界面"不能在测试里真走**：测试脚本是手动 `add_child` 到 `root` 下的，`current_scene` 还是测试节点自己——`change_scene_to_file` 掐掉的是测试进程。全套测试里用 `Game.leaves = false` 只收信号；真的换场景 / 退出用一个单独的探针进程验（`current_scene = main` 之后按系统菜单的流程走一遍，`XDG_DATA_HOME` 指到 /tmp）。
- **截图里别让别的飘字压住要拍的那一行**：`SkillBook.add_sp` 会发 `sp_gained`、头顶飘一行 `SP +N`（0.75 秒），和 `+N MP` 在同一个位置。摆场景时给 SP 用 `sp_total += n`（不发信号），或者等它没了再拍。
- **对着一份配置先写好预期再改测试数据**：`Settings.keys_of` 永远是两格（空格位是 `KEY_NONE`），我按一格写了七八处预期，红了才知道是对预期不对；同类的还有"一排三个"的顺序（`GridContainer` 是一行一行填的：上 / 下 / 左，再右 / 跳 / 攻击）。
- **改了测试的摆法，要把同一段里靠鼠标 / 站位说话的断言都过一遍**：为了考"开菜单时收快捷栏的提示框"，我把鼠标改成停在快捷栏的格子上再按 Esc；同一段里"压暗的一层挡住鼠标"那一项靠的却是"菜单开着之后鼠标再移到格子上"——鼠标一直停在那儿，不会再"进入"一次，挡没挡都一样（第一轮红、第二轮才绿）。现在先挪开再停回去。
- **MP 回复不再是常数，`_refresh_stats` 会把它算回来**：`Player.mp_regen` / `hp_regen` 现在每次刷新能力都按等级、体力 / 精神、加成重算（任务 36）——测试里 `player.mp_regen = 0.0` 关掉回复之后，只要有东西刷新了能力（学技能、穿脱装备、升级、上 / 解减益）它就回来了，要在那之后再设一次（`_test_command_refund` 里学完强制技能的那一处）；默认数据 30 级是 6.6 / 秒，不再是 2。
- **HP 会自己回了，写死数值的旧断言要改成从读到的数算**：把 HP 压低之后等很多帧会多回几点（等 5 秒冷却 +2）。考"攒够 1 点才加"的采样点要挑两种取整分得开的时刻：1 / 3 / 8 秒正好是"向下取整"和"四舍五入"结果一样的时刻（变异检查里"四舍五入"是绿的），加了一个 2 秒的才红。
- **同一种百分比加成先加总、再乘一次**：戒指 `hp_regen +50` 和减益 `hp_regen −50` 抵消成原样，不是 1.5 × 0.5——所有走 `stats` 的键都是这一个算法，写期望值的时候别乘两遍。
- **测试里别对 DB 的常量字典直接取下标**：`ItemDB.STAT_INFO["hp_regen"] == {...}` 写在 `_check` 里，常量折叠成解析期取下标——变异检查把键删掉之后测试脚本解析不过、一项都没跑，判成灰（不算红）。写 `.get("hp_regen", {})`，后面用到这个键的调用前先 `has`。
- **配置里相等的两个数，互换的变异是绿的**：`divisors.hp` 和 `divisors.mp` 都是 250，"HP 的回复量用了 MP 的除数"不红；考"读的是哪一个"要临时喂一份把两个数分开的配置（500 / 125）。
- **加一个属性键是四处一起改**：`ItemDB.STAT_INFO` 加键，文件头的说明、`ui.csv` 里它的名字（测试扫 `STAT_INFO` 的名字，缺了报没翻）、人物窗口的行（要显示的话），改完 CSV 记得 `--import`。
- **截图比对要把基线代码也拍两遍、四份一起比**：基线自己拍两遍就有 35 张不一样（怪物的站位、掉落的落点、大地图标记的光圈相位都跟着时机走），只拿"新的两遍都和基线不一样"当"确定的改动"会把一堆时机差算到改动头上。拷一份仓库、把改过的文件用 `git show HEAD:path > 文件` 还原成基线再拍一遍，四份逐像素比：和基线比新的两遍在同一批像素上都变了、而基线自己的两遍在那儿没变，才是归得到改动头上的（任务 36 的 177 张里这样的 24 张：底部一排 HP / MP 的数 12 张、人物窗口 12 张）。
- **同时起跑的几份截图会一起骗人，份数要多、起跑要错开**：任务 38 先拍了基线 3 份 + 新代码 2 份（后四份同一条命令起跑），比出 5 张整张的"稳定差"和 20 多张不稳定的图里零星的——怪物头顶的悬停文字没了、结算画面里这一趟的金币 147 变成 152、大地图上一排排的小点，看着都像改动。两个原因：同一秒起跑的进程动画的相位一致，"各遍都一样"是巧合（新代码只有两份时尤其靠不住）；并行的窗口共用一个鼠标，靠鼠标真实位置的悬停（怪物头顶的状态文字）会被别的进程挪走。各错开 11 秒再拍（基线 4 份、新代码 4 份）之后只剩真正的 4 张。这种差先多拍几份再归因，别急着算到改动头上。
- **拍换语言之后的窗口要等中央的横幅淡没**：F2 的 `Language: …` 横幅显示 1.5 秒再淡出，位置（308 ~ 364）正压在人物属性窗口的中段——等 110 帧拍出来还有半透明的残影压在表上，等够 200 帧。

- **捡起整格的时候，地上那一格和物品栏里的是同一个对象**：`Inventory.add_stack` 把传进去的 `ItemStack` 原样放进空格（不拷贝——强化等级 / 耐久都在它身上），`Player.try_pick_up` 这时不能再让 `GroundItem.take()` 去减它的数量（物品栏里那一件跟着变少，甚至归零，一串两百多条断言跟着红）。整个捡起来走 `GroundItem.remove()`（只把自己从地上收走，不碰那一格）；只捡走一部分（地上还剩几个）才 `take`。
- **磨损别发 `changed`**：只是磨了几下发 `worn`（Game 记一笔要存、开着的提示框重写那一行），磨到 0 才另发一次 `changed`（属性从此不算它了）。测试里"把属性临时改大、再发一次 `changed` 让人物重算"的地方很多，磨损也发的话那些数会被重算掉；语义上格子里的东西也没变。
- **货单比露出的一屏长时，后面的行要先滚过去再点**：`ScrollContainer` 里滚出视口的行不在鼠标底下，按它的全局矩形移鼠标点到的是别的行。测试里的 `row_at` 先把滚动条拨到那一行（`scroll_vertical = max(0, 行号 × 行高 − 露出的高度)`），以后加长的列表都这样。
- **lambda 捕获局部变量是按值**：闭包里引用的局部变量拿到的是定义那一刻的值，之后重新赋值它不跟着变。测试里要"点现在的位置"就在 lambda 里重新查一遍（`get_global_rect()`），别把算好的坐标先存在局部变量里给它用。
- **`Callable.call()` 的返回值是 Variant**：`var n := f.call()` 推不出类型（报错），要写 `var n: int = f.call()`；lambda 自己有返回类型也一样。
- **常量数组是普通 `Array`，不能直接赋给 `Array[T]` 的变量**（`var t: Array[int] = ALWAYS` 报错）：用 `t.assign(ALWAYS)`。
- **字典比较里 `0` 和 `0.0` 不相等**：`{"durability": 0} == {"durability": 0.0}` 是 false（先比哈希，int 和 float 的哈希不一样）。断言里的字面量要和存进去的是同一个类型：耐久是 float，`count` / `plus` 是 int。
- **Python 写的补丁，模式串的缩进要和 GDScript 的 Tab 一字不差**：补丁里用空格写的模式对不上（`matched 0 times`），而且一条没对上、后面的都不应用。写个把空格换成 Tab、每条必须正好匹配一次的小工具再打补丁。
- **从 JSON 拿出来的值先看类型再比较 / 再放进带类型的变量**：`v == "all"` 在 `v` 是数字的时候运行时报 `Invalid operands 'int' and 'String' in operator '=='`（`"cure": 5` 让读配置当场崩），`var armor: bool = v.get("armor")` 在值是字符串的时候也是运行时错误——两处都是任务 38 的测试喂了一份坏配置才发现的（原来的测试数据没有这两种写法）。先 `v is String` / `is bool`，或者用没类型的变量接。
- **"剩下的时间不比新的短就没效果"只在同一帧里成立**：增益 / 免疫的钟从下一帧起就在走，喝下去等两帧再喝第二瓶，剩下的已经比一瓶短了——会刷新、会消耗。考"没效果不消耗"要在同一帧里连着用（`_test_consumables`），中间别 `await`。
- **`slot_view` 只在显示着的那一页上有**：物品栏窗口停在装备页的时候拿消耗品页的格子是 null（`get_global_rect` 报错，测试函数就地中断、场景没释放，后面的测试红一串）。先点页签（`items._tab_buttons[i]`）。
- **`_floating_node` 取的是第一枚同字的飘字**：同一句话前面飘过（小瓶蓝药和混合药水都回 24 MP）时拿到的是旧的那一枚（已经往上飘了）。要最后飘出来的那枚自己写个循环取。
- **商店窗口只长不缩**：`PanelContainer` 的最小值变小以后窗口不自己缩回去（长高时改的是偏移），同一个场景里从长货单换到空页窗口还是高的，关掉重开也不缩。"长出来的那一截挪回屏幕里"改的也是偏移：贴着上边记下的位置被挪过一次之后就一直待在挪过去的地方。要考"贴着上边往下长"得在同一个场景里让窗口开出来还是矮的（`open` 之后同一帧里换到空页）。
- **`skill_ui.gd` 没有 `class_name`**：测试里写 `var ui: SkillUI = ...` 解析不过（`Could not find type "SkillUI"`），要写 `CanvasLayer`（`ShopUI` 有 `class_name`）。
- **变异清单里"把下限改小"要真的小到放得过那个值**：`whole_number(v, 0)` 改成 `whole_number(v, -1)` 看着像"收下负数"，其实 −1 的下限还是拦着 −5，是等价变异（任务 38 第一轮两处绿之一，另一处是测试没考到）。写成 −100。
- **重置的价钱别心算**：`reset_cost(n) = base + step × (n − 1)`，重置过 3 次下一次是 600、第 10 次才到 2000 的顶；任务 38 的测试里三处期望值先写错了，跑出来才对。

- **两个 DB 互相要对方的数据（任务表 ↔ 世界地图）**：`world.json` 的 `unlock.quests` 指任务、任务的目标（`clear`）指地牢，谁也不能依赖谁。做法：先读的那个每读完一份配置就把解锁条件交给后读的那个查（`WorldDB._link_unlocks` → `QuestDB.drop_unknown_quests`；那时任务表没读完就先不查、只记下"读完了再查"），后读的那个读完了再对着先读的整个查一遍（`QuestDB.pull_world`，只从 `ensure_loaded` 调）。测试里注意：`QuestDB._parsed` 在 `_parse` 的**末尾**才置 true；单独调了 `QuestDB._parse` 要自己调 `pull_world`；两个都 `_reset` 过就先 `WorldDB.ensure_loaded()` 再 `QuestDB.ensure_loaded()`；`_parse_unlock` 会把重复的任务 id 去重（`["a", "nope", "nope"]` 只报一次 `nope`）。
- **`-- --only=_test_a,_test_b` 只跑点名的测试**（任务 40 加的调试入口；名字拼错的只在日志里 `push_error` 一句，照样退出码 0，看 `=== only … ===` 行核对跑没跑）。单跑时测试函数中途的 `SCRIPT ERROR` 同样不让失败数变多（那个函数就地中断、后面的检查不跑）：每次都 grep 一遍日志；被中断的场景没释放，还会连累后面的测试。
- **测试里往 DB 的列表里塞临时定义，用完要拿掉**：`QuestDB._quests.append(临时任务)` 忘了 `pop_back`，下一个测试的"可接"清单里多出一行（任务 40：规则测试末尾的收集任务漏了，界面测试单项跑是绿的、五个一起跑才红）。同一条测试函数里换了一个场景，旧变量不会自己指到新的上（`inv` 还是上一个人物的物品栏）：换了场景之后用 `player.inventory`。
- **没进场景树的节点要自己 `free()`**：测试里 `Prop.new()` 造了一个摆设只为了调一个函数，忘了放掉，全套跑完退出时报 `ObjectDB instances were leaked` / `RID … leaked`，日志就不干净了。
- **信号参数是带类型的数组时，`emit` 不能直接给数组字面量**（`Cannot convert argument 1 from Array to Array`：处理函数不会被调用，只打一行 ERROR）：先赋给一个带类型的变量再 emit。
- **面板搬进容器以后偏移不再决定它的大小**：说明面板现在在左上角那一列（`HUD._left`）里，被窗口压得只剩标题时缩成了标题那么宽（190 而不是 480）——容器的子节点靠 `custom_minimum_size.x` 保底宽度（`HUD._panel`）。截图对比看出来的，测试里考"只剩标题时还是 480 宽"。
- **界面的行重建之后，新行的布局要到帧末才排好**：`quests.changed.emit()` 之后行是当场重建的，接着要鼠标点某一行先 `await _step(2)`；从表里拿掉一个定义不会自己发信号，测试里要自己 `quests.changed.emit()`。
- **`note_all` 记几笔的次序不是参数的次序**：考"第几句飘在哪一行"时把行号排好了再比，别按名字对号。
- **`bool("yes")` 这种写法解析不过**（`Nonexistent 'bool' constructor`）：字符串转布尔写 `v == "yes"`；存档里的 `1` 是 int（`typeof(v) == TYPE_BOOL` 才算写了布尔）。
- **截图脚本里"全都开了"的大地图 / 解锁镜头要先把任务都算交过**（`_finish_all_quests`）：区域的条件里可以要任务（天空之塔要登塔通行证），人物满级、地牢全通关还不够。拍老镜头时成就像早就达成过一样（`_attain_all`：成就的飘字 / 横幅只会挡着要拍的东西），拍任务和成就那一组（`--part=quests`）从头开始。
- **广场能走的纵深只到 590 左右**（再往下是南门）：把人物摆在卫兵（760, 560）旁边时取 y = 575 这种，别按 `+ Vector2(0, 60)` 往下顶到门里。
- **仓库外的探针脚本（`extends SceneTree`，`godot --headless --path . -s x.gd`）要在 `_init` 里 `_run.call_deferred()`**：在 `_init` 里直接 `await` 的时候场景树还没跑起来；存档 / 设置的路径照前面那条换成自己的。
- **按编号改变异清单的脚本，条目的结尾是"以三个单引号开头、以 `),` 结尾"的那一行**：中间那行也是以三个单引号开头（后面跟的是替换后的文本），认成结尾会把条目截一半、把下一条也吃掉（任务 40 修过一次）。改完和改之前的拷贝 diff 一遍，再跑生成器看条数。

## 工作流

- 规划、决策和执行过程写进 Obsidian：`/home/dzj/Documents/Obsidian Vault/sword_and_magic/任务N-xxx.md`（已有任务 1~46 的文件：1 ~ 29、32 ~ 38、40、43 有完整记录，39 ~ 42、44 ~ 46 是从各任务末尾的"后续可做"整理出来的待开始任务，每份只有任务原文（45 / 46 还带着任务 36 量的现状），其中 19 / 30 / 31 是用户标了「废弃」的；动手前先看最近的一份完成的记录）。代码目录里不放设计 / 计划类 markdown。
- 接 Spine 骨骼动画之前先看调研：同一目录的 `调研-Spine骨骼动画接入.md`（版本对应、API、切换动画、碰撞体、换武器、实测结论和坑）。
