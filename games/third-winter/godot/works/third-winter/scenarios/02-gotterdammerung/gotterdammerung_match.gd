extends RefCounted

## 剧本 02 与 01 共用战役回合引擎；本剧本只加 p.11 的三条专规：
## 26 Jan 不掷补给/补员表、1/2 方面军进攻且 3/4 退守、第聂伯河桥状态。
## 桥状态与两条 1944-02-01 时限 VP 的几何缺口见导出包 campaign.gaps。

const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


static func submit(record: Dictionary, seat: String, command: Dictionary, data: Dictionary = {}) -> Dictionary:
	return DnieperCampaign.submit(record, seat, command, data)


static func first_turn_skip(data: Dictionary, state: Dictionary, which: String) -> bool:
	return DnieperCampaign.first_turn_skip(data, state, which)
