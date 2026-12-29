class_name ForgePreview
extends RefCounted
## 试配只复制待加工的这一件，不把临时成品放进背包。孔序和基础品质都按成品重新计算。
## 不展示未发现的配方名或效果，不把试配记入角色手册。
var result: ItemStack
var rows: Array[Array] = []
var word := ""
var next_word := ""
var state := ""
var priority := ""
var warning := ""
var discovery := false

func _init(inv: Inventory, piece: ItemStack, plan: Dictionary) -> void:
	result = piece.split(1)
	if not plan.is_empty():
		if plan.action == "polish":
			result.quality = plan.quality
		result.sockets.assign(plan.holes)
		result.socket_capacity = plan.capacity if plan.capacity > plan.holes.size() else 0
	var current := BaseTraits.quality(piece)
	var grade := BaseTraits.quality(result)
	_compare(I18n.t("Stock quality"),str(current)+"%",str(grade)+"%")
	_compare(I18n.t("Open / unlocked"),_holes(piece),_holes(result))
	var first := piece.base_stats()
	var second := result.base_stats()
	for key: String in first:
		if ItemStack.variable_stat(piece.def,key):
			_compare(ItemDB.stat_name(key),ItemDB.format_stat(key,first[key]),ItemDB.format_stat(key,second[key]))
	word = RuneWords.on_piece(piece)
	next_word = RuneWords.on_piece(result)
	discovery = next_word != "" and next_word not in inv.words
	var original := BaseTraits.winners(inv.equipped)
	var after := BaseTraits.winners(inv.equipped,result,result.sockets)
	var winner: ItemStack = after.get(next_word)
	var worn: bool = inv.equipped.get(piece.def.slot) == piece
	state = I18n.t("Incomplete")
	if result.is_broken():
		state = I18n.t("Repair first")
	elif next_word != "":
		if winner != result:
			state = I18n.t("Outranked")
		elif worn:
			state = I18n.t("Active") if original.get(next_word) == piece else I18n.t("Will activate")
		else:
			state = I18n.t("Equip to activate")
	if next_word != "" and not discovery and not piece.is_broken():
		var old: ItemStack = original.get(next_word)
		if winner != null and winner != result:
			priority = I18n.f("Priority goes to %s (%d%%).",[I18n.t(winner.def.display_name),BaseTraits.quality(winner)])
		elif old != null and old != piece:
			priority = I18n.f("Will replace the trait on %s (%d%%).",[I18n.t(old.def.display_name),BaseTraits.quality(old)])
	if word != "" and word != next_word:
		warning = I18n.f("Removes %s from this item. All fitted materials are kept.",[RuneWords.title(word)])

func _compare(key: String, old: String, next: String) -> void:
	rows.append([key,old,next])

static func _holes(piece: ItemStack) -> String:
	return "%d / %d" % [piece.sockets.size(),piece.max_sockets()]

static func patterns(piece: ItemStack) -> String:
	var names: Array[String] = []
	for id: String in WhiteSockets.patterns(piece.sockets):
		names.append(WhiteSockets.recipe_name(id) + "  " + WhiteSockets.recipe_bonus(id))
	return "    ·    ".join(names) if not names.is_empty() else I18n.t("No pattern bonus")

func word_title(next: bool) -> String:
	if next and discovery:
		return I18n.t("New word on confirmation")
	var id := next_word if next else word
	return RuneWords.title(id) if id != "" else I18n.t("Incomplete")
