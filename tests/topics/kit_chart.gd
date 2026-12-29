extends "res://tests/harness.gd"
## 战斗方案中的星盘。只用独立的 StarBook，覆盖存档格式、正式收藏与训练借用之间的边界。

func _chart(lit: Array, bindings := {}, sockets := {}) -> Dictionary:
	return {"lit":lit,"bindings":bindings,"sockets":sockets}

func _archer() -> StarBook:
	var b := StarBook.new()
	b.set_class("archer")
	b.light("echo",30)
	b.light("iron",30)
	b.assign("echo","twin_fang","archer")
	var c := b.jewels
	c.rng.seed = 197
	c.dust = 12
	c.earn("dew",4,true)
	c.earn("chime",4,true)
	c.earn("chime",1,true)
	c.earn("chime",1,true)
	c.roll("chime")
	c.set_stone("pulse","dew",b.lit)
	c.set_stone("iron","chime",b.lit)
	return b

func _test_kit_chart_capture() -> void:
	var b := _archer()
	var raw := KitChart.capture(b)
	var before := b.to_save()
	_check(raw == _chart(["pulse","spark","echo","iron"],{"echo":"twin_fang"},{"pulse":"dew","iron":"chime"}),"KIT CHART: capture only star ids, forms and socket choices")
	raw.lit.reverse()
	raw.sockets = {"iron":"chime","pulse":"dew"}
	_check(KitChart.matches(b,raw) and KitChart.plan(b,raw,"archer",30).get("changes") == 0,"KIT CHART: order never counts as an edit")
	raw.lit[0] = "pulse"
	_check(not KitChart.matches(b,raw),"KIT CHART: a duplicate cannot mask a missing node")
	raw = KitChart.capture(b)
	raw.bindings.clear()
	_check(not KitChart.matches(b,raw),"KIT CHART: detect a binding change alone")
	raw = KitChart.capture(b)
	raw.sockets.clear()
	_check(not KitChart.matches(b,raw) and before == b.to_save(),"KIT CHART: socket edits are visible and captures are private")

func _test_kit_chart_graph() -> void:
	var bridge := _chart(["echo","needle","glass","rain","shell"],{"echo":"twin_fang"})
	_check(KitChart.valid(bridge,"hawk_eye") and KitChart.valid(_chart([]),"swordsman"),"KIT CHART: accept a reversed bridge, promoted skills and an unspent chart")
	var rejected := 0
	for raw: Variant in [null,{},{"lit":[],"bindings":{}},bridge.merged({"progress":{}}),{"lit":{},"bindings":{},"sockets":{}},_chart([1]),_chart(["ghost"]),_chart(["pulse","pulse"]),_chart(["pulse","echo"])]:
		if not KitChart.valid(raw,"archer"):
			rejected += 1
	_check(rejected == 9 and not KitChart.valid(_chart([]),"ghost"),"KIT CHART: reject malformed fields, injected progress, unknown jobs, duplicates and disconnected nodes")
	var lit := ["pulse","spark","echo","iron","heart","focus"]
	rejected = 0
	for bindings: Dictionary in [{"echo":"twin_fang","focus":"twin_fang"},{"bind":"twin_fang"},{"echo":"spark_bolt"},{"echo":""},{"echo":12},{0:"twin_fang"}]:
		if not KitChart.valid(_chart(lit,bindings),"archer"):
			rejected += 1
	_check(rejected == 6 and KitChart.valid(_chart(lit,{"echo":"sunshaft","focus":"twin_fang"}),"archer"),"KIT CHART: require unlocked forms and distinct class skills, including future skills")

func _test_kit_chart_sockets() -> void:
	var lit := ["pulse","spark","shell","wind"]
	var relic := _chart(lit,{},{"shell":"volley","wind":"dew"})
	_check(KitChart.valid(relic,"hawk_eye") and not KitChart.valid(relic,"warrioress"),"KIT CHART: check the relic family without requiring ownership")
	var rejected := 0
	for sockets: Dictionary in [{"spark":"dew"},{"iron":"dew"},{"pulse":""},{"pulse":"ghost"},{"pulse":2},{1:"dew"},{"shell":"dew","wind":"dew"},{"shell":"volley","pulse":"gore"},{"shell":"dew","pulse":"chime","wind":"ruby"}]:
		if not KitChart.valid(_chart(lit,{},sockets),"archer"):
			rejected += 1
	_check(rejected == 9,"KIT CHART: reject branches, unlit roots, bad ids, duplicate stones, mixed legends and excess sockets")

