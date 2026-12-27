class_name WorldDB
extends RefCounted
## 世界地图配置(data/world.json)的读取、校验和查询: 难度、区域, 和每个区域里的地牢。
## 只放数据, 不依赖场景节点。城镇和它的街区不在这里(见 TownDB)。
##
## 配置文件的结构:
##   difficulties  难度, 从低到高, 每档:
##       {"id": "expert", "name": "Expert", "color": "#6fb8ff", "level": 2, "hp": 2.0, "damage": 1.3, "exp": 1.1, "drops": 1.2, "gold": 1.2}
##     id / name / color   世界地图上这一档的名字和颜色(#rrggbb)
##     level      怪物等级比地牢的推荐等级高几级
##     hp / damage   怪物生命 / 攻击的倍率。带 boss_hp 时用推荐等级算基础值，再分别套用小怪或首领倍率。
##     tactics  可选，first 进攻延迟区间，recovery 出手间隔倍率，limit 同时进攻上限，gap 错峰秒数
##              environment 地形、team 战术、orders 精英号令。hint 给选关用。缺省走原先的独立 AI 配置。
##     exp / drops   经验 / 掉落率的倍率(见 Monster.die)
##     gold          怪物掉的金币的倍率(见 DropDB.roll_gold)
##     第一档总能进; 第 i 档(i > 0)要这个地牢在第 i-1 档通关过才解锁(和 DNF 一样; 记录在 Game.cleared)
##   regions  区域, 每个:
##       {"id": "sylvana", "name": "Sylvana", "blurb": "...", "at": [0.12, 0.54], "color": "#5f8f47", "terrain": "woods",
##        "map": "res://assets/world/sylvana/map.png",
##        "unlock": {"level": 5, "cleared": ["poison_marsh"], "quests": ["some_quest"]},
##        "dungeons": [
##          {"id": "forest_trail", "name": "Spore Greenhouse", "level": 1, "rooms": 6, "grid": [7, 6], "map_at": [0.13, 0.52], "desc": "...",
##           "unlock": {"cleared": ["thunder_ruins"]}}]}
##     at         区域在世界地图上的位置 [x, y], 0 ~ 1(地图的宽 / 高各算一份; 城镇在 [0.5, 0.5])
##     shooter  勇士起的后排怪物。encounters 依次轮换的地形组合，首组为区域特色，每组一个 trap 或一到两个 props。
##     terrain    地图上画的景物: woods(树林) / tower(高塔) / marsh(沼泽) / volcano(火山) / snow(雪松) / sky(云) / abyss(枯树) / waste(沙丘)
##     map        可选: 这个大陆的大陆地图的底图(一段 visual, 只能是一张图, 写法见 Art 的文件头; 任务 47), 按比例裁到铺满地图那一块,
##                上面摆着每个地牢的图片。不写 = 程序画的(按大陆的颜色铺一块 + 一条串起地牢的路)
##     portal     可选: 城镇里通向这个区域的门配的画面(一段 visual, 写法见 Art 的文件头; 见 TownDB 里城镇的 portal), 盖过城镇给所有门配的那一个
##     unlock     可选, 区域的解锁条件(和 DNF 一样: 到了等级、通关了前面的地牢才开), 不写 = 一开始就开着:
##            level    人物至少几级(>= 1 的整数)
##            cleared  通关过哪些地牢才开: 地牢 id 的数组(任意一档难度通关过就算), 可以指别的区域里的地牢
##            quests    完成过哪些任务才开: 任务 id 的数组(data/quests.json, 见 QuestDB)。那些 id 在不在由 QuestDB 查
##                      (任务的目标里要查这里的地牢, 所以是这里把每一条解锁条件交给它查: _prune -> check_quests; 不认识的丢掉并报错)
##            锁着的区域里每个地牢都进不去
##     地牢: level 推荐等级(= 第一档难度里怪物的等级), rooms 房间数, grid 网格 [x, y](按单元算, 一个单元 = 一屏;
##           不写 8 x 6; 房间占 1 ~ 9 个单元, 所以网格要比房间数大不少),
##           map_at 可选: 在所属大陆的大陆地图上的位置 [x, y], 0 ~ 1(地图的宽 / 高各算一份, 是这张图片的中心);
##                     不写 = 按它在大陆里排第几个摆在一条之字形的路上(见 map_slot)
##           picture 可选: 大陆地图上这个地牢的图片(一段 visual, 只能是一张图, 按比例裁到铺满图片那一块); 不写 = 程序画的占位
##           desc 可选, 面板里的一句说明,
##           unlock 可选, 这个地牢自己的解锁条件(写法同区域的): 它所属的区域开着、并且它自己的条件也满足才开,
##                     不写 = 所属的区域开着就能进,
##           monsters 普通房间允许的怪(至少一种), elites 可选, 精英房里的精英从哪些怪里抽(不写 = 精英房按普通房间刷),
##           elite_rooms / event_rooms 可选, 几个精英房 / 几个奇遇房(不写 0; 两个加起来不能超过 rooms - 2),
##           boss Boss 房的 Boss, boss_minions 可选, Boss 房里跟着 Boss 的怪,
##           monster_budget 可选, 每个单元的怪物值(>= 1 的整数, 不写 100):
##             {"monsters": [{"id": "slime"}, {"id": "ogre", "from": 0.35}],
##              "elites": [{"id": "ogre"}], "elite_rooms": 1, "event_rooms": 1,
##              "boss": "ogre_boss", "boss_minions": [{"id": "slime"}]}
##           monsters / elites / boss_minions 里的每一项: id 填怪物表(data/monsters.json, 见 MonsterDB)里的怪物;
##           from 可选: 离起点房多深(0 ~ 1)才开始出, 不写哪里都出(精英不看它);
##           weight 可选: 抽签的权重(> 0 的数), 不写 1 —— 同一种怪写两遍还是两倍(每条各算一份权重);
##           max 可选: 这种怪一个房间里最多几只(>= 1 的整数), 不写 = 不限(按怪物 id 数: 同一种怪写了几条, 每条都看这个房间里已经有了几只)。
##           这里只写"允许哪些怪", 不写数量: 小怪刷几只按怪物值算(房间的怪物值 = monster_budget x 房间的单元数,
##           从允许的怪里按权重抽、每次一只、直到放不下或者都到了上限; 怪物自己的怪物值是怪物表里的 cost, 见 GameData.DungeonDef)。
##           两个单元以上的房间里怪按单元分堆站, 远程怪(怪物表的 keep_distance)站在堆的后半边、不刷在门边上(见 Room._populate)
##           elite_count 可选: 每个精英房固定几只精英, 一个 >= 1 的整数或 [最少, 最多], 不写 1。精英从 elites 里按权重抽、
##           不看怪物值(算在房间的怪物值之外); 小怪照普通房间的规则取
##           Boss 房: boss 一个 + 扣掉 Boss 的怪物值以后取得下的 boss_minions; 奇遇房现在不刷怪
##           breakables 可选: 地牢里允许哪些可破坏物(和 DNF 地牢里的木桶 / 罐子一样, 表在 data/breakables.json, 见 BreakableDB),
##                       每一项 {"id": 可破坏物的 id, "weight": 抽签的权重(> 0 的数, 不写 1)}; 不写 = 这个地牢没有可破坏物
##           breakable_count 可选: 每个单元(一屏的地面)摆几个, [最少, 最多](整数, 都 >= 0, 最少 <= 最多), 不写 [0, 2]。
##                       每个单元掷一次, 每个从 breakables 里按权重抽(GameData.DungeonDef.roll_breakables); 起点房 / 奇遇房不摆,
##                       摆在哪儿见 Room._populate。可破坏物不是怪, 不占怪物值
##           bg 可选: 背景图(和 DNF 的城镇 / 地牢背景图一样, 任务 44)。一张图(写法见 Art 的文件头: 一张图 / 图里的一块), 再能写
##                      fit(铺法)/ parts(换掉了场地的哪几块)/ lanes(地面的隔格加深还画不画), 同城镇街区的 bg(见 TownDB)。
##                      还能按房间挑: 一个值(所有的房间都用它)/ [值, ...](几个里随机抽)/ {"boss": 值, "1x1": 值, "default": 值}
##                      (键是房间的类型 normal / start / elite / event / boss 或者大小 几x几 个单元; 先看大小、再看类型、最后 default, 见 Art.parse_room_choice)。
##                      不写 = 程序画的。每个房间挑哪张由它自己的内容种子定, 再进来还是它(Room.build)
##           bgm 可选: 背景音乐(一段 music, 写法见 AudioDB; 换到它的时候交叉淡化), 也能按房间挑(写法同 bg); 不写 = audio.json 里 dungeon 那一段
##           obstacles 可选: 普通房间里的障碍用哪几种(表在 data/obstacles.json, 见 ObstacleDB), 写法同 breakables; 数量还是按地面的面积算
##                      (同没配的时候)。不写 = 随机尺寸的方块
##           traps 可选: 普通房间允许的陷阱(和 DNF 的地刺一样, 表在 data/traps.json, 见 TrapDB / Trap), 写法同 breakables; 不写 = 这个地牢没有陷阱。
##                      陷阱不挡路、不计入清房, 只伤人物这一边的实体
##           trap_count 可选: 每个单元摆几个陷阱, [最少, 最多](整数, 都 >= 0, 最少 <= 最多), 不写 [0, 1]。起点房 / 奇遇房不摆; 摆在哪儿见 Room._place_traps
##           room_rewards 可选: 每个战斗房清完发经验，代替逐只击杀经验。normal、elite、boss 是普通、精英、首领房的正整数经验。
##             gear 是非首领的随机装备概率倍率，boss_rolls 是首领的装备掷点次数上限。材料和金币不变。
##           opening 可选: 孢子温室首访六房。nursery、pump 是普通怪 id 数组，elite、event 分别是精英、事件 id，
##             minions 是首领随从 id 数组。只从本地牢的对应表里选，整段有误时仍按随机布局开局。
##           events 可选: 奇遇房里允许出哪些事件(和 DNF 的歇脚点 / 宝箱一样, 表在 data/events.json, 见 EventDB), 写法同 breakables:
##                       每一项 {"id": 事件的 id, "weight": 抽签的权重(> 0 的数, 不写 1)}; 不写 = 这个地牢的奇遇房里什么都没有。
##                       一个奇遇房第一次建的时候按权重抽一件摆在房间正中(GameData.DungeonDef.roll_event_room); 它不是怪, 不计入清房
##           校验: from 最小的那几种怪里最便宜的一种也比一个单元的怪物值贵时报错(离起点房最近的那种深度上一格的普通房间会是空的;
##           更深的地方这些怪照样出, 所以只查最靠前的一段就够)
##           bg / bgm / obstacles / traps 写坏了当没写, 记一条错误; obstacles / traps 里表里没有的种类丢掉并报错; trap_count 写坏了当 0 个(同 breakable_count)
##           unlock 写坏了(不是对象 / 不认识的键 / level 不是 >= 1 的整数 / cleared 不是地牢 id 的数组 / quests 不是任务 id 的数组)当没写, 记一条错误;
##           cleared 里不认识的地牢、quests 里不认识的任务丢掉并报错; 解锁条件互相等着的地牢(A 要通关 B、B 所在的区域又要通关 A)永远开不了, 报错
##
## 想加一个地牢: 往它所属的区域的 dungeons 里加一份。
## 想加一个区域: 往 regions 里加一份, 再在城镇的配置里给它一扇门(data/towns.json 的 portals, 见 TownDB)。
## 想让一个区域 / 地牢到了等级、或者通关了某个地牢才开: 给它写上 unlock。
## 想换一个地牢的怪: 改它的 monsters / boss / boss_minions。想让它有可破坏物: 写上 breakables(种类)和 breakable_count(每个单元几个)。
## 想让它的奇遇房里有东西: 写上 events(允许哪些事件)。
## 想给它换画面 / 配乐: 写上 bg(背景图)/ bgm(背景音乐), 都能按房间挑; 障碍换成图: 写上 obstacles; 想放陷阱: 写上 traps(和 trap_count)。
## 配置文件顶上还能写 map: 世界地图的底图(一张图, 见 WorldMapUI); 不写 = 程序画的。
## 想给一个大陆换大陆地图的底图 / 给地牢换地图上的图片: 区域写 map、地牢写 picture(任务 47), 摆在哪儿写 map_at
## name / blurb / desc 写英文: 英文原文就是翻译键, 别的语言写在 data/i18n/world.csv(见 I18n), 显示的时候才翻译。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## terrain 可以填的值(世界地图上陆地的名字旁边、没配图片的地牢的占位图片里画的景物, 见 MapView._scenery)
const TERRAINS := ["woods", "tower", "marsh", "volcano", "snow", "sky", "abyss", "waste"]
## 地牢不写 map_at 时, 大陆地图上一排放几个(两排, 之字形: 第一排从左到右, 第二排从右到左)
const MAP_COLS := 4
const PATH := "res://data/world.json"
## 地牢不写 grid 时的网格(按单元算: 一个单元 = 一屏。9 个房间平均要占 30 个单元左右)
const DEFAULT_GRID := Vector2i(8, 6)
## 一档合格的难度都没有时补上的那一档(什么都不加, 游戏还能跑; 错误已经记下了)
const FALLBACK_DIFFICULTY := "normal"

