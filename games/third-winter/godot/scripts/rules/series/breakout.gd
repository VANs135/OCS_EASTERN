extends RefCounted

## OCS v4.3 §12.8e — 突围资格（作品/剧本中立）。
## 参照斯摩棱斯克 `canAttemptBreakout`：只判通规前提；是否允许突围由剧本覆盖层决定。

## 无追溯补给、印刷 MA ≥ 1 的战斗单位才能突围；发现断补的第一回合免除路径与 15 格条件，
## 轮式单位在非第一回合还要求路径上没有未被抵消的 EZOC。
static func can_attempt(facts: Dictionary) -> bool:
	if bool(facts.get("hasTraceSupply", false)):
		return false
	if int(facts.get("baseMA", 0)) < 1:
		return false
	var first_turn := bool(facts.get("isFirstTurnOutOfSupply", false))
	if not bool(facts.get("isCombatUnit", false)) and not first_turn:
		return false
	if first_turn:
		return true
	if not bool(facts.get("hasPathToSuppliedUnit", false)):
		return false
	if not bool(facts.get("within15HexesOfSuppliedUnit", false)):
		return false
	if str(facts.get("moveClass", "")) == "wheel" and bool(facts.get("pathHasUnnegatedEZOC", false)):
		return false
	return true
