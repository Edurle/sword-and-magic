class_name ComboCounter
extends RefCounted
## 连击数(和 DNF 右上角的 hit 计数一样): 人物这一边每打中一下加一, 最后一下之后过了 combat.combo.timeout 秒没再打中就归零。
## 只有规则和数, 不依赖场景节点; 挂在 BattleSpace 上(battle.combo), 界面在 HUD(画在右上角地图的下面, 见 ComboReadout)。
## 和普攻连击的"段"是两回事(那是 Player._combo): 这里数的是打中了几下——
##   算一下的: BattleSpace._resolve 里记进 hits_dealt 的那一下(人物 / 召唤物 / 他们的飞行物 / 持续区域的每个节拍 / 多段的每一段,
##             一下打到几只怪各算各的; 被护盾全吸收的也算打中了)
##   不算的:   Miss、持续伤害的一跳、陷阱、可破坏物、怪物打人物、直接调 take_hit
##   归零:     到了时间(见 tick)、换地点(main.gd 接 game.place_changed 调 reset)。人物挨打不影响; 地牢里换房间不归零

## 连击数(没有连击的时候是 0)
var count := 0
## 纪录跟 HUD 使用同一 HIT 口径，停表之前最后一击也计入。
signal advanced(total: int)
## 加过几回(每打中一下加一; 只增不减, 归零也不清): 界面拿它认"又打中了"(见 ComboReadout)——归零和打中撞在同一帧上的时候
## 连击数看着没变(1 -> 1), 靠比大小是认不出来的
var adds := 0
## 还有多久归零(秒)
var _left := 0.0

## 连招结算提示只保留最近一次。计时与连击数独立，普通命中不能给它续期。
var finish: Dictionary = {}
var _finish_left := 0.0

func note_finish(effect: Dictionary) -> void:
	finish = effect
	_finish_left = 1.4

## 打中了 n 下: 连击数加上去, 归零的窗口从这一下重新算(没归零之前再打中, 连击接着数)
func add(n := 1) -> void:
	count += n
	adds += 1
	_left = CharacterDB.combo_timeout()
	advanced.emit(count)

## 走一步(delta 秒; BattleSpace 每个物理帧调一次, 排在结算之后——所以打中的那一帧窗口是满的)。窗口走完就归零
func tick(delta: float) -> void:
	if count <= 0:
		return
	if _finish_left > 0.0:
		_finish_left -= delta
		if _finish_left <= 0.0:
			finish = {}
	_left -= delta
	if _left <= 0.0:
		reset()

## 归零(到了时间 / 换了地点)
func reset() -> void:
	finish = {}
	_finish_left = 0.0
	count = 0
	_left = 0.0

## 现在有没有连击(界面显不显示看它)
func active() -> bool:
	return count > 0

## 还有多久归零(秒; 没有连击是 0)
func left() -> float:
	return _left
