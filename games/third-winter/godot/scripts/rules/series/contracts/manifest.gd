extends RefCounted

## 作品包与剧本包的清单结构（work.json / scenario.json）。
## 清单只声明"谁、适用哪版通规、已接哪些规则点、数据指纹、剧本状态"，不承载规则实现。
## 开局按清单校验：版本不符、缺提供项、指纹不符即失败，不静默兜底。
## TypeScript 镜像：packages/series/src/contracts/manifest.ts（同错误码）。

const Result := preload("res://scripts/core/result.gd")
const VERSION := "4.3"
const SCHEMA_VERSION := 1


static func validate_work(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return _fail("work", "work.json 必须是对象")
	var manifest: Dictionary = value
	if manifest.get("schemaVersion") != SCHEMA_VERSION:
		return _fail("schema-version", "清单 schemaVersion 必须是 %d" % SCHEMA_VERSION)
	var work_id := str(manifest.get("workId", ""))
	var pattern := RegEx.new()
	pattern.compile("^[a-z][a-z0-9-]*$")
	if pattern.search(work_id) == null:
		return _fail("workId", "workId 必须是小写 kebab-case")
	var name := str(manifest.get("name", ""))
	if name.strip_edges() == "":
		return _fail("name", "name 必须是非空字符串")
	var series: Variant = manifest.get("series")
	if not series is Dictionary:
		return _fail("series.version", "series 必须是对象")
	if str(series.get("version", "")) != VERSION:
		return _fail("series.version", "作品清单必须声明 OCS v%s" % VERSION)
	var implementation: Variant = series.get("implementationVersion")
	if not implementation is int or int(implementation) < 1:
		return _fail("series.implementationVersion", "实现版本必须是正整数")
	var work_rules: Variant = manifest.get("workRules")
	if not work_rules is Dictionary:
		return _fail("workRules.prefix", "workRules 必须是对象")
	for field: String in ["prefix", "version", "document"]:
		if str(work_rules.get(field, "")).strip_edges() == "":
			return _fail("workRules.%s" % field, "workRules.%s 必须是非空字符串" % field)
	var capabilities: Variant = manifest.get("capabilities")
	if not capabilities is Array or capabilities.is_empty():
		return _fail("capabilities", "capabilities 必须是非空字符串数组")
	for index: int in capabilities.size():
		if not capabilities[index] is String or str(capabilities[index]).strip_edges() == "":
			return _fail("capabilities[%d]" % index, "capabilities 项必须是非空字符串")
	var data_check := _data_ref(manifest.get("data"))
	if not data_check.ok:
		return data_check
	var raw_scenarios: Variant = manifest.get("scenarios")
	if not raw_scenarios is Array:
		return _fail("scenarios", "scenarios 必须是数组")
	var scenarios: Array = []
	for index: int in raw_scenarios.size():
		var item: Variant = raw_scenarios[index]
		if not item is Dictionary:
			return _fail("scenarios[%d]" % index, "scenarios 项必须是对象")
		var scenario_id := str(item.get("scenarioId", ""))
		var id_pattern := RegEx.new()
		id_pattern.compile("^\\d{2}-[a-z0-9-]+$")
		if id_pattern.search(scenario_id) == null:
			return _fail("scenarios.id", "剧本 id %s 必须是 两位序号-kebab" % scenario_id)
		var expected_path := "scenarios/%s/scenario.json" % scenario_id
		if str(item.get("path", "")) != expected_path:
			return _fail("scenarios.path", "剧本 %s 的清单路径应为 %s" % [scenario_id, expected_path])
		var declared_status := str(item.get("status", ""))
		if declared_status != "playable" and declared_status != "declared":
			return _fail("status", "剧本状态必须是 playable 或 declared，收到 %s" % declared_status)
		for existing: Dictionary in scenarios:
			if str(existing.scenarioId) == scenario_id:
				return _fail("scenarios.id", "剧本 id 重复")
		scenarios.append({"scenarioId": scenario_id, "path": expected_path, "status": declared_status})
	return Result.success({"schemaVersion": SCHEMA_VERSION, "workId": work_id, "name": name,
		"series": {"version": VERSION, "implementationVersion": int(implementation)},
		"workRules": {"prefix": str(work_rules.prefix), "version": str(work_rules.version),
			"document": str(work_rules.document)},
		"capabilities": capabilities, "data": data_check.value, "scenarios": scenarios})


static func validate_scenario(value: Variant, work_id: String, known_capabilities: Array = []) -> Dictionary:
	if not value is Dictionary:
		return _fail("scenario", "scenario.json 必须是对象")
	var manifest: Dictionary = value
	if manifest.get("schemaVersion") != SCHEMA_VERSION:
		return _fail("schema-version", "清单 schemaVersion 必须是 %d" % SCHEMA_VERSION)
	var scenario_id := str(manifest.get("scenarioId", ""))
	var id_pattern := RegEx.new()
	id_pattern.compile("^\\d{2}-[a-z0-9-]+$")
	if id_pattern.search(scenario_id) == null:
		return _fail("scenarioId", "剧本 id %s 必须是 两位序号-kebab" % scenario_id)
	if str(manifest.get("workId", "")) != work_id:
		return _fail("workId", "剧本 %s 的 workId 与作品清单不一致" % scenario_id)
	if str(manifest.get("seriesVersion", "")) != VERSION:
		return _fail("seriesVersion", "剧本必须声明 OCS v%s" % VERSION)
	var implementation: Variant = manifest.get("implementationVersion")
	if not implementation is int or int(implementation) < 1:
		return _fail("implementationVersion", "实现版本必须是正整数")
	var required: Variant = manifest.get("requiredSeriesRules")
	if not required is Array or required.is_empty():
		return _fail("requiredSeriesRules", "requiredSeriesRules 必须是非空字符串数组")
	for rule: Variant in required:
		if not rule is String or str(rule).strip_edges() == "":
			return _fail("requiredSeriesRules", "requiredSeriesRules 项必须是非空字符串")
		if not known_capabilities.is_empty() and not known_capabilities.has(rule):
			return _fail("requiredSeriesRules", "剧本 %s 要求未接通的规则点 %s" % [scenario_id, str(rule)])
	var declared_status := str(manifest.get("status", ""))
	if declared_status != "playable" and declared_status != "declared":
		return _fail("status", "剧本状态必须是 playable 或 declared，收到 %s" % declared_status)
	var provides: Variant = manifest.get("provides")
	if not provides is Array or provides.is_empty():
		return _fail("provides", "provides 必须是非空字符串数组")
	for name: Variant in provides:
		if not name is String or str(name).strip_edges() == "":
			return _fail("provides", "provides 项必须是非空字符串")
	var data_check := _data_ref(manifest.get("data"))
	if not data_check.ok:
		return data_check
	return Result.success({"schemaVersion": SCHEMA_VERSION, "scenarioId": scenario_id, "workId": work_id,
		"name": str(manifest.get("name", "")), "status": declared_status, "seriesVersion": VERSION,
		"implementationVersion": int(implementation), "requiredSeriesRules": required,
		"provides": provides, "data": data_check.value})


static func _data_ref(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return _fail("data.version", "data 必须是对象")
	var version := str(value.get("version", ""))
	if version.strip_edges() == "":
		return _fail("data.version", "data.version 必须是非空字符串")
	var fingerprint := str(value.get("fingerprint", ""))
	var pattern := RegEx.new()
	pattern.compile("^[A-Za-z0-9][A-Za-z0-9._:-]*$")
	if pattern.search(fingerprint) == null:
		return _fail("data.fingerprint", "数据指纹 %s 含非法字符" % fingerprint)
	return Result.success({"version": version, "fingerprint": fingerprint})


static func _fail(field: String, message: String) -> Dictionary:
	return Result.failure("series:manifest-%s" % field, message)
