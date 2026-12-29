class_name GroundLabels
extends Node2D
## 同一场地所有掉落物共用一张名牌层。物品实图照常按纵深排序，文字在脚边避让，不改变落点、判定或拾取次序。
## 先留出实物的位置，再依次给当前可捡、关注装备、稀有装备、普通物品和金币排版。离开视口的不占位置。

const INK := Color("171421")
const SIZE := 16
const GAP := 5.0
const LIMIT := 256.0

var _drops: Array[GroundDrop] = []
var _dirty := false
var _view := Rect2()
var _cards: Array[Dictionary] = []
var _filter: LootFilter
var _job := ""
var _revision := -1

func _viewer() -> Player:
	var p := get_tree().get_first_node_in_group("player") as Player if is_inside_tree() else null
	return p if p != null and p.get_parent() == get_parent() else null

func watch(drop: GroundDrop) -> void:
	_drops.append(drop)
	if drop is GroundItem:
		drop.filtered_out(_viewer())
	drop.tree_exiting.connect(_unwatch.bind(drop), CONNECT_ONE_SHOT)
	set_process(true)
	refresh()

func _unwatch(drop: GroundDrop) -> void:
	_drops.erase(drop)
	refresh()

## 换语言、改键和数量变化都要重新测字宽。
func retranslate() -> void:
	refresh()

func refresh() -> void:
	_dirty = true

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_2d() as CameraRig
	var view := Rect2(Vector2.ZERO, get_viewport_rect().size)
	if camera != null:
		# 名牌位置跟随镜头，不因一次命中震动而上下跳行。
		view = Rect2(camera.global_position - camera.view_half(), camera.view_half() * 2.0)
	var p := _viewer()
	if p != null and (_filter != p.loot_filter or _revision != p.loot_filter.revision or _job != p.class_id):
		_filter = p.loot_filter
		_revision = _filter.revision
		_job = p.class_id
		refresh()
	if _dirty or view != _view:
		layout(view)
	if _drops.is_empty():
		set_process(false)

## 卡片和实物都用世界坐标排版，贴墙时保留横向留白和底部技能栏。镜头缩放只影响留白，不改落点。
func layout(view: Rect2) -> void:
	_view = view
	_dirty = false
	_cards.clear()
	var scale_y := view.size.y / CameraRig.UNIT.y
	var safe := view.grow_individual(-9.0, -10.0, -9.0, -(UiKit.BOTTOM + UiKit.ROW_HEIGHT + 5.0) * scale_y)
	var end := safe.end.floor()
	safe.position = safe.position.ceil()
	safe.end = end
	var shared: Dictionary[Vector2, int] = {}
	var taken: Array[Rect2] = []
	var p := _viewer()
	for drop in _drops:
		if drop.is_queued_for_deletion() or (drop is GroundItem and drop.filtered_out(p)) or not drop.settled:
			continue
		var icon := drop.picture_rect()
		if not view.intersects(icon):
			continue
		taken.append(icon.grow(2.0))
		var card := drop.caption()
		var at := drop.global_position.round()
		shared[at] = shared.get(at, 0) + 1
		card.at = at
		card.drop = drop
		card.icon = icon
		_cards.append(card)
	_cards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.rank > b.rank if a.rank != b.rank else a.drop.get_index() < b.drop.get_index())
	var font := UiKit.font()
	for card in _cards:
		var key: String = card.key
		var badge := maxf(21.0, ceilf(_width(font, key, SIZE - 1)) + 10.0) if key != "" else 0.0
		var name: String = card.name
		var suffix: String = card.suffix
		# 同一落点堆了多件时，为每条名牌补一枚小图，实物仍留在原地。
		var item: GroundDrop = card.drop
		card.thumb = item.image.texture if shared[card.at] > 1 and item.image != null else null
		var extra := 22.0 if card.thumb != null else 0.0
		var room := minf(LIMIT, safe.size.x - badge - extra - 32.0)
		while name.length() > 2 and _width(font, name + suffix, SIZE) > room:
			name = name.left(name.length() - 2) + "…"
		card.text = name + suffix
		card.badge = badge
		var reason: String = card.get("reason","")
		var second := 0.0 if reason.is_empty() else minf(room,_width(font,reason,SIZE-2)+20)
		var w := ceilf(maxf(second,_width(font, card.text, SIZE))) + extra + (badge + 23.0 if badge > 0 else 20.0)
		var size := Vector2(w, 42.0 if second > 0 else (30.0 if card.focus else 24.0))
		var rect := _slot(card.icon, size, safe, taken, card.above)
		if card.focus and not rect.has_area():
			# 极端拥堵时，宁可遮住其它实图也不丢当前拾取提示。
			rect = _slot(card.icon, size, safe, [], card.above)
		if rect.has_area():
			taken.append(rect.grow(2.0))
		card.rect = rect
	queue_redraw()

