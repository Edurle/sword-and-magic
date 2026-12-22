# sword_and_magic

Godot 4 的 2D 斜 45° 动作游戏 demo（DNF 式）

## 当前阶段：基础功能开发

现在只做**机制和系统**——碰撞、房间、物品栏、技能、等级、大地图这类规则。**不做具体内容**：某一个具体的物品、某一个具体的技能、某一种怪物这类数据内容，都先不设计。

- **世界设定是唯一的例外（任务 47）**：七个大陆、每个大陆 8 个地牢（主线门户 → 脏腑 → 巢穴 + 支线，一共 56 个区域）、榆渡城的九个街区和七座晶门，写在 Obsidian 的 `sword_and_magic/大陆设定.md`；`world.json` / `towns.json` 里的名字、推荐等级、开放条件、大陆地图上的位置、每扇晶门开在哪个街区都按它填。**这些名字和数值还是测试数据**（怪、掉落、技能都还是原来那一套占位）：别调平衡、别扩充数量；要改世界设定先改那份文档、再照着改配置，两边不一样以文档为准（它末尾有一节修订记录）。配套的三份美术**提示词**（Seedream 的写法）也在 Obsidian：`美术提示词-1-榆渡城（背景图与装饰物）` / `-2-世界地图与大陆地图（背景地图和地牢的图片）` / `-3-地牢内（背景图、地形、装饰、可破坏物）`。
- **现在的图和声音都是占位 / 试验数据，不是正式内容**——不要打磨、不要重画、不要替用户定画风：
  - `data/*.json` 里现有的条目和占位美术（`tools/gen_placeholder_*.py` 生成的 `assets/` 下的图和声音）是为了验证功能放的；以后换成自己的资源 = 换文件、改配置里的路径。
  - 数字字库的占位图（`assets/ui/digits/`）：用户说自己画 0 ~ 9，画好了 = 换文件 / 改 `data/digits.json` 里的路径（一套一个文件夹 `0.png` ~ `9.png`，十张要一样高、宽可以各不相同，显示时按 `height` 等比缩；写法见 `DigitDB` 的文件头）。
  - 生成过的三轮试验图（接进配置看效果的，同样别打磨 / 重画 / 再出）：任务 52——孢子温室 / 毒沼泽的房间背景、翠郁大陆的大陆地图和 8 个地牢的图片、3 种可破坏物（人物 288 高之前出的，配置里写 `"scale": 1.37`）；任务 57——榆渡城九个街区各一张背景（`assets/backgrounds/town/<街区 id>.png`）、`assets/props/town/` 的摆设（用着 34 张，另 8 张备用）、`assets/props/gates/` 的七座晶门（2 倍的图，写 `"scale": 0.5`）；任务 65——翠郁大陆 32 种怪各一张透明底的图（`assets/monsters/sylvana/<id>.png`，写 `"scale": 0.5`；孢子温室的普通房里留着史莱姆 / 食人魔——Lv.1 的每日任务要数史莱姆、Lv.3 的主线要两只食人魔）。**任务 65 的图和怪物表那 32 行都是脚本生成的**：要改名单（`roster65.json`）或 `rows65.py` 里的 `ROWS` 再跑，别手改 `monsters.json` 的那 32 行。每一轮的提示词、台账、脚本和出图的写法在 Obsidian 的 `附件/任务N-生成的图/` 的 `说明.md` 里，再出图先看它。
  - **生图的硬规矩（用户定的）**：再出图得用户另行下令；一次调用只出一张、不许批量（小物件出成一张透明底的拼图、再按全透明的行 / 列切开，不算批量）；生成的图必须落盘；总数有上限，每一轮的额度用不完不结转；不超过 2K（特效素材那一轮用户说不要 2K）；key 只从环境变量 `ARK_API_KEY` 来。图**不缩放**（一屏的背景是 2 倍的 2560 × 1440）；立在地上的小物件也是 2 倍的图，配置里写 `"scale": 0.5`（不写按文件的尺寸画，是该有的两倍大）；比两屏大的场景（榆渡城、地牢的大房间）一张出不了，按瓦片拼（`tools/stitch_tiles.py`）。
- **美术风格还没定**：用户喜欢香草社那一类（胧村正 / 圣兽之王 / 龙之皇冠，最喜欢龙之皇冠），任务 108 / 110 两轮试了三个变体（V1 龙之皇冠 / V2 胧村正 / V3 圣兽之王），等用户看对照板选（任务 109，待反馈）。选定之前仓库里照旧是"二次元厚涂"：别换画风、别把试验图接进游戏、别自己再出图（两轮的图一张都没进仓库，在 Obsidian 的 `附件/任务108-画风试验/`、`附件/任务110-画风试验第二轮/`，先看各自的 `说明.md` 和 `对照板/`）。用户已经定下来的几条：**游戏里不做蜘蛛**（魔物、场景、提示词里都不写蜘蛛 / 蛛网 / 蛛丝；测试数据里的 `web_weaver` 等重做怪物的时候第一个换，在那之前别手改它）；女性角色要性感，但不能违规（违规 AI 出不来图）；晶门不要"悬着宝石的传送门"那种 AI 味儿很重的样子；地面的接缝、背景和地面之间的过渡在正式做场景的时候要解决（做法只在样张里试过、没进游戏，照第二轮 `说明.md` 里写的做）。
- **人物占画面高度的 40%**：人物看得见的高是 288（逻辑一屏 1280 x 720 的 40%），街区 / 房间还是一屏、镜头不放大，世界上所有的长度 / 速度 / 距离都按 k = 288 / 105 放大了（数字见「架构」里那一条，`_test_scale_layout` 盯着）。左上角的说明面板只在开发时有（`-- --dev`，`Game.dev_mode`；真正玩的时候没有）。三份「美术提示词」里写明的尺寸都按它更新了。
- **女巫师的技能（任务 66）和技能特效（任务 113）**：六个技能（`heavy_strike` / `fire_ball` / `ice_blades` / `thunder_strike` / `void_rift` / `magic_shield`）的数值和几率都是测试数据——不调平衡；搓招的指令要改在 `skills.json` 里改 `command`（写法见下面「搓招是一串步骤」），不改指令的写法。特效场景 `assets/fx/sorceress/` 下的 7 个 `.tscn` 都是 `tools/gen_fx_scenes.py` 生成的（跑一遍和提交着的逐字节一样）——**改样子改脚本、再生成，别手改 `.tscn`**；`painted/` 下是生成的图。这批图要不要当正式的、哪里要重出，等用户看过说——在那之前别自己再出图、别打磨。对照在 Obsidian `附件/任务113-女巫师技能特效的生成图/对照/`。
- **只做了规则、真表里还没写的**：测试和截图用的都是探针（内存里临时塞进去、用完读回真的），**不要自己往真表里加**——哪些写、各写多少是内容的事，由用户定。护盾来源、冷却缩减 / 恢复 / 重置、`cancel_from`、`cast_time`、小弟、触发条件 / 增益段 / 等级、`element_effects`、暴击伤害 / 抗性、`dmg_reduce`、属性攻击 / 多属性、异常状态的叠加层数和新种类、强化的保护券 / 增幅、随机词条——真表里都只有机制自带的一两行测试数据（数值同样是测试数据）。职业表的 `hurt_radius`、怪的 `ai.walk`、`lift` 要不要写由用户定，不替用户定；增幅不做异次元气息 / 扭转书，词条不做品级 / 变换用的道具 / 属性传送 / 名字里的标语。
- **人物窗口不再加行**：窗口放不下（任务 67 加了 Final Cooldown Reduction 那一行之后再高一行就压到说明面板的街区那一行——任务 67 的决定 10；任务 78 / 79 / 82 的新属性都没加）——新的属性数写在装备 / 增益 / 被动 / 药水的提示框里（按 `ItemDB.STAT_INFO` 自动列）。无视防御的攻击不加行是因为面板上的攻击力本来就含这一部分（同 DNF 的面板）。
- **开发的时候用 `--affected` 只跑受影响的测试，收尾的整套回归照旧要跑**（并行默认 4 个进程）。新规则写完做一遍变异检查、改了画面的拍截图和基线比（见「已知的坑」）。每个任务的过程和决定记在 Obsidian 的 `sword_and_magic/任务N-xxx（已完成）.md`（任务按编号一次做一个，状态以那份记录的标题为准，动手前先看最近一份完成的记录）；**AGENTS.md 里只写现行的规矩，过程留在 Obsidian**。
- 为了验证功能对不对，可以加测试用的物品 / 技能 / 怪物，够用就行。现有的条目被测试和截图脚本按 id 引用，不要随手改名或删除。
- **占位画面、占位声音、占位的 Spine 骨架都不要打磨**：程序画的占位画面留着当"没配时"的样子；验证用的两份骨架（`assets/spine/hero/`、`assets/spine/slime/`）是测试数据——不要自己给别的职业 / 怪物做骨架、也不要自己把真的配置切到 Spine：正式的骨架是用户来做（约定见 `Art` 的文件头），做好了是换文件、改配置里的路径。

## 命令

**引擎锁定 Godot 4.7**（现在是 4.7.2）：命令行 `godot` 和编辑器是同一个二进制 `~/app/Godot_v4.7.2-stable_linux.x86_64`（`~/.local/bin/godot` 是指向它的软链）。不用兼容 4.3 及更早的版本，4.4 以后的 API 可以直接用。

```bash
# 跑游戏（开局是选人界面 title.tscn：一排 4 个角色栏，选中的有存档是 GAME START / DELETE CHARACTER，空的是 CREATE CHARACTER（起名 → 选基础职业）；Enter 或 J 进游戏）
godot --path .

# 开发模式（命令行带 -- --dev）：左上角的说明面板只在开发时有, 真正玩的时候(不带这个参数)没有。测试 / 截图脚本是开发, 自己把 Game.dev_mode 设成 true
godot --path . -- --dev

# 改完只跑受影响的测试：哪个测试依赖什么是 tools/test_map.py 记的——每个测试跑的时候进过哪些函数（在一份插了记录的工程拷贝里跑出来的）。
# 改了函数 F 就跑进过 F 的测试；改了类层面的声明就跑"进过提到过这个名字的函数"的测试；改了数据 / 场景 / 着色器 / 图就跑引用到它们的测试；没追踪过的（新加的）头一回总会跑。
python3 tools/run_tests.py --affected
python3 tools/run_tests.py --affected --dry-run   # 只列出会跑哪些、各因为什么，不跑（一秒）
python3 tools/run_tests.py --remap                # 整套重追一遍（记录从头来，约 30 秒）；看一个测试依赖什么：python3 tools/test_map.py --why _test_x
python3 tools/test_map_test.py     # 选测试的那一套自己的测试（不起 Godot，在一个临时建的小 git 仓库上考）：66 项，一秒

# 整套（收尾的回归照旧跑整套）：222 个测试按上一次量到的用时分给几个进程（默认核数的一半、至多 4 个，这台机器 4 个），约 32 秒；
# stdout 是按整套的次序接好的日志，末行 "=== N checks, M failures ==="、退出码 0 / 1 都同串行，进度和"日志不干净"打在 stderr
# 并行是拿机器换时间（4 个进程约占 4 个核、4.6 GB 内存）
# 装了 Spine 的运行库是 5294 项，没装是 5093 项——需要运行库的那些跳过，少的那些项不算失败
python3 tools/run_tests.py
python3 tools/run_tests_test.py     # 调度器自己的测试（不起 Godot）：42 项，两秒

# 串行（一个进程按次序跑，约 105 秒；python3 tools/run_tests.py --workers 1 走的是同一条路）：和并行的对照用
godot --headless --path . --fixed-fps 60 res://tests/run_tests.tscn

# 查"每个测试是不是都能离开前后的测试单独跑"（新加测试之后、并行跑红了又找不到原因的时候）：
python3 tools/run_tests.py --alone      # 每个测试单独起一个进程跑一遍，报出会红 / 日志不干净 / 项数和上一次整套不一样的（约 2 分钟）
python3 tools/run_tests.py --shuffle 7  # 次序打乱了分（种子定死，能重跑同一副）：每副里测试前后的搭配都不一样，一副 20 多秒；多换几个种子跑

# 只跑点名的几个（调试的时候不用等整套；名字拼错的只在日志里报一句 ERROR，看 "=== only … ===" 行核对跑没跑）：
godot --headless --path . --fixed-fps 60 res://tests/run_tests.tscn -- --only=_test_jobs_config,_test_jobs_rules,_test_traits_config,_test_traits_rules
# 按功能只跑几个（调试 / 变异检查点名用）：不手记名单——整套的次序（测试名 + 它那一组的标题）用 --list 看，这次改动波及哪些用 --affected --dry-run 看
python3 tools/run_tests.py --list

# 截图（需要显示环境）：按编号输出 630 张 PNG（要装着 Spine 的运行库，没装时 618 张、71 那一组跳过），供人工检查画面。每个编号拍的是什么、只拍一组用的 --part=名字，都见 tests/capture.gd 开头的说明（新加一组的说明写在那里，不写在这里）
# 截图比对（改了画面的规则要做；每个任务比出来的结果记在 Obsidian 的任务记录里，不写在这里）：
# - 基线 = 上一个任务定稿的新树拍的几遍（现在的基线：任务 85 的新树 ~/.cache/sam_t85/shots_new2 ~ new4；每个任务收尾时把"下一个任务拿哪几遍当基线"更新在这里）。
# - 新树整套拍 3 ~ 4 遍、新加的那一组单拍（--part=…）几遍、没装运行库的一套也拍一遍；机器空着拍（别和变异检查 / 别的 Godot / 远程桌面并排）。
# - 按文件比（先 sha256、不一样再逐像素）：老镜头里稳定的差应该只有"该变的"（规则变了画面跟着变的，逐张并排看过要拍的东西还在），不稳的应该都是基线自己两遍之间也对不上的、没有一张新的不稳；
#   新加的几遍要逐字节一样；日志里不该有 SHADER ERROR / ERROR / WARNING。
# - 人物带属性的攻击打中怪要掷属性自带的附加效果，跟着全局的随机数走——以后加了靠几率的东西，拍之前先想想这一掷会不会让老镜头两遍不一样（会掷的在出手之前用 _pin_random 定住）。
# - 整套和只拍一组（--part）的画面会有几个通道差 1 的像素不一样（提示框 / 头顶信息那一块的字体图集），是正常的。
# - 全跑一遍约 4.5 ~ 5 分钟(这台机器上约 280 秒; 后台跑), 耗时看显示环境。
# 截图的时候不出声: tests/capture.gd 开头把主总线静音了(AudioServer.set_bus_mute(Master)); 整套测试 / --affected / 变异检查都是无头跑的, 本来就没有声音。以后新写带着显示环境跑的脚本也照这个办——别让测试出声
godot --path . --fixed-fps 60 --disable-vsync res://tests/capture.tscn -- --out=/tmp/sam_shots

# 占位美术（Python + Pillow）
python3 tools/gen_placeholder_sprites.py   # assets/sprites/ 和 *_frames.tres
python3 tools/gen_item_icons.py            # assets/icons/
python3 tools/gen_skill_icons.py           # assets/icons/skills/
python3 tools/gen_placeholder_resources.py   # 资源接入的占位资源（任务 44）：assets/ 的 backgrounds / props / obstacles / breakables / traps / fx / drops / ui / fonts / audio / voice（BGM 转 ogg 要装 ffmpeg）
python3 tools/gen_placeholder_digits.py    # 数字字库的占位图（任务 59）：assets/ui/digits/ 的四套（physical 红 / magic 橙 / shield 白 / combo 白）各 0.png ~ 9.png + minus.png（128 高）、单位的 hit / 击；跑完要 --import。用户画好数字图之后换文件，就不用再跑它

# 拼接瓦片（任务 47 的美术提示词用；不是占位美术，是真出图以后用的工具）：把一块一块生成的背景图按格子拼成一张大图（榆渡城的九个街区 3 × 3、
# 地牢的大房间 / Boss 房），只挪位置不缩放；带重叠带的羽化过渡、按格子切开另存、修接缝的长条贴回。写法见文件头，每种场景切几块见 Obsidian「美术提示词」1 的 0.5 和 3 的 0.2
python3 tools/stitch_tiles.py
python3 tools/stitch_tiles_test.py   # 它的测试：用合成的瓦片拼回来和原图逐像素比，14 项，几秒，不调用生图模型

# 出图（任务 52 / 57 / 65 的试验用的；调用的是真的生图模型，花钱，要不要再出得用户另行下令——别自己接着出）：一次调用出一张，硬规矩写在工具里、
# 发请求之前就拦住（单张不超过 2K：每一边 <= 2560、总像素 <= 2560 x 1440；台账里的调用总数不超过 --max；另一个调用正跑着就拒绝；输出文件已有就不覆盖）。
# key 只从环境变量 ARK_API_KEY 读进请求头，不打印、不落盘。每张图旁边落三份小文件（请求 / 回执 / 结果），提示词原文留在里面
python3 tools/ark_image.py 输出.png --size 2560x1440 --background opaque|transparent --prompt-file 提示词.txt [--ref 参考图.png ...] [--ledger 台账.jsonl --max 29 --sidecar-dir 目录]
python3 tools/ark_image.py 输出.png --split-layers --ref 输入图.png --max-images 5 [--prompt-file 提示词.txt] [--ledger 台账.jsonl --max 29 --sidecar-dir 目录]
                                      # 图层拆分（Seedream 5.5 的 layer_decomposition，把一张现成的图拆成底图 + 带透明通道的图层）：只能给一张 --ref、不能带 --background、--size 只能是 auto；
                                      # 输出.png 是底图，输出_layer_<序号>.png 是各个图层，输出.layers.json 是清单，输出.stacked.png 是叠回去的样子——叠放顺序是模型定的、可能不对
python3 tools/ark_image_test.py   # 它的测试：本机起一个假的方舟，不调用真的生图模型，70 项，几秒

# 本机模型的出图工具：不联网、不读 key、不占额度——显卡、sd-cli（stable-diffusion.cpp）和模型文件都是这台机器的，换机器要先装；要不要出图照旧得用户另行下令。用法见各自的文件头。
# **sd-cli 和模型文件在哪儿，仓库里不写**（仓库是公开的）：只从参数或环境变量来——`--cli` / `SD_CLI`、`--model` / `ANIM_MODEL`、`--model-dir` / `QWEN_MODEL_DIR`；
# 这台机器上的值记在 Obsidian 任务 115 的主记录里，会话里先 `export`。模型没给就直接拒绝（退出码 2），不会去猜一个路径——领到出图的活先看这一条，别把路径写回脚本里。
python3 tools/anim_image.py 输出.png --size 1024x1024 --seed 7 --prompt-file 提示词.txt      # Animagine XL 4.0（一个 GGUF）经 sd-cli 出一张、存成文件：种子 / 尺寸 / 垫图（--init --strength）/ 高清修复（--hires）/ 无缝瓦片（--circular），带安全线和看门狗
python3 tools/anim_queue.py 批.json                                                       # 按批一张一张出（批里按名字写 anim_image.py 的选项），--dry-run 只说每张会要什么
python3 tools/qwen_image.py 输出.png --size 1536x1024 --prompt-file 提示词.txt [--ref 画风.png ...]   # Qwen Image 2.1 Turbo 经 sd-cli 出一张（--count 几张）；透明背景是写在提示词里的，出没出来每张报一声
python3 tools/image_queue.py add --model qwen|animagine --prompt-file 提示词.txt --out 原图/a.png   # 本机模型的出图队列：add 只排队、报要等多久，队列自己的 worker 一张一张出（显卡只有一张）；status / log / pause / resume / remove / retry
python3 tools/cutout.py 原图/*.png --into 透明底/                                          # 白底抠图：从四边淹进去的近白算背景、人物留在原来的画布位置上、留 2 px 软边；--check 只说全不全
python3 tools/collage_cut.py 拼图.png --grid 4x4 --prefix icon --into 透明底/              # 拼图切开：按格（--grid 行x列）或者按连通块（--pieces）切成透明底的小图
# 它们各自的测试（替身 sd-cli + 假的显卡读数，不调用真的模型）：ark_image_test 70 项 4 秒 / anim_image_test 88 项 40 秒 / anim_queue_test 33 项 40 秒 /
# qwen_image_test 65 项 6 秒 / image_queue_test 37 项 27 秒 / cutout_test 38 项 1 秒 / collage_cut_test 22 项 3 秒

# 小物件的落盘（摆设 / 晶门 / 障碍物 / 可破坏物 / 陷阱 / 地牢的图片 / 怪物的图（任务 65）这一类"出大的再缩"的）：裁到内容 -> Lanczos 缩进给定的大小 -> 摆到正好这么大的透明画布上；
# 只缩不放；缩过之后把全透明像素的颜色洇成挨着的颜色（边缘不发黑）。整场景的背景图不走这里（生成多大存多大）。写法见文件头
python3 tools/fit_sprite.py 原图.png 落盘.png --box 192x160 [--fit cover] [--anchor center] [--crop x0,y0,x1,y1]
python3 tools/fit_sprite_test.py   # 它的测试：36 项，几秒

# Spine 的运行库（任务 53；spine-godot 的官方预编译包，GDExtension）：不入库（仓库是公开的），克隆之后装一次——下载 → 核对 SHA-256 → 解压到 addons/spine_godot/ →
# 把 licenses/ 里的协议文本放在旁边。装完跑两次上面那条 --import（第一次让扩展登记上；之后新放进来的 Spine 文件第一次导入时图集排在它的图前面，要第二次才干净）。
# 没装时游戏照跑：配置里写了 Spine 的报一条、当没写，退回占位精灵图；需要运行库的那些测试跳过、71 那一组截图不拍
python3 tools/install_spine.py            # 按本机的 Godot 版本挑包（KNOWN 里核对过 SHA-256 的才装，现在只有 4.7.2）；--zip 包.zip 用已经下载好的；--force 重装
python3 tools/install_spine_test.py       # 它的测试：不联网、拿一个假包试，31 项，不到一秒

# 占位的 Spine 骨架（任务 53 的测试数据）：Spine 4.3 的 JSON 导出（.spine-json）+ 图集（.atlas）+ 图（.png），输出到 assets/spine/<名字>/；再跑一次 --import
python3 tools/gen_placeholder_spine.py    # hero（人物的替身：14 个动作，weapon 槽位里 sword / axe / spear 三张图，另有两套皮肤 axe / spear）/ slime（史莱姆的替身：8 个动作）

# 让编辑器重新扫描。新增了带 class_name 的脚本之后跑一次（注册新类、生成 .gd.uid），改了 data/i18n/*.csv 之后也跑一次
# （重新生成翻译资源）；无头运行不会自己扫描。新加一份翻译 CSV：先导入，再去 project.godot 的 [internationalization]
# 登记生成的 .translation（无头导入不会自己登记）
godot --headless --path . --import
```

