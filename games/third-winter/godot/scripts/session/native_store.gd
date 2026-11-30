extends RefCounted

## 08 原生正式存档：信封/原子写入/续档校验，对照 desktop/local/store.mjs 的
## replaceLocalJson / readLocalJson / restoreLocalScorpion / localScorpionEnvelope。
## 另带信封版本迁移、跨窗口写锁与槽位列表；旧档缺字段按历史默认值补齐，超出当前版本的档明确拒绝。

const Rng := preload("res://scripts/core/rng.gd")
const Result := preload("res://scripts/core/result.gd")

const VERSION := 2
const SCENARIO := "scorpion"
const MAX_SAFE_INTEGER := 9007199254740991
const LOCK_SUFFIX := ".lock"
const LOCK_STALE_SECONDS := 120
const LEGACY_SERIES_RULES := {"version": "4.3", "implementationVersion": 1,
	"options": {"proportionalLoss": false, "supplyCaches": false}}


static func envelope(record: Dictionary, fingerprint: String, series_rules: Dictionary = LEGACY_SERIES_RULES) -> Dictionary:
	return {"version": VERSION, "scenario": SCENARIO, "fingerprint": fingerprint,
		"seriesRules": series_rules, "savedAt": int(Time.get_unix_time_from_system()), "record": record}


## 信封迁移：v1 及更早的档补齐 version/scenario/seriesRules/savedAt；更高版本不猜字段。
## modified_at 是文件修改时间，用来补旧档缺失的 savedAt；传 0 时取当前时间。
static func migrate(saved: Variant, modified_at: int = 0) -> Dictionary:
	if not saved is Dictionary:
		return Result.failure("save_envelope", "存档不是有效的信封")
	var value: Dictionary = saved.duplicate(true)
	var raw_version: Variant = value.get("version", 0)
	if not _is_counter(raw_version):
		return Result.failure("save_version", "存档版本号无法识别")
	var version := int(raw_version)
	if version > VERSION:
		return Result.failure("save_version", "存档版本高于当前客户端，请更新后再读取。原存档已保留。")
	value.version = VERSION
	var scenario: Variant = value.get("scenario")
	if not scenario is String or str(scenario).is_empty():
		value.scenario = SCENARIO
	var series_rules: Variant = value.get("seriesRules")
	if not series_rules is Dictionary:
		value.seriesRules = LEGACY_SERIES_RULES.duplicate(true)
	var saved_at: Variant = value.get("savedAt")
	if not _is_counter(saved_at) or int(saved_at) <= 0:
		value.savedAt = modified_at if modified_at > 0 else int(Time.get_unix_time_from_system())
	return Result.success(value)


## 原子写入：先写同目录临时文件再 rename，失败不留半截存档。
## 写盘前取同目录写锁，避免两个窗口同时写同一槽；锁只保护写手，不阻塞读档与列表。
static func save(path: String, record: Dictionary, fingerprint: String,
		series_rules: Dictionary = LEGACY_SERIES_RULES) -> Dictionary:
	var dir := path.get_base_dir()
	var made := DirAccess.make_dir_recursive_absolute(dir)
	if made != OK and made != ERR_ALREADY_EXISTS:
		return Result.failure("save_dir", "无法创建存档目录：%s" % dir)
	var lock := _acquire(path)
	if not lock.ok:
		return lock
	var outcome := _write(path, record, fingerprint, series_rules)
	_release(str(lock.value.path), str(lock.value.token))
	return outcome


static func _write(path: String, record: Dictionary, fingerprint: String,
		series_rules: Dictionary) -> Dictionary:
	var dir := path.get_base_dir()
	var pending := dir.path_join(".scorpion-%d-%d.tmp" % [OS.get_process_id(), Time.get_ticks_usec()])
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return Result.failure("save_write", "无法写入存档临时文件：%s" % pending)
	var body := envelope(record, fingerprint, series_rules)
	file.store_string(JSON.stringify(body, "", false))
	file.flush()
	file.close()
	var renamed := DirAccess.rename_absolute(pending, path)
	if renamed != OK:
		DirAccess.remove_absolute(pending)
		return Result.failure("save_rename", "无法落盘存档：%s" % path)
	return Result.success({"path": path, "savedAt": body.savedAt})


