extends "res://tests/harness.gd"
## 测试的主题之一: 怪物表 / 刷什么怪 / 小弟 / 不走的怪 / 怪物的招和属性的附加效果。
## 共用的辅助函数在 tests/harness.gd(这个文件继承它); 新加的测试写在这里, 再到 tests/run_tests.gd 的 SUITE 里登记。

# ---------------------------------------------------------------- 不走的怪(任务 76): 探针
## 任务 76 用的怪物(探针, 加在真的怪物表后面, 只在内存里; 测完 MonsterDB._reset() 再 ensure_loaded() 读回真的)。
## 都拿史莱姆的画面(小弟 / 召唤物是它们自己的占位场景)、生命 300; 普攻向前 160 + 受击圆 32 = 192 够得着, 纵深是默认的一格(+-32, 加受击圆 32 = 64):
##   t_rooted     不走的(ai.walk = false): 移速 240, 攻击距离 200
##   t_strider    同 t_rooted, 没有 ai 块(会走: 对照)
##   t_slowpoke   同 t_rooted, 没有 ai 块、移速 0(光把移速写成 0: 挪不动, 但照老规矩占着站位不去)
##   t_shy        不走的, 追击范围只有 120(人物离远了 = 没有要追的): 这时候也不游走
##   t_rover      同 t_shy, 没有 ai 块(人物离远了随机游走: 对照)
##   t_poker      不走、没有普攻, 只有一招纵深 +-4 的近身技能 Poke(range [0, 200]): 够得着才放
##   t_turret     不走 + keep_distance 300, 只有飞行物 Bolt: 被逼得再近也不退
##   t_archer     同 t_turret, 没有 ai 块(被逼近了往后退: 对照)
##   t_herder     不走、没有普攻, 只有一招召小弟的 Brood(不打人, 不用够得着): 人物离多远都出得了
##   t_sprout     不走的小弟(underling): 召出来站在哪儿就守在哪儿, 不追人物
##   t_veggie     不走的召唤物(ally): 不追怪、不跟着人物走
##   t_gopher     同 t_veggie, 没有 ai 块(追得到处的怪 / 跟着人物走: 对照)
func _still_probes() -> Array:
	var slime := "res://scenes/slime.tscn"
	var chop := {"box": [0, 0, 160, 80], "damage": 3, "knockback": 0}
	var bolt := {"name": "Bolt", "cooldown": 5, "range": [0, 900], "weight": 5, "hits": [{"kind": "shot", "from": 0.1, "speed": 600, "range": 900, "box": [0, 0, 50, 60], "damage": 3}]}
	return [
		{"id": "t_rooted", "name": "T Rooted", "scene": slime, "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 200, "ai": {"walk": false}, "attack": chop},
		{"id": "t_strider", "name": "T Strider", "scene": slime, "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 200, "attack": chop},
		{"id": "t_slowpoke", "name": "T Slowpoke", "scene": slime, "hp": 300, "cost": 10, "attack_range": 200, "attack": chop},
		{"id": "t_shy", "name": "T Shy", "scene": slime, "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 200, "aggro_range": 120, "ai": {"walk": false}, "attack": chop},
		{"id": "t_rover", "name": "T Rover", "scene": slime, "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 200, "aggro_range": 120, "attack": chop},
		{"id": "t_poker", "name": "T Poker", "scene": slime, "hp": 300, "cost": 10, "move_speed": 240, "ai": {"walk": false},
			"skills": [{"name": "Poke", "cooldown": 5, "range": [0, 200], "weight": 1, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 160, 80], "area": {"rect": [0, -4, 160, 8]}, "damage": 3, "knockback": 0}]}]},
		{"id": "t_turret", "name": "T Turret", "scene": slime, "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 300, "keep_distance": 300, "ai": {"walk": false}, "skills": [bolt]},
		{"id": "t_archer", "name": "T Archer", "scene": slime, "hp": 300, "cost": 10, "move_speed": 240, "attack_range": 300, "keep_distance": 300, "skills": [bolt]},
		{"id": "t_herder", "name": "T Herder", "scene": slime, "hp": 300, "cost": 10, "ai": {"walk": false},
			"skills": [{"name": "Brood", "cooldown": 5, "duration": 0.5, "hits": [{"kind": "summon", "from": 0.2, "monster": "t_sprout"}]}]},
		{"id": "t_sprout", "name": "T Sprout", "underling": true, "scene": "res://scenes/underling.tscn", "hp": 40, "scale": 0.7, "move_speed": 220, "attack_range": 170, "ai": {"walk": false}, "attack": chop},
		{"id": "t_veggie", "name": "T Veggie", "ally": true, "scene": "res://scenes/summon.tscn", "hp": 40, "move_speed": 220, "attack_range": 170, "ai": {"walk": false}, "attack": chop},
		{"id": "t_gopher", "name": "T Gopher", "ally": true, "scene": "res://scenes/summon.tscn", "hp": 40, "move_speed": 220, "attack_range": 170, "attack": chop},
	]

## 真的怪物表 + 不走的怪的探针(只在内存里, 不写盘)。用完 MonsterDB._reset() 再 ensure_loaded()
func _use_still_probes() -> void:
	MonsterDB.ensure_loaded()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	data["monsters"].append_array(_still_probes())
	MonsterDB._reset()
	MonsterDB._parse(data)
	MonsterDB._loaded = true

# ---------------------------------------------------------------- 不走的怪: 配置
## 不走的怪的配置(任务 76): 怪物表一种怪自己的 ai 块里的 walk——读法 / 默认 / 校验; 顶层的 ai 块没有这一项; 真的怪物表里没有一种写了它
func _test_still_config() -> void:
	MonsterDB.ensure_loaded()
	WorldDB.ensure_loaded()
	SkillDB.ensure_loaded()
	QuestDB.ensure_loaded()
	AchievementDB.ensure_loaded()
	# 真表: 一种都没写——都会走, 画面是 plant 的那几种也是(走不走是 ai 的事, 不看画面; 这里只做机制, 真表不动)
	var unset := 0
	var plants: Array = []
	for id in MonsterDB.ids():
		var d: MonsterDef = MonsterDB.monster(id)
		unset += 1 if d.walk == -1 else 0
		if str(d.picture.get("motion", "ground")) == "plant":
			plants.append(id)
	var walking_plants := 0
	for id in plants:
		walking_plants += 1 if MonsterDB.monster(id).move_speed > 0.0 else 0
	_check(MonsterDB.errors.is_empty() and not plants.is_empty() and unset == MonsterDB.ids().size() and walking_plants == plants.size(),
		"STILL CONFIG: the real table is clean and no kind writes ai.walk - every one of the %d kinds walks, the %d drawn as rooted plants included (they still carry a move speed; whether they stop walking is content, not done here)  %s" % [MonsterDB.ids().size(), plants.size(), str(MonsterDB.errors)])

	# 一份只有一种怪(T One)的表: own = 那一种怪自己的 ai 块(不写传 null), top = 顶层的 ai 块。返回报了几条
	var feed := func(own, top) -> int:
		var md := {"monsters": [{"id": "t_one", "name": "T One", "scene": "res://scenes/slime.tscn", "hp": 30, "cost": 10, "attack": {"box": [0, 0, 100, 80]}}]}
		if own != null:
			md["monsters"][0]["ai"] = own
		if top != null:
			md["ai"] = top
		MonsterDB._reset()
		MonsterDB._parse(md)
		MonsterDB._loaded = true
		return MonsterDB.errors.size()
	# 生成一只问它走不走(不在场景树里, 问完放掉)
	var walker_of := func(id: String) -> bool:
		var m: Monster = MonsterDB.spawn(id)
		var w := m.walks()
		m.free()
		return w
	var n0: int = feed.call({}, null)
	var one := MonsterDB.monster("t_one")
	var n0_walk: bool = bool(walker_of.call("t_one"))
	_check(n0 == 0 and one.walk == -1 and n0_walk, "STILL CONFIG: an ai block without walk (or no ai block at all) leaves it unset - the monster walks  [%d errors]" % n0)
	var n1: int = feed.call({"walk": false, "posts": false, "flank": false}, null)
	one = MonsterDB.monster("t_one")
	var n1_walk: bool = bool(walker_of.call("t_one"))
	_check(n1 == 0 and one.walk == 0 and not n1_walk and one.posts == 0 and one.flank == 0,
		"STILL CONFIG: ai.walk = false reads in - a monster that does not walk; posts / flank in the same block still read  [%d errors]" % n1)
	var n2: int = feed.call({"walk": true}, null)
	var n2_walk: bool = bool(walker_of.call("t_one"))
	_check(n2 == 0 and MonsterDB.monster("t_one").walk == 1 and n2_walk, "STILL CONFIG: … and walk: true is written down as walking, the same as not writing it  [%d errors]" % n2)

	# 写坏了的: 每处只报一条、当没写(还是走), 同一块里写对了的不受影响
	var bad := [
		[{"walk": "no"}, -1, "walk written as text"],
		[{"walk": 0}, -1, "walk written as 0"],
		[{"walk": 1}, -1, "walk written as 1"],
		[{"walk": "false", "posts": false}, 0, "a bad walk next to a good posts"],
	]
	var all_bad := true
	var notes: Array = []
	for c: Array in bad:
		var n: int = feed.call(c[0], null)
		var o := MonsterDB.monster("t_one")
		var still_walks: bool = bool(walker_of.call("t_one"))
		var ok: bool = n == 1 and _reports(MonsterDB.errors, "ai.walk 只能是 true / false") and o.walk == -1 and still_walks and o.posts == c[1]
		all_bad = all_bad and ok
		if not ok:
			notes.append("%s: %d errors, walk %d posts %d" % [c[2], n, o.walk, o.posts])
	_check(all_bad, "STILL CONFIG: each mistake reports exactly one line and leaves walk unset - the monster walks; a good switch beside it is kept (%d cases)  %s" % [bad.size(), str(notes)])
	var n3: int = feed.call(5, null)
	var n3_ok: bool = n3 == 1 and _reports(MonsterDB.errors, "的 ai 不是一个对象") and MonsterDB.monster("t_one").walk == -1
	var n4: int = feed.call({"stride": false}, null)
	var n4_ok: bool = n4 == 1 and _reports(MonsterDB.errors, "里有不认识的字段 'stride'") and MonsterDB.monster("t_one").walk == -1 and bool(walker_of.call("t_one"))
	_check(n3_ok and n4_ok, "STILL CONFIG: a monster's ai block that is not an object, or that holds an unknown key, is reported as before and nothing is written  [%d %d]" % [n3, n4])
	# 顶层的 ai 块没有这一项(它是每一种怪自己的事): 写在那儿的是不认识的字段(报一条), 怪照旧走、别的全局规矩照旧读
	var n5: int = feed.call(null, {"walk": false, "posts": false})
	var n5_ok: bool = n5 == 1 and _reports(MonsterDB.errors, "ai 里有不认识的字段 'walk'") and not MonsterDB.ai_posts() and bool(walker_of.call("t_one"))
	_check(n5_ok, "STILL CONFIG: the top-level ai block takes no walk - written there it is an unknown key (one line), the monsters still walk and the rest of the block reads  [%d errors]" % n5)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and MonsterDB.monster("slime").walk == -1 and not MonsterDB.has("t_one"), "STILL CONFIG: the real monster table is back")
	# 公开的函数自己读表(文件头的规矩): _reset() 之后直接问, 给的是真表里的值, 不是上一份探针留下的(posts = false 那一份)
	var asks: Array[Callable] = [MonsterDB.ai_posts, MonsterDB.ai_flank, MonsterDB.ai_row_gap, MonsterDB.ai_rows, MonsterDB.ai_dodge]
	var lazy: Array = []   # 每一个都是 _reset() 之后单独问的(别让前一个替它读了表): 问过的那一下表是读进来了的, 给的也就是真表里的值
	for ask: Callable in asks:
		MonsterDB._reset()
		var value: Variant = ask.call()
		lazy.append([MonsterDB._loaded, value])
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	var loaded: Array = []
	for ask: Callable in asks:
		loaded.append([true, ask.call()])
	_check(lazy == loaded and MonsterDB.errors.is_empty(),
		"AI CONFIG: the ai accessors load the table themselves - asked right after a reset each one has read it and gives the real config's value, not what an earlier probe left  [%s]" % str(lazy))

# ---------------------------------------------------------------- 不走的怪: 规则
## 不走的怪的规则(任务 76, 怪物表自己的 ai.walk = false): 不追、不游走、不占站位(也不挡别的怪占)、远程的不退; 目标在追击范围里就朝着它, 有一招够得着才出——
## 出手的那一刻一步没挪, 出招的条件同别的怪; 挨打的击退照旧; 只会召小弟的站在哪儿都出得了; 不走的小弟 / 召唤物不追人、不跟着主人。
## 人物站在 (640, 464) = 场地纵深的正中
func _test_still_rules() -> void:
	var p := Vector2(640.0, 464.0)
	var main := await _spawn_main()
	var player := _player(main)
	player.max_hp = 5000
	player.hp = 5000
	_use_still_probes()
	var bare := Monster.new()   # 没套表里数据的(测试里手搭的): 当它会走
	var bare_walks: bool = bare.walks()
	bare.free()
	_check(MonsterDB.errors.is_empty() and bare_walks, "STILL RULES: the probe monsters load clean; a monster with no table row behind it counts as walking  %s" % str(MonsterDB.errors))
	_pacify(main)
	_ai_park(player, p)
	await _step(1)
	var room := _room(main)
	var world := room.world
	var knock := AttackDef.make({"damage": 3, "launch": 0.0, "down": 0.0, "stun": 0.2, "knockback": 0.0, "hitstop": 0.0})

	# ---- 不追: 人物在它左上(横向 300、纵深 100), 普攻够不着——站在刷出来的地方不动, 不占站位, 朝着人物站着(不是走路的动作)
	var rooted := _ai_spawn(main, "t_rooted", p + Vector2(300.0, 100.0))
	await _step(2)
	var born: Vector2 = rooted.global_position
	var drift := 0.0
	for i in 60:
		await _step(1)
		drift = maxf(drift, rooted.global_position.distance_to(born))
	_check(drift == 0.0 and rooted.velocity == Vector2.ZERO and rooted.state == Entity.State.IDLE and rooted._post == Monster.NO_POST and rooted.facing == -1
		and rooted.anim.animation == &"idle" and not rooted.walks(),
		"STILL RULES: a monster that does not walk stays exactly where it was put while the player is out of its moves' reach - no post taken, standing idle, turned towards the player  [drift %.2f, post %d]" % [drift, rooted._post])

	# ---- 不挡别的怪占站位: 会走的从另一边来, 照旧占"人物的行"(它没占); 光把移速写成 0 的那种会占着一个偏掉的站位不去(所以要有这个开关)
	var strider := _ai_spawn(main, "t_strider", p + Vector2(300.0, -100.0))
	var settled := await _ai_settled(strider)
	var slowpoke := _ai_spawn(main, "t_slowpoke", p + Vector2(-300.0, 100.0))
	await _step(4)
	var slow_born: Vector2 = slowpoke.global_position
	await _step(30)
	_check(settled and strider._post == Monster.ON_ROW and strider.global_position.distance_to(p + Vector2(300.0, -100.0)) > 100.0
		and rooted.global_position == born and rooted._post == Monster.NO_POST and slowpoke._post > Monster.ON_ROW and slowpoke.global_position == slow_born and slowpoke.velocity == Vector2.ZERO,
		"STILL RULES: it does not take a post, so it does not keep others from them - a walker arriving after it still gets the target's line; a monster with only its move speed at 0 does hold a post without ever going there  [walker's post %d, speed-0 monster's post %d]" % [strider._post, slowpoke._post])

	# ---- 够得着就出: 人物站到它的左下(横向 150、纵深 60)——普攻(向前 192、纵深 64)够得着了, 当场出手, 出手的那一刻一步没挪; 出完还站在原地
	strider.queue_free()
	slowpoke.queue_free()
	await _step(1)
	_ai_park(player, born + Vector2(-150.0, -60.0))
	rooted._cooldown = 0.0
	var struck_at := Vector2.INF
	var struck := false
	for i in 30:
		await _step(1)
		if rooted.state == Entity.State.ATTACK:
			struck = true
			struck_at = rooted.global_position
			break
	_check(struck and struck_at == born and rooted.facing == -1 and rooted.attack_def == rooted.attack,
		"STILL RULES: the player stepping into its reach makes it strike at once - its own basic attack, launched from the very spot it stands on  [struck %s]" % str(struck))
	await _step(40)
	_check(rooted.global_position == born and rooted.state == Entity.State.IDLE and rooted._post == Monster.NO_POST and rooted.facing == -1,
		"STILL RULES: … the move over, it is still on its own spot, turned towards the player, waiting for the next opening")
	# 人物换了边(右上: 横向 220、纵深 100, 够不着): 朝着人物转过去, 还是不挪
	_ai_park(player, born + Vector2(220.0, -100.0))
	await _step(3)
	_check(rooted.facing == 1 and rooted.global_position == born and rooted.state == Entity.State.IDLE and rooted.velocity == Vector2.ZERO,
		"STILL RULES: … the player going round to its other side only turns it - it faces that way and still does not budge")

	# ---- 没有要追的(人物离得比它的追击范围远)也不游走; 会走的同一种这时候随机逛
	rooted.queue_free()
	await _step(1)
	_ai_park(player, p)
	seed(760176)
	#      (两种都摆进场地的里边: 贴着墙摆的会被"包围盒留在地面内"夹一下——史莱姆的动画一压扁一弹起, 框一帧宽一帧窄)
	var shy := _ai_spawn(main, "t_shy", p + Vector2(430.0, 100.0))
	var rover := _ai_spawn(main, "t_rover", p + Vector2(-430.0, 60.0))
	await _step(2)
	var shy_born: Vector2 = shy.global_position
	var rover_born: Vector2 = rover.global_position
	var shy_drift := 0.0
	var rover_drift := 0.0
	for i in 150:
		await _step(1)
		shy_drift = maxf(shy_drift, shy.global_position.distance_to(shy_born))
		rover_drift = maxf(rover_drift, rover.global_position.distance_to(rover_born))
	_check(shy_drift == 0.0 and shy.velocity == Vector2.ZERO and shy.state == Entity.State.IDLE and shy._post == Monster.NO_POST and shy.facing == 1 and rover_drift > 50.0,
		"STILL RULES: with the player farther off than its aggro range it has nobody to hunt - and it does not wander or even turn that way: rooted to the spot, idle, still facing where it was put; the same monster that walks roams about meanwhile (it drifted %.0f)  [drift %.2f]" % [rover_drift, shy_drift])

	# ---- 远程的不退: 被逼到 keep_distance 的一成(80 < 300)也站在原地放飞行物; 会走的同一种这时候往后退
	shy.queue_free()
	rover.queue_free()
	await _step(1)
	_ai_park(player, p)
	var turret := _ai_spawn(main, "t_turret", p + Vector2(80.0, 0.0))
	turret._cooldown = 0.0
	await _step(2)
	var turret_born: Vector2 = turret.global_position
	var turret_drift := 0.0
	var fired := false
	for i in 90:
		await _step(1)
		turret_drift = maxf(turret_drift, turret.global_position.distance_to(turret_born))
		fired = fired or turret.state == Entity.State.ATTACK
	_check(turret_drift == 0.0 and fired and turret._post == Monster.NO_POST and turret.global_position == turret_born,
		"STILL RULES: a ranged monster that does not walk stands its ground even with the player a quarter of its keep_distance away - no backing off, no post; it fires where it stands  [drift %.2f, fired %s]" % [turret_drift, str(fired)])
	turret.queue_free()
	await _step(1)
	_ai_park(player, p)
	var archer := _ai_spawn(main, "t_archer", p + Vector2(80.0, 0.0))
	archer._cooldown = 99.0
	var backed := false
	for i in 60:
		await _step(1)
		backed = backed or (archer.velocity != Vector2.ZERO and archer.global_position.x > p.x + 100.0)
	_check(backed, "STILL RULES: … while the same ranged monster that walks backs out of it, as before")

	# ---- 只靠技能的: 够得着(横向 150、纵深 20, 技能的纵深够到 36)当场放; 纵深拉开到 100 就放不了, 也不凑过去
	archer.queue_free()
	await _step(1)
	_ai_park(player, p + Vector2(150.0, 20.0))
	var poker := _ai_spawn(main, "t_poker", p)
	poker._cooldown = 0.0
	await _step(2)
	var poke_born: Vector2 = poker.global_position
	var casted := false
	for i in 30:
		await _step(1)
		casted = casted or (poker.state == Entity.State.ATTACK and poker.attack_def == poker.skills[0])
	_check(casted and poker.global_position == poke_born and poker.facing == 1 and poker.attack == null,
		"STILL RULES: one that fights with a skill alone casts it where it stands as soon as the skill's narrow depth reaches the player  [casted %s]" % str(casted))
	await _until(func() -> bool: return poker.state != Entity.State.ATTACK, 60)
	_ai_park(player, p + Vector2(150.0, 100.0))
	poker._skill_cooldowns[0] = 0.0
	poker._cooldown = 0.0
	var again := false
	for i in 60:
		await _step(1)
		again = again or poker.state == Entity.State.ATTACK
	_check(not again and poker.global_position == poke_born and poker.velocity == Vector2.ZERO and poker.state == Entity.State.IDLE,
		"STILL RULES: … a hundred pixels off its line the skill cannot reach, and it does not step over to line up - it waits on the spot")

	# ---- 只会召小弟的: 不用够得着, 人物离 400 多远也当场出, 出完站在原地; 召出来的小弟也是不走的——站在召出来的地方, 不去追那么远的人物
	poker.queue_free()
	await _step(1)
	_ai_park(player, p)
	var herder := _ai_spawn(main, "t_herder", p + Vector2(420.0, 100.0))
	herder._cooldown = 0.0
	await _step(2)
	var herder_born: Vector2 = herder.global_position
	var called := await _until(func() -> bool: return herder.living_underlings().size() == 1, 40)
	var sprout: Underling = herder.living_underlings()[0] if called else null
	var sprout_born: Vector2 = sprout.global_position if sprout != null else Vector2.INF
	var sprout_drift := 0.0
	for i in 60:
		await _step(1)
		if sprout != null:
			sprout_drift = maxf(sprout_drift, sprout.global_position.distance_to(sprout_born))
	_check(called and sprout != null and herder.global_position == herder_born and herder.state != Entity.State.ATTACK and herder._post == Monster.NO_POST and not sprout.walks()
		and sprout_drift == 0.0 and sprout.velocity == Vector2.ZERO and sprout._post == Monster.NO_POST and sprout.state != Entity.State.ATTACK
		and sprout.global_position.distance_to(herder_born) < 200.0,
		"STILL RULES: a monster whose only move summons needs no reach - 430 px off it calls at once where it stands, and the underling it calls does not walk either: it keeps the spot it was called to (within 200 of its master) instead of setting off after the player  [drift %.2f]" % sprout_drift)

	# ---- 不走的召唤物不追怪、不跟着主人走: 房间里的怪先挪到场地另一头(离它 900 多), Veggie 站在离人物 470 的地方(会走的召唤物离主人超过 247 就跟上来, 或者去追最近的怪)
	herder.queue_free()
	if sprout != null:
		sprout.queue_free()
	await _step(1)
	_ai_park(player, p)
	for m in room.monsters:
		if is_instance_valid(m) and not m.is_dead():
			m.global_position = _at(main, Vector2(150.0, 360.0))
	await _step(1)
	var far := _at(main, Vector2(1100.0, 560.0))
	var veggie := MonsterDB.spawn("t_veggie") as Summon
	veggie.master = player
	veggie.team = Entity.Team.PLAYER
	veggie.arena = room.arena
	world.add_child(veggie)
	veggie.global_position = far
	await _step(2)
	var veggie_born: Vector2 = veggie.global_position
	var veggie_drift := 0.0
	for i in 60:
		await _step(1)
		veggie_drift = maxf(veggie_drift, veggie.global_position.distance_to(veggie_born))
	var veggie_far: bool = veggie.global_position.distance_to(player.global_position) > 400.0
	var veggie_ok: bool = veggie != null and not veggie.walks() and veggie_drift == 0.0 and veggie_far   # 放掉之前问: 释放了的节点不能再摸
	veggie.queue_free()
	var gopher := MonsterDB.spawn("t_gopher") as Summon
	gopher.master = player
	gopher.team = Entity.Team.PLAYER
	gopher.arena = room.arena
	world.add_child(gopher)
	gopher.global_position = far
	var gopher_drift := 0.0
	for i in 60:
		await _step(1)
		gopher_drift = maxf(gopher_drift, gopher.global_position.distance_to(far))
	_check(veggie_ok and gopher_drift > 50.0,
		"STILL RULES: a character's summon written not to walk keeps its ground too - 470 from its master and with monsters across the room it neither follows nor hunts; the same summon that walks is off at once (it drifted %.0f)  [drift %.2f]" % [gopher_drift, veggie_drift])

	# ---- 挨打的击退照旧: 被人物的一下推开四十多像素, 站定之后就停在新地方(不走回去)
	gopher.queue_free()
	await _step(1)
	_ai_park(player, p)
	var shoved := _ai_spawn(main, "t_rooted", p + Vector2(200.0, 0.0))
	await _step(2)
	var shove_born: Vector2 = shoved.global_position
	shoved.take_hit(player, Hitbox.new(player, AttackDef.make({"damage": 1, "knockback": 600.0, "hitstop": 0.0, "stun": 0.2, "launch": 0.0, "down": 0.0})))
	var farthest := 0.0
	for i in 40:
		await _step(1)
		farthest = maxf(farthest, shoved.global_position.x - shove_born.x)
	var rest: Vector2 = shoved.global_position
	await _step(30)
	_check(farthest > 30.0 and shoved.global_position == rest and rest.x > shove_born.x + 20.0 and shoved.velocity == Vector2.ZERO and shoved.state == Entity.State.IDLE,
		"STILL RULES: hits still shove it - knocked away from the player (%.0f px), then it stands where it came to rest instead of walking back" % farthest)

	await _drop(main)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and not MonsterDB.has("t_rooted"), "STILL RULES: the real monster table is back after the probes")

