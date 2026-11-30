## 一场战斗的全部规则和状态。这里完全不涉及界面。
## 原则：逻辑和表现分离。这样可以不开窗口就用测试和模拟器验证规则（见 tests/）。
extends RefCounted

signal changed               # 状态变了，界面需要刷新
signal logged(text: String)  # 新的战斗日志
## 表现用的事件流：每一下命中、挂燃烧、引爆、组合，界面按顺序一个个播出来（打击感）
## ev.t = "hit" / "burn" / "detonate" / "burn_tick" / "combo"；ev.target = 敌人下标
signal fx(ev: Dictionary)

const Combatant = preload("res://scripts/core/combatant.gd")
const Card = preload("res://scripts/core/card.gd")
const RP = preload("res://scripts/core/rune_program.gd")

const MAX_STEPS := 50   # 安全阀：一次结算超过这么多步就强制停止

var data
var rng := RandomNumberGenerator.new()
var quiet := false      # 模拟器用：不写日志、不发信号，跑得更快

var player
var enemies: Array = []
# 牌区
var draw_pile: Array = []     # 末尾是牌堆顶
var hand: Array = []
var discard_pile: Array = []
var exhaust_pile: Array = []  # 烧毁区：本场战斗不再回来（除非「回收」）
# 法典栏：法典卡不进牌堆，常驻在这里，每张每回合能打一次
var codex: Array = []
var codex_used: Array = []    # 和 codex 一一对应：本回合打过没有

var energy := 0
var load_meter := 0
var turn := 0
var result := ""   # "" 进行中 / "win" / "lose"
var log_lines: Array = []

# 跨卡通道
var pass_mods: Array = []      # 传递槽：交给下一张打出的卡
var stored_mods: Array = []    # 储存：交给下回合第一张卡
var last_damage := 0           # 返回值：上一张卡造成的伤害
var turn_damage := 0           # 本回合所有卡造成的伤害总和
var played_this_turn := 0
var combos_this_turn: Array = []   # 本回合已经弹过的组合 id

# 统计（模拟器用）
var backlash_count := 0
var steps := 0


## codex_cards：法典卡（字典数组）；不传就用 run.json 里开局那张
func setup(p_data, encounter_id := "", deck: Array = [], seed_value: int = -1, player_hp: int = -1, codex_cards = null) -> void:
	data = p_data
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	if encounter_id == "":
		encounter_id = data.enemies.default_encounter
	if deck.is_empty():
		deck = data.starting_deck

	player = Combatant.new("你", int(data.config.player_hp))
	if player_hp > 0:
		player.hp = player_hp   # 一局中生命跨战斗保留
	enemies.clear()
	for enemy_id in data.enemies.encounters[encounter_id].enemies:
		var def: Dictionary = data.enemies.types[enemy_id]
		var e = Combatant.new(def.name, int(def.hp))
		e.id = enemy_id
		e.intents = def.intents
		e.passives = def.get("passives", {})
		enemies.append(e)

	if codex_cards == null:
		codex_cards = [data.run.codex.start]
	codex.clear()
	for d in codex_cards:
		codex.append(Card.from_dict(d))
	codex_used = []
	codex_used.resize(codex.size())
	codex_used.fill(false)

	draw_pile.clear()
	hand.clear()
	discard_pile.clear()
	exhaust_pile.clear()
	var innate: Array = []
	for d in deck:
		var c = Card.from_dict(d)
		if data.frames[c.frame_id].get("trait", "") == "innate":
			innate.append(c)
		else:
			draw_pile.append(c)
	_shuffle(draw_pile)
	draw_pile.append_array(innate)   # 固有：放在牌堆顶，第一回合一定抽到

	load_meter = 0
	turn = 0
	result = ""
	pass_mods = []
	stored_mods = []
	backlash_count = 0
	log_lines.clear()
	start_player_turn()


# ---------------------------------------------------------------- 回合流程

