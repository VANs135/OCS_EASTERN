extends RefCounted

## 剧本 01「第聂伯河战役」的原生初设记录。
## 初设已由剧本书固定（774 条固定初设 + 可选池），这里不做警戒抽签，
## 也不改任何印刷归属：盘面事实一律取 TS `prepareDnieperBoard` 的导出包。

const CommandLog := preload("res://scripts/core/command_log.gd")
const Result := preload("res://scripts/core/result.gd")

const SEAT := "soviet"


static func create_record(facts: Dictionary) -> Dictionary:
	var opening := {
		"seat": SEAT,
		"rng": {},
		"units": facts.units,
		"pieces": facts.pieces,
		"lossChoices": facts.get("lossChoices", []),
		"drawnAlerts": [],
		"availableAlerts": [],
		"dumps": facts.dumps,
		"airBases": facts.get("airBases", []),
		"hedgehogs": facts.get("hedgehogs", []),
		"fortresses": facts.get("fortresses", []),
		"rvgkMarkers": facts.get("rvgkMarkers", []),
		"railheads": facts.get("railheads", []),
		"hexControl": facts.get("hexControl", {}),
		"weather": facts.get("weather", {"ground": "dry", "flight": "normal"}),
		"first": facts.get("first", SEAT),
	}
	return Result.success(CommandLog.create_record({"kind": "setup", "opening": opening}))
