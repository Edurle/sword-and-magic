class_name TrialText
extends RefCounted
## 装备秘技用试打当时的职业解释，不跟随之后的职业变化。
## A/B 显示规则。只从完成时的独立记录取数和名字，差值统一为 B 减 A，未完成的时间没有差值。
static func label(slot: int, name: String) -> String:
	if slot == TrialBench.CURRENT:
		return I18n.t("Current setup")
	return "%02d   %s" % [slot+1,name] if name else I18n.f("Loadout %02d",[slot+1])

static func environment(ui: TrainingUI, data: Dictionary) -> String:
	if data.boss_id:
		var d := WorldDB.dungeon(data.boss_id)
		return "   ·   ".join([I18n.t(MonsterDB.monster(d.boss).display_name),I18n.t(WorldDB.difficulty(data.tier).display_name),I18n.f("Phase %d",[data.phase])])
	var mode := 3 if data.volley else (2 if data.drill else int(data.active))
	return "   ·   ".join([ui._monster_name(data.target),ui._formations()[data.formation],ui._modes()[mode],
		I18n.t("Super armor" if data.armor else "Can flinch"),I18n.f("%s HP",[I18n.num(ui.hall.cfg.endurance)]) if data.durable else I18n.t("Normal HP")])

static func live(b: TrialBench) -> String:
	if b.side >= 0:
		var side := "AB"[b.side]
		if b.run == null:
			return I18n.f("%s ready  ·  Attack to start the %d s trial",[side,b.seconds])
		return I18n.f("%s  ·  %s s left    /    %s damage    /    %s MP spent",[side,I18n.num(b.seconds-b.run.elapsed,1),I18n.num(b.run.total),I18n.num(b.run.mana)])
	if b.notice <= 0.0:
		return ""
	match b.status:
		"A","B": return I18n.f("%s saved  ·  Open Compare for results",[b.status])
		"edited": return I18n.t("Setup changed. Trial cancelled.")
		"death": return I18n.t("Defeated. Trial cancelled.")
		_: return I18n.t("Trial cancelled. Previous results kept.")

static func change(a: float, b: float, digits: int) -> String:
	if a < 0 or b < 0:
		return "—"
	var gap := b-a
	var result := I18n.num(absf(gap),digits)
	if result == I18n.num(0,digits):
		return "0"
	return ("+" if gap > 0.0 else "−")+result

static func summary(b: TrialBench) -> String:
	if b.records[0].is_empty() or b.records[1].is_empty():
		return I18n.t("Finish both trials to compare results.")
	if not b.comparable():
		return I18n.t("Conditions differ. Match a recorded setup and retry the other side.")
	var a: int = b.records[0].total
	var c: int = b.records[1].total
	if a == c:
		return I18n.t("Both trials dealt equal damage.")
	if a == 0:
		return I18n.f("B dealt %s more damage.",[I18n.num(c)])
	return I18n.f("Total damage  ·  B vs A   %s%%",[change(100.0,100.0*c/a,1)])

static func _metric(out: Array, rows: Array[Dictionary], label: String, key: String, digits := 0) -> void:
	out.append([label,rows[0].get(key,-1),rows[1].get(key,-1),digits])

