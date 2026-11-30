extends RefCounted

## OCS v4.3 18–19 海军用例留痕：45 条 TypeScript 用例逐条对应到 GDScript 用例函数，
## 并登记 TS 侧缺失的 18.2c、18.4d（不凭空补）。清单：tests/vectors/naval_cases.json。

const ManifestPath := "res://tests/vectors/naval_cases.json"
const CaseDir := "res://tests/cases/"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var text := FileAccess.get_file_as_string(ManifestPath)
	expect.call(not text.is_empty(), "海军用例留痕清单可读")
	var parsed: Variant = JSON.parse_string(text)
	expect.call(parsed is Dictionary, "留痕清单是 JSON 对象")
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed
	var tests: Array = data.get("tests", [])
	expect.call(int(data.get("count", 0)) == 45 and tests.size() == 45, "45 条 TS 用例全部留痕")

	var names := {}
	var per_file := {}
	for value: Variant in tests:
		var entry: Dictionary = value
		var name := str(entry.get("name", ""))
		var file := str(entry.get("case", ""))
		var func_name := str(entry.get("func", ""))
		expect.call(not names.has(name), "用例名不重复：%s" % name)
		names[name] = true
		per_file[file] = int(per_file.get(file, 0)) + 1
		var source := FileAccess.get_file_as_string(CaseDir + file)
		expect.call(source.contains("static func %s(" % func_name), "%s 对应 %s" % [name, func_name])

	for file: String in per_file:
		var source := FileAccess.get_file_as_string(CaseDir + file)
		var actual := 0
		for line: String in source.split("\n"):
			if line.begins_with("static func _test_"):
				actual += 1
		expect.call(actual == int(per_file[file]), "%s 用例函数数 %d" % [file, int(per_file[file])])

	var pending: Array = data.get("pendingRules", [])
	var pending_ids := []
	for value: Variant in pending:
		var entry: Dictionary = value
		pending_ids.append(str(entry.get("rule", "")))
	expect.call(pending_ids == ["18.2c", "18.4d"], "TS 缺的 18.2c／18.4d 登记待补")
