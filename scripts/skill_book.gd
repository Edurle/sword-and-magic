class_name SkillBook
extends RefCounted
## 玩家的技能(纯数据, 不依赖场景节点): SP、每个技能的等级、符文、技能栏、冷却。
## 由 Player 持有一份; 界面(SkillUI)读它、调用这里的方法, Player 按被动技能刷新能力、施放技能。
##
## 规则(和 DNF 一样):
##   - 沉锋在冷却缩减、符文与逆时砂结算后增加本次冷却，不放大逆时砂的读条。
##   - 装备临时提高已学攻击技能的实战等级，允许超过学习上限。等级要求、学习、资源费用和保存始终用原等级。
##   - 学技能花 SP: 职业对(技能写了 class 的, 人物的职业链上有那一档才学得了; 要消耗特殊能力的, 职业还得有特殊能力条——没有的看不到、学不了)、
##     人物等级够、前置技能都学到了要求的等级、SP 够, 一级一级地学
##   - 天生具备的技能(技能表里 granted: true): 进到它那一档职业的时候学到 1 级、不花 SP、不看等级和前置(Player.advance_to);
##     自己花 SP 学不了第 1 级, 退也退不掉第 1 级, 技能重置也留着它; 第 2 级起照常花 SP 学(算 SP 的时候第 1 级不算)
##   - 旧档和换职业时只保留职业链内和公共技能，移除越界的等级、锁、冷却和快捷键。SP 按剩下的等级重算，不扣重置费。
##   - 每个已学且本职业可用的攻击技能可刻一枚符文，不占技能栏。退到零级或离开适用职业才移除，技能升降级和挪快捷键不改变符文。
##   - 技能锁(和 DNF 一样): 学了的主动技能右键锁上(locked), 指令(搓招)就放不出它, 只能用技能栏的键(见 Player._command_skill)
##   - 只能退最后一级, 返还那一级的 SP; 别的已学技能把它当前置时, 不能退到那个前置要求的等级以下
##   - 技能栏只放主动技能, 一个技能只能放一格(挪到另一格 = 移过去)
##   - 强制(type 是 force 的技能)和被动一样: 学了就生效, 不能放上技能栏
##   - 重置(全部退回 0 级)记次数: 第一次免费, 之后一次比一次贵(花费在 SkillDB.reset_cost, 扣钱的入口是 Player.reset_skills)
##   - 技能书能让人不花 SP 学一级(learn_free: 只教还没学的, 等级 / 前置照查)
##   - 冷却(和 DNF 一样): 放出去了就开始冷却; 通关的时候全部重置(reset_cooldowns, Game._on_dungeon_cleared 调),
##     别的时候——换房间、回城、进地牢、没通关就重打、复活——都带着走
##   - 冷却缩减 / 冷却恢复速度(任务 67, 和 DNF 一样): 技能表里的冷却乘一个倍率(cooldown_scale, 人物的属性合出来的, 见 cooldown_scale_of)——
##     冷却缩减乘 (1 - 缩减%), 冷却恢复速度再除以 (1 + 速度%), 两种算在同一个上限里(配置里 70%)。出手那一刻取一次: 冷却中换了装备 / 增益到期,
##     正在走的冷却不变。重置冷却的道具 / 技能也走这里(reset_cooldowns / reset_cooldowns_except)
##   - 符文冷却倍率作用于角色修正后的冷却，和装备、逆时砂共享冷却下限。试配和换符文不会改写已开始的冷却。
##   - 荒芜与装备日晷共用每帧一次的加速上限，局部加速只推进当下的冷却计时，不改技能总时长、装备倍率和其他战斗时钟。
##   - 任何改动都发 changed
## 存档(SaveDB): to_save 把 SP / 每个技能的等级 / 技能栏 / 重置过几次 / 锁了指令的技能 / 已刻符文拼成一段数据, apply_save 套回来。冷却不存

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
## 技能 id -> 这一下的冷却 {"start": 哪一帧开始走的(帧数, 见 _now), "total": 一共多长(秒, 冷却缩减算进来的; 技能栏的遮罩按它算)}。
## 走完了的条目留着(读到 0 就是好了), 清空 / 重置 / 读档的时候才整个没了
var _cooldowns: Dictionary = {}
var _extra_frame := -1
## 冷却时间的倍率: 1 = 技能表里的冷却。人物的属性变了的时候 Player._refresh_stats 设(见 cooldown_scale_of); 出手那一刻取一次
var cooldown_scale := 1.0
## 与冷却倍率一起由 Player 更新。只读，换装、磨损和切换方案时替换，不写入技能存档。
var stat_bonuses := {}
## 人物持有的星盘，独立使用技能书时为空。
var stars: StarBook
## 这个角色重置过几次技能: 下一次重置的花费按它算(见 reset_all / SkillDB.reset_cost)
var resets := 0
## 人物现在是哪一档职业(Player 设的): 技能表里写了 class 的技能, 职业链上有那一档才学得了(JobDB.owns)
var class_id := JobDB.default_class()
## 锁了指令的技能(技能 id -> true): 指令放不出它, 技能栏的键照常。存盘
var locked: Dictionary = {}
## 技能 id -> 符文 id，同一种符文可用于多个技能。只存非空选择。
var runes := {}

