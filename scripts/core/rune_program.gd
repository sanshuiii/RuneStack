## 符文程序：把一张卡上的符文「编译」成若干执行组，再在战斗里「运行」。
##
## 规则（与设计文档一致）：
## - 修饰符文 修饰紧跟在后面的那个效果符文
## - 一个「执行组」= 若干修饰 + 1 个效果 + 跟在后面的触发（触发会把它后面的一组打包成「载荷」）
## - 卡框的「每次执行数」= 每次打出运行几个执行组；没运行到的留到下次，循环往复
## - 找不到效果可修饰的符文是「悬空」的，不会生效
##
## 这其实就是一个很小的解释器：先解析（compile），再执行（run）。
extends RefCounted

const MAX_TRIGGER_DEPTH := 4


# ---------------------------------------------------------------- 编译

## 返回 { "groups": [...], "dangling": [符文下标...] }
static func compile(data, runes: Array) -> Dictionary:
	var groups: Array = []
	var dangling: Array = []
	var i := 0
	while i < runes.size():
		var result := _parse_group(data, runes, i)
		if result.group == null:
			dangling.append(i)
			i += 1
		else:
			groups.append(result.group)
			dangling.append_array(result.dangling)
			i = result.next
	return { "groups": groups, "dangling": dangling }


static func _parse_group(data, runes: Array, start: int) -> Dictionary:
	var i := start
	var mods: Array = []
	var indices: Array = []
	while i < runes.size() and data.rune_def(runes[i]).type == "modifier":
		mods.append(runes[i])
		indices.append(i)
		i += 1
	if i >= runes.size() or data.rune_def(runes[i]).type != "effect":
		return { "group": null, "next": start + 1, "dangling": [] }

	var effect: Dictionary = runes[i]
	indices.append(i)
	i += 1

	var triggers: Array = []
	var dangling: Array = []
	while i < runes.size() and data.rune_def(runes[i]).type == "trigger":
		var trig: Dictionary = runes[i]
		var trig_index := i
		var payload := _parse_group(data, runes, i + 1)
		if payload.group == null:
			dangling.append(trig_index)   # 触发后面没有可打包的效果
			i += 1
			break
		triggers.append({ "rune": trig, "payload": payload.group })
		indices.append(trig_index)
		indices.append_array(payload.group.indices)
		dangling.append_array(payload.dangling)
		i = payload.next

	var group := { "mods": mods, "effect": effect, "triggers": triggers, "indices": indices }
	return { "group": group, "next": i, "dangling": dangling }


# ---------------------------------------------------------------- 数值

## 计算一组的效果数值和附加属性（预览和实际执行共用同一套计算，保证预览不会骗人）
static func group_stats(data, frame: Dictionary, group: Dictionary, is_first: bool) -> Dictionary:
	var value: int = data.rune_value(group.effect)
	if is_first and frame.get("trait", "") == "first_double":
		value *= 2
	var extra_targets := 0
	var burn := 0
	for m in group.mods:
		match data.rune_def(m).op:
			"double":
				value *= data.rune_value(m)
			"extra_target":
				extra_targets += data.rune_value(m)
			"burn":
				burn += data.rune_value(m)
	return { "value": value, "extra_targets": extra_targets, "burn": burn }


## 这一组自身的负荷（不含触发后载荷的负荷，载荷每次真正执行时再单独计算）
static func group_own_load(data, group: Dictionary) -> int:
	var total: int = data.rune_load(group.effect)
	for m in group.mods:
		total += data.rune_load(m)
	for t in group.triggers:
		total += data.rune_load(t.rune)
	return total


## 这次打出会运行哪几组：返回组的列表
static func groups_for_next_play(data, card) -> Array:
	var compiled := compile(data, card.runes)
	var groups: Array = compiled.groups
	if groups.is_empty():
		return []
	var frame: Dictionary = data.frames[card.frame_id]
	var casts: int = min(int(frame.casts), groups.size())
	var result: Array = []
	for k in casts:
		result.append(groups[(card.cursor + k) % groups.size()])
	return result


# ---------------------------------------------------------------- 执行

## 打出一张卡。battle 负责具体的造成伤害、抽牌、加负荷。
static func run(data, battle, card, target) -> void:
	var compiled := compile(data, card.runes)
	var groups: Array = compiled.groups
	var frame: Dictionary = data.frames[card.frame_id]
	if groups.is_empty():
		battle.add_log("%s 没有可执行的符文。" % frame.name)
	else:
		var casts: int = min(int(frame.casts), groups.size())
		for k in casts:
			var g: Dictionary = groups[(card.cursor + k) % groups.size()]
			_run_group(data, battle, frame, g, target, k == 0, 0)
		card.cursor = (card.cursor + casts) % groups.size()
	if frame.get("trait", "") == "draw_after":
		battle.draw(1)


