class_name RunLog
extends RefCounted
## 一趟地牢的记录(通关结算画面用): 进地牢的时候 Game 开一份, 通关时拿它结算。纯数据, 不依赖场景节点。
## 记的是"这一趟拿到了什么":
##   - 经验: 人物每得一次经验记一笔(Player.exp_gained), 等级差打折 / 难度倍率都算完之后的数
##   - 战利品: 捡起来的怪物掉落(Player.loot_picked), 同一种东西并成一行、按第一次捡到的先后排;
##     人物自己从物品栏扔出去再捡回来的不算
##   - 金币: 在地里捡起来的金币(Player.gold_picked); 回城以后卖东西赚的不算
##   - 用时: 从进地牢到清空 Boss 房那一刻(物理帧的钟, 见 _now), 通关之后停表
## 通关以后人物还能在地牢里走动、捡东西: 记录接着记, 每次改动发 changed, 结算画面跟着变。
## 什么时候换一份新的(再打一次 / 换地点 / 地牢原地重新 build)是 Game 的事

## 仅记录本次温室旅程中是否翻过值班簿，不往背包或存档塞任务道具。
var read_ledger := false
## 评分与通关用时同时锁定，之后拾取的战利品仍可更新。
var rating := CombatRating.new()
## 地牢开局的最佳值快照、追踪目标、通关时的三项实绩和本趟成功的挑战。
var previous := {}
var tracked := ""
var result := {}
var medals: Array[String] = []
## 通关时直接入匣的珠宝收据，和后来捡到的战利品分开显示。
var jewel := {}

signal changed

var def: GameData.DungeonDef
## 这一带的难度; 没带难度的(测试 / 截图直接进地牢)是 null
var difficulty: GameData.DifficultyDef
## 进地牢时人物的等级: 结算上写"从几级升到几级"
var level_from := 1
## 这一带一共得了多少经验
var exp := 0
## 这一趟捡了多少金币
var gold := 0
## 捡起来的战利品: 物品 id -> 个数(字典按第一次捡到的先后排)
var loot: Dictionary = {}
## 本趟装备逐件记实物，和上面按名称合计的收获并存。去向只是一张收据，不能凭它认领背包中的同名物品。
var gear: Array[ItemStack] = []
var _history := {}
## 起跑 / 通关的时刻记的是第几个物理帧(见 _now), 相减之后才除成秒
var started_at := 0.0
## 通关的那一帧; 还没通关是 -1
var cleared_at := -1.0

func _init(p_def: GameData.DungeonDef, p_difficulty: GameData.DifficultyDef, p_level: int) -> void:
	def = p_def
	difficulty = p_difficulty
	level_from = p_level
	started_at = _now()

func finished() -> bool:
	return cleared_at >= 0.0

## 通关: 记下时刻, 用时从此停在这一刻。已经通关过就什么都不改。返回是不是第一次
func finish() -> bool:
	if finished():
		return false
	rating.sealed = true
	cleared_at = _now()
	changed.emit()
	return true

## 用了多久(秒): 通关之后停在通关那一刻。两个时刻按帧数相减、最后才除成秒: 各自除成秒再相减的话, 两个商各自舍入,
## 有的起点上 120 帧会得到 1.9999999999999964——time_text 的 int() 一下就成了 0:01(测试单独跑 / 并行跑的时候起点哪一帧不一定)
func seconds() -> float:
	return maxf((cleared_at if finished() else _now()) - started_at, 0.0) / float(Engine.physics_ticks_per_second)

## 用时写成 m:ss
func time_text() -> String:
	var s := int(seconds())
	return "%d:%02d" % [s / 60, s % 60]

## 记一笔经验(实际得了多少)
func add_exp(amount: int) -> void:
	if amount <= 0:
		return
	exp += amount
	changed.emit()

## 每次真实装备入包紧接着会发 loot_picked。合用 add_loot 的一次刷新，批量领取不重复重绘。
func remember_gear(piece: ItemStack) -> void:
	if piece != null and piece.def.type == ItemDef.Type.EQUIPMENT and not _history.has(piece):
		_history[piece] = ""
		gear.append(piece)

func processed(piece: ItemStack, action: String) -> void:
	if _history.has(piece) and action in ["store","salvage"]:
		_history[piece] = action

func disposition(piece: ItemStack) -> String:
	return _history.get(piece,"")

## 捡起来了 count 个这种怪物掉的东西
func add_loot(id: String, count: int) -> void:
	if count <= 0:
		return
	loot[id] = int(loot.get(id, 0)) + count
	changed.emit()

## 战利品的物品 id, 按第一次捡到的先后
func loot_ids() -> Array:
	return loot.keys()

## 这种东西一共捡了几个; 没捡过是 0
func loot_count(id: String) -> int:
	return int(loot.get(id, 0))

## 在地里捡起来 amount 金币
func add_gold(amount: int) -> void:
	if amount <= 0:
		return
	gold += amount
	changed.emit()

## 游戏时间: 第几个物理帧(整数, 存成 float)。按物理帧数算, 无头运行和固定帧率下结果也一样
static func _now() -> float:
	return float(Engine.get_physics_frames())
