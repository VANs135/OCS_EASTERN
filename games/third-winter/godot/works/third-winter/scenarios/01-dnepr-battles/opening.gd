extends RefCounted

## 剧本 01「第聂伯河战役」的原生初设记录。
## 初设已由剧本书固定（774 条固定初设 + 可选池），这里不做警戒抽签，
## 也不改任何印刷归属：盘面事实一律取 TS `prepareDnieperBoard` 的导出包。

const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")

const SEAT := "soviet"


static func create_record(facts: Dictionary, seed: float = 20261127.0, replacement_pools: Dictionary = {}) -> Dictionary:
	return DnieperCampaign.create_record(facts, seed, replacement_pools)
