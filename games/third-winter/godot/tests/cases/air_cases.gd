extends RefCounted

## 08 空军任务对照用例（src/match/scorpion-air-operations.ts）。
## 期望值全部来自 dist/godot/08-air.json（由 scripts/godot-air.mjs 用 TS 状态机算出）。
## 入口契约：static func run(ctx: Dictionary) -> void。
## 覆盖：战斗机扫荡的空战轮转、对地空袭、机场炮击、破路、盒外转场与机场超容，
## 以及阶段/天气/扫荡目标/分区/贴地射击/机型/目标类型的拒绝路径。对地炮击按会话同样顺序走
## `Barrage.apply` 后再交还 `AirOperations.finish_air_barrage`；机场/破路由 `AirBarrage` 直接落设施表。

const JsonFile := preload("res://scripts/data/json_file.gd")
const AirOperations := preload("res://works/third-winter/rules/air_operations.gd")
const AirBarrage := preload("res://works/third-winter/rules/air_barrage.gd")
const AirTransport := preload("res://works/third-winter/rules/air_transport.gd")
const Airdrop := preload("res://works/third-winter/rules/airdrop.gd")
const Barrage := preload("res://works/third-winter/rules/barrage.gd")
const ScorpionMatch := preload("res://works/third-winter/scenarios/08-korsun-pocket/scorpion_match.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")

const FIXTURE_REL := "../../../dist/godot/08-air.json"
const AIR_TYPES := ["launch-air-mission", "respond-interception", "choose-air-aborts",
	"choose-air-combat-unit", "choose-flak-loss", "return-aircraft", "settle-airfield-capacity",
	"choose-airlift-landing", "choose-airlift-cargo", "choose-airdrop-cargo",
	"plan-air-drop", "delay-air-drop", "cancel-air-drop"]
const BARRAGE_TYPES := ["declare-artillery-barrage", "choose-barrage-terrain", "assign-barrage-loss"]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var fixture_path: String = _fixture_path()
	var read: Dictionary = JsonFile.read(fixture_path)
	if not read.get("ok", false):
		expect.call(false, "08 空军任务对照夹具可读 · " + str(read.get("errorMessage", fixture_path)))
		return
	var fixture: Dictionary = read.value.document
	var data := _build_data(fixture)
	for case: Dictionary in fixture.get("cases", []):
		var case_id := str(case.get("id", ""))
		var state: Dictionary = case.get("state", {}).duplicate(true)
		var actions: Array = case.get("actions", [])
		var actors: Array = case.get("actors", [])
		var reject: Variant = case.get("reject")
		if reject != null:
			_check_reject(ctx, state, data, actions[0], actors, reject, case_id)
		else:
			_check_accepted(ctx, state, data, actions, actors, case.get("steps", []), case_id)
	_check_menus(ctx, fixture, data)
	_check_tank_buster_flak(ctx, fixture, data)
	_check_tank_buster_loss_allocation(ctx, fixture, data, "s18.09")
	_check_tank_buster_terrain_rules(ctx, fixture, data, "s18.09")
	_check_tank_buster_launch_general_rules(ctx, fixture, data, "s18.09")
	_check_airlift_cargo_options(ctx, fixture, data)
	_check_map_badges(ctx, fixture, data)


