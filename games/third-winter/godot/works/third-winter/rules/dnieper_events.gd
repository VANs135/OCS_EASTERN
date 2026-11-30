extends RefCounted

## TTW 1.9 — 随机事件结算：按首骰类别（1–4 普通、5 稀有）与 d66 查表，结算一次性与前置，
## 写事件日志，然后进入先手段（第 1 回合直接进飞机整备）。
## 表体取自 01 数据包的 campaign.events.table。缺少规则入口的效果保留在 pending。

const Result := preload("res://scripts/core/result.gd")
const DnieperVictory := preload("res://works/third-winter/rules/dnieper_victory.gd")
const ReplacementBank := preload("res://works/third-winter/rules/dnieper_replacement_bank.gd")

const TYPE_RESOLVE := "resolve-campaign-event"


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	if str(action.get("type", "")) != TYPE_RESOLVE:
		return Result.failure("campaign_action_unavailable", "这项事件操作尚未迁移")
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "pre-turn" \
			or str(cursor.get("segment", "")) != "random-event":
		return Result.failure("campaign_event_not_due", "当前不是随机事件结算步骤")
	var event: Variant = cursor.get("event")
	if not event is Dictionary:
		return Result.failure("campaign_event_missing", "先掷随机事件")
	var table := str((event as Dictionary).get("table", ""))
	var code := int((event as Dictionary).get("code", 0))
	if not table in ["common", "rare"] or code <= 0:
		return Result.failure("campaign_event_missing", "随机事件记录不完整")
	var entry := _entry(data, table, code)
	var key := str(entry.get("usageKey", "%s:%d" % [table, code]))
	var next: Dictionary = state.duplicate(true)
	var used: Dictionary = next.get("eventUsed", {})
	var log: Dictionary = {"turn": int(next.get("turn", 1)), "table": table, "code": code,
		"id": "", "outcome": "settled", "applied": [], "pending": []}
	if entry.is_empty():
		log.outcome = "event-table-unavailable"
	else:
		log.id = str(entry.get("id", ""))
		var max_uses := int(entry.get("maxUses", 1 if entry.get("once") == true else 0))
		var uses: Dictionary = next.get("eventUses", {})
		var count := int(uses.get(key, 1 if used.has(key) else 0))
		if max_uses > 0 and count >= max_uses:
			log.outcome = "already-used"
		else:
			var pre := _preconditions_ok(next, entry)
			if not pre.ok:
				log.outcome = str(pre.reason)
				if pre.has("detail"):
					log["detail"] = pre.detail
			else:
				var effects := _apply_effects(next, entry)
				log.applied = effects.applied
				log.pending = effects.pending
				if not log.pending.is_empty():
					log.outcome = "pending" if log.applied.is_empty() else "partially-settled"
					_record_pending(next, log)
				if max_uses > 0:
					used[key] = int(next.get("turn", 1))
					uses[key] = count + 1
					next["eventUses"] = uses
	next["eventUsed"] = used
	var history: Array = next.get("eventLog", [])
	history.append(log)
	next["eventLog"] = history
	var sudden := DnieperVictory.sudden_death(DnieperVictory.score(next))
	if sudden != "":
		next = DnieperVictory.finish(next, sudden, "sudden-death")
		return Result.success(next)
	next["cursor"] = _next_after_event(next)
	return Result.success(next)


static func _entry(data: Dictionary, table: String, code: int) -> Dictionary:
	var campaign_tables: Dictionary = data.get("campaign", {}).get("events", {}).get("table", {})
	for row: Dictionary in campaign_tables.get(table, []):
		if code in row.get("codes", []):
			var entry := row.duplicate()
			entry["usageKey"] = row.id
			return entry
	var tables: Variant = data.get("view", {}).get("events")
	if not tables is Dictionary:
		return {}
	var rows: Variant = (tables as Dictionary).get(table)
	if not rows is Dictionary:
		return {}
	var raw: Variant = (rows as Dictionary).get(str(code))
	if raw == null:
		raw = (rows as Dictionary).get(code)
	return raw if raw is Dictionary else {}


static func _record_pending(state: Dictionary, event: Dictionary) -> void:
	var campaign: Dictionary = state.get("campaign", {})
	var events: Dictionary = campaign.get("events", {})
	var pending: Array = events.get("pending", [])
	for effect: Dictionary in event.pending:
		pending.append({"turn": event.turn, "id": event.id, "effect": effect.duplicate(true)})
	events["pending"] = pending
	campaign["events"] = events
	state["campaign"] = campaign


