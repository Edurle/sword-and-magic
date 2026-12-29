class_name VaultTabs
extends RefCounted
## 物品只在共享仓库里存一份。分类与自建标签正交，按原格号记归属，移动前后都不改角色物品格式。
## 空串表示未分类，* 是所有标签的只读视图。重命名和排序只动标签表，删除时释放归属。
## 标签编号单调递增，删掉旧标签后绝不让整理规则指向同名新标签。
const ALL := "*"
const NONE := ""
const MAX_NAME := 14
const COLORS := [Color("edbe72"),Color("8ad5ff"),Color("afebbb"),Color("ef93a1"),Color("c6a2ff"),Color("f4925c")]
var order: Array[String] = []
var _labels := {}
var _places := {}
var _last_id := 0

func has(key: String) -> bool:
	return key == NONE or _labels.has(key)

func title(key: String) -> String:
	if key == ALL:
		return I18n.t("All tabs")
	if key == NONE:
		return I18n.t("Unfiled")
	return _labels[key].title if _labels.has(key) else ""

func tone(key: String) -> int:
	return _labels[key].tone if _labels.has(key) else 0

func valid_name(label: String, except := "") -> bool:
	if label.is_empty() or label != label.strip_edges() or label.length() > MAX_NAME:
		return false
	for i in label.length():
		var code := label.unicode_at(i)
		if code < 32 or code == 127 or (code >= 0x200b and code <= 0x200f) or (code >= 0x2028 and code <= 0x202e):
			return false
	var folded := label.to_lower()
	if folded in ["all tabs","unfiled","全部标签","未分类"]:
		return false
	for key in order:
		if key != except and title(key).to_lower() == folded:
			return false
	return true

func add(label: String, color_index: int) -> String:
	if _last_id >= ItemStack.MAX_COUNT:
		return NONE
	var n := _last_id+1
	return str(n) if _insert(str(n),label.strip_edges(),color_index) else NONE

func _insert(key: String, label: String, color_index: int) -> bool:
	if has(key) or ItemStack.decode_count(key) <= 0 or color_index < 0 or color_index >= COLORS.size() or not valid_name(label):
		return false
	order.append(key)
	_last_id = maxi(_last_id,ItemStack.decode_count(key))
	_labels[key] = {"title":label,"tone":color_index}
	return true

func edit(key: String, label: String, color_index: int, at: int) -> bool:
	label = label.strip_edges()
	if not _labels.has(key) or at < 0 or at >= order.size() or not valid_name(label,key) or color_index < 0 or color_index >= COLORS.size():
		return false
	order.erase(key)
	order.insert(at,key)
	_labels[key] = {"title":label,"tone":color_index}
	return true

func erase(key: String) -> bool:
	if not _labels.has(key):
		return false
	order.erase(key)
	_labels.erase(key)
	for row: Dictionary in _places.values():
		for index: int in row.keys():
			if row[index] == key:
				row.erase(index)
	return true

func of(ref: Inventory.Ref) -> String:
	return _places.get(ref.tab,{}).get(ref.index,NONE)

func mark(ref: Inventory.Ref, key: String) -> void:
	if not _places.has(ref.tab):
		_places[ref.tab] = {}
	if key == NONE:
		_places[ref.tab].erase(ref.index)
	else:
		_places[ref.tab][ref.index] = key

func select(tab: String, hits: Array[int], key: String) -> Array[int]:
	if key == ALL:
		return hits
	var matches: Array[int] = []
	var row: Dictionary = _places.get(tab,{})
	for i in hits:
		if row.get(i,NONE) == key:
			matches.append(i)
	return matches

func to_save() -> Dictionary:
	var labels: Array = []
	for key in order:
		labels.append({"id":key,"title":title(key),"tone":tone(key)})
	var places := {}
	for tab: String in _places:
		if not _places[tab].is_empty():
			places[tab] = _places[tab]
	return {"labels":labels,"places":places,"last_id":str(_last_id)}

## JSON 中的格号键是十进制字符串。未知标签或指向空格的记录都不可静默覆盖。
func restore(raw: Variant, inventory: Inventory, require_counter := false) -> bool:
	if not raw is Dictionary or not raw.get("labels") is Array or not raw.get("places") is Dictionary:
		return false
	var fresh := VaultTabs.new()
	for line: Variant in raw.labels:
		if not line is Dictionary or not line.get("id") is String or not line.get("title") is String or not ItemDB.whole_number(line.get("tone"),0):
			return false
		if not fresh._insert(line.id,line.title,int(line.tone)):
			return false
	for tab: String in raw.places:
		if not inventory.bag.has(tab) or not raw.places[tab] is Dictionary:
			return false
		for text: String in raw.places[tab]:
			var key: Variant = raw.places[tab][text]
			var i := 0 if text == "0" else ItemStack.decode_count(text)
			if str(i) != text or i >= inventory.cell_count(tab) or inventory.bag[tab][i] == null:
				return false
			if not key is String or not fresh._labels.has(key):
				return false
			fresh.mark(Inventory.Ref.bag(tab,i),key)
	if require_counter or raw.has("last_id"):
		var value: Variant = raw.get("last_id")
		if not value is String or (value != "0" and ItemStack.decode_count(value) < 1):
			return false
		var last := ItemStack.decode_count(value)
		if last < fresh._last_id:
			return false
		fresh._last_id = last
	_last_id = fresh._last_id
	order = fresh.order
	_labels = fresh._labels
	_places = fresh._places
	return true