static func stats(b: TrialBench, p: Player) -> Array:
	var out := []
	var rows := b.records
	_metric(out,rows,I18n.t("Total damage"),"total")
	_metric(out,rows,I18n.t("Damage / sec"),"dps")
	_metric(out,rows,I18n.t("Opening 3 s"),"burst")
	_metric(out,rows,I18n.t("DPS after 3 s"),"sustain")
	if rows.any(func(r: Dictionary) -> bool: return not r.is_empty() and not r.conditions.boss_id.is_empty()):
		_metric(out,rows,I18n.t("Boss down (s)"),"defeat",2)
	if p.axe_rules() != null or rows.any(func(r: Dictionary) -> bool: return r.get("poise",0) > 0):
		_metric(out,rows,I18n.t("Poise damage"),"poise")
		_metric(out,rows,I18n.t("Poise breaks"),"breaks")
		_metric(out,rows,I18n.t("First break (s)"),"first_break",2)
	_metric(out,rows,I18n.t("MP spent"),"mana")
	if rows.any(func(r: Dictionary) -> bool: return r.get("health",0) > 0):
		_metric(out,rows,I18n.t("HP spent"),"health")
	var gauge := p.special_gauge()
	if gauge != null:
		_metric(out,rows,I18n.f("%s spent",[I18n.t(gauge.name)]),"gauge",1)
	if JobDB.sigils(p.class_id) != null:
		_metric(out,rows,I18n.t("Sigils spent"),"sigils")
	_metric(out,rows,I18n.t("Direct hits"),"hits")
	_metric(out,rows,I18n.t("Best combo"),"best")
	return out

static func sources(b: TrialBench) -> Array:
	var rows := []
	var a: Dictionary = b.records[0].get("sources",{})
	var c: Dictionary = b.records[1].get("sources",{})
	for key: String in a.merged(c):
		rows.append([TrainingReport.title(key),a.get(key,0 if b.records[0] else -1),c.get(key,0 if b.records[1] else -1),0])
	rows.sort_custom(func(x: Array,y: Array) -> bool: return x[1]+x[2] > y[1]+y[2])
	return rows

## 对比的是出手时的值。后来改名、重铸、试穿或删除原方案不改变两栏。
static func _item(entry: Dictionary) -> String:
	if entry.is_empty():
		return "—"
	var s := I18n.t(ItemDB.item(entry.id).display_name)
	if entry.get("plus",0) > 0:
		s += "  +"+str(entry.plus)
	if entry.broken:
		s += "  "+I18n.t("Broken")
	return s

static func _extras(piece: Dictionary, job := "") -> Array[String]:
	var values: Array[String] = []
	for line: Dictionary in piece.get("affixes",[]):
		values.append(GearDB.affix_line_text(line, job))
	for key: String in ["imprint_effect","imprint_trigger"]:
		if piece.has(key):
			values.append(I18n.t(ItemDB.item(piece[key]).display_name))
	if piece.has("amplify"):
		values.append(ItemDB.stat_name(piece.amplify))
	return values

static func _pair(out: Array, label: String, a: String, c: String) -> void:
	if a != c:
		out.append([label,a,c])

static func changes(b: TrialBench) -> Array:
	var out := []
	if b.records[0].is_empty() or b.records[1].is_empty():
		return out
	var a: Dictionary = b.records[0].setup
	var c: Dictionary = b.records[1].setup
	for part: Dictionary in ItemDB.slots():
		var left: Dictionary = a.gear.get(part.id,{})
		var right: Dictionary = c.gear.get(part.id,{})
		if left == right:
			continue
		var label := I18n.t(part.name)
		_pair(out,label,_item(left),_item(right))
		var lines := _extras(left, b.records[0].conditions.job)
		var other := _extras(right, b.records[1].conditions.job)
		for i in maxi(lines.size(),other.size()):
			_pair(out,label,lines[i] if i < lines.size() else "—",other[i] if i < other.size() else "—")
	out.append_array(KitDiff.choices(b.records[0].conditions.job,a,c))
	for id: String in a.lines.merged(c.lines):
		var left: Array = a.lines.get(id,[])
		var right: Array = c.lines.get(id,[])
		for i in maxi(left.size(),right.size()):
			_pair(out,JewelDB.title(id),GemTraits.describe(left[i]) if i < left.size() else "—",GemTraits.describe(right[i]) if i < right.size() else "—")
	for id: String in a.traits.merged(c.traits):
		_pair(out,I18n.t(TraitDB.def(id).display_name),"Lv."+str(a.traits.get(id,0)),"Lv."+str(c.traits.get(id,0)))
	return out
