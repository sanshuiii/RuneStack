## 战场上的一个角色：立绘 + 名字 + 血条 + 状态图标 +（敌人）头顶意图。
## 节点的原点在角色「脚底中心」，这样不同大小的角色都站在同一条地平线上。
## 动画（待机呼吸、受击闪白抖动、倒下）都在这里，规则一概不管。
extends Control

const Art = preload("res://scripts/ui/art.gd")

signal clicked

var is_player := false
var sprite: TextureRect
var sprite_h := 200.0
var hp_fill: ColorRect
var hp_frame: ColorRect
var hp_back: ColorRect
var hp_label: Label
var block_badge: Control
var block_label: Label
var status_row: HBoxContainer
var intent_box: HBoxContainer
var intent_icon: TextureRect
var intent_label: Label
var name_label: Label
var reticle: TextureRect
var extra_label: Label
var dead := false
var _t := 0.0
var _phase := 0.0
var _base_sprite_pos := Vector2.ZERO
const BAR_W := 150.0


## 不同敌人的体型（立绘显示高度）
const SIZES := { "player": 230, "rat": 140, "imp": 180, "moth": 200, "devourer": 270, "sentinel": 260, "sentinel2": 260, "forge": 320 }


func setup(sprite_id: String, display_name: String, player := false) -> void:
	is_player = player
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sprite_h = SIZES.get(sprite_id, 200)
	_phase = randf() * TAU

	reticle = Art.icon("icons/target", sprite_h * 0.95)
	reticle.position = Vector2(-sprite_h * 0.475, -sprite_h * 0.95)
	reticle.visible = false
	add_child(reticle)

	sprite = TextureRect.new()
	sprite.texture = Art.tex("chars/" + sprite_id)
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.size = Vector2(sprite_h, sprite_h)
	_base_sprite_pos = Vector2(-sprite_h / 2, -sprite_h * 0.95)
	sprite.position = _base_sprite_pos
	sprite.pivot_offset = Vector2(sprite_h / 2, sprite_h * 0.95)
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE if player else Control.MOUSE_FILTER_STOP
	sprite.gui_input.connect(_on_sprite_input)
	add_child(sprite)

	# 名字
	name_label = Art.label(display_name, 16, Art.TEXT, Art.font_bold(), 5)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.position = Vector2(-BAR_W / 2 - 20, 4)
	name_label.size = Vector2(BAR_W + 40, 20)
	add_child(name_label)

	# 血条：黑底 + 红色填充 + 数字
	var frame := ColorRect.new()
	hp_frame = frame
	frame.color = Art.OUTLINE
	frame.position = Vector2(-BAR_W / 2 - 3, 26)
	frame.size = Vector2(BAR_W + 6, 20)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	hp_back = ColorRect.new()
	hp_back.color = Color("3a1a20")
	hp_back.position = Vector2(-BAR_W / 2, 29)
	hp_back.size = Vector2(BAR_W, 14)
	hp_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hp_back)
	hp_fill = ColorRect.new()
	hp_fill.color = Color("d0473a")
	hp_fill.position = hp_back.position
	hp_fill.size = hp_back.size
	hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hp_fill)
	hp_label = Art.num_label("", 17, Color.WHITE, 5)
	hp_label.position = Vector2(-BAR_W / 2, 24)
	hp_label.size = Vector2(BAR_W, 24)
	add_child(hp_label)

	# 格挡徽章（盾牌 + 数字），压在血条左端
	block_badge = Control.new()
	block_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block_badge.position = Vector2(-BAR_W / 2 - 30, 14)
	add_child(block_badge)
	block_badge.add_child(Art.icon("icons/block", 42))
	block_label = Art.num_label("", 20, Color.WHITE, 6)
	block_label.size = Vector2(42, 40)
	block_badge.add_child(block_label)

	status_row = HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 2)
	status_row.position = Vector2(-BAR_W / 2, 50)
	status_row.size = Vector2(BAR_W + 60, 30)
	add_child(status_row)

	extra_label = Art.label("", 14, Art.BLUE, null, 4)
	extra_label.position = Vector2(-BAR_W / 2, 50)
	extra_label.size = Vector2(BAR_W + 60, 20)
	add_child(extra_label)

	if not player:
		intent_box = HBoxContainer.new()
		intent_box.alignment = BoxContainer.ALIGNMENT_CENTER
		intent_box.add_theme_constant_override("separation", 0)
		intent_box.position = Vector2(-80, -sprite_h * 0.95 - 52)
		intent_box.size = Vector2(160, 52)
		intent_box.mouse_filter = Control.MOUSE_FILTER_PASS
		add_child(intent_box)
		intent_icon = Art.icon("icons/intent_attack", 50)
		intent_icon.mouse_filter = Control.MOUSE_FILTER_PASS
		intent_box.add_child(intent_icon)
		intent_label = Art.num_label("", 28, Color.WHITE, 8)
		intent_box.add_child(intent_label)


func _on_sprite_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not dead:
		clicked.emit()


func _process(delta: float) -> void:
	if dead or sprite == null:
		return
	_t += delta
	# 待机呼吸：轻微上下伸缩，让画面「活」起来
	var k := sin(_t * 2.2 + _phase)
	sprite.scale = Vector2(1.0 - k * 0.012, 1.0 + k * 0.018)


