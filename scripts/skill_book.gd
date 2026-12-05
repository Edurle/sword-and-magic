class_name SkillBook
extends RefCounted
## 玩家的技能(纯数据, 不依赖场景节点): SP、每个技能的等级、技能栏、冷却。
## 由 Player 持有一份; 界面(SkillUI)读它、调用这里的方法, Player 按被动技能刷新能力、施放技能。
##
## 规则(和 DNF 一样):
##   - 学技能花 SP: 人物等级够、前置技能都学到了要求的等级、SP 够, 一级一级地学
##   - 只能退最后一级, 返还那一级的 SP; 别的已学技能把它当前置时, 不能退到那个前置要求的等级以下
##   - 技能栏只放主动技能, 一个技能只能放一格(挪到另一格 = 移过去)
##   - 强制(type 是 force 的技能)和被动一样: 学了就生效, 不能放上技能栏
##   - 重置(全部退回 0 级)记次数: 第一次免费, 之后一次比一次贵(花费在 SkillDB.reset_cost, 扣钱的入口是 Player.reset_skills)
##   - 技能书能让人不花 SP 学一级(learn_free: 只教还没学的, 等级 / 前置照查)
##   - 任何改动都发 changed
## 存档(SaveDB): to_save 把 SP / 每个技能的等级 / 技能栏 / 重置过几次拼成一段数据, apply_save 套回来。冷却不存

signal changed
## SP 变多了(升级给 SP 的时候调 add_sp; 开局的那一份是直接设的, 不发)
signal sp_gained(amount: int)

## 技能栏有几格
const SLOT_COUNT := 6

## 一共拿到过多少 SP(学掉的不减, 剩余的见 sp_left)
var sp_total := 0
## 技能 id -> 等级(没学的不在里面)
var ranks: Dictionary = {}
## 技能栏: 每一格放的技能 id, "" = 空着
var hotbar: PackedStringArray = []
## 技能 id -> 什么时候可以再用(游戏时间, 秒; 见 _now)
var _cooldowns: Dictionary = {}
## 这个角色重置过几次技能: 下一次重置的花费按它算(见 reset_all / SkillDB.reset_cost)
var resets := 0

func _init() -> void:
	hotbar.resize(SLOT_COUNT)

# ---------------------------------------------------------------- 查询
func rank(id: String) -> int:
	return int(ranks.get(id, 0))

func is_learned(id: String) -> bool:
	return rank(id) > 0

## 还剩多少 SP
func sp_left() -> int:
	var spent := 0
	for id in ranks:
		spent += SkillDB.sp_spent(SkillDB.skill(id), int(ranks[id]))
	return sp_total - spent

## 技能栏第 index 格放的技能 id, 空格是 ""
func slot_skill(index: int) -> String:
	return hotbar[index] if index >= 0 and index < SLOT_COUNT else ""

## 这个技能放在技能栏的第几格, 没放返回 -1
func slot_of(id: String) -> int:
	for i in SLOT_COUNT:
		if hotbar[i] == id and id != "":
			return i
	return -1

## 前置技能都学到了要求的等级
func requirements_met(id: String) -> bool:
	var def := SkillDB.skill(id)
	if def == null:
		return false
	for r in def.requires:
		if rank(str(r["id"])) < int(r["rank"]):
			return false
	return true

## 这个技能学了强制没有: 学了强制它的那个技能(类型是 force 的) -> 普攻的一段后面可以直接接出它(见 Player)。
## 没有强制技能的技能永远是 false
func is_forced(id: String) -> bool:
	for other in ranks:
		var def := SkillDB.skill(other)
		if def != null and def.type == SkillDef.Type.FORCE and def.force_skill == id:
			return true
	return false

# ---------------------------------------------------------------- 学 / 退
## 现在能不能学这个技能的一级: 空串 = 能, 否则是原因(界面和飘字用, 已按当前语言翻译)。level = 人物等级
func why_not_learn(id: String, level: int) -> String:
	var why := _why_not_learn(id, level)
	if why == "" and sp_left() < SkillDB.skill(id).sp_cost(rank(id) + 1):
		return I18n.t("Not enough SP")
	return why

## 学不了的缘故, 只看等级 / 前置 / 满级这几条(不看 SP; 技能书不花 SP 也照这几条查)
func _why_not_learn(id: String, level: int) -> String:
	var def := SkillDB.skill(id)
	if def == null:
		return I18n.t("No such skill")
	if rank(id) >= def.max_rank:
		return I18n.t("Already at max rank")
	if level < def.req_level:
		return I18n.f("Requires Lv.%d", [def.req_level])
	for r in def.requires:
		if rank(str(r["id"])) < int(r["rank"]):
			return I18n.f("Requires %s Lv.%d", [I18n.t(SkillDB.skill(str(r["id"])).display_name), int(r["rank"])])
	return ""

