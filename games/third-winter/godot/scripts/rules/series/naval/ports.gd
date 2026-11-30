extends RefCounted

## OCS v4.3 §19.0a–e 港口容量、伤害、修理与补给源；§18.4f 的 LST 港口属性。
## 命中累计、容量记账与夺取等状态写入只计算下一状态；落盘由 match／作品层完成。
## TypeScript 对照：packages/series/src/naval/ports.ts。

const Constants := preload("res://scripts/rules/series/constants.gd")
const Verdict := preload("res://scripts/rules/series/naval_verdict.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")

## 19.0b：命中 0–4 对应的降容比例（OCR 文本，需以 Charts 原件核对，留白 port-ratio-ocr）。
const PORT_CAPACITY_RATIO := [1.0, 0.8, 0.6, 0.4, 0.2]
const SP_T := 4.0


static func port_max_hits() -> int:
	return int(Constants.value_of("port.maxHits"))


static func empty_port_ledger() -> Dictionary:
	return {"loadUsedT": 0.0, "unloadUsedT": 0.0, "singleUnitExceptionUsed": false}


## 19.0a：容量 = 印值 SP × 4T × 降容比例；LST 港口固定 1SP。
## 损坏轨道可由数据层以 damageTrack 覆盖比例表。
static func port_capacity_t(port: Dictionary, ratios: Array = PORT_CAPACITY_RATIO) -> float:
	if port.get("lstPort") == true:
		return float(Constants.value_of("naval.lstPort.capacitySp")) * SP_T
	var hits: int = clampi(int(port.get("hits", 0)), 0, port_max_hits())
	if port.has("damageTrack"):
		var track: Array = port.get("damageTrack", [])
		return float(track[hits]) if hits < track.size() else 0.0
	var ratio := 0.0
	if hits < ratios.size():
		ratio = float(ratios[hits])
	elif not ratios.is_empty():
		ratio = float(ratios[ratios.size() - 1])
	return roundf(float(port.get("printedCapacitySp", 0)) * SP_T * ratio)


static func port_capacity_sp(port: Dictionary, ratios: Array = PORT_CAPACITY_RATIO) -> float:
	return port_capacity_t(port, ratios) / SP_T


## 19.0a/4.5a：未抵消的敌方 ZOC 进入港口即关闭该港。
static func port_shutdown(input: Dictionary) -> bool:
	return input.get("enemyZoc") == true


## 19.0a：海运（shipping）即使 ZOC 被抵消也归零；港口补给（portSupply）在抵消后恢复。
static func port_capacity_for_action(input: Dictionary) -> float:
	var port: Dictionary = input.get("port", {})
	var action := str(input.get("action", "sealift"))
	var policy := "shipping" if action == "sealift" else "portSupply"
	var raw: bool = input.get("enemyZoc") == true
	var negated: bool = input.get("zocNegatedByFriendly") == true
	if Zoc.zoc_affects(policy, raw, negated):
		return 0.0
	return port_capacity_t(port, input.get("ratios", PORT_CAPACITY_RATIO))


## 19.0a：装货与卸货共用容量；容量用满时仍允许一个单独战斗单位使用港口兜底。
static func can_use_port_capacity(input: Dictionary) -> Dictionary:
	var port: Dictionary = input.get("port", {})
	var capacity_t := port_capacity_for_action({
		"port": port,
		"enemyZoc": input.get("enemyZoc", false),
		"action": str(input.get("action", "sealift")),
		"ratios": input.get("ratios", PORT_CAPACITY_RATIO),
	})
	if capacity_t <= 0.0:
		var stopped := Verdict.reject("19.0a", "港口停运或容量为零")
		stopped["capacityT"] = capacity_t
		return stopped
	var ledger: Dictionary = input.get("ledger", empty_port_ledger())
	if ledger.get("singleUnitExceptionUsed") == true:
		var reused := Verdict.reject("19.0a", "本阶段已使用单件超容例外")
		reused["capacityT"] = capacity_t
		return reused
	var used := float(ledger.get("loadUsedT", 0)) + float(ledger.get("unloadUsedT", 0))
	var remaining := capacity_t - used
	var cargo_t := float(input.get("cargoT", 0))
	if cargo_t <= remaining:
		var ok := Verdict.accept("19.0a")
		ok["capacityT"] = capacity_t
		ok["singleUnitException"] = false
		return ok
	if is_zero_approx(used) and input.get("cargoIsSingleCombatUnit") == true:
		var exception := Verdict.accept("19.0a")
		exception["capacityT"] = capacity_t
		exception["singleUnitException"] = true
		return exception
	var full := Verdict.reject("19.0a", "超过港口本阶段剩余容量")
	full["capacityT"] = capacity_t
	return full


