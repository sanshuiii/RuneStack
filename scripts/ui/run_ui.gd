## 一局游戏的界面：大地图 → 战斗 → 奖励 → 地图……直到打败 Boss 或倒下。
## 规则都在 scripts/core/run_state.gd，这里只负责显示和把点击转成调用。
## 地图横向从左往右走：每一列是一层，只能走到下一列相连的节点。
## 美术：地图是一张羊皮纸，节点是手绘图标，路线是墨线；弹层（奖励、休息、编程台）是深色面板。
extends Control

const GameData = preload("res://scripts/core/game_data.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const Card = preload("res://scripts/core/card.gd")
const RP = preload("res://scripts/core/rune_program.gd")
const MapCanvas = preload("res://scripts/ui/map_canvas.gd")
const Art = preload("res://scripts/ui/art.gd")
const CardView = preload("res://scripts/ui/card_view.gd")
const BattleScene = preload("res://scenes/battle.tscn")

const ICON := { "combat": "node_combat", "elite": "node_elite", "rest": "node_rest", "treasure": "node_treasure", "shop": "node_shop", "event": "node_event", "boss": "node_boss" }
const MAP_POS := Vector2(28, 70)
const MAP_W := 860.0
const MAP_H := 540.0

var data
var run
var map_root: Control
var canvas
var hp_label: Label
var deck_count_label: Label
var gold_label: Label
var info_label: Label
var relic_bar: HBoxContainer
var deck_label: RichTextLabel
var overlay: Control
var overlay_panel: PanelContainer
var overlay_box: VBoxContainer
var battle_ui = null
var workshop_button: Button
var ws_card := 0      # 编程台里选中的卡
var ws_slot := -1     # 选中的格子（-1 = 没选）
var title_layer: Control
var fader: ColorRect
var _fading := false


func _ready() -> void:
	data = GameData.load_all()
	theme = Art.build_theme(18)
	_build_ui()
	_new_run()
	_show_title()


func _new_run() -> void:
	run = RunState.new()
	run.start(data)
	_hide_overlay()
	_refresh()


# ---------------------------------------------------------------- 搭界面

func _build_ui() -> void:
	var bg := TextureRect.new()
	bg.texture = Art.tex("bg/map.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# 顶部状态条
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", Art.box("ui/panel_dark", 24, Vector4(20, 4, 14, 4)))
	top.position = Vector2(-8, -8)
	top.size = Vector2(1296, 58)
	add_child(top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	top.add_child(row)
	row.add_child(Art.icon("icons/heart", 36, "生命：战斗之间不会自动回复"))
	hp_label = Art.label("", 22, Color("ff8a7a"), Art.font_num(), 6)
	hp_label.custom_minimum_size.x = 90
	row.add_child(hp_label)
	row.add_child(Art.icon("icons/deck", 36, "牌组张数"))
	deck_count_label = Art.label("", 22, Art.TEXT, Art.font_num(), 6)
	deck_count_label.custom_minimum_size.x = 50
	row.add_child(deck_count_label)
	row.add_child(Art.icon("icons/gold", 34, "金币：战斗胜利获得，在商店花"))
	gold_label = Art.label("", 22, Art.GOLD, Art.font_num(), 6)
	gold_label.custom_minimum_size.x = 60
	row.add_child(gold_label)
	relic_bar = HBoxContainer.new()
	relic_bar.add_theme_constant_override("separation", 4)
	relic_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(relic_bar)
	info_label = Art.label("", 20, Art.GOLD, Art.font_title(), 5)
	info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(info_label)
	workshop_button = Button.new()
	workshop_button.icon = Art.tex("icons/workshop")
	workshop_button.expand_icon = false
	workshop_button.add_theme_constant_override("icon_max_width", 30)
	workshop_button.pressed.connect(func():
		ws_slot = -1
		_show_workshop())
	row.add_child(workshop_button)
	var help := Button.new()
	help.text = "教程"
	help.pressed.connect(func(): _show_tutorial(0))
	row.add_child(help)

	# 地图
	map_root = Control.new()
	map_root.position = MAP_POS
	map_root.size = Vector2(MAP_W, MAP_H)
	add_child(map_root)
	canvas = MapCanvas.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_root.add_child(canvas)

	# 图例
	var legend_panel := PanelContainer.new()
	legend_panel.add_theme_stylebox_override("panel", Art.box("ui/panel_dark", 24, Vector4(18, 4, 14, 4)))
	legend_panel.position = Vector2(24, 650)
	legend_panel.modulate.a = 0.92
	add_child(legend_panel)
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 6)
	legend_panel.add_child(legend)
	legend.add_child(Art.label("从左往右走：", 15, Art.DIM))
	for k in ["combat", "elite", "rest", "treasure", "shop", "event", "boss"]:
		legend.add_child(Art.icon("icons/" + ICON[k], 30))
		var l := Art.label(RunState.TYPE_NAME[k] + "　", 15, Art.TEXT, Art.font_bold())
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		legend.add_child(l)

	# 牌组面板
	var deck_panel := PanelContainer.new()
	deck_panel.position = Vector2(910, 66)
	deck_panel.size = Vector2(354, 636)
	add_child(deck_panel)
	var dv := VBoxContainer.new()
	deck_panel.add_child(dv)
	var dt := Art.title("牌组", 30)
	dv.add_child(dt)
	deck_label = RichTextLabel.new()
	deck_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	deck_label.bbcode_enabled = true
	deck_label.add_theme_font_size_override("normal_font_size", 15)
	deck_label.add_theme_font_size_override("bold_font_size", 17)
	deck_label.add_theme_constant_override("line_separation", 2)
	dv.add_child(deck_label)

	# 弹层：半透明黑底 + 居中面板
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.05, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	overlay_panel = PanelContainer.new()
	center.add_child(overlay_panel)
	overlay_box = VBoxContainer.new()
	overlay_box.add_theme_constant_override("separation", 14)
	overlay_panel.add_child(overlay_box)
	overlay.visible = false

	# 转场用的黑幕：切换地图 / 战斗时先变黑再变亮，比直接「跳」过去舒服
	fader = ColorRect.new()
	fader.color = Color(0.02, 0.01, 0.03, 0.0)
	fader.set_anchors_preset(Control.PRESET_FULL_RECT)
	fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fader.z_index = 1000
	add_child(fader)


# ---------------------------------------------------------------- 地图

func _node_pos(n: Dictionary) -> Vector2:
	var floors: int = run.map.floors
	var x: float = 34.0 + n.floor * (MAP_W - 80.0) / floors
	var y: float = MAP_H / 2.0 if n.id == "boss" else 44.0 + n.x * (MAP_H - 88.0) / 4.0
	return Vector2(x, y)


func _refresh() -> void:
	_save_record()
	hp_label.text = "%d/%d" % [run.hp, run.max_hp]
	deck_count_label.text = str(run.deck.size())
	gold_label.text = str(run.gold)
	for c in relic_bar.get_children():
		c.queue_free()
	for id in run.relics:
		relic_bar.add_child(Art.relic_icon(data, id, 38))
	info_label.text = "已赢 %d 场　·　%s" % [run.battles_won,
		"还没出发" if run.current == "" else "第 %d 层" % (int(run.node(run.current).floor) + 1)]

	for c in map_root.get_children():
		if c != canvas:
			c.queue_free()
	var lines: Array = []
	var rings: Array = []
	var choices: Array = run.choices()
	for id in run.map.nodes:
		var n: Dictionary = run.map.nodes[id]
		var p := _node_pos(n)
		for nid in n.next:
			var walked: bool = run.visited.has(id) and run.visited.has(nid)
			lines.append({ "a": p, "b": _node_pos(run.map.nodes[nid]), "walked": walked })
		var bsize := 104.0 if id == "boss" else 54.0
		var b := TextureButton.new()
		b.texture_normal = Art.tex("icons/" + ICON[n.type])
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.size = Vector2(bsize, bsize)
		b.position = p - b.size / 2.0
		b.pivot_offset = b.size / 2.0
		b.tooltip_text = RunState.TYPE_NAME[n.type]
		if run.visited.has(id):
			b.modulate = Color(0.55, 0.45, 0.4, 0.75)
			b.disabled = true
			rings.append({ "p": p, "r": bsize * 0.55, "kind": "visited" })
		elif choices.has(id):
			b.pressed.connect(_on_node.bind(id))
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			rings.append({ "p": p, "r": bsize * 0.62, "kind": "open" })
			var tw: Tween = b.create_tween().set_loops()
			tw.tween_property(b, "scale", Vector2(1.16, 1.16), 0.55).set_trans(Tween.TRANS_SINE)
			tw.tween_property(b, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_SINE)
		else:
			b.modulate = Color(0.72, 0.64, 0.56, 0.8)
			b.disabled = true
		map_root.add_child(b)
	# 「你在这里」：小法师站在当前节点上
	if run.current != "":
		var me := Art.icon("chars/player", 64)
		me.position = _node_pos(run.node(run.current)) - Vector2(32, 78)
		map_root.add_child(me)
		var bob: Tween = me.create_tween().set_loops()
		bob.tween_property(me, "position:y", me.position.y - 6, 0.7).set_trans(Tween.TRANS_SINE)
		bob.tween_property(me, "position:y", me.position.y, 0.7).set_trans(Tween.TRANS_SINE)
	canvas.lines = lines
	canvas.rings = rings
	canvas.queue_redraw()

	workshop_button.text = "编程台（背包 %d）" % run.rune_bag.size()
	workshop_button.disabled = run.result != ""
	var deck_lines: Array = []
	for d in run.codex:
		var c = Card.from_dict(d)
		deck_lines.append("[color=#ffcf5a]★[/color] [b]%s[/b] [color=#ffcf5a]法典 · %d 费 · %d/%d 槽[/color]\n    %s" % [
			c.display_name(data), int(data.frames[c.frame_id].cost), c.runes.size(), c.slot_count(data), Art.program_bbcode(data, c, RP.program_text(data, c))])
	for d in run.deck:
		var c = Card.from_dict(d)
		var kind := Art.card_kind(data, c)
		var kc: Color = { "attack": Color("ff8a72"), "block": Color("86c2ff"), "skill": Color("8ee07a"), "curse": Art.PURPLE }[kind]
		var f: Dictionary = data.frames[c.frame_id]
		deck_lines.append("[color=#%s]◆[/color] [b]%s[/b] [color=#a89c8a]%s框 · %d 费[/color]\n    %s" % [
			kc.to_html(false), c.display_name(data), f.name, int(f.cost), Art.program_bbcode(data, c, RP.program_text(data, c))])
	deck_label.text = "\n".join(deck_lines)


func _on_node(id: String) -> void:
	var type: String = run.enter(id)
	_refresh()
	match type:
		"combat", "elite", "boss":
			_start_battle(id)
		"treasure":
			_show_reward("王座宝箱：选一件改写规则的遗物" if run._reward_type() == "throne" else "宝箱：选一件遗物，另送一个符文")
		"rest":
			_show_rest()
		"shop":
			_show_shop()
		"event":
			_show_event()


# ---------------------------------------------------------------- 战斗

func _start_battle(id: String) -> void:
	_fade(func(): _open_battle(id))


func _open_battle(id: String) -> void:
	battle_ui = BattleScene.instantiate()
	battle_ui.data = data
	battle_ui.run_mode = true
	add_child(battle_ui)
	battle_ui.start_run_battle(run.encounter_for(id), run.deck, run.hp, run.codex, run.relics)
	battle_ui.finished.connect(_on_battle_finished)


func _on_battle_finished(result: String, hp: int) -> void:
	_fade(func(): _close_battle(result, hp))


func _close_battle(result: String, hp: int) -> void:
	if battle_ui == null:
		return
	var stats := { "turns": battle_ui.battle.turn, "backlash": battle_ui.battle.backlash_count }
	battle_ui.queue_free()
	battle_ui = null
	run.after_battle(result, hp, stats)
	_refresh()
	if run.result == "lose":
		_show_end("倒下了……", "走到第 %d 层，赢了 %d 场" % [int(run.node(run.current).floor) + 1, run.battles_won], false)
	elif run.result == "win":
		_show_end("通关！", "剩余生命 %d，牌组 %d 张" % [run.hp, run.deck.size()], true)
	else:
		var elite: bool = run.node(run.current).type == "elite"
		_show_reward("精英战胜利：选一个高级符文" if elite else "战斗胜利：选一张卡加入牌组")


# ---------------------------------------------------------------- 弹层：奖励 / 休息 / 结束

func _clear_overlay(title: String) -> void:
	for c in overlay_box.get_children():
		overlay_box.remove_child(c)
		c.queue_free()
	var l := Art.title(title, 34)
	overlay_box.add_child(l)
	if not overlay.visible:
		# 弹层出现时淡入并从略小弹到正常大小（只在第一次打开时，翻页不再弹）
		overlay.visible = true
		overlay.modulate.a = 0.0
		overlay_panel.scale = Vector2(0.94, 0.94)
		var tw: Tween = overlay.create_tween().set_parallel()
		tw.tween_property(overlay, "modulate:a", 1.0, 0.16)
		tw.tween_property(overlay_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		(func(): overlay_panel.pivot_offset = overlay_panel.size / 2).call_deferred()


func _hide_overlay() -> void:
	overlay.visible = false
	_refresh()


func _dim_hint(text: String) -> Label:
	var hint := Art.label(text, 16, Art.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return hint


func _show_reward(title: String) -> void:
	_clear_overlay(title)
	if run.last_gold_gain > 0:
		var gg := HBoxContainer.new()
		gg.alignment = BoxContainer.ALIGNMENT_CENTER
		gg.add_child(Art.icon("icons/gold", 32))
		gg.add_child(Art.label("+%d 金币" % run.last_gold_gain, 20, Art.GOLD, Art.font_bold()))
		overlay_box.add_child(gg)
		run.last_gold_gain = 0
	for note in run.bonus_notes:
		var nl := Art.label("★ " + note, 19, Art.GOLD, Art.font_bold(), 4)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		overlay_box.add_child(nl)
	run.bonus_notes = []
	var gift = run.bonus_rune()
	if gift != null:
		run.rune_bag.append(gift)
		var g := HBoxContainer.new()
		g.alignment = BoxContainer.ALIGNMENT_CENTER
		g.add_theme_constant_override("separation", 10)
		g.add_child(Art.label("另外获得：", 17, Art.GOLD))
		g.add_child(Art.rune_chip(data, gift, 40))
		g.add_child(Art.label(_rune_desc(gift).replace("\n", "　"), 16))
		overlay_box.add_child(g)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	overlay_box.add_child(row)
	var opts: Array = run.reward_options()
	for opt in opts:
		if opt.type == "card":
			row.add_child(_card_choice(opt))
			continue
		if opt.type == "relic":
			row.add_child(_relic_choice(opt))
			continue
		var b := Art.choice_button(Vector2(250, 250))
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 16
		v.offset_right = -16
		v.offset_top = 16
		v.offset_bottom = -12
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 6)
		b.add_child(v)
		var icon_holder := CenterContainer.new()
		icon_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(icon_holder)
		var desc := ""
		icon_holder.add_child(Art.rune_chip(data, opt.rune, 84))
		desc = _rune_desc(opt.rune)
		var lines := desc.split("\n", true, 1)
		var head := Art.label(lines[0], 18, Art.GOLD, Art.font_bold(), 4)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		head.custom_minimum_size.x = 218
		v.add_child(head)
		if lines.size() > 1:
			var body := Art.label(lines[1], 15)
			body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.custom_minimum_size.x = 218
			v.add_child(body)
		b.pressed.connect(func():
			run.take(opt)
			_hide_overlay())
		row.add_child(b)
	var has_card: bool = opts.any(func(o): return o.type == "card")
	var has_relic: bool = opts.any(func(o): return o.type == "relic")
	var hint := "新卡拿到就能打，符文是固定的。" if has_card else "拿到的符文进背包，随时点右上角「编程台」镶到法典卡上。"
	if has_relic:
		hint = "遗物一直生效，不用打出。王座遗物会改写一条基本规则，但都带代价。" if run._reward_type() == "throne" else "遗物一直生效，不用打出。会和同簇的符文、遗物互相咬合。"
	overlay_box.add_child(_dim_hint(hint))
	var skip := Button.new()
	skip.text = "跳过"
	skip.custom_minimum_size = Vector2(140, 0)
	skip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skip.pressed.connect(_hide_overlay)
	overlay_box.add_child(skip)


const RARITY_NAME := { "common": "普通", "uncommon": "罕见", "rare": "稀有", "throne": "王座" }


## 奖励里的一件遗物：图标 + 名字 + 稀有度和簇 + 效果
func _relic_choice(opt: Dictionary) -> Button:
	var d: Dictionary = data.relic_def(opt.relic)
	var b := Art.choice_button(Vector2(250, 280))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 16
	v.offset_right = -16
	v.offset_top = 18
	v.offset_bottom = -12
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 8)
	b.add_child(v)
	var ic := CenterContainer.new()
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := Art.relic_icon(data, opt.relic, 84)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.add_child(icon)
	v.add_child(ic)
	var head := Art.label(d.name, 22, Art.GOLD, Art.font_bold(), 4)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var sub := Art.label("%s · %s簇" % [RARITY_NAME.get(d.rarity, ""), d.cluster], 15, Art.RARITY_BORDER.get(d.rarity, Art.DIM), Art.font_bold(), 3)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var body := Art.label(d.text, 15)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = 218
	v.add_child(body)
	b.pressed.connect(func():
		run.take(opt)
		_refresh()
		_hide_overlay())
	return b


## 奖励里的一张预制卡：直接画出卡面，鼠标停上去看预览
func _card_choice(opt: Dictionary) -> Button:
	var b := Art.choice_button(Vector2(220, 330))
	var c = Card.from_dict(opt.card)
	var cv = CardView.new()
	cv.setup(data, c)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.pivot_offset = Vector2.ZERO
	cv.position = Vector2(20, 16)
	b.add_child(cv)
	var rl := Art.label(RARITY_NAME.get(opt.card.get("rarity", ""), ""), 15, Art.GOLD, Art.font_bold(), 3)
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rl.position = Vector2(0, 290)
	rl.size = Vector2(220, 24)
	rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(rl)
	b.tooltip_text = RP.preview_text(data, c)
	b.pressed.connect(func():
		run.take(opt)
		_hide_overlay())
	return b


func _rune_desc(r: Dictionary) -> String:
	var d: Dictionary = data.runes[r.id]
	var text: String = String(d.get("text", "")).replace("X", str(data.rune_value(r)))
	return "%s（%s）　负荷 %d\n%s" % [data.rune_label(r), Art.CAT_NAME[d.cat], data.rune_load(r), text]


func _frame_desc(fid: String) -> String:
	var f: Dictionary = data.frames[fid]
	return "%s框　%d 费 · %d 槽\n%s" % [f.name, int(f.cost), int(f.slots), f.trait_text if f.trait_text != "" else "无特性"]


# ---------------------------------------------------------------- 编程台

func _show_workshop() -> void:
	_clear_overlay("编程台")
	overlay_box.add_child(_dim_hint("把背包里的符文镶进法典卡，调整顺序。符文从左到右执行，就像一小段程序。其他卡是固定的。"))
	ws_card = clampi(ws_card, 0, run.codex.size() - 1)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	overlay_box.add_child(row)

	# 左：牌组
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(300, 470)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	for i in run.codex.size():
		var c = Card.from_dict(run.codex[i])
		var b := Art.row_button(Vector2(284, 58), i == ws_card)
		var rt := RichTextLabel.new()
		rt.bbcode_enabled = true
		rt.scroll_active = false
		rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rt.set_anchors_preset(Control.PRESET_FULL_RECT)
		rt.offset_left = 12
		rt.offset_top = 5
		rt.offset_right = -10
		rt.add_theme_font_size_override("normal_font_size", 14)
		rt.add_theme_font_size_override("bold_font_size", 16)
		rt.text = "[b]%s[/b]  [color=#a89c8a]%d/%d 槽[/color]\n%s" % [c.display_name(data), c.runes.size(), c.slot_count(data),
			Art.program_bbcode(data, c, RP.program_text(data, c))]
		b.add_child(rt)
		var idx: int = i
		b.pressed.connect(func():
			ws_card = idx
			ws_slot = -1
			_show_workshop())
		list.add_child(b)

	# 中：选中的卡 + 格子 + 背包
	var mid := VBoxContainer.new()
	mid.custom_minimum_size = Vector2(470, 0)
	mid.add_theme_constant_override("separation", 10)
	row.add_child(mid)
	var card: Dictionary = run.codex[ws_card]
	var c2 = Card.from_dict(card)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	mid.add_child(top)
	var cv = CardView.new()
	cv.setup(data, c2)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(cv)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(right)
	right.add_child(Art.label("符文槽（点一个选中）", 16, Art.DIM))
	var slots: int = int(card.slots)
	var slot_row := HFlowContainer.new()
	slot_row.add_theme_constant_override("h_separation", 4)
	right.add_child(slot_row)
	for k in slots:
		var b := Button.new()
		b.custom_minimum_size = Vector2(60, 60)
		b.flat = true
		if k < card.runes.size():
			var chip := Art.rune_chip(data, card.runes[k], 54)
			chip.position = Vector2(3, 3)
			b.add_child(chip)
			b.tooltip_text = _rune_desc(card.runes[k])
			if k == ws_slot:
				var ring := Art.icon("icons/target", 60)
				b.add_child(ring)
			var kk: int = k
			b.pressed.connect(func():
				ws_slot = -1 if ws_slot == kk else kk
				_show_workshop())
		else:
			var sk := Art.icon("ui/socket", 54)
			sk.position = Vector2(3, 3)
			b.add_child(sk)
			b.disabled = true
			b.tooltip_text = "空槽"
		slot_row.add_child(b)
	var ops := HBoxContainer.new()
	ops.add_theme_constant_override("separation", 6)
	right.add_child(ops)
	for spec in [["◀ 前移", -1], ["后移 ▶", 1]]:
		var b := Button.new()
		b.text = spec[0]
		b.add_theme_font_size_override("font_size", 15)
		b.disabled = ws_slot < 0
		var delta: int = spec[1]
		b.pressed.connect(func():
			if run.move_rune(ws_card, ws_slot, delta):
				ws_slot += delta
			_show_workshop())
		ops.add_child(b)
	var un := Button.new()
	var can_un: bool = run.can_unsocket()
	un.text = "拆下放回背包" if can_un else "拆下（休息/宝箱/商店才能）"
	un.add_theme_font_size_override("font_size", 15)
	un.disabled = ws_slot < 0 or not can_un
	un.pressed.connect(func():
		run.unsocket(ws_card, ws_slot)
		ws_slot = -1
		_show_workshop())
	right.add_child(un)
	var tip := Art.label("点背包里的符文镶进去：选中了格子就插在它前面，否则放到最后。精英战和篝火可以给法典卡加槽。", 14, Art.DIM)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size.x = 270
	right.add_child(tip)

	var no_room: bool = run.free_slots(ws_card) <= 0
	mid.add_child(Art.label("背包（%d）%s" % [run.rune_bag.size(), "　这张法典卡没有空槽了" if no_room else ""], 17, Art.GOLD, Art.font_bold()))
	var bag_scroll := ScrollContainer.new()
	bag_scroll.custom_minimum_size = Vector2(470, 150)
	bag_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid.add_child(bag_scroll)
	var bag := GridContainer.new()
	bag.columns = 7
	bag.add_theme_constant_override("h_separation", 4)
	bag.add_theme_constant_override("v_separation", 4)
	bag_scroll.add_child(bag)
	if run.rune_bag.is_empty():
		bag.add_child(Art.label("（空）打赢战斗会得到符文", 15, Art.DIM))
	for i in run.rune_bag.size():
		var r: Dictionary = run.rune_bag[i]
		var b := Button.new()
		b.flat = true
		b.custom_minimum_size = Vector2(62, 62)
		var chip := Art.rune_chip(data, r, 56)
		chip.position = Vector2(3, 3)
		b.add_child(chip)
		b.tooltip_text = _rune_desc(r)
		b.disabled = no_room
		if no_room:
			b.modulate = Color(0.6, 0.6, 0.65)
		var bi: int = i
		b.pressed.connect(func():
			run.socket(ws_card, bi, ws_slot)
			ws_slot = -1
			_show_workshop())
		bag.add_child(b)

	# 右：实时预览
	var pv := PanelContainer.new()
	pv.add_theme_stylebox_override("panel", Art.box("ui/tooltip", 14, Vector4(14, 12, 14, 12)))
	pv.custom_minimum_size = Vector2(300, 0)
	row.add_child(pv)
	var preview := RichTextLabel.new()
	preview.bbcode_enabled = true
	preview.add_theme_font_size_override("normal_font_size", 15)
	var desc := RP.preview_text(data, c2)
	if ws_slot >= 0:
		desc += "\n\n选中：" + _rune_desc(card.runes[ws_slot])
	var dl := desc.split("\n")
	dl[0] = "[b][color=#ffcf5a]%s[/color][/b]" % dl[0]
	preview.text = "\n".join(dl)
	pv.add_child(preview)

	var done := Button.new()
	done.text = "完成"
	done.custom_minimum_size = Vector2(160, 0)
	done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	done.pressed.connect(_hide_overlay)
	overlay_box.add_child(done)


func _show_rest() -> void:
	_clear_overlay("篝火")
	overlay_box.add_child(_dim_hint("三选一（之后还可以打开编程台拆符文）"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	overlay_box.add_child(row)

	# 1. 回血
	var heal_box := _rest_column(row, "rest_heal", "休息")
	var amount: int = min(run.max_hp - run.hp, int(run.max_hp * int(data.run.rest.heal_percent) / 100.0))
	var heal := Button.new()
	heal.text = "回复 %d 生命" % amount
	heal.add_theme_font_size_override("font_size", 20)
	heal.pressed.connect(func():
		run.rest_heal()
		_hide_overlay())
	heal_box.add_child(heal)
	heal_box.add_child(_dim_hint("最大生命的 %d%%" % int(data.run.rest.heal_percent)))

	# 2. 强化
	var up_box := _rest_column(row, "rest_upgrade", "强化")
	up_box.add_child(_dim_hint("法典卡 +1 槽，或一张卡的每个符文 +1 级"))
	var up_list := _rest_list(up_box)
	for i in run.codex.size():
		var cd: Dictionary = run.codex[i]
		var eb := Art.row_button(Vector2(0, 40))
		eb.text = "★ %s：%d 槽 → %d 槽" % [cd.name, int(cd.slots), int(cd.slots) + 1]
		eb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		eb.add_theme_font_size_override("font_size", 15)
		eb.disabled = not run.can_expand(i)
		if eb.disabled:
			eb.text = "★ %s：槽位已满（%d）" % [cd.name, int(cd.slots)]
		var ci: int = i
		eb.pressed.connect(func():
			run.expand_codex(ci)
			_hide_overlay())
		up_list.add_child(eb)
	for i in run.upgrade_candidates():
		var c = Card.from_dict(run.deck[i])
		var b := _rest_card_button(c)
		var idx: int = i
		b.pressed.connect(func():
			run.upgrade_card(idx)
			_hide_overlay())
		up_list.add_child(b)

	# 3. 烧卡
	if bool(data.run.rest.get("remove_card", false)):
		var rm_box := _rest_column(row, "rest_burn", "烧掉一张卡")
		rm_box.add_child(_dim_hint("卡上的符文退回背包" if run.can_remove_card() else "牌组只剩 %d 张，不能再烧" % run.deck.size()))
		var rm_list := _rest_list(rm_box)
		for i in run.deck.size():
			var c = Card.from_dict(run.deck[i])
			var b := _rest_card_button(c)
			b.tooltip_text = "%s框 · %d 槽" % [data.frames[c.frame_id].name, c.slot_count(data)]
			b.disabled = not run.can_remove_card()
			var idx: int = i
			b.pressed.connect(func():
				run.remove_card(idx)
				_hide_overlay())
			rm_list.add_child(b)


func _rest_column(row: HBoxContainer, icon_name: String, title: String) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Art.box("ui/panel_dark", 24, Vector4(16, 14, 16, 14)))
	p.custom_minimum_size = Vector2(340, 480)
	row.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var ic := CenterContainer.new()
	ic.add_child(Art.icon("icons/" + icon_name, 96))
	v.add_child(ic)
	v.add_child(Art.title(title, 28, Art.TEXT))
	return v


func _rest_list(parent: VBoxContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	return list


func _rest_card_button(c) -> Button:
	var b := Art.row_button(Vector2(0, 40))
	b.text = "%s　%s" % [c.display_name(data), RP.program_text(data, c)]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.add_theme_font_size_override("font_size", 15)
	return b


func _show_end(title: String, text: String, win: bool) -> void:
	_clear_overlay(title)
	var head: Label = overlay_box.get_child(0)
	head.add_theme_font_size_override("font_size", 56)
	head.add_theme_color_override("font_color", Art.GOLD if win else Color("c8b8d8"))
	var ic := CenterContainer.new()
	ic.add_child(Art.icon("chars/player" if win else "icons/intent_curse", 160))
	overlay_box.add_child(ic)
	var l := Art.label(text, 20)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_box.add_child(l)
	var again := Button.new()
	again.text = "再开一局"
	again.custom_minimum_size = Vector2(200, 0)
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	again.pressed.connect(_new_run)
	overlay_box.add_child(again)


## 每次界面刷新都把这一局写进 playlogs/（编辑器里运行时就在项目文件夹里；导出的游戏写到 user://）
func _save_record() -> void:
	if run == null or run.started_at == "":
		return
	var dir := "res://playlogs"
	if not OS.has_feature("editor"):
		dir = "user://playlogs"
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open("%s/run_%s.json" % [dir, run.started_at], FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(run.to_record(), "  ", false))


# ---------------------------------------------------------------- 新手教程（文字在 data/tutorial.json）

const SETTINGS_PATH := "user://settings.cfg"


func _tutorial_seen() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(SETTINGS_PATH) == OK and bool(cfg.get_value("tutorial", "seen", false))


func _mark_tutorial_seen() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("tutorial", "seen", true)
	cfg.save(SETTINGS_PATH)


func _show_tutorial(page: int) -> void:
	var pages: Array = data.tutorial.pages
	var p: Dictionary = pages[page]
	_clear_overlay(p.title)
	overlay_box.add_child(_dim_hint("%d / %d" % [page + 1, pages.size()]))
	var body := Art.label(p.body, 20)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(760, 0)
	overlay_box.add_child(body)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	overlay_box.add_child(row)
	if page > 0:
		var prev := Button.new()
		prev.text = "上一页"
		prev.pressed.connect(func(): _show_tutorial(page - 1))
		row.add_child(prev)
	var next := Button.new()
	next.text = "下一页" if page < pages.size() - 1 else "开始游戏"
	next.custom_minimum_size = Vector2(160, 0)
	next.pressed.connect(func():
		if page < pages.size() - 1:
			_show_tutorial(page + 1)
		else:
			_mark_tutorial_seen()
			_hide_overlay())
	row.add_child(next)
	if page < pages.size() - 1:
		var skip := Button.new()
		skip.text = "跳过教程"
		skip.pressed.connect(func():
			_mark_tutorial_seen()
			_hide_overlay())
		row.add_child(skip)


# ---------------------------------------------------------------- 转场

## 先变黑 → 在黑屏时换界面 → 再变亮。整个过程不到半秒，期间不接受重复点击。
func _fade(mid: Callable) -> void:
	if _fading:
		return
	_fading = true
	fader.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw: Tween = fader.create_tween()
	tw.tween_property(fader, "color:a", 1.0, 0.18)
	tw.tween_callback(mid)
	tw.tween_interval(0.05)
	tw.tween_property(fader, "color:a", 0.0, 0.25)
	tw.tween_callback(func():
		fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fading = false)


# ---------------------------------------------------------------- 标题画面

## 打开游戏先看到的画面：大标题 + 主角 + 三个按钮。第一印象决定试玩的人愿不愿意往下点。
func _show_title() -> void:
	title_layer = Control.new()
	title_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_layer.z_index = 900
	add_child(title_layer)
	var bg := TextureRect.new()
	bg.texture = Art.tex("bg/battle.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_layer.add_child(bg)
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.02, 0.07, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_layer.add_child(shade)

	# 往上飘的符文光点：画面不是死的
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 26:
		var dot := ColorRect.new()
		var sz := rng.randf_range(4, 9)
		dot.size = Vector2(sz, sz)
		dot.rotation = PI / 4
		dot.color = [Art.CYAN, Art.GOLD, Art.PURPLE][i % 3]
		dot.color.a = rng.randf_range(0.35, 0.8)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var x := rng.randf_range(0, 1280)
		var y0 := rng.randf_range(300, 760)
		dot.position = Vector2(x, y0)
		title_layer.add_child(dot)
		var dur := rng.randf_range(5.0, 9.0)
		var tw: Tween = dot.create_tween().set_loops()
		tw.tween_property(dot, "position:y", y0 - 420, dur)
		tw.parallel().tween_property(dot, "modulate:a", 0.0, dur).set_ease(Tween.EASE_IN)
		tw.tween_property(dot, "position:y", y0, 0.0)
		tw.parallel().tween_property(dot, "modulate:a", 1.0, 0.0)

	var hero := TextureRect.new()
	hero.texture = Art.tex("chars/player")
	hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero.size = Vector2(420, 420)
	hero.position = Vector2(90, 250)
	hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_layer.add_child(hero)
	var breathe: Tween = hero.create_tween().set_loops()
	breathe.tween_property(hero, "position:y", 242.0, 1.4).set_trans(Tween.TRANS_SINE)
	breathe.tween_property(hero, "position:y", 250.0, 1.4).set_trans(Tween.TRANS_SINE)

	var foe := TextureRect.new()
	foe.texture = Art.tex("chars/devourer")
	foe.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	foe.size = Vector2(380, 380)
	foe.position = Vector2(860, 300)
	foe.flip_h = true
	foe.modulate = Color(0.45, 0.38, 0.55, 0.85)
	foe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_layer.add_child(foe)

	var logo := Art.title("符文栈", 120, Art.GOLD)
	logo.add_theme_constant_override("outline_size", 22)
	logo.position = Vector2(0, 70)
	logo.size = Vector2(1280, 150)
	title_layer.add_child(logo)
	var en := Art.label("RUNE  STACK", 30, Art.GOLD, Art.font_num(), 8)
	en.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	en.position = Vector2(0, 214)
	en.size = Vector2(1280, 40)
	title_layer.add_child(en)
	var sub := Art.label("把符文刻进卡里，每一张卡都是一段小程序", 22, Art.TEXT, Art.font_bold(), 6)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.position = Vector2(0, 262)
	sub.size = Vector2(1280, 34)
	title_layer.add_child(sub)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	col.position = Vector2(540, 330)
	col.size = Vector2(200, 0)
	title_layer.add_child(col)
	var start := Button.new()
	start.text = "开始游戏"
	start.custom_minimum_size = Vector2(200, 60)
	start.add_theme_font_override("font", Art.font_title())
	start.add_theme_font_size_override("font_size", 30)
	start.pressed.connect(_title_start)
	col.add_child(start)
	var tut := Button.new()
	tut.text = "教程"
	tut.custom_minimum_size = Vector2(200, 50)
	tut.pressed.connect(func():
		_fade(func():
			_close_title()
			_show_tutorial(0)))
	col.add_child(tut)
	if not OS.has_feature("web"):
		var quit := Button.new()
		quit.text = "退出"
		quit.custom_minimum_size = Vector2(200, 50)
		quit.pressed.connect(func(): get_tree().quit())
		col.add_child(quit)
	var hint := Art.label("空格 / 回车 开始", 15, Art.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(0, 560)
	hint.size = Vector2(1280, 24)
	title_layer.add_child(hint)
	var ver := Art.label("v%s 试玩版" % ProjectSettings.get_setting("application/config/version", "0.4"), 14, Art.DIM)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.position = Vector2(1000, 690)
	ver.size = Vector2(264, 22)
	title_layer.add_child(ver)

	# 标题落下来
	logo.modulate.a = 0.0
	logo.position.y = 40
	var tw2: Tween = logo.create_tween().set_parallel()
	tw2.tween_property(logo, "modulate:a", 1.0, 0.5)
	tw2.tween_property(logo, "position:y", 70.0, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _title_start() -> void:
	_fade(func():
		_close_title()
		if not _tutorial_seen():
			_show_tutorial(0))


func _close_title() -> void:
	if title_layer != null and is_instance_valid(title_layer):
		title_layer.queue_free()
	title_layer = null


func _unhandled_input(event: InputEvent) -> void:
	if title_layer != null and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		_title_start()
		get_viewport().set_input_as_handled()



# ---------------------------------------------------------------- 商店（规则在 data/run.json 的 shop）

func _show_shop() -> void:
	_clear_overlay("商店")
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 8)
	head.add_child(Art.icon("icons/gold", 34))
	head.add_child(Art.label("%d 金币" % run.gold, 22, Art.GOLD, Art.font_num(), 6))
	overlay_box.add_child(head)
	overlay_box.add_child(_dim_hint("每件只能买一次。符文镶到法典卡上，卡买了直接进牌组，遗物买了一直生效。"))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	overlay_box.add_child(row)
	for i in run.shop.size():
		var item: Dictionary = run.shop[i]
		var b := Art.choice_button(Vector2(148, 250))
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 10
		v.offset_right = -10
		v.offset_top = 12
		v.offset_bottom = -10
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 4)
		b.add_child(v)
		var ic := CenterContainer.new()
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(ic)
		var desc := ""
		if item.type == "rune":
			ic.add_child(Art.rune_chip(data, item.rune, 64))
			desc = _rune_desc(item.rune)
		elif item.type == "relic":
			var ri := Art.relic_icon(data, item.relic, 64)
			ri.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ic.add_child(ri)
			var rd: Dictionary = data.relic_def(item.relic)
			b.tooltip_text = Art.relic_tip(data, item.relic)
			desc = "%s　%s\n%s" % [rd.name, RARITY_NAME.get(rd.rarity, ""), rd.text]
		else:
			var holder := Control.new()
			holder.custom_minimum_size = Vector2(CardView.W * 0.6, CardView.H * 0.6)
			holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var cc = Card.from_dict(item.card)
			var cv = CardView.new()
			cv.setup(data, cc)
			cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cv.pivot_offset = Vector2.ZERO
			cv.scale = Vector2(0.6, 0.6)
			holder.add_child(cv)
			ic.add_child(holder)
			b.tooltip_text = RP.preview_text(data, cc)
			desc = "%s　%s" % [item.card.name, RARITY_NAME.get(item.card.get("rarity", ""), "")]
		var lines := desc.split("\n", true, 1)
		var name_l := Art.label(lines[0], 15, Art.GOLD, Art.font_bold(), 3)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_l.custom_minimum_size.x = 128
		v.add_child(name_l)
		if lines.size() > 1:
			var body := Art.label(lines[1], 13)
			body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.custom_minimum_size.x = 128
			body.size_flags_vertical = Control.SIZE_EXPAND_FILL
			v.add_child(body)
		var price := HBoxContainer.new()
		price.alignment = BoxContainer.ALIGNMENT_CENTER
		price.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price.add_child(Art.icon("icons/gold", 24))
		var afford: bool = run.gold >= int(item.price)
		price.add_child(Art.label("已售" if item.sold else str(item.price), 18, Art.GOLD if afford else Color("c06a5a"), Art.font_num(), 4))
		v.add_child(price)
		b.disabled = item.sold or not afford
		if item.sold:
			b.modulate = Color(1, 1, 1, 0.4)
		var idx: int = i
		b.pressed.connect(func():
			run.buy(idx)
			_refresh()
			_show_shop())
		row.add_child(b)

	# 烧牌服务
	var rm_row := HBoxContainer.new()
	rm_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rm_row.add_theme_constant_override("separation", 12)
	overlay_box.add_child(rm_row)
	var rm := Button.new()
	var can_rm: bool = run.gold >= run.remove_price() and run.deck.size() > int(data.run.rest.get("min_deck", 5))
	rm.text = "烧掉一张卡（%d 金币，符文退回背包）" % run.remove_price()
	rm.icon = Art.tex("icons/rest_burn")
	rm.add_theme_constant_override("icon_max_width", 28)
	rm.disabled = not can_rm
	rm.pressed.connect(_show_shop_remove)
	rm_row.add_child(rm)
	var ws := Button.new()
	ws.text = "打开编程台"
	ws.icon = Art.tex("icons/workshop")
	ws.add_theme_constant_override("icon_max_width", 28)
	ws.pressed.connect(func():
		ws_slot = -1
		_show_workshop())
	rm_row.add_child(ws)
	var done := Button.new()
	done.text = "离开商店"
	done.custom_minimum_size = Vector2(160, 0)
	done.pressed.connect(_hide_overlay)
	rm_row.add_child(done)


func _show_shop_remove() -> void:
	_clear_overlay("烧掉哪张卡？")
	overlay_box.add_child(_dim_hint("花 %d 金币，卡上的符文全部退回背包。" % run.remove_price()))
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(520, 420)
	overlay_box.add_child(box)
	var list := _rest_list(box)
	for i in run.deck.size():
		var c = Card.from_dict(run.deck[i])
		var b := _rest_card_button(c)
		var idx: int = i
		b.pressed.connect(func():
			run.buy_remove(idx)
			_refresh()
			_show_shop())
		list.add_child(b)
	var back := Button.new()
	back.text = "返回商店"
	back.custom_minimum_size = Vector2(160, 0)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_show_shop)
	overlay_box.add_child(back)


# ---------------------------------------------------------------- 随机事件（文字和效果在 data/events.json）

func _show_event() -> void:
	var ev: Dictionary = run.current_event()
	_clear_overlay(ev.name)
	var ic := CenterContainer.new()
	ic.add_child(Art.icon("icons/" + ICON.event, 96))
	overlay_box.add_child(ic)
	var body := Art.label(ev.text, 19)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(620, 0)
	overlay_box.add_child(body)
	for i in ev.options.size():
		var opt: Dictionary = ev.options[i]
		var b := Art.row_button(Vector2(620, 48))
		b.text = opt.label
		b.add_theme_font_size_override("font_size", 19)
		b.disabled = not run.can_choose(i)
		if b.disabled:
			b.tooltip_text = "金币或生命不够"
		var idx: int = i
		b.pressed.connect(func(): _on_event_choice(idx))
		overlay_box.add_child(b)


func _on_event_choice(i: int) -> void:
	var res: Dictionary = run.choose_event(i)
	_refresh()
	if res.fight:
		overlay.visible = false
		_start_battle(run.current)
		return
	_clear_overlay(run.current_event().name)
	var body := Art.label(res.text if res.text != "" else "什么也没发生。", 19)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(620, 0)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_box.add_child(body)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	overlay_box.add_child(row)
	if run.can_unsocket() and run.event_unsocket:
		var ws := Button.new()
		ws.text = "打开编程台"
		ws.pressed.connect(func():
			ws_slot = -1
			_show_workshop())
		row.add_child(ws)
	var ok := Button.new()
	ok.text = "继续"
	ok.custom_minimum_size = Vector2(160, 0)
	ok.pressed.connect(_hide_overlay)
	row.add_child(ok)
