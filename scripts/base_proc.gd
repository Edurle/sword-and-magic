class_name BaseProc
extends RefCounted
## 每名玩家独立。词和底材同时记冷却，换词或换件不会刷新。只有实际产生收益才进入冷却。
var active := {}
var attack := BaseAttack.new()
var _ready := {}

func rebuild(p: Player) -> void:
	active = BaseTraits.bindings(p.inventory.equipped)
	BaseSupport.trim(p,active)

func clear() -> void:
	_ready.clear()
	attack.clear()

func advance(p: Player, delta: float) -> void:
	attack.advance(p,delta)

## 仅改型的攻击段携带凭据。同次施放的多段、散射、领域脉冲共享一次命中机会。
func source(p: Player, word: String) -> ItemStack:
	var id: Variant = active.find_key(word)
	return p.inventory.equipped.get(ItemDB.item(id).slot) if id != null else null

func mark(p: Player, hit: AttackDef, parts: Dictionary, shared: Dictionary) -> void:
	for word: String in parts:
		if not parts[word]:
			continue
		if not shared.has(word):
			var piece := source(p,word)
			if piece == null:
				continue
			shared[word] = {"piece":piece,"spent":false}
		hit.base_words[word] = shared[word]

func contact(p: Player, target: Monster, hit: AttackDef) -> void:
	if hit.branch or hit.returned or hit.affix_hit:
		return
	for word: String in hit.base_words:
		var ticket: Dictionary = hit.base_words[word]
		var piece: ItemStack = ticket.piece
		if ticket.spent or piece == null or p.inventory.equipped.get(piece.def.slot) != piece or active.get(piece.def.id) != word:
			continue
		ticket.spent = true
		fire(p,word,hit.skill,target.global_position,target)

func fire(p: Player, word: String, skill: String, center: Vector2, target: Monster) -> bool:
	if p.is_dead() or p.input_locked or p.arena == null or word.is_empty():
		return false
	var id: Variant = active.find_key(word)
	var frame := Engine.get_physics_frames()
	if id == null or frame < _ready.get(word,0) or frame < _ready.get(id,0):
		return false
	var def := ItemDB.item(id)
	var piece: ItemStack = p.inventory.equipped.get(def.slot)
	if piece == null or piece.def != def or piece.is_broken() or RuneWords.on_piece(piece) != word:
		return false
	var row := BaseTraits.rule(def)
	var strength := BaseTraits.power(piece)
	var ok := attack.fire(p,row,strength,skill,center,target,word) if def.slot == "weapon" else BaseSupport.fire(p,row,strength,skill)
	if ok:
		var next := frame + ceili(row.cooldown_ms * Engine.physics_ticks_per_second / 1000.0)
		_ready[word] = next
		_ready[id] = next
		p.arts.triggered.emit("base",{"item":id,"word":word,"skill":skill,"power":strength})
	return ok
