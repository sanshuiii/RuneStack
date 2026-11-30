## 一局游戏的状态：地图、当前位置、生命、牌组。战斗之间只靠它传递信息。
## 和 battle.gd 一样完全不涉及界面，所以模拟器也能用它自动打完整局。
extends RefCounted

const RunMap = preload("res://scripts/core/run_map.gd")
const DeckGen = preload("res://scripts/sim/deck_gen.gd")
const RP = preload("res://scripts/core/rune_program.gd")

const TYPE_NAME := { "combat": "战斗", "elite": "精英", "rest": "休息", "treasure": "宝箱", "shop": "商店", "event": "事件", "boss": "Boss" }

var data
var rng := RandomNumberGenerator.new()
var map: Dictionary
var current := ""      # 当前所在节点 id，"" 表示还没出发
var visited: Array = []
var hp := 0
var max_hp := 0
var deck: Array = []   # 预制卡字典，和 starting_deck.json 同格式；符文固定，不能改
var codex: Array = []  # 法典卡字典 { name, frame: "codex", slots, runes }；编程台只改它们
var rune_bag: Array = []   # 还没镶进法典卡的符文 { id, level }
var relics: Array = []     # 遗物 id（data/relics.json）
var result := ""       # "" 进行中 / "win" 通关 / "lose"
var battles_won := 0
var history: Array = []   # 每走一个节点记一条：楼层、类型、遭遇、战果、奖励……（存进游玩记录）
var started_at := ""
var gold := 0
var last_gold_gain := 0     # 上一场战斗拿到的金币（给界面显示）
var shop: Array = []        # 当前商店的货架：{ type: rune/frame, rune|frame, price, sold }
var removes_bought := 0     # 在商店烧过几次牌（每次涨价）
var event_id := ""          # 当前事件节点抽到的事件
var events_seen: Array = []
var event_unsocket := false # 事件「废弃的工坊」：本节点允许拆符文
var bonus_notes: Array = [] # 精英战的额外奖励（法典扩槽 / 新法典），给奖励界面显示


func start(p_data, seed_value: int = -1) -> void:
	data = p_data
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	map = RunMap.generate(rng, data.run.map)
	current = ""
	visited = []
	max_hp = int(data.config.player_hp)
	hp = max_hp
	deck = data.starting_deck.duplicate(true)
	codex = [data.run.codex.start.duplicate(true)]
	rune_bag = []
	relics = []
	bonus_notes = []
	result = ""
	battles_won = 0
	history = []
	gold = int(data.run.gold.start)
	shop = []
	removes_bought = 0
	event_id = ""
	events_seen = []
	event_unsocket = false
	started_at = Time.get_datetime_string_from_system().replace(":", "-")


## 现在可以走到哪些节点
func choices() -> Array:
	if result != "":
		return []
	if current == "":
		return RunMap.start_nodes(map)
	return map.nodes[current].next


func node(id: String) -> Dictionary:
	return map.nodes[id]


func enter(id: String) -> String:
	assert(choices().has(id), "不能走到这个节点：" + id)
	current = id
	visited.append(id)
	history.append({ "floor": int(map.nodes[id].floor) + 1, "type": TYPE_NAME[map.nodes[id].type], "hp_before": hp })
	shop = []
	event_id = ""
	event_unsocket = false
	last_gold_gain = 0
	if map.nodes[id].type == "treasure":
		var span: Array = data.run.gold.get("treasure", [0, 0])
		last_gold_gain = rng.randi_range(int(span[0]), int(span[1]))
		gold += last_gold_gain
		_note("gold", "+%d" % last_gold_gain)
	match map.nodes[id].type:
		"shop": _make_shop()
		"event": _pick_event()
	return map.nodes[id].type


## 这个节点打哪场遭遇战：前几层只出简单的普通战
func encounter_for(id: String) -> String:
	var n: Dictionary = map.nodes[id]
	var pool: Array = []
	for enc_id in data.encounter_ids():
		var enc: Dictionary = data.enemies.encounters[enc_id]
		match n.type:
			"combat", "event":
				var easy: bool = int(n.floor) + 1 <= int(data.run.encounters.easy_until_floor)
				if enc.tier == "normal" and (not easy or enc_id in data.run.encounters.easy_pool):
					pool.append(enc_id)
			"elite":
				if enc.tier == "elite":
					pool.append(enc_id)
			"boss":
				if enc.tier == "boss":
					pool.append(enc_id)
	var enc_id: String = pool[rng.randi_range(0, pool.size() - 1)]
	_note("encounter", data.enemies.encounters[enc_id].name)
	return enc_id