# ---------------------------------------------------------------- 悬空的怪掉到地上(任务 76)
## 悬空的怪掉到地上(任务 76): 一张图的 fly 悬着的怪被打倒 / 死了, 画面掉到地上再躺下(被挑飞在半空的时候就不悬了), 起身升回去——画面和受击框一起挪,
## 高度有自己的钟(动作直接跳到末尾的——被挑飞落地的——画面照样用 0.5 秒掉下去); 倒地期间受击框从地面一直盖到悬空时的上沿: 悬着时够得着它的照旧,
## 只扫脚边的矮招现在也够得着。写了 bounds 的框照旧、不悬空的(地上的一张图 / 精灵图)一切照旧
func _test_hover_rules() -> void:
	MonsterDB.ensure_loaded()
	# --- 手搭的一个(不在场景里, 同 _test_picture_anim 的 fly): 整幅 300 x 200, 不透明的一块 150 x 200, 悬 110
	var img := Image.create(600, 400, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 0, 300, 400), Color(1.0, 1.0, 1.0, 1.0))
	var tex := ImageTexture.create_from_image(img)
	var host := Node2D.new()
	add_child(host)
	var spec := {"path": "probe", "texture": tex, "scale": Vector2(0.5, 0.5), "offset": Vector2.ZERO, "flip": false, "motion": "fly", "lift": 110.0}
	var fly := PictureAnim.create(host, spec)
	var walk_spec: Dictionary = spec.duplicate(true)
	walk_spec["motion"] = "ground"
	walk_spec["lift"] = 0.0
	var walker := PictureAnim.create(host, walk_spec)
	if fly == null or walker == null:
		_check(false, "HOVER: the hand-built pictures build - the rest of this test needs them")
		host.free()
		return
	var in_air := Rect2(-150, -310, 150, 200)
	var on_ground := Rect2(-150, -200, 150, 200)
	_check(fly.hover_height() == 110.0 and fly.lift_now() == 110.0 and walker.hover_height() == 0.0 and walker.lift_now() == 0.0 and EntityAnim.new().hover_height() == 0.0,
		"HOVER: a flyer's box hovers its lift, a walker's - and any other picture's - 0")
	# 打倒: 姿势走到哪儿不管画面的高度——它自己的钟走 0.5 秒掉到地上(先快后慢), 受击框跟着
	fly.play(&"down")
	fly.set_progress(0.5)
	var half_pose: bool = is_equal_approx(fly.pose.rotation, -deg_to_rad(63.75)) and fly.lift_now() == 110.0 and fly.mirror.position == Vector2(0.0, -110.0) and fly.rest_bounds() == in_air
	fly.step(0.25)
	var quarter: bool = is_equal_approx(fly.lift_now(), 27.5) and is_equal_approx(fly.mirror.position.y, -27.5) and is_equal_approx(fly.rest_bounds().position.y, -227.5) and fly.rest_bounds().size == Vector2(150.0, 200.0)
	fly.step(0.25)
	var landed: bool = fly.lift_now() == 0.0 and fly.mirror.position == Vector2.ZERO and fly.rest_bounds() == on_ground
	fly.step(1.0)
	var corner: bool = is_equal_approx(fly.pose.rotation, -deg_to_rad(85.0)) and absf(fly.pose.position.y + 150.0 * sin(deg_to_rad(85.0))) < 0.001
	_check(half_pose and quarter and landed and corner and fly.lift_now() == 0.0 and fly.rest_bounds() == on_ground,
		"HOVER: knocked down, the picture sinks to the ground on its own clock - still up while the pose is half way over, a quarter of its lift left after 0.25 s (fast first), on the ground with its box at 0.5 s, lying flat with its low corner kept on the ground like any walker's; stepping on changes nothing")
	# 底角不沉到地面以下: 姿势转到 63.75 度、自己还悬着 110 的那一刻——垫不够的那一截(150 x sin 63.75 度 - 110)才抬; 悬着的时候出招(前倾 12 度)一点都不用抬
	fly.play(&"get_up")
	fly.step(0.45)
	fly.play(&"down")
	fly.set_progress(0.5)
	var padded: bool = absf(fly.pose.position.y + (150.0 * sin(deg_to_rad(63.75)) - 110.0)) < 0.001
	fly.play(&"get_up")
	fly.step(0.45)
	fly.play(&"attack")
	fly.set_progress(0.5)
	_check(padded and fly.pose.position.y == 0.0, "HOVER: … a tipped picture is lifted only by what its own hover does not cover - half way over while still up in the air that is 24.5 here, and a move's 12-degree lean while hovering needs nothing")
	# 被挑飞落地的(动作直接跳到末尾): 躺平是一瞬间, 掉下来还是要 0.5 秒——动作播完了钟也接着走
	fly.play(&"get_up")
	fly.step(0.45)
	var risen: bool = fly.lift_now() == 110.0 and fly.rest_bounds() == in_air and is_equal_approx(fly.pose.rotation, 0.0)
	fly.play(&"down")
	fly.set_progress(1.0)
	var flat_at_once: bool = is_equal_approx(fly.pose.rotation, -deg_to_rad(85.0)) and is_equal_approx(fly.progress(), 1.0) and fly.lift_now() == 110.0
	fly.step(0.25)
	var sinking: bool = is_equal_approx(fly.lift_now(), 27.5)
	fly.step(0.25)
	_check(risen and flat_at_once and sinking and fly.lift_now() == 0.0 and fly.rest_bounds() == on_ground,
		"HOVER: … a body thrown to the ground is laid flat at once but still takes its 0.5 s to come down - the picture's clock runs on after the action has ended (getting up before that had lifted it and its box back to 110)")
	# 起身: 0.45 秒升回 110(同起身的动作一样长), 受击框跟着回去
	fly.play(&"get_up")
	var still_down: bool = fly.lift_now() == 0.0
	fly.step(0.225)
	var half_up: bool = absf(fly.lift_now() - 82.5) < 0.001
	fly.step(0.225)
	_check(still_down and half_up and fly.lift_now() == 110.0 and fly.mirror.position == Vector2(0.0, -110.0) and fly.rest_bounds() == in_air,
		"HOVER: getting up lifts the picture back over the 0.45 s of the get-up action - three quarters of the way up half way through - and the box hangs 110 above the foot again")
	# 半路换了主意不跳: 掉到一半改成起身, 从停下的地方接着升
	fly.play(&"down")
	fly.step(0.125)
	var part: float = fly.lift_now()
	fly.play(&"get_up")
	var no_jump: bool = fly.lift_now() == part
	fly.step(0.45)
	_check(absf(part - 61.875) < 0.001 and no_jump and fly.lift_now() == 110.0, "HOVER: … changing its mind half way down does not jump - it rises from where it stopped (%.3f) to 110" % part)
	# 顿帧: step 不进来, 钟也停
	fly.play(&"down")
	fly.pause()
	fly.step(0.5)
	var held: bool = fly.lift_now() == 110.0
	fly.resume()
	fly.step(0.5)
	_check(held and fly.lift_now() == 0.0, "HOVER: … hitstop holds that clock too - paused it stays up, resumed it comes down")
	# 死了: 一样掉到地上(用 0.5 秒, 比 0.6 秒的死亡动作短), 播完了停在地上
	fly.play(&"get_up")
	fly.step(0.45)
	fly.play(&"dead")
	fly.step(0.25)
	var dying: bool = is_equal_approx(fly.lift_now(), 27.5)
	fly.step(0.6)
	_check(dying and fly.lift_now() == 0.0 and fly.rest_bounds() == on_ground and is_equal_approx(fly.progress(), 1.0), "HOVER: … a dead one comes down the same way while its last action plays, and lies on the ground")
	# 地上的: 高度一直是 0
	walker.play(&"down")
	walker.set_progress(1.0)
	walker.step(1.0)
	var walk_down: bool = walker.lift_now() == 0.0 and walker.mirror.position == Vector2.ZERO and walker.rest_bounds() == on_ground
	walker.play(&"get_up")
	walker.step(0.5)
	_check(walk_down and walker.lift_now() == 0.0 and walker.mirror.position == Vector2.ZERO, "HOVER: … a picture that never hovered never moves in height")
	host.free()

	# --- 真的怪(毒粉蝶: 悬 110, 不透明的一块 220 x 135): 打倒 -> 掉到地上 -> 起身升回去; 倒地期间受击框从地面盖到悬空时的上沿
	var main := await _spawn_main()
	var battle: BattleSpace = main.get_node("Battle")
	var player := _player(main)
	player.max_hp = 5000
	player.hp = 5000
	_pacify(main)
	var moth := _spawn_monster(main, "spore_moth", Vector2(560.0, 464.0))
	player.global_position = _at(main, Vector2(400.0, 464.0))
	player.facing = 1
	await _step(3)
	if not moth.anim.is_picture():
		_check(false, "HOVER RULES: the moth wears its picture - the rest of this test needs it")
		await _drop(main)
		return
	var m: PictureAnim = moth.anim
	var foot: Vector2 = moth.global_position
	var h: float = moth.bounds.size.y
	var low := Hitbox.new(player, AttackDef.make({"box": Rect2(0.0, 0.0, 340.0, 60.0), "hitstop": 0.0, "knockback": 0.0, "stun": 0.0}))
	var high := Hitbox.new(player, AttackDef.make({"box": Rect2(0.0, 150.0, 340.0, 150.0), "hitstop": 0.0, "knockback": 0.0, "stun": 0.0}))
	var knock := AttackDef.make({"damage": 3, "launch": 0.0, "down": 2.0, "stun": 0.2, "knockback": 0.0, "hitstop": 0.0})
	_check(m.lift_now() == 110.0 and m.hover_height() == 110.0 and moth.body_band().is_equal_approx(Vector2(110.0, 110.0 + h)) and not low.reaches(moth) and high.reaches(moth) and absf(h - 135.0) < 2.0,
		"HOVER RULES: hovering, the moth's body is 110 ~ %.0f - a low sweep (0 ~ 60) passes under it, a high one (150 ~ 300) reaches it" % (110.0 + h))
	# 打倒(不挑飞): 当场倒下。框从第一帧起就从地面盖到悬空时的上沿(画面才开始往下掉): 矮招够得着了, 高的照旧
	moth.hp = 500
	moth.take_hit(player, Hitbox.new(player, knock))
	await _step(1)
	_check(moth.state == Entity.State.DOWN and m.animation == &"down" and m.lift_now() > 0.0 and is_equal_approx(moth._down_height, h + 110.0)
		and moth.body_band().is_equal_approx(Vector2(0.0, 110.0 + h)) and low.reaches(moth) and high.reaches(moth),
		"HOVER RULES: knocked down on the spot its box at once runs from the ground to where it hovered (0 ~ %.0f) while the picture is still coming down - the low sweep reaches it now, the high one still does  [lift %.1f]" % [110.0 + h, m.lift_now()])
	await _step(40)
	_check(m.lift_now() == 0.0 and absf(moth.bounds.end.y - foot.y) < 0.5 and absf(moth.bounds.position.y - (foot.y - h - 110.0)) < 0.5
		and moth.body_band().is_equal_approx(Vector2(0.0, 110.0 + h)) and absf(moth.visual.global_position.y - foot.y) < 0.01 and moth.state == Entity.State.DOWN,
		"HOVER RULES: … half a second later the picture lies on the ground - the bottom of its box on the foot, the top still where it hovered")
	# 只扫脚边的矮招真的从战斗里打过去: 躺着挨得到, 还躺着
	var hits: Array = []
	battle.hit_landed.connect(func(_a: Entity, t: Entity, _h: Hitbox, _n: int) -> void: hits.append(t))
	var hp_before: int = moth.hp
	player.start_attack(AttackDef.make({"box": Rect2(0.0, 0.0, 340.0, 60.0), "active_from": 0.05, "active_to": 0.15, "duration": 0.3, "damage": 7, "knockback": 0.0, "launch": 0.0, "down": 0.0, "hitstop": 0.0, "stun": 0.0}))
	var swept := await _until(func() -> bool: return hits.size() > 0, 30)
	_check(swept and hits == [moth] and moth.hp < hp_before and moth.state == Entity.State.DOWN and m.animation == &"down",
		"HOVER RULES: the player's low sweep, which passed under the hovering moth, now lands on it where it lies - it loses HP and stays down")
	# 躺够了起来: 起身的 0.45 秒里升回去, 站定之后又是 110 ~ 245, 矮招又够不着了
	var got_up := await _until(func() -> bool: return moth.state == Entity.State.GET_UP, 150)
	var mid: float = m.lift_now()
	await _until(func() -> bool: return moth.state == Entity.State.IDLE, 60)
	await _step(2)
	_check(got_up and mid < 10.0 and m.lift_now() == 110.0 and moth.body_band().is_equal_approx(Vector2(110.0, 110.0 + h)) and not low.reaches(moth) and absf(moth.visual.global_position.y - foot.y) < 0.01,
		"HOVER RULES: it gets up and the picture rises with it - on its feet the body hangs 110 ~ %.0f again and the low sweep passes under it once more (the lift was %.1f as getting up began)" % [110.0 + h, mid])
	# 光挨一下硬直的(不挑飞也不倒): 悬在原处挨打, 不掉
	moth.hp = 500
	moth.take_hit(player, Hitbox.new(player, AttackDef.make({"damage": 3, "launch": 0.0, "down": 0.0, "stun": 0.2, "knockback": 0.0, "hitstop": 0.0})))
	await _step(20)
	_check(m.lift_now() == 110.0 and moth.body_band().is_equal_approx(Vector2(110.0, 110.0 + h)),
		"HOVER RULES: a plain hit that only staggers it leaves it hovering where it was - 20 frames after the blow (the stagger is over by then) its lift is still 110")
	# 被挑飞: 在半空翻滚着就不悬了(落地之前就落回 0), 落地躺下时画面已经在地上——框从地面盖到悬空时的上沿
	moth.hp = 500
	moth.take_hit(player, Hitbox.new(player, AttackDef.make({"damage": 3, "launch": 1646.0, "down": 0.8, "stun": 0.3, "knockback": 0.0, "hitstop": 0.0})))
	await _step(24)
	var tumbling: bool = moth.state == Entity.State.HURT and moth.is_airborne() and absf(m.lift_now() - 4.4) < 0.01
	var thrown_down := await _until(func() -> bool: return moth.state == Entity.State.DOWN, 60)
	await _step(2)
	_check(tumbling and thrown_down and m.lift_now() == 0.0 and absf(moth.bounds.end.y - foot.y) < 0.5 and moth.body_band().is_equal_approx(Vector2(0.0, 110.0 + h)),
		"HOVER RULES: thrown into the air it stops hovering as it tumbles - 24 frames in (still up there) its lift is down to 4.4 - so when it lands and lies flat the picture is on the ground already, its box from the ground up to where it used to hover")
	# 死了: 掉在地上(死了也不悬在半空)
	await _until(func() -> bool: return moth.state == Entity.State.IDLE, 90)
	moth.die()
	await _step(1)
	var dying_now: bool = moth.state == Entity.State.DEAD and m.animation == &"dead" and m.lift_now() > 0.0
	await _step(40)
	_check(dying_now and m.lift_now() == 0.0 and absf(moth.bounds.end.y - foot.y) < 0.5, "HOVER RULES: a dead flyer comes down too - half a second in its picture lies on the ground")
	await _drop(main)

	# --- 写了 bounds 的: 框一直是写的那一块(悬空的 lift 本来就不加在它上面, 任务 65 的规矩), 画面照常悬、照常掉; 倒地时框从地面并到它的上沿
	_use_monster_picture("spore_moth", {"image": MOTH_PNG, "scale": 0.5, "motion": "fly", "lift": 110, "bounds": [-110, -245, 220, 135]})
	main = await _spawn_main()
	player = _player(main)
	_pacify(main)
	var pinned := _spawn_monster(main, "spore_moth", Vector2(560.0, 464.0))
	await _step(3)
	var pm: PictureAnim = pinned.anim
	var fixed_hover: bool = pm.hover_height() == 0.0 and pm.lift_now() == 110.0 and pinned.bounds_provider.get_local_rect() == Rect2(-110.0, -245.0, 220.0, 135.0)
	pinned.hp = 500
	pinned.take_hit(player, Hitbox.new(player, knock))
	await _step(40)
	_check(fixed_hover and pm.lift_now() == 0.0 and pinned.state == Entity.State.DOWN and pinned.body_band().is_equal_approx(Vector2(0.0, 245.0)),
		"HOVER RULES: with bounds written the box stays the written one - the lift is not added to it - while the picture hovers and comes down as usual; knocked down, the box runs from the ground to the written top")
	await _drop(main)

	# --- 不悬空的一切照旧: 地上的一张图 / 精灵图的怪, 倒地时框的高度还是倒下之前的身高; 人物也是 0
	main = await _spawn_main()
	player = _player(main)
	_pacify(main)
	var sporeling := _spawn_monster(main, "sporeling", Vector2(560.0, 464.0))
	var slime := _spawn_monster(main, "slime", Vector2(760.0, 464.0))
	await _step(3)
	var sp: float = sporeling.bounds.size.y
	var sl: float = slime.bounds.size.y
	var plain: bool = sporeling.anim.hover_height() == 0.0 and slime.anim.hover_height() == 0.0 and player.anim.hover_height() == 0.0 and (sporeling.anim as PictureAnim).lift_now() == 0.0
	sporeling.hp = 500
	slime.hp = 500
	sporeling.take_hit(player, Hitbox.new(player, knock))
	slime.take_hit(player, Hitbox.new(player, knock))
	await _step(30)
	_check(plain and is_equal_approx(sporeling._down_height, sp) and is_equal_approx(slime._down_height, sl) and absf(sporeling.bounds.end.y - sporeling.global_position.y) < 0.5
		and (sporeling.anim as PictureAnim).mirror.position.y == 0.0 and sporeling.state == Entity.State.DOWN and slime.state == Entity.State.DOWN,
		"HOVER RULES: a picture on the ground, a sprite monster and the player hover 0 - knocked down, their box is as tall as it was before, as it always was")
	await _drop(main)
	_real_monsters()
	_check(MonsterDB.errors.is_empty() and not MonsterDB.monster("spore_moth").picture.has("bounds"), "HOVER RULES: the real monster table is back after the probe")

## 房间里的障碍离怪物的堆最近多远(按"往外放这么大一圈刚好碰上"算; 没有障碍或者没有堆时是一个很大的数)。
## 障碍的占地区域是世界坐标, 堆的范围是房间内坐标: 先换到房间里再比
func _pack_clearance(r: Room) -> float:
	var best := 1.0e9
	for ob in _obstacles_in(r):
		var fp := Rect2(r.to_local(ob.global_position), ob.size)
		for p in r.packs:
			var dx := maxf(0.0, maxf(p.position.x - fp.end.x, fp.position.x - p.end.x))
			var dy := maxf(0.0, maxf(p.position.y - fp.end.y, fp.position.y - p.end.y))
			best = minf(best, maxf(dx, dy))
	return best

# ---------------------------------------------------------------- 怪物表
## data/monsters.json 能读出来, 而且每一项都写得对(数值合理、引用的掉落表都在、经验不小于 0);
## spawn 出来的怪物带着表里的数据、攻击数据是各自的一份; 写错的地方 MonsterDB 会报出来
func _test_monsters_config() -> void:
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "MONSTER CONFIG: monsters.json loads without errors  %s" % str(MonsterDB.errors))
	var ids := MonsterDB.ids()
	var fields_ok := ids.size() >= 3
	var refs_ok := true
	var sample := ""
	for id in ids:
		var def := MonsterDB.monster(id)
		# 画面: 做了场景的(场景在 res://scenes/ 里), 或者一张图当画面的(任务 65 的 picture, 不用做场景)
		fields_ok = fields_ok and MonsterDB.has(id) and def.id == id and def.display_name != "" and (def.scene.begins_with("res://scenes/") or not def.picture.is_empty())
		fields_ok = fields_ok and def.hp >= 1 and def.cost >= 1 and def.move_speed > 0.0 and def.footprint.x > 0.0 and def.footprint.y > 0.0
		fields_ok = fields_ok and def.attack_range >= 0.0 and def.aggro_range >= 0.0 and def.attack_cooldown >= 0.0 and def.scale > 0.0
		# 普攻和每个技能的每一段判定都要能用: 动作有时长、判定不超出动作, 近身 / 飞行物的判定框有大小
		for a in _moves_of(def):
			for s in ([a] as Array) + a.segments:
				var seg := s as AttackDef
				fields_ok = fields_ok and seg.duration > 0.0 and seg.active_from <= seg.duration and seg.damage >= 0
				if seg.kind != AttackDef.Kind.FIELD:
					fields_ok = fields_ok and seg.box.size.x > 0.0 and seg.box.size.y > 0.0
				if seg.kind == AttackDef.Kind.MELEE:
					fields_ok = fields_ok and seg.active_to > seg.active_from and seg.active_to <= seg.duration
				else:
					fields_ok = fields_ok and seg.active_to == seg.active_from
		fields_ok = fields_ok and (def.attack != null or not def.skills.is_empty())
		refs_ok = refs_ok and (def.drop_table == "" or DropDB.has_table(def.drop_table)) and def.exp >= 0
		sample += "%s hp %d dmg %d; " % [id, def.hp, def.attack.damage if def.attack != null else -1]
	_check(fields_ok, "MONSTER CONFIG: every monster has a name and a scene, a cost in monster points, positive HP / speed / footprint and a usable attack or skill  [%s]" % sample)
	_check(refs_ok, "MONSTER CONFIG: every monster names a drop table that exists and carries an exp of 0 or more")
	var slime_def := MonsterDB.monster("slime")
	var ogre_def := MonsterDB.monster("ogre")
	var boss_def := MonsterDB.monster("ogre_boss")
	_check(slime_def != null and slime_def.cost == 20 and ogre_def != null and ogre_def.cost == 50 and boss_def != null and boss_def.cost == 500,
		"MONSTER CONFIG: every test monster carries a cost in monster points (slime 20, ogre 50, boss 500): the stronger it is, the more room it takes")
	_check(slime_def != null and slime_def.hp == 30 and slime_def.attack.damage == 6 and ogre_def != null and ogre_def.hp == 100 and ogre_def.attack.damage == 18
		and boss_def != null and boss_def.hp == 320 and boss_def.attack.damage == 24,
		"MONSTER CONFIG: the test monsters keep the numbers the scenes used to carry (slime 30 / 6, ogre 100 / 18, boss 320 / 24)")
	_check(boss_def != null and boss_def.scene == ogre_def.scene and boss_def.scale > 1.0 and boss_def.tint != Color.WHITE
		and DropDB.table(boss_def.drop_table) != null and boss_def.exp == 75,
		"MONSTER CONFIG: the boss is the ogre's scene with other numbers: scaled up, tinted, its own drop table and exp")
	_check(not MonsterDB.has("no_such") and MonsterDB.monster("no_such") == null, "MONSTER CONFIG: there is no monster outside the table")

	# spawn: 表里的数据套到了生成的怪物上; 攻击数据是复制的一份, 改一只怪不碰表
	var slime := MonsterDB.spawn("slime")
	var applied: bool = slime != null and slime.def == slime_def and slime.display_name == slime_def.display_name
	if slime != null:
		applied = applied and slime.max_hp == slime_def.hp and slime.move_speed == slime_def.move_speed and slime.footprint == slime_def.footprint
		applied = applied and slime.attack != null and slime.attack != slime_def.attack
		if slime.attack != null:
			var a := slime.attack
			var b := slime_def.attack
			applied = applied and a.anim == b.anim and a.duration == b.duration and a.active_from == b.active_from and a.active_to == b.active_to and a.box == b.box
			applied = applied and a.damage == b.damage and a.knockback == b.knockback and a.launch == b.launch and a.hitstop == b.hitstop and a.stun == b.stun and a.lunge == b.lunge
			a.damage = 999
		applied = applied and slime.attack_range == slime_def.attack_range and slime.aggro_range == slime_def.aggro_range and slime.attack_cooldown == slime_def.attack_cooldown
		applied = applied and slime.visual_scale == slime_def.scale and slime.tint == slime_def.tint and slime.drop_table == slime_def.drop_table and slime.exp == slime_def.exp
		slime.free()
	_check(applied, "MONSTER CONFIG: spawn builds a monster that carries its table entry's data, the attack as its own copy")
	_check(slime_def.attack.damage == 6 and slime_def.hp == 30, "MONSTER CONFIG: changing a spawned monster never touches the table")

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "slime", "name": "Slime", "hp": 30, "cost": 20, "attack": {"duration": 0.36, "active_to": 0.24, "box": [2, 0, 46, 26]}, "drop_table": "slime", "exp": 5},
		{"id": "slime", "name": "Twice", "hp": 5, "cost": 20},
		{"name": "No Id", "hp": 5, "cost": 20},
		{"id": "bad", "name": "Bad", "scene": "res://scenes/nope.tscn", "hp": 0, "move_speed": -1, "footprint": [0, 12], "attack": "nope",
			"attack_range": -5, "aggro_range": "far", "attack_cooldown": -1, "scale": 0, "tint": "red", "drop_table": "no_such_table", "exp": -3, "extra": 1},
		{"id": "bad_hit", "name": "Bad Hit", "hp": 10, "cost": 10, "attack": {"active_from": 0.5, "active_to": 0.3, "box": [1, 2, 0], "damage": -1, "magic": true}},
		{"id": "bad_anim", "name": "Bad Anim", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "attack": {"anim": "smash", "box": [10, 0, 92, 150]}},
		{"id": "late_hit", "name": "Late Hit", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "attack": {"duration": 0.3, "active_from": 0.2, "active_to": 0.5, "box": [10, 0, 92, 150]}},
		{"id": "no_cost", "name": "No Cost", "scene": "res://scenes/ogre.tscn", "hp": 10},
		{"id": "bad_cost", "name": "Bad Cost", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 0},
		{"id": "frac_cost", "name": "Frac Cost", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 1.5},
		"junk",
		42,
	]})
	MonsterDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := MonsterDB.errors
	_check(MonsterDB.ids() == ["slime", "bad", "bad_hit", "bad_anim", "late_hit", "no_cost", "bad_cost", "frac_cost"], "MONSTER VALIDATION: broken monsters are reported instead of crashing (%d kept)" % MonsterDB.ids().size())
	_check(bad.size() == 27 and str(bad).contains("id 重复") and str(bad).contains("场景不存在") and str(bad).contains("没有掉落表") and str(bad).contains("exp(1 级时的经验)")
		and str(bad).contains("active_to") and str(bad).contains("smash") and str(bad).contains("不认识的字段") and str(bad).count("要有 cost") == 4,
		"MONSTER VALIDATION: all %d problems in the broken config are reported, a missing / zero / fractional cost among them (expected 27: magic on an attack is legal now)  %s" % [bad.size(), str(bad)])
	var fixed := MonsterDB.monster("bad")
	_check(fixed.hp == 1 and fixed.cost == 1 and fixed.move_speed == 0.0 and fixed.footprint == MonsterDB.DEFAULT_FOOTPRINT and fixed.attack == null and fixed.attack_range == 165.0
		and fixed.scale == 1.0 and fixed.tint == Color.WHITE and fixed.exp == 0 and MonsterDB.monster("bad_cost").cost == 1 and MonsterDB.monster("frac_cost").cost == 1,
		"MONSTER VALIDATION: broken numbers fall back to usable ones (cost 1, exp 0, no attack, default ranges, normal look)")
	var hit := MonsterDB.monster("bad_hit").attack
	_check(hit != null and hit.active_to == hit.active_from and hit.box == AttackDef.new().box and hit.damage == 10
		and MonsterDB.monster("late_hit").attack.active_to == 0.3,
		"MONSTER VALIDATION: a broken attack never strikes outside its own animation (window closed, box / damage put back, end pulled to the duration)")
	# 不写 scene 的怪用 res://scenes/<id>.tscn
	var plain := MonsterDB.spawn("slime")
	var default_scene: bool = plain != null and plain.get_node_or_null("Visual/Anim") != null and MonsterDB.monster("slime").scene == "res://scenes/slime.tscn"
	if plain != null:
		plain.free()
	_check(default_scene, "MONSTER VALIDATION: a monster without a scene is built from res://scenes/<id>.tscn")
	# 重新读真正的配置
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and MonsterDB.ids() == ids, "MONSTER VALIDATION: the real config loads again after the broken one")

# ---------------------------------------------------------------- 地牢刷什么怪
## data/world.json 里每个地牢的刷怪配置都写得对(怪物都在怪物表里、深度在范围内、每个单元的怪物值 >= 1、至少一种怪、有 Boss);
## 按房间取怪物组成的规则是对的(怪物值、单元数、深度、Boss 房、精英房); 写错的地方 WorldDB 会报出来
func _test_monster_spawns() -> void:
	WorldDB.ensure_loaded()
	var spawn_ok := true
	for a in WorldDB.areas():
		for d in a.dungeons:
			spawn_ok = spawn_ok and not d.monsters.is_empty() and d.boss != "" and MonsterDB.has(d.boss) and d.monster_budget >= 1
			for s in d.monsters + d.boss_minions + d.elites:
				spawn_ok = spawn_ok and MonsterDB.has(s.id) and s.from >= 0.0 and s.from <= 1.0
	_check(spawn_ok, "SPAWN CONFIG: every dungeon allows at least one monster and has a boss, all of them (elite spawns included) in the monster table, with depths in range and a positive monster budget")

	# 掷组成的规则(纯数据)。深度: 到起点房的距离 ÷ 到 Boss 房的距离
	var line := DungeonLayout.from_cells([Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)], Vector2i(0, 0), Vector2i(3, 0))
	_check(line.depth_of(Vector2i(0, 0)) == 0.0 and is_equal_approx(line.depth_of(Vector2i(1, 0)), 1.0 / 3.0) and is_equal_approx(line.depth_of(Vector2i(2, 0)), 2.0 / 3.0)
		and line.depth_of(Vector2i(3, 0)) == 1.0 and line.depth_of(Vector2i(9, 9)) == 0.0,
		"SPAWN RULE: a room's depth is its distance from the start room relative to the boss room (0 ... 1; a cell outside the layout is 0)")
	_check(not _allow("ogre", 0.35).appears_at(0.349) and _allow("ogre", 0.35).appears_at(0.35) and _allow("slime").appears_at(0.0),
		"SPAWN RULE: a monster appears from its depth on (one without a depth anywhere)")
	# 取组成的规则(纯数据)。怪物表: 史莱姆 20、食人魔 50、食人魔 Boss 500; 不配 monster_budget 时一个单元 100。
	# 一个单元的房间: 离起点近的只允许史莱姆, 正好 5 只(100); 过了一半两种都允许, 一只一只取到放不下为止
	var def := GameData.DungeonDef.new("t", "T", 1, 1)
	def.monsters = [_allow("slime"), _allow("ogre", 0.5)]
	def.boss = "ogre_boss"
	def.boss_minions = [_allow("slime")]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var near_ok := true
	var deep_ok := true
	var boss_ok := true
	var slime_least := 9
	var slime_most := 0
	var ogre_least := 9
	var ogre_most := 0
	var ogre_after_slime := false
	var ogre_before_slime := false
	var is_slime := func(id: String) -> bool: return id == "slime"
	var is_allowed := func(id: String) -> bool: return id == "slime" or id == "ogre"
	for i in 300:
		var near := def.roll_room(0.49, 1, rng)
		var deep := def.roll_room(0.5, 1, rng)
		var lineup := def.roll_boss_room(6, rng)
		near_ok = near_ok and near.size() == 5 and near.all(is_slime) and _cost_of(near) == 100
		# 只在允许的怪里取; 怪物值之和不超过 100; 剩下的连最便宜的一种(史莱姆 20)都放不下 = 取完了
		deep_ok = deep_ok and deep.all(is_allowed) and _cost_of(deep) <= 100 and 100 - _cost_of(deep) < GameData.DungeonDef.monster_cost("slime")
		# Boss 房 3 x 2 = 600: 扣掉 Boss 的 500 剩 100, 正好 5 只史莱姆跟班; Boss 在最前面
		boss_ok = boss_ok and lineup[0] == "ogre_boss" and lineup.count("ogre_boss") == 1 and lineup.size() == 6 and _cost_of(lineup) == 600
		var n_ogre := deep.count("ogre")
		var n_slime := deep.count("slime")
		slime_least = mini(slime_least, n_slime)
		slime_most = maxi(slime_most, n_slime)
		ogre_least = mini(ogre_least, n_ogre)
		ogre_most = maxi(ogre_most, n_ogre)
		if n_ogre > 0 and n_slime > 0:
			# 顺序 = 取出来的顺序: 食人魔可能排在史莱姆前面, 也可能排在后面
			ogre_after_slime = ogre_after_slime or deep.find("ogre") > deep.find("slime")
			ogre_before_slime = ogre_before_slime or deep.find("ogre") < deep.find("slime")
	_check(near_ok and deep_ok and boss_ok, "SPAWN RULE: a room has 100 monster points per unit and monsters are drawn one at a time from those allowed at its depth until none fits, never past the points; the boss leads its room and its own cost leaves the points for the minions")
	_check(slime_least == 0 and slime_most == 5 and ogre_least == 0 and ogre_most == 2 and ogre_after_slime and ogre_before_slime,
		"SPAWN RULE: over 300 rooms the draw brings up every mix, from five slimes to two ogres, the kinds interleaved in the order they were drawn (slimes %d~%d, ogres %d~%d)" % [slime_least, slime_most, ogre_least, ogre_most])
	# 怪物值跟着房间走: 4 个单元 = 400, 离起点近(只允许史莱姆)正好 20 只; 没有单元的房间什么都不刷
	var four := def.roll_room(0.49, 4, rng)
	_check(four.size() == 20 and _cost_of(four) == 400 and def.budget(4) == 400 and def.budget(1) == 100 and def.budget(0) == 0 and def.roll_room(0.49, 0, rng).is_empty() and def.roll_room(0.49, -3, rng).is_empty(),
		"SPAWN RULE: the points follow the room's size (4 units = 400 = twenty slimes); a room without units draws nothing")
	# 同一个种子取出来的一样(不同次、不同的随机数发生器)
	var rng_a := RandomNumberGenerator.new()
	var rng_b := RandomNumberGenerator.new()
	rng_a.seed = 99
	rng_b.seed = 99
	var first := []
	var second := []
	for i in 20:
		first.append(def.roll_room(0.5, 2, rng_a))
		second.append(def.roll_room(0.5, 2, rng_b))
	_check(first == second, "SPAWN RULE: the same seed draws the same rooms")
	# 每个单元的怪物值可以配: 30 -> 一只史莱姆(20)以后剩 10, 放不下; 10 -> 一个单元什么都不刷, 两个单元一只史莱姆
	def.monster_budget = 30
	var thin := def.roll_room(0.5, 1, rng)
	def.monster_budget = 10
	_check(thin.size() == 1 and thin[0] == "slime" and def.roll_room(0.5, 1, rng).is_empty() and def.roll_room(0.5, 2, rng) == ["slime"],
		"SPAWN RULE: a dungeon's points per unit are configurable (30: one slime, 10 left unused; 10: nothing in one unit, one slime in two)")
	def.monster_budget = GameData.DungeonDef.BUDGET_PER_UNIT
	# Boss 房: Boss 的怪物值(500)比房间还大的时候只有 Boss(3 个单元 300); 没配 Boss 的地牢跟班用整个房间的怪物值(2 个单元 200 = 10 只史莱姆)
	var small := GameData.DungeonDef.new("small", "Small", 1, 1)
	small.monsters = def.monsters
	small.boss = "ogre_boss"
	small.boss_minions = [_allow("slime")]
	var only_boss := small.roll_boss_room(3, rng)
	small.boss = ""
	_check(only_boss == ["ogre_boss"] and small.roll_boss_room(2, rng).size() == 10 and _cost_of(small.roll_boss_room(2, rng)) == 200,
		"SPAWN RULE: a boss dearer than its room comes alone; without a boss the minions use the whole room")
	# 精英房 = 固定几只精英 + 照普通房间取的小怪(def 现在配了 elites = 食人魔 from 0.5 / 史莱姆, 不写 elite_count = 1 只):
	# 那 1 只从 elites 里抽, 不看深度和怪物值; 后面是普通房间的那一份(近处 5 只史莱姆, 深处取到放不下)。奇遇房: 不刷怪
	def.elites = [_allow("ogre", 0.5), _allow("slime")]
	var is_elite := func(id: String) -> bool: return id == "ogre" or id == "slime"
	var elite_near := _elite_room(def, 0.49, 1, rng)
	var elite_deep := _elite_room(def, 0.5, 1, rng)
	_check(elite_near.size() == 6 and is_elite.call(elite_near[0]) and elite_near.slice(1) == ["slime", "slime", "slime", "slime", "slime"]
		and is_elite.call(elite_deep[0]) and elite_deep.slice(1).all(is_allowed) and _cost_of(elite_deep.slice(1)) <= 100 and 100 - _cost_of(elite_deep.slice(1)) < 20 and def.roll_event_room(rng).is_empty(),
		"SPAWN RULE: an elite room is its fixed elite plus a normal room's draw (the minions follow depth and points); an event room draws nothing  %s / %s" % [str(elite_near), str(elite_deep)])
	var fixed := GameData.DungeonDef.new("f", "F", 1, 1)
	fixed.monsters = [_allow("slime")]
	fixed.elites = []
	_check(_elite_room(fixed, 1.0, 2, rng).size() == 10 and fixed.elite_rooms == 0 and fixed.event_rooms == 0 and fixed.roll_boss_room(6, rng).is_empty(),
		"SPAWN RULE: a dungeon without elite spawns draws its elite rooms like normal rooms; the room counts default to 0; no boss / minions = an empty boss room")
	# 怪物表里没有的怪不会被取到(配置校验会报出来; 万一漏到这里也不卡住)
	var stray := GameData.DungeonDef.new("s", "S", 1, 1)
	stray.monsters = [_allow("no_such_monster"), _allow("slime")]
	_check(stray.roll_room(1.0, 1, rng).size() == 5, "SPAWN RULE: a monster that is not in the table is never drawn")

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	WorldDB._reset()
	WorldDB._parse({
		"difficulties": [{"id": "normal", "name": "Normal"}],
		"regions": [{"id": "r", "name": "R", "dungeons": [
			{"id": "d_ok", "name": "OK", "monsters": [{"id": "slime"}, {"id": "ogre", "from": 0.5}], "boss": "ogre_boss", "boss_minions": [{"id": "slime"}],
				"elites": [{"id": "ogre"}], "elite_rooms": 1, "event_rooms": 1, "monster_budget": 250},
			{"id": "d_none", "name": "None"},
			{"id": "d_bad", "name": "Bad", "elites": [{"id": "no_such_monster"}, {"id": "ogre", "count": 1}], "monsters": [
				{"id": "no_such_monster"},
				{"id": "slime", "count": 2},
				{"id": "slime", "from": 1.5},
				{"id": "slime", "from": "deep"},
				{"id": "slime", "extra": 1},
				{"count": 1},
				"junk",
			], "boss": "no_such_boss", "boss_minions": "nope", "monster_budget": 0},
			{"id": "d_allbad", "name": "AllBad", "monsters": [{"id": "no_such"}], "boss": "ogre_boss"},
			{"id": "d_str", "name": "Str", "monsters": "slime", "elites": "nope", "boss": "ogre_boss"},
		]}],
	})
	WorldDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := WorldDB.errors
	# 还写着 count 的条目(普通房 2 条、精英房 1 条): 每条报一个"不认识的字段"(str() 里引号是转义过的, 所以一条一条看)
	var leftover_counts := 0
	for e in bad:
		if e.contains("不认识的字段 'count'"):
			leftover_counts += 1
	_check(bad.size() == 20 and str(bad).contains("怪物表里没有这种怪物") and str(bad).contains("至少") and str(bad).contains("要有 boss")
		and str(bad).contains("elites") and str(bad).contains("monster_budget") and leftover_counts == 3,
		"SPAWN VALIDATION: all %d problems in the broken config are reported, a leftover count (%d entries) and a zero monster budget among them (expected 20)  %s" % [bad.size(), leftover_counts, str(bad)])
	var ok := WorldDB.dungeon("d_ok")
	_check(ok != null and ok.monsters.size() == 2 and ok.monsters[0].id == "slime" and ok.monsters[0].from == 0.0
		and ok.monsters[1].id == "ogre" and ok.monsters[1].from == 0.5
		and ok.boss == "ogre_boss" and ok.boss_minions.size() == 1 and ok.boss_minions[0].id == "slime" and ok.boss_minions[0].from == 0.0
		and ok.elites.size() == 1 and ok.elites[0].id == "ogre" and ok.elite_rooms == 1 and ok.event_rooms == 1 and ok.monster_budget == 250 and ok.budget(2) == 500,
		"SPAWN VALIDATION: a well-formed dungeon keeps its spawns, its boss and its minions, its elite spawns, its room counts and its points per unit")
	var broken := WorldDB.dungeon("d_bad")
	_check(broken != null and broken.monsters.size() == 4 and broken.boss == "" and broken.boss_minions.is_empty() and broken.roll_boss_room(6, rng).is_empty()
		and broken.elites.size() == 1 and broken.elites[0].id == "ogre" and WorldDB.dungeon("d_str").elites.is_empty(),
		"SPAWN VALIDATION: a dungeon with broken spawns keeps only the usable entries (a leftover count is reported, the entry stays; elite spawns too); a boss that does not exist is dropped")
	_check(broken != null and broken.monsters[0].from == 0.0 and broken.monsters[1].from == 1.0 and broken.monsters[2].from == 0.0 and broken.monsters[3].from == 0.0 and broken.monster_budget == 100,
		"SPAWN VALIDATION: a depth out of range is pulled back (too deep = as deep as possible, not a number = anywhere), a broken monster budget falls back to 100")
	_check(WorldDB.dungeon("d_none") != null and WorldDB.dungeon("d_none").monsters.is_empty() and WorldDB.dungeon("d_none").boss == "", "SPAWN VALIDATION: a dungeon that spawns nothing is kept (the errors are on record)")
	# 重新读真正的配置
	WorldDB._reset()
	WorldDB.ensure_loaded()
	_check(WorldDB.errors.is_empty() and WorldDB.dungeon("forest_trail") != null and not WorldDB.dungeon("forest_trail").monsters.is_empty()
		and WorldDB.dungeon("forest_trail").monster_budget == 100, "SPAWN VALIDATION: the real config loads again after the broken one (100 points per unit unless a dungeon says otherwise)")

