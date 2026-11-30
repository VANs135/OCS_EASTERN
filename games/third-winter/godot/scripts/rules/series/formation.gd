extends RefCounted

## OCS v4.3 §13.7a — 编队补给：同一编队的战斗单位必须取用同一追溯来源（HQ 或直接抽源）。
## 若成员没有全员共用的来源，整队须由玩家选一个来源；事实收集与状态写入留在作品层。


## members：编队名 -> 成员 id 列表（保持作品层顺序）。
## member_anchors：成员 id -> 该成员可用的来源名列表（作品层已归一，例如 direct:x / hq:HQ1）。
## 返回需要玩家选来源的分组；有全员共用来源、或有成员没有来源时不返回。
static func split_formation_groups(members: Dictionary, member_anchors: Dictionary) -> Array:
	var splits: Array = []
	for formation: Variant in members:
		var listed: Array = members[formation]
		var anchors := {}
		var per_member := {}
		for id: Variant in listed:
			var own := {}
			for anchor: Variant in member_anchors.get(id, []):
				own[anchor] = true
				anchors[anchor] = true
			per_member[id] = own
		var common := false
		for anchor: Variant in anchors:
			var shared := true
			for id: Variant in listed:
				if not (per_member[id] as Dictionary).has(anchor):
					shared = false
					break
			if shared:
				common = true
				break
		if not anchors.is_empty() and not common:
			var sorted: Array = anchors.keys()
			sorted.sort()
			splits.append({"formation": str(formation), "members": listed, "anchors": sorted})
	return splits
