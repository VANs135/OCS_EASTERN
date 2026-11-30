extends RefCounted

## TTW 01 第聂伯河战役 p.3 — 开局三条剧本事实：
## 1943-09-26 第 1/2 乌克兰进攻姿态第 3 回合、第 3 乌克兰守势第 3 回合、
## 第 4 乌克兰守势第 2 回合；所有 Volga-Class 桥完好；Poltava 已宣布要塞。

const CompiledRuleset := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const ScenarioJudges := preload("res://works/third-winter/rules/scenario_judges.gd")

const S01 := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"

const OPENING_FRONTS := [
	{"front": 1, "posture": "offensive", "turnsInPosture": 3},
	{"front": 2, "posture": "offensive", "turnsInPosture": 3},
	{"front": 3, "posture": "regrouping", "turnsInPosture": 3},
	{"front": 4, "posture": "regrouping", "turnsInPosture": 2},
]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_posture_judge(expect)
	_test_bridge_judge(expect)
	_test_fortress_judge(expect)
	_test_overlay(expect)
	_test_real_opening(expect)


static func _test_posture_judge(expect: Callable) -> void:
	expect.call(ScenarioJudges.dnepr_opening_posture_refusal(OPENING_FRONTS) == null,
		"01 开局四方面军姿态回合符合 p.3")
	var fourth_advanced: Array = OPENING_FRONTS.duplicate(true)
	fourth_advanced[3].turnsInPosture = 3
	expect.call(_code(ScenarioJudges.dnepr_opening_posture_refusal(fourth_advanced)) == "s01:posture",
		"01 第 4 乌克兰不得按第 3 回合开局")
	var swapped: Array = OPENING_FRONTS.duplicate(true)
	swapped[2].posture = "offensive"
	expect.call(_code(ScenarioJudges.dnepr_opening_posture_refusal(swapped)) == "s01:posture",
		"01 第 3 乌克兰开局必须是守势")
	var missing: Array = OPENING_FRONTS.duplicate(true)
	missing.remove_at(3)
	expect.call(_code(ScenarioJudges.dnepr_opening_posture_refusal(missing)) == "s01:posture",
		"01 必须登记全部四个方面军")
	var unknown: Array = OPENING_FRONTS.duplicate(true)
	unknown.append({"front": 5, "posture": "offensive", "turnsInPosture": 3})
	expect.call(_code(ScenarioJudges.dnepr_opening_posture_refusal(unknown)) == "s01:posture",
		"01 拒绝未登记的方面军")


static func _test_bridge_judge(expect: Callable) -> void:
	var broken := {"volgaClass": true, "destroyedAtStart": true}
	expect.call(_code(ScenarioJudges.dnepr_volga_bridge_refusal(broken)) == "s01:volga-bridge",
		"01 开局不得有已被摧毁的 Volga-Class 桥")
	expect.call(ScenarioJudges.dnepr_volga_bridge_refusal(
		{"volgaClass": true, "destroyedAtStart": false}) == null, "01 Volga-Class 桥完好时放行")
	expect.call(ScenarioJudges.dnepr_volga_bridge_refusal(
		{"volgaClass": false, "destroyedAtStart": true}) == null, "01 非 Volga 桥不在本条约束内")


static func _test_fortress_judge(expect: Callable) -> void:
	expect.call(_code(ScenarioJudges.dnepr_poltava_fortress_refusal("Poltava", false)) == "s01:poltava-fortress",
		"01 Poltava 开局必须已宣布要塞")
	expect.call(ScenarioJudges.dnepr_poltava_fortress_refusal("Poltava", true) == null,
		"01 Poltava 已宣布要塞时放行")
	expect.call(ScenarioJudges.dnepr_poltava_fortress_refusal("Kiev", false) == null,
		"01 其他城市不受 Poltava 要塞约束")


static func _test_overlay(expect: Callable) -> void:
	var compiled: Dictionary = CompiledRuleset.compile("4.3", [ScenarioJudges.overlay(S01)])
	expect.call(compiled.ok, "01 剧本覆盖层可编译")
	if not compiled.ok:
		return
	var postures := CompiledRuleset.constant(compiled.value, "ttw.s01.openingPostures")
	expect.call(postures.ok and postures.value.value.size() == 4, "01 覆盖层登记四方面军开局姿态")
	expect.call(postures.ok and int(postures.value.value[4].turnsInPosture) == 2,
		"01 覆盖层记录第 4 乌克兰为守势第 2 回合")
	var bridges := CompiledRuleset.constant(compiled.value, "ttw.s01.volgaBridgesIntact")
	expect.call(bridges.ok and bridges.value.value == true, "01 覆盖层登记 Volga 桥完好")
	var fortress := CompiledRuleset.constant(compiled.value, "ttw.s01.poltavaFortressDeclared")
	expect.call(fortress.ok and fortress.value.value == true, "01 覆盖层登记 Poltava 要塞")
	var denied: Dictionary = CompiledRuleset.veto(compiled.value, "volgaBridgeIntact",
		{"volgaClass": true, "destroyedAtStart": true})
	expect.call(denied.ok and denied.value != null
		and str(denied.value.get("code", "")) == "s01:volga-bridge"
		and str(denied.value.get("layer", "")) == "scenario"
		and str(denied.value.get("rule", "")) == "TTW 01 p.3",
		"01 桥完好否决带剧本层来源")


static func _test_real_opening(expect: Callable) -> void:
	var bundle := ScorpionData.read_for(BUNDLE_REL, S01)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 初设数据包有效"))
	if not bundle.ok:
		return
	var fronts: Array = bundle.value.campaign.fronts
	expect.call(fronts.size() == 4, "01 初设数据含四个方面军")
	expect.call(ScenarioJudges.dnepr_opening_posture_refusal(fronts) == null,
		"01 初设数据的方面军姿态回合符合 p.3")


static func _code(refusal: Variant) -> String:
	if refusal is Dictionary:
		return str(refusal.get("code", ""))
	return ""
