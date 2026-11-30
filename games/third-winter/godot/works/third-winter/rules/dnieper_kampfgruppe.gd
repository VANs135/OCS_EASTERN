extends RefCounted

## TTW 2.4e — 轴心 Kampfgruppe 的特别反应能力。
## 01 数据包没有 KG 标记算子、也没有标记所属单位的记账，因此本模块只落规则层函数：
## 反应骰取半得可用 KG 数、KG 单位资格（德军 + 轮式/履带移动面）、认领配额
## （本阶段视为已释放预备并已加油）、实际动用后放 2T。
## 数据缺口：无 KG 标记身份/所属单位/“3 RE+1 连”的连级标识，界面暂不提供入口。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const DnieperMovement := preload("res://works/third-winter/rules/dnieper_movement.gd")

const TYPE_ROLL := "roll-campaign-kampfgruppe"
const TYPE_CLAIM := "claim-campaign-kampfgruppe"
const TYPE_SUPPLY := "place-campaign-kampfgruppe-supply"
const SUPPLY_TOKENS := 2


## 2.4e：掷 1 骰，结果取半（向下）＝ 本反应阶段可行动的 KG 数。
static func quota_from_roll(roll: int) -> int:
	return floori(float(clampi(roll, 1, 6)) / 2.0)


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var kind := str(action.get("type", ""))
	if kind == TYPE_ROLL:
		return roll(state, actor)
	if kind == TYPE_CLAIM:
		return claim(state, actor, action.get("unitIds", []), data)
	if kind == TYPE_SUPPLY:
		return place_supply(state, actor, str(action.get("hex", "")))
	return Result.failure("campaign_action_unavailable", "这项 KG 操作尚未迁移")


## 每个轴心反应阶段只掷一次；返回的 quota 供认领。
static func roll(state: Dictionary, actor: String) -> Dictionary:
	var gate := _reaction_gate(state, actor)
	if not gate.ok:
		return gate
	if state.get("kampfgruppeReaction") != null:
		return Result.failure("kampfgruppe_rolled", "本反应阶段已经掷过 KG 骰")
	var draw := Rng.roll_die(state.get("rng", {}))
	if not draw.ok:
		return draw
	var next: Dictionary = state.duplicate(true)
	next["rng"] = draw.value.rng
	# C-63-64 让取半后 +1；C-65-66 锁死为 0（除非用预备标记，而预备不能被认领）。
	var quota := maxi(0, quota_from_roll(int(draw.value.value)) \
		+ int(state.get("kgReactionModifier", 0)))
	next["kampfgruppeReaction"] = {"quota": quota, "used": [], "supplyPlaced": false,
		"die": int(draw.value.value)}
	return Result.success(next)


