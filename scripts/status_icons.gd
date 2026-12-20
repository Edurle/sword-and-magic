class_name StatusIcons
extends RefCounted
## 身上的状态(异常状态 / 免疫 / 护盾 / 减益, 见 Entity.statuses)在界面上的图标: 一个方块, 边框和填充是这一种状态的颜色,
## 中间写着名字的第一个字(还没有图标美术, 以后换成真正的图标)。
## 怪物头顶(MonsterTag)和人物的状态条(SkillUI.BuffStrip)共用这一个画法。
## 填充和角上的数(见 fill_of / corner_text): 一般的状态按剩余时间缩短、写还剩几秒; 护盾(任务 54 / 80)按这一层剩余的上限缩短、写它——
## 按盾值的看盾值、按次数的看还挡几下; 它的时间跟着增益走, 在增益自己的图标上。多层的护盾再写还剩几层(见 layers_text, 人物状态条的图标左上角 / 怪物头顶悬停);
## 叠了几层的异常状态(任务 83, "stack")同一个角上写层数

## 在 r 里画一个状态 s({"name", "color", "left", "total", "control"}, 护盾再多 "amount" / "amount_total" 或 "hits" / "hits_total"}): 填充从下往上缩短(见 fill_of);
## 控制类的边框粗一点(一眼看得出动不了); 填几成按 fill_of(护盾看这一层的盾值 / 次数, 别的看时间; 没有时间的——left 是负数的——填满)
static func draw(canvas: CanvasItem, r: Rect2, s: Dictionary) -> void:
	var color: Color = s["color"]
	canvas.draw_rect(r, Color(0.07, 0.08, 0.12, 0.95))
	var inner := r.size.y - 4.0
	var k := fill_of(s)
	if k > 0.0:
		canvas.draw_rect(Rect2(r.position.x + 2.0, r.end.y - 2.0 - inner * k, r.size.x - 4.0, inner * k), Color(color, 0.8))
	var width := 2.0 if bool(s["control"]) else 1.0
	canvas.draw_rect(r.grow(-width * 0.5), color, false, width)
	var font := UiKit.font()
	var size := maxi(8, int(r.size.y - 6.0))
	var letter := I18n.t(str(s["name"])).left(1)
	var w := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := Vector2(r.get_center().x - w * 0.5, r.get_center().y + float(size) * 0.36)
	canvas.draw_string_outline(font, baseline, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color(0, 0, 0, 0.9))
	canvas.draw_string(font, baseline, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size, UiKit.TEXT)

## 这一项是不是护盾: 按盾值的带 amount, 按次数的(任务 80)带 hits
static func is_shield(s: Dictionary) -> bool:
	return s.has("amount") or s.has("hits")

## 一种状态的图标填了几成: 护盾按这一层剩余的上限——按次数的(任务 80)看还挡几下, 按盾值的看盾值, 被打掉几成短几成, 一直有的也一样;
## 别的状态按剩余时间缩短(0.0 ~ 1.0), left 是负数的(没有时间的)填满。多层的第一层碎了下一层从满的开始(填回去, 见 Entity._spend_layer)
static func fill_of(s: Dictionary) -> float:
	if s.has("hits"):
		return clampf(float(s["hits"]) / maxf(float(s["hits_total"]), 1.0), 0.0, 1.0)
	if s.has("amount"):
		return clampf(float(s["amount"]) / maxf(float(s["amount_total"]), 1.0), 0.0, 1.0)
	if float(s["left"]) < 0.0:
		return 1.0
	return clampf(float(s["left"]) / maxf(float(s["total"]), 0.01), 0.0, 1.0)

## 图标角上写的数(人物的状态条右下角): 护盾是这一层还剩多少盾值 / 还挡几下; 别的状态是还剩几秒(向上取整, 见 time_text)。怪物头顶和人物的状态条共用
static func corner_text(s: Dictionary) -> String:
	if s.has("hits"):
		return str(int(s["hits"]))
	if s.has("amount"):
		return str(int(s["amount"]))
	return time_text(s)

## 一种护盾还剩几层 / 一种叠了几层的异常状态现在几层(任务 83): 一共不止一层才写, 一共一层的 / 别的状态是空串。
## 人物的状态条把它写在图标左上角, 怪物头顶悬停接在名字后面(MonsterTag.status_text)
static func layers_text(s: Dictionary) -> String:
	if is_shield(s):
		return "" if int(s.get("layers_total", 1)) <= 1 else str(int(s.get("layers", 1)))
	return "" if int(s.get("stack", 1)) <= 1 else str(int(s["stack"]))

## 一种状态还剩几秒(向上取整); 一直有的护盾没有时间, 是空串
static func time_text(s: Dictionary) -> String:
	if float(s["left"]) < 0.0:
		return ""
	return "%d" % ceili(float(s["left"]))

## 一种护盾的短写(已翻译): 名字 + 这一层剩的盾值 / 还挡几下 + 层数——"Magic Shield 300" / "Magic Shield 3 hits x2"。
## 怪物头顶悬停用(秒数由调用的一方接在后面)
static func shield_text(s: Dictionary) -> String:
	var kind := maxi(0, CharacterDB.SHIELD_NAMES.find(str(s.get("name", ""))))
	var size := str(int(s["hits"])) if s.has("hits") else str(int(s.get("amount", 0)))
	return CharacterDB.shield_label(kind, "" if s.has("hits") else size, size if s.has("hits") else "", I18n.num(float(int(s.get("layers", 1)))))
