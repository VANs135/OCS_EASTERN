extends RefCounted

## OCS 13.3a/e/f 铁路运输的纯算法（TS packages/series/src/rail-transport.ts）。
## 只算路线合法性、复线/破路倍率与运力当量；登车、卸货、控制与 ZOC 事实由调用方给。

## 4.7a-c：RE 当量。步行单位移动力 1–6 时按 RE/2，其余按 RE。
static func transport_equivalent(cargo: Dictionary) -> float:
	var kind := str(cargo.get("kind", ""))
	if kind == "unit":
		var re := float(cargo.get("re", 0.0))
		var mobility := str(cargo.get("mobility", ""))
		var move_ma := float(cargo.get("moveMa", 0.0))
		return re / 2.0 if mobility == "leg" and move_ma >= 1.0 and move_ma <= 6.0 else re
	if kind == "sp":
		return float(cargo.get("amount", 0.0))
	if kind == "transportPoint":
		return float(cargo.get("size", 0.0))
	return 0.0


## 13.3a：破路区整笔翻倍，全程复线减半；两者相乘且只作用一次。
static func capacity_factor(has_trainbusting: bool, entire_path_multitrack: bool) -> float:
	return (2.0 if has_trainbusting else 1.0) * (0.5 if entire_path_multitrack else 1.0)


static func capacity_cost(cargo: Array, has_trainbusting: bool, entire_path_multitrack: bool) -> Dictionary:
	var equivalent := 0.0
	for item: Dictionary in cargo:
		equivalent += transport_equivalent(item)
	var factor := capacity_factor(has_trainbusting, entire_path_multitrack)
	return {"equivalent": equivalent, "factor": factor, "cost": equivalent * factor}


## 4.5a-C / 13.3e–f / 13.3h：逐格检查轨距、敌战斗单位、控制阻断与敌 ZOC，
## 全程记录是否复线与是否触破路区。登车/卸货资格不在本函数。
static func inspect_route(path: Array, board: Dictionary) -> Dictionary:
	if path.size() < 2:
		return {"ok": false, "reason": "rail-route-too-short"}
	var entire_multitrack := true
	var has_trainbusting := false
	for index: int in path.size():
		var hex := str(path[index])
		if index > 0:
			var from := str(path[index - 1])
			var edge: Dictionary = {}
			if from != hex:
				edge = board.get("edge").call(from, hex)
			if edge.is_empty():
				return {"ok": false, "reason": "rail-not-connected", "hex": hex}
			if edge.get("usableGauge") != true:
				return {"ok": false, "reason": "rail-wrong-gauge", "hex": hex}
			entire_multitrack = entire_multitrack and edge.get("multiTrack") == true
		if board.get("enemyCombatAt").call(hex):
			return {"ok": false, "reason": "rail-enemy-combat", "hex": hex}
		if board.get("controlBlocksAt").call(hex):
			return {"ok": false, "reason": "rail-control-blocked", "hex": hex}
		if board.get("rawEnemyZocAt").call(hex):
			return {"ok": false, "reason": "rail-enemy-zoc", "hex": hex}
		has_trainbusting = has_trainbusting or board.get("trainbustingAt").call(hex)
	return {"ok": true, "entirePathMultiTrack": entire_multitrack, "hasTrainbustingZone": has_trainbusting}
