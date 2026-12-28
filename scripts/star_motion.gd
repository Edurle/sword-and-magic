class_name StarMotion
extends RefCounted
## 三种形态只改本次施放的直击。特殊星随行另行处理技能原生的持续区域。装备、职业和空中形态先结算，星盘再重排时间轴。
## 界面用 SkillDB.attack 新建一份再调 apply 即可预览，无须玩家、房间或随机数。
## 珠宝覆盖只合并到本次施放的规则副本，单段与多段拆分次数由 beats / double 指定。
## echo / split 为单段拆三、原多段各拆二的每段百分比，focus / bind 为合击和束缚的百分比。
## *_ms 单位毫秒，focus_poise 为战士额外破韧，shock_damage 为感电每秒魔攻百分比。
const PATH := "res://data/star_motion.json"
const LIMITS := {
	"echo":[1, 60], "split":[1, 90], "echo_gap_ms":[20, 250],
	"focus":[101, 250], "focus_delay_ms":[20, 400], "focus_poise":[1, 10], "bind":[1, 99],
	"root_ms":[100, 3000], "shock_ms":[1000, 8000], "shock_damage":[1, 100],
}
static var errors: PackedStringArray = []
static var _loaded := false
static var _rules := {}

static func rules() -> Dictionary:
	if not _loaded:
		_loaded = true
		var file := FileAccess.open(PATH, FileAccess.READ)
		_parse(JSON.parse_string(file.get_as_text()) if file != null else null)
		for issue in errors:
			push_warning("StarMotion: " + issue)
	return _rules

static func _parse(raw: Variant) -> void:
	errors.clear()
	_rules = {}
	if not raw is Dictionary or raw.size() != LIMITS.size() or not raw.has_all(LIMITS.keys()):
		errors.append("星盘改型字段缺失或存在未知项")
		return
	for key: String in LIMITS:
		var bounds: Array = LIMITS[key]
		if not ItemDB.whole_number(raw[key], bounds[0]) or raw[key] > bounds[1]:
			errors.append("星盘改型 %s 应为 %d 至 %d 之间的整数" % [key, bounds[0], bounds[1]])
			return
	_rules = raw.duplicate()

## 沿用 Field 自带的跟随与视觉挂载，改在脚下起手。装备派生和原本就跟随的部分不重复衰减。
static func drift(move: AttackDef, cfg: Dictionary) -> void:
	if cfg.is_empty() or move.skill not in cfg.skills:
		return
	for part: AttackDef in [move]+move.segments:
		if part.kind != AttackDef.Kind.FIELD or part.follow or part.field_time <= part.interval or part.skill != move.skill:
			continue
		part.follow = true
		part.reach = 0.0
		if cfg.has("cadence"):
			part.interval *= cfg.cadence/100.0
		if part.damage > 0:
			part.damage = maxi(1,roundi(part.damage*cfg.percent/100.0))

static func apply(move: AttackDef, form: String, mods: Dictionary) -> void:
	if move == null or move.skill.is_empty() or form not in ["echo", "focus", "bind"]:
		return
	var cfg := rules()
	if cfg.is_empty():
		return
	if mods.has(form):
		cfg = cfg.merged(mods[form],true)
	var hits: Array = [move] + move.segments
	for hit: AttackDef in hits:
		if hit.branch or hit.returned or hit.pulse_only or hit.damage <= 0 or hit.skill != move.skill \
				or hit.kind not in [AttackDef.Kind.MELEE, AttackDef.Kind.SHOT]:
			return
	# 空战和连段系统持有首段引用，保留它。拆段前先摘掉后续判定，副本不能再携带原来的段列表。
	move.segments = []
	var percent := int(cfg[form])
	match form:
		"echo":
			if hits.size() > 1:
				percent = int(cfg.split)
			hits = _echo(hits, cfg)
		"focus":
			_focus(move, hits, int(cfg.focus_poise), cfg.focus_delay_ms / 1000.0)
			hits = [move]
		"bind":
			# 挑飞会清除束缚。保留震波、聚怪与伤害，只替换本次施放的规则，不改装备模板。
			for hit: AttackDef in hits:
				_hold(hit)
				if hit.afterwave.get("lift", 0) > 0:
					hit.afterwave = hit.afterwave.merged({"lift":0}, true)
			var impact: Dictionary = move.gear_cast.get("impact", {})
			if impact.get("lift", 0) > 0:
				move.gear_cast.impact = impact.merged({"lift":0}, true)
			var last: AttackDef = hits.back()
			if last.ailment.is_empty():
				last.ailment = {"kind":"root", "chance":100.0, "time":cfg.root_ms / 1000.0}
	var chance := clampi(int(mods.get("afflict", 0)), 0, 100)
	var power := 1.0 + float(mods.get("power", 0)) / 100.0
	for hit: AttackDef in hits:
		var base := roundi(hit.damage * percent / 100.0)
		hit.damage = maxi(1, roundi(base * power) + int(mods.get("flat", 0)))
		hit.poise += int(mods.get("poise", 0))
		hit.stun += float(mods.get("stun", 0)) / 1000.0
		# 仍经 BattleSpace 和 try_ailment，尊重免疫、抗性、护盾及已有异常。
		if chance > 0 and hit.ailment.is_empty():
			hit.ailment = {"kind":"shock", "chance":float(chance), "time":cfg.shock_ms / 1000.0, "damage":float(cfg.shock_damage)}
	move.segments = hits.slice(1)

