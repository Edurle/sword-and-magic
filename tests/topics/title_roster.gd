extends "res://tests/harness.gd"
## 名单展示与实际存档一致。用真实的双击事件覆盖快速进入和弹窗后的输入隔离。

func _test_title_roster() -> void:
	var previous := I18n.current()
	I18n.set_locale("zh_CN")
	for i in JobDB.slots():
		SaveDB.slot = str(i + 1)
		SaveDB.erase()
	var hero := _sample_save()
	hero.player.name = "星落时分的最后一位旅人"
	hero.player["class"] = "warrioress"
	hero.player.skills = {"sp": 150, "ranks": {}, "hotbar": []}
	SaveDB.slot = "8"
	SaveDB.write(hero)
	SaveDB.slot = "1"
	var title := await _spawn_title()
	var played: Array[String] = []
	title.play_requested.connect(func() -> void: played.append(SaveDB.slot))
	var panel := TitleArt.PANEL
	_check(title.title_text() == "剑与魔法" and title._count.text == "1 / 8" and title._hero_name.text == ""
		and title._detail.text == I18n.t("Create a character to start playing."), "ROSTER: count characters rather than current slot on an empty selection")
	var point := title.slot_card(7).get_global_rect().get_center()
	await _mouse_click(point)
	await _step(3)
	_check(played.is_empty() and title._hero_name.text == hero.player.name and title._count.text == "1 / 8"
		and title.slot_name_text() == hero.player.name and title._card_name[7].text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS and title.slot_card(7).get_global_rect().encloses(title._card_name[7].get_global_rect()),
		"ROSTER: the full name is on stage while a long card name stays inside slot eight")
	var last := title.slot_card(7).get_global_rect()
	var start := title.start_button().get_global_rect()
	var detail := title._detail.get_global_rect()
	var actions := title.quit_button().get_global_rect()
	_check(panel.encloses(last) and last.end.y <= detail.position.y and detail.end.y <= start.position.y and start.end.y <= actions.position.y
		and title.delete_button().get_global_rect().end.x < actions.position.x and panel.encloses(actions),
		"ROSTER: last row, progress, start and destructive action have separate space")
	await _second_click(point)
	_check(played == ["8"] and not title.create_open() and SaveDB.slot == "8", "ROSTER: double-click starts the chosen save exactly once")
	await _mouse_click(title.delete_button().get_global_rect().get_center())
	await _step(2)
	_check(title.confirm_open() and title.confirm_line_text().begins_with(hero.player.name), "ROSTER: confirm the full name and level before deletion")
	await _second_click(point)
	_check(played == ["8"] and title.confirm_open() and SaveDB.exists(), "ROSTER: the confirmation blocks double-clicks on cards")
	await _press("ui_cancel")
	await _press("switch_language")
	_check(title.title_text() == "Sword and Magic" and title._hero_name.text == hero.player.name and title.slot() == 7,
		"ROSTER: language can change without losing the name or slot")
	await _press("move_left")
	await _mouse_click(title.slot_card(6).get_global_rect().get_center())
	_check(title.create_step() == 1 and played == ["8"] and title._hero_name.text == "" and not title.delete_button().visible,
		"ROSTER: an empty slot enters naming with no stale character or delete action")
	await _press("ui_cancel")
	_check(TitleArt.actor("warrioress").get("sheet") == "warrioress" and TitleArt.actor("blade_saint").get("sheet") == "knight"
		and TitleArt.actor("unknown").is_empty(), "ROSTER: use class art, including advanced classes and a missing-art fallback")
	title.queue_free()
	await get_tree().process_frame
	SaveDB.slot = "8"
	SaveDB.erase()
	SaveDB.slot = "1"
	I18n.set_locale(previous)

func _second_click(point: Vector2) -> void:
	await _mouse_move(point)
	var event := InputEventMouseButton.new()
	event.position = _to_window(point)
	event.global_position = event.position
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.pressed = true
	event.double_click = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	await _mouse_up(point)
