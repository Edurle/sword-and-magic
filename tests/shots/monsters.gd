extends "res://tests/capture_base.gd"
## 截图的一组: monsters。只拍这一组: 命令后面加 -- --part=monsters
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 希尔瓦娜八个地牢各自的三种普通怪(79b ~ 79i 的图鉴, 从小到大)和那几张 / Boss 房那几张的文件名
const SYLVANA_KINDS := [["forest_trail", "spore_moth", "sporeling", "snare_vine"], ["bloomway", "pollen_wisp", "petal_assassin", "bloom_maw"],
	["elder_canopy", "orchid_drake", "wind_hawk", "canopy_ape"], ["thunder_ruins", "blast_beetle", "web_weaver", "scythe_mantis"],
	["crystal_roots", "crystal_mite", "crystal_scorpion", "root_lurker"], ["still_lake", "marsh_toad", "lily_snake", "lake_wraith"],
	["root_labyrinth", "glow_beetle", "myconid", "root_guard"], ["poison_marsh", "mud_eel", "mud_sludge", "marsh_croc"]]

const KIND_SHOTS := ["79b_greenhouse_kinds", "79c_bloomway_kinds", "79d_canopy_kinds", "79e_hive_kinds", "79f_crystal_kinds", "79g_lake_kinds", "79h_labyrinth_kinds", "79i_marsh_kinds"]

const BOSS_SHOTS := ["79j_greenhouse_boss", "79k_bloomway_boss", "79l_canopy_boss", "79m_hive_boss", "79n_crystal_boss", "79o_lake_boss", "79p_labyrinth_boss", "79q_marsh_boss"]

## 图鉴那一行: 怪站在地面的最前排(最高的 380 也不出屏幕上沿, 头顶的名字还放得下)
const LINEUP_Y := 584.0