static var _difficulties: Array[GameData.DifficultyDef] = []   ## 从低到高
static var _areas: Array[GameData.AreaDef] = []                ## 按配置里的顺序
## 地牢的 id -> DungeonDef(所有区域里的)
static var _dungeons: Dictionary = {}
## 地牢的 id -> 它所属的区域
static var _owners: Dictionary = {}
## 世界地图的底图(Art.parse 整理过的 visual); 空 = 程序画的
static var _map: Dictionary = {}
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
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
		push_warning("WorldDB: " + e)

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_difficulties.clear()
	_areas.clear()
	_dungeons.clear()
	_owners.clear()
	_map = {}
	errors = PackedStringArray()
	_loaded = false

# ---------------------------------------------------------------- 校验用的小工具
static func _pretty(x: float) -> String:
	return str(int(x)) if x == floorf(x) and absf(x) != INF else str(x)

static func _is_number(v) -> bool:
	return not (v is bool) and (v is int or v is float) and is_finite(float(v))

## data[key] 必须是一个数组, 否则记一条错误并返回空数组
static func _list(data: Dictionary, key: String) -> Array:
	var v = data.get(key)
	if not (v is Array):
		_fail("缺少 %s(应该是一个数组)" % key)
		return []
	return v

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

## raw[key] 的文字; 不写用 fallback, 写的不是文字就记一条错误并返回 fallback
static func _text(raw: Dictionary, key: String, where: String, fallback: String) -> String:
	var v = raw.get(key, fallback)
	if v is String:
		return v
	_fail("%s 的 %s 要是一段文字: '%s'" % [where, key, str(v)])
	return fallback

