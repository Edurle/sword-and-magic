extends CanvasLayer
## 角标和提示中的加级只用于技能判定，升级按钮和资源消耗仍按学习等级。
## 标出已生效的装备效果及魔法石剩余充能时间。
## 技能符文沿用技能书与训练快照，城镇和练习场可调整，战斗中看技能提示。
## 技能的界面: 底部的技能栏、增益图标、技能树窗口(K)、提示框、重置确认框。
## 数据在玩家的 SkillBook 里; 这里只显示它、调用它的方法。人物能力由 Player 自己按被动技能 / 增益刷新。
## 金边绿心菱形标记生效中的装备战技，提示列出来源。单枚纹章预览和实际扣除共用方向。
## 战斗栏用加减号标出本招的凝神或温度变化，单枚施法显示当前会用掉的属性。
## 技能树只画这个职业看得到的技能(SkillDB.skills_for, 和 DNF 一样还没转到的职业的技能看不到): 转职 / 觉醒之后看得到的多了, 树重建(_rebuild_tree)
##
## 操作(和 DNF 一样):
##   K / Esc          开关技能窗口(Esc 一次只关一个: 物品栏开着先关物品栏)
##   Q E F G H C      放技能栏对应格子里的技能(键帽从输入映射里读)
##   点 + / −         学一级 / 退一级
##   拖动             技能树里的技能 -> 技能栏的格子: 放上去(那一格原来有的被换下来)
##                    技能栏的格子 -> 另一格: 互换; 拖出技能栏松开: 拿下来
##   右键技能栏的格子  拿下来
##   右键树里已学的技能 锁 / 解锁它的指令(锁了之后搓招放不出它, 只能用技能栏的键放; 和 DNF 一样, 见 SkillBook.toggle_lock)
##   Reset            全部重置(先确认)
##   拖标题那一行      把窗口拖走(位置记在设置文件里; 右键点标题回默认的地方, 见 UiWindow)
##   滚轮             技能树比窗口里露得出来的那一块大的时候滚它(两个方向都行, 也有滚动条)
## 窗口开着游戏不停: 键盘照常操作人物。
## 文字都过 I18n.t / I18n.f(见 i18n.gd): 写死的文字记着是哪几个控件, 换语言的时候 retranslate() 重写一遍; 提示框里的字重写的时候翻译。

## 增益图标多大
const BUFF_ICON := 26.0
## 技能树窗口: 左边离屏幕边多远; 底边离屏幕底多远(底部那一排的上面再留 12, 见 UiKit.WINDOW_BOTTOM)
const WINDOW_LEFT := 16.0
const WINDOW_BOTTOM := UiKit.WINDOW_BOTTOM
## 技能树的视口(窗口里露得出来的那一块)多大。宽 320 = 窗口里面的宽度: 5 列 x 48 + 4 个 16 的间距(SkillTree.GAP)= 304,
## 给滚动条(8)留出位置还有富余——三个窗口一排正好占满屏幕的宽度, 窗口不能再宽; 高 240 = 4 行(48 x 4 + 16 x 3)。
## 树比它大的部分用滚轮 / 滚动条滚: 窗口的高度就不跟着技能树的行数长, 压不进左上角的说明面板
const TREE_VIEW := Vector2(320.0, 240.0)
## 一条"为什么学不了"的提示显示多久
const STATUS_TIME := 2.5
## 提示框里名字的颜色按类型来, 见 SkillDB.TYPE_COLORS
## 图层: 这个节点的图层在 HUD 上面、ItemUI 下面(物品栏的确认框要能挡住技能栏);
## 提示框和重置确认框各自放在更上面的一层(见 _ready), 要盖在物品栏的窗口上面

## 玩家的技能在它的 SkillBook 里; 设好之后界面跟着它走
var player: Player = null:
	set(value):
		player = value
		if is_node_ready():
			_bind()
var book: SkillBook = null

## 提示框 / 重置确认框各在自己的一层, 都在物品栏界面(图层次序在本节点上面)的上面
var _tt_layer: CanvasLayer
var _confirm_layer: CanvasLayer
var _tooltip: PanelContainer
var _tt_name: Label
var _tt_kind: Label
var _tt_rows: GridContainer
var _tt_desc: Label
var _tt_arts: Label
var _tt_reqs: VBoxContainer
var _tt_hint: Label
var _last_mix := {}
var _last_count := 0
var _last_sigil := AttackDef.Element.NONE
var _hovered: SkillSlot = null
var _mouse := Vector2.ZERO

var _hotbar: PanelContainer
var _bar_views: Array[SkillSlot] = []
## 物品快捷栏: 增益图标摆在它左端的上面(技能栏自己在底部那一排的右边那一块, 见 UiKit.bottom_row)
var _item_bar: Control = null
var _buff_strip: BuffStrip
var _window: PanelContainer
## 树放在这个会滚动的视口里(见 TREE_VIEW)
var _tree_scroll: ScrollContainer
var _tree: SkillTree
## 树是按哪个职业建的(和技能书记的职业不一样了就重建, 见 _rebuild_tree)
var _tree_class := ""
var _job_label: Label
var _sp_label: Label
## 窗口下面的两行操作提示(第一行临时换成"为什么学不了"的提示)
var _hints: Array[Label] = []
var _hint_texts: Array[String] = []
var _status_time := 0.0
## 正在拖的格子(按下还没松开); null = 没在拖
var _drag: SkillSlot = null
## 跟着鼠标走的半透明格子
var _ghost: SkillSlot
## 重置确认框: 铺满屏幕的一层(挡住后面的鼠标)+ 中间的面板
var _confirm: Control
var _time := 0.0
## 写死了文字的控件(换语言的时候重写, 见 retranslate): 窗口标题、重置按钮、确认框里的字
var _title: Label
var _reset: Button
## 在原技能窗口进入星盘，和技能洗点的确认层共用屏幕，改点不消耗 SP / TP / QP。
var game: Game
var _sky: Button
var _kit_button: Button
var _kits: KitPanel
var _rune_button: Button
var _runes: RunePanel
var _atlas: ConstellationUI
var _confirm_title: Label
var _confirm_hint: Label
var _confirm_yes: Button
var _confirm_no: Button

func _ready() -> void:
	_tt_layer = CanvasLayer.new()
	_tt_layer.layer = 11
	add_child(_tt_layer)
	_confirm_layer = CanvasLayer.new()
	_confirm_layer.layer = 12
	add_child(_confirm_layer)
	_build_tooltip()
	_buff_strip = BuffStrip.new()
	_buff_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buff_strip.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_buff_strip)
	_build_hotbar()
	_build_window()
	_ghost = SkillSlot.new()
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.alpha = 0.75
	_ghost.visible = false
	add_child(_ghost)
	_build_confirm()
	if _sky != null:
		_atlas = ConstellationUI.new()
		_confirm_layer.add_child(_atlas)
		_runes = RunePanel.new()
		_confirm_layer.add_child(_runes)
		_kits = KitPanel.new()
		_confirm_layer.add_child(_kits)
	if player != null:
		_bind()

func _bind() -> void:
	book = player.skills
	if player.stars != null and not player.stars.changed.is_connected(_refresh):
		player.stars.changed.connect(_refresh)
	if not book.changed.is_connected(_refresh):
		book.changed.connect(_refresh)
	# 金币变了: 重置按钮灰不灰跟着变(重置要花钱, 见 _sync_reset_button)
	if not player.inventory.changed.is_connected(_refresh):
		player.inventory.changed.connect(_refresh)
	if not player.inventory.gold_changed.is_connected(_on_gold_changed):
		player.inventory.gold_changed.connect(_on_gold_changed)
	_refresh()

func _on_gold_changed(_delta: int) -> void:
	_sync_reset_button()

## 标题旁的重置按钮(上面写着这一次的价钱; 测试 / 截图用)
func reset_button() -> Button:
	return _reset

## 重置确认框里的两个按钮(测试 / 截图用)
func confirm_yes() -> Button:
	return _confirm_yes

func confirm_no() -> Button:
	return _confirm_no

## 重置确认框里的说明(最后一句是这一次花多少; 测试用)
func confirm_hint_text() -> String:
	return _confirm_hint.text

## 把增益图标摆在物品快捷栏左端的上面(和它一样宽)。
## ItemUI 建好之后由 main.gd 调; 快捷栏的大小定了之后再摆一次
func place_buffs_above(item_bar: Control) -> void:
	_item_bar = item_bar
	if not item_bar.resized.is_connected(_place_buffs):
		item_bar.resized.connect(_place_buffs)
	_place_buffs()

