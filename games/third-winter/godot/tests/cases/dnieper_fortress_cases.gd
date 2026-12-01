extends RefCounted

## TTW 2.4a 要塞宣布与城内禁止自愿移出。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperFortress := preload("res://works/third-winter/rules/dnieper_fortress.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperCombat := preload("res://works/third-winter/rules/dnieper_combat.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"
const KIEW_HEX := "B3.24"
const KIEW_SECOND := "B4.24"
const GE_FORTRESS_IDS := ["campaign-setup:655", "campaign-setup:656",
	"campaign-setup:657", "campaign-setup:658"]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 要塞数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_declare(expect, data)
	_rejections(expect, data)
	_wiring(expect, data)
	_movement(expect, data)
	_retreat(expect, data)


static func _declare(expect: Callable, data: Dictionary) -> void:
	var record := _prepared(data)
	var declared := DnieperFortress.apply(record.state, "axis", _action(data),
		data)
	expect.call(declared.ok, declared.get("message", "可在敌移动段宣布 Kiev 要塞"))
	if not declared.ok:
		return
	var state: Dictionary = declared.value
	var units: Dictionary = state.opening.units
	expect.call(units.has("fortress:%s" % KIEW_HEX), "首格放入要塞单位")
	expect.call(units.has("fortress:%s" % KIEW_SECOND), "Kiev 第二格再放一个要塞单位")
	var first_def := str(units["fortress:%s" % KIEW_HEX].get("definition", ""))
	var second_def := str(units["fortress:%s" % KIEW_SECOND].get("definition", ""))
	expect.call(first_def.begins_with("land:id:") and first_def != second_def,
		"两个要塞单位取不同印值单位")
	var hedgehogs: Array = state.opening.hedgehogs
	expect.call(_has_hedgehog(hedgehogs, KIEW_HEX, 1), "首格放置 1 级工事")
	expect.call(not _has_hedgehog(hedgehogs, KIEW_SECOND, 1), "第二格不加工事")
	var fortresses: Array = state.opening.fortresses
	expect.call(fortresses.size() == 3, "01 原有两个要塞＋新宣布 Kiev")
	var last: Dictionary = fortresses[fortresses.size() - 1]
	expect.call(str(last.get("city", "")) == "Kiev" and (last.get("hexes", []) as Array).size() == 5,
		"要塞登记 Kiev 的 5 个城市格")


static func _rejections(expect: Callable, data: Dictionary) -> void:
	var record := _prepared(data)
	var declared := DnieperFortress.apply(record.state, "axis", _action(data), data)
	var again := DnieperFortress.apply(declared.value, "axis", _action(data), data)
	expect.call(not again.ok and again.errorCode == "fortress_exists", "同城不得重复宣布")

	var no_enemy := _prepared(data)
	for id: String in (no_enemy.state.opening.units.keys() as Array).duplicate():
		if str(no_enemy.state.opening.units[id].get("side", "")) == "soviet":
			no_enemy.state.opening.units.erase(id)
	var lonely := DnieperFortress.apply(no_enemy.state, "axis", _action(data), data)
	expect.call(not lonely.ok and lonely.errorCode == "fortress_enemy",
		"敌战斗单位超过两格不得宣布")

	var lost := _prepared(data)
	lost.state.opening.hexControl[KIEW_SECOND] = "soviet"
	var contested := DnieperFortress.apply(lost.state, "axis", _action(data), data)
	expect.call(not contested.ok and contested.errorCode == "fortress_control",
		"城市未全控不得宣布")

	var chernovtsy := _prepared(data)
	var neighbor := str((data.view.mapGraph.neighbors["A13.5"] as Array)[0])
	_place_soviet(chernovtsy.state, data, neighbor)
	var second := DnieperFortress.apply(chernovtsy.state, "axis",
		{"city": "Chernovtsy", "hex": "A13.5", "secondHex": "A14.5"}, data)
	expect.call(not second.ok and second.errorCode == "fortress_second",
		"非 Odessa/Kiev/Poltava 不得放第二个要塞单位")

	var rumanian := _prepared(data)
	rumanian.state.opening.units.erase("01-optional:setup:fortress:1:1")
	var refused := DnieperFortress.apply(rumanian.state, "axis",
		{"city": "Kiev", "hex": KIEW_HEX, "fortress": "rumanian"}, data)
	expect.call(not refused.ok and refused.errorCode == "fortress_rumania",
		"缺罗马尼亚边界数据时罗马尼亚要塞被拒")


static func _wiring(expect: Callable, data: Dictionary) -> void:
	var record := _prepared(data)
	var submitted: Dictionary = DnieperCampaign.submit(record, "axis", {"id": "fortress-1",
		"expectedRevision": record.revision, "action": _action(data)}, data)
	expect.call(submitted.ok, submitted.get("message", "苏军移动段轴心可提交要塞宣布"))
	if submitted.ok:
		expect.call((submitted.value.record.state.opening.fortresses as Array).size() == 3,
			"战役命令路由登记要塞")


