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
var _prev_hand: Array = []      # 上一次刷新时手里的卡（对象），用来判断哪些是新抽到的
var _draw_delay := 0.0         # 回合结束后，等弃牌动画飞完再发新牌
var _prev_energy := -1
var _hand_key_prev: Array = []
var _finished_sent := false
var _prev_backlash := 0
# 打击感：战斗规则发来的事件（每一下命中、引爆、组合）排队一个个播
var _fx_cursor := 0.0          # 下一个特效最早什么时候播（秒）
var _combo_cursor := 0.0
var _fx_handled := {}          # 这次刷新里已经由逐下特效显示过伤害的敌人，不再弹汇总数字
var heat_label: Label          # 本回合伤害计数，越打越大
var _heat_prev := 0
var combo_banner: Control
var relic_bar: HBoxContainer
var relic_views := {}           # 遗物 id → 图标（生效时闪一下）
var _discovered := {}          # 已经发现过的组合（存在 user://，跨局保留）
const DISCOVERED_PATH := "user://discovered_combos.json"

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
var turn_banner_bg: TextureRect
var energy_orb: Control
var pile_viewer: Control


func _ready() -> void:
	if data == null:
		data = GameData.load_all()
	_apply_cjk_font()
	_build_ui()
	if not run_mode:
		_new_battle()


## 一局模式：由地图界面调用，指定遭遇、牌组和当前生命
func start_run_battle(p_encounter: String, deck: Array, hp: int, codex = null, relics: Array = []) -> void:
	run_mode = true
	encounter_id = p_encounter
	run_args = { "deck": deck, "hp": hp, "codex": codex, "relics": relics }
	encounter_pick.visible = false
	pick_label.visible = false
	again_button.text = "继续"
	_new_battle()