# ---------------------------------------------------------------- 抽怪的规则(纯数据)
## 地牢允许的怪各带权重(weight)和一个房间里的上限(max); 精英房 = 固定几只精英(elite_count, 一个数或范围; 精英按权重抽、不看怪物值和深度)
## + 照普通房间取的小怪。规则都在 GameData.DungeonDef 里, 这里按怪物表里的怪物值算(史莱姆 20、食人魔 50 ...)
func _test_spawn_rules() -> void:
	WorldDB.ensure_loaded()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# 权重: 一个房间第一次抽中谁只看权重(深度 1.0 时史莱姆 20 / 食人魔 50 都放得下 100)。
	# 不写权重 = 等概率; 3 : 1 = 四分之三; 同一种怪写两遍 = 两个候选 = 三分之二。各 400 次, 留了 4 个标准差以上
	var first_slime := func(def: GameData.DungeonDef) -> int:
		var n := 0
		for i in 400:
			if def.roll_room(1.0, 1, rng)[0] == "slime":
				n += 1
		return n
	var even := GameData.DungeonDef.new("even", "Even", 1, 1)
	even.monsters = [_allow("slime"), _allow("ogre", 0.5)]
	var heavy := GameData.DungeonDef.new("heavy", "Heavy", 1, 1)
	heavy.monsters = [_allow("slime", 0.0, 3.0), _allow("ogre", 0.5)]
	var twice := GameData.DungeonDef.new("twice", "Twice", 1, 1)
	twice.monsters = [_allow("slime"), _allow("slime"), _allow("ogre", 0.5)]
	var n_even: int = first_slime.call(even)
	var n_heavy: int = first_slime.call(heavy)
	var n_twice: int = first_slime.call(twice)
	_check(absi(n_even - 200) <= 45 and absi(n_heavy - 300) <= 40 and absi(n_twice - 267) <= 45,
		"SPAWN WEIGHT: the first draw of a room follows the weights - equal by default (%d of 400), 3 : 1 draws the heavy kind three times as often (%d), a kind listed twice twice as often (%d)" % [n_even, n_heavy, n_twice])

	# 上限: 食人魔一个房间最多 1 只(上限不是保底: 抽不到就一只都没有, 5 只史莱姆), 抽到了其余的怪物值用史莱姆填到放不下
	# (50 + 20 + 20 = 90, 剩 10 放不下); 200 个房间里只有这两种样子, 两种都出现过
	var capped := GameData.DungeonDef.new("capped", "Capped", 1, 1)
	capped.monsters = [_allow("slime"), _allow("ogre", 0.0, 1.0, 1)]
	var capped_ok := true
	var with_ogre := 0
	for i in 200:
		var lineup := capped.roll_room(1.0, 1, rng)
		var ogres := lineup.count("ogre")
		with_ogre += 1 if ogres == 1 else 0
		capped_ok = capped_ok and ((ogres == 0 and lineup.count("slime") == 5) or (ogres == 1 and lineup.count("slime") == 2))
	# 只有史莱姆、一个房间最多 2 只: 怪物值还放得下也不出(取完了 = 每种都放不下或者都到了上限), 大房间也一样
	var few := GameData.DungeonDef.new("few", "Few", 1, 1)
	few.monsters = [_allow("slime", 0.0, 1.0, 2)]
	# 上限按怪物 id 数: 同一种怪写了两条、都写 2, 一个房间一共还是 2 只; 只有一条写了上限, 另一条照出(到不了上限)
	var both := GameData.DungeonDef.new("both", "Both", 1, 1)
	both.monsters = [_allow("slime", 0.0, 1.0, 2), _allow("slime", 0.0, 1.0, 2)]
	var one := GameData.DungeonDef.new("one", "One", 1, 1)
	one.monsters = [_allow("slime", 0.0, 1.0, 2), _allow("slime")]
	# 上限比怪物值放得下的还大: 还是怪物值说了算(100 放得下 2 只食人魔)
	var plenty := GameData.DungeonDef.new("plenty", "Plenty", 1, 1)
	plenty.monsters = [_allow("ogre", 0.0, 1.0, 9)]
	_check(capped_ok and with_ogre > 50 and few.roll_room(1.0, 1, rng).size() == 2 and few.roll_room(1.0, 4, rng).size() == 2
		and both.roll_room(1.0, 1, rng).size() == 2 and one.roll_room(1.0, 1, rng).size() == 5 and plenty.roll_room(1.0, 1, rng).size() == 2,
		"SPAWN CAP: max limits a kind per room - at most one ogre (%d rooms of 200 had him; a cap is no guarantee), the points left go to the others; a kind alone stops at its cap with points to spare (two in a one-unit room, and in a four-unit one); the cap counts the kind (two capped entries still give two); an uncapped twin entry keeps spawning; a cap above what the points allow changes nothing" % with_ogre)
	# 跟班也看上限(Boss 房 3 x 2 = 600, 扣掉 Boss 的 500 本来放得下 5 只史莱姆, 最多 1 只就只有 1 只); 上限是一个房间一份
	capped.boss = "ogre_boss"
	capped.boss_minions = [_allow("slime", 0.0, 1.0, 1)]
	var beside := capped.roll_boss_room(6, rng)
	_check(beside == ["ogre_boss", "slime"] and few.roll_room(1.0, 1, rng).size() == 2 and few.roll_room(1.0, 1, rng).size() == 2,
		"SPAWN CAP: the cap holds for the boss's minions too (one slime beside the boss), and it is counted per room  %s" % str(beside))

	# 精英: 不写 elite_count = 1 只, 从 elites 里抽, 不看怪物值(一个单元只有 10 怪物值也照抽)和深度(from 0.9 的也抽得到)
	var led := GameData.DungeonDef.new("led", "Led", 1, 1)
	led.monsters = [_allow("slime")]
	led.elites = [_allow("ogre", 0.9)]
	led.monster_budget = 10
	var one_always := true
	for i in 100:
		one_always = one_always and led.roll_elites(rng) == ["ogre"]
	# 写一个数 = 就是这么多只; 写范围 = 每个房间在最少 ~ 最多里抽定(300 次里两头都抽得到);
	# 小怪放不下(10 怪物值放不下史莱姆)时精英房里只有精英
	led.elite_count = Vector2i(2, 2)
	var two_always := true
	for i in 100:
		two_always = two_always and led.roll_elites(rng) == ["ogre", "ogre"]
	led.elite_count = Vector2i(1, 3)
	var least := 99
	var most := 0
	var only_elites := true
	for i in 300:
		var picks := led.roll_elites(rng)
		least = mini(least, picks.size())
		most = maxi(most, picks.size())
		var n := _elite_room(led, 0.0, 1, rng).size()
		only_elites = only_elites and n >= 1 and n <= 3
	_check(one_always and two_always and least == 1 and most == 3 and only_elites,
		"SPAWN ELITE: an elite room holds a fixed number of elites drawn from the elite spawns whatever the points or the depth (one by default, two when set to 2, 1 ~ 3 when set to a range: both ends drawn); with no room for minions it holds the elites alone")
	# 精英按权重抽(食人魔 1 : 咒术史莱姆 3: 300 次里咒术史莱姆 225 次上下); 也看上限: 要 2 只精英、食人魔一个房间最多 1 只, 就不会出两只食人魔;
	# 候选都到上限了有几只算几只
	led.elite_count = Vector2i.ONE
	led.elites = [_allow("ogre"), _allow("hex_slime", 0.0, 3.0)]
	var n_hex := 0
	for i in 300:
		if led.roll_elites(rng)[0] == "hex_slime":
			n_hex += 1
	led.elite_count = Vector2i(2, 2)
	led.elites[0].room_max = 1
	var pair_ok := true
	for i in 300:
		var picks := led.roll_elites(rng)
		pair_ok = pair_ok and picks.size() == 2 and picks.count("ogre") <= 1 and picks.count("hex_slime") >= 1
	led.elites = [_allow("ogre", 0.0, 1.0, 1)]
	var short_ok := true
	for i in 50:
		short_ok = short_ok and led.roll_elites(rng) == ["ogre"]
	_check(absi(n_hex - 225) <= 35 and pair_ok and short_ok,
		"SPAWN ELITE: elites are drawn by weight (%d of 300 took the weight-3 kind), a capped kind is not drawn past its cap, and when every candidate is capped there are only as many elites as the caps allow" % n_hex)
	# 没配 elites: 一只精英都没有, 精英房就是普通房间
	led.monster_budget = 100
	led.elites = []
	_check(led.roll_elites(rng).is_empty() and _elite_room(led, 1.0, 2, rng).size() == 10, "SPAWN ELITE: a dungeon without elite spawns draws no elites - its elite room is just a normal room")
	# 精英房 = 精英 + 照普通房间取的小怪: 小怪看深度(食人魔 from 0.5), 用房间的全部怪物值(精英是另加的: 食人魔精英 50 + 5 只史莱姆 100)
	var mixed := GameData.DungeonDef.new("mixed", "Mixed", 1, 1)
	mixed.monsters = [_allow("slime"), _allow("ogre", 0.5)]
	mixed.elites = [_allow("ogre", 0.5)]
	var near := _elite_room(mixed, 0.49, 1, rng)
	var deep_ok := true
	for i in 200:
		var deep := _elite_room(mixed, 0.5, 1, rng)
		deep_ok = deep_ok and deep[0] == "ogre" and deep.size() >= 2 and deep.slice(1).all(func(id: String) -> bool: return id == "slime" or id == "ogre") \
			and _cost_of(deep.slice(1)) <= 100 and 100 - _cost_of(deep.slice(1)) < 20
	_check(near == ["ogre", "slime", "slime", "slime", "slime", "slime"] and deep_ok,
		"SPAWN ELITE: the elite room is the elite plus a normal room's draw - the minions follow depth (five slimes near the start, ogres possible deeper) and get the room's whole points, the elite's own cost on top  %s" % str(near))

	# 真正的配置: 新键都读得出来, 不写的还是默认(权重 1、不限、1 只精英)
	var trail := WorldDB.dungeon("forest_trail")
	var ruins := WorldDB.dungeon("thunder_ruins")
	var lab := WorldDB.dungeon("witch_lab")
	_check(trail != null and trail.monsters[0].weight == 1.0 and trail.monsters[0].room_max == 0 and trail.elites[0].weight == 1.0 and trail.elite_count == Vector2i.ONE
		and ruins.monsters[0].weight == 2.0 and ruins.monsters[0].room_max == 0 and ruins.monsters[1].room_max == 2 and ruins.monsters[1].weight == 1.0
		and lab.monsters[0].weight == 3.0 and WorldDB.dungeon("tower_base").elite_count == Vector2i(1, 2) and WorldDB.dungeon("sealed_hall").elite_count == Vector2i(2, 2),
		"SPAWN CONFIG: the real config carries the new keys - a weight of 2 and a cap of 2 per room (Thunder Ruins), a weight of 3 (Witch's Laboratory), 1 ~ 2 elites (Tower Base), 2 elites (Sealed Hall) - and dungeons that leave them out keep the defaults")

## 精英房刷哪些怪: 和 Room._populate 一样分两次问地牢定义 —— 前面是固定几只精英, 后面是照普通房间取的小怪
func _elite_room(def: GameData.DungeonDef, depth: float, units: int, rng: RandomNumberGenerator) -> Array[String]:
	var result := def.roll_elites(rng)
	result.append_array(def.roll_room(depth, units, rng))
	return result

# ---------------------------------------------------------------- 刷怪配置的校验
## 刷怪表里写坏的权重 / 上限 / 精英只数会被报出来并换成能用的; 离起点房最近的那一段(from 最小的那些怪)全都比一个单元的怪物值贵
## (那种深度上一格的普通房间会是空的)时报错
func _test_spawn_config() -> void:
	WorldDB.ensure_loaded()
	WorldDB._reset()
	WorldDB._parse({
		"difficulties": [{"id": "normal", "name": "Normal"}],
		"regions": [{"id": "r", "name": "R", "dungeons": [
			{"id": "d_weight", "monsters": [{"id": "slime", "weight": 0}, {"id": "ogre", "weight": -2}, {"id": "hex_slime", "weight": "lots"}, {"id": "blade_slime", "weight": true}], "boss": "ogre_boss"},
			{"id": "d_cap", "monsters": [{"id": "slime", "max": 0}, {"id": "ogre", "max": 1.5}, {"id": "hex_slime", "max": "two"}, {"id": "blade_slime", "max": 3}],
				"boss": "ogre_boss", "boss_minions": [{"id": "slime", "max": -1}], "elites": [{"id": "ogre", "max": 0}], "elite_rooms": 1},
			{"id": "d_zero", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "elite_count": 0},
			{"id": "d_upside", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "elite_count": [2, 1]},
			{"id": "d_from0", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "elite_count": [0, 2]},
			{"id": "d_single", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "elite_count": [1]},
			{"id": "d_text", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "elite_count": "two"},
			{"id": "d_okay", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "elite_count": [2, 3], "elite_rooms": 1, "elites": [{"id": "ogre", "weight": 2.5, "max": 1}]},
			{"id": "d_dear", "monsters": [{"id": "ogre_boss"}], "boss": "ogre_boss"},
			{"id": "d_band", "monsters": [{"id": "ogre"}, {"id": "slime", "from": 0.5}], "boss": "ogre_boss", "monster_budget": 30},
			{"id": "d_late", "monsters": [{"id": "ogre", "from": 0.5}], "boss": "ogre_boss", "monster_budget": 30},
			{"id": "d_fit", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "monster_budget": 20},
			{"id": "d_guards", "monsters": [{"id": "slime"}], "boss": "ogre_boss", "boss_minions": [{"id": "ogre_warlord"}], "elites": [{"id": "ogre_warlord"}], "elite_rooms": 1},
			{"id": "d_latest", "monsters": [{"id": "ogre_boss", "from": 1.0}], "boss": "ogre_boss"},
		]}],
	})
	WorldDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := WorldDB.errors
	var n_weight := 0
	var n_max := 0
	var n_count := 0
	var n_empty := 0
	for e in bad:
		n_weight += 1 if e.contains("的 weight") else 0
		n_max += 1 if e.contains("的 max") else 0
		n_count += 1 if e.contains("的 elite_count") else 0
		n_empty += 1 if e.contains("普通房间会是空的") else 0
	_check(bad.size() == 17 and n_weight == 4 and n_max == 5 and n_count == 5 and n_empty == 3,
		"SPAWN VALIDATION: every broken weight (%d), cap (%d), elite count (%d) and unaffordable pool (%d) is reported (expected 4 / 5 / 5 / 3 of %d)  %s" % [n_weight, n_max, n_count, n_empty, bad.size(), str(bad)])
	var w := WorldDB.dungeon("d_weight")
	var c := WorldDB.dungeon("d_cap")
	var okay := WorldDB.dungeon("d_okay")
	_check(w != null and w.monsters.size() == 4 and w.monsters[0].weight == 1.0 and w.monsters[1].weight == 1.0 and w.monsters[2].weight == 1.0 and w.monsters[3].weight == 1.0 and w.monsters[3].id == "blade_slime",
		"SPAWN VALIDATION: a zero / negative / non-numeric weight is reported and falls back to 1, the entry stays")
	_check(c != null and c.monsters.size() == 4 and c.monsters[0].room_max == 0 and c.monsters[1].room_max == 0 and c.monsters[2].room_max == 0 and c.monsters[3].room_max == 3 \
		and c.boss_minions[0].room_max == 0 and c.elites[0].room_max == 0,
		"SPAWN VALIDATION: a cap below 1 / fractional / non-numeric is reported and falls back to no cap, a good one is kept (minions and elites too)")
	_check(WorldDB.dungeon("d_zero").elite_count == Vector2i.ONE and WorldDB.dungeon("d_upside").elite_count == Vector2i.ONE and WorldDB.dungeon("d_from0").elite_count == Vector2i.ONE \
		and WorldDB.dungeon("d_single").elite_count == Vector2i.ONE and WorldDB.dungeon("d_text").elite_count == Vector2i.ONE,
		"SPAWN VALIDATION: an elite count of zero, an upside-down / zero-based / one-element range or text is reported and falls back to one")
	_check(okay != null and okay.elite_count == Vector2i(2, 3) and okay.elites[0].weight == 2.5 and okay.elites[0].room_max == 1 and okay.elite_rooms == 1,
		"SPAWN VALIDATION: a well-formed elite count (a range), a fractional weight and a cap on an elite are kept")
	# 放不下: 报错里写着哪个地牢、从多深起、最便宜的多少。只查离起点房最近的那一段: 食人魔 + 从一半起才出的史莱姆配 30 怪物值, 报的是前一半;
	# 没有 from 为 0 的怪时最靠前的一段是 from 最小的那几种(食人魔 from 0.5 配 30 怪物值: 从 0.5 起放不下, 照样报)。
	# 正好放得下(20 的史莱姆 / 20 的怪物值)、贵的跟班和精英、只在 Boss 房的深度(from 1)才出的条目都不算
	var named := 0
	var fine := 0
	var band_text := ""
	var late_text := ""
	for e in bad:
		if e.contains("普通房间会是空的"):
			named += 1 if (e.contains("d_dear") or e.contains("d_band") or e.contains("d_late")) else 0
		fine += 1 if (e.contains("d_fit") or e.contains("d_guards") or e.contains("d_latest")) else 0
		if e.contains("d_band"):
			band_text = e
		if e.contains("d_late"):
			late_text = e
	_check(named == 3 and fine == 0 and band_text.contains("从深度 0 ") and not band_text.contains("从深度 0.5 ") and band_text.contains("50") and band_text.contains("30")
		and late_text.contains("从深度 0.5 "),
		"SPAWN VALIDATION: a pool whose cheapest monster is dearer than one unit's points is reported by dungeon and depth - the stretch nearest the start is the one checked (ogres plus a slime from halfway on, with 30 points: the first half is flagged; ogres that only show up from halfway on are flagged for that depth too); a pool that fits exactly, dear minions / elites and an entry that only shows up at the boss room's depth are not  %s / %s" % [band_text, late_text])
	# 重新读真正的配置
	WorldDB._reset()
	WorldDB.ensure_loaded()
	_check(WorldDB.errors.is_empty() and WorldDB.dungeon("forest_trail") != null, "SPAWN VALIDATION: the real config loads again after the broken one")

## 这个房间每扇门的进出落点(房间内坐标)
func _landings_of(r: Room) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for dir: int in DungeonLayout.DIRS:
		for i in r.arena.door_count(dir):
			result.append(r.to_local(r.arena.door_arrival(dir, r.arena.door_center(dir, i))))
	return result

# ---------------------------------------------------------------- 房间里的怪物
## 房间按地牢的配置和自己的大小刷怪: 起点房不刷; 普通房间里只有允许的怪、from 不够深的不出、怪物值之和不超过房间的怪物值
## 而且已经取完了(放不下任何一种); 大房间比小房间刷得多; Boss 房是 Boss(+ 放得下的跟班); Boss 的放大 / 染色来自怪物表;
## 没有地牢定义的地牢不刷怪; 没有攻击数据的怪不出手
func _test_monster_rooms() -> void:
	var main := await _spawn()
	var game := _game(main)
	var player := _player(main)
	# 一条直线(每个房间一个单元): 起点 -> 两个普通房间 -> Boss 房, 深度 1/3、2/3、1
	var line := DungeonLayout.from_cells([Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)], Vector2i(0, 0), Vector2i(3, 0))
	var def := GameData.DungeonDef.new("t_line", "Line", 1, 1)
	def.monsters = [_allow("slime"), _allow("ogre", 0.5)]
	def.boss = "ogre_boss"
	await game.enter_dungeon(def, line)
	await _settle(main)
	var d := _dungeon(main)
	_check(_room(main).monsters.is_empty() and not _room(main).had_monsters, "SPAWN ROOMS: the start room spawns nothing")

	# 没有攻击数据的怪: 和玩家同格、就在攻击距离里也不出手
	var pacifist := _spawn_monster(main, "slime", Vector2(640, 464))
	pacifist.attack = null
	pacifist.ai_enabled = true
	player.global_position = _at(main, Vector2(680, 464))
	var hp0 := player.hp
	await _step(120)
	var calm: bool = is_instance_valid(pacifist) and pacifist.state != Entity.State.ATTACK and player.hp == hp0
	if is_instance_valid(pacifist):
		pacifist.queue_free()
	_check(calm, "SPAWN ROOMS: a monster without attack data never strikes, even right next to the player")

	# 食人魔的深度之前只允许史莱姆(20): 一个单元 100, 正好 5 只, 而且都不挤在门的落点上
	d.jump_to(Vector2i(1, 0))
	await _step(2)
	_pacify(main)
	var near := _ids_of(_room(main))
	_check(near.size() == 5 and near.all(func(id: String) -> bool: return id == "slime") and _content_is_valid(_room(main)),
		"SPAWN ROOMS: before a monster's depth only the others appear: one unit holds 100 points = five slimes, clear of the obstacles and the door landings  %s" % str(near))
	# 过了食人魔的深度: 两种怪都在候选里, 一只一只取到放不下为止。取出来什么有随机: 换种子重建, 直到这个房间里两种都有
	var deep := []
	for seed_value in range(1, 80):
		line.rng_seed = seed_value
		d.build(line)
		d.jump_to(Vector2i(2, 0))
		await _step(2)
		deep = _ids_of(_room(main))
		if deep.has("ogre") and deep.has("slime"):
			break
	_pacify(main)
	_check(deep.has("ogre") and deep.has("slime") and deep.all(func(id: String) -> bool: return id == "slime" or id == "ogre")
		and _cost_of(deep) <= 100 and 100 - _cost_of(deep) < GameData.DungeonDef.monster_cost("slime") and _content_is_valid(_room(main)),
		"SPAWN ROOMS: from its depth on the monster joins the pool: monsters are drawn one at a time until none fits (%d monsters, %d of 100 points)  %s" % [deep.size(), _cost_of(deep), str(deep)])
	var ogre: Monster = null
	for m in _room(main).monsters:
		if m.def != null and m.def.id == "ogre":
			ogre = m
	_check(ogre != null and ogre.attack != MonsterDB.monster("ogre").attack and ogre.level == 1 and ogre.difficulty == null,
		"SPAWN ROOMS: a room's monster is built from its table entry (its own copy of the attack), unscaled in a Lv.1 dungeon")
	# 这个地牢没配跟班: Boss 房里只有 Boss(一个单元的 100 也放不下 Boss 的 500: Boss 一定有, 不看怪物值)
	d.jump_to(Vector2i(3, 0))
	await _step(2)
	_pacify(main)
	var room := _room(main)
	var boss: Monster = room.monsters[0] if not room.monsters.is_empty() else null
	_check(boss != null and room.monsters.size() == 1 and boss.def.id == "ogre_boss" and room.had_monsters, "SPAWN ROOMS: the boss room holds the dungeon's boss (no minions configured)")
	_check(boss != null and boss.display_name == "Ogre Boss" and boss.max_hp == 320 and boss.attack.damage == 24 and boss.footprint == Vector2(151, 69)
		and boss.exp == 75 and boss.drop_table == "ogre_boss", "SPAWN ROOMS: the boss carries its table entry (name, HP, damage, footprint, exp / drop table)")
	_check(boss != null and boss.visual.scale == Vector2(1.25, 1.25) and boss.visual.modulate == Color("#ffa8a8"), "SPAWN ROOMS: the boss is drawn enlarged and tinted")
	if boss != null:
		boss.reset(boss.global_position)
	_check(boss != null and boss.visual.scale == Vector2(1.25, 1.25) and boss.visual.modulate == Color("#ffa8a8"), "SPAWN ROOMS: a respawn keeps the scale and the tint")

	# 大房间刷得多: 2 x 1 的房间(两个单元 = 200 怪物值)里的怪物值之和一定比一个单元的房间(最多 100)多。
	# 1 x 2 的 Boss 房(200): 除了 Boss(500)什么都放不下, 只有 Boss
	var wide := _make_dungeon("wide", "Wide", 1)
	d.def = wide
	d.build(_wide_layout())
	d.jump_to(Vector2i(1, 2))
	await _step(2)
	_pacify(main)
	var wide_ids := _ids_of(_room(main))
	_check(_room(main).units() == 2 and _cost_of(wide_ids) > 100 and _cost_of(wide_ids) <= 200 and 200 - _cost_of(wide_ids) < 20 and _content_is_valid(_room(main)),
		"SPAWN ROOMS: a room of two units is drawn for 200 points, more than any one-unit room can hold (%d monsters, %d points)" % [wide_ids.size(), _cost_of(wide_ids)])
	d.jump_to(Vector2i(3, 1))
	await _step(2)
	_pacify(main)
	_check(_ids_of(_room(main)) == ["ogre_boss"], "SPAWN ROOMS: a boss room too small for anything beside its boss (2 units = 200 < the boss's 500) holds the boss alone")

	# 真正的配置: 按它生成一个地牢, 每个房间刷出来的都是它那个类型允许的怪(from 不够深的不出), 怪物值之和不超过房间的怪物值,
	# 而且已经取完了(剩下的连一种都放不下, 或者到了它在一个房间里的上限); Boss 房 = Boss 一个(排最前面) + 跟班;
	# 精英房 = 排在前面的几只精英(thunder_ruins 不写 elite_count = 1 只, 按身份数) + 照普通房间取的小怪
	var real := WorldDB.dungeon("thunder_ruins")
	await game.enter_dungeon(real, DungeonLayout.generate(real.room_count, real.grid_size, 2024, real.elite_rooms, real.event_rooms))
	await _settle(main)
	d = _dungeon(main)
	var audit := func(r: Room) -> bool:
		var lineup := _ids_of(r)
		var is_boss: bool = r.cell == d.layout.boss_cell
		var depth := d.layout.depth_of(r.cell)
		# 排在最前面的几只是精英(按身份数), Boss 房里再往后一只是 Boss, 其余是小怪 / 跟班
		var lead := 0
		for m in r.monsters:
			if is_instance_valid(m) and m.rank == Monster.Rank.ELITE:
				lead += 1
		var rest := 1 if is_boss else lead
		var ranks_ok := r.monsters.slice(0, lead).all(func(m: Monster) -> bool: return is_instance_valid(m) and m.rank == Monster.Rank.ELITE) \
			and (not is_boss or (r.monsters[0].rank == Monster.Rank.BOSS and lead == 0)) \
			and r.monsters.slice(rest).all(func(m: Monster) -> bool: return is_instance_valid(m) and m.rank == Monster.Rank.NORMAL)
		var guards := lineup.slice(0, lead)
		var pack := lineup.slice(lead)
		var spawns: Array[GameData.SpawnDef] = real.boss_minions if is_boss else real.monsters
		# 精英房里精英的只数在 elite_count 的范围里(别的房间没有精英)
		var is_elite_room: bool = r.plan != null and r.plan.kind == RoomDef.Kind.ELITE
		var ok := ranks_ok and (lead == 0 if not is_elite_room else (lead >= real.elite_count.x and lead <= real.elite_count.y))
		ok = ok and (not is_boss or (lineup.size() >= 1 and lineup[0] == real.boss and lineup.count(real.boss) == 1))
		# 精英都在 elites 里, 每种没超过它在一个房间里的上限(数的时候不算正在核对的这一只: 抽它的时候房间里还没有它)
		for id in guards:
			var allowed := false
			for s in real.elites:
				allowed = allowed or (s.id == id and s.room_for(guards.count(id) - 1))
			ok = ok and allowed
		# 小怪 / 跟班的每只都是这个房间允许的(from 够深)、没超过上限; Boss 以外
		for id in pack:
			if is_boss and id == real.boss:
				continue
			var allowed := false
			for s in spawns:
				allowed = allowed or (s.id == id and s.appears_at(depth) and s.room_for(pack.count(id) - 1))
			ok = ok and allowed
		# 怪物值之和不超过房间的怪物值; 取完了(每种 from 够深的怪现在都放不下, 或者已经到了上限)
		var left := real.monster_budget * r.units() - _cost_of(pack)
		ok = ok and left >= 0
		for s in spawns:
			if s.appears_at(depth):
				ok = ok and (GameData.DungeonDef.monster_cost(s.id) > left or not s.room_for(pack.count(s.id)))
		# HUD 上"用了的怪物值" = 房间里每一只的怪物值(精英 / Boss 算在内)
		ok = ok and r.points_used == _cost_of(lineup) and r.points_budget() == real.monster_budget * r.units()
		return ok
	var all_ok := d.layout.room_count() == real.room_count
	var locked_ok := true
	var boss_rooms := 0
	var elites := 0
	var events := 0
	var spread := ""
	for c in d.layout.cells:
		d.jump_to(c)
		await _step(2)
		var here := _room(main)
		if c == d.layout.start_cell:
			all_ok = all_ok and here.monsters.is_empty()
		elif here.plan != null and here.plan.kind == RoomDef.Kind.EVENT:
			# 奇遇房: 不刷怪, 门从一进来就是开的
			events += 1
			all_ok = all_ok and here.monsters.is_empty() and not here.arena.doors_locked and not here.had_monsters
		else:
			all_ok = all_ok and audit.call(here) and _content_is_valid(here)
			locked_ok = locked_ok and here.live_monster_count() > 0 and here.arena.doors_locked
			if here.plan != null and here.plan.kind == RoomDef.Kind.ELITE:
				elites += 1
			else:
				spread += "%du:%d/%d  " % [here.units(), _ids_of(here).size(), _cost_of(_ids_of(here))]
		if c == d.layout.boss_cell:
			boss_rooms = _ids_of(here).count(real.boss)
		_pacify(main)
	_check(all_ok and boss_rooms == 1 and elites == real.elite_rooms and events == real.event_rooms,
		"SPAWN ROOMS: in a dungeon from the real config every room is drawn only from the monsters it allows at its depth, up to its points and until nothing fits or hits its cap; an elite room is its fixed elite(s) on top of a normal draw (%d of them; %d empty event rooms)  units:monsters/points  %s" % [elites, events, spread])
	_check(locked_ok, "SPAWN ROOMS: every room past the start (event rooms excepted) has at least one monster, so its doors start locked")

	# 没有地牢定义的地牢(单独测试布局的时候): 房间里不刷怪
	d.def = null
	d.build(line)
	await _step(2)
	d.jump_to(Vector2i(3, 0))
	await _step(2)
	_check(_room(main).monsters.is_empty() and not _room(main).had_monsters, "SPAWN ROOMS: a dungeon without a definition spawns nothing")
	await _drop(main)

