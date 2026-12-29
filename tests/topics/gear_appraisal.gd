extends "res://tests/harness.gd"
## 鉴定只读真实物品。关闭角色筛选后仍能看到亮点，不把代价、条件和旧版区间当作无条件加成。

func _appraiser(job := "warrioress") -> Player:
	var p := Player.new()
	p.class_id = job
	p.inventory = Inventory.new()
	p.loot_filter.apply_save({"hide":true, "rarities":[], "quality":0, "holes":0, "tier":0,
		"perfect":false, "special":false, "skills":[], "stats":[]})
	return p

func _appraised(id: String, rolls: Dictionary = {}) -> ItemStack:
	var piece := ItemStack.new(ItemDB.item(id))
	for key: String in rolls:
		piece.affixes.append({"id":key,"value":rolls[key],"locked":false})
	return piece

func _test_appraisal_flags() -> void:
	var p := _appraiser()
	var sword := _appraised("knight_blade", {"art_edge":1,"hawk_eye":1})
	var rare := GearAppraisal.assess(p, sword)
	_check(rare.notable and rare.special and rare.wish == "" and rare.watch == ""
		and rare.headline.contains(I18n.t(SkillDB.skill("moon_hook").display_name)),
		"APPRAISAL: a real class mechanic stands out with all loot preferences off")
	var plain := _appraised("iron_sword", {"blue_sinew":2,"blue_rhythm":3,"blue_balance":2})
	var ordinary := GearAppraisal.assess(p, plain)
	_check(not ordinary.notable and not ordinary.special and not ordinary.headline.is_empty() and ordinary.priority < rare.priority,
		"APPRAISAL: an ordinary item supplies a heading without inventing a reason for attention")
	p.loot_filter.apply_save({"rarities":["uncommon"], "perfect":false, "special":false})
	var watch := GearAppraisal.assess(p, plain)
	_check(watch.notable and not watch.special and watch.wish == "" and watch.watch == p.loot_filter.reason(plain, p.class_id)
		and watch.headline == watch.watch and watch.priority > rare.priority,
		"APPRAISAL: a player-selected watch outranks an untracked highlight and keeps its exact filter reason")
	var rule := GearSearch.blank()
	rule.name = "First"
	rule.item = plain.def.id
	p.loot_filter.replace_wishes([rule])
	var wanted := GearAppraisal.assess(p, plain)
	_check(wanted.notable and wanted.wish == rule.name and wanted.watch == p.loot_filter.reason(plain, p.class_id)
		and wanted.headline == wanted.watch and wanted.priority > watch.priority,
		"APPRAISAL: a matching search ranks first and preserves both the name and the localized loot label")
	rule.enabled = false
	p.loot_filter.replace_wishes([rule])
	_check(GearAppraisal.assess(p, plain) == watch, "APPRAISAL: disabling a search restores the ordinary watch")
	_check(not GearAppraisal.assess(p, null).notable and GearAppraisal.details(p, null).is_empty()
		and not GearAppraisal.assess(p, _appraised("slime_jelly")).special and GearAppraisal.details(p, _appraised("slime_jelly")).is_empty(),
		"APPRAISAL: materials and missing gear have no appraisal")
	p.free()

