extends RefCounted

## 战役增援到达格的通用判定：固定格、方面军 HQ、轴心集团军/集团军群 HQ、机场。
## 对照 src/ttw/campaign/arrival-sites.ts。地图与 trace 事实由调用方投射成 sites，
## 本模块只做“阵营 + 通道 + 敌占 + 机场容量”的纯判定，便于其他剧本复用。

const INF := 999999

const CHANNELS := ["fixed-hex", "front-hq", "army-or-army-group-hq", "airbase"]


static func supports(order: Dictionary) -> bool:
	var operation: Dictionary = order.get("operation", {})
	if str(operation.get("kind", "")) != "arrival":
		return false
	var channel: Dictionary = operation.get("channel", {})
	var kind := str(channel.get("kind", ""))
	if not CHANNELS.has(kind):
		return false
	# TTW 2.1b/2.5c 的 panel/nation 限定尚未有通用站点类型；先拒绝，避免放宽。
	if kind == "army-or-army-group-hq" and (channel.has("panels") or channel.has("nation")):
		return false
	return true


## 返回 格 → 本单可放入的数量。固定格与 HQ 用 INF；机场用剩余活跃容量。
## sites 元素：{kind, side, hex, level?, inTrace?, detrainable?}
static func candidates(order: Dictionary, side: String, sites: Array, enemy_hexes: Dictionary,
		active_at: Dictionary, available: Dictionary) -> Dictionary:
	var result := {}
	if not supports(order):
		return result
	var operation: Dictionary = order.get("operation", {})
	var channel: Dictionary = operation.get("channel", {})
	var channel_kind := str(channel.get("kind", ""))
	var aircraft := str(order.get("counterKind", "")) == "aircraft"
	if channel_kind == "airbase" and aircraft:
		for raw: Variant in sites:
			if not raw is Dictionary:
				continue
			var site: Dictionary = raw
			var hex := str(site.get("hex", ""))
			if str(site.get("side", "")) != side or str(site.get("kind", "")) != "airbase":
				continue
			if not available.is_empty() and not available.has(hex):
				continue
			if enemy_hexes.has(hex) or site.get("inTrace") != true:
				continue
			var level := int(site.get("level", 0))
			if level < 0 or level > 3:
				continue
			var limit := 4 + level - int(active_at.get(hex, 0))
			if limit > 0:
				result[hex] = limit
		return result
	if aircraft:
		return result
	if channel_kind == "fixed-hex":
		var hex := str(channel.get("hex", ""))
		if hex != "" and (available.is_empty() or available.has(hex)) and not enemy_hexes.has(hex):
			result[hex] = INF
		return result
	for raw: Variant in sites:
		if not raw is Dictionary:
			continue
		var site: Dictionary = raw
		var hex := str(site.get("hex", ""))
		if str(site.get("side", "")) != side or (not available.is_empty() and not available.has(hex)):
			continue
		if enemy_hexes.has(hex):
			continue
		var kind := str(site.get("kind", ""))
		if channel_kind == "front-hq" and side == "soviet" and kind == "front-hq":
			result[hex] = INF
		elif channel_kind == "army-or-army-group-hq" and side == "axis" \
				and (kind == "army-hq" or kind == "army-group-hq") and site.get("detrainable") == true:
			result[hex] = INF
	return result