# ---------------------------------------------------------------- 房间里怪怎么站
## 两个单元以上的房间里怪按单元分堆(一个单元一堆、每堆的只数相差不超过 1、都站在自己那一堆里, 堆离门落点远、不压障碍), 一个单元的房间不分堆;
## 远程怪站在堆的后半边、不刷在门边上; 精英房 = 精英 + 小怪(1 ~ 2 只精英都抽得到); HUD 上写着房间的怪物值, 清空以后再进来还在
func _test_spawn_layout() -> void:
	# 规则本身(不在场景里): 一个只设了 plan 的 Room 直接问。3 x 2 的房间: 地面 (96, 336, 3648 x 976), 四周收掉出生点的留白 = 能站人的范围
	var bare := Room.new()
	bare.plan = RoomDef.new(Vector2i.ZERO, Vector2i(3, 2))
	var inner := Rect2(96.0 + Room.SPAWN_MARGIN.x, 336.0 + Room.SPAWN_MARGIN.y, 3648.0 - Room.SPAWN_MARGIN.x * 2.0, 976.0 - Room.SPAWN_MARGIN.y * 2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var no_blocks: Array[Rect2] = []
	var no_doors: Array[Vector2] = []
	var unit_of := func(i: int) -> Rect2:   # 第 i 堆所在的单元(第 i % 3 列、第 i / 3 行)里能站人的部分
		return Rect2(Vector2(i % 3, int(i / 3.0)) * DungeonLayout.UNIT, DungeonLayout.UNIT).intersection(inner)
	var packs := bare._make_packs(rng, inner, no_doors)
	var inside := packs.size() == 6
	var apart := true
	for i in packs.size():
		var unit: Rect2 = unit_of.call(i)
		inside = inside and unit.encloses(packs[i]) and packs[i].size == Room.PACK_SPREAD * 2.0
		for j in i:
			apart = apart and not packs[i].intersects(packs[j])
	_check(inside and apart and bare._make_packs(rng, inner, no_doors).size() == 6, "PACK RULE: a room of six units gets six packs, one inside each unit's walkable ground, each PACK_SPREAD x PACK_SPREAD and none overlapping another")
	# 门落点排在前立面的边上: 每一堆都躲到离门远的地方去(16 个候选里挑离门最远的: 堆心落在自己那个单元的上一半)
	var doors: Array[Vector2] = []
	for x in range(300, 3500, 250):
		doors.append(Vector2(x, inner.end.y))
	packs = bare._make_packs(rng, inner, doors)
	var away := packs.size() == 6
	for i in packs.size():
		away = away and packs[i].get_center().y < unit_of.call(i).get_center().y
	_check(away, "PACK RULE: pack centres are picked away from the door landings (all six upwind of the doors along the front)")
	# 门内侧的留空: 一屏的房间还是固定的一套尺寸(左右门 300 x 300、上下门 264 x 128), 大房间里按房间在各个方向上的单元数放大
	var ground := Rect2(96.0, 336.0, 3648.0, 976.0)
	var small_ground := Rect2(96.0, 336.0, 1088.0, 256.0)
	bare.plan = RoomDef.new(Vector2i.ZERO)
	var keep_ok := is_equal_approx(Room._keep_scale(1), 1.0) and is_equal_approx(Room._keep_scale(2), 1.5) and is_equal_approx(Room._keep_scale(3), 2.0) \
		and bare._door_keep_out(DungeonLayout.Dir.LEFT, small_ground, Vector2(208.0, 464.0)) == Rect2(96.0, 314.0, 300.0, 300.0) \
		and bare._door_keep_out(DungeonLayout.Dir.DOWN, small_ground, Vector2(640.0, 480.0)) == Rect2(508.0, 464.0, 264.0, 128.0)
	bare.plan = RoomDef.new(Vector2i.ZERO, Vector2i(3, 2))
	keep_ok = keep_ok and bare._door_keep_out(DungeonLayout.Dir.LEFT, ground, Vector2(208.0, 464.0)) == Rect2(96.0, 239.0, 600.0, 450.0) \
		and bare._door_keep_out(DungeonLayout.Dir.DOWN, ground, Vector2(2560.0, 1200.0)) == Rect2(2296.0, 1120.0, 528.0, 192.0)
	bare.plan = RoomDef.new(Vector2i.ZERO, Vector2i(3, 1))
	keep_ok = keep_ok and bare._door_keep_out(DungeonLayout.Dir.UP, Rect2(96.0, 336.0, 3648.0, 256.0), Vector2(640.0, 448.0)) == Rect2(376.0, 336.0, 528.0, 128.0) \
		and bare._door_keep_out(DungeonLayout.Dir.RIGHT, Rect2(96.0, 336.0, 3648.0, 256.0), Vector2(3632.0, 464.0)) == Rect2(3144.0, 314.0, 600.0, 300.0)
	_check(keep_ok, "KEEP OUT: the clear ground inside a door keeps its size in a one-screen room and grows with the room (x by the room's width in units, y by its depth) in bigger ones")
	# 障碍的数量按地面的面积算: 密度和一屏的房间一样(一个单元的房间最多 2 块)
	var budgets_ok := true
	for spec in [[Vector2i(1, 1), 2], [Vector2i(2, 1), 4], [Vector2i(1, 2), 7], [Vector2i(3, 2), 25], [Vector2i(3, 3), 44]]:
		var ground_of := Vector2(spec[0]) * DungeonLayout.UNIT - Vector2(Room.MARGIN_X * 2.0, Room.WALL_DEPTH + Room.FRONT_DEPTH)
		budgets_ok = budgets_ok and Room._obstacle_budget(ground_of) == spec[1]
	_check(budgets_ok, "OBSTACLES: the obstacle budget follows the ground's area at the one-screen room's density (1 x 1: 2, 2 x 1: 4, 1 x 2: 7, 3 x 2: 25, 3 x 3: 44)")
	# 出生点: 有堆的站在自己那一堆里; 远程怪站在堆的后半边(靠后墙), 没有堆就站房间的后半边; 堆被障碍占了才站到堆外面
	var foot := Vector2(77.0, 33.0)
	var none: Array[Vector2] = []
	var home := Rect2(600.0, 600.0, 340.0, 140.0)
	var in_pack := bare._pick_point(rng, inner, foot, no_blocks, no_doors, none, home, false)
	var in_back := bare._pick_point(rng, inner, foot, no_blocks, no_doors, none, home, true)
	var room_back := bare._pick_point(rng, inner, foot, no_blocks, no_doors, none, Rect2(), true)
	var over: Array[Rect2] = [home.grow(20.0)]
	var pushed_out := bare._pick_point(rng, inner, foot, over, no_doors, none, home, false)
	_check(home.has_point(in_pack) and home.has_point(in_back) and in_back.y < home.get_center().y and inner.has_point(room_back) and room_back.y < inner.get_center().y
		and inner.has_point(pushed_out) and not home.grow(20.0).has_point(pushed_out),
		"SPOT: a monster with a pack is placed inside it; a ranged one in the pack's back half (the room's when there is no pack); a pack buried under an obstacle sends its monsters outside it")
	# 远程怪不刷在门边上: 门落点在正中时它离落点至少 120(远程怪不放宽到"不管离门多近"那一档); 落点密到 120 以外站不了人时不站房间正中,
	# 挑一个离落点最远的点
	var mid: Array[Vector2] = [inner.get_center()]
	var kept_away := bare._pick_point(rng, inner, foot, no_blocks, mid, none, Rect2(), true)
	var everywhere: Array[Vector2] = []
	for x in range(int(inner.position.x) + 50, int(inner.end.x), 100):
		for y in range(int(inner.position.y) + 50, int(inner.end.y), 100):
			everywhere.append(Vector2(x, y))
	var farthest := bare._pick_point(rng, inner, foot, no_blocks, everywhere, none, Rect2(), true)
	_check(inner.has_point(kept_away) and kept_away.distance_to(inner.get_center()) >= 120.0 and farthest != inner.get_center() and bare._nearest(farthest, everywhere) >= 50.0,
		"SPOT: a ranged monster keeps 120 px from a door landing in the middle of the room, and when landings cover the room it takes the farthest spot there is rather than the centre  [%.0f of a possible 71]" % bare._nearest(farthest, everywhere))
	bare.free()

	# 场景里(两行, 每行一个字符是一个单元): 起点(0, 0) 右边是 3 x 2 的大房间、上面是 2 x 2 的精英房、下面是一格的普通房, 大房间再往右是 3 x 2 的 Boss 房
	#   EE S 111222333 BBB
	#   EE X 111222333 BBB
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(START), RoomDef.new(Vector2i(1, 0), Vector2i(3, 2)), RoomDef.new(Vector2i(4, 0), Vector2i(3, 2), RoomDef.Kind.BOSS),
		RoomDef.new(Vector2i(0, -2), Vector2i(2, 2), RoomDef.Kind.ELITE), RoomDef.new(Vector2i(0, 1)),
	], START, Vector2i(4, 0))
	var def := _make_dungeon("packs", "Packs", 1)
	def.monsters = [_allow("slime"), _allow("spore_slime"), _allow("ogre", 0.35)]
	def.elites = [_allow("ogre")]
	def.elite_count = Vector2i(1, 2)
	layout.rng_seed = 7
	var main := await _spawn()
	var game := _game(main)
	var hud: CanvasLayer = main.get_node("HUD")
	await game.enter_dungeon(def, layout)
	await _settle(main)
	var d := _dungeon(main)

	# 大房间(3 x 2 = 600 怪物值): 6 堆、每堆的只数相差不超过 1、都站在自己那一堆里; 远程怪(孢子史莱姆)站在自己那一堆的后半边、
	# 离每个门的落点至少 120。换 8 个种子都是这样
	var shape_ok := true
	var split_ok := true
	var inside_ok := true
	var back_ok := true
	var away_ok := true
	var valid_ok := true
	var points_ok := true
	var hud_ok := true
	var seen_ranged := 0
	var ranged_bad: Array[String] = []
	var clear_min := 1.0e9   # 这几个种子里障碍离怪物的堆最近多远
	var near_seeds := 0      # 最近的一块离一堆不到 40 px 的种子
	for seed_value in range(1, 9):
		layout.rng_seed = seed_value
		d.build(layout)
		d.jump_to(Vector2i(2, 0))
		_pacify(main)   # 先按住怪再推帧: 出生点要比的是刷出来那一刻的位置(怪一进场景树就按全局随机数瞎逛, 推两帧能挪出好几像素)
		await _step(2)
		var r := d.room
		shape_ok = shape_ok and r.packs.size() == 6 and r.pack_of.size() == r.monsters.size()
		var per_pack: Array[int] = []
		per_pack.resize(r.packs.size())
		per_pack.fill(0)
		var landings := _landings_of(r)
		for i in r.monsters.size():
			var m := r.monsters[i]
			var local := r.to_local(m.global_position)
			var k: int = r.pack_of[i]
			per_pack[k] += 1
			inside_ok = inside_ok and r.packs[k].grow(1.0).has_point(local)
			if m.def.id == "spore_slime":
				seen_ranged += 1
				var back: bool = local.y < r.packs[k].get_center().y
				var door_d: float = Room._nearest(local, landings)
				back_ok = back_ok and back
				away_ok = away_ok and door_d >= 120.0
				if not (back and door_d >= 120.0):
					ranged_bad.append("seed %d: No.%d at (%.0f, %.0f), pack centre y %.0f, %.0f from a landing" % [seed_value, i, local.x, local.y, r.packs[k].get_center().y, door_d])
		split_ok = split_ok and per_pack.max() - per_pack.min() <= 1
		valid_ok = valid_ok and _content_is_valid(r)
		points_ok = points_ok and r.points_used == _cost_of(_ids_of(r)) and r.points_budget() == 600
		hud_ok = hud_ok and _hud_label(main, "points") == "Points  %d / %d" % [r.points_used, 600]
		var clear_now := _pack_clearance(r)
		clear_min = minf(clear_min, clear_now)
		if clear_now < 110.0:
			near_seeds += 1
	_check(clear_min >= 33.0 and near_seeds > 0,
		"PACKS: obstacles keep at least 33 px clear of every monster pack, and still come right up to that margin (closest %d px; %d of eight seeds have an obstacle within 110 px of a pack)" % [roundi(clear_min), near_seeds])
	_check(shape_ok and split_ok and inside_ok and valid_ok and points_ok and hud_ok,
		"PACKS: in a room of six units the monsters are split into six packs (counts differing by at most one), each standing inside its pack, clear of the obstacles and the door landings; the room's points spent show on the HUD (used / 600)  %s" % _hud_label(main, "points"))
	_check(seen_ranged >= 8 and back_ok and away_ok, "PACKS: every ranged monster stands in the back half of its pack and at least 120 px from every door landing (%d ranged over eight seeds)  %s" % [seen_ranged, "; ".join(ranged_bad)])

	# 一格的普通房(下面): 不分堆, 怪在整个房间里散开
	d.jump_to(Vector2i(0, 1))
	await _step(2)
	_pacify(main)
	var small := d.room
	_check(small.units() == 1 and small.packs.is_empty() and not small.monsters.is_empty() and small.pack_of.all(func(k: int) -> bool: return k == -1) \
		and _content_is_valid(small) and small.points_budget() == 100, "PACKS: a one-unit room has no packs - its monsters scatter over the whole room as before")
	# HUD 上的怪物值: 清空以后再进来还写着当初刷了多少; 重打(新布局)从头算
	var used: int = small.points_used
	_kill_all(main)
	await _step(5)
	d.jump_to(START)
	d.jump_to(Vector2i(0, 1))
	await _step(2)
	var kept: bool = d.room.monsters.is_empty() and d.room.points_used == used and _hud_label(main, "points") == "Points  %d / 100" % used
	d.jump_to(START)
	await _step(2)
	var fresh: bool = _hud_label(main, "points") == "Points  0 / 100" and d.room.points_used == 0
	_check(used > 0 and kept and fresh, "POINTS: the HUD shows what a room was drawn for (used / the room's points); a cleared room keeps its number when re-entered, the start room shows none  [%s]" % _hud_label(main, "points"))
	# 重新开始(新的布局): 从头算 —— 换成一个什么都不刷的地牢定义, 刚才有怪的那个格子不再留着上一趟的怪物值
	d.def = GameData.DungeonDef.new("empty", "Empty", 1, 1)
	d.build(layout)
	d.jump_to(Vector2i(0, 1))
	await _step(2)
	var wiped: bool = d.room.monsters.is_empty() and d.room.points_used == 0 and _hud_label(main, "points") == "Points  0 / 100"
	d.def = def
	d.build(layout)
	_check(wiped, "POINTS: starting over clears the count - a room that spawns nothing shows none, even where a monster room used to be  [%s]" % _hud_label(main, "points"))

	# 精英房(2 x 2 = 400 怪物值): 排在最前面的是精英(1 ~ 2 只, 换种子两头都抽得到), 后面是照普通房间取的小怪(普通身份);
	# 用了的怪物值 = 精英的 + 小怪的(小怪取到放不下: 比 400 只少一点)
	await _mouse_move(Vector2(-200.0, -200.0))   # 鼠标挪到屏幕外面: 别悬在哪只白名怪身上
	var lead_least := 99
	var lead_most := 0
	var elite_ok := true
	var elite_hud := true
	for seed_value in range(1, 11):
		layout.rng_seed = seed_value
		d.build(layout)
		d.jump_to(Vector2i(0, -2))
		await _step(2)
		_pacify(main)
		var r := d.room
		var lead := 0
		for m in r.monsters:
			if m.rank == Monster.Rank.ELITE:
				lead += 1
		lead_least = mini(lead_least, lead)
		lead_most = maxi(lead_most, lead)
		elite_ok = elite_ok and r.packs.size() == 4 and r.monsters.size() > lead \
			and r.monsters.slice(0, lead).all(func(m: Monster) -> bool: return m.def.id == "ogre" and m.tag.visible) \
			and r.monsters.slice(lead).all(func(m: Monster) -> bool: return m.rank == Monster.Rank.NORMAL and not m.tag.visible) and _content_is_valid(r)
		var minions: int = r.points_used - 50 * lead
		elite_hud = elite_hud and minions <= 400 and minions > 380 and _hud_label(main, "points") == "Points  %d / 400" % r.points_used and hud._banner.text.begins_with("ELITE")
	_check(lead_least == 1 and lead_most == 2 and elite_ok and elite_hud,
		"ELITE ROOM: the room leads with its elites (1 ~ 2 over ten seeds: %d ~ %d), green names always shown, and fills up with normal monsters drawn for the room's points; the HUD counts the elites' cost on top  %s" % [lead_least, lead_most, _hud_label(main, "points")])
	# Boss 房(3 x 2): Boss 的 500 也算在用了的怪物值里(500 + 5 只史莱姆跟班 = 600)
	d.jump_to(Vector2i(4, 0))
	await _step(2)
	_pacify(main)
	var boss_room := d.room
	_check(boss_room.monsters[0].rank == Monster.Rank.BOSS and boss_room.points_used == 600 and boss_room.points_budget() == 600 and boss_room.packs.size() == 6 \
		and _hud_label(main, "points") == "Points  600 / 600", "POINTS: the boss's own cost counts too (500 + five slime minions = the room's 600)  [%s]" % _hud_label(main, "points"))
	# 没配 elites 的地牢: 精英房里没有精英, 按普通房间刷
	d.def = _make_dungeon("plain", "Plain", 1)
	d.build(layout)
	d.jump_to(Vector2i(0, -2))
	await _step(2)
	_pacify(main)
	_check(not d.room.monsters.is_empty() and d.room.monsters.all(func(m: Monster) -> bool: return m.rank == Monster.Rank.NORMAL) and d.room.points_used <= 400,
		"ELITE ROOM: without elite spawns the elite room is a normal room - no elite, no elite cost  [%s]" % _hud_label(main, "points"))
	# 状态面板多了一行: 底边还在地面(y = 336)上面, 不挡场地
	await _step(2)
	var panel: Rect2 = (hud._status as Control).get_global_rect()
	_check(hud._status.visible and panel.end.y <= 336.0 and panel.position.x >= 640.0, "HUD: with the points row added the status panel still ends above the ground (y <= 336)  [bottom %.0f]" % panel.end.y)
	await _drop(main)

# ---------------------------------------------------------------- 怪物的招: 多段普攻 / 技能 / 魔法型 / 经验
## 怪物表里的招: 普攻能写多段、技能带冷却 / 距离 / 权重, 判定段同 skills.json(近身 / 飞行物 / 持续区域 + 减益);
## 魔法型(magic)、防御、经验写在怪物表里; spawn 出来的怪带着自己的一份; 写错的地方 MonsterDB 会报出来
func _test_monster_moves_config() -> void:
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "MONSTER MOVES CONFIG: monsters.json loads without errors  %s" % str(MonsterDB.errors))
	var slime := MonsterDB.monster("slime")
	var blade := MonsterDB.monster("blade_slime")
	var hex_ := MonsterDB.monster("hex_slime")
	var spore := MonsterDB.monster("spore_slime")
	var warlord := MonsterDB.monster("ogre_warlord")
	_check(slime != null and slime.attack != null and slime.attack.segments.is_empty() and slime.skills.is_empty() and slime.exp == 5
		and slime.defense == 0.0 and slime.magic_defense == 0.0 and not slime.attack.magic and slime.keep_distance == 0.0,
		"MONSTER MOVES CONFIG: the old single-segment attack still reads as one move with no skills; the old monsters have no defenses, no distance to keep, physical attacks")
	var a: AttackDef = blade.attack if blade != null else null
	var second: AttackDef = a.segments[0] if a != null and not a.segments.is_empty() else null
	_check(a != null and a.kind == AttackDef.Kind.MELEE and a.damage == 5 and is_equal_approx(a.active_from, 0.12) and is_equal_approx(a.active_to, 0.2)
		and is_equal_approx(a.duration, 0.7) and a.lunge == 247.0 and a.segments.size() == 1 and second != null and second.damage == 7
		and is_equal_approx(second.active_from, 0.34) and is_equal_approx(second.active_to, 0.44) and second.duration == a.duration
		and second.anim == a.anim and second.lunge == a.lunge and second.knockback == 494.0 and a.knockback == 165.0 and not a.magic,
		"MONSTER MOVES CONFIG: a basic attack written with hits is two segments in a row (5, then 7); each segment carries the motion's animation / length / lunge and its own numbers")
	_check(hex_ != null and hex_.attack != null and hex_.attack.magic and hex_.defense == 20.0 and hex_.magic_defense == 60.0 and hex_.exp == 8
		and hex_.skills.size() == 1 and hex_.skills[0].display_name == "Hex Bolt" and hex_.skills[0].cooldown == 5.0 and hex_.skills[0].range == Vector2(0.0, 549.0)
		and hex_.skills[0].weight == 1.0 and hex_.skills[0].attack.kind == AttackDef.Kind.SHOT and hex_.skills[0].attack.magic
		and hex_.skills[0].attack.shot_speed == 713.0 and hex_.skills[0].attack.range == 987.0 and not hex_.skills[0].attack.pierce
		and hex_.skills[0].attack.debuff == {"name": "Hexed", "time": 4.0, "stats": {"move_speed": -30.0}}
		and hex_.skills[0].attack.fx_color == Color("c07cf0") and is_equal_approx(hex_.skills[0].attack.fx_size, 0.8) and hex_.attack.fx_color == Color("c07cf0"),
		"MONSTER MOVES CONFIG: a magic monster: a magic basic attack, defenses and exp of its own, and a skill that throws a non-piercing magic bolt that reaches 549 px and leaves a slow")
	_check(spore != null and spore.attack == null and spore.keep_distance == 658.0 and spore.skills.size() == 2
		and spore.skills[0].display_name == "Spore Shot" and spore.skills[0].cooldown == 2.5 and spore.skills[0].range == Vector2(329.0, 1426.0)
		and spore.skills[0].attack.kind == AttackDef.Kind.SHOT and not spore.skills[0].attack.pierce and not spore.skills[0].attack.super_armor
		and spore.skills[1].display_name == "Spore Burst" and spore.skills[1].cooldown == 8.0 and spore.skills[1].range == Vector2(0.0, 357.0) and spore.skills[1].attack.super_armor
		and spore.skills[1].attack.kind == AttackDef.Kind.FIELD and spore.skills[1].attack.field_time == 3.0 and is_equal_approx(spore.skills[1].attack.interval, 0.6)
		and spore.skills[1].attack.radius == Vector2(302.0, 121.0) and spore.skills[1].attack.reach == 0.0 and not spore.skills[1].attack.follow
		and str(spore.skills[1].attack.debuff["name"]) == "Spored" and spore.skills[1].attack.debuff["stats"] == {"atk": -20.0, "matk": -20.0},
		"MONSTER MOVES CONFIG: a ranged monster: no basic attack, a distance to keep, a projectile skill with a minimum range and an armoured field skill that opens under its own feet")
	var spin: AttackDef = warlord.skills[0].attack if warlord != null and not warlord.skills.is_empty() else null
	_check(warlord != null and warlord.attack != null and warlord.attack.segments.size() == 1 and warlord.skills.size() == 3 and spin != null
		and warlord.skills[0].display_name == "Whirlwind" and warlord.skills[0].weight == 2.0 and warlord.skills[0].cooldown == 7.0 and warlord.skills[0].range == Vector2(0.0, 411.0)
		and spin.segments.size() == 2 and spin.super_armor and spin.launch == 0.0 and (spin.segments[1] as AttackDef).launch == 1042.0
		and warlord.skills[1].display_name == "Ground Slam" and warlord.skills[1].attack.kind == AttackDef.Kind.FIELD and warlord.skills[1].attack.reach == 247.0
		and warlord.skills[1].attack.field_time == 2.5 and str(warlord.skills[1].attack.debuff["name"]) == "Slowed"
		and warlord.skills[2].display_name == "Rock Throw" and warlord.skills[2].range == Vector2(549.0, 1755.0) and warlord.skills[2].attack.kind == AttackDef.Kind.SHOT
		and warlord.skills[2].attack.shot_speed == 1426.0 and warlord.exp == 220 and warlord.keep_distance == 0.0,
		"MONSTER MOVES CONFIG: a boss with a two-hit basic attack and three skills of every kind (a three-hit combo, a field in front, a long-range rock), each with its own cooldown / range / weight")

	# spawn: 每一招(连同后面几段)都是这只怪自己的一份, 防御 / 经验 / 保持距离也套上来; 改一只怪不碰表
	var w := MonsterDB.spawn("ogre_warlord")
	var copies: bool = w != null and w.skills.size() == 3 and w.exp == 220 and w.keep_distance == 0.0 and w._skill_cooldowns.size() == 3 and float(w._skill_cooldowns[2]) == 0.0
	if w != null:
		copies = copies and w.attack != warlord.attack and w.attack.segments[0] != warlord.attack.segments[0]
		for i in 3:
			copies = copies and w.skills[i] != warlord.skills[i].attack
			for seg in w.skills[i].segments:
				copies = copies and not warlord.skills[i].attack.segments.has(seg)
		w.attack.damage = 999
		w.skills[2].damage = 999
		w.free()
	var h := MonsterDB.spawn("hex_slime")
	var plain := MonsterDB.spawn("slime")
	_check(copies and warlord.attack.damage == 14 and warlord.skills[2].attack.damage == 20
		and h != null and h.defense == 20 and h.magic_defense == 60 and h.exp == 8 and h.attack != hex_.attack
		and plain != null and plain.skills.is_empty() and plain.exp == 5,
		"MONSTER MOVES CONFIG: spawn hands the monster its own copy of every move (the later segments too), its defenses, its exp; changing a copy never touches the table")
	if h != null:
		h.free()
	if plain != null:
		plain.free()

	# 写错的配置会被报出来(直接喂一份坏数据, 不动真正的配置文件)
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "m_both", "name": "Both", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10,
			"attack": {"hits": [{"from": 0.1, "to": 0.2, "box": [1, 0, 20, 20], "lunge": 5}], "damage": 5, "active_to": 0.3, "magic": "yes", "fx": {"color": "blue", "size": 0}}},
		{"id": "m_summon", "name": "Summoner", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "exp": 1.5, "def": -1,
			"skills": [
				{"name": "Pet", "hits": [{"kind": "summon", "from": 0.1, "monster": "shadow_clone", "time": 3}]},
				{"name": "No Hits"},
				{"name": "Late", "hits": [{"kind": "shot", "from": 0.9, "box": [0, 0, 20, 20]}]},
				"junk",
			]},
		{"id": "m_badskill", "name": "Bad Skill", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10,
			"skills": [
				{"name": "Overlap", "duration": 0.5, "range": [5, 2], "cooldown": -1, "weight": 0, "extra": 1,
					"hits": [{"from": 0.1, "to": 0.3, "box": [1, 0, 20, 20]}, {"from": 0.2, "to": 0.4, "box": [1, 0, 20, 20]}, {"from": 0.3, "to": 0.6, "box": [1, 0, 20, 20]}]},
				{"name": "Bad Shot", "hits": [{"kind": "shot", "from": 0.1, "box": [0, 0, 0, 20], "speed": 0, "range": -5, "pierce": "yes", "debuff": {"name": "", "time": 0, "stats": {"luck": -1}}}]},
				{"name": "Bad Field", "hits": [{"kind": "field", "from": 0.1, "time": 0, "interval": -1, "radius": [0, 30], "reach": -3, "follow": 1}]},
				{"name": "Weak Hex", "hits": [{"from": 0.1, "to": 0.2, "box": [1, 0, 20, 20], "debuff": {"name": "Test Weak", "time": -2, "stats": {"atk": "low", "def": -5}}}]},
			]},
		{"id": "m_old", "name": "Old", "scene": "res://scenes/ogre.tscn", "hp": 10, "cost": 10, "exp_table": "slime"},
	]})
	MonsterDB._loaded = true   # 不然下面第一次查询会去重新读真正的配置文件
	var bad := MonsterDB.errors
	var keep := MonsterDB.ids()
	_check(keep == ["m_both", "m_summon", "m_badskill", "m_old"], "MONSTER MOVE VALIDATION: broken moves are reported instead of crashing (every monster is kept, %d)  %s" % [keep.size(), str(keep)])
	_check(bad.size() == 36
		and _reports(bad, "hits[0] 里有不认识的字段 'lunge'") and _reports(bad, "写了 hits(多段判定)就不能再写单段的 damage") and _reports(bad, "就不能再写单段的 active_to")
		and _reports(bad, "的 magic 只能是 true / false") and _reports(bad, "fx.color 要是一个颜色") and _reports(bad, "fx.size 要 > 0")
		and _reports(bad, "exp(1 级时的经验) 要是一个 >= 0 的整数") and _reports(bad, "的 def(物理防御) 要是一个 >= 0 的数")
		and _reports(bad, "怪物 'm_summon' 的招里召的小弟 'shadow_clone' 在怪物表里不存在") and _reports(bad, "技能的判定段要写在 hits 里") and _reports(bad, "from(0.90) 超过了动作的时长 duration(0.40)") and _reports(bad, "skills[3] 不是一个对象")
		and _reports(bad, "skills[2] 的 hits[0] 的 speed 要 > 0") and str(bad).count("的 range 要 > 0") == 2 and str(bad).count("extra") == 1
		and _reports(bad, "range 要是 [最近, 最远]") and _reports(bad, "skills[0] 的 cooldown 要是一个 >= 0 的数") and _reports(bad, "skills[0] 的 weight 要 > 0") and _reports(bad, "skills[0] 里有不认识的字段 'extra'")
		and str(bad).count("和上一段判定在时间上重叠了") == 2 and _reports(bad, "to(0.60) 超过了动作的时长 duration(0.50)")
		and _reports(bad, "向前长度和高度要 > 0") and _reports(bad, "的 speed 要 > 0") and _reports(bad, "的 range 要 > 0") and _reports(bad, "pierce 只能是 true / false")
		and _reports(bad, "减益要有 name") and _reports(bad, "里有不认识的属性 'luck'") and _reports(bad, "debuff 的 time 要 > 0") and _reports(bad, "stats.atk 要是一个数")
		and _reports(bad, "的 time 要 > 0") and _reports(bad, "的 interval 要 > 0") and _reports(bad, "radius 要是 [x, y]") and _reports(bad, "的 reach 要是一个 >= 0 的数") and _reports(bad, "follow 只能是 true / false")
		and _reports(bad, "里有不认识的字段 'exp_table'"),
		"MONSTER MOVE VALIDATION: all %d problems in the broken moves are reported (expected 36, each once): single-segment keys next to hits, a summon naming a creature that is not in the table, a late release, a bad range / cooldown / weight, overlapping hits and a window past the motion, bad boxes / speeds / debuffs / fields, the old exp_table  %s" % [bad.size(), str(bad)])
	var both := MonsterDB.monster("m_both")
	var summoner := MonsterDB.monster("m_summon")
	var badskill := MonsterDB.monster("m_badskill")
	_check(both != null and both.attack != null and both.attack.segments.is_empty() and both.attack.damage == 10 and not both.attack.magic and both.attack.fx_size == 1.0
		and both.attack.fx_color == AttackDef.new().fx_color,
		"MONSTER MOVE VALIDATION: an attack that mixes both writings keeps only its hits with the default numbers (damage 10, physical, plain fx)")
	_check(summoner != null and summoner.skills.size() == 2 and summoner.skills[0].display_name == "Pet" and summoner.skills[1].display_name == "Late"
		and is_equal_approx(summoner.skills[1].attack.active_from, 0.4)
		and summoner.skills[1].attack.active_to == summoner.skills[1].attack.active_from and summoner.skills[1].attack.shot_speed == MonsterDB.DEFAULT_SHOT_SPEED
		and summoner.exp == 0 and summoner.defense == 0.0,
		"MONSTER MOVE VALIDATION: a skill with no usable hit is dropped, a summon naming a missing creature is kept and reported (the summoner keeps both skills); a release later than the motion is pulled back to its end; a fractional exp and a negative defense become 0")
	_check(badskill != null and badskill.skills.size() == 4 and badskill.skills[0].range == Vector2(0.0, 53.0) and badskill.skills[0].cooldown == 5.0 and badskill.skills[0].weight == 1.0
		and badskill.skills[0].attack.segments.size() == 2,
		"MONSTER MOVE VALIDATION: a broken skill range / cooldown / weight fall back to the attack range (this monster writes none, so it is derived from its longest move: 21 + the hurt circle 32 = 53, task 75), 5 s and a weight of 1; overlapping hits are still all read")
	var poor: AttackDef = badskill.skills[1].attack if badskill != null and badskill.skills.size() > 1 else null
	var swamp: AttackDef = badskill.skills[2].attack if badskill != null and badskill.skills.size() > 2 else null
	var weak: AttackDef = badskill.skills[3].attack if badskill != null and badskill.skills.size() > 3 else null
	_check(poor != null and poor.kind == AttackDef.Kind.SHOT and poor.shot_speed == MonsterDB.DEFAULT_SHOT_SPEED and poor.range == MonsterDB.DEFAULT_SHOT_RANGE and poor.pierce
		and poor.box == AttackDef.new().box and poor.debuff.is_empty(),
		"MONSTER MOVE VALIDATION: a broken shot gets the default speed / range / box, pierces, and loses a debuff without a name")
	_check(swamp != null and swamp.kind == AttackDef.Kind.FIELD and swamp.field_time == 1.0 and swamp.interval == MonsterDB.DEFAULT_FIELD_INTERVAL
		and swamp.radius == MonsterDB.DEFAULT_FIELD_RADIUS and swamp.reach == 0.0 and not swamp.follow,
		"MONSTER MOVE VALIDATION: a broken field lasts 1 s with the default interval / radius, opens under the monster and stays put")
	_check(weak != null and weak.debuff == {"name": "Test Weak", "time": 1.0, "stats": {"def": -5.0}},
		"MONSTER MOVE VALIDATION: a debuff with a bad time keeps its good stats and lasts 1 s; an unknown stat is dropped")
	_check(MonsterDB.has("m_old") and MonsterDB.monster("m_old").exp == 0,
		"MONSTER MOVE VALIDATION: the old exp_table is no longer a field of the monster table (reported; the monster's exp stays 0)")
	# 重新读真正的配置
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and MonsterDB.monster("spore_slime").skills.size() == 2, "MONSTER MOVE VALIDATION: the real table loads again after the broken one")

