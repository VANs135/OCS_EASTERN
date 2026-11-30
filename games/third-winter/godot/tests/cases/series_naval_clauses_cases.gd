extends RefCounted

## OCS v4.3 §18.2c / §18.4d — 航母飞机与登陆艇点数化处理。
## 18.2c：舰载机从航母格出动与投射巡逻区，同一环节内航母可在飞机任务前后移动，
## 飞机随航母移动不算任务，航母沉没时飞机进死亡堆。
## 18.4d：登陆艇像 SP/运输点数一样可拆分合并，ALT/轰炸损失以减点登陆艇替换（LST 见 18.3d）。

const Carriers := preload("res://scripts/rules/series/naval/carriers.gd")
const LandingCraft := preload("res://scripts/rules/series/naval/landing_craft.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_carrier_aircraft(expect)
	_test_landing_points(expect)


static func _test_registration(expect: Callable) -> void:
	expect.call(str(SeriesRules.clause("naval.carrier").get("source", "")) == "OCS v4.3 §18.2c",
		"规则集登记 18.2c 航母飞机条款")
	expect.call(str(SeriesRules.clause("naval.landing").get("source", "")) == "OCS v4.3 §18.4d",
		"规则集登记 18.4d 登陆艇点数条款")


static func _test_carrier_aircraft(expect: Callable) -> void:
	expect.call(Carriers.mission_origin("s10.10") == "s10.10", "18.2c 舰载机从航母所在格开始任务")
	expect.call(Carriers.patrol_origin("s10.10") == "s10.10", "18.2c 巡逻区从航母所在格投射")
	expect.call(Carriers.may_move_before_or_after_aircraft() == true,
		"18.2c 同一环节内航母可在飞机任务前后移动")
	expect.call(Carriers.aircraft_follow_carrier() == true, "18.2c 航母移动时飞机随之移动")
	expect.call(Carriers.follow_move_is_mission() == false, "18.2c 随航母移动不视为任务")
	expect.call(Carriers.sunk_carrier_aircraft_disposition() == "dead-pile",
		"18.2c 航母沉没时舰载机随之进入死亡堆")
	expect.call(Carriers.carrier_aircraft_use_normal_rules() == true,
		"18.2c 除此以外舰载机功能与普通飞机相同")


static func _test_landing_points(expect: Callable) -> void:
	expect.call(LandingCraft.can_split_points() == true, "18.4d 登陆艇可以按点数拆分")
	expect.call(LandingCraft.can_merge_points() == true, "18.4d 登陆艇可以按点数合并")
	var split: Dictionary = LandingCraft.split_points(3, 1)
	expect.call(int(split.get("kept", -1)) == 2 and int(split.get("taken", -1)) == 1,
		"18.4d 拆分后保留与移出的点数正确")
	expect.call(LandingCraft.merge_points([1, 2, 2]) == 5, "18.4d 合并后的总点数正确")
	var hit: Dictionary = LandingCraft.after_loss({"id": "lc1", "kind": "landingCraft", "points": 3}, 1)
	expect.call(int(hit.get("craft", {}).get("points", -1)) == 2 and hit.get("destroyed") == false,
		"18.4d 损失一次以减点登陆艇替换")
	var sunk: Dictionary = LandingCraft.after_loss({"id": "lc2", "kind": "landingCraft", "points": 1}, 1)
	expect.call(sunk.get("destroyed") == true, "18.4d 点数归零的登陆艇被摧毁")
	var lst: Dictionary = LandingCraft.after_loss({"id": "lst1", "kind": "lst", "points": 2}, 1)
	expect.call(str(lst.get("craft", {}).get("kind", "")) == "landingCraft",
		"18.4d LST 损失按 18.3d 转为减点登陆艇")
