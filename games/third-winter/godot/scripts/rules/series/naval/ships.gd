extends RefCounted

## OCS v4.3 §18.1 通用海军：补给、堆叠、地形、移动阶段、速度与 DG 清理。
## 只接收规范化事实；全海域格／沿海格的定义由地图数据注入（留白 sea-hex-definitions）。
## 状态写入（apply*）留在 match／作品层；本模块的 *_after_* 只计算下一状态，不修改入参。
## TypeScript 对照：packages/series/src/naval/ships.ts。

const Constants := preload("res://scripts/rules/series/constants.gd")
const Verdict := preload("res://scripts/rules/series/naval_verdict.gd")
const Blanks := preload("res://scripts/rules/series/naval_blanks.gd")


## OCS 18.1a、12.0：舰船（含登陆艇等海军单位）永远不需要补给。
static func ship_needs_supply(_kind: String) -> bool:
	return false


## OCS 18.1e：舰船可在友方移动、进击与非阶段玩家的反应阶段移动，无需预备标记。
static func can_naval_move_in_phase(input: Dictionary) -> Dictionary:
	var phase := str(input.get("phase", ""))
	var side := str(input.get("side", ""))
	var acting_side := str(input.get("actingSide", ""))
	if phase == "movement" or phase == "exploitation":
		if side != acting_side:
			return Verdict.reject("18.1e", "只能在本方移动／进击阶段移动")
		return Verdict.accept("18.1e")
	if phase == "reaction":
		if side == acting_side:
			return Verdict.reject("18.1e", "反应阶段只能由非阶段玩家移动")
		return Verdict.accept("18.1e")
	return Verdict.reject("18.1e", "舰船只在此三个阶段移动")


## OCS 18.1b、4.8c：同格舰船数量不限；不得与敌方舰船或敌方战斗单位同格。
static func ship_stacking_verdict(input: Dictionary) -> Dictionary:
	if input.get("enemyShips") == true:
		return Verdict.reject("18.1b", "舰船不能与敌方舰船堆叠")
	if input.get("enemyCombatUnits") == true:
		return Verdict.reject("4.8c", "舰船不能与敌方战斗单位同格")
	return Verdict.accept("18.1b")


## OCS 18.1c：大多数舰船只能进入全海域格；登陆艇可在沿海格及与河口相邻的格内移动。
## 地形分类由调用方提供；原文未定义「全海域格」「沿海格」，见留白 sea-hex-definitions。
static func ship_terrain_allowed(input: Dictionary) -> Dictionary:
	var kind := str(input.get("kind", ""))
	var all_sea: bool = input.get("isAllSeaHex") == true
	var coastal: bool = input.get("isCoastalHex") == true
	var river_mouth: bool = input.get("isRiverMouthAdjacent") == true
	if kind == "ship" or kind == "carrier":
		if all_sea:
			return Verdict.accept("18.1c")
		return Verdict.reject("18.1c", "舰船只能进入全海域格（该格未被判定为全海域格）",
			"sea-hex-definitions")
	if all_sea or coastal or river_mouth:
		return Verdict.accept("18.1c")
	return Verdict.reject("18.1c", "登陆艇只能进入全海域格、沿海格或河口相邻格",
		"sea-hex-definitions")


## OCS 18.1e：每格 1MP。
static func ship_step_cost() -> int:
	return int(Constants.value_of("naval.stepMp"))


## OCS 18.1f：普通 20 格／阶段，慢速 10 格；受损单舰转慢速，受损多舰保持原速。
static func ship_movement_budget(input: Dictionary) -> int:
	var damage := str(input.get("damage", "none"))
	if damage == "sunk":
		return 0
	if damage == "damaged" and input.get("multiShip") != true:
		return int(Constants.value_of("naval.speed.damagedSingle"))
	if str(input.get("speedClass", "slow")) == "fast":
		return int(Constants.value_of("naval.speed.fast"))
	return int(Constants.value_of("naval.speed.slow"))


## OCS 18.1d：DG 只在拥有者清理阶段清除；DG 不改变印刷数值。
static func clear_ship_dg_in_cleanup(input: Dictionary) -> bool:
	return str(input.get("phase", "")) == "cleanup" and input.get("dg") == true


## OCS 18.3d-C：第一次 DG 只放标记；第二次移除标记并产生一次命中。
## 只返回下一状态，命中／DG 的落盘由 match／作品层完成。
static func ship_after_dg(ship: Dictionary) -> Dictionary:
	if str(ship.get("damage", "none")) == "sunk":
		return {"ship": ship, "convertedToHit": false}
	if ship.get("dg") != true:
		var marked: Dictionary = ship.duplicate(true)
		marked["dg"] = true
		return {"ship": marked, "convertedToHit": false}
	var cleared: Dictionary = ship.duplicate(true)
	cleared["dg"] = false
	var hit := ship_after_hit(cleared)
	return {"ship": hit.ship, "convertedToHit": true}


## OCS 18.3d-A：第一次命中翻面，第二次沉没；每次命中同时承受一次 DG。受损舰不可修理。
static func ship_after_hit(ship: Dictionary) -> Dictionary:
	if str(ship.get("damage", "none")) == "sunk":
		return {"ship": ship, "sunk": true, "dgApplied": false}
	if str(ship.get("damage", "none")) == "damaged":
		var sunk: Dictionary = ship.duplicate(true)
		sunk["damage"] = "sunk"
		sunk["dg"] = false
		return {"ship": sunk, "sunk": true, "dgApplied": false}
	var damaged: Dictionary = ship.duplicate(true)
	damaged["damage"] = "damaged"
	var dg := ship_after_dg(damaged)
	return {"ship": dg.ship, "sunk": str(dg.ship.get("damage", "")) == "sunk",
		"dgApplied": not bool(dg.convertedToHit)}


## OCS 18.3d：受损的舰船无法被修理。
static func ship_repairable() -> bool:
	return false
