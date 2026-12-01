## 一场战斗的全部规则和状态。这里完全不涉及界面。
## 原则：逻辑和表现分离。这样可以不开窗口就用测试和模拟器验证规则（见 tests/）。
extends RefCounted

signal changed               # 状态变了，界面需要刷新
signal logged(text: String)  # 新的战斗日志
## 表现用的事件流：每一下命中、挂燃烧、引爆、组合，界面按顺序一个个播出来（打击感）
## ev.t = "hit" / "burn" / "detonate" / "burn_tick" / "combo" / "relic"；ev.target = 敌人下标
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
var codex_used_last: Array = []   # 上回合打过没有（「回合开始时」看它）
var charge := 0               # 本回合打出的普通卡数：攒够 codex_charge 张，法典才能打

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
var prev_damage := 0           # 再上一张卡的伤害（回声室用）

# 遗物与事件钩子（data/relics.json）
# 战斗里发生的事都广播成事件（_hook），遗物按 hooks 响应；rules 改写允许被改写的那几条规则（rule()）
var relics: Array = []         # 遗物 id
var rules := {}                # 所有遗物的 rules 合并后的结果
var relic_once := {}           # "id:hook下标" → 这场 / 这回合已经响过
var overheated := false        # 负荷 ≥ 阈值 2/3
var pass_is_copy := false      # 双路由：传递槽里是复制出来的第二份
var _hook_depth := 0
var _chain := {}               # 同一条链里每件遗物只响一次

# 统计（模拟器用）
var backlash_count := 0
var steps := 0


## codex_cards：法典卡（字典数组）；不传就用 run.json 里开局那张
func setup(p_data, encounter_id := "", deck: Array = [], seed_value: int = -1, player_hp: int = -1, codex_cards = null, relic_ids: Array = []) -> void:
	data = p_data
	relics = relic_ids.duplicate()
	_build_rules()
	relic_once = {}
	overheated = false
	pass_is_copy = false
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
	var codex_in_deck := String(data.config.get("codex_mode", "zone")) == "deck"
	for d in codex_cards:
		if not codex_in_deck:
			codex.append(Card.from_dict(d))
	codex_used = []
	codex_used.resize(codex.size())
	codex_used.fill(false)
	codex_used_last = codex_used.duplicate()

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
	if codex_in_deck:
		# 法典洗进牌堆，但第一回合一定在手里（固有），开局不至于空等
		for d in codex_cards:
			innate.append(Card.from_dict(d))
	_shuffle(draw_pile)
	draw_pile.append_array(innate)   # 固有：放在牌堆顶，第一回合一定抽到

	load_meter = 0
	turn = 0
	result = ""
	pass_mods = []
	stored_mods = []
	backlash_count = 0
	log_lines.clear()
	_hook("battle_start")
	start_player_turn()


# ---------------------------------------------------------------- 回合流程

func start_player_turn() -> void:
	turn += 1
	energy = int(data.config.energy_per_turn)
	player.block = int(player.block * float(rule("block_keep", 0.0)))
	load_meter = max(0, load_meter - int(data.config.load_decay_per_turn) - int(rule("load_decay", 0)))
	_update_overheat()
	played_this_turn = 0
	charge = 0
	codex_used_last = codex_used.duplicate()
	codex_used.fill(false)
	combos_this_turn = []
	board_fires = {}
	turn_damage = 0
	last_damage = 0
	prev_damage = 0
	pass_mods = pass_mods + stored_mods if rule("pass_keep", false) else stored_mods
	stored_mods = []
	for k in relic_once.keys():
		if String(k).ends_with(":turn"):
			relic_once.erase(k)
	add_log("—— 第 %d 回合 ——" % turn)
	_hook("turn_start")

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
	return energy >= card_cost(card)


## 卡的实际费用（诅咒容器会把诅咒改成 0 费）
func card_cost(card) -> int:
	var frame: Dictionary = data.frames[card.frame_id]
	if frame.get("trait", "") == "curse" and rule("curse_free", false):
		return 0
	return int(frame.cost)


var board_fires := {}   # 「敌人倒下时」这类随时可能发生的战局触发，本回合每张卡每段已触发几次


func can_play_codex(i: int) -> bool:
	if result != "" or i < 0 or i >= codex.size() or codex_used[i]:
		return false
	if charge < codex_charge_need():
		return false
	return energy >= int(data.frames[codex[i].frame_id].cost)


