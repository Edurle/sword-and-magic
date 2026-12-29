class_name RuneGlyph
extends RefCounted
## 职业与通用符文共用六边形刻面。内纹表达扩张、分路、重击次数等，技能树和底栏复用小印记。
static func paint(c: CanvasItem, id: String, pos: Vector2, scale: float) -> void:
	var tint := RuneDB.tone(id)
	var rim := PackedVector2Array()
	for i in 6:
		rim.append(pos+Vector2.UP.rotated(PI*i/3)*26*scale)
	c.draw_colored_polygon(rim,Color("0d1223"))
	BattleTrim.line(c,rim,tint,1.6)
	if scale < 0.32:
		c.draw_circle(pos,scale*13,tint)
		return
	c.draw_circle(pos,20*scale,Color(tint,0.14))
	c.draw_arc(pos,20*scale,0,TAU,48,Color(tint,0.44),1.0,true)
	var paths := []
	match id:
		"rally":
			paths = [[Vector2(-12,-4),Vector2(0,-10),Vector2(12,-4),Vector2(0,2),Vector2(-12,-4),Vector2(-12,7),Vector2(0,13),Vector2(12,7),Vector2(12,-4)],[Vector2(0,2),Vector2(0,13)]]
		"reckoning":
			paths = [[Vector2(-14,13),Vector2(11,-12)],[Vector2(-7,-5),Vector2(-3,-14),Vector2(12,-11),Vector2(14,3),Vector2(5,7),Vector2(-7,-5)]]
		"reprieve":
			paths = [[Vector2(-5,-13),Vector2(-14,-5),Vector2(-5,3)],[Vector2(-14,-5),Vector2(3,-5),Vector2(11,3),Vector2(4,11),Vector2(-4,11)]]
		"nock","shortdraw":
			var pull := -11 if id == "nock" else -3
			paths = [[Vector2(-6,-14),Vector2(5,-8),Vector2(8,0),Vector2(5,8),Vector2(-6,14),Vector2(pull,0),Vector2(-6,-14)],[Vector2(pull,0),Vector2(15,0)]]
		"rebate":
			paths = [[Vector2(-13,13),Vector2(11,-11),Vector2(5,-12),Vector2(-7,-4),Vector2(-9,9),Vector2(4,7),Vector2(11,-4),Vector2(11,-11)],[Vector2(-8,1),Vector2(-3,3)]]
		"kiln","vent":
			var d := 1 if id == "kiln" else -1
			for y in [-5,5]:
				paths.append([Vector2(-10,d*(y+5)),Vector2(0,d*(y-4)),Vector2(10,d*(y+5))])
			paths.append([Vector2(-8,14*d),Vector2(8,14*d)])
		"bank":
			paths = [[Vector2(-5,9),Vector2(-12,2),Vector2(-8,-9),Vector2(-5,-2),Vector2(1,-14),Vector2(11,1),Vector2(5,9),Vector2(-5,9)],[Vector2(-7,14),Vector2(7,14)]]
		"spectrum":
			for x in [-1,1]:
				paths.append([Vector2(2*x,-11),Vector2(14*x,0),Vector2(2*x,11),Vector2(2*x,-11)])
		"cycle":
			paths = [[Vector2(8,-8),Vector2(0,-13),Vector2(-11,-1),Vector2(0,12),Vector2(12,0),Vector2(0,0),Vector2(4,4)]]
		"primer":
			paths = [[Vector2(0,-9),Vector2(-9,0),Vector2(0,9),Vector2(9,0),Vector2(0,-9)]]
			for i in 4:
				var ray := Vector2.UP.rotated(i*PI/2)
				paths.append([ray*12,ray*16])
		"bloom":
			for i in 4:
				var d := Vector2.RIGHT.rotated(i*PI/2)
				paths.append([d*8+d.orthogonal()*5,d*14,d*8-d.orthogonal()*5])
			paths.append([Vector2(0,-5),Vector2(5,0),Vector2(0,5),Vector2(-5,0),Vector2(0,-5)])
		"fan":
			for i in [-1,0,1]:
				var end := Vector2(13*i,-12+abs(i)*6)
				paths.append([Vector2(0,13),end,end+Vector2(-5,2+3*i)])
				paths.append([end,end+Vector2(5,2-3*i)])
		"twin":
			for x in [-5,5]:
				paths.append([Vector2(x-5,13),Vector2(x,0),Vector2(x-3,0),Vector2(x+5,-13)])
		"tempo":
			paths.append([Vector2(-16,0),Vector2(-10,0),Vector2(-6,-9),Vector2(-1,12),Vector2(5,-13),Vector2(9,0),Vector2(15,0)])
		"pursuit":
			paths.append([Vector2(-12,4),Vector2(0,-13),Vector2(12,4),Vector2(0,-1),Vector2(-12,4)])
			paths.append([Vector2(-8,11),Vector2(0,6),Vector2(8,11)])
		"surge":
			var star := []
			for i in 9:
				star.append(Vector2.UP.rotated(PI*i/4)*(16 if i%2 == 0 else 5))
			paths.append(star)
		"haste":
			for x in [-6,4]:
				paths.append([Vector2(x-5,-10),Vector2(x+6,0),Vector2(x-5,10)])
	for path: Array in paths:
		var line := PackedVector2Array()
		for p: Vector2 in path:
			line.append(pos+p*scale)
		c.draw_polyline(line,tint.lightened(0.25),maxf(1,2.4*scale),true)