static func _run_group(data, battle, frame: Dictionary, g: Dictionary, target, is_first: bool, depth: int) -> void:
	if depth > MAX_TRIGGER_DEPTH:
		battle.add_log("触发层数过深，停止。")
		return
	var stats := group_stats(data, frame, g, is_first)
	var def: Dictionary = data.rune_def(g.effect)

	match def.kind:
		"damage":
			var targets: Array = battle.pick_targets(target, 1 + stats.extra_targets)
			for t in targets:
				var lost: int = t.take_damage(stats.value)
				var msg := "%s 对 %s 造成 %d 伤害" % [def.name, t.name, lost]
				if stats.burn > 0:
					t.burn += stats.burn
					msg += "，点燃 %d" % stats.burn
				battle.add_log(msg)
				var killed: bool = not t.is_alive()
				if killed:
					battle.add_log("%s 被击败！" % t.name)
				for trig in g.triggers:
					var cond: String = data.rune_def(trig.rune).cond
					if cond == "hit" or (cond == "kill" and killed):
						var next_target = t if t.is_alive() else battle.first_alive_enemy()
						if next_target != null:
							battle.add_log("→ %s 触发" % data.rune_def(trig.rune).name)
							_run_group(data, battle, frame, trig.payload, next_target, false, depth + 1)
		"block":
			battle.player.block += stats.value
			battle.add_log("%s：获得 %d 护甲" % [def.name, stats.value])
		"draw":
			battle.add_log("%s：抽 %d 张牌" % [def.name, stats.value])
			battle.draw(stats.value)

	# 负荷放在效果之后结算，这样反噬不会打断当前这一组
	battle.add_load(group_own_load(data, g))


# ---------------------------------------------------------------- 文字（卡面和预览）

## 卡面上的程序：每组用 | 隔开，▶ 标出下次从哪组开始
static func program_text(data, card) -> String:
	var compiled := compile(data, card.runes)
	var parts: Array = []
	for gi in compiled.groups.size():
		var g: Dictionary = compiled.groups[gi]
		var labels: Array = []
		for idx in g.indices:
			labels.append(data.rune_label(card.runes[idx]))
		var prefix := "▶" if gi == card.cursor else ""
		parts.append(prefix + " ".join(labels))
	for idx in compiled.dangling:
		parts.append("✗" + data.rune_label(card.runes[idx]))
	return " | ".join(parts) if not parts.is_empty() else "（空）"


## 预览：鼠标停在卡上时显示这次打出会发生什么
static func preview_text(data, card) -> String:
	var frame: Dictionary = data.frames[card.frame_id]
	var groups := groups_for_next_play(data, card)
	var lines: Array = ["%s（%d 费，每次执行 %d 组）" % [frame.name, frame.cost, frame.casts]]
	if frame.get("trait_text", "") != "":
		lines.append("特性：" + frame.trait_text)
	if groups.is_empty():
		lines.append("没有可执行的符文")
		return "\n".join(lines)
	var load_total := 0
	var has_trigger := false
	for k in groups.size():
		lines.append("%d. %s" % [k + 1, _describe_group(data, frame, groups[k], k == 0, "   ")])
		load_total += group_own_load(data, groups[k])
		if not groups[k].triggers.is_empty():
			has_trigger = true
	var load_line := "负荷 +%d" % load_total
	if has_trigger:
		load_line += "（每次触发另计）"
	lines.append(load_line)
	return "\n".join(lines)


static func _describe_group(data, frame: Dictionary, g: Dictionary, is_first: bool, indent: String) -> String:
	var stats := group_stats(data, frame, g, is_first)
	var def: Dictionary = data.rune_def(g.effect)
	var text := ""
	match def.kind:
		"damage":
			text = "%s：%d 伤害" % [def.name, stats.value]
			if stats.extra_targets > 0:
				text += "，共 %d 个目标" % (1 + stats.extra_targets)
			if stats.burn > 0:
				text += "，点燃 %d" % stats.burn
		"block":
			text = "%s：获得 %d 护甲" % [def.name, stats.value]
		"draw":
			text = "%s：抽 %d 张牌" % [def.name, stats.value]
	for t in g.triggers:
		text += "\n%s→ %s：%s" % [indent, data.rune_def(t.rune).name, _describe_group(data, frame, t.payload, false, indent + "   ")]
	return text
