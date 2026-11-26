## 一局游戏的界面：大地图 → 战斗 → 奖励 → 地图……直到打败 Boss 或倒下。
## 规则都在 scripts/core/run_state.gd，这里只负责显示和把点击转成调用。
## 地图横向从左往右走：每一列是一层，只能走到下一列相连的节点。
extends Control

const GameData = preload("res://scripts/core/game_data.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const Card = preload("res://scripts/core/card.gd")
const RP = preload("res://scripts/core/rune_program.gd")
const MapCanvas = preload("res://scripts/ui/map_canvas.gd")
const BattleScene = preload("res://scenes/battle.tscn")

const ICON := { "combat": "战", "elite": "精", "rest": "休", "treasure": "宝", "boss": "王" }
const COLOR := {
	"combat": Color(0.55, 0.6, 0.7), "elite": Color(0.95, 0.5, 0.35), "rest": Color(0.45, 0.8, 0.55),
	"treasure": Color(0.95, 0.8, 0.35), "boss": Color(0.85, 0.35, 0.6),
}
const MAP_W := 860.0
const MAP_H := 520.0

var data
var run
var map_root: Control
var canvas
var info_label: Label
var deck_label: RichTextLabel
var overlay: PanelContainer
var overlay_box: VBoxContainer
var battle_ui = null
var workshop_button: Button
var ws_card := 0      # 编程台里选中的卡
var ws_slot := -1     # 选中的格子（-1 = 没选）


func _ready() -> void:
	data = GameData.load_all()
	var font = load("res://fonts/NotoSansSC.ttf")
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = 18
	theme = t
	_build_ui()
	_new_run()
	if not _tutorial_seen():
		_show_tutorial(0)


func _new_run() -> void:
	run = RunState.new()
	run.start(data)
	_hide_overlay()
	_refresh()


# ---------------------------------------------------------------- 搭界面

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.10, 0.13)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 20)
	root.add_child(top)
	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 20)
	info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(info_label)
	workshop_button = Button.new()
	workshop_button.pressed.connect(func():
		ws_slot = -1
		_show_workshop())
	top.add_child(workshop_button)
	var help := Button.new()
	help.text = "教程"
	help.pressed.connect(func(): _show_tutorial(0))
	top.add_child(help)
	var legend := Label.new()
	legend.text = "从左往右走，每次选下一列里相连的一个节点。　战 = 普通战斗　精 = 精英　休 = 休息　宝 = 宝箱　王 = Boss"
	legend.modulate = Color(1, 1, 1, 0.6)
	root.add_child(legend)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(row)

	map_root = Control.new()
	map_root.custom_minimum_size = Vector2(MAP_W, MAP_H)
	row.add_child(map_root)
	canvas = MapCanvas.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_root.add_child(canvas)

	deck_label = RichTextLabel.new()
	deck_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deck_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	deck_label.bbcode_enabled = true
	deck_label.add_theme_font_size_override("normal_font_size", 17)
	deck_label.add_theme_font_size_override("bold_font_size", 19)
	row.add_child(deck_label)

	overlay = PanelContainer.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.06, 0.09, 0.98)
	overlay.add_theme_stylebox_override("panel", style)
	add_child(overlay)
	var center := CenterContainer.new()
	overlay.add_child(center)
	overlay_box = VBoxContainer.new()
	overlay_box.add_theme_constant_override("separation", 14)
	center.add_child(overlay_box)
	overlay.visible = false


# ---------------------------------------------------------------- 地图

func _node_pos(n: Dictionary) -> Vector2:
	var floors: int = run.map.floors
	var x: float = 30.0 + n.floor * (MAP_W - 60.0) / floors
	var y: float = MAP_H / 2.0 if n.id == "boss" else 40.0 + n.x * (MAP_H - 80.0) / 4.0
	return Vector2(x, y)


