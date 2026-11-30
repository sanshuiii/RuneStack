## 一张卡 = 一个卡框 + 按顺序排好的符文。
## 打出时把「打出时」那一段从头到尾执行完；没有游标、没有「每次执行几组」。
extends RefCounted

var name: String
var frame_id: String
var runes: Array      # 每个元素形如 { "id": "slash", "level": 1 }
var slots := -1       # 槽位数；-1 = 用卡框的默认值（法典卡会扩槽，所以每张卡自己记）
var program = null    # 编译结果缓存（符文不变，编译一次即可）

# 只在一场战斗内有效的状态
var sealed := false       # 被「封印」，本回合不能打出
var burned_fires := 0     # 「被烧毁时」本场已触发次数


func _init(p_frame_id := "basic", p_runes: Array = [], p_name := "") -> void:
	frame_id = p_frame_id
	runes = p_runes.duplicate(true)
	name = p_name


static func from_dict(d: Dictionary) -> RefCounted:
	var c = load("res://scripts/core/card.gd").new(d.frame, d.get("runes", []), d.get("name", ""))
	c.slots = int(d.get("slots", -1))
	return c


func copy() -> RefCounted:
	var c = get_script().new(frame_id, [], name)
	c.slots = slots
	c.runes = runes          # 符文在战斗中不变，可以共享
	c.program = program
	c.sealed = sealed
	c.burned_fires = burned_fires
	return c


func display_name(data) -> String:
	return name if name != "" else String(data.frames[frame_id].name)


func slot_count(data) -> int:
	return slots if slots >= 0 else int(data.frames[frame_id].slots)


func is_codex(data) -> bool:
	return String(data.frames[frame_id].get("trait", "")) == "codex"
