class_name TerraEcho
extends FrostPillar
## 时空残影沿脚点和朝向回放，显形后接受本人直接攻击。只取第一段出手的形状，
## 不复制技能、装备效果或攻击力。未出手则在最后一个脚点爆开，无法骗取破招。
var trace: Array[Vector2] = []
var _facings: Array[int] = []
var _heights: Array[float] = []
var release := -1
var strike_area: HitArea
var _actor: Dictionary
var _tex: Texture2D
var _frame := 0
var _recording := true

## 未显形和已破碎的残影都不能吞掉路过的非穿透弹。
func _register() -> void:
	if exposed and not is_broken():
		super()

func strike(hit: Hitbox) -> void:
	super(hit)
	if is_broken() and is_instance_valid(_battle):
		_battle.unregister_breakable(self)

func record(player: Entity) -> void:
	if player is Player:
		_actor = RealmArt.find("actors",(player as Player).class_id)
		_tex = RealmArt.crop(_actor)
	player.fx_released.connect(_remember)
	sample()

func sample() -> void:
	var point := (get_parent() as Node2D).to_local(duelist.global_position)
	trace.append(point)
	_facings.append(duelist.facing)
	_heights.append(duelist.height)

func _remember(actor: Entity, move: AttackDef) -> void:
	if actor != duelist or not _recording or release >= 0 or move.damage <= 0:
		return
	if move.kind not in [AttackDef.Kind.MELEE,AttackDef.Kind.SHOT,AttackDef.Kind.FIELD]:
		return
	sample()
	release = trace.size()-1
	var at := trace[release]
	var dir := actor.facing
	# 纵深和射程有上限，给短兵器和远程职业都留出绕背空间。
	if move.kind == AttackDef.Kind.FIELD:
		strike_area = HitArea.ellipse(at.x+dir*clampf(move.reach,-280,280),at.y,
				clampf(move.radius.x,92,225),clampf(move.radius.y,55,110))
		return
	var bounds := move.ground_area().world_rect(Vector2.ZERO,1)
	var length := clampf(move.range,480,690) if move.kind == AttackDef.Kind.SHOT else clampf(bounds.end.x,175,380)
	var depth := 78.0 if move.kind == AttackDef.Kind.SHOT else clampf(bounds.size.y,95,155)
	strike_area = HitArea.rect(at.x+(0.0 if dir > 0 else -length),at.y-depth*0.5,length,depth)

func finish_recording() -> void:
	_recording = false
	if is_instance_valid(duelist) and duelist.fx_released.is_connected(_remember):
		duelist.fx_released.disconnect(_remember)

func play(t: float) -> void:
	if _recording:
		finish_recording()
		if strike_area == null:
			var at := trace[-1]
			strike_area = HitArea.ellipse(at.x,at.y,158,82)
	# 回到出手的那一帧定格，脚下就是可以击碎的位置。
	var end := release if release >= 0 else trace.size()-1
	_frame = roundi(t*end)
	position = trace[_frame]-size*0.5
	if t >= 1.0 and release >= 0 and not exposed:
		open(1)
		_register()
	queue_redraw()

func _draw() -> void:
	if left <= 0 or _recording:
		return
	var p := size*0.5
	var col := Color("ffdb74") if exposed else Color("b396ff")
	var at := p-Vector2(0,_heights[_frame] if not exposed else 0.0)
	draw_arc(p,37,0,TAU,32,MonsterRite.INK,7,true)
	draw_arc(p,37,0,TAU,32,col,3,true)
	if _tex != null:
		var scale_by := float(_actor.height)/_tex.get_height()
		var dir := _facings[_frame]*(-1 if _actor.get("left",false) else 1)
		draw_set_transform(at,0,Vector2(dir,1)*scale_by)
		var pivot := float(_actor.get("pivot_x",_tex.get_width()*0.5))
		draw_texture(_tex,Vector2(-pivot,-_tex.get_height()),Color(1.05,0.74,1.65,0.74))
		draw_set_transform(Vector2.ZERO)
	_facet(at-Vector2(0,17),at-Vector2(0,90),19,col)
