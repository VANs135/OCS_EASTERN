extends RefCounted

## TTW S09 p.62 — 首回合：封冻/有限飞行、苏军先手、五回合日期表。
## 规定天气不掷骰，与 TS `kirovogradOpening` 一致。

const Result := preload("res://scripts/core/result.gd")

const S09 := "09-kirovograd-armor-defense"


static func start(state: Dictionary) -> Dictionary:
	var opening: Dictionary = state.opening
	var dates: Array = opening.get("dates", [])
	var first := str(opening.get("first", "soviet"))
	var date := str(dates[0]) if not dates.is_empty() else ""
	var playing := {
		"kind": "playing",
		"turn": 1,
		"when": {"date": date, "scenarioId": S09},
		"opening": opening,
		"units": opening.units,
		"pieces": opening.pieces,
		"dumps": opening.dumps,
		"availableAlerts": opening.get("alertPool", []),
		"placedAlerts": [],
		"cursor": {"phase": "pre-turn", "segment": "weather", "phasing": first, "first": first},
		"rng": opening.rng,
		"weather": null,
		"weatherHistory": {"ice": false},
		"preTurnRolls": [],
		"supplyDumps": _opening_dumps(opening.get("dumps", {})),
		"totalTurns": dates.size() if not dates.is_empty() else 5,
		"setupDraws": (state.get("setup", {}) as Dictionary).get("draws", []),
		"kirovogradHex": str(opening.get("kirovogradHex", "")),
		# OCS 2.2 的玩家回合账本：后续切片在这里继续接补给、战斗与终局。
		"moved": [],
		"combat": null,
		"combatTargets": [],
		"combatAttackers": [],
		"supply": null,
		"window": null,
		"victory": null,
		"railControl": (opening.get("hexControl", {}) as Dictionary).duplicate(true),
	}
	return Result.success(playing)


static func _opening_dumps(dumps: Dictionary) -> Dictionary:
	var result := {"axis": {}, "soviet": {}}
	for _id: String in dumps:
		var dump: Variant = dumps[_id]
		if not dump is Dictionary:
			continue
		var side := str((dump as Dictionary).get("side", ""))
		var hex := str((dump as Dictionary).get("hex", ""))
		if (side != "axis" and side != "soviet") or hex == "":
			continue
		result[side][hex] = int(result[side].get(hex, 0)) + int((dump as Dictionary).get("tokens", 0))
	return result
