extends RefCounted

## 阶段起点占位（src/match/scorpion-phase-occupancy.ts）。
## 空投成功表用进入阶段时的友方占位；阶段内一旦有移动/空军/战斗/历史事件，就不能再临时补拍。
## 这里只读盘面，供 Airdrop.prepare 与后续阶段快照共用。

const ReinforcementBoard := preload("res://works/third-winter/rules/reinforcement_board.gd")


static func current(state: Dictionary) -> Dictionary:
	var occupied: Dictionary = ReinforcementBoard.occupancy(state, {})
	var cursor: Dictionary = state.get("cursor", {})
	return {
		"turn": int(cursor.get("turn", 0)),
		"phasing": str(cursor.get("phasing", "")),
		"phase": str(cursor.get("phase", "")),
		"occupied": {
			"axis": (occupied.get("axis", {}) as Dictionary).keys(),
			"soviet": (occupied.get("soviet", {}) as Dictionary).keys(),
		},
	}


static func in_phase(cursor: Dictionary, stamp: Dictionary) -> bool:
	return int(stamp.get("turn", -1)) == int(cursor.get("turn", -2)) \
		and str(stamp.get("phasing", "")) == str(cursor.get("phasing", "")) \
		and str(stamp.get("phase", "")) == str(cursor.get("phase", ""))


## scorpionKnownPhaseOccupancy：有本阶段快照就用快照；否则只在本阶段尚未发生动作时补拍。
static func known(state: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	var stored: Variant = state.get("phaseOccupancy")
	if stored is Dictionary and in_phase(cursor, stored):
		return stored
	if not (state.get("moved", []) as Array).is_empty() \
			or state.get("airMission") is Dictionary \
			or state.get("combat") is Dictionary:
		return {}
	for report: Dictionary in (state.get("airHistory", []) as Array):
		if in_phase(cursor, report):
			return {}
	return current(state)
