## 不开窗口验证战斗规则。运行方式（在项目目录下）：
##   godot --headless --script res://tests/test_runner.gd
## 全部通过时退出码为 0。改了规则就跑一遍，这是最便宜的防回归手段。
extends SceneTree

const GameData = preload("res://scripts/core/game_data.gd")
const Battle = preload("res://scripts/core/battle.gd")
const Card = preload("res://scripts/core/card.gd")
const RP = preload("res://scripts/core/rune_program.gd")
const AI = preload("res://scripts/sim/ai_player.gd")
const RunMap = preload("res://scripts/core/run_map.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const AutoRun = preload("res://scripts/sim/auto_run.gd")

var failures := 0
var passed := 0


func _init() -> void:
	var data = GameData.load_all()
	test_compile(data)
	test_condition_text(data)
	test_pass_and_split(data)
	test_echo_and_finisher(data)
	test_triggers(data)
	test_board_triggers(data)
	test_amplify_adds(data)
	test_burn_zone(data)
	test_load_and_backlash(data)
	test_enemy_passives(data)
	test_clone_independent(data)
	test_codex(data)
	test_codex_deck(data)
	test_relics(data)
	test_relic_rewards(data)
	test_ai_battles(data)
	test_map(data)
	test_run(data)
	test_record(data)
	test_shop_and_events(data)
	print("\n通过 %d 项，失败 %d 项" % [passed, failures])
	quit(1 if failures > 0 else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failures += 1
		print("✗ 失败：", what)


func r(id: String, level := 1) -> Dictionary:
	return { "id": id, "level": level }


## 造一场只有固定手牌的战斗，方便测试
func make(data, hand_cards: Array, encounter := "e_moss_bone") -> RefCounted:
	var b = Battle.new()
	b.setup(data, encounter, [], 1, -1, [])
	b.hand.clear()
	b.draw_pile.clear()
	b.discard_pile.clear()
	b.pass_mods = []
	for c in hand_cards:
		b.hand.append(c)
	b.energy = 10
	b.load_meter = 0
	for e in b.enemies:
		e.block = 0
	return b


func card(frame: String, runes: Array) -> RefCounted:
	return Card.new(frame, runes)


func test_compile(data) -> void:
	var p := RP.compile(data, [r("power"), r("slash"), r("on_hit"), r("guard")])
	check(p.segments.size() == 2, "触发器开出第二段")
	check(p.segments[0].items.size() == 1 and p.segments[0].items[0].mods.size() == 1, "加力修饰斩击")
	check(p.dangling.is_empty(), "没有悬空")
	var p2 := RP.compile(data, [r("slash"), r("power")])
	check(p2.dangling == [1], "末尾的修饰悬空")
	var p3 := RP.compile(data, [r("freq"), r("slash")])
	check(p3.dangling == [0], "频次后面不是触发 → 悬空")
	var p4 := RP.compile(data, [r("freq"), r("on_hit"), r("guard")])
	check(p4.segments[1].freq == 1, "频次 +1 记在触发上")


func test_pass_and_split(data) -> void:
	var a = card("opener", [r("pass"), r("ignite")])
	var b2 = card("basic", [r("split"), r("slash")])
	var b = make(data, [a, b2])
	b.play_card(0, 0)
	check(b.pass_mods.size() == 1, "引火把点燃放进传递槽")
	var hp0: int = b.enemies[0].hp
	var hp1: int = b.enemies[1].hp
	b.play_card(0, 0)
	check(b.enemies[0].hp == hp0 - 6 and b.enemies[1].hp == hp1 - 6, "分裂斩打两个敌人各 6")
	check(b.enemies[0].burn == 3 and b.enemies[1].burn == 3, "收到的点燃作用在两个目标上")
	check(b.pass_mods.is_empty(), "传递用完即清空")
	check(b.last_damage == 12, "返回值：上一张伤害 12")


func test_echo_and_finisher(data) -> void:
	var s1 = card("basic", [r("slash")])
	var echo = card("basic", [r("amplify"), r("echo")])
	var b = make(data, [s1, echo])
	b.play_card(0, 0)
	var hp: int = b.enemies[0].hp
	b.play_card(0, 0)
	check(b.enemies[0].hp == hp - 6, "回响：6 的 50% = 3，增幅翻倍 = 6")
	var fin = card("finisher", [r("echo")])
	var b2 = make(data, [card("basic", [r("slash")]), card("basic", [r("slash")]), fin])
	b2.play_card(0, 1)
	b2.play_card(0, 1)
	var hp2: int = b2.enemies[0].hp
	b2.play_card(0, 0)
	check(b2.enemies[0].hp == hp2 - 6, "收尾框：读本回合总和 12 的 50% = 6")
	var b3 = make(data, [card("basic", [r("echo")])])
	var hp3: int = b3.enemies[0].hp
	b3.play_card(0, 0)
	check(b3.enemies[0].hp == hp3, "第一张就打回响：没有上一张，伤害 0")


func test_triggers(data) -> void:
	# 敌人倒下时：在手牌里就触发，谁打死的都算，每回合 1 次
	var watcher = card("basic", [r("on_kill"), r("guard")])
	var b = make(data, [card("basic", [r("split"), r("slash")]), watcher], "e_rats")
	b.enemies[0].hp = 5
	b.enemies[1].hp = 5
	b.play_card(0, 0)
	check(not b.enemies[0].is_alive() and not b.enemies[1].is_alive() and b.result == "", "分裂斩打死两只老鼠")
	check(b.player.block == 10, "敌人倒下时：手里的卡触发 1 次（守护 5×2=10），第二个倒下不再触发")
	var c2 = card("large", [r("split"), r("slash"), r("on_hit"), r("guard")])
	var b2 = make(data, [c2])
	b2.play_card(0, 0)
	check(b2.player.block == 8, "命中两次，但命中时每次打出只触发 1 次（守护 5×1.5≈8）")
	var c3 = card("large", [r("split"), r("slash"), r("freq"), r("on_hit"), r("guard")])
	var b3 = make(data, [c3])
	b3.play_card(0, 0)
	check(b3.player.block == 16, "频次 +1：命中时触发 2 次")


func test_board_triggers(data) -> void:
	var warm = card("basic", [r("turn_end"), r("guard")])
	var b = make(data, [warm])
	b.play_card(0, 0)
	check(b.player.block == 0, "余温打出时什么也不做")
	var b2 = make(data, [card("basic", [r("turn_end"), r("guard")])])
	b2.enemies[0].intents = [{ "type": "block", "value": 1 }]
	b2.enemies[1].intents = [{ "type": "block", "value": 1 }]
	b2.end_turn()
	check(b2.log_lines.any(func(l): return l.contains("获得 8 格挡")), "留在手里：回合结束时获得 5×1.5≈8 格挡")


func test_amplify_adds(data) -> void:
	var c = card("focus", [r("amplify"), r("amplify"), r("slash")])
	var b = make(data, [c])
	b.enemies[0].hp = 100
	var hp: int = b.enemies[0].hp
	b.play_card(0, 0)
	check(b.enemies[0].hp == hp - 27, "两个增幅是 ×3，再乘专注 ×1.5：6×3×1.5=27")


func test_burn_zone(data) -> void:
	var ember = card("ember", [r("slash"), r("on_burned"), r("guard")])
	var b = make(data, [ember])
	var hp: int = b.enemies[0].hp
	b.play_card(0, 0)
	check(b.enemies[0].hp == hp - 12, "余烬框数值 ×2")
	check(b.exhaust_pile.size() == 1, "余烬打出后进烧毁区")
	check(b.player.block == 20, "被烧毁时：守护 5×2(补偿)×2(余烬)=20")
	var sac = card("opener", [r("sacrifice")])
	var curse = Card.new("curse", [], "诅咒")
	var b2 = make(data, [sac, curse, card("basic", [r("recover")])])
	b2.energy = 1
	b2.play_card(0, 0)
	check(b2.energy == 3 and b2.exhaust_pile.has(curse), "献祭优先烧诅咒，+2 能量")
	b2.exhaust_pile.append(card("basic", [r("slash")]))
	b2.play_card(0, 0)
	check(b2.hand.size() == 1, "回收：从烧毁区取回一张")


func test_load_and_backlash(data) -> void:
	var big = card("grand", [r("amplify"), r("heavy"), r("amplify"), r("heavy")])
	var b = make(data, [big])
	b.play_card(0, 0)
	check(b.backlash_count == 1, "负荷 6+6=12 ≥ 12 → 反噬 1 次")
	check(b.load_meter == 0, "反噬后负荷扣掉阈值")
	check(b.enemies[1].strength == 2, "反噬：敌人力量 +2")


func test_enemy_passives(data) -> void:
	var b = make(data, [card("basic", [r("jab")])], "e_thorns")
	b.play_card(0, 0)
	check(b.player.hp == 60 - 4, "棘背兽：连刺命中 2 次，反伤 2×2")
	var b2 = make(data, [card("basic", [r("slash")])], "e_sentinels")
	b2.enemies[0].hp = 3
	b2.play_card(0, 0)
	check(b2.enemies[1].strength == 4 and b2.enemies[1].block == 10, "哨卫共鸣")


func test_clone_independent(data) -> void:
	var b = make(data, [card("basic", [r("slash")])])
	var c = b.clone()
	c.play_card(0, 0)
	check(b.hand.size() == 1 and b.enemies[0].hp == b.enemies[0].max_hp, "试打不影响原战斗")


func test_ai_battles(data) -> void:
	var wins := 0
	for i in 5:
		var b = Battle.new()
		b.quiet = true
		b.setup(data, "e_moss_bone", [], i)
		AI.play_battle(b, 40)
		if b.result == "win":
			wins += 1
	check(wins >= 3, "AI 用起始牌组打普通战，5 局至少赢 3 局（实际 %d）" % wins)


func test_map(data) -> void:
	var all_ok := true
	for sd in 30:
		var rng := RandomNumberGenerator.new()
		rng.seed = sd
		var m := RunMap.generate(rng, data.run.map)
		# 每个节点都能走到 Boss，且只连向下一层
		for id in m.nodes:
			var n: Dictionary = m.nodes[id]
			if id == "boss":
				continue
			if n.next.is_empty():
				all_ok = false
			for nid in n.next:
				if m.nodes[nid].floor != n.floor + 1:
					all_ok = false
			if n.floor == 0 and n.type != "combat":
				all_ok = false
			if n.floor == m.floors - 1 and n.type != "rest":
				all_ok = false
		if RunMap.start_nodes(m).is_empty():
			all_ok = false
	check(all_ok, "30 张随机地图：都连得通，第一层是战斗，Boss 前是休息")


func test_run(data) -> void:
	var run = RunState.new()
	run.start(data, 7)
	var first: String = run.choices()[0]
	run.enter(first)
	check(run.node(first).type == "combat", "第一步是战斗")
	run.after_battle("win", 40)
	check(run.hp == 40, "生命跨战斗保留")
	var opts: Array = run.reward_options()
	check(opts.size() == 3 and opts.all(func(o): return o.type == "card" and not o.card.runes.is_empty()), "普通战斗：3 张预制卡选 1，都带符文")
	check(run.bonus_rune() != null, "普通战斗另送 1 个符文")
	run.take(opts[0])
	check(run.deck.size() == data.starting_deck.size() + 1, "选中的预制卡进牌组")
	check(run.codex.size() == 1 and int(run.codex[0].slots) == 4 and run.codex[0].runes.size() == 2, "开局 1 张法典卡：4 槽，预装 2 个符文")
	var ci := 0
	run.codex[ci].runes = []
	run.rune_bag = [r("slash"), r("power"), r("on_hit"), r("guard")]
	run.socket(ci, 0)
	run.socket(ci, 0, 0)
	check(RP.program_text(data, Card.from_dict(run.codex[ci])) == "加力 斩击", "编程台：加力插到斩击前面")
	run.move_rune(ci, 0, 1)
	check(run.codex[ci].runes[0].id == "slash", "编程台：调换顺序")
	check(run.unsocket(ci, 0) and run.codex[ci].runes.size() == 1 and run.rune_bag.size() == 3, "编程台：法典卡随时可以拆，符文回背包")
	run.rune_bag = [r("slash"), r("slash"), r("slash"), r("slash"), r("slash")]
	var ok_count := 0
	for k in 5:
		if run.socket(ci, 0):
			ok_count += 1
	check(ok_count == 3 and run.free_slots(ci) == 0, "槽位满了就不能再镶")
	check(run.expand_codex(ci) and run.free_slots(ci) == 1, "法典扩槽 +1")
	# 精英：第一次送第二张法典卡，之后扩槽
	run.map.nodes[run.current].type = "elite"
	run.after_battle("win", 40)
	check(run.codex.size() == 2 and not run.bonus_notes.is_empty(), "第一次赢精英：得到第二张法典卡")
	var before: int = int(run.codex[1].slots)
	run.after_battle("win", 40)
	check(run.codex.size() == 2 and int(run.codex[1].slots) == before + 1, "之后赢精英：槽位最少的法典卡 +1 槽")
	run.map.nodes[run.current].type = "combat"
	ci = run.deck.size() - 1
	run.hp = 40
	check(run.rest_heal() == 18 and run.hp == 58, "休息回复 30% 生命")
	var n_deck: int = run.deck.size()
	var n_bag: int = run.rune_bag.size()
	var n_runes: int = run.deck[ci].runes.size()
	check(run.remove_card(ci) and run.deck.size() == n_deck - 1 and run.rune_bag.size() == n_bag + n_runes, "休息烧牌：卡没了，符文退回背包")
	var lv: int = run.deck[0].runes[0].level
	run.upgrade_card(0)
	check(run.deck[0].runes[0].level == lv + 1, "强化：符文 +1 级")
	check(data.starting_deck[0].runes[0].level == 1, "强化不会改到原始数据")
	var finished := 0
	for sd in 3:
		var r = AutoRun.play(data, sd)
		if r.result != "":
			finished += 1
	check(finished == 3, "AI 能自动打完 3 整局")


## 条件修饰（首发、连段）在描述里要写出来，不然条件不满足时玩家看不到
func test_condition_text(data) -> void:
	var c = Card.from_dict({ "frame": "basic", "runes": [r("combo"), r("slash")], "name": "" })
	var t: String = RP.preview_text(data, c)
	check(t.contains("连段 ×1.5 还差 2 张"), "描述：连段未生效时也会写出来")
	var b = Battle.new()
	b.quiet = true
	var deck: Array = []
	for i in 5:
		deck.append({ "frame": "warden", "runes": [r("turn_end"), r("guard"), r("guard")], "name": "" })
	b.setup(data, "e_moss_bone", deck, 1)
	var pre: int = b.preview_turn_end_block()
	check(pre > 0 and b.player.block == 0, "界面提示：预演回合结束格挡，不影响真实战斗")


## 游玩记录：整局打完能导出走过的每个节点和最终牌组
func test_record(data) -> void:
	var run = load("res://scripts/sim/auto_run.gd").play(data, 4242)
	var rec: Dictionary = run.to_record()
	var first: Dictionary = rec.path[0]
	check(rec.path.size() == run.visited.size() and first.has("encounter") and first.has("result") and first.has("turns"), "游玩记录：每个节点都有遭遇和战果")
	check(rec.deck.size() == run.deck.size() + run.codex.size() and JSON.stringify(rec) != "", "游玩记录：最终牌组（含法典卡）可导出为 JSON")


## 金币、商店、随机事件
func test_shop_and_events(data) -> void:
	var run = RunState.new()
	run.start(data, 99)
	check(run.gold == int(data.run.gold.start), "开局金币")
	var first: String = run.choices()[0]
	run.enter(first)
	run.after_battle("win", run.hp)
	var span: Array = data.run.gold.combat
	check(run.last_gold_gain >= int(span[0]) and run.last_gold_gain <= int(span[1]) and run.gold == int(data.run.gold.start) + run.last_gold_gain, "普通战斗给金币")
	# 商店
	run.map.nodes[first].type = "shop"
	run._make_shop()
	check(run.shop.size() == int(data.run.shop.rune_slots) + int(data.run.shop.card_slots) + int(data.run.shop.relic_slots), "商店货架数量")
	run.gold = 1000
	var bag: int = run.rune_bag.size()
	check(run.buy(0) and run.rune_bag.size() == bag + 1 and not run.buy(0), "买符文进背包，同一件不能买两次")
	var deck_n: int = run.deck.size()
	var ci: int = run.shop.map(func(it): return it.type).rfind("card")
	check(run.buy(ci) and run.deck.size() == deck_n + 1, "买预制卡进牌组")
	var ri: int = run.shop.map(func(it): return it.type).find("relic")
	check(ri >= 0 and run.buy(ri) and run.relics.has(run.shop[ri].relic), "买遗物")
	run.gold = 0
	check(not run.buy(1), "金币不够买不了")
	run.gold = 1000
	var p1: int = run.remove_price()
	check(run.buy_remove(0) and run.remove_price() == p1 + int(data.run.shop.remove_step), "商店烧牌，每次涨价")
	check(run.can_unsocket(), "商店里可以拆符文")
	# 事件
	run.map.nodes[first].type = "event"
	run.event_id = "blood_altar"
	run.hp = 5
	check(not run.can_choose(0), "生命不够不能献血")
	run.hp = 40
	var g: int = run.gold
	run.choose_event(0)
	check(run.hp == 30 and run.gold == g + 65, "血祭坛：-10 生命 +65 金币")
	run.event_id = "ambush"
	var res: Dictionary = run.choose_event(0)
	check(res.fight and data.enemies.encounters[run.encounter_for(first)].tier == "normal", "伏击：打一场普通战斗")
	run.event_id = "workshop"
	run.map.nodes[first].type = "event"
	run.event_unsocket = false
	run.choose_event(0)
	check(run.can_unsocket(), "废弃的工坊：可以拆符文")
	run.event_id = "odd_frame"
	var n: int = run.deck.size()
	run.choose_event(0)
	check(run.deck.size() == n + 2 and run.deck[-1].frame == "curse", "古怪的卡：一张预制卡 + 诅咒")
	# 地图上会出现商店和事件
	var seen := {}
	for i in 30:
		var m = RunMap.generate(RandomNumberGenerator.new(), data.run.map)
		for id in m.nodes:
			seen[m.nodes[id].type] = true
	check(seen.has("shop") and seen.has("event"), "地图会生成商店和事件节点")


## 法典卡：常驻法典栏，每回合每张能打一次，不进牌堆
## 法典放进牌堆（默认）：和普通卡一样抽打弃，第一回合一定在手里
func test_codex_deck(data) -> void:
	var old = data.config.get("codex_mode", "zone")
	data.config.codex_mode = "deck"
	var b = Battle.new()
	b.quiet = true
	b.setup(data, "e_moss_bone", [], 5)
	check(b.codex.is_empty(), "牌堆模式：法典栏是空的")
	var i: int = b.hand.map(func(c): return c.is_codex(data)).find(true)
	check(i >= 0, "牌堆模式：第一回合法典一定在手里")
	var total: int = b.draw_pile.size() + b.hand.size() + b.discard_pile.size()
	check(total == data.starting_deck.size() + 1, "牌堆模式：法典算进牌组张数")
	var c = b.hand[i]
	check(b.play_card(i, 0) and b.discard_pile.has(c), "牌堆模式：打出后进弃牌堆")
	data.config.codex_mode = old


func test_codex(data) -> void:
	var old_mode = data.config.get("codex_mode", "zone")
	data.config.codex_mode = "zone"
	var b = Battle.new()
	b.quiet = true
	b.setup(data, "e_moss_bone", [], 3)
	check(b.codex.size() == 1 and b.codex[0].is_codex(data), "默认带开局法典卡")
	var total: int = b.draw_pile.size() + b.hand.size() + b.discard_pile.size()
	check(total == data.starting_deck.size(), "法典卡不在牌堆里")
	var hp: int = b.enemies[0].hp
	check(not b.can_play_codex(0), "没充能时法典不能打")
	b.charge = b.codex_charge_need()
	check(b.play_codex(0, 0), "充能后能打出法典卡")
	# 灼烧 5 层，再引爆 5×2 = 10 伤害
	check(b.enemies[0].hp == hp - 10 and b.enemies[0].burn == 0, "火之法典：灼烧 5 再引爆 10")
	check(not b.can_play_codex(0) and b.codex.size() == 1, "同一回合不能再打，打完还在法典栏")
	check(not b.discard_pile.has(b.codex[0]), "法典卡不进弃牌堆")
	b.end_turn()
	if b.result == "":
		check(b.charge == 0 and not b.can_play_codex(0), "下回合充能清零")
		b.charge = b.codex_charge_need()
		check(b.can_play_codex(0), "下回合充能后又能打")
	# 法典卡上的「回合结束时」在法典栏里也会触发
	var b2 = Battle.new()
	b2.quiet = true
	b2.setup(data, "e_moss_bone", [], 3, -1, [{ "name": "守", "frame": "codex", "slots": 4, "runes": [r("slash"), r("turn_end"), r("guard")] }])
	b2.hand.clear()
	check(b2.preview_turn_end_block() == 0, "没打出过的法典：回合结束时不触发")
	b2.codex_used[0] = true
	check(b2.preview_turn_end_block() > 0, "打出过的法典：回合结束时触发")
	# 普通卡打出才充能，诅咒不算
	var b4 = make(data, [card("basic", [r("slash")]), Card.new("curse", [], "诅咒")])
	b4.play_card(0, 0)
	b4.play_card(0, 0)
	check(b4.charge == 1, "普通卡充能，诅咒不算")
	# 传递能交给法典卡
	var b3 = make(data, [card("opener", [r("pass"), r("amplify")])])
	b3.codex = [Card.from_dict({ "name": "斩", "frame": "codex", "slots": 4, "runes": [r("slash")] })]
	b3.codex_used = [false]
	b3.play_card(0, 0)
	b3.charge = 2
	var hp3: int = b3.enemies[0].hp
	b3.play_codex(0, 0)
	check(b3.enemies[0].hp == hp3 - 12, "预制卡把增幅传递给法典卡：6 ×2 = 12")
	data.config.codex_mode = old_mode


## 带遗物的战斗：make() 之后装上遗物，再补发一次「战斗开始」
func with_relics(b, ids: Array) -> RefCounted:
	b.relics = ids
	b._build_rules()
	b.relic_once = {}
	b._hook("battle_start")
	return b


func test_relics(data) -> void:
	# 每件遗物都要在数据里有名字、稀有度、簇、说明，而且至少有 hooks 或 rules
	for id in data.relics.relics:
		var d: Dictionary = data.relics.relics[id]
		check(d.has("name") and d.has("rarity") and d.has("cluster") and d.has("text") and (d.has("hooks") or d.has("rules")), "遗物数据完整：" + id)
	# 磨刀石：力量 +1，斩击 6 → 7；连刺每段都 +1
	var b = with_relics(make(data, [card("basic", [r("slash")]), card("basic", [r("jab")])]), ["whetstone"])
	check(b.player.strength == 1, "磨刀石：战斗开始力量 +1")
	var hp: int = b.enemies[0].hp
	b.play_card(0, 0)
	check(b.enemies[0].hp == hp - 7, "力量让斩击 +1")
	hp = b.enemies[0].hp
	b.play_card(0, 0)
	check(b.enemies[0].hp == hp - 8, "力量对连刺每段都 +1：(3+1)×2")
	# 千刃：连刺 3 段，每段 3-2 = 1
	b = with_relics(make(data, [card("basic", [r("jab")])]), ["thousand_blades"])
	hp = b.enemies[0].hp
	b.play_card(0, 0)
	check(b.enemies[0].hp == hp - 3, "千刃：连刺变 3 段 ×1")
	# 火种匣：第一次挂燃烧 +4，第二次不加
	b = with_relics(make(data, [card("basic", [r("scorch")]), card("basic", [r("scorch")])]), ["ember_box"])
	b.play_card(0, 0)
	check(b.enemies[0].burn == 9, "火种匣：第一次燃烧 5+4")
	b.play_card(0, 0)
	check(b.enemies[0].burn == 14, "火种匣每场只响一次")
	# 余烬之心：燃烧不衰减、上限 30
	b = with_relics(make(data, []), ["ember_heart"])
	b.enemies[0].burn = 3
	b.enemies[0].hp = 200
	b.end_turn()
	check(b.enemies[0].burn == 3, "余烬之心：燃烧不再 -1")
	check(b._add_burn(b.enemies[0], 50) == 27 and b.enemies[0].burn == 30, "余烬之心：最多 30 层")
	# 泄压阀：阈值 12-4 = 8，反噬改成全体 12 伤害，敌人不加力量
	b = with_relics(make(data, []), ["relief_valve"])
	check(b.load_threshold() == 8, "泄压阀：阈值 -4")
	var hps: Array = b.enemies.map(func(e): return e.hp)
	b.add_load(8)
	check(b.enemies[0].hp == hps[0] - 8 and b.enemies[1].hp == hps[1] - 8 and b.enemies[0].strength == 0, "泄压阀：反噬变成全体 8 伤害")
	# 逆火：反噬时自己 +2 力量，敌人照样 +2
	b = with_relics(make(data, []), ["backfire"])
	b.add_load(12)
	check(b.player.strength == 2 and b.enemies[0].strength == 2, "逆火：反噬时你也 +2 力量")
	# 压力计：进入过热（8/12）获得 5 格挡，只在跨进去那一下
	b = with_relics(make(data, []), ["gauge"])
	b.add_load(8)
	check(b.overheated and b.player.block == 4, "压力计：进入过热 +4 格挡")
	b.add_load(1)
	check(b.player.block == 4, "已经过热不重复触发")
	# 冷凝核：冷却 3 点 → 6 格挡
	b = with_relics(make(data, [card("basic", [r("cool")])]), ["condenser"])
	b.load_meter = 5
	b.play_card(0, 0)
	check(b.player.block == 6, "冷凝核：冷却 1 点 = 2 格挡")
	# 临界之心：过热时 +30%：斩击 6 → 8
	b = with_relics(make(data, [card("basic", [r("slash")])]), ["critical_heart"])
	b.add_load(8)
	hp = b.enemies[0].hp
	b.play_card(0, 0)
	check(b.enemies[0].hp == hp - 8, "临界之心：过热时 6 ×1.3 = 8")
	# 炉心：过热时燃烧翻倍
	b = with_relics(make(data, [card("basic", [r("scorch")])]), ["furnace"])
	b.add_load(8)
	b.play_card(0, 0)
	check(b.enemies[0].burn == 10, "炉心：过热时灼烧 5 → 10")
	# 棘甲：敌人每段攻击被反刺 3
	b = with_relics(make(data, []), ["thorn_mail"])
	check(b.player.thorns == 3, "棘甲：反刺 3")
	# 镜盾：格挡留一半
	b = with_relics(make(data, []), ["mirror_shield"])
	b.player.block = 40
	b.start_player_turn()
	check(b.player.block == 20, "镜盾：回合开始保留一半格挡")
	# 不灭信使：传递槽跨回合
	b = with_relics(make(data, [card("opener", [r("pass"), r("amplify")])]), ["courier"])
	b.play_card(0, 0)
	b.end_turn()
	if b.result == "":
		check(b.pass_mods.size() == 1, "不灭信使：传递留到下回合")
	# 双路由：两张卡都吃到增幅
	b = with_relics(make(data, [card("opener", [r("pass"), r("amplify")]), card("basic", [r("slash")]), card("basic", [r("slash")])]), ["router"])
	b.play_card(0, 0)
	hp = b.enemies[0].hp
	b.play_card(0, 0)
	check(b.enemies[0].hp == hp - 12, "双路由：第一张收到增幅 ×2")
	hp = b.enemies[0].hp
	b.play_card(0, 0)
	check(b.enemies[0].hp == hp - 12 and b.pass_mods.is_empty(), "双路由：第二张也收到，然后用完")
	# 双重编程：段首的增幅也作用于后面的效果
	b = with_relics(make(data, [card("large", [r("amplify"), r("slash"), r("slash")])]), ["dual_program"])
	hp = b.enemies[0].hp
	b.play_card(0, 0)
	check(b.enemies[0].hp == hp - 24, "双重编程：两个斩击都 ×2")
	# 回声室：回响读上两张
	b = with_relics(make(data, [card("basic", [r("slash")]), card("basic", [r("slash")]), card("basic", [r("echo")])]), ["echo_chamber"])
	b.play_card(0, 0)
	b.play_card(0, 0)
	hp = b.enemies[0].hp
	b.play_card(0, 0)
	check(b.enemies[0].hp == hp - 6, "回声室：读 6+6 的 50%")
	# 骨灰瓮 + 焚书：烧毁卡 → 能量 +1、全体燃烧 (1+1)×4
	b = with_relics(make(data, [card("ember", [r("slash")])]), ["urn", "burning_book"])
	var en: int = b.energy
	b.play_card(0, 0)
	check(b.energy == en - 1 + 1, "骨灰瓮：烧毁时能量 +1")
	check(b.enemies[1].burn == 8, "焚书：烧毁 1 费卡，全体燃烧 8")
	# 诅咒容器：诅咒 0 费，打出负荷 -3
	b = with_relics(make(data, [Card.new("curse", [], "诅咒")]), ["curse_vessel"])
	b.load_meter = 5
	b.energy = 0
	check(b.can_play(0), "诅咒容器：诅咒 0 费")
	b.play_card(0, 0)
	check(b.load_meter == 2, "诅咒容器：打出诅咒负荷 -3")
	# 凤凰羽：开局弃牌堆 1 诅咒；回合结束烧毁区最早的一张回抽牌堆
	b = with_relics(make(data, [card("ember", [r("slash")])]), ["phoenix"])
	check(b.discard_pile.size() == 1, "凤凰羽：开局塞 1 诅咒")
	b.play_card(0, 0)
	b.end_turn()
	if b.result == "":
		check(b.exhaust_pile.is_empty(), "凤凰羽：烧毁的卡回来了")
	# 沙漏：第一张是 0 费 → 抽 1
	b = with_relics(make(data, [card("opener", [r("slash")])]), ["hourglass"])
	b.draw_pile = [card("basic", [r("slash")]), card("basic", [r("slash")]), card("basic", [r("slash")])]
	b.play_card(0, 0)
	check(b.hand.size() == 2, "沙漏 + 起手：0 费首张抽 2（起手 1 + 沙漏 1）")
	# 第七乐章：第 7 张打两次
	b = with_relics(make(data, [card("basic", [r("slash")])]), ["seventh"])
	b.played_this_turn = 6
	b.enemies[0].hp = 100
	b.play_card(0, 0)
	check(b.enemies[0].hp == 88, "第七乐章：第 7 张斩击打两次")
	# 预览和实际一致：力量算进卡面预览
	b = with_relics(make(data, [card("basic", [r("slash")])]), ["whetstone"])
	check(RP.preview_text(data, b.hand[0], b).contains("7 伤害"), "预览算进力量")
	# 克隆带着遗物
	var c = b.clone()
	check(c.relics == b.relics and c.rule("extra_hits", 0) == 0 and c.player.strength == 1, "克隆保留遗物和规则")


func test_relic_rewards(data) -> void:
	var run = RunState.new()
	run.start(data, 7)
	var first: String = run.choices()[0]
	run.enter(first)
	run.map.nodes[first].type = "treasure"
	run.map.nodes[first].floor = 2
	var opts: Array = run.reward_options()
	check(opts.size() == 3 and opts.all(func(o): return o.type == "relic"), "宝箱：3 件遗物选 1")
	check(opts.all(func(o): return data.relic_def(o.relic).rarity != "throne"), "普通宝箱不出王座遗物")
	run.take(opts[0])
	check(run.relics.size() == 1, "拿到遗物")
	run.map.nodes[first].floor = 6
	opts = run.reward_options()
	check(opts.size() == 3 and opts.all(func(o): return data.relic_def(o.relic).rarity == "throne"), "第 7 层王座宝箱：3 件王座遗物")
	# 精英必掉 1 件
	run.map.nodes[first].type = "elite"
	var n: int = run.relics.size()
	run.after_battle("win", run.hp)
	check(run.relics.size() == n + 1, "精英必掉遗物")
	# 掉落偏向：法典全是火符文时，宝箱至少 1 件火簇
	var run2 = RunState.new()
	run2.start(data, 11)
	var f2: String = run2.choices()[0]
	run2.enter(f2)
	run2.map.nodes[f2].type = "treasure"
	run2.map.nodes[f2].floor = 2
	check(run2.deck_clusters()[0] == "火", "开局法典是火簇")
	var fire := run2.reward_options().filter(func(o): return data.relic_def(o.relic).cluster == "火")
	check(fire.size() >= 1, "宝箱掉落偏向：至少 1 件火簇")
	check(run2.to_record().has("relics"), "游玩记录里有遗物")