func _refresh() -> void:
	_save_record()
	info_label.text = "生命 %d/%d　　牌组 %d 张　　已赢 %d 场　　%s" % [
		run.hp, run.max_hp, run.deck.size(), run.battles_won,
		"还没出发" if run.current == "" else "第 %d 层" % (int(run.node(run.current).floor) + 1)]

	for c in map_root.get_children():
		if c != canvas:
			c.queue_free()
	var lines: Array = []
	var choices: Array = run.choices()
	for id in run.map.nodes:
		var n: Dictionary = run.map.nodes[id]
		var p := _node_pos(n)
		for nid in n.next:
			var walked: bool = run.visited.has(id) and run.visited.has(nid)
			lines.append({ "a": p, "b": _node_pos(run.map.nodes[nid]), "walked": walked })
		var b := Button.new()
		var bsize := 56.0 if id == "boss" else 40.0
		b.text = ICON[n.type]
		b.size = Vector2(bsize, bsize)
		b.position = p - b.size / 2.0
		b.tooltip_text = RunState.TYPE_NAME[n.type]
		var col: Color = COLOR[n.type]
		var state := "locked"
		if run.visited.has(id):
			state = "visited"
			b.text = "✓"
			b.disabled = true
		elif choices.has(id):
			state = "open"
			b.pressed.connect(_on_node.bind(id))
		else:
			b.disabled = true
		_style_node(b, col, state)
		map_root.add_child(b)
	canvas.lines = lines
	canvas.queue_redraw()

	workshop_button.text = "编程台（背包 %d 个符文%s）" % [run.rune_bag.size(), "，这里可以拆" if run.can_unsocket() else ""]
	workshop_button.disabled = run.result != ""
	var deck_lines: Array = ["[b]牌组[/b]"]
	for d in run.deck:
		var c = Card.from_dict(d)
		deck_lines.append("%s（%s框 %d 费）　%s" % [c.display_name(data), data.frames[c.frame_id].name, int(data.frames[c.frame_id].cost), RP.program_text(data, c)])
	deck_label.text = "\n".join(deck_lines)


## 节点画成圆形色块：可走的亮、走过的打勾、走不到的暗
func _style_node(b: Button, col: Color, state: String) -> void:
	var bg := col
	match state:
		"open": bg = col
		"visited": bg = col.darkened(0.45)
		"locked": bg = col.darkened(0.65)
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg.lightened(0.15) if st == "hover" else bg
		sb.set_corner_radius_all(40)
		if state == "open":
			sb.border_color = Color.WHITE
			sb.set_border_width_all(2)
		b.add_theme_stylebox_override(st, sb)
	var fc := Color(0.08, 0.08, 0.1) if state == "open" else Color(1, 1, 1, 0.55)
	b.add_theme_color_override("font_color", fc)
	b.add_theme_color_override("font_disabled_color", fc)
	b.add_theme_color_override("font_hover_color", fc)


func _on_node(id: String) -> void:
	var type: String = run.enter(id)
	_refresh()
	match type:
		"combat", "elite", "boss":
			_start_battle(id)
		"treasure":
			_show_reward("宝箱：选一个空卡框，另送一个符文")
		"rest":
			_show_rest()


# ---------------------------------------------------------------- 战斗

func _start_battle(id: String) -> void:
	battle_ui = BattleScene.instantiate()
	battle_ui.data = data
	battle_ui.run_mode = true
	add_child(battle_ui)
	battle_ui.start_run_battle(run.encounter_for(id), run.deck, run.hp)
	battle_ui.finished.connect(_on_battle_finished)


func _on_battle_finished(result: String, hp: int) -> void:
	var stats := { "turns": battle_ui.battle.turn, "backlash": battle_ui.battle.backlash_count }
	battle_ui.queue_free()
	battle_ui = null
	run.after_battle(result, hp, stats)
	_refresh()
	if run.result == "lose":
		_show_end("倒下了……\n走到第 %d 层，赢了 %d 场" % [int(run.node(run.current).floor) + 1, run.battles_won])
	elif run.result == "win":
		_show_end("通关！\n剩余生命 %d，牌组 %d 张" % [run.hp, run.deck.size()])
	else:
		var elite: bool = run.node(run.current).type == "elite"
		_show_reward("精英战胜利：选一个高级符文或一个空卡框" if elite else "战斗胜利：选一个符文放进背包")


# ---------------------------------------------------------------- 弹层：奖励 / 休息 / 结束

func _clear_overlay(title: String) -> void:
	for c in overlay_box.get_children():
		c.queue_free()
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", 24)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_box.add_child(l)
	overlay.visible = true