## v 是不是 >= min_value 的整数; 不是就记一条错误并返回 fallback
static func _whole(v, where: String, min_value: int, fallback: int) -> int:
	if ItemDB.whole_number(v, min_value):
		return int(v)
	_fail("%s 要是一个 >= %d 的整数: '%s'" % [where, min_value, str(v)])
	return fallback

## v 是不是大于 0 的倍率; 不是就记一条错误并返回 1.0
static func _factor(v, where: String) -> float:
	if _is_number(v) and float(v) > 0.0:
		return float(v)
	_fail("%s 要是一个大于 0 的倍率: '%s'" % [where, str(v)])
	return 1.0

## [x, y] -> Vector2: 两项都要是数, 并且都在 low ~ high 之间(超出的夹回来并记一条错误); 不是就记一条错误并返回 fallback
static func _pair(v, where: String, fallback: Vector2, low := -INF, high := INF) -> Vector2:
	if v is Array and v.size() == 2 and _is_number(v[0]) and _is_number(v[1]):
		var p := Vector2(float(v[0]), float(v[1]))
		var clamped := p.clamp(Vector2(low, low), Vector2(high, high))
		if clamped != p:
			_fail("%s 要在 %s ~ %s 之间: %s" % [where, _pretty(low), _pretty(high), str(v)])
		return clamped
	_fail("%s 要是 [x, y] 两个数: '%s'" % [where, str(v)])
	return fallback

## [x, y] -> Vector2i: 两项都要是 >= min_value 的整数; 不是就记一条错误并返回 fallback
static func _whole_pair(v, where: String, min_value: int, fallback: Vector2i) -> Vector2i:
	if v is Array and v.size() == 2 and ItemDB.whole_number(v[0], min_value) and ItemDB.whole_number(v[1], min_value):
		return Vector2i(int(v[0]), int(v[1]))
	_fail("%s 要是 [x, y], 两个都是 >= %d 的整数: '%s'" % [where, min_value, str(v)])
	return fallback

## "#rrggbb" -> Color; 写的不像颜色就记一条错误并返回 fallback
static func _color(v, where: String, fallback: Color) -> Color:
	if v is String and Color.html_is_valid(v):
		return Color(v)
	_fail("%s 要是一个颜色(#rrggbb): '%s'" % [where, str(v)])
	return fallback

