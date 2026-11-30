## 美术工具箱：所有界面共用的颜色、字体、贴图和主题（Theme）。
## 原则：颜色和字体只在这里定义一次，界面代码只说「用金色」「用标题字」，
## 以后想换风格只改这一个文件。
extends RefCounted

# ---------------------------------------------------------------- 颜色（有固定含义，全游戏统一）
const TEXT := Color("f4ead2")        # 正文
const DIM := Color(0.96, 0.92, 0.82, 0.62)
const INK := Color("2a1c12")         # 地图上的墨色
const OUTLINE := Color("1a1220")     # 描边（和美术描边同色）
const GOLD := Color("ffcf5a")        # 能量 / 奖励 / 可以点
const RED := Color("ff6a58")         # 伤害
const BLUE := Color("7ab8ff")        # 格挡
const GREEN := Color("8ee07a")       # 回复
const CYAN := Color("6ee6f0")        # 符文 / 负荷
const PURPLE := Color("c890ff")      # 诅咒 / 负面
const CAT_COLOR := {
	"trigger": Color("ffc85a"), "flow": Color("d29aff"), "modifier": Color("86c2ff"), "effect": Color("ff8a72"),
}
const CAT_NAME := { "trigger": "触发", "flow": "流向", "modifier": "修饰", "effect": "效果" }
const KIND_NAME := { "attack": "攻击", "block": "防御", "skill": "技能", "curse": "诅咒" }

static var _cache := {}


# ---------------------------------------------------------------- 贴图

static func tex(path: String) -> Texture2D:
	if not _cache.has(path):
		var full := "res://assets/%s" % path
		if not full.ends_with(".jpg"):
			full += ".png"
		_cache[path] = load(full)
	return _cache[path]


static func icon(path: String, size: float, tip := "") -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(size, size)
	t.size = Vector2(size, size)
	t.tooltip_text = tip
	t.mouse_filter = Control.MOUSE_FILTER_PASS if tip != "" else Control.MOUSE_FILTER_IGNORE
	return t


## 九宫格贴图：四个角不拉伸，适合任意大小的面板
static func box(path: String, margin := 24.0, pad := Vector4(16, 12, 16, 12)) -> StyleBoxTexture:
	var key := "box:%s:%s:%s" % [path, margin, pad]
	if _cache.has(key):
		return _cache[key]
	var sb := StyleBoxTexture.new()
	sb.texture = tex(path)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		sb.set_texture_margin(side, margin)
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	_cache[key] = sb
	return sb


# ---------------------------------------------------------------- 字体

static func font_body() -> Font:
	if not _cache.has("f_body"):
		_cache["f_body"] = load("res://fonts/NotoSansSC.ttf")
	return _cache["f_body"]


## 思源黑体是「可变字体」，同一个文件可以调粗细
static func font_bold() -> Font:
	if not _cache.has("f_bold"):
		var fv := FontVariation.new()
		fv.base_font = font_body()
		var ts := TextServerManager.get_primary_interface()
		fv.variation_opentype = { ts.name_to_tag("wght"): 760 }
		_cache["f_bold"] = fv
	return _cache["f_bold"]


## 标题用毛笔字（马善政楷书），和手绘风格搭
static func font_title() -> Font:
	if not _cache.has("f_title"):
		var f: FontFile = load("res://fonts/MaShanZheng-Regular.ttf")
		f.fallbacks = [font_body()]
		_cache["f_title"] = f
	return _cache["f_title"]


## 数字用圆胖的 Lilita One，配粗描边，一眼能读
static func font_num() -> Font:
	if not _cache.has("f_num"):
		var f: FontFile = load("res://fonts/LilitaOne-Regular.ttf")
		f.fallbacks = [font_bold()]
		_cache["f_num"] = f
	return _cache["f_num"]


