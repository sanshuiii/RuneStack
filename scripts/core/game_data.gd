## 读取 data/ 目录下的 JSON 数据。
## 原则：数据驱动。卡框、符文、敌人都写在 JSON 里，改数值不用改代码。
extends RefCounted

var config: Dictionary
var frames: Dictionary
var runes: Dictionary
var enemies: Dictionary
var starting_deck: Array


static func load_all(dir := "res://data") -> RefCounted:
	var d = load("res://scripts/core/game_data.gd").new()
	d.config = _read(dir + "/config.json")
	d.frames = _read(dir + "/frames.json")
	d.runes = _read(dir + "/runes.json")
	d.enemies = _read(dir + "/enemies.json")
	d.starting_deck = _read(dir + "/starting_deck.json")
	return d


static func _read(path: String):
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	assert(parsed != null, "无法解析 JSON：" + path)
	return parsed


## 一个符文实例在某个等级下的数值（伤害、护甲、点燃层数等）
func rune_value(rune: Dictionary) -> int:
	var def: Dictionary = runes[rune.id]
	return int(def.base + def.per_level * (rune.level - 1))


## 一个符文实例在某个等级下的负荷
func rune_load(rune: Dictionary) -> int:
	var def: Dictionary = runes[rune.id]
	return int(def.load + def.load_per_level * (rune.level - 1))


func rune_def(rune: Dictionary) -> Dictionary:
	return runes[rune.id]


func rune_label(rune: Dictionary) -> String:
	var def := rune_def(rune)
	var text: String = def.name
	if rune.level > 1:
		text += "Lv%d" % rune.level
	return text