没有 lint / format 工具，也没有 `.editorconfig`：改完代码以测试运行为准，日志里出现 `SCRIPT ERROR` 就是脚本解析或运行错误。
基线：装了 Spine 的运行库 5294 checks、没装 5093 checks，都应该 0 failures（Godot 4.7.2；串行各约 105 秒，`tools/run_tests.py` 4 个进程约 32 秒；`--affected` 只跑受影响的测试，改一个函数多半是几个到几十个）；日志末尾不该有 `SCRIPT ERROR` / `ERROR` / `WARNING`（测试失败中断时会多出几行"泄漏"的警告）。加 / 减了测试就更新这两个数。

## 架构

这一节是地图：每条只写谁管什么、不能破坏的规则；字段 / 默认值 / 校验 / 模块内部的细则以各脚本文件头的 `##` 注释为准（改了规则同步改文件头）。测试是上面「命令」里 `--only=` 的那一行，截图见 `tests/capture.gd`。

**节点层**

- `Main`（`main.gd`）只做连线：Game / Player / `BattleSpace` 汇总的信号 → 飘字（`FloatingText`）、特效、声音（都放到 `FX` 层），装界面的皮肤；F1 调试绘制、F2 换语言、F3 状态面板三个全局热键在它的 `_unhandled_input` 里。怪是动态生成的，界面不连每只怪的信号，连 `BattleSpace` 汇总的（`hit_landed` / `hit_missed` / `entity_died` / `attack_active` / `fx_released` / `trap_*` / `breakable_*`）。
- `Game` 拥有玩家、镜头、当前地点 `place`，是流程中心（`game.gd` 的文件头）：城镇 ⇄ 大地图 ⇄ 地牢（切换地点 = 渐隐 → `_swap()` → 渐显，期间 `transitioning = true` 并锁输入；大地图城镇里随时能开，地牢里要通关之后）、通关记录 `cleared`、难度和区域 / 地牢的解锁、这一趟的记录 `run`、开局读档和改动自动存、系统菜单和商店的开与关（`open_shop(id, keeper)`）。选人界面定下的名字和基础职业经 `Game.new_name` / `new_class` 带过来。
- **区域 / 地牢的解锁（任务 35）**：区域 / 地牢的 `unlock`（`level` / `cleared` / `quests`）。**地牢开没开 = 所属区域开着 + 它自己的条件也满足**，由等级 / 通关记录 / 任务记录**现算、不存**；**开了的报一声**（升级 / 通关 / 交任务之后 `_announce_unlocks`；开局读档只对快照、不报）。**大地图上锁着的照样画着、选得中**。
- **大地图的两层（世界地图 → 大陆地图，任务 47）**：`WorldMapUI.MapView`。世界地图上七个大陆各一块陆地，**地牢不画在这里**；大陆地图是 `AreaDef.map_bg` + 一条路串起地牢的图片（`DungeonDef.picture` / `map_at`）。面板里的介绍 / 说明按**最长的那一句**定高，切地牢时窗口不跳。
- **通关结算**：清空 Boss 房 = 通关 → `ClearUI` 弹结算画面（再打一次 R / 选择地下城 / 回城 B）。**通关那一下 HP / MP 回满、技能冷却重置**（`Game._on_dungeon_cleared`；只有这一下重置冷却，换房间 / 回城 / 重打都带着走）。它不锁人物、Esc 收起（排在所有窗口的最后）；只给真的打过怪的 Boss 房弹；战利品只算捡起来的怪物掉落（`GroundItem.dropped`）。
- **人物占画面高度的 40%**：人物看得见的高 `GameData.CHAR_TALL = 288`（720 的 40%），放大倍数 k = 288 / 105——街区 / 房间还是一屏、镜头不放大，**世界上所有的长度 / 速度 / 距离都乘了 k**（配置里的像素值和代码里的常量；时间 / 百分比 / 个数不变），界面不放大。**门内侧的留空和出生点离门的阶梯是按一屏的房间量的、没有按 k 放大**。程序画的占位画面还是按人物 105 高那一套坐标写的、画的时候整体乘 `GameData.PLACEHOLDER_SCALE`；**挂在东西上的图按文件的尺寸画**（2 倍的图配置里写 `"scale": 0.5`）。这一整套数由 `_test_scale_layout` 盯着；说明面板（只在开发时有）的底板是半透明的。城镇九个街区的摆设另有几条规矩，`_test_town` / `_test_town_gates` / `_test_drops_ui` 盯着。
- `Dungeon`↔`Room` 和 `PlaceMap`↔`Place` 是同构的两套（里面都有 `Arena`——地面、分格、门——和 `World`——障碍、怪物、玩家，按 Y 排序）。**地牢的一个房间占 1 ~ 9 个单元（一个单元 = 一屏，`DungeonLayout.UNIT`）、都是矩形**，每个房间有一个**锚格**（`RoomDef.anchor_cell`）。镜头在大房间里**带着死区跟着人物走**（`Dungeon.follow_target`：脚底落在 `dungeon.tscn` 的 `dead_zone` 里不动；一屏大的房间固定在正中）；测试 / 截图里要镜头跟过去用 `Dungeon.focus_on`。玩家和镜头全局唯一，进地点时被 reparent 进那个地点的 `World`。
- **门**（按锚格连，任务 62）：**门只开在锚格相邻（上下左右）的两个房间之间**，落在两边的地面上；生成的地城里一个方向最多一扇门，锚格不相邻的两个房间贴着也是墙。`Arena` 按 `door_centers`（方向 → 各扇门的世界坐标）记，只带方向的查询 = 第一扇。手摆的固定关卡里要给锚格不相邻的两个房间开门、或者一条边上开好几扇，用 `DungeonLayout.add_door`（小地图上不连线）。

**战斗**

不用 Godot 物理引擎，规则全在 `BattleSpace`；只有地形（`Obstacle`）卡脚底 `footprint`，实体之间不卡位。坐标：x 横向，y 纵深（越小越远），height 离地高度；`Arena` 不要旋转 / 缩放。`Entity` 是 Player / Monster 的基类（节点原点 = 脚底，`Visual` 按 `height` 上移，包围盒由 `BoundsProvider` 提供）。**出招中（攻击状态）包围盒不变**（`Entity._freeze_body`）。攻击是一次 `start_attack(AttackDef)`；连击里接下一段、普攻里强制接技能都用 `chain_attack`（攻击状态里 `start_attack` 不放行）。**命中在 `BattleSpace` 里结算，排在实体自己的 `_physics_process` 之后**。

- **纵轴判定（任务 64，按距离算、不看格子）**：一段判定在地上的范围是 `HitArea`，人物 / 怪物 / 可破坏物各有一个**受击圆**（圆心 = 脚底，半径 `hurt_radius`）。**够不够得着只有一处规则：`Hitbox.reaches` / `reaches_at`**——① 地上的范围和受击圆重合（碰到就算）；② 判定的高度范围和目标身体的高度范围重合（**高度各算各的脚底**）；持续区域只看地上。不写 `area` = 矩形（纵深 `combat.area.depth` 64、以脚底为中点）——默认纵深 64 + 受击圆 32 正好是"同格"的包络；格线 / `Lane` / `L几` 只留作参照。**怪物 AI 跟着它走**：人物的受击圆要在这一招的纵深范围里才算"凑齐了"，每一招按自己的范围算；近身判定是放出去那一刻就定住的静止弹幕，**出手那一刻够不着就是够不着、前冲不算**。可破坏物和陷阱走同一个规矩。
- **命中 / 回避**：判定框碰到目标之后掷命中率（`Entity.hit_chance`，夹在 0 ~ 100）；**一个判定框对一个目标只掷一次**，直接调 `take_hit` 不掷骰。Miss：不掉血、不顿帧、不发 `hit_taken` / `hit_landed`（特殊能力条不涨），发 `hit_missed`、飘 `Miss`。等级压制只算人物打等级比自己高的怪。
- **暴击**：打中了再掷攻方的暴击率（`Entity.crit_chance`；先扣目标的暴击抗性），物理 / 魔法都会暴击。**暴击的乘数是伤害的最后一步**：`Entity.damage_taken` 的顺序是 攻击力 → 防御（无视防御的那一段不乘，任务 84）→ 属强 → 背击 / 浮空（任务 78）→ 伤害减免（任务 79）→ 暴击，一步一个数、暴击之后不再乘任何东西（护盾是减法）。持续伤害的一跳 / 陷阱 / 可破坏物不暴击（写了 `dot_crit` 的持续伤害例外）。
- **伤害减免（任务 79）/ 无视防御的攻击（任务 84）**：属性键 `dmg_reduce`（倍率只有一处：`Entity.taken_scale`，上限 `combat.damage_reduction.max`；管打中的一下、陷阱、持续伤害三处）、`ignore_atk` / `ignore_matk`（防御那一步 = `(raw − free) × 200 / (200 + 防御) + free`，free = 出自无视防御那一段的伤害；武器强化的加成加的就是它）。召唤物不照抄人物的减免，照抄无视防御的攻击。
- **霸体**：`Entity.has_super_armor()`——怪物表的 `armor`、招上的 `armor`、人物身上带 `armor` 的增益、读条期间的 `cast_armor`、物理护盾。霸体时挨打照样掉血、照发 `hit_taken`，但不顿帧、不硬直、不击退 / 击飞，手里的攻击不作废；控制类的异常状态也不上。
- **护盾（任务 48 / 54 / 80 / 81）**：物理 / 魔法两种，挂在 `Entity.shields`。上限按盾值（`amount`：吸收对得上的伤害，溢出的部分才掉 HP）或者按次数（`hits`：挡 N 下，一下整个挡下），可以分几层（`layers`：外层先用、下一层从满的开始、最后一层碎了护盾才没）。**物理护盾 = 霸体**；**魔法护盾**：魔法那一下没有受击反应、它带的减益和控制类异常上不了、魔法的持续伤害不掉血。**把最后一层打碎的那一下整个算盾挡着的**；伤害是 0 的一下不扣盾值；陷阱算物理伤害；持续伤害不走吸收；护盾不做百分比减伤。来源都是口子（`CharacterDB.parse_shields` → `Entity.gain_shield_spec`）：增益技能 / 增益药水 / 常驻来源 / 怪物招的增益段 / 怪物表；**不存盘**。界面只读 `Entity.statuses()`。
  - **常驻来源的护盾（装备 / 被动 / 特性的 `shield`，任务 81）**：规则在 `Player._kept_shields`——每个来源一份记号，重算能力之后对一遍；**同一个来源的盾是同一面盾**（脱了再穿不白补，被吃过的按剩下的挂回去）；**碎了的不回来**（要升一级 / 换一个来源才再来）；对象里能多写 `time` / `cooldown` / `"on": "hit"`。
- **倒地 / 起身**：判定段的 `down` 是倒地时间（没写但击飞的落地之后按默认 0.8 秒倒地）。`DOWN` → `GET_UP`（时间 = 起身动画的长度）→ 站立；**起身期间无敌**（`is_invincible()`：`BattleSpace` 跳过它）。倒地的目标照样能打；倒地期间包围盒的高度不缩。受击硬直 / 倒地 / 起身都算动不了手（`Entity.is_disabled()`）。
- **减益**：判定段上的 `debuff`（`name` / `time` / `stats`），打中了才上；`Entity.apply_debuff`：同名的**不叠加**（时间取长的、属性换成新的）；并进 `_refresh_stats`。持续伤害 / 眩晕 / 冰冻 / 束缚是另一套「异常状态」。
- **属性强化 / 抗性（任务 25；多属性 / 属性攻击是任务 82）**：火 / 冰 / 光 / 暗四种。技能 / 怪物的一招的 `element`（一种或几种的数组）每一段都带着；**属性攻击**：装备 / 被动 / 增益 / 特性的 `attack_element` 是来源，`Hitbox.elements()` = 这一段的 ∪ 出招的人的（普攻和没写属性的技能因此吃属强；怪物 / 召唤物没有来源）。伤害在减完防御之后、乘暴击之前 `×（1 +（攻方属强 − 目标属抗）/ 220）`；**带几种的按差值最高的那一种算**（一样高火优先）；无属性的不乘。
- **属性自带的附加效果（任务 66 / 77）**：`character.json` 的 `combat.element.effects`——火有几率灼烧（打灼烧中的目标加暴击率）、冰有几率霜冻、光有几率眩晕、暗有几率无视魔法护盾。**人物这一边打出去的带属性攻击都自带；怪物 / 小弟的招写了 `element_effects` 的才自带**。
- **异常状态（任务 25 / 66 / 83，`ailment_def.gd` / `ailment_db.gd` 的文件头）**：行为一共十一种（`AilmentDef.Type`）：持续伤害 `dot`、`stun` / `freeze` / `sleep` / `petrify`（动不了）、`confuse`（混乱：人物方向键颠倒、怪物站着不出招）、`root`（束缚：走不了、打得动）、`slow` / `blind` / `curse` / `armor_break`（减属性 / 减防御）。判定段写 `ailment`：`{"kind", "chance", "time", "damage", "level"}`。
  - **发动**：打中了才掷几率（`Entity.try_ailment`，看抗性和等级；霸体 / 浮空的目标控制不上）。**挂上去**（`Entity.apply_ailment`，直接调它不掷骰）：一种一项、每项几**层**——不写 `stack` 的不叠加，写了的叠层；控制类的同时只挂一种，上上去的那一下目标手里的攻击作废（混乱例外：**不作废手里的招**）。
  - **持续伤害**：每一跳的伤害**上的时候算好、之后不变**（`AilmentDB.tick_damage`）。一跳**不算打中**（发 `ailment_ticked`，不是 `hit_taken` / `hit_landed`），把怪打死了算施放者的 kill。写了 `thaw` 的和冰冻碰上一次性结算、两种同时消失。
  - **几条不能破坏的**：**不加新的 `Entity.State`**，控制是挂在身上的一层；睡眠挨了一下攻击就醒；破甲按百分比降防御（`Entity.guard_against`）；减属性的几种上了 / 没了要重算能力；被挑飞 / 击倒解掉控制、`cure_ailments` 解异常、免疫着的哪种都上不了；死了 / 重生 / 读档清掉。界面只读 `Entity.statuses()`。

**画面**：`Entity` 不直接认识画面，只跟一个「动画」对象打交道（`Entity.anim`，`entity_anim.gd` 的 `EntityAnim`；三份实现 `SpriteAnim` / `SpineAnim` / `PictureAnim`）。碰撞和规则不依赖画面是怎么画的：包围盒走 `BoundsProvider`，判定框 / 受击框按配置里的尺寸算、不跟着图走。

- **画面：精灵图 / Spine（任务 53，`spine_anim.gd` / `art.gd` 的文件头）**：`monsters.json` 的一行 / `classes.json` 的一档职业写 `spine`；写了的怪**不用做场景**（`MonsterDB.spawn` 建光杆节点，`Entity._make_anim`）。**更新是手动的**（`update_mode = Manual`），`Entity` 每个物理帧 `step` 一次——顿帧 / 冰冻不推，攻速 / 施放速度多推一点；朝向是节点的 `scale.x` 取负；**缩放 / 翻转用节点的**，别用骨架自己的 `SpineSkeleton.set_scale_x / y`（节点怎么缩放对动画数据没有影响）。包围盒：`SpineBoundsProvider` 取 `get_bounds()`，写了 `bounds` 的一直用那一块。武器的外观是 `items.json` 里装备的 `spine`（`slot` + `attachment` / `skin`，`Player._sync_spine_look`）。代码里不出现 `SpineSprite` 这些类型名（没装运行库时脚本也要解析得过）。
- **一张图当怪物的画面（任务 65 / 76，`picture_anim.gd` 的文件头）**：`monsters.json` 的一行写 `picture`——一张透明底的图当这只怪的画面，**不用做场景、不用切序列帧、也不用做骨架**，动作都是程序动出来的；**和 `spine` 都写了只用 spine**。包围盒取**图里非透明的那一块**，**悬空的怪受击框悬在半空**；`down` / `dead` 和被挑飞翻滚的时候掉到地上，**倒地的受击框从地面一直盖到悬空时的上沿**。规则不看画面：不走的怪写 `ai.walk`，别按 `picture.motion` 自动算。
- **移动速度（任务 61）**：基础移速在 `character.json` 的 `move_speed`，装备 / 被动 / 增益 / 减益的百分比和渴战 / 虚弱的倍率叠在这上面（`Player._refresh_stats`）；怪物的在 `monsters.json`；冲刺 = 移速 × `basic.dash.speed`。跳跃、前冲 / 击退 / 飞行物的速度不和移速挂钩。

**人物的输入和技能（规则在 `player.gd`，数据在 `skills.json`——`skill_db.gd`；两个文件头各两万多字）**