func start_player_turn() -> void:
	turn += 1
	energy = int(data.config.energy_per_turn)
	player.block = 0
	load_meter = max(0, load_meter - int(data.config.load_decay_per_turn))
	played_this_turn = 0
	codex_used.fill(false)
	combos_this_turn = []
	board_fires = {}
	turn_damage = 0
	last_damage = 0
	pass_mods = stored_mods
	stored_mods = []
	add_log("—— 第 %d 回合 ——" % turn)

	for e in enemies:
		if e.is_alive() and e.passives.has("load_drain"):
			add_log("%s 吸走你的冷静：负荷 +%d" % [e.name, int(e.passives.load_drain)])
			add_load(int(e.passives.load_drain))

	draw(int(data.config.hand_size))

	for e in enemies:
		if e.is_alive() and e.passives.has("seal"):
			var free: Array = hand.filter(func(c): return not c.sealed)
			if not free.is_empty():
				var c = free[rng.randi_range(0, free.size() - 1)]
				c.sealed = true
				add_log("%s 封印了「%s」" % [e.name, c.display_name(data)])

	_run_board("turn_start")
	_check_result()
	_emit_changed()


func can_play(hand_index: int) -> bool:
	if result != "" or hand_index < 0 or hand_index >= hand.size():
		return false
	var card = hand[hand_index]
	if card.sealed:
		return false
	return energy >= int(data.frames[card.frame_id].cost)


var board_fires := {}   # 「敌人倒下时」这类随时可能发生的战局触发，本回合每张卡每段已触发几次


func can_play_codex(i: int) -> bool:
	if result != "" or i < 0 or i >= codex.size() or codex_used[i]:
		return false
	return energy >= int(data.frames[codex[i].frame_id].cost)


## 打出法典栏里第 i 张：和普通卡一样结算，只是不离开法典栏，本回合不能再打
func play_codex(i: int, target_index: int) -> bool:
	if not can_play_codex(i):
		return false
	var card = codex[i]
	energy -= int(data.frames[card.frame_id].cost)
	codex_used[i] = true
	_resolve(card, target_index)
	_check_result()
	_emit_changed()
	return true


func play_card(hand_index: int, target_index: int) -> bool:
	if not can_play(hand_index):
		return false
	var card = hand[hand_index]
	var frame: Dictionary = data.frames[card.frame_id]
	energy -= int(frame.cost)
	hand.remove_at(hand_index)
	if not _resolve(card, target_index):
		_emit_changed()
		return true
	match frame.get("trait", ""):
		"oneshot": _exhaust(card)
		"loop": draw_pile.append(card)
		_: discard_pile.append(card)
	_check_result()
	_emit_changed()
	return true


## 结算一张卡（手牌或法典）。返回 false 表示这张卡已经被处理掉了（诅咒：直接烧毁）。
func _resolve(card, target_index: int) -> bool:
	var frame: Dictionary = data.frames[card.frame_id]
	steps = 0
	var played_before := played_this_turn
	add_log("打出「%s」" % card.display_name(data))

	if frame.get("trait", "") == "curse":
		played_this_turn += 1
		_exhaust(card)
		return false

	var target = enemies[target_index] if target_index >= 0 and target_index < enemies.size() else null
	if target == null or not target.is_alive():
		target = first_alive_enemy()

	var prog: Dictionary = RP.program_of(data, card)
	var received: Array = pass_mods
	pass_mods = []
	var out := { "damage": 0, "hits": [], "kills": [], "max_layers": 0 }
	var ctx := { "comp": 1.0, "played_before": played_before, "received": received, "received_used": false, "out": out }
	run_items(card, frame, prog.segments[0].items, target, ctx)
	if not ctx.received_used and not received.is_empty():
		pass_mods = received + pass_mods   # 这张卡没有能接收的组，传递继续留给下一张

	# 本卡类的执行中触发：只听「打出时」那一段的命中
	var hits: Array = out.hits.duplicate()
	var kills: Array = out.kills.duplicate()
	for si in range(1, prog.segments.size()):
		var seg: Dictionary = prog.segments[si]
		var td: Dictionary = data.rune_def(seg.trigger)
		var src: Array = hits if td.event == "hit" else (kills if td.event == "kill" else [])
		var fires: int = min(src.size(), 1 + int(seg.freq))
		for k in fires:
			if result != "":
				break
			var t = src[k] if src[k].is_alive() else first_alive_enemy()
			if t == null:
				break
			add_log("→ %s 触发" % td.name)
			add_load(data.rune_load(seg.trigger))
			var c2 := { "comp": float(td.comp), "played_before": played_before, "out": out }
			run_items(card, frame, seg.items, t, c2)

	last_damage = out.damage
	turn_damage += out.damage
	played_this_turn += 1
	_check_combos(card, received, out)
	if frame.get("trait", "") == "opener" and played_before == 0:
		add_log("先手：抽 1 张")
		draw(1)
	return true


