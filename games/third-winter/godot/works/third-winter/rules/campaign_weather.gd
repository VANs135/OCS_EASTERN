extends RefCounted

## TTW 1.4b / 1.8 战役天气：地面天气表、飞行天气表与冰情/融雪连续计数。
## 对照 src/ttw/campaign/weather.ts；掷骰回调由调用方记录，本模块不持有 RNG。

const GROUND_ROWS := [
	[10, 5, 15, 3, 6, 6],
	[10, 19, 29, 2, 6, 6],
	[11, 1, 12, 4, 4, 6],
	[11, 15, 29, 2, 2, 6],
	[12, 1, 31, 1, 1, 6],
	[1, 1, 31, 0, 0, 5],
	[2, 1, 29, 0, 0, 5],
	[3, 1, 31, 0, 4, 6],
	[4, 1, 30, 2, 6, 6],
]

const FLIGHT_ROWS := {
	"dry": [[2, 9, "normal"], [10, 11, "limited"], [12, 12, "none"]],
	"mud": [[2, 7, "normal"], [8, 9, "limited"], [10, 12, "none"]],
	"freeze": [[2, 4, "normal"], [5, 8, "limited"], [9, 12, "none"]],
}


static func initial_history() -> Dictionary:
	return {"freezeRun": 0, "thawRun": 0, "aprilMudRun": 0, "ice": false, "iceNextTurn": false}


## roll 接受 "ground-weather" / "flight-weather" 并返回 1..6。
## 返回 {ok, state, weather, endGame, removeFerries} 或 {ok:false, reason}。
static func resolve(date: Dictionary, previous: Dictionary, roll: Callable,
		prescribed := {}, thaw_timing := "") -> Dictionary:
	var month := int(date.get("month", 0))
	var day := int(date.get("day", 0))
	var row := _ground_row(month, day)
	var automatic_dry := month == 9 or (month == 10 and day == 1)
	if row.is_empty() and prescribed.is_empty() and not automatic_dry:
		return {"ok": false, "reason": "weather-requires-scenario-value"}

	var ground := "dry"
	if not prescribed.is_empty():
		ground = str(prescribed.get("ground", "dry"))
	elif not row.is_empty():
		ground = _roll_ground(row, int(roll.call("ground-weather")))

	var april_mud_run := int(previous.get("aprilMudRun", 0)) + 1 if month == 4 and ground == "mud" else 0
	var end_game := april_mud_run >= 3 and prescribed.is_empty()
	var freeze_run := int(previous.get("freezeRun", 0)) + 1 if ground == "freeze" else 0
	var ice_at_start := bool(previous.get("iceNextTurn", false))
	var thaw_run := int(previous.get("thawRun", 0)) + 1 if ice_at_start and ground != "freeze" else 0
	var reached_thaw := thaw_run >= 3
	if not end_game and reached_thaw and thaw_timing == "":
		return {"ok": false, "reason": "thaw-timing-required"}
	var ice := ice_at_start and not (reached_thaw and thaw_timing == "during-third-turn")
	var history := {
		"freezeRun": freeze_run,
		"thawRun": thaw_run,
		"aprilMudRun": april_mud_run,
		"ice": ice,
		"iceNextTurn": (ice and not reached_thaw) or freeze_run >= 3,
	}
	var remove_ferries := ice_at_start and not bool(previous.get("ice", false))
	if end_game:
		return {"ok": true, "state": history, "weather": {"ground": "mud", "flight": null},
			"endGame": true, "removeFerries": remove_ferries}
	if not prescribed.is_empty():
		return {"ok": true, "state": history, "weather": prescribed.duplicate(true),
			"endGame": false, "removeFerries": remove_ferries}

	var flight_total := int(roll.call("flight-weather")) + int(roll.call("flight-weather"))
	var flight := "none"
	if ground != "thaw":
		flight = _flight_for(ground, flight_total)
	return {"ok": true, "state": history, "weather": {"ground": ground, "flight": flight},
		"endGame": false, "removeFerries": remove_ferries}


static func _ground_row(month: int, day: int) -> Array:
	for row: Array in GROUND_ROWS:
		if row[0] == month and day >= row[1] and day <= row[2]:
			return row
	return []


static func _roll_ground(row: Array, die: int) -> String:
	if die <= int(row[3]):
		return "dry"
	if die <= int(row[4]):
		return "mud"
	if die <= int(row[5]):
		return "freeze"
	return "thaw"


static func _flight_for(ground: String, total: int) -> String:
	for row: Array in FLIGHT_ROWS.get(ground, []):
		if total >= int(row[0]) and total <= int(row[1]):
			return str(row[2])
	return "normal"
