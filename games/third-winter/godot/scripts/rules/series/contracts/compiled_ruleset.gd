extends RefCounted

## OCS v4.3 通规规则集：三层覆盖（剧本 > 专规 > 通规）的一次性编译与来源追溯。
## 契约要点：
## 1) 每个生效值都是 {value, layer, rule}；拒绝是 {code, message, layer, rule}。
## 2) 覆盖只认已登记键或显式 add；rule 前缀必须与层一致；剧本不得改通规表。
## 3) 编译即冻结；缺 provide 或版本不符在开局失败，不做运行期兜底。
## TypeScript 镜像：packages/series/src/contracts/ruleset.ts（同错误码）。

const Result := preload("res://scripts/core/result.gd")
const Constants := preload("res://scripts/rules/series/constants.gd")

const VERSION := "4.3"
const SERIES_RULE_PREFIX := "OCS v4.3"
const LAYER_ORDER := {"series": 0, "work": 1, "scenario": 2}

## 通规表只登记"有哪些表、依据哪条"；表值由数据层装载后传给 compile。
const TABLES := {
	"crt": {"rule": "OCS v4.3 §9.9", "overridableAt": []},
	"barrage": {"rule": "OCS v4.3 §9.4", "overridableAt": []},
	"facility": {"rule": "OCS v4.3 §13.8d", "overridableAt": []},
	"alt": {"rule": "OCS v4.3 §18.5f", "overridableAt": []},
	"portDamage": {"rule": "OCS v4.3 §19.0b", "overridableAt": []},
}


static func compile(series_version: Variant, overlays: Array,
		series_tables: Dictionary = {}, required_provides: Array = []) -> Dictionary:
	if not series_version is String or series_version != VERSION:
		return Result.failure("series:ruleset-version",
			"通规版本 %s 不受支持，当前仅支持 OCS v%s" % [str(series_version), VERSION])
	var constants := {}
	for key: String in Constants.VALUES:
		var entry: Dictionary = Constants.VALUES[key]
		var rule := str(entry.get("rule", ""))
		if not rule.begins_with(SERIES_RULE_PREFIX):
			return Result.failure("series:ruleset-rule-prefix",
				"通规常量 %s 的条款缺少 %s 前缀" % [key, SERIES_RULE_PREFIX])
		constants[key] = {"value": entry.value, "layer": "series", "rule": rule, "added": false}
	var tables := {}
	for id: String in TABLES:
		var entry: Dictionary = TABLES[id]
		var rule := str(entry.get("rule", ""))
		if not rule.begins_with(SERIES_RULE_PREFIX):
			return Result.failure("series:ruleset-rule-prefix",
				"通规表 %s 的条款缺少 %s 前缀" % [id, SERIES_RULE_PREFIX])
		tables[id] = {"value": series_tables.get(id), "layer": "series", "rule": rule}
	var judges := {}
	var provides := {}
	var previous := ""
	for overlay_value: Variant in overlays:
		if not overlay_value is Dictionary:
			return Result.failure("series:ruleset-layer", "覆盖层必须是对象")
		var overlay: Dictionary = overlay_value
		var check := _validate_overlay(overlay, previous)
		if not check.ok:
			return check
		previous = str(overlay.layer)
		var constants_check := _apply_constants(overlay, constants)
		if not constants_check.ok:
			return constants_check
		var tables_check := _apply_tables(overlay, tables)
		if not tables_check.ok:
			return tables_check
		var judges_check := _apply_judges(overlay, judges)
		if not judges_check.ok:
			return judges_check
		var provides_value: Variant = overlay.get("provides", {})
		if not provides_value is Dictionary:
			return Result.failure("series:ruleset-missing-provide", "覆盖层的 provides 必须是对象")
		for name: String in provides_value:
			provides[name] = {"value": provides_value[name], "layer": str(overlay.layer), "rule": str(overlay.rulePrefix)}
	for name: Variant in required_provides:
		if not provides.has(name):
			return Result.failure("series:ruleset-missing-provide", "开局缺少必需提供项 %s" % str(name))
	var compiled := {
		"version": VERSION,
		"workId": _overlay_id(overlays, "work"),
		"scenarioId": _overlay_id(overlays, "scenario"),
		"constants": constants,
		"tables": tables,
		"judges": judges,
		"provides": provides,
	}
	_freeze(compiled)
	return Result.success(compiled)


static func constant(compiled: Dictionary, key: String) -> Dictionary:
	var constants: Dictionary = compiled.constants
	if not constants.has(key):
		return Result.failure("series:ruleset-unknown-key", "未登记的通规常量 %s" % key)
	var entry: Dictionary = constants[key]
	return Result.success({"value": entry.value, "layer": entry.layer, "rule": entry.rule})


