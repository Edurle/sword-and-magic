class_name UiWindow
extends Node
## 一个界面窗口的位置: 默认摆在哪儿、抓着标题栏拖、松开时贴到最近的屏幕角并记进设置文件、点到的窗口提到最前。
## 各界面建好窗口之后调一次(挂在标题那一行下面): UiWindow.attach(self, _window, 标题那一行, "skills")。
##
## 规则(和 DNF 一样):
##   - 位置就是 Control 自己的锚点 + 偏移, 不另造格式。默认摆法 = 界面建窗口的时候写的那一套(attach 的时候记下来, "回家"就套回去)。
##     哪些窗口: 技能 / 人物属性 / 物品栏 / 商店 / 任务手册 / 结算画面。大地图不挂(它压暗全屏、排在输入链的最前面)
##   - 拖动: 把手(标题那一行)上按下左键、鼠标挪过 DRAG_MIN 像素才算拖; 拖的时候整扇窗口跟着鼠标, 始终留在屏幕里。
##     按下就松开 / 手只抖了两三像素 = 只是点了一下, 什么都不变
##   - 松开时贴到最近的屏幕角: x / y 各按窗口中心在屏幕的哪一半, 锚点取 0 / 1。之后窗口内容变长(商店的货单多了几行),
##     朝着离开那个角的方向长: 贴着下边的往上长、贴着上边的往下长, 不会自己去压底部那一排
##   - 记住: 记在设置文件 save_path 的 [windows] 一段, 一个窗口一项: [锚点 l, t, r, b, 偏移 l, t, r, b]。拖完就写盘;
##     读的时候写坏的(不是 8 个数 / 不是有限的数 / 锚点不是贴角的)当没写, 用默认摆法; 读进来之后窗口内容变了大小也要留在屏幕里
##   - 右键点把手 = 回到默认摆法, 并抹掉记着的那一项
##   - 提到最前: 换的是各个界面 CanvasLayer 的 layer。提上去的那个在 TOP_LAYER(商店界面 3 的上面), 上一个被提的回到自己原来的图层。
##     窗口显示出来的时候(打开 / 结算画面弹出)、鼠标按在窗口上的时候(按之前先提, 这一下就落在它身上)提。
##     同一个图层里叠着的两个窗口, 提的是场景树里排在后面的那个(它画在上面, 这一下本来就落在它身上)。
##     横幅(5)、提示框(10 / 11)、技能的重置确认框(12)、大地图(20)、黑屏过渡(100)都在它上面。Esc 的次序跟着场景树的先后, 和图层无关
##   - 钉在最前面(pin): 有的界面在自己铺满屏幕的那一层里放了必须盖住所有窗口的东西——物品栏界面手里拿着物品时接"点到窗口外面"的背板、
##     它和商店界面的确认框(压暗 + 挡住鼠标)。这种时候界面把自己钉在最前面(它在 TOP_LAYER, 那一层才在所有窗口上面), 钉着的时候别的窗口提不上去

## 设置文件里记窗口位置的那一段(文件和语言选择是同一个)
const SECTION := "windows"
## 设置文件。测试和截图脚本换成它们自己的, 不动玩家真正的设置
static var save_path := "user://settings.cfg"
## 提上去的窗口所在的图层: 物品栏界面(2)、商店界面(3)的上面
const TOP_LAYER := 4
## 鼠标挪过多远才算拖(像素)
const DRAG_MIN := 4.0

## 所有挂上去的窗口(界面释放了之后条目还留在数组里, 取的时候跳过), 挂上去的先后 = 场景树里的先后
static var _all: Array[UiWindow] = []
## 现在提到最前面的那个(关掉了也还是它, 下一个被提上去的才把它换下来)
static var _top: UiWindow = null
## 钉在最前面的那个(见 pin); 没有是 null
static var _pinned: UiWindow = null

## 窗口所在的界面、窗口自己、把手(标题那一行)
var ui: CanvasLayer
var panel: Control
var handle: Control
## 记在设置文件里的名字(一个窗口一个)
var key := ""
## 这个界面的图层本来是多少(没被提上去的时候)
var base_layer := 1
## 回家的摆法: 默认的锚点 / 偏移, 和内容变长时往哪边长
var _home := PackedFloat32Array()
var _home_grow := Vector2i.ZERO
## 玩家有没有把它挪离默认摆法(拖过, 或者开局套了设置文件里记着的摆法)
var _moved_from_home := false
var _dragging := false
var _moved := false
## 按下那一刻鼠标指着窗口上的哪一点(窗口局部坐标; 拖的时候鼠标总指着它)
var _grab := Vector2.ZERO
var _start := Vector2.ZERO

