extends RefCounted

const Result := preload("res://scripts/core/result.gd")
const Round := preload("res://works/third-winter/rules/round.gd")
const Stacking := preload("res://works/third-winter/rules/stacking.gd")
const PhaseOccupancy := preload("res://works/third-winter/rules/phase_occupancy.gd")
const Trainbusting := preload("res://scripts/rules/series/trainbusting.gd")
const ReactionPhase := preload("res://scripts/rules/series/reaction_phase.gd")
const ExploitationPhase := preload("res://scripts/rules/series/exploitation_phase.gd")

const PHASES := ["aircraft-refit", "reinforcement", "movement", "supply", "reaction", "combat",
	"exploitation", "cleanup"]


## OCS 2.2 — in the Reaction Segment the non-phasing side acts while `cursor.phasing` stays put
## (packages/series/src/turn.ts `actingSide`).
static func acting_side(cursor: Dictionary) -> String:
	var phasing := str(cursor.get("phasing"))
	if str(cursor.get("phase")) != ReactionPhase.PHASE:
		return phasing
	return "soviet" if phasing == "axis" else "axis"


## The phase-flow commands of src/match/scorpion-phase-flow.ts that carry no pending combat. Combat
## results, initiative and the cleanup round rollover are not native yet, so they are refused
## instead of guessed.
static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	if state.kind != "playing":
		return Result.failure("match_not_started", "请先开始 08 对局")
	if state.get("victory") != null or str(state.turn.step.kind) == "ended":
		return Result.failure("match_over", "对局已结束")
	if str(state.turn.step.kind) != "player-turn":
		return Result.failure("phase_pending", "该回合步骤不允许结束阶段")
	var phase := str(state.cursor.get("phase"))
	if acting_side(state.cursor) != actor:
		return Result.failure("wrong_actor", "该方不能结束本阶段")
	if str(action.get("type")) != "complete-" + phase:
		return Result.failure("phase_command", "该命令不能结束当前阶段")
	if state.get("combat") != null:
		return Result.failure("phase_pending", "先结算当前战斗再推进阶段")
	# OCS 5.11 — src/match/scorpion-session.ts asserts pooling legality as these phases close:
	# reaction and exploitation through `assertScorpionMovementEnd` (its hedgehog half is absent in
	# 08, which ships no hedgehog), combat and cleanup through `assertScorpionPhaseStacking`.
	var stacked := Stacking.assert_phase_stacking(state, actor)
	if not stacked.ok:
		return stacked
	if phase == "cleanup":
		return _complete_cleanup(state, actor, data)
	if not _generic_phase(phase):
		return Result.failure("unsupported_action", "该阶段的结束命令尚未接入原生 08 对局")
	return _complete_phase(state, actor)


## OCS 2.1 — Cleanup clears the acting side's disorganization, exploitation and markers, then hands
## the round to the other side. When both sides are done the round rollover rolls weather and opens
## the initiative question.
static func _complete_cleanup(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var next := _completed_cursor(state.cursor)
	if next.is_empty():
		return Round.complete_cleanup(state, actor, data)
	var units: Dictionary = state.units.duplicate(true)
	for id: String in units:
		if str(units[id].get("side")) != actor:
			continue
		units[id].disorganized = false
		units[id].exploit = false
		units[id].fueled = false
		units[id].released = false
	state.units = units
	state.cursor = next
	state.moved = []
	state.combatTargets = []
	state.combatAttackers = []
	state.overrunMarch = null
	state.groundCaptureMove = null
	# OCS 14.8d — the acting side's Cleanup removes the markers placed against it.
	state.trainbusting = Trainbusting.keep_after_cleanup(state.get("trainbusting", []), actor)
	state.phaseOccupancy = PhaseOccupancy.current(state)
	return Result.success(state)


## OCS 5.11 and 9.1 — closing a segment expires the acting side's fuel and release markers and
## starts the movement books of the next segment empty.
static func _complete_phase(state: Dictionary, actor: String) -> Dictionary:
	var next := _completed_cursor(state.cursor)
	if next.is_empty():
		return Result.failure("phase_transition", "无法推进到下一阶段")
	var units: Dictionary = state.units.duplicate(true)
	for id: String in units:
		if str(units[id].get("side")) != actor:
			continue
		units[id].fueled = false
		units[id].released = false
	state.units = units
	state.cursor = next
	state.moved = []
	state.combatTargets = []
	state.combatAttackers = []
	state.overrunMarch = null
	state.groundCaptureMove = null
	state.phaseOccupancy = PhaseOccupancy.current(state)
	return Result.success(state)


static func _generic_phase(phase: String) -> bool:
	if phase == "combat":
		return true
	if phase == ReactionPhase.PHASE:
		return not (ReactionPhase.chain().get("steps", []) as Array).is_empty()
	if phase == ExploitationPhase.PHASE:
		return not (ExploitationPhase.chain().get("steps", []) as Array).is_empty()
	return false


static func _completed_cursor(cursor: Dictionary) -> Dictionary:
	var next := cursor.duplicate(true)
	var index := PHASES.find(str(cursor.get("phase"))) + 1
	if index < PHASES.size():
		next.phase = PHASES[index]
		return next
	if str(cursor.get("phasing")) != str(cursor.get("first")):
		return {}
	next.phasing = "soviet" if str(cursor.phasing) == "axis" else "axis"
	next.phase = PHASES[0]
	return next
