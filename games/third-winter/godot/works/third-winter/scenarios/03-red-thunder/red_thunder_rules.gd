extends RefCounted

## 剧本 03 p.22 原文可执行摘录；不补原文未写的规则。
## 胜利判定沿用 TTW 5.0 / 5.0b：起始 4 VP，≥12 苏胜、≤6 轴胜、7–11 平局，16/−2 突然死亡。

const SCENARIO := "03-red-thunder"
const TURNS := 6
const FIRST := "axis"
const FIRST_TURN_WEATHER := {"ground": "mud", "flight": "limited"}
const BARRAGE := false
const POSTURES := [
	{"front": 1, "posture": "offensive", "turnsInPosture": 5},
	{"front": 2, "posture": "offensive", "turnsInPosture": 5},
	{"front": 3, "posture": "regrouping", "turnsInPosture": 0},
]
const FORTRESSES := ["A14.22", "A13.05", "C26.20", "C55.04"]
const VICTORY := {"start": 4, "sovietAtOrAbove": 12, "axisAtOrBelow": 6, "suddenSoviet": 16, "suddenAxis": -2}
const MUD_END_AFTER := 3
