extends RefCounted

## OCS v4.3 §9.5–9.13 正规战斗七步：顺序、责任方与窗口动作（作品/剧本中立）。
## 状态写入、掷骰、损失落地与进击仍在作品/剧本层；这里只给"第几步、谁答、答什么"。

const STEPS := [
	"defender-supply", "attacker-rating", "defender-rating", "defender-terrain",
	"attacker-result", "defender-result", "advance",
]

const ACTIONS := {
	"defender-supply": "defend-combat",
	"attacker-rating": "select-combat-rating",
	"defender-rating": "select-combat-rating",
	"defender-terrain": "choose-combat-terrain",
	"attacker-result": "resolve-combat",
	"defender-result": "resolve-combat",
	"advance": "advance-after-combat",
}

const OWNERS := {
	"defender-supply": "defender",
	"attacker-rating": "attacker",
	"defender-rating": "defender",
	"defender-terrain": "defender",
	"attacker-result": "attacker",
	"defender-result": "defender",
	"advance": "attacker",
}


static func initial() -> String:
	return STEPS[0]


## 下一步；`advance` 之后返回空串（战斗结束）。
static func next(step: String) -> String:
	var index := STEPS.find(step)
	return "" if index < 0 or index + 1 >= STEPS.size() else STEPS[index + 1]


static func is_step(step: String) -> bool:
	return STEPS.has(step)


## "attacker" / "defender"；未知步骤返回空串。
static func owner(step: String) -> String:
	return str(OWNERS.get(step, ""))


static func action(step: String) -> String:
	return str(ACTIONS.get(step, ""))
