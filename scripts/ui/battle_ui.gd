## 战斗界面：只负责「显示状态」和「把点击转成对 battle 的调用」。
## 规则全在 scripts/core/battle.gd 里，这里不做任何规则判断。
##
## 画面布局（1280×720 为基准，窗口放大时等比缩放）：
##   上方：回合信息条      中间：左边是你，右边是敌人，都站在同一条地平线上
##   下方：左下能量和负荷、中间扇形手牌、右下结束回合和牌堆
## 视觉层级：最亮最大的是手牌和敌人意图（每回合都要看），其次是血量，最暗的是背景。
extends Control

const GameData = preload("res://scripts/core/game_data.gd")
const Battle = preload("res://scripts/core/battle.gd")
const RuneProgram = preload("res://scripts/core/rune_program.gd")
const Art = preload("res://scripts/ui/art.gd")
const CardView = preload("res://scripts/ui/card_view.gd")
const FighterView = preload("res://scripts/ui/fighter_view.gd")

signal finished(result: String, hp: int)   # 一局模式下战斗结束时发出

const GROUND_Y := 432.0
const HAND_BOTTOM := 728.0       # 手牌底边（略超出屏幕，露出 ~85%）
const HAND_SPAN := 760.0

var data
var battle
var run_mode := false
var run_args := {}
var target_index := 0
var encounter_id := ""

# 场景元素
var stage: Control
var fx_layer: Control
var hand_layer: Control
var player_view
var enemy_views: Array = []
var card_views: Array = []
var hovered_card := -1
var _prev := {}          # 上一次刷新时的生命和格挡，用来算「掉了多少血」做飘字
var _last_turn := 0

# 界面元素
var top_label: Label
var log_panel: PanelContainer
var log_label: RichTextLabel
var preview_panel: PanelContainer
var preview_label: RichTextLabel
var energy_label: Label
var load_bar_fill: ColorRect
var load_label: Label
var load_box: Control
var channel_label: RichTextLabel
var draw_label: Label
var discard_label: Label
var exhaust_label: Label
var pile_box: Dictionary = {}
var encounter_pick: OptionButton
var pick_label: Label
var end_turn_button: TextureButton
var end_turn_text: Label
var result_layer: Control
var result_title: Label
var result_banner: TextureRect
var again_button: Button
var turn_banner: Control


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
	log_label.clear()
	target_index = 0
	_last_turn = 0
	battle.logged.connect(_on_logged)
	battle.setup(data, encounter_id, run_args.get("deck", []), -1, run_args.get("hp", -1))
	_build_fighters()
	_snapshot()
	battle.changed.connect(_refresh)
	result_layer.visible = false
	_refresh()


## 字体和整套界面样式都来自 art.gd 的主题（Theme），这里只是套上去。
## 字体全部打包在 fonts/（SIL OFL 许可，可商用），每台电脑显示都一样。
func _apply_cjk_font() -> void:
	theme = Art.build_theme(18)


# ---------------------------------------------------------------- 搭界面

