extends RefCounted

## 剧本 01 重建/合并段收口：未花 PAX/Ally 入账、关闭增援并进入移动突破段。
## 实际重建/合并候选仍待损失与 dead pile 模型；本用例只覆盖空盘收口。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const DnieperRebuild := preload("res://works/third-winter/rules/dnieper_rebuild.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 重建段数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := _record(data, "soviet")
	var banked: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "rebuild-close", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-rebuilds"}}, data)
	expect.call(banked.ok, banked.get("errorMessage", "重建段可关闭"))
	if not banked.ok:
		return
	record = banked.value.record
	expect.call(record.state.reinforcement.stage == "closing", "关闭重建后进入增援收尾")
	expect.call(int(record.state.replacementHoldings.soviet.pax) == 2
		and int(record.state.replacementHoldings.soviet.ally) == 1,
		"未花 2 PAX / 1 Ally 入账")
	expect.call(int(record.state.replacementHoldings.axis.pax) == 0, "不污染对方持有")

	var moved: Dictionary = DnieperCampaign.submit(record, "soviet",
		{"id": "reinforcement-finish", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-reinforcement"}}, data)
	expect.call(moved.ok, moved.get("errorMessage", "增援收尾可关闭"))
	if not moved.ok:
		return
	record = moved.value.record
	expect.call(record.state.cursor.phase == "movement"
		and record.state.cursor.phasing == "soviet"
		and record.state.movementSegment == "breakout",
		"进入苏军移动突破段")
	var view := DnieperView.project(record, {}, data, "soviet")
	expect.call(str(view.get("phase", "")).contains("移动 · 突破"), "视图标签显示移动突破")
	var actions: Array = view.get("actions", [])
	expect.call(actions.size() == 1 and str(actions[0].actions[0].type) == "complete-campaign-breakout",
		"突破段给结束突破入口")
	expect.call((view.get("roster", []) as Array).size() > 0, "移动名册已投影")
	_check_rebuild(expect, data)
	_check_consolidation(expect, data)


## TTW 1.7a / OCS 13.5：Pax 按步、Eq 按 AR、死堆落位、图上缩编原地恢复。
static func _check_rebuild(expect: Callable, data: Dictionary) -> void:
	var state := _rebuild_state(data, "soviet", {"pax": 8})
	var unit_id := _find_unit(data, state, "soviet", "Rifle Div")
	expect.call(unit_id != "", "01 数据包含苏军步兵师")
	if unit_id == "":
		return
	var printed := int(state.opening.units[unit_id].printedSteps)
	expect.call(printed >= 2, "所选步兵师为多步单位")
	_kill(state, unit_id)
	var missing: Dictionary = DnieperRebuild.apply(state, "soviet",
		{"type": "rebuild-campaign-unit", "counterId": unit_id, "point": "pax"}, data)
	expect.call(not missing.ok and str(missing.get("errorCode", "")) == "campaign_rebuild_destination_required",
		"死堆重建必须给落点")

	var rebuilt: Dictionary = DnieperRebuild.apply(state, "soviet",
		{"type": "rebuild-campaign-unit", "counterId": unit_id, "point": "pax",
			"destination": {"kind": "rvgk", "key": "RVGK-1"}}, data)
	expect.call(rebuilt.ok, rebuilt.get("errorMessage", "死堆步兵师可用 Pax 在 RVGK 重建"))
	if not rebuilt.ok:
		return
	var after: Dictionary = rebuilt.value
	var unit: Dictionary = after.opening.units[unit_id]
	expect.call(str(unit.get("rvgkBox", "")) == "RVGK-1" and str(unit.get("hex", "")) == ""
		and int(unit.get("currentRe", 0)) == printed and int(unit.get("stepsLost", -1)) == 0
		and unit.get("deadPile", false) != true and str(unit.get("mode", "")) == "combat",
		"死堆重建落 RVGK 并恢复满编")
	expect.call(int(after.reinforcement.window.replacementSpent.pax) == 2 * printed,
		"步兵师按每步 2 Pax 扣账")

	var poor := _rebuild_state(data, "soviet", {"pax": 1})
	_kill(poor, unit_id)
	var refused: Dictionary = DnieperRebuild.apply(poor, "soviet",
		{"type": "rebuild-campaign-unit", "counterId": unit_id, "point": "pax",
			"destination": {"kind": "rvgk", "key": "RVGK-1"}}, data)
	expect.call(not refused.ok and str(refused.get("errorCode", "")) == "campaign_rebuild_insufficient_points",
		"Pax 不足时拒绝重建")

	var reduced := _rebuild_state(data, "soviet", {"pax": 8})
	var original_hex := str(reduced.opening.units[unit_id].hex)
	reduced.opening.units[unit_id]["stepsLost"] = 1
	reduced.opening.units[unit_id]["currentRe"] = printed - 1
	var in_place: Dictionary = DnieperRebuild.apply(reduced, "soviet",
		{"type": "rebuild-campaign-unit", "counterId": unit_id, "point": "pax", "stepsToRestore": 1}, data)
	expect.call(in_place.ok, in_place.get("errorMessage", "图上缩编可原地恢复一步"))
	if in_place.ok:
		var restored: Dictionary = in_place.value.opening.units[unit_id]
		expect.call(str(restored.get("hex", "")) == original_hex
			and int(restored.get("currentRe", 0)) == printed and int(restored.get("stepsLost", -1)) == 0,
			"缩编恢复不移动、步损归零")
		expect.call(int(in_place.value.reinforcement.window.replacementSpent.pax) == 2,
			"恢复一步步兵扣 2 Pax")
	var misplaced_state := _rebuild_state(data, "soviet", {"pax": 8})
	var misplaced_id := _find_unit(data, misplaced_state, "soviet", "Rifle Div")
	misplaced_state.opening.units[misplaced_id]["stepsLost"] = 1
	misplaced_state.opening.units[misplaced_id]["currentRe"] = printed - 1
	var misplaced: Dictionary = DnieperRebuild.apply(misplaced_state, "soviet",
		{"type": "rebuild-campaign-unit", "counterId": misplaced_id, "point": "pax",
			"destination": {"kind": "rvgk", "key": "RVGK-1"}}, data)
	expect.call(not misplaced.ok and str(misplaced.get("errorCode", "")) == "campaign_rebuild_reduced_in_place",
		"图上缩编不接受落点")

	var eq_data := data.duplicate(true)
	eq_data.view.catalog.rebuild["test:eq-div"] = {
		"printedSteps": 2, "rebuildable": true, "isBreakdown": false, "isAircraft": false,
		"nation": "Sov", "ar": 1, "isGermanTiger": false, "isAlert": false,
		"faceKey": "eq", "special": null, "cost": {"eq": 1}}
	eq_data.opening.units["test:eq-div"] = {
		"side": "soviet", "kind": "land", "definition": "test:eq-div", "hex": "D59.29",
		"printedSteps": 2, "currentRe": 1, "stepsLost": 1, "actionRating": 1, "combat": true}
	var eq_state := _rebuild_state(eq_data, "soviet", {"eq": [1]})
	var eq_reduced: Dictionary = DnieperRebuild.apply(eq_state, "soviet",
		{"type": "rebuild-campaign-unit", "counterId": "test:eq-div", "point": "eq", "eqAr": 1}, eq_data)
	expect.call(not eq_reduced.ok and str(eq_reduced.get("errorCode", "")) == "campaign_rebuild_eq_dead_pile_only",
		"TTW 1.7a：Eq 只从死堆重建，不补图上缩编")

	var cossack := _find_unit(data, _rebuild_state(data, "axis", {}), "axis", "Cos 454")
	expect.call(cossack != "", "01 数据包含哥萨克骑兵团")
	if cossack != "":
		var cossack_state := _rebuild_state(data, "axis", {"pax": 4})
		_kill(cossack_state, cossack)
		var banned: Dictionary = DnieperRebuild.apply(cossack_state, "axis",
			{"type": "rebuild-campaign-unit", "counterId": cossack, "point": "pax",
				"destination": {"kind": "axis-hq", "key": _axis_hq_hex(cossack_state)}}, data)
		expect.call(not banned.ok and str(banned.get("errorCode", "")) == "campaign_rebuild_unit_not_rebuildable",
			"哥萨克骑兵团不可重建（TTW 1.7a）")

	var tiger := _find_unit(data, _rebuild_state(data, "axis", {}), "axis", "Tiger")
	expect.call(tiger != "", "01 数据包含德军虎式单位")
	if tiger != "":
		var tiger_state := _rebuild_state(data, "axis", {"eq": [5]})
		_kill(tiger_state, tiger)
		var tiger_refused: Dictionary = DnieperRebuild.apply(tiger_state, "axis",
			{"type": "rebuild-campaign-unit", "counterId": tiger, "point": "eq", "eqAr": 5,
				"destination": {"kind": "axis-hq", "key": _axis_hq_hex(tiger_state)}}, data)
		expect.call(not tiger_refused.ok and str(tiger_refused.get("errorCode", "")) == "campaign_rebuild_eq_tiger",
			"Eq 不能重建德军虎式")

	var hq_id := _find_kind(state, "soviet", "hq")
	expect.call(hq_id != "", "01 数据包含苏军 HQ")
	if hq_id != "":
		var hq_state := _rebuild_state(data, "soviet", {})
		_kill(hq_state, hq_id)
		hq_state.reinforcement.window["specialReplacements"] = ["hq"]
		var special: Dictionary = DnieperRebuild.apply(hq_state, "soviet",
			{"type": "apply-campaign-special-replacement", "index": 0, "counterId": hq_id,
				"destination": {"kind": "rvgk", "key": "RVGK-2"}}, data)
		expect.call(special.ok, special.get("errorMessage", "HQ 特殊补员可免费重建"))
		if special.ok:
			expect.call((special.value.reinforcement.window.specialReplacements as Array).is_empty()
				and int(special.value.reinforcement.window.replacementSpent.pax) == 0,
				"特殊补员不扣普通点数并消耗结果")
			expect.call(str(special.value.opening.units[hq_id].get("rvgkBox", "")) == "RVGK-2",
				"HQ 特殊补员落 RVGK-2")

	var air_state := _rebuild_state(data, "soviet", {"air": 1})
	var aircraft: Dictionary = {}
	for piece: Variant in air_state.opening.pieces:
		if str((piece as Dictionary).get("side", "")) == "soviet":
			aircraft = piece as Dictionary
			break
	var base_hex := ""
	for base: Dictionary in data.opening.airBases:
		if str(base.get("side", "")) == "soviet":
			base_hex = str(base.get("hex", ""))
			break
	expect.call(not aircraft.is_empty() and base_hex != "", "01 数据包含苏军飞机与机场")
	if not aircraft.is_empty() and base_hex != "":
		aircraft["location"] = {"kind": "dead-pile"}
		aircraft["stepsLost"] = 2
		aircraft["reduced"] = true
		var air_res: Dictionary = DnieperRebuild.apply(air_state, "soviet",
			{"type": "rebuild-campaign-unit", "counterId": str(aircraft.get("id", "")), "point": "air",
				"destination": {"kind": "airbase", "key": base_hex}}, data)
		expect.call(air_res.ok, air_res.get("errorMessage", "Air 点数可在机场重建飞机"))
		if air_res.ok:
			var restored_air: Dictionary = {}
			for piece: Variant in air_res.value.opening.pieces:
				if str((piece as Dictionary).get("id", "")) == str(aircraft.get("id", "")):
					restored_air = piece as Dictionary
					break
			expect.call(str((restored_air.get("location", {}) as Dictionary).get("hex", "")) == base_hex
				and int(restored_air.get("stepsLost", -1)) == 0
				and restored_air.get("reduced", true) == false and restored_air.get("active", false) == true,
				"飞机满步落到机场并激活")
			expect.call(int(air_res.value.reinforcement.window.replacementSpent.air) == 1, "重建飞机扣 1 Air")

	var fake_data := data.duplicate(true)
	fake_data.view.catalog.rebuild["test:breakdown"] = {
		"printedSteps": 1, "rebuildable": true, "isBreakdown": true, "isAircraft": false,
		"nation": "Ru", "ar": 0, "isGermanTiger": false, "isAlert": false,
		"faceKey": "test", "special": null, "cost": null}
	fake_data.opening.units["test:breakdown"] = {
		"side": "soviet", "kind": "land", "definition": "test:breakdown", "hex": "D59.29",
		"printedSteps": 1, "currentRe": 1, "stepsLost": 0, "actionRating": 0, "combat": true}
	var breakdown := _rebuild_state(fake_data, "soviet", {"pax": 4})
	_kill(breakdown, "test:breakdown")
	var pooled: Dictionary = DnieperRebuild.apply(breakdown, "soviet",
		{"type": "rebuild-campaign-unit", "counterId": "test:breakdown", "point": "pax",
			"destination": {"kind": "rvgk", "key": "RVGK-1"}}, fake_data)
	expect.call(not pooled.ok and str(pooled.get("errorCode", "")) == "campaign_rebuild_breakdown_returns_to_pool",
		"拆分单位回池而非重建")


## OCS 13.9-1：同格同印刷面的两个多步单位合并，步数封顶，移除位不产生死堆。
static func _check_consolidation(expect: Callable, data: Dictionary) -> void:
	var state := _rebuild_state(data, "soviet", {})
	var unit_id := _find_unit(data, state, "soviet", "Rifle Div")
	expect.call(unit_id != "", "合并用例找到同型步兵师")
	if unit_id == "":
		return
	var printed := int(state.opening.units[unit_id].printedSteps)
	var hex := str(state.opening.units[unit_id].hex)
	var keep: Dictionary = state.opening.units[unit_id].duplicate(true)
	keep["id"] = "test:keep"
	keep["stepsLost"] = 1
	keep["currentRe"] = printed - 1
	var remove: Dictionary = keep.duplicate(true)
	remove["id"] = "test:remove"
	remove["stepsLost"] = 2
	remove["currentRe"] = 1
	state.opening.units["test:keep"] = keep
	state.opening.units["test:remove"] = remove
	var opts: Variant = DnieperRebuild.options(state, "soviet", data)
	expect.call(opts is Dictionary and not (opts.consolidation.groups as Array).is_empty(),
		"合并选项列出同面同格组")
	var merged: Dictionary = DnieperRebuild.apply(state, "soviet",
		{"type": "consolidate-campaign-units", "keepId": "test:keep", "removeId": "test:remove"}, data)
	expect.call(merged.ok, merged.get("errorMessage", "同格同面多步单位可合并"))
	if merged.ok:
		var kept: Dictionary = merged.value.opening.units["test:keep"]
		expect.call(int(kept.get("currentRe", 0)) == printed and int(kept.get("stepsLost", -1)) == 0,
			"合并后保留单位补足步数")
		expect.call(merged.value.opening.units["test:remove"].get("consolidated", false) == true
			and merged.value.opening.units["test:remove"].get("deadPile", false) != true,
			"移除单位标记合并、不进死堆")
		expect.call(int(merged.value.lastConsolidation.overflowLost) == 0, "未溢出步数")

	var busy := _rebuild_state(data, "soviet", {})
	var full_keep: Dictionary = busy.opening.units[unit_id].duplicate(true)
	full_keep["stepsLost"] = 0
	full_keep["currentRe"] = printed
	busy.opening.units["test:full-keep"] = full_keep.duplicate(true)
	busy.opening.units["test:full-remove"] = full_keep.duplicate(true)
	var overflow: Dictionary = DnieperRebuild.apply(busy, "soviet",
		{"type": "consolidate-campaign-units", "keepId": "test:full-keep", "removeId": "test:full-remove"}, data)
	expect.call(overflow.ok and int(overflow.value.lastConsolidation.overflowLost) == printed,
		"满编合并的超出步数直接丢失")

	var elsewhere := _rebuild_state(data, "soviet", {})
	elsewhere.opening.units["test:here"] = keep.duplicate(true)
	var away: Dictionary = keep.duplicate(true)
	away["id"] = "test:away"
	away["stepsLost"] = 1
	away["currentRe"] = printed - 1
	away["hex"] = "D59.30" if hex != "D59.30" else "D59.29"
	elsewhere.opening.units["test:away"] = away
	var apart: Dictionary = DnieperRebuild.apply(elsewhere, "soviet",
		{"type": "consolidate-campaign-units", "keepId": "test:here", "removeId": "test:away"}, data)
	expect.call(not apart.ok and str(apart.get("errorCode", "")) == "campaign_consolidation_different_location",
		"不同格不能合并")

	var dg := _rebuild_state(data, "soviet", {})
	var dg_remove: Dictionary = keep.duplicate(true)
	dg_remove["disorganized"] = true
	dg.opening.units["test:dg-keep"] = keep.duplicate(true)
	dg.opening.units["test:dg-remove"] = dg_remove
	var disordered: Dictionary = DnieperRebuild.apply(dg, "soviet",
		{"type": "consolidate-campaign-units", "keepId": "test:dg-keep", "removeId": "test:dg-remove"}, data)
	expect.call(not disordered.ok and str(disordered.get("errorCode", "")) == "campaign_consolidation_disorganized",
		"DG 单位不能合并")

	var low := _rebuild_state(data, "soviet", {})
	var low_remove: Dictionary = keep.duplicate(true)
	low_remove["internalStocks"] = "low"
	low.opening.units["test:low-keep"] = keep.duplicate(true)
	low.opening.units["test:low-remove"] = low_remove
	var stocked: Dictionary = DnieperRebuild.apply(low, "soviet",
		{"type": "consolidate-campaign-units", "keepId": "test:low-keep", "removeId": "test:low-remove"}, data)
	expect.call(not stocked.ok and str(stocked.get("errorCode", "")) == "campaign_consolidation_internal_stocks",
		"储备低下/耗尽的单位不能合并")

	var boxed := _rebuild_state(data, "soviet", {})
	var box_remove: Dictionary = keep.duplicate(true)
	box_remove["rvgkBox"] = "RVGK-1"
	box_remove["hex"] = ""
	boxed.opening.units["test:box-keep"] = keep.duplicate(true)
	boxed.opening.units["test:box-remove"] = box_remove
	var forbidden: Dictionary = DnieperRebuild.apply(boxed, "soviet",
		{"type": "consolidate-campaign-units", "keepId": "test:box-keep", "removeId": "test:box-remove"}, data)
	expect.call(not forbidden.ok and str(forbidden.get("errorCode", "")) == "campaign_consolidation_rvgk",
		"RVGK 盒内不能合并")

	expect.call(DnieperRebuild.options(state, "axis", data) == null, "非行动方没有合并选项")


static func _rebuild_state(data: Dictionary, side: String, award: Dictionary) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 11.0)
	var state: Dictionary = created.value.state
	state.cursor = {"first": "soviet", "phasing": side, "phase": "reinforcement"}
	var composed := {"pax": 0, "air": 0, "eq": [], "ally": 0, "special": false}
	for key: Variant in award:
		composed[key] = award[key]
	state.reinforcement = {"stage": "ordinary", "window": {"settledOrders": [],
		"segment": "rebuild-consolidate", "rolls": [], "replacementAward": composed,
		"replacementSpent": {"pax": 0, "air": 0, "eq": [], "ally": 0}}}
	return state


static func _kill(state: Dictionary, unit_id: String) -> void:
	var unit: Dictionary = state.opening.units[unit_id]
	unit["deadPile"] = true
	unit["hex"] = ""
	unit["currentRe"] = 0
	unit["stepsLost"] = int(unit.get("printedSteps", 1))
	unit.erase("rvgkBox")


static func _find_unit(data: Dictionary, state: Dictionary, side: String, needle: String) -> String:
	for raw_id: Variant in state.opening.units:
		var unit: Dictionary = state.opening.units[raw_id]
		if str(unit.get("side", "")) != side or str(unit.get("hex", "")) == "":
			continue
		var definition: Dictionary = data.view.catalog.definitions.get(str(unit.get("definition", "")), {})
		if str(definition.get("name", "")).contains(needle):
			return str(raw_id)
	return ""


static func _find_kind(state: Dictionary, side: String, kind: String) -> String:
	for raw_id: Variant in state.opening.units:
		var unit: Dictionary = state.opening.units[raw_id]
		if str(unit.get("side", "")) == side and str(unit.get("kind", "")) == kind \
				and str(unit.get("hex", "")) != "":
			return str(raw_id)
	return ""


static func _axis_hq_hex(state: Dictionary) -> String:
	for raw_id: Variant in state.opening.units:
		var unit: Dictionary = state.opening.units[raw_id]
		if str(unit.get("side", "")) == "axis" and str(unit.get("kind", "")) == "hq" \
				and str(unit.get("hex", "")) != "" and not str(unit.get("hqKind", "")) == "kessel":
			return str(unit.hex)
	return ""


static func _record(data: Dictionary, side: String) -> Dictionary:
	var created := DnieperCampaign.create_record(data.opening, 9.0)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": side, "phase": "reinforcement"}
	record.state.reinforcement = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": "rebuild-consolidate",
			"replacementAward": {"pax": 2, "eq": [4], "air": 1, "ally": 1, "special": true},
			"specialReplacements": ["hq"], "rolls": []}}
	return record