## 79 ~ 79s. 希尔瓦娜的怪物(任务 65: 生成的 32 张图, 怪物表的 picture——一张图当画面, 站 / 走 / 出招 / 受击 / 倒地 / 起身 / 死亡都是程序动的)。
## 只重拍这一组的时候在命令后面加 -- --part=monsters(这一组用的是真的刷怪表, 别的老镜头都换回了史莱姆 / 食人魔, 见 _classic_rosters)。每张说的是什么见入口 tests/capture.gd 的文件头
func _capture_monsters() -> void:
	_real_spawns()
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	# 79. 孢子温室的第一个普通房间: 游戏自己刷出来的
	var trail := WorldDB.dungeon("forest_trail")
	var main: Node2D = await _spawn()
	var d := await _enter_dungeon(main, trail, _layout(trail))
	main.get_node("HUD").hide_banner()
	d.jump_to(_monster_room(d))
	_pacify(main)   # 一进房就关 AI: 怪站在刷出来的那一刻的位置上(推过帧它们就各走各的了)
	await _step(6)
	_hold_still(main)
	for m in d.room.monsters:
		m.tag.poke()   # 普通怪的名字平时不显示(打了才出来几秒): 这里都叫出来
	await _step(1)
	await _shot("79_greenhouse_room")
	await _drop(main)

	# 79b ~ 79i. 八个地牢各一张图鉴: 三种普通怪从左往右站成一排(朝右 = 图本来的朝向), 人物站在最右边。
	# 用地牢自己的配置、只留一间起点房(不刷怪), 有生成背景的那两个地牢就用自己的背景; 怪是手摆的
	var hud: CanvasLayer
	var player: Player
	for i in SYLVANA_KINDS.size():
		var row: Array = SYLVANA_KINDS[i]
		main = await _spawn()
		var def := WorldDB.dungeon(row[0])
		d = await _enter_dungeon(main, def, DungeonLayout.from_cells([Vector2i.ZERO], Vector2i.ZERO, Vector2i.ZERO))
		hud = main.get_node("HUD")
		hud.hide_banner()
		hud.set_panels_hidden(true)
		Game.dev_mode = false
		main.get_node("Battle").debug_draw = false
		var x := 150.0
		for j in range(1, row.size()):
			var m := _spawn_monster_at(main, row[j], Vector2.ZERO)
			var w := (m.anim as PictureAnim).rest_bounds().size.x
			m.position = d.to_global(Vector2(x + w * 0.5, LINEUP_Y))
			m.facing = 1
			m.tag.poke()
			x += w + 60.0
		player = _game(main).player
		player.global_position = d.to_global(Vector2(1110.0, LINEUP_Y))
		player.facing = -1
		player.velocity = Vector2.ZERO
		await _step(6)
		_hold_still(main)
		for m in d.room.monsters:
			m.tag.poke()
		await _step(1)
		await _shot(KIND_SHOTS[i])
		await _drop(main)
	Game.dev_mode = true

	# 79j ~ 79q. 八个地牢的 Boss 房: 各自的头目和跟班(游戏自己刷出来的, 一进房就关 AI——都站在刷出来的地方)。3 x 2 的房间一屏看不全, 镜头缩到一半、对着头目(同 15b)
	for i in SYLVANA_KINDS.size():
		var def := WorldDB.dungeon(SYLVANA_KINDS[i][0])
		main = await _spawn()
		d = await _enter_dungeon(main, def, _layout(def))
		hud = main.get_node("HUD")
		hud.hide_banner()
		hud.set_panels_hidden(true)
		Game.dev_mode = false
		main.get_node("Battle").debug_draw = false
		d.jump_to(d.layout.boss_cell)
		_pacify(main)   # 一进房就关 AI: 怪站定在刷出来的地方(头目见人就出手、跟班会乱走, 那是随机的——两遍拍出来就不一样了)
		await _step(6)
		var boss: Monster = null
		for m in d.room.monsters:
			if is_instance_valid(m) and m.rank == Monster.Rank.BOSS:
				boss = m
		d.camera.zoom = Vector2(0.5, 0.5)
		# 镜头对着头目(它站在房间的哪儿都看得全); 人物挪到头目的右下方, 不挡着它; 进 Boss 房的横幅再收一次(跳过来的时候又出来了)
		_move_to(d, boss.global_position if boss != null else d.room.center)
		_game(main).player.global_position += Vector2(340.0, 130.0)
		hud.hide_banner()
		await _step(4)
		_hold_still(main)
		for m in d.room.monsters:
			m.tag.poke()
		await _step(1)
		await _shot(BOSS_SHOTS[i])
		await _drop(main)
	Game.dev_mode = true

	# 79r. 姿势和调试绘制(单房间, 三块面板和说明面板都收起来——不然挡着怪; 调试绘制开着): 悬空的毒粉蝶 / 出招往前扑的孢子小妖 /
	# 先往后甩、再往前抽的捕人藤 / 被打倒躺在地上的花灵刺客。
	# 调试绘制: 白色的圆 = 受击圆(圆心 = 脚底), 描出来的框 = 包围盒——毒粉蝶的受击框悬在半空, 受击圆和影子还在脚底
	main = await _spawn_single()
	main.get_node("HUD").set_panels_hidden(true)
	Game.dev_mode = false
	player = _game(main).player
	player.global_position = Vector2(1180.0, LINEUP_Y)   # 人物站到最右边, 不挡着怪
	player.facing = -1
	var moth: Monster = _spawn_monster_at(main, "spore_moth", Vector2(120.0, LINEUP_Y))
	var sporeling: Monster = _spawn_monster_at(main, "sporeling", Vector2(370.0, LINEUP_Y))
	var vine: Monster = _spawn_monster_at(main, "snare_vine", Vector2(620.0, LINEUP_Y))
	var assassin: Monster = _spawn_monster_at(main, "petal_assassin", Vector2(1000.0, LINEUP_Y))
	var four: Array = [moth, sporeling, vine, assassin]
	for m: Monster in four:
		m.facing = 1
	assassin._pending_down = 2.0                # 当场被打倒(倒地 2 秒): 先让它躺完(倒地的动作 0.5 秒)
	assassin._enter_down(false)
	await _step(34)
	sporeling.start_attack(sporeling.attack)   # 往前一扑(ground: 向前 + 前倾, 中间最猛)
	vine.start_attack(vine.attack)              # plant: 起手先往后甩
	await _step(9)
	for m: Monster in four:
		m.tag.poke()
	await _step(1)
	await _shot("79r_poses_debug")
	await _drop(main)   # 不散场的话这四只的名字牌(画在界面层上)会留到下一张里
	Game.dev_mode = true

	# 79s. 中文的图鉴
	I18n.set_locale("zh_CN")
	main = await _spawn()
	var first: Array = SYLVANA_KINDS[0]
	d = await _enter_dungeon(main, WorldDB.dungeon(first[0]), DungeonLayout.from_cells([Vector2i.ZERO], Vector2i.ZERO, Vector2i.ZERO))
	hud = main.get_node("HUD")
	hud.hide_banner()
	hud.set_panels_hidden(true)
	Game.dev_mode = false
	main.get_node("Battle").debug_draw = false
	var x := 150.0
	for j in range(1, first.size()):
		var m := _spawn_monster_at(main, first[j], Vector2.ZERO)
		var w := (m.anim as PictureAnim).rest_bounds().size.x
		m.position = d.to_global(Vector2(x + w * 0.5, LINEUP_Y))
		m.facing = 1
		m.tag.poke()
		x += w + 60.0
	player = _game(main).player
	player.global_position = d.to_global(Vector2(1110.0, LINEUP_Y))
	player.facing = -1
	await _step(6)
	_hold_still(main)
	for m in d.room.monsters:
		m.tag.poke()
	await _step(1)
	await _shot("79s_kinds_zh")
	await _drop(main)
	I18n.set_locale("en")
	Game.dev_mode = true
