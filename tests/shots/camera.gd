extends "res://tests/capture_base.gd"
## 截图的一组: camera。只拍这一组: 命令后面加 -- --part=camera
## 共用的辅助函数在 tests/capture_base.gd(这个文件继承它)。新加一组: 新开一个文件、写 _capture_xxx(), 入口的 PARTS 里加一行

## 73 ~ 73k. 榆渡城的九个街区都换上生成的图(任务 57 的试验; 只拍这一段: 命令后面加 -- --part=town)。
## 73 ~ 73i 是九个街区各一张: 拿立绘顶替人物(高 288, 画面高度的 40%)站在街心, 三块面板和说明面板都收起来(真正玩的时候的样子)——
## 73 集市广场(背景 + 老榆树 / 摊位 / 告示板 / 路灯 / 静晶喷泉)、73b 西巷(民房 + 铁匠铺门口的家什 + 翠门)、73c 东门(城墙和城门楼 + 渊门)、
## 73d 北区(雷云 + 雷门)、73e 南街(一排小店 + 两个摊位)、73f 霜门坊(雪后 + 霜门 + 锅炉 / 稳压管 / 皮货 / 火盆)、73g 天门坊(系留气囊 + 天门)、
## 73h 烬门坊(烬门 + 隔热陶罐 / 炭堆)、73i 荒门坊(日蚀 + 荒门 + 枯树 / 沙袋);
## 73j 是开发时的集市广场(三块面板和说明面板都开着, 人物站在开局的落点上), 73k 是中文的霜门坊(晶门的门牌、守卫的名字)。
## 76 ~ 76e. 镜头的死区(任务 61; 只拍这一段: 命令后面加 -- --part=camera; 3 x 2 的大房间, 三块面板和说明面板都收起来)。
## 地牢里比一屏大的房间镜头跟着人走, 但人物在镜头中心周围的死区(dungeon.tscn 的 dead_zone: 横向 ±240、竖向上 40 下 216)里走动时镜头不动:
## 76 是人物站在房间正中、镜头对着他(开着调试绘制: 洋红色的框 = 死区——人物的脚底在框里走, 画面不挪)、
## 76b 是人物往右下走了 200 / 150: 还在框里, 画面和 76 一模一样, 只有人物挪了、
## 76c 是接着往右走出了框: 镜头跟过来, 人物骑在框的右边上; 76d 是关掉调试绘制的同一个画面(真正玩的时候的样子: 人物在屏幕 x = 880)、
## 76e 是人物往下走出了框的下沿: 镜头往下跟, 脚底落在屏幕 y = 576(上沿只有 40: 再高人物的头就出屏幕了)
## 77 ~ 77g 是地城小地图(任务 62; 只拍这一段: 命令后面加 -- --part=minimap; 用的都是 thunder_ruins, 9 个房间): 一个房间一个一样大的方块, 按格子紧挨着排,
## 相通的房间边对着边(连线横平竖直, 不出斜线), Boss 房红、精英房橙、奇遇房紫, 走过的白、相通但没去过的暗、没发现的不画, 当前房间描金边, 方块里不写字——
## 77 是刚进地牢(地图上只有起点房、走得通的几间和 Boss 房)、77b 是走了一半、77c 是全都走过、77d 是近看 77c 的小地图(放大 3 倍)、
## 77e 是人物站在 Boss 房里(红底金边, 近看)、77f 是 25 个房间的 ancient_ruins 全都走过(方块缩小才装得下, 近看)、77g 是真正玩的时候的样子(没有说明面板; 走了一半)
func _capture_camera() -> void:
	Game.dev_mode = false
	var main: Node2D = await _spawn()
	var game := _game(main)
	var battle: BattleSpace = main.get_node("Battle")
	var hud: CanvasLayer = main.get_node("HUD")
	hud.set_panels_hidden(true)
	Input.warp_mouse(_to_window(Vector2(640.0, 640.0)))   # 底下哪个格子也没停着(同 63: 别停在快捷栏的格子上)
	# 3 x 2 的起点房 + 右边 1 x 2 的房间 + 下面 2 x 1 的房间(和测试的 _wide_layout 一样: 门按锚格算, 下面那间的右门是手工加的); 起点房不刷怪
	var layout := DungeonLayout.from_rooms([
		RoomDef.new(Vector2i(0, 0), Vector2i(3, 2), RoomDef.Kind.NORMAL, Vector2i(2, 1)),
		RoomDef.new(Vector2i(3, 1), Vector2i(1, 2), RoomDef.Kind.NORMAL),
		RoomDef.new(Vector2i(1, 2), Vector2i(2, 1), RoomDef.Kind.NORMAL, Vector2i(1, 0)),
	], Vector2i(0, 0), Vector2i(3, 1))
	layout.add_door(Vector2i(1, 2), DungeonLayout.Dir.RIGHT, Vector2i(3, 1), 2.0 + 464.0 / 720.0)
	var def := GameData.DungeonDef.new("capture_dz", "Camera", 1, 3, Vector2i(5, 5))
	var d := await _enter_dungeon(main, def, layout)
	var player := game.player
	await _step(170)   # 等地牢名的横幅淡掉
	_move_to(d, d.room.center)
	player.velocity = Vector2.ZERO
	player.facing = 1
	await _step(4)
	await _shot("76_dead_zone_centre")
	# 往右下走 200 / 150: 还在死区里, 镜头不动(帧数 = 距离 / 每帧走的路)
	var px: float = player.move_speed / 60.0
	await _walk_held("move_right", int(round(200.0 / px)))
	await _walk_held("move_down", int(round(150.0 / px)))
	player.facing = 1
	await _step(2)
	await _shot("76b_dead_zone_inside")
	# 接着往右走出死区: 镜头跟过来, 人物在框的右边上
	await _walk_held("move_right", int(round(200.0 / px)))
	await _step(2)
	await _shot("76c_dead_zone_follow")
	battle.debug_draw = false
	await _step(2)
	await _shot("76d_dead_zone_follow_clean")
	battle.debug_draw = true
	# 往下走出死区: 镜头往下跟, 人物的脚底在框的下沿上
	await _walk_held("move_down", int(round(300.0 / px)))
	await _step(2)
	await _shot("76e_dead_zone_down")
	await _drop(main)
	Game.dev_mode = true

## 按住 action 走 frames 帧, 松开再走一帧(76 那一组量着走多远用的)
func _walk_held(action: String, frames: int) -> void:
	Input.action_press(action)
	await _step(frames)
	Input.action_release(action)
	await _step(1)
