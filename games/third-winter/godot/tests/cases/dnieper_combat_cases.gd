extends RefCounted

## 剧本 01 战斗阶段：射击段地面炮击、ground-combat 地面战斗、损失落账与收口进进击。
## 从 DnieperCampaign.submit 真实入口驱动；选择开局盘面上实际存在的合法组合，不写死算子。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Crt := preload("res://scripts/rules/series/crt.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperCombat := preload("res://works/third-winter/rules/dnieper_combat.gd")
const DnieperCombatLosses := preload("res://works/third-winter/rules/dnieper_combat_losses.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 战斗数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_losses(expect, data)
	_check_retreat(ctx, data)
	expect.call(DnieperCombat._barrage_shifts(1.0, "open", 0, false) \
		== DnieperCombat._barrage_shifts(1.0, "open", 0, true) - 3,
		"无观察员炮击按 -3 列（10.0b）")

	var record := _record(data)
	var wrong := _submit(record, data, "axis", {"type": "complete-campaign-late-segment",
		"segment": "ground-combat"})
	expect.call(not wrong.ok and wrong.errorCode == "campaign_segment_wrong_side",
		"非行动方不能推进射击段")

	var barrage := _find_barrage(record.state, data)
	expect.call(not barrage.is_empty(), "开局盘面存在可付费用的炮击组合")
	if not barrage.is_empty():
		record.state.opening.units[str(barrage.unitId)]["reserve"] = true
		var reserve_fire := _submit(record, data, "soviet", {"type": "declare-campaign-barrage",
			"target": str(barrage.target), "batteries": [{"unitId": str(barrage.unitId), "re": 1}],
			"supply": {"kind": "direct", "source": {"kind": "dump", "hex": str(barrage.dump)},
				"payments": [{"source": {"kind": "dump", "hex": str(barrage.dump)},
					"tokens": int(barrage.cost)}]}})
		expect.call(not reserve_fire.ok and reserve_fire.errorCode == "barrage_reserve",
			"预备炮兵不能炮击（5.7）")
		record.state.opening.units[str(barrage.unitId)].erase("reserve")
		var declared := _submit(record, data, "soviet", {"type": "declare-campaign-barrage",
			"target": str(barrage.target), "batteries": [{"unitId": str(barrage.unitId), "re": 1}],
			"supply": {"kind": "direct", "source": {"kind": "dump", "hex": str(barrage.dump)},
				"payments": [{"source": {"kind": "dump", "hex": str(barrage.dump)},
					"tokens": int(barrage.cost)}]}})
		expect.call(declared.ok, declared.get("errorMessage", "炮击可宣告"))
		if declared.ok:
			record = declared.value.record
			expect.call(record.state.get("barrage") != null, "炮击进入待结算窗口")
			expect.call(int(record.state.supplyDumps.soviet.get(str(barrage.dump), 0)) \
				== int(barrage.tokens) - int(barrage.cost), "炮击费用从补给堆扣除")
			var terrain := str((data.view.mapGraph.terrains[str(barrage.target)] as Array)[0])
			var rolled := _submit(record, data, "axis", {"type": "choose-campaign-barrage-terrain",
				"terrain": terrain})
			expect.call(rolled.ok, rolled.get("errorMessage", "被炮击方选择地形"))
			if rolled.ok:
				record = rolled.value.record
				if record.state.get("barrage") != null:
					var due := int(record.state.barrage.get("lossesDue", 0))
					var allocation := _spread_allocation(record, due,
						record.state.barrage.get("target", ""), "axis")
					var assigned := _submit(record, data, "axis", {"type": "assign-campaign-barrage-loss",
						"allocation": allocation})
					expect.call(assigned.ok, assigned.get("errorMessage", "炮击损失可分配"))
					if assigned.ok:
						record = assigned.value.record
				expect.call(record.state.get("barrage") == null, "炮击结算后清空窗口")
				expect.call((record.state.get("barrageHistory", []) as Array).size() > 0,
					"炮击写入本阶段历史")

	var late := _submit(record, data, "soviet", {"type": "complete-campaign-late-segment",
		"segment": "ground-combat"})
	expect.call(late.ok, late.get("errorMessage", "射击段可结束进入地面战斗"))
	if not late.ok:
		return
	record = late.value.record
	expect.call(str(record.state.lateTurnSegment) == "ground-combat", "lateTurnSegment 置 ground-combat")

	var encounter := _find_combat(record.state, data)
	expect.call(not encounter.is_empty(), "开局盘面存在相邻可攻击组合")
	if not encounter.is_empty():
		var supply := _combat_supply(record.state, data, encounter.attackers)
		record.state.opening.units[str(encounter.attackers[0])]["reserve"] = true
		var reserve_denied := _submit(record, data, "soviet", {"type": "declare-campaign-combat",
			"target": str(encounter.target), "attackers": encounter.attackers, "supply": supply})
		expect.call(not reserve_denied.ok and reserve_denied.errorCode == "combat_reserve",
			"预备单位不能攻击（5.7）")
		record.state.opening.units[str(encounter.attackers[0])].erase("reserve")
		var dump_hex := str(supply.get("source", {}).get("hex", ""))
		var tokens_before := int(record.state.get("supplyDumps", {}).get("soviet", {}).get(dump_hex, 0))
		var steps := _total_steps(record.state, encounter.attackers)
		var declared := _submit(record, data, "soviet", {"type": "declare-campaign-combat",
			"target": str(encounter.target), "attackers": encounter.attackers, "supply": supply})
		expect.call(declared.ok, declared.get("errorMessage", "地面战斗可宣告"))
		if declared.ok:
			record = declared.value.record
			expect.call(int(record.state.supplyDumps.soviet.get(dump_hex, 0)) == tokens_before - steps,
				"攻方按 1T/攻击步支付战斗补给")
			expect.call(record.state.combat.get("supply", {}).get("defenderWithheld") != null,
				"战斗记录守方补给状态")
			expect.call(record.state.get("combat") != null, "战斗进入待结算窗口")
			var duplicate := _submit(record, data, "soviet", {"type": "declare-campaign-combat",
				"target": str(encounter.target), "attackers": encounter.attackers, "supply": supply})
			expect.call(not duplicate.ok and duplicate.errorCode == "combat_pending",
				"同一时间只能结算一场战斗")
			var required := mini(int(record.state.combat.roll.attacker.loss) \
				+ int(record.state.combat.roll.attacker.option),
				_total_steps(record.state, record.state.combat.attackers))
			var allocation := _attacker_allocation(record.state, required)
			if required > 0:
				var leader := str(record.state.combat.get("attackerLeader", ""))
				var wrong_allocation := []
				for id: String in record.state.combat.attackers:
					if id == leader:
						continue
					if DnieperCombatLosses.remaining(record.state.opening.units[id]) >= required:
						wrong_allocation = [{"unitId": id, "steps": required}]
						break
				if not wrong_allocation.is_empty():
					var leader_denied := _submit(record, data, "soviet",
						{"type": "resolve-campaign-combat", "allocation": wrong_allocation})
					expect.call(not leader_denied.ok and leader_denied.errorCode == "combat_loss_leader",
						"9.11c：AR 单位必须先吃第一步")
			var resolved := _submit(record, data, "soviet", {"type": "resolve-campaign-combat",
				"allocation": allocation})
			expect.call(resolved.ok, resolved.get("errorMessage", "战斗结果可结算"))
			if resolved.ok:
				record = resolved.value.record
				if record.state.get("combat") != null and str(record.state.combat.step) == "defender-option":
					var option := int(record.state.combat.get("defenderOption", 0))
					var settled := _submit(record, data, "axis",
						{"type": "settle-campaign-combat-defender", "losses": option, "retreat": 0})
					expect.call(settled.ok, settled.get("errorMessage", "守方选项可结算"))
					if settled.ok:
						record = settled.value.record
				if record.state.get("combat") != null and str(record.state.combat.step) == "advance":
					var advanced := _submit(record, data, "soviet", {"type": "advance-campaign-combat"})
					expect.call(advanced.ok, advanced.get("errorMessage", "进击可落地"))
					if advanced.ok:
						record = advanced.value.record
						expect.call(str(record.state.opening.units[str(encounter.attackers[0])].hex) \
							== str(encounter.target), "进击单位进入目标格")
				expect.call(record.state.get("combat") == null, "战斗结算后清空窗口")
				expect.call((record.state.get("combatTargets", []) as Array).has(str(encounter.target)),
					"目标格写入本阶段攻击记录")

	var closed := _submit(record, data, "soviet", {"type": "complete-campaign-combat"})
	expect.call(closed.ok, closed.get("errorMessage", "战斗阶段可收口进进击"))
	if closed.ok:
		record = closed.value.record
		expect.call(str(record.state.cursor.phase) == "exploitation", "战斗收口进入进击阶段")
		expect.call(str(record.state.lateTurnSegment) == "movement", "进击从移动段开始")
		expect.call(not record.state.has("combatTargets"), "战斗收口清空攻击记录")


## OCS 9.12：守方把 o 选项换成撤退，而不是额外步损。
static func _check_retreat(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var record := _record(data)
	record.state.lateTurnSegment = "ground-combat"
	var pair := _find_pair(record.state, data)
	expect.call(not pair.is_empty(), "9.12 找得到守方与相邻攻方")
	if pair.is_empty():
		return
	var defenders: Array = pair.defenders
	var target := str(pair.target)
	var before := str(record.state.opening.units[str(defenders[0])].hex)
	record.state.combat = {"target": target, "attacker": "soviet", "defender": "axis",
		"attackers": pair.attackers, "defenders": defenders, "step": "attacker-result",
		"attackerLeader": str(pair.attackers[0]),
		"defenderLeader": str(defenders[0]), "terrain": "",
		"roll": {"attacker": {"loss": 0, "option": 0}, "defender": {"loss": 0, "option": 2},
			"disorganize": false, "exploit": null}}
	var resolved := _submit(record, data, "soviet", {"type": "resolve-campaign-combat", "allocation": []})
	expect.call(resolved.ok, resolved.get("errorMessage", "守方选项进入待选"))
	if not resolved.ok:
		return
	record = resolved.value.record
	expect.call(record.state.get("combat") != null
		and str(record.state.combat.step) == "defender-option", "基础损失后停在守方选项")
	var retreated := _submit(record, data, "axis",
		{"type": "settle-campaign-combat-defender", "losses": 0, "retreat": 2})
	expect.call(retreated.ok, retreated.get("errorMessage", "守方可选择撤退"))
	if retreated.ok:
		record = retreated.value.record
		expect.call(str(record.state.opening.units[str(defenders[0])].hex) != before,
			"守方按选项撤出目标格")
		expect.call(record.state.get("combat") != null
			and str(record.state.combat.step) == "advance", "撤退后进入进击窗口")


static func _find_pair(state: Dictionary, data: Dictionary) -> Dictionary:
	var units: Dictionary = state.opening.units
	var neighbors: Dictionary = data.view.mapGraph.neighbors
	var by_hex := _units_by_hex(units)
	for target: String in by_hex:
		var defenders := []
		for id: String in by_hex[target]:
			if str(units[id].get("side", "")) == "axis" and units[id].get("combat") == true:
				defenders.append(id)
		if defenders.is_empty():
			continue
		var attackers := []
		for near: String in neighbors.get(target, []):
			for id: String in by_hex.get(near, []):
				if str(units[id].get("side", "")) == "soviet" and units[id].get("attackCapable") == true:
					attackers.append(id)
		if not attackers.is_empty():
			return {"target": target, "attackers": attackers, "defenders": defenders}
	return {}


## 4.6 折算与 HQ 歼灭 VP：直接验损失模块。
static func _check_losses(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	var state: Dictionary = record.state.duplicate(true)
	var multi := ""
	for id: String in state.opening.units:
		var unit: Dictionary = state.opening.units[id]
		if int(unit.get("printedSteps", 1)) >= 2 and int(unit.get("stepsLost", 0)) == 0:
			multi = id
			break
	expect.call(multi != "", "01 数据里有可折算的多步单位")
	if multi != "":
		var applied := DnieperCombatLosses.apply(state, {multi: 1})
		expect.call(applied.ok, applied.get("errorMessage", "多步单位可减一步"))
		if applied.ok:
			var unit: Dictionary = applied.value.opening.units[multi]
			expect.call(int(unit.stepsLost) == 1 \
				and int(unit.currentRe) == int(unit.printedRe) - 1, "4.6 折算：RE 随步损减 1")
	var hq := ""
	for id: String in state.opening.units:
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) == "axis" and str(unit.get("hqKind", "")) == "army":
			hq = id
			break
	expect.call(hq != "", "01 数据里有轴心 Army HQ")
	if hq != "":
		var vp_before := int(state.get("sovietVp", 0))
		var killed := DnieperCombatLosses.apply(state, {hq: int(state.opening.units[hq].printedSteps)})
		expect.call(killed.ok, killed.get("errorMessage", "HQ 可整枚消灭"))
		if killed.ok:
			expect.call(str(killed.value.opening.units[hq].hex) == "", "被消灭 HQ 离开地图")
			expect.call(int(killed.value.sovietVp) == vp_before + 1, "歼灭 Army HQ 记 1 VP")
			expect.call((killed.value.hqRecoveries as Array).size() == 1, "写入 HQ 恢复记录")


static func _record(data: Dictionary) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 9.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "combat"}
	record.state.lateTurnSegment = "shooting"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	record.state["sovietVp"] = 0
	return record


static func _submit(record: Dictionary, data: Dictionary, seat: String, action: Dictionary) -> Dictionary:
	return DnieperCampaign.submit(record, seat, {"id": "combat-%d-%s" % [int(record.revision), str(action.type)],
		"expectedRevision": int(record.revision), "action": action}, data)


## 在开局盘面找：火炮 + 射程内敌格 + 相邻观察员 + 能付初始列费用的具象堆。
static func _find_barrage(state: Dictionary, data: Dictionary) -> Dictionary:
	var table_res := _barrage_table()
	if not table_res.ok:
		return {}
	var table: Dictionary = table_res.value
	var units: Dictionary = state.opening.units
	var definitions: Dictionary = data.view.catalog.definitions
	var neighbors: Dictionary = data.view.mapGraph.neighbors
	var by_hex := _units_by_hex(units)
	var network := DnieperSupply.network_for(state, data, "soviet")
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != "soviet" or unit.get("combat") != true:
			continue
		var face: Dictionary = DnieperCombat._face_stats(unit, definitions)
		var raw_strength: Variant = face.get("barrage")
		if not (raw_strength is int or raw_strength is float):
			continue
		var strength := float(raw_strength)
		var printed_range := int(face.get("range", -1))
		if strength < 1 or printed_range < 0:
			continue
		var printed_re := maxi(1, int(unit.get("printedRe", 1)))
		var volley := strength / float(printed_re)
		var column: int = DnieperCombat._barrage_column(table, roundi(volley))
		if column < 0:
			continue
		var cost := int((table.costs as Array)[column])
		for target: String in by_hex:
			if int(DnieperCombat._distance(neighbors, str(unit.hex), target, printed_range)) > printed_range:
				continue
			var defenders := []
			for other: String in by_hex[target]:
				if str(units[other].get("side", "")) == "axis" and units[other].get("combat") == true:
					defenders.append(other)
			if defenders.is_empty():
				continue
			if not DnieperCombat._has_spotter(state, "soviet", target, neighbors):
				continue
			for dump_hex: String in state.get("supplyDumps", {}).get("soviet", {}):
				var tokens := int(state.supplyDumps.soviet[dump_hex])
				if tokens < cost:
					continue
				if not network.can_use_dump(str(unit.hex), dump_hex, str(unit.get("mobility", "leg"))):
					continue
				return {"unitId": id, "target": target, "dump": dump_hex, "cost": cost, "tokens": tokens}
	return {}


## 在开局盘面找：目标敌格与相邻行动方 attackCapable 单位。
static func _find_combat(state: Dictionary, data: Dictionary) -> Dictionary:
	var units: Dictionary = state.opening.units
	var neighbors: Dictionary = data.view.mapGraph.neighbors
	var by_hex := _units_by_hex(units)
	for target: String in by_hex:
		var defenders := []
		for id: String in by_hex[target]:
			if str(units[id].get("side", "")) == "axis" and units[id].get("combat") == true:
				defenders.append(id)
		if defenders.is_empty():
			continue
		var attackers := []
		for near: String in neighbors.get(target, []):
			for id: String in by_hex.get(near, []):
				var unit: Dictionary = units[id]
				if str(unit.get("side", "")) == "soviet" and unit.get("attackCapable") == true \
						and not (state.get("combatAttackers", []) as Array).has(id):
					attackers.append(id)
		if attackers.is_empty():
			continue
		if _combat_supply(state, data, attackers).is_empty():
			continue
		return {"target": target, "attackers": attackers}
	return {}


static func _attacker_allocation(state: Dictionary, required: int) -> Array:
	var combat: Dictionary = state.combat
	var remaining := {}
	for id: String in combat.attackers:
		remaining[id] = DnieperCombatLosses.remaining(state.opening.units[id])
	var order: Array = combat.attackers.duplicate()
	if combat.get("attackerLeader", "") != "" and order.has(combat.attackerLeader):
		order.erase(combat.attackerLeader)
		order.push_front(combat.attackerLeader)
	var allocation := []
	var left := required
	while left > 0:
		var placed := false
		for id: String in order:
			var take := int(remaining.get(id, 0))
			if take <= 0:
				continue
			allocation.append({"unitId": id, "steps": 1})
			remaining[id] = take - 1
			left -= 1
			placed = true
			if left == 0:
				break
		if not placed:
			break
	return allocation


static func _spread_allocation(record: Dictionary, due: int, target: String, side: String) -> Array:
	var allocation := []
	var left := due
	for id: String in record.state.opening.units:
		var unit: Dictionary = record.state.opening.units[id]
		if left <= 0:
			break
		if str(unit.get("side", "")) != side or unit.get("combat") != true or str(unit.get("hex", "")) != target:
			continue
		var steps := mini(left, DnieperCombatLosses.remaining(unit))
		if steps > 0:
			allocation.append({"unitId": id, "steps": steps})
			left -= steps
	return allocation


static func _combat_supply(state: Dictionary, data: Dictionary, attackers: Array) -> Dictionary:
	var network := DnieperSupply.network_for(state, data, "soviet")
	var cost := 0
	for id: String in attackers:
		cost += DnieperCombatLosses.remaining(state.opening.units[id])
	for hex: String in state.get("supplyDumps", {}).get("soviet", {}):
		if int(state.supplyDumps.soviet[hex]) < cost:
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


static func _total_steps(state: Dictionary, ids: Array) -> int:
	var total := 0
	for id: String in ids:
		total += DnieperCombatLosses.remaining(state.opening.units.get(id, {}))
	return total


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


static func _barrage_table() -> Dictionary:
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var path := (base + "/../../../dist/ocs-v43-barrage.json").simplify_path()
	return Crt.load_table(path)
