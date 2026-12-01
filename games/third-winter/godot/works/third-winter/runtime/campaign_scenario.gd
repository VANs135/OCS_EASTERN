extends RefCounted

## 01–07 通用战役剧本入口：只从数据包解析初设事实，不写剧本专属字面量。
## 剧本差异留在 registry.json / scenario.json.rules / 数据包，不在这里分叉。

const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


static func create_record(facts: Dictionary, seed: float, data: Dictionary = {}) -> Dictionary:
	var input: Dictionary = facts.duplicate(true)
	var view: Dictionary = data.get("view", {})
	var scenario: Dictionary = view.get("scenario", {})
	var first_turn: Dictionary = view.get("firstTurn", {})
	input["scenarioId"] = str(input.get("scenarioId",
		data.get("scenarioId", scenario.get("id", "01-dnepr-battles"))))
	input["date"] = str(input.get("date", first_turn.get("date", DnieperCampaign.DATE)))
	input["first"] = str(input.get("first", scenario.get("first", DnieperCampaign.SEAT)))
	input["turns"] = int(input.get("turns", scenario.get("turns", 63)))
	return DnieperCampaign.create_record(input, seed, data.get("campaign", {}))


static func submit(record: Dictionary, seat: String, command: Dictionary, data: Dictionary = {}) -> Dictionary:
	return DnieperCampaign.submit(record, seat, command, data)
