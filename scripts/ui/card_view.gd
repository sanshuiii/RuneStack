## 一张卡的样子：卡框 + 费用宝珠 + 名字 + 插画 + 类型 + 符文程序。
## 只负责「画」，点了以后做什么由使用它的界面决定（信号 clicked / hovered）。
## 卡面布局是 180×252，原始贴图是它的两倍，放大到 1.4 倍看也清楚。
extends Control

const Art = preload("res://scripts/ui/art.gd")
const RP = preload("res://scripts/core/rune_program.gd")

const W := 180.0
const H := 252.0

signal clicked
signal hovered(on: bool)

var playable := true
var dim_label: Label
var glow: Panel
var used_mark: Control   # 法典卡：本回合已用 / 还没充能
var used_text: Label


func setup(data, card, show_cost := true) -> void:
	custom_minimum_size = Vector2(W, H)
	size = Vector2(W, H)
	pivot_offset = Vector2(W / 2, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var frame: Dictionary = data.frames[card.frame_id]
	var kind := Art.card_kind(data, card)

	# 能打出的卡外面有一圈金光：不用读费用，一眼知道哪些现在能出
	glow = Panel.new()
	var gsb := StyleBoxFlat.new()
	gsb.bg_color = Color(1.0, 0.8, 0.35, 0.0)
	gsb.set_corner_radius_all(22)
	gsb.shadow_color = Color(1.0, 0.82, 0.35, 0.75)
	gsb.shadow_size = 12
	glow.add_theme_stylebox_override("panel", gsb)
	glow.position = Vector2(6, 6)
	glow.size = Vector2(W - 12, H - 12)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.visible = false
	add_child(glow)

	var bg := TextureRect.new()
	bg.texture = Art.tex("ui/card_" + kind)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.size = Vector2(W, H)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var art := TextureRect.new()
	art.texture = Art.tex("cardart/" + Art.card_art(data, card))
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.position = Vector2(19, 47)
	art.size = Vector2(142, 88)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)

	var name_l := Art.label(card.display_name(data), 17, Art.TEXT, Art.font_bold(), 5)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_l.position = Vector2(26, 14)
	name_l.size = Vector2(134, 26)
	name_l.clip_text = true
	add_child(name_l)

	var kind_l := Art.label(Art.KIND_NAME[kind], 12, Art.DIM, Art.font_bold(), 0)
	kind_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kind_l.position = Vector2(60, 134)
	kind_l.size = Vector2(60, 18)
	add_child(kind_l)

	var prog := RichTextLabel.new()
	prog.bbcode_enabled = true
	prog.fit_content = false
	prog.scroll_active = false
	prog.position = Vector2(22, 160)
	prog.size = Vector2(136, 66)
	prog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prog.add_theme_font_override("normal_font", Art.font_bold())
	prog.add_theme_font_size_override("normal_font_size", 15)
	prog.add_theme_constant_override("outline_size", 4)
	prog.add_theme_color_override("font_outline_color", Art.OUTLINE)
	prog.add_theme_constant_override("line_separation", 1)
	var text := Art.program_bbcode(data, card, RP.program_text(data, card))
	prog.text = "[center]" + text + "[/center]"
	add_child(prog)

	# 底部：卡框名 · 槽位
	var foot := "%s框 · %d/%d 槽" % [frame.name, card.runes.size(), card.slot_count(data)]
	if String(frame.get("trait_text", "")) != "":
		tooltip_text = "%s框特性：%s" % [frame.name, frame.trait_text]
	dim_label = Art.label(foot, 11, Art.DIM)
	dim_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dim_label.position = Vector2(20, 224)
	dim_label.size = Vector2(140, 16)
	add_child(dim_label)

	if show_cost:
		var orb := Art.icon("icons/cost", 46)
		orb.position = Vector2(-10, -10)
		add_child(orb)
		var cost := Art.num_label(str(int(frame.cost)), 28, Color.WHITE, 8)
		cost.position = Vector2(-10, -12)
		cost.size = Vector2(46, 46)
		add_child(cost)

	if card.sealed:
		var seal := ColorRect.new()
		seal.color = Color(0.35, 0.1, 0.5, 0.45)
		seal.size = Vector2(W, H)
		seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(seal)
		var sl := Art.title("封印", 34, Art.PURPLE)
		sl.size = Vector2(W, 50)
		sl.position = Vector2(0, 100)
		add_child(sl)

	if card.is_codex(data):
		# 法典卡：金色描边 + 顶上一条「法典」缎带，一眼和普通卡分开
		var border := Panel.new()
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = Color(0, 0, 0, 0)
		bsb.border_color = Art.GOLD
		bsb.set_border_width_all(4)
		bsb.set_corner_radius_all(16)
		border.add_theme_stylebox_override("panel", bsb)
		border.position = Vector2(4, 4)
		border.size = Vector2(W - 8, H - 8)
		border.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(border)
		var tag := Art.label("法典", 13, Art.OUTLINE, Art.font_bold(), 0)
		var tag_bg := ColorRect.new()
		tag_bg.color = Art.GOLD
		tag_bg.position = Vector2(W / 2 - 25, -8)
		tag_bg.size = Vector2(50, 22)
		tag_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tag_bg)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.position = tag_bg.position
		tag.size = tag_bg.size
		add_child(tag)
		used_mark = Control.new()
		used_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		used_mark.visible = false
		add_child(used_mark)
		used_text = Art.title("已用", 34, Art.DIM)
		used_text.size = Vector2(W, 50)
		used_text.position = Vector2(0, 92)
		used_mark.add_child(used_text)

	mouse_entered.connect(func(): hovered.emit(true))
	mouse_exited.connect(func(): hovered.emit(false))


func set_playable(p: bool, show_glow := true) -> void:
	playable = p
	modulate = Color.WHITE if p else Color(0.62, 0.6, 0.66)
	glow.visible = p and show_glow


func set_used(u: bool) -> void:
	set_mark("已用" if u else "")


## 法典卡上的大字：已用 / 充能 1/2；空字符串 = 不显示
func set_mark(text: String) -> void:
	if used_mark != null:
		used_mark.visible = text != ""
		used_text.text = text
		used_text.add_theme_color_override("font_color", Art.DIM if text == "已用" else Color("8fe6ff"))


## 点了不能打出的卡：左右抖一下
func shake() -> void:
	var x0 := position.x
	var tw := create_tween()
	for i in 4:
		tw.tween_property(self, "position:x", x0 + (8.0 if i % 2 == 0 else -8.0), 0.04)
	tw.tween_property(self, "position:x", x0, 0.04)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit()
		accept_event()