## 挂到一个窗口上。ui = 窗口所在的界面(图层是它的), panel = 窗口, handle = 标题那一行(把鼠标交给它), key = 记在设置文件里的名字。
## 建窗口的代码先把默认摆法写好、把窗口挂进场景树, 再调; 设置文件里记着它的就套上去
static func attach(p_ui: CanvasLayer, p_panel: Control, p_handle: Control, p_key: String) -> UiWindow:
	var w := UiWindow.new()
	w.ui = p_ui
	w.panel = p_panel
	w.handle = p_handle
	w.key = p_key
	w.base_layer = p_ui.layer
	# 默认摆法 = 界面建窗口的时候写的那一套(各界面都用偏移把位置和大小写死, 排版之前之后一个样); 回家套的就是这一份
	w._home = placement_of(p_panel)
	w._home_grow = Vector2i(p_panel.grow_horizontal, p_panel.grow_vertical)
	p_handle.add_child(w)
	_all.append(w)
	return w

## 所有还活着的窗口, 挂上去的先后(= 场景树里的先后)
static func windows() -> Array[UiWindow]:
	var list: Array[UiWindow] = []
	var dead := false
	for w in _all:
		if is_instance_valid(w) and is_instance_valid(w.panel):
			list.append(w)
		else:
			dead = true
	if dead:
		_all.assign(list)   # 跟着场景一起释放了的从登记表里拿掉, 不然越玩越长
	return list

## key 那个窗口; 没有返回 null
static func find(p_key: String) -> UiWindow:
	for w in windows():
		if w.key == p_key:
			return w
	return null

## 不是可拖的窗口、但开着的时候也要 HUD 的面板让位的面板(任务界面和 NPC 说话的那一块, 见 QuestUI._build_talk): 界面建好面板之后挂上来
static var _extra: Array[Control] = []

## 挂上一块这样的面板。以前的场景释放了, 它挂的那一块已经没了: 先清掉(不然越积越多)
static func watch_panel(panel: Control) -> void:
	for i in range(_extra.size() - 1, -1, -1):
		if not is_instance_valid(_extra[i]):
			_extra.remove_at(i)
	_extra.append(panel)

## 开着的窗口在屏幕上占的矩形(HUD 的面板按它让位: 压到哪一行哪一行就先收起来); 挂上来的那几块面板开着的时候也算
static func open_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for w in windows():
		if w.panel.is_visible_in_tree():
			rects.append(w.panel.get_global_rect())
	for c in _extra:
		if is_instance_valid(c) and c.is_visible_in_tree():
			rects.append(c.get_global_rect())
	return rects

## 现在提到最前面的那个窗口(它的界面在 TOP_LAYER); 还没有返回 null
static func top() -> UiWindow:
	return _top if _top != null and is_instance_valid(_top) and is_instance_valid(_top.ui) else null

## 钉在最前面的那个窗口; 没有返回 null
static func pinned() -> UiWindow:
	return _pinned if _pinned != null and is_instance_valid(_pinned) and is_instance_valid(_pinned.ui) else null

## 把 w 钉在最前面(on = true: 它提到最前, 钉着的时候别的窗口提不上去) / 解开(on = false)。
## 给界面自己用: 它铺满屏幕的那一层(背板 / 确认框)要在所有窗口上面的时候钉上, 没有了再解开
static func pin(w: UiWindow, on: bool) -> void:
	if on:
		_pinned = w
		raise(w)
	elif _pinned == w:
		_pinned = null

## 把 w 提到最前面: 它的界面去 TOP_LAYER, 上一个被提的回到自己原来的图层。已经是它、或者有别的窗口钉在最前面, 就什么都不动
static func raise(w: UiWindow) -> void:
	var now := top()
	if w == null or not is_instance_valid(w) or w == now:
		return
	var keep := pinned()
	if keep != null and keep != w:
		return
	if now != null:
		now.ui.layer = now.base_layer
	_top = w
	w.ui.layer = TOP_LAYER

## 鼠标按在界面坐标 pos 上: 最前面(图层最高; 同一层里场景树里排在后面的)的那个开着的窗口收到这一下, 把它提到最前面
static func raise_at(pos: Vector2) -> void:
	var best: UiWindow = null
	for w in windows():
		if not w.panel.is_visible_in_tree() or not w.panel.get_global_rect().has_point(pos):
			continue
		if best == null or w.ui.layer > best.ui.layer or (w.ui.layer == best.ui.layer and w.later_than(best)):
			best = w
	if best != null:
		raise(best)

