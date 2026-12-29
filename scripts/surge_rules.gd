class_name SurgeRules
extends RefCounted
## 条件词缀沿用散件词条格式。持续时间用毫秒，阈值用整数百分比，错误配置整组停用。
const KEYS := ["surge_dodge","surge_area","surge_chain"]
const LIMITS := {"dodge_ms":[100,10000], "hp_pct":[1,99], "hits":[2,20], "chain_ms":[100,10000]}

static func parse(data: Variant, fail: Callable) -> Dictionary:
	if not data is Dictionary or data.size() != LIMITS.size() or not data.has_all(LIMITS.keys()):
		fail.call("affix.variable.surges 需要完整的触发参数")
		return {}
	var result := {}
	for key: String in LIMITS:
		var bounds: Array = LIMITS[key]
		if not ItemDB.whole_number(data[key],bounds[0]) or data[key] > bounds[1]:
			fail.call("触发参数 %s 必须是 %d 至 %d 的整数" % [key,bounds[0],bounds[1]])
			return {}
		result[key] = int(data[key])
	return result