## 怪物出招(和 DNF 的怪物一样按冷却和距离): 两段的普攻挨两下; 技能按距离 / 冷却 / 权重抽; 远程怪放飞行物、脚下放区域、
## 给人物上减益, 都和人物的同一套规则(攻击者是那只怪、打中了它不顿帧); 远程怪保持距离; 魔法型的攻击吃人物的魔法防御
func _test_monster_moves() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	_pacify(main)
	var lane := 416.0
	player.max_hp = 5000
	player.hp = 5000
	var hits := [0]
	var total := [0]
	var attackers: Array = []
	var casts: Array = []
	var on_hit := func(attacker: Entity, target: Entity, _hitbox: Hitbox, damage: int) -> void:
		if target == player:
			hits[0] += 1
			total[0] += damage
			attackers.append(attacker)
	var on_cast := func(m: Monster, s: MonsterDef.Skill) -> void:
		casts.append([m, s.display_name])
	battle.hit_landed.connect(on_hit)
	battle.monster_skill.connect(on_cast)

	# 两段的普攻(利刃史莱姆): 一招里先后两下, 每一下是新的判定框、各掷各的命中; 播完没有第三下
	var blade := _spawn_monster(main, "blade_slime", Vector2(700.0, lane))
	player.global_position = _at(main, Vector2(660.0, lane))
	await _step(2)
	blade.facing = -1
	var first: AttackDef = blade.attack
	var second: AttackDef = blade.attack.segments[0]
	var both_hits := _damage(blade, player, first) + _damage(blade, player, second)
	var hp0 := player.hp
	_check(blade.start_attack(blade.attack) and _strikes_of(blade).is_empty() and blade.state == Entity.State.ATTACK,
		"MULTI-HIT: the two-hit basic attack starts like any move; nothing is active before the first window")
	var landed := await _until(func() -> bool: return hits[0] >= 2, 90)
	_check(landed and hits[0] == 2 and player.hp == hp0 - both_hits and attackers == [blade, blade],
		"MULTI-HIT: the player in front of it is struck twice by one move, 5 and then 7 (%d in all)" % both_hits)
	await _step(30)
	_check(hits[0] == 2 and _strikes_of(blade).is_empty() and blade.state != Entity.State.ATTACK, "MULTI-HIT: ...and that is the whole move: nothing further comes out of it")

	# 出哪一招: 同格时在"间隔过了、冷却好了、距离合适"的招里按权重抽(战争领主: 普攻 0 ~ 343, 旋风斩 0 ~ 411 权重 2, 震地 0 ~ 603, 投石 549 ~ 1755)
	await _clear_field(main)
	var lord := _spawn_monster(main, "ogre_warlord", Vector2(900.0, lane))
	var tally := func(dist: float) -> Dictionary:
		var c := {}
		for i in 400:
			var pick: int = lord._pick_move(dist)
			c[pick] = int(c.get(pick, 0)) + 1
		return c
	var close: Dictionary = tally.call(100.0)
	_check(close.size() == 3 and close.has(Monster.BASIC) and close.has(0) and close.has(1) and absi(int(close[0]) - 200) < 45
		and absi(int(close[1]) - 100) < 40 and absi(int(close[Monster.BASIC]) - 100) < 40,
		"MONSTER SKILLS: up close the warlord rolls a die between its basic attack, Whirlwind and Ground Slam by weight (1 : 2 : 1)  %s" % str(close))
	var mid: Dictionary = tally.call(380.0)
	_check(tally.call(480.0) == {1: 400} and tally.call(700.0) == {2: 400} and tally.call(1800.0) == {Monster.NO_MOVE: 400}
		and mid.size() == 2 and mid.has(0) and mid.has(1),
		"MONSTER SKILLS: the distance picks the skill: 480 px only Ground Slam reaches, 700 px only Rock Throw, past every range nothing; at 380 px the basic attack is out but Whirlwind and Ground Slam are in")
	lord._cooldown = 0.5
	_check(lord._pick_move(100.0) == Monster.NO_MOVE, "MONSTER SKILLS: right after a move the interval between moves (attack_cooldown) blocks every move, skills included")
	lord._cooldown = 0.0
	lord._skill_cooldowns = PackedFloat32Array([0.0, 3.0, 0.0])
	var resting: Dictionary = tally.call(100.0)
	_check(resting.size() == 2 and resting.has(Monster.BASIC) and resting.has(0) and lord._pick_move(480.0) == Monster.NO_MOVE,
		"MONSTER SKILLS: a skill on cooldown leaves the die (Ground Slam cooling: up close only the basic attack and Whirlwind, at 480 px nothing)")
	lord.global_position = _at(main, Vector2(1100.0, 300.0))
	lord.aggro_range = 10.0
	lord._cooldown = 2.0
	lord._skill_cooldowns = PackedFloat32Array([1.0, 0.0, 5.0])
	lord.ai_enabled = true
	await _step(60)
	_check(absf(lord._cooldown - 1.0) < 0.05 and lord._skill_cooldowns[0] < 0.01 and lord._skill_cooldowns[1] < 0.01 and absf(lord._skill_cooldowns[2] - 4.0) < 0.05,
		"MONSTER SKILLS: the move interval and every skill's cooldown run down with time (1 s later: 2 -> 1, 1 -> 0, 5 -> 4)")
	lord.ai_enabled = false

	# 真的出招: 人物在跟前, 候选里只有旋风斩(其余的技能压着冷却、普攻的距离调成 0): 出招、报技能名、冷却开始走、三下都打在人物身上
	lord.aggro_range = 520.0
	lord.global_position = _at(main, Vector2(760.0, lane))
	lord.attack_range = 0.0
	lord._cooldown = 0.0
	lord._skill_cooldowns = PackedFloat32Array([0.0, 99.0, 99.0])
	player.reset(_at(main, Vector2(690.0, lane)))
	player.max_hp = 5000
	player.hp = 5000
	await _step(2)
	var whirl: AttackDef = lord.skills[0]
	var spin_damage := _damage(lord, player, whirl) + _damage(lord, player, whirl.segments[0]) + _damage(lord, player, whirl.segments[1])
	var n0: int = hits[0]
	var sum0: int = total[0]
	lord.ai_enabled = true
	await _step(1)
	_check(lord.state == Entity.State.ATTACK and lord.attack_def == whirl and lord.facing == -1 and casts == [[lord, "Whirlwind"]]
		and is_equal_approx(lord._skill_cooldowns[0], 8.0) and is_equal_approx(lord._cooldown, 2.8) and _floating(main, "Whirlwind"),
		"MONSTER SKILLS: the AI casts Whirlwind when it is the skill in range: its own cooldown (7 s) and the move interval (1.8 s) start with the motion's length added, and its name floats over the monster")
	lord.ai_enabled = false
	var spun := await _until(func() -> bool: return hits[0] >= n0 + 3, 90)
	_check(spun and total[0] == sum0 + spin_damage and player.is_airborne() and attackers.slice(-3) == [lord, lord, lord],
		"MONSTER SKILLS: Whirlwind is a three-hit combo (10 + 10 + 16 before defense, %d in all) and the last hit launches the player" % spin_damage)
	await _until(func() -> bool: return lord.state != Entity.State.ATTACK, 40)
	_check(hits[0] == n0 + 3 and lord._skill_cooldowns[0] > 4.0, "MONSTER SKILLS: ...and Whirlwind is then out of the running for a while (cooling)")

	# 投石: 人物在 700 px 外(只有投石够得着: 别的招最远 603, 投石 549 起): 到了时刻从怪物身上飞出去一块石头, 朝它面对的方向飞, 打中人物挑飞, 不穿透, 怪物不顿帧
	await _clear_field(main)
	player.reset(_at(main, Vector2(250.0, lane)))
	player.max_hp = 5000
	player.hp = 5000
	lord = _spawn_monster(main, "ogre_warlord", Vector2(950.0, lane))
	lord.attack_range = 0.0
	lord._skill_cooldowns = PackedFloat32Array([99.0, 99.0, 0.0])
	await _step(2)
	var rock: AttackDef = lord.skills[2]
	n0 = hits[0]
	sum0 = total[0]
	lord.ai_enabled = true
	var flying := await _until(func() -> bool: return not battle.hazards.is_empty(), 25)
	var stone: Projectile = battle.hazards[0] if not battle.hazards.is_empty() else null
	lord.ai_enabled = false
	_check(flying and stone != null and stone is Projectile and stone.caster == lord and stone.get_parent() == lord.get_parent() and stone.facing == -1
		and stone.hitboxes.size() == 1 and stone.hitboxes[0].attacker == lord and stone.def == rock and casts.slice(-1) == [[lord, "Rock Throw"]],
		"MONSTER SKILLS: Rock Throw puts a stone into the room at its release moment, flying the way the monster faces; the attacker on the stone's hitbox is the monster")
	var stoned := await _until(func() -> bool: return hits[0] > n0, 90)
	_check(stoned and total[0] == sum0 + _damage(lord, player, rock) and player.is_airborne() and battle.hazards.is_empty() and lord.hitstop == 0.0
		and attackers.slice(-1) == [lord],
		"MONSTER SKILLS: the stone flies the 700 px, hits the player for the rock's damage, launches him and is spent (no piercing); the monster behind gets no hitstop")

	# 远程怪(孢子史莱姆, 没有普攻): 人物在 400 px 外, 同格就吐孢子弹
	await _clear_field(main)
	player.reset(_at(main, Vector2(300.0, lane)))
	player.max_hp = 5000
	player.hp = 5000
	var spore := _spawn_monster(main, "spore_slime", Vector2(700.0, lane))
	await _step(2)
	var puff_skill: AttackDef = spore.skills[0]
	n0 = hits[0]
	sum0 = total[0]
	spore.ai_enabled = true
	flying = await _until(func() -> bool: return not battle.hazards.is_empty(), 16)
	var puff: Projectile = battle.hazards[0] if not battle.hazards.is_empty() else null
	spore.ai_enabled = false
	_check(flying and puff != null and puff is Projectile and puff.caster == spore and puff.def == puff_skill and casts.slice(-1) == [[spore, "Spore Shot"]],
		"MONSTER SKILLS: a ranged monster with no basic attack fights with its skills: 400 px away on the same lane it shoots a Spore Shot")
	var puffed := await _until(func() -> bool: return hits[0] > n0, 90)
	# 孢子弹快了(1042 px/s), 打中这一下落在施放动作还没播完的时候: 等这一招播完再读冷却, 跟原来一样
	await _until(func() -> bool: return spore.state != Entity.State.ATTACK, 40)
	await _step(1)
	_check(puffed and total[0] == sum0 + _damage(spore, player, puff_skill) and battle.hazards.is_empty()
		and spore._skill_cooldowns[0] > 1.0 and spore._skill_cooldowns[0] < 2.95 and spore._skill_cooldowns[1] <= 0.0,
		"MONSTER SKILLS: the spore hits the player for the shot's damage and is spent; that skill is cooling while the other one is still ready")

	# 孢子爆发: 人物贴着它(100 px, 孢子弹要至少 120 px): 脚下开一片区域, 开出来先结算一下, 人物被减弱; 这边的怪不挨打
	spore._cooldown = 0.0
	spore._skill_cooldowns = PackedFloat32Array([99.0, 0.0])
	player.reset(_at(main, Vector2(600.0, lane)))
	player.max_hp = 5000
	player.hp = 5000
	var bystander := _spawn_monster(main, "slime", Vector2(740.0, lane))
	var burst: AttackDef = spore.skills[1]
	var burst_damage := _damage(spore, player, burst)
	var gear_atk := int(player.inventory.stat_totals().get("atk", 0))
	var gear_matk := int(player.inventory.stat_totals().get("matk", 0))
	var spore_hp0 := bystander.hp
	n0 = hits[0]
	sum0 = total[0]
	spore.ai_enabled = true
	await _step(1)
	_check(spore.state == Entity.State.ATTACK and spore.attack_def == burst and casts.slice(-1) == [[spore, "Spore Burst"]],
		"MONSTER SKILLS: the player standing right next to it brings out Spore Burst (the shot needs at least 120 px)")
	spore.ai_enabled = false
	var opened := await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	var cloud: Hazard = battle.hazards[0] if not battle.hazards.is_empty() else null
	var ticked := await _until(func() -> bool: return hits[0] > n0, 4)
	_check(opened and ticked and cloud != null and cloud is Field and cloud.caster == spore and cloud.get_parent() == _room(main).arena
		and cloud.global_position.distance_to(spore.global_position) < 0.5 and player.debuffs.has("Spored") and player.debuffs["Spored"]["source"] == spore and _floating(main, "Spored")
		and player.attack_power == CharacterDB.scaled(CharacterDB.base_stat("attack", player.level) + gear_atk - 20, player.strength, "attack")
		and player.magic_power == CharacterDB.scaled(CharacterDB.base_stat("magic_attack", player.level) + gear_matk - 20, player.intelligence, "magic_attack")
		and spore.hitstop == 0.0,
		"MONSTER SKILLS: Spore Burst opens a field under the monster's own feet (on the arena) and ticks at once: the player inside is hit and left Spored (-20 physical / magic attack); the monster gets no hitstop")
	await _step(200)
	_check(hits[0] == n0 + 5 and total[0] == sum0 + 5 * burst_damage and battle.hazards.is_empty() and bystander.hp == spore_hp0
		and attackers.slice(-5) == [spore, spore, spore, spore, spore],
		"MONSTER SKILLS: the field ticks every 0.6 s for 3 s (five hits in all, no sixth one at the end), never touches a monster on its own side, then disappears")

	# 远程怪保持距离: 招都在冷却时, 逼到 658 的 6 成(约 395)以内它往后退(朝着人物), 395 ~ 658 之间站着, 再远了跟上来
	# (三档距离按新布局拉宽了, 房间左半边站不下 878 px: 把它挪到场地右边再考)。任务 74 起往后退是斜着退: 横向 + 纵深一起让(细节见 _test_ai_retreat)
	spore._skill_cooldowns = PackedFloat32Array([99.0, 99.0])
	spore._cooldown = 0.0
	spore.global_position = _at(main, Vector2(1080.0, lane))
	spore.ai_enabled = true
	player.global_position = _at(main, Vector2(spore.global_position.x - 274.0, lane))
	await _step(1)
	var backs: bool = spore.state == Entity.State.MOVE and spore.velocity.x > 0.0 and absf(spore.velocity.y) > 1.0 and spore.facing == -1
	player.global_position = _at(main, Vector2(spore.global_position.x - 549.0, lane))
	await _step(1)
	var stands: bool = spore.state == Entity.State.IDLE and spore.velocity == Vector2.ZERO
	player.global_position = _at(main, Vector2(spore.global_position.x - 878.0, lane))
	await _step(1)
	var follows: bool = spore.state == Entity.State.MOVE and spore.velocity.x < 0.0 and spore.velocity.y == 0.0
	_check(backs and stands and follows and casts.size() == 4, "MONSTER SKILLS: a ranged monster keeps its distance while its skills cool: too close it backs away facing the player, at home ground it stands, too far it follows")
	spore.ai_enabled = false

	# 魔法型的怪(咒术史莱姆): 咒术弹是魔法的飞行物, 打中了留一个减速 4 秒的减益
	# (人物站远一点: 咒术弹出手那一下的判定框就从它脚前沿身后伸 82 px, 人物的身子探进去的话一出手就打中了)
	await _clear_field(main)
	player.reset(_at(main, Vector2(550.0, lane)))
	player.max_hp = 5000
	player.hp = 5000
	var hex_ := _spawn_monster(main, "hex_slime", Vector2(760.0, lane))
	hex_.attack_range = 0.0
	await _step(2)
	var bolt: AttackDef = hex_.skills[0]
	var speed0 := player.move_speed
	var gear_speed := float(player.inventory.stat_totals().get("move_speed", 0.0))
	n0 = hits[0]
	sum0 = total[0]
	hex_.ai_enabled = true
	flying = await _until(func() -> bool: return not battle.hazards.is_empty(), 16)
	var orb: Projectile = battle.hazards[0] if not battle.hazards.is_empty() else null
	hex_.ai_enabled = false
	_check(flying and orb != null and orb.caster == hex_ and orb.def == bolt and orb.def.magic and casts.slice(-1) == [[hex_, "Hex Bolt"]],
		"MAGIC MONSTER: a magic monster throws Hex Bolt, a magic projectile")
	var hexed := await _until(func() -> bool: return hits[0] > n0, 90)
	_check(hexed and total[0] == sum0 + _damage(hex_, player, bolt) and player.debuffs.has("Hexed") and player.debuffs["Hexed"]["source"] == hex_
		and is_equal_approx(player.move_speed, player._base_move_speed * (1.0 + (gear_speed - 30.0) / 100.0)) and player.move_speed < speed0 and _floating(main, "Hexed"),
		"MAGIC MONSTER: the bolt hits for magic damage and leaves Hexed on the player (30% slower for 4 s)")
	await _step(250)
	_check(not player.debuffs.has("Hexed") and is_equal_approx(player.move_speed, speed0), "MAGIC MONSTER: when Hexed wears off the player's speed is back")

	# 魔法防御有用了: 魔法的攻击按人物的魔法防御减免(物理防御再高也没用), 物理的攻击反过来
	var zap := _damage(hex_, player, hex_.attack)
	var bite_def := MonsterDB.monster("slime").attack
	var bite := _damage(hex_, player, bite_def)
	player.apply_debuff({"name": "Test Ward", "time": 20.0, "stats": {"mdef": 200, "def": 1000}}, hex_)
	var zap2 := _damage(hex_, player, hex_.attack)
	var bite2 := _damage(hex_, player, bite_def)
	_check(zap == 8 and bite > 1 and player.magic_defense >= 200 and player.defense > 1000 and zap2 == 4 and bite2 == 1 and hex_.attack.magic and not bite_def.magic,
		"MAGIC MONSTER: with 200 magic defense the magic bite drops from 8 to 4 while 1000 physical defense does nothing for it - and the other way round for a physical attack (6 -> 1)  [%d -> %d, %d -> %d; mdef %d def %d]" % [zap, zap2, bite, bite2, player.magic_defense, player.defense])
	player.reset(player.global_position)
	# 怪物自己的防御: 20 / 60, 人物打它按防御减免; 减防的减益对它有意义了
	var raw_phys := roundi(float(player.attack_power))      # 人物 100% 的一下: 物理按攻击力
	var raw_magic := roundi(float(player.magic_power))      # 魔法按魔法攻击力
	var phys := AttackDef.make({"damage": 100})
	var spell := AttackDef.make({"damage": 100, "magic": true})
	var soft := _spawn_monster(main, "slime", Vector2(300.0, lane))
	_check(hex_.defense == 20 and hex_.magic_defense == 60 and raw_phys != raw_magic
		and hex_.damage_taken(Hitbox.new(player, phys)) == roundi(raw_phys * 200.0 / 220.0) and hex_.damage_taken(Hitbox.new(player, phys)) < raw_phys
		and hex_.damage_taken(Hitbox.new(player, spell)) == roundi(raw_magic * 200.0 / 260.0) and hex_.damage_taken(Hitbox.new(player, spell)) < raw_magic
		and soft.damage_taken(Hitbox.new(player, spell)) == raw_magic and soft.damage_taken(Hitbox.new(player, phys)) == raw_phys,
		"MAGIC MONSTER: the monster's own defenses are read too: 20 physical / 60 magic defense soften the player's blows each on its own side; a monster without them takes it all")
	hex_.apply_debuff({"name": "Test Break", "time": 5.0, "stats": {"def": -20, "mdef": -60}}, player)
	_check(hex_.defense == 0 and hex_.magic_defense == 0 and hex_.damage_taken(Hitbox.new(player, spell)) == raw_magic and hex_.damage_taken(Hitbox.new(player, phys)) == raw_phys,
		"MAGIC MONSTER: a defense-breaking debuff now means something on a monster (both defenses stripped, the blows land in full)")

	# 放出去的东西不比放出它的实体活得久: 怪死了, 尸体淡出那 1.3 秒里区域照常结算; 尸体一释放(攻击者不在了, 没法再按它结算)区域跟着没了
	await _clear_field(main)
	player.reset(_at(main, Vector2(800.0, lane)))
	player.max_hp = 5000
	player.hp = 5000
	spore = _spawn_monster(main, "spore_slime", Vector2(860.0, lane))
	spore._skill_cooldowns = PackedFloat32Array([99.0, 0.0])
	spore.ai_enabled = true
	await _step(1)
	spore.ai_enabled = false
	opened = await _until(func() -> bool: return not battle.hazards.is_empty(), 20)
	cloud = battle.hazards[0] if not battle.hazards.is_empty() else null
	_check(opened and cloud != null and cloud.caster == spore and cloud.def.field_time == 3.0, "MONSTER SKILLS: setup - the spore's 3-second field is open under the player")
	n0 = hits[0]
	spore.take_hit(player, Hitbox.new(player, _lethal_def()))
	_check(spore.is_dead() and is_instance_valid(cloud) and not battle.hazards.is_empty(), "MONSTER SKILLS: the monster dies, its field stays for the moment")
	var gone := await _until_freed(spore, 150)
	var hits_when_gone: int = hits[0]
	_check(gone and battle.hazards.is_empty() and hits_when_gone > n0,
		"MONSTER SKILLS: while the corpse is still there the field keeps ticking; once the monster is freed its field is gone with it")
	await _step(120)
	_check(hits[0] == hits_when_gone, "MONSTER SKILLS: ...and nothing strikes from a field whose caster no longer exists")
	# 飞行中的石头同理: 扔石头的怪被删掉, 石头跟着没(人物站得远, 石头本来还要再飞一会儿)
	lord = _spawn_monster(main, "ogre_warlord", Vector2(900.0, 580.0))
	lord.facing = -1
	player.global_position = _at(main, Vector2(150.0, lane))
	lord._release(lord.skills[2])
	await _step(6)
	var stone2: Projectile = battle.hazards[0] if not battle.hazards.is_empty() else null
	var aloft: bool = stone2 != null and stone2 is Projectile and stone2.caster == lord and stone2.hitboxes.size() == 1
	stone2.vanish()
	_check(aloft and stone2.hitboxes.is_empty(), "MONSTER SKILLS: a projectile that vanishes withdraws its hitbox on the spot (no last-gasp strike)")
	await _step(2)
	lord._release(lord.skills[2])   # 再扔一块
	await _step(6)
	stone2 = battle.hazards[0] if not battle.hazards.is_empty() else null
	aloft = stone2 != null and stone2 is Projectile and stone2.caster == lord
	lord.queue_free()
	await _step(2)
	_check(aloft and battle.hazards.is_empty() and not is_instance_valid(stone2), "MONSTER SKILLS: a stone still in the air is gone the moment the monster that threw it is removed")
	await _drop(main)

	# 地牢按等级 / 难度加强: 普攻和每个技能的每一段伤害都乘上倍率, 怪物表不动; 经验按怪物表里的值给
	main = await _spawn()
	var game := _game(main)
	player = _player(main)
	var expert := WorldDB.difficulty(1)
	var d3 := GameData.DungeonDef.new("t_boss", "Boss Hall", 3, 1)
	d3.boss = "ogre_warlord"
	await game.enter_dungeon(d3, DungeonLayout.from_cells(CROSS, START, BOSS), expert)
	await _settle(main)
	_dungeon(main).jump_to(BOSS)
	await _step(2)
	_pacify(main)
	var room := _room(main)
	var boss: Monster = room.monsters[0] if not room.monsters.is_empty() else null
	var k := (1.0 + Room.DAMAGE_PER_LEVEL * 4.0) * expert.damage
	_check(boss != null and boss.def.id == "ogre_warlord" and boss.rank == Monster.Rank.BOSS and boss.level == 5 and boss.max_hp == roundi(400.0 * 2.0 * expert.hp)
		and boss.attack.damage == roundi(14.0 * k) and boss.attack.segments[0].damage == roundi(18.0 * k) and boss.skills[0].damage == roundi(10.0 * k)
		and boss.skills[0].segments[1].damage == roundi(16.0 * k) and boss.skills[1].damage == roundi(8.0 * k) and boss.skills[2].damage == roundi(20.0 * k)
		and boss.skills[2].shot_speed == 1426.0 and boss.skills[1].field_time == 2.5,
		"DUNGEON SCALING: a Lv.3 dungeon on Expert (monster level 5, damage x1.3) scales every segment of the boss's basic attack and skills alike (x2.08: 14 -> 29, 20 -> 42); timing is untouched")
	_check(MonsterDB.monster("ogre_warlord").attack.damage == 14 and MonsterDB.monster("ogre_warlord").skills[2].attack.damage == 20,
		"DUNGEON SCALING: the monster table keeps its own numbers")
	var gains: Array = []
	player.exp_gained.connect(func(n: int) -> void: gains.append(n))
	if boss != null:
		boss.take_hit(player, Hitbox.new(player, _lethal_def()))
	_check(gains == [roundi(220.0 * 3.0 * expert.exp)] and player.level == 7 and player.exp == 131,
		"EXP: the boss's exp comes from the monster table (220 at Lv.1, x3 at level 5, x1.1 on Expert = 726: the player shoots to Lv.7)")
	await _drop(main)

# ---------------------------------------------------------------- 怪物的招自带属性的附加效果(任务 77): 探针
## 任务 77 用的怪物(探针, 加在真的怪物表后面, 只在内存里; 测完 MonsterDB._reset() 再 ensure_loaded() 读回真的)。都拿史莱姆的画面、生命 300。
## 一招魔法伤害的飞行物(0.1 秒放出去、速度 900 / 射程 900 / 伤害 3, 不击退不顿帧不硬直): tag 是技能名里的字, element 是它的属性, flagged = 招上写不写 element_effects:
##   t_cinder        只有一招火属性的飞行物, 写了 element_effects
##   t_cinder_plain  同 t_cinder, 没写(对照)
##   t_lumen         同 t_cinder, 光属性
##   t_lord          没有普攻, 只有一招召小弟的 T Call(0.2 秒后召一只 t_cinderling)
##   t_cinderling    小弟(underling): 普攻是火属性的、写了 element_effects, 向前 126
##   t_emberling     召唤物(ally, 站在人物这边): 两招火属性的飞行物, 一招写了 element_effects、一招没写
func _effect_probes() -> Array:
	var slime := "res://scenes/slime.tscn"
	var bolt := func(tag: String, element: String, flagged: bool) -> Dictionary:
		var skill := {"name": "T %s Bolt" % tag, "cooldown": 1, "range": [0, 900], "duration": 0.4, "magic": true, "element": element,
			"hits": [{"kind": "shot", "from": 0.1, "speed": 900, "range": 900, "box": [0, 0, 60, 80], "damage": 3, "knockback": 0, "hitstop": 0, "stun": 0}]}
		if flagged:
			skill["element_effects"] = true
		return skill
	return [
		{"id": "t_cinder", "name": "T Cinder", "scene": slime, "hp": 300, "cost": 10, "skills": [bolt.call("Cinder", "fire", true)]},
		{"id": "t_cinder_plain", "name": "T Cinder Plain", "scene": slime, "hp": 300, "cost": 10, "skills": [bolt.call("Plain", "fire", false)]},
		{"id": "t_lumen", "name": "T Lumen", "scene": slime, "hp": 300, "cost": 10, "skills": [bolt.call("Lumen", "light", true)]},
		{"id": "t_lord", "name": "T Lord", "scene": slime, "hp": 300, "cost": 10,
			"skills": [{"name": "T Call", "duration": 0.5, "cooldown": 1, "range": [0, 1200], "hits": [{"kind": "summon", "from": 0.2, "monster": "t_cinderling"}]}]},
		{"id": "t_cinderling", "name": "T Cinderling", "underling": true, "scene": "res://scenes/underling.tscn", "hp": 40, "scale": 0.7, "move_speed": 220, "attack_range": 170,
			"attack": {"element": "fire", "element_effects": true, "active_from": 0.1, "active_to": 0.2, "box": [5, 0, 126, 71], "damage": 3, "knockback": 0}},
		{"id": "t_emberling", "name": "T Emberling", "ally": true, "scene": "res://scenes/summon.tscn", "hp": 40,
			"skills": [bolt.call("Flagged", "fire", true), bolt.call("Plain", "fire", false)]},
	]

