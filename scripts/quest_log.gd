class_name QuestLog
extends RefCounted
## 人物身上的任务日志和成就(和 DNF 的任务手册 / 成就一样): 接了哪些任务、各到了哪一步、完成过哪些、成就达成了哪些。
## 数据在 QuestDB / AchievementDB; 这里只有规则和状态, 发信号通知界面。挂在 Player.quests, 存盘的那一段由 to_save / apply_save 拼。
## 事件(怪死了 / 通关了 / 捡了东西 / 打碎了东西 / 和谁说了话)由 Game 记进来(note); 物品栏 / 等级变了由 Game 调 check。
##
## 规则:
##   - 终身的计数 counters: 一辈子打死过多少只某种怪、通关过多少次某个地牢……(键见 QuestGoal.key)。成就看的就是它, 进存档
##   - 任务的进度 = 接了之后的差: 接任务的时候每个目标把它看的那一笔计数抄一份, 进度 = 现在的 − 那时的。接之前打的不算(和 DNF 一样);
##     首章主线的 clear 例外，直接看终身通关计数。collect 看现在的物品栏，level 看现在的等级
##   - 接(accept): 等级够、requires 都完成过、一次性的没完成过、每日的今天没完成过、同时接着的没到上限(QuestDB.max_active / max_side_active)。
##     主线接上就追踪(追踪着的没到 track_max)
##   - 目标都够了 = 能交(is_ready)。auto 的当场交并发奖; 别的回 turn_in 那个 NPC 那儿交(complete)。
##     主线过了等级可主动补完。首章正常交付仍需达成目标
##   - 交: collect 的东西从物品栏里拿走(keep 的不拿)、发奖(经验可能连着升级 / 金币 / 特性点数 QP / 道具)。东西不够 / 奖励的道具放不下交不了, 返回原因、什么都不改。
##     交成了记一笔 quest 计数(成就用); 一次性的从此不能再接, 每日的记下是哪个重置日完成的
##   - 转职 / 觉醒(和 DNF 一样只走任务): 任务的 advance 是交了它转成哪一档职业。接不了另一条路的(现在的职业转不到它, can_accept 里查),
##     交成了 Player.advance_to(等级不够交不了); 转过去之后接着的别的转职任务(现在转不到的了)自动放弃
##   - 放弃(abandon): 接着的才能放弃, 进度不要了
##   - 完成过去的任务(catch_up, 和 DNF 一样): 过了等级的主线, 接没接着都算, 按等级、配置里的顺序一个一个完成掉(发奖)
##   - 成就: 记一笔 / 调 check 之后, 还没达成、条件够了的成就达成: 加分、发奖(achievement_unlocked);
##     总分到了更高的一档发 stage_changed。成就点不存, 读档的时候按达成了的重算
##   - 时钟走 now(): 测试里换成固定的(clock >= 0 用它), 每日任务的重置日按它算(QuestDB.reset_day)

## 接了 / 交了 / 放弃了 / 进度变了 / 追踪换了 / 成就达成了: 界面照它重写
signal changed
## 接了一个任务
signal quest_accepted(id: String)
## 交了一个任务: rewards 是它的奖励(已经发了)
signal quest_completed(id: String, rewards: Dictionary)
## 达成了一个成就
signal achievement_unlocked(ach: AchievementDef)
## 成就的称号换了档: 参数是 AchievementDB.stages 里的下标
signal stage_changed(stage: int)

## NPC 头顶的任务记号: 没有 / 有能接的(!)/ 有在这儿交的(?)/ 接着但还没够(灰的 ?)
enum Mark { NONE, AVAILABLE, READY, PROGRESS }

## 接着的任务: 任务 id -> {"since": 每个目标接的时候它看的那一笔计数是多少(不看计数的是 0), "tracked": 追踪没}
var active: Dictionary = {}
## 完成过几次: 任务 id -> 次数(0 次的不在里面)
var done: Dictionary = {}
## 最近一次完成是在哪个重置日: 任务 id -> 重置日(只有每日任务用, 见 today)
var done_day: Dictionary = {}
## 终身的计数: 键(QuestGoal.key) -> 多少次
var counters: Dictionary = {}
## 达成了的成就: 成就 id -> true
var achieved: Dictionary = {}
## 成就点 = 达成了的成就的分数之和
var points := 0

