extends RefCounted

## TTW 2.4a Fortress Units。
## 轴心可宣布其控制的主要/次要城市为要塞：敌战斗单位距城市任一格 ≤2 时、
## 且池中有要塞单位时，在该城某格放 1 要塞单位＋1 级工事；Odessa/Kiev/Poltava
## 可在另一格再放 1 个要塞单位（不加工事）。宣布后城内轴心地面单位不得自愿
## 移出城市（含后续入城者）。要塞状态持续到该城每格均苏控。

const Result := preload("res://scripts/core/result.gd")
const DnieperReinforcement := preload("res://works/third-winter/rules/dnieper_reinforcement.gd")

const TYPE_DECLARE := "declare-campaign-fortress"
const SECOND_UNIT_CITIES := ["Odessa", "Kiev", "Poltava"]
const HEDGEHOG_LEVEL := 1


## 城市格集：只取 Major/Minor City，按城名归并。
static func cities(data: Dictionary) -> Dictionary:
	var raw: Variant = data.get("view", {}).get("mapGraph", {}).get("cities", {})
	if not raw is Dictionary:
		return {}
	var result := {}
	for hex: String in raw:
		var info: Variant = (raw as Dictionary)[hex]
		if not info is Dictionary:
			continue
		var level := str((info as Dictionary).get("level", ""))
		if level != "Major City" and level != "Minor City":
			continue
		var name := str((info as Dictionary).get("name", ""))
		if name == "":
			continue
		if not result.has(name):
			result[name] = {"name": name, "level": level, "hexes": []}
		var entry: Dictionary = result[name]
		(entry["hexes"] as Array).append(hex)
	return result


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if actor != "axis":
		return Result.failure("fortress_side", "只有轴心可以宣布要塞")
	if str(state.get("cursor", {}).get("phase", "")) == "ended":
		return Result.failure("fortress_ended", "对局已经结束")
	var hex := str(action.get("hex", ""))
	var city_name := str(action.get("city", ""))
	var site_value: Variant = cities(data).get(city_name)
	if not site_value is Dictionary or not (site_value as Dictionary).get("hexes", []).has(hex):
		return Result.failure("fortress_city", "请选择所宣布城市的格")
	var site: Dictionary = site_value
	if _has_fortress(state, city_name):
		return Result.failure("fortress_exists", "该城市已经是要塞")
	if not _axis_controls(state, site.get("hexes", [])):
		return Result.failure("fortress_control", "要塞必须在轴心控制的城市宣布")
	if not _enemy_combat_within(state, data, site.get("hexes", [])):
		return Result.failure("fortress_enemy", "敌战斗单位须距城市任一格不超过两格")
	var kind := str(action.get("fortress", "german"))
	if kind != "german" and kind != "rumanian":
		return Result.failure("fortress_kind", "无法识别的要塞单位类型")
	if kind == "rumanian" and not _within_rumania(hex, data):
		return Result.failure("fortress_rumania", "罗马尼亚要塞只能放在罗马尼亚境内")
	var available := _available(state, data, kind)
	if available.is_empty():
		return Result.failure("fortress_pool", "可用池中没有该类型的要塞单位")
	var second := str(action.get("secondHex", ""))
	if second != "":
		if second == hex or not (site.get("hexes", []) as Array).has(second):
			return Result.failure("fortress_second", "第二个要塞单位须放在同城另一格")
		if not SECOND_UNIT_CITIES.has(city_name):
			return Result.failure("fortress_second", "只有 Odessa/Kiev/Poltava 可放第二个要塞单位")
		if available.size() < 2:
			return Result.failure("fortress_pool", "可用池中不足两个要塞单位")
	if _occupied(state, hex) or (second != "" and _occupied(state, second)):
		return Result.failure("fortress_hex", "该格已有单位")
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var next: Dictionary = state.duplicate(true)
	var units: Dictionary = next.get("opening", {}).get("units", {})
	var first_id := str((available[0] as Dictionary).get("definition", ""))
	units["fortress:%s" % hex] = DnieperReinforcement._counter("axis",
		first_id, definitions.get(first_id, {}), hex)
	if second != "":
		var second_id := str((available[1] as Dictionary).get("definition", ""))
		units["fortress:%s" % second] = DnieperReinforcement._counter("axis",
			second_id, definitions.get(second_id, {}), second)
	next.opening.units = units
	if not _has_hedgehog(state, hex):
		var hedgehogs: Array = (next.opening.get("hedgehogs", []) as Array).duplicate(true)
		hedgehogs.append({"hex": hex, "side": "axis", "level": HEDGEHOG_LEVEL})
		next.opening.hedgehogs = hedgehogs
	var fortresses: Array = (next.opening.get("fortresses", []) as Array).duplicate(true)
	fortresses.append({"city": city_name, "hexes": (site.get("hexes", []) as Array).duplicate(),
		"sinceTurn": int(state.get("turn", 1))})
	next.opening.fortresses = fortresses
	return Result.success(next)


