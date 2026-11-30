extends RefCounted

## OCS v4.3 §12.9a–c — 专门补给等级。
## 结构照搬斯摩棱斯克 `trace-supply.ts` 的 `requiresTraceSupply`（＝单位是否战斗单位）、
## `UnitSupplyAssessment.status` 四档分类，以及 `workbench-air.ts` 的整备补给来源合并。
## 非战斗单位（SP、运输点数、环形工事、空军基地、港口）永远不需要追溯或燃料补给；
## 指挥部在单位库里记 `combat=true`，因此与战斗单位同口径；飞机不按地面单位追溯，
## 整备只用图上补给（直拖或 HQ 投送）。具体支付与状态写入留在作品层。

const STATUS_NOT_REQUIRED := "notRequired"
const STATUS_IN_SUPPLY := "inSupply"
const STATUS_CAN_EAT_OFF_MAP := "canEatOffTheMap"
const STATUS_OUT_OF_SUPPLY := "outOfSupply"


## 12.9a/b：非战斗单位不参加追溯补给；指挥部按战斗单位处理。
static func requires_trace_supply(unit: Dictionary) -> bool:
	if _is_aircraft(unit):
		return false
	return unit.get("combat") == true


## 12.9a：非战斗单位也不需要燃料补给；判据与追溯补给相同。
static func requires_fuel(unit: Dictionary) -> bool:
	return requires_trace_supply(unit)


## 12.6c–d / 12.9a：补给状态四档分类，与 Smolensk `UnitSupplyAssessment.status` 同字面。
## `canEatOffTheMap` 表示无抽象追溯、但可由图上补给直接供养。
static func supply_status(unit: Dictionary, has_trace: bool, can_eat_off_the_map := false) -> String:
	if not requires_trace_supply(unit):
		return STATUS_NOT_REQUIRED
	if has_trace:
		return STATUS_IN_SUPPLY
	if can_eat_off_the_map:
		return STATUS_CAN_EAT_OFF_MAP
	return STATUS_OUT_OF_SUPPLY


## 12.9c：空军基地整备飞机只能使用图上补给——12.3a 直拖可达 ∪ 12.3b HQ 投送可达。
## 两路来源合并去重，保持各自原有顺序。
static func refit_supply_sources(direct_sources: Array, hq_sources: Array) -> Array:
	var merged: Array = []
	for source: Variant in direct_sources:
		if not merged.has(source):
			merged.append(source)
	for source: Variant in hq_sources:
		if not merged.has(source):
			merged.append(source)
	return merged


static func _is_aircraft(unit: Dictionary) -> bool:
	if str(unit.get("kind", "")) == "aircraft":
		return true
	if str(unit.get("noncombatKind", "")) == "aircraft":
		return true
	return unit.get("aircraft") == true
