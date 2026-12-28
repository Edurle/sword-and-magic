class_name ImpactDB
extends RefCounted
## data/impact_physics.json。max_hits / max_air_hits 是每只怪的连续受击 / 空中追击上限，
## max_seconds 含顿帧，recovery 为保护后最长硬直或倒地秒数。lift 为补浮空初速，falloff 逐击衰减，
## ceiling 限制补挑高度(px)，pickup 为扫地再挑倍率，slam 为下砸速度。push 为发动冲撞的初速，
## contact 为接触最低速度，rebound / transfer 分别为弹回和传递比例，bounce_lift 为反弹上抛速度。
## 速度均为 px/s。stagger 为被撞硬直、pause 为碰撞顿帧(秒)。坏表退回基础受击。
const PATH := "res://data/impact_physics.json"
const LIMITS := {
	"max_hits": 60, "max_air_hits": 20, "max_seconds": 15, "recovery": 1,
	"lift": 2000, "falloff": 1, "ceiling": 400, "pickup": 1, "slam": 4000,
	"push": 4000, "contact": 4000, "rebound": 1, "bounce_lift": 2000,
	"transfer": 1, "stagger": 1, "pause": 0.2
}
static var errors: PackedStringArray = []
static var _loaded := false
static var _config := {}

static func config() -> Dictionary:
	if not _loaded:
		_loaded = true
		var file := FileAccess.open(PATH, FileAccess.READ)
		_parse(JSON.parse_string(file.get_as_text()) if file != null else null)
		for issue in errors:
			push_warning("ImpactDB: " + issue)
	return _config

static func _parse(raw: Variant) -> void:
	errors.clear()
	_config = {}
	if not raw is Dictionary or raw.size() != LIMITS.size() or not raw.has_all(LIMITS.keys()):
		errors.append("怪物受击参数缺项或有未知字段")
		return
	for key: String in LIMITS:
		var v: Variant = raw[key]
		if not (v is float or v is int) or not is_finite(v) or v <= 0 or v > LIMITS[key]:
			errors.append("受击参数越界 " + key)
		elif key in ["max_hits", "max_air_hits"] and not ItemDB.whole_number(v, 1):
			errors.append("受击次数须为整数 " + key)
	if not errors.is_empty():
		return
	if raw.contact > raw.push or raw.max_air_hits >= raw.max_hits or raw.falloff >= 1:
		errors.append("接触速度不能超过启动速度，追击上限须低于总上限，浮空须逐击衰减")
		return
	_config = raw.duplicate(true)
