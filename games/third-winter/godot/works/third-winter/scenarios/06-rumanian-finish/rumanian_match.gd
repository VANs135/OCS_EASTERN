extends RefCounted

## 剧本 06 与 01–05 共用战役回合引擎；本剧本不加额外动作，专规只体现在数据与规则常量。
## 罗马尼亚崩溃胜利、地图外空军基地、轨距转换等缺口见导出包 campaign.gaps。

const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


static func submit(record: Dictionary, seat: String, command: Dictionary, data: Dictionary = {}) -> Dictionary:
	return DnieperCampaign.submit(record, seat, command, data)
