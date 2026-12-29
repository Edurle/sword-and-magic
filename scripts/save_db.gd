class_name SaveDB
extends RefCounted
## 存档文件(和 DNF 一样, 人物的进度一直在: 关了游戏再开还接着上次玩。DNF 是记在服务器上, 这里是 user:// 下的一个文件)。
## v20 可选 player.loot_filter。共享仓库存入同目录独立文件，读写角色前先恢复跨文件交易。
## 一个角色一份 JSON: <dir>/character_<角色栏>.json。这里只管文件和格式(读、写、删、校验);
## 存什么、怎么从人物身上拼出来 / 套回人物身上, 在 Player / Inventory / SkillBook / Game 里(to_save / apply_save)。
##
## 文件的结构(version 是格式版本):
##   装备另存 sockets（孔序）或 epic_roll（本体印记数值），legacy_roll 标记升级时保留的旧版词条。
##   {"version": 23, "created": 建号的时间, "saved": 最后一次存的时间,          # Unix 秒
##    "player": {"name": "Ada", "class": "swordsman",                           # 版本 5 加的: 人物的名字 / 现在是哪一档职业(职业表的 id)
##               "level": 5, "exp": 45,                                        # 等级 / 这一级攒的经验
##               "skills": {"sp": 400,                                         # 一共拿到过多少 SP
##                          "ranks": {技能 id: 等级},
##                          "hotbar": [技能栏每一格的技能 id, "" = 空着],
##                          "resets": 重置过几次技能,                            # 版本 3 加的: 下一次重置的花费按它算
##                          "locked": [锁了指令的技能的 id],                      # 版本 5 加的
##                          "runes"?: {技能 id: 符文 id}},                       # 版本 12 加的
##               "kits"?: {方案位: {name,job,gear,skills,stars}},            # 版本 13，gear 只记物品和标识
##               "stars"?: {"lit": [节点 id], "bindings": {形态: 技能 id},   # 版本 9 独立星盘，等级决定点数
##                          "jewels"?: {"progress":收集进度, "dust":星尘, "sockets":镶孔, "facets"?:普通珠宝的词缀与重铸状态}},
##               "traits": {"levels": {特性 id: 等级}, "qp": 一共拿到过多少 QP, "resets": 重置过几次特性},   # 版本 5 加的(见 TraitBook); TP 按等级现算, 不存
##               "inventory": {"gold": 150,
##                             "etchings"?: [{"item": 来源紫装 id, "id": 机制词条 id, "value": 词条数值}],
##                             "imprints": [收录过的首领装备 id],  # 背包、穿戴和回购物品均可写 imprint_effect / imprint_trigger 来源 id
##                             "bag": {页 id: [null | {"id": 道具 id, "count": 几个, 额外数据有 "favorite"（已收藏）/ "quality"（基础品质）/ "plus" / "durability" / "amplify" /
##                                    "affixes": [{"id": 词条, "value": 数值, "locked": true 锁着的那条才有}], ...]},
##                             "equipped": {部位 id: {"id", "count", "favorite"?, "quality"?, "plus"?, "durability"?, "amplify"?, "affixes"?}},
##                             "quick": [null | {"id", "count"}],
##                             "buyback": {商店 id: [{"id", "count", "total", "quality"?, "plus"?, "durability"?, "amplify"?, "affixes"?}]},
##                             }},
##               "quests": {"active": {任务 id: {"since": [每个目标接的时候它看的计数是多少], "tracked": 追踪没}},
##                          "done": {任务 id: 完成过几次}, "day": {任务 id: 每日任务最近一次完成是在哪个重置日},
##                          "counters": {计数的键(QuestGoal.key): 一共多少次}, "achieved": [达成了的成就的 id]}},   # 版本 4 加的(见 QuestLog)
##    "cleared": {地牢 id: 连续通关到第几档},
##    "goals"?: {stars?: [装备 id], target?: {id, stage, tier, clears, picked, redeemed}},
##    "records"?: {地牢 id: {难度 id: {clears, time, score, combo, medals}}}}
##
## 规则:
##   - 写: 先写临时文件再改名, 写到一半断了(断电 / 被杀)上一份存档还在
##   - 读: 读进来先校验(sanitize)。存档是玩家的数据, 不是开发者写的配置, 所以校验的尺度是"修到能玩":
##     整份坏了(不是 JSON / 版本不认识)当作没有存档; 个别字段坏了只丢那一点、其余照常读
##     (不认识的道具 / 技能 / 地牢 / 商店丢掉, 越界的数夹回来)。发现的问题记进 errors 并 push_warning
##   - JSON 的数字读进来都是 float: 校验时都转回整数, 所以 apply_save 拿到的数都是 int(装备的耐久除外, 它本来就是小数)
##   - 版本 1 的存档(没有装备的强化等级 / 耐久, 物品栏也没扩充过)照读: 这些字段缺的就是默认值, 见 _upgrade;
##     版本 3 的存档(没有任务日志)也一样: 没接着任务、什么都没完成过、计数都是 0; 版本 4 的(没有名字 / 职业 / 特性 / 技能锁)
##     是默认名、第一个基础职业、没学特性、没锁; 版本 5 的(没有随机词条)照旧是不带词条
##   - 语言这些设置不在这里(I18n 的 settings.cfg)
##   - dir / slot 是存档在哪: 测试和截图脚本换成它们自己的, 不动玩家真正的存档

