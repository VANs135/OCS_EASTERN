extends RefCounted

## 剧本 01 的补给阶段（`playerPhases` 里的 supply），与增援阶段的补给表分开：
## `dnieper_supply_phase.gd` 管增援窗口的掷骰/落点，本模块管 12.6/12.8/12.10e 的
## 「恢复 → 喂食 → 损耗 → 收口」。
## 当前落地分段：内部补给恢复结算 + 打开喂食窗口（trace 覆盖与编队锚点）。
## 喂食付款、损耗掷骰与 assign 按 campaign-supply-phase.ts 结构排在下一段。

const Result := preload("res://scripts/core/result.gd")
const Supply := preload("res://works/third-winter/rules/dnieper_supply.gd")

const TYPE_COMPLETE_RECOVERY := "complete-campaign-stock-recovery"
const ERROR_SIDE := "campaign_supply_wrong_side"
const ERROR_UNAVAILABLE := "campaign_supply_unavailable"
const ERROR_RECOVERY_OPEN := "campaign_supply_recovery_open"
const ERROR_FEEDING_UNMIGRATED := "campaign_supply_feeding_unmigrated"


## OCS 12.6 内部补给：每级恢复成本 = max(1, RE) × 2；多步单位按当前 RE，单步按 1。
static func recovery_cost(unit: Dictionary) -> int:
	var basis := int(unit.get("re", 1)) if unit.get("multiStep", false) else 1
	return maxi(1, basis) * 2