func _place_buffs() -> void:
	if _item_bar == null:
		return
	var r := _item_bar.get_global_rect()
	_buff_strip.position = Vector2(r.position.x, r.position.y - BUFF_ICON - 6.0)
	_buff_strip.size = Vector2(r.size.x, BUFF_ICON)

## 物品栏界面判断"鼠标是不是在窗口里面"要用: 技能窗口和技能栏也算里面(手里拿着物品点到它们上面不扔)
func panels() -> Array[Control]:
	return [_window, _hotbar]

func is_open() -> bool:
	return _window.visible

func confirm_open() -> bool:
	return _confirm.visible

## 某个技能在技能树里的格子 / 技能栏第 index 格的格子(测试 / 截图用)
func tree_slot(id: String) -> SkillSlot:
	return _tree.slot(id)

## 技能树里现在画着哪些技能的 id(按配置里的顺序; 测试 / 截图用)
func tree_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for def in _tree.defs:
		out.append(def.id)
	return out

func bar_slot(index: int) -> SkillSlot:
	return _bar_views[index]

# ---------------------------------------------------------------- 输入
func _input(event: InputEvent) -> void:
	# 提示框和影子格子跟着鼠标走: 记下最近一次鼠标事件的位置
	if event is InputEventMouse:
		_mouse = event.position

func _resource_hint(def: SkillDef, rank: int, oldest: AttackDef.Element) -> String:
	if def.spend_sigil:
		var element := player.draw_sigil(def) if oldest != AttackDef.Element.NONE else AttackDef.Element.NONE
		return I18n.t(ItemDB.ELEMENT_NAMES[element - 1]) if element != AttackDef.Element.NONE else "−1"
	var rule := book.rune_rule(def)
	if def.quench and rule.get("id") != "bank":
		return I18n.t("Vent") if player.is_overheated() else ""
	var actual := player.special_cost_for(def,rank)
	if actual != int(def.special.at(rank)):
		return "−%d" % actual if actual else I18n.t("Free shot")
	var burn := SteamRelics.burn(player.stars,def)
	if burn > 0 and player.is_overheated():
		return "−"+I18n.num(burn,2)+"s"
	if rule.get("id") == "vent":
		return "−%d" % (actual+mini(int(rule.amount),maxi(0,floori(player.special)-actual)))
	if rule.get("id") == "primer":
		return "×%d" % player.burst_need(def)
	if rule.get("id") == "bank":
		return "≥%d" % int(rule.amount) if not def.quench or player.is_overheated() else ""
	var gain := def.aim_gain + player.arts.value(def.id, "aim") + WeaponRunes.reward(rule,actual)
	if gain > 0:
		return "+%d" % gain
	if def.discharge:
		return I18n.t("All")
	var gauge := player.special_gauge()
	if gauge == null:
		return ""
	if actual > 0 and (gauge.overheat != null or player.cast_gain(def) == 0):
		return "−%d" % actual
	if gauge.overheat != null:
		return "+%d" % int(player.cast_gain(def))
	return ""

static func _has_rage(hit: Dictionary) -> bool:
	return not hit.get("rage", {}).is_empty()

func _process(delta: float) -> void:
	if book == null:
		return
	_time += delta
	_ghost.position = _mouse - Vector2(ItemSlot.SIZE, ItemSlot.SIZE) * 0.5
	var mix := player.sigil_mix()
	var oldest := player.oldest_sigil()
	if _last_mix != mix or _last_sigil != oldest or _last_count != player.sigil_count():
		_last_count = player.sigil_count()
		_last_sigil = oldest
		_last_mix = mix
		if _tooltip.visible and is_instance_valid(_hovered) and _hovered.skill != null and player.sigil_rules() != null:
			_show_tooltip(_hovered)
	# 技能栏: 冷却(遮罩按这一下冷却的总长算, 冷却缩减算进来的——见 SkillBook.cooldown_total); 没学 / 过热中 / MP 不够(按身上的魔法纹章加过价) / 特殊能力不够 / 强力法术的纹章不够的变暗
	for view in _bar_views:
		if view.skill == null:
			continue
		var state := SkillSlot.Link.NONE
		if player.link_queued(view.skill):
			state = SkillSlot.Link.QUEUED
		elif player.aerial.offer(player, view.skill):
			state = SkillSlot.Link.QUEUED if player.aerial.slot >= 0 and player.aerial.pending == view.skill.id else SkillSlot.Link.AIR
		elif player.can_link(view.skill):
			state = SkillSlot.Link.OPEN if player._link_ready(view.skill) else SkillSlot.Link.HIT
		view.link_state = state
		view.charge_left = player.arts.charge_window(player) if player.arts.finisher.get("skill") == view.skill.id else 0.0
		view.raging = player.is_bloodthirsty() and (view.skill.hits.any(_has_rage) or view.skill.drive.has("extend") or view.skill.drive.has("reserve") or view.rune == "reckoning")
		view.recovering = player.is_weakened() and WeaponRunes.recover(view.skill,book.rune_rule(view.skill))
		var now := maxi(view.rank, 1)
		view.resource_hint = _resource_hint(view.skill, now, oldest)
		if view.skill.weaves.is_empty() or not player.burst_ready(view.skill):
			view.weave_label = ""
		else:
			var form: Dictionary = view.skill.weaves.get(SkillDB.weave_key(mix), {})
			view.weave_label = I18n.t(form.name) if not form.is_empty() else ""
		view.cooldown = book.cooldown_left(view.skill.id)
		view.cooldown_total = book.cooldown_total(view.skill.id)
		view.dimmed = (view.rank <= 0 or not player.class_ready(view.skill) or not player.can_pay(view.skill)
			or player.special < float(player.special_cost_for(view.skill,now)))
	# 技能树里现在能学的格子一闪一闪
	for view in _tree.all_slots():
		if view.look == SkillSlot.Look.READY and view.can_plus:
			view.pulse = _time
	_buff_strip.buffs = player.buffs()
	_buff_strip.statuses = player.statuses()
	_buff_strip.sigils = player.sigils()
	_buff_strip.queue_redraw()
	if _status_time > 0.0:
		_status_time -= delta
		if _status_time <= 0.0:
			_hints[0].text = _hint_texts[0]
			_hints[0].add_theme_color_override("font_color", UiKit.HINT)
	if _tooltip.visible:
		_place_tooltip()

func _unhandled_input(event: InputEvent) -> void:
	if book == null:
		return
	if _confirm.visible:
		# 重置确认框开着: Esc / K 关掉它, 别的键先不管。这一下不再往下传(排在这后面的是 Game: 没人要的 Esc 在它那儿是开系统菜单)
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_skills"):
			cancel_confirm()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_skills") or (event.is_action_pressed("ui_cancel") and _window.visible):
		toggle_window()
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()

## 开 / 关技能窗口。关的时候提示框收掉、拖动作废
func toggle_window() -> void:
	_window.visible = not _window.visible
	_drag = null
	_tooltip.visible = false
	_refresh()

# ---------------------------------------------------------------- 格子上的操作
func _make_slot() -> SkillSlot:
	var view := SkillSlot.new()
	view.clicked.connect(_on_slot_clicked)
	view.released.connect(_on_slot_released)
	view.hover_changed.connect(_on_slot_hover)
	return view

## 按下: 左键开始拖动; 右键在技能栏上 = 把这一格的技能拿下来, 在树里已学、配了指令的技能上 = 锁 / 解锁它的指令
func _on_slot_clicked(view: SkillSlot, mouse_button: MouseButton, _shift: bool) -> void:
	if mouse_button == MOUSE_BUTTON_LEFT:
		_drag = view
	else:
		var index := _bar_views.find(view)
		if index >= 0:
			if view.skill != null:
				book.set_slot(index, "")
		elif _can_lock(view):
			book.toggle_lock(view.skill.id)
	_refresh()

## 技能树里的这个技能现在锁不锁得了指令: 学了、配了指令的才锁(SkillBook.toggle_lock 也只认这两种)
func _can_lock(view: SkillSlot) -> bool:
	return view.skill != null and view.look == SkillSlot.Look.LEARNED and view.skill.has_command()

