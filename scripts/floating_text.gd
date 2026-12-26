class_name FloatingText
extends Node2D
## 飘字(伤害数字等), 由 main.gd 创建后挂到 FX 层。字以飘字的位置为中心, 框至少 MIN_WIDTH 宽: 字更长时框跟着放宽
## (框比字窄的话两头会被裁掉, 比如 "Not enough Battle Aura")
## 伤害数字(任务 59)不写字, 用数字字库的图拼(data/digits.json, 见 DigitDB: 0 ~ 9 一张一张画出来, digits 记着是哪一套、font_size 是数字的高)——
## 这一套没配图、或者字里不只有数字和开头的负号的时候照旧用字体画(颜色是这一套的 color)。生成用 spawn_number

## 字的框至少多宽(短的字, 比如 "-13", 用不着更宽)
const MIN_WIDTH := 240.0
const CRITICAL_SIZE := 22
const CRITICAL_ABOVE := 8.0
## 伤害挤在一起时，被替下来的数字只留最后这一小段淡出
const FADE_TAIL := 0.08
const GRAVITY := 439.0

var text := ""
var color := Color.WHITE
## 用字体画的时候是字号; 用数字的图拼的时候是数字显示多高(逻辑像素)
var font_size := 18
var life := 0.75
## 重要的战斗提示在明亮的地面和技能光效上垫一条窄色带。
var ribbon := false
## 用哪一套数字的图(DigitDB 里的名字, 见文件头); "" = 用字体画
var digits := ""

var _t := 0.0
var _vel := Vector2(0.0, -247.0)
## 只有怪物掉血的数字参与避让。框相对数字中心，包含上方的暴击行。
var _damage_rect := Rect2()
var _priority := 0
var _critical: FloatingText

func _process(delta: float) -> void:
	_t += delta
	position += _vel * delta
	_vel.y += GRAVITY * delta
	if _t >= life:
		queue_free()
	else:
		queue_redraw()

func _draw() -> void:
	var a := clampf(1.0 - _t / life, 0.0, 1.0)
	if digits != "" and DigitDB.draw(self, text, digits, float(font_size), Vector2.ZERO, 0, a):
		return   # 数字的图: 和字一样以飘字的位置为中心(竖直方向是中线)
	var font := UiKit.font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if ribbon:
		var half := width * 0.5 + 12.0
		var shade := Color(0.14, 0.055, 0.05, a * 0.86)
		var rim := Color(color, a * 0.86)
		var top := Vector2(half + 5, -font_size - 5)
		var low := Vector2(half - 5, 7)
		var span := Vector2(half * 2.0, 0)
		draw_colored_polygon(PackedVector2Array([top - span, top, low, low - span]), shade)
		draw_line(top - span, top, rim, 1.5, true)
		draw_line(low - span, low, rim, 1.5, true)
		draw_line(top - span - Vector2(5, 0), low - span - Vector2(5, 0), rim, 4.0, true)
	var w := maxf(width, MIN_WIDTH)
	draw_string_outline(font, Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_CENTER, w, font_size, 4, Color(0, 0, 0, a))
	draw_string(font, Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_CENTER, w, font_size, Color(color, a))

## 放一句飘字到 layer 上, 返回它(调的人还要挪它的位置的时候用, 见 main.gd 的 _band_spawn)
static func spawn(layer: Node2D, pos: Vector2, p_text: String, p_color: Color, p_size := 18) -> FloatingText:
	var ft := FloatingText.new()
	ft.text = p_text
	ft.color = p_color
	ft.font_size = p_size
	ft.position = pos
	layer.add_child(ft)
	return ft

## 放一个用数字的图拼的飘字(伤害数字 / 被护盾吸收的数字): set 是 DigitDB 里的一套, height 是数字显示多高。
## 这一套没配图的时候它自己退回字体画(颜色是这一套的 color), 调的人不用管
static func spawn_number(layer: Node2D, pos: Vector2, p_text: String, set: String, height: float) -> FloatingText:
	var ft := FloatingText.new()
	ft.text = p_text
	ft.digits = set
	ft.color = DigitDB.color(set)
	ft.font_size = int(height)
	ft.position = pos
	layer.add_child(ft)
	return ft