## 城内轴心地面单位不得自愿移出/撤出城市；返回拒绝原因或空串。
static func exit_refusal(state: Dictionary, unit_id: String, from: String, to: String) -> String:
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
	if str(unit.get("side", "")) != "axis":
		return ""
	for raw: Variant in (state.get("opening", {}).get("fortresses", []) as Array):
		if not raw is Dictionary:
			continue
		var hexes: Array = (raw as Dictionary).get("hexes", [])
		if hexes.has(from) and not hexes.has(to):
			return "fortress_city_no_exit"
	return ""


## 撤退选路用：从该格出发时允许停留的城格集合；不在要塞城则返回空数组。
static func city_hexes_at(state: Dictionary, from: String) -> Array:
	for raw: Variant in (state.get("opening", {}).get("fortresses", []) as Array):
		if raw is Dictionary and ((raw as Dictionary).get("hexes", []) as Array).has(from):
			return ((raw as Dictionary).get("hexes", []) as Array).duplicate()
	return []


static func _has_fortress(state: Dictionary, city: String) -> bool:
	for raw: Variant in (state.get("opening", {}).get("fortresses", []) as Array):
		if raw is Dictionary and str((raw as Dictionary).get("city", "")) == city:
			return true
	return false


static func _axis_controls(state: Dictionary, hexes: Array) -> bool:
	if hexes.is_empty():
		return false
	var control: Dictionary = state.get("opening", {}).get("hexControl", {})
	for hex: Variant in hexes:
		if str(control.get(str(hex), "")) != "axis":
			return false
	return true


static func _enemy_combat_within(state: Dictionary, data: Dictionary, hexes: Array) -> bool:
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var reach := {}
	var frontier: Array = []
	for hex: Variant in hexes:
		reach[str(hex)] = true
		frontier.append(str(hex))
	for _step in 2:
		var next: Array = []
		for hex: String in frontier:
			for raw: Variant in neighbors.get(hex, []):
				if not reach.has(str(raw)):
					reach[str(raw)] = true
					next.append(str(raw))
		frontier = next
	for id: String in (state.get("opening", {}).get("units", {}) as Dictionary):
		var unit: Dictionary = state.get("opening", {}).get("units", {})[id]
		if str(unit.get("side", "")) != "soviet" or unit.get("combat") != true:
			continue
		if reach.has(str(unit.get("hex", ""))):
			return true
	return false


static func _available(state: Dictionary, data: Dictionary, kind: String) -> Array:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var placed := {}
	for id: String in (state.get("opening", {}).get("units", {}) as Dictionary):
		var unit: Dictionary = state.get("opening", {}).get("units", {})[id]
		if str(unit.get("hex", "")) != "":
			placed[str(unit.get("definition", ""))] = true
	var result := []
	var keys: Array = definitions.keys()
	keys.sort()
	for definition_id: String in keys:
		var definition: Variant = definitions[definition_id]
		if not definition is Dictionary:
			continue
		var name := str((definition as Dictionary).get("name", ""))
		if not name.contains("Fortress"):
			continue
		var unit_kind := "rumanian" if name.begins_with("Rum") else "german"
		if unit_kind != kind or placed.has(definition_id):
			continue
		result.append({"definition": definition_id})
	return result


static func _occupied(state: Dictionary, hex: String) -> bool:
	for id: String in (state.get("opening", {}).get("units", {}) as Dictionary):
		var unit: Dictionary = state.get("opening", {}).get("units", {})[id]
		if str(unit.get("hex", "")) == hex:
			return true
	return false


static func _has_hedgehog(state: Dictionary, hex: String) -> bool:
	for raw: Variant in (state.get("opening", {}).get("hedgehogs", []) as Array):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex \
				and int((raw as Dictionary).get("level", 0)) > 0:
			return true
	return false


## 01 数据未带罗马尼亚边界；缺省视为不在境内，罗军要塞声明被拒。
static func _within_rumania(hex: String, data: Dictionary) -> bool:
	var scenario: Variant = data.get("view", {}).get("scenario", {})
	if not scenario is Dictionary:
		return false
	var hexes: Variant = (scenario as Dictionary).get("rumaniaHexes", [])
	return hexes is Array and (hexes as Array).has(hex)
