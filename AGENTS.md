# sword_and_magic

Godot 4 的 2D 斜 45° 动作游戏 demo（DNF 式）：纵深分格碰撞、房间制地牢、多街区城镇、道具 / 装备 / 掉落 / 技能树 / 等级、大地图选地牢和难度。
设计方向：**照搬 DNF 的机制，不搬具体内容**；数值都放进配置，之后再调。

## 当前阶段：基础功能开发

现在只做**机制和系统**——碰撞、房间、物品栏、技能、等级、大地图这类规则。**不做具体内容**：某一个具体的物品、某一个具体的技能、某一种怪物这类数据内容，都先不设计。

- `data/*.json` 里现有的条目和占位美术都是为了验证功能放的**测试数据**，不是正式内容：不要花时间去起名、写描述、调平衡或扩充数量。
- 为了验证功能对不对，可以加测试用的物品 / 技能 / 怪物，够用就行。现有的条目被测试和截图脚本按 id 引用（如 `swift_boots`、`basic_mastery`、`ogre_boss`），不要随手改名或删除。
- 加一种测试怪物只要在怪物表 `data/monsters.json` 里加一行；画面可以复用 `slime.tscn` / `ogre.tscn`（不写 `scene` 时用 `res://scenes/<id>.tscn`），数值都写在表里，场景只有画面。它在哪个地牢出现，改 `world.json` 里那个地牢的 `monsters` / `boss`。掉落 / 经验在 `drops.json` / `character.json` 里加表，再用 `drop_table` / `exp_table` 指过去（不配就不掉东西、不给经验）。生成怪物走 `MonsterDB.spawn(id)`，不要直接实例化场景。
- 画面都是临时的：角色和怪物以后要接入 **Spine 骨骼动画**，场景物品、背景、UI 等以后要换成**图片**。所以现在不要打磨程序画出来的占位画面（`arena.gd` / `prop.gd` 的 `_draw`、`UiKit` 的面板）。碰撞和规则不要依赖画面是怎么画的——包围盒走 `BoundsProvider` 就是为了换成 Spine 时不用动规则——但也不用提前做接入。

## 命令

**引擎锁定 Godot 4.7**（现在是 4.7.2）：命令行 `godot` 和编辑器是同一个二进制 `~/app/Godot_v4.7.2-stable_linux.x86_64`（`~/.local/bin/godot` 是指向它的软链）。不用兼容 4.3 及更早的版本，4.4 以后的 API 可以直接用。

```bash
# 跑游戏
godot --path .

# 全部测试（自研测试，没有 GUT / gdUnit；约 3 秒，退出码 0 / 1，末行 "=== N checks, M failures ==="）
godot --headless --path . --fixed-fps 60 res://tests/run_tests.tscn

# 截图（需要显示环境）：按编号输出 48 张 PNG，供人工检查画面
godot --path . --fixed-fps 60 --disable-vsync res://tests/capture.tscn -- --out=/tmp/sam_shots

# 占位美术（Python + Pillow）
python3 tools/gen_placeholder_sprites.py   # assets/sprites/ 和 *_frames.tres
python3 tools/gen_item_icons.py            # assets/icons/
python3 tools/gen_skill_icons.py           # assets/icons/skills/

# 新增了带 class_name 的脚本之后跑一次：让编辑器重新扫描（注册新类、生成 .gd.uid），无头运行不会自己扫描
godot --headless --path . --import
```

没有 lint / format 工具，也没有 `.editorconfig`：改完代码以测试运行为准，日志里出现 `SCRIPT ERROR` 就是脚本解析或运行错误。
基线（2026-12-03）：660 checks, 0 failures（Godot 4.7.2）。

## 目录

- `scenes/`：`main.tscn` 是入口（Game + FX + DebugOverlay + Battle + 各界面的 CanvasLayer）；`game.tscn`（Camera + Player）；地牢 `dungeon` / `room`、城镇 `place_map` / `place`；`player` / `slime` / `ogre`（怪物场景里只有画面，数值在怪物表）。
- `scripts/`：全部 GDScript，平铺一个目录，都有 `class_name`。
- `data/`：JSON 配置——`items` / `skills` / `drops` / `character` / `monsters` / `world`。
- `assets/`：`sprites/`（player / slime / ogre 和 `*_frames.tres`）、`icons/`（技能图标在 `icons/skills/`）、`shaders/`。
- `tests/`：`run_tests.gd`（测试）、`capture.gd`（截图）。
- `tools/`：占位美术的 Python 生成器，目录里有 `.gdignore`（Godot 不导入它）。
- `.import`、`.gd.uid` 跟着资源入库，不要删。

## 架构

**节点层**

- `Main`（`main.gd`）只做连线：把 Game / Player 的信号接到飘字（`FloatingText`）和特效（`SlashFx` / `RingFx`），都生成到 `FX` 层。
- `Game` 拥有玩家、镜头和当前地点 `place`，是流程中心（城镇 ⇄ 大地图 ⇄ 地牢、通关记录 `cleared`、难度解锁 `is_unlocked`）。切换地点 = 渐隐 → `_swap()` → 渐显，期间 `transitioning = true` 并锁输入。
- `Dungeon`↔`Room` 和 `PlaceMap`↔`Place` 是同构的两套：一个房间 / 街区正好一屏（1280×720），按格子摆在 `cell * SIZE`，镜头滑动切换。里面都有 `Arena`（地面、分格、门，`@tool`）和 `World`（障碍、怪物、玩家，按 Y 排序）。
- 玩家和镜头全局唯一，进地点时被 reparent 进那个地点的 `World`。

