class_name TraitDB
extends RefCounted
## 特性表(data/traits.json)的读取、校验和查询。只放数据, 不依赖场景节点。
## 和 DNF 一样, 个性技能(花 QP)和特性技能(花 TP)是同一套: 都是花一种点数学的被动, 只差点数的来路。
## 点数怎么来、怎么花在 Player(qp_total / tp_total)和 TraitBook(挂在 Player.traits), 这里不认识人物。
##
## 配置文件的结构:
##   {"reset": {"base": 10000, "step": 5000, "cap": 50000}, "traits": [ {一项}, ... ]}
##     reset     可选, 重置的花费, 规则同技能的重置(见 SkillDB.reset_cost): 第一次免费, 之后 base + step x (n - 1), 不超过 cap。
##               base 必写(>= 0 的整数), step / cap 可选。不写 reset = 重置不要钱
##     traits    特性, 每项一份字典:
##       {"id": "strength", "name": "Strength", "desc": "…", "points": "qp", "max": 5, "cost": 1, "stats": {"str": [10, 5]}}
##       {"id": "reinforce_slash", "name": "Reinforce - Rising Slash", "points": "tp", "max": 3, "reinforce": {"skill": "rising_slash", "per": 8}}
##     id / name   必写; name 是英文原文, 翻译键(别的话写在 data/i18n/traits.csv)
##     desc        可选: 说明(英文原文, 翻译键)
##     points      必写: "qp"(个性技能, 花任务 / 成就给的 QP)/ "tp"(特性技能, 花升级给的 TP)
##     max         可选: 最高几级(>= 1 的整数), 不写 1
##     req_level   可选: 学它要的人物等级(>= 1 的整数), 不写 1
##     cost        可选: 每学一级要几点(value: 一个数, 或者 [1 级的, 每级加多少], 写法同技能的 req_sp), 不写 1
##     stats       属性加成 {键: value}: 键同被动技能的属性加成(ItemDB.STAT_INFO), 按等级线性。和 reinforce 二选一(和下面的 shield 都能一起写)
##     shield      可选(任务 81): 学了就一直生效的护盾(常驻的), 写法同技能的 shield(种类 / 盾值或次数 / 层数, 都按等级线性, 写法同 value);
##                 对象里还能多写三个——time 持续几秒(不写 = 没有时间限制, 直到被打碎)/ cooldown 没了之后几秒内不再挂(不写 = 0)/ "on": "hit" 挨了一下才挂上
##                 (不写 = 学会就挂、冷却一完再挂)。不写 cooldown 的没了之后不自己回来(升一级 / 重置了再学才是新的), 见 Player._kept_shields。
##                 stats / reinforce / shield / attack_element 至少要有一样(只带护盾 / 属性攻击的特性也行)
##     attack_element 可选(任务 82): 属性攻击——"fire" 或者几种的数组(ItemDB.ELEMENTS), 学了它人物的攻击都带上这些属性(见 Entity.attack_elements)。
##                 和 stats / reinforce / shield 都能一起写
##     reinforce   强化一个技能 {"skill": 技能表里的 id(攻击技能), "per": 每一级让那个技能的伤害多百分之几(>= 0)}。
##                 人物放那个技能的时候伤害乘 (1 + 百分之几 x 等级 / 100), 见 Player.skill_damage_scale
##
## 按等级变化的数值(下面写作 value)一律是: 一个数(每级都一样), 或者 [1 级的值, 每升一级加多少]
##
## 想加一项: 往 traits 里加一份。表里现有的是测试数据, 不是正式内容。
## 校验时的依赖: 这里 -> SkillDB(reinforce 指的技能要在表里, 而且是攻击技能) / ItemDB(属性的键)。没有谁反过来依赖这里。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

const PATH := "res://data/traits.json"

