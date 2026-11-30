extends RefCounted

## OCS v4.3 §15.2–§15.4、§13.8d — 机场修建、升级、降级与简易跑道施工的通规判定。
## 工兵、库存、目标格与计数器的状态写入留在作品/剧本层；上限与费用取契约常量。
## 事实键与 packages/series/src/airfield-work.ts 同义。

const Constants := preload("res://scripts/rules/series/constants.gd")

const MAX_LEVEL_KEY := "airbase.maxLevel"
const BUILD_COST_KEY := "airbase.buildCostTokens"
const BUILD_ON_STRIP_COST_KEY := "airbase.buildOnStripCostTokens"
const STRIP_BUILD_COST_KEY := "airbase.stripBuildCostTokens"

const OPERATIONS := ["build", "reduce", "build-strip"]


## §15.2–15.4、§13.8d — 返回拒绝码；空字符串表示可以施工。
static func work_refusal(facts: Dictionary) -> String:
	var operation := str(facts.get("operation", ""))
	if not OPERATIONS.has(operation):
		return "airfield-operation-invalid"
	if not bool(facts.get("on_map", false)):
		return "airfield-hex-off-map"
	if bool(facts.get("enemy_in_hex", false)):
		return "airfield-enemy-in-hex"
	var current: Variant = facts.get("current", null)
	if not (current is Dictionary):
		current = null
	var side := str(facts.get("side", ""))
	if current != null and str((current as Dictionary).get("side", "")) != side:
		return "airfield-enemy-owned"
	if bool(facts.get("changed_this_turn", false)):
		return "airfield-once-per-turn"
	var engineer := bool(facts.get("engineer_within2", false))
	if operation == "build":
		if not engineer:
			return "airfield-engineer-required"
		if current != null and int((current as Dictionary).get("level", 0)) >= int(Constants.value_of(MAX_LEVEL_KEY)):
			return "airfield-max-level"
		return ""
	if operation == "reduce":
		if current == null or int((current as Dictionary).get("level", 0)) <= 1:
			return "airfield-level-illegal"
		if not engineer and int(facts.get("local_re", 0)) < 1:
			return "airfield-workers-required"
		return ""
	if side != "axis":
		return "airfield-strip-axis-only"
	if not engineer:
		return "airfield-engineer-required"
	if current != null:
		return "airfield-strip-needs-empty-hex"
	if not bool(facts.get("strip_in_pool", false)):
		return "airfield-strip-pool-empty"
	return ""


## §15.2 — 本次施工应付的运输点数：新建 4T／在跑道上升级 3T／修跑道 1T／降级免费。
static func token_cost(operation: String, current: Variant = null) -> int:
	if operation == "build":
		var over_strip := current is Dictionary and bool((current as Dictionary).get("strip", false))
		return int(Constants.value_of(BUILD_ON_STRIP_COST_KEY)) if over_strip \
			else int(Constants.value_of(BUILD_COST_KEY))
	if operation == "build-strip":
		return int(Constants.value_of(STRIP_BUILD_COST_KEY))
	return 0


## §15.2 — 施工后的机场等级；新建不超过三级，降级不低于一级，简易跑道记零级。
static func next_level(operation: String, current_level: int) -> int:
	if operation == "build":
		return mini(int(Constants.value_of(MAX_LEVEL_KEY)), current_level + 1)
	if operation == "reduce":
		return maxi(1, current_level - 1)
	return 0
