extends RefCounted

## 剧本 01「第聂伯河战役」的原生盘面投影：初设盘面 + 预回合 + 增援日程 + 突破/移动入口。
## 战役图用 A–D 合版扫描图与资料库实测格心，与 S08 的印刷网格分开。
## 战斗及之后的阶段仍未迁移，因此那些阶段只投影、不给操作。

const ScorpionView := preload("res://scripts/view/scorpion_view.gd")
const CampaignLayout := preload("res://scripts/view/campaign_layout.gd")
const DnieperReinforcement := preload("res://works/third-winter/rules/dnieper_reinforcement.gd")
const DnieperSetup := preload("res://works/third-winter/rules/dnieper_setup.gd")
const Losses := preload("res://works/third-winter/rules/dnieper_combat_losses.gd")
const DnieperSupplyPhase := preload("res://works/third-winter/rules/dnieper_supply_phase.gd")
const DnieperFuel := preload("res://works/third-winter/rules/dnieper_fuel.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperSupplyStage := preload("res://works/third-winter/rules/dnieper_supply_stage.gd")
const DnieperRebuild := preload("res://works/third-winter/rules/dnieper_rebuild.gd")
const RebuildView := preload("res://scripts/view/dnieper_rebuild_view.gd")
const Reserve := preload("res://works/third-winter/rules/dnieper_reserve.gd")
const FrontBarrage := preload("res://works/third-winter/rules/dnieper_front_barrage.gd")
const DnieperMenu := preload("res://scripts/view/dnieper_menu.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


static func project(record: Dictionary, selection: Dictionary, data: Dictionary, viewer: String) -> Dictionary:
	var state: Dictionary = record.state
	var table: Dictionary = data.view.get("hexLayout", {})
	var layout := func(hex: String) -> Dictionary: return CampaignLayout.layout(table, hex)
	var stacks: Array = ScorpionView.map_stacks(state, data, layout)
	var frame := {
		"trackers": [], "inventories": [], "aidCounters": [], "auxiliaryCards": [],
		"mapStacks": stacks, "selectedUnits": [], "targets": [], "route": [],
	}
	var front_barrage := FrontBarrage.active(state)
	if not front_barrage.is_empty():
		if viewer == "soviet":
			frame.selectedUnits = selection.get("frontBatteries", [])
		var center := str(front_barrage.center)
		frame["frontBarrageCenter"] = layout.call(center)
		var neighbors: Dictionary = data.view.get("mapGraph", {}).get("neighbors", {})
		for hex: String in neighbors.get(center, []):
			var position: Dictionary = layout.call(hex)
			if not position.is_empty() and hex not in front_barrage.targets:
				frame.targets.append(position)
	var selected: Variant = selection.get("hex")
	if selected is String and not str(selected).is_empty():
		var placement: Dictionary = layout.call(str(selected))
		if not placement.is_empty():
			var marked := placement.duplicate()
			marked["hex"] = str(selected)
			frame.selectedHex = marked
	var scenario: Dictionary = data.view.get("scenario", {})
	var cursor: Dictionary = state.get("cursor", {})
	var turn := int(state.get("turn", 1))
	var date := str(state.get("when", {}).get("date", ""))
	var label := _phase_label(cursor, state)
	var rebuild: Variant = DnieperRebuild.options(state, viewer, data)
	var roster := RebuildView.roster(rebuild, state, data) if rebuild is Dictionary else _roster(state, data, viewer)
	var unit_id := str(selection.get("unitId", ""))
	var selected_hex := str(selection.get("hex", ""))
	var stack := []
	if selected_hex != "":
		for row: Dictionary in roster:
			if str(row.get("hex", "")) == selected_hex:
				stack.append(row)
	var actions := _actions(record, data, selection, viewer, rebuild)
	actions.append_array(_front_assignments(state, data, viewer, unit_id, int(record.revision)))
	return {
		"protocolVersion": 1, "revision": int(record.revision), "actor": viewer,
		"headline": "%s · 第 %d 回合 · %s · %s" % [str(scenario.get("title", "第聂伯河战役")), turn, date, label],
		"phase": label, "phaseId": _phase_id(cursor),
		"roster": roster, "stack": stack, "stacking": [], "unitId": unit_id if unit_id != "" else null,
		"unitIds": [unit_id] if unit_id != "" else [], "hex": selected_hex if selected_hex != "" else null,
		"route": [],
		"actions": actions, "menu": [],
		"ended": cursor.get("phase") == "ended", "victory": state.get("victory"),
		"rebuild": rebuild,
		"reserveMarkers": Reserve.balance(state.get("opening", {}).get("units", {}), data),
		"frontBarrageMarkers": FrontBarrage.markers(state, data) if FrontBarrage.window_open(state, viewer) else [],
		"frontBarrage": front_barrage,
		"transportStock": [], "breakdownStock": [], "frame": frame,
	}


## 移动段只投影本方地面战斗算子；机械化单位付油后才能离开出发格。
static func _roster(state: Dictionary, data: Dictionary, viewer: String) -> Array:
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	var assigning := FrontBarrage.assignment_window(state, viewer)
	if phase == "setup":
		var done: Dictionary = state.get("setup", {}).get("done", {})
		if bool(done.get(viewer, false)):
			return []
	elif phase in ["movement", "reaction", "combat", "exploitation"]:
		if DnieperMovement.acting_side(cursor) != viewer:
			return []
	elif not assigning:
		return []
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var moved := {}
	var progress: Variant = state.get("groundMovement")
	if progress is Dictionary:
		for id: Variant in (progress as Dictionary).get("moved", []):
			moved[str(id)] = true
	var rows := []
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		# 初设是双方各自放置预备，名册同时给出两阵营；进入回合循环后只投影本方。
		if phase != "setup" and str(unit.get("side", "")) != viewer:
			continue
		if assigning and not FrontBarrage.is_army_hq(unit):
			continue
		if unit.get("combat") != true or str(unit.get("kind", "")) not in ["land", "hq"] \
				or str(unit.get("hex", "")) == "":
			continue
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		var profile := DnieperMovement.movement_profile(unit, data)
		var strategic: bool = unit.get("mode") == "strat"
		var label := str(definition.get("name", id))
		if assigning:
			var front := FrontBarrage.assignment_of(state, id)
			if front > 0:
				label += " · 第 %d 方面军" % front
		rows.append({
			"id": id, "unitId": id, "label": label,
			"hex": str(unit.get("hex", "")), "kind": str(unit.get("kind", "")),
			"side": str(unit.get("side", viewer)), "strength": 0 if strategic else unit.get("strength"),
			"actionRating": 0 if strategic else unit.get("actionRating"),
			"mobility": str(profile.get("mobility", "leg")), "allowance": profile.get("allowance"),
			"mode": str(profile.get("mode", "combat")),
			"fueled": unit.get("fueled") == true, "moved": moved.has(id),
			"reserve": unit.has("reserve"), "released": unit.get("released", false) == true,
		})
	return rows


static func _phase_id(cursor: Dictionary) -> String:
	var phase := str(cursor.get("phase", ""))
	if phase == "pre-turn":
		return "%s/%s" % [phase, str(cursor.get("segment", ""))]
	return phase


static func _phase_label(cursor: Dictionary, state: Dictionary) -> String:
	var phase := str(cursor.get("phase", "opening"))
	if phase == "setup":
		return "初设 · 预备放置"
	if phase == "pre-turn":
		if str(cursor.get("segment", "")) == "weather":
			return "预回合 · 天气"
		if str(cursor.get("segment", "")) == "initiative":
			return "预回合 · 先手"
		if cursor.has("event"):
			return "预回合 · 事件待结算"
		return "预回合 · 随机事件"
	if phase == "aircraft-refit":
		return "飞机整备"
	if phase == "reinforcement":
		var stage := str(state.get("reinforcement", {}).get("stage", "opening"))
		var names := {"opening": "开局", "ordinary": "常规", "closing": "收尾"}
		var label := "增援 · %s" % str(names.get(stage, stage))
		if stage == "ordinary":
			var segments := {"scheduled": "日程", "supply": "补给", "variable-replacements": "补员",
				"rebuild-consolidate": "重建/合并"}
			var segment := str(state.get("reinforcement", {}).get("window", {}).get("segment", ""))
			label = "%s · %s" % [label, str(segments.get(segment, segment))]
		return label
	if phase == "ended":
		return "对局结束"
	if phase == "reaction":
		if str(state.get("lateTurnSegment", "")) == "shooting":
			return "反应 · 炮击"
		return "反应 · 移动"
	if phase == "combat":
		if str(state.get("lateTurnSegment", "")) == "ground-combat":
			return "战斗 · 地面"
		return "战斗 · 炮击" if str(state.get("lateTurnSegment", "")) == "shooting" else "战斗"
	if phase == "exploitation":
		if str(state.get("lateTurnSegment", "")) == "ground-combat":
			return "进击 · 地面"
		return "进击 · 炮击" if str(state.get("lateTurnSegment", "")) == "shooting" else "进击 · 移动"
	if phase == "cleanup":
		return "清整"
	if phase == "movement":
		if str(state.get("movementSegment", "")) == "breakout":
			return "移动 · 突破"
		if str(state.get("movementSegment", "")) == "barrage":
			return "移动 · 炮击准备"
		return "移动"
	return phase


static func _actions(record: Dictionary, data: Dictionary, selection: Dictionary = {},
		viewer: String = "", rebuild: Variant = null) -> Array:
	var revision := int(record.get("revision", 0))
	var state: Dictionary = record.state
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	if phase == "setup":
		var rows := []
		var unit_id := str(selection.get("unitId", ""))
		if unit_id != "":
			var units: Dictionary = state.get("opening", {}).get("units", {})
			var unit: Dictionary = units.get(unit_id, {})
			var side := str(unit.get("side", ""))
			var done: Dictionary = state.get("setup", {}).get("done", {})
			if side in ["axis", "soviet"] and not bool(done.get(side, false)):
				var checked := DnieperSetup.reserve_check(state, side, unit_id, data)
				if bool(checked.get("ok", false)):
					if unit.has("reserve"):
						rows.append({"key": "action:%d:reserve-unmark" % revision, "label": "取消预备",
							"actions": [{"type": "unmark-campaign-reserve", "unitId": unit_id, "side": side}]})
					else:
						rows.append({"key": "action:%d:reserve-mark" % revision, "label": "标为预备（5.7）",
							"actions": [{"type": "mark-campaign-reserve", "unitId": unit_id, "side": side}]})
		var done_map: Dictionary = state.get("setup", {}).get("done", {})
		for side: String in ["soviet", "axis"]:
			if bool(done_map.get(side, false)):
				continue
			var used := DnieperSetup.reserve_hexes(state.get("opening", {}).get("units", {}), side).size()
			var limit := DnieperSetup.marker_limit(data, side)
			rows.append({"key": "action:%d:setup-%s" % [revision, side],
				"label": "结束%s初设（预备 %d/%d）" % ["苏军" if side == "soviet" else "轴心", used, limit],
				"actions": [{"type": "complete-campaign-setup", "side": side}]})
		return rows
	if phase == "pre-turn" and str(cursor.get("segment", "")) == "weather":
		return [{"key": "action:%d:weather" % revision, "label": "确定天气（1.4b）",
			"actions": [{"type": "determine-campaign-weather"}]}]
	if phase == "pre-turn" and str(cursor.get("segment", "")) == "random-event" and not cursor.has("event"):
		return [{"key": "action:%d:event" % revision, "label": "掷随机事件（1.9）",
			"actions": [{"type": "roll-campaign-event"}]}]
	if phase == "pre-turn" and str(cursor.get("segment", "")) == "random-event" and cursor.has("event"):
		var event: Dictionary = cursor.event
		var table_name := "普通" if str(event.get("table", "")) == "common" else "稀有"
		return [{"key": "action:%d:event-resolve" % revision,
			"label": "结算随机事件（%s %d）" % [table_name, int(event.get("code", 0))],
			"actions": [{"type": "resolve-campaign-event"}]}]
	if phase == "pre-turn" and str(cursor.get("segment", "")) == "initiative":
		var pending: Variant = state.get("initiativePending")
		if pending is Dictionary:
			if viewer != str((pending as Dictionary).get("winner", "")):
				return []
			return [
				{"key": "action:%d:initiative-first" % revision, "label": "选为先手",
					"actions": [{"type": "elect-campaign-initiative", "choice": "first"}]},
				{"key": "action:%d:initiative-second" % revision, "label": "选为后手",
					"actions": [{"type": "elect-campaign-initiative", "choice": "second"}]}]
		return [{"key": "action:%d:initiative" % revision, "label": "掷先手（2d6）",
			"actions": [{"type": "roll-campaign-initiative"}]}]
	if phase == "aircraft-refit":
		return [{"key": "action:%d:refit" % revision, "label": "完成飞机整备（2.2）",
			"actions": [{"type": "complete-campaign-refit"}]}]
	if phase == "reinforcement" and str(record.state.get("reinforcement", {}).get("stage", "")) == "opening":
		return [{"key": "action:%d:reinforcement-opening" % revision, "label": "完成增援开局（1.7）",
			"actions": [{"type": "complete-campaign-reinforcement-opening"}]}]
	if phase == "reinforcement" and str(state.get("reinforcement", {}).get("stage", "")) == "ordinary" \
			and str(state.get("reinforcement", {}).get("window", {}).get("segment", "")) == "scheduled":
		var side := str(cursor.get("phasing", ""))
		var progress := DnieperReinforcement.progress(state, data, side)
		var rows := []
		for entry: Dictionary in progress:
			if str(entry.get("status", "")) != "ready":
				continue
			var order_id := str(entry.get("id", ""))
			rows.append({"key": "action:%d:reinforcement:%s" % [revision, order_id],
				"label": "放置增援 · %s" % str(entry.get("ref", order_id)),
				"actions": [{"type": "begin-reinforcement-placement", "orderId": order_id}]})
		if rows.is_empty() and DnieperReinforcement.outstanding(progress).is_empty():
			rows.append({"key": "action:%d:reinforcement-close" % revision,
				"label": "完成增援日程（1.7）",
				"actions": [{"type": "complete-scheduled-reinforcements"}]})
		return rows
	if phase == "reinforcement" and str(state.get("reinforcement", {}).get("stage", "")) == "ordinary" \
			and str(state.get("reinforcement", {}).get("window", {}).get("segment", "")) == "supply":
		var side := str(cursor.get("phasing", ""))
		var award: Variant = state.get("reinforcement", {}).get("window", {}).get("supplyAward")
		if award == null and DnieperCampaign.first_turn_skip(data, state, "supply"):
			return [{"key": "action:%d:supply-skip" % revision, "label": "按剧本 2 跳过补给表（SP 已就位）",
				"actions": [{"type": DnieperCampaign.SKIP_SUPPLY}]}]
		if award == null:
			return [{"key": "action:%d:supply-roll" % revision, "label": "掷补给表（1.7c）",
				"actions": [{"type": "roll-campaign-supply"}]}]
		if award is Dictionary and str((award as Dictionary).get("status", "")) == "awaiting-placement":
			var placements := DnieperSupplyPhase.default_placements(state, data, side)
			if not placements.is_empty():
				return [{"key": "action:%d:supply-place" % revision, "label": "按配额放置补给（1.7c）",
					"actions": [{"type": "place-campaign-supply", "placements": placements}]}]
		return []
	if phase == "reinforcement" and str(state.get("reinforcement", {}).get("stage", "")) == "ordinary" \
			and str(state.get("reinforcement", {}).get("window", {}).get("segment", "")) == "variable-replacements":
		var window: Dictionary = state.get("reinforcement", {}).get("window", {})
		var award: Variant = window.get("replacementAward")
		if award == null and DnieperCampaign.first_turn_skip(data, state, "replacements"):
			return [{"key": "action:%d:replacement-skip" % revision, "label": "按剧本 2 跳过补员表",
				"actions": [{"type": DnieperCampaign.SKIP_REPLACEMENTS}]}]
		if award == null:
			return [{"key": "action:%d:replacement-roll" % revision, "label": "掷补员表（1.7a）",
				"actions": [{"type": "roll-campaign-replacements"}]}]
		if award is Dictionary and bool((award as Dictionary).get("special", false)) \
				and (window.get("specialReplacements", []) as Array).is_empty():
			return [{"key": "action:%d:special-replacement-roll" % revision, "label": "掷特殊补员（1.7b）",
				"actions": [{"type": "roll-campaign-special-replacement"}]}]
		return []
	if rebuild is Dictionary:
		var choices := RebuildView.actions(rebuild, state, data, str(selection.get("unitId", "")), revision)
		choices.append({"key": "action:%d:rebuild-close" % revision, "label": "完成重建／整编",
			"actions": [{"type": "complete-campaign-rebuilds"}]})
		return choices
	if phase == "reinforcement" and str(state.get("reinforcement", {}).get("stage", "")) == "closing":
		return [{"key": "action:%d:reinforcement-finish" % revision, "label": "结束增援阶段",
			"actions": [{"type": "complete-campaign-reinforcement"}]}]
	if phase == "supply":
		var stage := DnieperSupplyStage.view(state, data, str(cursor.get("phasing", "")))
		var supply_rows := []
		match str(stage.get("segment", "")):
			"stock-recovery":
				supply_rows.append({"key": "action:%d:supply-recovery-close" % revision,
					"label": "完成内部补给恢复（12.6）",
					"actions": [{"type": "complete-campaign-stock-recovery"}]})
			"trace-and-feeding":
				for entry: Dictionary in stage.get("pending", []):
					supply_rows.append({"key": "action:%d:trace-%s" % [revision, str(entry.formation)],
						"label": "选定编队 trace 锚点：%s → %s" % [str(entry.formation), str(entry.anchor)],
						"actions": [{"type": "choose-campaign-formation-trace",
							"formation": str(entry.formation), "anchor": str(entry.anchor)}]})
				if (stage.get("pending", []) as Array).is_empty() and not bool(stage.get("checked", false)):
					supply_rows.append({"key": "action:%d:supply-attrition-check" % revision,
						"label": "检查缺补给损耗（12.8）",
						"actions": [{"type": "check-campaign-attrition"}]})
			"attrition":
				var window_value: Variant = state.get("supplyPhase")
				var stacks: Array = (window_value as Dictionary).get("attrition", []) if window_value is Dictionary else []
				for item: Dictionary in stacks:
					if item.get("assigned") == true:
						continue
					var due := int(item.get("losses", 0))
					for raw: Variant in item.get("units", []):
						var id := str(raw)
						var unit: Dictionary = state.get("opening", {}).get("units", {}).get(id, {})
						if Losses.remaining(unit) < due:
							continue
						supply_rows.append({"key": "action:%d:attrition-%s" % [revision, id],
							"label": "损耗：%s" % str(unit.get("label", id)),
							"actions": [{"type": "assign-campaign-attrition", "hex": str(item.get("hex", "")),
								"allocation": [{"unitId": id, "steps": due}]}]})
					break
			_:
				pass
		return supply_rows
	if phase == "movement":
		var pending: Variant = state.get("barrage")
		if pending is Dictionary and pending.get("kind") == "front":
			return DnieperMenu.build(state, {}, data, viewer, str(pending.target), "", revision) \
				if pending.get("defender") == viewer else []
		if viewer != str(cursor.get("phasing", "")):
			return []
		var rows := _mode_actions(state, data, str(cursor.get("phasing", "")), selection, revision)
		rows.append_array(_fuel_actions(state, data, str(cursor.get("phasing", "")), selection, revision))
		if str(state.get("movementSegment", "")) == "movement":
			var stack := _stack_action(state, data, str(cursor.get("phasing", "")), selection, revision)
			if not stack.is_empty():
				rows.append(stack)
		if str(state.get("movementSegment", "")) == "breakout":
			rows.append({"key": "action:%d:breakout-close" % revision, "label": "结束突破段（6.0）",
				"actions": [{"type": "complete-campaign-breakout"}]})
		elif str(state.get("movementSegment", "")) == "movement":
			rows.append({"key": "action:%d:movement-close" % revision, "label": "结束移动段（6.0）",
				"actions": [{"type": "complete-campaign-ground-movement"}]})
		elif str(state.get("movementSegment", "")) == "barrage":
			var active := FrontBarrage.active(state)
			if active.is_empty():
				rows.append({"key": "action:%d:phase-close" % revision, "label": "结束移动阶段（进入补给）",
					"actions": [{"type": "complete-campaign-movement-phase"}]})
			else:
				var label := "撤回炮兵标记" if active.targets.is_empty() else "结束方面军炮击"
				rows.append({"key": "action:%d:front-barrage-close" % revision, "label": label,
					"actions": [{"type": FrontBarrage.CLOSE}]})
		return rows
	if phase == "reaction":
		var side := DnieperMovement.acting_side(cursor)
		if viewer != "" and side != viewer:
			return []
		var reaction_rows := []
		if str(state.get("lateTurnSegment", "")) == "movement":
			var stack_row := _stack_action(state, data, side, selection, revision)
			if not stack_row.is_empty():
				reaction_rows.append(stack_row)
			reaction_rows.append({"key": "action:%d:reaction-shooting" % revision,
				"label": "结束反应移动（进入射击）",
				"actions": [{"type": "complete-campaign-late-segment", "segment": "shooting"}]})
		elif str(state.get("lateTurnSegment", "")) == "shooting":
			reaction_rows.append({"key": "action:%d:reaction-close" % revision,
				"label": "结束反应阶段（进入战斗）",
				"actions": [{"type": "complete-campaign-reaction"}]})
		return reaction_rows
	if phase == "combat" or phase == "exploitation":
		var side := DnieperMovement.acting_side(cursor)
		if viewer != "" and side != viewer:
			return []
		if state.get("combat") != null or state.get("barrage") != null:
			return []
		var late_rows := []
		var segment := str(state.get("lateTurnSegment", ""))
		if segment == "movement" and phase == "exploitation":
			late_rows.append({"key": "action:%d:late-shooting" % revision,
				"label": "结束进击移动（进入射击）",
				"actions": [{"type": "complete-campaign-late-segment", "segment": "shooting"}]})
		elif segment == "shooting":
			late_rows.append({"key": "action:%d:late-combat" % revision,
				"label": "结束射击段（进入地面战斗）",
				"actions": [{"type": "complete-campaign-late-segment", "segment": "ground-combat"}]})
		if phase == "combat" and segment == "ground-combat":
			late_rows.append({"key": "action:%d:combat-close" % revision,
				"label": "结束战斗阶段（进入进击）",
				"actions": [{"type": "complete-campaign-combat"}]})
		if phase == "exploitation" and segment == "ground-combat":
			late_rows.append({"key": "action:%d:exploit-close" % revision,
				"label": "结束进击阶段（进入清整）",
				"actions": [{"type": "complete-campaign-exploitation"}]})
		return late_rows
	if phase == "cleanup":
		if viewer != "" and str(cursor.get("phasing", "")) != viewer:
			return []
		return [{"key": "action:%d:cleanup-close" % revision,
			"label": "结束清整（换手/下一回合）",
			"actions": [{"type": "complete-campaign-cleanup"}]}]
	return []


static func _front_assignments(state: Dictionary, data: Dictionary, viewer: String,
		id: String, revision: int) -> Array:
	var rows: Array = []
	if not FrontBarrage.assignment_window(state, viewer):
		return rows
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(id, {})
	if not FrontBarrage.is_army_hq(unit):
		return rows
	for front: Dictionary in FrontBarrage.fronts(state, data):
		var number := int(front.front)
		if FrontBarrage.assignment_of(state, id) == number:
			continue
		rows.append({"key": "action:%d:assign-army:%d" % [revision, number],
			"label": "编入第 %d 方面军" % number,
			"actions": [{"type": FrontBarrage.ASSIGN, "front": number, "armyId": id}]})
	return rows


## 选中地面单位时给出可切换的模式；战略模式只在移动段、非 ZOC、未移动时出现。
static func _mode_actions(state: Dictionary, data: Dictionary, side: String, selection: Dictionary,
		revision: int) -> Array:
	var unit_id := str(selection.get("unitId", ""))
	if unit_id.is_empty() or str(state.get("movementSegment", "")) != "movement":
		return []
	var rows := []
	for option: Dictionary in DnieperMovement.mode_options(state, data, side, unit_id):
		var mode := str(option.get("mode", ""))
		var orientation := str(option.get("orientation", ""))
		var suffix := mode if orientation == "" else "%s-%s" % [mode, orientation]
		rows.append({"key": "action:%d:mode:%s:%s" % [revision, unit_id, suffix],
			"label": str(option.get("label", mode)),
			"actions": [{"type": "set-campaign-mode", "unitId": unit_id, "mode": mode, "orientation": orientation}]})
	return rows


## 选中单位所在格还有同方可动单位时，给一个整堆移动开关；下一格点击整堆一起走。
static func _stack_action(state: Dictionary, data: Dictionary, side: String, selection: Dictionary,
		revision: int) -> Dictionary:
	var unit_id := str(selection.get("unitId", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var selected: Dictionary = units.get(unit_id, {})
	if selected.is_empty() or str(selected.get("side", "")) != side \
			or selected.get("combat") != true or str(selected.get("kind", "")) not in ["land", "hq"]:
		return {}
	var hex := str(selected.get("hex", ""))
	var progress: Variant = state.get("groundMovement")
	var moved: Array = (progress as Dictionary).get("moved", []) if progress is Dictionary else []
	var ids := []
	for id: String in units:
		var unit: Dictionary = units[id]
		var profile := DnieperMovement.movement_profile(unit, data)
		if str(unit.get("side", "")) != side or str(unit.get("hex", "")) != hex \
				or unit.get("combat") != true or str(unit.get("kind", "")) not in ["land", "hq"] \
				or moved.has(id) or float(profile.get("allowance", 0)) <= 0.0 \
				or (str(profile.get("mobility", "leg")) != "leg" and unit.get("fueled") != true):
			continue
		ids.append(id)
	if ids.size() < 2:
		return {}
	return {"key": "action:%d:stack-move" % revision, "label": "整堆移动（%d 枚）" % ids.size(),
		"actions": [{"type": "select-campaign-stack", "unitIds": ids}]}


## 选中未加油的机械化单位时，列出该单位 12.3a/12.3c 拖得到的具象补给站。
static func _fuel_actions(state: Dictionary, data: Dictionary, side: String, selection: Dictionary,
		revision: int) -> Array:
	var unit_id := str(selection.get("unitId", ""))
	if unit_id.is_empty():
		return []
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
	var profile := DnieperMovement.movement_profile(unit, data)
	if unit.is_empty() or str(unit.get("side", "")) != side or unit.get("combat") != true \
			or str(profile.get("mobility", "leg")) == "leg" or unit.get("fueled") == true:
		return []
	var rows := []
	for source: Dictionary in DnieperFuel.sources(state, data, side, unit_id):
		rows.append({"key": "action:%d:fuel:%s" % [revision, str(source.key)],
			"label": "加油 · %s" % str(source.label),
			"actions": [{"type": "fuel-campaign-unit", "unitId": unit_id, "sourceKey": str(source.key)}]})
	return rows


## 点击命中：战役图只按实测格心，S08 的印刷网格公式不适用。
static func hex_at(data: Dictionary, x: float, y: float) -> String:
	return CampaignLayout.hex_at(data.view.get("hexLayout", {}), x, y)