## OCS 14.4 — 在任务中的飞机要在地图上标“飞”，待返航标“返”，且优先压在同格单位之上。
static func _check_map_badges(ctx: Dictionary, fixture: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var source_case: Dictionary = _case_of(fixture.get("cases", []), "barragePatrol")
	var map_data := _opening_data(ctx, data)
	var aircraft_id := "air-setup:aircraft:id:2557:1"
	var target := "s13.05"
	var flying: Dictionary = _replay(source_case, data, 1)
	var flying_counter := _map_counter(flying, map_data, aircraft_id)
	expect.call(_badge_texts(flying_counter) == ["飞"], "08 空军地图 任务中飞机标“飞” · %s" % str(_badge_texts(flying_counter)))
	if not flying.is_empty():
		var crowded: Dictionary = flying.duplicate(true)
		crowded.units["setup:land:id:2073:1"].hex = target
		var stack: Dictionary = _map_stack(crowded, map_data, target)
		var pages: Array = stack.get("pages", [])
		var leading := ""
		if not pages.is_empty() and not (pages[0] as Array).is_empty():
			leading = str(((pages[0] as Array)[0] as Dictionary).get("id", ""))
		expect.call(leading == aircraft_id, "08 空军地图 任务飞机压在同格单位之上 · %s" % leading)
	var returning: Dictionary = _replay(source_case, data, 3)
	var returning_counter := _map_counter(returning, map_data, aircraft_id)
	expect.call(_badge_texts(returning_counter) == ["返"], "08 空军地图 待返航飞机标“返” · %s" % str(_badge_texts(returning_counter)))


static func _opening_data(ctx: Dictionary, fallback: Dictionary = {}) -> Dictionary:
	var args: Array = ctx.get("args", [])
	if not args.is_empty():
		var read: Dictionary = JsonFile.read(str(args[0]))
		if read.get("ok", false):
			return read.value.document
	return fallback


static func _map_stack(state: Dictionary, data: Dictionary, hex: String) -> Dictionary:
	for stack: Dictionary in ScorpionView.map_stacks(state, data):
		if str(stack.get("hex", "")) == hex:
			return stack
	return {}


static func _map_counter(state: Dictionary, data: Dictionary, id: String) -> Dictionary:
	for stack: Dictionary in ScorpionView.map_stacks(state, data):
		for page: Array in stack.get("pages", []):
			for counter: Dictionary in page:
				if str(counter.get("id", "")) == id:
					return counter
	return {}


static func _badge_texts(counter: Dictionary) -> Array:
	var texts: Array = []
	for badge: Dictionary in counter.get("badges", []):
		texts.append(str(badge.get("text", "")))
	return texts


## 侧栏探针：宣告行、待拦截行、机场超容行都要能从菜单直接点出来，
## 并走真实会话入口，不允许只断言菜单文案。
static func _check_menus(ctx: Dictionary, fixture: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var cases: Array = fixture.get("cases", [])
	var barrage_case: Dictionary = _case_of(cases, "barrage")
	var patrol_case: Dictionary = _case_of(cases, "barragePatrol")
	var transfer_case: Dictionary = _case_of(cases, "baseTransfer")
	var airfield_case: Dictionary = _case_of(cases, "airfieldBarrage")
	var train_case: Dictionary = _case_of(cases, "trainbusting")
	var airlift_case: Dictionary = _case_of(cases, "airliftSupply")
	var airlift_landing_case: Dictionary = _case_of(cases, "airliftLanding")
	var airlift_ground_case: Dictionary = _case_of(cases, "airliftGround")
	var airdrop_case: Dictionary = _case_of(cases, "airdropGround")
	var airdrop_supply_case: Dictionary = _case_of(cases, "airdropSupply")
	var airdrop_plan_case: Dictionary = _case_of(cases, "airdropPlanLifecycle")
	if barrage_case.is_empty() or patrol_case.is_empty() or transfer_case.is_empty() \
			or airfield_case.is_empty() or train_case.is_empty() or airlift_case.is_empty() \
			or airlift_landing_case.is_empty() or airlift_ground_case.is_empty() \
			or airdrop_case.is_empty() or airdrop_supply_case.is_empty() \
			or airdrop_plan_case.is_empty():
		expect.call(false, "08 空军菜单探针缺少对照用例")
		return
	var target := {"kind": "hex", "hex": "s13.05"}
	var menu: Array = ScorpionView.menu_entries(barrage_case.state, "soviet", target, data)
	var launch: Variant = _find_action(menu, "launch-air-mission", "barrage")
	expect.call(launch != null and launch.get("unitIds", []) == ["air-setup:aircraft:id:2557:1"],
		"08 空军菜单 轰炸宣告行 · %s" % str(launch))
	if launch != null:
		var direct_state := _direct_state(barrage_case.state)
		var submitted: Dictionary = _submit_state(direct_state, launch, "soviet", data)
		expect.call(submitted.ok, "08 空军菜单 宣告行可提交 · %s" % str(submitted.get("errorMessage", "")))
		if submitted.ok:
			_compare_slice(ctx, submitted.value.record.state, barrage_case.steps[0].after,
				"08 空军菜单 宣告行提交")
	var after_launch: Dictionary = _replay(patrol_case, data, 1)
	expect.call(ScorpionView.decision_side(after_launch) == "axis",
		"08 空军菜单 拦截待应答归防守方 · %s" % ScorpionView.decision_side(after_launch))
	var decision := ScorpionView.decision_side(after_launch)
	var intercept_menu: Array = ScorpionView.menu_entries(after_launch, decision, {}, data)
	var intercept: Variant = _find_action(intercept_menu, "respond-interception", null)
	var decline: Variant = _find_action(intercept_menu, "respond-interception", null, true)
	expect.call(intercept != null and decline != null, "08 空军菜单 拦截与放弃拦截行")
	expect.call(ScorpionView.menu_entries(after_launch, "soviet", {}, data).is_empty(),
		"08 空军菜单 非当事方无决策行")
	var after_barrage: Dictionary = _replay(patrol_case, data, 2)
	var barrage_actor := ScorpionView.decision_side(after_barrage)
	expect.call(barrage_actor == "axis", "08 空军炮击步 归防守方 · %s" % barrage_actor)
	var barrage_menu: Array = ScorpionView.menu_entries(after_barrage, barrage_actor, {}, data)
	var terrain: Variant = _find_action(barrage_menu, "choose-barrage-terrain", null)
	expect.call(terrain != null, "08 空军炮击步 守方仍可结算地形")
	expect.call(ScorpionView.playing_choices(after_barrage, "soviet", {}, data).is_empty(),
		"08 空军炮击步 侧栏不再给普通阶段命令")
	var blocked: Dictionary = _submit_state(after_barrage, {"type": "complete-movement"}, "soviet", data)
	expect.call(not blocked.ok and str(blocked.get("errorCode", "")) == "air_mission_pending",
		"08 空军炮击步 会话拒绝非炮击命令 · %s / %s" % [
			str(blocked.get("errorCode", "")), str(blocked.get("errorMessage", ""))])
	var transfer_menu: Array = ScorpionView.menu_entries(transfer_case.state, "soviet",
		{"hex": "s18.07"}, data)
	var offmap_transfer: Variant = _action_with_unit_mission(transfer_menu, "launch-air-mission",
		"base-transfer", "air-setup:aircraft:id:2543:1")
	expect.call(offmap_transfer != null and str(offmap_transfer.get("mission", "")) == "base-transfer",
		"08 空军菜单 盒外飞机可起飞转场")
	var box_state: Dictionary = transfer_case.state.duplicate(true)
	box_state.airBases.append({"side": "soviet", "hex": "s18.11", "level": 1})
	var box_menu: Array = ScorpionView.menu_entries(box_state, "soviet", {"hex": "s18.11"}, data)
	var box_transfer: Variant = _action_with_unit_target(box_menu, "launch-air-mission",
		"base-transfer", "air-setup:aircraft:id:2545:1", "off-map-air")
	expect.call(box_transfer != null, "08 空军菜单 可转场到地图外空军盒")
	var airlift_menu: Array = ScorpionView.menu_entries(airlift_case.state, "soviet",
		{"hex": "s18.11"}, data)
	var airlift_action: Variant = _action_with_unit_mission(airlift_menu, "launch-air-mission",
		"transport", "air-setup:aircraft:id:2547:1")
	expect.call(airlift_action != null, "08 空军菜单 空运补给行")
	if airlift_action != null:
		var airlift_submit: Dictionary = _submit_state(_direct_state(airlift_case.state),
			airlift_action, "soviet", data)
		expect.call(airlift_submit.ok, "08 空军菜单 空运能不提交 · %s" % str(airlift_submit.get(
			"errorMessage", "")))
		if airlift_submit.ok:
			_compare_slice(ctx, airlift_submit.value.record.state, airlift_case.steps[0].after,
				"08 空军菜单 空运装载提交")
	var landing_state: Dictionary = _replay(airlift_landing_case, data, 1)
	var landing_menu: Array = ScorpionView.menu_entries(landing_state, "soviet", {}, data)
	var landing_action: Variant = _find_stay_action(landing_menu)
	expect.call(landing_action != null, "08 空军菜单 空运卸载留场子集")
	if landing_action != null:
		var landing_submit: Dictionary = _submit_state(_direct_state(landing_state),
			landing_action, "soviet", data)
		expect.call(landing_submit.ok, "08 空军菜单 空运留场可提交 · %s" % str(landing_submit.get(
			"errorMessage", "")))
		if landing_submit.ok:
			_compare_slice(ctx, landing_submit.value.record.state, airlift_landing_case.steps[1].after,
				"08 空军菜单 空运留场提交")
	var ground_menu: Array = ScorpionView.menu_entries(airlift_ground_case.state, "soviet",
		{"hex": "s18.11"}, data)
	var ground_action: Variant = _find_cargo_action(ground_menu)
	expect.call(ground_action != null and not (ground_action.get("cargoUnitIds", []) as Array).is_empty(),
		"08 空军菜单 地面单位空运行")
	if ground_action != null:
		var ground_submit: Dictionary = _submit_state(_direct_state(airlift_ground_case.state),
			ground_action, "soviet", data)
		expect.call(ground_submit.ok, "08 空军菜单 地面单位空运可提交 · %s" % str(ground_submit.get(
			"errorMessage", "")))
		if ground_submit.ok:
			_compare_slice(ctx, ground_submit.value.record.state, airlift_ground_case.steps[0].after,
				"08 空军菜单 地面单位空运提交")
	var airdrop_menu: Array = ScorpionView.menu_entries(airdrop_case.state, "soviet",
		{"hex": "s18.09"}, data)
	var airdrop_action: Variant = _find_airdrop_action(airdrop_menu, "airdropGround")
	expect.call(airdrop_action != null and not (airdrop_action.get("cargoUnitIds", []) as Array).is_empty(),
		"08 空军菜单 地面空投行")
	if airdrop_action != null:
		var airdrop_submit: Dictionary = _submit_state(_direct_state(airdrop_case.state),
			airdrop_action, "soviet", data)
		expect.call(airdrop_submit.ok, "08 空军菜单 地面空投可提交 · %s" % str(airdrop_submit.get(
			"errorMessage", "")))
		if airdrop_submit.ok:
			_compare_slice(ctx, airdrop_submit.value.record.state, airdrop_case.steps[0].after,
				"08 空军菜单 地面空投提交")
	var supply_menu: Array = ScorpionView.menu_entries(airdrop_supply_case.state, "soviet",
		{"hex": "s18.09"}, data)
	var supply_action: Variant = _find_airdrop_supply_action(supply_menu, 2)
	expect.call(supply_action != null, "08 空军菜单 补给空投行")
	if supply_action != null:
		var supply_submit: Dictionary = _submit_state(_direct_state(airdrop_supply_case.state),
			supply_action, "soviet", data)
		expect.call(supply_submit.ok, "08 空军菜单 补给空投可提交 · %s" % str(supply_submit.get(
			"errorMessage", "")))
		if supply_submit.ok:
			_compare_slice(ctx, supply_submit.value.record.state, airdrop_supply_case.steps[0].after,
				"08 空军菜单 补给空投提交")
	var plan_menu: Array = ScorpionView.menu_entries(airdrop_plan_case.state, "soviet",
		{"hex": "s18.09"}, data)
	var plan_action: Variant = _find_typed_action(plan_menu, "plan-air-drop")
	expect.call(plan_action != null, "08 空军菜单 空投计划行")
	if plan_action != null:
		var plan_submit: Dictionary = _submit_state(_direct_state(airdrop_plan_case.state),
			plan_action, "soviet", data)
		expect.call(plan_submit.ok, "08 空军菜单 空投计划可提交 · %s" % str(plan_submit.get(
			"errorMessage", "")))
		if plan_submit.ok:
			_compare_slice(ctx, plan_submit.value.record.state, airdrop_plan_case.steps[0].after,
				"08 空军菜单 空投计划提交")
	var probe: Dictionary = airdrop_case.state.duplicate(true)
	var probe_mission: Dictionary = airdrop_case.steps[0].after.airMission.duplicate(true)
	probe["airMission"] = probe_mission
	var probe_airlift: Dictionary = probe_mission.airlift.duplicate(true)
	var active_carriers: Array = probe_airlift.get("carriers", [])
	var probe_pieces: Array = []
	for piece: Dictionary in (probe.get("pieces", []) as Array):
		var copy: Dictionary = piece.duplicate(true)
		if active_carriers.has(str(copy.get("id", ""))):
			copy["location"] = {"kind": "hex", "hex": "s18.09"}
			copy["active"] = true
		probe_pieces.append(copy)
	probe["pieces"] = probe_pieces
	for index in 2:
		var inactive_id := "test:airdrop:inactive:%d" % (index + 1)
		probe.pieces.append({"id": inactive_id, "side": "soviet", "kind": "aircraft",
			"definition": "aircraft:id:2547", "location": {"kind": "hex", "hex": "s18.09"},
			"reduced": false, "active": false})
		probe_airlift.carriers.append(inactive_id)
	probe_mission["airlift"] = probe_airlift
	var settled: Dictionary = Airdrop.settle(probe, "soviet", {"kind": "hex", "hex": "s18.09"},
		probe_mission.drop, probe_airlift, data)
	expect.call(settled.ok and str(settled.value.get("kind", "")) == "choose-cargo",
		"08 空投 处置窗口 · %s" % str(settled.get("errorMessage", "")))
	if settled.ok and str(settled.value.get("kind", "")) == "choose-cargo":
		var pending: Dictionary = probe.duplicate(true)
		pending["airMission"] = {"kind": "air-drop", "side": "soviet", "step": {
			"kind": "airdrop-cargo", "actor": "soviet", "unitId": str(settled.value.get("unitId", "")),
			"options": settled.value.get("options", [])}}
		var pending_menu: Array = ScorpionView.menu_entries(pending, "soviet",
			{"hex": "s18.09"}, data)
		var has_rows := false
		for entry: Dictionary in pending_menu:
			if str(entry.get("label", "")).begins_with("空投处置"):
				has_rows = true
				break
		expect.call(has_rows, "08 空军菜单 空投处置窗口")
	var after_return: Dictionary = _replay(transfer_case, data, 1)
	var capacity_menu: Array = ScorpionView.menu_entries(after_return, "soviet", {}, data)
	var capacity: Variant = _find_action(capacity_menu, "settle-airfield-capacity", null)
	expect.call(capacity != null and capacity.get("unitIds", []).size() == int(after_return.get(
		"airfieldCapacityChoice", {}).get("excess", 0)), "08 空军菜单 机场超容行")
	var alternate: Variant = _action_with_unit(capacity_menu, "settle-airfield-capacity",
		"air-setup:aircraft:id:2543:2")
	expect.call(alternate != null, "08 空军菜单 机场超容可选非默认飞机")
	var hip_state: Dictionary = barrage_case.state.duplicate(true)
	hip_state.cursor.phasing = "axis"
	hip_state.airMission = null
	hip_state.airfieldCapacityChoice = null
	hip_state.barrage = null
	hip_state.combat = null
	for id: String in ["air-setup:aircraft:id:4170:1", "air-setup:aircraft:id:4172:1"]:
		for piece: Dictionary in hip_state.pieces:
			if str(piece.get("id", "")) == id:
				piece.location = {"kind": "hex", "hex": "s13.11"}
				piece.active = true
	hip_state.units["test:axis-spotter"] = {"side": "axis", "combat": true, "hex": "s13.16"}
	var hip_menu: Array = ScorpionView.menu_entries(hip_state, "axis", {"hex": "s13.17"}, data)
	var hip_action: Variant = _action_with_unit_mission(hip_menu, "launch-air-mission", "hip-shoot",
		"air-setup:aircraft:id:4170:1")
	expect.call(hip_action != null, "08 空军菜单 多轰炸机同基地仍有单机贴地射击")
	var airfield_menu: Array = ScorpionView.menu_entries(airfield_case.state, "soviet",
		{"hex": "s13.11"}, data)
	var airfield_action: Variant = _action_with_target_kind(airfield_menu, "launch-air-mission",
		"air-base", "air-setup:aircraft:id:2557:1")
	expect.call(airfield_action != null, "08 空军菜单 机场炮击行")
	if airfield_action != null:
		var airfield_submit: Dictionary = _submit_state(_direct_state(airfield_case.state), airfield_action, "soviet", data)
		expect.call(airfield_submit.ok, "08 空军菜单 机场炮击可提交 · %s" % str(airfield_submit.get("errorMessage", "")))
		if airfield_submit.ok:
			_compare_slice(ctx, airfield_submit.value.record.state, airfield_case.steps[0].after,
				"08 空军菜单 机场炮击提交")
	var damage_state: Dictionary = airfield_case.state.duplicate(true)
	for base: Dictionary in damage_state.airBases:
		if str(base.get("hex", "")) == "s13.11":
			base.level = 2
	for id: String in ["air-setup:aircraft:id:4169:1", "air-setup:aircraft:id:4170:1",
			"air-setup:aircraft:id:4172:1", "air-setup:aircraft:id:4173:1"]:
		for piece: Dictionary in damage_state.pieces:
			if str(piece.get("id", "")) == id:
				piece.location = {"kind": "hex", "hex": "s13.11"}
				piece.active = true
	for index in range(3):
		damage_state.pieces.append({"id": "test:airfield-resident:%d" % index, "side": "axis",
			"kind": "aircraft", "definition": "aircraft:id:4173",
			"location": {"kind": "hex", "hex": "s13.11"}, "active": true, "reduced": false})
	var damage_data: Dictionary = data.duplicate(true)
	var source_table: Dictionary = fixture.get("facilityBarrageTable", {})
	var damage_table: Dictionary = {"columns": source_table.get("columns", []), "costs": source_table.get("costs", [])}
	var damage_matrix: Array = []
	for row in range(12):
		var line: Array = []
		for column in (source_table.get("columns", []) as Array).size():
			line.append("1 (6)")
		damage_matrix.append(line)
	damage_table["matrix"] = damage_matrix
	damage_data["facilityBarrageTable"] = damage_table
	var damage_steps: Array = airfield_case.get("actions", []).duplicate(true)
	var damage_actors: Array = airfield_case.get("actors", [])
	for index in damage_steps.size():
		var applied: Dictionary = _apply(damage_state, str(damage_actors[index]),
			damage_steps[index], damage_data)
		expect.call(applied.ok, "08 空军机场损伤路径第 %d 步 · %s" % [index + 1, str(applied.get("errorMessage", ""))])
		if not applied.ok:
			return
		damage_state = applied.value
	var damaged_level := 2
	for base: Dictionary in damage_state.airBases:
		if str(base.get("hex", "")) == "s13.11":
			damaged_level = int(base.get("level", 0))
	expect.call(damaged_level == 1, "08 空军机场损伤路径 机场等级下降 · %d" % damaged_level)
	expect.call(damage_state.get("airfieldCapacityChoice") != null,
		"08 空军机场损伤路径 触发机场超容选择")
	var train_menu: Array = ScorpionView.menu_entries(train_case.state, "soviet", {"hex": "s13.05"}, data)
	var train_action: Variant = _action_with_unit_mission(train_menu, "launch-air-mission",
		"trainbusting", "air-setup:aircraft:id:2557:1")
	expect.call(train_action != null, "08 空军菜单 破路行")
	if train_action != null:
		var train_submit: Dictionary = _submit_state(_direct_state(train_case.state), train_action, "soviet", data)
		expect.call(train_submit.ok, "08 空军菜单 破路可提交 · %s" % str(train_submit.get("errorMessage", "")))
		if train_submit.ok:
			_compare_slice(ctx, train_submit.value.record.state, train_case.steps[0].after,
				"08 空军菜单 破路提交")


static func _check_airlift_cargo_options(ctx: Dictionary, fixture: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var ground := [{"id": "test:cargo:a", "tokens": 2}, {"id": "test:cargo:b", "tokens": 2}]
	var options: Array = AirTransport.cargo_options(ground, 2, 2.0)
	expect.call(options.size() == 3, "08 空军空运保留选项枚举 3 个 maximal 组合（实际 %d）" % options.size())
	var source_case: Dictionary = _case_of(fixture.get("cases", []), "airliftGround")
	if source_case.is_empty():
		expect.call(false, "08 空军空运保留选项缺少 airliftGround 状态")
		return
	var state: Dictionary = _replay(source_case, data, 1)
	var airlift: Dictionary = state.airMission.airlift
	var template: Dictionary = state.units.get("setup:land:id:2102:1", {}).duplicate(true)
	for id: String in ["test:cargo:a", "test:cargo:b"]:
		var unit := template.duplicate(true)
		unit["hex"] = "s18.07"
		state.units[id] = unit
	airlift["tokens"] = 2
	airlift["ground"] = [{"id": "test:cargo:a", "tokens": 2}, {"id": "test:cargo:b", "tokens": 2}]
	airlift["flightModes"] = [{"id": "air-setup:aircraft:id:2547:1", "mode": "double-capacity"}]
	state.airMission["step"] = {"kind": "airlift-cargo", "actor": "soviet", "capacity": 2,
		"unitIds": ["test:cargo:a", "test:cargo:b"], "tokens": 2}
	var menu: Array = ScorpionView.menu_entries(state, "soviet", {}, data)
	var cargo_rows: Array = []
	for entry: Dictionary in menu:
		for action: Dictionary in entry.get("actions", []):
			if str(action.get("type", "")) == "choose-airlift-cargo":
				cargo_rows.append(action)
	expect.call(cargo_rows.size() == 3, "08 空军侧栏空运保留货载 3 行（实际 %d）" % cargo_rows.size())
	var keep_a: Variant = null
	for action: Dictionary in cargo_rows:
		var cargo: Dictionary = action.get("cargo", {})
		if cargo.get("unitIds", []) == ["test:cargo:a"] and int(cargo.get("tokens", -1)) == 0:
			keep_a = cargo
	expect.call(keep_a != null, "08 空军侧栏空运保留 a / 0T 选项")
	if keep_a == null:
		return
	var result: Dictionary = _submit_state(state, {"type": "choose-airlift-cargo", "cargo": keep_a},
		"soviet", data)
	expect.call(result.ok, "08 空军空运保留货载可提交 · %s" % str(result.get("errorMessage", "")))


static func _check_tank_buster_flak(ctx: Dictionary, fixture: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var source_case: Dictionary = _case_of(fixture.get("cases", []), "airdropGround")
	if source_case.is_empty():
		expect.call(false, "08 空军反坦克 Flak 探针缺少 airdropGround 状态")
		return
	var state: Dictionary = source_case.get("state", {}).duplicate(true)
	var target := "s18.09"
	var tb_def := "aircraft:id:4289"
	var bomber_def := "aircraft:id:4170"
	data.view.catalog.definitions[tb_def] = {
		"name": "Ge Hs.129",
		"air": {"normal": {"range": 54, "airCombat": 2, "bombing": 10, "airArmy": null,
			"fighter": false, "tankBuster": true, "transport": 0, "hipShoot": true},
			"reduced": {"range": 54, "airCombat": 1, "bombing": 5, "airArmy": null,
				"fighter": false, "tankBuster": true, "transport": 0, "hipShoot": true}}
	}
	data.view.catalog.definitions[bomber_def] = {
		"name": "Ge Ju.87D",
		"air": {"normal": {"range": 95, "airCombat": 1, "bombing": 17, "airArmy": null,
			"fighter": false, "tankBuster": false, "transport": 0, "hipShoot": true},
			"reduced": {"range": 95, "airCombat": 0, "bombing": 9, "airArmy": null,
				"fighter": false, "tankBuster": false, "transport": 0, "hipShoot": true}}
	}
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("kind", "")) != "aircraft":
			continue
		piece["location"] = {"kind": "off-map-air"}
		piece["active"] = false
	state.pieces.append({"id": "test:tankbuster", "side": "axis", "kind": "aircraft",
		"definition": tb_def, "location": {"kind": "hex", "hex": target}, "reduced": false, "active": true})
	state.pieces.append({"id": "test:bomber", "side": "axis", "kind": "aircraft",
		"definition": bomber_def, "location": {"kind": "hex", "hex": target}, "reduced": false, "active": true})
	state.airBases.append({"hex": target, "side": "axis", "level": 6})
	var target_id := "setup:land:id:2102:1"
	state.units[target_id]["hex"] = target
	state.units[target_id]["side"] = "soviet"
	state.units[target_id]["combat"] = true
	state.units[target_id]["combatClass"] = "armor"
	state.units[target_id]["strength"] = 5
	state.units["test:tank-spotter"] = {"kind": "land", "side": "axis", "hex": "s18.08",
		"combat": true, "definition": "land:id:2102", "steps": 2, "printedRe": 1, "strength": 1,
		"stepsLost": 0}
	state.cursor = {"turn": 1, "first": "axis", "phasing": "axis", "phase": "combat", "retention": "axis"}
	state.airMission = null
	state.barrage = null
	state.barrageHistory = []
	var profiles: Array = [data.view.catalog.definitions[tb_def].air.normal,
		data.view.catalog.definitions[bomber_def].air.normal]
	var prepared: Dictionary = AirBarrage.prepare(state, "axis", "soviet", target, "units", false, profiles, data)
	expect.call(prepared.ok and prepared.value.get("tankBuster") == true,
		"08 空军反坦克空中炮击可准备 · " + str(prepared.get("errorMessage", "")))
	var mission := {
		"kind": "barrage", "side": "axis", "target": {"kind": "hex", "hex": target},
		"flights": [{"id": "test:tankbuster", "origin": {"kind": "hex", "hex": "s13.11"}},
			{"id": "test:bomber", "origin": {"kind": "hex", "hex": "s13.11"}}],
		"strike": {"targetKind": "units", "hipShoot": false, "tankBuster": true, "hedgehog": false,
			"air": {"hipShoot": false, "shortRange": false, "tankBuster": true}},
		"patrol": false, "returning": [], "rounds": []
	}
	var result: Dictionary = AirOperations._resolve_air_mission(state, mission, data)
	expect.call(result.ok, "08 空军反坦克 Flak 探针可结算 · " + str(result.get("errorMessage", "")))
	if not result.ok:
		return
	var next: Dictionary = result.value
	var tankbuster: Dictionary = {}
	var bomber: Dictionary = {}
	for piece: Dictionary in (next.get("pieces", []) as Array):
		if str(piece.get("id", "")) == "test:tankbuster":
			tankbuster = piece
		elif str(piece.get("id", "")) == "test:bomber":
			bomber = piece
	expect.call(tankbuster.get("reduced") == true, "08 空军反坦克 Flak 只损失 tank-buster")
	expect.call(bomber.get("reduced") != true, "08 空军反坦克 Flak 不损失普通轰炸机")
	var barrage: Variant = next.get("barrage")
	expect.call(barrage is Dictionary and (barrage as Dictionary).get("air", {}).get("tankBuster") == true,
		"08 空军反坦克 Flak 后进入反坦克炮击结算")


static func _check_tank_buster_loss_allocation(ctx: Dictionary, fixture: Dictionary, data: Dictionary,
		target: String) -> void:
	var expect: Callable = ctx.expect
	var source_case: Dictionary = _case_of(fixture.get("cases", []), "airdropGround")
	if source_case.is_empty():
		expect.call(false, "08 空军反坦克损失分配探针缺少 airdropGround 状态")
		return
	var state: Dictionary = source_case.get("state", {}).duplicate(true)
	var target_id := "setup:land:id:2102:1"
	state.units[target_id]["hex"] = target
	state.units[target_id]["side"] = "soviet"
	state.units[target_id]["combat"] = true
	state.units[target_id]["combatClass"] = "armor"
	state.units[target_id]["strength"] = 5
	state.units["test:tank-other"] = {"kind": "land", "side": "soviet", "hex": target,
		"combat": true, "definition": "land:id:2102", "steps": 2, "printedRe": 1, "strength": 9,
		"stepsLost": 0, "combatClass": "other"}
	state.barrage = {"target": target, "defender": "soviet", "lossesDue": 1,
		"lossCandidates": [target_id]}
	var rejected: Dictionary = Barrage.apply(state.duplicate(true), "soviet",
		{"type": "assign-barrage-loss", "allocation": [{"unitId": "test:tank-other", "steps": 1}]}, data)
	expect.call(not rejected.ok and str(rejected.get("errorCode", "")) == "barrage_allocation",
		"08 空军反坦克损失拒绝非最高战斗强度候选 · " + str(rejected.get("errorMessage", "")))
	var accepted: Dictionary = Barrage.apply(state.duplicate(true), "soviet",
		{"type": "assign-barrage-loss", "allocation": [{"unitId": target_id, "steps": 1}]}, data)
	expect.call(accepted.ok, "08 空军反坦克损失接受最高战斗强度候选 · " + str(accepted.get("errorMessage", "")))
	var menu: Array = []
	var display: Dictionary = state.barrage.duplicate(true)
	display["roll"] = {"code": "1", "loss": 1}
	ScorpionView._append_barrage_reply_menu(state, "soviet", display, data, menu)
	var menu_units: Array = []
	for row: Dictionary in menu:
		for entry: Dictionary in (row.get("actions", []) as Array):
			for item: Dictionary in (entry.get("allocation", []) as Array):
				menu_units.append(str(item.get("unitId", "")))
	expect.call(menu.size() == 1 and menu_units.has(target_id) and not menu_units.has("test:tank-other"),
		"08 空军反坦克侧栏损失菜单只列最高战斗强度候选")


static func _check_tank_buster_terrain_rules(ctx: Dictionary, fixture: Dictionary, data: Dictionary,
		target: String) -> void:
	var expect: Callable = ctx.expect
	var source_case: Dictionary = _case_of(fixture.get("cases", []), "airdropGround")
	if source_case.is_empty():
		expect.call(false, "08 空军反坦克炮击表探针缺少 airdropGround 状态")
		return
	var probe_data: Dictionary = data.duplicate(true)
	# 全表 [1/2]：普通炮击要掷半损骰；tank-buster 的 resultOverrides 把它直接变成 1。
	var matrix: Array = []
	for _row in 11:
		matrix.append(["[1/2]"])
	probe_data["barrageTable"] = {"columns": ["c1"], "matrix": matrix}
	var state: Dictionary = source_case.get("state", {}).duplicate(true)
	var target_id := "setup:land:id:2102:1"
	state.units[target_id]["hex"] = target
	state.units[target_id]["side"] = "soviet"
	state.units[target_id]["combat"] = true
	state.units[target_id]["combatClass"] = "armor"
	state.units[target_id]["strength"] = 5
	state.units["test:tank-other"] = {"kind": "land", "side": "soviet", "hex": target,
		"combat": true, "definition": "land:id:2102", "steps": 2, "printedRe": 1, "strength": 9,
		"stepsLost": 0, "combatClass": "other"}
	state.cursor = {"turn": 1, "first": "axis", "phasing": "axis", "phase": "combat", "retention": "axis"}
	state.barrage = {"target": target, "defender": "soviet", "lossesDue": 1, "initialColumn": 0,
		"hedgehog": 0, "air": {"tankBuster": true, "shortRange": true}}
	state.barrageHistory = []
	var terrains: Array = probe_data.view.get("mapGraph", {}).get("terrains", {}).get(target, [])
	if terrains.is_empty():
		expect.call(false, "08 空军反坦克炮击表探针缺少目标地形")
		return
	var terrain := str(terrains[0])
	var settled: Dictionary = Barrage.apply(state, "soviet",
		{"type": "choose-barrage-terrain", "terrain": terrain}, probe_data)
	expect.call(settled.ok, "08 空军反坦克炮击表可结算 · " + str(settled.get("errorMessage", "")))
	if not settled.ok:
		return
	var next: Dictionary = settled.value
	var barrage: Dictionary = next.get("barrage", {})
	expect.call(str(barrage.get("roll", {}).get("code", "")) == "1",
		"08 空军反坦克把 [1/2] 结果覆盖为 1")
	expect.call(barrage.get("roll", {}).get("halfDie") == null,
		"08 空军反坦克覆盖结果后不再掷半损骰")
	expect.call(barrage.get("lossCandidates") is Array and (barrage.get("lossCandidates") as Array).has(target_id),
		"08 空军反坦克只把最高战斗强度的非 other 单位列入损失候选")


static func _check_tank_buster_launch_general_rules(ctx: Dictionary, fixture: Dictionary, data: Dictionary,
		target: String) -> void:
	var expect: Callable = ctx.expect
	var source_case: Dictionary = _case_of(fixture.get("cases", []), "airdropGround")
	if source_case.is_empty():
		expect.call(false, "08 空军反坦克一般规则探针缺少 airdropGround 状态")
		return
	var probe_data: Dictionary = data.duplicate(true)
	var tb_def := "aircraft:id:4289"
	var bomber_def := "aircraft:id:4170"
	# 与专规 2.2f 同步的实际机型定义；测试只在内存里注入，不写回实库。
	if not probe_data.view.catalog.definitions.has(tb_def):
		probe_data.view.catalog.definitions[tb_def] = {
			"name": "Ge Hs.129",
			"air": {"normal": {"range": 54, "airCombat": 2, "bombing": 10, "airArmy": null,
				"fighter": false, "tankBuster": true, "transport": 0, "hipShoot": true},
				"reduced": {"range": 54, "airCombat": 1, "bombing": 5, "airArmy": null,
					"fighter": false, "tankBuster": true, "transport": 0, "hipShoot": true}}
		}
	if not probe_data.view.catalog.definitions.has(bomber_def):
		probe_data.view.catalog.definitions[bomber_def] = {
			"name": "Ge Ju.87D",
			"air": {"normal": {"range": 95, "airCombat": 1, "bombing": 17, "airArmy": null,
				"fighter": false, "tankBuster": false, "transport": 0, "hipShoot": true},
				"reduced": {"range": 95, "airCombat": 0, "bombing": 9, "airArmy": null,
					"fighter": false, "tankBuster": false, "transport": 0, "hipShoot": true}}
		}
	var state: Dictionary = source_case.get("state", {}).duplicate(true)
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("kind", "")) != "aircraft":
			continue
		piece["location"] = {"kind": "off-map-air"}
		piece["active"] = false
	state.pieces.append({"id": "test:tankbuster", "side": "axis", "kind": "aircraft",
		"definition": tb_def, "location": {"kind": "hex", "hex": "s13.11"}, "reduced": false, "active": true})
	state.pieces.append({"id": "test:bomber", "side": "axis", "kind": "aircraft",
		"definition": bomber_def, "location": {"kind": "hex", "hex": "s13.11"}, "reduced": false, "active": true})
	var target_id := "setup:land:id:2102:1"
	state.units[target_id]["hex"] = target
	state.units[target_id]["side"] = "soviet"
	state.units[target_id]["combat"] = true
	state.units[target_id]["combatClass"] = "armor"
	state.units[target_id]["strength"] = 5
	state.units["test:tank-spotter"] = {"kind": "land", "side": "axis", "hex": "s18.08",
		"combat": true, "definition": "land:id:2102", "steps": 2, "printedRe": 1, "strength": 1,
		"stepsLost": 0}
	state.cursor = {"turn": 1, "first": "axis", "phasing": "axis", "phase": "movement", "retention": "axis"}
	state.airMission = null
	state.barrage = null
	state.barrageHistory = []
	state.airHistory = []
	state.combat = null
	state.combatTargets = []
	state.turn.step.kind = "player-turn"
	state.turn.weather.flight = "normal"
	# 目标同时有敌方机场，检查侧栏不会把反坦克机塞进机场炮击或破路。
	state.airBases.append({"hex": target, "side": "soviet", "level": 1})
	var menu: Array = ScorpionView.menu_entries(state, "axis", {"hex": target}, probe_data)
	var saw_airbase := false
	var saw_trainbusting := false
	var saw_tankbuster_hip := false
	for entry: Dictionary in menu:
		for candidate: Dictionary in entry.get("actions", []):
			if str(candidate.get("type", "")) != "launch-air-mission":
				continue
			var ids: Array = candidate.get("unitIds", [])
			if str(candidate.get("mission", "")) == "barrage" \
					and str(candidate.get("targetKind", "")) == "air-base":
				saw_airbase = true
				expect.call(not ids.has("test:tankbuster"),
					"08 空军反坦克侧栏不把它列入机场炮击")
			if str(candidate.get("mission", "")) == "trainbusting":
				saw_trainbusting = true
				expect.call(not ids.has("test:tankbuster"),
					"08 空军反坦克侧栏不把它列入破路")
			if str(candidate.get("mission", "")) == "hip-shoot" and ids.has("test:tankbuster"):
				saw_tankbuster_hip = true
	expect.call(saw_airbase, "08 空军反坦克目标有敌方机场时仍保留普通机场炮击")
	expect.call(saw_trainbusting, "08 空军反坦克目标有敌方机场时仍保留普通破路")
	expect.call(saw_tankbuster_hip, "08 空军反坦克目标有黄/红单位时保留反坦克贴地射击")
	var action := {"type": "launch-air-mission", "mission": "barrage", "targetKind": "units",
		"target": {"kind": "hex", "hex": target},
		"unitIds": ["test:tankbuster", "test:bomber"]}
	var launched: Dictionary = AirOperations.apply(state, "axis", action, probe_data)
	expect.call(launched.ok, "08 空军反坦克从 launch-air-mission 走一般空军规则 · "
		+ str(launched.get("errorMessage", "")))
	if not launched.ok:
		return
	var next: Dictionary = launched.value
	expect.call(next.get("airMission") is Dictionary,
		"08 空军反坦克起飞后进入一般空军任务状态")
	if next.get("airMission") is Dictionary:
		var step: Dictionary = next.get("airMission", {}).get("step", {})
		expect.call(str(step.get("kind", "")) in ["barrage", "flak-loss"],
			"08 空军反坦克落点只进入炮击或 Flak 损失，不绕过一般任务流程")
	# 同一动作在非本方行动阶段必须被一般空军门禁拒绝，而不是靠特殊规则放行。
	var wrong: Dictionary = state.duplicate(true)
	wrong.cursor.phasing = "soviet"
	var rejected: Dictionary = AirOperations.apply(wrong, "axis", action, probe_data)
	expect.call(not rejected.ok and str(rejected.get("errorCode", "")) == "air_mission_phase",
		"08 空军反坦克同样受一般空军阶段门禁约束")


static func _replay(case: Dictionary, data: Dictionary, steps: int) -> Dictionary:
	var state: Dictionary = case.get("state", {}).duplicate(true)
	var actions: Array = case.get("actions", [])
	var actors: Array = case.get("actors", [])
	for index in mini(steps, actions.size()):
		var result: Dictionary = _apply(state, str(actors[index]) if index < actors.size() else "",
			actions[index], data)
		if not result.ok:
			return {}
		state = result.value
	return state


static func _case_of(cases: Array, id: String) -> Dictionary:
	for case: Dictionary in cases:
		if str(case.get("id", "")) == id:
			return case
	return {}


static func _find_stay_action(menu: Array) -> Variant:
	for entry: Dictionary in menu:
		for action: Dictionary in entry.get("actions", []):
			if str(action.get("type", "")) == "choose-airlift-landing" \
					and (action.get("unitIds", []) as Array).size() == 1:
				return action
	return null


static func _find_cargo_action(menu: Array) -> Variant:
	for entry: Dictionary in menu:
		for action: Dictionary in entry.get("actions", []):
			if str(action.get("type", "")) == "launch-air-mission" \
					and str(action.get("mission", "")) == "transport" \
					and not (action.get("cargoUnitIds", []) as Array).is_empty():
				return action
	return null


static func _find_airdrop_action(menu: Array, _case_id: String) -> Variant:
	for entry: Dictionary in menu:
		for action: Dictionary in entry.get("actions", []):
			if str(action.get("type", "")) == "launch-air-mission" \
					and str(action.get("mission", "")) == "air-drop" \
					and not (action.get("cargoUnitIds", []) as Array).is_empty():
				return action
	return null


static func _find_airdrop_supply_action(menu: Array, tokens: int) -> Variant:
	for entry: Dictionary in menu:
		for action: Dictionary in entry.get("actions", []):
			if str(action.get("type", "")) == "launch-air-mission" \
					and str(action.get("mission", "")) == "air-drop" \
					and int(action.get("supplyTokens", 0)) == tokens \
					and (action.get("cargoUnitIds", []) as Array).is_empty():
				return action
	return null


static func _find_typed_action(menu: Array, action_type: String) -> Variant:
	for entry: Dictionary in menu:
		for action: Dictionary in entry.get("actions", []):
			if str(action.get("type", "")) == action_type:
				return action
	return null


static func _find_action(menu: Array, action_type: String, kind: Variant, null_unit: bool = false) -> Variant:
	for entry: Dictionary in menu:
		var actions: Array = entry.get("actions", [])
		for action: Dictionary in actions:
			if str(action.get("type", "")) != action_type:
				continue
			if kind != null and str(action.get("mission", "")) != str(kind):
				continue
			if null_unit:
				if action.get("unitId") != null:
					continue
			elif action.get("unitId", "") == null and action_type == "respond-interception":
				continue
			return action
	return null


static func _action_with_unit(menu: Array, action_type: String, unit_id: String) -> Variant:
	for entry: Dictionary in menu:
		var actions: Array = entry.get("actions", [])
		for action: Dictionary in actions:
			if str(action.get("type", "")) != action_type:
				continue
			if (action.get("unitIds", []) as Array).has(unit_id):
				return action
	return null


static func _action_with_unit_mission(menu: Array, action_type: String, mission: String,
		unit_id: String) -> Variant:
	for entry: Dictionary in menu:
		var actions: Array = entry.get("actions", [])
		for action: Dictionary in actions:
			if str(action.get("type", "")) != action_type \
					or str(action.get("mission", "")) != mission:
				continue
			if (action.get("unitIds", []) as Array).has(unit_id):
				return action
	return null


static func _action_with_unit_target(menu: Array, action_type: String, mission: String,
		unit_id: String, target_kind: String) -> Variant:
	for entry: Dictionary in menu:
		for action: Dictionary in entry.get("actions", []):
			if str(action.get("type", "")) != action_type \
					or str(action.get("mission", "")) != mission:
				continue
			if (action.get("unitIds", []) as Array).has(unit_id) \
					and str(action.get("target", {}).get("kind", "")) == target_kind:
				return action
	return null


static func _action_with_target_kind(menu: Array, action_type: String, target_kind: String,
		unit_id: String) -> Variant:
	for entry: Dictionary in menu:
		for action: Dictionary in entry.get("actions", []):
			if str(action.get("type", "")) != action_type \
					or str(action.get("targetKind", "")) != target_kind:
				continue
			if (action.get("unitIds", []) as Array).has(unit_id):
				return action
	return null


## 菜单提交对照不经过重掷窗口：空军夹具由 TS 直接入口生成，reroll 行为另由 08-reroll 覆盖。
static func _direct_state(state: Dictionary) -> Dictionary:
	var direct := state.duplicate(true)
	direct.rerollHolder = null
	direct.erase("reroll")
	return direct


static func _submit_state(state: Dictionary, action: Dictionary, seat: String, data: Dictionary) -> Dictionary:
	var record := {"state": state.duplicate(true), "revision": 0, "receipts": []}
	return ScorpionMatch.submit(record, seat,
		{"id": "air-menu:%s:%s" % [seat, str(action.get("type", ""))],
			"expectedRevision": 0, "action": action.duplicate(true)}, data)



static func _build_data(fixture: Dictionary) -> Dictionary:
	var slice: Dictionary = fixture.get("data", {})
	var view: Dictionary = slice.get("view", {})
	return {
		"view": {"mapGraph": view.get("mapGraph", {}), "catalog": view.get("catalog", {}),
			"supplySources": view.get("supplySources", {}), "dates": view.get("dates", []),
			"arrivals": view.get("arrivals", []),
			"firstTurn": view.get("firstTurn", {"ground": "freeze", "flight": "normal", "vp": 0})},
		"deployment": slice.get("deployment", {}),
		"barrageTable": fixture.get("barrageTable", {}),
		"facilityBarrageTable": fixture.get("facilityBarrageTable", {}),
	}


static func _apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var action_type := str(action.get("type", ""))
	if AIR_TYPES.has(action_type):
		return AirOperations.apply(state, actor, action, data)
	if BARRAGE_TYPES.has(action_type):
		var applied: Dictionary = Barrage.apply(state, actor, action, data)
		if not applied.ok:
			return applied
		return AirOperations.finish_air_barrage(applied.value)
	return AirOperations.apply(state, actor, action, data)


static func _check_accepted(ctx: Dictionary, state: Dictionary, data: Dictionary, actions: Array,
		actors: Array, steps: Array, case_id: String) -> void:
	var expect: Callable = ctx.expect
	for index in actions.size():
		var action: Dictionary = actions[index]
		var actor := str(actors[index]) if index < actors.size() else ""
		var result: Dictionary = _apply(state, actor, action, data)
		expect.call(result.ok, "08 空军 %s 第 %d 步被接受 · %s" % [
			case_id, index + 1, str(result.get("errorMessage", ""))])
		if not result.ok:
			return
		state = result.value
		var after: Dictionary = steps[index].get("after", {})
		_compare_slice(ctx, state, after, "%s 第 %d 步" % [case_id, index + 1])


static func _check_reject(ctx: Dictionary, state: Dictionary, data: Dictionary, action: Dictionary,
		actors: Array, reject: Dictionary, case_id: String) -> void:
	var expect: Callable = ctx.expect
	var actor := str(actors[0]) if not actors.is_empty() else "soviet"
	var before := _snapshot(state)
	var result: Dictionary = _apply(state, actor, action, data)
	var expected_code := str(reject.get("code", ""))
	expect.call(not result.ok and str(result.get("errorCode", "")) == expected_code,
		"08 空军 %s 拒绝 · %s（实际 %s / %s）" % [
			case_id, expected_code, str(result.get("errorCode", "")), str(result.get("errorMessage", ""))])
	expect.call(_same(_snapshot(state), before), "08 空军 %s 拒绝不改盘面" % case_id)


static func _snapshot(state: Dictionary) -> Dictionary:
	var pieces := {}
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("kind", "")) != "aircraft":
			continue
		pieces[str(piece.get("id", ""))] = {
			"side": str(piece.get("side", "")), "kind": "aircraft",
			"definition": str(piece.get("definition", "")),
			"location": piece.get("location", {}),
			"reduced": piece.get("reduced") == true, "active": piece.get("active") == true,
		}
	var air_bases: Array = []
	for base: Dictionary in (state.get("airBases", []) as Array):
		air_bases.append({"hex": str(base.get("hex", "")), "side": str(base.get("side", "")),
			"level": int(base.get("level", 0))})
	var ground: Array = []
	var activity: Dictionary = state.get("groundActivity", {}) if state.get("groundActivity") is Dictionary else {}
	for raw_id: Variant in (activity.get("airlifted", []) as Array):
		var id := str(raw_id)
		var unit: Dictionary = (state.get("units", {}) as Dictionary).get(id, {})
		ground.append({"id": id, "hex": str(unit.get("hex", ""))})
	return {
		"pieces": pieces,
		"dumps": state.get("dumps", {}),
		"airMission": state.get("airMission"),
		"airHistory": state.get("airHistory", []),
		"ground": ground,
		"dropPlan": state.get("dropPlan"),
		"dropTrace": state.get("dropTrace"),
		"airfieldCapacityChoice": state.get("airfieldCapacityChoice"),
		"barrage": state.get("barrage"),
		"barrageHistory": state.get("barrageHistory", []),
		"trainbusting": state.get("trainbusting", []),
		"airBases": air_bases,
		"rng": state.get("rng", {}),
	}


static func _compare_slice(ctx: Dictionary, state: Dictionary, after: Dictionary, label: String) -> void:
	var expect: Callable = ctx.expect
	if not _same(_snapshot(state), after):
		expect.call(false, "08 空军 %s 盘面与 TS 不一致" % label)


static func _same(actual: Variant, expected: Variant) -> bool:
	if expected == null:
		return actual == null
	if actual is bool or expected is bool:
		return actual is bool and expected is bool and actual == expected
	if actual is int or actual is float or expected is int or expected is float:
		if not (actual is int or actual is float) or not (expected is int or expected is float):
			return false
		return absf(float(actual) - float(expected)) <= 1e-9
	if actual is String or expected is String:
		return actual is String and expected is String and actual == expected
	if actual is Array and expected is Array:
		if actual.size() != expected.size():
			return false
		for index: int in actual.size():
			if not _same(actual[index], expected[index]):
				return false
		return true
	if actual is Dictionary and expected is Dictionary:
		if actual.size() != expected.size():
			return false
		for key: Variant in expected:
			if not actual.has(key) or not _same(actual[key], expected[key]):
				return false
		return true
	return actual == expected


static func _fixture_path() -> String:
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	return (base + "/" + FIXTURE_REL).simplify_path()