func end_turn() -> void:
	if result != "":
		return
	_run_board("turn_end")
	_check_result()
	if result != "":
		_emit_changed()
		return

	var keep: Array = []
	for c in hand:
		c.sealed = false
		if data.frames[c.frame_id].get("trait", "") == "retain":
			keep.append(c)
		else:
			discard_pile.append(c)
	hand = keep
	pass_mods = []

	# 燃烧结算：无视格挡，然后减 1
	for e in enemies:
		if e.is_alive() and e.burn > 0:
			var lost: int = min(e.hp, e.burn)
			e.hp -= lost
			_fx({ "t": "burn_tick", "target": enemies.find(e), "amount": lost })
			add_log("%s 受到燃烧伤害 %d" % [e.name, lost])
			e.burn -= 1
			_after_enemy_damaged(e)
	_check_result()
	if result != "":
		_emit_changed()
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
					var dmg: int = int(it.value) + e.strength
					var lost: int = player.take_damage(dmg)
					if lost < dmg:
						add_log("%s 攻击 %d，格挡挡下 %d，你失去 %d 生命" % [e.name, dmg, dmg - lost, lost])
					else:
						add_log("%s 攻击，你失去 %d 生命" % [e.name, lost])
			"block":
				e.block += int(it.value)
				add_log("%s 获得 %d 格挡" % [e.name, int(it.value)])
			"buff":
				e.strength += int(it.value)
				add_log("%s 力量 +%d" % [e.name, int(it.value)])
			"curse":
				for i in int(it.value):
					discard_pile.append(Card.new("curse", [], "诅咒"))
				add_log("%s 往你的弃牌堆塞了 %d 张诅咒" % [e.name, int(it.value)])
		if int(it.get("block", 0)) > 0 and it.get("type", "") != "block":
			e.block += int(it.block)
		if e.passives.has("cleanse") and (e.burn > 0 or e.mark > 0):
			e.burn = 0
			e.mark = 0
			add_log("%s 净化了身上的燃烧和标记" % e.name)
		e.intent_index += 1
	_check_result()
	if result == "":
		start_player_turn()
	else:
		_emit_changed()


# ---------------------------------------------------------------- 执行符文

## 依次执行一段里的项目（组 / 流向）
func run_items(card, frame: Dictionary, items: Array, target, ctx: Dictionary) -> void:
	var first := true
	for it in items:
		if result != "":
			return
		if it.type == "flow":
			add_load(data.rune_load(it.rune))
			if it.op == "pass":
				pass_mods.append_array(it.mods)
				add_log("传递 %d 个修饰给下一张卡" % it.mods.size())
			else:
				stored_mods.append_array(it.mods)
				add_log("储存 %d 个修饰到下回合" % it.mods.size())
			continue
		var gctx := ctx.duplicate()
		gctx.first_group = first
		if first and not ctx.get("received_used", true):
			gctx.extra_mods = ctx.received
			gctx.relay = frame.get("trait", "") == "relay"
			ctx.received_used = true
		_execute_group(card, frame, it, target, gctx)
		first = false


