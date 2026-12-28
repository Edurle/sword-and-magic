class_name ShotClash
extends RefCounted
## 在伤害结算前处理相向交叉，只读真实有效帧。一个主动动作只截一发，穿透弹、回旋刃和射桶不能截。
## 先判同房间、阵营、朝向，再查高低与纵深。先收集再生成击返弹，不在遍历中追加判定。
static func can_cut(arrow: Projectile, p: Player) -> bool:
	return arrow.arena == p.arena and not arrow.is_queued_for_deletion() and not arrow.hitboxes.is_empty() \
		and arrow.caster is Monster and arrow.caster.team != p.team and arrow.scenery == null \
		and not arrow.def.pierce and not arrow.def.returning and not arrow.def.branch and not arrow.hitboxes[0].victims.has(p)

static func crosses(hit: Hitbox, arrow: Projectile) -> bool:
	var body := arrow.hitboxes[0]
	var weapon := hit.carrier
	if weapon.facing == arrow.facing or not hit.overlaps_height(body.height_band()):
		return false
	var area := body.ground.world_rect(arrow.global_position,arrow.facing)
	if body.ground.shape == HitArea.Shape.RECT and hit.ground.shape == HitArea.Shape.RECT:
		return hit.ground.world_rect(weapon.global_position,weapon.facing).intersects(area,true)
	return hit.ground.meets_circle(weapon.global_position,weapon.facing,area.get_center(),minf(area.size.x,area.size.y)*0.5)

static func resolve(battle: BattleSpace) -> void:
	var arrows: Array[Projectile] = []
	for h in battle.hazards:
		if h is Strike:
			h.sync_contact()
		elif h is Projectile and h.caster is Monster and not h.hitboxes.is_empty():
			arrows.append(h)
	if arrows.is_empty():
		return
	var cfg := SkillDB.counter_rules()
	if cfg.is_empty():
		return
	var returns := []
	for h in battle.hazards:
		if not h.caster is Player or h.hitboxes.is_empty() or not (h is Strike or h is Projectile):
			continue
		var p := h.caster as Player
		var hit := h.hitboxes[0]
		if h.arena != p.arena or not Counterplay.direct(p,hit) or hit.action.cut:
			continue
		for arrow in arrows:
			if not can_cut(arrow,p) or not crosses(hit,arrow):
				continue
			hit.action.cut = true
			var hard := Counterplay.strong(hit.def)
			var pos := arrow.global_position
			var band := arrow.hitboxes[0].height_band()
			var z := (band.x+band.y)*0.5
			if hard:
				returns.append([p,pos,z,-arrow.facing,-arrow._slope])
			arrow.vanish()
			if h is Projectile and (hard or not hit.def.pierce):
				h.vanish()
			p.apply_hitstop(cfg.pause)
			p.counter.noted.emit("Shot returned" if hard else "Shot cut",pos-Vector2(0,z),arrow.caster.display_name,0,0)
			break
	for row: Array in returns:
		_send_back(row[0],row[1],row[2],row[3],row[4],cfg)

## 从相交点沿来路直飞。新弹只归玩家，原怪物的毒、控制、穿透和目标记录均不带回。
static func _send_back(p: Player, at: Vector2, z: float, facing: int, slope: float, cfg: Dictionary) -> void:
	var def := AttackDef.make({"kind":AttackDef.Kind.SHOT,"branch":true,"returned":true,
		"box":Rect2(-22,maxf(0,z-23),44,46),"area":HitArea.rect(-22,-15,44,30),"follow_height":false,
		"damage":int(cfg.return_damage),"shot_speed":cfg.return_speed,"range":cfg.return_range,
		"hitstop":0.0,"knockback":135,"stun":cfg.stagger,"fx_color":Color("ffe18e"),"pierce":false})
	var shot := Projectile.launch(p.get_parent(),p.arena,p,def)
	shot.facing = facing
	shot.global_position = at
	shot.height = 0.0
	shot._origin = at
	shot._slope = slope
