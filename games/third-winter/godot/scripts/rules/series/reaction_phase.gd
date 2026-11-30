extends RefCounted

## OCS v4.3 §7.0 反应阶段：非阶段玩家依次过反应移动与反应轰炸两环。
## 结构照斯摩棱斯克 `src/engine/rules/sop-segments.ts` 的 `SOP_SEGMENT_CHAINS[reaction]`：
## 段名原文「E. Reaction Phase: Movement / Barrage」。
## 本模块只编排窗口与资格；模式判据与移动倍率分别复用 modes.gd。
## TypeScript 镜像：packages/series/src/reaction-phase.ts（同键、同规则、同结果）。

const Modes := preload("res://scripts/rules/series/modes.gd")

const PHASE := "reaction"
const LABEL := "E 反应"
const SOP_TEXT := "E. Reaction Phase: Movement / Barrage"
## OCS v4.3 §2.2/§7.0：两环依次为反应移动、反应轰炸（反应阶段没有战斗环）。
const STEPS := [
	{
		"id": "reaction.movement",
		"label": "反应移动",
		"rule": "7.0a / 5.7b / 8.0",
		"driver": "player",
		"actions": ["reserveRelease", "move", "overrun"],
	},
	{
		"id": "reaction.barrage",
		"label": "反应轰炸",
		"rule": "10.0",
		"driver": "player",
		"actions": ["barrage"],
	},
]


## 反应阶段的环节链（段名与 SOP 原文一并给出）。
static func chain() -> Dictionary:
	return {"phase": PHASE, "label": LABEL, "sop_text": SOP_TEXT, "steps": STEPS.duplicate(true)}


## 按 id 取环节（查不到返回 null；id 是跨批次的稳定键）。
static func step_by_id(id: String) -> Variant:
	for step: Dictionary in STEPS:
		if str(step.get("id", "")) == id:
			return step.duplicate(true)
	return null


## 某个动作在本段属于哪一环（查不到返回 null）。
static func step_for_action(action: String) -> Variant:
	for step: Dictionary in STEPS:
		var step_actions: Array = step.get("actions", [])
		if step_actions.has(action):
			return step.duplicate(true)
	return null


## 本环节链覆盖到的全部动作族（并集，去重、保持首次出现次序）。
static func actions() -> Array:
	var seen: Array = []
	for step: Dictionary in STEPS:
		var step_actions: Array = step.get("actions", [])
		for action: String in step_actions:
			if not seen.has(action):
				seen.append(action)
	return seen


## OCS v4.3 §7.0a/§7.0b：反应阶段某一行动的资格。
## input: { side, activeSide, state, action }；返回 { ok, rule?, reason? }。
static func reaction_can_act(input: Dictionary) -> Dictionary:
	var side: String = str(input.get("side", ""))
	var active_side: String = str(input.get("activeSide", ""))
	var state: Dictionary = input.get("state", {})
	var action: String = str(input.get("action", ""))
	# §7.0：反应阶段没有战斗环节。
	if action == "attack" or step_for_action(action) == null:
		return {"ok": false, "rule": "7.0", "reason": "反应阶段没有攻击环节"}
	# §5.7b：释放动作本身属于反应移动环节。
	if action == "reserveRelease":
		return Modes.can_release_reserve(
			{"state": state, "side": side, "activeSide": active_side, "phase": PHASE})
	# §7.0b：非阶段方的轰炸照常结算。
	if action == "barrage":
		if side == active_side:
			return {"ok": false, "rule": "6.3a", "reason": "反应阶段只能由非阶段玩家行动"}
		return {"ok": true, "rule": "7.0b"}
	# §7.0a/§8.0：非阶段方的已释放预备才能移动或突袭。
	return Modes.can_move_in_phase({"state": state, "side": side, "activeSide": active_side}, PHASE)


## OCS v4.3 §5.7b-B：反应阶段已释放预备 ×1/2（其余按 modes.gd 口径）。
static func reaction_movement_factor(state: Dictionary) -> float:
	return Modes.ground_mode_movement_factor(state, PHASE)
