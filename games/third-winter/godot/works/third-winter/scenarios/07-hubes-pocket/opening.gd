extends RefCounted

## 剧本 07「胡贝口袋」初设：8 回合、苏军先手、轴心先设置，首回合 Freeze + Limited Flight。
## 盘面由剧本书固定；地图外空军基地、方面军边界与终局 VP 计分不代玩家选择，缺口由导出器写进 campaign.gaps。

const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


static func create_record(facts: Dictionary, seed: float, data: Dictionary = {}) -> Dictionary:
	var input: Dictionary = facts.duplicate(true)
	input["scenarioId"] = "07-hubes-pocket"
	input["date"] = "1944-03-22"
	input["first"] = str(input.get("first", "soviet"))
	input["turns"] = int(input.get("turns", 8))
	return DnieperCampaign.create_record(input, seed, data.get("campaign", {}))