func _new_battle() -> void:
	battle = Battle.new()
	log_label.clear()
	target_index = 0
	_last_turn = 0
	_prev_hand = []
	_hand_key_prev = []
	_finished_sent = false
	_prev_energy = -1
	_prev_backlash = 0
	_draw_delay = 0.35
	battle.logged.connect(_on_logged)
	battle.fx.connect(_on_fx)
	_fx_cursor = 0.0
	_combo_cursor = 0.0
	_fx_handled = {}
	_heat_prev = 0
	battle.setup(data, encounter_id, run_args.get("deck", []), -1, run_args.get("hp", -1), run_args.get("codex", null), run_args.get("relics", []))
	_build_relic_bar()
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
	var hint_text := "点敌人选目标 · 鼠标停在卡上看预览 · 点卡打出 · 金框是法典卡"
	if String(data.config.get("codex_mode", "zone")) == "zone":
		hint_text += "：先打普通卡充能，每回合各一次"
	var hint := Art.label(hint_text, 15, Art.DIM)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_row.add_child(hint)
	pick_label = Art.label("对手：", 16)
	top_row.add_child(pick_label)
	encounter_pick = OptionButton.new()
	encounter_pick.add_theme_font_size_override("font_size", 15)
	encounter_pick.focus_mode = Control.FOCUS_NONE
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
	log_btn.focus_mode = Control.FOCUS_NONE
	log_btn.tooltip_text = "快捷键：空格 结束回合　1~9 打出第几张卡　Tab 换目标　Esc 关闭窗口"
	log_btn.add_theme_font_size_override("font_size", 15)
	log_btn.pressed.connect(func(): log_panel.visible = not log_panel.visible)
	top_row.add_child(log_btn)

	# 遗物栏：顶部条下面一排小图标，生效时闪一下
	relic_bar = HBoxContainer.new()
	relic_bar.position = Vector2(14, 50)
	relic_bar.add_theme_constant_override("separation", 5)
	relic_bar.z_index = 60
	add_child(relic_bar)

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
	energy_orb = Art.icon("icons/energy", 112, "能量：打出卡牌要花的费用。每回合开始回满。")
	energy_orb.position = Vector2(26, 560)
	energy_orb.pivot_offset = Vector2(56, 56)
	add_child(energy_orb)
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
	end_turn_button.focus_mode = Control.FOCUS_NONE
	end_turn_button.tooltip_text = "快捷键：空格"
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

	# 本回合伤害：打得越多字越大、越金
	heat_label = Art.num_label("", 30, Art.GOLD, 10)
	heat_label.position = Vector2(390, 52)
	heat_label.size = Vector2(500, 70)
	heat_label.pivot_offset = Vector2(250, 35)
	heat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heat_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heat_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heat_label.visible = false
	add_child(heat_label)

	# 组合横幅
	combo_banner = Control.new()
	combo_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combo_banner.position = Vector2(290, 130)
	combo_banner.size = Vector2(700, 160)
	combo_banner.pivot_offset = Vector2(350, 80)
	combo_banner.visible = false
	combo_banner.z_index = 320
	add_child(combo_banner)
	var cbg := TextureRect.new()
	cbg.texture = Art.tex("ui/banner_red")
	cbg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cbg.size = combo_banner.size
	cbg.modulate = Color(1, 0.85, 0.6)
	combo_banner.add_child(cbg)
	var cname := Art.title("", 54, Art.GOLD)
	cname.name = "Name"
	cname.position = Vector2(0, 12)
	cname.size = Vector2(700, 72)
	combo_banner.add_child(cname)
	var ctext := Art.label("", 18, Color.WHITE, Art.font_bold(), 5)
	ctext.name = "Text"
	ctext.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ctext.position = Vector2(0, 84)
	ctext.size = Vector2(700, 30)
	combo_banner.add_child(ctext)
	var calso := Art.label("", 15, Color("ffd9a0"), Art.font_bold(), 4)
	calso.name = "Also"
	calso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	calso.position = Vector2(0, 116)
	calso.size = Vector2(700, 26)
	combo_banner.add_child(calso)
	var cnew := Art.label("新发现！", 18, Art.OUTLINE, Art.font_bold(), 0)
	cnew.name = "New"
	cnew.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cnew.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cnew.position = Vector2(560, -6)
	cnew.size = Vector2(110, 32)
	var cnew_bg := ColorRect.new()
	cnew_bg.name = "NewBg"
	cnew_bg.color = Art.GOLD
	cnew_bg.position = cnew.position
	cnew_bg.size = cnew.size
	combo_banner.add_child(cnew_bg)
	combo_banner.add_child(cnew)
	_load_discovered()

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
	turn_banner_bg = TextureRect.new()
	turn_banner_bg.texture = Art.tex("ui/banner_blue")
	turn_banner_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	turn_banner_bg.size = turn_banner.size
	turn_banner.add_child(turn_banner_bg)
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
	again_button.focus_mode = Control.FOCUS_NONE
	again_button.pressed.connect(func():
		if run_mode:
			if not _finished_sent:
				_finished_sent = true
				finished.emit(battle.result, battle.player.hp)
		else:
			_new_battle())
	result_layer.add_child(again_button)
	var again_hint := Art.label("（空格）", 14, Art.DIM)
	again_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	again_hint.position = Vector2(540, 444)
	again_hint.size = Vector2(200, 20)
	result_layer.add_child(again_hint)


