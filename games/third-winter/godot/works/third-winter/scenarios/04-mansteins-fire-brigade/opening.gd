extends RefCounted

## 剧本 04「曼施坦因的救火队」初设：9 回合、苏军先手、轴心先设置，首回合 Freeze + Normal Flight。
## 盘面由剧本书固定；任意机场飞机与目标城市胜利不代玩家选择，缺口由导出器写进 campaign.gaps。

const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


static func create_record(facts: Dictionary, seed: float, data: Dictionary = {}) -> Dictionary:
	var input: Dictionary = facts.duplicate(true)
	input["scenarioId"] = "04-mansteins-fire-brigade"
	input["date"] = "1943-12-26"
	input["first"] = str(input.get("first", "soviet"))
	input["turns"] = int(input.get("turns", 9))
	return DnieperCampaign.create_record(input, seed, data.get("campaign", {}))
