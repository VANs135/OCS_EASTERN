extends RefCounted

## 剧本 06 p.43 原文可执行摘录；不补原文未写的规则。
## 胜利判定：苏军须造成罗马尼亚崩溃（2.5b），轴心阻止即胜；无 VP 累计，原生未接该判定。

const SCENARIO := "06-rumanian-finish"
const TURNS := 6
const FIRST := "axis"
const FIRST_TURN_WEATHER := {"ground": "mud", "flight": "limited"}
const BARRAGE := false
const RANDOM_EVENTS := false
const POSTURES := [
	{"front": 2, "posture": "offensive", "turnsInPosture": 5},
	{"front": 3, "posture": "offensive", "turnsInPosture": 5},
]
const FORTRESSES := ["C26.20", "C55.04"]
const VICTORY := {"type": "rumanian-collapse", "rule": "2.5b", "vp": "none"}
const VARIABLE_REPLACEMENTS := {"rolls": 1, "divisor": 2, "round": "up", "takeHigherOfArEq": true}
const RVGK_MINIMUM_EXEMPT := true
const LUFTFLOTTE_4 := false
const OFF_MAP_AIR := {"bases": 2, "level": 3, "distanceFromEastEdge": 10, "freeRefit": true,
	"canReceiveSP": true, "patrolZone": false, "immuneToAxisAir": true}
const RAIL_CAPACITY := {"soviet": 4, "axis": 5, "sovietReserve": 7, "axisReserve": 4}
const RAIL_GAUGE := {"soviet": ["C31.29", "C45.27", "C50.16", "C58.11"],
	"wrong": ["C35.35", "C41.35", "C44.26"]}