## 锁是咨询式的：同机同槽只允许一个写手。存活进程的锁拒绝写入；
## 超过 LOCK_STALE_SECONDS 或进程已退出的锁视为残留，可接管。
static func _acquire(path: String) -> Dictionary:
	var lock_path := path + LOCK_SUFFIX
	if FileAccess.file_exists(lock_path):
		if _lock_active(JSON.parse_string(FileAccess.get_file_as_string(lock_path))):
			return Result.failure("save_locked", "另一个窗口正在写入此存档。请稍后重试。")
		DirAccess.remove_absolute(lock_path)
	var token := "%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(lock_path, FileAccess.WRITE)
	if file == null:
		return Result.failure("save_lock_write", "无法创建存档锁：%s" % lock_path)
	file.store_string(JSON.stringify({"pid": OS.get_process_id(),
		"at": int(Time.get_unix_time_from_system()), "token": token}))
	file.flush()
	file.close()
	var verify: Variant = JSON.parse_string(FileAccess.get_file_as_string(lock_path))
	if not verify is Dictionary or str(verify.get("token", "")) != token:
		return Result.failure("save_locked", "另一个窗口正在写入此存档。请稍后重试。")
	return Result.success({"path": lock_path, "token": token})


static func _lock_active(parsed: Variant) -> bool:
	if not parsed is Dictionary:
		return false
	var at := int(parsed.get("at", 0))
	if at <= 0 or int(Time.get_unix_time_from_system()) - at >= LOCK_STALE_SECONDS:
		return false
	var pid := int(parsed.get("pid", 0))
	if pid <= 0:
		return false
	if pid == OS.get_process_id():
		return true
	return OS.is_process_running(pid)


static func _release(lock_path: String, token: String) -> void:
	if not FileAccess.file_exists(lock_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(lock_path))
	if parsed is Dictionary and str(parsed.get("token", "")) == token:
		DirAccess.remove_absolute(lock_path)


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
	var migrated := migrate(saved)
	if not migrated.ok:
		return migrated
	saved = migrated.value
	if str(saved.get("scenario", "")) != SCENARIO or str(saved.get("fingerprint", "")) != fingerprint:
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


## 槽位列表：只报能解析且可迁移的存档，按 savedAt 倒序。坏档、锁文件与临时文件不出现。
static func slots(dir: String) -> Array:
	var found: Array = []
	var access := DirAccess.open(dir)
	if access == null:
		return found
	for name: String in access.get_files():
		if not name.ends_with(".json"):
			continue
		var info := metadata(dir.path_join(name))
		if info.ok and info.value is Dictionary:
			found.append(info.value)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.savedAt) > int(b.savedAt))
	return found


## 单词槽元信息：不加载对局记录，只读信封字段；旧档的 savedAt 用文件修改时间补齐。
static func metadata(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return Result.failure("save_missing", "存档不存在：%s" % path)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return Result.failure("save_parse", "存档无法解析：%s" % path)
	var migrated := migrate(parsed, int(FileAccess.get_modified_time(path)))
	if not migrated.ok:
		return migrated
	var value: Dictionary = migrated.value
	var record: Variant = value.get("record")
	if not record is Dictionary:
		return Result.failure("save_record", "存档的对局记录不完整")
	var revision: Variant = record.get("revision", 0)
	return Result.success({
		"path": path,
		"name": path.get_file(),
		"scenario": str(value.get("scenario", "")),
		"revision": int(revision) if _is_counter(revision) else 0,
		"fingerprint": str(value.get("fingerprint", "")),
		"savedAt": int(value.get("savedAt", 0)),
	})


static func _is_counter(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0 and value == floor(value)