## 测试用: 固定的时钟(Unix 秒; < 0 = 用系统的时间)
static var clock := -1.0

## 现在(Unix 秒): 测试里换了时钟就用换上的那个
static func now() -> float:
	return clock if clock >= 0.0 else Time.get_unix_time_from_system()

## 今天是哪个重置日(每天 daily_reset_hour 点换一天, 见 QuestDB.reset_day)
func today() -> int:
	return QuestDB.reset_day(now())

## 某一笔终身的计数现在是多少
func count(key: String) -> int:
	return int(counters.get(key, 0))

# ---------------------------------------------------------------- 记一笔 / 进度
## 记一笔(怪死了 / 通关了 / …): 终身的计数加 n, 接着的任务里看这一笔的目标进度跟着涨, 能交的 auto 任务当场交, 成就够了就达成。
## player 用来交任务 / 发奖 / 看等级; 不传就只记数(auto 的任务和成就等下一次 check 再结)
func note(key: String, n := 1, player: Player = null) -> void:
	note_all([key], n, player)

## 一次记好几笔(怪死了要记三种), 都记完了再结一次
func note_all(keys: Array, n := 1, player: Player = null) -> void:
	if n <= 0:
		return
	for key: String in keys:
		counters[key] = count(key) + n
	changed.emit()
	if player != null:
		_settle(player)

## 物品栏 / 等级变了之后调(Game 接着它们的信号): auto 的任务目标够了就交, 成就条件够了的达成
func check(player: Player) -> void:
	if player != null:
		_settle(player)

## 第 i 个目标现在到了多少(不超过它要的数)。不看计数的两种(collect / level)要有人: 没人按 0 算
func progress_of(q: QuestDef, i: int, player: Player) -> int:
	var g := q.goals[i]
	# 先探过首章关卡，再接到调查也算数。只认真实通关事件，不借用空房的难度解锁。
	if g.type == QuestGoal.Type.CLEAR and FirstChapter.includes(q):
		return clampi(count(g.key()), 0, g.need())
	var n := 0
	match g.type:
		QuestGoal.Type.COLLECT:
			if player != null and player.inventory != null:
				n = player.inventory.count_of(g.id) if g.keep else player.inventory.spendable_count(g.id)
				# 同一件物品只交一次。按目标顺序预留，让界面和实际交付都看到余量。
				if not g.keep:
					for j in i:
						var prior := q.goals[j]
						if prior.type == QuestGoal.Type.COLLECT and prior.id == g.id and not prior.keep:
							n = maxi(0, n - prior.count)
		QuestGoal.Type.LEVEL:
			n = player.level if player != null else 0
		_:
			if active.has(q.id):
				n = count(g.key()) - int(active[q.id]["since"][i])
	return clampi(n, 0, g.need())

## 一个任务每个目标现在到了多少(和 q.goals 一个顺序)
func progress(id: String, player: Player) -> PackedInt32Array:
	var out := PackedInt32Array()
	var q := QuestDB.quest(id)
	if q == null:
		return out
	for i in q.goals.size():
		out.append(progress_of(q, i, player))
	return out

## 首章故事保留正常目标。高等级角色仍可主动在手册补完。
func waives_goals(q: QuestDef, player: Player) -> bool:
	return is_past(q, player) and not FirstChapter.includes(q)

## 接着的任务，每个目标都够了吗
func is_ready(q: QuestDef, player: Player) -> bool:
	if q == null or not active.has(q.id):
		return false
	if waives_goals(q, player):
		return true
	for i in q.goals.size():
		if progress_of(q, i, player) < q.goals[i].need():
			return false
	return true

## 这个主线任务过了等级了吗(人物的等级比它的等级高出 past_after 以上): 过了可以用手册补完,
## "完成过去的任务"也会完成它。别的东西(不是主线 / 没有人)都是没过
func is_past(q: QuestDef, player: Player) -> bool:
	return q != null and q.kind == QuestDef.Kind.MAIN and player != null and player.level >= q.level + QuestDB.past_after

