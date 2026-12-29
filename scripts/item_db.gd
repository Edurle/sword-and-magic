class_name ItemDB
extends RefCounted
## 道具配置(data/items.json)的读取、校验和查询。只放数据, 不依赖场景节点。
##
## 配置文件的结构:
##   rarities  稀有度, 每档 {id, name, color}。颜色用在物品名 / 格子边框 / 提示框上; 排在前面的档位低
##   slots     装备的部位, 每个 {id, name, durability, wear}
##     durability 可选: 这个部位的装备最多多少耐久, 不写 0 = 不磨损(道具可以自己写 durability 盖掉它)
##     wear       可选: 什么时候磨损, "attack"(打中一下)/ "hit"(被打中一下), 不写 = 不磨; 一下磨多少在 gear.json(GearDB)
##   tabs      物品栏的分页, 每页 {id, name}; id 和物品的类型一一对应(equipment / consumable / material)
##   items     道具, 每个一份字典:
##       {"id": "iron_sword", "name": "Iron Sword", "type": "equipment", "slot": "weapon", "level": 1, "rarity": "uncommon",
##        "icon": "res://assets/icons/iron_sword.png", "stats": {"atk": 22, "attack_speed": 5},
##        "desc": "...", "price": 120}
##     icon 可选(任务 44 起不写也行): 图标路径，可加 #atlas=x,y,宽,高 指定图集区域。不写的时候要从掉落图上裁: 见下面的 drop / icon_crop
##     drop 可选: 掉落图——掉在地上 / 扔在地上摆的那张图(底边对着脚底; 按文件的尺寸画, 要缩放写成 {"image": 路径, "scale": 倍数},
##            写法见 Art 的文件头); 不写 = 地上摆的还是图标。
##            写了它、没写 icon 的, 图标从它上面来: icon_crop [x, y, 宽, 高] 裁一块, 不写整张, 缩到一格(ItemSlot.SIZE)见方(Art.icon)
##     sound 可选: 用它的时候放的音效(一段 sound, 写法见 AudioDB); 不写 = audio.json 里 potion 那一段
##     type: "equipment"(装备, 要有 slot / level 和 stats) / "consumable"(消耗品, 要有 effect, 可以有 cooldown) / "material"(材料)
##     level: 装备等级(装备必填, >= 1), 怪物掉的随机装备按它配怪物的等级(见 DropDB)
##     monster_drop: 可选, 默认 true; false 的怪物不会掉(比如称号)
##     attune / technique 装备契合的职业和技能效果。technique = {skills: 技能 id 数组, kind: 效果, value: 数值}。
##            套装也能写 technique 与 desc，集齐全部不同部位才生效。具体效果与技能限制见 GearArts。
##     necklace 通用项链。stars 要求 3 种不同职业技能在 window 秒内命中，首招冷却缩短 cut 秒。
##            riposte 技能命中后 window 秒内普攻命中，回最大法力的 mana%，技能冷却缩短 cut 秒。
##            tremor 首次技能命中时在目标处触发一拍爆震，cooldown 秒冷却、damage 为基础伤害、radius 为椭圆半径、fx 为非循环图集。
##     set / durability 可选(只有装备): 所属的套装(sets 里的 id)/ 最多多少耐久(盖掉部位的默认值)
##     attack_element 可选(只有装备, 任务 82; 和 DNF 的武器附魔 / 自带属性的武器一个意思): 属性攻击——"fire" 或者几种的数组(ItemDB.ELEMENTS 里的 id)。
##            穿着(没磨损)的时候人物的攻击都带上这些属性: 普攻和没写属性的技能因此吃属强, 自带属性的技能和它并在一起(见 Entity.attack_elements)
##     shield 可选(只有装备, 任务 81): 穿着(没磨损)就一直生效的护盾, 写法同增益药水的 shield(只写种类 / 数组 / {"kind", "amount" 或 "hits", "layers"}, 见下面 effect.buff);
##            对象里还能多写三个——time 持续几秒(不写 = 没有时间限制, 直到被打碎)/ cooldown 没了之后几秒内不再挂(不写 = 0)/ "on": "hit" 挨了一下才挂上(不写 = 穿上就挂、
##            冷却一完再挂)。穿上 / 修好的时候挂上; 不写 cooldown 的没了之后不自己回来——同一个来源的盾是同一面盾, 同一件重新穿也是碎过的那一个(换一件 / 重新进游戏才是新的), 见 Player._kept_shields
##     spine 可选(只有装备, 任务 53): 穿在身上时人物的 Spine 骨架换什么—— {"slot": "weapon", "attachment": "axe"} 把槽位 slot 上的图换成 attachment,
##            {"skin": "axe"} 换整套皮肤。人物是精灵图的用不上; 骨架里没有这个槽位 / 图 / 皮肤时穿上什么都不换(不报错: 骨架是按职业换的)
##     max_stack 可选: 不填时装备 1、其它 999; 装备只能是 1(一件一格, 强化等级 / 耐久记在这一格上, 见 ItemStack)
##     price 可选: 商店收它的价钱, >= 0 的整数, 不写 0; 写坏了(负的 / 不是数)报一条、按 0 算
##     不认识的字段报出来、当没写它(拼错的字段名, 或者写在不对的类型上——比如给消耗品写了 slot / shield): 道具都能写的之外,
##            装备多出 slot / level / stats / set / durability / spine / shield / attack_element / monster_drop, 消耗品多出 effect, 材料没有多的
##     stats / sets 的 bonuses 里属性的值得是数: 不是的那一条不收(报一条)
##   starter   开局礼包: {"equipped": {部位 id: 物品 id}, "bag": [{"id": ..., "count": ...}], "quick": [{"id": ..., "count": ...}], "gold": 150}
##             gold 可选, 开局带多少金币(规则见 Inventory)。quick 一格就是一堆: count 超过堆叠上限的按上限放, 项数超过快捷栏格数的多的不放(都报出来)
##   sets      套装, 每个一份: {"id": "scout", "name": "Scout's Kit", "bonuses": [{"pieces": 2, "stats": {"move_speed": 3}}]}
##             穿着同一个套装、没磨损的部件到了 pieces 件, 那一档的 stats 就生效(累加; 见 Inventory.stat_totals); 道具用 set 指过来
##   inventory 物品栏的格子: {"open_rows": 3} 每一页一开始开着几行(最多几行是 Inventory.TAB_GRID), 后面的行锁着,
##             用扩展券开(消耗品 effect 里的 expand); 两块都不写 = 没有套装 / 行全开着
##
## 消耗品的 effect: 一个消耗品可以带几种效果(都可选, 规则在 Player.use_consumable):
##   {"hp": 回固定值} / {"hp_pct": 回最大 HP 的百分比} / {"mp": 回固定值} / {"mp_pct": 回最大 MP 的百分比}
##   {"expand": 物品栏每一页多开几行}
##   {"buff": {"time": 持续几秒, "stats": {属性: 数值}, "armor": true 可选, "name": 增益的名字(英文原文, 翻译键, 不写 = 道具自己的名字),
##            "shield": "physical" / "magic" 可选(任务 48 / 54, 也可以写成数组两种都有; 这几种写法盾值用默认值, character.json 的 combat.shield)}
##            一段时间里的属性加成 / 霸体 / 护盾。带盾值的护盾写成 {"kind": "physical", "amount": 盾值}(盾值 > 0: 一共能吸收多少对得上的伤害, 扣完就碎, 规则见 Entity.gain_shield);
##            按次数的盾(任务 80)写成 {"kind": "magic", "hits": 次数}(>= 1 的整数: 挡几下, 每一下整个挡下; amount 和 hits 只能写一个); 多层的再加 "layers": 层数(>= 1 的整数, 不写 = 1)
##            "attack_element": 属性攻击 可选(任务 82, 和 DNF 的属性药水一个意思): "fire" 或者几种的数组——这段时间里人物的攻击都带上这些属性(见 Entity.attack_elements);
##            stats / armor / shield / attack_element 至少要有一样
##   {"cure": "all" 或者 ailments.json 里的一种}        解掉身上所有的 / 这一种异常状态
##   {"immunity": 这之后的几秒里异常状态上不了}
##   {"sp": 得多少 SP}                                    技能书: 加 SP
##   {"learn": skills.json 里的技能 id}                    技能书: 只教还没学的(学到一级, 不花 SP, 等级 / 前置照查, 已经学了的不算效果; 要教的技能在不在由 SkillDB 读完了查, 见它的 book_errors)
##   {"reset_cooldowns": true}                            重置冷却的道具(任务 67): 技能的冷却全部重置(同通关那一下, 见 SkillBook.reset_cooldowns); 一个都没在冷却的不算效果
##   {"amplify": "str"}                                   增幅书(任务 84): 给一件装备打上红字(四维的一种: str / int / vit / spi, 见 AMPLIFY_KINDS)。不是右键直接用的:
##                                                        右键一下进入"选一件装备", 再点物品栏装备页 / 纸娃娃上的一件(规则见 Player.use_amplify_book); 快捷栏上按数字键用不了
## 保护券(强化保护券 / 增幅保护券, 任务 84)是一种材料: 不"用", 人物身上带着、在商店强化的时候勾了才起作用(见 GearDB 的文件头)
## 想加一个道具: 往 items 里加一份字典, 图标放进 assets/icons/。
## 配置里的 name / desc 写英文: 英文原文就是翻译键, 别的语言写在 data/i18n/items.csv(见 I18n), 显示的时候才翻译。
##   这里返回的文字分两种: display_name / rarity_name / slot_name 这些是配置里的原文(键), 界面显示时过 I18n.t;
##   describe_effect / stat_name / type_name 是拼好的显示文字, 已经按当前语言翻译过。
## 配置写错的地方在读取时 push_warning, 并记在 errors 里(测试会检查它为空)。

