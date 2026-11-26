## 一局游戏的状态：地图、当前位置、生命、牌组。战斗之间只靠它传递信息。
## 和 battle.gd 一样完全不涉及界面，所以模拟器也能用它自动打完整局。
extends RefCounted

const RunMap = preload("res://scripts/core/run_map.gd")
const DeckGen = preload("res://scripts/sim/deck_gen.gd")
const RP = preload("res://scripts/core/rune_program.gd")

const TYPE_NAME := { "combat": "战斗", "elite": "精英", "rest": "休息", "treasure": "宝箱", "boss": "Boss" }

var data
var rng := RandomNumberGenerator.new()
var map: Dictionary
var current := ""      # 当前所在节点 id，"" 表示还没出发
var visited: Array = []
var hp := 0
var max_hp := 0
var deck: Array = []   # 卡牌字典，和 starting_deck.json 同格式
var rune_bag: Array = []   # 还没镶进卡里的符文 { id, level }
var result := ""       # "" 进行中 / "win" 通关 / "lose"
var battles_won := 0
var history: Array = []   # 每走一个节点记一条：楼层、类型、遭遇、战果、奖励……（存进游玩记录）
var started_at := ""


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
	rune_bag = []
	result = ""
	battles_won = 0
	history = []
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
	return map.nodes[id].type


## 这个节点打哪场遭遇战：前几层只出简单的普通战
func encounter_for(id: String) -> String:
	var n: Dictionary = map.nodes[id]
	var pool: Array = []
	for enc_id in data.encounter_ids():
		var enc: Dictionary = data.enemies.encounters[enc_id]
		match n.type:
			"combat":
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


## 奖励选项（见 run.json 的 reward）。每项是：
##   { "type": "rune", "rune": {id, level} }  符文，进背包
##   { "type": "frame", "frame": id }         空卡框，作为一张新卡进牌组
## 宝箱另外白送一个符文，用 bonus_rune() 取。
func reward_options() -> Array:
	var cfg: Dictionary = data.run.reward.get(map.nodes[current].type, data.run.reward.combat)
	var out: Array = []
	for i in int(cfg.rune_choices):
		out.append({ "type": "rune", "rune": random_rune(int(cfg.bonus_level)) })
	var frames: Array = data.frames.keys().filter(func(f): return f != "curse")
	for i in int(cfg.frame_choices):
		out.append({ "type": "frame", "frame": frames[rng.randi_range(0, frames.size() - 1)] })
	return out


func bonus_rune():
	var cfg: Dictionary = data.run.reward.get(map.nodes[current].type, {})
	if cfg.get("extra_rune", false):
		return random_rune(int(cfg.bonus_level))
	return null


func random_rune(bonus := 0) -> Dictionary:
	var ids: Array = data.rune_ids()
	var GameData = load("res://scripts/core/game_data.gd")
	var lv: int = int(GameData.weighted_pick(data.run.card_gen.level_weights, rng)) + bonus
	return { "id": ids[rng.randi_range(0, ids.size() - 1)], "level": lv }


func take(option: Dictionary) -> void:
	_note("took", data.rune_label(option.rune) if option.type == "rune" else data.frames[option.frame].name + "框")
	if option.type == "rune":
		rune_bag.append(option.rune.duplicate())
	else:
		deck.append({ "frame": option.frame, "runes": [], "name": "" })


func take_card(card: Dictionary) -> void:
	deck.append(card)


# ---------------------------------------------------------------- 编程台

func free_slots(card_index: int) -> int:
	var c: Dictionary = deck[card_index]
	return int(data.frames[c.frame].slots) - c.runes.size()


## 把背包里的符文镶进卡的第 pos 格（pos = -1 表示放到最后）
func socket(card_index: int, bag_index: int, pos := -1) -> bool:
	if free_slots(card_index) <= 0 or bag_index < 0 or bag_index >= rune_bag.size():
		return false
	var r: Dictionary = rune_bag.pop_at(bag_index)
	var runes: Array = deck[card_index].runes
	if pos < 0 or pos > runes.size():
		runes.append(r)
	else:
		runes.insert(pos, r)
	_rename(card_index)
	return true


## 现在能不能拆符文：只有站在休息、宝箱这类节点上才行（run.json 的 workshop.unsocket_at）
func can_unsocket() -> bool:
	if current == "":
		return false
	return map.nodes[current].type in data.run.workshop.get("unsocket_at", [])


## 拆下卡上第 pos 格的符文，放回背包（不在允许的节点上会失败）
func unsocket(card_index: int, pos: int) -> bool:
	if not can_unsocket():
		return false
	var runes: Array = deck[card_index].runes
	if pos < 0 or pos >= runes.size():
		return false
	rune_bag.append(runes.pop_at(pos))
	_rename(card_index)
	return true


## 把卡上第 pos 格的符文往前（-1）或往后（+1）挪一格
func move_rune(card_index: int, pos: int, delta: int) -> bool:
	var runes: Array = deck[card_index].runes
	var to := pos + delta
	if pos < 0 or pos >= runes.size() or to < 0 or to >= runes.size():
		return false
	var tmp = runes[pos]
	runes[pos] = runes[to]
	runes[to] = tmp
	return true


## 随机生成的、或被改过的卡，按效果自动起名（起始牌组的名字保留到第一次改动）
func _rename(card_index: int) -> void:
	deck[card_index].name = DeckGen.card_name(data, deck[card_index])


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
	var bag: Array = []
	for r in rune_bag:
		bag.append(data.rune_label(r))
	return {
		"started_at": started_at,
		"result": { "": "进行中", "win": "通关", "lose": "失败" }[result],
		"floor": history.size(),
		"hp": "%d/%d" % [hp, max_hp],
		"battles_won": battles_won,
		"deck": cards,
		"rune_bag": bag,
		"path": history,
	}
