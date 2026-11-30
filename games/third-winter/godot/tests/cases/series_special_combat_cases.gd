extends RefCounted

## OCS v4.3 §9.14b/d/e/f — 特殊战斗：补给站被攻、延补队崩溃、环形工事与空军基地被夺取。
## 判定结构对照 Smolensk `engine/rules/special-combat.ts`、`hedgehog.ts`、`extender.ts` 与
## `supply-phase.ts` 的 `resolveExtenderCollapse` / `extenderDisplacementCandidates`。
## 格号、骰序、控制记录与作品例外（TTW 1.1b/2.2h）留在作品层。

const SpecialCombat := preload("res://scripts/rules/series/special_combat.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const WorkCapture := preload("res://works/third-winter/rules/capture.gd")

const WORK_CAPTURE_PATH := "res://works/third-winter/rules/capture.gd"
const WORK_EXTENDER_PATH := "res://works/third-winter/rules/extender.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	if not _test_api(expect):
		return
	_test_entry(expect)
	_test_dump(expect)
	_test_extender(expect)
	_test_hedgehog(expect)
	_test_airbase(expect)
	_test_aircraft(expect)
	_test_work_delegates(expect)


## 斯摩棱斯克结构 API 必须全部存在；缺任何一项都先报红再补实现。
static func _test_api(expect: Callable) -> bool:
	var names := ["resolve_special_combat", "capture_ground_sp", "resolve_air_base_capture",
		"extender_displacement_candidates", "resolve_extender_collapse",
		"hedgehog_level_after_capture"]
	var defined := {}
	var script: Script = load("res://scripts/rules/series/special_combat.gd")
	for method: Dictionary in script.get_script_method_list():
		defined[str(method.get("name", ""))] = true
	var ready := true
	for name: String in names:
		var present := defined.has(name)
		expect.call(present, "特殊战斗模块暴露 %s" % name)
		ready = ready and present
	return ready


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("combat.special")
	expect.call(not clause.is_empty(), "规则集登记特殊战斗条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §9.14b–f", "特殊战斗条款覆盖 9.14b–f")
	expect.call(not SeriesRules.RULES.has("combat.special"), "仅 Godot 侧落地的特殊战斗不冒充两侧能力点")


static func _test_entry(expect: Callable) -> void:
	expect.call(not SpecialCombat.requires_attack_capable_entry({}), "空目标格不要求可攻击单位")
	expect.call(SpecialCombat.requires_attack_capable_entry({"dump": {"tokens": 3}}),
		"有敌方补给站时进入需要可攻击单位")
	expect.call(SpecialCombat.requires_attack_capable_entry({"transports": ["t1"]}),
		"有敌方运输队时进入需要可攻击单位")
	expect.call(SpecialCombat.requires_attack_capable_entry({"hedgehog": {"level": 2}}),
		"有敌方环形工事时进入需要可攻击单位")
	expect.call(SpecialCombat.requires_attack_capable_entry({"airBase": true}),
		"有敌方空军基地时进入需要可攻击单位")
	expect.call(SpecialCombat.requires_attack_capable_entry({"aircraft": [{"id": "a1"}]}),
		"有敌方停机飞机时进入需要可攻击单位")


## 9.14b：对象视图 spT → capturedT / destroyedT（其余补给销毁）。
static func _test_dump(expect: Callable) -> void:
	var settled: Dictionary = SpecialCombat.capture_ground_sp(
		{"id": "d1", "kind": "dump", "hex": "s1.10", "owner": "axis", "spT": 16}, 3, "soviet")
	expect.call(str(settled.get("result", "")) == "captured", "9.14b 补给站被夺取")
	expect.call(int(settled.get("capturedT", -1)) == 4, "9.14b 骰 3 夺取 25% 的 16T")
	expect.call(int(settled.get("destroyedT", -1)) == 12, "9.14b 未被夺取的补给被摧毁")
	expect.call(str(settled.get("to", "")) == "soviet", "9.14b 夺取部分归进入方")

	var resolved: Dictionary = SpecialCombat.resolve_special_combat(_input({
		"objects": [{"id": "d1", "kind": "dump", "hex": "s1.10", "owner": "axis", "spT": 16}],
		"dice": {"dump": 3},
	}))
	expect.call(resolved.ok, "9.14b 特殊战斗整体结算成功")
	if resolved.ok:
		var outcome: Dictionary = resolved.value.objects[0]
		expect.call(int(outcome.get("capturedT", -1)) == 4
			and int(outcome.get("destroyedT", -1)) == 12, "9.14b 结果形状带 capturedT/destroyedT")
		expect.call(str(outcome.get("to", "")) == "soviet", "9.14b 结果记下夺取方")

	var missing: Dictionary = SpecialCombat.resolve_special_combat(_input({
		"objects": [{"id": "d1", "kind": "dump", "hex": "s1.10", "owner": "axis", "spT": 4}],
		"dice": {},
	}))
	expect.call(not missing.ok and str(missing.get("errorCode", "")) == "9.14b",
		"9.14b 缺补给骰时拒绝结算")

	var quiet: Dictionary = SpecialCombat.resolve_special_combat(_input({
		"attackCapableUnitEnters": false,
		"objects": [{"id": "d1", "kind": "dump", "hex": "s1.10", "owner": "axis", "spT": 4}],
		"dice": {},
	}))
	expect.call(quiet.ok and str(quiet.value.objects[0].get("result", "")) == "unchanged",
		"无可攻击单位进入时不触发 9.14")

	var friendly: Dictionary = SpecialCombat.resolve_special_combat(_input({
		"objects": [{"id": "d1", "kind": "dump", "hex": "s1.10", "owner": "soviet", "spT": 4}],
		"dice": {},
	}))
	expect.call(friendly.ok and str(friendly.value.objects[0].get("result", "")) == "unchanged",
		"友军进入自家设施无效果")


## 9.14d：候选按该延补队射程筛选，崩溃落点须有追溯补给；无合法格时原地翻面并改判 9.14c。
static func _test_extender(expect: Callable) -> void:
	var candidates: Array = SpecialCombat.extender_displacement_candidates(
		"s1.10", 1, ["s1.12", "s1.11", "s2.10", "s1.10"])
	expect.call(candidates == ["s1.10", "s1.11", "s2.10"], "9.14d 候选按格距筛选并按列行排序")

	var has_trace := func(hex: String, _side: String) -> bool:
		return hex != "s1.12"
	var collapse: Dictionary = SpecialCombat.resolve_extender_collapse({
		"extender": {"id": "e1", "hex": "s1.10", "side": "axis", "rangeMp": 2},
		"candidates": ["s1.12", "s1.11", "s1.10"],
		"hasTraceSupplyAt": has_trace,
	})
	expect.call(collapse.get("legalHexes") == ["s1.10", "s1.11"], "9.14d 合法落点按列行排序")
	expect.call(str(collapse.get("hex", "")) == "s1.10", "9.14d 缺省取第一个合法落点")
	expect.call(collapse.get("flipToTransportPoints") == true, "9.14d 崩溃后翻面到运输点数面")
	expect.call(collapse.get("captureCheckRequired") == false, "9.14d 有合法落点时不改判夺取")

	var no_trace := func(_hex: String, _side: String) -> bool:
		return false
	var stranded: Dictionary = SpecialCombat.resolve_extender_collapse({
		"extender": {"id": "e1", "hex": "s1.10", "side": "axis", "rangeMp": 2},
		"candidates": ["s1.11"],
		"hasTraceSupplyAt": no_trace,
	})
	expect.call(stranded.get("hex") == null and stranded.get("captureCheckRequired") == true,
		"9.14d 无合法落点时留在原格并改判 9.14c")

	var resolved: Dictionary = SpecialCombat.resolve_special_combat(_input({
		"objects": [{"id": "e1", "kind": "extender", "hex": "s1.10", "owner": "axis", "rangeMp": 2}],
		"extenderCollapse": {
			"candidates": ["s1.12", "s1.11", "s1.10"],
			"hasTraceSupplyAt": has_trace,
			"chosenHex": "s1.11",
		},
	}))
	expect.call(resolved.ok, "9.14d 延补队崩溃可整体结算")
	if resolved.ok:
		var outcome: Dictionary = resolved.value.objects[0]
		expect.call(str(outcome.get("result", "")) == "collapsed", "9.14d 结果类别为 collapsed")
		expect.call(str(outcome.get("hex", "")) == "s1.11", "9.14d 采用玩家选定的落点")
		expect.call(outcome.get("legalHexes") == ["s1.10", "s1.11"], "9.14d 同时给出全部合法落点")
		expect.call(outcome.get("capturesCheckRequired") == false, "9.14d 有落点时不要求夺取判定")

	var illegal: Dictionary = SpecialCombat.resolve_special_combat(_input({
		"objects": [{"id": "e1", "kind": "extender", "hex": "s1.10", "owner": "axis", "rangeMp": 2}],
		"extenderCollapse": {
			"candidates": ["s1.11"],
			"hasTraceSupplyAt": has_trace,
			"chosenHex": "s1.12",
		},
	}))
	expect.call(not illegal.ok and str(illegal.get("errorCode", "")) == "9.14d",
		"9.14d 拒绝合法集之外的玩家落点")


## 9.14e + 21.11c：夺取降一级；地图印刷的永久工事保持原级。
static func _test_hedgehog(expect: Callable) -> void:
	expect.call(SpecialCombat.hedgehog_level_after_capture(2, false) == 1,
		"9.14e 夺取环形工事降一级")
	expect.call(SpecialCombat.hedgehog_level_after_capture(1, false) == 0,
		"9.14e 一级工事夺取后移除")
	expect.call(SpecialCombat.hedgehog_level_after_capture(2, true) == 2,
		"专规 1.3a 永久印刷工事夺取后保持原级")

	var resolved: Dictionary = SpecialCombat.resolve_special_combat(_input({
		"objects": [{"id": "h1", "kind": "hedgehog", "hex": "s1.10", "owner": "axis",
			"hedgehogLevel": 2, "permanent": false}],
	}))
	expect.call(resolved.ok, "9.14e 工事夺取可整体结算")
	if resolved.ok:
		var outcome: Dictionary = resolved.value.objects[0]
		expect.call(str(outcome.get("result", "")) == "captured", "9.14e 工事被夺取")
		expect.call(int(outcome.get("hedgehogLevelAfter", -1)) == 1, "9.14e 结果带夺取后等级")

	var permanent: Dictionary = SpecialCombat.resolve_special_combat(_input({
		"objects": [{"id": "h1", "kind": "hedgehog", "hex": "s1.10", "owner": "axis",
			"hedgehogLevel": 2, "permanent": true}],
	}))
	expect.call(permanent.ok and int(permanent.value.objects[0].get("hedgehogLevelAfter", -1)) == 2,
		"专规 1.3a 永久工事等级不变")


## 9.14f：基地被夺取且可立即使用；逐机掷表并转移到 2 倍航程内的友方机场。
static func _test_airbase(expect: Callable) -> void:
	expect.call(str(SpecialCombat.resolve_air_base_capture(6)) == "step_loss",
		"9.14f 修正骰 6 仍损失")
	expect.call(str(SpecialCombat.resolve_air_base_capture(7)) == "no_loss",
		"9.14f 修正骰 7 无损失")

	var resolved: Dictionary = SpecialCombat.resolve_special_combat(_input({
		"objects": [{"id": "b1", "kind": "airBase", "hex": "s1.10", "owner": "axis",
			"level": 2, "isAirstrip": false}],
	}))
	expect.call(resolved.ok, "9.14f 空军基地夺取可整体结算")
	if resolved.ok:
		var outcome: Dictionary = resolved.value.objects[0]
		expect.call(str(outcome.get("result", "")) == "captured", "9.14f 空军基地被夺取")
		expect.call(str(outcome.get("to", "")) == "soviet", "9.14f 基地归进入方并立即可用")
		expect.call((resolved.value.aircraft as Array).is_empty(), "9.14f 格内无飞机时不掷基地夺取表")


## 9.14f：每架飞机的结果形状、+2 DRM 与 2 倍航程转移/摧毁。
static func _test_aircraft(expect: Callable) -> void:
	var escape := {
		"friendlyBases": func(_side: String) -> Array: return ["s5.5", "s9.9"],
		"canTransferTo": func(id: String, hex: String) -> bool: return id == "a2" and hex == "s5.5",
		"offMapBox": func(id: String) -> Variant: return "off-map-air" if id == "a1" else null,
	}
	var resolved: Dictionary = SpecialCombat.resolve_special_combat(_input({
		"objects": [{"id": "b1", "kind": "airBase", "hex": "s1.10", "owner": "axis"}],
		"aircraft": [
			{"id": "a1", "active": true, "roll2d6": 4},
			{"id": "a2", "active": false, "roll2d6": 7},
		],
		"aircraftEscape": escape,
	}))
	expect.call(resolved.ok, "9.14f 逐机结算成功")
	if not resolved.ok:
		return
	var outcomes: Array = resolved.value.aircraft
	expect.call(outcomes.size() == 2, "9.14f 每架飞机各得一条结果")
	var first: Dictionary = outcomes[0]
	expect.call(int(first.get("modifiedRoll", -1)) == 6, "9.14f 激活飞机 +2 修正")
	expect.call(str(first.get("baseCapture", "")) == "step_loss" and first.get("stepLoss") == true,
		"9.14f 修正骰 6 损失一军力")
	expect.call(str(first.get("fate", "")) == "transferred"
		and str(first.get("hex", "")) == "off-map-air"
		and first.get("toOffMapBox") == true, "9.14f 图上无基地时飞回图外空军盒")
	expect.call(first.get("inactiveAfter") == true, "9.14f 幸存飞机一律变非激活")
	var second: Dictionary = outcomes[1]
	expect.call(str(second.get("baseCapture", "")) == "no_loss" and second.get("stepLoss") == false,
		"9.14f 修正骰 7 无损失")
	expect.call(str(second.get("hex", "")) == "s5.5", "9.14f 转移到 2 倍航程内的友方机场")

	var stranded: Dictionary = SpecialCombat.resolve_special_combat(_input({
		"objects": [{"id": "b1", "kind": "airBase", "hex": "s1.10", "owner": "axis"}],
		"aircraft": [{"id": "a3", "active": false, "roll2d6": 7}],
		"aircraftEscape": {
			"friendlyBases": func(_side: String) -> Array: return [],
			"canTransferTo": func(_id: String, _hex: String) -> bool: return false,
			"offMapBox": func(_id: String) -> Variant: return null,
		},
	}))
	expect.call(stranded.ok and str(stranded.value.aircraft[0].get("fate", "")) == "destroyed",
		"9.14f 2 倍航程内无友方基地且飞不回盒时摧毁")

	var advance: Dictionary = SpecialCombat.resolve_special_combat(_input({
		"objects": [{"id": "b1", "kind": "airBase", "hex": "s1.10", "owner": "axis"}],
		"aircraft": [{"id": "a4", "active": false, "roll2d6": 5}],
		"capturedByAdvanceAfterCombat": true,
		"aircraftEscape": escape,
	}))
	expect.call(advance.ok and int(advance.value.aircraft[0].get("modifiedRoll", -1)) == 7,
		"9.14f 战后推进夺取再 +2")

	var no_base: Dictionary = SpecialCombat.resolve_special_combat(_input({
		"objects": [],
		"aircraft": [{"id": "a5", "active": false, "roll2d6": 2}],
		"aircraftEscape": escape,
	}))
	expect.call(no_base.ok and (no_base.value.aircraft as Array).is_empty(),
		"9.14f 基地未被夺取时不掷飞机夺取表")


static func _test_work_delegates(expect: Callable) -> void:
	for die: int in range(1, 8):
		for active: bool in [false, true]:
			for after: bool in [false, true]:
				var modified := die + (2 if active else 0) + (2 if after else 0)
				expect.call(WorkCapture.air_base_capture_loss(die, active, after)
					== (str(SpecialCombat.resolve_air_base_capture(modified)) == "step_loss"),
					"作品空军基地损失骰复用通规判定 · %d/%s/%s" % [die, str(active), str(after)])
	var capture_source := FileAccess.get_file_as_string(WORK_CAPTURE_PATH)
	expect.call(capture_source.contains("res://scripts/rules/series/special_combat.gd"),
		"作品夺取引用通规特殊战斗模块")
	expect.call(capture_source.contains("SpecialCombat.resolve_special_combat"),
		"作品补给站与机场夺取调用通规整体判定")
	expect.call(capture_source.contains("SpecialCombat.hedgehog_level_after_capture"),
		"作品工事夺取调用通规降级判定")
	expect.call(capture_source.contains("SpecialCombat.aircraft_can_displace_to"),
		"作品飞机位移调用通规判定")
	var extender_source := FileAccess.get_file_as_string(WORK_EXTENDER_PATH)
	expect.call(extender_source.contains("res://scripts/rules/series/special_combat.gd"),
		"作品延补队引用通规特殊战斗模块")
	expect.call(extender_source.contains("SpecialCombat.extender_displacement_candidates"),
		"作品延补队崩溃调用通规候选筛选")
	expect.call(extender_source.contains("SpecialCombat.resolve_extender_collapse"),
		"作品延补队崩溃调用通规落点判定")


## 9.14 的入参骨架。
static func _input(overrides: Dictionary) -> Dictionary:
	var base := {
		"hex": "s1.10",
		"enteringSide": "soviet",
		"attackCapableUnitEnters": true,
		"phase": "movement",
		"objects": [],
		"dice": {},
	}
	base.merge(overrides, true)
	return base
