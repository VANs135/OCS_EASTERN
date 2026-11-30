extends RefCounted

## OCS v4.3 §2.4 — 同步操作回合（Simulcast）。
## 双方玩家都宣布后，同一回合内同时执行回合流程；禁止战斗、轰炸以及陆地、水域或空中的
## 任何攻击/袭击行为。反应、战斗与进击阶段因此没有可做的事。
## 对局入口的宣告、席位与状态写入待协议接入；本模块只给中立判定。

const FORBIDDEN_ACTIONS := ["combat", "barrage", "overrun", "air-strike", "naval-attack", "raid",
	"airstrike", "air-barrage", "naval-barrage", "bombard"]
const SKIPPED_PHASES := ["reaction", "combat", "exploitation"]


## 2.4：只有双方都宣布该回合为同步操作回合才生效。
static func can_declare(input: Dictionary) -> Dictionary:
	if input.get("axis", false) != true or input.get("soviet", false) != true:
		return {"ok": false, "rule": "2.4", "reason": "需要双方都宣布同步操作回合"}
	return {"ok": true, "rule": "2.4"}


## 2.4-1：同步操作回合中双方同时执行回合流程。
static func sides_act_together() -> bool:
	return true


## 2.4-2/3：禁止战斗、轰炸与任何攻击/袭击行为。
static func action_allowed(action: String) -> bool:
	return not FORBIDDEN_ACTIONS.has(action)


## 没有战斗与轰炸后，反应、战斗与进击阶段无行动可做。
static func phase_skippable(phase: String) -> bool:
	return SKIPPED_PHASES.has(phase)
