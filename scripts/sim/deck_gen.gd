## 随机生成「像样」的卡和牌组，给模拟器用。
## 不是完全随机地往槽里塞符文（那样大部分会悬空），而是按语法拼：组 / 传递 / 触发段。
extends RefCounted


static func random_card(data, rng: RandomNumberGenerator) -> Dictionary:
	var cfg: Dictionary = data.run.card_gen
	var frame_ids: Array = data.frames.keys().filter(func(f): return f != "curse")
	var frame_id: String = frame_ids[rng.randi_range(0, frame_ids.size() - 1)]
	var slots: int = int(data.frames[frame_id].slots)
	var mods: Array = _ids(data, "modifier").filter(func(id): return id != "freq")
	var effects: Array = _ids(data, "effect")
	var triggers: Array = _ids(data, "trigger")
	var flows: Array = _ids(data, "flow")
	var runes: Array = []
	var left := slots
	var chunk := 0
	while left > 0:
		var roll := rng.randf() * 100.0
		var p_trig: float = float(cfg.trigger_chunk) if chunk > 0 else 0.0
		var p_flow: float = float(cfg.flow_chunk)
		if left >= 2 and roll < p_trig:
			# 触发段：[频次] 触发 + 效果（第一块不会是触发，保证打出时有事做）
			if left >= 3 and rng.randf() * 100.0 < float(cfg.freq_before_trigger):
				runes.append(_r(data, "freq", rng))
				left -= 1
			runes.append(_r(data, _pick(triggers, rng), rng))
			runes.append(_r(data, _pick(effects, rng), rng))
			left -= 2
		elif left >= 2 and roll < p_trig + p_flow:
			runes.append(_r(data, _pick(flows, rng), rng))
			runes.append(_r(data, _pick(mods, rng), rng))
			left -= 2
		else:
			var n_mods: int = rng.randi_range(0, min(int(cfg.max_mods_per_group), left - 1))
			for k in n_mods:
				runes.append(_r(data, _pick(mods, rng), rng))
			runes.append(_r(data, _pick(effects, rng), rng))
			left -= n_mods + 1
		chunk += 1
		if rng.randf() * 100.0 < float(cfg.stop_after_chunk):
			break   # 有时不填满，留空槽给玩家以后改
	return { "frame": frame_id, "runes": runes }


## 起始牌组 + n 张随机卡，起始牌组的符文随机升级 upgrades 次
static func mid_run_deck(data, rng: RandomNumberGenerator, n_cards: int, upgrades: int) -> Array:
	var deck: Array = data.starting_deck.duplicate(true)
	for i in n_cards:
		deck.append(random_card(data, rng))
	for i in upgrades:
		var c: Dictionary = deck[rng.randi_range(0, deck.size() - 1)]
		if c.runes.is_empty():
			continue
		var r: Dictionary = c.runes[rng.randi_range(0, c.runes.size() - 1)]
		r.level = int(r.level) + 1
	return deck


static func _ids(data, cat: String) -> Array:
	return data.rune_ids().filter(func(id): return data.runes[id].cat == cat)


static func _pick(arr: Array, rng: RandomNumberGenerator):
	return arr[rng.randi_range(0, arr.size() - 1)]


static func _r(data, id: String, rng: RandomNumberGenerator) -> Dictionary:
	var GameData = load("res://scripts/core/game_data.gd")
	return { "id": id, "level": int(GameData.weighted_pick(data.run.card_gen.level_weights, rng)) }


## 给随机卡起个名字：用效果符文的名字，比如「斩击·守护」
static func card_name(data, card: Dictionary) -> String:
	var names: Array = []
	for r in card.runes:
		var d: Dictionary = data.runes[r.id]
		if d.cat == "effect" and not names.has(d.name):
			names.append(d.name)
	if names.is_empty():
		return String(data.frames[card.frame].name) + "卡"
	return "·".join(names.slice(0, 2))
