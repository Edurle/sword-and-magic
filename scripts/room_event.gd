class_name RoomEvent
extends Obstacle
## 奇遇房里的那个东西: 事件表(data/events.json, 见 EventDB)里 kind 是 merchant / heal / gamble 的事件(宝箱是 EventChest)。
## 节点原点 = 脚底(同城镇的摆设 Prop), 放在房间的 World 里按纵深排序; 挡不挡路看事件的 blocking(挡路的登记成地形, 同 Obstacle / Prop)。
##
## 人物走到旁边(TALK_RANGE)按 X: Player.try_pick_up -> Game._on_interact_requested ->
##   merchant  开事件的商店(Game.open_shop, 窗口还是 ShopUI), 不走这里
##   别的       use(player) 用一次: 规则在这里——花钱 / 回血走人物(Player / Inventory), 掉东西走 DropDB。
##              做成了返回实际发生了的(Game 发 event_used, 飘字用, 见 main.gd); 做不成什么都不改, 返回原因(同消耗品的"没效果不消耗")
## 这一个在这一趟里的状态(还剩几次)记在 state 里: 和 Dungeon 记着的是同一个字典(Dungeon._event_states), 再进来照它重建。
## 房间的等级 / 地牢的难度 / 所在的场地由 Room 在 add_child 之前设置(掉落按它们算, 和可破坏物一样)。
## 旅行补给沿用城里的摊位和商人，找不到图片时仍有程序画的事件、名字和 X 键帽。规则不依赖画面。

## 人物离它多近(横向 / 纵深, 像素)就能互动(按 X): 和 NPC 说话一个范围
const TALK_RANGE := Prop.TALK_RANGE
## 挡路的那种东西脚底的占地(宽 x 纵深), 以脚底为中心
const FOOTPRINT := Vector2(110.0, 55.0)
## 名字上面那个 X 键帽
const BADGE := Rect2(-8.0, -100.0, 16.0, 16.0)
## 用完了之后画面暗到几成
const DIM := 0.45

## 表里的那一种(spawn 的时候套上来)
var def: EventDef = null
## false = 只参与画面; true = 同时是一块地形(事件的 blocking, 同 Prop)
var blocking := false
## 这个事件的状态(和 Dungeon 记着的是同一个字典): {"left": 这一趟里还能用几次}(记次数的才有)
var state: Dictionary = {}
## 房间的等级 / 所在地牢的难度: 花多少金币、掉的东西按它算(和可破坏物一样, 由 Room 在 add_child 之前设置)
var level := 1
var difficulty: GameData.DifficultyDef = null
## 所在房间的场地: 掉下来的东西挑落点用(由 Room 设置)
var arena: Arena = null
## 人物在旁边、能按 X: 名字上面显示 X 键帽
var highlighted := false:
	set(value):
		if highlighted != value:
			highlighted = value
			queue_redraw()

## 套上表里的一种(spawn 用): 种类、挡不挡路、状态。要在进场景树之前调用
func apply_def(p_def: EventDef, p_state: Dictionary) -> void:
	def = p_def
	state = p_state
	blocking = p_def.blocking
	size = FOOTPRINT
	_sync_dim()

## 这一趟里还能用几次(0 = 用完了; 不记次数的一直是 0)
func left() -> int:
	return int(state.get("left", def.uses))

## 还能不能用: 不限次数的, 或者这一趟里还剩次数
func usable() -> bool:
	return def.uses <= 0 or left() > 0

## 人物的脚底(世界坐标)在不在和它互动的范围里(横向 / 纵深各不超过 TALK_RANGE)
func in_range(feet: Vector2) -> bool:
	var d := feet - global_position
	return absf(d.x) <= TALK_RANGE.x and absf(d.y) <= TALK_RANGE.y

