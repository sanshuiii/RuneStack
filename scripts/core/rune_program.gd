## 符文程序：把一张卡上的符文「编译」成若干段落。执行在 battle.gd 里。
##
## 规则（与设计文档一致）：
## - 一切都是触发器：一张卡 = 若干段，每段开头是一个触发器；第一段开头是隐含的「打出时」。
## - 一组 = 若干修饰 + 1 个效果。修饰只作用于紧跟的那个效果。
## - 流向（传递 / 储存）把紧跟在它后面的修饰拿走，交给下一张卡 / 下回合第一张卡。
## - 「频次」修饰放在触发前，给那个触发的次数上限 +1。
## - 找不到归属的符文是「悬空」的，不生效（卡面上显示 ×）。
##
## 这是一个很小的解释器：先解析（compile），再执行（battle.gd 的 run_items）。
extends RefCounted


# ---------------------------------------------------------------- 编译

## 返回 { "segments": [ {trigger, freq, items}... ], "dangling": [符文下标...] }
## items 里每项是 { type: "group", mods, effect } 或 { type: "flow", op, rune, mods }
static func compile(data, runes: Array) -> Dictionary:
	var segments: Array = [ { "trigger": null, "freq": 0, "items": [] } ]
	var dangling: Array = []
	var pending_mods: Array = []    # [{rune, index}]
	var pending_freq: Array = []
	var i := 0
	while i < runes.size():
		var r: Dictionary = runes[i]
		var def: Dictionary = data.rune_def(r)
		var cat: String = def.cat
		if cat != "trigger":
			# 「频次」后面不是触发 → 悬空
			for f in pending_freq:
				dangling.append(f.index)
			pending_freq = []
		match cat:
			"trigger":
				for m in pending_mods:
					dangling.append(m.index)
				pending_mods = []
				var freq := 0
				for f in pending_freq:
					freq += data.rune_value(f.rune)
				pending_freq = []
				segments.append({ "trigger": r, "freq": freq, "items": [] })
				i += 1
			"flow":
				for m in pending_mods:
					dangling.append(m.index)
				pending_mods = []
				var mods: Array = []
				var j := i + 1
				while j < runes.size():
					var d2: Dictionary = data.rune_def(runes[j])
					if d2.cat != "modifier" or d2.op == "freq":
						break
					mods.append(runes[j])
					j += 1
				if mods.is_empty():
					dangling.append(i)
				else:
					segments[-1].items.append({ "type": "flow", "op": def.op, "rune": r, "mods": mods })
				i = j
			"modifier":
				if def.op == "freq":
					pending_freq.append({ "rune": r, "index": i })
				else:
					pending_mods.append({ "rune": r, "index": i })
				i += 1
			"effect":
				var gm: Array = []
				for m in pending_mods:
					gm.append(m.rune)
				pending_mods = []
				segments[-1].items.append({ "type": "group", "mods": gm, "effect": r })
				i += 1
			_:
				dangling.append(i)
				i += 1
	for m in pending_mods:
		dangling.append(m.index)
	for f in pending_freq:
		dangling.append(f.index)
	return { "segments": segments, "dangling": dangling }


static func program_of(data, card) -> Dictionary:
	if card.program == null:
		card.program = compile(data, card.runes)
	return card.program


# ---------------------------------------------------------------- 数值

## 数值类效果才吃修饰（伤害、格挡、燃烧、标记、读取类）
const NUMERIC := ["damage", "block", "burn", "mark", "echo", "detonate", "counter"]
const TARGETED := ["damage", "burn", "mark", "echo", "detonate", "counter"]


