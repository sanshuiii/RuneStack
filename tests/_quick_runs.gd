extends SceneTree
## 快速跑 40 局看通关率。可以临时改 config：-- codex_charge=0 codex_passive_load=3
func _init():
	var data = load("res://scripts/core/game_data.gd").load_all()
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=")
		data.config[kv[0]] = JSON.parse_string(kv[1])
	var AR = load("res://scripts/sim/auto_run.gd")
	var wins := 0
	var floors := 0
	var n := 40
	for sd in n:
		var r = AR.play(data, 1000 + sd)
		if r.result == "win": wins += 1
		floors += r.history.size()
	print("clear %d/%d  avg floor %.1f" % [wins, n, floors / float(n)])
	quit()