## 按配置里的顺序
static var _traits: Array[TraitDef] = []
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false
## 重置的花费 {"base", "step", "cap"}; 空 = 不要钱
static var _reset_rule: Dictionary = {}

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	# 强化指的技能要在技能表里; 属性的键要用到道具的属性表
	SkillDB.ensure_loaded()
	ItemDB.ensure_loaded()
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		_fail("读不到配置文件 %s" % PATH)
	else:
		var data = JSON.parse_string(f.get_as_text())
		if not (data is Dictionary):
			_fail("%s 不是一个 JSON 对象" % PATH)
		else:
			_parse(data)
	for e in errors:
		push_warning("TraitDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_traits = []
	errors = PackedStringArray()
	_loaded = false
	_reset_rule = {}

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_traits = []
	_reset_rule = {}
	_check_keys(data, ["reset", "traits"], "配置文件")
	_parse_reset(data.get("reset", null))
	var list = data.get("traits", [])
	if not (list is Array):
		_fail("traits 要是一个数组: '%s'" % str(list))
		list = []
	for i in list.size():
		var raw = list[i]
		if not (raw is Dictionary):
			_fail("traits[%d] 不是一个对象: '%s', 不要了" % [i, str(raw)])
			continue
		var where := "traits[%d]" % i
		var d := _parse_trait(raw, where)
		if d == null:
			continue
		if _find(d.id) != null:
			_fail("%s 的 id '%s' 和前面的一项重了, 这一项不要了" % [where, d.id])
		else:
			_traits.append(d)
	if _traits.is_empty():
		_fail("traits 里一项都没有")

## 重置的花费(格式见文件头): 不写 = 不要钱; 写了要 base(>= 0 的整数), step / cap 可选。写坏了当没写
static func _parse_reset(v) -> void:
	if v == null:
		return
	if not (v is Dictionary):
		_fail("reset 不是一个对象")
		return
	_check_keys(v, ["base", "step", "cap"], "reset")
	if not v.has("base") or not ItemDB.whole_number(v["base"], 0):
		_fail("reset 要有 base(>= 0 的整数): '%s'" % str(v.get("base")))
		return
	_reset_rule = {"base": int(v["base"]), "step": 0, "cap": -1}
	for key in ["step", "cap"]:
		if v.has(key):
			if ItemDB.whole_number(v[key], 0):
				_reset_rule[key] = int(v[key])
			else:
				_fail("reset.%s 要是一个 >= 0 的整数: '%s'" % [key, str(v[key])])
	if int(_reset_rule["cap"]) >= 0 and int(_reset_rule["cap"]) < int(_reset_rule["base"]):
		_fail("reset.cap(%d) 比 reset.base(%d) 还小: 第一次重置就要超过封顶了" % [int(_reset_rule["cap"]), int(_reset_rule["base"])])

## 一项特性(raw 是配置里的那一份)。id / points 不合格、效果没写 / 写错了的整份不要(返回 null); 别的字段写坏了报出来、换成能用的值
static func _parse_trait(raw: Dictionary, where: String) -> TraitDef:
	_check_keys(raw, ["id", "name", "desc", "points", "max", "req_level", "cost", "stats", "reinforce", "shield", "attack_element"], where)
	var d := TraitDef.new()
	var id = raw.get("id", "")
	if id is String and id != "":
		d.id = id
	else:
		_fail("%s 的 id 要是一段不为空的文字, 这一项不要了" % where)
		return null
	where = "%s '%s'" % [where, d.id]
	var name = raw.get("name", "")
	if name is String and name != "":
		d.display_name = name
	else:
		_fail("%s 的 name 要是一段不为空的文字(写英文)" % where)
	var desc = raw.get("desc", "")
	if desc is String:
		d.desc = desc
	else:
		_fail("%s 的 desc 要是一段文字: '%s', 当没有" % [where, str(desc)])
	var points = raw.get("points", "")
	if points is String and TraitDef.POINTS_NAMES.has(points):
		d.points = TraitDef.POINTS_NAMES.find(points) as TraitDef.Points
	else:
		_fail("%s 的 points 要是 %s 里的一种(花哪种点数): '%s', 这一项不要了" % [where, str(TraitDef.POINTS_NAMES), str(points)])
		return null
	if ItemDB.whole_number(raw.get("max", 1), 1):
		d.max_rank = int(raw["max"]) if raw.has("max") else 1
	else:
		_fail("%s 的 max 要是一个 >= 1 的整数(最高几级): '%s', 先按 1 算" % [where, str(raw.get("max"))])
		d.max_rank = 1
	if ItemDB.whole_number(raw.get("req_level", 1), 1):
		d.req_level = int(raw["req_level"]) if raw.has("req_level") else 1
	else:
		_fail("%s 的 req_level 要是一个 >= 1 的整数: '%s', 先按 1 算" % [where, str(raw.get("req_level"))])
		d.req_level = 1
	d.cost = _scaled(raw.get("cost", 1), "%s 的 cost" % where, d.max_rank, 0.0)
	var has_stats := raw.has("stats")
	var has_reinforce := raw.has("reinforce")
	var has_shield := raw.has("shield")
	var has_element := raw.has("attack_element")   # 属性攻击(任务 82): 第四种能单独写的效果
	if has_stats == has_reinforce and (has_stats or not (has_shield or has_element)):
		_fail("%s 要写 stats(属性加成)和 reinforce(强化一个技能)里的一种%s, 这一项不要了" % [where, "(只能写一种)" if has_stats else ""])
		return null
	if has_stats:
		var stats = raw["stats"]
		if stats is Dictionary:
			for k in stats:
				var key := str(k)
				if not ItemDB.STAT_INFO.has(key):
					_fail("%s 的 stats 里有不认识的键 '%s'(可以用的是 %s)" % [where, key, str(ItemDB.STAT_INFO.keys())])
					continue
				d.stats[key] = _scaled(stats[k], "%s 的 stats.%s" % [where, key], d.max_rank, -INF)
		else:
			_fail("%s 的 stats 要是一个对象 {键: 数值}: '%s', 当没有" % [where, str(stats)])
			return null
	elif has_reinforce:
		var reinforce = raw["reinforce"]
		if not (reinforce is Dictionary):
			_fail("%s 的 reinforce 要是一个对象 {skill, per}: '%s', 这一项不要了" % [where, str(reinforce)])
			return null
		_check_keys(reinforce, ["skill", "per"], "%s 的 reinforce" % where)
		d.reinforce_skill = str(reinforce.get("skill", ""))
		var skill := SkillDB.skill(d.reinforce_skill)
		if skill == null:
			_fail("%s 的 reinforce.skill 要是技能表里的 id: '%s', 这一项不要了" % [where, d.reinforce_skill])
			return null
		if skill.type != SkillDef.Type.ATTACK:
			_fail("%s 的 reinforce.skill '%s' 不是一个攻击技能(只有攻击技能有伤害可强化), 这一项不要了" % [where, d.reinforce_skill])
			return null
		var per = reinforce.get("per", 0.0)
		if not (per is int or per is float) or not is_finite(float(per)) or float(per) < 0.0:
			_fail("%s 的 reinforce.per 要是一个 >= 0 的数(每一级让那个技能的伤害多百分之几): '%s', 当 0" % [where, str(per)])
			per = 0.0
		d.reinforce_per = float(per)
	# 护盾(任务 81): 常驻的, 盾值 / 次数 / 层数按等级线性(同 stats 的 value); 对象里还能写 time / cooldown / on
	if has_shield:
		d.shields = CharacterDB.parse_shields(raw["shield"], "%s 的 shield" % where, _fail, _shield_amount.bind(d.max_rank), CharacterDB.count_value.bind(_fail, d.max_rank), true)
	# 属性攻击(任务 82): 学了就一直生效(见 Player._collect_attack_elements)。写了它(哪怕写坏了, 错上面已经报过)就不再说"什么都没写"
	if has_element:
		d.attack_elements = AttackDef.parse_elements(raw["attack_element"], where, _fail, "attack_element", "不写 = 没有")
	return d

## 护盾的盾值(特性 shield 里的 amount, 读法见 CharacterDB.parse_shields): 一个 value(数, 或者 [1 级的值, 每级加多少]), 每一级都要 > 0。
## 写坏了报错(这里只补"每一级都要 > 0"那一句, 别的是 _scaled 报的)、返回 null = 这个护盾不收。max_rank 在最后: 它是用 bind 接上去的
static func _shield_amount(v, where: String, max_rank: int) -> SkillDef.Scaled:
	var before := errors.size()
	var s := _scaled(v, "%s 的 amount" % where, max_rank, 0.0)
	if errors.size() > before:
		return null
	if s.at(1) <= 0.0 or s.at(max_rank) <= 0.0:
		_fail("%s 的 amount 在每一级都要 > 0(盾值: 护盾一共能吸收多少伤害): '%s'" % [where, str(v)])
		return null
	return s

## 一个 value(按等级变化的数值): 数, 或者 [1 级的值, 每级加多少], 写法同技能表。min_value 是每一级的值都要 >= 多少(cost 是 0)。
## 写坏了报出来、换成能用的值
static func _scaled(v, where: String, max_rank: int, min_value: float) -> SkillDef.Scaled:
	var s := SkillDef.Scaled.new()
	var base = v
	if v is Array:
		if v.size() != 2:
			_fail("%s 要是一个数, 或者 [1 级的值, 每级加多少]: '%s'" % [where, str(v)])
			return s
		base = v[0]
		s.step = _number(v[1], "%s 的每级增量" % where, -INF)
	s.base = _number(base, "%s 在 1 级的值" % where, min_value)
	# 线性的: 1 级和最高级都在范围内, 中间就都在
	if max_rank > 1:
		_number(s.base + s.step * float(max_rank - 1), "%s 在 %d 级的值" % [where, max_rank], min_value)
	return s

## v 是不是一个 >= min_value 的数; 不是就记一条错误并返回 fallback(这里只拿它查范围, 值留着)
static func _number(v, where: String, min_value: float) -> float:
	if not (v is int or v is float) or not is_finite(float(v)) or float(v) < min_value:
		_fail("%s 要是一个%s数: '%s'" % [where, "" if min_value == -INF else " >= %s 的" % _pretty(min_value), str(v)])
		return 0.0
	return float(v)

static func _pretty(x: float) -> String:
	return str(int(x)) if x == floorf(x) else str(x)

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

## 只查已经读进来的数据, 不去读文件
static func _find(id: String) -> TraitDef:
	for d in _traits:
		if d.id == id:
			return d
	return null

# ---------------------------------------------------------------- 查询
## 全部的特性, 按配置里的顺序
static func traits() -> Array[TraitDef]:
	ensure_loaded()
	return _traits

## id 这一项; 没有返回 null
static func def(id: String) -> TraitDef:
	ensure_loaded()
	return _find(id)

static func has(id: String) -> bool:
	return def(id) != null

## 花某一种点数的那些, 按配置里的顺序
static func traits_of(points: TraitDef.Points) -> Array[TraitDef]:
	var out: Array[TraitDef] = []
	for d in traits():
		if d.points == points:
			out.append(d)
	return out

## 一项特性 rank 级的时候的效果写成一句话(已翻译, 特性窗口的一行用): 属性加成是 "属性名 +20 (+25)", 几项用点隔开;
## 强化技能的是 "<技能名> damage +8% (+16%)"。括号里是下一级的, 到顶了不写; 没学的(0 级)按 1 级写。
## 带护盾的(任务 81)每种接一段 "<护盾名>  Absorbs …"(括号里是下一级, 同 CharacterDB.shield_rank_text); 带属性攻击的(任务 82)接 "Fire Attack"; 强化的那一种接在它们后面
static func effect_text(t: TraitDef, rank: int) -> String:
	var now := maxi(rank, 1)
	# 护盾(任务 81): 名字 + 那一行(括号里是下一级, 同属性的写法; 常驻的接着写怎么来、待多久)。强化的那一种也能带, 接在它的后面
	var shields := PackedStringArray()
	for s in t.shields:
		shields.append("%s  %s" % [I18n.t(CharacterDB.SHIELD_NAMES[s.kind]), CharacterDB.shield_rank_text(s, now, t.max_rank)])
	# 属性攻击(任务 82): "Fire Attack"(几种的都写出来)
	if not t.attack_elements.is_empty():
		shields.append(I18n.f("%s Attack", [ItemDB.element_names(t.attack_elements)]))
	var extra := "" if shields.is_empty() else "  ·  " + "  ·  ".join(shields)
	if t.has_reinforce():
		var skill := SkillDB.skill(t.reinforce_skill)
		var text := I18n.f("%s damage  +%d%%", [I18n.t(skill.display_name) if skill != null else t.reinforce_skill, roundi(t.reinforce_per * float(now))])
		if now < t.max_rank:
			text += "  (+%d%%)" % roundi(t.reinforce_per * float(now + 1))
		return text + extra
	var parts := PackedStringArray()
	for key in ItemDB.STAT_INFO:
		if t.stats.has(key):
			parts.append("%s %s" % [ItemDB.stat_name(key), SkillDB.pair_stat(t.stats[key], now, t.max_rank, key)])
	parts.append_array(shields)
	return "  ·  ".join(parts)

## 已经重置过 done 次之后再重置一次要多少金币(规则同技能的重置, 见 SkillDB.reset_cost)。不写 reset = 不要钱
static func reset_cost(done: int) -> int:
	ensure_loaded()
	if _reset_rule.is_empty() or done <= 0:
		return 0
	var cost := int(_reset_rule["base"]) + int(_reset_rule["step"]) * (done - 1)
	return mini(cost, int(_reset_rule["cap"])) if int(_reset_rule["cap"]) >= 0 else cost