func _pile(icon_name: String, pos: Vector2, tip: String) -> Label:
	var box := Control.new()
	box.position = pos
	box.size = Vector2(60, 60)
	box.tooltip_text = tip + "\n（点击查看）"
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	box.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_show_pile(icon_name))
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
	if _prev_energy >= 0 and battle.energy != _prev_energy:
		_pulse(energy_orb, 1.15 if battle.energy > _prev_energy else 0.9)
	_prev_energy = battle.energy
	if battle.backlash_count > _prev_backlash:
		_prev_backlash = battle.backlash_count
		# 和组合横幅错开，别叠在一起
		var now := Time.get_ticks_msec() / 1000.0
		var wait := maxf(0.0, _combo_cursor - now)
		get_tree().create_timer(wait).timeout.connect(func():
			_show_turn_banner("反噬！", "ui/banner_red")
			_shake(14.0)
			_pulse(load_box, 1.2))
	var threshold: int = battle.load_threshold()
	var ratio := clampf(float(battle.load_meter) / threshold, 0.0, 1.0)
	load_bar_fill.size.x = 164 * ratio
	load_bar_fill.color = Art.CYAN.lerp(Color("ff5a3a"), clampf((ratio - 0.5) * 2.0, 0.0, 1.0))
	load_label.text = ("负荷 %d/%d 过热" if battle.overheated else "负荷 %d/%d") % [battle.load_meter, threshold]
	load_label.add_theme_color_override("font_color", Color("ffb070") if battle.overheated else Color.WHITE)
	draw_label.text = str(battle.draw_pile.size())
	discard_label.text = str(battle.discard_pile.size())
	exhaust_label.text = str(battle.exhaust_pile.size())
	pile_box["exhaust_pile"].visible = battle.exhaust_pile.size() > 0

	channel_label.text = "[center]%s　　%s　　[color=#c8bfae]上一张伤害[/color] [b]%d[/b]　　[color=#c8bfae]本回合[/color] [b]%d[/b] 伤害 / [b]%d[/b] 张[/center]" % [
		_mods_text("传递槽", battle.pass_mods), _mods_text("储存", battle.stored_mods),
		battle.last_damage, battle.turn_damage, battle.played_this_turn]
	end_turn_button.disabled = battle.result != ""
	_refresh_heat()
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


## 屏幕下方一排卡 = 法典栏（左边几张）+ 手牌。下面这几个函数把「第 i 张」翻译成法典或手牌
func _nc() -> int:
	return battle.codex.size()


func _shown() -> Array:
	return battle.codex + battle.hand


func _card_at(i: int):
	return battle.codex[i] if i < _nc() else battle.hand[i - _nc()]


func _can_at(i: int) -> bool:
	return battle.can_play_codex(i) if i < _nc() else battle.can_play(i - _nc())


func _play_at(i: int) -> bool:
	return battle.play_codex(i, target_index) if i < _nc() else battle.play_card(i - _nc(), target_index)


func _hand_key() -> Array:
	var key: Array = []
	for i in battle.codex.size():
		key.append([battle.codex[i], battle.codex_used[i], mini(battle.charge, battle.codex_charge_need())])
	for c in battle.hand:
		key.append([c, c.sealed, c.runes.size()])
	return key


func _refresh_hand() -> void:
	# 手牌没变（同样的卡、同样的顺序）就只更新「能不能出」，不重建：
	# 正在飞的发牌动画不会被打断，鼠标悬停也不会闪一下
	var key := _hand_key()
	var shown := _shown()
	if key == _hand_key_prev and card_views.size() == shown.size():
		for i in card_views.size():
			card_views[i].set_playable(_can_at(i))
		if hovered_card >= 0 and hovered_card < shown.size():
			preview_label.text = _preview_bbcode(RuneProgram.preview_text(data, shown[hovered_card], battle))
		return
	_hand_key_prev = key
	for c in card_views:
		c.queue_free()
	card_views.clear()
	hovered_card = -1
	preview_panel.visible = false
	var n: int = shown.size()
	var fresh: Array = []
	for i in n:
		var cv = CardView.new()
		cv.setup(data, shown[i])
		if i < _nc():
			var need: int = battle.codex_charge_need()
			if battle.codex_used[i]:
				cv.set_mark("已用")
			elif battle.charge < need:
				cv.set_mark("充能 %d/%d" % [battle.charge, need])
			else:
				cv.set_mark("")
		cv.set_playable(_can_at(i))
		var idx: int = i
		cv.hovered.connect(func(on): _on_card_hover(idx, on))
		cv.clicked.connect(func(): _on_card_clicked(idx))
		hand_layer.add_child(cv)
		card_views.append(cv)
		if not _prev_hand.has(shown[i]):
			fresh.append(cv)
	_prev_hand = shown.duplicate()
	_layout_hand(false)
	# 新抽到的牌从左下抽牌堆一张张飞进手里（发牌感）
	var k := 0
	for cv in fresh:
		var to_pos: Vector2 = cv.position
		var to_rot: float = cv.rotation
		cv.position = pile_box["draw_pile"].position + Vector2(-60, -180)
		cv.rotation = -0.6
		cv.scale = Vector2(0.25, 0.25)
		cv.modulate.a = 0.0
		var tw: Tween = cv.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		var d := _draw_delay + k * 0.08
		tw.tween_property(cv, "position", to_pos, 0.32).set_delay(d)
		tw.tween_property(cv, "rotation", to_rot, 0.32).set_delay(d)
		tw.tween_property(cv, "scale", Vector2.ONE, 0.32).set_delay(d)
		tw.tween_property(cv, "modulate:a", 1.0, 0.12).set_delay(d)
		k += 1
	_draw_delay = 0.0


