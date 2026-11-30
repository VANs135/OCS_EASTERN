extends RefCounted

## OCS 10.2/14.7 — 空军炮击：与火炮同表、无补给费、最多四架、结算后转 Inactive；
## 反应/战斗射击段右键给出入口。01 无舰船，舰炮不作数据内用例。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Rng := preload("res://scripts/core/rng.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperCombat := preload("res://works/third-winter/rules/dnieper_combat.gd")
const DnieperMenu := preload("res://scripts/view/dnieper_menu.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := _data()
	var state := _state()
	var declared := DnieperCombat.apply(state, "soviet", {"type": "declare-campaign-barrage",
		"target": "t1", "aircraft": ["p1", "p2"]}, data)
	expect.call(declared.ok, declared.get("errorMessage", "空军炮击可宣告"))
	if not declared.ok:
		return
	expect.call(str(declared.value.barrage.kind) == "air", "14.7：记录空军炮击类型")
	expect.call(int(declared.value.barrage.cost) == 0, "10.2c：空军炮击没有补给费用")
	expect.call(is_equal_approx(float(declared.value.barrage.strength), 6.0),
		"10.0：空军炮击强度为各机轰炸值之和")
	var inactive := DnieperCombat.apply(state, "soviet", {"type": "declare-campaign-barrage",
		"target": "t1", "aircraft": ["p3"]}, data)
	expect.call(not inactive.ok and inactive.errorCode == "barrage_aircraft",
		"14.7：非现役飞机不能炮击")
	var many := DnieperCombat.apply(state, "soviet", {"type": "declare-campaign-barrage",
		"target": "t1", "aircraft": ["p1", "p2", "p4", "p5"]}, data)
	expect.call(many.ok, many.get("errorMessage", "四架飞机可同批炮击"))
	if many.ok:
		var five: Dictionary = many.value.duplicate(true)
		five.erase("barrage")
		var too_many := DnieperCombat.apply(five, "soviet", {"type": "declare-campaign-barrage",
			"target": "t1", "aircraft": ["p1", "p2", "p4", "p5", "p6"]}, data)
		expect.call(not too_many.ok and too_many.errorCode == "barrage_aircraft",
			"10.0：单次空军炮击最多四架")
	var mixed := DnieperCombat.apply(state, "soviet", {"type": "declare-campaign-barrage",
		"target": "t1", "aircraft": ["p1"], "batteries": [{"unitId": "d1"}]}, data)
	expect.call(not mixed.ok and mixed.errorCode == "barrage_mix",
		"14.7a：空军不能与火炮合并")
	var combat := _state()
	combat.cursor = {"phase": "combat", "phasing": "soviet", "first": "soviet"}
	var no_air := DnieperCombat.apply(combat, "soviet", {"type": "declare-campaign-barrage",
		"target": "t1", "aircraft": ["p1"]}, data)
	expect.call(not no_air.ok and no_air.errorCode == "barrage_air_phase",
		"10.0e-D：战斗阶段只有炮兵可以炮击")
	var resolved := DnieperCombat.apply(declared.value, "axis",
		{"type": "choose-campaign-barrage-terrain", "terrain": "Open"}, data)
	expect.call(resolved.ok, resolved.get("errorMessage", "空军炮击可结算"))
	if resolved.ok:
		var after: Dictionary = resolved.value
		for raw: Variant in after.opening.pieces:
			var piece: Dictionary = raw
			if str(piece.id) in ["p1", "p2"]:
				expect.call(piece.get("active") != true, "14.7b：炮击后飞机转为 Inactive")
		expect.call((after.get("barrageHistory", []) as Array).size() == 1,
			"14.7：空军炮击写入本阶段历史")
		if after.get("barrage") != null:
			var due := int(after.barrage.get("lossesDue", 0))
			var allocation := [{"unitId": "d1", "steps": due}] if due > 0 else []
			var settled := DnieperCombat.apply(after, "axis",
				{"type": "assign-campaign-barrage-loss", "allocation": allocation}, data)
			expect.call(settled.ok, settled.get("errorMessage", "空军炮击损失可分配"))
			if settled.ok:
				after = settled.value
		var again := DnieperCombat.apply(after, "soviet", {"type": "declare-campaign-barrage",
			"target": "t1", "aircraft": ["p1"]}, data)
		expect.call(not again.ok, "14.7：同一格本阶段不能再次炮击")
		var reused: Dictionary = after.duplicate(true)
		for raw: Variant in reused.opening.pieces:
			var piece: Dictionary = raw
			if str(piece.id) == "p1":
				piece["active"] = true
		var spent := DnieperCombat.apply(reused, "soviet", {"type": "declare-campaign-barrage",
			"target": "t2", "aircraft": ["p1"]}, data)
		expect.call(not spent.ok and spent.errorCode == "barrage_aircraft",
			"10.0e-B：一架飞机每阶段只能轰炸一次")
	_check_real(ctx, data)


## 真实数据：反应与战斗射击段右键都能给出空军炮击入口，并经战役入口落地。
static func _check_real(ctx: Dictionary, _synthetic: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 空军炮击数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	for phase: String in ["reaction", "exploitation"]:
		var record := _record(data, phase)
		var target := _enemy_hex(record.state)
		expect.call(target != "", "01 盘面存在空军炮击目标")
		if target == "":
			continue
		var rows := DnieperMenu.build(record.state, {}, data, "soviet", target, "",
			int(record.revision))
		var action := {}
		for row: Dictionary in rows:
			for candidate: Dictionary in row.get("actions", []):
				if str(candidate.get("type", "")) == "declare-campaign-barrage" \
						and (candidate.get("aircraft", []) as Array).size() > 0:
					action = candidate
		expect.call(not action.is_empty(), "%s 射击段右键提供空军炮击" % phase)
		if action.is_empty():
			continue
		var submitted := DnieperCampaign.submit(record, "soviet", {"id": "air-%s" % phase,
			"expectedRevision": int(record.revision), "action": action}, data)
		expect.call(submitted.ok, submitted.get("errorMessage", "%s 段空军炮击可落地" % phase))


static func _record(data: Dictionary, phase: String) -> Dictionary:
	var record: Dictionary = DnieperCampaign.create_record(data.opening, 7.0).value
	if phase == "reaction":
		record.state.cursor = {"first": "axis", "phasing": "axis", "phase": "reaction"}
	else:
		record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "exploitation"}
	record.state.lateTurnSegment = "shooting"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


static func _enemy_hex(state: Dictionary) -> String:
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) == "axis" and unit.get("combat") == true \
				and str(unit.get("hex", "")) != "":
			return str(unit.hex)
	return ""


