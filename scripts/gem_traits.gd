class_name GemTraits
extends RefCounted
## 普通珠宝的两条词缀。data/gem_traits.json 中 cost 为重铸星尘，lock_cost 为锁一行的额外星尘。
## stats 和 skills 均按键列出一至三档的正整数，依次严格递增。每档等概率。
## 只保存 [{key, tier}, {key, tier}]。数值查表，前缀直接加人物属性，后缀只进星盘改型。
## 基础倍率按百分点相加，stun、bind 单位毫秒。传奇珠宝没有词缀。
const FILE := "res://data/gem_traits.json"
const STATS := {
	"hp":200, "str":20, "int":20, "attack_speed":10, "cast_speed":10,
	"move_speed":10, "cd_recovery":10, "ailment_resist":20, "all_res":10,
}
const SKILLS := {"flat":10, "power":10, "stun":150, "afflict":20, "echo":5, "focus":15, "bind":500}
const TIERS := 3
static var errors := PackedStringArray()
static var _loaded := false
static var _rules := {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(FILE,FileAccess.READ)
	var raw: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
	var issue := validate(raw)
	if issue != "":
		errors.append(issue)
		push_warning("GemTraits: "+issue)
		return
	_rules = raw

static func validate(raw: Variant) -> String:
	if not ConstellationDB._keys(raw,["cost","lock_cost","stats","skills"]):
		return "珠宝词缀配置缺失或有未知项"
	if not ConstellationDB._positive(raw.cost) or not ConstellationDB._positive(raw.lock_cost):
		return "重铸和锁定的星尘费用错误"
	for group: String in ["stats","skills"]:
		var bounds := STATS if group == "stats" else SKILLS
		if not ConstellationDB._keys(raw[group],bounds.keys()):
			return "珠宝词缀种类错误"
		for key: String in bounds:
			var values: Variant = raw[group][key]
			if not JewelDB._nums(values,TIERS,1,bounds[key]) or values[0] >= values[1] or values[1] >= values[2]:
				return "珠宝词缀 %s 的三档数值无效" % key
	return ""

static func cost() -> int:
	ensure_loaded()
	return int(_rules.get("cost",0))

static func lock_cost() -> int:
	ensure_loaded()
	return int(_rules.get("lock_cost",0))

## 旧档校验不依赖当前数值表是否加载成功，缺表只暂停重铸和词缀加成。
static func _line(line: Variant, pool: Dictionary) -> bool:
	return ConstellationDB._keys(line,["key","tier"]) and line.key is String and pool.has(line.key) \
		and ItemDB.whole_number(line.tier,1) and line.tier <= TIERS

static func valid(lines: Variant) -> bool:
	return lines is Array and lines.size() == 2 and _line(lines[0],STATS) and _line(lines[1],SKILLS)

## 每行把「词条 × 档次」摊平，跳过旧行对应的唯一格。可抽中同词不同档，且每个未锁行只抽一次。
static func roll(rng: RandomNumberGenerator, current: Array = [], locked := -1) -> Array:
	ensure_loaded()
	if _rules.is_empty() or rng == null or locked < -1 or locked > 1:
		return []
	if current.is_empty():
		if locked != -1:
			return []
	elif not valid(current):
		return []
	var result := []
	for i in 2:
		if i == locked:
			result.append(current[i].duplicate())
			continue
		var keys := STATS.keys() if i == 0 else SKILLS.keys()
		var size := keys.size()*TIERS
		var pick := rng.randi_range(0,size-1 if current.is_empty() else size-2)
		if not current.is_empty():
			var previous := keys.find(current[i].key)*TIERS+int(current[i].tier)-1
			if pick >= previous:
				pick += 1
		result.append({"key":keys[floori(pick/float(TIERS))],"tier":pick%TIERS+1})
	return result

static func value(line: Dictionary) -> int:
	ensure_loaded()
	if _rules.is_empty():
		return 0
	var stat := STATS.has(line.get("key"))
	if not _line(line,STATS if stat else SKILLS):
		return 0
	var pool: Dictionary = _rules.stats if stat else _rules.skills
	return int(pool[line.key][int(line.tier)-1])

static func describe(line: Dictionary) -> String:
	var n := value(line)
	if n == 0:
		return ""
	var key: String = line.key
	match key:
		"all_res": return I18n.f("All resistances +%d",[n])
		"echo": return I18n.f("Echo per hit +%d%%",[n])
		"focus": return I18n.f("Starfall power +%d%%",[n])
		"bind": return I18n.f("Seal root +%d ms",[n])
	if STATS.has(key):
		return ItemDB.stat_name(key)+" "+ItemDB.format_stat(key,n)
	return I18n.f(StarText.TERMS[key],[n])

## 只从已点亮的镶孔取当前行；待选结果、暗孔和传奇均不参与。
static func _active(box: JewelCase, lit: Dictionary, index: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for root: String in box.sockets:
		var id: String = box.sockets[root]
		if not lit.has(root) or not JewelDB.catalog.has(id):
			continue
		var lines := box.lines(id)
		if valid(lines):
			out.append(lines[index])
	return out

static func add_stats(total: Dictionary, box: JewelCase, lit: Dictionary) -> void:
	for line: Dictionary in _active(box,lit,0):
		var n := value(line)
		if n <= 0:
			continue
		if line.key == "all_res":
			for element: String in ItemDB.ELEMENTS:
				var key := "res_"+element
				total[key] = int(total.get(key,0))+n
		else:
			total[line.key] = int(total.get(line.key,0))+n

## 先沿用珠宝本身的改型（如雷鸣晶的四段），再把专精加到本次副本，不改星盘原表。
static func add_mods(out: Dictionary, box: JewelCase, lit: Dictionary) -> void:
	for line: Dictionary in _active(box,lit,1):
		var n := value(line)
		if n <= 0:
			continue
		var key: String = line.key
		if key not in ConstellationDB.FORMS:
			out[key] = int(out.get(key,0))+n
			continue
		if not lit.has(key) or StarMotion.rules().is_empty():
			continue
		var edit: Dictionary = out.get(key,{})
		var fields := ["echo","split"] if key == "echo" else ["root_ms" if key == "bind" else "focus"]
		for field: String in fields:
			edit[field] = int(edit.get(field,StarMotion.rules()[field]))+n
		out[key] = edit
