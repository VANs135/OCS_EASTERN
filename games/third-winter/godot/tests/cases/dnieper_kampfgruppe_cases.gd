extends RefCounted

## TTW 2.4e — KG 特别反应：掷 1 骰取半、德军轮式/履带资格、配额认领与 2T 放置。
## 01 数据包没有 KG 标记，用例只验规则层函数（合成盘面）。

const DnieperKampfgruppe := preload("res://works/third-winter/rules/dnieper_kampfgruppe.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const Rng := preload("res://scripts/core/rng.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	expect.call(DnieperKampfgruppe.quota_from_roll(1) == 0, "2.4e：掷 1 取半为 0")
	expect.call(DnieperKampfgruppe.quota_from_roll(3) == 1, "2.4e：掷 3 取半为 1")
	expect.call(DnieperKampfgruppe.quota_from_roll(6) == 3, "2.4e：掷 6 取半为 3")
	var data := _data()
	var state := _state()
	var wrong := DnieperKampfgruppe.roll(_state("axis"), "axis")
	expect.call(not wrong.ok and wrong.errorCode == "kampfgruppe_wrong_side",
		"2.4e：轴心行动时不能掷 KG 反应骰")
	var rolled := DnieperKampfgruppe.roll(state, "axis")
	expect.call(rolled.ok, rolled.get("errorMessage", "KG 反应骰可掷"))
	if not rolled.ok:
		return
	var after: Dictionary = rolled.value
	var predicted := Rng.roll_die(state.rng)
	expect.call(int(after.kampfgruppeReaction.die) == int(predicted.value.value) \
		and int(after.kampfgruppeReaction.quota) \
			== DnieperKampfgruppe.quota_from_roll(int(predicted.value.value)),
		"2.4e：配额按本次骰面取半")
	var again := DnieperKampfgruppe.roll(after, "axis")
	expect.call(not again.ok and again.errorCode == "kampfgruppe_rolled",
		"2.4e：每个反应阶段只掷一次")
	# 骰面可能为 1（配额 0）；认领资格与配额另测，这里先把配额抬到 1。
	if int(after.kampfgruppeReaction.quota) == 0:
		var window: Dictionary = after.kampfgruppeReaction
		window["quota"] = 1
		after["kampfgruppeReaction"] = window
	var claimed := DnieperKampfgruppe.claim(after, "axis", ["g1"], data)
	expect.call(claimed.ok, claimed.get("errorMessage", "合格 KG 可认领"))
	if claimed.ok:
		var unit: Dictionary = claimed.value.opening.units.g1
		expect.call(unit.get("released") == true and unit.get("fueled") == true,
			"2.4e：认领后按已释放预备并视为已加油")
	var leg := DnieperKampfgruppe.claim(after, "axis", ["g-leg"], data)
	expect.call(not leg.ok and leg.errorCode == "kampfgruppe_units",
		"2.4e：步兵（腿）单位不属于 KG")
	var rum := DnieperKampfgruppe.claim(after, "axis", ["r1"], data)
	expect.call(not rum.ok and rum.errorCode == "kampfgruppe_units",
		"2.4e：罗马尼亚单位不属于德军 KG")
	var quota_state: Dictionary = after.duplicate(true)
	var quota_window: Dictionary = quota_state.kampfgruppeReaction
	quota_window["quota"] = 0
	quota_state["kampfgruppeReaction"] = quota_window
	var over := DnieperKampfgruppe.claim(quota_state, "axis", ["g1"], data)
	expect.call(not over.ok and over.errorCode == "kampfgruppe_quota",
		"2.4e：配额用完后不能再认领")
	if claimed.ok:
		var placed := DnieperKampfgruppe.place_supply(claimed.value, "axis", "a0")
		expect.call(placed.ok, placed.get("errorMessage", "动过的 KG 可放 2T"))
		if placed.ok:
			expect.call(int(placed.value.supplyDumps.axis.get("a0", 0)) == 2,
				"2.4e：放 2T 到 KG 所在格")
			var twice := DnieperKampfgruppe.place_supply(placed.value, "axis", "a0")
			expect.call(not twice.ok and twice.errorCode == "kampfgruppe_supply_placed",
				"2.4e：每阶段只放一次 2T")
	var campaign: Dictionary = DnieperCampaign.create_record(_opening_facts(), 3.0).value
	campaign.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "reaction"}
	campaign.state.lateTurnSegment = "movement"
	campaign.state.weather = {"ground": "dry", "flight": "normal"}
	var routed := DnieperCampaign.submit(campaign, "axis", {"id": "kg-1",
		"expectedRevision": int(campaign.revision), "action": {"type": "roll-campaign-kampfgruppe"}},
		{"view": {"mapGraph": {"neighbors": {}, "terrains": {}, "edges": {}},
			"catalog": {"definitions": {}}}})
	expect.call(routed.ok, routed.get("errorMessage", "KG 反应骰经战役入口可执行"))


static func _data() -> Dictionary:
	return {"view": {"catalog": {"definitions": {
		"ger-truck": {"name": "Ge Test Truck", "side": "axis",
			"moveProfile": {"mobility": "truck", "allowance": 6}},
		"ger-leg": {"name": "Ge Test Leg", "side": "axis",
			"moveProfile": {"mobility": "leg", "allowance": 4}},
		"rum-truck": {"name": "Rum Test Truck", "side": "axis",
			"moveProfile": {"mobility": "truck", "allowance": 6}},
	}}}}


static func _state(phasing := "soviet") -> Dictionary:
	return {"opening": {"units": {
		"g1": {"side": "axis", "definition": "ger-truck", "mode": "move", "hex": "a0",
			"mobility": "truck", "fueled": false},
		"g2": {"side": "axis", "definition": "ger-truck", "mode": "move", "hex": "a0",
			"mobility": "truck", "fueled": false},
		"g-leg": {"side": "axis", "definition": "ger-leg", "mode": "move", "hex": "a0",
			"mobility": "leg", "fueled": false},
		"r1": {"side": "axis", "definition": "rum-truck", "mode": "move", "hex": "a0",
			"mobility": "truck", "fueled": false}}},
		"cursor": {"phase": "reaction", "phasing": phasing, "first": "soviet"},
		"lateTurnSegment": "movement", "rng": Rng.create_rng_state(5.0),
		"supplyDumps": {"axis": {"a0": 0}, "soviet": {}}}


static func _opening_facts() -> Dictionary:
	return {"units": {"u1": {"side": "soviet", "combat": true, "allowance": 3,
			"mobility": "leg", "definition": "land:id:1", "hex": "D59.29", "printedRe": 1,
			"currentRe": 1, "stepsLost": 0, "printedSteps": 1, "actionRating": 2,
			"attackCapable": true, "kind": "land"}},
		"pieces": {}, "dumps": {}, "hexControl": {}, "weather": {"ground": "dry"}}
