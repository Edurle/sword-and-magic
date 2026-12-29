class_name RuneMotion
extends RefCounted
## 符文只编辑这次施放的原生判定。星盘、随行已经生效，职业传奇和珠宝共鸣随后读取结果。
## power 是每个受影响段的伤害百分比。支线、反射、零伤害和其他技能的派生段原样保留。

## 实战与试配共用同一顺序。武器系涉及末击、渴战计时，资源系只在这里处理各段倍率。
static func inscribe(p: Player, def: SkillDef, move: AttackDef, rule: Dictionary, chart: StarBook, live: bool, form: String) -> void:
	if rule.is_empty():
		return
	if rule.get("job","") in ["warrioress","archer"]:
		WeaponRunes.apply(p,def,move,rule,chart,live,form)
	else:
		apply(move,rule)

static func apply(move: AttackDef, rule: Dictionary) -> void:
	if move == null or move.skill.is_empty() or move.branch or move.returned or rule.is_empty():
		return
	var id := str(rule.get("id", ""))
	var power := int(rule.get("power", 0))
	if power <= 0:
		return
	var hits := [move] + move.segments
	for i in range(hits.size() - 1, -1, -1):
		var hit: AttackDef = hits[i]
		if hit.branch or hit.returned or hit.damage <= 0 or hit.skill != move.skill \
				or hit.kind not in [AttackDef.Kind.MELEE, AttackDef.Kind.SHOT, AttackDef.Kind.FIELD]:
			continue
		match id:
			"bloom":
				if hit.kind == AttackDef.Kind.SHOT:
					continue
				_bloom(hit, rule["size"] / 100.0)
			"fan":
				if hit.kind != AttackDef.Kind.SHOT:
					continue
				hit.spread += rule.slope
			"twin":
				if hit.kind == AttackDef.Kind.FIELD or hit.pulse_only:
					continue
				_twin(move, hits, i, power)
				return
			"tempo":
				if hit.kind != AttackDef.Kind.FIELD or hit.field_time <= hit.interval:
					continue
				hit.interval *= rule.interval / 100.0
			"pursuit":
				hit.aerial += rule.aerial
			"surge", "haste", "kiln", "vent", "bank", "spectrum", "cycle", "primer":
				pass
			_:
				return
		hit.damage = maxi(1, roundi(hit.damage * power / 100.0))

## HitArea 和表现配置可被多次施放共用。扩展时另建一份，矩形从中心放大，圆与椭圆保留圆心。
## 技能落点、特效挂点、离地高度及角色位移都不随面积移动。
static func _bloom(hit: AttackDef, factor: float) -> void:
	if hit.kind == AttackDef.Kind.FIELD:
		hit.radius *= factor
	if hit.kind == AttackDef.Kind.MELEE or hit.area != null:
		var base := hit.ground_area()
		var area := HitArea.new()
		area.shape = base.shape
		area.offset = base.offset
		area.size = base.size * factor
		if area.shape == HitArea.Shape.RECT:
			area.offset += (base.size - area.size) * 0.5
		hit.area = area
	hit.fx_size *= factor
	for key: String in ["visual", "fx"]:
		var visual: Dictionary = hit.get(key)
		if not visual.is_empty():
			hit.set(key, visual.merged({"scale":visual.get("scale", Vector2.ONE) * factor}, true))

## 只拆最后一段，复用叠响的末击控制、施放去重及凝神规则。星缚等控制异常也只留给末击。
static func _twin(move: AttackDef, hits: Array, index: int, power: int) -> void:
	var cfg := StarMotion.rules()
	if cfg.is_empty():
		return
	var tail: AttackDef = hits[index]
	move.segments = []
	tail.damage = maxi(1, roundi(tail.damage * power / 100.0))
	var pair := StarMotion._echo([tail], cfg.merged({"beats":2}, true))
	var second: AttackDef = pair.back()
	second.bond_cast = tail.bond_cast
	if AilmentDB.controls(tail.ailment.get("kind", "")):
		tail.ailment = {}
	hits.insert(index + 1, second)
	_space_hits(hits.filter(func(part: AttackDef) -> bool:
		return part.skill == move.skill and not part.branch and not part.returned))
	move.segments = hits.slice(1)

## Entity 一帧只能放出一段，且要等近身判定收完。高攻速下推迟收招，短促前冲摊到整帧，路程不变。
static func _space_hits(hits: Array) -> void:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var next := 0.0
	for hit: AttackDef in hits:
		var span := maxf(0.0, hit.active_to - hit.active_from)
		hit.active_from = maxf(next, hit.active_from)
		if hit.kind == AttackDef.Kind.MELEE and span > 0.0 and span < tick:
			hit.lunge *= span / tick
			span = tick
		hit.active_to = hit.active_from + span
		next = hit.active_from + tick
		if hit.kind == AttackDef.Kind.MELEE:
			next = maxf(next, hit.active_to)
	var last: AttackDef = hits.back()
	for hit: AttackDef in hits:
		hit.duration = maxf(hit.duration, next)
		hit.cancel_from = maxf(hit.cancel_from, last.active_to)
