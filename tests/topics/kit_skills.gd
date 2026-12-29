extends "res://tests/harness.gd"
## 战斗方案的技能部分。读档、预演、切换各自用独立数据，真实的角色通知由整套方案的测试覆盖。

func _kit_mage() -> SkillBook:
	var book := SkillBook.new()
	book.set_class("sorceress")
	book.sp_total = 15
	book.learn("thunder_strike", 5)
	book.learn("spark_bolt", 5)
	book.set_slot(0, "thunder_strike")
	book.set_slot(4, "magic_shield")
	book.toggle_lock("heavy_strike")
	book.toggle_lock("thunder_strike")
	book.inscribe("thunder_strike", "spectrum")
	book.inscribe("spark_bolt", "fan")
	return book

func _test_kit_skill_capture() -> void:
	var book := _kit_mage()
	book.resets = 3
	book.set_cooldown("spark_bolt", 8.0, 3.0)
	var raw := KitSkills.capture(book)
	_check(raw.size() == 4 and raw.has_all(["ranks", "hotbar", "locked", "runes"]), "KIT SKILLS: exclude SP, reset count and cooldowns")
	_check(raw.runes == {"thunder_strike":"spectrum", "spark_bolt":"fan"} and raw.locked.size() == 2, "KIT SKILLS: keep common and class runes with both command locks")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(raw))
	saved.locked.reverse()
	_check(KitSkills.valid(saved, book.class_id) and KitSkills.matches(book, saved), "KIT SKILLS: JSON ranks and reordered locks match, including an unlearned buff on the bar")
	book.reset_all()
	book.swap_slots(0, 4)
	_check(raw.ranks.size() == 3 and raw.runes.size() == 2 and raw.hotbar[0] == "thunder_strike" and raw.locked.size() == 2, "KIT SKILLS: a later reset and bar edit leave all four saved fields intact")
	_check(not KitSkills.matches(book, raw), "KIT SKILLS: a reset no longer matches")

func _test_kit_skill_validation() -> void:
	var raw := KitSkills.capture(SkillBook.new())
	_check(KitSkills.valid(raw, "swordsman") and not KitSkills.valid(raw, "missing") and not KitSkills.valid(raw, "sorceress"), "KIT SKILLS: only known jobs with all granted skills can save an empty book")
	_check(not KitSkills.valid(null, "swordsman") and not KitSkills.valid({}, "swordsman"), "KIT SKILLS: reject missing skill containers")
	for patch: Dictionary in [
		{"sp":999}, {"ranks":[]}, {"locked":{}}, {"runes":[]}, {"hotbar":null}, {"hotbar":[""]},
		{"ranks":{9:1}}, {"ranks":{"unknown":1}}, {"ranks":{"saint_edge":1}}, {"ranks":{"war_cry":0}},
		{"ranks":{"war_cry":true}}, {"ranks":{"war_cry":1.5}}, {"ranks":{"war_cry":11}},
		{"ranks":{"triple_slash":1, "rising_slash":2}}, {"ranks":{"force_shockwave":1}},
		{"locked":[2]}, {"locked":["rising_slash"]}, {"ranks":{"war_cry":1}, "locked":["war_cry"]},
		{"ranks":{"rising_slash":1}, "locked":["rising_slash", "rising_slash"]},
	]:
		_check(not KitSkills.valid(raw.merged(patch, true), "swordsman"), "KIT SKILLS: reject malformed ranks, locks or fields " + str(patch))
	for bad: Variant in [false, "missing", "triple_slash", "steam_bolt", "force_shockwave", "basic_mastery"]:
		var bar := ["triple_slash", "", "", bad, "", ""]
		_check(not KitSkills.valid(raw.merged({"hotbar":bar}, true), "swordsman"), "KIT SKILLS: reject duplicate, foreign or unusable slot " + str(bad))
	raw.ranks = {"force_shockwave":1, "shockwave":3, "triple_slash":5, "rising_slash":3, "swift_step":1}
	_check(KitSkills.valid(raw, "swordsman"), "KIT SKILLS: allow force and passive ranks with prerequisites in reverse order")
	var mage := KitSkills.capture(_kit_mage())
	for runes: Dictionary in [{"thunder_strike":"nock"}, {"spark_bolt":"primer"}, {"spark_bolt":1}, {"spark_bolt":""}, {3:"fan"}, {"fire_ball":"fan"}]:
		_check(not KitSkills.valid(mage.merged({"runes":runes}, true), "sorceress"), "KIT SKILLS: reject invalid rune " + str(runes))

func _test_kit_skill_changes() -> void:
	var book := _kit_mage()
	var raw := KitSkills.capture(book)
	_check(KitSkills.plan(book, raw, 5).get("changes", -1) == 0, "KIT SKILLS: identical selections have no changes")
	book.swap_slots(0, 4)
	_check(not KitSkills.matches(book, raw) and KitSkills.plan(book, raw, 5).changes == 2, "KIT SKILLS: count both sides of a swap, including the unlearned skill")
	book.swap_slots(0, 4)
	book.toggle_lock("thunder_strike")
	_check(not KitSkills.matches(book, raw) and KitSkills.plan(book, raw, 5).changes == 1, "KIT SKILLS: a command lock alone changes one skill")
	book.toggle_lock("thunder_strike")
	book.inscribe("thunder_strike", "haste")
	_check(not KitSkills.matches(book, raw) and KitSkills.plan(book, raw, 5).changes == 1, "KIT SKILLS: changing a rune alone breaks the match")
	book.forget("thunder_strike")
	book.set_slot(0, "")
	_check(KitSkills.plan(book, raw, 5).changes == 1, "KIT SKILLS: rank, lock, slot and rune on one skill count once")

