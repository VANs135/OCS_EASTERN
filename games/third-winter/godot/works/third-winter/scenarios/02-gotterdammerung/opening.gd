extends RefCounted

## 剧本 02「诸神的黄昏」初设：盘面已由剧本书固定（959 条），
## 初设阶段只保留 OCS 5.7 的预备标记与结束初设；随机警戒/任意机场飞机不代玩家选择。
## 数据缺口由导出器写进 campaign.gaps。

const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


static func create_record(facts: Dictionary, seed: float, data: Dictionary = {}) -> Dictionary:
	var input: Dictionary = facts.duplicate(true)
	input["scenarioId"] = "02-gotterdammerung"
	input["date"] = "1944-01-26"
	input["first"] = str(input.get("first", "soviet"))
	input["turns"] = int(input.get("turns", 27))
	return DnieperCampaign.create_record(input, seed, data.get("campaign", {}))
