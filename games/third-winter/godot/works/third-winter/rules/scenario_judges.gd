extends RefCounted

## 第三冬作品层剧本判定（S01/S08/S09）。
## 这里只放剧本差异；能通用的算术与资格调用 scripts/rules/series，作品层薄委托。

const Result := preload("res://scripts/core/result.gd")
const SeriesArtillery := preload("res://scripts/rules/series/artillery.gd")
const SeriesBreakout := preload("res://scripts/rules/series/breakout.gd")

const S01 := "01-dnepr-battles"
const S08 := "08-korsun-pocket"
const S09 := "09-kirovograd-armor-defense"
const KIROVOGRAD_HEX := "D16.28"

## TTW 01 p.3 — 1943-09-26 开局各方面军姿态与已处回合数（3.3e 起点）。
const DNEPR_OPENING_POSTURES := {
	1: {"posture": "offensive", "turnsInPosture": 3},
	2: {"posture": "offensive", "turnsInPosture": 3},
	3: {"posture": "regrouping", "turnsInPosture": 3},
	4: {"posture": "regrouping", "turnsInPosture": 2},
}

## TTW S08 p.54 — 本剧本不允许 Breakout。
const SCORPION_BREAKOUT_ALLOWED := false

## TTW S08 p.54 — 可选秘密竞价上限 4 VP。
const BID_MAX_VP := 4
const SIDES := ["axis", "soviet"]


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


## TTW S08 p.54 — 本剧本不允许 Breakout；剧本允许时才走通规 12.8e 资格。
static func scorpion_breakout_refusal(facts: Dictionary = {}) -> Variant:
	if not SCORPION_BREAKOUT_ALLOWED:
		return {"code": "s08:breakout-forbidden",
			"message": "本剧本不允许 Breakout（TTW S08 p.54、OCS 12.8e）"}
	if not SeriesBreakout.can_attempt(facts):
		return {"code": "s08:breakout-ineligible",
			"message": "不满足 OCS 12.8e 突围前提"}
	return null


## TTW S08 p.54 — 单位不得进入敌方图缘补给源格（可轰炸）。只挡进入，不挡轰炸。
static func scorpion_supply_source_entry_refusal(hex: String, enemy_source_hexes: Array) -> Variant:
	var target := hex.to_lower()
	for source: Variant in enemy_source_hexes:
		if str(source).to_lower() == target:
			return {"code": "s08:enemy-supply-source-entry",
				"message": "单位不得进入敌方图缘补给源格（可轰炸）（TTW S08 p.54）"}
	return null


## TTW S08 p.54 — 可选秘密竞价：双方秘密出 0–4 VP，胜方选边，初设 VP 标记向所选边的
## 对手调整两价之差；同价随机选边且不调整。出价与选边由调用方提供。
static func scorpion_resolve_bid(axis_bid: Variant, soviet_bid: Variant, random_side: String,
		winner_choice: String = "") -> Dictionary:
	for bid: Variant in [axis_bid, soviet_bid]:
		if typeof(bid) != TYPE_INT or int(bid) < 0 or int(bid) > BID_MAX_VP:
			return Result.failure("s08:bid-range",
				"竞价须为 0–%d 的整数 VP（TTW S08 p.54）" % BID_MAX_VP)
	if int(axis_bid) == int(soviet_bid):
		if not SIDES.has(random_side):
			return Result.failure("s08:bid-side", "同价须给出 axis 或 soviet 作为随机选边")
		return Result.success({"side": random_side, "winner": "", "favoredSide": "", "vpAdjustment": 0})
	var winner := "axis" if int(axis_bid) > int(soviet_bid) else "soviet"
	var side := winner_choice if winner_choice != "" else winner
	if not SIDES.has(side):
		return Result.failure("s08:bid-side", "胜方选边须为 axis 或 soviet")
	return Result.success({"side": side, "winner": winner,
		"favoredSide": "soviet" if side == "axis" else "axis",
		"vpAdjustment": absi(int(axis_bid) - int(soviet_bid))})


