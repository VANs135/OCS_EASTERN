extends RefCounted

## OCS v4.3 §12.9a–c — 专门补给等级。
## 非战斗单位（SP、运输点数、环形工事、空军基地、港口）永远不需要追溯或燃料补给；
## 指挥部与战斗单位一样需要补给；空军基地整备飞机需要图上补给（直拖或 HQ 投送），飞机本身除此之外不需要补给。
## 单位类别字段沿用 modes.gd 的 noncombatKind 口径；具体支付与状态写入留在作品层。

const NONCOMBAT_KINDS := ["sp", "transport_point", "supply_extender", "hedgehog", "port", "air_base"]


## 12.9a：非战斗单位不参加追溯补给。12.9b：指挥部按战斗单位处理。
static func requires_trace(unit: Dictionary) -> bool:
	if _is_aircraft(unit):
		return false
	if unit.get("combat") == true:
		return true
	return unit.get("headquarters") != null


## 12.9a：非战斗单位也不需要燃料补给；其余需要追溯补给的陆地单位同理。
static func requires_fuel(unit: Dictionary) -> bool:
	return requires_trace(unit)


## 12.9c：空军基地整备飞机只能使用图上补给——直拖或 HQ 投送，抽象追溯不算。
static func refit_supply_methods() -> Array:
	return ["direct", "hq"]


static func refit_supply_allowed(method: String) -> bool:
	return refit_supply_methods().has(method)


static func _is_aircraft(unit: Dictionary) -> bool:
	if str(unit.get("kind", "")) == "aircraft":
		return true
	if str(unit.get("noncombatKind", "")) == "aircraft":
		return true
	return unit.get("aircraft") == true
