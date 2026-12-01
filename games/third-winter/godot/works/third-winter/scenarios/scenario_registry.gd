extends RefCounted

## 第三冬剧本可玩性声明（Godot 作品层）。
##
## `registry.json` 与 `src/ttw/campaign/play-area.ts` 同义：
## - `01` 全图 → `all-map`；
## - `09` D 图窗口 → `panel-window`，列 1–31、行 23–35（剧本册 p.62）；
## - `02–07` 按数据包图幅 → `panels`，取值来自 `data/scenario-pack/manifest.json`；
## - `08` 独立小图 → `separate-map`。
##
## 本模块只声明「可玩性、图幅与数据面是否存在」，不复制任何数值、不读素材库。

const JsonFile := preload("res://scripts/data/json_file.gd")
const Result := preload("res://scripts/core/result.gd")

const PATH := "res://works/third-winter/scenarios/registry.json"
const SCHEMA := "ttw-scenario-registry-v1"
const WORK_ID := "third-winter"

const PANELS := ["A", "B", "C", "D"]
const DATA_STATUSES := ["wired", "declared", "data-pack"]
const DATA_SOURCES := ["external", "scenario-pack", "repo-snapshot"]
const DATA_FILES := ["setup.json", "reinforcements.json", "objectives.json",
	"terrain.json", "oob.json", "supply-sources.json"]
const VICTORY_RULES := ["campaign_vp", "objective", "vp_threshold", "vp_net", "scorpion", "none"]
const EVENT_TABLES := ["scenario-01-shared", "restricted-41-42", "none", "pending"]
const PLAY_AREA_KINDS := ["all-map", "panels", "panel-window", "separate-map"]


## 读取并校验 `registry.json`。成功时 `value` 为 `{"scenarios": Array, "byId": Dictionary}`。
static func load_registry() -> Dictionary:
	var read := JsonFile.read(PATH)
	if not read.ok:
		return read
	return validate(read.value.document)


## 只校验文档，不读盘。失败时 `errors` 为 `{code, path, message}` 列表。
static func validate(document: Variant) -> Dictionary:
	var errors: Array = []
	if not document is Dictionary:
		return _failure([_error("registry_document", "", "登记表须为对象")])
	if str(document.get("schema", "")) != SCHEMA:
		errors.append(_error("registry_schema", "schema", "schema 须为 %s" % SCHEMA))
	if str(document.get("workId", "")) != WORK_ID:
		errors.append(_error("registry_work", "workId", "workId 须为 %s" % WORK_ID))
	var rows: Variant = document.get("scenarios")
	if not rows is Array or rows.is_empty():
		return _failure([_error("registry_scenarios", "scenarios", "scenarios 须为非空列表")])
	var by_id := {}
	var numbers := {}
	for index in rows.size():
		var row: Variant = rows[index]
		var at := "scenarios[%d]" % index
		if not row is Dictionary:
			errors.append(_error("registry_entry", at, "条目须为对象"))
			continue
		_validate_entry(row, at, by_id, numbers, errors)
	return _failure(errors) if not errors.is_empty() else _success(rows, by_id)


## 按剧本号取登记。未知剧本返回 `registry_scenario_unknown`。
static func scenario(scenario_id: String) -> Dictionary:
	var registry := load_registry()
	if not registry.ok:
		return registry
	if not registry.value.byId.has(scenario_id):
		return Result.failure("registry_scenario_unknown", "登记表没有剧本 %s" % scenario_id)
	return Result.success(registry.value.byId[scenario_id])


## 按剧本号取可玩区声明，形状与 TS `CampaignPlayArea` 对齐。
static func play_area(scenario_id: String) -> Dictionary:
	var entry := scenario(scenario_id)
	if not entry.ok:
		return entry
	return Result.success(entry.value.playArea)


static func is_playable(scenario_id: String) -> Dictionary:
	var entry := scenario(scenario_id)
	if not entry.ok:
		return entry
	return Result.success(bool(entry.value.playable))


