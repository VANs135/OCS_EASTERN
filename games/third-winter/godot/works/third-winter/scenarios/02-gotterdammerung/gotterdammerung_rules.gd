extends RefCounted

## 剧本 02 p.11 原文可执行摘录；不补原文未写的规则。
## 胜利判定沿用 TTW 5.0 / 5.0b：起始 2 VP，≥12 苏胜、≤6 轴胜、7–11 平局，16/−2 突然死亡。

const SCENARIO := "02-gotterdammerung"
const FIRST_TURN_SKIPS := {"supply": true, "replacements": true}
const POSTURES := [
	{"front": 1, "posture": "offensive", "turnsInPosture": 1},
	{"front": 2, "posture": "offensive", "turnsInPosture": 1},
	{"front": 3, "posture": "regrouping", "turnsInPosture": 4},
	{"front": 4, "posture": "regrouping", "turnsInPosture": 4},
]
const BARRAGE := [
	{"front": 1, "state": "ready", "trackSlot": null},
	{"front": 2, "state": "ready", "trackSlot": null},
	{"front": 3, "state": "track", "trackSlot": 1},
	{"front": 4, "state": "track", "trackSlot": 1},
]
const BRIDGES := {"intact": ["D35.13"], "destroyed": ["D25.04"]}
const VICTORY := {"start": 2, "sovietAtOrAbove": 12, "axisAtOrBelow": 6, "suddenSoviet": 16, "suddenAxis": -2}
