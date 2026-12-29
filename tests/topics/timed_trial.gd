extends "res://tests/harness.gd"
## 用固定物理步长检查端点，以独立小样本核对每秒伤害、削韧、支出和回合快照。

func _test_timed_trial_clock() -> void:
	var trial := TimedTrial.new(10)
	trial.advance(-1.0)
	trial.advance(NAN)
	_check(trial.elapsed == 0.0 and not trial.done() and trial.bins.size() == 10, "TRIAL: ignore invalid steps and start with ten seconds available")
	for i in 600:
		trial.strike("basic", 1)
		trial.advance(1.0 / 60.0)
	_check(trial.done() and trial.elapsed == 10.0 and trial.hits == 600, "TRIAL: the six hundredth step closes the ten second window")
	_check(trial.burst == 180 and trial.bins.count(60) == 10, "TRIAL: all ten bins receive sixty frames and the first three give the burst")
	var result := trial.snapshot()
	trial.strike("heavy", 20, 700)
	trial.paid(18, 4, 9.0, 2)
	trial.erode(3, true)
	trial.advance(5.0)
	_check(trial.snapshot() == result, "TRIAL: late hits, spending, breaks and elapsed time cannot change the result")

func _test_timed_trial_damage() -> void:
	var trial := TimedTrial.new()
	trial.strike("skill/flame_slash", 90, 7)
	trial.strike("skill/flame_slash", 10, 8)
	trial.advance(2.9999)
	trial.strike("dot/burn", 35, 90)
	trial.advance(0.0001)
	trial.strike("dot/burn", 7, 91)
	trial.strike("summon", 50, 3)
	trial.strike("basic", 0, 92)
	trial.strike("heavy", -9)
	_check(trial.total == 192 and trial.burst == 135, "TRIAL: count damage strictly before three seconds as burst")
	_check(trial.bins.slice(0, 4) == [100, 0, 35, 57] and trial.bins.size() == 15, "TRIAL: zero-fill quiet seconds and place a boundary hit in the next bin")
	_check(trial.sources == {"skill/flame_slash":100, "dot/burn":42, "summon":50}, "TRIAL: accumulate by source and drop nonpositive damage")
	_check(trial.hits == 3 and trial.best == 8, "TRIAL: periodic damage cannot add direct hits or raise the best combo")

func _test_timed_trial_rates() -> void:
	var trial := TimedTrial.new(30)
	_check(trial.dps() == 0 and trial.sustain() == 0 and trial.bins.count(0) == 30, "TRIAL: no opening damage yields zero rates")
	trial.strike("heavy", 150)
	_check(trial.dps() == 5 and trial.sustain() == 0, "TRIAL: even a single opener uses the entire selected duration")
	trial.advance(3.0)
	trial.strike("basic", 100)
	trial.advance(26.9999)
	trial.strike("dot/burn", 70)
	trial.advance(2.0)
	_check(trial.elapsed == 30.0 and trial.done() and trial.bins.back() == 70, "TRIAL: retain a hit just before the deadline and clamp an oversized step")
	_check(trial.dps() == 11 and trial.sustain() == 6, "TRIAL: round total damage over thirty seconds and later damage over twenty-seven")

func _test_timed_trial_cost() -> void:
	var trial := TimedTrial.new()
	trial.paid(18, 0, 1.25, 1)
	trial.paid(0, 12, 0.5, 3)
	trial.paid(7, 8, 0.0, 0)
	_check(trial.mana == 25 and trial.health == 20 and trial.gauge == 1.75 and trial.sigils == 4, "TRIAL: sum separate expenses including partial gauge units without requiring a hit")
	trial.paid(-3, -6, -0.75, -2)
	_check(trial.mana == 25 and trial.health == 20 and trial.gauge == 1.75 and trial.sigils == 4, "TRIAL: gains cannot offset actual spending")

func _test_timed_trial_poise() -> void:
	var trial := TimedTrial.new()
	trial.erode(4, false)
	_check(trial.poise == 4 and trial.breaks == 0 and trial.first_break == -1.0, "TRIAL: partial erosion has no first break time")
	trial.advance(1.25)
	trial.erode(2, true)
	trial.advance(0.5)
	trial.erode(6, true)
	_check(trial.poise == 12 and trial.breaks == 2 and trial.first_break == 1.25, "TRIAL: keep the earliest break and all actual erosion")
	var opening := TimedTrial.new()
	opening.erode(4, true)
	opening.advance(0.5)
	opening.erode(3, true)
	_check(opening.first_break == 0.0, "TRIAL: an immediate break is distinct from never breaking")

func _test_timed_trial_snapshot() -> void:
	var trial := TimedTrial.new(10)
	trial.strike("basic", 10, 1)
	trial.advance(4.5)
	trial.strike("heavy", 70, 2)
	trial.paid(3, 1, 1.5, 2)
	trial.erode(6, true)
	var result := trial.snapshot()
	_check(result == {"duration":10, "elapsed":4.5, "total":80, "burst":10, "hits":2, "best":2, "dps":8, "sustain":10,
		"poise":6, "breaks":1, "first_break":4.5, "mana":3, "health":1, "gauge":1.5, "sigils":2,
		"sources":{"basic":10, "heavy":70}, "bins":[10, 0, 0, 0, 70, 0, 0, 0, 0, 0]}, "TRIAL: export all totals and the full damage distribution")
	trial.strike("heavy", 20, 3)
	_check(result.get("sources", {}).get("heavy") == 70 and result.get("bins", []).count(70) == 1, "TRIAL: later strikes cannot alter a saved snapshot")
	result.get("sources", {}).clear()
	result.get("bins", []).clear()
	_check(trial.sources.get("heavy") == 90 and trial.bins.count(90) == 1, "TRIAL: editing the snapshot cannot touch live counters")