func _test_appraisal_lines() -> void:
	var p := _appraiser("sorceress")
	var piece := _appraised("knight_blade", {"art_edge":2, "hawk_eye":2, "art_echo":40})
	piece.affixes[0].locked = true
	var report := GearAppraisal.assess(p, piece)
	var lines := GearAppraisal.details(p, piece)
	var skill := I18n.t(SkillDB.skill("thunder_strike").display_name)
	var top := I18n.f("Perfect · %s", [GearWish.stat_title("art_edge", p.class_id)])
	_check(report.headline == top and lines.size() == 3 and lines[0].contains(skill) and lines[0].contains("+2")
		and lines[0].contains("T3") and lines[0].contains("[1–2]") and lines[0].contains(I18n.t("locked")),
		"APPRAISAL: the strongest rank names the current spell, rolled bonus, tier, lock and true range")
	_check(lines[1].contains("T2") and lines[1].contains("+2%") and lines[2].contains(I18n.f("Echo · %s", [skill]))
		and lines[2].contains("40%") and lines[2].contains("[27–48]"),
		"APPRAISAL: distinct chance and Echo rolls retain the actual per-line values and units")
	p.class_id = "hawk_eye"
	var name := I18n.t(SkillDB.skill("pin_feather").display_name)
	var inherited := " ".join(GearAppraisal.details(p, piece))
	_check(inherited.contains(name) and not inherited.contains(skill) and GearAppraisal.assess(p, piece).headline.contains(name),
		"APPRAISAL: advancing or changing class updates the mapped rank and trigger")
	var low := _appraised("knight_blade", {"vigor":44})
	var high := _appraised("knight_blade", {"vigor":45})
	var tier := GearAppraisal.assess(p, high)
	_check(not GearAppraisal.assess(p, low).notable and tier.notable and tier.special and tier.headline.contains("T3")
		and GearAppraisal.details(p, high)[0].contains("[30–50]"),
		"APPRAISAL: a non-perfect T3 roll stands out exactly at the level-adjusted threshold")
	var blue := _appraised("iron_sword", {"blue_heartwood":24})
	var blue_line := GearAppraisal.details(p, blue)[0]
	_check(GearAppraisal.assess(p, blue).special and blue_line.contains("T2") and blue_line.contains("[10–24]")
		and blue_line == I18n.f("Perfect · %s", [GearDB.affix_caption(blue.affixes[0], blue.def, p.class_id)]),
		"APPRAISAL: a blue perfect uses the cropped maximum while keeping its T2 label")
	var old := _appraised("iron_sword", {"vigor":24})
	old.legacy_roll = true
	var old_lines := GearAppraisal.details(p, old)
	_check(not GearAppraisal.assess(p, old).notable and old_lines.size() == 2 and old_lines[0] == I18n.t("Legacy affixes  ·  Reforging disabled")
		and old_lines[1] == GearDB.affix_line_text(old.affixes[0], p.class_id) and old_lines[1].contains("+24"),
		"APPRAISAL: a legacy value matching the modern ceiling has no false range, grade or perfect badge")
	var pact := _appraised("knight_blade", {"pact_slow":24, "pact_split":58, "surge_chain":66})
	var costs := " ".join(GearAppraisal.details(p, pact))
	_check(GearAppraisal.assess(p, pact).special and costs.contains(PactText.effect("pact_slow","24"))
		and costs.contains(PactText.effect("pact_split","58")) and costs.contains(SurgeText.line("surge_chain","66")),
		"APPRAISAL: pacts and conditional rolls show their actual penalty, retained damage and activation condition")
	var other := _appraised("fault_focus", {"hawk_eye":3})
	var other_text := " ".join(GearAppraisal.details(p, other))
	_check(not GearAppraisal.assess(p, other).special and other_text.contains(I18n.t("Other class · technique inactive"))
		and other_text.contains("[1–3]") and not other_text.contains(I18n.t(other.def.desc)),
		"APPRAISAL: an original set affix keeps its numerical range without an invented tier or another class's technique")
	p.class_id = "warrioress"
	var owned := " ".join(GearAppraisal.details(p, other))
	_check(GearAppraisal.assess(p, other).special and owned.contains(I18n.t(other.def.desc))
		and owned.contains(I18n.t(SkillDB.skill("searing_ground").display_name)),
		"APPRAISAL: the matching owner sees the actual technique and move variant")
	p.free()

