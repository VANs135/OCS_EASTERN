extends RefCounted


## OCS v4.3 §14.2a — 各级机场的活跃飞机容量。
static func active_capacity(level: int) -> int:
	return 4 + level


## OCS v4.3 §14.8 — 机场每阶段可卸载的货载运力（印刷等级，最低 1 级）。
static func unload_capacity(level: int) -> int:
	return 2 * maxi(1, level)