## 真的怪物表 + 任务 77 的探针(只在内存里, 不写盘), 再给真的两招写上开关: ember_slime 的 Blazing Bump(火, 段上写着眩晕)、lake_wraith 的 Water Bolt(冰, 段上没写异常状态)。
## 用完 MonsterDB._reset() 再 ensure_loaded()
func _use_effect_probes() -> void:
	MonsterDB.ensure_loaded()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	for m in data["monsters"]:
		if m["id"] == "ember_slime":
			m["skills"][1]["element_effects"] = true
		elif m["id"] == "lake_wraith":
			m["skills"][0]["element_effects"] = true
	data["monsters"].append_array(_effect_probes())
	MonsterDB._reset()
	MonsterDB._parse(data)
	MonsterDB._loaded = true

# ---------------------------------------------------------------- 怪物的招自带属性的附加效果: 配置
## 怪物表一招的 element_effects(任务 77): 读法 / 默认 / 校验——和 element 一样是整招的, 每一段都带; 写坏了的报一条当没写; 写了却没有属性可带的报一条当没写;
## 召唤物(ally)的招写了不报错(它站在人物这边, 本来就自带); 真的怪物表里没有一招写了它
func _test_move_effects_config() -> void:
	MonsterDB.ensure_loaded()
	WorldDB.ensure_loaded()
	SkillDB.ensure_loaded()
	# 真表: 一招都没写——带属性的招照旧只在判定段上写异常状态(哪些招自带是内容的事, 真表不动)
	var elemental := 0
	var flagged := 0
	for id in MonsterDB.ids():
		var d: MonsterDef = MonsterDB.monster(id)
		var moves: Array = []
		if d.attack != null:
			moves.append(d.attack)
		for s in d.skills:
			moves.append(s.attack)
		for m: AttackDef in moves:
			elemental += 1 if not m.elements.is_empty() else 0
			var all: Array = [m]
			all.append_array(m.segments)
			for seg: AttackDef in all:
				flagged += 1 if seg.element_effects else 0
	_check(MonsterDB.errors.is_empty() and elemental == 15 and flagged == 0,
		"MOVE EFFECTS CONFIG: the real table is clean and no move carries element effects - the %d elemental moves of the real table keep their ailments on the hit segments only (which moves carry the element's own effects is content, not done here)" % elemental)

	# 一份只有一种怪的表: attack / skills 原样塞进去, row 是那一行别的字段(召唤物那一条用)。返回报了几条
	var feed := func(attack, skills, row: Dictionary = {}) -> int:
		var one := {"id": "t_one", "name": "T One", "scene": "res://scenes/slime.tscn", "hp": 30, "cost": 10}
		for key in row:
			one[key] = row[key]
		if attack != null:
			one["attack"] = attack
		if skills != null:
			one["skills"] = skills
		MonsterDB._reset()
		MonsterDB._parse({"monsters": [one]})
		MonsterDB._loaded = true
		return MonsterDB.errors.size()
	var merge := func(base: Dictionary, extra: Dictionary) -> Dictionary:
		var out := base.duplicate(true)
		for key in extra:
			out[key] = extra[key]
		return out
	var chop := {"box": [0, 0, 100, 80], "damage": 3}
	var pair := {"name": "T Pair", "duration": 0.4, "hits": [{"from": 0.1, "to": 0.2, "box": [0, 0, 100, 80], "damage": 3}, {"from": 0.25, "to": 0.3, "box": [0, 0, 100, 80], "damage": 4}]}
	var n: int = feed.call(merge.call(chop, {"element": "fire"}), [merge.call(pair, {"element": "ice"})])
	var one: MonsterDef = MonsterDB.monster("t_one")
	var plain: bool = n == 0 and one.attack.elements == [AttackDef.Element.FIRE] and not one.attack.element_effects and not one.skills[0].attack.element_effects and not one.skills[0].attack.segments[0].element_effects
	n = feed.call(merge.call(chop, {"element": "fire", "element_effects": false}), [merge.call(pair, {"element": "ice", "element_effects": false})])
	one = MonsterDB.monster("t_one")
	plain = plain and n == 0 and not one.attack.element_effects and not one.skills[0].attack.element_effects and not one.skills[0].attack.segments[0].element_effects
	_check(plain, "MOVE EFFECTS CONFIG: a move without element_effects does not carry the element's effects - neither do its segments; written as false is the same as not writing it  [%d errors]" % n)
	n = feed.call(merge.call(chop, {"element": "fire", "element_effects": true}), [merge.call(pair, {"element": "ice", "element_effects": true}), merge.call(pair, {"name": "T Unflagged", "element": "ice"})])
	one = MonsterDB.monster("t_one")
	var first: AttackDef = one.skills[0].attack
	var second: AttackDef = first.segments[0]
	_check(n == 0 and one.attack.elements == [AttackDef.Element.FIRE] and one.attack.element_effects and first.elements == [AttackDef.Element.ICE] and first.element_effects and second.elements == [AttackDef.Element.ICE]
		and second.element_effects and not one.skills[1].attack.element_effects and not one.skills[1].attack.segments[0].element_effects,
		"MOVE EFFECTS CONFIG: element_effects = true reads in - on a basic attack (the single-hit form) and on a skill, where every segment carries it like the element itself; another skill of the same monster left without it carries nothing  [%d errors]" % n)
	# 写坏了的: 报一条、当没写
	n = feed.call(merge.call(chop, {"element": "fire", "element_effects": "yes"}), null)
	one = MonsterDB.monster("t_one")
	var broken: bool = n == 1 and _reports(MonsterDB.errors, "attack 的 element_effects(自带属性的附加效果) 只能是 true / false") and not one.attack.element_effects
	n = feed.call(merge.call(chop, {"element": "fire", "element_effects": 1}), null)
	one = MonsterDB.monster("t_one")
	broken = broken and n == 1 and _reports(MonsterDB.errors, "attack 的 element_effects(自带属性的附加效果) 只能是 true / false") and not one.attack.element_effects
	_check(broken, "MOVE EFFECTS CONFIG: element_effects written as anything but true / false is reported once and reads as not written (text, a number)  [%d errors]" % n)
	# 写了 true 却没有属性可带: 报一条、当没写; 属性写坏了的另外报它自己那一条
	n = feed.call(merge.call(chop, {"element_effects": true}), null)
	one = MonsterDB.monster("t_one")
	var orphan: bool = n == 1 and _reports(MonsterDB.errors, "attack 写了 element_effects: true(自带属性的附加效果)却没写 element(属性)") and not one.attack.element_effects
	n = feed.call(merge.call(chop, {"element": "wind", "element_effects": true}), null)
	one = MonsterDB.monster("t_one")
	orphan = orphan and n == 2 and _reports(MonsterDB.errors, "attack 的 element 只能是") and _reports(MonsterDB.errors, "attack 写了 element_effects: true(自带属性的附加效果)却没写 element(属性)")
	orphan = orphan and one.attack.elements.is_empty() and not one.attack.element_effects
	_check(orphan, "MOVE EFFECTS CONFIG: element_effects = true needs an element to work with - without one (not written, or broken and read as none) it is reported once and reads as not written; a broken element reports its own line as before  [%d errors]" % n)
	# 召唤物(ally): 站在人物这边, 写了不报错
	n = feed.call(null, [merge.call(pair, {"element": "fire", "element_effects": true})], {"ally": true, "scene": "res://scenes/summon.tscn"})
	one = MonsterDB.monster("t_one")
	_check(n == 0 and one.skills[0].attack.element_effects, "MOVE EFFECTS CONFIG: a summon's (ally) move may carry it without a word - the player's side rolls the element's effects anyway, flag or no flag  [%d errors]" % n)
	# 生成出来的怪带着它; 复制一份(地牢按难度改每一段) / 按攻速压过的一份都还在
	feed.call(merge.call(chop, {"element": "fire", "element_effects": true}), [merge.call(pair, {"element": "ice", "element_effects": true})])
	var m: Monster = MonsterDB.spawn("t_one")
	var carried: bool = m != null and m.attack.element_effects and m.skills[0].element_effects and m.skills[0].segments[0].element_effects
	if m != null:
		var copy := m.attack.copy_all()
		m.attack_speed = 0.7
		var timed := m._timed(m.skills[0])
		carried = carried and copy.element_effects and timed != m.skills[0] and timed.element_effects and timed.segments[0].element_effects and is_equal_approx(timed.duration, 0.4 / 0.7)
		m.free()
	_check(carried, "MOVE EFFECTS CONFIG: a spawned monster carries it on its move; copying a move and squeezing one by attack speed keep it on every segment")
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and not MonsterDB.monster("ember_slime").skills[1].attack.element_effects and not MonsterDB.has("t_one"), "MOVE EFFECTS CONFIG: the real monster table is back - Blazing Bump carries nothing")

# ---------------------------------------------------------------- 怪物的招自带属性的附加效果: 规则
## 怪物的招写了 element_effects 的自带属性的附加效果(任务 77): 打中了人物 / 人物的召唤物掷这种属性的那一块(火灼烧 / 冰霜冻和冻结 / 光眩晕 / 暗穿透魔法护盾),
## 段上自己写了同一种异常状态的不再掷、别的种类照旧各上各的; 打灼烧中的目标暴击率加几点; 没写的招照旧什么都不掷; 几率 / 抗性 / 免疫 / 护盾挡着的规矩同别的异常状态;
## 飞行物 / 小弟 / 真的招(探针给写的开关)都一样; 召唤物(ally)站在人物这边, 写不写都自带
func _test_move_effects_rules() -> void:
	var kept := _element_effects().duplicate(true)
	_use_effect_probes()
	_check(MonsterDB.errors.is_empty(), "MOVE EFFECTS: the probe monsters load clean  %s" % str(MonsterDB.errors))
	var main := await _spawn_main()
	_pacify(main)
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	var lane := 416.0
	player.global_position = _at(main, Vector2(300.0, lane))
	player.facing = 1
	player.max_hp = 5000
	player.hp = 5000
	player.hp_regen = 0.0
	await _step(3)
	var applied: Array = []   # [谁中了, 哪一种, 谁上的]
	var ticked: Array = []    # [谁掉了血, 哪一种, 谁上的, 这一跳多少]
	battle.ailment_applied.connect(func(t: Entity, kind: String, s: Entity) -> void: applied.append([t, kind, s]))
	battle.ailment_ticked.connect(func(t: Entity, kind: String, s: Entity, n: int) -> void: ticked.append([t, kind, s, n]))
	# 每一段开头: 解掉人物身上的、血重新给满(人物中了霜冻 / 减益会重算能力, 强写的 5000 被算回它自己的——所以每段开头再给一遍, 段里不碰能力的才按血对数)、清掉还开着的判定
	var sweep := func() -> void:
		player.cure_ailments()
		for e in battle.entities:
			if e is Monster:
				e.cure_ailments()   # 前一段里挨了带异常状态的打的怪: 它们的持续伤害别滴到后面的段里来
		player.max_hp = 5000
		player.hp = 5000
		applied.clear()
		ticked.clear()
		for h in battle.hazards:
			h.queue_free()
		await _step(2)
	# 几率改成 0 / 100, 结果是定的(真表里的几率不靠运气测)
	var forced := _set_effect_chance(AttackDef.Element.FIRE, "burn", 100.0)
	forced = forced and _set_effect_chance(AttackDef.Element.ICE, "frost", 100.0) and _set_effect_chance(AttackDef.Element.ICE, "freeze", 0.0)
	forced = forced and _set_effect_chance(AttackDef.Element.LIGHT, "stun", 100.0)
	_element_effects()["dark"]["pierce"] = 100.0
	_check(forced, "MOVE EFFECTS: setup - every ailment the elements roll is in the config (their chances are set to 0 / 100 for this test)")
	var bully := _spawn_monster(main, "slime", Vector2(200.0, lane))   # 人物左边 100 像素, 朝右打: _aim 的判定正好罩着人物
	bully.max_hp = 5000
	bully.hp = 5000
	bully.crit_rate = 0.0
	bully.magic_crit_rate = 0.0
	bully.facing = 1

	# ---- 没写的招: 和任务 66 以来一样, 怪的火属性攻击不掷附加效果
	var fire := _aim(100.0, {"magic": true, "elements": [AttackDef.Element.FIRE]})
	var box := await _land_hit(main, bully, player, fire)
	_check(box != null and player.hp == 5000 - _damage(bully, player, fire) and applied.is_empty() and not player.has_ailment("burn"),
		"MOVE EFFECTS: a monster's elemental hit without the switch rolls nothing, as before - the player loses HP and nothing else")
	await sweep.call()
	# ---- 写了: 火 = 灼烧(怪的那一块: 每秒掉怪物魔法攻击力的百分之几, 半秒一跳), 报一声; 伤害照常掉血
	var hot := _aim(100.0, {"magic": true, "elements": [AttackDef.Element.FIRE], "element_effects": true})
	box = await _land_hit(main, bully, player, hot)
	var burn: Dictionary = _layer(player, "burn")
	var per_tick := AilmentDB.tick_damage(float(CharacterDB.element_effect(AttackDef.Element.FIRE)["ails"][0]["damage"]), bully.magic_power, (float(player.defense) + float(player.magic_defense)) * 0.5, player.ailment_resist)
	var hp0: int = player.hp
	_check(box != null and box.def.element_effects and player.hp == 5000 - _damage(bully, player, hot) and player.has_ailment("burn") and applied == [[player, "burn", bully]]
		and burn.get("source") == bully and float(burn.get("left", 0.0)) > 2.8 and int(burn.get("per_tick", -1)) == per_tick and per_tick > 0,
		"MOVE EFFECTS: a Fire hit of a move that carries the effects rolls Fire's own - the player Burns for 3 s (so much a tick, counted off the monster's magic attack and the player's defence), announced once with the monster as the source")
	var tock := await _until(func() -> bool: return ticked.size() > 0, 45)
	_check(tock and ticked == [[player, "burn", bully, per_tick]] and player.hp == hp0 - per_tick, "MOVE EFFECTS: ...half a second on the Burn ticks - the player loses that much HP, announced as a tick (not a hit)")
	# 异常状态的规矩照旧: 异常抗性到了 200 的、免疫着的人物不中
	await sweep.call()
	var resist: float = player.ailment_resist
	player.ailment_resist = 200.0
	box = await _land_hit(main, bully, player, hot)
	var walled: bool = box != null and player.hp < 5000 and not player.has_ailment("burn") and applied.is_empty()
	player.ailment_resist = resist
	player.gain_ailment_immunity(5.0)
	box = await _land_hit(main, bully, player, hot)
	var safe: bool = box != null and player.hp < 5000 and not player.has_ailment("burn") and applied.is_empty()
	player.ailment_immunity = 0.0
	_check(walled and safe, "MOVE EFFECTS: the usual ailment rules still hold on the player - 200 ailment resistance keeps the Burn out, so does an immunity")
	await sweep.call()
	# ---- 段上自己写了同一种的: 不再掷(照段上写的几率); 写了别的种类的: 各上各的
	var own := _aim(100.0, {"magic": true, "elements": [AttackDef.Element.FIRE], "element_effects": true, "ailment": {"kind": "burn", "chance": 0.0, "time": 3.0, "damage": 6.0}})
	box = await _land_hit(main, bully, player, own)
	var skipped: bool = box != null and player.hp < 5000 and not player.has_ailment("burn") and applied.is_empty()
	own.ailment = own.ailment.duplicate()
	own.ailment["chance"] = 100.0
	box = await _land_hit(main, bully, player, own)
	_check(skipped and box != null and player.has_ailment("burn") and applied == [[player, "burn", bully]],
		"MOVE EFFECTS: an ailment of the same kind written on the segment is the only roll of that kind - the element does not roll a second Burn (at a written chance of 0 nobody burns, the element's being 100); at 100 the player burns once")
	await sweep.call()
	var both := _aim(100.0, {"magic": true, "elements": [AttackDef.Element.FIRE], "element_effects": true, "stun": 0.0, "ailment": {"kind": "stun", "chance": 100.0, "time": 1.2}})
	box = await _land_hit(main, bully, player, both)
	_check(box != null and applied == [[player, "stun", bully], [player, "burn", bully]] and player._control == "stun" and player.has_ailment("burn"),
		"MOVE EFFECTS: ...an ailment of another kind written on the segment lands as before, and the element's Burn lands beside it")
	await sweep.call()
	# ---- 冰: 霜冻(移速 / 攻速 -30%, 不是控制), 冻结另有小几率(这里定成必中)
	var cold := _aim(100.0, {"magic": true, "elements": [AttackDef.Element.ICE], "element_effects": true, "stun": 0.0})
	var walk := player.move_speed
	var quick := player.attack_speed
	box = await _land_hit(main, bully, player, cold)
	var chilled: bool = (box != null and player.has_ailment("frost") and not player.has_ailment("freeze") and player._control == "" and not player.is_stunned()
		and is_equal_approx(player.move_speed, walk - CharacterDB.move_speed() * 0.3) and is_equal_approx(player.attack_speed, quick - 0.3) and applied == [[player, "frost", bully]])
	_set_effect_chance(AttackDef.Element.ICE, "freeze", 100.0)
	box = await _land_hit(main, bully, player, cold)
	_set_effect_chance(AttackDef.Element.ICE, "freeze", 0.0)
	_check(chilled and box != null and player._control == "freeze" and player.is_frozen() and player.has_ailment("frost"),
		"MOVE EFFECTS: an Ice hit chills the player - Frost for 4 s, 30% slower with 30 points less attack speed, no control; when Freeze's small chance is met the player is frozen solid as well")
	await sweep.call()
	# ---- 光: 眩晕(控制): 人物手里的攻击作废
	var zap := _aim(100.0, {"magic": true, "elements": [AttackDef.Element.LIGHT], "element_effects": true, "stun": 0.0})
	player.start_attack(AttackDef.make({"duration": 2.0, "active_from": 1.0, "active_to": 1.1, "damage": 1}))
	var swinging: bool = player.state == Entity.State.ATTACK
	box = await _land_hit(main, bully, player, zap)
	_check(swinging and box != null and player._control == "stun" and player.is_stunned() and player.state != Entity.State.ATTACK and applied == [[player, "stun", bully]],
		"MOVE EFFECTS: a Light hit may stun the player - here it does, and the attack the player was in the middle of is dropped")
	await sweep.call()
	# ---- 暗: 掷中了穿透——这一下整个无视魔法护盾(不掉盾值、照常有受击反应、它带的减益照上); 没写开关的招不掷
	var stab := _aim(100.0, {"magic": true, "elements": [AttackDef.Element.DARK], "stun": 0.3})
	var through := _damage(bully, player, stab)
	player.gain_shield(CharacterDB.Shield.MAGIC, 30.0, 1000)
	box = await _land_hit(main, bully, player, stab)
	var held: bool = box != null and player.hp == 5000 and player.state != Entity.State.HURT and int(_shield_stat(player, CharacterDB.Shield.MAGIC, "amount")) == 1000 - through
	await _step(16)   # 硬直 0.3 秒走完(穿透的那一下要拿"有没有受击反应"当凭据)
	player.hp = 5000
	player.velocity = Vector2.ZERO
	stab.element_effects = true
	box = await _land_hit(main, bully, player, stab)
	var cut: bool = box != null and player.hp == 5000 - through and player.state == Entity.State.HURT and int(_shield_stat(player, CharacterDB.Shield.MAGIC, "amount")) == 1000 - through
	cut = cut and player.has_shield(CharacterDB.Shield.MAGIC)
	_check(held and cut, "MOVE EFFECTS: Dark - a hit without the switch is absorbed by the player's magic shield like any magic hit (the pierce chance notwithstanding: no HP lost, no flinch); with it the pierce is rolled and the hit goes straight through the shield - HP lost, the player flinches, the shield's amount untouched; the shield itself stays")
	await _step(20)
	player.hp = 5000
	# 被魔法护盾挡着的那一下: 附加效果的控制类照样上不了
	var warded := _aim(100.0, {"magic": true, "elements": [AttackDef.Element.LIGHT], "element_effects": true, "stun": 0.0})
	var full := _damage(bully, player, warded)
	box = await _land_hit(main, bully, player, warded)
	_check(box != null and player.hp == 5000 and int(_shield_stat(player, CharacterDB.Shield.MAGIC, "amount")) == 1000 - through - full and applied.is_empty() and player._control == "" and player.has_shield(CharacterDB.Shield.MAGIC),
		"MOVE EFFECTS: ...a magic hit a magic shield is holding off cannot stun by the element either (the shield pays for it: no HP lost, the stun is warded off)")
	player._tick_shields(60.0)   # 护盾到点了
	await sweep.call()
	# ---- 打灼烧中的目标: 自带附加效果的那一招暴击率加火的那几点(这里定成 100); 没写的招不加; 目标没灼烧的不加
	# (拿冰的那一招打: 这一段里冰的霜冻也定成 0——中了霜冻人物会重算能力, 强写的血就乱了; 这几下只看暴击)
	_set_effect_chance(AttackDef.Element.ICE, "frost", 0.0)
	_element_effects()["fire"]["burn_crit"] = 100.0
	var mark := {"kind": "burn", "chance": 100.0, "time": 30.0, "damage": 0.0}
	var crit_full := player.damage_taken(Hitbox.new(bully, cold), true)
	var plain_full := player.damage_taken(Hitbox.new(bully, cold), false)
	player.apply_ailment(mark, player)
	box = await _land_hit(main, bully, player, cold)
	var keen: bool = box != null and crit_full > plain_full and box.crits.has(player) and player.hp == 5000 - crit_full
	await sweep.call()
	player.apply_ailment(mark, player)
	box = await _land_hit(main, bully, player, _aim(100.0, {"magic": true, "elements": [AttackDef.Element.ICE], "stun": 0.0}))
	var dull: bool = box != null and not box.crits.has(player) and player.hp == 5000 - plain_full
	await sweep.call()
	box = await _land_hit(main, bully, player, cold)
	_set_effect_chance(AttackDef.Element.ICE, "frost", 100.0)
	_check(keen and dull and box != null and not box.crits.has(player) and player.hp == 5000 - plain_full,
		"MOVE EFFECTS: a move that carries the effects crits more often on a burning player (the element's burn_crit, 100 here - %d instead of %d); a move without the switch gets no bonus, nor does a hit on a player that is not burning" % [crit_full, plain_full])
	await sweep.call()
	# 人物的召唤物也挨得到: 同一个规矩
	var mate := Summon.call_(_room(main).world, _room(main).arena, player, AttackDef.make({"kind": AttackDef.Kind.SUMMON, "monster": "t_emberling", "summon_time": 60.0, "summon_max": 1, "summon_hp": 1.0}))
	_check(mate != null and mate.team == Entity.Team.PLAYER, "MOVE EFFECTS: setup - the player's summon (a probe ally) is on the player's side")
	if mate != null:
		mate.ai_enabled = false
		mate.max_hp = 5000
		mate.hp = 5000
		mate.global_position = _at(main, Vector2(600.0, lane))
		mate.facing = 1
		var foe := _spawn_monster(main, "slime", Vector2(500.0, lane))
		foe.max_hp = 5000
		foe.hp = 5000
		foe.facing = 1
		box = await _land_hit(main, foe, mate, _aim(100.0, {"magic": true, "elements": [AttackDef.Element.FIRE], "element_effects": true}))
		var seared: bool = box != null and mate.has_ailment("burn") and applied == [[mate, "burn", foe]]
		# 召唤物自己的招(人物这一边): 写不写开关都自带
		var dummy := _spawn_monster(main, "slime", Vector2(664.0, lane))
		dummy.max_hp = 5000
		dummy.hp = 5000
		var either: bool = mate.skills.size() == 2 and mate.skills[0].element_effects and not mate.skills[1].element_effects
		for i in mate.skills.size():
			mate.cure_ailments()
			applied.clear()
			# (飞行物那一段当近身判定放出去判定窗口是 0: 拿 _aim 摆位置, 开关照抄它那一招读进来的)
			box = await _land_hit(main, mate, dummy, _aim(64.0, {"magic": true, "elements": [AttackDef.Element.FIRE], "element_effects": mate.skills[i].element_effects}))
			either = either and box != null and dummy.has_ailment("burn") and applied == [[dummy, "burn", mate]]
		_check(seared, "MOVE EFFECTS: ...the player's summon is on the receiving end like the player - a monster's flagged Fire hit sets it burning")
		_check(either, "MOVE EFFECTS: ...a summon's own moves are the player's side as before - both its Fire shots burn the monster, the flagged one and the unflagged one alike")
		mate.queue_free()
	await sweep.call()

	# ---- 真的走一遍: 怪自己出招(按攻速压过的一份拷贝)-> 飞行物 -> 打中人物
	var got: Array = []   # 打中人物的那一下: [谁打的, 判定框]
	var on_hit := func(a: Entity, t: Entity, h: Hitbox, _n: int) -> void:
		if t == player:
			got.append([a, h])
	battle.hit_landed.connect(on_hit)
	var shoot := func(id: String, move := 0) -> bool:
		got.clear()
		var shooter := _spawn_monster(main, id, Vector2(60.0, lane))
		shooter.facing = 1
		shooter.start_attack(shooter.skills[move])
		var landed := await _until(func() -> bool: return got.size() > 0, 90)
		shooter.queue_free()
		return landed
	var shot: bool = await shoot.call("t_cinder")
	var shooter: Entity = got[0][0] if not got.is_empty() else null
	var ember_tick: int = _layer(player, "burn")["per_tick"] if player.has_ailment("burn") else -1
	var hp1: int = player.hp
	_check(shot and got.size() == 1 and got[0][1].def.kind == AttackDef.Kind.SHOT and got[0][1].def.element_effects and player.has_ailment("burn") and applied == [[player, "burn", shooter]],
		"MOVE EFFECTS: a shot of a flagged move (the monster swinging it itself: the copy squeezed by its attack speed, released as a projectile) carries the switch - the player Burns")
	# 出这一下的怪已经没了(放它的时候顺手放掉的): 灼烧还在人物身上, 下一跳照掉, 只是报不出是谁上的
	await _until_freed(shooter, 10)
	var late := await _until(func() -> bool: return ticked.size() > 0, 45)
	_check(late and ticked == [[player, "burn", null, ember_tick]] and player.hp == hp1 - ember_tick, "MOVE EFFECTS: ...the Burn outlives the monster that caused it - once that one is gone the next tick still lands, only nobody is named as the source")
	await sweep.call()
	shot = await shoot.call("t_cinder_plain")
	_check(shot and got.size() == 1 and not got[0][1].def.element_effects and not player.has_ailment("burn") and applied.is_empty(), "MOVE EFFECTS: ...the same shot of a move without the switch carries nothing - the player is hit and that is all")
	await sweep.call()
	# 小弟: 队伍 = 怪, 它写了开关的招一样自带
	var lord := _spawn_monster(main, "t_lord", Vector2(900.0, lane))
	lord.facing = 1
	lord.start_attack(lord.skills[0])
	var called := await _until(func() -> bool: return lord.underlings_of("t_cinderling").size() == 1, 30)
	var pack := lord.underlings_of("t_cinderling")
	var imp: Underling = pack[0] if not pack.is_empty() else null
	var born: bool = imp != null and imp.team == Entity.Team.MONSTER and imp.attack.element_effects
	if imp != null:
		imp.ai_enabled = false
		imp.global_position = _at(main, Vector2(200.0, lane))
		imp.facing = 1
		got.clear()
		imp.start_attack(imp.attack)
	var nipped := await _until(func() -> bool: return got.size() > 0, 40)
	_check(called and born and nipped and got.size() == 1 and got[0][0] == imp and got[0][1].def.element_effects and player.has_ailment("burn") and applied == [[player, "burn", imp]],
		"MOVE EFFECTS: an underling (team = monsters) swings a flagged move of its own - the player Burns with the underling as the source")
	await sweep.call()
	# 湖泊幽魂的 Water Bolt(冰, 段上没写异常状态): 飞行物真的飞过去——自己的减速照上, 冰的霜冻跟着上
	shot = await shoot.call("lake_wraith", 0)
	_check(shot and got.size() == 1 and got[0][1].def.element_effects and player.has_ailment("frost") and applied == [[player, "frost", got[0][0]]] and player.debuffs.has("Slowed"),
		"MOVE EFFECTS: the real Lake Wraith's Water Bolt (flagged in memory) flies over as a shot - its own Slow lands on the player and the element adds its Frost")
	await sweep.call()
	# 真的招(探针在内存里给写了开关): 烈焰史莱姆的 Blazing Bump(火 + 段上写着眩晕)——自己的眩晕照上, 火的灼烧跟着上
	var ember := _spawn_monster(main, "ember_slime", Vector2(200.0, lane))
	ember.max_hp = 5000
	ember.hp = 5000
	ember.facing = 1
	var blazing: AttackDef = ember.skills[1]
	box = await _land_hit(main, ember, player, blazing)
	_check(box != null and blazing.element_effects and applied == [[player, "stun", ember], [player, "burn", ember]] and player._control == "stun" and player.has_ailment("burn"),
		"MOVE EFFECTS: the real Ember Slime's Blazing Bump (flagged in memory): its own Stun lands and the element adds its Burn beside it")
	player.cure_ailments()
	_restore_element_effects(kept)
	_check(is_equal_approx(CharacterDB.burn_crit(), 10.0) and float(CharacterDB.element_effect(AttackDef.Element.ICE)["ails"][0]["chance"]) == 30.0, "MOVE EFFECTS: the real element effects are back afterwards")
	await _drop(main)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and not MonsterDB.monster("ember_slime").skills[1].attack.element_effects and not MonsterDB.monster("lake_wraith").skills[0].attack.element_effects and not MonsterDB.has("t_cinder"),
		"MOVE EFFECTS: the real monster table is back - Blazing Bump and Water Bolt carry nothing, the probes are gone")

# ---------------------------------------------------------------- 怪物的招自带属性的附加效果: 界面
## 怪物的招自带的附加效果落在人物身上的样子(任务 77): 和别的异常状态一个样子——头顶飘这种异常的名字(控制类的字更大)、物品栏上面的状态条列出它、
## 状态面板的姿势一行写出来; 换了语言跟着换。没有新的界面(怪物没有列招式的地方)
func _test_move_effects_ui() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var kept := _element_effects().duplicate(true)
	var forced := _set_effect_chance(AttackDef.Element.FIRE, "burn", 100.0)
	forced = forced and _set_effect_chance(AttackDef.Element.LIGHT, "stun", 100.0)
	_use_effect_probes()
	_check(forced and MonsterDB.errors.is_empty(), "MOVE EFFECTS UI: setup - the probe monsters load clean and the two chances are forced  %s" % str(MonsterDB.errors))
	_pacify(main)
	player.max_hp = 5000
	player.hp = 5000
	player.hp_regen = 0.0
	var hud: CanvasLayer = main.get_node("HUD")
	var skills_ui: CanvasLayer = main.get_node("SkillUI")
	var lane := 416.0
	player.global_position = _at(main, Vector2(300.0, lane))
	await _mouse_move(Vector2(640.0, 650.0))
	await _step(3)

	# ---- 火: 飞行物打中人物, 灼烧落在人物身上——头顶飘 Burn(灼烧的颜色、15 号), 状态条上列出 Burn 和还剩几秒
	var cinder := _spawn_monster(main, "t_cinder", Vector2(60.0, lane))
	cinder.facing = 1
	cinder.start_attack(cinder.skills[0])
	var burned := await _until(func() -> bool: return player.has_ailment("burn"), 90)
	await _step(1)
	var shout := _floating_node(main, "Burn")
	var strip: Array = skills_ui._buff_strip.statuses
	_check(burned and shout != null and shout.color == AilmentDB.ailment("burn").color and shout.font_size == 15
		and shout.global_position.y < player.global_position.y - player.bounds.size.y
		and strip.size() == 1 and str(strip[0]["name"]) == "Burn" and float(strip[0]["left"]) > 2.5 and float(strip[0]["total"]) == 3.0,
		"MOVE EFFECTS UI: a Burn the element put on the player shows like any ailment - its name floats over the player in the ailment's colour and the status strip lists it with its seconds  [%s]" % str(strip))
	player.cure_ailments()
	await _step(2)

	# ---- 光: 眩晕落在人物身上——名字的字更大, 状态面板写 (stunned), 状态条上是 Stun; 换了语言跟着换
	player.cure_ailments()
	var lumen := _spawn_monster(main, "t_lumen", Vector2(60.0, lane))
	lumen.facing = 1
	lumen.start_attack(lumen.skills[0])
	var zapped := await _until(func() -> bool: return player.is_stunned(), 90)
	await _step(1)
	shout = _floating_node(main, "Stun")
	strip = skills_ui._buff_strip.statuses
	_check(zapped and shout != null and shout.font_size == 20 and shout.color == AilmentDB.ailment("stun").color and hud._stance() == "(stunned)"
		and strip.size() == 1 and str(strip[0]["name"]) == "Stun",
		"MOVE EFFECTS UI: a Stun the element put on the player is a control like any - its name floats in big letters, the status panel says (stunned) and the strip lists it  [%s]" % hud._stance())
	await _press("switch_language")
	await _step(2)
	_check(I18n.current() == "zh_CN" and hud._stance() == "(眩晕)" and skills_ui._buff_strip.statuses.size() == 1, "MOVE EFFECTS UI: after F2 the status panel says it in Chinese")
	await _press("switch_language")
	await _step(2)
	_check(I18n.current() == "en" and hud._stance() == "(stunned)", "MOVE EFFECTS UI: ...and back in English it says (stunned) again")
	player.cure_ailments()
	await _drop(main)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_restore_element_effects(kept)
	_check(MonsterDB.errors.is_empty() and not MonsterDB.monster("ember_slime").skills[1].attack.element_effects and float(CharacterDB.element_effect(AttackDef.Element.FIRE)["ails"][0]["chance"]) == 20.0,
		"MOVE EFFECTS UI: the real monster table and the real element effects are back")