func _hide_overlay() -> void:
	overlay.visible = false
	_refresh()


func _show_reward(title: String) -> void:
	_clear_overlay(title)
	var gift = run.bonus_rune()
	if gift != null:
		run.rune_bag.append(gift)
		var g := Label.new()
		g.text = "另外获得：" + _rune_desc(gift)
		g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		overlay_box.add_child(g)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	overlay_box.add_child(row)
	for opt in run.reward_options():
		var b := Button.new()
		b.custom_minimum_size = Vector2(260, 160)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.text = ("符文\n" + _rune_desc(opt.rune)) if opt.type == "rune" else ("空卡框\n" + _frame_desc(opt.frame))
		b.pressed.connect(func():
			run.take(opt)
			_hide_overlay())
		row.add_child(b)
	var hint := Label.new()
	hint.text = "拿到的符文进背包，随时点右上角「编程台」镶到卡上。"
	hint.modulate = Color(1, 1, 1, 0.6)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_box.add_child(hint)
	var skip := Button.new()
	skip.text = "跳过"
	skip.pressed.connect(_hide_overlay)
	overlay_box.add_child(skip)


func _rune_desc(r: Dictionary) -> String:
	var d: Dictionary = data.runes[r.id]
	var cat := { "trigger": "触发", "flow": "流向", "modifier": "修饰", "effect": "效果" }
	var text: String = String(d.get("text", "")).replace("X", str(data.rune_value(r)))
	return "%s（%s）　负荷 %d\n%s" % [data.rune_label(r), cat[d.cat], data.rune_load(r), text]


func _frame_desc(fid: String) -> String:
	var f: Dictionary = data.frames[fid]
	return "%s框　%d 费 · %d 槽\n%s" % [f.name, int(f.cost), int(f.slots), f.trait_text if f.trait_text != "" else "无特性"]


# ---------------------------------------------------------------- 编程台

func _show_workshop() -> void:
	_clear_overlay("编程台：把背包里的符文镶进卡里，调整顺序")
	ws_card = clampi(ws_card, 0, run.deck.size() - 1)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	overlay_box.add_child(row)

	# 左：牌组
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(330, 470)
	row.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for i in run.deck.size():
		var c = Card.from_dict(run.deck[i])
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s%s　%d/%d 槽\n%s" % ["▶ " if i == ws_card else "", c.display_name(data), c.runes.size(), int(data.frames[c.frame_id].slots), RP.program_text(data, c)]
		var idx: int = i
		b.pressed.connect(func():
			ws_card = idx
			ws_slot = -1
			_show_workshop())
		list.add_child(b)

	# 中：选中卡的格子 + 背包
	var mid := VBoxContainer.new()
	mid.custom_minimum_size = Vector2(430, 0)
	mid.add_theme_constant_override("separation", 10)
	row.add_child(mid)
	var card: Dictionary = run.deck[ws_card]
	var slots: int = int(data.frames[card.frame].slots)
	var slot_row := HBoxContainer.new()
	mid.add_child(slot_row)
	for k in slots:
		var b := Button.new()
		b.custom_minimum_size = Vector2(66, 54)
		if k < card.runes.size():
			b.text = data.rune_label(card.runes[k])
			b.tooltip_text = _rune_desc(card.runes[k])
			if k == ws_slot:
				b.modulate = Color(1.0, 0.85, 0.5)
			var kk: int = k
			b.pressed.connect(func():
				ws_slot = -1 if ws_slot == kk else kk
				_show_workshop())
		else:
			b.text = "空"
			b.disabled = true
		slot_row.add_child(b)
	var ops := HBoxContainer.new()
	mid.add_child(ops)
	for spec in [["◀ 前移", -1], ["后移 ▶", 1]]:
		var b := Button.new()
		b.text = spec[0]
		b.disabled = ws_slot < 0
		var delta: int = spec[1]
		b.pressed.connect(func():
			if run.move_rune(ws_card, ws_slot, delta):
				ws_slot += delta
			_show_workshop())
		ops.add_child(b)
	var un := Button.new()
	var can_un: bool = run.can_unsocket()
	un.text = "拆下放回背包" if can_un else "拆下（休息/宝箱才能）"
	un.disabled = ws_slot < 0 or not can_un
	un.pressed.connect(func():
		run.unsocket(ws_card, ws_slot)
		ws_slot = -1
		_show_workshop())
	ops.add_child(un)
	var tip := Label.new()
	tip.text = "点背包里的符文镶进去：选中了格子就插在它前面，否则放到最后。镶进去的符文只有在休息或宝箱节点才能拆下来。"
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.modulate = Color(1, 1, 1, 0.6)
	mid.add_child(tip)
	var bag_label := Label.new()
	bag_label.text = "背包（%d）%s" % [run.rune_bag.size(), "　这张卡没有空槽了" if run.free_slots(ws_card) <= 0 else ""]
	mid.add_child(bag_label)
	var bag := GridContainer.new()
	bag.columns = 3
	mid.add_child(bag)
	for i in run.rune_bag.size():
		var r: Dictionary = run.rune_bag[i]
		var b := Button.new()
		b.text = data.rune_label(r)
		b.tooltip_text = _rune_desc(r)
		b.custom_minimum_size = Vector2(130, 34)
		b.disabled = run.free_slots(ws_card) <= 0
		var bi: int = i
		b.pressed.connect(func():
			run.socket(ws_card, bi, ws_slot)
			ws_slot = -1
			_show_workshop())
		bag.add_child(b)

	# 右：实时预览
	var preview := Label.new()
	preview.custom_minimum_size = Vector2(330, 0)
	preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var c2 = Card.from_dict(card)
	var desc := RP.preview_text(data, c2)
	if ws_slot >= 0:
		desc += "\n\n选中：" + _rune_desc(card.runes[ws_slot])
	preview.text = desc
	row.add_child(preview)

	var done := Button.new()
	done.text = "完成"
	done.pressed.connect(_hide_overlay)
	overlay_box.add_child(done)


