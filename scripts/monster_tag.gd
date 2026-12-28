class_name MonsterTag
extends Node2D
## 怪物头顶的信息(和 DNF 一样): 一行"等级 + 名字", 下面一条生命条。挂在怪物身上(Monster._ready), 每帧跟着包围盒的顶边走。
##
## 什么时候显示:
##   - 精英 / Boss: 默认一直显示。游玩时，配置精简名牌的房间已有常驻大血条，Boss 头顶只在悬停、状态和命中时显示
##   - 普通怪: 被打中之后显示 LINGER 秒(再被打到重新计时); 鼠标停在怪物身上时也显示(先看一眼等级和名字再打)
##   - 死了立刻消失; 怪召出来的小弟跟着主人 / 到时间消失的那一刻(还没淡完)也不显示了
## 名字: 过 I18n.t(怪物表的 name 是原文)。普通怪按和人物的等级差上色(name_color), 精英绿名, Boss 橙名
## 生命条: 怪物表的 hp_bars 分几层就画几层, 一层一种颜色(LAYER_COLORS), 上面几层先掉(见 Monster.hp_row_fill)。
## 精英 / Boss 的条更大; 它们在 HUD 上另外还有一条大血条(hud.gd)
## 状态: 身上挂着异常状态 / 免疫 / 护盾 / 减益的时候(Entity.statuses), 生命条下面一排状态图标(StatusIcons),
##   鼠标停在怪身上时把名字和还剩几秒写在图标下面(护盾写还剩多少盾值, 任务 54)。身上有状态的普通怪也一直显示
## 每帧重画, 所以换了语言之后画的就是新名字

## 普通怪被打中之后显示多久(秒)
const LINGER := 5.0
## 下面的尺寸都是跟着怪物的大小定的(人物 288 高那一套, 和原来 105 高的时候同一个比例), 界面(HUD)的字不跟着放大
## 鼠标离包围盒多近算停在怪物身上
const HOVER_PAD := 22.0
## 条离包围盒的顶边多远 / 字的基线离条多远
const MARGIN := 16.0
const TEXT_GAP := 14.0
## 三种身份的生命条多宽; 高度 = BAR_HEIGHT + 每多一层加 ROW_STEP
const BAR_WIDTH := {Monster.Rank.NORMAL: 176.0, Monster.Rank.ELITE: 285.0, Monster.Rank.BOSS: 384.0}
const BAR_HEIGHT := {Monster.Rank.NORMAL: 11.0, Monster.Rank.ELITE: 16.0, Monster.Rank.BOSS: 22.0}
const ROW_STEP := 8.0
const TEXT_SIZE := {Monster.Rank.NORMAL: 33, Monster.Rank.ELITE: 36, Monster.Rank.BOSS: 38}
## 生命条下面的状态图标多大 / 图标之间隔多远 / 离生命条多远
const CHIP := 33.0
const CHIP_GAP := 5.0
const CHIP_TOP := 8.0
## 鼠标停在怪身上时写在图标下面的那一行字多大
const STATUS_TEXT := 30

## 名字按和人物的等级差上色(和 DNF 一样): 怪物比人物高 RED_ABOVE 级及以上是红名, 高 YELLOW_ABOVE 级及以上是黄名,
## 等级相近是白名; 比人物低到经验开始打折了(CharacterDB.exp_factor < 1)是灰名
const RED_ABOVE := 10
const YELLOW_ABOVE := 4
const WHITE := Color("f2f4f8")
const GRAY := Color("9aa0ad")
const YELLOW := Color("ffd24a")
const RED := Color("ff5a5a")
const ELITE := Color("7cf26a")
const BOSS := Color("ff9a3d")
## 生命条每一层的颜色, 从最下面(最后才掉的)那一层往上数; 层数比颜色多时转着圈用
const LAYER_COLORS := [Color("e5484d"), Color("ff9a3d"), Color("ffd24a"), Color("7cf26a"), Color("4aa8ff"), Color("b98cff")]

var _arrow_only := false
var _linger := 0.0

## 还要显示多久(被打中之后算的; 精英 / Boss 不看它), 测试用
func linger() -> float:
	return _linger

## 被打中了: 接下来 LINGER 秒里显示
func poke() -> void:
	_linger = LINGER