## 消耗品的 effect 里能写的几种效果(格式见文件头)
const EFFECT_KEYS := ["hp", "hp_pct", "mp", "mp_pct", "expand", "buff", "cure", "immunity", "sp", "learn", "reset_cooldowns", "amplify"]
## 红字 / 增幅书能给的四维(任务 84): 也是属性键(STAT_INFO 里的 str / int / vit / spi), 顺序同 STAT_INFO
const AMPLIFY_KINDS := ["str", "int", "vit", "spi"]
## 增益药水的那一块能写的键
const BUFF_KEYS := ["name", "time", "stats", "armor", "shield", "attack_element"]
## 装备的 spine(穿在人物身上时骨架换的图 / 皮肤, 任务 53)里能写的键
const SPINE_LOOK_KEYS := ["slot", "attachment", "skin"]

## 属性的键(装备配置里 stats 的键; 技能的被动 / 增益也用同一套)和显示方式: "int" 显示成 +12, "pct" 显示成 +12%。
## atk / matk / def / mdef / hp / mp 是直接的加成; str / int / vit / spi 是四维的加成(力量 / 智力 / 体力 / 精神),
## 再按配置里的公式换算成攻防和 HP MAX / MP MAX。算法见 Player._refresh_stats
## ignore_atk / ignore_matk 是无视防御的物理 / 魔法攻击(任务 84, DNF 的"无视防御的物理 / 魔法攻击力"; 武器强化加的就是它, 见 GearDB):
## 加在攻击力上(固定值, 不乘力量 / 智力), 伤害里出自这一部分的那一段不乘防御的减伤(见 Hitbox.ignore_damage / Entity.damage_taken); 持续伤害的每一跳也一样
## crit / mcrit 是暴击率的加成(物理 / 魔法分开), crit_dmg 加在暴击伤害的基数上(配置的 150%; 物理 / 魔法的暴击都乘它, 乘在伤害的最后一步);
## crit_resist 是暴击抗性(任务 78, %): 别人打自己的时候掷暴击用的暴击率减这么多(怪物也有, 怪物表的 crit_resist; 减益写负的 = 更容易被暴击);
## hit 加在自己的命中率上, evasion 是回避率; cast_speed 是施放速度(跟 "speed": "cast" 的技能, 见 SkillDB);
## dmg_reduce 是伤害减免(任务 79, %): 受到的伤害按百分比减少——打中的一下(背击 / 浮空的后面、暴击的前面)、陷阱、持续伤害(上的时候算进每一跳)都乘 (1 - 它 / 100),
## 各处加起来正的那一头最多减到 combat.damage_reduction.max(配置里 75, 和 DNF 一样; 见 CharacterDB.reduction_cap); 减益写负的 / 怪物表写负的 = 受到的伤害增加。
## 人物是各处的合计(Player._refresh_stats), 怪物是怪物表的 dmg_reduce + 减益 / 增益的(Monster._refresh_stats); 召唤物不照抄人物的
## el_fire / el_ice / el_light / el_dark 是属性强化(火 / 冰 / 光 / 暗, DNF 的属强): 自己打出去的那一种属性的攻击按它放大;
## res_fire / res_ice / res_light / res_dark 是属性抗性: 挨的那一种属性的攻击按它减免(见 Entity.damage_taken);
## ailment_resist 是异常状态抗性(别人给自己上异常状态的几率、持续伤害每一跳的伤害按它减免, 见 AilmentDB.chance)
## hp_regen / mp_regen 是 HP / MP 恢复量的加成(%, 和 DNF 的 HP恢复量 +15% 一样): 每秒的自然回复按它放大(见 Player._refresh_stats)
## cdr / cd_recovery 是冷却缩减 / 冷却恢复速度(任务 67, 和 DNF 一样的两种词条, %): 技能的冷却 x (1 - cdr / 100) / (1 + cd_recovery / 100),
## 两种合起来最多缩掉 combat.cooldown.max_reduction%(配置里 70); 减益写负的让冷却变长(见 SkillBook.cooldown_scale_of)。只管技能, 消耗品自己的冷却不吃
## rush_lift 至 rush_distance 是装备战斗词条，由 GearArts 从完好装备总值读取。
## art_ 开头的秘技按职业链绑定攻击技能，由 ArtAffixes 限制装备总加成。
## pact_ 开头的散件只取同类最高值，散射数值为每发保留的威力。其余三项为伤害加成。
const STAT_INFO := {
	# 条件词缀同名取最高，数值为闪避增伤、纵深加成和追击倍率。
	"surge_dodge": {"name": "Slipstream", "kind": "pct"},
	"surge_area": {"name": "Last Stand", "kind": "pct"},
	"surge_chain": {"name": "Onslaught", "kind": "pct"},
	"pact_slow": {"name": "Heavy Edge", "kind": "pct"},
	"pact_steady": {"name": "Evenhanded", "kind": "pct"},
	"pact_life": {"name": "Lifeburn", "kind": "pct"},
	"pact_split": {"name": "Scatter", "kind": "pct"},
	"art_edge": {"name": "Signature rank", "kind": "int"},
	"art_point": {"name": "Follow-up rank", "kind": "int"},
	"art_sweep": {"name": "Flurry rank", "kind": "int"},
	"art_finish": {"name": "Finisher rank", "kind": "int"},
	"art_echo": {"name": "Skill echo", "kind": "pct"},
	"art_crit": {"name": "Critical follow-up", "kind": "pct"},
	"rush_lift": {"name": "Rush launch", "kind": "int"},
	"field_pull": {"name": "Area pull", "kind": "int"},
	"air_echo": {"name": "Air hit blast", "kind": "pct"},
	"pack_cd": {"name": "Two-hit refund", "kind": "pct"},
	"field_size": {"name": "Field radius", "kind": "pct"},
	"shot_range": {"name": "Shot range", "kind": "pct"},
	"air_mp": {"name": "Air hit MP", "kind": "int"},
	"link_mp": {"name": "Link MP", "kind": "int"},
	"stone_time": {"name": "Stone charge (s)", "kind": "int"},
	"rush_distance": {"name": "Rush distance", "kind": "pct"},

	"atk": {"name": "Physical Attack", "kind": "int"},
	"matk": {"name": "Magic Attack", "kind": "int"},
	"ignore_atk": {"name": "Physical Attack (Ignore Defense)", "kind": "int"},
	"ignore_matk": {"name": "Magic Attack (Ignore Defense)", "kind": "int"},
	"def": {"name": "Physical Defense", "kind": "int"},
	"mdef": {"name": "Magic Defense", "kind": "int"},
	"hp": {"name": "HP MAX", "kind": "int"},
	"mp": {"name": "MP MAX", "kind": "int"},
	"str": {"name": "Strength", "kind": "int"},
	"int": {"name": "Intelligence", "kind": "int"},
	"vit": {"name": "Vitality", "kind": "int"},
	"spi": {"name": "Spirit", "kind": "int"},
	"move_speed": {"name": "Move Speed", "kind": "pct"},
	"attack_speed": {"name": "Attack Speed", "kind": "pct"},
	"cast_speed": {"name": "Casting Speed", "kind": "pct"},
	"basic": {"name": "Basic Attack Damage", "kind": "pct"},
	"skill": {"name": "Skill Damage", "kind": "pct"},
	"crit": {"name": "Physical Critical Rate", "kind": "pct"},
	"mcrit": {"name": "Magic Critical Rate", "kind": "pct"},
	"crit_dmg": {"name": "Critical Damage", "kind": "pct"},
	"crit_resist": {"name": "Critical Resistance", "kind": "pct"},
	"hit": {"name": "Hit Rate", "kind": "pct"},
	"evasion": {"name": "Evasion Rate", "kind": "pct"},
	"dmg_reduce": {"name": "Damage Reduction", "kind": "pct"},
	"cdr": {"name": "Cooldown Reduction", "kind": "pct"},
	"cd_recovery": {"name": "Cooldown Recovery Speed", "kind": "pct"},
	"el_fire": {"name": "Fire Strengthening", "kind": "int"},
	"el_ice": {"name": "Ice Strengthening", "kind": "int"},
	"el_light": {"name": "Light Strengthening", "kind": "int"},
	"el_dark": {"name": "Dark Strengthening", "kind": "int"},
	"res_fire": {"name": "Fire Resistance", "kind": "int"},
	"res_ice": {"name": "Ice Resistance", "kind": "int"},
	"res_light": {"name": "Light Resistance", "kind": "int"},
	"res_dark": {"name": "Dark Resistance", "kind": "int"},
	"ailment_resist": {"name": "Status Ailment Resistance", "kind": "int"},
	"hp_regen": {"name": "HP Regen", "kind": "pct"},
	"mp_regen": {"name": "MP Regen", "kind": "pct"},
}
## 属性(DNF 的火 / 冰 / 光 / 暗)的 id, 顺序和 AttackDef.Element 一致(FIRE 是第 0 个):
## 配置里技能 / 怪物的招的 element、属性攻击的来源(装备 / 被动技能 / 特性 / 增益的 attack_element, 任务 82)、属性键 el_<id>(属强)/ res_<id>(属抗)、怪物表的 res 都用它
const ELEMENTS := ["fire", "ice", "light", "dark"]
## 属性的名字(英文原文, 翻译键; 和 ELEMENTS 一一对应): 技能提示框、人物属性窗口。几种属性拼成一句用 element_names
const ELEMENT_NAMES := ["Fire", "Ice", "Light", "Dark"]
## 属性的颜色(和 ELEMENTS 一一对应): 技能提示框里属性那一行、人物属性窗口里属性的名字
const ELEMENT_COLORS := [Color("ff7a4a"), Color("6ad0ff"), Color("ffe066"), Color("c08cff")]
## 稀有度的档位(排在前面的低), 机制上用到的两个门槛(和 DNF 一样):
## 稀有及以上捡起来 / 丢弃时要提示, 史诗及以上的掉落物在地上有光柱
const RANK_RARE := 2
const RANK_EPIC := 4
## 物品类型(ItemDef.Type 的顺序): 配置里的写法 / 界面上的叫法 / 物品栏对应的页
const TYPE_IDS := ["equipment", "consumable", "material"]
## 道具条目上能写的字段(拼错的字段名报出来, 不悄悄忽略, 见 _check_keys): 三种道具都能写的, 加上装备 / 消耗品各自能写的(材料只有前一种)
const ITEM_KEYS := ["id", "name", "type", "rarity", "icon", "desc", "price", "cooldown", "drop", "icon_crop", "sound", "max_stack"]
const EQUIPMENT_KEYS := ["slot", "level", "stats", "set", "durability", "spine", "shield", "attack_element", "monster_drop", "attune", "technique", "necklace"]
const CONSUMABLE_KEYS := ["effect"]
const TYPE_NAMES := ["Equipment", "Consumable", "Material"]
const PATH := "res://data/items.json"
## 消耗品 / 材料不写 max_stack 时的堆叠上限
const DEFAULT_STACK := 999

