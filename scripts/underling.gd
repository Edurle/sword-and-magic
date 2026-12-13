class_name Underling
extends Summoned
## 小弟(任务 72): 怪物的招里 kind 是 summon 的那一段(见 MonsterDB / Monster._release)召出来的怪, 站在怪物这边(队伍 = 怪)——
## DNF 里怪物召出来的小怪(召唤者唤出的僵尸 / 手下那种)。
##
##   - 怪物表里写了 underling 的那一种, 画面 / 攻击 / 生命 / 经验 / 掉落都用它自己那一行的(场景的根节点带这个脚本, 见 Monster.apply_def);
##     等级 / 难度跟主人, 生命和攻击按房间的规矩加强(同刷出来的怪, 见 Room.scale_monster), 头顶挂信息, 被打死了按自己那一行给经验和掉落——
##     不抄主人的(和 DNF 一样: 召唤出来的怪走自己的掉落规则, 不套用召唤者的)。多半写成不给经验 / 掉落: 会被反复召出来的东西不该是刷经验的地方
##   - 队伍 = 怪: 追人物和人物的召唤物里离自己最近的一个, 别的怪的招从它身上穿过去; 没有要打的就守在主人身边(见 Summoned)
##   - 算主人所在的房间里的怪(Room.monsters): 门要等它也没了才开。怪不换房间, 它也不换(房间没了跟着没; 房间重新生成的时候主人重新召)
##   - 存在招里写的 time 秒, 不写 = 没有期限。主人死了默认跟着消失(不算被打死, 什么都不留), 招里写了 "stay": true 的留下来、
##     像刷出来的怪一样游走(见 _leaves_with_master / _idle_about); 到时间了一样消失
##   - 同一个主人同时最多带 max 只这一种小弟, 满了那一招就什么都不召(死了一只才补, 见 Monster._release)
##   - 小弟自己也会召小弟(它的招里也可以有 summon 段, DNF 里也有被召唤的怪物再召唤别的怪物): 它没了——死了 / 到时间 / 跟着主人走——
##     它召的、招里没写 stay 的当场跟着走, 一层一层一起没(见 expire)

## 召出来站在主人周围的哪儿(相对主人的脚底, 像素: x 向前为正、按主人的朝向翻, y 向屏幕下方为正——所以前两个是主人身后那一排, 靠后墙的两个次之):
## 从主人现在带着几只小弟(不分哪一种)的那个位置起挨个试, 头一个站得下的(脚底的占地在地面上、不压障碍)就是它——
## 先后召出来的从不同的位置起试, 不会都挤在同一个点上; 都站不下就站在主人脚下(实体之间不卡位)
const SPOTS := [Vector2(-110.0, 50.0), Vector2(110.0, 50.0), Vector2(-110.0, -60.0), Vector2(110.0, -60.0), Vector2(0.0, 100.0), Vector2(0.0, -110.0)]

## 是哪一种小弟(怪物表里的 id): 同一个主人同时最多带几只按它 + 招里的 max 算(Monster.underlings_of)
var kind := ""
## 主人死了留不留(招里的 stay): false = 跟着主人消失(不写), true = 留着
var stay := false

## 召一个。world = 主人所在的 World(房间的), arena = 那个房间的场地, master = 召它的怪, seg = 它那一招的 summon 段。
## 怪物表里没有这种怪 / 场景不对时 MonsterDB.spawn 已经报过警告, 这里返回 null
static func call_(world: Node, arena: Arena, master: Monster, seg: AttackDef) -> Underling:
	var u := MonsterDB.spawn(seg.monster) as Underling
	if u == null:
		return null
	u.master = master
	u.kind = seg.monster
	u.life = seg.summon_time if seg.summon_time > 0.0 else INF
	u.stay = seg.summon_stay
	u.arena = arena
	# 等级 / 难度跟主人: 生命和攻击按房间的规矩加强(同刷出来的怪, 见 Room.scale_monster), 生命再乘招里写的倍率
	u.level = master.level
	Room.scale_monster(u, master.level, master.difficulty)
	u.max_hp = maxi(1, roundi(float(u.max_hp) * seg.summon_hp))
	world.add_child(u)
	u.global_position = u._spot_near(master)
	u.facing = master.facing
	var room := world.get_parent() as Room
	if room != null:
		room.take_underling(u)
	return u

## 主人死了走不走: 招里写了 stay 的留下来, 没写的跟着主人消失
func _leaves_with_master() -> bool:
	return not stay

## 到时间了 / 跟着主人走了: 它自己召的、招里没写 stay 的小弟先跟着走(当场, 数房间还剩几只就是对的), 再淡出。
## 它被打死 / 自己的主人死了走的是 Monster.die(里头已经有 _dismiss_underlings); 这一条管的是不走 die 的那几种没了
func expire() -> void:
	_dismiss_underlings()
	super()

## 没有要打的: 主人还在就守在它身边(Summoned); 主人没了、它留下来的, 和刷出来的怪一样随机游走(Monster._wander)
func _idle_about(delta: float) -> void:
	if _lost_master():
		_wander(delta)
	else:
		super(delta)

## 站的位置: SPOTS 里从第 n 个起挨个试(n = 主人现在带着几只小弟, 不分哪一种), 头一个站得下的(脚底的占地在地面上、不压障碍);
## 都不行(主人被挤在场地的角上 / 障碍中间)就站在主人脚下
func _spot_near(master: Monster) -> Vector2:
	var ground := arena.ground_rect() if arena != null else Rect2()
	var start := master.living_underlings().size()
	for i in SPOTS.size():
		var off: Vector2 = SPOTS[(start + i) % SPOTS.size()]
		var at := master.global_position + Vector2(float(master.facing) * off.x, off.y)
		var feet := footprint_at(at)
		if (arena != null and not ground.encloses(feet)) or (master.battle != null and master.battle.first_obstacle(feet) != null):
			continue
		return at
	return master.global_position
