extends RefCounted

## OCS v4.3 §13.9 — 地面整编、编成互换与飞机合并的通规判定。
## 本模块只回答“能不能合并、合并后剩几步”；错误码、落点、死堆与状态写入留在作品层。
## 事实键与 packages/series/src/consolidation.ts 同义：印刷面、当前步数、位置、编成、货载。

const MULTI_STEP := "not-a-multi-step-unit"
const INVALID_STEPS := "invalid-current-steps"


static func _ground_rejection(unit: Dictionary) -> String:
	if str(unit.get("combat_face_key", "")).strip_edges() == "" \
			or str(unit.get("move_face_key", "")).strip_edges() == "":
		return "missing-printed-face"
	if bool(unit.get("disorganized", false)):
		return "unit-is-disorganized"
	if bool(unit.get("internal_stocks", false)):
		return "internal-stocks-low-or-exhausted"
	return ""


## §13.9-1 — 多步单位印刷步数至少 2，当前步数落在 1..印刷步数。
static func unit_rejection(unit: Dictionary) -> String:
	var printed := int(unit.get("printed_steps", 0))
	if printed < 2:
		return MULTI_STEP
	var steps := int(unit.get("steps", 0))
	if steps < 1 or steps > printed:
		return INVALID_STEPS
	return _ground_rejection(unit)


## §13.9-1 — 同格、同印刷面、同印刷步数的单位归为一组。
static func group_key(unit: Dictionary) -> String:
	return JSON.stringify([str(unit.get("location_key", "")),
		str(unit.get("combat_face_key", "")), str(unit.get("move_face_key", "")),
		int(unit.get("printed_steps", 0))])


## §13.9-1 — 合并后的留存步数与溢出损失；不写状态。
static func multi_step_plan(keep: Dictionary, remove: Dictionary) -> Dictionary:
	if str(keep.get("id", "")) == str(remove.get("id", "")):
		return {"ok": false, "reason": "same-unit"}
	var rejection := unit_rejection(keep)
	if rejection == "":
		rejection = unit_rejection(remove)
	if rejection != "":
		return {"ok": false, "reason": rejection}
	if str(keep.get("location_key", "")) != str(remove.get("location_key", "")):
		return {"ok": false, "reason": "different-location"}
	if group_key(keep) != group_key(remove):
		return {"ok": false, "reason": "different-printed-faces"}
	var printed := int(keep.get("printed_steps", 0))
	var total := int(keep.get("steps", 0)) + int(remove.get("steps", 0))
	var steps_after := mini(printed, total)
	return {"ok": true, "plan": {"keep_id": str(keep.get("id", "")),
		"remove_id": str(remove.get("id", "")), "steps_after": steps_after,
		"overflow_lost": total - steps_after}}


## §13.9-2/3 — 用死堆中另一编成的同印刷面算子换回图上同型算子。
static func formation_exchange_rejection(field: Dictionary, replacement: Dictionary) -> String:
	if str(field.get("id", "")) == str(replacement.get("id", "")):
		return "same-unit"
	var rejection := _ground_rejection(field)
	if rejection == "":
		rejection = _ground_rejection(replacement)
	if rejection != "":
		return rejection
	if str(field.get("combat_face_key", "")) != str(replacement.get("combat_face_key", "")) \
			or str(field.get("move_face_key", "")) != str(replacement.get("move_face_key", "")):
		return "different-printed-faces"
	var field_formation: Variant = field.get("formation_id", null)
	var replacement_formation: Variant = replacement.get("formation_id", null)
	if replacement_formation == null or str(replacement_formation) == "":
		return "replacement-is-not-a-formation-member"
	if field_formation == replacement_formation:
		return "same-formation"
	var field_role := str(field.get("role", ""))
	if field_role == "ground":
		return "" if str(replacement.get("role", "")) == "ground" else "incompatible-transport-role"
	if str(replacement.get("role", "")) != "organic-transport" \
			or (field_role == "regular-transport" and field_formation != null):
		return "incompatible-transport-role"
	var cargo: Variant = field.get("cargo_tokens", null)
	var capacity: Variant = replacement.get("cargo_capacity_tokens", null)
	if cargo == null or capacity == null or typeof(cargo) != TYPE_INT or typeof(capacity) != TYPE_INT \
			or int(cargo) < 0 or int(cargo) > int(capacity):
		return "unverified-or-excess-transport-cargo"
	return ""


## §13.9-4、§14.1b — 同格、同状态、同型号与印值的两架缩编飞机可合并。
static func aircraft_rejection(unit: Dictionary) -> String:
	if int(unit.get("printed_steps", 0)) != 2 or int(unit.get("steps_lost", 0)) != 1:
		return "aircraft-is-not-reduced"
	if typeof(unit.get("active")) != TYPE_BOOL \
			or str(unit.get("type_and_values_key", "")).strip_edges() == "":
		return "missing-aircraft-facts"
	return ""


static func aircraft_group_key(unit: Dictionary) -> String:
	return JSON.stringify([str(unit.get("location_key", "")),
		str(unit.get("type_and_values_key", "")), bool(unit.get("active", false))])


static func aircraft_plan(keep: Dictionary, remove: Dictionary) -> Dictionary:
	if str(keep.get("id", "")) == str(remove.get("id", "")):
		return {"ok": false, "reason": "same-unit"}
	var rejection := aircraft_rejection(keep)
	if rejection == "":
		rejection = aircraft_rejection(remove)
	if rejection != "":
		return {"ok": false, "reason": rejection}
	if str(keep.get("location_key", "")) != str(remove.get("location_key", "")):
		return {"ok": false, "reason": "different-location"}
	if bool(keep.get("active", false)) != bool(remove.get("active", false)):
		return {"ok": false, "reason": "different-aircraft-status"}
	if aircraft_group_key(keep) != aircraft_group_key(remove):
		return {"ok": false, "reason": "different-aircraft-type-or-values"}
	return {"ok": true, "plan": {"keep_id": str(keep.get("id", "")),
		"remove_id": str(remove.get("id", "")), "steps_after": 2}}