## 19.0a：装货与卸货分别记账；单战斗单位例外一次性。
static func port_ledger_after_usage(ledger: Dictionary, usage: Dictionary) -> Dictionary:
	var next: Dictionary = ledger.duplicate(true)
	var direction := str(usage.get("direction", "load"))
	var key := "loadUsedT" if direction == "load" else "unloadUsedT"
	next[key] = float(next.get(key, 0)) + float(usage.get("cargoT", 0))
	next["singleUnitExceptionUsed"] = ledger.get("singleUnitExceptionUsed") == true \
		or usage.get("singleUnitException") == true
	return next


## 19.0b：命中上限 4；超过夹取。
static func port_after_hits(port: Dictionary, hits: int) -> Dictionary:
	var next: Dictionary = port.duplicate(true)
	next["hits"] = clampi(int(port.get("hits", 0)) + hits, 0, port_max_hits())
	return next


## 19.0c：移动阶段由未移动的 1RE+ 战斗单位或工兵降容；每港口每回合一次。
static func can_reduce_port(input: Dictionary) -> Dictionary:
	if str(input.get("phase", "")) != "movement":
		return Verdict.reject("19.0c", "降容只在移动阶段")
	if input.get("reducedThisTurn") == true:
		return Verdict.reject("19.0c", "该港口本回合已降容")
	var unit: Dictionary = input.get("unit", {})
	if unit.get("moved") == true:
		return Verdict.reject("19.0c", "移动过的单位不能降容")
	if unit.get("engineer") != true:
		if float(unit.get("re", 0)) < 1.0:
			return Verdict.reject("19.0c", "需要 1RE 以上的战斗单位或工兵")
		if str(unit.get("mode", "")) != "combat":
			return Verdict.reject("19.0c", "只有战斗模式的单位可以降容")
	return Verdict.accept("19.0c")


## 19.0d：移动阶段由工兵花费 1SP 修理，每港口每回合一次。
static func can_repair_port(input: Dictionary) -> Dictionary:
	if str(input.get("phase", "")) != "movement":
		return Verdict.reject("19.0d", "修理只在移动阶段")
	if input.get("engineer") != true:
		return Verdict.reject("19.0d", "只有工兵可以修理港口")
	if input.get("repairedThisTurn") == true:
		return Verdict.reject("19.0d", "该港口本回合已修理")
	if int(input.get("spAvailable", 0)) < 1:
		return Verdict.reject("19.0d", "需要 1SP")
	return Verdict.accept("19.0d")


## 19.0d：修理后命中减 1，默认消耗 1SP。
static func port_after_repair(port: Dictionary, input: Dictionary = {}) -> Dictionary:
	var next: Dictionary = port.duplicate(true)
	next["hits"] = maxi(0, int(next.get("hits", 0)) - 1)
	return {"port": next, "spSpent": int(input.get("spCost", 1))}


## 19.0e / 9.14h：夺取只改变控制方；命中／容量是否重置原文未说明，保留原值并登记留白。
static func port_after_capture(port: Dictionary, control: String) -> Dictionary:
	var next: Dictionary = port.duplicate(true)
	next["control"] = control
	return {"port": next, "blank": "port-capture-reset"}


## 18.4f：LST 港口不可被轰炸。
static func port_is_bombardable(port: Dictionary) -> bool:
	return port.get("lstPort") != true


## 18.4f-E：LST 港口在敌军单位进入时被摧毁。
static func lst_port_destroyed_on_enemy_entry(port: Dictionary) -> bool:
	return port.get("lstPort") == true


## 19.0e：健康（≥1SP=4T）且未被关闭的港口能作为补给源。
static func port_supply_source_hexes(ports: Array, facts: Dictionary = {}) -> Array:
	var ratios: Array = facts.get("ratios", PORT_CAPACITY_RATIO)
	var zoc_fn: Callable = facts.get("enemyZocAt", Callable())
	var negated_fn: Callable = facts.get("negatedAt", Callable())
	var result := []
	var minimum := float(Constants.value_of("port.supplyMinT"))
	for value: Variant in ports:
		var port: Dictionary = value
		if port.get("isSupplySource") != true:
			continue
		var raw := false
		var negated := false
		if zoc_fn.is_valid():
			raw = zoc_fn.call(port)
		if negated_fn.is_valid():
			negated = negated_fn.call(port)
		if Zoc.zoc_affects("portSupply", raw, negated):
			continue
		if port_capacity_t(port, ratios) < minimum:
			continue
		result.append(str(port.get("hex", "")))
	return result
