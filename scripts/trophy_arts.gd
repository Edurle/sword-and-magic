class_name TrophyArts
extends RefCounted
## 完好的首领散件对全部职业生效。每个效果每次施法至多触发一次，穿透、多段与持续区域共用记录。
## 改刻使用同部位已收录的效果与条件，原件和效果来源共享本次冷却。每件单独计时，换装不会刷新冷却。跨房、换装清掉连招计数。已发射的衍生攻击不再触发散件。
var equipped := {}
var _ready_at := {}
var _previous := ""
var _until := 0
var _count := 0

func rebuild(inventory: Inventory) -> bool:
	var next := {}
	for stack: ItemStack in inventory.equipped.values():
		if stack.is_broken():
			continue
		var rule := ImprintDB.resolve(inventory, stack)
		if not rule.is_empty():
			next[stack.def.id] = rule
	if next == equipped:
		return false
	equipped = next
	return true

func reset() -> void:
	_previous = ""
	_until = 0
	_count = 0

func contact(p: Player, move: AttackDef, foe: Monster, airborne: bool) -> void:
	if equipped.is_empty() or p.arena == null or foe.arena != p.arena:
		return
	var stamp := move.gear_cast
	var now := Engine.get_physics_frames()
	if not stamp.has("trophy_paid"):
		stamp.trophy_paid = {}
		stamp.trophy_first = foe.get_instance_id()
		stamp.trophy_chain = _until > now and _previous != move.skill
		_previous = move.skill
		_until = now + 5*Engine.physics_ticks_per_second
		_count = (_count+1)%3
		stamp.trophy_third = _count == 0
	var dist := p.global_position.distance_to(foe.global_position)
	for id: String in equipped:
		if stamp.trophy_paid.has(id) or now < _ready_at.get(id,0):
			continue
		var rule: Dictionary = equipped[id]
		var donor := str(rule.get("donor", id))
		if now < _ready_at.get(donor, 0):
			continue
		if not _matches(rule.trigger,stamp,foe,airborne,dist):
			continue
		if not _apply(p,move,foe,rule):
			continue
		stamp.trophy_paid[id] = true
		_ready_at[id] = now+roundi(rule.cooldown*Engine.physics_ticks_per_second)
		_ready_at[donor] = _ready_at[id]
		p.arts.triggered.emit("trophy", {"item":id, "effect":donor, "skill":move.skill, "cooldown":rule.cooldown})

func _matches(trigger: String, stamp: Dictionary, foe: Monster, airborne: bool, dist: float) -> bool:
	match trigger:
		"hit": return true
		"near": return dist <= 200
		"far": return dist >= 300
		"air": return airborne
		"pair": return stamp.trophy_first != foe.get_instance_id()
		"chain": return stamp.trophy_chain
		"third": return stamp.trophy_third
		"finish": return foe.is_dead()
		"wound": return foe.hp > 0 and foe.hp*2 <= foe.max_hp
	return false

func _apply(p: Player, move: AttackDef, foe: Monster, rule: Dictionary) -> bool:
	match rule.effect:
		"refund":
			if p.arts.refund_cooldown(p.skills,move.skill,int(rule.power)) <= 0:
				return false
		"heal":
			if p.recover(ceili(p.max_hp*rule.power/100.0)).is_empty():
				return false
		"mana":
			if p.mp >= p.max_mp:
				return false
			p.mp = minf(p.max_mp,p.mp+ceili(p.max_mp*rule.power/100.0))
		"ward":
			if p.has_shield(CharacterDB.Shield.PHYSICAL):
				return false
			p.gain_shield(CharacterDB.Shield.PHYSICAL,rule.power,-1,1)
		"dial":
			TrophyPulse.begin(p,move,foe,rule)
		_:
			TrophyPulse.begin(p,move,foe,rule,true)
			return true
	FxDB.spawn(p.arena,p.arena.to_local(p.global_position)-Vector2(0,99),rule.fx,p.facing)
	p.arts.feedback.emit(I18n.t(ItemDB.item(rule.item).display_name))
	return true
