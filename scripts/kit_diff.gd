class_name KitDiff
extends RefCounted
## 左列取当前装扮，右列取实际试算结果（含晋升后新增的天生技能）。空格只供预览，不生成物品标识。
static func current(p: Player) -> Dictionary:
	var gear := {}
	for slot: String in p.inventory.equipped:
		var stack: ItemStack = p.inventory.equipped[slot]
		gear[slot] = {"id":stack.def.id,"uid":stack.uid}
	return {"gear":gear,"skills":KitSkills.capture(p.skills),"stars":KitChart.capture(p.stars)}

static func item(pick: Dictionary, stack: ItemStack) -> String:
	if pick.is_empty():
		return "—"
	var title := I18n.t(ItemDB.item(pick.id).display_name)
	return title+"  +"+str(stack.plus) if stack != null and stack.plus > 0 else title

static func skill(id: String) -> String:
	return "—" if id.is_empty() else I18n.t(SkillDB.skill(id).display_name)

static func _values(data: Dictionary, id: String) -> String:
	var tags := PackedStringArray()
	var pos: int = data.hotbar.find(id)
	if pos >= 0:
		tags.append("["+SkillDB.slot_key(pos)+"]")
	if data.ranks.has(id):
		tags.append("Lv."+str(data.ranks[id]))
	if data.runes.has(id):
		tags.append(RuneDB.title(data.runes[id]))
	if id in data.locked:
		tags.append(I18n.t("Command locked"))
	return "  ·  ".join(tags) if tags.size() else "—"

static func rows(p: Player, view: Dictionary, worn: Dictionary) -> Array:
	var live := current(p)
	var result := []
	for part: Dictionary in ItemDB.slots():
		var a: Dictionary = live.gear.get(part.id,{})
		var b: Dictionary = view.gear.get(part.id,{})
		if a != b:
			var target := item(b,worn.get(part.id))
			if not a.is_empty() and a.id == b.get("id"):
				target += "  ·  "+I18n.t("Other copy")
			result.append([I18n.t(part.name),item(a,p.inventory.equipped.get(part.id)),target])
	result.append_array(choices(p.class_id,live,view))
	return result

## 实测结果复用同样的技能、符文、星盘逐项对照，输入均可为只读快照。
static func choices(job: String, live: Dictionary, view: Dictionary) -> Array:
	var result := []
	for def: SkillDef in SkillDB.skills_for(job):
		var a := _values(live.skills,def.id)
		var b := _values(view.skills,def.id)
		if a != b:
			result.append([I18n.t(def.display_name),a,b])
	for id: String in ConstellationDB.stars:
		var a: bool = id in live.stars.lit
		var b: bool = id in view.stars.lit
		var label := I18n.t(ConstellationDB.stars[id].name)
		if a != b:
			result.append([label,I18n.t("Lit") if a else "—",I18n.t("Lit") if b else "—"])
		for key: String in ["bindings","sockets"]:
			var left: String = live.stars[key].get(id,"")
			var right: String = view.stars[key].get(id,"")
			if left != right:
				if key == "bindings":
					result.append([label,skill(left),skill(right)])
				else:
					result.append([label,JewelDB.title(left) if left else "—",JewelDB.title(right) if right else "—"])
	return result
