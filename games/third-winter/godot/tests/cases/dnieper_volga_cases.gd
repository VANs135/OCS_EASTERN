extends RefCounted

## TTW 1.4 伏尔加级河段几何与 1.4a 桥瞬毁。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperCombat := preload("res://works/third-winter/rules/dnieper_combat.gd")
const CampaignWeather := preload("res://works/third-winter/rules/campaign_weather.gd")
const DnieperVolga := preload("res://works/third-winter/rules/dnieper_volga.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"
const BRIDGE := "D24.4|D25.4"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 伏尔加数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_geometry(expect, data)
	_decisions(expect, data)
	_crossing(expect, data)
	_movement(expect, data)
	_crossing_move(expect, data)
	_combat_crossing(expect, data)
	_advance(expect, data)
	_ferry(expect, data)
	_repair(expect, data)
	_ice(expect)


static func _geometry(expect: Callable, data: Dictionary) -> void:
	var graph: Dictionary = data.view.mapGraph
	var volga := 0
	var major := 0
	for key: String in graph.edges:
		var parts := key.split("|")
		if parts.size() != 2:
			continue
		if DnieperVolga.is_volga(graph, parts[0], parts[1]):
			volga += 1
		elif DnieperVolga.is_major(graph, parts[0], parts[1]):
			major += 1
	expect.call(volga == 147, "01 伏尔加级河格边 147 · 实 %d" % volga)
	expect.call(major == 448, "01 Major 河格边 448 · 实 %d" % major)
	expect.call(DnieperVolga.is_volga(graph, "D11.2", "D11.3"), "D11.02 段属伏尔加级")
	var bridges: Array = DnieperVolga.printed_bridges(graph)
	expect.call(bridges.size() == 9, "01 印刷伏尔加级桥 9 座 · 实 %d" % bridges.size())
	expect.call(bridges.has(BRIDGE), "D24.4–D25.4 是印刷伏尔加级桥")
	expect.call(not DnieperVolga.printed_bridges(graph).has("D14.3|D15.3"),
		"Kherson 铁路渡口不是可炸的印刷桥")


static func _decisions(expect: Callable, data: Dictionary) -> void:
	var graph: Dictionary = data.view.mapGraph
	var soviet := {"side": "soviet", "combat": true}
	expect.call(DnieperVolga.decisions_at({}, graph, soviet, "D24.4") == [BRIDGE],
		"苏军战斗单位进入桥端提出炸桥")
	expect.call(DnieperVolga.decisions_at({}, graph, soviet, "D25.4") == [BRIDGE],
		"桥另一端同样提出炸桥")
	expect.call(DnieperVolga.decisions_at({}, graph, {"side": "axis", "combat": true}, "D24.4").is_empty(),
		"轴心单位进入桥端不提出")
	expect.call(DnieperVolga.decisions_at({}, graph, {"side": "soviet", "combat": false}, "D24.4").is_empty(),
		"苏军非战斗单位进入桥端不提出")
	expect.call(DnieperVolga.decisions_at({}, graph, soviet, "D24.5").is_empty(),
		"远离桥端不提出")

	var declined := DnieperVolga.settle_decisions({}, [BRIDGE], {BRIDGE: "decline"})
	expect.call(declined.ok, declined.get("message", "可不炸桥"))
	if declined.ok:
		expect.call(DnieperVolga.condition(declined.value, graph, "D24.4", "D25.4") == "intact",
			"不炸保持完好")
		expect.call(DnieperVolga.decisions_at(declined.value, graph, soviet, "D24.4").is_empty(),
			"拒绝后该桥机会用尽，不能再炸")
	var destroyed := DnieperVolga.settle_decisions({}, [BRIDGE], {BRIDGE: "destroy"})
	expect.call(destroyed.ok, destroyed.get("message", "可炸桥"))
	if destroyed.ok:
		expect.call(DnieperVolga.condition(destroyed.value, graph, "D24.4", "D25.4") == "destroyed",
			"炸毁后桥况为 destroyed")
		expect.call(DnieperVolga.decisions_at(destroyed.value, graph, soviet, "D24.4").is_empty(),
			"炸毁后不再重复提出")
	expect.call(not DnieperVolga.settle_decisions({}, [BRIDGE], {}).ok, "必须对全部提出的桥作答")
	expect.call(not DnieperVolga.settle_decisions({}, [BRIDGE], {"D11.2|D11.3": "destroy"}).ok,
		"不能对未提出的桥作答")


static func _crossing(expect: Callable, data: Dictionary) -> void:
	var graph: Dictionary = data.view.mapGraph
	var dry := {"weatherHistory": {"ice": false}, "ferries": []}
	var intact: Variant = DnieperVolga.crossing_cost(dry, graph, "soviet", "D24.4", "D25.4", "leg", "dry")
	expect.call(intact is float and is_equal_approx(float(intact), 0.5),
		"完好桥按公路 0.5 MP 过河 · 实 %s" % str(intact))
	expect.call(DnieperVolga.crossing_cost(dry, graph, "soviet", "D14.3", "D15.3", "leg", "dry") == null,
		"无桥无渡口无冰时不能过伏尔加级河")
	expect.call(DnieperVolga.crossing_cost(dry, graph, "soviet", "D14.3", "D15.3", "track", "dry") == null,
		"履带单位不能过无桥伏尔加级河")

	var blown := {"weatherHistory": {"ice": false}, "ferries": [],
		"volgaBridges": {BRIDGE: {"condition": "destroyed", "firstApproach": "resolved"}}}
	expect.call(DnieperVolga.crossing_cost(blown, graph, "soviet", "D24.4", "D25.4", "leg", "dry") == "all",
		"Leg 可经炸桥过河并耗尽移动力")
	expect.call(DnieperVolga.crossing_cost(blown, graph, "soviet", "D24.4", "D25.4", "track", "dry") == null,
		"履带单位不能经炸桥过河")

	var frozen := {"weatherHistory": {"ice": true}, "ferries": []}
	expect.call(DnieperVolga.crossing_cost(frozen, graph, "soviet", "D14.3", "D15.3", "leg", "dry") == "all",
		"冰面 Leg 可过无桥伏尔加级河")
	expect.call(DnieperVolga.crossing_cost(frozen, graph, "soviet", "D14.3", "D15.3", "track", "dry") == null,
		"冰面也只有 Leg 可过无桥伏尔加级河")

	var ferried := {"weatherHistory": {"ice": false}, "ferries": [
		{"id": "ferry:1", "hex": "D14.3", "side": "soviet", "pontoonId": "p"}]}
	expect.call(DnieperVolga.crossing_cost(ferried, graph, "soviet", "D14.3", "D15.3", "leg", "dry") == "all",
		"本方渡口让 Leg 过河")
	expect.call(DnieperVolga.crossing_cost(ferried, graph, "axis", "D14.3", "D15.3", "leg", "dry") == null,
		"渡口只供拥有方使用")
	expect.call(DnieperVolga.crossing_cost(ferried, graph, "soviet", "D14.3", "D15.3", "track", "dry") == null,
		"渡口只供 Leg 使用")


static func _movement(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	record.state.opening.units = {
		"campaign-setup:1": _unit(data.opening.units["campaign-setup:1"], "D24.5"),
		"campaign-setup:2": _unit(data.opening.units["campaign-setup:2"], "D24.5"),
	}
	var offered := DnieperCampaign.submit(record, "soviet", {"id": "bridge-0",
		"expectedRevision": record.revision, "action": {"type": "move-campaign-ground",
			"movers": [{"id": "campaign-setup:1"}], "path": ["D24.4"]}}, data)
	expect.call(not offered.ok and offered.errorCode == "movement_bridge_decision",
		"未给炸桥决定时移动被拒")
	if offered.ok:
		return
	record.state.opening.units["campaign-setup:1"].hex = "D24.5"
	var blown := DnieperCampaign.submit(record, "soviet", {"id": "bridge-1",
		"expectedRevision": record.revision, "action": {"type": "move-campaign-ground",
			"movers": [{"id": "campaign-setup:1"}], "path": ["D24.4"],
			"bridgeDecisions": {BRIDGE: "destroy"}}}, data)
	expect.call(blown.ok, blown.get("message", "带炸桥决定的移动可提交"))
	if not blown.ok:
		return
	expect.call(str(blown.value.record.state.opening.units["campaign-setup:1"].hex) == "D24.4",
		"移动落到桥端")
	expect.call(str(blown.value.record.state.volgaBridges[BRIDGE].condition) == "destroyed",
		"桥况随移动落账")
	var again := DnieperCampaign.submit(blown.value.record, "soviet", {"id": "bridge-2",
		"expectedRevision": blown.value.record.revision, "action": {"type": "move-campaign-ground",
			"movers": [{"id": "campaign-setup:2"}], "path": ["D24.4"]}}, data)
	expect.call(again.ok, again.get("message", "第二次进入不再要求炸桥决定"))


static func _crossing_move(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	record.state.volgaBridges = {BRIDGE: {"condition": "destroyed", "firstApproach": "resolved"}}
	record.state.opening.units = {
		"campaign-setup:1": _unit(data.opening.units["campaign-setup:1"], "D25.4")}
	var leg := DnieperMovement.check(record.state, "soviet", "campaign-setup:1", ["D24.4"], data)
	expect.call(leg.ok, leg.get("message", "Leg 可经炸桥过河"))
	if leg.ok:
		expect.call(is_equal_approx(float(leg.spent), 3.0), "炸桥横渡耗尽 3 MP · 实 %s" % str(leg.spent))

	var truck_record := _record(data)
	truck_record.state.volgaBridges = {BRIDGE: {"condition": "destroyed", "firstApproach": "resolved"}}
	truck_record.state.opening.units = {
		"campaign-setup:8": _unit(data.opening.units["campaign-setup:8"], "D25.4")}
	truck_record.state.opening.units["campaign-setup:8"]["fueled"] = true
	var truck := DnieperMovement.check(truck_record.state, "soviet", "campaign-setup:8", ["D24.4"], data)
	expect.call(not truck.ok and truck.errorCode == "movement_passable",
		"履带单位不能经炸桥过河")

	var intact_record := _record(data)
	intact_record.state.volgaBridges = {BRIDGE: {"condition": "intact", "firstApproach": "resolved"}}
	intact_record.state.opening.units = {
		"campaign-setup:8": _unit(data.opening.units["campaign-setup:8"], "D25.4")}
	intact_record.state.opening.units["campaign-setup:8"]["fueled"] = true
	var intact: Dictionary = DnieperMovement.check(intact_record.state, "soviet", "campaign-setup:8", ["D24.4"], data)
	expect.call(intact.ok, intact.get("message", "履带单位可走完好桥"))
	if intact.ok:
		expect.call(is_equal_approx(float(intact.spent), 0.5), "完好桥按公路 0.5 MP · 实 %s" % str(intact.spent))


static func _combat_crossing(expect: Callable, data: Dictionary) -> void:
	var graph: Dictionary = data.view.mapGraph
	var intact := {"weatherHistory": {"ice": false}, "ferries": [],
		"volgaBridges": {BRIDGE: {"condition": "intact", "firstApproach": "resolved"}}}
	expect.call(DnieperVolga.attack_eligible(intact, graph, "soviet", "D24.4", "D25.4", "track"),
		"完好桥任何机动方式可攻")
	var blown := {"weatherHistory": {"ice": false}, "ferries": [],
		"volgaBridges": {BRIDGE: {"condition": "destroyed", "firstApproach": "resolved"}}}
	expect.call(DnieperVolga.attack_eligible(blown, graph, "soviet", "D24.4", "D25.4", "leg"),
		"Leg 可经炸桥攻击")
	expect.call(not DnieperVolga.attack_eligible(blown, graph, "soviet", "D24.4", "D25.4", "track"),
		"履带不能经炸桥攻击")
	var dry := {"weatherHistory": {"ice": false}, "ferries": []}
	expect.call(not DnieperVolga.attack_eligible(dry, graph, "soviet", "D11.2", "D11.3", "leg"),
		"无桥无渡口且未冻结时 Leg 也不能攻击")
	var frozen := {"weatherHistory": {"ice": true}, "ferries": []}
	expect.call(DnieperVolga.attack_eligible(frozen, graph, "soviet", "D11.2", "D11.3", "leg"),
		"冻结后 Leg 可攻无桥河岸")
	expect.call(DnieperVolga.attack_eligible(dry, graph, "soviet", "D14.3", "D15.3", "leg"),
		"赫尔松铁路渡口 Leg 可攻")
	expect.call(not DnieperVolga.attack_eligible(dry, graph, "soviet", "D14.3", "D15.3", "track"),
		"赫尔松铁路渡口非 Leg 不可攻")

	expect.call(is_equal_approx(DnieperVolga.ferry_attack_factor(intact, graph, "soviet", "D24.4", "D25.4"), 1.0),
		"完好桥攻击力不按渡口减")
	var ferried := {"weatherHistory": {"ice": false}, "ferries": [
		{"id": "ferry:1", "hex": "D14.3", "side": "soviet", "pontoonId": "p"}]}
	expect.call(is_equal_approx(DnieperVolga.ferry_attack_factor(ferried, graph, "soviet", "D14.3", "D15.3"), 0.25),
		"跨渡口攻击力 ×¼")
	expect.call(is_equal_approx(DnieperVolga.ferry_attack_factor(ferried, graph, "axis", "D14.3", "D15.3"), 1.0),
		"非拥有方不享渡口过河，也不按渡口减力")

	expect.call(DnieperVolga.retreat_eligible(intact, graph, "D24.4", "D25.4", "track"),
		"完好桥任何单位可撤退")
	expect.call(not DnieperVolga.retreat_eligible(blown, graph, "D24.4", "D25.4", "leg"),
		"未冻结时 Leg 也不能经炸桥撤退")
	expect.call(DnieperVolga.retreat_eligible(frozen, graph, "D11.2", "D11.3", "leg"),
		"冻结时 Leg 可经伏尔加级河岸撤退")
	expect.call(not DnieperVolga.retreat_eligible(frozen, graph, "D14.3", "D15.3", "leg"),
		"赫尔松铁路渡口不可撤退")
	var step := _record(data)
	step.state.opening.units = {
		"campaign-setup:1": _unit(data.opening.units["campaign-setup:1"], "D24.4")}
	var route := {"units": ["campaign-setup:1"], "path": ["D24.3"]}
	var refused := DnieperCombat._retreat_step(step.state, "soviet", route, 0, {}, data)
	expect.call(not refused.ok, "撤退步接入伏尔加限制（D24.4–D24.3 无桥不撤）")
	route.path = ["D25.4"]
	var allowed := DnieperCombat._retreat_step(step.state, "soviet", route, 0, {}, data)
	expect.call(allowed.ok, allowed.get("message", "完好桥可撤退"))


static func _advance(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "combat"}
	record.state.opening.units = {
		"campaign-setup:1": _unit(data.opening.units["campaign-setup:1"], "D25.4"),
		"campaign-setup:2": _unit(data.opening.units["campaign-setup:2"], "D25.4"),
		"campaign-setup:8": _unit(data.opening.units["campaign-setup:8"], "D25.4")}
	record.state.combat = {"step": "advance", "attacker": "soviet", "defender": "axis",
		"target": "D24.4", "attackers": ["campaign-setup:1", "campaign-setup:2"]}
	var over := DnieperCombat.apply(record.state, "soviet",
		{"type": "advance-campaign-combat"}, data)
	expect.call(not over.ok and over.errorCode == "combat_advance_volga",
		"跨伏尔加级河推进超过 3 RE 被拒")
	record.state.combat.attackers = ["campaign-setup:1"]
	var one := DnieperCombat.apply(record.state, "soviet",
		{"type": "advance-campaign-combat"}, data)
	expect.call(one.ok, one.get("message", "3 RE 以内可推进"))
	if one.ok:
		expect.call(str(one.value.opening.units["campaign-setup:1"].hex) == "D24.4", "推进落到对岸")
		expect.call(int(one.value.volgaAdvance.re[BRIDGE]) == 3, "推进账记入该河岸 3 RE")


static func _ferry(expect: Callable, data: Dictionary) -> void:
	var pontoon := "campaign-setup:24"
	var wrong := _record(data)
	wrong.state.cursor.phase = "exploitation"
	wrong.state.opening.units = {pontoon: _unit(data.opening.units[pontoon], "D24.4")}
	var early: Dictionary = DnieperCampaign.submit(wrong, "soviet", {"id": "ferry-early",
		"expectedRevision": wrong.revision, "action": {"type": "deploy-campaign-ferry",
			"unitId": pontoon}}, data)
	expect.call(not early.ok and early.errorCode == "pontoon_phase", "只有移动阶段可架渡口")

	var record := _record(data)
	record.state.opening.units = {pontoon: _unit(data.opening.units[pontoon], "D24.4")}
	var deployed: Dictionary = DnieperCampaign.submit(record, "soviet", {"id": "ferry-deploy",
		"expectedRevision": record.revision, "action": {"type": "deploy-campaign-ferry",
			"unitId": pontoon}}, data)
	expect.call(deployed.ok, deployed.get("message", "战斗面舟桥可放渡口"))
	if not deployed.ok:
		return
	var after: Dictionary = deployed.value.record
	expect.call((after.state.ferries as Array).size() == 1, "渡口标记落到舟桥格")
	var again: Dictionary = DnieperCampaign.submit(after, "soviet", {"id": "ferry-again",
		"expectedRevision": after.revision, "action": {"type": "deploy-campaign-ferry",
			"unitId": pontoon}}, data)
	expect.call(not again.ok and again.errorCode == "pontoon_ferry_exists", "同一舟桥不能再放渡口")
	var locked: Dictionary = DnieperMovement.check(after.state, "soviet", pontoon, ["D24.5"], data)
	expect.call(not locked.ok and locked.errorCode == "movement_ferry_lock", "渡口未撤舟桥不能移动")

	var removed: Dictionary = DnieperCampaign.submit(after, "soviet", {"id": "ferry-remove",
		"expectedRevision": after.revision, "action": {"type": "remove-campaign-ferry",
			"unitId": pontoon}}, data)
	expect.call(removed.ok, removed.get("message", "可撤除本方渡口"))
	if not removed.ok:
		return
	var cleared: Dictionary = removed.value.record
	expect.call((cleared.state.ferries as Array).is_empty(), "撤除后渡口清空")
	expect.call((cleared.state.groundMovement.usedFerryIds as Array).has("ferry:%s" % pontoon),
		"撤除的渡口本阶段禁用")
	var missing: Dictionary = DnieperCampaign.submit(cleared, "soviet", {"id": "ferry-missing",
		"expectedRevision": cleared.revision, "action": {"type": "remove-campaign-ferry",
			"unitId": pontoon}}, data)
	expect.call(not missing.ok and missing.errorCode == "pontoon_ferry_missing", "无渡口可撤时被拒")

	var flow := _record(data)
	flow.state.opening.units = {
		pontoon: _unit(data.opening.units[pontoon], "D24.4"),
		"campaign-setup:2": _unit(data.opening.units["campaign-setup:2"], "D24.4"),
		"campaign-setup:7": _unit(data.opening.units["campaign-setup:7"], "D24.4"),
		"campaign-setup:4": _unit(data.opening.units["campaign-setup:4"], "D24.4")}
	var opened: Dictionary = DnieperCampaign.submit(flow, "soviet", {"id": "ferry-open",
		"expectedRevision": flow.revision, "action": {"type": "deploy-campaign-ferry",
			"unitId": pontoon}}, data)
	expect.call(opened.ok, opened.get("message", "容量测试前先架渡口"))
	if not opened.ok:
		return
	var first: Dictionary = DnieperCampaign.submit(opened.value.record, "soviet", {"id": "ferry-a",
		"expectedRevision": opened.value.record.revision, "action": {"type": "move-campaign-ground",
			"movers": [{"id": "campaign-setup:2"}], "path": ["D24.3"]}}, data)
	expect.call(first.ok, first.get("message", "2 RE 可经渡口过河"))
	if not first.ok:
		return
	var over: Dictionary = DnieperCampaign.submit(first.value.record, "soviet", {"id": "ferry-b",
		"expectedRevision": first.value.record.revision, "action": {"type": "move-campaign-ground",
			"movers": [{"id": "campaign-setup:7"}], "path": ["D24.3"]}}, data)
	expect.call(not over.ok and over.errorCode == "movement_ferry_capacity",
		"同一渡口河岸每阶段最多 3 RE")
	var third: Dictionary = DnieperCampaign.submit(first.value.record, "soviet", {"id": "ferry-c",
		"expectedRevision": first.value.record.revision, "action": {"type": "move-campaign-ground",
			"movers": [{"id": "campaign-setup:4"}], "path": ["D24.3"]}}, data)
	expect.call(third.ok, third.get("message", "再用 1 RE 正好满 3 RE"))
	if third.ok:
		var ledger: Dictionary = third.value.record.state.groundMovement.crossedReByHexside
		expect.call(int(ledger.get("D24.3|D24.4", 0)) == 3, "渡口用量记入两侧合计 3 RE")


static func _repair(expect: Callable, data: Dictionary) -> void:
	var pontoon := "campaign-setup:24"
	var record := _record(data)
	record.state.volgaBridges = {BRIDGE: {"condition": "destroyed", "firstApproach": "resolved"}}
	record.state.opening.units = {pontoon: _unit(data.opening.units[pontoon], "D24.4")}
	var declared: Dictionary = DnieperCampaign.submit(record, "soviet", {"id": "repair-1",
		"expectedRevision": record.revision, "action": {"type": "repair-campaign-volga-bridge",
			"unitId": pontoon, "bridgeId": BRIDGE}}, data)
	expect.call(declared.ok, declared.get("message", "战斗面舟桥可在桥端下达修复令"))
	if not declared.ok:
		return
	expect.call((declared.value.record.state.volgaBridgeRepairs[BRIDGE].orders as Array).size() == 1,
		"修复令登记本回合一次")
	var twice: Dictionary = DnieperCampaign.submit(declared.value.record, "soviet", {"id": "repair-2",
		"expectedRevision": declared.value.record.revision, "action": {"type": "repair-campaign-volga-bridge",
			"unitId": pontoon, "bridgeId": BRIDGE}}, data)
	expect.call(not twice.ok and twice.errorCode == "pontoon_repair_ordered", "同一回合不能重复下单")

	var closing: Dictionary = declared.value.record
	closing.state.movementSegment = "barrage"
	var closed: Dictionary = DnieperCampaign.submit(closing, "soviet", {"id": "repair-close",
		"expectedRevision": closing.revision, "action": {"type": "complete-campaign-movement-phase"}}, data)
	expect.call(closed.ok, closed.get("message", "移动阶段可收口"))
	if closed.ok:
		expect.call(int(closed.value.record.state.volgaBridgeRepairs[BRIDGE].phases) == 1,
			"整段留在桥端使修复进度 +1")
		expect.call((closed.value.record.state.volgaBridgeRepairs[BRIDGE].orders as Array).is_empty(),
			"修复令在阶段收口时消费")

	var ready: Dictionary = record.state.duplicate(true)
	ready.turn = 2
	ready.volgaBridgeRepairs = {BRIDGE: {"side": "soviet", "phases": 4, "orders": [], "readyTurn": 2}}
	DnieperVolga.begin_movement_phase(ready, "soviet", data)
	expect.call(DnieperVolga.condition(ready, data.view.mapGraph, "D24.4", "D25.4") == "repaired",
		"第五个移动阶段开始时桥启用为 repaired")
	expect.call((ready.get("volgaBridgeRepairs", {}) as Dictionary).is_empty(), "修好后移除修复记录")
	var early: Dictionary = record.state.duplicate(true)
	early.volgaBridgeRepairs = {BRIDGE: {"side": "soviet", "phases": 4, "orders": [], "readyTurn": 2}}
	DnieperVolga.begin_movement_phase(early, "soviet", data)
	expect.call(DnieperVolga.condition(early, data.view.mapGraph, "D24.4", "D25.4") == "destroyed",
		"未到第五个移动阶段不提前启用")

	var occupied: Dictionary = record.state.duplicate(true)
	occupied.opening.units = {pontoon: _unit(data.opening.units[pontoon], "D24.4"),
		"campaign-setup:422": _unit(data.opening.units["campaign-setup:422"], "D25.4")}
	occupied.volgaBridgeRepairs = {BRIDGE: {"side": "soviet", "phases": 2, "orders": [], "readyTurn": 0}}
	DnieperVolga.reconcile_repairs(occupied, data)
	expect.call((occupied.get("volgaBridgeRepairs", {}) as Dictionary).is_empty(),
		"敌方有攻击力单位占桥端时进度全部作废")

	var halted: Dictionary = record.state.duplicate(true)
	halted.opening.units = {pontoon: _unit(data.opening.units[pontoon], "D24.4"),
		"campaign-setup:422": _unit(data.opening.units["campaign-setup:422"], "D24.5")}
	halted.volgaBridgeRepairs = {BRIDGE: {"side": "soviet", "phases": 1, "readyTurn": 0,
		"orders": [{"turn": int(halted.get("turn", 1)), "pontoonId": pontoon}]}}
	DnieperVolga.finish_repair_phase(halted, "soviet", data)
	expect.call(int(halted.volgaBridgeRepairs[BRIDGE].phases) == 1, "敌方战斗单位相邻时当回合不推进")

	var moved: Dictionary = record.state.duplicate(true)
	moved.volgaBridgeRepairs = {BRIDGE: {"side": "soviet", "phases": 1, "readyTurn": 0,
		"orders": [{"turn": int(moved.get("turn", 1)), "pontoonId": pontoon}]}}
	moved.groundMovement.moved = [pontoon]
	DnieperVolga.finish_repair_phase(moved, "soviet", data)
	expect.call(int(moved.volgaBridgeRepairs[BRIDGE].phases) == 1, "舟桥本段移动过则当回合不推进")


static func _ice(expect: Callable) -> void:
	var previous := {"freezeRun": 2, "thawRun": 0, "aprilMudRun": 0, "ice": false, "iceNextTurn": true}
	var resolved: Dictionary = CampaignWeather.resolve({"month": 12, "day": 1}, previous,
		func(_key: String) -> int: return 1, {"ground": "freeze", "flight": "normal"})
	expect.call(resolved.get("ok") == true and resolved.state.ice == true, "第三次冻结当回合河面转 Ice")
	expect.call(resolved.get("ok") == true and resolved.get("removeFerries") == true,
		"转冰时立即移除全部渡口标记")


static func _record(data: Dictionary) -> Dictionary:
	var record: Dictionary = DnieperCampaign.create_record(data.opening, 9.0).value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	record.state.opening.hexControl = {}
	record.state.groundMovement = {"moved": [], "zocLocks": []}
	return record


static func _unit(template: Dictionary, hex: String) -> Dictionary:
	var unit: Dictionary = template.duplicate(true)
	unit["hex"] = hex
	unit.erase("reserve")
	unit.erase("mode")
	return unit