**战斗**：不用 Godot 物理引擎，规则全在 `BattleSpace`。命中 = 同一分格 且 判定框与目标包围盒相交；只有地形（`Obstacle`）卡脚底 `footprint`，实体之间不卡位。`Entity` 是 Player / Monster 的基类：节点原点 = 脚底，`Visual` 按离地高度 `height` 上移，包围盒由 `BoundsProvider` 提供。
坐标：x 横向，y 纵深（越小越远），height 离地高度；`Arena` 不要旋转 / 缩放。

**数据层**（`RefCounted` + static，不依赖场景节点）

- `ItemDB` / `SkillDB` / `DropDB` / `CharacterDB` / `MonsterDB` / `WorldDB`：读 `data/*.json`。公开的查询函数都先 `ensure_loaded()`（懒加载）；下划线开头的 `_find_*` 只查已读入的数据。校验时的依赖方向是 `WorldDB → MonsterDB → DropDB / CharacterDB → ItemDB`，没有环。
- `GameData`：Def 数据类（`MapDef` / `PlaceDef` / `DungeonDef` / `SpawnDef` / `DifficultyDef` / `AreaDef`）和城镇布局 `_build_town()`——这是唯一还写在 GDScript 里的"配置"。
- `DungeonLayout`：房间布局的生成，纯数据。`Room` 按地牢定义掷出怪物组成（`DungeonDef.roll_room` / `roll_boss_room`），再用 `MonsterDB.spawn` 生成，自己不认识任何具体的怪物。

**状态与界面**：规则和数据在 `Player`（等级、经验、`_refresh_stats`）、`Inventory`、`SkillBook`（`RefCounted`，用 `changed` 等信号通知）。`HUD` / `ItemUI` / `SkillUI` / `CharacterUI` / `WorldMapUI` 都是 `CanvasLayer`，没有 .tscn，用 `UiKit` 的 panel / label / button 在代码里搭；它们只读状态、发信号，不写规则。`WorldMapUI` 在树里排最后（开着时先截住按键），`ItemUI` 的 layer 是 2，Game 的黑屏过渡层是 100。

## 配置驱动

道具 / 装备、掉落表、技能、人物成长、怪物、区域 / 地牢 / 难度都走 `data/*.json`，**不硬编码**。每个文件的格式以对应 `*DB` 的文件头注释为准，改格式时同步更新。

| 要加什么 | 改哪里 |
| --- | --- |
| 道具 / 装备 | `data/items.json` 的 `items`，图标放 `assets/icons/` |
| 技能 | `data/skills.json`，图标默认 `assets/icons/skills/<id>.png` |
| 怪物 | `data/monsters.json` 的 `monsters`，画面场景默认 `res://scenes/<id>.tscn` |
| 某个地牢刷什么怪 | `data/world.json` 里那个地牢的 `monsters`（每种几只、从多深起）、`boss`、`boss_minions` |
| 掉落 / 经验 | `data/drops.json` / `data/character.json`，由怪物表里的 `drop_table` / `exp_table` 指过去 |
| 地牢 | `data/world.json` 里所属区域的 `dungeons` |
| 区域 | `world.json` 的 `regions`，再到 `GameData._build_town()` 给它一扇门 |
| 城镇街区 | `GameData._build_town()` |

DB 读取时会校验：出错就 `push_warning` 并记进 `errors`，测试断言 `errors` 为空。**不认识的键会被报错**，所以新增字段时要同时改 DB 里的允许键列表。

## 代码约定

- GDScript，Tab 缩进，函数签名和变量都带类型。
- 注释和 `##` 文档注释用中文，文件头写职责和规则；玩家可见的文字（界面、物品名、技能描述、飘字）用英文；测试里的检查描述用英文。
- 按键动作都定义在 `project.godot` 的 `[input]`（J 攻击、I 物品栏、K 技能、P 人物、N 大地图、X 拾取、B 回城、R 重打、F1 调试绘制）。加新按键时加动作、不要判断物理键，并同步 `hud.gd` 里手写的说明面板。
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
- 无头测试要 `--fixed-fps 60`；截图要 `--disable-vsync`（窗口被遮挡时垂直同步会卡住主循环）。

## 工作流

- 根目录的 `task.md` 是任务队列（本地文件，不入库）：一次只做一个任务，状态分待开始 / 进行中 / 已完成，做完要改状态。
- 规划、决策和执行过程写进 Obsidian：`/home/dzj/Documents/Obsidian Vault/sword_and_magic/任务N-xxx.md`（已有任务 1~7 的记录，动手前先看最近的一份）。代码目录里不放设计 / 计划类 markdown。
- 接 Spine 骨骼动画之前先看调研：同一目录的 `调研-Spine骨骼动画接入.md`（版本对应、API、切换动画、碰撞体、换武器、实测结论和坑）。
- 按 `task.md` 的约定：过程中自主决策、不停下来问、不进计划模式；一个任务完成后跑测试、提交、推送到 `origin main`，然后停下。