static func _state() -> Dictionary:
	return {"opening": {"units": {
		"d1": {"side": "axis", "combat": true, "hex": "t1", "printedRe": 2, "currentRe": 2,
			"stepsLost": 0, "printedSteps": 2, "actionRating": 2, "kind": "land"},
		"d2": {"side": "axis", "combat": true, "hex": "t2", "printedRe": 1, "currentRe": 1,
			"stepsLost": 0, "printedSteps": 1, "actionRating": 2, "kind": "land"}},
		"pieces": [
			{"id": "p1", "kind": "aircraft", "side": "soviet", "definition": "air1",
				"location": {"kind": "hex", "hex": "b0"}, "reduced": false, "active": true},
			{"id": "p2", "kind": "aircraft", "side": "soviet", "definition": "air1",
				"location": {"kind": "hex", "hex": "b1"}, "reduced": false, "active": true},
			{"id": "p3", "kind": "aircraft", "side": "soviet", "definition": "air1",
				"location": {"kind": "hex", "hex": "b0"}, "reduced": false, "active": false},
			{"id": "p4", "kind": "aircraft", "side": "soviet", "definition": "air1",
				"location": {"kind": "hex", "hex": "b0"}, "reduced": false, "active": true},
			{"id": "p5", "kind": "aircraft", "side": "soviet", "definition": "air1",
				"location": {"kind": "hex", "hex": "b0"}, "reduced": false, "active": true},
			{"id": "p6", "kind": "aircraft", "side": "soviet", "definition": "air1",
				"location": {"kind": "hex", "hex": "b0"}, "reduced": false, "active": true}],
		"hexControl": {}},
		"cursor": {"phase": "exploitation", "phasing": "soviet", "first": "soviet"},
		"lateTurnSegment": "shooting", "weather": {"ground": "dry", "flight": "normal"},
		"rng": Rng.create_rng_state(11.0), "supplyDumps": {"soviet": {}, "axis": {}}}


static func _data() -> Dictionary:
	return {"view": {"mapGraph": {
		"neighbors": {"b0": ["t1", "t2"], "b1": ["t1", "t2"], "t1": ["b0", "b1"],
			"t2": ["b0", "b1"]},
		"terrains": {"t1": ["Open"], "t2": ["Open"]},
		"edges": {"b0|t1": {}, "b1|t1": {}, "b0|t2": {}, "b1|t2": {}}},
		"catalog": {"definitions": {"air1": {"kind": "aircraft", "side": "soviet",
			"combatStats": {"bombing": 3, "range": 81},
			"moveStats": {"bombing": 2, "range": 81}}}}}}