## 松开: 按下之后拖到别的格子上 = 放到那个格子上(松开永远是按下的那个格子报的, 鼠标被它抓住)
func _on_slot_released(view: SkillSlot, mouse_button: MouseButton) -> void:
	if mouse_button != MOUSE_BUTTON_LEFT or _drag == null:
		return
	_drag = null
	var target := _slot_at(_mouse)
	if target == view:
		# 空格点击直接开技能树。仅限在这格按下并松开，放下拖动技能仍走原分支。
		if view.combat_slot and view.skill == null and not _window.visible:
			toggle_window()
			return
		_refresh()
		return   # 原地松开: 只是点了一下
	var from := _bar_views.find(view)
	if from >= 0:
		# 从技能栏上拖走: 拖到另一格 = 互换, 拖出技能栏 = 拿下来
		var to := _bar_views.find(target)
		if to >= 0:
			book.swap_slots(from, to)
		else:
			book.set_slot(from, "")
	elif _draggable(view) and target != null:
		var to := _bar_views.find(target)
		if to >= 0:
			book.set_slot(to, view.skill.id)
	_refresh()

## 技能树里的这个技能能不能拖到技能栏上: 学了的主动技能(被动和强制放不出来, 拖不动)
func _draggable(view: SkillSlot) -> bool:
	return view.skill != null and (view.skill.type == SkillDef.Type.ATTACK or view.skill.type == SkillDef.Type.BUFF) and book.is_learned(view.skill.id)

## 鼠标下面(pos, 界面坐标)的那个技能格子, 没有返回 null。技能树里滚出视口的格子(半露的不算)不算: 引擎不把鼠标给被裁掉的控件, 这里也不认
func _slot_at(pos: Vector2) -> SkillSlot:
	for view in _tree.all_slots() + _bar_views:
		if view.is_visible_in_tree() and _shown(view) and view.get_global_rect().has_point(pos):
			return view
	return null

## 技能树里的这个格子是不是整个露在视口里(技能栏上的格子不在视口里, 总是算露着)
func _shown(view: SkillSlot) -> bool:
	if not _tree.all_slots().has(view):
		return true
	return _tree_scroll.get_global_rect().encloses(view.get_global_rect())

## 把技能树里的这个技能滚进视口(测试 / 截图用): 它没有整个露出来就滚到刚好整个露出来。没有这个技能 / 视口还没建好什么都不做;
## 滚动要等下一帧排版才看得到
func reveal(id: String) -> void:
	var view: SkillSlot = _tree.slot(id)
	if view == null or _tree_scroll == null:
		return
	var top := view.position.y
	var bottom := top + ItemSlot.SIZE
	var vh := _tree_scroll.size.y
	if vh <= 0.0 or bottom - top > vh:
		return
	if top < float(_tree_scroll.scroll_vertical):
		_tree_scroll.scroll_vertical = int(top)
	elif bottom > float(_tree_scroll.scroll_vertical) + vh:
		_tree_scroll.scroll_vertical = int(ceil(bottom - vh))

func _on_slot_hover(view: SkillSlot, over: bool) -> void:
	if over:
		_show_tooltip(view)
	elif _hovered == view:
		_tooltip.visible = false
		_hovered = null

## 点了 +: 学一级; 学不了就在窗口下面写出原因
func _on_plus(view: SkillSlot) -> void:
	var id: String = view.skill.id
	if not book.learn(id, player.level):
		_flash_status(book.why_not_learn(id, player.level))

## 点了 −: 退一级
func _on_minus(view: SkillSlot) -> void:
	var id: String = view.skill.id
	if not book.forget(id):
		_flash_status(book.why_not_forget(id))

func _flash_status(text: String) -> void:
	_hints[0].text = text
	_hints[0].add_theme_color_override("font_color", UiKit.BAD)
	_status_time = STATUS_TIME

# ---------------------------------------------------------------- 重置
func _confirm_reset() -> void:
	if _reset.disabled:
		return   # 钱不够: 按钮是灰的, 这里再拦一道
	_confirm.visible = true

func cancel_confirm() -> void:
	_confirm.visible = false

func _do_reset() -> void:
	cancel_confirm()
	var why := player.reset_skills()   # 要花钱: 第一次免费, 之后一次比一次贵(见 Player.reset_skills)
	_flash_status(why if why != "" else I18n.t("All skills reset. Your SP is back."))
	_refresh()

## 标题旁的重置按钮和确认框里的说明写着这一次的价钱(见 SkillDB.reset_cost); 钱不够按钮变灰、点不动。
## 技能书变了(重置过一次, 下一次更贵)、金币变了、换语言都走这里
func _sync_reset_button() -> void:
	if _reset == null or book == null or player == null:
		return
	var cost := book.reset_cost()
	_reset.text = I18n.t("Reset") if cost <= 0 else I18n.f("Reset  %s G", [I18n.num(cost)])
	_reset.disabled = cost > player.inventory.gold
	var line := I18n.t("Every skill goes back to Lv.0 and all of it comes back as SP. Skills stay on the skill bar, greyed out, until you learn them again.")
	_confirm_hint.text = line + "\n" + (I18n.t("This time it is free.") if cost <= 0 else I18n.f("This time it costs %s G.", [I18n.num(cost)]))

# ---------------------------------------------------------------- 刷新
## 技能书变了 / 手里的东西变了: 技能栏和技能树的每个格子重画, 连线换色, 剩余 SP 重写
func _refresh() -> void:
	if book == null:
		return
	# 转职 / 觉醒了(技能书记的职业和树建的时候不一样): 树重建, 画新职业看得到的技能
	if _sky != null:
		_sky.visible = not ConstellationDB.skills(player.class_id).is_empty()
		_rune_button.visible = _sky.visible
		_rune_button.text = I18n.t("Runes")
		_runes.sync()
		_kit_button.text = I18n.t("Loadouts")
		_kits.sync()
		_sky.text = I18n.f("Stars  %d",[player.stars.left(player.level)])
	if not Game.dev_mode:
		_hotbar.queue_redraw()
	if _tree_class != book.class_id:
		_rebuild_tree()
	for i in SkillBook.SLOT_COUNT:
		var view := _bar_views[i]
		var id := book.slot_skill(i)
		view.skill = SkillDB.skill(id) if id != "" else null
		view.rank = book.rank(id)
		view.link_state = SkillSlot.Link.NONE
		view.raging = false
		if view.skill == null:
			view.cooldown = 0
			view.weave_label = ""
			view.dimmed = false
	var links: Array = []
	for def in _tree.defs:
		var view := _tree.slot(def.id)
		var rank := book.rank(def.id)
		view.rank = rank
		view.command_locked = book.is_locked(def.id)
		view.show_buttons = true
		if rank > 0:
			view.look = SkillSlot.Look.LEARNED
		elif player.level < def.req_level:
			view.look = SkillSlot.Look.LEVEL
		elif book.requirements_met(def.id):
			view.look = SkillSlot.Look.READY
		else:
			view.look = SkillSlot.Look.LOCKED
		view.can_plus = book.why_not_learn(def.id, player.level) == ""
		view.can_minus = book.why_not_forget(def.id) == ""
		for r in def.requires:
			links.append({"from": str(r["id"]), "to": def.id, "met": book.rank(str(r["id"])) >= int(r["rank"])})
	_tree.set_links(links)
	_sp_label.text = "SP %d" % book.sp_left()
	_sync_reset_button()
	# 拖动: 来源格子变淡, 影子格子跟着鼠标(只能拖技能树里学了的活动技能和技能栏里的格子)
	var dragging := _drag != null and (_drag.skill != null and (_bar_views.has(_drag) or _draggable(_drag)))
	for view in _tree.all_slots() + _bar_views:
		view.gear_rank = book.effective_rank(view.skill.id) - view.rank if view.skill != null else 0
		view.attuned = view.skill != null and player.arts.linked(view.skill.id)
		view.rune = book.rune_for(view.skill.id) if view.skill != null else ""
		view.held = dragging and view == _drag
	_ghost.visible = dragging
	if dragging:
		_ghost.skill = _drag.skill
		_ghost.rank = _drag.rank
		_ghost.gear_rank = _drag.gear_rank
		_ghost.look = SkillSlot.Look.LEARNED
		_ghost.position = _mouse - Vector2(ItemSlot.SIZE, ItemSlot.SIZE) * 0.5
	if _tooltip.visible and _hovered != null:
		_show_tooltip(_hovered)

