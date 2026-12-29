class_name TrainingReport
extends RefCounted
## 战斗层已经结算了防御、护盾与各类增伤。这里只按实发事件记一次，沿用战斗飘字的伤害口径。
## 从首击计到末击，含连段间的等候，停手查看时秒伤不再下滑。未满一秒按一秒算。
## 对练另存一份评价，允许只练精准防御的零伤害回合参与对比。
## 只把通过归属和场地检查的实伤发给限时对比，沿用同一来源分类。
signal scored(key: String, damage: int, combo: int)
var rating := CombatRating.new()
var journal := TrainingJournal.new()
var total := 0
var hits := 0
var best := 0
var elapsed := 0.0
var clock := 0.0
var sources := {}

func dps() -> int:
	return roundi(total / maxf(1.0, elapsed))

func advance(delta: float) -> void:
	journal.advance(delta)
	if total > 0:
		clock += delta

func _add(key: String, damage: int, combo := 0) -> void:
	sources[key] = int(sources.get(key, 0)) + damage
	total += damage
	elapsed = clock
	journal.strike(key, damage, combo)
	scored.emit(key,damage,combo)

func _valid(p: Player, attacker: Entity, target: Entity, damage: int) -> bool:
	if damage <= 0 or not is_instance_valid(target) or not target is Monster or target.team != Entity.Team.MONSTER or target.arena != p.arena:
		return false
	return is_instance_valid(attacker) and (attacker == p or (attacker is Summon and (attacker as Summon).master == p))

func hit(p: Player, attacker: Entity, target: Entity, box: Hitbox, damage: int) -> void:
	if not _valid(p, attacker, target, damage):
		return
	hits += 1
	best = maxi(best, p.battle.combo.count)
	if attacker is Summon:
		_add("summon", damage, p.battle.combo.count)
	elif box.def.riposte:
		_add("riposte", damage, p.battle.combo.count)
	elif box.def.returned:
		_add("return", damage, p.battle.combo.count)
	elif box.def.branch:
		_add("branch", damage, p.battle.combo.count)
	elif SkillDB.has(box.def.skill):
		_add("skill/" + box.def.skill, damage, p.battle.combo.count)
	else:
		_add("heavy" if box.def.heavy else "basic", damage, p.battle.combo.count)

func tick(p: Player, target: Entity, kind: String, source: Entity, damage: int) -> void:
	if _valid(p, source, target, damage):
		_add("dot/" + kind, damage)

func ordered() -> Array:
	var keys := sources.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return sources[a] > sources[b])
	return keys

static func title(key: String) -> String:
	match key:
		"summon": return I18n.t("Summon hits")
		"return": return I18n.t("Returned shot")
		"branch": return I18n.t("Secondary hits")
		"riposte": return I18n.t("Riposte")
		"heavy": return I18n.t("Heavy attacks")
		"basic": return I18n.t("Basic attacks")
	if key.begins_with("skill/"):
		return I18n.t(SkillDB.skill(key.substr(6)).display_name)
	return I18n.t(AilmentDB.ailment(key.substr(4)).display_name)
