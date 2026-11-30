extends RefCounted

## TTW 3.3d-B：Regrouping Posture 的守势资格与守势炮击规格。
## 原文（TTW Exclusive Rules 3.3d-B）：位于方面军边界内、且能从「在 Front HQ
## Command Radius 内、已 Assigned 的 Army HQ」取得 trace supply 的单位，
## 若轴心攻击它们，则在战斗序列第 2 步后对每个攻击堆免费打一次 12-16 列、
## 无修正的炮击（不需火炮与补给，适用于 overrun 与普通战斗）。
## 当前 01 数据包缺方面军边界几何（Q07），这里先守住规格与资格谓词。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperPosture := preload("res://works/third-winter/rules/dnieper_posture.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_check_spec(expect)
	_check_eligibility(expect)
	_check_targets(expect)
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读"))
	if bundle.ok:
		expect.call(not DnieperPosture.posture_data_available(bundle.value),
			"01 数据缺方面军边界/Assigned Army HQ，守势资格暂不可判定（Q07）")


static func _check_spec(expect: Callable) -> void:
	var spec: Dictionary = DnieperPosture.DEFENSIVE_BARRAGE
	expect.call(str(spec.get("column", "")) == "12-16", "守势炮击固定 12-16 列")
	expect.call(int(spec.get("shifts", -1)) == 0, "守势炮击无修正")
	expect.call(int(spec.get("supplyCost", -1)) == 0, "守势炮击不付补给")
	expect.call(spec.get("requiresArtillery") == false, "守势炮击不需要火炮在射程内")
	expect.call(str(spec.get("timing", "")) == "after-combat-sequence-step-2",
		"守势炮击在战斗序列第 2 步后")
	expect.call((spec.get("appliesTo", []) as Array).has("combat")
		and (spec.get("appliesTo", []) as Array).has("overrun"), "适用于普通战斗与 overrun")
	expect.call(int(DnieperPosture.DEFENDING_AR_BONUS) == 1, "防御时领队 AR +1")
	expect.call(int(DnieperPosture.ATTACKING_AR_PENALTY) == 2, "进攻时领队 AR -2")


static func _check_eligibility(expect: Callable) -> void:
	var base := {"withinFrontBoundary": true, "traceFromAssignedArmyHq": true,
		"armyHqInCommandRadius": true, "posture": "regrouping"}
	expect.call(DnieperPosture.benefit_eligible(base), "四项条件齐备且 Regrouping 时享有收益")
	for key: String in ["withinFrontBoundary", "traceFromAssignedArmyHq", "armyHqInCommandRadius"]:
		var missing := base.duplicate()
		missing[key] = false
		expect.call(not DnieperPosture.benefit_eligible(missing), "缺少 %s 时不享有收益" % key)
	var offensive := base.duplicate()
	offensive["posture"] = "offensive"
	expect.call(not DnieperPosture.benefit_eligible(offensive), "Offensive Posture 不享有守势收益")


static func _check_targets(expect: Callable) -> void:
	expect.call(DnieperPosture.defensive_barrages(["A1", "A2", "A1"], true) == ["A1", "A2"],
		"每个攻击堆各打一次，重复格去重")
	expect.call(DnieperPosture.defensive_barrages(["A1"], false).is_empty(),
		"守方不合格时不触发守势炮击")
