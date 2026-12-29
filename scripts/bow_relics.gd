class_name BowRelics
extends RefCounted
## 射手传奇在普通星盘改型后结算。只看技能本来的凝神消耗，免耗和追加消耗不会改变技能归类。
## 连翎沿用叠响的末击规则。沉弦按本次实付凝神计算，隼羽只改本次腾空时的箭矢。
const BURST := 3

static func _eligible(p: Player, def: SkillDef) -> bool:
	return def.type == SkillDef.Type.ATTACK and def.owner_class == "archer" and JobDB.owns(p.class_id,"archer")

static func air_allowed(p: Player, def: SkillDef) -> bool:
	return def.usable_in_air() or (_eligible(p,def) and p.stars.legend("skyhunt").get("air_skill") == def.id)

static func cost(p: Player, def: SkillDef, base: int) -> int:
	if not _eligible(p,def):
		return base
	if base == 0:
		return int(_volley(p.stars,p.stars.form_for(def.id)).get("cost",0))
	if not p.stars.legend("deadeye").is_empty():
		return maxi(base,floori(p.special))
	var sky := p.stars.legend("skyhunt")
	if sky.is_empty():
		return base
	if p.is_airborne() and (def.usable_in_air() or def.id == sky.air_skill):
		return 0
	return mini(int(p.max_special),base+int(sky.cost))

static func preview(p: Player, def: SkillDef, motion: AttackDef, form: String, chart: StarBook) -> void:
	if _eligible(p,def):
		var base := int(def.special.at(p.skills.rank(def.id)))
		_apply(p,def,motion,form,chart,base,floori(p.special))

static func cast(p: Player, def: SkillDef, motion: AttackDef, base: int, paid: int) -> void:
	if not _eligible(p,def):
		return
	var id := _apply(p,def,motion,p.stars.form_for(def.id),p.stars,base,paid)
	if base > 0 and not p.stars.legend("deadeye").is_empty() and p.special < 1.0:
		# 脱战衰减可能留下小数。沉弦清空余量，但不足一档的零头不提供额外威力。
		p.spend_special(p.special)
	if id == "skyhunt" and not def.usable_in_air():
		p.aerial.remaining = 0.0
		p.velocity = Vector2.ZERO
	if not id.is_empty():
		p.relic_triggered.emit(id)

static func _volley(chart: StarBook, form: String) -> Dictionary:
	if form.is_empty() or StarMotion.rules().is_empty():
		return {}
	return chart.legend("volley")

static func _apply(p: Player, def: SkillDef, motion: AttackDef, form: String, chart: StarBook, base: int, paid: int) -> String:
	var volley := _volley(chart,form)
	if base == 0 and not volley.is_empty():
		_burst(motion,int(volley.percent))
		return "volley"
	var deadeye := chart.legend("deadeye")
	if base > 0 and not deadeye.is_empty():
		var steps := floori((paid-base)/float(deadeye.cost))
		if steps > 0:
			_scale(motion,100+steps*int(deadeye.percent))
			return "deadeye"
	var sky := chart.legend("skyhunt")
	if not sky.is_empty() and p.is_airborne() and (def.usable_in_air() or def.id == sky.air_skill):
		if def.id == sky.air_skill:
			# 沿用林间箭的俯射角度，保留双牙箭原有的直线弹道与末箭消印。
			var slope := float(SkillDB.skill("pin_feather").air_form.slope)
			for shot: AttackDef in [motion]+motion.segments:
				shot.hover = true
				shot.descent = slope
		_scale(motion,100+int(sky.percent))
		return "skyhunt"
	return ""

static func _scale(motion: AttackDef, percent: int) -> void:
	for part: AttackDef in [motion]+motion.segments:
		if part.damage > 0:
			part.damage = maxi(1,roundi(part.damage*percent/100.0))

static func _burst(motion: AttackDef, percent: int) -> void:
	var hits := [motion]+motion.segments
	motion.segments = []
	var cfg := StarMotion.rules().merged({"beats":BURST,"double":BURST},true)
	var shots := StarMotion._echo(hits,cfg)
	# Entity 每物理帧只能放一箭。高攻速与雷鸣晶叠加时把收招推到最后一箭之后。
	var tick := 1.0/Engine.physics_ticks_per_second
	var next := 0.0
	for shot: AttackDef in shots:
		shot.active_from = maxf(shot.active_from,next)
		shot.active_to = maxf(shot.active_to,shot.active_from)
		next = shot.active_from+tick
		if shot != shots.back() and shot.ailment.get("kind") == "root":
			shot.ailment = {}
	for shot: AttackDef in shots:
		shot.duration = maxf(shot.duration,next)
		shot.cancel_from = maxf(shot.cancel_from,next-tick)
	motion.segments = shots.slice(1)
	_scale(motion,percent)
