extends "res://tests/harness.gd"
## 首领奖励、抵扣、锁定、待选结果、训练借用及迁移。直接构造珠宝匣，避免依赖先前的角色与掉落顺序。

func _case() -> JewelCase:
	var c := JewelCase.new()
	c.rng.seed = 197
	return c

func _test_gem_appraise() -> void:
	var c := _case()
	var events := []
	c.changed.connect(func() -> void: events.append(true))
	var first := c.earn("dew",4,true)
	var original := c.lines("dew")
	_check(events.size() == 1 and GemTraits.valid(original) and first.get("lines") == original and c.candidate("dew").is_empty(),"APPRAISE: first boss clear creates both active lines in one grant")
	_check(c.rank("dew") == 2 and c.credits("dew") == 0 and not first.has("credit"),"APPRAISE: progression amount does not multiply credits")
	var second := c.earn("dew",4,true)
	var third := c.earn("dew",4,true)
	_check(events.size() == 3 and second.get("credit") == 1 and third.get("credit") == 1 and c.credits("dew") == 2 and c.lines("dew") == original,"APPRAISE: every repeat earns one local credit without changing the roll")
	_check(c.rank("dew") == 3 and c.count("dew") == 10 and c.dust == 2 and third.dust == 2,"APPRAISE: duplicates still grant full overflow dust")
	c.earn("ruby",1,true)
	_check(c.price("ruby") == 2 and c.price("dew") == 0 and c.price("dew",1) == 2,"APPRAISE: local credits only cover the base price")
	c.facets.dew.credits = JewelCase.DUST_CAP
	var full := c.earn("dew",1,true)
	_check(full.get("credit") == 0 and c.credits("dew") == JewelCase.DUST_CAP and full.dust == 1,"APPRAISE: cap credit and dust independently")
	_check(c.earn("gore",1,true).is_empty() and c.earn("dew",0,true).is_empty() and c.earn("bad",1,true).is_empty() and events.size() == 5,"APPRAISE: no invalid or legendary rewards")

func _test_gem_recast() -> void:
	var c := _case()
	c.earn("chime",3)
	var events := []
	c.changed.connect(func() -> void: events.append(true))
	_check(not c.roll("chime",0) and not c.roll("chime",2) and not c.roll("chime",-2) and not c.roll("dew") and not c.roll("hour") and events.is_empty(),"RECAST: no invalid slots, early locks, missing jewels or legends")
	_check(c.price("chime") == 0 and c.roll("chime") and c.candidate("chime").is_empty() and c.dust == 0 and events.size() == 1,"RECAST: first appraisal is free and immediately active")
	var original := c.lines("chime")
	c.dust = 3
	var state := c.rng.state
	_check(c.price("chime",0) == 4 and not c.roll("chime",0) and c.rng.state == state and c.dust == 3 and events.size() == 1,"RECAST: rejected charges preserve money and random sequence")
	_check(c.roll("chime") and c.dust == 1 and c.count("chime") == 3 and events.size() == 2,"RECAST: spend two dust once, keep jewel progression")
	var pending := c.candidate("chime")
	_check(pending.size() == 2 and original.size() == 2 and pending[0] != original[0] and pending[1] != original[1] and c.lines("chime") == original,"RECAST: change both unlocked lines, keep current effects until accepted")
	c.dust = 10
	state = c.rng.state
	_check(not c.roll("chime") and c.rng.state == state and c.dust == 10 and c.candidate("chime") == pending and events.size() == 2,"RECAST: pending decision blocks another payment even with sufficient dust")
	_check(c.resolve("chime",false) and not c.resolve("chime",true) and c.candidate("chime").is_empty() and c.lines("chime") == original and c.dust == 10 and events.size() == 3,"RECAST: discard without reroll or refund, cannot decide twice")
	_check(c.polish("chime") and c.rank("chime") == 2 and c.lines("chime") == original,"RECAST: polishing preserves the active pair")

func _test_gem_lock() -> void:
	var c := _case()
	c.earn("aero",1,true)
	c.earn("aero",1,true)
	c.earn("aero",1,true)
	var old := c.lines("aero")
	c.dust = 1
	_check(not c.roll("aero",0) and c.credits("aero") == 2 and c.dust == 1,"LOCK: discount cannot pay the lock surcharge")
	c.dust = 2
	_check(c.roll("aero",0) and c.dust == 0 and c.credits("aero") == 1,"LOCK: only spend one credit plus two dust")
	var pending := c.candidate("aero")
	_check(old.size() == 2 and pending.size() == 2 and pending[0] == old[0] and pending[1] != old[1],"LOCK: keep the entire prefix, reroll the suffix")
	c.earn("aero",1,true)
	_check(c.candidate("aero") == pending and c.credits("aero") == 2 and c.lines("aero") == old,"LOCK: boss clear while undecided preserves the paid result")
	_check(c.resolve("aero",true) and c.lines("aero") == pending and c.candidate("aero").is_empty() and c.credits("aero") == 2,"LOCK: accepting swaps in the exact shown pair")
	_check(c.roll("aero") and c.resolve("aero",false) and c.roll("aero") and c.resolve("aero",false) and c.credits("aero") == 0 and not c.can_roll("aero"),"LOCK: credits are consumed even if the new lines are discarded")
	c.dust = 4
	var ok := c.roll("aero",1)
	var other := c.candidate("aero")
	_check(ok and c.dust == 0 and other.size() == 2 and pending.size() == 2 and other[1] == pending[1] and other[0] != pending[0],"LOCK: paying full price can protect the suffix instead")