## `all-map` 覆盖全部图幅；`panels`/`panel-window`/`separate-map` 只列实际参与的图幅。
static func panels_of(area: Dictionary) -> Array:
	match str(area.get("kind", "")):
		"all-map":
			return PANELS.duplicate()
		"panels":
			return (area.get("panels", []) as Array).duplicate()
		"panel-window":
			return [str(area.get("panel"))]
	return []


## 图幅窗口是否包含印刷列/行；非 `panel-window` 返回 false。
static func window_contains(area: Dictionary, column: int, row: int) -> bool:
	if str(area.get("kind", "")) != "panel-window":
		return false
	var columns: Array = area.get("columns", [])
	var rows: Array = area.get("rows", [])
	if columns.size() != 2 or rows.size() != 2:
		return false
	return column >= int(columns[0]) and column <= int(columns[1]) \
		and row >= int(rows[0]) and row <= int(rows[1])


## 数据面缺口：`scenario-pack` 的六个文件是否齐全只登记清单，读盘由导入层负责。
static func missing_data_files(entry: Dictionary) -> Array:
	var data: Dictionary = entry.get("data", {})
	if str(data.get("source", "")) != "scenario-pack":
		return []
	var files: Array = data.get("files", [])
	var missing: Array = []
	for name: String in DATA_FILES:
		if not files.has(name):
			missing.append(name)
	return missing


static func _validate_entry(row: Dictionary, at: String, by_id: Dictionary, numbers: Dictionary, errors: Array) -> void:
	var id := str(row.get("scenarioId", ""))
	if not _valid_scenario_id(id):
		errors.append(_error("registry_scenario_id", at + ".scenarioId", "剧本号须形如 0N-name"))
	elif by_id.has(id):
		errors.append(_error("registry_duplicate_id", at + ".scenarioId", "剧本号 %s 重复" % id))
	var number: Variant = row.get("number")
	if not number is int or int(number) < 1 or int(number) > 9:
		errors.append(_error("registry_number", at + ".number", "number 须为 1–9 的整数"))
	elif numbers.has(int(number)):
		errors.append(_error("registry_duplicate_number", at + ".number", "number %d 重复" % int(number)))
	else:
		numbers[int(number)] = true
	var playable: Variant = row.get("playable")
	if not playable is bool:
		errors.append(_error("registry_playable", at + ".playable", "playable 须为布尔值"))
	var status := str(row.get("dataStatus", ""))
	if not DATA_STATUSES.has(status):
		errors.append(_error("registry_data_status", at + ".dataStatus", "未知数据状态 %s" % status))
	if playable == true and status != "wired":
		errors.append(_error("registry_playable_status", at + ".dataStatus", "playable 为真时数据状态须为 wired"))
	_validate_play_area(row.get("playArea"), at + ".playArea", id, errors)
	_validate_data(row.get("data"), at + ".data", id, status, errors)
	var victory: Variant = row.get("victory")
	if not victory is Dictionary or not VICTORY_RULES.has(str(victory.get("rule", ""))):
		errors.append(_error("registry_victory", at + ".victory.rule", "未知胜利口径"))
	if not EVENT_TABLES.has(str(row.get("events", ""))):
		errors.append(_error("registry_events", at + ".events", "未知事件表声明"))
	if _valid_scenario_id(id) and not by_id.has(id):
		by_id[id] = row


