extends RefCounted

## OCS v4.3 §12.10; TS src/match/scorpion-stock-recovery.ts.
const Result := preload("res://scripts/core/result.gd")
const InternalStocks := preload("res://scripts/rules/series/internal_stocks.gd")
const Logistics := preload("res://scripts/rules/series/ground_logistics.gd")
const SpPayment := preload("res://works/third-winter/rules/sp_payment.gd")


static func cost(unit: Dictionary) -> float:
	return InternalStocks.recovery_per_level(float(unit.get("printedRe", 0)) - float(unit.get("stepsLost", 0)))


static func recover(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var window: Variant = state.get("supply")
	var id := str(action.get("unitId", ""))
	var unit: Dictionary = state.get("units", {}).get(id, {})
	if state.get("kind") != "playing" or state.get("victory") != null \
			or state.get("turn", {}).get("step", {}).get("kind") != "player-turn" \
			or state.get("cursor", {}).get("phase") != "supply" or state.cursor.get("phasing") != actor \
			or not window is Dictionary or window.get("attrition") != null or not window.get("fed", []).is_empty() \
			or unit.get("side") != actor or unit.get("internalStocks") not in ["low", "exhausted"]:
		return Result.failure("stock_recovery_window", "请在供养单位和断补检定之前恢复本方部队储备")
	var payments: Variant = action.get("payments")
	if not payments is Array or payments.is_empty():
		return Result.failure("stock_recovery_cost", "请分配恢复一档或两档的准确补给费用")
	var paid := 0
	for row: Variant in payments:
		if not row is Dictionary or not Logistics.whole_tokens(row.get("tokens")):
			return Result.failure("stock_recovery_cost", "恢复费用须为正整数 T")
		paid += int(row.tokens)
	var base := cost(unit)
	if paid != base and (unit.internalStocks != "exhausted" or paid != base * 2):
		return Result.failure("stock_recovery_cost", "请分配恢复一档或两档的准确补给费用")
	var ledger := SpPayment.new(state, actor, data)
	var spent: Dictionary = ledger.spend(payments, func(row: Dictionary) -> bool:
		return ledger.can_use(unit, str(row.get("dumpId", ""))))
	if not spent.ok:
		return spent
	var units: Dictionary = state.units.duplicate(true)
	if unit.internalStocks == "exhausted" and paid == base:
		units[id].internalStocks = "low"
	else:
		units[id].erase("internalStocks")
	var settled: Dictionary = ledger.settle(units)
	var next: Dictionary = state.duplicate(true)
	next.units = settled.units
	next.dumps = settled.dumps
	return Result.success(next)


## Preview mandatory recovery without selecting a unit or writing any supply.
static func plan(state: Dictionary, data: Dictionary) -> Dictionary:
	var side := str(state.get("cursor", {}).get("phasing", ""))
	var needy: Array = []
	for id: String in state.get("units", {}):
		if state.units[id].get("side") == side and state.units[id].get("internalStocks") != null:
			needy.append(id)
	if needy.is_empty():
		return {"kind": "settled", "state": state}
	if data.is_empty():
		return {"kind": "required", "unitIds": [], "dataMissing": true}
	var ledger := SpPayment.new(state, side, data)
	var remainder := {}
	var required: Array = []
	for id: String in needy:
		var unit: Dictionary = state.units[id]
		var available: Array = ledger.available([unit], false)
		var total := 0
		for row: Dictionary in available:
			total += int(row.tokens)
			remainder[str(row.dumpId)] = row
		if total >= cost(unit):
			required.append(id)
	if not required.is_empty():
		return {"kind": "required", "unitIds": required}
	if remainder.is_empty():
		return {"kind": "settled", "state": state}
	# The oracle commits reachable insufficient stock, leaving each unit at its existing level.
	var spent: Dictionary = ledger.spend(remainder.values(), func(_row: Dictionary) -> bool: return true)
	if not spent.ok:
		return {"kind": "required", "unitIds": [], "error": spent}
	var settled: Dictionary = ledger.settle(state.units)
	var next: Dictionary = state.duplicate(true)
	next.units = settled.units
	next.dumps = settled.dumps
	return {"kind": "settled", "state": next}


static func settle(state: Dictionary, data: Dictionary) -> Dictionary:
	var preview := plan(state, data)
	if preview.kind == "required":
		return Result.failure("stock_recovery_required", "请先恢复有足够补给可恢复的部队储备")
	return Result.success(preview.state)
