extends RefCounted

## OCS v4.3 通规规则集契约：三层覆盖、来源追溯、拒绝码前缀、开局 fail-fast 与清单校验。
## TypeScript 对照：packages/series/tests/contracts.test.mjs。

const Rules := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Constants := preload("res://scripts/rules/series/constants.gd")
const Manifests := preload("res://scripts/rules/series/contracts/manifest.gd")
const Fuel := preload("res://works/third-winter/rules/fuel.gd")
const TableLoader := preload("res://scripts/rules/series/table_loader.gd")
const CombatSteps := preload("res://scripts/rules/series/combat_steps.gd")
const LossOrder := preload("res://scripts/rules/series/combat_loss_order.gd")
const SeriesFuel := preload("res://scripts/rules/series/fuel.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_check_constants(expect)
	_check_compile(expect)
	_check_overrides(expect)
	_check_refusals(expect)
	_check_tables(expect)
	_check_steps(expect)
	_check_loss_order(expect)
	_check_fuel(expect)
	_check_manifests(expect)


static func _check_constants(expect: Callable) -> void:
	for key: String in Constants.VALUES:
		expect.call(str(Constants.VALUES[key].rule).begins_with("OCS v4.3 "), "%s 带通规条款前缀" % key)
		expect.call(Constants.VALUES[key].get("overridableAt", []).is_empty(), "%s 默认不许高层覆盖" % key)
	expect.call(Constants.value_of("stacking.combatReLimit") == 10, "4.8a 堆叠上限为 10 RE")
	expect.call(Constants.value_of("fuel.singleUnitT") == 1, "12.5c 单单位加油 1T")
	expect.call(Fuel.SINGLE_UNIT_FUEL_COST == Constants.value_of("fuel.singleUnitT"),
		"作品燃料常量与通规登记同值")


static func _check_compile(expect: Callable) -> void:
	var compiled := Rules.compile("4.3", [])
	expect.call(compiled.ok, "无覆盖时可按 OCS v4.3 编译")
	if not compiled.ok:
		return
	expect.call(compiled.value.is_read_only() and compiled.value.constants.is_read_only(),
		"编译结果与常量表冻结")
	var limit := Rules.constant(compiled.value, "stacking.combatReLimit")
	expect.call(limit.ok and limit.value.value == 10 and limit.value.layer == "series"
		and limit.value.rule == "OCS v4.3 §4.8a", "默认值追溯为通规来源")
	var table := Rules.table(compiled.value, "crt")
	expect.call(table.ok and table.value.layer == "series" and table.value.rule == "OCS v4.3 §9.9",
		"通规表登记 CRT 条款")
	var description := Rules.describe(compiled.value)
	expect.call(description.workId == null and description.scenarioId == null, "未覆盖时无作品与剧本 id")
	expect.call(Rules.constant(compiled.value, "stacking.unknown").get("errorCode") == "series:ruleset-unknown-key",
		"读取未登记常量失败")


static func _check_overrides(expect: Callable) -> void:
	var work := {
		"layer": "work", "id": "third-winter", "rulePrefix": "TTW SR", "codePrefix": "ttw:",
		"constants": {"movement.volgaIceCost": {"add": 2, "rule": "TTW SR §1.6"}},
		"judges": {"airMission": {"rule": "TTW SR §3.2", "veto": func(_facts): return null}},
		"provides": {"weather": {"rows": 3}},
	}
	var scenario := {
		"layer": "scenario", "id": "08-korsun-pocket", "rulePrefix": "TTW S08", "codePrefix": "s08:",
		"constants": {"movement.volgaIceCost": {"value": 3, "rule": "TTW S08 p.54"}},
		"judges": {"airMission": {"rule": "TTW S08 p.53", "veto": func(facts):
			if facts.get("date") == "1944-02-01":
				return {"code": "s08:air-mission-window-closed", "message": "剧本期限已过"}
			return null}},
		"provides": {"victory": {"levels": 3}},
	}
	var compiled := Rules.compile("4.3", [work, scenario], {}, ["weather", "victory"])
	expect.call(compiled.ok, "专规加剧本可编译且提供项齐备")
	if not compiled.ok:
		return
	var ice := Rules.constant(compiled.value, "movement.volgaIceCost")
	expect.call(ice.ok and ice.value.value == 3 and ice.value.layer == "scenario"
		and ice.value.rule == "TTW S08 p.54", "剧本覆盖生效并保留条款")
	var work_only := Rules.compile("4.3", [work])
	expect.call(work_only.ok and Rules.constant(work_only.value, "movement.volgaIceCost").value.layer == "work",
		"专规新增常量追溯为专规来源")
	var description := Rules.describe(compiled.value)
	expect.call(description.workId == "third-winter" and description.scenarioId == "08-korsun-pocket",
		"描述返回作品与剧本 id")
	expect.call(description.provides.size() == 2, "提供项合并为两条")
	expect.call(description.judges.airMission.size() == 2, "否决链按层登记两条")


static func _check_refusals(expect: Callable) -> void:
	var base_work := {
		"layer": "work", "id": "third-winter", "rulePrefix": "TTW SR", "codePrefix": "ttw:",
		"constants": {"movement.volgaIceCost": {"add": 2, "rule": "TTW SR §1.6"}},
	}
	var cases := [
		[{"seriesVersion": "4.2"}, "series:ruleset-version"],
		[{"work": _with(base_work, "constants", {"combat.newRule": {"value": 1, "rule": "TTW SR §9.1"}})},
			"series:ruleset-unknown-constant"],
		[{"work": _with(base_work, "constants", {"stacking.combatReLimit": {"add": 1, "rule": "TTW SR §4.8a"}})},
			"series:ruleset-constant-add-forbidden"],
		[{"work": _with(base_work, "constants", {"movement.volgaIceCost": {"add": 1, "rule": "OCS v4.3 §1.6"}})},
			"series:ruleset-rule-prefix"],
		[{"work": _with(base_work, "codePrefix", "s08:")}, "series:ruleset-code-prefix"],
		[{"work": _with(base_work, "tables", {"crt": {"value": {}, "rule": "TTW SR §9.1"}})},
			"series:ruleset-override-forbidden"],
		[{"work": _with(base_work, "tables", {"unknown": {"value": {}, "rule": "TTW SR §9.1"}})},
			"series:ruleset-table-unknown"],
		[{"requiredProvides": ["victory"]}, "series:ruleset-missing-provide"],
	]
	for entry: Array in cases:
		var input: Dictionary = entry[0]
		var result := Rules.compile(str(input.get("seriesVersion", "4.3")),
			[] if not input.has("work") else [input.work], {}, input.get("requiredProvides", []))
		expect.call(not result.ok and result.get("errorCode") == entry[1], str(entry[1]))
	var scenario_on_work := Rules.compile("4.3", [base_work,
		{"layer": "scenario", "id": "08-korsun-pocket", "rulePrefix": "TTW S08", "codePrefix": "s08:",
			"constants": {"movement.volgaIceCost": {"value": 3, "rule": "TTW S08 p.54"}}}])
	expect.call(scenario_on_work.ok, "剧本覆盖专规新增常量允许")
	var stacking_override := Rules.compile("4.3", [base_work, {
		"layer": "scenario", "id": "09-kirovograd-armor-defense", "rulePrefix": "TTW S09", "codePrefix": "s09:",
		"constants": {"stacking.combatReLimit": {"value": 12, "rule": "TTW S09 p.62"}}}])
	expect.call(not stacking_override.ok and stacking_override.get("errorCode") == "series:ruleset-override-forbidden",
		"剧本不得改通规堆叠上限")
	var chained := Rules.compile("4.3", [{
		"layer": "work", "id": "third-winter", "rulePrefix": "TTW SR", "codePrefix": "ttw:",
		"judges": {"airMission": {"rule": "TTW SR §3.2", "veto": func(_facts): return null}},
	}, {
		"layer": "scenario", "id": "08-korsun-pocket", "rulePrefix": "TTW S08", "codePrefix": "s08:",
		"judges": {"airMission": {"rule": "TTW S08 p.53", "veto": func(facts):
			if facts.get("date") == "1944-02-01":
				return {"code": "s08:air-mission-window-closed", "message": "剧本期限已过"}
			return null}},
	}])
	expect.call(chained.ok, "否决链可编译")
	if not chained.ok:
		return
	var open_mission := Rules.veto(chained.value, "airMission", {"date": "1944-01-28"})
	expect.call(open_mission.ok and open_mission.value == null, "窗口内无否决")
	var refusal := Rules.veto(chained.value, "airMission", {"date": "1944-02-01"})
	expect.call(refusal.ok and refusal.value.code == "s08:air-mission-window-closed"
		and refusal.value.layer == "scenario" and refusal.value.rule == "TTW S08 p.53",
		"剧本否决带来源")
	var bad_prefix := Rules.compile("4.3", [{
		"layer": "work", "id": "third-winter", "rulePrefix": "TTW SR", "codePrefix": "ttw:",
		"judges": {"airMission": {"rule": "TTW SR §3.2", "veto": func(_facts):
			return {"code": "air-mission-denied", "message": "缺前缀"}}},
	}])
	var bad_refusal := Rules.veto(bad_prefix.value, "airMission", {})
	expect.call(not bad_refusal.ok and bad_refusal.get("errorCode") == "series:ruleset-code-prefix",
		"缺前缀的拒绝码被拒")


static func _check_tables(expect: Callable) -> void:
	var loaded := TableLoader.load_table("crt",
		["res://../../../packages/series/data/tables"], "OCS v4.3 §9.9")
	expect.call(loaded.ok, "通规表可从通规数据目录装载")
	if not loaded.ok:
		return
	expect.call(loaded.value.layer == "series" and loaded.value.rule == "OCS v4.3 §9.9",
		"装载结果带通规层与条款")
	expect.call(loaded.value.value.get("seriesVersion") == "4.3"
		and loaded.value.value.get("rule") == "OCS v4.3 §9.9", "数据文件自带通规版本与条款")
	var compiled := Rules.compile("4.3", [], {"crt": loaded.value.value})
	expect.call(compiled.ok, "装载后的表可交给规则集编译")
	if not compiled.ok:
		return
	var table := Rules.table(compiled.value, "crt")
	expect.call(table.ok and table.value.layer == "series" and table.value.value == loaded.value.value,
		"编译后的表值与数据层同源")
	var missing := TableLoader.load_table("unknown", ["res://../../../dist"])
	expect.call(not missing.ok and missing.get("errorCode") == "series:table-missing",
		"缺表返回稳定错误码")


static func _check_steps(expect: Callable) -> void:
	expect.call(CombatSteps.STEPS.size() == 7, "正规战斗七步登记为 7 步")
	expect.call(CombatSteps.initial() == "defender-supply", "首步为守方补给")
	var chain: Array = []
	var step := CombatSteps.initial()
	while step != "":
		chain.append(step)
		step = CombatSteps.next(step)
	expect.call(chain == CombatSteps.STEPS, "next 串起完整七步")
	expect.call(CombatSteps.next("advance") == "", "进击后战斗结束")
	expect.call(CombatSteps.owner("defender-supply") == "defender"
		and CombatSteps.owner("attacker-result") == "attacker"
		and CombatSteps.action("advance") == "advance-after-combat", "责任方与窗口动作固定")
	expect.call(CombatSteps.owner("unknown") == "" and CombatSteps.action("unknown") == "",
		"未知步骤无责任方")


static func _check_loss_order(expect: Callable) -> void:
	var remaining := {"a": 2, "b": 1}
	var spread := LossOrder.validate(remaining, "a", ["a", "b", "a"], 3)
	expect.call(spread.ok and int(spread.value.allocation.a) == 2
		and int(spread.value.allocation.b) == 1, "损失先各摊一点再第二点")
	var leader := LossOrder.validate(remaining, "a", ["b"], 1)
	expect.call(not leader.ok and leader.get("errorCode") == "loss_order_leader",
		"首点须由行动值单位承受")
	var uneven := LossOrder.validate(remaining, "a", ["a", "a"], 2)
	expect.call(not uneven.ok and uneven.get("errorCode") == "loss_order_round_robin",
		"第二点前必须均摊")
	var short := LossOrder.validate(remaining, "a", ["a"], 2)
	expect.call(not short.ok and short.get("errorCode") == "loss_order_leader",
		"漏分损失被拒")


static func _check_fuel(expect: Callable) -> void:
	var open := SeriesFuel.bulk_window_open("playing", "player-turn", "axis", "movement", "axis",
		false, false, "dry", 0)
	expect.call(open, "批量油窗口：本方移动段可购买")
	var combat := SeriesFuel.bulk_window_open("playing", "player-turn", "axis", "movement", "axis",
		true, false, "dry", 0)
	expect.call(not combat, "批量油窗口：有在结算战斗时关闭")
	var thaw := SeriesFuel.bulk_window_open("playing", "player-turn", "axis", "movement", "axis",
		false, false, "thaw", 0)
	expect.call(not thaw, "批量油窗口：解冻地面时关闭")
	expect.call(SeriesFuel.total_tokens([{"tokens": 1}, {"tokens": 3}]) == 4, "付款合计 4T")
	expect.call(SeriesFuel.distinct_sources([{"dumpId": "d1"}, {"dumpId": "d1"},
		{"dumpId": "d2"}]) == 2, "不同油源计数")


static func _check_manifests(expect: Callable) -> void:
	var work := {
		"schemaVersion": 1, "workId": "third-winter", "name": "第三冬",
		"series": {"version": "4.3", "implementationVersion": 1},
		"workRules": {"prefix": "TTW SR", "version": "Living", "document": "第三冬 Living 专规"},
		"capabilities": ["ground.terrain-cost", "supply.trace"],
		"data": {"version": "2026-11-30", "fingerprint": "pending"},
		"scenarios": [{"scenarioId": "08-korsun-pocket", "path": "scenarios/08-korsun-pocket/scenario.json",
			"status": "playable"}],
	}
	var scenario := {
		"schemaVersion": 1, "scenarioId": "08-korsun-pocket", "workId": "third-winter", "name": "瓶中蝎",
		"status": "playable", "seriesVersion": "4.3", "implementationVersion": 1,
		"requiredSeriesRules": ["supply.trace"], "provides": ["opening"],
		"data": {"version": "2026-11-30", "fingerprint": "sha256:89cf03d28c3548f0"},
	}
	var valid_work := Manifests.validate_work(work)
	expect.call(valid_work.ok and valid_work.value.scenarios.size() == 1, "作品清单结构通过")
	var valid_scenario := Manifests.validate_scenario(scenario, "third-winter", work.capabilities)
	expect.call(valid_scenario.ok and valid_scenario.value.seriesVersion == "4.3", "剧本清单结构通过")
	var wrong_version := Manifests.validate_scenario(_with(scenario, "seriesVersion", "4.2"), "third-winter")
	expect.call(not wrong_version.ok and wrong_version.get("errorCode") == "series:manifest-seriesVersion",
		"剧本通规版本不符被拒")
	var missing_capability := Manifests.validate_scenario(
		_with(scenario, "requiredSeriesRules", ["supply.unknown"]), "third-winter", work.capabilities)
	expect.call(not missing_capability.ok
		and missing_capability.get("errorCode") == "series:manifest-requiredSeriesRules",
		"剧本要求未接能力被拒")
	var bad_status := Manifests.validate_scenario(_with(scenario, "status", "ready"), "third-winter")
	expect.call(not bad_status.ok and bad_status.get("errorCode") == "series:manifest-status",
		"未知剧本状态被拒")
	var missing_work_id := Manifests.validate_work({"schemaVersion": 1})
	expect.call(not missing_work_id.ok and missing_work_id.get("errorCode") == "series:manifest-workId",
		"缺 workId 的作品清单被拒")
	var bad_path := Manifests.validate_work(_with(work, "scenarios", [{
		"scenarioId": "08-korsun-pocket", "path": "scenarios/08/scenario.json", "status": "playable"}]))
	expect.call(not bad_path.ok and bad_path.get("errorCode") == "series:manifest-scenarios.path",
		"清单路径不符被拒")


static func _with(source: Dictionary, key: String, value: Variant) -> Dictionary:
	var copy := source.duplicate(true)
	copy[key] = value
	return copy