# ---------------------------------------------------------------- 读取
static func _parse(data: Dictionary) -> void:
	_check_keys(data, ["difficulties", "regions", "map"], "配置文件")
	_difficulties.clear()
	_areas.clear()
	_dungeons.clear()
	_owners.clear()
	_map = Art.parse(data["map"], "配置文件的 map", _fail) if data.has("map") else {}

	var ids := {}
	for v in _list(data, "difficulties"):
		if v is Dictionary:
			_difficulties.append(_parse_difficulty(v, _difficulties.size(), ids))
		else:
			_fail("difficulties 里的一项不是一个对象: %s" % str(v))
	if _difficulties.is_empty():
		_fail("difficulties 里一档合格的难度都没有: 先按一档什么都不加的 Normal 处理")
		var d := GameData.DifficultyDef.new()
		d.id = FALLBACK_DIFFICULTY
		d.display_name = "Normal"
		_difficulties.append(d)

	for v in _list(data, "regions"):
		if v is Dictionary:
			var a := _parse_region(v)
			if a != null:
				_areas.append(a)
		else:
			_fail("regions 里的一项不是一个对象: %s" % str(v))
	_link_unlocks()
	_check_unlock_cycles()

## 区域 / 地牢的解锁条件(配置里的 unlock): 没写 = 没有条件(null)。
## 写坏了当没写并记一条错误: 不是对象、里面有不认识的键、level 不是 >= 1 的整数、cleared / quests 不是字符串的数组(坏掉的那一项不收)。
## 写了但一个条件都没有的, 也当没写。quests 指的任务在不在不在这里查(_prune 里交给 QuestDB 查)
static func _parse_unlock(v, where: String) -> GameData.UnlockDef:
	if v == null:
		return null
	if not (v is Dictionary):
		_fail("%s 的 unlock 要是一个对象: '%s'" % [where, str(v)])
		return null
	_check_keys(v, ["level", "cleared", "quests"], "%s 的 unlock" % where)
	var u := GameData.UnlockDef.new()
	if v.has("level"):   # 不写 = 不看等级: 只查写了的(默认值 0 不过 >= 1 的校验)
		u.level = _whole(v["level"], "%s 的 unlock.level" % where, 1, 0)
	var list = v.get("cleared", [])
	if not (list is Array):
		_fail("%s 的 unlock.cleared 要是一个数组(要通关过哪些地牢, 写地牢的 id): '%s'" % [where, str(list)])
	else:
		for e in list:
			if e is String and e != "":
				if not u.cleared.has(e):
					u.cleared.append(e)
			else:
				_fail("%s 的 unlock.cleared 里的一项要是地牢的 id: '%s'" % [where, str(e)])
	var quests = v.get("quests", [])
	if not (quests is Array):
		_fail("%s 的 unlock.quests 要是一个数组(要完成过哪些任务, 写任务的 id): '%s'" % [where, str(quests)])
	else:
		for e in quests:
			if e is String and e != "":
				if not u.quests.has(e):
					u.quests.append(e)
			else:
				_fail("%s 的 unlock.quests 里的一项要是任务的 id: '%s'" % [where, str(e)])
	return null if u.is_empty() else u

## 解锁条件里写的是不是认识的地牢: 不认识的丢掉并报错。全部区域读完之后再做(区域的条件可以指后面的区域里的地牢)
static func _link_unlocks() -> void:
	for a in _areas:
		_prune(a.unlock, "区域 '%s'" % a.id)
		for d in a.dungeons:
			_prune(d.unlock, "地牢 '%s'" % d.id)

static func _prune(u: GameData.UnlockDef, where: String) -> void:
	if u == null:
		return
	var kept: Array[String] = []
	for id in u.cleared:
		if _dungeons.has(id):
			kept.append(id)
		else:
			_fail("%s 的 unlock.cleared 里有不认识的地牢 '%s'(要是 world.json 里的地牢的 id), 这一条不收" % [where, id])
	u.cleared = kept
	# 要完成的任务在不在, 由任务表那边查(它查这里的地牢, 所以方向只能是这里交过去)
	check_quests(u, where)

## 解锁条件里的 quests 对着任务表查一遍: 不认识的任务从条件里拿掉并报错(留着的话那块区域 / 地牢永远开不了)。
## 任务表还没读完的时候(它比这边晚读)这边查不出来, 它读完了会自己再查一遍(QuestDB.pull_world)
static func check_quests(u: GameData.UnlockDef, where: String) -> void:
	for id in QuestDB.drop_unknown_quests(u):
		_fail("%s 的 unlock.quests 里有不认识的任务 '%s'(要是 quests.json 里的任务的 id), 这一条不收" % [where, id])

## a 这个区域里的地牢 d 要通关过哪些地牢才开: 区域的条件和它自己的并起来(重复的只留一个)
static func _prerequisites(a: GameData.AreaDef, d: GameData.DungeonDef) -> Array[String]:
	var ids: Array[String] = []
	var merged := GameData.UnlockDef.merge(a.unlock, d.unlock)
	if merged != null:
		ids = merged.cleared
	return ids

## 解锁条件会不会互相等着: A 要通关 B 才开, B(或 B 所在的区域)又要通关 A, 两个就永远开不了。
## 等级总有一天会到, 所以只看通关条件: 从"一个通关条件都没有的"起, 一轮一轮地把"要通关的都开得了的"加进来,
## 加不动了以后还开不了的就是成了一圈(包括指着它自己的), 每个报一条错误
static func _check_unlock_cycles() -> void:
	var reachable := {}   # 地牢的 id -> 开得了
	var progress := true
	while progress:
		progress = false
		for a in _areas:
			for d in a.dungeons:
				if reachable.has(d.id):
					continue
				var ok := true
				for id in _prerequisites(a, d):
					ok = ok and reachable.has(id)
				if ok:
					reachable[d.id] = true
					progress = true
	for a in _areas:
		for d in a.dungeons:
			if not reachable.has(d.id):
				_fail("地牢 '%s' 的解锁条件成了一圈: 它(或它所属的区域 '%s')要通关的地牢自己也要等它通关才开, 永远开不了"
					% [d.id, a.id])

