extends RefCounted

## 剧本 05 p.37 原文可执行摘录；不补原文未写的规则。
## 胜利判定：苏军终局须同一机步/坦克军 ≥4 RE 位于 A1.18–A1.35 西缘；轴心阻止即胜。
## 可选 4.1 带入 58 装甲军时，轴心还须终局占 Tarnopol A14.22。原生只按 VP 结算，未接该条件。

const SCENARIO := "05-ii-ss-pz-corps-strike"
const TURNS := 6
const FIRST := "axis"
const FIRST_TURN_WEATHER := {"ground": "mud", "flight": "limited"}
const BARRAGE := false
const RANDOM_EVENTS := false
const POSTURES := [
	{"front": 1, "posture": "offensive", "turnsInPosture": 5},
	{"front": 2, "posture": "offensive", "turnsInPosture": 5},
]
const FORTRESSES := ["A14.22", "A13.05"]
const VICTORY := {"sameCorpsRe": 4, "westEdge": ["A1.18", "A1.35"],
	"optional58PzHold": "A14.22", "requireTrace": false}
const VARIABLE_REPLACEMENTS := {"rolls": 1, "divisor": 2, "round": "up", "takeHigherOfArEq": true}
const RVGK_MINIMUM_EXEMPT := true
const LUFTFLOTTE_4 := false
const RAIL_CAPACITY := {"soviet": 4.5, "axis": 5, "sovietReserve": 7, "axisReserve": 4}
