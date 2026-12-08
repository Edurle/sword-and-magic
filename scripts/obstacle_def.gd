class_name ObstacleDef
extends RefCounted
## 障碍物表(data/obstacles.json)里的一种, 由 ObstacleDB 读进来。只放数据, 不依赖场景节点。
## 地牢的房间里摆哪几种障碍由地牢的配置说(WorldDB 的 obstacles), 这里是每一种的样子: 占地多大、画面是什么。

var id := ""
## 画面(Art.parse 整理过的 visual); 空 = 程序画的方块(用下面的颜色)
var visual: Dictionary = {}
## 脚底占地(宽 × 纵深): 挡路用的(登记方式同 Obstacle)。画面的底边中点对在占地区域底边的中点上
var size := Vector2(263, 80)
## 方块在屏幕上的视觉高度(有画面时用不上)
var height := 132.0
## 方块顶面 / 正面的颜色(有画面时用不上)
var top := Color("707789")
var front := Color("414656")
