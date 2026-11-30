## 模拟器用的简单 AI：每一步把每张能打的牌、每个目标都「试打」一遍（在战斗的副本上），
## 选局面评分最高的那个；没有能让局面变好的牌就结束回合。
## 它不是最强的玩家，但足够稳定，适合比较「改了数值之后变强还是变弱」。
extends RefCounted


static func play_battle(b, max_turns := 40) -> void:
	while b.result == "" and b.turn <= max_turns:
		play_turn(b)
	if b.result == "":
		b.result = "lose"   # 拖太久算输（防止无限对峙）


static func play_turn(b) -> void:
	var guard := 0
	while b.result == "" and guard < 20:
		guard += 1
		var move: Array = best_move(b)
		if move.is_empty():
			break
		do_move(b, move)
	if b.result == "":
		b.end_turn()


## 往前看两步：先给每个出牌评分，挑最好的几个，再看它们后面接一张牌能到多好。
## 只看一步的话，AI 会因为「这一下打不穿护甲」而放弃，其实连打两下就能击杀。
static func best_move(b) -> Array:
	var base: float = evaluate(b)
	var cands: Array = _candidates(b)
	if cands.is_empty():
		return []
	cands.sort_custom(func(x, y): return x.score > y.score)
	var best: Dictionary = {}
	var best_value: float = base + 0.5
	for k in min(4, cands.size()):
		var c: Dictionary = cands[k]
		var value: float = c.score
		if c.state.result == "":
			var follow: Array = _candidates(c.state)
			for f in follow:
				value = max(value, f.score - 0.3)
		if value > best_value:
			best_value = value
			best = c
	return [] if best.is_empty() else best.move


## move = [下标, 目标] 打手牌；[下标, 目标, "codex"] 打法典栏
static func do_move(b, move: Array) -> void:
	if move.size() > 2:
		b.play_codex(move[0], move[1])
	else:
		b.play_card(move[0], move[1])


static func _candidates(b) -> Array:
	var out: Array = []
	for i in b.codex.size():
		if not b.can_play_codex(i):
			continue
		for t in b.enemies.size():
			if not b.enemies[t].is_alive():
				continue
			var c = b.clone()
			c.play_codex(i, t)
			out.append({ "move": [i, t, "codex"], "score": evaluate(c), "state": c })
	for i in b.hand.size():
		if not b.can_play(i):
			continue
		for t in b.enemies.size():
			if not b.enemies[t].is_alive():
				continue
			var c = b.clone()
			c.play_card(i, t)
			out.append({ "move": [i, t], "score": evaluate(c), "state": c })
	return out


## 局面评分：越高越好
static func evaluate(b) -> float:
	if b.result == "win":
		return 100000.0 + b.player.hp * 10.0
	if b.result == "lose":
		return -100000.0
	var score := 0.0
	var incoming := 0
	for e in b.enemies:
		if not e.is_alive():
			continue
		score -= e.hp * 1.5 + 25.0
		score += min(e.burn, e.hp) * 1.2
		score += e.mark * 0.6
		score -= e.strength * 3.0
		score -= e.block * 0.5
		incoming += e.incoming_damage()
	score -= max(0, incoming - b.player.block) * 1.5
	score += b.player.hp * 1.5
	score += b.energy * 1.0
	score += b.pass_mods.size() * 4.0 + b.stored_mods.size() * 3.0
	score -= b.load_meter * 0.5
	for c in b.hand:
		if b.can_play(b.hand.find(c)):
			score += 2.0
	return score
