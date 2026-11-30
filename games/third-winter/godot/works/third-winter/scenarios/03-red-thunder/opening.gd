extends RefCounted

## 剧本 03「红色雷霆」初设：6 回合、轴心先手、苏联先设置，首回合 Mud + Limited Flight。
## 盘面由剧本书固定；“任一其他方面军”与任意机场飞机不代玩家选择，缺口由导出器写进 campaign.gaps。

const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


static func create_record(facts: Dictionary, seed: float, data: Dictionary = {}) -> Dictionary:
	var input: Dictionary = facts.duplicate(true)
	input["scenarioId"] = "03-red-thunder"
	input["date"] = "1944-04-08"
	input["first"] = str(input.get("first", "axis"))
	input["turns"] = int(input.get("turns", 6))
	return DnieperCampaign.create_record(input, seed, data.get("campaign", {}))