## 技能树按人物现在的职业重建: 原来的格子都扔了, 换成这个职业看得到的技能(SkillDB.skills_for; 转职 / 觉醒之后多了几个)。
## 停在格子上的提示框 / 拖着一半的格子都是旧格子上的, 一起作废; 树滚回顶上
func _rebuild_tree() -> void:
	_tree_class = book.class_id
	_hovered = null
	_drag = null
	_tooltip.visible = false
	for view in _tree.all_slots():
		_tree.remove_child(view)
		view.queue_free()
	_job_label.text = player.class_title()
	_tree.build(SkillDB.skills_for(_tree_class))
	for view in _tree.all_slots():
		_wire_tree_slot(view)
	_tree_scroll.scroll_vertical = 0

## 树里的一个格子接上点击 / 拖动 / 悬停 / 加减
func _wire_tree_slot(view: SkillSlot) -> void:
	view.clicked.connect(_on_slot_clicked)
	view.released.connect(_on_slot_released)
	view.hover_changed.connect(_on_slot_hover)
	view.plus_clicked.connect(_on_plus)
	view.minus_clicked.connect(_on_minus)

# ---------------------------------------------------------------- 提示框
## 换了语言(I18n 换了语言之后会在场景树里找有这个方法的节点): 重写窗口标题、两行提示、确认框里的字,
## 再刷新一遍(提示框里的字、重置按钮上的价钱重写的时候翻译)。正闪着"为什么学不了"的那一行等它自己换回来
func retranslate() -> void:
	if _title == null:
		return
	if player != null:
		_job_label.text = player.class_title()
	_tree.queue_redraw()
	_title.text = I18n.t("SKILLS")
	_confirm_title.text = I18n.t("Reset all skills?")
	_confirm_yes.text = I18n.t("Reset all")
	_confirm_no.text = I18n.t("Cancel")
	_hint_texts = _default_hints()
	if _status_time <= 0.0:
		_hints[0].text = _hint_texts[0]
	_hints[1].text = _hint_texts[1]
	# 技能栏格子上的键帽从输入映射读: 玩家改了按键(也走这里重写)跟着换
	for i in SkillBook.SLOT_COUNT:
		_bar_views[i].key_label = SkillDB.slot_key(i)
		_bar_views[i].queue_redraw()
	_refresh()

## 这个技能的判定段上有没有自己写着 kind 这一种异常状态(写了的, 属性自带的同一种不再列出来、也不掷)
static func _carries_ailment(def: SkillDef, kind: String) -> bool:
	if kind == "":
		return false
	for hit in def.hits:
		if str((hit.get("ailment", {}) as Dictionary).get("kind", "")) == kind:
			return true
	return false

