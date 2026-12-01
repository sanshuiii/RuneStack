## 程序栏原型的规则：沿用正式战斗（伤害、燃烧、负荷、敌人行动都一样），
## 只是把「卡上的符文」换成一条常驻的程序栏 + 指针，手牌是驱动它的指令。
extends "res://scripts/core/battle.gd"

var proto: Dictionary          # tape.json
var tape: Array = []           # 符文 {id, level}
var steps_list: Array = []     # 编译后的「步」：{type: group, mods, effect}
var ptr := 0                   # 指针：下一个要执行的步
var last_step := -1            # 刚执行过的步（重复用）
var ideck: Array = []          # 指令卡 id
var ihand: Array = []
var idiscard: Array = []
var _dummy_card
var _frame: Dictionary


func setup_tape(p_data, p_proto: Dictionary, tape_id: String, seed_value := -1) -> void:
	proto = p_proto
	data = p_data
	tape = proto.tapes[tape_id].runes.duplicate(true)
	_compile()
	ptr = 0
	last_step = -1
	ideck = proto.deck.duplicate()
	ihand = []
	idiscard = []
	_dummy_card = Card.new("basic", [], "程序栏")
	_frame = p_data.frames.basic
	p_data.enemies.encounters["proto_tape"] = { "name": "试验", "tier": "normal", "enemies": [proto.enemy.type] }
	if seed_value >= 0:
		rng.seed = seed_value
	_ishuffle_pending = true
	setup(p_data, "proto_tape", [], seed_value, -1, [])
	enemies[0].max_hp = int(proto.enemy.hp)
	enemies[0].hp = int(proto.enemy.hp)
	_emit_changed()


var _ishuffle_pending := false


func _compile() -> void:
	steps_list = []
	for it in RP.compile(data, tape).segments[0].items:
		if it.type == "group":
			steps_list.append(it)


## 每回合：正式规则的回合开始 + 抽指令卡
func start_player_turn() -> void:
	if _ishuffle_pending:
		_shuffle(ideck)
		_ishuffle_pending = false
	super.start_player_turn()   # 里面的 draw() 已经改成抽指令卡


## 原型里「抽牌」一律是抽指令卡（洞察符文也是）
func draw(n: int) -> void:
	idraw(n)


func idraw(n: int) -> void:
	for i in n:
		if ideck.is_empty():
			if idiscard.is_empty():
				return
			ideck = idiscard
			idiscard = []
			_shuffle(ideck)
		ihand.append(ideck.pop_back())


func end_turn() -> void:
	if result != "":
		return
	idiscard.append_array(ihand)
	ihand = []
	super.end_turn()


func icard(id: String) -> Dictionary:
	return proto.cards[id]


func can_play_instr(i: int) -> bool:
	return result == "" and i >= 0 and i < ihand.size() and energy >= int(icard(ihand[i]).cost)


func play_instr(i: int, target_index := 0) -> bool:
	if not can_play_instr(i):
		return false
	var id: String = ihand.pop_at(i)
	var c := icard(id)
	energy -= int(c.cost)
	add_log("打出「%s」" % c.name)
	var target = enemies[target_index] if target_index < enemies.size() and enemies[target_index].is_alive() else first_alive_enemy()
	var out := { "damage": 0, "hits": [], "kills": [], "max_layers": 0 }
	for op in c.ops:
		if result != "":
			break
		match String(op.op):
			"run":
				for k in int(op.n):
					if result != "":
						break
					_run_step(target, float(op.get("mult", 1.0)), out)
			"skip":
				for k in int(op.n):
					_advance()
				add_log("指针跳到第 %d 步" % (ptr + 1))
			"back":
				ptr = posmod(ptr - int(op.n), steps_list.size())
				add_log("指针退回第 %d 步" % (ptr + 1))
			"repeat":
				if last_step >= 0:
					var keep := ptr
					ptr = last_step
					_run_step(target, 1.0, out)
					ptr = keep
			"swap":
				var a := ptr % steps_list.size()
				var b := (ptr + 1) % steps_list.size()
				var tmp = steps_list[a]
				steps_list[a] = steps_list[b]
				steps_list[b] = tmp
				add_log("交换第 %d 步和第 %d 步" % [a + 1, b + 1])
			"damage":
				if target != null and target.is_alive():
					_deal(target, int(op.n) + player.strength, { "ignite": 0, "leech": 0 }, out, c.name)
			"block":
				player.block += int(op.n)
				add_log("获得 %d 格挡" % int(op.n))
			"draw":
				idraw(int(op.n))
			"load":
				add_load(int(op.n))
		if target == null or not target.is_alive():
			target = first_alive_enemy()
	idiscard.append(id)
	prev_damage = last_damage
	last_damage = out.damage
	turn_damage += out.damage
	played_this_turn += 1
	_check_result()
	_emit_changed()
	return true


func _advance() -> void:
	ptr += 1
	if ptr >= steps_list.size():
		ptr = 0
		var w := int(proto.get("wrap_load", 0))
		add_log("程序栏跑完一圈，重新装填：负荷 +%d" % w)
		add_load(w)


func _run_step(target, mult: float, out: Dictionary) -> void:
	if steps_list.is_empty():
		return
	if target == null or not target.is_alive():
		target = first_alive_enemy()
		if target == null:
			return
	var g: Dictionary = steps_list[ptr]
	last_step = ptr
	steps = 0
	var ctx := { "comp": mult, "played_before": played_this_turn, "out": out }
	ctx.merge(relic_ctx(), true)
	add_log("→ 第 %d 步：%s" % [ptr + 1, step_label(g)])
	_execute_group(_dummy_card, _frame, g, target, ctx)
	_advance()


func step_label(g: Dictionary) -> String:
	var parts: Array = []
	for m in g.mods:
		parts.append(data.rune_label(m))
	parts.append(data.rune_label(g.effect))
	return "".join(parts)


func step_text(i: int, mult := 1.0) -> String:
	var ctx := { "comp": mult, "played_before": played_this_turn }
	ctx.merge(relic_ctx(), true)
	return RP.describe_group(data, _frame, steps_list[i], ctx, self)


## 预演：这张指令会执行哪几步、指针最后停在哪（悬停高亮用，不改变战斗）
func preview(i: int) -> Dictionary:
	var runs: Array = []
	var p := ptr
	var last := last_step
	var n := steps_list.size()
	for op in icard(ihand[i]).ops:
		match String(op.op):
			"run":
				for k in int(op.n):
					runs.append(p)
					last = p
					p = (p + 1) % n
			"skip":
				p = (p + int(op.n)) % n
			"back":
				p = posmod(p - int(op.n), n)
			"repeat":
				if last >= 0:
					runs.append(last)
	return { "runs": runs, "ptr": p }
