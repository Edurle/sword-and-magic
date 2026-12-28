class_name RatingDB
extends RefCounted
## data/combat_rating.json 定义评价和挑战目标。challenges 里指定反击和追击的命中次数（1 至 99）。等级门槛、各项上限、重复折算百分比和连攻里程碑按整数读取。
## 每次独立起手首次命中才延续连攻。interval 为两次命中之间允许的秒数，chain 为 [出手数, 累计分]。
const PATH := "res://data/combat_rating.json"
const RANKS := ["D","C","B","A","S","SS","SSS"]
const AXES := ["Pressure","Technique","Air play","Defense","Counters","Environment"]
const GROUPS := {"chain":0,"link":1,"switch":1,"follow":2,"pursuit":2,"dive":2,"form":2,
	"guard":3,"dodge":3,"riposte":3,"stop":4,"precision":4,"cut":4,"return":4,"opening":4,
	"trap":5,"wall":5,"collision":5}
static var errors: PackedStringArray = []
static var _loaded := false
static var _rules := {}

static func rules() -> Dictionary:
	if not _loaded:
		_loaded = true
		var file := FileAccess.open(PATH, FileAccess.READ)
		_parse(JSON.parse_string(file.get_as_text()) if file != null else null)
		for issue in errors:
			push_warning("RatingDB: " + issue)
	return _rules

static func _parse(raw: Variant) -> void:
	errors.clear()
	_rules = {}
	var issue := _validate(raw)
	if not issue.is_empty():
		errors.append(issue)
		return
	_rules = raw.duplicate(true)

static func _validate(raw: Variant) -> String:
	var keys := ["challenges","levels","limit","repeat","interval","chain","weights"]
	if not raw is Dictionary or raw.size() != keys.size() or not raw.has_all(keys):
		return "评分字段缺失或存在未知项"
	if not ItemDB.whole_number(raw.limit,20) or raw.limit > 30 or not (raw.interval is float or raw.interval is int) or not is_finite(raw.interval) or raw.interval <= 0 or raw.interval > 5:
		return "单项上限或连攻间隔无效"
	if not raw.levels is Array or raw.levels.size() != RANKS.size() or raw.levels[0] != 0 or raw.levels.back() != 100:
		return "评级门槛须从 0 到 100"
	if not raw.challenges is Dictionary or raw.challenges.size() != 2:
		return "挑战目标缺失或多余"
	for key: String in ["riposte","opening"]:
		if not ItemDB.whole_number(raw.challenges.get(key),1) or raw.challenges[key] > 99:
			return "挑战次数必须在 1 至 99 之间"
	var last := -1
	for n: Variant in raw.levels:
		if not ItemDB.whole_number(n,0) or n <= last:
			return "评级门槛必须严格递增"
		last = int(n)
	if not raw.repeat is Array or raw.repeat.is_empty() or raw.repeat.size() > 10 or raw.repeat[0] != 100:
		return "重复折算须从 100% 开始"
	last = 101
	for n: Variant in raw.repeat:
		if not ItemDB.whole_number(n,1) or n >= last:
			return "重复折算必须逐次递减"
		last = int(n)
	if not raw.chain is Array or raw.chain.is_empty():
		return "连攻里程碑不能为空"
	var steps := 1
	var points := 0
	for pair: Variant in raw.chain:
		if not pair is Array or pair.size() != 2 or not ItemDB.whole_number(pair[0],steps+1) or not ItemDB.whole_number(pair[1],points+1) or pair[0] > 100:
			return "连攻次数和分值必须同时递增"
		steps = int(pair[0])
		points = int(pair[1])
	if points != raw.limit:
		return "最后一档连攻应达到单项上限"
	if not raw.weights is Dictionary or raw.weights.size() != GROUPS.size()-1:
		return "技巧分值缺项或存在未知项"
	for key: Variant in raw.weights:
		if key == "chain" or not GROUPS.has(key) or not ItemDB.whole_number(raw.weights[key],1) or raw.weights[key] > raw.limit:
			return "无效的技巧或基础分值"
	return ""