## 扇形手牌：中间高两边低，每张转一点角度；悬停的那张放大抬起，左右的让开
func _layout_hand(animate := true) -> void:
	var n := card_views.size()
	if n == 0:
		return
	# 法典卡和手牌之间空出一点，看得出是两组
	var gap := 36.0 if _nc() > 0 and n > _nc() else 0.0
	var spacing := minf(140.0, (HAND_SPAN - CardView.W - gap) / max(1, n - 1))
	var mid := (n - 1) / 2.0
	for i in n:
		var cv = card_views[i]
		var off := i - mid
		var x := 640.0 + off * spacing - CardView.W / 2 + (gap / 2 if i >= _nc() else -gap / 2)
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
		preview_label.text = _preview_bbcode(RuneProgram.preview_text(data, _card_at(idx), battle))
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
	if idx >= card_views.size() or battle.result != "":
		return
	var cv = card_views[idx]
	if not _can_at(idx):
		# 不能出也要有反馈：卡抖一下，说清楚为什么
		cv.shake()
		var why := "能量不足"
		if idx < _nc():
			if battle.codex_used[idx]:
				why = "本回合已用"
			elif battle.charge < battle.codex_charge_need():
				why = "先打 %d 张普通卡充能" % (battle.codex_charge_need() - battle.charge)
		elif battle.hand[idx - _nc()].sealed:
			why = "被封印"
		_float_text(why, cv.position + Vector2(CardView.W / 2, -10), Art.PURPLE if why != "能量不足" else Color("ff8a5a"), 26)
		if why == "能量不足":
			_pulse(energy_orb, 0.85)
			var tw: Tween = energy_label.create_tween()
			energy_label.add_theme_color_override("font_color", Color("ff5a4a"))
			tw.tween_interval(0.35)
			tw.tween_callback(func(): energy_label.add_theme_color_override("font_color", Color.WHITE))
		return
	var ghost_pos: Vector2 = cv.position
	var card = _card_at(idx)
	if idx >= _nc():
		_prev_hand.erase(card)
	if _play_at(idx):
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
	var old_hand: Array = battle.hand.duplicate()
	var old_pos: Array = []
	for i in range(_nc(), card_views.size()):
		old_pos.append(card_views[i].position)
	preview_panel.visible = false
	_draw_delay = 0.4
	battle.end_turn()
	# 没留下的手牌飞进右下弃牌堆
	var flew := 0
	for i in old_hand.size():
		if battle.hand.has(old_hand[i]) or i >= old_pos.size():
			continue
		var g = CardView.new()
		g.setup(data, old_hand[i])
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.position = old_pos[i]
		fx_layer.add_child(g)
		var tw: Tween = g.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		var d := flew * 0.04
		tw.tween_property(g, "position", pile_box["discard_pile"].position + Vector2(-60, -190), 0.3).set_delay(d)
		tw.tween_property(g, "scale", Vector2(0.2, 0.2), 0.3).set_delay(d)
		tw.tween_property(g, "rotation", 0.8, 0.3).set_delay(d)
		tw.chain().tween_callback(g.queue_free)
		flew += 1
	# 敌人一个接一个扑过来，比同时动更容易看清是谁打的
	for j in attackers.size():
		var i: int = attackers[j]
		if i < enemy_views.size():
			var v = enemy_views[i]
			get_tree().create_timer(j * 0.18).timeout.connect(func():
				if is_instance_valid(v):
					v.lunge(-1.0))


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
			_feedback_for(enemy_views[i], battle.enemies[i], _prev.e[i], false, _fx_handled.has(i))
	_fx_handled = {}
	_snapshot()


