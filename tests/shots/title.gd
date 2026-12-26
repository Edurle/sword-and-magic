extends "res://tests/capture_base.gd"
## 独立截图存档。展示第一次启动、混合名单、在第八格创建角色和满员时的长名字。

func _capture_title() -> void:
	var previous := SaveDB.slot
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = "1"
	var title: TitleScreen = load(TitleScreen.SCENE).instantiate()
	title.launches = false
	get_tree().root.add_child(title)
	I18n.set_locale("zh_CN")
	await _mouse_move(Vector2(35, 695))
	await _step(6)
	await _shot("118_opening")
	var heroes := [
		["warrioress", "莱娜", 18], ["sorceress", "塔莉娅", 14], ["archer", "青羽", 10], ["steamwright", "安珀", 8],
		["swordsman", "Caleb", 6], ["archer", "Robin", 12], ["sorceress", "Evangeline", 7], ["warrioress", "星落时分的最后一位旅人", 20]
	]
	for i in 4:
		_write_hero(i, heroes[i])
	SaveDB.slot = "1"
	title.refresh()
	await _step(4)
	await _shot("118_select")
	await _press("move_right")
	await _step(4)
	await _shot("118_mage")
	await _press("move_down")
	await _press("ui_accept")
	await _step(3)
	await _shot("118_confirm")
	await _press("ui_cancel")
	await _mouse_click(title.slot_card(7).get_global_rect().get_center())
	await _mouse_move(Vector2(35, 695))
	await _step(4)
	title.name_edit().text = "夜莺"
	title.name_edit().caret_column = 2
	await _step(3)
	await _shot("118_name")
	await _press("ui_accept")
	await _press("move_left")
	await _step(4)
	await _shot("118_class")
	await _press("ui_cancel")
	await _press("ui_cancel")
	for i in range(4, 8):
		_write_hero(i, heroes[i])
	title.refresh()
	await _step(4)
	await _shot("118_eight")
	I18n.set_locale("en")
	await _step(4)
	await _shot("118_en")
	title.queue_free()
	await get_tree().process_frame
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	SaveDB.slot = previous

func _write_hero(i: int, hero: Array) -> void:
	var data := _capture_save()
	data.player.merge({"class": hero[0], "name": hero[1], "level": hero[2], "exp": 15, "skills": {"sp": 150, "ranks": {}, "hotbar": []}}, true)
	SaveDB.slot = str(i + 1)
	SaveDB.write(data)
