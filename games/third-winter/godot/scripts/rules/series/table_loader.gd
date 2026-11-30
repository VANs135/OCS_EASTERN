extends RefCounted

## 通规表消费入口：按表 id 读取 ocs-v43-<id>.json，交给规则集编译。
## 数据文件由数据层维护（本文件只读，不写、不复制）；候选目录由调用方按层给出。

const Result := preload("res://scripts/core/result.gd")

const FILE_TEMPLATE := "ocs-v43-%s.json"


## 依次尝试 directories；找到即返回 {value, layer:"series", rule}。
static func load_table(id: String, directories: Array, rule: String = "") -> Dictionary:
	var filename := FILE_TEMPLATE % id
	for directory: Variant in directories:
		var base := str(directory).trim_suffix("/")
		if base.is_empty():
			continue
		var path := "%s/%s" % [base, filename]
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary:
			return Result.failure("series:table-format", "通规表 %s 不是 JSON 对象" % path)
		return Result.success({"value": parsed, "layer": "series", "rule": rule})
	return Result.failure("series:table-missing", "未找到通规表 %s（候选目录 %d 个）" % [filename, directories.size()])
