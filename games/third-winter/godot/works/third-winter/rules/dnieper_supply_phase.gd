extends RefCounted

## 剧本 01 常规增援补给段：TTW 1.7c 的 2d6 补给表、双方落点配额与精确净总量记账。
## 对照 src/match/campaign-supply-award.ts / campaign-supply-placement.ts /
## dnieper-reinforcement.ts 的 supplyTable 与 supplyPlacementPlan。
## 本模块只接补给段；补员/特殊补员与重建仍由后续模块处理。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Tables := preload("res://works/third-winter/rules/campaign_supply_tables.gd")
const Supply := preload("res://works/third-winter/rules/dnieper_supply.gd")
const Reinforcement := preload("res://works/third-winter/rules/dnieper_reinforcement.gd")

const TOKENS_PER_SP := 4


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var kind := str(action.get("type", ""))
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement":
		return Result.failure("campaign_supply_not_due", "当前不是增援阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_supply_wrong_side", "只有当前行动方可以结算补给")
	var reinforcement: Dictionary = state.get("reinforcement", {})
	if str(reinforcement.get("stage", "")) != "ordinary":
		return Result.failure("campaign_supply_not_due", "当前不是常规增援")
	var window: Dictionary = reinforcement.get("window", {})
	if str(window.get("segment", "")) != "supply":
		return Result.failure("campaign_supply_wrong_segment", "当前不是补给段")
	if kind == "roll-campaign-supply":
		return _roll(state, actor, data)
	if kind == "place-campaign-supply":
		return _place(state, actor, action, data)
	return Result.failure("campaign_action_unavailable", "这项补给操作尚未迁移")