## 法典要先「充能」：本回合打出几张普通卡之后才能打
func codex_charge_need() -> int:
	return int(data.config.get("codex_charge", 0))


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
	energy -= card_cost(card)
	hand.remove_at(hand_index)
	if frame.get("trait", "") != "curse":
		charge += 1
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
		_hook("curse_played", { "card": card })
		_exhaust(card)
		return false

	var target = enemies[target_index] if target_index >= 0 and target_index < enemies.size() else null
	if target == null or not target.is_alive():
		target = first_alive_enemy()

	var prog: Dictionary = RP.program_of(data, card)
	var received: Array = pass_mods
	var was_copy := pass_is_copy
	pass_mods = []
	pass_is_copy = false
	var out := { "damage": 0, "hits": [], "kills": [], "max_layers": 0 }
	var ctx := { "comp": 1.0, "played_before": played_before, "received": received, "received_used": false, "out": out }
	if int(rule("card_load", 0)) > 0:
		add_load(int(rule("card_load", 0)))
	run_items(card, frame, prog.segments[0].items, target, ctx)
	if played_before == 6 and rule("seventh_double", false) and result == "":
		_relic_note("seventh", "第 7 张牌，再执行一次")
		var again := ctx.duplicate()
		again.received_used = true
		run_items(card, frame, prog.segments[0].items, target if target != null and target.is_alive() else first_alive_enemy(), again)
	if not ctx.received_used and not received.is_empty():
		pass_mods = received + pass_mods   # 这张卡没有能接收的组，传递继续留给下一张
		pass_is_copy = was_copy
	elif not received.is_empty():
		_hook("receive_pass", { "card": card })
		if int(rule("pass_load", 0)) > 0:
			add_load(int(rule("pass_load", 0)))
		if rule("pass_twice", false) and not was_copy:
			_relic_note("router", "传递复制一份给下一张卡")
			pass_mods = received + pass_mods
			pass_is_copy = true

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

	prev_damage = last_damage
	last_damage = out.damage
	turn_damage += out.damage
	played_this_turn += 1
	_check_combos(card, received, out)
	_hook("card_played", { "card": card, "cost": int(frame.cost), "first": played_before == 0 })
	if frame.get("trait", "") == "opener" and played_before == 0:
		add_log("先手：抽 1 张")
		draw(1)
	return true


func end_turn() -> void:
	if result != "":
		return
	_run_board("turn_end")
	_hook("turn_end")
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
	if not rule("pass_keep", false):
		pass_mods = []

	# 燃烧结算：无视格挡，然后减 1
	for e in enemies:
		if e.is_alive() and e.burn > 0:
			var lost: int = min(e.hp, e.burn)
			e.hp -= lost
			_fx({ "t": "burn_tick", "target": enemies.find(e), "amount": lost })
			add_log("%s 受到燃烧伤害 %d" % [e.name, lost])
			if not rule("burn_no_decay", false):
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
					if player.thorns > 0 and e.is_alive():
						var back: int = e.take_damage(player.thorns)
						_fx({ "t": "hit", "target": enemies.find(e), "amount": back, "blocked": player.thorns - back, "src": "反刺" })
						add_log("反刺：%s 受到 %d 伤害" % [e.name, back])
						_after_enemy_damaged(e)
						_check_result()
						if result != "" or not e.is_alive():
							break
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
	var lead = RP.lead_mod(items) if rule("first_mod_all", false) else null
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
		gctx.merge(relic_ctx(), true)
		gctx.first_group = first
		if first and not ctx.get("received_used", true):
			gctx.extra_mods = ctx.received
			gctx.relay = frame.get("trait", "") == "relay"
			ctx.received_used = true
		if lead != null and not first:
			gctx.extra_mods = gctx.get("extra_mods", []) + [lead]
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
				for h in int(s.hits):
					_deal(t, RP.apply(v, s), s, out, def.name)
		"echo":
			var read_v: int = turn_damage if frame.get("trait", "") == "finisher" else last_damage + (prev_damage if rule("echo_two", false) else 0)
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
				var n: int = _add_burn(t, RP.apply(v, s))
				add_log("%s：%s 燃烧 +%d" % [def.name, t.name, n])
				_hook("burn_applied", { "target": t, "amount": n })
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
			_cool(v, def.name)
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
	var ign := 0
	if int(s.ignite) > 0 and t.is_alive():
		ign = _add_burn(t, int(s.ignite))
		msg += "，燃烧 +%d" % ign
	add_log(msg)
	if ign > 0:
		_hook("burn_applied", { "target": t, "amount": ign })
	if int(s.leech) > 0 and dealt > 0:
		var heal: int = min(player.max_hp - player.hp, int(dealt * int(s.leech) / 100.0))
		if heal > 0:
			player.hp += heal
			add_log("吸血：回复 %d" % heal)
	if t.passives.has("thorns") and not s.get("no_thorns", false):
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
		_hook("enemy_died", { "target": t })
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
		var ci: int = codex.find(card)
		if ci >= 0 and data.config.get("codex_passive_needs_play", false):
			# 法典上的被动：本回合（回合开始看上回合）打出过这本法典才生效
			var armed: bool = codex_used_last[ci] if event == "turn_start" else codex_used[ci]
			if not armed:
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
				add_load(data.rune_load(seg.trigger) + (int(data.config.get("codex_passive_load", 0)) if ci >= 0 else 0))
				run_items(card, frame, seg.items, t, { "comp": float(td.comp), "played_before": played_this_turn })


