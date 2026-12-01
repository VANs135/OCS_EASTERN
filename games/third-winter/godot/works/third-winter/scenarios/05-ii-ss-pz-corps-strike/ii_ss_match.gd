extends RefCounted

## 剧本 05 与 01/02/03/04 共用战役回合引擎；本剧本不加额外动作，专规只体现在数据与规则常量。
## 西缘 4 RE 胜利、补员表减半、无 Luftflotte 4 等缺口见导出包 campaign.gaps。

const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


static func submit(record: Dictionary, seat: String, command: Dictionary, data: Dictionary = {}) -> Dictionary:
	return DnieperCampaign.submit(record, seat, command, data)
