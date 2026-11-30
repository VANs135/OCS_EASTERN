extends RefCounted

## OCS v4.3 §13.3f-B、§5.10e 铁路整格换轨判定（作品/剧本中立）。
## 只回答"这一步换轨是否允许"与"谁是换轨工兵"；图、轨距账本和 MA 计数由调用方给。

## 顺序与 TS `railConversionRefusal` 一致：原始敌 ZOC → 战斗面（DG 例外）→ 换轨数量与 MA → 当回合接力。
static func refusal(mode: Dictionary, current_ma: float, converted: int, raw_enemy_zoc: bool,
		used_newly_converted: bool) -> String:
	if raw_enemy_zoc:
		return "rail-conversion-enemy-zoc"
	var face := str(mode.get("face", ""))
	var marker_value: Variant = mode.get("marker")
	var marker := "" if marker_value == null else str(marker_value)
	if face != "combat" or (marker != "" and marker != "dg"):
		return "rail-conversion-combat-face-required"
	if not is_finite(current_ma) or converted + 1 > min(4.0, current_ma):
		return "rail-conversion-limit"
	if used_newly_converted:
		return "rail-conversion-no-leapfrog"
	return ""


static func is_repair_unit(unit: Dictionary) -> bool:
	var abilities: Array = unit.get("abilities", [])
	return abilities.has("rail_repair")