## 每次刷新时调用：c 是 combatant
func update_from(c, targeted := false, extra := "") -> void:
	var ratio: float = clampf(float(c.hp) / max(1.0, float(c.max_hp)), 0.0, 1.0)
	hp_fill.size.x = BAR_W * ratio
	hp_fill.color = Color("4a8fd8") if c.block > 0 else Color("d0473a")
	hp_label.text = "%d/%d" % [c.hp, c.max_hp]
	block_badge.visible = c.block > 0
	block_label.text = str(c.block)
	if reticle != null:
		reticle.visible = targeted and c.is_alive()
	extra_label.text = extra
	extra_label.visible = extra != ""

	for ch in status_row.get_children():
		ch.queue_free()
	if c.burn > 0:
		_status("icons/burn", c.burn, "燃烧 %d：回合结束时受到 %d 点伤害（无视格挡），然后减 1。" % [c.burn, c.burn])
	if c.mark > 0:
		_status("icons/mark", c.mark, "标记 %d：受到的下一次伤害 +%d。" % [c.mark, c.mark])
	if c.strength > 0:
		_status("icons/intent_buff", c.strength, "力量 %d：每次攻击多造成 %d 伤害。" % [c.strength, c.strength] if not is_player else "力量 %d：你的每段伤害 +%d。" % [c.strength, c.strength])
	if c.thorns > 0:
		_status("icons/thorns", c.thorns, "反刺 %d：每被命中一次，对攻击者造成 %d 伤害。" % [c.thorns, c.thorns])
	if not is_player and c.passive_text() != "":
		var pt: String = c.passive_text()
		var icon_id := "icons/thorns" if c.passives.has("thorns") else "icons/passive"
		_status(icon_id, -1, c.passive_help())
		var l := Art.label(pt, 13, Art.DIM, null, 4)
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.tooltip_text = c.passive_help()
		status_row.add_child(l)
	status_row.position.y = 70 if extra != "" else 50

	if intent_box != null:
		intent_box.visible = c.is_alive()
		var it: Dictionary = c.current_intent()
		var t: String = String(it.get("type", ""))
		var icon_name: String = { "attack": "intent_attack", "block": "intent_block", "buff": "intent_buff", "curse": "intent_curse" }.get(t, "intent_unknown")
		intent_icon.texture = Art.tex("icons/" + icon_name)
		match t:
			"attack":
				var times: int = int(it.get("times", 1))
				var dmg: int = int(it.value) + c.strength
				intent_label.text = str(dmg) if times == 1 else "%dx%d" % [dmg, times]
				intent_label.add_theme_color_override("font_color", Color("ffd0c0"))
			"block":
				intent_label.text = str(int(it.value))
				intent_label.add_theme_color_override("font_color", Color("cfe4ff"))
			_:
				intent_label.text = ""
		var tip: String = "意图：" + c.intent_text()
		intent_icon.tooltip_text = tip
		intent_box.tooltip_text = tip

	if not c.is_alive() and not dead:
		_die()


func _status(icon_path: String, n: int, tip: String) -> Control:
	var box := Control.new()
	box.custom_minimum_size = Vector2(30, 30)
	box.tooltip_text = tip
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(Art.icon(icon_path, 28))
	if n >= 0:
		var l := Art.num_label(str(n), 15, Color.WHITE, 5)
		l.position = Vector2(12, 12)
		l.size = Vector2(22, 20)
		box.add_child(l)
	status_row.add_child(box)
	return box


## 中心点（飘字、特效用），相对父节点
func center_pos() -> Vector2:
	return position + Vector2(0, -sprite_h * 0.5)


# ---------------------------------------------------------------- 打击感

func hit_flash() -> void:
	var tw: Tween = create_tween()
	sprite.modulate = Color(2.2, 1.6, 1.6)
	tw.tween_property(sprite, "modulate", Color.WHITE, 0.25)
	var tw2: Tween = create_tween()
	for i in 4:
		tw2.tween_property(sprite, "position", _base_sprite_pos + Vector2(randf_range(-9, 9), randf_range(-4, 4)), 0.035)
	tw2.tween_property(sprite, "position", _base_sprite_pos, 0.05)


func block_flash() -> void:
	var tw: Tween = create_tween()
	block_badge.scale = Vector2(1.5, 1.5)
	block_badge.pivot_offset = Vector2(21, 21)
	tw.tween_property(block_badge, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)


func lunge(dir := -1.0) -> void:
	var tw: Tween = create_tween()
	tw.tween_property(sprite, "position", _base_sprite_pos + Vector2(40 * dir, 0), 0.08)
	tw.tween_property(sprite, "position", _base_sprite_pos, 0.18)


func _die() -> void:
	dead = true
	reticle.visible = false
	var tw: Tween = create_tween().set_parallel()
	tw.tween_property(sprite, "modulate", Color(0.4, 0.2, 0.3, 0.0), 0.6)
	tw.tween_property(sprite, "position:y", _base_sprite_pos.y + 30, 0.6)
	for n in [hp_fill, hp_back, hp_frame, hp_label, status_row, name_label, block_badge, extra_label]:
		tw.tween_property(n, "modulate:a", 0.0, 0.4)
	if intent_box != null:
		intent_box.visible = false
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
