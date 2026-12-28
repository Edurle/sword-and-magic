class_name TrophyPulse
extends Hazard
## 首领散件的延时判定。与场地同寿，源技能已出手才会生成。原生附伤可为另一招留接招机会，联动的追加段不留机会。
## 追击锁实体，定点和折返锁位置。镜像重演首个有效命中段，不复制资源、异常或下一轮触发器。
const GAP := 0.24
const DIAL := Vector2(166,87)
var _piece := ""
var _fx := ""
var _pattern := ""
var _anchor := Vector2.ZERO
var _origin := Vector2.ZERO
var _target: Monster
var _beats := 0
var _index := 0
var _wait := 0.0
var _seen := {}
var _clock := 0.0
var _life := 0.0
var _reflection: Texture2D
var _pose: Dictionary

static func begin(p: Player, source: AttackDef, m: Monster, rule: Dictionary, opener := false) -> TrophyPulse:
	var node := TrophyPulse.new()
	node._piece = rule.item
	node._pattern = rule.effect
	node._fx = rule.fx
	node._anchor = m.global_position
	node._origin = p.global_position
	node._target = m
	node._beats = int(rule.beats)
	node._wait = rule.delay
	var pulse := AttackDef.make({"kind":AttackDef.Kind.FIELD,"skill":source.skill,"magic":source.magic,
		"elements":source.elements,"knockback":0,"stun":0.10,"launch":rule.lift,"pull":rule.pull,
		"hitstop":0.0,"pulse_only":true,"damage":maxi(1,roundi(source.damage*rule.power/100.0))})
	pulse.branch = true
	if opener:
		pulse.link_seed = p.arts.links.seed_for(source, rule.item)
	pulse.radius = Vector2(168,81)
	if rule.effect == "slash":
		pulse.radius = Vector2(232,60)
	if rule.effect == "replay":
		node._pose = RealmArt.find("actors",p.class_id)
		node._reflection = RealmArt.crop(node._pose)
		pulse.fx = source.fx
		pulse.kind = source.kind
		pulse.box = source.box
		pulse.area = source.area
		pulse.radius = source.radius
		pulse.visual = source.visual
		pulse.range = source.range
		pulse.shot_speed = source.shot_speed
		pulse.pierce = source.pierce
		pulse.spread = source.spread
		pulse.returning = source.returning
		pulse.launch = source.launch
		pulse.pull = source.pull
		pulse.follow_height = source.follow_height
	else:
		BuildMotion.modify(pulse,source.gear_cast.get("mods",{}))
	node._enter(p.arena,p.arena,p,pulse)
	node.height = 0
	if rule.effect == "replay":
		node.global_position = p.global_position - Vector2(72*p.facing,0)
	elif rule.effect == "dial":
		node._life = rule.power
		node.global_position = node._origin
	else:
		node.facing = 1 if m.global_position.x >= p.global_position.x else -1
		node.global_position = node._anchor
	return node

func _physics_process(delta: float) -> void:
	var p := caster as Player
	if not is_instance_valid(p) or p.arena != arena or p.is_dead() or p.input_locked or is_queued_for_deletion():
		vanish()
		return
	if _pattern == "dial":
		if p.arts.trophies.equipped.get(_piece, {}).get("effect", "") != "dial":
			vanish()
			return
		_clock += delta
		if not p.is_airborne() and ((p.global_position-_origin)/DIAL).length_squared() <= 1.0:
			p.skills.advance_cooldowns_frame()
		queue_redraw()
		if _clock >= _life-0.0001:
			vanish()
		return
	if _index >= _beats:
		vanish()
		return
	_wait -= delta
	if _wait > 0.0001:
		return
	if _pattern == "replay":
		queue_redraw()
		_replay(p)
	else:
		_strike(p)
	_index += 1
	_wait += GAP

func _alive(m: Monster) -> bool:
	return is_instance_valid(m) and not m.is_dead() and m.arena == arena and m.team != caster.team

func _next_foe() -> Monster:
	var best: Monster
	var reach := 456.0
	for e in battle.entities:
		var foe := e as Monster
		if not _alive(foe) or _seen.has(foe.get_instance_id()):
			continue
		var dist := global_position.distance_to(foe.global_position)
		if dist < reach:
			best = foe
			reach = dist
	return best

