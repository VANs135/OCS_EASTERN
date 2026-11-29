extends RefCounted

## 08 空运补给（src/match/scorpion-airlift.ts，OCS v4.3 §14.8）。
## 本切片只接补给货载：运输机在 supplySource 装载 T，飞到本方机场后按运力卸载；
## 地面单位装载/卸载与空投留到后续切片，遇到 `unitIds` 直接返回 `air_cargo_units_unsupported`。
## 运力模式：normal（1×/1 倍）、double-capacity（2×/0.5 倍）、extended（1×/2 倍且留场）。

const Result := preload("res://scripts/core/result.gd")
const AirBases := preload("res://works/third-winter/rules/air_bases.gd")
const Airbase := preload("res://scripts/rules/series/airbase.gd")
const SupplyDumps := preload("res://works/third-winter/rules/supply_dumps.gd")

const MODES := {
	"normal": {"range": 1.0, "capacity": 1, "stay": false},
	"double-capacity": {"range": 0.5, "capacity": 2, "stay": false},
	"extended": {"range": 2.0, "capacity": 1, "stay": true},
}


static func mode_limits(mode: String) -> Dictionary:
	var limits: Variant = MODES.get(mode)
	return limits if limits is Dictionary else {}


static func normalize_mode(value: Variant) -> String:
	var mode := str(value)
	return mode if MODES.has(mode) else ""


## 解析 action.flightModes；每架飞机至多一个模式，未知模式拒绝。
static func modes_from_action(action: Dictionary) -> Dictionary:
	var modes := {}
	for entry: Variant in (action.get("flightModes", []) as Array):
		if not entry is Dictionary:
			return {}
		var id := str(entry.get("id", ""))
		var mode := normalize_mode(entry.get("mode"))
		if id.is_empty() or mode.is_empty() or modes.has(id):
			return {}
		modes[id] = mode
	return modes


static func source_key(side: String, source: Dictionary) -> String:
	if str(source.get("kind", "")) == "hex":
		return "%s:hex:%s" % [side, str(source.get("hex", ""))]
	return "%s:air-box" % side


