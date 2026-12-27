class_name BuildMotion
extends Node
## 只改本次施放创建的攻击实例。位移、飞行轨迹、近身判定与触发的震波都沿用战斗系统。
## 额外地裂按出手点和朝向逐跳延伸。离场、死亡或离开原房间即停，途中换装不改已发出的效果。
## 先确定技能形态，再按出手时的词条快照修改射程、区域、前冲。衍生区域不再触发装备。
const WAVE_GAP := 0.15
const ORBIT_GAP := 0.36
var _caster: Player
var _arena: Arena
var _center: Vector2
var _stride: float
var _remaining: int
var _delay := WAVE_GAP
var _pulse: AttackDef

static func apply(first: AttackDef, rule: Dictionary, stamp: Dictionary) -> void:
	var hits: Array = [first] + first.segments
	for hit: AttackDef in hits:
		hit.gear_cast = stamp
	if rule.is_empty():
		return
	match rule.pattern:
		"fan", "return":
			for shot: AttackDef in hits:
				if rule.has("art"):
					shot.visual = SkillDB.skill(rule.art).hits[0].visual
				shot.range = rule.get("range", shot.range)
				if rule.pattern == "fan":
					# Projectile 的三路共用去重记录。让散射的强项留在纵深覆盖上。
					shot.spread = rule.slope
				else:
					shot.pierce = true
					shot.returning = true
					shot.damage = maxi(1, roundi(shot.damage * 0.72))
		"rush":
			var window := 0.0
			for hit: AttackDef in hits:
				window += hit.active_to - hit.active_from
			for hit: AttackDef in hits:
				hit.lunge = rule.distance / maxf(0.05, window)
				hit.follow = true
				hit.fx = _resized(hit.fx, Vector2(1.22, 1.14))
		"sweep":
			first.area = HitArea.ellipse(0, 0, rule.reach, rule.depth)
			first.knockback = 84
			first.launch = rule.lift
			first.fx = _resized(first.fx, Vector2(1.72, 1.26))
		"basin", "geyser":
			var factor := Vector2(rule.scale, rule.scale)
			first.radius *= factor
			first.visual = _resized(first.visual, factor)
			first.fx = _resized(first.fx, factor)
			if rule.pattern == "geyser":
				first.launch = rule.lift
			else:
				first.reach += 32.0
		"anchor":
			first.follow = false
			first.reach = rule.reach
			first.pull = rule.pull
		"wave", "orbit":
			if rule.has("art"):
				var last: AttackDef = hits.back()
				last.afterwave = rule
			else:
				first.follow = true
				first.reach = 0.0
				first.pull = rule.pull
				first.fx = {}

## 普通攻击技能、单件变招、魔法石强化走同一条路线。区域的视觉跟着判定一起放大。
static func modify(move: AttackDef, mods: Dictionary) -> void:
	if mods.is_empty():
		return
	var last: AttackDef = move if move.segments.is_empty() else move.segments.back()
	for hit: AttackDef in [move] + move.segments:
		if hit.kind == AttackDef.Kind.FIELD:
			hit.pull += mods.get("field_pull", 0)
			if mods.has("field_size"):
				var factor := Vector2.ONE * (1.0 + float(mods.field_size) / 100.0)
				hit.radius *= factor
				hit.visual = _resized(hit.visual, factor)
				hit.fx = _resized(hit.fx, factor)
		elif hit.kind == AttackDef.Kind.SHOT:
			hit.range *= 1.0 + float(mods.get("shot_range", 0)) / 100.0
		if hit.lunge > 0 and hit.kind == AttackDef.Kind.MELEE:
			hit.lunge *= 1.0 + float(mods.get("rush_distance", 0)) / 100.0
			if hit == last:
				hit.launch = maxf(hit.launch, mods.get("rush_lift", 0))

## 冲击以真正命中的位置为中心，继承原段伤害类型。一次脉冲，不能反过来给原招续费。
static func impact(player: Player, source: AttackDef, center: Vector2, rule: Dictionary) -> void:
	if player.arena == null or rule.get("art", "") == "":
		return
	var sample: Dictionary = SkillDB.skill(rule.art).hits[0]
	var blast := AttackDef.new()
	blast.kind = AttackDef.Kind.FIELD
	blast.skill = source.skill
	blast.branch = true
	blast.magic = source.magic
	blast.elements.assign(source.elements)
	blast.damage = maxi(1, roundi(source.damage * float(rule.damage) / 100.0))
	blast.knockback = 0
	blast.hitstop = 0
	blast.stun = 0.1
	blast.pull = rule.get("pull", 0)
	blast.launch = rule.get("lift", 0)
	blast.pulse_only = true
	blast.interval = 1.0
	blast.field_time = 0.44
	blast.radius = Vector2(176, 86)
	blast.visual = _resized(sample.visual, blast.radius / sample.radius)
	modify(blast, source.gear_cast.mods)
	Field.open(player.arena, player, blast, center)

static func _resized(source: Dictionary, factor: Vector2) -> Dictionary:
	if source.is_empty():
		return {}
	var visual := source.duplicate()
	visual.scale = source.get("scale", Vector2.ONE) * factor
	visual.offset = source.get("offset", Vector2.ZERO) * factor
	return visual

## 在原招的末段真正打出时创建。继承职业、属性和末段的伤害基数，不再复制印记、吸血奖励或触发器。
static func release(player: Player, source: AttackDef) -> void:
	var rule := source.afterwave
	if rule.is_empty() or player.arena == null:
		return
	var orbit: bool = rule.pattern == "orbit"
	var sample: Dictionary = SkillDB.skill(rule.art).hits[0]
	var pulse := AttackDef.new()
	pulse.kind = AttackDef.Kind.FIELD
	pulse.skill = source.skill
	pulse.branch = true
	pulse.magic = source.magic
	pulse.elements.assign(source.elements)
	pulse.damage = maxi(1, roundi(source.damage * float(rule.damage) / 100.0))
	pulse.stun = 0.12
	pulse.knockback = 0
	pulse.hitstop = 0
	pulse.pull = rule.get("pull", 0)
	pulse.pull_to_owner = rule.get("step", 0) < 0
	pulse.launch = rule.get("lift", 0)
	pulse.follow = orbit
	pulse.interval = ORBIT_GAP if orbit else 1.0
	pulse.field_time = 0.32 + ORBIT_GAP * (rule.beats - 1) if orbit else 0.44
	pulse.pulse_only = true
	pulse.radius = Vector2(217, 102) if orbit else Vector2(153, 78)
	pulse.visual = _resized(sample.visual, pulse.radius / sample.radius)
	modify(pulse, source.gear_cast.get("mods", {}))
	if orbit:
		Field.open(player.arena, player, pulse)
		return
	var wave := BuildMotion.new()
	wave._caster = player
	wave._arena = player.arena
	wave._center = player.global_position + Vector2(rule.reach * player.facing, 0)
	wave._stride = rule.step * player.facing
	wave._remaining = rule.beats
	wave._pulse = pulse
	player.arena.add_child(wave)
	wave._beat()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_caster) or _caster.is_dead() or _caster.arena != _arena or not _caster.is_inside_tree():
		queue_free()
		return
	_delay -= delta
	if _delay <= 0.0:
		_delay += WAVE_GAP
		_beat()

func _beat() -> void:
	# 走过墙的波段跳过，避免在一处重复堆叠伤害。
	if _arena.ground_rect().has_point(_center):
		Field.open(_arena, _caster, _pulse, _center)
	_center.x += _stride
	_remaining -= 1
	if _remaining <= 0:
		queue_free()
