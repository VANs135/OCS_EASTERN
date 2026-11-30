extends RefCounted

## OCS v4.3 §19.0f 海运（抽象运输；海军单位不使用）：容量、两港条件与货载当量。
## TypeScript 对照：packages/series/src/naval/sealift.ts。

const RailTransport := preload("res://scripts/rules/series/rail_transport.gd")
const Verdict := preload("res://scripts/rules/series/naval_verdict.gd")


## 19.0f-E：海运货载按 4.7 的运输当量计费（每点容量运 1SP 当量）。
static func sealift_cost(cargo: Array) -> float:
	var total := 0.0
	for item: Dictionary in cargo:
		total += RailTransport.transport_equivalent(item)
	return total


## 19.0f：剧本给出 Sea Cap > 0；只在移动阶段；海运单位处于移动模式；
## 出发／到达港均为友方港口、无敌方 ZOC 且容量足够；单位海运前后均不能移动。
static func can_sealift(input: Dictionary) -> Dictionary:
	var cargo: Array = input.get("cargo", [])
	var cost := sealift_cost(cargo)
	var verdict := _sealift_verdict(input, cost)
	verdict["cost"] = cost
	return verdict


static func _sealift_verdict(input: Dictionary, cost: float) -> Dictionary:
	if float(input.get("seaCap", 0)) <= 0.0:
		return Verdict.reject("19.0f", "本剧本海运容量为 0，海运不启动")
	if str(input.get("phase", "")) != "movement":
		return Verdict.reject("19.0f-B", "海运容量只能在移动阶段使用")
	if str(input.get("mode", "")) != "move":
		return Verdict.reject("19.0f-A", "海运单位必须处于移动模式")
	if input.get("movedBefore") == true or input.get("movedAfter") == true:
		return Verdict.reject("19.0f-C", "单位海运前后均不能移动")
	var origin: Dictionary = input.get("origin", {})
	var destination: Dictionary = input.get("destination", {})
	if origin.get("friendly") != true or destination.get("friendly") != true:
		return Verdict.reject("19.0f", "出发港与到达港都必须是友方港口")
	if origin.get("enemyZoc") == true or destination.get("enemyZoc") == true:
		return Verdict.reject("19.0f-F", "港口格敌方 ZOC 禁止使用海运容量")
	var remaining := float(input.get("seaCap", 0)) - float(input.get("seaCapUsed", 0))
	if cost > remaining:
		return Verdict.reject("19.0f-E", "超过本阶段剩余海运容量")
	if cost > float(origin.get("capacityT", 0)) or cost > float(destination.get("capacityT", 0)):
		return Verdict.reject("19.0a", "超过出发港或到达港容量")
	return Verdict.accept("19.0f")


## 19.0f-B：海运容量按方每阶段记账。
static func sealift_used_after(used: float, cost: float) -> float:
	return used + cost