func _test_appraisal_stock() -> void:
	var p := _appraiser()
	var white := _appraised("training_sword")
	white.quality = 107
	_check(not GearAppraisal.assess(p, white).notable, "APPRAISAL: ordinary three-socket stock is not automatically highlighted")
	white.quality = 108
	var good := GearAppraisal.assess(p, white)
	var stock := " ".join(GearAppraisal.details(p, white))
	_check(good.notable and not good.special and good.watch == "" and good.headline.contains("108%")
		and stock.contains("108%") and stock.contains("[90–110%]") and stock.contains(BaseTraits.title(white.def))
		and stock.contains(BaseTraits.describe(white)) and stock.contains(I18n.t("Incomplete")),
		"APPRAISAL: stock quality, scaled base trait and inactive status are visible independently of loot preferences")
	white.quality = 93
	white.socket_capacity = 5
	var sealed := GearAppraisal.assess(p, white)
	_check(sealed.notable and not sealed.special and sealed.headline == I18n.f("%d sockets", [5])
		and " ".join(GearAppraisal.details(p, white)).contains(I18n.f("%d sealed",[2])),
		"APPRAISAL: sealed capacity still makes this a five-socket base and the detail distinguishes sealed slots")
	white.sockets.assign(RuneWords.order("cleave"))
	var word := GearAppraisal.assess(p, white)
	var word_text := " ".join(GearAppraisal.details(p, white))
	_check(word.special and word.headline.contains(RuneWords.title("cleave")) and word_text.contains(RuneWords.description("cleave"))
		and word_text.contains(I18n.t("Equip to activate")),
		"APPRAISAL: a real runeword shows its shape change and does not claim to be equipped")
	white.durability = 0.0
	_check(GearAppraisal.details(p, white).has(I18n.t("Broken · repair to restore bonuses")),
		"APPRAISAL: broken stock warns that its bonuses must be restored")
	var epic := _appraised("ember_blade")
	epic.epic_roll = EpicMarks.bounds(epic.def).x
	var mark := GearAppraisal.assess(p, epic)
	var info := " ".join(GearAppraisal.details(p, epic))
	_check(mark.special and mark.notable and mark.headline == EpicMarks.title(epic.def)
		and info.contains(EpicMarks.range_text(epic.def)) and info.contains(EpicMarks.describe(epic.def, epic.epic_roll)),
		"APPRAISAL: the epic signature uses real status duration units, condition, cooldown and bounds")
	epic.epic_roll = EpicMarks.bounds(epic.def).y
	var best := GearAppraisal.assess(p, epic)
	var header := I18n.f("Exclusive · %s  [%s]", [EpicMarks.title(epic.def), EpicMarks.range_text(epic.def)])
	_check(best.priority > mark.priority and best.headline == I18n.f("Perfect · %s", [EpicMarks.title(epic.def)])
		and GearAppraisal.details(p, epic)[0] == I18n.f("Perfect · %s", [header]),
		"APPRAISAL: an actually perfect epic signature gets the top intrinsic priority and a matching detail label")
	epic.epic_roll = 0
	_check(not GearAppraisal.assess(p, epic).special and not " ".join(GearAppraisal.details(p, epic)).contains(EpicMarks.title(epic.def)),
		"APPRAISAL: unrolled epic stock cannot invent a signature or its value")
	var boss := _appraised("trophy_forest_trail")
	boss.imprint_effect = "trophy_ashen_plain"
	var inactive := GearAppraisal.details(p, boss)
	_check(GearAppraisal.assess(p, boss).special and inactive.has(I18n.t("Imprint unavailable"))
		and inactive.has(ImprintDB.describe(boss.def.id, boss.def.id)),
		"APPRAISAL: an unavailable donor uses the item's original effect instead of the unowned imprint")
	p.inventory.imprints[boss.imprint_effect] = true
	var active := GearAppraisal.details(p, boss)
	_check(not active.has(I18n.t("Imprint unavailable")) and active.has(ImprintDB.describe(boss.imprint_effect, boss.def.id)),
		"APPRAISAL: the actual remapped trigger and effect appear together once the donor is known")
	p.free()

func _test_appraisal_safety() -> void:
	var p := _appraiser()
	var piece := _appraised("training_sword")
	piece.quality = 110
	piece.sockets.assign(RuneWords.order("cleave"))
	piece.favorite = true
	var before := piece.to_save()
	var bag := p.inventory.to_save()
	var revision := p.inventory.revision
	var watch := p.loot_filter.revision
	var calls := []
	var on_change := func() -> void: calls.append(true)
	p.inventory.changed.connect(on_change)
	seed(218)
	var expected := randi()
	seed(218)
	var report := GearAppraisal.assess(p, piece)
	var lines := GearAppraisal.details(p, piece)
	_check(report == GearAppraisal.assess(p, piece) and lines == GearAppraisal.details(p, piece) and randi() == expected,
		"APPRAISAL: repeated review does not draw a new roll or alter the drop sequence")
	p.inventory.changed.disconnect(on_change)
	_check(before == piece.to_save() and p.inventory.to_save() == bag and calls.is_empty() and p.inventory.revision == revision
		and p.loot_filter.revision == watch and p.inventory.equipped.is_empty() and piece.uid == "",
		"APPRAISAL: reviewing a piece cannot learn a recipe, change a lock, equip or assign an id")
	var rng := RandomNumberGenerator.new()
	rng.seed = 218
	var errors := PackedStringArray()
	for id: String in ItemDB.ids():
		var def := ItemDB.item(id)
		if def.type != ItemDef.Type.EQUIPMENT:
			continue
		var sample := GearDB.generate(def, rng, true)
		var assessment := GearAppraisal.assess(p, sample)
		var rows := GearAppraisal.details(p, sample)
		if assessment.headline.is_empty() or rows.is_empty() or rows.has("") or assessment.notable != (assessment.priority > 0):
			errors.append(id)
	_check(errors.is_empty(), "APPRAISAL: all seeded equipment definitions have nonempty headings and details " + ", ".join(errors))
	p.free()
