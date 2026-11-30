extends RefCounted

## OCS v4.3 §14.10e–f — 滑翔机。
## 滑翔机是通用点数货币：可像 SP 一样合并与拆分，两点消耗一点装备补员；不能重复使用，
## 使用后进死亡堆，空军基地被夺取时被摧毁。运输机牵引滑翔机时可提高组合运力，
## 滑翔机货物另有空投成功列、免防空检查、不参加空战，且不计入卸载限额。
## 斯摩棱斯克没有滑翔机实现，本模块按原文新写；具体任务、骰序与落盘留在作品层。

## 14.10e-A：两点滑翔机点数消耗一点装备补员。
const POINTS_PER_EQUIPMENT := 2
## 14.10e-C：每个滑翔机点数装载 2T。
const CARGO_T_PER_POINT := 2
## 14.10e-C：满军力运输机默认牵引一个滑翔机点数，使用双倍容量时可牵引两个。
const TOW_LIMIT := 1
const TOW_LIMIT_DOUBLE := 2


## 14.10e-A：装备补员可修建的滑翔机点数。
static func points_for_equipment(equipment: int) -> int:
	return maxi(0, equipment) * POINTS_PER_EQUIPMENT


## 14.10e-A：修建给定点数至少需要的装备补员（向上取整）。
static func equipment_for_points(points: int) -> int:
	return int(ceil(float(maxi(0, points)) / float(POINTS_PER_EQUIPMENT)))


## 14.10e-C：该运输机可牵引的点数上限。
static func tow_limit(double_capacity: bool) -> int:
	return TOW_LIMIT_DOUBLE if double_capacity else TOW_LIMIT


## 14.10e-C：满军力运输机才能牵引，且点数不得超过牵引上限。
static func can_tow(input: Dictionary) -> bool:
	if input.get("fullStrength") != true:
		return false
	return int(input.get("gliderPoints", 0)) <= tow_limit(input.get("doubleCapacity") == true)


static func cargo_t_per_point() -> int:
	return CARGO_T_PER_POINT


## 14.10e-C：装在滑翔机上的货物运力。
static func glider_capacity_t(glider_points: int) -> int:
	return maxi(0, glider_points) * CARGO_T_PER_POINT


## 14.10e-C：未装在滑翔机上的印刷容量；使用双倍容量时翻倍。
static func parachute_capacity_t(printed_capacity: int, double_capacity: bool) -> int:
	var factor := 2 if double_capacity else 1
	return maxi(0, printed_capacity) * factor


## 14.10e-D：滑翔机货物不计入卸载限额。
static func counts_against_unload_limit() -> bool:
	return false


## 14.10e-E：滑翔机货物按滑翔机列结算空投成功表。
static func airdrop_method() -> String:
	return "glider"


## 14.10e-F：不对滑翔机做防空检查，由牵引机接受检查；牵引机受损后组合运力降到 1T，
## 货物损失按 14.4g.G 处理。
static func after_tow_loss(glider_points: int) -> Dictionary:
	return {"capacityT": 1, "cargoLossRule": "14.4g.G", "gliderPoints": maxi(0, glider_points)}


static func requires_aa_check() -> bool:
	return false


## 14.10e-G：滑翔机不参加空战。
static func participates_in_air_combat() -> bool:
	return false


## 14.10e-A：滑翔机不能重复使用。
static func is_reusable() -> bool:
	return false


static func disposition_after_use() -> String:
	return "dead-pile"


## 14.10e-B：空军基地被夺取后滑翔机被摧毁，且只在空运或空投任务中移动。
static func destroyed_on_base_capture() -> bool:
	return true


static func moves_only_on_air_missions() -> bool:
	return true


## 14.10a：只有 SP 与带空降标识的战斗单位可以伞降。
static func can_parachute(input: Dictionary) -> bool:
	if str(input.get("kind", "")) == "sp":
		return true
	return input.get("para") == true


## 14.10a 例外：任何可被空运的战斗单位都可经滑翔机降落。
static func can_glider_land(input: Dictionary) -> bool:
	return input.get("airTransportableCombat") == true


## 14.10e：滑翔机点数可以像 SP 一样拆分。
static func split(points: int, take: int) -> Dictionary:
	var total := maxi(0, points)
	var moved := clampi(take, 0, total)
	return {"kept": total - moved, "taken": moved}


## 14.10e：滑翔机点数可以像 SP 一样合并。
static func merge(parts: Array) -> int:
	var total := 0
	for part: Variant in parts:
		total += maxi(0, int(part))
	return total