func _execute_group(card, frame: Dictionary, g: Dictionary, target, ctx: Dictionary) -> void:
	steps += 1
	if steps > MAX_STEPS:
		if steps == MAX_STEPS + 1:
			add_log("结算步数过多，强制停止。")
		return
	var s: Dictionary = RP.calc(data, frame, g, ctx)
	var def: Dictionary = data.rune_def(g.effect)
	var v: int = data.rune_value(g.effect)
	var out: Dictionary = ctx.get("out", { "damage": 0, "hits": [], "kills": [] })
	var targets: Array = []
	if RP.TARGETED.has(def.kind):
		targets = enemies.filter(func(e): return e.is_alive()) if s.sweep else pick_targets(target, 1 + int(s.split))

	match def.kind:
		"damage":
			for t in targets:
				for h in int(def.hits):
					_deal(t, RP.apply(v, s), s, out, def.name)
		"echo":
			var read_v: int = turn_damage if frame.get("trait", "") == "finisher" else last_damage
			for t in targets:
				_deal(t, RP.apply(read_v * v / 100.0, s), s, out, def.name)
		"detonate":
			for t in targets:
				var layers: int = t.burn
				t.burn = 0
				out.max_layers = max(int(out.get("max_layers", 0)), layers)
				_fx({ "t": "detonate", "target": enemies.find(t), "layers": layers })
				_deal(t, RP.apply(layers * v, s), s, out, def.name)
		"counter":
			for t in targets:
				_deal(t, RP.apply(player.block * v / 100.0, s), s, out, def.name)
		"burn":
			for t in targets:
				var n: int = RP.apply(v, s)
				t.burn += n
				_fx({ "t": "burn", "target": enemies.find(t), "amount": n, "total": t.burn })
				add_log("%s：%s 燃烧 +%d" % [def.name, t.name, n])
		"mark":
			for t in targets:
				var n: int = RP.apply(v, s)
				t.mark += n
				add_log("%s：%s 标记 +%d" % [def.name, t.name, n])
		"block":
			var n: int = RP.apply(v, s)
			player.block += n
			add_log("%s：获得 %d 格挡" % [def.name, n])
		"draw":
			var n: int = int(round(v * float(ctx.get("comp", 1.0))))
			add_log("%s：抽 %d 张" % [def.name, n])
			draw(n)
		"energy":
			energy += v
			add_log("%s：能量 +%d" % [def.name, v])
		"cool":
			load_meter = max(0, load_meter - v)
			add_log("%s：负荷 -%d" % [def.name, v])
		"sacrifice":
			var victim = _pick_sacrifice(card)
			if victim != null:
				hand.erase(victim)
				energy += v
				add_log("%s：烧毁「%s」，能量 +%d" % [def.name, victim.display_name(data), v])
				_exhaust(victim)
		"recover":
			for i in range(exhaust_pile.size() - 1, -1, -1):
				var c = exhaust_pile[i]
				if c != card and data.frames[c.frame_id].get("trait", "") != "curse":
					exhaust_pile.remove_at(i)
					hand.append(c)
					add_log("%s：取回「%s」" % [def.name, c.display_name(data)])
					break
	add_load(int(s.load))


## 造成一次伤害（一次「命中」）
func _deal(t, amount: int, s: Dictionary, out: Dictionary, src_name: String) -> void:
	if not t.is_alive():
		return
	amount += t.mark
	t.mark = 0
	var dealt: int = min(amount, t.hp + t.block)
	var lost: int = t.take_damage(amount)
	out.damage += dealt
	out.hits.append(t)
	_fx({ "t": "hit", "target": enemies.find(t), "amount": lost, "blocked": dealt - lost, "src": src_name })
	var msg := "%s 对 %s 造成 %d 伤害" % [src_name, t.name, lost]
	if int(s.ignite) > 0:
		t.burn += int(s.ignite)
		_fx({ "t": "burn", "target": enemies.find(t), "amount": int(s.ignite), "total": t.burn })
		msg += "，燃烧 +%d" % int(s.ignite)
	add_log(msg)
	if int(s.leech) > 0 and dealt > 0:
		var heal: int = min(player.max_hp - player.hp, int(dealt * int(s.leech) / 100.0))
		if heal > 0:
			player.hp += heal
			add_log("吸血：回复 %d" % heal)
	if t.passives.has("thorns"):
		var back: int = player.take_damage(int(t.passives.thorns))
		add_log("%s 的尖刺反伤 %d" % [t.name, back])
	if not t.is_alive():
		out.kills.append(t)
	_after_enemy_damaged(t)
	_check_result()


