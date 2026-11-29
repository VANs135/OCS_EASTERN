extends RefCounted

## 剧本 01 地面单位的印刷步数：OCS 4.3 里双面算子＝多步单位（move 面即第二步），
## 单面算子只有 1 步。补给阶段的补员折算（13.5a/13.5b）和战损后的 RE 都依赖这个
## 事实，而 TS 战役层从未导出它，所以这里守住数据包口径。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")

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
	var definitions: Dictionary = data.view.catalog.definitions
	expect.call(units.size() == 824, "01 初设地面算子 824 枚")

	var single := 0
	var multiple := 0
	var missing := []
	var mismatched := []
	var lost_without_two := []
	for id: String in units:
		var unit: Dictionary = units[id]
		var steps: Variant = unit.get("printedSteps")
		var kind := str(unit.get("kind", ""))
		# 空军集群/空军军指挥部是盒内指挥标记，没有军力步数，只有面图。
		var garrison := kind == "air-army-hq" or kind == "luftflotte-hq"
		if not (steps is int or steps is float):
			missing.append(id)
			continue
		var printed := int(steps)
		if printed == 1:
			single += 1
		elif printed == 2:
			multiple += 1
		else:
			mismatched.append(id)
			continue
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		# 定义里 move 面存在但可能为 null（单面算子也带这个键），必须判非空才是第二步。
		if not garrison and (definition.get("faces", {}).get("move") != null) != (printed == 2):
			mismatched.append(id)
		if int(unit.get("stepsLost", 0)) > 0 and printed != 2:
			lost_without_two.append(id)
	expect.call(missing.is_empty(), "每枚地面算子都带 printedSteps")
	expect.call(mismatched.is_empty(),
		"printedSteps 与定义 faces.move 全量一致：%s" % [mismatched.slice(0, 5)])
	expect.call(lost_without_two.is_empty(),
		"已有步损的算子都必须是多步单位：%s" % [lost_without_two.slice(0, 5)])
	expect.call(multiple == 743, "双面（多步）算子 743 枚，实为 %d" % multiple)
	expect.call(single == 81, "单面算子 81 枚，实为 %d" % single)

	# 真实锚点：苏军单面步兵团、苏军已损 1 步的 2 步单位、轴心已损 2 步的 4 RE 师。
	var rifle: Dictionary = units.get("campaign-setup:38", {})
	expect.call(int(rifle.get("printedSteps", 0)) == 1 and int(rifle.get("printedRe", 0)) == 1,
		"campaign-setup:38 是 1 步 1 RE 的苏军步兵团")
	var reduced: Dictionary = units.get("campaign-setup:131", {})
	expect.call(int(reduced.get("printedSteps", 0)) == 2 and int(reduced.get("stepsLost", 0)) == 1,
		"campaign-setup:131 是已损 1 步的 2 步单位")
	var corps: Dictionary = units.get("campaign-setup:459", {})
	expect.call(int(corps.get("printedSteps", 0)) == 2 and int(corps.get("printedRe", 0)) == 4
		and int(corps.get("stepsLost", 0)) == 2,
		"campaign-setup:459 是 2 步 4 RE 且已损 2 步的轴心单位")
	# 当前 RE 不能靠数据包伪装：TS 战役层没有维护 currentRe，损失后的折算必须由规则表给。
	expect.call(not reduced.has("currentRe") and not corps.has("currentRe"),
		"数据包不导出伪 currentRe，步损后的 RE 留给 13.5a 折算")
