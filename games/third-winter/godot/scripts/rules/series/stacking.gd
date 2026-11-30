extends RefCounted

## OCS v4.3 §4.8a — 地面堆叠：每格最多 10 RE 的战斗力单位（印刷 RE 减步损），
## 非战斗算子免费堆叠。上限与超堆判定属于通规；作品/剧本如需覆盖，在自己的覆盖点调用本模块，
## 不在此处写作品名、剧本号或格号。

const Result := preload("res://scripts/core/result.gd")

const SOURCE := "OCS v4.3 §4.8a"
const LIMIT := 10


static func limit() -> int:
	return LIMIT


## OCS v4.3 §4.8a — 返回该方所有超过上限的格，附格号、合计 RE 与上限。
static func overstacked_hexes(state: Dictionary, side: String) -> Array:
	var hexes := {}
	for unit_id: String in state.units:
		var unit: Dictionary = state.units[unit_id]
		if unit.get("combat") != true or unit.side != side:
			continue
		var re: int = int(unit.printedRe) - int(unit.stepsLost)
		if not hexes.has(unit.hex):
			hexes[unit.hex] = {"hex": unit.hex, "re": 0, "limit": LIMIT}
		hexes[unit.hex].re += re
	var illegal: Array = []
	for hex: String in hexes:
		if hexes[hex].re > LIMIT:
			illegal.append(hexes[hex])
	return illegal


## OCS v4.3 §4.8a — 阶段收束前检查该方堆叠，返回首个超堆格的 rejection。
static func assert_phase_stacking(state: Dictionary, side: String) -> Dictionary:
	var illegal: Array = overstacked_hexes(state, side)
	if illegal.is_empty():
		return Result.success(state)
	var first: Dictionary = illegal[0]
	return Result.failure("stacking_limit", "地面堆叠超过 %s 上限（%d/%d RE）" % [first.hex, first.re, first.limit])