## 计算一组的修饰汇总。预览和实际执行共用这一套计算，保证预览不会骗人。
## 顺序：先加（加力），再乘（增幅 / 条件 / 卡框 / 触发补偿 / 横扫）。同类乘区相加：两个增幅是 ×3。
## ctx 字段：extra_mods（收到的传递）, comp（触发补偿）, played_before（本回合之前打了几张）,
##          first_group（是否本卡第一组）, relay（接力框且收到了传递）
static func calc(data, frame: Dictionary, group: Dictionary, ctx: Dictionary) -> Dictionary:
	var mods: Array = group.mods + ctx.get("extra_mods", [])
	var s := { "add": 0, "mult": 1.0, "split": 0, "sweep": false, "ignite": 0, "leech": 0, "load": 0, "hits": 1 }
	var edef: Dictionary = data.rune_def(group.effect)
	if edef.kind == "damage":
		# 力量：每段 +X；千刃：多段 +1 段、每段 -2
		s.hits = int(edef.hits)
		s.add += int(ctx.get("strength", 0))
		if s.hits > 1 and int(ctx.get("extra_hits", 0)) > 0:
			s.hits += int(ctx.extra_hits)
			s.add -= int(ctx.get("hit_penalty", 0))
	var amp := 0
	var played_before: int = ctx.get("played_before", 0)
	for m in mods:
		var d: Dictionary = data.rune_def(m)
		var v: int = data.rune_value(m)
		s.load += data.rune_load(m)
		match d.op:
			"add": s.add += v
			"amp": amp += v
			"split": s.split += v
			"sweep": s.sweep = true
			"ignite": s.ignite += v
			"leech": s.leech += v
			"first":
				if played_before == 0:
					s.mult *= 2.0
			"combo":
				if played_before >= 2:
					s.mult *= 1.5
	s.mult *= 1.0 + amp
	s.mult *= float(ctx.get("comp", 1.0))
	var t: String = frame.get("trait", "")
	if t == "focus" and ctx.get("first_group", false):
		s.mult *= 1.5
	if ctx.get("relay", false):
		s.mult *= 1.5
	if t == "oneshot":
		s.mult *= 2.0
	if s.sweep:
		s.mult *= 0.6
	# 遗物乘区：和符文的乘区分开，遗物之间相加
	s.mult *= 1.0 + float(ctx.get("relic_amp", 0.0))
	s.load += data.rune_load(group.effect)
	return s


static func apply(base: float, s: Dictionary) -> int:
	return max(0, int(round((base + s.add) * s.mult)))


## 双重编程：这一段第一组的第一个修饰（没有就返回 null）
static func lead_mod(items: Array):
	for it in items:
		if it.type == "group":
			return it.mods[0] if not it.mods.is_empty() else null
	return null


# ---------------------------------------------------------------- 文字（卡面和预览）

## 卡面上的程序：触发器前加 ｜ 断开段落，悬空的符文前加 ×
static func program_text(data, card) -> String:
	var prog := program_of(data, card)
	var parts: Array = []
	for i in card.runes.size():
		var r: Dictionary = card.runes[i]
		var label: String = data.rune_label(r)
		if prog.dangling.has(i):
			label = "×" + label
		if data.rune_def(r).cat == "trigger" and not parts.is_empty():
			parts.append("｜")
		parts.append(label)
	return " ".join(parts) if not parts.is_empty() else "（空）"


## 预览：鼠标停在卡上时显示会发生什么。battle 可为 null（只看卡面数值）。
static func preview_text(data, card, battle = null) -> String:
	var frame: Dictionary = data.frames[card.frame_id]
	var prog := program_of(data, card)
	var lines: Array = ["%s（%s框 · %d 费 · %d 槽）" % [card.display_name(data), frame.name, int(frame.cost), card.slot_count(data)]]
	if frame.get("trait_text", "") != "":
		lines.append("特性：" + frame.trait_text)
	if card.sealed:
		lines.append("【被封印】本回合不能打出")
	var played_before: int = battle.played_this_turn if battle != null else 0
	var received: Array = battle.pass_mods if battle != null else []
	for si in prog.segments.size():
		var seg: Dictionary = prog.segments[si]
		var comp := 1.0
		var head := "打出时"
		if seg.trigger != null:
			var td: Dictionary = data.rune_def(seg.trigger)
			comp = float(td.comp)
			head = td.name
			var cap := 1 + int(seg.freq)
			match td.event:
				"hit": head += "（每次打出最多 %d 次）" % cap
				"burned": head += "（每场最多 %d 次）" % cap
				_:
					if card.is_codex(data) and data.config.get("codex_passive_needs_play", false):
						head += "（%s打出过这本法典才生效，每回合 %d 次）" % ["上回合" if td.event == "turn_start" else "本回合", cap]
					else:
						head += "（须在手牌中，每回合 %d 次）" % cap
		if seg.items.is_empty():
			if si == 0:
				lines.append("打出时：什么也不做")
			continue
		lines.append(head + "：")
		var first := true
		var got_pass := false
		var lead = lead_mod(seg.items) if battle != null and battle.rule("first_mod_all", false) else null
		for it in seg.items:
			if it.type == "flow":
				var names: Array = []
				for m in it.mods:
					names.append(data.rune_label(m))
				var to := "下一张卡" if it.op == "pass" else "下回合第一张卡"
				lines.append("  · %s：把 %s 交给%s" % [data.rune_def(it.rune).name, "、".join(names), to])
				continue
			var ctx := { "comp": comp, "played_before": played_before, "first_group": first }
			if battle != null:
				ctx.merge(battle.relic_ctx(), true)
			if lead != null and not first:
				ctx.extra_mods = [lead]
			if si == 0 and first and not received.is_empty():
				ctx.extra_mods = received
				got_pass = true
				ctx.relay = frame.get("trait", "") == "relay"
			lines.append("  · " + describe_group(data, frame, it, ctx, battle))
			first = false
		if got_pass:
			lines.append("  （已算入收到的传递）")
	if not prog.dangling.is_empty():
		lines.append("× 有 %d 个符文悬空，不生效" % prog.dangling.size())
	return "\n".join(lines)


