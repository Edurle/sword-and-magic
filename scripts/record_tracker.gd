class_name RecordTracker
extends Control
## 固定在小地图和连击数之间。只提示自己在地图上选中的一项，通关后立即收起。
var _caption := ""
var _value := ""
var _tint := RecordBoard.PALE

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(218,40)
	hide()

func sync(run: RunLog, anchor: Vector2, covers: Array[Rect2], hidden: bool) -> void:
	visible = false
	if hidden or run == null or run.finished() or run.tracked == "":
		return
	position = (anchor-Vector2(size.x,0)).round()
	for rect in covers:
		if get_global_rect().intersects(rect):
			return
	visible = true
	var key := run.tracked
	var goal := PersonalRecords.progress(run,key)
	var title := I18n.t(PersonalRecords.TITLES[key])
	var failed := key == "flawless" and run.rating.injured
	var done := PersonalRecords.completed(run,key)
	if key in PersonalRecords.STATS:
		title = I18n.t("Best mark")+"  "+PersonalRecords.display(key,run.previous[key])
		if key == "time":
			failed = not done
			done = false
	var color := RecordBoard.RED if failed else RecordBoard.TEAL if done else RecordBoard.PALE
	if _value != goal or _caption != title or _tint != color:
		_value = goal
		_caption = title
		_tint = color
		queue_redraw()

func _draw() -> void:
	var shape := BattleTrim.bevel(Rect2(1,1,size.x-2,size.y-2),7)
	draw_colored_polygon(shape,Color("191322f2"))
	BattleTrim.line(self,shape,Color(RecordBoard.GOLD,0.65),1.2)
	draw_rect(Rect2(8,11,3,18),_tint)
	BattleTrim.text(self,Rect2(18,4,104,32),_caption,14,RecordBoard.GOLD,HORIZONTAL_ALIGNMENT_LEFT)
	BattleTrim.text(self,Rect2(123,4,84,32),_value,16,_tint,HORIZONTAL_ALIGNMENT_RIGHT)
