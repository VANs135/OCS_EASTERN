extends RefCounted

## TTW 1.7c 双方补给表：按 2d6 与年份/轴心城市失守数返回补给池。
## 对照 src/ttw/campaign/reinforcement-tables.ts 的 ttwSupplyTable；
## 不判落点、不记账，剧本胶水另建落点计划。

const TOKENS_PER_SP := 4


static func valid_total(total: int) -> bool:
	return total >= 2 and total <= 12


## 返回 [{kind, tokens}]；轴心固定两池，苏军一池。无效输入返回空表。
static func supply(side: String, total: int, year: int, occupied_axis_cities := 0) -> Array:
	if not valid_total(total) or (year != 1943 and year != 1944):
		return []
	if occupied_axis_cities < 0 or occupied_axis_cities > 3:
		return []
	if side == "axis":
		var roll := maxi(2, total - occupied_axis_cities)
		var headquarters := 12
		if roll <= 3:
			headquarters = 8
		elif roll <= 5:
			headquarters = 9
		elif roll <= 8:
			headquarters = 10
		elif roll <= 10:
			headquarters = 11
		return [{"kind": "axis-cities", "tokens": 5 * TOKENS_PER_SP},
			{"kind": "axis-hq", "tokens": headquarters * TOKENS_PER_SP}]
	if side == "soviet":
		# 1944 的 +1 只作用于补给表，不作用于补员表。
		var roll := mini(12, total + (1 if year == 1944 else 0))
		var sp := 22
		if roll <= 3:
			sp = 14
		elif roll <= 5:
			sp = 16
		elif roll <= 7:
			sp = 18
		elif roll <= 10:
			sp = 20
		return [{"kind": "soviet-supply", "tokens": sp * TOKENS_PER_SP}]
	return []
