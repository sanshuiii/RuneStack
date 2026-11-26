## 战斗界面：只负责「显示状态」和「把点击转成对 battle 的调用」。
## 规则全在 scripts/core/battle.gd 里，这里不做任何规则判断。
## 原型阶段用代码搭界面、用色块占位，等玩法验证好玩了再做美术。
extends Control

const GameData = preload("res://scripts/core/game_data.gd")
const Battle = preload("res://scripts/core/battle.gd")
const RuneProgram = preload("res://scripts/core/rune_program.gd")

signal finished(result: String, hp: int)   # 一局模式下战斗结束时发出

var data
var battle
var run_mode := false
var run_args := {}
var target_index := 0
var encounter_id := ""

var enemy_row: HBoxContainer
var log_label: RichTextLabel
var preview_label: Label
var player_label: Label
var load_bar: ProgressBar
var load_label: Label
var energy_label: Label
var pile_label: Label
var channel_label: Label
var encounter_pick: OptionButton
var pick_label: Label
var end_turn_button: Button
var hand_row: HBoxContainer
var result_panel: PanelContainer
var result_label: Label
var again_button: Button


func _ready() -> void:
	if data == null:
		data = GameData.load_all()
	_apply_cjk_font()
	_build_ui()
	if not run_mode:
		_new_battle()


## 一局模式：由地图界面调用，指定遭遇、牌组和当前生命
func start_run_battle(p_encounter: String, deck: Array, hp: int) -> void:
	run_mode = true
	encounter_id = p_encounter
	run_args = { "deck": deck, "hp": hp }
	encounter_pick.visible = false
	pick_label.visible = false
	again_button.text = "继续"
	_new_battle()


func _new_battle() -> void:
	battle = Battle.new()
	battle.changed.connect(_refresh)
	battle.logged.connect(_on_logged)
	log_label.clear()
	target_index = 0
	battle.setup(data, encounter_id, run_args.get("deck", []), -1, run_args.get("hp", -1))
	_refresh()


## Godot 自带的默认字体没有中文，所以把开源字体 Noto Sans SC 打包进项目（fonts/，SIL OFL 许可，可商用）。
## 打包字体比依赖系统字体更可靠：每台电脑、每个平台显示都一样，上架时也用它。
func _apply_cjk_font() -> void:
	var font = load("res://fonts/NotoSansSC.ttf")
	if font == null:
		push_error("找不到 res://fonts/NotoSansSC.ttf")
		return
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = 18
	theme = t


# ---------------------------------------------------------------- 搭界面

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.11, 0.14)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	root.add_child(top)
	var hint := Label.new()
	hint.text = "点击敌人选择目标；鼠标停在卡上看预览，点击卡打出。"
	hint.modulate = Color(1, 1, 1, 0.6)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(hint)
	pick_label = Label.new()
	pick_label.text = "对手："
	top.add_child(pick_label)
	encounter_pick = OptionButton.new()
	var ids: Array = data.encounter_ids()
	for i in ids.size():
		var enc: Dictionary = data.enemies.encounters[ids[i]]
		var tier: String = { "normal": "普通", "elite": "精英", "boss": "Boss" }.get(enc.tier, "")
		encounter_pick.add_item("[%s] %s" % [tier, enc.name], i)
	encounter_id = data.enemies.default_encounter
	encounter_pick.selected = ids.find(encounter_id)
	encounter_pick.item_selected.connect(func(i):
		encounter_id = data.encounter_ids()[i]
		_new_battle())
	top.add_child(encounter_pick)

	enemy_row = HBoxContainer.new()
	enemy_row.add_theme_constant_override("separation", 16)
	enemy_row.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(enemy_row)

	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 12)
	root.add_child(middle)

	log_label = RichTextLabel.new()
	log_label.scroll_following = true
	log_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(_panel(log_label, Color(0.14, 0.15, 0.19)))

	preview_label = Label.new()
	preview_label.custom_minimum_size = Vector2(420, 0)
	preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	preview_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_label.text = "鼠标停在卡上，这里会显示这次打出会发生什么。"
	middle.add_child(_panel(preview_label, Color(0.16, 0.14, 0.22)))

	channel_label = Label.new()
	channel_label.modulate = Color(0.75, 0.9, 1.0)
	root.add_child(channel_label)

	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", 20)
	root.add_child(status)

	player_label = Label.new()
	status.add_child(player_label)
	energy_label = Label.new()
	status.add_child(energy_label)

	load_label = Label.new()
	status.add_child(load_label)
	load_bar = ProgressBar.new()
	load_bar.custom_minimum_size = Vector2(220, 20)
	load_bar.show_percentage = false
	load_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status.add_child(load_bar)

	pile_label = Label.new()
	pile_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.add_child(pile_label)

	end_turn_button = Button.new()
	end_turn_button.text = "结束回合"
	end_turn_button.pressed.connect(func(): battle.end_turn())
	status.add_child(end_turn_button)

	hand_row = HBoxContainer.new()
	hand_row.add_theme_constant_override("separation", 10)
	hand_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hand_row.custom_minimum_size = Vector2(0, 150)
	root.add_child(hand_row)

	result_panel = PanelContainer.new()
	result_panel.set_anchors_preset(Control.PRESET_CENTER)
	result_panel.visible = false
	add_child(result_panel)
	var box := VBoxContainer.new()
	result_panel.add_child(box)
	result_label = Label.new()
	result_label.add_theme_font_size_override("font_size", 32)
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(result_label)
	again_button = Button.new()
	again_button.text = "再来一局"
	again_button.pressed.connect(func():
		if run_mode:
			finished.emit(battle.result, battle.player.hp)
		else:
			_new_battle())
	box.add_child(again_button)