func _show_rest() -> void:
	_clear_overlay("休息：三选一（之后还可以打开编程台拆符文）")
	var heal := Button.new()
	heal.text = "休息：回复 %d 生命（最大生命的 %d%%）" % [min(run.max_hp - run.hp, int(run.max_hp * int(data.run.rest.heal_percent) / 100.0)), int(data.run.rest.heal_percent)]
	heal.pressed.connect(func():
		run.rest_heal()
		_hide_overlay())
	overlay_box.add_child(heal)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	overlay_box.add_child(row)

	var up_box := VBoxContainer.new()
	up_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(up_box)
	var hint := Label.new()
	hint.text = "强化一张卡（它的每个符文 +1 级）："
	up_box.add_child(hint)
	for i in run.upgrade_candidates():
		var c = Card.from_dict(run.deck[i])
		var b := Button.new()
		b.text = "强化 %s　%s" % [c.display_name(data), RP.program_text(data, c)]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var idx: int = i
		b.pressed.connect(func():
			run.upgrade_card(idx)
			_hide_overlay())
		up_box.add_child(b)

	if bool(data.run.rest.get("remove_card", false)):
		var rm_box := VBoxContainer.new()
		rm_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(rm_box)
		var h2 := Label.new()
		h2.text = "烧掉一张卡（卡上的符文退回背包）：" if run.can_remove_card() else "牌组只剩 %d 张，不能再烧" % run.deck.size()
		rm_box.add_child(h2)
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(0, 380)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		rm_box.add_child(scroll)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		for i in run.deck.size():
			var c = Card.from_dict(run.deck[i])
			var b := Button.new()
			var prog := RP.program_text(data, c)
			b.text = "烧掉 %s　%s" % [c.display_name(data), prog]
			b.tooltip_text = "%s框 · %d 槽" % [data.frames[c.frame_id].name, int(data.frames[c.frame_id].slots)]
			b.clip_text = true
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.disabled = not run.can_remove_card()
			var idx: int = i
			b.pressed.connect(func():
				run.remove_card(idx)
				_hide_overlay())
			list.add_child(b)


func _show_end(text: String) -> void:
	_clear_overlay(text)
	var again := Button.new()
	again.text = "再开一局"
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
	_clear_overlay("%s（%d/%d）" % [p.title, page + 1, pages.size()])
	var body := Label.new()
	body.text = p.body
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(760, 0)
	body.add_theme_font_size_override("font_size", 20)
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