## 一档难度。id 重复 / 缺了记一条错误, 但这一档还算数(档数和顺序不变)
static func _parse_difficulty(raw: Dictionary, index: int, ids: Dictionary) -> GameData.DifficultyDef:
	_check_keys(raw, ["id", "name", "color", "level", "hp", "damage", "exp", "drops", "gold", "boss_hp", "tactics", "hint"], "difficulties[%d]" % index)
	var d := GameData.DifficultyDef.new()
	d.index = index
	d.id = str(raw.get("id", ""))
	if d.id == "":
		_fail("difficulties[%d]: 要有 id" % index)
		d.id = "difficulty_%d" % index
	elif ids.has(d.id):
		_fail("难度 '%s': id 重复了" % d.id)
	ids[d.id] = true
	var where := "难度 '%s'" % d.id
	d.display_name = _text(raw, "name", where, d.id)
	d.color = _color(raw.get("color", "#ffffff"), "%s 的 color" % where, Color.WHITE)
	d.level_bonus = _whole(raw.get("level", 0), "%s 的 level" % where, 0, 0)
	d.hp = _factor(raw.get("hp", 1.0), "%s 的 hp" % where)
	d.damage = _factor(raw.get("damage", 1.0), "%s 的 damage" % where)
	if raw.has("boss_hp"):
		d.boss_hp = _factor(raw.boss_hp, "%s 的 boss_hp" % where)
	if raw.has("tactics"):
		d.tactics = _parse_tactics(raw.tactics, where)
	d.hint = _text(raw, "hint", where, "")
	d.exp = _factor(raw.get("exp", 1.0), "%s 的 exp" % where)
	d.drops = _factor(raw.get("drops", 1.0), "%s 的 drops" % where)
	d.gold = _factor(raw.get("gold", 1.0), "%s 的 gold" % where)
	return d

static func _parse_tactics(raw: Variant, where: String) -> Dictionary:
	var label := where + " 的 tactics"
	if not (raw is Dictionary):
		_fail(label + " 要是一个对象")
		return {}
	var before := errors.size()
	_check_keys(raw, ["first", "recovery", "limit", "gap", "team", "orders", "environment"], label)
	var t: Dictionary = raw
	var first := _pair(t.get("first"), label + ".first", Vector2(-1.0, -1.0), 0.0)
	if first.x < 0.0:
		return {}
	if first.x > first.y or not _is_number(t.get("gap")) or float(t.gap) < 0.0:
		_fail(label + " 首次出招时间区间或间隔有误")
		return {}
	for key: String in ["team", "orders", "environment"]:
		if not (t.get(key) is bool):
			_fail(label + "." + key + " 要是布尔值")
			return {}
	var recovery := _factor(t.get("recovery"), label + ".recovery")
	var limit := _whole(t.get("limit"), label + ".limit", 1, 1)
	if errors.size() != before:
		return {}
	return {"first": [first.x, first.y], "gap": float(t.gap), "recovery": recovery, "limit": limit,
		"team": t.team, "orders": t.orders, "environment": t.environment}

static func _parse_encounters(raw: Variant, where: String) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	if not (raw is Array):
		_fail(where + " 的 encounters 要是数组")
		return groups
	for group: Variant in raw:
		if group is Dictionary and group.size() == 1:
			if group.has("trap") and group.trap is String and TrapDB.has(group.trap):
				groups.append(group)
				continue
			var props: Variant = group.get("props")
			if props is Array and props.size() in [1, 2] and props.all(func(id: Variant) -> bool: return id is String and BreakableDB.has(id)):
				groups.append(group)
				continue
		_fail("%s 的 encounters 要有一个已知陷阱或一到两个可破坏物: %s" % [where, str(group)])
	return groups

## 一个区域和它的地牢。id 缺了 / 重复了返回 null(这个区域不要了); 地牢各自校验, 坏掉的那一个不要
static func _parse_region(raw: Dictionary) -> GameData.AreaDef:
	_check_keys(raw, ["id", "name", "blurb", "at", "color", "terrain", "portal", "map", "unlock", "dungeons", "shooter", "encounters"], "区域 %s" % str(raw))
	var id := str(raw.get("id", ""))
	if id == "":
		_fail("区域 %s: 要有 id" % str(raw))
		return null
	if _find_area(id) != null:
		_fail("区域 '%s': id 重复了" % id)
		return null
	var a := GameData.AreaDef.new(id, id)
	var where := "区域 '%s'" % id
	a.display_name = _text(raw, "name", where, id)
	a.blurb = _text(raw, "blurb", where, "")
	a.at = _pair(raw.get("at", [0.5, 0.5]), "%s 的 at" % where, Vector2(0.5, 0.5), 0.0, 1.0)
	a.color = _color(raw.get("color", "#6f7b9c"), "%s 的 color" % where, Color("6f7b9c"))
	var terrain := str(raw.get("terrain", "woods"))
	if not TERRAINS.has(terrain):
		_fail("%s 的 terrain 只能是 %s 里的一个: '%s'" % [where, str(TERRAINS), terrain])
		terrain = TERRAINS[0]
	if raw.has("shooter"):
		var shooter := _text(raw, "shooter", where, "")
		if MonsterDB.has(shooter) and MonsterDB.monster(shooter).keep_distance > 0.0:
			a.shooter = shooter
		else:
			_fail("%s 的 shooter 要填远程怪物 id: %s" % [where, shooter])
	a.encounters = _parse_encounters(raw.get("encounters", []), where)
	a.terrain = terrain
	if raw.has("portal"):
		a.portal = Art.parse(raw["portal"], "%s 的 portal" % where, _fail)
	# 大陆地图的底图(任务 47): 只能是一张图(它要画进界面的 _draw 里), 写法同背景图(bg); fit / parts / lanes 这里用不上
	if raw.has("map"):
		a.map_bg = Art.parse_backdrop(raw["map"], "%s 的 map" % where, _fail, false)
	a.unlock = _parse_unlock(raw.get("unlock", null), where)
	var list = raw.get("dungeons", [])
	if not (list is Array):
		_fail("%s 的 dungeons 不是一个数组" % where)
		list = []
	var lowest := 0
	var highest := 0
	for v in list:
		if not (v is Dictionary):
			_fail("%s 的 dungeons 里的一项不是一个对象: %s" % [where, str(v)])
			continue
		var d := _parse_dungeon(v, where, a.dungeons.size())
		if d == null:
			continue
		a.dungeons.append(d)
		_owners[d.id] = a
		# 区域的推荐等级范围 = 它的地牢里最低 ~ 最高的等级
		lowest = d.level if a.dungeons.size() == 1 else mini(lowest, d.level)
		highest = d.level if a.dungeons.size() == 1 else maxi(highest, d.level)
	a.levels = Vector2i(lowest, highest)
	if a.dungeons.is_empty():
		_fail("%s 里一个地牢都没有" % where)
	return a