## 文件的格式版本。改了结构就在这里加一, 再给 _upgrade 写"老版本怎么升"
##   1 -> 2  装备多了自己的数据(强化等级 / 耐久)、物品栏多了开了几行: 1 版没写这些, 缺的就是默认值
##   2 -> 3  技能多了"重置过几次": 2 版没写, 缺的就是 0(下一次重置还是第一次的价)
##   3 -> 4  人物多了任务日志(接着的任务 / 完成过几次 / 终身的计数 / 成就): 3 版没写, 缺的都是空的
##   4 -> 5  人物多了名字 / 职业 / 特性, 技能多了锁了指令的: 4 版没写, 缺的都是默认值
##   5 -> 6  装备多了随机词条(任务 85): 5 版没写, 缺的就是不带词条(红字是任务 84 加的, 那时没升版本, 缺的同样是默认值)
##   6 -> 7  物品栏可选 imprints 收录列表，装备可选 imprint_effect / imprint_trigger 来源 id。
##   7 -> 8  增加可选个人纪录。旧档没有实测时间、评价和连击，不从通关档位推造。
##   8 -> 9  增加可选星盘，旧角色保留原有养成和战绩，全部星点待分配。
##   9 -> 10  stars.jewels 保存收集进度、镶孔和星尘。旧档保留原星路和技能绑定，未获赠珠宝。
##   10 -> 11  stars.jewels.facets 保存普通珠宝的生效词缀、重铸候选和抵扣次数。旧珠宝可免费鉴定，读档不生成词缀。
##   11 -> 12  skills.runes 只保存已学技能的符文选择，旧存档的全部技能保持原样。
##   12 -> 13  每角色的战斗方案，首次保存方案时给引用的装备分配 uid。
## 版本 14 加入可选的装备收藏与追踪目标。
## 版本 15 增加单件装备的可选基础品质，旧档一律用原值，不补掷。
## 版本 16 保存白装孔序、史诗印记数值，封存旧版已经掷出的白蓝与史诗词条。
## 版本 17 角色物品栏可选 words（符文之语发现顺序），不直接保存加成。
## 版本 18 白装封孔时可选 socket_capacity，只记录未使用的末端空孔在内的总孔数。
## 版本 19 物品栏可选 etchings，按顺序保存角色尚未使用的紫装秘纹。
## 版本 20 各类背包按需分页。大于 JSON 安全整数的物品数量存为十进制字符串。
## 版本 21 装备实例可选 favorite，普通物品和未收藏装备省略。
## 版本 22 可选 player.organizer。旧角色无规则，自动收藏及回城入库均关闭。
## 版本 23 可选 player.wishes，独立于背包整理和普通掉落筛选，旧档没有追踪目标。
const VERSION := 23
## 没有上限的数(经验 / SP / 回购的价钱)最多认到多少
const CAP := 2000000000

## 存档的目录 / 人物在第几个角色栏
static var dir := "user://saves"
static var slot := "1"
## 最近一次 read() / sanitize() 里发现的问题
static var errors: PackedStringArray = PackedStringArray()
## 写过几次盘(测试用: 没有改动的时候不写)
static var writes := 0
## 读的时候不 push_warning(问题照样记进 errors): 测试里喂坏存档, 不让日志里出现预期之中的警告
static var quiet := false

static func path() -> String:
	return "%s/character_%s.json" % [dir, slot]

static func exists() -> bool:
	SharedChest.recover()
	return FileAccess.file_exists(path())

## 读一份存档并校验(sanitize)。没有文件 / 读不了 / 整份坏了返回 {}, 后两种记进 errors
static func read() -> Dictionary:
	errors = PackedStringArray()
	if not SharedChest.recover():
		_fail("待恢复的共享仓库交易不可用")
		return {}
	var p := path()
	if not FileAccess.file_exists(p):
		return {}
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		_fail("读不了存档 %s" % p)
		return {}
	# 用 JSON.parse() 而不是 JSON.parse_string(): 解析失败时它不打引擎的 ERROR, 只返回错误码
	var parser := JSON.new()
	if parser.parse(f.get_as_text()) != OK or not (parser.data is Dictionary):
		_fail("存档 %s 不是一个 JSON 对象(坏了): %s" % [p, parser.get_error_message()])
		return {}
	var out := sanitize(parser.data)
	if not quiet:
		for e in errors:
			push_warning("SaveDB: " + e)
	return out

## 选人界面用的摘要: {"name", "class"(职业表的 id), "level", "exp", "next"(升到下一级要多少, 满级 0), "cleared"(通关过的地牢个数), "saved"}。
## 没有存档是 {}。读不了的那几点照样记进 errors(和 read 一样)
static func summary() -> Dictionary:
	var data := read()
	if data.is_empty():
		return {}
	var player: Dictionary = data["player"]
	var cleared := 0
	for id in data["cleared"]:
		if int(data["cleared"][id]) > 0:
			cleared += 1
	return {
		"name": str(player["name"]), "class": str(player["class"]),
		"level": int(player["level"]), "exp": int(player["exp"]), "next": CharacterDB.exp_to_next(int(player["level"])),
		"cleared": cleared, "saved": int(data["saved"]),
	}

