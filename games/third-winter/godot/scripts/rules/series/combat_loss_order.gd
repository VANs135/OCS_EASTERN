extends RefCounted

## OCS v4.3 §9.11c 战斗损失分配（作品/剧本中立）。
## 只回答"这串逐点承受顺序是否合法、每枚单位承受几点"；
## 参战资格、残部生成、Kessel 返还与状态写入留在作品/剧本层。

const Result := preload("res://scripts/core/result.gd")


## remaining 为 { unitId: 存活步数 }，order 为逐点承受序列。
## 返回 Result.success({ allocation: { unitId: steps } })。
static func validate(remaining: Dictionary, leader: String, order: Array, required: int) -> Dictionary:
	if order.size() != required or (required > 0 and str(order[0]) != leader):
		return Result.failure("loss_order_leader", "战斗损失须全部分配，且由行动值单位先承受第一点")
	var assigned := {}
	for id: String in order:
		var received: int = int(assigned.get(id, 0))
		var least := INF
		for key: String in remaining:
			if int(assigned.get(key, 0)) < int(remaining[key]):
				least = minf(least, float(int(assigned.get(key, 0))))
		if int(remaining.get(id, 0)) <= received or received > least:
			return Result.failure("loss_order_round_robin", "每枚参战单位先各承受一点，存活单位再承受下一点")
		assigned[id] = received + 1
	return Result.success({"allocation": assigned})
