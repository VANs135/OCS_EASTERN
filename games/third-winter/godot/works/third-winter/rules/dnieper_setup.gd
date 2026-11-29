extends RefCounted

## 剧本 01 初设：双方在进入回合循环前自行放置预备标记（OCS 5.7 / 3.x 初设；
## TTW 剧本 1 Set-Up：预备标记 苏军 10 / 轴心 8）。初设独立于回合循环，
## 双方各自完成后进入回合前天气判定。

const Result := preload("res://scripts/core/result.gd")

const TYPE_MARK := "mark-campaign-reserve"
const TYPE_UNMARK := "unmark-campaign-reserve"
const TYPE_END := "complete-campaign-setup"
const SIDES := ["axis", "soviet"]


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "setup":
		return Result.failure("campaign_setup_closed", "初设已经结束")
	var kind := str(action.get("type", ""))
	match kind:
		TYPE_MARK:
			return _mark(state, actor, action, data)
		TYPE_UNMARK:
			return _unmark(state, actor, action)
		TYPE_END:
			return _complete(state, actor, action)
		_:
			return Result.failure("campaign_action_unavailable", "这项初设操作尚未迁移")


static func marker_limit(data: Dictionary, side: String) -> int:
	var scenario_value: Variant = data.get("view", {}).get("scenario")
	var scenario: Dictionary = scenario_value if scenario_value is Dictionary else {}
	var limits_value: Variant = scenario.get("reserveMarkers")
	var limits: Dictionary = limits_value if limits_value is Dictionary else {}
	return int(limits.get(side, 8))


static func reserve_hexes(units: Dictionary, side: String) -> Dictionary:
	var hexes := {}
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) == side and unit.has("reserve"):
			hexes[str(unit.get("hex", ""))] = true
	return hexes


## 初设预备的合格性：本方地面战斗算子、未 DG、不与敌方攻击能力单位相邻（OCS 3.x 初设）。
static func reserve_check(state: Dictionary, side: String, unit_id: String, data: Dictionary) -> Dictionary:
	if not (side in SIDES):
		return {"ok": false, "errorCode": "campaign_setup_side", "message": "无法识别阵营"}
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side:
		return {"ok": false, "errorCode": "campaign_setup_unit", "message": "请选择本方的地面算子"}
	if unit.get("combat") != true or not (str(unit.get("kind", "")) in ["land", "hq"]):
		return {"ok": false, "errorCode": "campaign_setup_unit", "message": "只有地面战斗算子可以进入预备"}
	if unit.get("disorganized", false) == true:
		return {"ok": false, "errorCode": "campaign_setup_dg", "message": "混乱算子不能进入预备"}
	if str(unit.get("hex", "")) == "":
		return {"ok": false, "errorCode": "campaign_setup_unit", "message": "只有在盘面上的算子可以进入预备"}
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var adjacent_enemy := false
	for raw: Variant in neighbors.get(str(unit.hex), []):
		var hex := str(raw)
		for other_id: String in units:
			var other: Dictionary = units[other_id]
			if str(other.get("side", "")) == side or str(other.get("hex", "")) != hex:
				continue
			if other.get("combat") == true and str(other.get("kind", "")) in ["land", "hq"]:
				adjacent_enemy = true
				break
		if adjacent_enemy:
			break
	if adjacent_enemy:
		return {"ok": false, "errorCode": "campaign_setup_contact",
			"message": "与敌方攻击能力单位相邻的算子不能在初设进入预备"}
	return {"ok": true}


static func _mark(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var side := str(action.get("side", actor))
	var unit_id := str(action.get("unitId", ""))
	var checked := reserve_check(state, side, unit_id, data)
	if not bool(checked.get("ok", false)):
		return Result.failure(str(checked.get("errorCode", "campaign_setup_unit")),
			str(checked.get("message", "预备放置不合法")))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	if units[unit_id].has("reserve"):
		return Result.success(state.duplicate(true))
	if reserve_hexes(units, side).size() >= marker_limit(data, side):
		return Result.failure("campaign_setup_reserve_limit",
			"本方预备标记已用完（%d）" % marker_limit(data, side))
	var next: Dictionary = state.duplicate(true)
	next.opening.units[unit_id]["reserve"] = true
	return Result.success(next)


static func _unmark(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
	var side := str(action.get("side", actor))
	var unit_id := str(action.get("unitId", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side or not unit.has("reserve"):
		return Result.failure("campaign_setup_reserve", "请选择本方处于预备的算子")
	var next: Dictionary = state.duplicate(true)
	next.opening.units[unit_id].erase("reserve")
	return Result.success(next)


static func _complete(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
	var side := str(action.get("side", actor))
	if not (side in SIDES):
		return Result.failure("campaign_setup_side", "无法识别阵营")
	var next: Dictionary = state.duplicate(true)
	var done_value: Variant = next.get("setup", {}).get("done")
	var done: Dictionary = done_value if done_value is Dictionary else {"axis": false, "soviet": false}
	done[side] = true
	next["setup"] = {"done": done}
	if bool(done.get("axis", false)) and bool(done.get("soviet", false)):
		var first := str(next.get("opening", {}).get("first", "soviet"))
		next.cursor = {"first": first, "phasing": first, "phase": "pre-turn", "segment": "weather"}
	return Result.success(next)
