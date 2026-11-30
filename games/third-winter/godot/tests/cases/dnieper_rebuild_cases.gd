extends RefCounted

## 剧本 01 重建／整编的规则、会话动作、余额与增援阶段交接。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const DnieperRebuild := preload("res://works/third-winter/rules/dnieper_rebuild.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const ReplacementBank := preload("res://works/third-winter/rules/dnieper_replacement_bank.gd")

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
	expect.call(int(record.state.campaign.replacementPools.soviet.pax) == 2
		and int(record.state.campaign.replacementPools.soviet.allyPax) == 1,
		"未花 2 PAX / 1 Ally 入账")
	expect.call(int(record.state.campaign.replacementPools.axis.pax) == 0, "不污染对方持有")
	var retried := DnieperCampaign.submit(record, "soviet",
		{"id": "rebuild-close", "expectedRevision": 0,
			"action": {"type": "complete-campaign-rebuilds"}}, data)
	expect.call(retried.ok and retried.value.duplicate and retried.value.record == record,
		"关闭段的同 ID 重试返回原回执，余额只结转一次")
	var repeated := DnieperCampaign.submit(record, "soviet",
		{"id": "rebuild-close-again", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-rebuilds"}}, data)
	expect.call(not repeated.ok, "已关闭的重建段拒绝新关闭命令")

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
	_check_wired_window(expect, data)
	_check_hq_recovery(expect, data)
	_check_mixed_payment(expect, data)


static func _check_wired_window(expect: Callable, data: Dictionary) -> void:
	var record := _record(data, "soviet")
	var state: Dictionary = record.state
	var id := _find_unit(data, state, "soviet", "Rifle Div")
	if id == "":
		expect.call(false, "重建会话找到苏军步兵师")
		return
	var unit: Dictionary = state.opening.units[id]
	var hex := str(unit.hex)
	unit.stepsLost = 1
	unit.currentRe = int(unit.printedSteps) - 1
	state.replacementHoldings.soviet.pax = 5
	state.reinforcement.window.replacementAward.pax = 1
	var opened := LocalSession.resume(data, record)
	var session: RefCounted = opened.value
	var wrong: Dictionary = session.project("axis")
	expect.call(wrong.rebuild == null and wrong.roster.is_empty() and wrong.actions.is_empty(),
		"非行动方看不到重建库存与动作")
	var before: Dictionary = session.state().duplicate(true)
	var bad: Dictionary = session.dispatch({"kind": "command", "seat": "axis",
		"action": {"type": "rebuild-campaign-unit", "counterId": id, "point": "pax"}})
	expect.call(not bad.ok and session.state() == before and session.revision() == 0,
		"错方命令拒绝并保留盘面、余额与骰序")
	var selected: Dictionary = session.dispatch({"kind": "select-unit", "unitId": id})
	expect.call(selected.ok, "侧栏可选图上缩编单位")
	if not selected.ok:
		return
	var key := ""
	for row: Dictionary in selected.value.actions:
		if row.actions[0].type == "rebuild-campaign-unit":
			key = str(row.key)
			break
	expect.call(key != "", "正常视图展示可支付的一步恢复")
	if key == "":
		return
	var applied: Dictionary = session.dispatch({"kind": "apply", "key": key, "revision": 0})
	expect.call(applied.ok, applied.get("errorMessage", "从侧栏提交恢复命令"))
	if not applied.ok:
		return
	var rebuilt: Dictionary = session.state().opening.units[id]
	expect.call(rebuilt.hex == hex and rebuilt.stepsLost == 0 and session.revision() == 1,
		"正常入口原地恢复，推进一次修订")
	var closed: Dictionary = session.dispatch({"kind": "apply", "key": "action:1:rebuild-close", "revision": 1})
	expect.call(closed.ok, closed.get("errorMessage", "从侧栏关闭重建段"))
	if closed.ok:
		var after: Dictionary = session.state()
		var window: Dictionary = after.reinforcement.window
		var balance := ReplacementBank.available(after, "soviet")
		expect.call(balance.pax == 4 and balance.ally == 1 and not after.has("replacementHoldings"),
			"旧档转到统一点数行，往期 Pax 支用正确入账，Ally 保留")
		expect.call(window.replacementAward == null and window.specialReplacements.is_empty()
			and balance.eq.is_empty() and balance.air == 0
			and ReplacementBank.special_results(after, "soviet").is_empty(), "关窗清理 Eq、Air 及非留存特殊补员")


static func _check_hq_recovery(expect: Callable, data: Dictionary) -> void:
	var record := _record(data, "axis")
	var state: Dictionary = record.state
	var id := _find_unit(data, state, "axis", "Ge HQ 8 Army")
	var other := _find_unit(data, state, "axis", "Ge HQ 6 Army")
	expect.call(id != "" and other != "", "01 数据包含两个轴心集团军 HQ")
	if id == "" or other == "":
		return
	var destination := str(state.opening.units[other].hex)
	_kill(state, id)
	state.hqRecoveries = [{"id": id, "kind": "army", "result": "free-rebuild", "availableTurn": 2}]
	var command := {"id": "hq-free", "expectedRevision": 0,
		"action": {"type": "place-campaign-hq-recovery", "recoveryId": id, "hex": destination}}
	var early := DnieperCampaign.submit(record, "axis", command, data)
	expect.call(not early.ok, "免费回收拒绝未到期 HQ")
	state.turn = 2
	var result := DnieperCampaign.submit(record, "axis", command, data)
	expect.call(result.ok, result.get("errorMessage", "总部可在下一轴心增援段免费回收"))
	if result.ok:
		var after: Dictionary = result.value.record.state
		expect.call(after.opening.units[id].hex == destination and after.opening.units[id].currentRe == 1
			and after.hqRecoveries.is_empty() and after.reinforcement.window == state.reinforcement.window,
			"HQ 满步回图，消费恢复记录且不占补员点")


static func _check_mixed_payment(expect: Callable, data: Dictionary) -> void:
	var record := _record(data, "soviet")
	var state: Dictionary = record.state
	var id := _find_unit(data, state, "soviet", "Mech Bde")
	expect.call(id != "", "找到苏军机械化步兵旅组合成本行")
	if id == "":
		return
	_kill(state, id)
	var award: Dictionary = state.reinforcement.window.replacementAward
	award.eq = [5]
	award.pax = 0
	var action := {"type": "rebuild-campaign-unit", "counterId": id, "point": "eq", "eqAr": 5,
		"destination": {"kind": "rvgk", "key": "RVGK-1"}}
	var command := {"id": "rebuild-mixed", "expectedRevision": 0, "action": action}
	var incomplete := DnieperCampaign.submit(record, "soviet", command, data)
	expect.call(not incomplete.ok and incomplete.errorCode == "campaign_rebuild_insufficient_points"
		and ReplacementBank.available(state, "soviet").eq == [5], "缺 Pax 时拒绝，Eq 保留")
	award.pax = 1
	var view := DnieperView.project(record, {"unitId": id}, data, "soviet")
	var costs_shown := false
	for row: Dictionary in view.actions:
		if str(row.label).contains("Eq AR5 + 1 Pax"):
			costs_shown = true
	expect.call(costs_shown, "组合重建在视图同时显示 Eq 与 Pax")
	action.point = "pax"
	var pax_only := DnieperCampaign.submit(record, "soviet", command, data)
	expect.call(not pax_only.ok and pax_only.errorCode == "campaign_rebuild_mixed_payment",
		"拒绝只支付 Pax")
	action.point = "eq"
	var restored := DnieperCampaign.submit(record, "soviet", command, data)
	expect.call(restored.ok, restored.get("errorMessage", "组合成本允许重建"))
	if restored.ok:
		var after: Dictionary = restored.value.record.state
		var balance := ReplacementBank.available(after, "soviet")
		expect.call(balance.pax == 0 and balance.eq.is_empty() and after.opening.units[id].rvgkBox == "RVGK-1",
			"同一命令扣除两种点数并完成落位")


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
	expect.call(ReplacementBank.available(after, "soviet").pax == 8 - 2 * printed,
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
		expect.call(ReplacementBank.available(in_place.value, "soviet").pax == 6,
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
		ReplacementBank.credit_special(hq_state, "soviet", ["hq"])
		var special: Dictionary = DnieperRebuild.apply(hq_state, "soviet",
			{"type": "apply-campaign-special-replacement", "index": 0, "counterId": hq_id,
				"destination": {"kind": "rvgk", "key": "RVGK-2"}}, data)
		expect.call(special.ok, special.get("errorMessage", "HQ 特殊补员可免费重建"))
		if special.ok:
			expect.call(ReplacementBank.special_results(special.value, "soviet").is_empty()
				and ReplacementBank.available(special.value, "soviet").pax == 0,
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
			expect.call(ReplacementBank.available(air_res.value, "soviet").air == 0, "重建飞机扣 1 Air")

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
		"segment": "rebuild-consolidate", "rolls": []}}
	ReplacementBank.credit(state, side, composed)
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
	record.state.erase("campaign")
	record.state["replacementHoldings"] = {"soviet": {"pax": 0, "ally": 0}, "axis": {"pax": 0, "ally": 0}}
	record.state.cursor = {"first": "soviet", "phasing": side, "phase": "reinforcement"}
	record.state.reinforcement = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": "rebuild-consolidate",
			"replacementAward": {"pax": 2, "eq": [4], "air": 1, "ally": 1, "special": true},
			"specialReplacements": ["hq"], "rolls": []}}
	return record
