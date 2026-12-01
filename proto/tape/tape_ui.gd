## 程序栏原型的界面。在 Godot 里打开 proto/tape/tape.tscn，按 F6（运行当前场景）就能玩。
extends Control

const Art = preload("res://scripts/ui/art.gd")
const FighterView = preload("res://scripts/ui/fighter_view.gd")
const TapeBattle = preload("res://proto/tape/tape_battle.gd")
const GROUND_Y := 470.0
const NUMS := ["①", "②", "③", "④", "⑤", "⑥"]

var data
var proto: Dictionary
var tape_id := "fire"
var battle
var tape_row: HBoxContainer
var hand_row: HBoxContainer
var player_view
var enemy_view
var energy_label: Label
var load_label: Label
var info_label: Label
var log_panel: PanelContainer
var log_label: RichTextLabel
var result_layer: Control
var result_label: Label
var fx_layer: Control
var hover := -1


func _ready() -> void:
	data = load("res://scripts/core/game_data.gd").load_all()
	proto = JSON.parse_string(FileAccess.get_file_as_string("res://proto/tape/tape.json"))
	theme = Art.build_theme()
	_build()
	_new_battle()


func _build() -> void:
	var bg := TextureRect.new()
	bg.texture = Art.tex("bg/battle.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", Art.box("ui/panel_dark", 24, Vector4(18, 4, 12, 4)))
	top.position = Vector2(-8, -8)
	top.size = Vector2(1296, 52)
	add_child(top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	top.add_child(row)
	row.add_child(Art.label("程序栏原型", 20, Art.GOLD, Art.font_title(), 5))
	info_label = Art.label("", 15, Art.DIM)
	info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(info_label)
	var pick := OptionButton.new()
	pick.focus_mode = Control.FOCUS_NONE
	var ids: Array = proto.tapes.keys()
	for i in ids.size():
		pick.add_item(proto.tapes[ids[i]].name, i)
	pick.selected = ids.find(tape_id)
	pick.item_selected.connect(func(i):
		tape_id = proto.tapes.keys()[i]
		_new_battle())
	row.add_child(pick)
	var again := Button.new()
	again.text = "重开"
	again.focus_mode = Control.FOCUS_NONE
	again.pressed.connect(_new_battle)
	row.add_child(again)
	var log_btn := Button.new()
	log_btn.text = "战斗记录"
	log_btn.focus_mode = Control.FOCUS_NONE
	log_btn.pressed.connect(func(): log_panel.visible = not log_panel.visible)
	row.add_child(log_btn)

	# 程序栏
	var tape_title := Art.label("程序栏（▼ 是指针，指针跨回合保留；跑完最后一步回到开头，负荷 +%d）" % int(proto.wrap_load), 15, Art.DIM)
	tape_title.position = Vector2(0, 52)
	tape_title.size = Vector2(1280, 24)
	tape_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(tape_title)
	tape_row = HBoxContainer.new()
	tape_row.position = Vector2(0, 100)
	tape_row.size = Vector2(1280, 130)
	tape_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tape_row.add_theme_constant_override("separation", 10)
	add_child(tape_row)

	fx_layer = Control.new()
	fx_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.z_index = 200

	# 能量、负荷、结束回合
	energy_label = Art.num_label("", 30, Art.GOLD, 8)
	energy_label.position = Vector2(30, 520)
	energy_label.size = Vector2(120, 40)
	add_child(energy_label)
	load_label = Art.label("", 17, Color.WHITE, Art.font_bold(), 5)
	load_label.position = Vector2(30, 562)
	load_label.size = Vector2(200, 26)
	add_child(load_label)
	var end_btn := Button.new()
	end_btn.text = "结束回合"
	end_btn.position = Vector2(1110, 600)
	end_btn.custom_minimum_size = Vector2(150, 56)
	end_btn.add_theme_font_size_override("font_size", 20)
	end_btn.focus_mode = Control.FOCUS_NONE
	end_btn.pressed.connect(func(): battle.end_turn())
	add_child(end_btn)

	hand_row = HBoxContainer.new()
	hand_row.position = Vector2(170, 515)
	hand_row.size = Vector2(920, 195)
	hand_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hand_row.add_theme_constant_override("separation", 10)
	add_child(hand_row)

	log_panel = PanelContainer.new()
	log_panel.add_theme_stylebox_override("panel", Art.box("ui/panel_dark", 24, Vector4(16, 12, 16, 12)))
	log_panel.position = Vector2(860, 52)
	log_panel.size = Vector2(410, 420)
	log_panel.visible = false
	log_panel.z_index = 150
	add_child(log_panel)
	log_label = RichTextLabel.new()
	log_label.scroll_following = true
	log_label.add_theme_font_size_override("normal_font_size", 14)
	log_panel.add_child(log_label)

	result_layer = ColorRect.new()
	result_layer.color = Color(0, 0, 0, 0.6)
	result_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_layer.visible = false
	result_layer.z_index = 300
	add_child(result_layer)
	result_label = Art.title("", 64)
	result_label.position = Vector2(0, 260)
	result_label.size = Vector2(1280, 100)
	result_layer.add_child(result_label)
	var again2 := Button.new()
	again2.text = "再来一局"
	again2.position = Vector2(560, 380)
	again2.custom_minimum_size = Vector2(160, 50)
	again2.pressed.connect(_new_battle)
	result_layer.add_child(again2)


func _new_battle() -> void:
	if fx_layer.get_parent() != null:
		fx_layer.get_parent().remove_child(fx_layer)
	for v in [player_view, enemy_view]:
		if v != null and is_instance_valid(v):
			v.queue_free()
	battle = TapeBattle.new()
	battle.logged.connect(func(t): log_label.append_text(t + "\n"))
	battle.fx.connect(_on_fx)
	log_label.clear()
	battle.setup_tape(data, proto, tape_id)
	player_view = FighterView.new()
	player_view.setup("player", "你", true)
	player_view.position = Vector2(260, GROUND_Y)
	add_child(player_view)
	var e = battle.enemies[0]
	enemy_view = FighterView.new()
	enemy_view.setup(String(e.id), e.name)
	enemy_view.position = Vector2(1000, GROUND_Y)
	add_child(enemy_view)
	add_child(fx_layer)
	battle.changed.connect(_refresh)
	result_layer.visible = false
	hover = -1
	_refresh()


func _refresh() -> void:
	player_view.update_from(battle.player)
	enemy_view.update_from(battle.enemies[0], true)
	energy_label.text = "能量 %d/%d" % [battle.energy, int(data.config.energy_per_turn)]
	load_label.text = ("负荷 %d/%d 过热" if battle.overheated else "负荷 %d/%d") % [battle.load_meter, battle.load_threshold()]
	load_label.add_theme_color_override("font_color", Color("ffb070") if battle.overheated else Art.CYAN)
	info_label.text = "第 %d 回合　·　牌堆 %d　弃牌 %d　·　鼠标停在指令上，看它会跑哪几步" % [battle.turn, battle.ideck.size(), battle.idiscard.size()]
	_draw_tape()
	_draw_hand()
	if battle.result != "":
		result_label.text = "胜利！%d 回合" % battle.turn if battle.result == "win" else "倒下了……"
		result_layer.visible = true


func _draw_tape() -> void:
	for c in tape_row.get_children():
		c.queue_free()
	var pv: Dictionary = battle.preview(hover) if hover >= 0 and hover < battle.ihand.size() else {}
	var runs: Array = pv.get("runs", [])
	var mult := 1.0
	if hover >= 0 and hover < battle.ihand.size():
		for op in battle.icard(battle.ihand[hover]).ops:
			if op.op == "run":
				mult = float(op.get("mult", 1.0))
	for i in battle.steps_list.size():
		var g: Dictionary = battle.steps_list[i]
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(160, 120)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.08, 0.06, 0.12, 0.88)
		sb.set_corner_radius_all(10)
		sb.set_border_width_all(2)
		sb.border_color = Color(1, 1, 1, 0.15)
		if i == battle.ptr:
			sb.border_color = Art.GOLD
			sb.set_border_width_all(4)
		if runs.has(i):
			sb.bg_color = Color(0.1, 0.3, 0.38, 0.95)
			sb.border_color = Art.CYAN
			sb.set_border_width_all(4)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.content_margin_top = 6
		box.add_theme_stylebox_override("panel", sb)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		box.add_child(v)
		var head := "▼ 第 %d 步" % (i + 1) if i == battle.ptr else "第 %d 步" % (i + 1)
		if runs.has(i):
			var order: Array = []
			for k in runs.size():
				if runs[k] == i:
					order.append(NUMS[mini(k, NUMS.size() - 1)])
			head += "　" + "".join(order)
		v.add_child(Art.label(head, 15, Art.GOLD if i == battle.ptr else (Art.CYAN if runs.has(i) else Art.DIM), Art.font_bold(), 3))
		var chips := HBoxContainer.new()
		chips.add_theme_constant_override("separation", 2)
		for m in g.mods:
			chips.add_child(Art.rune_chip(data, m, 34))
		chips.add_child(Art.rune_chip(data, g.effect, 34))
		v.add_child(chips)
		var t := Art.label(battle.step_text(i, mult if runs.has(i) else 1.0).split("（")[0], 13)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size.x = 144
		v.add_child(t)
		tape_row.add_child(box)


