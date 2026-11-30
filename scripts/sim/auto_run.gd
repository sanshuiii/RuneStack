## 让 AI 自动打完整局：选路、战斗、拿奖励、休息。给测试和模拟器用。
## 选路策略很简单：血量低于一半时优先休息，否则优先战斗和精英（拿奖励变强）。
extends RefCounted

const RunState = preload("res://scripts/core/run_state.gd")
const Battle = preload("res://scripts/core/battle.gd")
const AI = preload("res://scripts/sim/ai_player.gd")


## start_relics：开局就带着这些遗物（模拟器测单件遗物强度用）
static func play(data, seed_value: int, start_relics: Array = []) -> RefCounted:
	var run = RunState.new()
	run.start(data, seed_value)
	for id in start_relics:
		run.add_relic(id)
	var guard := 0
	while run.result == "" and guard < 40:
		guard += 1
		var opts: Array = run.choices()
		var id: String = _pick_node(run, opts)
		var type: String = run.enter(id)
		match type:
			"combat", "elite", "boss":
				var b = Battle.new()
				b.quiet = true
				b.setup(data, run.encounter_for(id), run.deck, seed_value * 100 + guard, run.hp, run.codex, run.relics)
				AI.play_battle(b)
				run.after_battle(b.result, b.player.hp, { "turns": b.turn, "backlash": b.backlash_count })
				if run.result == "":
					_take_reward(run)
			"treasure":
				_take_reward(run)
			"shop":
				_shop(run)
			"event":
				var opt: int = 0 if run.can_choose(0) and run.hp > run.max_hp * 0.5 else run.current_event().options.size() - 1
				if not run.can_choose(opt):
					opt = run.current_event().options.size() - 1
				var res: Dictionary = run.choose_event(opt)
				if res.fight:
					var b = Battle.new()
					b.quiet = true
					b.setup(data, run.encounter_for(id), run.deck, seed_value * 100 + guard, run.hp, run.codex, run.relics)
					AI.play_battle(b)
					run.after_battle(b.result, b.player.hp, { "turns": b.turn, "backlash": b.backlash_count })
					if run.result == "":
						_take_reward(run)
			"rest":
				if run.hp < run.max_hp * 0.7:
					run.rest_heal()
				elif run.smallest_codex() >= 0:
					run.expand_codex(run.smallest_codex())
					_auto_socket(run)
				elif _empty_card(run) >= 0 and run.can_remove_card():
					run.remove_card(_empty_card(run))
				else:
					var cands: Array = run.upgrade_candidates()
					if not cands.is_empty():
						run.upgrade_card(cands[0])
	return run


static func _pick_node(run, opts: Array) -> String:
	var low: bool = run.hp < run.max_hp * 0.5
	var best: String = opts[0]
	var best_score := -999.0
	for id in opts:
		var t: String = run.node(id).type
		var sc := 0.0
		match t:
			"rest": sc = 5.0 if low else 1.0
			"elite": sc = -3.0 if low else 2.0
			"combat": sc = 1.0 if low else 3.0
			"treasure": sc = 4.0
			"shop": sc = 3.5 if run.gold >= 60 else 0.5
			"event": sc = 2.0
			"boss": sc = 0.0
		if sc > best_score:
			best_score = sc
			best = id
	return best


## 拿奖励并自动镶嵌（很笨的策略：效果放进有空槽的法典卡末尾，修饰插在第一个效果前，其余留在背包）
## 预制卡按稀有度挑（稀有 > 罕见 > 普通）
static func _take_reward(run) -> void:
	var opts: Array = run.reward_options()
	if not opts.is_empty():
		var rank := { "rare": 3, "uncommon": 2, "common": 1 }
		var best: Dictionary = opts[0]
		for o in opts:
			if o.type == "card" and best.type == "card" and int(rank.get(o.card.rarity, 0)) > int(rank.get(best.card.rarity, 0)):
				best = o
			if o.type == "relic" and best.type == "relic" and int(rank.get(run.data.relic_def(o.relic).rarity, 0)) > int(rank.get(run.data.relic_def(best.relic).rarity, 0)):
				best = o
		run.take(best)
	var extra = run.bonus_rune()
	if extra != null:
		run.rune_bag.append(extra)
	_auto_socket(run)


## 商店：先花钱烧掉空卡，再买得起的效果/修饰符文（便宜的优先）
static func _shop(run) -> void:
	var e: int = _empty_card(run)
	if e >= 0 and run.gold >= run.remove_price():
		run.buy_remove(e)
	var idx: Array = range(run.shop.size())
	idx.sort_custom(func(a, b): return int(run.shop[a].price) < int(run.shop[b].price))
	for i in idx:
		var item: Dictionary = run.shop[i]
		if item.type == "rune" and run.data.runes[item.rune.id].cat in ["effect", "modifier"]:
			run.buy(i)
		elif item.type == "relic":
			run.buy(i)
	_auto_socket(run)


static func _auto_socket(run) -> void:
	var i := 0
	while i < run.rune_bag.size():
		var r: Dictionary = run.rune_bag[i]
		var cat: String = run.data.runes[r.id].cat
		var placed := false
		if cat == "effect" or cat == "modifier":
			for ci in run.codex.size():
				if run.free_slots(ci) <= 0:
					continue
				var runes: Array = run.codex[ci].runes
				if cat == "effect":
					placed = run.socket(ci, i, -1)
				else:
					var pos := -1
					for k in runes.size():
						if run.data.runes[runes[k].id].cat == "effect":
							pos = k
							break
					if pos >= 0:
						placed = run.socket(ci, i, pos)
				if placed:
					break
		if not placed:
			i += 1


## 牌组里最该烧的卡：诅咒
static func _empty_card(run) -> int:
	for i in run.deck.size():
		if run.deck[i].frame == "curse" or run.deck[i].runes.is_empty():
			return i
	return -1
