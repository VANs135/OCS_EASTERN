extends RefCounted

## OCS v4.3 §9.3–§9.4 — 战斗地形与反坦克的纯判定：
## 地形类别取守方所在格（§9.3），倍率按每个单位的类别独立计算（§9.4a），
## 守方只能读无括号值、缺 defense 列即 ×1（§9.4d），
## 攻方装甲/机步的 ×2 在守方同级或更高反坦克效果下降为 ×1.5（§9.4e）。
## 地形效果表、河岸表、单位面与模式解释由作品注入；本模块不持有作品表。

const Constants := preload("res://scripts/rules/series/constants.gd")

const CLASS_INDEX := {"armor": 0, "mech": 1, "other": 2}
const AT_DOWNGRADE_KEY := "combat.antiTank.downgradeFactor"


## 装甲 / 机械化 / 其他（OCS 3.2a）。未知类别按其他处理。
static func class_index(combat_class: String) -> int:
	return int(CLASS_INDEX.get(combat_class, 2))


## §9.4a/§9.4d — 从一条地形倍率列取该单位类别的值；缺列或空值读作 ×1。
static func column_factor(column: Variant, combat_class: String) -> float:
	if not column is Array:
		return 1.0
	var index := class_index(combat_class)
	var values: Array = column
	if index < 0 or index >= values.size() or values[index] == null:
		return 1.0
	return float(values[index])


## §9.4d — 攻方读 attack 列，守方读 defense 列；守方没有 defense 列就是 ×1。
static func entry_factor(entry: Dictionary, attacking: bool, combat_class: String) -> float:
	return column_factor(entry.get("attack" if attacking else "defense", null), combat_class)


## §9.4e — 攻方 ×2 地形效果遇同级或更高 AT 时降为 ×1.5；其他倍率不受影响。
static func anti_tank_factor(factor: float, attacker_at: int, defender_at: int) -> float:
	if factor == 2.0 and attacker_at > 0 and defender_at >= attacker_at:
		return float(Constants.value_of(AT_DOWNGRADE_KEY))
	return factor


## §9.11d — 攻方任何步损减半；守方步损达到印刷一半才减半；炮兵师防御不叠此减半。
static func step_loss_halves(attacking: bool, steps_lost: int, printed_re: float,
		artillery_division: bool) -> bool:
	return not artillery_division and (
		(attacking and steps_lost > 0) or
		(not attacking and steps_lost > 0 and steps_lost >= printed_re / 2.0))


## §9.5 — 断补与未付战斗补给各自 ×½，累计计算。
static func supply_factor(out_of_supply: bool, supplied: bool) -> float:
	return 0.5 if out_of_supply or not supplied else 1.0
