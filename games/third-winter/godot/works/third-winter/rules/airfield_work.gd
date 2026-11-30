extends RefCounted

## OCS v4.3 §15.2–15.4、§13.8d 机场与简易跑道的作品命令（08）。
## 判定在 scripts/rules/series/airfield_work.gd；本文件只把 08 盘面事实接上，
## 负责阶段门、费用扣除、施工后等级写回与拒绝提示。状态写入沿用工事命令的形态：
## `{type:"work-airfield", operation, hex, unitIds, payments:[{dumpId,tokens}]}`。

const Result := preload("res://scripts/core/result.gd")
const SeriesAirfieldWork := preload("res://scripts/rules/series/airfield_work.gd")
const SeriesConstants := preload("res://scripts/rules/series/constants.gd")
const Hedgehogs := preload("res://works/third-winter/rules/hedgehogs.gd")
const SupplyPayment := preload("res://works/third-winter/rules/sp_payment.gd")
const Airbase := preload("res://works/third-winter/rules/air_bases.gd")

## 15.3：每回合每格只提升一级；15.4：降级同样按回合记账。build-strip 不升等级，不记提升账。
const BUILT_LOG := "airfieldBuiltAt"
const REDUCED_LOG := "airfieldReducedAt"
const STRIP_NAME_PATTERN := "^Air Strip \\d+$"