static var _items: Dictionary = {}     ## id -> ItemDef
static var _rarities: Array = []       ## [{id, name, color: Color}], 档位从低到高
static var _slots: Array = []         ## [{id, name}]
static var _tabs: Array = []          ## [{id, name}]
static var _sets: Array[ItemSet] = []     ## 套装, 按配置里的顺序
static var _starter: Dictionary = {}
## 物品栏每一页一开始开着几行(后面的锁着, 见 Inventory.open_rows)
static var _open_rows := 0
## 读取时发现的配置错误
static var errors: PackedStringArray = []
static var _loaded := false

## 第一次用到的时候读配置; 读过了就什么都不做
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		_fail("读不到配置文件 %s" % PATH)
	else:
		var data = JSON.parse_string(f.get_as_text())
		if not (data is Dictionary):
			_fail("%s 不是一个 JSON 对象" % PATH)
		else:
			_parse(data)
	for e in errors:
		push_warning("ItemDB: " + e)   # 读不到文件 / 不是对象的也要打出来, 所以不提前 return

static func _fail(msg: String) -> void:
	errors.append(msg)

## 清空。测试里往 _parse 喂了一份坏数据之后, 用它清掉再重新读真正的配置
static func _reset() -> void:
	_items.clear()
	_rarities.clear()
	_slots.clear()
	_tabs.clear()
	_sets.clear()
	_starter = {}
	_open_rows = 0
	errors = PackedStringArray()
	_loaded = false

## data[key] 必须是一个数组, 否则记一条错误并返回空数组
static func _list(data: Dictionary, key: String) -> Array:
	var v = data.get(key)
	if not (v is Array):
		_fail("缺少 %s(应该是一个数组)" % key)
		return []
	return v

## v 是不是一个数(JSON 里的数字读进来都是 float; 布尔 / 字符串不算——float("abc") 是 0、float(true) 是 1, 悄悄变了个值)
static func _is_number(v) -> bool:
	return (v is int or v is float) and is_finite(float(v))

## 字典里有没有不认识的键(拼错字段名时不会被悄悄忽略)
static func _check_keys(raw: Dictionary, allowed: Array, where: String) -> void:
	for k in raw:
		if not allowed.has(k):
			_fail("%s 里有不认识的字段 '%s'(可以用的是 %s)" % [where, str(k), str(allowed)])