# ---------------------------------------------------------------- 小弟: 探针
## 小弟的规则 / 界面测试用的怪物(探针, 加在真的怪物表后面, 只在内存里, 不写盘; 配置测试另喂一份只有它们的表)。
## 会召的两种(都用食人魔的画面): t_summoner 有普攻、四个技能——T Call Slimes(召 t_slimeling: 6 秒、最多 3 只、生命减半)/ T Call Stayer(召 t_stayer:
## 没有期限, 主人死了留着)/ T Call And Cut(先召一只、隔 0.1 秒再砍一下近身判定)/ T Slow Call(读条 1 秒才召); t_caller 没有普攻, 只会召(技能的 range 到 1200)。
## 小弟两种, 都用占位的 underling.tscn(史莱姆的画面缩小、染色): t_slimeling 有经验、有掉落表; t_stayer 都没有。咬人那一下 4 点伤害
func _underling_probes() -> Array:
	var ogre := "res://scenes/ogre.tscn"
	var pet := "res://scenes/underling.tscn"
	var bite := {"active_from": 0.1, "active_to": 0.2, "box": [5, 0, 126, 71], "damage": 4, "knockback": 200}
	var slimes := {"kind": "summon", "from": 0.2, "monster": "t_slimeling", "time": 6, "max": 3, "hp": 0.5}
	return [
		{"id": "t_summoner", "name": "T Summoner", "scene": ogre, "hp": 400, "cost": 10, "attack_range": 300,
			"attack": {"box": [0, 0, 220, 240], "damage": 8},
			"skills": [
				{"name": "T Call Slimes", "duration": 0.5, "cooldown": 0.5, "range": [0, 1200], "hits": [slimes]},
				{"name": "T Call Stayer", "duration": 0.5, "cooldown": 0.5, "range": [0, 1200], "hits": [{"kind": "summon", "from": 0.2, "monster": "t_stayer", "stay": true}]},
				{"name": "T Call And Cut", "duration": 0.6, "cooldown": 0.5, "range": [0, 1200], "hits": [slimes, {"from": 0.3, "to": 0.4, "box": [0, 0, 220, 240], "damage": 6}]},
				{"name": "T Slow Call", "duration": 0.5, "cast_time": 1.0, "cooldown": 0.5, "range": [0, 1200], "hits": [slimes]},
				{"name": "T Call Brood", "duration": 0.5, "cooldown": 0.5, "range": [0, 1200], "hits": [{"kind": "summon", "from": 0.2, "monster": "t_brood"}]},
			]},
		{"id": "t_caller", "name": "T Caller", "scene": ogre, "hp": 300, "cost": 10,
			"skills": [{"name": "T Call From Afar", "duration": 0.5, "cooldown": 0.5, "range": [0, 1200], "hits": [{"kind": "summon", "from": 0.2, "monster": "t_slimeling", "time": 6}]}]},
		{"id": "t_slimeling", "name": "T Slimeling", "underling": true, "scene": pet, "hp": 40, "scale": 0.7, "tint": "#c9a0ff",
			"move_speed": 220, "attack_range": 170, "attack": bite, "exp": 7, "drop_table": "slime"},
		{"id": "t_stayer", "name": "T Stayer", "underling": true, "scene": pet, "hp": 40, "scale": 0.7, "tint": "#a0ffd4",
			"move_speed": 220, "attack_range": 170, "attack": bite},
		{"id": "t_brood", "name": "T Brood", "underling": true, "scene": pet, "hp": 40, "scale": 0.7, "tint": "#ffe2a8",
			"move_speed": 220, "attack_range": 170, "attack": bite,   # 自己也会召的小弟(套娃): 召两只史莱姆仔 + 一只留下来的
			"skills": [
				{"name": "T Call Spawn", "duration": 0.5, "cooldown": 0.5, "range": [0, 1200], "hits": [slimes]},
				{"name": "T Call Spawn To Stay", "duration": 0.5, "cooldown": 0.5, "range": [0, 1200],
					"hits": [{"kind": "summon", "from": 0.2, "monster": "t_stayer", "stay": true}]},
			]},
	]

## 真的怪物表 + 小弟的探针(只在内存里, 不写盘)。用完 MonsterDB._reset() 再 ensure_loaded()
func _use_underling_probes() -> void:
	MonsterDB.ensure_loaded()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MonsterDB.PATH))
	data["monsters"].append_array(_underling_probes())
	MonsterDB._reset()
	MonsterDB._parse(data)
	MonsterDB._loaded = true

# ---------------------------------------------------------------- 小弟: 配置
## 怪物召小弟的配置(任务 72): 怪物表的 underling(小弟, 不刷在地牢里)、普攻 / 技能里的 summon 段(monster / time / max / hp / stay)的读法和校验;
## 召的要是写了 underling 的那一种(排在前后面都行; 人物的技能仍然只能召 ally 的); 小弟不能写进刷怪表、不能当 Boss; 写坏了的每一处报一条、换成能用的
func _test_underling_config() -> void:
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "UNDERLING CONFIG: the real monster table loads clean")
	# 真的表里还没有小弟、没有召小弟的招(只做机制: 测试和截图用探针)
	var underlings := 0
	var calls := 0
	for id: String in MonsterDB.ids():
		var d: MonsterDef = MonsterDB.monster(id)
		underlings += 1 if d.underling else 0
		for move in _moves_of(d):
			for seg: AttackDef in [move] + move.segments:
				calls += 1 if seg.kind == AttackDef.Kind.SUMMON else 0
	_check(underlings == 0 and calls == 0 and not MonsterDB.monster("slime").underling and not MonsterDB.monster("shadow_clone").underling
		and MonsterDB.HIT_KINDS == ["melee", "shot", "field", "summon", "buff"] and AttackDef.new().summon_stay == false,
		"UNDERLING CONFIG: nothing in the real table is an underling or calls one yet; summon is the fourth kind of hit segment (buff, task 73, the fifth) and a plain AttackDef says its creature does not stay")

	# ---- 读了: 普攻 / 技能里都能写 summon 段; 数值照写; 这一段没有伤害和判定框上的其它数值
	MonsterDB._reset()
	MonsterDB._parse({"monsters": _underling_probes() + [
		{"id": "u_basic_caller", "name": "U Basic Caller", "scene": "res://scenes/ogre.tscn", "hp": 100, "cost": 10,
			"attack": {"duration": 0.5, "hits": [{"kind": "summon", "from": 0.1, "monster": "u_pic_pet", "fx": "res://assets/fx/glow.png"}]}},
		{"id": "u_pic_pet", "name": "U Pic Pet", "underling": true, "hp": 30,
			"picture": {"image": "res://assets/monsters/sylvana/sporeling.png", "scale": 0.5}},
	]})
	MonsterDB._loaded = true
	var lord := MonsterDB.monster("t_summoner")
	var caller := MonsterDB.monster("t_caller")
	var brood := MonsterDB.monster("t_brood")
	_check(MonsterDB.errors.is_empty() and lord != null and lord.skills.size() == 5 and not lord.underling and lord.cost == 10
		and caller != null and caller.attack == null and caller.skills.size() == 1
		and brood != null and brood.underling and brood.skills.size() == 2 and lord.skills[4].attack.monster == "t_brood",
		"UNDERLING CONFIG: the probe monsters load clean - the underling may be listed after the monster that calls it, and one underling may call underlings of its own  %s" % str(MonsterDB.errors))
	var call: AttackDef = lord.skills[0].attack
	var keeper: AttackDef = lord.skills[1].attack
	var both: AttackDef = lord.skills[2].attack
	_check(call.kind == AttackDef.Kind.SUMMON and call.monster == "t_slimeling" and is_equal_approx(call.summon_time, 6.0) and call.summon_max == 3
		and is_equal_approx(call.summon_hp, 0.5) and not call.summon_stay and is_equal_approx(call.active_from, 0.2) and call.active_to == call.active_from
		and call.damage == 0 and call.knockback == 0.0 and call.launch == 0.0 and call.down == 0.0 and call.hitstop == 0.0 and call.stun == 0.0
		and is_equal_approx(call.duration, 0.5) and call.anim == "attack",
		"UNDERLING CONFIG: a skill's summon segment reads its creature, life span, cap and HP multiplier - 6 s, at most 3, half HP, not staying - as one instant (to = from) that carries no damage or hit reactions")
	_check(keeper.kind == AttackDef.Kind.SUMMON and keeper.monster == "t_stayer" and keeper.summon_stay and keeper.summon_time == 0.0 and keeper.summon_max == 1 and keeper.summon_hp == 1.0,
		"UNDERLING CONFIG: time, max and hp left out read as no limit, one and x1; stay: true reads in")
	_check(both.kind == AttackDef.Kind.SUMMON and both.segments.size() == 1 and both.segments[0].kind == AttackDef.Kind.MELEE
		and is_equal_approx(both.segments[0].active_from, 0.3) and both.segments[0].damage == 6 and is_equal_approx(both.duration, 0.6),
		"UNDERLING CONFIG: a summon can lead a move that strikes afterwards - the cut keeps its own numbers as the second segment")
	_check(is_equal_approx(lord.skills[3].attack.cast_time, 1.0) and lord.skills[3].attack.kind == AttackDef.Kind.SUMMON, "UNDERLING CONFIG: a summon move may be written with a cast time like any move")
	var basic := MonsterDB.monster("u_basic_caller").attack
	_check(basic != null and basic.kind == AttackDef.Kind.SUMMON and basic.monster == "u_pic_pet" and basic.summon_time == 0.0 and not basic.fx.is_empty(),
		"UNDERLING CONFIG: a basic attack's hit list takes a summon segment too, with its own effect")
	var pet := MonsterDB.monster("t_slimeling")
	var stayer := MonsterDB.monster("t_stayer")
	_check(pet != null and pet.underling and not pet.ally and pet.cost == 1 and pet.exp == 7 and pet.drop_table == "slime" and stayer != null and stayer.underling
		and stayer.cost == 1 and stayer.exp == 0 and stayer.drop_table == "",
		"UNDERLING CONFIG: an underling row reads its flag, needs no cost and keeps its own exp / drop table")

	# ---- spawn: 场景的根节点带 Underling 脚本; 不做场景的(写了 picture)生成一个带 Underling 脚本的光杆节点; 会召的怪自己还是普通的怪
	var s_pet := MonsterDB.spawn("t_slimeling")
	var s_pic := MonsterDB.spawn("u_pic_pet")
	var s_lord := MonsterDB.spawn("t_summoner")
	_check(s_pet != null and s_pet is Underling and s_pet is Monster and s_pet.get_node_or_null("Visual/Anim") != null
		and s_pet.team == Entity.Team.MONSTER and s_pet.master == null and s_pet.life == INF and not s_pet.is_gone()
		and s_pic != null and s_pic is Underling and s_pic.get_node_or_null("Visual") == null
		and s_lord != null and not (s_lord is Summoned) and s_lord._underlings.is_empty() and s_lord.skills[0] != call,
		"UNDERLING CONFIG: spawning an underling gives an Underling built from its scene (or a bare node with the Underling script when it only has a picture), on the monsters' team with no master and no time limit; the summoner itself is an ordinary monster holding its own copy of the move")
	if s_lord != null:
		s_lord.skills[0].summon_max = 9
	_check(s_lord != null and call.summon_max == 3 and s_lord.skills[0].summon_max == 9, "UNDERLING CONFIG: a spawned summoner's copy can be changed without touching the table")
	for s in [s_pet, s_pic, s_lord]:
		if s != null:
			s.free()

	# ---- 写坏了的每一处报一条、换成能用的(主人排在它的前面, 召的却排在后面: 读完整个表才查)
	var bite := {"active_from": 0.1, "active_to": 0.2, "box": [5, 0, 126, 71], "damage": 4}
	MonsterDB._reset()
	MonsterDB._parse({"monsters": [
		{"id": "u_lord", "name": "U Lord", "scene": "res://scenes/ogre.tscn", "hp": 100, "cost": 10, "skills": [
			{"name": "U Bad Call", "duration": 0.5, "hits": [{"kind": "summon", "from": 0.1, "monster": "u_pet", "time": -2, "max": 0, "hp": 0, "stay": "yes", "damage": 10, "to": 0.4, "visual": {"image": "res://icon.svg"}}]},
			{"name": "U No Name", "duration": 0.5, "hits": [{"kind": "summon", "from": 0.1, "time": 5}]},
			{"name": "U Wrong Kind", "duration": 0.5, "hits": [{"kind": "summon", "from": 0.1, "monster": "u_lord"}]},
			{"name": "U No Monster", "duration": 0.5, "hits": [{"kind": "summon", "from": 0.1, "monster": "nope"}]},
			{"name": "U Late", "duration": 0.4, "hits": [{"kind": "summon", "from": 0.9, "monster": "u_pet"}]},
			{"name": "U Overlap", "duration": 0.5, "hits": [{"kind": "summon", "from": 0.1, "monster": "u_pet"}, {"kind": "summon", "from": 0.05, "monster": "u_pet"}]},
			{"name": "U Kind", "duration": 0.5, "hits": [{"kind": "portal", "from": 0.1}]},
		]},
		{"id": "u_pet", "name": "U Pet", "underling": true, "scene": "res://scenes/underling.tscn", "hp": 30, "attack": bite},
		{"id": "u_both", "name": "U Both", "ally": true, "underling": true, "scene": "res://scenes/summon.tscn", "hp": 30},
		{"id": "u_maybe", "name": "U Maybe", "underling": "yes", "scene": "res://scenes/slime.tscn", "hp": 30, "cost": 5},
		{"id": "u_wrong_scene", "name": "U Wrong Scene", "underling": true, "scene": "res://scenes/slime.tscn", "hp": 30},
		{"id": "u_ally_scene", "name": "U Ally Scene", "underling": true, "scene": "res://scenes/summon.tscn", "hp": 30},
		{"id": "u_no_scene", "name": "U No Scene", "underling": true, "hp": 30},
	]})
	MonsterDB._loaded = true
	var bad := MonsterDB.errors
	_check(bad.size() == 18
		and _reports(bad, "怪物 'u_lord' 的 skills[0] 的 hits[0] 里有不认识的字段 'damage'(可以用的是 [\"kind\", \"from\", \"fx\", \"monster\", \"time\", \"max\", \"hp\", \"stay\"])")
		and _reports(bad, "怪物 'u_lord' 的 skills[0] 的 hits[0] 里有不认识的字段 'visual'(可以用的是 [\"kind\", \"from\", \"fx\", \"monster\", \"time\", \"max\", \"hp\", \"stay\"])")
		and _reports(bad, "怪物 'u_lord' 的 skills[0] 的 hits[0] 里有不认识的字段 'to'(可以用的是 [\"kind\", \"from\", \"fx\", \"monster\", \"time\", \"max\", \"hp\", \"stay\"])")
		and _reports(bad, "怪物 'u_lord' 的 skills[0] 的 hits[0] 的 time 要 > 0: '-2'") and _reports(bad, "怪物 'u_lord' 的 skills[0] 的 hits[0] 的 max 要是一个 >= 1 的整数: '0'")
		and _reports(bad, "怪物 'u_lord' 的 skills[0] 的 hits[0] 的 hp 要 > 0: '0'") and _reports(bad, "怪物 'u_lord' 的 skills[0] 的 hits[0] 的 stay 只能是 true / false: 'yes'")
		and _reports(bad, "怪物 'u_lord' 的 skills[1] 的 hits[0]: 召小弟的那一段要有 monster(怪物表里的 id, 那一种要写 \"underling\": true)")
		and _reports(bad, "怪物 'u_lord' 的招里召的 'u_lord' 在怪物表里没有写 \"underling\": true(小弟站在怪物这边, 不刷在地牢里)")
		and _reports(bad, "怪物 'u_lord' 的招里召的小弟 'nope' 在怪物表里不存在")
		and _reports(bad, "怪物 'u_lord' 的 skills[4] 的 hits[0]: from(0.90) 超过了动作的时长 duration(0.40), 这一段永远放不出来")
		and _reports(bad, "怪物 'u_lord' 的 skills[5] 的 hits[1]: 和上一段判定在时间上重叠了(上一段到 0.10 才结束)")
		and _reports(bad, "怪物 'u_lord' 的 skills[6] 的 hits[0] 的 kind 只能是 [\"melee\", \"shot\", \"field\", \"summon\", \"buff\"](不写是 melee): 'portal'")
		and _reports(bad, "怪物 'u_both': ally 和 underling 只能写一个(替人物打的是召唤物, 替怪物打的是小弟)")
		and _reports(bad, "怪物 'u_maybe' 的 underling 只能是 true / false: 'yes'")
		and _reports(bad, "怪物 'u_wrong_scene': 小弟(underling)的场景 res://scenes/slime.tscn 的根节点要带 Underling 脚本(替怪物打的才是小弟)")
		and _reports(bad, "怪物 'u_ally_scene': 小弟(underling)的场景 res://scenes/summon.tscn 的根节点要带 Underling 脚本(替怪物打的才是小弟)")
		and _reports(bad, "怪物 'u_no_scene': 场景不存在: 'res://scenes/u_no_scene.tscn'"),
		"UNDERLING VALIDATION: every broken spot is reported once (%d, expected 18) - a summon segment with stray keys or bad numbers, no creature, a creature that is not an underling or not in the table, a late release, overlapping segments, a bad kind; both flags on one row, a bad flag, a scene without the Underling script or none at all  %s" % [bad.size(), str(bad)])
	var broken := MonsterDB.monster("u_lord")
	var both_row := MonsterDB.monster("u_both")
	var maybe := MonsterDB.monster("u_maybe")
	var bad_call: AttackDef = broken.skills[0].attack if broken != null and not broken.skills.is_empty() else null
	_check(broken != null and broken.skills.size() == 6 and bad_call != null and bad_call.kind == AttackDef.Kind.SUMMON and bad_call.monster == "u_pet"
		and bad_call.summon_time == 0.0 and bad_call.summon_max == 1 and bad_call.summon_hp == 1.0 and not bad_call.summon_stay and bad_call.damage == 0 and bad_call.visual.is_empty()
		and is_equal_approx(broken.skills[4].attack.active_from, 0.4) and broken.skills[4].attack.active_to == broken.skills[4].attack.active_from
		and broken.skills[5].attack.segments.size() == 1 and both_row != null and both_row.ally and not both_row.underling and both_row.cost == 1
		and maybe != null and not maybe.underling and maybe.cost == 5 and MonsterDB.ids() == ["u_lord", "u_pet", "u_both", "u_maybe", "u_wrong_scene", "u_ally_scene", "u_no_scene"]
		and not _reports(bad, "u_pet"),
		"UNDERLING VALIDATION: the broken values fall back - no time limit, one, x1, not staying, no damage, no picture of its own; a late release is pulled to the end of the motion; overlapping segments are still both read; a skill with no usable hit is dropped; both flags keep ally; a bad flag reads as no underling; the good row listed after its summoner draws no word")

	# ---- 人物的技能召不了小弟(它要的是 ally 的); 小弟写不进地牢的刷怪表、当不了 Boss(同召唤物)
	_use_underling_probes()
	_check(MonsterDB.errors.is_empty(), "UNDERLING CONFIG: the real table plus the probes loads clean  %s" % str(MonsterDB.errors))
	SkillDB._reset()
	SkillDB._loaded = true
	SkillDB._parse({"basic": {"ground": [{}], "air": {}}, "skills": [
		{"id": "u_call_from_skill", "name": "U Call From Skill", "type": "attack", "icon": "res://icon.svg", "pos": [0, 0],
			"hits": [{"kind": "summon", "from": 0.1, "monster": "t_slimeling", "time": 5}]}]})
	_check(SkillDB.errors.size() == 1 and _reports(SkillDB.errors, "技能 'u_call_from_skill': 召唤的怪物 't_slimeling' 在怪物表里没有写 \"ally\": true(召唤物站在人物这边, 不刷在地牢里)"),
		"UNDERLING CONFIG: a character's skill may not call an underling - it still asks for an ally  %s" % str(SkillDB.errors))
	SkillDB._reset()
	SkillDB.ensure_loaded()
	WorldDB._reset()
	WorldDB._parse({
		"difficulties": [{"id": "normal", "name": "Normal", "color": "#ffffff", "level": 0, "hp": 1.0, "damage": 1.0, "exp": 1.0, "drops": 1.0}],
		"regions": [{"id": "woods", "name": "Woods", "at": [0.5, 0.5], "color": "#00ff00", "terrain": "woods", "dungeons": [
			{"id": "trail", "name": "Trail", "level": 1, "rooms": 3, "monsters": [{"id": "t_slimeling"}, {"id": "slime"}], "boss": "t_slimeling", "boss_minions": [{"id": "t_stayer"}],
				"elites": [{"id": "t_slimeling"}]},
		]}],
	})
	WorldDB._loaded = true
	var wbad := WorldDB.errors
	_check(wbad.size() == 4 and str(wbad).count("是小弟(怪物表里的 underling), 是别的怪召出来的, 不能刷在地牢里") == 3
		and _reports(wbad, "'t_slimeling' 是小弟(怪物表里的 underling), 是别的怪召出来的, 不能当 Boss")
		and WorldDB.dungeon("trail").monsters.size() == 1 and WorldDB.dungeon("trail").monsters[0].id == "slime" and WorldDB.dungeon("trail").boss == "",
		"UNDERLING CONFIG: a dungeon may not list an underling among its monsters, elites or boss minions, nor make it the boss (%d)  %s" % [wbad.size(), str(wbad)])
	WorldDB._reset()
	WorldDB.ensure_loaded()
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(WorldDB.errors.is_empty() and MonsterDB.errors.is_empty() and SkillDB.errors.is_empty() and not MonsterDB.has("t_slimeling"), "UNDERLING CONFIG: the real configs are back")