func _process(delta: float) -> void:
	if _linger > 0.0:
		_linger -= delta
	var m := get_parent() as Monster
	if m == null:
		return
	var persistent := m.rank != Monster.Rank.NORMAL
	if not Game.dev_mode and m.rank == Monster.Rank.BOSS and m.arena != null and m.arena.painting.get("compact_tag", false):
		persistent = false
	var shown := not m.is_dead() and not m.is_gone() and (persistent or m.poise_lost() > 0 or _linger > 0.0 or hovered(m, m.get_global_mouse_position()) or not m.statuses().is_empty())
	_arrow_only = not shown and not m.is_dead() and not m.is_gone() and m.tactics != null and m.keep_distance > 0.0 and m.tactics.rules.team
	visible = shown or _arrow_only
	# 跟着包围盒的顶边走(被打飞时跟着精灵一起升高); 位置取整, 条的边不糊
	global_position = (Vector2(m.bounds.get_center().x, m.bounds.position.y) - Vector2(0.0, MARGIN)).round()
	if not Game.dev_mode:
		# 名牌跟着立绘的头顶。只收小字牌，怪物原有的判定框和生命层数不变。
		scale = Vector2.ONE * 0.5
		if m._still != null and m._still.visible:
			global_position = (m._still.global_position - Vector2(0, m._still.texture.get_height() * m._still.scale.y + MARGIN + 6)).round()
		var screen := get_canvas_transform()
		var point := screen * global_position
		var floor_y := 36.0
		if m.break_left() > 0.0:
			# 回勾后怪常叠在人物身上。把处决提示让到身侧，并避开顶部的首领条。
			var source := m.debuffs[SkillDB.Axe.MARK].source as Player
			if is_instance_valid(source):
				var hero := screen * source.global_position
				var gap := point.x - hero.x
				if absf(gap) < 116:
					var side := signf(gap) if absf(gap) > 15 else float(source.facing)
					point.x = clampf(hero.x + side * 116, 80, get_viewport_rect().size.x - 80)
			floor_y = 110.0 if m.rank == Monster.Rank.BOSS else 84.0
		if (screen * m.global_position).y > 0:
			point.y = maxf(point.y, floor_y)
			global_position = screen.affine_inverse() * point
	queue_redraw()

## 鼠标(point, 世界坐标)是不是停在 m 身上: 包围盒放宽 HOVER_PAD
static func hovered(m: Monster, point: Vector2) -> bool:
	return m.bounds.grow(HOVER_PAD).has_point(point)

## 头顶那一行字(已翻译): "Lv.等级  名字"。画的时候现拼
func text() -> String:
	var m := get_parent() as Monster
	if m == null or m.def == null:
		return ""
	return "Lv.%d  %s" % [m.level, I18n.t(m.display_name)]

## 身上的状态写成一列字(已翻译, 画的时候现拼): "灼烧 2  ·  被缠住 1"(名字 + 还剩几秒, 向上取整)。没有状态的是空串。
## 护盾(任务 54 / 80)写这一层剩的盾值 / 还挡几下、多层的再写层数(StatusIcons.shield_text: "Magic Shield 80" / "Magic Shield 3 hits x2"),
## 定时的再在括号里写还剩几秒: "Magic Shield 80 (5 s)"
func status_text() -> String:
	var m := get_parent() as Monster
	if m == null or m.def == null:
		return ""
	var names: PackedStringArray = []
	for s in m.statuses():
		var name := I18n.t(str(s["name"]))
		var left := StatusIcons.time_text(s)
		if StatusIcons.is_shield(s):
			# 护盾: 写这一层剩的盾值 / 还挡几下、层数; 定时的再在括号里写还剩几秒(一直有的——怪物表里的——没有秒数)
			var text := StatusIcons.shield_text(s)
			if left != "":
				text += " (%s)" % I18n.f("%d s", [int(left)])
			names.append(text)
		else:
			var text := name if left == "" else "%s %s" % [name, left]
			# 叠了几层的异常状态(任务 83): 名字后面写层数——"Burn 3 x2"
			var layers := StatusIcons.layers_text(s)
			names.append(text if layers == "" else "%s %s" % [text, I18n.f("x%s", [int(layers)])])
	return "  ·  ".join(names)

