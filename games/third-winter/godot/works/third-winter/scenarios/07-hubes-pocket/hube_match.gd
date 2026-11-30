extends RefCounted

## 剧本 07 与 01–06 共用战役回合引擎；本剧本不加额外动作，专规只体现在数据与规则常量。
## 移动边界、方面军边界、Pz Army HQ 转移与终局 VP 计分等缺口见导出包 campaign.gaps。

const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


static func submit(record: Dictionary, seat: String, command: Dictionary, data: Dictionary = {}) -> Dictionary:
	return DnieperCampaign.submit(record, seat, command, data)
