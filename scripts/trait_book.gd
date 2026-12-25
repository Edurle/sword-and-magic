class_name TraitBook
extends RefCounted
## 玩家学了的特性(纯数据, 不依赖场景节点): 个性技能(花 QP)和特性技能(花 TP)。由 Player 持有一份(Player.traits),
## 界面(TraitUI)读它、调用这里的方法; Player 按它刷新能力(属性加成)、放技能的时候算强化的倍率。
##
## 规则(和 DNF 的个性技能一样):
##   - 强化技能的条目跟随技能的职业归属，换职业和读旧档时退回不适用的点数。
##   - 学一项花点数: 它要的那种(QP / TP)够、人物等级够, 一级一级地学, 每级的点数按 TraitDef.cost
##   - 只能重置、不能单退(个性技能栏只有重置): reset_all 把全部退回 0 级、点数全部返还, 记一次重置(下一次更贵; 扣金币的入口是 Player.reset_traits)
##   - QP 是任务 / 成就给的: 记着一共拿到过多少(qp_total, 存盘), 学掉的不减; TP 按人物等级现算(Player.tp_total), 这里不记,
##     所以问它"够不够"的时候把现在一共有多少 TP 传进来(tp_total)
##   - 任何改动都发 changed
## 存档(SaveDB): to_save 把每个特性的等级、一共拿到过多少 QP、重置过几次拼成一段数据, apply_save 套回来

signal changed

var class_id := JobDB.default_class()

func available(def: TraitDef) -> bool:
	if not def.has_reinforce():
		return true
	var skill := SkillDB.skill(def.reinforce_skill)
	return skill != null and skill.open_to(class_id)

func set_class(target: String) -> void:
	class_id = target
	for id: String in levels.keys():
		var def := TraitDB.def(id)
		if def == null or not available(def):
			levels.erase(id)
	changed.emit()

## 特性 id -> 等级(没学的不在里面)
var levels: Dictionary = {}
## 一共拿到过多少 QP(学掉的不减; 剩下的见 Player.qp_left)
var qp_total := 0
## 这个角色重置过几次特性: 下一次重置的花费按它算(见 reset_all / TraitDB.reset_cost)
var resets := 0

# ---------------------------------------------------------------- 查询
func rank(id: String) -> int:
	return int(levels.get(id, 0))

## 学了某种点数(TraitDef.Points)的特性一共花了多少点
func spent(points: TraitDef.Points) -> int:
	var total := 0
	for id in levels:
		var def := TraitDB.def(str(id))
		if def != null and def.points == points:
			total += (def.cost as SkillDef.Scaled).total(int(levels[id]))
	return total

## 学了的特性的属性加成合计(键 -> 数值), 并进人物的能力(同被动技能的属性加成)
func stats() -> Dictionary:
	var totals := {}
	for id in levels:
		var def := TraitDB.def(str(id))
		if def == null:
			continue
		for key in def.stats:
			totals[key] = float(totals.get(key, 0.0)) + def.stat_at(key, int(levels[id]))
	return totals

## 学了的特性带的属性攻击(任务 82)并在一起, 去重、按属性的次序(0 级 = 没学, 不算)
func attack_elements() -> Array[AttackDef.Element]:
	var out: Array[AttackDef.Element] = []
	for id in levels:
		var def := TraitDB.def(str(id))
		if def != null and int(levels[id]) > 0:
			AttackDef.add_elements(out, def.attack_elements)
	out.sort()
	return out

## 学了的强化让这个技能的伤害多百分之几(0 = 没强化)。几项强化同一个技能的加在一起
func reinforce(skill_id: String) -> float:
	var total := 0.0
	for id in levels:
		var def := TraitDB.def(str(id))
		if def != null and def.reinforce_skill == skill_id:
			total += def.reinforce_per * float(int(levels[id]))
	return total

# ---------------------------------------------------------------- 学 / 重置
## 现在能不能学这项的一级: 空串 = 能, 否则是原因(界面和飘字用, 已按当前语言翻译)。
## tp_total = 现在一共有多少 TP(按等级现算, 见 Player.tp_total), level = 人物等级
func why_not_learn(id: String, tp_total: int, level: int) -> String:
	var def := TraitDB.def(id)
	if def == null or not available(def):
		return I18n.t("No such trait")
	if rank(id) >= def.max_rank:
		return I18n.t("Already at max rank")
	if level < def.req_level:
		return I18n.f("Requires Lv.%d", [def.req_level])
	if left(def.points, tp_total) < def.cost_at(rank(id)):
		return I18n.f("Not enough %s", [def.points_text()])
	return ""

## 还剩多少某种点数
func left(points: TraitDef.Points, tp_total: int) -> int:
	return maxi(0, (qp_total if points == TraitDef.Points.QP else tp_total) - spent(points))

## 学一级。返回有没有学成
func learn(id: String, tp_total: int, level: int) -> bool:
	if why_not_learn(id, tp_total, level) != "":
		return false
	levels[id] = rank(id) + 1
	changed.emit()
	return true

## 得到了任务 / 成就给的 QP。返回记没记上(amount <= 0 的不算, 也不发 changed)
func add_qp(amount: int) -> bool:
	if amount <= 0:
		return false
	qp_total += amount
	changed.emit()
	return true

## 现在重置一次要多少金币(第一次免费, 之后一次比一次贵, 见 TraitDB.reset_cost)
func reset_cost() -> int:
	return TraitDB.reset_cost(resets)

## 全部退到 0 级, 点数全部返还。记一次重置(下一次更贵); 扣金币在 Player.reset_traits 里(它先扣钱再调这里)
func reset_all() -> void:
	levels.clear()
	resets += 1
	changed.emit()

# ---------------------------------------------------------------- 存档
## 存档里的那一段(SaveDB 的格式): 每个特性的等级、一共拿到过多少 QP、重置过几次
func to_save() -> Dictionary:
	return {"levels": levels.duplicate(), "qp": qp_total, "resets": resets}

## 把存档里的那一段套上来(SaveDB 已经校验过; 表里已经没有的特性不认, 等级超过上限的截到上限)。不发 changed: 读档不算改动
func apply_save(data: Dictionary) -> void:
	qp_total = int(data.get("qp", 0))
	resets = int(data.get("resets", 0))
	levels.clear()
	var saved = data.get("levels", {})
	if saved is Dictionary:
		for id in saved:
			var def := TraitDB.def(str(id))
			if def != null and available(def):
				levels[def.id] = clampi(int(saved[id]), 0, def.max_rank)