func _draw() -> void:
	var m := get_parent() as Monster
	if m == null or m.def == null:
		return
	if _arrow_only:
		if m.tactics != null:
			m.tactics.draw_archer(self)
		return
	if m.tactics != null:
		m.tactics.draw_order(self)
		if m.tactics.squad != null:
			m.tactics.squad.draw_heal(self)
	var font := UiKit.font()
	var broken := m.break_left() > 0.0
	var size: int = 38 if broken else TEXT_SIZE[m.rank]
	var text := I18n.f("%s  Execute", [SkillDB.action_key("heavy_attack")]) if broken else text()
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := Vector2(-w * 0.5, -TEXT_GAP)
	if broken:
		var banner := BattleTrim.bevel(Rect2(-w * 0.5 - 18, -59, w + 36, 52), 12)
		draw_colored_polygon(banner, Color("631e1df7"))
		BattleTrim.line(self, banner, YELLOW, 3)
	draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 8, Color(0, 0, 0, 0.9))
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, YELLOW if broken else color_of(m))
	var bw: float = BAR_WIDTH[m.rank]
	_draw_link(m, bw)
	draw_hp_bar(self, Rect2(-bw * 0.5, 0.0, bw, bar_height(m.rank, m.hp_bars())), m, 1.0)
	# 状态图标: 一排摆在生命条下面(整体居中); 鼠标停在怪身上时下面再写名字和还剩几秒
	var y := bar_height(m.rank, m.hp_bars()) + CHIP_TOP
	var lost := m.poise_lost()
	if broken or lost > 0:
		# 韧性格只在削韧后出现。破韧后同一位置改画金色的处决倒计时。
		draw_rect(Rect2(-bw * 0.5 - 2, y - 3, bw + 4, 15), Color("261827"))
		if broken:
			var fraction := m.break_left() / float(m.debuffs[SkillDB.Axe.MARK].total)
			draw_rect(Rect2(-bw * 0.5, y, bw * fraction, 9), YELLOW)
		else:
			var step := bw / m.poise_limit
			for i in m.poise_limit:
				var ink := Color("ffc68a") if i < m.poise_limit - lost else Color("64404a")
				draw_rect(Rect2(-bw * 0.5 + i * step, y, step - 3, 9), ink)
		y += 18.0
	var statuses := m.statuses()
	if broken:
		statuses = statuses.filter(func(s: Dictionary) -> bool: return s.name != SkillDB.Axe.MARK)
	if statuses.is_empty():
		return
	var total_w := float(statuses.size()) * CHIP + float(statuses.size() - 1) * CHIP_GAP
	var x := -total_w * 0.5
	for s in statuses:
		StatusIcons.draw(self, Rect2(x, y, CHIP, CHIP), s)
		x += CHIP + CHIP_GAP
	if not m.ailments.is_empty():
		_draw_reaction(m, total_w, y)
	if not hovered(m, m.get_global_mouse_position()):
		return
	var names := status_text()
	var nw := font.get_string_size(names, HORIZONTAL_ALIGNMENT_LEFT, -1, STATUS_TEXT).x
	draw_string_outline(font, Vector2(-nw * 0.5, y + CHIP + 36.0), names, HORIZONTAL_ALIGNMENT_LEFT, -1, STATUS_TEXT, 8, Color(0, 0, 0, 0.9))
	draw_string(font, Vector2(-nw * 0.5, y + CHIP + 36.0), names, HORIZONTAL_ALIGNMENT_LEFT, -1, STATUS_TEXT, WHITE)

## 头顶的条多高: 身份定底数, 生命每多一层加 ROW_STEP
static func bar_height(rank: int, bars: int) -> float:
	return float(BAR_HEIGHT[rank]) + float(maxi(bars, 1) - 1) * ROW_STEP

## 这只怪头顶名字的颜色: 精英 / Boss 是固定的, 普通怪按和人物的等级差(人物不在时按白名)
func color_of(m: Monster) -> Color:
	if m.rank != Monster.Rank.NORMAL:
		return rank_color(m.rank)
	var player := m.get_tree().get_first_node_in_group("player") as Player
	return name_color(m.level, player.level if player != null else m.level)

## 身份的颜色: 精英绿名, Boss 橙名(头顶的名字和 HUD 大血条上的身份标签都用它)
static func rank_color(rank: int) -> Color:
	return BOSS if rank == Monster.Rank.BOSS else ELITE

