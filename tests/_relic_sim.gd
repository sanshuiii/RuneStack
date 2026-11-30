extends SceneTree
## 单件遗物强度：开局就带着它跑 N 局，和不带的基线比通关率、平均层数
func _init():
	var data = load("res://scripts/core/game_data.gd").load_all()
	var AR = load("res://scripts/sim/auto_run.gd")
	var n := 40
	var args := OS.get_cmdline_user_args()
	var ids: Array = [""] + data.relics.relics.keys()
	if args.size() > 0:
		ids = [""] + Array(args)
	for id in ids:
		var wins := 0
		var floors := 0
		var got := 0
		for sd in n:
			var r = AR.play(data, 1000 + sd, [] if id == "" else [id])
			if r.result == "win": wins += 1
			floors += r.history.size()
			got += r.relics.size()
		var name: String = "（基线）" if id == "" else data.relic_def(id).name
		print("%s\t%s\t通关 %d/%d\t平均层 %.1f\t平均遗物 %.1f" % [id, name, wins, n, floors / float(n), got / float(n)])
	quit()