## 挂得比 other 晚(同一个图层里画在它上面)
func later_than(other: UiWindow) -> bool:
	return _all.find(self) > _all.find(other)

## 一个控件现在的摆法: [锚点 l, t, r, b, 偏移 l, t, r, b]
static func placement_of(c: Control) -> PackedFloat32Array:
	return PackedFloat32Array([c.anchor_left, c.anchor_top, c.anchor_right, c.anchor_bottom, c.offset_left, c.offset_top, c.offset_right, c.offset_bottom])

## 一个摆法在 view 这么大的屏幕上摆出来的矩形: 锚点 * 屏幕 + 偏移
static func rect_of(p: PackedFloat32Array, view: Vector2) -> Rect2:
	var pos := Vector2(p[0], p[1]) * view + Vector2(p[4], p[5])
	var end := Vector2(p[2], p[3]) * view + Vector2(p[6], p[7])
	return Rect2(pos, end - pos)

## 摆法贴的是哪个角: (x, y) 各是 0(左 / 上) / 1(右 / 下)。不是贴角的(比如底部正中的结算画面: 锚点 0.5)返回 (-1, -1)
static func corner_of(p: PackedFloat32Array) -> Vector2i:
	if not (p[0] == p[2] and p[1] == p[3] and (p[0] == 0.0 or p[0] == 1.0) and (p[1] == 0.0 or p[1] == 1.0)):
		return Vector2i(-1, -1)
	return Vector2i(int(p[0]), int(p[1]))

## 把摆法套到控件上。贴着角的(四条边的锚点是 0 / 1)内容变长时朝着离开那个角的方向长, 其余的(居中的)两头长
static func apply_placement(c: Control, p: PackedFloat32Array) -> void:
	c.anchor_left = p[0]
	c.anchor_top = p[1]
	c.anchor_right = p[2]
	c.anchor_bottom = p[3]
	c.offset_left = p[4]
	c.offset_top = p[5]
	c.offset_right = p[6]
	c.offset_bottom = p[7]
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH
	var corner := corner_of(p)
	if corner.x >= 0:
		c.grow_horizontal = Control.GROW_DIRECTION_END if corner.x == 0 else Control.GROW_DIRECTION_BEGIN
		c.grow_vertical = Control.GROW_DIRECTION_END if corner.y == 0 else Control.GROW_DIRECTION_BEGIN

## 设置文件里记着的摆法合不合用: 8 个有限的数(不是布尔), 锚点贴着一个角
static func valid(p: Variant) -> bool:
	if not (p is Array or p is PackedFloat32Array or p is PackedFloat64Array) or (p as Array).size() != 8:
		return false
	for v in p:
		if not ((v is int or v is float) and is_finite(float(v))):
			return false
	return corner_of(PackedFloat32Array(p)).x >= 0

## 设置文件里记着的所有摆法: key -> 摆法。写坏的条目不收
static func saved() -> Dictionary:
	var out := {}
	var cfg := ConfigFile.new()
	if cfg.load(save_path) != OK or not cfg.has_section(SECTION):
		return out
	for k in cfg.get_section_keys(SECTION):
		var p: Variant = cfg.get_value(SECTION, k, null)
		if valid(p):
			out[str(k)] = PackedFloat32Array(p)
	return out

## key 那个窗口记在设置文件里的摆法; 没记(或写坏了)返回空的数组
static func saved_of(p_key: String) -> PackedFloat32Array:
	return saved().get(p_key, PackedFloat32Array())

## 记下 key 这个窗口的摆法
static func store(p_key: String, p: PackedFloat32Array) -> void:
	_edit(p_key, p)

## 抹掉 key 这个窗口的摆法(下次开局用默认的)
static func forget(p_key: String) -> void:
	_edit(p_key, null)

