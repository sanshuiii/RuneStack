## 只负责画地图上的连线。节点本身是按钮，叠在它上面。
extends Control

var lines: Array = []   # 每项 { a: Vector2, b: Vector2, walked: bool }


func _draw() -> void:
	for l in lines:
		var color := Color(0.95, 0.75, 0.4) if l.walked else Color(1, 1, 1, 0.18)
		draw_line(l.a, l.b, color, 4.0 if l.walked else 2.0, true)
