extends RefCounted

## 剧本 01「第聂伯河战役」的初设盘面投影：只画印刷初设，不提供操作。
## 战役图用 A–D 合版扫描图与资料库实测格心，与 S08 的印刷网格分开。
## 规则迁移前，这一层只证明初设盘面能在原生地图上完整落位。

const ScorpionView := preload("res://scripts/view/scorpion_view.gd")
const CampaignLayout := preload("res://scripts/view/campaign_layout.gd")


static func project(record: Dictionary, selection: Dictionary, data: Dictionary, viewer: String) -> Dictionary:
	var state: Dictionary = record.state
	var table: Dictionary = data.view.get("hexLayout", {})
	var layout := func(hex: String) -> Dictionary: return CampaignLayout.layout(table, hex)
	var stacks: Array = ScorpionView.map_stacks(state, data, layout)
	var frame := {
		"trackers": [], "inventories": [], "aidCounters": [], "auxiliaryCards": [],
		"mapStacks": stacks, "selectedUnits": [], "targets": [], "route": [],
	}
	var selected: Variant = selection.get("hex")
	if selected is String and not str(selected).is_empty():
		var placement: Dictionary = layout.call(str(selected))
		if not placement.is_empty():
			var marked := placement.duplicate()
			marked["hex"] = str(selected)
			frame.selectedHex = marked
	var scenario: Dictionary = data.view.get("scenario", {})
	return {
		"protocolVersion": 1, "revision": int(record.revision), "actor": viewer,
		"headline": "%s · 初设盘面" % str(scenario.get("title", "第聂伯河战役")),
		"phase": "初设", "phaseId": "opening",
		"roster": [], "stack": [], "stacking": [], "unitId": null, "unitIds": [], "hex": null, "route": [],
		"actions": [], "menu": [], "ended": false,
		"transportStock": [], "breakdownStock": [], "frame": frame,
	}


## 点击命中：战役图只按实测格心，S08 的印刷网格公式不适用。
static func hex_at(data: Dictionary, x: float, y: float) -> String:
	return CampaignLayout.hex_at(data.view.get("hexLayout", {}), x, y)
