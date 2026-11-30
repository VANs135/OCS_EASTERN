extends RefCounted

## OCS v4.3 §19.0f 海运（抽象运输；海军单位不使用）：容量、两港条件与货载当量。
## 容量记账只计算下一状态；落盘由 match／作品层完成。
## TypeScript 对照：packages/series/src/naval/sealift.ts。

const RailTransport := preload("res://scripts/rules/series/rail_transport.gd")
const Verdict := preload("res://scripts/rules/series/naval_verdict.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")


static func empty_sealift_ledger() -> Dictionary:
	return {"loadUsedT": 0.0, "unloadUsedT": 0.0, "singleUnitExceptionUsed": false}


## 19.0f：海运货载按 4.7 的运输当量计费。
static func sealift_cost(cargo: Array) -> float:
	var total := 0.0
	for item: Dictionary in cargo:
		total += RailTransport.transport_equivalent(item)
	return total


## 19.0f：海运只在移动阶段；两港必须都可用；不得涉及敌方 ZOC、终点不得有敌战斗单位；
## 货载不得超过装货港或卸货港容量。
static func can_sealift(input: Dictionary) -> Dictionary:
	if str(input.get("phase", "")) != "movement":
		return Verdict.reject("19.0f", "海运只在移动阶段")
	if input.get("enemyCombatAtEndpoint") == true:
		return Verdict.reject("19.0f", "卸货港不能有敌方战斗单位")
	if input.get("loadingPortUsable") != true or input.get("unloadingPortUsable") != true:
		return Verdict.reject("19.0f", "装货港与卸货港都必须可用")
	var raw: bool = input.get("rawEnemyZoc") == true
	var negated: bool = input.get("zocNegated") == true
	if Zoc.zoc_affects("shipping", raw, negated):
		return Verdict.reject("19.0f", "海运路线不得涉及敌方 ZOC")
	var cargo: Array = input.get("cargo", [])
	var cost := sealift_cost(cargo)
	if cost > float(input.get("loadingPortCapacityT", 0)):
		return Verdict.reject("19.0f", "货载超过装货港容量")
	if cost > float(input.get("unloadingPortCapacityT", 0)):
		return Verdict.reject("19.0f", "货载超过卸货港容量")
	return Verdict.accept("19.0f")


## 19.0f：装货与卸货分别记账，单战斗单位例外一次性。
static func sealift_ledger_after(ledger: Dictionary, usage: Dictionary) -> Dictionary:
	var next: Dictionary = ledger.duplicate(true)
	var direction := str(usage.get("direction", "load"))
	var key := "loadUsedT" if direction == "load" else "unloadUsedT"
	next[key] = float(next.get(key, 0)) + float(usage.get("cost", 0))
	next["singleUnitExceptionUsed"] = ledger.get("singleUnitExceptionUsed") == true \
		or usage.get("singleUnitException") == true
	return next


static func sealift_used_after(used: float, cost: float) -> float:
	return used + cost
