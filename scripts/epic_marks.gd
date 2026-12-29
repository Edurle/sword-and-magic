class_name EpicMarks
extends RefCounted
## data/epic_marks.json 中一件史诗只对应一条印记，和可替换的首领刻印互相独立。
## min / max 是闭区间。负面状态时长用十分之一秒，持续伤害用每秒攻击百分比，
## 其余为最大生命 / 法力或本次技能总冷却的百分比。公共时间用秒，距离用像素。
const PATH := "res://data/epic_marks.json"
const PREFIX := "epic/"
const CONDITIONS := {
	"basic":"Basic hit", "burn":"vs burn", "close":"Hit ≤%s px", "melee":"Melee hit",
	"kill":"On kill", "heavy":"Heavy hit", "attuned":"Attuned hit", "air":"Air combo",
	"crowd":"Hit 2+ foes", "poison":"vs poison", "crit":"Crit hit", "back":"Back hit",
	"frost":"vs frost", "broken":"vs stagger", "shock":"vs shock", "far":"Hit ≥%s px",
	"shot":"Shot hit", "wounded":"HP ≤%s%% hit", "launch":"Launcher hit",
	"bleed":"vs bleed", "blind":"vs blind", "curse":"vs curse",
}
const DAMAGE := ["poison", "burn", "bleed", "shock"]
const STATUS := ["frost", "armor_break", "curse", "blind"]
const LIMITS := {"life":10, "mana":15, "refund":30, "physical":20, "magic":20}
static var errors: PackedStringArray = []
static var _loaded := false
static var _settings := {}
static var _rules := {}

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var file := FileAccess.open(PATH, FileAccess.READ)
	_parse(JSON.parse_string(file.get_as_text()) if file != null else null)
	for issue in errors:
		push_warning("EpicMarks: " + issue)

static func _whole(n: Variant, limit: int) -> bool:
	return (n is int or n is float) and n > 0 and n <= limit and n == int(n)

static func _eligible(def: ItemDef) -> bool:
	return def != null and def.type == ItemDef.Type.EQUIPMENT and def.rarity == "epic" and def.set_id.is_empty()

static func _valid(row: Variant) -> bool:
	if not row is Dictionary or row.size() != 6 or not row.has_all(["item","name","when","effect","min","max"]):
		return false
	for field: String in ["item","name","when","effect"]:
		if not row[field] is String or row[field].strip_edges().is_empty():
			return false
	var def := ItemDB.item(row.item)
	if not _eligible(def) or not CONDITIONS.has(row.when):
		return false
	if row.when == "attuned" and def.technique.get("skills",[]).is_empty():
		return false
	var limit := int(LIMITS.get(row.effect,0))
	if row.effect in DAMAGE or row.effect in STATUS:
		if not AilmentDB.has(row.effect):
			return false
		limit = 100 if row.effect in DAMAGE else 30
	return _whole(row.min,limit) and _whole(row.max,limit) and row.min < row.max

static func _parse(raw: Variant) -> void:
	_rules.clear()
	_settings.clear()
	errors.clear()
	if not raw is Dictionary or raw.size() != 6 or not raw.get("marks") is Array:
		errors.append("缺失史诗印记表")
		return
	var limits := {"cooldown":60, "duration":30, "near":1000, "far":2000, "wounded":99}
	for key: String in limits:
		if not _whole(raw.get(key),limits[key]):
			errors.append("史诗印记参数无效 " + key)
			return
		_settings[key] = int(raw[key])
	if raw.near >= raw.far or raw.cooldown < raw.duration:
		errors.append("史诗印记距离或冷却范围无效")
		return
	var seen := {}
	for row: Variant in raw.marks:
		if not _valid(row):
			errors.append("史诗印记条件、效果或数值无效 " + str(row))
			continue
		var pair: String = row.when + "/" + row.effect
		if _rules.has(row.item) or seen.has(row.name) or seen.has(pair):
			errors.append("史诗印记重复 " + row.item)
			continue
		seen[pair] = true
		seen[row.name] = true
		_rules[row.item] = row.duplicate()
	for id: String in ItemDB.ids():
		if _eligible(ItemDB.item(id)) and not _rules.has(id):
			errors.append("缺少专属印记 " + id)

static func _rule(def: ItemDef) -> Dictionary:
	if not _eligible(def):
		return {}
	ensure_loaded()
	return _rules.get(def.id,{})

static func bounds(def: ItemDef) -> Vector2i:
	var r := _rule(def)
	return Vector2i(r.min,r.max) if not r.is_empty() else Vector2i.ZERO

static func title(def: ItemDef) -> String:
	var r := _rule(def)
	return I18n.t(r.name) if not r.is_empty() else ""

static func _effect_text(key: String, value: int) -> String:
	var n := I18n.num(value)
	var t := I18n.num(_settings.duration)
	match key:
		"mana": return I18n.f("+%s%% MP",[n])
		"life": return I18n.f("+%s%% HP",[n])
		"refund": return I18n.f("Skill CD −%s%%",[n])
		"physical": return I18n.f("%s%% HP guard %ss",[n,t])
		"magic": return I18n.f("%s%% HP ward %ss",[n,t])
	var label := I18n.t(AilmentDB.ailment(key).display_name)
	if key in DAMAGE:
		return I18n.f("%s %s%%/s ×%ss",[label,n,t])
	return I18n.f("%s %ss",[label,I18n.num(value/10.0,1)])

static func range_text(def: ItemDef) -> String:
	var r := _rule(def)
	if r.is_empty():
		return ""
	if r.effect in STATUS:
		return I18n.f("%s s",[I18n.num(r.min/10.0,1) + "–" + I18n.num(r.max/10.0,1)])
	return I18n.num(r.min) + "–" + I18n.num(r.max) + "%"

