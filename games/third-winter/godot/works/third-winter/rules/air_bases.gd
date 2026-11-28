extends RefCounted

## 08 空军基地、航程与机群档案（src/match/scorpion-air-bases.ts）。
## 基地只有两种：地图格上的机场与盒外空军盒（TTW p.53 允许双方飞机驻盒）。
## 飞机面数值来自数据包 `view.catalog.definitions[definition].air`（由
## `scripts/godot-scorpion-opening-data.mjs` 从 `aircraftProfile` 直接导出），原生侧不再重算。

const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")
const Airbase := preload("res://scripts/rules/series/airbase.gd")
const Result := preload("res://scripts/core/result.gd")

## 巡逻区半径（OCS 14.5）：目标格与拦截机基地格相距不超过 10 格。
const PATROL_RADIUS := 10
## 14.11：转场可用两倍印刷航程。
const BASE_TRANSFER_RANGE_MULTIPLIER := 2


## 规范化基地：`{kind:"hex", hex}` 或 `{kind:"off-map-air"}`；非法返回空字典。
static func normalize_base(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var kind := str(value.get("kind", ""))
	if kind == "hex":
		var hex := HexGrid.hex_id(str(value.get("hex", "")))
		if hex == "":
			return {}
		return {"kind": "hex", "hex": hex}
	if kind == "off-map-air":
		return {"kind": "off-map-air"}
	return {}


## 位置是否落在该基地：地图格比对格号，盒外只比对 kind。
static func at_base(location: Variant, base: Dictionary) -> bool:
	if not location is Dictionary:
		return false
	var kind := str(location.get("kind", ""))
	if kind == "hex":
		return str(base.get("kind", "")) == "hex" \
			and HexGrid.hex_id(str(location.get("hex", ""))) == str(base.get("hex", ""))
	return kind == str(base.get("kind", ""))


## 本方全部可用基地：地图上的本方机场 + 盒外空军盒。
static func friendly_bases(state: Dictionary, side: String) -> Array:
	var bases: Array = []
	for entry: Dictionary in (state.get("airBases", []) as Array):
		if str(entry.get("side", "")) == side:
			var hex := HexGrid.hex_id(str(entry.get("hex", "")))
			if hex != "":
				bases.append({"kind": "hex", "hex": hex})
	bases.append({"kind": "off-map-air"})
	return bases


## 航程判定：只在地图格之间有格距，涉及盒外的飞行一律算作正常航程（TTW p.53 玩家裁定）。
static func in_range(from: Dictionary, to: Dictionary, range_value: int) -> bool:
	if str(from.get("kind", "")) != "hex" or str(to.get("kind", "")) != "hex":
		return true
	return HexGrid.distance(str(from.get("hex", "")), str(to.get("hex", ""))) <= range_value


## 印刷面数值：`normal` 为战斗面，`reduced` 为减员后的移动面。
static func profile(data: Dictionary, definition: String, reduced: bool) -> Dictionary:
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var entry: Variant = definitions.get(definition)
	if not entry is Dictionary:
		return {}
	var air: Variant = entry.get("air")
	if not air is Dictionary:
		return {}
	var face: Variant = air.get("reduced" if reduced else "normal")
	return face if face is Dictionary else {}


static func profile_of(data: Dictionary, piece: Dictionary) -> Dictionary:
	return profile(data, str(piece.get("definition", "")), piece.get("reduced") == true)


## 某基地内处于 Active 的本方飞机。
static func active_at(state: Dictionary, side: String, base: Dictionary) -> Array:
	var result: Array = []
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("side", "")) != side or str(piece.get("kind", "")) != "aircraft":
			continue
		if piece.get("active") != true:
			continue
		if at_base(piece.get("location", {}), base):
			result.append(piece)
	return result


## 飞机当前驻地：只认本方基地；机场易手后飞机失去驻地（与 TS `basedAt` 同口径）。
static func based_at(state: Dictionary, piece: Dictionary) -> Dictionary:
	for base: Dictionary in friendly_bases(state, str(piece.get("side", ""))):
		if at_base(piece.get("location", {}), base):
			return base
	return {}


## 14.2a：降落后若超过机场活跃容量，返回超额选择请求；未超额返回空字典。
static func active_excess(state: Dictionary, side: String, base: Dictionary) -> Dictionary:
	if str(base.get("kind", "")) != "hex":
		return {}
	var hex := str(base.get("hex", ""))
	var level := -1
	for entry: Dictionary in (state.get("airBases", []) as Array):
		if str(entry.get("side", "")) == side and str(entry.get("hex", "")) == hex:
			level = int(entry.get("level", 0))
			break
	if level < 0:
		return {}
	var active := active_at(state, side, base).size()
	var excess := active - Airbase.active_capacity(level)
	if excess <= 0:
		return {}
	return {"side": side, "hex": hex, "excess": excess}


## 14.5 巡逻区：目标格 10 格内的敌方 Active 战斗机。
static func patrol_fighters(state: Dictionary, side: String, target: Dictionary, data: Dictionary) -> Array:
	var result: Array = []
	if str(target.get("kind", "")) != "hex":
		return result
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("kind", "")) != "aircraft" or piece.get("active") != true:
			continue
		if str(piece.get("side", "")) != side:
			continue
		var base := based_at(state, piece)
		if str(base.get("kind", "")) != "hex":
			continue
		if HexGrid.distance(str(base.get("hex", "")), str(target.get("hex", ""))) > PATROL_RADIUS:
			continue
		if profile_of(data, piece).get("fighter") != true:
			continue
		result.append(piece)
	return result


## 14.11 / 返航：友方基地中距任务目标不超过 `印刷航程 × 倍率` 的选项。
static func return_options(state: Dictionary, side: String, id: String, data: Dictionary,
		range_multiplier: float = 1.0) -> Array:
	var mission: Variant = state.get("airMission")
	if not mission is Dictionary:
		return []
	var returning: Array = mission.get("returning", [])
	if not returning.has(id):
		return []
	var piece := piece_of(state, id)
	if piece.is_empty() or str(piece.get("side", "")) != side:
		return []
	var target: Dictionary = normalize_base(mission.get("target", {}))
	var range_value := float(profile_of(data, piece).get("range", 0)) * range_multiplier
	var options: Array = []
	for base: Dictionary in friendly_bases(state, side):
		if in_range(target, base, int(floor(range_value))):
			options.append(base)
	return options


## 苏军 Air Army 分区（TTW 3.2a/3.2c–d 与 Q08）：2 集团军限 1–8 列，5 集团军限 9 列以后。
## 返回 null 表示放行，否则返回拒绝码。
static func soviet_restriction(mission: String, profiles: Array, target: Dictionary) -> Variant:
	if mission == "hip-shoot":
		return "ttw:3.2a"
	var armies := {}
	for profile: Dictionary in profiles:
		var army: Variant = profile.get("airArmy")
		if army != null:
			armies[str(army)] = true
	if armies.size() > 1:
		return "ttw:3.2d"
	if str(target.get("kind", "")) != "hex":
		return null
	var column := HexGrid.column(str(target.get("hex", "")))
	for army: String in armies:
		if army == "2" and column <= 8:
			continue
		if army == "5" and column >= 9:
			continue
		return "ttw:scenario-8:p53"
	return null


static func piece_of(state: Dictionary, id: String) -> Dictionary:
	for piece: Dictionary in (state.get("pieces", []) as Array):
		if str(piece.get("id", "")) == id:
			return piece
	return {}