## 一个地牢。id 缺了 / 重复了(所有区域里不能重)返回 null; 刷怪配置写坏的条目被丢掉, 错误记下来
## index = 这个地牢在它所属的区域里排第几个(从 0 起): 不写 map_at 时按它摆到那条之字形的路上
static func _parse_dungeon(raw: Dictionary, region: String, index: int) -> GameData.DungeonDef:
	_check_keys(raw, ["id", "name", "level", "rooms", "grid", "map_at", "picture", "desc", "unlock", "monster_budget", "monsters", "elites", "elite_count", "elite_rooms", "event_rooms", "boss", "boss_minions",
		"breakables", "breakable_count", "events", "opening", "room_rewards", "bg", "bgm", "obstacles", "traps", "trap_count"], "地牢 %s" % str(raw))
	var id := str(raw.get("id", ""))
	if id == "":
		_fail("%s 的 dungeons 里: 地牢要有 id: %s" % [region, str(raw)])
		return null
	if _dungeons.has(id):
		_fail("地牢 '%s': id 重复了" % id)
		return null
	var where := "地牢 '%s'" % id
	var level := _whole(raw.get("level", 1), "%s 的 level" % where, 1, 1)
	var rooms := _whole(raw.get("rooms", 9), "%s 的 rooms" % where, 1, 9)
	var grid := _whole_pair(raw.get("grid", [DEFAULT_GRID.x, DEFAULT_GRID.y]), "%s 的 grid" % where, 1, DEFAULT_GRID)
	var default_budget := GameData.DungeonDef.BUDGET_PER_UNIT
	var d := GameData.DungeonDef.new(id, id, level, rooms, grid)
	d.display_name = _text(raw, "name", where, id)
	d.desc = _text(raw, "desc", where, "")
	# 大陆地图上的位置(任务 47): 不写 = 按排在大陆里第几个走那条之字形的路; 写出地图之外的夹回地图里
	if raw.has("map_at"):
		d.map_at = _pair(raw["map_at"], "%s 的 map_at" % where, map_slot(index), 0.0, 1.0)
	else:
		d.map_at = map_slot(index)
	d.unlock = _parse_unlock(raw.get("unlock", null), where)
	d.monster_budget = _whole(raw.get("monster_budget", default_budget), "%s 的 monster_budget" % where, 1, default_budget)
	d.monsters = _parse_spawns(raw.get("monsters", []), "%s 的 monsters" % where)
	if d.monsters.is_empty():
		_fail("%s 的 monsters 至少要留得下一种怪(不然普通房间里什么都没有)" % where)
	d.elites = _parse_spawns(raw.get("elites", []), "%s 的 elites" % where)
	d.elite_count = _count_range(raw.get("elite_count", 1), "%s 的 elite_count" % where)
	d.elite_rooms = _whole(raw.get("elite_rooms", 0), "%s 的 elite_rooms" % where, 0, 0)
	d.event_rooms = _whole(raw.get("event_rooms", 0), "%s 的 event_rooms" % where, 0, 0)
	# 精英房 / 奇遇房只能从普通房间里挑: 两个加起来不能超过 rooms - 2, 超出的夹回来
	var spare := maxi(0, rooms - 2)
	if d.elite_rooms + d.event_rooms > spare:
		_fail("%s: elite_rooms + event_rooms(%d + %d)不能超过 rooms - 2(%d), 超出的先不放" % [where, d.elite_rooms, d.event_rooms, spare])
		d.elite_rooms = mini(d.elite_rooms, spare)
		d.event_rooms = mini(d.event_rooms, spare - d.elite_rooms)
	d.boss = str(raw.get("boss", ""))
	if d.boss == "":
		_fail("%s: 地牢要有 boss(Boss 房的 Boss, 怪物表里的 id)" % where)
	elif not MonsterDB.has(d.boss):
		_fail("%s: 没有怪物 '%s'(boss 要是怪物表里的 id)" % [where, d.boss])
		d.boss = ""
	elif MonsterDB.monster(d.boss).ally:
		# 召唤物是技能召出来替人物打的, 不能当成地牢里的 Boss
		_fail("%s: '%s' 是召唤物(怪物表里的 ally), 不能当 Boss" % [where, d.boss])
		d.boss = ""
	elif MonsterDB.monster(d.boss).underling:
		# 小弟是别的怪的招召出来的(任务 72), 也不能
		_fail("%s: '%s' 是小弟(怪物表里的 underling), 是别的怪召出来的, 不能当 Boss" % [where, d.boss])
		d.boss = ""
	d.boss_minions = _parse_spawns(raw.get("boss_minions", []), "%s 的 boss_minions" % where)
	d.breakables = _parse_entries(raw.get("breakables", []), "%s 的 breakables" % where, BreakableDB.has, "可破坏物")
	d.events = _parse_entries(raw.get("events", []), "%s 的 events" % where, EventDB.has, "事件")
	if raw.has("room_rewards"):
		d.room_rewards = _room_rewards(raw["room_rewards"], where + " 的 room_rewards")
	if raw.has("opening"):
		var problem := _opening_error(d, raw["opening"])
		if problem == "":
			d.opening = raw["opening"].duplicate(true)
		else:
			_fail("%s 的 opening: %s" % [where, problem])
	# 画面 / 配乐 / 障碍物 / 陷阱(任务 44): 都是可选的, 不写 = 程序画的 / 默认的
	d.bg = Art.parse_room_choice(raw.get("bg"), "%s 的 bg" % where, _fail, Art.parse_backdrop) if raw.has("bg") else {}
	d.bgm = Art.parse_room_choice(raw.get("bgm"), "%s 的 bgm" % where, _fail, AudioDB.parse_music) if raw.has("bgm") else {}
	d.obstacles = _parse_entries(raw.get("obstacles", []), "%s 的 obstacles" % where, ObstacleDB.has, "障碍物")
	d.traps = _parse_entries(raw.get("traps", []), "%s 的 traps" % where, TrapDB.has, "陷阱")
	if raw.has("picture"):
		# 大陆地图上的图片: 只能是一张图, 写法同背景图
		d.picture = Art.parse_backdrop(raw["picture"], "%s 的 picture" % where, _fail, false)
	# 不写 = 每个单元 0 ~ 2 个可破坏物 / 0 ~ 1 个陷阱(DungeonDef 里的默认值); 写坏了记一条错误、当 0 个(两个数合成不了一个范围, 不猜是哪个)
	if raw.has("breakable_count"):
		d.breakable_count = _count_range(raw["breakable_count"], "%s 的 breakable_count" % where, 0)
	if raw.has("trap_count"):
		d.trap_count = _count_range(raw["trap_count"], "%s 的 trap_count" % where, 0)
	_check_affordable(d, where)
	_dungeons[id] = d
	return d