## 鼠标停在 view 上: 这个技能的说明。空的技能栏格子不显示
func _show_tooltip(view: SkillSlot) -> void:
	_hovered = view
	var def := view.skill
	if def == null:
		_tooltip.visible = false
		return
	var rank := book.rank(def.id)
	var now := maxi(rank, 1)
	var tint := SkillDB.type_color(def)
	_tooltip.add_theme_stylebox_override("panel", UiKit.panel_style(Color(tint, 0.8)))
	_tt_name.text = I18n.t(def.display_name)
	_tt_name.add_theme_color_override("font_color", tint)
	var owner := I18n.t("Shared skills") if def.owner_class == "" else I18n.t(JobDB.def(def.owner_class).display_name)
	_tt_kind.text = "%s · %s · Lv.%s" % [owner, SkillDB.type_name(def), def.rank_text(rank)]
	for child in _tt_rows.get_children():
		_tt_rows.remove_child(child)
		child.queue_free()
	var effective := book.effective_rank(def.id)
	if effective > rank:
		_tt_kind.text = "%s · %s · Lv.%d" % [owner, SkillDB.type_name(def), effective]
		_row(I18n.t("Skill rank"), I18n.f("Learned %d  ·  Gear +%d  →  Lv.%d", [rank, effective - rank, effective]), UiKit.KEY)
	if rank > 0:
		for key: String in ArtAffixes.TRIGGERS:
			var percent := ArtAffixes.power(book.stat_bonuses, key)
			if percent > 0 and ArtAffixes.target(key, player.class_id) == def.id:
				var text := I18n.f("After %s s · %d%% power", [I18n.num(ArtAffixes.delay(), 2), percent]) if key == "art_echo" else I18n.f("%s s CD · %d%% power", [I18n.num(ArtAffixes.cooldown()), percent])
				if key == "art_crit" and PactAffixes.steady(player) > 0:
					_row(ItemDB.stat_name(key), I18n.t("Blocked by Evenhanded"), UiKit.BAD)
					continue
				_row(ItemDB.stat_name(key), text, Color("d6b2ff"))
	var form := SkillDB.weave(def, player.sigil_mix()) if player.burst_ready(def) else {}
	if not form.is_empty():
		_tt_name.text += " · " + I18n.t(form.name)
		_row(I18n.t("Element"), ItemDB.element_names(form.elements), UiKit.TEXT)
	var preview := def.weaves.is_empty() or not form.is_empty()
	if preview:
		for line in SkillDB.value_lines(def, rank, form, effective - rank):
			_row(line["label"], line["text"], UiKit.GOOD)
		if rank > 0 and def.type == SkillDef.Type.ATTACK:
			_pact_rows(def)
			var key := "surge_area"
			if player.stat_bonuses.has(key) and PactAffixes._damaging(def):
				var ready := SurgeArea.active(player,def)
				var cap := floori(player.max_hp*GearDB.surge_rule("hp_pct")/100.0)
				var text := I18n.f("Depth +%d%% after cost",[int(player.stat_bonuses[key])]) if ready else I18n.f("After cost ≤%d HP",[cap])
				_row(ItemDB.stat_name(key),text,SurgeText.TINT if ready else UiKit.HINT)
	if def.type == SkillDef.Type.ATTACK:
		# 百分比是按哪个攻击力算的(魔法技能跟着智力)
		_row(I18n.t("Based on"), I18n.t("Magic attack") if def.magic else I18n.t("Attack power"), UiKit.TEXT)
		# 属性(配置里的 element; 任务 82 起能写几种): 带属性的技能按属强放大(减完防御之后、乘暴击之前, 几种的取差值最高的那一种), 写一行属性的名字
		# (只带一种的时候用属性的颜色, 几种的时候是普通的字色)
		if not def.elements.is_empty():
			_row(I18n.t("Element"), ItemDB.element_names(def.elements), ItemDB.ELEMENT_COLORS[def.elements[0] - 1] if def.elements.size() == 1 else UiKit.TEXT)
			# 属性自带的附加效果(任务 66, character.json 的 combat.element.effects): 灼烧 / 霜冻 / 冰冻 / 眩晕 / 穿透魔法护盾 / 打灼烧中的目标加暴击率;
			# 带几种属性的每一种都列(任务 82)
			for e in def.elements:
				for line in CharacterDB.element_effect_lines(e):
					# 判定段上已经写了同一种异常状态的(比如烈焰斩自带灼烧), 属性自带的同一种不再列——规则上它也不掷(BattleSpace._resolve)
					if _carries_ailment(def, line["kind"]):
						continue
					_row(line["label"], line["text"], UiKit.GOOD if line["tone"] == "good" else UiKit.TEXT)
		# 范围的档位(配置里的 range, 任务 66): 读的时候拿判定段量出来的距离核对过(见 SkillDB._check_ranges)
		if def.range_tier != "" and SkillDB.range_name(def.range_tier) != "":
			_row(I18n.t("Range"), I18n.t(SkillDB.range_name(def.range_tier)), UiKit.TEXT)
		if def.type != SkillDef.Type.PASSIVE:
			# 舍命在原有资源之外扣除生命；血契只替代魔力，两个来源合计展示。
			var cost := player.mp_cost(def)
			var life := player.hp_cost(def)
			if life > 0:
				var label := I18n.t("Blood pact")
				if PactAffixes.life(player.stat_bonuses,def,player.max_hp) > 0:
					label = I18n.t("Blood pact + Lifeburn") if player._paid_in_blood(def.id) else ItemDB.stat_name("pact_life")
				_row(label,"%d HP" % life, UiKit.BAD if player.hp <= life else UiKit.KEY)
			if cost > 0:
				var extra := cost - int(def.mp.at(now))
				_row("MP", "%d" % cost if extra <= 0 else "%d  (+%d)" % [cost, extra], UiKit.TEXT if extra <= 0 else UiKit.BAD)
			# 特殊能力的消耗: 标签写这种特殊能力的名字(跟着语言换)
			if player.special_cost_for(def,now) > 0:
				var gauge := player.special_gauge()
				_row(I18n.t(gauge.name if gauge != null else ""), "%d" % player.special_cost_for(def,now), UiKit.TEXT)
			var gain := def.aim_gain + player.arts.value(def.id, "aim")
			if gain > 0:
				_row(I18n.t("First clean hit"), I18n.f("Aim +%s", [I18n.num(gain)]), UiKit.GOOD)
			var burn := SteamRelics.burn(player.stars,def)
			if burn > 0 and player.is_overheated():
				_row(I18n.t("Overheated"),"−"+I18n.num(burn,2)+"s",UiKit.BAD)
			elif book.rune_for(def.id) == "vent":
				_row(I18n.t("Temperature"),I18n.f("Vent up to %d Heat",[int(book.rune_rule(def).amount)]),UiKit.KEY)
			elif (def.heat >= 0 or player.arts.value(def.id, "heat") != 0 or book.rune_for(def.id) == "kiln") and not def.costs_special():
				_row(I18n.t("Temperature"), "+%s" % I18n.num(player.cast_gain(def)), UiKit.KEY)
			if def.quench:
				_row(I18n.t("Temperature"), I18n.t("Overheat required"), UiKit.KEY)
			# 强力法术(配置里的 burst): 把身上的魔法纹章全消耗掉, 至少要攒够几枚; 带属性的技能放出去得一枚这种属性的纹章(有魔法纹章规则的职业才写)
			if def.bursts_sigils:
				if player.burst_ready(def) and not player.stars.legend("archive").is_empty():
					_row(I18n.t("Sigils"),I18n.f("Oldest %d  ·  %d held",[SigilRelics.keep(player),player.sigil_count()]),UiKit.GOOD)
				elif player.burst_ready(def):
					_row(I18n.t("Sigils"), I18n.f("All sigils  ·  %d held", [player.sigil_count()]), UiKit.GOOD)
				else:
					_row(I18n.t("Sigils"), I18n.n("Needs %d sigil  ·  %d held", "Needs %d sigils  ·  %d held", player.burst_need(def), [player.burst_need(def), player.sigil_count()]), UiKit.BAD)
			elif def.spend_sigil:
				var e := player.draw_sigil(def)
				var label := I18n.t("Newest sigil") if player.arts.value(def.id, "newest") > 0 else I18n.t("Oldest sigil")
				if e == AttackDef.Element.NONE:
					_row(label, I18n.n("Needs %d sigil", "Needs %d sigils", 1, [1]), UiKit.BAD)
				else:
					var count := SigilRelics.draw_count(player,def)
					var color := I18n.t(ItemDB.ELEMENT_NAMES[e - 1])
					var paid := I18n.f("Spend %d · %s",[count,color]) if count > 1 else I18n.f("Spend 1 · %s",[color])
					_row(label,paid,ItemDB.ELEMENT_COLORS[e - 1])
			elif not def.elements.is_empty() and player.sigil_rules() != null:
				# 带几种属性的(任务 82)每种得一枚: 一行里都写出来
				_row(I18n.t("Sigil"), ItemDB.element_names(def.elements), ItemDB.ELEMENT_COLORS[def.elements[0] - 1] if def.elements.size() == 1 else UiKit.TEXT)
	# 冷却: 攻击 / 增益技能都写(任务 67 之前只有攻击技能写——增益的冷却在技能栏上看得到, 提示框里没有)。写身上的冷却缩减 / 冷却恢复速度算出来的实际冷却
	# (见 Player.cooldown_time); 和技能表里的不一样时括号里写原来的, 短了绿字、长了红字
	if def.cooldown > 0.0:
		var actual := player.cooldown_time(def)
		if is_equal_approx(actual, def.cooldown):
			_row(I18n.t("Cooldown"), I18n.f("%.0f s", [def.cooldown]), UiKit.TEXT)
		else:
			_row(I18n.t("Cooldown"), I18n.f("%.1f s  (%.0f s)", [actual, def.cooldown]), UiKit.GOOD if actual < def.cooldown else UiKit.BAD)
	# 重置冷却的技能(配置里的 reset): 放成了别的技能的冷却全没了
	if def.resets_cooldowns:
		_row(I18n.t("Cooldown Reset"), I18n.t("All other skills"), UiKit.TEXT)
	# 读条(配置里的 cast_time, 任务 70): 写身上的速度算出来的实际读条(见 Player.cast_time); 和技能表里的不一样时括号里写原来的, 短了绿字、长了红字
	var cast := player.cast_time(def)
	if cast > 0.0:
		if is_equal_approx(cast, def.cast_time):
			_row(I18n.t("Cast Time"), I18n.f("%.1f s", [def.cast_time]), UiKit.TEXT)
		else:
			_row(I18n.t("Cast Time"), I18n.f("%.1f s  (%.1f s)", [cast, def.cast_time]), UiKit.GOOD if cast < def.cast_time else UiKit.BAD)
	# 动作跟攻速还是施放速度(配置里的 speed): 主动技能都有施放动作
	if def.type == SkillDef.Type.ATTACK or def.type == SkillDef.Type.BUFF:
		_row(I18n.t("Speed"), I18n.t("Casting Speed") if def.speed == SkillDef.SPEED_CAST else I18n.t("Attack Speed"), UiKit.TEXT)
	# 空中技能(配置里的 air): 配了的写一行, 说得清是悬在空中 / 很快落地, 还是只能在空中放。地面上的技能不写
	for line in SkillDB.air_line(def):
		_row(line["label"], line["text"], UiKit.TEXT)
	# 击倒: 这个技能的判定把目标挑飞(落地之后倒地)还是直接放倒(见 AttackDef.down_time)
	var knock := SkillDB.knockdown_text(def, form) if preview else ""
	if knock != "":
		_row(I18n.t("Knockdown"), knock, UiKit.TEXT)
	# 每招可有多段。按实际有削韧或变招配置的段展示。
	for i in def.hits.size():
		var hit: Dictionary = def.hits[i]
		var bonus := player.arts.value(def.id, "poise") if i == def.hits.size() - 1 else 0
		var poise := int(hit.get("poise", 0)) + bonus
		if poise > 0:
			_row(I18n.t("Poise damage"), I18n.num(poise), UiKit.KEY)
		if _has_rage(hit):
			var hook: bool = hit.rage.get("hook", hit.get("hook", false))
			var count := I18n.num(hit.rage.poise + bonus)
			var detail := I18n.f("Wide pull · %s poise", [count]) if hook else I18n.f("Wide strike · %s poise", [count])
			_row(I18n.t("Bloodthirst"), detail, UiKit.KEY)
	# 回报只在对应阶段起手并命中才发，图标以外给出准确的条件和时间。
	var drive := WeaponRunes.drive(player,def,book.rune_rule(def))
	if drive.has("will"):
		_row(I18n.t("Normal hit"), I18n.f("Will +%s", [I18n.num(drive.will)]), UiKit.KEY)
	if drive.has("extend"):
		_row(I18n.t("Last hit"), I18n.f("Bloodthirst +%s s", [_drive_number(drive.extend)]), UiKit.KEY)
	if drive.has("reserve"):
		_row(I18n.t("Enraged hit"), I18n.f("Next weakness -%s s", [_drive_number(drive.reserve)]), UiKit.KEY)
	if drive.has("recover"):
		_row(I18n.t("Weakened"), I18n.f("Full speed · hit to recover %s s", [_drive_number(drive.recover)]), Color("87caff"))
	# 霸体(配置里的 armor): 攻击技能是施放的期间, 增益是生效的期间
	if def.super_armor:
		_row(I18n.t("Super Armor"), I18n.t("while casting") if def.type == SkillDef.Type.ATTACK else I18n.t("while it lasts"), UiKit.TEXT)
		if player != null:
			var reward := player.counter_for(def)
			if reward != null:
				_row(I18n.t("Counter"), I18n.f("Will +%s", [I18n.num(reward.will)]), UiKit.KEY)
				_row(I18n.t("During"), I18n.f("Bloodthirst +%s s / Weakness -%s s", [I18n.num(reward.extend), I18n.num(reward.recover)]), UiKit.KEY)
	# 指令(搓招): 照着按就放这个技能, 不用放上技能栏。攻击技能 / 增益都可能有(任务 66: 魔法护盾是增益, 搓 ↓ ↑ + 技能键2)
	if def.has_command():
		_row(I18n.t("Command"), SkillDB.command_text(def), UiKit.KEY)
		# 指令锁着(树里右键锁的): 搓招放不出它, 只能用技能栏的键放
		if book.is_locked(def.id):
			_row(I18n.t("Command"), I18n.t("Locked  ·  right-click the skill to unlock"), UiKit.BAD)
	# 强制(取消普攻): 强制技能写着它强制的是谁; 被强制的技能写着强制学了没有
	if def.type == SkillDef.Type.FORCE:
		var target := SkillDB.skill(def.force_skill)
		if target != null:
			_row(I18n.t("Cancels into"), I18n.t(target.display_name), UiKit.TEXT)
	else:
		var force := SkillDB.force_of(def.id)
		if force != null:
			var learned := book.is_learned(force.id)
			_row(I18n.t("Force Cancel"), I18n.t("Learned") if learned else I18n.t("Not learned"), UiKit.GOOD if learned else UiKit.HINT)
		elif def.free_cancel or (player != null and player.can_chain_starter(def)):
			# 不用学强制就能取消普攻(配置里的 cancel, 任务 66: 收招用的指令)
			var cancel := I18n.t("cancels basic attacks without the Force skill")
			# 只有战士能直接跳劈。其他职业在空中普攻或出招后才显示下砸衔接。
			if player != null and player.follows_plunge(def) and player.aerial.can_dive(player):
				cancel = I18n.t("After basics or a jump slam")
			_row(I18n.t("Force Cancel"), cancel, UiKit.GOOD)
	_tt_rows.visible = _tt_rows.get_child_count() > 0
	if rank >= def.max_rank:
		_row("SP", "MAX", UiKit.KEY)
	else:
		_row("SP", I18n.f("%d for the next rank", [def.sp_cost(rank + 1)]), UiKit.TEXT)
	for id in def.links:
		var slot := book.slot_of(id)
		var key := "[" + SkillDB.slot_key(slot) + "] " if slot >= 0 else ""
		_row(I18n.t("Chain into"), key + I18n.t(SkillDB.skill(id).display_name), UiKit.KEY if slot >= 0 else UiKit.HINT)
	# 保留连招线索，但不再提示首敌停弹、旧纹章优先或原始升温值。
	var alternate := player.arts.value(def.id, "pierce") > 0 or player.arts.value(def.id, "newest") > 0 or player.arts.value(def.id, "heat") != 0
	var summary := def.attuned_desc if alternate and not def.attuned_desc.is_empty() else def.desc
	var variant := player.arts.variant(def.id)
	_tt_desc.text = I18n.t(form.get("desc", variant.get("attuned_desc", summary)))
	if def.spend_sigil and not player.stars.legend("prismink").is_empty():
		_tt_desc.text = I18n.t("Use all sigils of the selected color. Keep other colors.")
	elif def.bursts_sigils and not player.stars.legend("archive").is_empty() and form.is_empty():
		_tt_desc.text = I18n.f("Burst with the oldest %d sigils. Keep the rest.",[player.burst_need()])
	elif def.discharge and not player.stars.legend("backfire").is_empty():
		_tt_desc.text = I18n.t("Spend all heat to fire and immediately enter Overheat.")
	if variant.get("pattern") == "return":
		_tt_desc.text += " " + I18n.t("Each pass deals 72% of base damage.")
	if not def.links.is_empty():
		_tt_desc.text += " " + I18n.t("Chain when the slot glows.")
	var effects := player.arts.notes(def.id)
	var relic := RelicText.skill(player,def,player.stars)
	if relic != "":
		effects.append(relic)
	var drift := player.stars.rule("drift")
	if not drift.is_empty() and def.id in drift.skills:
		effects.append(I18n.f("Moving circle  ·  Follows you at %d%% power",[int(drift.percent)]))
	var rune := book.rune_for(def.id)
	if not rune.is_empty():
		var lines := RuneText.lines(rune)
		if player.stars.form_for(def.id).is_empty():
			lines.append(RuneText.sample(player,def,rune).power)
		_row(I18n.t("Rune")+" · "+RuneDB.title(rune),"\n".join(lines),RuneDB.tone(rune))
	var star_form := player.stars.form_for(def.id)
	if star_form != "":
		var line := I18n.t(ConstellationDB.stars[star_form].name)+"  ·  "+StarText.preview(player,def,star_form,player.stars.mods(player.stat_bonuses))
		var legend := StarText.legend(player,def,player.stars)
		var bond := player.stars.bond()
		if not bond.is_empty():
			line += "\n"+BondText.summary(bond)
		if legend != "":
			line += "\n"+legend
		effects.append(line)
	if player.arts.finisher.get("skill") == def.id:
		effects.append(I18n.t(GearArts.STONE_HINT))
	if not variant.is_empty():
		effects.append(I18n.t(GearArts.ALTER_HINT))
	_tt_arts.text = "\n".join(effects)
	_tt_arts.visible = not effects.is_empty()
	_tt_desc.visible = _tt_desc.text != ""
	for child in _tt_reqs.get_children():
		_tt_reqs.remove_child(child)
		child.queue_free()
	for r in def.requires:
		var other := SkillDB.skill(str(r["id"]))
		var met := book.rank(other.id) >= int(r["rank"])
		UiKit.label(I18n.f("Requires %s Lv.%d", [I18n.t(other.display_name), int(r["rank"])]), UiKit.HINT if met else UiKit.BAD, 13, _tt_reqs)
	if player.level < def.req_level:
		UiKit.label(I18n.f("Requires character Lv.%d", [def.req_level]), UiKit.BAD, 13, _tt_reqs)
	_tt_reqs.visible = _tt_reqs.get_child_count() > 0
	_tt_hint.text = _hint_for(view)
	_tooltip.visible = true
	_tooltip.reset_size()
	_place_tooltip()