- **普通攻击连击 / 指令（搓招）**：地面普攻是一串段（`basic.ground`）。攻击中再按攻击键是缓冲，当前段到了 `cancel_from` 就接下一段；一段播完后 `combo_hold` 秒之内再按还能接着连；被打中、放技能、空中攻击 / 跑攻之后连击归零。指令只对学了 / 配了指令的技能生效，几条都对得上取最长的；指令没放出来时按键退回原本的功能；`→→+attack` 这种是跑攻，配了报错。
- **搓招是一串步骤（任务 66）**：`command` = 用 `+` 隔开的步骤，每一步是 1 ~ 4 个箭头（`← ↑ → ↓`）或者一个键（`attack` / `jump` / `heavy_attack` / `skill_1` ~ `skill_6`），最后一步必须是键，整条最多 6 步；`Player._presses` 是统一的输入历史（超过 `commands.window` 秒的扔掉）。同一条指令不能配给两个技能；用指令放的技能回一点 MP（`commands.refund`，技能栏的不回）；设置里能把指令输入关掉。按下的键同时是几条指令的开头时**等一步**（`Player._pending`，最多等 `commands.window` 秒）：接上了更长的放长的，等不到再放短的那条——只有长出来的那一步是重击键 `heavy_attack` 这种"自己没有别的功能的键"才等。
- **强制取消**：强制是技能树里单独的一种技能（`type: "force"`，`skill` 指向被强制的主动技能），学了之后那个技能能取消普攻：放得出来就**缓冲**，到了这一段的 `cancel_from` 同一帧换成技能（`chain_attack`）；放不出来的不缓冲。技能自己写了 `"cancel": true` 的不用学强制就能取消。
- **后摇取消（任务 68）**：取消点就是 `AttackDef.cancel_from`——主动技能不写 = **最后一段判定结束的时候**（增益技能不写 = 不能取消）。规则在 `Player._tick_recovery`：这次攻击开始之后按过方向键 + 过了取消点 + 现在还按着方向 → 作废剩下的动作；接下一段 / 强制接技能优先是先后顺序，不是另写的规则；**连击不归零**；刚双击了现在按着的那个方向就直接起跑。开关是 `skills.json` 的 `basic.recovery_cancel`。
- **读条 / 施法条（任务 70）**：招上写了 `cast_time` 的先站着读条、读完动作才开始（规则在 `Entity` 的 `_tick_cast`）。**打断**只有两处——控制类的异常状态和有受击反应的一下，都先 `_break_cast()` 再 `cancel_attack()`；**霸体的不断**（读条期间听 `cast_armor`）。人物照旧扣 MP / 开始冷却再读条，被打断了不退（和 DNF 一样）。界面 `HUD.CastBar`（人物 / 精英 / Boss 的读条；普通怪的只有姿势）。
- **冲刺 / 跑攻**：数据在 `basic.dash`（不写 = 人物不会冲刺）。地面上双击并按住 ← / → 就冲刺——**不新增实体的状态**，只是横向速度 = 移速 × `dash.speed`、纵深不能改；出手 / 被打中 / 锁输入都结束冲刺。冲刺中按攻击键是跑攻（不看指令），能强制接技能，它里面按的攻击键接连击的第一段。
- **攻击速度 / 施放速度**：普攻和没写 `speed` 的技能跟**攻击速度**，写了 `"speed": "cast"` 的跟**施放速度**——动作的时长、判定的起止、取消点都除以速度；冷却 / 硬直 / 击退不受影响。怪物也有攻速（`Monster.attack_speed`）。
- **范围的分档（任务 66）/ 空中技能**：`skills.json` 的 `ranges`（攻击技能写 `"range": 档的 id`，**读配置的时候拿判定段量出来的最远距离核对**）；`air`：不写 = 只能在地面上放，`hover` / `land` / `cast` / `only`。
- **技能放出去的东西（DNF 的飞行道具 / 阵 / 召唤兽，`hazard.gd` 的文件头）**：技能判定段的 `kind`——不写是近身判定（`melee`），`shot` 飞行物 / `field` 持续区域 / `summon` 召唤物，到了时刻（`from`）由 `Entity._release` 放出去。**判定框只存在于放出去的东西身上（`Hazard`，登记在 `BattleSpace.hazards`），实体自己身上没有判定框**；**攻击者还是施放者**；放出它的实体离开场景树时它们跟着没了。近身判定 `Strike` 是**静止的弹幕**：在施放者**当时**的脚底位置放出来、之后**不跟着人走**（前冲不算），打中了让施放者顿帧。飞行物 / 持续区域每个目标只结算一次、不让人物顿帧；持续区域开出来先结算一次、之后每隔 `interval` 秒一下，只看地上。判定段可以写自己的画面 `visual`（`Hazard.mount_visual`；根节点带 `SkillFx` 的场景在宿主没了之后留在原地自己收尾）。
- **召唤物 / 小弟**（共用基类 `Summoned` → `Monster`，`summon.gd` / `underling.gd` 的文件头）：召唤物 `Summon` 是怪物表里 `ally: true` 的那一种，站在人物这边，**照抄召出来那一下的人物的攻击力 / 暴击 / 命中 / 等级**，打中 / 打死**不涨人物的特殊能力条**，换房间跟着人物过去（`Player._gather_summons`）。小弟 `Underling`（任务 72）是 `underling: true` 的那一种，由别的怪的招里 `kind: summon` 的判定段召出来、站在怪物这边，记进主人所在房间的 `Room.monsters`（**算清房、门要等它也没了才开**）；到时间淡出不算死（`Summoned.expire`）；主人死了默认跟着消失（招里写 `stay` 的留下来）。只有召小弟 / 增益段的招不打人——不写 `range` = 不限距离（`Monster._blow_of`）。

**怪物（规则在 `monster.gd`，数据在 `monsters.json`——`monster_db.gd`；两个文件头各一万五六千字）**

- **怪物的招**（任务 23）：普攻和技能是同一种数据——一招 = 动作 + 若干判定段（写法同 `skills.json` 的 `hits`），技能多了 `cooldown` / `range` / `weight` / `name` / `trigger` / `level`。出招在 `Monster._pick_move`：在"冷却好了、距离合适、够得着人物、触发条件满足、放了有效果"的招里**按权重抽**一个。魔法型（`magic`）的一招按魔法攻击力算；地牢按等级 / 难度加强时每一段伤害都乘（`Monster.scale_damage`）。
- **怪物技能的触发条件 / 增益段 / 等级（任务 73）**：`trigger`（`hp_below` / `ally_hp_below` / `foe_airborne` / `foe_down` / `on_hit` / `foe_cast` / `chance` / `priority`，几条要同时满足；写了 `priority` 的条件一到马上出、带几率的那一掷只掷一次）；增益段 `kind: "buff"`（`Monster._support`：给自己或周围椭圆里的同队回血 / 上 `buff`，怪物不白放）；招上写 `level`、数值写成 `[1 级的值, 每级加多少]` 的进了地牢按招的等级算（`AttackDef.apply_level`）。
- **怪物的走位 / 站位（任务 74 / 76）**：追同一个目标的怪一只一个站位，不叠在一起（第一个到的贴着目标的行打，后面的占左右两侧偏掉的站位，开了包抄 `ai.flank` 去人少的一侧；`_toward_post` / `_claim_post` / `_closing`）；站在排上没有一招够得着而出得了手才凑过去，出完手回站位。**远程怪**被逼得太近**斜着退**（横向 + 纵深一起让）。`ai` 块：怪物表**顶层**的 `posts` / `flank` / `row_gap` / `rows` / `dodge`，每只怪自己的只有 `posts` / `flank` / `walk`。**不走的怪**：自己 `ai` 块里写 `"walk": false`（没有顶层的默认值）；别拿 `move_speed: 0` 当不走。

**地牢的内容（`dungeon_layout.gd` 的 `DungeonLayout`、`room.gd` 的 `Room`，数据在 `world.json`）**

- **`DungeonLayout`**（纯数据）：单元网格上的一组矩形房间（`RoomDef`：id / `size` 几个单元 / `kind` / `anchor` 锚格）和它们之间的门。`generate(房间数, 网格, 种子, 精英房数, 奇遇房数)` = 先铺路（起点房 → 留给 Boss 房的位置）、再长房间（1 x 1 ~ 3 x 3 的矩形，要包着锚格、不压别的房间），预算超了退回 `_grow_free`（`fell_back`）。测试 / 截图手摆的布局用 `DungeonLayout.from_cells`（城镇的街区也是它）/ `from_rooms`（大房间要通向谁，在 `RoomDef` 的第四个参数里写它的**锚格**）。
- **`Room`**：房间的内容按配置现刷，自己不认识任何具体的怪物。**刷几只按怪物值算**：房间的怪物值 = `monster_budget`（100）× 单元数，从允许的怪里按 `weight` 一只一只取、扣掉它的 `cost`，每种到了 `max` 就不再出——房间越大怪越多。精英房 = 固定几只精英（`elite_count`）+ 小怪；Boss 房 = Boss + `boss_minions`；奇遇房不刷怪、门不上锁。刷出来的怪在这里定下身份 `Monster.rank`。
- **房间里怪怎么站（任务 24）**：出生点按离门 / 怪物之间的距离阶梯挑，始终不压障碍——**距离的阶梯没有按 k 放大**。两个单元以上的房间按单元分堆（`Room._make_packs`），远程怪站在后半边。**摆放的顺序**（`Room._populate`）：门内侧的留空 → 堆 → 障碍 → 怪的落点 → 可破坏物 / 陷阱；堆的四周并进"不准放障碍"的区域。障碍的数量按地面的面积算；门内侧的留空按房间的大小放大。F1 画出怪堆和留空。
- **可破坏物（任务 29）/ 奇遇房的事件（任务 41）**：都不是怪物——不计入清房、不被击退、不吃状态（事件房一进来就算清空过的）。数据在 `data/breakables.json` / `data/events.json`，生成走 `BreakableDB.spawn(id)` / `EventDB.spawn(id, state)`，不要直接实例化。可破坏物**只有人物这一边打得碎**，不掷命中、不暴击，只数挨几下（`hits`），碎了按 `drop_table` 掉东西。事件四种（`EventDef.Kind`）：宝箱 = 可破坏物表里的一种，商人 = 按 X 开商店（`ShopUI`），治疗 / 赌一把的规则只在 `RoomEvent.use(player)` 一处；状态记在 `Dungeon._event_states`（不进存档），抽到哪一件由房间自己的内容种子定。**按 X 只做一件事**（`Player.try_pick_up`）：捡东西 → 和 NPC 说话 → 用事件。

**资源接入（和 DNF 一样画面 / 声音都是数据，任务 44）**：背景图、摆设 / 门 / 障碍 / 可破坏物 / 陷阱的画面、特效、背景音乐 / 音效 / 配音、掉落图 / 图标、界面皮肤、数字字库都在配置里写路径——代码里没有一张图、一段声音的路径。**没配的一律退回程序画的 / 不出声，游戏照跑**；写坏了读配置时报进那个 DB 的 `errors`、这一段当没写。优先级到处一样：**自己配了的 > 通用表里同名的 > 程序画的占位**。写法见 `Art` / `ArtFx` / `FxDB` / `ObstacleDB` / `TrapDB` / `AudioDB` / `VoiceDB` / `SkinDB` 的文件头。

- **一段画面（visual，`Art`，`art.gd` 的文件头）**：一个路径 = 一张图，或者一个对象——`image` + `region` / `sheet` + `frame` + `fps` + `loop`（序列帧）/ `spine` + `anim` + `atlas` / `scene`；都能再写 `offset` / `scale` / `flip` / `tint` / `alpha` / `z` / `anchor`（`bottom` 立在地上 / `center` 特效）。**挂着的画面按文件的尺寸画，没人替它缩**——立在地上的小物件出的是 2 倍的图，配置里要写 `"scale": 0.5`。挂在东西上的画面是 `ArtNode`（几个状态、用到才建；摆设 / 障碍 / 可破坏物 / 陷阱 / 门用它），放一次就没了的特效是 `ArtFx`（挂在 FX 层）；特效表 `FxDB`（`data/fx.json`：`swing` / `cast` / `hit` / `crit` / `miss` / `die` / `level_up` / `break` / `trap_fire`）。谁在什么时候放什么在 `main.gd` 的文件头。
- **女巫师技能的特效场景 `SkillFx` + `FxLayer`（任务 113）**：`assets/fx/sorceress/` 下 7 个场景，根节点都是 `SkillFx`（只管时间和收尾），画面是 `FxLayer`（贴 `painted/` 的图）+ 着色器 + `CPUParticles2D`。**时间全是 `t` / `k` / `since_beat` 的函数、不用随机数**（`--fixed-fps 60` 下截图两遍逐字节一样）。两种：**一次性的**播完藏起来、不释放自己（宿主靠 `ArtNode.is_showing()` 判断）；**一直播的**宿主 `release` 之后才收。用法同任务 66：判定段的 `visual` 或者技能的 `fx.cast` / `fx.hit`（走 `ArtFx`，只能用一次性的那种）。**场景是脚本生成的**（`tools/gen_fx_scenes.py`：改样子改脚本再生成，别手改 `.tscn`）；参数的意思见 `skill_fx.gd` / `fx_layer.gd` 的文件头。
- **背景图（`bg`）**：城镇写在街区，地牢写在地牢上、能按房间挑（`Art.parse_room_choice`：一个值 / `[值, …]` 随机抽一个 / `{"boss": 值, "1x1": 值, "default": 值}` 按房间的类型或大小挑；每个房间挑哪个由它自己的内容种子定，再进来还是它）。一张图 + `fit` + `parts`（换掉了 `sky` / `ground` / `front` 里的哪几块）+ `lanes`；`Arena._draw` 把它铺在场地整屏的最底下，门 / 墙脚线 / 分隔线照旧画在上面。
- **摆设 / 门 / 障碍的画面**：城镇里任何一种摆设都能写 `visual`（占地 / 挡不挡路 / 能不能说话不变；名字 / X 键帽 / 任务记号画在画面上面）；`"kind": "prop"` 是只有画面的摆设。门：城镇的 `portal` 给所有的门配一张，区域自己的 `portal` 盖过它；程序画的拱门里门洞的光 / 门牌的边是**通向的那个大陆的颜色**（`Portal.light_color`）；**门牌躲开左上角的说明面板**（`Portal.sign_rect`）。**障碍物表 `ObstacleDB`**（`data/obstacles.json`）：`id` / `size`（脚底占地，宽 <= 700、纵深 <= 128——一定留得出绕行的路）/ `visual`；地牢的配置写 `obstacles`（`[{id, weight}]`）。
- **陷阱（和 DNF 的地刺一样，`Trap` / `TrapDB`，`data/traps.json`）**：**到了时候（`periodic`）/ 被人物踩上去（`pressure`）弹出来**，伤了站在它范围里的人物这一边的实体。**只伤人物这一边**（受击圆碰到 `size` 那一块地面就算）、**不计入清房、不挡路**（怪不踩陷阱）。`Entity.take_trap_hit`——不掷命中、不暴击，按物理防御减免，先过物理护盾，霸体的只掉血；**不算"打中"**（没有 `hit_taken` / `hit_landed`，特殊能力条不涨）。计时由 `BattleSpace._tick_traps` 驱动。
- **背景音乐 / 音效 / 配音（autoload `Sound`，`scripts/sound.gd`；表在 `AudioDB` / `VoiceDB`）**：`Sound.play_music` / `Sound.play(事件名, 位置)` / `Sound.voice(台词 id, 职业)`；用自己的随机数，不动全局的种子。默认的背景音乐和按事件名的音效在 `audio.json`，别的表里自己写了 `sound` 的盖过同名的默认；配乐谁放：选人界面 `bgm.title`，城镇 / 地牢 = 自己配的，没有用 `bgm.town` / `bgm.dungeon`（`Game._update_music`）。**三条总线** `bgm` / `sfx` / `voice`。**退出之前先把声音停掉**（`Sound.quit`），不然退出时会报泄漏——`Game.quit_game` / 选人界面 / 测试 / 截图脚本的收尾都走它。
- 道具的掉落图 / 图标（`drop` / `icon_crop`）、界面皮肤（`SkinDB`：`font` / `cursor` / `panel` / `button` / `bars` / `title_bg`，`UiKit.install_skin`）都是配置，都可以不写。

**界面（都是占位的画法：`UiKit` 的面板 / 按钮 / 提示框，每个界面一个 `CanvasLayer`；规则和数据在 `Player` / `Inventory` / `SkillBook` / `RunLog` / `QuestLog` / `TraitBook`，界面只读；`hud.gd` 的文件头）**

- **底部一排**：物品快捷栏（`ItemUI`）| 生命值条 / 法力值条 / 特殊能力条（`HUD.VitalsBar`）| 技能栏（`SkillUI`），整体居中，贴在经验条（`CharacterUI`）上面；横向位置由 `UiKit.bottom_row()` 算。左上角的说明面板只在开发时有，它的每一行都是带 `%s` 的模板，**键帽都从输入映射读**（`SkillDB.action_key(动作)` / `slot_key(i)`）；改了按键 / 开关 / 语言 → `I18n.refresh_texts()`，同一套。
- **连击数（任务 56 / 59，和 DNF 右上角的 hit 计数一样）**：数在 `BattleSpace.combo`（`combo_counter.gd` 的 `ComboCounter`）。**什么算一下**：人物这一边打中了一下（召唤物 / 飞行物 / 持续区域的每个节拍 / 多段的每一段都算）；Miss、持续伤害的一跳、陷阱、可破坏物、怪打人物都不算。**归零**：最后一下之后 `combat.combo.timeout` 秒不再打中就归零（撞在同一帧上是打中优先）；**换地点归零**（换房间不归零）。和普攻连击的"段"是两回事。界面 `HUD.ComboReadout`（每多打中一下弹一下）。
- **数字字库（任务 59）**：伤害数字和连击数的最后是 0 ~ 9 的图片拼出来的——数据在 `data/digits.json`（`digit_db.gd` 的 `DigitDB`），四套 `physical`（红）/ `magic`（橙）/ `shield`（白）/ `combo`；`FloatingText.spawn_number` 先试 `DigitDB.draw`，**没配 / 图读不出来 / 字里有别的字符一律退回字体画**。哪些是图：伤害数字和连击数的数字、单位；哪些还是字：持续伤害每一跳的小数字、`±N HP` 这类、`Miss`、`CRITICAL`、`L几`。
- **怪物头顶的信息 / 大血条**：每只怪物进场景树时挂一个 `MonsterTag`（「Lv.等级 + 名字」+ 生命条；普通怪被打中之后显示 5 秒，精英和 Boss 一直显示）；HUD 的大血条（`HUD.BigBar`）一次只跟一只（有活着的 Boss 就跟 Boss，否则跟最近打中的精英）。
- **城镇小地图（任务 27）/ 地城小地图（任务 62）**：右上角，城镇里是 `HUD._town_panel`（`TownMap`）、地牢里是状态面板里的 `Minimap`，互斥。城镇小地图：**连线 = 走得通**（`MapDef.can_walk`：两边的场地上都有对着的出口），**街区里有什么**只列有用途的（`TownMap.entries(place)` 是唯一出处），没有战争迷雾。地城小地图：**一个房间一个方块**，摆在每个房间的**锚格**上；走过的白、相通没去过的暗、更远的不画；**Boss 房红**、精英房橙、奇遇房紫（走进了才亮）。

**界面窗口：拖动 / 记住 / 提到最前 / 面板让位（和 DNF 一样，任务 32）**：技能 / 人物属性 / 物品栏 / 任务手册 / 特性 / 商店 / 结算画面七个窗口各挂着一个 `UiWindow`（`scripts/ui_window.gd`：`UiWindow.attach(self, _window, 标题那一行, 名字)`）；大地图不挂（它压暗全屏、排在输入链的最前面）。

- **位置就是 Control 自己的锚点 + 偏移**，不另造格式；默认摆法 = 界面建窗口时写的那一套（`UiWindow._home`）。**拖动**：标题那一行是把子，挪过 `DRAG_MIN`（4 px）才算拖，始终留在屏幕里；**松开时贴到最近的屏幕角**，之后窗口内容变长朝着离开那个角的方向长。**记住**：`settings.cfg` 的 `[windows]` 一段（`UiWindow.save_path`；测试 / 截图脚本换成自己的文件），拖完就写盘，写坏的当没写；**右键点标题 = 回默认摆法**。按安装记，不按角色记。
- **图层**：物品栏 2 / 商店 3 / 横幅 5 / 提示框 10（技能的重置确认框 12）/ 系统菜单 15 / 大地图 20 / 黑屏过渡 100；技能 / 人物 / 任务 / 特性是 1。**提到最前**换的是 `CanvasLayer.layer`：提上去的那个在 `UiWindow.TOP_LAYER`（4），上一个被提的回到自己原来的图层；提的时机 = **窗口显示出来的时候**和**鼠标按在开着的窗口上的时候**；关着的窗口不算。**钉在最前面**（`UiWindow.pin`）：界面在自己那一层里放了必须盖住所有窗口的东西时把自己钉上（物品栏界面手里拿着物品或丢弃确认框开着、商店界面的确认框开着）；钉着的界面在 TOP_LAYER，别的窗口提不上去。**Esc 的次序跟着场景树的先后，和图层无关**：大地图 → 商店 → 物品栏 → 技能 → 人物 → 特性 → 任务 → 结算画面 → `Game`（系统菜单）。
- **面板让位**（`HUD._yield_to_windows`，每帧）：左上角的说明面板、它下面的任务追踪栏、右上角的状态面板 / 城镇小地图面板、连击数，**被开着的窗口压到哪一行，那一行就先收起来**（开着的窗口的矩形问 `UiWindow.open_rects()`；任务窗口的说话面板不是窗口、也压得面板让位：`UiWindow.watch_panel`），一行都不剩的时候整块面板连底板收起来。这几块面板显不显示 = 按地点该不该显示 + 有没有被压掉的行，每帧在这里定，**外面不能直接改它们的 `visible`**（截图脚本要整块收起来用 `HUD.set_panels_hidden`）。
- 横幅（`HUD.queue_banner` 排队，自己一层 = 5）夹在左上角的说明面板和结算画面之间，开着的窗口压不住它。默认摆法：技能窗口 348 × 339、上沿 277（树只露 4 行，`SkillUI.reveal(id)` 把一个技能滚进视口），人物属性窗口 248 × 540、顶在 76（**窗口放不下再高的了**，见「当前阶段」），物品栏窗口顶在 294。提示框（`UiKit.place_tooltip`，物品栏 / 技能 / 商店共用）在鼠标右下，**下面放不放得下按窗口带的底边算**，放不下翻到鼠标上面——不去压底部那一排。

