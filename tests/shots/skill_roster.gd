extends "res://tests/capture_base.gd"

## 选角后的实际技能树。每位角色都从空存档开始。
func _capture_skill_roster() -> void:
	var dev := Game.dev_mode
	Game.dev_mode = false
	for job: String in ["archer", "warrioress", "steamwright", "sorceress", "swordsman"]:
		Game.new_class = job
		seed(1730)
		var main := await _spawn(true)
		I18n.set_locale("zh_CN")
		await _mouse_move(Vector2(1130, 620))
		await _step(165)
		await _press("toggle_skills")
		await _step(6)
		var ui: CanvasLayer = main.get_node("SkillUI")
		await _mouse_move(ui.bar_slot(0).get_global_rect().get_center())
		await _step(3)
		await _shot("111_" + job)
		await _drop(main)
	Game.dev_mode = dev
