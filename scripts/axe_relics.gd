class_name AxeRelics
extends RefCounted
## 女战士传奇只改本次施放或挥斧的副本。沿用职业的阶段转换、虚弱预留和续时上限。

static func _direct(move: AttackDef) -> bool:
	return not move.branch and not move.returned and not move.pulse_only and move.damage > 0 \
		and move.kind in [AttackDef.Kind.MELEE, AttackDef.Kind.SHOT]

## 断暮石在渴战形态和星盘改型确定后结算。仅本次原生段不吃新虚弱，派生判定复制元数据也无效。
static func sundown(move: AttackDef) -> bool:
	return move != null and move.get_meta(&"_sundown", 0) == move.get_instance_id() and _direct(move)

## 星盘预览使用待选形态，不必先绑定。仅改传入的动作副本，不结束阶段、不登记判定。
static func preview(p: Player, def: SkillDef, motion: AttackDef, form: String, chart: StarBook) -> void:
	_boost(p, def, motion, form, chart, false)

static func _boost(p: Player, def: SkillDef, motion: AttackDef, form: String, chart: StarBook, live: bool) -> bool:
	if not p.is_bloodthirsty() or form.is_empty() or motion.skill != def.id or not _direct(motion):
		return false
	var rule := chart.legend("sundown")
	if rule.is_empty():
		return false
	for part: AttackDef in [motion] + motion.segments:
		if part.skill == def.id and _direct(part):
			part.damage = roundi(part.damage * (100.0 + rule.percent) / 100.0)
			if live:
				part.set_meta(&"_sundown", part.get_instance_id())
	return true

static func cast(p: Player, def: SkillDef, motion: AttackDef) -> bool:
	if not p.is_bloodthirsty() or not _boost(p, def, motion, p.stars.form_for(def.id), p.stars, true):
		return false
	p._end_bloodthirst()
	p.relic_triggered.emit("sundown")
	return true

static func _heavy(move: AttackDef) -> bool:
	return move.heavy and move.skill.is_empty() and _direct(move)

## 逆鳞出手即扣剩余时间，挥空也要付代价。渴血眼在出手时取得资格，命中时才能兑现。
static func release(p: Player, move: AttackDef) -> void:
	if not _heavy(move):
		return
	if p.is_weakened():
		var rule := p.stars.legend("defiance")
		if not rule.is_empty():
			move.damage = roundi(move.damage * (100.0 + rule.percent) / 100.0)
			p._apply_drive(0.0, 0.0, p.weakened_left() * rule.spend / 100.0)
			p.relic_triggered.emit("defiance")
	elif suppresses(p):
		move.set_meta(&"_thirst", move.get_instance_id())

static func suppresses(p: Player) -> bool:
	return p.is_bloodthirsty() and p.stars != null and not p.stars.legend("thirst").is_empty()

## Player 只转交造成实际伤害的命中。首次命中就用掉资格，满时长也不留给同一斧的后续目标。
static func landed(p: Player, hit: Hitbox) -> void:
	var move := hit.def
	if not _heavy(move) or move.get_meta(&"_thirst", 0) != move.get_instance_id():
		return
	move.remove_meta(&"_thirst")
	if not p.is_bloodthirsty():
		return
	var rule := p.stars.legend("thirst")
	if not rule.is_empty() and p._apply_drive(0.0, rule.percent / 100.0, 0.0) > 0.0:
		p.relic_triggered.emit("thirst")