func _init() -> void:
	hotbar.resize(SLOT_COUNT)

# ---------------------------------------------------------------- 查询
func rank(id: String) -> int:
	return int(ranks.get(id, 0))

## 主动攻击的施放和面板试算共用这个等级。不能用装备学会新招或取得前置资格。
func effective_rank(id: String) -> int:
	var learned := rank(id)
	if learned <= 0 or stat_bonuses.is_empty():
		return learned
	var def := SkillDB.skill(id)
	if def == null or def.type != SkillDef.Type.ATTACK:
		return learned
	return learned + ArtAffixes.bonus(stat_bonuses, class_id, id)

func is_learned(id: String) -> bool:
	return rank(id) > 0

## 还剩多少 SP
func sp_left() -> int:
	var spent := 0
	for id in ranks:
		spent += sp_spent(SkillDB.skill(id), int(ranks[id]))
	return sp_total - spent

## 学到 rank 级一共花了多少 SP: 天生具备的技能第 1 级是职业给的, 不算(SaveDB 校验存档里的 SP 时也用它)
static func sp_spent(def: SkillDef, rank: int) -> int:
	if def == null:
		return 0
	return SkillDB.sp_spent(def, rank) - (SkillDB.sp_spent(def, 1) if def.granted else 0)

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

## 学不了的缘故, 只看职业 / 等级 / 前置 / 满级这几条(不看 SP; 技能书不花 SP 也照这几条查)
func _why_not_learn(id: String, level: int) -> String:
	var def := SkillDB.skill(id)
	if def == null:
		return I18n.t("No such skill")
	if not JobDB.owns(class_id, def.owner_class):
		return I18n.f("Requires %s", [I18n.t(JobDB.def(def.owner_class).display_name)])
	if not def.open_to(class_id):
		# 要消耗职业专属资源的技能, 这个职业没有那种资源: 花不出去(技能树里也看不到它)。职业对不对上面查过了, 这里只看它要消耗的是哪一种
		return I18n.t("Needs sigils") if def.bursts_sigils else I18n.t("Needs a special gauge")
	if def.granted and rank(id) <= 0:
		return I18n.t("Granted on advancement")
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

## 人物的职业换了(转职 / 觉醒, 见 Player.advance_to): 记下来, 这一档天生具备的技能学到 1 级; 一定发 changed——
## 技能窗口听着它按新的职业重建技能树(这一档没有天生具备的技能时也得重画)
func set_class(target: String) -> void:
	class_id = target
	_prune_foreign()
	for id in SkillDB.granted_skills(target):
		grant(id)
	changed.emit()

## 建角换基础职业也走同一套过滤，保留公共技能及其栏位。
func set_base(target: String) -> void:
	set_class(target)

func _available(id: String) -> bool:
	var def := SkillDB.skill(id)
	return def != null and def.open_to(class_id)

func _prune_foreign() -> void:
	for entries: Dictionary in [ranks, locked, runes, _cooldowns]:
		for id: String in entries.keys():
			if not _available(id):
				entries.erase(id)
	for i in hotbar.size():
		if hotbar[i] != "" and not _available(hotbar[i]):
			hotbar[i] = ""

## 天生具备: 进到这个技能那一档职业的时候学到 1 级(不花 SP、不看等级和前置)。已经学过的不动。返回有没有学
func grant(id: String) -> bool:
	if not _available(id) or rank(id) > 0:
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
	if SkillDB.skill(id).granted and rank(id) <= 1:
		return I18n.t("Granted on advancement")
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
		locked.erase(id)
		runes.erase(id)
	changed.emit()
	return true

## 全部退到 0 级, SP 全部返还。天生具备的技能留着第 1 级(它没花 SP, 是职业给的)、它们的锁和符文也留着。
## 技能栏上放的技能不动(变成没学的灰格子)。记一次重置(下一次更贵); 扣金币在 Player.reset_skills 里(它先扣钱再调这里)
func reset_all() -> void:
	var innate: Dictionary = {}
	for id in ranks:
		var def := SkillDB.skill(id)
		if def != null and def.granted:
			innate[id] = 1
	ranks.clear()
	ranks.merge(innate)
	for entries: Dictionary in [locked, runes]:
		for id: String in entries.keys():
			if not ranks.has(id):
				entries.erase(id)
	resets += 1
	changed.emit()

