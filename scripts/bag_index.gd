class_name BagIndex
extends RefCounted
## 按实物检索，返回原背包下标。名称、部位与职业词条分开缓存，多个空格分隔的词须全部命中。
## 关注与实物收藏开关可叠加，在命中文本的实物中取交集，不缩小下次检索的候选。
## 只索引用户正在搜索的类别。背包变化时丢弃位置缓存，换人或切语言时连文字缓存一起重建。
var _inventory: Inventory
var _contents := -1
var _names := {}
var _lines := {}
var _tab := ""
var _locale := ""
var _job := ""
var _terms: Array[String] = []
var _hits: Array[int] = []
var _last := ""
var _valid := false
var _filter: LootFilter
var _revision := -1
var _watched := PackedByteArray()

func invalidate() -> void:
	_valid = false
	_watched.clear()
	_terms.clear()
	_hits.clear()
	_last = ""

func _watch(inv: Inventory, tab: String, job: String) -> void:
	if _inventory != inv or _contents != inv.revision:
		_inventory = inv
		_contents = inv.revision
		invalidate()
	_language(job)
	if _tab != tab:
		_tab = tab
		invalidate()

func _language(job: String) -> void:
	if _job != job or _locale != I18n.current():
		_job = job
		_locale = I18n.current()
		_names.clear()
		_lines.clear()
		invalidate()

## 单件入包判定不索引整个背包，依旧使用当前职业和语言的词条描述。
func describe(piece: ItemStack, job: String) -> String:
	_language(job)
	return _text(piece)

func _base(def: ItemDef) -> String:
	if _names.has(def.id):
		return _names[def.id]
	var words := PackedStringArray([def.id,def.display_name,I18n.t(def.display_name),ItemDB.type_name(def)])
	if def.type == ItemDef.Type.EQUIPMENT:
		var colors := {"common":"White gear","uncommon":"Blue gear","rare":"Purple gear"}
		if colors.has(def.rarity):
			words.append(I18n.t(colors[def.rarity]))
		words.append_array([def.rarity,I18n.t(ItemDB.rarity_name(def.rarity)),def.slot,I18n.t(ItemDB.slot_name(def.slot)),"Lv.%d" % def.level])
		words.append_array(CatalogInfo.effects(def))
		if not BaseTraits.rule(def).is_empty():
			words.append(BaseTraits.title(def))
		if GearDB.signature(def):
			words.append(EpicMarks.title(def))
		if not def.technique.is_empty():
			for id: String in def.technique.get("skills",[]):
				var skill := SkillDB.skill(id)
				if skill != null:
					words.append(I18n.t(skill.display_name))
	else:
		words.append(I18n.t(def.desc))
	var result := " ".join(words).to_lower()
	_names[def.id] = result
	return result

func _text(piece: ItemStack) -> String:
	var text := _base(piece.def)
	if piece.def.type != ItemDef.Type.EQUIPMENT:
		return text
	if piece.plus > 0:
		text += " +%d" % piece.plus
	if piece.quality > 0:
		text += " %d%%" % piece.quality
	if not piece.sockets.is_empty():
		var sockets := I18n.f("%d sockets",[piece.sockets.size()]).to_lower()
		text += " "+sockets+" "+sockets.replace(" ","")
		var word := RuneWords.on_piece(piece)
		if not word.is_empty():
			text += " " + RuneWords.title(word).to_lower()
		for id: String in piece.sockets:
			if not id.is_empty():
				text += " " + I18n.t(ItemDB.item(id).display_name).to_lower()
	for affix in piece.affixes:
		var key := "%s/%s/%s" % [piece.def.id,affix.id,affix.value]
		if not _lines.has(key):
			var entry := GearDB.affix_entry(affix.id)
			var title := GearDB.affix_modifier(entry.stat)
			var value := GearDB.affix_caption(affix,piece.def,_job)
			_lines[key] = (" "+affix.id+" "+entry.stat+" "+value+" "+I18n.t(title)).to_lower()
		text += _lines[key]
	return text

func matches(piece: ItemStack, query: String) -> bool:
	var text := _text(piece)
	for word: String in query.to_lower().replace("　"," ").split(" ",false):
		if not text.contains(word):
			return false
	return true

func find(inv: Inventory, tab: String, query: String, job: String, only_valuable := false, filter: LootFilter = null, only_favorite := false) -> Array[int]:
	var found: Array[int] = []
	if inv == null or not inv.bag.has(tab):
		return found
	_watch(inv,tab,job)
	var cells: Array = inv.bag[tab]
	var phrase := query.to_lower().replace("　"," ").strip_edges()
	var words := phrase.split(" ",false)
	if _terms.size() != cells.size():
		invalidate()
		_terms.resize(cells.size())
	# 增量输入在上一轮子集中匹配，删除、换词从全页索引开始。
	if not _valid or phrase != _last:
		var narrower := not _last.is_empty() and phrase.begins_with(_last)
		var hits: Array[int] = []
		for pos in (_hits.size() if narrower else cells.size()):
			var i := _hits[pos] if narrower else pos
			var piece: ItemStack = cells[i]
			if piece == null:
				continue
			if not words.is_empty() and _terms[i].is_empty():
				_terms[i] = _text(piece)
			var matches := true
			for word: String in words:
				if not _terms[i].contains(word):
					matches = false
					break
			if matches:
				hits.append(i)
		_hits = hits
		_last = phrase
		_valid = true
	if not only_valuable and not only_favorite:
		return _hits.duplicate()
	if only_valuable:
		if filter == null:
			return found
		# 0 尚未判定，1 未命中，2 命中。翻页与输入更多关键字时复用旧判定。
		if filter != _filter or filter.revision != _revision:
			_filter = filter
			_revision = filter.revision
			_watched.clear()
		_watched.resize(cells.size())
	for i in _hits:
		if only_favorite and not cells[i].favorite:
			continue
		if only_valuable:
			if _watched[i] == 0:
				_watched[i] = 1 if filter.reason(cells[i],job).is_empty() else 2
			if _watched[i] != 2:
				continue
		found.append(i)
	return found
