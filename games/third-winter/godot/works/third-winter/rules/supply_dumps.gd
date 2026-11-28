extends RefCounted

## OCS v4.3 §12.2a–b. TS oracle: src/match/scorpion-dumps.ts.
## A phase stamp restricts reloading, while all of the dump remains available for expenditure.
static func same_phase(cursor: Dictionary, stamp: Dictionary) -> bool:
	return cursor.get("turn") == stamp.get("turn") and cursor.get("phasing") == stamp.get("phasing") \
		and cursor.get("phase") == stamp.get("phase")


static func unloaded_tokens(state: Dictionary, id: String, dump: Dictionary) -> int:
	var stamp: Variant = dump.get("unloaded")
	if stamp is Dictionary:
		return mini(int(dump.get("tokens", 0)), int(stamp.get("tokens", 0))) if same_phase(state.cursor, stamp) else 0
	if dump.get("location") != "on-map":
		return 0
	# TS legacy saves can carry deliveries only in the air mission history.
	var delivered := 0
	for report: Dictionary in state.get("airHistory", []):
		if not same_phase(state.cursor, report):
			continue
		var target: Dictionary = report.get("target", {})
		var airlift: Dictionary = report.airlift if report.get("airlift") is Dictionary else {}
		if target.get("kind") == "hex" and id == "%s:hex:%s" % [report.get("side"), target.get("hex")] \
				and airlift.get("source") == null:
			delivered += int(airlift.get("unloading", {}).get("delivered", 0))
	return mini(int(dump.get("tokens", 0)), delivered)


static func credit(state: Dictionary, side: String, hex: String, tokens: int) -> Dictionary:
	var dumps: Dictionary = state.get("dumps", {}).duplicate(true)
	var id := "%s:hex:%s" % [side, hex]
	var prior: Dictionary = dumps.get(id, {})
	var restricted := unloaded_tokens(state, id, prior) + tokens
	var stamp: Dictionary = state.cursor.duplicate()
	dumps[id] = {"side": side, "location": "on-map", "tokens": int(prior.get("tokens", 0)) + tokens,
		"unloaded": {"turn": stamp.turn, "phasing": stamp.phasing, "phase": stamp.phase, "tokens": restricted}}
	return dumps


## OCS v4.3 §12.2b: expenditure consumes newly unloaded stock first.
static func spend(state: Dictionary, id: String, dump: Dictionary, tokens: int) -> Dictionary:
	var next: Dictionary = dump.duplicate(true)
	next.tokens = int(dump.get("tokens", 0)) - tokens
	var restricted := unloaded_tokens(state, id, dump)
	if restricted > 0:
		next.unloaded = {"turn": state.cursor.turn, "phasing": state.cursor.phasing,
			"phase": state.cursor.phase, "tokens": maxi(0, restricted - tokens)}
	return next
