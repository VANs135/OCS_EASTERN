extends Node

## 原生 GDScript 桥：与 engine_bridge.gd 同信号契约，不启 Node 进程。
## bootstrap 的 model 取 08 数据包的 view.model（地图与计数图绝对路径），view 取原生会话投影。
## 目前已覆盖 08 开局；飞机整备及之后的阶段仍由 Node 桥负责。

signal bootstrap_ready(model: Dictionary, view: Dictionary)
signal view_ready(view: Dictionary)
signal bridge_failed(message: String)
signal bridge_log(message: String)

const SESSION_SCRIPT := preload("res://scripts/session/local_session.gd")
const NativeStore := preload("res://scripts/session/native_store.gd")
const DEFAULT_DATA := "../../../dist/godot/08-opening-data.json"
const DEFAULT_SAVE := "user://scorpion-08.json"
const DNEPER_SAVE := "user://dnieper-01.json"
const KIROVOGRAD_SAVE := "user://kirovograd-09.json"
const GOTTERDAMMERUNG_SAVE := "user://gotterdammerung-02.json"
const RED_THUNDER_SAVE := "user://red-thunder-03.json"
const FIRE_BRIGADE_SAVE := "user://manstein-04.json"
const II_SS_SAVE := "user://ii-ss-05.json"
const RUMANIAN_SAVE := "user://rumanian-06.json"
const HUBE_SAVE := "user://hube-07.json"

var config: Dictionary = {}
var session: RefCounted
var model: Dictionary = {}
var save_path: String = ""
var _queue: Array[Dictionary] = []
var _next_id := 1
var _failed := false
var _saved_revision := -1
var _fingerprint := ""


func _ready() -> void:
	var raw := FileAccess.get_file_as_string("res://bridge.config.json")
	var parsed = JSON.parse_string(raw)
	config = parsed if parsed is Dictionary else {}
	var data_path := OS.get_environment("OCS_NATIVE_DATA")
	if data_path.is_empty() or data_path == "1":
		data_path = str(config.get("native_data", DEFAULT_DATA))
	call_deferred("_boot", _resolve_path(data_path))


func request(command: Dictionary) -> int:
	var id := _next_id
	_next_id += 1
	command["id"] = id
	_queue.append(command)
	call_deferred("_pump")
	return id


## Synchronous boot so tests can drive it without frames; the real scene defers the call.
func _boot(data_path: String) -> void:
	if not FileAccess.file_exists(data_path):
		_fail("找不到原生开局数据：%s" % data_path)
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(data_path))
	if not (parsed is Dictionary) or parsed.is_empty():
		_fail("原生开局数据无法解析：%s" % data_path)
		return
	var seed_value := float(config.get("seed", 20261127))
	var fingerprint := str(parsed.get("fingerprint", ""))
	var scenario_id := str(parsed.get("scenarioId", ""))
	_fingerprint = fingerprint
	_label_scenario(parsed, scenario_id)
	save_path = _resolve_path(_save_setting(scenario_id))
	var opened: Dictionary = {}
	if _resume_enabled():
		var saved := NativeStore.read(save_path)
		if saved.ok and saved.value != null:
			var restored := NativeStore.restore(saved.value, fingerprint, parsed)
			if restored.ok:
				opened = SESSION_SCRIPT.resume(parsed, restored.value, saved.value)
			else:
				bridge_log.emit("续档被拒绝，保留原存档并新开对局：%s" % str(restored.get("errorMessage", "")))
	if opened.is_empty():
		opened = SESSION_SCRIPT.open(parsed, seed_value)
	if not opened.ok:
		_fail("原生开局失败：%s" % str(opened.get("errorMessage", "unknown")))
		return
	session = opened.value
	_saved_revision = session.revision()
	model = _native_model(parsed.view.model)
	print("[Native] %s 开局已载入：%dx%d · %d 个盒区 · 修订 %d" % [scenario_id,
		int(model.get("width", 0)), int(model.get("height", 0)),
		model.get("boxes", []).size(), int(session.revision())])
	bootstrap_ready.emit(model, session.view())
	var capture_path := _capture_path()
	if not capture_path.is_empty():
		await get_tree().create_timer(1.2).timeout
		var image := get_viewport().get_texture().get_image()
		var error := image.save_png(capture_path)
		print("[Native] capture: %s err=%d" % [capture_path, error])
		get_tree().quit()