## 用技能书学这个技能的一级(不花 SP): 只教还没学的——已经学了的不算(一本书教会一个技能, 不是拿金币买技能等级),
## 人物等级 / 前置 / 满级照 why_not_learn 的那几条查。返回有没有学成
func learn_free(id: String, level: int) -> bool:
	if rank(id) > 0 or _why_not_learn(id, level) != "":
		return false
	ranks[id] = 1
	changed.emit()
	return true

## 现在重置一次要多少金币(第一次免费, 之后一次比一次贵, 见 SkillDB.reset_cost)
func reset_cost() -> int:
	return SkillDB.reset_cost(resets)

## 学一级。返回有没有学成
func learn(id: String, level: int) -> bool:
	if why_not_learn(id, level) != "":
		return false
	ranks[id] = rank(id) + 1
	changed.emit()
	return true

## 现在能不能退这个技能的一级: 空串 = 能, 否则是原因(已翻译)。
## 没学的不能退; 别的已学技能把它当前置时, 不能退到那个前置要求的等级以下
func why_not_forget(id: String) -> String:
	if rank(id) <= 0:
		return I18n.t("Not learned")
	for other in ranks:
		if other == id:
			continue
		for r in SkillDB.skill(other).requires:
			if str(r["id"]) == id and rank(id) <= int(r["rank"]):
				return I18n.f("Needed by %s", [I18n.t(SkillDB.skill(other).display_name)])
	return ""

## 退最后一级, 返还这一级的 SP。返回有没有退成
func forget(id: String) -> bool:
	if why_not_forget(id) != "":
		return false
	ranks[id] = rank(id) - 1
	if int(ranks[id]) <= 0:
		ranks.erase(id)
	changed.emit()
	return true

## 全部退到 0 级, SP 全部返还。技能栏上放的技能不动(变成没学的灰格子)。记一次重置(下一次更贵);
## 扣金币在 Player.reset_skills 里(它先扣钱再调这里)
func reset_all() -> void:
	ranks.clear()
	resets += 1
	changed.emit()

func add_sp(amount: int) -> void:
	if amount <= 0:
		return
	sp_total += amount
	sp_gained.emit(amount)
	changed.emit()

# ---------------------------------------------------------------- 技能栏
## 把技能 id 放到技能栏第 index 格(id = "" 是清空这一格)。
## 这个技能已经放在别的格子里 = 移过来。返回有没有改动
func set_slot(index: int, id: String) -> bool:
	if index < 0 or index >= SLOT_COUNT:
		return false
	if id != "":
		var def := SkillDB.skill(id)
		# 被动和强制放不出来, 不能放上技能栏
		if def == null or (def.type != SkillDef.Type.ATTACK and def.type != SkillDef.Type.BUFF):
			return false
	var from := slot_of(id)
	if hotbar[index] == id and (id == "" or from == index):
		return false
	if from >= 0 and from != index:
		hotbar[from] = ""
	hotbar[index] = id
	changed.emit()
	return true

# ---------------------------------------------------------------- 存档
## 存档里的那一段(SaveDB 的格式): 一共拿到过多少 SP、每个技能的等级、技能栏、重置过几次
func to_save() -> Dictionary:
	return {"sp": sp_total, "ranks": ranks.duplicate(), "hotbar": Array(hotbar), "resets": resets}

## 把存档里的那一段套上来(SaveDB 已经校验过)。不发 changed / sp_gained: 和开局那一份 SP 一样, 不飘字
func apply_save(data: Dictionary) -> void:
	sp_total = int(data.get("sp", 0))
	resets = int(data.get("resets", 0))
	ranks.clear()
	for id in data.get("ranks", {}):
		ranks[id] = int(data["ranks"][id])
	hotbar.clear()
	var bar = data.get("hotbar", [])
	for i in SLOT_COUNT:
		hotbar.append(str(bar[i]) if i < bar.size() else "")
	_cooldowns.clear()

## 第 a 格和第 b 格的技能互换(其中一格空着就是挪过去)
func swap_slots(a: int, b: int) -> void:
	if a == b or a < 0 or b < 0 or a >= SLOT_COUNT or b >= SLOT_COUNT:
		return
	var tmp := hotbar[a]
	hotbar[a] = hotbar[b]
	hotbar[b] = tmp
	changed.emit()

# ---------------------------------------------------------------- 被动 / 冷却
## 已学的被动技能的属性加成合计: 键 -> 数值(没有加成的键不在里面)
func passive_stats() -> Dictionary:
	var totals := {}
	for id in ranks:
		var def := SkillDB.skill(id)
		if def == null or def.type != SkillDef.Type.PASSIVE:
			continue
		for key in def.stats:
			totals[key] = float(totals.get(key, 0.0)) + (def.stats[key] as SkillDef.Scaled).at(int(ranks[id]))
	return totals

## 这个技能还要等多久才能再用(秒)
func cooldown_left(id: String) -> float:
	return maxf(0.0, float(_cooldowns.get(id, 0.0)) - _now())

func start_cooldown(def: SkillDef) -> void:
	_cooldowns[def.id] = _now() + def.cooldown

## 游戏时间(秒): 按物理帧数算, 无头运行和固定帧率下结果也一样
func _now() -> float:
	return Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)
