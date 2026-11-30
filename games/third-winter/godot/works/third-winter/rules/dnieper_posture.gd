extends RefCounted

## TTW 3.3d-B：Regrouping Posture 的守势收益与守势炮击规格。
##
## 原文（TTW Exclusive Rules 3.3d-B）：
## 位于方面军边界内、且能从「位于 Front HQ Command Radius 内、已 Assigned 的
## Army HQ」取得 trace supply 的单位，享有 +1 防御领队 AR、免付守方战斗补给、
## 不得发起炮击；若轴心攻击这些单位，则在战斗序列第 2 步（OCS 9.2）后对每个
## 攻击堆免费打一次 12-16 列、无修正的炮击，不需火炮在射程内、不需补给，
## 适用于 overrun 与普通战斗。
##
## 数据缺口（Q07）：01 数据包没有方面军边界几何与 Assigned Army HQ 关系。
## 因此本模块只落规格与资格谓词；要接入 `dnieper_combat.gd` 的战斗序列，
## 必须先由地图/剧本数据补出 `frontBoundaries` 与 `assignedArmyHqs`。

const DEFENSIVE_BARRAGE := {
	"table": "barrage",
	"column": "12-16",
	"shifts": 0,
	"supplyCost": 0,
	"requiresArtillery": false,
	"timing": "after-combat-sequence-step-2",
	"appliesTo": ["combat", "overrun"],
	"per": "attacking-stack",
}

const DEFENDING_AR_BONUS := 1
const ATTACKING_AR_PENALTY := 2
const ATTACK_SUPPLY_LIMIT_PER_TURN := 2


## 资格谓词：边界内、从 Assigned Army HQ 可 trace、该 Army HQ 在 Front HQ
## Command Radius 内、且该方面军处于 Regrouping Posture，四项缺一不可。
static func benefit_eligible(facts: Dictionary) -> bool:
	return bool(facts.get("withinFrontBoundary", false)) \
		and bool(facts.get("traceFromAssignedArmyHq", false)) \
		and bool(facts.get("armyHqInCommandRadius", false)) \
		and str(facts.get("posture", "")) == "regrouping"


## 轴心攻击符合资格的单位时，对每个攻击堆各安排一次守势炮击（同一格去重）。
static func defensive_barrages(attacking_stacks: Array, defender_eligible: bool) -> Array:
	if not defender_eligible:
		return []
	var targets := []
	for stack: Variant in attacking_stacks:
		var hex := str(stack)
		if hex != "" and not targets.has(hex):
			targets.append(hex)
	return targets


## 数据是否已具备判定资格所需的事实；01 当前为 false，作为缺口哨兵。
static func posture_data_available(data: Dictionary) -> bool:
	var scenario: Variant = data.get("view", {}).get("scenario", {})
	if not scenario is Dictionary:
		return false
	var view: Dictionary = scenario
	return view.has("frontBoundaries") and view.has("assignedArmyHqs")