func add_sp(amount: int) -> void:
	if amount <= 0:
		return
	sp_total += amount
	sp_gained.emit(amount)
	changed.emit()

# ---------------------------------------------------------------- 技能符文
## 刻入和读档用同一套职业、等级、招式类型限制。空字符串代表卸下，不作为可保存的符文。
static func valid_rune(id: String, rune: String, job: String, learned: Dictionary) -> bool:
	if rune == "" or int(learned.get(id,0)) <= 0:
		return false
	var def := SkillDB.skill(id)
	return def != null and def.open_to(job) and RuneDB.supports(def,rune)

func rune_for(id: String) -> String:
	return runes.get(id,"")

## 试配给出具体候选，空串表示卸下。通过技能书或读档校验后才能进入当前选择。
func rune_rule(def: SkillDef, candidate := "@") -> Dictionary:
	var id := rune_for(def.id) if candidate == "@" else candidate
	return RuneDB.rule(id) if not id.is_empty() and RuneDB.supports(def,id) else {}

func inscribe(id: String, rune: String) -> bool:
	if rune == rune_for(id):
		return false
	if rune.is_empty():
		runes.erase(id)
	elif valid_rune(id,rune,class_id,ranks):
		runes[id] = rune
	else:
		return false
	changed.emit()
	return true

# ---------------------------------------------------------------- 技能栏
## 把技能 id 放到技能栏第 index 格(id = "" 是清空这一格)。
## 这个技能已经放在别的格子里 = 移过来。返回有没有改动
func set_slot(index: int, id: String) -> bool:
	if index < 0 or index >= SLOT_COUNT:
		return false
	if id != "":
		var def := SkillDB.skill(id)
		# 被动和强制放不出来, 不能放上技能栏
		if def == null or not def.open_to(class_id) or (def.type != SkillDef.Type.ATTACK and def.type != SkillDef.Type.BUFF):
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
## 旧技能书没有 runes。只为已选符文保存独立副本，训练中的修改不会改写入场记录。
func to_save() -> Dictionary:
	var data := {"sp": sp_total, "ranks": ranks.duplicate(), "hotbar": Array(hotbar), "resets": resets, "locked": Array(locked.keys())}
	if not runes.is_empty():
		data.runes = runes.duplicate()
	return data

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
	locked.clear()
	for id in data.get("locked", []):
		locked[str(id)] = true   # SaveDB 已经把不认识的 / 没学 / 没指令的筛掉了
	runes = data.get("runes",{}).duplicate()
	_cooldowns.clear()
	_prune_foreign()

# ---------------------------------------------------------------- 技能锁
## 这个技能的指令锁没锁(锁着的时候指令放不出它, 见 Player._command_skill)
func is_locked(id: String) -> bool:
	return locked.has(id)

## 锁 / 解锁这个技能的指令(技能窗口里右键)。只有学了、配了指令的主动技能锁得住; 别的什么都不做。
## 返回现在锁没锁
func toggle_lock(id: String) -> bool:
	var def := SkillDB.skill(id)
	if def == null or rank(id) <= 0 or not def.has_command():
		return false
	if locked.has(id):
		locked.erase(id)
	else:
		locked[id] = true
	changed.emit()
	return locked.has(id)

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

## 已学的被动技能带的属性攻击(任务 82)并在一起, 去重、按属性的次序(0 级 = 没学, 不算; 同被动技能的护盾)
func passive_attack_elements() -> Array[AttackDef.Element]:
	var out: Array[AttackDef.Element] = []
	for id in ranks:
		var def := SkillDB.skill(id)
		if def != null and def.type == SkillDef.Type.PASSIVE and int(ranks[id]) > 0:
			AttackDef.add_elements(out, def.attack_elements)
	out.sort()
	return out

## 这个技能还要等多久才能再用(秒)
func cooldown_left(id: String) -> float:
	if not _cooldowns.has(id):
		return 0.0
	return maxf(0.0, float(_cooldowns[id]["total"]) - _since(float(_cooldowns[id]["start"])))

## 这个技能现在这一下冷却一共多长(秒): 没放过的 / 重置过的是 0。冷却中人物的冷却缩减变了它也不变(出手那一刻定下来的)
func cooldown_total(id: String) -> float:
	if not _cooldowns.has(id):
		return 0.0
	return float(_cooldowns[id]["total"])