## 残缺的表整段不用，避免怪物停止给经验却没有清房奖励。
static func _room_rewards(raw: Variant, where: String) -> Dictionary:
	if not raw is Dictionary:
		_fail(where + " 应是对象")
		return {}
	var before := errors.size()
	_check_keys(raw, ["normal", "elite", "boss", "gear", "boss_rolls"], where)
	var out := {}
	for key: String in ["normal", "elite", "boss", "boss_rolls"]:
		out[key] = _whole(raw.get(key), where + "." + key, 1, 1)
	out["gear"] = _factor(raw.get("gear"), where + ".gear")
	return out if before == errors.size() else {}

## 首访也用地牢自己已校验的候选表，普通怪、精英、事件、随从不能混用。
static func _opening_error(d: GameData.DungeonDef, plan: Variant) -> String:
	if d.id != "forest_trail" or d.room_count != 6 or d.boss == "":
		return "只适用于设有首领的六房温室"
	var pools := {"nursery": d.monsters, "pump": d.monsters, "elite": d.elites, "event": d.events, "minions": d.boss_minions}
	if not plan is Dictionary or plan.size() != pools.size() or not plan.has_all(pools.keys()):
		return "需要且只接受 nursery、pump、elite、event、minions"
	for slot: String in pools:
		var ids: Variant = [plan[slot]] if slot in ["event", "elite"] else plan[slot]
		if not ids is Array or (ids.is_empty() and slot != "minions"):
			return "%s 需要怪物列表" % slot
		var candidates: Array = pools[slot].map(func(entry: GameData.SpawnDef) -> String: return entry.id)
		for id in ids:
			if not id is String or id not in candidates:
				return "%s 的候选表里没有 %s" % [slot, str(id)]
	return ""

## 地牢的刷怪表会不会让普通房间什么都刷不了: 离起点房最近的那一段(from 最小的那些怪)里最便宜的一种要放得进一个单元的怪物值,
## 不然那种深度上一格的普通房间是空的(门开着), 报错。更深的段里前面这些怪照样出、候选只多不少, 所以只要最靠前的一段放得下,
## 后面每一段都放得下。只查普通房: 精英是固定几只、Boss 房一定有 Boss, 都不靠怪物值放得下。
## from 正好是 1 的怪不算(只有 Boss 房深到 1, 普通房到不了那么深)
static func _check_affordable(d: GameData.DungeonDef, where: String) -> void:
	var first := INF
	for s in d.monsters:
		if s.from < 1.0:
			first = minf(first, s.from)
	if first == INF:
		return
	var cheapest: int = GameData.DungeonDef.UNAFFORDABLE
	for s in d.monsters:
		if s.from <= first:
			cheapest = mini(cheapest, GameData.DungeonDef.monster_cost(s.id))
	if cheapest > d.monster_budget:
		_fail("%s: 从深度 %s 起允许的怪里最便宜的也要 %d 怪物值, 一个单元的房间只有 %d: 这种深度的普通房间会是空的、门开着。把 monster_budget 调大, 或者加一种便宜点的怪"
			% [where, _pretty(first), cheapest, d.monster_budget])

## "固定几个"的写法: 一个 >= min_value 的整数(最少 = 最多 = 它), 或者 [最少, 最多](两个都是 >= min_value 的整数, 最少 <= 最多)。
## 写坏了记一条错误并返回 (min_value, min_value)
static func _count_range(v, where: String, min_value := 1) -> Vector2i:
	if ItemDB.whole_number(v, min_value):
		return Vector2i(int(v), int(v))
	if v is Array and v.size() == 2 and ItemDB.whole_number(v[0], min_value) and ItemDB.whole_number(v[1], min_value) and int(v[0]) <= int(v[1]):
		return Vector2i(int(v[0]), int(v[1]))
	_fail("%s 要是一个 >= %d 的整数或者 [最少, 最多]: '%s'" % [where, min_value, str(v)])
	return Vector2i(min_value, min_value)

