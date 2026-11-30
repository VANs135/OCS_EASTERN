extends RefCounted

## OCS v4.3 §10.0b / §10.0e 通规用例：正确观察员、无观察员列横移与轰炸限制。
## 入口契约：static func run(ctx: Dictionary) -> void。
## 覆盖：观察员四要素（相邻／友方／战斗单位／未装载登陆艇）、无观察员左移 3 列与
## 战略轰炸机永久惩罚、设施轰炸不需要观察员、每格／每单位每阶段一次、不得拆分或低于
## 印刷值、阶段门槛、同类型限制、移动环节只放行低空扫射。

const SeriesBarrage := preload("res://scripts/rules/series/barrage.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const Barrage := preload("res://works/third-winter/rules/barrage.gd")

const WORK_BARRAGE_PATH := "res://works/third-winter/rules/barrage.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_spotter(expect)
	_test_spotter_shift(expect)
	_test_hex_limit(expect)
	_test_unit_limit(expect)
	_test_phase_and_kind(expect)
	_test_work_delegates(expect)
	_test_work_spotter(expect)


static func _test_registration(expect: Callable) -> void:
	expect.call(str(SeriesRules.clause("barrage.observation").get("source", "")) == "OCS v4.3 §10.0b",
		"规则集登记 10.0b 观察员条款")
	expect.call(str(SeriesRules.clause("barrage.limits").get("source", "")) == "OCS v4.3 §10.0e",
		"规则集登记 10.0e 轰炸限制条款")
	expect.call(SeriesBarrage.NO_SPOTTER_SHIFT_LEFT == 3, "无观察员左移 3 列")
	expect.call(SeriesBarrage.MIN_BARRAGE_VALUE == 1, "至少 1 点轰炸值")


static func _test_spotter(expect: Callable) -> void:
	var adjacent := ["s1.01", "s1.02", "s1.03"]
	var base := {
		"side": "soviet", "friendly_side": "soviet", "hex": "s1.02",
		"adjacent_hexes": adjacent, "is_combat": true,
	}
	expect.call(SeriesBarrage.is_correct_spotter(base), "相邻友方战斗单位是正确观察员")
	expect.call(not SeriesBarrage.is_correct_spotter(_with(base, "hex", "s1.09")),
		"不相邻的单位不是正确观察员")
	expect.call(not SeriesBarrage.is_correct_spotter(_with(base, "side", "axis")),
		"敌方单位不是正确观察员")
	expect.call(not SeriesBarrage.is_correct_spotter(_with(base, "is_combat", false)),
		"非战斗单位不是正确观察员")
	expect.call(not SeriesBarrage.is_correct_spotter(_with(base, "loaded_on_landing_craft", true)),
		"装载于登陆艇的单位不是正确观察员")
	expect.call(not SeriesBarrage.is_correct_spotter(_with(base, "adjacent_hexes", [])),
		"目标格没有相邻格时无观察员")
	expect.call(SeriesBarrage.requires_spotter("combat_units", false), "战斗单位轰炸表需要观察员")
	expect.call(not SeriesBarrage.requires_spotter("facility", false), "设施轰炸表不需要观察员")
	expect.call(SeriesBarrage.requires_spotter("facility", true), "低空扫射即使打设施也需要观察员")


static func _test_spotter_shift(expect: Callable) -> void:
	expect.call(SeriesBarrage.spotter_column_shift({"has_spotter": true}) == 0, "有正确观察员不横移")
	expect.call(SeriesBarrage.spotter_column_shift({"has_spotter": false}) == -3,
		"无正确观察员左移 3 列")
	expect.call(SeriesBarrage.spotter_column_shift({"has_spotter": true, "strategic_bomber": true}) == -3,
		"战略轰炸机无观察员惩罚永久生效")
	expect.call(SeriesBarrage.spotter_column_shift({"has_spotter": false, "strategic_bomber": true}) == -3,
		"战略轰炸机缺观察员同样左移 3 列")


static func _test_hex_limit(expect: Callable) -> void:
	var base := {"kind": "artillery", "phase": "combat", "total_value": 5, "has_spotter": true}
	expect.call(SeriesBarrage.can_barrage(base).get("ok") == true, "战斗阶段火炮齐射被允许")
	var repeat := _with(base, "hex_already_barraged", true)
	var refused := SeriesBarrage.can_barrage(repeat)
	expect.call(refused.get("ok") == false and refused.get("rule") == "10.0e-A",
		"每格每阶段只允许被轰炸一次")
	expect.call(SeriesBarrage.can_barrage(_with(repeat, "hip_shoot", true)).get("ok") == true,
		"低空扫射不受每格一次限制")
	expect.call(SeriesBarrage.can_barrage(
		_with(_with(_with(repeat, "kind", "naval"), "phase", "movement"), "anti_ship", true)).get("ok") == true,
		"反舰轰炸不受每格一次限制")
	var naval_ground := SeriesBarrage.can_barrage(
		_with(_with(repeat, "kind", "naval"), "phase", "movement"))
	expect.call(naval_ground.get("ok") == false and naval_ground.get("rule") == "10.0e-A",
		"海军对地轰炸仍受每格每阶段一次限制")


static func _test_unit_limit(expect: Callable) -> void:
	var base := {"kind": "artillery", "phase": "combat", "total_value": 5, "has_spotter": true}
	var used := SeriesBarrage.can_barrage(_with(base, "unit_already_barraged", true))
	expect.call(used.get("ok") == false and used.get("rule") == "10.0e-B", "每单位每阶段只能轰炸一次")
	var split := SeriesBarrage.can_barrage(_with(base, "split_value", true))
	expect.call(split.get("ok") == false and split.get("rule") == "10.0e-B", "不得把轰炸值拆分到多次轰炸")
	var below := SeriesBarrage.can_barrage(_with(_with(base, "printed_value", 3), "used_value", 2))
	expect.call(below.get("ok") == false and below.get("rule") == "10.0e-B",
		"不得以低于印刷轰炸值的数值轰炸")
	expect.call(SeriesBarrage.can_barrage(_with(_with(base, "printed_value", 3), "used_value", 3)).get("ok") == true,
		"按印刷轰炸值轰炸被允许")


static func _test_phase_and_kind(expect: Callable) -> void:
	expect.call(SeriesBarrage.phase_allows("artillery", "combat"), "火炮可在战斗阶段轰炸")
	expect.call(SeriesBarrage.phase_allows("artillery", "reaction"), "火炮可在反应阶段轰炸")
	expect.call(SeriesBarrage.phase_allows("artillery", "exploitation"), "火炮可在进击阶段轰炸")
	expect.call(not SeriesBarrage.phase_allows("artillery", "movement"), "火炮不得在移动阶段轰炸")
	expect.call(SeriesBarrage.phase_allows("air", "movement"), "空军可在移动阶段轰炸")
	expect.call(not SeriesBarrage.phase_allows("air", "combat"), "空军不得在战斗阶段轰炸")
	expect.call(SeriesBarrage.phase_allows("naval", "reaction"), "海军可在反应阶段轰炸")

	var gun_in_movement := SeriesBarrage.can_barrage(
		{"kind": "artillery", "phase": "movement", "total_value": 5, "has_spotter": true})
	expect.call(gun_in_movement.get("ok") == false and gun_in_movement.get("rule") == "10.0e-D",
		"战斗阶段之外火炮按 10.0e-D 拒绝")
	var air_in_combat := SeriesBarrage.can_barrage(
		{"kind": "air", "phase": "combat", "total_value": 5, "has_spotter": true})
	expect.call(air_in_combat.get("ok") == false and air_in_combat.get("rule") == "10.0e-C",
		"空军在战斗阶段按 10.0e-C 拒绝")

	var mixed := SeriesBarrage.can_barrage(
		{"kind": "artillery", "phase": "combat", "total_value": 5, "kinds": ["artillery", "air"]})
	expect.call(mixed.get("ok") == false and mixed.get("rule") == "10.0e-F", "一次轰炸只能用同一类型")
	expect.call(SeriesBarrage.can_barrage(
		{"kind": "artillery", "phase": "combat", "total_value": 5, "kinds": ["artillery", "artillery"]}).get("ok") == true,
		"同类型单位齐射被允许")
	expect.call(SeriesBarrage.can_barrage(
		{"kind": "artillery", "phase": "combat", "total_value": 0}).get("ok") == false,
		"少于 1 点轰炸值不能用表")

	var movement_guns := SeriesBarrage.can_barrage({"kind": "artillery", "phase": "combat",
		"total_value": 5, "segment": "2.2f.movement", "has_spotter": true})
	expect.call(movement_guns.get("ok") == false and movement_guns.get("rule") == "10.0",
		"移动环节只放行低空扫射的空军")
	expect.call(SeriesBarrage.can_barrage({"kind": "air", "phase": "movement", "total_value": 5,
		"segment": "2.2f.movement", "hip_shoot": true, "has_spotter": true}).get("ok") == true,
		"低空扫射在移动环节结算")

	var hip_without_spotter := SeriesBarrage.can_barrage({"kind": "air", "phase": "movement",
		"total_value": 5, "hip_shoot": true, "has_spotter": false})
	expect.call(hip_without_spotter.get("ok") == false and hip_without_spotter.get("rule") == "10.0b",
		"低空扫射必须有正确观察员")


static func _test_work_delegates(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string(WORK_BARRAGE_PATH)
	expect.call(source.contains("res://scripts/rules/series/barrage.gd"), "作品炮击引用通规轰炸模块")
	expect.call(source.contains("SeriesBarrage.is_correct_spotter"), "作品观察员判定调用通规")
	expect.call(source.contains("SeriesBarrage.can_barrage"), "作品轰炸资格调用通规限制")
	expect.call(source.contains("SeriesBarrage.spotter_column_shift"), "作品列横移调用通规")


static func _test_work_spotter(expect: Callable) -> void:
	var data := {"view": {"mapGraph": {"neighbors": {"s1.05": ["s1.01", "s1.02"]}}}}
	var state := {"units": {"a": {"side": "soviet", "combat": true, "hex": "s1.02"}}}
	expect.call(Barrage.has_spotter(state, "soviet", "s1.05", data), "作品层接受邻格友方战斗单位为观察员")
	state.units.a.side = "axis"
	expect.call(not Barrage.has_spotter(state, "soviet", "s1.05", data), "作品层拒绝敌方观察员")
	state.units.a.side = "soviet"
	state.units.a.combat = false
	expect.call(not Barrage.has_spotter(state, "soviet", "s1.05", data), "作品层拒绝非战斗观察员")
	state.units.a.combat = true
	state.units.a.hex = "s1.09"
	expect.call(not Barrage.has_spotter(state, "soviet", "s1.05", data), "作品层拒绝不相邻观察员")
	state.units.a.hex = "s1.02"
	state.units.a.loadedOnLandingCraft = true
	expect.call(not Barrage.has_spotter(state, "soviet", "s1.05", data), "作品层拒绝装载登陆艇的观察员")


static func _with(source: Dictionary, key: String, value: Variant) -> Dictionary:
	var copy := source.duplicate(true)
	copy[key] = value
	return copy
