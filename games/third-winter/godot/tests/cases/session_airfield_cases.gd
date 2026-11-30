extends RefCounted

## 机场施工命令（OCS v4.3 §15.2–15.4）经 `ScorpionMatch.submit` 的真实入口与侧栏菜单。
## 局面来自 08 初设数据包：轴心 HQ `setup:hq:id:4129:1` 在 `s15.01`（格内 16T 补给堆），
## 轴心机场 `s13.11`（2 级，HQ `setup:hq:id:4141:1` 同格），苏军机场 `s18.07`（1 级）。
## 入口契约：static func run(ctx: Dictionary) -> void。

const JsonFile := preload("res://scripts/data/json_file.gd")
const ScorpionMatch := preload("res://works/third-winter/scenarios/08-korsun-pocket/scorpion_match.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")

const BUNDLE_REL := "../../../dist/godot/08-opening-data.json"
const HQ := "setup:hq:id:4129:1"
const HQ_REDUCE := "setup:hq:id:4141:1"
const BUILD_HEX := "s15.01"
const REDUCE_HEX := "s13.11"
const ENEMY_HEX := "s18.07"
const DUMP := "axis:hex:s15.01"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := _read_json(BUNDLE_REL)
	if bundle.is_empty():
		expect.call(false, "08 初设数据包可读")
		return
	var state := _state(bundle)
	if state.is_empty():
		expect.call(false, "08 初设数据包含机场施工夹具")
		return
	_menu(ctx, bundle, state)
	_build(ctx, bundle, state)
	_reduce(ctx, bundle, state)
	_refusals(ctx, bundle, state)
	_strip(ctx, bundle, state)


