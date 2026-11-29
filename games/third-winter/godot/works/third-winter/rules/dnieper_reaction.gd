extends RefCounted

## 剧本 01 的反应阶段（OCS 2.2 / 图表 p1 E）：非行动方按 `actingSide` 放行地面移动，
## 复用 `dnieper_movement` 的 check/apply（reaction 口径）；收口推进到战斗。
## 飞机/舰船轰炸尚未迁移：这里只接地面移动与阶段收口。

const Result := preload("res://scripts/core/result.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")
const DnieperCombat := preload("res://works/third-winter/rules/dnieper_combat.gd")

const TYPE_MOVE := "move-campaign-ground"
const TYPE_RELEASE := "release-campaign-reserve"
const TYPE_END := "complete-campaign-reaction"
const TYPE_SEGMENT := "complete-campaign-late-segment"
const TYPE_BARRAGE := "declare-campaign-barrage"
const TYPE_BARRAGE_TERRAIN := "choose-campaign-barrage-terrain"
const TYPE_BARRAGE_LOSS := "assign-campaign-barrage-loss"


static func acting_side(state: Dictionary) -> String:
	return DnieperMovement.acting_side(state.get("cursor", {}))


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var kind := str(action.get("type", ""))
	if kind == TYPE_MOVE:
		return DnieperMovement.apply(state, actor, action, data, true)
	if kind == TYPE_RELEASE:
		return _release(state, actor, action)
	if kind == TYPE_END:
		return _complete(state, actor)
	if kind == TYPE_SEGMENT:
		return DnieperCombat.apply(state, actor, action, data)
	if kind in [TYPE_BARRAGE, TYPE_BARRAGE_TERRAIN, TYPE_BARRAGE_LOSS] \
			and str(state.get("lateTurnSegment", "")) == "shooting":
		return DnieperCombat.apply(state, actor, action, data)
	return Result.failure("campaign_action_unavailable", "这项反应阶段操作尚未迁移")


## OCS 5.7b：释放预备＝移除预备标记并置 released，本阶段按半 MA 移动。
static func _release(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reaction":
		return Result.failure("campaign_release_phase", "当前不是反应阶段")
	if acting_side(state) != actor:
		return Result.failure("campaign_release_wrong_side", "反应阶段只有非行动方可以释放预备")
	if str(state.get("lateTurnSegment", "")) != "movement":
		return Result.failure("campaign_release_segment", "反应移动段已经结束")
	var unit_id := str(action.get("unitId", ""))
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor:
		return Result.failure("campaign_release_unit", "请选择本方的预备算子")
	if not unit.has("reserve"):
		return Result.failure("campaign_release_reserve", "该算子不处于预备")
	if unit.get("disorganized", false) == true:
		return Result.failure("campaign_release_dg", "混乱算子不能释放预备")
	var next: Dictionary = state.duplicate(true)
	next.opening.units[unit_id].erase("reserve")
	next.opening.units[unit_id]["released"] = true
	return Result.success(next)


## 收口反应阶段：cursor 推进到 combat，lateTurnSegment 置 shooting（对照 campaign-late-turn.ts）。
static func _complete(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reaction":
		return Result.failure("campaign_reaction_closed", "当前不是反应阶段")
	if acting_side(state) != actor:
		return Result.failure("campaign_reaction_wrong_side", "只有非行动方可以结束反应阶段")
	if str(state.get("lateTurnSegment", "")) != "shooting":
		return Result.failure("campaign_reaction_segment_closed", "先结束反应移动段并处理射击段")
	var next: Dictionary = state.duplicate(true)
	next.erase("groundMovement")
	for id: String in next.get("opening", {}).get("units", {}):
		next.opening.units[id].erase("released")
	next.lateTurnSegment = "shooting"
	next.cursor = {"first": str(cursor.get("first", actor)), "phasing": str(cursor.get("phasing", "")),
		"phase": "combat"}
	return Result.success(next)
