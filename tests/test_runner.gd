## 不开窗口验证战斗规则。运行方式（在项目目录下）：
##   godot --headless --script res://tests/test_runner.gd
## 全部通过时退出码为 0。改了规则就跑一遍，这是最便宜的防回归手段。
extends SceneTree

const GameData = preload("res://scripts/core/game_data.gd")
const Battle = preload("res://scripts/core/battle.gd")
const Card = preload("res://scripts/core/card.gd")
const RuneProgram = preload("res://scripts/core/rune_program.gd")

var failures := 0
var passed := 0


func _init() -> void:
	var data = GameData.load_all()
	test_compile_groups(data)
	test_modifiers_and_trigger(data)
	test_cycling(data)
	test_first_double_and_amplify(data)
	test_load_backlash(data)
	test_dangling(data)
	test_full_battle_runs(data)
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
func make_battle(data, cards: Array):
	var b = Battle.new()
	b.setup(data, 1)
	b.hand = cards
	b.draw_pile = []
	b.discard_pile = []
	b.energy = 10
	b.load_meter = 0
	for e in b.enemies:
		e.block = 0
	return b


func test_compile_groups(data) -> void:
	var c := RuneProgram.compile(data, [r("split"), r("ignite"), r("slash"), r("guard"), r("guard")])
	check(c.groups.size() == 3, "双生卡示例应编译成 3 组")
	check(c.groups[0].mods.size() == 2, "第一组应带 2 个修饰")
	check(c.dangling.is_empty(), "不应有悬空符文")


func test_modifiers_and_trigger(data) -> void:
	# [分裂][点燃][斩击][命中时][闪电]：斩击 6 打两个敌人并点燃 3，每次命中再放闪电 4
	var card = Card.new("grand", [r("split"), r("ignite"), r("slash"), r("on_hit"), r("bolt")])
	var b = make_battle(data, [card])
	var e0_hp: int = b.enemies[0].hp
	var e1_hp: int = b.enemies[1].hp
	b.play_card(0, 0)
	check(b.enemies[0].hp == e0_hp - 6 - 4, "敌人 1 应受 斩击6 + 闪电4，实际掉了 %d" % (e0_hp - b.enemies[0].hp))
	check(b.enemies[1].hp == e1_hp - 6 - 4, "敌人 2 应受 斩击6 + 闪电4")
	check(b.enemies[0].burn == 3 and b.enemies[1].burn == 3, "两个敌人都应被点燃 3")
	# 负荷：组本身 分裂2+点燃1+斩击1+命中时1=5，闪电触发两次 2×2=4，共 9
	check(b.load_meter == 9, "负荷应为 9，实际 %d" % b.load_meter)


func test_cycling(data) -> void:
	# 双生卡框每次执行 2 组，共 3 组：第一次跑 组1、组2，第二次跑 组3、组1
	var card = Card.new("twin", [r("slash"), r("guard"), r("guard")])
	var b = make_battle(data, [card])
	b.play_card(0, 0)
	check(card.cursor == 2, "第一次打出后游标应在第 3 组")
	check(b.player.block == 5, "第一次应获得 5 护甲")
	b.hand = [card]
	b.play_card(0, 0)
	check(card.cursor == 1, "第二次打出后游标应回到第 2 组")
	check(b.player.block == 10, "第二次应再获得 5 护甲")


func test_first_double_and_amplify(data) -> void:
	var focus = Card.new("focus", [r("slash", 3)])  # 斩击 Lv3 = 12，聚焦翻倍 = 24
	var b = make_battle(data, [focus])
	var hp: int = b.enemies[0].hp
	b.play_card(0, 0)
	check(hp - b.enemies[0].hp == 24, "聚焦卡框应让斩击 Lv3 造成 24，实际 %d" % (hp - b.enemies[0].hp))

	var amp = Card.new("basic", [r("amplify"), r("bolt")])  # 闪电 4 ×2 = 8
	b = make_battle(data, [amp])
	hp = b.enemies[0].hp
	b.play_card(0, 0)
	check(hp - b.enemies[0].hp == 8, "增幅应让闪电造成 8")


func test_load_backlash(data) -> void:
	var card = Card.new("basic", [r("amplify", 5), r("bolt", 3)])  # 增幅 Lv5 负荷 7 + 闪电 Lv3 负荷 4 = 11
	var b = make_battle(data, [card, card])
	b.play_card(0, 0)
	check(b.load_meter == 11, "第一次负荷应为 11")
	var s0: int = b.enemies[1].strength
	b.play_card(0, 0)
	check(b.load_meter == 10, "超过阈值 12 后应扣掉 12，剩 10，实际 %d" % b.load_meter)
	check(b.enemies[1].strength == s0 + 2, "反噬应让活着的敌人力量 +2")


func test_dangling(data) -> void:
	var c := RuneProgram.compile(data, [r("slash"), r("on_hit"), r("ignite")])
	check(c.groups.size() == 1, "应只有 1 组")
	check(c.dangling.size() == 2, "命中时和点燃后面都没有效果，应悬空 2 个")


func test_full_battle_runs(data) -> void:
	# 用简单策略自动打一整场，确认流程不会卡死或报错
	var b = Battle.new()
	b.setup(data, 42)
	var safety := 0
	while b.result == "" and safety < 60:
		var played := true
		while played and b.result == "":
			played = false
			for i in b.hand.size():
				if b.can_play(i):
					b.play_card(i, 0)
					played = true
					break
		if b.result == "":
			b.end_turn()
		safety += 1
	check(b.result != "", "自动战斗应在 60 回合内分出胜负")
	print("自动战斗结果：%s，用了 %d 回合，剩余生命 %d" % [b.result, b.turn, b.player.hp])
	print("示例预览：\n" + RuneProgram.preview_text(data, Card.new("grand", [r("split"), r("ignite"), r("slash"), r("on_hit"), r("bolt")])))
