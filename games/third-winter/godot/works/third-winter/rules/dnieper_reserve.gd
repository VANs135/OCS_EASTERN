extends RefCounted

## OCS v4.3 §4.8b、§5.4a、§5.7。同方同格的预备单位共享一枚标记。

const ReserveMarkers := preload("res://scripts/rules/series/reserve_markers.gd")


static func marker_limit(data: Dictionary, side: String) -> int:
	return int(data.get("view", {}).get("scenario", {}).get("reserveMarkers", {}).get(side, 8))


static func hexes(units: Dictionary, side: String, movers: Array = [], target := "") -> Dictionary:
	var occupied := {}
	for id: String in units:
		var unit: Dictionary = units[id]
		if unit.get("side") != side or not unit.has("reserve"):
			continue
		var hex := target if movers.has(id) else str(unit.get("hex", ""))
		if hex != "":
			occupied[hex] = true
	return occupied


static func can_add(units: Dictionary, data: Dictionary, side: String, hex: String) -> bool:
	var occupied := hexes(units, side)
	return ReserveMarkers.allow_reserve_entry_at_hex({"side": side, "cap": marker_limit(data, side),
		"hex": hex, "occupiedHexes": occupied.keys()}).ok


static func balance(units: Dictionary, data: Dictionary) -> Dictionary:
	var result := {}
	for side: String in ["axis", "soviet"]:
		var used := hexes(units, side).size()
		var limit := marker_limit(data, side)
		result[side] = {"used": used, "limit": limit, "available": maxi(0, limit - used)}
	return result
