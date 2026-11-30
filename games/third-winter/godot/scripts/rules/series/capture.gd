extends RefCounted

## OCS v4.3 §12.11 — 进格夺取敌方补给堆：按骰面查夺取百分比，四舍五入到整 T，
## 未被夺取的补给销毁。夺取表与结算属于通规；
## 进格资格、控制记录、运输队/飞机位移窗口与历史写入留在作品层。

## 骰面 1–6 对应百分比（packages/series/src/tables/capture.ts 的 dump 行）。
const DUMP_CAPTURE_PERCENT := [0, 25, 25, 50, 50, 75]


## 按骰面取可夺取 T 数；沿用 TS 的 Math.round（正数半值进位）。
static func dump_taken(tokens: int, die: int) -> int:
	if die < 1 or die > DUMP_CAPTURE_PERCENT.size():
		return 0
	return int(roundf(float(tokens) * float(DUMP_CAPTURE_PERCENT[die - 1]) / 100.0))


## 夺取结果：taken 归夺取方，destroyed 从盘面移除。
static func dump_settlement(tokens: int, die: int) -> Dictionary:
	var taken := dump_taken(tokens, die)
	return {"taken": taken, "destroyed": tokens - taken}
