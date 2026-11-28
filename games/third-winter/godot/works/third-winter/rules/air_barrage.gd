extends RefCounted

## 08 空中炮击（src/match/scorpion-air-barrage.ts）的对地单位路径。
## 本切片只做「轰炸地面单位」：`targetKind = units`。机场炮击、破路（trainbusting）与
## 反坦克（tank-buster）损失筛选留待后续切片（08 实库无 tank-buster 面）。
## 炮击本身交给 `Barrage.apply` 结算：这里只算出齐射强度、初始列位与工事等级，
## 再把 `state.barrage` 挂上 `air` 参数（hipShoot / tankBuster / shortRange）。

const Result := preload("res://scripts/core/result.gd")
const Barrage := preload("res://works/third-winter/rules/barrage.gd")
const Hedgehogs := preload("res://works/third-winter/rules/hedgehogs.gd")
const Stacking := preload("res://works/third-winter/rules/stacking.gd")
const AirBases := preload("res://works/third-winter/rules/air_bases.gd")

const TARGET_KINDS := ["units", "air-base", "trainbusting"]


## `prepareScorpionAirBarrage`：目标资格、观察者守卫、齐射点与工事等级。
static func prepare(state: Dictionary, actor: String, defender: String, target: String, target_kind: String,
		hip_shoot: bool, profiles: Array, data: Dictionary) -> Dictionary:
	if not TARGET_KINDS.has(target_kind):
		return Result.failure("air_barrage_target", "空中炮击目标类型无效")
	if target_kind != "units":
		return Result.failure("air_barrage_unsupported", "机场炮击与破路尚未接入本切片")
	if not Barrage.target_units(state, defender, target).size() > 0:
		return Result.failure("air_barrage_target", "选择有敌方地面单位的地图格")
	if hip_shoot and (profiles.size() != 1 or profiles[0].get("hipShoot") != true):
		return Result.failure("air_barrage_hip", "贴地射击须由单架轴心 Ju.87 或 Hs.129 执行")
	var tank_buster := false
	for profile: Dictionary in profiles:
		if profile.get("tankBuster") == true:
			tank_buster = true
	if tank_buster:
		return Result.failure("air_barrage_unsupported", "反坦克损失筛选尚未接入本切片")
	var bombing := 0
	for profile: Dictionary in profiles:
		bombing += int(profile.get("bombing", 0))
	if bombing < 1:
		return Result.failure("air_barrage_strength", "空中炮击至少要有一个轰炸点")
	if hip_shoot and not Barrage.has_spotter(state, actor, target, data):
		return Result.failure("air_barrage_spotter", "贴地射击需要邻格有本方战斗单位观察")
	if not hip_shoot:
		# OCS 5.11 / assertScorpionMovementEnd：收口前先核阶段堆叠。
		var stacked := Stacking.assert_phase_stacking(state, actor)
		if not stacked.ok:
			return stacked
	var hedgehog := Hedgehogs.level(state, target)
	if hedgehog < 0 or hedgehog > 4:
		return Result.failure("air_barrage_hedgehog", "工事等级无效")
	return Result.success({"targetKind": target_kind, "hipShoot": hip_shoot,
		"tankBuster": tank_buster, "hedgehog": hedgehog})


## `executeScorpionAirBarrage`：按存活飞机轰炸值合计强度，写待决炮击或直接返回原状。
static func execute(state: Dictionary, plan: Dictionary, defender: String, target: String, flights: Array,
		data: Dictionary) -> Dictionary:
	var strength := 0
	for flight: Dictionary in flights:
		var profile: Dictionary = flight.get("profile", {})
		if plan.get("tankBuster") == true and profile.get("tankBuster") != true:
			continue
		strength += int(profile.get("bombing", 0))
	if strength < 1:
		return Result.success(state)
	var table: Dictionary = Barrage.table_for(data)
	if table.is_empty():
		return Result.failure("air_barrage_table", "缺少 OCS v4.3 炮击表")
	var column: Dictionary = Barrage.column_for(table, float(strength))
	if not column.ok:
		return column
	var short_range := true
	for flight: Dictionary in flights:
		var origin: Dictionary = flight.get("origin", {})
		if str(origin.get("kind", "")) != "hex" \
				or not Barrage.hex_distance(str(origin.get("hex", "")), target) <= 10:
			short_range = false
			break
	var barrage := {
		"target": target, "defender": defender, "batteries": [], "strength": strength,
		"initialColumn": int(column.value.get("initialColumn", 0)), "cost": 0,
		"hedgehog": int(plan.get("hedgehog", 0)),
		"air": {"hipShoot": plan.get("hipShoot") == true, "tankBuster": plan.get("tankBuster") == true,
			"shortRange": short_range},
	}
	var next: Dictionary = state.duplicate(true)
	next["barrage"] = barrage
	return Result.success(next)