## 另一个角色栏的摘要(选人界面一排角色栏各看一眼): 读的时候临时换过去, 读完换回来
static func summary_at(slot_id: String) -> Dictionary:
	var keep := slot
	slot = slot_id
	var out := summary()
	slot = keep
	return out

## 把 data 写成存档(先写临时文件再改名)。返回写没写成
static func write(data: Dictionary) -> bool:
	if not SharedChest.recover():
		return false
	DirAccess.make_dir_recursive_absolute(dir)
	var tmp := path() + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("SaveDB: 写不了存档 %s" % tmp)
		return false
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	var err := DirAccess.rename_absolute(tmp, path())
	if err != OK:
		push_warning("SaveDB: 存档改名失败(%d): %s -> %s" % [err, tmp, path()])
		return false
	writes += 1
	return true

## 删掉存档(连写了一半的临时文件一起)。没有就什么都不做
static func erase() -> void:
	if not SharedChest.recover():
		return
	for p in [path(), path() + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

# ---------------------------------------------------------------- 校验
## 把一份读进来的存档整理成信得过的那一份数据: 只有 version / created / saved / player / cleared 和可选 records / goals 这几个键,
## 其余的结构同文件(见文件头), 里面的数都是 int。版本不认识返回 {}; 别的坏处丢掉 / 夹回来, 记进 errors(先清空上一次的)
static func sanitize(data: Dictionary) -> Dictionary:
	errors = PackedStringArray()
	var version := int(data["version"]) if ItemDB.whole_number(data.get("version"), 1) else 0
	if version < 1 or version > VERSION:
		_fail("存档的版本是 '%s', 这里只认识 1 ~ %d" % [str(data.get("version")), VERSION])
		return {}
	JobDB.ensure_loaded()
	TraitDB.ensure_loaded()
	_upgrade(data, version)
	var out := {
		"version": VERSION,
		"created": _whole(data.get("created"), "建号的时间", 0, CAP, _unix()),
		"saved": _whole(data.get("saved"), "存档的时间", 0, CAP, _unix()),
	}
	var player: Dictionary = _block(data, "player", "存档")
	var level := _whole(player.get("level"), "人物的等级", 1, CharacterDB.max_level(), 1)
	var exp := _whole(player.get("exp"), "经验", 0, CAP, 0)
	if level >= CharacterDB.max_level():
		exp = 0   # 满级: 经验不再有用(和 Player 的规则一样)
	var skills: Dictionary = _block(player, "skills", "人物的技能")
	var ranks_src: Dictionary = _block(skills, "ranks", "技能的等级")
	var ranks := {}
	var spent := 0
	for id in ranks_src:
		var def := SkillDB.skill(str(id))
		if def == null:
			_fail("存档里的技能 '%s' 不认识了, 丢掉" % str(id))
			continue
		var rank := _whole(ranks_src[id], "技能 %s 的等级" % def.id, 1, def.max_rank, 0)
		if rank <= 0:
			continue   # 不是整数: _whole 已经记过一条了
		ranks[def.id] = rank
		spent += SkillBook.sp_spent(def, rank)   # 天生具备的第 1 级没花 SP
	out["player"] = {
		"name": _name(player), "class": _class(player),
		"level": level, "exp": exp,
		"skills": {"sp": _whole(skills.get("sp"), "SP", spent, CAP, spent), "ranks": ranks, "hotbar": _hotbar(skills.get("hotbar")),
			"resets": _whole(skills["resets"], "重置过几次技能", 0, CAP, 0) if skills.has("resets") else 0,
			"locked": _locked(skills.get("locked", []), ranks)},
		"inventory": _inventory(_block(player, "inventory", "人物的物品栏")),
		"quests": _quests(_block(player, "quests", "人物的任务日志")),
		"traits": _traits(_block(player, "traits", "人物的特性")),
	}
	var runes := _runes(_block(skills,"runes","技能符文"),ranks,out.player["class"])
	if not runes.is_empty():
		out.player.skills["runes"] = runes
	var stars := StarBook.sanitize(player.get("stars",{}),level,out.player["class"],errors)
	if not stars.is_empty():
		out.player["stars"] = stars
	if version >= 20 and player.has("loot_filter"):
		var filter := LootFilter.sanitize(player.loot_filter,errors)
		if not filter.is_empty():
			out.player.loot_filter = filter
	if version >= 22 and player.has("organizer"):
		var rules := GearOrganizer.sanitize(player.organizer,errors)
		if not rules.is_empty():
			out.player.organizer = rules
	if version >= 23 and player.has("wishes"):
		var previous := errors.size()
		var wishes := GearSearch.sanitize(player.wishes,out.player["class"],errors)
		if not wishes.is_empty():
			out.player.wishes = wishes
		# 目标受损时解除隐藏，不让原本想追踪的装备消失。
		if errors.size() > previous and out.player.has("loot_filter"):
			out.player.loot_filter.hide = false
	var kits := BattleKits.sanitize(player.get("kits",{}),out.player["class"],errors)
	if not kits.is_empty():
		out.player["kits"] = kits
	var cleared_src: Dictionary = _block(data, "cleared", "通关记录")
	var cleared := {}
	for id in cleared_src:
		var dungeon := WorldDB.dungeon(str(id))
		if dungeon == null:
			_fail("通关记录里的地牢 '%s' 不认识了, 丢掉" % str(id))
			continue
		var rank := _whole(cleared_src[id], "地牢 %s 通关到第几档" % dungeon.id, 0, WorldDB.difficulty_count(), 0)
		if rank > 0:
			cleared[dungeon.id] = rank   # 0(没通关过 / 写坏了)的不留: 和 Game.cleared 一样只记通关过的
	out["cleared"] = cleared
	var entries := PersonalRecords.sanitize(data.get("records",{}),cleared,errors)
	if not entries.is_empty():
		out["records"] = entries
	var goals := GearGoals.sanitize(data.get("goals",{}),out.player["class"],errors)
	if not goals.is_empty():
		out["goals"] = goals
	return out

## 老版本的存档升到现在的格式(就地改 data)。1 版(没有装备的实例数据、物品栏没扩充过)、2 版(没记重置过几次技能)、
## 3 版(没有任务日志)、4 版(没有名字 / 职业 / 特性 / 技能锁)、5 版(没有随机词条)、6 版(未收录刻印，装备使用原生效果)什么都不用补: 那几样不是默认值才写, 缺的就是默认值
## (没强化、满耐久、行数是配置里的初始值、没重置过、没接任务、默认名、第一个基础职业、没学特性、没锁、不带词条)
static func _upgrade(data: Dictionary, from_version: int) -> void:
	if from_version < 23 and data.get("player") is Dictionary:
		data.player.erase("wishes")
	if from_version < 22 and data.get("player") is Dictionary:
		data.player.erase("organizer")
	if from_version < 21 and data.get("player") is Dictionary and data.player.get("inventory") is Dictionary:
		if from_version < 19:
			data.player.inventory.erase("etchings")
		if from_version < 17:
			data.player.inventory.erase("words")
		_upgrade_gear(data.player.inventory, from_version)
	if from_version < 14:
		data.erase("goals")
	if from_version < 13 and data.get("player") is Dictionary:
		data.player.erase("kits")
	if from_version < 12 and data.get("player") is Dictionary and data.player.get("skills") is Dictionary:
		data.player.skills.erase("runes")
	if from_version == 10 and data.get("player") is Dictionary and data.player.get("stars") is Dictionary:
		if data.player.stars.get("jewels") is Dictionary:
			data.player.stars.jewels.erase("facets")
	if from_version == 9 and data.get("player") is Dictionary and data.player.get("stars") is Dictionary:
		data.player.stars.erase("jewels")
	if from_version < 9 and data.get("player") is Dictionary:
		data.player.erase("stars")
	if from_version < 8:
		data.erase("records")
	data["version"] = VERSION

## 旧格式只保留该版本已有的数据。16、17 版已有孔序，不能从额外字段推算出被封的空孔。
static func _upgrade_gear(inv: Dictionary, version: int) -> void:
	var rows: Array = [inv.get("quick")]
	if inv.get("equipped") is Dictionary:
		rows.append(inv.equipped.values())
	for section: String in ["bag", "buyback"]:
		if inv.get(section) is Dictionary:
			rows.append_array(inv[section].values())
	for row: Variant in rows:
		if row is Array:
			for entry: Variant in row:
				if entry is Dictionary:
					entry.erase("favorite")
					if version >= 18:
						continue
					entry.erase("socket_capacity")
					if version >= 16:
						continue
					if version < 15:
						entry.erase("quality")
					for key: String in ["legacy_roll", "sockets", "epic_roll"]:
						entry.erase(key)
					if entry.get("affixes") is Array and not entry.affixes.is_empty():
						var def := ItemDB.item(str(entry.get("id", "")))
						if GearDB.rolls_on_grant(def) and def.rarity in ["common", "uncommon", "epic"]:
							entry.legacy_roll = true

## 人物的名字: 没写(4 版的存档)= 默认名; 写了空白的 / 不是文字的也按默认名算并报出来; 首尾空白去掉、超长的截掉(同创建角色时)
static func _name(player: Dictionary) -> String:
	if not player.has("name"):
		return JobDB.default_name()
	if not (player["name"] is String):
		_fail("存档里人物的名字不是一段文字('%s'), 按默认的 '%s' 算" % [str(player["name"]), JobDB.default_name()])
		return JobDB.default_name()
	var name := JobDB.clean_name(str(player["name"]))
	if name == "":
		_fail("存档里人物的名字是空的, 按默认的 '%s' 算" % JobDB.default_name())
		return JobDB.default_name()
	return name

## 人物的职业: 没写(4 版的存档)= 第一个基础职业; 职业表里没有的也按它算并报出来
static func _class(player: Dictionary) -> String:
	if not player.has("class"):
		return JobDB.default_class()
	if JobDB.has(str(player["class"])):
		return str(player["class"])
	_fail("存档里人物的职业 '%s' 不认识了, 按第一个基础职业 '%s' 算" % [str(player["class"]), JobDB.default_class()])
	return JobDB.default_class()

## 只保留仍符合职业与技能形态的符文。个别选择无效时不影响等级、快捷键和其余符文。
static func _runes(raw: Dictionary, ranks: Dictionary, job: String) -> Dictionary:
	var valid := {}
	for id: Variant in raw:
		var rune: Variant = raw[id]
		if id is String and rune is String and SkillBook.valid_rune(id,rune,job,ranks):
			valid[id] = rune
		else:
			_fail("技能 '%s' 的符文无效，已卸下" % str(id))
	return valid

## 锁了指令的技能(SkillBook.to_save 的 locked): 只收学了(等级 > 0)又配了指令的, 别的丢掉
static func _locked(v, ranks: Dictionary) -> Array:
	var out: Array = []
	for id in _list(v, "锁了指令的技能"):
		if not (id is String) or not (ranks.has(str(id)) and SkillDB.skill(str(id)).has_command()):
			_fail("锁了指令的技能 '%s' 不对了(不认识 / 没学 / 没有指令), 丢掉" % str(id))
		elif not out.has(str(id)):
			out.append(str(id))
	return out

## 特性的那一段(TraitBook.to_save 的格式): 每个特性的等级、一共拿到过多少 QP、重置过几次。不认识的特性丢掉; 等级夹在 0 ~ 最高级
static func _traits(src: Dictionary) -> Dictionary:
	var levels := {}
	var levels_src: Dictionary = _block(src, "levels", "特性")
	for id in levels_src:
		var t := TraitDB.def(str(id))
		if t == null:
			_fail("存档里的特性 '%s' 不认识了, 丢掉" % str(id))
			continue
		var rank := _whole(levels_src[id], "特性 %s 的等级" % t.id, 0, t.max_rank, 0)
		if rank > 0:
			levels[t.id] = rank
	return {
		"levels": levels, "qp": _whole(src.get("qp", 0), "一共拿到过多少 QP", 0, CAP, 0),
		"resets": _whole(src.get("resets", 0), "重置过几次特性", 0, CAP, 0),
	}

## 技能栏: SLOT_COUNT 格, 每一格是一个主动技能的 id 或者 ""。太长的截掉, 太短的补空;
## 不是字符串 / 不认识的 / 被动和强制的 / 放了两格的第二格, 都清成空格
static func _hotbar(v) -> PackedStringArray:
	var src: Array = v if v is Array else []
	if v != null and not (v is Array):
		_fail("技能栏不是一个数组, 当成全空")
	var out := PackedStringArray()
	var seen := {}
	for i in SkillBook.SLOT_COUNT:
		var id := ""
		if i < src.size() and src[i] is String:
			id = str(src[i])
		if i < src.size() and src[i] != null and not (src[i] is String):
			_fail("技能栏第 %d 格不是一个技能 id, 当成空格" % (i + 1))
		var def := SkillDB.skill(id) if id != "" else null
		if id != "" and (def == null or (def.type != SkillDef.Type.ATTACK and def.type != SkillDef.Type.BUFF)):
			_fail("技能栏第 %d 格放不了 '%s'(不是主动技能 / 不认识了), 当成空格" % [i + 1, id])
			id = ""
		elif id != "" and seen.has(id):
			_fail("技能栏第 %d 格的 '%s' 已经放在第 %d 格了, 当成空格" % [i + 1, id, int(seen[id]) + 1])
			id = ""
		elif id != "":
			seen[id] = i
		out.append(id)
	if src.size() > SkillBook.SLOT_COUNT:
		_fail("技能栏有 %d 格, 多出来的丢掉" % src.size())
	return out

## 任务日志的那一段(QuestLog.to_save 的格式): 接着的任务(每个目标接的时候它看的计数是多少 / 追踪没)、完成过几次、
## 每日任务最近一次完成的重置日、终身的计数、达成了的成就。不认识的任务 / 成就丢掉; 计数的键不认识(前缀不是那几种,
## 或者指的怪 / 道具 / 地牢 / 可破坏物 / NPC / 任务的种类不存在)丢掉; 次数负数夹回 0; 一样都记出来
static func _quests(src: Dictionary) -> Dictionary:
	var active := {}
	var active_src: Dictionary = _block(src, "active", "任务日志")
	for id in active_src:
		var q := QuestDB.quest(str(id))
		var e = active_src[id]
		if q == null:
			_fail("任务日志里接着的任务 '%s' 不认识了, 丢掉" % str(id))
		elif not (e is Dictionary):
			_fail("任务日志里接着的任务 '%s' 不是 {\"since\", \"tracked\"} 的对象, 丢掉" % str(id))
		else:
			var raw: Array = _list(e.get("since", []), "任务 %s 接的时候的计数" % q.id)
			var since := PackedInt64Array()
			for i in q.goals.size():
				since.append(_whole(raw[i], "任务 %s 第 %d 个目标接的时候的计数" % [q.id, i + 1], 0, CAP, 0) if i < raw.size() else 0)
			if raw.size() > q.goals.size():
				_fail("任务 %s 接的时候的计数有 %d 个, 这个任务只有 %d 个目标, 多出来的丢掉" % [q.id, raw.size(), q.goals.size()])
			var tracked = e.get("tracked", false)
			if not (tracked is bool):
				_fail("任务日志里任务 '%s' 追踪没不是一个 true / false('%s'), 按没追踪算" % [str(id), str(tracked)])
				tracked = false
			active[q.id] = {"since": since, "tracked": tracked}
	var done := {}
	var done_src: Dictionary = _block(src, "done", "任务日志")
	for id in done_src:
		var q := QuestDB.quest(str(id))
		if q == null:
			_fail("任务日志里完成过的任务 '%s' 不认识了, 丢掉" % str(id))
		else:
			var times := _whole(done_src[id], "任务 %s 完成过几次" % q.id, 0, CAP, 0)
			if times > 0:
				done[q.id] = times
	var day := {}
	var day_src: Dictionary = _block(src, "day", "任务日志")
	for id in day_src:
		var q := QuestDB.quest(str(id))
		if q == null:
			_fail("任务日志里记着日子的任务 '%s' 不认识了, 丢掉" % str(id))
		else:
			day[q.id] = _whole(day_src[id], "任务 %s 最近一次完成的日子" % q.id, 0, CAP, 0)
	var counters := {}
	var count_src: Dictionary = _block(src, "counters", "任务日志")
	for key in count_src:
		if _counter_known(str(key)):
			counters[str(key)] = _whole(count_src[key], "计数 %s" % str(key), 0, CAP, 0)
		else:
			_fail("任务日志里的计数 '%s' 不认识了, 丢掉" % str(key))
	var achieved := []
	for id in _list(src.get("achieved", []), "达成了的成就"):
		var a := AchievementDB.achievement(str(id))
		if a == null:
			_fail("任务日志里的成就 '%s' 不认识了, 丢掉" % str(id))
		elif not achieved.has(a.id):
			achieved.append(a.id)
	return {"active": active, "done": done, "day": day, "counters": counters, "achieved": achieved}

## 终身的计数的键认不认识(见 QuestGoal.key): 前缀是那几种, 带着的话冒号后面那个 id 要在表里
static func _counter_known(key: String) -> bool:
	var i := key.find(":")
	if i < 0:
		return false
	var prefix := key.substr(0, i)
	var id := key.substr(i + 1)
	if prefix == "kill_rank":
		return QuestGoal.RANKS.has(id)
	if id == "":
		return ["kill", "clear", "break", "loot", "quest"].has(prefix)
	match prefix:
		"kill":
			return MonsterDB.has(id)
		"clear":
			return WorldDB.dungeon(id) != null
		"break":
			return BreakableDB.has(id)
		"talk":
			return TownDB.has_npc(id)
		"item":
			return ItemDB.has(id)
		"quest":
			return QuestDef.kind_of(id) >= 0
	return false

## 金币、全部背包页、装备、快捷栏与回购列表。按已有格数分配，不因旧版扩容进度截断。
static func _inventory(src: Dictionary) -> Dictionary:
	var book := {}
	for id in _list(src.get("imprints", []), "刻印收录"):
		if not id is String or BossTrophyDB.source(id).is_empty() or book.has(id):
			_fail("无效或重复的刻印来源 %s" % str(id))
			continue
		book[id] = true
	var out := {"gold": _whole(src.get("gold"), "金币", 0, ShopDB.gold_max(), 0)}
	if not book.is_empty():
		out.imprints = book.keys()
	var words: Array[String] = []
	for id: Variant in _list(src.get("words", []), "符文之语"):
		if not id is String or id not in RuneWords.ids() or id in words:
			_fail("无效或重复的符文之语 " + str(id))
			continue
		words.append(id)
	if not words.is_empty():
		out.words = words
	var etchings := Inventory.parse_etchings(src.get("etchings", []), errors)
	if not etchings.is_empty():
		out.etchings = etchings
	# 每类独立扩页，旧档最后一行的真实物品也原位保留。
	var bag_src: Dictionary = _block(src, "bag", "物品栏")
	var bag := {}
	for tab in ItemDB.tabs():
		var page: String = tab["id"]
		var list := _list(bag_src.get(page, []), "物品栏的 %s 页" % page)
		var row: Array = []
		for i in Inventory.page_cells(list.size()):
			var stack = _stack(list[i] if i < list.size() else null, "物品栏 %s 页第 %d 格" % [page, i + 1], book)
			if stack != null and ItemDB.tab_of(ItemDB.item(str(stack["id"]))) != page:
				_fail("物品栏 %s 页第 %d 格的 '%s' 不属于这一页, 当成空格" % [page, i + 1, str(stack["id"])])
				stack = null
			row.append(stack)
		bag[page] = row
	for id in bag_src:
		if not bag.has(id):
			_fail("物品栏里不认识的页 '%s', 丢掉" % str(id))
	out["bag"] = bag
	# 身上的装备: 部位要存在, 东西要是这个部位的装备
	var worn_src: Dictionary = _block(src, "equipped", "身上的装备")
	var worn := {}
	for slot in worn_src:
		var def := ItemDB.item(str(worn_src[slot].get("id", ""))) if worn_src[slot] is Dictionary else null
		if def == null or def.type != ItemDef.Type.EQUIPMENT or def.slot != str(slot) or not ItemDB.has_slot(str(slot)):
			_fail("'%s' 这个部位上穿的('%s')不对, 丢掉" % [str(slot), str(worn_src[slot])])
			continue
		# 带上装备自己的数据(强化等级 / 耐久)
		var stack = _stack(worn_src[slot], "部位 %s 上穿的" % str(slot), book)
		if stack != null:
			worn[def.slot] = stack
	out["equipped"] = worn
	# 快捷栏: 只收消耗品
	var bar := _list(src.get("quick", []), "快捷栏")
	var quick: Array = []
	for i in Inventory.QUICK_SIZE:
		var stack = _stack(bar[i] if i < bar.size() else null, "快捷栏第 %d 格" % (i + 1), book)
		if stack != null and ItemDB.item(str(stack["id"])).type != ItemDef.Type.CONSUMABLE:
			_fail("快捷栏第 %d 格的 '%s' 不是消耗品, 当成空格" % [i + 1, str(stack["id"])])
			stack = null
		quick.append(stack)
	out["quick"] = quick
	if bar.size() > quick.size():
		_fail("快捷栏有 %d 格, 多出来的丢掉" % bar.size())
	# 回购列表: 一家最多 buyback_max 条, 超了最早卖的挤掉(和卖的时候一样)
	var back_src: Dictionary = _block(src, "buyback", "回购列表")
	var back := {}
	for shop_id in back_src:
		if not ShopDB.has(str(shop_id)):
			_fail("回购列表里的商店 '%s' 不认识了, 丢掉" % str(shop_id))
			continue
		var raw = back_src[shop_id]
		if not (raw is Array):
			_fail("商店 '%s' 的回购列表不是一个列表, 丢掉" % str(shop_id))
			continue
		var list: Array = raw
		var kept: Array = []
		for e in list:
			var def := ItemDB.item(str(e.get("id", ""))) if e is Dictionary else null
			if def == null:
				_fail("回购列表里的道具('%s')不认识了, 丢掉" % [str(e.get("id", "")) if e is Dictionary else str(e)])
				continue
			if not e.has("total"):
				_fail("回购列表里 %s 没写卖得了多少(total), 丢掉" % def.id)
				continue
			var total := _whole(e["total"], "回购列表里 %s 卖得了多少" % def.id, 0, CAP, 0)
			var entry: Dictionary = _stack(e, "回购列表里 %s" % def.id, book)
			entry["total"] = total
			kept.append(entry)
		if list.size() > ShopDB.buyback_max():
			_fail("商店 '%s' 的回购列表有 %d 条, 只留最新的 %d 条" % [str(shop_id), list.size(), ShopDB.buyback_max()])
			kept = kept.slice(0, ShopDB.buyback_max())
		back[str(shop_id)] = kept
	out["buyback"] = back
	if KitGear.clear_duplicates(out):
		_fail("装备标识重复，清除歧义标识并保留装备")
	return out

## 装备可带战斗方案引用的 uid（24 位小写十六进制），回购沿用同一校验。标识写坏只丢标识。
## 物品栏 / 装备 / 快捷栏的一格: null(空格)或者 {"id", "count"}(强化 / 磨损 / 红字不是默认值的装备再多 "plus" / "durability" / "amplify", 和 ItemStack.to_save 一个样)。
## 不认识的道具当成空格; 个数没写 = 1 个, 不是整数按 1 算, 超出 [1, 堆叠上限] 的夹回来;
## 强化等级超出 [0, 这个部位的上限] 的夹回来(不能强化的部位只能是没有), 耐久不是 0 ~ 上限之间的数(写坏了)按满的算;
## 基础品质只收有对应属性的散件上合法的整数，写坏了恢复原值，不将越界数夹成满品质；
## 红字(任务 84, "amplify")不是四维的一种 / 打在不能强化的装备上: 丢掉;
## 随机词条(任务 85, "affixes")不认识的 / 这一件用不上的丢掉, 数值越界的夹回来, 多出来的条数 / 锁丢掉(见 GearDB.fix_affixes), 整理完了还有的才写出来
static func _stack(v, where: String, book: Dictionary = {}) -> Variant:
	if v == null:
		return null
	var id := str(v.get("id", "")) if v is Dictionary else ""
	var def := ItemDB.item(id) if id != "" else null
	if def == null:
		_fail("%s 的道具('%s')不认识了, 当成空格" % [where, str(v)])
		return null
	var count := 1
	if v.has("count"):
		count = ItemStack.decode_count(v["count"])
		if count < 1 or count > def.stack_limit():
			_fail("%s: %s 的个数无效，按 1 算" % [where, def.id])
			count = 1
	var out := {"id": def.id, "count": ItemStack.encode_count(count)}
	if v.has("favorite"):
		if def.type != ItemDef.Type.EQUIPMENT or not v.favorite is bool:
			_fail("%s 的装备收藏标记无效，已忽略" % where)
		elif v.favorite:
			out.favorite = true
	if v.has("quality"):
		if ItemStack.valid_quality(def, v["quality"]):
			out["quality"] = int(v["quality"])
		else:
			_fail("%s 的装备品质无效，恢复基础属性原值" % where)
	if v.has("uid"):
		if def.type == ItemDef.Type.EQUIPMENT and ItemStack.valid_uid(v["uid"]):
			out["uid"] = v["uid"]
		else:
			_fail("%s 的装备标识无效，丢掉标识" % where)
	for key in ["imprint_effect", "imprint_trigger"]:
		if not v.has(key):
			continue
		var source: Variant = v[key]
		if not source is String or not ImprintDB.allowed(book, def.id, source):
			_fail("%s: 刻印来源未收录或部位不符，恢复原有属性" % where)
		elif source != def.id and (key != "imprint_trigger" or not ImprintDB.same_trigger(def.id, source)):
			out[key] = source
	if def.type != ItemDef.Type.EQUIPMENT:
		return out
	# 红字(任务 84): 只能是四维的哪一种、打在能强化的装备上; 写坏了 / 不能强化的部位带着它: 当没有红字
	var amplify := str(v.get("amplify", ""))
	if v.has("amplify"):
		if ItemDB.AMPLIFY_KINDS.has(amplify) and GearDB.can_enhance(def):
			out["amplify"] = amplify
		else:
			_fail("%s: %s 的红字('%s')不是四维的一种, 或者这个部位不能增幅, 当没有红字" % [where, def.id, amplify])
			amplify = ""
	if v.has("plus"):
		# 不能强化的部位(称号)带着强化等级: 当 0; 增幅的装备(打了红字)上限看增幅那张表
		var top := GearDB.max_plus(def.slot, GearDB.Kind.AMPLIFY if amplify != "" else GearDB.Kind.ENHANCE) if GearDB.can_enhance(def) else 0
		var plus := _whole(v["plus"], "%s: %s 的强化等级" % [where, def.id], 0, top, 0)
		if plus > 0:
			out["plus"] = plus
	# 耐久是小数; 满的和写坏了的都不留(ItemStack 读的时候没有它就是满的)
	if def.durability > 0 and v.has("durability"):
		var d = v["durability"]
		if d is bool or not (d is int or d is float) or not is_finite(float(d)) or float(d) < 0.0 or float(d) > float(def.durability):
			_fail("%s: %s 的耐久('%s')不是一个 0 ~ %d 的数, 按满的算" % [where, def.id, str(d), def.durability])
		elif float(d) < float(def.durability):
			out["durability"] = float(d)
	# 随机词条(任务 85): 每一条要是池子里、这一件用得上的词条, 数值在它这个等级的范围里; 坏的丢掉 / 夹回来, 都报出来
	var legacy := v.get("legacy_roll") is bool and bool(v.legacy_roll) and GearDB.rolls_on_grant(def) and def.rarity in ["common", "uncommon", "epic"]
	if v.has("affixes"):
		var lines := GearDB.fix_affixes(def, v["affixes"], where, _fail, legacy)
		if not lines.is_empty():
			out["affixes"] = lines
			if legacy:
				out["legacy_roll"] = true
	if v.has("sockets"):
		if legacy:
			_fail("%s: 旧版词条和镶孔不能并存" % where)
		else:
			var holes := WhiteSockets.fix(def, v.sockets, _fail)
			if not holes.is_empty():
				out.sockets = holes
	if v.has("socket_capacity"):
		if out.has("sockets") and not out.has("affixes") and ItemStack.valid_capacity(out.sockets.size(), v.socket_capacity):
			out.socket_capacity = int(v.socket_capacity)
		else:
			_fail("%s: 封孔容量无效，保留当前孔序" % where)
	if GearDB.signature(def):
		var span := EpicMarks.bounds(def)
		if span.x > 0:
			out.epic_roll = _whole(v.get("epic_roll", span.x), where + " 史诗印记", span.x, span.y, span.x)
		if not legacy:
			# 重建固定顺序。缺行只补下限，不掷随机，也不让伪造的词条替换配套属性。
			var pair: Array[Dictionary] = []
			for row: Dictionary in GearDB.affix_pool_for(def):
				var found := {"id": row.id, "value": GearDB.roll_range(row, def).x, "locked": false}
				for line: Dictionary in out.get("affixes", []):
					if line.id == row.id:
						found = line
				pair.append(found)
			out.affixes = pair
	elif v.has("epic_roll"):
		_fail("%s: 只有史诗散件能携带独有印记" % where)
	return out

## v 要是一个数组(没写 = 空的): 是就返回它; 写错了记一条、返回空的
static func _list(v, where: String) -> Array:
	if v is Array:
		return v
	if v != null:
		_fail("%s 不是一个数组, 当成空的" % where)
	return []

## data[key] 要是一个对象: 是就返回它; 没写 / 写错了返回 {}, 写错了记一条
static func _block(data: Dictionary, key: String, where: String) -> Dictionary:
	var v = data.get(key)
	if v is Dictionary:
		return v
	if data.has(key):
		_fail("%s里的 %s 不是一个对象, 按空的算" % [where, key])
	return {}

## v 要是一个整数(JSON 的数字读进来都是 float, 布尔不算): 不是就用 fallback; 超出 [low, high] 的夹回来。两种都记一条
static func _whole(v, where: String, low: int, high: int, fallback: int) -> int:
	if v is bool or not (v is int or v is float) or not is_finite(float(v)) or float(v) != floorf(float(v)):
		_fail("%s 不是一个整数('%s'), 按 %d 算" % [where, str(v), fallback])
		return fallback
	var n := int(v)
	if n < low:
		_fail("%s(%d)比 %d 小, 夹到 %d" % [where, n, low, low])
		return low
	if n > high:
		_fail("%s(%d)比 %d 大, 夹到 %d" % [where, n, high, high])
		return high
	return n

static func _fail(msg: String) -> void:
	errors.append(msg)

static func _unix() -> int:
	return int(Time.get_unix_time_from_system())
