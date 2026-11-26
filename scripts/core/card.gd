## 一张卡 = 一个卡框 + 按顺序排好的符文。
## cursor 记录下次从第几组开始执行：执行不完的组留到下次打出，循环往复。
extends RefCounted

var frame_id: String
var runes: Array      # 每个元素形如 { "id": "slash", "level": 1 }
var cursor := 0


func _init(p_frame_id := "basic", p_runes: Array = []) -> void:
	frame_id = p_frame_id
	runes = p_runes.duplicate(true)


static func from_dict(d: Dictionary) -> RefCounted:
	var c = load("res://scripts/core/card.gd").new(d.frame, d.get("runes", []))
	return c