func _settle(player: Player) -> void:
	# auto 的任务: 目标够了(或者过了等级)就当场交。交任务本身记一笔 quest 计数, 可能让别的 auto 任务也够了, 所以交成了一个再从头看
	var again := true
	while again:
		again = false
		for id in active.keys():
			var q := QuestDB.quest(id)
			if q != null and q.auto and complete(id, player) == "":
				again = true
	_check_achievements(player)

# ---------------------------------------------------------------- 接 / 放弃
## 现在能不能接这个任务: 能返回 "", 不能返回原因(已翻译)。level / class_id 是人物现在的等级和职业(转职的任务只有转得到它的人接得了, 排在最后看;
## class_id 不写 = 还没选过职业的新人物, 职业表的第一个基础职业)
func can_accept(q: QuestDef, level: int, class_id := JobDB.default_class()) -> String:
	if q == null:
		return I18n.t("No such quest")
	if active.has(q.id):
		return I18n.t("Already accepted")
	var times := int(done.get(q.id, 0))
	if times > 0:
		if q.is_once():
			return I18n.t("Already completed")
		if q.kind == QuestDef.Kind.DAILY and int(done_day.get(q.id, -1)) >= today():
			return I18n.t("Come back tomorrow")
	if level < q.level:
		return I18n.f("Requires Lv.%d", [q.level])
	for id in q.requires:
		if int(done.get(id, 0)) <= 0:
			var first := QuestDB.quest(id)
			return I18n.f("Complete %s first", [I18n.t(first.display_name) if first != null else id])
	if active.size() >= QuestDB.max_active:
		return I18n.f("At most %d quests at a time", [QuestDB.max_active])
	if q.kind != QuestDef.Kind.MAIN and _side_count() >= QuestDB.max_side_active:
		return I18n.f("At most %d quests other than the main line at a time", [QuestDB.max_side_active])
	# 转职 / 觉醒的任务排在最后看: 任务自己的条件(前置、等级)先说
	if q.advance != "":
		var blocked := JobDB.can_advance(class_id, level, q.advance)
		if blocked != "":
			return blocked
	return ""

## 接着的任务里不是主线的有几个
func _side_count() -> int:
	var n := 0
	for id in active:
		var q := QuestDB.quest(id)
		if q != null and q.kind != QuestDef.Kind.MAIN:
			n += 1
	return n

## 接一个任务(能接才接, 见 can_accept), 返回接没接。进度从现在开始数; 主线接上就追踪
func accept(q: QuestDef, level: int, class_id := JobDB.default_class()) -> bool:
	if q == null or can_accept(q, level, class_id) != "":
		return false
	_begin(q)
	quest_accepted.emit(q.id)
	changed.emit()
	return true

## 记成接着的: 每个目标把它看的那一笔计数抄一份
func _begin(q: QuestDef) -> void:
	var since := PackedInt64Array()
	for g in q.goals:
		since.append(count(g.key()) if g.key() != "" else 0)
	active[q.id] = {
		"since": since,
		"tracked": q.kind == QuestDef.Kind.MAIN and tracked().size() < QuestDB.track_max,
	}

## 放弃一个接着的任务(进度不要了)。返回放没放弃
func abandon(id: String) -> bool:
	if not active.has(id):
		return false
	active.erase(id)
	changed.emit()
	return true

## 接着的任务, 按配置里的顺序
func active_list() -> Array[QuestDef]:
	var out: Array[QuestDef] = []
	for q in QuestDB.quests():
		if active.has(q.id):
			out.append(q)
	return out

## 完成过的任务(至少一次), 按配置里的顺序
func completed_list() -> Array[QuestDef]:
	var out: Array[QuestDef] = []
	for q in QuestDB.quests():
		if int(done.get(q.id, 0)) > 0:
			out.append(q)
	return out

## 完成过这个任务没有(至少一次)
func is_done(id: String) -> bool:
	return int(done.get(id, 0)) > 0

## 完成过几次
func times_done(id: String) -> int:
	return int(done.get(id, 0))

