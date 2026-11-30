extends RefCounted

## 第三冬作品层剧本判定（S01/S08/S09）。
## 这里只放剧本差异；能通用的算术与资格调用 scripts/rules/series，作品层薄委托。

const SeriesArtillery := preload("res://scripts/rules/series/artillery.gd")

const S09 := "09-kirovograd-armor-defense"
const KIROVOGRAD_HEX := "D16.28"


## TTW S09 p.62 — 轴心国炮兵开火费用减半（向下取整），但至少 1T。
static func kirovograd_artillery_cost(base_cost: int, side: String) -> int:
	if side != "axis":
		return base_cost
	return SeriesArtillery.supply_cost(base_cost, 0.5, 1)


## TTW S09 p.62 — 不能将要塞单位部署到基洛沃格勒。
static func kirovograd_fortress_deployment_refusal(definition: Dictionary, hex: String) -> Variant:
	if hex != KIROVOGRAD_HEX:
		return null
	var abilities: Variant = definition.get("abilities", [])
	if abilities is Array and abilities.has("fortress_defense"):
		return {"code": "s09:fortress-unit-in-kirovograd",
			"message": "要塞单位不得部署到基洛沃格勒（TTW S09 p.62）"}
	return null


## TTW S09 p.62 — 剧本覆盖层。比例、下限与城市格等契约常量由剧本提供，通用折算在 series。
static func overlay(scenario_id: String) -> Dictionary:
	match scenario_id:
		S09:
			return {
				"layer": "scenario",
				"id": S09,
				"rulePrefix": "TTW S09",
				"codePrefix": "s09:",
				"constants": {
					"ttw.s09.artilleryCostDivisor": {"add": 2, "rule": "TTW S09 p.62"},
					"ttw.s09.artilleryCostMinimumT": {"add": 1, "rule": "TTW S09 p.62"},
					"ttw.s09.kirovogradHex": {"add": KIROVOGRAD_HEX, "rule": "TTW S09 p.62"},
				},
				"judges": {
					"fortressDeployment": {
						"rule": "TTW S09 p.62",
						"veto": func(facts): return kirovograd_fortress_deployment_refusal(
							facts.definition, facts.hex),
					},
				},
			}
	return {}
