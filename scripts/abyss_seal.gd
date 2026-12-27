class_name AbyssSeal
extends FrostPillar
## 晶棱和牢锁复用冰柱的玩家直击、去重和非阻挡规则。碎锁后原地留下通道，不触发冰冻。

var prison := false

func _draw() -> void:
	if left <= 0:
		return
	var p := size*0.5
	var outline := MonsterRite.INK
	var rim := MonsterRite.EDGE if exposed else Color("d9c4ff")
	var col := Color("ffad27") if exposed else Color("8349ae")
	if prison:
		var top := p-Vector2(0,72)
		draw_arc(top,30,PI,TAU,28,outline,20,true)
		draw_arc(top,30,PI,TAU,28,rim,11,true)
		var plate := Rect2(p-Vector2(43,76),Vector2(86,69))
		draw_rect(plate,col)
		draw_rect(plate,outline,false,9)
		draw_rect(plate,rim,false,4)
		draw_circle(p-Vector2(0,48),12,outline)
		draw_line(p-Vector2(0,46),p-Vector2(0,21),outline,11,true)
		for side: int in [-1,1]:
			for y: int in [22,61]:
				draw_circle(p+Vector2(side*32,-y),4,rim)
	else:
		for i in [-1,1,0]:
			var base := p+Vector2(i*8,0)
			var tip := p+Vector2(i*46,-95 if i != 0 else -153)
			_facet(base,tip,19 if i != 0 else 30,col)
	for i in left:
		var dot := p+Vector2((float(i)-(left-1)*0.5)*24,14)
		draw_circle(dot,10,outline)
		draw_circle(dot,6,rim)
