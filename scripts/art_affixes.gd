class_name ArtAffixes
extends RefCounted
## 散件秘技。词条只存属性键和数值。职业链决定目标技能，回响与追击分别跟随前两种等级词缀。
## data/art_affixes.json 按基础职业列出四个不同的主动攻击。等级上限为额外等级，追加威力以百分比表示。
## 此表只在用到秘技时载入。装备库不依赖技能表，试穿、训练和战斗共用这份映射。
const PATH := "res://data/art_affixes.json"
const RANKS := ["art_edge", "art_point", "art_sweep", "art_finish"]
const TRIGGERS := {"art_echo": "art_edge", "art_crit": "art_point"}
const FIELDS := ["rank_cap", "echo_cap", "crit_cap", "crit_cooldown_ms", "delay_ms"]
static var _rules := {}
static var _loaded := false
static var errors: Array[String] = []

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	_rules = parse(raw, errors)
	for message in errors:
		push_warning("ArtAffixes: " + message)

static func parse(raw: Variant, issues: Array[String]) -> Dictionary:
	if not raw is Dictionary or not raw.get("jobs") is Dictionary:
		issues.append("缺少 jobs 职业秘技表")
		return {}
	var result := {}
	for field: String in raw:
		if field not in FIELDS and field != "jobs":
			issues.append("未知秘技设置 " + field)
	for key: String in FIELDS:
		var limit := 10 if key == "rank_cap" else (100 if key.ends_with("_cap") else 60000)
		if not ItemDB.whole_number(raw.get(key), 1) or raw[key] > limit:
			issues.append("%s 必须为 1 至 %d 的整数" % [key, limit])
			return {}
		result[key] = int(raw[key])
	var jobs := {}
	for job: String in raw.jobs:
		var row: Variant = raw.jobs[job]
		if not JobDB.has(job) or not JobDB.def(job).is_base() or not row is Dictionary or row.size() != RANKS.size():
			issues.append("%s 需要基础职业与四个技能" % job)
			continue
		var seen := {}
		for key: String in RANKS:
			var skill := SkillDB.skill(str(row.get(key, "")))
			if skill == null or skill.type != SkillDef.Type.ATTACK or not skill.open_to(job) or seen.has(skill.id):
				issues.append("%s.%s 需要本职业不重复的攻击技能" % [job, key])
				break
			seen[skill.id] = true
		if seen.size() == RANKS.size():
			jobs[job] = row.duplicate()
	for base in JobDB.base_classes():
		if not raw.jobs.has(base.id):
			issues.append("%s 缺少秘技配置" % base.id)
	result.jobs = jobs
	return result

static func special(key: String) -> bool:
	return key in RANKS or key in TRIGGERS

static func target(key: String, job: String) -> String:
	if not special(key) or job.is_empty():
		return ""
	ensure_loaded()
	var jobs: Dictionary = _rules.get("jobs", {})
	if not jobs.has(job):
		var path := JobDB.line(job)
		if path.is_empty():
			return ""
		job = path[0].id
	return jobs.get(job, {}).get(TRIGGERS.get(key, key), "")

static func cap(key: String) -> int:
	if not special(key):
		return 0
	ensure_loaded()
	return int(_rules.get("rank_cap" if key in RANKS else ("echo_cap" if key == "art_echo" else "crit_cap"), 0))

## 只算穿在身上的完好散件。相同等级键封顶，多个触发词缀只叠倍率，不叠次数。
static func power(stats: Dictionary, key: String) -> int:
	if not stats.has(key) or not special(key):
		return 0
	return clampi(int(stats[key]), 0, cap(key))

static func bonus(stats: Dictionary, job: String, id: String) -> int:
	if not id.is_empty():
		for key: String in RANKS:
			if stats.has(key) and target(key, job) == id:
				return power(stats, key)
	return 0

static func cooldown() -> float:
	ensure_loaded()
	return float(_rules.get("crit_cooldown_ms", 0)) / 1000.0

static func delay() -> float:
	ensure_loaded()
	return float(_rules.get("delay_ms", 0)) / 1000.0
