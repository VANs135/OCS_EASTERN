extends RefCounted

## TTW 1.4b / 1.8 战役天气：地面天气表、飞行天气表与冰情/融雪连续计数。
## 对照 src/ttw/campaign/weather.ts；掷骰回调由调用方记录，本模块不持有 RNG。

const GROUND_ROWS := [
	[10, 5, 15, 3, 6, 6],
	[10, 19, 29, 2, 6, 6],
	[11, 1, 12, 4, 4, 6],
	[11, 15, 29, 2, 2, 6],
	[12, 1, 31, 1, 1, 6],
	[1, 1, 31, 0, 0, 5],
	[2, 1, 29, 0, 0, 5],
	[3, 1, 31, 0, 4, 6],
	[4, 1, 30, 2, 6, 6],
]

const FLIGHT_ROWS := {
	"dry": [[2, 9, "normal"], [10, 11, "limited"], [12, 12, "none"]],
	"mud": [[2, 7, "normal"], [8, 9, "limited"], [10, 12, "none"]],
	"freeze": [[2, 4, "normal"], [5, 8, "limited"], [9, 12, "none"]],
}


const SeriesWeather := preload("res://scripts/rules/series/weather.gd")


static func initial_history() -> Dictionary:
	return SeriesWeather.initial_history()


## roll 接受 "ground-weather" / "flight-weather" 并返回 1..6。
## 通用解析在通规；本作品只提供 TTW 双表与 9 月/10 月 1 日自动干燥。
static func resolve(date: Dictionary, previous: Dictionary, roll: Callable,
		prescribed := {}, thaw_timing := "") -> Dictionary:
	var month := int(date.get("month", 0))
	var day := int(date.get("day", 0))
	return SeriesWeather.resolve(date, previous, roll, GROUND_ROWS, FLIGHT_ROWS, prescribed,
		thaw_timing, month == 9 or (month == 10 and day == 1))