## 只认数据包能支撑的前置：回合区间、天气；其余前置原样标记为不支持。
static func _preconditions_ok(state: Dictionary, entry: Dictionary) -> Dictionary:
	var turn := int(state.get("turn", 1))
	if entry.has("fromTurn") and turn < int(entry.fromTurn):
		return {"ok": false, "reason": "precondition-turn"}
	if entry.has("toTurn") and turn > int(entry.toTurn):
		return {"ok": false, "reason": "precondition-turn"}
	var weather: Dictionary = state.get("weather", {}) if state.get("weather") is Dictionary else {}
	if entry.get("ground") is Array:
		if not (entry.ground as Array).has(str(weather.get("ground", ""))):
			return {"ok": false, "reason": "precondition-weather"}
	if entry.get("flight") is Array:
		if not (entry.flight as Array).has(str(weather.get("flight", ""))):
			return {"ok": false, "reason": "precondition-weather"}
	var extra: Variant = entry.get("preconditions")
	if extra is Array:
		var date := str(state.get("when", {}).get("date", ""))
		if extra.has("year:1944") and not date.begins_with("1944"):
			return {"ok": false, "reason": "precondition-year"}
		if extra.has("rumania:not-surrendered") and bool(state.get("rumaniaSurrendered", false)):
			return {"ok": false, "reason": "precondition-surrendered"}
	if extra is Dictionary:
		for name: String in extra:
			if not name in ["fromTurn", "toTurn", "ground", "flight"]:
				return {"ok": false, "reason": "precondition-unsupported", "detail": name}
	return {"ok": true}


static func _apply_effects(state: Dictionary, entry: Dictionary) -> Dictionary:
	var applied := []
	var pending := []
	var effects: Variant = entry.get("effects")
	if not effects is Array:
		return {"applied": applied, "pending": pending}
	for raw: Variant in effects:
		if not raw is Dictionary:
			pending.append({"kind": "unknown", "raw": raw})
			continue
		var effect: Dictionary = raw
		var kind := str(effect.get("kind", ""))
		if kind == "noEvent" or kind == "note":
			applied.append(effect.duplicate(true))
		elif kind == "autoInitiative":
			var side := str(effect.get("side", ""))
			if side == "lastFirst" or side == "currentFirst":
				side = str(state.get("cursor", {}).get("first",
					state.get("opening", {}).get("first", "soviet")))
			if not side in ["axis", "soviet"]:
				pending.append(effect)
				continue
			if str(effect.get("when", "this")) == "next":
				state["initiativeAutoNext"] = side
			else:
				state["initiativeAuto"] = side
			applied.append(effect.duplicate(true))
		elif kind == "kgReaction":
			if effect.get("lock") == true:
				state["kgReactionModifier"] = -99
			else:
				state["kgReactionModifier"] = int(state.get("kgReactionModifier", 0)) \
					+ int(effect.get("delta", 1))
			applied.append(effect.duplicate(true))
		elif kind == "vp":
			var delta := int(effect.get("delta", 0))
			DnieperVictory.credit(state, str(effect.get("source", "event")), delta, str(entry.get("id", "")))
			applied.append(effect.duplicate(true))
		elif kind == "replacement":
			var side := str(effect.get("side", ""))
			if side not in ["axis", "soviet"]:
				pending.append(effect)
				continue
			if effect.get("requiresAxisRomania") == true and bool(state.get("rumaniaSurrendered", false)):
				continue
			ReplacementBank.credit(state, side, effect)
			applied.append(effect.duplicate(true))
		elif kind == "supply":
			var side := str(effect.get("side", ""))
			var hex := str(effect.get("hex", ""))
			var tokens := int(effect.get("tokens", 0))
			if not side in ["axis", "soviet"] or hex == "" or tokens <= 0:
				pending.append(effect)
				continue
			var dumps: Dictionary = state.get("supplyDumps", {})
			var by_hex: Dictionary = dumps.get(side, {})
			by_hex[hex] = int(by_hex.get(hex, 0)) + tokens
			dumps[side] = by_hex
			state["supplyDumps"] = dumps
			applied.append(effect.duplicate(true))
		elif kind == "eventFlag":
			var flag := str(effect.get("flag", ""))
			if flag == "":
				pending.append(effect)
				continue
			var flags: Dictionary = state.get("eventFlags", {})
			flags[flag] = int(state.get("turn", 1))
			state["eventFlags"] = flags
			applied.append(effect.duplicate(true))
		else:
			pending.append(effect)
	return {"applied": applied, "pending": pending}


static func _next_after_event(state: Dictionary) -> Dictionary:
	var first := str(state.get("cursor", {}).get("first",
		state.get("opening", {}).get("first", "soviet")))
	if int(state.get("turn", 1)) <= 1:
		return {"first": first, "phasing": first, "phase": "aircraft-refit"}
	return {"first": first, "phasing": first, "phase": "pre-turn", "segment": "initiative"}
