extends RefCounted

## 第三冬剧本可玩性声明（Godot 作品层）的契约用例。
## 对齐点：01 全图、09 D 图窗口（列 1–31、行 23–35）、02–07 数据包图幅、08 独立小图。

const Registry := preload("res://works/third-winter/scenarios/scenario_registry.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registry(expect)
	_test_play_areas(expect)
	_test_data_declarations(expect)
	_test_nine_status(expect)
	_test_validation_rejects(expect)


static func _test_registry(expect: Callable) -> void:
	var loaded := Registry.load_registry()
	expect.call(loaded.ok, "剧本登记表可读且通过校验%s" % _detail(loaded))
	if not loaded.ok:
		return
	expect.call(loaded.value.scenarios.size() == 9, "登记表覆盖 01–09 九个剧本 (%d)" % loaded.value.scenarios.size())
	expect.call(Registry.scenario("01-dnepr-battles").ok, "登记表可按剧本号取 01")
	expect.call(Registry.scenario("99-unknown").get("errorCode") == "registry_scenario_unknown",
		"登记表拒绝未知剧本号")


static func _test_play_areas(expect: Callable) -> void:
	var all_map := Registry.play_area("01-dnepr-battles")
	expect.call(all_map.ok and str(all_map.value.kind) == "all-map", "01 与 play-area.ts 同为全图")
	var window := Registry.play_area("09-kirovograd-armor-defense")
	expect.call(window.ok and str(window.value.kind) == "panel-window", "09 为 D 图窗口")
	if window.ok:
		expect.call(str(window.value.panel) == "D", "09 窗口在 D 图")
		expect.call(JSON.stringify(window.value.columns) == JSON.stringify([1, 31])
			and JSON.stringify(window.value.rows) == JSON.stringify([23, 35]),
			"09 窗口列 1–31、行 23–35 与 TS 一致")
		expect.call(Registry.window_contains(window.value, 1, 23), "09 窗口包含左上格")
		expect.call(Registry.window_contains(window.value, 31, 35), "09 窗口包含右下格")
		expect.call(not Registry.window_contains(window.value, 32, 35), "09 窗口拒绝窗口外列")
		expect.call(not Registry.window_contains(window.value, 31, 36), "09 窗口拒绝窗口外行")
	var scorpion := Registry.play_area("08-korsun-pocket")
	expect.call(scorpion.ok and str(scorpion.value.kind) == "separate-map", "08 为独立小图")
	var panels := {
		"02-gotterdammerung": ["A", "B", "C", "D"],
		"03-red-thunder": ["A", "C"],
		"04-mansteins-fire-brigade": ["A"],
		"05-ii-ss-pz-corps-strike": ["A"],
		"06-rumanian-finish": ["C"],
		"07-hubes-pocket": ["A"],
	}
	for scenario_id: String in panels:
		var area := Registry.play_area(scenario_id)
		expect.call(area.ok and str(area.value.kind) == "panels", "%s 的图幅为 panels" % scenario_id)
		if area.ok:
			expect.call(Registry.panels_of(area.value) == panels[scenario_id],
				"%s 图幅 %s 与数据包一致" % [scenario_id, str(panels[scenario_id])])


static func _test_data_declarations(expect: Callable) -> void:
	for number in range(2, 8):
		var scenario_id := _id_of(number)
		var entry := Registry.scenario(scenario_id)
		expect.call(entry.ok, "登记表包含剧本 %s" % scenario_id)
		if not entry.ok:
			continue
		expect.call(str(entry.value.data.source) == "scenario-pack", "%s 数据来源为数据包" % scenario_id)
		expect.call(Registry.missing_data_files(entry.value).is_empty(),
			"%s 数据包六类文件声明齐全" % scenario_id)
		expect.call(str(entry.value.dataStatus) == "wired", "%s 数据面已接入作品层" % scenario_id)
		expect.call(bool(entry.value.playable), "%s 作品层可进入" % scenario_id)
	var first := Registry.scenario("01-dnepr-battles")
	expect.call(first.ok and bool(first.value.playable), "01 标为可玩")
	expect.call(str(first.value.victory.rule) == "campaign_vp", "01 胜利口径为 campaign_vp")
	expect.call(str(first.value.events) == "scenario-01-shared", "01 使用共享事件表")
	var second := Registry.scenario("02-gotterdammerung")
	expect.call(str(second.value.victory.rule) == "campaign_vp", "02 胜利口径为 campaign_vp")
	var sixth := Registry.scenario("06-rumanian-finish")
	expect.call(str(sixth.value.events) == "none", "06 声明不使用随机事件")
	var seventh := Registry.scenario("07-hubes-pocket")
	expect.call(str(seventh.value.victory.rule) == "vp_threshold", "07 胜利口径为 vp_threshold")


static func _test_nine_status(expect: Callable) -> void:
	var entry := Registry.scenario("09-kirovograd-armor-defense")
	expect.call(entry.ok, "登记表包含剧本 09")
	if entry.ok:
		expect.call(not bool(entry.value.playable), "09 的 Godot 作品层入口尚未接通")
		expect.call(str(entry.value.dataStatus) == "declared", "09 的 Godot 数据面仍为 declared")
	var raw := FileAccess.get_file_as_string("res://../scenarios/09-kirovograd-armor-defense/scenario.json")
	var manifest: Variant = JSON.parse_string(raw)
	expect.call(manifest is Dictionary, "09 剧本清单可读")
	if manifest is Dictionary:
		expect.call(str(manifest.get("status", "")) == "playable", "09 作品声明为 playable")
		expect.call(str(manifest.get("data", {}).get("fingerprint", "")).begins_with("sha256:"),
			"09 作品声明已填指纹")


static func _test_validation_rejects(expect: Callable) -> void:
	var document := _minimal_document()
	expect.call(Registry.validate(document).ok, "最小登记表通过校验")
	var duplicate := _minimal_document()
	(duplicate.scenarios as Array).append((duplicate.scenarios as Array)[0].duplicate(true))
	expect.call(_has_code(Registry.validate(duplicate), "registry_duplicate_id"), "拒绝重复剧本号")
	var unknown_panel := _minimal_document()
	unknown_panel.scenarios[0].playArea = {"kind": "panels", "panels": ["Z"]}
	expect.call(_has_code(Registry.validate(unknown_panel), "registry_panel_unknown"), "拒绝未知图幅")
	var bad_window := _minimal_document()
	bad_window.scenarios[0].playArea = {"kind": "panel-window", "panel": "D", "columns": [31, 1], "rows": [23, 35]}
	expect.call(_has_code(Registry.validate(bad_window), "registry_bounds"), "拒绝倒置窗口边界")
	var false_playable := _minimal_document()
	false_playable.scenarios[0].playable = true
	false_playable.scenarios[0].dataStatus = "declared"
	expect.call(_has_code(Registry.validate(false_playable), "registry_playable_status"),
		"playable 为真时数据状态须为 wired")
	var bad_equivalence := _minimal_document()
	bad_equivalence.scenarios[0].scenarioId = "01-dnepr-battles"
	bad_equivalence.scenarios[0].number = 1
	bad_equivalence.scenarios[0].playArea = {"kind": "panels", "panels": ["A"]}
	expect.call(_has_code(Registry.validate(bad_equivalence), "registry_equivalence"),
		"01 的可玩区必须与 play-area.ts 同为全图")


static func _id_of(number: int) -> String:
	return "0%d-%s" % [number, ["gotterdammerung", "red-thunder", "mansteins-fire-brigade",
		"ii-ss-pz-corps-strike", "rumanian-finish", "hubes-pocket"][number - 2]]


static func _minimal_document() -> Dictionary:
	return {
		"schema": "ttw-scenario-registry-v1",
		"workId": "third-winter",
		"scenarios": [{
			"scenarioId": "05-ii-ss-pz-corps-strike", "number": 5, "playable": false,
			"dataStatus": "declared",
			"playArea": {"kind": "panels", "panels": ["A"]},
			"data": {"source": "external", "pack": "", "files": []},
			"victory": {"rule": "objective"},
			"events": "pending",
		}],
	}


static func _has_code(result: Dictionary, code: String) -> bool:
	for error: Dictionary in result.get("errors", []):
		if str(error.get("code")) == code:
			return true
	return false


static func _detail(result: Dictionary) -> String:
	if result.ok:
		return ""
	var first: Array = result.get("errors", [])
	return "" if first.is_empty() else " · %s" % str(first[0].get("message"))
