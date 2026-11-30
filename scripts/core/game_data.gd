## 读取 data/ 目录下的 JSON 数据。
## 原则：数据驱动。卡框、符文、敌人都写在 JSON 里，改数值不用改代码。
extends RefCounted

var config: Dictionary
var frames: Dictionary
var runes: Dictionary
var enemies: Dictionary
var starting_deck: Array
var run: Dictionary
var tutorial: Dictionary
var events: Dictionary
var cards: Dictionary    # 预制卡池
var combos: Dictionary   # 命名组合
var relics: Dictionary   # 遗物


static func load_all(dir := "res://data") -> RefCounted:
	var d = load("res://scripts/core/game_data.gd").new()
	d.config = _read(dir + "/config.json")
	d.frames = _read(dir + "/frames.json")
	d.runes = _read(dir + "/runes.json")
	d.enemies = _read(dir + "/enemies.json")
	d.starting_deck = _read(dir + "/starting_deck.json")
	d.run = _read(dir + "/run.json")
	d.tutorial = _read(dir + "/tutorial.json")
	d.events = _read(dir + "/events.json")
	d.cards = _read(dir + "/cards.json")
	d.combos = _read(dir + "/combos.json")
	d.relics = _read(dir + "/relics.json")
	return d


static func _read(path: String):
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	assert(parsed != null, "无法解析 JSON：" + path)
	return parsed


## 一个符文实例在某个等级下的数值
func rune_value(rune: Dictionary) -> int:
	var def: Dictionary = runes[rune.id]
	return int(def.get("base", 0) + def.get("per_level", 0) * (int(rune.level) - 1))


## 一个符文实例在某个等级下的负荷
func rune_load(rune: Dictionary) -> int:
	var def: Dictionary = runes[rune.id]
	return int(def.get("load", 0) + def.get("load_per_level", 0) * (int(rune.level) - 1))


func rune_def(rune: Dictionary) -> Dictionary:
	return runes[rune.id]


func rune_label(rune: Dictionary) -> String:
	var def := rune_def(rune)
	var text: String = def.name
	if int(rune.level) > 1:
		text += "Lv%d" % int(rune.level)
	return text


## 所有真正的符文 id（跳过以 _ 开头的说明字段）
func rune_ids() -> Array:
	var out: Array = []
	for k in runes.keys():
		if not String(k).begins_with("_"):
			out.append(k)
	return out


func encounter_ids() -> Array:
	return enemies.encounters.keys()


## 按权重抽一个键，比如 { "combat": 50, "elite": 20 }
static func weighted_pick(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var roll := rng.randf() * total
	for k in weights:
		roll -= float(weights[k])
		if roll < 0.0:
			return k
	return weights.keys()[-1]


func relic_def(id: String) -> Dictionary:
	return relics.relics.get(id, {})