## 把一张卡送进烧毁区，并处理「被烧毁时」
func _exhaust(card) -> void:
	exhaust_pile.append(card)
	add_log("「%s」被烧毁" % card.display_name(data))
	_hook("card_exhausted", { "card": card })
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
	var threshold := load_threshold()
	while load_meter >= threshold and result == "":
		load_meter -= threshold
		_backlash()
	_update_overheat()


## 负荷阈值（泄压阀之类会改它）
func load_threshold() -> int:
	return max(4, int(data.config.load_threshold) + int(rule("load_threshold", 0)))


## 过热：负荷 ≥ 阈值的 2/3
func overheat_at() -> int:
	return int(ceil(load_threshold() * 2.0 / 3.0))


func _update_overheat() -> void:
	var now := load_meter >= overheat_at()
	if now and not overheated:
		overheated = true
		add_log("进入过热！")
		_hook("overheat_enter")
	elif not now and overheated:
		overheated = false
		_hook("overheat_exit")


## 冷却负荷，并广播「冷却」事件（冷凝核听它）
func _cool(v: int, src: String) -> void:
	var before := load_meter
	load_meter = max(0, load_meter - v)
	add_log("%s：负荷 -%d" % [src, before - load_meter])
	_update_overheat()
	if before > load_meter:
		_hook("cooled", { "amount": before - load_meter })


## 挂燃烧：过热 + 炉心翻倍，余烬之心有上限。返回实际加了多少
func _add_burn(t, n: int) -> int:
	if overheated and rule("overheat_burn_x2", false):
		n *= 2
	var cap := int(rule("burn_cap", 0))
	if cap > 0:
		n = clampi(cap - t.burn, 0, n)
	t.burn += n
	if n > 0:
		_fx({ "t": "burn", "target": enemies.find(t), "amount": n, "total": t.burn })
	return n


func _backlash() -> void:
	backlash_count += 1
	var dmg_all := int(rule("backlash_damage_all", 0))
	var mode := "relic_damage" if dmg_all > 0 else String(data.config.backlash_type)
	match mode:
		"relic_damage":
			add_log("【反噬】泄压！对所有敌人造成 %d 伤害" % dmg_all)
			_relic_note("relief_valve", "反噬变成全体 %d 伤害" % dmg_all)
			for e in enemies:
				if e.is_alive():
					_relic_damage(e, dmg_all, "泄压阀")
			var self_dmg := int(rule("backlash_self_damage", 0))
			if self_dmg > 0:
				player.hp = max(0, player.hp - self_dmg)
				add_log("泄压的代价：你失去 %d 生命" % self_dmg)
				_check_result()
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
	_hook("backlash")


# ---------------------------------------------------------------- 遗物：事件钩子

func _build_rules() -> void:
	rules = {}
	for id in relics:
		var def: Dictionary = data.relics.relics.get(id, {})
		for k in def.get("rules", {}):
			var v = def.rules[k]
			if typeof(v) == TYPE_BOOL:
				rules[k] = rules.get(k, false) or v
			else:
				rules[k] = rules.get(k, 0) + v   # 数值类规则叠加
	if rules.has("burn_cap") and int(rules.burn_cap) <= 0:
		rules.erase("burn_cap")


## 问一下「有没有遗物改写了这条规则」。只有 relics.json 的 _rules 清单里的规则会被问到。
func rule(name: String, default = null):
	return rules.get(name, default)


func has_relic(id: String) -> bool:
	return relics.has(id)


