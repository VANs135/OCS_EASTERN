extends RefCounted

## Native 08 session for the printed opening. Mirrors desktop/local/controller.mjs for the setup
## phase: seat-gated submission, selection, the protocol-v1 requests the map sends, and projection.
## Later phases keep the TypeScript engine as the oracle until their mechanisms are migrated.

const SESSION_PATH := "res://scripts/session/local_session.gd"
const HexLayout := preload("res://scripts/view/hex_layout.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")
const ScorpionMatch := preload("res://works/third-winter/scenarios/08-korsun-pocket/scorpion_match.gd")
const ScorpionOpening := preload("res://works/third-winter/scenarios/08-korsun-pocket/opening.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const DnieperMenu := preload("res://scripts/view/dnieper_menu.gd")
const DnieperOpening := preload("res://works/third-winter/scenarios/01-dnepr-battles/opening.gd")
const GotterdammerungOpening := preload("res://works/third-winter/scenarios/02-gotterdammerung/opening.gd")
const GotterdammerungMatch := preload("res://works/third-winter/scenarios/02-gotterdammerung/gotterdammerung_match.gd")
const RedThunderOpening := preload("res://works/third-winter/scenarios/03-red-thunder/opening.gd")
const RedThunderMatch := preload("res://works/third-winter/scenarios/03-red-thunder/red_thunder_match.gd")
const FireBrigadeOpening := preload("res://works/third-winter/scenarios/04-mansteins-fire-brigade/opening.gd")
const FireBrigadeMatch := preload("res://works/third-winter/scenarios/04-mansteins-fire-brigade/fire_brigade_match.gd")
const IiSsOpening := preload("res://works/third-winter/scenarios/05-ii-ss-pz-corps-strike/opening.gd")
const IiSsMatch := preload("res://works/third-winter/scenarios/05-ii-ss-pz-corps-strike/ii_ss_match.gd")
const RumanianOpening := preload("res://works/third-winter/scenarios/06-rumanian-finish/opening.gd")
const RumanianMatch := preload("res://works/third-winter/scenarios/06-rumanian-finish/rumanian_match.gd")
const HubeOpening := preload("res://works/third-winter/scenarios/07-hubes-pocket/opening.gd")
const HubeMatch := preload("res://works/third-winter/scenarios/07-hubes-pocket/hube_match.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperReinforcement := preload("res://works/third-winter/rules/dnieper_reinforcement.gd")
const KirovogradView := preload("res://scripts/view/kirovograd_view.gd")
const KirovogradOpening := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/opening.gd")
const KirovogradMatch := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/kirovograd_match.gd")
const FrontBarrage := preload("res://works/third-winter/rules/dnieper_front_barrage.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const Result := preload("res://scripts/core/result.gd")
const NativeStore := preload("res://scripts/session/native_store.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

const DNEPER := "01-dnepr-battles"
const GOTTERDAMMERUNG := "02-gotterdammerung"
const RED_THUNDER := "03-red-thunder"
const FIRE_BRIGADE := "04-mansteins-fire-brigade"
const II_SS := "05-ii-ss-pz-corps-strike"
const RUMANIAN := "06-rumanian-finish"
const HUBE := "07-hubes-pocket"
const KIROVOGRAD := "09-kirovograd-armor-defense"

const POINT_ACTIONS := ["base-aircraft", "place-setup-alert", "place-arrival", "place-supply", "place-alert"]

var _data: Dictionary
var _record: Dictionary
var _selection: Dictionary = {}
var _shown: Dictionary = {}
var _menu: Array = []
var _hex_ids: Dictionary = {}
var _command_count: int = 0


static func open(data: Dictionary, seed: float) -> Dictionary:
	var assembly := _assemble_series(data)
	if not assembly.ok:
		return assembly
	var opening: Dictionary
	if _is_dnieper(data):
		opening = DnieperOpening.create_record(data.opening, seed, data.get("campaign", {}))
	elif _is_gotterdammerung(data):
		opening = GotterdammerungOpening.create_record(data.opening, seed, data)
	elif _is_red_thunder(data):
		opening = RedThunderOpening.create_record(data.opening, seed, data)
	elif _is_fire_brigade(data):
		opening = FireBrigadeOpening.create_record(data.opening, seed, data)
	elif _is_ii_ss(data):
		opening = IiSsOpening.create_record(data.opening, seed, data)
	elif _is_rumanian(data):
		opening = RumanianOpening.create_record(data.opening, seed, data)
	elif _is_hube(data):
		opening = HubeOpening.create_record(data.opening, seed, data)
	elif _is_kirovograd(data):
		opening = KirovogradOpening.create_record(data.opening, seed, data)
	else:
		opening = ScorpionOpening.create_record(data.opening, seed)
	if not opening.ok:
		return opening
	var session: RefCounted = load(SESSION_PATH).new(assembly.value)
	session._record = opening.value
	session._shown = session.project(DnieperOpening.SEAT if (_is_dnieper(data) or _is_gotterdammerung(data) \
		or _is_red_thunder(data) or _is_fire_brigade(data) or _is_ii_ss(data) or _is_rumanian(data) \
		or _is_hube(data)) \
		else (KirovogradView.decision_side(opening.value.state) if _is_kirovograd(data) else "axis"))
	return Result.success(session)


static func _assemble_series(data: Dictionary) -> Dictionary:
	var rules := SeriesRules.resolve(data.get("rulesVersion", SeriesRules.VERSION),
		data.get("seriesOptions", {}), data.get("requiredSeriesRules", []))
	if not rules.ok:
		return Result.failure(rules.errorCode, "%s／%s · %s" % [
			str(data.get("workId", "third-winter")), str(data.get("scenarioId", "")), rules.errorMessage])
	var assembled := data.duplicate()
	assembled[SeriesRules.DATA_KEY] = rules.value
	return Result.success(assembled)


static func _is_dnieper(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == DNEPER


static func _is_kirovograd(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == KIROVOGRAD


static func _is_gotterdammerung(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == GOTTERDAMMERUNG


static func _is_red_thunder(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == RED_THUNDER


static func _is_fire_brigade(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == FIRE_BRIGADE


static func _is_ii_ss(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == II_SS


static func _is_rumanian(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == RUMANIAN


static func _is_hube(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == HUBE


func _is_dnieper_session() -> bool:
	return _is_dnieper(_data)


func _is_kirovograd_session() -> bool:
	return _is_kirovograd(_data)


func _is_gotterdammerung_session() -> bool:
	return _is_gotterdammerung(_data)


func _is_red_thunder_session() -> bool:
	return _is_red_thunder(_data)


func _is_fire_brigade_session() -> bool:
	return _is_fire_brigade(_data)


func _is_ii_ss_session() -> bool:
	return _is_ii_ss(_data)


func _is_rumanian_session() -> bool:
	return _is_rumanian(_data)


func _is_hube_session() -> bool:
	return _is_hube(_data)


func _init(data: Dictionary) -> void:
	_data = data
	for hex: String in data.get("hexIds", []):
		_hex_ids[hex] = true


## 续档：校验通过的权威记录直接入会话，不重掷开局骰。
static func resume(data: Dictionary, record: Dictionary, saved: Dictionary = {}) -> Dictionary:
	var assembly := _assemble_series(data)
	if not assembly.ok:
		return assembly
	if not saved.is_empty():
		var expected := SeriesRules.selection(assembly.value[SeriesRules.DATA_KEY])
		if saved.get("seriesRules", NativeStore.LEGACY_SERIES_RULES) != expected:
			return Result.failure("save_series_rules", "存档的 OCS 通规版本、实现版本或选项与当前对局不同。原存档已保留。")
	var session: RefCounted = load(SESSION_PATH).new(assembly.value)
	session._record = record.duplicate(true)
	session._shown = session.project(session._actor())
	return Result.success(session)


func save_to(path: String, fingerprint: String) -> Dictionary:
	return NativeStore.save(path, _record, fingerprint, SeriesRules.selection(_data[SeriesRules.DATA_KEY]))


func revision() -> int:
	return _record.revision


func state() -> Dictionary:
	return _record.state


## The command log itself, for tests that replay oracle receipts into the same match.
func record() -> Dictionary:
	return _record


func view() -> Dictionary:
	return _shown


## Protocol-v1 request handling. Unknown or out-of-window requests fail without touching the board.
func dispatch(request: Dictionary) -> Dictionary:
	var kind: String = str(request.get("kind", ""))
	if kind == "ready":
		kind = "view"
	if kind == "view":
		return Result.success(_shown)
	if kind == "describe-series-rules":
		return SeriesRules.describe(_data[SeriesRules.DATA_KEY], str(request.get("point", "")))
	# The map omits the revision on counter picks; a supplied revision must still be current.
	if request.has("revision") and int(request.revision) != _record.revision:
		return Result.failure("stale_revision", "局面已更新，请重新选择")
	match kind:
		"select-unit":
			var picked := _pick_unit(str(request.get("unitId", "")))
			if not picked.ok:
				return picked
		"board-left":
			return _board_left(request)
		"board-menu":
			return _board_menu(request)
		"apply":
			var chosen: Dictionary = {}
			for control: Dictionary in _shown.get("actions", []) + _menu + _shown.get("menu", []):
				if control.get("key") == request.get("key"):
					chosen = control
					break
			if chosen.is_empty():
				return Result.failure("unavailable_action", "这项操作已不可用")
			var chosen_actions: Array = chosen.get("actions", [])
			if chosen_actions.is_empty():
				chosen_actions = _actions_of(chosen)
			return _run(chosen_actions)
		"command":
			var action: Variant = request.get("action")
			if not action is Dictionary or not action.get("type") is String:
				return Result.failure("invalid_command_action", "无法识别此操作")
			return _run([action], str(request.get("seat", "")))
		_:
			return Result.failure("invalid_request", "无法识别此操作")
	_shown = _render()
	return Result.success(_shown)


func project(viewer: String) -> Dictionary:
	if _is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() \
			or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session():
		return DnieperView.project(_record, _selection, _data, viewer)
	if _is_kirovograd_session():
		return KirovogradView.project(_record, _selection, _data, viewer)
	return ScorpionView.project(_record, _selection, _data, viewer)


func _render() -> Dictionary:
	# The desktop projection hides the opponent's off-map air box, so the viewer is the acting side.
	return project(_actor())


func _actor() -> String:
	if _is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() \
			or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session():
		# 反应阶段由非行动方操作（OCS 2.2），其余阶段沿用当前行动方。
		var pending: Variant = _record.state.get("barrage")
		if pending is Dictionary and pending.get("kind") == "front":
			return str(pending.defender)
		var cursor: Dictionary = _record.state.get("cursor", {})
		if cursor.has("phasing"):
			return DnieperMovement.acting_side(cursor)
		return DnieperOpening.SEAT
	if _is_kirovograd_session():
		return KirovogradView.decision_side(_record.state)
	return ScorpionView.decision_side(_record.state)


func _pick_unit(unit_id: String) -> Dictionary:
	var entries: Array = _shown.get("roster", [])
	var unit: Dictionary = {}
	for entry: Dictionary in entries:
		if entry.id == unit_id:
			unit = entry
			break
	if unit.is_empty():
		return Result.failure("invalid_unit", "请选择当前一方的算子")
	var unit_ids: Array = _shown.get("unitIds", []).duplicate()
	if unit_ids.has(unit_id):
		unit_ids.erase(unit_id)
	else:
		# The setup phase has no ground/air grouping: a counter is picked on its own.
		unit_ids = [unit_id]
	var primary: Dictionary = {}
	for entry: Dictionary in entries:
		if unit_ids.size() and entry.id == unit_ids.back():
			primary = entry
			break
	var previous_stack: Variant = _selection.get("stackHex")
	_selection = {"unitIds": unit_ids}
	if not primary.is_empty():
		_selection.unitId = primary.id
		_selection.hex = primary.get("hex")
	if previous_stack != null and previous_stack == unit.get("hex"):
		_selection.stackHex = previous_stack
	return Result.success({})


func _board_left(request: Dictionary) -> Dictionary:
	var hit := _hit_at(request)
	if hit.is_empty():
		return Result.success(_shown)
	if _is_kirovograd_session():
		var step := KirovogradView.active_step(_record.state)
		var hex := str(hit.get("hex", ""))
		if str(step.get("kind", "")) == "place" and (step.get("destinations", []) as Array).has(hex):
			return _run([{"type": "setup-place", "stepId": str(step.get("id", "")), "hex": hex}])
		var picked_id := str(hit.get("unitId", ""))
		if picked_id != "" and (hit.get("ownIds", []) as Array).has(picked_id):
			var picked := _pick_unit(picked_id)
			if not picked.ok:
				return picked
			_shown = _render()
			return Result.success(_shown)
		# 移动阶段点目标格：沿用已选算子提交单格 ground-move，规则层仍做整条路线校验。
		if str(_record.state.get("kind", "")) == "playing" and hex != "":
			var unit_id := str(_selection.get("unitId", ""))
			var unit: Dictionary = _record.state.get("units", {}).get(unit_id, {})
			if unit_id != "" and str(unit.get("hex", "")) != hex:
				return _run([{"type": "ground-move", "unitId": unit_id, "path": [hex]}])
		_selection = {} if hex.is_empty() else {"hex": hex}
		_shown = _render()
		return Result.success(_shown)
	if _is_dnieper_session():
		if _selection.has("reinforcementOrder"):
			return _place_reinforcement(str(hit.get("hex", "")))
		var unit_id := str(_selection.get("unitId", ""))
		var clicked := str(hit.unitId)
		if not hit.ownIds.has(clicked):
			clicked = str(hit.ownIds[0]) if unit_id == "" and hit.ownIds.size() == 1 else ""
		if clicked != "":
			var picked := _pick_unit(clicked)
			if not picked.ok:
				return picked
			_shown = _render()
			return Result.success(_shown)
		var phase := str(_record.state.cursor.get("phase", ""))
		var can_move := phase in ["movement", "reaction"] \
			or (phase == "exploitation" and str(_record.state.get("lateTurnSegment", "")) == "movement")
		if unit_id != "" and not can_move:
			_shown = _render()
			return Result.success(_shown)
		var stack_ids: Array = _selection.get("stackUnitIds", [])
		if unit_id != "" and not stack_ids.is_empty() and str(hit.get("hex", "")) != "":
			var from := ""
			for entry: Dictionary in _shown.get("roster", []):
				if str(entry.get("id", "")) == unit_id:
					from = str(entry.get("hex", ""))
					break
			if str(hit.hex) != from:
				return _move_dnieper_stack(stack_ids, str(hit.hex))
		if unit_id != "" and str(hit.get("hex", "")) != "":
			for entry: Dictionary in _shown.get("roster", []):
				if str(entry.get("id", "")) != unit_id:
					continue
				if str(entry.get("hex", "")) == str(hit.hex):
					break
				return _move_dnieper_unit(unit_id, str(hit.hex))
		# 未选算子时点格只做高亮。
		_selection = {} if str(hit.get("hex", "")).is_empty() else {"hex": hit.hex}
		_shown = _render()
		return Result.success(_shown)
	var current: Dictionary = {"unitId": _shown.get("unitId"), "unitIds": _shown.get("unitIds", [])}
	if hit.unitId != "" and hit.ownIds.has(hit.unitId):
		var picked := _pick_unit(hit.unitId)
		if not picked.ok:
			return picked
		_shown = _render()
		return Result.success(_shown)
	var subject: Dictionary = {"unitId": current.unitId, "unitIds": current.unitIds, "hex": hit.hex, "route": []}
	var direct: Array = []
	for choice: Dictionary in ScorpionView.choices(_record.state, _actor(), subject, _data):
		if choice.actions.size() != 1:
			continue
		var action: Dictionary = choice.actions[0]
		if not POINT_ACTIONS.has(action.type) or not _action_target(action, hit):
			continue
		if action.type == "base-aircraft" and hit.ownIds.has(subject.unitId):
			continue
		if _available(choice.actions):
			direct.append(choice)
	if not bool(request.get("confirm", false)) and direct.size() == 1:
		return _run(direct[0].actions)
	if hit.hex != "":
		_selection = {"unitId": current.unitId, "unitIds": current.unitIds, "hex": hit.hex, "route": []}
		if hit.ownIds.size() > 0:
			_selection.stackHex = hit.hex
	_shown = _render()
	return Result.success(_shown)


## 右键动作菜单：只产出 operation，点击菜单项后由 _run 走规则层。
func _board_menu(request: Dictionary) -> Dictionary:
	var hit := _hit_at(request)
	if _is_dnieper_session():
		var hex := str(hit.get("hex", ""))
		var unit_id := str(hit.get("unitId", ""))
		if unit_id == "" and (hit.get("ownIds", []) as Array).size() == 1:
			unit_id = str(hit.ownIds[0])
		_menu = DnieperMenu.build(_record.state, _selection, _data, _actor(), hex, unit_id,
			int(_record.revision))
	else:
		_menu = []
	_shown = _render()
	_shown["menu"] = _menu
	return Result.success(_shown)


func _action_target(action: Dictionary, hit: Dictionary) -> bool:
	var base: Dictionary = action.get("base", {})
	if base.get("kind") == "off-map-air":
		return bool(hit.get("box", false))
	if hit.hex == "":
		return false
	return action.get("hex") == hit.hex or base.get("hex") == hit.hex \
		or action.get("target", {}).get("id") == hit.hex or action.get("target", {}).get("hex") == hit.hex


## Preview runs on an isolated copy so a rejected probe leaves the board and the RNG untouched.
func _available(actions: Array) -> bool:
	var preview := _record.duplicate(true)
	for action: Dictionary in actions:
		var outcome := ScorpionMatch.submit(preview, _actor(),
			{"id": "preview:%d" % _command_count, "expectedRevision": preview.revision, "action": action}, _data)
		if not outcome.ok:
			return false
		preview = outcome.value.record
	return true


## seat_override 仅用于集成用例把待决窗口的应答方（守方/被炮击方）显式送入规则层；
## 缺省仍按视图席位 _actor() 解析。规则层自身的席位门禁不变。
func _run(actions: Array, seat_override: String = "") -> Dictionary:
	if (_is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session()) and actions.size() == 1 and actions[0] is Dictionary \
			and str(actions[0].get("type", "")) == "select-campaign-stack":
		return _begin_stack(actions[0].get("unitIds", []))
	if (_is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session()) and actions.size() == 1 and actions[0] is Dictionary \
			and str(actions[0].get("type", "")) == "begin-reinforcement-placement":
		return _begin_reinforcement(str(actions[0].get("orderId", "")))
	if (_is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session()) and actions.size() == 1 and actions[0] is Dictionary \
			and str(actions[0].get("type", "")) == "toggle-front-barrage-battery":
		return _toggle_front_battery(str(actions[0].get("unitId", "")))
	var next := _record.duplicate(true)
	var keep_selection := (_is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session()) \
		and actions.size() == 1 and actions[0] is Dictionary \
		and str(actions[0].get("type", "")) == "set-campaign-mode"
	var prior_selection: Dictionary = _selection.duplicate(true)
	for action: Dictionary in actions:
		_command_count += 1
		var seat := _actor() if seat_override == "" else seat_override
		if _is_dnieper_session():
			var dnieper := DnieperCampaign.submit(next, seat,
				{"id": "native:%d" % _command_count, "expectedRevision": next.revision, "action": action}, _data)
			if not dnieper.ok:
				return dnieper
			next = dnieper.value.record
			continue
		if _is_gotterdammerung_session():
			var gotterdammerung := GotterdammerungMatch.submit(next, seat,
				{"id": "native:%d" % _command_count, "expectedRevision": next.revision, "action": action}, _data)
			if not gotterdammerung.ok:
				return gotterdammerung
			next = gotterdammerung.value.record
			continue
		if _is_red_thunder_session():
			var red_thunder := RedThunderMatch.submit(next, seat,
				{"id": "native:%d" % _command_count, "expectedRevision": next.revision, "action": action}, _data)
			if not red_thunder.ok:
				return red_thunder
			next = red_thunder.value.record
			continue
		if _is_fire_brigade_session():
			var fire_brigade := FireBrigadeMatch.submit(next, seat,
				{"id": "native:%d" % _command_count, "expectedRevision": next.revision, "action": action}, _data)
			if not fire_brigade.ok:
				return fire_brigade
			next = fire_brigade.value.record
			continue
		if _is_ii_ss_session():
			var ii_ss := IiSsMatch.submit(next, seat,
				{"id": "native:%d" % _command_count, "expectedRevision": next.revision, "action": action}, _data)
			if not ii_ss.ok:
				return ii_ss
			next = ii_ss.value.record
			continue
		if _is_rumanian_session():
			var rumanian := RumanianMatch.submit(next, seat,
				{"id": "native:%d" % _command_count, "expectedRevision": next.revision, "action": action}, _data)
			if not rumanian.ok:
				return rumanian
			next = rumanian.value.record
			continue
		if _is_hube_session():
			var hube := HubeMatch.submit(next, seat,
				{"id": "native:%d" % _command_count, "expectedRevision": next.revision, "action": action}, _data)
			if not hube.ok:
				return hube
			next = hube.value.record
			continue
		if _is_kirovograd_session():
			var kirovograd := KirovogradMatch.submit(next, seat,
				{"id": "native:%d" % _command_count, "expectedRevision": next.revision, "action": action}, _data)
			if not kirovograd.ok:
				return kirovograd
			next = kirovograd.value.record
			continue
		var outcome := ScorpionMatch.submit(next, seat,
			{"id": "native:%d" % _command_count, "expectedRevision": next.revision, "action": action}, _data)
		if not outcome.ok:
			return outcome
		next = outcome.value.record
	_record = next
	# Setup actions do not retain a counter selection; mode changes keep the selected counter.
	_selection = prior_selection if keep_selection else {}
	_menu = []
	_shown = _render()
	return Result.success(_shown)


func _toggle_front_battery(id: String) -> Dictionary:
	if not FrontBarrage.window_open(_record.state, _actor()) or FrontBarrage.active(_record.state).is_empty() \
			or _record.state.get("barrage") != null or DnieperMenu.front_barrage_capacity(_record.state, _data, id) <= 0:
		return Result.failure("front_barrage_battery", "请选择具备免费炮击资格的火炮")
	var picked: Array = _selection.get("frontBatteries", [])
	if id in picked:
		picked.erase(id)
	else:
		picked.append(id)
	_selection["frontBatteries"] = picked
	_menu = []
	_shown = _render()
	return Result.success(_shown)


## The view mints stable keys per revision, so the key index resolves the printed command directly.
func _actions_of(control: Dictionary) -> Array:
	var key: String = str(control.get("key", ""))
	var prefix := "action:%d:" % _record.revision
	if not key.begins_with(prefix):
		return []
	var target := int(key.substr(prefix.length()))
	var legal: Array = ScorpionView.choices(_record.state, _actor(),
		{"unitId": _shown.get("unitId"), "unitIds": _shown.get("unitIds", []), "hex": _selection.get("hex")}, _data)
	var index := 0
	for choice: Dictionary in legal:
		var action: Dictionary = choice.actions[0]
		if _shown.get("unitIds", []).size() >= 2 and action.type == "ground-move":
			continue
		if index == target:
			return choice.actions
		index += 1
	return []


## 增援到达是“先选令、再点格”的两步操作；本方法只进入放置态，不推进修订。
func _begin_reinforcement(order_id: String) -> Dictionary:
	var state: Dictionary = _record.state
	var side := str(state.get("cursor", {}).get("phasing", ""))
	for entry: Dictionary in DnieperReinforcement.progress(state, _data, side):
		if str(entry.get("id", "")) != order_id:
			continue
		if str(entry.get("status", "")) != "ready":
			return Result.failure("campaign_reinforcement_not_ready", "这条增援令尚不可执行")
		_selection = {"reinforcementOrder": order_id}
		_shown = _render()
		return Result.success(_shown)
	return Result.failure("campaign_reinforcement_not_due", "这条增援令不属于当前窗口")


func _place_reinforcement(hex: String) -> Dictionary:
	var order_id := str(_selection.get("reinforcementOrder", ""))
	var state: Dictionary = _record.state
	var side := str(state.get("cursor", {}).get("phasing", ""))
	for entry: Dictionary in DnieperReinforcement.progress(state, _data, side):
		if str(entry.get("id", "")) != order_id:
			continue
		var candidates: Dictionary = entry.get("candidates", {})
		if not candidates.has(hex):
			return Result.failure("campaign_reinforcement_bad_placement", "该格不是这条增援令的合法到达格")
		var action := {"type": "execute-scheduled-reinforcement", "orderId": order_id}
		if entry.has("supply"):
			action["hex"] = hex
		else:
			var placements := []
			for counter_id: String in entry.get("counterIds", []):
				placements.append({"counterId": counter_id, "hex": hex})
			action["placements"] = placements
		return _run([action])
	return Result.failure("campaign_reinforcement_not_due", "这条增援令不属于当前窗口")


func _move_dnieper_unit(unit_id: String, hex: String) -> Dictionary:
	var outcome := _run([{"type": "move-campaign-ground", "unitId": unit_id,
		"movers": [{"id": unit_id}], "path": [hex]}])
	if not outcome.ok:
		return outcome
	# _run 清空选择；移动后保留该算子，方便连续走下一格。
	_selection = {"unitId": unit_id, "unitIds": [unit_id], "hex": hex}
	_shown = _render()
	return Result.success(_shown)


## 整堆开关只改选择态，不推进修订；下一次点目标格才整堆提交。
func _begin_stack(ids_value: Variant) -> Dictionary:
	if not ids_value is Array or (ids_value as Array).size() < 2:
		return Result.failure("movement_stack", "整堆移动至少需要两枚单位")
	var ids := []
	for id: Variant in ids_value:
		ids.append(str(id))
	var units: Dictionary = _record.state.get("opening", {}).get("units", {})
	var first: Dictionary = units.get(str(ids[0]), {})
	if first.is_empty():
		return Result.failure("movement_unit", "整堆移动的单位不在盘面")
	var hex := str(first.get("hex", ""))
	for id: String in ids:
		var unit: Dictionary = units.get(id, {})
		if unit.is_empty() or str(unit.get("hex", "")) != hex \
				or str(unit.get("side", "")) != str(first.get("side", "")):
			return Result.failure("movement_stack_mixed", "整堆移动的单位必须在同一格")
	_selection = {"unitId": ids[0], "unitIds": ids, "stackUnitIds": ids, "hex": hex}
	_shown = _render()
	return Result.success(_shown)


func _move_dnieper_stack(ids: Array, hex: String) -> Dictionary:
	var movers := []
	for id: String in ids:
		movers.append({"id": id})
	var outcome := _run([{"type": "move-campaign-ground", "movers": movers, "path": [hex]}])
	if not outcome.ok:
		return outcome
	_selection = {"unitId": str(ids[0]), "unitIds": ids, "stackUnitIds": ids, "hex": hex}
	_shown = _render()
	return Result.success(_shown)


func _selected_id() -> Variant:
	for entry: Dictionary in _shown.get("roster", []):
		if entry.id == _shown.get("unitId"):
			return entry.id
	return null


func _hit_at(request: Dictionary) -> Dictionary:
	var x := float(request.get("x", 0.0))
	var y := float(request.get("y", 0.0))
	var hex := ""
	if _is_dnieper_session():
		hex = DnieperView.hex_at(_data, x, y)
	elif _is_kirovograd_session():
		hex = KirovogradView.hex_at(_data, x, y)
	else:
		hex = HexLayout.hex_at(x, y)
	if hex.is_empty() or not _hex_ids.has(hex):
		return {}
	var counters: Array = []
	for stack: Dictionary in _shown.get("frame", {}).get("mapStacks", []):
		if stack.get("hex") != hex:
			continue
		for page: Array in stack.get("pages", []):
			counters.append_array(page)
	var unit_id := ""
	for counter: Dictionary in counters:
		if counter.get("id") == request.get("unitId"):
			unit_id = counter.id
			break
	var own_ids: Array = []
	for counter: Dictionary in counters:
		if ScorpionView._roster_has(_shown.get("roster", []), counter.get("id")):
			own_ids.append(counter.get("id"))
	return {"hex": hex, "unitId": unit_id, "ownIds": own_ids}
