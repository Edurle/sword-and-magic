class_name SurgeChain
extends RefCounted
## 连锋只接收 BattleSpace 确认无盾、实际扣血的直击。连射按段计数，横扫、贯穿及扇面的同一程共用一段。
## 第五段先锁定落点，下一物理帧再放一拍无属性爆震，避免一边结算攻击一边向场地追加新判定。
signal fired()

const RADIUS := Vector2(180,80)
var count := 0
var left := 0.0
var _power := 0
var _room: Arena
var _pending: Array[Dictionary] = []

func clear() -> void:
	count = 0
	left = 0.0
	_power = 0
	_room = null
	_pending.clear()

## 普通属性刷新保留进度。房间、词条强度或角色有效性改变时，不能带着上次的计数和余震。
func sync(p: Player) -> void:
	if _power > 0 and (_room != p.arena or p.input_locked or p.is_dead() or _power != p.stat_bonuses.get("surge_chain",0)):
		clear()

func landed(p: Player, target: Monster, hit: Hitbox) -> void:
	var power := int(p.stat_bonuses.get("surge_chain",0))
	if power <= 0 or p.is_dead() or p.input_locked or p.arena == null or target.arena != p.arena or target.team == p.team:
		return
	var move := hit.def
	if hit.area or move.branch or move.returned or move.affix_hit or move.pulse_only \
			or move.kind not in [AttackDef.Kind.MELEE,AttackDef.Kind.SHOT]:
		return
	# 命中表随段创建，分路共享，回程换新。用名字键与实体键分开，不占用投射物的凝神标志。
	if hit.victims.has(&"surge_chain"):
		return
	var needed := GearDB.surge_rule("hits")
	var window := GearDB.surge_rule("chain_ms")
	if needed < 2 or window <= 0:
		return
	hit.victims[&"surge_chain"] = true
	sync(p)
	_power = power
	_room = p.arena
	count += 1
	left = window / 1000.0
	if count < needed:
		return
	count = 0
	left = 0.0
	_pending.append({"center":target.global_position, "magic":move.magic, "skill":move.skill})
	fired.emit()

func advance(p: Player, delta: float) -> void:
	if _power == 0:
		return
	sync(p)
	for strike in _pending:
		_burst(p,strike)
	_pending.clear()
	left = maxf(0.0,left-delta)
	if left <= 0.000001:
		clear()

## 与项链爆震共用中性判定和场地结算。一次性空拍也撤走；既不复制技能效果，也不再次获得职业收益。
func _burst(p: Player, strike: Dictionary) -> void:
	var fx := FxDB.effect("brace")
	var duration := float(fx.frames) / float(fx.fps) if not fx.is_empty() else 0.3
	var move := AttackDef.make({"kind":AttackDef.Kind.FIELD, "skill":strike.skill, "magic":strike.magic,
		"branch":true, "affix_hit":true, "pulse_only":true, "damage":_power, "radius":RADIUS,
		"knockback":0.0, "stun":0.08, "hitstop":0.0, "field_time":duration, "interval":duration+1.0, "visual":fx})
	var field := Field.open(p.arena,p,move,strike.center)
	var box := Necklace.NeutralHit.new(p,move,field)
	box.once = true
	box.area = true
	field.hitboxes[0] = box
