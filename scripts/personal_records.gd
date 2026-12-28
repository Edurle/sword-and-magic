class_name PersonalRecords
extends RefCounted
## 当前角色的一本纪录。每个地下城的每档难度独立，时间以百分之一秒存储。
## 只有 Game 在真正通关时才结算。临时追踪只在当前角色会话里保留，再战沿用。
const STATS := ["time","score","combo"]
const FEATS := ["flawless","riposte","opening","sky"]
const TITLES := {"time":"Fastest clear","score":"Best rating","combo":"Longest combo",
	"flawless":"Untouched","riposte":"Perfect riposte","opening":"Exploit the gap","sky":"Sky finisher"}
const GUIDES := {"flawless":"Clear without losing HP. Shields are allowed.",
	"riposte":"Land %d ripostes after perfect defenses.",
	"opening":"Hit an enemy during an opening %d times.",
	"sky":"Chase, hit and dive on the same foe before landing."}
const CAP := 2000000000
var _entries := {}
var _tracking := {}

static func tier(difficulty: GameData.DifficultyDef) -> String:
	return (difficulty if difficulty != null else WorldDB.difficulty(0)).id

func best(id: String, difficulty: GameData.DifficultyDef) -> Dictionary:
	return _entries.get(id,{}).get(tier(difficulty),{}).duplicate(true)

func tracked(id: String, difficulty: GameData.DifficultyDef) -> String:
	return _tracking.get([id,tier(difficulty)],"")

func toggle(id: String, difficulty: GameData.DifficultyDef, key: String) -> void:
	var slot := [id,tier(difficulty)]
	if tracked(id,difficulty) == key:
		_tracking.erase(slot)
	elif key in FEATS or (key in STATS and not best(id,difficulty).is_empty()):
		_tracking[slot] = key

func begin(run: RunLog) -> void:
	if run.def == null:
		return
	run.previous = best(run.def.id,run.difficulty)
	run.tracked = tracked(run.def.id,run.difficulty)

## 只比较本趟开始前的成绩。平纪录不报新纪录，三个最佳可来自三次不同的通关。
func settle(run: RunLog) -> void:
	if run.def == null:
		return
	if not run.finished() or not run.result.is_empty():
		return
	var last := run.previous
	var row := {"clears":mini(CAP,int(last.get("clears",0))+1), "medals":last.get("medals",{}).duplicate()}
	for key: String in STATS:
		var amount := value(run,key)
		run.result[key] = amount
		row[key] = amount if last.is_empty() or delta(run,key) > 0 else last[key]
	for key: String in FEATS:
		if completed(run,key):
			row.medals[key] = mini(CAP,int(row.medals.get(key,0))+1)
			run.medals.append(key)
	if not _entries.has(run.def.id):
		_entries[run.def.id] = {}
	_entries[run.def.id][tier(run.difficulty)] = row

static func value(run: RunLog, key: String) -> int:
	if run.result.has(key):
		return run.result[key]
	match key:
		"time": return maxi(1, roundi(run.seconds()*100.0))
		"score": return run.rating.score
		"combo": return run.rating.peak
	return 0

## 正表示进步，负表示退步。
static func delta(run: RunLog, key: String) -> int:
	if run.previous.is_empty():
		return 0
	var diff := value(run,key)-int(run.previous[key])
	return -diff if key == "time" else diff

static func completed(run: RunLog, key: String) -> bool:
	if key in STATS:
		return delta(run,key) > 0
	match key:
		"flawless": return not run.rating.injured
		"sky": return run.rating.sky_finish
		"riposte","opening": return int(run.rating.counts.get(key,0)) >= target(key)
	return false

static func target(key: String) -> int:
	return int(RatingDB.rules().get("challenges",{}).get(key,CAP))

static func guide(key: String) -> String:
	if key in ["riposte","opening"]:
		return I18n.f(GUIDES[key],[target(key)])
	return I18n.t(GUIDES[key])

static func clock(cs: int) -> String:
	return "%d:%02d.%02d" % [cs/6000,(cs/100)%60,cs%100]

static func display(key: String, n: int) -> String:
	match key:
		"time": return clock(n)
		"combo": return I18n.num(n)+" HIT"
		"score": return "%s  ·  %d" % [CombatRating.grade_for(n),n]
	return ""

static func progress(run: RunLog, key: String) -> String:
	if key in STATS:
		return display(key,value(run,key))
	if key == "flawless":
		return I18n.t("HP lost" if run.rating.injured else "Unhurt")
	if key == "sky":
		return I18n.t("Landed" if run.rating.sky_finish else "Dive now" if run.rating.chasing else "Chase first")
	var goal := target(key)
	return "%d / %d" % [mini(int(run.rating.counts.get(key,0)),goal),goal]

func to_save() -> Dictionary:
	return _entries.duplicate(true)

func apply_save(entries: Dictionary) -> void:
	_entries = entries.duplicate(true)
	_tracking.clear()

## 只接收已通关的有效关卡与难度，损坏的一行不影响同一角色的其他成绩。
static func sanitize(raw: Variant, cleared: Dictionary, errors: PackedStringArray) -> Dictionary:
	var out := {}
	if not raw is Dictionary:
		errors.append("个人纪录格式错误")
		return out
	var ranks := {}
	for d: GameData.DifficultyDef in WorldDB.difficulties():
		ranks[d.id] = d.index+1
	for id: Variant in raw:
		if not cleared.has(id) or not raw[id] is Dictionary:
			errors.append("个人纪录里的关卡无效")
			continue
		var group := {}
		for level: Variant in raw[id]:
			var row: Variant = raw[id][level]
			if not ranks.has(level) or ranks[level] > cleared[id] or not _valid(row):
				errors.append("地牢 %s 的个人纪录无效" % id)
				continue
			var entry := {"clears":int(row.clears),"time":int(row.time),"combo":int(row.combo),
				"score":int(row.score),"medals":{}}
			for key: Variant in row.medals:
				var count: Variant = row.medals[key]
				if key in FEATS and ItemDB.whole_number(count,1) and count <= entry.clears:
					entry.medals[key] = int(count)
				else:
					errors.append("地牢 %s 的挑战次数无效" % id)
			group[level] = entry
		if not group.is_empty():
			out[id] = group
	return out

static func _valid(row: Variant) -> bool:
	if not row is Dictionary or not row.get("medals") is Dictionary:
		return false
	for key: String in ["clears","time","combo","score"]:
		if not ItemDB.whole_number(row.get(key),1 if key in ["clears","time"] else 0) or row[key] > CAP:
			return false
	return row.score <= 100