## 数组里的每一项是不是 {id, name}: 合格的转成 {"id", "name"} 两个键的字典, 不合格返回 null
static func _id_name(v, key: String) -> Variant:
	if not (v is Dictionary) or str(v.get("id", "")) == "" or str(v.get("name", "")) == "":
		_fail("%s 里的一项要有 id 和 name: %s" % [key, str(v)])
		return null
	return {"id": str(v["id"]), "name": str(v["name"])}

## v 是不是 >= min_value 的整数(JSON 里的数字读进来都是 float, 所以 int / float 都算; 布尔不算)。
## 配置校验用, DropDB 也用它
static func whole_number(v, min_value: int) -> bool:
	if v is bool or not (v is int or v is float) or not is_finite(float(v)):
		return false
	return float(v) == floorf(float(v)) and int(v) >= min_value

static func _parse(data: Dictionary) -> void:
	var slot_ids := {}
	for v in _list(data, "slots"):
		var s = _id_name(v, "slots")
		if s == null:
			continue
		if slot_ids.has(s["id"]):
			_fail("slots 里的 id '%s' 重复了" % s["id"])
		slot_ids[s["id"]] = s["name"]
		# 耐久: 这个部位的装备最多多少耐久(0 = 不磨损)、什么时候磨(见 GearDB.wear_amount); 写坏了当没写
		_check_keys(v, ["id", "name", "durability", "wear"], "slots 里的 %s" % s["id"])
		s["durability"] = 0
		if v.has("durability"):
			if whole_number(v["durability"], 0):
				s["durability"] = int(v["durability"])
			else:
				_fail("slots 里的 %s: durability 要是一个 >= 0 的整数: '%s'" % [s["id"], str(v["durability"])])
		if v.has("wear"):
			if GearDB.WEAR_KINDS.has(str(v["wear"])):
				s["wear"] = str(v["wear"])
			else:
				_fail("slots 里的 %s: wear 只能是 %s 的一种: '%s'" % [s["id"], str(GearDB.WEAR_KINDS), str(v["wear"])])
		_slots.append(s)

	var rarity_ids := {}
	for v in _list(data, "rarities"):
		var r = _id_name(v, "rarities")
		if r == null:
			continue
		var hex := str(v.get("color", ""))
		if not Color.html_is_valid(hex):
			_fail("稀有度 %s 的 color 不是 #rrggbb: '%s'" % [r["id"], hex])
			hex = "#ffffff"
		r["color"] = Color(hex)
		if rarity_ids.has(r["id"]):
			_fail("rarities 里的 id '%s' 重复了" % r["id"])
		rarity_ids[r["id"]] = true
		_rarities.append(r)

	for v in _list(data, "tabs"):
		var t = _id_name(v, "tabs")
		if t == null:
			continue
		if not TYPE_IDS.has(t["id"]):
			_fail("tabs 里的 id 只能是 %s: '%s'" % [str(TYPE_IDS), t["id"]])
		_tabs.append(t)
	for type_id in TYPE_IDS:
		var found := false
		for t in _tabs:
			found = found or t["id"] == type_id
		if not found:
			_fail("tabs 里缺了 '%s' 这一页" % type_id)

	var set_ids := {}
	for v in data.get("sets", []):
		if not (v is Dictionary):
			_fail("sets 里的一项不是一个对象: %s" % str(v))
			continue
		var made := _parse_set(v)
		if made == null:
			continue
		if set_ids.has(made.id):
			_fail("套装 '%s' 的 id 重复了" % made.id)
			continue
		set_ids[made.id] = made
		_sets.append(made)

	for v in _list(data, "items"):
		if v is Dictionary:
			_parse_item(v, set_ids)
		else:
			_fail("items 里的一项不是一个对象: %s" % str(v))
	# 套装要凑得齐: 一件道具都没有的、最高的一档比它的道具还多的, 报出来(套装留着, 能到几档算几档)
	for set in _sets:
		if set.items.is_empty():
			_fail("套装 '%s' 没有一件道具属于它(道具里写 \"set\": \"%s\")" % [set.id, set.id])
		elif int(set.bonuses.back()["pieces"]) > set.items.size():
			_fail("套装 '%s' 最高的一档要 %d 件, 属于它的道具只有 %d 件, 凑不齐" % [set.id, int(set.bonuses.back()["pieces"]), set.items.size()])

		if not set.technique.is_empty():
			var slots := {}
			for item in set.items:
				if item.attune.is_empty() or item.attune != set.items[0].attune or slots.has(item.slot):
					_fail(set.id + ".technique 要求所有部件属于同一职业且部位不同")
					set.technique = {}
					break
				slots[item.slot] = true

	# 物品栏一开始开着几行(每页一样); 写坏了 / 不写 = 行全开着
	var bag = data.get("inventory", {})
	if not (bag is Dictionary):
		_fail("inventory 不是一个对象")
	else:
		_check_keys(bag, ["open_rows"], "inventory")
	_open_rows = Inventory.TAB_GRID.y
	if bag is Dictionary and bag.has("open_rows"):
		if whole_number(bag["open_rows"], 1) and int(bag["open_rows"]) <= Inventory.TAB_GRID.y:
			_open_rows = int(bag["open_rows"])
		else:
			_fail("inventory 的 open_rows 要是 1 ~ %d 的整数(每一页一开始开着几行): '%s'" % [Inventory.TAB_GRID.y, str(bag["open_rows"])])

	var st = data.get("starter", {})
	if not (st is Dictionary):
		_fail("starter 不是一个对象")
		return
	_starter = st
	var equipped = st.get("equipped", {})
	if equipped is Dictionary:
		for slot in equipped:
			var def := _find_item(str(equipped[slot]))
			if not slot_ids.has(slot) or def == null or def.type != ItemDef.Type.EQUIPMENT or def.slot != slot:
				_fail("开局礼包: '%s' 这个部位不能穿 '%s'" % [str(slot), str(equipped[slot])])
			elif def.level > 1:
				# 开局是 1 级, 穿戴等级要求见 Inventory.transfer
				_fail("开局礼包: 穿在身上的 '%s' 是 %d 级的装备, 1 级的人物穿不上(只能是 1 级的)" % [def.id, def.level])
	else:
		_fail("starter.equipped 不是一个对象")
	_check_starter_list(st.get("bag", []), "bag", false)
	_check_starter_list(st.get("quick", []), "quick", true)
	if st.has("gold") and not whole_number(st["gold"], 0):
		_fail("开局礼包: gold 要是一个 >= 0 的整数(开局带多少金币): '%s'" % str(st["gold"]))

## 开局礼包的 bag / quick 是不是 [{id, count}]; quick_only = true 时里面只能放消耗品(快捷栏只收消耗品)
static func _check_starter_list(v, key: String, quick_only: bool) -> void:
	if not (v is Array):
		_fail("starter.%s 不是一个数组" % key)
		return
	for e in v:
		if not (e is Dictionary) or _find_item(str(e.get("id", ""))) == null or int(e.get("count", 1)) <= 0:
			_fail("开局礼包: %s 里的一项要是 {id, count}, 并且是存在的道具: %s" % [key, str(e)])
			continue
		var def := _find_item(str(e["id"]))
		if quick_only and def.type != ItemDef.Type.CONSUMABLE:
			_fail("开局礼包: 快捷栏只能放消耗品: '%s'" % def.id)
		# 快捷栏一格就是一堆: 个数不能超过堆叠上限(物品栏的 add 会拆堆, 快捷栏是直接塞进去的)
		if quick_only and int(e.get("count", 1)) > def.max_stack:
			_fail("开局礼包: 快捷栏里 '%s' 给了 %d 个, 一格最多放 %d 个: 先按上限放" % [def.id, int(e.get("count", 1)), def.max_stack])
	if quick_only and v.size() > Inventory.QUICK_SIZE:
		_fail("开局礼包: 快捷栏只有 %d 格, starter.%s 写了 %d 项, 多的不放" % [Inventory.QUICK_SIZE, key, v.size()])

