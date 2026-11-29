extends RefCounted

## 剧本 01 补给段验收：TTW 1.7c 的补给表、双方落点配额、精确净总量与轴心城市均分。
## 对照 tests/scenario-01-reinforcement-supply.test.mjs。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperSupplyPhase := preload("res://works/third-winter/rules/dnieper_supply_phase.gd")
const SupplyTables := preload("res://works/third-winter/rules/campaign_supply_tables.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 补给段数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_tables(expect)
	_check_soviet(expect, data)
	_check_axis(expect, data)


static func _check_tables(expect: Callable) -> void:
	expect.call(SupplyTables.supply("axis", 8, 1943, 0) == [
		{"kind": "axis-cities", "tokens": 20}, {"kind": "axis-hq", "tokens": 40}],
		"轴心 1943 年 8 点：20T 城市 + 40T 集团军")
	expect.call(SupplyTables.supply("axis", 8, 1943, 3) == [
		{"kind": "axis-cities", "tokens": 20}, {"kind": "axis-hq", "tokens": 36}],
		"三座城市失守把轴心骰点降到 5")
	expect.call(SupplyTables.supply("soviet", 8, 1943, 0) == [{"kind": "soviet-supply", "tokens": 80}],
		"苏军 1943 年 8 点：20 SP")
	expect.call(SupplyTables.supply("soviet", 12, 1944, 0) == [{"kind": "soviet-supply", "tokens": 88}],
		"苏军 1944 年 +1 只作用于补给表")
	expect.call(SupplyTables.supply("axis", 1, 1943, 0).is_empty(), "无效骰点无表行")


static func _check_soviet(expect: Callable, data: Dictionary) -> void:
	var record := _record(data, "soviet", 4.0)
	var rolled: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "supply-roll", "expectedRevision": record.revision,
			"action": {"type": "roll-campaign-supply"}}, data)
	expect.call(rolled.ok, rolled.get("errorMessage", "苏军补给表可掷"))
	if not rolled.ok:
		return
	record = rolled.value.record
	var award: Dictionary = record.state.reinforcement.window.supplyAward
	expect.call(int(award.grossTokens) == 80 and int(award.tokensToPlace) == 80,
		"seed 4 掷 8，苏军补给 20 SP")
	expect.call(int(award.dice.total) == 8 and award.dice.faces == [3, 5], "掷骰面 3+5")
	expect.call(int(record.state.rng.drawCount) == 2, "补给表消耗两骰")
	expect.call((record.state.reinforcement.window.rolls as Array).size() == 1
		and record.state.reinforcement.window.rolls[0].check == "supply", "写入 supply 掷骰记录")
	var plan := DnieperSupplyPhase.plan(record.state, data, "soviet")
	expect.call(plan.size() == 1 and plan[0].pool == "soviet-supply", "苏军单池")
	var sites := {}
	for site: Dictionary in plan[0].sites:
		sites[str(site.hex)] = site
	for hex: String in ["B16.28", "B35.17", "B53.1", "D55.9"]:
		expect.call(int(sites.get(hex, {}).get("minTokens", 0)) == 8, "方面军 HQ 至少 2 SP：%s" % hex)
	expect.call(sites.has("B16.35"), "B16.35 首回合书明入口")
	expect.call(not sites.has("B2.35"), "B2.35 要到 10 月 8 日")
	var placements := DnieperSupplyPhase.default_placements(record.state, data, "soviet")
	var total := 0
	for entry: Dictionary in placements:
		total += int(entry.tokens)
	expect.call(total == 80, "自动方案恰好 80T")
	expect.call(_tokens_at(placements, "B16.28") == 56, "B16.28 保留 56T 余量")
	expect.call(_tokens_at(placements, "B35.17") == 8 and _tokens_at(placements, "D55.9") == 8,
		"三个方面军 HQ 各 8T")

	var before := int(record.state.supplyDumps.soviet.get("B16.28", 0))
	var placed: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "supply-place", "expectedRevision": record.revision,
			"action": {"type": "place-campaign-supply", "placements": placements}}, data)
	expect.call(placed.ok, placed.get("errorMessage", "苏军补给可落格"))
	if not placed.ok:
		return
	record = placed.value.record
	expect.call(int(record.state.supplyDumps.soviet.get("B16.28", 0)) == before + 56,
		"B16.28 增加 56T")
	expect.call(record.state.reinforcement.window.segment == "variable-replacements",
		"补给落完进入补员段")
	expect.call(int(record.state.rng.drawCount) == 2, "落格不耗骰")


static func _check_axis(expect: Callable, data: Dictionary) -> void:
	var record := _record(data, "axis", 4.0)
	var rolled: Dictionary = DnieperCampaign.submit(record, "axis",
		{"id": "supply-roll-axis", "expectedRevision": record.revision,
			"action": {"type": "roll-campaign-supply"}}, data)
	expect.call(rolled.ok, rolled.get("errorMessage", "轴心补给表可掷"))
	if not rolled.ok:
		return
	record = rolled.value.record
	var award: Dictionary = record.state.reinforcement.window.supplyAward
	expect.call(int(award.grossTokens) == 60, "轴心 8 点：5 SP 城市 + 10 SP 集团军")
	var plan := DnieperSupplyPhase.plan(record.state, data, "axis")
	expect.call(plan.size() == 2, "轴心两池")
	var city_sites := {}
	for site: Dictionary in plan[0].sites:
		city_sites[str(site.hex)] = site
	expect.call(city_sites.has("A1.30") and city_sites.has("C55.5"), "Lvov 与 Odessa 可收城市补给")
	var placements := DnieperSupplyPhase.default_placements(record.state, data, "axis")
	var total := 0
	for entry: Dictionary in placements:
		total += int(entry.tokens)
	expect.call(total == 60, "轴心自动方案恰好 60T")

	var before := int(record.state.supplyDumps.axis.get("A1.30", 0))
	var placed: Dictionary = DnieperCampaign.submit(record, "axis",
		{"id": "supply-place-axis", "expectedRevision": record.revision,
			"action": {"type": "place-campaign-supply", "placements": placements}}, data)
	expect.call(placed.ok, placed.get("errorMessage", "轴心补给可落格"))
	if not placed.ok:
		return
	record = placed.value.record
	expect.call(int(record.state.supplyDumps.axis.get("A1.30", 0)) == before + 10,
		"A1.30 获得 10T 城市补给")
	expect.call(record.state.reinforcement.window.segment == "variable-replacements",
		"轴心补给落完进入补员段")


static func _record(data: Dictionary, side: String, seed: float) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, seed)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": side, "phase": "reinforcement"}
	record.state.reinforcement = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": "supply", "supplyAward": null, "rolls": []}}
	record.state.withdrawalSupplyDebt = {"axis": 0, "soviet": 0}
	return record


static func _tokens_at(placements: Array, hex: String) -> int:
	var total := 0
	for entry: Dictionary in placements:
		if str(entry.get("hex", "")) == hex:
			total += int(entry.get("tokens", 0))
	return total