**系统菜单 / 选项窗口（和 DNF 一样按 Esc，任务 33）**：`SystemUI`（`scripts/system_ui.gd`，layer 15，节点在 `main.tscn` 里排在最后）只显示、发请求，开 / 关由 `Game` 说了算。

- **谁开**：Esc 在输入链上走到 `Game` 都没人要（别的窗口开着的话照旧先一个一个关）→ `Game.open_system_menu()`（只看人物没被锁着输入）→ 人物锁输入、发 `system_menu_requested`。开着的时候 `SystemUI` 排在输入链的最前面：Esc 逐级退回（确认框 → 设置窗口 → 系统菜单 → 回到游戏），别的按键都截住，只有换语言的键照旧放过去；**模态**：铺满屏幕的一层压暗并挡住鼠标；别的窗口不关，开在它后面。
- **系统菜单**（屏幕正中）：Options / Character Select / Quit Game，鼠标点（没有键盘导航）。Character Select / Quit Game 先弹确认框，确认了 `Game.return_to_title()` / `Game.quit_game()`——**都先把没写的存盘**。测试里 `Game.leaves = false`：只发 `returning_to_title` / `quitting`，不真的换场景 / 退出。
- **选项窗口**（屏幕正中的对话框，不挂 `UiWindow`：不可拖、不记位置）：页签 `Game`（语言、三个开关——`Skill command input` / `Confirm selling rare or better` / `Status panel`——三条音量）/ `Keys`（`Settings.ACTIONS` 排成 3 列，每个动作两格键位；点一格 = 等着按键，按下的键交给 `Settings.bind`；右键一格 = 清掉）+ `Reset to defaults`。换语言 / 改设置时这一页的名字也重写（`_option_labels`——不能只在建场景的时候翻一遍）。

**职业 / 成长（数据在 `classes.json` / `character.json` / `traits.json`，规则在 `Player` 和几本"书"；`character_db.gd` / `job_db.gd` 的文件头）**

- **特殊能力条**（DNF 的职业专属能量）：**职业的东西**——写在职业表每一档职业的 `special` 上（`CharacterDB.parse_special`；`JobDB.special(class_id)` 取职业链上最近的一档），哪一档都没写 = 这个职业没有特殊能力；人物表里不再写 `special`。规则在 `Player`：打中 / 打死 / 被打中 / 放技能 / 每秒按配置涨，一段时间没涨就衰减；技能的 `special` 消耗不够时放不出来（发 `skill_failed`，MP 和冷却都不动）。
  - **档位 / 过热（任务 49）/ 战意 / 渴战 / 虚弱（任务 51）**：都写在 `special` 里，只对写了的职业生效。**条到了上限就过热 / 进渴战**（怎么到的都算）：过热——温度停在满的、**什么技能都放不出来**、**普通攻击强化**，时间走完退到 `cool_to`；渴战——伤害 / 攻速 / 移速大涨（**施放速度不变**）、**吸血**，技能照常放得出来，完了进虚弱；两者不能都写。**倍率乘在打中那一刻**（`Entity.damage_scale`，持续伤害的每一跳、召唤物不吃）；战意只有普通攻击打中才涨（`gain.basic`）。
  - **魔法纹章（任务 50，女巫师）**：写在职业表的 `sigils` 里（`JobDB.sigils`）。**放出带属性的技能（放成功了）就得一枚这种属性的纹章**（技能自己的每种属性一枚，属性攻击带来的不得）；**MP 消耗按出手那一刻身上的纹章数加价**（`Player.mp_cost`）；**强力法术**（`"burst": true`）不够 `burst_min` 枚不放，放成了把纹章全部拿走、发 `sigils_burst(def, mix)`（组合效果另行设计，到时候接这个信号）。不进存档。
- **职业 / 转职 / 觉醒（和 DNF 一样，任务 39）**：数据在 `data/classes.json`（`JobDB` / `JobDef`，格式见 `job_db.gd` 的文件头）：角色栏 `slots`、名字的规矩和一档一档的职业（`from` 上一档 / `level` / `awaken` / `stats` 属性成长——按**人物等级**算、不看几级转的职 / `special` / `sigils`，没写沿用上一档的）；`JobDB.line(id)` 是职业链，`JobDB.owns` 问东西在不在这个人的职业链上。
  - **转职 / 觉醒只走任务**：任务的 `advance` 是交了它转成哪一档职业（`QuestLog.complete` → `Player.advance_to`）；**只有现在的职业转得到它的人才接得了**（`can_accept` / `accept` / `available_at` / `available_list` 多一个 `class_id` 参数，排在最后看——转过了职的人物不传就按第一个基础职业算）。转成了发 `class_changed`：`HUD` 重做特殊能力条、`SkillUI` 重建技能树。这种任务不能是主线。
  - **技能按职业开**（`skills.json` 的 `class` / `granted`）：写了 `class` 的只有职业链上有那一档的人物看得到、学得了；**天生具备**（`granted: true`）进到那一档职业的时候 `SkillBook.set_class` 学到 1 级（一定发 `changed`），第 1 级花不了 SP、也退不掉。同一个格子可以给两条转职路线各一个技能；要消耗职业专属资源的技能只对有那种资源的职业开（`SkillDef.open_to`）。
  - **技能的指令锁**（`SkillBook.locked`）：技能窗口里右键树里已学、配了指令的技能 = 锁 / 解锁它的指令；锁了之后搓招放不出它，技能栏的键照常；存盘。
- **特性（和 DNF 的个性技能 / 特性技能是同一套，任务 39）**：数据在 `data/traits.json`（`TraitDB`，格式见 `trait_db.gd` 的文件头）：一项特性花 QP（任务 / 成就给的）或 TP（升级给的，按等级现算），效果是属性加成 / 强化一个技能 / 护盾 / 属性攻击。规则在 `TraitBook` / `Player.learn_trait`（一级一级地学），界面是 `TraitUI`（任务手册标题旁的 **Traits** 开 / 关）。重置只能全部退回 0 级、花金币。
- **自然回复（任务 36）**：`每秒回复量 = CharacterDB.regen(键, 等级) ×（1 + 体力 / 精神 ÷ 除数）×（1 + 回复量的加成 / 100）`（加成是属性键 `hp_regen` / `mp_regen`），规则在 `Player._tick_regen`（死了不回、回到上限为止）。**回满**（`Player.restore()`）只在升级、通关、复活、读档；换地点带着当前的走。
- **消耗品的效果（任务 38）**：效果都写在 `items.json` 那个道具的 `effect` 里，**规则只在 `Player.use_consumable` 一处**。**被控制着照样能用**（快捷栏的数字键不看人物的状态）；**没效果不消耗**（先一样一样看做不做得成，一样都没成就什么都不改、不进冷却；做成了才扣一个、进冷却、发 `item_used`）；增益药水的 `buff` 和技能的增益同一本账（同一种再喝：身上的时间比这一瓶短才刷新）；增幅书是进入"选一件装备"（`ItemUI._targeting`）。

**冷却缩减 / 冷却恢复速度 / 重置冷却（任务 67）**：`cdr` / `cd_recovery` 是两个百分比属性，各处按同一套合计；倍率在 `SkillBook.cooldown_scale_of`（最短缩到 `character.json` 的 `combat.cooldown.max_reduction`，70；减益让冷却变长、没有上限）。**出手那一刻取一次**（`skills.cooldown_scale` → `start_cooldown` 写 `{"end", "total"}`，冷却中换了装备 / 增益到期，正在走的冷却不变）。**只管技能**：消耗品自己的冷却不吃。**重置冷却**：消耗品的 `"reset_cooldowns": true` 走 `SkillBook.reset_cooldowns()`（同通关那一下），主动技能的 `"reset": true` 放成了走 `reset_cooldowns_except(自己)`；一个都没在冷却的不算效果、不消耗。

**技能的重置（任务 38）**（退技能点，和清冷却不是一回事）：规则在 `skills.json` 的 `reset`（花金币，第一次免费、一次比一次贵、封顶），入口 `Player.reset_skills()`；次数记在 `SkillBook.resets`。

**任务 / 成就（和 DNF 的任务手册 / 成就系统一样，任务 40）**：数据在 `data/quests.json` / `data/achievements.json`（`QuestDB` / `AchievementDB`，格式见文件头），目标和成就的条件是同一套词汇 `QuestGoal`。规则和状态在 `QuestLog`（挂在 `Player.quests`），界面是 `QuestUI`（任务手册 + 说话的面板 + 任务追踪栏）。

- **终身计数**（`counters`，键见 `QuestGoal.key()`）：成就看的就是它，事件由 `Game` 记进去（`_bind_quests`）：怪死了（不管是谁打死的都算人物的；召唤物不算）、可破坏物碎了（只有人物这一边打碎的）、通关了（真的打过怪的房间才算）、捡了东西（买来的不算）、和 NPC 说了话、交了任务。
- **进度 = 接了之后的差**：接任务的时候把那一笔计数抄一份（`active[id].since`），接之前打的不算。
- **接 / 交**（`can_accept` / `accept` / `complete`）：接要等级够、`requires` 都完成过、同时接着的没到上限；交要目标都够了（主线过了等级 `is_past` 的不看目标就能交；`auto` 的当场交），交成了拿走 `collect` 的东西、发奖、发 `quest_completed`；转职 / 觉醒的任务在这之后才转职；东西不够、奖励放不下：什么都不改，返回原因。**完成过去的任务**（`catch_up`）：过了等级、还没完成的主线一个一个完成掉。
- **NPC**：`towns.json` 里 NPC 摆设多写一个 `npc`（一个城镇里不能重）。头顶的记号 `QuestLog.npc_mark`（能交的金色 ?、能接的金色 !、接着还没够的灰色 ?）；人物走到它旁边按 X：有任务上的事就发 `npc_talk_requested`，不然是店员就开商店（`Game._on_talk_requested`）。

**装备的进阶（和 DNF 一样，任务 37）**：规则在 `GearDB`（`data/gear.json`），钱和物品的改动在 `Inventory`，界面是商店窗口多出来的页（`ShopUI`：修理 / 强化 / 分解 / 转换，哪家商店有哪页写在 `shops.json` 的 `services`）；`gear_db.gd` / `inventory.gd` 的文件头。

- **装备记实例**：一件装备是 `ItemStack` 上的一份自己的数据——强化等级 `plus`、耐久 `durability`、红字 `amplify`、随机词条 `affixes`；装备强制一件一格，挪到哪儿数据跟着走；新建的都是新的。
- **耐久**：磨了发 `worn`——**不发 `changed`**（`Game` 听它记一笔要存）；**磨损了 = 这一件的属性、强化的加成、红字、词条、套装的件数都不算**，修好就回来。
- **强化**（`Inventory.enhance`）：**花费成了失败了都要花**；**保护券成了不消耗，失败了才用掉一张**；**增幅等级就是强化等级**（打了红字的装备再强化走 `amplify` 的表，加成 = 强化的加成 + 红字）；**随机词条**（任务 85）只有怪物掉的随机装备带（`DropDB.roll_gear`），变换 `Inventory.reroll_affixes`（没锁的行各换一条，花金币 + 材料）。
- **分解**只收物品栏装备页里的装备，放不下产物"最多个数"就不拆；**套装**（`items.json` 的 `sets`）穿着没磨损的部件够几件就生效（`Inventory.set_counts`）；**物品栏扩充**：每一页 6 × 4 格，后面几行锁着（`is_open` / `accepts` 都不认），扩展券是 `effect` 里写 `expand` 的消耗品。确认框（和卖东西共用 `_confirm_go`）：**确认的时候那一格里还是记下来的那一件才办**。

**金币 / 商店（和 DNF 的 NPC 物品店一样）**

- 金币是人物身上的一个数（`Inventory.gold`），不是道具；怪物掉的金币撒在地上（`GroundGold`），**走过去自动捡**；换房间时和掉落物一起收走再放回（`Dungeon._stash / _put_back`）。
- **商店**：卖什么在 `shops.json`（`ShopDB`），哪个 NPC 开哪家店写在那个 NPC 摆设的 `shop` 上；地牢里是奇遇房的商人开的。走到店员旁边按 X → `Game.open_shop` 发 `shop_requested` → `ShopUI.open`；**不锁人物**，走出 `Game.SHOP_RANGE`、换地点、开大地图时 `Game` 自动关掉它。页：买 / 卖（`sell_ratio`，卖稀有及以上先弹确认框）/ 回购（`Inventory.buyback`，跟着存档走）+ 配置了服务的几页。把物品从物品栏窗口拖到商店窗口上松开也是卖（`ItemUI.sell_target`）。

**存档 / 选人界面（和 DNF 一样进度一直在：这里是 `user://` 下的一个文件）**

- **存什么**：一个角色一份 JSON（`SaveDB`，`save_db.gd`，格式见文件头）。每样东西自己知道怎么存 / 怎么读：`Inventory` / `SkillBook` / `TraitBook` / `QuestLog` / `Player` 各有 `to_save()` / `apply_save()`，`Game.progress()` 拼成一份。**不存**：走到哪儿、HP / MP（读档时回满）、增益 / 护盾 / 冷却 / 特殊能力条 / 异常状态、这一趟的记录 `RunLog`；语言 / 开关 / 按键 / 窗口位置在 `settings.cfg`。
- **什么时候存、什么时候读**（都在 `Game`）：开局 `SaveDB.read()`——没有就新建人物并**立刻存一份**。之后人物的任何进度改了就记一笔"要存"（`_touch_save`），**这一帧的末尾写一次盘**（`save_game()`；一步里发好几个信号的只写一次）；没有"存档"按键。**写**是原子的（先写 `.tmp` 再改名）。
- **读的尺度是"修到能玩"**（存档是玩家的数据，和各 DB 不一样）：整份坏了当作没有存档；个别字段坏了只丢那一点、其余照常读（`SaveDB.sanitize` / `_stack` / `_upgrade`），问题记进 `SaveDB.errors`。改了存档的结构：`SaveDB.VERSION` 加一，在 `_upgrade` 里给老版本写升级。
- **选人界面** `TitleScreen`（`title.tscn`，项目的入口场景）：一排角色栏（几个在职业表的 `slots`）——GAME START / DELETE CHARACTER / CREATE CHARACTER（起名 → 选基础职业）/ QUIT。它只看每一栏存档的摘要（`SaveDB.summary_at`），读档 / 新建的规则在 `Game` 里，所以测试和截图照旧直接开 `main.tscn`；建好了把名字和基础职业交给 `Game.new_name` / `new_class` 再进游戏。

**数据层与底层的几份（`RefCounted` + static，不依赖场景节点；唯一的 autoload 是 `Sound`）**

- **数据层**：各张表各一个 DB（`ItemDB` / `SkillDB` / `DropDB` / `CharacterDB` / `MonsterDB` / `WorldDB` / `TownDB` / `ShopDB` / `AilmentDB` / `BreakableDB` / `GearDB` / `QuestDB` / `AchievementDB` / `JobDB` / `TraitDB` / `EventDB` / `ObstacleDB` / `TrapDB` / `FxDB` / `AudioDB` / `VoiceDB` / `SkinDB` / `DigitDB`），读 `data/*.json`；公开的查询函数都先 `ensure_loaded()`（懒加载）。校验时的依赖方向是**单向的、没有环**（`WorldDB` → `MonsterDB` → `DropDB` / `CharacterDB` → `ItemDB`；`QuestDB` → `TownDB` / `WorldDB` / `MonsterDB` / `ItemDB` / `BreakableDB` / `CharacterDB` / `JobDB`；`JobDB` → `CharacterDB`；`SkillDB` → `JobDB`；`TraitDB` → `SkillDB` / `ItemDB`；`WorldDB` → `EventDB` / `ObstacleDB` / `TrapDB`；其余见各 DB 的文件头）——靠前的表读的时候不能反过来问靠后的（见「已知的坑」里『两个 DB 互相要对方的数据』那一条）。`GameData` 只放 Def 数据类，自己不读配置、不认识任何具体的城镇 / 地牢；`MapDef.can_walk` 是"这两块场地之间走得通"的唯一出处。`TownDB.start_town()` = 排最前面的那个城镇；**带晶门的街区不朝上开门洞**。
- `SaveDB` 只管文件和格式（`read` / `write` / `exists` / `erase` / `summary_at`）；测试 / 截图脚本把它换成自己的目录，不动玩家真正的存档。
- `I18n`：**英文原文就是翻译键**——`I18n.t("...")` 翻译一句，`I18n.f("... %d", [...])` 带占位符，`I18n.n(单数, 复数, 数量, [...])` 可数的句子（表里 `?plural` 的复数块），`I18n.num` 数字的写法（千分位 / 小数点，金币 / 经验 / 小数用它，伤害数字 / 属性值不走它）；配置里的 `name` / `desc` 显示时过一遍 `I18n.t`。F2 轮换语言。`I18n.refresh_texts()` 让界面把文字重写一遍（换语言、改设置都走它）。
- `Settings`：`user://settings.cfg`、按安装记——开关 `[options]`（`commands` / `confirm_sell` / `status_panel`）、音量 `[volume]`、按键 `[keys]`（能改键的动作 = `Settings.ACTIONS` = `project.godot` 里自己的动作；每个动作两格键位）、窗口位置 `[windows]`。玩家改过的套回 `InputMap`，所以各处读到的都是改过之后的。改键的规则：**冲突 = 交换**、**每个动作至少留一个键**。

## 配置驱动

道具 / 装备、掉落表、技能、人物成长、职业（和它的特殊能力条）、特性、怪物、区域 / 地牢 / 难度、城镇和它的街区都走 `data/*.json`，**不硬编码**；画面和声音也是（任务 44），代码里没有一张图、一段声音的路径。**每个文件的格式、字段、默认值和校验以对应 `*DB` 的文件头注释为准，改格式时同步更新**；下表只说"要加什么 → 去哪儿改"。