## 施工命令：成功返回新状态；拒绝时不改盘面。
static func work(state: Dictionary, side: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement" or str(cursor.get("phasing", "")) != side:
		return Result.failure("airfield_phase", "机场施工只能在本方移动阶段进行")
	var operation := str(action.get("operation", ""))
	if not SeriesAirfieldWork.OPERATIONS.has(operation):
		return Result.failure("airfield-operation-invalid", "机场施工只能是新建、降级或修建简易跑道")
	var unit_ids: Array = action.get("unitIds", [])
	if unit_ids.is_empty() or unit_ids.size() != _distinct(unit_ids).size():
		return Result.failure("airfield_workers", "须选择互不重复的本方静止战斗单位")
	var workers: Array = []
	for entry: Variant in unit_ids:
		var worker := Hedgehogs.stationary_worker(state, side, str(entry))
		if worker.is_empty():
			return Result.failure("airfield_workers", "须选择本方未移动的静止战斗单位")
		workers.append(worker)
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var hex_id := _hex_id(str(action.get("hex", "")))
	var on_map: bool = graph.get("terrains", {}).has(hex_id)
	var current: Variant = current_base(state, hex_id)
	var current_facts: Variant = null
	if current is Dictionary:
		current_facts = {"side": str(current.get("side", "")), "level": int(current.get("level", 0)),
			"strip": current.has("strip")}
	var engineer := unit_ids.size() == 1 and on_map \
		and Hedgehogs.can_engineer_at(state, side, str(unit_ids[0]), hex_id, graph)
	var local_re := local_re(state, side, unit_ids, hex_id)
	var enemy_in_hex := _enemy_in_hex(state, side, hex_id)
	var log_key := REDUCED_LOG if operation == "reduce" else BUILT_LOG
	var changed := int((state.get(log_key, {}) as Dictionary).get(hex_id, -1)) == int(cursor.get("turn", -1))
	var pool := airstrip_pool(state, data)
	var refusal := SeriesAirfieldWork.work_refusal({
		"operation": operation,
		"on_map": on_map,
		"enemy_in_hex": enemy_in_hex,
		"current": current_facts,
		"side": side,
		"changed_this_turn": changed,
		"engineer_within2": engineer,
		"local_re": local_re,
		"strip_in_pool": not pool.is_empty(),
	})
	if refusal != "":
		return Result.failure(refusal, _refusal_text(refusal))
	var cost := SeriesAirfieldWork.token_cost(operation, current_facts)
	var payments: Array = action.get("payments", [])
	if _total_tokens(payments) != cost:
		return Result.failure("airfield_cost", "机场施工须恰付 %dT" % cost)
	var ledger: Variant = null
	if cost > 0:
		ledger = SupplyPayment.new(state, side, data)
		var spend: Dictionary = ledger.spend(payments, func(row: Dictionary) -> bool:
			return workers.all(func(worker: Dictionary) -> bool:
				return ledger.can_use(worker, str(row.get("dumpId", "")))))
		if not spend.ok:
			return spend
	var next: Dictionary = state.duplicate(true)
	var units: Dictionary = state.get("units", {})
	var dumps: Dictionary = state.get("dumps", {})
	if ledger != null:
		var settled: Dictionary = ledger.settle(units)
		units = settled.get("units", units)
		dumps = settled.get("dumps", dumps)
	next["units"] = units
	next["dumps"] = dumps
	var moved: Array = (state.get("moved", []) as Array).duplicate()
	for entry: Variant in unit_ids:
		if not moved.has(str(entry)):
			moved.append(str(entry))
	next["moved"] = moved
	var current_level := int((current_facts as Dictionary).get("level", 0)) if current_facts != null else 0
	var level := SeriesAirfieldWork.next_level(operation, current_level)
	var strip: Variant = (current as Dictionary).get("strip") if current is Dictionary else null
	if operation == "build-strip":
		strip = "" if pool.is_empty() else str(pool[0])
	var base := {"hex": hex_id, "side": side, "level": level}
	if strip != null and str(strip) != "":
		base["strip"] = str(strip)
	var bases: Array = []
	for entry: Variant in state.get("airBases", []):
		if str((entry as Dictionary).get("hex", "")) != hex_id:
			bases.append(entry)
	bases.append(base)
	next["airBases"] = bases
	if operation == "build" or operation == "reduce":
		var logs: Dictionary = (state.get(log_key, {}) as Dictionary).duplicate(true)
		logs[hex_id] = cursor.get("turn")
		next[log_key] = logs
	var excess: Dictionary = Airbase.active_excess(next, side, {"kind": "hex", "hex": hex_id})
	if not excess.is_empty():
		next["airfieldCapacityChoice"] = excess
	return Result.success(next)


static func current_base(state: Dictionary, hex_id: String) -> Variant:
	for base: Variant in state.get("airBases", []):
		if base is Dictionary and str((base as Dictionary).get("hex", "")) == hex_id:
			return base
	return null


## 15.4：工程单位或目标格内静止的 ≥1 RE 战斗单位承担降级。
static func local_re(state: Dictionary, side: String, unit_ids: Array, hex_id: String) -> int:
	var total := 0
	for entry: Variant in unit_ids:
		var unit: Dictionary = state.get("units", {}).get(str(entry), {})
		if unit.is_empty() or str(unit.get("side", "")) != side or str(unit.get("hex", "")) != hex_id \
				or unit.get("disorganized", false) == true:
			return 0
		total += maxi(0, int(unit.get("printedRe", 0)) - int(unit.get("stepsLost", 0)))
	return total


## 15.2：简易跑道标记池按数据包目录中的 marker 定义计；已被机场占用的不再可用。
static func airstrip_pool(state: Dictionary, data: Dictionary) -> Array:
	var in_use := {}
	for base: Variant in state.get("airBases", []):
		if base is Dictionary and (base as Dictionary).has("strip"):
			in_use[str((base as Dictionary).get("strip", ""))] = true
	var pattern := RegEx.create_from_string(STRIP_NAME_PATTERN)
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var keys: Array = []
	for key: Variant in definitions:
		var entry: Variant = definitions[key]
		if not entry is Dictionary or str((entry as Dictionary).get("kind", "")) != "marker":
			continue
		var source: Variant = (entry as Dictionary).get("source", {})
		var name := str((source as Dictionary).get("name", "")) if source is Dictionary else ""
		if pattern.search(name) == null or in_use.has(str(key)):
			continue
		keys.append(str(key))
	keys.sort()
	return keys


static func max_level() -> int:
	return int(SeriesConstants.value_of("airbase.maxLevel"))


static func token_cost(operation: String, current: Variant = null) -> int:
	return SeriesAirfieldWork.token_cost(operation, current)


static func _enemy_in_hex(state: Dictionary, side: String, hex_id: String) -> bool:
	for id: String in state.get("units", {}):
		var unit: Dictionary = state.units[id]
		if str(unit.get("side", "")) != side and str(unit.get("hex", "")) == hex_id:
			return true
	return false


static func _total_tokens(payments: Array) -> int:
	var total := 0
	for row: Dictionary in payments:
		total += int(row.get("tokens", 0))
	return total


static func _distinct(list: Array) -> Array:
	var seen := {}
	var out: Array = []
	for entry: Variant in list:
		if not seen.has(entry):
			seen[entry] = true
			out.append(entry)
	return out


static func _hex_id(source: String) -> String:
	var match := RegEx.create_from_string("^s(\\d+)\\.(\\d{1,2})$").search(source)
	if match == null:
		return source
	return "s%s.%s" % [match.get_string(1), match.get_string(2).pad_zeros(2)]


## 拒绝码到提示：错误码保留通规判定结果，提示按 08 盘面口径。
static func _refusal_text(code: String) -> String:
	match code:
		"airfield-operation-invalid":
			return "机场施工只能是新建、降级或修建简易跑道"
		"airfield-hex-off-map":
			return "机场施工格不在地图上"
		"airfield-enemy-in-hex":
			return "敌方单位所在格不能施工机场"
		"airfield-enemy-owned":
			return "该格机场属于另一方"
		"airfield-once-per-turn":
			return "该格机场本回合已变动过一次"
		"airfield-engineer-required":
			return "机场施工须由两格内的合格工程单位承担"
		"airfield-max-level":
			return "机场等级已达上限，不能再新建"
		"airfield-level-illegal":
			return "机场等级已到最低，不能降级"
		"airfield-workers-required":
			return "降级须由工程单位或格内静止的 1 RE 战斗单位承担"
		"airfield-strip-axis-only":
			return "只有轴心可以修建简易跑道"
		"airfield-strip-needs-empty-hex":
			return "简易跑道只能建在没有机场的格"
		"airfield-strip-pool-empty":
			return "跑道标记池已空"
	return "机场施工被拒绝"
