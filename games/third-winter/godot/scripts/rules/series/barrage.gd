extends RefCounted

## OCS v4.3 §10.0b / §10.0e — 轰炸观察员与轰炸限制（通规，作品/剧本中立）。
## 结构对照 smolensk src/engine/rules/barrage.ts：
##   `isCorrectSpotter`（10.0b 正确的观察员）、`barrageColumnShifts` 的 spotter 项
##   （无观察员左移 3）、`barrageEligibility`（10.0e-A–F 资格与阶段门槛）。
## 本模块只产生判定与列横移数值；骰子、状态与地图留在作品层。

## §10.0b：没有正确的观察员时，轰炸表攻击左移 3 列。
const NO_SPOTTER_SHIFT_LEFT := 3
## §10.0：至少 1 点轰炸值才能使用轰炸表。
const MIN_BARRAGE_VALUE := 1
## §10.0e-C/D/E：各类轰炸单位允许轰炸的阶段（本作无海军，保留海军键以对上原文）。
const BARRAGE_PHASES := {
	"artillery": ["combat", "reaction", "exploitation"],
	"air": ["movement", "reaction", "exploitation"],
	"naval": ["movement", "reaction", "exploitation"],
}


## §10.0e-C/D/E：该类型单位在该阶段能否轰炸。
static func phase_allows(kind: String, phase: String) -> bool:
	return (BARRAGE_PHASES.get(kind, []) as Array).has(phase)


## §10.0b：是否为「正确的观察员」。
## 正确的观察员＝与目标格相邻、未装载于登陆艇的友方战斗单位（原文「任何友方战斗单位」）。
## `adjacent_hexes` 为目标格的相邻格（地图邻接表给出），避免在通规层自造六角几何。
static func is_correct_spotter(input: Dictionary) -> bool:
	if str(input.get("side", "")) != str(input.get("friendly_side", "")):
		return false
	if input.get("is_combat") != true:
		return false
	if input.get("loaded_on_landing_craft") == true:
		return false
	var hex := str(input.get("hex", ""))
	if hex == "":
		return false
	return (input.get("adjacent_hexes", []) as Array).has(hex)


## §10.0b：无观察员的列横移（负 = 左移）＝左移 3 列。
## 战略轰炸机轰炸时该惩罚永久生效（即便有观察员也照扣）；设施轰炸表不受影响
## （只有低空扫射例外，见 `requires_spotter`）。
static func spotter_column_shift(input: Dictionary) -> int:
	if input.get("strategic_bomber") == true:
		return -NO_SPOTTER_SHIFT_LEFT
	if input.get("has_spotter") == false:
		return -NO_SPOTTER_SHIFT_LEFT
	return 0


## §10.0b：本次轰炸是否必须有正确观察员。对设施轰炸表不需要观察员，低空扫射除外。
static func requires_spotter(target_kind: String, hip_shoot: bool) -> bool:
	if hip_shoot:
		return true
	return target_kind == "combat_units"


## §10.0e-F：一次轰炸只能使用同一种类型的轰炸单位（空军／海军／火炮）。
static func single_kind(kinds: Array) -> bool:
	var distinct := {}
	for kind: Variant in kinds:
		distinct[str(kind)] = true
	return distinct.size() <= 1


## §10.0e：这次轰炸是否被允许。
## 返回 {ok:true, rule, reason} 或 {ok:false, rule, reason}；rule 即条款号，供作品层回溯。
## 调用方负责把「已宣布但被防空/拦截完全摧毁或返航」的任务同样记入 hex_already_barraged
## （10.0e-A 明示计入该限制）。
static func can_barrage(input: Dictionary) -> Dictionary:
	var kind := str(input.get("kind", ""))
	if not BARRAGE_PHASES.has(kind):
		return _reject("10.0e", "unknown_barrage_kind:%s" % kind)
	if float(input.get("total_value", 0)) < MIN_BARRAGE_VALUE:
		return _reject("10.0", "below_min_barrage_value")
	if input.get("mixed_kinds") == true or not single_kind(input.get("kinds", [])):
		return _reject("10.0e-F", "mixed_barrage_kinds")
	if input.get("unit_already_barraged") == true:
		return _reject("10.0e-B", "unit_already_barraged")
	if input.get("split_value") == true:
		return _reject("10.0e-B", "cannot_split_barrage_value")
	if input.has("printed_value") and input.has("used_value") \
			and float(input.get("used_value", 0)) < float(input.get("printed_value", 0)):
		return _reject("10.0e-B", "below_printed_barrage_value")

	# §10.0e-A：每格每阶段只炸一次；反舰轰炸与低空扫射为例外。
	var hip_shoot: bool = input.get("hip_shoot") == true
	# 海军轰炸本身就是反舰任务，与显式的 anti_ship 标记同享 10.0e-A 例外。
	var anti_ship: bool = input.get("anti_ship") == true or kind == "naval"
	if input.get("hex_already_barraged") == true and not hip_shoot and not anti_ship:
		return _reject("10.0e-A", "hex_already_barraged")

	var phase := str(input.get("phase", ""))
	if not phase_allows(kind, phase):
		return _reject("10.0e-D" if kind == "artillery" else "10.0e-C",
			"wrong_phase_for_%s:%s" % [kind, phase])

	# §10.0 第二段：移动环节只放行低空扫射的空军（火炮不得借这个入口）。
	var segment := str(input.get("segment", ""))
	var in_movement_step := segment != "" \
		and (segment.ends_with(".modeAndMovement") or segment.ends_with(".movement"))
	if in_movement_step and not (kind == "air" and hip_shoot):
		return _reject("10.0", "movement_segment_only_hip_shoot")

	# §10.0b：低空扫射必须有正确的观察员。
	if hip_shoot and input.get("has_spotter") != true:
		return _reject("10.0b", "hip_shoot_needs_correct_spotter")
	return {"ok": true, "rule": "10.0e", "reason": ""}


static func _reject(rule: String, reason: String) -> Dictionary:
	return {"ok": false, "rule": rule, "reason": reason}
