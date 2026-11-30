extends RefCounted

## OCS v4.3 §12.2 — 接力运输：同一阶段内已卸载的补给不得再次装载，
## 但可立即支用（§12.2b）。阶段戳判定在 `scripts/rules/series/supply_transport.gd`；
## 库存写入、空运历史兼容与菜单窗口留在作品层。

const SeriesTransport := preload("res://scripts/rules/series/supply_transport.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const WorkDumps := preload("res://works/third-winter/rules/supply_dumps.gd")
const TransportLoad := preload("res://works/third-winter/rules/transport_load.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")

const SERIES_PATH := "res://scripts/rules/series/supply_transport.gd"
const WORK_DUMPS_PATH := "res://works/third-winter/rules/supply_dumps.gd"
const WORK_LOAD_PATH := "res://works/third-winter/rules/transport_load.gd"
const WORK_AIR_PATH := "res://works/third-winter/rules/air_transport.gd"
const FIXTURE_REL := "../../../dist/godot/08-logistics.json"
const BUNDLE_REL := "../../../dist/godot/08-opening-data.json"

const CURSOR := {"turn": 1, "phasing": "soviet", "phase": "movement"}


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_phase_stamp(expect)
	_test_load_limits(expect)
	_test_work_delegates(expect)
	_test_legacy_history(expect)
	_test_integration(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("supply.transport")
	expect.call(not clause.is_empty(), "规则集登记补给运输条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §12.2", "补给运输条款覆盖 12.2")
	expect.call(not SeriesRules.RULES.has("supply.transport"), "仅 Godot 侧落地的补给运输不冒充两侧能力点")


static func _test_phase_stamp(expect: Callable) -> void:
	expect.call(SeriesTransport.same_phase(CURSOR, CURSOR.duplicate()), "同回合同阵营同阶段视为同阶段")
	expect.call(not SeriesTransport.same_phase(CURSOR, {"turn": 2, "phasing": "soviet", "phase": "movement"}),
		"跨回合不视为同阶段")
	expect.call(not SeriesTransport.same_phase(CURSOR, {"turn": 1, "phasing": "axis", "phase": "movement"}),
		"换阵营不视为同阶段")
	expect.call(not SeriesTransport.same_phase(CURSOR, {"turn": 1, "phasing": "soviet", "phase": "supply"}),
		"换阶段不视为同阶段")
	var stamp := {"turn": 1, "phasing": "soviet", "phase": "movement", "tokens": 8}
	expect.call(SeriesTransport.restricted_tokens(10, stamp, CURSOR) == 8, "同阶段受限量为卸载量")
	expect.call(SeriesTransport.restricted_tokens(5, stamp, CURSOR) == 5, "受限量不超过库存")
	expect.call(SeriesTransport.restricted_tokens(10, stamp, {"turn": 2, "phasing": "soviet", "phase": "movement"}) == 0,
		"进入新回合后解除受限")
	expect.call(SeriesTransport.restricted_tokens(10, null, CURSOR) == 0, "无卸货戳即无受限")


static func _test_load_limits(expect: Callable) -> void:
	expect.call(SeriesTransport.loadable_tokens(10, 8) == 2, "可再装量剔除本阶段卸载量")
	expect.call(SeriesTransport.loadable_tokens(10, 0) == 10, "未卸载时全部可装")
	expect.call(SeriesTransport.loadable_tokens(10, 12) == 0, "受限量超过库存不出现负数")
	expect.call(SeriesTransport.stock_refusal(2, 10, 8) == false, "装 2 不大于可再装量 2")
	expect.call(SeriesTransport.stock_refusal(3, 10, 8) == true, "装 3 超过可再装量 2 被拒")
	expect.call(SeriesTransport.capacity_refusal(2, 3, 8) == false, "货载加装载不超过运力")
	expect.call(SeriesTransport.capacity_refusal(3, 6, 8) == true, "货载加装载超过运力被拒")
	expect.call(SeriesTransport.spend_restricted(8, 3) == 5, "支用先消耗本阶段卸载量")
	expect.call(SeriesTransport.spend_restricted(2, 3) == 0, "支用超过受限量时归零")


static func _test_work_delegates(expect: Callable) -> void:
	var dumps_source := FileAccess.get_file_as_string(WORK_DUMPS_PATH)
	expect.call(dumps_source.contains("res://scripts/rules/series/supply_transport.gd"),
		"作品补给堆引用通规运输模块")
	expect.call(dumps_source.contains("SeriesTransport."), "作品阶段戳与支用调用通规判定")
	var load_source := FileAccess.get_file_as_string(WORK_LOAD_PATH)
	expect.call(load_source.contains("SeriesTransport.stock_refusal"), "陆运装载用通规可装量判定")
	expect.call(load_source.contains("SeriesTransport.capacity_refusal"), "陆运装载用通规运力判定")
	var air_source := FileAccess.get_file_as_string(WORK_AIR_PATH)
	expect.call(air_source.contains("SeriesTransport.stock_refusal"), "空运装载用通规可装量判定")


static func _test_legacy_history(expect: Callable) -> void:
	var state := {"cursor": CURSOR.duplicate(true), "airHistory": [{
		"turn": 1, "phasing": "soviet", "phase": "movement",
		"side": "soviet", "target": {"kind": "hex", "hex": "s2.14"},
		"airlift": {"source": null, "unloading": {"delivered": 3}},
	}]}
	var dump := {"side": "soviet", "location": "on-map", "tokens": 6}
	expect.call(WorkDumps.unloaded_tokens(state, "soviet:hex:s2.14", dump) == 3,
		"旧存档空运历史仍折算本阶段受限量")
	expect.call(WorkDumps.unloaded_tokens(state, "soviet:hex:s1.14", dump) == 0,
		"其他格的旧投送不计入")


static func _test_integration(expect: Callable) -> void:
	var fixture := _read_json(FIXTURE_REL)
	var bundle := _read_json(BUNDLE_REL)
	var base: Dictionary = fixture.get("scenarios", [{}])[0].get("base", {})
	expect.call(not base.is_empty() and not bundle.is_empty(), "08 后勤对照与数据包可读（12.2 接力运输）")
	if base.is_empty() or bundle.is_empty():
		return
	var state: Dictionary = base.duplicate(true)
	state.dumps["soviet:hex:s1.14"]["unloaded"] = {
		"turn": 1, "phasing": "soviet", "phase": "movement", "tokens": 8}
	var load := {"type": "load-transport", "unitId": "A", "tokens": 3}
	var refused: Dictionary = TransportLoad.check(state, "soviet", load, bundle)
	expect.call(not refused.ok and str(refused.get("errorCode", "")) == "transport_capacity",
		"装载本阶段刚到货的 3T 被拒 · " + str(refused.get("errorCode", "")))
	load.tokens = 2
	var allowed: Dictionary = TransportLoad.check(state, "soviet", load, bundle)
	expect.call(allowed.ok, "只装旧存 2T 放行 · " + str(allowed.get("errorCode", "")))
	var spent: Dictionary = WorkDumps.spend(state, "soviet:hex:s1.14",
		state.dumps["soviet:hex:s1.14"], 8)
	state.dumps["soviet:hex:s1.14"] = spent
	load.tokens = 2
	var after: Dictionary = TransportLoad.check(state, "soviet", load, bundle)
	expect.call(after.ok, "支用本阶段卸载的 8T 后剩余 2T 可装（§12.2b 立即支用） · "
		+ str(after.get("errorCode", "")))


static func _read_json(relative: String) -> Dictionary:
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var read: Dictionary = JsonFile.read((base + "/" + relative).simplify_path())
	if read.get("ok", false):
		return read.value.document
	return {}
