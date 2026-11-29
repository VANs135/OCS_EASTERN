extends RefCounted

## 剧本 01 的单枚燃油支付：TTW 6.1 / OCS 12.5c-C。
## 每枚机械化/轮式/履带单位付 1T，只从本方**具象补给站**取油；地图边缘补给源是
## 抽象 trace 源，不是可支付的补给堆（12.3a/12.5c）。直拖按 12.3a/12.3c：
## 补给站须在单位 5 MP 直拖范围内，或与单位相邻。
## 只在本方移动阶段有效。编队/HQ 批量油和燃油阶段清理仍未迁移。

const Result := preload("res://scripts/core/result.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")

const TYPE_FUEL := "fuel-campaign-unit"
const TOKENS := 1
const DRAW_MOBILITY := "truck"


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if str(action.get("type", "")) != TYPE_FUEL:
		return Result.failure("campaign_action_unavailable", "这项燃油操作尚未迁移")
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != actor:
		return Result.failure("fuel_window", "只能在本方移动阶段加油")
	var unit_id := str(action.get("unitId", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor:
		return Result.failure("fuel_unit", "请选择本方的地面算子")
	if unit.get("combat") != true or str(unit.get("kind", "")) not in ["land", "hq"]:
		return Result.failure("fuel_unit", "只有地面战斗算子需要燃油")
	if str(unit.get("mobility", "leg")) == "leg":
		return Result.failure("fuel_not_needed", "步行单位不需要燃油")
	if unit.get("fueled") == true or _has_bulk(state, unit_id):
		return Result.failure("fuel_not_needed", "这枚算子已经加过油")
	var source_key := str(action.get("sourceKey", ""))
	if source_key.is_empty():
		return Result.failure("fuel_source", "请选择补给站")
	if not source_key.begins_with("dump:"):
		return Result.failure("fuel_source", "燃油只能从具象补给站取，不能用抽象补给源")
	var source_hex := source_key.substr("dump:".length())
	if not _drawable(state, data, actor, source_hex, str(unit.get("hex", ""))):
		return Result.failure("fuel_source", "该补给站不在 5 MP 直拖或相邻范围内")
	var next: Dictionary = state.duplicate(true)
	if not DnieperSupply.debit_dump(next, actor, source_hex, TOKENS):
		return Result.failure("fuel_source", "该补给站没有足够的 T")
	next.opening.units[unit_id].fueled = true
	return Result.success(next)


## 侧栏用：当前方所有可付油的具象补给站；给了 unit_id 时只留该单位 12.3a/12.3c
## 拖得到的站。抽象边缘源不属于可支付来源，不在此列。
static func sources(state: Dictionary, data: Dictionary, side: String, unit_id := "") -> Array:
	var rows := []
	var unit_hex := ""
	if not unit_id.is_empty():
		var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
		if unit.is_empty() or str(unit.get("side", "")) != side:
			return rows
		unit_hex = str(unit.get("hex", ""))
		if unit_hex.is_empty():
			return rows
	var dumps: Dictionary = state.get("supplyDumps", {}).get(side, {})
	var net: RefCounted = null
	if not unit_hex.is_empty():
		net = DnieperSupply.network_for(state, data, side)
	for hex: String in dumps:
		var tokens := int(dumps[hex])
		if tokens <= 0:
			continue
		if net != null and not net.can_draw(hex, unit_hex, DRAW_MOBILITY):
			continue
		rows.append({"key": "dump:%s" % hex, "kind": "dump", "hex": hex, "tokens": tokens,
			"label": "补给站 %s（%dT）" % [hex, tokens]})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.key) < str(b.key))
	return rows


static func _drawable(state: Dictionary, data: Dictionary, side: String, dump_hex: String,
		unit_hex: String) -> bool:
	if dump_hex.is_empty() or unit_hex.is_empty():
		return false
	var dumps: Dictionary = state.get("supplyDumps", {}).get(side, {})
	if int(dumps.get(dump_hex, 0)) <= 0:
		return false
	var net := DnieperSupply.network_for(state, data, side)
	return net.can_draw(dump_hex, unit_hex, DRAW_MOBILITY)


static func _has_bulk(state: Dictionary, unit_id: String) -> bool:
	for marker: Variant in state.get("formationFuel", []):
		if (marker as Dictionary).get("recipients", []).has(unit_id):
			return true
	for marker: Variant in state.get("headquartersFuel", []):
		if str((marker as Dictionary).get("id", "")) == unit_id:
			return true
		if ((marker as Dictionary).get("recipients", []) as Array).has(unit_id):
			return true
	return false
