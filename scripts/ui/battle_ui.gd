## 战斗界面：只负责「显示状态」和「把点击转成对 battle 的调用」。
## 规则全在 scripts/core/battle.gd 里，这里不做任何规则判断。
## 原型阶段用代码搭界面、用色块占位，等玩法验证好玩了再做美术。
extends Control

const GameData = preload("res://scripts/core/game_data.gd")
const Battle = preload("res://scripts/core/battle.gd")
const RuneProgram = preload("res://scripts/core/rune_program.gd")

var data
var battle
var target_index := 0

var enemy_row: HBoxContainer
var log_label: RichTextLabel
var preview_label: Label
var player_label: Label
var load_bar: ProgressBar
var load_label: Label
var energy_label: Label
var pile_label: Label
var end_turn_button: Button
var hand_row: HBoxContainer
var result_panel: PanelContainer
var result_label: Label


func _ready() -> void:
	data = GameData.load_all()
	_apply_cjk_font()
	_build_ui()
	_new_battle()


func _new_battle() -> void:
	battle = Battle.new()
	battle.changed.connect(_refresh)
	battle.logged.connect(_on_logged)
	log_label.clear()
	target_index = 0
	battle.setup(data)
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
	t.default_font_size = 16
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

	var hint := Label.new()
	hint.text = "点击敌人选择目标；鼠标停在卡上看预览，点击卡打出。"
	hint.modulate = Color(1, 1, 1, 0.6)
	root.add_child(hint)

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
	var again := Button.new()
	again.text = "再来一局"
	again.pressed.connect(_new_battle)
	box.add_child(again)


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
	player_label.text = "你  生命 %d/%d  护甲 %d" % [p.hp, p.max_hp, p.block]
	energy_label.text = "能量 %d/%d" % [battle.energy, int(data.config.energy_per_turn)]
	var threshold := int(data.config.load_threshold)
	load_label.text = "负荷 %d/%d" % [battle.load_meter, threshold]
	load_bar.max_value = threshold
	load_bar.value = battle.load_meter
	pile_label.text = "抽牌堆 %d  弃牌堆 %d" % [battle.draw_pile.size(), battle.discard_pile.size()]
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
		b.custom_minimum_size = Vector2(240, 110)
		var lines := ["%s%s" % ["【目标】" if i == target_index else "", e.name]]
		if e.is_alive():
			lines.append("生命 %d/%d  护甲 %d" % [e.hp, e.max_hp, e.block])
			var extra := []
			if e.burn > 0:
				extra.append("点燃 %d" % e.burn)
			if e.strength > 0:
				extra.append("力量 %d" % e.strength)
			lines.append("  ".join(extra) if not extra.is_empty() else " ")
			lines.append("意图：" + e.intent_text())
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
		b.text = "%s\n%d 费 · 执行 %d · %d 槽\n\n%s" % [
			frame.name, int(frame.cost), int(frame.casts), int(frame.slots),
			_wrap(RuneProgram.program_text(data, card), 14)]
		b.disabled = not battle.can_play(i)
		var idx: int = i
		b.mouse_entered.connect(func(): preview_label.text = RuneProgram.preview_text(data, card))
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