## 用一次(人物按了 X)。
## 做成了返回实际发生了的: 治疗 {"hp": 回了多少 HP, "mp": 回了多少 MP, "gold": 花了多少(负数)};
## 赌一把 {"gold": 赢到的减去花掉的, "loot": 撒了几件东西, "damage": 掉了多少血, "nothing": 什么都没有}(后三样只会有一样)。
## 做不成(用完了 / 钱不够 / 治疗的时候一点都回不了)什么都不改, 返回 {"reason": 原因(已翻译)}
func use(player: Player) -> Dictionary:
	if not usable():
		return {"reason": I18n.t("It is used up.")}
	var cost := def.cost(level)
	if cost > player.inventory.gold:
		return {"reason": I18n.f("Not enough gold  (%s G)", [I18n.num(cost)])}
	match def.kind:
		EventDef.Kind.HEAL:
			# 回最大值的百分之几, 回到上限为止; 两样都回不了一点就不算用(和满血不喝药一样)
			var back_hp := mini(roundi(player.max_hp * def.hp / 100.0), player.max_hp - player.hp)
			var back_mp := minf(player.max_mp * def.mp / 100.0, float(player.max_mp) - player.mp)
			if back_hp <= 0 and back_mp <= 0.0:
				return {"reason": I18n.t("Nothing to restore.")}
			player.hp += back_hp
			player.mp += back_mp
			if cost > 0:
				player.inventory.spend_gold(cost)
			_spend_use()
			return {"hp": back_hp, "mp": roundi(back_mp), "gold": -cost}
		EventDef.Kind.GAMBLE:
			# 花了钱才抽, 抽到什么就是什么(什么都没有也是结果)
			if cost > 0:
				player.inventory.spend_gold(cost)
			_spend_use()
			var result := _roll(player)
			result["gold"] = int(result.get("won", 0)) - cost
			return result
	return {}

## 赌一把抽一条结果(按权重)。掉落表: 表里的东西和金币撒在自己脚边(和可破坏物碎了一样, 吃地牢难度的倍率、算怪物掉的——
## 捡起来记进这一趟的战利品); 受伤: 掉最大 HP 的百分之几, 至少留 1 点(只剩 1 点的时候就等于什么都没有);
## 什么都不写: 什么都没有。掉落表里一样都没掷中也是什么都没有
func _roll(player: Player) -> Dictionary:
	var total := 0.0
	for o in def.outcomes:
		total += float(o["weight"])
	var roll := randf() * total
	var pick: Dictionary = def.outcomes[def.outcomes.size() - 1]
	for o in def.outcomes:
		roll -= float(o["weight"])
		if roll < 0.0:
			pick = o
			break
	if pick.has("drop_table"):
		var bonus := 1.0 if difficulty == null else difficulty.drops
		var gold_scale := 1.0 if difficulty == null else difficulty.gold
		var loot := DropDB.roll(str(pick["drop_table"]), level, null, bonus)
		var gold := DropDB.roll_gold(str(pick["drop_table"]), level, gold_scale, null, bonus)
		var result := {}
		if not loot.is_empty():
			GroundItem.scatter(get_parent(), arena, global_position, loot)
			result["loot"] = loot.size()
		if gold > 0:
			GroundGold.scatter(get_parent(), arena, global_position, gold)
			result["won"] = gold
		if result.is_empty():
			result["nothing"] = true
		return result
	if pick.has("damage_pct"):
		var loss := clampi(roundi(player.max_hp * float(pick["damage_pct"]) / 100.0), 0, player.hp - 1)
		if loss > 0:
			player.hp -= loss
			return {"damage": loss}
	return {"nothing": true}

## 用了一次: 记次数的(uses > 0)减一, 用完了画面暗下来
func _spend_use() -> void:
	if def.uses <= 0:
		return
	state["left"] = left() - 1
	_sync_dim()

func _sync_dim() -> void:
	modulate = Color(1.0, 1.0, 1.0, DIM) if not usable() else Color.WHITE

# ---------------------------------------------------------------- 登记为地形
## 只有挡路的才登记到碰撞管理器(和 Obstacle / Prop 一样)。_ready 也要按 blocking 挡一道: Obstacle._ready 是给场景文件里排在 BattleSpace 前面的
## 障碍补登记的, 不挡着它, 不挡路的事件也会被它登记成地形(事件都是运行时生成的, 这一遍其实用不着, 但不能删掉这个覆盖)
func _enter_tree() -> void:
	if blocking:
		super._enter_tree()

func _ready() -> void:
	if blocking:
		super._ready()

## 占地区域(世界坐标): 以脚底为中心的 size 大小的矩形(Obstacle 的原点在左上角, 这里的在脚底)
func footprint() -> Rect2:
	return Rect2(global_position - size * 0.5, size)

