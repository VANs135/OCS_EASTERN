extends RefCounted

## 08 原生正式存档：信封/原子写入/续档校验，对照 desktop/local/store.mjs 的
## replaceLocalJson / readLocalJson / restoreLocalScorpion / localScorpionEnvelope。
## 桌面端的跨窗口 pid 锁不在本层复现：Godot 客户端单实例运行，锁语义待联机切片再接。

const Rng := preload("res://scripts/core/rng.gd")
const Result := preload("res://scripts/core/result.gd")

const VERSION := 1
const SCENARIO := "scorpion"
const MAX_SAFE_INTEGER := 9007199254740991
const LEGACY_SERIES_RULES := {"version": "4.3", "implementationVersion": 1,
	"options": {"proportionalLoss": false, "supplyCaches": false}}


static func envelope(record: Dictionary, fingerprint: String, series_rules: Dictionary = LEGACY_SERIES_RULES) -> Dictionary:
	return {"version": VERSION, "scenario": SCENARIO, "fingerprint": fingerprint,
		"seriesRules": series_rules, "record": record}


## 原子写入：先写同目录临时文件再 rename，失败不留半截存档。
static func save(path: String, record: Dictionary, fingerprint: String,
		series_rules: Dictionary = LEGACY_SERIES_RULES) -> Dictionary:
	var dir := path.get_base_dir()
	var made := DirAccess.make_dir_recursive_absolute(dir)
	if made != OK and made != ERR_ALREADY_EXISTS:
		return Result.failure("save_dir", "无法创建存档目录：%s" % dir)
	var pending := dir.path_join(".scorpion-%d-%d.tmp" % [OS.get_process_id(), Time.get_ticks_usec()])
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return Result.failure("save_write", "无法写入存档临时文件：%s" % pending)
	file.store_string(JSON.stringify(envelope(record, fingerprint, series_rules), "", false))
	file.flush()
	file.close()
	var renamed := DirAccess.rename_absolute(pending, path)
	if renamed != OK:
		DirAccess.remove_absolute(pending)
		return Result.failure("save_rename", "无法落盘存档：%s" % path)
	return Result.success({"path": path})


## 缺档读作 null（对照 readLocalJson 的 ENOENT→undefined）；坏 JSON 如实报错。
## JSON 读回一律是 float，统一归一成 int，续档记录才与内存中的权威记录同型、可逐字段比较。
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return Result.success(null)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return Result.failure("save_parse", "存档无法解析：%s" % path)
	return Result.success(_normalize_numbers(parsed))


static func _normalize_numbers(value: Variant) -> Variant:
	if value is Dictionary:
		for key: String in value:
			value[key] = _normalize_numbers(value[key])
	elif value is Array:
		for index in value.size():
			value[index] = _normalize_numbers(value[index])
	elif value is float and absf(value) <= MAX_SAFE_INTEGER and value == floorf(value):
		return int(value)
	return value


## 续档校验：剧本/版本/指纹、修订与回执逐条对齐、骰序可回放、算子格号在本机地图内。
## 原生数据包自带算子快照而无外部 catalog.definitions，故只校验 definition 非空字符串。
static func restore(saved: Variant, fingerprint: String, data: Dictionary) -> Dictionary:
	if not saved is Dictionary or int(saved.get("version", 0)) != VERSION \
			or str(saved.get("scenario", "")) != SCENARIO or str(saved.get("fingerprint", "")) != fingerprint:
		return Result.failure("save_mismatch", "存档的剧本、版本或本机资料与当前对局不同。原存档已保留。")
	var record: Variant = saved.get("record")
	if not record is Dictionary:
		return Result.failure("save_record", "存档的对局记录不完整")
	var revision: Variant = record.get("revision")
	var receipts: Variant = record.get("receipts")
	if not _is_counter(revision) or int(revision) < 0 or not receipts is Array \
			or receipts.size() != int(revision):
		return Result.failure("save_record", "存档的对局记录不完整")
	for index in range(receipts.size()):
		var receipt: Variant = receipts[index]
		if not receipt is Dictionary or int(receipt.get("revision", -1)) != index + 1:
			return Result.failure("save_record", "存档的对局记录不完整")
	var state: Variant = record.get("state")
	if not state is Dictionary or not ["setup", "playing"].has(str(state.get("kind", ""))):
		return Result.failure("save_record", "存档的对局记录不完整")
	var board: Dictionary = state if state.kind == "playing" else state.get("opening", {})
	if not board is Dictionary or not Rng.verify_rng_state(board.get("rng", {})):
		return Result.failure("save_rng", "存档中的骰序、算子或格号无法恢复")
	var hexes: Dictionary = {}
	for hex: String in data.get("hexIds", []):
		hexes[hex] = true
	var units: Variant = board.get("units")
	var pieces: Variant = board.get("pieces")
	if not units is Dictionary or not pieces is Array:
		return Result.failure("save_board", "存档中的骰序、算子或格号无法恢复")
	for id: String in units:
		var unit: Variant = units[id]
		if not unit is Dictionary or str(unit.get("definition", "")).is_empty() \
				or not hexes.has(str(unit.get("hex", ""))):
			return Result.failure("save_board", "存档中的骰序、算子或格号无法恢复")
	for piece: Variant in pieces:
		if not piece is Dictionary or str(piece.get("definition", "")).is_empty():
			return Result.failure("save_board", "存档中的骰序、算子或格号无法恢复")
		var location: Variant = piece.get("location")
		if not location is Dictionary:
			return Result.failure("save_board", "存档中的骰序、算子或格号无法恢复")
		if str(location.get("kind", "")) == "hex" and not hexes.has(str(location.get("hex", ""))):
			return Result.failure("save_board", "存档中的骰序、算子或格号无法恢复")
	var reroll: Variant = state.get("reroll")
	if reroll is Dictionary and reroll.get("current") is Dictionary:
		var draw: Variant = reroll.current.get("draw")
		if not draw is Dictionary or not Rng.verify_rng_state(draw.get("rng", {})):
			return Result.failure("save_rng", "待决重掷的骰序无法恢复")
	return Result.success(record)


static func _is_counter(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0 and value == floor(value)