# ---------------------------------------------------------------- 交
## 交一个接着的任务: 目标都够了(主动补完时可跳过目标)才交得成, 返回 ""。
## collect 的东西不够(没过等级的时候)、奖励的道具物品栏放不下: 什么都不改, 返回原因(已翻译)。
## 交成了: 拿走 collect 的东西(keep 的不拿), 发奖, 记完成, 发 quest_completed; 转职 / 觉醒的任务在这之后才转职(报信的次序: 交了任务、
## 得了什么, 然后才是"转职为 ..."), 最后发 changed
func complete(id: String, player: Player) -> String:
	return _complete(id, player, false)

func _complete(id: String, player: Player, catching_up: bool) -> String:
	var q := QuestDB.quest(id)
	if q == null or not active.has(id):
		return I18n.t("No such quest")
	if player == null:
		return I18n.t("Objectives not met")
	var past := is_past(q, player) if catching_up else waives_goals(q, player)
	if not past:
		for i in q.goals.size():
			if progress_of(q, i, player) < q.goals[i].need():
				return I18n.t("Objectives not met")
	# 要拿走的东西(没过等级才拿): 同一种道具几个目标都要的合在一起
	var take: Dictionary = {}
	if not past:
		for g in q.goals:
			if g.type == QuestGoal.Type.COLLECT and not g.keep:
				take[g.id] = int(take.get(g.id, 0)) + g.count
	# 奖励的道具要放得下(每一种分开看: 物品栏放得下几个这种道具)
	for e: Dictionary in q.rewards.get("items", []):
		if player.inventory.room_for(ItemDB.item(str(e["id"]))) < int(e["count"]):
			return I18n.t("Inventory full")
	# 转职 / 觉醒的任务: 现在转不过去(等级不够那一档职业)就交不了, 什么都不改
	if q.advance != "":
		var blocked := JobDB.can_advance(player.class_id, player.level, q.advance)
		if blocked != "":
			return blocked
	# 先记成"交了、不算接着的", 再拿东西、转职、发奖: 它们会改物品栏 / 让人物升级, 那些信号再进来 check 的时候不能把这个任务再交一遍
	active.erase(id)
	for item_id: String in take:
		player.inventory.take_items(item_id, int(take[item_id]))
	_grant(q.rewards, player)
	done[id] = int(done.get(id, 0)) + 1
	done_day[id] = today()
	# 完成任务也是一笔(成就"完成了多少个任务"看它)
	counters["quest:"] = count("quest:") + 1
	counters["quest:" + QuestDef.KIND_NAMES[q.kind]] = count("quest:" + QuestDef.KIND_NAMES[q.kind]) + 1
	quest_completed.emit(id, q.rewards)
	if q.advance != "":
		player.advance_to(q.advance)
		_drop_closed_advances()
	changed.emit()
	_check_achievements(player)
	return ""

## 转过去了: 接着的别的转职任务自动放弃——能接的时候它们和刚交的这个是同一个职业的下一档, 现在的职业不是它们的上一档了, 再也交不成
func _drop_closed_advances() -> void:
	for id in active.keys():
		var q := QuestDB.quest(str(id))
		if q != null and q.advance != "":
			active.erase(id)

## 发奖: 经验(可能连着升级)、金币(夹在上限里)、特性点数 QP、道具(放不下的那部分就没有了: 交之前已经看过放得下)
static func _grant(rewards: Dictionary, player: Player) -> void:
	if int(rewards.get("exp", 0)) > 0:
		player.gain_exp(int(rewards["exp"]))
	if int(rewards.get("gold", 0)) > 0:
		player.inventory.add_gold(int(rewards["gold"]))
	if int(rewards.get("qp", 0)) > 0:
		player.gain_qp(int(rewards["qp"]))
	for e: Dictionary in rewards.get("items", []):
		var def := ItemDB.item(str(e["id"]))
		player.inventory.add(def, int(e["count"]), true)

## 过了等级、还没完成的主线, 按等级、配置里的顺序(没接着的也在里面)
func past_quests(player: Player) -> Array[QuestDef]:
	var out: Array[QuestDef] = []
	if player == null:
		return out
	# 同一等级的按配置里的先后: 带上下标排, 排完再把顺序写回任务表
	var rows: Array[Array] = []
	var all := QuestDB.quests()
	for i in all.size():
		if is_past(all[i], player) and not is_done(all[i].id):
			rows.append([all[i].level, i])
	rows.sort()
	for r: Array in rows:
		out.append(all[int(r[1])])
	return out

