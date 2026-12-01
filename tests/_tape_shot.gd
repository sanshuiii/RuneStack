extends SceneTree
var out := "/tmp/claude-0/shots"
func _initialize() -> void:
	_run()
func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + n + ".png")
func _run() -> void:
	root.size = Vector2i(1280, 720)
	var ui = load("res://proto/tape/tape.tscn").instantiate()
	root.add_child(ui)
	for i in 20: await process_frame
	await create_timer(0.5).timeout
	await _snap("t1")
	var i: int = ui.battle.ihand.find("run2")
	if i < 0: i = 0
	ui.hover = i
	ui._draw_tape()
	await create_timer(0.3).timeout
	await _snap("t2")
	ui.hover = -1
	ui.battle.play_instr(i, 0)
	await create_timer(0.3).timeout
	await _snap("t3")
	quit()
