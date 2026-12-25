extends "res://tests/harness.gd"
## 密集命中时只挪动新出的伤害数字。使用真实字库和带缩放、平移的 FX 层，不依赖战斗随机数。

## 同一帧连续出字，按 main 里的顺序先选位置，再放暴击行、数字。
func _stack_number(layer: Node2D, at: Vector2, value: String, crit := false, finisher := false) -> FloatingText:
	var set_id := DigitDB.PHYSICAL
	var h := DigitDB.crit_height(set_id) if crit else DigitDB.height(set_id)
	var pos := FloatingText.damage_position(layer, at, value, set_id, h, crit, finisher)
	var tag: FloatingText
	if crit:
		tag = FloatingText.spawn(layer, pos - Vector2(0, h * 0.5 + 8.0), "CRITICAL", UiKit.KEY, 22)
	var number := FloatingText.spawn_number(layer, pos, value, set_id, h)
	number.as_damage(tag, finisher)
	return number

func _test_damage_stack() -> void:
	var layer := Node2D.new()
	add_child(layer)
	layer.position = Vector2(-210, 32)
	layer.scale = Vector2(1.25, 1.25)
	var view := layer.get_global_transform_with_canvas().affine_inverse() * layer.get_viewport_rect()
	var at := view.get_center()
	var shield := FloatingText.spawn_number(layer, at, "-90", DigitDB.SHIELD, 48)
	var hint := FloatingText.spawn(layer, at, "Miss", Color.WHITE)
	var first := _stack_number(layer, at, "-28")
	_check(first.position == at and first.font_size == 48,
		"STACK: a lone hit stays on its anchor even next to shield and status text")
	var second := _stack_number(layer, at, "-28")
	var third := _stack_number(layer, at, "-28")
	var width := DigitDB.width("-28", DigitDB.PHYSICAL, 48)
	var clear := true
	for pair: Array in [[first, second], [second, third], [first, third]]:
		var offset: Vector2 = (pair[0].position - pair[1].position).abs()
		clear = clear and (offset.x >= width or offset.y >= 48.0)
	_check(clear and first.position == at and first._t == 0.0, "STACK: three fast hits stay separate, no jump or early fade")
	var latest: FloatingText
	var nearby := true
	for i in 12:
		latest = _stack_number(layer, at, "-28")
		var d := (latest.position - at).abs()
		nearby = nearby and d.x <= 148 and d.y <= 116
	_check(nearby and first.life - first._t < 0.1 and latest._t == 0.0,
		"STACK: a crowd fades older hits first, never climbs away from the target")
	_check(hint._t == 0.0 and shield._t == 0.0 and hint.position == at and shield.position == at,
		"STACK: crowding never moves or retires shield or status text")
	for child in layer.get_children():
		child.free()
	# 提前一小段上飘：第二下生成时还没重叠，过几帧会追上来。
	var rising := _stack_number(layer, at, "-28")
	for i in 22:
		rising._process(1.0 / 60.0)
	var next := _stack_number(layer, at, "-28")
	for i in 8:
		rising._process(1.0 / 60.0)
		next._process(1.0 / 60.0)
	var spacing := (rising.position - next.position).abs()
	_check(spacing.x >= width or spacing.y >= 48.0, "STACK: a later hit does not catch a slowing number after a few frames")
	for child in layer.get_children():
		child.free()
	var finisher := _stack_number(layer, at, "-9", true, true)
	var tag := finisher._critical
	var above := at - Vector2(0, 72)
	_check(_stack_number(layer, above, "-5").position != above,
		"STACK: the CRITICAL line reserves space above the digits")
	for i in 10:
		_stack_number(layer, at, "-9", true)
	_check(finisher.position == at and finisher._t == 0.0 and is_instance_valid(tag) and tag._t == 0.0,
		"STACK: ordinary criticals leave a critical finisher in place")
	var faded := 0
	var paired := true
	for child in layer.get_children():
		var number := child as FloatingText
		if number != null and number.digits == DigitDB.PHYSICAL and number.text == "-9" and number.life - number._t < 0.1:
			faded += 1
			paired = paired and is_instance_valid(number._critical) and number._critical._t == number._t
	_check(faded > 0 and paired, "STACK: a displaced critical fades with its caption")
	var edge := _stack_number(layer, Vector2(view.end.x - 1, view.position.y + 1), "-8888", true, true)
	var half := DigitDB.width(edge.text, edge.digits, float(edge.font_size)) * 0.5
	_check(edge.position.x + half <= view.end.x and edge.position.y - 36 - 8 - 22 >= view.position.y,
		"STACK: long critical and caption fit the zoomed viewport near the corner")
	layer.free()