func after_battle(battle_result: String, hp_left: int, stats: Dictionary = {}) -> void:
	_note("result", "胜" if battle_result == "win" else "败")
	_note("hp_lost", hp - hp_left)
	for k in stats:
		_note(k, stats[k])
	hp = hp_left
	if battle_result != "win":
		result = "lose"
		return
	battles_won += 1
	if map.nodes[current].type == "boss":
		result = "win"
		return
	var key: String = "event_fight" if map.nodes[current].type == "event" else map.nodes[current].type
	var span: Array = data.run.gold.get(key, [0, 0])
	last_gold_gain = rng.randi_range(int(span[0]), int(span[1]))
	gold += last_gold_gain
	_note("gold", "+%d" % last_gold_gain)
	_codex_bonus()
	_relic_drop()


## 精英必掉遗物（不选）
func _relic_drop() -> void:
	var cfg: Dictionary = data.run.reward.get(_reward_type(), {})
	for i in int(cfg.get("relic_drop", 0)):
		var id := random_relic(data.run.relic_pool.elite)
		if id != "":
			add_relic(id)
			bonus_notes.append("得到遗物：「%s」" % data.relic_def(id).name)


func add_relic(id: String) -> void:
	if not relics.has(id):
		relics.append(id)
		_note_list("relic", data.relic_def(id).name)


## 按稀有度权重抽一件还没有的遗物。cluster 不为空时只从这个簇里抽；抽不到返回 ""
func random_relic(weights: Dictionary, avoid: Array = [], cluster := "") -> String:
	var GameData = load("res://scripts/core/game_data.gd")
	var all: Dictionary = data.relics.relics
	for attempt in 30:
		var rar: String = GameData.weighted_pick(weights, rng)
		var pool: Array = all.keys().filter(func(k): return all[k].rarity == rar and not relics.has(k) and not avoid.has(k) and (cluster == "" or all[k].cluster == cluster))
		if not pool.is_empty():
			return pool[rng.randi_range(0, pool.size() - 1)]
	var rest: Array = all.keys().filter(func(k): return weights.has(all[k].rarity) and not relics.has(k) and not avoid.has(k) and (cluster == "" or all[k].cluster == cluster))
	return "" if rest.is_empty() else rest[rng.randi_range(0, rest.size() - 1)]


## 你的符文主要属于哪些簇（宝箱的掉落偏向用）
func deck_clusters() -> Array:
	var map: Dictionary = data.run.relic_pool.get("rune_clusters", {})
	var count := {}
	for c in codex + deck:
		for r in c.runes:
			if map.has(r.id):
				count[map[r.id]] = int(count.get(map[r.id], 0)) + 1
	var out: Array = count.keys()
	out.sort_custom(func(a, b): return count[a] > count[b])
	return out


## 精英战的额外奖励：第一次送第二张法典卡，之后给槽位最少的法典卡 +1 槽
func _codex_bonus() -> void:
	bonus_notes = []
	var cfg: Dictionary = data.run.reward.get(_reward_type(), {})
	if cfg.get("unlock_codex", false) and codex.size() < 2 and codex.size() < int(data.run.codex.max_codex):
		codex.append(data.run.codex.second.duplicate(true))
		bonus_notes.append("得到第二张法典卡：「%s」" % codex[-1].name)
		_note("codex", codex[-1].name)
		return
	for i in int(cfg.get("codex_slot", 0)):
		var ci := smallest_codex()
		if ci >= 0:
			expand_codex(ci)
			bonus_notes.append("「%s」+1 槽（现在 %d 槽）" % [codex[ci].name, int(codex[ci].slots)])


## 槽位最少、还能扩的法典卡；都满了返回 -1
func smallest_codex() -> int:
	var best := -1
	for i in codex.size():
		if int(codex[i].slots) >= int(data.run.codex.max_slots):
			continue
		if best < 0 or int(codex[i].slots) < int(codex[best].slots):
			best = i
	return best


func can_expand(ci: int) -> bool:
	return ci >= 0 and ci < codex.size() and int(codex[ci].slots) < int(data.run.codex.max_slots)


func expand_codex(ci: int) -> bool:
	if not can_expand(ci):
		return false
	codex[ci].slots = int(codex[ci].slots) + 1
	_note_list("codex_slot", codex[ci].name)
	return true


## 奖励选项（见 run.json 的 reward）。每项是：
##   { "type": "rune", "rune": {id, level} }  符文，进背包
##   { "type": "card", "card": {...} }        预制卡，进牌组
## 宝箱另外白送一个符文，用 bonus_rune() 取。
## 事件里打的仗按普通战斗给奖励
func _reward_type() -> String:
	var t: String = map.nodes[current].type
	if t == "treasure" and str(int(map.nodes[current].floor) + 1) in data.run.reward.get("throne_floors", []):
		return "throne"
	return "combat" if t == "event" else t