## 侧栏：移动阶段给出新建/降级条目，非移动阶段不列。
static func _menu(ctx: Dictionary, bundle: Dictionary, state: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var menu: Array = ScorpionView.menu_entries(state, "axis", {"unitId": HQ, "hex": BUILD_HEX}, bundle)
	expect.call(_has_group(menu, "机场"), "移动阶段侧栏列出机场施工")
	var build := _action_of(menu, "work-airfield", "build")
	expect.call(not build.is_empty(), "侧栏给出新建机场条目")
	if not build.is_empty():
		expect.call(str(build.get("hex", "")) == BUILD_HEX
			and (build.get("payments", []) as Array).size() == 1, "新建条目带目标格与一条 4T 支付")
	var reduce := _action_of(ScorpionView.menu_entries(state, "axis",
		{"unitId": HQ_REDUCE, "hex": REDUCE_HEX}, bundle), "work-airfield", "reduce")
	expect.call(not reduce.is_empty(), "侧栏给出机场降级条目")
	var wrong_phase: Dictionary = state.duplicate(true)
	(wrong_phase["cursor"] as Dictionary)["phase"] = "combat"
	expect.call(not _has_group(ScorpionView.menu_entries(wrong_phase, "axis",
		{"unitId": HQ, "hex": BUILD_HEX}, bundle), "机场"), "非移动阶段侧栏不列机场施工")


## 新建：4T、施工后 1 级、写回 airBases、工兵计入已动、同回合同格只能一次。
static func _build(ctx: Dictionary, bundle: Dictionary, state: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var build := _action_of(ScorpionView.menu_entries(state, "axis",
		{"unitId": HQ, "hex": BUILD_HEX}, bundle), "work-airfield", "build")
	if build.is_empty():
		expect.call(false, "新建机场条目存在")
		return
	var command := {"type": "work-airfield", "operation": "build", "hex": BUILD_HEX,
		"unitIds": [HQ], "payments": [{"dumpId": DUMP, "tokens": 4}]}
	var res := _submit(state, bundle, command)
	expect.call(bool(res.get("ok", false)), "work-airfield 新建经会话入口成功 · "
		+ str(res.get("errorCode", "")))
	if not res.get("ok", false):
		return
	var next: Dictionary = res.value.record.state
	var base := _base_at(next, BUILD_HEX)
	expect.call(str(base.get("side", "")) == "axis" and int(base.get("level", 0)) == 1,
		"新建后 s15.01 出现轴心 1 级机场")
	expect.call(int(next.get("dumps", {}).get(DUMP, {}).get("tokens", 0)) == 12,
		"新建机场支走 4T 后补给堆剩 12T")
	expect.call(next.get("moved", []).has(HQ), "施工工程单位计入已动")
	var repeat_state: Dictionary = state.duplicate(true)
	repeat_state["airfieldBuiltAt"] = {BUILD_HEX: 1}
	repeat_state["airBases"] = [{"hex": BUILD_HEX, "side": "axis", "level": 1}]
	var again := _submit(repeat_state, bundle, command)
	expect.call(not again.ok and again.get("errorCode") == "airfield-once-per-turn",
		"同回合同格不得再次施工机场 · " + str(again.get("errorCode", "")))


## 降级：免费、2 级降 1 级、写回 airBases。
static func _reduce(ctx: Dictionary, bundle: Dictionary, state: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var reduce := _action_of(ScorpionView.menu_entries(state, "axis",
		{"unitId": HQ_REDUCE, "hex": REDUCE_HEX}, bundle), "work-airfield", "reduce")
	if reduce.is_empty():
		expect.call(false, "机场降级条目存在")
		return
	var res := _submit(state, bundle, reduce)
	expect.call(bool(res.get("ok", false)), "work-airfield 降级经会话入口成功 · "
		+ str(res.get("errorCode", "")))
	if not res.get("ok", false):
		return
	var next: Dictionary = res.value.record.state
	expect.call(int(_base_at(next, REDUCE_HEX).get("level", 0)) == 1, "s13.11 机场由 2 级降为 1 级")
	expect.call(int(next.get("dumps", {}).get(DUMP, {}).get("tokens", 0)) == 16, "降级不扣运输点")


## 拒绝路径：阶段、敌方机场、上限、费用不足、跑道池为空。
static func _refusals(ctx: Dictionary, bundle: Dictionary, state: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var build := {"type": "work-airfield", "operation": "build", "hex": BUILD_HEX,
		"unitIds": [HQ], "payments": [{"dumpId": DUMP, "tokens": 4}]}
	var wrong_phase: Dictionary = state.duplicate(true)
	(wrong_phase["cursor"] as Dictionary)["phase"] = "combat"
	var rejected := _submit(wrong_phase, bundle, build)
	expect.call(not rejected.ok and rejected.get("errorCode") == "airfield_phase",
		"非移动阶段拒绝机场施工")
	var enemy: Dictionary = state.duplicate(true)
	enemy["airBases"] = [{"hex": BUILD_HEX, "side": "soviet", "level": 2}]
	var owned := _submit(enemy, bundle, build)
	expect.call(not owned.ok and owned.get("errorCode") == "airfield-enemy-owned",
		"敌方机场格拒绝新建")
	var maxed: Dictionary = state.duplicate(true)
	maxed["airBases"] = [{"hex": BUILD_HEX, "side": "axis", "level": 3}]
	var capped := _submit(maxed, bundle, {"type": "work-airfield", "operation": "build",
		"hex": BUILD_HEX, "unitIds": [HQ], "payments": [{"dumpId": DUMP, "tokens": 4}]})
	expect.call(not capped.ok and capped.get("errorCode") == "airfield-max-level", "3 级机场拒绝再升级")
	var poor: Dictionary = state.duplicate(true)
	poor["dumps"] = {DUMP: {"side": "axis", "tokens": 3, "location": "on-map"}}
	var short := _submit(poor, bundle, {"type": "work-airfield", "operation": "build",
		"hex": BUILD_HEX, "unitIds": [HQ], "payments": [{"dumpId": DUMP, "tokens": 3}]})
	expect.call(not short.ok and short.get("errorCode") == "airfield_cost", "费用不足 4T 拒绝新建")
	var strip := _submit(state, bundle, {"type": "work-airfield", "operation": "build-strip",
		"hex": BUILD_HEX, "unitIds": [HQ], "payments": [{"dumpId": DUMP, "tokens": 1}]})
	expect.call(not strip.ok and strip.get("errorCode") == "airfield-strip-pool-empty",
		"实库无跑道标记池时拒绝修跑道（数据缺口）")


## 修跑道：注入标记目录后 1T、写回 level 0 的跑道记录。真实数据包缺该目录，缺口另行登记。
static func _strip(ctx: Dictionary, bundle: Dictionary, state: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data: Dictionary = bundle.duplicate(true)
	var catalog: Dictionary = data.get("view", {}).get("catalog", {})
	var definitions: Dictionary = catalog.get("definitions", {})
	definitions["strip:1"] = {"kind": "marker", "source": {"name": "Air Strip 1"}}
	catalog["definitions"] = definitions
	data.view["catalog"] = catalog
	var res := _submit(state, data, {"type": "work-airfield", "operation": "build-strip",
		"hex": BUILD_HEX, "unitIds": [HQ], "payments": [{"dumpId": DUMP, "tokens": 1}]})
	expect.call(bool(res.get("ok", false)), "修跑道经会话入口成功 · " + str(res.get("errorCode", "")))
	if not res.get("ok", false):
		return
	var next: Dictionary = res.value.record.state
	var base := _base_at(next, BUILD_HEX)
	expect.call(int(base.get("level", 0)) == 0 and str(base.get("strip", "")) == "strip:1",
		"跑道以 level 0 与标记身份写回")
	expect.call(int(next.get("dumps", {}).get(DUMP, {}).get("tokens", 0)) == 15, "修跑道支走 1T")


static func _state(bundle: Dictionary) -> Dictionary:
	var opening: Dictionary = bundle.get("opening", {})
	var deployment: Dictionary = bundle.get("deployment", {})
	if not (opening.get("units", {}) as Dictionary).has(HQ) or not (opening.get("units", {}) as Dictionary).has(HQ_REDUCE) \
			or not (opening.get("dumps", {}) as Dictionary).has(DUMP):
		return {}
	return {
		"kind": "playing",
		"turn": {"number": 1, "weather": {"ground": "freeze", "flight": "normal"}},
		"cursor": {"turn": 1, "phasing": "axis", "phase": "movement", "retention": 0},
		"units": (opening.get("units", {}) as Dictionary).duplicate(true),
		"dumps": (opening.get("dumps", {}) as Dictionary).duplicate(true),
		"pieces": (opening.get("pieces", []) as Array).duplicate(true),
		"moved": [],
		"airBases": (deployment.get("airBases", []) as Array).duplicate(true),
	}


static func _base_at(state: Dictionary, hex: String) -> Dictionary:
	for base: Dictionary in (state.get("airBases", []) as Array):
		if str(base.get("hex", "")) == hex:
			return base
	return {}


static func _submit(state: Dictionary, bundle: Dictionary, action: Dictionary) -> Dictionary:
	var record := {"state": state.duplicate(true), "revision": 0, "receipts": []}
	return ScorpionMatch.submit(record, "axis",
		{"id": "airfield:%s" % str(action.get("operation", "")), "expectedRevision": 0, "action": action}, bundle)


static func _action_of(menu: Array, action_type: String, operation: String) -> Dictionary:
	for entry: Dictionary in menu:
		for act: Dictionary in entry.get("actions", []):
			if str(act.get("type", "")) == action_type and str(act.get("operation", "")) == operation:
				return act
	return {}


static func _has_group(menu: Array, group: String) -> bool:
	for entry: Dictionary in menu:
		if str(entry.get("group", "")) == group:
			return true
	return false


static func _read_json(relative: String) -> Dictionary:
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var path: String = (base + "/" + relative).simplify_path()
	var read: Dictionary = JsonFile.read(path)
	if not read.get("ok", false):
		return {}
	return read.value.document