# ---------------------------------------------------------------- 绘制(占位)
## 影子 + 按种类画的一个小东西; 头顶写事件的名字(显示的时候才翻译), 人物在旁边能按 X 的时候名字上面一个 X 键帽
func _draw() -> void:
	if def == null:
		return
	if def.kind == EventDef.Kind.MERCHANT and not Game.dev_mode and _paint_merchant():
		return
	# 程序画的占位画面是按人物 105 高的时候写的: 整体放大(GameData.PLACEHOLDER_SCALE)。名字用自己的字号写(字放大了会糊), 键帽跟着放大
	var k := GameData.PLACEHOLDER_SCALE
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	_shadow()
	match def.kind:
		EventDef.Kind.MERCHANT: _draw_stall()
		EventDef.Kind.HEAL: _draw_spring()
		EventDef.Kind.GAMBLE: _draw_pot()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var font := UiKit.font()
	var text := I18n.t(def.display_name)
	draw_string_outline(font, Vector2(-110.0, -80.0 * k), text, HORIZONTAL_ALIGNMENT_CENTER, 220, 26, 7, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(-110.0, -80.0 * k), text, HORIZONTAL_ALIGNMENT_CENTER, 220, 26, Color("f2ead6"))
	if highlighted:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
		UiKit.draw_key_badge(self, BADGE, SkillDB.action_key("pick_up"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## 摊位锚点仍在原事件脚下，不改变占地和互动距离。
func _paint_merchant() -> bool:
	var style := RealmArt.find("counters", def.shop)
	var stall := RealmArt.crop(RealmArt.find("furnishings", style.get("stall", "")))
	var person := RealmArt.crop(RealmArt.find("props", style.get("keeper", "")))
	if stall == null or person == null:
		return false
	RealmArt.draw_contact(self, Vector2.ZERO, 165, 0.45)
	draw_texture_rect(stall, Rect2(-78, -240, 230, 230 * stall.get_height() / stall.get_width()), false)
	var w := 210.0 * person.get_width() / person.get_height()
	draw_texture_rect(person, Rect2(12 - w * 0.5, -210, w, 210), false)
	var title := I18n.t(def.display_name)
	var width := UiKit.font().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 22
	var badge := Rect2(26 - width / 2, -266, width, 24)
	UiKit.draw_nameplate(self, badge, BattleTrim.GOLD)
	BattleTrim.text(self, badge, title, 15, WardrobeTrim.TEXT)
	if highlighted:
		UiKit.draw_key_badge(self, Rect2(15, -294, 22, 22), SkillDB.action_key("pick_up"))
	return true

## 商人: 柜台 + 两根柱子撑着的条纹雨棚, 柜台后面探出一个脑袋
func _draw_stall() -> void:
	for x: float in [-22.0, 18.0]:
		draw_line(Vector2(x, 0.0), Vector2(x, -64.0), Color("4a3826"), 4.0)
	for i in 3:
		var x0 := -28.0 + 56.0 * float(i) / 3.0
		var x1 := -28.0 + 56.0 * float(i + 1) / 3.0
		draw_polygon(PackedVector2Array([Vector2(x0, -72.0), Vector2(x1, -72.0), Vector2(x1, -60.0), Vector2(x0, -64.0)]),
			PackedColorArray([Color("b5443a") if i % 2 == 0 else Color("f2ecdc")]))
	draw_circle(Vector2(-2.0, -48.0), 7.0, Color("f0cfae"))
	draw_rect(Rect2(-26.0, -40.0, 52.0, 40.0), Color("7a5a36"))
	draw_rect(Rect2(-26.0, -40.0, 52.0, 5.0), Color("a07a4c"))

## 治疗: 一圈石头围着一汪发亮的水
func _draw_spring() -> void:
	draw_circle(Vector2(0.0, -10.0), 24.0, Color("9aa0b0"))
	draw_circle(Vector2(0.0, -10.0), 17.0, Color("5fb8ff"))
	draw_circle(Vector2(-5.0, -14.0), 5.0, Color("bfe6ff"))

## 赌一把: 鼓起来的罐子, 罐口上一枚金币
func _draw_pot() -> void:
	draw_rect(Rect2(-11.0, -30.0, 22.0, 30.0), Color("a07a4c"))
	draw_circle(Vector2(0.0, -12.0), 13.0, Color("a07a4c"))
	draw_circle(Vector2(0.0, -12.0), 13.0, Color("3a3f4c"), false, 1.5)
	draw_circle(Vector2(0.0, -34.0), 6.0, Color("ffd96a"))

func _shadow() -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * float(i) / 20.0
		pts.append(Vector2(cos(a) * 22.0, sin(a) * 8.0))
	draw_colored_polygon(pts, Color(0, 0, 0, 0.25))