## 认领一个 KG：单位须为德军且移动面为轮式/履带；本阶段按已释放预备、已加油处理。
static func claim(state: Dictionary, actor: String, unit_ids: Variant, data: Dictionary) -> Dictionary:
	var gate := _reaction_gate(state, actor)
	if not gate.ok:
		return gate
	var reaction: Variant = state.get("kampfgruppeReaction")
	if not reaction is Dictionary:
		return Result.failure("kampfgruppe_not_rolled", "先掷 KG 反应骰")
	var window: Dictionary = reaction
	var used: Array = (window.get("used", []) as Array).duplicate()
	if used.size() >= int(window.get("quota", 0)):
		return Result.failure("kampfgruppe_quota", "本反应阶段可行动的 KG 已用完")
	if not unit_ids is Array or (unit_ids as Array).is_empty():
		return Result.failure("kampfgruppe_units", "请选择与 KG 标记同格的单位")
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var seen := {}
	var ids := []
	for raw: Variant in unit_ids:
		var unit_id := str(raw)
		if unit_id == "" or seen.has(unit_id):
			return Result.failure("kampfgruppe_units", "KG 单位名单重复或为空")
		seen[unit_id] = true
		var unit: Dictionary = units.get(unit_id, {})
		if unit.is_empty() or str(unit.get("side", "")) != actor:
			return Result.failure("kampfgruppe_units", "KG 单位必须是本方算子：%s" % unit_id)
		if not eligible(unit, data):
			return Result.failure("kampfgruppe_units", "KG 只收德军轮式/履带单位：%s" % unit_id)
		if str(unit.get("mode", "combat")) == "strat":
			return Result.failure("kampfgruppe_units", "战略模式单位不能作为 KG 行动：%s" % unit_id)
		if unit.has("reserve"):
			return Result.failure("kampfgruppe_units", "带预备标记的 KG 不能获得反应放行：%s" % unit_id)
		ids.append(unit_id)
	var next: Dictionary = state.duplicate(true)
	for unit_id: String in ids:
		next.opening.units[unit_id]["released"] = true
		next.opening.units[unit_id]["fueled"] = true
	used.append(ids[0])
	next["kampfgruppeReaction"] = {"quota": int(window.get("quota", 0)), "used": used,
		"supplyPlaced": bool(window.get("supplyPlaced", false)),
		"die": int(window.get("die", 0))}
	return Result.success(next)


## 2.4e：本反应阶段实际动过的 KG 所在格放 2T，每阶段一次。
static func place_supply(state: Dictionary, actor: String, hex: String) -> Dictionary:
	var gate := _reaction_gate(state, actor)
	if not gate.ok:
		return gate
	var reaction: Variant = state.get("kampfgruppeReaction")
	if not reaction is Dictionary:
		return Result.failure("kampfgruppe_not_rolled", "先掷 KG 反应骰")
	var window: Dictionary = reaction
	if (window.get("used", []) as Array).is_empty():
		return Result.failure("kampfgruppe_idle", "本反应阶段还没有 KG 行动")
	if bool(window.get("supplyPlaced", false)):
		return Result.failure("kampfgruppe_supply_placed", "本反应阶段的 2T 已经放过")
	if hex == "":
		return Result.failure("kampfgruppe_supply_hex", "请选择放 2T 的格")
	var next: Dictionary = state.duplicate(true)
	var dumps: Dictionary = next.get("supplyDumps", {})
	var by_hex: Dictionary = dumps.get(actor, {})
	by_hex[hex] = int(by_hex.get(hex, 0)) + SUPPLY_TOKENS
	dumps[actor] = by_hex
	next["supplyDumps"] = dumps
	next["kampfgruppeReaction"] = {"quota": int(window.get("quota", 0)),
		"used": (window.get("used", []) as Array).duplicate(), "supplyPlaced": true,
		"die": int(window.get("die", 0))}
	return Result.success(next)


## 德军判定沿用导出包的单位名首词（Ge）；移动面 MA 类型须为 Truck/Track。
static func eligible(unit: Dictionary, data: Dictionary) -> bool:
	if str(unit.get("side", "")) != "axis":
		return false
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
	if not str(definition.get("name", "")).begins_with("Ge "):
		return false
	var profile: Variant = definition.get("moveProfile")
	if not profile is Dictionary:
		return false
	return str((profile as Dictionary).get("mobility", "")) in ["truck", "track"]


## 2.4e 只在轴心的反应阶段生效（苏军行动时的非行动方）。
static func _reaction_gate(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reaction":
		return Result.failure("kampfgruppe_phase", "KG 特别反应只在反应阶段")
	if actor != "axis":
		return Result.failure("kampfgruppe_side", "只有轴心有 KG 特别反应能力")
	if DnieperMovement.acting_side(cursor) != actor:
		return Result.failure("kampfgruppe_wrong_side", "当前不是轴心的反应阶段")
	if str(state.get("lateTurnSegment", "")) != "movement":
		return Result.failure("kampfgruppe_segment", "反应移动段已经结束")
	return Result.success(true)
