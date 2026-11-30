extends RefCounted

## OCS v4.3 §17.0 通规天气：日期表解析、连续冻结/融雪/四月泥泞计数、终局与轮渡移除的
## 通用阶段在 `scripts/rules/series/weather.gd`；作品只提供自己的地面/飞行表与自动干燥日期，
## `works/.../campaign_weather.gd` 不再保留第二套解析。

const SeriesWeather := preload("res://scripts/rules/series/weather.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const CampaignWeather := preload("res://works/third-winter/rules/campaign_weather.gd")

const SERIES_PATH := "res://scripts/rules/series/weather.gd"
const WORK_PATH := "res://works/third-winter/rules/campaign_weather.gd"

const GROUND := [[1, 1, 31, 2, 4, 6], [4, 1, 30, 2, 6, 6], [10, 1, 31, 1, 1, 6]]
const FLIGHT := {
	"dry": [[2, 6, "normal"], [7, 12, "limited"]],
	"mud": [[2, 6, "limited"], [7, 12, "none"]],
	"freeze": [[2, 4, "normal"], [5, 12, "none"]],
}


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	_test_registration(expect)
	_test_imperatives(expect)
	_test_resolution(expect, compare)
	_test_work_delegates(expect, compare)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("weather")
	expect.call(not clause.is_empty(), "规则集登记天气条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §17.0a–d", "天气条款覆盖 17.0a–d")
	expect.call(not SeriesRules.RULES.has("weather"), "仅 Godot 侧落地的天气不冒充两侧能力点")
	expect.call(FileAccess.get_file_as_string(SERIES_PATH).contains("OCS v4.3 §17.0"),
		"通规天气模块注明条款来源")


## 17.0c：追溯补给不受天气增加的移动消耗影响；17.0d：天气不阻止整备。
static func _test_imperatives(expect: Callable) -> void:
	expect.call(SeriesWeather.trace_cost_ignores_weather(), "17.0c 追溯补给无视天气移动消耗")
	expect.call(SeriesWeather.refit_allowed(), "17.0d 天气不阻止飞机整备")


static func _test_resolution(expect: Callable, compare: Callable) -> void:
	var history := SeriesWeather.initial_history()
	expect.call(history == {"freezeRun": 0, "thawRun": 0, "aprilMudRun": 0,
		"ice": false, "iceNextTurn": false}, "天气连续计数从零开始")

	var dry := SeriesWeather.resolve({"month": 1, "day": 15}, history, _rolls([1, 1, 1]),
		GROUND, FLIGHT)
	expect.call(dry.get("ok") == true and dry.weather.ground == "dry"
		and dry.weather.flight == "normal", "地面骰 1、飞行骰 2 得 dry/normal")
	var mud := SeriesWeather.resolve({"month": 1, "day": 15}, history, _rolls([3, 3, 3]),
		GROUND, FLIGHT)
	expect.call(mud.weather.ground == "mud" and mud.weather.flight == "limited",
		"地面骰 3、飞行骰 6 得 mud/limited")
	var freeze := SeriesWeather.resolve({"month": 1, "day": 15}, history, _rolls([5, 2, 2]),
		GROUND, FLIGHT)
	expect.call(freeze.weather.ground == "freeze" and freeze.weather.flight == "normal",
		"地面骰 5、飞行骰 4 得 freeze/normal")
	var thaw_state := {"calls": 0}
	var thaw_roll := func(_check: String) -> int:
		thaw_state.calls += 1
		return 7
	var thaw := SeriesWeather.resolve({"month": 10, "day": 15}, history, thaw_roll, GROUND, FLIGHT)
	expect.call(thaw.get("ok") == true and thaw.weather.ground == "thaw"
		and thaw.weather.flight == "none" and thaw_state.calls == 3,
		"融雪仍掷两枚飞行骰但结果固定 none")

	var missing := SeriesWeather.resolve({"month": 5, "day": 15}, history, _rolls([1]),
		GROUND, FLIGHT)
	expect.call(missing.get("ok") == false and missing.get("reason") == "weather-requires-scenario-value",
		"无日期表且无剧本值时必须给出剧本值")
	var automatic := SeriesWeather.resolve({"month": 5, "day": 15}, history, _rolls([1, 1]),
		GROUND, FLIGHT, {}, "", true)
	expect.call(automatic.get("ok") == true and automatic.weather.ground == "dry",
		"作品声明的自动干燥日期直接取 dry")

	var calls := {"count": 0}
	var prescribed_roll := func(_check: String) -> int:
		calls.count += 1
		return 1
	var prescribed := SeriesWeather.resolve({"month": 5, "day": 15}, history, prescribed_roll,
		GROUND, FLIGHT, {"ground": "mud", "flight": "limited"})
	expect.call(prescribed.get("ok") == true and calls.count == 0
		and prescribed.weather == {"ground": "mud", "flight": "limited"},
		"剧本指定天气时不掷骰")

	var april_previous := SeriesWeather.initial_history()
	april_previous.aprilMudRun = 2
	var april := SeriesWeather.resolve({"month": 4, "day": 10}, april_previous, _rolls([3]),
		GROUND, FLIGHT)
	expect.call(april.get("ok") == true and april.endGame == true
		and april.weather == {"ground": "mud", "flight": null}
		and april.state.aprilMudRun == 3, "四月第三次泥泞触发终局")

	var thaw_previous := SeriesWeather.initial_history()
	thaw_previous.iceNextTurn = true
	thaw_previous.thawRun = 2
	var unresolved := SeriesWeather.resolve({"month": 10, "day": 15}, thaw_previous, _rolls([7]),
		GROUND, FLIGHT)
	expect.call(unresolved.get("ok") == false and unresolved.get("reason") == "thaw-timing-required",
		"第三次融雪必须给出发生时机")
	var during := SeriesWeather.resolve({"month": 10, "day": 15}, thaw_previous, _rolls([7, 1, 1]),
		GROUND, FLIGHT, {}, "during-third-turn")
	expect.call(during.get("ok") == true and during.state.ice == false,
		"融雪发生在第三回合时当回合解除冰面")
	var ferries_previous := SeriesWeather.initial_history()
	ferries_previous.iceNextTurn = true
	var frozen := SeriesWeather.resolve({"month": 1, "day": 15}, ferries_previous, _rolls([5, 2, 2]),
		GROUND, FLIGHT)
	expect.call(frozen.removeFerries == true and frozen.state.ice == true,
		"冰面首次建立时要求移除轮渡")

	var ttw_roll := _rolls([1, 1, 1])
	var work: Dictionary = CampaignWeather.resolve({"month": 10, "day": 15},
		CampaignWeather.initial_history(), ttw_roll)
	compare.call(work, SeriesWeather.resolve({"month": 10, "day": 15},
		CampaignWeather.initial_history(), _rolls([1, 1, 1]), CampaignWeather.GROUND_ROWS,
		CampaignWeather.FLIGHT_ROWS, {}, "", false), "作品天气解析与通规阶段同源")


static func _test_work_delegates(expect: Callable, compare: Callable) -> void:
	var work_source := FileAccess.get_file_as_string(WORK_PATH)
	expect.call(work_source.contains("res://scripts/rules/series/weather.gd"), "作品天气引用通规模块")
	expect.call(work_source.contains("SeriesWeather.resolve"), "作品天气委托通规解析阶段")
	expect.call(not work_source.contains("static func _roll_ground") \
		and not work_source.contains("static func _flight_for"), "作品天气不再保留第二套解析")
	expect.call(CampaignWeather.initial_history() == SeriesWeather.initial_history(),
		"作品与通规共用同一初始连续计数")
	compare.call(CampaignWeather.resolve({"month": 9, "day": 26}, CampaignWeather.initial_history(),
		func(_check: String) -> int: return 1, {"ground": "dry", "flight": "normal"}),
		SeriesWeather.resolve({"month": 9, "day": 26}, SeriesWeather.initial_history(),
			func(_check: String) -> int: return 1, CampaignWeather.GROUND_ROWS,
			CampaignWeather.FLIGHT_ROWS, {"ground": "dry", "flight": "normal"}),
		"剧本指定天气的作品委托结果一致")


static func _rolls(sequence: Array) -> Callable:
	var cursor := {"index": 0}
	return func(_check: String) -> int:
		var value: int = sequence[cursor.index]
		cursor.index += 1
		return value