# ---------------------------------------------------------------- 小弟: 规则
## 怪物召小弟的规则(任务 72, 和 DNF 里怪物召出来的小怪一样)。帧数都从出招那一帧的后一帧数起:
## 招到了 summon 段的 from 那一刻在主人身边召出小弟——队伍 = 怪(追人物和人物的召唤物里最近的一个, 别的怪的招从它身上穿过去), 等级 / 难度跟主人、
## 按房间的规矩加强, 算房间里的怪(门要等它也没了才开); 被打死照自己那一行给经验和掉落、算人物击杀, 被人物的打中涨连击数;
## 到时间 / 主人死了跟着消失(不算被打死, 什么都不留), 写了 stay 的留下来游走; 同时最多 max 只, 满了不补; 出手前 / 读条里被打断就不召;
## 不用够得着人物(只看技能的 range); 没有要打的守在主人身边; 不换房间
func _test_underling_rules() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var battle: BattleSpace = main.get_node("Battle")
	_use_underling_probes()
	_check(MonsterDB.errors.is_empty(), "UNDERLING: the probe monsters load clean  %s" % str(MonsterDB.errors))
	_pacify(main)
	player.max_hp = 5000
	player.hp = 5000
	player.hp_regen = 0.0   # 关掉自然回复: 下面按"人物掉了多少"对数
	var lane := 416.0
	player.global_position = _at(main, Vector2(300.0, lane))
	player.facing = 1
	var room := _room(main)
	var died: Array = []
	var landed: Array = []
	var gains: Array = []
	var released: Array = []   # [放出者, 那一段]
	battle.entity_died.connect(func(e: Entity) -> void: died.append(e))
	battle.hit_landed.connect(func(a: Entity, t: Entity, _h: Hitbox, _n: int) -> void: landed.append([a, t]))
	battle.fx_released.connect(func(a: Entity, seg: AttackDef) -> void: released.append([a, seg]))
	player.exp_gained.connect(func(n: int) -> void: gains.append(n))
	var hurt := AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.3, "knockback": 0.0})

	# ---- 召出来: 0.2 秒那一下, 主人身后多出一个队伍 = 怪的小弟
	var lord := _spawn_monster(main, "t_summoner", Vector2(700.0, lane))
	room.monsters.append(lord)   # 当它是这个房间刷出来的
	room.pack_of.append(-1)
	lord.facing = 1
	var call: AttackDef = lord.skills[0]
	_check(lord.start_attack(call) and lord.underlings_of("t_slimeling").is_empty() and room.live_monster_count() == 1 and lord.attack_def == call and call.kind == AttackDef.Kind.SUMMON,
		"UNDERLING: a summon move starts like any move; nothing is called before its segment's moment")
	await _step(10)
	_check(lord.underlings_of("t_slimeling").is_empty() and room.live_monster_count() == 1, "UNDERLING: ...and nothing is out 10 frames in (the segment waits for 0.2 s)")
	var called := await _until(func() -> bool: return lord.underlings_of("t_slimeling").size() == 1, 20)
	var pack := lord.underlings_of("t_slimeling")
	var u: Underling = pack[0] if not pack.is_empty() else null
	# 小弟一出来 AI 就在跑: 站位(离主人多远)/ 朝向 / 这一刻还剩的时间在它出来的那一帧记下, 然后把它的 AI 关掉
	var born_off := u.global_position - lord.global_position if u != null else Vector2.INF
	var born_facing := u.facing if u != null else 0
	var born_life := u.life if u != null else -1.0
	if u != null:
		u.ai_enabled = false
	await _step(2)   # 状态面板的数字晚一帧
	_check(called and u != null and u is Underling and u is Monster and u.get_parent() == lord.get_parent() and u.arena == lord.arena
		and u.team == Entity.Team.MONSTER and u.master == lord and u.kind == "t_slimeling" and u.def.id == "t_slimeling" and u.rank == Monster.Rank.NORMAL
		and u.level == lord.level and u.difficulty == lord.difficulty and u.max_hp == 20 and u.hp == 20 and born_life <= 6.0 and born_life > 5.9
		and born_off.distance_to(Vector2(-110.0, 50.0)) < 0.01 and born_facing == 1 and not u.stay
		and battle.entities.has(u) and released == [[lord, call]] and room.monsters.has(u) and room.pack_of.size() == room.monsters.size() and room.pack_of.back() == -1
		and room.live_monster_count() == 2 and _hud_label(main, "monsters").begins_with("Monsters  2"),
		"UNDERLING: at 0.2 s a Slimeling appears behind its master, on the monsters' team with the master's level / difficulty and half the table's HP, 6 s of life; it is registered like any fighter and counts as a monster of the room (the status panel says 2); the segment announces itself like any other")

	# ---- 打谁: 追人物和人物的召唤物里最近的一个; 别的怪的招从它身上穿过去; 人物的打中它涨连击数
	u.ai_enabled = false
	var clone := Summon.call_(room.world, lord.arena, player, SkillDB.attack(SkillDB.skill("phantom_double"), 1))
	clone.ai_enabled = false
	clone.global_position = u.global_position + Vector2(90.0, 0.0)
	_check(clone != null and clone.team == Entity.Team.PLAYER and u._foe() == clone,
		"UNDERLING: it goes for the nearest one on the player's side - the character's clone standing closer than the character")
	clone.global_position = player.global_position + Vector2(-50.0, 0.0)
	_check(u._foe() == player, "UNDERLING: ...and for the character when the clone stands farther off")
	var other_field := Arena.new()   # 一块没挂在树上的场地(别的房间的那种)
	var elsewhere := Summon.call_(room.world, other_field, player, SkillDB.attack(SkillDB.skill("phantom_double"), 1))
	elsewhere.global_position = u.global_position + Vector2(5.0, 0.0)
	_check(u._foe() == player, "UNDERLING: ...and it ignores enemies that belong to another field, however close they stand")
	elsewhere.queue_free()
	other_field.free()
	clone.take_hit(player, Hitbox.new(player, _lethal_def()))
	clone.global_position = u.global_position + Vector2(5.0, 0.0)
	_check(clone.is_dead() and u._foe() == player, "UNDERLING: ...and the dead")
	var other := _spawn_monster(main, "slime", u.global_position + Vector2(-60.0, 0.0))
	other.facing = 1
	var hp0 := u.hp
	_check(other._move_reaches(other.attack, u), "UNDERLING: setup - the slime's swing would reach the underling")
	other.start_attack(other.attack)
	await _step(30)
	_check(u.hp == hp0 and landed.filter(func(h: Array) -> bool: return h[1] == u).is_empty(), "UNDERLING: another monster's attack passes through it - no hit, no damage")
	other.queue_free()
	clone.queue_free()
	await _step(1)
	player.global_position = u.global_position + Vector2(-120.0, 0.0)
	player.facing = 1
	var combo0 := battle.combo.count
	var poke := AttackDef.make({"box": Rect2(0, 0, 180, 300), "damage": 3, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})   # 够不到 230 像素外的主人, 只打小弟
	player.start_attack(poke)
	var poked := await _until(func() -> bool: return u.hp < hp0, 30)
	_check(poked and u.hp == hp0 - _damage(player, u, poke) and battle.combo.count == combo0 + 1
		and landed.any(func(h: Array) -> bool: return h[0] == player and h[1] == u), "UNDERLING: the character's hit lands on it like on any monster and adds to the combo")
	await _until(func() -> bool: return player.state != Entity.State.ATTACK, 40)

	# ---- 小弟打人物: 追上去、同格了出手, 伤害按自己的攻击力算(4), 是怪打人物的那一下
	player.global_position = _at(main, Vector2(300.0, lane))
	await _step(2)
	u.ai_enabled = true
	var php0 := player.hp
	var bit := await _until(func() -> bool: return player.hp < php0, 240)
	_check(bit and player.hp == php0 - _damage(u, player, u.attack) and landed.any(func(h: Array) -> bool: return h[0] == u and h[1] == player),
		"UNDERLING: it walks up to the character, lines up and bites - a monster's hit on the player like any other")
	u.ai_enabled = false
	player.global_position = _at(main, Vector2(130.0, 560.0))   # 挪远: 下面打死小弟掉的金币走近了会自动捡

	# ---- 同时最多 3 只: 再放这一段不补; 死了一只才补; 另一个主人各算各的; 另一种小弟另算
	lord._release(call)
	lord._release(call)
	pack = lord.underlings_of("t_slimeling")
	var second: Underling = pack[1] if pack.size() > 1 else null
	var third: Underling = pack[2] if pack.size() > 2 else null
	_check(pack.size() == 3 and room.live_monster_count() == 4 and second != null and third != null
		and second.global_position.distance_to(lord.global_position + Vector2(110.0, 50.0)) < 0.01 and third.global_position.distance_to(lord.global_position + Vector2(-110.0, -60.0)) < 0.01,
		"UNDERLING: two more releases fill the pack to the cap of 3, each new one standing on the next free spot")
	var calls0 := released.count([lord, call])
	lord._release(call)
	_check(lord.underlings_of("t_slimeling").size() == 3 and room.live_monster_count() == 4 and is_instance_valid(third) and not third.is_gone()
		and released.count([lord, call]) == calls0 + 1,
		"UNDERLING: a fourth release calls nothing while three are out - the living ones are not traded in (the move still plays and announces itself)")
	var other_lord := _spawn_monster(main, "t_caller", Vector2(1000.0, 300.0))
	room.monsters.append(other_lord)
	room.pack_of.append(-1)
	other_lord._release(other_lord.skills[0])
	var other_pet: Underling = other_lord.underlings_of("t_slimeling")[0] if not other_lord.underlings_of("t_slimeling").is_empty() else null
	lord._release(lord.skills[1])
	var stayer: Underling = lord.underlings_of("t_stayer")[0] if not lord.underlings_of("t_stayer").is_empty() else null
	_check(other_pet != null and other_pet.master == other_lord and lord.underlings_of("t_slimeling").size() == 3
		and stayer != null and stayer.life == INF and stayer.stay and lord.underlings_of("t_stayer").size() == 1 and room.live_monster_count() == 7
		and stayer.global_position.distance_to(lord.global_position + Vector2(110.0, -60.0)) < 0.01 and lord.living_underlings() == [u, second, third, stayer],
		"UNDERLING: the cap is counted per master and per kind - another lord gets its own, and a segment without time calls one that never times out; the newcomer takes the next free spot counting every underling its master holds, whatever the kind")
	third.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(1)
	_check(third.is_dead() and lord.underlings_of("t_slimeling").size() == 2, "UNDERLING: a dead one leaves the pack")
	lord._release(call)
	var fourth: Underling = lord.underlings_of("t_slimeling")[2] if lord.underlings_of("t_slimeling").size() > 2 else null
	_check(lord.underlings_of("t_slimeling").size() == 3 and not lord.underlings_of("t_slimeling").has(third) and fourth != null and fourth != third,
		"UNDERLING: ...and the next release tops the pack back up to 3 with a new one")

	# ---- 期限: 到时间淡出消失——不算被打死(不发 died、不给经验、不掉东西), 不再算主人带着的 / 房间里的, 头顶的信息跟着收
	u.take_hit(player, Hitbox.new(player, hurt))
	await _step(2)
	var shown: bool = u.tag.visible
	for pile in _piles(room.world):
		pile.queue_free()   # 先收掉之前打死的那只掉的金币: 下面人物要站到小弟跟前, 会踩到金币(走过去自动捡), 数就不对了
	await _step(1)
	var items0 := _ground(room.world).size()
	var piles0 := _piles(room.world).size()
	var died0 := died.size()
	var g0 := gains.size()
	u.life = 5.0   # 别在等硬直的时候就到时间
	await _step(25)   # 等那一下的硬直过了, 让它正在咬人物的时候到时间
	player.global_position = u.global_position + Vector2(-110.0, 0.0)   # 就站在它跟前: 淡出的时候它要是还动手, 这几帧里就咬得到
	var biting := u.start_attack(u.attack) and u.attack_def == u.attack
	var landed0 := landed.size()
	u._cooldown = 0.0
	u.life = 0.05
	u.ai_enabled = true   # 淡出的时候 AI 开着(出手的间隔也过了): 也不该再动手
	await _step(4)
	# 先看它还在不在: 淡出的时间改坏了的话它这一刻已经被释放了(直接去读是脚本报错, 不是一条红的断言)
	var expiring: bool = is_instance_valid(u) and u.is_gone() and u.life <= 0.0 and not u.is_dead()
	var dropped: bool = biting and is_instance_valid(u) and u.attack_def == null and u.state != Entity.State.ATTACK
	await _step(1)   # 头顶的信息在下一帧的 process 里跟着收
	# 这一刻它还在、淡到一半(淡出的时间改坏了的话这一刻已经释放了 / 还是完全不透明)
	var fading: bool = is_instance_valid(u) and u.visual.modulate.a < 0.99 and u.visual.modulate.a > 0.8
	var tag_gone: bool = fading and not u.tag.visible
	_check(shown and expiring and dropped and tag_gone and fading and died.size() == died0 and gains.size() == g0
		and lord.underlings_of("t_slimeling").size() == 2 and room.live_monster_count() == 6,
		"UNDERLING: when its time is up an underling fades out on its own - the attack in its hands is dropped, it is not dead, its tag goes with it, nothing is reported, and it no longer counts as out or as a monster of the room")
	var vanished := await _until_freed(u, 60) if fading else false
	var struck := false   # 这段时间里出的手有没有它出的(旁边另外两只 AI 开着, 照样在咬人物): 它已经没了——出手的人已经释放了的只可能是它
	for i in range(landed0, landed.size()):
		struck = struck or not is_instance_valid(landed[i][0])
	_check(vanished and not struck and died.size() == died0 and gains.size() == g0 and _ground(room.world).size() == items0 and _piles(room.world).size() == piles0,
		"UNDERLING: ...and is freed without ever striking, reporting a death, exp or loot")
	player.global_position = _at(main, Vector2(130.0, 560.0))   # 挪回去(下面打死小弟掉的金币走近了会自动捡)
	await _step(1)

	# ---- 被打死: 照自己那一行给经验、按自己的掉落表掉东西, 算人物击杀(任务日志记三笔); 什么都不写的什么都不留、也照样算击杀
	var victim := second
	var lv := player.level
	items0 = _ground(room.world).size()
	piles0 = _piles(room.world).size()
	var gold0 := 0
	for pile in _piles(room.world):
		gold0 += pile.amount
	var k0 := [player.quests.count("kill:"), player.quests.count("kill:t_slimeling"), player.quests.count("kill_rank:normal")]
	seed(72)
	var want_loot := DropDB.roll("slime", victim.level, null, 1.0)
	var want_gold := DropDB.roll_gold("slime", victim.level, DropDB.gold_scale(victim.rank), null, 1.0)
	seed(72)
	died0 = died.size()
	g0 = gains.size()
	victim.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	var gold_now := 0
	for pile in _piles(room.world):
		gold_now += pile.amount
	_check(victim.is_dead() and died.size() == died0 + 1 and died.back() == victim and gains.slice(g0) == [CharacterDB.monster_exp(7, victim.level, lv)]
		and _ground(room.world).size() == items0 + want_loot.size() and _piles(room.world).size() == piles0 + (1 if want_gold > 0 else 0) and gold_now == gold0 + want_gold
		and [player.quests.count("kill:"), player.quests.count("kill:t_slimeling"), player.quests.count("kill_rank:normal")] == [k0[0] + 1, k0[1] + 1, k0[2] + 1],
		"UNDERLING: killed by the character an underling gives what its own row says - 7 exp at its level and the rolls of its own drop table (%d gold) - and counts as a kill of its kind and rank" % want_gold)
	died0 = died.size()
	items0 = _ground(room.world).size()
	piles0 = _piles(room.world).size()
	g0 = gains.size()
	stayer.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	_check(stayer.is_dead() and died.size() == died0 + 1 and gains.size() == g0 and _ground(room.world).size() == items0 and _piles(room.world).size() == piles0,
		"UNDERLING: one whose row offers nothing gives nothing when killed - but it is a kill all the same")

	# ---- 主人死了: 没写 stay 的跟着消失(不算被打死、什么都不留、不算击杀), 写了 stay 的留下来; 各自只管自己的
	lord._release(call)          # 补到两只(上一个死了)
	lord._release(lord.skills[1])   # 再召一只留下的(上一只被打死了)
	var keeper: Underling = lord.underlings_of("t_stayer")[0] if not lord.underlings_of("t_stayer").is_empty() else null
	pack = lord.underlings_of("t_slimeling")
	var fallen: Underling = pack[0] if not pack.is_empty() else null
	fallen.take_hit(player, Hitbox.new(player, _lethal_def()))   # 先打死一只: 它已经在死了, 主人死了不该再碰它
	await _step(2)
	pack = lord.underlings_of("t_slimeling")
	var pk0 := player.quests.count("kill:")
	died0 = died.size()
	g0 = gains.size()
	var at_death: Array = []   # 主人发 died 的那一刻房间里还活着几只(lambda 里改不了捕获的局部变量, 用数组)
	var on_death := func(e: Entity) -> void:
		if e == lord:
			at_death.append(room.live_monster_count())
	battle.entity_died.connect(on_death)
	lord.take_hit(player, Hitbox.new(player, _lethal_def()))
	battle.entity_died.disconnect(on_death)
	_check(lord.is_dead() and fallen.is_dead() and not fallen.is_gone() and pack.size() == 1 and pack.all(func(s: Underling) -> bool: return s.is_gone() and s.life == 0.0 and not s.is_dead())
		and keeper != null and not keeper.is_gone() and not keeper.is_dead() and keeper.master == lord and keeper.team == Entity.Team.MONSTER
		and died.size() == died0 + 1 and died.back() == lord and at_death == [3] and gains.size() == g0 and player.quests.count("kill:") == pk0 + 1,
		"UNDERLING: when the master dies the underlings that were not told to stay go with it on the spot - faded, not killed, nothing left behind and no kill counted - while one written stay: true remains and one already dying is left alone; by the time the master's death is reported the room counts three")
	await _step(40)
	_check(is_instance_valid(keeper) and not keeper.is_gone() and room.live_monster_count() == 3,
		"UNDERLING: ...the room is still not empty: the one that stays is left, with the other lord and its own")
	keeper.ai_enabled = true
	keeper.global_position = _at(main, Vector2(900.0, lane))
	keeper.aggro_range = 0.0   # 人物在追击范围之外: 没有要打的
	keeper._idle_about(1.0 / 60.0)
	_check(keeper._wander_timer > 0.0, "UNDERLING: one left behind by a dead master idles like a spawned monster - it wanders instead of keeping by the body")
	other_lord.take_hit(player, Hitbox.new(player, _lethal_def()))
	_check(other_pet.is_gone() and not other_pet.is_dead() and other_lord.underlings_of("t_slimeling").is_empty() and not keeper.is_gone(),
		"UNDERLING: each master takes its own - the other lord's underling goes with that lord, the one that stays is left alone")

	# ---- 套娃: 小弟自己也会召小弟。最上头的主人死了, 中间那一层和它召的、没写 stay 的一层一层当场跟着走(数房间就是对的); 写了 stay 的留下
	var brood_lord := _spawn_monster(main, "t_summoner", Vector2(700.0, 560.0))
	room.monsters.append(brood_lord)
	room.pack_of.append(-1)
	brood_lord._release(brood_lord.skills[4])
	var brood: Underling = brood_lord.underlings_of("t_brood")[0] if not brood_lord.underlings_of("t_brood").is_empty() else null
	if brood != null:
		brood._release(brood.skills[0])
		brood._release(brood.skills[0])
		brood._release(brood.skills[1])
		brood.ai_enabled = false
	var brood_pack: Array = brood.underlings_of("t_slimeling") if brood != null else []
	var grand: Underling = brood.underlings_of("t_stayer")[0] if brood != null and not brood.underlings_of("t_stayer").is_empty() else null
	for s: Underling in brood_pack:
		s.ai_enabled = false
	if grand != null:
		grand.ai_enabled = false
	var n0 := room.live_monster_count()
	died0 = died.size()
	brood_lord.take_hit(player, Hitbox.new(player, _lethal_def()))
	_check(brood != null and brood_pack.size() == 2 and grand != null and brood.master == brood_lord and brood_pack[0].master == brood
		and brood.is_gone() and not brood.is_dead() and brood_pack.all(func(s: Underling) -> bool: return s.is_gone() and not s.is_dead()) and not grand.is_gone()
		and room.live_monster_count() == n0 - 4 and died.size() == died0 + 1 and died.back() == brood_lord,
		"UNDERLING: an underling may call underlings of its own - when the top master dies, the middle one and all it called without stay go in the same instant (none of it a kill) and the room count is right at once; a grandchild written stay is left")
	# 中间那一层到时间没了(不走 die): 它召的没写 stay 的跟着走
	var brood_lord2 := _spawn_monster(main, "t_summoner", Vector2(700.0, 560.0))
	room.monsters.append(brood_lord2)
	room.pack_of.append(-1)
	brood_lord2._release(brood_lord2.skills[4])
	var brood2: Underling = brood_lord2.underlings_of("t_brood")[0] if not brood_lord2.underlings_of("t_brood").is_empty() else null
	if brood2 != null:
		brood2._release(brood2.skills[0])
		brood2._release(brood2.skills[0])
		brood2.life = 0.05
	var pack2: Array = brood2.underlings_of("t_slimeling") if brood2 != null else []
	n0 = room.live_monster_count()
	died0 = died.size()
	await _step(4)
	_check(pack2.size() == 2 and brood2.is_gone() and not brood2.is_dead() and pack2.all(func(s: Underling) -> bool: return s.is_gone() and not s.is_dead())
		and room.live_monster_count() == n0 - 3 and died.size() == died0 and not grand.is_gone(),
		"UNDERLING: ...and when the middle one runs out of time instead, the ones it called without stay fade with it on the spot - nothing among them reported as a death")
	await _clear_field(main)

	# ---- 主人没死、直接被释放了(不走 die): 小弟下一帧跟着没(不算被打死)
	var vanishing := _spawn_monster(main, "t_summoner", Vector2(900.0, lane))
	vanishing._release(vanishing.skills[0])
	var orphan: Underling = vanishing.underlings_of("t_slimeling")[0] if not vanishing.underlings_of("t_slimeling").is_empty() else null
	vanishing.queue_free()
	await _step(2)
	_check(orphan != null and not is_instance_valid(vanishing) and orphan.is_gone() and not orphan.is_dead(),
		"UNDERLING: a master that is removed outright - neither killed nor timed out - takes its underlings with it as well")

	# ---- 没有要打的: 守在主人身边——离远了跟上去, 近了就站着(人物在追击范围之外)
	var lord2 := _spawn_monster(main, "t_caller", Vector2(900.0, lane))
	room.monsters.append(lord2)
	room.pack_of.append(-1)
	lord2.facing = 1
	lord2._release(lord2.skills[0])
	var pet2: Underling = lord2.underlings_of("t_slimeling")[0] if not lord2.underlings_of("t_slimeling").is_empty() else null
	pet2.ai_enabled = true
	pet2.aggro_range = 0.0
	pet2._idle_about(1.0 / 60.0)
	_check(pet2.velocity == Vector2.ZERO and pet2._wander_timer == 0.0 and pet2.global_position.distance_to(lord2.global_position) <= Summoned.FOLLOW_GAP,
		"UNDERLING: with nobody to fight it keeps by its master - standing still within reach, not wandering")
	lord2.global_position = _at(main, Vector2(400.0, lane))
	await _step(2)
	_check(pet2.state == Entity.State.MOVE and pet2.velocity.x < 0.0, "UNDERLING: ...and walks after the master when it moves off")
	var close := await _until(func() -> bool: return pet2.velocity == Vector2.ZERO, 200)
	_check(close and pet2.global_position.distance_to(lord2.global_position) <= Summoned.FOLLOW_GAP + 1.0, "UNDERLING: ...until it is back within reach")
	pet2.ai_enabled = false

	# ---- 出手前被打断 / 读条里被打断: summon 段还没到, 这一招作废了就什么都不召
	lord2.start_attack(lord2.skills[0])
	await _step(3)
	lord2.take_hit(player, Hitbox.new(player, hurt))
	await _step(30)
	_check(lord2.underlings_of("t_slimeling").size() == 1 and lord2.state != Entity.State.ATTACK, "UNDERLING: a summon move broken before its segment's moment calls nothing")
	await _step(30)
	var slow := _spawn_monster(main, "t_summoner", Vector2(900.0, 560.0))
	slow.start_attack(slow.skills[3])
	await _step(10)
	_check(slow.is_casting(), "UNDERLING: setup - the slow call stands in its cast")
	slow.take_hit(player, Hitbox.new(player, hurt))
	await _step(80)
	_check(slow.underlings_of("t_slimeling").is_empty(), "UNDERLING: ...and so does a summon move whose cast is broken - nothing comes of the rest of the move")
	slow.queue_free()
	await _step(1)

	# ---- 真的出招(AI): 只会召的怪隔着老远就地召——第一帧就出手, 不用先走到人物跟前; 出的是技能就报技能名
	var names: Array = []
	battle.monster_skill.connect(func(m: Monster, s: MonsterDef.Skill) -> void: names.append([m, s.display_name]))
	var shout := _spawn_monster(main, "t_caller", Vector2(900.0, 480.0))
	var at := shout.global_position
	shout.ai_enabled = true
	var ai_called := await _until(func() -> bool: return shout.underlings_of("t_slimeling").size() == 1, 60)
	_check(ai_called and names == [[shout, "T Call From Afar"]] and shout.global_position.distance_to(at) < 0.5 and shout.state == Entity.State.ATTACK
		and shout.facing == -1 and shout.underlings_of("t_slimeling")[0].global_position.distance_to(at + Vector2(110.0, 50.0)) < 0.01,
		"UNDERLING: a monster that only summons calls from where it stands - the skill is announced, the move plays on the spot and the underling comes out behind it")
	shout.ai_enabled = false

	# ---- 够不够得着: 只有召小弟的招不打人, 站在哪儿都出得了(横向距离只看技能的 range); 有普攻 / 混着砍的照旧按打人的那一段看
	var far := _spawn_monster(main, "t_caller", Vector2(900.0, 560.0))
	player.global_position = _at(main, Vector2(200.0, 360.0))
	var far_call: AttackDef = far.skills[0]
	_check(far._depth_reaches(player) and far._move_reaches(far_call, player) and far._any_move_reaches(player) and far._pick_move(800.0, player) == 0,
		"UNDERLING: a move that only summons needs no reach - lined up and ready from any depth, 800 px off inside its range")
	far._skill_cooldowns = PackedFloat32Array([99.0])
	_check(far._pick_move(800.0, player) == Monster.NO_MOVE and far._depth_reaches(player),
		"UNDERLING: ...with the skill cooling nothing is picked, yet a pure summoner still counts as lined up - it waits instead of chasing the character's lane")
	var mix := _spawn_monster(main, "t_summoner", Vector2(700.0, 560.0))
	var cut_move: AttackDef = mix.skills[2]
	var cut: AttackDef = cut_move.segments[0]
	_check(not mix._depth_reaches(player) and not mix._move_reaches(cut_move, player) and not mix._move_reaches(cut, player) and mix._move_reaches(mix.skills[0], player)
		and Monster._blow_of(cut_move) == cut and Monster._blow_of(mix.skills[0]) == null and Monster._blow_of(mix.attack) == mix.attack,
		"UNDERLING: a monster that also strikes is still judged by its blows - 200 px off its lane it is not lined up and its cut does not reach, while its pure summon does; the first striking segment is the one asked")
	player.global_position = _at(main, Vector2(200.0, 560.0))
	_check(mix._depth_reaches(player) and not mix._move_reaches(cut_move, player) and not mix._move_reaches(cut, player),
		"UNDERLING: ...on its lane but 500 px off it is lined up, yet the cut is still short of the character - a striking segment is judged in both directions like any blow")
	player.global_position = _at(main, Vector2(560.0, 560.0))
	_check(mix._move_reaches(cut, player) and mix._move_reaches(cut_move, player) and mix._depth_reaches(player), "UNDERLING: ...and up close, on its lane, the same cut reaches")

	# ---- 按等级 / 难度加强: 跟主人(Room.scale_monster: 每级生命 +25% / 攻击 +15%, 再乘难度的倍率), 生命再乘招里写的倍率; 死了经验也乘难度的
	mix.level = 3
	mix._release(mix.skills[0])
	var grown: Underling = mix.underlings_of("t_slimeling")[0] if not mix.underlings_of("t_slimeling").is_empty() else null
	_check(grown != null and grown.level == 3 and grown.difficulty == null and grown.max_hp == 30 and grown.hp == 30 and grown.attack.damage == 5,
		"UNDERLING: an underling is strengthened like a spawned monster at its master's level - at level 3 x1.5 HP (halved by the segment: 30) and x1.3 damage (4 -> 5)")
	var hard := GameData.DifficultyDef.new()
	hard.hp = 1.5
	hard.damage = 1.2
	hard.exp = 2.0
	mix.difficulty = hard
	mix._release(mix.skills[0])
	var hard_pet: Underling = mix.underlings_of("t_slimeling")[1] if mix.underlings_of("t_slimeling").size() > 1 else null
	_check(hard_pet != null and hard_pet.difficulty == hard and hard_pet.max_hp == 45 and hard_pet.attack.damage == 6,
		"UNDERLING: ...and by the master's difficulty on top - x1.5 HP and x1.2 damage (45 HP, 6 a bite)")
	lv = player.level
	g0 = gains.size()
	grown.take_hit(player, Hitbox.new(player, _lethal_def()))
	hard_pet.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(1)
	var base_exp := CharacterDB.monster_exp(7, 3, lv)
	_check(grown.is_dead() and hard_pet.is_dead() and gains.slice(g0) == [base_exp, roundi(base_exp * 2.0)],
		"UNDERLING: ...and its exp follows - the table's 7 at level 3, doubled by the difficulty")
	await _clear_field(main)

	# ---- 站位: 站的位置按主人的朝向翻; 主人身后的位置站不下(出了地面 / 压着障碍)就换下一个; 都不行站在主人脚下
	var flipped := _spawn_monster(main, "t_summoner", Vector2(1000.0, lane))
	flipped.facing = -1
	flipped._release(flipped.skills[0])
	var behind: Underling = flipped.underlings_of("t_slimeling")[0] if not flipped.underlings_of("t_slimeling").is_empty() else null
	_check(behind != null and behind.facing == -1 and behind.global_position.distance_to(flipped.global_position + Vector2(110.0, 50.0)) < 0.01,
		"UNDERLING: the spots are laid out towards the master's facing - one facing left calls its underling on its right")
	var edge := _spawn_monster(main, "t_summoner", Vector2(130.0, lane))
	edge._release(edge.skills[0])
	var rim: Underling = edge.underlings_of("t_slimeling")[0] if not edge.underlings_of("t_slimeling").is_empty() else null
	_check(rim != null and rim.global_position.distance_to(edge.global_position + Vector2(110.0, 50.0)) < 0.01,
		"UNDERLING: a spot that would be off the ground is skipped - hard against the left rim the underling comes out in front instead of behind")
	var walled := _spawn_monster(main, "t_summoner", Vector2(700.0, 480.0))
	room.world.add_child(_block(main, Rect2(540.0, 500.0, 100.0, 70.0)))   # 压着它身后那一个位置(590, 530)
	await _step(1)
	walled._release(walled.skills[0])
	var walled_pet: Underling = walled.underlings_of("t_slimeling")[0] if not walled.underlings_of("t_slimeling").is_empty() else null
	_check(walled_pet != null and walled_pet.global_position.distance_to(walled.global_position + Vector2(110.0, 50.0)) < 0.01,
		"UNDERLING: a spot lying under an obstacle is skipped too - it comes out on the other side of the master")
	# 四个位置各压一块障碍, 另两个出了地面: 都站不下, 站在主人脚下
	var boxed := _spawn_monster(main, "t_summoner", Vector2(130.0, 460.0))
	for r: Rect2 in [Rect2(200.0, 480.0, 100.0, 70.0), Rect2(200.0, 370.0, 100.0, 70.0), Rect2(90.0, 530.0, 100.0, 62.0), Rect2(90.0, 337.0, 100.0, 43.0)]:
		room.world.add_child(_block(main, r))
	await _step(1)
	boxed._release(boxed.skills[0])
	var cornered: Underling = boxed.underlings_of("t_slimeling")[0] if not boxed.underlings_of("t_slimeling").is_empty() else null
	_check(cornered != null and cornered.global_position.distance_to(boxed.global_position) < 0.01,
		"UNDERLING: with every spot taken - off the ground or under an obstacle - the underling stands on the master's own spot (characters never block one another)")
	await _drop(main)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()

	# ---- 换房间 / 清房(两间房的地牢): 小弟不跟着主人换房间(怪本来就不换), 房间没了跟着没; 它算房间里的怪——原来的怪都死了它还活着, 门照样锁着;
	#      没写 stay 的主人死了就没了, 写了 stay 的主人死了还留着, 要打死它房间才算清
	main = await _spawn()
	await _game(main).enter_dungeon(_test_dungeon_def(), DungeonLayout.from_cells([Vector2i.ZERO, Vector2i.RIGHT], START, Vector2i.RIGHT))
	await _step(2)
	player = _player(main)
	battle = main.get_node("Battle")
	_use_underling_probes()
	player.hp_regen = 0.0
	died = []
	gains = []
	battle.entity_died.connect(func(e: Entity) -> void: died.append(e))
	player.exp_gained.connect(func(n: int) -> void: gains.append(n))
	var d := _dungeon(main)
	d.jump_to(Vector2i.RIGHT)
	await _step(2)
	_pacify(main)
	room = _room(main)
	var mover := _spawn_monster(main, "t_summoner", Vector2(700.0, lane))
	mover._release(mover.skills[1])
	var moved: Underling = mover.underlings_of("t_stayer")[0] if not mover.underlings_of("t_stayer").is_empty() else null
	var had_one := moved != null and not moved.is_gone()   # 换了房间原来那间就没了, 对象跟着没了: 这一刻先记下
	# 人物的召唤物是跟着人物换房间的(Summoned._follow_master): 站到它身后、场地换成新房间的
	player._release(SkillDB.attack(SkillDB.skill("phantom_double"), 1))
	var follower: Summon = player.summons_of("phantom_double")[0] if not player.summons_of("phantom_double").is_empty() else null
	d.jump_to(START)
	await _step(3)
	_check(had_one and d.cell == START and not is_instance_valid(moved) and not is_instance_valid(mover) and battle.entities.size() == 2,
		"UNDERLING: an underling does not follow its master into another room - monsters never change rooms, and it goes when its room does (the start room holds the character and nothing else)")
	_check(follower != null and is_instance_valid(follower) and follower.get_parent() == player.get_parent() and follower.arena == player.arena
		and follower.global_position.distance_to(player.global_position + Vector2(-float(player.facing) * Summoned.STAND_BACK.x, Summoned.STAND_BACK.y)) < 0.01,
		"UNDERLING: ...while the character's own summon does follow the character across - moved into the new room behind it, on the new room's field")
	if follower != null and is_instance_valid(follower):
		follower.queue_free()
	await _step(1)
	d.jump_to(Vector2i.RIGHT)
	await _step(2)
	_pacify(main)
	room = _room(main)
	_kill_all(main)   # 原来的怪(Boss 和跟班)都死在这一帧里; 赶在房间数怪之前把会召的两只摆进去
	var lord_a := _spawn_monster(main, "t_summoner", Vector2(500.0, lane))
	var lord_b := _spawn_monster(main, "t_summoner", Vector2(800.0, lane))
	room.monsters.append(lord_a)
	room.pack_of.append(-1)
	room.monsters.append(lord_b)
	room.pack_of.append(-1)
	lord_a._release(lord_a.skills[0])
	lord_b._release(lord_b.skills[1])
	var a_pet: Underling = lord_a.underlings_of("t_slimeling")[0] if not lord_a.underlings_of("t_slimeling").is_empty() else null
	var b_pet: Underling = lord_b.underlings_of("t_stayer")[0] if not lord_b.underlings_of("t_stayer").is_empty() else null
	await _step(3)
	_check(a_pet != null and b_pet != null and not d.cleared.has(d.cell) and d.room.arena.doors_locked and d.room.live_monster_count() == 4
		and _hud_label(main, "monsters").begins_with("Monsters  4"),
		"UNDERLING: with the room's own monsters all dead the doors stay locked while the summoned ones live - the count says 4")
	lord_a.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	_check(lord_a.is_dead() and a_pet.is_gone() and d.room.live_monster_count() == 2 and d.room.arena.doors_locked and not d.cleared.has(d.cell),
		"UNDERLING: the lord that did not say stay takes its underling with it - two are left and the doors stay shut")
	lord_b.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(2)
	_check(lord_b.is_dead() and not b_pet.is_gone() and not b_pet.is_dead() and d.room.live_monster_count() == 1 and d.room.arena.doors_locked and not d.cleared.has(d.cell),
		"UNDERLING: the lord that said stay leaves its underling behind - one is left, so the room is still not cleared")
	b_pet.take_hit(player, Hitbox.new(player, _lethal_def()))
	await _step(3)
	_check(d.cleared.has(d.cell) and not d.room.arena.doors_locked and d.room.live_monster_count() == 0,
		"UNDERLING: only when that one dies too does the room clear and the doors open")
	await _drop(main)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty() and not MonsterDB.has("t_slimeling"), "UNDERLING: the real monster table is back")

## 一块障碍(截图 / 规则测试里量站位用的): position 是左上角, size 是占地
func _block(main: Node2D, r: Rect2) -> Obstacle:
	var ob := Obstacle.new()
	ob.position = _at(main, r.position)
	ob.size = r.size
	return ob

# ---------------------------------------------------------------- 小弟: 界面
## 小弟在界面上的样子(任务 72): 头顶的信息和普通怪一样(平时不显示, 被打中 / 鼠标停在身上才显示, 写着等级和名字), 精英 / Boss 的大血条不跟它,
## 右上角状态面板的怪物数数它, 到时间消失的那一刻头顶的信息跟着收
func _test_underling_ui() -> void:
	var main := await _spawn_main()
	var player := _player(main)
	var hud: CanvasLayer = main.get_node("HUD")
	_use_underling_probes()
	_check(MonsterDB.errors.is_empty(), "UNDERLING UI: the probe monsters load clean  %s" % str(MonsterDB.errors))
	_pacify(main)
	player.max_hp = 5000
	player.hp = 5000
	var lane := 416.0
	player.global_position = _at(main, Vector2(300.0, lane))
	await _mouse_move(Vector2(640.0, 650.0))
	var lord := _spawn_monster(main, "t_summoner", Vector2(700.0, lane))
	_room(main).monsters.append(lord)   # 当它是这个房间刷出来的(手摆的不登记, 面板就只数得到小弟那 1 只)
	_room(main).pack_of.append(-1)
	lord._release(lord.skills[0])
	var u: Underling = lord.underlings_of("t_slimeling")[0] if not lord.underlings_of("t_slimeling").is_empty() else null
	if u != null:
		u.ai_enabled = false   # 下面鼠标要停在它身上: 它别走开
	await _step(3)
	_check(u != null and u.tag != null and u.tag.get_parent() == u and not u.tag.visible and not hud.big_bar().visible
		and _hud_label(main, "monsters").begins_with("Monsters  2"),
		"UNDERLING UI: an underling carries a tag like any monster, hidden until wanted; no big bar follows it and the status panel counts it")
	# 鼠标停在它身上: 显示等级和名字
	var head: Vector2 = get_viewport().get_canvas_transform() * (u.global_position + Vector2(0.0, -20.0)) if u != null else Vector2.ZERO
	await _mouse_move(head)
	_check(u != null and u.tag.visible and u.tag.text() == "Lv.1  T Slimeling",
		"UNDERLING UI: hovering it shows its tag - level and name  [%s]" % (u.tag.text() if u != null else ""))
	await _mouse_move(Vector2(640.0, 650.0))
	await _step(2)
	_check(u != null and not u.tag.visible, "UNDERLING UI: ...and off again once the mouse leaves")
	# 被打中: 显示一阵子; 大血条还是不跟它(它是普通怪, 不是精英 / Boss)
	u.take_hit(player, Hitbox.new(player, AttackDef.make({"damage": 1, "hitstop": 0.0, "stun": 0.0, "knockback": 0.0})))
	await _step(2)
	_check(u.tag.visible and u.tag.text() == "Lv.1  T Slimeling" and not hud.big_bar().visible,
		"UNDERLING UI: struck, it shows its tag for a while - and the big bar still does not follow an ordinary underling")
	# 到时间消失: 头顶的信息跟着收(淡出的时候不挂着一个空条)
	u.life = 0.05
	await _step(5)
	_check(u.is_gone() and not u.tag.visible and not hud.big_bar().visible, "UNDERLING UI: the moment it starts fading away its tag goes too")
	await _drop(main)
	MonsterDB._reset()
	MonsterDB.ensure_loaded()
	_check(MonsterDB.errors.is_empty(), "UNDERLING UI: the real monster table is back")