static func _hold(hit: AttackDef) -> void:
	hit.launch = 0.0
	hit.down = 0.0
	hit.knockback = 0.0
	hit.hook = false

## 不改变原段起手时刻。前冲技切分原窗口，保持总位移。其余技能在下一段或收招前均匀排开。
static func _echo(hits: Array, cfg: Dictionary) -> Array:
	var result := []
	var count := int(cfg.get("beats",3)) if hits.size() == 1 else int(cfg.get("double",2))
	for i in hits.size():
		var hit: AttackDef = hits[i]
		var start := hit.active_from
		var end := hit.duration if i == hits.size() - 1 else (hits[i + 1] as AttackDef).active_from
		var span := hit.active_to - start
		var stride := minf(cfg.echo_gap_ms / (1000.0 * hit.speed), (end - start) / count)
		if hit.lunge != 0.0 and hit.kind == AttackDef.Kind.MELEE:
			stride = span / count
		var group := [hit]
		for j in range(1, count):
			var copy := hit.duplicate() as AttackDef
			# Resource.duplicate 不含运行时字段。保留施放去重记录，凝神仅在原段判定一次。
			copy.gear_cast = hit.gear_cast
			copy.necklace_cast = hit.necklace_cast
			copy.link_seed = hit.link_seed
			copy.reaction = hit.reaction
			copy.afterwave = hit.afterwave
			copy.aim_gain = 0
			group.append(copy)
		for j in count:
			var part: AttackDef = group[j]
			part.active_from = start + stride * j
			part.active_to = minf(start + stride * (j + 1), part.active_from + span)
			part.hitstop /= count
			if j < count - 1:
				# 末击才负责吹飞、破韧、消耗印记和装备震波。提前击飞会使紧随其后的几段挥空。
				_hold(part)
				part.poise = 0
				part.finish = {}
				part.debuff = {}
				part.afterwave = {}
			result.append(part)
	var last: AttackDef = result.back()
	for part: AttackDef in result:
		part.cancel_from = maxf(part.cancel_from, last.active_to)
	return result

## 合击沿用末击的时机、判定、表现和消耗印记效果，继承整招已有的破韧、位移及凝神。
static func _focus(move: AttackDef, hits: Array, bonus: int, delay: float) -> void:
	if hits.size() == 1:
		# 单段招式没有等待末段的代价，额外前摇跟随技能速度。保留原判定窗口与后摇。
		delay /= move.speed
		move.active_from += delay
		move.active_to += delay
		move.duration += delay
		move.cancel_from += delay
		move.poise += bonus
		return
	var distance := 0.0
	for hit: AttackDef in hits:
		distance += hit.lunge * (hit.active_to - hit.active_from)
		if hit != move:
			move.damage += hit.damage
			move.poise += hit.poise
			move.aim_gain += hit.aim_gain
			move.air_aim += hit.air_aim
	var last: AttackDef = hits.back()
	for key: String in ["active_from","active_to","box","area","follow","impact","fx","fx_hit","visual","stun",
			"hitstop","knockback","launch","down","hook","finish","debuff","afterwave","ailment","back","aerial","dot_crit"]:
		move.set(key, last.get(key))
	move.poise += bonus
	move.lunge = distance / maxf(0.001, move.active_to - move.active_from)
