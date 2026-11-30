extends RefCounted

## 08 原生正式续档回归：信封/原子写入/续档校验/续档后逐修订对照/桥自动存档与续档启动。
## 对照 desktop/local/store.mjs 语义；状态取自真实 08 数据包与 08 交互对照，不依赖合成盘面。
## 入口契约：static func run(ctx: Dictionary) -> void。

const JsonFile := preload("res://scripts/data/json_file.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const NativeStore := preload("res://scripts/session/native_store.gd")
const NativeBridge := preload("res://scripts/session/native_bridge.gd")

const BUNDLE_REL := "../../../dist/godot/08-opening-data.json"
const VECTOR_REL := "../../../dist/godot/08-scorpion.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	var root := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var loaded := JsonFile.read(root + "/" + BUNDLE_REL)
	var vector_loaded := JsonFile.read(root + "/" + VECTOR_REL)
	if not loaded.ok or not vector_loaded.ok:
		expect.call(false, "续档用例：08 初设与交互对照可读")
		return
	var bundle: Dictionary = loaded.value.document
	var steps: Array = vector_loaded.value.document.get("steps", [])
	var dir := _scratch_dir()
	var path := dir.path_join("scorpion-08.json")
	var fingerprint := str(bundle.get("fingerprint", ""))

	var opened := LocalSession.open(bundle, 1.0)
	expect.call(opened.ok, "续档前置：原生开局")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	# 整段交互回放至部署收尾（含选子与确认），续档点取真实 playing 盘面。
	var index := 0
	while index < steps.size() and session.state().get("kind") == "setup":
		var outcome: Dictionary = session.dispatch(steps[index].get("request", {}).duplicate(true))
		expect.call(outcome.ok, "续档前置：部署步骤 %d" % index)
		if not outcome.ok:
			return
		index += 1
	expect.call(session.state().get("kind") == "playing", "续档前置：回放后进入 playing")

	var saved: Dictionary = session.save_to(path, fingerprint)
	expect.call(saved.ok, "续档：存档落盘")
	if not saved.ok:
		return
	expect.call(_no_pending_tmp(dir), "续档：原子写入不留临时文件")

	var read := NativeStore.read(path)
	expect.call(read.ok and read.value is Dictionary, "续档：存档可读回")
	if not read.ok or not read.value is Dictionary:
		return
	var restored := NativeStore.restore(read.value, fingerprint, bundle)
	expect.call(restored.ok, "续档：校验通过 · %s" % str(restored.get("errorMessage", "")))
	if not restored.ok:
		return
	expect.call(read.value.get("seriesRules") == NativeStore.LEGACY_SERIES_RULES, "续档：信封保存了实际通规版本及选项")
	var resumed := LocalSession.resume(bundle, restored.value, read.value)
	expect.call(resumed.ok, "续档：会话恢复")
	if not resumed.ok:
		return
	var twin: RefCounted = resumed.value
	var legacy: Dictionary = read.value.duplicate()
	legacy.erase("seriesRules")
	expect.call(LocalSession.resume(bundle, restored.value, legacy).ok, "续档：旧信封明确恢复 v4.3 默认通规")
	var other_rules: Dictionary = read.value.duplicate(true)
	other_rules.seriesRules.implementationVersion = 2
	var rules_mismatch := LocalSession.resume(bundle, restored.value, other_rules)
	expect.call(not rules_mismatch.ok and rules_mismatch.get("errorCode") == "save_series_rules",
		"续档：拒绝不能重建的通规实现版本")
	other_rules.seriesRules.implementationVersion = 1
	other_rules.seriesRules.options.supplyCaches = true
	var option_mismatch := LocalSession.resume(bundle, restored.value, other_rules)
	expect.call(not option_mismatch.ok and option_mismatch.get("errorCode") == "save_series_rules",
		"续档：拒绝与本局规则选项不一致的存档")
	var resume_revision: int = twin.revision()
	expect.call(twin.revision() == session.revision(), "续档：修订号一致")
	compare.call(twin.record(), session.record(), "续档：权威记录与未中断会话逐字段一致")
	compare.call(twin.view(), session.view(), "续档：恢复投影与未中断会话一致")

	# 续档后继续走子的对照：同一条合法命令（飞机整备收口）在两个会话上逐字段一致。
	var continuation := {"kind": "command", "action": {"type": "complete-refit"}}
	var a: Dictionary = session.dispatch(continuation)
	var b: Dictionary = twin.dispatch(continuation.duplicate(true))
	expect.call(a.ok and b.ok, "续档续走：complete-refit 双方接受 · %s / %s" % [
		str(a.get("errorMessage", "")), str(b.get("errorMessage", ""))])
	if a.ok and b.ok:
		# 回执 id 由各会话本地计数生成，逐字比对记录会误报；对照盘面与修订即可。
		expect.call(twin.revision() == session.revision(), "续档续走：结算后修订一致")
		compare.call(twin.state(), session.state(), "续档续走：结算后盘面一致")
		compare.call(twin.view(), session.view(), "续档续走：结算后投影一致")

	_bridge(ctx, bundle, path, fingerprint, dir, {"kind": "command", "action": {"type": "complete-refit"}}, resume_revision)
	_again_overwrite(ctx, session, path, fingerprint, dir)
	_rejections(ctx, bundle, read.value, fingerprint, path)
	_migration(ctx, read.value, fingerprint, bundle)
	_write_lock(ctx, session, path, fingerprint)
	_slots(ctx, dir, path, session.revision())


static func _again_overwrite(ctx: Dictionary, session: RefCounted, path: String, fingerprint: String, dir: String) -> void:
	var again: Dictionary = session.save_to(path, fingerprint)
	ctx.expect.call(again.ok, "续档：覆盖写接受")
	ctx.expect.call(_no_pending_tmp(dir), "续档：覆盖写不留临时文件")
	var read := NativeStore.read(path)
	ctx.expect.call(read.ok and int(read.value.record.revision) == session.revision(), "续档：覆盖写读到最新修订")


static func _rejections(ctx: Dictionary, bundle: Dictionary, saved: Dictionary, fingerprint: String, path: String) -> void:
	var expect: Callable = ctx.expect
	var bad_fingerprint := saved.duplicate(true)
	bad_fingerprint.fingerprint = "0".repeat(64)
	expect.call(not NativeStore.restore(bad_fingerprint, fingerprint, bundle).ok, "续档拒绝：指纹不符")
	var bad_version := saved.duplicate(true)
	bad_version.version = int(saved.get("version", 0)) + 1
	expect.call(not NativeStore.restore(bad_version, fingerprint, bundle).ok, "续档拒绝：更高版本")
	var bad_scenario := saved.duplicate(true)
	bad_scenario.scenario = "kirovograd"
	expect.call(not NativeStore.restore(bad_scenario, fingerprint, bundle).ok, "续档拒绝：剧本不符")
	var short_receipts := saved.duplicate(true)
	short_receipts.record.receipts = short_receipts.record.receipts.slice(0, maxi(0, short_receipts.record.receipts.size() - 1))
	expect.call(not NativeStore.restore(short_receipts, fingerprint, bundle).ok, "续档拒绝：回执缺条")
	var misorder := saved.duplicate(true)
	if misorder.record.receipts.size() >= 2:
		misorder.record.receipts[1].revision = 99
		expect.call(not NativeStore.restore(misorder, fingerprint, bundle).ok, "续档拒绝：回执修订错序")
	var bad_rng := saved.duplicate(true)
	var board: Dictionary = bad_rng.record.state if bad_rng.record.state.kind == "playing" else bad_rng.record.state.opening
	board.rng.state = int(board.rng.state) + 1
	expect.call(not NativeStore.restore(bad_rng, fingerprint, bundle).ok, "续档拒绝：骰序不可回放")
	var bad_hex := saved.duplicate(true)
	var board2: Dictionary = bad_hex.record.state if bad_hex.record.state.kind == "playing" else bad_hex.record.state.opening
	for id: String in board2.units:
		board2.units[id].hex = "zz99.99"
		break
	expect.call(not NativeStore.restore(bad_hex, fingerprint, bundle).ok, "续档拒绝：算子格号不在本机地图")
	var bad_piece := saved.duplicate(true)
	var board3: Dictionary = bad_piece.record.state if bad_piece.record.state.kind == "playing" else bad_piece.record.state.opening
	if not board3.pieces.is_empty():
		board3.pieces[0].location = {"kind": "hex", "hex": "zz99.99"}
		expect.call(not NativeStore.restore(bad_piece, fingerprint, bundle).ok, "续档拒绝：零件格号不在本机地图")
	var bad_reroll := saved.duplicate(true)
	bad_reroll.record.state.reroll = {"current": {"draw": {"rng": {"seed": 1, "state": 2, "drawCount": 3}}}}
	expect.call(not NativeStore.restore(bad_reroll, fingerprint, bundle).ok, "续档拒绝：待决重掷骰序坏")
	var missing := NativeStore.read(path.get_base_dir().path_join("absent-save.json"))
	expect.call(missing.ok and missing.value == null, "续档：缺档读作 null")
	var corrupt_path := path.get_base_dir().path_join("corrupt-save.json")
	var file := FileAccess.open(corrupt_path, FileAccess.WRITE)
	file.store_string("{not json")
	file.close()
	expect.call(not NativeStore.read(corrupt_path).ok, "续档：坏 JSON 如实报错")


## 旧档缺信封字段时由 migrate 补齐；更晚的版本明确拒绝，不猜字段。
static func _migration(ctx: Dictionary, saved: Dictionary, fingerprint: String, bundle: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var legacy := saved.duplicate(true)
	legacy.erase("version")
	legacy.erase("scenario")
	legacy.erase("seriesRules")
	legacy.erase("savedAt")
	var migrated := NativeStore.migrate(legacy, 1700000000)
	expect.call(migrated.ok, "存档迁移：旧档缺字段可补齐")
	if migrated.ok:
		expect.call(int(migrated.value.get("version", 0)) == NativeStore.VERSION, "存档迁移：补齐到当前版本")
		expect.call(str(migrated.value.get("scenario", "")) == NativeStore.SCENARIO, "存档迁移：补齐剧本标识")
		expect.call(migrated.value.get("seriesRules") == NativeStore.LEGACY_SERIES_RULES, "存档迁移：补齐默认通规")
		expect.call(int(migrated.value.get("savedAt", 0)) == 1700000000, "存档迁移：以文件修改时间补齐存档时间")
		expect.call(NativeStore.restore(migrated.value, fingerprint, bundle).ok, "存档迁移：补齐后通过续档校验")
	var previous := saved.duplicate(true)
	previous.version = NativeStore.VERSION - 1
	previous.erase("savedAt")
	var migrated_previous := NativeStore.migrate(previous, 1700000001)
	expect.call(migrated_previous.ok \
		and int(migrated_previous.value.get("version", 0)) == NativeStore.VERSION \
		and int(migrated_previous.value.get("savedAt", 0)) == 1700000001,
		"存档迁移：上一版信封补齐版本与存档时间")
	var future := saved.duplicate(true)
	future.version = NativeStore.VERSION + 1
	var refused := NativeStore.migrate(future)
	expect.call(not refused.ok and str(refused.get("errorCode", "")) == "save_version",
		"存档迁移：明确拒绝更高版本")
	var broken := saved.duplicate(true)
	broken.version = -1
	expect.call(not NativeStore.migrate(broken).ok, "存档迁移：拒绝非法版本号")


## 另一窗口持锁时写盘被拒；过期锁可接管，正常写盘后锁不残留。
static func _write_lock(ctx: Dictionary, session: RefCounted, path: String, fingerprint: String) -> void:
	var expect: Callable = ctx.expect
	var lock_path := path + NativeStore.LOCK_SUFFIX
	var before := int(NativeStore.read(path).value.record.revision)
	_write_json(lock_path, {"pid": OS.get_process_id(),
		"at": int(Time.get_unix_time_from_system()), "token": "other-window"})
	var blocked: Dictionary = session.save_to(path, fingerprint)
	expect.call(not blocked.ok and str(blocked.get("errorCode", "")) == "save_locked",
		"写锁：另一窗口持锁时拒绝写入")
	expect.call(int(NativeStore.read(path).value.record.revision) == before, "写锁：被拒写入不改原档")
	_write_json(lock_path, {"pid": 999999, "at": 0, "token": "stale"})
	var taken: Dictionary = session.save_to(path, fingerprint)
	expect.call(taken.ok, "写锁：过期锁可接管")
	expect.call(not FileAccess.file_exists(lock_path), "写锁：写盘后释放锁")


## 槽位列表只报可解析的存档；元信息含修订、指纹与时间，按时间倒序。
static func _slots(ctx: Dictionary, dir: String, path: String, revision: int) -> void:
	var expect: Callable = ctx.expect
	var listed: Array = NativeStore.slots(dir)
	var entry: Dictionary = {}
	for candidate: Dictionary in listed:
		if str(candidate.get("path", "")) == path:
			entry = candidate
			break
	expect.call(not entry.is_empty(), "存档列表：列出已写槽位")
	if not entry.is_empty():
		expect.call(str(entry.get("name", "")) == path.get_file(), "存档列表：槽位名取自文件名")
		expect.call(int(entry.get("revision", -1)) == revision, "存档列表：槽位修订与存档一致")
		expect.call(int(entry.get("savedAt", 0)) > 0, "存档列表：槽位带存档时间")
	var corrupt_listed := false
	for candidate: Dictionary in listed:
		if str(candidate.get("name", "")).begins_with("corrupt"):
			corrupt_listed = true
	expect.call(not corrupt_listed, "存档列表：跳过无法解析的档")
	var ordered := true
	for index in range(1, listed.size()):
		if int(listed[index - 1].get("savedAt", 0)) < int(listed[index].get("savedAt", 0)):
			ordered = false
	expect.call(ordered, "存档列表：按存档时间倒序")


static func _write_json(path: String, value: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()


static func _bridge(ctx: Dictionary, bundle: Dictionary, path: String, fingerprint: String, dir: String,
		pump_request: Dictionary, resume_revision: int) -> void:
	var expect: Callable = ctx.expect
	var root := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var data_path := root + "/" + BUNDLE_REL
	# 指纹相符：从存档续档启动，修订号与存档一致。
	var bridge: Node = NativeBridge.new()
	bridge.config = {"native_save": path, "resume": true, "seed": 1.0}
	bridge._boot(data_path)
	expect.call(bridge.session != null and bridge.session.revision() == resume_revision, "桥：指纹相符时从存档续档启动")
	if bridge.session == null:
		bridge.free()
		return
	# 自动存档：结算后的修订必须立即落盘。
	var before: int = bridge.session.revision()
	expect.call(int(NativeStore.read(path).value.record.revision) == before, "桥：续档启动时存档修订与存档一致")
	bridge._queue.append(pump_request.duplicate(true))
	bridge._pump()
	expect.call(bridge.session.revision() > before, "桥：命令结算后修订推进")
	expect.call(int(NativeStore.read(path).value.record.revision) == bridge.session.revision(), "桥：命令结算后自动存档")
	# 指纹不符：拒绝续档、保留原存档并新开对局。
	var other := dir.path_join("other-fingerprint.json")
	var kept: Dictionary = NativeStore.read(path).value.duplicate(true)
	NativeStore.save(other, kept.record, "0".repeat(64))
	var bridge2: Node = NativeBridge.new()
	bridge2.config = {"native_save": other, "resume": true, "seed": 1.0}
	bridge2._boot(data_path)
	expect.call(bridge2.session != null and bridge2.session.revision() == 0, "桥：指纹不符新开对局")
	expect.call(str(NativeStore.read(other).value.fingerprint) == "0".repeat(64), "桥：被拒存档保留原样")
	bridge.free()
	bridge2.free()


static func _no_pending_tmp(dir: String) -> bool:
	var access := DirAccess.open(dir)
	if access == null:
		return false
	access.list_dir_begin()
	var name := access.get_next()
	while not name.is_empty():
		if name.begins_with(".scorpion-") and name.ends_with(".tmp"):
			return false
		name = access.get_next()
	return true


static func _scratch_dir() -> String:
	var override := OS.get_environment("OCS_SAVE_TEST_DIR")
	if not override.is_empty():
		return override
	if OS.has_feature("windows"):
		return "E:/OCS/工作文件/native-save-test"
	return "user://native-save-test"
