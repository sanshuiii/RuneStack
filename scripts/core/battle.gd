## 一场战斗的全部规则和状态。这里完全不涉及界面。
## 原则：逻辑和表现分离。这样可以不开窗口就用测试脚本验证规则（见 tests/）。
extends RefCounted

signal changed               # 状态变了，界面需要刷新
signal logged(text: String)  # 新的战斗日志

const Combatant = preload("res://scripts/core/combatant.gd")
const Card = preload("res://scripts/core/card.gd")
const RuneProgram = preload("res://scripts/core/rune_program.gd")

var data
var rng := RandomNumberGenerator.new()

var player
var enemies: Array = []
var draw_pile: Array = []
var hand: Array = []
var discard_pile: Array = []

var energy := 0
var load_meter := 0
var turn := 0
var result := ""   # "" 进行中 / "win" / "lose"
var log_lines: Array = []


func setup(p_data, seed_value: int = -1) -> void:
	data = p_data
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()

	player = Combatant.new("你", int(data.config.player_hp))
	enemies.clear()
	for enemy_id in data.enemies.encounter:
		var def: Dictionary = data.enemies.types[enemy_id]
		var e = Combatant.new(def.name, int(def.hp))
		e.intents = def.intents
		enemies.append(e)

	draw_pile.clear()
	hand.clear()
	discard_pile.clear()
	for d in data.starting_deck:
		draw_pile.append(Card.from_dict(d))
	_shuffle(draw_pile)

	load_meter = 0
	turn = 0
	result = ""
	log_lines.clear()
	start_player_turn()


# ---------------------------------------------------------------- 回合流程

func start_player_turn() -> void:
	turn += 1
	energy = int(data.config.energy_per_turn)
	player.block = 0
	load_meter = max(0, load_meter - int(data.config.load_decay_per_turn))
	add_log("—— 第 %d 回合 ——" % turn)
	draw(int(data.config.hand_size))
	changed.emit()


func can_play(hand_index: int) -> bool:
	if result != "" or hand_index < 0 or hand_index >= hand.size():
		return false
	var frame: Dictionary = data.frames[hand[hand_index].frame_id]
	return energy >= int(frame.cost)


func play_card(hand_index: int, target_index: int) -> bool:
	if not can_play(hand_index):
		return false
	var card = hand[hand_index]
	var frame: Dictionary = data.frames[card.frame_id]
	energy -= int(frame.cost)
	hand.remove_at(hand_index)

	if frame.get("trait", "") == "curse":
		add_log("打出 %s，它消散了。" % frame.name)
		changed.emit()
		return true   # 诅咒牌打出后直接移除，不进弃牌堆

	var target = enemies[target_index] if target_index >= 0 and target_index < enemies.size() else null
	if target == null or not target.is_alive():
		target = first_alive_enemy()
	add_log("打出 %s" % frame.name)
	RuneProgram.run(data, self, card, target)
	discard_pile.append(card)
	_check_result()
	changed.emit()
	return true


func end_turn() -> void:
	if result != "":
		return
	discard_pile.append_array(hand)
	hand.clear()

	# 点燃结算
	for e in enemies:
		if e.is_alive() and e.burn > 0:
			var lost: int = _burn_damage(e)
			add_log("%s 受到点燃伤害 %d" % [e.name, lost])
			e.burn -= 1
	_check_result()
	if result != "":
		changed.emit()
		return

	# 敌人行动
	for e in enemies:
		if not e.is_alive():
			continue
		e.block = 0
		var it: Dictionary = e.current_intent()
		match it.get("type", ""):
			"attack":
				for i in int(it.get("times", 1)):
					var lost: int = player.take_damage(int(it.value) + e.strength)
					add_log("%s 攻击，你失去 %d 生命" % [e.name, lost])
			"block":
				e.block += int(it.value)
				add_log("%s 获得 %d 护甲" % [e.name, int(it.value)])
			"buff":
				e.strength += int(it.value)
				add_log("%s 力量 +%d" % [e.name, int(it.value)])
		e.intent_index += 1
	_check_result()
	if result == "":
		start_player_turn()
	else:
		changed.emit()


func _burn_damage(e) -> int:
	# 点燃无视护甲
	var lost: int = min(e.hp, e.burn)
	e.hp -= lost
	return lost


# ---------------------------------------------------------------- 给符文程序用的工具函数

func draw(n: int) -> void:
	for i in n:
		if draw_pile.is_empty():
			if discard_pile.is_empty():
				return
			draw_pile = discard_pile
			discard_pile = []
			_shuffle(draw_pile)
		hand.append(draw_pile.pop_back())


func first_alive_enemy():
	for e in enemies:
		if e.is_alive():
			return e
	return null


## 主目标 + 其余活着的敌人，最多 count 个
func pick_targets(main_target, count: int) -> Array:
	var result_list: Array = []
	if main_target != null and main_target.is_alive():
		result_list.append(main_target)
	for e in enemies:
		if result_list.size() >= count:
			break
		if e.is_alive() and not result_list.has(e):
			result_list.append(e)
	return result_list


func add_load(amount: int) -> void:
	load_meter += amount
	var threshold := int(data.config.load_threshold)
	while load_meter >= threshold:
		load_meter -= threshold
		_backlash()


func _backlash() -> void:
	match String(data.config.backlash_type):
		"enemy_strength":
			var v := int(data.config.backlash_enemy_strength)
			for e in enemies:
				if e.is_alive():
					e.strength += v
			add_log("【反噬】负荷溢出！所有敌人力量 +%d" % v)
		"self_damage":
			var v := int(data.config.backlash_self_damage)
			player.hp = max(0, player.hp - v)
			add_log("【反噬】负荷溢出！你失去 %d 生命" % v)
		"curse":
			discard_pile.append(Card.new("curse", []))
			add_log("【反噬】负荷溢出！一张诅咒牌混进了你的弃牌堆")


func add_log(text: String) -> void:
	log_lines.append(text)
	logged.emit(text)


# ---------------------------------------------------------------- 内部

func _check_result() -> void:
	if player.hp <= 0:
		result = "lose"
		add_log("你被击败了……")
	elif first_alive_enemy() == null:
		result = "win"
		add_log("胜利！")


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