## TTW 01 p.3 — 开局方面军姿态必须停在印刷回合数，供 3.3e 换姿态下限起算。
static func dnepr_opening_posture_refusal(fronts: Array) -> Variant:
	var seen := {}
	for entry: Variant in fronts:
		if not entry is Dictionary:
			return {"code": "s01:posture", "message": "方面军姿态数据必须是对象（TTW 01 p.3）"}
		var front := int(entry.get("front", 0))
		if not DNEPR_OPENING_POSTURES.has(front) or seen.has(front):
			return {"code": "s01:posture",
				"message": "方面军 %d 未登记或重复（TTW 01 p.3）" % front}
		seen[front] = true
		var expected: Dictionary = DNEPR_OPENING_POSTURES[front]
		if str(entry.get("posture", "")) != str(expected.posture) \
				or int(entry.get("turnsInPosture", 0)) != int(expected.turnsInPosture):
			return {"code": "s01:posture",
				"message": "第 %d 方面军开局应为%s姿态第 %d 回合（TTW 01 p.3、3.3e）"
					% [front, "进攻" if expected.posture == "offensive" else "守势",
						int(expected.turnsInPosture)]}
	if seen.size() != DNEPR_OPENING_POSTURES.size():
		return {"code": "s01:posture", "message": "开局须登记全部四个方面军（TTW 01 p.3）"}
	return null


## TTW 01 p.3 — 所有 Volga-Class 桥在开局完好；非 Volga 桥不在本条约束内。
static func dnepr_volga_bridge_refusal(bridge: Dictionary) -> Variant:
	if bool(bridge.get("volgaClass", false)) and bool(bridge.get("destroyedAtStart", false)):
		return {"code": "s01:volga-bridge",
			"message": "所有 Volga-Class 桥在开局必须完好（TTW 01 p.3）"}
	return null


## TTW 01 p.3 — Poltava 在开局已宣布要塞（2.4a）。
static func dnepr_poltava_fortress_refusal(city: String, declared: bool) -> Variant:
	if city == "Poltava" and not declared:
		return {"code": "s01:poltava-fortress",
			"message": "Poltava 开局必须已宣布要塞（TTW 01 p.3、2.4a）"}
	return null


## TTW S09 p.62 — 剧本覆盖层。比例、下限与城市格等契约常量由剧本提供，通用折算在 series。
static func overlay(scenario_id: String) -> Dictionary:
	match scenario_id:
		S01:
			return {
				"layer": "scenario",
				"id": S01,
				"rulePrefix": "TTW 01",
				"codePrefix": "s01:",
				"constants": {
					"ttw.s01.openingPostures": {"add": DNEPR_OPENING_POSTURES, "rule": "TTW 01 p.3"},
					"ttw.s01.volgaBridgesIntact": {"add": true, "rule": "TTW 01 p.3"},
					"ttw.s01.poltavaFortressDeclared": {"add": true, "rule": "TTW 01 p.3"},
				},
				"judges": {
					"openingPosture": {
						"rule": "TTW 01 p.3",
						"veto": func(facts): return dnepr_opening_posture_refusal(facts.fronts),
					},
					"volgaBridgeIntact": {
						"rule": "TTW 01 p.3",
						"veto": func(facts): return dnepr_volga_bridge_refusal(facts),
					},
					"poltavaFortress": {
						"rule": "TTW 01 p.3",
						"veto": func(facts): return dnepr_poltava_fortress_refusal(
							str(facts.city), bool(facts.declared)),
					},
				},
			}
		S08:
			return {
				"layer": "scenario",
				"id": S08,
				"rulePrefix": "TTW S08",
				"codePrefix": "s08:",
				"constants": {
					"ttw.s08.breakoutAllowed": {"add": SCORPION_BREAKOUT_ALLOWED,
						"rule": "TTW S08 p.54"},
					"ttw.s08.bidMaxVp": {"add": BID_MAX_VP, "rule": "TTW S08 p.54"},
				},
				"judges": {
					"breakout": {
						"rule": "TTW S08 p.54",
						"veto": func(facts): return scorpion_breakout_refusal(facts),
					},
					"supplySourceEntry": {
						"rule": "TTW S08 p.54",
						"veto": func(facts): return scorpion_supply_source_entry_refusal(
							facts.hex, facts.enemySourceHexes),
					},
				},
			}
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