func _test_gem_snapshots() -> void:
	var c := _case()
	var first := c.earn("amber",4,true)
	var old := c.lines("amber")
	var copy := c.lines("amber")
	if copy.size() == 2:
		copy[0].tier = 0
		first.lines[1].key = "changed"
	_check(GemTraits.valid(old) and c.lines("amber") == old,"FACETS: active getter and grant receipt contain independent nested snapshots")
	c.earn("amber",4,true)
	c.earn("amber",4,true)
	c.roll("amber")
	var pending := c.candidate("amber")
	var draft := c.candidate("amber")
	if draft.size() == 2:
		draft[0].tier = 0
	_check(GemTraits.valid(pending) and c.candidate("amber") == pending,"FACETS: candidate getter cannot edit the actual result")
	var before := c.to_save()
	var other := _case()
	other.apply_save(before)
	if before.has("facets"):
		before.facets.amber.clear()
	_check(c.lines("amber") == old and c.candidate("amber") == pending and other.to_save() == c.to_save(),"FACETS: saving and applying isolate the entire nested tree")
	c.loan = true
	_check(c.resolve("amber",false) and c.price("amber",1) == 0 and c.roll("amber",1) and c.resolve("amber",true) and c.credits("amber") == 1 and c.dust == 2,"FACETS: practice costs no credits or dust")
	_check(c.roll("dew") and c.roll("dew",0) and c.resolve("dew",true) and not c.can_roll("gore") and not c.can_roll("twins") and not c.can_roll("bogus"),"FACETS: practice can appraise missing ordinary jewels only")
	c.apply_save(other.to_save())
	_check(not c.loan and c.lines("dew").is_empty() and c.lines("amber") == old and c.candidate("amber") == pending and c.credits("amber") == 1,"FACETS: restore the prior unresolved offer on return")
	var loan := _case()
	loan.loan = true
	loan.roll("dew")
	var projected := _case()
	projected.apply_save(loan.to_save())
	_check(GemTraits.valid(projected.lines("dew")) and projected.lines("dew") == loan.lines("dew"),"FACETS: preview includes temporary rolls even with an empty permanent collection")

func _test_gem_facet_save() -> void:
	var c := _case()
	c.earn("ruby",4,true)
	c.earn("ruby",1,true)
	c.earn("ruby",1,true)
	c.dust = 7
	c.set_stone("pulse","ruby",{"pulse":true})
	c.roll("ruby",0)
	var raw := _sample_save()
	raw.player.stars = {"lit":["pulse"],"bindings":{},"jewels":c.to_save()}
	var fixed := _clean_save(raw)
	var restored := _case()
	restored.apply_save(fixed.player.get("stars",{}).get("jewels",{}))
	_check(fixed.version == SaveDB.VERSION and SaveDB.errors.is_empty() and restored.to_save() == c.to_save(),"FACETS: active save preserves progression, sockets, money, active pair, candidate and credits")
	var offer := restored.candidate("ruby")
	_check(offer.size() == 2 and offer[0].tier is int and restored.facets.ruby.credits is int and restored.credits("ruby") == 1,"FACETS: JSON numbers restored to integers")
	_check(not restored.can_roll("ruby") and restored.resolve("ruby",true) and restored.lines("ruby") == offer and restored.dust == 5,"FACETS: after loading, take the saved roll without another bill")
	raw.version = 10
	fixed = _clean_save(raw)
	restored.apply_save(fixed.player.get("stars",{}).get("jewels",{}))
	_check(fixed.version == SaveDB.VERSION and SaveDB.errors.is_empty() and restored.to_save() == {"progress":{"ruby":6},"sockets":{"pulse":"ruby"},"dust":5},"FACETS: v10 cannot inherit fabricated lines, pending offers or credits")
	_check(restored.roll("ruby") and restored.dust == 5 and GemTraits.valid(restored.lines("ruby")),"FACETS: legacy jewels appraise once at no cost")

func _test_gem_facet_repair() -> void:
	var c := _case()
	c.earn("briar",4,true)
	c.earn("flare",4,true)
	c.dust = 6
	c.forge("gore")
	c.set_stone("pulse","briar",{"pulse":true})
	var old := c.lines("briar")
	var raw := c.to_save()
	var malformed := raw.duplicate(true)
	malformed.facets = false
	var errors := PackedStringArray()
	var safe := _case()
	safe.sanitize(malformed,{"pulse":true},errors)
	_check(not errors.is_empty() and safe.progress == c.progress and safe.sockets == c.sockets and safe.facets.is_empty(),"FACETS: broken block cannot erase the collection or sockets")
	var invalid := old.duplicate(true)
	if invalid.size() == 2:
		invalid[0].tier = 1.5
	raw.facets.briar = {"active":old,"pending":invalid,"credits":3,"locked":0}
	raw.facets.flare = {"active":invalid,"pending":old,"credits":4}
	raw.facets.gore = {"active":old}
	raw.facets.rime = {"active":old}
	errors.clear()
	safe = _case()
	safe.sanitize(raw,{"pulse":true},errors)
	_check(errors.size() == 5 and safe.count("gore") == 1 and safe.facets == {"briar":{"active":old,"credits":3}},"FACETS: reject invalid or stray lines, legendary and unowned keys, drop transient locks")
	var rejected := true
	for bad: Variant in [-1,1.5,JewelCase.DUST_CAP+1,true,"2"]:
		raw = c.to_save()
		raw.facets.briar = {"active":old,"pending":old,"credits":bad}
		safe = _case()
		errors.clear()
		safe.sanitize(raw,{"pulse":true},errors)
		rejected = rejected and errors.size() == 2 and safe.credits("briar") == 0 and safe.candidate("briar").is_empty() and safe.lines("briar") == old
	_check(rejected,"FACETS: reject identical offers and invalid balances without changing the active pair")