func _test_kit_skill_install() -> void:
	var book := SkillBook.new()
	book.set_class("sorceress")
	book.sp_total = 15
	book.resets = 4
	book.learn("basic_mastery", 1)
	book.set_slot(5, "heavy_strike")
	book.inscribe("heavy_strike", "pursuit")
	book.set_cooldown("heavy_strike", 7.0, 2.0)
	var edits := []
	book.changed.connect(func() -> void: edits.append(true))
	book.sp_gained.connect(func(amount: int) -> void: edits.append(amount))
	var before := book.to_save()
	var raw: Dictionary = JSON.parse_string(JSON.stringify(KitSkills.capture(_kit_mage())))
	var low := KitSkills.plan(book, raw, 4)
	_check(not low.ok and low.reason == "level" and low.item == "thunder_strike", "KIT SKILLS: name the skill above the character level")
	KitSkills.install(book, low)
	var ready := KitSkills.plan(book, raw, 5)
	_check(ready.ok and ready.reason == "" and ready.changes == 5 and book.to_save() == before and edits.is_empty(), "KIT SKILLS: preview may reuse all spent SP and failed installs are inert")
	raw.runes.clear()
	KitSkills.install(book, ready)
	_check(KitSkills.matches(book, KitSkills.capture(_kit_mage())) and book.ranks.thunder_strike is int, "KIT SKILLS: install the approved copy and replace old ranks, slots, locks and runes")
	_check(book.sp_total == 15 and book.sp_left() == 0 and book.resets == 4 and edits.is_empty(), "KIT SKILLS: no extra SP, skill resets or signals")
	_check(book.cooldown_total("heavy_strike") == 7.0 and book.cooldown_left("heavy_strike") == 2.0, "KIT SKILLS: removing an equipped rune leaves the running cooldown alone")
	book.reset_all()
	book.set_slot(0, "")
	KitSkills.install(book, ready)
	_check(KitSkills.matches(book, KitSkills.capture(_kit_mage())), "KIT SKILLS: installed fields do not alias the approved plan")

func _test_kit_skill_promotion() -> void:
	var book := SkillBook.new()
	book.set_class("swordsman")
	book.sp_total = 15
	book.learn("rising_slash", 1)
	var old := KitSkills.capture(book)
	book.set_class("blade_saint")
	book.set_class("blade_god")
	_check(KitSkills.matches(book, old) and not old.ranks.has("god_blade"), "KIT SKILLS: a base kit still matches after a free awakening grant")
	book.forget("rising_slash")
	var ready := KitSkills.plan(book, old, 10)
	KitSkills.install(book, ready)
	_check(ready.ok and ready.changes == 1 and book.rank("god_blade") == 1 and book.rank("rising_slash") == 1 and book.sp_left() == 0, "KIT SKILLS: restore the old build and retain the free grant below its learn level")
	var next := KitSkills.capture(book)
	next.ranks.god_blade = 2
	_check(KitSkills.plan(book, next, 19).reason == "level" and KitSkills.plan(book, next, 20).reason == "sp", "KIT SKILLS: the second granted rank checks both level and SP")
	book.sp_total += 40
	_check(KitSkills.plan(book, next, 20).ok, "KIT SKILLS: only the second granted rank costs SP")
	book.ranks.erase("god_blade")
	var bad := KitSkills.plan(book, next, 20)
	_check(not bad.ok and bad.item == "god_blade" and bad.reason == "invalid", "KIT SKILLS: a preset cannot mint an unowned grant")

func _test_kit_skill_loan() -> void:
	var book := SkillBook.new()
	book.set_class("swordsman")
	book.sp_total = 25
	var raw := KitSkills.capture(book)
	raw.ranks["triple_slash"] = 1
	var denied := KitSkills.plan(book, raw, 30)
	_check(not KitSkills.valid(raw, book.class_id) and not denied.ok and denied.reason == "invalid" and denied.item == "triple_slash", "KIT SKILLS: a loan without prerequisites cannot become a permanent build")
	var loan := KitSkills.plan(book, raw, 1, true)
	KitSkills.install(book, loan)
	_check(loan.ok and book.sp_left() == 0 and book.rank("triple_slash") == 1 and KitSkills.matches(book, raw), "KIT SKILLS: a practice loan ignores level and prerequisites")
	raw.ranks["triple_slash"] = 2
	var over := KitSkills.plan(book, raw, 1, true)
	_check(not over.ok and over.reason == "sp" and over.item == "triple_slash" and book.rank("triple_slash") == 1, "KIT SKILLS: practice still observes the borrowed SP budget")
	raw.ranks = {"wind_snare":1}
	_check(KitSkills.plan(book, raw, 1, true).reason == "invalid", "KIT SKILLS: a loan cannot change jobs")
