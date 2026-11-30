extends RefCounted

## OCS v4.3 §18.2 航母：整备上限、受损航母 2 架上限与水面舰炮击航母的限制。
## TypeScript 对照：packages/series/src/naval/carriers.ts。

const Constants := preload("res://scripts/rules/series/constants.gd")
const Verdict := preload("res://scripts/rules/series/naval_verdict.gd")


## OCS 18.2b：受损航母只能整备 2 架（与其正常容量无关）；否则按印值容量。
static func carrier_refit_limit(input: Dictionary) -> int:
	if str(input.get("damage", "none")) == "damaged":
		return int(Constants.value_of("naval.carrier.damagedRefit"))
	return int(input.get("capacity", 0))


## OCS 18.2a–b：容量同时计入激活与非激活飞机；受损航母整备上限 2。
## 机型限制由 OCS 18.2a 的「某些游戏」决定，以 typeAllowed 注入。
static func can_carrier_refit(input: Dictionary) -> Dictionary:
	var damage := str(input.get("damage", "none"))
	if damage == "sunk":
		return Verdict.reject("18.2b", "已沉没的航母不能整备")
	if input.get("typeAllowed") == false:
		return Verdict.reject("18.2a", "该机型不能使用此航母")
	var limit := carrier_refit_limit(input)
	var onboard := int(input.get("aircraftOnboard", 0))
	if onboard > limit:
		return Verdict.reject("18.2b", "整备上限为 %d 架" % limit)
	return Verdict.accept("18.2b")


## OCS 18.2d：若射程内存在任何非航母的水面舰船，则水面舰船不能炮击航母；岸防火炮不受此限。
## 「射程内」由调用方按实际射程给出布尔事实。
static func surface_ship_may_bombard_carrier(input: Dictionary) -> Dictionary:
	if str(input.get("source", "")) == "coastalArtillery":
		return Verdict.accept("18.2d")
	if input.get("nonCarrierSurfaceShipsInRange") == true:
		return Verdict.reject("18.2d", "射程内有非航母水面舰船，水面舰不能炮击航母")
	return Verdict.accept("18.2d")


## OCS 18.2c：舰载机从航母所在格开始任务，巡逻区也从该格投射。
static func mission_origin(carrier_hex: String) -> String:
	return carrier_hex


static func patrol_origin(carrier_hex: String) -> String:
	return carrier_hex


## OCS 18.2c：同一环节内，航母可以在其飞机执行任务之前或之后移动。
static func may_move_before_or_after_aircraft() -> bool:
	return true


## OCS 18.2c：航母移动时飞机随之移动，且这不视为任务。
static func aircraft_follow_carrier() -> bool:
	return true


static func follow_move_is_mission() -> bool:
	return false


## OCS 18.2c：航母沉没时舰载机随之进入死亡堆。
static func sunk_carrier_aircraft_disposition() -> String:
	return "dead-pile"


## OCS 18.2c：除此以外舰载机功能与普通飞机相同。
static func carrier_aircraft_use_normal_rules() -> bool:
	return true