## cooldown 是实际冷却，charge 是速度修正前的额外读条。逆时砂只换掉上限内的冷却。
## 传入试算星盘或符文可做预览。@ 沿用已刻符文，空串按未刻计算。实战在扣资源时确定本次冷却。
func timing(def: SkillDef, preview: StarBook = null, rune_override: String = "@") -> Dictionary:
	var base := def.cooldown * cooldown_scale
	var floor_time := def.cooldown * (1.0-CharacterDB.cooldown_cap()/100.0)
	var rune := rune_for(def.id) if rune_override == "@" else rune_override
	if rune != "" and RuneDB.supports(def,rune):
		var percent := int(RuneDB.rule(rune).get("cooldown",100))
		base = maxf(floor_time,base*percent/100.0)
	var chart := stars if preview == null else preview
	var saved := 0.0
	var charge := 0.0
	if chart != null and base > 0.0 and chart.form_for(def.id) != "":
		var rule := chart.legend("hour")
		if not rule.is_empty():
			saved = minf(base*rule.percent/100.0,maxf(0.0,base-floor_time))
			charge = minf(rule.limit_ms/1000.0,saved*rule.ratio/100.0)
	var penalty := 1.0 + PactAffixes.slow(stat_bonuses,def) / 100.0
	return {"cooldown":(base-saved)*penalty,"charge":charge}

func cooldown_time(def: SkillDef) -> float:
	if not stat_bonuses.has("pact_slow") and not runes.has(def.id) and (stars == null or stars.jewels.sockets.is_empty()):
		return def.cooldown * cooldown_scale
	return timing(def).cooldown

func start_cooldown(def: SkillDef, snapshot: float = -1.0) -> void:
	var total := cooldown_time(def) if snapshot < 0.0 else snapshot
	_cooldowns[def.id] = {"start": _now(), "total": total}

## 冷却缩减 / 冷却恢复速度(都是百分比: 装备 + 被动 + 增益 - 减益的合计)合出来的冷却倍率(任务 67, 和 DNF 一样)。
## 冷却缩减: 冷却乘 (1 - 缩减 / 100)。冷却恢复速度: 冷却走得更快, 再除以 (1 + 速度 / 100)(+25% 相当于缩减 20%)。
## 两种算在同一个上限里: 缩得再多, 冷却也短不过技能表的 (1 - 上限%)(character.json 的 combat.cooldown.max_reduction, DNF 是 70%)。
## 减益(负的缩减 / 速度)让冷却变长, 没有上限; 速度低过 -80% 的按 -80% 算(除数不小于 0.2, 同攻速的下限)
static func cooldown_scale_of(reduce: float, speed: float) -> float:
	var scale := (1.0 - reduce / 100.0) / maxf(0.2, 1.0 + speed / 100.0)
	return maxf(scale, 1.0 - CharacterDB.cooldown_cap() / 100.0)

## 还在冷却中的技能有几个(走完了的不算)
func _cooling_count() -> int:
	var n := 0
	for id in _cooldowns:
		if cooldown_left(str(id)) > 0.0:
			n += 1
	return n

## 冷却全部重置(和 DNF 一样: 通关地下城之后技能冷却重置, 见 Game._on_dungeon_cleared; 重置冷却的道具也走这里)。只动冷却: 等级、技能栏、SP 都不变;
## 不发 changed——冷却不进存档, 技能栏每帧自己读 cooldown_left。返回刚才还有几个技能在冷却
func reset_cooldowns() -> int:
	var n := _cooling_count()
	_cooldowns.clear()
	return n

## 重置别的技能的冷却, keep 这个技能自己的不动(写了 reset 的技能放成了走这里: 它自己的冷却照常开始)。返回刚才还有几个别的技能在冷却
func reset_cooldowns_except(keep: String) -> int:
	var n := 0
	for id in _cooldowns.keys():
		if str(id) != keep and cooldown_left(str(id)) > 0.0:
			_cooldowns.erase(id)
			n += 1
	return n

## 游戏时间: 第几个物理帧(整数, 存成 float)。按物理帧数算, 无头运行和固定帧率下结果也一样。
## 荒芜日晷：在盘内每推进一帧，已有冷却额外走一帧。总时长和新技能的倍率不变。
func advance_cooldowns_frame() -> void:
	var now := Engine.get_physics_frames()
	if _extra_frame == now:
		return
	_extra_frame = now
	for id: String in _cooldowns:
		if cooldown_left(id) > 0.0:
			_cooldowns[id]["start"] = float(_cooldowns[id]["start"]) - 1.0

## 时刻按帧数记、相减之后才除成秒(_since): 各自除成秒再相减的话两个商各自舍入, 冷却刚到点的那一帧会剩下 1e-14 那样的残差、或者早一帧归零,
## 差到哪一边看起点是第几帧(见 Player._now)
func _now() -> float:
	return float(Engine.get_physics_frames())

## 从 t0(帧数)到现在过了几秒
func _since(t0: float) -> float:
	return (_now() - t0) / float(Engine.physics_ticks_per_second)

## 直接写一条冷却(测试 / 截图摆局面用): 一共 total 秒, 现在还剩 left 秒
func set_cooldown(id: String, total: float, left: float) -> void:
	_cooldowns[id] = {"start": _now() - (total - left) * float(Engine.physics_ticks_per_second), "total": total}
