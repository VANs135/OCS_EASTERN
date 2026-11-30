extends RefCounted

## OCS v4.3 §4.9a–e、§4.8b — 战雾与信息展示纪律。
## 结构移植自斯摩棱斯克已验收的 fog 规则：堆叠顺序检查、敌方堆叠可见层、
## 战斗公开数值、共识开关推导出的秘密掷骰/同步回合/外盒隐藏纪律。
## 第三冬的格号、算子来源与界面投影片留在作品层。

const FOG_RULE := "4.9a"
const STACK_ORDER_RULE := "4.8b"
const COMBAT_REVEAL_RULE := "4.9b"
const SECRET_ROLL_RULE := "4.9e"

## 4.9a：对手无权知道的项目（界面据此隐藏字段）。
const HIDDEN_FROM_OPPONENT := [
	"堆叠内其余算子（永远不能检查敌方堆叠）",
	"部队储备（internal stocks）",
	"已损失的军力（steps lost）",
	"堆叠枚数",
]


static func other_side(side: String) -> String:
	return "soviet" if side == "axis" else "axis"


static func side_label(side: String) -> String:
	return "轴心国" if side == "axis" else "苏联"


## 4.9a：最上方战斗模式的可攻击单位；若全堆叠无 ZOC，则退为最上方战斗单位。
## 堆叠顺序取调用方给出的数组顺序（所有者的实际摆放），本模块不重排。
static func top_combat_unit_of(units: Array) -> Variant:
	var ground: Array = []
	for unit: Dictionary in units:
		if str(unit.get("kind", "")) == "ground" and unit.get("isHedgehog") != true:
			ground.append(unit)
	if ground.is_empty():
		return null
	var any_zoc := false
	for unit: Dictionary in ground:
		if unit.get("projectsZoc", false) == true:
			any_zoc = true
			break
	if any_zoc:
		for unit: Dictionary in ground:
			if unit.get("inCombatMode", false) == true and unit.get("attackCapable", false) == true:
				return unit
	for unit: Dictionary in ground:
		if unit.get("isCombat", false) == true:
			return unit
	return null


## 4.9a：最上方的激活飞机（与地面单位分开计算；4.8b E 要求激活飞机在所有地面单位之上）。
static func top_active_plane_of(units: Array) -> Variant:
	for unit: Dictionary in units:
		if str(unit.get("kind", "")) == "air" and str(unit.get("airStatus", "")) == "active":
			return unit
	return null


## 4.8b C/D/E/F：堆叠顺序合规检查。只报事实，不替玩家重排。
static func stack_order_issues(units: Array, facts: Dictionary) -> Array:
	var issues: Array = []
	var ground: Array = []
	for unit: Dictionary in units:
		if str(unit.get("kind", "")) == "ground":
			ground.append(unit)
	if ground.is_empty():
		return issues
	var top_ground: Dictionary = ground[0]
	var last_ground := -1
	for index: int in units.size():
		if str((units[index] as Dictionary).get("kind", "")) == "ground":
			last_ground = index
	var plane_below := false
	for index: int in range(last_ground + 1, units.size()):
		var unit: Dictionary = units[index]
		if str(unit.get("kind", "")) == "air" and str(unit.get("airStatus", "")) == "active":
			plane_below = true
			break
	if plane_below:
		issues.append({"rule": STACK_ORDER_RULE, "detail": "激活飞机应放在所有地面单位上方（4.8b E）"})
	var zoc_sources: Array = []
	for unit: Dictionary in ground:
		if unit.get("projectsZoc", false) == true:
			zoc_sources.append(unit)
	if not zoc_sources.is_empty() and top_ground.get("projectsZoc", false) != true:
		var ids: Array = []
		for unit: Dictionary in zoc_sources:
			ids.append(str(unit.get("id", "")))
		issues.append({"rule": STACK_ORDER_RULE, "unitId": str(zoc_sources[0].get("id", "")),
			"detail": "有 ZOC 的单位（%s）应在堆叠最上方（4.8b C）" % "、".join(ids)})
	if zoc_sources.is_empty() and is_hq_like(top_ground) \
			and facts.get("enemyGroundUnitAdjacent", false) == true:
		issues.append({"rule": STACK_ORDER_RULE, "unitId": str(top_ground.get("id", "")),
			"detail": "相邻格有敌方地面单位时，指挥部不得作为该格堆叠最上方的战斗单位（4.8b D）"})
	var hedgehog_index := -1
	for index: int in ground.size():
		if ground[index].get("isHedgehog") == true:
			hedgehog_index = index
			break
	if hedgehog_index > 0:
		issues.append({"rule": STACK_ORDER_RULE, "unitId": str(ground[hedgehog_index].get("id", "")),
			"detail": "环形工事应是堆叠最上方的地面单位（4.8b F）"})
	return issues


## 4.8b D：指挥部判据只取调用方给的显示名；判错只影响一条提示，不影响可见性裁剪。
static func is_hq_like(unit: Dictionary) -> bool:
	var name := str(unit.get("name", ""))
	return name.contains("HQ") or name.contains("指挥部") or name.contains("Army") \
		or name.contains("Front") or name.contains("Kessel")


## 4.9b：战斗中须公开的数值；不展示对手算子明细。
static func combat_reveal(input: Dictionary) -> Dictionary:
	return {
		"rule": COMBAT_REVEAL_RULE,
		"actionRating": int(input.get("actionRating", 0)),
		"atEffects": str(input.get("atEffects", "")),
		"totalStrength": float(input.get("totalStrength", 0)),
		"countersRevealed": false,
		"detail": str(input.get("detail", "")),
	}