## 这一格怎么操作(已翻译)
func _hint_for(view: SkillSlot) -> String:
	if _bar_views.has(view):
		var index := _bar_views.find(view)
		if view.rank <= 0:
			return I18n.t("Not learned  ·  drag out of the bar to take it off")
		return I18n.f("Press %s to cast  ·  right-click or drag out: take it off", [SkillDB.slot_key(index)])
	if view.skill.type == SkillDef.Type.PASSIVE:
		return I18n.t("Passive: works as soon as you learn it")
	if view.skill.type == SkillDef.Type.FORCE:
		return I18n.t("Force: works as soon as you learn it")
	if view.look == SkillSlot.Look.LEARNED:
		if _can_lock(view):
			return I18n.t("Drag onto the skill bar to use it  ·  right-click to lock / unlock its command")
		return I18n.t("Drag onto the skill bar to use it")
	return ""

static func _drive_number(amount: float) -> String:
	return I18n.num(amount, 0 if is_equal_approx(amount, roundf(amount)) else 1)

## 技能树保留基础等级的成长值，另列改型后的施放倍率。三路并非单体三次命中。
func _pact_rows(def: SkillDef) -> void:
	var stats := player.stat_bonuses
	var bonus := PactAffixes.skill_bonus(stats,def)
	if bonus > 0:
		var names := PackedStringArray()
		if PactAffixes.slow(stats,def) > 0:
			names.append(ItemDB.stat_name("pact_slow"))
		if PactAffixes.life(stats,def,player.max_hp) > 0:
			names.append(ItemDB.stat_name("pact_life"))
		_row(" + ".join(names), "+%d%%" % bonus, PactText.TINT)
	if bonus > 0 or stats.has("pact_split") or WordMotion.equipped(stats):
		var form := player.stars.form_for(def.id)
		var plan := StarText.project(player,def,form,player.stars.mods(stats))
		if plan.split:
			var key := "pact_split"
			_row(ItemDB.stat_name(key), PactText.effect(key, I18n.num(stats[key])), PactText.TINT)
		for id: String in plan.words:
			_row(RuneWords.title(id), _word_effect(id,plan.words[id],form), UiKit.KEY if plan.words[id] else UiKit.HINT)
		var changed: bool = plan.split or bonus > 0
		for id: String in ["cleave","crush","fork","anvil","raptor","ballista"]:
			if plan.words.get(id,false):
				changed = true
				break
		if changed:
			_row(I18n.t("Cast power"), StarText.hits(plan.motion), UiKit.KEY)
	if PactAffixes.steady(player) > 0:
		for hit: Dictionary in def.hits:
			if hit.kind in [AttackDef.Kind.MELEE,AttackDef.Kind.SHOT]:
				var key := "pact_steady"
				_row(ItemDB.stat_name(key), PactText.effect(key, I18n.num(stats[key])), PactText.TINT)
				break

