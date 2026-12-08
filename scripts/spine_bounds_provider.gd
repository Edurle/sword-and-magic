class_name SpineBoundsProvider
extends BoundsProvider
## Spine 骨骼动画的包围盒(任务 53): 骨架上现在挂着的图的外包矩形, 换算到实体的 Visual 里(SpineAnim.raw_bounds: 朝向翻转 / 放大 / 挪位置都算上)。
## 一个图都没挂时(量出来是空的)退回 fallback_rect。
## 配置里写了 bounds 的一直用那一块(fixed_rect): 不变的受击框——武器 / 光效伸出去不算身体。
## 出招中冻在出招那一刻、倒地时不比倒下之前矮, 这两条老规矩在 Entity._update_bounds, 这里不管

## 量的是谁的骨架(SpineAnim); null = 骨架没了(换回了精灵图), 用默认的那块
var spine: SpineAnim = null
## 配置里的 bounds: 宽高都 > 0 时一直用它; 空 = 跟着骨架走
var fixed_rect := Rect2()

func get_space_node() -> Node2D:
	return get_parent() as Node2D

func get_local_rect() -> Rect2:
	if fixed_rect.size.x > 0.0 and fixed_rect.size.y > 0.0:
		return fixed_rect
	if spine == null:
		return fallback_rect
	var r := spine.raw_bounds()
	return r if r.size.x > 0.0 and r.size.y > 0.0 else fallback_rect
