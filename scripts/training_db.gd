class_name TrainingDB
extends RefCounted
## data/training.json 选择现有关卡的场景与可对练的怪。formations 各点为相对玩家的脚点偏移，
## offset 为玩家距房间中心的水平偏移。endurance 是练习用高血量，respawn 为补位秒数。
## drill 为读招练习的出手顺序。怪物 ID 取普攻，怪物 ID/技能名取指定技能，不复制数值表。
## 最后两组分别为墙边单靶、双靶碰撞。墙边站位以右墙为基准向左留 offset，仍然面朝右。
const WALL := 4
const PAIR := 5
const PATH := "res://data/training.json"
static var errors: PackedStringArray = []
static var _loaded := false
static var _config := {}

static func config() -> Dictionary:
	if not _loaded:
		_loaded = true
		var file := FileAccess.open(PATH,FileAccess.READ)
		_parse(JSON.parse_string(file.get_as_text()) if file != null else null)
		for issue in errors:
			push_warning("TrainingDB: " + issue)
	return _config

static func lesson(key: String, shot := false) -> AttackDef:
	var path := key.split("/")
	if not MonsterDB.has(path[0]) or path.size() > 2:
		return null
	var source := MonsterDB.monster(path[0])
	if source.ally or source.underling:
		return null
	var action := source.attack
	if path.size() == 2:
		action = null
		for skill in source.skills:
			if skill.display_name == path[1]:
				action = skill.attack
				break
	if action == null or action.targeted:
		return null
	if shot:
		return action if action.kind == AttackDef.Kind.SHOT and not action.pierce and not action.returning and not action.branch else null
	if action.kind not in [AttackDef.Kind.MELEE, AttackDef.Kind.FIELD]:
		return null
	for beat: AttackDef in action.segments:
		if beat.kind != AttackDef.Kind.MELEE:
			return null
	return action

static func _parse(raw: Variant) -> void:
	errors.clear()
	_config = {}
	var fields := ["stage","targets","formations","offset","endurance","respawn","drill","intercept"]
	if not raw is Dictionary or raw.size() != fields.size() or not raw.has_all(fields):
		errors.append("训练参数缺少字段或存在未知项")
		return
	if not raw.stage is String or WorldDB.dungeon(raw.stage) == null:
		errors.append("训练场地无效")
	for k: String in ["offset","endurance","respawn"]:
		if not ItemDB.whole_number(raw[k],1) and not (k == "respawn" and raw[k] is float and is_finite(raw[k]) and raw[k] > 0):
			errors.append("训练数值无效 " + k)
			return
	if raw.offset > 430 or raw.endurance > 100000000 or raw.respawn > 15:
		errors.append("训练参数越界")
	if not raw.intercept is String or lesson(raw.intercept,true) == null:
		errors.append("截弹练习需要普通直射弹")
	if not raw.drill is Array or raw.drill.is_empty() or raw.drill.size() > 12:
		errors.append("读招练习需要一至十二招")
	else:
		for key: Variant in raw.drill:
			if not key is String or lesson(key) == null:
				errors.append("无效的练习招式")
				break
	if not raw.targets is Array or raw.targets.size() < 1 or raw.targets.size() > 8:
		errors.append("训练对手数量无效")
	else:
		var known := {}
		for id: Variant in raw.targets:
			if not id is String or not MonsterDB.has(id) or known.has(id) or MonsterDB.monster(id).ally or MonsterDB.monster(id).underling:
				errors.append("训练对手无效或重复")
				break
			known[id] = true
	if not raw.formations is Array or raw.formations.size() != 6:
		errors.append("需要单体、横排、错位、围攻、墙边和双靶六种站位")
	else:
		for i in raw.formations.size():
			var pack: Variant = raw.formations[i]
			if not pack is Array or pack.size() != [1,3,3,5,1,2][i]:
				errors.append("训练站位数量无效")
				continue
			for pos: Variant in pack:
				if not pos is Array or pos.size() != 2 or not ItemDB.whole_number(pos[0],1) or not (pos[1] is float or pos[1] is int) or not is_finite(pos[1]) or absf(pos[0]-raw.offset) > 450 or (i == WALL and pos[0] > raw.offset - Arena.SIDE_INSET) or absf(pos[1]) > 98:
					errors.append("训练脚点越界")
					break
	if errors.is_empty():
		var row: Array = raw.formations[PAIR]
		if row[0][1] != row[1][1] or row[0][0] >= row[1][0]:
			errors.append("双靶应同线且由近及远")
	if errors.is_empty():
		_config = raw.duplicate(true)
