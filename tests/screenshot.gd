## 截图工具：自动走一遍地图 → 战斗 → 奖励 → 编程台，把每个界面存成 PNG。
## 用法：godot --path . --resolution 1280x720 --script res://tests/screenshot.gd -- <输出文件夹>
extends SceneTree

var out := "user://shots"
var ui

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	_run()

func _wait(n := 10) -> void:
	for i in n:
		await process_frame

func _shot(name: String) -> void:
	await create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)

func _run() -> void:
	root.size = Vector2i(1280, 720)
	ui = load("res://scenes/run.tscn").instantiate()
	root.add_child(ui)
	await _wait(5)
	if ui.title_layer != null:
		await _shot("00_title")
		ui._title_start()
		await create_timer(0.6).timeout
	if ui.has_method("_show_tutorial"):
		await _shot("0_tutorial")
		ui._hide_overlay()
	await _shot("1_map")
	var first: String = ui.run.choices()[0]
	ui._on_node(first)
	await create_timer(0.6).timeout
	var b = ui.battle_ui
	await _shot("2_battle")
	# 悬停第一张卡
	if b.has_method("_debug_hover"):
		b._debug_hover(0)
	await _shot("3_battle_hover")
	print("preview ", b.preview_panel.visible, " ", b.preview_panel.position, " ", b.preview_panel.size, " hovered ", b.hovered_card)
	# 打出能打的牌
	for k in 3:
		for i in b.battle.hand.size():
			if b.battle.can_play(i):
				b.battle.play_card(i, b.target_index)
				break
	await _wait(30)
	await _shot("4_battle_played")
	b.battle.end_turn()
	await _wait(30)
	await _shot("5_battle_turn2")
	b._show_pile("draw_pile")
	await _shot("5b_draw_pile")
	b._close_pile()
	# 直接把敌人打死看胜利和奖励
	for e in b.battle.enemies:
		e.hp = 0
	b.battle._check_result()
	b.battle.changed.emit()
	await _shot("6_win")
	b.finished.emit("win", b.battle.player.hp)
	await create_timer(0.6).timeout
	await _shot("7_reward")
	ui._hide_overlay()
	ui._show_workshop()
	await _shot("8_workshop")
	ui._show_rest()
	await _shot("9_rest")
	quit()