func reward_options() -> Array:
	var cfg: Dictionary = data.run.reward.get(_reward_type(), data.run.reward.combat)
	var out: Array = []
	for i in int(cfg.get("rune_choices", 0)):
		out.append({ "type": "rune", "rune": random_rune(int(cfg.get("bonus_level", 0))) })
	var picked: Array = []
	var n_relic := int(cfg.get("relic_choices", 0))
	if _reward_type() == "throne":
		var thrones: Array = data.relics.relics.keys().filter(func(k): return data.relics.relics[k].rarity == "throne" and not relics.has(k))
		while picked.size() < n_relic and not thrones.is_empty():
			picked.append(thrones.pop_at(rng.randi_range(0, thrones.size() - 1)))
	else:
		var clusters := deck_clusters()
		for i in n_relic:
			var cl := ""
			if i < int(data.run.relic_pool.get("tag_bias", 0)) and not clusters.is_empty():
				cl = clusters[0]
			var id := random_relic(data.run.relic_pool.treasure, picked, cl)
			if id == "":
				id = random_relic(data.run.relic_pool.treasure, picked)
			if id != "":
				picked.append(id)
		picked.shuffle()
	for id in picked:
		out.append({ "type": "relic", "relic": id })
	var names: Array = []
	for i in int(cfg.get("card_choices", 0)):
		var c: Dictionary = random_card(names)
		names.append(c.name)
		out.append({ "type": "card", "card": c })
	return out


## 从预制卡池按稀有度抽一张（avoid：不要和这些名字重复）
func random_card(avoid: Array = []) -> Dictionary:
	var GameData = load("res://scripts/core/game_data.gd")
	for attempt in 20:
		var rar: String = GameData.weighted_pick(data.run.card_pool.rarity_weights, rng)
		var pool: Array = data.cards.pool.filter(func(c): return c.rarity == rar and not avoid.has(c.name))
		if pool.is_empty():
			continue
		return pool[rng.randi_range(0, pool.size() - 1)].duplicate(true)
	return data.cards.pool[rng.randi_range(0, data.cards.pool.size() - 1)].duplicate(true)


func bonus_rune():
	var cfg: Dictionary = data.run.reward.get(_reward_type(), {})
	if cfg.get("extra_rune", false):
		return random_rune(int(cfg.bonus_level))
	return null


func random_rune(bonus := 0) -> Dictionary:
	var ids: Array = data.rune_ids()
	var GameData = load("res://scripts/core/game_data.gd")
	var lv: int = int(GameData.weighted_pick(data.run.card_gen.level_weights, rng)) + bonus
	return { "id": ids[rng.randi_range(0, ids.size() - 1)], "level": lv }


func take(option: Dictionary) -> void:
	match option.type:
		"rune":
			_note("took", data.rune_label(option.rune))
			rune_bag.append(option.rune.duplicate())
		"relic":
			_note("took", data.relic_def(option.relic).name)
			add_relic(option.relic)
		_:
			_note("took", option.card.name)
			deck.append(option.card.duplicate(true))


func take_card(card: Dictionary) -> void:
	deck.append(card)


# ---------------------------------------------------------------- 编程台

## 编程台只改法典卡：下面的 card_index 都是 codex 里的下标
func free_slots(card_index: int) -> int:
	var c: Dictionary = codex[card_index]
	return int(c.slots) - c.runes.size()


## 把背包里的符文镶进法典卡的第 pos 格（pos = -1 表示放到最后）
func socket(card_index: int, bag_index: int, pos := -1) -> bool:
	if free_slots(card_index) <= 0 or bag_index < 0 or bag_index >= rune_bag.size():
		return false
	var r: Dictionary = rune_bag.pop_at(bag_index)
	var runes: Array = codex[card_index].runes
	if pos < 0 or pos > runes.size():
		runes.append(r)
	else:
		runes.insert(pos, r)
	return true


## 现在能不能拆符文：只有站在休息、宝箱这类节点上才行（run.json 的 workshop.unsocket_at）
func can_unsocket() -> bool:
	if data.run.workshop.get("unsocket_anytime", false):
		return true
	if current == "":
		return false
	return event_unsocket or map.nodes[current].type in data.run.workshop.get("unsocket_at", [])


