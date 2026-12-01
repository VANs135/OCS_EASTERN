extends RefCounted

## TTW 3.3d-B：守势炮击接进战斗序列；缺 frontBoundaries/assignedArmyHqs 时保持 D0。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperCombat := preload("res://works/third-winter/rules/dnieper_combat.gd")
const DnieperPosture := preload("res://works/third-winter/rules/dnieper_posture.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")
const DnieperCombatLosses := preload("res://works/third-winter/rules/dnieper_combat_losses.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 姿态数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_plan(expect, data)
	_sequence(expect, data)


static func _plan(expect: Callable, data: Dictionary) -> void:
	var facts := {"withinFrontBoundary": true, "traceFromAssignedArmyHq": true,
		"armyHqInCommandRadius": true, "posture": "regrouping"}
	var state := {"turn": 1, "opening": {"units": {
		"def": {"side": "soviet", "combat": true, "hex": "D59.29"}}}}
	expect.call(DnieperPosture.plan_defensive_barrages(state, data, "axis",
		["def"], ["def"]).is_empty(), "无姿态数据时守势炮击计划为空（D0）")
	var forged: Dictionary = data.duplicate(true)
	forged.view.scenario["postureFacts"] = {"D59.29": facts}
	expect.call(DnieperPosture.defender_eligible(state, forged, ["def"]),
		"postureFacts 四条件齐备时守方合格")
	var planned := DnieperPosture.plan_defensive_barrages(state, forged, "axis",
		["def"], ["def"])
	expect.call(planned.size() == 1, "每个攻击堆生成一次守势炮击")
	if planned.size() == 1:
		var item: Dictionary = planned[0]
		expect.call(str(item.get("target", "")) == "D59.29", "炮击目标是攻击堆所在格")
		expect.call(str(item.get("column", "")) == "12-16" and int(item.get("shifts", -1)) == 0,
			"固定 12-16 栏、无修正")
		expect.call(int(item.get("supplyCost", -1)) == 0
			and item.get("requiresArtillery") == false, "不付补给、不需炮兵射程")
		expect.call(str(item.get("timing", "")) == "after-combat-sequence-step-2",
			"时点在第 2 步后")
	expect.call(DnieperPosture.plan_defensive_barrages(state, forged, "soviet",
		["def"], ["def"]).is_empty(), "只有轴心进攻才触发守势炮击")


static func _sequence(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	var encounter := _find_axis_combat(record.state, data)
	expect.call(not encounter.is_empty(), "开局盘面存在轴心可攻击的苏军组合")
	if encounter.is_empty():
		return
	var supply := _axis_supply(record.state, data, encounter.attackers)
	var action := {"type": "declare-campaign-combat", "target": str(encounter.target),
		"attackers": encounter.attackers, "supply": supply}
	var baseline := DnieperCombat._declare_combat(record.state.duplicate(true), "axis", action, data)
	expect.call(baseline.ok, baseline.get("errorMessage", "无姿态数据时战斗照常宣告"))
	if baseline.ok:
		expect.call(not baseline.value.combat.has("defensiveBarrages"),
			"缺数据时不写入守势炮击（盘面不变）")

	var forged: Dictionary = data.duplicate(true)
	var target := str(encounter.target)
	forged.view.scenario["frontBoundaries"] = [{"turn": 1, "frontId": "test-front",
		"hexOwnership": {target: "test-front"}, "effectiveFromTurn": 1, "fixedUntilTurn": 9}]
	forged.view.scenario["assignedArmyHqs"] = [{"turn": 1, "armyHqUnitId": "test-hq",
		"frontId": "test-front", "assignedFromTurn": 1, "fixedUntilTurn": 9}]
	forged.view.scenario["postureFacts"] = {target: {"withinFrontBoundary": true,
		"traceFromAssignedArmyHq": true, "armyHqInCommandRadius": true, "posture": "regrouping"}}
	var hooked := DnieperCombat._declare_combat(record.state.duplicate(true), "axis", action, forged)
	expect.call(hooked.ok, hooked.get("errorMessage", "有姿态数据时战斗仍可宣告"))
	if hooked.ok:
		var combat: Dictionary = hooked.value.combat
		expect.call(int(combat.get("sequenceStep", 0)) == 2, "守势炮击挂在第 2 步后")
		var barrages: Array = combat.get("defensiveBarrages", [])
		expect.call(barrages.size() == _unique_origins(record.state, encounter.attackers).size(),
			"每个攻击堆记录一次")
		expect.call(not barrages.is_empty() and str(barrages[0].get("column", "")) == "12-16",
			"战斗序列记录 12-16 栏")

	var offensive: Dictionary = forged.duplicate(true)
	offensive.view.scenario["postureFacts"] = {target: {"withinFrontBoundary": true,
		"traceFromAssignedArmyHq": true, "armyHqInCommandRadius": true, "posture": "offensive"}}
	var quiet := DnieperCombat._declare_combat(record.state.duplicate(true), "axis", action, offensive)
	expect.call(quiet.ok and not quiet.value.combat.has("defensiveBarrages"),
		"Offensive Posture 不触发守势炮击")


static func _record(data: Dictionary) -> Dictionary:
	var record: Dictionary = DnieperCampaign.create_record(data.opening, 9.0).value
	record.state.cursor = {"first": "axis", "phasing": "axis", "phase": "combat"}
	record.state.lateTurnSegment = "ground-combat"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


static func _find_axis_combat(state: Dictionary, data: Dictionary) -> Dictionary:
	var units: Dictionary = state.opening.units
	var neighbors: Dictionary = data.view.mapGraph.neighbors
	var by_hex := _units_by_hex(units)
	for target: String in by_hex:
		var defenders := []
		for id: String in by_hex[target]:
			if str(units[id].get("side", "")) == "soviet" and units[id].get("combat") == true:
				defenders.append(id)
		if defenders.is_empty():
			continue
		var attackers := []
		for near: String in neighbors.get(target, []):
			for id: String in by_hex.get(near, []):
				var unit: Dictionary = units[id]
				if str(unit.get("side", "")) == "axis" and unit.get("attackCapable") == true \
						and not unit.has("reserve") and str(unit.get("mode", "")) != "strat":
					attackers.append(id)
		if attackers.is_empty():
			continue
		if _axis_supply(state, data, attackers).is_empty():
			continue
		return {"target": target, "attackers": attackers}
	return {}


static func _axis_supply(state: Dictionary, data: Dictionary, attackers: Array) -> Dictionary:
	var network := DnieperSupply.network_for(state, data, "axis")
	var cost := 0
	for id: String in attackers:
		cost += DnieperCombatLosses.remaining(state.opening.units[id])
	for hex: String in state.get("supplyDumps", {}).get("axis", {}):
		if int(state.supplyDumps.axis[hex]) < cost:
			continue
		var traceable := true
		for id: String in attackers:
			var unit: Dictionary = state.opening.units[id]
			if not network.can_use_dump(str(unit.hex), hex, str(unit.get("mobility", "leg"))):
				traceable = false
				break
		if traceable:
			return {"source": {"kind": "dump", "hex": hex}}
	return {}


static func _units_by_hex(units: Dictionary) -> Dictionary:
	var result := {}
	for id: String in units:
		var hex := str(units[id].get("hex", ""))
		if hex == "":
			continue
		if not result.has(hex):
			result[hex] = []
		(result[hex] as Array).append(id)
	return result


static func _unique_origins(state: Dictionary, ids: Array) -> Array:
	var result := []
	for id: String in ids:
		var hex := str(state.opening.units[id].get("hex", ""))
		if not result.has(hex):
			result.append(hex)
	return result