func _after_enemy_damaged(t) -> void:
	if not t.is_alive():
		add_log("%s 被击败！" % t.name)
		for e in enemies:
			if e != t and e.is_alive() and e.passives.has("resonance"):
				e.strength += int(e.passives.resonance)
				e.block += 10
				add_log("%s 共鸣：力量 +%d，格挡 +10" % [e.name, int(e.passives.resonance)])
		_run_board("enemy_died")
		return
	if t.passives.has("enrage") and not t.enraged and t.hp * 2 <= t.max_hp:
		t.enraged = true
		t.strength += int(t.passives.enrage)
		add_log("%s 狂暴了！力量 +%d" % [t.name, int(t.passives.enrage)])


## 战局类触发：只在手牌中生效
## 预演「回合结束时」：在副本上跑一遍，返回会多出多少格挡（给界面提示用，不影响真实战斗）
func preview_turn_end_block() -> int:
	var b = clone()
	var before: int = b.player.block
	b._run_board("turn_end")
	return b.player.block - before


func _run_board(event: String) -> void:
	for card in codex + hand.duplicate():
		if result != "" or not (hand.has(card) or codex.has(card)):
			continue
		var prog: Dictionary = RP.program_of(data, card)
		var frame: Dictionary = data.frames[card.frame_id]
		for si in range(1, prog.segments.size()):
			var seg: Dictionary = prog.segments[si]
			var td: Dictionary = data.rune_def(seg.trigger)
			if td.event != event:
				continue
			var times: int = 1 + int(seg.freq)
			if event == "enemy_died":
				# 一次倒下只触发一次；每回合最多 1 + 频次 次
				var key := "%d:%d" % [card.get_instance_id(), si]
				if int(board_fires.get(key, 0)) >= times:
					continue
				board_fires[key] = int(board_fires.get(key, 0)) + 1
				times = 1
			for k in times:
				var t = first_alive_enemy()
				if t == null or result != "":
					break
				steps = 0
				add_log("「%s」%s 触发" % [card.display_name(data), td.name])
				add_load(data.rune_load(seg.trigger))
				run_items(card, frame, seg.items, t, { "comp": float(td.comp), "played_before": played_this_turn })


## 把一张卡送进烧毁区，并处理「被烧毁时」
func _exhaust(card) -> void:
	exhaust_pile.append(card)
	add_log("「%s」被烧毁" % card.display_name(data))
	var prog: Dictionary = RP.program_of(data, card)
	var frame: Dictionary = data.frames[card.frame_id]
	for si in range(1, prog.segments.size()):
		var seg: Dictionary = prog.segments[si]
		var td: Dictionary = data.rune_def(seg.trigger)
		if td.event != "burned" or card.burned_fires >= 1 + int(seg.freq):
			continue
		var t = first_alive_enemy()
		if t == null:
			return
		card.burned_fires += 1
		add_log("→ %s 触发" % td.name)
		add_load(data.rune_load(seg.trigger))
		run_items(card, frame, seg.items, t, { "comp": float(td.comp), "played_before": played_this_turn })


func _pick_sacrifice(except_card):
	var best = null
	var best_score := 999
	for c in hand:
		if c == except_card:
			continue
		var f: Dictionary = data.frames[c.frame_id]
		var sc: int = -100 if f.get("trait", "") == "curse" else int(f.cost) * 10 + c.runes.size()
		if sc < best_score:
			best_score = sc
			best = c
	return best


# ---------------------------------------------------------------- 工具函数

func draw(n: int) -> void:
	for i in n:
		if draw_pile.is_empty():
			if discard_pile.is_empty():
				return
			draw_pile = discard_pile
			discard_pile = []
			_shuffle(draw_pile)
			add_log("弃牌堆洗回抽牌堆")
		hand.append(draw_pile.pop_back())


func first_alive_enemy():
	for e in enemies:
		if e.is_alive():
			return e
	return null


## 主目标 + 其余活着的敌人，最多 count 个
func pick_targets(main_target, count: int) -> Array:
	var list: Array = []
	if main_target != null and main_target.is_alive():
		list.append(main_target)
	for e in enemies:
		if list.size() >= count:
			break
		if e.is_alive() and not list.has(e):
			list.append(e)
	return list


func add_load(amount: int) -> void:
	load_meter += amount
	var threshold := int(data.config.load_threshold)
	while load_meter >= threshold and result == "":
		load_meter -= threshold
		_backlash()


