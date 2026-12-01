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


## 取某单位的四项资格事实。优先读结构化 postureFacts[hex]；否则只从边界归属
## 与方面军姿态推导，“从编属 Army HQ 可 trace”“Army HQ 在指挥半径内”缺省为
## false（未降级猜测，保持 D0）。
static func unit_facts(state: Dictionary, data: Dictionary, unit: Dictionary) -> Dictionary:
	var hex := str(unit.get("hex", ""))
	var scenario_value: Variant = data.get("view", {}).get("scenario", {})
	var scenario: Dictionary = scenario_value if scenario_value is Dictionary else {}
	var explicit_value: Variant = scenario.get("postureFacts", {})
	var explicit: Dictionary = explicit_value if explicit_value is Dictionary else {}
	if explicit.has(hex) and explicit[hex] is Dictionary:
		var given: Dictionary = (explicit[hex] as Dictionary).duplicate(true)
		given["hex"] = hex
		return given
	var turn := int(state.get("turn", 1))
	var front_id := _front_of_hex(scenario, hex, turn)
	return {
		"hex": hex,
		"withinFrontBoundary": front_id != "",
		"traceFromAssignedArmyHq": false,
		"armyHqInCommandRadius": false,
		"posture": _posture(scenario, front_id),
	}


## 守方任一单位满足四项条件即触发（原文 “units which meet these conditions”）。
static func defender_eligible(state: Dictionary, data: Dictionary, defenders: Array) -> bool:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for raw: Variant in defenders:
		var unit: Dictionary = units.get(str(raw), {})
		if not unit.is_empty() and benefit_eligible(unit_facts(state, data, unit)):
			return true
	return false


## 战斗序列第 2 步（OCS 9.2）后的守势炮击计划：每个攻击堆各一次 12-16 栏、
## 无修正、0 补给、不需炮兵在射程内。数据不足时返回空数组，盘面不变。
static func plan_defensive_barrages(state: Dictionary, data: Dictionary, attacker_side: String,
		attackers: Array, defenders: Array) -> Array:
	if attacker_side != "axis" or not defender_eligible(state, data, defenders):
		return []
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var plan := []
	var seen := {}
	for raw: Variant in attackers:
		var hex := str(units.get(str(raw), {}).get("hex", ""))
		if hex == "" or seen.has(hex):
			continue
		seen[hex] = true
		var barrage := DEFENSIVE_BARRAGE.duplicate(true)
		barrage["target"] = hex
		barrage["resolved"] = false
		plan.append(barrage)
	return plan


static func _front_of_hex(scenario: Dictionary, hex: String, turn: int) -> String:
	for raw: Variant in (scenario.get("frontBoundaries", []) as Array):
		if not raw is Dictionary:
			continue
		var boundary: Dictionary = raw
		var from_turn := int(boundary.get("effectiveFromTurn", 0))
		var until_turn := int(boundary.get("fixedUntilTurn", from_turn))
		if turn < from_turn or turn > until_turn:
			continue
		var ownership_value: Variant = boundary.get("hexOwnership", {})
		if ownership_value is Dictionary and (ownership_value as Dictionary).has(hex):
			return str((ownership_value as Dictionary)[hex])
	return ""


static func _posture(scenario: Dictionary, front_id: String) -> String:
	if front_id == "":
		return ""
	for raw: Variant in (scenario.get("fronts", []) as Array):
		if raw is Dictionary and str((raw as Dictionary).get("frontId", "")) == front_id:
			return str((raw as Dictionary).get("posture", ""))
	return ""