static func table(compiled: Dictionary, id: String) -> Dictionary:
	var tables: Dictionary = compiled.tables
	if not tables.has(id):
		return Result.failure("series:ruleset-unknown-key", "未登记的通规表 %s" % id)
	var entry: Dictionary = tables[id]
	return Result.success({"value": entry.value, "layer": entry.layer, "rule": entry.rule})


## 否决链按 专规 → 剧本 顺序执行；返回 null 表示无人否决。
static func veto(compiled: Dictionary, hook: String, facts: Variant) -> Dictionary:
	var judges: Dictionary = compiled.judges
	for judge: Dictionary in judges.get(hook, []):
		var outcome: Variant = judge.veto.call(facts)
		if outcome == null:
			continue
		if not outcome is Dictionary:
			return Result.failure("series:ruleset-code-prefix", "否决结果必须是 {code, message}")
		var code := str(outcome.get("code", ""))
		if not code.begins_with(str(judge.codePrefix)):
			return Result.failure("series:ruleset-code-prefix",
				"拒绝码 %s 缺少 %s 前缀 %s" % [code, judge.layer, judge.codePrefix])
		return Result.success({"code": code, "message": str(outcome.get("message", "")),
			"layer": judge.layer, "rule": judge.rule})
	return Result.success(null)


static func describe(compiled: Dictionary) -> Dictionary:
	var constant_entries := {}
	var constants: Dictionary = compiled.constants
	for key: String in constants:
		constant_entries[key] = {"layer": constants[key].layer, "rule": constants[key].rule}
	var table_entries := {}
	var tables: Dictionary = compiled.tables
	for id: String in tables:
		table_entries[id] = {"layer": tables[id].layer, "rule": tables[id].rule}
	var judge_entries := {}
	var judges: Dictionary = compiled.judges
	for hook: String in judges:
		var chain: Array = []
		for judge: Dictionary in judges[hook]:
			chain.append({"layer": judge.layer, "rule": judge.rule})
		judge_entries[hook] = chain
	return {"seriesVersion": compiled.version, "workId": compiled.workId,
		"scenarioId": compiled.scenarioId, "constants": constant_entries,
		"tables": table_entries, "judges": judge_entries, "provides": compiled.provides.keys()}


static func _overlay_id(overlays: Array, layer: String) -> Variant:
	for overlay: Dictionary in overlays:
		if overlay.layer == layer:
			return overlay.id
	return null


static func _validate_overlay(overlay: Dictionary, previous: String) -> Dictionary:
	var layer := str(overlay.get("layer", ""))
	if not LAYER_ORDER.has(layer) or layer == "series":
		return Result.failure("series:ruleset-layer", "未知覆盖层 %s" % layer)
	var id := str(overlay.get("id", ""))
	if id == "":
		return Result.failure("series:ruleset-layer", "%s 覆盖缺少 id" % layer)
	if previous != "" and int(LAYER_ORDER[layer]) <= int(LAYER_ORDER[previous]):
		return Result.failure("series:ruleset-layer", "覆盖层顺序必须是 专规 → 剧本，收到 %s → %s" % [previous, layer])
	var rule_prefix := str(overlay.get("rulePrefix", ""))
	if rule_prefix == "" or rule_prefix.begins_with(SERIES_RULE_PREFIX):
		return Result.failure("series:ruleset-rule-prefix", "%s 覆盖的条款前缀 %s 非法" % [layer, rule_prefix])
	var code_prefix := str(overlay.get("codePrefix", ""))
	if layer == "work":
		var pattern := RegEx.new()
		pattern.compile("^[a-z]{2,8}:$")
		if pattern.search(code_prefix) == null:
			return Result.failure("series:ruleset-code-prefix", "作品覆盖的拒绝码前缀应为 作品缩写:")
	elif code_prefix != "s%s:" % id.substr(0, 2):
		return Result.failure("series:ruleset-code-prefix", "剧本 %s 的拒绝码前缀应为 s%s:" % [id, id.substr(0, 2)])
	return Result.success(true)


static func _overlay_rule(overlay: Dictionary, rule_value: Variant, key: String) -> Dictionary:
	var rule := str(rule_value) if rule_value != null else ""
	if rule.strip_edges() == "":
		return Result.failure("series:ruleset-rule-missing", "%s 覆盖 %s 缺少条款来源" % [overlay.layer, key])
	if not rule.begins_with(str(overlay.rulePrefix)):
		return Result.failure("series:ruleset-rule-prefix",
			"%s 覆盖 %s 的条款 %s 不属于 %s" % [overlay.layer, key, rule, overlay.rulePrefix])
	if rule.begins_with(SERIES_RULE_PREFIX):
		return Result.failure("series:ruleset-rule-prefix",
			"%s 覆盖 %s 不得引用通规条款 %s" % [overlay.layer, key, rule])
	return Result.success(rule)