static func describe(def: ItemDef, value: int) -> String:
	var r := _rule(def)
	if r.is_empty() or value <= 0:
		return ""
	var key: String = CONDITIONS[r.when]
	var label := I18n.t(key)
	if r.when in ["close","far","wounded"]:
		label = I18n.f(key,[I18n.num(_settings.near if r.when == "close" else _settings[r.when])])
	return I18n.f("%s · %s · %ss CD",[label,_effect_text(r.effect,clampi(value,r.min,r.max)),I18n.num(_settings.cooldown)])

static func stats(piece: ItemStack) -> Dictionary:
	if piece == null or piece.epic_roll <= 0 or piece.is_broken():
		return {}
	var span := bounds(piece.def)
	if span == Vector2i.ZERO:
		return {}
	return {PREFIX + piece.def.id:clampi(piece.epic_roll,span.x,span.y)}

# 换装和增益刷新不能重置印记冷却；同名装备换另一件也不能逃掉冷却。
var _worn := {}
var _ready := {}
var _room: Arena

func refresh(totals: Dictionary) -> void:
	_worn.clear()
	for key: String in totals:
		if key.begins_with(PREFIX):
			var id := key.trim_prefix(PREFIX)
			if _rules.has(id) and totals[key] > 0:
				_worn[id] = int(totals[key])

func clear() -> void:
	_ready.clear()
	_room = null

## 按命中前目标快照筛选，不能用本招刚造成的浮空、破韧或异常触发另一条印记。
## 原生技能的持续区域可以触发；返还、装备追击、派生爆震与持续伤害跳数均不参与。
func before_hit(p: Player, m: Monster, hit: Hitbox, air: bool, broken: bool, crit: bool) -> Array[String]:
	var found: Array[String] = []
	if _worn.is_empty() or p.input_locked or p.is_dead() or p.arena == null or m.arena != p.arena or m.team == p.team:
		return found
	var move := hit.def
	if move.affix_hit or move.returned or move.pulse_only or move.branch:
		return found
	if move.kind not in [AttackDef.Kind.MELEE, AttackDef.Kind.SHOT, AttackDef.Kind.FIELD]:
		return found
	if (hit.area or move.kind == AttackDef.Kind.FIELD) and move.skill.is_empty():
		return found
	if _room != p.arena:
		clear()
		_room = p.arena
	for id: String in _worn:
		if Engine.get_physics_frames() < _ready.get(id,0):
			continue
		var r: Dictionary = _rules[id]
		if r.effect == "refund" and move.skill.is_empty():
			continue
		if _matches(r,p,m,hit,air,broken,crit):
			found.append(id)
	return found

static func _matches(r: Dictionary, p: Player, m: Monster, hit: Hitbox, air: bool, broken: bool, crit: bool) -> bool:
	var move := hit.def
	match r.when:
		"basic": return move.skill.is_empty() and not move.heavy
		"close": return p.global_position.distance_to(m.global_position) <= _settings.near
		"far": return p.global_position.distance_to(m.global_position) >= _settings.far
		"melee": return move.kind == AttackDef.Kind.MELEE
		"shot": return move.kind == AttackDef.Kind.SHOT
		"kill": return true # 实际击杀在伤害结算之后确认
		"heavy": return move.heavy
		"attuned":
			var def := ItemDB.item(r.item)
			return JobDB.owns(p.class_id,def.attune) and move.skill in def.technique.skills
		"air": return air
		"crowd": return hit.landed_count >= 2
		"crit": return crit
		"back": return hit.is_back_attack(m)
		"broken": return broken
		"wounded": return p.hp * 100 <= p.max_hp * _settings.wounded
		"launch": return move.launch > 0
	return m.has_ailment(r.when)

## 同一判定命中多个目标时，已经触发的装备进入冷却。结算沿用星盘溢疗、
## 技能冷却快照和异常抗性；不刷新已有护盾，也不以低倍率覆盖技能的持续伤害。
func landed(p: Player, m: Monster, move: AttackDef, found: Array[String]) -> void:
	for id in found:
		if not _worn.has(id) or p.is_dead() or p.input_locked or _room != p.arena:
			continue
		var r: Dictionary = _rules[id]
		if r.when == "kill" and not m.is_dead():
			continue
		var power: int = _worn[id]
		var ailment: bool = r.effect in DAMAGE or r.effect in STATUS
		if ailment and (m.is_dead() or m.has_ailment(r.effect)):
			continue
		# 掷完异常抗性即进入冷却，避免持续区域和群体技能重复试掷。
		var granted := _grant(p,m,move,r.effect,power)
		if granted or ailment:
			_ready[id] = Engine.get_physics_frames() + _settings.cooldown * Engine.physics_ticks_per_second
		if granted:
			p.arts.triggered.emit("epic",{"item":id,"power":power,"skill":move.skill})

static func _grant(p: Player, m: Monster, move: AttackDef, key: String, value: int) -> bool:
	match key:
		"life": return not p.recover(ceili(p.max_hp*value/100.0)).is_empty()
		"mana":
			if p.mp >= p.max_mp:
				return false
			p.mp = minf(p.max_mp,p.mp + ceili(p.max_mp*value/100.0))
			return true
		"refund": return p.arts.refund_cooldown(p.skills,move.skill,value) > 0
		"physical", "magic":
			var kind := CharacterDB.Shield.PHYSICAL if key == "physical" else CharacterDB.Shield.MAGIC
			if p.has_shield(kind):
				return false
			p.gain_shield(kind,_settings.duration,ceili(p.max_hp*value/100.0))
			return true
	if key in DAMAGE:
		return GearAilments._inflict(p,m,key,_settings.duration,value)
	return GearAilments._inflict(p,m,key,value/10.0)
