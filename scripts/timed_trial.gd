class_name TimedTrial
extends RefCounted
## 训练场的单次限时实测。场地负责发令和暂停，统计只接受发令后 [0, duration) 的实发事件。
## 每秒区间左闭右开。总秒伤和持续秒伤都按预定时长核算，停手、跑位和技能冷却也占用时间。
const BURST := 3

var duration: int
var elapsed := 0.0
var total := 0
var burst := 0
var hits := 0
var best := 0
var poise := 0
var breaks := 0
var first_break := -1.0
var mana := 0
var health := 0
var gauge := 0.0
var sigils := 0
var sources := {}
var bins: Array[int] = []

func _init(seconds: int = 15) -> void:
	duration = maxi(1, seconds)
	bins.resize(duration)
	bins.fill(0)

func done() -> bool:
	return elapsed >= duration

func advance(delta: float) -> void:
	if done() or delta <= 0.0 or not is_finite(delta):
		return
	elapsed = minf(duration, elapsed + delta)
	# 例如连加 180 次 1/60 可能略小于 3。只消去整秒边界的累计舍入误差。
	var second := roundf(elapsed)
	if absf(elapsed - second) < 0.00000001:
		elapsed = second

func strike(key: String, damage: int, combo: int = 0) -> void:
	if done() or damage <= 0:
		return
	total += damage
	sources[key] = int(sources.get(key, 0)) + damage
	bins[floori(elapsed)] += damage
	if elapsed < BURST:
		burst += damage
	if not key.begins_with("dot/"):
		hits += 1
		best = maxi(best, combo)

## 按每笔实际支付累加。返还和自然回复不冲抵先前的支出。
func paid(mp: int, hp: int, amount: float, marks: int) -> void:
	if done():
		return
	mana += maxi(mp, 0)
	health += maxi(hp, 0)
	gauge += maxf(amount, 0.0)
	sigils += maxi(marks, 0)

func erode(amount: int, broken: bool) -> void:
	if done() or amount <= 0:
		return
	poise += amount
	if broken:
		breaks += 1
		if first_break < 0.0:
			first_break = elapsed

func dps() -> int:
	return roundi(float(total) / duration)

func sustain() -> int:
	if duration <= BURST:
		return 0
	return roundi(float(total - burst) / (duration - BURST))

func snapshot() -> Dictionary:
	return {
		"duration": duration, "elapsed": elapsed, "total": total, "burst": burst,
		"hits": hits, "best": best, "dps": dps(), "sustain": sustain(),
		"poise": poise, "breaks": breaks, "first_break": first_break,
		"mana": mana, "health": health, "gauge": gauge, "sigils": sigils,
		"sources": sources.duplicate(), "bins": bins.duplicate(),
	}