## 拆下卡上第 pos 格的符文，放回背包（不在允许的节点上会失败）
func unsocket(card_index: int, pos: int) -> bool:
	if not can_unsocket():
		return false
	var runes: Array = codex[card_index].runes
	if pos < 0 or pos >= runes.size():
		return false
	rune_bag.append(runes.pop_at(pos))
	return true


## 把卡上第 pos 格的符文往前（-1）或往后（+1）挪一格
func move_rune(card_index: int, pos: int, delta: int) -> bool:
	var runes: Array = codex[card_index].runes
	var to := pos + delta
	if pos < 0 or pos >= runes.size() or to < 0 or to >= runes.size():
		return false
	var tmp = runes[pos]
	runes[pos] = runes[to]
	runes[to] = tmp
	return true


## 休息：二选一
func rest_heal() -> int:
	var amount: int = min(max_hp - hp, int(max_hp * int(data.run.rest.heal_percent) / 100.0))
	hp += amount
	_note("rest", "回复 %d 生命" % amount)
	return amount


## 休息时可以强化的候选：随机 3 张有符文的卡
func upgrade_candidates() -> Array:
	var count: int = int(data.run.rest.upgrade_choices)
	var idx: Array = []
	for i in deck.size():
		if not deck[i].runes.is_empty():
			idx.append(i)
	var out: Array = []
	while not idx.is_empty() and out.size() < count:
		out.append(idx.pop_at(rng.randi_range(0, idx.size() - 1)))
	return out


## 强化一张卡：它的每个符文 +1 级
## 休息时烧掉一张卡：卡框消失，卡上的符文全部退回背包
func can_remove_card() -> bool:
	return bool(data.run.rest.get("remove_card", false)) and deck.size() > int(data.run.rest.get("min_deck", 5))


func remove_card(index: int) -> bool:
	if not can_remove_card() or index < 0 or index >= deck.size():
		return false
	var c: Dictionary = deck.pop_at(index)
	for r in c.runes:
		rune_bag.append(r)
	_note("rest", "烧掉 %s（%d 个符文退回背包）" % [str(c.get("name", "")), c.runes.size()])
	return true


func upgrade_card(index: int) -> void:
	_note("rest", "强化 " + str(deck[index].get("name", "")))
	for r in deck[index].runes:
		r.level = int(r.level) + 1


# ---------------------------------------------------------------- 游玩记录

## 往当前节点的记录里写一项
func _note(key: String, value) -> void:
	if not history.is_empty():
		history[-1][key] = value


## 整局的记录：结果、走过的节点、最终牌组和背包。给人看，也给 Claude 读来分析平衡
func to_record() -> Dictionary:
	var cards: Array = []
	for c in deck:
		var card = load("res://scripts/core/card.gd").from_dict(c)
		cards.append("%s（%s框）：%s" % [card.display_name(data), data.frames[c.frame].name, RP.program_text(data, card)])
	for c in codex:
		var card = load("res://scripts/core/card.gd").from_dict(c)
		cards.append("%s（法典 · %d 槽）：%s" % [card.display_name(data), int(c.slots), RP.program_text(data, card)])
	var bag: Array = []
	for r in rune_bag:
		bag.append(data.rune_label(r))
	return {
		"started_at": started_at,
		"result": { "": "进行中", "win": "通关", "lose": "失败" }[result],
		"floor": history.size(),
		"hp": "%d/%d" % [hp, max_hp],
		"gold": gold,
		"battles_won": battles_won,
		"deck": cards,
		"relics": relics.map(func(id): return data.relic_def(id).get("name", id)),
		"rune_bag": bag,
		"path": history,
	}



# ---------------------------------------------------------------- 商店

func _make_shop() -> void:
	var cfg: Dictionary = data.run.shop
	shop = []
	for i in int(cfg.rune_slots):
		var r: Dictionary = random_rune(0)
		shop.append({ "type": "rune", "rune": r, "price": _jitter(int(cfg.rune_price.get(str(int(r.level)), 130))), "sold": false })
	var names: Array = []
	for i in int(cfg.card_slots):
		var c: Dictionary = random_card(names)
		names.append(c.name)
		shop.append({ "type": "card", "card": c, "price": _jitter(int(cfg.card_price.get(c.rarity, 70))), "sold": false })
	var rel: Array = []
	for i in int(cfg.get("relic_slots", 0)):
		var id := random_relic(data.run.relic_pool.shop, rel)
		if id != "":
			rel.append(id)
			shop.append({ "type": "relic", "relic": id, "price": _jitter(int(cfg.relic_price.get(data.relic_def(id).rarity, 150))), "sold": false })


func _jitter(price: int) -> int:
	var j: float = float(data.run.shop.price_jitter)
	return int(round(price * rng.randf_range(1.0 - j, 1.0 + j)))