## 普通怪的名字按和人物的等级差上色的规则(见上面的常量)
static func name_color(monster_level: int, player_level: int) -> Color:
	var diff := monster_level - player_level
	if diff >= RED_ABOVE:
		return RED
	if diff >= YELLOW_ABOVE:
		return YELLOW
	# 比人物低到经验开始打折: 灰名(打它涨得慢了)
	if CharacterDB.exp_factor(player_level - monster_level) < 1.0:
		return GRAY
	return WHITE

## 在 r 里画 monster 的生命条: 深色的槽, 里面是它的 hp_bars 层(一层一种颜色, 层间隔 gap), 上面几层先掉。
## 头顶的条和 HUD 的大血条共用这一个画法
static func draw_hp_bar(canvas: CanvasItem, r: Rect2, monster: Monster, gap := 1.0) -> void:
	canvas.draw_rect(r, Color(0.10, 0.11, 0.16, 0.92))
	var rows := maxi(monster.hp_bars(), 1)
	var row_h := maxf((r.size.y - 2.0 - gap * float(rows - 1)) / float(rows), 1.0)
	for i in rows:
		var k := rows - 1 - i   # 从上往下画: 最上面的是最后一层
		var fill := monster.hp_row_fill(k)
		if fill <= 0.0:
			continue
		var color: Color = LAYER_COLORS[k % LAYER_COLORS.size()]
		var row := Rect2(r.position.x + 1.0, r.position.y + 1.0 + float(i) * (row_h + gap), maxf((r.size.x - 2.0) * fill, 2.0), row_h)
		canvas.draw_rect(row, color)
		if row_h >= 6.0:
			canvas.draw_rect(Rect2(row.position, Vector2(row.size.x, maxf(1.0, row_h * 0.25))), color.lightened(0.35))

## 小环里的图标来自接招的装备。亮金表示可接招，蓝色还需要移步或打出浮空、破韧。
func _draw_link(m: Monster, width: float) -> void:
	if m.gear_window.is_empty():
		return
	var next := GearLinks.prompt(m)
	if next.is_empty():
		return
	var left := float(next.mark.until - Engine.get_physics_frames()) / (GearLinkDB.window() * Engine.physics_ticks_per_second)
	var tint := Color("ffdf86") if next.ready else Color("88d9ff")
	var pos := Vector2(width * 0.5 + 41, 2)
	if (get_global_transform_with_canvas() * (pos + Vector2(75,0))).x > get_viewport_rect().size.x:
		pos.x *= -1
	var icon := RealmArt.item_icon(ItemDB.item(next.second))
	draw_circle(pos, 31, Color("16131eee"))
	if icon != null:
		draw_texture_rect(icon, Rect2(pos - Vector2(21,21), Vector2(42,42)), false)
	draw_arc(pos, 29, -PI / 2, TAU * left - PI / 2, 48, tint, 5, true)
	var label := GearLinkDB.title(next.kind)
	if not next.ready:
		label = I18n.t("Move") if next.kind == "echo" else I18n.t("Lift or break")
	var font := UiKit.font()
	var size := 23
	var x := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var point := pos + Vector2(-x * 0.5, 55)
	draw_string_outline(font, point, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 7, Color("16131e"))
	draw_string(font, point, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, tint)

## 反应提示与状态图标并排显示，不占用血条右侧的换招倒计时。
func _draw_reaction(m: Monster, width: float, y: float) -> void:
	var p := m.get_tree().get_first_node_in_group("player") as Player
	if p == null:
		return
	var pick := p.arts.ailments.choice(p,m)
	if pick.is_empty():
		return
	var font := UiKit.font()
	var tint := AilmentDB.ailment(pick.key).color.lightened(0.32)
	var caption := GearAilmentDB.title(pick.kind)
	if pick.kind == "shock":
		caption += " ×%d" % (1 + GearAilments.charge(pick))
	var style := SkillDB.style(p.class_id)
	var key := SkillDB.action_key("heavy_attack") if style != null and style.heavy != null else SkillDB.action_key("attack") + "×3"
	var words := key + " · " + caption
	var length := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT,-1,24).x
	var anchor := Vector2(-width * 0.5 - length - 12, y + CHIP - 6)
	if (get_global_transform_with_canvas() * anchor).x < 4:
		anchor.x = width * 0.5 + 12
	draw_string_outline(font, anchor, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 8, Color("170f1e"))
	draw_string(font, anchor, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, tint)
