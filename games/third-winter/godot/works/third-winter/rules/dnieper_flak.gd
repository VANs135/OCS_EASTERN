extends RefCounted

## TTW 1.6a German Flak and Soviet AA Units.
## 战斗面高射炮单位给目标格的 Flak DRM：营/团 +1，AA 师 +2；每格只取一个最高值。
## 印值取自定义 combatStats.aaMod（移动面为 null），因此只有战斗面提供 DRM。

const DRM_KEY := "aaMod"


static func combat_mode(unit: Dictionary) -> bool:
	if unit.get("reserve", false) == true:
		return false
	return str(unit.get("mode", "combat")) == "combat" and unit.get("moveMode", false) != true


## 解析 "+1"/"+2"；无效或非正数视为 0。
static func drm_of(unit: Dictionary, definitions: Dictionary) -> int:
	if not combat_mode(unit):
		return 0
	var definition: Variant = definitions.get(str(unit.get("definition", "")))
	if not definition is Dictionary:
		return 0
	var stats: Variant = (definition as Dictionary).get("combatStats")
	if not stats is Dictionary:
		return 0
	var raw: Variant = (stats as Dictionary).get(DRM_KEY)
	if raw == null:
		return 0
	var value := int(str(raw).trim_prefix("+"))
	return value if value > 0 else 0


## 目标格（或任一格）该方最高的 Flak DRM；无合格高射炮单位时为 0。
static func value_at(state: Dictionary, data: Dictionary, hex: String, side: String) -> int:
	if hex == "":
		return 0
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var best := 0
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side or str(unit.get("hex", "")) != hex:
			continue
		if unit.get("combat") != true:
			continue
		best = maxi(best, drm_of(unit, definitions))
	return best
