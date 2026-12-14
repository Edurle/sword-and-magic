class_name PictureBoundsProvider
extends BoundsProvider
## 一张图的画面的包围盒(任务 65): PictureAnim.rest_bounds——图里非透明的那一块, 按图的放大 / 挪动算到实体的 Visual 里, 转身跟着镜像、
## 悬空的(fly)抬高它现在悬的高度(任务 76: 被打倒 / 死了掉到地上之后就是 0, 见 PictureAnim.lift_now)。
## 不跟着姿势走(呼吸 / 蹦跳 / 挥击 / 倒下的挪动和转动都不算): 受击框不因为画面在晃而抖。
## 图读不出来时退回 fallback_rect。配置里写了 bounds 的一直用那一块(fixed_rect): 不变的受击框。
## 出招中冻在出招那一刻、倒地时不比倒下之前矮, 这两条老规矩在 Entity._update_bounds, 这里不管

## 量的是谁的图(PictureAnim); null = 图没了, 用默认的那块
var picture: PictureAnim = null
## 配置里的 bounds: 宽高都 > 0 时一直用它; 空 = 跟着图走
var fixed_rect := Rect2()

func get_space_node() -> Node2D:
	return get_parent() as Node2D

func get_local_rect() -> Rect2:
	if fixed_rect.size.x > 0.0 and fixed_rect.size.y > 0.0:
		# 配置里是朝右时的样子: 朝左时以脚底为轴镜像
		return Rect2(-fixed_rect.end.x, fixed_rect.position.y, fixed_rect.size.x, fixed_rect.size.y) if picture != null and picture.is_flipped() else fixed_rect
	if picture == null:
		return fallback_rect
	var r := picture.rest_bounds()
	return r if r.size.x > 0.0 and r.size.y > 0.0 else fallback_rect
