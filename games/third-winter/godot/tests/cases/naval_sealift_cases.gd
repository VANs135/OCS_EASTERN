extends RefCounted

## OCS v4.3 §19.0f 海运。
## TypeScript 对照：packages/series/tests/naval-sealift.test.mjs（4 条，逐条对应）。

const Sealift := preload("res://scripts/rules/series/naval/sealift.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_can_sealift(expect)
	_test_no_move(expect)
	_test_cost_and_capacity(expect)
	_test_accounting(expect)


## 19.0f：Sea Cap > 0、移动阶段、移动模式、友方港口且无敌方 ZOC。
static func _test_can_sealift(expect: Callable) -> void:
	var base := _base()
	expect.call(Sealift.can_sealift(base).ok, "合规海运")
	expect.call(not Sealift.can_sealift(_with(base, "seaCap", 0)).ok, "Sea Cap 为 0 不启动")
	expect.call(not Sealift.can_sealift(_with(base, "phase", "reaction")).ok, "非移动阶段拒绝")
	expect.call(not Sealift.can_sealift(_with(base, "mode", "combat")).ok, "非移动模式拒绝")
	expect.call(not Sealift.can_sealift(_with(base, "origin", _port({"friendly": false}))).ok,
		"出发港非友方拒绝")
	expect.call(not Sealift.can_sealift(_with(base, "destination", _port({"friendly": false}))).ok,
		"到达港非友方拒绝")
	expect.call(not Sealift.can_sealift(_with(base, "origin", _port({"enemyZoc": true}))).ok,
		"出发港敌 ZOC 拒绝")
	expect.call(not Sealift.can_sealift(_with(base, "destination", _port({"enemyZoc": true}))).ok,
		"到达港敌 ZOC 拒绝")


## 19.0f-C：单位海运前后都不能移动。
static func _test_no_move(expect: Callable) -> void:
	expect.call(not Sealift.can_sealift(_with(_base(), "movedBefore", true)).ok, "海运前移动过拒绝")
	expect.call(not Sealift.can_sealift(_with(_base(), "movedAfter", true)).ok, "海运后还要移动拒绝")


## 19.0f-D/E：每点海运容量运 1SP 当量，受两港容量与剩余 Sea Cap 限制。
static func _test_cost_and_capacity(expect: Callable) -> void:
	expect.call(Sealift.sealift_cost([{"kind": "sp", "amount": 2}]) == 2, "2SP 当量 2")
	expect.call(Sealift.sealift_cost([{"kind": "unit", "re": 3, "mobility": "leg",
		"moveMa": 4}]) == 1.5, "步行 4MA 单位当量 1.5")
	expect.call(Sealift.sealift_cost([{"kind": "transportPoint", "size": 1}]) == 1, "运输点当量 1")
	var base := _base()
	expect.call(Sealift.can_sealift(_with(base, "cargo", [{"kind": "sp", "amount": 2}])).ok,
		"2SP 未超容量")
	expect.call(not Sealift.can_sealift(_with(base, "cargo", [{"kind": "sp", "amount": 3}])).ok,
		"3SP 超过 Sea Cap")
	expect.call(not Sealift.can_sealift({"phase": "movement", "seaCap": 3, "seaCapUsed": 2,
		"mode": "move", "origin": _port(), "destination": _port(),
		"cargo": [{"kind": "sp", "amount": 2}]}).ok, "超过本阶段剩余 Sea Cap")
	expect.call(not Sealift.can_sealift(_with(_with(base, "origin", _port({"capacityT": 1})),
		"cargo", [{"kind": "sp", "amount": 2}])).ok, "超过出发港容量")
	expect.call(not Sealift.can_sealift(_with(_with(base, "destination", _port({"capacityT": 1})),
		"cargo", [{"kind": "sp", "amount": 2}])).ok, "超过到达港容量")


## 19.0f：海运容量记账。
static func _test_accounting(expect: Callable) -> void:
	expect.call(Sealift.sealift_used_after(0, 2) == 2, "使用 2 点")
	expect.call(Sealift.sealift_used_after(1, 0.5) == 1.5, "累计 1.5 点")


static func _base() -> Dictionary:
	return {"phase": "movement", "seaCap": 2, "mode": "move",
		"origin": _port(), "destination": _port(),
		"cargo": [{"kind": "sp", "amount": 1}]}


static func _port(patch := {}) -> Dictionary:
	var port := {"friendly": true, "capacityT": 8, "enemyZoc": false}
	port.merge(patch, true)
	return port


static func _with(source: Dictionary, key: String, value: Variant) -> Dictionary:
	var copy := source.duplicate(true)
	copy[key] = value
	return copy
