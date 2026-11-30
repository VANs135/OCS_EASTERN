extends RefCounted

## 剧本 03 与 01/02 共用战役回合引擎；本剧本不加额外动作，专规只体现在数据与规则常量。
## 无弹幕、方面军姿态、要塞与连续泥泞终局等缺口见导出包 campaign.gaps。

const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


static func submit(record: Dictionary, seat: String, command: Dictionary, data: Dictionary = {}) -> Dictionary:
	return DnieperCampaign.submit(record, seat, command, data)
