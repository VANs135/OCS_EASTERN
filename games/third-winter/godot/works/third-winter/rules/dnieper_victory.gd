extends RefCounted

## TTW 5.0 / 5.0b — 战役 VP 胜负与突然死亡。
## VP 为苏军分数：≥12 苏胜、≤6 轴胜、其余平局；达到 16 / −2 立即结束。

const SOVIET_WIN := 12
const AXIS_WIN := 6
const SUDDEN_SOVIET := 16
const SUDDEN_AXIS := -2


static func result_for(vp: int) -> String:
	if vp >= SOVIET_WIN:
		return "soviet"
	if vp <= AXIS_WIN:
		return "axis"
	return "draw"


## 返回 "" 表示未触发突然死亡。
static func sudden_death(vp: int) -> String:
	if vp >= SUDDEN_SOVIET:
		return "soviet"
	if vp <= SUDDEN_AXIS:
		return "axis"
	return ""


## 收口：写 victory 记录并把 cursor 停在 ended。
static func finish(state: Dictionary, winner: String, reason: String) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	next["victory"] = {"winner": winner, "reason": reason,
		"turn": int(next.get("turn", 1)), "vp": int(next.get("vp", 0))}
	next["cursor"] = {"phase": "ended", "reason": reason, "winner": winner}
	return next
