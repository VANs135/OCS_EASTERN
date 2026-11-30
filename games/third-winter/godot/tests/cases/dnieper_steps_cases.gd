extends RefCounted

## 剧本 01 地面单位的印刷步数：OCS 9.11「多步单位每个 RE 一步」，所以步数＝印刷 RE；
## 1 RE 及以下只有 1 步。补给阶段的补员折算（13.5a/13.5b）和战损后的 RE 都依赖这个
## 事实，而 TS 战役层从未导出它，所以这里守住数据包口径。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var units: Dictionary = data.opening.units
	expect.call(units.size() == 824, "01 初设地面算子 824 枚")

	var single := 0
	var multiple := 0
	var missing := []
	var mismatched := []
	var lost_without_two := []
	var re_mismatched := []
	for id: String in units:
		var unit: Dictionary = units[id]
		var steps: Variant = unit.get("printedSteps")
		if not (steps is int or steps is float):
			missing.append(id)
			continue
		var printed := int(steps)
		if printed == 1:
			single += 1
		else:
			multiple += 1
		var printed_re_for_steps := int(unit.get("printedRe", 0)) if unit.get("printedRe") != null else 0
		# 9.11：步数应等于印刷 RE（至少 1），而不是按 move 面一律记 2。
		if int(steps) != maxi(1, printed_re_for_steps):
			mismatched.append(id)
		if int(unit.get("stepsLost", 0)) > 0 and printed < 2:
			lost_without_two.append(id)
		var printed_re := int(unit.get("printedRe", 0)) if unit.get("printedRe") != null else 0
		if int(unit.get("currentRe", -1)) != maxi(0, printed_re - int(unit.get("stepsLost", 0))):
			re_mismatched.append(id)
	expect.call(missing.is_empty(), "每枚地面算子都带 printedSteps")
	expect.call(mismatched.is_empty(),
		"printedSteps 全量等于 9.11 的每 RE 一步：%s" % [mismatched.slice(0, 5)])
	expect.call(lost_without_two.is_empty(),
		"已有步损的算子都必须是多步单位：%s" % [lost_without_two.slice(0, 5)])
	expect.call(re_mismatched.is_empty(),
		"当前 RE 按 4.6「每损 1 步减 1」全量成立：%s" % [re_mismatched.slice(0, 5)])
	expect.call(multiple == 231, "多步算子 231 枚，实为 %d" % multiple)
	expect.call(single == 593, "单步算子 593 枚，实为 %d" % single)

	# 真实锚点：苏军单面步兵团、苏军已损 1 步的 2 步单位、轴心已损 2 步的 4 RE 师。
	var rifle: Dictionary = units.get("campaign-setup:38", {})
	expect.call(int(rifle.get("printedSteps", 0)) == 1 and int(rifle.get("printedRe", 0)) == 1,
		"campaign-setup:38 是 1 步 1 RE 的苏军步兵团")
	var reduced: Dictionary = units.get("campaign-setup:131", {})
	expect.call(int(reduced.get("printedSteps", 0)) == 2 and int(reduced.get("stepsLost", 0)) == 1,
		"campaign-setup:131 是已损 1 步的 2 步单位")
	var corps: Dictionary = units.get("campaign-setup:459", {})
	expect.call(int(corps.get("printedSteps", 0)) == 4 and int(corps.get("printedRe", 0)) == 4
		and int(corps.get("stepsLost", 0)) == 2 and int(corps.get("currentRe", -1)) == 2,
		"campaign-setup:459 是 4 步 4 RE、已损 2 步、当前 2 RE 的轴心单位")
	expect.call(int(corps.get("printedSteps", 0)) - int(corps.get("stepsLost", 0)) == 2,
		"459 仍可再承受 2 步损失，与当前 RE 一致")
	expect.call(int(reduced.get("currentRe", -1)) == 1, "campaign-setup:131 损 1 步后当前 1 RE")
	# OCS 4.6 / 9.11：再落损失继续减 1，减到 0 即不再保有 RE（应进 Dead Pile）。
	expect.call(DnieperSupply.current_re(corps) == 2, "4.6 折算：满损后 459 当前 2 RE")
	expect.call(DnieperSupply.current_re(corps, 1) == 1, "4.6 折算：459 再损 1 步为 1 RE")
	expect.call(DnieperSupply.current_re(corps, 2) == 0, "4.6 折算：459 再损 2 步归零")
	expect.call(DnieperSupply.current_re(corps, 5) == 0, "超量损失不会算出负 RE")
	expect.call(DnieperSupply.current_re(rifle, 1) == 0, "单步单位损失即整枚消灭")
