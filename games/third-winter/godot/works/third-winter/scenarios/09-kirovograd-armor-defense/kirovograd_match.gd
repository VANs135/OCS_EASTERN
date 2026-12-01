extends RefCounted

## TTW S09 基洛沃格勒装甲防御 — 原生对局命令入口。
## 初设走本剧本 deployment.gd；首回合只接规定天气（p.62），之后交给 kirovograd_turn.gd。
## 补给之后、战斗与终局尚未迁入，仍由回合骨架明确拒绝。

const CommandLog := preload("res://scripts/core/command_log.gd")
const Deployment := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/deployment.gd")
const Turn := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/kirovograd_turn.gd")
const Result := preload("res://scripts/core/result.gd")


static func submit(record: Dictionary, seat: String, command: Dictionary, data: Dictionary) -> Dictionary:
	return CommandLog.accept_command(record, seat, command, _apply.bind(data))


static func _apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if str(state.get("kind", "")) == "setup":
		return Deployment.apply_action(state, actor, action, data)
	if str(action.get("type", "")) == "determine-campaign-weather":
		return _determine_weather(state, actor)
	return Turn.apply(state, actor, action, data)


static func _determine_weather(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "pre-turn" or str(cursor.get("segment", "")) != "weather":
		return Result.failure("weather_window", "当前不在首回合天气步骤")
	var opening: Dictionary = state.get("opening", {})
	var first := str(opening.get("first", "soviet"))
	if actor != first:
		return Result.failure("wrong_actor", "请由先手方确定天气")
	var preset: Variant = opening.get("weather")
	if not preset is Dictionary:
		return Result.failure("missing_weather", "09 数据包缺少规定天气")
	state["weather"] = (preset as Dictionary).duplicate(true)
	state["cursor"] = {"phase": "aircraft-refit", "phasing": first, "first": first}
	return Result.success(state)