| 要加什么 | 改哪里 |
| --- | --- |
| 道具 / 装备 | `data/items.json` 的 `items`，图标放 `assets/icons/` |
| 耐久 / 修理费 / 强化 / 保护券 / 增幅 / 随机词条 / 分解 / 套装 | `gear.json`（`wear` / `repair` / `enhance`（`levels` / `stats` / `cost` / `ticket`）/ `amplify` / `affix` / `disassemble`）+ `items.json` 的 `slots`（`durability` / `wear`）和 `sets`；写法见 `GearDB` / `ItemDB` 的文件头，规则见上面「装备的进阶」 |
| 人物的各项属性（无视防御的攻击、伤害减免、暴击抗性、冷却缩减、暴击 / 命中 / 回避 / 施放速度、移速、属强属抗、异常抗性、回复量……） | 都是属性键，装备 / 被动 / 特性 / 套装 / 增益 / 减益 / 药水的 `stats` 共用一张表 `ItemDB.STAT_INFO`（`ignore_atk` / `ignore_matk`、`dmg_reduce`、`crit_resist`、`cdr` / `cd_recovery`、`crit` / `mcrit` / `crit_dmg` / `hit` / `evasion` / `cast_speed`、`move_speed` / `attack_speed`、`el_fire` … / `res_fire` …、`ailment_resist`、`hp_regen` / `mp_regen`；清单在 `item_db.gd` 的文件头，提示框按它自动列）；各处的上限在 `character.json` 的 `combat` |
| 物品栏一开始开着几行 / 扩充 | `items.json` 的 `inventory.open_rows`；扩展券是 `effect` 里写 `expand` 的消耗品 |
| 消耗品的效果 | 那个消耗品的 `effect`（`hp` / `mp` / `hp_pct` / `mp_pct` / `buff` / `cure` / `immunity` / `sp` / `learn` / `expand` / `amplify` / `reset_cooldowns`，可以带几种；写法见 `ItemDB` 的文件头，规则见上面「消耗品的效果」） |
| 商店的服务 / 卖什么 / 回购 / 金币 | `shops.json` 里那家商店的 `services`（`repair` / `enhance` / `disassemble` / `reroll`）和货单；顶上的 `sell_ratio` / `buyback_max` / `gold`（名字、颜色、上限、金币堆的图）。开局带多少钱 `items.json` 的 `starter.gold`；难度的金币倍率 `world.json` 里那一档难度的 `gold` |
| 技能 / 重置技能的花费 | `data/skills.json`，图标默认 `assets/icons/skills/<id>.png`；重置的花费在顶上的 `reset` |
| 技能的指令（搓招）/ 重击键 / 强制取消 / 指令锁 | 那个技能的 `command`（写法见上面「搓招是一串步骤」；`commands.window` / `refund` 在顶上）；重击是按键动作 `heavy_attack`（`project.godot` 的 `[input]` + `Settings.ACTIONS`）；不用学强制就能取消普攻写 `"cancel": true`，强制本身是 `type: "force"` 的技能（`skill` + `requires`，只有 1 级）；指令锁不用配（见上面「技能的指令锁」） |
| 范围的分档 | `skills.json` 顶上的 `ranges`，攻击技能写 `"range": 档的 id`（读的时候拿量出来的距离核对） |
| 技能跟攻速还是施放速度 / 霸体 / 消耗特殊能力条 / 强力法术 / 空中技能 / 读条 / 后摇的取消点 / 重置冷却 | 那个主动技能的 `speed`（`attack` 不写 / `cast`）/ `armor` / `special` / `"burst": true` / `air`（`hover` / `land` / `cast` / `only`）/ `cast_time` + `cast_armor` / `cancel_from` / `"reset": true`——规则见上面「人物的输入和技能」 |
| 判定段（技能的 `hits`、`basic` 的段、怪物的一招通用） | 近身（不写 `kind`）/ `"kind": "shot"`（`speed` / `range` / `pierce`）/ `"kind": "field"`（`time` / `interval` / `radius` / `reach` / `follow` / `pull`）/ `"kind": "summon"`（`monster` / `time` / `max` / `hp`）；都能写 `area`（见上面「纵轴判定」）/ `debuff` / `ailment` / `back` / `aerial` / `dot_crit` / `down` / `launch` / `visual` / `fx`；怪物表多一种 `"kind": "buff"`（`target` / `radius` / `buff` / `heal`） |
| 技能带属性 / 属性攻击 / 属性自带的附加效果 | 攻击技能的 `element`（一种或几种的数组）；来源写 `attack_element`（装备 / 被动 / 增益技能 / 增益药水 / 特性）；附加效果在 `character.json` 的 `combat.element.effects`，怪物 / 小弟的招写 `element_effects` 才自带——见上面「战斗」 |
| 技能属于哪一档职业 / 天生具备 / 技能树的行列数 | 那个技能的 `class` / `granted: true` / `pos`；树的行列数是代码里的 `SkillDB.TREE_COLS / TREE_ROWS` |
| 普通攻击连击 / 冲刺 / 后摇取消的开关 | `skills.json` 的 `basic`（`ground` / `air` / `combo_hold` / `recovery_cancel` / `dash`（`speed` / `window` / `anim` / `attack`；不写 `dash` = 人物不会冲刺）） |
| 加一种异常状态 / 持续伤害几秒跳一下 | `data/ailments.json` 的 `ailments`（`id` / `name` / `type`（十一种，见上面「异常状态」）/ `magic` / `color` / `stats` / `stack` / `thaw` / `regen` / `defense`）和顶上的 `interval`；名字的翻译在 `ui.csv`，新加一种记得补 |
| 怪物 | `data/monsters.json` 的 `monsters`（格式见 `MonsterDB` 的文件头）：`cost` 必填；画面 = 场景 `res://scenes/<id>.tscn`，或者一行写 `picture` / `spine`（见上面「画面」）；数值 `hp` / `exp` / `move_speed` / `attack_range` / `attack`（单段简写或 `hits`）/ `skills` / `armor` / `shield` / `def` / `mdef` / `magic` / `keep_distance` / `crit` / `hit` / `evasion` / `crit_dmg` / `crit_resist` / `dmg_reduce` / `res` / `ailment_resist` / `immune` / `hp_bars` / `fx` / `drop_table`）；生成走 `MonsterDB.spawn(id)`，不要直接实例化场景 |
| 怪物技能的触发条件 / 增益段 / 等级 / 走位 / 不走的怪 | 招上的 `trigger` / `kind: "buff"` 段 / `level`；走位在怪物表**顶层**的 `ai` 块（`posts` / `flank` / `row_gap` / `rows` / `dodge`），不走的怪写自己 `ai` 块的 `"walk": false`——见上面「怪物」 |
| 召唤物 / 小弟这种怪 | `monsters.json` 里加一行：`"ally": true`（场景的根节点带 `Summon` 脚本）/ `"underling": true`（带 `Underling` 脚本；召它的招写 `"kind": "summon"` + `monster` / `time` / `max` / `hp` / `stay`）；两种都不能写进地牢的刷怪表 |
| 人物的属性 / 经验 / 基础移速 / 自然回复 / 升级给 TP | `data/character.json`（`stats` / `exp` / `level_up`（`restore` / `tp`）/ `divisors` / `move_speed` / `regen` / `monster_exp_per_level`） |
| 战斗里各处的规则和上限 | `character.json` 的 `combat`：`area.depth` / `area.hurt_radius`（见上面「纵轴判定」）、`element.divisor` / `element.effects`、`ailment`（`immune` / `level_chance` / `immune_gap` / `level_time`）、`crit` / `accuracy.gap` / `bonus`（背击 / 浮空）、`damage_reduction.max`、`cooldown.max_reduction`、`shield`（默认盾值）、`combo.timeout` |
| 职业表 / 一档职业 / 特殊能力条 / 魔法纹章 / 人物的受击圆 / 人物的 Spine / 选人界面的头像 | `data/classes.json`（格式见 `job_db.gd` 的文件头）：`slots` / `name`（角色名字的规矩）/ `classes`（每一档 `id` / `from` / `level` / `awaken` / `stats` / `special`（`bands` / `overheat` / `gain.basic` / `bloodthirst`）/ `sigils` / `hurt_radius` / `portrait` / `spine`）——规则见上面「职业 / 成长」 |
| 转职 / 觉醒 | `quests.json` 里一个任务写 `advance`（见上面「职业 / 转职 / 觉醒」） |
| 特性 | `data/traits.json`（格式见 `trait_db.gd` 的文件头）：顶上 `reset` + `traits`（`points` / `max` / `req_level` / `cost` / `stats` / `reinforce` / `shield` / `attack_element`） |
| 护盾的来源 | 增益技能 / 被动技能 / 特性 / 装备 / 增益药水的 `buff` / 怪物表 / 怪物招的增益段的 `shield`（写法见 `CharacterDB.parse_shields` 的文件头；常驻来源多 `time` / `cooldown` / `"on": "hit"`）——规则见上面「护盾」 |
| 地牢 / 难度 / 到了等级才开 | `data/world.json` 里所属区域的 `dungeons`；`unlock`（`level` / `cleared` / `quests`）写在区域或地牢上（见上面「区域 / 地牢的解锁」） |
| 某个地牢刷什么怪、每种多常出、几只精英、Boss 房 | 那个地牢的 `monsters` / `elites` / `boss` / `boss_minions`（刷怪表里一条 `{id, weight, max, from}`；刷几只不用配，按怪物值算，见上面「`Room`」）、`monster_budget` / `elite_count` / `elite_rooms` / `event_rooms` / `grid` |
| 地牢里摆什么 | 那个地牢的 `obstacles` / `breakables` / `traps` / `events`（都是 `[{id, weight}]`，表在 `data/obstacles.json` / `breakables.json` / `traps.json` / `events.json`，格式见各 DB 的文件头）+ 每个单元几个 `breakable_count` / `trap_count`；生成走 `ObstacleDB.spawn` / `BreakableDB.spawn` / `TrapDB.spawn` / `EventDB.spawn` |
| 地牢的背景图 / 配乐 / 地牢的图片 | 地牢的 `bg` / `bgm`（能按房间挑，写法见上面「背景图」）、`map_at` / `picture`（大陆地图上的图片，不写 = 程序画的占位） |
| 掉落 / 怪物掉的金币 | `data/drops.json`（怪物表或可破坏物表里的 `drop_table` 指过去，不配就不掉东西）；顶上的 `gold`（`chance` / `amount` / `per_level` / `elite` / `boss`） |
| 区域 / 世界地图 / 大陆地图 / 晶门的画面 | `world.json` 的 `regions`（`at` / `color` / `terrain` / `map` 大陆地图的底图 / `portal` 晶门的画面）；世界地图的底图是 `world.json` 顶上的 `map`（陆地永远是程序画的）——见上面「大地图的两层」 |
| 城镇 / 街区 / 出口 / 晶门 / 摆设 / NPC | `data/towns.json`（格式见 `TownDB` 的文件头）：`towns`（`start` 开局的街区）/ 每个城镇的 `places`（`cell` / `depth` / `spawn` / `exits`——**两边的街区都要写** / `portals` 通向的大陆 / `blocks` 大方块 / `props` 摆设——NPC 摆设的 `npc`、店员的 `shop` / `bg` / `bgm`）。小地图上的连线 / 门 / 商店的记号不用单独配 |
| 任务 / 成就 | `data/quests.json`（格式见 `quest_db.gd` 的文件头：顶上几个数 + `quests`，一个任务 `kind` / `giver` / `turn_in` / `level` / `requires` / `auto` / `advance` / `objectives`（`QuestGoal` 的几种）/ `rewards`）/ `data/achievements.json`（`stages` 称号的档 + `achievements`） |
| 镜头的死区 | `scenes/dungeon.tscn` 里 Dungeon 节点的 `dead_zone`（调成全是 0 = 一步不差地跟着；开着 F1 看框） |
| 一段画面（摆设 / 门 / 障碍 / 可破坏物 / 陷阱的画面、特效、各处的底图） | 一个路径，或者 `image` + `region` / `sheet` + `frame` + `fps` + `loop` / `spine` + `anim` + `atlas` / `scene` 的对象，都能再写 `offset` / `scale` / `flip` / `tint` / `alpha` / `z` / `anchor`（写法见 `Art` 的文件头）；立在地上的 2 倍图写 `"scale": 0.5`——见上面「资源接入」 |
| 背景音乐 / 音效 / 配音 | `audio.json`（`bgm.title` / `town` / `dungeon` 是默认的；`sounds` 是事件名 → 一段 sound，事件名见 `AudioDB` 的文件头）/ `voices.json`（台词 id → `{语言的代码: 路径}`，可以带 `@职业`；格式见 `VoiceDB` 的文件头）；城镇 / 街区 / 地牢自己的 `bgm`、技能 / 普攻的段 / 怪物的一招 / 道具 / 陷阱 / 事件里的 `sound` 盖过默认 |
| 特效表 | `data/fx.json` 的 `effects`（名字 → 一段 visual + 可选 `time` / `facing`，名字见 `FxDB` 的文件头）；技能的 `fx.cast` / `fx.hit`、判定段的 `fx`、可破坏物 `visual` 的 `break` 自己写了的盖过表里同名的 |
| 道具的掉落图 / 图标 / 用它的声音 | `items.json` 里那个道具的 `drop` / `icon_crop`（从掉落图上裁一块当图标）/ `icon` / `sound` |
| 界面皮肤 / 数字字库 | `data/ui_skin.json`（`SkinDB`）/ `data/digits.json`（`DigitDB`），格式见文件头；图换自己画的 = 换文件 |
| 窗口的位置 / 能不能拖 / 技能窗口里露几行 | 不用配（`UiWindow` / `SkillUI.TREE_VIEW`），见上面「界面窗口」 |
| 玩家的设置（开关 / 音量 / 按键） | 不用配：选项窗口里改，记在 `user://settings.cfg`（`Settings`）；能改键的动作 = `project.godot` 的 `[input]` 里自己的动作 = `Settings.ACTIONS`（两边要一致，测试会比对） |
| 存档里多存一样东西 / 存档放在哪 | 那个类（`Inventory` / `SkillBook` / `TraitBook` / `QuestLog` / `Player` / `Game`）的 `to_save()` / `apply_save()` + `SaveDB.sanitize` 里的校验；结构变了 `SaveDB.VERSION` 加一、在 `_upgrade` 里给老版本写升级（格式见 `save_db.gd` 的文件头——存档不是配置）；位置是代码里的 `SaveDB.dir` / `SaveDB.slot`，测试和截图脚本把它换成自己的目录 |
| 界面文字的翻译 / 配置里的名字和说明 | `data/i18n/ui.csv`（代码里写 `I18n.t("英文原文")`，英文原文就是翻译键）/ `items` / `skills` / `monsters` / `world` / `quests` / `classes` / `traits` / `events` 那几份（键就是配置里的英文 `name` / `desc`） |
| 可数的句子 / 数字的写法 / 加一种语言 | `I18n.n` + 表头的 `?plural` 列（每种语言给满它复数规则里的种数）/ `languages.json` 里那种语言的 `numbers` / 每份 CSV 加一列 + `languages.json` 加一行 + `--import` + 把生成的 `.translation` 登记进 `project.godot` |

DB 读取时会校验：出错就 `push_warning` 并记进 `errors`，测试断言 `errors` 为空。**不认识的键会被报错**，所以新增字段时要同时改 DB 里的允许键列表。`SaveDB` 的尺度不一样（修到能玩，见上面「存档 / 选人界面」）。写坏了的字段一律"报一条、当没写"，别照旧收。

翻译表由测试检查：每种语言都翻了、占位符和原文一致、复数的句子每种语言给满它复数规则里的种数、代码里 `I18n.t / f / n` 的键都在表里、没有哪句界面文字忘了过 `I18n`、配置里的文字都在表里、导入的资源和 CSV 一致。

## 代码约定

- GDScript，Tab 缩进，函数签名和变量都带类型。
- 注释和 `##` 文档注释用中文，文件头写职责和规则；玩家可见的文字用英文写——英文原文就是翻译键，中文等翻译放 `data/i18n/`：代码里的句子包在 `I18n.t("...")` 里，带数字的用 `I18n.f("... %d", [...])`（先翻译再填数，别先 `%` 再翻译），名词跟着数量变的用 `I18n.n("... room", "... rooms", n, [...])`，金币 / 经验 / 小数先用 `I18n.num` 写好、当 `%s` 填进模板（模板里别写 `%d` / `%.1f`：小数点和千分位要跟语言），配置里的 `name` / `desc` 不用改。HP / MP / SP / QP / TP / EXP / `Lv.` / MAX、键帽、伤害数字、人物的名字不翻译。测试里的检查描述用英文。
- 按键动作都定义在 `project.godot` 的 `[input]`（J 攻击、空格跳跃、Q E F G H C 技能栏、I 物品栏、K 技能、P 人物、L 任务手册、N 大地图、X 拾取 / 在 NPC 旁边说话（有任务的 NPC 开说话的面板，店员开商店）、B 回城、R 重打、F1 调试绘制、F2 切换语言、F3 开 / 关地牢里右上角的状态面板）。加新按键时加动作（`project.godot`）、不要判断物理键，再到 `Settings.ACTIONS` 加一行（名字是英文原文，翻译键；顺序就是选项窗口里按键那一页的顺序），并同步 `hud.gd` 的说明面板（城镇里最多 6 行：再长就压到门牌；地牢里 9 行的底边已经挨着屏幕中央的横幅，别再加行——新的说明并进已有的行里，先量宽度别让面板变宽：R / B / F1 / F2 那一行最宽，接在它后面会撑宽 100 px）。说明面板里**不写死键帽**：每一行是带 `%s` 的模板，键帽用 `SkillDB.action_key(动作)` 填（界面里也一样，别手敲；引擎内置的动作也行：`ui_cancel` 取出来是 `Escape`，中文是 `Esc`）。玩家可见的文字里带 `%` 的（"20% MP back"）在格式串里写 `%%`。选人界面用的都是现成的动作（`move_up` / `move_down`、`ui_accept`、`attack`、`ui_cancel`、`switch_language`），没有另加。
- 提交信息是中文一行：「功能名（DNF 式）：要点、要点」（见 `git log`）。
- 目录：`scenes/`（入口 `title.tscn`；`main.tscn` = Game + FX + DebugOverlay + Battle + 各界面的 CanvasLayer，系统菜单 `SystemUI` 排在最后；FX 层的 `z_index` 是 10，比怪物头顶的信息高——特效和伤害数字画在它们上面）、`scripts/`（全部 GDScript，平铺一个目录，多数有 `class_name`）、`data/`（JSON 配置，多语言在 `data/i18n/`）、`assets/`、`tests/`（`run_tests.gd` / `test_trace.gd` / `capture.gd`）、`tools/`（Python 脚本，目录里有 `.gdignore`，Godot 不导入它）。`main.gd` / `hud.gd` / `item_ui.gd` / `skill_ui.gd` / `character_ui.gd` / `trait_ui.gd` / `debug_overlay.gd` / `shadow.gd` 没有 `class_name`：测试里 `var hud := main.get_node("HUD")` 拿到的节点没有类型，从它们身上取出来的值要写明类型（见「已知的坑」）。新测试登记在 `run_tests.gd` 的 `SUITE` 里（一组一行 `[标题, 测试名...]`）。`.import`、`.gd.uid` 跟着资源入库，不要删；`addons/spine_godot/` 是 Spine 运行库，不入库（`.gitignore`），`licenses/SpineRuntimesLicense.txt` 是它的协议文本——分发带着运行库的游戏时要带上它和版权声明。

