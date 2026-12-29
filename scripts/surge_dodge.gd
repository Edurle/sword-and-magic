class_name SurgeDodge
extends RefCounted
## 掠影只由精准闪避充能。预估伤害可以读取待发值，实际扣血后消耗，不把加成留给同一横扫的其他目标。
var left := 0.0
var power := 0
var _room: Arena

func clear() -> void:
	left = 0.0
	power = 0
	_room = null

func ready(p: Player, block: bool) -> void:
	if block or p.arena == null or p.input_locked or p.is_dead():
		return
	var bonus := int(p.stat_bonuses.get("surge_dodge",0))
	if bonus > 0:
		left = GearDB.surge_rule("dodge_ms") / 1000.0
		power = bonus
		_room = p.arena

func sync(p: Player) -> void:
	if power > 0 and (_room != p.arena or p.is_dead() or p.input_locked or power != p.stat_bonuses.get("surge_dodge",0)):
		clear()

func advance(p: Player, delta: float) -> void:
	if left <= 0:
		return
	left -= delta
	if left <= 0.000001:
		clear()
	else:
		sync(p)

static func bonus(target: Entity, box: Hitbox, pierce: bool) -> int:
	if not box.attacker is Player or not target is Monster:
		return 0
	var p := box.attacker as Player
	var shot := p.surge_dodge
	if shot.left <= 0 or p.is_dead() or p.input_locked or shot._room != p.arena or target.arena != p.arena or target.team == p.team:
		return 0
	var move := box.def
	if box.area or move.branch or move.returned or move.affix_hit or move.pulse_only or move.damage <= 0:
		return 0
	if move.kind not in [AttackDef.Kind.MELEE,AttackDef.Kind.SHOT] or target.shield_against(move.magic,pierce) >= 0:
		return 0
	return shot.power
