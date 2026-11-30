extends RefCounted

## 第三冬作品层剧本判定（S01/S08/S09）。
## 这里只放剧本差异；能通用的算术与资格调用 scripts/rules/series，作品层薄委托。

const SeriesArtillery := preload("res://scripts/rules/series/artillery.gd")

const S09 := "09-kirovograd-armor-defense"


## TTW S09 p.62 — 轴心国炮兵开火费用减半（向下取整），但至少 1T。
static func kirovograd_artillery_cost(base_cost: int, side: String) -> int:
	if side != "axis":
		return base_cost
	return SeriesArtillery.supply_cost(base_cost, 0.5, 1)


## TTW S09 p.62 — 剧本覆盖层。比例、下限等契约常量由剧本提供，通用折算在 series。
static func overlay(scenario_id: String) -> Dictionary:
	match scenario_id:
		S09:
			return {
				"layer": "scenario",
				"id": S09,
				"rulePrefix": "TTW S09",
				"codePrefix": "s09:",
				"constants": {
					"ttw.s09.artilleryCostDivisor": {"value": 2, "rule": "TTW S09 p.62"},
					"ttw.s09.artilleryCostMinimumT": {"value": 1, "rule": "TTW S09 p.62"},
				},
			}
	return {}
