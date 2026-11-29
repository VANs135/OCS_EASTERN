extends RefCounted

## 剧本 01 铁路运输事实：运力表、当前轨距路线板与路线检查包装。
## 真正的登车/卸货/货载结算仍属 campaign-rail-transport，尚未迁移。

const DnieperRail := preload("res://works/third-winter/rules/dnieper_rail.gd")
const RailTransport := preload("res://works/third-winter/rules/rail_transport.gd")

const AXIS_CAPACITY := 10.0
const TURN_MIN := 1
const TURN_MAX := 63


## TTW_Soviet_OOA：苏军运力按 6/24/58 回合提高；轴心固定 10。
## 回合越界返回 -1，调用方按 rail-capacity-unavailable 拒绝。
static func capacity(side: String, turn: int) -> float:
	if turn < TURN_MIN or turn > TURN_MAX:
		return -1.0
	if side == "axis":
		return AXIS_CAPACITY
	if turn < 6:
		return 7.0
	if turn < 24:
		return 7.5
	if turn < 58:
		return 8.0
	return 8.5


## blockers：enemyZoc / enemyCombat / controlBlocked / trainbusting 四个 hex 集合。
static func route_board(graph: Dictionary, ledger: Dictionary, side: String, blockers: Dictionary) -> Dictionary:
	var enemy_zoc: Dictionary = blockers.get("enemyZoc", {})
	var enemy_combat: Dictionary = blockers.get("enemyCombat", {})
	var control_blocked: Dictionary = blockers.get("controlBlocked", {})
	var trainbusting: Dictionary = blockers.get("trainbusting", {})
	return {
		"edge": func(from: String, to: String) -> Dictionary:
			var edge := DnieperRail.edge(graph, ledger, from, to)
			if edge.is_empty():
				return {}
			return {"usableGauge": DnieperRail.gauge_side(str(edge.gauge)) == side,
				"multiTrack": edge.multiTrack == true},
		"rawEnemyZocAt": func(hex: String) -> bool: return enemy_zoc.has(hex),
		"enemyCombatAt": func(hex: String) -> bool: return enemy_combat.has(hex),
		"controlBlocksAt": func(hex: String) -> bool: return control_blocked.has(hex),
		"trainbustingAt": func(hex: String) -> bool: return trainbusting.has(hex),
	}


static func inspect(path: Array, graph: Dictionary, ledger: Dictionary, side: String, blockers := {}) -> Dictionary:
	return RailTransport.inspect_route(path, route_board(graph, ledger, side, blockers))