## 已知的坑
- 测试脚本有解析错误时进程不会自己退出：跑测试时加 `timeout 150`，别干等。
- 遍历实体 / 障碍用 `BattleSpace.entities` / `obstacles` 登记表，不要每帧用分组扫全部节点：`queue_free()` 的节点到帧末才释放，快照里有已释放的节点。
- 换地点时旧地点 `queue_free()` 后立刻 `remove_child`，让它里面的节点先注销再挂新地点；切换期间不要拿旧房间 / 街区里的节点。
- JSON 的数字读进来都是 float：校验用 `ItemDB.whole_number()` 或各 DB 的 `_number()` / `_whole()`，bool 不算数。
- DB 是 static，测试里往 `_parse()` 喂过坏数据后要 `_reset()` 再 `ensure_loaded()`，否则污染后面的测试。
- **每个测试都要能离开前后的测试单独跑**（并行跑时分到的次序不定）：换表（`_reset()` + 喂探针）用完换回真的；要靠前面局面的自己开头先摆出来；新测试登记进 `run_tests.gd` 的 `SUITE`；拿不准就 `python3 tools/run_tests.py --alone` / `--shuffle` 跑一遍。第一个测试和后面的有两处不一样（`_run()` 已抹平）：表没读过（`_warm_up()` 已预热，不预热会对着探针表校验、报一片警告）；它是从 `_ready` 里 `call_deferred` 起步的，`_spawn()` 之后那一帧 `_process` 还没轮到新场景，每帧写的值还是 0（开头先 `await process_frame`）。
- 测试用 `Input.action_press` 和合成的鼠标 / 按键事件驱动，`_step(n)` 推进物理帧；鼠标坐标先过 `_to_window()`，鼠标移动事件攒到下一帧才发、要等两帧；新测试写进对应的 `_test_*`，在 `_run()` 里登记。
- **人物每帧开头轮询按键**（按下都记在 `Player._queue_inputs`，顿帧 / 攻击中也记）：`Input.action_press` + `_step(1)`（`_tap`）只改轮询的状态；`_press` 发的 `InputEventAction` 还会走界面窗口的 `_unhandled_input`（开着的窗口会截住它）。
- **算帧要把顿帧算进去**：命中一下攻击者的动作停 `hitstop`（0.06 秒 = 4 帧），之后的时间点都往后挪；连击测试的子测试开头先等上一段播完、连击过了期（`combo_hold`）。
- `AnimatedSprite2D.play()` 对正在播的同名动画不会从头播：两段共用一个动画、强制接的技能和普攻共用 `attack` 时都要先 `stop()`（`Entity.chain_attack` 里做了）。
- **Label 的自动翻译是关着的**（`main.gd` 的 `_enter_tree`）：别去掉那一行——引擎默认会把 `text` 当键自动翻译，读回来的 `.text` 就和屏幕上不一样，按文字比对的测试都会错。
- **改了翻译表要 `--import`**，否则运行时用的还是旧的 `.translation`；不要手动删 `*.csv.import`——缓存记着旧的 UID，再导入报 UID duplicate，要清 `.godot/uid_cache.bin` 和 `.godot/editor/filesystem_cache*`。
- **换语言后自绘控件要重画**（`TranslationServer.set_locale()` 不会让 `_draw` 重画）：`I18n` 换语言后会遍历场景树调 `queue_redraw()`，自绘控件在 `_draw` 里用 `I18n.t()` 就行；写死文字的 Label / Button 要在 `retranslate()` 里重写。
- **翻译好的文字不要存进长命的数据里**，存原文、显示时翻译（门牌就是 `Portal` 画的时候按区域现拼）。
- **导入后的翻译资源大多是压缩的**（`OptimizedTranslation`）：运行时拿不到键列表，测试要查表就直接读 CSV；用了复数（`?plural`）的 `ui` / `world` 不压缩。`_read_table` 认得 `?plural` 列：复数的句子连同后面第一格空着的行并成一行（`plural` / `forms`）。
- **测试和截图脚本开头把语言定成英文，设置和存档换成它们自己的文件**：断言都是英文，不能跟着系统语言或上次玩时选的语言变，也不能动玩家真正的 `user://settings.cfg` 和 `user://saves/`（`I18n.save_path`、`SaveDB.dir`）。
- **复数的句子要写成 `?plural` 的复数块，别拆成两行普通的行**：引擎不把两行当成一组——多种形式的语言打出 `ERROR: Plural index returned or number of plural translations is not valid.`、退回单数那一行；中文不报错、静默给单数——只拿中文测发现不了。每种语言给满复数规则的种数；数量是负数也报错。
- **门的位置按网格坐标记**（`DungeonLayout.Door.at`，单元坐标，可以是负的 / 小数）：左上角不在同一行 / 同一列的两个房间，按各自的原点算会对不齐。`Room.door_along(door)` 换算成世界坐标；左右门要落在地面上（后墙 336、前立面 128，所以是 y = 464）。
- **`Arena` 的分格在 `room.tscn` 里是"按固定格高"（64 px）**，别改回固定格数：房间的纵深不一样了，一屏的房间两种方式结果相同。
- 生成布局的网格要够大（9 个房间大约要 8 x 6）。长不出来时退回 `_grow_free`，那时的起点房 / Boss 房不一定只有一扇门（`fell_back == true`），别当正常样本。小地城不再兜底：2 ~ 9 个房间的地城在 5 x 5 以上的网格里一个都不兜底，跨不到对面那条边的把 Boss 房挪到够得着的地方；只有 9 个房间的 2 x 2 / 3 x 3 这种才 `fell_back`。
- 测试里 `_at(main, p)` 和 `_walk_into_door(main, 方向, p)` 在地牢里给的是**世界坐标**，只有当前房间在原点时才等于房间内坐标；别的房间里的位置自己加上 `room.position`。
- 把人物直接挪到房间外面**不会换房间**（`Dungeon._travel` 要求人在门洞范围内）：写镜头测试时把人物挪在地面范围之内，不然误触换房间。
- 打死、`queue_free()` 掉的怪物还在 `Room.monsters` 里：遍历时先 `is_instance_valid`。
- **测试里别写死一个房间刷几只**（按怪物值取，有随机）：拿到某种怪用 `_monsters_with(main, id)`；换房间内容改 `layout.rng_seed` 再 `build()`（`from_cells` 的种子是 0，内容固定）。`from_cells` 的 Boss 房只有一个单元（100），放不下 Boss（500）以外的怪：测 Boss 的跟班用 `from_rooms` 摆一个 3 x 2 的 Boss 房。
- **界面每帧写的值要等界面的 `_process` 跑过再读**：`_until` 一满足就返回时界面还停在上一帧，要再 `_step(1)`。
- **怪物头顶的信息和大血条里的字是画的，不是 Label**：测试读 `tag.text()` / `bar.label()` / `title()` / `count_text()`，每帧重画，换语言当场跟着换；横幅是 Label，要等下一次报才是新语言。普通怪没被打过时要先确认鼠标没停在它身上（见下一条）。
- **无头运行里鼠标位置可以用合成的移动事件摆出来**（`_mouse_move`），不摆的话它在屏幕左上角的外面、压不到地面上的怪；别的测试点过界面之后鼠标会停在那个位置，可能正好悬停在某只怪上面。窗口模式下用 `Input.warp_mouse(_to_window(屏幕坐标))`。
- **按原文替换多行代码时别照着 `Read` 的输出抄缩进**：行号后面那一个 Tab 是分隔符。多缩进一层解析报不相干的错（`Standalone lambdas cannot be accessed`）；更阴的一种：多缩进的两行正好接在 `return` 后面——`--check-only` 和运行都不报错，那几行成了走不到的代码。改完先 `--check-only`，再用 `git diff` 看新增行的缩进。
- **测试里重读配置（`_reset()` + `ensure_loaded()`）之后，之前取出的 Def 对象就是旧的了**：`SkillDB.skill(id)` 每次重读都是新对象，拿旧的比相等永远是 false，重读之后再取一遍。
- **着色器上的霸体黄光 / 受击闪的颜色是在 `Entity._process` 里写的**：`start_attack` / `take_hit` 之后要 `_step(1)` 再读 `get_shader_parameter("glow")`；`take_hit` 当场写的 `flash_color` 可以直接读。
- **被挑飞的落地之后要倒地、起身才恢复**（默认 0.8 秒 + 起身 0.4 秒）：挑飞了要等它起来再摆下一段（`_until(func() -> bool: return x.state == Entity.State.IDLE, 150)`，`_step(60)` 不够）；起身那 0.4 秒里打不着。
- **击退 / 击飞把目标推离攻击者**：写站位时先想好人物被打飞之后落在哪一边，摆错了下一招就够不着。
- **测试里要"必中 / 必不中 / 必暴击"就把概率拉到头**（`evasion = 1000.0`、`crit_rate = 100.0`）：穿着带回避 / 暴击的测试装备（`falcon_ring`）时别留 1 ~ 2% 的尾巴；人物每刷新一次能力都会把直接赋的命中率 / 回避率盖回装备算的值。
- **只有一个房间的测试地牢按 R 重打，进去就通关**：`_clear_boss_room` 不会弹出结算。要测重打之后再通关，地牢定义得多于一个房间（`_make_dungeon(id, name, level, 3, ...)`）。
- **`_spawn()` 把黑屏过渡设成 0 之后，切换地点当场就做完**：R / Enter / 回城之后不能断言 `game.transitioning`，要看结果（新地牢 / `game.run` 换了 / 结算画面收起来）。
- **重新 `_spawn()` 之前先把前一个场景 `_drop` 掉**：两个 Main 同时活着时，F2 这种全局按键会被处理两遍，表现是八竿子打不着的 i18n 测试失败；根节点下多了一个 `@Node2D@…` 就是它。
- **通关以后地上的东西比想象的多**：清 Boss 房时按真实的掉落表掉了东西，"地上为空"不能拿来判断"没有扔东西"，要比点之前之后的数量；捡某一件认准 `GroundItem.scatter` 返回的那个节点。
- **没进场景树的节点用完要自己 `free()`**：只造出来读几个字段、不释放的话，进程退出时报一串 `… were leaked`（`--verbose` 能看到是哪个脚本的实例）。
- **界面跟着信号重画，数据要先改完再发信号**：`Inventory.buy_back` / `sell` 里对回购列表的改动要在 `add` / `spend_gold` / `take` 之前做完——它们发信号重建货单，那时候列表还是旧的。
- **`game.open_shop(id)` 要人在店员的 `SHOP_RANGE` 里**：人不在旁边的话窗口开了、下一个物理帧 `Game` 就把它关了。换一家商店先把人物挪过去（`town.jump_to(cell)`）。
- **商店货单只露 `ShopUI.ROWS_SHOWN` 行**：看不见的行悬停没反应、点不到，先用滚轮滚进可见范围；前面的测试把物品栏塞满过的话卖的那一页会多出很多行，用完收拾。
- **`ShopDB` 的货只存道具 id**（`Shop.item(index)` 现问 `ItemDB`）：存 `ItemDef` 对象的话，重读道具表之后拿到的还是旧对象（`max_stack` 之类的字段对不上）。
- **接信号的函数，参数不能比信号带的少**：`connect` 不报错，每次发信号都打一行 `Method expected 0 argument(s), but called with 1`；参数个数不同的几个信号接到同一个函数上时，给它一个可有可无的参数（`func _touch_save(_amount := 0)`）。
- **直接开 `main.tscn` 的每个入口都要先清存档**（测试里的 `_wipe_save()`、截图里的 `SaveDB.erase()`）：`Game._ready` 开局会读档——不在 `world.json` 里的测试地牢通关记录被当成坏数据报一串 `WARNING`，上一个测试的等级 / 物品也会带进来。不走 `_spawn()` 的地方要记得清（仓库外的临时探针只要会实例化 `main.tscn` 也一样）；测"带着存档开局"用 `_spawn_saved()`；读坏存档是故意的，`SaveDB.quiet = true`。
- **`JSON.parse_string()` 解析失败时引擎自己会打一行 `ERROR: Parse JSON failed`**：要读可能坏掉的文件用 `JSON.new().parse()`，只返回错误码、不打日志。
- **改了控件的显示 / 隐藏、或者刚弹出一个窗口，要等容器排完版（下一帧）再量位置**：当场读 `get_global_rect()` 拿到的还是原来的位置，合成鼠标移过去选中的是别的按钮；等一帧再量。
- **漏翻扫描连 `.text = xxx.get("level", 1)` 这种也会抓**：`.text =` 右边的字面量里只要有个英文单词不在白名单里就算漏翻（键名也算）。先把值取到一个变量里，再写 `.text = ... % 变量`。
- **按住方向键时系统的按键重复（echo）不会让 `Input.is_action_just_pressed` 再为真**：同一个动作两次"刚按下"中间一定松开过，双击检测直接数它就行。
- **子类覆盖 `Entity` 的生命周期函数（`_enter_tree` / `_exit_tree` / `_ready`）时第一行先调 `super()`**：`Entity._enter_tree` 负责把实体登记进 `BattleSpace`；漏了的话人物不在登记表里，全套测试成片地红（`REGISTRY: the player … are listed` 这类最先红）。
- **换房间时旧房间到帧末才释放**：挂在它里面的东西等不到自己的下一帧。要跟着人物走的（召唤物）由人物带过去（`Player._gather_summons`，`call_deferred` 到那一帧的末尾）；换地点（`Game._swap`）时旧地点立刻 `remove_child`，召唤物跟着没了。
- **测试函数中途出了 `SCRIPT ERROR` 会就地中断**：后面的步骤（包括末尾的 `_drop(main)`）都不跑，旧场景留在树里，之后的测试成片地失败。不相干的测试突然成片红，先在日志里往上找第一个 `SCRIPT ERROR`，再看根节点下有没有 `@Node2D@…`。
- **lambda 捕住的节点被释放之后，每次调用都报一行 `ERROR: Lambda capture at index 0 was freed`**：`_until(func() -> bool: return not is_instance_valid(s), n)` 等是等到了，日志却不干净；用 `_until_freed(node, max_frames)`。
- **飞行物的判定框要够得着矮的怪**：史莱姆的包围盒只有 31 px 高，判定框写在离地 34 ~ 60 的话只有它蹦到最高的那一帧才相交——时灵时不灵。贴着地面的飞行物判定框从离地 8 px 开始写；考"分格对飞行物也管用"时隔一格放高个子（食人魔）。
- **跳跃的弧线**：起跳 600、重力 1700，最高点约 106 px（约 21 帧），落地约 43 帧；空中技能的测试里"正在往下掉"要过了最高点再放（起跳后 `_step(22)` 以后）；hover 的第一帧 `vz` 才归零，放出来的同一帧就挨打会带着原来的上升速度继续飞。
- **`_until` 在条件成立的那一帧就返回**：刚放出来的飞行物还在人物脚底（下一帧才挪），别断言它已经在人物前面；持续区域开出来那一帧减益的 `left` 正好是整数，过两帧就不是了（比的时候留容差）。
- **持续区域别用 `z_index = -1` 压到实体下面**：`Room` 里 `Arena` 排在 `World` 前面，`-1` 把它压到场地后面，画面上根本看不见；要"地面上面、实体下面"就挂在 `Arena` 下面。`Hazard` 不按纵深排序，离地高度也不会自动上移画面：空中放出来的飞行物要自己把画面往上挪 `height`。
- **怪物的 `_refresh_stats` 会重跑**（减益上了 / 掉了的时候），直接赋给它的 `evasion` / `accuracy` / `crit_rate` 会被盖回表里的值："必 Miss"的怪别同时挨带减益的打。
- **放出去的东西不能比放出它的实体活得久**：`Hitbox.attacker` 是实体本身，怪物被释放之后它的区域 / 飞行物再去结算就是"拿着已经释放的对象"（`Entity._exit_tree` → `Hazard.vanish`）；怪物死后尸体淡出 1.3 秒才释放，比它短的招看不出来。
- **`Resource.duplicate()` 不保证把 `segments` 里的那几段也换成新的**：复制一招要用 `AttackDef.copy_all()`（后面几段一个个复制），改一只怪的伤害才不碰怪物表。
- **人物的攻击力和魔法攻击力不是一回事**：算魔法那一下的原始伤害要用 `magic_power`（`Hitbox.damage()` 按伤害类型挑），拿 `attack_power` 推魔法伤害的期望会差一截；1 级人物的精神是 0。
- **测试里断言冷却"归零"别用 `<= 0.0`**：每帧减 `delta` 的浮点误差会剩下 1e-8 这样的正数，写 `< 0.01`。
- **游戏时钟按帧数记时刻、相减之后才除成秒**：`Player` / `SkillBook` / `Inventory` / `RunLog` 的 `_now()` 返回的是第几个物理帧，"过了多久"用 `_since(t0)` / `_span(t0, t1)`；技能冷却记的是 `{"start": 起跑的那一帧, "total": 秒}`，摆局面用 `SkillBook.set_cooldown(id, total, left)`。别改回两个 `Engine.get_physics_frames() / 60.0` 相减：两个商各自舍入，卡在边界上的那一帧（冷却刚到点、连击窗口刚过期）会差一丁点，并行跑才红出来。新加的时间比较照这个写。
- **写测试先想清楚状态在哪一帧变**：前冲跳跃落地的那一帧状态先是站立、下一帧才回到跑动，"冲刺只在跑动 / 跳跃里存在"会在那一帧把冲刺误结束。按"哪些状态里不能有它"（攻击 / 受击 / 倒地 / 起身 / 死亡 / 锁输入）写就没事。
- **三元表达式两边是数组字面量时，拼出来的是不带类型的 `Array`**：`var a: Array[Rect2] = [x, y] if c else [y]` 解析不报错，运行到那一行才报 `Trying to assign an array of type "Array" to a variable of typed "Array[Rect2]"`。要带类型的数组就 `var a: Array[Rect2] = []` 再 `append`。
- **上限不是保底**："这种怪一个房间最多 n 只"只管上限，抽不到就一只都没有；断言 `<= n` 加上"n 只的样子出现过"，别写 `== n`。
- **比出生点 / 站位的测试要先按住怪再推帧**：怪一进场景树就按全局随机数挑个方向游走，`await _step(2)` 之后才 `_pacify` 已经挪出几像素；断言贴着边界的，同一个种子连跑两遍一遍红一遍绿。`jump_to` / `build` 当场就把房间建好了，紧接着 `_pacify(main)` 再 `_step`。
- **要用 `% [...]` 填数的字符串里，百分号写成 `%%`**：`"%d% 的几率" % [n]` 运行时报 `String formatting error`，`push_warning` 的文案也一样；用正则批量补的时候别把已经是 `%%` 的再补一遍。
- **直接往某个 DB 的 `_parse()` 喂了数据，要顺手把它的 `_loaded` 置真**（`AilmentDB._loaded = true`）：不然下一次查询又去读真正的文件，坏数据被冲掉、报不出错。
- **重读配置有次序**：`SkillDB` 校验召唤物要问 `MonsterDB`，`SkillDB` / `MonsterDB` 校验 `ailment` 要问 `AilmentDB`（它又问 `CharacterDB`）。`_reset()` 之后按 `CharacterDB` → `ItemDB` → `AilmentDB` → `MonsterDB` → `DropDB` → `SkillDB` 的次序 `ensure_loaded()`。
- **属强 / 属抗的字典按属性 id 存**（`element_power["fire"]`），属性表的键是 `el_fire`：别拿键名去查字典（`get("el_fire")` 永远是 0，属强乘不上去——全套测试照样是绿的，探针量伤害才发现）。
- **人物的攻击带前冲**：量"打完了人站在哪"要按攻击之后的位置算，别拿按下之前的位置推。
- **怪物表的普攻简写有自己的一张允许键表**（`MonsterDB.ATTACK_KEYS`）：给判定段加字段时 `HIT_COMMON_KEYS` / `ATTACK_KEYS` / `SINGLE_HIT_KEYS` 几张都要加，不然只有写 `hits` 的那些招认得。
- **探针也要管收尾**：探针半路 `SCRIPT ERROR` 中断时，开头换到 `user://` 下的临时存档 / 设置文件会留在那里，跑完看一眼 `user://`、挪到 `/tmp`。写探针前先 grep 要调的函数在不在（`Inventory` 没有 `refs()`）。
- **`hit_flash.gdshader` 里要从传进来的 `COLOR` 开始算**（`vec4 c = COLOR;`，别直接取贴图）：`COLOR` 进来的时候已经是 贴图 × 画面的 `modulate`，怪物表的 `tint`、死亡 / 召唤物到时间的淡出（改的都是 `visual.modulate`）全在它里面；直接取贴图的话 `tint` 不生效、淡出也看不见。`tint` 是乘上去的（绿色乘橙色只会变暗）。
- **近身判定是放出去的东西（`Strike`），实体身上没有判定框**：看"判定窗口开没开"就看 `battle.hazards` 里有没有这个实体的 `Strike`（`_strikes_of(caster)`），别找 `entity.hitboxes`（已经没了）；`vanish()` 之后要到帧末才从登记表里注销，"还放着没有"看它的 `hitboxes` 空没空。
- **"判定窗口是空的（`to <= from`）就只播动作、不放判定"只对近身判定成立**：飞行物 / 持续区域 / 召唤物只写 `from` 不写 `to`，`Entity._tick_attack` 对它们不看窗口、到了 `from` 就放。
- **量包围盒有没有变，要量它相对脚底的形状**：出招中的前冲带着脚底（和冻住的包围盒）往前走，拿"离出发点多远"去比会把前冲算成"变宽"。
- **回溯搜索里"这一步筛什么"按层算好、当参数传下去，别放在递归里改的成员变量**：往下一层改过、退回来要重算，而"不重算"的变异是全绿的（搜索的形状让它几乎看不出来）。现在是 `_grow_one(..., guard, must_spot, ...)`：第一个长出来的房间只挨着起点房，之后的都不许（`slot > 0`），最后一个名额必须挨着留给 Boss 房的位置——没有可以过期的状态。
- **测试里比矩形先对坐标系**：障碍的 `footprint()` 是**世界坐标**，堆的范围、门内侧的留空是**房间内坐标**——直接拿它们 `intersects`，房间不在原点时永远不相交，断言是空的、变异全绿。
- **断言规则里的数，别从被测的常量里取**：`fp.intersects(p.grow(Room.PACK_CLEAR))` 跟着常量走，常量改了它也过；写死的数再加一条见证，证明这条断言不是空的。
- **区域 id 和地牢 id 是两张表**：测试里 `WorldDB.dungeon("b")`（`b` 是区域的 id）是 null，`.unlock` 就地报错、后面的测试成片红；拿不准的一段配置用 `--script` 探针单独跑一遍。
- **按改动选测试靠的是"执行过谁就依赖谁"**：测试要用什么就在自己的函数里加载（懒加载的表通过读类层面变量的函数去拿）；偶尔才走到的分支头一回没进过就不会被选，收尾的整套回归照旧要跑。
- **`--script` 探针（`extends SceneTree`）**：`_init()` 里还没有 `root`（在 `_initialize()` 里 `call_deferred` 一个协程）、没有 `get_tree()`（用 `root`）、怪物进场景树要有 `BattleSpace`、报 `SCRIPT ERROR` 后进程不退出要套 `timeout`。**别用 `--script` 去开 `main.tscn`**（autoload 没加载、走玩家真正的 `user://`）：要实例化主场景就往 `tests/` 里临时放一个 `.tscn` + `.gd` 当场景跑（连 `.gd.uid` 一起删），先把 `I18n.save_path` / `Settings.save_path` / `SaveDB.dir` / `UiWindow.save_path` 换掉，或者给进程设 `XDG_DATA_HOME`。
- **按种子摆出来的场景要固定 `rng_seed`**：摆放的顺序一变，随机数的消耗跟着变，原来"正好有 2 块障碍"的种子可能是 0 块。
- **`hud.gd` / `item_ui.gd` / `skill_ui.gd` / `character_ui.gd` 没有 `class_name`**：从这类节点身上取值推不出类型（`Cannot infer the type`），后面跟着报一串不相干的错，要写明类型（`var tm: TownMap = hud.town_map()`、`var rs: Rect2 = tm.cell_rect(...)`）。
- **`PlaceMap.build()` 原地重建之后旧场地的节点就释放了**：测试里先存下来的 `Place` 不能再用，要定义就用 `TownDB.start_town().place_at(...)`；`build()` 最后发 `place_changed`，HUD 里跟着它换的东西这时才更新。
- **已经释放的对象 `== null` 是真的**：判断在不在要 `is_instance_valid`，别拿 `== null`（`HUD._town_map.map = null` 是为了状态明确，不是一条考得到的规则）。
- **不带括号的多行条件要套括号**：GDScript 只在括号 / 方括号 / 反斜杠里续行，`if a or b` 换一行再写 `or c` 是解析错误；套上括号以后 `:=` 推不出类型，要写明 `var ok: bool = (…)`。
- **测试里的坏配置自己得先是对的**：fixture 要合格，街区之间得有对着的出口、每一块都得走得到，不然多出"出口那一边没有街区""走不到"的错；期望条数对不上就把列表打印出来逐条看，分清是 fixture 的问题还是真 bug。校验的测试照 `_town_errors` + `_missing(errors, [每句话的片段])` + `e.size()` 的写法。
- **"不认识的键报错了"不等于"没收它"**：`_check_keys` 只负责报，自己遍历的时候要跳过不认识的键；每一条"写坏了就丢 / 不收"的规则都要配一条"结果里确实没有它"的断言。
- **查询函数给的是 DB 自己的那份列表**（`TownDB.towns()`、`WorldDB.areas()` …都是 `return _xxx`）：先存下来的那份在别处 `_reset()` 之后跟着被清空——"`TownDB.towns().size() == towns.size()`"两边是同一份、恒真，个数要先记成一个 int。
- **默认值不要喂给只认 JSON 写法的校验小工具**：`BreakableDef` 的默认占地是 `Vector2`、默认颜色是 `Color`，`_size()` / `_color()` 只认 JSON 数组和 `"#rrggbb"`——不写的键跳过校验（`_size(raw["size"]) if raw.has("size") else d.size`）；`WorldDB` 的 `breakable_count` / `_count_range`、`unlock.level` 都是它：`if raw.has(...)` 再读。
- **再摆下一批可破坏物之前先等场上没东西**（`_idle_field`）：`_until` 一满足就返回时上一招的判定框还在场上、动作也没播完，会打到新摆的、下一下 `start_attack` 放不出来；被打飞到判定框边上的怪也要先清场。
- **贴着侧墙刷的怪第一帧会被自己的画面包围盒推离墙**（`Entity._clamp_x`，按精灵的宽度夹，普通障碍一样会碰上）：推完可能正好站在一个不挡路的摆设上；考"怪刷在哪儿"要在 `jump_to` 之后、走物理帧之前查。
- **截图和基线比不是逐像素确定的**：基线自己跑两遍也有对不上的（史莱姆待机帧、传送门光晕这类和真实时间有关的动画）；能说的是"差的是不是同一批"，逐张看过去都是动画相位才算是没变。
- **有显示的时候 `Control.get_local_mouse_position()` 读的是真实指针的位置**，不是最近那个事件的位置；无头模式跟着合成事件走，无头测试里对、窗口里才错。"按下那一刻鼠标指着控件上的哪一点"要按事件自己的坐标算（`panel.get_global_transform_with_canvas().affine_inverse() * mb.global_position`）；别用 `Control.make_input_local()`，它会把 `position` 再乘一遍父控件的逆变换。
- **合成事件按住鼠标的同时真实指针在窗口外面，X11 会把真实指针的位置当移动事件送进来**：窗口模式下截图 / 探针要拖东西，先把真实指针挪过去（`Input.warp_mouse(_to_window(抓取点))`），拖完再挪开。
- **Pillow 的 `ImageChops.difference(...).getbbox()` 对 RGBA 图默认只看 alpha 通道**：截图的 alpha 两边都是 255，差值的 alpha 全是 0，`getbbox()` 返回 None、全判成"一致"——先 `convert("RGB")` 再比。
- **`ConfigFile.get_value` 的默认值别给 `null`**：引擎把 `null` 当成"没给默认值"，键不在时报 `ERROR: Couldn't find the given section ... and no default was given`；给一个不会和合法值混淆的哨兵（`""`），或者先 `has_section_key`。
- **GDScript 里压缩数组是按引用传的**：`var b: PackedInt32Array = dict[key]` 之后 `b.append(...)`，`dict[key]` 也跟着变——要改先 `duplicate()`（`Settings.keys_of` 返回的就是副本）。
- **`InputMap` 里自己的动作按物理键码绑，内置的 `ui_cancel` 按键码绑**：合成的按键事件（`InputEventKey`）要同时写 `keycode` 和 `physical_keycode` 才两边都对得上；`Settings` 存的、套回 `InputMap` 的都是物理键码。
- **同一种百分比加成先加总、再乘一次**：戒指 `hp_regen +50` 和减益 `hp_regen −50` 抵消成原样，不是 1.5 × 0.5——所有走 `stats` 的键都是这一个算法，写期望值别乘两遍。
- **加一个属性键是四处一起改**：`ItemDB.STAT_INFO` 加键，文件头的说明、`ui.csv` 里它的名字（缺了报没翻）、人物窗口的行（要显示的话），改完 CSV 记得 `--import`。
- **截图比对要把基线代码也拍两遍、四份一起比**：基线自己拍两遍也有对不上的（怪物站位、掉落落点、光圈相位都跟着时机走），只拿"新的两遍都和基线不一样"当"确定的改动"会把时机差算到改动头上；拷一份仓库、用 `git show HEAD:path > 文件` 把改过的文件还原成基线再拍一遍，四份逐像素比——新的两遍在同一批像素上都变、基线自己的两遍没变，才是改动。
- **同时起跑的几份截图会一起骗人，份数要多、起跑要错开**：同一秒起跑的进程动画相位一致，"各遍都一样"是巧合；并行的窗口共用一个鼠标，靠鼠标真实位置的悬停会被别的进程挪走。各错开十几秒再拍（基线 4 份、新代码 4 份），先多拍几份再归因。
- **捡起整格的时候，地上那一格和物品栏里的是同一个对象**：`Inventory.add_stack` 把传进去的 `ItemStack` 原样放进空格（不拷贝），`Player.try_pick_up` 这时不能再让 `GroundItem.take()` 去减数量（物品栏里那一件跟着变少，甚至归零）；整个捡起来走 `GroundItem.remove()`，只捡走一部分（地上还剩几个）才 `take`。
- **磨损别发 `changed`**：只是磨几下发 `worn`（Game 记一笔要存、开着的提示框重写那一行），磨到 0 才另发 `changed`（属性从此不算它了）；测试里"改大属性、再发一次 `changed` 让人物重算"的地方很多，磨损也发的话那些数会被重算掉。
- **字典比较里 `0` 和 `0.0` 不相等**：`{"durability": 0} == {"durability": 0.0}` 是 false；断言里的字面量要和存进去的是同一个类型：耐久是 float，`count` / `plus` 是 int。
- **"剩下的时间不比新的短就没效果"只在同一帧里成立**：增益 / 免疫的钟从下一帧起就在走，等两帧再喝第二瓶剩下的已经比一瓶短了——考"没效果不消耗"要在同一帧里连着用（`_test_consumables`），中间别 `await`。
- **两个 DB 互相要对方的数据（任务表 ↔ 世界地图）**：`world.json` 的 `unlock.quests` 指任务、任务的目标指地牢，谁也不依赖谁——靠 `WorldDB._link_unlocks` → `QuestDB.drop_unknown_quests` / `QuestDB.pull_world` 事后核对。测试里两个都 `_reset` 过就先 `WorldDB.ensure_loaded()` 再 `QuestDB.ensure_loaded()`；单独调了 `QuestDB._parse` 要自己调 `pull_world`。
- **信号参数是带类型的数组时，`emit` 不能直接给数组字面量**（`Cannot convert argument 1 from Array to Array`）——先赋给一个带类型的变量再 emit（处理函数不会被调用）。
- **坏配置表里每一处错要放在只错这一处的条目上**：特性表的坏表里重名的 `c` 自己就是"没写效果"的（先被扔掉）、"id 重复"那条规则从没考到——条目先被别的原因扔掉，后面的规则就不走了。
- **HUD 的横幅是排队的**：`hud.queue_banner` 的那一句要等前面的淡掉才轮到——先考飘字，再 `_until` 横幅的文字。
- **`RoomEvent._ready` 的覆盖不能删**：它是给场景文件里排在 BattleSpace 前面的障碍补登记的（删掉后 `Obstacle._ready` 直接跑、治疗之泉也被登记成了地形）。
- **带类型的参数接不了已释放的对象**：`Game._near_keeper()` 可能拿到随房间释放了的商人——先 `is_instance_valid` 再传。
- **窗口被别的窗口盖住的时候，开着垂直同步的窗口模式每帧要等 1001 毫秒**（看着像"越跑越慢"，其实是每帧 1 秒）——和 Spine 的运行库无关。截图命令本来就带着 `--disable-vsync`，别的要跑得久的窗口模式命令也带上；无头运行不受影响。
- **每日任务的重置日按时区算**：`ahead` = `Time.get_unix_time_from_datetime_dict(Time.get_datetime_dict_from_system())` − `get_unix_time_from_system()`（东八区 +28800）、归到整分，符号别反；测试喂固定的时间要喂真的 Unix 秒，并留一项不依赖日期的真时钟检查。
- **换了自定义的鼠标指针之后，退出前要换回默认的**：`Input.set_custom_mouse_cursor(图)` 之后引擎一直拿着那张纹理、退出时不放开，日志报 `Texture with GL ID … leaked`——`UiKit.drop_cursor()` 放在 `Sound.quit` 里。
- **跑测试之前先做一遍语法检查**：脚本解析错了 `godot` 不退出、等到超时，`--check-only --script` 看不见 autoload（`Sound` 是 `Identifier not found`，不算错）——把带 `Sound` 的那几行滤掉再判断；`/tmp` 是内存盘，给日志封顶（`| head -c 60000000`）。
- **同义反复的断言抓不住变异**：拿被测函数自己的输出去比（陷阱的范围拿 `area()` 回头去比）恒成立——要考"摆上去的位置对不对"，拿一块事先量好的地去比。
- **`pkill -f` / `pgrep -f` 的模式别出现在自己的命令行里**：跑 `pkill -f "res://tests/run_tests.tscn"` 会先把自己的 shell 杀了，后面的命令什么都没跑、看着还像正常结束——限时用 `timeout 300 godot …`，等后台的看输出文件，别按进程名杀。
- **新加一组 `--part=` 的镜头要同时接进 `_run()` 和 `_run_part()`**：只接了后者的话单拍那一组有、全量拍没有。新代码的张数应该 = 基线的 + 新加的，拍完先数一下。
- **"到点清理"别拿 `== 0` 判**：每个物理帧减一个 1/60，减过了 0 就是负的、`== 0` 永远清不掉——清理写 `left <= 0.0`，只清定时的（`total >= 0.0`，一直有的 `left` 是负数）；再补一条"正好剩 0 也算到点"的边界断言（`_tick_shields(1.0)` 走完剩 0.0）。
- **加了职业 / 技能（或者别的测试数据）要跑全套，别只跑新加的测试**：老断言写死了个数（职业数、技能树的格子数、基础职业的顺序），只跑新加的是绿的、全套才红。
- **归因之前先把基线和基线比一遍**：按墙钟时间走的东西（选中的地牢那一圈呼吸的金框）每张都差同样的像素、看着像稳定的差，两份基线之间也是这个数。
- **几份测试 / 截图并行跑要各用自己的 `user://`**：设置、存档、窗口的位置都记在 `user://` 里（`user://tests_*`），同一个项目的两份拷贝同时跑会互相改这些文件、出一些时有时无的红。给每份拷贝一个自己的 `XDG_DATA_HOME`（`user://` 在它下面），别光靠拷贝目录。
- **手工排版的 JSON（一行一条）不能重新序列化**：`json.dump` 会把格式全打乱、diff 里一屏都是。改数字用脚本按原来的写法就地替换，改完 `json.loads` 一遍。
- **`get_viewport().get_texture().get_size()` 报的不是窗口的像素尺寸**（1920 x 1080 的窗口里报 2880 x 1620）：要换算"一个逻辑像素是几个屏幕像素"问 `DisplayServer.window_get_size()`，再除以 `get_viewport().get_visible_rect().size`。
- **新加的截图两遍不一样，先查这几样**：怪先逛了——`jump_to` 之后先 `_pacify` 再推帧；待机动画按真实时间走——`_hold_still` 让它停在第一帧；鼠标停在快捷栏的一格上、悬停的框时有时无——`Input.warp_mouse` 挪到什么都没有的地方；掉出来的东西撒在哪儿是随机的——拍之前把 `GroundDrop` 收掉。
- **全绿、可是日志末尾有"泄漏"的警告 = 有节点没释放**。找是哪个测试：在 `_run` 里每个测试之后打一遍 `Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)`，看哪一步之后涨了不回来，再在那个测试里多打几处定位（`--verbose` 的 `Leaked instance` 只看得出类型）；先拿提交的那一份在拷贝里跑一遍对比，确认是不是这一轮带来的。
- **调里面带 `await` 的辅助函数要 `await`**：不写 `await` 时它跑到第一个 `await` 就把控制权交回去、后半段还在跑（`SCRIPT ERROR: … (previously freed) is not a subclass of the expected argument class`）；语法检查查不出这个（调用协程不写 `await` 不报错）——截图跑完先看日志里有没有 `SCRIPT ERROR`，改过的镜头逐张看一眼。
- **`Callable.bind` 的参数接在参数表的末尾**：`parse_shields(…, _shield_amount.bind(def.max_rank))` 调到的是 `_shield_amount(v, where, max_rank)`；写成 `(max_rank, v, where)` 报的是 `Cannot convert argument 1 from Array to int`。
- **"这一下算不算护盾挡着的"要在扣盾之前判**：`Entity.take_hit` 的 `_absorb` 会当场打碎盾——受击反应（`_unmoved_by`，先存成 `shielded`）、减益 / 控制类异常（`BattleSpace._resolve` 在 `take_hit` 之前记下 `shield_against`）都靠这个顺序；陷阱不走 `_resolve`，`take_trap_hit` 里自己吸收。
- **贴右边缘、宽度会变的控件别用"锚点在右边 + `GROW_DIRECTION_BEGIN`"**（4.7.2 里 `size = …` 还是往右长、右边缘跑出屏幕）：每帧直接摆 `position`（`HUD._place_combo`）。
- **对已释放的节点调 `free()`，整个进程段错误**（signal 11、退出码 134、日志只有一串 FAIL、没有汇总行；别的方法只是报错、中断协程）。拿着的节点过几帧再用之前先想它是不是没了：收东西用 `_clear_breakables`，读字段先 `is_instance_valid`。
- **街区按配置顺序一个压一个地画**：排在正上方那个街区之后的街区（南街 / 烬门坊 / 荒门坊）里，立着的东西顶不能伸出屏幕上沿（`_test_town_gates` 盯着）。
- **城镇里大方块的纵深别压着开局站的那一排和扔东西的落点**：改了 `towns.json` 的大方块 / 摆设先跑 `_test_town` / `_test_town_gates` / `_test_drops_ui`。
- **出小物件用拼图，切之前先量空隙**：一次调用出一张透明底的图排几个，按全透明的列 / 行切——还是一张图，不算批量。空隙不一定在画布一半处，切前把每行 / 每列有没有不透明像素数一遍。切出的交给 `tools/fit_sprite.py` 落盘（只缩不放）。
- **2K 上限按总像素算，正方形最大 1920 x 1920**（2048 x 2048 超了，`tools/ark_image.py` 发请求前拦下、不占额度）。**被接口拒的占一次额度**（台账发之前写）：别写枪械的词（步枪 / 枪管 / 枪口 → 喷射器 / 铜管 / 管口），"吸盘 + 一圈圈牙齿"也一样。
- **接口还有第二种拒法：出完图才判输出**：HTTP 400、`OutputImageSensitiveContentDetected.PolicyViolation`，同样占额度。带着怪物拼图（点名的一组 + 游戏名字，或拿它当参考）时出过；只去名字不够，去掉参考、按文字写就过了。之后的提示词带自己出的图当参考、不写厂家和游戏的名字。
- **改了 `.import` 的导入参数（如 `mipmaps/generate`）Godot 不会重新导入**：`.godot/imported/` 里缓存照旧。把 `path=` 指的那份（`.ctex`）和旁边 `.md5` 删掉再 `--import`。`CompressedTexture2D.has_mipmaps()` 不能拿它判断（带着 mipmap 也一直 false）。
- **`JSON.parse_string("1e999")` 读出来是 `inf`**（`NaN` / `Infinity` 这种写法才是 null）：校验配置里的数连同 `is_finite` 一起看——`INF > 0` 是真的，只比大小会把无穷大收下（`DigitDB._number`）。
- **无头模式里导入过的图照样读得出**（`load()` 拿到 `CompressedTexture2D`，`get_width()` / `get_height()` / `get_image()` 都能用）：测试造假图往 `Art._textures` 缓存塞 `ImageTexture`（键是 `res://probe…/N.png` 这种路径），用完擦掉，不用真有文件。
- **CSV 一格里有半角逗号整格要加引号**：`FileAccess.get_csv_line` 按逗号切——没引号后半句跑到 `?plural` 列里：`I18n.f` 报 `String formatting error: not all arguments converted`、中文剩半句。照英文那几句的写法加引号。
- **`/tmp` 是内存盘，重启就清空**：会话留下的 `/tmp/sam_tNN` 会攒着，剩几个 G 时再拷仓库就 `Disk quota exceeded`——大的拷贝放 `~/.cache/sam_tNN`（`/tmp/sam_tNN` 留软链让旧路径有效），出图 / 台账这类要归档的东西当场写到磁盘上；**别的任务的目录清不清理问用户，别自己删**。
- **摆"召唤物跟着人物走"的断言 / 镜头要走真的召唤路径**：`MonsterDB.spawn` 直接放出来的召唤物不在人物这边（`team` 还是怪物的），用 `player._release(段)`（→ `Summon.call_`），场上先 `_clear_field`。
- **挂在 Resource 上的自定义类型也得是 `Resource`**：`AttackDef` 上面 `@export` 得出去的只有 Resource——`HitArea` 写成 `RefCounted` 的子类时 `@export var area: HitArea` 解析不过。每一块是定死的数据，复制 `AttackDef` 时几份共用、不改它。
- **怪物的招打不着怪物**（`BattleSpace._resolve` 跳过同队的）：测试里出招的用人物（`Hitbox.new(player, def)` + `battle._resolve`）；刚生成 / 挪过的怪包围盒要走一帧才跟上，挪完当场 `_sync_visual()` + `_update_bounds()`。
- **房间是走进去才刷怪的**：临时换刷怪表要等进了那间房（`jump_to` + 走两帧）再读回去——进地牢就读回去那间房刷的还是真的表。`_test_quests_battle` / `_test_picture_world` 都是进房后再还原。
- **截图脚本里上一张的场景不散场，画在界面层上的东西会留到下一张**：怪物头顶的名字牌画在 HUD 那一层上，上一张拍完没有 `_drop`，下一张就叠着它的名字牌（看着像乱码）。每组拍完 `_drop(main)`。
- **画面节点建出来了不等于还在画**：`ArtNode.is_showing()` 不能只看状态，还要看 `is_visible_in_tree()`——一次性特效播完是 `visible = false`、不释放，只看状态的话窗口比特效长的时间占位不回来。`ArtNode.one` 建的状态名是 `""`，别拿 `_state != ""` 当"有没有画面"。
- **`_draw` 在无头模式下不跑，画不画的规则要从 `_draw` 里拿出来**：挪成有名字的 `Hazard.draws_placeholder()`，测试直接考它——写在 `_draw` 开头的守卫变异了也不红（没有渲染，`_draw` 根本不被调）；同类的 `SkillFx` 自己 `queue_free()` 的那条，要有"不挂在 ArtNode 下面的特效放开之后自己会没"的断言盯着。
- **测试里直接 spawn 的假人不在 `room.monsters` 里，清场要扫 `battle.entities`**：连 `battle.hazards` 一起清（上一个场景的判定段 `Strike` 在出招的人顿帧里停着，新假人放下又活过来打到它）——清场走 `_clear_field`，再走两帧。
- **全局的随机数在截图脚本里是连着用的，带几率的规则会让老镜头不稳**：战斗的掷骰全是 `randf()`（全局的），前面的场景受真实时间影响、两遍消耗不一样多——新加靠几率的规则时，老镜头出手之前用 `_pin_random(种子)` 定一下；新开的组每个场景建好就 `seed`。
- **测试 / 截图里 `_mouse_move` / `_mouse_click` 传的是画布坐标**：给控件自己 `get_global_rect().get_center()` 就行，别套 `_to_window`（那是 `Input.warp_mouse` 用的窗口坐标），套了点偏一格、点到藏着的按钮上。关窗口用 `_press("ui_cancel")`，别点 Back（上一步点过的按钮可能已藏了）。
- **测试和变异检查别放后台跑**：后台的 `godot --headless … run_tests.tscn` 在这台机器上会被拖住、看着像全挂了——前台跑、输出重定向到日志文件再另开命令看（管道接 `cut` 会缓冲）；一轮超过 10 分钟按前缀分块。
- **给 `AttackDef.make` 传 `visual` 要先过 `Art.parse`**：直接塞 `{"scene": …}`，`Art.build` 取不到 `kind` 是脚本错误（出错的是测试函数自己的语句，后面的测试都不跑）——写 `Art.parse({"scene": 路径}, "名字", func(_m: String) -> void: pass, [], "center")`。
- **取消点 / 时长正好落在帧边界上会晚一帧**：攻击时间一帧帧加出来，12 × (1 / 60) 比 0.2 小一点点——断言用 `_until` 等状态变了再数帧（给个范围），别数死帧数；探针的值别落在边界上（0.21 不用 0.2）。
- **临时加的调试代码要连登记一起删**：留在整套名单里，整套的数就多 1 项——提交前 `grep` 一遍 `_dbg` / `PRINT` / `TRACE` 之类的记号。
- **`cancel_attack()` 不换状态**：调它的人自己拨状态（受击 / 倒地 / 死亡 / 重生 / 接下一段）——忘了就同一帧去读已经清掉的那一招（`SCRIPT ERROR`）；`expire()` 现在拨回站立。
- **GDScript 的 lambda 捕获的是值的拷贝**：在 lambda 里给捕获的局部变量赋值外面看不到（数组可以——共享引用），要往外带数就用数组；捕获的对象释放了再触发就是 `Lambda capture at index 0 was freed`——用完要 `disconnect`。
- **静态类型的变量里存着已经释放的对象，调它的方法 = 引擎段错误**：整个无头进程带着 signal 11 退出（日志里是 `handle_crash`），可能过几帧才崩、看不出是谁——"房间没了之后"要用的先记下再换房间（`jump_to` 之前的 `moved != null` 之类）；只判断在不在用 `is_instance_valid(x)`，读属性前先 `is_instance_valid(x) and …`（传给要 `Node` 的函数前也要看，`_until_freed` 收到已释放的报类型错）。
- **`AttackDef.make({"box": [x, y, w, h]})` 不会把数组转成 `Rect2`**：那一项被悄悄丢掉、留着默认的框，判定框比想的大——要传 `Rect2(...)`。
- **按真实时间走的东西在截图 / 测试里定不下来**：补间（`create_tween`）停不住某一条——要停得住的别用补间（淡出按物理帧走，`Summoned._physics_process`）。
- **尸体默认 0.8 秒后淡掉**（`Entity.die` 是补间）：要留尸体就 `auto_free_on_death = false`。
- **`Resource.duplicate()` 不复制没写 `@export` 的脚本变量**：`AttackDef` 新加的字段都要 `@export`（`skill_level` / `damage_step` / `buff_steps`……），不然 `copy_all()` 出来的副本是默认值、丢了等级和成对的数值。
- **按几率的东西别只用统计断言**："40 次里出了 10 ~ 30 次"两头都漏——用种子定死的一掷（`seed(k)` 先看 `randf()` 出什么，再 `seed(k)` 重新走一遍）断言"掷不过就是不过、之后不重掷"。
- **`_until` 等不到不报错**（截图脚本）：只返回 false、接着往下拍——站位没摆对（怪在人物的斜下方，招的纵深够不着）时图上什么都没有、日志干净，拍完必须看图。
- **怪出招 / 上增益的那一下要定住就关它的物理帧**：`m.set_physics_process(false)`——姿势、动作计时、增益的秒数都停在这一刻；别用 `anim.pause()`（出招中的怪下一帧换状态又播起来）。
- **四份截图要 14 分钟，脱离会话跑**：`setsid nohup bash run_caps.sh &`，进度写进状态文件再看——后台命令有 10 分钟的上限。
- **截图脚本每组开头先把鼠标挪开**（`Input.warp_mouse` 到屏幕底下）：鼠标一开始停在窗口正中，正好是怪的包围盒，名字牌冒不冒看运气。
- **基线的 worktree 里没有 Spine 的运行库**（不入库，拍出来 71 那一组会跳过）：从真仓库把 `addons/spine_godot/` 拷进去。
- **工作区里有别的会话没提交的改动时，提交只暂存自己的**：AGENTS.md 从 `git show HEAD:AGENTS.md` 出发套上自己的改动（`patch` 到 HEAD 那份上），`git hash-object -w` + `git update-index --cacheinfo` 进暂存区（`git add` 会把别人的也带上）；别的文件只 `git add` 自己改的那几个。
- **观察 5 分钟的时候自己别动仓库**：`git status` / `git diff` 会建 `.git/index.lock`，目录时间戳跟着变，`find -newer` 就算成"仓库在变"——观察期间只读，git 用 `--no-optional-locks`（或 `GIT_OPTIONAL_LOCKS=0`），查变动只看文件（`-type f`）、不看目录时间戳；看到"变了"先列出变的是哪些文件。
- **要让怪真的放出飞行物 / 持续区域**：`m.start_attack(m.skills[i])`，再等 `hit_landed`——直接调 `_land_hit` / `Strike.open` 是按近身判定放的，飞行物的段只写 `from`、窗口是 0，打不着人。
- **接手别人做到一半的任务，先跑一遍整套、看日志干不干净**（失败数 0 不代表日志干净）。
- **Read 工具看同名改写过的图会给出上一份**：重拍之后看到还是改之前的样子——核对重拍的结果，拷一个新文件名再看。
- **着色器语言的几处脾气**（`assets/shaders/fx/`）：`fragment()` 里不能 `return`——早退写成 `if (…) { … }`；没有 `lerp`，用 `mix`；只有 C 写法的三目 `a ? b : c`；`pow` 的底数不能是负的（出来的像素是黑的 / 脏的），先 `clamp` 或换多项式；开头写 `COLOR = vec4(0.0)` 再往上叠没用——每层叠进同一个累加量（`over`）、最后写一次 `COLOR`；`source_color` 传进来就是配置的那个颜色（不多转一遍 sRGB）。
- **无头模式不编译着色器**：`SHADER ERROR` 只在有窗口的运行里报——每遍截图的日志都要 `grep "SHADER ERROR"`；无头下 `Shader.get_shader_uniform_list()` 能拿到名字和类型、默认值报不出来（没设过的 `get_shader_parameter` 是 null），从代码里读（`_uniform_float` 用正则）；`.gdshaderinc` 是 `ShaderInclude`、不是 `Shader`。
- **场景里的材质是共用的：每个实例自己复制一份**：同一个特效场景实例化三次，`MeshInstance2D.material` 是同一个 `ShaderMaterial`、写 t 三份走同一个时间——`SkillFx._collect` 进树时 `duplicate()` 再挂回去，只写自己那份。
- **在 worktree 里导入会顺手改一批 `.import`、新着色器会多出 `.uid`**：`godot --headless --import` 跑过之后会有一批 `*.png.import` 被加默认键，不是这次改的——提交前 `git checkout -- '*.import'` 还回去；新着色器 / include 的 `.uid`（入库的）要一起提交。
- **GDScript 没有元组**：`"%s" % (a, b)` 是解析错误，要写 `% [a, b]`；字面的百分号写 `%%`。
- **落地之前先 `git fetch`、看一眼 `main` 有没有往前走**：别的会话推了就 `git rebase main`（`tests/capture.gd` 的截图说明容易冲突，两组挨着的说明两段都留着），在新基线上把整套测试 / 截图重跑一遍。
- **嵌套类里的静态函数要用外层类的名字调**：`CharacterDB.ShieldSpec` 的方法里写 `_fixed(1.0)` 报 `Function "_fixed()" not found in base self`——写成 `CharacterDB._fixed(1.0)`。
- **翻译表的"每一行都要在脚本里以 `"键"` 的字面出现"是按字面找的**：拼出来的键不算，整句的行留着就成了没人用的行——整句拆成几行短的，老写法的提示框拼出来一个字不变。
- **观察仓库 5 分钟的时候，别的会话在自己的 worktree 里干活不算"变动"**：拿 `find . -mmin -6`、`git rev-parse HEAD`、`git for-each-ref`、`git status` 核对主目录，那个 worktree 不去碰；两边共用显示和鼠标，悬停的镜头不稳就多拍几遍；根目录留一个 `.zcode_heartbeat_*`（每 45 秒改一次、自己会停），做完删掉。
- **穿上装备 / 学了技能都会重算能力，`max_hp` 按等级回去了**：5000 血要在穿完之后再拨。
- **定时任务的两个会话撞上：领取的那个断了，心跳还在跳**：断了的心跳每 45 秒改一次 `.zcode_heartbeat_*`、6 小时才自己停——先看缓存目录（`~/.cache/sam_t<任务号>/`）最后写过什么，观察 5 分钟只有心跳在变就停掉心跳、起自己的；留下的补丁和测试源文件能用，但拼进 `run_tests.gd` 之后那份才是唯一的来源。
- **有类型的数组用 `Object.set()` 塞不进去，静默留空**：`def.set("elements", [1, 2])` 对 `Array[Element]` 不报错也不生效——要 `own.assign(…)`（`AttackDef.make` 这么写）。
- **仓库是公开的，脚本里别把这台机器的绝对路径当默认值写进去**（用户定的规矩）：本机路径走参数 / 环境变量（`SD_CLI` / `ANIM_MODEL` / `QWEN_MODEL_DIR`），没给就拒绝，测试里指向替身，个人路径的文档放 Obsidian；提交之前 `git grep -n "/home/"` 一遍 `tools/` 和新加的文件。
- **控件进了场景树之后要铺满父节点，用 `set_anchors_and_offsets_preset`**：树里 `set_anchors_preset(PRESET_FULL_RECT)` 的偏移量被算成正好抵消、控件 0 宽——建完就进树的用带 offsets 的那一个，测试断言 `get_global_rect()` 等于一屏。
- **`dict.get(key, []) is Array` 在键不存在时也是 true**：老存档没有这个键也成立、往下读到 null——要判键在不在（`data.get(key) is Array`）；`String == bool` 也是运行时错误，判类型再比。
- **单拍的 `--part=` 别靠前面留下的状态**：`Game.dev_mode` 是静态的，被前面的组关了之后单拍一开场它还开着——新的一组把自己的状态摆齐：`Game.dev_mode = false`；别用 `set_panels_hidden(true)`——它把城镇小地图也收了。

