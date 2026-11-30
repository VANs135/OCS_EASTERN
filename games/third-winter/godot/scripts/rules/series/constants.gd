extends RefCounted

## OCS v4.3 通规常量登记表（作品/剧本中立）。
## 每个值带条款来源；专规与剧本只能通过 contracts/compiled_ruleset.gd 的 overlay 覆盖，
## 覆盖范围由 overridableAt 声明，空数组表示通规固定值（例如 CRT、堆叠上限）。
## TypeScript 镜像：packages/series/src/constants.ts（同键、同值、同条款）。

const VALUES := {
	"stacking.combatReLimit": {"value": 10, "rule": "OCS v4.3 §4.8a", "overridableAt": []},
	"combat.defenderSupplySmallT": {"value": 1, "rule": "OCS v4.3 §12.4", "overridableAt": []},
	"combat.defenderSupplyLargeT": {"value": 2, "rule": "OCS v4.3 §12.4", "overridableAt": []},
	"fuel.formationSp": {"value": 1, "rule": "OCS v4.3 §12.5c-A", "overridableAt": []},
	"fuel.hqSp": {"value": 1, "rule": "OCS v4.3 §12.5c-B", "overridableAt": []},
	"fuel.singleUnitT": {"value": 1, "rule": "OCS v4.3 §12.5c-C", "overridableAt": []},
	"overrun.costMp": {"value": 3, "rule": "OCS v4.3 §8.1a", "overridableAt": []},
	"combat.antiTank.downgradeFactor": {"value": 1.5, "rule": "OCS v4.3 §9.4e", "overridableAt": []},
	"airbase.maxLevel": {"value": 3, "rule": "OCS v4.3 §15.2–15.4", "overridableAt": []},
	"airbase.buildCostTokens": {"value": 4, "rule": "OCS v4.3 §15.2–15.4", "overridableAt": []},
	"airbase.buildOnStripCostTokens": {"value": 3, "rule": "OCS v4.3 §15.2–15.4", "overridableAt": []},
	"airbase.stripBuildCostTokens": {"value": 1, "rule": "OCS v4.3 §15.2–15.4", "overridableAt": []},
}


static func entry(key: String) -> Dictionary:
	return VALUES.get(key, {})


static func value_of(key: String) -> Variant:
	return VALUES[key].value
