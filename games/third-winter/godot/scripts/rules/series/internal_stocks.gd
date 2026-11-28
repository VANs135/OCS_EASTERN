extends RefCounted

## OCS v4.3 §12.10; packages/series/src/internal-stocks.ts. Per level, use current surviving RE.
static func recovery_per_level(current_re: float) -> float:
	return maxf(1.0, current_re) * 2.0