func _feedback_for(view, c, prev: Array, is_player: bool, handled := false) -> void:
	var dhp: int = c.hp - int(prev[0])
	var dblock: int = c.block - int(prev[1])
	var at: Vector2 = view.center_pos()
	if dhp < 0 and handled:
		pass   # 逐下特效已经把每一下伤害都弹过了
	elif dhp < 0:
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


func _show_turn_banner(text: String, bg := "ui/banner_blue") -> void:
	(turn_banner.get_node("Text") as Label).text = text
	turn_banner_bg.texture = Art.tex(bg)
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


## 数字变了就让它所在的图标「跳」一下，提醒玩家看这里
func _pulse(node: Control, peak: float) -> void:
	if node == null:
		return
	node.pivot_offset = node.size / 2
	var tw: Tween = node.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector2(peak, peak), 0.08)
	tw.tween_property(node, "scale", Vector2.ONE, 0.2)


# ---------------------------------------------------------------- 爽感：逐下伤害、引爆、组合横幅

## 战斗规则每发生一件事就发一个事件过来；这里排队，按节奏一个个播。
## 原则：一张卡打出很多下时，「一下一下」看见比「一次性掉一大截血」爽得多。
func _build_relic_bar() -> void:
	for c in relic_bar.get_children():
		c.queue_free()
	relic_views = {}
	for id in battle.relics:
		var ic := Art.relic_icon(data, id, 36)
		relic_bar.add_child(ic)
		relic_views[id] = ic


