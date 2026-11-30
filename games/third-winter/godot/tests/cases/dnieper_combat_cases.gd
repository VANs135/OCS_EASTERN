extends RefCounted

## 剧本 01 战斗阶段：射击段地面炮击、ground-combat 地面战斗、损失落账与收口进进击。
## 从 DnieperCampaign.submit 真实入口驱动；选择开局盘面上实际存在的合法组合，不写死算子。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Crt := preload("res://scripts/rules/series/crt.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperCombat := preload("res://works/third-winter/rules/dnieper_combat.gd")
const DnieperCombatLosses := preload("res://works/third-winter/rules/dnieper_combat_losses.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")
const DnieperMenu := preload("res://scripts/view/dnieper_menu.gd")
const FrontBarrage := preload("res://works/third-winter/rules/dnieper_front_barrage.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 战斗数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_front_barrage(expect, data)
	_check_losses(expect, data)
	_check_retreat(ctx, data)
	_check_attacker_option_retreat(ctx, data)
	_check_zoc_retreat(ctx, data)
	_check_defender_loss_choice(ctx, data)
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
			var atk := _attacker_obligations(record.state, record.state.combat)
			if atk.total > 0:
				var leader := str(record.state.combat.get("attackerLeader", ""))
				var other := ""
				for id: String in record.state.combat.attackers:
					if id != leader and DnieperCombatLosses.remaining(record.state.opening.units[id]) > 0:
						other = id
						break
				if other != "":
					var bad_order := [other]
					for _i in range(atk.total - 1):
						bad_order.append(leader)
					var leader_denied := _submit(record, data, "soviet",
						{"type": "resolve-campaign-combat", "lossOrder": bad_order,
							"optionLosses": atk.option})
					expect.call(not leader_denied.ok and leader_denied.errorCode == "combat_loss_leader",
						"9.11c：AR 单位必须先吃第一步")
			var resolved := _submit(record, data, "soviet", {"type": "resolve-campaign-combat",
				"lossOrder": atk.order, "optionLosses": atk.option})
			expect.call(resolved.ok, resolved.get("errorMessage", "攻方结果可结算"))
			if resolved.ok:
				record = resolved.value.record
				expect.call(record.state.get("combat") == null \
					or str(record.state.combat.step) in ["defender-result", "advance"],
					"攻方结算后进入守方结果")
				record = _settle_defender(record, data)
				if record.state.get("combat") != null and str(record.state.combat.step) == "advance":
					var advanced := _submit(record, data, "soviet", {"type": "advance-campaign-combat"})
					expect.call(advanced.ok, advanced.get("errorMessage", "进击可落地"))
					if advanced.ok:
						record = advanced.value.record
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
	var pair := _find_retreat_pair(record.state, data)
	expect.call(not pair.is_empty(), "9.12 找得到可撤退的守方与相邻攻方")
	if pair.is_empty():
		return
	var defenders: Array = pair.defenders
	var target := str(pair.target)
	var before := str(record.state.opening.units[str(defenders[0])].hex)
	record.state.combat = _synthetic_combat(pair, record.state.opening.units,
		{"loss": 0, "option": 0}, {"loss": 0, "option": 2})
	var resolved := _submit(record, data, "soviet", {"type": "resolve-campaign-combat",
		"lossOrder": [], "optionLosses": 0})
	expect.call(resolved.ok, resolved.get("errorMessage", "攻方无损失可结算"))
	if not resolved.ok:
		return
	record = resolved.value.record
	expect.call(record.state.get("combat") != null
		and str(record.state.combat.step) == "defender-result", "攻方结算后进入守方结果")
	var retreated := _submit(record, data, "axis", {"type": "settle-campaign-combat-defender",
		"lossOrder": [], "optionLosses": 0})
	expect.call(retreated.ok, retreated.get("errorMessage", "守方可把选项换成撤退"))
	if retreated.ok:
		record = retreated.value.record
		expect.call(str(record.state.opening.units[str(defenders[0])].hex) != before,
			"守方按选项撤出目标格")
		expect.call(record.state.get("combat") != null
			and str(record.state.combat.step) == "advance", "撤退后进入进击窗口")


## 9.10b/9.12：攻方也可把选项换成撤退；一旦攻方撤退，9.12g-B 不得推进。
static func _check_attacker_option_retreat(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var record := _record(data)
	record.state.lateTurnSegment = "ground-combat"
	var pair := _find_retreat_pair(record.state, data)
	expect.call(not pair.is_empty(), "9.12 找得到攻方选项撤退的盘面")
	if pair.is_empty():
		return
	var attackers: Array = pair.attackers
	var target := str(pair.target)
	var before := str(record.state.opening.units[str(attackers[0])].hex)
	record.state.combat = _synthetic_combat(pair, record.state.opening.units,
		{"loss": 0, "option": 1}, {"loss": 0, "option": 1})
	var resolved := _submit(record, data, "soviet", {"type": "resolve-campaign-combat",
		"lossOrder": [], "optionLosses": 0})
	expect.call(resolved.ok, resolved.get("errorMessage", "攻方选项撤退可结算"))
	if not resolved.ok:
		return
	record = resolved.value.record
	expect.call(str(record.state.opening.units[str(attackers[0])].hex) != before,
		"攻方按选项撤退一格")
	expect.call(bool(record.state.combat.get("attackerRetreated", false)), "记录攻方已选项撤退")
	var retreated := _submit(record, data, "axis", {"type": "settle-campaign-combat-defender",
		"lossOrder": [], "optionLosses": 0})
	expect.call(retreated.ok, retreated.get("errorMessage", "守方结果可结算"))
	if retreated.ok:
		record = retreated.value.record
		expect.call(record.state.get("combat") == null, "攻方选项撤退后不得推进（9.12g-B）")


## 9.12a/9.12e：逐格 ZOC 撤退——第二格 DG；进入 ZOC 且进入前已 DG 再吃一步。
static func _check_zoc_retreat(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var zoc := DnieperCombat._retreat_step_effects(true, false,
		[{"id": "d1", "combat": true, "disorganized": true}])
	expect.call(bool(zoc.disorganize) and (zoc.lossCandidates as Array).has("d1"),
		"9.12e：进入敌方 ZOC 时已 DG 单位再吃一步")
	var second := DnieperCombat._retreat_step_effects(false, true,
		[{"id": "d1", "combat": true, "disorganized": false}])
	expect.call(bool(second.disorganize) and (second.lossCandidates as Array).is_empty(),
		"9.12a：撤退第二格触发 DG 但不额外损失")
	var brush := DnieperCombat._retreat_step_effects(false, false,
		[{"id": "t1", "combat": false, "disorganized": false}])
	expect.call(not bool(brush.disorganize), "纯卡车撤退不触发 DG")
	var synthetic := {"opening": {"units": {
		"d1": {"side": "axis", "combat": true, "attackCapable": true, "hex": "b0",
			"disorganized": true, "printedSteps": 2, "printedRe": 2, "currentRe": 2,
			"stepsLost": 0, "mobility": "leg"},
		"e1": {"side": "soviet", "combat": true, "attackCapable": true, "hex": "b1",
			"disorganized": false, "outOfSupply": false, "reserve": false, "moveMode": false,
			"printedSteps": 1, "printedRe": 1}}}, "cursor": {"phase": "combat"}, "rng": {}}
	var map_data := {"view": {"mapGraph": {"neighbors": {
		"b0": ["c0", "b1"], "b1": ["b0", "c0"], "c0": ["b0", "b1", "d0"], "d0": ["c0"]}}}}
	var moved := DnieperCombat._execute_retreat(synthetic, "axis", ["d1"], 2, [],
		{"heldAtStart": {"soviet": ["b1"], "axis": ["b0"]}}, map_data)
	expect.call(moved.ok, moved.get("errorMessage", "逐格撤退可执行"))
	if moved.ok:
		var unit: Dictionary = moved.value.opening.units["d1"]
		expect.call(str(unit.hex) == "d0", "撤退走满两格")
		expect.call(int(unit.get("stepsLost", 0)) == 1, "穿过 ZOC 且进入前已 DG，损失一步")
		expect.call(unit.get("disorganized") == true, "撤退后保持 DG")


## 9.11c：守方跨枚自选损失，右键给出不同承受方案，而不是按名单顺序硬摊。
static func _check_defender_loss_choice(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var state := {"opening": {"units": {
		"d1": {"side": "axis", "combat": true, "hex": "x0", "printedSteps": 2,
			"printedRe": 2, "currentRe": 2, "stepsLost": 0, "actionRating": 3},
		"d2": {"side": "axis", "combat": true, "hex": "x0", "printedSteps": 2,
			"printedRe": 2, "currentRe": 2, "stepsLost": 0, "actionRating": 2},
		"d3": {"side": "axis", "combat": true, "hex": "x0", "printedSteps": 2,
			"printedRe": 2, "currentRe": 2, "stepsLost": 0, "actionRating": 1},
		"a1": {"side": "soviet", "combat": true, "hex": "x1", "printedSteps": 1,
			"printedRe": 1, "currentRe": 1, "stepsLost": 0, "actionRating": 2}}},
		"cursor": {"phase": "combat"}, "rng": {}}
	var combat := {"target": "x0", "attacker": "soviet", "defender": "axis",
		"attackers": ["a1"], "defenders": ["d1", "d2", "d3"], "step": "defender-result",
		"attackerLeader": "a1", "defenderLeader": "d1",
		"heldAtStart": {"soviet": ["x1"], "axis": ["x0"]},
		"attackerRetreated": false, "defenderMayIgnore": false,
		"roll": {"attacker": {"loss": 0, "option": 0}, "defender": {"loss": 2, "option": 0},
			"exploit": null}}
	state["combat"] = combat
	var rows := DnieperMenu._defender_result_rows(combat, state, 1)
	var choices := []
	for row: Dictionary in rows:
		for action: Dictionary in row.get("actions", []):
			if str(action.get("type", "")) == "settle-campaign-combat-defender" \
					and (action.get("lossOrder", []) as Array).size() == 2:
				choices.append(action)
	expect.call(choices.size() >= 2, "守方有跨枚自选损失的不同方案")
	if choices.is_empty():
		return
	var chosen: Dictionary = choices[choices.size() - 1]
	var applied := DnieperCombat.apply(state, "axis", chosen, data)
	expect.call(applied.ok, applied.get("errorMessage", "守方自选损失可结算"))
	if applied.ok:
		var lost := []
		for id: String in ["d1", "d2", "d3"]:
			if int(applied.value.opening.units[id].get("stepsLost", 0)) > 0:
				lost.append(id)
		expect.call(lost.has("d1") and lost.size() == 2, "AR 单位先吃一步，另一枚按玩家选择承担")


static func _synthetic_combat(pair: Dictionary, units: Dictionary,
		attacker_roll: Dictionary, defender_roll: Dictionary) -> Dictionary:
	var held := {"soviet": [], "axis": []}
	for id: String in pair.attackers:
		var hex := str(units[id].get("hex", ""))
		if hex != "" and not held.soviet.has(hex):
			held.soviet.append(hex)
	for id: String in pair.defenders:
		var hex := str(units[id].get("hex", ""))
		if hex != "" and not held.axis.has(hex):
			held.axis.append(hex)
	return {"target": str(pair.target), "attacker": "soviet", "defender": "axis",
		"attackers": pair.attackers, "defenders": pair.defenders, "step": "attacker-result",
		"attackerLeader": str(pair.attackers[0]), "defenderLeader": str(pair.defenders[0]),
		"terrain": "", "heldAtStart": held,
		"attackerOrigins": held.soviet.duplicate(),
		"roll": {"attacker": attacker_roll, "defender": defender_roll,
			"disorganize": false, "exploit": null}}


static func _find_retreat_pair(state: Dictionary, data: Dictionary) -> Dictionary:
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
		var attacker_hexes := {}
		for near: String in neighbors.get(target, []):
			for id: String in by_hex.get(near, []):
				if str(units[id].get("side", "")) == "soviet" and units[id].get("attackCapable") == true:
					attackers.append(id)
					attacker_hexes[near] = true
		if attackers.is_empty():
			continue
		var alive := true
		for id: String in attackers:
			if DnieperCombatLosses.remaining(units[id]) < 1:
				alive = false
				break
		for id: String in defenders:
			if DnieperCombatLosses.remaining(units[id]) < 1:
				alive = false
				break
		if not alive:
			continue
		var attacker_can := false
		for id: String in attackers:
			for raw: Variant in neighbors.get(str(units[id].get("hex", "")), []):
				if str(raw) != target:
					attacker_can = true
					break
			if attacker_can:
				break
		var defender_can := false
		for raw: Variant in neighbors.get(target, []):
			if not attacker_hexes.has(str(raw)):
				defender_can = true
				break
		if attacker_can and defender_can:
			return {"target": target, "attackers": attackers, "defenders": defenders}
	return {}


static func _attacker_obligations(state: Dictionary, combat: Dictionary) -> Dictionary:
	var units: Dictionary = state.opening.units
	var remaining := {}
	var available := 0
	for id: String in combat.attackers:
		var left := DnieperCombatLosses.remaining(units.get(id, {}))
		remaining[id] = left
		available += left
	var roll: Dictionary = (combat.get("roll", {}) as Dictionary).get("attacker", {})
	var mandatory := mini(available, int(roll.get("loss", 0)))
	var option_limit := mini(int(roll.get("option", 0)), available - mandatory)
	var total := mandatory + option_limit
	return {"total": total, "option": option_limit,
		"order": DnieperCombat._default_loss_order(remaining, str(combat.get("attackerLeader", "")),
			total, combat.attackers)}


static func _settle_defender(record: Dictionary, data: Dictionary) -> Dictionary:
	if record.state.get("combat") == null or str(record.state.combat.step) != "defender-result":
		return record
	var combat: Dictionary = record.state.combat
	var units: Dictionary = record.state.opening.units
	var remaining := {}
	var available := 0
	for id: String in combat.defenders:
		var left := DnieperCombatLosses.remaining(units.get(id, {}))
		remaining[id] = left
		available += left
	var roll: Dictionary = (combat.get("roll", {}) as Dictionary).get("defender", {})
	var mandatory := mini(available, int(roll.get("loss", 0)))
	var option_limit := mini(int(roll.get("option", 0)), available - mandatory)
	var total := mandatory + option_limit
	var order := DnieperCombat._default_loss_order(remaining, str(combat.get("defenderLeader", "")),
		total, combat.defenders)
	var settled := _submit(record, data, "axis", {"type": "settle-campaign-combat-defender",
		"lossOrder": order, "optionLosses": option_limit})
	return settled.value.record if settled.ok else record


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
		var vp_before := int(state.campaign.vp.score)
		var killed := DnieperCombatLosses.apply(state, {hq: int(state.opening.units[hq].printedSteps)})
		expect.call(killed.ok, killed.get("errorMessage", "HQ 可整枚消灭"))
		if killed.ok:
			expect.call(str(killed.value.opening.units[hq].hex) == "", "被消灭 HQ 离开地图")
			var vp: Dictionary = killed.value.campaign.vp
			expect.call(int(vp.score) == vp_before + 1 and vp.ledger.back().source == "hq_eliminated",
				"歼灭 Army HQ 向终局账本计 1 VP")
			expect.call((killed.value.hqRecoveries as Array).size() == 1, "写入 HQ 恢复记录")


static func _record(data: Dictionary) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 9.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "combat"}
	record.state.lateTurnSegment = "shooting"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


## TTW SR §3.4：用真实格网搭小盘面，验证免费窗口与后续正常付费炮击。
static func _check_front_barrage(expect: Callable, source: Dictionary) -> void:
	var data := source.duplicate()
	data["view"] = source.view.duplicate()
	data.view["catalog"] = source.view.catalog.duplicate()
	data.view.catalog["definitions"] = source.view.catalog.definitions.duplicate()
	data.view.catalog.definitions["test:front-gun"] = {"combatStats": {"barrage": 12, "range": 3}}
	var record: Dictionary = DnieperCampaign.create_record(data.opening, 9.0, data.campaign).value
	var origin := "D59.29"
	var center := "D59.30"
	var neighbors: Dictionary = data.view.mapGraph.neighbors
	var adjacent := ""
	for hex: String in neighbors[center]:
		if hex in neighbors[origin]:
			adjacent = hex
			break
	expect.call(adjacent != "", "方面军测试使用标记格旁的真实相邻格")
	if adjacent == "":
		return
	var front_id := str(data.campaign.fronts[0].hqId)
	var army := {"hex": origin, "side": "soviet", "kind": "hq", "hqKind": "army", "combat": true,
		"headquarters": {"throwRange": 10, "mobility": "truck"}}
	var gun := {"hex": origin, "side": "soviet", "kind": "land", "combat": true, "mobility": "leg",
		"mode": "combat", "definition": "test:front-gun", "printedRe": 1, "printedSteps": 1}
	var enemy := {"hex": center, "side": "axis", "kind": "land", "combat": true,
		"printedRe": 1, "printedSteps": 5, "currentRe": 5}
	var another: Dictionary = enemy.duplicate()
	another.hex = adjacent
	record.state.opening.units = {
		front_id: {"hex": origin, "side": "soviet", "kind": "hq", "hqKind": "front", "combat": true},
		"front-test-army": army, "front-test-gun": gun, "front-test-second-gun": gun.duplicate(true),
		"front-test-center": enemy, "front-test-adjacent": another,
	}
	record.state.supplyDumps = {"soviet": {}, "axis": {}}
	record.state.weather = {"ground": "dry", "flight": "normal"}
	record.state.cursor = {"phase": "reinforcement", "first": "soviet", "phasing": "soviet"}
	record.state.reinforcement = {"stage": "opening"}
	var assigned := _submit(record, data, "soviet", {"type": FrontBarrage.ASSIGN,
		"armyId": "front-test-army", "front": 1})
	expect.call(assigned.ok, assigned.get("errorMessage", "增援阶段为集团军 HQ 指定方面军"))
	if not assigned.ok:
		return
	record = assigned.value.record
	record.state.cursor = {"phase": "movement", "first": "soviet", "phasing": "soviet"}
	record.state.movementSegment = "barrage"
	var aim := {"type": FrontBarrage.PLACE, "front": 1, "targetHex": center}
	var options := DnieperMenu.build(record.state, {}, data, "soviet", center, "", int(record.revision))
	expect.call(options.any(func(row: Dictionary) -> bool: return row.actions[0].type == FrontBarrage.PLACE),
		"射击段可从右键菜单放置就绪的标记")
	var placed := _submit(record, data, "soviet", aim)
	expect.call(placed.ok, placed.get("errorMessage", "攻击姿态、相邻观察单位和隶属 HQ 合格"))
	if not placed.ok:
		return
	record = placed.value.record
	var draft_session: RefCounted = LocalSession.resume(data, record).value
	for id: String in ["front-test-gun", "front-test-second-gun"]:
		var selected: Dictionary = draft_session.dispatch({"kind": "command",
			"action": {"type": "toggle-front-barrage-battery", "unitId": id}})
		expect.call(selected.ok and draft_session.revision() == record.revision, "加入合射名单不推进修订")
	var combined := DnieperMenu.build(record.state, draft_session._selection, data, "soviet",
		center, "", int(record.revision))
	expect.call(combined.any(func(row: Dictionary) -> bool: return row.actions[0].batteries.size() == 2),
		"玩家选中的相连火炮提供合射入口")
	var first := {"type": "declare-campaign-barrage", "target": center,
		"batteries": [{"unitId": "front-test-gun"}]}
	var fired := _submit(record, data, "soviet", first)
	expect.call(fired.ok, fired.get("errorMessage", "标记放置后能在空海军射击段免费炮击"))
	if not fired.ok:
		return
	record = fired.value.record
	expect.call(record.state.barrage.cost == 0 and record.state.supplyDumps.soviet.is_empty(),
		"无补给堆也能射击，补给账不变")
	var session: RefCounted = LocalSession.resume(data, record).value
	var defending: Dictionary = session.dispatch({"kind": "view"})
	expect.call(defending.value.actor == "axis" and not defending.value.actions.is_empty(),
		"正常会话将选地形交给轴心方")
	var settled: Dictionary = session.dispatch({"kind": "apply", "key": defending.value.actions[0].key})
	expect.call(settled.ok, settled.get("errorMessage", "通过轴心正常按钮结算炮击"))
	if not settled.ok:
		return
	if session.state().get("barrage") is Dictionary:
		var loss: Dictionary = session.dispatch({"kind": "apply", "key": settled.value.actions[0].key})
		expect.call(loss.ok, loss.get("errorMessage", "轴心按钮分配炮击步损"))
		if not loss.ok:
			return
	record = session._record
	first.target = adjacent
	var repeated := _submit(record, data, "soviet", first)
	expect.call(not repeated.ok and repeated.errorCode == "barrage_re", "同一炮兵不能借标记射两格")
	var second := _submit(record, data, "soviet", {"type": "declare-campaign-barrage",
		"target": adjacent, "batteries": [{"unitId": "front-test-second-gun"}]})
	expect.call(second.ok and second.value.record.state.barrage.cost == 0,
		"相连火炮可向标记旁另一格免费射击")
	if not second.ok:
		return
	record = second.value.record
	var terrain: String = data.view.mapGraph.terrains[adjacent][0]
	var resolved := _submit(record, data, "axis", {"type": "choose-campaign-barrage-terrain", "terrain": terrain})
	expect.call(resolved.ok, resolved.get("errorMessage", "相邻格炮击可正常应答"))
	if not resolved.ok:
		return
	record = resolved.value.record
	var pending: Variant = record.state.get("barrage")
	if pending is Dictionary:
		var loss := _submit(record, data, "axis", {"type": "assign-campaign-barrage-loss",
			"allocation": [{"unitId": "front-test-adjacent", "steps": pending.lossesDue}]})
		expect.call(loss.ok, loss.get("errorMessage", "完成相邻格的炮击损失"))
		if not loss.ok:
			return
		record = loss.value.record
	var closed := _submit(record, data, "soviet", {"type": FrontBarrage.CLOSE})
	expect.call(closed.ok, closed.get("errorMessage", "免费炮击完成后可关闭标记"))
	if not closed.ok:
		return
	record = closed.value.record
	expect.call(int(FrontBarrage.markers(record.state, data)[0].readyTurn) == 10,
		"使用后放至九回合后的轨格")
	record.state.cursor.phase = "combat"
	record.state.lateTurnSegment = "shooting"
	DnieperSupply.credit_dump(record.state, "soviet", origin, 20)
	first.target = center
	first["supply"] = {"source": {"kind": "dump", "hex": origin}}
	var normal := _submit(record, data, "soviet", first)
	expect.call(normal.ok and int(normal.value.record.state.supplyDumps.soviet[origin]) < 20,
		"同一炮兵在战斗阶段可以再按正常费用炮击")
	record.state.turn = 10
	record.state.cursor.phase = "aircraft-refit"
	var returned := _submit(record, data, "soviet", {"type": "complete-campaign-refit"})
	expect.call(returned.ok and FrontBarrage.markers(returned.value.record.state, data)[0].state == "ready",
		"倒计时回合的苏军增援开局恢复标记")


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