func _pump() -> void:
	while not _queue.is_empty():
		var command: Dictionary = _queue.pop_front()
		var outcome: Dictionary = session.dispatch(command)
		if not outcome.ok:
			_fail(str(outcome.get("errorMessage", "unknown")))
			continue
		var view: Dictionary = outcome.value
		if view.is_empty():
			_fail("原生会话没有返回投影：该剧本或阶段尚未迁移")
			continue
		if session.revision() != _saved_revision:
			var saved: Dictionary = session.save_to(save_path, _fingerprint)
			if not saved.ok:
				# 另一个窗口正持有写锁时只跳过本次落盘，后续命令继续尝试。
				if str(saved.get("errorCode", "")) == "save_locked":
					bridge_log.emit(str(saved.get("errorMessage", "")))
				else:
					_fail(str(saved.get("errorMessage", "unknown")))
					continue
			else:
				_saved_revision = session.revision()
		view_ready.emit(view)


## 从菜单进入时 AppState 已带剧本名；直接开场景（测试/截图）时用数据包补一次 01 的标题。
func _label_scenario(parsed: Dictionary, scenario_id: String) -> void:
	if scenario_id != "01-dnepr-battles":
		return
	var state := get_node_or_null("/root/AppState")
	if state == null:
		return
	var scenario: Dictionary = parsed.get("view", {}).get("scenario", {})
	state.scenario_id = scenario_id
	state.scenario_label = "01 · %s" % str(scenario.get("title", "第聂伯河战役"))


func _save_setting(scenario_id: String) -> String:
	var override := OS.get_environment("OCS_NATIVE_SAVE")
	if not override.is_empty():
		return override
	# 01 是只读初设盘面，不沿用 08 的存档名。
	if scenario_id == "01-dnepr-battles":
		return DNEPER_SAVE
	if scenario_id == "09-kirovograd-armor-defense":
		return KIROVOGRAD_SAVE
	if scenario_id == "02-gotterdammerung":
		return GOTTERDAMMERUNG_SAVE
	if scenario_id == "03-red-thunder":
		return RED_THUNDER_SAVE
	if scenario_id == "04-mansteins-fire-brigade":
		return FIRE_BRIGADE_SAVE
	if scenario_id == "05-ii-ss-pz-corps-strike":
		return II_SS_SAVE
	if scenario_id == "06-rumanian-finish":
		return RUMANIAN_SAVE
	if scenario_id == "07-hubes-pocket":
		return HUBE_SAVE
	if config.has("native_save"):
		return str(config.native_save)
	return DEFAULT_SAVE


func _resume_enabled() -> bool:
	return OS.get_environment("OCS_NATIVE_RESUME") == "1" or bool(config.get("resume", false))


func _resolve_path(value: String) -> String:
	if value.begins_with("res://") or value.begins_with("user://"):
		return ProjectSettings.globalize_path(value).replace("\\", "/")
	if value.begins_with("/") or value.contains(":/"):
		return value.replace("\\", "/")
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	return (base + "/" + value).simplify_path().replace("\\", "/")


## 地图随项目走：开局包给 res://assets/images，这里解析成运行时绝对路径；
## 计数图仍按同一 imageDirectory 拼接，地图与辅助图都不再依赖外部素材根。
func _native_model(raw_model: Dictionary) -> Dictionary:
	var next: Dictionary = raw_model.duplicate(true)
	var directory := str(next.get("imageDirectory", "")).replace("\\", "/")
	if directory.begins_with("res://") or directory.begins_with("user://"):
		directory = _resolve_path(directory)
	next.imageDirectory = directory
	var map := str(next.get("map", ""))
	if not map.is_empty():
		next.map = directory.path_join(map)
	return next


func _capture_path() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			return arg.trim_prefix("--capture=")
	return ""


func _fail(message: String) -> void:
	if _failed:
		return
	_failed = true
	print("[Native] 失败：", message)
	bridge_failed.emit(message)