static func _width(font: Font, text: String, size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

## 优先贴着自己的图标，在上下两侧交错排。怪物扎堆时再试相邻列，实在没空位就让低优先级名牌让位。
static func _slot(icon: Rect2, size: Vector2, safe: Rect2, taken: Array[Rect2], above: bool) -> Rect2:
	for col: int in [0, -1, 1]:
		var x := icon.get_center().x - size.x * 0.5 + float(col) * (size.x + GAP)
		x = clampf(x, safe.position.x, safe.end.x - size.x)
		for row in 4:
			for upper: bool in [above, not above]:
				var dy := GAP + row * (size.y + GAP)
				var y := icon.position.y - size.y - dy if upper else icon.end.y + dy
				var rect := Rect2(Vector2(x, y).round(), size)
				if not safe.encloses(rect):
					continue
				var clear := true
				for other in taken:
					if other.intersects(rect.grow(1.0)):
						clear = false
						break
				if clear:
					return rect
	return Rect2()

func card_for(drop: GroundDrop) -> Dictionary:
	for card in _cards:
		if card.drop == drop:
			return card
	return {}

func _draw() -> void:
	var font := UiKit.font()
	for card in _cards:
		var box: Rect2 = card.rect
		if not box.has_area():
			continue
		box.position -= global_position
		var tint: Color = card.tint
		var marked: bool = card.get("reason","") != ""
		var ink := LootFilter.TRACK_COLOR if card.get("tracked",false) else UiKit.KEY
		var edge := ink if card.focus or marked else tint
		var a := box.position
		var b := box.end
		var rim := PackedVector2Array([a + Vector2(5, 0), Vector2(b.x - 5, a.y), Vector2(b.x, a.y + 5),
			b - Vector2(0, 5), b - Vector2(5, 0), Vector2(a.x + 5, b.y), Vector2(a.x, b.y - 5), a + Vector2(0, 5)])
		draw_colored_polygon(rim, Color(INK, 0.96 if card.focus else 0.82))
		rim.append(rim[0])
		draw_polyline(rim, Color(edge, 0.98 if card.focus else 0.54), 1.5 if card.focus else 1.0, true)
		var x := a.x + 10.0
		if card.badge > 0.0:
			var cap := Rect2(a + Vector2(5, 4), Vector2(card.badge, box.size.y - 8))
			draw_rect(cap, UiKit.KEY)
			_write(font, cap, card.key, SIZE - 1, INK)
			x = cap.end.x + 8.0
		if card.thumb != null:
			var thumb: Texture2D = card.thumb
			var size := GroundDrop.fit_size(thumb.get_size(), 18.0, true)
			draw_texture_rect(thumb, Rect2(Vector2(x + 9, box.get_center().y) - size * 0.5, size), false)
			x += 22.0
		var room := b.x - x - 9.0
		_write(font, Rect2(x,a.y,room,22 if marked else box.size.y), card.text, SIZE, tint.lightened(0.12))
		if marked:
			var dx := maxf(6.0, (room - _width(font,card.reason,SIZE-2) - 16.0)*0.5 + 5.0)
			UiKit.draw_compass(self,Vector2(x+dx,a.y+30),5.5,ink)
			_write(font,Rect2(x+16,a.y+20,room-16,19),card.reason,SIZE-2,ink)

func _write(font: Font, box: Rect2, text: String, size: int, color: Color) -> void:
	var baseline := box.position.y + (box.size.y - font.get_height(size)) * 0.5 + font.get_ascent(size)
	draw_string(font, Vector2(box.position.x, roundf(baseline)), text, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, size, color)