func _backlash() -> void:
	backlash_count += 1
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
			discard_pile.append(Card.new("curse", [], "诅咒"))
			add_log("【反噬】负荷溢出！一张诅咒牌混进了你的弃牌堆")
	for e in enemies:
		if e.is_alive() and e.passives.has("backlash_feed"):
			e.block += int(e.passives.backlash_feed)
			add_log("%s 吞下反噬：格挡 +%d" % [e.name, int(e.passives.backlash_feed)])


func _fx(ev: Dictionary) -> void:
	if not quiet:
		fx.emit(ev)


## 命名组合（data/combos.json）：打出一张卡后检查，每个组合每回合最多弹一次
func _check_combos(card, received: Array, out: Dictionary) -> void:
	if quiet or data.combos.is_empty():
		return
	var fired: Array = []
	for cb in data.combos.get("combos", []):
		if combos_this_turn.has(cb.id):
			continue
		var ok := false
		match String(cb.type):
			"card_sequence":
				var k := 0
				for r in card.runes:
					if k < cb.seq.size() and r.id == cb.seq[k]:
						k += 1
				ok = k == cb.seq.size()
			"received":
				ok = received.any(func(m): return m.id == cb.rune)
			"detonate_layers":
				ok = int(out.get("max_layers", 0)) >= int(cb.min)
			"turn_damage":
				ok = turn_damage >= int(cb.min)
			"kills_in_play":
				ok = out.kills.size() >= int(cb.min)
			"hits_in_play":
				ok = out.hits.size() >= int(cb.min)
		if ok:
			combos_this_turn.append(cb.id)
			fired.append(cb)
	# 带 min 的同类组合一次跨过好几档时只留最高那档
	var best := {}
	for cb in fired:
		if cb.has("min"):
			var t := String(cb.type)
			if not best.has(t) or int(cb.min) > int(best[t].min):
				best[t] = cb
	fired = fired.filter(func(cb): return not cb.has("min") or best[String(cb.type)] == cb)
	if fired.is_empty():
		return
	fired.sort_custom(func(a, b): return int(a.get("rank", 0)) > int(b.get("rank", 0)))
	for cb in fired:
		add_log("【组合】%s：%s" % [cb.name, cb.text])
	var head = fired[0]
	var others: Array = []
	for cb in fired.slice(1):
		others.append(cb.name)
	_fx({ "t": "combo", "id": head.id, "name": head.name, "text": head.text,
		"ids": fired.map(func(cb): return cb.id), "also": others })


func add_log(text: String) -> void:
	if quiet:
		return
	log_lines.append(text)
	logged.emit(text)


func _emit_changed() -> void:
	if not quiet:
		changed.emit()


func _check_result() -> void:
	if result != "":
		return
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


## 复制整场战斗（模拟器的 AI 用它「试打」每张牌，看哪个结果最好）
func clone() -> RefCounted:
	var b = get_script().new()
	b.data = data
	b.quiet = true
	b.rng.seed = rng.seed
	b.rng.state = rng.state
	b.player = player.copy()
	var emap := {}
	for e in enemies:
		var ne = e.copy()
		emap[e] = ne
		b.enemies.append(ne)
	var cmap := {}
	b.draw_pile = _copy_cards(draw_pile, cmap)
	b.hand = _copy_cards(hand, cmap)
	b.discard_pile = _copy_cards(discard_pile, cmap)
	b.exhaust_pile = _copy_cards(exhaust_pile, cmap)
	b.codex = _copy_cards(codex, cmap)
	b.codex_used = codex_used.duplicate()
	b.energy = energy
	b.load_meter = load_meter
	b.turn = turn
	b.result = result
	b.pass_mods = pass_mods.duplicate()
	b.stored_mods = stored_mods.duplicate()
	b.last_damage = last_damage
	b.turn_damage = turn_damage
	b.played_this_turn = played_this_turn
	b.backlash_count = backlash_count
	return b


static func _copy_cards(arr: Array, cmap: Dictionary) -> Array:
	var out: Array = []
	for c in arr:
		if not cmap.has(c):
			cmap[c] = c.copy()
		out.append(cmap[c])
	return out
