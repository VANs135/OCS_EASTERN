extends RefCounted

## 剧本 04 与 01/02/03 共用战役回合引擎；本剧本不加额外动作，专规只体现在数据与规则常量。
## 无 Front HQ、目标城市胜利、补给/替换减半等缺口见导出包 campaign.gaps。

const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


static func submit(record: Dictionary, seat: String, command: Dictionary, data: Dictionary = {}) -> Dictionary:
	return DnieperCampaign.submit(record, seat, command, data)