## 遗物生效：图标放大、变亮一下
func _flash_relic(id: String) -> void:
	var ic = relic_views.get(id)
	if ic == null or not is_instance_valid(ic):
		return
	var tw: Tween = ic.create_tween()
	ic.modulate = Color(2.2, 2.0, 1.4)
	tw.tween_property(ic, "scale", Vector2(1.45, 1.45), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(ic, "modulate", Color.WHITE, 0.45)
	tw.tween_property(ic, "scale", Vector2.ONE, 0.2)
	_float_text(String(data.relic_def(id).get("name", "")), Vector2(maxf(ic.global_position.x + 18, 140), 112), Art.GOLD, 20)


func _on_fx(ev: Dictionary) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if ev.t == "relic":
		var at := maxf(now, _fx_cursor)
		get_tree().create_timer(maxf(0.0, at - now)).timeout.connect(func(): _flash_relic(String(ev.id)))
		return
	if ev.t == "combo":
		# 等这张卡的伤害数字播完再亮横幅
		var at := maxf(maxf(now + 0.25, _fx_cursor + 0.1), _combo_cursor)
		_combo_cursor = at + 1.4
		get_tree().create_timer(at - now).timeout.connect(func(): _show_combo(ev))
		return
	if ev.t in ["hit", "burn_tick"]:
		_fx_handled[int(ev.target)] = true
	var start := maxf(now, _fx_cursor)
	var step: float = { "hit": 0.11, "burn": 0.06, "detonate": 0.3, "burn_tick": 0.14 }.get(ev.t, 0.1)
	_fx_cursor = start + step
	if start - now < 0.01:
		_play_fx(ev)
	else:
		get_tree().create_timer(start - now).timeout.connect(func(): _play_fx(ev))


func _play_fx(ev: Dictionary) -> void:
	var i: int = int(ev.get("target", -1))
	if i < 0 or i >= enemy_views.size() or not is_instance_valid(enemy_views[i]):
		return
	var v = enemy_views[i]
	var at: Vector2 = v.center_pos()
	match ev.t:
		"hit":
			var n: int = int(ev.amount)
			if n <= 0:
				if int(ev.get("blocked", 0)) > 0:
					_float_text("格挡", at + Vector2(0, 30), Art.BLUE, 26)
				return
			# 数字越大字越大、颜色越往金色走，震屏也越重
			var size: int = clampi(36 + int(n * 1.2), 36, 116)
			var col: Color = Color("ff5a4a") if n < 12 else (Color("ff8a2a") if n < 30 else Art.GOLD)
			_float_text(str(n), at + Vector2(0, -10), col, size)
			v.hit_flash()
			_shake(minf(3.0 + n * 0.3, 22.0))
		"burn":
			_float_text("+%d 燃烧" % int(ev.amount), at + Vector2(0, -70), Color("ffa040"), 24)
		"burn_tick":
			_float_text(str(int(ev.amount)), at, Color("ff8a2a"), clampi(32 + int(ev.amount), 32, 80))
			v.hit_flash()
		"detonate":
			_explode(at, int(ev.layers))


## 引爆：火焰图标炸开 + 全屏闪一下橙光 + 重震屏，层数越多越猛
func _explode(at: Vector2, layers: int) -> void:
	var power := clampf(layers / 15.0, 0.4, 2.0)
	var boom := TextureRect.new()
	boom.texture = Art.tex("icons/burn")
	boom.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	boom.size = Vector2(120, 120)
	boom.pivot_offset = Vector2(60, 60)
	boom.position = at - Vector2(60, 60)
	boom.scale = Vector2(0.3, 0.3)
	boom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.add_child(boom)
	var tw: Tween = boom.create_tween().set_parallel()
	tw.tween_property(boom, "scale", Vector2.ONE * (1.6 + power * 1.2), 0.35).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(boom, "modulate:a", 0.0, 0.35).set_delay(0.12)
	tw.chain().tween_callback(boom.queue_free)
	var flash := ColorRect.new()
	flash.color = Color(1.0, 0.55, 0.15, 0.18 + 0.12 * power)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.add_child(flash)
	var ft: Tween = flash.create_tween()
	ft.tween_property(flash, "modulate:a", 0.0, 0.3)
	ft.tween_callback(flash.queue_free)
	_float_text("引爆 %d 层！" % layers, at + Vector2(0, -90), Art.GOLD, 30)
	_shake(10.0 + 8.0 * power)


func _refresh_heat() -> void:
	var d: int = battle.turn_damage
	heat_label.visible = d > 0 and battle.result == ""
	if d == _heat_prev:
		return
	var grew := d > _heat_prev
	_heat_prev = d
	if d <= 0:
		return
	heat_label.text = "本回合 %d 伤害" % d
	heat_label.add_theme_font_size_override("font_size", clampi(26 + d / 3, 26, 60))
	heat_label.add_theme_color_override("font_color", Color.WHITE.lerp(Color("ff8a2a"), clampf(d / 60.0, 0.0, 1.0)).lerp(Art.GOLD, clampf((d - 60) / 60.0, 0.0, 1.0)))
	if grew:
		_pulse(heat_label, 1.25)


func _show_combo(ev: Dictionary) -> void:
	if not is_instance_valid(combo_banner):
		return
	var fresh: bool = not _discovered.has(ev.id)
	if fresh:
		_discovered[ev.id] = true
		_save_discovered()
	(combo_banner.get_node("Name") as Label).text = "「%s」" % ev.name
	(combo_banner.get_node("Text") as Label).text = ev.text
	var also: Array = ev.get("also", [])
	(combo_banner.get_node("Also") as Label).text = "同时触发：" + "、".join(also.map(func(n): return "「%s」" % n)) if also.size() > 0 else ""
	for cid in ev.get("ids", []):
		if not _discovered.has(cid):
			_discovered[cid] = true
			fresh = true
	if fresh:
		_save_discovered()
	combo_banner.get_node("New").visible = fresh
	combo_banner.get_node("NewBg").visible = fresh
	combo_banner.visible = true
	combo_banner.modulate.a = 0.0
	combo_banner.scale = Vector2(1.5, 1.5)
	var tw: Tween = combo_banner.create_tween()
	tw.tween_property(combo_banner, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(combo_banner, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.9)
	tw.tween_property(combo_banner, "modulate:a", 0.0, 0.2)
	tw.tween_callback(func(): combo_banner.visible = false)
	_shake(8.0)


func _load_discovered() -> void:
	if FileAccess.file_exists(DISCOVERED_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(DISCOVERED_PATH))
		if d is Dictionary:
			_discovered = d


func _save_discovered() -> void:
	var f := FileAccess.open(DISCOVERED_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_discovered))


# ---------------------------------------------------------------- 查看牌堆

## 点牌堆图标：把里面的牌摊开看。抽牌堆按名字排序，不泄露抽牌顺序。
func _show_pile(which: String) -> void:
	if battle == null:
		return
	_close_pile()
	var cards: Array
	var title_text: String
	match which:
		"draw_pile":
			cards = battle.draw_pile.duplicate()
			cards.sort_custom(func(a, b): return a.display_name(data) < b.display_name(data))
			title_text = "抽牌堆（按名字排序，不是抽牌顺序）"
		"discard_pile":
			cards = battle.discard_pile.duplicate()
			title_text = "弃牌堆"
		_:
			cards = battle.exhaust_pile.duplicate()
			title_text = "烧毁区"
	pile_viewer = Control.new()
	pile_viewer.set_anchors_preset(Control.PRESET_FULL_RECT)
	pile_viewer.z_index = 350
	add_child(pile_viewer)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.05, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			_close_pile())
	pile_viewer.add_child(dim)
	var t := Art.title("%s · %d 张" % [title_text, cards.size()], 34, Art.GOLD)
	t.position = Vector2(0, 26)
	t.size = Vector2(1280, 50)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pile_viewer.add_child(t)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(100, 90)
	scroll.size = Vector2(1080, 560)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pile_viewer.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(grid)
	const S := 0.8
	for c in cards:
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(CardView.W * S, CardView.H * S)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cv = CardView.new()
		cv.setup(data, c)
		cv.mouse_filter = Control.MOUSE_FILTER_PASS
		cv.pivot_offset = Vector2.ZERO
		cv.scale = Vector2(S, S)
		holder.add_child(cv)
		grid.add_child(holder)
	if cards.is_empty():
		var e := Art.label("（空）", 22, Art.DIM)
		e.position = Vector2(0, 320)
		e.size = Vector2(1280, 40)
		e.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pile_viewer.add_child(e)
	var close := Art.label("点任意空白处或按 Esc 关闭", 16, Art.DIM)
	close.position = Vector2(0, 670)
	close.size = Vector2(1280, 30)
	close.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pile_viewer.add_child(close)
	pile_viewer.modulate.a = 0.0
	pile_viewer.create_tween().tween_property(pile_viewer, "modulate:a", 1.0, 0.15)