## 4.9a：某格对某方的展示结论。viewer 为 null 表示单人局，不做裁剪。
## 返回 mode:"full" 或 mode:"topOnly"。
static func hex_display(input: Dictionary) -> Dictionary:
	var units: Array = input.get("units", [])
	var hedgehog := false
	for unit: Dictionary in units:
		if unit.get("isHedgehog") == true:
			hedgehog = true
			break
	var viewer: Variant = input.get("viewer")
	if viewer == null:
		return {"mode": "full", "rule": FOG_RULE, "hex": input.get("hex"),
			"units": units.duplicate(true), "hedgehog": hedgehog}
	var enemy: Array = []
	for unit: Dictionary in units:
		if str(unit.get("side", "")) != str(viewer):
			enemy.append(unit)
	if enemy.is_empty():
		return {"mode": "full", "rule": FOG_RULE, "hex": input.get("hex"),
			"units": units.duplicate(true), "hedgehog": hedgehog}
	var top: Variant = top_combat_unit_of(enemy)
	var plane: Variant = top_active_plane_of(enemy)
	var has_zoc := false
	for unit: Dictionary in enemy:
		if unit.get("projectsZoc", false) == true:
			has_zoc = true
			break
	var top_unit: Dictionary = top if top is Dictionary else {}
	var reveal: Variant = input.get("reveal")
	return {
		"mode": "topOnly",
		"rule": FOG_RULE,
		"hex": input.get("hex"),
		"top": top,
		"topActivePlane": plane,
		"hedgehog": hedgehog,
		"hasZoc": has_zoc,
		"topFlags": {
			"strat": str(top_unit.get("mode", "")) == "strat",
			"dg": top_unit.get("dg") == true,
			"outOfSupply": top_unit.get("outOfSupply") == true,
		},
		"denied": HIDDEN_FROM_OPPONENT.duplicate(),
		"stackSizeHidden": true,
		"reveal": reveal,
	}


## 4.9a：该格对 viewer 可见的算子 id。敌方格只给最上方战斗单位、最上方激活飞机与中立设施；
## 不透露枚数，调用方不得画「＋N」角标。
static func visible_unit_ids(input: Dictionary) -> Array:
	var units: Array = input.get("units", [])
	var viewer: Variant = input.get("viewer")
	if viewer == null:
		return _ids(units)
	var own := 0
	for unit: Dictionary in units:
		if str(unit.get("side", "")) == str(viewer):
			own += 1
	if own == units.size():
		return _ids(units)
	var enemy: Array = []
	for unit: Dictionary in units:
		if str(unit.get("side", "")) != str(viewer):
			enemy.append(unit)
	var picks: Array = []
	var top: Variant = top_combat_unit_of(enemy)
	if top is Dictionary:
		picks.append(top)
	var plane: Variant = top_active_plane_of(enemy)
	if plane is Dictionary:
		picks.append(plane)
	for unit: Dictionary in enemy:
		if unit.get("isFacility") == true:
			picks.append(unit)
	var result: Array = []
	for unit: Dictionary in picks:
		var id := str(unit.get("id", ""))
		if not result.has(id):
			result.append(id)
	return result


## 2.4 / 4.9e / 专规外盒隐藏：由双方共识推导信息纪律；未作答与不采纳都按默认态关闭。
static func hidden_info_policy(decisions: Array, optional_rule_keys: Array = []) -> Dictionary:
	var hide_boxes := _adopted(decisions, ["地图外盒", "1.4"])
	var secret_rolls := _adopted(decisions, ["秘密掷骰", "4.9e"])
	var simulcast := _adopted(decisions, ["同步操作回合", "2.4"])
	var optional: Array = []
	for key: String in optional_rule_keys:
		if _adopted_text(decisions, key):
			optional.append(key)
	var on: Array = []
	if hide_boxes:
		on.append("地图外盒对对手隐藏（专规 1.4）")
	if secret_rolls:
		on.append("掷骰秘密进行（4.9e）")
	if simulcast:
		on.append("同步操作回合（2.4）")
	if not optional.is_empty():
		on.append("可选规则与房规：%s" % "、".join(optional))
	return {
		"rule": "4.0",
		"hideOffMapBoxes": hide_boxes,
		"secretRolls": secret_rolls,
		"simulcast": simulcast,
		"optionalRules": optional,
		"decisions": decisions.duplicate(true),
		"detail": "未启用任何加强战雾的纪律（公开掷骰、地图外盒可见）" if on.is_empty() \
			else "已生效的信息纪律：%s" % "；".join(on),
	}


## 4.9e：启用秘密掷骰后，只有掷骰方可见骰面；否则一律公开。
static func roll_visible_to(input: Dictionary) -> bool:
	var policy: Dictionary = input.get("policy", {})
	if policy.get("secretRolls", false) != true:
		return true
	return str(input.get("viewer", "")) == str(input.get("rollingSide", ""))


static func _adopted(decisions: Array, needles: Array) -> bool:
	for decision: Dictionary in decisions:
		if decision.get("adopted") != true:
			continue
		var item := str(decision.get("item", ""))
		for needle: String in needles:
			if item.contains(needle):
				return true
	return false


static func _adopted_text(decisions: Array, needle: String) -> bool:
	for decision: Dictionary in decisions:
		if decision.get("adopted") == true and str(decision.get("item", "")).contains(needle):
			return true
	return false


static func _ids(units: Array) -> Array:
	var result: Array = []
	for unit: Dictionary in units:
		result.append(str(unit.get("id", "")))
	return result
