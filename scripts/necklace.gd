class_name Necklace
extends RefCounted
## 只跟踪当前人物戴的这一件项链。换装、换房、换职业或重生会清空连招，并让已经飞出的技能失效。
## 爆震冷却属于人物，不因换一件同名装备或清空连招而重置。计时与 SkillBook 一样取物理帧。

var _worn: ItemStack
var _job := ""
var _room := 0
var _epoch := 0
var _stars: Array[Dictionary] = []
var _armed := ""
var _armed_at := -INF
var _tremor_at := -INF

func refresh(inventory: Inventory, job: String) -> void:
	var item: ItemStack = inventory.equipped.get("necklace")
	if item != null and (item.def.necklace.is_empty() or item.is_broken()):
		item = null
	if item != _worn or _job != job:
		_worn = item
		_job = job
		clear_links()

func clear_links() -> void:
	_stars.clear()
	_armed = ""
	_epoch += 1

func _enter(arena: Arena) -> void:
	if _room != arena.get_instance_id():
		_room = arena.get_instance_id()
		clear_links()

## 一次施放的原始段共用一份记录。连射、去回程、穿透、持续区域的多拍都只占一次。
func begin(p: Player, skill: SkillDef, motion: AttackDef) -> void:
	if _worn == null or p.arena == null:
		return
	_enter(p.arena)
	if _worn.def.necklace.kind == "stars" and skill.owner_class.is_empty():
		return
	var cast := {"epoch": _epoch, "used": false}
	for part: AttackDef in [motion] + motion.segments:
		if not part.branch:
			part.necklace_cast = cast

func landed(p: Player, target: Entity, move: AttackDef, damage: int) -> void:
	if _worn == null or damage <= 0 or move.branch or p.is_dead() or p.arena == null:
		return
	if not target is Monster or target.team == p.team or target.arena != p.arena or target.is_gone():
		return
	_enter(p.arena)
	var rule := _worn.def.necklace
	if move.skill.is_empty():
		if not move.heavy and not _armed.is_empty() and Player._since(_armed_at) <= rule.window:
			var id := _armed
			_armed = ""
			var back := minf(float(p.max_mp) * rule.mana / 100.0, float(p.max_mp) - p.mp)
			p.mp += back
			if roundi(back) > 0:
				p.mp_refunded.emit(roundi(back))
			_reduce(p, id, rule.cut)
		return
	var cast := move.necklace_cast
	if cast.is_empty() or cast.epoch != _epoch or cast.used:
		return
	cast.used = true
	match rule.kind:
		"stars":
			_note_star(p, move.skill, rule)
		"riposte":
			_armed = move.skill
			_armed_at = Player._now()
			p.arts.triggered.emit("riposte", {"item":_worn.def.id, "skill":move.skill})
			p.necklace_triggered.emit(I18n.t("Riposte · Strike now"))
		"tremor":
			if Player._since(_tremor_at) >= rule.cooldown:
				_tremor_at = Player._now()
				_burst(p, target.global_position, move, rule)
				p.arts.triggered.emit("tremor", {"item":_worn.def.id, "skill":move.skill})
				p.necklace_triggered.emit(I18n.t(_worn.def.display_name))

## 只保留窗口内每招最近一次命中。重复施放不增加种数，触发后下一招重新起算。
func _note_star(p: Player, id: String, rule: Dictionary) -> void:
	for i in range(_stars.size() - 1, -1, -1):
		if _stars[i].id == id or Player._since(_stars[i].at) > rule.window:
			_stars.remove_at(i)
	_stars.append({"id": id, "at": Player._now()})
	p.arts.triggered.emit("stars", {"item":_worn.def.id, "skill":id, "count":_stars.size()})
	if _stars.size() == 3:
		var first: String = _stars[0].id
		_stars.clear()
		_reduce(p, first, rule.cut)
	else:
		p.necklace_triggered.emit(I18n.f("Stars  %s/3", [I18n.num(_stars.size())]))

func _reduce(p: Player, id: String, seconds: int) -> void:
	var left := p.skills.cooldown_left(id)
	var saved := minf(seconds, left)
	p.arts.triggered.emit("necklace", {"item":_worn.def.id, "skill":id, "seconds":saved})
	if saved <= 0.0:
		p.necklace_triggered.emit(I18n.t(_worn.def.display_name))
		return
	p.skills.set_cooldown(id, p.skills.cooldown_total(id), left - saved)
	var amount := I18n.num(saved, 0 if is_equal_approx(saved, roundf(saved)) else 1)
	p.necklace_triggered.emit(I18n.f("%s  −%s s", [I18n.t(SkillDB.skill(id).display_name), amount]))

## 爆震的伤害类型跟着触发它的技能，保持无属性，不并入武器附魔。只在出现时打一拍，图集按正常帧率播完。
class NeutralHit:
	extends Hitbox

	func elements() -> Array[AttackDef.Element]:
		return []

func _burst(p: Player, center: Vector2, move: AttackDef, rule: Dictionary) -> void:
	var duration := float(rule.fx.frames) / float(rule.fx.fps)
	var blast := AttackDef.make({"kind": AttackDef.Kind.FIELD, "skill": move.skill, "branch": true,
		"damage": rule.damage, "magic": move.magic, "radius": rule.radius, "knockback": 0.0, "hitstop": 0.0,
		"stun": 0.08, "visual": rule.fx, "pulse_only": true, "field_time": duration, "interval": duration + 1.0})
	var field := Field.open(p.arena, p, blast, center)
	var box := NeutralHit.new(p, blast, field)
	box.once = true
	box.area = true
	field.hitboxes[0] = box