## 展示实际生效的词条。已有同类效果或分支冲突时，明确提示这个技能不再叠加。
func _word_effect(id: String, active: bool, form: String) -> String:
	var power := RuneWords.power(player.stat_bonuses,id)
	match id:
		"anvil":
			if active:
				return I18n.f("Last launch %d  ·  Power −%d%%",[power,RuneWords.param(id,"loss")])
			return I18n.t("Eclipse seal keeps root  ·  No launch") if form == "bind" else I18n.t("Existing launch or control  ·  No effect")
		"raptor":
			return I18n.f("Pierce both ways  ·  %d%% per pass",[power]) if active else I18n.t("Already returning  ·  No effect")
		"undertow":
			return I18n.f("Interval and duration −%d%%",[power]) if active else I18n.t("Single impact  ·  No effect")
		"ballista":
			return I18n.f("One lane  ·  Power +%d%%",[power]) if active else I18n.t("Single lane  ·  No effect")
		"cleave":
			return I18n.f("Reach +%d%%  ·  Power −%d%%",[power,RuneWords.param(id,"loss")])
		"pierce":
			return I18n.f("Pierce +%d targets",[power]) if active else I18n.t("Already pierces all  ·  No effect")
		"fork":
			return I18n.f("Three lanes at %d%%",[power]) if active else I18n.t("Already fanned  ·  No effect")
		"ripple":
			return I18n.f("Extra pulses +%d",[power])
		"vortex":
			return I18n.f("Radius +%d%%  ·  Pull +%d",[power,RuneWords.param(id,"pull")])
		"crush":
			var line := I18n.f("Last hit +%d%%  ·  Push −%d%%",[power,RuneWords.param(id,"loss")])
			if player.axe_rules() != null:
				line += "\n"+I18n.f("Poise +%d",[RuneWords.param(id,"poise")])
			return line
	return ""

func _row(label: String, text: String, color: Color) -> void:
	UiKit.label(label, UiKit.HINT, 13, _tt_rows)
	UiKit.label(text, color, 13, _tt_rows)

## 把提示框收起来: 系统菜单打开的时候调(鼠标停在技能栏的格子上时它开着, 会留在压暗层的上面)。
## 鼠标再动的时候该出来的照旧出来
func hide_tooltip() -> void:
	_tooltip.visible = false

## 提示框跟着鼠标, 贴边时翻到另一侧、不去压窗口带的最下面(见 UiKit.place_tooltip)
func _place_tooltip() -> void:
	if _tt_arts.visible:
		if _tooltip.size.y > _tooltip.get_combined_minimum_size().y + 1.0:
			_tooltip.reset_size()
		var room := get_viewport().get_visible_rect().size - Vector2(10, UiKit.WINDOW_BOTTOM + 12)
		_tooltip.scale = Vector2.ONE * minf(1.0, room.y / maxf(1.0, _tooltip.size.y))
	else:
		_tooltip.scale = Vector2.ONE
	UiKit.place_tooltip(_tooltip, _mouse)

# ---------------------------------------------------------------- 构建
## 整排空着时提示技能树的实际按键。装入第一招或打开技能树就让出画面。
func _draw_skill_trim() -> void:
	BattleTrim.flourish(_hotbar)
	if book == null or _window.visible or book.hotbar.count("") != SkillBook.SLOT_COUNT:
		return
	var hint := SkillDB.action_key("toggle_skills") + "  ·  " + I18n.t("SKILLS")
	var width := clampf(UiKit.font().get_string_size(hint, HORIZONTAL_ALIGNMENT_CENTER, -1, 13).x + 34, 88, 200)
	var r := Rect2(roundf((_hotbar.size.x - width) * 0.5), -26, width, 21)
	var shape := BattleTrim.bevel(r, 8)
	_hotbar.draw_colored_polygon(shape, Color(BattleTrim.INK, 0.92))
	BattleTrim.line(_hotbar, shape, BattleTrim.GOLD, 1.3)
	BattleTrim.text(_hotbar, r, hint, 13, BattleTrim.BRIGHT)

## 技能栏: 游玩时在正下方，开发布局保留底部三栏。
func _build_hotbar() -> void:
	_hotbar = PanelContainer.new()
	if Game.dev_mode:
		_hotbar.add_theme_stylebox_override("panel", UiKit.panel_style())
		UiKit.place_in_row(_hotbar, UiKit.bottom_row()["skills"])
	else:
		_hotbar.add_theme_stylebox_override("panel", BattleTrim.empty_panel())
		var width := SkillBook.SLOT_COUNT * (BattleTrim.SKILL + BattleTrim.SKILL_GAP) - BattleTrim.SKILL_GAP
		UiKit.place_in_row(_hotbar, Rect2(-width * 0.5, 0, width, 0))
		_hotbar.draw.connect(_draw_skill_trim)
	add_child(_hotbar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(UiKit.SLOT_GAP) if Game.dev_mode else BattleTrim.SKILL_GAP)
	_hotbar.add_child(row)
	for i in SkillBook.SLOT_COUNT:
		var view := _make_slot()
		if not Game.dev_mode:
			view.combat_slot = true
			view.custom_minimum_size = Vector2.ONE * BattleTrim.SKILL
		view.key_label = SkillDB.slot_key(i)
		row.add_child(view)
		_bar_views.append(view)

## 技能树窗口: 屏幕左侧中部, 左上角说明面板的下面、底部那一排的上面(右对齐到底边, 往上长)。
## 位置能拖(标题那一行是把子), 记在设置文件里, 见 UiWindow
func _open_kits() -> void:
	if not BattleKits.allowed(game):
		_flash_status(I18n.t("Manage loadouts in town or practice."))
		return
	hide_tooltip()
	_drag = null
	_kits.open(game)

func _open_runes() -> void:
	if game == null or game.place is Dungeon:
		_flash_status(I18n.t("Adjust runes in town or practice."))
		return
	hide_tooltip()
	_drag = null
	_runes.open(game)

func _open_atlas() -> void:
	if game == null or game.place is Dungeon:
		_flash_status(I18n.t("Change stars in town or in the training hall."))
		return
	hide_tooltip()
	_drag = null
	_atlas.open(game)

func _build_window() -> void:
	_window = PanelContainer.new()
	_window.add_theme_stylebox_override("panel", UiKit.panel_style())
	_window.anchor_left = 0.0
	_window.anchor_right = 0.0
	_window.anchor_top = 1.0
	_window.anchor_bottom = 1.0
	_window.offset_left = WINDOW_LEFT
	_window.offset_bottom = -WINDOW_BOTTOM
	_window.grow_horizontal = Control.GROW_DIRECTION_END
	_window.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_window.visible = false
	add_child(_window)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_window.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	# 标题这一行是把整个窗口拖走的把手, 自己接鼠标; 里面的文字(Label 默认)和弹簧不接鼠标, 按下才到得了这一行。重置按钮照常
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_child(head)
	_title = UiKit.label(I18n.t("SKILLS"), UiKit.KEY, 18, head)
	_job_label = UiKit.label("", UiKit.HINT, 13, head)
	var spring := Control.new()
	spring.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(spring)
	if not Game.dev_mode:
		head.add_theme_constant_override("separation",5)
		_kit_button = UiKit.button("")
		WardrobeTrim.button(_kit_button)
		_kit_button.add_theme_font_size_override("font_size",13)
		_kit_button.add_theme_color_override("font_color",UiKit.KEY)
		_kit_button.pressed.connect(_open_kits)
		head.add_child(_kit_button)
		_rune_button = UiKit.button("")
		WardrobeTrim.button(_rune_button)
		_rune_button.add_theme_font_size_override("font_size",13)
		_rune_button.add_theme_color_override("font_color",UiKit.KEY)
		_rune_button.pressed.connect(_open_runes)
		head.add_child(_rune_button)
		_sky = UiKit.button("")
		_sky.add_theme_font_size_override("font_size",13)
		WardrobeTrim.button(_sky)
		_sky.add_theme_color_override("font_color",QuestChart.SEA)
		_sky.pressed.connect(_open_atlas)
		head.add_child(_sky)
	_sp_label = UiKit.label("SP 0", UiKit.TEXT, 16, head)
	_reset = UiKit.button(I18n.t("Reset"))
	_reset.pressed.connect(_confirm_reset)
	head.add_child(_reset)
	# 树放在一个会滚动的视口里: 比它大的部分用滚轮 / 滚动条滚
	_tree_scroll = ScrollContainer.new()
	_tree_scroll.custom_minimum_size = TREE_VIEW
	box.add_child(_tree_scroll)
	# 格子在 _refresh 里按人物的职业建(_rebuild_tree: 那时候才知道人物是谁)
	_tree = SkillTree.new()
	_tree_scroll.add_child(_tree)
	_hint_texts = _default_hints()
	for text in _hint_texts:
		_hints.append(UiKit.label(text, UiKit.HINT, 12, box))
	UiWindow.attach(self, _window, head, "skills")