## 地牢里允许哪些可破坏物 / 事件的配置: [{id, weight}] -> SpawnDef 的列表(只用 id / weight, 抽签和刷怪表一样, 见 GameData.DungeonDef._draw)。
## known 问这种 id 在不在表里(BreakableDB.has / EventDB.has), what 是报错时对它的叫法。
## 写坏一条丢一条(没有 id / 表里没有这一种), 其余的照收; 权重写坏了换成 1
static func _parse_entries(v, where: String, known: Callable, what: String) -> Array[GameData.SpawnDef]:
	var result: Array[GameData.SpawnDef] = []
	if not (v is Array):
		_fail("%s 不是一个数组: '%s'" % [where, str(v)])
		return result
	for e in v:
		if not (e is Dictionary):
			_fail("%s 里的一项不是一个对象: %s" % [where, str(e)])
			continue
		_check_keys(e, ["id", "weight"], "%s 里的一项" % where)
		var s := GameData.SpawnDef.new()
		s.id = str(e.get("id", ""))
		if s.id == "":
			_fail("%s 里的一项要有 id: %s" % [where, str(e)])
			continue
		var label := "%s 里的 '%s'" % [where, s.id]
		if not known.call(s.id):
			_fail("%s: %s表里没有这一种" % [label, what])
			continue
		s.weight = _factor(e.get("weight", 1.0), "%s 的 weight" % label)
		result.append(s)
	return result

## 地牢里允许哪些怪的配置: [{id, from, weight, max}] -> SpawnDef 的列表(刷几只不在这里, 按怪物值算)。
## 写坏一条丢一条(没有 id / 怪物表里没有这种怪), 其余的照收; 深度 / 权重 / 上限写坏的换成能用的
static func _parse_spawns(v, where: String) -> Array[GameData.SpawnDef]:
	var result: Array[GameData.SpawnDef] = []
	if not (v is Array):
		_fail("%s 不是一个数组: '%s'" % [where, str(v)])
		return result
	for e in v:
		if not (e is Dictionary):
			_fail("%s 里的一项不是一个对象: %s" % [where, str(e)])
			continue
		_check_keys(e, ["id", "from", "weight", "max"], "%s 里的一项" % where)
		var s := GameData.SpawnDef.new()
		s.id = str(e.get("id", ""))
		if s.id == "":
			_fail("%s 里的一项要有 id: %s" % [where, str(e)])
			continue
		var label := "%s 里的 '%s'" % [where, s.id]
		if not MonsterDB.has(s.id):
			_fail("%s: 怪物表里没有这种怪物" % label)
			continue
		if MonsterDB.monster(s.id).ally:
			# 召唤物是技能召出来替人物打的, 不能当成地牢里的怪
			_fail("%s: '%s' 是召唤物(怪物表里的 ally), 不能刷在地牢里" % [where, s.id])
			continue
		if MonsterDB.monster(s.id).underling:
			# 小弟是别的怪的招召出来的(任务 72), 也不能
			_fail("%s: '%s' 是小弟(怪物表里的 underling), 是别的怪召出来的, 不能刷在地牢里" % [where, s.id])
			continue
		var f = e.get("from", 0.0)
		if not (f is bool) and (f is int or f is float) and is_finite(float(f)):
			# 超出 0 ~ 1 的夹回来(写 1.5 的意思是"最深的地方才出", 不能当成哪里都出), 并记一条错误
			s.from = clampf(float(f), 0.0, 1.0)
			if s.from != float(f):
				_fail("%s 的 from 要在 0 ~ 1 之间(离起点房多深才开始出): '%s'" % [label, str(f)])
		else:
			_fail("%s 的 from 要是 0 ~ 1 的数(离起点房多深才开始出): '%s'" % [label, str(f)])
		# 权重: > 0 的数, 不写 1(写坏了也换成 1)
		s.weight = _factor(e.get("weight", 1.0), "%s 的 weight" % label)
		# 一个房间里最多几只: >= 1 的整数, 不写 / 写坏了 = 不限
		if e.has("max"):
			s.room_max = _whole(e["max"], "%s 的 max" % label, 1, 0)
		result.append(s)
	return result

# ---------------------------------------------------------------- 查询
## 只查已经读进来的数据, 不去读文件: 解析配置的过程中(ensure_loaded 里)也能用
static func _find_area(id: String) -> GameData.AreaDef:
	for a in _areas:
		if a.id == id:
			return a
	return null

## 全部难度, 从低到高
static func difficulties() -> Array[GameData.DifficultyDef]:
	ensure_loaded()
	return _difficulties

static func difficulty_count() -> int:
	ensure_loaded()
	return _difficulties.size()

## 第 index 档(0 最低); 越界返回 null
static func difficulty(index: int) -> GameData.DifficultyDef:
	ensure_loaded()
	return _difficulties[index] if index >= 0 and index < _difficulties.size() else null

## 全部区域, 按配置里的顺序
static func areas() -> Array[GameData.AreaDef]:
	ensure_loaded()
	return _areas

static func area(id: String) -> GameData.AreaDef:
	ensure_loaded()
	return _find_area(id)

## 世界地图的底图(配置顶上的 map; Art.parse 整理过的 visual); 没配返回 {}
static func map_bg() -> Dictionary:
	ensure_loaded()
	return _map

## 地牢在大陆里排第 index 个(从 0 起)、又没写 map_at 时摆在哪儿(0 ~ 1, 图片的中心): 一排 MAP_COLS 个, 第一排从左到右,
## 第二排从右到左(接着第一排的末尾), 再往下还是这两排轮流。地图(728 x 420)上一张图片 120 x 98, 这样摆互不压着
static func map_slot(index: int) -> Vector2:
	var col := index % MAP_COLS
	var row := index / MAP_COLS
	if row % 2 == 1:
		col = MAP_COLS - 1 - col
	return Vector2((float(col) + 0.5) / float(MAP_COLS), 0.3 if row % 2 == 0 else 0.7)

## 按 id 找地牢(在所有区域里找); 没有返回 null
static func dungeon(id: String) -> GameData.DungeonDef:
	ensure_loaded()
	return _dungeons.get(id)

## id 这个地牢在哪个区域; 没有这个地牢返回 null
static func area_of(id: String) -> GameData.AreaDef:
	ensure_loaded()
	return _owners.get(id)