## 装载补给：校验 supplySource 库存、每架运输机航程/运力与货载总量。
## 返回 Result.success({airlift, dumps})；airlift 中不含地面单位。
static func load(state: Dictionary, side: String, target: Dictionary, action: Dictionary,
		flights: Array, profiles: Array, data: Dictionary) -> Dictionary:
	if not (action.get("cargoUnitIds", []) as Array).is_empty():
		return Result.failure("air_cargo_units_unsupported", "空运地面单位尚未接入本切片")
	var tokens := int(action.get("supplyTokens", 0))
	if tokens < 0:
		return Result.failure("air_cargo_tokens", "空运补给数量不能为负")
	if tokens == 0:
		return Result.failure("air_cargo_tokens", "请选择要空运的补给点")
	var source := AirBases.normalize_base(action.get("supplySource", {"kind": "off-map-air"}))
	if source.is_empty():
		return Result.failure("air_cargo_source", "空运补给来源无效")
	if str(target.get("kind", "")) != "hex":
		return Result.failure("air_cargo_target", "空运目的地须为本方地图机场")

	var key := source_key(side, source)
	var dumps: Dictionary = (state.get("dumps", {}) as Dictionary).duplicate(true)
	var supply: Dictionary = dumps.get(key, {})
	if supply.is_empty() or int(supply.get("tokens", 0)) < tokens \
			or (str(source.get("kind", "")) == "hex" and str(supply.get("location", "")) != "on-map") \
			or (str(source.get("kind", "")) == "off-map-air" and str(supply.get("location", "")) != "off-map"):
		return Result.failure("air_cargo_supply", "补给来源没有足够库存")
	var restricted := SupplyDumps.unloaded_tokens(state, key, supply)
	if tokens > int(supply.get("tokens", 0)) - restricted:
		return Result.failure("air_cargo_supply", "补给来源本阶段可再装货量不足")

	var modes := modes_from_action(action)
	if not modes.is_empty() or not (action.get("flightModes", []) as Array).is_empty():
		if modes.is_empty():
			return Result.failure("air_cargo_mode", "空运运力模式无效")
	var carriers: Array = []
	var selected_modes: Array = []
	var capacity := 0
	for index: int in flights.size():
		var flight: Dictionary = flights[index]
		var id := str(flight.get("id", ""))
		var origin: Dictionary = flight.get("origin", {})
		var profile: Dictionary = profiles[index]
		var loading: bool = AirBases.at_base(origin, source) and float(profile.get("transport", 0)) > 0
		var mode := str(modes.get(id, ""))
		if mode.is_empty():
			mode = "double-capacity" if loading and str(origin.get("kind", "")) == "off-map-air" else "normal"
		var limits := mode_limits(mode)
		if limits.is_empty():
			return Result.failure("air_cargo_mode", "空运运力模式无效")
		var range_value := int(floor(float(profile.get("range", 0)) * float(limits.range)))
		if not AirBases.in_range(origin, target, range_value):
			return Result.failure("air_range", "运输机超出该运力模式的航程")
		if loading:
			carriers.append(id)
			selected_modes.append({"id": id, "mode": mode})
			capacity += int(floor(float(profile.get("transport", 0)) * int(limits.capacity)))
	if capacity <= 0:
		return Result.failure("air_cargo_capacity", "装载机场没有可用运输机")
	if tokens > capacity:
		return Result.failure("air_cargo_capacity", "货载超过运输机总运力")

	supply["tokens"] = int(supply.get("tokens", 0)) - tokens
	dumps[key] = supply
	var airlift := {"tokens": tokens, "source": source, "carriers": carriers,
		"flightModes": selected_modes}
	return Result.success({"airlift": airlift, "dumps": dumps})


