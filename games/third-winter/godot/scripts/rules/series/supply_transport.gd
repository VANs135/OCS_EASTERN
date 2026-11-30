extends RefCounted

## OCS v4.3 §12.2 — 接力运输：补给在同一阶段内卸载后，不能再装载到另一种运输方式（§12.2a）；
## 卸载后立即支用不构成违反（§12.2b）。阶段戳比较、可再装量与运力判定是纯判定；
## 库存写入、空运历史兼容与运输窗口留在作品层。

## §12.2a — 只有同一回合、同一阵营、同一阶段内的卸载才继续受限。
static func same_phase(cursor: Dictionary, stamp: Dictionary) -> bool:
	return cursor.get("turn") == stamp.get("turn") and cursor.get("phasing") == stamp.get("phasing") \
		and cursor.get("phase") == stamp.get("phase")


## §12.2a — 本阶段卸载且尚未支用的数量；离开该阶段即解除。
static func restricted_tokens(dump_tokens: int, stamp: Variant, cursor: Dictionary) -> int:
	if stamp is Dictionary and same_phase(cursor, stamp):
		return mini(dump_tokens, int(stamp.get("tokens", 0)))
	return 0


## §12.2a — 剔除受限量后还能装载的库存。
static func loadable_tokens(dump_tokens: int, restricted: int) -> int:
	return maxi(0, dump_tokens - restricted)


static func stock_refusal(tokens: int, dump_tokens: int, restricted: int) -> bool:
	return tokens > loadable_tokens(dump_tokens, restricted)


static func capacity_refusal(tokens: int, carried: int, capacity: int) -> bool:
	return carried + tokens > capacity


## §12.2b — 支用优先消耗本阶段卸载量，不会把旧存变成受限。
static func spend_restricted(restricted: int, tokens: int) -> int:
	return maxi(0, restricted - tokens)