## 完成过去的任务(和 DNF 一样): 过了等级的主线(past_quests)一个一个完成掉, 接没接着都算, 奖励照发。
## 奖励放不下(物品栏满了)就停在那一个, 返回完成了几个
func catch_up(player: Player) -> int:
	var n := 0
	for q in past_quests(player):
		var begun := not active.has(q.id)
		if begun:
			_begin(q)   # 没接着的: 先替它接着(交的时候按"接着的"走)
		if _complete(q.id, player, true) != "":
			if begun:
				active.erase(q.id)   # 刚才只是替它接着的, 没交成: 不算接着
			break
		n += 1
	changed.emit()
	return n

# ---------------------------------------------------------------- 追踪
## 追踪着的任务, 按配置里的顺序
func tracked() -> Array[String]:
	var out: Array[String] = []
	for q in QuestDB.quests():
		if active.has(q.id) and bool(active[q.id]["tracked"]):
			out.append(q.id)
	return out

## 追踪 / 不追踪一个接着的任务。追踪着的已经到了 QuestDB.track_max 个就追踪不上, 返回 false
func track(id: String, on: bool) -> bool:
	if not active.has(id):
		return false
	if bool(active[id]["tracked"]) == on:
		return true
	if on and tracked().size() >= QuestDB.track_max:
		return false
	active[id]["tracked"] = on
	changed.emit()
	return true

# ---------------------------------------------------------------- NPC
## 这个 NPC 和任务有没有关系: 给这个任务 / 在它这儿交 / 接着它
func _involves(q: QuestDef, npc_id: String) -> bool:
	return q.giver == npc_id or q.turn_in == npc_id

## 在这个 NPC 那儿现在能接的任务, 按配置里的顺序(level / class_id 同 can_accept)
func available_at(npc_id: String, level: int, class_id := JobDB.default_class()) -> Array[QuestDef]:
	var out: Array[QuestDef] = []
	for q in QuestDB.quests():
		if q.giver == npc_id and can_accept(q, level, class_id) == "":
			out.append(q)
	return out

## 现在能接的任务(在谁那儿接都算, 任务手册的可接那一页用), 按配置里的顺序(level / class_id 同 can_accept)
func available_list(level: int, class_id := JobDB.default_class()) -> Array[QuestDef]:
	var out: Array[QuestDef] = []
	for q in QuestDB.quests():
		if can_accept(q, level, class_id) == "":
			out.append(q)
	return out

## 接着的、要回这个 NPC 那儿交的任务里目标都够了的, 按配置里的顺序
func ready_at(npc_id: String, player: Player) -> Array[QuestDef]:
	var out: Array[QuestDef] = []
	for q in active_list():
		if q.turn_in == npc_id and is_ready(q, player):
			out.append(q)
	return out

## 接着的、和这个 NPC 有关系、还不能交的任务, 按配置里的顺序
func pending_at(npc_id: String, player: Player) -> Array[QuestDef]:
	var out: Array[QuestDef] = []
	for q in active_list():
		if _involves(q, npc_id) and not is_ready(q, player):
			out.append(q)
	return out

## 这个 NPC 头顶的任务记号: 能交的最要紧(?), 然后是能接的(!), 最后是接着还没够的(灰的 ?)
func npc_mark(npc_id: String, player: Player) -> int:
	var mark := Mark.NONE
	for q in QuestDB.quests():
		if not _involves(q, npc_id):
			continue
		if active.has(q.id):
			if q.turn_in == npc_id and is_ready(q, player):
				return Mark.READY
			if mark == Mark.NONE:
				mark = Mark.PROGRESS
		elif q.giver == npc_id and can_accept(q, player.level if player != null else 1, player.class_id if player != null else JobDB.default_class()) == "":
			mark = Mark.AVAILABLE
	return mark

## 和这个 NPC 有没有任务上的事(能接 / 能交 / 接着没够)
func has_business(npc_id: String, player: Player) -> bool:
	return npc_mark(npc_id, player) != Mark.NONE