## 每条装备战技只针对明确列出的技能，不能借一条效果重复叠同一招。这里只校验形状，不能反向加载 SkillDB。
const ART_LIMITS := {"power": 100, "pierce": 1, "aim": 60, "air_aim": 60, "poise": 4, "pull": 1200,
	"will": 50, "extend": 4, "recover": 4, "rage_guard": 1, "heat": 60, "restart": 99, "mana": 50, "newest": 1, "echo": 1}

static func _technique(raw: Variant, desc: String, where: String) -> Dictionary:
	where += ".technique"
	if not raw is Dictionary or desc.is_empty() or not raw.get("skills") is Array or raw.skills.is_empty():
		_fail(where + " 需要说明和非空技能列表")
		return {}
	_check_keys(raw, ["kind", "value", "skills"], where)
	var kind := str(raw.get("kind", ""))
	var n: Variant = raw.get("value")
	if not ART_LIMITS.has(kind) or not _is_number(n) or not whole_number(absf(n), 1) or absf(n) > ART_LIMITS[kind] or (n < 0 and kind != "heat"):
		_fail(where + " 效果类型或数值无效")
		return {}
	var ids: Array[String] = []
	for id: Variant in raw.skills:
		if not id is String or id.is_empty() or id in ids:
			_fail(where + " 技能 id 必须是非空且不重复的字符串")
			return {}
		ids.append(id)
	return {"skills": ids, "kind": kind, "value": int(n)}

## 一个套装: {id, name, bonuses}。id / name 缺了、一档效果都没有返回 null; 写坏的那一档丢掉
static func _parse_set(raw: Dictionary) -> ItemSet:
	_check_keys(raw, ["id", "name", "bonuses", "desc", "technique"], "sets 里的一项")
	var set := ItemSet.new()
	set.id = str(raw.get("id", ""))
	set.display_name = str(raw.get("name", ""))
	var where := "套装 '%s'" % (set.id if set.id != "" else str(raw))
	if set.id == "" or set.display_name == "":
		_fail("%s: 要有 id 和 name" % where)
		return null
	set.desc = str(raw.get("desc", ""))
	if raw.has("technique"):
		set.technique = _technique(raw.technique, set.desc, where)
	var bonuses = raw.get("bonuses", [])
	if not (bonuses is Array) or bonuses.is_empty():
		_fail("%s 的 bonuses 要是一个不为空的数组(穿够几件给什么属性)" % where)
		return null
	var last := 0
	for b in bonuses:
		if not (b is Dictionary):
			_fail("%s 的 bonuses 里的一项不是一个对象: %s" % [where, str(b)])
			continue
		_check_keys(b, ["pieces", "stats"], "%s 的 bonuses[%s]" % [where, str(b.get("pieces", ""))])
		if not whole_number(b.get("pieces"), 0) or int(b["pieces"]) <= last:   # last 一开始是 0: 第一档也要至少 1 件
			_fail("%s 的 pieces 要是 >= 1 的整数、一档比一档多(前一档是 %d): '%s'" % [where, last, str(b.get("pieces"))])
			continue
		var stats = b.get("stats", {})
		if not (stats is Dictionary) or stats.is_empty():
			_fail("%s 的 pieces = %d 那一档的 stats 要是一个不为空的对象" % [where, int(b["pieces"])])
			continue
		var parsed := {}
		for k in stats:
			if not STAT_INFO.has(k):
				_fail("%s 的 pieces = %d 那一档: 不认识的属性 '%s'(可以用的是 %s)" % [where, int(b["pieces"]), str(k), str(STAT_INFO.keys())])
			elif _is_number(stats[k]):
				parsed[k] = float(stats[k])
			else:
				_fail("%s 的 pieces = %d 那一档: 属性 '%s' 的值要是一个数: '%s'" % [where, int(b["pieces"]), str(k), str(stats[k])])
		if parsed.is_empty():
			continue
		last = int(b["pieces"])
		set.bonuses.append({"pieces": last, "stats": parsed})
	return set if not set.bonuses.is_empty() else null

## 失效规则整条忽略，装备自己的静态属性保留。
static func _necklace(raw: Variant, where: String) -> Dictionary:
	where += ".necklace"
	var keys := {"stars": ["window", "cut"], "riposte": ["window", "cut", "mana"], "tremor": ["cooldown", "damage"]}
	if not raw is Dictionary or not keys.has(raw.get("kind")):
		_fail(where + " 需要有效的 kind")
		return {}
	var before := errors.size()
	var tremor: bool = raw.kind == "tremor"
	_check_keys(raw, keys[raw.kind] + (["kind", "radius", "fx"] if tremor else ["kind"]), where)
	var rule := {"kind": raw.kind}
	for k: String in keys[raw.kind]:
		if not whole_number(raw.get(k), 1) or (k == "mana" and raw[k] > 100):
			_fail(where + "." + k + " 必须是正整数，回复比例不能超过 100")
		else:
			rule[k] = int(raw[k])
	if tremor:
		var r: Variant = raw.get("radius")
		if not r is Array or r.size() != 2 or not whole_number(r[0], 1) or not whole_number(r[1], 1):
			_fail(where + " 需要两个正整数半径")
		else:
			rule.radius = Vector2(r[0], r[1])
		var fx := FxDB.resolve(raw.get("fx"), where, _fail)
		if fx.get("kind") != "sheet" or fx.loop or fx.fps <= 0:
			_fail(where + " 需要非循环图集")
		else:
			rule.fx = fx
	return rule if before == errors.size() else {}