## 买货架上第 i 件：符文进背包，预制卡进牌组
func buy(i: int) -> bool:
	if i < 0 or i >= shop.size():
		return false
	var item: Dictionary = shop[i]
	if item.sold or gold < int(item.price):
		return false
	gold -= int(item.price)
	item.sold = true
	if item.type == "rune":
		rune_bag.append(item.rune.duplicate())
		_note_list("bought", data.rune_label(item.rune))
	elif item.type == "relic":
		add_relic(item.relic)
		_note_list("bought", data.relic_def(item.relic).name)
	else:
		deck.append(item.card.duplicate(true))
		_note_list("bought", item.card.name)
	return true


func remove_price() -> int:
	return int(data.run.shop.remove_price) + removes_bought * int(data.run.shop.remove_step)


## 商店的烧牌服务：和休息的烧牌一样，符文退回背包，但要花钱、每次涨价
func buy_remove(card_index: int) -> bool:
	var price := remove_price()
	if gold < price or card_index < 0 or card_index >= deck.size() or deck.size() <= int(data.run.rest.get("min_deck", 5)):
		return false
	var c: Dictionary = deck.pop_at(card_index)
	for r in c.runes:
		rune_bag.append(r)
	gold -= price
	removes_bought += 1
	_note_list("bought", "烧掉 %s" % str(c.get("name", "")))
	return true


# ---------------------------------------------------------------- 随机事件

func _pick_event() -> void:
	var ids: Array = data.events.events.keys().filter(func(k): return not events_seen.has(k))
	if ids.is_empty():
		events_seen = []
		ids = data.events.events.keys()
	event_id = ids[rng.randi_range(0, ids.size() - 1)]
	events_seen.append(event_id)
	_note("event", data.events.events[event_id].name)


func current_event() -> Dictionary:
	return data.events.events.get(event_id, {})


## 这个选项现在能不能选（金币、生命够不够）
func can_choose(option_index: int) -> bool:
	var opt: Dictionary = current_event().options[option_index]
	return gold >= int(opt.get("cost_gold", 0)) and hp >= int(opt.get("cost_hp", 0))


## 选一个选项，依次执行效果。返回 { text: 结果描述, fight: 是否要打一场 }
func choose_event(option_index: int) -> Dictionary:
	var out := { "text": "", "fight": false }
	if not can_choose(option_index):
		return out
	var opt: Dictionary = current_event().options[option_index]
	var lines: Array = []
	if str(opt.get("result", "")) != "":
		lines.append(opt.result)
	for e in opt.effects:
		match e.type:
			"gold":
				gold = max(0, gold + int(e.value))
				lines.append("金币 %+d" % int(e.value))
			"hp":
				var before := hp
				hp = clampi(hp + int(e.value), 1, max_hp)
				lines.append("生命 %+d" % (hp - before))
			"max_hp":
				max_hp += int(e.value)
				hp = clampi(hp + max(0, int(e.value)), 1, max_hp)
			"rune":
				var r: Dictionary = random_rune(int(e.get("level", 0)))
				rune_bag.append(r)
				lines.append("得到符文：" + data.rune_label(r))
			"card", "frame":
				var c: Dictionary = random_card()
				deck.append(c)
				lines.append("得到一张卡：「%s」" % c.name)
			"relic":
				var rar := String(e.get("rarity", "common"))
				var id := random_relic({ rar: 1 })
				if id == "":
					id = random_relic(data.run.relic_pool.treasure)
				if id != "":
					add_relic(id)
					lines.append("得到遗物：「%s」—— %s" % [data.relic_def(id).name, data.relic_def(id).text])
			"curse":
				deck.append({ "frame": "curse", "runes": [], "name": "诅咒" })
				lines.append("牌组里多了一张诅咒。")
			"upgrade_random":
				var cands: Array = upgrade_candidates()
				if not cands.is_empty():
					var name: String = str(deck[cands[0]].get("name", ""))
					upgrade_card(cands[0])
					lines.append("「%s」的每个符文 +1 级。" % name)
			"gamble":
				if rng.randf() < float(e.chance):
					gold += int(e.value)
					lines.append("赢了！拿到 %d 金币。" % int(e.value))
				else:
					lines.append("输了，金币归摊主。")
			"unsocket":
				event_unsocket = true
			"fight":
				out.fight = true
	_note("choice", opt.label)
	out.text = "\n".join(lines)
	return out


func _note_list(key: String, value) -> void:
	if not history.is_empty():
		if not history[-1].has(key):
			history[-1][key] = []
		history[-1][key].append(value)
