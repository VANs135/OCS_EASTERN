extends RefCounted

## OCS 8.0/8.1 — 突袭：3 MP、相邻、进格成本 ≤3（公路/桥梁不降成本）、攻方资格与同堆出发、
## 只在移动段宣告、不给进击标记、攻方选项撤退即结束移动、守退/被灭全体进入。
## 真实数据验宣告与入口；结算分支用合成战斗记录驱动。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperOverrun := preload("res://works/third-winter/rules/dnieper_overrun.gd")
const DnieperCombat := preload("res://works/third-winter/rules/dnieper_combat.gd")
const DnieperCombatLosses := preload("res://works/third-winter/rules/dnieper_combat_losses.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")
const DnieperMenu := preload("res://scripts/view/dnieper_menu.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_check_entry_cost(expect)
	_check_synthetic_checks(expect)
	_check_resolution(expect)
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 突袭数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_declare(ctx, data)
	_check_menu(ctx, data)


## 8.1b/8.1c：进格成本合并格与格边，公路/桥梁不得把成本降下来。
static func _check_entry_cost(expect: Callable) -> void:
	var woods := {"edges": {"a|b": {"road": "road"}},
		"terrains": {"a": ["Open"], "b": ["Forest"]}}
	expect.call(_same(DnieperOverrun.entry_cost(woods, "a", "b", "truck", "dry"), 4.0),
		"8.1c：突袭进格不用公路降成本（森林轮式仍为 4）")
	var mountain := {"edges": {"a|b": {}}, "terrains": {"a": ["Open"], "b": ["Mountain"]}}
	expect.call(str(DnieperOverrun.entry_cost(mountain, "a", "b", "leg", "dry")) == "all",
		"8.1b：地形 All 不能突袭")
	var bridge := {"edges": {"a|b": {"river": "major", "bridge": true}},
		"terrains": {"a": ["Open"], "b": ["Open"]}}
	expect.call(str(DnieperOverrun.entry_cost(bridge, "a", "b", "leg", "dry")) == "all",
		"8.1c：桥梁不能让腿式无视主要河流")
	var open := {"edges": {"a|b": {}}, "terrains": {"a": ["Open"], "b": ["Open"]}}
	expect.call(_same(DnieperOverrun.entry_cost(open, "a", "b", "leg", "dry"), 1.0),
		"8.1b：开阔地突袭进格成本为 1")


## 宣告前校验：资格、同堆出发、已动、移动力、模式、相位。
static func _check_synthetic_checks(expect: Callable) -> void:
	var data := _data(false)
	var state := _state("movement")
	var ok := DnieperOverrun.check(state, "soviet", {"attackers": ["a1"], "target": "x1"}, data)
	expect.call(ok.ok, ok.get("errorMessage", "合法突袭可通过校验"))
	var wrong_side := DnieperOverrun.check(state, "axis", {"attackers": ["a1"], "target": "x1"}, data)
	expect.call(not wrong_side.ok and wrong_side.errorCode == "overrun_phase",
		"8.0：非行动方不能在移动段突袭")
	var far := DnieperOverrun.check(state, "soviet", {"attackers": ["a1"], "target": "x9"}, data)
	expect.call(not far.ok and far.errorCode == "overrun_target", "8.1d：只能突袭相邻一格")
	var empty_target := _state("movement")
	empty_target.opening.units.erase("d1")
	var no_defender := DnieperOverrun.check(empty_target, "soviet",
		{"attackers": ["a1"], "target": "x1"}, data)
	expect.call(not no_defender.ok and no_defender.errorCode == "overrun_target",
		"8.0：目标格须有敌战斗单位")
	var moved := _state("movement")
	moved.groundMovement.moved = ["a1"]
	var spent := DnieperOverrun.check(moved, "soviet", {"attackers": ["a1"], "target": "x1"}, data)
	expect.call(not spent.ok and spent.errorCode == "overrun_moved",
		"8.1a：本阶段已动的单位不能再突袭")
	var weak := _state("movement")
	weak.opening.units.a1.allowance = 2
	weak.opening.units.a1.definition = ""
	var low_mp := DnieperOverrun.check(weak, "soviet", {"attackers": ["a1"], "target": "x1"}, data)
	expect.call(not low_mp.ok and low_mp.errorCode == "overrun_mp",
		"8.1a：不足 3 MP 不能突袭")
	var split := _state("movement")
	split.opening.units.a2 = {"side": "soviet", "combat": true, "attackCapable": true,
		"allowance": 4, "mobility": "leg", "definition": "def", "hex": "x0",
		"printedRe": 2, "currentRe": 2, "stepsLost": 0, "printedSteps": 2, "actionRating": 2,
		"kind": "land", "mode": "combat"}
	split.groundMovement.origins.a2 = "x8"
	var not_started := DnieperOverrun.check(split, "soviet",
		{"attackers": ["a1", "a2"], "target": "x1"}, data)
	expect.call(not not_started.ok and not_started.errorCode == "overrun_stack_start",
		"8.1：只有本阶段开始时就同堆的单位可以一起突袭")
	var strat := _state("movement")
	strat.opening.units.a1.mode = "strat"
	var strategic := DnieperOverrun.check(strat, "soviet",
		{"attackers": ["a1"], "target": "x1"}, data)
	expect.call(not strategic.ok and strategic.errorCode == "overrun_mode",
		"8.1：战略模式不能突袭")
	var cost := _state("movement")
	cost.opening.units.a1.mobility = "truck"
	cost.opening.units.a1.definition = "truck"
	cost.opening.units.a1.fueled = true
	var forest := _data(true)
	var too_high := DnieperOverrun.check(cost, "soviet",
		{"attackers": ["a1"], "target": "x1"}, forest)
	expect.call(not too_high.ok and too_high.errorCode == "overrun_entry",
		"8.1b：进格成本高于 3 MP 不能突袭")


## 结算：不给进击标记、守退/被灭全体进入、攻方选项撤退即结束移动。
static func _check_resolution(expect: Callable) -> void:
	var data := _data(false)
	var exploit := _overrun_combat(_state("combat"), {"loss": 0, "option": 0, "exploit": 1},
		{"loss": 0, "option": 0})
	var resolved := DnieperCombat.apply(exploit, "soviet",
		{"type": "resolve-campaign-combat", "lossOrder": [], "optionLosses": 0}, data)
	expect.call(resolved.ok, resolved.get("errorMessage", "突袭攻方结果可结算"))
	if resolved.ok:
		expect.call(resolved.value.opening.units.a1.get("exploit", false) != true,
			"8.1e：突袭永不给进击标记")
	var destroyed := _overrun_combat(_state("movement"), {"loss": 0, "option": 0},
		{"loss": 1, "option": 0})
	var attacker_done := DnieperCombat.apply(destroyed, "soviet",
		{"type": "resolve-campaign-combat", "lossOrder": [], "optionLosses": 0}, data)
	expect.call(attacker_done.ok, attacker_done.get("errorMessage", "守方被灭前先结算攻方"))
	if attacker_done.ok:
		var defender_done := DnieperCombat.apply(attacker_done.value, "axis",
			{"type": "settle-campaign-combat-defender", "lossOrder": ["d1"], "optionLosses": 0}, data)
		expect.call(defender_done.ok, defender_done.get("errorMessage", "守方被灭可结算"))
		if defender_done.ok:
			expect.call(str(defender_done.value.opening.units.a1.hex) == "x1",
				"8.0：守方被灭时攻击单位必须全体进入")
			expect.call(defender_done.value.get("combat") == null, "8.0：突袭结算后清空窗口")
			expect.call(str(defender_done.value.opening.hexControl.get("x1", "")) == "soviet",
				"8.0：突袭进格后夺取控制")
	var retreating := _overrun_combat(_state("movement"), {"loss": 0, "option": 0},
		{"loss": 0, "option": 1})
	var atk2 := DnieperCombat.apply(retreating, "soviet",
		{"type": "resolve-campaign-combat", "lossOrder": [], "optionLosses": 0}, data)
	expect.call(atk2.ok, atk2.get("errorMessage", "守方撤退前先结算攻方"))
	if atk2.ok:
		var def2 := DnieperCombat.apply(atk2.value, "axis",
			{"type": "settle-campaign-combat-defender", "lossOrder": [], "optionLosses": 0}, data)
		expect.call(def2.ok, def2.get("errorMessage", "守方选项撤退可结算"))
		if def2.ok:
			expect.call(str(def2.value.opening.units.d1.hex) == "x2", "8.0：守方撤退一格")
			expect.call(str(def2.value.opening.units.a1.hex) == "x1",
				"8.0：守方撤退时攻击单位必须全体进入")
	var attacker_retreat := _overrun_combat(_state("movement"), {"loss": 0, "option": 1},
		{"loss": 0, "option": 0})
	var atk3 := DnieperCombat.apply(attacker_retreat, "soviet",
		{"type": "resolve-campaign-combat", "lossOrder": [], "optionLosses": 0}, data)
	expect.call(atk3.ok, atk3.get("errorMessage", "攻方选项撤退可结算"))
	if atk3.ok:
		expect.call(bool(atk3.value.combat.get("attackerRetreated", false)),
			"8.1f：攻方以选项撤退后记录移动结束")
		var def3 := DnieperCombat.apply(atk3.value, "axis",
			{"type": "settle-campaign-combat-defender", "lossOrder": [], "optionLosses": 0}, data)
		expect.call(def3.ok, def3.get("errorMessage", "攻方撤退后守方结果可结算"))
		if def3.ok:
			expect.call(str(def3.value.opening.units.a1.hex) != "x1",
				"8.1f：攻方撤退后不得进入目标格")


## 真实盘面：宣告成功并记账；非行动方/已动/成本不足由 check 拦截。
static func _check_declare(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var record := _record(data)
	var candidate := _find_overrun(record.state, data)
	expect.call(not candidate.is_empty(), "开局盘面存在合法突袭组合")
	if candidate.is_empty():
		return
	var supply := {"source": {"kind": "dump", "hex": str(candidate.dump)}}
	var action := {"type": "declare-campaign-overrun", "attackers": candidate.attackers,
		"target": str(candidate.target), "supply": supply}
	var wrong := _submit(record, data, "axis", action)
	expect.call(not wrong.ok and wrong.errorCode == "overrun_phase",
		"8.0：非行动方不能宣告突袭")
	var before := int(record.state.supplyDumps.soviet.get(str(candidate.dump), 0))
	var declared := _submit(record, data, "soviet", action)
	expect.call(declared.ok, declared.get("errorMessage", "突袭可宣告"))
	if not declared.ok:
		return
	record = declared.value.record
	expect.call(record.state.get("combat") != null \
		and bool(record.state.combat.get("overrun", false)), "8.0：突袭进入战斗结算窗口")
	expect.call((record.state.groundMovement.get("moved", []) as Array).has(str(candidate.attackers[0])),
		"8.1a：突袭后攻击单位标记本阶段已动")
	expect.call(not (record.state.get("combatTargets", []) as Array).has(str(candidate.target)),
		"8.1d：突袭不占用战斗阶段的攻击记录")
	expect.call(int(record.state.supplyDumps.soviet.get(str(candidate.dump), 0)) < before,
		"8.0：突袭按普通战斗支付攻方补给")


static func _check_menu(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var record := _record(data)
	var candidate := _find_overrun(record.state, data)
	if candidate.is_empty():
		return
	var rows := DnieperMenu.build(record.state,
		{"unitIds": candidate.attackers, "unitId": str(candidate.attackers[0])},
		data, "soviet", str(candidate.target), "", int(record.revision))
	var found := false
	for row: Dictionary in rows:
		for action: Dictionary in row.get("actions", []):
			if str(action.get("type", "")) == "declare-campaign-overrun":
				found = true
	expect.call(found, "8.0：移动段右键敌格提供突袭入口")


static func _overrun_combat(state: Dictionary, attacker_roll: Dictionary,
		defender_roll: Dictionary) -> Dictionary:
	state.lateTurnSegment = "movement"
	state.combat = {"target": "x1", "attacker": "soviet", "defender": "axis",
		"attackers": ["a1"], "defenders": ["d1"], "step": "attacker-result",
		"attackerLeader": "a1", "defenderLeader": "d1", "terrain": "Open",
		"overrun": true, "heldAtStart": {"soviet": ["x0"], "axis": ["x1"]},
		"attackerOrigins": ["x0"], "attackerRetreated": false, "defenderMayIgnore": false,
		"roll": {"attacker": attacker_roll, "defender": defender_roll,
			"disorganize": false, "exploit": null}}
	return state


static func _state(phase: String) -> Dictionary:
	var state := {"opening": {"units": {
		"a1": {"side": "soviet", "combat": true, "attackCapable": true, "allowance": 4,
			"mobility": "leg", "definition": "def", "hex": "x0", "printedRe": 2, "currentRe": 2,
			"stepsLost": 0, "printedSteps": 2, "actionRating": 3, "kind": "land", "mode": "combat"},
		"d1": {"side": "axis", "combat": true, "allowance": 3, "mobility": "leg",
			"definition": "def", "hex": "x1", "printedRe": 1, "currentRe": 1, "stepsLost": 0,
			"printedSteps": 1, "actionRating": 1, "kind": "land", "mode": "combat"}},
		"hexControl": {"x0": "soviet", "x1": "axis"}},
		"cursor": {"phase": phase, "phasing": "soviet", "first": "soviet"},
		"movementSegment": "movement", "lateTurnSegment": "movement",
		"weather": {"ground": "dry", "flight": "normal"}, "rng": {},
		"groundMovement": {"moved": [], "zocLocks": [],
			"origins": {"a1": "x0", "d1": "x1"}},
		"supplyDumps": {"soviet": {"x0": 10}, "axis": {"x1": 10}}}
	if phase == "combat":
		state.erase("movementSegment")
		state.lateTurnSegment = "ground-combat"
	return state


static func _data(forest: bool) -> Dictionary:
	var target := ["Forest"] if forest else ["Open"]
	return {"view": {"mapGraph": {
		"neighbors": {"x0": ["x1", "x3"], "x1": ["x0", "x2"], "x2": ["x1"], "x3": ["x0"]},
		"terrains": {"x0": ["Open"], "x1": target, "x2": ["Open"], "x3": ["Open"]},
		"edges": {"x0|x1": {}, "x1|x2": {}, "x0|x3": {}}},
		"catalog": {"definitions": {"def": {"name": "Test", "side": "soviet",
			"moveProfile": {"mobility": "leg", "allowance": 4},
			"moveFaceProfile": {"mobility": "leg", "allowance": 4}}}}},
		"view_supplySources": {}}


static func _record(data: Dictionary) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 9.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.lateTurnSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	var origins := {}
	for id: String in record.state.opening.units:
		var unit: Dictionary = record.state.opening.units[id]
		if str(unit.get("hex", "")) != "":
			origins[id] = str(unit.hex)
	record.state.groundMovement = {"moved": [], "zocLocks": [], "origins": origins}
	return record


## 找：本方攻方 → 相邻敌战斗格 → 进格成本 ≤3 → 攻方补给堆付得起。
static func _find_overrun(state: Dictionary, data: Dictionary) -> Dictionary:
	var units: Dictionary = state.opening.units
	var graph: Dictionary = data.view.mapGraph
	var by_hex := _units_by_hex(units)
	var network := DnieperSupply.network_for(state, data, "soviet")
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != "soviet" or unit.get("attackCapable") != true:
			continue
		if str(unit.get("mobility", "leg")) != "leg" and unit.get("fueled") != true:
			continue
		if int(unit.get("allowance", 0)) < 3:
			continue
		var origin := str(unit.get("hex", ""))
		if origin == "":
			continue
		for raw: Variant in graph.neighbors.get(origin, []):
			var target := str(raw)
			var defenders := []
			for other: String in by_hex.get(target, []):
				if str(units[other].get("side", "")) == "axis" and units[other].get("combat") == true:
					defenders.append(other)
			if defenders.is_empty():
				continue
			var cost: Variant = DnieperOverrun.entry_cost(graph, origin, target,
				str(unit.get("mobility", "leg")), "dry")
			if not (cost is int or cost is float) or float(cost) > 3.0:
				continue
			var steps := DnieperCombatLosses.remaining(unit)
			for dump_hex: String in state.get("supplyDumps", {}).get("soviet", {}):
				if int(state.supplyDumps.soviet[dump_hex]) < steps:
					continue
				if not network.can_use_dump(origin, dump_hex, str(unit.get("mobility", "leg"))):
					continue
				return {"attackers": [id], "target": target, "dump": dump_hex}
	return {}


static func _units_by_hex(units: Dictionary) -> Dictionary:
	var result := {}
	for id: String in units:
		var hex := str(units[id].get("hex", ""))
		if hex == "":
			continue
		if not result.has(hex):
			result[hex] = []
		result[hex].append(id)
	return result


static func _same(value: Variant, expected: float) -> bool:
	return (value is int or value is float) and is_equal_approx(float(value), expected)


static func _submit(record: Dictionary, data: Dictionary, seat: String, action: Dictionary) -> Dictionary:
	return DnieperCampaign.submit(record, seat, {"id": "overrun-%d-%s"
		% [int(record.revision), str(action.type)], "expectedRevision": int(record.revision),
		"action": action}, data)