## 读一个道具。set_ids = 已经读进来的套装(id -> ItemSet): 道具的 set 指过去的那个要把这件道具记进去; 不传 = 没有套装可用
static func _parse_item(raw: Dictionary, set_ids: Dictionary = {}) -> void:
	var def := ItemDef.new()
	def.id = str(raw.get("id", ""))
	def.display_name = str(raw.get("name", ""))
	def.rarity = str(raw.get("rarity", ""))
	def.icon = str(raw.get("icon", ""))
	def.desc = str(raw.get("desc", ""))
	var price_ok := whole_number(raw.get("price", 0), 0)
	def.price = int(raw.get("price", 0)) if price_ok else 0
	def.cooldown = float(raw.get("cooldown", 0.0))
	var where := "道具 '%s'" % (def.id if def.id != "" else str(raw))
	if def.id == "" or def.display_name == "":
		_fail("%s: 要有 id 和 name" % where)
		return
	if not price_ok:
		_fail("%s: price 要是一个 >= 0 的整数(商店收它的价钱; 不写 = 0; 负数的话商店等于白送): '%s', 先按 0 算" % [where, str(raw.get("price"))])
	if _items.has(def.id):
		_fail("%s: id 重复了" % where)
		return
	if _find_rarity(def.rarity) < 0:
		_fail("%s: 没有稀有度 '%s'" % [where, def.rarity])
	# 掉落图 / 从它裁出来的图标 / 用它的音效(任务 44)
	if raw.has("drop"):
		var spec := Art.parse(raw["drop"], "%s 的 drop" % where, _fail)
		if not spec.is_empty():
			def.drop = str(spec["path"])
			def.drop_scale = spec["scale"]
	if raw.has("icon_crop"):
		var crop = Art._rect(raw["icon_crop"])
		if def.drop == "" :
			_fail("%s: icon_crop 只在写了掉落图 drop 的时候有用(从掉落图上裁一块当图标)" % where)
		elif crop != null and crop.size.x > 0.0 and crop.size.y > 0.0:
			def.icon_crop = crop
		else:
			_fail("%s: icon_crop 要是 [x, y, 宽, 高] 四个数(宽高都 > 0): '%s', 先按整张算" % [where, str(raw["icon_crop"])])
	if raw.has("sound"):
		def.sound = AudioDB.parse_sound(raw["sound"], "%s 的 sound" % where, _fail)
	if def.icon == "" and def.drop != "":
		def.icon = Art.icon_key(def.drop, def.icon_crop)   # 没写图标: 从掉落图上裁
	if def.icon.contains("#"):
		if Art.icon(def.icon) == null:
			_fail("%s: 裁不出图标: '%s'" % [where, def.icon])
	elif def.icon == "" or not ResourceLoader.exists(def.icon):
		_fail("%s: 图标不存在: '%s'" % [where, def.icon])
	var type_index := TYPE_IDS.find(str(raw.get("type", "")))
	if type_index < 0:
		_fail("%s: type 只能是 %s" % [where, str(TYPE_IDS)])
		return
	def.type = type_index as ItemDef.Type
	var own_keys: Array = EQUIPMENT_KEYS if def.type == ItemDef.Type.EQUIPMENT else (CONSUMABLE_KEYS if def.type == ItemDef.Type.CONSUMABLE else [])
	_check_keys(raw, ITEM_KEYS + own_keys, where)   # 拼错的字段名 / 写在不对的类型上的字段(比如给消耗品写了 slot)报出来
	match def.type:
		ItemDef.Type.EQUIPMENT:
			if raw.has("attune") or raw.has("technique"):
				var owner := str(raw.get("attune", ""))
				if owner.is_empty() or not JobDB.has(owner):
					_fail(where + ".attune 需要已知职业")
				else:
					def.attune = owner
					def.technique = _technique(raw.get("technique"), def.desc, where)
			def.slot = str(raw.get("slot", ""))
			if raw.has("necklace"):
				if def.slot != "necklace" or raw.has("attune") or raw.has("technique"):
					_fail(where + ".necklace 只能给通用项链")
				else:
					def.necklace = _necklace(raw.necklace, where)
			if _find_slot(def.slot).is_empty():
				_fail("%s: 装备的 slot 要是 slots 里的一个: '%s'" % [where, def.slot])
			if whole_number(raw.get("level"), 1):
				def.level = int(raw["level"])
			else:
				_fail("%s: 装备要有 level(等级, 至少是 1): '%s'" % [where, str(raw.get("level"))])
				def.level = 1
			# 耐久: 道具自己写的盖掉部位的默认值; 什么时候磨损跟着部位走
			var slot := _find_slot(def.slot)
			def.durability = int(slot.get("durability", 0))
			def.wear = str(slot.get("wear", ""))
			if raw.has("durability"):
				if whole_number(raw["durability"], 0):
					def.durability = int(raw["durability"])
				else:
					_fail("%s: durability 要是一个 >= 0 的整数(最多多少耐久): '%s'" % [where, str(raw["durability"])])
			if raw.has("spine"):
				def.spine = _parse_spine_look(raw["spine"], where)
			if raw.has("set"):
				if set_ids.has(str(raw["set"])):
					def.set_id = str(raw["set"])
					(set_ids[def.set_id] as ItemSet).items.append(def)
				else:
					_fail("%s: 没有这个套装 '%s'(sets 里可以用的有 %s)" % [where, str(raw["set"]), str(set_ids.keys())])
			if raw.get("monster_drop", true) is bool:
				def.monster_drop = raw.get("monster_drop", true)
			else:
				_fail("%s: monster_drop 只能是 true / false: '%s'" % [where, str(raw.get("monster_drop"))])
			var stats = raw.get("stats", {})
			if not (stats is Dictionary):
				_fail("%s: stats 不是一个对象" % where)
			else:
				for k in stats:
					if not STAT_INFO.has(k):
						_fail("%s: 不认识的属性 '%s'(可以用的是 %s)" % [where, str(k), str(STAT_INFO.keys())])
					elif _is_number(stats[k]):
						def.stats[k] = float(stats[k])
					else:
						_fail("%s: 属性 '%s' 的值要是一个数: '%s', 这一条不收" % [where, str(k), str(stats[k])])
			if raw.has("shield"):
				# 装备带的护盾(任务 81): 常驻的(穿着就生效), 盾值是固定的数(同增益药水); 对象里还能写 time / cooldown / on
				def.shields = CharacterDB.parse_shields(raw["shield"], "%s 的 shield" % where, _fail, _shield_amount, CharacterDB.count_value.bind(_fail), true)
			if raw.has("attack_element"):
				# 装备带的属性攻击(任务 82): 穿着(没磨损)就一直生效——DNF 的武器附魔 / 自带属性的武器
				def.attack_elements = AttackDef.parse_elements(raw["attack_element"], where, _fail, "attack_element", "不写 = 没有")
		ItemDef.Type.CONSUMABLE:
			var effect = raw.get("effect", {})
			if not (effect is Dictionary) or effect.is_empty():
				_fail("%s: 消耗品要有效果 effect" % where)
			else:
				_parse_effect(effect, where, def)
			if def.cooldown < 0.0:
				_fail("%s: cooldown 不能是负数" % where)
				def.cooldown = 0.0
	var max_stack: int = int(raw.get("max_stack", 1 if def.type == ItemDef.Type.EQUIPMENT else DEFAULT_STACK))
	if def.type == ItemDef.Type.EQUIPMENT and max_stack > 1:
		# 一件一格: 强化等级 / 耐久记在格子(ItemStack)上, 堆起来就不知道是谁的了
		_fail("%s: 装备一件一格, max_stack 只能是 1: '%s'" % [where, str(raw["max_stack"])])
		max_stack = 1
	def.max_stack = max_stack
	if def.max_stack < 1:
		_fail("%s: max_stack 至少是 1" % where)
		def.max_stack = 1
	_items[def.id] = def

## 装备的 spine(任务 53): {"slot", "attachment"}(槽位上换一张图)/ {"skin"}(换整套皮肤), 整理成只留着写对了的那几项; 写坏了报一条、当没写。
## 骨架里有没有这个槽位 / 图 / 皮肤不在这里查: 骨架是按职业换的, 穿上的人物的骨架里没有就什么都不换(见 Player._sync_spine_look)
static func _parse_spine_look(raw: Variant, where: String) -> Dictionary:
	if not (raw is Dictionary):
		_fail("%s 的 spine 要是一个对象 {slot, attachment}(换一张图)/ {skin}(换一套皮肤): '%s', 当没写" % [where, str(raw)])
		return {}
	var d: Dictionary = raw
	_check_keys(d, SPINE_LOOK_KEYS, "%s 的 spine" % where)
	var look: Dictionary = {}
	var slot = d.get("slot", "")
	var attachment = d.get("attachment", "")
	var both: bool = slot is String and slot != "" and attachment is String and attachment != ""
	if both:
		look["slot"] = slot
		look["attachment"] = attachment
	elif slot != "" or attachment != "":
		_fail("%s 的 spine: slot 和 attachment 要一起写、都是不为空的文字(槽位的名字 / 换成哪张图): '%s', 这一项不收" % [where, str(d)])
	var skin = d.get("skin", "")
	if skin is String and skin != "":
		look["skin"] = skin
	elif d.has("skin"):
		_fail("%s 的 spine.skin 要是不为空的文字(换成哪套皮肤): '%s', 这一项不收" % [where, str(skin)])
	if look.is_empty() and d.is_empty():
		_fail("%s 的 spine 什么都没写: 写 slot + attachment(换一张图)或者 skin(换一套皮肤)" % where)
	return look

