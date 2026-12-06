class_name Portal
extends Node2D
## 门: 立在场地后墙脚下的拱门, 玩家走进门洞就打开世界地图, 选中这扇门通向的区域(由 Game 处理)。
## 城镇里每个区域一扇, 门牌上写着区域的名字。
##
## 节点原点 = 门洞脚线(门洞底边落在地面上的那条线)的中点, 往上挪 SORT_LIFT 像素。
## Y 排序按节点的 y 算: 把节点往上挪, 玩家站进门洞时(脚底比脚线还靠上)仍然画在门的前面, 不会被门洞盖住。
## 画面(任务 44): 配了 visual(区域自己的 portal, 不然城镇的; Art.parse 整理过的)就不再程序画拱门, 画面的底边中点立在门洞的脚线上;
## 门牌照旧画在上面(写着通向哪个区域)。没配 = 程序画的拱门

## 门洞里的光的颜色
const COLOR := Color(0.35, 0.85, 0.75)
const FRAME_COLOR := Color("8b93a8")
const DARK := Color("0b0d13")

## 门洞的宽 / 高(像素)
const WIDTH := 96.0
const HEIGHT := 118.0
## 节点往上挪多少参与 Y 排序
const SORT_LIFT := 24.0
## 触发区(相对节点原点): 门洞脚下的一条窄带, 脚底的占地区域碰到它就算走进了门
const TRIGGER := Rect2(-36.0, SORT_LIFT - 18.0, 72.0, 24.0)
## 从这个门过来时, 玩家站在门前面多远(在触发区外面, 不会一落地就弹回去)
const ARRIVE_INSET := 64.0
## 门牌的大小
const SIGN_SIZE := Vector2(224.0, 40.0)

## 通向哪个区域(区域的 id)
var target_id := ""
## 画面(Art.parse 整理过的 visual); 空 = 程序画的拱门
var visual: Dictionary = {}

## 上一帧玩家的脚底是否已经在触发区里: 要先离开再进来才会再次触发
var _player_inside := false

func setup(p: GameData.PortalDef) -> void:
	target_id = p.target_id

## 换上画面(城镇的 portal / 区域的 portal): 要在进场景树之前调
func set_visual(spec: Dictionary) -> void:
	visual = spec

func _ready() -> void:
	if not visual.is_empty():
		var art := ArtNode.one(visual)
		art.position = Vector2(0.0, SORT_LIFT)
		add_child(art)

## 门牌上的两行字(按当前语言): 区域的名字, 和它的等级范围 / 地牢数。画的时候现拼, 换了语言门牌就跟着换
func sign_text() -> PackedStringArray:
	var area := WorldDB.area(target_id)
	if area == null:
		return PackedStringArray(["", ""])
	return PackedStringArray([I18n.t(area.display_name), area.describe()])

## 把门摆在横向 x 处, 门洞的脚线落在纵深 base_y 上(场地局部坐标)
func stand_at(x: float, base_y: float) -> void:
	position = Vector2(x, base_y - SORT_LIFT)

## 门洞脚线的纵深(世界坐标)
func base_y() -> float:
	return global_position.y + SORT_LIFT

## 触发区(世界坐标)
func trigger_rect() -> Rect2:
	return Rect2(global_position + TRIGGER.position, TRIGGER.size)

## 从这个门过来时玩家站的位置(世界坐标): 门洞正前方
func arrival() -> Vector2:
	return Vector2(global_position.x, base_y() + ARRIVE_INSET)

## 玩家这一帧是否走进了门: 脚底的占地区域进入触发区(上一帧还不在里面)。每个物理帧调用一次。
func player_entering(player: Entity) -> bool:
	var inside := trigger_rect().intersects(player.footprint_at(player.global_position))
	var entered := inside and not _player_inside
	_player_inside = inside
	return entered

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	# 门洞的脚线在节点原点下面 SORT_LIFT 处
	var base := Vector2(0.0, SORT_LIFT)
	if not visual.is_empty():
		_sign(base.y - HEIGHT)
		return
	var hw := WIDTH * 0.5
	# 门槛
	draw_rect(Rect2(-hw - 14.0, base.y - 3.0, WIDTH + 28.0, 7.0), Color(1, 1, 1, 0.14))
	# 门框 + 门洞
	_arch(base, WIDTH + 28.0, HEIGHT + 14.0, FRAME_COLOR)
	_arch(base, WIDTH, HEIGHT, DARK)
	# 门洞里的光: 随时间轻轻呼吸
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.002)
	_arch(base + Vector2(0.0, -4.0), WIDTH - 14.0, HEIGHT - 10.0, Color(COLOR, 0.20 + 0.10 * pulse))
	_arch(base + Vector2(0.0, -2.0), WIDTH * 0.55, HEIGHT * 0.5, Color(COLOR, 0.18 + 0.10 * pulse))
	# 指向门里的箭头
	var tip := base + Vector2(0.0, -HEIGHT * 0.42)
	draw_polyline(PackedVector2Array([tip + Vector2(-11.0, 9.0), tip, tip + Vector2(11.0, 9.0)]), Color(1, 1, 1, 0.75), 3.0)
	_sign(base.y - HEIGHT)

## 圆顶拱门: foot = 底边中心(局部坐标), width = 宽, height = 从底边往上多高
func _arch(foot: Vector2, width: float, height: float, color: Color) -> void:
	var hw := width * 0.5
	draw_rect(Rect2(foot.x - hw, foot.y - height + hw, width, height - hw), color)
	draw_circle(Vector2(foot.x, foot.y - height + hw), hw, color)

## 门牌: 拱门顶上的一块牌子, 上一行是名字, 下一行是简短说明
func _sign(top_y: float) -> void:
	var r := Rect2(Vector2(-SIGN_SIZE.x * 0.5, top_y - SIGN_SIZE.y - 6.0), SIGN_SIZE)
	var font := ThemeDB.fallback_font
	draw_rect(r, Color(0.07, 0.08, 0.12, 0.92))
	draw_rect(r, Color(COLOR, 0.9), false, 2.0)
	var text := sign_text()
	draw_string(font, r.position + Vector2(0.0, 18.0), text[0], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 17, Color("f2ead6"))
	draw_string(font, r.position + Vector2(0.0, 33.0), text[1], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, Color("b9c2d4"))
