class_name BoundsProvider
extends Node
## 可视内容的包围盒提供者。
## Entity 每帧调用 get_world_rect(), 把返回的矩形当作碰撞体(身体阻挡 + 受击判定); 出招中不调, 包围盒冻在出招那一刻(Entity._freeze_body)。
##
## 精灵图用 SpriteBoundsProvider。以后接入 Spine 时新建一个子类,
## 在 get_local_rect() 里返回骨骼当前帧的包围盒即可, Entity 与碰撞逻辑都不用改。

## target 为空或类型不支持时使用的固定矩形(Visual 局部坐标, 原点在脚底, y 向上为负)
@export var fallback_rect := Rect2(-66, -219, 132, 219)

## 可视内容所在节点(Sprite2D / AnimatedSprite2D / Spine 节点...)。
## 返回的局部矩形会经过这个节点的 transform, 所以翻转、缩放都会被自动处理。
func get_space_node() -> Node2D:
	return get_parent() as Node2D

## 可视内容在 space node 局部坐标系中的包围盒
func get_local_rect() -> Rect2:
	return fallback_rect

## 世界坐标包围盒
func get_world_rect() -> Rect2:
	var node := get_space_node()
	if node == null or not node.is_inside_tree():
		return Rect2()
	return node.get_global_transform() * get_local_rect()