static func _validate_play_area(area: Variant, at: String, scenario_id: String, errors: Array) -> void:
	if not area is Dictionary:
		errors.append(_error("registry_play_area", at, "playArea 须为对象"))
		return
	var kind := str(area.get("kind", ""))
	if not PLAY_AREA_KINDS.has(kind):
		errors.append(_error("registry_play_area_kind", at + ".kind", "未知可玩区类型 %s" % kind))
		return
	match kind:
		"panels":
			var panels: Variant = area.get("panels")
			if not panels is Array or panels.is_empty():
				errors.append(_error("registry_panels", at + ".panels", "panels 须为非空列表"))
				return
			var seen := {}
			for panel: Variant in panels:
				if not PANELS.has(str(panel)):
					errors.append(_error("registry_panel_unknown", at + ".panels", "未知图幅 %s" % str(panel)))
				elif seen.has(str(panel)):
					errors.append(_error("registry_panel_duplicate", at + ".panels", "图幅 %s 重复" % str(panel)))
				else:
					seen[str(panel)] = true
		"panel-window":
			if not PANELS.has(str(area.get("panel", ""))):
				errors.append(_error("registry_panel_unknown", at + ".panel", "未知图幅 %s" % str(area.get("panel"))))
			_validate_bounds(area.get("columns"), at + ".columns", errors)
			_validate_bounds(area.get("rows"), at + ".rows", errors)
		"separate-map":
			if not area.get("map") is String or str(area.get("map", "")).is_empty():
				errors.append(_error("registry_separate_map", at + ".map", "separate-map 须给出图名"))
	if scenario_id == "01-dnepr-battles" and kind != "all-map":
		errors.append(_error("registry_equivalence", at + ".kind", "01 与 play-area.ts 一致，须为 all-map"))
	if scenario_id == "09-kirovograd-armor-defense" and kind != "panel-window":
		errors.append(_error("registry_equivalence", at + ".kind", "09 与 play-area.ts 一致，须为 panel-window"))


static func _validate_bounds(bounds: Variant, at: String, errors: Array) -> void:
	if not bounds is Array or bounds.size() != 2:
		errors.append(_error("registry_bounds", at, "须为 [下限, 上限]"))
		return
	var low: Variant = bounds[0]
	var high: Variant = bounds[1]
	if not low is int or not high is int or int(low) < 1 or int(high) < int(low) or int(high) > 99:
		errors.append(_error("registry_bounds", at, "须满足 1 ≤ 下限 ≤ 上限 ≤ 99"))


static func _validate_data(data: Variant, at: String, scenario_id: String, status: String, errors: Array) -> void:
	if not data is Dictionary:
		errors.append(_error("registry_data", at, "data 须为对象"))
		return
	var source := str(data.get("source", ""))
	if not DATA_SOURCES.has(source):
		errors.append(_error("registry_data_source", at + ".source", "未知数据来源 %s" % source))
	if not data.get("files") is Array:
		errors.append(_error("registry_data_files", at + ".files", "files 须为列表"))
	var pack := str(data.get("pack", ""))
	if source == "scenario-pack":
		if pack != scenario_id:
			errors.append(_error("registry_data_pack", at + ".pack", "数据包名须与剧本号一致"))
		var files: Variant = data.get("files", [])
		if files is Array:
			for name: Variant in files:
				if not DATA_FILES.has(str(name)):
					errors.append(_error("registry_data_file_unknown", at + ".files", "未知数据文件 %s" % str(name)))
		if status != "data-pack" and status != "declared" and status != "wired":
			errors.append(_error("registry_data_status", at, "数据包剧本须标 data-pack、declared 或 wired"))


static func _valid_scenario_id(value: String) -> bool:
	if value.length() < 4:
		return false
	if not (value.substr(0, 2) in ["01", "02", "03", "04", "05", "06", "07", "08", "09"]):
		return false
	return value[2] == "-" and value.substr(3) == value.substr(3).to_lower()


static func _error(code: String, path: String, message: String) -> Dictionary:
	return {"code": code, "path": path, "message": message}


static func _success(rows: Array, by_id: Dictionary) -> Dictionary:
	return Result.success({"scenarios": rows, "byId": by_id})


static func _failure(errors: Array) -> Dictionary:
	var result := Result.failure(str(errors[0].code), str(errors[0].message))
	result["errors"] = errors
	return result
