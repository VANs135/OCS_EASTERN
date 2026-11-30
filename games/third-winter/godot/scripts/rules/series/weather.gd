extends RefCounted

## OCS v4.3 §17.0 — 天气的通用解析阶段：日期行取地面天气、两枚飞行骰取飞行天气、
## 连续冻结/融雪/四月泥泞计数、终局与冰面轮渡移除。地面/飞行表与自动干燥日期由作品注入，
## 本模块不持有作品日期表或剧本值。

const RULE := "OCS v4.3 §17.0"


## 连续天气计数从零开始。
static func initial_history() -> Dictionary:
	return {"freezeRun": 0, "thawRun": 0, "aprilMudRun": 0, "ice": false, "iceNextTurn": false}


## roll 接受 "ground-weather" / "flight-weather" 并返回 1..6。
## 返回 {ok, state, weather, endGame, removeFerries} 或 {ok:false, reason}。
static func resolve(date: Dictionary, previous: Dictionary, roll: Callable, ground_rows: Array,
		flight_rows: Dictionary, prescribed := {}, thaw_timing := "",
		automatic_dry := false) -> Dictionary:
	var month := int(date.get("month", 0))
	var day := int(date.get("day", 0))
	var row := _ground_row(ground_rows, month, day)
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
		flight = _flight_for(flight_rows, ground, flight_total)
	return {"ok": true, "state": history, "weather": {"ground": ground, "flight": flight},
		"endGame": false, "removeFerries": remove_ferries}


## OCS v4.3 §17.0c — 追溯补给不受天气增加的移动消耗影响；效果表由作品注入。
static func trace_cost_ignores_weather() -> bool:
	return true


## OCS v4.3 §17.0d — 天气不阻止飞机整备。
static func refit_allowed() -> bool:
	return true


static func _ground_row(ground_rows: Array, month: int, day: int) -> Array:
	for row: Array in ground_rows:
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


static func _flight_for(flight_rows: Dictionary, ground: String, total: int) -> String:
	for row: Array in flight_rows.get(ground, []):
		if total >= int(row[0]) and total <= int(row[1]):
			return str(row[2])
	return "normal"
