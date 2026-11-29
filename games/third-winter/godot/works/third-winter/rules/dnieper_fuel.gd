extends RefCounted

## 剧本 01 的单枚燃油支付：TTW 6.1 / OCS 12.5c。
## 每枚机械化/轮式/履带单位付 1T，从具象补给堆或地图边缘补给源取油；
## 只在本方移动阶段有效。编队/HQ 批量油和燃油阶段清理仍未迁移。

const Result := preload("res://scripts/core/result.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")

const TYPE_FUEL := "fuel-campaign-unit"
const TOKENS := 1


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
		return Result.failure("fuel_source", "请选择补给来源")
	var next: Dictionary = state.duplicate(true)
	if source_key.begins_with("dump:"):
		var hex := source_key.substr("dump:".length())
		if hex.is_empty() or not DnieperSupply.debit_dump(next, actor, hex, TOKENS):
			return Result.failure("fuel_source", "该补给堆没有足够的 T")
	elif source_key.begins_with("edge:"):
		var hex := source_key.substr("edge:".length())
		var facts := DnieperSupply.facts(data, actor,
			state.get("opening", {}).get("units", {}), state.get("opening", {}).get("hexControl", {}))
		if hex.is_empty() or not (facts.get("sources", []) as Array).has(hex):
			return Result.failure("fuel_source", "该格不是本方边缘补给源")
	else:
		return Result.failure("fuel_source", "未迁移的补给来源")
	next.opening.units[unit_id].fueled = true
	return Result.success(next)


## 侧栏用：当前方所有可付油的具象堆与边缘源；边缘源不显示库存。
static func sources(state: Dictionary, data: Dictionary, side: String) -> Array:
	var rows := []
	var dumps: Dictionary = state.get("supplyDumps", {}).get(side, {})
	for hex: String in dumps:
		var tokens := int(dumps[hex])
		if tokens <= 0:
			continue
		rows.append({"key": "dump:%s" % hex, "kind": "dump", "hex": hex, "tokens": tokens,
			"label": "补给堆 %s（%dT）" % [hex, tokens]})
	var facts := DnieperSupply.facts(data, side,
		state.get("opening", {}).get("units", {}), state.get("opening", {}).get("hexControl", {}))
	for hex: Variant in facts.get("sources", []):
		rows.append({"key": "edge:%s" % str(hex), "kind": "edge", "hex": str(hex), "tokens": -1,
			"label": "边缘补给源 %s" % str(hex)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.key) < str(b.key))
	return rows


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
