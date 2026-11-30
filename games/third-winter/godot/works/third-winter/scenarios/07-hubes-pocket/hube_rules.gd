extends RefCounted

## 剧本 07 p.49 原文可执行摘录；不补原文未写的规则。
## 胜利判定：终局按轴心符合条件单位每 4 个 1 VP，外加 Tarnopol +3、4 Pz A HQ 被毁 −1；
## 10+ 大胜、7+ 小胜、5+ 平、<5 苏胜。原生只按 VP 结算，未接该计分。

const SCENARIO := "07-hubes-pocket"
const TURNS := 8
const FIRST := "soviet"
const FIRST_TURN_WEATHER := {"ground": "freeze", "flight": "limited"}
const FIRST_TURN_SKIPS := {"supply": true, "replacements": true}
const BARRAGE := false
const RANDOM_EVENTS := false
const POSTURES := [
	{"front": 1, "posture": "offensive", "alwaysOffensive": true},
	{"front": 2, "posture": "offensive", "alwaysOffensive": true},
]
const FORTRESSES := ["A14.22"]
const MOVEMENT_BOUNDS := {"northOfRow": 25, "dnestr": ["A2.21", "A34.01"]}
const VICTORY := {"type": "vp_threshold", "startQualifyingUnits": 76, "perUnits": 4, "perPoints": 1,
	"major": 10, "minor": 7, "draw": 5, "tarnopol": "A14.22", "tarnopolPoints": 3, "hqDestroyedPoints": -1}
const NO_RAIL_CAP := true
const NO_REPLACEMENTS := true
const NO_RVGK := true
const SUPPLY_AWARDS := {"sovietSPPerTurn": 6, "axisSPPerTurn": 9, "axisPaxPerTurn": 1,
	"axisAlertPerTurn": 1, "axisFirstTwoSpHexes": ["A1.22", "A1.24"], "fiveAprEqRoll": "AR5"}
const FRONT_BOUNDARIES := {"centerDivided": true, "multiUnitFormationsPerFront": 8}
const OFF_MAP_AIR := {"hexes": ["A01.30", "A02.17"], "normalBase": true, "freeRefit": true,
	"luftflotte4Immobile": true}
