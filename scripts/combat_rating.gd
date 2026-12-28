class_name CombatRating
extends RefCounted
## 一次地牢或一轮训练的纯数值成绩。连攻取最好的一段，其他技巧按同种动作在本轮的次数递减。
## 不因受伤、过门或等候扣回已经拿到的分。达到单项或总分上限后不再显示虚假的加分。
const TITLES := {"chain":"Pressure streak","link":"Cancel link","switch":"Skill switch","follow":"Air follow-up",
	"pursuit":"Air chase","dive":"Dive","form":"Aerial form","guard":"Perfect guard","dodge":"Perfect dodge","riposte":"Riposte",
	"stop":"Interrupted","precision":"Counter hit","cut":"Shot cut","return":"Shot returned","opening":"Opening hit",
	"trap":"Trap hit","wall":"Wall bounce","collision":"Body collision"}
var points: Array[int] = [0,0,0,0,0,0]
var counts := {}
## 按技巧保留真正计入总分的贡献，折减和封顶以后再累加。
var earned := {}
var score := 0
var best := 0
var latest := ""
var gain := 0
var sealed := false
## 挑战取原始命中和受伤事实，不受分项或总分上限影响。
var peak := 0
var injured := false
var chasing := false
var sky_finish := false

func rank_index() -> int:
	return _index(score)

static func grade_for(points: int) -> String:
	return RatingDB.RANKS[_index(points)]

static func _index(points: int) -> int:
	var cfg := RatingDB.rules()
	if not cfg.is_empty():
		for i in range(RatingDB.RANKS.size()-1,-1,-1):
			if points >= cfg.levels[i]:
				return i
	return 0

func grade() -> String:
	return RatingDB.RANKS[rank_index()] if started() else "—"

func started() -> bool:
	return best > 0 or score > 0

func remaining() -> int:
	var i := rank_index()+1
	var cfg := RatingDB.rules()
	if cfg.is_empty() or i >= RatingDB.RANKS.size():
		return 0
	return int(cfg.levels[i])-score

func pressure(length: int) -> void:
	if sealed or length <= best or RatingDB.rules().is_empty():
		return
	best = length
	for pair: Array in RatingDB.rules().chain:
		if length == int(pair[0]):
			_credit("chain",int(pair[1])-points[0])
			return

func earn(key: String) -> void:
	var cfg := RatingDB.rules()
	if sealed or cfg.is_empty() or not cfg.weights.has(key):
		return
	var seen := int(counts.get(key,0))
	counts[key] = seen+1
	if seen < cfg.repeat.size():
		_credit(key,roundi(cfg.weights[key]*cfg.repeat[seen]/100.0))

func _credit(key: String, amount: int) -> void:
	var axis: int = RatingDB.GROUPS[key]
	var increase := mini(amount,mini(int(RatingDB.rules().limit)-points[axis],100-score))
	if increase <= 0:
		return
	points[axis] += increase
	earned[key] = int(earned.get(key,0)) + increase
	score += increase
	latest = key
	gain = increase

## 只提示仍然能得分的技巧。优先把已有动作补完，不要求出现特定地形或敌人。
func advice() -> String:
	if score >= 100:
		return "Top rank reached"
	if not started():
		return "Land two separate attacks to start a streak."
	if counts.has("guard") or counts.has("dodge"):
		if not counts.has("riposte") and points[3] < RatingDB.rules().limit:
			return "Attack after a perfect defense to land a riposte."
	if counts.has("precision") or counts.has("stop") or counts.has("return"):
		if not counts.has("opening") and points[4] < RatingDB.rules().limit:
			return "Strike the marked foe again to use the opening."
	if not counts.has("precision") and points[4] < RatingDB.rules().limit:
		return "Interrupt just before the enemy strikes."
	if points[1] == 0:
		return "Connect two different skills in quick succession."
	if points[3] == 0:
		return "Guard or evade just before impact."
	if points[2] == 0:
		return "Launch an enemy and catch them in the air."
	if points[5] == 0:
		return "Knock a foe into a wall or another enemy."
	return "Vary your moves. Repeating one trick earns less."