func _test_kit_chart_requirements() -> void:
	var b := StarBook.new()
	b.set_class("archer")
	b.light("iron",1)
	var before := b.to_save()
	var target := _chart(["echo","spark","pulse","shell"],{"echo":"sunshaft"},{"pulse":"chime"})
	var bad := KitChart.plan(b,_chart(["echo"]),"archer",30)
	_check(not bad.get("ok",true) and bad.get("reason") == "invalid" and not bad.has("chart"),"KIT CHART: incomplete paths never produce an installable preview")
	var poor := KitChart.plan(b,target,"archer",1)
	_check(not poor.get("ok",true) and poor.get("reason") == "points" and poor.get("item") == "" and poor.get("changes") == 7,"KIT CHART: use star costs including the double-price crown")
	var missing := KitChart.plan(b,target,"archer",3)
	_check(not missing.get("ok",true) and missing.get("reason") == "jewel" and missing.get("item") == "chime","KIT CHART: identify the missing jewel at the exact point budget")
	KitChart.install(b,missing)
	_check(b.to_save() == before and not b.loan,"KIT CHART: failed planning and installation preserve the original chart")
	b.jewels.earn("chime",1)
	_check(KitChart.plan(b,target,"archer",3).get("ok",false),"KIT CHART: refund old stars and use current ownership")
	target.sockets = {"shell":"volley"}
	b.jewels.earn("aero",4)
	b.jewels.earn("briar",4)
	b.jewels.dust = 6
	missing = KitChart.plan(b,target,"archer",3)
	_check(missing.get("reason") == "jewel" and missing.get("item") == "volley" and b.jewels.can_forge("volley"),"KIT CHART: ingredients never substitute for a forged relic")
	_check(b.jewels.forge("volley") and KitChart.plan(b,target,"archer",3).get("ok",false),"KIT CHART: the same saved plan works after forging")

func _test_kit_chart_install() -> void:
	var b := _archer()
	var c := b.jewels
	var before := b.to_save()
	var state := c.rng.state
	var events := []
	b.changed.connect(func() -> void: events.append(true))
	var raw := _chart(["pulse","needle","echo","shell"],{"echo":"sunshaft"},{"pulse":"chime","shell":"dew"})
	var goal := raw.duplicate(true)
	var result := KitChart.plan(b,raw,"archer",3)
	var trial := result.get("chart") as StarBook
	_check(result.get("ok",false) and result.get("reason") == "" and result.get("item") == "" and result.get("changes") == 8 and trial != null,"KIT CHART: count four nodes, one rebind and three changed sockets")
	if trial == null:
		return
	_check(trial != b and trial.jewels != c and trial.left(3) == 0 and trial.jewels.rank("chime") == 2 and trial.jewels.lines("chime") == c.lines("chime") and trial.bond().get("kind") == "pull","KIT CHART: preview uses the live ranks, traits and proposed bond")
	raw.sockets.clear()
	raw.bindings.clear()
	trial.jewels.resolve("chime",true)
	trial.jewels.dust = 0
	_check(b.to_save() == before and KitChart.matches(trial,goal) and c.candidate("chime").size() == 2 and c.credits("chime") == 1 and events.is_empty(),"KIT CHART: preview cannot consume or resolve a real pending roll")
	KitChart.install(b,result)
	trial.reset()
	_check(KitChart.matches(b,goal) and b.jewels == c and b.left(3) == 0 and events.is_empty(),"KIT CHART: silently install independent copies into the existing books")
	var expected: Dictionary = before.jewels
	expected.sockets = goal.sockets
	_check(c.to_save() == expected and not b.loan and not c.loan and c.job == "archer" and c.rng.state == state,"KIT CHART: preserve the entire case, job, loan mode and random stream")
	KitChart.install(b,KitChart.plan(b,_chart([]),"archer",1))
	_check(b.lit.is_empty() and b.bindings.is_empty() and c.sockets.is_empty() and c.credits("chime") == 1 and events.is_empty(),"KIT CHART: an empty plan unsets all three choices only")

func _test_kit_chart_loan() -> void:
	var b := StarBook.new()
	b.set_class("hawk_eye")
	b.loan = true
	var raw := _chart(["pulse","spark","echo","shell"],{"echo":"twin_fang"},{"pulse":"chime","shell":"volley"})
	var result := KitChart.plan(b,raw,"hawk_eye",1)
	var trial := result.get("chart") as StarBook
	_check(result.get("ok",false) and trial != null and trial.loan and trial.jewels.rank("chime") == 3 and trial.legend("volley").get("percent") == 42 and b.lit.is_empty(),"KIT CHART: training borrows capped stars and both kinds of jewel in preview")
	KitChart.install(b,result)
	_check(KitChart.matches(b,raw) and b.left(1) == 12 and b.jewels.loan and b.jewels.progress.is_empty() and b.jewels.facets.is_empty(),"KIT CHART: borrowed layout grants no permanent progress or traits")
	var foreign := KitChart.plan(b,_chart(["pulse"],{},{"pulse":"sundown"}),"hawk_eye",1)
	var excess := KitChart.plan(b,_chart(ConstellationDB.stars.keys()),"hawk_eye",1)
	_check(foreign.get("reason") == "invalid" and excess.get("reason") == "points" and KitChart.matches(b,raw),"KIT CHART: the lab enforces classes and the loan cap")