static func label(text: String, size := 18, color := TEXT, font: Font = null, outline := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font != null:
		l.add_theme_font_override("font", font)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", OUTLINE)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func num_label(text: String, size := 26, color := TEXT, outline := 8) -> Label:
	var l := label(text, size, color, font_num(), outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


static func title(text: String, size := 40, color := GOLD) -> Label:
	var l := label(text, size, color, font_title(), 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


# ---------------------------------------------------------------- 主题：所有按钮、面板、提示框的默认样子

static func build_theme(base_size := 18) -> Theme:
	var t := Theme.new()
	t.default_font = font_body()
	t.default_font_size = base_size

	t.set_stylebox("normal", "Button", box("ui/btn_normal", 22, Vector4(18, 8, 18, 10)))
	t.set_stylebox("hover", "Button", box("ui/btn_hover", 22, Vector4(18, 8, 18, 10)))
	t.set_stylebox("pressed", "Button", box("ui/btn_pressed", 22, Vector4(18, 10, 18, 8)))
	t.set_stylebox("disabled", "Button", box("ui/btn_disabled", 22, Vector4(18, 8, 18, 10)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_font("font", "Button", font_bold())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", GOLD)
	t.set_color("font_focus_color", "Button", TEXT)
	t.set_color("font_disabled_color", "Button", Color(0.75, 0.72, 0.78, 0.7))
	t.set_color("font_outline_color", "Button", OUTLINE)
	t.set_constant("outline_size", "Button", 5)

	for kind in ["OptionButton", "MenuButton"]:
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			t.set_stylebox(st, kind, t.get_stylebox(st, "Button"))
	var pm := box("ui/tooltip", 14, Vector4(10, 8, 10, 8))
	t.set_stylebox("panel", "PopupMenu", pm)

	t.set_stylebox("panel", "PanelContainer", box("ui/panel", 28, Vector4(22, 18, 22, 18)))
	t.set_stylebox("panel", "TooltipPanel", box("ui/tooltip", 14, Vector4(12, 9, 12, 9)))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 16)

	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", OUTLINE)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("bold_font", "RichTextLabel", font_bold())

	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(0.85, 0.7, 0.45, 0.6)
	grab.set_corner_radius_all(4)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0, 0, 0, 0.25)
	track.set_corner_radius_all(4)
	for sb_name in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("grabber", sb_name, grab)
		t.set_stylebox("grabber_highlight", sb_name, grab)
		t.set_stylebox("grabber_pressed", sb_name, grab)
		t.set_stylebox("scroll", sb_name, track)
	return t


## 方形的「选项卡」按钮（奖励、休息、编程台的卡牌列表）
static func choice_button(min_size := Vector2.ZERO) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	var pad := Vector4(16, 14, 16, 14)
	b.add_theme_stylebox_override("normal", box("ui/choice", 24, pad))
	b.add_theme_stylebox_override("hover", box("ui/choice_hover", 24, pad))
	b.add_theme_stylebox_override("pressed", box("ui/choice_hover", 24, pad))
	b.add_theme_stylebox_override("disabled", box("ui/choice", 24, pad))
	b.add_theme_font_override("font", font_body())
	b.add_theme_constant_override("outline_size", 0)
	return b


## 列表里的一行（休息、编程台的牌组列表）：扁平样式，比九宫格贴图更适合细长的按钮
static func row_button(min_size := Vector2(0, 40), selected := false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("2a2636") if st != "hover" else Color("3a3450")
		if st == "disabled":
			sb.bg_color = Color("221f2a")
		sb.border_color = GOLD if (st == "hover" or selected) else Color("5a5070")
		sb.set_border_width_all(2 if not selected else 3)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_font_override("font", font_body())
	b.add_theme_constant_override("outline_size", 0)
	return b


# ---------------------------------------------------------------- 卡牌分类（只用于显示：颜色和插画）

## 卡的「类型」由第一个效果符文决定：伤害类 = 攻击，格挡 = 防御，其他 = 技能
static func card_kind(data, card) -> String:
	if String(data.frames[card.frame_id].get("trait", "")) == "curse":
		return "curse"
	for r in card.runes:
		var d: Dictionary = data.runes[r.id]
		if d.cat == "effect":
			match String(d.get("kind", "")):
				"damage", "echo", "detonate", "counter": return "attack"
				"block": return "block"
				_: return "skill"
	return "skill"


static func card_art(data, card) -> String:
	if String(data.frames[card.frame_id].get("trait", "")) == "curse":
		return "curse"
	for r in card.runes:
		if data.runes[r.id].cat == "effect":
			return r.id if ResourceLoader.exists("res://assets/cardart/%s.png" % r.id) else "empty"
	return "empty"


## 给卡面程序文字上色：触发金、流向紫、修饰蓝、效果红
static func program_bbcode(data, card, rp_text: String) -> String:
	var labels := {}
	for r in card.runes:
		labels[data.rune_label(r)] = data.runes[r.id].cat
	var keys: Array = labels.keys()
	keys.sort_custom(func(a, b): return a.length() > b.length())
	var text := rp_text
	# 先换成占位符，避免短名字替换进长名字的颜色标签里
	for i in keys.size():
		text = text.replace(keys[i], "\u0001%d\u0002" % i)
	for i in keys.size():
		var c: Color = CAT_COLOR[labels[keys[i]]]
		text = text.replace("\u0001%d\u0002" % i, "[color=#%s]%s[/color]" % [c.to_html(false), keys[i]])
	text = text.replace("｜", "[color=#8a8098] ｜ [/color]")
	return text


## 一个符文的小宝石（编程台的槽、背包、奖励里用）
static func rune_chip(data, r, size := 56.0) -> Control:
	var root := Control.new()
	root.custom_minimum_size = Vector2(size, size)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var d: Dictionary = data.runes[r.id]
	var g := icon("ui/gem_" + String(d.cat), size)
	root.add_child(g)
	var l := label(String(d.name).substr(0, 1), int(size * 0.42), Color.WHITE, font_bold(), 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size = Vector2(size, size)
	root.add_child(l)
	if int(r.level) > 1:
		var lv := num_label(str(int(r.level)), int(size * 0.3), GOLD, 5)
		lv.position = Vector2(size * 0.62, size * 0.58)
		lv.size = Vector2(size * 0.4, size * 0.4)
		root.add_child(lv)
	return root


const RARITY_BORDER := { "common": Color("b8ad98"), "uncommon": Color("6ec0ff"), "rare": Color("ffcf5a"), "throne": Color("ff5a7a") }


## 遗物图标：簇的颜色做底，稀有度的颜色做边，中间写名字第一个字（正式美术以后再换）
static func relic_icon(data, id: String, size := 40.0) -> Control:
	var d: Dictionary = data.relic_def(id)
	var root := Panel.new()
	root.custom_minimum_size = Vector2(size, size)
	root.size = Vector2(size, size)
	root.pivot_offset = Vector2(size, size) / 2
	var sb := StyleBoxFlat.new()
	var base := Color("#" + String(data.relics.cluster_colors.get(d.get("cluster", ""), "999999")))
	sb.bg_color = base.darkened(0.45)
	sb.border_color = RARITY_BORDER.get(d.get("rarity", ""), Color.WHITE)
	sb.set_border_width_all(maxi(2, int(size / 14)))
	sb.set_corner_radius_all(int(size / 2))
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 3
	root.add_theme_stylebox_override("panel", sb)
	var l := label(String(d.get("name", "?")).substr(0, 1), int(size * 0.5), base.lightened(0.55), font_title(), 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size = Vector2(size, size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	root.tooltip_text = relic_tip(data, id)
	return root


static func relic_tip(data, id: String) -> String:
	var d: Dictionary = data.relic_def(id)
	return "%s（%s · %s）\n%s" % [d.get("name", id), data.relics.rarity_names.get(d.get("rarity", ""), ""), d.get("cluster", ""), d.get("text", "")]
