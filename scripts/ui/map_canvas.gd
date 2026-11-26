## 只负责画地图上的墨线和圈。节点本身是按钮，叠在它上面。
## 没走过的路是虚线（可能性），走过的路是红墨实线（足迹）。
extends Control

const INK := Color(0.16, 0.1, 0.06, 0.55)
const RED_INK := Color(0.55, 0.12, 0.08, 0.9)

var lines: Array = []   # 每项 { a: Vector2, b: Vector2, walked: bool }
var rings: Array = []   # 每项 { p: Vector2, r: float, kind: "visited" | "open" }


func _draw() -> void:
	for l in lines:
		var dir: Vector2 = (l.b - l.a).normalized()
		var a: Vector2 = l.a + dir * 30.0
		var b: Vector2 = l.b - dir * 30.0
		if l.walked:
			draw_line(a, b, RED_INK, 5.0, true)
		else:
			draw_dashed_line(a, b, INK, 3.0, 9.0, true, true)
	for r in rings:
		if r.kind == "visited":
			draw_arc(r.p, r.r, 0.0, TAU, 32, RED_INK, 4.0, true)
		else:
			draw_circle(r.p, r.r, Color(1.0, 0.92, 0.6, 0.35))
			draw_arc(r.p, r.r, 0.0, TAU, 32, Color(0.25, 0.15, 0.05, 0.8), 3.0, true)
