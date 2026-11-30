extends RefCounted

## OCS v4.3 §4.5a — 地面控制区（ZOC）：战斗面、可攻击、有补给且非混乱／预备／移动面的
## 单位把 ZOC 投射到相邻格；铁路运输、铁路转换、海运与预备模式不受未抵消 ZOC 阻断，
## 卡车侧动作用友军占领格抵消。判定属于通规，作品/剧本只保留调用点。

const NEGATION_EXEMPT := ["railTransport", "railConversion", "shipping", "reserveMode"]
const NON_COMBAT_ACTIONS := ["truckMovement", "truckSupply", "railSupply", "portSupply", "aircraftRefit"]


## OCS v4.3 §4.5a — 只有战斗面的可攻击、有补给单位投射 ZOC；DG、预备与移动面不投射。
static func projects_zoc(unit: Dictionary) -> bool:
	if unit.get("attackCapable") != true or unit.get("outOfSupply") == true:
		return false
	if unit.get("moveMode") == true or str(unit.get("mode", "combat")) != "combat":
		return false
	return unit.get("disorganized") != true and unit.get("reserve") != true


## OCS v4.3 §4.5a — 敌方战斗单位投射出的相邻格集合，按格号排序。
static func enemy_zoc(units: Dictionary, side: String, neighbors: Dictionary) -> Array:
	var reached := {}
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if str(unit.get("side", "")) == side or unit.get("combat") != true or not projects_zoc(unit):
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "":
			continue
		for near: Variant in neighbors.get(hex, []):
			reached[str(near)] = true
	return _sorted(reached)


## OCS v4.3 §4.5a — 友军战斗单位所在格抵消该格的敌方 ZOC。
static func unnegated(zoc: Array, friendly_hexes: Dictionary) -> Array:
	var kept := {}
	for hex: Variant in zoc:
		if not friendly_hexes.has(str(hex)):
			kept[str(hex)] = true
	return _sorted(kept)


## OCS v4.3 §4.5a-B/D — 原始／已抵消 ZOC 对各类追溯动作的阻断结果。
static func zoc_affects(action: String, raw: bool, negated: bool) -> bool:
	if not raw:
		return false
	if NEGATION_EXEMPT.has(action):
		return true
	if NON_COMBAT_ACTIONS.has(action):
		return not negated
	return not negated


static func _sorted(dictionary: Dictionary) -> Array:
	var keys: Array = dictionary.keys()
	keys.sort()
	return keys
