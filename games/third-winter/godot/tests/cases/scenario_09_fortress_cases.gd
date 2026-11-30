extends RefCounted

## TTW S09 p.62 — 不能将要塞单位部署到基洛沃格勒。
## 城市格取地图 D 的 Kirovograd（D16.28），要塞资格取通规单位能力的 fortress_defense。

const CompiledRuleset := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const ScenarioJudges := preload("res://works/third-winter/rules/scenario_judges.gd")

const S09 := "09-kirovograd-armor-defense"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_city_constant(expect)
	_test_fortress_judge(expect)
	_test_overlay_veto(expect)


static func _test_city_constant(expect: Callable) -> void:
	expect.call(ScenarioJudges.KIROVOGRAD_HEX == "D16.28", "09 基洛沃格勒城市格为 D16.28")


static func _test_fortress_judge(expect: Callable) -> void:
	var fortress := {"name": "Ge Fortress 1", "kind": "land",
		"abilities": ["fortification", "fortress_defense"]}
	var rifle := {"name": "Sov 78 Rifle Div", "kind": "land", "abilities": []}
	var denied: Variant = ScenarioJudges.kirovograd_fortress_deployment_refusal(fortress, "D16.28")
	expect.call(denied is Dictionary and str(denied.get("code", "")) == "s09:fortress-unit-in-kirovograd",
		"09 要塞单位不得部署到基洛沃格勒")
	expect.call(ScenarioJudges.kirovograd_fortress_deployment_refusal(fortress, "D16.27") == null,
		"09 基洛沃格勒邻格不受要塞限制")
	expect.call(ScenarioJudges.kirovograd_fortress_deployment_refusal(rifle, "D16.28") == null,
		"09 非要塞单位可部署到基洛沃格勒")


static func _test_overlay_veto(expect: Callable) -> void:
	var compiled: Dictionary = CompiledRuleset.compile("4.3", [ScenarioJudges.overlay(S09)])
	expect.call(compiled.ok, "09 剧本覆盖层可编译")
	if not compiled.ok:
		return
	var hex := CompiledRuleset.constant(compiled.value, "ttw.s09.kirovogradHex")
	expect.call(hex.ok and str(hex.value.value) == "D16.28", "09 覆盖层登记基洛沃格勒城市格常量")
	var fortress := {"name": "Ge Fortress 1", "kind": "land",
		"abilities": ["fortification", "fortress_defense"]}
	var denied: Dictionary = CompiledRuleset.veto(compiled.value, "fortressDeployment",
		{"definition": fortress, "hex": "D16.28"})
	expect.call(denied.ok and denied.value != null
		and str(denied.value.get("code", "")) == "s09:fortress-unit-in-kirovograd",
		"09 否决链拒绝基洛沃格勒要塞部署")
	if denied.ok and denied.value != null:
		expect.call(str(denied.value.get("layer", "")) == "scenario"
			and str(denied.value.get("rule", "")) == "TTW S09 p.62", "09 要塞否决带剧本层来源")
	var allowed: Dictionary = CompiledRuleset.veto(compiled.value, "fortressDeployment",
		{"definition": {"name": "Sov 78 Rifle Div", "abilities": []}, "hex": "D16.28"})
	expect.call(allowed.ok and allowed.value == null, "09 否决链放行非要塞单位")