### 变异检查

- **新规则写完做一遍变异检查**：逐个把关键规则改坏一处（默认值、分支条件、少调一个函数……），跑测试看有没有红，再按字节还原（改之前留副本、还原后比对内容）。**测试全绿不等于考到了**：新规则的每一条分支、每一个"可以"（并列也算）都要有一项测试"出现过"——写清单之前先对着分支列一遍"这一条哪个测试摆过"。
- **清单**（`make_mut<任务号>.py`，放在 `~/.cache/sam_t<任务号>/`）每条写明原文、替换串和点名的测试（这个功能的新测试 + 进到被改函数的老测试——在主目录里改一下那一处、`python3 tools/run_tests.py --affected --dry-run` 列出来的就是；点名要对，`ArtFx.parse` 的检查在 `_test_art` 里，点名成 `_test_fx` 等于没跑）。**原文照着文件抄、对着定稿的代码**：别凭印象数缩进（用 python 把那一行的 `repr()` 打出来照着抄）；去掉行尾注释再比，同文件里出现两处的句子连上下文一起拿（`if _use_move(foe):` 有两处，块里多带一行才分开；块从 `if` 起整块拿，第一行要挑独一份的）；一条变异改同一个文件的两处时要叠在一起（每一处从上一处的结果上接着改，不然第二处把第一处盖掉、是假的绿）。代码定稿之前又动过，`old` 就对不上——`PATCH-FAIL` / `NOMATCH` / `PATTERN x0` 都是没跑，不算红也不算绿；`Read` 工具拿到的内容可能是旧的，以 `git diff` / `grep` 的输出为准。开跑前先干跑核对每条原文正好出现一次（0 条对不上），每处在一份拷贝上看一眼 diff。
- **变异别写成解析错误**（解析错的进程不退出、刷屏到超时，算灰不算红）：删整行连行首的 Tab 一起删；删 `if` 的身子换成 `pass`；`else:` 留着、把报错换成 `pass`；删带缩进的 `if …:` 整句时模式串从行首 Tab 开始带全；替换串别把行尾的冒号带走；替换完别留下空的循环体 / 空分支。跑之前让脚本把"一条断言都没跑"单独算一类（输出里有 `Parse Error` 算灰），人工看一眼。变异脚本的 `function_span`：def 那行剩下的半行不算正文，范围从 def 下一行起算；同名函数（`hud.gd` 里好几个类都有 `_process` / `_draw`）要能选第几个（最后类里取 -1）。按起止标记删一段时起点别带上要保留的那一行（先打印一遍要删的原文核对）；按编号改条目的脚本，条目的结尾是"以三个单引号开头、以 `),` 结尾"的那一行。改坏文件的脚本先算出改坏的内容、再打开文件写（`open(path, "w").write(apply(...))` 是先截空文件，`apply` 抛错时文件已经是空的了）。补断言的补丁脚本，锚点从文件里原样取（手打会错，一处对不上整个补丁不写）；补丁文本坏了就解析不过、Godot 不退出——写完先单独语法检查（`--only=` 一个不存在的名字）。
- **变异自己会写错、也会等价**：想改坏"不校验"却只换了函数最后一行的 `return`，校验在上面那个 `if` 里没动——要把那个 `if` 的条件改掉；GDScript 里 `bool(x)` 不是转换、`"yes" != false` 也不合法（"什么都当成 true"写成 `str(x) != "false"`）；被大家依赖的脚本解析错时每次 `ensure_loaded()` 都刷一行、停不下来，列之前对着签名看一眼。绿了的先看变异本身是不是等价，再看测试；等价的换成能分得出的写法重跑（如列表"露出的一截"算 8 行和算全部行数，要看中间的行才分得出），别只写"等价认了"；连着脚本报错的红先看是不是变异那一行。
- **怎么跑**：在仓库的拷贝上跑（`rsync` 一份，不带 `.git`），**拷贝、输出、`XDG_DATA_HOME` 都放 `~/.cache/sam_tN/`**——`/tmp` 是内存盘（tmpfs），碰上刷屏的日志会把内存吃光（连 fork 都失败）。每处只跑点名的测试、带超时（`timeout 60` 够了；刷屏的那种超时 120 秒按进程组杀，输出直接写文件、只读头尾）；几份拷贝并行，**拷贝的目录按进程编号、别按第几条变异**（同一个拷贝上不能两条变异同时跑，每个拷贝一个线程）；**每一处开跑前把 `scripts/` `tests/` `data/` 全部重拷一遍**（测试的文件也要重拷：拷贝是上一轮开的，中间补的断言没跟上去这轮就白跑），每轮开头 `rsync --delete`；每份拷贝一个自己的 `XDG_DATA_HOME`（`ud<k>`——两套整套测试不能并排跑在同一个 user 数据目录下，存档、设置、窗口的位置都在 `user://tests_*` 下，会互相改、四百多条连着红），没隔离的拷贝和真仓库共用 `user://tests_save`、别同时跑测试（截图用 `capture_save`，可以并行）；拷贝里别改 `config/name`（选人界面的标题读它，`TITLE:` 那几条会假红）；对照（什么都不改）必须是 GREEN，它的项数 / 秒数不对就先停（空参数就是"不筛"，对照跑了整套）。每一处跑完核对沙盒里的文件和仓库一样，一轮跑完 `git status` 看被变异的文件都读回来了；被打断的那一轮别接着跑剩下的，重跑整轮。**跑的时候别改仓库里的文件**（脚本每条跑完按字节还原，中途的修改会被还原盖掉；要读代码从 `git` 取或先拷快照）。后台任务串在清单生成之后（`python3 make_mut.py …` `&&` `python3 mutate.py … &`，或先生成、看打印的条数再开）；等它结束看输出文件末尾有没有 `=== <轮次>: N mutations … ===` 那一行（`pgrep -f` / `pkill -f` 的模式会匹配到自己这条命令）；停掉它要确认 python 进程不在了（外层 shell 停了 python 和它起的 godot 还在，按 PID 杀、`ps` 确认，不然两个进程往同一批拷贝里写）；每轮的日志放不同的目录（`mut_s*.log` 会连作废的日志一起匹配上）；先只跑和这次改动相关的几个测试（`--only=`）、还绿的再跑整套。
- **怎么判**：判定不能只看失败数——"失败数 > 0、出现 `SCRIPT ERROR`、检查数比干净的那份少"都算红，没跑出汇总行的不算红过（"有汇总行、没 FAIL、但有 SCRIPT ERROR"也算红）。测试函数中途 `SCRIPT ERROR` 会静默截断后面的检查（失败数 0）；**被调函数里出了运行时的脚本错误，调用它的测试不停、拿到的是返回类型的默认值**（`-> bool` 是 false、`-> int` 是 0、`-> Array` 是空数组、`Variant` 是 null）——断言在规则坏到报错时反而过，只有日志看得出来。带 `(script error)` 的红要翻日志看是哪一种：去掉判空的空引用是运行时的红、认下来；变异自己写坏了（解析错误）什么都没考——整份脚本读不上时日志第一行是 `Could not parse global class`，重写、单独补跑。到时间没退的进程看 stderr：带着 `SCRIPT ERROR` / `ERROR` 的超时算红，一个字没有才算灰（`subprocess.TimeoutExpired` 的 `e.stdout` / `e.stderr` 都要读）。
- **测试里先判空、别直接取键**（红得才干净）：`dict["key"]` 在变异之后是脚本报错不是断言红——用 `.get` / `has()`；对 DB 的常量字典直接取下标（`ItemDB.STAT_INFO["hp_regen"]`）是解析脚本的时候就取的，键没了整份 `run_tests.gd` 解析不过、一项都没跑——先接出来（`var stat_info: Dictionary = ItemDB.STAT_INFO`）再 `.get`，加 `has()` 也挡不住；写断言别在实参里直接取下标 / 取键（`copy.affixes[0]["value"]`），先看形状（`size()`、`is`）再取；红得不干净的把测试改成先判空再取值、开头先判"带没带上骨架"、没带上就记一条失败收场；补了断言要在"最终的那一份"上重跑才算补上（考"从 A 读到 B"的每一步起点都要真的在 A）。
- **没红的分三类**：① **规则写多了**（条件在别的规矩之下永远成立、两头都清互相遮着：永远碰不到的上限（`KEEP_MAX`）、量不出差别的预筛、用不上的重算、能从别的规则推出来的重复检查）——绿的先问"有没有输入走得到它"，走不到就删 / 并代码，别硬补一条只为让它红的断言；② **测试没摆到**——回去看测试为什么没考到，别只补断言（常见的：兜底 / 重置只在某种输入下起作用；随机抽签碰巧抽对，用种子定死或连着考很多回；考"不动"的探针自己就不动，要让同一个东西在别的条件下动得起来）；③ **等价变异 / 到不了的分支 / 只省时间的剪枝 / 只影响画面的**——认下，不进清单，理由记在清单脚本的文件头（要么把规则简化到测试考得到的程度）。

