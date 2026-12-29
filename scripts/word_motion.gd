class_name WordMotion
extends RefCounted
## 白装符文之语改写本次施放的原生段。先完成职业分段、技能符文和散射，再让背水加宽纵深。
## 同名词按装备汇总后的状态取一次。实战按实际改型发事件；预览复用同一方法，false 表示已有同类效果。
const IDS := ["cleave", "pierce", "fork", "ripple", "vortex", "crush"]

static func equipped(stats: Dictionary) -> bool:
	for id: String in IDS:
		if RuneWords.power(stats,id) > 0:
			return true
	return false

static func apply(p: Player, motion: AttackDef, live := true) -> Dictionary:
	var result := {}
	if motion == null or motion.skill.is_empty() or motion.branch or motion.returned or not equipped(p.stat_bonuses):
		return result
	var last: AttackDef
	for hit: AttackDef in [motion] + motion.segments:
		if hit.skill != motion.skill or hit.branch or hit.returned or hit.damage <= 0:
			continue
		match hit.kind:
			AttackDef.Kind.MELEE:
				last = hit
				var reach := RuneWords.power(p.stat_bonuses,"cleave")
				if reach > 0:
					_cleave(hit,reach)
					result.cleave = true
			AttackDef.Kind.SHOT:
				_shot(hit,p.stat_bonuses,result)
			AttackDef.Kind.FIELD:
				_field(hit,p.stat_bonuses,result)
	var crush := RuneWords.power(p.stat_bonuses,"crush")
	if last != null and crush > 0:
		last.damage = maxi(1,roundi(last.damage * (1.0 + crush / 100.0)))
		last.knockback *= 1.0 - RuneWords.param("crush","loss") / 100.0
		if p.axe_rules() != null:
			last.poise += RuneWords.param("crush","poise")
		result.crush = true
	if live:
		for id: String in result:
			if result[id]:
				p.arts.triggered.emit("word",{"id":id,"skill":motion.skill})
	return result

## 普通矩形由近端向前伸，纵深对称扩展；圆形与回旋斩仍以原来的中心为准。
static func _cleave(hit: AttackDef, reach: int) -> void:
	var base := hit.ground_area()
	RuneMotion._bloom(hit,1.0 + reach / 100.0)
	if base.shape == HitArea.Shape.RECT and base.offset.x >= 0.0:
		hit.area.offset.x = base.offset.x
	hit.damage = maxi(1,roundi(hit.damage * (1.0 - RuneWords.param("cleave","loss") / 100.0)))

## 不再复制投射物。Projectile 自己管理三路的命中去重、回程和凝神。
static func _shot(hit: AttackDef, stats: Dictionary, result: Dictionary) -> void:
	var extra := RuneWords.power(stats,"pierce")
	if extra > 0:
		if not hit.pierce or hit.shot_targets > 0:
			hit.shot_targets = (hit.shot_targets if hit.pierce else 1) + extra
			hit.pierce = true
			result.pierce = true
		elif not result.has("pierce"):
			result.pierce = false
	var percent := RuneWords.power(stats,"fork")
	if percent > 0:
		if hit.spread <= 0.0:
			hit.spread = RuneWords.param("fork","slope") / 100.0
			hit.damage = maxi(1,roundi(hit.damage * percent / 100.0))
			result.fork = true
		elif not result.has("fork"):
			result.fork = false

static func _field(hit: AttackDef, stats: Dictionary, result: Dictionary) -> void:
	var extra := RuneWords.power(stats,"ripple")
	if extra > 0 and hit.field_time > hit.interval and hit.interval > 0.0:
		_extend(hit,extra)
		result.ripple = true
	var size := RuneWords.power(stats,"vortex")
	if size > 0:
		RuneMotion._bloom(hit,1.0 + size / 100.0)
		hit.pull += RuneWords.param("vortex","pull")
		result.vortex = true

## Field 在余下半帧时先收场再判节拍。疾拍等非整帧间隔若直接延长一拍，边界上可能多出零拍或两拍。
## 用原版倒计时数出首拍之后的有效拍数，再把新期限夹在末拍结束和下拍开始之间。不创建衍生领域。
static func _extend(hit: AttackDef, extra: int) -> void:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var left := hit.field_time
	var until := hit.interval
	var beats := 0
	for frame in ceili(hit.field_time / tick):
		left -= tick
		until -= tick
		if left <= tick * 0.5:
			break
		if until <= 0.0:
			beats += 1
			until += hit.interval
	var final_time := (beats + extra) * hit.interval
	hit.field_time = clampf(hit.field_time + extra * hit.interval,final_time + tick * 2,final_time + hit.interval)
