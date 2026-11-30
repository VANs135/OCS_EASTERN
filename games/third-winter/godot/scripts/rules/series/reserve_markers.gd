extends RefCounted

## OCS v4.3 §5.4a、§5.7 — 预备模式与预备标记额度。
## 一枚标记覆盖一格内处于预备模式的那部分单位；同格多枚只占一个格额度。
## 剧本 `reserveMarkers` 给几枚＝可同时保持几个格子处于预备；未给按 0，进入即拒。
## 结构对照斯摩棱斯克已验收的 reserve-markers；剧本额度与状态留在作品层。


## 5.4 / 5.4a：前进 MA 的 25%，不取整（MA 5 ⇒ 1.25）。
static func reserve_quarter_ma(ma: float) -> float:
	return ma / 4.0


## 某方此刻「有预备单位」的格子，去重且保留首次出现顺序。
## 视图字段：{hex, side, inReserve}。
static func reserve_hexes_in_use(views: Array, side: String) -> Array:
	var hexes: Array = []
	for view: Dictionary in views:
		if str(view.get("side", "")) != side or view.get("inReserve") != true:
			continue
		var hex := str(view.get("hex", ""))
		if not hexes.has(hex):
			hexes.append(hex)
	return hexes


## 5.4a / 5.7：该格此刻能否转入预备（按格额度闸门）。
## 同格已有预备单位 ⇒ 不额外占；额度为 0 ⇒ 一律拒；已达上限的新格 ⇒ 拒。
static func allow_reserve_entry_at_hex(input: Dictionary) -> Dictionary:
	var side := str(input.get("side", ""))
	var cap := int(input.get("cap", 0))
	var hex := str(input.get("hex", ""))
	var occupied: Array = input.get("occupiedHexes", [])
	if cap <= 0:
		return {"ok": false, "rule": "5.4a", "reason": "noReserveMarkerAvailable:%s" % side}
	if occupied.has(hex):
		return {"ok": true, "rule": "5.4a", "reason": ""}
	if occupied.size() >= cap:
		return {"ok": false, "rule": "5.4a", "reason": "reserveMarkerCapReached:%s" % side}
	return {"ok": true, "rule": "5.4a", "reason": ""}