func _close_pile() -> void:
	if pile_viewer != null and is_instance_valid(pile_viewer):
		pile_viewer.queue_free()
	pile_viewer = null


# ---------------------------------------------------------------- 快捷键

## 空格 结束回合 / 结果界面继续，1~9 打出对应的手牌，Tab 换目标，Esc 关窗口
## 用 _input 而不是 _unhandled_input：Tab 默认会被界面拿去切换按钮焦点
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo or battle == null:
		return
	var key: int = event.keycode
	if key == KEY_ESCAPE:
		if pile_viewer != null:
			_close_pile()
		elif log_panel.visible:
			log_panel.visible = false
		else:
			return
	elif pile_viewer != null:
		return
	elif key == KEY_SPACE or key == KEY_ENTER or key == KEY_KP_ENTER:
		if result_layer.visible:
			again_button.pressed.emit()
		elif battle.result == "":
			_on_end_turn()
		else:
			return
	elif key >= KEY_1 and key <= KEY_9:
		var i: int = key - KEY_1
		if i < card_views.size():
			_on_card_clicked(i)
	elif key == KEY_TAB:
		var n: int = battle.enemies.size()
		for step in range(1, n + 1):
			var j: int = (target_index + step) % n
			if battle.enemies[j].is_alive():
				target_index = j
				break
		_refresh()
	else:
		return
	get_viewport().set_input_as_handled()