static func describe_group(data, frame: Dictionary, g: Dictionary, ctx: Dictionary, battle = null) -> String:
	var s := calc(data, frame, g, ctx)
	var def: Dictionary = data.rune_def(g.effect)
	var v: int = data.rune_value(g.effect)
	var text := ""
	match def.kind:
		"damage":
			var n: int = apply(v, s)
			text = "%s：%d 伤害" % [def.name, n] if int(s.hits) == 1 else "%s：%d 伤害 ×%d 次" % [def.name, n, int(s.hits)]
		"block": text = "%s：获得 %d 格挡" % [def.name, apply(v, s)]
		"burn": text = "%s：挂 %d 层燃烧" % [def.name, apply(v, s)]
		"mark": text = "%s：标记 +%d" % [def.name, apply(v, s)]
		"echo":
			var src := "本回合所有卡伤害总和" if frame.get("trait", "") == "finisher" else "上一张卡的伤害"
			var read_v := 0
			if battle != null:
				read_v = battle.turn_damage if frame.get("trait", "") == "finisher" else battle.last_damage + (battle.prev_damage if battle.rule("echo_two", false) else 0)
			text = "%s：%s 的 %d%%（现在约 %d 伤害）" % [def.name, src, v, apply(read_v * v / 100.0, s)]
		"detonate": text = "%s：燃烧层数 ×%d 的伤害，并清除燃烧（×%.1f）" % [def.name, v, s.mult]
		"counter":
			var blk: int = battle.player.block if battle != null else 0
			text = "%s：当前格挡的 %d%%（现在约 %d 伤害）" % [def.name, v, apply(blk * v / 100.0, s)]
		"draw": text = "%s：抽 %d 张" % [def.name, int(round(v * float(ctx.get("comp", 1.0))))]
		"energy": text = "%s：+%d 能量" % [def.name, v]
		"cool": text = "%s：负荷 -%d" % [def.name, v]
		"sacrifice": text = "%s：烧毁一张手牌，+%d 能量" % [def.name, v]
		"recover": text = "%s：取回最近烧毁的一张牌" % def.name
	var extra: Array = []
	if TARGETED.has(def.kind):
		if s.sweep:
			extra.append("全体")
		elif s.split > 0:
			extra.append("共 %d 个目标" % (1 + s.split))
	if s.ignite > 0:
		extra.append("附带燃烧 %d" % s.ignite)
	if s.leech > 0:
		extra.append("吸血 %d%%" % s.leech)
	# 条件修饰：数字里只算了「现在」是否生效，所以把条件和状态单独写出来，否则玩家看不到它们
	var pb: int = ctx.get("played_before", 0)
	for m in g.mods + ctx.get("extra_mods", []):
		match data.rune_def(m).op:
			"first":
				extra.append("首发 ×2 " + ("已生效" if pb == 0 else "本回合已错过"))
			"combo":
				extra.append("连段 ×1.5 " + ("已生效" if pb >= 2 else "还差 %d 张" % (2 - pb)))
	extra.append("负荷 +%d" % s.load)
	return text + "（" + "，".join(extra) + "）"