func _build_ui() -> void:
	var bg := TextureRect.new()
	bg.texture = Art.tex("bg/battle.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	stage = Control.new()
	stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)

	# 顶部信息条
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", Art.box("ui/panel_dark", 24, Vector4(18, 4, 12, 4)))
	top.position = Vector2(-8, -8)
	top.size = Vector2(1296, 52)
	add_child(top)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 14)
	top.add_child(top_row)
	top_label = Art.label("", 20, Art.GOLD, Art.font_title(), 5)
	top_row.add_child(top_label)
	var hint := Art.label("点敌人选目标 · 鼠标停在卡上看预览 · 点卡打出", 15, Art.DIM)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_row.add_child(hint)
	pick_label = Art.label("对手：", 16)
	top_row.add_child(pick_label)
	encounter_pick = OptionButton.new()
	encounter_pick.add_theme_font_size_override("font_size", 15)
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
	top_row.add_child(encounter_pick)
	var log_btn := Button.new()
	log_btn.text = "战斗记录"
	log_btn.add_theme_font_size_override("font_size", 15)
	log_btn.pressed.connect(func(): log_panel.visible = not log_panel.visible)
	top_row.add_child(log_btn)

	# 战斗记录（默认收起）
	log_panel = PanelContainer.new()
	log_panel.add_theme_stylebox_override("panel", Art.box("ui/panel_dark", 24, Vector4(16, 12, 16, 12)))
	log_panel.position = Vector2(860, 52)
	log_panel.size = Vector2(410, 300)
	log_panel.modulate.a = 0.94
	log_panel.visible = false
	log_panel.z_index = 150
	add_child(log_panel)
	log_label = RichTextLabel.new()
	log_label.scroll_following = true
	log_label.add_theme_font_size_override("normal_font_size", 15)
	log_panel.add_child(log_label)

	# 传递槽 / 储存 / 返回值 一行（卡即函数的「调用栈」，放在手牌正上方）
	channel_label = RichTextLabel.new()
	channel_label.bbcode_enabled = true
	channel_label.fit_content = true
	channel_label.scroll_active = false
	channel_label.position = Vector2(260, 488)
	channel_label.size = Vector2(760, 30)
	channel_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	channel_label.add_theme_font_size_override("normal_font_size", 15)
	channel_label.add_theme_constant_override("outline_size", 5)
	channel_label.add_theme_color_override("font_outline_color", Art.OUTLINE)
	add_child(channel_label)

	# 左下：能量宝珠
	var orb := Art.icon("icons/energy", 112, "能量：打出卡牌要花的费用。每回合开始回满。")
	orb.position = Vector2(26, 560)
	add_child(orb)
	energy_label = Art.num_label("", 36, Color.WHITE, 10)
	energy_label.position = Vector2(26, 558)
	energy_label.size = Vector2(112, 112)
	add_child(energy_label)

	# 负荷条
	load_box = Control.new()
	load_box.position = Vector2(20, 512)
	load_box.size = Vector2(220, 40)
	load_box.mouse_filter = Control.MOUSE_FILTER_PASS
	load_box.tooltip_text = "负荷：每个符文执行都会增加负荷，满了会「反噬」（所有敌人力量 +2）。\n每回合开始时降低一些。"
	add_child(load_box)
	var lbg := ColorRect.new()
	lbg.color = Art.OUTLINE
	lbg.position = Vector2(30, 12)
	lbg.size = Vector2(170, 18)
	lbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	load_box.add_child(lbg)
	load_bar_fill = ColorRect.new()
	load_bar_fill.position = Vector2(33, 15)
	load_bar_fill.size = Vector2(0, 12)
	load_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	load_box.add_child(load_bar_fill)
	load_box.add_child(Art.icon("icons/load", 40))
	load_label = Art.num_label("", 16, Color.WHITE, 5)
	load_label.position = Vector2(30, 8)
	load_label.size = Vector2(170, 26)
	load_box.add_child(load_label)

	# 牌堆
	draw_label = _pile("draw_pile", Vector2(146, 640), "抽牌堆：抽完后把弃牌堆洗回来。")
	exhaust_label = _pile("exhaust_pile", Vector2(1150, 640), "烧毁区：本场战斗不再回来（「回收」可以取回）。")
	discard_label = _pile("discard_pile", Vector2(1214, 640), "弃牌堆：打出和回合结束弃掉的牌。")

	# 结束回合按钮
	end_turn_button = TextureButton.new()
	end_turn_button.texture_normal = Art.tex("ui/end_turn")
	end_turn_button.texture_hover = Art.tex("ui/end_turn_hover")
	end_turn_button.texture_pressed = Art.tex("ui/end_turn")
	end_turn_button.texture_disabled = Art.tex("ui/end_turn_disabled")
	end_turn_button.ignore_texture_size = true
	end_turn_button.stretch_mode = TextureButton.STRETCH_SCALE
	end_turn_button.position = Vector2(1084, 556)
	end_turn_button.size = Vector2(180, 72)
	end_turn_button.pressed.connect(_on_end_turn)
	add_child(end_turn_button)
	end_turn_text = Art.label("结束回合", 26, Color.WHITE, Art.font_title(), 7)
	end_turn_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_turn_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	end_turn_text.size = end_turn_button.size
	end_turn_button.add_child(end_turn_text)

	hand_layer = Control.new()
	hand_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	hand_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hand_layer)

	# 卡牌预览（悬停时出现在卡旁边）
	preview_panel = PanelContainer.new()
	preview_panel.add_theme_stylebox_override("panel", Art.box("ui/tooltip", 14, Vector4(16, 12, 16, 12)))
	preview_panel.custom_minimum_size = Vector2(330, 0)
	preview_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_panel.visible = false
	preview_panel.z_index = 200   # 手牌用 z_index 排前后，提示框要压在所有手牌上面
	add_child(preview_panel)
	preview_label = RichTextLabel.new()
	preview_label.bbcode_enabled = true
	preview_label.fit_content = true
	preview_label.custom_minimum_size = Vector2(300, 0)
	preview_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_label.add_theme_font_size_override("normal_font_size", 16)
	preview_panel.add_child(preview_label)

	fx_layer = Control.new()
	fx_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.z_index = 300
	add_child(fx_layer)

	# 回合横幅
	turn_banner = Control.new()
	turn_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	turn_banner.position = Vector2(340, 220)
	turn_banner.size = Vector2(600, 125)
	turn_banner.visible = false
	turn_banner.z_index = 300
	add_child(turn_banner)
	var tb := TextureRect.new()
	tb.texture = Art.tex("ui/banner_blue")
	tb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tb.size = turn_banner.size
	turn_banner.add_child(tb)
	var tl := Art.title("", 46, Color.WHITE)
	tl.name = "Text"
	tl.size = Vector2(600, 112)
	tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	turn_banner.add_child(tl)

	# 战斗结果
	result_layer = Control.new()
	result_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_layer.visible = false
	result_layer.z_index = 400
	add_child(result_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_layer.add_child(dim)
	result_banner = TextureRect.new()
	result_banner.texture = Art.tex("ui/banner_red")
	result_banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result_banner.position = Vector2(280, 200)
	result_banner.size = Vector2(720, 150)
	result_layer.add_child(result_banner)
	result_title = Art.title("", 64, Art.GOLD)
	result_title.position = Vector2(280, 206)
	result_title.size = Vector2(720, 130)
	result_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result_layer.add_child(result_title)
	again_button = Button.new()
	again_button.text = "再来一局"
	again_button.add_theme_font_size_override("font_size", 24)
	again_button.position = Vector2(540, 380)
	again_button.size = Vector2(200, 60)
	again_button.pressed.connect(func():
		if run_mode:
			finished.emit(battle.result, battle.player.hp)
		else:
			_new_battle())
	result_layer.add_child(again_button)


func _pile(icon_name: String, pos: Vector2, tip: String) -> Label:
	var box := Control.new()
	box.position = pos
	box.size = Vector2(60, 60)
	box.tooltip_text = tip
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(box)
	box.add_child(Art.icon("icons/" + icon_name, 60))
	var badge := Art.num_label("", 20, Color.WHITE, 6)
	badge.position = Vector2(30, 34)
	badge.size = Vector2(34, 28)
	box.add_child(badge)
	pile_box[icon_name] = box
	return badge


func _build_fighters() -> void:
	for c in stage.get_children():
		c.queue_free()
	player_view = FighterView.new()
	player_view.setup("player", "你", true)
	player_view.position = Vector2(250, GROUND_Y)
	stage.add_child(player_view)
	enemy_views.clear()
	var n: int = battle.enemies.size()
	for i in n:
		var e = battle.enemies[i]
		var v = FighterView.new()
		v.setup(String(e.id), e.name)
		var x := 930.0 if n == 1 else 700.0 + i * 480.0 / (n - 1)
		v.position = Vector2(x, GROUND_Y + (8 if i % 2 == 1 and n > 2 else 0))
		var idx: int = i
		v.clicked.connect(func():
			target_index = idx
			_refresh())
		stage.add_child(v)
		enemy_views.append(v)


# ---------------------------------------------------------------- 刷新

func _refresh() -> void:
	if battle == null or battle.player == null or enemy_views.size() != battle.enemies.size():
		return
	_play_feedback()
	if not battle.enemies[target_index].is_alive():
		var first = battle.first_alive_enemy()
		target_index = battle.enemies.find(first) if first != null else 0

	var p = battle.player
	var end_block: int = battle.preview_turn_end_block() if battle.result == "" else 0
	player_view.update_from(p, false, ("回合结束时 +%d 格挡" % end_block) if end_block > 0 else "")
	for i in enemy_views.size():
		enemy_views[i].update_from(battle.enemies[i], i == target_index)

	var enc: Dictionary = data.enemies.encounters[encounter_id] if data.enemies.encounters.has(encounter_id) else {}
	top_label.text = "第 %d 回合　%s" % [battle.turn, enc.get("name", "")]
	energy_label.text = "%d/%d" % [battle.energy, int(data.config.energy_per_turn)]
	var threshold := int(data.config.load_threshold)
	var ratio := clampf(float(battle.load_meter) / threshold, 0.0, 1.0)
	load_bar_fill.size.x = 164 * ratio
	load_bar_fill.color = Art.CYAN.lerp(Color("ff5a3a"), clampf((ratio - 0.5) * 2.0, 0.0, 1.0))
	load_label.text = "负荷 %d/%d" % [battle.load_meter, threshold]
	draw_label.text = str(battle.draw_pile.size())
	discard_label.text = str(battle.discard_pile.size())
	exhaust_label.text = str(battle.exhaust_pile.size())
	pile_box["exhaust_pile"].visible = battle.exhaust_pile.size() > 0

	channel_label.text = "[center]%s　　%s　　[color=#c8bfae]上一张伤害[/color] [b]%d[/b]　　[color=#c8bfae]本回合[/color] [b]%d[/b] 伤害 / [b]%d[/b] 张[/center]" % [
		_mods_text("传递槽", battle.pass_mods), _mods_text("储存", battle.stored_mods),
		battle.last_damage, battle.turn_damage, battle.played_this_turn]
	end_turn_button.disabled = battle.result != ""
	_refresh_hand()

	if battle.turn != _last_turn and battle.result == "":
		_last_turn = battle.turn
		_show_turn_banner("第 %d 回合" % battle.turn if battle.turn > 1 else "战斗开始")

	if battle.result != "" and not result_layer.visible:
		_show_result()


func _mods_text(title: String, mods: Array) -> String:
	if mods.is_empty():
		return "[color=#c8bfae]%s[/color] [color=#7a7488]空[/color]" % title
	var names: Array = []
	for m in mods:
		names.append("[color=#%s]%s[/color]" % [Art.CAT_COLOR[data.runes[m.id].cat].to_html(false), data.rune_label(m)])
	return "[color=#c8bfae]%s[/color] %s" % [title, "、".join(names)]


func _refresh_hand() -> void:
	for c in card_views:
		c.queue_free()
	card_views.clear()
	hovered_card = -1
	preview_panel.visible = false
	var n: int = battle.hand.size()
	for i in n:
		var cv = CardView.new()
		cv.setup(data, battle.hand[i])
		cv.set_playable(battle.can_play(i))
		var idx: int = i
		cv.hovered.connect(func(on): _on_card_hover(idx, on))
		cv.clicked.connect(func(): _on_card_clicked(idx))
		hand_layer.add_child(cv)
		card_views.append(cv)
	_layout_hand(false)


## 扇形手牌：中间高两边低，每张转一点角度；悬停的那张放大抬起，左右的让开
func _layout_hand(animate := true) -> void:
	var n := card_views.size()
	if n == 0:
		return
	var spacing := minf(140.0, (HAND_SPAN - CardView.W) / max(1, n - 1))
	var mid := (n - 1) / 2.0
	for i in n:
		var cv = card_views[i]
		var off := i - mid
		var x := 640.0 + off * spacing - CardView.W / 2
		var y := HAND_BOTTOM - CardView.H + absf(off) * absf(off) * 4.0
		var rot := deg_to_rad(off * 3.0)
		var sc := Vector2.ONE
		cv.z_index = i
		if hovered_card >= 0:
			if i == hovered_card:
				y = 712.0 - CardView.H
				rot = 0.0
				sc = Vector2(1.32, 1.32)
				cv.z_index = 100
			else:
				x += 60.0 * signf(i - hovered_card)
		if animate:
			var tw: Tween = cv.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(cv, "position", Vector2(x, y), 0.12)
			tw.tween_property(cv, "rotation", rot, 0.12)
			tw.tween_property(cv, "scale", sc, 0.12)
		else:
			cv.position = Vector2(x, y)
			cv.rotation = rot
			cv.scale = sc


func _on_card_hover(idx: int, on: bool) -> void:
	if on:
		hovered_card = idx
		preview_label.text = _preview_bbcode(RuneProgram.preview_text(data, battle.hand[idx], battle))
		preview_panel.visible = true
		preview_panel.reset_size()
		_place_preview.call_deferred(idx)
	elif hovered_card == idx:
		hovered_card = -1
		preview_panel.visible = false
	_layout_hand()


## 放在卡旁边、底边和卡对齐：挡住的是旁边的手牌，不挡敌人
func _place_preview(idx: int) -> void:
	if idx != hovered_card or idx >= card_views.size():
		return
	preview_panel.reset_size()
	var cv = card_views[idx]
	var x: float = cv.position.x + CardView.W * 1.32 / 2 + CardView.W / 2 + 10
	if x + preview_panel.size.x > 1270:
		x = cv.position.x + CardView.W / 2 - CardView.W * 1.32 / 2 - preview_panel.size.x - 10
	preview_panel.position = Vector2(x, maxf(50.0, 712.0 - preview_panel.size.y))


func _preview_bbcode(text: String) -> String:
	var lines := text.split("\n")
	if lines.size() > 0:
		lines[0] = "[b][color=#ffcf5a]%s[/color][/b]" % lines[0]
	return "\n".join(lines)


## 给截图工具用：模拟鼠标停在第 i 张卡上
func _debug_hover(i: int) -> void:
	if i < card_views.size():
		_on_card_hover(i, true)


func _on_card_clicked(idx: int) -> void:
	if idx >= card_views.size() or not battle.can_play(idx):
		return
	var cv = card_views[idx]
	var ghost_pos: Vector2 = cv.position
	var card = battle.hand[idx]
	if battle.play_card(idx, target_index):
		_card_ghost(card, ghost_pos)


## 打出的卡飞向场地中间然后消失
func _card_ghost(card, from: Vector2) -> void:
	var g = CardView.new()
	g.setup(data, card)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.position = from
	g.scale = Vector2(1.2, 1.2)
	fx_layer.add_child(g)
	var tw: Tween = g.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(g, "position", Vector2(640 - CardView.W / 2, 160), 0.28)
	tw.tween_property(g, "scale", Vector2(0.7, 0.7), 0.35)
	tw.tween_property(g, "modulate:a", 0.0, 0.25).set_delay(0.2)
	tw.chain().tween_callback(g.queue_free)


func _on_end_turn() -> void:
	if battle.result != "":
		return
	var attackers: Array = []
	for i in battle.enemies.size():
		var e = battle.enemies[i]
		if e.is_alive() and e.current_intent().get("type", "") == "attack":
			attackers.append(i)
	battle.end_turn()
	for i in attackers:
		if i < enemy_views.size():
			enemy_views[i].lunge(-1.0)


# ---------------------------------------------------------------- 打击感：飘字、受击、横幅

func _snapshot() -> void:
	_prev = { "p": [battle.player.hp, battle.player.block], "e": [] }
	for e in battle.enemies:
		_prev.e.append([e.hp, e.block])


func _play_feedback() -> void:
	if _prev.is_empty():
		_snapshot()
		return
	_feedback_for(player_view, battle.player, _prev.p, true)
	for i in battle.enemies.size():
		if i < _prev.e.size():
			_feedback_for(enemy_views[i], battle.enemies[i], _prev.e[i], false)
	_snapshot()


func _feedback_for(view, c, prev: Array, is_player: bool) -> void:
	var dhp: int = c.hp - int(prev[0])
	var dblock: int = c.block - int(prev[1])
	var at: Vector2 = view.center_pos()
	if dhp < 0:
		_float_text(str(dhp), at, Color("ff5a4a"), 44)
		view.hit_flash()
		if is_player:
			_shake(10.0)
	elif dhp > 0:
		_float_text("+%d" % dhp, at, Art.GREEN, 36)
	if dblock > 0:
		_float_text("+%d 格挡" % dblock, at + Vector2(0, 40), Art.BLUE, 26)
		view.block_flash()
	elif dblock < 0 and c.block == 0 and dhp == 0 and int(prev[1]) > 0 and battle.turn == _last_turn:
		_float_text("格挡破碎", at + Vector2(0, 40), Art.BLUE, 22)


func _float_text(text: String, at: Vector2, color: Color, size: int) -> void:
	var l := Art.num_label(text, size, color, 10)
	l.size = Vector2(240, 60)
	l.position = at - Vector2(120, 30) + Vector2(randf_range(-24, 24), 0)
	l.pivot_offset = Vector2(120, 30)
	l.scale = Vector2(0.4, 0.4)
	fx_layer.add_child(l)
	var tw: Tween = l.create_tween()
	tw.tween_property(l, "scale", Vector2(1.15, 1.15), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "scale", Vector2.ONE, 0.08)
	tw.parallel().tween_property(l, "position:y", l.position.y - 70, 0.9).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.3)
	tw.tween_callback(l.queue_free)


