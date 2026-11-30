extends RefCounted

## OCS v4.3 §13.9 通规合并/整编：判定在 `scripts/rules/series/consolidation.gd`，
## 作品层只保留错误码、落点与状态写入。

const SeriesConsolidation := preload("res://scripts/rules/series/consolidation.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_unit_rejection(expect)
	_test_group_key(expect)
	_test_multi_step_plan(expect)
	_test_formation_exchange(expect)
	_test_aircraft(expect)
	_test_registration(expect)


static func _test_unit_rejection(expect: Callable) -> void:
	expect.call(SeriesConsolidation.unit_rejection(_unit()) == "", "满步多步单位可合并")
	expect.call(SeriesConsolidation.unit_rejection(_unit({"printed_steps": 1})) == "not-a-multi-step-unit",
		"单步单位不能合并")
	expect.call(SeriesConsolidation.unit_rejection(_unit({"steps": 0})) == "invalid-current-steps",
		"零步当前步数拒绝")
	expect.call(SeriesConsolidation.unit_rejection(_unit({"steps": 4})) == "invalid-current-steps",
		"超过印刷步数拒绝")
	expect.call(SeriesConsolidation.unit_rejection(_unit({"combat_face_key": ""})) == "missing-printed-face",
		"缺印刷战斗面拒绝")
	expect.call(SeriesConsolidation.unit_rejection(_unit({"move_face_key": "  "})) == "missing-printed-face",
		"缺印刷移动面拒绝")
	expect.call(SeriesConsolidation.unit_rejection(_unit({"disorganized": true})) == "unit-is-disorganized",
		"DG 单位不能合并")
	expect.call(SeriesConsolidation.unit_rejection(_unit({"internal_stocks": true})) == "internal-stocks-low-or-exhausted",
		"储备低下的单位不能合并")


static func _test_group_key(expect: Callable) -> void:
	var first := _unit({"location_key": "D59.29"})
	var second := _unit({"location_key": "D59.29", "steps": 1})
	var third := _unit({"location_key": "D59.30"})
	expect.call(SeriesConsolidation.group_key(first) == SeriesConsolidation.group_key(second),
		"同格同印刷面同步数组键一致")
	expect.call(SeriesConsolidation.group_key(first) != SeriesConsolidation.group_key(third),
		"不同格组键不同")
	var other_face := _unit({"location_key": "D59.29", "combat_face_key": "other"})
	expect.call(SeriesConsolidation.group_key(first) != SeriesConsolidation.group_key(other_face),
		"不同印刷面组键不同")


static func _test_multi_step_plan(expect: Callable) -> void:
	var keep := _unit({"id": "keep", "steps": 2})
	var remove := _unit({"id": "remove", "steps": 1})
	var plan: Dictionary = SeriesConsolidation.multi_step_plan(keep, remove)
	expect.call(plan.ok, "同格同面多步单位可合并")
	if plan.ok:
		expect.call(int(plan.plan.steps_after) == 3 and int(plan.plan.overflow_lost) == 0,
			"两步加一步得到三步且无溢出")
	var same: Dictionary = SeriesConsolidation.multi_step_plan(keep, keep)
	expect.call(not same.ok and str(same.reason) == "same-unit", "不能用自己合并")
	var far := remove.duplicate(true)
	far.location_key = "D59.30"
	var location: Dictionary = SeriesConsolidation.multi_step_plan(keep, far)
	expect.call(not location.ok and str(location.reason) == "different-location", "不同格拒绝合并")
	var face := remove.duplicate(true)
	face.combat_face_key = "other"
	var mismatch: Dictionary = SeriesConsolidation.multi_step_plan(keep, face)
	expect.call(not mismatch.ok and str(mismatch.reason) == "different-printed-faces", "印刷面不同拒绝合并")
	var full_keep := _unit({"id": "keep", "steps": 3})
	var full_remove := _unit({"id": "remove", "steps": 2})
	var overflow: Dictionary = SeriesConsolidation.multi_step_plan(full_keep, full_remove)
	expect.call(overflow.ok and int(overflow.plan.steps_after) == 3 and int(overflow.plan.overflow_lost) == 2,
		"多于印刷步数的部分计为溢出损失")


static func _test_formation_exchange(expect: Callable) -> void:
	var field := _exchange({"id": "field", "formation_id": "PG", "role": "ground"})
	var replacement := _exchange({"id": "replacement", "formation_id": "Pz", "role": "ground"})
	expect.call(SeriesConsolidation.formation_exchange_rejection(field, replacement) == "",
		"不同编成、同印刷面的地面单位可换得")
	expect.call(SeriesConsolidation.formation_exchange_rejection(field, field) == "same-unit",
		"同算子不能换得")
	var same_formation := replacement.duplicate(true)
	same_formation.formation_id = "PG"
	expect.call(SeriesConsolidation.formation_exchange_rejection(field, same_formation) == "same-formation",
		"同编成不能互换")
	var no_formation := replacement.duplicate(true)
	no_formation.formation_id = ""
	expect.call(SeriesConsolidation.formation_exchange_rejection(field, no_formation) == "replacement-is-not-a-formation-member",
		"死堆替代品须为编成成员")
	var different := replacement.duplicate(true)
	different.move_face_key = "other"
	expect.call(SeriesConsolidation.formation_exchange_rejection(field, different) == "different-printed-faces",
		"印刷面不同不能换得")
	var transport := _exchange({"id": "truck", "formation_id": null, "role": "regular-transport",
		"cargo_tokens": 2})
	var organic := _exchange({"id": "organic", "formation_id": "Pz", "role": "organic-transport",
		"cargo_capacity_tokens": 2})
	expect.call(SeriesConsolidation.formation_exchange_rejection(transport, organic) == "",
		"无编成的运输队可换成载量足够的建制运输")
	var attached := transport.duplicate(true)
	attached.formation_id = "PG"
	expect.call(SeriesConsolidation.formation_exchange_rejection(attached, organic) == "incompatible-transport-role",
		"有编成的运输队不能换成建制运输")
	var overloaded := organic.duplicate(true)
	overloaded.cargo_capacity_tokens = 1
	expect.call(SeriesConsolidation.formation_exchange_rejection(transport, overloaded) == "unverified-or-excess-transport-cargo",
		"超出载量的货载不能换得")


static func _test_aircraft(expect: Callable) -> void:
	var keep := _aircraft({"id": "keep"})
	var remove := _aircraft({"id": "remove"})
	var plan: Dictionary = SeriesConsolidation.aircraft_plan(keep, remove)
	expect.call(plan.ok and int(plan.plan.steps_after) == 2, "两架同型缩编飞机合并为满编")
	expect.call(SeriesConsolidation.aircraft_rejection(_aircraft({"printed_steps": 1, "steps_lost": 0})) == "aircraft-is-not-reduced",
		"未缩编飞机不能合并")
	var inactive := remove.duplicate(true)
	inactive.active = false
	var status: Dictionary = SeriesConsolidation.aircraft_plan(keep, inactive)
	expect.call(not status.ok and str(status.reason) == "different-aircraft-status", "状态不同不能合并")
	var far := remove.duplicate(true)
	far.location_key = "D59.30"
	var location: Dictionary = SeriesConsolidation.aircraft_plan(keep, far)
	expect.call(not location.ok and str(location.reason) == "different-location", "不同机场不能合并")
	var other := remove.duplicate(true)
	other.type_and_values_key = "other"
	var type: Dictionary = SeriesConsolidation.aircraft_plan(keep, other)
	expect.call(not type.ok and str(type.reason) == "different-aircraft-type-or-values", "不同型号不能合并")


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("ground.consolidation")
	expect.call(str(clause.get("source", "")).begins_with("OCS v4.3 §13.9"), "§13.9 已登记通规条款")
	expect.call(not SeriesRules.RULES.has("ground.consolidation"), "未进入 TS 对外面的模块不登记为 RULES")


static func _unit(overrides := {}) -> Dictionary:
	var unit := {
		"id": "unit",
		"combat_face_key": "face",
		"move_face_key": "face",
		"disorganized": false,
		"internal_stocks": false,
		"location_key": "D59.29",
		"steps": 2,
		"printed_steps": 3,
	}
	unit.merge(overrides, true)
	return unit


static func _exchange(overrides := {}) -> Dictionary:
	var unit := _unit()
	unit.merge({"formation_id": "PG", "role": "ground"}, true)
	unit.merge(overrides, true)
	return unit


static func _aircraft(overrides := {}) -> Dictionary:
	var unit := {
		"id": "aircraft",
		"location_key": "D59.29",
		"type_and_values_key": "Bf109",
		"active": true,
		"printed_steps": 2,
		"steps_lost": 1,
	}
	unit.merge(overrides, true)
	return unit
