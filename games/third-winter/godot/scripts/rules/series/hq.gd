extends RefCounted

## OCS v4.3 §13.1 — 司令部的通用资格（作品/剧本中立）。
## 只回答「谁是司令部、当前模式能否投送补给、投送距离取哪一面」；
## 部队番号、国籍、Kessel、具体 HQ 表与状态写入留在作品层。

## 13.1 — 指挥部是特殊战斗单位；作品用 `headquarters` 字典或布尔字段标记。
static func is_headquarters(unit: Dictionary) -> bool:
	var flag: Variant = unit.get("headquarters")
	return flag is Dictionary or (flag is bool and flag == true)


## 13.1a / 12.3b-C — 战略模式的指挥部不能投送补给。
static func can_throw(unit: Dictionary) -> bool:
	if not is_headquarters(unit):
		return false
	return str(unit.get("mode", "combat")) != "strat"


## 13.1b — 投送距离是印刷值，随当前面取 moveStats 或 combatStats 的 dropRange；
## 数据层缓存的 `headquarters.throwRange` 只作缺省。两者都没有时返回 null。
static func delivery_range(unit: Dictionary, definitions: Dictionary) -> Variant:
	var mode := str(unit.get("mode", "combat"))
	var definition: Variant = definitions.get(str(unit.get("definition", "")), {})
	if definition is Dictionary:
		var stats_value: Variant = (definition as Dictionary).get("moveStats" if mode == "move" else "combatStats", {})
		if stats_value is Dictionary:
			var printed: Variant = (stats_value as Dictionary).get("dropRange")
			if printed is float or printed is int:
				return float(printed)
	var flag: Variant = unit.get("headquarters")
	if flag is Dictionary:
		var cached: Variant = (flag as Dictionary).get("throwRange")
		if cached is float or cached is int:
			return float(cached)
	return null