func _draw_hand() -> void:
	for c in hand_row.get_children():
		c.queue_free()
	for i in battle.ihand.size():
		var c: Dictionary = battle.icard(battle.ihand[i])
		var b := Art.choice_button(Vector2(150, 185))
		b.focus_mode = Control.FOCUS_NONE
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 12
		v.offset_right = -12
		v.offset_top = 10
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		var cost := Art.num_label(str(int(c.cost)), 28, Art.GOLD, 6)
		cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(cost)
		var name := Art.label(c.name, 20, Art.GOLD, Art.font_bold(), 4)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(name)
		var t := Art.label(c.text, 14)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size.x = 126
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(t)
		b.disabled = not battle.can_play_instr(i)
		var idx: int = i
		b.mouse_entered.connect(func():
			hover = idx
			_draw_tape())
		b.mouse_exited.connect(func():
			if hover == idx:
				hover = -1
				_draw_tape())
		b.pressed.connect(func():
			hover = -1
			battle.play_instr(idx, 0))
		hand_row.add_child(b)


func _on_fx(ev: Dictionary) -> void:
	if ev.t == "hit" and int(ev.get("target", -1)) == 0:
		var n := int(ev.amount)
		if n > 0:
			_float(str(n), enemy_view.center_pos(), Color("ff5a4a") if n < 20 else Art.GOLD, clampi(34 + n, 34, 100))
			enemy_view.hit_flash()
	elif ev.t == "burn":
		_float("+%d 燃烧" % int(ev.amount), enemy_view.center_pos() + Vector2(0, -60), Color("ffa040"), 22)


func _float(text: String, at: Vector2, color: Color, size: int) -> void:
	var l := Art.num_label(text, size, color, 8)
	l.size = Vector2(240, 60)
	l.position = at - Vector2(120, 30) + Vector2(randf_range(-30, 30), 0)
	fx_layer.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 70, 0.8)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tw.tween_callback(l.queue_free)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			battle.end_turn()
		elif event.keycode >= KEY_1 and event.keycode <= KEY_9:
			battle.play_instr(event.keycode - KEY_1, 0)
