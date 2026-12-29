class_name ItemDef
extends RefCounted
## 一个道具的定义(只读), 来自配置 data/items.json(格式见 ItemDB)。
## 只放数据; 放进物品栏、穿戴的规则在 Inventory 里。

enum Type { EQUIPMENT, CONSUMABLE, MATERIAL }

var id := ""
var display_name := ""
var type := Type.MATERIAL
## 装备的部位(ItemDB.slots() 里的 id); 不是装备时为空
var slot := ""
## 稀有度(ItemDB.rarities() 里的 id)
var rarity := ""
## 装备等级: 怪物掉的随机装备按它和怪物的等级配(见 DropDB); 不是装备时为 0
var level := 0
## 怪物会不会掉: false 的(比如称号)不进随机装备的池(见 DropDB.gear_pool)
var monster_drop := true
## 职业契合只限制战技。基础属性仍按普通装备计算，技能与职业的交叉校验见 GearArts。
var attune := ""
var technique: Dictionary = {}
## 通用项链的连招奖励，只在装备生效时由 Necklace 使用。
var necklace: Dictionary = {}
## 图标的资源路径。没写图标、写了掉落图(drop)的 = 从掉落图上裁一块(Art.icon_key: 路径 + # + 裁哪儿), 见 ItemDB
var icon := ""
## 掉落图(任务 44): 掉在地上 / 扔在地上的时候摆的那张图, 按原尺寸、底边对着脚底; 空 = 地上摆的还是图标
var drop := ""
## 掉落图摆在地上多大(配置里 drop 的 scale, 写法见 ItemDB 的文件头; 没写 1 = 按文件的尺寸)
var drop_scale := Vector2.ONE
## 掉落图上拿哪一块当图标([x, y, 宽, 高], 像素); 没 size 的 = 整张缩成图标。只在"没写图标、写了掉落图"的时候用
var icon_crop := Rect2()
## 用它的时候放的音效(任务 44; AudioDB.parse_sound 整理过的); 空 = audio.json 里 potion 那一段
var sound: Dictionary = {}
## 穿在人物身上时在他的 Spine 骨架上换的图 / 皮肤(任务 53, 配置里的 spine; 写法见 ItemDB 的文件头): {"slot", "attachment"} / {"skin"}。
## 空 = 什么都不换; 人物是精灵图时用不上(见 Player._sync_spine_look)
var spine: Dictionary = {}
## 装备的属性加成: 键见 ItemDB.STAT_INFO
var stats: Dictionary = {}
## 装备带的护盾(任务 81, 配置里装备的 shield; 读法见 CharacterDB.parse_shields, 对象里还能写 time / cooldown / on): 常驻的——穿着、没磨损就一直生效,
## 规则在 Player._kept_shields。别的类型的道具是空的
var shields: Array[CharacterDB.ShieldSpec] = []
## 属性攻击(任务 82, 配置里装备的 attack_element; 能写几种): 穿着(没磨损)的时候人物的攻击都带上这些属性(见 Entity.attack_elements)——DNF 的武器附魔 /
## 自带属性的武器。别的类型 / 没写的是空的
var attack_elements: Array[AttackDef.Element] = []
## 所属的套装(ItemDB.sets() 里的 id); 不属于任何套装时为空
var set_id := ""
## 最多多少耐久; 0 = 不会磨损(称号这种)。来自部位表的默认值, 道具可以自己写(见 ItemDB)
var durability := 0
## 什么时候磨损: "attack"(打中一下) / "hit"(被打中一下); "" = 不磨。来自部位表(见 ItemDB.slots), 磨多少在 GearDB
var wear := ""
## 消耗品的效果(可以带几种, 键和写法见 ItemDB 的文件头): 回 HP / MP、开物品栏的行、一段时间里的增益、解除异常状态、一段时间的免疫、加 SP、学技能
var effect: Dictionary = {}
## 用过之后多久才能再用(秒)
var cooldown := 0.0
## 旧表的堆叠标记。填 1 为不可堆叠，大于 1 的物品可以合堆。
var max_stack := 1
var desc := ""
## 定价: 商店按它卖(商店的货可以自己写价), 卖给商店得 定价 x sell_ratio(见 ShopDB); 0 = 商店不收
var price := 0

func stack_limit() -> int:
	return ItemStack.MAX_COUNT if max_stack > 1 and type != Type.EQUIPMENT else 1

## 能不能和另一个格子里的物品堆在一格
func stacks_with(other: ItemDef) -> bool:
	return other != null and other.id == id and stack_limit() > 1
