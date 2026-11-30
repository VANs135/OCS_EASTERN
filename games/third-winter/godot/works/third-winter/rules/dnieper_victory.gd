extends RefCounted

## TTW 5.0 / 5.0b — 战役 VP 胜负与突然死亡。
## VP 为苏军分数：≥12 苏胜、≤6 轴胜、其余平局；达到 16 / −2 立即结束。

const SOVIET_WIN := 12
const AXIS_WIN := 6
const SUDDEN_SOVIET := 16
const SUDDEN_AXIS := -2


static func initial(opening_vp: int, facts: Dictionary) -> Dictionary:
	return {"score": int(facts.get("start", opening_vp)), "ledger": [],
		"sources": (facts.get("sources", []) as Array).duplicate(true)}


static func score(state: Dictionary) -> int:
	var ledger: Dictionary = state.get("campaign", {}).get("vp", {})
	return int(ledger.get("score", int(state.get("vp", 0)) + int(state.get("sovietVp", 0))))


## TTW SR §5.0a。重复计分的 HQ 歼灭保留每次来源，单次条件用 once_key 去重。
static func credit(state: Dictionary, source: String, points: int, reference := "", once_key := "") -> void:
	var campaign: Dictionary = state.get("campaign", {})
	var vp: Dictionary = campaign.get("vp", initial(score(state), {}))
	var ledger: Array = vp.ledger
	if once_key != "":
		for entry: Dictionary in ledger:
			if entry.get("onceKey") == once_key:
				return
	var posted := points
	for row: Dictionary in vp.sources:
		if row.get("type") == source:
			posted = int(row.points)
			break
	if posted == 0:
		return
	ledger.append({"source": source, "points": posted, "reference": reference,
		"turn": int(state.get("turn", 1)), "onceKey": once_key})
	vp.score = int(vp.score) + posted
	campaign["vp"] = vp
	state["campaign"] = campaign


## TTW SR §5.0a：1943-10-05 在苏军清整时按轴心战斗单位实际占据判定。
static func settle_cleanup(state: Dictionary, actor: String) -> void:
	if actor != "soviet" or str(state.get("when", {}).get("date", "")) != "1943-10-05":
		return
	for unit: Dictionary in state.get("opening", {}).get("units", {}).values():
		if unit.get("side") == "axis" and unit.get("combat") == true \
				and unit.get("hex") in ["B41.6", "B42.6"]:
			credit(state, "occupation_timed", -1, "Poltava", "poltava-1943-10-05")
			return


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
		"turn": int(next.get("turn", 1)), "vp": score(next)}
	next["cursor"] = {"phase": "ended", "reason": reason, "winner": winner}
	return next