# ---------------------------------------------------------------- 查询
## 下划线开头的几个只查已经读进来的数据, 不去读文件: 解析配置的过程中(ensure_loaded 里)也能用

static func _find_item(id: String) -> ItemDef:
	return _items.get(id)

static func _find_rarity(id: String) -> int:
	for i in _rarities.size():
		if _rarities[i]["id"] == id:
			return i
	return -1

## 部位 {id, name}; 没有返回空字典
static func _find_slot(id: String) -> Dictionary:
	for s in _slots:
		if s["id"] == id:
			return s
	return {}

static func item(id: String) -> ItemDef:
	ensure_loaded()
	return _items.get(id)

static func has(id: String) -> bool:
	ensure_loaded()
	return _items.has(id)

## 全部道具的 id
static func ids() -> Array:
	ensure_loaded()
	return _items.keys()

## 全部稀有度, 档位从低到高: [{id, name, color: Color}]
static func rarities() -> Array:
	ensure_loaded()
	return _rarities

## 稀有度的档位(0 最低); 没有这个稀有度时返回 0
static func rarity_rank(id: String) -> int:
	ensure_loaded()
	for i in _rarities.size():
		if _rarities[i]["id"] == id:
			return i
	return 0

static func has_rarity(id: String) -> bool:
	ensure_loaded()
	return _find_rarity(id) >= 0

static func rarity_color(id: String) -> Color:
	ensure_loaded()
	for r in _rarities:
		if r["id"] == id:
			return r["color"]
	return Color.WHITE

static func rarity_name(id: String) -> String:
	ensure_loaded()
	for r in _rarities:
		if r["id"] == id:
			return r["name"]
	return id

## 全部部位, 顺序和配置一致: [{id, name}]
static func slots() -> Array:
	ensure_loaded()
	return _slots

static func has_slot(id: String) -> bool:
	ensure_loaded()
	return not _find_slot(id).is_empty()

## 部位的显示名; 没有这个部位时返回空串
static func slot_name(id: String) -> String:
	ensure_loaded()
	return _find_slot(id).get("name", "")

## 全部物品栏分页: [{id, name}]
static func tabs() -> Array:
	ensure_loaded()
	return _tabs

## 这个道具在物品栏的哪一页
static func tab_of(def: ItemDef) -> String:
	return TYPE_IDS[def.type]

## 全部套装, 按配置里的顺序
static func sets() -> Array[ItemSet]:
	ensure_loaded()
	return _sets

## id 这个套装; 没有返回 null
static func item_set(id: String) -> ItemSet:
	ensure_loaded()
	for set in _sets:
		if set.id == id:
			return set
	return null

## 物品栏每一页一开始开着几行(后面的锁着, 见 Inventory.open_rows)
static func open_rows() -> int:
	ensure_loaded()
	return _open_rows

## 开局礼包: {"equipped": {...}, "bag": [...], "quick": [...]}
static func starter() -> Dictionary:
	ensure_loaded()
	return _starter

## 一条属性加成的显示文字: +12 / +5%
## 属性的显示名(已翻译): 道具的提示框、技能的提示框、人物属性窗口都用它
static func stat_name(key: String) -> String:
	ensure_loaded()
	return I18n.t(STAT_INFO[key]["name"])

## 属性 id(ELEMENTS 里的一个)是第几种(0 ~ 3); 不认识的是 -1
static func element_index(id: String) -> int:
	return ELEMENTS.find(id)

## 第 e 种属性(0 ~ 3)的名字, 已翻译
static func element_name(e: int) -> String:
	return I18n.t(ELEMENT_NAMES[e])

## 几种属性(AttackDef.Element 的数组)的名字拼成一句(已翻译, 中间用点隔开): 提示框里带几种属性的技能的属性那一行、属性攻击那一行用。
## 一种的时候就是它的名字
static func element_names(list: Array) -> String:
	var parts := PackedStringArray()
	for e in list:
		parts.append(element_name(int(e) - 1))
	return "  ·  ".join(parts)

## 第 e 种属性(0 ~ 3)的属强 / 属抗在 stats(属性的键 -> 数值)里一共多少点
static func element_stat(stats: Dictionary, e: int, resist := false) -> float:
	return float(stats.get(("res_" if resist else "el_") + str(ELEMENTS[e]), 0.0))

## 道具类型的显示名(已翻译): 装备 / 消耗品 / 材料
static func type_name(def: ItemDef) -> String:
	ensure_loaded()
	return I18n.t(TYPE_NAMES[def.type])

static func format_stat(key: String, value: float) -> String:
	var info: Dictionary = STAT_INFO[key]
	if info["kind"] == "int":
		return "%+d" % roundi(value)
	return "%+d%%" % roundi(value)

## 消耗品的 effect(格式见文件头): 写对了的放进 out, 写坏的报出来、不收。
## cure 指的异常状态在这里就查(异常表不依赖道具表); learn 指的技能不在这里查——技能表读的时候要先用道具表, 反过来问它会转一圈
static func _parse_effect(effect: Dictionary, where: String, def: ItemDef) -> void:
	var out := def.effect
	for k in effect:
		var v = effect[k]
		var what := "%s 的 effect.%s" % [where, str(k)]
		match str(k):
			"hp", "hp_pct", "mp", "mp_pct", "immunity":
				if _positive(v):
					out[k] = float(v)
				else:
					_fail("%s 要是一个大于 0 的数: '%s'" % [what, str(v)])
			"expand", "sp":
				if whole_number(v, 1):
					out[k] = float(v)
				else:
					_fail("%s 要是一个 >= 1 的整数: '%s'" % [what, str(v)])
			"buff":
				var buff := _parse_buff(v, what, def.display_name)
				if not buff.is_empty():
					out[k] = buff
			"cure":
				if v is String and (v == "all" or AilmentDB.has(v)):
					out[k] = v
				else:
					_fail("%s 只能是 all(解除所有异常状态)或者异常状态里的一种: '%s'(可以用的是 %s)" % [what, str(v), str(AilmentDB.ids())])
			"learn":
				if v is String and not (v as String).is_empty():
					out[k] = v
				else:
					_fail("%s 要是一个技能的 id: '%s'" % [what, str(v)])
			"reset_cooldowns":
				# 重置冷却的道具(任务 67): 写 true 才有这一项(false = 当没写, 同别的开关)
				if v is bool:
					if v:
						out[k] = true
				else:
					_fail("%s 只能是 true(用了它技能的冷却全部重置): '%s'" % [what, str(v)])
			"amplify":
				# 增幅书(任务 84): 红字是四维的哪一种
				if v is String and AMPLIFY_KINDS.has(v):
					out[k] = v
				else:
					_fail("%s 只能是 %s 的一种(增幅书: 给装备打的红字是哪一种属性): '%s'" % [what, str(AMPLIFY_KINDS), str(v)])
			_:
				_fail("%s 的 effect 里有不认识的效果 '%s'(可以用的是 %s)" % [where, str(k), str(EFFECT_KEYS)])