func _strike(p: Player) -> void:
	match _pattern:
		"track":
			if _alive(_target):
				global_position = _target.global_position
		"line":
			global_position = _anchor + Vector2(158*facing*_index,0)
		"return":
			global_position = _anchor.lerp(_origin,float(_index)/float(_beats-1))
		"flank":
			global_position = _anchor + Vector2(0,(_index-(_beats-1)*0.5)*114)
		"orbit":
			global_position = p.global_position
		"chain":
			if _index > 0:
				_target = _next_foe()
				if _target == null:
					_beats = _index
					return
				global_position = _target.global_position
			if is_instance_valid(_target):
				_seen[_target.get_instance_id()] = true
		"slash":
			if _index > 0:
				facing *= -1
	_flash(global_position)
	_hit()

func _flash(at: Vector2) -> void:
	FxDB.spawn(arena,arena.to_local(at)-Vector2(0,77),_fx,facing)

func _hit() -> void:
	var hit := Hitbox.new(caster,def,self)
	hit.area = def.kind == AttackDef.Kind.FIELD
	hit.once = true
	hitboxes.append(hit)

func _replay(p: Player) -> void:
	# 重演时允许玩家转身重新瞄准，地面技能则留在第一击的落点。
	facing = p.facing
	if not def.fx.is_empty():
		ArtFx.spawn(arena,arena.to_local(p.global_position)-Vector2(0,p.height),def.fx,facing)
	match def.kind:
		AttackDef.Kind.SHOT:
			_flash(p.global_position)
			Projectile.launch(p.get_parent(),arena,p,def)
		AttackDef.Kind.MELEE:
			global_position = p.global_position
			height = p.height
			_flash(def.ground_area().world_rect(global_position,facing).get_center())
			_hit()
		AttackDef.Kind.FIELD:
			def.field_time = 0.43
			def.interval = 1.0
			_flash(_anchor)
			Field.open(arena,p,def,_anchor)

func _draw() -> void:
	if _reflection != null and _index == 0:
		var dir := facing*(-1 if _pose.get("left",false) else 1)
		var factor := float(_pose.height)/_reflection.get_height()
		draw_set_transform(Vector2.ZERO,0,Vector2(dir,1)*factor)
		draw_texture(_reflection,Vector2(-_reflection.get_width()*0.5,-_reflection.get_height()),Color(0.92,0.73,1.65,0.48))
		draw_set_transform(Vector2.ZERO)
	if _pattern != "dial" or _life <= 0:
		return
	draw_set_transform(Vector2.ZERO,0,Vector2(1,DIAL.y/DIAL.x))
	var gold := Color("ffe6a3")
	var copper := Color("653818")
	var t := clampf(_clock/_life,0,1)
	draw_circle(Vector2.ZERO,DIAL.x,Color("50210c58"))
	draw_arc(Vector2.ZERO,DIAL.x,0,TAU,80,copper,8,true)
	draw_arc(Vector2.ZERO,DIAL.x,0,TAU,80,Color("bb8247"),2,true)
	draw_arc(Vector2.ZERO,DIAL.x-25,0,TAU,80,Color("ffd478be"),2,true)
	draw_arc(Vector2.ZERO,DIAL.x,-PI/2,TAU*(1.0-t)-PI/2,80,gold,5,true)
	for i in 24:
		var v := Vector2.from_angle(i*TAU/24.0)
		var tick := v*(DIAL.x-13)
		if i%6 == 0:
			draw_circle(tick,10,copper)
			draw_circle(tick,7,gold)
			draw_circle(tick,4,Color("e58832"))
		else:
			var a := v*(DIAL.x-(20 if i%2 == 0 else 13))
			draw_line(a,v*(DIAL.x-6),copper,5,true)
			draw_line(a,v*(DIAL.x-6),gold,2,true)
	var hand := Vector2.UP.rotated(TAU*t)
	var points := PackedVector2Array([hand*135,hand.orthogonal()*7,-hand*23,-hand.orthogonal()*7])
	draw_colored_polygon(points,gold)
	points.append(points[0])
	draw_polyline(points,copper,2,true)
	draw_circle(Vector2.ZERO,19,copper)
	draw_circle(Vector2.ZERO,15,gold)
	draw_circle(Vector2.ZERO,10,Color("e68b30"))
	draw_set_transform(Vector2.ZERO)
