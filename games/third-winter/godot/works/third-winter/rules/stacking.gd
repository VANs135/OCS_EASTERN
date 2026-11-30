extends RefCounted

## 第三冬专规堆叠覆盖点。
## TTW SR 未修改 OCS v4.3 §4.8a 的 10 RE 上限与超堆判定，因此本层不写数值，全部委托通规。
## 若将来专规或剧本要覆盖，只在此处加覆盖点，不在调用方写死。

const SeriesStacking := preload("res://scripts/rules/series/stacking.gd")


static func limit() -> int:
	return SeriesStacking.limit()


static func overstacked_hexes(state: Dictionary, side: String) -> Array:
	return SeriesStacking.overstacked_hexes(state, side)


static func assert_phase_stacking(state: Dictionary, side: String) -> Dictionary:
	return SeriesStacking.assert_phase_stacking(state, side)