func _panel(child: Control, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", style)
	p.size_flags_horizontal = child.size_flags_horizontal
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.add_child(child)
	return p


# ---------------------------------------------------------------- 刷新

func _refresh() -> void:
	if battle == null or battle.player == null:
		return
	_refresh_enemies()
	_refresh_hand()

	var p = battle.player
	player_label.text = "你  生命 %d/%d  格挡 %d" % [p.hp, p.max_hp, p.block]
	var end_block: int = battle.preview_turn_end_block() if battle.result == "" else 0
	if end_block > 0:
		player_label.text += "（回合结束时 +%d）" % end_block
	energy_label.text = "能量 %d/%d" % [battle.energy, int(data.config.energy_per_turn)]
	var threshold := int(data.config.load_threshold)
	load_label.text = "负荷 %d/%d" % [battle.load_meter, threshold]
	load_bar.max_value = threshold
	load_bar.value = battle.load_meter
	pile_label.text = "抽牌堆 %d  弃牌堆 %d  烧毁 %d" % [battle.draw_pile.size(), battle.discard_pile.size(), battle.exhaust_pile.size()]
	var pass_names: Array = []
	for m in battle.pass_mods:
		pass_names.append(data.rune_label(m))
	var store_names: Array = []
	for m in battle.stored_mods:
		store_names.append(data.rune_label(m))
	channel_label.text = "传递槽：%s    储存：%s    上一张伤害：%d    本回合伤害：%d    本回合已出牌：%d" % [
		"、".join(pass_names) if not pass_names.is_empty() else "空",
		"、".join(store_names) if not store_names.is_empty() else "空",
		battle.last_damage, battle.turn_damage, battle.played_this_turn]
	end_turn_button.disabled = battle.result != ""

	result_panel.visible = battle.result != ""
	result_label.text = "胜利！" if battle.result == "win" else "失败……"


func _refresh_enemies() -> void:
	for c in enemy_row.get_children():
		c.queue_free()
	if not battle.enemies[target_index].is_alive():
		var first = battle.first_alive_enemy()
		target_index = battle.enemies.find(first) if first != null else 0
	for i in battle.enemies.size():
		var e = battle.enemies[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(230, 120)
		var lines := ["%s%s" % ["【目标】" if i == target_index else "", e.name]]
		if e.is_alive():
			lines.append("生命 %d/%d  格挡 %d" % [e.hp, e.max_hp, e.block])
			var extra := []
			if e.burn > 0:
				extra.append("燃烧 %d" % e.burn)
			if e.mark > 0:
				extra.append("标记 %d" % e.mark)
			if e.strength > 0:
				extra.append("力量 %d" % e.strength)
			lines.append("  ".join(extra) if not extra.is_empty() else " ")
			lines.append("意图：" + e.intent_text())
			if e.passive_text() != "":
				lines.append(e.passive_text() + "（悬停看说明）")
				b.tooltip_text = e.passive_help()
		else:
			lines.append("已击败")
			b.disabled = true
		b.text = "\n".join(lines)
		if i == target_index and e.is_alive():
			b.modulate = Color(1.0, 0.85, 0.6)
		var idx: int = i
		b.pressed.connect(func():
			target_index = idx
			_refresh())
		enemy_row.add_child(b)


func _refresh_hand() -> void:
	for c in hand_row.get_children():
		c.queue_free()
	for i in battle.hand.size():
		var card = battle.hand[i]
		var frame: Dictionary = data.frames[card.frame_id]
		var b := Button.new()
		b.custom_minimum_size = Vector2(200, 150)
		b.text = "%s%s\n%s框 · %d 费 · %d 槽\n\n%s" % [
			"【封印】" if card.sealed else "", card.display_name(data), frame.name, int(frame.cost), int(frame.slots),
			_wrap(RuneProgram.program_text(data, card), 14)]
		b.disabled = not battle.can_play(i)
		var idx: int = i
		b.mouse_entered.connect(func(): preview_label.text = RuneProgram.preview_text(data, card, battle))
		b.pressed.connect(func(): battle.play_card(idx, target_index))
		hand_row.add_child(b)


## Button 不会自动换行，这里按字数手动断行
func _wrap(text: String, width: int) -> String:
	var out := ""
	var count := 0
	for ch in text:
		out += ch
		count += 1
		if count >= width and ch == " ":
			out += "\n"
			count = 0
	return out


func _on_logged(text: String) -> void:
	log_label.append_text(text + "\n")