static func _edit(p_key: String, p: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(save_path)
	if p == null:
		if cfg.has_section_key(SECTION, p_key):
			cfg.erase_section_key(SECTION, p_key)
	else:
		cfg.set_value(SECTION, p_key, Array(p))
	Settings.write_config(cfg, save_path)   # 先写临时文件再改名

func _ready() -> void:
	handle.mouse_default_cursor_shape = Control.CURSOR_MOVE
	handle.gui_input.connect(_on_handle_input)
	panel.visibility_changed.connect(_on_visibility_changed)
	panel.resized.connect(_on_resized)
	# 上次拖到哪儿了: 套上去(套完要夹回屏幕里: 记着的摆法可能有一截在外面, 窗口的大小也可能和记的时候不一样)
	var p: PackedFloat32Array = saved().get(key, PackedFloat32Array())
	if not p.is_empty():
		_moved_from_home = true
		apply_placement(panel, p)
		_clamp_deferred()

func _input(event: InputEvent) -> void:
	# 鼠标按在哪个窗口上就把它提到最前面(窗口自己收到这一下之前)。每个窗口都挂着: 第一个提过之后后面的都是空操作
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		raise_at(mb.position)

func _on_visibility_changed() -> void:
	# 打开一个窗口: 它到最前面(结算画面弹出来的时候压在开着的物品栏 / 人物属性窗口上面)
	if panel.visible:
		raise(self)

## 把手上的鼠标: 左键按下开始拖、松开结束; 右键回家
func _on_handle_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_moved = false
				_start = mb.global_position
				# 按这一下事件的坐标算(不用 get_local_mouse_position(): 有显示的时候它读的是真实指针的位置, 不是事件按下的位置)
				_grab = panel.get_global_transform_with_canvas().affine_inverse() * mb.global_position
				handle.mouse_default_cursor_shape = Control.CURSOR_DRAG
			elif _dragging:
				var moved := _moved
				_end_drag()
				if moved:
					set_corner(_nearest_corner(), panel.get_global_rect())
					store(key, placement_of(panel))
			handle.accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			go_home()
			handle.accept_event()
		return
	var mm := event as InputEventMouseMotion
	if mm == null or not _dragging:
		return
	if not _moved:
		if mm.global_position.distance_to(_start) < DRAG_MIN:
			return   # 手还没动: 只是一直按着
		_moved = true
		_moved_from_home = true
	# 按下时鼠标指着窗口上的哪一点, 拖的时候还指着它
	panel.global_position = _kept_in(mm.global_position - _grab)
	handle.accept_event()

func _end_drag() -> void:
	_dragging = false
	if is_instance_valid(handle):
		handle.mouse_default_cursor_shape = Control.CURSOR_MOVE

## 正在拖
func dragging() -> bool:
	return _dragging

## 窗口现在贴的是哪个角(见 corner_of); 回着家、默认摆法不是贴角的(结算画面)时是 (-1, -1)
func corner() -> Vector2i:
	return corner_of(placement_of(panel))

## 回到默认摆法, 并抹掉设置文件里记着的那一项
func go_home() -> void:
	_end_drag()
	apply_placement(panel, _home)
	panel.grow_horizontal = _home_grow.x as Control.GrowDirection
	panel.grow_vertical = _home_grow.y as Control.GrowDirection
	_moved_from_home = false
	forget(key)
	_clamp_deferred()

## 还在默认摆法上(没拖过、也没套过记着的摆法)
func is_home() -> bool:
	return not _moved_from_home

func _on_resized() -> void:
	_clamp_deferred()

## 把窗口改成贴着角 corner 的摆法, 屏幕上的矩形不变(keep = 它现在的矩形)
func set_corner(corner: Vector2i, keep: Rect2) -> void:
	var view := panel.get_viewport_rect().size
	apply_placement(panel, PackedFloat32Array([
		float(corner.x), float(corner.y), float(corner.x), float(corner.y),
		keep.position.x - float(corner.x) * view.x, keep.position.y - float(corner.y) * view.y,
		keep.end.x - float(corner.x) * view.x, keep.end.y - float(corner.y) * view.y,
	]))

## 窗口的中心在哪两个半边, 就贴哪个角
func _nearest_corner() -> Vector2i:
	var view := panel.get_viewport_rect().size
	var c := panel.get_global_rect().get_center()
	return Vector2i(1 if c.x * 2.0 > view.x else 0, 1 if c.y * 2.0 > view.y else 0)

## 窗口的左上角放在 at 时整扇窗口都在屏幕里; 不在就挪到最近的在屏幕里的位置
func _kept_in(at: Vector2) -> Vector2:
	return at.clamp(Vector2.ZERO, (panel.get_viewport_rect().size - panel.size).max(Vector2.ZERO))

func _clamp_deferred() -> void:
	_clamp.call_deferred()

## 窗口得留在屏幕里: 读进来的摆法、内容变长之后跑到外面的那一截挪回来
func _clamp() -> void:
	if not is_instance_valid(panel) or not panel.is_inside_tree():
		return
	var r := panel.get_global_rect()
	var at := _kept_in(r.position)
	if at != r.position:
		panel.global_position = at
