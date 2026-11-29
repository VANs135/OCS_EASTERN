extends RefCounted

## 战役增援日程的通用只读层：按回合/方取当窗订单，读订单分类与绑定。
## 对照 src/ttw/campaign/reinforcement.ts 与 src/import/campaign-reinforcements.ts。
## 本模块不判到达格，也不改盘面；剧本胶水另建上下文。

## 当窗订单；没有该回合或该方时返回空表。
static func due(schedule: Dictionary, turn: int, side: String) -> Array:
	var window: Variant = schedule.get(str(turn), {})
	if not window is Dictionary:
		return []
	var list: Variant = (window as Dictionary).get(side, [])
	return list if list is Array else []


static func find_order(orders: Array, order_id: String) -> Dictionary:
	for order: Variant in orders:
		if order is Dictionary and str((order as Dictionary).get("id", "")) == order_id:
			return order
	return {}


## 已结算订单是数组；查询用字典，重复命令才能保持幂等。
static func settled_set(window: Dictionary) -> Dictionary:
	var result := {}
	for id: Variant in window.get("settledOrders", []):
		result[str(id)] = true
	return result


static func is_settled(window: Dictionary, order_id: String) -> bool:
	return settled_set(window).has(order_id)


## 订单的静态分类：data-pending / counter-unavailable / unsupported / ready。
## 到达格是否为空由调用方在 ready 之后再判，保持本层不依赖地图。
static func base_status(order: Dictionary, window: Dictionary, bindings: Dictionary, counters: Dictionary) -> Dictionary:
	var id := str(order.get("id", ""))
	if is_settled(window, id):
		return {"status": "settled", "counterIds": []}
	if str(order.get("status", "")) != "classified":
		return {"status": "data-pending", "issue": str(order.get("issue", "unclassified")), "counterIds": []}
	var bound: Variant = bindings.get(id, [])
	var counter_ids: Array = bound if bound is Array else []
	if counter_ids.is_empty():
		return {"status": "counter-unavailable", "counterIds": []}
	for counter_id: Variant in counter_ids:
		if counters.has(str(counter_id)):
			return {"status": "counter-unavailable", "counterIds": counter_ids}
	var operation: Dictionary = order.get("operation", {})
	if str(operation.get("kind", "")) != "arrival":
		return {"status": "unsupported", "counterIds": counter_ids,
			"operation": str(operation.get("kind", ""))}
	return {"status": "ready", "counterIds": counter_ids}


## 当窗进度：按日程顺序给出每条订单的状态，供侧栏和关闭前检查共用。
static func progress(orders: Array, window: Dictionary, bindings: Dictionary, counters: Dictionary) -> Array:
	var result := []
	for order: Variant in orders:
		if not order is Dictionary:
			continue
		var entry: Dictionary = order
		var status := base_status(entry, window, bindings, counters)
		status["id"] = str(entry.get("id", ""))
		status["ref"] = entry.get("ref")
		status["turn"] = int(entry.get("turn", 0))
		status["side"] = str(entry.get("side", ""))
		result.append(status)
	return result


static func outstanding(progress_list: Array) -> Array:
	var result := []
	for entry: Variant in progress_list:
		if entry is Dictionary and str((entry as Dictionary).get("status", "")) != "settled":
			result.append(entry)
	return result