# ---------------------------------------------------------------- 成就
## 一个成就的条件现在到了多少(不超过它要的数, 见 QuestGoal.need); level 的那种要有人, 没人按 0 算
func achievement_progress(a: AchievementDef, player: Player) -> int:
	if a.goal.type == QuestGoal.Type.LEVEL:
		return clampi(player.level if player != null else 0, 0, a.goal.need())
	return clampi(count(a.goal.key()), 0, a.goal.need())

## 成就的称号现在在第几档(AchievementDB.stages 里的下标)
func stage() -> int:
	return AchievementDB.stage_for(points)

## 还没达成、条件够了的成就达成: 加分、发奖、发 achievement_unlocked; 分到了更高的一档发 stage_changed(一次检查只发一次)。
## 发的经验可能让人物升级、别的成就跟着够条件(比如到 10 级的那一条), 所以升了级再看一遍, 再看时又升级了的接着看。
## 发奖的时候人物升了级, Game 会再调一遍 check(Game._on_leveled_up), 那一遍是重入: 它什么都不做, 只记下"再看一遍", 由正在跑的这一遍看完这一轮再看——
## 不然里外各发一遍 stage_changed, 升级型成就正好过档的那一次横幅出两条
var _checking := false
var _again := false

func _check_achievements(player: Player) -> void:
	if _checking:
		_again = true
		return
	_checking = true
	var before := stage()
	var level := player.level
	while true:
		_again = false
		for a in AchievementDB.achievements():
			if achieved.has(a.id) or achievement_progress(a, player) < a.goal.need():
				continue
			achieved[a.id] = true
			points += a.points
			_grant(a.rewards, player)
			achievement_unlocked.emit(a)
		if player.level == level and not _again:
			break
		level = player.level
	_checking = false
	if stage() != before:
		stage_changed.emit(stage())

# ---------------------------------------------------------------- 存档
## 存档里的那一段(SaveDB 的格式, 见文件头): 接着的(每个目标接的时候的计数 / 追踪没)、完成过几次、每日任务的重置日、终身的计数、达成了的成就
func to_save() -> Dictionary:
	var list := {}
	for id in active:
		list[id] = {"since": Array(active[id]["since"]), "tracked": bool(active[id]["tracked"])}
	return {
		"active": list, "done": done.duplicate(), "day": done_day.duplicate(),
		"counters": counters.duplicate(), "achieved": achieved.keys(),
	}

## 把存档套上(SaveDB 已经校验过; data 是 quests 那一段, 没有就从头开始)。成就点按达成了的重算, 不信存档里的
func apply_save(data: Dictionary) -> void:
	active.clear()
	done.clear()
	done_day.clear()
	counters.clear()
	achieved.clear()
	points = 0
	var src: Dictionary = data.get("active", {}) if data.get("active", {}) is Dictionary else {}
	for id in src:
		var e = src[id]
		var q := QuestDB.quest(str(id))
		if q == null or not (e is Dictionary):
			continue
		var since := PackedInt64Array()
		var raw: Array = e.get("since", []) if e.get("since", []) is Array else []
		for i in q.goals.size():
			since.append(int(raw[i]) if i < raw.size() and (raw[i] is int or raw[i] is float) else 0)
		active[q.id] = {"since": since, "tracked": bool(e.get("tracked", false))}
	var done_src: Dictionary = data.get("done", {}) if data.get("done", {}) is Dictionary else {}
	for id in done_src:
		if QuestDB.quest(str(id)) != null and ItemDB.whole_number(done_src[id], 0):
			done[str(id)] = int(done_src[id])
	var day_src: Dictionary = data.get("day", {}) if data.get("day", {}) is Dictionary else {}
	for id in day_src:
		if ItemDB.whole_number(day_src[id], 0):
			done_day[str(id)] = int(day_src[id])
	var count_src: Dictionary = data.get("counters", {}) if data.get("counters", {}) is Dictionary else {}
	for key in count_src:
		if ItemDB.whole_number(count_src[key], 0):
			counters[str(key)] = int(count_src[key])
	var list: Array = data.get("achieved", []) if data.get("achieved", []) is Array else []
	for id in list:
		var a := AchievementDB.achievement(str(id))
		if a != null and not achieved.has(a.id):
			achieved[a.id] = true
			points += a.points