### 定时任务 / 被打断的会话

- **定时任务接手"进行中"的任务之前先看清仓库为什么变了**：领取了任务的那个会话断了之后，它留下的心跳脚本（每 45 秒改一次 `.zcode_heartbeat_*`）还在跑，"观察 5 分钟看代码仓库有没有变动"会把不相干的变动也算进去。先用 `find . -newer … -mmin -6` 之类列出变的是哪些文件：只有心跳 / 临时文件的，再去查那个会话是不是还活着（它的日志末尾是不是额度用尽的报错、有没有在跑的进程），确认断了才停掉心跳、接着做；变的是代码 / 数据 / 测试的，才是真的有人在做，照规则停手。
- **会话被打断过之后，接着做之前先核对现场**：后台跑着的变异检查可能已经死了（日志的个数对不上清单、`pgrep -f mutate.py` 里没有 python 进程），拷贝里留着上一个变异；截图的基线还在不在；硬盘上的代码和自己记得的对不对（以 `git diff` 为准）。别接着跑剩下的——重跑整轮。**`~/.cache/sam_t<任务号>/` 里上一个会话留下的东西先翻一遍**：变异清单（`make_mut<任务号>.py` / `mutations.json`，可能备好了没跑）、记录的草稿（带着占位符）、基线截图和各遍的日志都在那里——清单对着现在的代码干跑一遍（原文正好出现一次）就能接着用，草稿里的数要按合并后的树重测。同一个仓库里同时开着另一个会话的时候，那一边照"观察 5 分钟"的规则看到仓库在变会自己停手，这边照常做完、提交推送即可。