static func _roll(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var window: Dictionary = state.get("reinforcement", {}).get("window", {})
	if window.get("supplyAward") != null:
		return Result.failure("campaign_supply_already_rolled", "本回合补给表已经掷过")
	var date := str(state.get("when", {}).get("date", ""))
	var year := int(date.substr(0, 4)) if date.length() >= 4 else 0
	var draw := Rng.roll_dice(state.get("rng", {}), 2)
	if not draw.ok:
		return draw
	var faces: Dictionary = draw.value.value
	var pools := Tables.supply(actor, int(faces.total), year, lost_axis_cities(state, data))
	if pools.is_empty():
		return Result.failure("campaign_supply_table_missing", "当前年份/骰点没有对应补给表行")
	var next: Dictionary = state.duplicate(true)
	var before := int(state.get("rng", {}).get("drawCount", 0))
	next.rng = draw.value.rng
	var rolls: Array = (window.get("rolls", []) as Array).duplicate(true)
	rolls.append({"check": "supply", "side": actor, "turn": int(state.get("turn", 1)),
		"phase": "reinforcement", "segment": "supply", "step": "roll-supply",
		"dice": faces, "before": before, "after": int(next.rng.drawCount)})
	next.reinforcement.window.rolls = rolls
	var gross := 0
	for pool: Dictionary in pools:
		gross += int(pool.tokens)
	var debt := int(state.get("withdrawalSupplyDebt", {}).get(actor, 0))
	var award := {"dice": faces, "pools": pools, "grossTokens": gross}
	if debt > gross:
		award["status"] = "deduction-pending"
		award["requiredTokens"] = debt
	else:
		award["status"] = "awaiting-placement"
		award["withheldTokens"] = debt
		award["tokensToPlace"] = gross - debt
		var debts: Dictionary = next.get("withdrawalSupplyDebt", {"axis": 0, "soviet": 0})
		debts[actor] = 0
		next["withdrawalSupplyDebt"] = debts
	next.reinforcement.window.supplyAward = award
	return Result.success(next)


static func _place(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var window: Dictionary = state.get("reinforcement", {}).get("window", {})
	var award: Variant = window.get("supplyAward")
	if not award is Dictionary or str((award as Dictionary).get("status", "")) != "awaiting-placement":
		return Result.failure("campaign_supply_placement_unavailable", "补给尚未掷骰或已在等待裁定")
	var net := int((award as Dictionary).get("tokensToPlace", 0))
	var action_placements: Variant = action.get("placements")
	if not action_placements is Array or (action_placements as Array).is_empty():
		return Result.failure("campaign_supply_bad_placement", "必须给出补给落点清单")
	var plan := plan(state, data, actor)
	if plan.is_empty():
		return Result.failure("campaign_supply_plan_missing", "当前盘面没有可用补给落点")
	var spending := {}
	for raw: Variant in action_placements:
		if not raw is Dictionary:
			return Result.failure("campaign_supply_bad_placement", "补给落点格式不正确")
		var entry: Dictionary = raw
		var pool := str(entry.get("pool", ""))
		var hex := str(entry.get("hex", ""))
		var tokens := int(entry.get("tokens", 0))
		var pool_match := _plan_entry(plan, pool)
		if pool_match.is_empty():
			return Result.failure("campaign_supply_bad_placement", "补给池不属于本回合配额：%s" % pool)
		var quota := _quota(pool_match, hex)
		if quota.is_empty() or tokens <= 0:
			return Result.failure("campaign_supply_bad_placement", "非法补给落点：%s" % hex)
		if not spending.has(pool):
			spending[pool] = {}
		var used: Dictionary = spending[pool]
		var total := int(used.get(hex, 0)) + tokens
		if total > int(quota.maxTokens):
			return Result.failure("campaign_supply_site_quota", "补给落点超过该格配额：%s" % hex)
		used[hex] = total
	var placed_total := 0
	for pool: Dictionary in plan:
		var used: Dictionary = spending.get(str(pool.pool), {})
		var pool_total := 0
		for hex: String in used:
			pool_total += int(used[hex])
		placed_total += pool_total
		var tokens := int(pool.tokens)
		if bool(pool.get("flexible", false)):
			if pool_total > tokens:
				return Result.failure("campaign_supply_pool_total", "补给池落点超过授权总量：%s" % str(pool.pool))
		elif pool_total != tokens:
			return Result.failure("campaign_supply_pool_total", "补给池必须恰好放置授权总量：%s" % str(pool.pool))
		for site: Dictionary in pool.sites:
			var amount := int(used.get(str(site.hex), 0))
			if amount < int(site.minTokens):
				return Result.failure("campaign_supply_site_minimum",
					"补给落点低于强制配额：%s（至少 %dT）" % [str(site.hex), int(site.minTokens)])
	if placed_total != net:
		return Result.failure("campaign_supply_net_total", "必须恰好放置净补给总量 %dT" % net)
	if actor == "axis":
		var refusal := _axis_city_refusal(plan, spending)
		if refusal != "":
			return Result.failure("campaign_supply_city_split", refusal)
	var next: Dictionary = state.duplicate(true)
	for pool: Dictionary in plan:
		var pool_kind := str(pool.pool)
		var used: Dictionary = spending.get(pool_kind, {})
		for hex: String in used:
			Supply.credit_dump(next, actor, hex, int(used[hex]))
	next.reinforcement.window.segment = "variable-replacements"
	return Result.success(next)


## 只读方案：池总量与逐格 min/max，UI 和放置校验共用。
static func plan(state: Dictionary, data: Dictionary, side: String) -> Array:
	var award: Variant = state.get("reinforcement", {}).get("window", {}).get("supplyAward")
	if not award is Dictionary or str((award as Dictionary).get("status", "")) != "awaiting-placement":
		return []
	var net := int((award as Dictionary).get("tokensToPlace", 0))
	var pools: Array = (award as Dictionary).get("pools", [])
	var result := []
	for pool: Dictionary in pools:
		var kind := str(pool.get("kind", ""))
		var tokens := net if side == "soviet" else int(pool.get("tokens", 0))
		var sites := {}
		if kind == "axis-cities":
			_axis_city_sites(state, data, side, tokens, sites)
		elif kind == "axis-hq":
			_axis_hq_sites(state, side, tokens, sites)
		elif kind == "soviet-supply":
			_soviet_sites(state, data, side, tokens, sites)
		var list := _sorted_sites(sites)
		result.append({"pool": kind, "tokens": tokens,
			"flexible": side == "axis" and int((award as Dictionary).get("withheldTokens", 0)) > 0,
			"sites": list})
	return result


## 侧栏“按配额放置”使用的确定性方案：先满足强制最低额，再按池顺序填充。
## 不是唯一解；玩家后续可用 place-campaign-supply 提交其他合法分配。
static func default_placements(state: Dictionary, data: Dictionary, side: String) -> Array:
	var current := plan(state, data, side)
	if current.is_empty():
		return []
	var award: Variant = state.get("reinforcement", {}).get("window", {}).get("supplyAward")
	if not award is Dictionary:
		return []
	var net := int((award as Dictionary).get("tokensToPlace", 0))
	var spending := {}
	for pool: Dictionary in current:
		var kind := str(pool.pool)
		spending[kind] = {}
		for site: Dictionary in pool.sites:
			var minimum := int(site.get("minTokens", 0))
			if minimum > 0:
				spending[kind][str(site.hex)] = minimum
	var used := 0
	for kind: String in spending:
		for hex: String in spending[kind]:
			used += int(spending[kind][hex])
	if used > net:
		return []
	if side == "axis":
		var city := _plan_entry(current, "axis-cities")
		var city_budget := mini(int(city.get("tokens", 0)), net)
		var city_names := _distinct_cities(city)
		if city_budget > 0:
			if city_names.size() > 1:
				var first := int(city_budget / 2)
				var second := city_budget - first
				_assign_site(spending, "axis-cities", _city_anchor(city, city_names[0]), first)
				_assign_site(spending, "axis-cities", _city_anchor(city, city_names[1]), second)
			elif city_names.size() == 1:
				_assign_site(spending, "axis-cities", _city_anchor(city, city_names[0]), city_budget)
			else:
				return []
			used += city_budget
		var hq := _plan_entry(current, "axis-hq")
		if not _fill_pool(spending, hq, net - used):
			return []
	else:
		var pool := _plan_entry(current, "soviet-supply")
		if not _fill_pool(spending, pool, net - used):
			return []
	var placements := []
	for pool: Dictionary in current:
		var kind := str(pool.pool)
		for hex: String in spending.get(kind, {}):
			var tokens := int(spending[kind][hex])
			if tokens > 0:
				placements.append({"pool": kind, "hex": hex, "tokens": tokens})
	return placements


## 轴心城市失守数：Uman 单格、Vinnitsa 两格、Odessa 三格；Lvov 不计。
static func lost_axis_cities(state: Dictionary, data: Dictionary) -> int:
	var groups: Array = Reinforcement.view(data).get("axisSupplyCities", [])
	var occupied := _occupancy(state)
	var lost := 0
	for group: Dictionary in groups:
		if str(group.get("city", "")) == "Lvov":
			continue
		var hexes: Array = group.get("hexes", [])
		if hexes.is_empty():
			continue
		var all := true
		for hex: String in hexes:
			if not (occupied.get("soviet", {}) as Dictionary).has(hex):
				all = false
				break
		if all:
			lost += 1
	return lost


static func _axis_city_sites(state: Dictionary, data: Dictionary, side: String, tokens: int,
		sites: Dictionary) -> void:
	var groups: Array = Reinforcement.view(data).get("axisSupplyCities", [])
	var occupied := _occupancy(state)
	var network := Supply.network_for(state, data, "axis")
	var available := []
	for group: Variant in groups:
		if not group is Dictionary:
			continue
		var item: Dictionary = group
		var hexes := []
		for hex: String in item.get("hexes", []):
			if _controlled(state, occupied, hex, side) and (network as RefCounted).has_connected_unload_site(hex):
				hexes.append(hex)
		if not hexes.is_empty():
			available.append({"city": str(item.get("city", "")), "hexes": hexes})
	var cap := 10 if available.size() > 1 else tokens
	for item: Dictionary in available:
		for hex: String in item.hexes:
			_add(sites, hex, side, 0, cap, false, str(item.city))
	if available.size() == 1:
		for printed: Variant in data.get("view", {}).get("supplySources", {}).get("axis", []):
			var hex := str(printed)
			if _free(occupied, side, hex):
				_add(sites, hex, side, 0, tokens, false, "")


static func _axis_hq_sites(state: Dictionary, side: String, tokens: int, sites: Dictionary) -> void:
	var occupied := _occupancy(state)
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != side or str(unit.get("kind", "")) != "hq":
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or not _free(occupied, side, hex):
			continue
		var klass := Reinforcement.hq_class(str(unit.get("hqKind", "")))
		if klass == "army":
			_add(sites, hex, side, 0, 3 * TOKENS_PER_SP, true, "")
		elif klass == "army-group":
			_add(sites, hex, side, 0, tokens, true, "")


static func _soviet_sites(state: Dictionary, data: Dictionary, side: String, tokens: int,
		sites: Dictionary) -> void:
	var occupied := _occupancy(state)
	var network := Supply.network_for(state, data, "soviet")
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != side or str(unit.get("kind", "")) != "hq":
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or not _free(occupied, side, hex):
			continue
		if Reinforcement.hq_class(str(unit.get("hqKind", ""))) == "front":
			_add(sites, hex, side, 2 * TOKENS_PER_SP, maxi(tokens, 2 * TOKENS_PER_SP), false, "")
	for base: Variant in state.get("opening", {}).get("airBases", []):
		if not base is Dictionary:
			continue
		var airbase: Dictionary = base
		var hex := str(airbase.get("hex", ""))
		if str(airbase.get("side", "")) != side or hex == "":
			continue
		if int(airbase.get("level", 0)) <= 0 and airbase.get("strip") != true:
			continue
		if not _free(occupied, side, hex) or not (network as RefCounted).has_trace(hex, "truck"):
			continue
		_add(sites, hex, side, 0, 2, true, "")
	# 书明苏军补给城市/入口；B2.35 等按日期开放。
	for printed: Variant in ["B59.10", "B5.24"]:
		var hex := str(printed)
		if _controlled(state, occupied, hex, side) and (network as RefCounted).has_connected_unload_site(hex):
			_add(sites, hex, side, 0, tokens, false, "")
	var date := str(state.get("when", {}).get("date", ""))
	for entry: Array in [["B16.35", "1943-09-26"], ["B2.35", "1943-10-08"],
			["A50.34", "1944-01-01"], ["A25.35", "1944-02-05"]]:
		if date < str(entry[1]):
			continue
		var hex := str(entry[0])
		if _source_controlled(state, data, occupied, side, hex):
			_add(sites, hex, side, 0, tokens, false, "")


static func _source_controlled(state: Dictionary, data: Dictionary, occupied: Dictionary, side: String,
		hex: String) -> bool:
	if not _free(occupied, side, hex):
		return false
	if str(state.get("opening", {}).get("hexControl", {}).get(hex, "")) == side:
		return true
	return side == "soviet" and (data.get("view", {}).get("supplySources", {}).get("soviet", []) as Array).has(hex)


static func _controlled(state: Dictionary, occupied: Dictionary, hex: String, side: String) -> bool:
	return str(state.get("opening", {}).get("hexControl", {}).get(hex, "")) == side and _free(occupied, side, hex)


static func _free(occupied: Dictionary, side: String, hex: String) -> bool:
	var enemy := "soviet" if side == "axis" else "axis"
	return not (occupied.get(enemy, {}) as Dictionary).has(hex)


static func _occupancy(state: Dictionary) -> Dictionary:
	var result := {"axis": {}, "soviet": {}}
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		var side := str(unit.get("side", ""))
		var hex := str(unit.get("hex", ""))
		if hex != "" and result.has(side):
			result[side][hex] = true
	return result


static func _add(sites: Dictionary, hex: String, side: String, minimum: int, maximum: int,
		additive: bool, city: String) -> void:
	var prior: Dictionary = sites.get(hex, {})
	sites[hex] = {"hex": hex, "side": side,
		"minTokens": int(prior.get("minTokens", 0)) + minimum,
		"maxTokens": int(prior.get("maxTokens", 0)) + maximum if additive else maxi(int(prior.get("maxTokens", 0)), maximum),
		"city": city if city != "" else str(prior.get("city", ""))}


static func _sorted_sites(sites: Dictionary) -> Array:
	var result := []
	for hex: String in sites:
		result.append(sites[hex])
	result.sort_custom(func(left: Dictionary, right: Dictionary) -> bool: return str(left.hex) < str(right.hex))
	return result


static func _plan_entry(plan: Array, pool: String) -> Dictionary:
	for entry: Dictionary in plan:
		if str(entry.get("pool", "")) == pool:
			return entry
	return {}


static func _quota(entry: Dictionary, hex: String) -> Dictionary:
	for site: Dictionary in entry.get("sites", []):
		if str(site.get("hex", "")) == hex:
			return site
	return {}


static func _distinct_cities(entry: Dictionary) -> Array:
	var result := []
	for site: Dictionary in entry.get("sites", []):
		var city := str(site.get("city", ""))
		if city != "" and not result.has(city):
			result.append(city)
	return result


static func _assign_site(spending: Dictionary, pool: String, hex: String, tokens: int) -> void:
	if hex == "" or tokens <= 0:
		return
	if not spending.has(pool):
		spending[pool] = {}
	spending[pool][hex] = int(spending[pool].get(hex, 0)) + tokens


static func _city_anchor(entry: Dictionary, city: String) -> String:
	for site: Dictionary in entry.get("sites", []):
		if str(site.get("city", "")) == city:
			return str(site.hex)
	return ""


static func _fill_pool(spending: Dictionary, entry: Dictionary, budget: int) -> bool:
	if entry.is_empty():
		return budget == 0
	if not spending.has(str(entry.pool)):
		spending[str(entry.pool)] = {}
	var used := 0
	for site: Dictionary in entry.get("sites", []):
		var hex := str(site.hex)
		var current := int(spending[str(entry.pool)].get(hex, 0))
		var room := int(site.maxTokens) - current
		if room <= 0:
			continue
		var add := mini(room, budget - used)
		if add > 0:
			spending[str(entry.pool)][hex] = current + add
			used += add
		if used >= budget:
			break
	return used == budget


static func _axis_city_refusal(plan: Array, spending: Dictionary) -> String:
	var city := _plan_entry(plan, "axis-cities")
	if city.is_empty():
		return "没有可接收城市补给的轴心城市"
	var cities := _distinct_cities(city)
	if cities.is_empty():
		return "没有可接收城市补给的轴心城市"
	if cities.size() == 1:
		return ""
	var used: Dictionary = spending.get("axis-cities", {})
	var totals := []
	for name: String in cities:
		var amount := 0
		for site: Dictionary in city.sites:
			if str(site.get("city", "")) == name:
				amount += int(used.get(str(site.hex), 0))
		if amount > 0:
			totals.append(amount)
	if totals.size() != 2 or totals[0] != totals[1]:
		return "轴心城市补给必须均分给恰好两座城市"
	return ""
