## 一局的大地图：分层选路。从第 0 层出发，每一步只能走到下一层相连的节点，最后一层之后是 Boss。
## 生成方法：随机走出 4 条路线，把路线经过的节点和连线合并起来。这样保证每个节点都能走到 Boss。
## 原则：程序化生成要「有约束的随机」。完全随机会出现死路和连续三个精英，约束让每张图都能玩。
extends RefCounted

## 参数都在 data/run.json 的 map 里。代码里层号从 0 开始，json 和界面上从 1 开始。
const GameData = preload("res://scripts/core/game_data.gd")


static func generate(rng: RandomNumberGenerator, cfg: Dictionary) -> Dictionary:
	var floors: int = int(cfg.floors)
	var cols: int = int(cfg.columns)
	var nodes := {}
	for p in int(cfg.paths):
		var x := rng.randi_range(0, cols - 1)
		for f in floors:
			var id := _id(f, x)
			if not nodes.has(id):
				nodes[id] = { "id": id, "floor": f, "x": x, "type": "", "next": [] }
			var next_id := "boss"
			if f < floors - 1:
				var nx: int = clampi(x + rng.randi_range(-1, 1), 0, cols - 1)
				# 不让连线交叉：如果右边那格已经有往左下的线，就直走
				if nx != x and _has_edge(nodes, _id(f, nx), _id(f + 1, x)):
					nx = x
				next_id = _id(f + 1, nx)
				x = nx
			if not nodes[id].next.has(next_id):
				nodes[id].next.append(next_id)
	nodes["boss"] = { "id": "boss", "floor": floors, "x": cols / 2, "type": "boss", "next": [] }
	_assign_types(nodes, rng, cfg)
	return { "nodes": nodes, "floors": floors }


static func _assign_types(nodes: Dictionary, rng: RandomNumberGenerator, cfg: Dictionary) -> void:
	for id in nodes:
		var n: Dictionary = nodes[id]
		if n.type != "":
			continue
		var floor_no: int = int(n.floor) + 1   # 从 1 开始数
		var fixed: Dictionary = cfg.fixed_floors
		if fixed.has(str(floor_no)):
			n.type = fixed[str(floor_no)]
		elif floor_no <= int(cfg.early_until_floor):
			n.type = GameData.weighted_pick(cfg.early_weights, rng)
		else:
			n.type = GameData.weighted_pick(cfg.late_weights, rng)


static func _id(f: int, x: int) -> String:
	return "%d:%d" % [f, x]


static func _has_edge(nodes: Dictionary, from_id: String, to_id: String) -> bool:
	return nodes.has(from_id) and nodes[from_id].next.has(to_id)


static func start_nodes(map: Dictionary) -> Array:
	var out: Array = []
	for id in map.nodes:
		if map.nodes[id].floor == 0:
			out.append(id)
	out.sort()
	return out