static func _movement(expect: Callable, data: Dictionary) -> void:
	var record := _axis_record(data)
	var units: Dictionary = record.state.opening.units
	units["test:axis"] = _unit(data.opening.units["campaign-setup:422"], "B41.6")
	units["test:axis"]["mode"] = "move"
	units["test:soviet"] = _unit(data.opening.units["campaign-setup:1"], "B41.6")
	units["test:soviet"]["mode"] = "move"
	expect.call(DnieperFortress.exit_refusal(record.state, "test:axis", "B41.6", "B40.5")
		== "fortress_city_no_exit", "Poltava 城内轴心单位不得移出")
	expect.call(DnieperFortress.exit_refusal(record.state, "test:axis", "B41.6", "B42.6") == "",
		"同城另一格不禁")
	expect.call(DnieperFortress.exit_refusal(record.state, "test:soviet", "B41.6", "B40.5") == "",
		"苏军不受要塞限制")

	var out := DnieperMovement.check(record.state, "axis", "test:axis", ["B40.5"], data)
	expect.call(not out.ok and out.errorCode == "fortress_city_no_exit",
		"移动校验拒绝轴心移出要塞城")
	var inside := DnieperMovement.check(record.state, "axis", "test:axis", ["B42.6"], data)
	expect.call(inside.ok, inside.get("message", "允许在要塞城内换格"))

	var entering := _axis_record(data)
	entering.state.opening.units["test:axis"] = _unit(
		data.opening.units["campaign-setup:422"], "B40.5")
	entering.state.opening.units["test:axis"]["mode"] = "move"
	var through := DnieperMovement.check(entering.state, "axis", "test:axis",
		["B41.6", "B40.6"], data)
	expect.call(not through.ok and through.errorCode == "fortress_city_no_exit",
		"后续进入要塞城者同样不得再移出")


static func _retreat(expect: Callable, data: Dictionary) -> void:
	var record := _axis_record(data)
	expect.call((DnieperFortress.city_hexes_at(record.state, "B41.6") as Array).size() == 2,
		"Poltava 两格同属要塞城")
	expect.call((DnieperFortress.city_hexes_at(record.state, "D55.5") as Array).is_empty(),
		"非要塞城无限制")
	var path := DnieperCombat._retreat_path(record.state, "axis", "B41.6", 1, {}, data)
	expect.call(path.ok and (path.value as Array) == ["B42.6"],
		"要塞城内轴心撤退只能留在城内")

	record.state.opening.units["test:axis"] = _unit(
		data.opening.units["campaign-setup:422"], "B41.6")
	var plan := {"units": ["test:axis"], "path": ["B40.5"]}
	var refused := DnieperCombat._execute_retreat(record.state, "axis", ["test:axis"], 1,
		[plan], {}, data)
	expect.call(not refused.ok and refused.errorCode == "fortress_city_no_exit",
		"撤退计划不得把轴心单位撤出要塞城")


static func _action(data: Dictionary) -> Dictionary:
	return {"type": DnieperFortress.TYPE_DECLARE, "city": "Kiev", "hex": KIEW_HEX,
		"secondHex": KIEW_SECOND, "fortress": "german"}


static func _prepared(data: Dictionary) -> Dictionary:
	var record := _fortress_record(data)
	var units: Dictionary = record.state.opening.units
	for id: String in (units.keys() as Array).duplicate():
		if str(units[id].get("hex", "")) in [KIEW_HEX, KIEW_SECOND]:
			units.erase(id)
	for id: String in GE_FORTRESS_IDS:
		units.erase(id)
	_place_soviet(record.state, data, "B2.24")
	return record


static func _axis_record(data: Dictionary) -> Dictionary:
	var record := _fortress_record(data)
	record.state.cursor = {"first": "axis", "phasing": "axis", "phase": "movement"}
	return record


static func _fortress_record(data: Dictionary) -> Dictionary:
	var record: Dictionary = DnieperCampaign.create_record(data.opening, 9.0).value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	record.state.groundMovement = {"moved": [], "zocLocks": []}
	return record


static func _place_soviet(state: Dictionary, data: Dictionary, hex: String) -> void:
	state.opening.units["test:soviet"] = _unit(data.opening.units["campaign-setup:1"], hex)


static func _unit(template: Dictionary, hex: String) -> Dictionary:
	var unit: Dictionary = template.duplicate(true)
	unit["hex"] = hex
	unit.erase("reserve")
	unit.erase("mode")
	return unit


static func _has_hedgehog(hedgehogs: Array, hex: String, level: int) -> bool:
	for raw: Variant in hedgehogs:
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex \
				and int((raw as Dictionary).get("level", 0)) == level:
			return true
	return false