## campaignSupplyPosition：只有战斗面地面单位、且仍保有 RE 的算子进入补给盘面。
static func position(state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var opening: Dictionary = state.get("opening", {})
	var units_in: Dictionary = opening.get("units", {})
	var net: RefCounted = Supply.network_for(state, data, side)
	var units := {}
	for id: String in units_in:
		var unit: Dictionary = units_in[id]
		if str(unit.get("side", "")) != side or unit.get("combat") != true:
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		var printed_steps := maxi(1, int(unit.get("printedSteps", 1)))
		var steps := printed_steps - int(unit.get("stepsLost", 0))
		if steps < 1:
			continue
		var re := Supply.current_re(unit)
		if re <= 0:
			continue
		units[id] = {
			"hex": hex,
			"re": re,
			"steps": steps,
			"rating": int(unit.get("actionRating", 0)),
			"multiStep": printed_steps > 1,
			"formation": unit.get("formation"),
			"mode": str(unit.get("mode", "combat")),
			"mobility": str(unit.get("traceDrawMobility", unit.get("mobility", "leg"))),
			"internalStocks": unit.get("internalStocks"),
		}
	var sources := {}
	var dumps: Dictionary = state.get("supplyDumps", {}).get(side, {})
	for hex: String in dumps:
		var tokens := int(dumps[hex])
		if tokens > 0:
			sources["dump:" + hex] = {"kind": "dump", "hex": hex, "tokens": tokens}
	# 地图边缘/书明补给源：无限且不记账（12.6 边缘源不消耗具象堆）。
	for hex: Variant in data.get("view", {}).get("supplySources", {}).get(side, []):
		var key := "edge:" + str(hex)
		if not sources.has(key):
			sources[key] = {"kind": "edge", "hex": str(hex), "tokens": 0}
	return {"units": units, "sources": sources, "network": net, "side": side}


static func can_use(pos: Dictionary, unit_id: String, key: String) -> bool:
	var unit: Variant = pos.units.get(unit_id)
	var source: Variant = pos.sources.get(key)
	if not unit is Dictionary or not source is Dictionary:
		return false
	var u: Dictionary = unit
	var s: Dictionary = source
	return (pos.network as RefCounted).can_use_dump(u.hex, s.hex, u.mobility)


## 内部补给仍有余额、且本轮付得起的单位必须先恢复（12.6）。
static func recovery_duties(pos: Dictionary) -> Dictionary:
	var unit_ids := []
	var remainder := {}
	for id: String in pos.units:
		var unit: Dictionary = pos.units[id]
		var stocks: Variant = unit.get("internalStocks")
		if not (stocks is int or stocks is float) or int(stocks) <= 0:
			continue
		var available := 0
		for key: String in pos.sources:
			var source: Dictionary = pos.sources[key]
			if source.kind != "dump" or not can_use(pos, id, key):
				continue
			available += int(source.tokens)
			remainder[key] = int(source.tokens)
		if available >= recovery_cost(unit):
			unit_ids.append(id)
	return {"unitIds": unit_ids, "remainder": remainder}


static func _anchor(option: Dictionary) -> String:
	if str(option.get("kind", "")) == "direct":
		return "direct:" + str(option.get("source", ""))
	return "hq:" + str(option.get("headquarters", option.get("from", "")))


## OCS 12.6f：按编队把「是否共享一个 trace 锚点」分成直取/经 HQ 两类。
static func open_feeding(pos: Dictionary) -> Dictionary:
	var trace := {}
	var exempt := []
	var by_formation := {}
	for id: String in pos.units:
		var unit: Dictionary = pos.units[id]
		trace[id] = (pos.network as RefCounted).trace(unit.hex, unit.mobility)
		if unit.get("traceExempt") == true:
			exempt.append(id)
			continue
		var formation: Variant = unit.get("formation")
		if formation is String and str(formation) != "":
			if not by_formation.has(formation):
				by_formation[formation] = []
			by_formation[formation].append(id)
	var formations := []
	for formation: String in by_formation:
		var members: Array = by_formation[formation]
		var choices_by_unit := []
		var anchors := {}
		for id: String in members:
			var choices := {}
			for option: Dictionary in trace[id]:
				var anchor := _anchor(option)
				choices[anchor] = true
				anchors[anchor] = true
			if choices.is_empty():
				continue
			choices_by_unit.append(choices)
		if anchors.is_empty():
			continue
		# 编队里每个成员都能走到同一个源，才算本来就有 trace；否则要玩家选锚点。
		var shared := false
		for candidate: String in anchors:
			var all := true
			for choices: Dictionary in choices_by_unit:
				if not choices.has(candidate):
					all = false
					break
			if all:
				shared = true
				break
		if not shared:
			formations.append({"formation": formation, "members": members, "anchors": anchors.keys()})
	return {"trace": trace, "exempt": exempt, "formations": formations, "fed": [], "reBySource": {}}


static func has_trace(feeding: Dictionary, id: String) -> bool:
	if (feeding.get("exempt", []) as Array).has(id):
		return true
	var selected := ""
	for entry: Dictionary in feeding.get("formations", []):
		if (entry.get("members", []) as Array).has(id):
			selected = str(entry.get("selected", ""))
			break
	var options: Array = feeding.get("trace", {}).get(id, [])
	for option: Dictionary in options:
		if selected == "" or _anchor(option) == selected:
			return true
	return false


## 侧栏只读：当前有多少战斗单位没有 trace、编队里需要选锚点的有几组。
static func view(state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var window: Variant = state.get("supplyPhase")
	if not window is Dictionary:
		return {"segment": "stock-recovery", "segmentLabel": "补给·内部补给恢复"}
	var feeding: Dictionary = (window as Dictionary).get("feeding", {})
	var pos := position(state, data, side)
	var untraced := 0
	var total := 0
	for id: String in pos.units:
		total += 1
		if not has_trace(feeding, id):
			untraced += 1
	return {"segment": "trace-and-feeding", "segmentLabel": "补给·trace 与喂食",
		"units": total, "untraced": untraced, "pendingFormations": (feeding.get("formations", []) as Array).size()}


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure(ERROR_SIDE, "补给阶段只能由当前行动方结算")
	var pos := position(state, data, actor)
	if pos.units.is_empty() and pos.sources.is_empty():
		return Result.failure(ERROR_UNAVAILABLE, "01 补给盘面不可用")
	var window: Variant = state.get("supplyPhase")
	var kind := str(action.get("type", ""))
	if not window is Dictionary:
		if kind != TYPE_COMPLETE_RECOVERY:
			return Result.failure(ERROR_RECOVERY_OPEN, "先结算内部补给恢复")
		var duties: Dictionary = recovery_duties(pos)
		if not (duties.unitIds as Array).is_empty():
			return Result.failure(ERROR_RECOVERY_OPEN, "还有付得起的内部补给未恢复")
		state["supplyPhase"] = {"feeding": open_feeding(pos)}
		return Result.success(state)
	return Result.failure(ERROR_FEEDING_UNMIGRATED, "01 的喂食与损耗尚未迁移")
