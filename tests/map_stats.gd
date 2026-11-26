## 统计地图和奖励卡的实际分布（生成 2000 张地图、3000 张奖励卡）：
##   godot --headless --script res://tests/map_stats.gd
## 结果写入 map_stats.json，数据页会读它。
extends SceneTree

const GameData = preload("res://scripts/core/game_data.gd")
const RunMap = preload("res://scripts/core/run_map.gd")
const DeckGen = preload("res://scripts/sim/deck_gen.gd")
const RP = preload("res://scripts/core/rune_program.gd")


func _init() -> void:
	var data = GameData.load_all()
	var floors: int = int(data.run.map.floors)
	var per_floor: Array = []
	for f in floors:
		per_floor.append({ "nodes": 0.0, "types": {} })
	var maps := 2000
	for i in maps:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var m := RunMap.generate(rng, data.run.map)
		for id in m.nodes:
			var n: Dictionary = m.nodes[id]
			if id == "boss":
				continue
			var pf: Dictionary = per_floor[n.floor]
			pf.nodes += 1
			pf.types[n.type] = pf.types.get(n.type, 0) + 1
	for pf in per_floor:
		var total: float = pf.nodes
		for t in pf.types:
			pf.types[t] = pf.types[t] / total
		pf.nodes = total / maps

	var cards := 3000
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 1
	var runes_total := 0.0
	var with_trigger := 0
	var with_flow := 0
	var empty_play := 0
	var levels := {}
	for i in cards:
		var c: Dictionary = DeckGen.random_card(data, rng2)
		runes_total += c.runes.size()
		var has_t := false
		var has_f := false
		for r in c.runes:
			var cat: String = data.runes[r.id].cat
			has_t = has_t or cat == "trigger"
			has_f = has_f or cat == "flow"
			levels[str(r.level)] = levels.get(str(r.level), 0) + 1
		if has_t: with_trigger += 1
		if has_f: with_flow += 1
		var prog := RP.compile(data, c.runes)
		if prog.segments[0].items.filter(func(it): return it.type == "group").is_empty():
			empty_play += 1
	var out := {
		"maps": maps, "per_floor": per_floor,
		"cards": cards, "avg_runes": runes_total / cards,
		"with_trigger": with_trigger / float(cards), "with_flow": with_flow / float(cards),
		"empty_play_before_reroll": empty_play / float(cards),
	}
	var f := FileAccess.open("res://map_stats.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "  "))
	f.close()
	print(JSON.stringify(out))
	quit()