## 和 _draw 一样，优先按图的实际宽度计算，缺图才按字体量。字体原点在基线，图片在中心。
static func _damage_box(value: String, set_id: String, height: float, crit: bool) -> Rect2:
	var w := DigitDB.width(value, set_id, height)
	var box := Rect2(-w * 0.5, -height * 0.5, w, height)
	if w < 0.0:
		var size := UiKit.font().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, int(height))
		box = Rect2(Vector2(-size.x * 0.5, -UiKit.font().get_ascent(int(height))), size)
	if crit:
		var font := UiKit.font()
		var tag := font.get_string_size("CRITICAL", HORIZONTAL_ALIGNMENT_LEFT, -1, CRITICAL_SIZE)
		var top := -height * 0.5 - CRITICAL_ABOVE - font.get_ascent(CRITICAL_SIZE)
		box = box.merge(Rect2(Vector2(-tag.x * 0.5, top), tag))
	return box.grow(4.0)

## 数字生成后登记。其他飘字、玩家受伤和护盾吸收既不占位，也不随数字淡出。
func as_damage(critical: FloatingText, finisher: bool) -> void:
	_critical = critical
	_priority = 2 if finisher else (1 if critical != null else 0)
	_damage_rect = _damage_box(text, digits, float(font_size), critical != null)

## 保持数字在命中点附近的两排，按镜头算可见范围。位置只在生成时决定，旧数字不会突然横跳。
static func damage_position(layer: Node2D, desired: Vector2, value: String, set_id: String, height: float, crit: bool, finisher: bool, outward := 0.0) -> Vector2:
	var box := _damage_box(value, set_id, height, crit)
	var view := layer.get_global_transform_with_canvas().affine_inverse() * layer.get_viewport_rect()
	# 给向上飘的前几帧留边，特别是上排的终结暴击。
	# 正式画面最上方有任务栏，预留一次完整上飘的高度。
	var top := view.size.y * 0.13 + 74.0 if outward != 0.0 else 40.0
	var low := view.position - box.position + Vector2(0, top)
	var high := view.end - box.end
	var center := desired.clamp(low, high)
	var live: Array[FloatingText] = []
	var occupied: Array[Rect2] = []
	for child in layer.get_children():
		var old := child as FloatingText
		if old == null or old._damage_rect.size.x == 0.0 or old.life - old._t <= FADE_TAIL or old.is_queued_for_deletion():
			continue
		var rect := old._damage_rect
		rect.position += old.position
		# 两字的加速度相同，旧字比新字上飘得慢。为接下来约 8 帧的相对位移留出余量。
		rect.size.y += GRAVITY * old._t * minf(0.14, old.life - old._t - FADE_TAIL)
		live.append(old)
		occupied.append(rect)
	if live.is_empty():
		return center
	var dx := clampf(ceilf(box.size.x), 88.0, 148.0)
	# 正式立绘先向远离玩家的一侧排，再往上排，避开脸和名牌。调试模式下终结已上抬过一次。
	var dy := minf(ceilf(box.size.y), 116.0) * (1.0 if finisher and outward == 0.0 else -1.0)
	if (outward > 0 and high.x - center.x < dx) or (outward < 0 and center.x - low.x < dx):
		outward *= -1
	var columns := [0.0, dx, -dx] if outward == 0.0 else [0.0, dx * outward, dx * outward * 2.0]
	var best := center
	var least := INF
	for y: float in [0.0, dy]:
		for x: float in columns:
			var pos := (center + Vector2(x, y)).clamp(low, high)
			var trial := Rect2(pos + box.position, box.size)
			var cost := 0.0
			for i in live.size():
				if trial.intersects(occupied[i]):
					# 优先留终结、暴击，再留最近的数字。同帧按生成顺序分出新旧。
					cost += live[i]._priority * 4.0 + live[i].life - live[i]._t + i * 0.001
			if cost == 0.0:
				return pos
			if cost < least:
				least = cost
				best = pos
	var chosen := Rect2(best + box.position, box.size)
	for i in live.size():
		if chosen.intersects(occupied[i]):
			var old := live[i]
			old._t = old.life - FADE_TAIL
			if is_instance_valid(old._critical):
				old._critical._t = old._critical.life - FADE_TAIL
	return best
