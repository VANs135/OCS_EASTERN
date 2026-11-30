extends RefCounted

## TTW SR §1.7a/b 使用点数。主表、日程、事件和支用共用 campaign.replacementPools。

const SIDES := ["axis", "soviet"]
const RATINGS := [1, 2, 3, 4, 5, 6]


static func initial(pools: Dictionary) -> Dictionary:
	var result := {}
	for side: String in SIDES:
		var source: Dictionary = pools.get(side, {})
		var pool := {"pax": int(source.get("pax", 0)), "allyPax": int(source.get("allyPax", 0)),
			"air": int(source.get("air", 0)), "special": [], "tiger": int(source.get("tiger", 0))}
		for rating: int in RATINGS:
			var key := "eq%d" % rating
			pool[key] = int(source.get(key, 0))
		result[side] = pool
	return result


static func available(state: Dictionary, side: String) -> Dictionary:
	var pool: Dictionary = _pools(state)[side]
	var eq: Array = []
	for rating: int in RATINGS:
		for _index in range(int(pool["eq%d" % rating])):
			eq.append(rating)
	return {"pax": pool.pax, "ally": pool.allyPax, "air": pool.air, "eq": eq}


static func credit(state: Dictionary, side: String, award: Dictionary) -> void:
	var pools := _pools(state)
	_credit(pools[side], award)
	_publish(state, pools)


static func spend(state: Dictionary, side: String, payment: Dictionary) -> void:
	var pools := _pools(state)
	var pool: Dictionary = pools[side]
	var point := str(payment.point)
	var key := point
	match point:
		"ally":
			key = "allyPax"
		"eq":
			key = "eq%d" % int(payment.eqAr)
	pool[key] = int(pool[key]) - int(payment.amount)
	pool.pax -= int(payment.get("paxAmount", 0))
	_publish(state, pools)


static func credit_special(state: Dictionary, side: String, results: Array) -> void:
	var pools := _pools(state)
	pools[side].special.append_array(results)
	_publish(state, pools)


static func special_results(state: Dictionary, side: String) -> Array:
	var pool: Dictionary = _pools(state)[side]
	var results: Array = pool.special.duplicate()
	for _index in range(int(pool.tiger)):
		results.append("tiger")
	return results


static func spend_special(state: Dictionary, side: String, index: int) -> void:
	var pools := _pools(state)
	var pool: Dictionary = pools[side]
	if index < pool.special.size():
		pool.special.remove_at(index)
	else:
		pool.tiger -= 1
	_publish(state, pools)


static func close(state: Dictionary, side: String, tiger: int) -> void:
	var pools := _pools(state)
	var pool: Dictionary = pools[side]
	pool.air = 0
	pool.special = []
	pool.tiger = tiger
	for rating: int in RATINGS:
		pool["eq%d" % rating] = 0
	_publish(state, pools)


static func _credit(pool: Dictionary, award: Dictionary) -> void:
	pool.pax += int(award.get("pax", 0))
	pool.allyPax += int(award.get("ally", 0))
	pool.air += int(award.get("air", 0))
	for rating: int in award.get("eq", []):
		if rating in RATINGS:
			pool["eq%d" % rating] += 1


static func _publish(state: Dictionary, pools: Dictionary) -> void:
	var campaign: Dictionary = state.get("campaign", {})
	campaign["replacementPools"] = pools
	state["campaign"] = campaign
	state.erase("replacementHoldings")


## 旧档的主表与支用按当前窗口折算，首次成功变更后保存为新账本。
static func _pools(state: Dictionary) -> Dictionary:
	var existing: Variant = state.get("campaign", {}).get("replacementPools")
	if existing is Dictionary:
		return existing
	var pools := initial({})
	for side: String in SIDES:
		var legacy: Dictionary = state.get("replacementHoldings", {}).get(side, {})
		pools[side].pax = int(legacy.get("pax", 0))
		pools[side].allyPax = int(legacy.get("ally", 0))
		pools[side].tiger = int(legacy.get("tiger", 0))
	var actor := str(state.get("cursor", {}).get("phasing", ""))
	var reinforcement: Dictionary = state.get("reinforcement", {})
	if actor not in SIDES or reinforcement.get("stage") != "ordinary":
		return pools
	var window: Dictionary = reinforcement.get("window", {})
	var award: Variant = window.get("replacementAward")
	var pool: Dictionary = pools[actor]
	if award is Dictionary:
		_credit(pool, award)
	var spent: Variant = window.get("replacementSpent")
	if spent is Dictionary:
		pool.pax = maxi(0, int(pool.pax) - int(spent.get("pax", 0)))
		pool.allyPax = maxi(0, int(pool.allyPax) - int(spent.get("ally", 0)))
		pool.air = maxi(0, int(pool.air) - int(spent.get("air", 0)))
		for rating: int in spent.get("eq", []):
			if rating in RATINGS:
				var key := "eq%d" % rating
				pool[key] = maxi(0, int(pool[key]) - 1)
	pool.special = (window.get("specialReplacements", []) as Array).duplicate()
	return pools
