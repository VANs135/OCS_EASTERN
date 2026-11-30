extends RefCounted

## OCS v4.3 §18.4 登陆艇（含 DUKW、LST）：堆叠、移动力、装载、形态切换与 LST 港口。
## 点数化命中结算只计算下一状态；落盘由 match／作品层完成。
## TypeScript 对照：packages/series/src/naval/landing-craft.ts。

const Constants := preload("res://scripts/rules/series/constants.gd")
const Verdict := preload("res://scripts/rules/series/naval_verdict.gd")


## OCS 18.4a：登陆艇不计入堆叠。
static func landing_craft_counts_for_stacking() -> bool:
	return false


## OCS 18.4b：登陆艇为慢速舰（10 格／阶段）；DUKW 每阶段 8 格。
static func landing_craft_movement_budget(kind: String) -> int:
	if kind == "dukw":
		return int(Constants.value_of("naval.speed.dukw"))
	return int(Constants.value_of("naval.speed.slow"))


## OCS 18.1e/OCS 18.4b：与舰船相同，在移动、反应、进击三个阶段都可移动。
static func landing_craft_move_phases() -> Array:
	return ["movement", "reaction", "exploitation"]


## OCS 18.4c：可装载战斗单位、SP 和运输点数，不得超过容量；装载无移动费用，
## 只能在港口格进行，货物装载前不能移动过。
## OCS 18.4e-C：DUKW 作为运输点数时只能装载 SP。
static func can_load_landing_craft(input: Dictionary) -> Dictionary:
	var craft: Dictionary = input.get("craft", {})
	if input.get("inPortHex") != true:
		return Verdict.reject("18.4c", "只能在港口格装载")
	if input.get("cargoMoved") == true:
		return Verdict.reject("18.4c", "货物装载前不能移动过")
	if str(craft.get("kind", "")) == "dukw" \
			and str(craft.get("transportForm", "")) == "transportPoint" \
			and str(input.get("cargoKind", "")) != "sp":
		return Verdict.reject("18.4e-C", "DUKW 作为运输点数时只能装载 SP")
	if input.get("cargoFormAllowed") == false:
		return Verdict.reject("14.9c", "该货类不能由登陆艇运输")
	var cargo_t := float(input.get("cargoT", 0))
	var points := float(craft.get("points", 0))
	if cargo_t > points:
		return Verdict.reject("18.4c", "超过登陆艇剩余容量 %d" % int(points))
	return Verdict.accept("18.4c")


## OCS 18.4e：登陆艇 → 运输点必须 ALT 掷骰并结束移动，剩余 MA ×3（满 MA 8 → 24）；
## 运输点 → 登陆艇不需要 ALT，MA ÷3。
## 原文未规定不能整除时的取整，登记留白 dukw-ma-rounding。
static func dukw_form_switch(input: Dictionary) -> Dictionary:
	var remaining := float(input.get("remainingMa", 0))
	var multiplier := float(Constants.value_of("naval.dukw.formMultiplier"))
	if str(input.get("to", "")) == "transportPoint":
		return {"requiresAlt": true, "endsMovement": true,
			"remainingMa": remaining * multiplier, "mayReuseCargoAltRoll": true}
	var ma := remaining / multiplier
	var result := {"requiresAlt": false, "endsMovement": false, "remainingMa": ma}
	if not is_equal_approx(ma, roundf(ma)):
		result["blank"] = "dukw-ma-rounding"
	return result


## OCS 18.4f：只有在沿海或河口格的 LST 才能转换为港口；同格有另一个港口时不能转换。
static func can_convert_lst_to_port(input: Dictionary) -> Dictionary:
	if str(input.get("kind", "")) != "lst":
		return Verdict.reject("18.4f", "只有 LST 可以转换为港口")
	var terrain := str(input.get("terrain", "other"))
	if terrain != "coastal" and terrain != "riverMouth":
		return Verdict.reject("18.4f", "只有沿海或河口格的 LST 可以转换")
	if input.get("anotherPortInHex") == true:
		return Verdict.reject("18.4f-F", "同格已有另一个港口，不能转换")
	return Verdict.accept("18.4f")


## OCS 18.4f-A–F：LST 港口的固定属性。
static func lst_port_profile() -> Dictionary:
	return {
		"printedCapacitySp": int(Constants.value_of("naval.lstPort.capacitySp")),
		"isSupplySource": true,
		"bombardable": false,
		"destroyOnEnemyEntry": true,
		"movable": false,
		"convertibleBack": false,
		"activeInDeploymentPhase": false,
	}


## OCS 18.3d-B：每命中一次登陆艇损失 1 点；LST 命中转换为减点登陆艇；
## 同格所有登陆艇同时承受一次 DG。点数归零即摧毁（点数化处理的直接结果）。
static func landing_craft_after_hit(craft: Dictionary) -> Dictionary:
	var converted_from_lst := str(craft.get("kind", "")) == "lst"
	var next: Dictionary = craft.duplicate(true)
	var points: int = max(0, int(next.get("points", 0)) - 1)
	next["points"] = points
	if converted_from_lst:
		next["kind"] = "landingCraft"
	return {"craft": next, "destroyed": points <= 0, "convertedFromLst": converted_from_lst,
		"dgAllLandingCraftInHex": true}


## OCS 18.4d：登陆艇像 SP 与运输点数一样按点数处理，可以拆分与合并。
static func can_split_points() -> bool:
	return true


static func can_merge_points() -> bool:
	return true


static func split_points(points: int, take: int) -> Dictionary:
	var total := maxi(0, points)
	var moved := clampi(take, 0, total)
	return {"kept": total - moved, "taken": moved}


static func merge_points(parts: Array) -> int:
	var total := 0
	for part: Variant in parts:
		total += maxi(0, int(part))
	return total


## OCS 18.4d：ALT 或轰炸造成的每次损失以减点登陆艇替换当前的算子；
## LST 例外按 18.3d 转为减点登陆艇。点数归零即摧毁。
static func after_loss(craft: Dictionary, hits := 1) -> Dictionary:
	var settled := {"craft": craft, "destroyed": false, "convertedFromLst": false}
	for _index in range(maxi(1, hits)):
		settled = landing_craft_after_hit(settled.craft)
		if settled.destroyed:
			break
	return settled