## 卸载：按目标机场卸载容量、留场运输机与当前任务已用容量计算。
## decision.stay 为选择留在地面（inactive）的运输机；未给出时默认全部返航。
static func settle(state: Dictionary, side: String, target: Dictionary,
		airlift: Dictionary, data: Dictionary, decision: Dictionary = {}) -> Dictionary:
	if str(target.get("kind", "")) != "hex":
		return Result.failure("air_cargo_target", "空运目的地须为本方地图机场")
	var stay: Array = decision.get("stay", [])
	var stay_set := {}
	for id: Variant in stay:
		stay_set[str(id)] = true
	if stay_set.size() != stay.size():
		return Result.failure("airlift_landing", "留场运输机选择重复")

	var at_destination: Array = []
	var capacities := {}
	var choices: Array = []
	for flight: Dictionary in (airlift.get("flightModes", []) as Array):
		var id := str(flight.get("id", ""))
		var piece := AirBases.piece_of(state, id)
		if piece.is_empty() or not AirBases.at_base(piece.get("location", {}), target):
			continue
		var mode := str(flight.get("mode", ""))
		var limits := mode_limits(mode)
		if limits.is_empty():
			continue
		var capacity := int(floor(float(AirBases.profile_of(data, piece).get("transport", 0)) * int(limits.capacity)))
		if capacity <= 0:
			continue
		at_destination.append(id)
		capacities[id] = capacity
		if piece.get("active") == true and mode != "extended":
			choices.append(id)
	for id: String in stay_set:
		if not choices.has(id):
			return Result.failure("airlift_landing", "只能选择目标机场内可留场的运输机")

	var surviving_capacity := 0
	for id: String in capacities:
		surviving_capacity += int(capacities[id])
	var tokens := int(airlift.get("tokens", 0))
	var capacity := surviving_capacity
	if surviving_capacity < tokens:
		capacity = int(ceil(float(surviving_capacity)))
	var kept_tokens := mini(tokens, capacity)
	var staying_capacity := 0
	for id: String in capacities:
		var piece := AirBases.piece_of(state, id)
		var extended := false
		for entry: Dictionary in (airlift.get("flightModes", []) as Array):
			if str(entry.get("id", "")) == id and str(entry.get("mode", "")) == "extended":
				extended = true
				break
		if piece.get("active") != true or extended or stay_set.has(id):
			staying_capacity += int(capacities[id])
	var survival_bonus := maxi(0, kept_tokens - surviving_capacity)
	var capacity_used := maxi(0, kept_tokens - staying_capacity)
	if staying_capacity > 0:
		capacity_used = maxi(0, capacity_used - survival_bonus)
	var already_used := _used_unload_capacity(state, side, str(target.get("hex", "")))
	var remaining := _unload_capacity(state, side, str(target.get("hex", ""))) - already_used
	if capacity_used > remaining:
		if not stay.is_empty():
			return Result.failure("airlift_landing", "留场选择仍不足以释放目标机场的卸载容量")
		if choices.is_empty():
			return Result.failure("airlift_landing", "目标机场卸载容量不足，且没有可留场运输机")
		return Result.success({"kind": "choose-landing", "candidates": choices,
			"delivered": kept_tokens, "remaining": remaining,
			"cargo": {"unitIds": [], "tokens": kept_tokens}})

	var next: Dictionary = state.duplicate(true)
	var pieces: Array = []
	for piece: Dictionary in (state.get("pieces", []) as Array):
		var id := str(piece.get("id", ""))
		var leave := stay_set.has(id)
		var extended := false
		for entry: Dictionary in (airlift.get("flightModes", []) as Array):
			if str(entry.get("id", "")) == id and str(entry.get("mode", "")) == "extended":
				extended = true
				break
		if AirBases.at_base(piece.get("location", {}), target) and (leave or extended):
			var landed := piece.duplicate(true)
			landed["active"] = false
			pieces.append(landed)
		else:
			pieces.append(piece)
	next["pieces"] = pieces
	if kept_tokens > 0:
		next["dumps"] = SupplyDumps.credit(next, side, str(target.get("hex", "")), kept_tokens)
	var settled: Dictionary = airlift.duplicate(true)
	settled["unloading"] = {"delivered": kept_tokens, "lost": tokens - kept_tokens,
		"capacityUsed": capacity_used}
	return Result.success({"kind": "unloaded", "state": next, "airlift": settled})


static func _unload_capacity(state: Dictionary, side: String, hex: String) -> int:
	for entry: Dictionary in (state.get("airBases", []) as Array):
		if str(entry.get("side", "")) == side and str(entry.get("hex", "")) == hex:
			return Airbase.unload_capacity(int(entry.get("level", 0)))
	return 0


## 当前阶段已经用掉的目标机场卸载容量；历史报告与 TS `scorpionPhaseAirMissions` 同口径。
static func _used_unload_capacity(state: Dictionary, side: String, hex: String) -> int:
	var cursor: Dictionary = state.get("cursor", {})
	var used := 0
	for report: Dictionary in (state.get("airHistory", []) as Array):
		if int(report.get("turn", -1)) != int(cursor.get("turn", -2)) \
				or str(report.get("phasing", "")) != str(cursor.get("phasing", "")) \
				or str(report.get("phase", "")) != str(cursor.get("phase", "")):
			continue
		if str(report.get("kind", "")) != "transport" or str(report.get("side", "")) != side:
			continue
		var target: Dictionary = report.get("target", {})
		if str(target.get("kind", "")) != "hex" or str(target.get("hex", "")) != hex:
			continue
		var airlift: Dictionary = report.get("airlift", {}) if report.get("airlift") is Dictionary else {}
		var unloading: Dictionary = airlift.get("unloading", {}) if airlift.get("unloading") is Dictionary else {}
		used += int(unloading.get("capacityUsed", 0))
	return used
