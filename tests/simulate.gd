## 平衡模拟器：让 AI 自动打几千局，输出各遭遇的胜率和各符文的强度。运行方式：
##   godot --headless --script res://tests/simulate.gd -- [每项局数，默认 100] [报告路径，默认 res://sim_report.json]
## 原则：用数据调平衡，而不是凭感觉。改完数值跑一遍，看哪项偏离目标。
extends SceneTree

const GameData = preload("res://scripts/core/game_data.gd")
const Battle = preload("res://scripts/core/battle.gd")
const AI = preload("res://scripts/sim/ai_player.gd")
const DeckGen = preload("res://scripts/sim/deck_gen.gd")
const AutoRun = preload("res://scripts/sim/auto_run.gd")

## 平衡目标：起始牌组打普通怪应该稳赢；中期牌组（+6 张、升级 6 次）打精英和 Boss 有挑战
const TARGETS := {
	"normal": { "start_win": [0.85, 1.0], "start_hp_lost": [6, 20] },
	"elite":  { "start_win": [0.15, 0.55], "mid_win": [0.6, 0.9] },
	"boss":   { "start_win": [0.0, 0.15], "mid_win": [0.4, 0.75] },
}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 100
	var out_path: String = args[1] if args.size() > 1 else "res://sim_report.json"
	var data = GameData.load_all()
	var t0 := Time.get_ticks_msec()
	var report := { "runs_per_cell": n, "encounters": {}, "runes": {}, "frames": {} }

	print("== 遭遇战（起始牌组 / 中期牌组）==")
	for enc_id in data.encounter_ids():
		var enc: Dictionary = data.enemies.encounters[enc_id]
		var start := _run_many(data, enc_id, n, 0, 0, 1000)
		var mid := _run_many(data, enc_id, n, 6, 6, 5000)
		report.encounters[enc_id] = { "name": enc.name, "tier": enc.tier, "start": start, "mid": mid }
		print("%-14s %-7s 起始 胜率 %3d%% 掉血 %4.1f 回合 %4.1f | 中期 胜率 %3d%% 掉血 %4.1f 回合 %4.1f 反噬 %.1f" % [
			enc.name, enc.tier, int(start.win * 100), start.hp_lost, start.turns,
			int(mid.win * 100), mid.hp_lost, mid.turns, mid.backlash])

	print("\n== 整局（AI 自动选路、拿奖励、休息）==")
	report.full_run = _full_runs(data, n)
	print("通关率 %d%%  平均走到第 %.1f 层  通关时平均剩余生命 %.1f  死在：%s" % [
		int(report.full_run.win * 100), report.full_run.avg_floor, report.full_run.hp_left_on_win, str(report.full_run.death_by_type)])

	print("\n== 符文强度（随机中期牌组 vs 全部遭遇，有它 vs 没它的得分差）==")
	var rstats := _rune_study(data, n * 6)
	report.runes = rstats.runes
	report.frames = rstats.frames
	var ids: Array = rstats.runes.keys()
	ids.sort_custom(func(a, b): return rstats.runes[a].delta > rstats.runes[b].delta)
	for id in ids:
		var s: Dictionary = rstats.runes[id]
		print("%-6s %-9s 出现 %4d 局  得分差 %+.3f" % [data.runes[id].name, data.runes[id].cat, s.count, s.delta])
	var fids: Array = rstats.frames.keys()
	fids.sort_custom(func(a, b): return rstats.frames[a].delta > rstats.frames[b].delta)
	print("")
	for id in fids:
		var s: Dictionary = rstats.frames[id]
		print("卡框 %-4s 出现 %4d 局  得分差 %+.3f" % [data.frames[id].name, s.count, s.delta])

	report.seconds = (Time.get_ticks_msec() - t0) / 1000.0
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print("\n用时 %.1f 秒，报告写入 %s" % [report.seconds, out_path])
	quit()


func _run_many(data, enc_id: String, n: int, extra_cards: int, upgrades: int, seed_base: int) -> Dictionary:
	var wins := 0
	var hp_lost := 0.0
	var turns := 0.0
	var backlash := 0.0
	for i in n:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_base + i
		var deck: Array = [] if extra_cards == 0 and upgrades == 0 else DeckGen.mid_run_deck(data, rng, extra_cards, upgrades)
		var b = Battle.new()
		b.quiet = true
		b.setup(data, enc_id, deck, seed_base + i)
		AI.play_battle(b)
		if b.result == "win":
			wins += 1
			hp_lost += b.player.max_hp - b.player.hp
		turns += b.turn
		backlash += b.backlash_count
	return {
		"win": wins / float(n),
		"hp_lost": hp_lost / max(1, wins),
		"turns": turns / n,
		"backlash": backlash / n,
	}


## 随机中期牌组打随机遭遇。得分 = 赢了 0.5 + 剩余血量比例×0.5，输了 0。
## 一个符文的「得分差」= 含它的牌组平均得分 - 不含它的平均得分。正数越大越强。
func _rune_study(data, n: int) -> Dictionary:
	var enc_ids: Array = data.encounter_ids()
	var per_rune := {}
	var per_frame := {}
	var all_scores: Array = []
	var rows: Array = []
	for i in n:
		var rng := RandomNumberGenerator.new()
		rng.seed = 90000 + i
		var deck: Array = DeckGen.mid_run_deck(data, rng, 6, 6)
		var enc_id: String = enc_ids[i % enc_ids.size()]
		var b = Battle.new()
		b.quiet = true
		b.setup(data, enc_id, deck, 90000 + i)
		AI.play_battle(b)
		var score := 0.0
		if b.result == "win":
			score = 0.5 + 0.5 * b.player.hp / float(b.player.max_hp)
		var present := {}
		var fpresent := {}
		for k in range(data.starting_deck.size(), deck.size()):
			fpresent[deck[k].frame] = true
			for r in deck[k].runes:
				present[r.id] = true
		rows.append({ "score": score, "runes": present, "frames": fpresent })
		all_scores.append(score)
	for id in data.rune_ids():
		per_rune[id] = _delta(rows, "runes", id)
	for id in data.frames.keys():
		if id != "curse":
			per_frame[id] = _delta(rows, "frames", id)
	return { "runes": per_rune, "frames": per_frame }


func _delta(rows: Array, key: String, id: String) -> Dictionary:
	var with_sum := 0.0
	var with_n := 0
	var without_sum := 0.0
	var without_n := 0
	for row in rows:
		if row[key].has(id):
			with_sum += row.score
			with_n += 1
		else:
			without_sum += row.score
			without_n += 1
	var d := 0.0
	if with_n > 0 and without_n > 0:
		d = with_sum / with_n - without_sum / without_n
	return { "count": with_n, "delta": d }


func _full_runs(data, n: int) -> Dictionary:
	var wins := 0
	var floors := 0.0
	var hp_left := 0.0
	var deaths := {}
	for i in n:
		var run = AutoRun.play(data, 70000 + i)
		var f: int = run.node(run.current).floor if run.current != "" else 0
		floors += f
		if run.result == "win":
			wins += 1
			hp_left += run.hp
		else:
			var t: String = run.node(run.current).type
			deaths[t] = deaths.get(t, 0) + 1
	return { "win": wins / float(n), "avg_floor": floors / n, "hp_left_on_win": hp_left / max(1, wins), "death_by_type": deaths }