func _shake(strength: float) -> void:
	var tw: Tween = create_tween()
	for i in 6:
		var k := strength * (1.0 - i / 6.0)
		tw.tween_property(stage, "position", Vector2(randf_range(-k, k), randf_range(-k, k)), 0.04)
	tw.tween_property(stage, "position", Vector2.ZERO, 0.05)


func _show_turn_banner(text: String) -> void:
	(turn_banner.get_node("Text") as Label).text = text
	turn_banner.visible = true
	turn_banner.modulate.a = 0.0
	turn_banner.scale = Vector2(0.9, 0.9)
	turn_banner.pivot_offset = turn_banner.size / 2
	var tw: Tween = turn_banner.create_tween()
	tw.tween_property(turn_banner, "modulate:a", 1.0, 0.15)
	tw.parallel().tween_property(turn_banner, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)
	tw.tween_interval(0.55)
	tw.tween_property(turn_banner, "modulate:a", 0.0, 0.25)
	tw.tween_callback(func(): turn_banner.visible = false)


func _show_result() -> void:
	var win: bool = battle.result == "win"
	result_title.text = "胜利！" if win else "倒下了……"
	result_banner.texture = Art.tex("ui/banner_red" if win else "ui/banner_gray")
	result_layer.visible = true
	result_layer.modulate.a = 0.0
	var tw: Tween = result_layer.create_tween()
	tw.tween_interval(0.5)
	tw.tween_property(result_layer, "modulate:a", 1.0, 0.3)


func _on_logged(text: String) -> void:
	log_label.append_text(text + "\n")
