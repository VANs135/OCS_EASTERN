extends RefCounted

## OCS v4.3 §18.6 滩头突击（BA）：攻击条件、补给来源、地形倍率、结果与防御方改选 ALT。
## TypeScript 对照：packages/series/src/naval/beach-assault.ts。

const Constants := preload("res://scripts/rules/series/constants.gd")
const Verdict := preload("res://scripts/rules/series/naval_verdict.gd")


## OCS 18.6a-A：滩头突击在友方战斗阶段结算；攻击单位必须处于战斗模式、
## 堆叠在同一格、总计不超过 3RE（登陆艇不计入攻击单位 RE）。
static func can_beach_assault(input: Dictionary) -> Dictionary:
	if str(input.get("phase", "")) != "combat":
		return Verdict.reject("18.6a", "滩头突击只在战斗阶段结算")
	var attackers: Array = input.get("attackers", [])
	if attackers.is_empty():
		return Verdict.reject("18.6a", "没有攻击单位")
	var first: Dictionary = attackers[0]
	var hex := str(first.get("hex", ""))
	var total_re := 0.0
	for value: Variant in attackers:
		var unit: Dictionary = value
		if str(unit.get("hex", "")) != hex:
			return Verdict.reject("18.6a-A", "攻击单位必须堆叠在同一格")
		if str(unit.get("mode", "")) != "combat":
			return Verdict.reject("18.6a-A", "攻击单位必须处于战斗模式")
		total_re += float(unit.get("re", 0))
	if total_re > float(Constants.value_of("naval.beachAssault.reLimit")):
		return Verdict.reject("18.6a-A", "攻击单位总计不能超过 3RE")
	return Verdict.accept("18.6a-A")


## OCS 18.6a-B：战斗补给只能从同格或相邻格装载 SP 的登陆艇上拖取。
static func beach_assault_supply_allowed(input: Dictionary) -> Dictionary:
	var sp_available := int(input.get("craftInHexSp", 0)) + int(input.get("craftAdjacentSp", 0))
	if sp_available <= 0:
		return Verdict.reject("18.6a-B", "同格或相邻格登陆艇上没有可用的 SP")
	return {"ok": true, "spAvailable": sp_available}


## OCS 18.6a-F：攻击时存在虚拟格边地形使所有单位 ×1/2；
## 防御方可以选择该虚拟地形，或 9.4b 的格内地形。
static func beach_assault_terrain(input: Dictionary) -> Dictionary:
	if str(input.get("defenderChoice", "")) == "inHex" and input.has("inHexTerrainFactor"):
		return {"factor": float(input.get("inHexTerrainFactor")), "source": "inHex"}
	return {"factor": float(Constants.value_of("naval.beachAssault.virtualFactor")),
		"source": "virtual"}


## OCS 18.6a-C：所有攻击者的选项结果都必须被视为军力损失。
static func beach_assault_attacker_option() -> String:
	return "stepLoss"


## OCS 18.6a-E/G：未将防御者赶出该格 → 摧毁所有攻击单位及其登陆艇；
## 成功 → 可保留进击标记，但不能与已经登陆的攻击单位一同战斗。
static func beach_assault_outcome(input: Dictionary) -> Dictionary:
	var cleared: bool = input.get("defendersCleared") == true
	return {
		"destroyAttackers": not cleared,
		"destroyLandingCraft": not cleared,
		"attackersMayKeepExploit": cleared,
		"mayCombineWithLandedUnits": false,
	}


## OCS 18.6b：防御方须在掷骰、展示战斗单位、支付补给之前决定改按 ALT 结算，且不可撤销。
static func can_defender_choose_alt(input: Dictionary) -> Dictionary:
	if str(input.get("phase", "")) != "combat":
		return Verdict.reject("18.6b", "改选 ALT 只发生在滩头突击结算前")
	if input.get("beforeDice") != true:
		return Verdict.reject("18.6b", "掷骰后不能再改选 ALT")
	if input.get("beforeUnitDisplay") != true:
		return Verdict.reject("18.6b", "展示战斗单位后不能再改选 ALT")
	if input.get("beforeSupplyPayment") != true:
		return Verdict.reject("18.6b", "支付补给后不能再改选 ALT")
	return Verdict.accept("18.6b")


## OCS 18.6b：防御方改选 ALT 后，防御者无论结果如何都被摧毁；攻击方推进，无登陆后移动，不耗补给。
static func defender_alt_outcome() -> Dictionary:
	return {"defendersDestroyed": true, "noPostLandingMovement": true,
		"noSupplyCost": true, "attackersAdvance": true}


## OCS 18.6a-H：若防御者已被轰炸全灭，则改为按 ALT 结算，但没有登陆后移动。
static func all_defenders_bombed_alt() -> Dictionary:
	return {"resolveAsAlt": true, "noPostLandingMovement": true}