## 窗口下面两行提示的文字(已翻译)。第一行临时会被"为什么学不了"的提示顶掉, 过一会儿换回它
func _default_hints() -> Array[String]:
	var keys: PackedStringArray = []
	for i in SkillBook.SLOT_COUNT:
		keys.append(SkillDB.slot_key(i))
	# 两行提示都不能比树的视口(320)宽, 不然窗口会被撑宽
	return [
		I18n.t("Click + / − to learn / unlearn      drag a skill onto the bar"),
		I18n.f("%s  cast    ·    right-click a bar slot to take it off", [" ".join(keys)]),
	]

func _build_tooltip() -> void:
	_tooltip = PanelContainer.new()
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.visible = false
	_tt_layer.add_child(_tooltip)
	# 提示框跟着鼠标走, 里面的容器都不能接鼠标(父节点设了忽略, 子节点不受影响, 要各设各的)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 3)
	_tooltip.add_child(box)
	_tt_name = UiKit.label("", UiKit.TEXT, 16, box)
	_tt_kind = UiKit.label("", UiKit.HINT, 13, box)
	_tt_rows = GridContainer.new()
	_tt_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tt_rows.columns = 2
	_tt_rows.add_theme_constant_override("h_separation", 12)
	_tt_rows.add_theme_constant_override("v_separation", 1)
	box.add_child(_tt_rows)
	_tt_desc = UiKit.label("", UiKit.HINT, 13, box)
	_tt_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tt_desc.custom_minimum_size = Vector2(250, 0)
	_tt_arts = UiKit.label("", UiKit.GOOD, 13, box)
	_tt_arts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tt_arts.custom_minimum_size.x = 250
	_tt_arts.hide()
	_tt_reqs = VBoxContainer.new()
	_tt_reqs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tt_reqs.add_theme_constant_override("separation", 1)
	box.add_child(_tt_reqs)
	_tt_hint = UiKit.label("", UiKit.KEY, 12, box)

## 重置确认框: 铺满屏幕的一层挡住后面的鼠标并压暗, 中间一块面板写着说明和 Reset / Cancel
func _build_confirm() -> void:
	_confirm = Control.new()
	_confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.visible = false
	_confirm_layer.add_child(_confirm)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.panel_style())
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_confirm.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_confirm_title = UiKit.label(I18n.t("Reset all skills?"), UiKit.TEXT, 18, box)
	_confirm_hint = UiKit.label(I18n.t("Every skill goes back to Lv.0 and all of it comes back as SP. Skills stay on the skill bar, greyed out, until you learn them again."), UiKit.HINT, 12, box)
	_confirm_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_hint.custom_minimum_size = Vector2(300, 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	# 确认框里的按钮不叫 "Reset": 和窗口标题旁的那个重名, 测试 / 截图按文字找按钮会找错
	_confirm_yes = UiKit.button(I18n.t("Reset all"))
	_confirm_yes.pressed.connect(_do_reset)
	row.add_child(_confirm_yes)
	_confirm_no = UiKit.button(I18n.t("Cancel"))
	_confirm_no.pressed.connect(cancel_confirm)
	row.add_child(_confirm_no)


## 增益图标的一排: 每个增益一个小图标, 下面一条剩余时间的条, 右下角写着还剩几秒
## 增益后面接着画身上的异常状态 / 免疫 / 护盾 / 减益(Entity.statuses), 再后面是魔法纹章(Player.sigils): 同样大小的状态图标(StatusIcons: 这一种状态的颜色、
## 名字的第一个字), 右下角也写着还剩几秒; 护盾的图标按这一层剩余的盾值 / 次数填、右下角写它(任务 54 / 80, 见 StatusIcons.corner_text),
## 多层的护盾 / 叠了几层的异常状态(任务 83)左上角写层数(见 StatusIcons.layers_text); 有时间限制的常驻护盾(任务 81, 没有增益图标替它计时——Player.statuses 标的 "timed")
## 左上角也写还剩几秒
class BuffStrip extends Control:
	## 身上的减益 / 异常状态(Entity.statuses), 画在增益的后面
	var statuses: Array = []
	## 身上的魔法纹章(Player.sigils, 按得的先后), 画在状态的后面
	var sigils: Array = []
	var buffs: Dictionary = {}

	func _draw() -> void:
		var font := UiKit.font()
		var x := 0.0
		var w := 26.0
		for id: String in buffs:
			var b: Dictionary = buffs[id]
			draw_rect(Rect2(x, 0.0, w, w), Color(0.10, 0.11, 0.16, 0.95))
			draw_rect(Rect2(x, 0.0, w, w), Color(0.3, 0.55, 1.0, 0.85), false, 1.0)
			var tex := RealmArt.skill_icon(id, str(b["icon"]))
			if tex != null:
				draw_texture_rect(tex, Rect2(x + 1.0, 1.0, w - 2.0, w - 2.0), false)
			var k := clampf(float(b["left"]) / maxf(float(b["total"]), 0.01), 0.0, 1.0)
			draw_rect(Rect2(x + 2.0, w - 4.0, (w - 4.0) * k, 2.0), Color(0.3, 0.55, 1.0))
			var text := "%d" % ceili(float(b["left"]))
			draw_string_outline(font, Vector2(x, w - 4.0), text, HORIZONTAL_ALIGNMENT_RIGHT, w - 2.0, 12, 4, Color(0, 0, 0, 0.9))
			draw_string(font, Vector2(x, w - 4.0), text, HORIZONTAL_ALIGNMENT_RIGHT, w - 2.0, 12, UiKit.TEXT)
			x += w + 4.0
		for s in statuses + sigils:
			StatusIcons.draw(self, Rect2(x, 0.0, w, w), s)
			var left := StatusIcons.corner_text(s)   # 还剩几秒(护盾是这一层剩多少盾值 / 还挡几下); 一直有的(怪物表里的护盾)没有秒数, 护盾总写它
			if left != "":
				draw_string_outline(font, Vector2(x, w - 4.0), left, HORIZONTAL_ALIGNMENT_RIGHT, w - 2.0, 12, 4, Color(0, 0, 0, 0.9))
				draw_string(font, Vector2(x, w - 4.0), left, HORIZONTAL_ALIGNMENT_RIGHT, w - 2.0, 12, UiKit.TEXT)
			var layers := StatusIcons.layers_text(s)   # 多层的护盾(任务 80)/ 叠了几层的异常状态(任务 83): 左上角写层数(垫一小块深色的底, 不和图标中间的字母糊在一起)
			if layers != "":
				draw_rect(Rect2(x + 1.0, 1.0, 8.0, 10.0), Color(0.07, 0.08, 0.12, 0.92))
				draw_string_outline(font, Vector2(x + 2.0, 10.0), layers, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0, 0, 0, 0.9))
				draw_string(font, Vector2(x + 2.0, 10.0), layers, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UiKit.TEXT)
			if bool(s.get("timed", false)):   # 有时间限制的常驻护盾(任务 81): 同一个角写还剩几秒, 多层的接在层数后面
				var secs := StatusIcons.time_text(s)
				var tx := x + 1.0 + (10.0 if layers != "" else 0.0)
				var tw := font.get_string_size(secs, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 3.0
				draw_rect(Rect2(tx, 1.0, tw, 10.0), Color(0.07, 0.08, 0.12, 0.92))
				draw_string_outline(font, Vector2(tx + 1.0, 10.0), secs, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0, 0, 0, 0.9))
				draw_string(font, Vector2(tx + 1.0, 10.0), secs, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UiKit.TEXT)
			x += w + 4.0
