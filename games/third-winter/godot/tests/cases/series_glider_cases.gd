extends RefCounted

## OCS v4.3 §14.10e/f — 滑翔机。滑翔机是通用的点数货币，可按 SP 一样合并与拆分；
## 牵引限制、组合运力、损失降容、不可重复使用与基地被夺取时的处置都在通规模块判定。
## 斯摩棱斯克没有滑翔机实现，本模块按原文新写。

const Glider := preload("res://scripts/rules/series/glider.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_points(expect)
	_test_tow(expect)
	_test_capacity(expect)
	_test_loss(expect)
	_test_disposition(expect)
	_test_eligibility(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("air.glider")
	expect.call(not clause.is_empty(), "规则集登记滑翔机条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §14.10", "滑翔机条款覆盖 14.10")


static func _test_points(expect: Callable) -> void:
	expect.call(Glider.points_for_equipment(1) == 2, "14.10e-A 一点装备补员修建两个滑翔机点数")
	expect.call(Glider.points_for_equipment(2) == 4, "14.10e-A 两点装备补员修建四个点数")
	expect.call(Glider.equipment_for_points(1) == 1, "14.10e-A 修建一个点数也须支付一点装备补员")
	expect.call(Glider.equipment_for_points(2) == 1, "14.10e-A 两个点数共付一点")
	expect.call(Glider.equipment_for_points(3) == 2, "14.10e-A 三个点数向上取整付两点")
	var split: Dictionary = Glider.split(3, 1)
	expect.call(int(split.get("kept", -1)) == 2 and int(split.get("taken", -1)) == 1,
		"14.10e 滑翔机点数可以像 SP 一样拆分")
	expect.call(Glider.merge([1, 2, 1]) == 4, "14.10e 滑翔机点数可以像 SP 一样合并")


static func _test_tow(expect: Callable) -> void:
	expect.call(Glider.tow_limit(false) == 1, "14.10e-C 满军力运输机默认牵引一个滑翔机点数")
	expect.call(Glider.tow_limit(true) == 2, "14.10e-C 使用双倍容量时可牵引两个点数")
	expect.call(Glider.can_tow({"fullStrength": true, "doubleCapacity": false, "gliderPoints": 1}),
		"14.10e-C 满军力运输机可牵引一个点数")
	expect.call(not Glider.can_tow({"fullStrength": true, "doubleCapacity": false, "gliderPoints": 2}),
		"14.10e-C 未用双倍容量不能牵引两个点数")
	expect.call(not Glider.can_tow({"fullStrength": false, "doubleCapacity": true, "gliderPoints": 1}),
		"14.10e-C 非满军力运输机不能牵引滑翔机")
	expect.call(Glider.can_tow({"fullStrength": true, "doubleCapacity": true, "gliderPoints": 2}),
		"14.10e-C 满军力且双倍容量可牵引两个点数")


static func _test_capacity(expect: Callable) -> void:
	expect.call(Glider.cargo_t_per_point() == 2, "14.10e-C 每个滑翔机点数装载 2T")
	expect.call(Glider.glider_capacity_t(1) == 2, "14.10e-C 一个点数的滑翔机装载 2T")
	expect.call(Glider.glider_capacity_t(2) == 4, "14.10e-C 两个点数的滑翔机装载 4T")
	expect.call(Glider.parachute_capacity_t(3, false) == 3, "14.10e-C 剩余印刷容量可用于伞降")
	expect.call(Glider.parachute_capacity_t(3, true) == 6, "14.10e-C 双倍容量时印刷容量翻倍用于伞降")
	expect.call(Glider.counts_against_unload_limit() == false, "14.10e-D 滑翔机货物不计入卸载限额")
	expect.call(Glider.airdrop_method() == "glider", "14.10e-E 滑翔机按滑翔机列结算空投成功表")


static func _test_loss(expect: Callable) -> void:
	var loss: Dictionary = Glider.after_tow_loss(2)
	expect.call(int(loss.get("capacityT", 0)) == 1, "14.10e-F 牵引机受损后组合运力降到 1T")
	expect.call(str(loss.get("cargoLossRule", "")) == "14.4g.G", "14.10e-F 货物按 14.4g.G 处理")
	expect.call(Glider.requires_aa_check() == false, "14.10e-F 不对滑翔机做防空检查")
	expect.call(Glider.participates_in_air_combat() == false, "14.10e-G 滑翔机不参加空战")


static func _test_disposition(expect: Callable) -> void:
	expect.call(Glider.is_reusable() == false, "14.10e-A 滑翔机不能重复使用")
	expect.call(Glider.disposition_after_use() == "dead-pile", "14.10e-A 使用后放入死亡堆")
	expect.call(Glider.destroyed_on_base_capture() == true, "14.10e-B 空军基地被夺取后滑翔机被摧毁")
	expect.call(Glider.moves_only_on_air_missions() == true, "14.10e-B 滑翔机只在空运或空投任务中移动")


static func _test_eligibility(expect: Callable) -> void:
	expect.call(Glider.can_parachute({"kind": "sp"}), "14.10a 补给可以伞降")
	expect.call(Glider.can_parachute({"kind": "unit", "para": true}), "14.10a 空降标识单位可以伞降")
	expect.call(not Glider.can_parachute({"kind": "unit", "para": false}), "14.10a 无空降标识单位不能伞降")
	expect.call(Glider.can_glider_land({"airTransportableCombat": true}),
		"14.10a 任何可空运战斗单位都可经滑翔机降落")
	expect.call(not Glider.can_glider_land({"airTransportableCombat": false}),
		"14.10a 不可空运的单位不能经滑翔机降落")
