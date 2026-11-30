extends RefCounted

## OCS v4.3 §8.0–§8.1 — 突袭的纯判定：每枚攻方至少 3 MP、解冻天气禁止、相邻敌格、
## 进格成本为数值且不超过 3 MP、续走时卡车在未抵消 ZOC 停步与余量足够。
## 阶段窗口、盘面写入、补给支付与作品字段差异留在作品层。

const Constants := preload("res://scripts/rules/series/constants.gd")

const COST_KEY := "overrun.costMp"


## OCS v4.3 §8.1a — 每枚突袭攻方花费 3 MP，取自通规契约常量。
static func cost_mp() -> int:
	return int(Constants.value_of(COST_KEY))


## OCS v4.3 §8.1a — 解冻天气禁止突袭。
static func weather_refusal(ground: String) -> String:
	return "weather" if ground == "thaw" else ""


## 突袭攻方名单重复。
static func duplicate_refusal(seen: Dictionary, unit_id: String) -> String:
	return "duplicate" if seen.has(unit_id) else ""


## 突袭攻方基础资格：在场、本方、可攻击；require_combat 供要求战斗面的作品使用。
static func attacker_refusal(unit: Dictionary, side: String, require_combat := false) -> String:
	if unit.is_empty() or str(unit.get("side", "")) != side or unit.get("attackCapable") != true:
		return "attacker"
	if require_combat and unit.get("combat") != true:
		return "attacker"
	return ""


## 不在盘面的单位（无 hex）不能作为攻方。
static func on_map_refusal(unit: Dictionary) -> String:
	return "attacker" if str(unit.get("hex", "")) == "" else ""


static func disorganized_refusal(unit: Dictionary) -> String:
	return "disorganized" if unit.get("disorganized", false) == true else ""


## OCS v4.3 §8.1 — 只有战斗/移动面可以突袭；作品可另按模式效果判定。
static func mode_refusal(unit: Dictionary) -> String:
	return "mode" if not (str(unit.get("mode", "combat")) in ["combat", "move"]) else ""


## 原作品用字段存在与否代表预备状态，保留该口径。
static func reserve_refusal(unit: Dictionary) -> String:
	return "reserve" if unit.has("reserve") else ""


## OCS v4.3 §5.7 — 反应阶段只有已释放的预备可以突袭。
static func reaction_refusal(unit: Dictionary) -> String:
	return "reaction" if unit.get("released", false) != true else ""


## OCS v4.3 §5.9 — 进击阶段只有带进击标记或已释放的预备可以突袭。
static func exploitation_refusal(unit: Dictionary) -> String:
	if unit.get("exploit", false) == true or unit.get("released", false) == true:
		return ""
	return "exploit"


## 本阶段已动；突袭自己留下的余量续走不算重复已动。
static func moved_refusal(unit_id: String, moved: Array, resumed := false) -> String:
	return "moved" if moved.has(unit_id) and not resumed else ""


## 本阶段开始时缺少该单位的堆叠记录。
static func origins_missing(origins: Dictionary, unit_id: String) -> bool:
	return not origins.has(unit_id)


## OCS v4.3 §8.1 — 一起突袭的攻方必须本阶段开始时就同堆。
static func stack_start_refusal(origins: Dictionary, unit_id: String, first_id: String) -> String:
	if origins_missing(origins, unit_id):
		return "stack_start"
	return "stack_start" if str(origins.get(unit_id, "")) != str(origins.get(first_id, "")) else ""


## OCS v4.3 §12.5 — 机械化单位须先加油。
static func fuel_refusal(unit: Dictionary) -> String:
	return mobility_fuel_refusal(str(unit.get("mobility", "")), unit.get("fueled", false))


static func mobility_fuel_refusal(mobility: String, fueled: Variant) -> String:
	if mobility != "leg" and fueled != true:
		return "fuel"
	return ""


## OCS v4.3 §8.1a — 每枚攻方至少要有 3 MP。
static func allowance_refusal(allowance: Variant) -> String:
	if not (allowance is int or allowance is float) or float(allowance) < float(cost_mp()):
		return "mp"
	return ""


## 首枚攻方确定出发点，其余必须同格。
static func same_origin(origin: String, hex: String) -> bool:
	return origin == "" or origin == hex


## OCS v4.3 §8.1b/8.1d — 目标须相邻、有敌战斗单位；敌方补给源格除外。
static func target_refusal(origin: String, target: String, neighbors: Dictionary,
		defender_present: bool, enemy_source := false) -> String:
	if target == "" or not (neighbors.get(origin, []) as Array).has(target):
		return "target"
	if enemy_source:
		return "enemy_source"
	if not defender_present:
		return "defender"
	return ""


## OCS v4.3 §8.1b — 进格成本须为数值且不超过 3 MP。
static func entry_refusal(step: Variant) -> String:
	if not (step is int or step is float) or float(step) > float(cost_mp()):
		return "entry"
	return ""


## 突袭余量续走：必须有攻方余量与路线。
static func march_refusal(ids: Array, path: Array) -> String:
	return "path" if ids.is_empty() or path.is_empty() else ""


## 续走攻方仍须在场、非混乱且机械化已加油。
static func continuation_refusal(unit: Dictionary) -> String:
	if unit.is_empty():
		return "march"
	var reason := disorganized_refusal(unit)
	if reason != "":
		return "disorganized"
	return fuel_refusal(unit)


## OCS v4.3 §8.1d — 不能进入敌战斗格或敌补给源。
static func path_blocked(to: String, enemy_combat: Array, enemy_sources: Array) -> bool:
	return enemy_combat.has(to) or enemy_sources.has(to)


## OCS v4.3 §6.3 — 卡车在未抵消 ZOC 中须停下或再次突袭。
static func truck_zoc_blocked(mobility: String, from: String, unnegated: Array) -> bool:
	return mobility == "truck" and unnegated.has(from)


## 余量不足以支付该步。
static func remaining_refusal(remaining: Variant, step: Variant) -> bool:
	return not (step is int or step is float) or int(remaining) < int(step)