## 给符文数值计算用的遗物信息（预览和实际执行都用它，保证预览不骗人）
func relic_ctx() -> Dictionary:
	return {
		"strength": player.strength if player != null else 0,
		"relic_amp": float(rule("overheat_amp", 0.0)) if overheated else 0.0,
		"extra_hits": int(rule("extra_hits", 0)),
		"hit_penalty": int(rule("hit_penalty", 0)),
	}


## 广播一个事件。遗物引发的事件可以再引发别的遗物（链式反应），但同一条链里每件遗物只响一次。
func _hook(event: String, ev: Dictionary = {}) -> void:
	if relics.is_empty() or result != "":
		return
	if _hook_depth == 0:
		_chain = {}
	_hook_depth += 1
	for id in relics:
		var def: Dictionary = data.relics.relics.get(id, {})
		var hooks: Array = def.get("hooks", [])
		for hi in hooks.size():
			var h: Dictionary = hooks[hi]
			if h.on != event or _chain.has(id) or result != "":
				continue
			var once_key := "%s:%d:%s" % [id, hi, h.get("once", "")]
			if h.has("once") and relic_once.has(once_key):
				continue
			if not _relic_cond(h, ev):
				continue
			if h.has("once"):
				relic_once[once_key] = true
			_chain[id] = true
			_relic_do(id, def, h, ev)
	_hook_depth -= 1


func _relic_cond(h: Dictionary, ev: Dictionary) -> bool:
	match String(h.get("if", "")):
		"first_cost0":
			return ev.get("first", false) and int(ev.get("cost", 1)) == 0
	return true


func _relic_do(id: String, def: Dictionary, h: Dictionary, ev: Dictionary) -> void:
	var v := int(h.get("value", 0))
	match String(h.do):
		"draw":
			_relic_note(id, "抽 %d 张" % v)
			draw(v)
		"block":
			player.block += v
			_relic_note(id, "获得 %d 格挡" % v)
		"block_per_amount":
			var n: int = v * int(ev.get("amount", 0))
			player.block += n
			_relic_note(id, "获得 %d 格挡" % n)
		"energy":
			energy += v
			_relic_note(id, "能量 +%d" % v)
		"strength":
			player.strength += v
			_relic_note(id, "力量 +%d" % v)
		"thorns":
			player.thorns += v
			_relic_note(id, "反刺 +%d" % v)
		"cool":
			_relic_note(id, "负荷 -%d" % v)
			_cool(v, def.name)
		"burn_target":
			var t = ev.get("target")
			if t != null and t.is_alive():
				var n := _add_burn(t, v)
				_relic_note(id, "%s 燃烧再 +%d" % [t.name, n])
		"burn_all_by_cost":
			var c = ev.get("card")
			var n: int = v * (int(data.frames[c.frame_id].cost) + 1) if c != null else v
			_relic_note(id, "所有敌人燃烧 +%d" % n)
			for e in enemies:
				if e.is_alive():
					_add_burn(e, n)
		"recall_exhaust":
			if not exhaust_pile.is_empty():
				var c = exhaust_pile.pop_front()
				c.burned_fires = 0
				draw_pile.append(c)
				_relic_note(id, "「%s」回到抽牌堆顶" % c.display_name(data))
		"curse_discard":
			for i in v:
				discard_pile.append(Card.new("curse", [], "诅咒"))
			_relic_note(id, "弃牌堆 +%d 诅咒" % v)


## 遗物生效：写日志 + 让界面里的遗物图标闪一下
func _relic_note(id: String, what: String) -> void:
	var def: Dictionary = data.relics.relics.get(id, {})
	add_log("【%s】%s" % [def.get("name", id), what])
	_fx({ "t": "relic", "id": id })


## 遗物直接造成的伤害（不算「本回合卡牌伤害」）
func _relic_damage(t, n: int, src: String) -> void:
	_deal(t, n, { "ignite": 0, "leech": 0, "no_thorns": true }, { "damage": 0, "hits": [], "kills": [] }, src)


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
	b.codex_used_last = codex_used_last.duplicate()
	b.charge = charge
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
	b.prev_damage = prev_damage
	b.relics = relics
	b.rules = rules
	b.relic_once = relic_once.duplicate()
	b.overheated = overheated
	b.pass_is_copy = pass_is_copy
	return b


static func _copy_cards(arr: Array, cmap: Dictionary) -> Array:
	var out: Array = []
	for c in arr:
		if not cmap.has(c):
			cmap[c] = c.copy()
		out.append(cmap[c])
	return out
