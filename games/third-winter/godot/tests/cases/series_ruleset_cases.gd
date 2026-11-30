extends RefCounted

const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")

const REQUIRED := [SeriesRules.GROUND_TERRAIN, SeriesRules.GROUND_MODES,
	SeriesRules.GROUND_STACKING, SeriesRules.SUPPLY_TRACE, SeriesRules.SUPPLY_ATTRITION]
const UNIT := "campaign-setup:1"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var resolved := SeriesRules.resolve("4.3", {"proportionalLoss": false}, REQUIRED)
	expect.call(resolved.ok, "OCS v4.3 可装配五项通规能力")
	if resolved.ok:
		var active: Dictionary = resolved.value
		expect.call(active.is_read_only() and active.bindings.is_read_only() and active.options.is_read_only(),
			"开局后通规装配固定")
		expect.call(active.options == {"proportionalLoss": false, "supplyCaches": false},
			"已有声明和缺省选项均解析为禁用")
	for declaration: Array in [
		["4.2", {}, [], "series_rules_version"],
		["4.3", [], [], "series_rules_declaration"],
		["4.3", {}, {}, "series_rules_declaration"],
		["4.3", {"typo": false}, [], "series_rules_option_unknown"],
		["4.3", {"supplyCaches": "false"}, [], "series_rules_option_value"],
		["4.3", {"supplyCaches": true}, [], "series_rules_option_unavailable"],
		["4.3", {"proportionalLoss": true}, [], "series_rules_option_unavailable"],
		["4.3", {}, ["supply.unknown"], "series_rules_capability"],
	]:
		var result := SeriesRules.resolve(declaration[0], declaration[1], declaration[2])
		expect.call(not result.ok and result.get("errorCode") == declaration[3], str(declaration[3]))
	var first := _check_opening(expect, "08", "08-korsun-pocket")
	var second := _check_opening(expect, "01", "01-dnepr-battles")
	expect.call(not first.is_empty() and first == second, "08 与 01 开局采用同一份通规版本、选项和来源")


static func _check_opening(expect: Callable, code: String, scenario: String) -> Dictionary:
	var path := "../../../dist/godot/%s-opening-data.json" % code
	var loaded := ScorpionData.read_for(path, scenario)
	expect.call(loaded.ok, loaded.get("errorMessage", "%s 实际开局数据可读" % code))
	if not loaded.ok:
		return {}
	var data: Dictionary = loaded.value
	data["requiredSeriesRules"] = REQUIRED
	var invalid := data.duplicate()
	invalid["rulesVersion"] = "4.2"
	var blocked := LocalSession.open(invalid, 9.0)
	expect.call(not blocked.ok and blocked.get("errorCode") == "series_rules_version"
		and str(blocked.get("errorMessage")).contains("third-winter／" + scenario),
		"%s 拒绝未知版本并给出作品和剧本" % code)
	var invalid_save := LocalSession.resume(invalid, {})
	expect.call(not invalid_save.ok and invalid_save.get("errorCode") == "series_rules_version",
		"%s 续档同样拒绝未知版本" % code)
	invalid["rulesVersion"] = "4.3"
	invalid["requiredSeriesRules"] = ["supply.unknown"]
	var missing := LocalSession.open(invalid, 9.0)
	expect.call(not missing.ok and missing.get("errorCode") == "series_rules_capability",
		"%s 缺少必需能力时拒绝开局" % code)
	var opened := LocalSession.open(data, 9.0)
	expect.call(opened.ok, opened.get("errorMessage", "%s 通规装配后可开局" % code))
	if not opened.ok:
		return {}
	var session: RefCounted = opened.value
	var before: Dictionary = session.record().duplicate(true)
	var description: Dictionary = session.dispatch({"kind": "describe-series-rules"})
	expect.call(description.ok, "%s 会话可查询本局通规来源" % code)
	if not description.ok:
		return {}
	var sources: Dictionary = description.value
	expect.call(sources.series == "OCS" and sources.version == "4.3" and sources.implementationVersion == 1
		and sources.rules.size() == SeriesRules.RULES.size(), "%s 返回完整版本与能力清单" % code)
	for point: String in REQUIRED:
		var implementation := SeriesRules.implementation(session._data, point)
		var rule: Dictionary = sources.rules.get(point, {})
		expect.call(str(rule.get("source")).begins_with("OCS v4.3 §") and rule.get("module") == implementation.resource_path,
			"%s 的 %s 来源来自实际绑定" % [code, point])
	var request := {"kind": "describe-series-rules", "point": SeriesRules.SUPPLY_TRACE, "revision": -1}
	var trace: Dictionary = session.dispatch(request)
	expect.call(trace.ok and trace.value.rules.keys() == [SeriesRules.SUPPLY_TRACE]
		and trace.value.rules[SeriesRules.SUPPLY_TRACE].source.contains("§12.6"),
		"%s 可按规则点查追溯补给条款，无需最新修订" % code)
	var unknown: Dictionary = session.dispatch({"kind": "describe-series-rules", "point": "supply.unknown"})
	expect.call(not unknown.ok and unknown.get("errorCode") == "series_rules_capability", "%s 拒绝未知查询" % code)
	if trace.ok:
		trace.value.options["supplyCaches"] = true
		trace.value.rules.clear()
	var queried_again: Dictionary = session.dispatch(request)
	expect.call(queried_again.ok and not queried_again.value.options.supplyCaches
		and queried_again.value.rules.size() == 1, "%s 查询结果与本局生效绑定隔离" % code)
	expect.call(session.record() == before and not data.has(SeriesRules.DATA_KEY), "%s 查询与装配不改动记录或原始数据" % code)
	var resumed := LocalSession.resume(data, before)
	expect.call(resumed.ok, "%s 可用原有存档结构恢复本局通规" % code)
	if resumed.ok:
		var restored: Dictionary = resumed.value.dispatch({"kind": "describe-series-rules"})
		expect.call(restored.ok and restored.value == sources and resumed.value.record() == before,
			"%s 续档重建同一规则集且不改动记录" % code)
	if code == "01":
		_check_move(expect, data, before)
	return sources


static func _check_move(expect: Callable, data: Dictionary, record: Dictionary) -> void:
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	var resumed := LocalSession.resume(data, record)
	expect.call(resumed.ok, "01 移动窗口可装配并恢复")
	if not resumed.ok:
		return
	var session: RefCounted = resumed.value
	var picked: Dictionary = session.dispatch({"kind": "select-unit", "unitId": UNIT})
	expect.call(picked.ok, "01 装配通规后选中待移动步兵")
	var point: Array = data.view.hexLayout.hexes["D59.30"]
	var moved: Dictionary = session.dispatch({"kind": "board-left", "x": float(point[0]),
		"y": float(point[1]), "confirm": true})
	expect.call(moved.ok and session.state().opening.units[UNIT].hex == "D59.30"
		and session.revision() == record.revision + 1, "01 从地图预检到移动结算使用本局通规")