## 增益药水的那一块 {"name", "time", "stats", "armor", "shield", "attack_element"}: 读好了返回 {"name", "time": float, "stats": {属性: float}, "armor": bool,
## "shield": CharacterDB.ShieldSpec 的列表(带护盾的才有这一项), "elements": 属性攻击的列表(任务 82, 带属性攻击的才有这一项)}; name 不写用道具自己的名字。写坏了返回空字典
static func _parse_buff(v, where: String, fallback_name: String) -> Dictionary:
	if not (v is Dictionary):
		_fail("%s 要是一个对象" % where)
		return {}
	_check_keys(v, BUFF_KEYS, where)
	var ok := true
	var name: String = str(v.get("name", fallback_name)) if v.get("name", fallback_name) is String else ""
	if name.is_empty():
		_fail("%s 要有 name(增益的名字, 英文原文, 翻译键)" % where)
		ok = false
	var time = v.get("time")
	if not _positive(time):
		_fail("%s 的 time 要是一个大于 0 的数(持续几秒): '%s'" % [where, str(time)])
		ok = false
	var stats = v.get("stats", {})
	var parsed := {}
	if not (stats is Dictionary):
		_fail("%s 的 stats 要是一个对象(属性加成)" % where)
		ok = false
	else:
		for key in stats:
			if STAT_INFO.has(key) and _positive(stats[key]):
				parsed[key] = float(stats[key])
			else:
				_fail("%s 的 stats 里不认识的属性 / 不是大于 0 的数: '%s'(可以用的是 %s)" % [where, str(key), str(STAT_INFO.keys())])
				ok = false
	var armor = v.get("armor", false)
	if not (armor is bool):
		_fail("%s 的 armor 要是 true / false(这段时间霸体)" % where)
		ok = false
	# 护盾(任务 48 / 54): 这段时间挂着的护盾, 种类 + 盾值。写了 shield 哪怕一条都不合格(那种错上面已经报过), 下面不再报"什么都没给"
	var shield_given: bool = v.has("shield")
	var shields: Array[CharacterDB.ShieldSpec] = []
	if shield_given:
		shields = CharacterDB.parse_shields(v["shield"], "%s 的 shield" % where, _fail, _shield_amount, CharacterDB.count_value.bind(_fail))
		if shields.is_empty():
			ok = false
	# 属性攻击(任务 82, DNF 的属性药水那种): 这段时间里人物的攻击带上这些属性。写了 attack_element 哪怕一种都不合格(那种错上面已经报过), 下面不再报"什么都没给"
	var element_given: bool = v.has("attack_element")
	var elements: Array[AttackDef.Element] = []
	if element_given:
		elements = AttackDef.parse_elements(v["attack_element"], where, _fail, "attack_element", "不写 = 没有")
		if elements.is_empty():
			ok = false
	# 属性写了、一条都不合格的, 上面已经一条一条报过: 这里只报"什么都没给"
	if (stats is Dictionary) and stats.is_empty() and not (armor is bool and armor) and not shield_given and not element_given:
		_fail("%s 要有 stats(属性加成)、armor(霸体)、shield(护盾)或者 attack_element(属性攻击), 不然喝了什么也不发生" % where)
		ok = false
	if not ok:
		return {}
	var out := {"name": name, "time": float(time), "stats": parsed, "armor": bool(armor)}
	if not shields.is_empty():
		out["shield"] = shields   # 带护盾的才有这一项
	if not elements.is_empty():
		out["elements"] = elements   # 带属性攻击的才有这一项
	return out

## 护盾的盾值(增益药水 buff 里的 shield 的 amount, 读法见 CharacterDB.parse_shields): > 0 的数, 每一级都一样。
## 写坏了报错、返回 null = 这个护盾不收。次数 / 层数(hits / layers, 任务 80)走 CharacterDB.count_value(>= 1 的整数), 那里报错
static func _shield_amount(v, where: String) -> SkillDef.Scaled:
	if not _positive(v):
		_fail("%s 的 amount 要是一个大于 0 的数(盾值: 护盾一共能吸收多少伤害): '%s'" % [where, str(v)])
		return null
	var s := SkillDef.Scaled.new()
	s.base = float(v)
	return s

## v 是不是一个大于 0 的(有限的)数: 布尔、字符串都不算
static func _positive(v) -> bool:
	return not (v is bool) and (v is int or v is float) and is_finite(float(v)) and float(v) > 0.0

## 消耗品效果的显示文字(已翻译): "Restores 30% of HP MAX · Removes all ailments"。
## cure / learn 指的东西不在表里(读配置的时候已经报过)的那一句不写
static func describe_effect(effect: Dictionary) -> String:
	ensure_loaded()
	var parts: PackedStringArray = []
	if effect.has("hp"):
		parts.append(I18n.f("Restores %d HP", [roundi(effect["hp"])]))
	if effect.has("hp_pct"):
		parts.append(I18n.f("Restores %d%% of HP MAX", [roundi(effect["hp_pct"])]))
	if effect.has("mp"):
		parts.append(I18n.f("Restores %d MP", [roundi(effect["mp"])]))
	if effect.has("mp_pct"):
		parts.append(I18n.f("Restores %d%% of MP MAX", [roundi(effect["mp_pct"])]))
	if effect.has("expand"):
		parts.append(I18n.n("Expands the inventory by %d row", "Expands the inventory by %d rows", roundi(effect["expand"]), [roundi(effect["expand"])]))
	if effect.has("buff"):
		var b: Dictionary = effect["buff"]
		var what: PackedStringArray = []
		for key in b["stats"]:
			what.append("%s %s" % [I18n.t(stat_name(str(key))), format_stat(str(key), float(b["stats"][key]))])
		if b["armor"]:
			what.append(I18n.t("Super Armor"))
		if b.has("elements"):
			what.append(I18n.f("%s Attack", [element_names(b["elements"])]))   # 属性攻击(任务 82): Fire Attack
		for s in b.get("shield", []):
			# 护盾的名字 + 盾值 / 挡几下(任务 80) + 层数: "Magic Shield 300" / "Magic Shield 3 hits x2"
			var size := I18n.num(s.size_at(1))
			what.append(CharacterDB.shield_label(s.kind, "" if s.by_hits() else size, size if s.by_hits() else "", I18n.num(s.layer_count().at(1))))
		parts.append(I18n.f("%s for %d s", [" · ".join(what), roundi(b["time"])]))
	if effect.has("cure"):
		if str(effect["cure"]) == "all":
			parts.append(I18n.t("Removes all ailments"))
		elif AilmentDB.has(str(effect["cure"])):
			parts.append(I18n.f("Removes %s", [I18n.t(AilmentDB.ailment(str(effect["cure"])).display_name)]))
	if effect.has("immunity"):
		parts.append(I18n.f("Immune to ailments for %d s", [roundi(effect["immunity"])]))
	if effect.has("sp"):
		parts.append(I18n.f("Grants %d SP", [roundi(effect["sp"])]))
	if effect.has("learn") and SkillDB.skill(str(effect["learn"])) != null:
		parts.append(I18n.f("Learn %s Lv.1", [I18n.t(SkillDB.skill(str(effect["learn"])).display_name)]))
	if effect.get("reset_cooldowns", false):
		parts.append(I18n.t("Resets all skill cooldowns"))
	if effect.has("amplify"):
		parts.append(I18n.f("Red letter: %s", [stat_name(str(effect["amplify"]))]))   # 增幅书(任务 84): Red letter: Strength
	return " · ".join(parts)


## 一个套装(配置 items.json 的 sets, 格式见 ItemDB 的文件头): 只放数据; 穿够几件生效在 Inventory.stat_totals
class ItemSet:
	var id := ""
	var display_name := ""
	var desc := ""
	var technique: Dictionary = {}
	## 各档的效果, 按件数从少到多: [{"pieces": 穿够几件, "stats": 属性加成(键见 ItemDB.STAT_INFO)}]
	var bonuses: Array[Dictionary] = []
	## 属于这个套装的道具, 按配置里的顺序(读完道具以后才有)
	var items: Array[ItemDef] = []

	## 穿着 count 件时生效的各档(件数到了的都要, 累加), 按件数从少到多
	func active(count: int) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		for b in bonuses:
			if count >= int(b["pieces"]):
				out.append(b)
		return out
