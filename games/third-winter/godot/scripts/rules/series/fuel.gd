extends RefCounted

## OCS v4.3 §12.5 燃料判定（作品/剧本中立）。
## 只回答「谁需要加油、谁是独立单位、谁是司令部、投送是否越阶段换格」；
## 付款、来源范围、标记写入与命令入口留在作品层。

const Constants := preload("res://scripts/rules/series/constants.gd")


## 12.5a：战斗面 + 非腿机动 + 本阶段未加油，才需要为移动付油。
static func needs_fuel(unit: Dictionary, side: String) -> bool:
	return unit.get("combat") == true and str(unit.get("side", "")) == side \
		and str(unit.get("mobility", "")) != "leg" and unit.get("fueled") != true


## 12.5c(C)：无编队且印值 RE ≤ 1 的算子算独立单位。
## 缺 printedRe 的数据按"不独立"处理，与 TS `undefined <= 1` 为假一致。
static func is_independent(unit: Dictionary) -> bool:
	if not str(unit.get("formation", "")).is_empty():
		return false
	var printed: Variant = unit.get("printedRe")
	return (printed is int or printed is float) and int(printed) <= 1


static func is_headquarter(unit: Dictionary) -> bool:
	var flag: Variant = unit.get("headquarters")
	return flag is Dictionary or (flag is bool and flag == true)


## 12.5c(C)：同一阶段同一司令部已从另一格投过油，则本阶段不能再投。
static func delivery_used_elsewhere(used: Variant, cursor: Dictionary, headquarters_hex: String) -> bool:
	if used == null or not used is Dictionary:
		return false
	var record: Dictionary = used
	var same_phase := int(record.get("turn", -1)) == int(cursor.get("turn", -2)) \
		and str(record.get("phasing", "")) == str(cursor.get("phasing", "")) \
		and str(record.get("phase", "")) == str(cursor.get("phase", ""))
	return same_phase and str(record.get("hex", "")) != headquarters_hex


## 12.5c(C)：单枚加油 1T（通规常量 fuel.singleUnitT）。
static func single_unit_tokens() -> int:
	return int(Constants.value_of("fuel.singleUnitT"))


## 12.5c(A–B)：批量油只能在现行动作序列的移动段买（非解冻、无在结算战斗/炮击）。
static func bulk_window_open(kind: String, step_kind: String, phasing: String, phase: String,
		side: String, has_combat: bool, has_barrage: bool, ground: String, combat_targets: int) -> bool:
	if kind != "playing" or step_kind != "player-turn":
		return false
	var acting := phasing
	if phase == "reaction":
		acting = "soviet" if phasing == "axis" else "axis"
	if acting != side or has_combat:
		return false
	if not ["movement", "reaction", "exploitation"].has(phase):
		return false
	if ground == "thaw" or has_barrage:
		return false
	if phase == "exploitation" and combat_targets > 0:
		return false
	return true


## 12.5c(A–B)：付款合计与不同油源数。
static func total_tokens(payments: Array) -> int:
	var total := 0
	for payment: Dictionary in payments:
		total += int(payment.get("tokens", 0))
	return total


static func distinct_sources(payments: Array) -> int:
	var seen := {}
	for payment: Dictionary in payments:
		seen[str(payment.get("dumpId", ""))] = true
	return seen.size()