static func _apply_constants(overlay: Dictionary, constants: Dictionary) -> Dictionary:
	var overrides: Variant = overlay.get("constants", {})
	if not overrides is Dictionary:
		return Result.failure("series:ruleset-constant-missing", "%s 覆盖的常量化必须是对象" % overlay.layer)
	for key: String in overrides:
		var override: Dictionary = overrides[key]
		var rule_result := _overlay_rule(overlay, override.get("rule"), key)
		if not rule_result.ok:
			return rule_result
		var rule: String = rule_result.value
		var has_value := override.has("value")
		var has_add := override.has("add")
		if not constants.has(key):
			if not has_add:
				return Result.failure("series:ruleset-unknown-constant", "%s 覆盖 %s 未登记且未声明 add" % [overlay.layer, key])
			if has_value:
				return Result.failure("series:ruleset-constant-add-forbidden",
					"%s 覆盖 %s 不能同时给 value 与 add" % [overlay.layer, key])
			constants[key] = {"value": override.add, "layer": overlay.layer, "rule": rule, "added": true}
			continue
		if has_add:
			return Result.failure("series:ruleset-constant-add-forbidden", "%s 覆盖 %s 已存在，不能 add" % [overlay.layer, key])
		if not has_value:
			return Result.failure("series:ruleset-constant-missing", "%s 覆盖 %s 缺少 value" % [overlay.layer, key])
		var current: Dictionary = constants[key]
		var allowed := false
		if current.added:
			allowed = str(current.layer) == "work"
		else:
			var registered: Dictionary = Constants.entry(key)
			allowed = registered.get("overridableAt", []).has(str(overlay.layer))
		if not allowed:
			return Result.failure("series:ruleset-override-forbidden",
				"%s 不得覆盖 %s（%s 已定值）" % [overlay.layer, key, current.layer])
		constants[key] = {"value": override.value, "layer": overlay.layer, "rule": rule, "added": current.added}
	return Result.success(true)


static func _apply_tables(overlay: Dictionary, tables: Dictionary) -> Dictionary:
	var overrides: Variant = overlay.get("tables", {})
	if not overrides is Dictionary:
		return Result.failure("series:ruleset-table-unknown", "%s 覆盖的表必须是对象" % overlay.layer)
	for id: String in overrides:
		var override: Dictionary = overrides[id]
		var rule_result := _overlay_rule(overlay, override.get("rule"), id)
		if not rule_result.ok:
			return rule_result
		if not tables.has(id):
			return Result.failure("series:ruleset-table-unknown", "%s 覆盖未登记的表 %s" % [overlay.layer, id])
		if not TABLES[id].get("overridableAt", []).has(str(overlay.layer)):
			return Result.failure("series:ruleset-override-forbidden", "%s 不得覆盖通规表 %s" % [overlay.layer, id])
		tables[id] = {"value": override.get("value"), "layer": overlay.layer, "rule": rule_result.value}
	return Result.success(true)


static func _apply_judges(overlay: Dictionary, judges: Dictionary) -> Dictionary:
	var overrides: Variant = overlay.get("judges", {})
	if not overrides is Dictionary:
		return Result.failure("series:ruleset-judge-duplicate", "%s 覆盖的判定必须是对象" % overlay.layer)
	for hook: String in overrides:
		var judge: Dictionary = overrides[hook]
		if not judge.get("veto") is Callable:
			return Result.failure("series:ruleset-judge-duplicate", "%s 覆盖 %s 缺少 veto 回调" % [overlay.layer, hook])
		var rule_result := _overlay_rule(overlay, judge.get("rule"), hook)
		if not rule_result.ok:
			return rule_result
		var chain: Array = judges.get(hook, [])
		for existing: Dictionary in chain:
			if str(existing.layer) == str(overlay.layer):
				return Result.failure("series:ruleset-judge-duplicate", "%s 重复注册否决链 %s" % [overlay.layer, hook])
		chain.append({"layer": overlay.layer, "rule": rule_result.value,
			"codePrefix": overlay.codePrefix, "veto": judge.veto})
		judges[hook] = chain
	return Result.success(true)


static func _freeze(value: Variant) -> void:
	if value is Dictionary:
		for key in value:
			_freeze(value[key])
		value.make_read_only()
	elif value is Array:
		for item in value:
			_freeze(item)
		value.make_read_only()
