extends RefCounted

## TTW S09 基洛沃格勒装甲防御 p.62–64 — 原生初设记录。
## 初设按 TS `prepareKirovogradOpening` 的 setupPlan 逐步骤执行：放置/抽警戒营/双方确认。
## 盘面事实一律取 09 导出包，不在这里重算印刷格或算子档案。

const CommandLog := preload("res://scripts/core/command_log.gd")
const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")

const S09 := "09-kirovograd-armor-defense"


static func create_record(facts: Dictionary, seed: float, data: Dictionary = {}) -> Dictionary:
	var board: Dictionary = facts.get("opening", facts) if facts.get("units") == null else facts
	var setup: Dictionary = facts.get("setup", data.get("setup", {}))
	var order: Array = setup.get("order", ["axis", "soviet"])
	if order.size() != 2 or str(order[0]) == str(order[1]):
		return Result.failure("invalid_setup_order", "09 初设顺序必须为轴心/苏军两方")
	var opening := {
		"seat": str(order[0]),
		"rng": Rng.create_rng_state(seed),
		"units": (board.get("units", {}) as Dictionary).duplicate(true),
		"availableUnits": (board.get("availableUnits", {}) as Dictionary).duplicate(true),
		"pieces": (board.get("pieces", []) as Array).duplicate(true),
		"dumps": (board.get("dumps", {}) as Dictionary).duplicate(true),
		"alertPool": (board.get("alertPool", []) as Array).duplicate(true),
		"alertProfiles": (board.get("alertProfiles", {}) as Dictionary).duplicate(true),
		"drawnAlerts": [],
		"weather": (board.get("weather", {"ground": "freeze", "flight": "limited"}) as Dictionary).duplicate(true),
		"first": str(board.get("first", "soviet")),
		"dates": (board.get("dates", []) as Array).duplicate(),
		"kirovogradHex": str(setup.get("kirovogradHex", "")),	}
	var state := {
		"kind": "setup",
		"opening": opening,
		"setup": {
			"order": order.duplicate(),
			"steps": (setup.get("steps", []) as Array).duplicate(true),
			"stepIndex": 0,
			"draws": [],
		},
	}
	return Result.success(CommandLog.create_record(state))
