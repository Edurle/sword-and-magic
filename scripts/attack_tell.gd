class_name AttackTell
extends RefCounted
## 怪物攻击的最短起手、当前拍与应对方式。预告只读攻击时钟，无独立倒计时。
## 起手不足时整招后移，不修改读条类型、连招间隔、有效帧、前冲距离或收招时长。
enum Kind { GUARD, BREAK, GRAB, LEAVE, SHOT, ALLY }

static func preview(move: AttackDef, index: int) -> bool:
	if move.pulse_only or move.kind == AttackDef.Kind.SUMMON:
		return false
	if move.kind == AttackDef.Kind.BUFF:
		return index == 0 and move.cast_time > 0.0
	return move.kind != AttackDef.Kind.MELEE or move.active_to > move.active_from

static func kind(move: AttackDef) -> Kind:
	if move.pulse_only or move.kind == AttackDef.Kind.FIELD:
		return Kind.LEAVE
	if move.kind == AttackDef.Kind.BUFF:
		return Kind.ALLY
	if move.kind == AttackDef.Kind.SHOT:
		return Kind.SHOT
	if move.threat == "grab":
		return Kind.GRAB
	return Kind.BREAK if move.bypass_guard() else Kind.GUARD

static func lead(move: AttackDef) -> float:
	match kind(move):
		Kind.BREAK: return 0.70
		Kind.GRAB: return 0.78
		Kind.LEAVE: return 0.68
		Kind.SHOT: return 0.40
	if move.threat == "delay":
		return 0.86
	return 0.49 if not move.segments.is_empty() else 0.38

static func prepare(move: AttackDef) -> AttackDef:
	if not preview(move, 0) or move.kind == AttackDef.Kind.BUFF:
		return move
	var extra := lead(move) / minf(1.0, maxf(0.2, move.speed)) - move.cast_time - move.active_from
	if extra <= 0.00001:
		return move
	var actual := move.copy_all()
	for beat: AttackDef in [actual] + actual.segments:
		beat.active_from += extra
		beat.active_to += extra
		beat.duration += extra
	return actual

static func tint(type: Kind) -> Color:
	match type:
		Kind.GUARD: return Color("7ee7fa")
		Kind.BREAK: return Color("ffad49")
		Kind.GRAB: return Color("e9a0ff")
		Kind.LEAVE: return Color("ff6352")
		Kind.SHOT: return Color("87c8ff")
	return Color("46f4bd")

## 角色朝向来自实际格挡判定。背对来袭时先提醒转向，无法从两侧格挡时提示离开。
static func instruction(type: Kind, origin: Vector2, facing: int, p: Player, move: AttackDef) -> String:
	match type:
		Kind.LEAVE: return "Leave zone"
		Kind.BREAK: return "Break · Evade"
		Kind.GRAB: return "Grab · Evade"
		Kind.SHOT: return "Shot · Watch"
	if (origin.x - p.global_position.x) * facing > 0.0:
		return "Step clear"
	if p.facing == facing:
		return "Turn to guard"
	if move.threat == "delay":
		return "Delayed guard"
	return "Guard front"
