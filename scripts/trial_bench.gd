class_name TrialBench
extends RefCounted
## 只属于本次训练场的 A/B 实测。每一侧分开保留最近一次完整成绩。
## 开始先重建房间，第一招、首笔支出或第一笔有效伤害起计时。暂停和待命不挤占时长。
## 记录中只有标识、名字和数值，不引用活的角色、装备、怪物或后续改动的方案。
const LENGTHS := [10,15,30]
const CURRENT := -1
var seconds := 15
var choices := [CURRENT,CURRENT]
var records: Array[Dictionary] = [{},{}]
var side := -1
var run: TimedTrial
var status := ""
var notice := 0.0
var _setup := {}
var _sample := {}

func prepare(p: Player) -> void:
	var pick := 0
	for i in BattleKits.COUNT:
		if not p.kits.entry(i).is_empty():
			choices[pick] = i
			pick += 1
			if pick == 2:
				break

## 普通演练与首领对练互不比较隐藏选项，首领阶段取开局值。
func conditions(h: TrainingGround) -> Dictionary:
	var data := {"seconds":seconds,"job":h.p.class_id,"level":h.p.level,"boss_id":h.boss_id}
	var fields := ["target","formation","active","drill","volley","armor","durable"] if h.boss_id.is_empty() else ["tier","phase"]
	for key: String in fields:
		data[key] = h.get(key)
	return data

func comparable() -> bool:
	return not records[0].is_empty() and not records[1].is_empty() and records[0].conditions == records[1].conditions

func restore(h: TrainingGround, index: int) -> bool:
	if side >= 0 or index not in [0,1] or records[index].is_empty() or h.game.transitioning:
		return false
	var data: Dictionary = records[index].conditions
	if data.level != h.p.level or data.job != h.p.class_id or conditions(h) == data:
		return false
	seconds = data.seconds
	for key: String in ["boss_id","tier","phase","target","formation","active","drill","volley","armor","durable"]:
		if data.has(key):
			h.set(key,data[key])
	h.restart()
	return true

## 耐久的自然磨损不改变搭配，装备损坏、属性、符文、珠宝重铸结果与特性变化则要中断。
static func setup(p: Player) -> Dictionary:
	var gear := {}
	for key: String in p.inventory.equipped:
		var stack: ItemStack = p.inventory.equipped[key]
		var piece := stack.to_save()
		piece.erase("durability")
		piece.erase("uid")
		piece.broken = stack.is_broken()
		gear[key] = piece
	var lines := {}
	for id: String in p.stars.jewels.sockets.values():
		lines[id] = p.stars.jewels.lines(id).duplicate(true)
	return {"gear":gear,"skills":KitSkills.capture(p.skills),"stars":KitChart.capture(p.stars),"traits":p.traits.levels.duplicate(),"lines":lines}

func begin(h: TrainingGround, index: int) -> bool:
	if side >= 0 or index not in [0,1] or seconds not in LENGTHS or h.game.transitioning or h.game.place != h:
		return false
	var p := h.p
	var slot: int = choices[index]
	if slot != CURRENT:
		if not p.kits.preview(h.game,slot).ok or (not p.kits.matches(p,slot) and not p.kits.apply(h.game,slot)):
			return false
	h.restart()
	side = index
	run = null
	notice = 0.0
	status = ""
	_setup = setup(p)
	_sample = {"conditions":conditions(h),"slot":slot,"name":p.kits.entry(slot).get("name",""),
		"defeat":-1.0,"setup":_setup}
	return true

func cancel(reason := "restart") -> void:
	if side < 0:
		return
	side = -1
	run = null
	_sample = {}
	_setup = {}
	status = reason
	notice = 4.0

func check(h: TrainingGround) -> void:
	if side >= 0 and (conditions(h) != _sample.conditions or setup(h.p) != _setup):
		cancel("edited")

func trigger() -> void:
	if side >= 0 and run == null:
		run = TimedTrial.new(seconds)

func strike(key: String, damage: int, combo: int) -> void:
	if side < 0 or damage <= 0:
		return
	trigger()
	run.strike(key,damage,combo)

func paid(mana: int, health: int, gauge: float, sigils: int) -> void:
	if side < 0:
		return
	trigger()
	run.paid(mana,health,gauge,sigils)

func erode(amount: int, broken: bool) -> void:
	if side < 0:
		return
	trigger()
	run.erode(amount,broken)

func advance(h: TrainingGround, delta: float) -> void:
	notice = maxf(0.0,notice-delta)
	if side < 0:
		return
	if h.p.is_dead():
		cancel("death")
		return
	if run == null:
		return
	if not h.boss_id.is_empty() and _sample.defeat < 0.0 and h.boss() == null:
		_sample.defeat = run.elapsed
	run.advance(delta)
	if run.done():
		check(h)
		if side < 0:
			return
		records[side] = _sample.merged(run.snapshot())
		cancel("A" if side == 0 else "B")
