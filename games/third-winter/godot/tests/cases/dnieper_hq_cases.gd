extends RefCounted

## 剧本 01 HQ 投送：投送范围是印刷值且逐面不同（combat 10 / move 7），
## 战略模式的 HQ 不投送（12.3b-C），Kessel HQ 走 selfContained。
## HQ 自身从具象补给站拖取仍受 12.3a 的 5 MP/相邻限制。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperFuel := preload("res://works/third-winter/rules/dnieper_fuel.gd")
const DnieperSupply := preload("res://works/third-winter/rules/dnieper_supply.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"

## Sov HQ 44th Army：combatStats.dropRange 10 / moveStats.dropRange 7。
const HQ := "campaign-setup:661"
const HQ_HEX := "D50.11"
## D51.21 在 combat 面 10 格投送内、move 面 7 格外。
const FAR_UNIT := "campaign-setup:20"
const FAR_HEX := "D51.21"
## HQ 自己 5 MP 内可拖、远处单位只能靠 HQ 投递的具象站。
const THROUGH_DUMP := "D51.15"
## HQ 5 MP 拖不到的具象站。
const OUT_OF_DRAW := "D53.25"
## 直拖够不到、只能经 HQ 投递取油的履带单位与补给站。
const FUEL_UNIT := "campaign-setup:8"
const FUEL_HEX := "D55.25"
const FUEL_DUMP := "D51.15"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 HQ 数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_facts(expect, data)
	_check_network(expect, data)
	_check_fuel(expect, data)
	_check_session(expect, data)


static func _check_facts(expect: Callable, data: Dictionary) -> void:
	var combat := DnieperSupply.facts(data, "soviet")
	var hq: Variant = _hq(combat, HQ)
	expect.call(hq != null and float(hq.get("throwRange", -1.0)) == 10.0,
		"战斗面 HQ 投送 10 格 · 实 %s" % str(hq.get("throwRange") if hq != null else null))
	var moving: Variant = _hq(_facts_with_mode(data, HQ, "move"), HQ)
	expect.call(moving != null and float(moving.get("throwRange", -1.0)) == 7.0,
		"移动面 HQ 投送 7 格 · 实 %s" % str(moving.get("throwRange") if moving != null else null))
	var strat := _facts_with_mode(data, HQ, "strat")
	expect.call(_hq(strat, HQ) == null, "战略模式 HQ 不进入投送清单")
	expect.call(strat.headquarters.size() == 26,
		"战略模式 HQ 清单 26 个 · 实 %d" % strat.headquarters.size())

	var axis := DnieperSupply.facts(data, "axis")
	var kessel: Variant = null
	for row: Dictionary in axis.headquarters:
		if row.get("kessel") == true:
			kessel = row
	expect.call(kessel != null and kessel.get("selfContained") == true,
		"Kessel HQ 标记 selfContained")
	expect.call(kessel != null and float(kessel.get("throwRange", -1.0)) == 2.0,
		"Kessel HQ 保持印刷投送 2 格")


static func _check_network(expect: Callable, data: Dictionary) -> void:
	var net := DnieperSupply.network(data, "soviet")
	expect.call(not net.can_draw(HQ_HEX, OUT_OF_DRAW, "truck"),
		"HQ 5 MP 内拖不到 %s" % OUT_OF_DRAW)
	expect.call(net.can_draw(HQ_HEX, THROUGH_DUMP, "truck"),
		"HQ 5 MP 内可拖 %s" % THROUGH_DUMP)
	expect.call(net.in_throw_range(HQ, FAR_HEX), "战斗面 %s 在 HQ 投送内" % FAR_HEX)
	expect.call(net.can_use_dump_via(HQ, FAR_HEX, THROUGH_DUMP),
		"战斗面 %s 经 HQ 使用 %s" % [FAR_HEX, THROUGH_DUMP])

	var units: Dictionary = (data.opening.units as Dictionary).duplicate(true)
	units[HQ]["mode"] = "move"
	var moving := DnieperSupply.network(data, "soviet", false, units)
	var moving_face: Variant = _hq(DnieperSupply.facts(data, "soviet", units), HQ)
	expect.call(moving_face != null and float(moving_face.get("throwRange", -1.0)) == 7.0,
		"换移动面后投送按 7 格重算")
	expect.call(not moving.in_throw_range(HQ, FAR_HEX), "移动面 %s 不在 7 格投送内" % FAR_HEX)
	expect.call(not moving.can_use_dump_via(HQ, FAR_HEX, THROUGH_DUMP),
		"移动面 %s 不能经 HQ 使用 %s" % [FAR_HEX, THROUGH_DUMP])

	units[HQ]["mode"] = "strat"
	var strat := DnieperSupply.network(data, "soviet", false, units)
	expect.call(not strat.in_throw_range(HQ, HQ_HEX), "战略模式 HQ 连自身格都不投送")


## 12.5c-C：具象站只能付油，但单位可在 HQ 投送范围内经 HQ 取油。
static func _check_fuel(expect: Callable, data: Dictionary) -> void:
	var fresh := _record(data)
	var net := DnieperSupply.network_for(fresh.state, data, "soviet")
	expect.call(not net.can_draw_dump(FUEL_HEX, FUEL_DUMP, "track"),
		"%s 不在 %s 的 5 MP 直拖内" % [FUEL_DUMP, FUEL_HEX])
	var sources := DnieperFuel.sources(fresh.state, data, "soviet", FUEL_UNIT)
	expect.call(_source_has(sources, "dump:%s" % FUEL_DUMP),
		"经 HQ 投递，%s 成为可付油来源" % FUEL_DUMP)
	var before := int(fresh.state.supplyDumps.soviet[FUEL_DUMP])
	var paid: Dictionary = DnieperCampaign.submit(fresh, "soviet",
		{"id": "hq-fuel", "expectedRevision": fresh.revision,
			"action": {"type": "fuel-campaign-unit", "unitId": FUEL_UNIT,
				"sourceKey": "dump:%s" % FUEL_DUMP}}, data)
	expect.call(paid.ok, paid.get("errorMessage", "HQ 投递的具象站可付油"))
	if not paid.ok:
		return
	var after: Dictionary = paid.value.record
	expect.call(int(after.state.supplyDumps.soviet[FUEL_DUMP]) == before - 1,
		"经 HQ 取油从补给堆扣 1T")
	expect.call(after.state.opening.units[FUEL_UNIT].fueled == true, "经 HQ 取油后标记 fueled")
	var view := DnieperView.project(fresh, {"unitId": FUEL_UNIT}, data, "soviet")
	expect.call(_has_fuel_key(view, "dump:%s" % FUEL_DUMP), "侧栏列出经 HQ 投递的补给站")


static func _check_session(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	expect.call(DnieperSupply.network_for(record.state, data, "soviet")
		.in_throw_range(HQ, FAR_HEX), "会话初设 HQ 仍按战斗面投送")
	var switched: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "hq-mode", "expectedRevision": record.revision,
			"action": {"type": "set-campaign-mode", "unitId": HQ, "mode": "move"}}, data)
	expect.call(switched.ok, switched.get("errorMessage", "HQ 可切到移动面"))
	if not switched.ok:
		return
	record = switched.value.record
	expect.call(record.state.opening.units[HQ].mode == "move", "会话记录写入 move 面")
	var net := DnieperSupply.network_for(record.state, data, "soviet")
	expect.call(not net.in_throw_range(HQ, FAR_HEX), "切面后会话投送范围同步收窄")
	expect.call(not net.can_use_dump_via(HQ, FAR_HEX, THROUGH_DUMP),
		"切面后远处单位失去该 HQ 的投递")


static func _source_has(sources: Array, key: String) -> bool:
	for row: Dictionary in sources:
		if str(row.get("key", "")) == key:
			return true
	return false


static func _has_fuel_key(view: Dictionary, key: String) -> bool:
	for row: Dictionary in view.get("actions", []):
		var actions: Array = row.get("actions", [])
		if actions.is_empty():
			continue
		var action: Dictionary = actions[0]
		if str(action.get("type", "")) == "fuel-campaign-unit" and str(action.get("sourceKey", "")) == key:
			return true
	return false


static func _facts_with_mode(data: Dictionary, id: String, mode: String) -> Dictionary:
	var units: Dictionary = (data.opening.units as Dictionary).duplicate(true)
	units[id]["mode"] = mode
	return DnieperSupply.facts(data, "soviet", units)


static func _hq(facts: Dictionary, id: String) -> Variant:
	for row: Dictionary in facts.headquarters:
		if str(row.get("id", "")) == id:
			return row
	return null


static func _record(data: Dictionary) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 9.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "movement"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record
